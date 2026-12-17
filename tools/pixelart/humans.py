"""The human body and its gear, drawn with sprite_engine on a people.py skeleton.

Layer ids inside a frame: 0 = the body, 1 = the gear layer being made. A gear layer's image
keeps only its own frontmost pixels, so layers stack in the game exactly as rendered here.
"""
import math
import numpy as np
from sprite_engine import Frame, put, col, lerp, add, RGB
import weapons

# What each body looks like: period clothing in undyed and plant-dyed cloth.
LOOKS = {
    "prisoner": dict(skin="skin", hair="hair", hair_style="shaggy", tunic="linen", sleeve="linen", pants="rags_dark",
                     feet="skin", eyes="dark", beard=True, belt="rope", patches=True, hem=4.5),
    "guard": dict(skin="skin", hair="hair_dark", hair_style="cropped", tunic="woad", sleeve="woad",
                  pants="trousers", feet="dark_leather", eyes="dark", beard=False, belt="leather", patches=False, hem=4.0),
    "brute": dict(skin="skin", hair="hair_dark", hair_style="bald", tunic="dark_leather", sleeve="skin",
                  pants="dark_leather", feet="dark_leather", eyes="dark", beard=True, belt="leather", patches=False, hem=3.0),
    "smith": dict(skin="skin", hair="hair_dark", hair_style="cropped", tunic="soot", sleeve="skin", pants="dark_leather",
                  feet="dark_leather", eyes="dark", beard=True, belt="leather", patches=False, hem=2.0),
    "touched": dict(skin="skin_pale", hair="hair_dark", hair_style="shaggy", tunic="rags_dark", sleeve="rags_dark",
                    pants="trousers", feet="skin_pale", eyes="rift", beard=False, belt=None, patches=True, hem=4.0),
    "inmate": dict(skin="skin_dark", hair="hair_grey", hair_style="shaggy", tunic="rags_dark", sleeve="skin_dark",
                   pants="rags_dark", feet="skin_dark", eyes="dark", beard=True, belt=None, patches=True, hem=4.0),
}
# The Gaolwarden's men: one uniform, many faces. Each guard picks one of these bodies at
# random (scripts/Enemy.gd GUARD_FACES); they differ in skin, hair, beard and scars.
_GUARD = LOOKS["guard"]
GUARD_FACES = {
    "guard":   {},
    "guard_1": dict(skin="skin_ruddy", hair="hair_red", beard=True, beard_style="full", beard_mat="hair_red"),
    "guard_2": dict(skin="skin_dark", hair="hair_dark", beard=True, beard_style="short", beard_mat="hair_dark"),
    "guard_3": dict(skin="skin_olive", hair="hair_dark", hair_style="bald", beard=True, beard_style="moustache", beard_mat="hair_dark"),
    "guard_4": dict(skin="skin", hair="hair_grey", beard=True, beard_style="stubble", beard_mat="hair_grey", scar=True),
    "guard_5": dict(skin="skin_ruddy", hair="hair_fair", hair_style="shaggy", beard=True, beard_style="short", beard_mat="hair_fair"),
}
for _name, _over in GUARD_FACES.items():
    LOOKS[_name] = dict(_GUARD, **_over)


def beard_style(look):
    """None, or how the beard is worn: full, short (close to the jaw), moustache or stubble."""
    if not look.get("beard"):
        return None
    return look.get("beard_style", "full")


EYES = {"dark": (34, 22, 24), "red": (170, 60, 50), "ember": (240, 170, 80), "rift": (150, 240, 210), "wild": (220, 210, 190)}


def limbs(J, kind):
    return [l for l in J["limbs"] if l["kind"] == kind]


# --- The body ---------------------------------------------------------------------------------
def _hem_sway(J, hip_y, hem, pts):
    if hem <= 3.0:
        return pts
    return swayed(J, pts, hip_y, hip_y + hem, amount=min(hem / 12.0, 1.0))


def torso_points(J, widen=0.0, top=0.0, hem=0.0, flare=1.0):
    """Outline of a garment on the trunk, from the base of the neck down past the hips.
    `widen` for padding and armour, `hem` how far below the hips it hangs, `flare` how much
    the skirt of it spreads."""
    R = J["R"]
    d = J["dir"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    nk = J["neck"][0]
    if d == "right":
        c, w = R["side_chest"] + widen, R["side_waist"] + widen
        return _hem_sway(J, hy, hem, [(chx - c * 0.55, shy - 1.4 - top), (chx + c * 0.45, shy - 1.5 - top), (chx + c, shy + 1.8),
                (chx + c * 0.95, shy + 4.5), (hx + w, hy - 2.0), (hx + w + 0.5 * flare + hem * 0.12, hy + hem),
                (hx - w - 0.3 * flare - hem * 0.1, hy + hem), (hx - w - 0.2, hy - 2.5), (chx - c - 0.2, shy + 3.0), (chx - c, shy + 0.5)])
    sl, sr = J["sh_l"], J["sh_r"]
    c, w, hh = R["chest_hw"] + widen, R["waist_hw"] + widen, R["hip_hw"] + 1.6 + widen
    # From the neck the shoulders slope down to the arm sockets; the chest narrows to the
    # waist and the cloth spreads again over the hips. Long skirts swing a little.
    return _hem_sway(J, hy, hem, [(nk - 1.3, shy - 2.0 - top), (nk + 1.3, shy - 2.0 - top), (sr[0] - 0.2 + widen * 0.4, sr[1] - 0.6 - top),
            (sr[0] + 0.3 + widen * 0.5, sr[1] + 0.8), (chx + c, shy + 3.2), (hx + w, hy - 2.2),
            (hx + hh + flare * 0.4 + hem * 0.12, hy + hem), (hx - hh - flare * 0.4 - hem * 0.12, hy + hem),
            (hx - w, hy - 2.2), (chx - c, shy + 3.2), (sl[0] - 0.3 - widen * 0.5, sl[1] + 0.8), (sl[0] + 0.2 - widen * 0.4, sl[1] - 0.6 - top)])


def swayed(J, pts, top_y, bottom_y, amount=1.0):
    """Let the lower part of a hanging garment trail and swing: points move more the lower
    they hang. Facing you or away it swings side to side; in profile it streams back."""
    sw = J.get("sway", 0.0) * amount
    tr = J.get("trail", 0.0) * amount
    out = []
    span = max(bottom_y - top_y, 1e-3)
    for x, y in pts:
        k = max(0.0, min(1.0, (y - top_y) / span)) ** 1.5
        if J["dir"] == "right":
            out.append((x - k * (tr * 1.6 + abs(sw) * 0.6), y - k * abs(sw) * 0.5))
        else:
            out.append((x + k * sw * 1.4, y))
    return out


def trunk(F, J, mat, layer, z=0.0, grow=0.0, part="torso"):
    """The trunk built from its real volumes, all one part so they merge seamlessly: a rib
    cage, the narrower belly, the pelvis, and the trapezius sloping from the neck to the
    shoulders. In profile the rib cage rides forward and the pelvis back (the S of the spine)."""
    R = J["R"]
    d = J["dir"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    nk = J["neck"][0]
    span = max(hy - shy, 4.0)
    if d == "right":
        F.ellipse((chx + 0.3, shy + span * 0.32), R["side_chest"] + grow, span * 0.42 + grow, mat, z, part, layer)
        F.ellipse(lerp((chx, shy), (hx, hy), 0.7), R["side_waist"] + grow, span * 0.22 + grow, mat, z, part, layer)
        F.ellipse((hx - 0.4, hy - 0.4), R["side_waist"] + 0.5 + grow, span * 0.24 + grow, mat, z, part, layer)
        F.polygon([(nk - 1.4, shy - 2.2), (nk + 0.8, shy - 2.0), (chx + R["side_chest"] * 0.7, shy + 0.6), (chx - R["side_chest"] - 0.2, shy + 1.0)],
                  mat, z, part, layer, round_px=0.8)
        return
    sl, sr = J["sh_l"], J["sh_r"]
    F.ellipse((chx, shy + span * 0.32), R["chest_hw"] + grow, span * 0.42 + grow, mat, z, part, layer)
    F.ellipse(lerp((chx, shy), (hx, hy), 0.72), R["waist_hw"] + grow, span * 0.22 + grow, mat, z, part, layer)
    F.ellipse((hx, hy - 0.3), R["hip_hw"] + 1.5 + grow, span * 0.24 + grow, mat, z, part, layer)
    F.polygon([(nk - 1.5, shy - 2.9), (nk + 1.5, shy - 2.9), (sr[0] - 0.3, sr[1] - 0.9), (sr[0] + 0.4, sr[1] + 1.2),
               (sl[0] - 0.4, sl[1] + 1.2), (sl[0] + 0.3, sl[1] - 0.9)], mat, z, part, layer, round_px=0.9)


def skirt(F, J, mat, layer, hem, z=0.0, flare=1.0, grow=0.0, part="torso"):
    """Cloth hanging from the waist to `hem` below the hips (a tunic, a robe, a surcoat)."""
    R = J["R"]
    d = J["dir"]
    hx, hy = J["hip"]
    if hem <= 0:
        return
    if d == "right":
        w = R["side_waist"] + 0.4 + grow
        pts = [(hx - w - 0.2, hy - 2.4), (hx + w, hy - 2.4), (hx + w + 0.4 * flare + hem * 0.1, hy + hem),
               (hx - w - 0.4 * flare - hem * 0.12, hy + hem)]
    else:
        w = R["waist_hw"] + 0.3 + grow
        hh = R["hip_hw"] + 1.7 + grow
        pts = [(hx - w, hy - 2.4), (hx + w, hy - 2.4), (hx + hh + 0.4 * flare + hem * 0.12, hy + hem),
               (hx - hh - 0.4 * flare - hem * 0.12, hy + hem)]
    F.polygon(swayed(J, pts, hy, hy + hem, amount=min(hem / 12.0, 1.0)) if hem > 3 else pts, mat, z, part, layer, round_px=1.0, curve=0.3)


def arm(F, J, A, mat_upper, mat_fore, mat_hand, layer, zoff=0.0, grow=0.0, part="", hand=True, upper=True, fore=True):
    """An arm: a rounded shoulder (deltoid) that sits over the edge of the trunk, an upper arm
    narrowing to the elbow, a forearm that swells below the elbow and narrows to the wrist,
    and a hand with its thumb, turned along the forearm."""
    R = J["R"]
    ar = R["arm_r"]
    z = A["z"] + zoff
    sh, e, h = A["sh"], A["elbow"], A["hand"]
    s = A["slot"] + part
    if upper:
        down = lerp(sh, e, 0.18)
        F.ellipse((down[0], down[1] + 0.2), ar[0] + 0.55 + grow, ar[0] + 0.45 + grow, mat_upper, z - 0.05, "delt_" + s, layer)
        F.capsule(sh, e, ar[0] + grow, ar[0] * 0.76 + grow, mat_upper, z, "upper_" + s, layer)
    if fore:
        wrist = lerp(e, h, 0.86)
        swell = lerp(e, h, 0.28)
        F.capsule(e, swell, ar[0] * 0.78 + grow, ar[0] * 0.88 + grow, mat_fore, z + 0.04, "elbow_" + s, layer)
        F.capsule(swell, wrist, ar[0] * 0.88 + grow, ar[1] * 0.82 + grow, mat_fore, z + 0.05, "fore_" + s, layer)
    if hand:
        ang = math.atan2(h[1] - e[1], h[0] - e[0])
        hr = R["hand_r"] + grow
        F.ellipse(h, hr * 0.85, hr * 1.25, mat_hand, z + 0.1, "hand_" + s, layer, angle=ang - math.pi / 2)
        # The thumb sits on the side of the hand facing forward (towards the body's front).
        side = 1.0 if (J["dir"] != "right" and A["sh"][0] < J["chest"][0]) else -1.0
        if J["dir"] == "right":
            side = 1.0
        tx = h[0] - math.sin(ang) * hr * 0.7 * side * (-1 if J["dir"] == "right" else 1)
        ty = h[1] - hr * 0.35
        F.ellipse((tx + (0.35 * side if J["dir"] != "right" else 0.5), ty), hr * 0.38, hr * 0.55, mat_hand, z + 0.12, "thumb_" + s, layer)


def leg(F, J, L, mat_thigh, mat_shin, layer, zoff=0.0, grow=0.0, part="", thigh=True, shin=True, from_t=0.0):
    """A leg: a full thigh tapering to the knee (a knee cap over the joint), a calf that swells
    behind the shin and narrows to a slim ankle."""
    R = J["R"]
    lr = R["leg_r"]
    z = L["z"] + zoff
    hp, k, f = L["hip"], L["knee"], L["foot"]
    s = L["slot"] + part
    side = J["dir"] == "right"
    if thigh:
        F.capsule(hp, k, lr[0] + grow, lr[0] * 0.72 + grow, mat_thigh, z, "thigh_" + s, layer)
        F.ellipse(k, lr[0] * 0.72 + grow, lr[0] * 0.62 + grow, mat_thigh, z + 0.03, "knee_" + s, layer)
    if shin:
        ankle = lerp(k, f, 0.95)
        start = lerp(k, f, from_t) if from_t else k
        F.capsule(start, ankle, lr[0] * 0.68 + grow, lr[1] + grow, mat_shin, z + 0.05, "shin_" + s, layer)
        if from_t < 0.3:
            # The calf: the muscle at the back of the lower leg, widest a third of the way down.
            c = lerp(k, f, 0.32)
            ang = math.atan2(f[1] - k[1], f[0] - k[0])
            if side:
                c = (c[0] - math.sin(ang) * -0.55, c[1])            # behind the shin line
                c = (c[0] - 0.55, c[1])
            else:
                c = (c[0] + (0.25 if L["slot"] == "r" else -0.25), c[1])   # bulging a little outward
            ln = math.hypot(f[0] - k[0], f[1] - k[1])
            F.ellipse(c, lr[0] * 0.78 + grow, ln * 0.26 + grow, mat_shin, z + 0.04, "calf_" + s, layer, angle=ang - math.pi / 2)


def draw_body(F, J, look, layer=0):
    R = J["R"]
    d = J["dir"]
    for L in limbs(J, "leg"):
        leg(F, J, L, look["pants"], look["pants"], layer)
        draw_foot(F, J, L, look["feet"], layer, L["z"] + 0.1, "foot_" + L["slot"])
    trunk(F, J, look["tunic"], layer, grow=0.25)
    skirt(F, J, look["tunic"], layer, look.get("hem", 3.0), grow=0.25)
    hx, hy = J["head"]
    nr = R["head_r"][0]
    F.capsule((J["neck"][0], hy + R["head_r"][1] * 0.5), (J["neck"][0], J["neck"][1] + 2.4), nr * 0.42, nr * 0.55,
              look["skin"], 0.1, "neck", layer, shade=-0.06)
    draw_head(F, J, look, layer)
    for A in limbs(J, "arm"):
        arm(F, J, A, look["sleeve"], look["skin"] if look["sleeve"] != look["tunic"] else look["sleeve"], look["skin"], layer)


def draw_foot(F, J, L, mat, layer, z, part, grow=0.0):
    """Feet with a heel and a toe. In profile a wedge from heel to toe (pointing along the leg
    when kicking); from the front a rounded foot pointing at you; from behind, the heel."""
    R = J["R"]
    fw, fh, fl = R["foot"]
    fx, fy = L["foot"]
    if J["dir"] == "right":
        k = L["knee"]
        kicking = fy < J["R"]["ground"] - 4
        if kicking:
            ang = math.atan2(fy - k[1], fx - k[0]) - math.pi / 2
            F.ellipse((fx + fl * 0.38 * math.cos(ang), fy + 0.6 + fl * 0.38 * math.sin(ang)), fl * 0.62 + grow, fh + grow, mat, z, part, layer, angle=ang)
        else:
            g = grow
            pts = [(fx - fl * 0.3 - g, fy - fh * 0.6), (fx + fl * 0.35, fy - fh * 0.5 - g), (fx + fl * 0.95 + g, fy + fh * 0.6),
                   (fx + fl * 0.85 + g, fy + fh + 0.2 + g), (fx - fl * 0.35 - g, fy + fh + 0.2 + g)]
            pitch = L.get("pitch", 0.0)
            if pitch:
                # Toe up: the foot rocks on its heel. Heel up: it rocks on the ball of the foot.
                px, py = (fx - fl * 0.3, fy + fh) if pitch > 0 else (fx + fl * 0.6, fy + fh)
                c, s_ = math.cos(-pitch), math.sin(-pitch)
                pts = [(px + (x - px) * c - (y - py) * s_, py + (x - px) * s_ + (y - py) * c) for x, y in pts]
            F.polygon(pts, mat, z, part, layer, round_px=0.6)
    elif J["dir"] == "down":
        F.ellipse((fx, fy + 0.6), fw * 0.95 + grow, fh * 0.9 + grow, mat, z, part, layer)
        F.ellipse((fx, fy + 1.3), fw * 0.85 + grow, fh * 0.75 + grow, mat, z + 0.02, part + "_toe", layer)
    else:
        F.ellipse((fx, fy + 0.6), fw * 0.85 + grow, fh + 0.2 + grow, mat, z, part, layer)


def draw_head(F, J, look, layer):
    R = J["R"]
    d = J["dir"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    skin, hair = look["skin"], look["hair"]
    style = look["hair_style"]
    beard_mat = look.get("beard_mat", "beard" if hair != "hair_grey" else "hair_grey")
    # The skull: slightly narrower at the jaw than the brow.
    F.ellipse((hx, hy - 0.2), rx, ry * 0.92, skin, 0.5, "head", layer)
    # The cranium is broad on top: without it a bald crown rounds down to a single pixel.
    F.ellipse((hx, hy - ry * 0.35), rx * 0.92, ry * 0.62, skin, 0.5, "head", layer)
    F.ellipse((hx, hy + ry * 0.45), rx * 0.78, ry * 0.5, skin, 0.52, "jaw", layer)
    if d == "down":
        F.ellipse((hx - rx - 0.05, hy + 0.3), 0.7, 1.1, skin, 0.45, "ear_l", layer, shade=-0.05)
        F.ellipse((hx + rx + 0.05, hy + 0.3), 0.7, 1.1, skin, 0.45, "ear_r", layer, shade=-0.05)
        if style == "shaggy":
            F.polygon([(hx - rx - 0.5, hy + 1.6), (hx - rx - 0.4, hy - 1.8), (hx - 1.4, hy - ry - 0.6), (hx + 1.6, hy - ry - 0.6),
                       (hx + rx + 0.5, hy - 1.6), (hx + rx + 0.6, hy + 1.8), (hx + rx - 0.6, hy - 0.9), (hx + 1.0, hy - 1.9),
                       (hx - 0.6, hy - 1.1), (hx - rx + 0.6, hy - 0.7)], hair, 0.7, "hair", layer, round_px=0.9)
        elif style == "cropped":
            F.polygon([(hx - rx - 0.2, hy - 0.6), (hx - rx + 0.2, hy - 2.6), (hx, hy - ry - 0.5), (hx + rx - 0.2, hy - 2.6),
                       (hx + rx + 0.2, hy - 0.6), (hx + rx - 0.6, hy - 1.7), (hx - rx + 0.6, hy - 1.7)], hair, 0.7, "hair", layer, round_px=0.8)
        bs = beard_style(look)
        if bs == "full":
            F.polygon([(hx - rx + 0.3, hy + 0.6), (hx + rx - 0.3, hy + 0.6), (hx + rx - 0.6, hy + 2.4), (hx + 1.0, hy + ry + 0.9),
                       (hx - 1.0, hy + ry + 0.9), (hx - rx + 0.6, hy + 2.4)], beard_mat, 0.65, "beard", layer, round_px=0.8)
        elif bs == "short":
            # Trimmed close along the jaw and chin, the cheeks bare.
            F.polygon([(hx - rx + 0.4, hy + 1.3), (hx - rx + 1.2, hy + 1.9), (hx + rx - 1.2, hy + 1.9), (hx + rx - 0.4, hy + 1.3),
                       (hx + rx - 0.8, hy + 2.9), (hx + 0.8, hy + ry + 0.4), (hx - 0.8, hy + ry + 0.4), (hx - rx + 0.8, hy + 2.9)],
                      beard_mat, 0.65, "beard", layer, round_px=0.6)
    elif d == "up":
        if style != "bald":
            # Cropped hair stops at the nape; longer hair falls to the collar.
            F.ellipse((hx, hy - 0.3), rx + 0.3, ry * 0.95, hair, 0.7, "hair", layer,
                      max_y=(hy + ry * 0.35) if style == "cropped" else None)
            if style == "shaggy":
                F.polygon([(hx - rx, hy + 0.6), (hx + rx, hy + 0.6), (hx + rx - 0.4, hy + ry + 0.6), (hx - rx + 0.4, hy + ry + 0.6)], hair, 0.72, "hair2", layer, round_px=0.7)
        F.ellipse((hx - rx - 0.05, hy + 0.3), 0.6, 1.0, skin, 0.4, "ear_l", layer, shade=-0.08)
        F.ellipse((hx + rx + 0.05, hy + 0.3), 0.6, 1.0, skin, 0.4, "ear_r", layer, shade=-0.08)
    else:
        F.ellipse((hx + rx - 0.1, hy + 0.5), 0.8, 0.8, skin, 0.55, "nose", layer)
        F.ellipse((hx - 0.6, hy + 0.3), 0.7, 1.1, skin, 0.6, "ear_n", layer, shade=-0.06)
        if style == "shaggy":
            F.polygon([(hx - rx - 0.6, hy + 2.0), (hx - rx - 0.4, hy - 1.8), (hx - 0.8, hy - ry - 0.6), (hx + rx - 0.3, hy - ry + 0.3),
                       (hx + rx + 0.2, hy - 1.3), (hx + 1.0, hy - 1.7), (hx - 0.2, hy - 0.4), (hx - 1.2, hy + 1.3), (hx - 2.0, hy + 3.0)], hair, 0.7, "hair", layer, round_px=0.9)
        elif style == "cropped":
            F.polygon([(hx - rx - 0.3, hy + 1.2), (hx - rx, hy - 2.2), (hx, hy - ry - 0.5), (hx + rx - 0.4, hy - 2.4), (hx + 0.7, hy - 1.8),
                       (hx - 0.3, hy - 0.6), (hx - 1.3, hy + 1.5)], hair, 0.7, "hair", layer, round_px=0.8)
        bs = beard_style(look)
        if bs == "full":
            F.polygon([(hx - 0.5, hy + 1.2), (hx + rx - 0.2, hy + 1.4), (hx + rx - 0.8, hy + ry + 0.6), (hx - 0.2, hy + ry + 0.2)],
                      beard_mat, 0.62, "beard", layer, round_px=0.7)
        elif bs == "short":
            F.polygon([(hx - 0.3, hy + 1.6), (hx + 0.4, hy + 2.0), (hx + rx - 0.4, hy + 2.2), (hx + rx - 0.9, hy + ry + 0.3), (hx - 0.1, hy + ry)],
                      beard_mat, 0.62, "beard", layer, round_px=0.6)


def body_details(img, P, J, look):
    """Faces, belts, patches and cloth folds, placed at the final resolution."""
    d = J["dir"]
    hx, hy = J["head"]
    R = J["R"]
    rx, ry = R["head_r"]
    eye = EYES[look["eyes"]]
    skin = look["skin"]
    on = P.mask(layer=0)
    def p(x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x]:
            put(img, x, y, c)
    big = rx >= 4.2
    skin_tones = set(RGB[skin])
    def ps(x, y, c):
        """Paint only on bare skin (never over hair, beard or a helmet's shadow)."""
        x, y = int(round(x)), int(round(y))
        if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x] and tuple(int(v) for v in img[y, x, :3]) in skin_tones:
            put(img, x, y, c)
    def shade1(x, y):
        """The skin under (x, y), one tone darker: a soft shadow that respects the lighting."""
        x, y = int(round(x)), int(round(y))
        if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x]:
            _shift(img, x, y, skin, -1, lo=1)
    if look.get("hair_style") == "bald":
        # A bald crown must not come to a point: drop a lone pixel on the top row of the head.
        x0, x1 = int(hx - rx - 1), int(hx + rx + 2)
        rows = [y for y in range(max(0, int(hy - ry - 2)), int(hy)) if on[y, x0:x1].any()]
        if rows and on[rows[0], x0:x1].sum() == 1:
            xs = np.nonzero(on[rows[0], x0:x1])[0]
            img[rows[0], x0 + xs[0]] = 0
    if d == "down":
        # Eyes a pixel either side of the bridge of the nose, set in the shadow of the brow:
        # without the brow a face at this size reads blank.
        ey = int(round(hy + 0.1))
        cx_ = int(round(hx))
        sep = 1 if not big else 2
        for sx in (-1, 1):
            ex = cx_ + sx * sep
            shade1(ex, ey - 1)                                        # the brow's shadow
            if big:
                shade1(ex + sx, ey - 1)
            p(ex, ey, col(skin, 2) if J.get("blink") else eye)        # a blink now and then
        ps(cx_, ey + 1, col(skin, 2))                     # shadow under the nose
        bs = beard_style(look)
        bm = look.get("beard_mat", "beard")
        if bs in (None, "stubble"):
            ps(cx_, ey + 2 + (1 if big else 0), col(skin, 1))   # the mouth
        if bs == "moustache":
            # A drooping moustache over the mouth, its ends down past the corners.
            for ox in (-1, 0, 1):
                ps(cx_ + ox, ey + 2, col(bm, 3 if ox > 0 else 4))
            ps(cx_ - 1, ey + 3, col(bm, 3)); ps(cx_ + 1, ey + 3, col(bm, 2))
        if bs == "stubble":
            # A few days' growth: the jaw a tone darker, the lit side flecked with grey.
            for yy in range(ey + 2, ey + 5):
                for xx in range(cx_ - 3, cx_ + 4):
                    if (xx, yy) != (cx_, ey + 2):
                        shade1(xx, yy)
        if look.get("scar"):
            # An old cut across the left cheek (the screen's right), pale against the skin.
            ps(cx_ + 2, ey + 1, col(skin, 5)); ps(cx_ + 1, ey + 2, col(skin, 5))
    elif d == "right":
        ex = hx + rx - 1.4
        shade1(ex - 0.4, hy - 0.9)                        # the brow
        p(ex, hy + 0.1, col(skin, 2) if J.get("blink") else eye)
        bs = beard_style(look)
        if bs in (None, "stubble"):
            p(hx + rx - 0.4, hy + 2.2, col(skin, 2))
        if bs == "moustache":
            bm = look.get("beard_mat", "beard")
            ps(hx + rx - 0.6, hy + 1.6, col(bm, 3)); ps(hx + rx - 1.4, hy + 1.8, col(bm, 2)); ps(hx + rx - 1.4, hy + 2.8, col(bm, 2))
        if bs == "stubble":
            for yy in range(int(round(hy + 1.8)), int(round(hy + ry + 0.6))):
                for xx in range(int(round(hx - 0.5)), int(round(hx + rx + 0.6))):
                    shade1(xx, yy)
        if look.get("scar"):
            ps(hx + rx - 1.8, hy + 1.0, col(skin, 5)); ps(hx + rx - 2.4, hy + 1.8, col(skin, 5))
    # Belt.
    if look.get("belt") and d != "up":
        hxp, hyp = J["hip"]
        y = hyp - 2.0
        hw = R["waist_hw"] + 0.3 if d == "down" else R["side_waist"] + 0.2
        for x in np.arange(hxp - hw, hxp + hw + 0.5, 1.0):
            if look["belt"] == "rope":
                p(x, y, col("linen", 3 if int(x) % 2 else 4))
            else:
                p(x, y, col("dark_leather", 2))
        if look["belt"] == "leather" and d == "down":
            p(hxp, y, col("bronze", 4))
        if look["belt"] == "rope" and d == "down":
            p(hxp + 1, y + 1, col("linen", 3)); p(hxp + 1.4, y + 2, col("linen", 2))   # knot and loose end
    # Folds in the cloth: creases running down from the belt, and the neck opening.
    if d != "up" and look["tunic"] not in ("soot",):
        cx, cy = J["chest"]
        hxp, hyp = J["hip"]
        tm = look["tunic"]
        n = len(col.__defaults__ or ()) if False else 0
        for ox in ((-1.6, 0.4, 2.0) if d == "down" else (-0.8, 1.2)):
            for k in range(int(look.get("hem", 3))):
                p(hxp + ox + k * 0.15 * (1 if ox > 0 else -1), hyp - 0.5 + k, col(tm, 1))
        if d == "down":
            p(cx, cy - 0.5, col(tm, 1)); p(cx, cy + 0.5, col(tm, 1))
    if look.get("patches") and d == "down":
        cx, cy = J["chest"]
        p(cx - 2.0, cy + 2.5, col("rags_dark", 2)); p(cx - 1.0, cy + 2.5, col("rags_dark", 2)); p(cx - 2.0, cy + 3.5, col("rags_dark", 1))


# --- Gear --------------------------------------------------------------------------------------
# Each draws its parts with layer=1 just in front of the body parts it covers. Every piece is
# modelled on a real one (see docs/ART_DIRECTION.md, "Arms and armour"); the tier-3 relics of
# the old empire are the one place for a little fantasy.

def _k(J):
    """Head-relative scale: gear sized for a man's head grows with a brute's or a boss's."""
    return J["R"]["head_r"][0] / 3.05


def _cloak_points(J, length, width, ragged):
    R = J["R"]
    d = J["dir"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    bottom = min(hy + length, R["ground"] - 2)
    if d == "right":
        back = chx - R["side_chest"] - 1.2
        pts = [(chx - 0.5, shy - 1.6), (back, shy + 0.5), (back - 1.4 - width * 0.2, bottom - 1), (back + 2.0, bottom)]
        if ragged:
            pts += [(back + 3.0, bottom - 1.6), (back + 4.0, bottom - 0.4), (chx - 0.2, hy)]
        else:
            pts += [(back + 4.4, bottom), (chx - 0.2, hy)]
        return swayed(J, pts, shy + 1, bottom)
    # From behind, the whole cloak spreading as it falls. From the front it hangs behind you:
    # no wider than the shoulders, so only its hem shows past the legs (not a coat).
    w = R["shoulder_hw"] + width
    spread = 1.6 if d == "up" else -0.9
    pts = [(chx - w + 0.8, shy - 1.2), (chx + w - 0.8, shy - 1.2), (chx + w + 0.6, shy + 1.5), (chx + w + spread, bottom - 1)]
    if ragged:
        n = 6
        for i in range(n + 1):
            x = chx + w + spread - (2 * (w + spread)) * i / n
            pts.append((x, bottom - (1.4 if i % 2 else 0)))
    else:
        pts += [(chx - w - spread, bottom)]
    pts += [(chx - w - spread, bottom - 1), (chx - w - 0.6, shy + 1.5)]
    return swayed(J, pts, shy + 1, bottom)


def draw_back(F, J, tier):
    """1 a tattered wool cloak, 2 the Gaolwarden's red cloak (a half-circle pinned with a
    brooch on the right shoulder), 3 a Rift-teal shoulder mantle with bronze trim, 4 (guards
    only) the sergeant's cloak and sash: the red cloak, and a sash from the right shoulder
    across the chest to a knot at the left hip, the mark of rank. The sergeant temperament dyes
    both royal blue (scripts/Temperament.gd)."""
    d = J["dir"]
    R = J["R"]
    mat = {1: "hood", 2: "red", 3: "teal", 4: "red"}[tier]
    length = {1: 7.0, 2: 10.0, 3: 2.5, 4: 10.0}[tier]
    z = 1.6 if d == "up" else -1.6
    F.polygon(_cloak_points(J, length, 0.6 if tier != 3 else 1.4, tier == 1), mat, z, "cloak", 1, round_px=2.0, curve=0.7)
    chx, shy = J["chest"]
    nk = J["neck"][0]
    if d == "down" and tier != 3:
        # Seen from the front, the cloak lies over the tops of the shoulders round the neck.
        w = R["shoulder_hw"] - 0.9
        F.polygon([(nk - w, shy - 0.7), (nk - 1.5, shy - 2.3), (nk + 1.5, shy - 2.3), (nk + w, shy - 0.7),
                   (nk + w - 0.5, shy + 0.5), (nk + 1.2, shy - 0.4), (nk - 1.2, shy - 0.4), (nk - w + 0.5, shy + 0.5)],
                  mat, 1.45, "drape", 1, round_px=0.8)
    if d == "down" and tier == 4:
        # The sash: worn over the tabard or brigandine. The character's right shoulder is the
        # screen's left when he faces you; it crosses to a knot at his left hip, tails hanging.
        sl = J["sh_l"]
        hx, hy = J["hip"]
        kx, ky = hx + R["waist_hw"] + 0.2, hy - 1.6
        F.polygon([(sl[0] - 0.2, sl[1] - 0.9), (sl[0] + 1.6, sl[1] - 1.0), (kx + 0.9, ky - 0.6), (kx - 0.2, ky + 1.0)],
                  "red", 1.05, "sash", 1, round_px=0.6, curve=0.2)
        F.ellipse((kx, ky + 0.2), 1.2, 1.0, "red", 1.1, "sash_knot", 1)
        tail = swayed(J, [(kx - 0.3, ky + 0.8), (kx + 0.9, ky + 0.8), (kx + 1.0, ky + 4.4), (kx - 0.1, ky + 4.0)], ky, ky + 4.4, 0.6)
        F.polygon(tail, "red", 1.08, "sash_tail", 1, round_px=0.4)
    if tier == 3 and d != "up":
        # The mantle wraps over the shoulders.
        for s_ in ("l", "r") if d != "right" else ("near",):
            key = "sh_" + s_
            if key in J:
                F.ellipse((J[key][0], J[key][1] - 0.3), 3.0, 2.2, "teal", 1.6, "mantle_" + s_, 1)


def draw_head_gear(F, J, tier):
    """1 a wool hood with a shoulder cape and a liripipe tail; 2 the Gaolwarden helm, an iron
    kettle hat (chapel de fer) over a mail coif; 3 an imperial bronze helm: bowl, brow ridge,
    hinged cheek pieces, a flared neck guard and a fore-and-aft crest of horsehair; 4 (guards
    only) the Shieldbearer's conical nasal helm over the coif."""
    R = J["R"]
    d = J["dir"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    k = _k(J)
    if tier == 1:
        if d == "up":
            F.ellipse((hx, hy - 0.45 * k), rx + 0.75 * k, ry + 0.85 * k, "hood", 0.9, "hood", 1)
            F.polygon([(hx - rx - 1.6 * k, hy + ry * 0.6), (hx + rx + 1.6 * k, hy + ry * 0.6), (hx + rx + 2.4 * k, hy + ry + 3.2 * k),
                       (hx, hy + ry + 4.6 * k), (hx - rx - 2.4 * k, hy + ry + 3.2 * k)], "hood", 1.35, "hood_cape", 1, round_px=1.2)
            # The liripipe: the hood's long tail, hanging down the back.
            F.capsule((hx + 0.2 * k, hy - ry * 0.2), (hx + 0.9 * k + J.get("sway", 0.0) * 0.5, hy + ry + 5.6 * k), 0.95 * k, 0.6 * k,
                      "hood", 1.4, "liripipe", 1, shade=-0.04)
        elif d == "down":
            hole = ((hx, hy + 0.8 * k), rx - 0.45 * k, ry - 0.25 * k)
            F.ellipse((hx, hy - 0.2 * k), rx + 0.8 * k, ry + 0.95 * k, "hood", 0.9, "hood", 1, hole=hole)
            # The hood's rim throws the brow into shadow; the eyes look out from under it.
            (hcx, hcy), hrx, hry = hole
            F.ellipse((hcx, hcy), hrx, hry, "hood", 0.91, "hood_shadow", 1, shade=-0.3, max_y=hcy - hry + 1.2 * k)
            F.polygon([(hx - rx - 1.6 * k, hy + ry * 0.7), (hx + rx + 1.6 * k, hy + ry * 0.7), (hx + rx + 2.4 * k, hy + ry + 2.8 * k),
                       (hx, hy + ry + 3.6 * k), (hx - rx - 2.4 * k, hy + ry + 2.8 * k)], "hood", 1.35, "hood_cape", 1, round_px=1.2)
        else:
            F.ellipse((hx - 0.6 * k, hy - 0.4 * k), rx + 0.75 * k, ry + 0.95 * k, "hood", 0.9, "hood", 1, max_x=hx + rx * 0.55)
            F.polygon([(hx - rx - 1.8 * k, hy + ry * 0.5), (hx + 0.6 * k, hy + ry * 0.7), (hx + 1.6 * k, hy + ry + 2.6 * k),
                       (hx - rx - 2.2 * k, hy + ry + 3.0 * k)], "hood", 1.35, "hood_cape", 1, round_px=1.2)
            F.capsule((hx - rx - 0.2 * k, hy - 0.8 * k), (hx - rx - 1.8 * k - J.get("trail", 0.0) * 0.8, hy + ry + 4.4 * k), 0.9 * k, 0.55 * k,
                      "hood", 0.85, "liripipe", 1, shade=-0.04)
    elif tier in (2, 4):
        _coif(F, J)
    if tier == 2:
        # The brim sits on the brow, above the eyes; from above we see its top, a crescent in
        # front of the dome. The coif frames the face and its aventail covers the shoulders.
        brim_y = hy - 1.95 * k
        if d == "right":
            F.ellipse((hx - 0.15 * k, brim_y), rx + 2.0 * k, 1.0 * k, "iron", 0.95, "brim", 1, shade=-0.04)
            F.ellipse((hx - 0.25 * k, brim_y - 0.2 * k), rx + 0.35 * k, 2.8 * k, "iron", 1.0, "dome", 1, max_y=brim_y + 0.1)
        else:
            F.ellipse((hx, brim_y), rx + 2.2 * k, 1.35 * k, "iron", 0.95, "brim", 1, shade=-0.04)
            F.ellipse((hx, brim_y - 0.25 * k), rx + 0.35 * k, 2.85 * k, "iron", 1.0, "dome", 1, max_y=brim_y + 0.1)
    elif tier == 4:
        # The Shieldbearer's nasal helm (Norman, 11th-12th century): a tall conical skull, its apex
        # tipped a little forward, a brow band, and a nasal bar down over the nose, worn over
        # the mail coif. The face stays open either side of the bar.
        brow = hy - 1.25 * k
        apex = hy - ry - 2.3 * k
        if d == "right":
            F.polygon([(hx - rx - 0.5 * k, brow + 0.4 * k), (hx - rx * 0.7, hy - ry), (hx + 0.5 * k, apex), (hx + rx * 0.75, hy - ry * 0.7),
                       (hx + rx + 0.5 * k, brow + 0.4 * k)], "iron", 0.98, "cone", 1, round_px=1.0, curve=0.6)
            F.ellipse((hx, brow + 0.3 * k), rx + 0.55 * k, 0.75 * k, "iron", 1.0, "band", 1, shade=-0.03)
            F.polygon([(hx + rx - 0.1 * k, brow), (hx + rx + 0.7 * k, brow), (hx + rx + 0.75 * k, hy + 1.4 * k), (hx + rx + 0.1 * k, hy + 1.3 * k)],
                      "iron", 1.02, "nasal", 1, round_px=0.4)
        else:
            F.polygon([(hx - rx - 0.5 * k, brow + 0.4 * k), (hx - rx * 0.6, hy - ry * 0.9), (hx, apex), (hx + rx * 0.6, hy - ry * 0.9),
                       (hx + rx + 0.5 * k, brow + 0.4 * k)], "iron", 0.98, "cone", 1, round_px=1.1, curve=0.9)
            F.ellipse((hx, brow + 0.3 * k), rx + 0.6 * k, 0.8 * k, "iron", 1.0, "band", 1, shade=-0.03)
            if d == "down":
                F.polygon([(hx - 0.55 * k, brow), (hx + 0.55 * k, brow), (hx + 0.5 * k, hy + 1.5 * k), (hx - 0.5 * k, hy + 1.5 * k)],
                          "iron", 1.02, "nasal", 1, round_px=0.4)
    elif tier == 3:
        brow = hy - 0.9 * k
        if d == "up":
            F.ellipse((hx, hy - 0.4 * k), rx + 0.6 * k, ry + 0.2 * k, "bronze", 0.9, "helm", 1)
            # The neck guard flares out over the nape.
            F.polygon([(hx - rx - 0.3 * k, hy + 0.3 * k), (hx + rx + 0.3 * k, hy + 0.3 * k), (hx + rx + 1.1 * k, hy + ry + 0.9 * k),
                       (hx - rx - 1.1 * k, hy + ry + 0.9 * k)], "bronze", 0.94, "neckguard", 1, round_px=0.6)
        elif d == "down":
            F.ellipse((hx, hy - 0.4 * k), rx + 0.6 * k, ry + 0.2 * k, "bronze", 0.9, "helm", 1, max_y=brow)
            F.ellipse((hx, brow - 0.1 * k), rx + 0.8 * k, 0.75 * k, "bronze", 0.95, "brow_ridge", 1, shade=0.04)
            for sx in (-1, 1):
                F.polygon([(hx + sx * (rx + 0.6 * k), brow), (hx + sx * (rx - 1.0 * k), brow + 0.3 * k), (hx + sx * (rx - 1.1 * k), hy + ry * 0.55),
                           (hx + sx * (rx - 0.5 * k), hy + ry * 0.9), (hx + sx * (rx + 0.4 * k), hy + ry * 0.6)], "bronze", 0.96, "cheek%d" % sx, 1, round_px=0.5)
        else:
            F.ellipse((hx, hy - 0.4 * k), rx + 0.6 * k, ry + 0.2 * k, "bronze", 0.9, "helm", 1, max_y=brow + 0.2)
            F.ellipse((hx - 0.6 * k, hy), rx + 0.2 * k, ry + 0.3 * k, "bronze", 0.88, "helm_back", 1, max_x=hx + 0.3)
            F.ellipse((hx + 0.5 * k, brow), rx * 0.75, 0.7 * k, "bronze", 0.95, "brow_ridge", 1, shade=0.04)
            F.polygon([(hx - rx - 0.2 * k, hy), (hx - rx + 0.6 * k, hy), (hx - rx - 0.4 * k, hy + ry + 0.8 * k), (hx - rx - 1.6 * k, hy + ry + 0.6 * k)],
                      "bronze", 0.93, "neckguard", 1, round_px=0.5)
            F.polygon([(hx - 0.3, brow), (hx + 1.0 * k, brow + 0.2), (hx + 0.9 * k, hy + ry * 0.8), (hx - 0.2, hy + ry * 0.9)], "bronze", 0.96, "cheek", 1, round_px=0.5)
        # The crest runs front to back; seen end-on (front or back) it is a narrow ridge.
        top = hy - ry - 0.2 * k
        if d == "right":
            F.polygon([(hx + rx * 0.6, top + 0.9 * k), (hx + rx * 0.3, top - 0.9 * k), (hx - 0.4 * k, top - 1.5 * k), (hx - rx * 0.9, top - 0.9 * k),
                       (hx - rx - 1.1 * k, top + 0.9 * k), (hx - rx * 0.6, top + 1.0 * k), (hx, top + 0.6 * k)], "red", 1.0, "crest", 1, round_px=0.8)
        else:
            F.polygon([(hx - 0.75 * k, top - 1.5 * k), (hx + 0.75 * k, top - 1.5 * k), (hx + 0.85 * k, top + 1.1 * k), (hx - 0.85 * k, top + 1.1 * k)],
                      "red", 1.0, "crest", 1, round_px=0.6)


def _coif(F, J):
    """A mail coif framing the face, with its aventail spreading over the shoulders."""
    R = J["R"]
    d = J["dir"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    k = _k(J)
    if d == "down":
        F.ellipse((hx, hy + 0.6 * k), rx + 0.7 * k, ry + 1.1 * k, "mail", 0.86, "coif", 1, hole=((hx, hy + 0.65 * k), rx - 0.5 * k, ry - 0.35 * k))
    elif d == "up":
        F.ellipse((hx, hy + 0.6 * k), rx + 0.7 * k, ry + 1.1 * k, "mail", 0.86, "coif", 1)
    else:
        F.ellipse((hx - 0.5 * k, hy + 0.6 * k), rx + 0.6 * k, ry + 1.1 * k, "mail", 0.86, "coif", 1, max_x=hx + 0.7 * k)
    if d == "right":
        F.polygon([(hx - rx - 0.8 * k, hy + ry * 0.3), (hx + 0.6 * k, hy + ry * 0.8), (hx + 1.0 * k, hy + ry + 2.0 * k),
                   (hx - rx - 1.8 * k, hy + ry + 2.4 * k)], "mail", 1.35, "aventail", 1, round_px=1.0)
    else:
        F.polygon([(hx - rx - 1.2 * k, hy + ry * 0.55), (hx + rx + 1.2 * k, hy + ry * 0.55), (hx + rx + 2.4 * k, hy + ry + 2.3 * k),
                   (hx, hy + ry + 3.1 * k), (hx - rx - 2.4 * k, hy + ry + 2.3 * k)], "mail", 1.35, "aventail", 1, round_px=1.0)


def _sleeves(F, J, mat, z_off, grow, to_t=1.0, part="sleeve"):
    """Sleeves of a garment worn over the shirt (mail), from the shoulder down the upper arm."""
    R = J["R"]
    ar = R["arm_r"]
    for A in limbs(J, "arm"):
        sh, e = A["sh"], A["elbow"]
        z = A["z"] + z_off
        down = lerp(sh, e, 0.18)
        F.ellipse((down[0], down[1] + 0.2), ar[0] + 0.55 + grow, ar[0] + 0.45 + grow, mat, z - 0.04, part + "d_" + A["slot"], 1)
        F.capsule(sh, lerp(sh, e, to_t), ar[0] + grow, ar[0] * 0.8 + grow, mat, z, part + "_" + A["slot"], 1)


def draw_torso_gear(F, J, tier):
    """1 a sleeveless leather jerkin laced up the front; 2 the Gaolwarden mail and tabard: a
    mail hauberk with elbow sleeves under a belted, open-sided red tabard; 3 an imperial bronze
    muscle cuirass with layered shoulder lames and a skirt of leather strips (pteruges);
    4 (guards only) the Shieldbearer's red brigandine, brass-riveted, over a mail hauberk."""
    d = J["dir"]
    R = J["R"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    nk = J["neck"][0]
    if tier == 1:
        F.polygon(torso_points(J, widen=0.45, hem=2.8, flare=1.6), "leather", 0.6, "jerkin", 1, round_px=1.8, curve=0.6)
    elif tier == 2:
        F.polygon(torso_points(J, widen=0.35, hem=4.6, flare=1.4), "mail", 0.6, "mail", 1, round_px=1.4, curve=0.5)
        _sleeves(F, J, "mail", 0.12, 0.3, to_t=1.08, part="msleeve")
        hem = hy + 6.5
        if d == "right":
            # Open at the sides: the front and back panels show as strips, the mail between.
            c = R["side_chest"]
            front = [(chx + c * 0.2, shy - 1.2), (chx + c + 0.3, shy + 1.6), (hx + R["side_waist"] + 0.5, hy - 2.0),
                     (hx + R["side_waist"] + 1.0, hem), (hx + 0.6, hem), (hx + 0.4, hy - 2.0), (chx + 0.3, shy + 2.0)]
            back = [(chx - c * 0.5, shy - 1.0), (chx - c - 0.3, shy + 1.0), (hx - R["side_waist"] - 0.6, hy - 2.0),
                    (hx - R["side_waist"] - 1.0, hem), (hx - 1.6, hem), (hx - 1.4, hy - 2.0), (chx - 1.4, shy + 2.0)]
            for nm, pts in (("tabard_f", front), ("tabard_b", back)):
                F.polygon(swayed(J, pts, hy, hem, 0.5), "red", 0.72, nm, 1, round_px=0.9, curve=0.3)
        else:
            w = R["chest_hw"] - 0.9
            pts = [(chx - w, shy - 1.0), (nk - 1.1, shy - 1.7), (nk + 1.1, shy - 1.7), (chx + w, shy - 1.0), (chx + w - 0.2, hy - 2.2),
                   (hx + w + 0.5, hem), (hx - w - 0.5, hem), (chx - w + 0.2, hy - 2.2)]
            F.polygon(swayed(J, pts, hy, hem, 0.5), "red", 0.72, "tabard", 1, round_px=1.1, curve=0.4)
    elif tier == 4:
        # The Shieldbearer's brigandine (15th century): small plates riveted inside a red cloth
        # coat, the rivet heads showing in rows of brass; a short skirt, over a mail hauberk
        # whose sleeves and hem show.
        F.polygon(torso_points(J, widen=0.3, hem=4.6, flare=1.4), "mail", 0.6, "mail", 1, round_px=1.4, curve=0.5)
        _sleeves(F, J, "mail", 0.12, 0.3, to_t=1.08, part="msleeve")
        F.polygon(torso_points(J, widen=0.65, hem=2.2, flare=1.8), "red", 0.66, "brigandine", 1, round_px=1.6, curve=0.9)
        # Small iron spaulders over the shoulder caps.
        ar = R["arm_r"][0]
        for s_ in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
            x, y = J[s_]
            F.ellipse((x, y + 0.2), ar + 0.75, ar + 0.2, "iron", 1.5, "spaulder_" + s_, 1)
    elif tier == 3:
        F.polygon(torso_points(J, widen=0.55, hem=-0.6), "bronze", 0.6, "cuirass", 1, round_px=2.6, curve=0.9)
        # A short skirt of leather strips (pteruges) under the cuirass.
        if d != "right":
            w = R["hip_hw"] + 2.0
            for i in range(5):
                x0 = hx - w + i * (2 * w / 5)
                F.polygon([(x0 + 0.2, hy - 0.5), (x0 + 2 * w / 5 - 0.2, hy - 0.5), (x0 + 2 * w / 5 - 0.4, hy + 4.4), (x0 + 0.4, hy + 4.4)],
                          "leather", 0.55, "strip%d" % i, 1, round_px=0.6)
        else:
            w = R["side_waist"] + 0.8
            F.polygon([(hx - w, hy - 0.5), (hx + w, hy - 0.5), (hx + w + 0.3, hy + 4.2), (hx - w - 0.3, hy + 4.2)], "leather", 0.55, "strips", 1, round_px=0.6)
        # Two overlapping lames over each shoulder.
        ar = R["arm_r"][0]
        for s_ in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
            x, y = J[s_]
            F.ellipse((x, y + 1.5), ar + 0.75, 1.1, "bronze", 1.45, "lame_" + s_, 1)
            F.ellipse((x, y - 0.1), ar + 1.0, ar + 0.2, "bronze", 1.5, "pauldron_" + s_, 1)


def draw_hand_gear(F, J, tier):
    """0 broken shackles, 1 cloth wraps, 2 leather gloves with flared gauntlet cuffs,
    3 bronze hourglass gauntlets."""
    R = J["R"]
    ar, hr = R["arm_r"], R["hand_r"]
    for A in limbs(J, "arm"):
        z = A["z"] + 0.2
        e, h = A["elbow"], A["hand"]
        sl = A["slot"]
        if tier == 0:
            F.capsule(lerp(e, h, 0.62), lerp(e, h, 0.8), ar[1] + 0.7, ar[1] + 0.7, "dark_iron", z, "cuff_" + sl, 1)
        elif tier == 1:
            F.capsule(lerp(e, h, 0.35), h, ar[0] + 0.25, ar[1] + 0.3, "rags", z, "wrap_" + sl, 1)
            F.ellipse(h, hr + 0.25, hr + 0.25, "rags", z + 0.05, "wraph_" + sl, 1)
        elif tier == 2:
            F.capsule(lerp(e, h, 0.45), lerp(e, h, 0.78), ar[0] + 0.7, ar[1] + 0.45, "leather", z, "glovec_" + sl, 1)
            F.capsule(lerp(e, h, 0.75), h, ar[1] + 0.35, ar[1] + 0.3, "dark_leather", z + 0.02, "glove_" + sl, 1)
            F.ellipse(h, hr + 0.3, hr + 0.35, "dark_leather", z + 0.05, "gloveh_" + sl, 1)
        else:
            F.capsule(lerp(e, h, 0.32), lerp(e, h, 0.76), ar[0] + 0.9, ar[1] + 0.45, "bronze", z, "gauntc_" + sl, 1)
            F.capsule(lerp(e, h, 0.74), h, ar[1] + 0.5, ar[1] + 0.45, "bronze", z + 0.02, "gaunt_" + sl, 1)
            F.ellipse(h, hr + 0.45, hr + 0.45, "bronze", z + 0.05, "gaunth_" + sl, 1)


def draw_foot_gear(F, J, tier):
    """1 rag leg-wraps (winingas), cross-gartered; 2 calf-high leather boots with turned-down
    tops; 3 iron greaves with knee cops (poleyns) and sabatons."""
    R = J["R"]
    lr = R["leg_r"]
    for L in limbs(J, "leg"):
        z = L["z"] + 0.25
        k, f = L["knee"], L["foot"]
        sl = L["slot"]
        if tier == 1:
            F.capsule(lerp(k, f, 0.12), f, lr[0] * 0.72 + 0.35, lr[1] + 0.35, "rags", z, "wrap_" + sl, 1)
            draw_foot(F, J, L, "rags", 1, z + 0.05, "wrapf_" + sl, grow=0.3)
        elif tier == 2:
            F.capsule(lerp(k, f, 0.4), f, lr[0] * 0.86 + 0.5, lr[1] + 0.5, "dark_leather", z, "boot_" + sl, 1)
            F.capsule(lerp(k, f, 0.36), lerp(k, f, 0.48), lr[0] * 0.86 + 0.75, lr[0] * 0.8 + 0.7, "leather", z + 0.03, "bootcuff_" + sl, 1)
            draw_foot(F, J, L, "dark_leather", 1, z + 0.05, "bootf_" + sl, grow=0.4)
        else:
            F.capsule(lerp(k, f, 0.05), f, lr[0] * 0.86 + 0.6, lr[1] + 0.55, "iron", z, "greave_" + sl, 1)
            F.ellipse(k, lr[0] * 0.9 + 0.5, lr[0] * 0.8 + 0.3, "iron", z + 0.1, "kneecop_" + sl, 1)
            # The poleyn's wing guards the outside of the knee.
            if J["dir"] != "right":
                out = -1 if sl == "l" else 1
                F.ellipse((k[0] + out * (lr[0] * 0.9 + 0.3), k[1] + 0.2), 0.9, 1.3, "iron", z + 0.08, "kneewing_" + sl, 1)
            draw_foot(F, J, L, "dark_iron", 1, z + 0.05, "sabaton_" + sl, grow=0.45)


def draw_weapon(F, J, tier):
    """The weapon in his hand (tier = index in weapons.TIERS), held to suit the pose."""
    weapons.draw_held(F, J, weapons.TIERS[tier])


GEAR = {"back": draw_back, "head": draw_head_gear, "torso": draw_torso_gear, "hands": draw_hand_gear, "feet": draw_foot_gear,
        "weapon": draw_weapon}


def _tone_of(mat):
    return {c: i for i, c in enumerate(RGB[mat])}


def _shift(img, x, y, mat, step, lo=0):
    """Move the pixel at (x, y) `step` tones along its ramp, if it's made of `mat`."""
    t = _tone_of(mat).get(tuple(int(v) for v in img[y, x, :3]))
    if t is None:
        return
    n = len(RGB[mat])
    img[y, x, :3] = RGB[mat][max(lo, min(n - 1, t + step))]


def _mail_texture(img, on, ref_y):
    """Rows of rings: every other row (counted from the chest, so the pattern moves with the
    body and never shimmers) a tone darker. A checker of rings reads as dither noise."""
    H, W = on.shape
    tones = _tone_of("mail")
    for y in range(H):
        for x in range(W):
            if not on[y, x]:
                continue
            t = tones.get(tuple(int(v) for v in img[y, x, :3]))
            if t is None:
                continue
            # Only the lit and mid tones carry the rows; shadow stays a quiet mass.
            if (y - ref_y) % 2 == 0 and t >= 4:
                img[y, x, :3] = RGB["mail"][t - 1]


def gear_details(img, P, J, slot, tier):
    """Hand-placed touches on a gear layer: lacing, belts, rivets, the key, trims, cross-garters."""
    d = J["dir"]
    on = P.mask(layer=1)
    if slot == "weapon":
        weapons.held_details(img, J, weapons.TIERS[tier], on=on)
        return
    def p(x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x]:
            put(img, x, y, c)
    R = J["R"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    ref = int(round(shy))
    k = _k(J)
    if (slot == "torso" and tier in (2, 4)) or (slot == "head" and tier in (2, 4)):
        _mail_texture(img, on, ref)
    if slot == "torso" and tier == 4:
        # Rows of brass rivet heads (each row a plate's edge), staggered, bright on the lit side;
        # a belt; and, facing you, the two halves meeting down the front.
        reds = _tone_of("red")
        H, W = on.shape
        for y in range(H):
            if (y - ref) % 3 != 1:
                continue
            for x in range(W):
                if not on[y, x]:
                    continue
                t = reds.get(tuple(int(v) for v in img[y, x, :3]))
                if t is None or (x + (y - ref) // 3 * 2) % 3 != 0:
                    continue
                img[y, x, :3] = col("gold", 5 if t >= 4 else (3 if t >= 2 else 2))
        y = hy - 2.0
        hw = R["waist_hw"] + 0.8 if d != "right" else R["side_waist"] + 0.8
        for x in np.arange(hx - hw, hx + hw + 0.5, 1.0):
            p(x, y, col("dark_leather", 2))
        if d == "down":
            p(hx, y, col("iron", 5))
            for yy in range(int(round(shy - 0.5)), int(round(hy - 2.5))):
                p(chx, yy, col("red", 1))
    if slot == "torso" and tier == 1 and d != "up":
        # Laced up the front: a dark gap with the lacing crossing it; a belt with a buckle.
        lx = chx + (0.0 if d == "down" else R["side_chest"] - 0.6)
        for yy in range(int(round(shy - 0.5)), int(round(hy - 2.5))):
            p(lx, yy, col("leather", 1))
            if (yy - ref) % 2 == 0:
                p(lx + (-1 if d == "down" else 0), yy, col("linen", 4))
                if d == "down":
                    p(lx + 1, yy, col("linen", 3))
        y = hy - 2.0
        hw = R["waist_hw"] + 0.6 if d == "down" else R["side_waist"] + 0.5
        for x in np.arange(hx - hw, hx + hw + 0.5, 1.0):
            p(x, y, col("dark_leather", 2))
        if d == "down":
            p(hx, y, col("iron", 5))
    if slot == "torso" and tier == 1 and d == "up":
        for yy in range(int(round(shy)), int(round(hy - 1))):
            p(chx, yy, col("leather", 2))                              # the back seam
    if slot == "torso" and tier == 2:
        # A belt over the tabard, the Gaolwarden's key on the breast (and the back), a hem trim.
        y = hy - 2.0
        if d == "right":
            for x in np.arange(hx - R["side_waist"] - 1, hx + R["side_waist"] + 1.5, 1.0):
                p(x, y, col("dark_leather", 2))
        else:
            for x in np.arange(hx - R["waist_hw"] - 0.6, hx + R["waist_hw"] + 1.0, 1.0):
                p(x, y, col("dark_leather", 2))
            if d == "down":
                p(hx, y, col("iron", 5))
        if d == "down":
            kx, ky = chx, shy + 2.5
            for (ox, oy) in ((0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (0, 3), (0, 4), (1, 4), (1, 3)):
                p(kx - 0.5 + ox, ky + oy, col("gold", 4 if oy < 2 else 3))
        for xx in range(int(chx - 7), int(chx + 8)):
            for yy in range(int(round(hy + 5.5)), int(round(hy + 7.5))):
                if 0 <= yy < img.shape[0] and on[yy, xx] and yy + 1 < img.shape[0] and not on[yy + 1, xx]:
                    _shift(img, xx, yy, "red", -2)                     # a dark hem
    if slot == "torso" and tier == 3:
        if d == "down":
            # The sculpted chest: a sternum line and the curve under the pectorals.
            for yy in range(int(round(shy + 0.5)), int(round(shy + 6.5))):
                p(chx, yy, col("bronze", 2))
            for dx in (1, 2, 3):
                p(chx - dx, shy + 3.0 + dx * 0.3, col("bronze", 2)); p(chx + dx, shy + 3.0 + dx * 0.3, col("bronze", 2))
            # The relic's Rift-glass inset at the breastbone.
            p(chx, shy + 1.5, col("rift", 4)); p(chx, shy + 2.5, col("rift", 3)); p(chx - 1, shy + 2.0, col("rift", 2)); p(chx + 1, shy + 2.0, col("rift", 2))
        if d == "down":
            for xx in range(int(hx - 4), int(hx + 5)):
                if (xx % 2) == 0:
                    p(xx, hy + 0.0, col("bronze", 5))                  # studs on the pteruges
    if slot == "head" and tier == 4 and d != "right":
        # The cone is forged from segments: a lit ridge runs up the middle to the apex.
        hx_, hy_ = J["head"]
        rx, ry = R["head_r"]
        for yy in range(int(round(hy_ - ry - 1.8 * k)), int(round(hy_ - 1.9 * k))):
            p(hx_ - 0.4, yy, col("iron", 6))
    if slot == "head" and tier == 2:
        hx_, hy_ = J["head"]
        rx, ry = R["head_r"]
        if d != "right":
            # The raised ridge down the middle of the crown.
            for yy in range(int(round(hy_ - 4.2 * k)), int(round(hy_ - 2.4 * k))):
                p(hx_ - 0.4, yy, col("iron", 6))
    if slot == "back" and tier in (2, 4):
        if d == "down":
            # The brooch pinning the cloak on the right shoulder (the screen's left).
            nk = J["neck"][0]
            p(nk - 2.2, shy - 1.2, col("gold", 5)); p(nk - 1.6, shy - 1.0, col("gold", 3))
        elif d == "up":
            # Folds falling from the shoulders.
            for ox in (-3.0, 0.0, 3.0):
                for yy in range(int(round(shy + 3)), int(round(min(hy + 9.5, R["ground"] - 3)))):
                    p(chx + ox + (yy - shy) * 0.08 * (1 if ox > 0 else -1 if ox < 0 else 0), yy, col("red", 2))
            p(chx, shy + 1, col("gold", 4))
    if slot == "back" and tier == 3:
        # Glowing runes along the mantle's hem, and a bronze trim.
        for i in range(-3, 4, 2):
            p(chx + i * 1.5, shy + 4.5 if d == "up" else shy + 3.0, col("rift", 4))
    if slot == "hands" and tier == 0:
        for A in limbs(J, "arm"):
            if A["slot"] in ("near", "l" if d == "down" else "r"):
                e, h = A["elbow"], A["hand"]
                c = lerp(e, h, 0.72)
                for i in range(1, 4):
                    p(c[0] + (0.5 if i % 2 else -0.5), c[1] + 1.0 + i, col("iron", 4 if i % 2 else 2))   # a dangling chain
    if slot == "feet" and tier == 1:
        # Cross-gartering: leather thongs winding down the wraps.
        for L in limbs(J, "leg"):
            kk, f = L["knee"], L["foot"]
            for i in range(3):
                c = lerp(kk, f, 0.25 + i * 0.22)
                p(c[0] - 0.7, c[1], col("dark_leather", 2)); p(c[0] + 0.3, c[1] + 1, col("dark_leather", 2))   # one diagonal turn
    if slot == "feet" and tier == 3:
        for L in limbs(J, "leg"):
            c = lerp(L["knee"], L["foot"], 0.55)
            p(c[0] - 0.8, c[1], col("dark_leather", 2)); p(c[0] + 0.2, c[1], col("dark_leather", 2))   # a strap and buckle

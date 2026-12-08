"""The human body and its gear, drawn with sprite_engine on a people.py skeleton.

Layer ids inside a frame: 0 = the body, 1 = the gear layer being made. A gear layer's image
keeps only its own frontmost pixels, so layers stack in the game exactly as rendered here.
"""
import math
import numpy as np
from sprite_engine import Frame, put, col, lerp, add, RGB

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
EYES = {"dark": (58, 40, 40), "red": (170, 60, 50), "ember": (240, 170, 80), "rift": (150, 240, 210), "wild": (220, 210, 190)}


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
            F.polygon([(fx - fl * 0.3 - g, fy - fh * 0.6), (fx + fl * 0.35, fy - fh * 0.5 - g), (fx + fl * 0.95 + g, fy + fh * 0.6),
                       (fx + fl * 0.85 + g, fy + fh + 0.2 + g), (fx - fl * 0.35 - g, fy + fh + 0.2 + g)], mat, z, part, layer, round_px=0.6)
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
        if look["beard"]:
            F.polygon([(hx - rx + 0.3, hy + 0.6), (hx + rx - 0.3, hy + 0.6), (hx + rx - 0.6, hy + 2.4), (hx + 1.0, hy + ry + 0.9),
                       (hx - 1.0, hy + ry + 0.9), (hx - rx + 0.6, hy + 2.4)], beard_mat, 0.65, "beard", layer, round_px=0.8)
    elif d == "up":
        if style != "bald":
            F.ellipse((hx, hy - 0.3), rx + 0.3, ry * 0.95, hair, 0.7, "hair", layer)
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
        if look["beard"]:
            F.polygon([(hx - 0.5, hy + 1.2), (hx + rx - 0.2, hy + 1.4), (hx + rx - 0.8, hy + ry + 0.6), (hx - 0.2, hy + ry + 0.2)],
                      beard_mat, 0.62, "beard", layer, round_px=0.7)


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
    if d == "down":
        ey = hy + 0.1
        sep = 1.3 if not big else 1.8
        for sx in (-1, 1):
            ex = hx + sx * sep
            if big:
                p(ex, ey - 1.0, col(skin, 2))                            # brow shadow (big heads only)
            p(ex, ey, col(skin, 3) if J.get("blink") else eye)        # a blink now and then
            if big:
                p(ex - sx, ey, col(skin, 2))
        p(hx, hy + 1.2, col(skin, 2))                     # shadow under the nose
        if not look["beard"]:
            p(hx, hy + 2.3, col(skin, 2))                 # the mouth
    elif d == "right":
        ex = hx + rx - 1.4
        p(ex, hy + 0.1, col(skin, 3) if J.get("blink") else eye)
        if not look["beard"]:
            p(hx + rx - 0.4, hy + 2.2, col(skin, 2))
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
# Each draws its parts with layer=1 just in front of the body parts it covers.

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
    w = R["shoulder_hw"] + width
    pts = [(chx - w + 0.8, shy - 1.2), (chx + w - 0.8, shy - 1.2), (chx + w + 0.8, shy + 1.5), (chx + w + 1.6, bottom - 1)]
    if ragged:
        n = 6
        for i in range(n + 1):
            x = chx + w + 1.6 - (2 * w + 3.2) * i / n
            pts.append((x, bottom - (1.4 if i % 2 else 0)))
    else:
        pts += [(chx - w - 1.6, bottom)]
    pts += [(chx - w - 1.6, bottom - 1), (chx - w - 0.8, shy + 1.5)]
    return swayed(J, pts, shy + 1, bottom)


def draw_back(F, J, tier):
    """1 tattered cloak, 2 Gaolwarden's red cloak, 3 Rift-teal mantle."""
    d = J["dir"]
    mat = {1: "hood", 2: "red", 3: "teal"}[tier]
    length = {1: 6.0, 2: 9.5, 3: 2.5}[tier]
    z = 1.6 if d == "up" else -1.6
    F.polygon(_cloak_points(J, length, 0.6 if tier != 3 else 1.4, tier == 1), mat, z, "cloak", 1, round_px=2.0, curve=0.7)
    if tier == 3 and d != "up":
        # The mantle wraps over the shoulders.
        for s in ("l", "r") if d != "right" else ("near",):
            key = "sh_" + s
            if key in J:
                F.ellipse((J[key][0], J[key][1] - 0.3), 3.0, 2.2, "teal", 1.6, "mantle_" + s, 1)


def draw_head_gear(F, J, tier):
    """1 a wool hood, 2 a kettle hat over a mail coif, 3 an old imperial bronze helm with a crest."""
    R = J["R"]
    d = J["dir"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    k = rx / 3.2                          # everything scales with the head
    if tier == 1:
        # A hood with a shoulder cape: it frames the face and falls over the shoulders.
        if d == "up":
            F.ellipse((hx, hy - 0.2), rx + 0.7 * k, ry + 0.5 * k, "hood", 0.9, "hood", 1)
            F.polygon([(hx - rx - 1.6 * k, hy + ry * 0.6), (hx + rx + 1.6 * k, hy + ry * 0.6), (hx + rx + 2.4 * k, hy + ry + 3.2 * k),
                       (hx, hy + ry + 4.6 * k), (hx - rx - 2.4 * k, hy + ry + 3.2 * k)], "hood", 0.92, "hood_cape", 1, round_px=1.2)
        elif d == "down":
            F.ellipse((hx, hy + 0.1), rx + 0.7 * k, ry + 0.6 * k, "hood", 0.9, "hood", 1, hole=((hx, hy + 0.9 * k), rx - 0.4 * k, ry - 0.3 * k))
            F.polygon([(hx - rx - 1.6 * k, hy + ry * 0.7), (hx + rx + 1.6 * k, hy + ry * 0.7), (hx + rx + 2.4 * k, hy + ry + 2.8 * k),
                       (hx, hy + ry + 3.6 * k), (hx - rx - 2.4 * k, hy + ry + 2.8 * k)], "hood", 0.92, "hood_cape", 1, round_px=1.2)
        else:
            F.ellipse((hx - 0.6 * k, hy - 0.1), rx + 0.6 * k, ry + 0.6 * k, "hood", 0.9, "hood", 1, max_x=hx + rx * 0.55)
            F.polygon([(hx - rx - 1.8 * k, hy + ry * 0.5), (hx + 0.6 * k, hy + ry * 0.7), (hx + 1.6 * k, hy + ry + 2.6 * k),
                       (hx - rx - 2.2 * k, hy + ry + 3.0 * k)], "hood", 0.92, "hood_cape", 1, round_px=1.2)
    elif tier == 2:
        # A mail coif round the face and neck, and a broad-brimmed iron kettle hat on top.
        brow = hy - 1.0 * k
        if d == "down":
            F.ellipse((hx, hy + 0.6 * k), rx + 0.7 * k, ry + 1.2 * k, "iron", 0.86, "coif", 1, hole=((hx, hy + 0.7 * k), rx - 0.55 * k, ry - 0.2 * k))
        elif d == "up":
            F.ellipse((hx, hy + 0.6 * k), rx + 0.7 * k, ry + 1.2 * k, "iron", 0.86, "coif", 1)
        else:
            F.ellipse((hx - 0.5 * k, hy + 0.6 * k), rx + 0.6 * k, ry + 1.2 * k, "iron", 0.86, "coif", 1, max_x=hx + 0.6 * k)
        F.ellipse((hx, brow), rx + 0.2 * k, ry * 0.85, "iron", 0.92, "dome", 1, max_y=brow + 0.2)
        F.ellipse((hx, brow + 0.3 * k), rx + 2.0 * k, 0.85 * k, "dark_iron", 0.95, "brim", 1)
    elif tier == 3:
        # An old imperial helm: bronze bowl, swept cheek plates, a crest of red horsehair.
        brow = hy - 0.7 * k
        if d == "up":
            F.ellipse((hx, hy - 0.3), rx + 0.6 * k, ry + 0.2 * k, "bronze", 0.9, "helm", 1)
            F.polygon([(hx - rx - 0.4 * k, hy + 0.4), (hx + rx + 0.4 * k, hy + 0.4), (hx + rx + 0.2, hy + ry + 1.0 * k), (hx - rx - 0.2, hy + ry + 1.0 * k)], "bronze", 0.92, "neckguard", 1, round_px=0.6)
        elif d == "down":
            F.ellipse((hx, hy - 0.3), rx + 0.6 * k, ry + 0.2 * k, "bronze", 0.9, "helm", 1, max_y=brow)
            for sx in (-1, 1):
                F.polygon([(hx + sx * (rx + 0.6 * k), brow - 0.4), (hx + sx * (rx - 1.1 * k), brow - 0.1), (hx + sx * (rx - 1.0 * k), hy + ry * 0.75),
                           (hx + sx * (rx + 0.3 * k), hy + ry * 0.6)], "bronze", 0.94, "cheek%d" % sx, 1, round_px=0.5)
        else:
            F.ellipse((hx, hy - 0.3), rx + 0.6 * k, ry + 0.2 * k, "bronze", 0.9, "helm", 1, max_y=brow + 0.2)
            F.ellipse((hx - 0.6 * k, hy), rx + 0.2 * k, ry + 0.3 * k, "bronze", 0.88, "helm_back", 1, max_x=hx + 0.3)
            F.polygon([(hx - 0.3, brow - 0.3), (hx + 1.0 * k, brow), (hx + 0.9 * k, hy + ry * 0.8), (hx - 0.2, hy + ry * 0.9)], "bronze", 0.94, "cheek", 1, round_px=0.5)
        if d == "right":
            F.polygon([(hx - rx - 1.2 * k, hy - 0.6 * k), (hx - rx * 0.8, hy - ry - 1.0 * k), (hx + 0.6 * k, hy - ry - 1.8 * k), (hx + rx * 0.7, hy - ry - 0.6 * k),
                       (hx + rx * 0.4, hy - ry + 0.2), (hx - 0.4, hy - ry - 0.4 * k), (hx - rx - 0.5 * k, hy - 1.0 * k)], "red", 1.0, "crest", 1, round_px=0.8)
        else:
            F.polygon([(hx - 0.8 * k, hy - ry - 2.2 * k), (hx + 0.8 * k, hy - ry - 2.2 * k), (hx + 0.9 * k, hy - ry * 0.4), (hx - 0.9 * k, hy - ry * 0.4)], "red", 1.0, "crest", 1, round_px=0.6)


def draw_torso_gear(F, J, tier):
    """1 leather jerkin, 2 mail under a Gaolwarden tabard, 3 bronze cuirass with pauldrons."""
    d = J["dir"]
    if tier == 1:
        F.polygon(torso_points(J, widen=0.5, hem=0.2), "leather", 0.6, "jerkin", 1, round_px=2.0, curve=0.6)
    elif tier == 2:
        F.polygon(torso_points(J, widen=0.4, hem=1.0), "iron", 0.6, "mail", 1, round_px=1.6, curve=0.6)
        R = J["R"]
        chx, shy = J["chest"]
        hx, hy = J["hip"]
        if d == "right":
            w = R["side_chest"] - 0.8
            F.polygon([(chx - w, shy - 0.5), (chx + w, shy - 0.5), (hx + w + 0.6, hy + 5.0), (hx - w - 0.2, hy + 5.0)], "red", 0.7, "tabard", 1, round_px=1.2, curve=0.4)
        else:
            w = R["chest_hw"] - 2.2
            F.polygon([(chx - w, shy - 0.8), (chx + w, shy - 0.8), (hx + w - 0.2, hy + 5.5), (hx - w + 0.2, hy + 5.5)], "red", 0.7, "tabard", 1, round_px=1.2, curve=0.4)
        for s in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
            F.ellipse((J[s][0], J[s][1] + 0.3), R["arm_r"][0] + 0.7, R["arm_r"][0] + 0.5, "iron", 1.4, "mailsh_" + s, 1)
    elif tier == 3:
        F.polygon(torso_points(J, widen=0.6, hem=-0.8), "bronze", 0.6, "cuirass", 1, round_px=2.6, curve=0.9)
        R = J["R"]
        hx, hy = J["hip"]
        # A short skirt of leather strips (pteruges) under the cuirass.
        if d != "right":
            w = R["hip_hw"] + 2.0
            for i in range(5):
                x0 = hx - w + i * (2 * w / 5)
                F.polygon([(x0 + 0.2, hy), (x0 + 2 * w / 5 - 0.2, hy), (x0 + 2 * w / 5 - 0.4, hy + 4.2), (x0 + 0.4, hy + 4.2)], "leather", 0.55, "strip%d" % i, 1, round_px=0.6)
        else:
            w = R["side_waist"] + 0.8
            F.polygon([(hx - w, hy), (hx + w, hy), (hx + w, hy + 4), (hx - w, hy + 4)], "leather", 0.55, "strips", 1, round_px=0.6)
        for s in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
            F.ellipse((J[s][0], J[s][1] - 0.1), R["arm_r"][0] + 1.0, R["arm_r"][0] + 0.25, "bronze", 1.5, "pauldron_" + s, 1)


def draw_hand_gear(F, J, tier):
    """0 broken shackles, 1 cloth wraps, 2 leather gloves, 3 bronze gauntlets."""
    R = J["R"]
    ar, hr = R["arm_r"], R["hand_r"]
    for A in limbs(J, "arm"):
        z = A["z"] + 0.2
        e, h = A["elbow"], A["hand"]
        if tier == 0:
            cuff = lerp(e, h, 0.72)
            F.capsule(lerp(e, h, 0.62), lerp(e, h, 0.8), ar[1] + 0.7, ar[1] + 0.7, "dark_iron", z, "cuff_" + A["slot"], 1)
        elif tier == 1:
            F.capsule(lerp(e, h, 0.35), h, ar[0] + 0.25, ar[1] + 0.3, "rags", z, "wrap_" + A["slot"], 1)
            F.ellipse(h, hr + 0.25, hr + 0.25, "rags", z + 0.05, "wraph_" + A["slot"], 1)
        elif tier == 2:
            F.capsule(lerp(e, h, 0.55), h, ar[0] + 0.45, ar[1] + 0.3, "dark_leather", z, "glove_" + A["slot"], 1)
            F.ellipse(h, hr + 0.3, hr + 0.35, "dark_leather", z + 0.05, "gloveh_" + A["slot"], 1)
        else:
            F.capsule(lerp(e, h, 0.3), h, ar[0] + 0.7, ar[1] + 0.5, "bronze", z, "gaunt_" + A["slot"], 1)
            F.ellipse(h, hr + 0.45, hr + 0.45, "bronze", z + 0.05, "gaunth_" + A["slot"], 1)


def draw_foot_gear(F, J, tier):
    """1 rag wraps, 2 leather boots, 3 iron greaves."""
    R = J["R"]
    lr = R["leg_r"]
    for L in limbs(J, "leg"):
        z = L["z"] + 0.25
        k, f = L["knee"], L["foot"]
        if tier == 1:
            F.capsule(lerp(k, f, 0.6), f, lr[1] + 0.35, lr[1] + 0.3, "rags", z, "wrap_" + L["slot"], 1)
            draw_foot(F, J, L, "rags", 1, z + 0.05, "wrapf_" + L["slot"], grow=0.3)
        elif tier == 2:
            F.capsule(lerp(k, f, 0.42), f, lr[0] * 0.86 + 0.5, lr[1] + 0.5, "dark_leather", z, "boot_" + L["slot"], 1)
            draw_foot(F, J, L, "dark_leather", 1, z + 0.05, "bootf_" + L["slot"], grow=0.4)
        else:
            F.capsule(lerp(k, f, 0.05), f, lr[0] * 0.86 + 0.6, lr[1] + 0.55, "iron", z, "greave_" + L["slot"], 1)
            F.ellipse(k, lr[0] * 0.9 + 0.5, lr[0] * 0.8 + 0.3, "iron", z + 0.1, "kneecop_" + L["slot"], 1)
            draw_foot(F, J, L, "dark_iron", 1, z + 0.05, "sabaton_" + L["slot"], grow=0.45)


GEAR = {"back": draw_back, "head": draw_head_gear, "torso": draw_torso_gear, "hands": draw_hand_gear, "feet": draw_foot_gear}


def gear_details(img, P, J, slot, tier):
    """Hand-placed touches on a gear layer: rivets, stitching, the key sigil, trims."""
    d = J["dir"]
    on = P.mask(layer=1)
    def p(x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x]:
            put(img, x, y, c)
    R = J["R"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    if slot == "torso" and tier == 1 and d != "up":
        # A shoulder strap with a buckle, and stitching down the front.
        for i in range(7):
            p(chx - 3.5 + i * 1.0 if d == "down" else chx - 1.5 + i * 0.4, shy - 0.5 + i * 1.1, col("dark_leather", 1))
        p(chx - 0.5 if d == "down" else chx + 0.3, shy + 3.0, col("iron", 5))
        for yy in range(int(shy + 2), int(hy)):
            if yy % 2 == 0:
                p(chx + (2.5 if d == "down" else 1.5), yy, col("leather", 1))
    if slot == "torso" and tier == 2:
        # Mail rings showing as a dotted texture, a key on the tabard, a trim along its hem.
        for yy in range(int(shy - 1), int(hy + 3)):
            for xx in range(int(chx - 9), int(chx + 10)):
                if (xx + yy) % 2 == 0 and on[yy % img.shape[0], xx % img.shape[1]] and tuple(img[yy, xx, :3]) in [col("iron", i) for i in range(2, 6)]:
                    c = img[yy, xx, :3].astype(int)
                    img[yy, xx, :3] = np.clip(c - 22, 0, 255)
        if d == "down":
            kx, ky = chx, shy + 3
            for (ox, oy) in ((0, 0), (1, 0), (0, 1), (1, 1), (0, 2), (0, 3), (0, 4), (1, 4), (1, 3)):
                p(kx - 0.5 + ox, ky + oy, col("gold", 4 if oy < 2 else 3))
        if d != "up":
            for xx in range(int(chx - 6), int(chx + 7)):
                p(xx, hy + 5.0, col("gold", 3))
    if slot == "torso" and tier == 3 and d == "down":
        # A Rift-glass inset at the breastbone and an engraved line.
        p(chx, shy + 3.0, col("rift", 4)); p(chx, shy + 4.0, col("rift", 3)); p(chx - 1, shy + 3.5, col("rift", 2)); p(chx + 1, shy + 3.5, col("rift", 2))
        for xx in range(int(chx - 4), int(chx + 5)):
            p(xx, hy - 3.0, col("bronze", 2))
    if slot == "head" and tier == 2:
        # Rivets round the dome.
        hx_, hy_ = J["head"]
        rx, ry = R["head_r"]
        kk = rx / 3.2
        for k in range(-2, 3):
            p(hx_ + k * 1.4 * kk, hy_ - 1.0 * kk, col("iron", 5))
    if slot == "back" and tier == 2 and d == "up":
        p(chx, shy + 3, col("gold", 4)); p(chx, shy + 4, col("gold", 3)); p(chx - 1, shy + 3, col("gold", 3))
    if slot == "back" and tier == 3:
        # Glowing runes along the mantle's hem.
        for i in range(-3, 4, 2):
            p(chx + i * 1.5, shy + 4.5 if d == "up" else shy + 3.0, col("rift", 4))
    if slot == "hands" and tier == 0:
        for A in limbs(J, "arm"):
            if A["slot"] in ("near", "l" if d == "down" else "r"):
                e, h = A["elbow"], A["hand"]
                c = lerp(e, h, 0.72)
                for k in range(1, 4):
                    p(c[0] + (0.5 if k % 2 else -0.5), c[1] + 1.0 + k, col("iron", 4 if k % 2 else 2))   # a dangling chain

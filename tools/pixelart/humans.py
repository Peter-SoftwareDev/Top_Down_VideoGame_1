"""The human body and its gear, drawn with sprite_engine on a people.py skeleton.

Layer ids inside a frame: 0 = the body, 1 = the gear layer being made. A gear layer's image
keeps only its own frontmost pixels, so layers stack in the game exactly as rendered here.
"""
import math
import numpy as np
from sprite_engine import Frame, put, col, lerp, add, RGB

# What each body looks like.
LOOKS = {
    "prisoner": dict(skin="skin", hair="hair", hair_style="shaggy", tunic="rags", sleeve="rags", pants="rags_dark",
                     feet="skin", eyes="dark", beard=True, belt="rope", patches=True),
    "guard": dict(skin="skin_pale", hair="hair_dark", hair_style="cropped", tunic="grey_cloth", sleeve="grey_cloth",
                  pants="trousers", feet="dark_leather", eyes="red", beard=False, belt="leather", patches=False),
    "brute": dict(skin="skin_pale", hair="hair_dark", hair_style="bald", tunic="dark_leather", sleeve="skin_pale",
                  pants="dark_leather", feet="dark_leather", eyes="red", beard=True, belt="leather", patches=False),
    "smith": dict(skin="skin", hair="hair_dark", hair_style="cropped", tunic="soot", sleeve="skin", pants="dark_leather",
                  feet="dark_leather", eyes="ember", beard=True, belt="leather", patches=False),
    "touched": dict(skin="skin_pale", hair="hair_dark", hair_style="shaggy", tunic="grey_cloth", sleeve="grey_cloth",
                    pants="trousers", feet="skin_pale", eyes="rift", beard=False, belt=None, patches=True),
    "inmate": dict(skin="skin_dark", hair="hair_grey", hair_style="shaggy", tunic="rags_dark", sleeve="skin_dark",
                   pants="rags_dark", feet="skin_dark", eyes="wild", beard=True, belt=None, patches=True),
}
EYES = {"dark": (40, 28, 34), "red": (214, 72, 60), "ember": (255, 190, 90), "rift": (150, 240, 210), "wild": (240, 230, 210)}


def limbs(J, kind):
    return [l for l in J["limbs"] if l["kind"] == kind]


# --- The body ---------------------------------------------------------------------------------
def torso_points(J, widen=0.0, top=0.0, hem=0.0):
    """Outline of the trunk (shoulders to hips). `widen` puffs it out (for armour and coats),
    `hem` lengthens it below the hips (tunics, tabards)."""
    R = J["R"]
    d = J["dir"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    if d == "right":
        c, w = R["side_chest"] + widen, R["side_waist"] + widen
        return [(chx - c + 0.4, shy - 1.0 - top), (chx + c * 0.6, shy - 1.2 - top), (chx + c, shy + 2.5),
                (hx + w * 0.95, hy - 2.0), (hx + w + 0.3, hy + 1.5 + hem), (hx - w - 0.2, hy + 1.5 + hem),
                (hx - w - 0.4, hy - 2.5), (chx - c - 0.3, shy + 2.5)]
    sl, sr = J["sh_l"], J["sh_r"]
    c, w, hh = R["chest_hw"] + widen, R["waist_hw"] + widen, R["hip_hw"] + 1.8 + widen
    # Sloping shoulders: up from the arm sockets to the base of the neck.
    return [(sl[0] - 0.6 - widen * 0.6, sl[1] + 0.6 - top), (sl[0] + 1.6, sl[1] - 1.7 - top),
            (sr[0] - 1.6, sr[1] - 1.7 - top), (sr[0] + 0.6 + widen * 0.6, sr[1] + 0.6 - top),
            (chx + c, shy + 3.0), (hx + w, hy - 2.5), (hx + hh, hy + 1.6 + hem), (hx - hh, hy + 1.6 + hem),
            (hx - w, hy - 2.5), (chx - c, shy + 3.0)]


def draw_body(F, J, look, layer=0):
    R = J["R"]
    d = J["dir"]
    side = d == "right"
    lr, ar = R["leg_r"], R["arm_r"]
    for L in limbs(J, "leg"):
        z = L["z"]
        F.capsule(L["hip"], L["knee"], lr[0], lr[0] * 0.86, look["pants"], z, "thigh_" + L["slot"], layer)
        F.capsule(L["knee"], L["foot"], lr[0] * 0.86, lr[1], look["pants"], z + 0.05, "shin_" + L["slot"], layer)
        draw_foot(F, J, L, look["feet"], layer, z + 0.1, "foot_" + L["slot"])
    F.polygon(torso_points(J, hem=1.6 if look["tunic"] in ("rags", "rags_dark") else 0.6), look["tunic"], 0.0, "torso", layer,
              round_px=2.2, curve=0.55)
    # Neck and head.
    hx, hy = J["head"]
    F.capsule((J["neck"][0], J["neck"][1] - 1.0), (J["chest"][0], J["chest"][1] - 0.5), 1.7, 2.0, look["skin"], 0.1, "neck", layer, shade=-0.08)
    draw_head(F, J, look, layer)
    for A in limbs(J, "arm"):
        z = A["z"]
        F.capsule(A["sh"], A["elbow"], ar[0] + 0.3, ar[0], look["sleeve"], z, "upper_" + A["slot"], layer)
        F.capsule(A["elbow"], A["hand"], ar[0] * 0.95, ar[1], look["skin"], z + 0.05, "fore_" + A["slot"], layer)
        F.ellipse(A["hand"], R["hand_r"], R["hand_r"] * 1.05, look["skin"], z + 0.1, "hand_" + A["slot"], layer)


def draw_foot(F, J, L, mat, layer, z, part, grow=0.0):
    R = J["R"]
    fw, fh, fl = R["foot"]
    fx, fy = L["foot"]
    if J["dir"] == "right":
        # In profile the foot points forward; a kicking foot points along the leg.
        k = L["knee"]
        ang = math.atan2(fy - k[1], fx - k[0]) - math.pi / 2 if fy < J["R"]["ground"] - 4 else 0.0
        F.ellipse((fx + fl * 0.35 * math.cos(ang), fy + 0.7 + fl * 0.35 * math.sin(ang)), fl * 0.62 + grow, fh + grow, mat, z, part, layer, angle=ang)
    else:
        F.ellipse((fx, fy + 0.8), fw + grow, fh + 0.2 + grow, mat, z, part, layer)


def draw_head(F, J, look, layer):
    R = J["R"]
    d = J["dir"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    skin, hair = look["skin"], look["hair"]
    style = look["hair_style"]
    F.ellipse((hx, hy), rx, ry, skin, 0.5, "head", layer)
    if d == "down":
        F.ellipse((hx - rx - 0.1, hy + 0.6), 1.1, 1.6, skin, 0.45, "ear_l", layer, shade=-0.05)
        F.ellipse((hx + rx + 0.1, hy + 0.6), 1.1, 1.6, skin, 0.45, "ear_r", layer, shade=-0.05)
        if style == "shaggy":
            F.polygon([(hx - rx - 0.8, hy + 1.5), (hx - rx - 0.6, hy - 3), (hx - 2, hy - ry - 1.1), (hx + 2.5, hy - ry - 1.0),
                       (hx + rx + 0.8, hy - 2.5), (hx + rx + 0.9, hy + 1.8), (hx + rx - 1.2, hy - 1.3), (hx + 1.5, hy - 2.8),
                       (hx - 1.0, hy - 1.6), (hx - rx + 1.0, hy - 1.0)], hair, 0.7, "hair", layer, round_px=1.4)
        elif style == "cropped":
            F.polygon([(hx - rx - 0.4, hy - 0.5), (hx - rx + 0.2, hy - 3.5), (hx, hy - ry - 0.8), (hx + rx - 0.2, hy - 3.5),
                       (hx + rx + 0.4, hy - 0.5), (hx + rx - 0.8, hy - 2.2), (hx - rx + 0.8, hy - 2.2)], hair, 0.7, "hair", layer, round_px=1.2)
        if look["beard"]:
            F.polygon([(hx - rx + 0.6, hy + 1.0), (hx + rx - 0.6, hy + 1.0), (hx + rx - 1.0, hy + 3.2), (hx + 1.4, hy + ry + 0.8),
                       (hx - 1.4, hy + ry + 0.8), (hx - rx + 1.0, hy + 3.2)], look.get("beard_mat", "beard" if look["hair"] != "hair_grey" else "hair_grey"),
                      0.65, "beard", layer, round_px=1.2)
    elif d == "up":
        if style != "bald":
            F.ellipse((hx, hy - 0.2), rx + 0.4, ry + 0.2, hair, 0.7, "hair", layer)
            if style == "shaggy":
                F.polygon([(hx - rx, hy + 1), (hx + rx, hy + 1), (hx + rx - 0.5, hy + ry + 0.8), (hx - rx + 0.5, hy + ry + 0.8)], hair, 0.72, "hair2", layer, round_px=1.0)
        F.ellipse((hx - rx - 0.1, hy + 0.6), 1.0, 1.5, skin, 0.4, "ear_l", layer, shade=-0.08)
        F.ellipse((hx + rx + 0.1, hy + 0.6), 1.0, 1.5, skin, 0.4, "ear_r", layer, shade=-0.08)
    else:
        F.ellipse((hx + rx - 0.3, hy + 0.9), 1.1, 1.0, skin, 0.55, "nose", layer)
        F.ellipse((hx - 0.8, hy + 0.6), 1.0, 1.5, skin, 0.6, "ear_n", layer, shade=-0.06)
        if style == "shaggy":
            F.polygon([(hx - rx - 0.9, hy + 2.5), (hx - rx - 0.6, hy - 2.5), (hx - 1, hy - ry - 1.1), (hx + rx - 0.4, hy - ry + 0.4),
                       (hx + rx + 0.3, hy - 1.8), (hx + 1.5, hy - 2.3), (hx - 0.2, hy - 0.6), (hx - 1.6, hy + 1.8), (hx - 2.8, hy + 4.0)], hair, 0.7, "hair", layer, round_px=1.3)
        elif style == "cropped":
            F.polygon([(hx - rx - 0.4, hy + 1.5), (hx - rx, hy - 3), (hx, hy - ry - 0.8), (hx + rx - 0.6, hy - 3.2), (hx + 1.0, hy - 2.4),
                       (hx - 0.4, hy - 0.8), (hx - 1.8, hy + 2.0)], hair, 0.7, "hair", layer, round_px=1.1)
        if look["beard"]:
            F.polygon([(hx - 0.6, hy + 1.8), (hx + rx - 0.4, hy + 2.0), (hx + rx - 1.2, hy + ry + 0.6), (hx - 0.2, hy + ry)],
                      look.get("beard_mat", "beard" if look["hair"] != "hair_grey" else "hair_grey"), 0.62, "beard", layer, round_px=1.0)


def body_details(img, P, J, look):
    """Faces, belts, patches and the like, placed at the final resolution."""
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
    big = rx >= 5.5
    if d == "down":
        ey = hy + 0.2
        for sx in (-1, 1):
            ex = hx + sx * (1.9 if not big else 2.4)
            p(ex, ey - 1.2, col(look["hair"], 1) if look["hair_style"] != "bald" else col(skin, 1))  # brow
            p(ex - sx * 0.0, ey, eye if look["eyes"] != "dark" else (236, 226, 214))
            if look["eyes"] == "dark":
                p(ex + sx * 0.0, ey, (40, 28, 34))
                p(ex - sx * 1.0, ey, (220, 210, 200))
            if big:
                p(ex + sx * 1, ey, col(skin, 1))
        p(hx, hy + 1.6, col(skin, 2))                     # under the nose
        mouth = col(skin, 1)
        p(hx - 0.6, hy + 3.0, mouth); p(hx + 0.6, hy + 3.0, mouth)
        if look["beard"]:
            p(hx - 0.6, hy + 3.0, col("beard", 0)); p(hx + 0.6, hy + 3.0, col("beard", 0))
    elif d == "right":
        ex = hx + rx - 2.0
        p(ex, hy - 1.1, col(look["hair"], 1) if look["hair_style"] != "bald" else col(skin, 1))
        p(ex, hy + 0.1, eye if look["eyes"] != "dark" else (40, 28, 34))
        p(hx + rx - 0.4, hy + 3.0, col(skin, 1))           # mouth corner
    # Belt.
    if look.get("belt") and d != "up":
        hxp, hyp = J["hip"]
        y = hyp - 2.0
        hw = R["waist_hw"] + 0.5 if d == "down" else R["side_waist"] + 0.4
        for x in np.arange(hxp - hw, hxp + hw + 0.5, 1.0):
            if look["belt"] == "rope":
                p(x, y, col("rags", 2 if int(x) % 2 else 3))
            else:
                p(x, y, col("dark_leather", 2)); p(x, y + 1, col("dark_leather", 1))
        if look["belt"] == "leather" and d == "down":
            p(hxp, y, col("iron", 5)); p(hxp, y + 1, col("iron", 3))
        if look["belt"] == "rope" and d == "down":
            p(hxp + 1.5, y + 1, col("rags", 2)); p(hxp + 2, y + 2, col("rags", 1))      # knot and loose end
    # Folds in the cloth: a couple of dark creases from the waist, catching the light above.
    if d != "up" and look["tunic"] not in ("soot",):
        cx, cy = J["chest"]
        hxp, hyp = J["hip"]
        tm = look["tunic"]
        offs = (-2.0, 1.5) if d == "down" else (-0.8, 1.4)
        for ox in offs:
            for k in range(3):
                p(hxp + ox + k * 0.3, hyp - 4.5 + k, col(tm, 1))
            p(hxp + ox - 1, hyp - 5.0, col(tm, 4))
        if d == "down":
            p(cx, cy + 0.5, col(tm, 1)); p(cx, cy + 1.5, col(tm, 1))       # the neck opening
    if look.get("patches") and d == "down":
        cx, cy = J["chest"]
        for (ox, oy) in ((-2.5, 4.5), (-1.5, 4.5), (-2.5, 5.5)):
            p(cx + ox, cy + oy, col("rags_dark", 1))
        p(cx - 2.0, cy + 4.0, col("rags", 4))             # a stitch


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
        return pts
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
    return pts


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
    """1 hood, 2 Gaolwarden's iron helm, 3 imperial bronze helm with a horsehair crest."""
    R = J["R"]
    d = J["dir"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    if tier == 1:
        if d == "down":
            F.polygon([(hx - rx - 1.4, hy + 3.0), (hx - rx - 1.0, hy - 2.5), (hx - 2, hy - ry - 1.6), (hx + 2, hy - ry - 1.6),
                       (hx + rx + 1.0, hy - 2.5), (hx + rx + 1.4, hy + 3.0), (hx + rx + 1.8, hy + ry + 1.4), (hx - rx - 1.8, hy + ry + 1.4),
                       (hx - rx + 0.4, hy + 2.5), (hx - rx + 1.0, hy - 1.6), (hx + rx - 1.0, hy - 1.6), (hx + rx - 0.4, hy + 2.5),
                       (hx + rx + 1.8, hy + ry + 1.4)], "hood", 0.9, "hood", 1, round_px=1.6)
        elif d == "up":
            F.polygon([(hx - rx - 1.4, hy + 3), (hx - rx - 1.0, hy - 2.5), (hx, hy - ry - 1.8), (hx + rx + 1.0, hy - 2.5),
                       (hx + rx + 1.4, hy + 3), (hx + rx + 1.8, hy + ry + 1.6), (hx, hy + ry + 3.5), (hx - rx - 1.8, hy + ry + 1.6)],
                      "hood", 0.9, "hood", 1, round_px=1.8)
        else:
            F.polygon([(hx - rx - 1.6, hy + 4.5), (hx - rx - 1.2, hy - 2.5), (hx - 0.5, hy - ry - 1.7), (hx + rx + 0.6, hy - 3.0),
                       (hx + rx + 0.8, hy - 0.8), (hx + 1.0, hy - 1.2), (hx - 0.2, hy + 3.5), (hx + 0.5, hy + ry + 1.5), (hx - rx - 1.6, hy + ry + 1.5)],
                      "hood", 0.9, "hood", 1, round_px=1.6)
    elif tier in (2, 3):
        # 2: a rounded iron kettle-helm with a brim, cheek guards and a nasal bar.
        # 3: an imperial bronze helm with a horsehair crest and swept cheek plates.
        metal = "iron" if tier == 2 else "bronze"
        brow = hy - 0.9
        if d == "up":
            F.ellipse((hx, hy - 0.6), rx + 1.0, ry + 0.3, metal, 0.9, "helm", 1)
            F.polygon([(hx - rx - 0.8, hy), (hx + rx + 0.8, hy), (hx + rx + 0.4, hy + 3.4), (hx - rx - 0.4, hy + 3.4)], metal, 0.92, "neckguard", 1, round_px=0.8)
        elif d == "down":
            F.ellipse((hx, hy - 0.6), rx + 1.0, ry + 0.3, metal, 0.9, "helm", 1, max_y=brow)
            for sx in (-1, 1):
                F.polygon([(hx + sx * (rx + 0.9), brow - 0.6), (hx + sx * (rx - 1.6), brow - 0.2), (hx + sx * (rx - 1.5), hy + 3.2),
                           (hx + sx * (rx - 0.4), hy + 4.0), (hx + sx * (rx + 0.7), hy + 2.6)], metal, 0.94, "cheek%d" % sx, 1, round_px=0.7)
            if tier == 2:
                F.polygon([(hx - rx - 1.8, brow - 0.7), (hx + rx + 1.8, brow - 0.7), (hx + rx + 1.4, brow + 0.6), (hx - rx - 1.4, brow + 0.6)],
                          "dark_iron", 0.95, "brim", 1, round_px=0.6)
                F.polygon([(hx - 0.55, brow - 0.2), (hx + 0.55, brow - 0.2), (hx + 0.45, hy + 2.0), (hx - 0.45, hy + 2.0)], "iron", 0.97, "nasal", 1, round_px=0.4)
        else:
            F.ellipse((hx, hy - 0.6), rx + 1.0, ry + 0.3, metal, 0.9, "helm", 1, max_y=brow + 0.2)
            F.ellipse((hx - 0.8, hy - 0.2), rx + 0.4, ry + 0.4, metal, 0.88, "helm_back", 1, max_x=hx + 0.4)
            F.polygon([(hx - 0.4, brow - 0.4), (hx + 1.3, brow), (hx + 1.2, hy + 3.6), (hx - 0.2, hy + 4.0)], metal, 0.94, "cheek", 1, round_px=0.6)
            if tier == 2:
                F.polygon([(hx - rx - 1.6, brow - 0.6), (hx + rx + 1.8, brow - 0.6), (hx + rx + 1.6, brow + 0.6), (hx - rx - 1.4, brow + 0.6)],
                          "dark_iron", 0.95, "brim", 1, round_px=0.6)
        if tier == 3:
            crest = "red"
            if d == "right":
                F.polygon([(hx - rx - 1.6, hy - 1.0), (hx - rx, hy - ry - 1.4), (hx + 1.0, hy - ry - 2.6), (hx + rx - 0.6, hy - ry - 1.0),
                           (hx + rx - 1.8, hy - ry + 0.2), (hx - 0.5, hy - ry - 0.6), (hx - rx - 0.6, hy - 1.6)], crest, 1.0, "crest", 1, round_px=1.0)
            else:
                F.polygon([(hx - 1.1, hy - ry - 3.0), (hx + 1.1, hy - ry - 3.0), (hx + 1.3, hy - 1.5), (hx - 1.3, hy - 1.5)], crest, 1.0, "crest", 1, round_px=0.8)


def draw_torso_gear(F, J, tier):
    """1 leather jerkin, 2 mail under a Gaolwarden tabard, 3 bronze cuirass with pauldrons."""
    d = J["dir"]
    if tier == 1:
        F.polygon(torso_points(J, widen=0.5, hem=0.2), "leather", 0.1, "jerkin", 1, round_px=2.0, curve=0.6)
    elif tier == 2:
        F.polygon(torso_points(J, widen=0.4, hem=1.0), "iron", 0.1, "mail", 1, round_px=1.6, curve=0.6)
        R = J["R"]
        chx, shy = J["chest"]
        hx, hy = J["hip"]
        if d == "right":
            w = R["side_chest"] - 0.8
            F.polygon([(chx - w, shy - 0.5), (chx + w, shy - 0.5), (hx + w + 0.6, hy + 5.0), (hx - w - 0.2, hy + 5.0)], "red", 0.2, "tabard", 1, round_px=1.2, curve=0.4)
        else:
            w = R["chest_hw"] - 2.2
            F.polygon([(chx - w, shy - 0.8), (chx + w, shy - 0.8), (hx + w - 0.2, hy + 5.5), (hx - w + 0.2, hy + 5.5)], "red", 0.2, "tabard", 1, round_px=1.2, curve=0.4)
        for s in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
            F.ellipse((J[s][0], J[s][1] + 0.2), 2.7, 2.3, "iron", 1.4 if d != "up" else 1.4, "mailsh_" + s, 1)
    elif tier == 3:
        F.polygon(torso_points(J, widen=0.6, hem=-0.8), "bronze", 0.1, "cuirass", 1, round_px=2.6, curve=0.9)
        R = J["R"]
        hx, hy = J["hip"]
        # A short skirt of leather strips (pteruges) under the cuirass.
        if d != "right":
            w = R["hip_hw"] + 2.0
            for i in range(5):
                x0 = hx - w + i * (2 * w / 5)
                F.polygon([(x0 + 0.2, hy), (x0 + 2 * w / 5 - 0.2, hy), (x0 + 2 * w / 5 - 0.4, hy + 4.2), (x0 + 0.4, hy + 4.2)], "leather", 0.05, "strip%d" % i, 1, round_px=0.6)
        else:
            w = R["side_waist"] + 0.8
            F.polygon([(hx - w, hy), (hx + w, hy), (hx + w, hy + 4), (hx - w, hy + 4)], "leather", 0.05, "strips", 1, round_px=0.6)
        for s in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
            F.ellipse((J[s][0], J[s][1] - 0.4), 2.9, 1.9, "bronze", 1.5, "pauldron_" + s, 1)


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
        for k in range(-3, 4):
            p(hx_ + k * 1.6, hy_ - 2.4 + abs(k) * 0.35, col("iron", 6))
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

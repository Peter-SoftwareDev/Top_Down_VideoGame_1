"""Character sprite sheets for Gloamhold, rendered with sprite_engine.

Humans are paper dolls: a body layer plus gear layers that the game stacks at runtime
(scripts/CharacterSprite.gd), so any mix of gear works. Everyone else (the Gaoler, the
furnace hands, the Rift-touched, the scent-hounds and the four bosses) gets one finished,
outlined sheet.

Sheet layout (every sheet): 8 columns x 24 rows. For each direction (down, up, right; left
is right mirrored), eight animations, one per row: idle 4, walk 8, crouch 4, strike 3,
kick 4, slash 4, thrust 4, smash 4 frames.

Frame sizes: humans 32x44, the Gaoler 40x52, bosses 52x68, hounds 40x28.

  python3 tools/pixelart/characters.py            # everything
  python3 tools/pixelart/characters.py humans     # just the human layers (or: gaoler, hound,
                                                  # furnace, touched, bosses)
Outputs: assets/art/chars/human/*.png, gaoler.png, hound.png, furnace_hand.png,
rift_touched.png, bosses/*.png; previews in assets/art/style_test/chars_*.
"""
import os, sys, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import style_test as st
from sprite_engine import Frame, put, col, lerp, add, RGB
import people
from people import DIRS, ANIMS, NFRAMES, HUMAN, BRUTE, BOSS, BLOAT
import humans
import weapons
from humans import LOOKS, GEAR, limbs

ROOT = st.ROOT
OUT = os.path.join(ROOT, "assets", "art", "chars")
PREV = st.OUT
COLS, ROWS = 8, len(DIRS) * len(ANIMS)
# How the game stacks the human layers for each facing (keep in step with CharacterSprite.ORDER).
LAYER_ORDER = {
    "down": ["body", "feet", "torso", "hands", "back", "weapon", "head"],
    "right": ["back", "body", "feet", "torso", "hands", "weapon", "head"],
    "up": ["body", "feet", "torso", "hands", "weapon", "back", "head"],
}
OUTLINE = np.array([13, 11, 20])


def frame_slots():
    for di, d in enumerate(DIRS):
        for ai, a in enumerate(ANIMS):
            for f in range(NFRAMES[a]):
                yield di * len(ANIMS) + ai, f, d, a


def outline(img):
    """A selective outline. Each edge pixel is a dark shade of the colour it borders, lighter
    on the side the light comes from (top and left) and near-black on the shadow side, so the
    silhouette reads without a hard, uniform line."""
    a = img[..., 3] > 0
    out = img.copy()
    acc = np.zeros(img.shape[:2] + (3,), np.float32)
    n = np.zeros(img.shape[:2], np.float32)
    lit = np.zeros(img.shape[:2], np.float32)
    pa = np.pad(a, 1)
    pc = np.pad(img[..., :3], ((1, 1), (1, 1), (0, 0))).astype(np.float32)
    H, W = a.shape
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        na = pa[1 + dy:1 + dy + H, 1 + dx:1 + dx + W]     # the neighbour at (y+dy, x+dx)
        nc = pc[1 + dy:1 + dy + H, 1 + dx:1 + dx + W]
        acc += nc * na[..., None]
        n += na
        # The figure lies to the right of / below this edge pixel: we're on its lit side.
        lit += na * (1.0 if (dx > 0 or dy > 0) else -1.0)
    edge = (~a) & (n > 0)
    avg = acc / np.maximum(n, 1)[..., None]
    k = np.where(lit > 0, 0.42, 0.16)[..., None]          # how much of the bordering colour shows through
    col_ = avg * k + OUTLINE * (1 - k)
    out[edge, :3] = col_[edge].astype(np.uint8)
    out[edge, 3] = 255
    return out


def sheet(R, render_one, outlined=False):
    FW, FH = R["FW"], R["FH"]
    img = np.zeros((ROWS * FH, COLS * FW, 4), np.uint8)
    for row, f, d, a in frame_slots():
        fr = render_one(d, a, f)
        if outlined:
            fr = outline(fr)
        img[row * FH:(row + 1) * FH, f * FW:(f + 1) * FW] = fr
    return Image.fromarray(img, "RGBA")


# --- Human paper-doll layers --------------------------------------------------------------------
def human_layer(look, slot, tier, R=HUMAN):
    def one(d, a, f):
        J = people.skeleton(R, d, a, f)
        F = Frame(R["FW"], R["FH"])
        humans.draw_body(F, J, LOOKS[look], 0)
        if slot:
            GEAR[slot](F, J, tier)
        P = F.resolve()
        img = P.image(keep_layer=1 if slot else 0)
        if slot:
            humans.gear_details(img, P, J, slot, tier)
        else:
            humans.body_details(img, P, J, LOOKS[look])
        return img
    return one


# --- Whole characters ------------------------------------------------------------------------------
def whole(R, look, gear, extras=None, extra_details=None, look_over=None):
    """A finished character: body, gear and extras rendered together."""
    lk = dict(LOOKS[look], **(look_over or {}))
    def one(d, a, f):
        J = people.skeleton(R, d, a, f)
        F = Frame(R["FW"], R["FH"])
        humans.draw_body(F, J, lk, 0)
        for slot, tier in gear.items():
            GEAR[slot](F, J, tier)
        if extras:
            extras(F, J)
        P = F.resolve()
        img = P.image()
        humans.body_details(img, P, J, lk)
        for slot, tier in gear.items():
            humans.gear_details(img, P, J, slot, tier)
        if extra_details:
            extra_details(img, P, J)
        return img
    return one


def _dp(img, P, layer=None):
    on = P.mask(layer=layer)
    def p(x, y, c):
        x, y = int(round(x)), int(round(y))
        if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x]:
            put(img, x, y, c)
    return p


def _arm(J, which):
    """'near' = the weapon arm (the one in front, or on the screen's left facing you)."""
    arms = limbs(J, "arm")
    if J["dir"] == "right":
        return [a for a in arms if a["slot"] == ("near" if which == "near" else "far")][0]
    wa = "l" if J["dir"] == "down" else "r"
    return [a for a in arms if (a["slot"] == wa) == (which == "near")][0]


def _held_dir(J, A):
    """Which way something held in hand A points: along the forearm."""
    e, h = A["elbow"], A["hand"]
    v = (h[0] - e[0], h[1] - e[1])
    L = math.hypot(*v) or 1.0
    return (v[0] / L, v[1] / L)


# The Gaoler: a slab of a man with chains wrapped round him and a great ring of keys.
def gaoler_extras(F, J):
    d = J["dir"]
    hx, hy = J["hip"]
    R = J["R"]
    if d != "up":
        # A heavy leather apron over the mail.
        w = R["waist_hw"] - 1.0 if d == "down" else R["side_waist"] - 0.5
        F.polygon([(hx - w, hy - 6), (hx + w, hy - 6), (hx + w + 1.2, hy + 8), (hx - w - 1.2, hy + 8)], "dark_leather", 0.8, "apron", 1, round_px=1.4, curve=0.4)
        kx = hx + (R["waist_hw"] + 0.5 if d == "down" else R["side_waist"] - 1.0)
        F.ellipse((kx, hy + 1.5), 2.4, 2.4, "bronze", 0.6, "keyring", 1)
    weapons.draw_held(F, J, "club", k=1.2)       # a heavy iron-banded club


def gaoler_details(img, P, J):
    weapons.held_details(img, J, "club", k=1.2)
    p = _dp(img, P)
    d = J["dir"]
    cx, cy = J["chest"]
    R = J["R"]
    if d != "up":
        # A chain slung across the chest, link by link.
        for i in range(9):
            t = i / 8.0
            x = cx - 7 + t * 14 if d == "down" else cx - 4 + t * 7
            y = cy + 1 + t * 8
            p(x, y, col("iron", 5 if i % 2 else 3)); p(x + 0.6, y + 0.6, col("iron", 2))
        hx, hy = J["hip"]
        kx = hx + (R["waist_hw"] + 0.5 if d == "down" else R["side_waist"] - 1.0)
        p(kx, hy + 1.5, (0, 0, 0))
        for k, (dx, ln) in enumerate(((-1.5, 4), (0, 5), (1.5, 3))):     # keys hanging off the ring
            for j in range(ln):
                put(img, kx + dx, hy + 4 + j, col("bronze", 4 if j < ln - 1 else 5))


# Furnace hands: a sooty stoker in a leather apron, goggles and a cloth cap.
def furnace_extras(F, J):
    d = J["dir"]
    R = J["R"]
    chx, shy = J["chest"]
    hx, hy = J["hip"]
    if d != "up":
        w = R["chest_hw"] - 1.6 if d == "down" else R["side_chest"] - 0.2
        F.polygon([(chx - w, shy + 1.5), (chx + w, shy + 1.5), (hx + w + 0.8, hy + 9.5), (hx - w - 0.8, hy + 9.5)], "leather", 0.8, "apron", 1, round_px=1.6, curve=0.5)
    hx2, hy2 = J["head"]
    rx, ry = R["head_r"]
    F.ellipse((hx2, hy2 - 1.8), rx + 0.6, ry - 1.4, "soot", 0.9, "cap", 1, max_y=hy2 - 1.0)
    weapons.draw_held(F, J, J.get("tool", "hammer"))    # a smith's hammer, or tongs


def _with_tool(fn, tool):
    """A furnace hand's extras holding `tool` (hammer or tongs): one sheet each."""
    def one(a, P_or_J, *rest):
        J = rest[0] if rest else P_or_J
        J["tool"] = tool
        return fn(a, P_or_J, *rest)
    return one


def furnace_details(img, P, J):
    weapons.held_details(img, J, J.get("tool", "hammer"))
    p = _dp(img, P)
    d = J["dir"]
    hx, hy = J["head"]
    rx = J["R"]["head_r"][0]
    if d == "down":
        for sx in (-1, 1):                                          # smoked-glass goggles on a leather strap
            p(hx + sx * 1.3, hy, col("dark_iron", 1))
        p(hx - 1.3, hy - 0.4, col("dark_iron", 4))                  # a glint
        p(hx - rx, hy, col("dark_leather", 2)); p(hx + rx, hy, col("dark_leather", 2))
    elif d == "right":
        p(hx + rx - 1.4, hy, col("dark_iron", 1)); p(hx + rx - 1.4, hy - 0.4, col("dark_iron", 4))
    if d != "up":
        hx2, hy2 = J["hip"]
        p(hx2 + 1, hy2 + 4, col("molten", 3))                       # a scorch mark still glowing
        p(hx2 - 2, hy2 + 1, col("soot", 1)); p(hx2 + 2, hy2 - 3, col("soot", 1))


# The Rift-touched: shards of Rift-glass growing out of him, glowing cracks in the skin.
def touched_extras(F, J):
    d = J["dir"]
    R = J["R"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    shs = [J["sh_l"], J["sh_r"]] if d != "right" else [J["sh_near"], J["sh_far"]]
    for i, sh in enumerate(shs):
        z = 1.8 if (d != "right" or i == 0) else -1.5
        F.polygon([(sh[0] - 1.2, sh[1] + 0.5), (sh[0] - 0.4 + (i * 2 - 1) * 1.5, sh[1] - 5.0), (sh[0] + 1.2, sh[1] + 0.2)], "rift", z, "shard%d" % i, 1, round_px=0.6)
    for k, ox in enumerate((-2.6, 0.4, 2.8)):
        if d == "right" and ox > 1:
            continue
        F.polygon([(hx + ox - 0.9, hy - ry + 1.0), (hx + ox + 0.4, hy - ry - 3.2 - (k == 1) * 1.2), (hx + ox + 1.0, hy - ry + 1.2)], "rift", 0.95, "crown%d" % k, 1, round_px=0.5)
    weapons.draw_held(F, J, "glass")             # a jagged blade of Rift-glass grown from the arm


def touched_details(img, P, J):
    weapons.held_details(img, J, "glass")
    p = _dp(img, P, layer=0)
    d = J["dir"]
    cx, cy = J["chest"]
    if d != "up":
        for (ox, oy) in ((-2, 2), (-1.5, 3), (-1, 4), (-1.5, 5), (2, 6), (2.5, 7)):
            p(cx + ox, cy + oy, col("rift", 4))                       # glowing cracks
    for A in limbs(J, "arm"):
        p(A["hand"][0], A["hand"][1] + 1, col("rift", 5))          # crackling fingertips


# --- The scent-hound: its own four-legged rig --------------------------------------------------------
HOUND = dict(FW=40, FH=28, ground=26.0)


def hound_frame(d, a, f):
    if a == "tumble":
        # Thrown: it goes over and over. Lifted and paddling, then on its back, upside down,
        # and the right way up facing the other way.
        img = _hound(d, "held", f)
        img = [img, img[::-1], img[::-1, ::-1], img[:, ::-1]][f]
        return np.ascontiguousarray(img)
    return _hound(d, a, f)


def _hound(d, a, f):
    R = HOUND
    F = Frame(R["FW"], R["FH"])
    n = NFRAMES[a]
    ph = f / n * math.tau
    held = a == "held"              # lifted by the scruff: legs paddling at the air
    run = a == "walk" or held
    low = 2.5 if a == "crouch" else 0.0
    attacking = a in ("strike", "kick", "slash", "thrust", "smash")
    lunge = ([0, 4, 2] if n == 3 else [0, 4.5, 4.5, 2])[f] if attacking else 0.0
    breathe = [0, 0.3, 0.6, 0.3][f] if a == "idle" else 0.0
    bob = (math.sin(ph * 2) * 0.9 if run else 0.0) + low + breathe - (1.0 if held else 0.0)
    G = R["ground"] - (4.5 if held else 0.0)
    fur, dark = "fur", "dark_leather"
    if d == "right":
        bx = 17 + lunge
        by = 13 + bob
        # Hind legs (far, then near), body, front legs, neck and head, tail.
        legs = [(bx - 6.5, -0.5, 0.0), (bx - 5.5, 0.5, 0.5), (bx + 5.5, -0.5, 0.25), (bx + 6.5, 0.5, 0.75)]
        for i, (lx, zs, off) in enumerate(legs):
            sw = math.sin(ph + off * math.tau) * 3.2 if run else (2.5 if attacking and i >= 2 and f >= 1 else 0.0)
            hind = i < 2
            hip = (lx, by + 1.5)
            foot = (lx + sw, G - (max(0, math.cos(ph + off * math.tau)) * 2.2 if run else 0) - low * 0.2)
            knee = ((hip[0] + foot[0]) / 2 + (-1.6 if hind else 1.0), (hip[1] + foot[1]) / 2)
            m = fur if zs > 0 else dark
            F.capsule(hip, knee, 2.4 if hind else 1.9, 1.5, m, zs, "leg%d" % i)
            F.capsule(knee, foot, 1.4, 1.2, m, zs + 0.05, "shin%d" % i)
            F.ellipse((foot[0] + 0.8, foot[1] + 0.3), 1.6, 1.0, m, zs + 0.1, "paw%d" % i)
        F.ellipse((bx - 4.5, by + 0.5), 5.6, 4.4, fur, 0.0, "rump")
        F.ellipse((bx + 3.5, by + 0.5), 6.0, 5.0, fur, 0.05, "chest")
        F.polygon([(bx - 6, by - 2.5), (bx + 6, by - 3.6), (bx + 7.5, by + 3.5), (bx - 6, by + 3.4)], fur, 0.02, "barrel", round_px=2.4, curve=0.4)
        hx, hy = bx + 10.5, by - 3.5 - (1.0 if attacking and f >= 1 else 0)
        F.capsule((bx + 6, by - 1.5), (hx - 1, hy + 0.5), 3.0, 2.6, fur, 0.1, "neck")
        F.ellipse((hx, hy), 3.6, 3.2, fur, 0.2, "head")
        jaw = 1.4 if attacking and f >= 1 else 0.0
        F.capsule((hx + 1.5, hy - 0.2), (hx + 5.0, hy + 0.4), 1.6, 1.3, fur, 0.25, "snout")
        F.capsule((hx + 1.2, hy + 1.6), (hx + 4.4, hy + 1.8 + jaw), 1.1, 0.9, dark, 0.22, "jaw")
        F.polygon([(hx - 2.0, hy - 1.5), (hx - 0.4, hy - 6.0), (hx + 0.6, hy - 1.8)], dark, 0.3, "ear")
        wag = math.sin(ph) * 1.5 if run else math.sin(f / 4 * math.tau) * 0.8
        F.capsule((bx - 9.5, by - 1.5), (bx - 14.5, by - 4.5 + wag), 1.3, 0.7, fur, -0.1, "tail")
        P = F.resolve()
        img = P.image()
        put(img, hx + 1.2, hy - 0.6, col("red", 5)); put(img, hx + 1.8, hy - 0.6, col("molten", 4))   # the eye
        put(img, hx + 5.4, hy + 0.0, (20, 16, 18))                                                    # the nose
        if jaw:
            put(img, hx + 3.6, hy + 2.3 + jaw * 0.5, col("white_cloth", 5)); put(img, hx + 2.6, hy + 2.0 + jaw * 0.5, col("red", 2))
        for i in range(3):
            put(img, bx - 1 + i * 2, by + 2.0, col("fur", 1))                                         # ribs
        put(img, bx - 5, by - 1.5, col("soot", 3)); put(img, bx - 4, by - 1.0, col("soot", 2))        # mange
        return img
    # Facing you or away: the chest and head (or rump and tail) in front, legs splayed.
    toward = d == "down"
    cx = 20.0
    by = 12.5 + bob
    for i, sx in enumerate((-1, 1)):
        lift = max(0, math.sin(ph + i * math.pi)) * 2.2 if run else 0.0
        for back in (True, False):
            k = 0.65 if back else 1.0
            x = cx + sx * (3.4 if back else 4.2)
            top = (x, by + (1.5 if back else 3.0))
            foot = (x + sx * 0.6, G - lift * k - (2.5 if back else 0))
            m = dark if back == toward else fur
            F.capsule(top, foot, 2.0 * k, 1.3 * k, m, (-0.5 if back == toward else 0.4), "leg%d%d" % (i, back))
            F.ellipse((foot[0], foot[1] + 0.4), 1.6 * k, 1.0 * k, m, (-0.45 if back == toward else 0.45), "paw%d%d" % (i, back))
    F.ellipse((cx, by + 1.0), 6.2, 5.6, fur, 0.0, "body")
    if toward:
        hy = by - 3.5 - (1.0 if attacking and f >= 1 else 0) + lunge * 0.5
        F.ellipse((cx, hy), 4.2, 3.8, fur, 0.6, "head")
        F.ellipse((cx, hy + 2.4), 2.2, 1.9, fur, 0.8, "snout")
        for sx in (-1, 1):
            F.polygon([(cx + sx * 2.0, hy - 2.4), (cx + sx * 4.4, hy - 6.4), (cx + sx * 4.4, hy - 1.6)], "dark_leather", 0.55, "ear%d" % sx)
        P = F.resolve()
        img = P.image()
        for sx in (-1, 1):
            put(img, cx + sx * 1.8, hy - 0.4, col("molten", 4))
        put(img, cx, hy + 2.2, (20, 16, 18))
        if attacking and f >= 1:
            put(img, cx - 1, hy + 3.6, col("red", 2)); put(img, cx, hy + 3.6, col("white_cloth", 5)); put(img, cx + 1, hy + 3.6, col("red", 2))
        return img
    F.ellipse((cx, by - 1.5), 4.0, 3.2, fur, -0.4, "head")
    for sx in (-1, 1):
        F.polygon([(cx + sx * 1.8, by - 3.8), (cx + sx * 4.0, by - 7.6), (cx + sx * 4.0, by - 3.0)], "dark_leather", -0.35, "ear%d" % sx)
    wag = math.sin(ph) * 2.0 if run else 0.0
    F.capsule((cx, by + 3.0), (cx + wag, by - 3.5), 1.4, 0.8, fur, 0.7, "tail")
    P = F.resolve()
    return P.image()


# --- Bosses ---------------------------------------------------------------------------------------
def warden_extras(F, J):
    """The Gaolwarden: a flat-topped great helm, a madder-red surcoat over mail, a heavy black
    cloak, chains and a great ring of keys."""
    d = J["dir"]
    R = J["R"]
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    from humans import _cloak_points, torso_points, arm
    F.polygon(_cloak_points(J, 22.0, 1.4, False), "black", 1.6 if d == "up" else -1.6, "cloak", 1, round_px=1.8, curve=0.5)
    # Mail on the arms, the surcoat over the body down to the knees.
    for A in limbs(J, "arm"):
        arm(F, J, A, "iron", "iron", "dark_leather", 1, zoff=0.1, grow=0.3)
    F.polygon(torso_points(J, widen=0.5, hem=R["thigh"] * 0.85, flare=2.0), "red", 0.65 if d != "up" else 1.5, "surcoat", 1, round_px=1.4, curve=0.35)
    # The great helm (13th century): an iron drum a little narrower at the crown, its flat top
    # plate seen from above, a brass cross down the face (see warden_details).
    top = hy - ry - 0.6
    if d == "right":
        F.polygon([(hx - rx - 0.5, top), (hx + rx + 0.5, top), (hx + rx + 1.3, hy + 0.2), (hx + rx + 0.8, hy + ry + 1.2),
                   (hx - rx - 0.9, hy + ry + 1.4), (hx - rx - 1.0, hy)], "iron", 0.9, "helm", 1, round_px=1.0, curve=0.5)
        F.ellipse((hx + 0.1, top + 0.2), rx + 0.6, 1.0, "iron", 0.92, "helm_top", 1, shade=0.06)
    else:
        F.polygon([(hx - rx - 0.5, top), (hx + rx + 0.5, top), (hx + rx + 1.1, hy + 0.4), (hx + rx + 1.1, hy + ry + 1.4),
                   (hx - rx - 1.1, hy + ry + 1.4), (hx - rx - 1.1, hy + 0.4)], "iron", 0.9, "helm", 1, round_px=1.0, curve=0.9)
        F.ellipse((hx, top + 0.3), rx + 0.5, 1.2, "iron", 0.92, "helm_top", 1, shade=0.06)
    hipx, hipy = J["hip"]
    if d != "up":
        kx = hipx + (R["waist_hw"] + 1.2 if d == "down" else R["side_waist"] + 0.6)
        F.ellipse((kx, hipy + 1.5), 2.8, 2.8, "bronze", 0.6, "keyring", 1, hole=((kx, hipy + 1.5), 1.6, 1.6))


def warden_details(img, P, J):
    p = _dp(img, P)
    d = J["dir"]
    hx, hy = J["head"]
    R = J["R"]
    rx, ry = R["head_r"]
    if d == "down":
        for x in np.arange(hx - rx - 0.5, hx + rx + 1.0, 1.0):
            p(x, hy - 1.6, col("gold", 3))                         # the brass brow band
            p(x, hy - 0.6, (12, 10, 12))                          # the sights
        p(hx - 1.6, hy - 0.6, col("red", 5)); p(hx + 1.6, hy - 0.6, col("red", 5))   # eyes catching the torchlight
        for y in np.arange(hy - 1.6, hy + ry + 1.2, 1.0):
            p(hx, y, col("gold", 4) if y < hy - 1 else col("gold", 3))                # the brass cross down the face
        for (ox, oy) in ((-1.6, 2), (-1.6, 3.2), (1.6, 2), (1.6, 3.2), (-2.6, 2.6), (2.6, 2.6)):
            p(hx + ox, hy + oy, (16, 14, 16))                      # breaths either side of the cross
    elif d == "up":
        for x in np.arange(hx - rx - 0.5, hx + rx + 1.0, 1.0):
            p(x, hy - 1.6, col("gold", 3))
    elif d == "right":
        for x in np.arange(hx - rx - 0.5, hx + rx + 1.5, 1.0):
            p(x, hy - 1.6, col("gold", 3))
        for x in np.arange(hx - 0.5, hx + rx + 1.5, 1.0):
            p(x, hy - 0.6, (12, 10, 12))
        p(hx + rx - 0.4, hy - 0.6, col("red", 5))
        for y in np.arange(hy - 1.6, hy + ry + 1.2, 1.0):
            p(hx + rx + 0.6, y, col("gold", 3))
        for (ox, oy) in ((rx - 0.5, 2.2), (rx - 1.5, 3.2), (rx - 0.5, 3.6)):
            p(hx + ox, hy + oy, (16, 14, 16))
    # A key embroidered on the surcoat.
    if d == "down":
        cx, cy = J["chest"]
        for (ox, oy) in ((0, 1), (1, 1), (0, 2), (1, 2), (0, 3), (0, 4), (0, 5), (1, 5), (1, 4)):
            p(cx - 0.5 + ox, cy + 1.5 + oy, col("gold", 3 if oy < 3 else 2))
    gaoler_details(img, P, J)
    if d != "up":
        hipx, hipy = J["hip"]
        kx = hipx + (R["waist_hw"] + 1.2 if d == "down" else R["side_waist"] + 0.6)
        for k, (dx, ln) in enumerate(((-1.5, 6), (0, 8), (1.5, 5))):
            for j in range(ln):
                put(img, kx + dx, hipy + 4.5 + j, col("bronze", 3 if j < ln - 2 else 5))


def sluice_extras(F, J):
    """The Sluice Mother: bloated and drowned-grey, hung with weed, a lantern and a harpoon."""
    d = J["dir"]
    R = J["R"]
    hipx, hipy = J["hip"]
    chx, shy = J["chest"]
    if d != "up":
        F.ellipse((hipx + (1.0 if d == "right" else 0.0), hipy - 4.5), R["waist_hw"] * (0.85 if d != "right" else 0.75), 7.5, "drowned", 0.85, "belly", 0)
    # Long strands of weed hanging off her shoulders and head.
    hx, hy = J["head"]
    for i, ox in enumerate((-9, -5, 4, 8) if d != "right" else (-6, -2, 3)):
        top = (chx + ox, shy - 1 if abs(ox) > 6 else hy - 2)
        L = 14 + (i % 3) * 4
        F.capsule(top, (top[0] + (1.5 if i % 2 else -1.5), top[1] + L), 1.3, 0.7, "weed", 1.8 if d == "up" else 1.2, "weed%d" % i, 1)
    if d == "up":
        return
    near, far = _arm(J, "near"), _arm(J, "far")
    # The lantern hangs from the far hand: an iron cage round a warm flame.
    lx, ly = far["hand"]
    F.capsule((lx, ly), (lx, ly + 3.5), 0.6, 0.6, "dark_iron", far["z"] + 0.2, "lantern_ring", 1)
    F.polygon([(lx - 2.4, ly + 3.5), (lx + 2.4, ly + 3.5), (lx + 2.0, ly + 9.5), (lx - 2.0, ly + 9.5)], "molten", far["z"] + 0.25, "lantern", 1, round_px=1.0)
    # The harpoon in the near hand, along the forearm.
    hx2, hy2 = near["hand"]
    ux, uy = _held_dir(J, near)
    tail = (hx2 - ux * 10, hy2 - uy * 10)
    tip = (hx2 + ux * 14, hy2 + uy * 14)
    F.capsule(tail, tip, 0.9, 0.9, "leather", near["z"] + 0.3, "shaft", 1)
    F.polygon([(tip[0] - uy * 2.2, tip[1] + ux * 2.2), (tip[0] + ux * 5.0, tip[1] + uy * 5.0), (tip[0] + uy * 2.2, tip[1] - ux * 2.2)], "iron", near["z"] + 0.35, "barb", 1, round_px=0.5)


def sluice_details(img, P, J):
    p = _dp(img, P)
    d = J["dir"]
    hx, hy = J["head"]
    if d == "down":
        p(hx - 2.4, hy, col("molten", 5)); p(hx + 2.4, hy, col("molten", 5))      # eyes like lamps under water
        for x in np.arange(hx - 3, hx + 4, 1.0):
            p(x, hy + 3.6, col("weed", 1))                                         # a weed beard
    elif d == "right":
        p(hx + J["R"]["head_r"][0] - 2.2, hy, col("molten", 5))
    cx, cy = J["chest"]
    for (ox, oy) in ((-6, 4), (5, 8), (-3, 12), (7, 2), (0, 15)):
        p(cx + ox, cy + oy, col("white_cloth", 3))                                  # barnacles
        p(cx + ox + 1, cy + oy, col("white_cloth", 1))
    if d != "up":
        far = _arm(J, "far")
        lx, ly = far["hand"]
        p(lx, ly + 6, col("molten", 6)); p(lx, ly + 7, col("molten", 5))


def forge_extras(F, J):
    """The Forgemaster: plate glowing from the forge, a visored helm, a hammer as big as a man."""
    d = J["dir"]
    R = J["R"]
    from humans import torso_points
    F.polygon(torso_points(J, widen=1.2, hem=-1.0), "dark_iron", 0.7, "plate", 1, round_px=3.0, curve=0.9)
    hipx, hipy = J["hip"]
    # A fauld: hooped lames over the hips, each overlapping the one below.
    for i in range(3):
        y0 = hipy - 1.6 + i * 1.9
        w = (R["waist_hw"] + 1.4 + i * 0.6) if d != "right" else (R["side_waist"] + 1.2 + i * 0.4)
        F.polygon([(hipx - w, y0), (hipx + w, y0), (hipx + w + 0.3, y0 + 2.3), (hipx - w - 0.3, y0 + 2.3)], "dark_iron", 0.75 - i * 0.03,
                  "fauld%d" % i, 1, round_px=0.8, curve=0.8)
    # Laminated pauldrons: three lames stepping down the arm (not a ball), and couters at the elbows.
    ar = R["arm_r"][0]
    for A in limbs(J, "arm"):
        if d == "right" and A["slot"] == "far":
            continue
        x, y = A["sh"]
        e = A["elbow"]
        for i, (dy, gx, gy) in enumerate(((-0.6, 1.7, 1.8), (1.3, 1.4, 1.3), (2.9, 1.1, 1.1))):
            q = lerp((x, y + dy), (e[0], e[1]), 0.08 * i)
            F.ellipse(q, ar + gx, gy + (0.4 if i == 0 else 0.0), "dark_iron", A["z"] + 0.7 - i * 0.04, "lame%d_%s" % (i, A["slot"]), 1)
        F.ellipse(e, ar * 0.9 + 0.6, ar * 0.8 + 0.5, "dark_iron", A["z"] + 0.6, "couter_" + A["slot"], 1)
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    # A mail aventail hangs from the bascinet over the throat and shoulders.
    if d != "right":
        F.polygon([(hx - rx - 1.0, hy + ry * 0.5), (hx + rx + 1.0, hy + ry * 0.5), (hx + rx + 2.6, hy + ry + 2.6), (hx, hy + ry + 3.4),
                   (hx - rx - 2.6, hy + ry + 2.6)], "mail", 0.88, "aventail", 1, round_px=1.0)
    else:
        F.polygon([(hx - rx - 0.8, hy + ry * 0.3), (hx + rx * 0.6, hy + ry * 0.7), (hx + rx * 0.8, hy + ry + 2.2), (hx - rx - 1.8, hy + ry + 2.6)],
                  "mail", 0.88, "aventail", 1, round_px=1.0)
    # A bascinet: a tall pointed skull and a snouted visor, blackened by the forge.
    if d == "right":
        F.polygon([(hx - rx - 0.8, hy + ry + 0.8), (hx - rx - 1.0, hy - 1.0), (hx - 1.0, hy - ry - 2.6), (hx + rx * 0.4, hy - ry - 0.8),
                   (hx + rx + 2.4, hy + 0.6), (hx + rx + 0.6, hy + ry + 0.9)], "dark_iron", 0.9, "helm", 1, round_px=1.0, curve=0.4)
    else:
        F.polygon([(hx - rx - 0.9, hy + ry + 1.0), (hx - rx - 1.0, hy - 0.6), (hx - rx * 0.4, hy - ry - 1.6), (hx, hy - ry - 2.8),
                   (hx + rx * 0.4, hy - ry - 1.6), (hx + rx + 1.0, hy - 0.6), (hx + rx + 0.9, hy + ry + 1.0)], "dark_iron", 0.9, "helm", 1, round_px=1.2, curve=0.9)
        if d == "down":
            # The hounskull visor: a snout pointing at you, catching the light along its ridge.
            F.ellipse((hx, hy + 0.9), rx * 0.8, ry * 0.8, "dark_iron", 0.95, "visor", 1)
            F.ellipse((hx, hy + 1.3), rx * 0.42, ry * 0.45, "dark_iron", 1.0, "snout", 1, shade=0.05)
    for L in limbs(J, "leg"):
        F.capsule(L["hip"], L["knee"], R["leg_r"][0] + 0.5, R["leg_r"][0] * 0.8 + 0.5, "dark_iron", L["z"] + 0.28, "cuisse_" + L["slot"], 1)
        F.capsule(L["knee"], L["foot"], R["leg_r"][0] * 0.8 + 0.6, R["leg_r"][1] + 0.7, "dark_iron", L["z"] + 0.3, "greave_" + L["slot"], 1)
        F.ellipse(L["knee"], R["leg_r"][0] * 0.8 + 0.5, R["leg_r"][0] * 0.65 + 0.3, "dark_iron", L["z"] + 0.35, "knee_" + L["slot"], 1)
        if d != "right":
            out = -1 if L["slot"] == "l" else 1
            F.ellipse((L["knee"][0] + out * (R["leg_r"][0] + 0.4), L["knee"][1] + 0.3), 1.0, 1.6, "dark_iron", L["z"] + 0.33, "kneewing_" + L["slot"], 1)
    if d == "up":
        return
    near = _arm(J, "near")
    hx2, hy2 = near["hand"]
    ux, uy = _held_dir(J, near)
    tail = (hx2 - ux * 5, hy2 - uy * 5)
    head = (hx2 + ux * 13, hy2 + uy * 13)
    F.capsule(tail, head, 1.2, 1.2, "leather", near["z"] + 0.3, "haft", 1)
    px_, py_ = -uy, ux
    F.polygon([(head[0] - px_ * 5 - ux * 2.5, head[1] - py_ * 5 - uy * 2.5), (head[0] + px_ * 5 - ux * 2.5, head[1] + py_ * 5 - uy * 2.5),
               (head[0] + px_ * 5 + ux * 3.5, head[1] + py_ * 5 + uy * 3.5), (head[0] - px_ * 5 + ux * 3.5, head[1] - py_ * 5 + uy * 3.5)],
              "dark_iron", near["z"] + 0.4, "hammerhead", 1, round_px=1.2)


def forge_details(img, P, J):
    p = _dp(img, P)
    d = J["dir"]
    hx, hy = J["head"]
    rx = J["R"]["head_r"][0]
    if d == "down":
        for x in np.arange(hx - rx * 0.6, hx + rx * 0.6 + 0.5, 1.0):
            p(x, hy - 0.2, col("molten", 4))                        # the eye slit, lit from inside
        for x in np.arange(hx - 1.5, hx + 2.0, 1.0):
            p(x, hy + 2.0, col("molten", 1))                        # breaths
    elif d == "right":
        for x in np.arange(hx + 0.5, hx + rx + 1.6, 1.0):
            p(x, hy - 0.2, col("molten", 4))
    cx, cy = J["chest"]
    # The forge's heat shows through the seams of the plate: a dull glow, hottest at the heart.
    if d != "up":
        # Heat seeping from the gaps where the breastplate meets the side plates, and a dull
        # glow at the heart, as if the man inside were a banked fire.
        for sx in ((-3.5, 3.5) if d == "down" else (2.0,)):
            for yy in range(int(cy + 2), int(cy + 11)):
                p(cx + sx, yy, col("molten", 1 if yy % 3 else 2))
        p(cx, cy + 4, col("molten", 3))
        if d == "down":
            for yy in range(int(cy - 0.5), int(cy + 3)):
                p(cx, yy, col("dark_iron", 5))                      # the breastplate's medial ridge
    for L in limbs(J, "leg"):
        q = lerp(L["knee"], L["foot"], 0.45)
        p(q[0], q[1], col("molten", 3))
    for s in (["sh_l", "sh_r"] if d != "right" else ["sh_near"]):
        x0, y0 = J[s]
        for xx in range(int(x0 - 2), int(x0 + 3)):
            p(xx, y0 + 2.0, col("molten", 2))


def showman_extras(F, J):
    """The Pit Master, master of the games: a long wine-velvet robe belted in gold, a fur
    collar, wide dagged sleeves, a broad hat with a plume, and a black staff of office."""
    d = J["dir"]
    R = J["R"]
    from humans import torso_points, arm
    chx, shy = J["chest"]
    hipx, hipy = J["hip"]
    # The robe falls to mid-calf and flares a little.
    F.polygon(torso_points(J, widen=0.5, hem=R["thigh"] * 1.25, flare=3.0), "velvet", 1.6 if d == "up" else 0.65, "robe", 1, round_px=1.6, curve=0.35)
    # A collar of grey fur over the shoulders.
    if d == "right":
        F.ellipse((J["neck"][0] - 0.8, shy - 0.4), R["side_chest"] + 0.6, 2.4, "fur_grey", 1.0 if d != "up" else 1.8, "collar", 1)
    else:
        F.ellipse((J["neck"][0], shy - 0.2), R["shoulder_hw"] + 0.8, 2.8, "fur_grey", 1.0 if d == "down" else 1.8, "collar", 1,
                  hole=((J["neck"][0], shy - 1.6), 2.2, 1.6) if d == "down" else None)
    # Sleeves: fitted at the shoulder, opening wide at the wrist.
    for A in limbs(J, "arm"):
        e, h = A["elbow"], A["hand"]
        arm(F, J, A, "velvet", "velvet", "skin", 1, zoff=0.15, grow=0.4, hand=False, fore=False)
        F.capsule(e, lerp(e, h, 0.85), R["arm_r"][0] * 0.9 + 0.4, R["arm_r"][0] * 1.35 + 0.6, "velvet", A["z"] + 0.2, "sleeve_" + A["slot"], 1)
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    # A broad hat: a low crown and a wide brim, a plume sweeping back.
    F.ellipse((hx, hy - ry * 0.55), rx + 3.0, 1.3, "black", 1.0, "brim", 1)
    F.ellipse((hx, hy - ry * 0.85), rx + 0.4, ry * 0.6, "black", 1.05, "hat", 1, max_y=hy - ry * 0.55)
    back = -1 if d != "right" else -1
    F.polygon([(hx + 1.0, hy - ry * 1.15), (hx - 2.0, hy - ry * 1.9), (hx - rx - 3.0, hy - ry * 1.6), (hx - rx - 4.2, hy - ry * 0.7),
               (hx - rx - 2.4, hy - ry * 1.1), (hx - 1.0, hy - ry * 1.2)], "red", 1.1, "plume", 1, round_px=0.8)
    if d == "up":
        return
    near = _arm(J, "near")
    hx2, hy2 = near["hand"]
    # The staff: planted at his side, a gilt knob at the top.
    top = (hx2 + 0.6, hy2 - R["upper_arm"] * 1.2)
    foot = (hx2 + 1.6, R["ground"] - 1.0)
    F.capsule(top, foot, 0.8, 0.7, "black", near["z"] + 0.3, "staff", 1)
    F.ellipse(top, 1.6, 1.6, "gold", near["z"] + 0.35, "finial", 1)
    for A in limbs(J, "arm"):
        F.ellipse(A["hand"], R["hand_r"] * 0.9, R["hand_r"] * 1.2, "skin", A["z"] + 0.4, "hand_" + A["slot"], 1)


def showman_details(img, P, J):
    p = _dp(img, P)
    d = J["dir"]
    hx, hy = J["head"]
    R = J["R"]
    rx, ry = R["head_r"]
    chx, shy = J["chest"]
    hipx, hipy = J["hip"]
    if d != "up":
        # A gold belt with a hanging end, and gilt clasps down the robe.
        w = R["waist_hw"] + 0.8 if d == "down" else R["side_waist"] + 0.6
        for x in np.arange(hipx - w, hipx + w + 0.5, 1.0):
            p(x, hipy - 1.5, col("gold", 3 if int(x) % 3 else 5))
        if d == "down":
            for i in range(4):
                p(hipx + 1.0, hipy - 0.5 + i, col("gold", 3 if i < 3 else 5))
            for k in range(3):
                p(chx, shy + 2 + k * 3, col("gold", 5))
        # A trimmed dark beard and moustache.
        if d == "down":
            for x in np.arange(hx - 2, hx + 3, 1.0):
                p(x, hy + 1.6, col("hair_dark", 1))
            p(hx, hy + 2.6, col("hair_dark", 1)); p(hx, hy + 3.6, col("hair_dark", 2)); p(hx - 1, hy + 2.6, col("hair_dark", 2)); p(hx + 1, hy + 2.6, col("hair_dark", 2))
        else:
            p(hx + rx - 0.5, hy + 1.6, col("hair_dark", 1)); p(hx + rx - 1.0, hy + 2.6, col("hair_dark", 1))
    # Hems of the robe trimmed with a thin gold band.
    hem = hipy + R["thigh"] * 1.25
    for x in np.arange(hipx - 12, hipx + 13, 1.0):
        p(x, hem - 0.5, col("gold", 2))
    for A in limbs(J, "arm"):
        p(A["hand"][0], A["hand"][1], col("gold", 5))                            # rings


# --- Build everything ---------------------------------------------------------------------------
PRESETS = {
    "Prisoner":     {"hands": 0},
    "Scavenger":    {"back": 1, "head": 1, "torso": 1, "hands": 1, "feet": 1},
    "Turncoat":     {"back": 2, "head": 2, "torso": 2, "hands": 2, "feet": 2},
    "Relic-bearer": {"back": 3, "head": 3, "torso": 3, "hands": 3, "feet": 3},
}
GUARD_GEAR = {"back": 2, "head": 2, "torso": 2, "hands": 2, "feet": 3}
GAOLER_GEAR = {"head": 2, "torso": 2, "hands": 3, "feet": 3}
SHIELDBEARER_GEAR = {"head": 4, "torso": 4, "hands": 2, "feet": 3}   # scripts/Shieldbearer.gd


def build(what):
    hum = os.path.join(OUT, "human")
    os.makedirs(hum, exist_ok=True)
    bosses = os.path.join(OUT, "bosses")
    os.makedirs(bosses, exist_ok=True)
    R = HUMAN
    if "humans" in what:
        for v in ("prisoner",) + tuple(humans.GUARD_FACES):
            sheet(R, human_layer(v, None, 0)).save(os.path.join(hum, f"body_{v}.png"))
        for slot in GEAR:
            # Tier 4 is guard-only: the Shieldbearer's nasal helm and brigandine, and the
            # sergeant's cloak and sash.
            for t in ([0, 1, 2, 3] if slot == "hands" else [1, 2, 3, 4] if slot in ("head", "torso", "back")
                      else range(1, len(weapons.TIERS)) if slot == "weapon" else [1, 2, 3]):
                sheet(R, human_layer("prisoner", slot, t)).save(os.path.join(hum, f"{slot}_{t}.png"))
                print("  human", slot, t)
    if "gaoler" in what:
        sheet(BRUTE, whole(BRUTE, "brute", GAOLER_GEAR, gaoler_extras, gaoler_details), True).save(os.path.join(OUT, "gaoler.png"))
    if "hound" in what:
        sheet(HOUND, hound_frame, True).save(os.path.join(OUT, "hound.png"))
    if "furnace" in what:
        for tool, name in (("hammer", "furnace_hand.png"), ("tongs", "furnace_hand_tongs.png")):
            sheet(R, whole(R, "smith", {"hands": 2, "feet": 2}, _with_tool(furnace_extras, tool), _with_tool(furnace_details, tool)),
                  True).save(os.path.join(OUT, name))
    if "touched" in what:
        sheet(R, whole(R, "touched", {"back": 3, "hands": 1, "feet": 1}, touched_extras, touched_details), True).save(os.path.join(OUT, "rift_touched.png"))
    if "bosses" in what:
        sheet(BOSS, whole(BOSS, "brute", {"hands": 2, "feet": 3}, warden_extras, warden_details,
                          {"tunic": "dark_leather", "sleeve": "dark_leather", "hair_style": "bald", "beard": False, "hem": 6.0}), True).save(os.path.join(bosses, "gaolwarden.png"))
        sheet(BLOAT, whole(BLOAT, "brute", {}, sluice_extras, sluice_details,
                           {"skin": "drowned", "tunic": "weed", "sleeve": "drowned", "pants": "weed", "feet": "drowned", "hair": "weed",
                            "hair_style": "shaggy", "beard": False, "eyes": "ember", "belt": None}), True).save(os.path.join(bosses, "sluice_mother.png"))
        sheet(BOSS, whole(BOSS, "smith", {"hands": 3, "feet": 2}, forge_extras, forge_details,
                          {"tunic": "soot", "sleeve": "dark_iron", "beard": False}), True).save(os.path.join(bosses, "forgemaster.png"))
        sheet(BOSS, whole(BOSS, "guard", {"feet": 2}, showman_extras, showman_details,
                          {"skin": "skin", "tunic": "velvet", "sleeve": "velvet", "pants": "black", "hair": "hair_dark", "hair_style": "cropped",
                           "eyes": "dark", "beard": False, "belt": None, "hem": 6.0}),
              True).save(os.path.join(bosses, "pit_master.png"))
    print("Wrote", ", ".join(what), "to", OUT)


def lineup(path):
    """A preview: each character facing you, walking right, and from behind, at 4x."""
    s = 4
    rows = []
    def frames_of(img, R, picks):
        out = []
        for row, colx in picks:
            out.append(img.crop((colx * R["FW"], row * R["FH"], (colx + 1) * R["FW"], (row + 1) * R["FH"])))
        return out
    n = len(ANIMS)
    picks = [(0, 0), (2 * n + 1, 2), (n, 0), (2 * n + 5, 2)]
    entries = []
    def stacked(gear, body="prisoner"):
        R = HUMAN
        out = Image.new("RGBA", (COLS * R["FW"], ROWS * R["FH"]))
        band = len(ANIMS) * R["FH"]
        for di, d in enumerate(DIRS):
            for slot in LAYER_ORDER[d]:
                name = f"body_{body}" if slot == "body" else (f"{slot}_{gear[slot]}" if slot in gear else None)
                if name:
                    layer = Image.open(os.path.join(OUT, "human", name + ".png")).crop((0, di * band, out.width, (di + 1) * band))
                    out.alpha_composite(layer, (0, di * band))
        arr = np.array(out)
        # Outline frame by frame, as the game does: never across frame edges.
        for y in range(0, arr.shape[0], R["FH"]):
            for x in range(0, arr.shape[1], R["FW"]):
                arr[y:y + R["FH"], x:x + R["FW"]] = outline(arr[y:y + R["FH"], x:x + R["FW"]])
        return Image.fromarray(arr)
    for name, gear in PRESETS.items():
        entries.append((stacked(gear), HUMAN))
    entries.append((stacked(GUARD_GEAR, "guard"), HUMAN))
    entries.append((stacked(SHIELDBEARER_GEAR, "guard_1"), HUMAN))
    for f, R in (("gaoler.png", BRUTE), ("furnace_hand.png", HUMAN), ("rift_touched.png", HUMAN), ("hound.png", HOUND),
                 ("bosses/gaolwarden.png", BOSS), ("bosses/sluice_mother.png", BLOAT), ("bosses/forgemaster.png", BOSS), ("bosses/pit_master.png", BOSS)):
        entries.append((Image.open(os.path.join(OUT, f)), R))
    W = sum(R["FW"] * s * 2 + 12 for _, R in entries)
    H = 68 * s * 2 + 20
    canvas = Image.new("RGBA", (W, H), (46, 40, 57, 255))
    x = 6
    for img, R in entries:
        fr = frames_of(img, R, picks)
        for k, im in enumerate(fr):
            im = im.resize((R["FW"] * s, R["FH"] * s), Image.NEAREST)
            canvas.alpha_composite(im, (x + (k % 2) * R["FW"] * s, (k // 2) * (68 * s + 10) + 68 * s - R["FH"] * s))
        x += R["FW"] * s * 2 + 12
    canvas.save(path)


if __name__ == "__main__":
    what = set(sys.argv[1:]) or {"humans", "gaoler", "hound", "furnace", "touched", "bosses"}
    build(what)
    os.makedirs(PREV, exist_ok=True)
    lineup(os.path.join(PREV, "chars_lineup_x4.png"))

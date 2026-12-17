"""Icons for the game's visual language: every weapon, throwable, piece of gear and supply, and
the handful of symbols the HUD speaks in (a coin for points, a skull for enemies left, ...).

Drawn with the character renderer (sprite_engine: lit, rounded forms, the muted ramps, the
selective outline), so an icon on a rack looks like it belongs to the same world as the people.
Each is 24x24; weapons lie on the diagonal, hilt at bottom left, point at top right.

  python3 tools/pixelart/icons.py
Outputs: assets/art/ui/icons.png (a grid of 24x24 cells), icons.json (name -> cell index), and
a preview sheet assets/art/style_test/icons_x4.png.
"""
import os, sys, json, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import style_test as st
from sprite_engine import Frame, col, put
from characters import outline

SIZE = 24
COLS = 8
OUT = os.path.join(st.ROOT, "assets", "art", "ui")
ICONS = {}


def icon(name):
    def deco(fn):
        ICONS[name] = fn
        return fn
    return deco


def rot(pts, c, a):
    ca, sa = math.cos(a), math.sin(a)
    return [(c[0] + (x - c[0]) * ca - (y - c[1]) * sa, c[1] + (x - c[0]) * sa + (y - c[1]) * ca) for x, y in pts]


def px(img, x, y, mat, i):
    put(img, x, y, col(mat, i))


# --- Weapons -------------------------------------------------------------------------------------------
def _blade(F, tip, length, w, mat, guard, grip, pommel, rusty=False):
    hilt = (tip[0] - length * 0.7071, tip[1] + length * 0.7071)
    F.capsule(hilt, tip, w, w * 0.45, mat, 0.2, "blade")
    g0, g1 = (hilt[0] - 3.2, hilt[1] - 3.2), (hilt[0] + 3.2, hilt[1] + 3.2)
    F.capsule(g0, g1, 1.0, 1.0, guard, 0.4, "guard")
    gend = (hilt[0] - 3.6, hilt[1] + 3.6)
    F.capsule(hilt, gend, 1.0, 1.0, grip, 0.3, "grip")
    F.ellipse((gend[0] - 0.8, gend[1] + 0.8), 1.6, 1.6, pommel, 0.5, "pommel")


@icon("rusty")
def _rusty():
    # Pitted grey iron, not black: it must still read on the HUD's dark strip. A worn bright
    # edge, rust in warm clusters (not specks), a nick out of the blade, a frayed leather grip.
    F = Frame(SIZE, SIZE)
    # Shorter than the good sword (a cheap sidearm), so the two differ in shape, not only colour.
    _blade(F, (18.0, 6.0), 12.5, 1.5, "iron", "ochre", "leather", "ochre")    # a rusted guard and pommel
    img = F.resolve().image()
    for x, y in ((10, 14), (12, 12), (14, 10), (16, 8), (17, 7)):
        px(img, x, y, "iron", 5)                                    # the honed edge
    # Rust in two patches on the blade's lower (shadow) side: the blade pixels whose x + y is
    # largest at two points along it.
    iron = {tuple(c) for c in [col("iron", i) for i in range(7)]}
    for cx_, n in ((12, 3), (15, 2)):
        cells = [(x, y) for x in range(cx_ - 1, cx_ + 2) for y in range(24) if tuple(int(v) for v in img[y, x, :3]) in iron and img[y, x, 3]]
        cells.sort(key=lambda c: -(c[0] + c[1]))
        for k, (x, y) in enumerate(cells[:n]):
            px(img, x, y, "ochre", 3 if k == 0 else 2)
    img[7, 17, 3] = 0                                               # a nick near the point
    return img
    return img


@icon("sword")
def _sword():
    F = Frame(SIZE, SIZE)
    _blade(F, (21, 3), 17, 1.9, "iron", "gold", "leather", "gold")
    return F.resolve().image()


@icon("pike")
def _pike():
    F = Frame(SIZE, SIZE)
    F.capsule((2.5, 21.5), (17, 7), 0.9, 0.9, "wood", 0.0, "shaft")
    F.polygon(rot([(17, 5.2), (22.5, 7), (17, 8.8)], (17, 7), -math.pi / 4), "iron", 0.3, "head", round_px=0.6)
    F.capsule((15.6, 8.4), (16.8, 7.2), 1.2, 1.2, "dark_iron", 0.2, "socket")
    return F.resolve().image()


@icon("maul")
def _maul():
    F = Frame(SIZE, SIZE)
    F.capsule((3.5, 20.5), (14, 10), 1.1, 1.0, "wood", 0.0, "haft")
    # The head lies across the haft (a hammer, not a cleaver).
    F.polygon(rot([(10.5, 5.5), (21.5, 5.5), (21.5, 11.5), (10.5, 11.5)], (16, 8.5), math.pi / 4), "iron", 0.3, "head", round_px=1.2, curve=0.4)
    return F.resolve().image()


@icon("skillet")
def _skillet():
    # A frying pan seen from above at three-quarters: a wide oval with a rim and a dark, greasy
    # inside, the handle down to the bottom left like every hilt in the set.
    F = Frame(SIZE, SIZE)
    F.capsule((9.0, 14.5), (2.5, 21.0), 1.4, 1.1, "wood", 0.0, "handle")
    F.capsule((9.6, 13.9), (8.0, 15.5), 1.2, 1.2, "dark_iron", 0.1, "socket")
    F.ellipse((14.5, 9.5), 8.4, 6.6, "iron", 0.2, "pan")              # the rim catches the light
    F.ellipse((14.8, 10.2), 6.5, 4.7, "dark_iron", 0.25, "inside", flat=True, shade=-0.12)
    img = F.resolve().image()
    px(img, 12, 9, "dark_iron", 4); px(img, 13, 9, "dark_iron", 3)   # a gleam of fat in the pan
    return img


@icon("flail")
def _flail():
    # The chain is what makes it a flail: a haft, three big links sagging between, the ball free.
    F = Frame(SIZE, SIZE)
    F.capsule((2.5, 21.5), (8.5, 15.5), 1.3, 1.1, "wood", 0.0, "handle")
    F.ellipse((8.8, 15.2), 1.4, 1.4, "iron", 0.1, "cap")
    links = [(10.8, 14.2), (12.3, 12.0), (13.4, 9.6)]
    for k, c in enumerate(links):
        F.ellipse(c, 1.25, 0.9, "iron", 0.15 + 0.01 * k, "link%d" % k, angle=(-0.9 if k % 2 else 0.6))
    F.ellipse((17.0, 6.5), 3.6, 3.6, "dark_iron", 0.3, "ball")
    for a in range(6):
        ang = a * math.pi / 3 + 0.3
        c = (17.0 + math.cos(ang) * 3.9, 6.5 + math.sin(ang) * 3.9)
        F.polygon(rot([(c[0] - 0.9, c[1] - 0.7), (c[0] + 1.6, c[1]), (c[0] - 0.9, c[1] + 0.7)], c, ang), "iron", 0.35, "spike%d" % a, round_px=0.3)
    img = F.resolve().image()
    for k, (x, y) in enumerate(links):
        px(img, x, y, "dark_iron", 0)                              # the hole through each link
    return img


@icon("crossbow")
def _crossbow():
    F = Frame(SIZE, SIZE)
    F.capsule((12, 22), (12, 5), 1.4, 1.1, "wood", 0.0, "stock")
    F.capsule((3, 10), (12, 6), 0.9, 0.9, "dark_iron", 0.2, "limb_l")
    F.capsule((12, 6), (21, 10), 0.9, 0.9, "dark_iron", 0.2, "limb_r")
    F.capsule((3.2, 10.2), (20.8, 10.2), 0.35, 0.35, "linen", 0.15, "string")
    F.capsule((12, 9), (12, 2.5), 0.5, 0.4, "iron", 0.3, "bolt")
    return F.resolve().image()


@icon("bow")
def _bow():
    F = Frame(SIZE, SIZE)
    pts = [(7, 2), (11, 5), (13.5, 9), (14, 12), (13.5, 15), (11, 19), (7, 22)]
    for k in range(len(pts) - 1):
        F.capsule(pts[k], pts[k + 1], 1.1, 1.1, "wood", 0.1 + 0.01 * k, "limb%d" % k)
    F.capsule((7.3, 2.5), (7.3, 21.5), 0.35, 0.35, "linen", 0.0, "string")
    F.capsule((4, 20), (20, 4), 0.55, 0.55, "old_wood", 0.3, "arrow")
    F.polygon(rot([(19, 3), (22.5, 4.5), (19, 6)], (20.5, 4.5), -math.pi / 4), "iron", 0.4, "tip", round_px=0.4)
    return F.resolve().image()


@icon("sling")
def _sling():
    F = Frame(SIZE, SIZE)
    F.capsule((6, 3), (10, 14), 0.45, 0.45, "linen", 0.0, "cord_l")
    F.capsule((18, 3), (14, 14), 0.45, 0.45, "linen", 0.0, "cord_r")
    F.ellipse((12, 16), 5.0, 3.6, "leather", 0.2, "pouch")
    F.ellipse((12, 14.2), 2.6, 2.3, "grey_cloth", 0.4, "stone")
    return F.resolve().image()


# --- Throwables -------------------------------------------------------------------------------------------
@icon("wasps")
def _wasps():
    F = Frame(SIZE, SIZE)
    F.ellipse((11, 14), 6.5, 7.0, "clay", 0.0, "jar")
    F.ellipse((11, 7.5), 4.0, 1.6, "linen", 0.3, "cloth")
    img = F.resolve().image()
    for x, y in ((18, 5), (20, 8), (17, 10), (4, 5)):
        px(img, x, y, "ochre", 5)
        px(img, x + 1, y, "black", 1)
    return img


@icon("grease")
def _grease():
    # A bucket of grease: staves and iron hoops, a rope bail over the top, the grease black and
    # glossy at the brim with a run of it down the side.
    F = Frame(SIZE, SIZE)
    F.capsule((5.0, 9.0), (12, 2.5), 0.55, 0.55, "linen", -0.2, "bail_l")
    F.capsule((12, 2.5), (19.0, 9.0), 0.55, 0.55, "linen", -0.2, "bail_r")
    F.polygon([(4.5, 9), (19.5, 9), (17.5, 22), (6.5, 22)], "old_wood", 0.0, "bucket", round_px=1.0, curve=0.7)
    F.ellipse((12, 9.2), 7.6, 2.4, "old_wood", 0.1, "rim", shade=0.08)
    F.ellipse((12, 9.6), 6.6, 1.8, "soot", 0.2, "grease", shade=0.1)
    F.capsule((5.3, 13), (18.7, 13), 0.7, 0.7, "dark_iron", 0.3, "hoop1")
    F.capsule((6.1, 19), (17.9, 19), 0.7, 0.7, "dark_iron", 0.3, "hoop2")
    F.capsule((15.2, 10.0), (15.4, 16.0), 0.7, 0.5, "soot", 0.4, "drip")
    img = F.resolve().image()
    for x in (8, 11, 14):
        for y in range(15, 18):
            px(img, x, y, "old_wood", 1)                            # the joins between staves
    px(img, 10, 9, "soot", 5); px(img, 11, 9, "soot", 4)             # the shine on the grease
    return img


@icon("firepot")
def _firepot():
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 15), 6.5, 6.5, "clay", 0.0, "pot")
    F.capsule((12, 9), (12, 6), 1.6, 1.4, "linen", 0.2, "plug")
    F.ellipse((13, 3.5), 1.8, 2.6, "flame", 0.4, "flame")
    return F.resolve().image()


@icon("riftshard")
def _riftshard():
    F = Frame(SIZE, SIZE)
    F.polygon([(12, 2), (18, 10), (13, 22), (6, 11)], "rift", 0.0, "shard", round_px=0.8)
    F.polygon([(12, 4), (14.5, 10), (12.5, 19), (9.5, 11)], "teal", 0.1, "core", round_px=0.6, shade=0.25)
    return F.resolve().image()


# --- Gear -----------------------------------------------------------------------------------------------
@icon("head")
def _head():
    # The kettle hat, as worn by the guards: a domed crown with a raised ridge and a broad brim,
    # seen from a little above so the front of the brim shows below the dome.
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 15.0), 10.8, 3.6, "iron", 0.0, "brim", shade=-0.06)
    F.ellipse((12, 12.5), 6.8, 8.0, "iron", 0.2, "dome", max_y=15.2)
    img = F.resolve().image()
    for y in range(6, 14):
        px(img, 11, y, "iron", 6)                                   # the ridge catching the light
    return img


@icon("torso")
def _torso():
    F = Frame(SIZE, SIZE)
    # A breastplate: shoulders, a neckline, the waist drawn in.
    F.polygon([(3, 6), (8, 3), (10, 6.5), (14, 6.5), (16, 3), (21, 6), (19, 13), (18, 20), (6, 20), (5, 13)],
              "bronze", 0.0, "cuirass", round_px=1.6, curve=0.3)
    F.capsule((12, 8), (12, 18), 0.6, 0.6, "gold", 0.2, "ridge")
    F.capsule((7, 19), (17, 19), 0.8, 0.8, "dark_leather", 0.3, "belt")
    return F.resolve().image()


@icon("hands")
def _hands():
    # A leather glove with a short gauntlet cuff: four fingers marked by seams, the thumb off to
    # the side, the cuff only a little wider than the wrist.
    F = Frame(SIZE, SIZE)
    F.polygon([(6.5, 15), (16, 15), (16.5, 10.5), (20, 7.5), (18, 5.5), (15.5, 7.5), (15.5, 2.5), (6.5, 2.5), (6, 9)],
              "leather", 0.1, "glove", round_px=1.5, curve=0.5)
    F.polygon([(6.2, 14), (16.3, 14), (18, 21.5), (4.5, 21.5)], "dark_leather", 0.2, "cuff", round_px=1.0, curve=0.5)
    img = F.resolve().image()
    for x in (9, 11, 13):
        for y in range(3, 7):
            px(img, x, y, "leather", 2)                              # the seams between fingers
    for x in range(6, 18):
        px(img, x, 15, "dark_leather", 1)                            # the cuff's edge
    return img


@icon("feet")
def _feet():
    F = Frame(SIZE, SIZE)
    F.polygon([(7, 2), (14, 2), (14, 15), (21, 17), (21, 21), (5, 21), (6, 14)], "leather", 0.0, "boot", round_px=1.6, curve=0.3)
    F.capsule((7, 5), (14, 5), 0.8, 0.8, "dark_leather", 0.2, "strap")
    return F.resolve().image()


@icon("back")
def _back():
    # A cloak hung up: a gathered collar and a brooch, round shoulders, folds falling to the hem.
    F = Frame(SIZE, SIZE)
    F.polygon([(8.5, 3), (15.5, 3), (19.5, 6.5), (21.5, 21), (17, 22), (12, 21), (7, 22), (2.5, 21), (4.5, 6.5)],
              "madder", 0.0, "cloak", round_px=2.0, curve=0.6)
    F.ellipse((12, 4.6), 5.2, 2.3, "madder", 0.2, "collar", shade=-0.08)
    F.ellipse((9.2, 6.2), 1.7, 1.5, "gold", 0.4, "brooch")
    img = F.resolve().image()
    for x0, x1 in ((8, 6), (12, 12), (16, 18)):
        for y in range(9, 21):
            t = (y - 9) / 12
            px(img, x0 + (x1 - x0) * t, y, "madder", 1)               # folds spreading to the hem
    return img


# --- Supplies ---------------------------------------------------------------------------------------------
@icon("ammo")
def _ammo():
    F = Frame(SIZE, SIZE)
    for k, dx in enumerate((-3, 0, 3)):
        F.capsule((8 + dx, 21), (14 + dx, 4), 0.7, 0.6, "old_wood", 0.1 * k, "bolt%d" % k)
        F.polygon([(13 + dx, 4.5), (14.3 + dx, 1.5), (15.5 + dx, 4.5)], "iron", 0.3 + 0.1 * k, "tip%d" % k, round_px=0.3)
    F.capsule((5.5, 14), (16.5, 14), 1.0, 1.0, "leather", 0.6, "band")
    return F.resolve().image()


@icon("heal")
def _heal():
    # A roll of linen bandage: the coiled end facing you, a strip trailing off, and a red cross
    # big enough to read at a glance.
    F = Frame(SIZE, SIZE)
    F.capsule((9, 14), (15, 11), 5.6, 5.6, "white_cloth", 0.0, "roll")
    F.ellipse((8.5, 14.3), 4.4, 5.4, "linen", 0.3, "end", shade=0.05)
    F.polygon([(14, 17.5), (21.5, 19), (21, 21.6), (13.2, 20)], "white_cloth", 0.1, "tail", round_px=0.8)
    img = F.resolve().image()
    for a in range(0, 360, 12):
        px(img, 8.5 + math.cos(math.radians(a)) * 2.4, 14.3 + math.sin(math.radians(a)) * 3.0, "linen", 3)   # one turn of the coil
    px(img, 8, 14, "linen", 1); px(img, 9, 14, "linen", 1); px(img, 8, 15, "linen", 1); px(img, 9, 15, "linen", 1)   # the hole
    for x in range(16, 23):
        for y in range(3, 5):
            px(img, x, y, "red", 5 if y == 3 else 4)
    for y in range(0, 8):
        for x in range(18, 20):
            px(img, x, y, "red", 5 if x == 18 else 4)
    return img


# --- Symbols ----------------------------------------------------------------------------------------------
@icon("coin")
def _coin():
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 12), 8.0, 8.0, "gold", 0.0, "coin")
    F.ellipse((12, 12), 5.2, 5.2, "gold", 0.1, "face", shade=-0.2)
    img = F.resolve().image()
    for y in range(9, 16):
        px(img, 12, y, "gold", 6)
    return img


@icon("skull")
def _skull():
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 10), 8.0, 7.5, "bone", 0.0, "cranium")
    F.polygon([(7, 14), (17, 14), (16, 21), (8, 21)], "bone", 0.1, "jaw", round_px=1.2)
    F.ellipse((9, 11), 2.0, 2.2, "black", 0.3, "eye_l", flat=True)
    F.ellipse((15, 11), 2.0, 2.2, "black", 0.3, "eye_r", flat=True)
    img = F.resolve().image()
    px(img, 12, 15, "black", 1)
    for x in (9, 11, 13, 15):
        px(img, x, 19, "black", 2)
    return img


@icon("heart")
def _heart():
    """One solid heart, lit as a single form: two lobes merged by a shallow notch (no crease
    down the middle), a glint on the upper left, darker toward the lower right. A brighter red
    than the cloth ramps so it reads as health at HUD size."""
    ramp = [(58, 10, 16), (104, 18, 26), (150, 28, 34), (190, 42, 44), (222, 74, 66), (246, 150, 130)]
    img = np.zeros((SIZE, SIZE, 4), np.uint8)
    cx, r, ly, tip = 11.5, 5.3, 8.8, 21.0
    lobes = ((cx - 4.3, ly), (cx + 4.3, ly))
    for y in range(SIZE):
        for x in range(SIZE):
            px_, py_ = x + 0.5, y + 0.5
            inside = any((px_ - lx) ** 2 + (py_ - ly) ** 2 <= r * r for lx, _ in lobes)
            # The point: a V from the lobes' outer sides down to the tip.
            if not inside and ly <= py_ <= tip:
                half = (cx - lobes[0][0] + r * 0.93) * (tip - py_) / (tip - ly)
                inside = abs(px_ - cx) <= half
            if not inside:
                continue
            u = (px_ - cx) / 10.0
            v = (ly - py_) / 12.0
            shade = 0.55 - 0.35 * u + 0.45 * v
            i = int(np.clip(round(1 + shade * 3.2), 1, 4))
            img[y, x, :3] = ramp[i]
            img[y, x, 3] = 255
    for x, y in ((6, 6), (7, 6), (6, 7), (7, 5)):
        if img[y, x, 3]:
            img[y, x, :3] = ramp[5]
    return img


@icon("shield")
def _shield():
    F = Frame(SIZE, SIZE)
    F.polygon([(4, 3), (20, 3), (20, 12), (12, 21), (4, 12)], "iron", 0.0, "shield", round_px=1.5, curve=0.5)
    F.polygon([(10.5, 3), (13.5, 3), (13.5, 18), (10.5, 18)], "red", 0.1, "pale", round_px=0.5)
    return F.resolve().image()


@icon("crowd")
def _crowd():
    """The crowd's demand: a horn."""
    F = Frame(SIZE, SIZE)
    F.polygon([(3, 9), (9, 11), (19, 4), (21, 7), (21, 17), (19, 20), (9, 13), (3, 15)], "bronze", 0.0, "horn", round_px=1.5, curve=0.3)
    F.ellipse((20, 12), 2.0, 7.5, "gold", 0.1, "bell", shade=-0.2)
    return F.resolve().image()


@icon("hourglass")
def _hourglass():
    F = Frame(SIZE, SIZE)
    F.capsule((5, 3), (19, 3), 1.2, 1.2, "wood", 0.2, "top")
    F.capsule((5, 21), (19, 21), 1.2, 1.2, "wood", 0.2, "bottom")
    F.polygon([(7, 4), (17, 4), (13, 12), (17, 20), (7, 20), (11, 12)], "pewter", 0.0, "glass", round_px=1.0)
    F.polygon([(9, 17), (15, 17), (16, 20), (8, 20)], "ochre", 0.1, "sand", round_px=0.6)
    return F.resolve().image()


@icon("tree")
def _tree():
    """The upgrade trees."""
    F = Frame(SIZE, SIZE)
    F.capsule((12, 21), (12, 11), 1.6, 1.1, "wood", 0.0, "trunk")
    F.ellipse((12, 9), 7.5, 6.5, "moss", 0.2, "crown")
    F.ellipse((8, 11), 3.5, 3.0, "moss", 0.15, "crown_l")
    F.ellipse((16, 11), 3.5, 3.0, "moss", 0.15, "crown_r")
    return F.resolve().image()


@icon("flag")
def _flag():
    """Ready: the next wave now."""
    F = Frame(SIZE, SIZE)
    F.capsule((6, 22), (6, 2), 0.9, 0.8, "old_wood", 0.0, "pole")
    F.polygon([(7, 3), (20, 5), (16, 8.5), (20, 12), (7, 12)], "madder", 0.2, "banner", round_px=1.0, curve=0.2)
    return F.resolve().image()


@icon("boot")
def _boot():
    return _feet()


@icon("cage")
def _cage():
    F = Frame(SIZE, SIZE)
    F.capsule((12, 0), (12, 4), 0.6, 0.6, "dark_iron", 0.0, "chain")
    F.capsule((4, 5), (20, 5), 1.0, 1.0, "dark_iron", 0.1, "top")
    F.capsule((4, 21), (20, 21), 1.0, 1.0, "dark_iron", 0.1, "floor")
    for k, x in enumerate((4.5, 9.5, 14.5, 19.5)):
        F.capsule((x, 5), (x, 21), 0.6, 0.6, "iron", 0.2 + 0.01 * k, "bar%d" % k)
    return F.resolve().image()


# --- Upgrade symbols (the upgrade trees draw a base icon with a small badge) -----------------------------
@icon("flame")
def _flame():
    F = Frame(SIZE, SIZE)
    F.polygon([(12, 2), (17, 9), (19, 15), (16, 21), (8, 21), (5, 15), (8, 9), (10, 11)], "flame", 0.0, "outer", round_px=2.0, curve=0.4)
    F.polygon([(12, 9), (15, 14), (14, 20), (10, 20), (9, 15)], "flame", 0.1, "inner", round_px=1.5, shade=0.5)
    return F.resolve().image()


@icon("bolt")
def _bolt():
    F = Frame(SIZE, SIZE)
    F.polygon([(14, 1), (6, 13), (11, 13), (8, 23), (18, 9), (13, 9), (17, 1)], "rift", 0.0, "bolt", round_px=0.6, shade=0.3)
    return F.resolve().image()


@icon("fist")
def _fist():
    F = Frame(SIZE, SIZE)
    F.polygon([(6, 8), (18, 8), (19, 16), (16, 21), (8, 21), (5, 16)], "linen", 0.0, "hand", round_px=2.5)
    for k in range(4):
        F.ellipse((7.5 + k * 3.2, 8.5), 1.8, 2.4, "linen", 0.1 + k * 0.01, "knuckle%d" % k)
    F.capsule((4.5, 13), (9, 15), 1.6, 1.4, "linen", 0.2, "thumb")
    F.polygon([(7, 20), (17, 20), (16, 24), (8, 24)], "leather", 0.0, "cuff", round_px=0.5)
    return F.resolve().image()


@icon("pit")
def _pit():
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 13), 10.0, 7.0, "soot", 0.0, "rim")
    F.ellipse((12, 14), 8.0, 5.0, "black", 0.1, "hole", flat=True)
    img = F.resolve().image()
    for x in range(7, 18):
        px(img, x, 19, "soot", 4)
    return img


@icon("wall")
def _wall():
    F = Frame(SIZE, SIZE)
    for r in range(4):
        y = 4 + r * 4.5
        off = 0 if r % 2 == 0 else 3.5
        for c in range(4):
            x = 2 + off + c * 7
            if x > 19:
                continue
            F.polygon([(x, y), (x + 6.2, y), (x + 6.2, y + 3.8), (x, y + 3.8)], "iron", 0.01 * (r * 4 + c), "b%d%d" % (r, c), round_px=0.6)
    return F.resolve().image()


@icon("wing")
def _wing():
    """Speed: three swept streaks."""
    F = Frame(SIZE, SIZE)
    for k, (y, l) in enumerate(((6, 16), (12, 19), (18, 13))):
        F.capsule((21, y), (21 - l, y + 2), 1.6, 0.6, "white_cloth", 0.05 * k, "s%d" % k)
    return F.resolve().image()


@icon("star")
def _star():
    import math as _m
    pts = []
    for k in range(10):
        r = 10.0 if k % 2 == 0 else 4.2
        a = -_m.pi / 2 + k * _m.pi / 5
        pts.append((12 + _m.cos(a) * r, 12.5 + _m.sin(a) * r))
    F = Frame(SIZE, SIZE)
    F.polygon(pts, "gold", 0.0, "star", round_px=0.5, shade=0.2)
    return F.resolve().image()


@icon("plus")
def _plus():
    F = Frame(SIZE, SIZE)
    F.polygon([(9, 3), (15, 3), (15, 9), (21, 9), (21, 15), (15, 15), (15, 21), (9, 21), (9, 15), (3, 15), (3, 9), (9, 9)], "moss", 0.0, "plus", round_px=0.8, shade=0.6)
    return F.resolve().image()


@icon("arrow")
def _arrow():
    F = Frame(SIZE, SIZE)
    F.polygon([(12, 2), (21, 12), (15, 12), (15, 22), (9, 22), (9, 12), (3, 12)], "gold", 0.0, "arrow", round_px=0.8, shade=0.2)
    return F.resolve().image()


@icon("arc")
def _arc():
    """A sweep: a half circle of motion."""
    import math as _m
    F = Frame(SIZE, SIZE)
    for k in range(7):
        a0 = _m.pi + k * _m.pi / 7
        a1 = _m.pi + (k + 1) * _m.pi / 7
        F.capsule((12 + _m.cos(a0) * 9, 16 + _m.sin(a0) * 9), (12 + _m.cos(a1) * 9, 16 + _m.sin(a1) * 9), 1.8, 1.8, "white_cloth", 0.01 * k, "a%d" % k)
    return F.resolve().image()


@icon("lock")
def _lock():
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 9), 5.5, 6.0, "dark_iron", 0.0, "shackle", hole=((12, 9), 3.2, 3.8))
    F.polygon([(5, 10), (19, 10), (19, 21), (5, 21)], "bronze", 0.1, "body", round_px=1.5)
    F.ellipse((12, 15), 1.5, 1.5, "black", 0.2, "hole", flat=True)
    return F.resolve().image()


@icon("frostglass")
def _frostglass():
    # Frostglass: a Rift stone gone cold. Pale blue-white and faceted like a gem, frost feathered
    # over it, distinct at a glance from the teal Rift shard (a long single splinter).
    F = Frame(SIZE, SIZE)
    F.polygon([(12, 3), (18.5, 8), (18, 16), (12, 21.5), (5.5, 16), (6, 8)], "rime", 0.0, "stone", round_px=0.7, curve=0.3)
    F.polygon([(12, 3), (18.5, 8), (12, 10.5), (6, 8)], "rime", 0.15, "top", round_px=0.4, flat=True, shade=0.35)
    F.polygon([(6, 8), (12, 10.5), (12, 21.5), (5.5, 16)], "rime", 0.1, "left", round_px=0.4, flat=True, shade=0.12)
    F.polygon([(12, 10.5), (18.5, 8), (18, 16), (12, 21.5)], "rime", 0.1, "right", round_px=0.4, flat=True, shade=-0.15)
    img = F.resolve().image()
    for (x, y) in ((9, 6), (10, 6), (14, 13), (8, 12)):
        px(img, x, y, "rime", 6)                                         # frost glints
    for (x, y) in ((4, 5), (20, 18), (19, 4)):
        px(img, x, y, "rime", 5)                                         # motes of frost round it
    return img


def build():
    os.makedirs(OUT, exist_ok=True)
    names = list(ICONS)
    rows = (len(names) + COLS - 1) // COLS
    atlas = np.zeros((rows * SIZE, COLS * SIZE, 4), np.uint8)
    index = {}
    for i, n in enumerate(names):
        img = ICONS[n]()
        img = outline(img)
        r, c = divmod(i, COLS)
        atlas[r * SIZE:(r + 1) * SIZE, c * SIZE:(c + 1) * SIZE] = img
        index[n] = i
    Image.fromarray(atlas, "RGBA").save(os.path.join(OUT, "icons.png"))
    with open(os.path.join(OUT, "icons.json"), "w") as f:
        json.dump({"size": SIZE, "cols": COLS, "icons": index}, f, indent=1, sort_keys=True)
    sheet = Image.new("RGBA", (COLS * SIZE * 4 + COLS * 8, rows * SIZE * 4 + rows * 8), (52, 46, 60, 255))
    big = Image.fromarray(atlas, "RGBA")
    for i, n in enumerate(names):
        r, c = divmod(i, COLS)
        cell = big.crop((c * SIZE, r * SIZE, (c + 1) * SIZE, (r + 1) * SIZE)).resize((SIZE * 4, SIZE * 4), Image.NEAREST)
        sheet.alpha_composite(cell, (c * (SIZE * 4 + 8) + 4, r * (SIZE * 4 + 8) + 4))
    sheet.save(os.path.join(st.OUT, "icons_x4.png"))
    print("Wrote", len(names), "icons")


if __name__ == "__main__":
    build()

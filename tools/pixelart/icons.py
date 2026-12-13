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
    F = Frame(SIZE, SIZE)
    _blade(F, (19.5, 4.5), 15, 1.5, "dark_iron", "leather", "dark_leather", "dark_iron")
    img = F.resolve().image()
    for x, y in ((14, 10), (16, 8), (12, 12), (17, 6)):
        px(img, x, y, "ochre", 2)    # rust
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
    F = Frame(SIZE, SIZE)
    F.capsule((13.5, 13.5), (21, 21), 1.3, 1.1, "wood", 0.0, "handle")
    F.ellipse((9, 9), 7.0, 7.0, "dark_iron", 0.2, "pan")
    F.ellipse((8.6, 8.6), 5.0, 5.0, "iron", 0.25, "inside", shade=-0.25)
    return F.resolve().image()


@icon("flail")
def _flail():
    F = Frame(SIZE, SIZE)
    F.capsule((2.5, 21.5), (8.5, 15.5), 1.2, 1.1, "wood", 0.0, "handle")
    for k in range(4):
        t = (k + 0.5) / 4
        F.ellipse((8.5 + 5 * t, 15.5 - 5.5 * t), 0.9, 0.9, "iron", 0.1 + 0.01 * k, "link%d" % k)
    F.ellipse((16.5, 7.5), 4.3, 4.3, "dark_iron", 0.3, "ball")
    for a in range(6):
        ang = a * math.pi / 3
        c = (16.5 + math.cos(ang) * 4.6, 7.5 + math.sin(ang) * 4.6)
        F.polygon(rot([(c[0] - 1, c[1]), (c[0] + 1.8, c[1]), (c[0] - 1, c[1] + 0.01)], c, ang), "iron", 0.35, "spike%d" % a, round_px=0.3)
    return F.resolve().image()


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
    F = Frame(SIZE, SIZE)
    F.polygon([(4, 7), (20, 7), (18, 21), (6, 21)], "old_wood", 0.0, "bucket", round_px=1.2, curve=0.6)
    F.ellipse((12, 7.5), 8.0, 2.4, "dark_leather", 0.2, "grease", flat=True, shade=0.15)
    F.capsule((4.6, 12), (19.4, 12), 0.7, 0.7, "dark_iron", 0.3, "band")
    return F.resolve().image()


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
    F = Frame(SIZE, SIZE)
    F.ellipse((12, 13), 8.0, 8.5, "iron", 0.0, "dome", max_y=14.0)
    F.ellipse((12, 14.2), 10.5, 2.2, "dark_iron", 0.2, "brim")
    F.capsule((12, 14), (12, 20), 1.0, 0.9, "iron", 0.3, "nasal")
    return F.resolve().image()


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
    F = Frame(SIZE, SIZE)
    F.polygon([(6, 21), (15, 21), (16, 12), (18, 9), (16, 7), (13, 10), (13, 3), (7, 3), (6, 12)], "leather", 0.0, "glove", round_px=1.6, curve=0.4)
    F.capsule((6.5, 18), (15.5, 18), 0.9, 0.9, "iron", 0.2, "cuff")
    return F.resolve().image()


@icon("feet")
def _feet():
    F = Frame(SIZE, SIZE)
    F.polygon([(7, 2), (14, 2), (14, 15), (21, 17), (21, 21), (5, 21), (6, 14)], "leather", 0.0, "boot", round_px=1.6, curve=0.3)
    F.capsule((7, 5), (14, 5), 0.8, 0.8, "dark_leather", 0.2, "strap")
    return F.resolve().image()


@icon("back")
def _back():
    F = Frame(SIZE, SIZE)
    F.polygon([(8, 3), (16, 3), (21, 21), (3, 21)], "madder", 0.0, "cloak", round_px=2.0, curve=0.3)
    F.ellipse((12, 4.5), 2.2, 1.6, "gold", 0.3, "brooch")
    return F.resolve().image()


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
    F = Frame(SIZE, SIZE)
    F.ellipse((10, 12), 7.0, 7.0, "white_cloth", 0.0, "roll")
    F.ellipse((10, 12), 2.2, 2.2, "linen", 0.1, "core", shade=-0.3)
    F.polygon([(14, 16), (22, 18), (21, 21), (13, 19)], "white_cloth", -0.1, "tail", round_px=0.8)
    img = F.resolve().image()
    for x, y in ((15, 5), (16, 5), (17, 5), (16, 4), (16, 6)):
        px(img, x + 3, y - 1, "red", 5)   # a red cross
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

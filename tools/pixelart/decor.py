"""Decorations for the floors: furnishings, hangings, rugs and clutter.

Drawn with the same renderer as the characters (sprite_engine: rounded, lit forms, muted
hue-shifted ramps, a selective outline) so they sit in the same world. Each object is one
image, plus a normal map so torchlight shades it, and an entry in decor.json telling the
game how to place it:
  anchor  "floor" (lies flat, centred: rugs, stains), "stand" (stands on the floor, the
          image's bottom edge at the node: barrels, beds), "wall" (hangs on a wall's face,
          bottom edge at the node: tapestries, shelves)
  solid   [w, h] of a low collision box at the foot (blocks walking, not sight), or none
  light   radius of a small warm light (candles, lanterns), or none
  fuel    true if fire you start spreads into it (bedding, straw, rugs, sacks)

  python3 tools/pixelart/decor.py
Outputs: assets/art/decor/<kind>.png, <kind>_n.png, decor.json, and a preview sheet
assets/art/style_test/decor_x3.png.
"""
import os, sys, json, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import style_test as st
from sprite_engine import Frame, RGB, col, put
from characters import outline

OUT = os.path.join(st.ROOT, "assets", "art", "decor")
KINDS = {}


# Things fire you've started will spread into (as it does over straw on the floor).
FUEL = {"straw_bed", "straw_patch", "rug_red", "rug_blue", "rug_round", "carpet_runner", "sacks", "dummy"}


def kind(name, w, h, anchor="stand", solid=None, light=None):
    def deco(fn):
        KINDS[name] = dict(w=w, h=h, anchor=anchor, solid=solid, light=light, fn=fn)
        return fn
    return deco


# --- Building blocks (top-down three-quarter view: a top face and a front face) ------------
def box(F, x0, yb, w, depth, h, mat, z=0.0, part="box", top_shade=0.14, front_shade=-0.08):
    """A block standing on the floor: its front face rises `h` from yb, its top is `depth` deep."""
    F.polygon([(x0, yb - h), (x0 + w, yb - h), (x0 + w, yb), (x0, yb)], mat, z, part + "_f", flat=True, shade=front_shade)
    F.polygon([(x0, yb - h - depth), (x0 + w, yb - h - depth), (x0 + w, yb - h), (x0, yb - h)], mat, z + 0.01, part + "_t", flat=True, shade=top_shade)


def cylinder(F, cx, yb, rx, h, mat, z=0.0, part="cyl", top=None):
    """An upright cylinder (barrel, bucket, candle): a round-shaded body and a lit top."""
    ry = rx * 0.45
    F.polygon([(cx - rx, yb - h), (cx + rx, yb - h), (cx + rx, yb), (cx - rx, yb)], mat, z, part + "_b", round_px=0.4, curve=1.2)
    F.ellipse((cx, yb), rx, ry, mat, z - 0.01, part + "_base", shade=-0.05)
    F.ellipse((cx, yb - h), rx, ry, top or mat, z + 0.02, part + "_top", flat=True, shade=0.1)


def p(img, x, y, mat, i, a=255):
    put(img, x, y, col(mat, i), a)


def hline(img, x0, x1, y, mat, i):
    for x in range(int(x0), int(x1) + 1):
        p(img, x, y, mat, i)


# --- Floor: rugs, carpets, straw, stains ---------------------------------------------------------
def _rug(w, h, base, border, accent, seed, round_=False):
    img = np.zeros((h, w, 4), np.uint8)
    rng = np.random.default_rng(seed)
    cx, cy = (w - 1) / 2, (h - 1) / 2
    for y in range(h):
        for x in range(w):
            if round_ and ((x - cx) / (w / 2)) ** 2 + ((y - cy) / (h / 2)) ** 2 > 1:
                continue
            fringe = (x < 2 or x > w - 3) and not round_
            if fringe:
                if y % 2 == 0 and 1 < y < h - 2:
                    p(img, x, y, "wax", 2 if x in (0, w - 1) else 3)
                continue
            e = min(x - 2, w - 3 - x, y, h - 1 - y) if not round_ else int((1 - math.hypot((x - cx) / (w / 2), (y - cy) / (h / 2))) * w / 2)
            if e < 1:
                m, i = border, 1
            elif e < 3:
                m, i = border, 3 if (x + y) % 4 else 2
            elif e < 4:
                m, i = base, 1
            else:
                m, i = base, 3
                # A lozenge medallion and a lattice of small diamonds.
                dx, dy = abs(x - cx) / (w * 0.22), abs(y - cy) / (h * 0.3)
                if dx + dy < 1.0:
                    m, i = accent, 3 if dx + dy < 0.55 else 2
                    if dx + dy < 0.25:
                        m, i = border, 4
                elif (x + y) % 6 == 0 or (x - y) % 6 == 0:
                    i = 2
            # Wear: the middle of a rug is trodden paler, and there's grime.
            wear = rng.random()
            if wear < 0.06:
                i = max(i - 1, 0)
            elif wear > 0.97:
                i = min(i + 1, len(RGB[m]) - 1)
            p(img, x, y, m, i)
    return img


@kind("rug_red", 56, 36, "floor")
def rug_red():
    return _rug(56, 36, "madder", "ochre", "woad", 1)


@kind("rug_blue", 48, 32, "floor")
def rug_blue():
    return _rug(48, 32, "woad", "madder", "ochre", 2)


@kind("rug_round", 40, 28, "floor")
def rug_round():
    return _rug(40, 28, "wool_green", "ochre", "madder", 3, round_=True)


@kind("carpet_runner", 26, 120, "floor")
def carpet_runner():
    img = np.zeros((120, 26, 4), np.uint8)
    for y in range(120):
        for x in range(26):
            e = min(x, 25 - x)
            if y < 2 or y > 117:
                if x % 2 == 0:
                    p(img, x, y, "wax", 3)
                continue
            if e < 2:
                p(img, x, y, "ochre", 3 if y % 3 else 2)
            elif e < 3:
                p(img, x, y, "madder", 1)
            else:
                i = 3
                if (y // 6) % 2 == 0 and abs(x - 12.5) < 3:
                    i = 4
                if (y % 12) == 0:
                    i = 2
                p(img, x, y, "madder", i)
    return img


@kind("straw_patch", 30, 18, "floor")
def straw_patch():
    img = np.zeros((18, 30, 4), np.uint8)
    rng = np.random.default_rng(7)
    for _ in range(140):
        x, y = rng.uniform(1, 29), rng.uniform(1, 17)
        if ((x - 15) / 15) ** 2 + ((y - 9) / 9) ** 2 > 1:
            continue
        ang = rng.uniform(-0.5, 0.5)
        for t in range(3):
            p(img, x + math.cos(ang) * t, y + math.sin(ang) * t, "straw", int(rng.integers(1, 6)))
    return img


@kind("bloodstain", 22, 12, "floor")
def bloodstain():
    img = np.zeros((12, 22, 4), np.uint8)
    rng = np.random.default_rng(11)
    for y in range(12):
        for x in range(22):
            r = ((x - 11) / 10) ** 2 + ((y - 6) / 5) ** 2 + rng.uniform(-0.25, 0.25)
            if r < 1.0:
                p(img, x, y, "madder", 0 if r > 0.6 else 1, 200)
    for _ in range(5):
        x, y = rng.uniform(0, 22), rng.uniform(0, 12)
        p(img, x, y, "madder", 1, 200)
    return img


@kind("bones", 20, 12, "floor")
def bones():
    F = Frame(20, 12)
    F.capsule((3, 8), (11, 6), 0.9, 0.9, "bone", 0.0, "b1")
    F.ellipse((3, 8), 1.4, 1.2, "bone", 0.05, "k1"); F.ellipse((11, 6), 1.4, 1.2, "bone", 0.05, "k2")
    F.capsule((8, 10), (16, 9), 0.8, 0.8, "bone", 0.1, "b2")
    F.ellipse((15, 5), 3.0, 2.6, "bone", 0.2, "skull")
    img = F.resolve().image()
    p(img, 14, 5, "black", 1); p(img, 16, 5, "black", 1); p(img, 15, 7, "black", 2)
    return img


# --- Wall hangings ----------------------------------------------------------------------------
def _tapestry(cloth, border, motif, seed):
    w, h = 26, 42
    img = np.zeros((h, w, 4), np.uint8)
    # The rod and its finials.
    hline(img, 0, w - 1, 1, "old_wood", 3); hline(img, 0, w - 1, 2, "old_wood", 1)
    p(img, 0, 1, "pewter", 5); p(img, w - 1, 1, "pewter", 5)
    for y in range(3, h):
        sway = 0.4 * math.sin(y * 0.25 + seed)
        for x in range(2, w - 2):
            e = min(x - 2, w - 3 - x)
            bottom = h - 1 - y
            if bottom < 2 and x % 2 == y % 2:
                p(img, x, y, border, 3)            # a fringe of tassels
                continue
            if bottom < 2:
                continue
            fold = math.sin((x + sway) * 0.9) * 0.5 + 0.5        # vertical folds catching light
            i = 2 + int(round(fold * 2))
            m = cloth
            if e < 2 or bottom < 4 or y < 5:
                m, i = border, 2 + int(round(fold))
            else:
                # The motif: a tree/ key / sun emblem in the middle.
                cx, cy = (w - 1) / 2, h * 0.45
                dx, dy = x - cx, y - cy
                if motif == "key":
                    if (abs(dx) < 1 and -8 < dy < 8) or (dy < -5 and abs(dx) < 3 and abs(dy + 7) < 2.5 and not (abs(dx) < 1.2 and abs(dy + 7) < 1)) or (dy > 4 and 0 < dx < 4 and dy % 3 < 1.5):
                        m, i = "ochre", 3 + int(fold)
                elif motif == "sun":
                    r = math.hypot(dx, dy)
                    if r < 4 or (r < 8 and int(math.degrees(math.atan2(dy, dx))) % 45 < 12):
                        m, i = "ochre", 3 + int(fold)
                else:  # tree
                    if (abs(dx) < 1 and 0 < dy < 9) or (dy < 1 and math.hypot(dx, dy + 3) < 6 and (x + y) % 2 == 0):
                        m, i = ("ochre" if dy > 0 else "moss"), 3 + int(fold)
            p(img, x, y, m, i)
    # Shadow it casts on the wall below the rod.
    return img


@kind("tapestry_red", 26, 42, "wall")
def tapestry_red():
    return _tapestry("madder", "ochre", "key", 0.5)


@kind("tapestry_blue", 26, 42, "wall")
def tapestry_blue():
    return _tapestry("woad", "ochre", "sun", 1.7)


@kind("tapestry_green", 26, 42, "wall")
def tapestry_green():
    return _tapestry("wool_green", "madder", "tree", 2.9)


def _banner(cloth, trim, seed):
    w, h = 16, 38
    img = np.zeros((h, w, 4), np.uint8)
    hline(img, 0, w - 1, 1, "old_wood", 3); hline(img, 0, w - 1, 2, "old_wood", 1)
    for y in range(3, h):
        for x in range(2, w - 2):
            # Swallow-tailed: a notch cut up from the bottom middle.
            notch = h - 1 - y < 7 and abs(x - (w - 1) / 2) < (7 - (h - 1 - y)) * 0.6
            if notch:
                continue
            fold = math.sin(x * 1.1 + seed) * 0.5 + 0.5
            m, i = cloth, 2 + int(round(fold * 2))
            if x in (2, w - 3):
                m, i = trim, 3
            if 10 < y < 18 and abs(x - (w - 1) / 2) < 3 and (x + y) % 2 == 0:
                m, i = trim, 4
            p(img, x, y, m, i)
    return img


@kind("banner_red", 16, 38, "wall")
def banner_red():
    return _banner("madder", "ochre", 0.3)


@kind("banner_blue", 16, 38, "wall")
def banner_blue():
    return _banner("woad", "ochre", 1.3)


@kind("shelf", 34, 30, "wall")
def shelf():
    F = Frame(34, 30)
    for yb in (12, 25):
        box(F, 1, yb, 32, 3, 2, "old_wood", 0.0, "board%d" % yb)
    # Bottles, jars and a couple of books on the boards.
    F.polygon([(4, 10), (7, 10), (7, 3), (4, 3)], "clay", 0.5, "jar1", round_px=0.6, curve=1.0)
    F.ellipse((5.5, 3), 1.5, 0.7, "clay", 0.55, "jar1t", flat=True, shade=0.08)
    F.polygon([(10, 10), (12, 10), (12, 4), (11.5, 2), (10.5, 2), (10, 4)], "moss", 0.5, "bottle", round_px=0.5, curve=1.0)
    for i, (x, m) in enumerate(((15, "madder"), (17, "woad"), (19, "ochre"))):
        F.polygon([(x, 10), (x + 2, 10), (x + 2, 3 + i), (x, 3 + i)], m, 0.5, "book%d" % i, flat=True, shade=-0.02 * i)
    F.polygon([(24, 10), (30, 10), (30, 7), (24, 7)], "pewter", 0.5, "plate", round_px=0.4, curve=0.6)
    F.polygon([(5, 23), (9, 23), (9, 17), (5, 17)], "pewter", 0.5, "tankard", round_px=0.5, curve=1.0)
    F.ellipse((14, 21), 3.0, 2.0, "bread", 0.5, "loaf")
    F.polygon([(20, 23), (23, 23), (23, 16), (22, 15), (21, 15), (20, 16)], "clay", 0.5, "flask", round_px=0.6, curve=1.0)
    F.polygon([(26, 23), (31, 23), (31, 19), (26, 19)], "wood", 0.5, "box", flat=True, shade=0.02)
    return F.resolve().image()


@kind("chains_wall", 14, 30, "wall")
def chains_wall():
    img = np.zeros((30, 14, 4), np.uint8)
    p(img, 3, 1, "iron", 5); p(img, 10, 1, "iron", 5); p(img, 3, 2, "iron", 2); p(img, 10, 2, "iron", 2)   # rings in the wall
    for x0, ln in ((3, 20), (10, 15)):
        for y in range(3, 3 + ln):
            p(img, x0 + (1 if (y // 2) % 2 else 0), y, "iron", 4 if y % 2 else 2)
        # A manacle at the end.
        y = 3 + ln
        for dx, dy in ((-1, 0), (2, 0), (-1, 1), (2, 1), (0, 2), (1, 2)):
            p(img, x0 + dx, y + dy, "dark_iron", 4)
    return img


@kind("tool_rack", 30, 26, "wall")
def tool_rack():
    F = Frame(30, 26)
    box(F, 1, 5, 28, 1.5, 3, "old_wood", 0.0, "rail")
    # Tongs, a hammer, a file and a poker hanging off pegs.
    F.capsule((5, 4), (4, 20), 0.6, 0.6, "dark_iron", 0.5, "tong1"); F.capsule((6.5, 4), (7.5, 20), 0.6, 0.6, "dark_iron", 0.5, "tong2")
    F.capsule((13, 4), (13, 19), 0.8, 0.8, "wood", 0.5, "haft")
    F.polygon([(10, 18), (16, 18), (16, 22), (10, 22)], "iron", 0.6, "head", round_px=0.6, curve=0.5)
    F.capsule((20, 4), (20, 21), 0.6, 0.5, "iron", 0.5, "file")
    F.capsule((25, 4), (26, 23), 0.6, 0.6, "dark_iron", 0.5, "poker")
    return F.resolve().image()


@kind("shield_wall", 16, 18, "wall")
def shield_wall():
    F = Frame(16, 18)
    F.polygon([(2, 2), (14, 2), (14, 9), (8, 16), (2, 9)], "madder", 0.0, "shield", round_px=1.2, curve=0.8)
    F.polygon([(6.5, 2), (9.5, 2), (9.5, 14), (6.5, 14)], "ochre", 0.05, "pale", round_px=0.4, curve=0.6)
    img = F.resolve().image()
    for x in range(2, 15):
        p(img, x, 2, "iron", 4)
    return img


# --- Furnishings --------------------------------------------------------------------------------
@kind("table_set", 44, 16, "stand")
def table_set():
    """What sits on a table: mugs, a tankard, a plate with bread, a candle, a jug."""
    F = Frame(44, 16)
    cylinder(F, 5, 13, 1.8, 4, "wood", 0.0, "mug1", top="old_wood")
    cylinder(F, 11, 11, 1.6, 4, "pewter", 0.0, "cup")
    F.ellipse((20, 11), 4.5, 2.2, "pewter", 0.0, "plate")
    F.ellipse((20, 10), 2.6, 1.6, "bread", 0.1, "bread")
    cylinder(F, 29, 12, 2.2, 6, "clay", 0.0, "jug")
    cylinder(F, 37, 12, 1.0, 5, "wax", 0.0, "candle")
    F.ellipse((37, 12), 2.0, 1.0, "pewter", -0.05, "holder")
    img = F.resolve().image()
    for y, i in ((5, 5), (4, 4), (3, 3)):
        p(img, 37, y, "flame", i)
    p(img, 41, 13, "bread", 2); p(img, 42, 12, "bread", 3)          # crumbs
    return img


@kind("straw_bed", 24, 38, "stand", solid=[20, 30])
def straw_bed():
    F = Frame(24, 38)
    # A straw pallet with a rough wool blanket thrown over it and a rolled sack for a pillow.
    F.polygon([(2, 5), (22, 5), (22, 36), (2, 36)], "straw", 0.0, "pallet", round_px=2.5, curve=0.7)
    # A rough brown wool blanket over the lower half, one corner turned back.
    F.polygon([(3, 19), (21, 17), (21.5, 34), (2.5, 35)], "fur_grey" if False else "rags_dark", 0.3, "blanket", round_px=1.8, curve=0.8)
    F.polygon([(14, 17.6), (21, 17), (19, 22)], "rags", 0.35, "corner", round_px=0.5)
    F.ellipse((12, 9.5), 6.5, 2.8, "linen", 0.4, "pillow")
    img = F.resolve().image()
    rng = np.random.default_rng(5)
    straws = [col("straw", i) for i in range(7)]
    for _ in range(70):
        x, y = rng.uniform(2, 22), rng.uniform(4, 37)
        ix, iy = int(x), int(y)
        if img[iy, ix, 3] and tuple(img[iy, ix, :3]) in straws:
            a = rng.uniform(-0.6, 0.6)
            for t in range(2):
                p(img, x + math.cos(a) * t, y + math.sin(a) * t, "straw", int(rng.integers(2, 6)))
    return img


@kind("bench", 40, 14, "stand", solid=[38, 8])
def bench():
    F = Frame(40, 14)
    box(F, 2, 12, 36, 4, 3, "wood", 0.0, "seat")
    for x in (4, 34):
        F.polygon([(x, 12), (x + 2, 12), (x + 2, 14), (x, 14)], "old_wood", -0.1, "leg%d" % x, flat=True, shade=-0.15)
    return F.resolve().image()


@kind("stool", 12, 12, "stand", solid=[8, 6])
def stool():
    F = Frame(12, 12)
    cylinder(F, 6, 8, 4, 3, "wood", 0.0, "seat")
    for x in (3, 9):
        F.capsule((x, 8), (x - (1 if x < 6 else -1) * 0.8, 11.5), 0.6, 0.5, "old_wood", -0.1, "leg%d" % x)
    return F.resolve().image()


@kind("armour_stand", 20, 38, "stand", solid=[12, 8])
def armour_stand():
    """A wooden stand wearing a mail shirt and a kettle hat."""
    F = Frame(20, 38)
    F.capsule((10, 6), (10, 35), 0.9, 0.9, "old_wood", -0.2, "post")
    F.ellipse((10, 35.5), 5.5, 1.6, "old_wood", -0.25, "foot")
    F.capsule((3, 13), (17, 13), 0.9, 0.9, "old_wood", -0.15, "bar")
    # The mail shirt hanging off the crossbar.
    F.polygon([(3, 12), (17, 12), (16.5, 28), (3.5, 28)], "iron", 0.2, "mail", round_px=1.6, curve=0.9)
    F.ellipse((10, 7), 4.2, 3.4, "iron", 0.3, "helm", max_y=7.5)
    F.ellipse((10, 7.6), 6.0, 1.1, "dark_iron", 0.35, "brim")
    img = F.resolve().image()
    for y in range(13, 28):
        for x in range(4, 17):
            if (x + y) % 2 == 0 and img[y, x, 3] and tuple(img[y, x, :3]) in [col("iron", i) for i in range(2, 7)]:
                img[y, x, :3] = np.clip(img[y, x, :3].astype(int) - 18, 0, 255)   # the rings
    return img


@kind("weapon_rack", 32, 34, "stand", solid=[28, 8])
def weapon_rack():
    F = Frame(32, 34)
    box(F, 2, 32, 28, 4, 4, "old_wood", 0.0, "base")
    F.capsule((2, 12), (30, 12), 0.9, 0.9, "old_wood", 0.0, "rail")
    for i, x in enumerate((6, 12, 18, 24)):
        if i % 2 == 0:
            F.capsule((x, 30), (x, 4), 0.7, 0.7, "wood", 0.2, "spear%d" % i)                     # spears
            F.polygon([(x - 1.4, 5), (x, 0.5), (x + 1.4, 5)], "iron", 0.3, "tip%d" % i, round_px=0.4)
        else:
            F.capsule((x, 30), (x, 10), 0.8, 0.6, "iron", 0.2, "blade%d" % i)                    # swords, points down
            F.capsule((x - 2.2, 9), (x + 2.2, 9), 0.6, 0.6, "dark_iron", 0.25, "guard%d" % i)
            F.capsule((x, 9), (x, 5), 0.6, 0.6, "dark_leather", 0.25, "grip%d" % i)
            F.ellipse((x, 4.5), 1.0, 1.0, "bronze", 0.3, "pommel%d" % i)
    return F.resolve().image()


@kind("barrel", 18, 22, "stand", solid=[14, 8])
def barrel():
    F = Frame(18, 22)
    cylinder(F, 9, 20, 7, 15, "wood", 0.0, "barrel", top="old_wood")
    img = F.resolve().image()
    for y in (8, 17):
        for x in range(2, 17):
            if img[y, x, 3]:
                p(img, x, y, "dark_iron", 2 if x < 10 else 1)          # iron hoops
    return img


@kind("barrels", 32, 24, "stand", solid=[28, 9])
def barrels():
    F = Frame(32, 24)
    cylinder(F, 9, 22, 7, 15, "wood", 0.0, "b1", top="old_wood")
    cylinder(F, 23, 21, 6.5, 14, "old_wood", -0.3, "b2", top="wood")
    img = F.resolve().image()
    for y in (10, 18):
        for x in range(1, 31):
            if img[y, x, 3]:
                p(img, x, y, "dark_iron", 2)
    return img


@kind("sacks", 20, 16, "stand")
def sacks():
    F = Frame(20, 16)
    F.ellipse((7, 10), 6, 5, "linen", 0.0, "s1")
    F.ellipse((14, 11), 5.5, 4.5, "rags", 0.2, "s2")
    F.ellipse((7, 5.5), 2.4, 1.4, "linen", 0.1, "tie1")
    return F.resolve().image()


@kind("chest", 24, 18, "stand", solid=[20, 8])
def chest():
    F = Frame(24, 18)
    box(F, 2, 16, 20, 5, 7, "wood", 0.0, "chest")
    F.polygon([(2, 4), (22, 4), (22, 6), (2, 6)], "old_wood", 0.1, "lid", round_px=0.6, curve=0.6)
    img = F.resolve().image()
    for x in (5, 18):
        for y in range(4, 16):
            p(img, x, y, "dark_iron", 3 if y < 9 else 2)             # iron straps
    p(img, 12, 10, "bronze", 5); p(img, 12, 11, "bronze", 3)       # the lock
    return img


@kind("candles", 12, 14, "stand", light=70)
def candles():
    F = Frame(12, 14)
    cylinder(F, 4, 13, 1.3, 6, "wax", 0.0, "c1")
    cylinder(F, 8, 12.5, 1.1, 4, "wax", 0.1, "c2")
    img = F.resolve().image()
    for (x, y0) in ((4, 6), (8, 8)):
        p(img, x, y0, "flame", 5); p(img, x, y0 - 1, "flame", 4); p(img, x, y0 - 2, "flame", 2)
    for x, y in ((2, 13), (3, 13), (9, 13)):
        p(img, x, y, "wax", 2)                                     # drips
    return img


@kind("candelabra", 16, 30, "stand", solid=[6, 4], light=95)
def candelabra():
    F = Frame(16, 30)
    F.capsule((8, 10), (8, 28), 0.8, 0.9, "dark_iron", 0.0, "stem")
    F.ellipse((8, 28.5), 4.0, 1.4, "dark_iron", -0.05, "foot")
    F.capsule((3, 10), (13, 10), 0.6, 0.6, "dark_iron", 0.05, "arms")
    for x in (3, 8, 13):
        cylinder(F, x, 9.5, 0.9, 4, "wax", 0.1, "c%d" % x)
    img = F.resolve().image()
    for x in (3, 8, 13):
        p(img, x, 5, "flame", 5); p(img, x, 4, "flame", 3)
    return img


@kind("bucket", 12, 12, "stand")
def bucket():
    F = Frame(12, 12)
    cylinder(F, 6, 11, 4, 6, "old_wood", 0.0, "bucket", top="water" if "water" in RGB else None)
    img = F.resolve().image()
    hline(img, 2, 9, 7, "dark_iron", 2)
    return img


# --- The Foundry ----------------------------------------------------------------------------------
@kind("anvil", 26, 20, "stand", solid=[18, 8])
def anvil():
    F = Frame(26, 20)
    box(F, 8, 19, 10, 3, 6, "old_wood", -0.2, "stump")
    F.polygon([(2, 9), (24, 9), (21, 13), (16, 13), (15, 14), (11, 14), (10, 13), (6, 13)], "dark_iron", 0.2, "anvil_f", round_px=0.8, curve=0.4)
    F.polygon([(2, 7), (24, 7), (24, 9), (2, 9)], "iron", 0.25, "anvil_t", round_px=0.5)
    F.polygon([(0, 8), (2, 7), (2, 9)], "iron", 0.25, "horn", round_px=0.3)
    return F.resolve().image()


@kind("grindstone", 22, 22, "stand", solid=[14, 8])
def grindstone():
    F = Frame(22, 22)
    box(F, 3, 20, 16, 3, 5, "old_wood", -0.1, "frame")
    F.ellipse((11, 9), 6.5, 6.5, "grey_cloth", 0.1, "stone")
    F.ellipse((11, 9), 1.4, 1.4, "dark_iron", 0.2, "axle")
    F.capsule((11, 9), (19, 6), 0.6, 0.6, "dark_iron", 0.25, "crank")
    return F.resolve().image()


@kind("coal_pile", 28, 14, "stand")
def coal_pile():
    F = Frame(28, 14)
    rng = np.random.default_rng(3)
    F.ellipse((14, 10), 12, 4, "soot", 0.0, "heap")
    for i in range(22):
        x, y = rng.uniform(4, 24), rng.uniform(5, 12)
        F.ellipse((x, y), rng.uniform(1.0, 1.8), rng.uniform(0.8, 1.4), "soot", 0.1 + i * 0.01, "lump%d" % i)
    img = F.resolve().image()
    p(img, 13, 8, "molten", 2); p(img, 17, 10, "molten", 1)        # a few still smouldering
    return img


@kind("ingots", 20, 12, "stand")
def ingots():
    F = Frame(20, 12)
    for i, (x, y) in enumerate(((2, 11), (8, 11), (14, 11), (5, 8), (11, 8))):
        box(F, x, y, 5, 2, 2, "pewter" if i % 2 else "bronze", 0.1 * i, "ingot%d" % i)
    return F.resolve().image()


@kind("water_trough", 36, 16, "stand", solid=[34, 8])
def water_trough():
    F = Frame(36, 16)
    box(F, 1, 15, 34, 6, 6, "old_wood", 0.0, "trough")
    F.polygon([(3, 4), (33, 4), (33, 8), (3, 8)], "woad", 0.05, "water", flat=True, shade=-0.1)
    img = F.resolve().image()
    hline(img, 5, 14, 5, "woad", 5); hline(img, 20, 27, 6, "woad", 4)   # glints on the water
    return img


# --- The Cistern ----------------------------------------------------------------------------------
@kind("rope_coil", 18, 12, "stand")
def rope_coil():
    F = Frame(18, 12)
    for i, r in enumerate((7.0, 5.2, 3.4)):
        F.ellipse((9, 7), r, r * 0.55, "straw", i * 0.05, "coil%d" % i, hole=((9, 7), r - 1.3, (r - 1.3) * 0.55) if r > 3.5 else None)
    return F.resolve().image()


@kind("net", 26, 30, "wall")
def net():
    img = np.zeros((30, 26, 4), np.uint8)
    hline(img, 0, 25, 1, "old_wood", 3)
    for y in range(2, 28):
        for x in range(2, 24):
            sag = int(2 * math.sin((x - 2) / 22 * math.pi))
            if ((x + y) % 4 == 0 or (x - y) % 4 == 0) and y < 26 - abs(x - 13) * 0.2 + sag:
                p(img, x, y, "straw", 2 if (x + y) % 8 else 3)
    for x, y in ((8, 12), (17, 18)):
        p(img, x, y, "ochre", 4); p(img, x + 1, y, "ochre", 3)      # cork floats
    return img


@kind("lantern_post", 12, 34, "stand", solid=[6, 4], light=110)
def lantern_post():
    F = Frame(12, 34)
    F.capsule((6, 4), (6, 33), 0.8, 0.9, "old_wood", 0.0, "post")
    F.capsule((6, 5), (10, 5), 0.5, 0.5, "dark_iron", 0.05, "arm")
    F.polygon([(8, 7), (12, 7), (11.5, 13), (8.5, 13)], "flame", 0.2, "glass", round_px=0.6)
    img = F.resolve().image()
    for y in range(7, 14):
        p(img, 8, y, "dark_iron", 2); p(img, 11, y, "dark_iron", 1)
    hline(img, 8, 11, 7, "dark_iron", 3); hline(img, 8, 11, 13, "dark_iron", 2)
    return img


@kind("clay_pots", 20, 14, "stand")
def clay_pots():
    F = Frame(20, 14)
    F.ellipse((6, 8), 4.5, 5, "clay", 0.0, "pot1", max_y=12.5)
    F.ellipse((6, 3.2), 2.2, 0.9, "clay", 0.05, "rim1", flat=True, shade=-0.1)
    F.ellipse((14, 9.5), 3.8, 3.8, "clay", 0.1, "pot2")
    img = F.resolve().image()
    for x, y in ((3, 10), (4, 11), (16, 11), (13, 12)):
        p(img, x, y, "moss", 3)                                    # moss creeping up from the damp
    return img


# --- The Arena ------------------------------------------------------------------------------------
@kind("dummy", 18, 34, "stand", solid=[8, 6])
def dummy():
    """A straw training dummy on a post, a crossbar for arms, a sack head, hacked about."""
    F = Frame(18, 34)
    F.capsule((9, 14), (9, 33), 0.9, 0.9, "old_wood", -0.2, "post")
    F.ellipse((9, 33.4), 4.0, 1.2, "old_wood", -0.25, "base")
    F.capsule((2, 13), (16, 13), 1.6, 1.6, "straw", 0.1, "arms")
    F.ellipse((9, 18), 4.6, 6.0, "straw", 0.2, "body")
    F.ellipse((9, 7), 3.4, 3.6, "linen", 0.3, "head")
    img = F.resolve().image()
    for y in (15, 19, 22):
        hline(img, 6, 12, y, "rags_dark", 2)                       # the twine binding it
    p(img, 8, 7, "black", 2); p(img, 10, 7, "black", 2)            # painted eyes
    p(img, 11, 17, "straw", 1); p(img, 12, 18, "straw", 1)         # a gash
    return img


@kind("rake", 10, 30, "stand")
def rake():
    F = Frame(10, 30)
    F.capsule((4, 2), (6, 26), 0.6, 0.6, "wood", 0.0, "shaft")
    F.capsule((1, 26), (9, 26), 0.6, 0.6, "old_wood", 0.1, "head")
    img = F.resolve().image()
    for x in range(1, 10, 2):
        p(img, x, 27, "old_wood", 2); p(img, x, 28, "old_wood", 1)
    return img


# --- Procedural sections: room dressing, doorways and caps (docs/PROCEDURAL_MAPS.md) --------------
@kind("crate", 18, 20, "stand", solid=[16, 8])
def crate():
    F = Frame(18, 20)
    box(F, 1, 19, 16, 6, 11, "wood", 0.0, "crate")
    img = F.resolve().image()
    for y in (9, 14):
        hline(img, 2, 15, y, "old_wood", 1)                        # plank joints on the front
    for (x, y) in ((2, 9), (15, 9), (2, 18), (15, 18)):
        p(img, x, y, "dark_iron", 3)                               # nail heads
    for t in range(12):                                            # a brace across the front
        p(img, 2 + t, 18 - int(t * 0.7), "old_wood", 2)
    return img


@kind("crate_stack", 32, 30, "stand", solid=[30, 12])
def crate_stack():
    F = Frame(32, 30)
    box(F, 1, 29, 15, 6, 10, "wood", 0.0, "a")
    box(F, 16, 29, 15, 6, 10, "old_wood", 0.0, "b")
    box(F, 8, 19, 15, 5, 9, "wood", 0.1, "c")
    img = F.resolve().image()
    for (x0, x1, y) in ((2, 14, 24), (17, 29, 24), (9, 21, 14)):
        hline(img, x0, x1, y, "old_wood", 1)
    return img


@kind("bunk", 40, 26, "stand", solid=[36, 14])
def bunk():
    """A guard's bunk: a plank bed frame on short legs, a rough wool blanket, a straw bolster."""
    F = Frame(40, 26)
    box(F, 1, 25, 38, 14, 6, "old_wood", 0.0, "frame")
    F.polygon([(3, 8), (37, 8), (37, 17), (3, 17)], "grey_cloth", 0.1, "blanket", round_px=1.5, curve=0.5)
    F.ellipse((9, 9.5), 5, 2.4, "straw", 0.15, "bolster")
    img = F.resolve().image()
    for x in range(14, 36, 5):
        p(img, x, 12, "grey_cloth", 1)                             # folds
    return img


@kind("chains", 28, 14, "floor")
def chains():
    """A heap of chain on the floor, a pair of open manacles."""
    img = np.zeros((14, 28, 4), np.uint8)
    pts = [(3 + t * 0.85, 7 + 3.5 * math.sin(t * 0.55)) for t in range(26)]
    for k, (x, y) in enumerate(pts):
        p(img, int(x), int(y), "iron", 4 if k % 2 else 2)
        p(img, int(x), int(y) + 1, "dark_iron", 1)
    for cx in (4, 24):
        for dx, dy in ((-2, -1), (-2, 0), (-2, 1), (2, -1), (2, 0), (2, 1), (-1, -2), (0, -2), (1, -2)):
            p(img, cx + dx, 7 + dy, "dark_iron", 4)
    return img


def _stone(i):
    """The floors' own stone tones (style_test.PALETTE stone0..7), so doorway pieces match the
    baked floor rather than the sprite ramps."""
    return st.rgb("stone%d" % max(0, min(7, i)))


def _sill(w, h, horizontal, seed):
    """A worn threshold spanning a doorway's seam: one long sill slab (worn hollow in the
    middle, iron pivot sockets at the ends), small pavers either side."""
    rng = np.random.default_rng(seed)
    img = np.zeros((h, w, 4), np.uint8)
    L, D = (w, h) if horizontal else (h, w)
    for a in range(L):
        for b in range(D):
            x, y = (a, b) if horizontal else (b, a)
            mid = abs(b - (D - 1) / 2)
            if mid <= 13:                                          # the sill
                edge = min(a, L - 1 - a, 13 - mid)
                wear = math.exp(-((a - L / 2) / (L * 0.22)) ** 2)  # trodden hollow in the middle
                i = 4 if edge > 1 else 2
                if wear > 0.5 and mid < 9:
                    i = 5 if rng.random() < 0.85 else 4           # polished by feet
                if edge < 1:
                    i = 1
                put(img, x, y, _stone(i + 1))
            else:                                                  # pavers either side
                cell = (a // 20, int(b > D / 2))
                ea = a % 20
                if ea < 1:
                    put(img, x, y, _stone(1))
                else:
                    put(img, x, y, _stone(3 + int(rng.random() < 0.12)))
    for a in (4, L - 5):                                           # pivot sockets for a door
        for d in (-1, 0, 1):
            x, y = (a, int(D / 2) + d) if horizontal else (int(D / 2) + d, a)
            put(img, x, y, col("dark_iron", 1))
    return img


@kind("threshold_cells_ns", 120, 64, "floor")
def threshold_cells_ns():
    return _sill(120, 64, True, 3)


@kind("threshold_cells_ew", 64, 120, "floor")
def threshold_cells_ew():
    return _sill(64, 120, False, 4)


@kind("quoin_cells", 40, 52, "stand")
def quoin_cells():
    """Dressed stone on the end of a wall beside an open doorway (a horizontal wall: its top and
    the front face show). Paler, squarer and chamfered next to the rough walling."""
    img = np.zeros((52, 40, 4), np.uint8)
    for y in range(52):
        for x in range(40):
            face = y >= 40
            e = min(x, 39 - x, y if not face else 99, (39 - y) if not face else 99)
            i = 5 if not face else 3
            if e < 2 and not face:
                i = 6 if (x < 2 or y < 2) else 4                   # the chamfer, lit top-left
            put(img, x, y, _stone(i))
    for x in range(40):
        put(img, x, 19, _stone(2)); put(img, x, 40, _stone(1)); put(img, x, 46, _stone(2))   # course joints
    for y in list(range(0, 19)) + list(range(41, 46)):
        put(img, 20, y, _stone(2))
    return img


@kind("quoin_cells_top", 40, 40, "floor")
def quoin_cells_top():
    """The same on a wall that runs north-south: only its top shows."""
    img = np.zeros((40, 40, 4), np.uint8)
    for y in range(40):
        for x in range(40):
            e = min(x, 39 - x, y, 39 - y)
            put(img, x, y, _stone(5 if e >= 2 else (6 if (x < 2 or y < 2) else 4)))
    for x in range(40):
        put(img, x, 19, _stone(2))
    for y in range(0, 19):
        put(img, 20, y, _stone(2))
    return img


def _rubble_top(w, h, seed):
    """Rough rubble infill seen from above: small, uneven stones and pale fresh mortar."""
    rng = np.random.default_rng(seed)
    img = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        for x in range(w):
            put(img, x, y, _stone(2))                              # mortar
    y = 0
    while y < h:
        ch = int(rng.integers(6, 10))
        x = -int(rng.integers(0, 6))
        while x < w:
            cw = int(rng.integers(6, 13))
            tone = int(rng.integers(2, 5))
            for yy in range(y + 1, min(y + ch, h)):
                for xx in range(max(x + 1, 0), min(x + cw, w)):
                    put(img, xx, yy, _stone(tone + 1 if yy > y + 1 else tone + 2))
            x += cw
        y += ch
    return img


@kind("cap_cells_ns", 120, 52, "stand")
def cap_cells_ns():
    """A sealed doorway in a horizontal wall: rubble infill on top, and on the front face the
    old arch (a timber lintel) bricked up with rough, newer stone."""
    img = np.zeros((52, 120, 4), np.uint8)
    img[:40] = _rubble_top(120, 40, 7)
    face = _rubble_top(120, 12, 8)
    face[..., :3] = (face[..., :3] * 0.62).astype(np.uint8)        # the front face is in shadow
    img[40:] = face
    hline(img, 4, 115, 40, "old_wood", 2); hline(img, 4, 115, 41, "old_wood", 1)   # the lintel
    return img


@kind("cap_cells_ew", 40, 120, "floor")
def cap_cells_ew():
    """A sealed doorway in a north-south wall: rubble infill seen from above."""
    return _rubble_top(40, 120, 9)


@kind("stocks", 40, 26, "stand", solid=[36, 10])
def stocks():
    """The stocks: a heavy two-part plank with three holes on squat posts."""
    F = Frame(40, 26)
    for x in (4, 32):
        box(F, x, 25, 5, 4, 14, "old_wood", 0.0, "post%d" % x)
    box(F, 1, 16, 38, 5, 7, "wood", 0.1, "board")
    img = F.resolve().image()
    hline(img, 2, 37, 13, "old_wood", 1)                           # the split between the halves
    for cx in (10, 20, 30):
        for dx in (-2, -1, 0, 1, 2):
            p(img, cx + dx, 13, "black", 1)
        p(img, cx, 12, "black", 1); p(img, cx, 14, "black", 1)
    for x in (2, 37):
        p(img, x, 13, "dark_iron", 3)                              # hasps
    return img


@kind("cauldron", 24, 24, "stand", solid=[20, 10])
def cauldron():
    """A scullery's iron cauldron on a ring of stones (cold: you light the fires down here)."""
    F = Frame(24, 24)
    F.ellipse((12, 20), 11, 4, "pewter", -0.1, "ring", shade=-0.05)
    cylinder(F, 12, 19, 8, 9, "dark_iron", 0.0, "pot", top="black")
    img = F.resolve().image()
    for x in range(6, 19):
        p(img, x, 9, "dark_iron", 4) if x % 3 == 0 else None       # the lip, lit
    p(img, 4, 12, "dark_iron", 3); p(img, 20, 12, "dark_iron", 3)  # handles
    return img


@kind("ledger_desk", 34, 26, "stand", solid=[30, 12])
def ledger_desk():
    """A clerk's sloped desk with an open ledger, an inkwell and a quill, loose papers below."""
    F = Frame(34, 26)
    box(F, 2, 25, 30, 10, 9, "old_wood", 0.0, "desk")
    F.polygon([(8, 8), (26, 8), (27, 15), (7, 15)], "linen", 0.2, "ledger", flat=True, shade=0.25)
    img = F.resolve().image()
    for y in (10, 12, 14):
        hline(img, 9, 15, y, "linen", 2); hline(img, 19, 25, y, "linen", 2)   # lines of writing
    hline(img, 17, 17, 9, "linen", 1)
    p(img, 28, 9, "black", 1); p(img, 28, 8, "black", 2)            # the inkwell
    for t in range(5):
        p(img, 29 + t // 3, 7 - t, "white_cloth", 4)               # the quill
    return img


@kind("treadwheel", 176, 168, "stand", solid=[150, 30])
def treadwheel():
    """THE LANDMARK of the Holding Cells: a great treadwheel crane, two storeys of timber. Men
    walk inside the wheel to wind the cage chain up from the Drop. The wheel faces you (its axle
    runs north-south), so you see the whole ring of treads, its spokes and hub, the A-frame posts
    either side, the winding drum and the chain going down."""
    F = Frame(176, 168)
    cx, cy, R = 88, 82, 74
    for x in (6, 158):                                             # the A-frame posts
        box(F, x, 166, 12, 10, 150, "old_wood", -0.3, "post%d" % x)
    box(F, 4, 18, 168, 8, 8, "old_wood", 0.4, "beam")              # the cross-beam
    F.ellipse((cx, cy), R, R, "wood", 0.0, "rim", hole=((cx, cy), R - 13, R - 13))
    for k in range(8):                                             # spokes
        a = k * math.pi / 4
        F.capsule((cx, cy), (cx + math.cos(a) * (R - 10), cy + math.sin(a) * (R - 10)), 2.4, 2.0, "old_wood", 0.1, "spoke%d" % k)
    F.ellipse((cx, cy), 11, 11, "dark_iron", 0.3, "hub")
    cylinder(F, cx, cy + 6, 6, 10, "iron", 0.35, "drum")
    img = F.resolve().image()
    for k in range(48):                                            # treads across the rim
        a = k * math.tau / 48
        for r_ in range(R - 12, R):
            p(img, int(round(cx + math.cos(a) * r_)), int(round(cy + math.sin(a) * r_)), "old_wood", 1)
    for y in range(cy + 16, 168):                                  # the chain, link by link
        p(img, cx + (1 if (y // 2) % 2 else 0), y, "iron", 4 if y % 2 else 2)
    return img


# --- Build ----------------------------------------------------------------------------------------
def normal_map(img):
    a = img[..., 3] > 0
    lum = img[..., :3].astype(np.float32).mean(-1) / 255.0
    hgt = a * (0.6 + lum * 0.4)
    hp = np.pad(hgt, 1, mode="edge")
    dx = (hp[1:-1, 2:] - hp[1:-1, :-2]) * 1.5
    dy = (hp[2:, 1:-1] - hp[:-2, 1:-1]) * 1.5
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    out = np.zeros(img.shape, np.uint8)
    out[..., :3] = ((n * 0.5 + 0.5) * 255).astype(np.uint8)
    out[..., 3] = 255
    return out


def build():
    os.makedirs(OUT, exist_ok=True)
    meta = {}
    images = {}
    for name, k in KINDS.items():
        img = k["fn"]()
        if k["anchor"] != "floor":
            # Standing things and hangings get the selective outline; rugs lie flat without one.
            pad = np.zeros((img.shape[0] + 2, img.shape[1] + 2, 4), np.uint8)
            pad[1:-1, 1:-1] = img
            img = outline(pad)
        Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".png"))
        Image.fromarray(normal_map(img), "RGBA").save(os.path.join(OUT, name + "_n.png"))
        meta[name] = dict(anchor=k["anchor"], solid=k["solid"], light=k["light"], size=[img.shape[1], img.shape[0]], fuel=name in FUEL)
        images[name] = img
    with open(os.path.join(OUT, "decor.json"), "w") as f:
        json.dump(meta, f, indent=1, sort_keys=True)
    # Preview at 3x.
    s = 3
    cols = 8
    cw, chh = 60 * s, 46 * s
    names = list(images)
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGBA", (cols * cw, rows * chh), (52, 46, 60, 255))
    for i, n in enumerate(names):
        im = Image.fromarray(images[n], "RGBA")
        im = im.resize((im.width * s, im.height * s), Image.NEAREST)
        x = (i % cols) * cw + (cw - im.width) // 2
        y = (i // cols) * chh + (chh - im.height) // 2
        sheet.alpha_composite(im, (x, max(y, 0)))
    sheet.save(os.path.join(st.OUT, "decor_x3.png"))
    print("Wrote", len(images), "decorations to", OUT)


if __name__ == "__main__":
    build()

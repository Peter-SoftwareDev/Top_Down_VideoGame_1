"""Bake the floor art for one procedural SECTION (tools/levels/sections.py, docs/PROCEDURAL_MAPS.md).

A section is a small hand-made room, 550 x 500 (or 1100 x 1000 for the boss's 2 x 2 hall). Its
floor is painted from its features with the same material generators as the hand-made floors
(tools/pixelart/materials.py, bake_floor.py), each room type with its own floor (rock and straw
in the cell row, boards in the barracks, earth in the kennels...), then aged by its layout
(grime along walls and pit rims, damp by water).

THE SEAM BAND. Any two sections must butt together cleanly, whichever they are. So every edge
gets a 32 px border course in the floor's neutral stone: long kerb slabs running along the
edge, square slabs at the corners. Two rooms side by side meet across a double kerb, which
reads as a threshold between rooms (joints can't line up across a seam, and don't need to).

Outputs, into assets/art/sections/:
  <floor>_<id>_albedo.png     floor colours (unlit: Godot lights it)
  <floor>_<id>_normal.png     normal map (OpenGL: red = x, green = up). A MIRRORED section flips
                              the image left to right and inverts red (255 - r); green and blue
                              stay. The albedo carries no directional light, so it just flips.
  <floor>_<id>_materials.png  material id x 40 per pixel, FULL resolution (the floor's 16 px
                              grid doesn't divide 550 x 500: the game samples cell centres
                              from these when it builds a floor). Ids as bake_floor.MAT.
and a contact sheet assets/art/style_test/sections_<floor>_x2.png (lit, as a quick look).

  python3 tools/pixelart/bake_section.py              # every Holding Cells section
  python3 tools/pixelart/bake_section.py oubliette    # one
"""
import os, sys, random
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "levels"))
import materials as M
import style_test as st
import bake_floor as BF
import sections as S

OUT = os.path.join(st.ROOT, "assets", "art", "sections")
MAT = BF.MAT
SEAM = 32


# --- Room floors -------------------------------------------------------------------------------
def _rect(r):
    x0, y0, x1, y1 = r
    return lambda X, Y: (X >= x0) & (X < x1) & (Y >= y0) & (Y < y1)

def _disc(cx, cy, rad):
    return lambda X, Y: (X - cx) ** 2 + (Y - cy) ** 2 < rad * rad

def _noisy(mask, X, Y, scale, seed, cut):
    n = M.fbm(X.shape[0], X.shape[1], scale, 2, seed)
    return lambda XX, YY: mask(XX, YY) & (n > cut)

# Each room's floor: zones painted over the neutral slabs, as (mask, generator, material, kwargs).
# The masks are in the section's local pixels.
def room_zones(sec, X, Y, seed):
    w, h = sec.size()
    base = sec.id.rstrip("~")
    z = []
    feats = sec.features
    def rects(kind):
        return [s for k, s, e in feats if k == kind and len(s) == 4]
    if base == "cell_row":
        cells = _rect((0, 30, w, 150))
        z.append((cells, "rock_cut", "stone", {"seed": seed + 1}))
        z.append((_noisy(cells, X, Y, 26, seed + 2, 0.42), "earth_straw", "straw", {"seed": seed + 3, "straw_amount": 0.9}))
    elif base == "barracks":
        z.append((_rect((40, 40, w - 40, h - 40)), "timber_walkway", "wood", {"seed": seed + 1, "rotten": 0.0, "under": "void", "board": 7}))
    elif base == "kennels":
        z.append((_rect((0, 0, w, h)), "earth_straw", "straw", {"seed": seed + 1, "straw_amount": 1.0}))
    elif base in ("oubliette", "chain_bridge"):
        # Rough-hewn rock round the shaft / along the drop: the slabs give out near the edge.
        for p in rects("pit"):
            x0, y0, x1, y1 = p
            z.append((_rect((x0 - 50, y0 - 50, x1 + 50, y1 + 50)), "rock_cut", "stone", {"seed": seed + 4}))
    elif base == "drain":
        for r in rects("water"):
            z.append((_rect(r), "puddle", "water", {"seed": seed + 5}))
        for k, s, e in feats:
            if k == "low" and e.get("grate"):
                z.append((_rect(s), "iron_grate", "iron", {"seed": seed + 6}))
    elif base == "cage_landing":
        for r in rects("cage"):
            x0, y0, x1, y1 = r
            z.append((_rect((x0 - 10, y0 - 10, x1 + 10, y1 + 10)), "iron_grate", "iron", {"seed": seed + 7}))
    elif base == "judgement_hall":
        cx, cy = w / 2, h / 2
        z.append((_disc(cx, cy, 150), "bronze_inlay", "iron", {"seed": seed + 8, "square": (cx - 150, cy - 150, cx + 150, cy + 150)}))
    elif base == "treadwheel":
        z.append((_rect((90, 110, w - 90, h - 110)), "timber_walkway", "wood", {"seed": seed + 9, "rotten": 0.05, "under": "void", "vertical": True, "board": 7}))
    return z


# --- The seam band: a border course along every edge --------------------------------------------
def border_course(h, w, seed):
    """Kerb slabs SEAM px deep along each edge (long, running along it), square slabs in the
    corners. Returns (albedo, height, mask)."""
    r = random.Random(seed)
    alb = np.zeros((h, w, 3)); hgt = np.full((h, w), 0.5); mask = np.zeros((h, w), bool)
    YY, XX = M.grid(h, w)
    macro = M.fbm(h, w, 60, 2, seed + 1)

    def slab(x0, y0, x1, y1):
        x0, y0, x1, y1 = int(x0), int(y0), int(x1), int(y1)
        if x1 <= x0 or y1 <= y0:
            return
        bx, by = XX[y0:y1, x0:x1] - x0, YY[y0:y1, x0:x1] - y0
        ex = np.minimum(bx, x1 - x0 - 1 - bx); ey = np.minimum(by, y1 - y0 - 1 - by)
        e = np.minimum(ex, ey)
        joint = e < 1.0
        bevel = np.clip(e / 4.0, 0, 1)
        tone = np.clip(0.35 + r.uniform(-0.12, 0.12) + macro[y0:y1, x0:x1] * 0.35, 0, 1)
        a = M.mix(M.col("stone3"), M.col("stone5"), tone)
        a = M.mix(a, M.col("stone6"), bevel * 0.08)
        a = np.where(joint[..., None], M.col("stone1") * 0.7 + M.col("stone0") * 0.3, a)
        alb[y0:y1, x0:x1] = a
        hgt[y0:y1, x0:x1] = np.where(joint, 0.1, 0.55 + r.uniform(-0.05, 0.03) + bevel * 0.15)
        mask[y0:y1, x0:x1] = True

    for (x0, y0) in ((0, 0), (w - SEAM, 0), (0, h - SEAM), (w - SEAM, h - SEAM)):
        slab(x0, y0, x0 + SEAM, y0 + SEAM)
    for along, fixed, horiz in ((w, 0, True), (w, h - SEAM, True), (h, 0, False), (h, w - SEAM, False)):
        p = SEAM
        while p < along - SEAM:
            L = min(r.choice([r.randint(30, 44), r.randint(40, 60)]), along - SEAM - p)
            if along - SEAM - (p + L) < 18:
                L = along - SEAM - p          # no sliver at the end
            if horiz:
                slab(p, fixed, p + L, fixed + SEAM)
            else:
                slab(fixed, p, fixed + SEAM, p + L)
            p += L
    return alb, hgt, mask


# --- Baking ---------------------------------------------------------------------------------------
def bake(sec, floor="cells", out_dir=OUT, seed=None):
    w, h = sec.size()
    seed = seed if seed is not None else (abs(hash(sec.id.rstrip("~"))) % 997) * 7 + 11
    YY, XX = np.mgrid[0:h, 0:w].astype(np.float32)
    alb = np.zeros((h, w, 3), np.float32)
    hgt = np.zeros((h, w), np.float32)
    mat = np.zeros((h, w), np.uint8)
    zones = [(lambda X, Y: X >= -1e9, "dressed_slabs", "stone", {"seed": seed, "scale": 0.42, "worn": 0.8})] + room_zones(sec, XX, YY, seed)
    for mask_fn, gen, material, kw in zones:
        mask = mask_fn(XX, YY)
        ys, xs = np.nonzero(mask)
        if len(ys) == 0:
            continue
        if "square" in kw:
            x0, y0, x1, y1 = [int(v) for v in kw["square"]]
        else:
            x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        a, hh, e = BF.generate(gen, int(y1 - y0), int(x1 - x0), kw)
        sub = mask[y0:y1, x0:x1]
        alb[y0:y1, x0:x1][sub] = (a + e)[sub]
        hgt[y0:y1, x0:x1][sub] = hh[sub]
        mat[y0:y1, x0:x1][sub] = MAT[material]
    # The border course on top, at every edge.
    ba, bh, bm = border_course(h, w, seed + 50)
    alb[bm] = ba[bm]; hgt[bm] = bh[bm]; mat[bm] = MAT["stone"]

    # Ageing: grime along the boundary walls (fainter where a doorway may open) and inner walls
    # and pit rims, damp near water.
    d_edge = np.minimum(np.minimum(XX, w - 1 - XX), np.minimum(YY, h - 1 - YY))
    sock = np.zeros((h, w), bool)
    for d in sec.doors:
        n = sec.cells[0] if d in "NS" else sec.cells[1]
        for i in range(n):
            x0, y0, x1, y1 = S._socket_rect(sec, d, i)
            sock |= (XX >= x0 - 20) & (XX < x1 + 20) & (YY >= y0 - 20) & (YY < y1 + 20)
    edge_g = np.exp(-d_edge / 22.0) * np.where(sock, 0.35, 0.85)
    d_wall = np.full((h, w), 1e4, np.float32); d_pit = np.full((h, w), 1e4, np.float32); d_water = np.full((h, w), 1e4, np.float32)
    wall_mask = np.zeros((h, w), bool)
    for k, s, e in sec.features:
        if len(s) != 4:
            continue
        x0, y0, x1, y1 = s
        if k == "wall":
            wall_mask |= (XX >= x0) & (XX < x1) & (YY >= y0) & (YY < y1)
            d_wall = np.minimum(d_wall, BF.F._box_dist(XX, YY, x0, y0, x1, y1))
        elif k == "pit":
            d_pit = np.minimum(d_pit, BF.F._box_dist(XX, YY, x0, y0, x1, y1))
        elif k == "water":
            d_water = np.minimum(d_water, BF.F._box_dist(XX, YY, x0, y0, x1, y1))
    grime = np.clip(edge_g + np.exp(-d_wall / 24.0) * 0.8 + np.exp(-d_pit / 16.0) * 0.5 + (M.fbm(h, w, 90, 3, seed + 9) - 0.5) * 0.4, 0, 1)
    moist = np.clip(np.exp(-d_water / 90.0) * (1.1 + (M.fbm(h, w, 150, 3, seed + 10) - 0.5) * 0.8), 0, 1)
    soft = (mat == MAT["straw"]) | (mat == MAT["wood"])
    alb = alb * (1 - grime * np.where(soft, 0.2, 0.35))[..., None]
    alb = alb * (1 - moist * 0.25)[..., None] + M.col("water1") * (moist * 0.25)[..., None]
    alb[wall_mask] = M.col("stone1"); hgt[wall_mask] = 0.5

    # Palette snap, as bake_floor (iron keeps the metal colours).
    names = list(st.PALETTE)
    pal_all = M.PAL.astype(np.float32)
    pal_floor = pal_all[np.array([not (n.startswith("metal") or n.startswith("skin")) for n in names])]
    bayer = np.tile(st.BAYER.astype(np.float32), (h // 4 + 1, w // 4 + 1))[:h, :w]
    out = np.zeros_like(alb)
    for y0 in range(0, h, 100):
        a = alb[y0:y0 + 100] + (bayer[y0:y0 + 100, :, None] - 0.5) * 0.05
        qf = pal_floor[np.argmin(((a[..., None, :] - pal_floor[None, None]) ** 2).sum(-1), -1)]
        qa = pal_all[np.argmin(((a[..., None, :] - pal_all[None, None]) ** 2).sum(-1), -1)]
        out[y0:y0 + 100] = np.where((mat[y0:y0 + 100] == MAT["iron"])[..., None], qa, qf)
    hp = np.pad(hgt, 1, mode="edge")
    dx = (hp[1:-1, 2:] - hp[1:-1, :-2]) * 2.4
    dy = (hp[2:, 1:-1] - hp[:-2, 1:-1]) * 2.4
    nrm = np.stack([-dx, dy, np.ones_like(dx)], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)

    os.makedirs(out_dir, exist_ok=True)
    name = "%s_%s" % (floor, sec.id.rstrip("~"))
    Image.fromarray((out * 255).astype(np.uint8), "RGB").save(os.path.join(out_dir, name + "_albedo.png"), optimize=True)
    Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(os.path.join(out_dir, name + "_normal.png"), optimize=True)
    Image.fromarray((mat * 40).astype(np.uint8), "L").save(os.path.join(out_dir, name + "_materials.png"), optimize=True)
    return out, hgt


def lit(sec, alb, hgt, scale=1.0, mirrored=False):
    """A quick lit look (the game's gloom, torches and braziers) for previews and mock-ups."""
    lights = []
    for k, s, e in sec.features:
        if k in ("torch", "brazier") and len(s) == 2:
            lights.append((s[0], s[1], 230 if k == "torch" else 300, np.array([1.0, 0.72, 0.45]), 0.9))
    return M.light(alb, hgt, np.zeros(alb.shape), lights, ambient=(0.62, 0.6, 0.7))


def main(argv):
    only = set(a for a in argv if not a.startswith("-"))
    secs = [s for s in S.HOLDING if not only or s.id in only]
    tiles = []
    for s in secs:
        print("baking", s.id, "...")
        alb, hgt = bake(s)
        tiles.append((s, lit(s, alb, hgt)))
    # Contact sheet, half size.
    if not only:
        cols = 4
        cw, chh = S.CELL_W // 2, S.CELL_H // 2
        small = [(s, Image.fromarray((img * 255).astype(np.uint8)).resize((s.size()[0] // 2, s.size()[1] // 2), Image.NEAREST)) for s, img in tiles]
        ones = [t for t in small if t[0].cells == (1, 1)]
        rows = (len(ones) + cols - 1) // cols
        sheet = Image.new("RGB", (cols * (cw + 6), rows * (chh + 6) + 506), (20, 18, 24))
        for i, (s, im) in enumerate(ones):
            sheet.paste(im, ((i % cols) * (cw + 6), (i // cols) * (chh + 6)))
        for s, im in small:
            if s.cells != (1, 1):
                sheet.paste(im, (0, rows * (chh + 6)))
        sheet.save(os.path.join(st.OUT, "sections_cells_x2.png"))
        print("contact sheet", os.path.join(st.OUT, "sections_cells_x2.png"))


if __name__ == "__main__":
    main(sys.argv[1:])

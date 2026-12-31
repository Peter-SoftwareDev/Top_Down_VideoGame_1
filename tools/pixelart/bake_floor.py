"""Bake the floor art for the run's four floors, from their layouts in tools/levels/floors.py.

For each floor, paints each zone with its material generator (in order, later zones on top),
adds grime along walls and around pits and damp near water, snaps to the palette and writes
into assets/art/rooms/:
  <id>_albedo.png     floor colours (unlit: Godot lights it)
  <id>_normal.png     normal map, so torchlight shades the stones
  <id>_materials.png  1 pixel per 16x16 world cell, R channel = material id x 40
                      (0 stone, 1 straw, 2 iron, 3 brick, 4 water, 5 wood, 6 sand): footsteps, fire, lightning
  <id>_preview.png    a quick preview at half size

  python3 tools/pixelart/bake_floor.py            # every floor
  python3 tools/pixelart/bake_floor.py cistern    # just one
"""
import os, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "levels"))
import materials as M
import style_test as st
import floors as F

OUT = os.path.join(st.ROOT, "assets", "art", "rooms")
W, H = F.W, F.H
CELL = 16
MAT = {"stone": 0, "straw": 1, "iron": 2, "brick": 3, "water": 4, "wood": 5, "sand": 6}


# --- Extra generators and variants used by the floors ---------------------------------------
def deep_water(h, w, seed=1):
    """Under the reservoir's water shader: dark water, in case any shows at the edges."""
    YY, XX = M.grid(h, w)
    ripple = 0.3 + 0.15 * np.sin(XX * 0.05 + YY * 0.11) * np.sin(YY * 0.07)
    return M.mix(M.col("water0"), M.col("water1"), ripple), np.zeros((h, w)) + 0.05, np.zeros((h, w, 3))

def puddle(h, w, seed=1):
    """Standing water a finger deep over brick: you can wade through it."""
    YY, XX = M.grid(h, w)
    a, hh, e = M.basketweave_brick(h, w, seed, damp=1.0)
    sheet = M.mix(M.col("water1"), M.col("water2"), 0.35 + 0.25 * np.sin(XX * 0.11 + YY * 0.05))
    return a * 0.35 + sheet * 0.65, hh * 0.3 + 0.15, e

def timber_floor(h, w, seed=1, rotten=0.0, under="void", board=11):
    """Boards laid end to end in long rows: grain streaks along each board, a tone per board,
    dark gaps between them (water or the dark beneath showing through), some boards rotten."""
    YY, XX = M.grid(h, w)
    r = np.random.default_rng(seed)
    pw = board                       # board width (11: a walkway's planks; 7: a room's floorboards)
    row = np.floor(YY / pw).astype(int)
    nrows = int(h / pw) + 2
    offs = r.integers(0, 120, nrows)
    seg_len = r.integers(int(70 * pw / 11), int(170 * pw / 11), nrows)
    along = XX + offs[row]
    seg = np.floor(along / seg_len[row])
    e_y = np.minimum(YY - row * pw, (row + 1) * pw - 1 - YY)
    e_x = np.minimum(along - seg * seg_len[row], (seg + 1) * seg_len[row] - 1 - along)
    pid = M.hash2(row, seg, seed)
    # Grain: noise stretched 10x along the boards.
    small = M.fbm(h // 2 + 2, w // 20 + 2, 3, 2, seed + 1)
    grain = np.repeat(np.repeat(small, 2, 0), 20, 1)[:h, :w]
    tone = np.clip(0.25 + pid * 0.5 + (grain - 0.5) * 0.6, 0, 1)
    wood = M.mix(M.col("wood0") * 0.75 + M.col("stone1") * 0.25, M.col("wood1") * 0.7 + M.col("stone3") * 0.3, tone)
    rot = pid < rotten
    wood = np.where(rot[..., None], M.col("wood0") * 0.6 + M.col("rift0") * 0.2 + M.col("stone1") * 0.2, wood)
    gap = (e_y < 1) | (e_x < 1)
    hole = rot & (M.fbm(h, w, 7, 2, seed + 3) > 0.62)
    below = M.col("water1") if under == "water" else M.col("void")
    alb = np.where((gap | hole)[..., None], below, wood)
    height = np.where(gap | hole, 0.0, 0.5 + np.clip(np.minimum(e_x, e_y) / 3, 0, 1) * 0.12 + (grain - 0.5) * 0.1)
    nail = (e_x >= 2) & (e_x < 3) & ((e_y == 2) | (e_y == pw - 4))
    alb = np.where((nail & ~rot)[..., None], M.col("stone1"), alb)
    return alb, height, np.zeros((h, w, 3))

def generate(name, h, w, kw):
    kw = dict(kw)
    seed = kw.pop("seed", 1)
    if name == "deep_water":
        return deep_water(h, w, seed)
    if name == "puddle":
        return puddle(h, w, seed)
    if name == "timber_walkway":
        if kw.pop("vertical", False):
            a, hh, e = timber_floor(w, h, seed, **kw)       # boards run the other way
            return a.transpose(1, 0, 2), hh.T, e.transpose(1, 0, 2)
        return timber_floor(h, w, seed, **kw)
    if name == "running_bond_brick" and kw.pop("sunken", False):
        a, hh, e = M.running_bond_brick(h, w, seed, **kw)   # a dry channel: darker, lower, damp
        YY, XX = M.grid(h, w)
        edge = np.minimum(np.minimum(XX, w - 1 - XX), np.minimum(YY, h - 1 - YY))
        lip = edge < 3
        a = a * 0.62 + M.col("water1") * 0.12
        a = np.where(lip[..., None], M.col("stone4"), a)
        return a, np.where(lip, 0.7, hh * 0.5), e
    kw.pop("square", None)
    return getattr(M, name)(h, w, seed, **kw)


def bake(L):
    print("baking", L.id, "...")
    YY, XX = np.mgrid[0:H, 0:W].astype(np.float32)
    alb = np.zeros((H, W, 3), np.float32)
    hgt = np.zeros((H, W), np.float32)
    mat = np.zeros((H, W), np.uint8)

    for mask_fn, gen, material, kw in L.zones:
        mask = mask_fn(XX, YY)
        ys, xs = np.nonzero(mask)
        if len(ys) == 0:
            continue
        if "square" in kw:
            x0, y0, x1, y1 = kw["square"]   # a generator that draws one object centred in its tile
        else:
            x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        a, h, e = generate(gen, int(y1 - y0), int(x1 - x0), kw)
        sub = mask[y0:y1, x0:x1]
        alb[y0:y1, x0:x1][sub] = (a + e)[sub]
        hgt[y0:y1, x0:x1][sub] = h[sub]
        mat[y0:y1, x0:x1][sub] = MAT[material]

    # Layout-driven ageing: grime along walls and pit rims, damp near water.
    wall_mask = np.zeros((H, W), bool)
    d_wall = np.full((H, W), 1e4, np.float32)
    for (x0, y0, x1, y1), low, style, door in L.walls:
        wall_mask |= (XX >= x0) & (XX < x1) & (YY >= y0) & (YY < y1)
        if not low:
            d_wall = np.minimum(d_wall, F._box_dist(XX, YY, x0, y0, x1, y1))
    d_pit = np.full((H, W), 1e4, np.float32)
    d_water = np.full((H, W), 1e4, np.float32)
    for (x0, y0, x1, y1), kind, style, crumbles, kerb in L.hazards:
        d = F._box_dist(XX, YY, x0, y0, x1, y1)
        if kind == "water":
            d_water = np.minimum(d_water, d)
        else:
            d_pit = np.minimum(d_pit, d)
    grime = np.clip(np.exp(-d_wall / 24.0) * 0.8 + np.exp(-d_pit / 16.0) * 0.5 + (M.fbm(H, W, 90, 3, 9) - 0.5) * 0.4, 0, 1)
    moist = np.clip(np.exp(-d_water / 90.0) * (1.1 + (M.fbm(H, W, 150, 3, 10) - 0.5) * 0.8), 0, 1)
    soft = (mat == MAT["sand"]) | (mat == MAT["wood"])
    alb = alb * (1 - grime * np.where(soft, 0.2, 0.35))[..., None]
    alb = alb * (1 - moist * 0.25)[..., None] + M.col("water1") * (moist * 0.25)[..., None]
    alb[wall_mask] = M.col("stone1")
    hgt[wall_mask] = 0.5

    # Palette snap (in chunks to keep memory low): floors use stone/earth/straw/water/wood colours,
    # metal colours only where the floor is iron.
    names = list(st.PALETTE)
    pal_all = M.PAL.astype(np.float32)
    floor_ok = np.array([not (n.startswith("metal") or n.startswith("skin")) for n in names])
    pal_floor = pal_all[floor_ok]
    bayer = np.tile(st.BAYER.astype(np.float32), (H // 4 + 1, W // 4 + 1))[:H, :W]
    out = np.zeros_like(alb)
    for y0 in range(0, H, 100):
        a = alb[y0:y0 + 100] + (bayer[y0:y0 + 100, :, None] - 0.5) * 0.05
        q_floor = pal_floor[np.argmin(((a[..., None, :] - pal_floor[None, None]) ** 2).sum(-1), -1)]
        q_all = pal_all[np.argmin(((a[..., None, :] - pal_all[None, None]) ** 2).sum(-1), -1)]
        out[y0:y0 + 100] = np.where((mat[y0:y0 + 100] == MAT["iron"])[..., None], q_all, q_floor)
    hp = np.pad(hgt, 1, mode="edge")
    dx = (hp[1:-1, 2:] - hp[1:-1, :-2]) * 2.4
    dy = (hp[2:, 1:-1] - hp[:-2, 1:-1]) * 2.4
    nrm = np.stack([-dx, dy, np.ones_like(dx)], -1)   # OpenGL-style: green = up on screen
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)

    os.makedirs(OUT, exist_ok=True)
    Image.fromarray((out * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, L.id + "_albedo.png"), optimize=True)
    Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, L.id + "_normal.png"), optimize=True)
    cells = mat[CELL // 2::CELL, CELL // 2::CELL]
    Image.fromarray((cells * 40).astype(np.uint8), "L").save(os.path.join(OUT, L.id + "_materials.png"))
    prev = Image.fromarray((np.clip(out * 1.4, 0, 1) * 255).astype(np.uint8), "RGB").resize((W // 2, H // 2), Image.NEAREST)
    prev.save(os.path.join(OUT, L.id + "_preview.png"))
    print("  ->", L.id, "materials", sorted({k for k, v in MAT.items() if (cells == v).any()}))


if __name__ == "__main__":
    only = set(sys.argv[1:])
    for make in F.FLOORS:
        L = make()
        if not only or L.id in only:
            bake(L)

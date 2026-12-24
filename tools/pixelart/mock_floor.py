"""Mock-ups of generated floors in the real art (docs/PROCEDURAL_MAPS.md): a look at how a
procedural floor will feel, before any of it is in the game.

For a seed it runs the generator (tools/levels/sections.py), bakes each placed section's floor
(bake_section.py; mirrored sections flip their albedo and height), joins them, and lays on:
the walls between cells with the doorways cut through (worn thresholds and dressed quoins at
each open doorway, bricked-up caps on unused sockets), each room's walls, half walls, pits,
water and catwalks, its dressing (decor.py sprites, never flipped: they're lit from the upper
left), racks, the cage, torches and braziers, and a few figures for scale. Lit with the game's
gloom and warm torch pools.

  python3 tools/pixelart/mock_floor.py 1 2 3     # build/map_previews/mock_cells_<seed>.png (+ _half)
"""
import os, sys, json, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "levels"))
import style_test as st
import materials as M
import bake_section as BS
import sections as S

ROOT = st.ROOT
DECOR = os.path.join(ROOT, "assets", "art", "decor")
OUT = os.path.join(ROOT, "build", "map_previews")
SCRATCH = os.path.join(ROOT, "build", "section_cache")
GLOOM = np.array([0.70, 0.68, 0.76])
WALL_T = 40
META = json.load(open(os.path.join(DECOR, "decor.json")))
_sprites = {}


def sprite(kind):
    if kind not in _sprites:
        _sprites[kind] = np.array(Image.open(os.path.join(DECOR, kind + ".png")).convert("RGBA")).astype(np.float32) / 255.0
    return _sprites[kind]


def stamp(canvas, img, x, y):
    """Alpha-blend img onto canvas (RGB float) with its top-left at (x, y)."""
    h, w = img.shape[:2]
    x, y = int(round(x)), int(round(y))
    H, W = canvas.shape[:2]
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, W), min(y + h, H)
    if x1 <= x0 or y1 <= y0:
        return
    sub = img[y0 - y:y1 - y, x0 - x:x1 - x]
    a = sub[..., 3:4]
    canvas[y0:y1, x0:x1] = canvas[y0:y1, x0:x1] * (1 - a) + sub[..., :3] * a


def place_decor(canvas, kind, x, y):
    img = sprite(kind)
    h, w = img.shape[:2]
    anchor = META.get(kind, {}).get("anchor", "stand")
    if anchor == "floor":
        stamp(canvas, img, x - w / 2, y - h / 2)
    else:                                     # stand and wall pieces: their bottom edge at the point
        stamp(canvas, img, x - w / 2, y - h)


def wall_block(canvas, x0, y0, x1, y1, rng, face=True):
    """Masonry like Wall.gd: capstones in courses on top, a shadowed front face of brick on a
    wall running east-west."""
    x0, y0, x1, y1 = [int(round(v)) for v in (x0, y0, x1, y1)]
    x0, y0 = max(x0, 0), max(y0, 0)
    x1, y1 = min(x1, canvas.shape[1]), min(y1, canvas.shape[0])
    if x1 <= x0 or y1 <= y0:
        return
    horiz = (x1 - x0) >= (y1 - y0)
    face_h = 12 if (face and horiz and y1 - y0 >= 30) else 0
    canvas[y0:y1, x0:x1] = (0.13, 0.12, 0.15)
    top_y1 = y1 - face_h
    along0, along1 = (x0, x1) if horiz else (y0, y1)
    across0, across1 = (y0, top_y1) if horiz else (x0, x1)
    courses = max(1, int(round((across1 - across0) / 14)))
    cw = (across1 - across0) / courses
    for c in range(courses):
        t = along0 - rng.uniform(0, 10)
        while t < along1:
            bl = rng.uniform(14, 34)
            a0, a1 = max(t, along0), min(t + bl, along1)
            b0, b1 = across0 + c * cw, across0 + (c + 1) * cw
            if a1 - a0 > 2:
                shade = rng.uniform(0, 1)
                col = np.array([0.22, 0.21, 0.25]) * (1 - shade) + np.array([0.33, 0.31, 0.35]) * shade
                if horiz:
                    canvas[int(b0) + 1:int(b1) - 1, int(a0) + 1:int(a1) - 1] = col
                    canvas[int(b0) + 1, int(a0) + 1:int(a1) - 1] = (0.42, 0.40, 0.44)
                else:
                    canvas[int(a0) + 1:int(a1) - 1, int(b0) + 1:int(b1) - 1] = col
                    canvas[int(a0) + 1, int(b0) + 1:int(b1) - 1] = (0.42, 0.40, 0.44)
            t += bl
    if face_h:
        for yy in range(top_y1, y1):
            k = (yy - top_y1) / face_h
            row = np.array([0.17, 0.15, 0.19]) * (1 - k * 0.5)
            canvas[yy, x0:x1] = row
            if (yy - top_y1) % 4 == 3:
                canvas[yy, x0:x1] = (0.09, 0.08, 0.1)
        for xx in range(x0, x1, 9):
            canvas[top_y1:y1, xx] = (0.09, 0.08, 0.1)


def low_block(canvas, r, extra, rng):
    x0, y0, x1, y1 = [int(v) for v in r]
    if extra.get("bars"):
        canvas[y0:y1, x0:x1] = (0.1, 0.1, 0.12)
        for x in range(x0, x1, 6):
            canvas[y0 - 10:y1, x:x + 2] = (0.42, 0.42, 0.46)
        canvas[y0 - 10:y0 - 8, x0:x1] = (0.36, 0.36, 0.4)
        return
    if extra.get("table") or extra.get("bench") or extra.get("dais") or extra.get("rail"):
        wood = (0.36, 0.26, 0.17) if not extra.get("dais") else (0.3, 0.27, 0.33)
        canvas[y0:y1, x0:x1] = wood
        canvas[y0:y0 + 2, x0:x1] = np.array(wood) * 1.35
        canvas[y1 - 4:y1, x0:x1] = np.array(wood) * 0.55
        return
    # rubble / crates: a heap of stones
    canvas[y0:y1, x0:x1] = (0.2, 0.18, 0.22)
    for _ in range(int((x1 - x0) * (y1 - y0) / 60)):
        x, y = rng.uniform(x0, x1 - 6), rng.uniform(y0, y1 - 5)
        canvas[int(y):int(y) + 5, int(x):int(x) + 6] = (0.3, 0.28, 0.32) if rng.random() < 0.6 else (0.38, 0.35, 0.4)


def render(seed, out_dir=OUT):
    rng = np.random.default_rng(seed)
    import random as _r
    wr = _r.Random(seed)
    grid, doors, start, boss = S.generate(seed)
    Wd, Hd = S.GRID_W * S.CELL_W, S.GRID_H * S.CELL_H
    alb = np.zeros((Hd, Wd, 3), np.float32)
    hgt = np.zeros((Hd, Wd), np.float32)
    placed = {}
    for c, (sec, o) in grid.items():
        if o in placed:
            continue
        placed[o] = sec
        base = sec.id.rstrip("~")
        orig = [s for s in S.HOLDING if s.id == base][0]
        a, h = BS.bake(orig, out_dir=SCRATCH)
        if sec.id.endswith("~"):
            a, h = a[:, ::-1], h[:, ::-1]
        w_, h_ = sec.size()
        ox, oy = o[0] * S.CELL_W, o[1] * S.CELL_H
        alb[oy:oy + h_, ox:ox + w_] = a
        hgt[oy:oy + h_, ox:ox + w_] = h
    canvas = alb.copy()
    lights = []
    late = []      # things drawn after the walls (standing pieces sort in front)
    for o, sec in placed.items():
        ox, oy = o[0] * S.CELL_W, o[1] * S.CELL_H
        for kind, shape, extra in sec.features:
            if len(shape) == 4:
                r = (shape[0] + ox, shape[1] + oy, shape[2] + ox, shape[3] + oy)
                x0, y0, x1, y1 = [int(v) for v in r]
                if kind == "pit":
                    canvas[y0:y1, x0:x1] = (0.03, 0.02, 0.04)
                    canvas[y0:y0 + 3, x0:x1] = (0.16, 0.14, 0.18)
                    canvas[y0 + 3:y0 + 10, x0:x1] = (0.07, 0.06, 0.08)
                elif kind == "water":
                    yy = np.arange(y0, y1)[:, None]; xx = np.arange(x0, x1)[None, :]
                    rip = 0.5 + 0.5 * np.sin(xx * 0.09 + yy * 0.21) * np.sin(yy * 0.05)
                    canvas[y0:y1, x0:x1] = np.array([0.08, 0.17, 0.25])[None, None] + rip[..., None] * np.array([0.03, 0.06, 0.08])
                elif kind == "plank":
                    canvas[y0:y1, x0:x1] = (0.33, 0.24, 0.15)
                    for x in range(x0, x1, 11):
                        canvas[y0:y1, x] = (0.18, 0.12, 0.08)
                elif kind == "wall":
                    late.append(("wall", r, extra))
                elif kind == "low":
                    late.append(("low", r, extra))
                elif kind == "cage":
                    late.append(("cage", r, extra))
            else:
                x, y = shape[0] + ox, shape[1] + oy
                if kind == "decor":
                    late.append(("decor", (x, y), extra))
                elif kind in ("torch", "brazier"):
                    lights.append((x, y, 240 if kind == "torch" else 320, np.array([1.0, 0.7, 0.42]), 0.85 if kind == "torch" else 1.0))
                    late.append((kind, (x, y), extra))
                elif kind == "rack":
                    late.append(("rack", (x, y), extra))
                elif kind == "kennel":
                    late.append(("kennel", (x, y), extra))
    # The walls between cells, the doorways cut through them, and the outer wall.
    def owner(c):
        return grid[c][1] if c in grid else None
    segs = []
    for x in range(S.GRID_W):
        for y in range(S.GRID_H):
            for e in "ES":
                n = (x + S.STEP[e][0], y + S.STEP[e][1])
                if n not in grid or owner((x, y)) == owner(n):
                    continue
                open_ = ((x, y), e) in doors
                if e == "E":
                    X = (x + 1) * S.CELL_W; y0, y1 = y * S.CELL_H, (y + 1) * S.CELL_H; cy = (y0 + y1) / 2
                    if open_:
                        segs.append((X - 20, y0, X + 20, cy - 60)); segs.append((X - 20, cy + 60, X + 20, y1))
                        late.append(("threshold_v", (X, cy), {}))
                    else:
                        segs.append((X - 20, y0, X + 20, y1))
                        if "E" in grid[(x, y)][0].doors or "W" in grid[n][0].doors:
                            late.append(("cap_v", (X, cy), {}))
                else:
                    Y = (y + 1) * S.CELL_H; x0, x1 = x * S.CELL_W, (x + 1) * S.CELL_W; cx = (x0 + x1) / 2
                    if open_:
                        segs.append((x0, Y - 20, cx - 60, Y + 20)); segs.append((cx + 60, Y - 20, x1, Y + 20))
                        late.append(("threshold_h", (cx, Y), {}))
                    else:
                        segs.append((x0, Y - 20, x1, Y + 20))
                        if "S" in grid[(x, y)][0].doors or "N" in grid[n][0].doors:
                            late.append(("cap_h", (cx, Y), {}))
    segs += [(0, 0, Wd, 20), (0, Hd - 20, Wd, Hd), (0, 0, 20, Hd), (Wd - 20, 0, Wd, Hd)]

    # Floor pieces first (thresholds, rugs, stains), then walls, then standing things by depth.
    for k, p, e in late:
        if k == "threshold_h":
            place_decor(canvas, "threshold_cells_ns", *p)
        elif k == "threshold_v":
            place_decor(canvas, "threshold_cells_ew", *p)
        elif k == "decor" and META.get(e["kind"], {}).get("anchor") == "floor":
            place_decor(canvas, e["kind"], *p)
    for r in segs:
        wall_block(canvas, *r, wr)
    for k, r, e in late:
        if k == "wall":
            wall_block(canvas, *r, wr)
        elif k == "low":
            low_block(canvas, r, e, wr)
    for k, p, e in late:
        if k == "cap_h":
            place_decor(canvas, "cap_cells_ns", p[0], p[1] + 20 + 12)
        elif k == "cap_v":
            place_decor(canvas, "cap_cells_ew", *p)
        elif k == "threshold_h":
            for sx in (-1, 1):
                place_decor(canvas, "quoin_cells", p[0] + sx * 80, p[1] + 20 + 12)
        elif k == "threshold_v":
            for sy in (-1, 1):
                place_decor(canvas, "quoin_cells_top", p[0], p[1] + sy * 80)
    standing = [(p[1], k, p, e) for k, p, e in late if k in ("decor", "torch", "brazier", "rack", "kennel")
                and not (k == "decor" and META.get(e["kind"], {}).get("anchor") == "floor")]
    for _, k, p, e in sorted(standing, key=lambda t: t[0]):
        x, y = p
        if k == "decor":
            place_decor(canvas, e["kind"], x, y)
        elif k == "rack":
            place_decor(canvas, "weapon_rack" if e.get("item") == "weapon" else "armour_stand" if e.get("item") == "armour" else "chest", x, y + 10)
        elif k == "kennel":
            place_decor(canvas, "crate_stack", x, y + 40)
        elif k == "brazier":
            canvas[int(y) - 6:int(y) + 2, int(x) - 7:int(x) + 7] = (0.2, 0.18, 0.2)
            canvas[int(y) - 10:int(y) - 6, int(x) - 5:int(x) + 5] = (1.0, 0.62, 0.25)
            canvas[int(y) - 12:int(y) - 10, int(x) - 2:int(x) + 2] = (1.0, 0.9, 0.55)
        else:
            canvas[int(y) - 2:int(y) + 6, int(x) - 1:int(x) + 2] = (0.3, 0.22, 0.14)
            canvas[int(y) - 6:int(y) - 2, int(x) - 2:int(x) + 3] = (1.0, 0.72, 0.3)
    for k, r, e in late:
        if k == "cage":
            x0, y0, x1, y1 = [int(v) for v in r]
            for x in range(x0, x1, 8):
                canvas[y0 - 30:y1, x:x + 2] = (0.45, 0.45, 0.5)
            canvas[y0 - 32:y0 - 28, x0:x1] = (0.5, 0.5, 0.55)
            canvas[y1 - 3:y1, x0:x1] = (0.3, 0.3, 0.35)

    # Light: the game's gloom and warm torch pools (cheaply, on a quarter-size grid).
    q = 4
    gy, gx = np.mgrid[0:Hd // q, 0:Wd // q].astype(np.float32) * q
    Lmap = np.ones((Hd // q, Wd // q, 3), np.float32) * GLOOM
    for lx, ly, rad, c, inten in lights:
        d = np.hypot(gx - lx, gy - ly)
        Lmap += (np.clip(1 - d / rad, 0, 1) ** 1.6)[..., None] * c * inten * 0.9
    Lmap = np.repeat(np.repeat(Lmap, q, 0), q, 1)[:Hd, :Wd]
    out = np.clip(canvas * Lmap, 0, 1)
    os.makedirs(out_dir, exist_ok=True)
    img = Image.fromarray((out * 255).astype(np.uint8), "RGB")
    path = os.path.join(out_dir, "mock_cells_%d.png" % seed)
    img.save(path, optimize=True)
    img.resize((Wd // 2, Hd // 2), Image.LANCZOS).save(path.replace(".png", "_half.png"))
    return path


if __name__ == "__main__":
    for a in sys.argv[1:] or ["1", "2", "3"]:
        print(render(int(a)))

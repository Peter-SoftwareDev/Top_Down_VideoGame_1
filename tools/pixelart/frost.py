"""Frostglass ice: tileable textures for frozen floor and frozen water, and the cracks of a thaw.

Each texture is 64x64 and wraps on both axes (every feature is drawn modulo the tile), so the
game can lay it over a patch of any shape with world-space UVs (scripts/FrostArt.gd). Colours
come from the "rime" ramp: pale blue-white, never the teal of the Rift.

  ice_floor   frozen floor: a pale sheet with a faint mottling, a net of fine cracks (each with a
              bright lip on its lit side) and a few glints
  ice_water   frozen water: darker and deeper, with trapped bubbles and long straight cracks
  ice_thaw    cracks only, on transparent: spreading, branching fractures the game fades in
              over the ice for the warning before it breaks

  python3 tools/pixelart/frost.py
Outputs: assets/art/fx/ice_floor.png, ice_water.png, ice_thaw.png, and a preview
assets/art/style_test/frost_x4.png.
"""
import os, sys, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import style_test as st
from sprite_engine import RGB

OUT = os.path.join(st.ROOT, "assets", "art", "fx")
N = 64
RIME = np.array(RGB["rime"], np.float32)


def _periodic_noise(rng, octaves=((2, 1.0), (4, 0.5), (8, 0.25))):
    """Smooth noise that wraps: a sum of sines with whole-number frequencies over the tile."""
    y, x = np.mgrid[0:N, 0:N] / N * math.tau
    v = np.zeros((N, N), np.float32)
    for f, a in octaves:
        for _ in range(3):
            fx, fy = rng.integers(-f, f + 1, 2)
            if fx == 0 and fy == 0:
                fx = f
            v += a * np.sin(fx * x + fy * y + rng.uniform(0, math.tau))
    v -= v.min()
    return v / max(v.max(), 1e-6)


def _crack(rng, start, steps, step_len, turn, branch=0.0, depth=0):
    """A wandering crack as a list of wrapped pixel coordinates (with occasional branches)."""
    pts = []
    x, y = start
    a = rng.uniform(0, math.tau)
    for i in range(steps):
        a += rng.normal(0, turn)
        for k in range(step_len):
            x += math.cos(a)
            y += math.sin(a)
            pts.append((int(round(x)) % N, int(round(y)) % N, math.cos(a), math.sin(a)))
        if depth < 2 and rng.random() < branch:
            pts += _crack(rng, (x, y), max(2, steps // 2), step_len, turn, branch * 0.6, depth + 1)
    return pts


def _tone(v, lo, hi):
    """Map 0..1 to the rime ramp between indices lo and hi (no dithering, banded)."""
    idx = np.clip(np.round(lo + v * (hi - lo)), 0, len(RIME) - 1).astype(int)
    return RIME[idx]


def ice_floor(seed=7):
    rng = np.random.default_rng(seed)
    v = _periodic_noise(rng)
    img = np.zeros((N, N, 4), np.float32)
    img[..., :3] = _tone(v, 4.4, 5.3)
    img[..., 3] = 255
    for _ in range(5):
        for (x, y, cx, cy) in _crack(rng, rng.uniform(0, N, 2), 6, 3, 0.5, branch=0.35):
            img[y, x, :3] = RIME[3]
            lx, ly = (x - int(round(cy))) % N, (y + int(round(cx))) % N      # the lit lip beside it
            img[ly, lx, :3] = np.maximum(img[ly, lx, :3], RIME[6])
    for _ in range(7):
        x, y = rng.integers(0, N, 2)
        img[y, x, :3] = RIME[6]
        img[y, (x + 1) % N, :3] = RIME[5]
    return img.astype(np.uint8)


def ice_water(seed=11):
    rng = np.random.default_rng(seed)
    v = _periodic_noise(rng, ((1, 1.0), (3, 0.6), (6, 0.2)))
    img = np.zeros((N, N, 4), np.float32)
    img[..., :3] = _tone(v, 2.4, 4.2)
    img[..., 3] = 255
    for _ in range(14):                                                  # bubbles caught in the ice
        x, y = rng.integers(0, N, 2)
        r = rng.choice([0, 1, 1, 2])
        for dy in range(-r, r + 1):
            for dx in range(-r, r + 1):
                if dx * dx + dy * dy <= r * r:
                    img[(y + dy) % N, (x + dx) % N, :3] = RIME[4]
        img[(y - r) % N, (x - r) % N, :3] = RIME[6]
        img[y % N, x % N, :3] = RIME[5]                       # each with a bright top-left glint
    for _ in range(3):                                                   # long straight cracks
        for (x, y, cx, cy) in _crack(rng, rng.uniform(0, N, 2), 5, 6, 0.15, branch=0.2):
            img[y, x, :3] = RIME[5]
            img[(y + 1) % N, x, :3] = RIME[1]
    return img.astype(np.uint8)


def ice_thaw(seed=23):
    """Heavy, branching fractures on transparent, for the thaw warning."""
    rng = np.random.default_rng(seed)
    img = np.zeros((N, N, 4), np.uint8)
    for _ in range(4):
        for (x, y, cx, cy) in _crack(rng, rng.uniform(0, N, 2), 8, 5, 0.35, branch=0.3):
            img[y, x] = (*RIME[1].astype(np.uint8), 220)
            ox, oy = (x + int(round(-cy))) % N, (y + int(round(cx))) % N
            if img[oy, ox, 3] == 0:
                img[oy, ox] = (*RIME[2].astype(np.uint8), 150)            # a darker, wet edge
    return img


def build():
    os.makedirs(OUT, exist_ok=True)
    tiles = {"ice_floor": ice_floor(), "ice_water": ice_water(), "ice_thaw": ice_thaw()}
    for name, img in tiles.items():
        Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".png"))
    # Preview: each tiled 2x2 at 4x, the thaw cracks over the floor ice.
    s = 4
    prev = Image.new("RGBA", (3 * (2 * N * s + 16), 2 * N * s), (40, 34, 48, 255))
    over = Image.fromarray(tiles["ice_floor"])
    over.alpha_composite(Image.fromarray(tiles["ice_thaw"]))
    for i, im in enumerate([Image.fromarray(tiles["ice_floor"]), Image.fromarray(tiles["ice_water"]), over]):
        big = im.resize((N * s, N * s), Image.NEAREST)
        for ty in range(2):
            for tx in range(2):
                prev.alpha_composite(big, (i * (2 * N * s + 16) + tx * N * s, ty * N * s))
    prev.save(os.path.join(st.OUT, "frost_x4.png"))
    print("Wrote", ", ".join(tiles), "to", OUT)


if __name__ == "__main__":
    build()

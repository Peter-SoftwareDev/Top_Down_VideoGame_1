"""Things you can pick up and throw (grab and throw, see scripts/Player.gd and Thrown.gd).

Drawn with the same renderer as the characters and the decor (rounded, lit forms, muted ramps,
a selective outline). Each thing is one strip of frames, plus a normal map so torchlight
shades it. Thrown.draw_thing() is the only code that draws them: on the floor, held over your
head, and in flight.

  crate  8 frames, 45 degrees apart: a plank box seen from above and in front, tumbling end
         over end in flight (the frame follows the spin angle)
  blade  16 frames, 22.5 degrees apart: a dead guard's sword, lying at any angle on the floor
         and spinning in the air. Frame 0 points right (+x), point first. Drawn by
         weapons.py, so it is the sword he carried; blade_falchion and blade_sergeant are the
         sergeant's gilt sword and the Rift-Touched's shard of glass.
  rift   4 frames: a shard of Rift stone, its teal light pulsing (the game adds a soft glow)
  frostglass  8 frames: a Rift stone gone cold, pale blue-white and faceted, turning in the air

  python3 tools/pixelart/items.py
Outputs: assets/art/items/<thing>.png and <thing>_n.png, and a preview sheet
assets/art/style_test/items_x4.png.
"""
import os, sys, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import style_test as st
from sprite_engine import Frame, put, col
from characters import outline
from decor import normal_map
import weapons

OUT = os.path.join(st.ROOT, "assets", "art", "items")
# name: (frame size, frames). Keep in step with Thrown.SHEETS.
SHEETS = {"crate": (32, 8), "blade": (24, 16), "blade_sergeant": (24, 16), "blade_glass": (24, 16), "rift": (16, 4), "frostglass": (16, 8)}


def _rot(c, ang):
    ca, sa = math.cos(ang), math.sin(ang)
    return lambda x, y: (c + x * ca - y * sa, c + x * sa + y * ca)


def crate(f):
    """A nailed plank crate, about 22 px: the lid seen from above, the front face below it,
    an X brace across the front and iron straps at the corners. Turned by 45 degrees a frame."""
    S, _ = SHEETS["crate"]
    F = Frame(S, S)
    R = _rot(S / 2, f * math.tau / 8)
    w, top, fr = 10.5, 6.5, 4.5           # half width; lid half depth; front face height
    ly = -3.5                             # lid centre (the box's front face hangs below it)
    lid = [R(-w, ly - top), R(w, ly - top), R(w, ly + top), R(-w, ly + top)]
    face = [R(-w, ly + top), R(w, ly + top), R(w, ly + top + fr * 2), R(-w, ly + top + fr * 2)]
    F.polygon(face, "wood", 0.0, "face", round_px=1.0, flat=True, shade=-0.12)
    F.polygon(lid, "wood", 0.1, "lid", round_px=1.0, flat=True, shade=0.2)
    # Lid planks: three boards, dark seams between them.
    for k in (-1, 1):
        y = ly + k * top / 3
        F.polygon([R(-w + 0.8, y - 0.35), R(w - 0.8, y - 0.35), R(w - 0.8, y + 0.35), R(-w + 0.8, y + 0.35)],
                  "old_wood", 0.2, "seam", round_px=0.3, flat=True, shade=-0.35)
    # The X brace across the front, and a rail along its top.
    fy0, fy1 = ly + top + 0.8, ly + top + fr * 2 - 0.8
    for (x0, y0, x1, y1) in ((-w + 1, fy0, w - 1, fy1), (-w + 1, fy1, w - 1, fy0)):
        F.capsule(R(x0, y0), R(x1, y1), 0.7, 0.7, "old_wood", 0.15, "brace", shade=-0.3)
    F.polygon([R(-w, ly + top - 0.5), R(w, ly + top - 0.5), R(w, ly + top + 0.9), R(-w, ly + top + 0.9)],
              "old_wood", 0.18, "rail", round_px=0.3, flat=True, shade=0.05)
    # Iron straps over the corners.
    for sx in (-1, 1):
        x = sx * (w - 1.2)
        F.polygon([R(x - 0.8, ly - top), R(x + 0.8, ly - top), R(x + 0.8, ly + top + fr * 2), R(x - 0.8, ly + top + fr * 2)],
                  "dark_iron", 0.3, "strap%d" % sx, round_px=0.3, flat=True, shade=0.1)
    img = F.resolve().image()
    # Nail heads on the straps.
    for sx in (-1, 1):
        for y in (ly - top + 1.5, ly + top - 1.5, ly + top + fr * 2 - 1.5):
            x, yy = R(sx * (w - 1.2), y)
            put(img, x, yy, col("iron", 5))
    return img


def _blade(kind):
    """A guard's sword (weapons.py, the same drawing as in his hand), point to +x at frame 0,
    turned 22.5 degrees a frame, centred on the frame."""
    def one(f):
        S, _ = SHEETS[SHEET_OF[kind]]
        F = Frame(S, S)
        a = f * math.tau / 16
        u = (math.cos(a), math.sin(a))
        mid = MID[kind]
        g = (S / 2 - u[0] * mid, S / 2 - u[1] * mid)
        weapons.draw(F, kind, g, u, 0.0, layer=0)
        img = F.resolve().image()
        weapons.details(img, kind, g, u)
        return img
    return one


# The swords a guard can drop (weapons.BLADES), and the sheet each is drawn on (Thrown.SHEETS).
SHEET_OF = {"sword": "blade", "sergeant": "blade_sergeant", "glass": "blade_glass"}
MID = {"sword": 5.1, "sergeant": 5.3, "glass": 4.5}     # the middle of the weapon, from the fist


def rift(f):
    """A shard of Rift stone: a dark crystal with teal light inside, brightening and fading."""
    S, _ = SHEETS["rift"]
    F = Frame(S, S)
    pulse = [0.0, 0.18, 0.32, 0.18][f]
    c = S / 2
    F.polygon([(c - 0.5, c - 6.5), (c + 3.6, c - 1.5), (c + 2.2, c + 5.5), (c - 2.6, c + 5.0), (c - 3.8, c - 0.8)],
              "rift", 0.0, "shard", round_px=0.6, curve=0.6, shade=-0.25 + pulse)
    F.polygon([(c - 0.3, c - 4.5), (c + 1.8, c - 0.8), (c + 0.6, c + 3.6), (c - 1.6, c + 0.6)],
              "rift", 0.2, "core", round_px=0.4, flat=True, shade=0.2 + pulse * 1.2)
    img = F.resolve().image()
    put(img, c - 0.5, c - 3.0, col("rift", 5))                 # the glint
    if pulse > 0.25:
        put(img, c + 0.5, c - 1.0, col("rift", 5))
    return img


def frostglass(f):
    """Frostglass: a cold Rift stone, pale blue-white and faceted, turning in the air (45 degrees a
    frame). Frosty glints on the lit facets."""
    S, _ = SHEETS["frostglass"]
    F = Frame(S, S)
    R = _rot(S / 2, f * math.tau / 8)
    r = 5.6
    out = [R(r * math.cos(a), r * 1.05 * math.sin(a)) for a in [math.tau * k / 6 - math.pi / 2 for k in range(6)]]
    F.polygon(out, "rime", 0.0, "stone", round_px=0.5, curve=0.3)
    c = R(0, 0.6)
    F.polygon([out[0], out[1], c, out[5]], "rime", 0.15, "top", round_px=0.3, flat=True, shade=0.35)
    F.polygon([out[1], out[2], out[3], c], "rime", 0.1, "right", round_px=0.3, flat=True, shade=-0.15)
    img = F.resolve().image()
    x, y = R(-1.5, -2.5)
    put(img, x, y, col("rime", 6))
    x, y = R(2.0, 1.5)
    put(img, x, y, col("rime", 6))
    return img


FNS = {"crate": crate, "blade": _blade("sword"), "blade_sergeant": _blade("sergeant"), "blade_glass": _blade("glass"), "rift": rift, "frostglass": frostglass}


def build():
    os.makedirs(OUT, exist_ok=True)
    strips = {}
    for name, (S, n) in SHEETS.items():
        strip = np.zeros((S, S * n, 4), np.uint8)
        for f in range(n):
            strip[:, f * S:(f + 1) * S] = outline(FNS[name](f))
        Image.fromarray(strip, "RGBA").save(os.path.join(OUT, name + ".png"))
        Image.fromarray(normal_map(strip), "RGBA").save(os.path.join(OUT, name + "_n.png"))
        strips[name] = strip
    # Preview at 4x.
    s = 4
    W = max(v.shape[1] for v in strips.values()) * s
    H = sum(v.shape[0] for v in strips.values()) * s + 10 * len(strips)
    sheet = Image.new("RGBA", (W, H), (52, 46, 60, 255))
    y = 0
    for name, strip in strips.items():
        im = Image.fromarray(strip, "RGBA")
        sheet.alpha_composite(im.resize((im.width * s, im.height * s), Image.NEAREST), (0, y))
        y += im.height * s + 10
    sheet.save(os.path.join(st.OUT, "items_x4.png"))
    print("Wrote", ", ".join(strips), "to", OUT)


if __name__ == "__main__":
    build()

"""The Master of the longsword: a challenge fighter built on Fiore dei Liberi's art (prototype).

His sheet is his own (people.FIORE_ANIMS rows per direction, 8 columns, 64x60 frames): an
idle in porta di ferro, a walk in posta breve, a stagger, the six guards he fights from
(donna, finestra, dente di zenghiaro, porta di ferro, posta longa, coda longa; 2 frames each,
breathing), Fiore's four blows (fendente, punta, sottano, mezzano; 4 frames each, from the
guard that announces it to the end of the blow) and the pommel strike he steps through with
after a parry (4 frames: gathered, driven, home, recovered). Each guard is the tell for its blow:
    posta di donna -> fendente      posta di finestra -> punta
    dente di zenghiaro -> sottano   coda longa -> mezzano
Both fists are on the hilt in every frame (people.grip_hand); the longsword is laid along the
same body-space direction, so it foreshortens on its own facing you or from behind.

He dresses as a master in Fiore's book: a fitted, quilted doublet in madder red, gloves and
boots, no armour, and the gilt circlet Fiore gives his masters.

  python3 tools/pixelart/fiore.py
Outputs: assets/art/chars/fiore_master.png and a preview assets/art/style_test/fiore_x3.png.
"""
import os, sys, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import style_test as st
import people
from people import HUMAN, DIRS, FIORE_ANIMS, FIORE_NFRAMES
import humans
from humans import LOOKS, GEAR
from sprite_engine import Frame, put, col
from characters import outline
import weapons

OUT = os.path.join(st.ROOT, "assets", "art", "chars")
R = dict(HUMAN)
people._weapon_room(R, 4, 64)          # 64x60: room for a longsword held out or raised
LOOK = dict(LOOKS["guard"], tunic="madder", sleeve="madder", pants="trousers", hair="hair_grey", hair_style="cropped",
            beard=True, beard_style="short", beard_mat="hair_grey", belt="leather", hem=3.5)
GEAR_ON = {"hands": 1, "feet": 2}
COLS = 8


def _sword_screen(J):
    """The longsword in this frame: (origin, unit screen direction, foreshortening, depth)."""
    pos, dv = people.fiore_grip(J["anim"], J["f"])
    (gx, gy), depth = people.project(J, pos)
    (dx, dy), ddepth = people.project(J, dv, point=False)
    fs = math.hypot(dx, dy)
    u = (dx / fs, dy / fs) if fs > 1e-3 else (0.0, 1.0)
    d = J["dir"]
    if d == "right":
        z = 1.5 + depth * 0.1
        if dv[0] < -0.2 and dv[2] > 0.3:
            z = -1.6                    # over the shoulder, point back: behind his head
    elif d == "down":
        z = 1.2 + depth * 0.15
        if dv[2] > 0.5 and dv[0] < 0.3:
            z = -1.6                    # raised and back: behind him
    else:
        z = -0.6 + depth * 0.15
        if dv[2] > 0.5 and dv[0] < 0.3:
            z = 1.6                     # raised and back: towards you, over his head
    return (gx, gy), u, max(fs, 0.25), z


def frame(d, anim, f):
    J = people.skeleton(R, d, anim, f)
    F = Frame(R["FW"], R["FH"])
    humans.draw_body(F, J, LOOK, 0)
    for slot, tier in GEAR_ON.items():
        GEAR[slot](F, J, tier)
    g, u, fs, z = _sword_screen(J)
    weapons.draw(F, "longsword", g, u, z, 1.0, fs, 1)
    # The master's gilt circlet.
    hx, hy = J["head"]
    rx, ry = R["head_r"]
    F.ellipse((hx, hy - ry * 0.55), rx + 0.35, 1.1, "gold", 0.9 if d != "up" else 0.9, "circlet", 1)
    P = F.resolve()
    img = P.image()
    humans.body_details(img, P, J, LOOK)
    for slot, tier in GEAR_ON.items():
        humans.gear_details(img, P, J, slot, tier)
    weapons.details(img, "longsword", g, u, 1.0, fs)
    # Quilting: rows of stitches across the doublet.
    on = P.mask(layer=0)
    cx, cy = J["chest"]
    for row in range(3):
        y = int(round(cy + 2 + row * 3))
        for x in range(int(cx - 3), int(cx + 4), 2):
            if 0 <= y < img.shape[0] and 0 <= x < img.shape[1] and on[y, x] and img[y, x, 3]:
                put(img, x, y, col("madder", 1))
    if d != "up":
        put(img, hx - 1, hy - ry * 0.55 - 0.4, col("gold", 6))      # a glint on the circlet
    return img


def sheet():
    FW, FH = R["FW"], R["FH"]
    rows = len(DIRS) * len(FIORE_ANIMS)
    img = np.zeros((rows * FH, COLS * FW, 4), np.uint8)
    for di, d in enumerate(DIRS):
        for ai, a in enumerate(FIORE_ANIMS):
            for f in range(FIORE_NFRAMES[a]):
                row = di * len(FIORE_ANIMS) + ai
                img[row * FH:(row + 1) * FH, f * FW:(f + 1) * FW] = outline(frame(d, a, f))
    return img


def preview(img, path):
    """The six guards and the four blows, in each facing, at 3x."""
    FW, FH = R["FW"], R["FH"]
    picks = [("donna", 0), ("finestra", 0), ("dente", 0), ("ferro", 0), ("longa", 0), ("coda", 0)]
    blows = ["fendente", "punta", "sottano", "mezzano", "pommel"]
    out_rows = []
    for di, d in enumerate(DIRS):
        row = np.zeros((FH, 6 * FW, 4), np.uint8)
        for k, (a, f) in enumerate(picks):
            r = di * len(FIORE_ANIMS) + FIORE_ANIMS.index(a)
            row[:, k * FW:(k + 1) * FW] = img[r * FH:(r + 1) * FH, f * FW:(f + 1) * FW]
        out_rows.append(row)
    for di, d in enumerate(DIRS):
        for b in blows:
            row = np.zeros((FH, 6 * FW, 4), np.uint8)
            r = di * len(FIORE_ANIMS) + FIORE_ANIMS.index(b)
            row[:, :4 * FW] = img[r * FH:(r + 1) * FH, :4 * FW]
            out_rows.append(row)
    big = np.concatenate(out_rows)
    bg = Image.new("RGBA", (big.shape[1], big.shape[0]), (46, 40, 57, 255))
    bg.alpha_composite(Image.fromarray(big))
    bg.resize((bg.width * 3, bg.height * 3), Image.NEAREST).save(path)


if __name__ == "__main__":
    img = sheet()
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "fiore_master.png"))
    os.makedirs(st.OUT, exist_ok=True)
    preview(img, os.path.join(st.OUT, "fiore_x3.png"))
    print("Wrote fiore_master.png", img.shape)

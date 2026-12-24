"""Mirrored copies of the sections' baked art, for the rooms the generator flips left to right
(tools/levels/sections.py's Section.mirrored()): cells_<id>_m_{albedo,normal,materials}.png
beside the originals in assets/art/sections/. Run after tools/pixelart/bake_section.py.

The albedo and materials flip as they are; the normal map flips and its red channel (x) is
inverted, so torchlight still falls the right way. Decor is never flipped (it's lit from the
upper left): the game mirrors its positions only.

  python3 tools/pixelart/mirror_sections.py
"""
import os, sys
from PIL import Image, ImageOps

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "levels"))
import sections as S

DIR = os.path.join(HERE, "..", "..", "assets", "art", "sections")


def main():
    n = 0
    for sec in S.HOLDING:
        if not sec.mirror:
            continue
        for part in ("albedo", "normal", "materials"):
            src = os.path.join(DIR, "cells_%s_%s.png" % (sec.id, part))
            if not os.path.exists(src):
                print("missing", src)
                continue
            img = ImageOps.mirror(Image.open(src))
            if part == "normal":
                bands = list(img.convert("RGB").split())
                bands[0] = bands[0].point(lambda v: 255 - v)
                img = Image.merge("RGB", bands)
            img.save(os.path.join(DIR, "cells_%s_m_%s.png" % (sec.id, part)))
            n += 1
    print("wrote", n, "mirrored images")


if __name__ == "__main__":
    main()

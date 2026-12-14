"""The map of the known world (docs/WORLD.md), built from the land up.

  python3 tools/worldmap/worldmap.py

Writes docs/world/world_map.jpg (the map, 2,400 x 2,000 km at 1 km a pixel, framed),
world_map_small.jpg (half size) and world.json (every settlement, road and crossing, for the
game and for writers). The folder has a .gdignore, so Godot doesn't import the map as a game
texture. Takes about a minute and a half. Needs numpy, scipy and Pillow.

  terrain.py  the land, its climate and its water
  people.py   regions, land cover, settlements, roads and sea lanes
  render.py   the period-map drawing
"""
import json, os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import terrain as T
import people as P
import render as Rn

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "docs", "world")


def build():
    t = time.time()
    W = T.build()
    T.climate(W)
    T.hydrology(W)
    P.regions(W)
    P.land_cover(W)
    P.farmland(W)
    W["river_min"] = 40.0
    P.settle(W)
    P.roads(W)
    P.sea_lanes(W)
    print("world built in %.0f s" % (time.time() - t))
    return W


def main():
    os.makedirs(OUT, exist_ok=True)
    W = build()
    t = time.time()
    img = Rn.draw(W).convert("RGB")
    img.save(os.path.join(OUT, "world_map.jpg"), quality=90, optimize=True)
    img.resize((img.width // 2, img.height // 2), Rn.Image.LANCZOS).save(os.path.join(OUT, "world_map_small.jpg"), quality=90, optimize=True)
    open(os.path.join(OUT, ".gdignore"), "w").close()
    print("drawn in %.0f s" % (time.time() - t))
    data = {
        "scale": "1 unit = 1 km; x east, y south; the known world is x 0..2400, y 0..2000 (the map's frame runs from -600, -450 for 3400 x 2900 km)",
        "sites": [{k: v for k, v in s.items() if k not in ("cell",)} for s in W["sites"]],
        "crossings": W["crossings"],
        "roads": [{"class": r["cls"], "points_km": [[round((i % T.GW + 0.5) * T.CELL + T.X0, 1), round((i // T.GW + 0.5) * T.CELL + T.Y0, 1)] for i in r["cells"][::2]]}
                  for r in W["roads"]],
    }
    with open(os.path.join(OUT, "world.json"), "w") as f:
        json.dump(data, f, indent=1, ensure_ascii=False)
    print("wrote", OUT)


if __name__ == "__main__":
    main()

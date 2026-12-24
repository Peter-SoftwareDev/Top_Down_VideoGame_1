"""Procedural floors from prebaked sections: a PROTOTYPE (see docs/PROCEDURAL_MAPS.md).

A floor is a grid of cells (4 x 4 of 550 x 500 px makes today's 2200 x 2000 floor). Each cell
holds one SECTION: a small hand-made room with its walls, hazards, props and dressing laid out
inside, and a DOOR SOCKET in the middle of each side it can open on. A section can be bigger
than one cell (the boss's ground is 2 x 2). Every run the generator picks the floor's sections
and fits them together so the sockets meet, the map has loops (no dead ends to get trapped
in), and the set pieces are where they belong: the cage you arrive in, the boss's ground far
from it, racks to buy at, the floor's signature hazards, doorways for the waves.

This file is the catalogue and the generator, and it draws preview maps so the idea can be
judged before any of it is in the game:

  python3 tools/levels/sections.py                 # previews for seeds 1-6 (into OUT below)
  python3 tools/levels/sections.py 42 7 99          # those seeds
  python3 tools/levels/sections.py --check          # validate the catalogue only
  python3 tools/levels/sections.py --export         # catalogue + 300 layouts for the game

Coordinates inside a section are local pixels, (0,0) top-left of its own rectangle.
Rectangles are (x0, y0, x1, y1), as in floors.py.
"""
import os, random, sys

CELL_W, CELL_H = 550, 500
GRID_W, GRID_H = 4, 4
DOOR = 120          # A socket's width (floors.py's GATE_W).
APPROACH = 90       # How far in from a socket must stay clear (you can walk through).
EDGES = "NESW"
OPP = {"N": "S", "S": "N", "E": "W", "W": "E"}
STEP = {"N": (0, -1), "S": (0, 1), "E": (1, 0), "W": (-1, 0)}
OUT = os.environ.get("OUT", os.path.join(os.path.dirname(__file__), "..", "..", "build", "map_previews"))


class Section:
    """One prebaked room.

    doors     the sides it can open on ("NESW"); a closed one gets a wall cap when unused
    tags      what it's for: start (the cage), boss, rack, hazard, entry (waves come in from
              an outer door), connector (plain floor, any doors)
    cells     its size in grid cells (w, h)
    weight    how often it's picked among its kind
    once      at most one per floor
    features  [(kind, rect or point, extra)]: wall, low (half wall / cover), pit, water,
              plank (a rotten catwalk over a pit), rack, torch, brazier, decor, spawn, cage,
              kennel, boss_spot
    """
    def __init__(self, id, name, doors, tags=(), cells=(1, 1), weight=1.0, once=False, mirror=True, features=()):
        self.id, self.name, self.doors, self.tags = id, name, doors, set(tags)
        self.cells, self.weight, self.once, self.mirror = cells, weight, once, mirror
        self.features = list(features)

    def size(self):
        return self.cells[0] * CELL_W, self.cells[1] * CELL_H

    def mirrored(self):
        """Flipped left to right: a new variant for free (top-down walls don't rotate, but
        they do mirror)."""
        w, _ = self.size()
        flip = {"E": "W", "W": "E"}
        f2 = []
        for kind, shape, extra in self.features:
            if len(shape) == 4:
                x0, y0, x1, y1 = shape
                shape = (w - x1, y0, w - x0, y1)
            else:
                shape = (w - shape[0], shape[1])
            f2.append((kind, shape, extra))
        s = Section(self.id + "~", self.name, "".join(flip.get(d, d) for d in self.doors), self.tags,
            self.cells, self.weight, self.once, False, f2)
        return s


def F(what, shape, **extra):
    return (what, shape, extra)


# --- The Holding Cells: a first catalogue -----------------------------------------------------
# Twelve rooms, each with a job. Coordinates in a 550 x 500 cell unless the room is bigger.
W1, H1 = CELL_W, CELL_H
HOLDING = [
    Section("cage_landing", "Cage landing", "NESW", ("start",), once=True, mirror=False, features=[
        F("cage", (215, 190, 335, 310)),
        F("torch", (150, 160)), F("torch", (400, 160)),
        F("low", (120, 360, 200, 390)), F("low", (350, 360, 430, 390)),
        F("decor", (90, 90), kind="crate_stack"),
    ]),
    Section("cell_row", "Cell row", "ESW", ("entry",), weight=1.4, features=[
        # A row of cells along the north wall, bars along their fronts; doors open as the
        # Gaolwarden's prisoners come out.
        F("wall", (0, 0, 550, 30)),
        *[F("wall", (x, 30, x + 14, 150)) for x in (0, 110, 220, 330, 440, 536)],
        *[F("low", (x + 14, 140, x + 110, 152), bars=True) for x in (0, 110, 220, 330, 440)],
        F("decor", (60, 80), kind="straw_bed"), F("decor", (280, 80), kind="straw_bed"),
        F("torch", (275, 200)),
        *[F("cell", (x + 62, 90)) for x in (0, 110, 220, 330, 440)],
    ]),
    Section("guard_post", "Guard post", "NESW", ("rack",), weight=1.2, features=[
        F("low", (200, 200, 350, 260), table=True),
        F("rack", (120, 120), item="weapon"), F("rack", (430, 120), item="armour"),
        F("brazier", (275, 380)),
        F("decor", (220, 230), kind="tankard"), F("decor", (320, 220), kind="dice"),
    ]),
    Section("oubliette", "Oubliette", "NESW", ("hazard",), weight=1.0, features=[
        # A round shaft in the middle with a crumbling rim: kick them in, mind your feet.
        F("pit", (175, 150, 375, 350), crumbles=True),
        F("torch", (90, 90)), F("torch", (460, 410)),
        F("decor", (110, 400), kind="chains"),
    ]),
    Section("chain_bridge", "Chain bridge", "EW", ("hazard",), weight=0.8, features=[
        # The Drop across the middle of the room, crossed by one rotten catwalk: the quick way
        # over. A narrow ledge runs round each end of it (the long way, and a body's width).
        F("pit", (190, 95, 360, 405)),
        F("plank", (190, 215, 360, 285)),
        F("torch", (120, 100)), F("torch", (430, 400)),
    ]),
    Section("storeroom", "Storeroom", "NSW", ("connector",), weight=1.0, features=[
        *[F("decor", (x, y), kind="crate") for x, y in ((80, 80), (130, 80), (80, 130), (420, 400), (470, 400))],
        F("low", (240, 220, 310, 290), crate=True),
        F("decor", (400, 100), kind="barrels"), F("torch", (275, 60)),
    ]),
    Section("drain", "Drain", "NS", ("hazard",), weight=0.7, features=[
        # Waist-deep runoff along a channel: lightning loves it, fire can't cross it.
        F("water", (0, 200, 550, 300)),
        F("low", (220, 200, 330, 300), grate=True),
        F("torch", (100, 120)), F("torch", (450, 380)),
    ]),
    Section("barracks", "Barracks", "ESW", ("rack",), weight=0.9, features=[
        *[F("decor", (x, 80), kind="bunk") for x in (80, 200, 320, 440)],
        F("rack", (275, 260), item="heal"),
        F("low", (60, 380, 220, 410), bench=True), F("low", (330, 380, 490, 410), bench=True),
        F("torch", (275, 160)),
    ]),
    Section("kennels", "Kennels", "NEW", ("entry",), weight=0.7, once=True, features=[
        F("wall", (0, 380, 550, 400)),
        *[F("kennel", (x, 420)) for x in (90, 275, 460)],
        F("decor", (200, 200), kind="bones"), F("torch", (275, 300)),
    ]),
    Section("crossroads", "Crossroads", "NESW", ("connector",), weight=1.6, features=[
        *[F("wall", (x, y, x + 50, y + 50)) for x, y in ((140, 120), (360, 120), (140, 330), (360, 330))],
        F("brazier", (275, 250)),
    ]),
    Section("long_hall", "Long hall", "EW", ("connector",), weight=1.0, features=[
        F("wall", (0, 0, 550, 120)), F("wall", (0, 380, 550, 500)),
        *[F("torch", (x, 140)) for x in (110, 275, 440)],
        F("low", (240, 230, 310, 270), bench=True),
    ]),
    Section("judgement_hall", "The Judgement Hall", "NESW", ("boss",), cells=(2, 2), once=True, mirror=False, features=[
        # The Gaolwarden's ground: a raised dais, cell doors all round, a pit at each corner.
        F("low", (470, 120, 630, 170), dais=True),
        *[F("pit", r, crumbles=True) for r in ((120, 120, 240, 240), (860, 120, 980, 240), (120, 760, 240, 880), (860, 760, 980, 880))],
        *[F("brazier", p) for p in ((350, 350), (750, 350), (350, 650), (750, 650))],
        F("boss_spot", (550, 500)),
        *[F("cell", p) for p in ((60, 500), (1040, 500), (550, 940))],
        *[F("spawn", p) for p in ((300, 60), (800, 60))],
    ]),
]


# --- Checking a section ------------------------------------------------------------------------
def _socket_rect(sec, edge, which=0):
    """The doorway's approach on `edge` (local px): a DOOR-wide strip APPROACH deep."""
    w, h = sec.size()
    cw, ch = CELL_W, CELL_H
    # A multi-cell section has a socket in the middle of each cell along that edge.
    n = sec.cells[0] if edge in "NS" else sec.cells[1]
    i = which % n
    if edge == "N":
        cx = cw * i + cw / 2; return (cx - DOOR / 2, 0, cx + DOOR / 2, APPROACH)
    if edge == "S":
        cx = cw * i + cw / 2; return (cx - DOOR / 2, h - APPROACH, cx + DOOR / 2, h)
    if edge == "W":
        cy = ch * i + ch / 2; return (0, cy - DOOR / 2, APPROACH, cy + DOOR / 2)
    cy = ch * i + ch / 2; return (w - APPROACH, cy - DOOR / 2, w, cy + DOOR / 2)


def _overlap(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


BLOCKING = {"wall", "low", "pit", "water", "cage", "kennel"}

def check(sec):
    """What's wrong with a section: something solid or deadly in a doorway's approach, or a
    feature outside the room."""
    problems = []
    w, h = sec.size()
    for d in sec.doors:
        n = sec.cells[0] if d in "NS" else sec.cells[1]
        for i in range(n):
            r = _socket_rect(sec, d, i)
            for kind, shape, extra in sec.features:
                if kind in BLOCKING and len(shape) == 4 and _overlap(r, shape) and not (kind == "pit" and _bridged(sec, shape, r)):
                    problems.append("%s: %s blocks the %s door" % (sec.id, kind, d))
    for kind, shape, extra in sec.features:
        xs = shape[0::2] if len(shape) == 4 else shape[:1]
        ys = shape[1::2] if len(shape) == 4 else shape[1:]
        if min(xs) < 0 or max(xs) > w or min(ys) < 0 or max(ys) > h:
            problems.append("%s: %s outside the room" % (sec.id, kind))
    return problems


def _bridged(sec, pit, r):
    return any(k == "plank" and _overlap(s, pit) and _overlap(s, r) for k, s, _ in sec.features)


# --- The generator -------------------------------------------------------------------------------
def catalogue(base):
    out = []
    for s in base:
        out.append(s)
        if s.mirror:
            out.append(s.mirrored())
    return out


MAX_EACH = 2   # No room more than twice on a floor...

def _options(cat, c, need, used, grid, want, relax):
    """The sections that could go in cell `c` (doors covering `need`), each with its weight."""
    on_rim = c[0] in (0, GRID_W - 1) or c[1] in (0, GRID_H - 1)
    out = []
    for s in cat:
        if s.cells != (1, 1) or "start" in s.tags or "boss" in s.tags:
            continue
        if not need <= set(s.doors):
            continue
        base = s.id.rstrip("~")
        if s.once and used.get(base, 0):
            continue
        if used.get(base, 0) >= MAX_EACH and not relax:
            continue
        wt = s.weight
        # ...and never the same room twice side by side.
        for d in EDGES:
            nb = grid.get((c[0] + STEP[d][0], c[1] + STEP[d][1]))
            if nb is not None and nb[0].id.rstrip("~") == base:
                wt *= 0.05
        for tag, left in want.items():
            if tag in s.tags and left > 0:
                wt *= 3.0   # Still short of racks, hazards or entrances: favour them.
        if "entry" in s.tags and not on_rim:
            wt *= 0.2       # Waves come in from outside: entrances belong on the rim.
        out.append((s, wt))
    return out


def generate(seed, sections=HOLDING, loops=3, racks=2, hazards=2, entries=3):
    """A floor for `seed`: {(cx, cy): (section, origin_cell)} and the set of open doorways
    {((cx, cy), edge)}. Raises if it can't fit one (call again with another seed)."""
    rng = random.Random(seed)
    cat = catalogue(sections)
    grid = {}
    # 1. The boss's ground, 2 x 2, somewhere along the far side; the cage as far from it as can be.
    boss = [s for s in cat if "boss" in s.tags][0]
    bx, by = rng.choice([(0, 0), (2, 0), (0, 2), (2, 2), (1, 0), (1, 2), (0, 1), (2, 1)])
    for dx in range(2):
        for dy in range(2):
            grid[(bx + dx, by + dy)] = (boss, (bx, by))
    free = [(x, y) for x in range(GRID_W) for y in range(GRID_H) if (x, y) not in grid]
    far = max(free, key=lambda c: min(abs(c[0] - (bx + 0.5)) + abs(c[1] - (by + 0.5)), 99) + rng.random() * 0.5)
    start = [s for s in cat if "start" in s.tags][0]
    grid[far] = (start, far)
    # 2. The doorways: a random spanning tree over the rooms, then a few more for loops.
    rooms = {}
    for c, (s, o) in grid.items():
        rooms.setdefault(o, []).append(c)
    for c in free:
        if c != far:
            rooms[c] = [c]
    owner = {}
    for o, cells in rooms.items():
        for c in cells:
            owner[c] = o
    links = []
    for (x, y), o in owner.items():
        for d in "ES":
            n = (x + STEP[d][0], y + STEP[d][1])
            if n in owner and owner[n] != o:
                links.append(((x, y), d))
    rng.shuffle(links)
    parent = {o: o for o in rooms}
    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    doors, spare = set(), []
    for (c, d) in links:
        a, b = owner[c], owner[(c[0] + STEP[d][0], c[1] + STEP[d][1])]
        if find(a) != find(b):
            parent[find(a)] = find(b)
            doors.add((c, d))
        else:
            spare.append((c, d))
    for c, d in spare[:loops]:
        doors.add((c, d))   # Loops: two ways round, so they can't corner you.
    # 3. Each free cell gets a section whose door sides cover the doorways it needs.
    def needs(c):
        out = set()
        for (a, d) in doors:
            b = (a[0] + STEP[d][0], a[1] + STEP[d][1])
            if a == c: out.add(d)
            if b == c: out.add(OPP[d])
        return out
    used = {}
    want = {"rack": racks, "hazard": hazards, "entry": entries}
    order = [c for c in free if c != far]
    rng.shuffle(order)
    for c in order:
        need = needs(c)
        options = []
        for relax in (False, True):   # The repeat limit gives way before the floor does.
            if not options:
                options = _options(cat, c, need, used, grid, want, relax)
        if not options:
            raise ValueError("seed %d: nothing fits %s needing %s" % (seed, c, "".join(sorted(need))))
        pick = rng.choices([s for s, _ in options], [w for _, w in options])[0]
        grid[c] = (pick, c)
        used[pick.id.rstrip("~")] = used.get(pick.id.rstrip("~"), 0) + 1
        for tag in want:
            if tag in pick.tags:
                want[tag] -= 1
    return grid, doors, far, (bx, by)


def reachable(grid, doors, start):
    """Every room reachable from the cage through the doorways? (A room bigger than one cell
    is joined up inside.)"""
    links = {}
    for (a, d) in doors:
        b = (a[0] + STEP[d][0], a[1] + STEP[d][1])
        links.setdefault(a, []).append(b)
        links.setdefault(b, []).append(a)
    for c, (s, o) in grid.items():
        for k, (s2, o2) in grid.items():
            if o2 == o and k != c:
                links.setdefault(c, []).append(k)
    seen, todo = {start}, [start]
    while todo:
        c = todo.pop()
        for n in links.get(c, []):
            if n not in seen:
                seen.add(n); todo.append(n)
    return len(seen) == len(grid)


# --- Previews ---------------------------------------------------------------------------------
COLORS = {"bg": (24, 22, 26), "floor": (70, 62, 56), "wall": (150, 140, 130), "low": (120, 100, 80),
    "pit": (8, 6, 8), "water": (40, 90, 120), "plank": (140, 100, 60), "rack": (230, 190, 90),
    "torch": (255, 160, 60), "brazier": (255, 110, 40), "spawn": (220, 70, 60), "cage": (200, 200, 210),
    "kennel": (160, 110, 70), "boss_spot": (230, 60, 200), "decor": (110, 100, 90)}

def preview(seed, path, scale=0.25):
    from PIL import Image, ImageDraw
    grid, doors, start, boss = generate(seed)
    W, H = GRID_W * CELL_W, GRID_H * CELL_H
    img = Image.new("RGB", (int(W * scale), int(H * scale) + 40), COLORS["bg"])
    d = ImageDraw.Draw(img)
    def R(x0, y0, x1, y1):
        return [x0 * scale, y0 * scale, x1 * scale, y1 * scale]
    drawn = set()
    for c, (s, o) in sorted(grid.items()):
        if o in drawn:
            continue
        drawn.add(o)
        ox, oy = o[0] * CELL_W, o[1] * CELL_H
        w, h = s.size()
        d.rectangle(R(ox + 6, oy + 6, ox + w - 6, oy + h - 6), fill=COLORS["floor"])
        for kind, shape, extra in s.features:
            col = COLORS.get(kind, (255, 255, 255))
            if len(shape) == 4:
                x0, y0, x1, y1 = shape
                d.rectangle(R(ox + x0, oy + y0, ox + x1, oy + y1), fill=col)
            else:
                x, y = shape
                r = 3 if kind in ("torch", "decor") else 5
                d.ellipse([(ox + x) * scale - r, (oy + y) * scale - r, (ox + x) * scale + r, (oy + y) * scale + r], fill=col)
        d.text(((ox + 14) * scale, (oy + 14) * scale), s.name, fill=(235, 225, 210))
    # Walls between cells, with the doorways cut through them.
    for x in range(GRID_W):
        for y in range(GRID_H):
            for e in "ES":
                n = (x + STEP[e][0], y + STEP[e][1])
                if n not in grid:
                    continue
                same = grid[(x, y)][1] == grid[n][1]
                if same:
                    continue
                open_ = ((x, y), e) in doors
                if e == "E":
                    X = (x + 1) * CELL_W; cy = y * CELL_H + CELL_H / 2
                    d.rectangle(R(X - 8, y * CELL_H, X + 8, (y + 1) * CELL_H), fill=COLORS["wall"])
                    if open_:
                        d.rectangle(R(X - 10, cy - DOOR / 2, X + 10, cy + DOOR / 2), fill=COLORS["floor"])
                else:
                    Y = (y + 1) * CELL_H; cx = x * CELL_W + CELL_W / 2
                    d.rectangle(R(x * CELL_W, Y - 8, (x + 1) * CELL_W, Y + 8), fill=COLORS["wall"])
                    if open_:
                        d.rectangle(R(cx - DOOR / 2, Y - 10, cx + DOOR / 2, Y + 10), fill=COLORS["floor"])
    d.rectangle(R(0, 0, W, H), outline=COLORS["wall"], width=3)
    ok = reachable(grid, doors, start)
    d.text((8, H * scale + 10), "seed %d   %d rooms   %d doorways   %s" % (seed, len({o for _, o in grid.values()}), len(doors),
        "every room reachable" if ok else "UNREACHABLE ROOMS"), fill=(235, 225, 210))
    img.save(path)
    return ok


def export(path, sections=HOLDING, n=300):
    """The catalogue and `n` generated layouts, as JSON for the game (scripts/FloorBuilder.gd):
    {cell, grid, door, sections: {id: {...}}, layouts: [{seed, rooms: [[ox, oy, id]], doors:
    [[x, y, edge]], start: [x, y]}]}."""
    import json
    cat = catalogue(sections)
    out = {"cell": [CELL_W, CELL_H], "grid": [GRID_W, GRID_H], "door": DOOR, "sections": {}, "layouts": []}
    for sec in cat:
        out["sections"][sec.id] = {"name": sec.name, "doors": sec.doors, "tags": sorted(sec.tags), "cells": list(sec.cells),
            "features": [[k, list(sh), ex] for k, sh, ex in sec.features]}
    seed = 0
    while len(out["layouts"]) < n:
        seed += 1
        try:
            grid, doors, start, boss = generate(seed, sections)
        except ValueError:
            continue
        if not reachable(grid, doors, start):
            continue
        rooms = sorted({(o[0], o[1], s.id) for c, (s, o) in grid.items()})
        out["layouts"].append({"seed": seed, "rooms": [list(r) for r in rooms], "doors": sorted([c[0], c[1], d] for c, d in doors),
            "start": list(start)})
    with open(path, "w") as f:
        json.dump(out, f, separators=(",", ":"))
    return len(out["layouts"])


EXPORT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "levels", "sections_cells.json")

def main(argv):
    if "--export" in argv:
        os.makedirs(os.path.dirname(EXPORT), exist_ok=True)
        print("wrote", export(EXPORT), "layouts to", os.path.normpath(EXPORT))
        return 0
    problems = [p for s in catalogue(HOLDING) for p in check(s)]
    for p in problems:
        print("PROBLEM", p)
    if "--check" in argv:
        return 1 if problems else 0
    seeds = [int(a) for a in argv if a.isdigit()] or list(range(1, 7))
    os.makedirs(OUT, exist_ok=True)
    for sd in seeds:
        p = os.path.join(OUT, "holding_%d.png" % sd)
        ok = preview(sd, p)
        print(p, "ok" if ok else "UNREACHABLE")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

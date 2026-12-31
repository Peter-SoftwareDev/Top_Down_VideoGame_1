"""The four floors of the run, laid out in one place.

Each floor is described here (walls, pits, water, molten moulds, torches, props, racks, the
machinery, where waves come in, the boss's ground) together with which floor material goes
where. Running this writes one Godot scene per floor into scenes/floors/; then
tools/pixelart/bake_floor.py paints each floor's art from the same description.

  python3 tools/levels/floors.py            # write the four scenes
  python3 tools/pixelart/bake_floor.py      # bake their floor art

The scenes can be opened and tweaked in Godot, but running this again overwrites them:
make lasting changes here.

Coordinates are in pixels within the floor (0,0 top-left, 2200 x 2000). Rectangles are
(x0, y0, x1, y1). The outer walls are added automatically, with a sealed gate in the middle
of the sides listed in `gates` (they open when the run is won and every floor joins up).

  1  The Holding Cells   the Gaolwarden    cell rows, the Judgement Hall, oubliettes, the Drop
  2  The Weeping Cistern the Sluice Mother a great reservoir, rotten catwalks, three sluices
  3  The Cinder Foundry  the Forgemaster   casting moulds, quench tanks, ore carts, a pipe maze
  4  The Arena           the Pit Master    a sand ring ringed by the Drop, the stands, kennels
"""
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "scenes", "floors")
W, H = 2200, 2000
GATE_W = 120     # Width of a gate passage.
T = 40           # Wall thickness.


class Layout:
    def __init__(self, id, title, subtitle, depth, grid, gates):
        self.id, self.title, self.subtitle, self.depth, self.grid, self.gates = id, title, subtitle, depth, grid, gates
        self.walls = []      # (rect, low, style, door_group)
        self.hazards = []    # (rect, kind, style, crumbles, kerb)   kind: pit / water / molten
        self.torches = []    # (x, y, brazier, lit, light_radius)
        self.props = []      # (type, dict)
        self.zones = []      # (mask(XX, YY) -> bool array, generator name, material, kwargs)
        self.decor = []      # (kind, x, y, flip)   set dressing: see tools/pixelart/decor.py
        self.spawns = []
        self.start = (1100, 1000)
        self.boss_spot = (1100, 1000)
        self.cells = []
        self.floods = []
        self.kennels = []
        self._perimeter()

    # --- building blocks ------------------------------------------------------------
    def wall(self, x0, y0, x1, y1, low=False, style="masonry", door=""):
        self.walls.append(((x0, y0, x1, y1), low, style, door))

    def walls_with_gaps(self, horizontal, at, a0, a1, gaps, thick=T, **kw):
        """A straight wall from a0 to a1 (along x if horizontal), centred on `at`, with doorway gaps [(g0, g1)]."""
        pos = a0
        for g0, g1 in sorted(gaps) + [(a1, a1)]:
            if g0 > pos:
                if horizontal:
                    self.wall(pos, at - thick / 2, g0, at + thick / 2, **kw)
                else:
                    self.wall(at - thick / 2, pos, at + thick / 2, g0, **kw)
            pos = max(pos, g1)

    def pit(self, x0, y0, x1, y1, built=False, crumbles=False):
        self.hazards.append(((x0, y0, x1, y1), "pit", "constructed" if built else "collapsed", crumbles, True))

    def water(self, x0, y0, x1, y1, kerb=True):
        self.hazards.append(((x0, y0, x1, y1), "water", "constructed", False, kerb))

    def molten(self, x0, y0, x1, y1):
        self.hazards.append(((x0, y0, x1, y1), "molten", "constructed", False, True))

    def torch(self, x, y):
        self.torches.append((x, y, False, True, 260.0))

    def brazier(self, x, y, lit=True, light=220.0):
        self.torches.append((x, y, True, lit, light))

    def prop(self, ptype, **kw):
        self.props.append((ptype, kw))

    def rack(self, kind, item, x, y, tier=0):
        self.prop("rack", kind=kind, item=item, tier=tier, x=x, y=y)

    def deco(self, kind, x, y, flip=False):
        """Set dressing. "wall" kinds go at the bottom of a wall's face (its south edge + 4)."""
        self.decor.append((kind, x, y, flip))

    def zone(self, mask, gen, material, **kw):
        self.zones.append((mask, gen, material, kw))

    def _perimeter(self):
        mid_x, mid_y = W / 2, H / 2
        g = GATE_W / 2
        gap_x = [(mid_x - g, mid_x + g)]
        gap_y = [(mid_y - g, mid_y + g)]
        self.walls_with_gaps(True, -T / 2, -T, W + T, gap_x if "N" in self.gates else [])
        self.walls_with_gaps(True, H + T / 2, -T, W + T, gap_x if "S" in self.gates else [])
        self.walls_with_gaps(False, -T / 2, 0, H, gap_y if "W" in self.gates else [])
        self.walls_with_gaps(False, W + T / 2, 0, H, gap_y if "E" in self.gates else [])


def R(x0, y0, x1, y1):
    """A rectangle mask for zones."""
    return lambda X, Y: (X >= x0) & (X < x1) & (Y >= y0) & (Y < y1)

def DISC(cx, cy, r):
    return lambda X, Y: (X - cx) ** 2 + (Y - cy) ** 2 < r * r

def ANY(*masks):
    def f(X, Y):
        m = masks[0](X, Y)
        for k in masks[1:]:
            m = m | k(X, Y)
        return m
    return f

ALL = lambda X, Y: X >= -1e9

# The weapons on every floor's racks: anything you missed can still be bought further down.
WEAPONS = ["skillet", "sling", "sword", "flail", "pike", "crossbow", "maul", "bow"]


# =============================================================================================
# 1. THE HOLDING CELLS (the Gaolwarden)
# =============================================================================================
def prison():
    L = Layout("prison", "THE HOLDING CELLS", "Floor 1  -  the Gaolwarden's prison", 1, (0, 0), "ES")
    # Dividers: a cross wall at y 920; the Judgement Hall's side walls; the south wing's walls.
    L.walls_with_gaps(True, 920, 0, W, [(300, 420), (1040, 1160), (1780, 1900)])
    L.walls_with_gaps(False, 720, 0, 900, [(380, 500)])
    L.walls_with_gaps(False, 1480, 0, 900, [(380, 500)])
    L.walls_with_gaps(False, 1020, 940, H, [(1180, 1300), (1700, 1820)])
    L.walls_with_gaps(True, 1520, 1040, W, [(1560, 1680)])

    # --- West cell block: a row of cells along each wall, bars on the front ---------------
    xs = [20, 152, 284, 416, 548, 680]
    for row_y0, row_y1, bars_y in ((0, 170, 175), (730, 900, 725)):
        py0, py1 = (0, 180) if row_y0 == 0 else (720, 900)
        for x in xs:
            L.wall(x - 6, py0, x + 6, py1)
        for a, b in zip(xs[:-1], xs[1:]):
            L.wall(a + 6, bars_y - 5, b - 6, bars_y + 5, style="bars", door="cell_door")
            L.cells.append(((a + b) / 2, (row_y0 + row_y1) / 2))
        L.wall(680, row_y0, 700, row_y1)
    L.pit(280, 380, 420, 520, built=True)                  # the oubliette in the corridor
    L.brazier(160, 450)
    L.brazier(560, 450)
    L.torch(14, 300)
    L.torch(14, 620)
    L.prop("crate", x=560, y=300)
    L.prop("crate", x=150, y=620)

    # --- The Judgement Hall: the bronze sentencing seal, and the Drop behind the bench ------
    L.pit(940, 85, 1260, 215, crumbles=True)
    for x in (850, 1350):
        for y in (330, 660):
            L.wall(x - 28, y - 28, x + 28, y + 28)
    L.wall(980, 806, 1220, 834, low=True, style="table")    # the judges' bench
    L.brazier(960, 520)
    L.brazier(1240, 520)
    L.torch(900, 14)
    L.torch(1300, 14)
    L.prop("coil", x=1100, y=520)                          # bolted to the seal's bronze heart
    L.boss_spot = (1100, 690)

    # --- East cells: dark, straw-strewn, a guardroom ---------------------------------------
    ys = [40, 200, 360, 520, 680, 840]
    for y in ys[1:-1]:
        L.wall(2030, y - 6, 2200, y + 6)
    L.wall(2030, 0, 2200, 40)
    L.wall(2030, 840, 2200, 900)
    for a, b in zip(ys[:-1], ys[1:]):
        L.wall(2020, a + 6, 2030, b - 6, style="bars", door="cell_door")
        L.cells.append((2115, (a + b) / 2))
    L.wall(1620, 236, 1780, 264, low=True, style="table")
    L.wall(1786, 520, 1814, 680, low=True, style="table")
    L.pit(1560, 720, 1720, 830, crumbles=True)
    L.brazier(1750, 430, lit=False)
    L.prop("crate", x=1580, y=400)
    L.prop("crate", x=1940, y=820)

    # --- The oubliette gallery: shafts, some under iron grates -------------------------------
    for (x, y) in ((200, 1200), (800, 1200), (500, 1700)):
        L.pit(x - 75, y - 75, x + 75, y + 75, built=True)
    L.torch(14, 1200)
    L.torch(14, 1700)
    L.torch(500, 1986)
    L.torch(500, 954)
    L.prop("crate", x=350, y=1450)
    L.prop("crate", x=650, y=1450)

    # --- The barracks: long tables, bunks; the cage comes down here --------------------------
    for x in (1250, 1600):
        for y in (1100, 1360):
            L.wall(x - 100, y - 15, x + 100, y + 15, low=True, style="table")
    L.torch(1400, 954)
    L.torch(1900, 954)
    L.torch(2186, 1300)
    L.start = (1950, 1220)

    # --- The Drop gallery: a long chasm where the floor fell away ---------------------------
    L.pit(1310, 1680, 1930, 1880, crumbles=True)
    L.brazier(2100, 1620)
    L.torch(1620, 1554)
    L.torch(1500, 1986)
    L.prop("crate", x=1150, y=1600)

    # --- Set dressing ----------------------------------------------------------------------------
    # The cells: a straw pallet, a slop bucket, a chain on the back wall, straw on the floor.
    for i, (a, b) in enumerate(zip(xs[:-1], xs[1:])):
        cx = (a + b) / 2
        L.deco("straw_bed", cx - 34, 158, flip=i % 2 == 1)
        L.deco("bucket", cx + 36, 160)
        L.deco("chains_wall", cx + 22, 4)
        L.deco("straw_patch", cx + 8, 120 + 10 * (i % 3))
        L.deco("straw_bed", cx + 34, 892, flip=i % 2 == 0)
        L.deco("straw_patch", cx - 20, 840)
    for a, b in zip(ys[:-1], ys[1:]):
        L.deco("straw_bed", 2172, b - 14)
        L.deco("straw_patch", 2090, (a + b) / 2 + 20)
    L.deco("bones", 2100, 600)
    # The Judgement Hall: a red runner up to the seal, hangings either side of the Drop,
    # candles and the judges' cups on the bench.
    L.deco("carpet_runner", 1100, 728)
    for x, k in ((790, "tapestry_red"), (1410, "tapestry_red"), (900, "banner_red"), (1300, "banner_red")):
        L.deco(k, x, 4)
    L.deco("candelabra", 940, 812)
    L.deco("candelabra", 1260, 812)
    L.deco("table_set", 1060, 831)        # (set forward on the bench, so the tallest cup clears its far edge)
    L.deco("table_set", 1150, 831, flip=True)
    L.deco("bloodstain", 1100, 260)
    # The guardroom: their table, stools, a shelf, the armour they keep, beer.
    L.deco("table_set", 1700, 254)
    L.deco("stool", 1660, 292)
    L.deco("stool", 1745, 292)
    L.deco("candles", 1800, 600)
    L.deco("shelf", 1850, 4)
    L.deco("tool_rack", 1640, 4)
    L.deco("armour_stand", 1900, 150)
    L.deco("weapon_rack", 1880, 400)
    L.deco("barrels", 1950, 660)
    L.deco("rug_red", 1690, 400)
    # The oubliettes: what's left of those who went down.
    L.deco("bones", 330, 1290)
    L.deco("bones", 640, 1760)
    L.deco("bloodstain", 520, 1460)
    L.deco("chains_wall", 300, 944)
    L.deco("chains_wall", 700, 944)
    L.deco("straw_patch", 110, 1520)
    # The barracks: bunks along the wall, the mess tables set, a rug, their gear.
    for x in (1240, 1280, 1460, 1500, 1540, 1700, 1740):
        L.deco("straw_bed", x, 1008, flip=x % 80 == 0)
    for x in (1250, 1600):
        for y in (1100, 1360):
            L.deco("table_set", x - 40, y + 4)
            L.deco("table_set", x + 50, y + 4, flip=True)
            L.deco("bench", x, y + 44)
    L.deco("rug_red", 1425, 1230)
    L.deco("banner_red", 1220, 944)
    L.deco("banner_red", 1660, 944)
    L.deco("armour_stand", 2150, 1060)
    L.deco("weapon_rack", 2120, 1180)
    L.deco("chest", 1100, 1480)
    L.deco("candles", 1060, 1250)
    # The Drop gallery.
    L.deco("bones", 1250, 1640)
    L.deco("bloodstain", 2000, 1760)
    L.deco("barrel", 1100, 1700)
    L.deco("sacks", 1150, 1950)

    # --- Racks ---------------------------------------------------------------------------------
    L.rack("weapon", "skillet", 300, 300)
    L.rack("weapon", "sling", 120, 560)
    L.rack("weapon", "sword", 600, 620)
    L.rack("weapon", "flail", 350, 360)        # on the oubliette's lip
    L.rack("weapon", "pike", 1100, 245)        # on the Drop's rim, behind the bench
    L.rack("weapon", "crossbow", 1580, 120)
    L.rack("weapon", "maul", 1400, 860)
    L.rack("weapon", "bow", 1620, 1625)        # on the gallery chasm's north rim
    L.rack("item", "wasps", 900, 1450)
    L.rack("item", "grease", 1300, 1230)
    L.rack("item", "firepot", 1700, 120)       # the straw-strewn east cells
    L.rack("item", "riftshard", 960, 860)
    L.rack("item", "frostglass", 1200, 1230)    # beside the oil
    L.rack("ammo", "", 1580, 190)
    L.rack("heal", "", 60, 1900)
    L.rack("heal", "", 2140, 1460)
    L.rack("armour", "head", 1850, 1050, 2)
    L.rack("armour", "torso", 1950, 1050, 2)
    L.rack("armour", "feet", 500, 1960, 2)
    L.rack("armour", "hands", 1150, 1940, 2)

    L.spawns = [(60, 450), (640, 450), (1100, 860), (1560, 300), (1640, 860), (360, 960), (1100, 960),
                (1840, 960), (80, 1960), (960, 1400), (1100, 1580), (2150, 1600), (2150, 1100), (1250, 1960), (960, 1960)]

    # --- Floor materials -------------------------------------------------------------------------
    L.zone(ALL, "dressed_slabs", "stone", seed=201, scale=0.42, worn=0.8)
    cells = ANY(R(20, 0, 680, 170), R(20, 730, 680, 900), R(2030, 40, 2200, 840))
    L.zone(cells, "rock_cut", "stone", seed=202)
    L.zone(lambda X, Y: cells(X, Y) & (_noise_mask(X, Y, 30, 203) > 0.45), "earth_straw", "straw", seed=204, straw_amount=0.8)
    east = R(1500, 0, 2030, 900)
    L.zone(east, "rock_cut", "stone", seed=205)
    L.zone(lambda X, Y: east(X, Y) & (_noise_mask(X, Y, 40, 206) > 0.55), "earth_straw", "straw", seed=207, straw_amount=0.8)
    L.zone(DISC(1100, 520, 130), "bronze_inlay", "iron", seed=208, square=(970, 390, 1230, 650))
    L.zone(R(0, 940, 1000, H), "rock_cut", "stone", seed=209)
    for (x, y) in ((500, 1200), (200, 1700), (800, 1700)):
        L.zone(R(x - 75, y - 75, x + 75, y + 75), "iron_grate", "iron", seed=210 + x // 10)
    L.zone(R(1040, 940, W, 1500), "timber_walkway", "wood", seed=211, rotten=0.0, under="void", board=7)
    L.zone(R(1040, 1540, W, H), "rock_cut", "stone", seed=212)
    return L


# =============================================================================================
# 2. THE WEEPING CISTERN (the Sluice Mother)
# =============================================================================================
def cistern():
    L = Layout("cistern", "THE WEEPING CISTERN", "Floor 2  -  where the Sluice Mother keeps the water", 2, (1, 0), "WS")
    # The vault in the middle, a pump room north, a hall west, filter beds east, drains south.
    L.walls_with_gaps(True, 280, 0, W, [(300, 420), (840, 960), (1500, 1620)])
    L.walls_with_gaps(True, 1720, 0, W, [(300, 420), (1040, 1160), (1780, 1900)])
    L.walls_with_gaps(False, 380, 300, 1700, [(560, 680), (1190, 1310)])
    L.walls_with_gaps(False, 1820, 300, 1700, [(700, 820), (1300, 1420)])

    # The reservoir: deep water quartered by two rotten catwalks meeting at a stone pier.
    for r in ((700, 600, 1076, 940), (700, 940, 1040, 976), (1124, 600, 1500, 940), (1160, 940, 1500, 976),
              (700, 1060, 1076, 1400), (700, 1024, 1040, 1060), (1124, 1060, 1500, 1400), (1160, 1024, 1500, 1060)):
        L.water(*r, kerb=False)
    for r in ((1076, 600, 1124, 940), (1076, 1060, 1124, 1400), (700, 976, 1040, 1024), (1160, 976, 1500, 1024)):
        L.prop("plank", rect=r)
    for (x, y) in ((520, 420), (1680, 420), (520, 1580), (1680, 1580), (1100, 420), (1100, 1580)):
        L.wall(x - 26, y - 26, x + 26, y + 26)
    L.brazier(640, 540)
    L.brazier(1560, 540)
    L.brazier(640, 1460)
    L.brazier(1560, 1460)

    # Three sluices: north (into the reservoir's NW quarter), west (SW), east (NE).
    L.prop("sluice", x=900, y=40, channel=(-60, 20, 120, 540), flow=(0, 1))
    L.prop("sluice", x=40, y=1250, channel=(20, -60, 640, 120), flow=(1, 0))
    L.prop("sluice", x=2160, y=760, channel=(-640, -60, 640, 120), flow=(-1, 0))
    channels = [R(840, 60, 960, 600), R(60, 1190, 700, 1310), R(1500, 700, 2140, 820)]

    # North pump room: iron plates, pumps, steam valves.
    L.wall(400, 40, 520, 160)
    L.wall(1300, 40, 1420, 160)
    L.prop("valve", x=460, y=172, vent=(0, 1))
    L.prop("valve", x=1360, y=172, vent=(0, 1))
    L.torch(200, 14)
    L.torch(1700, 14)
    L.prop("crate", x=1900, y=200)
    L.prop("crate", x=640, y=200)
    # West hall.
    L.torch(14, 700)
    L.torch(14, 1500)
    L.prop("crate", x=200, y=420)
    L.wall(150, 1440, 300, 1468, low=True)
    # East filter beds: shallow tanks of standing water; the cage comes down here.
    L.wall(1900, 380, 2100, 408, low=True)
    L.wall(1900, 1000, 2100, 1028, low=True)
    L.torch(2186, 500)
    L.torch(2186, 1550)
    L.start = (2020, 1200)
    # South drains.
    L.torch(500, 1986)
    L.torch(1700, 1986)
    L.brazier(160, 1860)
    L.prop("crate", x=700, y=1850)
    L.prop("crate", x=1500, y=1800)
    L.prop("coil", x=1100, y=200)              # on the pump room's plating

    # --- Set dressing ----------------------------------------------------------------------------
    # The pump room: tools, rope, barrels of pitch, lanterns.
    L.deco("tool_rack", 700, 4)
    L.deco("tool_rack", 1560, 4, flip=True)
    L.deco("shelf", 1100, 4)
    L.deco("barrels", 260, 110)
    L.deco("barrel", 1800, 110)
    L.deco("rope_coil", 1200, 230)
    L.deco("rope_coil", 300, 250)
    L.deco("bucket", 560, 240)
    L.deco("sacks", 1650, 240)
    # The vault round the reservoir: nets drying on the walls, lantern posts at the kerb,
    # mossy pots, coils of rope.
    for x in (600, 1300, 1600):
        L.deco("net", x, 304)
    for x, y in ((700, 575), (1500, 575), (700, 1460), (1430, 1500)):
        L.deco("lantern_post", x, y)
    for x, y in ((470, 800), (1730, 1200), (900, 1480), (1300, 520)):
        L.deco("clay_pots", x, y)
    L.deco("rope_coil", 1050, 1450)
    L.deco("rope_coil", 1160, 560)
    L.deco("bucket", 860, 560)
    L.deco("banner_blue", 800, 1744)
    L.deco("banner_blue", 1400, 1744)
    # The west hall: the keepers' quarters.
    L.deco("rug_blue", 200, 760)
    L.deco("straw_bed", 80, 560)
    L.deco("straw_bed", 120, 560)
    L.deco("chest", 300, 600)
    L.deco("table_set", 225, 1460)
    L.deco("stool", 190, 1500)
    L.deco("stool", 260, 1500)
    L.deco("candles", 320, 1150)
    L.deco("clay_pots", 80, 1600)
    # The filter beds: buckets, rope and a lantern by the cage.
    L.deco("lantern_post", 1880, 1120)
    L.deco("bucket", 2150, 1080)
    L.deco("rope_coil", 1950, 1500)
    L.deco("clay_pots", 2120, 560)
    L.deco("net", 2000, 1032)
    # The drains: what the water brings down.
    L.deco("bones", 420, 1930)
    L.deco("bones", 1800, 1900)
    L.deco("sacks", 1300, 1950)
    L.deco("clay_pots", 600, 1960)
    L.deco("barrel", 1950, 1780)

    L.boss_spot = (1100, 1490)                # clear of the south pillar
    L.floods = [(380, 280, 1440, 320), (380, 1400, 1440, 320), (0, 300, 700, 1400)]

    L.rack("weapon", "skillet", 200, 180)
    L.rack("weapon", "sling", 2000, 180)
    L.rack("weapon", "sword", 300, 900)
    L.rack("weapon", "flail", 1100, 560)       # at the foot of the north catwalk
    L.rack("weapon", "pike", 1500, 1440)
    L.rack("weapon", "crossbow", 2100, 700)
    L.rack("weapon", "maul", 2100, 1640)
    L.rack("weapon", "bow", 1600, 980)         # the end of the east catwalk
    L.rack("item", "riftshard", 1100, 1000)    # on the pier, in the middle of the water
    L.rack("item", "grease", 120, 1800)
    L.rack("item", "wasps", 1950, 1850)
    L.rack("item", "firepot", 300, 400)
    L.rack("item", "frostglass", 1200, 560)     # above the reservoir: freeze it and walk across
    L.rack("ammo", "", 900, 1850)
    L.rack("heal", "", 60, 340)
    L.rack("heal", "", 2140, 1900)
    L.rack("armour", "head", 1000, 1880, 3)
    L.rack("armour", "torso", 1200, 1880, 2)
    L.rack("armour", "back", 160, 1000, 2)

    L.spawns = [(60, 80), (1100, 80), (2140, 80), (60, 1000), (200, 1650), (440, 620), (1760, 1360), (2140, 400),
                (2140, 1650), (60, 1940), (1100, 1940), (2140, 1940), (1100, 330), (440, 1650), (1760, 330)]

    L.zone(ALL, "basketweave_brick", "brick", seed=301, damp=0.5)
    L.zone(R(400, 300, 1800, 1700), "dressed_slabs", "stone", seed=302)
    L.zone(R(680, 580, 1520, 1420), "deep_water", "water", seed=303)
    L.zone(R(1040, 940, 1160, 1060), "dressed_slabs", "stone", seed=304)
    for r in ((1076, 600, 1124, 940), (1076, 1060, 1124, 1400)):
        L.zone(R(*r), "timber_walkway", "wood", seed=305, rotten=0.25, under="water", vertical=True)
    for r in ((700, 976, 1040, 1024), (1160, 976, 1500, 1024)):
        L.zone(R(*r), "timber_walkway", "wood", seed=306, rotten=0.25, under="water")
    for m in channels:
        L.zone(m, "running_bond_brick", "brick", seed=307, sunken=True)
    L.zone(R(0, 0, W, 280), "iron_plates", "iron", seed=308)
    for r in ((1880, 440, 2140, 980), (1880, 1060, 2140, 1680)):
        L.zone(lambda X, Y, r=r: R(*r)(X, Y) & (_noise_mask(X, Y, 35, 309) > 0.5), "puddle", "water", seed=310)
    return L


# =============================================================================================
# 3. THE CINDER FOUNDRY (the Forgemaster)
# =============================================================================================
def foundry():
    L = Layout("foundry", "THE CINDER FOUNDRY", "Floor 3  -  the Forgemaster's furnaces", 3, (1, 1), "NW")
    L.walls_with_gaps(True, 380, 0, W, [(160, 280), (1040, 1160), (1880, 2000)])
    L.walls_with_gaps(True, 1520, 0, W, [(160, 300), (1040, 1160), (1900, 2020)])
    L.walls_with_gaps(False, 480, 400, 1500, [(600, 700), (940, 1060)])
    L.walls_with_gaps(False, 1720, 400, 1500, [(560, 680), (1240, 1360)])

    # The casting hall: the great furnace, three moulds of molten iron, quench tanks.
    L.wall(960, 460, 1240, 580)
    L.brazier(900, 520, light=260.0)
    L.brazier(1300, 520, light=260.0)
    L.prop("valve", x=1100, y=592, vent=(0, 1))
    for x in (750, 1100, 1450):
        L.molten(x - 90, 845, x + 90, 955)
    L.prop("tank", x=660, y=640)
    L.prop("tank", x=1540, y=640)
    L.prop("tank", x=1100, y=1330)
    L.prop("tank", x=620, y=1380)
    L.wall(850, 1280, 940, 1304, low=True)          # ingot stacks
    L.wall(1260, 1280, 1350, 1304, low=True)
    L.prop("coil", x=1100, y=700)
    L.prop("coil", x=750, y=1060)
    L.torch(700, 414)
    L.torch(1500, 414)
    L.boss_spot = (1100, 1150)

    # West ore store: a north-south rail with a cart; ore heaps.
    L.prop("cart", x=230, y=700, rail_from=(230, 440), rail_to=(230, 1460))
    L.wall(40, 500, 110, 760, low=True)
    L.wall(40, 1200, 110, 1440, low=True)
    L.wall(350, 1300, 440, 1460)
    L.torch(14, 600)
    L.torch(14, 1400)

    # East pipe maze: big steam pipes, valves everywhere.
    for r in ((1800, 480, 2140, 504), (1860, 504, 1884, 760), (1960, 620, 2200, 644), (1760, 840, 1960, 864),
              (2040, 700, 2064, 1000), (1800, 1000, 2040, 1024), (1860, 1024, 1884, 1200), (1960, 1140, 2200, 1164),
              (1760, 1400, 2000, 1424), (2060, 1240, 2084, 1440)):
        L.wall(*r, style="pipe")
    for (x, y, v) in ((1950, 516, (0, 1)), (2120, 656, (0, 1)), (1860, 876, (0, 1)), (2028, 880, (-1, 0)),
                      (1920, 1036, (0, 1)), (1896, 1100, (1, 0)), (2120, 1176, (0, 1)), (1880, 1388, (0, -1)),
                      (2048, 1320, (-1, 0))):
        L.prop("valve", x=x, y=y, vent=v)
    L.torch(2186, 560)
    L.torch(2186, 1300)

    # South ore yard: an east-west rail with two carts, ore bins, a slag mould by the wall.
    L.prop("cart", x=520, y=1780, rail_from=(100, 1780), rail_to=(2100, 1780))
    L.prop("cart", x=1700, y=1780, rail_from=(100, 1780), rail_to=(2100, 1780))
    L.molten(1000, 1880, 1200, 1970)
    for x0 in (200, 600, 1400, 1800):
        L.wall(x0, 1900, x0 + 200, 1960, low=True)
    L.torch(400, 1554)
    L.torch(1800, 1554)
    L.brazier(1100, 1620)

    # North pattern shop: workbenches, the cage.
    for (x, y) in ((400, 180), (800, 180), (1400, 180)):
        L.wall(x - 90, y - 16, x + 90, y + 16, low=True, style="table")
    L.torch(300, 14)
    L.torch(1900, 14)
    L.prop("crate", x=600, y=300)
    L.prop("crate", x=1300, y=300)
    L.start = (1750, 200)

    # --- Set dressing ----------------------------------------------------------------------------
    # The pattern shop: tool racks and shelves on the wall, work on the benches, stools.
    for x, k in ((240, "tool_rack"), (600, "shelf"), (1000, "tool_rack"), (1200, "shelf"), (1600, "tool_rack")):
        L.deco(k, x, 4)
    for x in (400, 800, 1400):
        L.deco("ingots", x - 40, 192)
        L.deco("candles", x + 60, 190)
        L.deco("stool", x - 30, 232)
        L.deco("stool", x + 40, 232)
    L.deco("sacks", 2120, 160)
    L.deco("barrels", 1500, 320)
    L.deco("grindstone", 120, 320)
    # The casting hall: anvils, coal by the furnace, a trough to cool the tongs.
    L.deco("coal_pile", 870, 610)
    L.deco("coal_pile", 1330, 610)
    L.deco("anvil", 1450, 1260)
    L.deco("anvil", 760, 1250)
    L.deco("water_trough", 1500, 1420)
    L.deco("tool_rack", 820, 1544)
    L.deco("tool_rack", 1380, 1544)
    L.deco("ingots", 900, 1340)
    L.deco("ingots", 1300, 1340)
    L.deco("bucket", 720, 680)
    # The ore store: heaps of coal and ore sacks.
    L.deco("coal_pile", 400, 700)
    L.deco("coal_pile", 380, 1150)
    L.deco("sacks", 100, 900)
    L.deco("barrels", 400, 860)
    # The pipe maze: a tool board by the valves.
    L.deco("tool_rack", 1950, 528)
    L.deco("bucket", 2150, 900)
    # The ore yard.
    L.deco("coal_pile", 300, 1950)
    L.deco("barrels", 2100, 1640)
    L.deco("sacks", 900, 1650)
    L.deco("ingots", 1300, 1650)

    L.rack("weapon", "skillet", 120, 120)
    L.rack("weapon", "sling", 1000, 300)
    L.rack("weapon", "sword", 560, 460)
    L.rack("weapon", "flail", 1100, 1010)      # between the moulds
    L.rack("weapon", "pike", 2120, 450)        # in the pipe maze
    L.rack("weapon", "crossbow", 380, 1000)
    L.rack("weapon", "maul", 2140, 1460)
    L.rack("weapon", "bow", 1100, 1700)
    L.rack("item", "riftshard", 1640, 1450)
    L.rack("item", "grease", 300, 1600)
    L.rack("item", "firepot", 1240, 640)
    L.rack("item", "frostglass", 1340, 640)     # beside the fire pots: ice against the molten spill
    L.rack("item", "wasps", 1950, 300)
    L.rack("ammo", "", 760, 460)
    L.rack("heal", "", 60, 1460)
    L.rack("heal", "", 2140, 1960)
    L.rack("armour", "hands", 1100, 780, 3)    # in the furnace's heat
    L.rack("armour", "feet", 1880, 792, 3)
    L.rack("armour", "torso", 500, 1960, 3)

    L.spawns = [(60, 1000), (60, 440), (1100, 60), (2140, 60), (60, 60), (560, 1460), (1660, 1460), (1660, 440),
                (2140, 1480), (60, 1960), (1100, 1580), (2140, 1960), (540, 440), (2140, 560), (300, 1460)]

    L.zone(ALL, "running_bond_brick", "brick", seed=401)
    L.zone(R(0, 0, W, 360), "timber_walkway", "wood", seed=402, rotten=0.0, under="void")
    hot = lambda X, Y: R(560, 420, 1640, 1460)(X, Y) & ((_box_dist(X, Y, 960, 460, 1240, 580) < 110) |
                     (_box_dist(X, Y, 660, 845, 1540, 955) < 70))
    L.zone(hot, "iron_plates", "iron", seed=403)
    L.zone(R(1740, 400, W, 1500), "iron_plates", "iron", seed=404)
    L.zone(lambda X, Y: (abs(Y - 1160 - 30 * __import__("numpy").sin(X / 90.0)) < 14) & (X > 520) & (X < 1680), "slag_channel", "iron", seed=405)
    L.zone(R(0, 400, 480, 1500), "rock_cut", "stone", seed=406)
    L.zone(R(0, 1540, W, H), "rock_cut", "stone", seed=407)
    return L


# =============================================================================================
# 4. THE ARENA (the Pit Master)
# =============================================================================================
def arena():
    L = Layout("arena", "THE ARENA", "Floor 4  -  the Pit Master's ring", 4, (0, 1), "NE")
    # The stands: four terraces of seats packed with the crowd, a tunnel through the middle of each.
    for (x0, x1) in ((300, 1040), (1160, 1900)):
        L.wall(x0, 100, x1, 260, style="stands")
        L.wall(x0, 1740, x1, 1900, style="stands")
    for (y0, y1) in ((300, 940), (1060, 1700)):
        L.wall(100, y0, 260, y1, style="stands")
        L.wall(1940, y0, 2100, y1, style="stands")

    # The ring: sand, with the Drop all round it and four bridges across.
    for (x0, x1) in ((380, 1040), (1160, 1820)):
        L.pit(x0, 380, x1, 520, crumbles=True)
        L.pit(x0, 1480, x1, 1620, crumbles=True)
    for (y0, y1) in ((520, 940), (1060, 1480)):
        L.pit(380, y0, 520, y1, crumbles=True)
        L.pit(1680, y0, 1820, y1, crumbles=True)
    for (x, y) in ((800, 780), (1400, 780), (800, 1220), (1400, 1220)):
        L.wall(x - 16, y - 16, x + 16, y + 16, low=True)       # whipping posts
    for (x, y) in ((1100, 330), (1100, 1670), (330, 1000), (1870, 1000)):
        L.brazier(x, y)
    for (x, y) in ((700, 274), (1500, 274), (700, 1726), (1500, 1726), (274, 700), (274, 1300), (1926, 700), (1926, 1300)):
        L.torch(x, y)
    L.start = (1100, 1000)
    L.boss_spot = (1100, 1000)

    # Kennels in two corners, behind bars the Pit Master throws open.
    L.wall(1960, 0, 1970, 270, style="bars", door="kennel_door")
    L.wall(1970, 260, W, 270, style="bars", door="kennel_door")
    L.wall(230, 1730, 240, H, style="bars", door="kennel_door")
    L.wall(0, 1730, 230, 1740, style="bars", door="kennel_door")
    L.kennels = [(2085, 130), (115, 1870)]
    L.torch(14, 150)
    L.torch(2186, 1850)

    # --- Set dressing ----------------------------------------------------------------------------
    # Pennants on the stands, training dummies on the sand, the blood of earlier fights.
    for i, x in enumerate((420, 640, 900, 1300, 1560, 1780)):
        L.deco("banner_red" if i % 2 == 0 else "banner_blue", x, 264)
    L.deco("dummy", 650, 1350)
    L.deco("dummy", 1550, 650)
    L.deco("rake", 1600, 1380)
    for x, y in ((900, 900), (1300, 1150), (1000, 1320), (700, 600), (1500, 1250)):
        L.deco("bloodstain", x, y)
    L.deco("bones", 600, 1100)
    # Behind the stands: the fighters' kit.
    L.deco("weapon_rack", 1100, 1990)
    L.deco("armour_stand", 1040, 1988)
    L.deco("armour_stand", 1160, 1988)
    L.deco("barrels", 40, 320)
    L.deco("bucket", 2180, 330)
    # The kennels.
    for x, y in ((2080, 220), (2140, 60), (100, 1800), (60, 1960)):
        L.deco("straw_patch", x, y)
    L.deco("bones", 2040, 120)
    L.deco("bones", 160, 1950)
    L.deco("bucket", 2170, 200)

    # Racks round the ring corridor.
    L.rack("weapon", "skillet", 500, 320)
    L.rack("weapon", "sling", 1700, 320)
    L.rack("weapon", "sword", 320, 500)
    L.rack("weapon", "flail", 1880, 500)
    L.rack("weapon", "pike", 320, 1500)
    L.rack("weapon", "crossbow", 1880, 1500)
    L.rack("weapon", "maul", 500, 1680)
    L.rack("weapon", "bow", 1700, 1680)
    L.rack("item", "grease", 800, 320)
    L.rack("item", "wasps", 1400, 320)
    L.rack("item", "firepot", 800, 1680)
    L.rack("item", "riftshard", 1400, 1680)
    L.rack("item", "frostglass", 1500, 1680)
    L.rack("ammo", "", 320, 800)
    L.rack("heal", "", 1880, 800)
    L.rack("heal", "", 320, 1200)
    L.rack("armour", "head", 1880, 1200, 3)
    L.rack("armour", "back", 150, 60, 3)        # behind the north stands
    L.rack("armour", "torso", 2140, 1960, 3)

    L.spawns = [(1100, 60), (1100, 1940), (60, 1000), (2140, 1000), (320, 320), (1880, 320), (320, 1680), (1880, 1680),
                (60, 60), (60, 1640), (1880, 50), (2140, 1960), (700, 320), (1500, 1680)]   # not in the kennels

    L.zone(ALL, "rock_cut", "stone", seed=501)
    L.zone(R(260, 260, 1940, 1740), "dressed_slabs", "stone", seed=502)
    L.zone(R(520, 520, 1680, 1480), "arena_sand", "sand", seed=503)
    L.zone(ANY(R(1040, 380, 1160, 520), R(1040, 1480, 1160, 1620), R(380, 940, 520, 1060), R(1680, 940, 1820, 1060)),
           "timber_walkway", "wood", seed=504, rotten=0.0, under="void")
    L.zone(ANY(R(1960, 0, W, 260), R(0, 1740, 230, H)), "earth_straw", "straw", seed=505, straw_amount=1.0)
    return L


# --- Small numeric helpers for zone masks (numpy arrays in, bool arrays out) -------------
def _noise_mask(X, Y, scale, seed):
    import sys
    sys.path.insert(0, os.path.join(ROOT, "tools", "pixelart"))
    import materials as M
    h, w = X.shape
    n = M.fbm(h, w, scale, 3, seed)
    return n

def _box_dist(X, Y, x0, y0, x1, y1):
    import numpy as np
    dx = np.maximum(np.maximum(x0 - X, 0), X - x1)
    dy = np.maximum(np.maximum(y0 - Y, 0), Y - y1)
    return np.hypot(dx, dy)


FLOORS = [prison, cistern, foundry, arena]


# =============================================================================================
# Writing the scenes
# =============================================================================================
SCRIPTS = ["Level", "Floor", "Wall", "Hazard", "Torch", "Crate", "Rack", "SteamValve", "RiftCoil", "Gate", "Cage",
           "RottenPlank", "SluiceGate", "QuenchTank", "OreCart", "Decor"]

def v2(x, y):
    return "Vector2(%g, %g)" % (x, y)

def scene(L):
    lines = ['[gd_scene format=3]', '']
    for i, s in enumerate(SCRIPTS):
        lines.append('[ext_resource type="Script" path="res://scripts/%s.gd" id="%d_%s"]' % (s, i + 1, s.lower()))
    lines.append('')
    sid = {s: '%d_%s' % (i + 1, s.lower()) for i, s in enumerate(SCRIPTS)}
    def node(name, typ, parent, script, props):
        head = '[node name="%s" type="%s"%s]' % (name, typ, '' if parent is None else ' parent="%s"' % parent)
        out = [head]
        if script:
            out.append('script = ExtResource("%s")' % sid[script])
        for k, v in props:
            out.append('%s = %s' % (k, v))
        lines.extend(out + [''])

    pv = lambda pts: "PackedVector2Array(%s)" % ", ".join("%g, %g" % p for p in pts)
    floods = "Array[Rect2]([%s])" % ", ".join("Rect2(%g, %g, %g, %g)" % r for r in L.floods)
    node(L.id, "Node2D", None, "Level", [
        ("id", '"%s"' % L.id), ("title", '"%s"' % L.title), ("subtitle", '"%s"' % L.subtitle), ("depth", L.depth),
        ("start", v2(*L.start)), ("spawns", pv(L.spawns)), ("boss_spot", v2(*L.boss_spot)), ("cells", pv(L.cells)),
        ("floods", floods), ("kennels", pv(L.kennels)), ("grid", "Vector2i(%d, %d)" % L.grid)])
    node("Floor", "Node2D", ".", "Floor", [
        ("position", v2(W / 2, H / 2)), ("size", v2(W, H)),
        ("albedo_path", '"res://assets/art/rooms/%s_albedo.png"' % L.id),
        ("normal_path", '"res://assets/art/rooms/%s_normal.png"' % L.id),
        ("materials_path", '"res://assets/art/rooms/%s_materials.png"' % L.id)])

    meta = _decor_meta()
    def decor_nodes(parent, floor):
        for i, (kind, x, y, flip) in enumerate(L.decor):
            if (meta[kind]["anchor"] == "floor") != floor:
                continue
            props = [("position", v2(x, y)), ("kind", '"%s"' % kind)]
            if flip:
                props.append(("flip", "true"))
            node("%s%d" % (kind, i), "Node2D", parent, "Decor", props)
    # Rugs and stains lie just over the floor; furniture and hangings go after the walls.
    node("DecorFloor", "Node2D", ".", None, [])
    decor_nodes("DecorFloor", True)

    node("Hazards", "Node2D", ".", None, [])
    kinds = {"pit": 0, "water": 1, "molten": 2}
    for i, (r, kind, style, crumbles, kerb) in enumerate(L.hazards):
        x0, y0, x1, y1 = r
        props = [("position", v2((x0 + x1) / 2, (y0 + y1) / 2)), ("kind", kinds[kind]), ("size", v2(x1 - x0, y1 - y0))]
        if style == "constructed":
            props.append(("style", 1))
        if crumbles:
            props.append(("crumbles", "true"))
        if not kerb:
            props.append(("kerb", "false"))
        node("%s%d" % (kind.capitalize(), i), "Node2D", "Hazards", "Hazard", props)

    node("Walls", "Node2D", ".", None, [])
    for i, (r, low, style, door) in enumerate(L.walls):
        x0, y0, x1, y1 = r
        props = [("position", v2((x0 + x1) / 2, (y0 + y1) / 2)), ("size", v2(x1 - x0, y1 - y0))]
        if low:
            props.append(("low", "true"))
        if style != "masonry":
            props.append(("style", '"%s"' % style))
        if door:
            props.append(("door_group", '"%s"' % door))
        node("Wall%d" % i, "StaticBody2D", "Walls", "Wall", props)

    node("Decor", "Node2D", ".", None, [])
    decor_nodes("Decor", False)

    node("Torches", "Node2D", ".", None, [])
    for i, (x, y, brazier, lit, light) in enumerate(L.torches):
        props = [("position", v2(x, y))]
        if brazier:
            props += [("brazier", "true"), ("light_radius", "%g" % light)]
        if not lit:
            props.append(("lit", "false"))
        node("%s%d" % ("Brazier" if brazier else "Torch", i), "Node2D", "Torches", "Torch", props)

    node("Props", "Node2D", ".", None, [])
    for i, (kind, kw) in enumerate(L.props):
        name = "%s%d" % (kind.capitalize(), i)
        if kind == "crate":
            node(name, "CharacterBody2D", "Props", "Crate", [("position", v2(kw["x"], kw["y"]))])
        elif kind == "rack":
            props = [("position", v2(kw["x"], kw["y"])), ("kind", '"%s"' % kw["kind"])]
            if kw["kind"] == "armour":
                props += [("slot", '"%s"' % kw["item"]), ("tier", kw["tier"])]
            elif kw["item"]:
                props.append(("item", '"%s"' % kw["item"]))
            node(name, "Node2D", "Props", "Rack", props)
        elif kind == "valve":
            node(name, "Node2D", "Props", "SteamValve", [("position", v2(kw["x"], kw["y"])), ("vent", v2(*kw["vent"]))])
        elif kind == "coil":
            node(name, "Node2D", "Props", "RiftCoil", [("position", v2(kw["x"], kw["y"]))])
        elif kind == "plank":
            x0, y0, x1, y1 = kw["rect"]
            node(name, "Node2D", "Props", "RottenPlank", [("position", v2((x0 + x1) / 2, (y0 + y1) / 2)), ("size", v2(x1 - x0, y1 - y0))])
        elif kind == "sluice":
            node(name, "Node2D", "Props", "SluiceGate", [("position", v2(kw["x"], kw["y"])), ("channel", "Rect2(%g, %g, %g, %g)" % kw["channel"]), ("flow", v2(*kw["flow"]))])
        elif kind == "tank":
            node(name, "Node2D", "Props", "QuenchTank", [("position", v2(kw["x"], kw["y"]))])
        elif kind == "cart":
            node(name, "Node2D", "Props", "OreCart", [("position", v2(kw["x"], kw["y"])), ("rail_from", v2(*kw["rail_from"])), ("rail_to", v2(*kw["rail_to"]))])
        else:
            raise ValueError(kind)

    node("Gates", "Node2D", ".", None, [])
    for side in L.gates:
        pos = {"N": (W / 2, -T / 2), "S": (W / 2, H + T / 2), "W": (-T / 2, H / 2), "E": (W + T / 2, H / 2)}[side]
        size = (GATE_W, T) if side in "NS" else (T, GATE_W)
        node("Gate" + side, "StaticBody2D", "Gates", "Gate", [("position", v2(*pos)), ("size", v2(*size))])
    node("Cage", "Node2D", ".", "Cage", [("position", v2(*L.start))])
    return "\n".join(lines)


def _decor_meta():
    import json
    with open(os.path.join(ROOT, "assets", "art", "decor", "decor.json")) as f:
        return json.load(f)


def check_decor(L):
    """Solid set dressing mustn't block a doorway, a rack, a spawn, the cage or the boss's ground."""
    meta = _decor_meta()
    bad = []
    def near(rect, x, y, m):
        x0, y0, x1, y1 = rect
        return x0 - m < x < x1 + m and y0 - m < y < y1 + m
    for kind, x, y, _ in L.decor:
        if kind not in meta:
            bad.append("unknown decor %s" % kind)
            continue
        if not (0 <= x <= W and 0 <= y <= H):
            bad.append("%s at (%g, %g) is off the floor" % (kind, x, y))
        sol = meta[kind]["solid"]
        if not sol:
            continue
        w, h = sol
        box = (x - w / 2, y - h, x + w / 2, y)
        cx, cy = x, y - h / 2
        for r, *_ in L.walls:
            if near(r, cx, cy, max(w, h) / 2 + 6) and not (box[2] < r[0] - 6 or box[0] > r[2] + 6 or box[3] < r[1] - 6 or box[1] > r[3] + 6):
                bad.append("%s at (%g, %g) touches a wall %s" % (kind, x, y, r))
        for r, *_ in L.hazards:
            if not (box[2] < r[0] - 10 or box[0] > r[2] + 10 or box[3] < r[1] - 10 or box[1] > r[3] + 10):
                bad.append("%s at (%g, %g) is in a hazard %s" % (kind, x, y, r))
        pts = [(p[1]["x"], p[1]["y"], 44, p[0]) for p in L.props if "x" in p[1]]
        pts += [(sx, sy, 44, "spawn") for sx, sy in L.spawns]
        pts += [(tx, ty, 28, "torch") for tx, ty, *_ in L.torches]
        pts += [(L.start[0], L.start[1], 90, "cage"), (L.boss_spot[0], L.boss_spot[1], 70, "boss spot")]
        for px, py, m, what in pts:
            if abs(px - cx) < w / 2 + m * 0.6 and abs(py - cy) < h / 2 + m * 0.6:
                bad.append("%s at (%g, %g) is on top of a %s at (%g, %g)" % (kind, x, y, what, px, py))
    return bad


_FOOTPRINTS = {}


def _footprint(kind):
    """The drawn part of a decor sprite: (x0, y0, x1, y1) of its opaque pixels, and its size."""
    if kind not in _FOOTPRINTS:
        from PIL import Image
        import numpy as np
        a = np.array(Image.open(os.path.join(ROOT, "assets", "art", "decor", kind + ".png")))[..., 3] > 0
        ys, xs = np.nonzero(a)
        _FOOTPRINTS[kind] = ((int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1), a.shape[1], a.shape[0])
    return _FOOTPRINTS[kind]


def check_tabletops(L, margin=2):
    """Anything standing on a table sits wholly on its top: every drawn pixel, and the soft
    contact shadow Decor.gd draws at its foot, inside the table with a little margin. Nothing
    hangs off an edge or half-overlaps a table from beside it."""
    meta = _decor_meta()
    tables = [r for r, low, style, door in L.walls if style == "table"]
    bad = []
    for kind, x, y, flip in L.decor:
        if kind not in meta or meta[kind]["anchor"] != "stand":
            continue
        (bx0, by0, bx1, by1), w, h = _footprint(kind)
        if flip:                                  # mirrored round the node's x (Decor.gd)
            bx0, bx1 = w - bx1, w - bx0
        drawn = (x - w / 2 + bx0, y - h + by0, x - w / 2 + bx1, y - h + by1)
        shadow = (x - w / 2, y - 5, x + w / 2, y + 3)
        for t in tables:
            if drawn[2] <= t[0] or drawn[0] >= t[2] or drawn[3] <= t[1] or drawn[1] >= t[3]:
                continue
            for what, b, m in (("drawn", drawn, margin), ("shadow", shadow, 0)):
                if b[0] < t[0] + m or b[2] > t[2] - m or b[1] < t[1] + m or b[3] > t[3] - m:
                    bad.append("%s at (%g, %g) hangs off the table %s (its %s spans %s)" % (kind, x, y, t, what, tuple(round(v) for v in b)))
    return bad


def check_points(L):
    """Spawns, racks, the boss's ground and the cage mustn't be inside a wall or a hazard."""
    bad = []
    pts = [("spawn", x, y) for x, y in L.spawns] + [("boss spot",) + tuple(L.boss_spot), ("cage",) + tuple(L.start)]
    pts += [("rack %s" % kw.get("item", ""), kw["x"], kw["y"]) for k, kw in L.props if k == "rack"]
    for what, x, y in pts:
        for r, low, style, door in L.walls:
            if r[0] - 8 < x < r[2] + 8 and r[1] - 8 < y < r[3] + 8 and not (door == "kennel_door"):
                bad.append("%s at (%g, %g) is in a wall %s" % (what, x, y, r))
        for r, kind, *_ in L.hazards:
            if r[0] < x < r[2] and r[1] < y < r[3]:
                bad.append("%s at (%g, %g) is in a %s" % (what, x, y, kind))
    for x, y in L.spawns:
        if L.id == "arena" and ((x > 1960 and y < 270) or (x < 240 and y > 1730)):
            bad.append("spawn (%g, %g) is in a kennel" % (x, y))
    return bad


def main():
    os.makedirs(OUT, exist_ok=True)
    for make in FLOORS:
        L = make()
        bad = check_decor(L) + check_points(L) + check_tabletops(L)
        if bad:
            raise SystemExit("%s:\n  " % L.id + "\n  ".join(bad))
        path = os.path.join(OUT, L.id + ".tscn")
        open(path, "w").write(scene(L))
        print("wrote", os.path.relpath(path, ROOT), "-", len(L.walls), "walls,", len(L.hazards), "hazards,", len(L.props), "props,", len(L.decor), "decorations")


if __name__ == "__main__":
    main()

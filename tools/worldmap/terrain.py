"""The land, its climate and its water: the physical world of docs/WORLD.md, built so the
geography is believable (see that file's "Rules for the map").

Everything is in kilometres on a grid of CELL km. x runs east, y runs south. The map frame
is 2,400 x 2,000 km.

  heights  a continent shaped to the story: a long range (the Throne's Teeth) parallel to the
           Rift, three saddles for the passes, the March's plateau tilting east into the abyss,
           Velegrad's plain, Hearthmere's uplands and rias, the Lakelands' scoured shield.
  climate  westerly winds carry the ocean's moisture east; it rains on the windward slopes and
           the land behind the mountains lies in their rain shadow. The south is drier.
  water    depressions are filled (priority-flood) except where they make lakes; water flows
           downhill to the seas, the Rift or the Salt Waste, and rivers are where it gathers.
"""
import heapq, math
import numpy as np
from scipy import ndimage

# The known world is 2,400 x 2,000 km (x 0..2400, y 0..2000); the map shows a frame of ocean
# and unknown land round it, so the frame runs from (X0, Y0) for W_KM x H_KM.
KNOWN_W, KNOWN_H = 2400, 2000
X0, Y0 = -600.0, -450.0
W_KM, H_KM = 3400, 2900
CELL = 4.0
GW, GH = int(W_KM / CELL), int(H_KM / CELL)
SEED = 30200   # 302 AS

ys, xs = np.mgrid[0:GH, 0:GW].astype(np.float64)
X = (xs + 0.5) * CELL + X0
Y = (ys + 0.5) * CELL + Y0


def rng(k=0):
    return np.random.default_rng(SEED + k)


def fbm(k, base_km, octaves=5, gain=0.5, stretch=(1.0, 1.0)):
    """Fractal noise, roughly -1..1: random grids smoothly upsampled and summed."""
    out = np.zeros((GH, GW))
    amp, tot = 1.0, 0.0
    r = rng(k)
    for o in range(octaves):
        cell = base_km / (2 ** o)
        gw = max(2, int(W_KM / (cell * stretch[0])) + 3)
        gh = max(2, int(H_KM / (cell * stretch[1])) + 3)
        g = r.standard_normal((gh, gw))
        up = ndimage.zoom(g, (GH / (gh - 2), GW / (gw - 2)), order=3)[:GH, :GW]
        out += up * amp
        tot += amp
        amp *= gain
    return out / tot * 1.6


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def poly_dist(px, py, pts):
    """Distance from every cell to a polyline, and the arc position (km) of the nearest point."""
    best = np.full(px.shape, 1e9)
    along = np.zeros(px.shape)
    s0 = 0.0
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        t = np.clip(((px - ax) * dx + (py - ay) * dy) / L2, 0, 1)
        d = np.hypot(px - (ax + t * dx), py - (ay + t * dy))
        m = d < best
        best[m] = d[m]
        along[m] = s0 + t[m] * math.sqrt(L2)
        s0 += math.sqrt(L2)
    return best, along


def side_of(px, py, pts):
    """The sign of the cross product with the nearest segment: for a polyline running north to
    south, -1 on its east side and +1 on its west."""
    best = np.full(px.shape, 1e9)
    sign = np.zeros(px.shape)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        t = np.clip(((px - ax) * dx + (py - ay) * dy) / L2, 0, 1)
        d = np.hypot(px - (ax + t * dx), py - (ay + t * dy))
        cr = dx * (py - ay) - dy * (px - ax)
        m = d < best
        best[m] = d[m]
        sign[m] = np.sign(cr[m])
    return sign


# --- The designed bones of the continent (km) -------------------------------------------------
# The Rift: 1,600 km of abyss, 40-120 km across, wandering as it goes; side chasms branch off it,
# and at each end it runs on as a narrowing canyon before it closes.
RIFT_Y0, RIFT_Y1 = 200.0, 1800.0
def rift_cx(y):
    return 2080 + 42 * np.sin((y - 200) / 230.0) + 22 * np.sin(y / 83.0 + 1.0) + 9 * np.sin(y / 31.0)
def rift_hw(y):
    t = np.clip((y - RIFT_Y0) / (RIFT_Y1 - RIFT_Y0), 0, 1)
    return 20 + 42 * np.sin(np.pi * t) ** 0.6 + 9 * np.sin(y / 57.0) + 5 * np.sin(y / 23.0)
# Side chasms: where they leave the Rift (y, side: -1 west / +1 east), their length and bearing
# (degrees from the rim's outward normal, + towards the south), width at the mouth (km). Each
# starts inside the Rift, so it opens from the rim wherever the rim wanders.
CHASM_SPECS = [(600, -1, 70, -15, 14), (1170, -1, 95, 25, 16), (1420, -1, 55, -20, 10), (850, -1, 30, 10, 8),
               (740, 1, 80, -18, 14), (1310, 1, 90, 22, 18), (470, 1, 50, 10, 10)]


def _chasms():
    out = []
    for (y, side, L, bear, w) in CHASM_SPECS:
        x0 = float(rift_cx(y) + side * rift_hw(y) * 0.6)
        a = math.radians(bear)
        dx, dy = side * math.cos(a), math.sin(a)
        pts = [(x0, y)]
        for k in range(1, 4):
            t = k / 3
            wob = 6 * math.sin(k * 1.7 + y)
            pts.append((x0 + dx * L * t - dy * wob, y + dy * L * t + dx * wob * 0.3))
        out.append((pts, w))
    return out


CHASMS = _chasms()
# The canyons where the Rift closes.
# North it runs on under the ice (the canyon ends in a glacier); south, down into the burning
# desert to the foot of the Sunwall. Nowhere can it be walked round.
RIFT_ENDS = [([(2080, 210), (2090, 120), (2104, 30), (2098, -70), (2112, -170), (2100, -260)], 22),
             ([(2075, 1790), (2060, 1880), (2072, 1970), (2052, 2060), (2066, 2150), (2050, 2230)], 22)]
# The ends of the world: the Everlasting Ice to the north (its edge, by x, and a glacier tongue
# reaching down over the Rift's head), the Sunwall range to the south beyond the desert belt.
def ice_edge(x):
    return -215 + 55 * np.sin(x / 170.0) + 30 * np.sin(x / 61.0) + 190 * np.exp(-((x - 2110) / 230.0) ** 2)
SUNWALL = [(-300, 2300), (200, 2270), (700, 2290), (1200, 2265), (1700, 2285), (2100, 2255), (2500, 2280), (2900, 2260)]
DESERT_BELT = 1990.0          # south of this (beyond the shores and Dasht) no one lives
# The Wardstone: a lone pillar of rock standing in the abyss at its widest.
WARDSTONE = (2082.0, 1010.0, 13.0)

# The spine of the Throne's Teeth: from the Rift's edge in the north, west and down the length of
# the March, and back east to the Rift in the south, enclosing the March.
SPINE = [(2025, 360), (1900, 395), (1770, 480), (1685, 640), (1655, 820), (1650, 1000), (1665, 1170),
         (1705, 1330), (1790, 1450), (1905, 1515), (2020, 1545)]
PASSES = [("north", 660.0), ("middle", 950.0), ("south", 1250.0)]   # by the y of the crossing
# The range's highest peak, a head above the rest.
GREAT_PEAK = (1668.0, 1090.0)

# The great rivers' valleys (carved so the water finds them).
VELA = [(1480, 430), (1390, 560), (1260, 720), (1150, 880), (1060, 1030), (995, 1160), (965, 1255), (955, 1330)]
# The Zarrin Rud: down from the Teeth's southern arc, a long arc through the desert to the
# Inner Sea's southern gulf.
DASHT_RIVER = [(1830, 1505), (1770, 1600), (1680, 1710), (1560, 1770), (1430, 1730), (1330, 1665), (1275, 1640)]

# The Inner Sea: several basins run together, gulfs and bays, a peninsula off its south shore
# and islands; land and peoples all round it. (cx, cy, rx, ry, rotation in degrees)
INNER_BASINS = [(1060, 1465, 400, 140, -8), (700, 1525, 215, 100, 10), (1420, 1430, 185, 88, -25),
                (960, 1325, 92, 62, 0), (1185, 1615, 125, 70, 20), (1265, 1335, 70, 46, 10), (560, 1560, 90, 60, 0)]
PENINSULA = [(880, 1700), (870, 1630), (850, 1565)]
INNER_ISLANDS = [(1150, 1462, 72, 30, -10), (1340, 1470, 24, 14, 0), (760, 1515, 18, 12, 0), (1005, 1560, 14, 9, 30)]
INNER_SEA = (1060.0, 1465.0, 400.0, 140.0)          # its heart, for labels and the climate
STRAIT = [(300, 1530), (400, 1540), (500, 1548)]    # the Narrows, from the ocean to the Inner Sea
OCEAN_ISLANDS = [(95, 820, 46, 24, -20), (125, 985, 20, 12, 0), (70, 650, 16, 10, 0), (210, 1880, 30, 18, 10)]
# Lakes by name (cx, cy, rx, ry, rotation): the places their peoples named.
LAKES = [("Belozero", 1235, 765, 52, 26, -20), ("Kalmajärvi", 900, 300, 85, 34, -25),
         ("Llyn Hir", 560, 600, 34, 7, -35), ("the Mere", 1930, 1000, 20, 13, 0)]
SALT_WASTE = (1905.0, 1830.0, 140.0, 95.0)
ASHFIELDS = (1880.0, 1230.0, 70.0)
# Other landmarks: the lone volcano of the heartlands, the hills the Vela cuts through, the great
# fen, and Dasht's sand sea.
VOLCANO = (835.0, 655.0)
KAMEN_HILLS = [(900, 1175), (1000, 1150), (1110, 1170)]
FEN = (1185.0, 1130.0, 70.0, 40.0)
ERG = (1620.0, 1860.0, 165.0, 70.0)


def coast_x(y):
    """Where the Western Ocean meets the land (before noise), by latitude."""
    return np.interp(y, [-450, -200, 0, 250, 450, 700, 950, 1200, 1450, 1650, 2000, 2200, 2450],
                        [420, 330, 260, 230, 150, 170, 200, 290, 330, 300, 255, 330, 420])


def ellipse_field(px, py, cx, cy, rx, ry, rot=0.0):
    """1 at the centre, 0 on the rim, negative outside."""
    a = math.radians(rot)
    dx, dy = px - cx, py - cy
    u = dx * math.cos(a) + dy * math.sin(a)
    v = -dx * math.sin(a) + dy * math.cos(a)
    return 1 - np.hypot(u / rx, v / ry)


def rift_mask(px, py, jag=0.0):
    """The Rift, its side chasms and its closing canyons; and the signed distance to its rim."""
    rc, rh = rift_cx(py), rift_hw(py)
    span = (py > RIFT_Y0) & (py < RIFT_Y1)
    d = np.where(span, np.abs(px - rc) - rh, 1e9) + jag
    for pts, w in CHASMS + RIFT_ENDS:
        cd, ca = poly_dist(px, py, pts)
        L = sum(math.hypot(b[0] - a[0], b[1] - a[1]) for a, b in zip(pts[:-1], pts[1:]))
        width = (w / 2 + 3) * (1 - (ca / L) ** 2.2)       # full width most of the way, closing at the tip
        d = np.minimum(d, cd - width + jag * 0.5)
    wx, wy, wr = WARDSTONE
    pillar = np.hypot(px - wx, py - wy) < wr * (1 + 0.15 * np.sin(np.arctan2(py - wy, px - wx) * 5))
    return (d < 0) & ~pillar, d, pillar


def build():
    W = {}
    # ---- Land and sea ---------------------------------------------------------------------
    warp_x = fbm(1, 500, 4) * 55
    warp_y = fbm(2, 500, 4) * 55
    WX, WY = X + warp_x, Y + warp_y
    cnoise = fbm(3, 260, 6, 0.55)
    land = (WX - coast_x(WY)) + cnoise * 70                      # > 0 is land (west coast)
    # The Inner Sea: its basins (warped further, so its shores wander), the Narrows to the ocean.
    SX, SY = X + fbm(21, 220, 5, 0.6) * 46, Y + fbm(22, 220, 5, 0.6) * 40
    inner = np.full(X.shape, -9.0)
    for b in INNER_BASINS:
        inner = np.maximum(inner, ellipse_field(SX, SY, *b))
    land = np.minimum(land, -inner * 300 + cnoise * 42)
    sd, _ = poly_dist(WX, WY, STRAIT)
    land = np.minimum(land, sd - 15 + cnoise * 4)
    pd, _ = poly_dist(SX, SY, PENINSULA)
    land = np.maximum(land, 42 - pd + cnoise * 10)                # the peninsula reaching north
    for isl in INNER_ISLANDS + OCEAN_ISLANDS:
        land = np.maximum(land, ellipse_field(SX, SY, *isl) * 60 + cnoise * 6)
    # Rias on Hearthmere's coast: drowned valleys running inland.
    for (x0, y0), (x1, y1) in (((150, 520), (300, 560)), ((175, 690), (320, 660)), ((190, 840), (330, 870)), ((240, 1020), (380, 1000))):
        d, a = poly_dist(WX, WY, [(x0, y0), (x1, y1)])
        L = math.hypot(x1 - x0, y1 - y0)
        land = np.minimum(land, d - 14 * (1 - a / L) - 2 + cnoise * 6)
    sea = land < 0

    # ---- Heights (m) ----------------------------------------------------------------------
    sdist, along = poly_dist(X, Y, SPINE)
    spine_len = along.max()
    east = side_of(X, Y, SPINE) < 0      # the side towards the Rift (the spine runs north to south)
    rjag = fbm(23, 30, 3) * 5
    rift, rift_d, pillar = rift_mask(X, Y, rjag)
    rc = rift_cx(Y)
    # The unknown: everything east of the Rift's line (and of its canyons beyond its ends).
    beyond = (X > rc + np.where((Y > RIFT_Y0) & (Y < RIFT_Y1), rift_hw(Y), 0) - 4) & ~rift
    march = east & ~beyond & ~rift & (Y > 330) & (Y < 1580)

    ridged = 1 - np.abs(fbm(4, 140, 6, 0.55, (0.6, 1.4)))
    peaks = 4700 + 800 * fbm(5, 300, 3)
    for name, py in PASSES:
        _, a = poly_dist(np.array([[1660.0]]), np.array([[py]]), SPINE)
        pd_ = np.abs(along - a[0, 0])
        peaks = peaks - 2600 * np.exp(-(pd_ / 24.0) ** 2)
    peaks *= smoothstep(0, 140, along) * smoothstep(0, 140, spine_len - along) * 0.6 + 0.4
    teeth = peaks * np.exp(-(sdist / 58.0) ** 2) * (0.55 + 0.45 * ridged)
    gx_, gy_ = GREAT_PEAK
    teeth += 4200 * np.exp(-(np.hypot(X - gx_, Y - gy_) / 24.0) ** 2)   # the great peak, ~7,000 m
    for name, py in PASSES:
        corridor = np.exp(-((Y - py - 20 * np.sin(X / 40.0)) / 14.0) ** 2) * np.exp(-(sdist / 110.0) ** 2)
        teeth *= (1 - 0.45 * corridor)
    foothills = 900 * np.exp(-(sdist / 170.0) ** 2) * (0.6 + 0.4 * fbm(6, 120, 4))

    base = 120 + 260 * smoothstep(0, 900, X - coast_x(Y)) + 90 * fbm(7, 400, 4)
    # Broken country: scattered uplands, so no plain is perfectly smooth.
    base += 260 * np.clip(fbm(24, 220, 4, 0.5), 0, None) ** 1.5
    h = base + foothills + teeth
    hm = smoothstep(780, 560, X) * smoothstep(250, 380, Y) * smoothstep(1250, 1050, Y)
    h += hm * (380 + 420 * (1 - np.abs(fbm(8, 90, 5, 0.55))))
    ll = smoothstep(560, 380, Y) * smoothstep(380, 600, X) * ~east
    lake_noise = fbm(9, 45, 4, 0.6, (1.6, 0.7))
    h = h * (1 - 0.45 * ll) + ll * (90 * lake_noise + 40)
    vp = smoothstep(700, 900, X) * smoothstep(1460, 1300, X) * smoothstep(520, 700, Y) * smoothstep(1260, 1120, Y)
    vp = vp * smoothstep(260, 380, sdist)
    h = h * (1 - 0.55 * vp) + vp * 70
    # The Kamen Hills, an east-west ridge across the plain's foot; the Vela cuts a gorge through.
    kd, _ = poly_dist(X + fbm(47, 70, 3) * 22, Y + fbm(48, 70, 3) * 22, KAMEN_HILLS)
    h += 650 * np.exp(-(kd / 32.0) ** 2) * (0.6 + 0.4 * ridged)
    vd, va = poly_dist(X, Y, VELA)
    h -= 240 * np.exp(-(vd / 38.0) ** 2) * smoothstep(0, 120, va) + 90 * np.exp(-(vd / 110.0) ** 2)
    h -= 500 * np.exp(-(vd / 12.0) ** 2) * np.exp(-(kd / 40.0) ** 2)        # the gorge
    dd, da = poly_dist(X, Y, DASHT_RIVER)
    h -= 260 * np.exp(-(dd / 26.0) ** 2) + 80 * np.exp(-(dd / 90.0) ** 2)
    ds = smoothstep(1230, 1380, X) * smoothstep(1500, 1620, Y) * ~march
    h += ds * (280 + 160 * fbm(10, 160, 4))
    m_t = smoothstep(0, 280, sdist)
    # (Blended in over the range's foot, so there is no cliff where the plateau begins.)
    mw = march * smoothstep(45, 120, sdist)
    h = h * (1 - mw) + mw * (h * 0.32 + (620 - 380 * m_t) + 120 * fbm(11, 120, 5))
    # Approaching the Rift the land breaks into scarps and falls towards the rim.
    near_rim = smoothstep(90, 0, rift_d) * ~rift
    h -= near_rim * (180 + 120 * fbm(25, 40, 3))
    # The far side: a high, broken tableland, glimpsed and never visited.
    far = beyond
    h = np.where(far, 700 + 380 * fbm(26, 160, 5) + 500 * np.clip(fbm(27, 300, 3), 0, None) - near_rim * 200, h)
    # The lone volcano of the heartlands: a cone rising from the forest to ~5,500 m, a crater on top.
    vx, vy = VOLCANO
    vr = np.hypot(X - vx, Y - vy)
    h += 5200 * np.exp(-(vr / 30.0) ** 1.5) - 400 * np.exp(-(vr / 4.0) ** 2)
    ax_, ay_, ar_ = ASHFIELDS
    af = np.exp(-(np.hypot(X - ax_, Y - ay_) / (ar_ * (1 + 0.3 * fbm(41, 60, 3)))) ** 4)
    h = h * (1 - 0.5 * af) + af * 260
    # The great fen: low, flat and waterlogged where the Vela's tributaries meet.
    fx, fy, frx, fry = FEN
    fen = ellipse_field(X + fbm(43, 50, 4) * 30, Y + fbm(49, 50, 4) * 24, fx, fy, frx, fry)
    h = np.where(fen > 0, np.minimum(h, 40 + 10 * fbm(44, 20, 3)), h * (1 - 0.6 * np.clip(fen + 0.3, 0, 1)) + 40 * 0.6 * np.clip(fen + 0.3, 0, 1))
    sx, sy, srx, sry = SALT_WASTE
    swr = np.hypot((X - sx) / srx, (Y - sy) / sry)
    swr = swr * (1 + 0.18 * fbm(42, 80, 4))          # a ragged old shoreline, not an oval
    salt = swr < 1.0
    h = h - 520 * np.exp(-swr ** 2 * 1.6)
    h = np.where(salt, np.minimum(h, -20 - 90 * (1 - swr)), h)
    for (nm, lx, ly, lrx, lry, rot) in LAKES:
        # Warped, so each lake has arms and bays rather than an oval shore.
        lf = ellipse_field(X + fbm(45, 30, 4, 0.6) * lrx * 0.45, Y + fbm(50, 30, 4, 0.6) * lry * 0.8, lx, ly, lrx, lry, rot)
        h -= 160 * np.clip(lf + 0.25, 0, 1)
    # The Everlasting Ice: a high ice sheet, its edge lobed where glaciers push south, peaks
    # breaking through it (nunataks).
    ice_e = ice_edge(X) + 35 * fbm(53, 90, 4)
    ice = (Y < ice_e) & ~sea
    icy = smoothstep(0, 160, ice_e - Y)
    h = np.where(ice, np.maximum(h, 600) * (1 - icy) + icy * (1900 + 700 * fbm(54, 300, 3)) + 2200 * np.clip(ridged - 0.72, 0, 1) * icy, h)
    # The Sunwall: a high, dry range closing the south; desert all the way to its foot.
    swd, _ = poly_dist(X + fbm(55, 120, 3) * 40, Y + fbm(56, 120, 3) * 30, SUNWALL)
    h += 4300 * np.exp(-(swd / 60.0) ** 2) * (0.55 + 0.45 * ridged) * smoothstep(1900, 2150, Y)
    h = np.where((Y > 2300) & ~sea, np.maximum(h, 1500 + 500 * fbm(57, 200, 3)), h)
    belt = smoothstep(DESERT_BELT, DESERT_BELT + 120, Y) * ~sea
    h += belt * (250 + 180 * fbm(58, 140, 4))
    h += 45 * fbm(12, 30, 4, 0.55)
    # Peaks of 5,000-7,000 m: the very top is compressed so nothing towers past ~7,200 m.
    h = np.where(h > 4800, 4800 + 2400 * np.tanh((h - 4800) / 2400.0), h)
    h = np.where(rift, -3000 + 300 * fbm(13, 80, 3), h)
    h = np.where(pillar, 300 + 60 * fbm(28, 10, 2), h)
    h = np.where(sea, -40 - 900 * smoothstep(0, 220, -land), np.maximum(h, 2 + 0.25 * land.clip(0, 400)))
    # Coastal plains: low ground near the shore, so river mouths meet the sea.
    h = np.where(~sea & ~rift & (land < 60), np.minimum(h, 3 + land.clip(0, None) * 9.0), h)

    dunes = (ellipse_field(X + fbm(46, 70, 4) * 45, Y + fbm(51, 70, 4) * 30, *ERG) > 0) & ~sea
    # The desert belt's own sand seas, between the shores and the Sunwall.
    dunes |= (fbm(52, 160, 4) > 0.25) & (Y > DESERT_BELT + 60) & (Y < 2230) & ~sea
    W.update(ice=ice, sunwall_d=swd, inner_field=inner, lakeland=ll, h=h, sea=sea, rift=rift, beyond=beyond, march=march, salt=salt, sdist=sdist, east=east,
             spine_len=spine_len, along=along, land_field=land, rift_d=rift_d, pillar=pillar, fen=fen > 0, dunes=dunes)
    W["varrow"] = (1700.0, 900.0)
    return W


def climate(W):
    """Rain and temperature. Westerlies: moisture comes off the ocean and is wrung out by rising
    ground; the March lies in the mountains' rain shadow, the south under dry high pressure."""
    h, sea, rift = W["h"], W["sea"], W["rift"]
    # Only broad slopes lift the air (a hill a few km across doesn't make its own weather).
    hs = ndimage.gaussian_filter(np.where(rift, 300, np.maximum(h, 0)), 6.0)
    lat = Y / KNOWN_H
    # The south lies under dry, sinking air: the Inner Sea's warm air holds its water.
    lat_dry = np.interp(lat, [0, 0.35, 0.6, 0.7, 0.78, 0.88, 1.0], [0.9, 1.0, 0.92, 0.6, 0.3, 0.12, 0.06])
    # ...but the Inner Sea's western shores still get ocean air through the Narrows: the south
    # is driest in the east (Dasht, the Salt Waste), Mediterranean in the west (the Saltmarch).
    lat_dry = lat_dry + (1 - lat_dry) * smoothstep(1350, 650, X) * 0.75
    # Dasht and the Salt Waste lie in the lee of the range's southern arc, under the dry high:
    # true desert, watered only by the river that comes down from the mountains.
    lat_dry = lat_dry * (1 - 0.8 * smoothstep(1230, 1420, X) * smoothstep(1300, 1450, Y) * ~W["march"])
    rain = np.zeros_like(h)
    m = np.ones(GH)
    prev = hs[:, 0].copy()
    for j in range(GW):
        col = hs[:, j]
        s = sea[:, j]
        m = np.where(s, np.minimum(1.0, m + 0.25 * lat_dry[:, j] ** 2), m)
        up = np.clip((col - prev) / CELL, 0, None)             # m of rise per km
        # A little rain falls everywhere the air passes; rising air (windward slopes) wrings out
        # much more. What falls is lost to the air, so the lee of the range is dry.
        r = m * (0.0014 + 0.0006 * up) * lat_dry[:, j]
        r = np.where(s | rift[:, j], 0.0, np.minimum(r, m * 0.35))
        rain[:, j] = r
        m = m - r
        prev = col
    # The Inner Sea waters its northern and eastern shores a little.
    ix, iy, irx, iry = INNER_SEA
    near_inner = np.exp(-np.clip(np.hypot((X - ix) / (irx + 200), (Y - iy) / (iry + 160)) - 1, 0, None) * 6)
    rain = rain + 0.00015 * near_inner * ~sea
    rain = ndimage.gaussian_filter(rain, 1.5)
    # A fixed scale: a windward coast with fresh ocean air gets about 1,300 mm a year.
    rain_mm = 40 + np.clip(rain * 520000, 0, 2600)
    rain_mm = np.where(sea, 0, rain_mm)
    temp = 2 + 20 * lat - 6.5 * np.maximum(h, 0) / 1000.0 - 6 * W["ice"]
    W.update(rain=rain_mm, temp=temp)


N8 = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]


def _flood(h, outlet, k):
    """Priority-flood from the outlets. Returns the filled surface, each cell's parent (the cell
    it was reached from) and the order cells were reached. A little random rise per step makes
    water wander across flats instead of running ruler-straight."""
    r = rng(100 + k).uniform(0.002, 0.08, h.size)
    hf = h.ravel().copy()
    parent = np.full(h.size, -1, np.int64)
    seen = np.zeros(h.size, bool)
    order = []
    pq = []
    for i in np.flatnonzero(outlet.ravel()):
        seen[i] = True
        pq.append((hf[i], int(i)))
    heapq.heapify(pq)
    while pq:
        z, i = heapq.heappop(pq)
        order.append(i)
        y, x = divmod(i, GW)
        for dy, dx in N8:
            yy, xx = y + dy, x + dx
            if 0 <= yy < GH and 0 <= xx < GW:
                j = yy * GW + xx
                if not seen[j]:
                    seen[j] = True
                    if hf[j] <= z:
                        hf[j] = z + r[j]
                    parent[j] = i
                    heapq.heappush(pq, (hf[j], j))
    return hf.reshape(h.shape), parent, order


def _flow(filled, parent, order, outlet, rain, lake):
    best = np.zeros((GH, GW))
    bestj = np.full((GH, GW), -1, np.int64)
    fpad = np.pad(filled, 1, constant_values=np.inf)
    for dy, dx in N8:
        nb = fpad[1 + dy:1 + dy + GH, 1 + dx:1 + dx + GW]
        drop = (filled - nb) / math.hypot(dy, dx)
        m = drop > best + 1e-9
        best[m] = drop[m]
        bestj[m] = ((ys + dy) * GW + (xs + dx)).astype(np.int64)[m]
    down = bestj.ravel().copy()
    flat = (best.ravel() <= 0.5 / CELL) | lake.ravel()
    down = np.where(flat & (parent >= 0), parent, down)
    down[outlet.ravel()] = -1
    acc = (rain / 1000.0).ravel().copy()
    acc[outlet.ravel()] = 0
    for i in reversed(order):
        j = down[i]
        if j >= 0:
            acc[j] += acc[i]
    return down, acc.reshape(GH, GW)


def hydrology(W):
    """Rivers carve the land, then water finds its way. Fill depressions from the outlets inwards
    (priority-flood); outlets are the seas, the Rift and the Salt Waste's floor. Only the
    Lakelands' scoured hollows and the story's named lakes hold standing water; elsewhere the
    rivers have long since cut through. Each cell drains to its steepest lower neighbour (or,
    on flats and lakes, back along the flood); rivers are where the rain gathers."""
    h, sea, rift, salt = W["h"].copy(), W["sea"], W["rift"], W["salt"]
    beyond = W["beyond"]
    edge = np.zeros_like(sea)
    edge[:, -1] = True
    edge[0, :] = True
    edge[-1, :] = True
    # The far side drains into the Rift (or off the map): it is land, just not ours.
    outlet = sea | rift | (salt & (h < np.percentile(h[salt], 8))) | (beyond & edge)
    land = ~sea & ~rift & ~beyond
    wet = ~sea & ~rift
    lake_ok = W["lakeland"] > 0.35
    for (nm, lx, ly, lrx, lry, rot) in LAKES:
        lake_ok |= ellipse_field(X, Y, lx, ly, lrx * 1.5, lry * 1.8, rot) > 0
    # Erosion: two rounds of rivers cutting valleys into the land, deepest where most water runs.
    for k in range(2):
        filled, parent, order = _flood(h, outlet, k)
        down, acc = _flow(filled, parent, order, outlet, W["rain"], np.zeros_like(sea))
        cut = np.minimum(220.0, 38.0 * np.log1p(acc / 4.0))
        cut = ndimage.gaussian_filter(cut, 0.8)
        # (The Lakelands' and the named lakes' hollows are kept: that is where lakes stand.)
        h = np.where(wet, np.where(lake_ok, h, np.minimum(h, filled)) - cut * (0.6 if k else 1.0), h)
        h = np.where(wet & ~W["salt"], np.maximum(h, 1.0), h)
    filled, parent, order = _flood(h, outlet, 7)
    depth = filled - h
    lake = (depth > 3) & lake_ok & land
    lab, n = ndimage.label(lake)
    if n:
        sizes = ndimage.sum(lake, lab, range(1, n + 1))
        lake = np.isin(lab, 1 + np.nonzero(sizes >= 3)[0])
    # Everywhere else the filled surface is the land (the rivers have breached the hollows).
    h = np.where(wet & ~lake, filled, h)
    down, acc = _flow(filled, parent, order, outlet, W["rain"], lake)
    W.update(h=h, filled=filled, lake=lake, down=down, acc=acc, outlet=outlet, order=order, land=land)

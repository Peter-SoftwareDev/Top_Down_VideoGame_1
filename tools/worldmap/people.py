"""Who lives where: regions, land cover, settlements, roads and sea lanes (docs/WORLD.md).

  regions     each people's lands, from the story's layout and the terrain.
  land cover  from height, rain and warmth: forest, farmland, heath, steppe, desert, marsh...
  settlements placed by fertility and water. Ports only at sheltered harbours: estuaries,
              deltas, the Narrows. Cities at confluences and river crossings, towns on the
              fertile land that feeds them, and none in the dead lands.
  roads       least-cost paths over the land: valleys and gentle ground are cheap, mountains
              dear except through the three passes, big rivers dear except at a town's bridge.
              Each road makes the next cheaper along it, so roads join into a network.
              Where a road crosses a river: a bridge at a town, a ford in the country.
"""
import math
import numpy as np
from scipy import ndimage
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra
import terrain as T
from terrain import X, Y, GW, GH, CELL, smoothstep

R_LAKE, R_TEETH, R_MARCH, R_HEARTH, R_VELE, R_SALT, R_DASHT, R_GUARD, R_SOUTH = range(9)
REGION_NAMES = ["Lakelands", "Teeth", "March", "Hearthmere", "Velegrad", "Saltmarch", "Dasht", "Guard", "Sunward Shore"]


def inner_sea_mask(W):
    """The Inner Sea itself: the sea east of the Narrows."""
    # (The Narrows join it to the ocean, so it is told by its basins, not by connection.)
    return W["sea"] & (W["inner_field"] > -0.45) & (X > T.STRAIT[-1][0] - 20)


def regions(W):
    h = W["h"]
    reg = np.full((GH, GW), -1, np.int8)
    reg[(X > 760) & (X < 1600) & (Y > 470) & (Y < 1260)] = R_VELE
    reg[(X < 760) & (Y > 300) & (Y < 1480) | (X < 600) & (Y >= 1480) & (Y < 1540)] = R_HEARTH
    reg[(Y < 470 + 60 * np.sin(X / 300.0)) & ~W["east"]] = R_LAKE
    # The Inner Sea: the Compact holds its northern shore and the delta; the Sunward Shore its
    # southern; Dasht the desert to the south-east.
    inner = inner_sea_mask(W)
    W["inner"] = inner
    dist_inner = ndimage.distance_transform_edt(~inner) * CELL
    cols = np.where(inner.any(axis=0))[0]
    mid = np.full(GW, 1e9)
    for c in cols:
        r = np.nonzero(inner[:, c])[0]
        mid[c] = ((r.min() + r.max()) / 2 + 0.5) * CELL + T.Y0
    mid = np.interp(np.arange(GW), cols, mid[cols]) if len(cols) else mid
    north_side = Y < mid[None, :]
    # (A coastal league: its lagoons and the land just behind them, not the hinterland.)
    reg[(dist_inner < 80) & north_side & (X > 430) & (X < 1500)] = R_SALT
    reg[(Y > 1560) & (X < 1290) & ~north_side | ((Y > 1600) & (X < 520))] = R_SOUTH
    reg[(X > 1290) & (Y > 1520) & ~W["march"] & ~north_side] = R_DASHT
    reg[(X > 1480) & (Y > 1500) & ~W["march"]] = R_DASHT
    reg[W["march"]] = R_MARCH
    # Whatever no rule claims belongs to the nearest people.
    un = reg < 0
    if un.any():
        _, (iy, ix) = ndimage.distance_transform_edt(un, return_indices=True)
        reg = reg[iy, ix]
    # The ends of the world: no one lives on the ice or its tundra, nor in the desert belt and the
    # Sunwall beyond the shores.
    W["wild"] = (Y < T.ice_edge(X) + 170) | (Y > T.DESERT_BELT) & ~W["inner"] | W["ice"]
    teeth = (W["sdist"] < 95) & (h > 900)
    teeth = ndimage.binary_closing(teeth, iterations=3)
    reg[teeth] = R_TEETH
    W["region"] = reg


def land_cover(W):
    h, rain, temp, land = W["h"], W["rain"], W["temp"], W["land"]
    slope = np.hypot(*np.gradient(ndimage.gaussian_filter(h, 1.0), CELL * 1000)) * 1000   # m per km
    W["slope"] = slope
    cov = np.full((GH, GW), "grass", object)
    # A little noise in the rain and warmth the plants feel, so woods and heaths have ragged,
    # patchy edges instead of smooth outlines.
    rain = rain * (1 + 0.22 * T.fbm(60, 70, 4, 0.6))
    temp = temp + 1.2 * T.fbm(61, 90, 3)
    cov[(rain > 700) & (temp > 7)] = "forest"
    cov[(rain > 420) & (temp <= 7)] = "pine"
    cov[(rain <= 450)] = "steppe"
    cov[(rain <= 350) & (temp < 11)] = "heath"
    cov[rain < 230] = "desert"
    cov[(h > 700) & (slope > 25)] = "hills"
    cov[h > 1900] = "mountain"
    cov[h > 4300] = "snow"
    cov[(temp < 1.5) & (h < 1900)] = "tundra"
    cov[W["ice"]] = "ice"
    hamada = (Y > T.DESERT_BELT + 40) & (Y < 2330) & (h < 1900) & ~W["inner"]
    cov[hamada & (cov != "dunes")] = "hamada"
    flat_low = (h < 18) & (slope < 4) & (rain > 350)
    cov[flat_low & land] = "marsh"
    cov[W["salt"] & land] = "salt"
    cov[W["dunes"] & land & ~W["salt"]] = "dunes"
    cov[W["fen"] & land] = "marsh"
    # The dead lands.
    ax, ay, ar = T.ASHFIELDS
    ash = np.hypot(X - ax, Y - ay) < ar * (1 + 0.3 * T.fbm(41, 60, 3))     # a ragged burn, not a circle
    cov[ash & land] = "ash"
    sunk = W["march"] & (W["rift_d"] > -0.1) & (W["rift_d"] < 26 + 8 * T.fbm(40, 60, 3))
    sunk |= (W["rift_d"] < 22) & (W["rift_d"] > 0) & land & ((Y < 350) | (Y > 1550))
    cov[sunk & land] = "sunken"
    W["sunken"] = sunk & land
    W["ash"] = ash & land
    cov[W["sea"]] = "water"
    cov[W["rift"]] = "rift"
    cov[W["lake"]] = "lake"
    W["cover"] = cov


def farmland(W):
    """How well a cell feeds people: warmth and rain in the good range, gentle low ground,
    water close by."""
    rain, temp, h, slope = W["rain"], W["temp"], W["h"], W["slope"]
    r = np.exp(-((rain - 750) / 420.0) ** 2)
    t = smoothstep(3, 11, temp) * smoothstep(26, 20, temp)
    flat = np.exp(-(slope / 14.0) ** 2) * smoothstep(1700, 600, h)
    river = np.clip(np.log1p(W["acc"]) / 6.0, 0, 1)
    near_river = ndimage.maximum_filter(river, size=5)
    fert = r * t * flat * (0.5 + 0.5 * near_river)
    # In dry country only the river bottoms and oases can be farmed.
    dry = rain < 300
    fert = np.where(dry, flat * t * near_river ** 2 * 0.9, fert)
    dead = W["sunken"] | W["ash"] | W["salt"] | ~W["land"] | W["lake"]
    fert[dead] = 0
    fert[W["wild"]] = 0
    W["fert"] = fert


# --- Names, in each people's style (docs/WORLD.md, "Regions and peoples") ------------------------
# Invented from each language's sounds and word-building. Lists are used in order, best site first.
NAMES = {
    R_HEARTH: {"capital": ["Caer Lluan"], "port": ["Aberwennol", "Abercelyn", "Aberdyfnant"],
               "city": ["Dinas Fawr", "Caer Dyfnant"],
               "town": ["Nant Gwyn", "Llanderyn", "Trefelin", "Rhydwen", "Pontfaen", "Glynhafod", "Maenllwyd",
                        "Llanferin", "Trefoelan", "Rhosgarth", "Cwm Elwy", "Penmaen", "Bryncelyn", "Hafodwen"]},
    R_VELE: {"capital": ["Velegrad"], "port": ["Pristan"], "city": ["Stavograd", "Kolomir", "Zlatopol", "Gradets"],
             "town": ["Brodets", "Mostov", "Dobrovets", "Rusalye", "Gorodnya", "Selishche", "Volodar", "Chernobrod",
                      "Lugovets", "Radogost", "Svyatopol", "Zhitomel", "Ostrovets", "Bereznik", "Polonye", "Gradishche",
                      "Krasnobor", "Dubrava", "Medvezhye", "Ozerets"]},
    R_SALT: {"capital": ["Serravela"], "port": ["Porto Calmo", "Riva Stretta", "Lagunara", "Porto Salso"],
             "city": ["Malcanton", "Mestrina"],
             "town": ["Torre Salina", "Ca' Morosin", "San Zulian", "Chiozzetta", "Valdarsa", "Pontelongo", "Rivamara",
                      "Campalto", "Fossanova", "Corte Vela"]},
    R_DASHT: {"capital": ["Shahrazân"], "port": ["Bandar-e Zarrin"], "city": ["Rudabad", "Abgarm", "Kharvand"],
              "town": ["Golrud", "Sarabestan", "Delvaran", "Tirazân", "Sepidkuh", "Nakhlestan", "Ab-e Shirin", "Kavirabad"]},
    R_LAKE: {"capital": ["Tammela"], "port": ["Satamala"], "city": ["Revontuli", "Koivula"],
             "town": ["Kuusivaara", "Lahtikoski", "Peltojärvi", "Hiidenranta", "Vuorisalmi", "Salmela", "Kalliokoski",
                      "Ahvenlahti", "Karhunsalmi", "Mäntykylä", "Rautalampi", "Honkaniemi", "Kivijärvi", "Haukilahti"]},
    R_SOUTH: {"capital": ["Tafsut"], "port": ["Imi n'Tala", "Agadir Tilli"], "city": ["Ighil Azegza", "Tizi Ilf"],
              "town": ["Ait Imlal", "Tasaout", "Tamda Wazal", "Imi n'Taghit", "Tafraout n'Ilf", "Ait Ouzzal", "Tiwririn",
                       "Asif Mellal", "Taddert", "Agouni"]},
    R_MARCH: {"capital": ["Fordham"], "city": ["Hallowfen", "Elmsted"],
              "town": ["Thornbury", "Coldwick", "Stanford", "Brackley", "Holloway", "Wethercombe", "Rushden",
                       "Harrowdene", "Ludcombe", "Swanhythe", "Marrowick"],
              "post": ["Cealdgate", "Wendgate", "Southgate"]},
    R_TEETH: {"village": ["Mtsvara", "Khvarsi", "Lagvani", "Tsvimeti", "Kvemoti", "Ghvardeti", "Mestavi", "Tskhrali",
                          "Lashkheti", "Ushkhvari"]},
    R_GUARD: {"fort": ["Kastron Boreion", "Kastron Hesperos", "Kastron Notion"],
              "town": ["Kleidion", "Thermiane", "Stratonike"]},
}
CAPS = {R_HEARTH: (1, 3, 2, 12), R_VELE: (1, 0, 4, 18), R_SALT: (1, 4, 2, 9), R_DASHT: (1, 1, 3, 7),
        R_LAKE: (1, 1, 2, 12), R_MARCH: (1, 0, 2, 10), R_SOUTH: (1, 2, 2, 9)}   # capital, ports, cities, towns


def _near(sites, x, y, d):
    return any(math.hypot(s["x"] - x, s["y"] - y) < d for s in sites)


def settle(W):
    h, acc, fert, reg, land = W["h"], W["acc"], W["fert"], W["region"], W["land"]
    sea = W["sea"]
    sites = []
    used = {k: {kk: 0 for kk in v} for k, v in NAMES.items()}

    def name(r, kind):
        pool = NAMES[r][kind]
        i = used[r][kind]
        used[r][kind] += 1
        return pool[i] if i < len(pool) else None

    def add(kind, r, x, y, label=None, **kw):
        nm = label or name(r, "capital" if kind == "capital" else kind)
        if nm is None:
            return None
        s = dict(name=nm, kind=kind, region=REGION_NAMES[r], r=int(r), x=float(x), y=float(y), **kw)
        sites.append(s)
        return s

    fmean = ndimage.uniform_filter(fert, size=11)          # the farmland within ~20 km
    dead = W["sunken"] | W["ash"] | W["salt"] | W["lake"] | ~land | W["wild"]
    # The ruin of Basilonea: the old capital, on the Vela where it gathers its tributaries.
    vd, _ = T.poly_dist(X, Y, T.VELA)
    cand = (vd < 40) & land & (acc > np.percentile(acc[land], 99.0))
    score = np.where(cand, -np.hypot(X - 1080, Y - 1070), -1e9)
    by, bx = np.unravel_index(np.argmax(score), score.shape)
    bas = dict(name="Basilonea", kind="ruin", region="ruin", r=-1, x=float(X[by, bx]), y=float(Y[by, bx]), big=True)
    W["basilonea"] = (bas["x"], bas["y"])
    dead |= np.hypot(X - bas["x"], Y - bas["y"]) < 45
    W["dead"] = dead
    # Gloamhold: where the March's greatest river falls into the Rift.
    down = W["down"]
    rift_flat = W["rift"].ravel()
    falls = np.zeros(GH * GW, bool)
    ok = down >= 0
    falls[ok] = rift_flat[down[ok]]
    falls &= W["march"].ravel()
    a = np.where(falls, acc.ravel(), -1)
    g = int(np.argmax(a))
    gy, gx = divmod(g, GW)
    W["gloam_cell"] = (gy, gx)
    sites.append(dict(name="Gloamhold", kind="fortress", region="March", r=R_MARCH, x=float(X[gy, gx]), y=float(Y[gy, gx]),
                      note="the Phylakterion"))

    # Ports: sheltered harbours only.
    coast = land & ndimage.binary_dilation(sea, structure=np.ones((3, 3))) & ~dead
    seafrac = ndimage.uniform_filter(sea.astype(float), size=13)          # within ~26 km
    mouth = np.zeros((GH, GW))
    dsea = np.zeros(GH * GW, bool)
    dsea[ok] = sea.ravel()[down[ok]]
    mflow = np.where(dsea, acc.ravel(), 0).reshape(GH, GW)
    mouth = ndimage.maximum_filter(mflow, size=5)
    sd, _ = T.poly_dist(X, Y, T.STRAIT)
    strait = sd < 60
    sheltered = (seafrac < 0.36) | (mouth > 60) | strait
    pscore = np.log1p(mouth) * 0.7 + (0.5 - seafrac) * 6 + fmean * 6 + strait * 3
    pscore = np.where(coast & sheltered & (seafrac > 0.08), pscore, -1e9)
    # The Compact's and the Sunward Shore's harbours face the Inner Sea; Dasht's too.
    on_inner = ndimage.binary_dilation(W["inner"], iterations=2)
    pscore = np.where(np.isin(reg, [R_SALT, R_SOUTH, R_DASHT]) & ~on_inner & ~strait, -1e9, pscore)
    W["port_score"] = pscore
    def best_port_near(px, py, rad):
        sc = np.where(np.hypot(X - px, Y - py) < rad, pscore, -1e9)
        i = int(np.argmax(sc))
        return None if sc.flat[i] < -1e8 else divmod(i, GW)
    nports = {r: 0 for r in CAPS}
    # Serravela, the Compact's chief city, on the Vela's delta; Riva Stretta on the Narrows.
    vx, vy = T.VELA[-1]
    c = best_port_near(vx, vy, 110)
    if c:
        add("capital", R_SALT, X[c], Y[c], label="Serravela", port=True, delta=True)
        used[R_SALT]["capital"] = 1
        nports[R_SALT] += 1
    sx_, sy_ = T.STRAIT[1]
    c = best_port_near(sx_, sy_, 90)
    if c and not _near(sites, X[c], Y[c], 150):
        add("port", R_SALT, X[c], Y[c], label="Riva Stretta", port=True, strait=True)
        nports[R_SALT] += 1
    NAMES[R_SALT]["port"] = [n for n in NAMES[R_SALT]["port"] if n != "Riva Stretta"]
    order = np.argsort(-pscore.ravel())
    for i in order[:6000]:
        if pscore.flat[i] < 0:
            break
        y_, x_ = divmod(int(i), GW)
        r = int(reg[y_, x_])
        if r not in CAPS or nports[r] >= CAPS[r][1]:
            continue
        x, y = X[y_, x_], Y[y_, x_]
        if _near(sites, x, y, 150):
            continue
        if add("port", r, x, y, port=True):
            nports[r] += 1

    # Cities: confluences and crossings with good farmland round them.
    big = acc > 25
    trib = np.zeros((GH, GW), int)
    dd = down.copy()
    src = np.flatnonzero((acc.ravel() > 12) & (dd >= 0))
    np.add.at(trib.ravel(), dd[src], 1)
    conf = (trib >= 2) & big
    cscore = fmean * 8 + np.log1p(acc) * 0.5 + conf * 2.0
    cscore = np.where(land & ~dead & (acc > 6) & (W["region"] != R_TEETH), cscore, -1e9)
    order = np.argsort(-cscore.ravel())
    ncity = {r: [0, 0] for r in CAPS}     # capital, cities
    for i in order[:20000]:
        if cscore.flat[i] < 0:
            break
        y_, x_ = divmod(int(i), GW)
        r = int(reg[y_, x_])
        if r not in CAPS:
            continue
        x, y = X[y_, x_], Y[y_, x_]
        capital_due = ncity[r][0] < CAPS[r][0] and not any(s["kind"] == "capital" and s["r"] == r for s in sites)
        if not capital_due and ncity[r][1] >= CAPS[r][2]:
            continue
        if _near(sites, x, y, 150 if r != R_MARCH else 170):
            continue
        if capital_due:
            add("capital", r, x, y, river=True); ncity[r][0] += 1
        else:
            add("city", r, x, y, river=True); ncity[r][1] += 1

    # Forts of the Ancient Guard at the western foot of each pass; the Tally's posts on the east.
    for k, (pname, py) in enumerate(T.PASSES):
        row = int((py - T.Y0) / CELL)
        xs_row = X[row]
        west = (~W["east"][row]) & (W["sdist"][row] > 85) & (W["sdist"][row] < 130) & land[row]
        if west.any():
            xi = np.nonzero(west)[0].max()
            add("fort", R_GUARD, xs_row[xi], py, label=NAMES[R_GUARD]["fort"][k], pass_=pname)
            add("town", R_GUARD, xs_row[xi] - 45, py + 18, label=NAMES[R_GUARD]["town"][k], garrison=True)
        eastside = W["east"][row] & (W["sdist"][row] > 70) & (W["sdist"][row] < 110) & land[row]
        if eastside.any():
            xi = np.nonzero(eastside)[0].min()
            add("post", R_MARCH, xs_row[xi], py, label=NAMES[R_MARCH]["post"][k])
        # The pass itself, at its saddle.
        xi = int(np.argmin(np.where(land[row], W["sdist"][row], 1e9)))
        sites.append(dict(name=["the North Pass", "the Middle Pass", "the South Pass"][k], kind="pass", region="Teeth",
                          r=R_TEETH, x=float(xs_row[xi]), y=float(py)))

    # Towns: the fertile land that feeds the cities.
    tscore = fmean * 6 + fert * 3 + np.clip(np.log1p(acc) / 4, 0, 1)
    tscore = np.where(land & ~dead & (W["region"] != R_TEETH) & (h < 1500), tscore, -1e9)
    order = np.argsort(-tscore.ravel())
    ntown = {r: 0 for r in CAPS}
    for i in order[:60000]:
        v = tscore.flat[i]
        if v < 1.2:
            break
        y_, x_ = divmod(int(i), GW)
        r = int(reg[y_, x_])
        if r not in CAPS or ntown[r] >= CAPS[r][3]:
            continue
        x, y = X[y_, x_], Y[y_, x_]
        if _near(sites, x, y, 62 if r != R_MARCH else 80):
            continue
        if add("town", r, x, y):
            ntown[r] += 1

    # The Ashborn's tower-villages in the high valleys of the Teeth.
    vscore = np.where((reg == R_TEETH) & (h > 900) & (h < 2700) & (W["slope"] < 60) & (acc > 1.5) & ~dead,
                      np.log1p(acc) + 1.0, -1e9)
    order = np.argsort(-vscore.ravel())
    nv = 0
    for i in order[:20000]:
        if vscore.flat[i] < 0 or nv >= len(NAMES[R_TEETH]["village"]):
            break
        y_, x_ = divmod(int(i), GW)
        x, y = X[y_, x_], Y[y_, x_]
        if _near(sites, x, y, 55):
            continue
        add("village", R_TEETH, x, y)
        nv += 1

    # Places named for their lakes: the settlement nearest each takes its name.
    for lake_name, nm in (("Belozero", "Belozora"), ("the Mere", "Wendmere")):
        lk = [l for l in T.LAKES if l[0] == lake_name][0]
        cand = [s for s in sites if s["kind"] in ("town", "city", "capital") and math.hypot(s["x"] - lk[1], s["y"] - lk[2]) < lk[3] + 70]
        if cand:
            c = min(cand, key=lambda s: math.hypot(s["x"] - lk[1], s["y"] - lk[2]))
            c["name"] = nm
            if c["kind"] == "town":
                c["kind"] = "city"
        else:
            # No one has settled there yet: a town on the shore.
            ok = (np.hypot(X - lk[1], Y - lk[2]) < lk[3] + 30) & land & ~W["lake"] & ~dead
            if ok.any():
                sc = np.where(ok, -np.hypot(X - lk[1], Y - lk[2]), -1e9)
                yy, xx = np.unravel_index(np.argmax(sc), sc.shape)
                sites.append(dict(name=nm, kind="city", region=REGION_NAMES[int(reg[yy, xx])], r=int(reg[yy, xx]),
                                  x=float(X[yy, xx]), y=float(Y[yy, xx])))
    sites.append(bas)
    vx, vy = W["varrow"]
    vr = (reg == R_TEETH) & (h > 1500) & (h < 3200)
    vsc = np.where(vr, -np.hypot(X - vx, Y - vy), -1e9)
    yy, xx = np.unravel_index(np.argmax(vsc), vsc.shape)
    sites.append(dict(name="Varrow", kind="ruin", region="Teeth", r=R_TEETH, x=float(X[yy, xx]), y=float(Y[yy, xx]), big=True))
    W["sites"] = sites
    return sites



# --- Roads ----------------------------------------------------------------------------------------
N8 = T.N8


def cost_field(W):
    """What it costs to travel a cell: gentle low ground is cheap; slopes, marsh, desert and
    forest cost more; the mountains are nearly impassable except up the pass corridors; big
    rivers are dear to cross except at a town's bridge; the dead lands are shunned."""
    h, slope, acc, cov = W["h"], W["slope"], W["acc"], W["cover"]
    c = 1.0 + (slope / 10.0) ** 2
    c *= np.where(h > 1600, 1 + ((h - 1600) / 250.0) ** 2, 1.0)
    in_pass = np.zeros((GH, GW), bool)
    for _, py in T.PASSES:
        in_pass |= (np.abs(Y - py - 20 * np.sin(X / 40.0)) < 14) & (W["sdist"] < 140)
    c = np.where(in_pass, np.minimum(c, 3.0 + slope / 20.0), c)
    mult = {"marsh": 2.4, "desert": 1.7, "dunes": 3.0, "forest": 1.3, "pine": 1.4, "hills": 1.5, "heath": 1.1,
            "sunken": 6.0, "ash": 4.0, "salt": 5.0}
    for k, v in mult.items():
        c = np.where(cov == k, c * v, c)
    river = acc > W["river_min"]
    town = np.zeros((GH, GW), bool)
    for s in W["sites"]:
        if s["kind"] in ("town", "city", "capital", "port", "fort", "post", "fortress"):
            town |= np.hypot(X - s["x"], Y - s["y"]) < 9
    rc = 2.0 + 2.2 * np.log1p(acc / W["river_min"])
    c = np.where(river & ~town, c + rc, c)
    c = np.where(river & town, c + 0.3, c)
    c = np.where(W["dead"] & ~W["sunken"] & ~W["ash"] & W["land"], c * 2.5, c)
    blocked = ~W["land"] | W["lake"]
    c = np.where(blocked, np.inf, c)
    W["in_pass"] = in_pass
    return c


def _graph(c):
    rows, cols, vals = [], [], []
    idx = np.arange(GH * GW).reshape(GH, GW)
    for dy, dx in N8:
        a = idx[max(0, -dy):GH - max(0, dy), max(0, -dx):GW - max(0, dx)]
        b = idx[max(0, dy):GH - max(0, -dy) + (0 if dy <= 0 else 0), max(0, dx):GW - max(0, -dx)]
        b = idx[max(0, dy):GH + min(0, dy), max(0, dx):GW + min(0, dx)]
        ca, cb = c.ravel()[a.ravel()], c.ravel()[b.ravel()]
        w = 0.5 * (ca + cb) * math.hypot(dy, dx) * CELL
        ok = np.isfinite(w)
        rows.append(a.ravel()[ok]); cols.append(b.ravel()[ok]); vals.append(w[ok])
    return csr_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), shape=(GH * GW, GH * GW))


def _cell(s):
    return int(min(GH - 1, (s["y"] - T.Y0) // CELL)) * GW + int(min(GW - 1, (s["x"] - T.X0) // CELL))


def _path(pred, src, dst):
    out = [dst]
    while out[-1] != src and out[-1] >= 0:
        out.append(pred[out[-1]])
    return out[::-1] if out[-1] == src else None


def roads(W):
    sites = W["sites"]
    c = cost_field(W)
    roads = []
    road_mask = np.zeros(GH * GW, bool)
    nodes = [s for s in sites if s["kind"] in ("capital", "city", "port", "fort", "post", "fortress")]
    for s in sites:
        s["cell"] = _cell(s)
        # A site on a lake or the sea's edge: step to the nearest passable cell.
        if not np.isfinite(c.flat[s["cell"]]):
            y0, x0 = divmod(s["cell"], GW)
            best = None
            for r_ in range(1, 6):
                for yy in range(y0 - r_, y0 + r_ + 1):
                    for xx in range(x0 - r_, x0 + r_ + 1):
                        if 0 <= yy < GH and 0 <= xx < GW and np.isfinite(c[yy, xx]):
                            best = yy * GW + xx
                            break
                    if best: break
                if best: break
            s["cell"] = best if best is not None else s["cell"]

    def build(a_cell, b_cells, cls):
        nonlocal c
        G = _graph(np.where(road_mask.reshape(GH, GW), c * 0.35, c))
        dist, pred = dijkstra(G, indices=a_cell, return_predecessors=True)
        tgt = min(b_cells, key=lambda b: dist[b])
        if not np.isfinite(dist[tgt]):
            return None
        p = _path(pred, a_cell, tgt)
        if p:
            road_mask[p] = True
            roads.append(dict(cls=cls, cells=p))
        return p

    # Highways: a minimum spanning tree over the cities, ports, forts and the March's strongholds,
    # by travel cost, plus each node's nearest other node (a few loops, as real networks have).
    G = _graph(c)
    cells = [s["cell"] for s in nodes]
    D = dijkstra(G, indices=cells)
    Dn = D[:, cells]
    n = len(nodes)
    inT = [0]
    edges = []
    best = Dn[0].copy()
    frm = np.zeros(n, int)
    while len(inT) < n:
        best_masked = np.where(np.isin(np.arange(n), inT), np.inf, best)
        j = int(np.argmin(best_masked))
        if not np.isfinite(best_masked[j]):
            break
        edges.append((frm[j], j))
        inT.append(j)
        upd = Dn[j] < best
        best[upd] = Dn[j][upd]
        frm[upd] = j
    for i in range(n):
        d = Dn[i].copy(); d[i] = np.inf
        j = int(np.argmin(d))
        if (i, j) not in edges and (j, i) not in edges and np.isfinite(d[j]) and d[j] < 1.6 * np.median(Dn[np.isfinite(Dn)]):
            edges.append((i, j))
    edges.sort(key=lambda e: Dn[e[0], e[1]])
    for i, j in edges:
        if not np.isfinite(Dn[i, j]):
            continue
        # The passes: no highway crosses the Teeth except through one.
        build(nodes[i]["cell"], [nodes[j]["cell"]], "highway")
    # Each pass: fort, saddle and the Tally's post on one road.
    for k in range(3):
        f = [s for s in sites if s["kind"] == "fort"][k]
        p = [s for s in sites if s["kind"] == "post"][k] if len([s for s in sites if s["kind"] == "post"]) > k else None
        if p:
            build(f["cell"], [p["cell"]], "pass")
    # Towns join the nearest road.
    for s in sorted([s for s in sites if s["kind"] in ("town", "village")], key=lambda s: s["kind"] != "town"):
        rc = np.flatnonzero(road_mask)
        if len(rc) == 0:
            continue
        build(s["cell"], list(rc[::3]) if len(rc) > 3000 else list(rc), "road" if s["kind"] == "town" else "track")
    W["roads"] = roads
    W["road_mask"] = road_mask.reshape(GH, GW)
    crossings(W)


def crossings(W):
    """Where a road meets a river: a bridge at a town, a ford in the country."""
    river = (W["acc"] > W["river_min"]).ravel()
    towns = [s for s in W["sites"] if s["kind"] in ("town", "city", "capital", "port", "fort", "post", "fortress")]
    out = []
    for r in W["roads"]:
        p = r["cells"]
        k = 0
        while k < len(p):
            if river[p[k]]:
                j = k
                while j + 1 < len(p) and river[p[j + 1]]:
                    j += 1
                m = p[(k + j) // 2]
                y, x = divmod(m, GW)
                cx, cy = X[y, x], Y[y, x]
                if not any(math.hypot(o["x"] - cx, o["y"] - cy) < 10 for o in out):
                    near = any(math.hypot(s["x"] - cx, s["y"] - cy) < 14 for s in towns)
                    out.append(dict(kind="bridge" if near else "ford", x=float(cx), y=float(cy), size=float(W["acc"].flat[m])))
                k = j + 1
            else:
                k += 1
    W["crossings"] = out


def sea_lanes(W):
    """Ports trade with ports: the shortest sailing routes, each port to its two nearest."""
    sea = W["sea"]
    c = np.where(sea, 1.0, np.inf)
    # Keep lanes off the shore a little.
    near_land = ndimage.binary_dilation(~sea, iterations=2)
    c = np.where(sea & near_land, 2.5, c)
    ports = [s for s in W["sites"] if s.get("port")]
    cells = []
    for s in ports:
        y0, x0 = divmod(_cell(s), GW)
        best, bd = None, 1e9
        for yy in range(max(0, y0 - 6), min(GH, y0 + 7)):
            for xx in range(max(0, x0 - 6), min(GW, x0 + 7)):
                if sea[yy, xx]:
                    d = (yy - y0) ** 2 + (xx - x0) ** 2
                    if d < bd:
                        best, bd = yy * GW + xx, d
        cells.append(best)
    G = _graph(c)
    lanes = []
    ok = [i for i, cc in enumerate(cells) if cc is not None]
    D, pred = dijkstra(G, indices=[cells[i] for i in ok], return_predecessors=True)
    done = set()
    for a_i, i in enumerate(ok):
        d = [(D[a_i][cells[j]], j) for j in ok if j != i]
        d.sort()
        for dist, j in d[:2]:
            if np.isfinite(dist) and (min(i, j), max(i, j)) not in done:
                done.add((min(i, j), max(i, j)))
                p = _path(pred[a_i], cells[i], cells[j])
                if p:
                    lanes.append(p)
    W["lanes"] = lanes

"""Draws the world as a period map: parchment, inked coasts with ripple lines, hand-drawn
mountains, hills, woods, marsh and desert, the Rift as an inked abyss, rivers that swell
towards their mouths, roads with their bridges and fords, sea lanes, and names in each
people's style. Drawn at 2x and reduced, so lines are clean.
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage
import terrain as T
from terrain import GW, GH, CELL
import people as P

SS = 2                      # drawing scale: px per km while drawing
PAD = 70                    # frame margin (final px)
FONT_DIR = "/usr/share/fonts/truetype"
SERIF = os.path.join(FONT_DIR, "crosextra/Caladea-Regular.ttf")
SERIF_B = os.path.join(FONT_DIR, "crosextra/Caladea-Bold.ttf")
SERIF_I = os.path.join(FONT_DIR, "crosextra/Caladea-Italic.ttf")
SERIF_BI = os.path.join(FONT_DIR, "crosextra/Caladea-BoldItalic.ttf")

PARCH = np.array([233, 220, 188], float)
INK = (52, 38, 28)
INK_SOFT = (52, 38, 28, 150)
SEA = np.array([190, 203, 194], float)
RIVER = (64, 84, 112)
ROAD = (128, 52, 36)
RED = (140, 40, 32)


OXP, OYP = -T.X0, -T.Y0      # km from the canvas's corner to the known world's origin


class ShiftDraw:
    """ImageDraw in story coordinates (km x SS from the known world's origin): every shape's
    coordinates are moved onto the bigger canvas, which also shows the lands round it."""

    def __init__(self, im):
        self.d = ImageDraw.Draw(im, "RGBA")
        self.ox, self.oy = OXP * SS, OYP * SS

    def _sh(self, xy):
        if isinstance(xy, (list, tuple)) and xy and isinstance(xy[0], (list, tuple)):
            return [(p[0] + self.ox, p[1] + self.oy) for p in xy]
        if isinstance(xy, (list, tuple)) and len(xy) == 4 and not isinstance(xy[0], (list, tuple)):
            return (xy[0] + self.ox, xy[1] + self.oy, xy[2] + self.ox, xy[3] + self.oy)
        if isinstance(xy, (list, tuple)) and len(xy) == 2:
            return (xy[0] + self.ox, xy[1] + self.oy)
        return xy

    def __getattr__(self, name):
        fn = getattr(self.d, name)
        if name in ("textlength", "textbbox"):
            return fn
        def call(xy, *a, **k):
            return fn(self._sh(xy), *a, **k)
        return call


def font(path, size):
    return ImageFont.truetype(path, int(size * SS))


def up(a, order=1):
    """A coarse field at drawing resolution."""
    z = CELL * SS
    return ndimage.zoom(a.astype(float), z, order=order)[:int(T.H_KM * SS), :int(T.W_KM * SS)]


def fine_noise(seed, scale_px, shape):
    r = np.random.default_rng(seed)
    g = r.standard_normal((shape[0] // scale_px + 3, shape[1] // scale_px + 3))
    return ndimage.zoom(g, scale_px, order=3)[:shape[0], :shape[1]]


def chaikin(pts, n=2):
    for _ in range(n):
        if len(pts) < 3:
            return pts
        out = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            out.append((0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]))
            out.append((0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1]))
        out.append(pts[-1])
        pts = out
    return pts


def cxy(i):
    """A grid cell's centre in story px."""
    y, x = divmod(int(i), GW)
    return (((x + 0.5) * CELL + T.X0) * SS, ((y + 0.5) * CELL + T.Y0) * SS)


class Map:
    def __init__(self, W):
        self.W = W
        self.w, self.h = int(T.W_KM * SS), int(T.H_KM * SS)
        self.boxes = []

    # --- masks at drawing resolution -----------------------------------------------------
    def masks(self):
        W = self.W
        n = fine_noise(500, 10 * SS, (self.h, self.w)) * 2.2 + fine_noise(501, 3 * SS, (self.h, self.w)) * 0.8
        lf = up(W["land_field"], 3) + n
        # Keep the coarse grid's verdict where it matters (designed coasts), the noise for crinkle.
        coarse_sea = up(W["sea"].astype(float), 1) > 0.5
        sea = (lf < 0) | (coarse_sea & (lf < 6))
        sea &= up(W["sea"].astype(float), 1) > 0.15
        yy, xx = np.mgrid[0:self.h, 0:self.w]
        X = (xx + 0.5) / SS + T.X0
        Y = (yy + 0.5) / SS + T.Y0
        rc, rh = T.rift_cx(Y), T.rift_hw(Y)
        span = (Y > T.RIFT_Y0) & (Y < T.RIFT_Y1)
        jag = fine_noise(502, 14 * SS, (self.h, self.w)) * 4.0 + fine_noise(503, 5 * SS, (self.h, self.w)) * 1.2
        rift, rift_d, pillar = T.rift_mask(X, Y, jag)
        self.pillar = pillar
        # The far side: what can be seen of it from the rim, fading to mist further east.
        far_rim = rc + np.where(span, rh, 0)
        beyond = (X > far_rim - 4) & ~rift
        fog_e = np.clip((X - far_rim - 70) / 190.0, 0, 1) ** 1.3
        fog_n = np.clip((T.ice_edge(X) - 190 - Y) / 120.0, 0, 1)
        fog_s = np.clip((Y - 2330) / 90.0, 0, 1)
        fog_w = np.clip((-380 - X) / 220.0, 0, 1) * 0.8
        self.fog = np.maximum.reduce([fog_e * beyond, fog_n, fog_s, fog_w])
        lake = (ndimage.gaussian_filter(up(W["lake"].astype(float), 1), 1.5 * SS) + n * 0.03) > 0.5
        salt = (ndimage.gaussian_filter(up(W["salt"].astype(float), 1), 2 * SS) + n * 0.04) > 0.5
        self.sea, self.rift, self.beyond, self.lake, self.salt = sea & ~rift, rift, beyond & ~rift, lake & ~sea & ~rift, salt
        self.land = ~self.sea & ~self.rift & ~self.lake
        self.X, self.Y = X, Y

    # --- paper, washes, relief ----------------------------------------------------------
    def paper(self):
        h, w = self.h, self.w
        mott = fine_noise(510, 120 * SS, (h, w)) * 7 + fine_noise(511, 30 * SS, (h, w)) * 4
        grain = np.random.default_rng(512).normal(0, 3.0, (h, w))
        img = PARCH[None, None, :] + (mott + grain)[..., None] * np.array([1.0, 0.95, 0.8])
        # Stains of age.
        r = np.random.default_rng(513)
        for _ in range(9):
            cx, cy, rad = r.uniform(0, w), r.uniform(0, h), r.uniform(60, 220) * SS
            d = np.hypot(np.arange(w)[None, :] - cx, np.arange(h)[:, None] - cy)
            ring = np.exp(-((d - rad) / (6 * SS)) ** 2) * 7 + np.exp(-(d / rad) ** 2) * 4
            img -= ring[..., None] * np.array([0.6, 0.8, 1.2])
        self.img = img

    def washes(self):
        W = self.W
        cov = W["cover"]
        cols = {"ice": (240, 242, 240), "tundra": (212, 210, 186), "hamada": (198, 176, 140), "dunes": (238, 208, 150), "grass": (222, 214, 172), "forest": (168, 178, 128), "pine": (150, 164, 128), "steppe": (226, 208, 158),
                "heath": (205, 180, 150), "desert": (236, 210, 156), "hills": (214, 196, 156), "mountain": (204, 188, 160),
                "snow": (242, 238, 228), "marsh": (186, 194, 160), "salt": (244, 240, 228), "ash": (150, 138, 128),
                "sunken": (176, 152, 136)}
        rgb = np.zeros((GH, GW, 3))
        for k, v in cols.items():
            rgb[cov == k] = v
        known = np.isin(cov, list(cols))
        rgb[~known] = PARCH
        big = np.stack([ndimage.gaussian_filter(up(rgb[..., c], 1), 7 * SS) for c in range(3)], -1)
        a = 0.55
        land = self.land[..., None]
        self.img = np.where(land, self.img * (1 - a) + big * a, self.img)
        # Hill-shading: light from the north-west, gentle.
        hh = ndimage.gaussian_filter(up(np.maximum(W["h"], 0), 3), 3 * SS)
        gy, gx = np.gradient(hh)
        shade = -(gx * 0.7 + gy * 0.7) / (SS * 1.0)
        shade = np.clip(shade / 60.0, -0.35, 0.35)
        self.img = np.where(land, self.img * (1 + shade[..., None]), self.img)
        # Sea: a pale wash, a little deeper offshore; ripple lines along every coast.
        dist = ndimage.distance_transform_edt(self.sea) / SS                    # km from the shore
        seawash = SEA[None, None, :] - np.clip(dist / 140.0, 0, 1)[..., None] * np.array([18, 14, 6])
        self.img = np.where(self.sea[..., None], self.img * 0.45 + seawash * 0.55, self.img)
        for k, d0 in enumerate((3.0, 7.0, 12.5, 19.0)):
            line = self.sea & (np.abs(dist - d0) < 0.45 + 0.06 * k)
            a = 0.42 - 0.08 * k
            self.img = np.where(line[..., None], self.img * (1 - a) + np.array(INK) * a, self.img)
        # Lakes and the salt crust.
        self.img = np.where(self.lake[..., None], self.img * 0.35 + SEA * 0.65, self.img)
        self.img = np.where(self.salt[..., None] & self.land[..., None], self.img * 0.5 + np.array([246, 243, 234]) * 0.5, self.img)
        # The Rift: an inked abyss, blackest at its heart.
        rc = T.rift_cx(self.Y)
        rh = T.rift_hw(self.Y)
        depth = np.clip(1 - np.abs(self.X - rc) / np.maximum(rh, 1), 0, 1)
        dark = np.array([46, 36, 32]) * (1 - 0.6 * depth[..., None])
        self.img = np.where(self.rift[..., None], dark, self.img)
        # The Wardstone, standing in the abyss: a pale tableland with sheer sides.
        self.img = np.where(self.pillar[..., None], np.array([196, 178, 150]), self.img)
        # Coastlines in ink.
        edge = self.sea & ndimage.binary_dilation(~self.sea & ~self.rift, iterations=1)
        edge |= self.lake & ndimage.binary_dilation(~self.lake, iterations=1)
        self.img = np.where(edge[..., None], self.img * 0.25 + np.array(INK) * 0.75, self.img)
        rim = self.rift & ndimage.binary_dilation(~self.rift & ~self.pillar, iterations=2)
        self.img = np.where(rim[..., None], np.array([30, 22, 18]), self.img)

    def mist(self):
        """The unknown east: everything past the Rift's far rim fades into a pale mist, laid over
        whatever is drawn there."""
        fog = self.fog
        h, w = fog.shape
        tex = fine_noise(520, 60 * SS, (h, w)) * 6 + fine_noise(521, 20 * SS, (h, w)) * 3
        rgb = np.clip(PARCH[None, None, :] + 8 + tex[..., None], 0, 255)
        a = np.clip(fog * 0.92, 0, 1)
        layer = np.dstack([rgb, a[..., None] * 255]).astype(np.uint8)
        self.im.alpha_composite(Image.fromarray(layer, "RGBA"))
        self.d = ShiftDraw(self.im)

    def to_image(self):
        self.im = Image.fromarray(np.clip(self.img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
        self.d = ShiftDraw(self.im)

    # --- glyphs ----------------------------------------------------------------------------
    def sample(self, mask, spacing, seed, jitter=0.45):
        """Jittered-grid points (in drawing px) where `mask` (coarse grid) is true."""
        r = np.random.default_rng(seed)
        sp = spacing * SS
        pts = []
        for y in np.arange(sp / 2, self.h, sp):
            for x in np.arange(sp / 2, self.w, sp):
                px = x + r.uniform(-jitter, jitter) * sp
                py = y + r.uniform(-jitter, jitter) * sp
                gx, gy = int(px / SS / CELL), int(py / SS / CELL)
                if 0 <= gx < GW and 0 <= gy < GH and mask[gy, gx]:
                    ix, iy = int(px), int(py)
                    if 0 <= ix < self.w and 0 <= iy < self.h and self.land[iy, ix]:
                        pts.append((px - OXP * SS, py - OYP * SS))
        return pts

    def keep_clear(self):
        """Where glyphs shouldn't go: round settlements and along roads and big rivers."""
        W = self.W
        m = np.zeros((GH, GW), bool)
        for s in W["sites"]:
            if s["kind"] not in ("pass",):
                y, x = int((s["y"] - T.Y0) / CELL), int((s["x"] - T.X0) / CELL)
                m[max(0, y - 2):y + 3, max(0, x - 2):x + 3] = True
        m |= ndimage.binary_dilation(W["road_mask"], iterations=1)
        m |= W["acc"] > W["river_min"] * 6
        self.clear = m

    def mountains(self):
        W = self.W
        h = W["h"]
        mask = (h > 1500) & (W["land"] | W["beyond"]) & ~self.clear_strict()
        pts = self.sample(mask, 16, 600, 0.4)
        pts.sort(key=lambda p: p[1])
        r = np.random.default_rng(601)
        for (x, y) in pts:
            gx, gy = int((x / SS - T.X0) / CELL), int((y / SS - T.Y0) / CELL)
            e = h[gy, gx]
            ht = (8 + 30 * np.clip((e - 1500) / 4500, 0, 1) ** 0.8) * SS * r.uniform(0.8, 1.25)
            wd = ht * r.uniform(1.15, 1.5)
            px = x + r.uniform(-0.15, 0.15) * wd
            left = (x - wd / 2, y)
            right = (x + wd / 2, y)
            apex = (px, y - ht)
            # A ridge with a shoulder on one side.
            sh = (px + wd * r.uniform(0.12, 0.25), y - ht * r.uniform(0.45, 0.6))
            body = [left, apex, sh, right]
            self.d.polygon(body, fill=(228, 214, 184, 255))
            # The shadowed east face, hatched.
            self.d.polygon([apex, sh, right, (px + wd * 0.05, y)], fill=(150, 128, 102, 230))
            for k in range(1, 5):
                t = k / 5
                a = (apex[0] + (right[0] - apex[0]) * t, apex[1] + (right[1] - apex[1]) * t)
                b = (apex[0] + (px + wd * 0.05 - apex[0]) * t, apex[1] + (y - apex[1]) * t)
                self.d.line([a, b], fill=(70, 52, 40, 120), width=max(1, SS // 2))
            if e > 4200:
                cap = [apex, (apex[0] - wd * 0.14, apex[1] + ht * 0.28), (apex[0] + wd * 0.04, apex[1] + ht * 0.2),
                       (apex[0] + wd * 0.13, apex[1] + ht * 0.3)]
                self.d.polygon(cap, fill=(250, 248, 242, 255))
            self.d.line([left, apex, sh, right], fill=INK + (255,), width=max(1, int(1.1 * SS)), joint="curve")

    def clear_strict(self):
        W = self.W
        m = np.zeros((GH, GW), bool)
        for s in W["sites"]:
            if s["kind"] in ("fort", "post", "village", "ruin", "pass", "fortress"):
                y, x = int((s["y"] - T.Y0) / CELL), int((s["x"] - T.X0) / CELL)
                m[max(0, y - 2):y + 3, max(0, x - 3):x + 4] = True
        m |= ndimage.binary_dilation(W["road_mask"], iterations=1)
        return m

    def hills(self):
        W = self.W
        h, cov = W["h"], W["cover"]
        mask = (((h > 650) & (h <= 1750) & (W["slope"] > 14)) | (cov == "hills")) & W["land"] & ~self.clear
        pts = self.sample(mask, 13, 610, 0.45)
        pts.sort(key=lambda p: p[1])
        r = np.random.default_rng(611)
        for (x, y) in pts:
            w = r.uniform(7, 11) * SS
            hh = w * r.uniform(0.35, 0.5)
            box = (x - w / 2, y - hh, x + w / 2, y + hh)
            self.d.chord(box, 180, 360, fill=(230, 218, 188, 255))
            self.d.arc(box, 180, 360, fill=INK + (230,), width=max(1, SS))
            self.d.arc((x - w * 0.05, y - hh * 0.75, x + w / 2, y + hh * 0.7), 250, 340, fill=INK + (120,), width=max(1, SS // 2))

    def trees(self):
        W = self.W
        cov = W["cover"]
        r = np.random.default_rng(620)
        decid = (cov == "forest") & ~self.clear & (W["h"] < 1800)
        pts = self.sample(decid, 8.5, 621, 0.5)
        pts += [(x, y) for (x, y) in self.sample((cov == "pine") & ~self.clear, 8.0, 622, 0.5)]
        pts.sort(key=lambda p: p[1])
        for (x, y) in pts:
            gx, gy = int((x / SS - T.X0) / CELL), int((y / SS - T.Y0) / CELL)
            if r.random() < 0.25:
                continue
            if cov[gy, gx] == "pine":
                ht = r.uniform(5.5, 8) * SS
                wd = ht * 0.62
                self.d.polygon([(x, y - ht), (x - wd / 2, y), (x + wd / 2, y)], fill=(118, 136, 102, 255), outline=INK + (210,))
                self.d.line([(x, y), (x, y + 1.6 * SS)], fill=INK + (200,), width=max(1, SS // 2))
            else:
                rr = r.uniform(2.4, 3.4) * SS
                self.d.line([(x, y), (x, y + 2.2 * SS)], fill=INK + (200,), width=max(1, SS // 2))
                self.d.ellipse((x - rr, y - 2 * rr, x + rr, y), fill=(150, 160, 104, 255), outline=INK + (210,), width=max(1, SS // 2))
                self.d.chord((x - rr, y - 2 * rr, x + rr, y), 300, 120, fill=(118, 126, 82, 160))

    def ground(self):
        """Marsh tufts, desert stipple and dunes, steppe grass, salt crust, ash and scars."""
        W = self.W
        cov = W["cover"]
        r = np.random.default_rng(630)
        for (x, y) in self.sample((cov == "marsh") & ~self.clear, 9, 631):
            self.d.line([(x - 3 * SS, y), (x + 3 * SS, y)], fill=RIVER + (170,), width=max(1, SS // 2))
            for dx in (-1.6, 0, 1.6):
                self.d.line([(x + dx * SS, y), (x + dx * 1.4 * SS, y - 3.2 * SS)], fill=(60, 80, 60, 200), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "desert") & ~self.clear, 7, 632, 0.5):
            if r.random() < 0.18:
                w = r.uniform(8, 14) * SS
                self.d.arc((x - w / 2, y - w * 0.22, x + w / 2, y + w * 0.22), 200, 340, fill=(150, 112, 70, 170), width=max(1, SS // 2))
            else:
                self.d.ellipse((x - 0.5 * SS, y - 0.5 * SS, x + 0.5 * SS, y + 0.5 * SS), fill=(150, 112, 70, 150))
        for (x, y) in self.sample(np.isin(cov, ["steppe", "heath"]) & ~self.clear, 14, 633, 0.5):
            for dx in (-1.2, 0, 1.2):
                self.d.line([(x + dx * SS, y), (x + dx * 1.6 * SS, y - 2.4 * SS)], fill=(110, 96, 60, 150), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "ice"), 11, 638, 0.5):
            # The ice sheet: crevasse strokes and pressure ridges.
            w = r.uniform(5, 10) * SS
            a = r.uniform(-0.4, 0.4)
            self.d.line([(x - w / 2, y - a * w), (x + w / 2, y + a * w)], fill=(120, 140, 160, 150), width=max(1, SS // 2))
            if r.random() < 0.3:
                self.d.line([(x - w / 3, y + 3 * SS), (x + w / 3, y + 3 * SS + a * w)], fill=(150, 165, 180, 120), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "tundra"), 13, 639, 0.5):
            for dx in (-1.0, 0.0, 1.0):
                self.d.line([(x + dx * SS, y), (x + dx * 1.3 * SS, y - 1.8 * SS)], fill=(100, 104, 86, 140), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "hamada"), 6, 640, 0.5):
            # Black gravel plains: a scatter of dark stones.
            rr = r.uniform(0.5, 1.0) * SS
            self.d.ellipse((x - rr, y - rr, x + rr, y + rr), fill=(70, 56, 46, 170))
        for (x, y) in self.sample((cov == "dunes"), 6, 637, 0.45):
            # The sand sea: crescent dunes.
            w = r.uniform(6, 10) * SS
            self.d.arc((x - w / 2, y - w * 0.35, x + w / 2, y + w * 0.35), 200, 340, fill=(140, 98, 54, 200), width=max(1, SS // 2 + 1))
            self.d.arc((x - w * 0.3, y - w * 0.15, x + w * 0.5, y + w * 0.4), 250, 330, fill=(120, 84, 46, 130), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "salt"), 9, 634, 0.5):
            # The crust cracked into plates.
            pts = [(x, y)]
            for _ in range(4):
                pts.append((pts[-1][0] + r.uniform(-4, 4) * SS, pts[-1][1] + r.uniform(-4, 4) * SS))
            self.d.line(pts, fill=(160, 146, 128, 150), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "ash"), 6, 635, 0.5):
            self.d.ellipse((x - 0.7 * SS, y - 0.7 * SS, x + 0.7 * SS, y + 0.7 * SS), fill=(40, 32, 30, 190))
            if r.random() < 0.15:
                self.d.line([(x, y), (x + 1.5 * SS, y - 4 * SS)], fill=(40, 32, 30, 200), width=max(1, SS // 2))
        for (x, y) in self.sample((cov == "sunken"), 8, 636, 0.5):
            pts = [(x, y)]
            for _ in range(3):
                pts.append((pts[-1][0] + r.uniform(-3, 3) * SS, pts[-1][1] + r.uniform(1, 3) * SS))
            self.d.line(pts, fill=(70, 50, 44, 170), width=max(1, SS // 2))

    def fields(self):
        """Cultivated land: strip fields round the settlements, thickest on the best land.
        Farm towns feed the cities; the plain round Velegrad is one great field."""
        W = self.W
        fert = W["fert"]
        near = np.zeros((GH, GW))
        for s in W["sites"]:
            if s["kind"] in ("town", "city", "capital", "port", "village", "fort"):
                reach = {"capital": 70, "city": 55, "port": 45, "town": 34, "village": 12, "fort": 18}[s["kind"]]
                d = np.hypot(T.X - s["x"], T.Y - s["y"])
                near = np.maximum(near, np.clip(1 - d / reach, 0, 1))
        want = fert * (0.45 + 1.2 * near) * ~W["dead"]
        r = np.random.default_rng(660)
        mask = (want > 0.14) & ~self.clear & np.isin(W["cover"], ["grass", "steppe", "forest", "marsh", "desert", "heath"])
        for (x, y) in self.sample(mask, 6.5, 661, 0.4):
            gx, gy = int((x / SS - T.X0) / CELL), int((y / SS - T.Y0) / CELL)
            if r.random() > min(1.0, want[gy, gx] * 2.2):
                continue
            w, hh = r.uniform(4, 7) * SS, r.uniform(2.5, 4.5) * SS
            ang = (math.pi / 2 if r.random() < 0.5 else 0.0) + r.uniform(-0.3, 0.3)
            ca, sa = math.cos(ang), math.sin(ang)
            corners = [(-w / 2, -hh / 2), (w / 2, -hh / 2), (w / 2, hh / 2), (-w / 2, hh / 2)]
            poly = [(x + cx * ca - cy * sa, y + cx * sa + cy * ca) for cx, cy in corners]
            tone = [(206, 184, 120, 200), (186, 188, 120, 200), (216, 198, 146, 200), (196, 170, 112, 200)][int(r.integers(4))]
            self.d.polygon(poly, fill=tone)
            # Furrows.
            for k in (-0.25, 0.0, 0.25):
                a = (x + (-w / 2) * ca - (k * hh) * sa, y + (-w / 2) * sa + (k * hh) * ca)
                b = (x + (w / 2) * ca - (k * hh) * sa, y + (w / 2) * sa + (k * hh) * ca)
                self.d.line([a, b], fill=(128, 100, 60, 150), width=1)

    def rift_edges(self):
        """The Rift's walls: cliff hachures running down from the rim as drawn, pale where the
        light catches the rock and fading into the dark."""
        r = np.random.default_rng(640)
        rows = np.nonzero(self.rift.any(axis=1))[0]
        for py in rows[::int(4 * SS)]:
            xs = np.nonzero(self.rift[py])[0]
            if len(xs) < 4:
                continue
            for side, x0 in ((-1, xs[0]), (1, xs[-1])):
                L = r.uniform(4, 11) * SS * (1.3 if side < 0 else 0.9)
                col = (150, 124, 104, 210) if side < 0 else (96, 78, 66, 200)     # the west wall faces the light
                sx, sy = x0 - OXP * SS, py - OYP * SS
                self.d.line([(sx, sy), (sx - side * L, sy + r.uniform(1, 3) * SS)], fill=col, width=max(1, SS // 2 + 1))

    # --- water -------------------------------------------------------------------------------
    def rivers(self):
        W = self.W
        acc, down = W["acc"], W["down"]
        R = W["river_min"]
        land = W["land"] & ~W["lake"]
        riv = (acc > R) & (W["land"] | W["beyond"]) & ~W["salt"] & ~W["rift"]
        flat = riv.ravel()
        has_up = np.zeros(GH * GW, bool)
        src = np.flatnonzero(flat & (down >= 0))
        has_up[down[src][flat[down[src]]]] = True
        starts = np.flatnonzero(flat & ~has_up)
        seen = np.zeros(GH * GW, bool)
        lines = []
        for s in starts:
            path = [s]
            i = s
            while True:
                seen[i] = True
                j = down[i]
                if j < 0:
                    break
                path.append(j)
                if seen[j] or not flat[j]:
                    break
                i = j
            lines.append(path)
        lmask = up(W["land"].astype(float) * (~W["lake"]).astype(float), 1)
        river_layer = Image.new("RGBA", self.im.size, (0, 0, 0, 0))
        rd = ShiftDraw(river_layer)
        for path in lines:
            pts = [cxy(i) for i in path]
            sm = chaikin(pts, 2)
            ws = [acc.flat[path[min(len(path) - 1, k // 4)]] for k in range(len(sm))]
            k = 0
            while k < len(sm) - 1:
                w = 0.45 + 0.42 * math.log1p(ws[k] / R)
                wpx = max(1, int(round(w * SS)))
                j = k
                while j + 1 < len(sm) and max(1, int(round((0.45 + 0.42 * math.log1p(ws[j + 1] / R)) * SS))) == wpx:
                    j += 1
                rd.line(sm[k:j + 2], fill=RIVER + (255,), width=wpx, joint="curve")
                k = j + 1
        # Rivers stop at the shore (the sea and the Rift take them).
        land_px = self.land | ndimage.binary_dilation(self.land, iterations=2 * SS)
        a = np.array(river_layer)
        a[..., 3] = np.where(land_px & ~self.lake & ~self.salt, a[..., 3], 0)
        self.river_px = a[..., 3] > 0
        self.im.alpha_composite(Image.fromarray(a))
        self.d = ShiftDraw(self.im)
        self.river_lines = lines

    def delta(self):
        """The Vela's delta: distributaries fanning to the sea, and lagoons behind sand bars,
        where the Saltmarch's cities stand."""
        W = self.W
        ser = [s for s in W["sites"] if s["name"] == "Serravela"][0]
        mx, my = ser["x"], ser["y"]
        r = np.random.default_rng(650)
        for k, ang in enumerate((-0.9, -0.35, 0.3, 0.85)):
            pts = [(mx, my - 34)]
            for t in range(1, 6):
                pts.append((mx + math.sin(ang) * 6 * t + r.uniform(-2, 2), my - 34 + 8 * t))
            self.d.line([(x * SS, y * SS) for x, y in chaikin(pts, 2)], fill=RIVER + (230,), width=max(1, SS), joint="curve")
        # Lagoons along the shore either side of the mouth.
        for (dx, w, hgt) in ((-70, 46, 9), (-28, 22, 7), (38, 30, 8), (85, 40, 9)):
            cx, cy = mx + dx, my - 4 + r.uniform(-3, 3)
            gx, gy = int(cx * SS), int(cy * SS)
            box = ((cx - w / 2) * SS, (cy - hgt / 2) * SS, (cx + w / 2) * SS, (cy + hgt / 2) * SS)
            self.d.ellipse(box, fill=(176, 196, 190, 255), outline=INK + (200,), width=max(1, SS // 2))
            self.d.line([((cx - w / 2) * SS, (cy + hgt / 2 + 1.5) * SS), ((cx + w / 2) * SS, (cy + hgt / 2 + 1.5) * SS)],
                        fill=(150, 120, 80, 200), width=max(1, SS // 2))

    # --- people --------------------------------------------------------------------------------
    def road_lines(self):
        W = self.W
        styles = {"highway": (ROAD + (235,), 1.5, None), "pass": (ROAD + (235,), 1.5, (5, 3)),
                  "road": (ROAD + (200,), 1.0, (4, 3)), "track": (ROAD + (170,), 0.8, (1.5, 2.5))}
        drawn = set()
        for rd in sorted(W["roads"], key=lambda r: ["track", "road", "pass", "highway"].index(r["cls"])):
            col, wd, dash = styles[rd["cls"]]
            pts = chaikin([cxy(i) for i in rd["cells"]], 2)
            if dash is None:
                self.d.line(pts, fill=col, width=max(1, int(round(wd * SS))), joint="curve")
            else:
                self.dashed(pts, col, wd, dash)

    def dashed(self, pts, col, wd, dash):
        on, off = dash[0] * SS, dash[1] * SS
        acc, state, cur = 0.0, True, [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            seg = math.hypot(b[0] - a[0], b[1] - a[1])
            t = 0.0
            while seg - t > 1e-6:
                left = (on if state else off) - acc
                step = min(left, seg - t)
                t += step
                acc += step
                p = (a[0] + (b[0] - a[0]) * t / seg, a[1] + (b[1] - a[1]) * t / seg)
                if state:
                    cur.append(p)
                if acc >= (on if state else off) - 1e-6:
                    if state and len(cur) > 1:
                        self.d.line(cur, fill=col, width=max(1, int(round(wd * SS))))
                    state = not state
                    acc = 0.0
                    cur = [p]
        if state and len(cur) > 1:
            self.d.line(cur, fill=col, width=max(1, int(round(wd * SS))))

    def crossings(self):
        for c in self.W["crossings"]:
            x, y = c["x"] * SS, c["y"] * SS
            if c["kind"] == "bridge":
                for o in (-1.6, 1.6):
                    self.d.line([(x - 3 * SS, y + o * SS), (x + 3 * SS, y + o * SS)], fill=INK + (255,), width=max(1, SS // 2 + 1))
            else:
                for o in (-2.2, 0, 2.2):
                    self.d.ellipse((x + o * SS - 0.8 * SS, y - 0.8 * SS, x + o * SS + 0.8 * SS, y + 0.8 * SS), fill=(120, 96, 60, 255))

    def lanes(self):
        for p in self.W["lanes"]:
            pts = chaikin([cxy(i) for i in p[::2]], 3)
            self.dashed(pts, (70, 70, 90, 150), 0.7, (2, 4))

    def castle(self, x, y, s, dark=False):
        f = (60, 50, 46, 255) if dark else (226, 212, 180, 255)
        w = s
        self.d.rectangle((x - w, y - w * 0.9, x + w, y + w * 0.5), fill=f, outline=INK + (255,), width=max(1, SS))
        for k in (-1, 0, 1):
            self.d.rectangle((x + k * w * 0.66 - w * 0.22, y - w * 1.25, x + k * w * 0.66 + w * 0.22, y - w * 0.9), fill=f, outline=INK + (255,), width=max(1, SS // 2))
        self.d.rectangle((x - w * 0.25, y - w * 0.1, x + w * 0.25, y + w * 0.5), fill=INK + (255,))

    def anchor(self, x, y, s):
        c = INK + (255,)
        self.d.line([(x, y - s), (x, y + s)], fill=c, width=max(1, SS // 2 + 1))
        self.d.line([(x - s * 0.5, y - s * 0.55), (x + s * 0.5, y - s * 0.55)], fill=c, width=max(1, SS // 2 + 1))
        self.d.arc((x - s * 0.8, y, x + s * 0.8, y + s * 1.1), 0, 180, fill=c, width=max(1, SS // 2 + 1))
        self.d.ellipse((x - s * 0.22, y - s * 1.3, x + s * 0.22, y - s * 0.86), outline=c, width=max(1, SS // 2))

    def settlements(self):
        for s in self.W["sites"]:
            x, y = s["x"] * SS, s["y"] * SS
            k = s["kind"]
            if k == "capital":
                r = 5.5 * SS
                self.d.ellipse((x - r, y - r, x + r, y + r), fill=(236, 224, 196, 255), outline=INK + (255,), width=max(1, SS))
                self.d.ellipse((x - r * 0.55, y - r * 0.55, x + r * 0.55, y + r * 0.55), fill=RED + (255,))
                self.boxes.append((x - r, y - r, x + r, y + r))
            elif k in ("city",):
                r = 4.2 * SS
                self.d.ellipse((x - r, y - r, x + r, y + r), fill=(236, 224, 196, 255), outline=INK + (255,), width=max(1, SS))
                self.d.ellipse((x - r * 0.45, y - r * 0.45, x + r * 0.45, y + r * 0.45), fill=INK + (255,))
                self.boxes.append((x - r, y - r, x + r, y + r))
            elif k in ("port", "town"):
                r = (3.6 if k == "port" else 2.4) * SS
                self.d.ellipse((x - r, y - r, x + r, y + r), fill=INK + (255,), outline=INK + (255,))
                self.boxes.append((x - r, y - r, x + r, y + r))
            elif k == "village":
                self.d.rectangle((x - 1.2 * SS, y - 4 * SS, x + 1.2 * SS, y + 1 * SS), fill=(226, 212, 180, 255), outline=INK + (255,), width=max(1, SS // 2))
                self.d.polygon([(x - 1.8 * SS, y - 4 * SS), (x, y - 6 * SS), (x + 1.8 * SS, y - 4 * SS)], fill=INK + (255,))
                self.boxes.append((x - 2 * SS, y - 6 * SS, x + 2 * SS, y + SS))
            elif k == "fort":
                self.castle(x, y, 4.2 * SS)
                self.boxes.append((x - 5 * SS, y - 6 * SS, x + 5 * SS, y + 3 * SS))
            elif k == "post":
                self.castle(x, y, 3.0 * SS, dark=True)
                self.boxes.append((x - 4 * SS, y - 5 * SS, x + 4 * SS, y + 2 * SS))
            elif k == "fortress":
                self.castle(x - 4 * SS, y, 6.0 * SS, dark=True)
                self.boxes.append((x - 12 * SS, y - 9 * SS, x + 3 * SS, y + 4 * SS))
            elif k == "ruin":
                sz = (6 if s.get("big") else 4) * SS
                for (dx, dy, w, hh) in ((-0.8, 0, 0.7, 0.9), (0.1, -0.3, 0.5, 1.2), (0.8, 0.1, 0.6, 0.7)):
                    bx, by = x + dx * sz, y + dy * sz
                    self.d.line([(bx - w * sz / 2, by), (bx - w * sz / 2, by - hh * sz), (bx, by - hh * sz * 0.7), (bx + w * sz / 2, by - hh * sz),
                                 (bx + w * sz / 2, by)], fill=INK + (255,), width=max(1, SS // 2 + 1))
                self.boxes.append((x - sz * 1.4, y - sz * 1.4, x + sz * 1.4, y + sz * 0.4))
            elif k == "pass":
                for o in (-1, 1):
                    self.d.arc((x + o * 3 * SS - 3 * SS, y - 4 * SS, x + o * 3 * SS + 3 * SS, y + 4 * SS), 90 + o * 90 - 90 if o > 0 else 270, 90 if o > 0 else 90,
                               fill=INK + (255,), width=max(1, SS))
            if s.get("port") and k != "fortress":
                self.anchor(x + 7 * SS, y + 1 * SS, 3.2 * SS)

    # --- labels --------------------------------------------------------------------------------
    def free(self, box, pad=2):
        x0, y0, x1, y1 = box
        if x0 < (T.X0 + 6) * SS or y0 < (T.Y0 + 6) * SS or x1 > (T.X0 + T.W_KM - 6) * SS or y1 > (T.Y0 + T.H_KM - 6) * SS:
            return False
        for b in self.boxes:
            if not (x1 + pad < b[0] or x0 - pad > b[2] or y1 + pad < b[1] or y0 - pad > b[3]):
                return False
        return True

    def text(self, xy, s, f, fill=INK, halo=True, anchor="la", spacing=0):
        if spacing:
            # Letter-spaced capitals for regions and seas.
            widths = [self.d.textlength(ch, font=f) for ch in s]
            total = sum(widths) + spacing * (len(s) - 1)
            x, y = xy
            if anchor[0] == "m":
                x -= total / 2
            for ch, w in zip(s, widths):
                if halo:
                    self.d.text((x, y), ch, font=f, fill=fill, anchor="l" + anchor[1], stroke_width=int(2.2 * SS), stroke_fill=(236, 226, 198, 170))
                self.d.text((x, y), ch, font=f, fill=fill, anchor="l" + anchor[1])
                x += w + spacing
            return
        if halo:
            self.d.text(xy, s, font=f, fill=fill, anchor=anchor, stroke_width=int(2 * SS), stroke_fill=(236, 226, 198, 200))
        self.d.text(xy, s, font=f, fill=fill, anchor=anchor)

    def place(self, s, f, x, y, r, fill=INK, must=False):
        tw = self.d.textlength(s, font=f)
        asc, desc = f.getmetrics()
        hgt = asc + desc
        cands = [(x + r + 3 * SS, y - hgt * 0.55, "la"), (x - r - 3 * SS - tw, y - hgt * 0.55, "la"),
                 (x - tw / 2, y - r - hgt - 1 * SS, "la"), (x - tw / 2, y + r + 1 * SS, "la"),
                 (x + r + 2 * SS, y - hgt - 2 * SS, "la"), (x + r + 2 * SS, y + 2 * SS, "la"),
                 (x - r - 2 * SS - tw, y - hgt - 2 * SS, "la"), (x - r - 2 * SS - tw, y + 2 * SS, "la")]
        for (tx, ty, an) in cands:
            box = (tx, ty, tx + tw, ty + hgt)
            if self.free(box):
                self.text((tx, ty), s, f, fill)
                self.boxes.append(box)
                return True
        if must:
            tx, ty, an = cands[0]
            self.text((tx, ty), s, f, fill)
            self.boxes.append((tx, ty, tx + tw, ty + hgt))
            return True
        return False

    def rotated(self, s, f, x, y, ang, fill=INK, spacing=0, solid=False):
        """Text along a direction (rivers, the range, the Rift). `solid` gives it an opaque
        parchment halo, to read over a crowd of mountains."""
        tmp = Image.new("RGBA", (int(len(s) * f.size * 1.2 + spacing * len(s)) + 20, int(f.size * 2)), (0, 0, 0, 0))
        td = ImageDraw.Draw(tmp)
        x0 = 10
        halo = (236, 226, 198, 255 if solid else 170)
        for ch in s:
            td.text((x0, f.size), ch, font=f, fill=fill, anchor="lm", stroke_width=int((3.2 if solid else 1.8) * SS), stroke_fill=halo)
            td.text((x0, f.size), ch, font=f, fill=fill, anchor="lm")
            x0 += td.textlength(ch, font=f) + spacing
        tmp = tmp.crop((0, 0, int(x0) + 10, tmp.height))
        rot = tmp.rotate(-math.degrees(ang), expand=True, resample=Image.BICUBIC)
        self.im.alpha_composite(rot, (int(x + OXP * SS - rot.width / 2), int(y + OYP * SS - rot.height / 2)))
        self.d = ShiftDraw(self.im)

    def labels(self):
        W = self.W
        # Regions: letter-spaced capitals, set first so the towns find room round them.
        regions = [("THE SUNDERED", 1885, 560, 22, RED, 0.0), ("MARCH", 1885, 592, 22, RED, 0.0), ("HEARTHMERE", 470, 760, 30, RED, 0.0),
                   ("VELEGRAD", 1060, 690, 34, RED, 0.0), ("THE  LAKELANDS", 950, 130, 32, RED, 0.0),
                   ("THE  SALTMARCH  COMPACT", 830, 1340, 21, RED, 0.0), ("DASHT", 1640, 1650, 34, RED, 0.0),
                   ("THE  SUNWARD  SHORE", 860, 1790, 26, RED, 0.0)]
        for (s, x, y, size, col, _) in regions:
            f = font(SERIF_B, size)
            self.text((x * SS, y * SS), s, f, fill=col + (215,), anchor="mm", spacing=int(size * 0.35 * SS))
            tw = self.d.textlength(s, font=f) + size * 0.35 * SS * len(s)
            self.boxes.append((x * SS - tw / 2, y * SS - size * SS * 0.6, x * SS + tw / 2, y * SS + size * SS * 0.6))
        self.text((470 * SS, 800 * SS), "Aelwyd", font(SERIF_I, 17), fill=RED + (200,), anchor="mm")
        self.text((860 * SS, 1820 * SS), "(working name)", font(SERIF_I, 13), fill=RED + (190,), anchor="mm")
        self.features()
        # The range, the Rift, the seas, the dead lands.
        self.rotated("THE  THRONE'S  TEETH", font(SERIF_B, 22), 1612 * SS, 1090 * SS, math.radians(-84), fill=(80, 60, 44, 255), spacing=int(7 * SS), solid=True)
        self.text((1612 * SS, 1290 * SS), "(working name)", font(SERIF_I, 11), fill=(80, 60, 44, 200), anchor="mm")
        self.rotated("THE  RIFT", font(SERIF_B, 26), float(T.rift_cx(1000)) * SS, 1000 * SS, math.radians(90), fill=(200, 186, 160, 255), spacing=int(14 * SS))
        self.rotated("THE  RIFT", font(SERIF_B, 20), float(T.rift_cx(480)) * SS, 480 * SS, math.radians(90), fill=(200, 186, 160, 230), spacing=int(10 * SS))
        self.rotated("THE  RIFT", font(SERIF_B, 20), float(T.rift_cx(1520)) * SS, 1520 * SS, math.radians(90), fill=(200, 186, 160, 230), spacing=int(10 * SS))
        sea_col = (54, 72, 96)
        self.rotated("THE  WESTERN  OCEAN", font(SERIF_BI, 34), -150 * SS, 1000 * SS, math.radians(-90), fill=sea_col + (220,), spacing=int(9 * SS))
        self.text((905 * SS, 1440 * SS), "THE  INNER  SEA", font(SERIF_BI, 32), fill=sea_col + (230,), anchor="mm", spacing=int(9 * SS))
        self.rotated("the Narrows", font(SERIF_I, 15), 400 * SS, 1525 * SS, math.radians(5), fill=sea_col + (230,))
        dead = (54, 40, 36)
        ax, ay, _ = T.ASHFIELDS
        self.text((ax * SS, (ay - 6) * SS), "The Ashfields", font(SERIF_I, 17), fill=dead + (240,), anchor="mm")
        sx, sy, _, _ = T.SALT_WASTE
        self.text((sx * SS, sy * SS), "The Salt Waste", font(SERIF_I, 19), fill=dead + (240,), anchor="mm")
        self.rotated("The Sunken Lands", font(SERIF_I, 15), float(T.rift_cx(1350) - T.rift_hw(1350) - 22) * SS, 1350 * SS, math.radians(-90), fill=dead + (230,))
        self.rotated("The Sunken Lands", font(SERIF_I, 15), float(T.rift_cx(560) - T.rift_hw(560) - 22) * SS, 560 * SS, math.radians(-90), fill=dead + (230,))
        bx, by = W["basilonea"]
        self.text((bx * SS, (by + 14) * SS), "Ruins of Basilonea", font(SERIF_I, 16), fill=dead + (240,), anchor="mt")
        self.boxes.append(((bx - 70) * SS, (by + 10) * SS, (bx + 70) * SS, (by + 32) * SS))
        vr = [s for s in W["sites"] if s["name"] == "Varrow"][0]
        self.text((vr["x"] * SS, (vr["y"] + 10) * SS), "Varrow", font(SERIF_I, 15), fill=dead + (240,), anchor="mt")
        self.text((vr["x"] * SS, (vr["y"] + 28) * SS), "the Ashen Delvings", font(SERIF_I, 12), fill=dead + (220,), anchor="mt")
        self.boxes.append(((vr["x"] - 60) * SS, (vr["y"] + 6) * SS, (vr["x"] + 60) * SS, (vr["y"] + 44) * SS))
        # The unknown.
        for k, line in enumerate(("Beyond the Rift", "no traveller", "has returned")):
            self.text((2420 * SS, (1020 + k * 26) * SS), line, font(SERIF_I, 19), fill=(90, 74, 60, 200), anchor="mm")
        # The ends of the world, and why no one goes there.
        edge = (60, 50, 44)
        self.text((900 * SS, -330 * SS), "I K I J Ä Ä", font(SERIF_B, 30), fill=(70, 90, 110, 230), anchor="mm", spacing=int(6 * SS))
        self.text((900 * SS, -298 * SS), "the Everlasting Ice: no road, no shelter, no end", font(SERIF_I, 15), fill=(70, 90, 110, 230), anchor="mm")
        self.text((1300 * SS, -180 * SS), "the tundra", font(SERIF_I, 14), fill=edge + (220,), anchor="mm")
        self.text((700 * SS, 2120 * SS), "R E G - E   S I Y A H", font(SERIF_B, 24), fill=edge + (230,), anchor="mm", spacing=int(4 * SS))
        self.text((700 * SS, 2148 * SS), "the black gravel desert: no well for a hundred leagues", font(SERIF_I, 14), fill=edge + (230,), anchor="mm")
        self.rotated("THE  SUNWALL", font(SERIF_B, 22), 1500 * SS, 2262 * SS, math.radians(-1), fill=(80, 60, 44, 255), spacing=int(6 * SS), solid=True)
        self.text((1500 * SS, 2292 * SS), "(working name)", font(SERIF_I, 11), fill=(80, 60, 44, 200), anchor="mm")
        self.text((-330 * SS, 520 * SS), "Storms and deep water.", font(SERIF_I, 15), fill=(54, 72, 96, 210), anchor="mm")
        self.text((-330 * SS, 545 * SS), "No ship has found a farther shore.", font(SERIF_I, 15), fill=(54, 72, 96, 210), anchor="mm")
        self.text((2100 * SS, -210 * SS), "the Rift runs on beneath the ice", font(SERIF_I, 13), fill=(70, 90, 110, 230), anchor="mm")
        self.text((2060 * SS, 2200 * SS), "the Rift ends in the waterless sands", font(SERIF_I, 13), fill=edge + (230,), anchor="mm")
        # Rivers' names.
        self.river_names()
        # Settlements, most important first.
        order = {"fortress": 0, "capital": 1, "city": 2, "port": 3, "fort": 4, "post": 5, "pass": 6, "town": 7, "village": 8}
        for s in sorted([s for s in W["sites"] if s["kind"] in order], key=lambda s: order[s["kind"]]):
            k = s["kind"]
            x, y = s["x"] * SS, s["y"] * SS
            if k == "fortress":
                self.place("Gloamhold", font(SERIF_B, 21), x - 4 * SS, y, 10 * SS, fill=RED, must=True)
            elif k == "capital":
                self.place(s["name"], font(SERIF_B, 20), x, y, 6 * SS, must=True)
            elif k == "city":
                self.place(s["name"], font(SERIF, 17), x, y, 5 * SS, must=True)
            elif k == "port":
                self.place(s["name"], font(SERIF, 16), x + 4 * SS, y, 8 * SS, must=True)
            elif k == "fort":
                self.place(s["name"], font(SERIF_I, 15), x, y, 6 * SS, must=True)
            elif k == "post":
                self.place(s["name"], font(SERIF_I, 13), x, y, 4 * SS, fill=(60, 44, 36))
            elif k == "pass":
                self.place(s["name"], font(SERIF_I, 13), x, y, 6 * SS)
            elif k == "town":
                self.place(s["name"], font(SERIF, 13.5), x, y, 3 * SS)
            elif k == "village":
                self.place(s["name"], font(SERIF_I, 12.5), x, y, 3 * SS, fill=(70, 52, 40))

    def features(self):
        """The landmarks that break up the land, named by the peoples who live round them."""
        W = self.W
        h = W["h"]
        def height_at(x, y, r=30):
            gy, gx = int((y - T.Y0) / CELL), int((x - T.X0) / CELL)
            k = int(r / CELL)
            return int(round(h[max(0, gy - k):gy + k + 1, max(0, gx - k):gx + k + 1].max(), -1))
        ink, water, dead = (60, 44, 34), (54, 72, 100), (54, 40, 36)
        vx, vy = T.VOLCANO
        self.peak_mark(vx, vy, "Y Cawr", "the Giant, %s m" % format(height_at(vx, vy), ","))
        gx_, gy_ = T.GREAT_PEAK
        self.peak_mark(gx_, gy_, "Tsvermaghala", "%s m" % format(height_at(gx_, gy_), ","))
        kx, ky = T.KAMEN_HILLS[-1]
        self.text(((kx + 40) * SS, (ky + 22) * SS), "Kamennye Gory", font(SERIF_I, 15), fill=ink + (240,), anchor="mm")
        self.text((1050 * SS, 1200 * SS), "the Iron Gates", font(SERIF_I, 12), fill=ink + (230,), anchor="lm")
        fx, fy = T.FEN[:2]
        self.text((fx * SS, (fy + 2) * SS), "Gniloye Boloto", font(SERIF_I, 14), fill=ink + (240,), anchor="mm")
        ex, ey = T.ERG[:2]
        self.text((ex * SS, ey * SS), "Rig-e Zard", font(SERIF_I, 17), fill=ink + (240,), anchor="mm")
        self.text((1150 * SS, 1462 * SS), "Ixola Granda", font(SERIF_I, 12), fill=ink + (240,), anchor="mm")
        self.text((95 * SS, 852 * SS), "Ynys Dywyll", font(SERIF_I, 12), fill=ink + (240,), anchor="mm")
        for (nm, lx, ly, lrx, lry, rot) in T.LAKES:
            lab = "Wend Mere" if nm == "the Mere" else nm
            self.text((lx * SS, (ly + lry + 10) * SS), lab, font(SERIF_I, 13), fill=water + (240,), anchor="mm")
        wx, wy, wr = T.WARDSTONE
        self.text((wx * SS, (wy + wr + 12) * SS), "the Wardstone", font(SERIF_I, 12), fill=(214, 200, 170, 255), anchor="mm", halo=False)
        for b in [(vx - 70, vy - 60, vx + 70, vy + 40), (gx_ - 70, gy_ - 60, gx_ + 70, gy_ + 40)]:
            self.boxes.append(tuple(v * SS for v in b))

    def peak_mark(self, x, y, name, sub):
        """A great peak: its name and height beside a small triangle."""
        px, py = x * SS, (y - 34) * SS
        self.d.polygon([(px, py - 5 * SS), (px - 4 * SS, py + 2 * SS), (px + 4 * SS, py + 2 * SS)], fill=RED + (255,), outline=INK + (255,))
        self.text((px + 8 * SS, py - 4 * SS), name, font(SERIF_BI, 16), fill=INK, anchor="lm")
        self.text((px + 8 * SS, py + 12 * SS), sub, font(SERIF_I, 12), fill=INK, anchor="lm")

    def river_names(self):
        W = self.W
        acc = W["acc"]
        named = [("Vela", T.VELA[3]), ("Vela", T.VELA[5]), ("Zarrin Rud", T.DASHT_RIVER[2])]
        f = font(SERIF_I, 16)
        for nm, (x, y) in named:
            self.river_label(nm, x, y, f)
        # The March's great river, which falls into the Rift at Gloamhold; the others by size.
        gy, gx = W["gloam_cell"]
        i = gy * GW + gx
        path = [i]
        # Walk upstream along the biggest tributary for ~120 km.
        upstream = {}
        src = np.flatnonzero(W["down"] >= 0)
        for a in src:
            upstream.setdefault(int(W["down"][a]), []).append(int(a))
        for _ in range(30):
            ups = upstream.get(path[-1], [])
            if not ups:
                break
            path.append(max(ups, key=lambda a: acc.flat[a]))
        mid = path[min(len(path) - 1, 22)]
        my, mx = divmod(mid, GW)
        self.river_label("the Wend", (mx + 0.5) * CELL + T.X0, (my + 0.5) * CELL + T.Y0, f)
        for nm, reg in (("Afon Lluan", P.R_HEARTH), ("Kalmajoki", P.R_LAKE)):
            m = (W["region"] == reg) & W["land"] & ~W["lake"]
            a = np.where(m, acc, 0)
            yy, xx = np.unravel_index(np.argmax(a), a.shape)
            # A little upstream of the mouth.
            j = yy * GW + xx
            for _ in range(12):
                ups = upstream.get(j, [])
                if not ups:
                    break
                j = max(ups, key=lambda a_: acc.flat[a_])
            jy, jx = divmod(j, GW)
            self.river_label(nm, (jx + 0.5) * CELL + T.X0, (jy + 0.5) * CELL + T.Y0, f)

    def river_label(self, nm, x, y, f):
        W = self.W
        gy, gx = int((y - T.Y0) / CELL), int((x - T.X0) / CELL)
        # Snap to the biggest river cell nearby and read its direction.
        best, bi = -1, None
        for yy in range(max(0, gy - 8), min(GH, gy + 9)):
            for xx in range(max(0, gx - 8), min(GW, gx + 9)):
                if W["acc"][yy, xx] > best and W["land"][yy, xx]:
                    best, bi = W["acc"][yy, xx], yy * GW + xx
        if bi is None:
            return
        j = bi
        for _ in range(4):
            if W["down"][j] >= 0:
                j = int(W["down"][j])
        y0, x0 = divmod(bi, GW)
        y1, x1 = divmod(j, GW)
        ang = math.atan2(y1 - y0, x1 - x0)
        if abs(ang) > math.pi / 2:
            ang += math.pi
        ox, oy = -math.sin(ang) * 9, math.cos(ang) * 9
        cxp, cyp = (((x0 + x1) / 2 + 0.5) * CELL + T.X0) * SS + ox * SS, (((y0 + y1) / 2 + 0.5) * CELL + T.Y0) * SS + oy * SS
        self.rotated(nm, f, cxp, cyp, ang, fill=(54, 72, 100, 235))

    # --- furniture -----------------------------------------------------------------------------
    def compass(self, x, y, r):
        c = INK + (255,)
        for k in range(16):
            ang = k * math.pi / 8
            L = r if k % 4 == 0 else (r * 0.62 if k % 2 == 0 else r * 0.4)
            w = r * (0.16 if k % 4 == 0 else 0.1)
            tip = (x + math.sin(ang) * L, y - math.cos(ang) * L)
            l = (x + math.sin(ang - math.pi / 2) * w, y - math.cos(ang - math.pi / 2) * w)
            rr = (x + math.sin(ang + math.pi / 2) * w, y - math.cos(ang + math.pi / 2) * w)
            self.d.polygon([tip, l, (x, y)], fill=(236, 224, 196, 255), outline=c)
            self.d.polygon([tip, rr, (x, y)], fill=(80, 60, 44, 255), outline=c)
        self.d.ellipse((x - r * 0.75, y - r * 0.75, x + r * 0.75, y + r * 0.75), outline=c, width=max(1, SS))
        self.d.ellipse((x - r * 0.12, y - r * 0.12, x + r * 0.12, y + r * 0.12), fill=RED + (255,), outline=c)
        self.text((x, y - r - 14 * SS), "N", font(SERIF_B, 22), fill=INK, anchor="mm")

    def scale_bar(self, x, y):
        f = font(SERIF, 13)
        L = 100 * SS
        for k in range(5):
            fill = INK + (255,) if k % 2 == 0 else (236, 224, 196, 255)
            self.d.rectangle((x + k * L, y, x + (k + 1) * L, y + 5 * SS), fill=fill, outline=INK + (255,), width=max(1, SS // 2))
            self.text((x + k * L, y + 9 * SS), str(k * 100), f, anchor="mt")
        self.text((x + 5 * L, y + 9 * SS), "500 km", f, anchor="mt")
        self.text((x + 2.5 * L, y - 8 * SS), "Reckoned in kilometres", font(SERIF_I, 12), anchor="mb")

    def cartouche(self):
        x0, y0, x1, y1 = -560 * SS, -400 * SS, -250 * SS, -120 * SS
        self.d.rectangle((x0, y0, x1, y1), fill=(238, 228, 200, 245), outline=INK + (255,), width=max(1, 2 * SS))
        self.d.rectangle((x0 + 6 * SS, y0 + 6 * SS, x1 - 6 * SS, y1 - 6 * SS), outline=INK + (255,), width=max(1, SS))
        cx = (x0 + x1) / 2
        self.text((cx, y0 + 40 * SS), "THE KNOWN", font(SERIF_B, 25), fill=RED, anchor="mm", halo=False)
        self.text((cx, y0 + 72 * SS), "WORLD", font(SERIF_B, 32), fill=RED, anchor="mm", halo=False)
        self.d.line([(cx - 70 * SS, y0 + 96 * SS), (cx + 70 * SS, y0 + 96 * SS)], fill=INK + (255,), width=max(1, SS))
        for k, line in enumerate(("from the Western Ocean", "to the edge of the Rift,", "as it stands in the", "302nd year after", "the Sundering")):
            self.text((cx, y0 + (118 + k * 22) * SS), line, font(SERIF_I, 16), anchor="mm", halo=False)
        self.boxes.append((x0, y0, x1, y1))

    def legend(self):
        x0, y0, x1, y1 = -560 * SS, 1560 * SS, -330 * SS, 2180 * SS
        self.d.rectangle((x0, y0, x1, y1), fill=(238, 228, 200, 240), outline=INK + (255,), width=max(1, 2 * SS))
        self.d.rectangle((x0 + 5 * SS, y0 + 5 * SS, x1 - 5 * SS, y1 - 5 * SS), outline=INK + (255,), width=max(1, SS))
        f = font(SERIF, 14)
        self.text(((x0 + x1) / 2, y0 + 24 * SS), "Key", font(SERIF_B, 20), anchor="mm", halo=False)
        rows = [("capital", "Royal city"), ("city", "City"), ("port", "Port"), ("town", "Town"), ("village", "Ashborn tower-village"),
                ("fort", "Fort of the Ancient Guard"), ("post", "Post of the Iron Tally"), ("ruin", "Ruin"), ("highway", "High road"),
                ("road", "Road"), ("track", "Track"), ("bridge", "Bridge"), ("ford", "Ford"), ("lane", "Sea lane"), ("river", "River")]
        y = y0 + 54 * SS
        for kind, lab in rows:
            x = x0 + 26 * SS
            if kind in ("capital", "city", "port", "town", "village", "fort", "post", "ruin"):
                s = dict(kind=kind, x=x / SS, y=y / SS, port=(kind == "port"), big=False, name="")
                keep = self.W["sites"]
                self.W["sites"] = [s]
                self.settlements()
                self.W["sites"] = keep
            elif kind in ("highway", "road", "track"):
                st = {"highway": None, "road": (4, 3), "track": (1.5, 2.5)}[kind]
                pts = [(x - 14 * SS, y), (x + 14 * SS, y)]
                if st is None:
                    self.d.line(pts, fill=ROAD + (235,), width=int(1.5 * SS))
                else:
                    self.dashed(pts, ROAD + (220,), 1.0 if kind == "road" else 0.8, st)
            elif kind in ("bridge", "ford"):
                self.d.line([(x - 14 * SS, y), (x + 14 * SS, y)], fill=RIVER + (255,), width=int(1.6 * SS))
                keep = self.W["crossings"]
                self.W["crossings"] = [dict(kind=kind, x=x / SS, y=y / SS)]
                self.crossings()
                self.W["crossings"] = keep
            elif kind == "lane":
                self.dashed([(x - 14 * SS, y), (x + 14 * SS, y)], (70, 70, 90, 180), 0.7, (2, 4))
            elif kind == "river":
                self.d.line([(x - 14 * SS, y + 2 * SS), (x, y - 1 * SS), (x + 14 * SS, y + 1 * SS)], fill=RIVER + (255,), width=int(1.6 * SS), joint="curve")
            self.text((x0 + 52 * SS, y), lab, f, anchor="lm", halo=False)
            y += 36 * SS
        self.boxes.append((x0, y0, x1, y1))

    def frame(self, im):
        """A double rule round the map with a tick every 100 km."""
        Wf, Hf = im.size
        out = Image.new("RGBA", (Wf + 2 * PAD, Hf + 2 * PAD), (226, 211, 176, 255))
        out.alpha_composite(im, (PAD, PAD))
        d = ImageDraw.Draw(out)
        d.rectangle((PAD - 2, PAD - 2, PAD + Wf + 1, PAD + Hf + 1), outline=INK, width=3)
        d.rectangle((PAD - 26, PAD - 26, PAD + Wf + 25, PAD + Hf + 25), outline=INK, width=2)
        f = ImageFont.truetype(SERIF, 14)
        for k in range(0, int(T.W_KM) + 1, 100):
            x = PAD + k * Wf / T.W_KM
            d.line([(x, PAD - 26), (x, PAD - 14 if k % 500 else PAD - 6)], fill=INK, width=1)
            d.line([(x, PAD + Hf + 25), (x, PAD + Hf + 13 if k % 500 else PAD + Hf + 5)], fill=INK, width=1)
            if k % 500 == 0:
                d.text((x, PAD - 40), str(k), font=f, fill=INK, anchor="mm")
        for k in range(0, int(T.H_KM) + 1, 100):
            y = PAD + k * Hf / T.H_KM
            d.line([(PAD - 26, y), (PAD - 14 if k % 500 else PAD - 6, y)], fill=INK, width=1)
            d.line([(PAD + Wf + 25, y), (PAD + Wf + 13 if k % 500 else PAD + Wf + 5, y)], fill=INK, width=1)
            if k % 500 == 0:
                d.text((PAD - 44, y), str(k), font=f, fill=INK, anchor="mm")
        return out


def draw(W):
    m = Map(W)
    m.masks()
    m.paper()
    m.washes()
    m.to_image()
    m.keep_clear()
    m.ground()
    m.fields()
    m.rift_edges()
    m.rivers()
    m.delta()
    m.lanes()
    m.hills()
    m.trees()
    m.mountains()
    m.mist()
    m.road_lines()
    m.crossings()
    m.settlements()
    m.cartouche()
    m.legend()
    m.compass(-300 * SS, 1180 * SS, 60 * SS)
    m.scale_bar(-540 * SS, 2360 * SS)
    m.labels()
    final = m.im.resize((int(T.W_KM), int(T.H_KM)), Image.LANCZOS)
    return m.frame(final)

"""A small renderer for detailed pixel-art characters.

Characters are posed skeletons (joints moved per animation frame), dressed in rounded body
parts: capsules for limbs, ellipsoids for heads, hands and feet, and soft-edged polygons for
torsos, cloaks and armour plates. Every part is rendered at SS x the final resolution with a
real surface normal, lit from the upper left, depth-sorted per pixel, then reduced to the
final pixel grid. Colours come from hand-picked, hue-shifted ramps (cool shadows, warm
highlights) with a touch of ordered dithering between tones, and where one part passes in
front of another the part behind gets a dark contact line. Small details (eyes, buckles,
rivets, stitching) are then placed by hand at the final resolution.

Paper-doll layers: a frame is rendered with the body AND one gear layer in the same depth
buffer; the layer's image keeps only the pixels where that layer's parts are frontmost. So a
helmet hides hair, an arm swung across the chest hides the breastplate, and any mix of gear
stacks correctly when the game layers them.
"""
import math
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

SS = 4
LIGHT = np.array([-0.52, -0.70, 0.62])
LIGHT = LIGHT / np.linalg.norm(LIGHT)
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.47

def _hex(h):
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))

# Ramps run dark -> light. Shadows lean cool and purple, highlights warm, like the floors.
RAMPS = {
    # Skin: muted, with cool shadows (no candy pinks).
    "skin":       ["241a1f", "3e2a2b", "5d4038", "7f5a49", "a07a62", "bf9c80", "d6bca2"],
    "skin_pale":  ["1f1c24", "34303a", "4e4850", "6b6468", "8b8384", "aaa19d", "c4bcb3"],
    "skin_dark":  ["1a1317", "2c201f", "43312a", "5d4536", "785b45", "937356"],
    "skin_ruddy": ["2a1a1d", "47292a", "6a3f37", "8d5849", "ad755f", "c99580", "dcb39c"],
    "skin_olive": ["1f1715", "37281f", "523a2b", "6e4f39", "8a6749", "a5815d", "bd9a74"],
    "drowned":    ["10181b", "1d2a2c", "324340", "4e625a", "6f8476", "98a898", "bcc6b6"],
    "hair":       ["17110f", "271b16", "3a2a1f", "4f3a29", "665036", "7d6747"],
    "hair_dark":  ["0f0d12", "1a161c", "272128", "352d34", "453c42", "574d52"],
    "hair_grey":  ["211f24", "37343a", "504c51", "6c676a", "8a8584", "a8a29e"],
    "hair_red":   ["1d100c", "341a10", "4f2815", "6b3a1c", "864e27", "9e6435"],
    "hair_fair":  ["241c14", "3d3020", "5a482f", "786340", "967e54", "b0976a"],
    "beard":      ["1a1311", "2b1f19", "3f2e22", "55402e", "6c553d", "84694c"],
    # Cloth: undyed linen, wool, madder red, woad blue, all faded and dirty.
    "rags":       ["231e21", "393131", "524840", "6e6252", "897c67", "a3967e", "b9ad94"],
    "rags_dark":  ["1a1618", "2a2424", "3c3430", "50463d", "665a4c", "7c6f5d"],
    "linen":      ["262325", "3d3836", "57504a", "726a60", "8e8577", "a9a08f", "c0b8a6"],
    "grey_cloth": ["18171c", "26252b", "38363d", "4b4951", "605d66", "77747c"],
    "woad":       ["13151d", "1e2230", "2b3244", "3b4459", "4f596e", "687287"],
    "wool_green": ["141812", "1f261c", "2d3627", "3d4834", "505b43", "666f55"],
    "trousers":   ["141216", "211d21", "302a2d", "403839", "524847", "665a56"],
    "gambeson":   ["2a2622", "423c35", "5d554b", "797062", "958b7a", "aea491"],
    "leather":    ["1b130f", "2e2018", "433022", "5a412d", "72553a", "8b6a4b", "a3815d"],
    "dark_leather": ["130e0e", "211816", "32241e", "443127", "573f31", "6c4f3e"],
    # Metal: grey iron (not blue), aged bronze, worn gold.
    "iron":       ["131315", "222326", "35373b", "4c4f54", "676a6f", "8b8e92", "b8babc"],
    "dark_iron":  ["0e0e10", "19191c", "262629", "35353a", "47474d", "5d5d63"],
    # Mail: rings scatter the light, so it reads as a duller, textured grey beside plate.
    "mail":       ["121214", "1e1f22", "2d2f33", "3f4246", "54575b", "6d7073", "878a8c"],
    "bronze":     ["1b120b", "2f2013", "47301b", "614425", "7c5a32", "987343", "b69460"],
    "gold":       ["21170c", "3a2912", "573d18", "77551f", "96702d", "b38d45", "cfae6c"],
    "red":        ["1a0d0f", "2d1416", "451d1d", "5f2824", "7a372d", "93493a", "a95f4c"],
    "velvet":     ["150a0e", "240f15", "38151c", "4d1d24", "63272d", "793439", "8e4547"],
    "teal":       ["0d1515", "162423", "213632", "2e4a43", "3d5f55", "53766a"],
    "rift":       ["0d2a28", "1c5a50", "34957f", "5fc6a8", "9ae8cf", "dafff2"],
    "rime":       ["1a2230", "2b3b50", "435c78", "6684a3", "92b0c9", "c3d7e6", "eef6fb"],   # frost: pale blue-white, never teal
    "hood":       ["141317", "201e23", "2e2b31", "3d3a40", "4f4b51", "636065"],
    "fur":        ["181310", "2a211b", "3e3227", "554536", "6d5b48", "87735d"],
    "fur_grey":   ["1a1919", "2b2a29", "403e3b", "57544f", "706c66", "8d8881"],
    "weed":       ["0c1411", "15221c", "203229", "2d4537", "3c5845", "4f6c55"],
    "molten":     ["3d1408", "6e240c", "a63c12", "d4611c", "f08c34", "fbbd6a", "fff0c4"],
    "coat":       ["160b0d", "281215", "3d191c", "532226", "6b2d2f", "823c3b"],
    "black":      ["0b0a0d", "141317", "1e1c21", "29272d", "35323a", "433f47"],
    "white_cloth": ["3a3836", "55524e", "726e68", "8e8982", "aaa49b", "c3bdb2"],
    "soot":       ["0d0c0e", "171516", "221f1f", "2e2a29", "3c3735", "4c4643"],
    "eye_white":  ["8c8486", "d8d0c8"],
    # Furnishings.
    "wood":       ["1a120d", "2d1f15", "45301f", "5e432b", "79583a", "94704b", "ad8a60"],
    "old_wood":   ["16120f", "262019", "3a3026", "4f4234", "655544", "7c6a56"],
    "straw":      ["2c2414", "4a3c1f", "6b582c", "8c753a", "ad924c", "c9ad66"],
    "clay":       ["24150f", "3f2418", "5f3824", "804d33", "9e6646", "b9805c"],
    "pewter":     ["1b1c1f", "2f3034", "46474c", "5f6066", "7b7c82", "9fa0a4", "c8c8ca"],
    "wax":        ["4a4036", "6e6253", "958774", "b8aa92", "d6caad", "ece2c8"],
    "bone":       ["3a342b", "564e41", "776d5b", "978c76", "b5aa92", "cfc5ae"],
    "madder":     ["1d0b0d", "331214", "4f1b1c", "6c2724", "86362e", "9e4a3c"],
    "ochre":      ["241a0c", "3e2d13", "5c431c", "7a5a26", "977233", "b08a45"],
    "moss":       ["111710", "1b2518", "283622", "37482e", "485a3b", "5c6e4b"],
    "bread":      ["2b170c", "4a2913", "6d3f1d", "905629", "ae6f39", "c88b51"],
    "flame":      ["5a2a0c", "a8501a", "e08a30", "f7bd5c", "ffe39a", "fff7dc"],
}
# Metals get a sharp specular glint and higher contrast.
METALS = {"iron", "dark_iron", "bronze", "gold"}
GLOWING = {"molten", "rift"}

MAT_IDS = {name: i for i, name in enumerate(RAMPS)}
MAT_NAMES = list(RAMPS)
RGB = {name: [_hex(h) for h in ramp] for name, ramp in RAMPS.items()}


class Frame:
    """One frame being rendered. Coordinates are in final pixels (floats are fine)."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        H, W = h * SS, w * SS
        self.mat = np.full((H, W), -1, np.int16)
        self.b = np.zeros((H, W), np.float32)
        self.z = np.full((H, W), -1e9, np.float32)
        self.part = np.full((H, W), -1, np.int16)
        self.layer = np.full((H, W), -1, np.int8)
        self._parts = {}

    def _pid(self, name):
        if name not in self._parts:
            self._parts[name] = len(self._parts)
        return self._parts[name]

    def _box(self, x0, y0, x1, y1):
        X0 = max(int(math.floor(x0 * SS)) - 1, 0); Y0 = max(int(math.floor(y0 * SS)) - 1, 0)
        X1 = min(int(math.ceil(x1 * SS)) + 1, self.w * SS); Y1 = min(int(math.ceil(y1 * SS)) + 1, self.h * SS)
        if X1 <= X0 or Y1 <= Y0:
            return None
        ys, xs = np.mgrid[Y0:Y1, X0:X1].astype(np.float32)
        return (Y0, Y1, X0, X1), (xs + 0.5) / SS, (ys + 0.5) / SS

    def _write(self, box, inside, nx, ny, nz, mat, z, part, layer, zs=None, shade=0.0, flat=False):
        (Y0, Y1, X0, X1) = box
        zz = (z + (zs if zs is not None else 0.0)) * np.ones_like(nx)
        cur = self.z[Y0:Y1, X0:X1]
        win = inside & (zz > cur)
        if not win.any():
            return
        if flat:
            b = np.full(nx.shape, 0.55 + shade, np.float32)
        else:
            d = nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2]
            # Soft, wrapped light: forms turn gently into shadow instead of a hard terminator.
            b = 0.2 + 0.72 * np.clip(d * 0.7 + 0.3, 0, 1) ** 1.15
            if mat in METALS:
                # Metal: darker body, a narrow bright glint where it faces the light.
                r = 2 * d * nz - LIGHT[2]
                spec = np.clip(r, 0, 1) ** 18
                b = 0.14 + 0.66 * np.clip(d * 0.8 + 0.2, 0, 1) ** 1.4 + 0.45 * spec
                # Polished metal mirrors its surroundings: a dark band where it reflects the
                # dim floor and walls below the horizon, and a pale sky-band above it. This is
                # what makes plate read as metal rather than grey cloth.
                band = np.exp(-((ny - 0.25) / 0.16) ** 2) * 0.22
                sky = np.exp(-((ny + 0.45) / 0.18) ** 2) * 0.10
                b = b - band + sky
            # A faint bounce of reflected light along edges turned away from the lamp.
            rim = np.clip((nx * 0.7 + ny * 0.2) * (1 - nz) - 0.3, 0, 1) * 0.5
            b = b + rim * 0.12 + shade
        self.mat[Y0:Y1, X0:X1][win] = MAT_IDS[mat]
        self.b[Y0:Y1, X0:X1][win] = b[win]
        self.z[Y0:Y1, X0:X1][win] = zz[win]
        self.part[Y0:Y1, X0:X1][win] = self._pid(part)
        self.layer[Y0:Y1, X0:X1][win] = layer

    # --- primitives -------------------------------------------------------------------
    def capsule(self, a, b, ra, rb, mat, z, part, layer=0, shade=0.0):
        """A tapered limb from a (radius ra) to b (radius rb), shaded like a cylinder."""
        ax, ay = a; bx, by = b
        r = max(ra, rb)
        box = self._box(min(ax, bx) - r, min(ay, by) - r, max(ax, bx) + r, max(ay, by) + r)
        if box is None:
            return
        bb, X, Y = box
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy + 1e-6
        t = np.clip(((X - ax) * dx + (Y - ay) * dy) / L2, 0, 1)
        cx = ax + dx * t; cy = ay + dy * t
        rr = ra + (rb - ra) * t
        px, py = X - cx, Y - cy
        dist = np.sqrt(px * px + py * py)
        inside = dist <= rr
        nx = px / np.maximum(rr, 1e-3); ny = py / np.maximum(rr, 1e-3)
        nz = np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1))
        self._write(bb, inside, nx, ny, nz, mat, z, part, layer, zs=nz * 0.3, shade=shade)

    def ellipse(self, c, rx, ry, mat, z, part, layer=0, shade=0.0, flat=False, angle=0.0, max_y=None, min_x=None, max_x=None, hole=None):
        """An ellipsoid seen from the front (head, hand, foot, belly)."""
        cx, cy = c
        r = max(rx, ry)
        box = self._box(cx - r, cy - r, cx + r, cy + r)
        if box is None:
            return
        bb, X, Y = box
        px, py = X - cx, Y - cy
        if angle:
            ca, sa = math.cos(angle), math.sin(angle)
            px, py = px * ca + py * sa, -px * sa + py * ca
        nx = px / rx; ny = py / ry
        q = nx * nx + ny * ny
        inside = q <= 1
        if hole is not None:
            # An opening cut out of it: (centre, rx, ry) - a face in a mail coif.
            (hcx, hcy), hrx, hry = hole
            inside = inside & (((X - hcx) / hrx) ** 2 + ((Y - hcy) / hry) ** 2 > 1)
        if max_y is not None:
            inside = inside & (Y <= max_y)
        if min_x is not None:
            inside = inside & (X >= min_x)
        if max_x is not None:
            inside = inside & (X <= max_x)
        nz = np.sqrt(np.clip(1 - q, 0, 1))
        if angle:
            nx, ny = nx * ca - ny * sa, nx * sa + ny * ca
        self._write(bb, inside, nx, ny, nz, mat, z, part, layer, zs=nz * 0.4, shade=shade, flat=flat)

    def polygon(self, pts, mat, z, part, layer=0, round_px=2.0, shade=0.0, flat=False, curve=0.0):
        """A flat shape with softly rounded edges (a pillow). `curve` > 0 bows it outward
        across its width like a cylinder (a chest, a cloak)."""
        xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
        box = self._box(min(xs), min(ys), max(xs), max(ys))
        if box is None:
            return
        bb, X, Y = box
        (Y0, Y1, X0, X1) = bb
        img = Image.new("L", (X1 - X0, Y1 - Y0), 0)
        ImageDraw.Draw(img).polygon([((x * SS) - X0, (y * SS) - Y0) for x, y in pts], fill=255)
        inside = np.array(img) > 0
        if not inside.any():
            return
        d = ndimage.distance_transform_edt(inside) / (round_px * SS)
        h = np.sqrt(np.clip(1 - (1 - np.clip(d, 0, 1)) ** 2, 0, 1))
        gy, gx = np.gradient(h)
        nx = -gx * SS * round_px * 0.55; ny = -gy * SS * round_px * 0.55
        if curve:
            mid = (min(xs) + max(xs)) / 2; half = (max(xs) - min(xs)) / 2 + 1e-3
            nx = nx + np.clip((X - mid) / half, -1, 1) * curve
        nn = np.sqrt(nx * nx + ny * ny + 1)
        nx, ny, nz = nx / nn, ny / nn, 1 / nn
        self._write(bb, inside, nx, ny, nz, mat, z, part, layer, zs=h * 0.2, shade=shade, flat=flat)

    # --- reduce to pixels ----------------------------------------------------------------
    def resolve(self):
        h, w = self.h, self.w
        m = self.mat.reshape(h, SS, w, SS).transpose(0, 2, 1, 3).reshape(h, w, SS * SS)
        bb = self.b.reshape(h, SS, w, SS).transpose(0, 2, 1, 3).reshape(h, w, SS * SS)
        zz = self.z.reshape(h, SS, w, SS).transpose(0, 2, 1, 3).reshape(h, w, SS * SS)
        pp = self.part.reshape(h, SS, w, SS).transpose(0, 2, 1, 3).reshape(h, w, SS * SS)
        ll = self.layer.reshape(h, SS, w, SS).transpose(0, 2, 1, 3).reshape(h, w, SS * SS)
        cover = (m >= 0).sum(-1)
        out_m = np.full((h, w), -1, np.int16)
        best = np.zeros((h, w), np.int32)
        for k in np.unique(m[m >= 0]):
            cnt = (m == k).sum(-1)
            better = cnt > best
            out_m[better] = k
            best[better] = cnt[better]
        alpha = cover >= SS * SS * 0.45
        out_m[~alpha] = -1
        sel = m == out_m[..., None]
        n = np.maximum(sel.sum(-1), 1)
        out_b = (bb * sel).sum(-1) / n
        out_z = np.where(sel, zz, 0).sum(-1) / n
        # The part / layer of the pixel: whichever drew most of it.
        out_p = np.full((h, w), -1, np.int16); bestp = np.zeros((h, w), np.int32)
        for k in np.unique(pp[sel]):
            cnt = ((pp == k) & sel).sum(-1)
            better = cnt > bestp
            out_p[better] = k; bestp[better] = cnt[better]
        out_l = np.full((h, w), -1, np.int8); bestl = np.zeros((h, w), np.int32)
        for k in np.unique(ll[sel]):
            cnt = ((ll == k) & sel).sum(-1)
            better = cnt > bestl
            out_l[better] = k; bestl[better] = cnt[better]
        out_p[~alpha] = -1; out_l[~alpha] = -1
        return Pixels(out_m, out_b, out_z, out_p, out_l, self._parts)


class Pixels:
    """The frame at final resolution: material, brightness, depth, part and layer per pixel."""

    def __init__(self, m, b, z, p, l, parts):
        self.m, self.b, self.z, self.p, self.l = m, b, z, p, l
        self.parts = parts
        self.h, self.w = m.shape

    def tone(self):
        """Ramp index per pixel. No dithering: at character sizes it reads as noise and,
        being fixed to the screen while the figure moves, it shimmers ("boils") from frame
        to frame. Tones are banded into clean clusters instead, then lone pixels are tidied."""
        idx = np.full(self.m.shape, -1, np.int16)
        for k in np.unique(self.m[self.m >= 0]):
            name = MAT_NAMES[k]
            n = len(RAMPS[name])
            sel = self.m == k
            f = np.clip(self.b, 0, 1.2) * (n - 1)
            i = np.clip(np.floor(f + 0.5), 0, n - 1)
            idx[sel] = i[sel]
        idx = self._declutter(idx)
        # Contact shadow: a pixel whose neighbour (part of something else) stands in front of
        # it gets a step darker, so overlapping limbs read clearly.
        dark = np.zeros(self.m.shape, bool)
        H, W = self.m.shape
        pz = np.pad(self.z, 1, constant_values=-1e9); pp = np.pad(self.p, 1, constant_values=-1); pm = np.pad(self.m, 1, constant_values=-1)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sl = (slice(1 - dy, 1 - dy + H), slice(1 - dx, 1 - dx + W))
            nz, npart, nm = pz[sl], pp[sl], pm[sl]
            dark |= (self.m >= 0) & (nm >= 0) & (npart != self.p) & (nz > self.z + 0.6)
        idx = np.where(dark & (idx > 0), idx - 1, idx)
        return idx

    def _declutter(self, idx):
        """Clusters, not specks: a pixel whose tone differs from every same-material
        neighbour, while those neighbours agree among themselves, takes their tone."""
        H, W = idx.shape
        pi = np.pad(idx, 1, constant_values=-9)
        pm = np.pad(self.m, 1, constant_values=-1)
        nbr = []
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            sl = (slice(1 - dy, 1 - dy + H), slice(1 - dx, 1 - dx + W))
            same = pm[sl] == self.m
            nbr.append(np.where(same, pi[sl], -9))
        nbr = np.stack(nbr)
        valid = nbr >= 0
        cnt = valid.sum(0)
        out = idx.copy()
        for t in range(int(idx.max()) + 1 if idx.size else 0):
            agree = ((nbr == t) & valid).sum(0)
            differs = ((nbr == idx) & valid).sum(0) == 0
            fix = (self.m >= 0) & (cnt >= 3) & differs & (agree >= cnt - 0) & (idx != t)
            out[fix] = t
        return out

    def image(self, keep_layer=None, idx=None):
        if idx is None:
            idx = self.tone()
        out = np.zeros((self.h, self.w, 4), np.uint8)
        for k in np.unique(self.m[self.m >= 0]):
            name = MAT_NAMES[k]
            pal = np.array(RGB[name], np.uint8)
            sel = self.m == k
            out[sel, :3] = pal[np.clip(idx[sel], 0, len(pal) - 1)]
            out[sel, 3] = 255
        if keep_layer is not None:
            out[self.l != keep_layer] = 0
        return out

    def mask(self, part=None, layer=None):
        m = self.m >= 0
        if part is not None:
            m &= self.p == self.parts.get(part, -99)
        if layer is not None:
            m &= self.l == layer
        return m


# --- Two-bone IK ---------------------------------------------------------------------------
def ik(root, target, a, b, bend):
    """Elbow/knee position for a two-segment limb reaching from root towards target.
    `bend` +1/-1 picks which side the joint bows out to (in screen space)."""
    rx, ry = root; tx, ty = target
    dx, dy = tx - rx, ty - ry
    d = math.hypot(dx, dy)
    d = min(max(d, abs(a - b) + 1e-3), a + b - 1e-3)
    ang = math.atan2(dy, dx)
    cosA = (a * a + d * d - b * b) / (2 * a * d)
    A = math.acos(max(-1, min(1, cosA)))
    j = ang + A * bend
    elbow = (rx + a * math.cos(j), ry + a * math.sin(j))
    # Where the hand really ends up if the target was out of reach.
    ex, ey = elbow
    k = math.atan2(ty - ey, tx - ex)
    hand = (ex + b * math.cos(k), ey + b * math.sin(k))
    return elbow, hand


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def put(img, x, y, rgb, a=255):
    """Set one pixel of an RGBA numpy image (silently ignores out-of-range)."""
    x, y = int(round(x)), int(round(y))
    if 0 <= y < img.shape[0] and 0 <= x < img.shape[1]:
        img[y, x, :3] = rgb
        img[y, x, 3] = a


def col(mat, i):
    r = RGB[mat]
    return r[max(0, min(len(r) - 1, i))]

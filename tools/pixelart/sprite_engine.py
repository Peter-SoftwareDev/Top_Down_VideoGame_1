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
    "skin":       ["2a1c24", "4e2f35", "7b4a43", "a8705a", "cf9c7a", "efcfa8"],
    "skin_pale":  ["211e2a", "3b3442", "5d5560", "857b82", "ada39f", "d2c9bf"],
    "skin_dark":  ["1c1319", "33211f", "52342a", "74503a", "98704f", "b99068"],
    "drowned":    ["101a1e", "1f3132", "3a504c", "5f7a6e", "8fa594", "c3d2bd"],
    "hair":       ["1b1318", "30201d", "4b3324", "6a4a2f", "8b6942", "aa8a5a"],
    "hair_dark":  ["110e16", "1e1925", "2e2737", "403749", "554b5e", "6e6478"],
    "hair_grey":  ["231f29", "3b3540", "5a535c", "7e767c", "a59ca0", "cdc5c4"],
    "beard":      ["1d1416", "33231e", "4d3626", "6a4c32", "8a6943", "a98757"],
    "rags":       ["29212a", "473b3b", "6c5b50", "938067", "b8a384", "d8c9a4"],
    "rags_dark":  ["1d171d", "322829", "4b3d38", "675548", "86705a", "a38b6c"],
    "grey_cloth": ["1b1822", "2c2835", "423e4c", "5a5566", "767184", "9893a2"],
    "trousers":   ["16121a", "272027", "3a3137", "51464a", "6a5e5d", "857772"],
    "leather":    ["1e130f", "382218", "573721", "7b5230", "9f7141", "c4975a"],
    "dark_leather": ["140e11", "271a17", "3f2a20", "5a3d2a", "765237", "936b48"],
    "iron":       ["14151b", "262932", "3d434f", "5b6371", "838c9a", "b9c1cb", "e8edf0"],
    "dark_iron":  ["0f1015", "1c1e25", "2c2f38", "40444f", "5a5f6b", "7d8390"],
    "red":        ["1f0b11", "3e1419", "661e22", "952d2b", "c0463a", "de7058"],
    "bronze":     ["1f1209", "3a2310", "5f3d1b", "875a28", "ad7c39", "d3a557", "f0d493"],
    "gold":       ["2e1a0a", "5a3612", "8c5a1c", "bd862c", "e6b444", "fbdd7c", "fff4c8"],
    "teal":       ["0a1a1b", "112f2d", "1c4f47", "2a7265", "3e977f", "78c5ac"],
    "rift":       ["0d2a28", "1c5a50", "34957f", "5fc6a8", "9ae8cf", "dafff2"],
    "hood":       ["17141c", "26222c", "38333f", "4c4654", "625b6a", "7c7584"],
    "fur":        ["1d140f", "35251a", "523a26", "725235", "936d48", "b38c60"],
    "weed":       ["0b1714", "142a22", "1f4032", "2e5a44", "41745a", "5e9272"],
    "molten":     ["4a1408", "8a2a0c", "c64a12", "ee7a22", "ffad44", "ffe08a", "fffbe0"],
    "coat":       ["1f0a10", "3c1218", "621a20", "8d2629", "b53b34", "d76450"],
    "black":      ["0b0a0f", "16141b", "221f28", "2f2b36", "3e3946", "534d5c"],
    "white_cloth": ["4a4552", "6e6874", "938c94", "b8b1b5", "dad3d2", "f3eee8"],
    "soot":       ["0e0c10", "1a1719", "282325", "373033", "4a4143", "605658"],
    "eye_white":  ["8c8486", "d8d0c8"],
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
            b = 0.16 + 0.84 * np.clip(d * 0.82 + 0.18, 0, 1)
            if mat in METALS:
                # A tight glint where the surface faces the light, darker falloff elsewhere.
                r = 2 * d * nz - LIGHT[2]
                spec = np.clip(r, 0, 1) ** 14
                b = 0.1 + 0.8 * np.clip(d, 0, 1) ** 1.3 + 0.55 * spec
            # A cool rim of reflected light along edges turned away from the lamp.
            rim = np.clip((nx * 0.7 + ny * 0.2) * (1 - nz) - 0.25, 0, 1) * 0.5
            b = b + rim * 0.35 + shade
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

    def ellipse(self, c, rx, ry, mat, z, part, layer=0, shade=0.0, flat=False, angle=0.0, max_y=None, min_x=None, max_x=None):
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
        nx = -gx * SS * round_px * 0.9; ny = -gy * SS * round_px * 0.9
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
        """Ramp index per pixel (with a little ordered dithering between tones)."""
        idx = np.full(self.m.shape, -1, np.int16)
        by = np.tile(BAYER, (self.h // 4 + 1, self.w // 4 + 1))[:self.h, :self.w]
        for k in np.unique(self.m[self.m >= 0]):
            name = MAT_NAMES[k]
            n = len(RAMPS[name])
            sel = self.m == k
            f = np.clip(self.b, 0, 1.2) * (n - 1)
            dither = 0.0 if name in METALS else by * 0.55
            i = np.clip(np.floor(f + 0.5 + dither), 0, n - 1)
            idx[sel] = i[sel]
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

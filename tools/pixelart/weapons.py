"""Weapons in hand: what each looks like, and how it is held in every pose.

A weapon is drawn in its own coordinates, t along it from the grip (the fist sits at t = 0,
the business end at +t) and s across it, then laid into the frame at the weapon hand along a
direction picked per animation frame (grip()). The same drawing makes the sprite you pick up
and throw (tools/pixelart/items.py), so a dropped sword is the sword he carried.

Kinds (the human "weapon" layer's tier is the index in TIERS):
  sword      an arming sword: straight double-edged blade, cross guard, wheel pommel
  falchion   a heavy single-edged blade widening to a clipped point
  axe        a bearded axe on a short haft
  mace       a flanged iron mace
  cudgel     a knotted wooden club with an iron band
  spear      a boar spear, held upright at rest and levelled to attack
  sergeant   a longer sword with a gilt guard and pommel and a blue grip: the sergeant's
  short_spear  the Shieldbearer's: shorter, held overhand behind the shield
  crossbow   levelled in both hands, with a short sword in its scabbard on the hip
  club       the Gaoler's heavy iron-banded club
  hammer     the Furnace Hand's smith's hammer
  tongs      or a smith's tongs, a glowing bar of iron in the jaws
  glass      the Rift-Touched's jagged Rift-glass blade, grown out of his forearm
No religious imagery: guards and pommels are plain wheels, discs and bars.
"""
import math
from sprite_engine import put, col

TIERS = [None, "sword", "falchion", "axe", "mace", "cudgel", "spear", "sergeant", "short_spear", "crossbow"]
BLADES = ("sword", "falchion", "sergeant")             # the ones a guard can drop for you to throw
POLES = ("spear", "short_spear")


# --- Shapes ------------------------------------------------------------------------------------------
def draw(F, kind, grip, u, z, k=1.0, fs=1.0, layer=1, part="wpn"):
    """Lay weapon `kind` into frame F: fist at `grip`, pointing along unit vector `u`, at depth z.
    k scales the whole weapon (a brute's club is bigger), fs shortens it along u (pointing
    towards or away from you)."""
    ux, uy = u
    wx, wy = -uy, ux

    def P(t, s=0.0):
        return (grip[0] + ux * t * fs * k + wx * s * k, grip[1] + uy * t * fs * k + wy * s * k)

    def poly(pts, mat, dz, name, **kw):
        F.polygon([P(t, s) for t, s in pts], mat, z + dz, part + name, layer, **kw)

    def cap(a, b, ra, rb, mat, dz, name, **kw):
        F.capsule(P(*a), P(*b), ra * k, rb * k, mat, z + dz, part + name, layer, **kw)

    def ell(c, r, mat, dz, name):
        F.ellipse(P(*c), r * k, r * k, mat, z + dz, part + name, layer)

    if kind in ("sword", "sergeant"):
        L = 13.5 if kind == "sword" else 15.0
        poly([(1.8, -0.95), (L - 1.6, -0.75), (L + 0.2, 0.0), (L - 1.6, 0.75), (1.8, 0.95)], "iron", 0.05, "blade", round_px=0.4, curve=0.5)
        g = "dark_iron" if kind == "sword" else "gold"
        w = 2.9 if kind == "sword" else 3.4
        cap((1.3, -w), (1.3, w), 0.65, 0.65, g, 0.15, "guard")
        cap((-2.6, 0.0), (0.9, 0.0), 0.8, 0.75, "dark_leather" if kind == "sword" else "woad", 0.1, "grip")
        ell((-3.4, 0.0), 1.05 if kind == "sword" else 1.25, "bronze" if kind == "sword" else "gold", 0.12, "pommel")
    elif kind == "longsword":
        # A hand-and-a-half sword of Fiore's day: a long straight blade, straight quillons, a grip
        # long enough for both fists, a pear-shaped pommel.
        poly([(1.9, -1.0), (21.0, -0.7), (23.2, 0.0), (21.0, 0.7), (1.9, 1.0)], "iron", 0.05, "blade", round_px=0.4, curve=0.5)
        cap((1.3, -3.8), (1.3, 3.8), 0.65, 0.65, "dark_iron", 0.15, "guard")
        cap((-5.6, 0.0), (0.9, 0.0), 0.8, 0.75, "dark_leather", 0.1, "grip")
        ell((-6.6, 0.0), 1.2, "dark_iron", 0.12, "pommel")
    elif kind == "falchion":
        poly([(1.8, -0.95), (9.6, -1.8), (12.2, -1.6), (12.8, 0.1), (11.5, 0.9), (1.8, 0.95)], "iron", 0.05, "blade", round_px=0.4, curve=0.4)
        cap((1.3, -2.4), (1.3, 2.4), 0.6, 0.6, "dark_iron", 0.15, "guard")
        cap((-2.4, 0.0), (0.9, 0.0), 0.8, 0.75, "dark_leather", 0.1, "grip")
        ell((-3.1, 0.0), 0.95, "dark_iron", 0.12, "pommel")
    elif kind == "axe":
        cap((-3.2, 0.0), (10.6, 0.0), 0.7, 0.7, "wood", 0.0, "haft")
        poly([(7.6, -0.7), (8.2, -2.0), (7.4, -4.7), (11.3, -4.3), (10.9, -0.7)], "iron", 0.1, "head", round_px=0.5, curve=0.3)
        cap((9.2, 0.4), (9.6, 1.5), 0.7, 0.6, "dark_iron", 0.1, "poll")
    elif kind == "mace":
        cap((-3.2, 0.0), (8.4, 0.0), 0.65, 0.65, "wood", 0.0, "haft")
        cap((-3.0, 0.0), (-0.6, 0.0), 0.8, 0.8, "dark_leather", 0.05, "grip")
        ell((9.6, 0.0), 1.9, "iron", 0.1, "head")
        for sgn in (-1, 1):
            poly([(8.4, sgn * 1.2), (9.6, sgn * 3.0), (10.8, sgn * 1.2)], "iron", 0.12, "flange%d" % sgn, round_px=0.4)
    elif kind in ("cudgel", "club"):
        L = 10.5 if kind == "cudgel" else 12.5
        cap((-3.0, 0.0), (L, 0.0), 0.75, 1.9 if kind == "cudgel" else 2.4, "old_wood", 0.0, "club", shade=0.05)
        cap((L - 3.2, -1.9), (L - 3.2, 1.9), 0.55, 0.55, "dark_iron", 0.1, "band")
        if kind == "club":
            cap((L - 6.0, -1.6), (L - 6.0, 1.6), 0.5, 0.5, "dark_iron", 0.1, "band2")
    elif kind in POLES:
        # Held near the middle of the shaft, so the head isn't out past the frame on a lunge.
        back, L = (-18.0, 7.5) if kind == "spear" else (-13.0, 6.5)
        cap((back, 0.0), (L, 0.0), 0.6, 0.6, "wood", 0.0, "shaft")
        cap((L - 0.6, 0.0), (L + 0.6, 0.0), 0.85, 0.8, "dark_iron", 0.08, "socket")
        poly([(L + 0.3, -1.35), (L + 2.2, -1.2), (L + 4.6, 0.0), (L + 2.2, 1.2), (L + 0.3, 1.35)], "iron", 0.1, "head", round_px=0.4, curve=0.5)
        if kind == "spear":
            cap((L - 0.2, -2.0), (L - 0.2, 2.0), 0.45, 0.45, "dark_iron", 0.09, "lugs")      # boar-spear lugs
    elif kind == "crossbow":
        cap((-3.5, 0.0), (8.5, 0.0), 0.9, 0.75, "wood", 0.0, "stock")
        poly([(6.4, -5.2), (7.6, -5.0), (8.3, 0.0), (7.6, 5.0), (6.4, 5.2), (7.2, 0.0)], "iron", 0.1, "prod", round_px=0.4)
        cap((6.6, -5.0), (3.2, 0.0), 0.3, 0.3, "linen", 0.05, "string_a")
        cap((6.6, 5.0), (3.2, 0.0), 0.3, 0.3, "linen", 0.05, "string_b")
    elif kind == "hammer":
        cap((-3.0, 0.0), (8.8, 0.0), 0.65, 0.65, "wood", 0.0, "haft")
        poly([(8.0, -1.6), (10.6, -1.6), (10.6, 3.2), (8.0, 3.2)], "dark_iron", 0.1, "head", round_px=0.6, curve=0.3)
    elif kind == "tongs":
        for sgn in (-1, 1):
            cap((-3.0, sgn * 0.5), (6.0, sgn * 0.4), 0.45, 0.45, "dark_iron", 0.0, "arm%d" % sgn)
            cap((6.0, sgn * 0.4), (9.6, sgn * 1.3), 0.5, 0.5, "dark_iron", 0.05, "jaw%d" % sgn)
        cap((6.2, 0.0), (6.2, 0.0), 0.7, 0.7, "dark_iron", 0.1, "rivet")
        cap((9.4, -2.6), (10.4, 2.6), 0.8, 0.8, "molten", 0.15, "bar")       # a bar of hot iron in the jaws
    elif kind == "glass":
        # Jagged shards of Rift-glass grown out of the forearm and past the fist.
        poly([(-4.0, -1.2), (1.5, -1.6), (4.5, -2.6), (6.0, -1.0), (10.8, -1.8), (13.0, 0.0), (8.5, 1.4),
              (5.0, 2.2), (2.5, 1.0), (-4.0, 1.2)], "rift", 0.1, "glass", round_px=0.5, curve=0.6, shade=-0.1)
        poly([(2.0, -0.4), (6.5, -0.6), (10.8, -0.2), (6.0, 0.6)], "rift", 0.2, "core", round_px=0.3, flat=True, shade=0.3)


def details(img, kind, grip, u, k=1.0, fs=1.0, on=None):
    """Hand-placed touches after rendering: a bright fuller down a blade, glints, rivets."""
    ux, uy = u
    wx, wy = -uy, ux

    def P(t, s=0.0):
        return (grip[0] + ux * t * fs * k + wx * s * k, grip[1] + uy * t * fs * k + wy * s * k)

    def p(t, s, c):
        x, y = P(t, s)
        xi, yi = int(round(x)), int(round(y))
        if 0 <= yi < img.shape[0] and 0 <= xi < img.shape[1] and img[yi, xi, 3] and (on is None or on[yi, xi]):
            put(img, x, y, c)

    if kind in ("sword", "sergeant", "falchion", "longsword") and fs > 0.55:
        L = {"sword": 11.5, "sergeant": 13.0, "falchion": 9.0, "longsword": 20.0}[kind]
        t = 2.6
        while t < L:
            p(t, -0.1 if kind != "falchion" else 0.4, col("iron", 6))
            t += 0.5
    elif kind in ("axe",):
        p(10.6, -3.6, col("iron", 6))
    elif kind == "glass":
        p(9.5, -0.4, col("rift", 5)); p(4.0, -1.2, col("rift", 5))


# --- How it is held ---------------------------------------------------------------------------------
# Profile (facing right): the weapon's absolute angle on screen, 0 = straight ahead, +pi/2 =
# point down, -pi/2 = point up. None = along the forearm. Per animation, per frame.
_SIDE = {
    "idle": [1.05] * 4,
    "kick": [1.0] * 4,
    "strike": [-2.05, 0.68, 1.0],                    # cocked back over the shoulder, then a descending cut
    "slash": [-2.35, -0.75, 0.55, 1.2],              # raised behind the head, swept over and down
    "thrust": [0.05, 0.0, 0.0, 0.35],                # level throughout: a lunge
    "smash": [-2.6, -2.4, 0.55, 1.15],               # up behind the head, then hammered down
    "held": [-0.5, 0.9, -1.3, 0.4],                  # flailing in a loose grip
    "tumble": [-2.1, -0.4, 2.4, 1.0],                # flung about
}
_SIDE_POLE = {
    "idle": [-1.48] * 4, "walk": [-1.45] * 8, "crouch": [-1.2] * 4, "kick": [-1.45] * 4,
    "strike": [-0.1, 0.3, 0.35], "slash": [-0.5, -0.1, 0.25, 0.45],
    "thrust": [0.1, 0.0, 0.0, 0.2], "smash": [-0.8, -0.85, 0.5, 0.6],
}
# Facing you ("down") or away ("up"): a screen direction (x outward from the body, y down),
# a length factor (foreshortening when it points at or away from you), and whether it
# points along the line of sight (then y flips for "up": "at you" is up the screen from behind).
_FRONT = {
    "idle": [(0.3, 1.0, 0.95, False)] * 4,
    "walk": [(0.25, 1.0, 0.95, False)] * 8,
    "crouch": [(0.45, 1.0, 0.9, False)] * 4,
    "kick": [(0.45, 1.0, 0.95, False)] * 4,
    "strike": [(0.35, -1.0, 0.8, False), (-0.55, 1.0, 0.8, False), (-0.45, 1.0, 0.85, False)],
    "slash": [(0.6, -1.0, 0.9, False), (-1.0, -0.25, 0.95, False), (-1.0, 0.65, 0.95, False), (-0.3, 1.0, 0.8, False)],
    "thrust": [(0.1, 1.0, 0.5, True), (0.0, 1.0, 0.42, True), (0.0, 1.0, 0.42, True), (0.2, 1.0, 0.7, True)],
    "smash": [(0.25, -1.0, 0.75, False), (0.2, -1.0, 0.75, False), (-0.45, 1.0, 0.85, False), (0.2, 1.0, 0.8, False)],
    "held": [(1.0, -0.3, 1.0, False), (0.6, 1.0, 1.0, False), (1.0, 0.4, 1.0, False), (0.2, 1.0, 1.0, False)],
    "tumble": [(1.0, -1.0, 1.0, False), (1.0, 0.2, 1.0, False), (-0.5, -1.0, 1.0, False), (1.0, 1.0, 1.0, False)],
}
_FRONT_POLE = {
    "idle": [(0.08, -1.0, 0.95, False)] * 4, "walk": [(0.08, -1.0, 0.95, False)] * 8,
    "crouch": [(0.25, -1.0, 0.9, False)] * 4, "kick": [(0.1, -1.0, 0.95, False)] * 4,
    "strike": [(0.4, 0.3, 0.8, False), (-0.45, 1.0, 0.8, False), (-0.35, 1.0, 0.85, False)],
    "slash": [(0.5, -1.0, 0.8, False), (0.0, 1.0, 0.45, True), (-0.3, 1.0, 0.5, True), (0.0, 1.0, 0.6, True)],
    "thrust": [(0.5, -0.6, 0.85, False), (-0.3, 1.0, 0.9, False), (-0.3, 1.0, 0.9, False), (0.1, 1.0, 0.75, False)],
    "smash": [(0.1, -1.0, 0.6, False), (0.1, -1.0, 0.6, False), (-0.4, 1.0, 0.8, False), (0.1, 1.0, 0.6, True)],
}


def _norm(x, y):
    L = math.hypot(x, y) or 1.0
    return (x / L, y / L)


def weapon_arm(J):
    """The weapon arm: the near one in profile; facing you the screen's left, from behind the right."""
    arms = [l for l in J["limbs"] if l["kind"] == "arm"]
    for a in arms:
        if a.get("weapon"):
            return a
    d = J["dir"]
    want = "near" if d == "right" else ("l" if d == "down" else "r")
    for a in arms:
        if a["slot"] == want:
            return a
    return arms[0]


REST = ("idle", "walk", "crouch", "kick")


def grip(J, kind):
    """(weapon origin, unit direction, foreshortening, depth) for `kind` in this frame. The
    origin is the fist, except for a spear at rest: held low on the shaft, standing beside
    him with its head above his helmet."""
    hand, u, fs, z = _grip(J, kind)
    if kind in POLES and J["anim"] in REST:
        slide = 14.0 if kind == "spear" else 10.0
        hand = (hand[0] + u[0] * slide * fs, hand[1] + u[1] * slide * fs)
    elif kind in POLES and J["anim"] in ("thrust", "strike") and J["dir"] == "right":
        hand = (hand[0] - u[0] * 4.0 * fs, hand[1] - u[1] * 4.0 * fs)   # the lunge drives the shaft through his fist
    return hand, u, fs, z


def _grip(J, kind):
    d, anim, f = J["dir"], J["anim"], J["f"]
    A = weapon_arm(J)
    hand, elbow = A["hand"], A["elbow"]
    fore = _norm(hand[0] - elbow[0], hand[1] - elbow[1])
    pole = kind in POLES
    if kind == "crossbow":
        return _crossbow_grip(J, A)
    if d == "right":
        table = _SIDE_POLE if pole and anim in _SIDE_POLE else _SIDE
        if anim in table:
            a = table[anim][f]
        elif anim == "walk" or anim == "crouch":
            sw = J["p"]["arms"].get("b", ("swing", 0.0))[1] if "b" in J["p"]["arms"] else 0.0
            a = 1.15 - (sw if isinstance(sw, float) else 0.0) * 0.45
        else:
            a = math.atan2(fore[1], fore[0])
        u = (math.cos(a), math.sin(a))
        z = A["z"] + 0.15
        # Cocked or raised behind the head: behind the body.
        if anim in ("strike", "slash", "smash") and u[1] < -0.6 and u[0] < 0.2:
            z = -1.6
        return hand, u, 1.0, z
    out = -1 if A["slot"] == "l" else 1
    toward = 1 if d == "down" else -1
    table = _FRONT_POLE if pole and anim in _FRONT_POLE else _FRONT
    if anim in table:
        x, y, fs, sight = table[anim][f]
        if sight and d == "up":
            y = -y
        if d == "up" and anim in ("strike", "thrust", "smash") and x < 0:
            x = -x            # from behind, the cut comes down outside him, not hidden across his back
        if d == "up" and pole and anim in ("strike", "thrust", "smash") and f > 0:
            x, y, fs = 0.55, -1.0, 0.8   # from behind, a spear driven away from you shows past his shoulder
        u = _norm(x * out, y)
    else:
        u, fs = fore, 1.0
    z = A["z"] + 0.15 * toward
    if pole and anim in REST:
        z = A["z"] + 0.3 * toward           # stood upright beside him, in his fist
    elif u[1] < -0.5:
        z = -1.6 * toward if d == "down" else 1.4   # raised: behind your head facing you, in front of it from behind
    elif toward < 0:
        z = min(z, -0.4)                             # from behind, a weapon held in front of him is hidden by him
    return hand, u, fs, z


def _crossbow_grip(J, A):
    """Levelled in front at the weapon hand, pointing the way he faces (slightly down at rest)."""
    d, anim = J["dir"], J["anim"]
    hand = A["hand"]
    rest = anim in ("idle", "walk", "crouch", "kick")
    if d == "right":
        a = 0.35 if rest else 0.0
        return hand, (math.cos(a), math.sin(a)), 1.0, A["z"] + 0.2
    cx = J["chest"][0]
    at = ((hand[0] + cx) / 2.0, hand[1])
    if d == "down":
        return at, (0.0, 1.0), 0.32, 2.4
    return at, (0.0, -1.0), 0.32, -2.0


def sidearm(F, J, layer=1):
    """A short sword in its scabbard, hanging from the belt on the off-hand hip."""
    d = J["dir"]
    hx, hy = J["hip"]
    R = J["R"]
    if d == "right":
        top = (hx - 1.5, hy - 1.0)
        u = _norm(-0.55, 1.0)
        z = 0.9
    else:
        out = 1 if d == "down" else -1           # off-hand side: screen right facing you, left from behind
        top = (hx + out * (R["hip_hw"] + 1.6), hy - 1.0)
        u = _norm(out * 0.3, 1.0)
        z = 0.9 if d == "down" else -0.9
    k = 1.0

    def P(t, s=0.0):
        return (top[0] + u[0] * t + -u[1] * s, top[1] + u[1] * t + u[0] * s)
    F.capsule(P(1.0), P(9.5), 0.95, 0.8, "dark_leather", z, "scabbard", layer)
    F.capsule(P(9.2), P(10.2), 0.85, 0.8, "dark_iron", z + 0.05, "chape", layer)
    F.capsule(P(0.3, -2.0), P(0.3, 2.0), 0.55, 0.55, "dark_iron", z + 0.1, "sguard", layer)
    F.capsule(P(-2.8), P(0.0), 0.7, 0.7, "dark_leather", z + 0.08, "sgrip", layer)
    F.ellipse(P(-3.4), 0.9, 0.9, "bronze", z + 0.1, "spommel", layer)


def draw_held(F, J, kind, k=1.0, layer=1):
    hand, u, fs, z = grip(J, kind)
    draw(F, kind, hand, u, z, k, fs, layer)
    if kind == "crossbow":
        sidearm(F, J, layer)


def held_details(img, J, kind, k=1.0, on=None):
    hand, u, fs, z = grip(J, kind)
    details(img, kind, hand, u, k, fs, on)

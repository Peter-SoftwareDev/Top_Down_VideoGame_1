"""Skeletons and poses for the people of Gloamhold, and their bodies.

A rig (proportions) + a direction + an animation frame -> joint positions in pixels.
Directions: "down" (facing you), "up" (facing away), "right" (profile; left is mirrored in game).
Animations match scripts/CharacterSprite.gd: idle 4, walk 8, crouch 4, strike 3, kick 4,
slash 4, thrust 4, smash 4.
"""
import math
from sprite_engine import ik, lerp, add

DIRS = ["down", "up", "right"]
ANIMS = ["idle", "walk", "crouch", "strike", "kick", "slash", "thrust", "smash"]
NFRAMES = {"idle": 4, "walk": 8, "crouch": 4, "strike": 3, "kick": 4, "slash": 4, "thrust": 4, "smash": 4}

# Proportions in pixels. A human is about four and a half heads tall.
HUMAN = dict(FW=32, FH=44, cx=16.0, ground=42.0,
             head_r=(4.9, 5.3), head_y=10.0, neck=(14.2, 17.2),
             shoulder_y=17.6, shoulder_hw=5.6, chest_hw=6.0, waist_hw=4.7, hip_y=27.0, hip_hw=3.1,
             side_chest=4.0, side_waist=3.4,
             upper_arm=5.8, fore_arm=5.4, arm_r=(1.9, 1.5), hand_r=1.7,
             thigh=7.2, shin=6.6, leg_r=(2.4, 1.7), foot=(2.0, 1.4, 3.4))
# The Gaoler and other big men: heavier, a smaller head on wide shoulders.
BRUTE = dict(FW=40, FH=52, cx=20.0, ground=50.0,
             head_r=(4.8, 5.0), head_y=13.5, neck=(17.5, 20.0),
             shoulder_y=20.5, shoulder_hw=9.0, chest_hw=9.6, waist_hw=8.0, hip_y=33.0, hip_hw=4.6,
             side_chest=6.4, side_waist=6.0,
             upper_arm=7.4, fore_arm=7.0, arm_r=(3.1, 2.5), hand_r=2.6,
             thigh=8.6, shin=7.8, leg_r=(3.3, 2.5), foot=(2.8, 1.8, 4.2))
# Bosses: a head taller than a brute and broader still.
BOSS = dict(FW=52, FH=68, cx=26.0, ground=65.0,
            head_r=(6.0, 6.4), head_y=15.0, neck=(20.5, 24.0),
            shoulder_y=24.5, shoulder_hw=11.0, chest_hw=11.6, waist_hw=9.6, hip_y=41.0, hip_hw=5.6,
            side_chest=7.6, side_waist=7.0,
            upper_arm=9.6, fore_arm=9.0, arm_r=(3.6, 2.9), hand_r=3.1,
            thigh=11.4, shin=10.4, leg_r=(4.0, 3.0), foot=(3.4, 2.2, 5.2))
BLOAT = dict(BOSS, chest_hw=13.4, waist_hw=14.6, hip_hw=7.0, side_chest=10.0, side_waist=11.5,
             head_r=(6.8, 6.6), arm_r=(4.2, 3.4), leg_r=(4.8, 3.6), hand_r=3.5)


def pose(d, anim, f):
    """The pose parameters for one frame (independent of proportions)."""
    p = dict(bob=0.0, crouch=0.0, lean=0.0, twist=0.0,
             legs={}, arms={}, step=0.0, mouth=0)
    tau = math.tau
    if anim == "idle":
        p["bob"] = [0.0, 0.25, 0.55, 0.25][f]               # breathing
        p["arms"] = {"a": ("hang", 0.15 * math.sin(f / 4 * tau)), "b": ("hang", -0.15 * math.sin(f / 4 * tau))}
        p["legs"] = {"a": ("stand", 0.0), "b": ("stand", 0.0)}
    elif anim == "walk" or anim == "crouch":
        n = 8 if anim == "walk" else 4
        ph = f / n * tau
        s, c = math.sin(ph), math.cos(ph)
        amp = 1.0 if anim == "walk" else 0.55
        p["legs"] = {"a": ("walk", ph), "b": ("walk", ph + math.pi)}
        p["arms"] = {"a": ("swing", -s * amp), "b": ("swing", s * amp)}
        p["bob"] = (0.6 - 1.1 * s * s) if anim == "walk" else 0.0
        p["stride"] = amp
        if anim == "crouch":
            p["crouch"] = 1.0
            p["lean"] = 1.6
    elif anim == "strike":
        p["lean"] = [-0.8, 1.2, 1.0][f]
        p["arms"] = {"a": ("hang", 0.0), "w": ("strike", f)}
        p["legs"] = {"a": ("stand", 0.0), "b": ("stand", 0.0)}
        p["step"] = [0, 1.0, 1.0][f]
    elif anim == "kick":
        p["lean"] = [-0.8, -1.4, -1.6, -0.3][f]
        p["arms"] = {"a": ("swing", [0.4, 0.8, 0.8, 0.3][f]), "b": ("swing", [-0.4, -0.7, -0.7, -0.2][f])}
        p["legs"] = {"a": ("stand", 0.0), "k": ("kick", f)}
    elif anim == "slash":
        p["lean"] = [-0.9, 0.6, 1.2, 0.3][f]
        p["twist"] = [-1.0, 0.4, 1.0, 0.2][f]
        p["arms"] = {"a": ("swing", [-0.3, 0.4, 0.7, 0.2][f]), "w": ("slash", f)}
        p["legs"] = {"a": ("stand", 0.0), "b": ("stand", 0.0)}
        p["step"] = [0, 0.6, 1.0, 0.5][f]
    elif anim == "thrust":
        p["lean"] = [-1.0, 2.0, 2.0, 0.4][f]
        p["arms"] = {"a": ("thrust_off", f), "w": ("thrust", f)}
        p["legs"] = {"a": ("stand", 0.0), "b": ("stand", 0.0)}
        p["step"] = [0, 2.5, 2.5, 0.8][f]
    elif anim == "smash":
        p["lean"] = [-1.4, -0.6, 2.2, 1.0][f]
        p["crouch"] = [0.0, 0.0, 0.55, 0.3][f]
        p["arms"] = {"a": ("smash_off", f), "w": ("smash", f)}
        p["legs"] = {"a": ("stand", 0.0), "b": ("stand", 0.0)}
        p["step"] = [0, 0.4, 1.6, 1.0][f]
    return p


def skeleton(R, d, anim, f):
    """Joint positions and draw depths for one frame."""
    p = pose(d, anim, f)
    cx, G = R["cx"], R["ground"]
    crouch = p["crouch"]
    side = d == "right"
    lean = p["lean"]
    J = {"dir": d, "anim": anim, "f": f, "R": R, "p": p}
    drop = crouch * (R["hip_y"] - R["head_y"]) * 0.2      # how far the body sinks
    bob = p["bob"]
    lx = lean if side else 0.0                             # profile: lean forward/back
    ly = max(lean, 0) * 0.35 if not side else 0.0          # front: lean = a little dip
    up = drop + bob + ly

    hip_y = R["hip_y"] + up
    sh_y = R["shoulder_y"] + up
    step = p["step"]
    hip_x = cx + (step * 0.6 if side else 0.0)
    J["hip"] = (hip_x, hip_y)
    J["chest"] = (hip_x + lx * 0.8, sh_y)
    J["head"] = (hip_x + lx * 1.2, R["head_y"] + up)
    J["neck"] = (hip_x + lx * 1.0, R["neck"][0] + up)

    # --- shoulders and hips per side --------------------------------------------------------
    tw = p["twist"]
    if side:
        # Near (closer to the viewer: the right arm/leg when facing right) and far.
        J["sh_near"] = (J["chest"][0] - 0.6 - tw * 0.8, sh_y + 0.5)
        J["sh_far"] = (J["chest"][0] + 0.8 + tw * 0.6, sh_y - 0.3)
        J["hip_near"] = (hip_x - 0.5, hip_y)
        J["hip_far"] = (hip_x + 0.6, hip_y - 0.3)
    else:
        hw = R["shoulder_hw"]
        J["sh_l"] = (J["chest"][0] - hw + tw * 0.7, sh_y + (0.4 * tw if d == "down" else 0))
        J["sh_r"] = (J["chest"][0] + hw + tw * 0.7, sh_y - (0.4 * tw if d == "down" else 0))
        J["hip_l"] = (hip_x - R["hip_hw"], hip_y)
        J["hip_r"] = (hip_x + R["hip_hw"], hip_y)

    # Which skeleton limb plays which role. "w" is the weapon arm, "k" the kicking leg.
    if side:
        arm_slots = {"a": "far", "b": "near", "w": "near"}
        leg_slots = {"a": "far", "b": "near", "k": "near"}
    else:
        # Facing you, your weapon arm is on the screen's left; walking away, on the right.
        wa = "l" if d == "down" else "r"
        oa = "r" if d == "down" else "l"
        arm_slots = {"a": oa, "b": wa, "w": wa}
        leg_slots = {"a": oa, "b": wa, "k": wa}
    J["limbs"] = []

    # --- legs -------------------------------------------------------------------------------
    ua, sa = R["thigh"], R["shin"]
    for key, (kind, val) in p["legs"].items():
        slot = leg_slots[key]
        hip = J["hip_" + slot]
        if side:
            near = slot == "near"
            if kind == "stand":
                spread = (-1.2 if near else 1.4) - step * (0.4 if near else -0.6)
                foot = (hip[0] + spread, G - 0.3)
                knee_bend = 1
            elif kind == "walk":
                ph = val
                stride = p.get("stride", 1.0)
                th = 0.48 * stride * math.sin(ph)
                lift = max(0.0, math.cos(ph)) * 3.2 * stride
                foot = (hip[0] + math.sin(th) * (ua + sa) * 0.95, G - lift)
                knee_bend = 1
            else:  # kick
                th = [1.15, 1.5, 1.45, 0.55][val]
                ext = [0.62, 1.0, 1.0, 0.75][val]
                L = (ua + sa) * ext
                foot = (hip[0] + math.sin(th) * L, hip[1] + math.cos(th) * L)
                knee_bend = -1
            knee, foot = ik(hip, foot, ua, sa, -knee_bend)
            z = 0.6 if near else -0.6
        else:
            left = slot == "l"
            out = -1 if left else 1
            if kind == "stand":
                foot = (hip[0] + out * 0.8, G - 0.3)
                fwd = 0.0
            elif kind == "walk":
                ph = val
                stride = p.get("stride", 1.0)
                lift = max(0.0, math.sin(ph)) * 2.6 * stride
                fwd = math.cos(ph) * stride
                foot = (hip[0] + out * 0.6, G - lift + fwd * 0.9)
            else:  # kick: the foot comes at you (front) or away (back)
                lift = [5.5, 4.0, 4.0, 2.0][val]
                fwd = [1.0, 2.5, 2.5, 1.0][val]
                foot = (hip[0] + out * 0.3, G - lift + (fwd if d == "down" else -fwd * 0.6))
            if crouch:
                foot = (foot[0] + out * crouch * 0.6, foot[1])
            knee, foot = ik(hip, foot, ua, sa, 1 if left else -1)
            if crouch:
                knee = (knee[0] - out * crouch * 0.6, knee[1] + crouch * 0.8)
            z = 0.3 + (fwd * 0.4 if d == "down" else -fwd * 0.4)
        J["limbs"].append(dict(kind="leg", slot=slot, hip=hip, knee=knee, foot=foot, z=z))

    # --- arms -------------------------------------------------------------------------------
    a, b = R["upper_arm"], R["fore_arm"]
    for key, (kind, val) in p["arms"].items():
        slot = arm_slots[key]
        sh = J["sh_" + slot]
        if side:
            near = slot == "near"
            base_z = 1.2 if near else -1.2
            bend = 1   # elbows bow backwards (to the left of the screen when facing right)
            if kind == "hang":
                hand = (sh[0] + 0.4 + val, sh[1] + a + b - 1.2)
            elif kind == "swing":
                ang = -val * 0.55
                hand = (sh[0] + math.sin(-ang) * (a + b) * 0.95, sh[1] + math.cos(ang) * (a + b) * 0.92)
            else:
                hand, base_z = _attack_hand_side(kind, val, sh, a, b, near, base_z)
            elbow, hand = ik(sh, hand, a, b, bend)
            z = base_z
        else:
            left = slot == "l"
            out = -1 if left else 1
            toward = 1 if d == "down" else -1         # +z is toward the viewer
            if kind == "hang":
                hand = (sh[0] + out * (0.5 + val), sh[1] + a + b - 0.35)
                z = 0.2
            elif kind == "swing":
                # Swinging forward brings the hand up and toward the viewer (front view).
                fw = val * toward
                hand = (sh[0] + out * 0.4 - out * max(fw, 0) * 0.6, sh[1] + a + b - 0.5 - abs(val) * 1.5 + max(fw, 0) * 0.4)
                z = 0.2 + fw * 1.4
            else:
                hand, z = _attack_hand_front(kind, val, sh, a, b, out, toward, J)
            elbow, hand = ik(sh, hand, a, b, out)
        J["limbs"].append(dict(kind="arm", slot=slot, sh=sh, elbow=elbow, hand=hand, z=z,
                               weapon=(key == "w")))
    return J


def _attack_hand_side(kind, f, sh, a, b, near, base_z):
    L = a + b
    if kind == "strike":
        t = [(-3.5, 2.0), (L - 0.5, 1.0), (L - 1.5, 2.5)][f]
    elif kind == "slash":
        t = [(-4.0, -7.5), (L - 2.5, -3.0), (L - 3.0, 5.5), (3.0, L - 3.0)][f]
    elif kind == "thrust":
        t = [(-5.0, 3.0), (L + 1.0, 1.5), (L + 1.0, 1.5), (5.0, 4.0)][f]
    elif kind == "thrust_off":
        t = [(-3.0, 4.0), (L - 1.0, 2.5), (L - 1.0, 2.5), (4.0, 5.0)][f]
        return (sh[0] + t[0], sh[1] + t[1]), (-1.0 if not near else base_z)
    elif kind == "smash":
        t = [(-3.0, -L + 1.0), (1.0, -L + 0.5), (L - 2.0, L * 0.55), (4.0, L - 3.0)][f]
    elif kind == "smash_off":
        t = [(-2.0, -L + 2.0), (2.0, -L + 1.5), (L - 3.0, L * 0.6), (3.0, L - 3.0)][f]
        return (sh[0] + t[0], sh[1] + t[1]), (-1.0 if not near else base_z)
    else:
        t = (0.0, L)
    return (sh[0] + t[0], sh[1] + t[1]), base_z


def _attack_hand_front(kind, f, sh, a, b, out, toward, J):
    L = a + b
    cx = J["chest"][0]
    if kind == "strike":
        t = [(out * 1.0, -1.0, 0.6), (cx - sh[0] + out * 1.5, L - 3.5, 2.0), (cx - sh[0] + out * 2.0, L - 3.0, 1.8)][f]
    elif kind == "slash":
        t = [(out * 2.5, -L + 3.5, 0.5), (cx - sh[0] - out * 1.0, 1.5, 2.2), (cx - sh[0] - out * 5.5, L - 4.5, 2.0), (out * 0.5, L - 2.0, 0.6)][f]
    elif kind in ("thrust", "thrust_off"):
        t = [(out * 0.5, L - 5.0, 0.8), (cx - sh[0] + out * 1.5, L - 5.5, 2.6), (cx - sh[0] + out * 1.5, L - 5.5, 2.6), (out * 0.8, L - 3.0, 1.0)][f]
    elif kind in ("smash", "smash_off"):
        t = [(out * 0.5, -L + 1.0, -0.5), (cx - sh[0] + out * 1.5, -L + 0.5, 0.3), (cx - sh[0] + out * 1.5, L - 3.0, 2.6), (out * 0.5, L - 2.5, 1.0)][f]
    else:
        t = (0.0, L, 0.0)
    return (sh[0] + t[0], sh[1] + t[1]), t[2] * toward

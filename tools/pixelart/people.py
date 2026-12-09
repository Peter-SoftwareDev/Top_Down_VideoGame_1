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

# Proportions in pixels, measured from real landmarks (chin, acromion, hip joint, knee,
# ankle) and scaled to the body below the chin; only the head is drawn a little large, for
# readability. A grown man is about five heads tall here: shoulders clearly wider than the
# chest (the arms hang outside the trunk, so there is daylight between arm and waist), a
# visible neck, the hanging hand reaching mid-thigh, long legs.
HUMAN = dict(FW=32, FH=44, cx=16.0, ground=42.0,
             head_r=(3.05, 3.6), head_y=7.9, neck=(11.0, 13.0),
             shoulder_y=13.5, shoulder_hw=4.9, chest_hw=3.85, waist_hw=3.0, hip_y=24.0, hip_hw=2.45,
             side_chest=3.1, side_waist=2.55,
             upper_arm=6.3, fore_arm=6.1, arm_r=(1.4, 0.95), hand_r=1.1,
             thigh=9.0, shin=8.6, leg_r=(2.0, 1.0), foot=(1.5, 1.0, 3.0))
# The Gaoler and other big men: heavier, thick-necked, broad.
BRUTE = dict(FW=40, FH=52, cx=20.0, ground=50.0,
             head_r=(3.9, 4.2), head_y=10.8, neck=(14.6, 17.6),
             shoulder_y=17.6, shoulder_hw=7.4, chest_hw=6.6, waist_hw=6.0, hip_y=30.2, hip_hw=3.8,
             side_chest=5.2, side_waist=5.0,
             upper_arm=7.8, fore_arm=7.2, arm_r=(2.3, 1.55), hand_r=1.8,
             thigh=10.4, shin=9.4, leg_r=(2.9, 1.6), foot=(2.1, 1.4, 3.6))
# Bosses: a head taller than a brute.
BOSS = dict(FW=52, FH=68, cx=26.0, ground=65.0,
            head_r=(4.4, 5.0), head_y=12.0, neck=(16.8, 20.6),
            shoulder_y=20.8, shoulder_hw=9.0, chest_hw=7.9, waist_hw=6.8, hip_y=38.6, hip_hw=4.8,
            side_chest=6.2, side_waist=5.8,
            upper_arm=10.0, fore_arm=9.3, arm_r=(2.8, 1.85), hand_r=2.2,
            thigh=13.6, shin=12.6, leg_r=(3.4, 2.0), foot=(2.7, 1.8, 4.4))


def _foot_room(R, dy=1.0):
    """Stand every figure a pixel above the bottom of its frame, so the outline under the
    soles isn't cut off (the game lowers the sprite by the same pixel: see `lift`)."""
    for k in ("head_y", "shoulder_y", "hip_y", "ground"):
        R[k] -= dy
    R["neck"] = (R["neck"][0] - dy, R["neck"][1] - dy)


for _R in (HUMAN, BRUTE, BOSS):
    _foot_room(_R)
BLOAT = dict(BOSS, chest_hw=10.4, waist_hw=11.6, hip_hw=5.8, side_chest=8.0, side_waist=9.6,
             head_r=(5.0, 5.0), arm_r=(3.4, 2.4), leg_r=(4.0, 2.6), hand_r=2.6)


def pose(d, anim, f):
    """The pose parameters for one frame (independent of proportions)."""
    p = dict(bob=0.0, crouch=0.0, lean=0.0, twist=0.0,
             legs={}, arms={}, step=0.0, mouth=0, hipshift=0.0, sway=0.0, trail=0.0, blink=False, breath=0.0)
    tau = math.tau
    if anim == "idle":
        p["breath"] = [0.0, 0.3, 0.5, 0.3][f]               # the chest and shoulders rise; the hips stay put
        p["arms"] = {"a": ("hang", 0.1 * math.sin(f / 4 * tau)), "b": ("hang", -0.1 * math.sin(f / 4 * tau))}
        p["legs"] = {"a": ("stand", 0.0), "b": ("rest", 0.0)}    # weight on one leg, the other at ease
        p["hipshift"] = 0.7                                  # contrapposto: see skeleton()
        p["sway"] = 0.3 * math.sin(f / 4 * tau - 0.8)        # a cloak stirs as he breathes
        p["blink"] = f == 2
    elif anim == "walk" or anim == "crouch":
        n = 8 if anim == "walk" else 4
        ph = f / n * tau
        s, c = math.sin(ph), math.cos(ph)
        amp = 1.0 if anim == "walk" else 0.55
        p["legs"] = {"a": ("walk", ph), "b": ("walk", ph + math.pi)}
        p["arms"] = {"a": ("swing", -s * amp), "b": ("swing", s * amp)}
        # The body rises on the passing pose (legs crossing) and sinks on contact. In profile the
        # legs cross when sin = 0; facing you or away, the lifted leg passes when sin = +-1.
        if anim == "walk":
            p["bob"] = (-0.6 + 1.1 * s * s) if d == "right" else (0.6 - 1.1 * s * s)
        # Cloth trails the body: the sway lags the stride by a beat.
        p["sway"] = math.sin(ph - 1.0) * (1.0 if anim == "walk" else 0.5)
        p["trail"] = 1.0 if anim == "walk" else 0.4
        p["stride"] = amp
        if anim == "crouch":
            p["crouch"] = 1.0
            p["lean"] = 1.6
    elif anim == "strike":
        p["lean"] = [-0.8, 1.2, 1.0][f]
        p["arms"] = {"a": ("hang", 0.0), "w": ("strike", f)}
        p["legs"] = {"a": ("brace", 1), "b": ("brace", -1)}
        p["step"] = [0, 1.0, 1.0][f]
        p["crouch"] = [0.1, 0.2, 0.15][f]
    elif anim == "kick":
        p["lean"] = [-0.8, -1.4, -1.6, -0.3][f]
        p["arms"] = {"a": ("swing", [0.4, 0.8, 0.8, 0.3][f]), "b": ("swing", [-0.4, -0.7, -0.7, -0.2][f])}
        p["legs"] = {"a": ("stand", 0.0), "k": ("kick", f)}
    elif anim == "slash":
        p["lean"] = [-0.9, 0.6, 1.2, 0.3][f]
        p["twist"] = [-1.0, 0.4, 1.0, 0.2][f]
        p["arms"] = {"a": ("swing", [-0.3, 0.4, 0.7, 0.2][f]), "w": ("slash", f)}
        p["legs"] = {"a": ("brace", 1), "b": ("brace", -1)}
        p["step"] = [0, 0.6, 1.0, 0.5][f]
        p["crouch"] = [0.15, 0.2, 0.3, 0.15][f]
    elif anim == "thrust":
        p["lean"] = [-1.0, 2.0, 2.0, 0.4][f]
        p["arms"] = {"a": ("thrust_off", f), "w": ("thrust", f)}
        p["legs"] = {"a": ("brace", 1), "b": ("brace", -1)}
        p["step"] = [0, 2.5, 2.5, 0.8][f]
        p["crouch"] = [0.2, 0.4, 0.4, 0.15][f]
    elif anim == "smash":
        p["lean"] = [-1.4, -0.6, 2.2, 1.0][f]
        p["crouch"] = [0.0, 0.0, 0.55, 0.3][f]
        p["arms"] = {"a": ("smash_off", f), "w": ("smash", f)}
        p["legs"] = {"a": ("brace", 1), "b": ("brace", -1)}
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
    # Attacks throw the cloth the other way from the lunge.
    sway = p["sway"] - (p["lean"] * 0.45 if anim not in ("idle", "walk", "crouch") else 0.0)
    J["sway"] = sway
    J["trail"] = p["trail"] + (max(p["lean"], 0) * 0.5 if anim not in ("idle", "walk", "crouch") else 0.0)
    J["blink"] = p["blink"]
    drop = crouch * (R["hip_y"] - R["head_y"]) * 0.2      # how far the body sinks
    bob = p["bob"]
    lx = lean if side else 0.0                             # profile: lean forward/back
    ly = max(lean, 0) * 0.35 if not side else 0.0          # front: lean = a little dip
    up = drop + bob + ly
    breath = p["breath"]

    hip_y = R["hip_y"] + up
    sh_y = R["shoulder_y"] + up - breath * 0.6
    step = p["step"]
    hs = p["hipshift"] if not side else 0.0
    # Contrapposto. The weight leg is the figure's left: the screen's right facing you, the
    # screen's left from behind (wx). The pelvis slides over the weight leg and that hip rises;
    # the shoulders tilt the other way and the head settles over the weight foot.
    wx = 1 if d == "down" else -1
    hip_x = cx + (step * 0.6 if side else 0.0) + hs * wx
    J["hip"] = (hip_x, hip_y)
    # In profile the spine is an S: chest carried a little forward of the hips, the head
    # forward of the shoulders on its neck.
    sc = R["head_r"][0] / 3.2
    curve = (0.5 * sc, 0.7 * sc) if side else (0.0, 0.0)
    J["chest"] = (hip_x + lx * 0.8 + curve[0], sh_y)
    J["head"] = (hip_x + lx * 1.2 + curve[1], R["head_y"] + up - breath * 0.5)
    J["neck"] = (hip_x + lx * 1.0 + curve[0], R["neck"][0] + up - breath * 0.55)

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
        tilt = hs * 0.55 * wx                  # > 0: the screen-right hip is the higher one
        J["chest"] = (J["chest"][0] - hs * 0.55 * wx, J["chest"][1])    # the rib cage swings back over the centre
        J["head"] = (J["head"][0] - hs * 0.35 * wx, J["head"][1])
        J["neck"] = (J["neck"][0] - hs * 0.45 * wx, J["neck"][1])
        J["sh_l"] = (J["chest"][0] - hw + tw * 0.7, sh_y + (0.4 * tw if d == "down" else 0) - tilt * 0.8)
        J["sh_r"] = (J["chest"][0] + hw + tw * 0.7, sh_y - (0.4 * tw if d == "down" else 0) + tilt * 0.8)
        J["hip_l"] = (hip_x - R["hip_hw"], hip_y + tilt)
        J["hip_r"] = (hip_x + R["hip_hw"], hip_y - tilt)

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
            if kind in ("stand", "rest"):
                spread = (-1.2 if near else 1.4) - step * (0.4 if near else -0.6)
                if kind == "rest":
                    spread += 0.8
                foot = (hip[0] + spread, G - 0.3 - (0.4 if kind == "rest" else 0))
                knee_bend = 1
            elif kind == "brace":
                # A fighting stance: the lead foot steps in (further on a lunge), the rear
                # foot braced behind. Knees soften with the crouch.
                if val > 0:
                    foot = (hip[0] + 2.8 + step * 1.0, G - 0.3)
                else:
                    foot = (hip[0] - 2.6 - step * 0.45, G - 0.3)
                knee_bend = 1
            elif kind == "walk":
                ph = val
                stride = p.get("stride", 1.0)
                # A walking step is about two thirds of a leg long, not a lunge. The swinging
                # foot clears the ground most just after it passes the standing leg.
                th = 0.36 * stride * math.sin(ph)
                lift = max(0.0, math.cos(ph - 0.35)) ** 1.5 * 3.0 * stride
                foot = (hip[0] + math.sin(th) * (ua + sa) * 0.95, G - lift)
                # Heel strike (toe up) as the foot lands in front; toe-off (heel up) behind.
                pitch = 0.45 * math.sin(ph) * max(0.0, 1.0 - abs(math.cos(ph)) * 1.6) * stride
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
                # The weight leg slants in so its foot sits under the body's centre of gravity.
                foot = (hip[0] + out * (0.4 - 2.0 * p["hipshift"]), G - 0.3)
                fwd = 0.0
            elif kind == "rest":
                # The free leg: its hip dropped, knee soft and turned in, the foot set out to the
                # side and a little forward.
                foot = (hip[0] + out * 1.5, G - 0.3 + (0.7 if d == "down" else -0.5))
                fwd = 0.5
            elif kind == "brace":
                # Feet a little wider; the lead foot forward (towards you, or away from behind),
                # the rear one back.
                towards = 1 if d == "down" else -1
                if val > 0:
                    foot = (hip[0] + out * 1.0, G - 0.3 + towards * (0.8 + step * 0.35))
                    fwd = 0.6
                else:
                    foot = (hip[0] + out * 1.0, G - 0.3 - towards * 0.7)
                    fwd = -0.4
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
            # Seen from the front a bending leg doesn't bow sideways: the knee comes towards
            # (or away from) you, so the thigh looks shorter and the knee sits a touch lower.
            dist = math.hypot(foot[0] - hip[0], foot[1] - hip[1])
            slack = max(0.0, ua + sa - dist)
            knee = lerp(hip, foot, ua / (ua + sa))
            knee = (knee[0] + out * (0.25 + crouch * 0.9) - (out * 0.6 if kind == "rest" else 0.0),
                    knee[1] + slack * 0.25 - crouch * 0.6)
            fwd += slack * 0.15
            z = 0.3 + (fwd * 0.4 if d == "down" else -fwd * 0.4)
        J["limbs"].append(dict(kind="leg", slot=slot, hip=hip, knee=knee, foot=foot, z=z,
                               pitch=pitch if (side and kind == "walk") else 0.0))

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
                # Hanging at the side of the thigh, wrist level with the crotch.
                hand = (sh[0] + 1.1 + val, sh[1] + a + b - 0.9)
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
                # Hanging arms are nearly straight; the forearm angles a little away from the
                # body at the elbow (the carrying angle), so the hand ends just outside the shoulder line.
                hand = (sh[0] + out * (0.85 + val), sh[1] + a + b - 0.3)
                z = 0.85          # beside and a little in front of the trunk: a contact line separates them
            elif kind == "swing":
                # Seen from the front an arm swinging towards you foreshortens: the hand rises
                # a little and comes in front of the hip, the elbow bending. Swinging away it
                # stays nearly straight and slips behind the hip. Never both hands up at once.
                fw = val * toward
                fwd_, back_ = max(fw, 0.0), max(-fw, 0.0)
                hand = (sh[0] + out * (0.85 - fwd_ * 0.9 + back_ * 0.1), sh[1] + a + b - 0.3 - fwd_ * 2.0 - back_ * 0.6)
                z = 0.85 + fw * 1.4
            else:
                hand, z = _attack_hand_front(kind, val, sh, a, b, out, toward, J)
            # Elbows bow outward, away from the body, never in towards it. When the arm swings
            # towards or away from the viewer the bend is mostly in depth, so on screen the elbow
            # stays close to the line from shoulder to hand (foreshortened, not splayed).
            elbow, hand = ik(sh, hand, a, b, -out)
            if kind in ("hang", "swing"):
                elbow = lerp(lerp(sh, hand, a / (a + b)), elbow, 0.4)
            elif kind in ("strike", "thrust", "thrust_off"):
                elbow = lerp(lerp(sh, hand, a / (a + b)), elbow, 0.55)   # drawn back in depth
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
        t = [(-2.6, -L * 0.62), (0.4, -L * 0.7), (L - 2.0, L * 0.55), (4.0, L - 3.0)][f]
    elif kind == "smash_off":
        t = [(-1.8, -L * 0.58), (1.2, -L * 0.66), (L - 3.0, L * 0.6), (3.0, L - 3.0)][f]
        return (sh[0] + t[0], sh[1] + t[1]), (-1.0 if not near else base_z)
    else:
        t = (0.0, L)
    return (sh[0] + t[0], sh[1] + t[1]), base_z


def _attack_hand_front(kind, f, sh, a, b, out, toward, J):
    L = a + b
    cx = J["chest"][0]
    if kind == "strike":
        # Wind-up: the fist drawn back beside the ribs (not up in front of the face).
        t = [(out * 0.7, L * 0.45, -0.8), (cx - sh[0] + out * 1.5, L - 3.5, 2.0), (cx - sh[0] + out * 2.0, L - 3.0, 1.8)][f]
    elif kind == "slash":
        t = [(out * 1.6, -L * 0.42, -0.4), (cx - sh[0] - out * 1.0, 1.5, 2.2), (cx - sh[0] - out * 5.5, L - 4.5, 2.0), (out * 0.5, L - 2.0, 0.6)][f]
    elif kind in ("thrust", "thrust_off"):
        t = [(out * 0.5, L - 5.0, 0.8), (cx - sh[0] + out * 1.5, L - 5.5, 2.6), (cx - sh[0] + out * 1.5, L - 5.5, 2.6), (out * 0.8, L - 3.0, 1.0)][f]
    elif kind in ("smash", "smash_off"):
        # Two hands gathered above the head, elbows out, then brought down together.
        t = [(cx - sh[0] + out * 1.3, -L * 0.8, -0.3), (cx - sh[0] + out * 0.9, -L * 0.86, -0.3),
             (cx - sh[0] + out * 1.5, L - 3.0, 2.6), (out * 0.5, L - 2.5, 1.0)][f]
    else:
        t = (0.0, L, 0.0)
    return (sh[0] + t[0], sh[1] + t[1]), t[2] * toward

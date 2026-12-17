extends "res://scripts/Enemy.gd"
## SHIELDBEARER: a heavy shield blocks anything from the front.
##
## Slashes from the front are BLOCKED (you're shoved back). Kick him from the front to knock
## the shield aside and break his guard for a few seconds; or get round him; or bring a maul.

const GUARD_BROKEN_TIME := 3.0

var guard_up := true
var _broken_t := 0.0

func _ready() -> void:
	pay_weight = 1.5
	radius = 15.0
	heavy = true
	conductive = true   # Iron shield and mail: Rift lightning loves him.
	walk_speed = 55.0
	chase_speed = 95.0
	footing_max = 6.0
	can_brace = false   # He has his shield.
	super._ready()

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	var face: String = GUARD_FACES.pick_random()
	s.body = face
	# The Gaolwarden's heavy man: a conical nasal helm over the coif and a red brigandine,
	# brass-riveted, over his mail (guard-only tier 4).
	s.gear = {"head": 4, "torso": 4, "hands": 2, "feet": 3}
	return s

## Behind a shield, a spear is a short one.
func weapon_look() -> String:
	return "short_spear" if weapon == "spear" else super.weapon_look()

## Hit from the side or behind, he swings round to put the shield in your face a moment later.
const TURN_DELAY := 0.3
var _turn_t := 0.0

func take_damage(amount: int, cause: String, allow_sneak: bool = true) -> void:
	super.take_damage(amount, cause, allow_sneak)
	if guard_up and hunting and state != State.DYING and _turn_t <= 0.0:
		_turn_t = TURN_DELAY

func _physics_process(delta: float) -> void:
	if _turn_t > 0.0:
		_turn_t -= delta
		if _turn_t <= 0.0 and guard_up and _player_alive() and state != State.KNOCKED and state != State.STUNNED and state != State.DYING:
			facing = (player.global_position - global_position).normalized()
			Sfx.play(self, "shield_block", Vector2.INF, -10.0, 1.2)
	if not guard_up:
		_broken_t -= delta
		if _broken_t <= 0.0:
			guard_up = true
	super._physics_process(delta)

## Does the shield stop a blow coming from `from_pos`?
func blocks(from_pos: Vector2) -> bool:
	if not guard_up or state == State.STUNNED or state == State.KNOCKED or state == State.DYING:
		return false
	return facing.dot((from_pos - global_position).normalized()) > 0.25

func break_guard(from_dir: Vector2) -> void:
	guard_up = false
	_broken_t = GUARD_BROKEN_TIME
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "GUARD BROKEN", Color(1.0, 0.8, 0.4))
	Sfx.play(self, "shield_block", Vector2.INF, 2.0, 0.85)
	Sfx.play(self, "clang")
	Fx.hitstop(self, 0.08, 0.05)
	_apply_push(from_dir * 160.0, 1.2)

## A kick into the shield knocks it aside instead of shoving him.
func apply_knockback(impulse: Vector2, stun: float, impact: bool = false) -> void:
	if impact and guard_up and state != State.DYING and impulse.length() > 300.0:
		break_guard(impulse.normalized())   # A body hurled into the shield knocks it aside.
		return
	if not impact and guard_up and state != State.DYING and impulse.length() > 200.0 \
			and impulse.normalized().dot(facing) < -0.25:
		break_guard(impulse.normalized())
		return
	super.apply_knockback(impulse, stun, impact)

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	var side := facing.orthogonal()
	var centre := facing * (radius + 3.0) + Vector2(0, -10)
	if guard_up:
		var pts := PackedVector2Array([centre + side * 9.0, centre + side * 9.0 + facing * 4.0, centre - side * 9.0 + facing * 4.0, centre - side * 9.0])
		o.draw_colored_polygon(pts, Color(0.36, 0.26, 0.17))
		o.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.6, 0.62, 0.68), 1.5)
		o.draw_circle(centre + facing * 2.0, 1.5, Color(0.75, 0.75, 0.8))
	else:
		# Shield knocked aside: hanging low on his arm.
		o.draw_line(side * 10.0 + Vector2(0, -2), side * 10.0 + Vector2(0, 8), Color(0.36, 0.26, 0.17), 4.0)

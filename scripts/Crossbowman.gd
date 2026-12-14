extends "res://scripts/Enemy.gd"
## CROSSBOWMAN: keeps his distance and shoots.
##
## Backs away if you get close, closes in if you're far or out of sight. Aims with a visible
## line that brightens as he's about to fire, and stops tracking you just before the shot, so
## a well-timed sidestep makes him miss. His bolts hit his own side too.

const BoltScript = preload("res://scripts/Bolt.gd")
const KEEP_MIN := 150.0
const KEEP_MAX := 280.0
const AIM_TIME := 0.8
const AIM_LOCK := 0.25        # Stops turning this long before the shot.
const SHOT_COOLDOWN := 2.2

var shot_cd := 1.2
## A friend stood in the line of fire: stepping aside for this long.
var _blocked_t := 0.0
var _locked := Vector2.ZERO

func _ready() -> void:
	pay_weight = 1.2
	radius = 13.0
	walk_speed = 70.0
	chase_speed = 105.0
	recover_time = 0.5
	ranged = true
	footing_max = 3.0
	can_brace = false
	drops_blade = false
	super._ready()

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	var face: String = GUARD_FACES.pick_random()
	s.body = face
	s.gear = {"head": 1, "torso": 1, "back": 1, "hands": 2, "feet": 2}
	return s

func _physics_process(delta: float) -> void:
	shot_cd = maxf(shot_cd - delta, 0.0)
	if state == State.WINDUP and state_time > windup_duration - AIM_LOCK:
		if _locked == Vector2.ZERO:
			_locked = facing
	else:
		_locked = Vector2.ZERO
	super._physics_process(delta)
	if _locked != Vector2.ZERO:
		facing = _locked

func _choose_attack() -> bool:
	if shot_cd > 0.0 or not _player_alive():
		return false
	var dist := global_position.distance_to(player.global_position)
	if dist > KEEP_MAX + 80.0 or not _line_clear(player.global_position, L.WORLD | L.LOW_WALL):
		return false
	if friend_in_line(player.global_position):
		_blocked_t = 0.5
		return false
	velocity = Vector2.ZERO
	windup_duration = AIM_TIME
	_set_state(State.WINDUP)
	return true

## The aim line is his tell.
func windup_tell() -> String:
	return ""

func _start_attack() -> void:
	# Someone stepped into the line while he aimed: hold fire (he won't shoot a friend).
	if hunting and _player_alive() and friend_in_line(global_position + facing * (global_position.distance_to(player.global_position) + 10.0)):
		shot_cd = 0.6
		_blocked_t = 0.5
		_set_state(State.RECOVER)
		return
	shot_cd = SHOT_COOLDOWN
	var b := BoltScript.new()
	b.hostile = true
	b.shooter = self
	b.damage = 1
	b.speed = 620.0
	b.direction = facing
	b.position = global_position + facing * (radius + 8.0) + Vector2(0, -8)
	get_parent().add_child(b)
	Sfx.play(self, "crossbow_shot", Vector2.INF, -2.0)
	_set_state(State.RECOVER)

func _do_chase(delta: float) -> void:
	if not _player_alive():
		_return_to_patrol()
		return
	if hunting and _temper_chase(delta):
		return
	if _can_see_player(true):
		target_point = player.global_position
		unseen_time = 0.0
		if not has_shouted:
			velocity = Vector2.ZERO
			_set_state(State.SHOUT)
			return
		if off_balance_t <= 0.0 and _choose_attack():
			return
	if squad_role == "behind" and squad_spot != Vector2.INF and Time.get_ticks_msec() - squad_spot_ms < 800:
		# Behind the shield wall.
		if global_position.distance_to(squad_spot) > 12.0:
			_move_toward(squad_spot, chase_speed, delta)
		else:
			velocity = Vector2.ZERO
		_face_dir((player.global_position - global_position).normalized(), delta, 8.0)
		return
	if _blocked_t > 0.0:
		# A friend in the way: step aside for a clean shot.
		_blocked_t -= delta
		velocity = (player.global_position - global_position).normalized().orthogonal() * chase_speed * 0.8 * _orbit_dir
		_face_dir((player.global_position - global_position).normalized(), delta, 8.0)
		return
	var dist := global_position.distance_to(player.global_position)
	if dist < KEEP_MIN:
		# Too close: back off.
		_move_toward(global_position + (global_position - player.global_position).normalized() * 80.0, chase_speed, delta)
	elif dist > KEEP_MAX or not _line_clear(player.global_position, L.WORLD | L.LOW_WALL):
		_move_toward(player.global_position, chase_speed, delta)
	else:
		# In range: drift sideways while reloading.
		velocity = (player.global_position - global_position).normalized().orthogonal() * 35.0 * _orbit_dir
	_face_dir((player.global_position - global_position).normalized(), delta, 8.0)

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	# The crossbow, and the aiming line while he draws a bead on you.
	var hand := Vector2(0, -9)
	o.draw_line(hand, hand + facing * 16.0, Color(0.45, 0.32, 0.2), 3.0)
	o.draw_line(hand + facing * 12.0 + facing.orthogonal() * 6.0, hand + facing * 12.0 - facing.orthogonal() * 6.0, Color(0.55, 0.45, 0.35), 2.0)
	if state == State.WINDUP:
		var k := clampf(state_time / windup_duration, 0.0, 1.0)
		var locked := _locked != Vector2.ZERO
		var c := Color(1.0, 0.25, 0.2, 0.25 + 0.55 * k) if not locked else Color(1.0, 0.9, 0.5, 0.9)
		o.draw_dashed_line(hand + facing * 18.0, hand + facing * 420.0, c, 1.5 if not locked else 2.0, 6.0)

extends "res://scripts/Enemy.gd"
## PALE HUNTER (waves 16 on, and after the victory): a tracker in white hood and cloak who hunts
## men for the Sworn Lords' bounty. Fast and light.
##
## At range he throws a NET (a short tell: he whirls it): caught, you're slowed and can't roll
## for a moment, and he rushes in while you're tangled. Roll through the throw, or keep
## something between you. Up close he fights with a short spear.

const Net = preload("res://scripts/Net.gd")
const NET_MIN := 110.0
const NET_MAX := 300.0
const NET_WINDUP := 0.5
const NET_COOLDOWN := 5.5
const RUSH_TIME := 1.6

var net_cd := 2.0
var net_pending := false
var _rush_t := 0.0
var _base_chase := 0.0

func _ready() -> void:
	pay_weight = 1.6
	radius = 12.0
	max_health = 3
	walk_speed = 95.0
	chase_speed = 200.0
	windup_time = 0.45
	feint_chance = 0.15
	lunge_speed = 520.0
	recover_time = 0.4
	footing_max = 3.0
	tell_color = Color(0.85, 0.9, 1.0)
	weapon = "spear"
	super._ready()
	_base_chase = chase_speed

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.body = GUARD_FACES.pick_random()
	# White hood and cloak over pale leathers.
	s.gear = {"head": 1, "back": 1, "torso": 1, "hands": 2, "feet": 2}
	s.dyes = {"head": [0.1, 0.12, 1.7, -2.0], "back": [0.1, 0.12, 1.7, -2.0], "torso": [0.1, 0.25, 1.35, -1.0]}
	return s

func weapon_look() -> String:
	return "short_spear" if weapon == "spear" else super.weapon_look()

func _physics_process(delta: float) -> void:
	net_cd = maxf(net_cd - delta, 0.0)
	if _rush_t > 0.0:
		_rush_t -= delta
		chase_speed = _base_chase * (1.6 if _rush_t > 0.0 else 1.0)
	super._physics_process(delta)

func _choose_attack() -> bool:
	var dist := global_position.distance_to(target_point)
	if dist <= attack_range:
		net_pending = false
		_begin_windup(windup_time * (0.6 if _rush_t > 0.0 else 1.0))
		return true
	if net_cd <= 0.0 and dist >= NET_MIN and dist <= NET_MAX and _can_see_player():
		net_pending = true
		_begin_windup(NET_WINDUP)
		return true
	return false

## The net's tell is his whirling it (drawn by the net's ring), not a lunge's.
func windup_tell() -> String:
	return "" if net_pending else tell

func _start_attack() -> void:
	if not net_pending:
		super._start_attack()
		return
	net_pending = false
	net_cd = NET_COOLDOWN
	if _player_alive():
		var n := Net.new()
		n.position = global_position + Vector2(0, -12)
		n.target = player.global_position
		n.thrower = self
		get_parent().add_child(n)
		Sfx.play(self, "swing_heavy", Vector2.INF, -4.0, 1.2)
	_set_state(State.RECOVER)

## His net caught you: now he comes, fast.
func net_caught() -> void:
	_rush_t = RUSH_TIME
	bark("Got him!", Color(0.9, 0.92, 1.0))

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.WINDUP and net_pending:
		var k := clampf(state_time / NET_WINDUP, 0.0, 1.0)
		var c := Vector2(0, -_sprite_height() - 4)
		o.draw_arc(c, 10.0 + 4.0 * k, state_time * 14.0, state_time * 14.0 + PI * 1.4, 10, Color(0.9, 0.92, 1.0, 0.9), 2.0)

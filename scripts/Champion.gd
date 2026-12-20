extends "res://scripts/Enemy.gd"
## SWORN CHAMPION (waves 16 on, and after the victory): a duellist in full bronze plate and a
## crimson mantle, one of the Sworn Lords' best, sent to finish the Drop's last fighter.
##
## He PARRIES any blow from the front while he's on his feet ("PARRIED", and he answers at
## once). Kick him, slam him, throw something at him: once he's off balance (or down) he can
## be cut like anyone else. Quick, aggressive, and he feints.

func _ready() -> void:
	pay_weight = 2.4
	radius = 15.0
	max_health = 6
	walk_speed = 90.0
	chase_speed = 175.0
	windup_time = 0.38
	feint_chance = 0.3
	lunge_speed = 560.0
	lunge_damage = 2
	recover_time = 0.35
	footing_max = 4.0   # Two good kicks and he's open.
	can_brace = false   # He parries instead.
	heavy = true
	conductive = true   # Bronze plate.
	tell_color = Color(0.95, 0.75, 0.3)
	weapon = "sword"
	super._ready()

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.body = GUARD_FACES.pick_random()
	# Full bronze plate (no guard wears the whole set) under a crimson mantle.
	s.gear = {"head": 3, "torso": 3, "hands": 3, "feet": 3, "back": 3}
	s.dyes = {"back": [0.99, 1.4, 1.15, 0.5, 0.16]}
	return s

## On his feet and facing the blow: parried.
func blocks(from_pos: Vector2) -> bool:
	if off_balance() or not (state == State.ALERT or state == State.RECOVER or state == State.WINDUP):
		return false
	return facing.dot((from_pos - global_position).normalized()) > 0.1

func blocked_blow() -> void:
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "PARRIED", Color(0.95, 0.8, 0.4))
	Sfx.play(self, "parry", Vector2.INF, -2.0)
	# He answers at once.
	if hunting and _player_alive() and state != State.WINDUP:
		_begin_windup(windup_time * 0.6)

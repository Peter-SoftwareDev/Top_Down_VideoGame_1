extends "res://scripts/Enemy.gd"
## SCENT-HOUND: fast, fragile, hunts in pairs.
##
## Fast and light: a kick sends it twice as far. It darts in to bite and back out, taking
## turns with the pack (Squad.gd).

func _ready() -> void:
	pay_weight = 0.7
	radius = 10.0
	walk_speed = 95.0
	chase_speed = 215.0
	attack_range = 38.0
	windup_time = 0.3
	feint_chance = 0.1
	lunge_speed = 520.0
	lunge_knock = 220.0
	recover_time = 0.4
	voice = "hound"
	tell = "pounce"
	footing_max = 2.0   # Light on its feet, and lightly knocked off them.
	can_brace = false
	drops_blade = false
	hold_time = 1.2   # Wriggles free fast.
	tell_color = Color(1.0, 0.35, 0.25)
	knock_scale = 2.0
	super._ready()

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.sheet_path = "res://assets/art/chars/hound.png"
	s.frame_size = Vector2i(40, 28)
	s.lift = 8.0
	return s

func _sprite_height() -> float:
	return 21.0

func _base_color() -> Color:
	return Color(0.55, 0.38, 0.25)

func _draw_body(body: Color) -> void:
	# Long body and a snout pointing where it's facing.
	draw_circle(-facing * 6.0, radius * 0.85, body)
	draw_circle(Vector2.ZERO, radius, body)
	draw_circle(facing * 9.0, 5.0, body.darkened(0.2))
	draw_circle(facing * 13.0, 2.0, Color(0.1, 0.05, 0.05))
	var side := facing.orthogonal()
	draw_circle(facing * 2.0 + side * 6.0, 2.5, body.darkened(0.4))
	draw_circle(facing * 2.0 - side * 6.0, 2.5, body.darkened(0.4))

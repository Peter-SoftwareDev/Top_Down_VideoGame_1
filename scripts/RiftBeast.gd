extends "res://scripts/Hound.gd"
## RIFT BEAST: a hound the Rift has swollen and lit from within (Oswin Garrow's court). Bigger,
## tougher and lit teal, and its bite carries the Rift's shock.

const TEAL := Color(0.35, 0.95, 0.85)

func _ready() -> void:
	super._ready()
	pay_weight = 1.4
	max_health = 5
	health = max_health
	lunge_damage = 2
	knock_scale = 1.2
	radius = 13.0
	modulate = Color(0.55, 0.95, 0.9)
	if sprite != null:
		sprite.scale = Vector2(1.35, 1.35)
	var l := PointLight2D.new()
	l.texture = Fx.radial_texture()
	l.texture_scale = 0.5
	l.color = TEAL
	l.energy = 0.5
	add_child(l)

func _sprite_height() -> float:
	return 28.0

func _draw_overlay_extra(o: Node2D) -> void:
	super._draw_overlay_extra(o)
	if state == State.DYING:
		return
	if randf() < 0.3:
		var a := randf() * TAU
		var p0 := Vector2.from_angle(a) * 8.0 + Vector2(0, -12)
		o.draw_line(p0, p0 + Vector2.from_angle(a + randf_range(-1.0, 1.0)) * 7.0, Color(TEAL, 0.8), 1.2)

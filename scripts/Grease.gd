extends Node2D
## A slick of grease on the floor. Guards in it slip if they hurry, and slide twice as
## far when hit or kicked: a fine place to set up a pit or water kill.
## Grease burns: one spark and the whole slick goes up at once (WHOOMPH), then it's gone.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

var radius := 80.0
var life := 15.0
var _t := 0.0
var _shape := PackedVector2Array()
var burning := false
const BURN_TIME := 5.0

func _ready() -> void:
	add_to_group("grease")
	z_index = -2
	# An irregular splash.
	for i in 18:
		var a := i * TAU / 18.0
		_shape.append(Vector2.from_angle(a) * radius * randf_range(0.75, 1.05))

func contains(p: Vector2) -> bool:
	return p.distance_to(global_position) <= radius * 0.9

## Set the whole slick alight. It burns away in a few seconds.
func ignite() -> void:
	if burning:
		return
	burning = true
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.ignite_area(global_position, radius * 0.95, field.FUEL.grease)
	life = minf(life, _t + BURN_TIME)
	Fx.popup(self, global_position + Vector2(0, -24), "WHOOMPH!", Color(1.0, 0.6, 0.2))
	Sfx.play(self, "whoomph")
	Fx.ring(self, global_position, radius * 1.2, Color(1.0, 0.55, 0.2, 0.9))
	Fx.shake(self, 4.0)
	queue_redraw()

func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	elif _t >= life - 2.0 or burning:
		queue_redraw()

func _draw() -> void:
	var fade := clampf((life - _t) / 2.0, 0.0, 1.0)
	if burning:
		# Charring: the slick blackens as it burns off.
		draw_colored_polygon(_shape, Color(0.07, 0.05, 0.04, 0.8 * fade))
		return
	draw_colored_polygon(_shape, Color(0.16, 0.14, 0.08, 0.75 * fade))
	var inner := PackedVector2Array()
	for p in _shape:
		inner.append(p * 0.6 + Vector2(-6, -5))
	draw_colored_polygon(inner, Color(0.42, 0.38, 0.2, 0.35 * fade))
	draw_circle(Vector2(-radius * 0.3, -radius * 0.25), radius * 0.12, Color(0.9, 0.88, 0.7, 0.25 * fade))

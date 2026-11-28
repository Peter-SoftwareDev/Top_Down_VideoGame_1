extends Node2D
## A slick of grease on the floor. Guards in it slip if they hurry, and slide twice as
## far when hit or kicked: a fine place to set up a pit or water kill.

var radius := 80.0
var life := 15.0
var _t := 0.0
var _shape := PackedVector2Array()

func _ready() -> void:
	add_to_group("grease")
	z_index = -2
	# An irregular splash.
	for i in 18:
		var a := i * TAU / 18.0
		_shape.append(Vector2.from_angle(a) * radius * randf_range(0.75, 1.05))

func contains(p: Vector2) -> bool:
	return p.distance_to(global_position) <= radius * 0.9

func _physics_process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
	elif _t >= life - 2.0:
		queue_redraw()

func _draw() -> void:
	var fade := clampf((life - _t) / 2.0, 0.0, 1.0)
	draw_colored_polygon(_shape, Color(0.16, 0.14, 0.08, 0.75 * fade))
	var inner := PackedVector2Array()
	for p in _shape:
		inner.append(p * 0.6 + Vector2(-6, -5))
	draw_colored_polygon(inner, Color(0.42, 0.38, 0.2, 0.35 * fade))
	draw_circle(Vector2(-radius * 0.3, -radius * 0.25), radius * 0.12, Color(0.9, 0.88, 0.7, 0.25 * fade))

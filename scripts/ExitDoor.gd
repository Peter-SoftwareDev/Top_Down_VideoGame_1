extends Area2D
## The way out. Reach it carrying the Warden's key to escape.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")

var _t := 0.0
var _warned := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = L.PLAYER
	monitorable = false
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(30, 60)
	cs.shape = r
	add_child(cs)
	add_to_group("exit_door")

func _physics_process(delta: float) -> void:
	_t += delta
	_warned = maxf(_warned - delta, 0.0)
	queue_redraw()
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and not body.is_dead:
			if body.has_key:
				get_tree().call_group("game", "escaped")
			elif _warned <= 0.0:
				_warned = 2.0
				Fx.popup(body, body.global_position + Vector2(0, -44), "Locked. You need the Warden's key.", Color(0.9, 0.8, 0.7))

func _draw() -> void:
	# An iron-bound door in the wall, with a faint draught of light from beyond.
	draw_rect(Rect2(-6, -34, 26, 68), Color(0.08, 0.07, 0.09))
	draw_rect(Rect2(-4, -30, 20, 60), Color(0.3, 0.2, 0.12))
	for y in [-22, -6, 10, 24]:
		draw_rect(Rect2(-4, y, 20, 3), Color(0.32, 0.34, 0.38))
	draw_circle(Vector2(-1, 0), 2.0, Color(0.9, 0.75, 0.35))
	var a := 0.15 + sin(_t * 2.0) * 0.05
	draw_rect(Rect2(-12, -30, 6, 60), Color(1.0, 0.9, 0.7, a))

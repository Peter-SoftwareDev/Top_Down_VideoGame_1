extends Node2D
## A Pale Hunter's thrown net: it flies at where you were and opens there. Caught in it (not
## rolling), you're slowed and can't roll for NET_TIME, and the hunter rushes in.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

const SPEED := 430.0
const CATCH := 26.0
const NET_TIME := 1.4

var target := Vector2.ZERO
var thrower: Node = null
var _from := Vector2.ZERO
var _t := 0.0
var _dur := 0.5

func _ready() -> void:
	z_index = 6
	_from = global_position
	_dur = maxf(_from.distance_to(target) / SPEED, 0.15)

func _physics_process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / _dur, 0.0, 1.0)
	global_position = _from.lerp(target, k) + Vector2(0, -sin(k * PI) * 26.0)
	queue_redraw()
	var p := get_tree().get_first_node_in_group("player")
	var ground := _from.lerp(target, k)
	if p != null and not p.is_dead and p.global_position.distance_to(ground) < CATCH * (0.6 + 0.4 * k):
		if p.dodge_time > 0.0:
			_done("missed")
			return
		p.manacled = maxf(p.manacled, NET_TIME)
		Fx.popup(p, p.global_position + Vector2(0, -44), "NETTED", Color(0.9, 0.92, 1.0))
		Sfx.play(p, "manacle", Vector2.INF, -4.0, 1.2)
		if is_instance_valid(thrower) and thrower.has_method("net_caught"):
			thrower.net_caught()
		_done("")
		return
	if k >= 1.0:
		_done("")

func _done(word: String) -> void:
	if word != "":
		Fx.popup(self, global_position + Vector2(0, -16), word, Color(0.8, 0.82, 0.85))
	set_physics_process(false)
	queue_free()

func _draw() -> void:
	var r := 7.0 + 8.0 * clampf(_t / _dur, 0.0, 1.0)
	var c := Color(0.92, 0.92, 0.88, 0.9)
	draw_arc(Vector2.ZERO, r, 0.0, TAU, 16, c, 1.5)
	for i in 4:
		var a := i * PI / 4.0 + _t * 6.0
		draw_line(Vector2.from_angle(a) * r, -Vector2.from_angle(a) * r, Color(c, 0.7), 1.0)

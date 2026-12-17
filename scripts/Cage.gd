@tool
extends Node2D
## The chain cage: the lift between floors.
##
## You arrive in it, and it winches back up into the dark. When a floor's boss falls the
## Pit Master's crew lowers it again; step in and press F (interact) to ride down to the
## next floor. Seen from above: an iron cage on a platform, hanging from a chain.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Icons = preload("res://scripts/Icons.gd")
const Player = preload("res://scripts/Player.gd")

signal boarded

enum Mode { GONE, LOWERING, WAITING, RISING }

const SIZE := 96.0
const MOVE_TIME := 2.4

@export var mode: Mode = Mode.WAITING:
	set(value):
		mode = value
		queue_redraw()

## How far up the shaft the cage is: 0 = on the floor, 1 = out of sight above.
var height := 0.0
var _t := 0.0
var _player: Node = null
var _leave_after_arrival := false
var _tween: Tween

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("cage")
	z_index = 0   # You stand inside it: drawn under you.
	if mode == Mode.GONE:
		height = 1.0

func area() -> Rect2:
	return Rect2(global_position - Vector2.ONE * SIZE * 0.5, Vector2.ONE * SIZE)

func has_player(p: Node) -> bool:
	return p != null and area().grow(-6.0).has_point(p.global_position)

## You've arrived: wait a beat, then the cage goes back up.
func arrived() -> void:
	mode = Mode.WAITING
	height = 0.0
	_leave_after_arrival = true
	get_tree().create_timer(1.4).timeout.connect(func(): if _leave_after_arrival: rise())

func rise() -> void:
	_leave_after_arrival = false
	if mode == Mode.GONE or mode == Mode.RISING:
		return
	mode = Mode.RISING
	Sfx.play(self, "winch")
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "height", 1.0, MOVE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func(): mode = Mode.GONE)

## The boss is down: the cage comes down for you.
func call_down() -> void:
	_leave_after_arrival = false
	if mode == Mode.LOWERING or (mode == Mode.WAITING and height <= 0.0):
		return
	mode = Mode.LOWERING
	Sfx.play(self, "winch")
	Fx.popup(self, global_position + Vector2(0, -70), "THE CAGE COMES DOWN", Color(0.9, 0.8, 0.6))
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "height", 0.0, MOVE_TIME * height).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(func():
		mode = Mode.WAITING
		Sfx.play(self, "cage_land")
		Fx.shake(self, 3.0))

## Is the game waiting for you to ride down (a floor's boss is beaten)?
func _calling() -> bool:
	var g = get_tree().get_first_node_in_group("game") if is_inside_tree() else null
	return g != null and g.has_method("cage_ready") and g.cage_ready()

func waiting() -> bool:
	return mode == Mode.WAITING

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	queue_redraw()

func _draw() -> void:
	var s := SIZE
	var h := height
	# The shaft mouth on the floor: always there, a dark square with a timber frame.
	var mouth := Rect2(-Vector2.ONE * s * 0.5, Vector2.ONE * s)
	draw_rect(mouth.grow(6.0), Color(0.24, 0.17, 0.11))
	draw_rect(mouth.grow(2.0), Color(0.1, 0.08, 0.06))
	draw_rect(mouth, Color(0.05, 0.05, 0.06) if h > 0.05 else Color(0.18, 0.16, 0.15))
	if h >= 0.999:
		# The cage is away: the shaft is boarded over with a trapdoor.
		var n := 5
		for i in n:
			var b := Rect2(mouth.position + Vector2(0, i * s / n), Vector2(s, s / n)).grow(-1.0)
			draw_rect(b, Color(0.3, 0.22, 0.14).lerp(Color(0.36, 0.27, 0.17), float(i % 2)))
		draw_line(mouth.position + Vector2(8, 8), mouth.end - Vector2(8, 8), Color(0.2, 0.15, 0.1), 3.0)
		draw_rect(Rect2(mouth.get_center() - Vector2(6, 3), Vector2(12, 6)), Color(0.25, 0.24, 0.24))   # iron ring
		return
	# The cage, drawn higher up (offset north) and larger as it nears the camera... seen from
	# straight above it just grows as it rises, and fades out into the dark.
	var k := 1.0 + h * 0.6
	var off := Vector2(0, -h * 90.0)
	var a := 1.0 - h
	var r := Rect2(off - Vector2.ONE * s * 0.5 * k, Vector2.ONE * s * k)
	# Waiting to take you down: a pulsing gold glow round the platform, so you can't miss it.
	if _calling() and h < 0.05:
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		for g in 3:
			draw_rect(Rect2(-Vector2.ONE * s * 0.5, Vector2.ONE * s).grow(8.0 + g * 6.0 + pulse * 4.0), Color(1.0, 0.8, 0.35, (0.35 - g * 0.1) * (0.6 + 0.4 * pulse)), false, 4.0)
	# Shadow on the floor.
	draw_rect(Rect2(-Vector2.ONE * s * 0.45, Vector2.ONE * s * 0.9), Color(0, 0, 0, 0.35 * a))
	# Platform planks.
	var plank := Color(0.34, 0.25, 0.16, a)
	draw_rect(r, Color(0.18, 0.13, 0.09, a))
	var n := 6
	for i in n:
		var pr := Rect2(r.position + Vector2(0, i * r.size.y / n), Vector2(r.size.x, r.size.y / n)).grow(-1.0)
		draw_rect(pr, plank.lerp(Color(0.42, 0.31, 0.2, a), float((i * 37) % 5) / 5.0))
	# Bars round the edge, a door on the south side, and the frame.
	var iron := Color(0.2, 0.19, 0.2, a)
	var hi := Color(0.5, 0.47, 0.45, a)
	draw_rect(r, iron, false, 4.0)
	draw_rect(r.grow(-1.0), hi, false, 1.0)
	var bars := 8
	for i in bars + 1:
		var t := float(i) / bars
		for side: float in [r.position.y, r.end.y]:
			var p := Vector2(r.position.x + t * r.size.x, side)
			draw_circle(p, 2.5 * k, iron)
		for side: float in [r.position.x, r.end.x]:
			var p := Vector2(side, r.position.y + t * r.size.y)
			draw_circle(p, 2.5 * k, iron)
	# The hoist bar across the top and the chain going up into the dark.
	draw_line(r.position + Vector2(0, r.size.y * 0.5), r.end - Vector2(0, r.size.y * 0.5), iron, 4.0)
	var c := off
	var swing := sin(_t * 1.3) * 2.0
	for i in 14:
		var p := c + Vector2(swing * i / 14.0, -i * 9.0)
		draw_rect(Rect2(p - Vector2(2.5, 4.0), Vector2(5.0, 8.0)), Color(0.36, 0.34, 0.34, a * (1.0 - i / 14.0)), false, 1.5)
	# Prompt: the button, over a picture of the cage going down.
	if mode == Mode.WAITING and _player != null and has_player(_player) and _calling():
		var y := -s * 0.5 - 26.0
		draw_rect(Rect2(Vector2(-46, y - 16), Vector2(92, 32)), Color(0.04, 0.035, 0.04, 0.85))
		draw_rect(Rect2(Vector2(-46, y - 16), Vector2(92, 32)), Color(1.0, 0.85, 0.4, 0.8), false, 1.5)
		Icons.control(self, "F", "X", Player.using_pad, Vector2(-22, y), 22.0)
		Icons.draw(self, "cage", Vector2(10, y), 0.9)
		draw_colored_polygon(PackedVector2Array([Vector2(26, y - 5), Vector2(38, y - 5), Vector2(32, y + 6)]), Color(1.0, 0.85, 0.4))   # down

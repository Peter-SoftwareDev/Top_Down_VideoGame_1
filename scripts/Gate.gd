@tool
extends StaticBody2D
## A portcullis sealing a passage between two floors. Shut all run long (you can see through
## the bars, not pass them); once the Pit Master falls, every gate winches up and the four
## floors become one connected fortress.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

## The gap it fills. A wide gate sits in a north or south wall, a tall one in an east or west wall.
@export var size: Vector2 = Vector2(120, 40):
	set(value):
		size = value
		queue_redraw()
@export var is_open: bool = false

var _lift := 0.0   # 0 shut, 1 fully raised.
var _shape: CollisionShape2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("gate")
	collision_layer = L.LOW_WALL
	collision_mask = 0
	_shape = CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = size
	_shape.shape = r
	add_child(_shape)
	if is_open:
		_lift = 1.0
		_shape.disabled = true

## Winch the portcullis up. Animated unless `instant`.
func open(instant: bool = false) -> void:
	if is_open:
		return
	is_open = true
	if instant:
		_lift = 1.0
		_finish_open()
		return
	Sfx.play(self, "portcullis")
	var tw := create_tween()
	tw.tween_method(func(v: float): _lift = v; queue_redraw(), 0.0, 1.0, 2.2).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_finish_open)

func _finish_open() -> void:
	_shape.set_deferred("disabled", true)
	queue_redraw()
	await get_tree().physics_frame
	await get_tree().physics_frame
	for n in get_tree().get_nodes_in_group("nav"):
		n.rebuild()

func _draw() -> void:
	var r := Rect2(-size * 0.5, size)
	var wide := size.x >= size.y
	# The passage floor: a worn sill running through the wall.
	draw_rect(r, Color(0.2, 0.19, 0.21))
	draw_rect(r.grow(-3.0), Color(0.26, 0.25, 0.27))
	# The bars, raised by _lift (they slide up into the wall above, so they shorten).
	var n := int((size.x if wide else size.y) / 12.0)
	var bar_col := Color(0.24, 0.22, 0.24)
	var hi := Color(0.46, 0.42, 0.4)
	var shown := 1.0 - _lift
	if shown <= 0.02:
		return
	for i in n + 1:
		var t := float(i) / n
		if wide:
			var x := r.position.x + t * size.x
			var y0 := r.position.y
			var y1 := r.position.y + size.y * shown
			draw_line(Vector2(x, y0), Vector2(x, y1), bar_col, 3.0)
			draw_line(Vector2(x - 1, y0), Vector2(x - 1, y1), hi, 1.0)
			draw_rect(Rect2(x - 2.5, y1 - 3.0, 5.0, 4.0), bar_col)   # spiked foot
		else:
			var y := r.position.y + t * size.y
			var x0 := r.position.x
			var x1 := r.position.x + size.x * shown
			draw_line(Vector2(x0, y), Vector2(x1, y), bar_col, 3.0)
			draw_line(Vector2(x0, y - 1), Vector2(x1, y - 1), hi, 1.0)
	# Cross bands.
	for k in 3:
		var t := (k + 0.5) / 3.0
		if wide:
			var y := r.position.y + t * size.y * shown
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), bar_col, 3.0)
		else:
			var x := r.position.x + t * size.x * shown
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), bar_col, 3.0)

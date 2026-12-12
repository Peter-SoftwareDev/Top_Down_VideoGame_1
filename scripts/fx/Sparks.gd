extends Node2D
## A burst of short streaks flying out from a hit, mostly along `dir`: sparks for steel,
## chips and dust for blunt blows. Lives a fraction of a second.

var dir := Vector2.RIGHT
var color := Color.WHITE
var count := 6
var spread := 0.9      # Radians either side of `dir`.
var speed := 260.0
var length := 7.0
var width := 1.5
var life := 0.22
var age := 0.0
var _parts: Array[Dictionary] = []

func _ready() -> void:
	z_index = 90
	for i in count:
		var a := dir.angle() + randf_range(-spread, spread)
		_parts.append({"v": Vector2.from_angle(a) * speed * randf_range(0.6, 1.2), "p": Vector2.ZERO})

func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
		return
	for p in _parts:
		p.p += p.v * delta
		p.v *= 1.0 - 6.0 * delta
	queue_redraw()

func _draw() -> void:
	var k := clampf(age / life, 0.0, 1.0)
	var c := color
	c.a *= 1.0 - k
	for p in _parts:
		var v: Vector2 = p.v
		var at: Vector2 = p.p
		draw_line(at, at - v.normalized() * length * (1.0 - k * 0.5), c, width)

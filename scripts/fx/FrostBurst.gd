extends Node2D
## Frostglass shattering (Fx.frost_burst): a snow-white flash, splinters of ice flying out and
## a cloud of snow settling over the splash. Pale blue-white throughout, never the Rift's teal.

var radius := 60.0
var life := 0.7
var age := 0.0
var _shards: Array = []   # [direction, speed, size]
var _snow: Array = []     # [offset, drift, size]

func _ready() -> void:
	z_index = 90
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position)
	for i in 14:
		var a := TAU * i / 14.0 + rng.randf_range(-0.2, 0.2)
		_shards.append([Vector2.from_angle(a), rng.randf_range(0.6, 1.0), rng.randf_range(1.5, 3.0)])
	for i in 22:
		var p := Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf()) * Vector2(1.0, 0.6)
		_snow.append([p, Vector2(rng.randf_range(-6, 6), rng.randf_range(-14, -4)), 1.0 if rng.randf() < 0.6 else 2.0])

func _process(delta: float) -> void:
	age += delta
	if age >= life:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var k := clampf(age / life, 0.0, 1.0)
	var white := Color(0.96, 0.98, 1.0)
	var pale := Color(0.78, 0.87, 0.95)
	# The flash: a white disc squashed onto the floor, gone in a blink.
	if k < 0.3:
		var f := 1.0 - k / 0.3
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.6))
		draw_circle(Vector2.ZERO, radius * (0.35 + 0.65 * k / 0.3), Color(white.r, white.g, white.b, 0.55 * f))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# The rim of the splash: a frosty ring spreading out.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.6))
	draw_arc(Vector2.ZERO, radius * (0.4 + 0.6 * sqrt(k)), 0.0, TAU, 40, Color(pale.r, pale.g, pale.b, 0.8 * (1.0 - k)), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Splinters of ice, flying out and falling.
	for s: Array in _shards:
		var d: Vector2 = s[0]
		var dist: float = radius * 0.9 * float(s[1]) * (1.0 - (1.0 - k) * (1.0 - k))
		var p := d * dist * Vector2(1.0, 0.6) + Vector2(0, -18.0 * sin(k * PI) * float(s[1]))
		var sz: float = s[2]
		var c := Color(white.r, white.g, white.b, 1.0 - k * k)
		draw_colored_polygon(PackedVector2Array([p + d * sz * 1.6, p + d.orthogonal() * sz * 0.6, p - d * sz * 0.8, p - d.orthogonal() * sz * 0.6]), c)
	# Snow settling.
	for s: Array in _snow:
		var p: Vector2 = s[0] + s[1] * k * 3.0 + Vector2(0, 10.0 * k)
		var a := 0.9 * (1.0 - k) if k > 0.15 else 0.9 * k / 0.15
		draw_rect(Rect2(p.round(), Vector2.ONE * float(s[2])), Color(white.r, white.g, white.b, a))

extends Node2D
## The crackle of Rift lightning: jagged teal arcs between everything it struck, and sparks
## skittering over the charged floor. Redrawn with new random kinks every frame so it flickers.

const RIFT2 := Color(0.25, 0.6, 0.53)
const RIFT3 := Color(0.56, 0.88, 0.78)

## [[from, to], ...] in world coordinates.
var segments: Array = []
## World points on the charged floor.
var cells: Array = []
var center := Vector2.ZERO
var life := 0.5
var _t := 0.0

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if _t >= life:
		queue_free()

func _jagged(a: Vector2, b: Vector2, kink: float) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var n := maxi(int(a.distance_to(b) / 14.0), 2)
	var side := (b - a).normalized().orthogonal()
	for i in range(1, n):
		pts.append(a.lerp(b, float(i) / n) + side * randf_range(-kink, kink))
	pts.append(b)
	return pts

func _draw() -> void:
	var k := clampf(1.0 - _t / life, 0.0, 1.0)
	draw_circle(center, 34.0 * (0.6 + 0.4 * k), Color(RIFT3, 0.25 * k))
	draw_circle(center, 12.0 * k, Color(1, 1, 1, 0.6 * k))
	for seg in segments:
		var pts := _jagged(seg[0], seg[1], clampf(seg[0].distance_to(seg[1]) * 0.06, 5.0, 16.0))
		draw_polyline(pts, Color(RIFT2, 0.55 * k), 6.0)
		draw_polyline(pts, Color(RIFT3, 0.95 * k), 2.5)
		draw_polyline(pts, Color(1, 1, 1, 0.8 * k), 1.0)
	for c in cells:
		if randf() < 0.45:
			var a := randf() * TAU
			var p0: Vector2 = c + Vector2.from_angle(a) * 4.0
			var p1 := p0 + Vector2.from_angle(a + randf_range(-1.0, 1.0)) * 8.0
			var p2 := p1 + Vector2.from_angle(a + randf_range(-1.0, 1.0)) * 6.0
			draw_polyline(PackedVector2Array([p0, p1, p2]), Color(RIFT3, 0.85 * k), 1.5)

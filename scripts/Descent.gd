extends CanvasLayer
## The ride down in the chain cage, between floors.
##
## The screen fades to black, then you're looking down past the cage's floor as the shaft's
## rock walls rush upward, lit by the cage lantern and, deeper down, the Rift's glow. The
## next floor's name comes up. Halfway, `midpoint` fires (Main swaps the floors then, out of
## sight); at the end it fades into the new floor and `done` fires.

signal midpoint
signal done

const Sfx = preload("res://scripts/Sfx.gd")

const FADE := 0.7
const RIDE := 3.4

var depth := 2
var title := ""
var subtitle := ""
var _t := 0.0
var _scroll := 0.0     # How far the shaft has streamed past: summed each frame, so it never runs backwards.
var _mid_sent := false
var _canvas: Control
var _winch: AudioStreamPlayer

func _ready() -> void:
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_ride)
	add_child(_canvas)
	Sfx.ui(self, "winch", -2.0)
	Sfx.ui(self, "chain_rattle", -8.0)

## How fast the shaft streams past at `ride` (0..1 through the ride): it winds up, races,
## and eases to a stop as the cage lands, never reversing.
static func shaft_speed(ride: float) -> float:
	return 40.0 + 1500.0 * pow(sin(clampf(ride, 0.0, 1.0) * PI), 1.5)

func _process(delta: float) -> void:
	_t += delta
	if _t >= FADE and _t <= FADE + RIDE:
		_scroll += shaft_speed((_t - FADE) / RIDE) * delta
	if not _mid_sent and _t >= FADE + RIDE * 0.5:
		_mid_sent = true
		midpoint.emit()
		Sfx.ui(self, "winch", -4.0, 0.9)
	if _t >= FADE * 2.0 + RIDE:
		Sfx.ui(self, "cage_land")
		done.emit()
		queue_free()
		return
	_canvas.queue_redraw()

func _draw_ride() -> void:
	var vp := _canvas.get_viewport_rect().size
	var c := vp * 0.5
	var ride := clampf((_t - FADE) / RIDE, 0.0, 1.0)
	# Black underneath everything.
	if _t <= FADE + RIDE:
		_canvas.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.01, 0.015, clampf(_t / FADE, 0.0, 1.0)))
	if _t >= FADE and _t <= FADE + RIDE:
		# The shaft: rough rock walls on both sides streaming upward, faster in the middle of the ride.
		var speed := shaft_speed(ride)
		var scroll := _scroll
		var glow := Color(0.35, 0.75, 0.7) if depth >= 3 else Color(0.85, 0.55, 0.3)
		for side: float in [-1.0, 1.0]:
			var x0 := c.x + side * 230.0
			var y := -fmod(scroll, 40.0) - 40.0
			var i := int(scroll / 40.0)
			while y < vp.y + 40.0:
				var h := hash(Vector2i(i, int(side))) % 1000 / 1000.0
				var jut := 30.0 + h * 70.0
				var lit := 0.5 + 0.5 * (1.0 - absf(y - c.y) / vp.y)
				var col := Color(0.16, 0.14, 0.17).lerp(Color(0.32, 0.28, 0.3), h) * lit
				var rect := Rect2(Vector2(x0 if side > 0 else x0 - jut, y), Vector2(jut, 42.0))
				_canvas.draw_rect(rect, col)
				var wall := Rect2(Vector2(x0 + jut if side > 0 else 0.0, y), Vector2(vp.x if side > 0 else x0 - jut, 42.0))
				_canvas.draw_rect(wall, Color(0.08, 0.07, 0.09) * lit)
				if h > 0.93:   # a vein of Rift crystal catching the light
					_canvas.draw_rect(Rect2(rect.position + Vector2(jut * 0.3, 12.0), Vector2(8.0, 4.0)), glow)
				y += 40.0
				i += 1
		# Speed streaks.
		for k in 18:
			var x := c.x - 200.0 + fmod(k * 97.0, 400.0)
			var sy := fmod(k * 131.0 - scroll * 1.6, vp.y + 200.0)
			_canvas.draw_line(Vector2(x, sy), Vector2(x, sy + 30.0 + speed * 0.03), Color(0.6, 0.6, 0.65, 0.12), 1.0)
		# The cage floor from above: planks, bars, the chain going up, the lantern's pool of light.
		var cage := Rect2(c - Vector2(110, 110) + Vector2(sin(_t * 9.0) * 2.0, 0), Vector2(220, 220))
		_canvas.draw_circle(cage.get_center(), 200.0, Color(1.0, 0.8, 0.5, 0.05))
		_canvas.draw_rect(cage, Color(0.2, 0.15, 0.1))
		for k in 8:
			_canvas.draw_rect(Rect2(cage.position + Vector2(0, k * 27.5), Vector2(220, 26.0)), Color(0.33, 0.24, 0.15).lerp(Color(0.4, 0.3, 0.19), float(k % 3) / 3.0))
		_canvas.draw_rect(cage, Color(0.18, 0.17, 0.18), false, 6.0)
		for k in 9:
			var t := k / 8.0
			for p: Vector2 in [Vector2(cage.position.x + t * 220.0, cage.position.y), Vector2(cage.position.x + t * 220.0, cage.end.y),
					Vector2(cage.position.x, cage.position.y + t * 220.0), Vector2(cage.end.x, cage.position.y + t * 220.0)]:
				_canvas.draw_circle(p, 4.0, Color(0.22, 0.21, 0.22))
		_canvas.draw_circle(cage.get_center(), 9.0, Color(0.1, 0.09, 0.1))
		_canvas.draw_circle(cage.get_center() + Vector2(-50, 40), 6.0, Color(1.0, 0.75, 0.4))   # the lantern
		# The floor's name.
		var a := clampf((ride - 0.15) / 0.2, 0.0, 1.0) * clampf((1.0 - ride) / 0.15, 0.0, 1.0)
		var font := ThemeDB.fallback_font
		_canvas.draw_string(font, Vector2(0, vp.y * 0.18), "DOWN TO FLOOR %d" % depth, HORIZONTAL_ALIGNMENT_CENTER, vp.x, 18, Color(0.8, 0.75, 0.65, a))
		_canvas.draw_string(font, Vector2(0, vp.y * 0.18 + 46), title, HORIZONTAL_ALIGNMENT_CENTER, vp.x, 40, Color(1.0, 0.88, 0.62, a))
		_canvas.draw_string(font, Vector2(0, vp.y * 0.18 + 78), subtitle, HORIZONTAL_ALIGNMENT_CENTER, vp.x, 16, Color(0.75, 0.72, 0.66, a))
	# Fading back in on the new floor.
	if _t > FADE + RIDE:
		var k := 1.0 - clampf((_t - FADE - RIDE) / FADE, 0.0, 1.0)
		_canvas.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.01, 0.01, 0.015, k))

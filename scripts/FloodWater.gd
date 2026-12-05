extends Node2D
## The Sluice Mother's floods, drawn just above the floor: a sheet of dark water over each
## flooded area, rising in as it arrives and draining away when she dies. The floor's
## material map is what the game reads (see Floor.flood); this is only the look.

var floor_node: Node
var _rise := {}    # Rect2 -> 0..1 (how far it has come in)
var _drain := -1.0 # 1 -> 0 while draining, -1 when not
var _t := 0.0

func _ready() -> void:
	z_index = 0

func _process(delta: float) -> void:
	_t += delta
	if floor_node == null:
		return
	for r in floor_node.flood_rects:
		_rise[r] = minf(_rise.get(r, 0.0) + delta / 1.6, 1.0)
	if _drain >= 0.0:
		_drain -= delta / 1.5
		if _drain <= 0.0:
			_rise.clear()
			_drain = -1.0
	queue_redraw()

func drain() -> void:
	_drain = 1.0

func _draw() -> void:
	var fade := _drain if _drain >= 0.0 else 1.0
	for r: Rect2 in _rise:
		var k: float = _rise[r] * fade
		if k <= 0.0:
			continue
		# It spreads out from the middle as it comes in.
		var grown := Rect2(r.get_center() - r.size * 0.5 * k, r.size * k)
		# A soft edge: the water thins out over the last few pixels.
		for f in 4:
			draw_rect(grown.grow(-f * 5.0), Color(0.16, 0.3, 0.36, 0.1 * k))
		draw_rect(grown.grow(-6.0), Color(0.6, 0.78, 0.82, 0.12 * k), false, 1.5)
		# Ripples drifting across.
		var rows := int(grown.size.y / 28.0)
		for i in rows:
			var y := grown.position.y + 14.0 + i * 28.0
			var x0 := grown.position.x + fmod(_t * 18.0 + i * 37.0, 60.0)
			var x := x0
			while x + 22.0 < grown.end.x:
				var w := 10.0 + 8.0 * sin(_t * 1.3 + i + x * 0.05)
				draw_line(Vector2(x, y + sin(_t * 2.0 + x * 0.1) * 2.0), Vector2(x + w, y + sin(_t * 2.0 + x * 0.1) * 2.0), Color(0.65, 0.82, 0.88, 0.18 * k), 1.0)
				x += 60.0

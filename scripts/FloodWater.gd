extends Node2D
## The Sluice Mother's floods, drawn just above the floor: a sheet of dark water over each
## flooded area, rising in as it arrives and draining away when she dies. The floor's
## material map is what the game reads (see Floor.flood); this is only the look.

var floor_node: Node   # Kept for old callers; every floor's floods are drawn.
var _rise := {}    # Rect2 -> 0..1 (how far it has come in; falls back to 0 as it drains)
var _t := 0.0

## The one flood-water layer, made on first use, just above the floors.
static func ensure(tree: SceneTree) -> Node2D:
	var w: Node2D = tree.get_first_node_in_group("flood_water")
	if w == null:
		w = load("res://scripts/FloodWater.gd").new()
		w.add_to_group("flood_water")
		var scene := tree.current_scene
		scene.add_child(w)
		var fire := tree.get_first_node_in_group("fire_field")
		if fire != null and fire.get_parent() == scene:
			scene.move_child(w, fire.get_index())
	return w

func _ready() -> void:
	z_index = 0

func _process(delta: float) -> void:
	_t += delta
	var now := {}
	for f in get_tree().get_nodes_in_group("floor"):
		for r in f.flood_rects:
			now[r] = true
	for r in now:
		_rise[r] = minf(_rise.get(r, 0.0) + delta / 1.6, 1.0)
	for r in _rise.keys():
		if not now.has(r):
			_rise[r] -= delta / 1.5
			if _rise[r] <= 0.0:
				_rise.erase(r)
	queue_redraw()

## Old API: the floor's drain() already empties flood_rects, and the water fades by itself.
func drain() -> void:
	pass

func _draw() -> void:
	var fade := 1.0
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

extends Node2D
## Floor events: now and then a wave comes with something happening on the floor itself,
## themed to where you are. Never on a boss wave, never two waves running, and never before
## wave 2. An event lasts until the wave is cleared.
##
##   The Holding Cells   LIGHTS OUT       the wall torches gutter out (the braziers stay lit)
##   The Weeping Cistern FLOOD SURGE      a stretch of floor floods: wet floor carries lightning
##   The Cinder Foundry  MOLTEN SPILL     a mould cracks: a pool of molten iron spreads near you
##                                        (glowing cracks warn you a few seconds first)
##   The Arena           GIFTS FROM THE STANDS   the crowd throws throwables into the ring
##
## None of them start a fire: fire is still only ever yours.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Hazard = preload("res://scripts/Hazard.gd")
const ItemDrop = preload("res://scripts/ItemDrop.gd")
const L = preload("res://scripts/Layers.gd")

const CHANCE := 0.35
const SPILL_WARN := 2.6
const SPILL_SIZE := Vector2(120, 84)
const GIFTS := 3

const EVENTS := {
	"lights_out": {"name": "LIGHTS OUT", "hint": "The torches gutter out. Fight by the braziers' light."},
	"flood_surge": {"name": "FLOOD SURGE", "hint": "The sluices burst: the floor floods.\nWet floor carries lightning, theirs and yours."},
	"molten_spill": {"name": "MOLTEN SPILL", "hint": "A mould has cracked. Watch for the glow:\nmolten iron is about to spill."},
	"gifts": {"name": "GIFTS FROM THE STANDS", "hint": "The crowd is throwing you presents.\nPick them up before the guards trample them."},
}
const BY_FLOOR := {"prison": ["lights_out"], "cistern": ["flood_surge"], "foundry": ["molten_spill"], "arena": ["gifts"]}

var main: Node
## The event running this wave ("" for none).
var active := ""
var rng := RandomNumberGenerator.new()
var _last_wave := -10
var _doused: Array = []
var _flood: Rect2 = Rect2()
var _flood_floor: Node = null
var _spills: Array = []      # Hazards we poured.
var _warnings: Array = []    # [{pos, t}] cracks glowing before a spill.
var _t := 0.0

func _ready() -> void:
	add_to_group("floor_events")
	z_index = 1
	# The glowing cracks give off their own light: not darkened by the room.
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	rng.randomize()

func display_name() -> String:
	return EVENTS[active].name if active != "" else ""

## A wave has just come in: maybe something happens. `force`: start this event (tests, debug).
func wave_started(wave: int, boss_wave: bool, force: String = "") -> void:
	end_event()
	var level: Node = main.level if main != null else null
	if level == null:
		return
	var pick := force
	if pick == "":
		if boss_wave or wave < 2 or wave - _last_wave <= 1 or rng.randf() >= CHANCE:
			return
		var options: Array = BY_FLOOR.get(level.id, [])
		if options.is_empty():
			return
		pick = options[rng.randi() % options.size()]
	if not EVENTS.has(pick):
		return
	var ok := false
	match pick:
		"lights_out": ok = _lights_out()
		"flood_surge": ok = _flood_surge(level)
		"molten_spill": ok = _molten_spill(level)
		"gifts": ok = _gifts(level)
	if not ok:
		return
	active = pick
	_last_wave = wave
	var e: Dictionary = EVENTS[pick]
	main.hud.show_hint(e.name + "!\n" + e.hint, e.name + "!\n" + e.hint, 8.0)
	Fx.popup(main.player, main.player.global_position + Vector2(0, -104), e.name + "!", Color(1.0, 0.7, 0.4))
	Sfx.ui(main, "crowd_ooh", -4.0)

## The wave is over (or the floor changed): put the floor back as it was.
func end_event() -> void:
	match active:
		"lights_out":
			for t in _doused:
				if is_instance_valid(t):
					t.relight()
		"flood_surge":
			if is_instance_valid(_flood_floor):
				_flood_floor.drain_rect(_flood)
		"molten_spill":
			var changed := false
			for h in _spills:
				if is_instance_valid(h):
					Fx.popup(h, h.global_position + Vector2(0, -20), "cooled", Color(0.7, 0.65, 0.6))
					h.queue_free()
					changed = true
			if changed and main != null:
				main._rebuild_nav_soon()
	_doused.clear()
	_spills.clear()
	_warnings.clear()
	_flood_floor = null
	active = ""
	queue_redraw()

## A new floor: forget everything (the old floor's nodes are gone with it).
func reset() -> void:
	_doused.clear()
	_spills.clear()
	_warnings.clear()
	_flood_floor = null
	active = ""
	queue_redraw()

# --- The events -------------------------------------------------------------------------------
func _lights_out() -> bool:
	for t in get_tree().get_nodes_in_group("torch"):
		if not t.brazier and t.lit:
			t.extinguish()
			_doused.append(t)
	if _doused.is_empty():
		return false
	Sfx.ui(main, "douse", -4.0)
	return true

func _flood_surge(level: Node) -> bool:
	if level.floods.is_empty():
		return false
	var r: Rect2 = level.floods[rng.randi() % level.floods.size()]
	_flood = Rect2(level.world(r.position), r.size)
	_flood_floor = Fx.floor_at(main, _flood.get_center())
	if _flood_floor == null:
		return false
	_flood_floor.flood(_flood)
	preload("res://scripts/FloodWater.gd").ensure(get_tree())
	Sfx.play(main, "flood", _flood.get_center(), 2.0)
	Fx.shake(main, 4.0)
	return true

func _molten_spill(level: Node) -> bool:
	# Close enough to see coming (on screen), not on top of you.
	var spots := _open_spots(level, 2, 150.0, 320.0, SPILL_SIZE * 0.5 + Vector2(30, 30), 170.0)
	if spots.is_empty():
		return false
	for p in spots:
		_warnings.append({"pos": p, "t": SPILL_WARN})
		Sfx.play(main, "crumble", p, -2.0)
	set_physics_process(true)
	return true

func _gifts(level: Node) -> bool:
	var spots := _open_spots(level, GIFTS, 90.0, 300.0, Vector2(20, 20), 180.0)
	if spots.is_empty():
		return false
	var kinds := ["wasps", "grease", "firepot", "riftshard", "frostglass"]
	for p in spots:
		var d := ItemDrop.new()
		d.item = kinds[rng.randi() % kinds.size()]
		d.thrown_from = p + Vector2(rng.randf_range(-120, 120), -300)
		d.position = p
		main.get_node("Props").add_child(d)
	Sfx.ui(main, "crowd_cheer", -4.0)
	return true

func _physics_process(delta: float) -> void:
	_t += delta
	if _warnings.is_empty():
		set_physics_process(false)
		return
	for w in _warnings.duplicate():
		w.t -= delta
		if w.t <= 0.0:
			_warnings.erase(w)
			_pour(w.pos)
	queue_redraw()

func _pour(pos: Vector2) -> void:
	if active != "molten_spill":
		return
	var level: Node = main.level
	if level == null:
		return
	var h := Hazard.new()
	h.kind = Hazard.Kind.MOLTEN
	h.style = Hazard.Style.CONSTRUCTED
	h.kerb = false
	h.size = SPILL_SIZE
	var parent: Node = level.get_node_or_null("Hazards")
	if parent == null:
		parent = level
	parent.add_child(h)
	h.global_position = pos
	_spills.append(h)
	Sfx.play(main, "quench", pos, 2.0)
	Fx.popup(main, pos + Vector2(0, -30), "THE IRON SPILLS!", Color(1.0, 0.55, 0.25))
	Fx.shake(main, 5.0)
	main._rebuild_nav_soon()

## Up to `n` open patches of floor `near`..`far` from the player, clear of walls, hazards,
## props, people, racks, spawns and the cage.
func _open_spots(level: Node, n: int, near: float, far: float, half: Vector2, max_dy: float = INF) -> Array:
	var space := get_world_2d().direct_space_state
	var q := PhysicsShapeQueryParameters2D.new()
	var box := RectangleShape2D.new()
	box.size = half * 2.0
	q.shape = box
	q.collision_mask = L.WORLD | L.LOW_COVER | L.HAZARD_EDGE | L.HAZARD_ZONE
	q.collide_with_areas = true
	var avoid: Array = []
	for r in get_tree().get_nodes_in_group("rack"):
		avoid.append(r.global_position)
	for s in level.world_spawns():
		avoid.append(s)
	avoid.append(level.world(level.start))
	var bodies: Array = get_tree().get_nodes_in_group("enemy")
	var out := []
	var area: Rect2 = level.rect()
	for attempt in 600:
		if out.size() >= n:
			break
		var p: Vector2 = main.player.global_position + Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(near, far)
		if absf(p.y - main.player.global_position.y) > max_dy:
			continue
		if not area.grow(-half.x - 20.0).has_point(p):
			continue
		q.transform = Transform2D(0.0, p)
		if not space.intersect_shape(q, 1).is_empty():
			continue
		var clear := true
		for a in avoid + out:
			if absf(a.x - p.x) < half.x + 50.0 and absf(a.y - p.y) < half.y + 50.0:
				clear = false
				break
		for b in bodies:
			if clear and absf(b.global_position.x - p.x) < half.x + 30.0 and absf(b.global_position.y - p.y) < half.y + 30.0:
				clear = false
		if clear:
			out.append(p)
	return out

func _draw() -> void:
	# Cracks glowing hotter where the iron is about to come through.
	for w in _warnings:
		var k: float = 1.0 - float(w.t) / SPILL_WARN
		var c := Color(1.0, 0.45 + 0.3 * k, 0.15, 0.55 + 0.45 * k * (0.7 + 0.3 * sin(_t * 18.0)))
		var at: Vector2 = w.pos - global_position
		draw_rect(Rect2(at - SPILL_SIZE * 0.5, SPILL_SIZE), Color(c.r, c.g, c.b, c.a * 0.25))
		var seed := int(w.pos.x * 7.0 + w.pos.y * 3.0)
		for i in 7:
			var a := float(seed % 97 + i * 53) * 0.37
			var from := at + Vector2(cos(a), sin(a)) * 6.0
			var to: Vector2 = at + Vector2(cos(a) * SPILL_SIZE.x * 0.5, sin(a) * SPILL_SIZE.y * 0.5) * (0.5 + 0.5 * k)
			draw_line(from, to, c, 3.0)

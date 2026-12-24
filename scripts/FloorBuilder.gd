extends RefCounted
## A floor built at the start of a run from prebaked sections (docs/PROCEDURAL_MAPS.md).
##
## tools/levels/sections.py holds the catalogue of hand-made rooms and generates the maps; its
## --export writes them, with 300 ready layouts, to assets/levels/sections_<floor>.json. Here one
## layout is turned into a Level like the hand-made ones: walls between the rooms with doorways
## where the layout opens them, each room's walls, pits, rotten planks, torches, racks and dressing,
## the cage, where the waves come in, the boss's ground and the cells. The hand-made floor's scene
## is the template: its title, its gates (so the floors still join up after the victory) and its
## racks (so the floor sells exactly what it always did, spread over the new rooms).
##
## Floor art: gray-box until the sections' baked art exists (the art chat's bake_section.py).

const LevelScript = preload("res://scripts/Level.gd")
const FloorScript = preload("res://scripts/Floor.gd")
const WallScript = preload("res://scripts/Wall.gd")
const HazardScript = preload("res://scripts/Hazard.gd")
const TorchScript = preload("res://scripts/Torch.gd")
const RackScript = preload("res://scripts/Rack.gd")
const PlankScript = preload("res://scripts/RottenPlank.gd")
const DecorScript = preload("res://scripts/Decor.gd")
const CageScript = preload("res://scripts/Cage.gd")
const SaveData = preload("res://scripts/SaveData.gd")

const DATA := {"prison": "res://assets/levels/sections_cells.json"}
const WALL_T := 20.0      # Between rooms.
const OUTER_T := 40.0     # Round the floor (as floors.py's T).
const MAT_CELL := 16
## Dressing that lies on the floor (drawn under everything else).
const FLOOR_DECOR := ["straw_patch", "rug_blue", "rug_red", "rug_round", "carpet_runner", "bloodstain"]
## Dressing the catalogue names that the decor sheet doesn't have yet: the nearest it does
## (until the art chat adds them); "" leaves it out.
const DECOR_ALIAS := {"crate_stack": "barrels", "crate": "sacks", "bunk": "straw_bed", "chains": "chains_wall",
	"tankard": "", "dice": ""}

static var _data := {}

## Is "a new map every run" on (Options)?
static func enabled() -> bool:
	return bool(SaveData.value("procedural_floors", false))

static func set_enabled(on: bool) -> void:
	SaveData.store("procedural_floors", on)

static func has_floor(id: String) -> bool:
	return DATA.has(id) and FileAccess.file_exists(DATA[id])

static func data(id: String) -> Dictionary:
	if not _data.has(id):
		var f := FileAccess.open(DATA[id], FileAccess.READ)
		_data[id] = JSON.parse_string(f.get_as_text()) if f != null else {}
	return _data[id]

static func layout_count(id: String) -> int:
	return (data(id).get("layouts", []) as Array).size()

## Build floor `id` from layout number `index` (any number: it wraps), using `template` (the
## hand-made floor's scene, instanced) for what stays the same. The template is freed.
static func build(id: String, index: int, template: Node2D) -> Node2D:
	var d := data(id)
	var cw: float = d.cell[0]
	var ch: float = d.cell[1]
	var gw: int = d.grid[0]
	var gh: int = d.grid[1]
	var door: float = d.door
	var lay: Dictionary = d.layouts[posmod(index, d.layouts.size())]
	var size := Vector2(cw * gw, ch * gh)
	var lv: Node2D = LevelScript.new()
	lv.name = id
	lv.id = id
	lv.title = template.title
	lv.subtitle = template.subtitle
	lv.depth = template.depth
	lv.grid = template.grid
	lv.size = size
	lv.set_meta("layout", int(lay.seed))
	var floor_node: Node2D = FloorScript.new()
	floor_node.name = "Floor"
	floor_node.position = size * 0.5
	floor_node.size = size
	lv.add_child(floor_node)
	var groups := {}
	for g in ["DecorFloor", "Hazards", "Walls", "Torches", "Props", "Decor"]:
		var n := Node2D.new()
		n.name = g
		lv.add_child(n)
		groups[g] = n
	# Which room holds each cell, and which doorways are open.
	var owner := {}
	var rooms: Array = lay.rooms
	for r in rooms:
		var sec: Dictionary = d.sections[r[2]]
		for dx in int(sec.cells[0]):
			for dy in int(sec.cells[1]):
				owner[Vector2i(int(r[0]) + dx, int(r[1]) + dy)] = Vector2i(int(r[0]), int(r[1]))
	var open := {}
	for dd in lay.doors:
		open[[int(dd[0]), int(dd[1]), String(dd[2])]] = true
	# The racks the floor sells, shuffled for this map; each room's rack spots take them in turn.
	var racks: Array = []
	var tpl_props := template.get_node_or_null("Props")
	if tpl_props != null:
		for r in tpl_props.get_children():
			if r.get_script() == RackScript:
				racks.append({"kind": r.kind, "item": r.item, "slot": r.slot, "tier": r.tier})
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lay.seed)
	for i in range(racks.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = racks[i]
		racks[i] = racks[j]
		racks[j] = t
	var spare_spots: Array = []
	var mats := Image.create(int(size.x / MAT_CELL), int(size.y / MAT_CELL), false, Image.FORMAT_RGB8)
	mats.fill(Color(0, 0, 0))
	var spawns := PackedVector2Array()
	var cells := PackedVector2Array()
	var decor_names := _decor_kinds()
	var n_id := 0
	for r in rooms:
		var sid: String = r[2]
		var sec: Dictionary = d.sections[sid]
		var o := Vector2(float(r[0]) * cw, float(r[1]) * ch)
		for ft in sec.features:
			var kind: String = ft[0]
			var sh: Array = ft[1]
			var ex: Dictionary = ft[2]
			n_id += 1
			var rect := Rect2()
			var at := Vector2.ZERO
			if sh.size() == 4:
				rect = Rect2(o + Vector2(sh[0], sh[1]), Vector2(sh[2] - sh[0], sh[3] - sh[1]))
				at = rect.get_center()
			else:
				at = o + Vector2(sh[0], sh[1])
			match kind:
				"wall", "low":
					var w: StaticBody2D = WallScript.new()
					w.name = "W%d" % n_id
					w.position = at
					w.size = rect.size
					w.low = kind == "low"
					if ex.get("bars", false):
						w.style = "bars"
					elif ex.get("table", false) or ex.get("bench", false):
						w.style = "table"
					groups.Walls.add_child(w)
				"pit":
					var h: Node2D = HazardScript.new()
					h.name = "Pit%d" % n_id
					h.position = at
					h.size = rect.size
					h.kind = HazardScript.Kind.PIT
					h.style = HazardScript.Style.CONSTRUCTED
					h.crumbles = bool(ex.get("crumbles", false))
					groups.Hazards.add_child(h)
				"water":
					_paint(mats, rect, 4)   # Shallow water: wade through it; lightning loves it.
				"plank":
					var pl: Node2D = PlankScript.new()
					pl.name = "Plank%d" % n_id
					pl.position = at
					pl.size = rect.size
					groups.Props.add_child(pl)
				"torch", "brazier":
					var t2: Node2D = TorchScript.new()
					t2.name = "Torch%d" % n_id
					t2.position = at
					t2.brazier = kind == "brazier"
					t2.light_radius = 220.0 if kind == "brazier" else 260.0
					groups.Torches.add_child(t2)
				"rack":
					if racks.is_empty():
						continue
					groups.Props.add_child(_rack(racks.pop_front(), at, n_id))
				"decor":
					var dk: String = ex.get("kind", "")
					dk = DECOR_ALIAS.get(dk, dk)
					if dk == "" or not decor_names.has(dk):
						continue
					var dn: Node2D = DecorScript.new()
					dn.name = "%s%d" % [dk, n_id]
					dn.position = at
					dn.kind = dk
					(groups.DecorFloor if FLOOR_DECOR.has(dk) else groups.Decor).add_child(dn)
				"spawn":
					spawns.append(at)
				"cell":
					cells.append(at)
				"kennel":
					lv.kennels.append(at)
				"boss_spot":
					lv.boss_spot = at
				"cage":
					lv.start = at
		# Spare spots for racks the rooms' own spots don't cover: inside each corner of the room.
		var rs := Vector2(cw * float(sec.cells[0]), ch * float(sec.cells[1]))
		for c in [Vector2(80, 90), Vector2(rs.x - 80, 90), Vector2(80, rs.y - 90), Vector2(rs.x - 80, rs.y - 90)]:
			spare_spots.append(o + c)
		# The rim: waves come in where a room on it has a door socket on its outer side (the
		# catalogue's check keeps a socket's approach clear), one per cell along that side.
		var rx := int(r[0])
		var ry := int(r[1])
		var dsides: String = sec.doors
		for i in int(sec.cells[0]):
			if ry == 0 and dsides.contains("N"): spawns.append(o + Vector2(cw * (i + 0.5), 50))
			if ry + int(sec.cells[1]) == gh and dsides.contains("S"): spawns.append(o + Vector2(cw * (i + 0.5), rs.y - 50))
		for i in int(sec.cells[1]):
			if rx == 0 and dsides.contains("W"): spawns.append(o + Vector2(50, ch * (i + 0.5)))
			if rx + int(sec.cells[0]) == gw and dsides.contains("E"): spawns.append(o + Vector2(rs.x - 50, ch * (i + 0.5)))
	# Racks left over: the spare spots, clear of anything solid, as far apart as the floor allows.
	spare_spots.shuffle()
	for spot: Vector2 in spare_spots:
		if racks.is_empty():
			break
		if _clear(spot, groups, 46.0):
			groups.Props.add_child(_rack(racks.pop_front(), spot, n_id))
			n_id += 1
	# Walls between the rooms, with doorways where the layout opens them.
	var gates: Array = []
	var tpl_gates := template.get_node_or_null("Gates")
	if tpl_gates != null:
		for g in tpl_gates.get_children():
			gates.append(g.position)
	for x in gw:
		for y in gh:
			for e in ["E", "S"]:
				var nb := Vector2i(x + (1 if e == "E" else 0), y + (1 if e == "S" else 0))
				if nb.x >= gw or nb.y >= gh or owner.get(Vector2i(x, y)) == owner.get(nb):
					continue
				var is_open: bool = open.has([x, y, e])
				if e == "E":
					var X := float(x + 1) * cw
					_wall_with_gap(groups.Walls, Vector2(X, float(y) * ch), Vector2(X, float(y + 1) * ch), WALL_T, door if is_open else 0.0, gates)
				else:
					var Y := float(y + 1) * ch
					_wall_with_gap(groups.Walls, Vector2(float(x) * cw, Y), Vector2(float(x + 1) * cw, Y), WALL_T, door if is_open else 0.0, gates)
	# Round the floor: solid, but for the template's gates (sealed until the run is won).
	_outer(groups.Walls, size, gates, door)
	if tpl_gates != null:
		template.remove_child(tpl_gates)
		lv.add_child(tpl_gates)
	# The cage you arrive in.
	var cage: Node2D = CageScript.new()
	cage.name = "Cage"
	cage.position = lv.start
	lv.add_child(cage)
	floor_node.set_materials(mats)
	lv.spawns = _spread(spawns, lv.start)
	lv.cells = cells
	template.free()
	return lv

static func _rack(r: Dictionary, at: Vector2, n: int) -> Node2D:
	var k: Node2D = RackScript.new()
	k.name = "Rack%d" % n
	k.position = at
	k.kind = r.kind
	k.item = r.item
	k.slot = r.slot
	k.tier = r.tier
	return k

## Nothing solid (a wall, a pit, another rack) within `r` of `p`?
static func _clear(p: Vector2, groups: Dictionary, r: float) -> bool:
	for w in groups.Walls.get_children():
		if Rect2(w.position - w.size * 0.5, w.size).grow(r).has_point(p):
			return false
	for h in groups.Hazards.get_children():
		if Rect2(h.position - h.size * 0.5, h.size).grow(r).has_point(p):
			return false
	for k in groups.Props.get_children():
		if k.position.distance_to(p) < r * 2.0:
			return false
	return true

## A wall from `a` to `b` (straight, along x or y), `gap` wide doorway in its middle. Cut back
## near any gate in the floor's outer wall, so a gate always opens into the rooms.
static func _wall_with_gap(parent: Node, a: Vector2, b: Vector2, t: float, gap: float, gates: Array) -> void:
	var horizontal := absf(b.x - a.x) > absf(b.y - a.y)
	var len := (b - a).length()
	var mid := len * 0.5
	var pieces: Array = []
	if gap > 0.0:
		pieces = [[0.0, mid - gap * 0.5], [mid + gap * 0.5, len]]
	else:
		pieces = [[0.0, len]]
	for g: Vector2 in gates:
		var along := (g - a).dot((b - a).normalized())
		var off := absf((g - a).cross((b - a).normalized()))
		if off < 60.0:   # This wall runs into a gate: stop it short of the gate's passage.
			var cut: Array = []
			for pc in pieces:
				if pc[1] <= along - 90.0 or pc[0] >= along + 90.0:
					cut.append(pc)
				else:
					if pc[0] < along - 90.0: cut.append([pc[0], along - 90.0])
					if pc[1] > along + 90.0: cut.append([along + 90.0, pc[1]])
			pieces = cut
	for pc in pieces:
		if pc[1] - pc[0] < 4.0:
			continue
		var w: StaticBody2D = WallScript.new()
		var c: float = (pc[0] + pc[1]) * 0.5
		if horizontal:
			w.position = a + Vector2(c, 0)
			w.size = Vector2(pc[1] - pc[0], t)
		else:
			w.position = a + Vector2(0, c)
			w.size = Vector2(t, pc[1] - pc[0])
		parent.add_child(w)

static func _outer(parent: Node, size: Vector2, gates: Array, gate_w: float) -> void:
	var T := OUTER_T
	var sides := [
		[Vector2(-T, -T * 0.5), Vector2(size.x + T, -T * 0.5)], [Vector2(-T, size.y + T * 0.5), Vector2(size.x + T, size.y + T * 0.5)],
		[Vector2(-T * 0.5, 0), Vector2(-T * 0.5, size.y)], [Vector2(size.x + T * 0.5, 0), Vector2(size.x + T * 0.5, size.y)]]
	for sd in sides:
		var a: Vector2 = sd[0]
		var b: Vector2 = sd[1]
		var horizontal := absf(b.x - a.x) > absf(b.y - a.y)
		var len := (b - a).length()
		var gaps := []
		for g: Vector2 in gates:
			if absf((g - a).cross((b - a).normalized())) < 4.0:
				var along := (g - a).dot((b - a).normalized())
				gaps.append([along - gate_w * 0.5, along + gate_w * 0.5])
		gaps.sort()
		var pos := 0.0
		for gp in gaps + [[len, len]]:
			if gp[0] > pos:
				var w: StaticBody2D = WallScript.new()
				var c: float = (pos + gp[0]) * 0.5
				w.position = a + ((b - a).normalized() * c)
				w.size = Vector2(gp[0] - pos, T) if horizontal else Vector2(T, gp[0] - pos)
				parent.add_child(w)
			pos = gp[1]

## Paint material `id` into the floor's material map over `rect` (world px).
static func _paint(img: Image, rect: Rect2, id: int) -> void:
	var c := Color(id * 40.0 / 255.0, 0, 0)
	for y in range(int(rect.position.y / MAT_CELL), int(ceil(rect.end.y / MAT_CELL))):
		for x in range(int(rect.position.x / MAT_CELL), int(ceil(rect.end.x / MAT_CELL))):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, c)

## Wave entrances, none on top of you when you arrive.
static func _spread(spawns: PackedVector2Array, start: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for s in spawns:
		if s.distance_to(start) > 420.0:
			out.append(s)
	return out

static func _decor_kinds() -> Dictionary:
	var f := FileAccess.open("res://assets/art/decor/decor.json", FileAccess.READ)
	if f == null:
		return {}
	var j = JSON.parse_string(f.get_as_text())
	var kinds: Dictionary = j.get("kinds", j) if j is Dictionary else {}
	return kinds

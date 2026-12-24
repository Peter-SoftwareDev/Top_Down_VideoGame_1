@tool
extends Node2D
## The room's floor.
##
## If baked floor art exists (see tools/pixelart/bake_test_room.py), it's shown with its
## normal map so torchlight shades the stones. Otherwise a gray-box grid is drawn.
## The bake also writes a small material map, used for footstep noise.

@export var size: Vector2 = Vector2(1400, 900):
	set(value):
		size = value
		queue_redraw()
@export var tile: float = 64.0
## Baked floor colours. Leave empty for the gray-box grid.
@export_file("*.png") var albedo_path: String = ""
@export_file("*.png") var normal_path: String = ""
## Material map: one pixel per `material_cell` world pixels, red channel = material id.
@export_file("*.png") var materials_path: String = ""
@export var material_cell: int = 16
## A floor built at run start (FloorBuilder.gd): its art, stitched together from the sections'.
var albedo_image: Image
var normal_image: Image

const Assets = preload("res://scripts/Assets.gd")
const MATERIALS := ["stone", "straw", "iron", "brick", "water", "wood", "sand"]

var _sprite: Sprite2D
var _materials: Image

func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("floor")
	var albedo: Texture2D = Assets.texture(albedo_path) if albedo_path != "" else null
	if albedo == null and albedo_image != null:
		albedo = ImageTexture.create_from_image(albedo_image)
	if albedo != null:
		var ct := CanvasTexture.new()
		ct.diffuse_texture = albedo
		if normal_path != "":
			ct.normal_texture = Assets.texture(normal_path)
		elif normal_image != null:
			ct.normal_texture = ImageTexture.create_from_image(normal_image)
		_sprite = Sprite2D.new()
		_sprite.texture = ct
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(_sprite)
	if materials_path != "":
		_materials = Assets.image(materials_path)
	queue_redraw()

## A floor built at run start (FloorBuilder.gd) hands over its material map directly.
func set_materials(img: Image) -> void:
	_materials = img
	_water_done = false
	_water_spots.clear()

## Is this world position on this floor (or just off its edge, in a wall or doorway)?
func contains(world_pos: Vector2) -> bool:
	return Rect2(global_position - size * 0.5, size).grow(24.0).has_point(world_pos)

## The floor material at a world position: "stone", "straw", "iron", "brick" or "water".
func material_at(world_pos: Vector2) -> String:
	if _materials == null:
		return "stone"
	var local := world_pos - (global_position - size * 0.5)
	var cx := int(local.x / material_cell)
	var cy := int(local.y / material_cell)
	if cx < 0 or cy < 0 or cx >= _materials.get_width() or cy >= _materials.get_height():
		return "stone"
	var id := int(round(_materials.get_pixel(cx, cy).r * 255.0 / 40.0))
	return MATERIALS[clampi(id, 0, MATERIALS.size() - 1)]

## The connected patch of floor of the same material as `world_pos` (iron plates, a
## puddle), as a set of material cells {Vector2i: true}, at most `max_cells` of them.
## Rift lightning runs across a whole patch of iron or water.
func region(world_pos: Vector2, max_cells: int = 900) -> Dictionary:
	var out := {}
	if _materials == null:
		return out
	var origin := global_position - size * 0.5
	var start := Vector2i(int((world_pos.x - origin.x) / material_cell), int((world_pos.y - origin.y) / material_cell))
	var w := _materials.get_width()
	var h := _materials.get_height()
	if start.x < 0 or start.y < 0 or start.x >= w or start.y >= h:
		return out
	var id := int(round(_materials.get_pixel(start.x, start.y).r * 255.0 / 40.0))
	var queue: Array[Vector2i] = [start]
	out[start] = true
	var i := 0
	while i < queue.size() and out.size() < max_cells:
		var c := queue[i]
		i += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if out.has(n) or n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
				continue
			if int(round(_materials.get_pixel(n.x, n.y).r * 255.0 / 40.0)) == id:
				out[n] = true
				queue.append(n)
	return out

## Puddles you can stand in (water floor, not deep water): where burning guards run to.
var _water_spots: Array = []
var _water_done := false
func water_spots() -> Array:
	if _water_done or _materials == null:
		return _water_spots
	_water_done = true
	var fx = load("res://scripts/Fx.gd")
	var layers = load("res://scripts/Layers.gd")
	var space := get_world_2d().direct_space_state
	var q := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 16.0
	q.shape = circle
	q.collision_mask = layers.WORLD | layers.LOW_WALL | layers.HAZARD_EDGE | layers.HAZARD_ZONE
	q.collide_with_areas = true
	for y in _materials.get_height():
		for x in _materials.get_width():
			if int(round(_materials.get_pixel(x, y).r * 255.0 / 40.0)) == 4:
				var w := cell_center(Vector2i(x, y))
				q.transform = Transform2D(0.0, w)
				if space.intersect_shape(q, 1).is_empty():   # Somewhere a body can actually stand.
					_water_spots.append(w)
	return _water_spots

func nearest_water(pos: Vector2, max_dist: float) -> Vector2:
	var best := Vector2.INF
	var bd := max_dist
	for w in water_spots():
		var d: float = pos.distance_to(w)
		if d < bd:
			bd = d
			best = w
	return best

## The material cell a world position falls in (matches the keys of region()).
func cell_at(world_pos: Vector2) -> Vector2i:
	var local := world_pos - (global_position - size * 0.5)
	return Vector2i(int(floor(local.x / material_cell)), int(floor(local.y / material_cell)))

# --- Flooding (the Sluice Mother opens the sluices) -----------------------------------------

## Cells turned to water, with what they were before: {Vector2i: Color}.
var _flooded := {}
## The flooded areas, for drawing the water: [Rect2].
var flood_rects: Array[Rect2] = []

## Turn every material cell inside `world_rect` to water (shallow: you can stand in it).
## Lightning then runs through it, footsteps splash, fire won't burn there.
## Returns how many cells changed.
func flood(world_rect: Rect2) -> int:
	if _materials == null:
		return 0
	var water_id := MATERIALS.find("water")
	var a := cell_at(world_rect.position)
	var b := cell_at(world_rect.end - Vector2(0.01, 0.01))
	var n := 0
	for y in range(maxi(a.y, 0), mini(b.y + 1, _materials.get_height())):
		for x in range(maxi(a.x, 0), mini(b.x + 1, _materials.get_width())):
			var px := _materials.get_pixel(x, y)
			if int(round(px.r * 255.0 / 40.0)) == water_id:
				continue
			_flooded[Vector2i(x, y)] = px
			_materials.set_pixel(x, y, Color(water_id * 40.0 / 255.0, px.g, px.b, px.a))
			n += 1
	flood_rects.append(world_rect)
	_water_done = false
	_water_spots.clear()
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.forget_floor(world_rect)
	queue_redraw()
	return n

## Drain every flood: the floor goes back to what it was.
func drain() -> void:
	for c in _flooded:
		_materials.set_pixel(c.x, c.y, _flooded[c])
	_flooded.clear()
	var field := get_tree().get_first_node_in_group("fire_field")
	for r in flood_rects:
		if field != null:
			field.forget_floor(r)
	flood_rects.clear()
	_water_done = false
	_water_spots.clear()
	queue_redraw()

## Drain one flood (a sluice's channel running dry), leaving any others.
func drain_rect(world_rect: Rect2) -> void:
	var i := flood_rects.find(world_rect)
	if i < 0:
		return
	flood_rects.remove_at(i)
	var a := cell_at(world_rect.position)
	var b := cell_at(world_rect.end - Vector2(0.01, 0.01))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var c := Vector2i(x, y)
			if not _flooded.has(c):
				continue
			var still := false   # Another flood still covers this cell.
			for r in flood_rects:
				if r.has_point(cell_center(c)):
					still = true
					break
			if not still:
				_materials.set_pixel(x, y, _flooded[c])
				_flooded.erase(c)
	_water_done = false
	_water_spots.clear()
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.forget_floor(world_rect)

func is_flooded(world_pos: Vector2) -> bool:
	return _flooded.has(cell_at(world_pos))

## The world centre of a material cell.
func cell_center(c: Vector2i) -> Vector2:
	return global_position - size * 0.5 + (Vector2(c) + Vector2(0.5, 0.5)) * material_cell

func _draw() -> void:
	if _sprite != null:
		return
	var r := Rect2(-size * 0.5, size)
	draw_rect(r, Color(0.2, 0.19, 0.21))
	var cols := int(size.x / tile)
	var rows := int(size.y / tile)
	for gx in cols:
		for gy in rows:
			var h: int = absi((gx * 73856093) ^ (gy * 19349663))
			if h % 7 == 0:
				var p := r.position + Vector2(gx, gy) * tile
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(tile - 4, tile - 4)), Color(0, 0, 0, 0.12))
	var x := r.position.x
	while x <= r.end.x:
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(0, 0, 0, 0.22), 1.0)
		x += tile
	var y := r.position.y
	while y <= r.end.y:
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(0, 0, 0, 0.22), 1.0)
		y += tile

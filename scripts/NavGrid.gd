extends Node
## Pathfinding for enemies: a grid over the room marking which cells a body can stand in.
##
## Walls, barricades and pit/water rims are solid, padded by a body's radius so paths keep
## clear of corners. Enemies ask for a path only when a straight line to their target is
## blocked. The grid is rebuilt when the room changes shape (a pit crumbling).

const L = preload("res://scripts/Layers.gd")
const CELL := 16.0
const PAD := 15.0
const BLOCKING := L.WORLD | L.LOW_WALL | L.HAZARD_EDGE

## The area to cover, in world coordinates.
@export var bounds := Rect2(0, 0, 2200, 2000)

var astar := AStarGrid2D.new()
var ready_to_use := false

func _ready() -> void:
	add_to_group("nav")
	# Wait for walls and hazards to register their collision shapes.
	await get_tree().physics_frame
	await get_tree().physics_frame
	rebuild()

func rebuild() -> void:
	var w := int(ceil(bounds.size.x / CELL))
	var h := int(ceil(bounds.size.y / CELL))
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = bounds.position + Vector2(CELL, CELL) * 0.5
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	astar.fill_solid_region(astar.region, false)   # update() keeps old solid cells: clear them (an opened gate)
	var space := get_viewport().world_2d.direct_space_state
	var q := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = PAD
	q.shape = circle
	q.collision_mask = BLOCKING
	q.collide_with_areas = false
	for y in h:
		for x in w:
			q.transform = Transform2D(0.0, astar.offset + Vector2(x, y) * CELL)
			if not space.intersect_shape(q, 1).is_empty():
				astar.set_point_solid(Vector2i(x, y), true)
	# Frostglass ice: frozen deep water is floor (IceField.gd).
	var ice := get_tree().get_first_node_in_group("ice_field")
	if ice != null and not ice.patches.is_empty():
		for y in h:
			for x in w:
				var c := Vector2i(x, y)
				if astar.is_point_solid(c) and ice.covers(astar.offset + Vector2(x, y) * CELL, -PAD):
					q.transform = Transform2D(0.0, astar.offset + Vector2(x, y) * CELL)
					q.collision_mask = L.WORLD | L.LOW_WALL
					if space.intersect_shape(q, 1).is_empty():
						astar.set_point_solid(c, false)
					q.collision_mask = BLOCKING
	ready_to_use = true

func _cell(p: Vector2) -> Vector2i:
	var c := Vector2i(((p - bounds.position) / CELL).floor())
	return c.clamp(Vector2i.ZERO, astar.region.size - Vector2i.ONE)

## The nearest open cell to `c` (bodies can stand right next to a wall).
func _open(c: Vector2i) -> Vector2i:
	if not astar.is_point_solid(c):
		return c
	for r in range(1, 6):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := (c + Vector2i(dx, dy)).clamp(Vector2i.ZERO, astar.region.size - Vector2i.ONE)
				if not astar.is_point_solid(n):
					return n
	return c

## A list of world points from `from` to `to`, walking round obstacles. Empty if none.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	if not ready_to_use:
		return PackedVector2Array()
	var a := _open(_cell(from))
	var b := _open(_cell(to))
	# No open cell near one end (out in the water after the ice thaws, say): there's no path,
	# and asking AStarGrid2D for one from a solid cell can crash the engine.
	if astar.is_point_solid(a) or astar.is_point_solid(b):
		return PackedVector2Array()
	return astar.get_point_path(a, b, true)

## The open cell a body at `p` stands in, as an index (-1 if there's none near: out in the water).
func cell_index(p: Vector2) -> int:
	if not ready_to_use:
		return -1
	var c := _open(_cell(p))
	if astar.is_point_solid(c):
		return -1
	return c.y * astar.region.size.x + c.x

## Every open cell reachable on foot from `p` (1 = reachable), indexed as cell_index.
func reachable_from(p: Vector2) -> PackedByteArray:
	var w := astar.region.size.x
	var h := astar.region.size.y
	var seen := PackedByteArray()
	seen.resize(w * h)
	var start := cell_index(p)
	if start < 0:
		return seen
	var stack: Array[int] = [start]
	seen[start] = 1
	while not stack.is_empty():
		var i: int = stack.pop_back()
		var x := i % w
		@warning_ignore("integer_division")
		var y := i / w
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var j := ny * w + nx
			if seen[j] == 0 and not astar.is_point_solid(Vector2i(nx, ny)):
				seen[j] = 1
				stack.append(j)
	return seen

## How many cells a body can stand in.
func open_count() -> int:
	var n := 0
	for y in astar.region.size.y:
		for x in astar.region.size.x:
			if not astar.is_point_solid(Vector2i(x, y)):
				n += 1
	return n

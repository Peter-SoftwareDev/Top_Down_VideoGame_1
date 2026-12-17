extends Node2D
## RIMEGLASS ice: what a burst rimeglass leaves behind (Throwable.gd). One field per room holds
## every patch: a circle of ice, with holes where fire or steam has melted it.
##
## - Frozen water is floor: deep water (the reservoir) can be walked on, by you and by them (the
##   pool's rim lets anyone standing on the ice through, and the nav grid opens those cells), and
##   puddles and flood water stop carrying Rift lightning. Ice over plain floor is just ice.
## - Ice is slick: guards who hurry slip, and knocks slide further (Enemy.in_grease()).
## - It lasts the rest of the wave and the break after it. When the NEXT wave comes in it cracks
##   (a couple of seconds of warning: cracks and a groan), then it's gone, and anyone standing
##   where deep water was goes in (a guard drowns; you take the fall, or die on a Sheer drop).
## - Fire melts it back to water at once (a fire on the frozen reservoir drops whoever's on it);
##   steam melts a small hole. The room never makes ice (or melts it) on its own.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const FrostArt = preload("res://scripts/FrostArt.gd")
const Sfx = preload("res://scripts/Sfx.gd")

const CRACK_TIME := 2.0
const FIRE_MELT := 30.0      # Radius of the hole a burning cell melts.
const STEAM_MELT := 30.0

## [{pos, r, holes: [[pos, r], ...]}]
var patches: Array = []
var cracking := 0.0
## Bodies currently let through the water's rims (body -> true).
var _passing := {}
var _seed := 0

static func get_field(node: Node) -> Node:
	return node.get_tree().get_first_node_in_group("ice_field")

## The field for this room, made on first use.
static func ensure(node: Node) -> Node:
	var f := get_field(node)
	if f == null:
		f = load("res://scripts/IceField.gd").new()
		node.get_tree().current_scene.add_child(f)
	return f

## Is there ice at `pos`?
static func frozen_at(node: Node, pos: Vector2) -> bool:
	if node == null or not node.is_inside_tree():
		return false
	var f := get_field(node)
	return f != null and f.covers(pos)

func _ready() -> void:
	add_to_group("ice_field")
	z_index = 0   # After the level (floor and water) in the tree, before everyone standing on it.
	_seed = randi()

func covers(pos: Vector2, margin: float = 0.0) -> bool:
	for p in patches:
		if pos.distance_to(p.pos) <= float(p.r) + margin:
			var melted := false
			for h in p.holes:
				if pos.distance_to(h[0]) <= float(h[1]):
					melted = true
					break
			if not melted:
				return true
	return false

## A rimeglass burst: a new patch.
func add_patch(pos: Vector2, r: float) -> void:
	patches.append({"pos": pos, "r": r, "holes": [], "water": _water_at(pos)})
	_rebuild_nav()
	queue_redraw()

## Open water under `pos` (ice or no ice): which look the patch takes.
func _water_at(pos: Vector2) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = pos
	q.collision_mask = L.HAZARD_ZONE
	q.collide_with_areas = true
	q.collide_with_bodies = false
	for hit in get_world_2d().direct_space_state.intersect_point(q, 4):
		var h = hit.collider.get_parent()
		if h != null and h.has_method("kill_cause") and h.kill_cause() == "water":
			return true
	var f := Fx.floor_at(self, pos)
	return f != null and f.has_method("material_at") and f.material_at(pos) == "water"

## Fire or steam at `pos`: a hole of radius `r` melts in any ice there.
func melt_at(pos: Vector2, r: float) -> bool:
	if not covers(pos, r * 0.5):
		return false
	for p in patches:
		if pos.distance_to(p.pos) <= float(p.r) + r:
			p.holes.append([pos, r])
	Sfx.play(self, "quench", pos, -6.0)
	_rebuild_nav()
	queue_redraw()
	return true

## The next wave is coming in: crack, then go.
func thaw() -> void:
	if patches.is_empty() or cracking > 0.0:
		return
	cracking = CRACK_TIME
	Sfx.play(self, "crumble", patches[0].pos, -2.0, 0.7)
	Fx.popup(self, patches[0].pos + Vector2(0, -30), "CRACK...", Color(0.8, 0.92, 1.0))
	queue_redraw()

func _physics_process(delta: float) -> void:
	if cracking > 0.0:
		cracking -= delta
		if int(cracking * 4.0) != int((cracking + delta) * 4.0):
			Sfx.play(self, "plank_creak", patches[0].pos if not patches.is_empty() else Vector2.INF, -6.0, 1.4)
		if cracking <= 0.0:
			cracking = 0.0
			_gone()
			return
		queue_redraw()
	_let_through()

## The ice is gone: the water's back, and the floor's just floor.
func _gone() -> void:
	patches.clear()
	for b in _passing.keys():
		_release(b)
	_passing.clear()
	Sfx.play(self, "splash", Vector2.INF, -4.0)
	_rebuild_nav()
	queue_redraw()

## Anyone standing on the ice (near deep water) may cross the water's rim: his collision mask
## drops the rim layer, as a knocked body's does; off the ice, it's back. (Only near water, so
## ice by a pit's edge doesn't let anyone walk into the pit.)
func _let_through() -> void:
	var waters: Array = []
	for h in get_tree().get_nodes_in_group("hazard"):
		if h.kill_cause() == "water":
			waters.append(h)
	var bodies: Array = []
	for g in ["enemy", "player", "crate"]:
		bodies.append_array(get_tree().get_nodes_in_group(g))
	for b in _passing.keys():
		if not is_instance_valid(b):
			_passing.erase(b)   # Gone (dead, freed): nothing to restore.
	for b in bodies:
		if not is_instance_valid(b) or not (b is PhysicsBody2D) or b.is_queued_for_deletion():
			continue
		var r: float = float(b.get("radius")) if b.get("radius") != null else 12.0
		var on := not patches.is_empty() and covers(b.global_position, r + 4.0) and _near_water(waters, b.global_position)
		if on:
			_passing[b] = true
			if b.collision_mask & L.HAZARD_EDGE:
				b.collision_mask = b.collision_mask & ~L.HAZARD_EDGE
		elif _passing.has(b):
			_release(b)
			_passing.erase(b)

func _near_water(waters: Array, pos: Vector2) -> bool:
	for h in waters:
		var a: Rect2 = Rect2(h.global_position + h.area.position, h.area.size).grow(40.0)
		if a.has_point(pos):
			return true
	return false

## Off the ice: the rim stops him again (unless he's being knocked about, whose own mask
## comes back when he lands).
func _release(b: Variant) -> void:
	if not is_instance_valid(b) or b.is_queued_for_deletion():
		return
	if b.get("knocked") == true or (b.get("state") != null and b.get("State") != null and b.state == b.State.KNOCKED):
		return
	if Fx.inside_hazard_rim(b, b.global_position) != "":
		return   # Over open water now: in he goes (and the fall puts his collision right).
	b.collision_mask = b.collision_mask | L.HAZARD_EDGE

## Rebuilding the nav grid mid-physics-step crashes the engine: do it once the step is over.
func _rebuild_nav() -> void:
	for n in get_tree().get_nodes_in_group("nav"):
		if n.has_method("rebuild"):
			n.rebuild.call_deferred()

## Pale blue-white ice with a frosty rim and a few cracks; while it's cracking, more cracks and
## darker water showing through.
func _draw() -> void:
	var thaw := 1.0 - cracking / CRACK_TIME if cracking > 0.0 else 0.0
	for i in patches.size():
		var p: Dictionary = patches[i]
		var c: Vector2 = p.pos
		var r: float = p.r
		FrostArt.draw_patch(self, c, r, "water" if p.get("water", false) else "floor", thaw, _seed + i * 7919)
		# Melted holes: dark water (or bare floor) showing through, with a wet edge.
		for k in p.holes.size():
			var h: Array = p.holes[k]
			FrostArt.draw_hole(self, h[0], h[1], p.get("water", false), _seed + i * 7919 + k * 131)

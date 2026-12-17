extends RefCounted
## Small helpers for feedback effects: floating text, rings, noise, shake, hit stop, drops.

const FloatText = preload("res://scripts/fx/FloatText.gd")
const Ring = preload("res://scripts/fx/Ring.gd")
const Sparks = preload("res://scripts/fx/Sparks.gd")
const FrostBurst = preload("res://scripts/fx/FrostBurst.gd")
const Pickup = preload("res://scripts/Pickup.gd")
const L = preload("res://scripts/Layers.gd")

static func _layer(node: Node) -> Node:
	var layer := node.get_tree().get_first_node_in_group("fx_layer")
	return layer if layer != null else node.get_tree().current_scene

## Text that floats up and fades, e.g. "STUNNED" or "FELL!".
static func popup(node: Node, pos: Vector2, text: String, color: Color = Color.WHITE) -> void:
	var f := FloatText.new()
	f.text = text
	f.color = color
	f.position = pos
	_layer(node).add_child(f)

## An expanding circle.
static func ring(node: Node, pos: Vector2, radius: float, color: Color) -> void:
	var r := Ring.new()
	r.max_radius = radius
	r.color = color
	r.position = pos
	_layer(node).add_child(r)

## Frostglass shattering: a snow-white flash, splinters of ice and settling snow over a splash
## of `radius` (fx/FrostBurst.gd).
static func frost_burst(node: Node, pos: Vector2, radius: float = 60.0) -> void:
	var b := FrostBurst.new()
	b.radius = radius
	b.position = pos
	_layer(node).add_child(b)

## A burst of streaks from a hit, flying mostly along `dir`. `kind`: "steel" (a blade's
## sparks), "blunt" (chips and dust), "parry" (a bright shower), "block" (sparks off a shield).
static func sparks(node: Node, pos: Vector2, dir: Vector2, kind: String = "steel") -> void:
	var s := Sparks.new()
	s.position = pos
	s.dir = dir.normalized() if dir != Vector2.ZERO else Vector2.RIGHT
	match kind:
		"blunt":
			s.color = Color(0.85, 0.75, 0.6, 0.9)
			s.count = 7
			s.speed = 200.0
			s.length = 4.0
			s.width = 3.0
			s.spread = 1.2
		"parry":
			s.color = Color(1.0, 0.95, 0.6)
			s.count = 10
			s.speed = 340.0
			s.length = 9.0
			s.spread = 1.6
			s.life = 0.3
		"block":
			s.color = Color(0.9, 0.9, 1.0)
			s.count = 6
			s.spread = 1.4
		_:
			s.color = Color(1.0, 0.92, 0.7)
	_layer(node).add_child(s)

## A sound in the world. Unaware enemies inside the radius come to investigate.
static func noise(node: Node, pos: Vector2, radius: float) -> void:
	ring(node, pos, radius, Color(1.0, 0.9, 0.5, 0.45))
	node.get_tree().call_group("enemy", "hear_noise", pos, radius)

## Is `pos` inside any hazard's rim (where nobody can stand)? Returns how they'd die there
## ("pit", "water", "fire") or "".
static func inside_hazard_rim(node: Node, pos: Vector2) -> String:
	for h in node.get_tree().get_nodes_in_group("hazard"):
		if h.has_method("inside_rim") and h.inside_rim(pos):
			if h.kill_cause() == "water" and frozen_at(node, pos):
				continue   # Frostglass ice: frozen water is floor.
			return h.kill_cause()
	return ""

## Is there frostglass ice at `pos` (IceField.gd)?
static func frozen_at(node: Node, pos: Vector2) -> bool:
	var f := node.get_tree().get_first_node_in_group("ice_field") if node != null and node.is_inside_tree() else null
	return f != null and f.covers(pos)

## A guard raising the alarm. Unaware guards in range run to `target`.
static func alarm(node: Node, pos: Vector2, radius: float, target: Vector2) -> void:
	ring(node, pos, radius, Color(1.0, 0.3, 0.25, 0.6))
	node.get_tree().call_group("enemy", "hear_alarm", node, pos, radius, target)

static func shake(node: Node, amount: float) -> void:
	node.get_tree().call_group("player", "add_shake", amount)

## Briefly slow time. Tiny `time_scale` for a split second = hit stop; ~0.3 for longer = slow motion.
static func hitstop(node: Node, duration: float, time_scale: float) -> void:
	node.get_tree().call_group("game", "hitstop", duration, time_scale)

static func in_hazard(node: Node, pos: Vector2) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = pos
	q.collision_mask = L.HAZARD_ZONE
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return not node.get_tree().current_scene.get_world_2d().direct_space_state.intersect_point(q, 1).is_empty()

## Is this point inside a cloud of steam?
static func in_steam(node: Node, pos: Vector2) -> bool:
	for s in node.get_tree().get_nodes_in_group("steam"):
		if s.contains(pos):
			return true
	return false

## The floor under a world position. Usually there's one floor; once the run is won all four
## floors are loaded side by side, so ask by position.
static func floor_at(node: Node, pos: Vector2) -> Node:
	var first: Node = null
	for f in node.get_tree().get_nodes_in_group("floor"):
		if f.contains(pos):
			return f
		if first == null:
			first = f
	return first

## What hazard is at a point: "pit", "water", or "" for solid floor.
static func hazard_at(node: Node, pos: Vector2) -> String:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = pos
	q.collision_mask = L.HAZARD_ZONE
	q.collide_with_areas = true
	q.collide_with_bodies = false
	for hit in node.get_tree().current_scene.get_world_2d().direct_space_state.intersect_point(q, 4):
		var h = hit.collider.get_parent()
		if h != null and h.has_method("kill_cause"):
			if h.kill_cause() == "water" and frozen_at(node, pos):
				continue   # Frozen over.
			return h.kill_cause()
	return ""

## Drop ammo on the floor. Anything that lands in a pit or water is lost.
static func drop(node: Node, pos: Vector2, kind: String, amount: int = 1) -> void:
	if amount <= 0:
		return
	if in_hazard(node, pos):
		ring(node, pos, 14.0, Color(0.6, 0.8, 1.0, 0.7))
		return
	var p := Pickup.new()
	p.kind = kind
	p.amount = amount
	p.position = pos
	node.get_tree().current_scene.add_child.call_deferred(p)

## How lit a spot is, 0 (pitch dark) to 1 (right by a flame), from torches and braziers.
## Tall walls cast shadows. The player's own dim sight-light doesn't count.
const AMBIENT_LIGHT := 0.0
static func light_level(node: Node, pos: Vector2) -> float:
	var level := AMBIENT_LIGHT
	var space: PhysicsDirectSpaceState2D = node.get_tree().current_scene.get_world_2d().direct_space_state
	for t in node.get_tree().get_nodes_in_group("torch"):
		if not t.lit:
			continue
		var d: float = t.global_position.distance_to(pos)
		if d >= t.light_radius:
			continue
		var l := 1.0 - pow(d / t.light_radius, 2.0)
		if l <= level:
			continue
		var q := PhysicsRayQueryParameters2D.create(t.global_position, pos, L.WORLD)
		if space.intersect_ray(q).is_empty():
			level = l
	return clampf(level, 0.0, 1.0)

## A soft round texture used for lights.
static func radial_texture(px: int = 256) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = px
	t.height = px
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t

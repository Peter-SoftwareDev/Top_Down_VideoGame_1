extends Node2D
## FROSTGLASS ice: what a burst frostglass leaves behind (Throwable.gd). One field per room holds
## every patch: a circle of ice, with holes where fire or steam has melted it.
##
## - Frozen water is floor: deep water (the reservoir) can be walked on, by you and by them (the
##   pool's rim lets anyone standing on the ice through, and the nav grid opens those cells), and
##   puddles and flood water stop carrying Rift lightning. Ice over plain floor is just ice.
## - Ice is slick: guards who hurry slip, and knocks slide further (Enemy.in_grease()).
## - It lasts the rest of the wave and the break after it. Over the break's last WARN_TIME
##   seconds it warns: cracks spread, the frozen water's edge pulses, it groans more and more
##   often, and while you stand on frozen water an ice badge with a countdown ring hangs over
##   you. When the NEXT wave comes in it cracks for CRACK_TIME, then it's gone, and anyone standing
##   where deep water was goes in (a guard drowns; you take the fall, or die on a Sheer drop).
## - Fire melts it back to water at once (a fire on the frozen reservoir drops whoever's on it);
##   steam melts a small hole. The room never makes ice (or melts it) on its own.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const FrostArt = preload("res://scripts/FrostArt.gd")
const Sfx = preload("res://scripts/Sfx.gd")

const CRACK_TIME := 2.0
const WARN_TIME := 10.0      # The break's last seconds: the ice warns it's going.
## How far into the cracks the warning gets before the wave (the rest comes as it breaks).
const WARN_THAW := 0.45
const FIRE_MELT := 30.0      # Radius of the hole a burning cell melts.
const STEAM_MELT := 30.0

## [{pos, r, holes: [[pos, r], ...]}]
var patches: Array = []
var cracking := 0.0
## Bodies currently let through the water's rims (body -> true).
var _passing := {}
var _seed := 0
## 0..1 through the warning before the break ends (0: no warning).
var warn := 0.0
var _groan_cd := 0.0
## The badge over you while you stand on frozen water as it warns or cracks.
var _badge: Node2D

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
	_badge = Node2D.new()
	_badge.z_index = 60
	_badge.draw.connect(_draw_badge)
	add_child(_badge)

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

## A frostglass burst: a new patch.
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

## Seconds until the next wave comes in and the ice goes (INF if it isn't coming yet).
func time_left() -> float:
	if cracking > 0.0:
		return cracking
	var game := get_tree().get_first_node_in_group("game")
	if game == null or game.get("mode") != "combat" or int(game.get("wave_alive")) > 0 \
			or game.get("cage_due") == true or game.get("descending") == true:
		return INF
	return float(game.get("wave_break")) + CRACK_TIME

## Is there ice over deep water (the kind that drops you)?
func over_water() -> bool:
	for p in patches:
		if p.get("water", false):
			return true
	return false

## You're on frozen water, and it's going soon.
func player_at_risk() -> bool:
	if patches.is_empty() or (warn <= 0.0 and cracking <= 0.0):
		return false
	var p := get_tree().get_first_node_in_group("player") as Node2D
	return p != null and not p.is_dead and covers(p.global_position) and _over_water(p.global_position)

func _over_water(pos: Vector2) -> bool:
	for h in get_tree().get_nodes_in_group("hazard"):
		if h.kill_cause() == "water" and h.has_method("inside_rim") and h.inside_rim(pos):
			return true
	return false

## The break's last seconds: more cracks, a pulsing edge, groans closer and closer together.
func _warn_tick(delta: float) -> void:
	var was := warn
	var left := time_left() - CRACK_TIME
	warn = 0.0 if patches.is_empty() or cracking > 0.0 or left > WARN_TIME else clampf(1.0 - left / WARN_TIME, 0.0, 1.0)
	if warn <= 0.0:
		return
	if was <= 0.0:
		_groan_cd = 0.0
		Fx.popup(self, patches[0].pos + Vector2(0, -30), "the ice groans...", Color(0.8, 0.92, 1.0))
	_groan_cd -= delta
	if _groan_cd <= 0.0:
		_groan_cd = lerpf(2.2, 0.6, warn)
		var at: Vector2 = patches[randi() % patches.size()].pos
		Sfx.play(self, "crumble", at, lerpf(-14.0, -4.0, warn), 1.3)
		Sfx.play(self, "plank_creak", at, lerpf(-12.0, -4.0, warn), 1.5)
	queue_redraw()

func _physics_process(delta: float) -> void:
	_warn_tick(delta)
	if player_at_risk() or _badge.visible:
		_badge.visible = player_at_risk()
		_badge.queue_redraw()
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

## How far gone it looks, 0..1: the warning's cracks, then the break.
func thaw_amount() -> float:
	if cracking > 0.0:
		return WARN_THAW + (1.0 - WARN_THAW) * (1.0 - cracking / CRACK_TIME)
	return warn * WARN_THAW

## Over your head while you stand on frozen water that's about to go: an ice shard, cracked,
## in a ring that runs down to the break.
func _draw_badge() -> void:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p == null:
		return
	var at := p.global_position - global_position + Vector2(0, -78)
	var left := clampf((time_left()) / (WARN_TIME + CRACK_TIME), 0.0, 1.0)
	var t := Time.get_ticks_msec() * 0.001
	var pulse := 0.5 + 0.5 * sin(t * (10.0 if cracking > 0.0 else 5.0))
	_badge.draw_circle(at, 15.0, Color(0.05, 0.08, 0.12, 0.75))
	_badge.draw_arc(at, 15.0, -PI * 0.5, -PI * 0.5 + TAU * left, 32, Color(1.0, 0.55, 0.3, 0.7 + 0.3 * pulse), 3.0)
	var shard := PackedVector2Array([at + Vector2(0, -10), at + Vector2(8, -2), at + Vector2(5, 9), at + Vector2(-5, 9), at + Vector2(-8, -2)])
	_badge.draw_colored_polygon(shard, Color(0.75, 0.9, 1.0, 0.95))
	_badge.draw_polyline(PackedVector2Array([at + Vector2(-1, -10), at + Vector2(2, -3), at + Vector2(-2, 2), at + Vector2(1, 9)]), Color(0.1, 0.15, 0.25), 1.8)

## The ice, drawn with the art (FrostArt.draw_patch): frozen water or frozen floor, cracking
## as it thaws.
func _draw() -> void:
	var thaw := thaw_amount()
	var t := Time.get_ticks_msec() * 0.001
	var pulse := 0.5 + 0.5 * sin(t * lerpf(4.0, 16.0, maxf(warn, 1.0 if cracking > 0.0 else 0.0)))
	for i in patches.size():
		var p: Dictionary = patches[i]
		var c: Vector2 = p.pos
		var r: float = p.r
		FrostArt.draw_patch(self, c, r, "water" if p.get("water", false) else "floor", thaw, _seed + i * 7919)
		# Going soon: frozen water's edge pulses (that's the part that drops you).
		if (warn > 0.0 or cracking > 0.0) and p.get("water", false):
			var pts := FrostArt.outline(c, r, _seed + i * 7919)
			pts.append(pts[0])
			var a := (0.3 + 0.6 * pulse) * maxf(warn, 1.0 if cracking > 0.0 else 0.0)
			draw_polyline(pts, Color(1.0, 0.55, 0.3, a), 3.0)
		# Melted holes: dark water (or bare floor) showing through, with a wet edge.
		for k in p.holes.size():
			var h: Array = p.holes[k]
			FrostArt.draw_hole(self, h[0], h[1], p.get("water", false), _seed + i * 7919 + k * 131)

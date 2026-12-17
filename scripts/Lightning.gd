extends RefCounted
## Rift lightning. Only ever the player's doing: a shattered Rift shard, or a kicked Rift coil.
##
## A strike shocks everyone close to it. If it lands on iron (the Foundry's plates, the
## catwalk) or water, the whole connected patch is charged and everyone standing on it is
## shocked too. Then it ARCS: from each shocked body to anyone conductive within ARC_JUMP
## (armoured Shieldbearers and Gaolers, anyone standing on iron or in water, and you, if
## you're wearing mail), and to anyone at all within BARE_JUMP.
## Shocked guards are hurt and stunned stiff; armoured ones take double. It's fully dangerous:
## stand on the same plates and it gets you too, unless you're mid-roll.
## A strike on grease or straw starts a fire.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const L = preload("res://scripts/Layers.gd")
const LightningFx = preload("res://scripts/fx/LightningFx.gd")

const STRIKE_RADIUS := 50.0
const ARC_JUMP := 150.0
const BARE_JUMP := 55.0
const MAX_TARGETS := 12
const STUN := 1.6
const REGION_CELLS := 900
const NOISE := 320.0

## Is this body a good conductor right now?
static func conductive(t: Node) -> bool:
	if t.is_in_group("player"):
		if t.gear().get("torso", 0) >= 2:
			return true
	elif t.get("conductive"):
		return true
	var f := Fx.floor_at(t, t.global_position)
	if f != null:
		var m: String = f.material_at(t.global_position)
		# Frostglass ice doesn't carry it: frozen water stops conducting.
		return m == "iron" or (m == "water" and not Fx.frozen_at(t, t.global_position))
	return false

## Strike at `pos`. Returns everything it shocked.
static func strike(node: Node, pos: Vector2) -> Array:
	var tree := node.get_tree()
	var floor_node := Fx.floor_at(node, pos)
	var space: PhysicsDirectSpaceState2D = tree.current_scene.get_world_2d().direct_space_state
	var region := {}
	if floor_node != null:
		var m: String = floor_node.material_at(pos)
		if m == "iron" or (m == "water" and not Fx.frozen_at(node, pos)):
			region = floor_node.region(pos, REGION_CELLS)
			# Frozen water in the patch doesn't carry it on.
			for c in region.keys():
				if Fx.frozen_at(node, floor_node.cell_center(c)):
					region.erase(c)
	var targets: Array = []
	for e in tree.get_nodes_in_group("enemy"):
		if not e.is_dying() and e.has_method("shock"):
			targets.append(e)
	for p in tree.get_nodes_in_group("player"):
		if not p.is_dead:
			targets.append(p)
	var hit: Array = []
	var segments: Array = []
	var chest := Vector2(0, -14)
	for t in targets:
		var d: float = t.global_position.distance_to(pos)
		if d <= STRIKE_RADIUS:
			hit.append(t)
			segments.append([pos, t.global_position + chest])
		elif not region.is_empty() and region.has(floor_node.cell_at(t.global_position)):
			hit.append(t)
			segments.append([pos, t.global_position + chest])   # Racing across the floor to him.
	# Arcs jump from body to body.
	var i := 0
	while i < hit.size() and hit.size() < MAX_TARGETS:
		var src: Node2D = hit[i]
		i += 1
		for t in targets:
			if hit.has(t) or hit.size() >= MAX_TARGETS:
				continue
			var reach := ARC_JUMP if conductive(t) else BARE_JUMP
			if src.global_position.distance_to(t.global_position) > reach:
				continue
			var q := PhysicsRayQueryParameters2D.create(src.global_position, t.global_position, L.WORLD)
			if not space.intersect_ray(q).is_empty():
				continue
			hit.append(t)
			segments.append([src.global_position + chest, t.global_position + chest])
	for t in hit:
		if t.is_in_group("player"):
			t.shock(1)
		else:
			t.shock(STUN, 2 if t.conductive else 1)
	# Sparks: grease and straw catch.
	var field := tree.get_first_node_in_group("fire_field")
	if field != null:
		field.touch(pos)
	for g in tree.get_nodes_in_group("grease"):
		if g.contains(pos) and g.has_method("ignite"):
			g.ignite()
	# The show.
	var fx := LightningFx.new()
	fx.center = pos
	fx.segments = segments
	var cells: Array = []
	for c in region:
		var w: Vector2 = floor_node.cell_center(c)
		if not Fx.in_hazard(node, w):
			cells.append(w)
	cells.shuffle()
	fx.cells = cells.slice(0, 160)
	Fx._layer(node).add_child(fx)
	var flash := PointLight2D.new()
	flash.texture = Fx.radial_texture()
	flash.color = Color(0.56, 0.88, 0.78)
	flash.texture_scale = 3.0
	flash.energy = 2.2
	flash.position = pos
	tree.current_scene.add_child(flash)
	var tw := flash.create_tween()
	tw.tween_property(flash, "energy", 0.0, 0.4)
	tw.tween_callback(flash.queue_free)
	Fx.ring(node, pos, 60.0, Color(0.56, 0.88, 0.78, 0.9))
	Sfx.play(node, "lightning", pos)
	Fx.noise(node, pos, NOISE)
	Fx.shake(node, 7.0)
	Fx.hitstop(node, 0.08, 0.05)
	return hit

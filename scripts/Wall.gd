@tool
extends StaticBody2D
## A solid block of masonry. Set `size` in the inspector; the collision box follows it.

const L = preload("res://scripts/Layers.gd")

@export var size: Vector2 = Vector2(64, 64):
	set(value):
		size = value
		queue_redraw()
## A low barricade: you can't walk through it, but guards see over it
## unless you're crouching behind it.
@export var low: bool = false:
	set(value):
		low = value
		queue_redraw()

## How it's drawn: masonry, iron "bars" (a cell front: you see through, can't pass),
## "pipe" (the Foundry's steam pipes), "stands" (the arena's crowded terraces), "table".
@export_enum("masonry", "bars", "pipe", "stands", "table") var style: String = "masonry":
	set(value):
		style = value
		queue_redraw()
## Bars only: a door that can be thrown open ("cell_door": the Gaolwarden's cells,
## "kennel_door": the Pit Master's kennels). Empty for fixed bars.
@export var door_group: String = ""

var door_open := false
var _shape: CollisionShape2D
var _t := 0.0

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if style == "bars":
		low = true   # See through, can't pass.
	if door_group != "":
		add_to_group(door_group)
	if style == "stands":
		set_process(true)
	else:
		set_process(false)
	collision_layer = L.LOW_WALL if low else L.WORLD
	collision_mask = 0
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	cs.shape = rect
	add_child(cs)
	_shape = cs
	if not low:
		var occ := LightOccluder2D.new()
		var poly := OccluderPolygon2D.new()
		var h := size * 0.5
		poly.polygon = PackedVector2Array([Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)])
		occ.occluder = poly
		add_child(occ)

## A cell or kennel door swings open: the way is clear.
func open_door() -> void:
	if door_open:
		return
	door_open = true
	if _shape != null:
		_shape.set_deferred("disabled", true)
	queue_redraw()
	for n in get_tree().get_nodes_in_group("nav"):
		n.rebuild.call_deferred()

func _process(delta: float) -> void:
	_t += delta
	if Engine.get_physics_frames() % 4 == 0:
		queue_redraw()

## Seen from above at a slight angle: irregular capstones on top, and a strip of brick
## courses on the front face so walls have height.
func _draw() -> void:
	var r := Rect2(-size * 0.5, size)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 31.0 + position.y * 17.0 + size.x)
	match style:
		"bars":
			_draw_bars(r)
			return
		"pipe":
			_draw_pipe(r, rng)
			return
		"stands":
			_draw_stands(r, rng)
			return
		"table":
			_draw_table(r, rng)
			return
	if low:
		_draw_rubble(r, rng)
		return
	var face_h := minf(12.0, size.y * 0.35) if size.x >= size.y * 0.6 else 0.0
	var top := Rect2(r.position, Vector2(r.size.x, r.size.y - face_h))
	draw_rect(r, Color(0.13, 0.12, 0.15))
	# Capstones: courses along the wall's long axis, blocks of random length.
	var horizontal := top.size.x >= top.size.y
	var across := top.size.y if horizontal else top.size.x
	var along := top.size.x if horizontal else top.size.y
	var courses := maxi(1, int(round(across / 14.0)))
	var course_w := across / courses
	for ci in courses:
		var t := 0.0
		t -= rng.randf_range(0.0, 10.0)
		while t < along:
			var bl := rng.randf_range(14.0, 34.0)
			var a0 := maxf(t, 0.0)
			var a1 := minf(t + bl, along)
			if a1 - a0 > 1.0:
				var block: Rect2
				if horizontal:
					block = Rect2(top.position + Vector2(a0, ci * course_w), Vector2(a1 - a0, course_w))
				else:
					block = Rect2(top.position + Vector2(ci * course_w, a0), Vector2(course_w, a1 - a0))
				block = block.grow(-1.0)
				var shade := rng.randf_range(0.0, 1.0)
				draw_rect(block, Color(0.22, 0.21, 0.25).lerp(Color(0.33, 0.31, 0.35), shade))
				draw_rect(Rect2(block.position, Vector2(block.size.x, 1.0)), Color(0.42, 0.4, 0.44, 0.7))
				draw_rect(Rect2(block.position, Vector2(1.0, block.size.y)), Color(0.38, 0.36, 0.4, 0.5))
				if rng.randf() < 0.18:   # a chipped corner
					draw_rect(Rect2(block.end - Vector2(3, 3), Vector2(3, 3)), Color(0.13, 0.12, 0.15))
			t += bl
	if face_h > 0.0:
		# The front face: smaller brick courses in shadow, darker towards the floor.
		var f := Rect2(Vector2(r.position.x, r.end.y - face_h), Vector2(r.size.x, face_h))
		draw_rect(f, Color(0.17, 0.16, 0.19))
		var rows := maxi(1, int(face_h / 5.0))
		for row in rows:
			var y := f.position.y + row * (face_h / rows)
			var x := f.position.x - (row % 2) * 6.0
			while x < f.end.x:
				var bw := rng.randf_range(9.0, 15.0)
				var b := Rect2(Vector2(maxf(x, f.position.x), y), Vector2(minf(x + bw, f.end.x) - maxf(x, f.position.x), face_h / rows)).grow(-0.5)
				var k := 0.75 - float(row) / rows * 0.4
				draw_rect(b, Color(0.27, 0.25, 0.29) * k)
				x += bw
		draw_rect(Rect2(f.position, Vector2(f.size.x, 1.0)), Color(0.45, 0.43, 0.47))
	draw_rect(r, Color(0.07, 0.06, 0.09), false, 1.5)

## A waist-high dry-stone wall: rough blocks laid in courses with no mortar, a short face towards
## the camera and a few stones fallen at its foot. Same stone as the walls, just lower.
func _draw_rubble(r: Rect2, rng: RandomNumberGenerator) -> void:
	var horizontal := r.size.x >= r.size.y
	var face_h := minf(6.0, r.size.y * 0.3) if r.size.x >= r.size.y * 0.6 else 0.0
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0.02, 0.02, 0.03, 0.35))   # cast shadow
	draw_rect(r, Color(0.09, 0.08, 0.1))
	var top := Rect2(r.position, Vector2(r.size.x, r.size.y - face_h))
	var across := top.size.y if horizontal else top.size.x
	var along := top.size.x if horizontal else top.size.y
	var courses := maxi(1, int(round(across / 10.0)))
	var cw := across / courses
	for ci in courses:
		var t := -rng.randf_range(0.0, 8.0)
		while t < along:
			var bl := rng.randf_range(7.0, 16.0)
			var a0 := maxf(t, 0.0)
			var a1 := minf(t + bl, along)
			if a1 - a0 > 2.0:
				var blk: Rect2
				if horizontal:
					blk = Rect2(top.position + Vector2(a0, ci * cw), Vector2(a1 - a0, cw))
				else:
					blk = Rect2(top.position + Vector2(ci * cw, a0), Vector2(cw, a1 - a0))
				blk = blk.grow(-0.8)
				# Rough-cut: knock the corners about so no two stones are square.
				var poly := PackedVector2Array([blk.position + _jit(rng), Vector2(blk.end.x, blk.position.y) + _jit(rng), blk.end + _jit(rng), Vector2(blk.position.x, blk.end.y) + _jit(rng)])
				var shade := rng.randf_range(0.0, 1.0)
				draw_colored_polygon(poly, Color(0.19, 0.18, 0.21).lerp(Color(0.28, 0.26, 0.3), shade))
				draw_line(poly[0], poly[1], Color(0.36, 0.34, 0.38, 0.55), 1.0)
				draw_line(poly[3], poly[0], Color(0.32, 0.3, 0.34, 0.35), 1.0)
				draw_line(poly[2], poly[3], Color(0.1, 0.09, 0.11, 0.8), 1.0)
				if rng.randf() < 0.2:   # moss in the joints
					draw_rect(Rect2(poly[3] + Vector2(1, -2), Vector2(3, 1)), Color(0.18, 0.21, 0.14, 0.6))
			t += bl
	if face_h > 0.0:
		var f := Rect2(Vector2(r.position.x, r.end.y - face_h), Vector2(r.size.x, face_h))
		draw_rect(f, Color(0.12, 0.11, 0.13))
		var rows := maxi(1, int(face_h / 3.0))
		for row in rows:
			var y := f.position.y + row * (face_h / rows)
			var x := f.position.x - rng.randf_range(0.0, 6.0)
			while x < f.end.x:
				var bw := rng.randf_range(6.0, 12.0)
				var x0 := maxf(x, f.position.x)
				var x1 := minf(x + bw, f.end.x)
				if x1 - x0 > 1.0:
					draw_rect(Rect2(Vector2(x0, y), Vector2(x1 - x0, face_h / rows)).grow(-0.5), Color(0.2, 0.19, 0.22) * (0.8 - float(row) / rows * 0.35))
				x += bw
		draw_rect(Rect2(f.position, Vector2(f.size.x, 1.0)), Color(0.32, 0.3, 0.34, 0.7))
	# A few stones tumbled off the top onto the floor.
	for i in maxi(1, int(maxf(r.size.x, r.size.y) / 30.0)):
		var p := Vector2(rng.randf_range(r.position.x, r.end.x), r.end.y + rng.randf_range(2.0, 6.0)) if horizontal else Vector2(r.end.x + rng.randf_range(2.0, 6.0), rng.randf_range(r.position.y, r.end.y))
		var sz := rng.randf_range(1.5, 3.0)
		draw_rect(Rect2(p + Vector2(0.5, 1.0), Vector2(sz * 2.0, sz * 1.4)), Color(0.04, 0.035, 0.05, 0.5))
		draw_rect(Rect2(p, Vector2(sz * 2.0, sz * 1.4)), Color(0.24, 0.22, 0.26))
		draw_rect(Rect2(p, Vector2(sz * 2.0, 1.0)), Color(0.34, 0.32, 0.36))

static func _jit(rng: RandomNumberGenerator) -> Vector2:
	return Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))

## Iron bars set in a stone sill. An open door shows only the sill and the hinge post.
func _draw_bars(r: Rect2) -> void:
	var wide := r.size.x >= r.size.y
	draw_rect(r, Color(0.2, 0.19, 0.21))
	var iron := Color(0.2, 0.19, 0.2)
	var hi := Color(0.52, 0.48, 0.45)
	if door_open:
		# The door swung back against the wall: a short stub of bars at one end.
		var stub := Rect2(r.position, Vector2(10.0, r.size.y) if wide else Vector2(r.size.x, 10.0))
		draw_rect(stub, iron)
		return
	var length := r.size.x if wide else r.size.y
	var n := int(length / 9.0)
	for i in n + 1:
		var t := r.position + (Vector2(i * length / n, r.size.y * 0.5) if wide else Vector2(r.size.x * 0.5, i * length / n))
		draw_circle(t, 2.2, iron)
		draw_circle(t - Vector2(0.6, 0.6), 0.9, hi)
	if wide:
		draw_line(Vector2(r.position.x, r.get_center().y), Vector2(r.end.x, r.get_center().y), iron, 1.5)
	else:
		draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y), iron, 1.5)
	if door_group != "":
		# The lock plate.
		var c := r.get_center()
		draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), Color(0.35, 0.27, 0.16))
		draw_rect(Rect2(c - Vector2(1, 2), Vector2(2, 4)), Color(0.08, 0.06, 0.05))

## Big riveted steam pipes on brackets, with flanges every so often.
func _draw_pipe(r: Rect2, rng: RandomNumberGenerator) -> void:
	var wide := r.size.x >= r.size.y
	var length := r.size.x if wide else r.size.y
	var thick := r.size.y if wide else r.size.x
	draw_rect(r, Color(0.09, 0.08, 0.08))
	var bands := 6
	for b in bands:
		var t := float(b) / bands
		# Rounded shading across the pipe: dark edges, a bright stripe a third of the way in.
		var lit := 1.0 - absf(t - 0.33) * 1.6
		var c := Color(0.22, 0.17, 0.14).lerp(Color(0.58, 0.44, 0.33), clampf(lit, 0.0, 1.0))
		var band := Rect2(r.position + (Vector2(0, t * thick) if wide else Vector2(t * thick, 0)), Vector2(length, thick / bands) if wide else Vector2(thick / bands, length))
		draw_rect(band, c)
	var x := rng.randf_range(20.0, 50.0)
	while x < length - 6.0:
		var fl := Rect2(r.position + (Vector2(x, -2) if wide else Vector2(-2, x)), Vector2(6, thick + 4) if wide else Vector2(thick + 4, 6))
		draw_rect(fl, Color(0.3, 0.24, 0.2))
		draw_rect(fl, Color(0.1, 0.08, 0.07), false, 1.0)
		x += rng.randf_range(70.0, 120.0)
	draw_rect(r, Color(0.06, 0.05, 0.05), false, 1.5)

## The arena's terraces: stepped stone benches packed with a bobbing crowd.
func _draw_stands(r: Rect2, rng: RandomNumberGenerator) -> void:
	draw_rect(r, Color(0.12, 0.11, 0.13))
	var wide := r.size.x >= r.size.y
	var across := r.size.y if wide else r.size.x
	var along := r.size.x if wide else r.size.y
	var tiers := maxi(2, int(across / 26.0))
	for i in tiers:
		var t0 := float(i) / tiers
		var step := Rect2(r.position + (Vector2(0, t0 * across) if wide else Vector2(t0 * across, 0)), Vector2(along, across / tiers) if wide else Vector2(across / tiers, along))
		draw_rect(step.grow(-1.0), Color(0.24, 0.22, 0.24).lerp(Color(0.34, 0.31, 0.33), float(i) / tiers))
		# The crowd on this tier: heads and shoulders, colours of rags and hoods.
		var p := 6.0
		while p < along - 6.0:
			var bob := sin(_t * (3.0 + rng.randf() * 3.0) + p * 0.3 + i) * 1.5 if rng.randf() < 0.6 else 0.0
			var centre := step.get_center()
			var at := Vector2(step.position.x + p, centre.y + bob) if wide else Vector2(centre.x + bob, step.position.y + p)
			if rng.randf() < 0.8:
				var cloth: Color = [Color(0.35, 0.22, 0.18), Color(0.28, 0.28, 0.22), Color(0.4, 0.33, 0.24), Color(0.22, 0.2, 0.26), Color(0.45, 0.2, 0.16)][rng.randi() % 5]
				draw_circle(at + Vector2(0, 2), 5.0, cloth)
				draw_circle(at - Vector2(0, 2), 3.2, Color(0.62, 0.48, 0.38).lerp(Color(0.38, 0.28, 0.22), rng.randf()))
				if rng.randf() < 0.07:   # an arm raised
					draw_line(at, at + Vector2(rng.randf_range(-3, 3), -9 + bob), Color(0.62, 0.48, 0.38), 2.0)
			p += rng.randf_range(9.0, 14.0)
	draw_rect(r, Color(0.06, 0.05, 0.07), false, 2.0)

## A heavy trestle table: planks, and faint rings where tankards have stood (the cups and
## plates themselves are table_set decor, placed on top).
func _draw_table(r: Rect2, rng: RandomNumberGenerator) -> void:
	draw_rect(r.grow(1.0), Color(0.08, 0.06, 0.05))
	var wide := r.size.x >= r.size.y
	var n := maxi(2, int((r.size.y if wide else r.size.x) / 9.0))
	for i in n:
		var t := float(i) / n
		var pl := Rect2(r.position + (Vector2(0, t * r.size.y) if wide else Vector2(t * r.size.x, 0)), Vector2(r.size.x, r.size.y / n) if wide else Vector2(r.size.x / n, r.size.y)).grow(-0.5)
		draw_rect(pl, Color(0.36, 0.25, 0.15).lerp(Color(0.46, 0.33, 0.2), rng.randf()))
	for i in 3:
		var p := r.position + Vector2(rng.randf_range(6, r.size.x - 6), rng.randf_range(5, r.size.y - 5))
		draw_arc(p, 2.6, 0.0, TAU, 14, Color(0.2, 0.13, 0.08, 0.45), 1.0)

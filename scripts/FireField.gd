extends Node2D
## Fire. The room never starts one on its own: every fire is the player's doing (a kicked
## brazier's coals, a fire arrow, a fire pot, a lightning strike on grease or straw).
##
## The floor is split into CELL-sized squares. A burning cell burns until its fuel runs out
## and keeps trying to light its neighbours, but only neighbours that can burn: straw bedding
## (which then stays scorched) and grease slicks (which go up all at once). Pitch and coals
## burn where they land, even on stone, and then go out. Water and holes never burn.
##
## Anything standing in a burning cell catches fire: guards (who panic, run, and spread it),
## crates, and you. Roll or step in water to put yourself out.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const SteamCloud = preload("res://scripts/SteamCloud.gd")

const CELL := 32.0
const SPREAD_INTERVAL := 0.4
const SPREAD_CHANCE := 0.55       # Per flammable side neighbour, per spread tick.
const SPREAD_CHANCE_DIAG := 0.3
const EXPOSE_INTERVAL := 0.1
const MAX_LIGHTS := 6   # Each 2D light redraws everything it touches: a few big ones, not many small.
## Seconds of burning per fuel.
const FUEL := {"straw": 7.0, "grease": 5.0, "pitch": 5.5, "coals": 4.5, "spark": 2.5, "trail": 1.2}

## Vector2i cell -> {fuel, age, spread}
var burning := {}
## Straw that has burnt away and won't burn again.
var scorched := {}
## Vector2i cell -> "straw", "bare", "water", "hole" or "solid"
var _kind := {}
var _expose_t := 0.0
var _lights: Array[PointLight2D] = []
var _t := 0.0

static func of(node: Node) -> Node:
	return node.get_tree().get_first_node_in_group("fire_field")

var _roars: Array = []

func _ready() -> void:
	add_to_group("fire_field")
	z_index = 0   # Drawn just after the floor, under the people standing in it.
	for i in MAX_LIGHTS:
		var l := PointLight2D.new()
		l.texture = Fx.radial_texture()
		l.color = Color(1.0, 0.55, 0.25)
		l.height = 20.0
		l.enabled = false
		add_child(l)
		_lights.append(l)
		_roars.append(Sfx.loop(l, "fire", -8.0, false))

func cell_of(pos: Vector2) -> Vector2i:
	return Vector2i(floori(pos.x / CELL), floori(pos.y / CELL))

func center_of(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL

## What a cell is made of, as far as fire cares.
func kind_at(c: Vector2i) -> String:
	if _kind.has(c):
		return _kind[c]
	var p := center_of(c)
	var k := "bare"
	var floor_node := Fx.floor_at(self, p)
	var space := get_world_2d().direct_space_state
	var q := PhysicsPointQueryParameters2D.new()
	q.position = p
	q.collision_mask = L.WORLD
	q.collide_with_bodies = true
	if not space.intersect_point(q, 1).is_empty():
		k = "solid"
	elif Fx.hazard_at(self, p) != "":
		k = "water" if Fx.hazard_at(self, p) == "water" else "hole"   # Nothing to burn.
	elif floor_node != null:
		var straw := 0
		for o in [Vector2.ZERO, Vector2(-8, -8), Vector2(8, -8), Vector2(-8, 8), Vector2(8, 8)]:
			var m: String = floor_node.material_at(p + o)
			if m == "water" and o == Vector2.ZERO:
				k = "water"
				break
			if m == "straw" or m == "wood":   # Old planks burn like bedding.
				straw += 1
		if k == "bare" and straw >= 2:
			k = "straw"
	if k == "bare":
		# Bedding, straw, rugs and sacks laid about the room burn like straw on the floor.
		for d in get_tree().get_nodes_in_group("decor_fuel"):
			if d.footprint().has_point(p):
				k = "straw"
				break
	_kind[c] = k
	return k

func _grease_at(p: Vector2) -> Node:
	for g in get_tree().get_nodes_in_group("grease"):
		if g.contains(p):
			return g
	return null

## Can fire spread into this cell by itself?
func flammable(c: Vector2i) -> bool:
	var k := kind_at(c)
	if k == "water" or k == "hole" or k == "solid":
		return false
	if k == "straw" and not scorched.has(c):
		return true
	var g := _grease_at(center_of(c))
	return g != null and not g.burning   # A slick that has already gone up is spent.

func is_burning(pos: Vector2) -> bool:
	return burning.has(cell_of(pos))

## Is there fire within `reach` of `pos`?
func burning_near(pos: Vector2, reach: float) -> bool:
	var c := cell_of(pos)
	var n := ceili(reach / CELL)
	for dx in range(-n, n + 1):
		for dy in range(-n, n + 1):
			var cc := c + Vector2i(dx, dy)
			if burning.has(cc) and center_of(cc).distance_to(pos) <= reach + CELL * 0.5:
				return true
	return false

## Light one cell. `forced`: pitch or coals that burn even on bare stone. Returns true if it burns.
func ignite_cell(c: Vector2i, fuel: float, forced: bool = true) -> bool:
	# Frostglass ice: a real fire melts it back to water (and doesn't catch); a spark does nothing.
	var ice := get_tree().get_first_node_in_group("ice_field")
	if ice != null and ice.covers(center_of(c)):
		if forced and fuel >= FUEL.spark:
			ice.melt_at(center_of(c), ice.FIRE_MELT)
			steam_at(center_of(c), 30.0)
		return false
	var k := kind_at(c)
	if k == "water" and forced and fuel >= FUEL.spark:
		steam_at(center_of(c), 34.0)   # Fire on water: a hiss and a puff of steam.
	if k == "water" or k == "hole" or k == "solid":
		return false
	if burning.has(c):
		burning[c].fuel = maxf(burning[c].fuel, fuel)
		return true
	var g := _grease_at(center_of(c))
	if not forced and not flammable(c):
		return false
	if k == "straw" and not scorched.has(c):
		fuel = maxf(fuel, FUEL.straw * randf_range(0.8, 1.2))
	if g != null and not g.burning:
		fuel = maxf(fuel, FUEL.grease)
	if fuel <= 0.0:
		return false
	burning[c] = {"fuel": fuel, "age": 0.0, "spread": SPREAD_INTERVAL * randf_range(0.3, 1.0)}
	_set_nav(c, true)
	if g != null and g.has_method("ignite"):
		g.ignite()
	queue_redraw()
	return true

func ignite_at(pos: Vector2, fuel: float) -> bool:
	# Landing in a puddle (finer than the fire grid): a hiss of steam, no fire.
	var f := Fx.floor_at(self, pos)
	if f != null and fuel >= FUEL.spark and f.material_at(pos) == "water":
		steam_at(pos, 34.0)
		return false
	return ignite_cell(cell_of(pos), fuel, true)

## Only catches if there's something to burn there (straw, grease). Used by burning guards,
## lightning, and anything else that's a spark rather than a fuel.
func touch(pos: Vector2) -> bool:
	return ignite_cell(cell_of(pos), FUEL.spark, false)

## A splash of burning stuff: every cell whose centre is inside the circle.
func ignite_area(pos: Vector2, radius: float, fuel: float) -> int:
	var n := 0
	var c0 := cell_of(pos)
	var r := ceili(radius / CELL) + 1
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dy)
			if center_of(c).distance_to(pos) <= radius and ignite_cell(c, fuel * randf_range(0.85, 1.15)):
				n += 1
	return n

## A spray of coals from a kicked brazier: a cone from `pos` along `dir`.
func ignite_cone(pos: Vector2, dir: Vector2, length: float, half_angle_deg: float, fuel: float) -> int:
	var n := 0
	var c0 := cell_of(pos)
	var r := ceili(length / CELL) + 1
	var half := deg_to_rad(half_angle_deg)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dy)
			var to := center_of(c) - pos
			if to.length() > length:
				continue
			if to.length() > CELL * 0.75 and absf(dir.angle_to(to)) > half:
				continue
			# Walls stop the spray.
			var space := get_world_2d().direct_space_state
			if not space.intersect_ray(PhysicsRayQueryParameters2D.create(pos, center_of(c), L.WORLD)).is_empty():
				continue
			if ignite_cell(c, fuel * randf_range(0.8, 1.2)):
				n += 1
	return n

## Put fire out around a point (water splash).
func douse(pos: Vector2, radius: float) -> void:
	for c in burning.keys():
		if center_of(c).distance_to(pos) <= radius:
			burning.erase(c)
			_set_nav(c, false)
	queue_redraw()

## The floor changed (a flood came in or drained): forget what we knew about it there,
## and put out anything burning that's now under water.
func forget_floor(world_rect: Rect2) -> void:
	var a := cell_of(world_rect.position) - Vector2i.ONE
	var b := cell_of(world_rect.end) + Vector2i.ONE
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var c := Vector2i(x, y)
			_kind.erase(c)
			if burning.has(c) and kind_at(c) == "water":
				burning.erase(c)
				_set_nav(c, false)
				steam_at(center_of(c), 30.0)
	queue_redraw()

func clear() -> void:
	for c in burning:
		_set_nav(c, false)
	burning.clear()
	queue_redraw()

# --- For the guards' feet and eyes ----------------------------------------------------

## Pathfinding: burning ground costs a lot to cross, so paths go round fire.
const NAV_FIRE_WEIGHT := 40.0
func _set_nav(c: Vector2i, on: bool) -> void:
	var nav := get_tree().get_first_node_in_group("nav")
	if nav == null or not nav.ready_to_use:
		return
	var base := Vector2i(c.x * 2, c.y * 2)
	for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var n: Vector2i = base + d
		if nav.astar.is_in_boundsv(n):
			nav.astar.set_point_weight_scale(n, NAV_FIRE_WEIGHT if on else 1.0)

## Does a walk from `a` to `b` cross burning ground?
func line_burning(a: Vector2, b: Vector2) -> bool:
	if burning.is_empty():
		return false
	var n := maxi(int(a.distance_to(b) / 12.0), 1)
	for i in range(1, n + 1):
		if burning.has(cell_of(a.lerp(b, float(i) / n))):
			return true
	return false

## A push away from nearby fire, for steering (zero if none within `reach`).
func repel(pos: Vector2, reach: float = 56.0) -> Vector2:
	var push := Vector2.ZERO
	if burning.is_empty():
		return push
	var c0 := cell_of(pos)
	var r := ceili(reach / CELL)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dy)
			if not burning.has(c):
				continue
			var d := pos - center_of(c)
			var l := maxf(d.length(), 4.0)
			if l < reach:
				push += d / l * (1.0 - l / reach)
	return push

## Steam: fire meeting water. Puffs that land close together join into one cloud.
var _steam_cd := {}
func steam_at(pos: Vector2, radius: float) -> void:
	var ice := get_tree().get_first_node_in_group("ice_field")
	if ice != null:
		ice.melt_at(pos, ice.STEAM_MELT)   # Steam melts a small hole in any ice.
	var key := cell_of(pos)
	var now := Time.get_ticks_msec()
	if _steam_cd.get(key, 0) > now:
		return
	_steam_cd[key] = now + 1200
	for s in get_tree().get_nodes_in_group("steam"):
		if s.global_position.distance_to(pos) < s.radius * 0.6:
			s.feed(radius)
			return
	var cloud := SteamCloud.new()
	cloud.radius = radius
	cloud.position = pos
	get_parent().add_child(cloud)

func _physics_process(delta: float) -> void:
	_t += delta
	if burning.is_empty():
		for l in _lights:
			l.enabled = false
		return
	var to_light: Array[Vector2i] = []
	for c in burning.keys():
		var b: Dictionary = burning[c]
		b.fuel -= delta
		b.age += delta
		b.spread -= delta
		if b.spread <= 0.0:
			b.spread = SPREAD_INTERVAL * randf_range(0.7, 1.3)
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var n: Vector2i = c + Vector2i(dx, dy)
					if burning.has(n):
						continue
					var chance := SPREAD_CHANCE if dx == 0 or dy == 0 else SPREAD_CHANCE_DIAG
					if randf() < chance and flammable(n):
						to_light.append(n)
		if b.fuel <= 0.0:
			burning.erase(c)
			_set_nav(c, false)
			if kind_at(c) == "straw":
				scorched[c] = true
				var at := center_of(c)
				for d in get_tree().get_nodes_in_group("decor_fuel"):
					if d.footprint().has_point(at):
						d.scorch()
	for n in to_light:
		ignite_cell(n, 0.0, false)
	_expose_t -= delta
	if _expose_t <= 0.0:
		_expose_t = EXPOSE_INTERVAL
		_expose()
	_update_lights()
	if Engine.get_physics_frames() % 2 == 0:
		queue_redraw()   # Flames flicker just as well at 30 redraws a second.

## Everyone standing in fire catches it.
func _expose() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying() and e.has_method("ignite") and burning.has(cell_of(e.global_position)):
			e.ignite()
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.is_dying() and c.has_method("ignite") and burning.has(cell_of(c.global_position)):
			c.ignite()
	for p in get_tree().get_nodes_in_group("player"):
		if p.has_method("ignite") and burning.has(cell_of(p.global_position)):
			p.ignite()

## One light per patch of fire (cells grouped into 4x4 blocks), so a big blaze lights the room
## without hundreds of lights.
func _update_lights() -> void:
	var blocks := {}
	for c in burning.keys():
		var bk := Vector2i(floori(c.x / 6.0), floori(c.y / 6.0))   # 6x6-cell patches
		if not blocks.has(bk):
			blocks[bk] = [Vector2.ZERO, 0]
		blocks[bk][0] += center_of(c)
		blocks[bk][1] += 1
	var keys := blocks.keys()
	keys.sort_custom(func(a, b): return blocks[a][1] > blocks[b][1])
	for i in _lights.size():
		var l := _lights[i]
		var roar: AudioStreamPlayer2D = _roars[i]
		if i >= keys.size():
			l.enabled = false
			if roar != null and roar.playing:
				roar.stop()
			continue
		var blk: Array = blocks[keys[i]]
		l.enabled = true
		l.position = blk[0] / float(blk[1])
		l.texture_scale = (110.0 + sqrt(float(blk[1])) * 40.0) / 128.0
		l.energy = 0.9 + sin(_t * 11.0 + i) * 0.1 + sin(_t * 6.7 + i * 2.0) * 0.08
		if roar != null:
			# A bigger blaze roars louder.
			roar.volume_db = -14.0 + minf(10.0 * log(float(blk[1])) / log(10.0), 10.0)
			if not roar.playing:
				roar.play(randf() * 3.0)

func _draw() -> void:
	# Drawn from three small textures made once (a soft glow, a flame tongue, a spark) instead
	# of hundreds of circles and polygons: a big blaze used to cost more than everything else.
	if _glow == null:
		_make_textures()
	# Scorched straw: soft black ash.
	for c in scorched:
		if burning.has(c):
			continue
		var p := center_of(c)
		var sd := float(c.x * 73 + c.y * 31)
		_soft(p, 19.0, Color(0.05, 0.04, 0.04, 0.5))
		_soft(p + Vector2(sin(sd) * 6.0, cos(sd) * 5.0), 11.0, Color(0.02, 0.02, 0.02, 0.6))
	# A glowing bed of embers under every burning cell; neighbours merge into one blaze.
	for c in burning:
		var size := _size(burning[c])
		var p := center_of(c)
		_soft(p, 26.0 * size, Color(0.6, 0.14, 0.03, 0.4))
		_soft(p, 15.0 * size, Color(1.0, 0.45, 0.1, 0.45))
	for c in burning:
		var b: Dictionary = burning[c]
		var size := _size(b)
		var p := center_of(c)
		var sd := float(c.x * 73 + c.y * 31)
		# Tongues of flame: each its own height and sway (the tip leans, the base stays put).
		for k in 3:
			var hk := 0.6 + 0.6 * fposmod(sin(sd * 1.3 + k * 4.7) * 43.7, 1.0)
			var ph := _t * (8.0 + k * 2.3 + hk * 2.0) + sd + k * 2.1
			var base := p + Vector2(sin(sd * 1.7 + k * 2.4) * 10.0, cos(sd * 2.3 + k * 1.9) * 8.0 + 4.0)
			var h := (15.0 + 5.0 * sin(ph)) * size * hk
			var w := (5.0 + 1.5 * hk) * size
			draw_set_transform(base, sin(ph * 0.7) * 0.22, Vector2.ONE)
			draw_texture_rect(_flame, Rect2(-w, -h, w * 2.0, h * 1.15), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# A rising spark now and then.
		var em := fmod(_t * 0.8 + sd * 0.13, 1.0)
		draw_texture_rect(_spark, Rect2(p + Vector2(sin(sd + _t * 3.0) * 8.0 - 1.5, -em * 30.0 - 1.5), Vector2(3, 3)), false, Color(1, 1, 1, 1.0 - em))

var _glow: Texture2D
var _flame: ImageTexture
var _spark: ImageTexture

## A soft round blob of colour.
func _soft(p: Vector2, r: float, col: Color) -> void:
	draw_texture_rect(_glow, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, col)

## The flame: a teardrop, deep orange at the edge, yellow inside, near-white at the root.
func _make_textures() -> void:
	_glow = Fx.radial_texture(64)
	var w := 16
	var h := 32
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := float(y) / (h - 1)          # 0 at the tip, 1 at the root
		var half := sin(pow(v, 0.8) * PI * 0.62) * 0.5   # narrow tip, round belly
		if v > 0.87:
			half *= sqrt(maxf(1.0 - (v - 0.87) / 0.13, 0.0))   # rounded underside
		for x in w:
			var u := absf((x + 0.5) / w - 0.5)
			if half <= 0.0 or u > half:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var inner := 1.0 - u / half                      # 1 on the centre line
			var heat := clampf(inner * 0.8 + v * 0.6 - 0.2, 0.0, 1.0)
			var col := Color(0.95, 0.32, 0.06).lerp(Color(1.0, 0.62, 0.15), smoothstep(0.25, 0.55, heat))
			col = col.lerp(Color(1.0, 0.93, 0.6), smoothstep(0.7, 0.95, heat))
			col.a = clampf(inner * 3.0, 0.0, 1.0) * (0.85 + 0.15 * v)
			img.set_pixel(x, y, col)
	_flame = ImageTexture.create_from_image(img)
	var dot := Image.create(3, 3, false, Image.FORMAT_RGBA8)
	dot.fill(Color(1.0, 0.7, 0.3, 1.0))
	_spark = ImageTexture.create_from_image(dot)

func _size(b: Dictionary) -> float:
	return clampf(b.age / 0.25, 0.2, 1.0) * lerpf(0.45, 1.0, clampf(b.fuel / 1.2, 0.0, 1.0))

@tool
extends Node2D
## A rotten timber catwalk over deep water (the Weeping Cistern).
##
## You can cross it (it creaks: wood is noisy underfoot). It gives way:
##   - under anything heavy that stands on it a moment (Gaolers, shield guards, bosses, and you
##     in heavy armour: the bronze cuirass and helm, Player.HEAVY_BOARDS),
##   - when a body is slammed onto it hard (kick a guard onto it),
##   - when it burns (wood burns like straw).
## Then it's deep water: everyone on it goes in. The Pit Master's crew lay new boards between waves.
##
## It shows it: weight or fire on it sets off a loud creak, a creak badge over the boards and a
## pulsing outline, and cracks spread and the boards sag the nearer it is to going (the first
## time in a run, a hint says why). If you're on it when it goes, the boards give first: a
## moment to get off. And if broken catwalks strand anyone mid-fight, the crew throw down a new
## board (CatwalkCrew.gd).

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Hazard = preload("res://scripts/Hazard.gd")

@export var size: Vector2 = Vector2(48, 300):
	set(value):
		size = value
		queue_redraw()

const STRAIN_LIMIT := 1.2   # Seconds of heavy weight before it goes.
const SLAM_SPEED := 380.0   # A body landing this fast breaks it at once.
const BURN_LIMIT := 1.5     # Seconds alight before it falls in.
## The boards give under you: this long to get off before they go (only when you're on them).
const GIVE_TIME := 0.9
const LAY_TIME := 0.5       # A new board dropping into place (CatwalkCrew.gd).
const CatwalkCrew = preload("res://scripts/CatwalkCrew.gd")

var broken := false
## The boards are going under you: you have this long to get off (then it's water).
var giving := 0.0
var _strain := 0.0
var _burn := 0.0
var _creak_cd := 0.0
var _water: Node2D
## The worst-loaded spot (local), where the cracks start.
var _load_at := Vector2.ZERO
## A warning is up for this strain (reset once the boards settle).
var _warned := false
var _lay := 0.0
var _hint_t := 0.0
## The warning badge and the hint, drawn above everyone (the boards are under them).
var _badge: Node2D
var _badge_on := false
## The hint shows once a run (the first catwalk that takes strain).
static var hint_shown := false

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("plank")
	add_to_group("repairable")
	z_index = 0
	_badge = Node2D.new()
	_badge.z_index = 60
	_badge.draw.connect(_draw_badge)
	add_child(_badge)
	_ensure_crew.call_deferred()

## One crew per room watches the catwalks: nobody gets stranded (CatwalkCrew.gd).
func _ensure_crew() -> void:
	if not is_inside_tree() or get_tree().get_first_node_in_group("catwalk_crew") != null:
		return
	var host: Node = get_tree().get_first_node_in_group("game")
	if host == null:
		host = get_parent()
	host.add_child(CatwalkCrew.new())

func area() -> Rect2:
	return Rect2(global_position - size * 0.5, size)

func on_plank(p: Vector2) -> bool:
	return area().has_point(p)

## How close it is to going, 0..1 (weight or fire, whichever is worse; 1 while it gives).
func danger() -> float:
	if broken:
		return 0.0
	if giving > 0.0:
		return 1.0
	return maxf(clampf(_strain / STRAIN_LIMIT, 0.0, 1.0), clampf(_burn / BURN_LIMIT, 0.0, 1.0))

## A warning is showing over the boards (the creak badge).
func warning() -> bool:
	return not broken and (giving > 0.0 or (_warned and danger() > 0.0))

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_hint_t = maxf(_hint_t - delta, 0.0)
	if _lay > 0.0:
		_lay = maxf(_lay - delta, 0.0)
		queue_redraw()
	var showing := _hint_t > 0.0 or warning() or _lay > 0.0
	if showing or _badge_on:
		_badge.queue_redraw()   # (One more frame once it's done, to clear it.)
	_badge_on = showing
	if broken:
		return
	if giving > 0.0:
		giving -= delta
		queue_redraw()
		if int(giving * 6.0) != int((giving + delta) * 6.0):
			Sfx.play(self, "plank_creak", to_global(_load_at), 2.0, 0.8)
		if giving <= 0.0:
			giving = 0.0
			_collapse()
		return
	_creak_cd = maxf(_creak_cd - delta, 0.0)
	var r := area()
	var loaded := false
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying() or not r.has_point(e.global_position):
			continue
		if e.get("heavy"):
			loaded = true
		var kv: Vector2 = e.get("knock_velocity") if e.get("knock_velocity") != null else Vector2.ZERO
		if kv.length() >= SLAM_SPEED:
			_load_at = to_local(e.global_position)
			break_up("SPLINTERED!")
			return
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.is_dying() and r.has_point(c.global_position) and c.knock_velocity.length() >= SLAM_SPEED:
			_load_at = to_local(c.global_position)
			break_up("SPLINTERED!")
			return
	if _heavy_player() != null:
		loaded = true   # You, in heavy armour (Player.is_heavy).
	if loaded:
		_load_at = to_local(_loaded_spot())
		if not _warned:
			_warn(Color(1.0, 0.55, 0.2))
		_strain += delta
		if _creak_cd <= 0.0:
			# Faster and louder creaks the nearer it is to going.
			var k := clampf(_strain / STRAIN_LIMIT, 0.0, 1.0)
			_creak_cd = lerpf(0.4, 0.15, k)
			Sfx.play(self, "plank_creak", _loaded_spot(), lerpf(-2.0, 4.0, k), lerpf(1.0, 0.8, k))
		if _strain >= STRAIN_LIMIT:
			break_up("CRACK!")
			return
	else:
		_strain = maxf(_strain - delta * 0.5, 0.0)
	var field := get_tree().get_first_node_in_group("fire_field")
	var spot := _burning(field) if field != null else Vector2.INF
	if spot != Vector2.INF:
		if _burn <= 0.0:
			_load_at = to_local(spot)
		if not _warned:
			_warn(Color(1.0, 0.4, 0.15))
		_burn += delta
		if _burn >= BURN_LIMIT:
			break_up("BURNT THROUGH!")
			return
	else:
		_burn = maxf(_burn - delta, 0.0)
	if _strain <= 0.0 and _burn <= 0.0:
		_warned = false
	if _strain > 0.0 or _burn > 0.0:
		queue_redraw()

## Weight (or fire) on the boards: a loud creak, a flash round them, the badge, and the first
## time in a run, the hint.
func _warn(c: Color) -> void:
	_warned = true
	var at := to_global(_load_at)
	Sfx.play(self, "plank_creak", at, 4.0, 0.85)
	Fx.ring(self, at, 40.0, Color(c.r, c.g, c.b, 0.9))
	if not hint_shown:
		hint_shown = true
		_hint_t = 4.0
	queue_redraw()
	_badge.queue_redraw()

## You, if you're on the boards in heavy armour.
func _heavy_player() -> Node2D:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p != null and not p.is_dead and p.has_method("is_heavy") and p.is_heavy() and area().has_point(p.global_position):
		return p
	return null

func _loaded_spot() -> Vector2:
	var hp := _heavy_player()
	if hp != null:
		return hp.global_position
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.get("heavy") and area().has_point(e.global_position):
			return e.global_position
	return global_position

## Where the boards are alight (INF if nowhere).
func _burning(field: Node) -> Vector2:
	var r := area()
	var step := 16.0
	var y := r.position.y + 8.0
	while y < r.end.y:
		var x := r.position.x + 8.0
		while x < r.end.x:
			if field.is_burning(Vector2(x, y)):
				return Vector2(x, y)
			x += step
		y += step
	return Vector2.INF

func _player_on() -> Node:
	var p := get_tree().get_first_node_in_group("player")
	if p != null and not p.is_dead and area().grow(8.0).has_point(p.global_position):
		return p
	return null

## The boards give way: this stretch becomes deep water, and whoever's on it goes in.
## If you're on them, they give first: a moment (GIVE_TIME) to get off.
func break_up(text: String = "CRACK!") -> void:
	if broken or giving > 0.0:
		return
	var r := area()
	Fx.popup(self, r.get_center() + Vector2(0, -30), text, Color(0.95, 0.75, 0.5))
	Sfx.play(self, "plank_break", r.get_center())
	Fx.shake(self, 4.0)
	if _player_on() != null:
		giving = GIVE_TIME
		_warned = true
		Sfx.play(self, "plank_creak", to_global(_load_at), 6.0, 0.7)
		Fx.ring(self, to_global(_load_at), 60.0, Color(1.0, 0.3, 0.2, 0.9))
		_drop_enemies.call_deferred()   # Whoever was on the split goes through it now.
		queue_redraw()
		_badge.queue_redraw()
		return
	_collapse()

func _collapse() -> void:
	broken = true
	giving = 0.0
	var r := area()
	Sfx.play(self, "splash", r.get_center())
	for i in 6:
		Fx.ring(self, r.position + Vector2(randf() * r.size.x, randf() * r.size.y), 18.0, Color(0.6, 0.8, 1.0, 0.8))
	_water = Hazard.new()
	_water.kind = Hazard.Kind.DEEP_WATER
	_water.style = Hazard.Style.CONSTRUCTED
	_water.kerb = false
	_water.size = size
	add_child(_water)
	move_child(_badge, -1)
	queue_redraw()
	_badge.queue_redraw()
	_drop_everyone.call_deferred()
	_rebuild_nav.call_deferred()

func _drop_enemies() -> void:
	var r := area()
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying() and r.grow(e.radius - 2.0).has_point(e.global_position):
			e._die("water")
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.is_dying() and r.grow(8.0).has_point(c.global_position):
			c._sink("water")

func _drop_everyone() -> void:
	# Anyone with a foot on the boards goes in, not just those standing square on them.
	_drop_enemies()
	var p := _player_on()
	if p != null:
		p._fall("water")

func _rebuild_nav() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	for n in get_tree().get_nodes_in_group("nav"):
		n.rebuild()

## Between waves: new boards.
func rearm() -> void:
	if not broken:
		return
	broken = false
	giving = 0.0
	_strain = 0.0
	_burn = 0.0
	_warned = false
	if _water != null:
		_water.queue_free()
		_water = null
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.forget_floor(area())
	queue_redraw()
	_rebuild_nav.call_deferred()

## Mid-wave (CatwalkCrew.gd): the crew throw a new board down, so nobody's stranded.
func relay() -> void:
	if not broken:
		return
	rearm()
	_lay = LAY_TIME
	var r := area()
	Sfx.play(self, "chain_throw", r.get_center(), 0.0, 0.9)
	Sfx.play(self, "cage_land", r.get_center(), -2.0, 1.3)
	Fx.shake(self, 2.0)
	for i in 5:
		var t := (i + 0.5) / 5.0
		var at := r.position + (Vector2(r.size.x * t, r.size.y * 0.5) if size.x >= size.y else Vector2(r.size.x * 0.5, r.size.y * t))
		Fx.ring(self, at, 22.0, Color(0.85, 0.75, 0.55, 0.8))
	_badge.queue_redraw()

## Over the boards: the creak badge (a cracked board, bobbing, pulsing faster as it nears
## breaking), the one-time hint, and a falling-board arrow as the crew drop a new one.
func _draw_badge() -> void:
	if broken:
		return
	var t := Time.get_ticks_msec() * 0.001
	if warning():
		var d := danger()
		var at := _load_at + Vector2(0, -74 + sin(t * 8.0) * 3.0)
		var pulse := 0.5 + 0.5 * sin(t * lerpf(6.0, 22.0, d))
		var hot := Color(1.0, 0.75, 0.3).lerp(Color(1.0, 0.25, 0.15), d)
		_badge.draw_circle(at, 15.0 + pulse * 2.0, Color(0.08, 0.05, 0.03, 0.75))
		_badge.draw_arc(at, 15.0 + pulse * 2.0, 0.0, TAU, 24, Color(hot.r, hot.g, hot.b, 0.6 + 0.4 * pulse), 2.5)
		_draw_board_icon(at, hot, d)
	if _hint_t > 0.0:
		var a := clampf(_hint_t, 0.0, 1.0)
		var font := ThemeDB.fallback_font
		var text := "Heavy men and slammed bodies break rotten boards"
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var top := _load_at + Vector2(-(w + 52.0) * 0.5, -134.0)   # Over the badge.
		_badge.draw_rect(Rect2(top, Vector2(w + 52.0, 34.0)), Color(0.08, 0.06, 0.04, 0.8 * a))
		_badge.draw_rect(Rect2(top, Vector2(w + 52.0, 34.0)), Color(1.0, 0.7, 0.35, 0.8 * a), false, 1.5)
		# The picture: a heavy man on a cracking board.
		var pic := top + Vector2(22.0, 17.0)
		_badge.draw_circle(pic + Vector2(0, -6), 7.0, Color(0.75, 0.65, 0.55, a))
		_draw_board_icon(pic + Vector2(0, 7), Color(1.0, 0.5, 0.2, a), 1.0)
		_badge.draw_string(font, top + Vector2(42.0, 22.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.92, 0.8, a))
	if _lay > 0.0:
		var k := _lay / LAY_TIME
		var c := Vector2(0, -20.0 - 40.0 * k)
		_badge.draw_colored_polygon(PackedVector2Array([c + Vector2(-10, -8), c + Vector2(10, -8), c + Vector2(0, 6)]), Color(1.0, 0.85, 0.5, k))

## A short cracked board: the catwalk's warning picture.
func _draw_board_icon(at: Vector2, c: Color, d: float) -> void:
	var sag := 2.0 + 3.0 * d
	var l := PackedVector2Array([at + Vector2(-10, -3), at + Vector2(-1, -3 + sag), at + Vector2(-1, 3 + sag), at + Vector2(-10, 3)])
	var rr := PackedVector2Array([at + Vector2(1, -3 + sag), at + Vector2(10, -3), at + Vector2(10, 3), at + Vector2(1, 3 + sag)])
	_badge.draw_colored_polygon(l, Color(0.55, 0.38, 0.22, c.a))
	_badge.draw_colored_polygon(rr, Color(0.55, 0.38, 0.22, c.a))
	_badge.draw_polyline(PackedVector2Array([at + Vector2(0, -9), at + Vector2(-2, -5), at + Vector2(1, -2 + sag), at + Vector2(-1, 6 + sag)]), c, 2.0)

func _draw() -> void:
	if broken:
		# A few jagged stumps of board left at the ends.
		var r0 := Rect2(-size * 0.5, size)
		var wide := size.x >= size.y
		for end in 2:
			var stub: Rect2
			if wide:
				stub = Rect2(Vector2(r0.position.x if end == 0 else r0.end.x - 10.0, r0.position.y), Vector2(10.0, r0.size.y))
			else:
				stub = Rect2(Vector2(r0.position.x, r0.position.y if end == 0 else r0.end.y - 10.0), Vector2(r0.size.x, 10.0))
			draw_rect(stub, Color(0.22, 0.15, 0.09))
		return
	var r := Rect2(-size * 0.5, size)
	var wide := size.x >= size.y
	var along := size.x if wide else size.y
	var across := size.y if wide else size.x
	# Two stringers under the boards, then boards laid across them.
	var dark := Color(0.16, 0.11, 0.07)
	draw_rect(r, dark)
	var board_w := 9.0
	var n := int(along / board_w)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(position.x * 13.0 + position.y * 7.0)
	var strain := danger()
	if _lay > 0.0:
		# A new board dropping into place: it lands with a bump.
		r.position.y -= 14.0 * (_lay / LAY_TIME)
	for i in n:
		if rng.randf() < 0.06:
			continue   # a board already gone: a gap you can see the water through
		var t := i * board_w
		var jitter := rng.randf_range(-2.0, 2.0)
		var b: Rect2
		if wide:
			b = Rect2(r.position + Vector2(t, jitter * 0.5), Vector2(board_w - 1.5, across))
		else:
			b = Rect2(r.position + Vector2(jitter * 0.5, t), Vector2(across, board_w - 1.5))
		var rot := rng.randf()
		var c := Color(0.36, 0.26, 0.16).lerp(Color(0.24, 0.22, 0.16), rot)   # greenish rot
		if _burn > 0.0:
			c = c.lerp(Color(0.12, 0.08, 0.06), clampf(_burn / BURN_LIMIT, 0.0, 1.0))
		# Sagging under weight: boards nearest the load sink and darken, and flex as it creaks.
		if strain > 0.0:
			var mid := b.get_center()
			var near := 1.0 - clampf(mid.distance_to(_load_at) / 140.0, 0.0, 1.0)
			var flex := 1.0 + 0.5 * sin(Time.get_ticks_msec() * 0.03 + i)
			b.position += (Vector2(0, 1) if wide else Vector2(1, 0)) * strain * (rng.randf_range(0.0, 2.5) + near * 4.0 * flex)
			c = c.darkened(strain * (0.2 + 0.3 * near))
		draw_rect(b, c)
		draw_rect(Rect2(b.position, Vector2(b.size.x, 1.0) if wide else Vector2(1.0, b.size.y)), Color(0.5, 0.38, 0.24, 0.6))
		# Nail heads.
		var n1 := b.position + (Vector2(board_w * 0.5, 3.0) if wide else Vector2(3.0, board_w * 0.5))
		var n2 := b.end - (Vector2(board_w * 0.5, 3.0) if wide else Vector2(3.0, board_w * 0.5))
		draw_rect(Rect2(n1, Vector2(1, 1)), Color(0.12, 0.1, 0.1))
		draw_rect(Rect2(n2, Vector2(1, 1)), Color(0.12, 0.1, 0.1))
	# Cracks spreading from the load, more of them (and longer) the nearer it is to going, and a
	# pulsing outline: it's going to break.
	if strain > 0.0:
		var crng := RandomNumberGenerator.new()
		crng.seed = int(position.x * 7.0 + position.y * 3.0)
		for k in int(2 + strain * 8.0):
			var a := crng.randf() * TAU
			var pt := _load_at
			var pts := PackedVector2Array([pt])
			var length := (14.0 + crng.randf() * 26.0) * strain
			for s in 4:
				pt += Vector2.from_angle(a + crng.randf_range(-0.7, 0.7)) * length / 4.0
				pt = pt.clamp(r.position, r.end)
				pts.append(pt)
			draw_polyline(pts, Color(0.05, 0.03, 0.02, 0.9), 1.5)
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.001 * lerpf(6.0, 22.0, strain))
		var hot := Color(1.0, 0.75, 0.3).lerp(Color(1.0, 0.25, 0.15), strain)
		draw_rect(r.grow(1.0), Color(hot.r, hot.g, hot.b, (0.35 + 0.6 * pulse) * minf(strain * 2.0, 1.0)), false, 2.5)

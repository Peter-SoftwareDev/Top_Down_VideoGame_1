@tool
extends Node2D
## A rotten timber catwalk over deep water (the Weeping Cistern).
##
## You can cross it (it creaks: wood is noisy underfoot). It gives way:
##   - under anything heavy that stands on it a moment (Gaolers, shield guards, bosses),
##   - when a body is slammed onto it hard (kick a guard onto it),
##   - when it burns (wood burns like straw).
## Then it's deep water: everyone on it goes in. The Pit Master's crew lay new boards between waves.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Hazard = preload("res://scripts/Hazard.gd")

@export var size: Vector2 = Vector2(48, 300):
	set(value):
		size = value
		queue_redraw()

const STRAIN_LIMIT := 0.7   # Seconds of heavy weight before it goes.
const SLAM_SPEED := 380.0   # A body landing this fast breaks it at once.
const BURN_LIMIT := 1.5     # Seconds alight before it falls in.

var broken := false
var _strain := 0.0
var _burn := 0.0
var _creak_cd := 0.0
var _water: Node2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("plank")
	add_to_group("repairable")
	z_index = 0

func area() -> Rect2:
	return Rect2(global_position - size * 0.5, size)

func on_plank(p: Vector2) -> bool:
	return area().has_point(p)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or broken:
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
			break_up("SPLINTERED!")
			return
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.is_dying() and r.has_point(c.global_position) and c.knock_velocity.length() >= SLAM_SPEED:
			break_up("SPLINTERED!")
			return
	if loaded:
		_strain += delta
		if _creak_cd <= 0.0:
			_creak_cd = 0.35
			Sfx.play(self, "plank_creak", _loaded_spot())
			Fx.popup(self, _loaded_spot() + Vector2(0, -30), "creak...", Color(0.8, 0.7, 0.5))
		if _strain >= STRAIN_LIMIT:
			break_up("CRACK!")
			return
	else:
		_strain = maxf(_strain - delta * 0.5, 0.0)
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null and _burning(field):
		_burn += delta
		if _burn >= BURN_LIMIT:
			break_up("BURNT THROUGH!")
	else:
		_burn = maxf(_burn - delta, 0.0)
	if _strain > 0.0 or _burn > 0.0:
		queue_redraw()

func _loaded_spot() -> Vector2:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.get("heavy") and area().has_point(e.global_position):
			return e.global_position
	return global_position

func _burning(field: Node) -> bool:
	var r := area()
	var step := 16.0
	var y := r.position.y + 8.0
	while y < r.end.y:
		var x := r.position.x + 8.0
		while x < r.end.x:
			if field.is_burning(Vector2(x, y)):
				return true
			x += step
		y += step
	return false

## The boards give way: this stretch becomes deep water, and whoever's on it goes in.
func break_up(text: String = "CRACK!") -> void:
	if broken:
		return
	broken = true
	var r := area()
	Fx.popup(self, r.get_center() + Vector2(0, -30), text, Color(0.95, 0.75, 0.5))
	Sfx.play(self, "plank_break", r.get_center())
	Sfx.play(self, "splash", r.get_center())
	Fx.shake(self, 4.0)
	Fx.noise(self, r.get_center(), 320.0)
	for i in 6:
		Fx.ring(self, r.position + Vector2(randf() * r.size.x, randf() * r.size.y), 18.0, Color(0.6, 0.8, 1.0, 0.8))
	_water = Hazard.new()
	_water.kind = Hazard.Kind.DEEP_WATER
	_water.style = Hazard.Style.CONSTRUCTED
	_water.kerb = false
	_water.size = size
	add_child(_water)
	queue_redraw()
	_drop_everyone.call_deferred()
	_rebuild_nav.call_deferred()

func _drop_everyone() -> void:
	# Anyone with a foot on the boards goes in, not just those standing square on them.
	var r := area()
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying() and r.grow(e.radius - 2.0).has_point(e.global_position):
			e._die("water")
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.is_dying() and r.grow(8.0).has_point(c.global_position):
			c._sink("water")
	var p := get_tree().get_first_node_in_group("player")
	if p != null and not p.is_dead and r.grow(8.0).has_point(p.global_position):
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
	_strain = 0.0
	_burn = 0.0
	if _water != null:
		_water.queue_free()
		_water = null
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.forget_floor(area())
	queue_redraw()
	_rebuild_nav.call_deferred()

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
	var strain := clampf(_strain / STRAIN_LIMIT, 0.0, 1.0)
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
		# Sagging under weight: boards darken and shift.
		if strain > 0.0:
			b.position += (Vector2(0, 1) if wide else Vector2(1, 0)) * strain * rng.randf_range(0.0, 2.5)
			c = c.darkened(strain * 0.3)
		draw_rect(b, c)
		draw_rect(Rect2(b.position, Vector2(b.size.x, 1.0) if wide else Vector2(1.0, b.size.y)), Color(0.5, 0.38, 0.24, 0.6))
		# Nail heads.
		var n1 := b.position + (Vector2(board_w * 0.5, 3.0) if wide else Vector2(3.0, board_w * 0.5))
		var n2 := b.end - (Vector2(board_w * 0.5, 3.0) if wide else Vector2(3.0, board_w * 0.5))
		draw_rect(Rect2(n1, Vector2(1, 1)), Color(0.12, 0.1, 0.1))
		draw_rect(Rect2(n2, Vector2(1, 1)), Color(0.12, 0.1, 0.1))

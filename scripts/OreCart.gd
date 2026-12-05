@tool
extends Node2D
## An ore cart on a straight rail (the Cinder Foundry).
##
## Kick it along its rail and it trundles off, gathering no speed but losing little:
## anyone standing on the rail ahead is crushed (2 wounds) and thrown aside. It slams into
## the buffer at the end and rolls back a little. Kick it again from the other side to send
## it back. It counts as cover while it stands still.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

## The rail's two ends, in the same space as the cart's position (the cart starts on it).
@export var rail_from: Vector2 = Vector2(-300, 0)
@export var rail_to: Vector2 = Vector2(300, 0)

const KICK_SPEED := 620.0
const FRICTION := 70.0
const CRUSH_SPEED := 170.0
const HALF := Vector2(26, 18)

var radius := 26.0
var speed := 0.0          # Along the rail, from rail_from to rail_to.
var s := 0.0              # Distance from rail_from.
var _hit: Array = []
var _body: StaticBody2D
var _rail: Node2D
var _rumble: AudioStreamPlayer2D
var _wobble := 0.0

func _ready() -> void:
	var dir := _dir()
	s = clampf((position - rail_from).dot(dir), 0.0, _length())
	position = rail_from + dir * s
	_rail = Node2D.new()
	_rail.top_level = true
	_rail.z_index = 0
	_rail.draw.connect(_draw_rail)
	add_child(_rail)
	_rail.global_position = Vector2.ZERO
	if Engine.is_editor_hint():
		return
	add_to_group("kickable")
	add_to_group("ore_cart")
	z_index = 2
	_body = StaticBody2D.new()
	_body.collision_layer = L.LOW_WALL
	_body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = (HALF * 2.0) if absf(dir.x) >= absf(dir.y) else Vector2(HALF.y, HALF.x) * 2.0
	cs.shape = rect
	_body.add_child(cs)
	add_child(_body)
	_rumble = Sfx.loop(self, "cart_roll", -4.0, false)

func _dir() -> Vector2:
	return (rail_to - rail_from).normalized()

func _length() -> float:
	return rail_from.distance_to(rail_to)

func rail_world() -> Array:
	var origin: Vector2 = get_parent().global_position if get_parent() is Node2D else Vector2.ZERO
	return [origin + rail_from, origin + rail_to]

func moving() -> bool:
	return absf(speed) > 10.0

func kicked(dir: Vector2, _by: Node = null) -> bool:
	var along := dir.dot(_dir())
	if absf(along) < 0.2:
		along = 0.2 * signf(along) if along != 0.0 else 0.2
	speed = signf(along) * KICK_SPEED
	_hit.clear()
	Fx.popup(self, global_position + Vector2(0, -30), "RUMBLE!", Color(0.85, 0.7, 0.5))
	Sfx.play(self, "cart_crash", Vector2.INF, -6.0, 1.3)
	Fx.noise(self, global_position, 300.0)
	if _rumble != null and not _rumble.playing:
		_rumble.play()
	return true

func rearm() -> void:
	pass   # Carts stay where they are between waves.

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not moving():
		speed = 0.0
		if _rumble != null and _rumble.playing:
			_rumble.stop()
		return
	_wobble += delta * absf(speed) * 0.08
	var step := speed * delta
	s += step
	if s <= 0.0 or s >= _length():
		s = clampf(s, 0.0, _length())
		speed = -speed * 0.25
		Sfx.play(self, "cart_crash")
		Fx.shake(self, 4.0)
		Fx.noise(self, global_position, 380.0)
		Fx.popup(self, global_position + Vector2(0, -30), "CLANG!", Color(0.9, 0.8, 0.6))
		_hit.clear()
	speed = move_toward(speed, 0.0, FRICTION * delta)
	position = rail_from + _dir() * s
	if absf(speed) >= CRUSH_SPEED:
		_crush()
	queue_redraw()

## Anyone in the cart's path gets run down.
func _crush() -> void:
	var fwd := _dir() * signf(speed)
	var front := global_position + fwd * HALF.x
	for e in get_tree().get_nodes_in_group("pushable"):
		if _hit.has(e) or (e.has_method("is_dying") and e.is_dying()):
			continue
		var p: Vector2 = e.global_position
		if p.distance_to(front) > radius + 6.0 and p.distance_to(global_position) > radius:
			continue
		_hit.append(e)
		var side := fwd.orthogonal() * (1.0 if (p - global_position).dot(fwd.orthogonal()) >= 0.0 else -1.0)
		e.apply_knockback((fwd * 0.6 + side) * 520.0, 1.0, true)
		if e.has_method("take_damage") and e.is_in_group("enemy"):
			e.take_damage(2, "crush", false)
			if "last_weapon" in e:
				e.last_weapon = ""
		Fx.popup(self, p + Vector2(0, -30), "RUN DOWN!", Color(1.0, 0.6, 0.4))
		Sfx.play(self, "hit_blunt", p)
		Fx.shake(self, 4.0)
	var player := get_tree().get_first_node_in_group("player")
	if player != null and not player.is_dead and not _hit.has(player) and player.global_position.distance_to(front) <= radius + 4.0:
		_hit.append(player)
		if player.dodge_time <= 0.0:
			player.take_damage(1, global_position, 520.0)

func _draw_rail() -> void:
	var ends := rail_world()
	var a: Vector2 = ends[0]
	var b: Vector2 = ends[1]
	var d := (b - a).normalized()
	var across := d.orthogonal()
	var gauge := 11.0
	# Sleepers, then the two iron rails, then the buffers.
	var length := a.distance_to(b)
	var t := 0.0
	while t <= length:
		var p := a + d * t
		_rail.draw_line(p - across * (gauge + 5.0), p + across * (gauge + 5.0), Color(0.22, 0.16, 0.1), 5.0)
		t += 18.0
	for side: float in [-1.0, 1.0]:
		_rail.draw_line(a + across * gauge * side, b + across * gauge * side, Color(0.32, 0.3, 0.3), 2.5)
		_rail.draw_line(a + across * gauge * side - Vector2(0, 0.8), b + across * gauge * side - Vector2(0, 0.8), Color(0.55, 0.52, 0.5), 1.0)
	for e: Vector2 in [a, b]:
		var out: Vector2 = d if e == b else -d
		_rail.draw_rect(Rect2(e + out * 4.0 - Vector2(10, 10), Vector2(20, 20)), Color(0.2, 0.15, 0.1))
		_rail.draw_rect(Rect2(e + out * 4.0 - Vector2(10, 10), Vector2(20, 20)), Color(0.08, 0.06, 0.05), false, 2.0)

func _draw() -> void:
	var wide := absf(_dir().x) >= absf(_dir().y)
	var h := HALF if wide else Vector2(HALF.y, HALF.x)
	var jig := Vector2(0, sin(_wobble) * 0.8) if moving() else Vector2.ZERO
	var r := Rect2(-h + jig, h * 2.0)
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35))
	# Wheels peeking out.
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var w := Vector2(sx * (h.x - 7.0), sy * (h.y + 1.0)) if wide else Vector2(sx * (h.x + 1.0), sy * (h.y - 7.0))
			draw_circle(w + jig, 4.0, Color(0.12, 0.11, 0.11))
	draw_rect(r, Color(0.28, 0.26, 0.26))
	draw_rect(r.grow(-3.0), Color(0.15, 0.13, 0.13))
	# A heap of ore inside.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(rail_from.x * 3.0 + rail_from.y)
	for i in 14:
		var p := r.position + Vector2(rng.randf_range(6, r.size.x - 6), rng.randf_range(6, r.size.y - 6))
		draw_circle(p, rng.randf_range(2.5, 4.5), Color(0.3, 0.24, 0.22).lerp(Color(0.5, 0.36, 0.28), rng.randf()))
	draw_rect(r, Color(0.07, 0.06, 0.06), false, 1.5)
	for k in 3:
		var x := r.position.x + r.size.x * (k + 1) / 4.0
		draw_line(Vector2(x, r.position.y), Vector2(x, r.position.y + 3.0), Color(0.5, 0.46, 0.42), 1.0)

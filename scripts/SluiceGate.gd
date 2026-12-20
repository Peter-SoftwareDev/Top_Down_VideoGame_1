@tool
extends Node2D
## A sluice gate at the head of a dry channel (the Weeping Cistern).
##
## Kick the release and the gate bursts open: a wall of water races down the channel,
## sweeping everyone in it along with the current (into the reservoir at the far end, if
## they don't catch on something). The channel stays flooded a while (lightning runs through
## it, fire won't burn there), then drains. The gate is shut again between waves.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const FloodWater = preload("res://scripts/FloodWater.gd")
const Icons = preload("res://scripts/Icons.gd")
const Player = preload("res://scripts/Player.gd")

## How close the player has to be before the gate shows how to work it.
const HINT_RANGE := 190.0

## The channel, relative to the gate: the surge runs along `flow` from the gate to its far end.
@export var channel: Rect2 = Rect2(-60, 20, 120, 400)
@export var flow: Vector2 = Vector2.DOWN

const SURGE_SPEED := 560.0
const PUSH := 620.0
const STEER := 320.0   # Most sideways push the current gives, towards the channel's middle.
const CURRENT_TIME := 1.6   # After the front reaches the end, the current still runs this long.
const FLOOD_TIME := 7.0

var charged := true
var radius := 22.0   # For the player's kick.
var _front := -1.0   # How far down the channel the surge has come (-1: no surge).
var _flood_left := 0.0
var _swept: Array = []
var _t := 0.0
var _world_rect := Rect2()
var _hint := 0.0   # 0..1: fades in as the player comes near a charged gate.
var _wheel: Node2D = null

## The release wheel is a kick target of its own, so kicking the wheel (the obvious thing to
## kick) works as well as kicking the boards.
class Wheel extends Node2D:
	var gate: Node = null
	var radius := 18.0
	func kicked(dir: Vector2, by: Node = null) -> bool:
		return gate.kicked(dir, by)

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("kickable")
	add_to_group("sluice")
	z_index = 2
	flow = flow.normalized()
	_wheel = Wheel.new()
	_wheel.gate = self
	_wheel.position = wheel_pos()
	_wheel.add_to_group("kickable")
	add_child(_wheel)

## Where the release wheel sits, relative to the gate.
func wheel_pos() -> Vector2:
	var across := Vector2(-flow.y, flow.x)
	var half := absf(channel.size.dot(across)) * 0.5 + 8.0
	return across * (half + 12.0) - flow * 6.0

func world_channel() -> Rect2:
	return Rect2(global_position + channel.position, channel.size)

func _length() -> float:
	return absf(channel.size.dot(flow))

func kicked(_dir: Vector2, _by: Node = null) -> bool:
	if not charged:
		Fx.popup(self, global_position + Vector2(0, -26), "drained", Color(0.6, 0.7, 0.75))
		return false
	open_gate()
	return true

func open_gate() -> void:
	charged = false
	_front = 0.0
	_swept.clear()
	_world_rect = world_channel()
	Fx.popup(self, global_position + Vector2(0, -30), "THE SLUICE!", Color(0.6, 0.85, 1.0))
	Sfx.play(self, "sluice")
	Sfx.play(self, "flood", Vector2.INF, -2.0)
	Fx.shake(self, 5.0)
	var f := Fx.floor_at(self, _world_rect.get_center())
	if f != null:
		f.flood(_world_rect)
		FloodWater.ensure(get_tree())
	_flood_left = FLOOD_TIME
	queue_redraw()

func rearm() -> void:
	charged = true
	queue_redraw()

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	var player := get_tree().get_first_node_in_group("player")
	var near: bool = charged and player != null and not player.is_dead \
		and minf(player.global_position.distance_to(global_position), player.global_position.distance_to(global_position + wheel_pos())) < HINT_RANGE
	var was := _hint
	_hint = move_toward(_hint, 1.0 if near else 0.0, delta * 4.0)
	if _hint > 0.0 or was > 0.0:
		queue_redraw()
	if _front >= 0.0:
		_front += SURGE_SPEED * delta
		_sweep()
		if _front > _length() + SURGE_SPEED * CURRENT_TIME:
			_front = -1.0
		queue_redraw()
	if _flood_left > 0.0:
		_flood_left -= delta
		if _flood_left <= 0.0:
			var f := Fx.floor_at(self, _world_rect.get_center())
			if f != null:
				f.drain_rect(_world_rect)

## Everything the surge has reached is swept along the channel.
func _sweep() -> void:
	var r := _world_rect.grow(8.0)
	var origin := global_position
	var across := Vector2(-flow.y, flow.x)
	# Everyone the water has reached is carried along by the current until they're out of
	# the channel (or under the water at its end).
	for b in get_tree().get_nodes_in_group("pushable"):
		if b.has_method("is_dying") and b.is_dying():
			continue
		var p: Vector2 = b.global_position
		if not r.has_point(p):
			continue
		var along := (p - origin).dot(flow)
		if along > _front:
			continue
		# The water funnels in towards the middle of the channel, so nobody is pinned against
		# the end of a side wall where the channel narrows (the current would hold him there).
		var off := (p - _world_rect.get_center()).dot(across)
		var push := flow * PUSH - across * clampf(off * 6.0, -STEER, STEER)
		if b.is_in_group("boss"):
			# A boss takes the surge once, on his own terms (braced, staggered...).
			if not _swept.has(b):
				b.apply_knockback(push, 0.6, false)
		elif b.has_method("carry"):
			b.carry(push)   # Water, not a blow: no stagger, no slams, heavy or not.
		else:
			var kv = b.get("knock_velocity")
			if kv is Vector2 and kv.dot(flow) >= PUSH * 0.6:
				continue
			b.apply_knockback(push, 1.0, true)
		if not _swept.has(b):
			_swept.append(b)
			Fx.ring(self, p, 20.0, Color(0.7, 0.88, 1.0, 0.9))
		if b.has_method("extinguish_fire"):
			b.extinguish_fire()
	var player := get_tree().get_first_node_in_group("player")
	if player != null and not player.is_dead and not _swept.has(player):
		var p2: Vector2 = player.global_position
		if r.has_point(p2) and (p2 - origin).dot(flow) <= _front:
			_swept.append(player)
			if player.dodge_time <= 0.0:
				player.yank(flow * PUSH * 0.8)
				Fx.popup(player, p2 + Vector2(0, -30), "SWEPT AWAY!", Color(0.6, 0.85, 1.0))

func _draw() -> void:
	# The gate: a timber board in a stone frame, with a release lever.
	var across := Vector2(-flow.y, flow.x)
	var half := absf(channel.size.dot(across)) * 0.5 + 8.0
	var a := -across * half
	var b := across * half
	draw_line(a, b, Color(0.14, 0.12, 0.13), 14.0)
	if charged:
		draw_line(a * 0.9, b * 0.9, Color(0.38, 0.27, 0.16), 9.0)
		for i in 5:
			var p := a.lerp(b, (i + 0.5) / 5.0) * 0.9
			draw_line(p - flow * 4.0, p + flow * 4.0, Color(0.2, 0.14, 0.09), 1.0)
		draw_line(a * 0.9, b * 0.9, Color(0.25, 0.23, 0.22), 2.0)   # iron band
	else:
		# Burst open: splintered stubs at the sides.
		draw_line(a * 0.9, a * 0.6, Color(0.3, 0.21, 0.13), 7.0)
		draw_line(b * 0.9, b * 0.65, Color(0.3, 0.21, 0.13), 7.0)
	# The release: a wheel at one side of the gate.
	var lever := wheel_pos()
	if _hint > 0.0:
		_draw_hint(lever, half, across)
	draw_circle(lever, 9.0, Color(0.16, 0.14, 0.14))
	draw_arc(lever, 7.0, 0.0, TAU, 14, Color(0.5, 0.42, 0.3) if charged else Color(0.3, 0.28, 0.26), 2.0)
	for k in 3:
		var ang := k * TAU / 3.0 + (0.0 if charged else 1.0)
		draw_line(lever, lever + Vector2(cos(ang), sin(ang)) * 7.0, Color(0.5, 0.42, 0.3), 1.5)
	if charged:
		# Water seeping through the boards: a sign of what's behind it.
		var drip := fmod(_t * 30.0, 18.0)
		for i in 3:
			var p := a.lerp(b, (i + 1) / 4.0) * 0.9 + flow * (8.0 + drip)
			draw_circle(p, 1.2, Color(0.6, 0.8, 0.9, 0.6 - drip / 30.0))
	# The surge front: white water racing down the channel.
	if _front >= 0.0:
		var cr := Rect2(channel.position, channel.size)
		var front_pos := flow * minf(_front, _length())
		var behind := maxf(_front - 120.0, 0.0)
		for i in 10:
			var t := lerpf(behind, minf(_front, _length()), i / 9.0)
			var p := flow * t
			var w := half * 2.0 - 16.0
			var foam := Color(0.85, 0.93, 1.0, 0.15 + 0.5 * (i / 9.0))
			draw_line(p - across * w * 0.5, p + across * w * 0.5, foam, 6.0)
		for k in 8:
			var s := (k / 7.0 - 0.5) * (half * 2.0 - 20.0)
			draw_circle(front_pos + across * s + flow * sin(_t * 20.0 + k) * 3.0, 4.0, Color(1, 1, 1, 0.7))
		cr = cr   # (the flooded channel itself is drawn by FloodWater)

## Near a charged gate: the wheel glows, arrows run down the channel to show where the water
## will go, and over the wheel a boot and the kick button say what to do. No words.
func _draw_hint(lever: Vector2, half: float, across: Vector2) -> void:
	var a := _hint
	var pulse := 0.5 + 0.5 * sin(_t * 6.0)
	draw_circle(lever, 15.0 + pulse * 3.0, Color(1.0, 0.8, 0.35, 0.18 * a))
	draw_arc(lever, 13.0 + pulse * 3.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.4, 0.8 * a), 2.0)
	# Chevrons marching down the channel.
	var w := minf(half * 0.7, 40.0)
	var n := int(_length() / 70.0)
	for i in n:
		var t := fmod(i * 70.0 + _t * 90.0, _length() - 20.0) + 20.0
		var c := flow * t
		var fade := a * (1.0 - t / _length()) * 0.6
		draw_polyline(PackedVector2Array([c - across * w - flow * 12.0, c, c + across * w - flow * 12.0]), Color(0.7, 0.9, 1.0, fade), 3.0)
	# Above the wheel: boot + kick button.
	var up := lever + Vector2(0, -34)
	draw_rect(Rect2(up - Vector2(30, 14), Vector2(60, 28)), Color(0.04, 0.035, 0.04, 0.75 * a))
	draw_rect(Rect2(up - Vector2(30, 14), Vector2(60, 28)), Color(1.0, 0.85, 0.4, 0.55 * a), false, 1.5)
	Icons.draw(self, "boot", up + Vector2(-13, 0), 0.85, Color(1, 1, 1, a))
	Icons.control(self, "RMB", "LT", Player.using_pad, up + Vector2(14, 0), 18.0, Color(1, 1, 1, a))

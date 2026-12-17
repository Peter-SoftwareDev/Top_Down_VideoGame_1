@tool
extends Node2D
## A wall torch or a freestanding brazier: a flickering warm light.
##
## Guards see you much further in the light than in the dark. Knock a torch out with
## a bolt or a stun rock to make a patch of darkness. It hisses as it goes out, and
## a guard who comes to look will light it again.
##
## Kick a lit brazier and it tips over, spraying burning coals the way you kicked: anyone in
## the spray catches fire. Kick a wall torch and it falls from its bracket and lands burning
## a step away (it lights straw and oil there). In the wave game the Pit Master's staff set
## them all back between waves.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

## A freestanding brazier (drawn as a bowl) rather than a wall torch.
@export var brazier: bool = false:
	set(value):
		brazier = value
		queue_redraw()
## How far the light reaches.
@export var light_radius: float = 260.0
@export var lit: bool = true

const DOUSE_NOISE := 200.0
const SPILL_LENGTH := 130.0
const SPILL_HALF_ANGLE := 26.0

var tipped := false
var tip_dir := Vector2.DOWN
## Used by the player's kick (see Player._in_arc).
var radius := 12.0

var light: PointLight2D
var _t := 0.0

func _ready() -> void:
	_t = randf() * 10.0
	if Engine.is_editor_hint():
		return
	add_to_group("torch")
	add_to_group("kickable")   # Every flame you can see can be kicked (playtest).
	if brazier:
		_crackle = Sfx.loop(self, "fire", -16.0)
	light = PointLight2D.new()
	light.texture = Fx.radial_texture()
	light.texture_scale = light_radius / 128.0
	light.color = Color(1.0, 0.68, 0.38)
	light.shadow_enabled = true
	light.height = 28.0   # How high the flame sits: used to shade normal-mapped floors.
	light.shadow_color = Color(0, 0, 0, 0.85)
	light.enabled = lit
	add_child(light)
	var area := Area2D.new()
	area.collision_layer = L.TORCH
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 18.0 if brazier else 11.0   # Bigger than the solid base so shots reach the flame first.
	cs.shape = c
	area.add_child(cs)
	add_child(area)
	if brazier:
		# A brazier is solid and waist-high: low cover you can crouch behind.
		var body := StaticBody2D.new()
		body.collision_layer = L.LOW_WALL
		body.collision_mask = 0
		var bcs := CollisionShape2D.new()
		var bc := CircleShape2D.new()
		bc.radius = 10.0
		bcs.shape = bc
		body.add_child(bcs)
		add_child(body)

func extinguish() -> void:
	if not lit:
		return
	lit = false
	light.enabled = false
	Fx.popup(self, global_position + Vector2(0, -22), "doused", Color(0.7, 0.7, 0.75))
	Sfx.play(self, "douse")
	Fx.ring(self, global_position, 24.0, Color(0.5, 0.5, 0.55, 0.9))
	Fx.noise(self, global_position, DOUSE_NOISE)
	queue_redraw()

## Kicked: a brazier goes over and spills its coals. Returns true if anything happened.
func kicked(dir: Vector2, _by: Node = null) -> bool:
	if tipped:
		return false
	if not brazier:
		return _knock_down(dir)
	tipped = true
	tip_dir = dir.normalized()
	Fx.popup(self, global_position + Vector2(0, -24), "CRASH!", Color(1.0, 0.7, 0.35))
	Sfx.play(self, "brazier_crash")
	Fx.noise(self, global_position, DOUSE_NOISE)
	Fx.shake(self, 4.0)
	if lit:
		lit = false
		light.enabled = false
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null:
			field.ignite_cone(global_position + tip_dir * 10.0, tip_dir, SPILL_LENGTH, SPILL_HALF_ANGLE, field.FUEL.coals)
			field._expose()   # Anyone right in the spray catches at once.
	queue_redraw()
	return true

## A wall torch knocked out of its bracket: it lands a step away, still burning for a moment,
## and sets light to anything that burns there.
const DROP_DIST := 26.0
func _knock_down(dir: Vector2) -> bool:
	tipped = true
	tip_dir = dir.normalized() if dir != Vector2.ZERO else Vector2.DOWN
	Fx.popup(self, global_position + Vector2(0, -22), "KNOCKED DOWN!", Color(1.0, 0.7, 0.35))
	Sfx.play(self, "brazier_crash", Vector2.INF, -6.0, 1.3)
	Fx.noise(self, global_position, DOUSE_NOISE)
	if lit:
		lit = false
		light.enabled = false
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null:
			field.ignite_area(global_position + tip_dir * DROP_DIST, 18.0, field.FUEL.spark)
	queue_redraw()
	return true

## Set upright and lit again (between waves): braziers stood back up, torches back in their brackets.
func rearm() -> void:
	tipped = false
	lit = true
	if light != null:
		light.enabled = true
	queue_redraw()

func relight() -> void:
	if lit or tipped:
		return
	lit = true
	light.enabled = true
	Fx.popup(self, global_position + Vector2(0, -22), "relit", Color(1.0, 0.75, 0.4))
	Sfx.play(self, "ignite_small", Vector2.INF, -4.0)
	queue_redraw()

var _crackle: AudioStreamPlayer2D
var _crackling := true

func _process(delta: float) -> void:
	_t += delta
	if _crackle != null and _crackling != (lit and not tipped):
		_crackling = lit and not tipped
		if _crackling:
			_crackle.play(randf() * 2.0)
		else:
			_crackle.stop()
	if light != null and lit:
		light.energy = 0.95 + sin(_t * 13.0) * 0.06 + sin(_t * 7.3) * 0.05
	queue_redraw()

func _draw() -> void:
	var f := 1.0 + sin(_t * 15.0) * 0.15
	if brazier and tipped:
		# On its side: the bowl rolled over, a few embers dying in it.
		var side := tip_dir.orthogonal()
		var c := tip_dir * 6.0
		var pts := PackedVector2Array([c + side * 12.0 - tip_dir * 6.0, c + side * 13.0 + tip_dir * 4.0, c - side * 13.0 + tip_dir * 4.0, c - side * 12.0 - tip_dir * 6.0])
		draw_colored_polygon(pts, Color(0.18, 0.16, 0.15))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.4, 0.36, 0.32), 2.0)
		draw_line(-tip_dir * 8.0 + side * 6.0, -tip_dir * 2.0 + side * 3.0, Color(0.3, 0.27, 0.24), 2.0)
		draw_line(-tip_dir * 8.0 - side * 6.0, -tip_dir * 2.0 - side * 3.0, Color(0.3, 0.27, 0.24), 2.0)
		draw_circle(c + tip_dir * 8.0, 1.5, Color(0.9, 0.35, 0.1, 0.6 + 0.3 * sin(_t * 5.0)))
		return
	if brazier:
		draw_circle(Vector2.ZERO, 13.0, Color(0.18, 0.16, 0.15))
		draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, Color(0.4, 0.36, 0.32), 2.0)
		if lit:
			draw_circle(Vector2.ZERO, 8.0 * f, Color(1.0, 0.55, 0.2))
			draw_circle(Vector2(0, -1), 4.0 * f, Color(1.0, 0.95, 0.6))
		else:
			draw_circle(Vector2.ZERO, 7.0, Color(0.25, 0.22, 0.2))
			draw_circle(Vector2(2, 1), 1.5, Color(0.6, 0.25, 0.1))
		return
	if tipped:
		# Knocked out of the bracket: the empty bracket, and the torch on the floor a step away.
		draw_rect(Rect2(-3, -2, 6, 4), Color(0.22, 0.2, 0.19))
		var at := tip_dir * DROP_DIST
		draw_line(at - tip_dir.orthogonal() * 7.0, at + tip_dir.orthogonal() * 7.0, Color(0.3, 0.25, 0.2), 4.0)
		draw_circle(at + tip_dir.orthogonal() * 7.0, 2.0, Color(0.25, 0.22, 0.2))
		return
	draw_rect(Rect2(-4, -4, 8, 10), Color(0.3, 0.25, 0.2))
	if lit:
		draw_circle(Vector2(0, -8), 5.0 * f, Color(1.0, 0.6, 0.2))
		draw_circle(Vector2(0, -9), 2.5 * f, Color(1.0, 0.95, 0.6))
	else:
		draw_circle(Vector2(0, -7), 3.5, Color(0.2, 0.18, 0.17))

@tool
extends Node2D
## A quench tank (the Cinder Foundry): a big iron-banded vat of water on a stand.
##
## Kick it over and it spills the way you kicked it: a gush that shoves people along, puts out
## fire (with a great cloud of steam where it hits burning ground) and leaves the floor
## flooded. Water underfoot or steam makes the Forgemaster's armour brittle: this is the
## Foundry's answer to him. It's righted and refilled between waves.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const FloodWater = preload("res://scripts/FloodWater.gd")
const SteamCloud = preload("res://scripts/SteamCloud.gd")

const SIZE := 44.0
const SPILL_LENGTH := 240.0
const SPILL_WIDTH := 170.0
const PUSH := 420.0

var charged := true
var radius := 24.0
var _spill_rect := Rect2()
var _spill_dir := Vector2.ZERO
var _tip := 0.0
var _body: StaticBody2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("kickable")
	add_to_group("quench_tank")
	z_index = 2
	_body = StaticBody2D.new()
	_body.collision_layer = L.LOW_WALL
	_body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = SIZE * 0.5
	cs.shape = c
	_body.add_child(cs)
	add_child(_body)

func kicked(dir: Vector2, _by: Node = null) -> bool:
	if not charged:
		Fx.popup(self, global_position + Vector2(0, -34), "empty", Color(0.6, 0.65, 0.7))
		return false
	tip_over(dir)
	return true

## Over it goes, spilling along the nearest of the four directions to `dir`.
func tip_over(dir: Vector2) -> void:
	charged = false
	var d := Vector2(signf(dir.x), 0) if absf(dir.x) >= absf(dir.y) else Vector2(0, signf(dir.y))
	if d == Vector2.ZERO:
		d = Vector2.DOWN
	_spill_dir = d
	var start := global_position + d * (SIZE * 0.5)
	var across := Vector2(-d.y, d.x)
	var a := start - across * SPILL_WIDTH * 0.5
	var b := start + d * SPILL_LENGTH + across * SPILL_WIDTH * 0.5
	_spill_rect = Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())
	Fx.popup(self, global_position + Vector2(0, -36), "SPLOOSH!", Color(0.6, 0.85, 1.0))
	Sfx.play(self, "tank_tip")
	Sfx.play(self, "flood", Vector2.INF, -6.0)
	Fx.shake(self, 4.0)
	Fx.noise(self, global_position, 320.0)
	var tw := create_tween()
	tw.tween_property(self, "_tip", 1.0, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_redraw)
	# Steam wherever the water lands on fire (before the floor change puts it out).
	var field := get_tree().get_first_node_in_group("fire_field")
	var hissed := false
	if field != null:
		for c in field.burning.keys():
			if _spill_rect.has_point(field.center_of(c)):
				hissed = true
				break
	var f := Fx.floor_at(self, _spill_rect.get_center())
	if f != null:
		f.flood(_spill_rect)
		FloodWater.ensure(get_tree())
	if hissed:
		var cloud := SteamCloud.new()
		cloud.position = _spill_rect.get_center()
		get_parent().add_child(cloud)
		Sfx.play(self, "quench", _spill_rect.get_center())
	# The gush shoves whoever's in the way.
	for body in get_tree().get_nodes_in_group("pushable"):
		if body.has_method("is_dying") and body.is_dying():
			continue
		if _spill_rect.has_point(body.global_position):
			body.apply_knockback(d * PUSH, 0.6, true)
			if body.has_method("extinguish_fire"):
				body.extinguish_fire()
	var p := get_tree().get_first_node_in_group("player")
	if p != null and not p.is_dead and _spill_rect.has_point(p.global_position):
		if p.burn_time > 0.0:
			p.extinguish_fire("doused")
	queue_redraw()

func rearm() -> void:
	if charged:
		return
	charged = true
	_tip = 0.0
	var f := Fx.floor_at(self, _spill_rect.get_center())
	if f != null:
		f.drain_rect(_spill_rect)
	queue_redraw()

func _draw() -> void:
	var r := SIZE * 0.5
	if not charged:
		# Lying on its side, empty, pointing the way it spilled; a wet sheen ahead of it.
		var d := _spill_dir if _spill_dir != Vector2.ZERO else Vector2.DOWN
		var across := Vector2(-d.y, d.x)
		var len := SIZE * 1.2
		var pts := PackedVector2Array([-across * r * 0.9, across * r * 0.9, across * r * 0.9 + d * len, -across * r * 0.9 + d * len])
		draw_colored_polygon(pts, Color(0.3, 0.22, 0.15))
		for k in 3:
			var t := (k + 0.5) / 3.0
			draw_line(-across * r * 0.9 + d * len * t, across * r * 0.9 + d * len * t, Color(0.2, 0.19, 0.2), 3.0)
		draw_circle(d * len, r * 0.85, Color(0.08, 0.07, 0.07))   # the open mouth
		return
	# Upright: the stand's legs, the staves, the iron hoops, and the water inside.
	for k in 4:
		var ang := PI * 0.25 + k * PI * 0.5
		draw_rect(Rect2(Vector2(cos(ang), sin(ang)) * r * 0.95 - Vector2(3, 3), Vector2(6, 6)), Color(0.12, 0.1, 0.09))
	draw_circle(Vector2.ZERO, r, Color(0.26, 0.19, 0.12))
	for k in 12:
		var ang := k * TAU / 12.0
		draw_line(Vector2(cos(ang), sin(ang)) * r * 0.78, Vector2(cos(ang), sin(ang)) * r, Color(0.18, 0.13, 0.08), 1.0)
	draw_arc(Vector2.ZERO, r - 1.0, 0.0, TAU, 28, Color(0.24, 0.23, 0.24), 3.0)
	draw_arc(Vector2.ZERO, r * 0.8, 0.0, TAU, 28, Color(0.3, 0.29, 0.3), 2.0)
	draw_circle(Vector2.ZERO, r * 0.74, Color(0.14, 0.27, 0.32))
	draw_arc(Vector2(-3, -3), r * 0.5, PI * 1.1, PI * 1.6, 8, Color(0.6, 0.8, 0.85, 0.5), 1.5)

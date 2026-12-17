extends Node2D
## A Rift coil: a post of Rift-glass wound with copper, humming with stored lightning. The
## Foundry hands bolted them to the iron plates. Set one off and it OVERLOADS: for a moment
## it crackles and shows how far the strike will reach (time to roll clear: playtest, kicking
## one always zapped you), then discharges into the iron it stands on: everyone on that patch
## of plating is shocked (you too, if you're still on it). Kick it, or set it off from a
## distance: a bolt, a sling stone, anything thrown at it, a man thrown into it.
## It's spent until the next wave, when the Pit Master's staff recharge it.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Lightning = preload("res://scripts/Lightning.gd")

const RIFT2 := Color(0.25, 0.6, 0.53)
const RIFT3 := Color(0.56, 0.88, 0.78)

var charged := true
## Counting down to the discharge once it's been set off (-1: not set off).
var fuse := -1.0
const FUSE := 1.0
## How far the warning shows (Lightning's reach through conductors).
const WARN_RADIUS := 150.0
## Used by the player's kick (see Player._in_arc).
var radius := 12.0
var _t := 0.0
var _lamp: PointLight2D

func _ready() -> void:
	add_to_group("kickable")
	add_to_group("rift_coil")
	z_index = 0
	_t = randf() * 5.0
	var body := StaticBody2D.new()
	body.collision_layer = L.LOW_WALL
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 10.0
	cs.shape = c
	body.add_child(cs)
	add_child(body)
	_lamp = PointLight2D.new()
	_lamp.texture = Fx.radial_texture()
	_lamp.texture_scale = 0.9
	_lamp.color = RIFT3
	_lamp.energy = 0.7
	_lamp.position = Vector2(0, -14)
	add_child(_lamp)
	_hum = Sfx.loop(self, "coil_hum", -10.0)
	# Shots and thrown things reach it here (Bolt, Rock and Thrown call shot()).
	var area := Area2D.new()
	area.collision_layer = L.TORCH
	area.collision_mask = 0
	area.monitoring = false
	var acs := CollisionShape2D.new()
	var ac := CircleShape2D.new()
	ac.radius = 14.0
	acs.shape = ac
	acs.position = Vector2(0, -14)
	area.add_child(acs)
	add_child(area)

func kicked(_dir: Vector2, _by: Node = null) -> bool:
	return set_off()

## Hit from a distance (a bolt, a stone, something thrown, a man thrown into it).
func shot(_by: Node = null) -> bool:
	return set_off()

## Start the overload. Returns false if it's spent or already going.
func set_off() -> bool:
	if not charged:
		Fx.popup(self, global_position + Vector2(0, -36), "spent", Color(0.6, 0.65, 0.65))
		Sfx.play(self, "coil_spent")
		return false
	if fuse >= 0.0:
		return false
	fuse = FUSE
	Fx.popup(self, global_position + Vector2(0, -40), "OVERLOAD!", RIFT3)
	Sfx.play(self, "coil_hum", Vector2.INF, 2.0, 1.6)
	queue_redraw()
	return true

func _discharge() -> void:
	fuse = -1.0
	charged = false
	_lamp.enabled = false
	Fx.popup(self, global_position + Vector2(0, -40), "DISCHARGE!", RIFT3)
	Lightning.strike(self, global_position)
	queue_redraw()

func rearm() -> void:
	fuse = -1.0
	charged = true
	_lamp.enabled = true
	queue_redraw()

var _hum: AudioStreamPlayer2D
var humming := true   # (The player's own `playing` lags while a stopped sound fades out.)

func _process(delta: float) -> void:
	_t += delta
	if fuse >= 0.0:
		fuse -= delta
		_lamp.energy = 1.2 + randf() * 1.2
		if fuse <= 0.0:
			_discharge()
	if _hum != null and humming != charged:
		humming = charged
		if charged:
			_hum.play(randf() * 2.0)
		else:
			_hum.stop()
	if charged and fuse < 0.0:
		_lamp.energy = 0.6 + sin(_t * 9.0) * 0.12 + (0.4 if randf() < 0.02 else 0.0)
	queue_redraw()

func _draw() -> void:
	# Overloading: a warning ring closing in on the moment it goes, and wild arcs.
	if fuse >= 0.0:
		var k := 1.0 - fuse / FUSE
		draw_arc(Vector2.ZERO, WARN_RADIUS, 0.0, TAU, 48, Color(RIFT3, 0.35 + 0.45 * k), 2.0 + 3.0 * k)
		draw_circle(Vector2.ZERO, WARN_RADIUS * k, Color(RIFT3, 0.08))
		for j in 5:
			var a := randf() * TAU
			var r := randf_range(10.0, 26.0)
			draw_polyline(PackedVector2Array([Vector2(0, -20), Vector2(cos(a) * r * 0.5, -20 + sin(a) * r * 0.5) + Vector2(randf_range(-3, 3), randf_range(-3, 3)), Vector2(cos(a) * r, -20 + sin(a) * r)]), Color(RIFT3, 0.9), 1.5)
	# Iron foot, a glass column, copper windings.
	draw_set_transform(Vector2(0, 3), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, 13.0, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(-10, -3, 20, 6), Color(0.3, 0.31, 0.34))
	var glass := RIFT2 if charged else Color(0.16, 0.22, 0.21)
	draw_rect(Rect2(-5, -28, 10, 26), glass.darkened(0.2))
	draw_rect(Rect2(-3, -27, 3, 24), glass.lightened(0.25) if charged else glass)
	for i in 4:
		draw_line(Vector2(-6, -24 + i * 6), Vector2(6, -22 + i * 6), Color(0.72, 0.45, 0.25), 2.0)
	draw_rect(Rect2(-7, -31, 14, 4), Color(0.4, 0.41, 0.45))
	if charged:
		for k in 2:
			var a := _t * 5.0 + k * PI
			var p0 := Vector2(0, -32)
			var p1 := p0 + Vector2(cos(a) * 6.0, -5.0 + sin(a * 2.0) * 2.0)
			var p2 := p1 + Vector2(cos(a + 1.0) * 5.0, -4.0)
			draw_polyline(PackedVector2Array([p0, p1, p2]), Color(RIFT3, 0.8), 1.2)

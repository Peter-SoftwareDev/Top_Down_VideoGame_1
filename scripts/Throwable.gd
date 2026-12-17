extends Node2D
## A thrown jar of wasps, bucket of grease, fire pot, Rift shard or rimeglass: lobbed over heads
## to where you aimed, then it bursts into a swarm (WaspCloud), a slick (Grease), a pool of
## burning pitch (FireField), a lightning strike (Lightning) or a circle of ice (IceField),
## freezing solid whoever's caught in the splash (you included).

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const WaspCloud = preload("res://scripts/WaspCloud.gd")
const Grease = preload("res://scripts/Grease.gd")
const Lightning = preload("res://scripts/Lightning.gd")
const IceField = preload("res://scripts/IceField.gd")
const RIME_SPRITE := "res://assets/art/items/rimeglass.png"

const SPEED := 520.0

var kind := "wasps"
var stats := {}
var start := Vector2.ZERO
var target := Vector2.ZERO
var flight_time := 0.1
var t := 0.0

func setup(from: Vector2, to: Vector2) -> void:
	start = from
	target = to
	position = from
	flight_time = maxf(from.distance_to(to) / SPEED, 0.1)

func _ready() -> void:
	z_index = 6

func _physics_process(delta: float) -> void:
	t += delta
	var k := minf(t / flight_time, 1.0)
	position = start.lerp(target, k)
	rotation += delta * 9.0
	queue_redraw()
	if k >= 1.0:
		_burst()

func _burst() -> void:
	if kind == "firepot":
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null:
			field.ignite_area(global_position, stats.get("radius", 60.0), field.FUEL.pitch)
			field._expose()
		Fx.popup(self, global_position + Vector2(0, -20), "FWOOSH!", Color(1.0, 0.6, 0.2))
		Sfx.play(self, "jar_smash", Vector2.INF, -3.0)
		Sfx.play(self, "whoomph", Vector2.INF, -2.0)
		Fx.noise(self, global_position, 200.0)
		queue_free()
		return
	if kind == "riftshard":
		Sfx.play(self, "jar_smash", Vector2.INF, -4.0, 1.5)
		Lightning.strike(self, global_position)
		queue_free()
		return
	if kind == "rimeglass":
		_freeze_burst()
		queue_free()
		return
	var fx: Node2D
	if kind == "wasps":
		var c := WaspCloud.new()
		c.radius = stats.get("radius", 85.0)
		c.confuse = stats.get("confuse", 5.0)
		fx = c
		Fx.popup(self, global_position + Vector2(0, -20), "SMASH!", Color(1.0, 0.85, 0.3))
		Sfx.play(self, "jar_smash")
	else:
		var g := Grease.new()
		g.radius = stats.get("radius", 80.0)
		g.life = stats.get("life", 15.0)
		fx = g
		Fx.popup(self, global_position + Vector2(0, -20), "SPLOSH", Color(0.85, 0.8, 0.5))
		Sfx.play(self, "splat")
	fx.position = global_position
	get_parent().add_child(fx)
	Fx.noise(self, global_position, 160.0)
	queue_free()

## Rimeglass: a circle of ice, and everyone in the splash frozen solid.
func _freeze_burst() -> void:
	var at := global_position
	var r: float = stats.get("radius", 90.0)
	var splash: float = stats.get("splash", 60.0)
	var t: float = stats.get("freeze", 3.0)
	IceField.ensure(self).add_patch(at, r)
	# It drinks the heat: fires in the circle go out, and nothing new freezes over them.
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null and field.has_method("douse"):
		field.douse(at, r)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying() and e.global_position.distance_to(at) <= splash + float(e.radius) and e.has_method("freeze"):
			e.freeze(t)
	for p in get_tree().get_nodes_in_group("player"):
		if p.global_position.distance_to(at) <= splash + 12.0 and p.has_method("freeze"):
			p.freeze(t)
	var fx_script: Script = load("res://scripts/Fx.gd")
	var fx_names: Array = fx_script.get_script_method_list().map(func(m: Dictionary) -> String: return m.name)
	if fx_names.has("frost_burst"):
		fx_script.call("frost_burst", self, at, r)   # The art's burst.
	else:
		Fx.ring(self, at, r, Color(0.85, 0.95, 1.0, 0.95))
		Fx.ring(self, at, splash, Color(1.0, 1.0, 1.0, 0.9))
	Fx.popup(self, at + Vector2(0, -20), "FREEZE!", Color(0.8, 0.92, 1.0))
	Sfx.play(self, "jar_smash", Vector2.INF, -3.0, 1.8)
	Sfx.play(self, "steam_hiss", Vector2.INF, -6.0, 0.6)
	Fx.noise(self, at, 160.0)

func _draw() -> void:
	var k := clampf(t / flight_time, 0.0, 1.0)
	var h := sin(k * PI) * 26.0
	draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
	draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2(0, -h), 0.0, Vector2.ONE)
	if kind == "firepot":
		draw_circle(Vector2.ZERO, 5.0, Color(0.55, 0.3, 0.18))
		draw_circle(Vector2(0, -6), 2.5 + randf(), Color(1.0, 0.6, 0.2))
	elif kind == "riftshard":
		draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(4, 0), Vector2(0, 6), Vector2(-4, 0)]), Color(0.56, 0.88, 0.78))
	elif kind == "rimeglass":
		if ResourceLoader.exists(RIME_SPRITE):
			load("res://scripts/Thrown.gd").draw_thing(self, "rimeglass", Vector2.ZERO, 0.0)   # The art's stone.
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(4, 0), Vector2(0, 6), Vector2(-4, 0)]), Color(0.78, 0.9, 1.0))
			draw_line(Vector2(0, -5), Vector2(0, 4), Color(1, 1, 1), 1.0)
	elif kind == "wasps":
		draw_circle(Vector2.ZERO, 5.0, Color(0.75, 0.6, 0.3, 0.9))
		draw_rect(Rect2(-3, -7, 6, 2), Color(0.5, 0.4, 0.3))
	else:
		draw_rect(Rect2(-5, -5, 10, 10), Color(0.42, 0.34, 0.22))
		draw_rect(Rect2(-4, -4, 8, 3), Color(0.7, 0.66, 0.4))

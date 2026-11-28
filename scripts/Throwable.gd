extends Node2D
## A thrown jar of wasps or bucket of grease: lobbed over heads to where you aimed,
## then it bursts into a swarm (WaspCloud) or a slick (Grease).

const Fx = preload("res://scripts/Fx.gd")
const WaspCloud = preload("res://scripts/WaspCloud.gd")
const Grease = preload("res://scripts/Grease.gd")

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
	var fx: Node2D
	if kind == "wasps":
		var c := WaspCloud.new()
		c.radius = stats.get("radius", 85.0)
		c.confuse = stats.get("confuse", 5.0)
		fx = c
		Fx.popup(self, global_position + Vector2(0, -20), "SMASH!", Color(1.0, 0.85, 0.3))
	else:
		var g := Grease.new()
		g.radius = stats.get("radius", 80.0)
		g.life = stats.get("life", 15.0)
		fx = g
		Fx.popup(self, global_position + Vector2(0, -20), "SPLOSH", Color(0.85, 0.8, 0.5))
	fx.position = global_position
	get_parent().add_child(fx)
	Fx.noise(self, global_position, 160.0)
	queue_free()

func _draw() -> void:
	var k := clampf(t / flight_time, 0.0, 1.0)
	var h := sin(k * PI) * 26.0
	draw_set_transform(Vector2.ZERO, -rotation, Vector2.ONE)
	draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2(0, -h), 0.0, Vector2.ONE)
	if kind == "wasps":
		draw_circle(Vector2.ZERO, 5.0, Color(0.75, 0.6, 0.3, 0.9))
		draw_rect(Rect2(-3, -7, 6, 2), Color(0.5, 0.4, 0.3))
	else:
		draw_rect(Rect2(-5, -5, 10, 10), Color(0.42, 0.34, 0.22))
		draw_rect(Rect2(-4, -4, 8, 3), Color(0.7, 0.66, 0.4))

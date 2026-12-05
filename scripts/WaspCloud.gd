extends Node2D
## An angry swarm from a smashed jar. Guards caught in it are stung into a frenzy:
## for a while they attack whoever is nearest, including each other (friendly fire).

const Sfx = preload("res://scripts/Sfx.gd")

var radius := 85.0
var confuse := 5.0
var life := 2.5
var _t := 0.0
var _stung: Array = []

var _buzz: AudioStreamPlayer2D

func _ready() -> void:
	z_index = 40
	_buzz = Sfx.loop(self, "wasps", -2.0)

func _physics_process(delta: float) -> void:
	_t += delta
	for e in get_tree().get_nodes_in_group("enemy"):
		if _stung.has(e) or e.is_dying() or not e.has_method("confuse"):
			continue
		if e.global_position.distance_to(global_position) <= radius:
			_stung.append(e)
			e.confuse(confuse)
	queue_redraw()
	if _buzz != null:
		_buzz.volume_db = -2.0 + linear_to_db(clampf((life - _t) / 0.8, 0.01, 1.0))
	if _t >= life:
		queue_free()

func _draw() -> void:
	var fade := clampf((life - _t) / 0.6, 0.0, 1.0)
	var spread := radius * minf(_t / 0.25, 1.0)
	for i in 34:
		var a := i * 2.399 + _t * (3.0 + (i % 5))
		var r := spread * fmod(i * 0.137 + _t * 0.6, 1.0)
		draw_circle(Vector2.from_angle(a) * r, 1.6, Color(0.95, 0.8, 0.15, 0.9 * fade))
		draw_circle(Vector2.from_angle(a) * r + Vector2(1.2, 0), 0.9, Color(0.1, 0.08, 0.02, 0.9 * fade))

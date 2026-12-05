extends Node2D
## Steam: what you get when fire meets water (coals in a puddle, a fire pot on the cistern,
## a burning guard diving in) or when you kick open a steam valve.
##
## A thick white cloud. Nobody sees into it or out of it: guards inside are blinded (they cough,
## stumble and lose track of you), and guards outside can't see you through it. It puts out
## fire under it. It thins out and drifts away after a few seconds.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

var radius := 40.0
var life := 6.0
var _t := 0.0
var _max_radius := 0.0
var _puffs: Array = []   # [offset, size, speed, phase]

func _ready() -> void:
	add_to_group("steam")
	z_index = 30   # Over the people in it.
	_max_radius = radius
	_make_puffs()
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.douse(global_position, radius * 0.8)
	Fx.popup(self, global_position + Vector2(0, -radius * 0.5), "HSSSS", Color(0.85, 0.9, 0.95))
	Sfx.play(self, "steam_hiss", Vector2.INF, -3.0)

func _make_puffs() -> void:
	_puffs.clear()
	var n := clampi(int(radius / 5.0), 6, 30)
	for i in n:
		var a := randf() * TAU
		var r := sqrt(randf()) * radius * 0.75
		_puffs.append([Vector2.from_angle(a) * r, randf_range(0.35, 0.6) * radius, randf_range(4.0, 12.0), randf() * TAU])

## More steam into the same cloud: it grows and lasts longer.
func feed(amount: float) -> void:
	radius = minf(maxf(radius, sqrt(radius * radius + amount * amount)), 160.0)
	_max_radius = radius
	life = maxf(life, _t + 5.0)
	_make_puffs()

func contains(p: Vector2) -> bool:
	return thickness() > 0.25 and p.distance_to(global_position) <= current_radius()

## The cloud spreads out as it thins.
func current_radius() -> float:
	return _max_radius * (0.7 + 0.5 * minf(_t / life, 1.0))

## 1 when fresh and thick, 0 when gone.
func thickness() -> float:
	return clampf(minf(_t / 0.3, (life - _t) / 2.0), 0.0, 1.0)

func _physics_process(delta: float) -> void:
	_t += delta
	position += Vector2(4.0, -6.0) * delta   # A slow drift upwards and away.
	queue_redraw()
	if _t >= life:
		queue_free()

func _draw() -> void:
	var k := thickness()
	var grow := current_radius() / _max_radius
	for p in _puffs:
		var off: Vector2 = p[0] * grow + Vector2(sin(_t * 0.7 + p[3]) * p[2], cos(_t * 0.5 + p[3]) * p[2] * 0.6)
		draw_circle(off, p[1] * grow, Color(0.82, 0.85, 0.88, 0.16 * k))
		draw_circle(off + Vector2(-p[1] * 0.2, -p[1] * 0.2) * grow, p[1] * 0.6 * grow, Color(0.95, 0.96, 0.98, 0.14 * k))

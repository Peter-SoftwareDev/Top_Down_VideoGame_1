extends Node2D
## A steam valve on a Foundry pipe. Kick the wheel and it blasts a jet of scalding steam out
## along `vent` for a few seconds: anyone in the jet is scalded (1 wound) and shoved hard
## along it, burning people are put out, and it leaves a cloud that blinds guards.
## It's spent until the next wave.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const SteamCloud = preload("res://scripts/SteamCloud.gd")

const JET_TIME := 2.6
const JET_LENGTH := 170.0
const JET_HALF_ANGLE := 16.0
const SCALD_EVERY := 0.45
const PUSH := 300.0

## Which way the jet blows (out of the wall).
@export var vent: Vector2 = Vector2.DOWN

var charged := true
var radius := 12.0   # For the player's kick (Player._in_arc).
var _jet := 0.0
var _scald_t := 0.0
var _hit_this_tick: Array = []
var _t := 0.0
var sfx_loop: Node = null

func _ready() -> void:
	add_to_group("kickable")
	add_to_group("steam_valve")
	z_index = 5   # The jet blows over people's heads.
	vent = vent.normalized()

func kicked(_dir: Vector2, _by: Node = null) -> bool:
	if not charged:
		Fx.popup(self, global_position + Vector2(0, -26), "empty", Color(0.6, 0.65, 0.65))
		Sfx.play(self, "valve", Vector2.INF, -6.0)
		return false
	charged = false
	_jet = JET_TIME
	_scald_t = 0.0
	Fx.popup(self, global_position + Vector2(0, -28), "FSSSSHH!", Color(0.9, 0.93, 0.97))
	Sfx.play(self, "valve")
	Sfx.play(self, "steam_jet")
	Fx.noise(self, global_position, 260.0)
	Fx.shake(self, 3.0)
	return true

func rearm() -> void:
	charged = true
	queue_redraw()

func jetting() -> bool:
	return _jet > 0.0

## Is `p` inside the jet?
func in_jet(p: Vector2) -> bool:
	if _jet <= 0.0:
		return false
	var to := p - global_position
	var l := to.length()
	return l <= JET_LENGTH and (l < 14.0 or absf(vent.angle_to(to)) <= deg_to_rad(JET_HALF_ANGLE + 8.0))

func _physics_process(delta: float) -> void:
	_t += delta
	if _jet > 0.0:
		_jet -= delta
		_scald_t -= delta
		if _scald_t <= 0.0:
			_scald_t = SCALD_EVERY
			_scald()
		if _jet <= 0.0:
			var cloud := SteamCloud.new()
			cloud.radius = 70.0
			cloud.position = global_position + vent * JET_LENGTH * 0.6
			get_parent().add_child(cloud)
	queue_redraw()

func _scald() -> void:
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		for i in 6:
			field.douse(global_position + vent * (20.0 + i * 28.0), 24.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying() or not in_jet(e.global_position):
			continue
		if e.burn_time > 0.0:
			e.extinguish_fire()
		if e.has_method("scald"):
			e.scald(vent)
		else:
			e.take_damage(1, "steam", false)
			if not e.is_dying():
				e.apply_knockback(vent * PUSH, 0.6)
	for p in get_tree().get_nodes_in_group("player"):
		if p.is_dead or not in_jet(p.global_position) or p.dodge_time > 0.0:
			continue
		if p.burn_time > 0.0:
			p.extinguish_fire("steamed out")
		p.scald(vent * PUSH)

func _draw() -> void:
	# A pipe stub out of the wall, a flange, and a red wheel valve.
	var side := vent.orthogonal()
	var base := -vent * 8.0
	draw_line(base - vent * 6.0, base + vent * 8.0, Color(0.32, 0.33, 0.36), 9.0)
	draw_line(base + vent * 8.0 - side * 6.0, base + vent * 8.0 + side * 6.0, Color(0.45, 0.46, 0.5), 3.0)
	var wheel := base + vent * 2.0 + side * 0.0
	draw_arc(wheel, 7.0, 0.0, TAU, 16, Color(0.62, 0.18, 0.14) if charged else Color(0.35, 0.2, 0.18), 2.5)
	for k in 3:
		var a := k * TAU / 3.0 + (_t * 6.0 if _jet > 0.0 else 0.0)
		draw_line(wheel, wheel + Vector2.from_angle(a) * 7.0, Color(0.55, 0.16, 0.12), 1.5)
	if charged:
		# A wisp leaking from the joint.
		var w := fmod(_t * 0.6, 1.0)
		draw_circle(base + vent * (10.0 + w * 14.0) + side * sin(_t * 3.0) * 3.0, 3.0 + w * 4.0, Color(0.9, 0.92, 0.95, 0.25 * (1.0 - w)))
	if _jet > 0.0:
		var k := clampf(_jet / 0.4, 0.0, 1.0) * clampf((JET_TIME - _jet) / 0.15, 0.0, 1.0)
		for i in 22:
			var u := fmod(i * 0.137 + _t * 2.6, 1.0)
			var d := 10.0 + u * JET_LENGTH
			var spread := tan(deg_to_rad(JET_HALF_ANGLE)) * d
			var p := vent * d + side * sin(i * 12.9898 + _t * 5.0) * spread * 0.8
			draw_circle(p, 4.0 + u * 16.0, Color(0.92, 0.94, 0.97, 0.35 * (1.0 - u * 0.7) * k))

extends Area2D
## Thrown stun rock: non-lethal. Knocks a guard (or a crate) back and stuns it.
## Wherever it lands it makes a noise that draws unaware guards to investigate,
## and it can be picked up again (unless it fell into a pit or water).

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

const SPEED := 620.0
const KNOCK := 520.0
const STUN := 1.6
const NOISE_RADIUS := 240.0
const HIT_NOISE_RADIUS := 140.0

var start := Vector2.ZERO
var target := Vector2.ZERO
var dir := Vector2.RIGHT
var flight_time := 0.1
var t := 0.0
var done := false
## Sling stones: tuned by the sling's level. Thrown rocks use the defaults.
var knock := KNOCK
var stun := STUN
var damage := 0
## Sling: footing each stone knocks off (Enemy.gd), and whether it breaks a wind-up.
var foot := 0.0
var interrupts := false
var drops := true
var weapon_id := ""

func setup(from: Vector2, to: Vector2) -> void:
	start = from
	target = to
	position = from
	if to != from:
		dir = (to - from).normalized()
	flight_time = maxf(from.distance_to(to) / SPEED, 0.08)

func _ready() -> void:
	collision_layer = 0
	collision_mask = L.PROJECTILE_MASK | L.TORCH
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 5.0
	cs.shape = c
	add_child(cs)
	z_index = 5
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	if done:
		return
	t += delta
	var k := minf(t / flight_time, 1.0)
	position = start.lerp(target, k)
	queue_redraw()
	if k >= 1.0:
		_land(NOISE_RADIUS, global_position)

func _on_area_entered(area: Area2D) -> void:
	_hit_torch(area.get_parent())

## Returns true if `torch` was a lit torch or brazier and the rock put it out.
func _hit_torch(torch: Node) -> bool:
	if not done and torch != null and torch.has_method("shot"):
		torch.shot(self)   # A Rift coil: the hit sets it off.
		_land(HIT_NOISE_RADIUS, global_position - dir * 18.0)
		return true
	if done or torch == null or not torch.has_method("extinguish") or not torch.lit:
		return false
	if torch.get("brazier") == true:
		return false   # Over the brazier's bowl: it's waist-high.
	torch.extinguish()
	_land(HIT_NOISE_RADIUS, global_position - dir * 18.0)
	return true

func _on_body_entered(body: Node) -> void:
	if done:
		return
	if _hit_torch(body.get_parent()):   # A brazier's solid base.
		return
	if body.has_method("apply_knockback"):
		if body.is_dying():
			return
		if body.is_in_group("enemy") and weapon_id != "" and "last_weapon" in body:
			body.last_weapon = weapon_id
		if damage > 0 and body.is_in_group("enemy"):
			body.take_damage(damage, "bolt", false)
			if body.is_dying():
				_land(HIT_NOISE_RADIUS, global_position)
				return
		if interrupts and body.has_method("interrupt"):
			body.interrupt(dir)
		body.apply_knockback(dir * knock, stun)
		if foot > 0.0 and body.has_method("unsettle") and not body.is_dying():
			body.unsettle(foot, dir)
		Sfx.play(body, "hit_blunt" if body.is_in_group("enemy") else "crate_hit", Vector2.INF, -2.0)
		if body.is_in_group("enemy"):
			Fx.popup(body, body.global_position + Vector2(0, -28), "STUNNED", Color(0.7, 0.75, 1.0))
			Fx.hitstop(self, 0.06, 0.05)
		_land(HIT_NOISE_RADIUS, global_position - dir * 20.0)
	else:
		_land(NOISE_RADIUS, global_position - dir * 18.0)

func _land(radius: float, rest_at: Vector2) -> void:
	done = true
	Sfx.play(self, "rock_hit", Vector2.INF, -2.0)
	Fx.noise(self, global_position, radius)
	if drops:
		Fx.drop(self, rest_at, "rock")
	queue_free()

func _draw() -> void:
	var k := clampf(t / flight_time, 0.0, 1.0)
	var h := sin(k * PI) * 18.0
	draw_circle(Vector2.ZERO, 4.0, Color(0, 0, 0, 0.35))
	draw_circle(Vector2(0, -h), 5.0, Color(0.62, 0.6, 0.56))

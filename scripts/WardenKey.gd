extends Area2D
## The Warden's key: the stealth run's objective. Getting caught returns it here.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const PickupMarker = preload("res://scripts/fx/PickupMarker.gd")

var home := Vector2.ZERO
var taken := false
var _cooldown := 0.0
var _t := 0.0

var kind: String:
	get: return "key"

func _ready() -> void:
	home = global_position
	collision_layer = 0
	collision_mask = L.PLAYER
	monitorable = false
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 14.0
	cs.shape = c
	add_child(cs)
	add_to_group("warden_key")
	add_to_group("pickup")
	_add_marker.call_deferred()

func _add_marker() -> void:
	var m := PickupMarker.new()
	m.target = self
	m.kind = "key"
	var layer := get_tree().get_first_node_in_group("fx_layer")
	(layer if layer != null else get_parent()).add_child(m)

func _physics_process(delta: float) -> void:
	_t += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	queue_redraw()
	if taken or _cooldown > 0.0:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and not body.is_dead:
			taken = true
			body.has_key = true
			visible = false
			Fx.popup(body, body.global_position + Vector2(0, -44), "THE WARDEN'S KEY", Color(1.0, 0.85, 0.4))
			return

## Back where it was (when the player is caught).
func reset() -> void:
	taken = false
	visible = true
	global_position = home
	_cooldown = 0.5   # Don't snatch it straight back before the physics catches up.

func _draw() -> void:
	var glow := 0.4 + sin(_t * 3.0) * 0.2
	draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 20, Color(1.0, 0.85, 0.4, glow), 1.5)
	draw_arc(Vector2(-4, 0), 4.0, 0.0, TAU, 12, Color(0.95, 0.75, 0.3), 2.0)    # bow
	draw_line(Vector2(0, 0), Vector2(8, 0), Color(0.95, 0.75, 0.3), 2.0)        # shaft
	draw_line(Vector2(6, 0), Vector2(6, 3), Color(0.95, 0.75, 0.3), 2.0)        # bit
	draw_line(Vector2(8, 0), Vector2(8, 3), Color(0.95, 0.75, 0.3), 2.0)

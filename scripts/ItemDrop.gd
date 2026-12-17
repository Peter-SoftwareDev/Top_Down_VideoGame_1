extends Area2D
## A throwable the crowd has tossed into the ring (the Arena's "gifts from the stands").
## It sails in from the stands, lands, and is yours if you walk over it (and have room).

const L = preload("res://scripts/Layers.gd")
const Arsenal = preload("res://scripts/Arsenal.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

const FLIGHT := 1.1

## Which throwable: "wasps", "grease", "firepot", "riftshard", "frostglass".
var item := "grease"
## For the HUD's off-screen arrows (they point you to anything lying in the "pickup" group).
var kind := "gift"
## Where it was thrown from (world); it lands where the node is placed.
var thrown_from := Vector2.INF

var _land := Vector2.ZERO
var _t := 0.0
var _landed := false

func _ready() -> void:
	collision_layer = 0
	collision_mask = L.PLAYER
	monitorable = false
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 16.0
	cs.shape = c
	add_child(cs)
	add_to_group("pickup")
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED   # Easy to spot in a dark ring.
	material = mat
	_land = global_position
	if thrown_from == Vector2.INF:
		thrown_from = _land + Vector2(0, -260)
	global_position = thrown_from
	monitoring = false

func _physics_process(delta: float) -> void:
	_t += delta
	if not _landed:
		var k := minf(_t / FLIGHT, 1.0)
		global_position = thrown_from.lerp(_land, k)
		if k >= 1.0:
			_landed = true
			monitoring = true
			Sfx.play(self, "gear", Vector2.INF, -4.0)
			Fx.ring(self, _land, 18.0, Color(1.0, 0.85, 0.5, 0.8))
	else:
		for body in get_overlapping_bodies():
			if body.has_method("give_weapon") and body.give_weapon(item, false):
				Fx.popup(self, global_position + Vector2(0, -30), "+1 " + Arsenal.WEAPONS[item].name, Color(1.0, 0.85, 0.5))
				Sfx.play(self, "equip", Vector2.INF, -4.0)
				queue_free()
				return
	queue_redraw()

func _draw() -> void:
	# In flight it arcs up over the ring; its shadow runs along the floor below.
	var k := minf(_t / FLIGHT, 1.0)
	var lift := 0.0 if _landed else sin(k * PI) * 90.0
	if not _landed:
		draw_circle(_land - global_position, 7.0, Color(0, 0, 0, 0.35 * k))
	var at := Vector2(0, -lift)
	if _landed:
		var glow := 0.35 + sin(_t * 4.0) * 0.15
		draw_arc(Vector2.ZERO, 13.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.5, glow), 2.0)
	var col: Color = {"wasps": Color(0.85, 0.7, 0.3), "grease": Color(0.45, 0.4, 0.3),
		"firepot": Color(0.85, 0.4, 0.2), "riftshard": Color(0.5, 0.9, 0.8), "frostglass": Color(0.8, 0.92, 1.0)}.get(item, Color.WHITE)
	draw_circle(at, 8.0, Color(0.08, 0.06, 0.08, 0.9))
	draw_circle(at, 7.0, col.darkened(0.35))
	draw_circle(at + Vector2(-1.5, -1.5), 4.5, col)
	draw_circle(at + Vector2(-2.5, -3), 1.5, col.lightened(0.5))

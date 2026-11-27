extends Area2D
## Crossbow bolt: fast, lethal, small knockback. Flies over pits and water.
## Bolts can be picked up again: from the floor where they stop, or from a guard's
## body. Some snap when they hit stone.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")

const BREAK_CHANCE := 0.2

var direction := Vector2.RIGHT
var damage := 2
var speed := 950.0
var knock := 160.0
var life := 1.2
var done := false
## Fired by an enemy: hurts the player, and any guard it hits by mistake.
var hostile := false
var shooter: Node

func _ready() -> void:
	collision_layer = 0
	collision_mask = L.PROJECTILE_MASK | L.TORCH | (L.PLAYER if hostile else 0)
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 4.0
	cs.shape = c
	add_child(cs)
	rotation = direction.angle()
	z_index = 5
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	life -= delta
	if life <= 0.0 and not done:
		done = true
		Fx.drop(self, global_position, "bolt")
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	_hit_torch(area.get_parent())

## Returns true if `torch` was a lit torch or brazier and the bolt put it out.
func _hit_torch(torch: Node) -> bool:
	if done or torch == null or not torch.has_method("extinguish") or not torch.lit:
		return false
	done = true
	torch.extinguish()
	Fx.drop(self, global_position - direction * 22.0, "bolt")
	queue_free()
	return true

func _on_body_entered(body: Node) -> void:
	if done:
		return
	if _hit_torch(body.get_parent()):   # A brazier's solid base.
		return
	if body == shooter:
		return
	if hostile and body.is_in_group("player"):
		done = true
		body.take_damage(damage, global_position - direction * 20.0, 260.0)
		queue_free()
		return
	if hostile and body.is_in_group("enemy"):
		if body.is_dying():
			return
		done = true
		body.take_damage(damage, "friendly", false)
		body.apply_knockback(direction * knock, 0.0)
		Fx.popup(body, body.global_position + Vector2(0, -34), "FRIENDLY FIRE", Color(1.0, 0.7, 0.4))
		queue_free()
		return
	if body.is_in_group("enemy"):
		if body.is_dying():
			return
		done = true
		body.embedded_bolts += 1
		body.take_damage(damage, "bolt")
		body.apply_knockback(direction * knock, 0.0)
		Fx.hitstop(self, 0.05, 0.05)
	elif body.is_in_group("crate"):
		done = true
		body.take_damage(1, "bolt")
		Fx.drop(self, global_position - direction * 18.0, "bolt")
	else:
		done = true
		Fx.ring(self, global_position, 8.0, Color(0.8, 0.7, 0.5))
		if randf() >= BREAK_CHANCE:
			Fx.drop(self, global_position - direction * 22.0, "bolt")
		else:
			Fx.popup(self, global_position + Vector2(0, -14), "snap", Color(0.7, 0.65, 0.6))
	queue_free()

func _draw() -> void:
	var c := Color(0.8, 0.65, 0.45)
	draw_line(Vector2(-12, 0), Vector2(6, 0), c, 2.0)
	draw_primitive(PackedVector2Array([Vector2(10, 0), Vector2(4, -3), Vector2(4, 3)]), PackedColorArray([c, c, c]), PackedVector2Array())

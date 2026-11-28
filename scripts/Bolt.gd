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
## Punches through this many more guards before stopping.
var pierce := 0
## Which of the player's weapons fired it (for mastery), and whether it's an arrow.
var weapon_id := ""
var arrow := false
## What a kill by this bolt counts as ("friendly" once a skillet swats it back).
var cause := "bolt"
var _hit: Array = []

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
	add_to_group("bolt")
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)

func _physics_process(delta: float) -> void:
	position += direction * speed * delta
	life -= delta
	if life <= 0.0 and not done:
		done = true
		Fx.drop(self, global_position, "bolt")
		queue_free()

## Batted back by a skillet: now it's the player's bolt, flying at whoever shot it.
func reflect(new_dir: Vector2, mult: int = 1) -> void:
	direction = new_dir
	rotation = direction.angle()
	hostile = false
	damage *= mult
	cause = "friendly"
	weapon_id = "skillet"
	life = 1.2
	set_deferred("collision_mask", L.PROJECTILE_MASK | L.TORCH)
	speed *= 1.15
	shooter = null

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
		if body.is_dying() or _hit.has(body):
			return
		_hit.append(body)
		if weapon_id != "" and "last_weapon" in body:
			body.last_weapon = weapon_id
		body.take_damage(damage, cause)
		body.apply_knockback(direction * knock, 0.0)
		Fx.hitstop(self, 0.05, 0.05)
		if pierce > 0:
			pierce -= 1
			Fx.popup(body, body.global_position + Vector2(0, -40), "PIERCE", Color(1.0, 0.85, 0.6))
			return
		done = true
		body.embedded_bolts += 1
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
	if arrow:
		# Fletching on arrows.
		draw_line(Vector2(-12, 0), Vector2(-16, -3), Color(0.85, 0.85, 0.8), 1.5)
		draw_line(Vector2(-12, 0), Vector2(-16, 3), Color(0.85, 0.85, 0.8), 1.5)
	if cause == "friendly":
		c = Color(1.0, 0.85, 0.4)
	draw_line(Vector2(-12, 0), Vector2(6, 0), c, 2.0)
	draw_primitive(PackedVector2Array([Vector2(10, 0), Vector2(4, -3), Vector2(4, 3)]), PackedColorArray([c, c, c]), PackedVector2Array())

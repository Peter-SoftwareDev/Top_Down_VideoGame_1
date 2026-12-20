extends Area2D
## Crossbow bolt: fast, lethal, small knockback. Flies over pits and water.
## Bolts can be picked up again: from the floor where they stop, or from a guard's
## body. Some snap when they hit stone.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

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
## Shortbow: a man off his feet (off balance or stunned) takes this many times the damage.
var downed_mult := 1
var _hit: Array = []
## A fire arrow: sets alight whatever it hits, and where it lands. The player's shots catch
## fire passing through a torch or brazier's flame (instead of putting it out); theirs catch
## passing over a brazier (a wall torch they snuff, as before). Mind where you stand.
var flaming := false

func _field() -> Node:
	return get_tree().get_first_node_in_group("fire_field")

## Burn where the shot ends (a flaming bolt is used up: no pickup).
func _land_fire(at: Vector2) -> void:
	var f := _field()
	if f != null:
		f.ignite_at(at, f.FUEL.spark)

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
	if flaming:
		queue_redraw()
		for g in get_tree().get_nodes_in_group("grease"):
			if g.contains(global_position):
				g.ignite()
	if life <= 0.0 and not done:
		done = true
		if flaming:
			_land_fire(global_position)
		else:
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

func _catch_fire() -> void:
	if flaming:
		return
	flaming = true
	Fx.popup(self, global_position + Vector2(0, -14), "lit!", Color(1.0, 0.6, 0.25))
	Sfx.play(self, "ignite_small", Vector2.INF, -6.0)
	queue_redraw()

## Returns true if `torch` was a lit torch or brazier and the bolt put it out.
func _hit_torch(torch: Node) -> bool:
	if not done and torch != null and torch.has_method("shot"):
		torch.shot(self)   # A Rift coil: the hit sets it off.
		done = true
		Fx.drop(self, global_position - direction * 22.0, "bolt")
		queue_free()
		return true
	if done or torch == null or not torch.has_method("extinguish") or not torch.lit:
		return false
	if torch.get("brazier") == true and (hostile or weapon_id == ""):
		# Over the brazier's bowl (it's waist-high): it stays lit, and the shot catches.
		_catch_fire()
		return false
	if weapon_id != "" and not hostile:
		# The player's arrows and bolts fly through the flame and catch.
		_catch_fire()
		return true
	done = true
	torch.extinguish()
	Fx.drop(self, global_position - direction * 22.0, "bolt")
	queue_free()
	return true

func _on_body_entered(body: Node) -> void:
	if done:
		return
	if _hit_torch(body.get_parent()):   # A Rift coil's or torch's body.
		return
	if body == shooter:
		return
	if hostile and body.is_in_group("player"):
		done = true
		body.take_damage(damage, global_position - direction * 20.0, 260.0)
		if flaming and body.has_method("ignite"):
			body.ignite()
		queue_free()
		return
	if hostile and body.is_in_group("enemy"):
		if body.is_dying():
			return
		done = true
		body.take_damage(damage, "friendly", false)
		body.apply_knockback(direction * knock, 0.0)
		Fx.popup(body, body.global_position + Vector2(0, -34), "FRIENDLY FIRE", Color(1.0, 0.7, 0.4))
		Sfx.play(body, "hit_flesh")
		if flaming and body.has_method("ignite"):
			body.ignite()
		queue_free()
		return
	if body.is_in_group("enemy"):
		if body.is_dying() or _hit.has(body):
			return
		_hit.append(body)
		if weapon_id != "" and "last_weapon" in body:
			body.last_weapon = weapon_id
		var dmg := damage
		if downed_mult > 1 and ((body.has_method("off_balance") and body.off_balance()) or body.state == body.State.STUNNED):
			dmg *= downed_mult
			Fx.ring(body, body.global_position, 24.0, Color(1.0, 0.95, 0.45, 0.9))
		body.take_damage(dmg, cause)
		Sfx.play(body, "hit_flesh")
		body.apply_knockback(direction * knock, 0.0)
		if flaming and body.has_method("ignite"):
			body.ignite()
		Fx.hitstop(self, 0.05, 0.05)
		if pierce > 0:
			pierce -= 1
			Fx.popup(body, body.global_position + Vector2(0, -40), "PIERCE", Color(1.0, 0.85, 0.6))
			return
		done = true
		if not flaming:
			body.embedded_bolts += 1
	elif body.is_in_group("crate"):
		done = true
		body.take_damage(1, "bolt")
		Sfx.play(body, "crate_hit", global_position, -3.0)
		if flaming:
			body.ignite()
		else:
			Fx.drop(self, global_position - direction * 18.0, "bolt")
	elif flaming:
		done = true
		Sfx.play(self, "bolt_hit", Vector2.INF, -3.0)
		Sfx.play(self, "ignite_small", Vector2.INF, -4.0)
		_land_fire(global_position - direction * 14.0)
	else:
		done = true
		Fx.ring(self, global_position, 8.0, Color(0.8, 0.7, 0.5))
		Sfx.play(self, "bolt_hit")
		if randf() >= BREAK_CHANCE:
			Fx.drop(self, global_position - direction * 22.0, "bolt")
		else:
			Fx.popup(self, global_position + Vector2(0, -14), "snap", Color(0.7, 0.65, 0.6))
			Sfx.play(self, "bolt_snap")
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
	if flaming:
		var fl := 1.0 + sin(Time.get_ticks_msec() * 0.04) * 0.25
		draw_circle(Vector2(6, 0), 4.5 * fl, Color(1.0, 0.45, 0.12, 0.9))
		draw_circle(Vector2(7, 0), 2.2 * fl, Color(1.0, 0.95, 0.6))
		draw_line(Vector2(2, 0), Vector2(-10, 0), Color(1.0, 0.5, 0.15, 0.5), 3.0)
	draw_primitive(PackedVector2Array([Vector2(10, 0), Vector2(4, -3), Vector2(4, 3)]), PackedColorArray([c, c, c]), PackedVector2Array())

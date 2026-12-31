@tool
extends CharacterBody2D
## A heavy crate. Blocks sight, can be kicked or hit by a rock, and slides.
## A crate sliding fast crushes guards it hits; it breaks after two hard impacts
## (or two weapon hits), making a loud noise and spilling its contents.
## Crates burn: a crate on fire burns for a while, then collapses. Kick it while it burns and
## it leaves a trail of fire and sets alight whoever it hits.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

## What's inside. Spills out when the crate breaks.
@export_enum("nothing", "bolt", "rock") var contents: String = "nothing"
@export var contents_amount: int = 2

const HALF := 15.0
const RADIUS := 15.0
const WEIGHT := 0.85            # Crates slide a bit less far than guards.
const FRICTION := 1300.0
const STOP_SPEED := 30.0
const CRUSH_SPEED := 240.0      # Hitting a guard faster than this hurts it.
const HEAVY_CRUSH_SPEED := 420.0
const BREAK_SPEED := 300.0      # Impacts faster than this damage the crate.
const NOISE_RADIUS := 230.0

const BURN_TIME := 6.0
var burn_time := 0.0
var _burn_drip := 0.0
var durability := 2
var broken := false
var knock_velocity := Vector2.ZERO
var knock_hits: Array = []
var hit_flash := 0.0
var feet: Area2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("pushable")
	add_to_group("crate")
	motion_mode = MOTION_MODE_FLOATING
	collision_layer = L.PROP
	collision_mask = L.PROP_REST_MASK
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2.ONE * HALF * 2.0
	cs.shape = rect
	add_child(cs)
	feet = Area2D.new()
	feet.collision_layer = 0
	feet.collision_mask = L.HAZARD_ZONE
	feet.monitorable = false
	var fcs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 3.0
	fcs.shape = c
	feet.add_child(fcs)
	add_child(feet)

func is_dying() -> bool:
	return broken

func apply_knockback(impulse: Vector2, _stun: float, _impact: bool = false) -> void:
	if broken:
		return
	if knock_velocity.length() < STOP_SPEED:
		knock_hits.clear()
	knock_velocity = impulse * WEIGHT
	set_deferred("collision_mask", L.PROP_KNOCK_MASK)

func ignite() -> void:
	if broken or burn_time > 0.0:
		return
	burn_time = BURN_TIME
	Fx.popup(self, global_position + Vector2(0, -26), "ablaze", Color(1.0, 0.55, 0.2))
	Sfx.play(self, "catch_fire", Vector2.INF, -3.0)

func _burn(delta: float) -> void:
	burn_time -= delta
	_burn_drip -= delta
	var field := get_tree().get_first_node_in_group("fire_field")
	if _burn_drip <= 0.0 and field != null:
		_burn_drip = 0.1 if knock_velocity.length() > STOP_SPEED else 0.4
		field.ignite_at(global_position, field.FUEL.trail if knock_velocity.length() > STOP_SPEED else 1.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying() and e.global_position.distance_to(global_position) <= RADIUS + e.radius + 6.0:
			e.ignite()
	if burn_time <= 0.0:
		Fx.popup(self, global_position + Vector2(0, -24), "burnt through", Color(0.8, 0.5, 0.3))
		_break()

func take_damage(amount: int, _cause: String, _allow_sneak: bool = true) -> void:
	if broken:
		return
	hit_flash = 0.1
	durability -= amount
	if durability <= 0:
		_break()

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or broken:
		return
	hit_flash = maxf(hit_flash - delta, 0.0)
	if burn_time > 0.0:
		_burn(delta)
		if broken:
			return
	if knock_velocity.length() < STOP_SPEED:
		queue_redraw()
		return
	var speed_before := knock_velocity.length()
	velocity = knock_velocity
	move_and_slide()
	var impact := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var other = col.get_collider()
		if other is Node and other.has_method("apply_knockback"):
			if knock_hits.has(other) or other.is_dying():
				continue
			knock_hits.append(other)
			if other.is_in_group("enemy") and speed_before >= CRUSH_SPEED:
				other.take_damage(2 if speed_before >= HEAVY_CRUSH_SPEED else 1, "crush", false)
				Fx.popup(other, other.global_position + Vector2(0, -28), "CRUSH", Color(1.0, 0.55, 0.3))
				Fx.hitstop(self, 0.07, 0.05)
			other.apply_knockback(knock_velocity * 0.8, 0.5, true)
			if "knock_hits" in other:
				other.knock_hits.append(self)
			knock_velocity *= 0.3
			impact = true
		elif other is StaticBody2D and speed_before >= BREAK_SPEED:
			knock_velocity = knock_velocity.bounce(col.get_normal()) * 0.2
			Sfx.play(self, "crate_hit")
			impact = true
	if impact and speed_before >= BREAK_SPEED:
		take_damage(1, "impact")
		if broken:
			return
	if not impact:
		knock_velocity = velocity
	knock_velocity = knock_velocity.move_toward(Vector2.ZERO, FRICTION * delta)
	for area in feet.get_overlapping_areas():
		var hazard = area.get_parent()
		if hazard != null and hazard.is_in_group("hazard"):
			_sink(hazard.kill_cause())
			return
	if knock_velocity.length() < STOP_SPEED:
		knock_velocity = Vector2.ZERO
		set_deferred("collision_mask", L.PROP_REST_MASK)
		for h in get_tree().get_nodes_in_group("hazard"):
			if h.try_crumble(global_position, RADIUS):
				_sink("pit")
				return
	queue_redraw()

func _disable() -> void:
	broken = true
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	feet.set_deferred("monitoring", false)

func _sink(cause: String) -> void:
	_disable()
	if cause == "water":
		Sfx.play(self, "splash_small")
		Fx.ring(self, global_position, 30.0, Color(0.6, 0.8, 1.0, 0.9))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(0.2, 0.2), 0.5)
	tw.tween_property(self, "modulate", Color(0.2, 0.2, 0.3, 0.0), 0.5)
	tw.chain().tween_callback(queue_free)

func _break() -> void:
	_disable()
	Fx.popup(self, global_position + Vector2(0, -24), "CRASH", Color(0.9, 0.75, 0.5))
	Sfx.play(self, "crate_break")
	Fx.ring(self, global_position, 26.0, Color(0.75, 0.55, 0.35, 0.9))
	Fx.shake(self, 3.0)
	if contents != "nothing":
		Fx.drop(self, global_position, contents, contents_amount)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(1.4, 1.4), 0.25)
	tw.tween_property(self, "modulate", Color(1, 1, 1, 0), 0.25)
	tw.chain().tween_callback(queue_free)

func _draw() -> void:
	var r := Rect2(-Vector2.ONE * HALF, Vector2.ONE * HALF * 2.0)
	var flash := hit_flash > 0.0
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.35))   # cast shadow
	# The lid seen from above: three boards with dark gaps, held by a batten frame, iron at the corners.
	draw_rect(r, Color(0.12, 0.08, 0.05))
	var boards := 3
	var bh := (r.size.y - 4.0) / boards
	for i in boards:
		var b := Rect2(r.position + Vector2(2.0, 2.0 + i * bh), Vector2(r.size.x - 4.0, bh)).grow(-0.5)
		var k: float = [0.0, 0.6, 0.3][i]
		var wood := Color(0.34, 0.24, 0.15).lerp(Color(0.42, 0.3, 0.19), k)
		draw_rect(b, Color.WHITE if flash else wood)
		draw_rect(Rect2(b.position, Vector2(b.size.x, 1.0)), Color(0.5, 0.37, 0.24, 0.6))
		# Grain: a couple of darker streaks along each board.
		draw_line(b.position + Vector2(3, bh * 0.4), b.position + Vector2(b.size.x * 0.55, bh * 0.4), Color(0.24, 0.16, 0.1, 0.5), 1.0)
		draw_line(b.position + Vector2(b.size.x * 0.4, bh * 0.75), b.position + Vector2(b.size.x - 3, bh * 0.75), Color(0.24, 0.16, 0.1, 0.4), 1.0)
	var batten := Color(0.27, 0.18, 0.11) if not flash else Color(0.9, 0.9, 0.9)
	for e in [Rect2(r.position, Vector2(r.size.x, 3.0)), Rect2(Vector2(r.position.x, r.end.y - 3.0), Vector2(r.size.x, 3.0)), Rect2(r.position, Vector2(3.0, r.size.y)), Rect2(Vector2(r.end.x - 3.0, r.position.y), Vector2(3.0, r.size.y))]:
		draw_rect(e, batten)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 1.0)), Color(0.46, 0.34, 0.22))
	var iron := Color(0.2, 0.2, 0.22)
	for c in [r.position, Vector2(r.end.x - 5.0, r.position.y), Vector2(r.position.x, r.end.y - 5.0), r.end - Vector2(5, 5)]:
		draw_rect(Rect2(c, Vector2(5, 5)), iron)
		draw_rect(Rect2(c + Vector2(2, 2), Vector2(1, 1)), Color(0.45, 0.44, 0.46))   # rivet
	draw_rect(r, Color(0.07, 0.05, 0.03), false, 1.0)
	if durability < 2:
		draw_line(Vector2(-8, -12), Vector2(-2, 2), Color(0.12, 0.08, 0.05), 1.5)
	if contents != "nothing":
		draw_circle(Vector2.ZERO, 3.0, Color(1.0, 0.9, 0.6, 0.6))
	if burn_time > 0.0:
		var char_k := 1.0 - burn_time / BURN_TIME
		draw_rect(r, Color(0.05, 0.03, 0.02, 0.6 * char_k))
		var tt := Time.get_ticks_msec() * 0.001
		for k in 4:
			var x := -10.0 + k * 6.5
			var ph := tt * (9.0 + k) + k * 1.3
			var base := Vector2(x, -HALF + 4.0)
			var tip := base + Vector2(sin(ph * 0.7) * 3.0, -12.0 - 6.0 * sin(ph))
			draw_colored_polygon(PackedVector2Array([base + Vector2(-4, 0), tip, base + Vector2(4, 0)]), Color(1.0, 0.45, 0.1, 0.85))
			draw_colored_polygon(PackedVector2Array([base + Vector2(-2, 0), base.lerp(tip, 0.65), base + Vector2(2, 0)]), Color(1.0, 0.88, 0.4, 0.9))

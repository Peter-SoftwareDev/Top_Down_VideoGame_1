extends "res://scripts/Enemy.gd"
## FURNACE HAND: a foundry worker in a heavy leather apron, carrying a great bellows.
##
## Fireproof: he walks through fire and never catches. He fights at arm's length with the
## bellows: a GUST that shoves you back, snuffs out a lit arrow, and (his real danger) carries
## any fire in its path towards you and sets you alight. He doesn't start fires himself: keep
## the flames away from him, and he's just a strong wind. Up close he swings it like a club.

const GUST_RANGE := 175.0
const GUST_HALF_ANGLE := 28.0
const GUST_PUSH := 420.0
const GUST_COOLDOWN := 2.6
const GUST_WINDUP := 0.7

var gust_cd := 1.0
var _gusting := false
var _gust_fx := 0.0

func _ready() -> void:
	pay_weight = 1.6
	radius = 14.0
	walk_speed = 60.0
	chase_speed = 100.0
	fire_immune = true
	max_health = 4
	drops_blade = false
	super._ready()

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.sheet_path = SHEETS.get(weapon, SHEETS.hammer)
	return s

## A furnace hand carries a smith's hammer or a pair of tongs: one sheet each.
const SHEETS := {"hammer": "res://assets/art/chars/furnace_hand.png", "tongs": "res://assets/art/chars/furnace_hand_tongs.png"}

func _arm_sprite() -> void:
	if sprite == null:
		return
	var path: String = SHEETS.get(weapon, SHEETS.hammer)
	if sprite.sheet_path != path:
		sprite.sheet_path = path
		sprite.rebuild()

func ignite() -> void:
	pass   # Fireproof.

func _physics_process(delta: float) -> void:
	gust_cd = maxf(gust_cd - delta, 0.0)
	_gust_fx = maxf(_gust_fx - delta, 0.0)
	super._physics_process(delta)

func _choose_attack() -> bool:
	if not _player_alive():
		return false
	var dist := global_position.distance_to(player.global_position)
	if dist <= attack_range:
		_gusting = false
		return super._choose_attack()
	if gust_cd > 0.0 or dist > GUST_RANGE - 20.0 or not _line_clear(player.global_position, L.WORLD | L.LOW_WALL):
		return false
	_gusting = true
	velocity = Vector2.ZERO
	windup_duration = GUST_WINDUP
	_set_state(State.WINDUP)
	return true

## The gust shows its own cone; up close he swings like anyone.
func windup_tell() -> String:
	return "" if _gusting else tell

func _start_attack() -> void:
	if not _gusting:
		super._start_attack()
		return
	_gusting = false
	gust_cd = GUST_COOLDOWN
	_gust_fx = 0.35
	gust(facing)
	_set_state(State.RECOVER)

func in_gust(p: Vector2, dir: Vector2) -> bool:
	var to := p - global_position
	return to.length() <= GUST_RANGE and absf(dir.angle_to(to)) <= deg_to_rad(GUST_HALF_ANGLE)

## A blast of air along `dir`.
func gust(dir: Vector2) -> void:
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "WHOOSH", Color(0.85, 0.85, 0.8))
	Sfx.play(self, "gust")
	var field := get_tree().get_first_node_in_group("fire_field")
	var fanned := false
	if field != null:
		# Fire in the gust is carried along it: each burning cell lights the ones downwind.
		var carried := []
		for c in field.burning.keys():
			var cp: Vector2 = field.center_of(c)
			if in_gust(cp, dir):
				carried.append(cp)
		for cp in carried:
			for k in [1, 2, 3]:
				var to: Vector2 = cp + dir * field.CELL * k
				if global_position.distance_to(to) <= GUST_RANGE + 40.0:
					field.ignite_at(to, field.FUEL.trail * 1.5)
		fanned = not carried.is_empty()
	if _player_alive() and in_gust(player.global_position, dir) and player.dodge_time <= 0.0:
		player.hurt_velocity = dir * GUST_PUSH
		player.knocked = true
		player.collision_mask = L.PLAYER_KNOCK_MASK
		if player.arrow_lit > 0.0:
			player.arrow_lit = 0.0
			Fx.popup(player, player.global_position + Vector2(0, -40), "snuffed", Color(0.75, 0.75, 0.75))
		if fanned:
			player.ignite()
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self and not e.is_dying() and in_gust(e.global_position, dir):
			e.apply_knockback(dir * GUST_PUSH * 0.6, 0.2)
			if fanned:
				e.ignite()
	for s in get_tree().get_nodes_in_group("steam"):
		if in_gust(s.global_position, dir):
			s.position += dir * 60.0   # Blows the steam away.

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	# The bellows: two wooden boards and a leather bag, nozzle forward.
	var hand := Vector2(0, -10)
	var side := facing.orthogonal()
	var squeeze := 0.0
	if state == State.WINDUP and windup_duration > 0.0:
		squeeze = -0.3 * clampf(state_time / windup_duration, 0.0, 1.0)   # Drawing it open.
	if _gust_fx > 0.0:
		squeeze = 0.6
	var mid := hand + facing * 10.0
	var spread := 6.0 * (1.0 - squeeze)
	o.draw_colored_polygon(PackedVector2Array([mid - facing * 6.0 + side * spread, mid + facing * 6.0 + side * 2.0, mid + facing * 6.0 - side * 2.0, mid - facing * 6.0 - side * spread]), Color(0.42, 0.28, 0.16))
	o.draw_line(mid - facing * 6.0 + side * spread, mid + facing * 6.0 + side * 2.0, Color(0.55, 0.38, 0.22), 2.0)
	o.draw_line(mid - facing * 6.0 - side * spread, mid + facing * 6.0 - side * 2.0, Color(0.55, 0.38, 0.22), 2.0)
	o.draw_line(mid + facing * 6.0, mid + facing * 13.0, Color(0.55, 0.52, 0.5), 2.5)
	if state == State.WINDUP and _gusting:
		var k := clampf(state_time / windup_duration, 0.0, 1.0)
		var a := facing.angle()
		var half := deg_to_rad(GUST_HALF_ANGLE)
		o.draw_arc(Vector2.ZERO, GUST_RANGE * 0.4 + GUST_RANGE * 0.6 * k, a - half, a + half, 16, Color(0.9, 0.9, 0.85, 0.35 * k), 2.0)
	if _gust_fx > 0.0:
		var k2 := _gust_fx / 0.35
		for i in 7:
			var off := side * (i - 3) * 7.0
			var d0 := 20.0 + (1.0 - k2) * 60.0
			o.draw_line(hand + facing * d0 + off * (d0 / 60.0), hand + facing * (d0 + 50.0) + off * ((d0 + 50.0) / 60.0), Color(0.9, 0.9, 0.85, 0.5 * k2), 1.5)

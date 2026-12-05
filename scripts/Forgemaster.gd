extends "res://scripts/Boss.gd"
## THE FORGEMASTER, Lord of the Casting Floor (wave 15).
## Plate armour glowing from the furnace, a visored helm, a hammer as big as a man.
##
## His armour shrugs off nearly everything (a quarter of the damage gets through), and fire
## means nothing to him. QUENCH him and it's another story: steam, the jet of a steam valve,
## or water (a puddle, the channel) turns the hot iron BRITTLE for a few seconds: every
## blow does triple, and kicks move him.
## HAMMER QUAKE: up close he raises the hammer (a long tell) and brings it down: a ring of
## force all round him that also knocks over every brazier nearby, spilling their coals.
## SLAG: he pours a river of molten slag along the floor towards you. It burns for a while.
## BELLOWS: a blast of hot air that shoves you back and carries any fire in its path onto you.
## A fall costs him a third of his health. The channel quenches him for a long while.

const QUAKE_RANGE := 120.0
const QUAKE_RADIUS := 140.0
const QUAKE_TIP_REACH := 420.0
const QUAKE_COOLDOWN := 4.0
const SLAG_MIN := 130.0
const SLAG_RANGE := 440.0
const SLAG_LENGTH := 420.0
const SLAG_STEP := 0.045
const SLAG_TURN := 0.9          # Radians per second it bends towards you.
const SLAG_COOLDOWN := 6.5
const BELLOWS_RANGE := 230.0
const BELLOWS_HALF_ANGLE := 30.0
const BELLOWS_PUSH := 460.0
const BELLOWS_COOLDOWN := 5.0
const BRITTLE_TIME := 6.0
const ARMOUR := 0.25

var brittle := 0.0
var _slag_pos := Vector2.ZERO
var _slag_dir := Vector2.RIGHT
var _slag_len := 0.0
var _slag_t := 0.0
var _gust_fx := 0.0
var glow: PointLight2D

func _ready() -> void:
	boss_name = "THE FORGEMASTER"
	boss_title = "Lord of the Casting Floor"
	boss_hint = "His hot armour turns aside your blows. Quench him (steam, a valve's jet, water)\nand the iron goes BRITTLE: every hit does triple."
	sheet = "res://assets/art/chars/bosses/forgemaster.png"
	voice = "forge"
	max_health = 60
	radius = 21.0
	walk_speed = 60.0
	chase_speed = 100.0
	attack_range = 62.0
	windup_time = 0.7
	lunge_speed = 360.0
	lunge_damage = 2
	lunge_knock = 520.0
	recover_time = 0.75
	shout_text = "INTO THE FIRE!"
	conductive = true
	fire_immune = true
	bounty = 3000
	arena_spot = Vector2(1250, 1540)
	cds = {"quake": 1.0, "slag": 2.5, "bellows": 3.0}
	super._ready()
	glow = PointLight2D.new()
	glow.texture = Fx.radial_texture()
	glow.texture_scale = 1.3
	glow.color = Color(1.0, 0.5, 0.2)
	glow.energy = 0.8
	glow.position = Vector2(0, -20)
	add_child(glow)

func ignite() -> void:
	pass   # He was born in the fire.

func damage_mult(cause: String) -> float:
	if cause == "fire":
		return 0.0
	if brittle > 0.0:
		return 3.0
	if cause == "steam":
		return 0.0   # It quenches him instead (see _boss_tick).
	return ARMOUR

func is_open() -> bool:
	return super.is_open() or brittle > 0.0

func status_text() -> String:
	if brittle > 0.0 and move != "climb":
		return "BRITTLE  %.0f" % ceilf(brittle)
	return super.status_text()

## Kicks move him while he's brittle, but not as far as a staggered man.
func apply_knockback(impulse: Vector2, stun: float, impact: bool = false) -> void:
	if brittle > 0.0 and state != State.STUNNED and not invulnerable and move != "climb" and state != State.DYING:
		_apply_push(impulse * 0.7, stun)
		return
	super.apply_knockback(impulse, stun, impact)

## Cooled hard: brittle for `t` seconds.
func quench(t: float, text: String = "QUENCHED!") -> void:
	if state == State.DYING:
		return
	if brittle <= 0.0:
		Fx.popup(self, global_position + Vector2(0, -72), text, Color(0.75, 0.9, 1.0))
		Fx.popup(self, global_position + Vector2(0, -56), "BRITTLE", Color(0.75, 0.85, 1.0))
		Sfx.play(self, "quench")
		_voice("hurt")
		Sfx.ui(self, "crowd_ooh", -6.0)
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null:
			field.steam_at(global_position, 36.0)
	brittle = maxf(brittle, t)

func _boss_tick(delta: float) -> void:
	_gust_fx = maxf(_gust_fx - delta, 0.0)
	if brittle > 0.0:
		brittle -= delta
		if brittle <= 0.0:
			Fx.popup(self, global_position + Vector2(0, -60), "RE-TEMPERED", Color(1.0, 0.6, 0.3))
			Sfx.play(self, "whoomph", Vector2.INF, -6.0)
	if move == "climb" or state == State.DYING:
		return
	# What cools him: steam, a valve's jet, water underfoot.
	var p := global_position
	var wet := false
	var f := get_tree().get_first_node_in_group("floor")
	if f != null and f.material_at(p) == "water":
		wet = true
	if not wet and Fx.in_steam(self, p):
		wet = true
	if not wet:
		for v in get_tree().get_nodes_in_group("kickable"):
			if v.has_method("in_jet") and v.jetting() and v.in_jet(p):
				wet = true
				break
	if wet:
		quench(BRITTLE_TIME)
	if glow != null:
		glow.energy = 0.15 if brittle > 0.0 else 0.8 + 0.1 * sin(Time.get_ticks_msec() * 0.006)

## The channel: a long, hard quench (and a fall's worth of damage).
func _survives_fall(cause: String) -> bool:
	if cause == "water":
		var lives := super._survives_fall(cause)
		if lives:
			brittle = 0.0
			quench(BRITTLE_TIME * 2.0, "QUENCHED IN THE CHANNEL!")
		return lives
	return super._survives_fall(cause)

func _pick_move(dist: float) -> String:
	if ready_for("quake") and dist <= QUAKE_RANGE:
		return "quake"
	var clear := _line_clear(player.global_position, L.WORLD | L.LOW_WALL)
	var field := get_tree().get_first_node_in_group("fire_field")
	if ready_for("bellows") and clear and dist <= BELLOWS_RANGE and dist > 70.0 and field != null \
			and field.burning_near(global_position.lerp(player.global_position, 0.5), dist * 0.6):
		return "bellows"
	if ready_for("slag") and clear and dist >= SLAG_MIN and dist <= SLAG_RANGE:
		return "slag"
	if ready_for("bellows") and clear and dist <= BELLOWS_RANGE * 0.8 and dist > 70.0 and randf() < 0.3:
		return "bellows"
	return ""

func _move_windup(m: String) -> float:
	return {"quake": 0.9, "slag": 0.7, "bellows": 0.7}.get(m, 0.6)

func _on_windup(m: String) -> void:
	match m:
		"quake":
			_voice("shout")
		"slag":
			Sfx.play(self, "ignite_small")
			Fx.popup(self, global_position + Vector2(0, -70), "SLAG!", Color(1.0, 0.55, 0.2))
		"bellows":
			Sfx.play(self, "valve", Vector2.INF, -4.0, 0.7)

func _launch(m: String) -> void:
	match m:
		"quake":
			cooldown("quake", QUAKE_COOLDOWN)
			_quake()
			_finish_move()
		"slag":
			cooldown("slag", SLAG_COOLDOWN)
			_slag_dir = dir_to_player()
			_slag_pos = global_position + _slag_dir * (radius + 18.0)
			_slag_len = 0.0
			_slag_t = 0.0
			Sfx.play(self, "whoomph")
			move = "slag"
			_set_state(State.CHARGE)
		"bellows":
			cooldown("bellows", BELLOWS_COOLDOWN)
			_bellows(facing)
			_finish_move()

func _move_tick(m: String, delta: float) -> void:
	if m == "slag":
		_pour(delta)

# --- Hammer quake ---------------------------------------------------------------------------

func _quake() -> void:
	Sfx.play(self, "anvil")
	Fx.hitstop(self, 0.08, 0.05)
	Fx.noise(self, global_position, 400.0)
	if blast(global_position, QUAKE_RADIUS, 2, 520.0):
		Fx.popup(player, player.global_position + Vector2(0, -44), "HAMMERED", Color(1.0, 0.45, 0.3))
	# The floor jumps: braziers nearby go over, away from him.
	for k in get_tree().get_nodes_in_group("kickable"):
		if k.has_method("kicked") and "brazier" in k and k.brazier \
				and k.global_position.distance_to(global_position) <= QUAKE_TIP_REACH:
			k.kicked((k.global_position - global_position).normalized(), self)

# --- Slag -----------------------------------------------------------------------------------

func _pour(delta: float) -> void:
	velocity = Vector2.ZERO
	_slag_t -= delta
	if _player_alive():
		# The river bends towards you as it runs.
		var want := (player.global_position - _slag_pos).normalized()
		var ang := clampf(_slag_dir.angle_to(want), -SLAG_TURN * delta, SLAG_TURN * delta)
		_slag_dir = _slag_dir.rotated(ang)
		facing = facing.slerp(dir_to_player(), minf(1.0, delta * 4.0))
	var field := get_tree().get_first_node_in_group("fire_field")
	while _slag_t <= 0.0 and field != null:
		_slag_t += SLAG_STEP
		var c: Vector2i = field.cell_of(_slag_pos)
		var kind: String = field.kind_at(c)
		if kind == "solid" or kind == "hole" or kind == "water" or _slag_len >= SLAG_LENGTH:
			if kind == "water":
				field.steam_at(_slag_pos, 40.0)   # Slag into water: a great burst of steam.
			_finish_move()
			return
		field.ignite_cell(c, field.FUEL.pitch, true)
		_slag_pos += _slag_dir * field.CELL * 0.8
		_slag_len += field.CELL * 0.8

# --- Bellows --------------------------------------------------------------------------------

func in_gust(p: Vector2, dir: Vector2) -> bool:
	var to := p - global_position
	return to.length() <= BELLOWS_RANGE and absf(rad_to_deg(dir.angle_to(to))) <= BELLOWS_HALF_ANGLE

func _bellows(dir: Vector2) -> void:
	_gust_fx = 0.4
	Sfx.play(self, "gust", Vector2.INF, 2.0, 0.8)
	var fanned := false
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		var carried := []
		for c in field.burning.keys():
			var cp: Vector2 = field.center_of(c)
			if in_gust(cp, dir):
				carried.append(cp)
		for cp in carried:
			for k in [1, 2, 3, 4]:
				field.ignite_at(cp + dir * field.CELL * k, field.FUEL.trail * 2.0)
		fanned = not carried.is_empty()
	if _player_alive() and in_gust(player.global_position, dir) and player.dodge_time <= 0.0:
		player.yank(dir * BELLOWS_PUSH)
		if player.arrow_lit > 0.0:
			player.arrow_lit = 0.0
		if fanned:
			player.ignite()
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self and not e.is_dying() and in_gust(e.global_position, dir):
			e.apply_knockback(dir * BELLOWS_PUSH * 0.6, 0.2)
	for s in get_tree().get_nodes_in_group("steam"):
		if in_gust(s.global_position, dir):
			s.position += dir * 80.0

# --- Looks ----------------------------------------------------------------------------------

func _update_sprite(delta: float) -> void:
	super._update_sprite(delta)
	if sprite == null or state == State.DYING:
		return
	if state == State.WINDUP and move == "quake":
		sprite.animate(facing, false, false, "smash", 0.15, delta)   # Hammer high.
	if hit_flash > 0.0:
		return
	if brittle > 0.0:
		sprite.set_tint(Color(0.62, 0.7, 0.85))   # Grey, cooled iron.
	elif state != State.STUNNED and state != State.WINDUP:
		sprite.set_tint(Color(1.15, 1.0, 0.92))

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING or move == "climb":
		return
	if state == State.WINDUP and move == "quake":
		var k := clampf(state_time / windup_duration, 0.0, 1.0)
		o.draw_arc(Vector2.ZERO, QUAKE_RADIUS, 0.0, TAU, 48, Color(1.0, 0.5, 0.2, 0.2 + 0.5 * k), 2.0 + 2.0 * k)
	if state == State.WINDUP and move == "slag":
		var d := dir_to_player()
		o.draw_line(d * 24.0, d * 120.0, Color(1.0, 0.45, 0.15, 0.5 * clampf(state_time / windup_duration, 0.0, 1.0)), 6.0)
	if state == State.WINDUP and move == "bellows":
		var k2 := clampf(state_time / windup_duration, 0.0, 1.0)
		var a := facing.angle()
		var half := deg_to_rad(BELLOWS_HALF_ANGLE)
		o.draw_arc(Vector2.ZERO, BELLOWS_RANGE * (0.4 + 0.6 * k2), a - half, a + half, 16, Color(1.0, 0.8, 0.6, 0.4 * k2), 2.0)
	if _gust_fx > 0.0:
		var side := facing.orthogonal()
		var k3 := _gust_fx / 0.4
		for i in 7:
			var off := side * (i - 3) * 9.0
			var d0 := 24.0 + (1.0 - k3) * 80.0
			o.draw_line(facing * d0 + off * (d0 / 70.0), facing * (d0 + 60.0) + off * ((d0 + 60.0) / 70.0), Color(1.0, 0.85, 0.7, 0.5 * k3), 1.5)
	if brittle > 0.0:
		# Frost-white cracks across the plate.
		var tt := Time.get_ticks_msec() * 0.001
		for i in 4:
			var a0 := i * 1.7 + 0.3
			var p0 := Vector2(cos(a0) * 8.0, -24.0 + sin(a0) * 8.0)
			o.draw_polyline(PackedVector2Array([p0, p0 + Vector2(4, -5).rotated(a0), p0 + Vector2(9, -3).rotated(a0)]), Color(0.85, 0.95, 1.0, 0.6 + 0.3 * sin(tt * 6.0 + i)), 1.0)

extends "res://scripts/Boss.gd"
## OSWIN GARROW, Lord of the Hollowed (wave 35: fifteen rounds into the fights after the
## victory). The man behind the Drop, and behind the Hollowed: he hands out the Rift's shards
## to anyone who'll reach for them, and they always do. Towering, cloaked in black, shards of
## the Rift turning round him in the dark. He comes with his court: the Oathbound, his sworn
## knights, and the Rift beasts, hounds the Rift has swollen and lit from within. More step
## out of the dark as he's worn down, and at half his strength the lights go out.
##
## SHARD VOLLEY: a fan of Rift shards (roll through them).
## RIFT STEP: he melts into the shadow and steps out beside you with a cleave (his shadow on the
##   floor shows where). Miss, and he's overreached: STAGGERED, wide open.
## THE WARD: while any of his sworn knights stands, the Rift wards him and next to nothing gets
##   through (teal threads run from them to him). Bring down the last of them and it breaks: he's
##   STAGGERED. Each time his court steps out, the ward is back.
## Blades only half bite; Rift lightning feeds him rather than hurts him. A fall costs him a fifth
## of his strength (an eighth), fire burns him as it does anyone, and a staggered Oswin takes double.

const Oathbound = preload("res://scripts/Oathbound.gd")
const OATHBOUND_SCENE = preload("res://scenes/Oathbound.tscn")
const BEAST_SCENE = preload("res://scenes/RiftBeast.tscn")
const HOLLOWED_SCENE = preload("res://scenes/Hollowed.tscn")
const SHARD_RANGE := 520.0
const SHARD_MIN := 140.0
const STEP_TIME := 0.75
const STEP_RADIUS := 95.0
const OVERREACH := 1.6
const WARD := 0.2          # What gets through the ward (half, while he's staggered).
const WARD_BREAK := 2.5    # Staggered when the last knight falls.
const SIZE := 1.7
const TEAL := Color(0.35, 0.95, 0.85)

var _step_to := Vector2.ZERO
var _step_hit := false
var glow: PointLight2D
var _t := 0.0
## His sworn knights still standing (refreshed every tick).
var knights: Array = []

func _ready() -> void:
	boss_name = "OSWIN GARROW"
	boss_title = "Lord of the Hollowed"
	boss_hint = "His knights ward him: cut them down and he's wide open.\nRoll when he steps out of the dark beside you."
	voice = "brute"
	max_health = 240
	stagger_renews = false   # No holding him down with a flurry.
	radius = 24.0
	walk_speed = 70.0
	chase_speed = 125.0
	attack_range = 78.0
	windup_time = 0.55
	lunge_speed = 420.0
	lunge_damage = 3
	lunge_knock = 600.0
	recover_time = 0.55
	conductive = false
	bounty = 2000
	fall_share = 0.125
	thresholds = [0.75, 0.5, 0.25]
	cds = {"shards": 2.0, "step": 4.0}
	super._ready()
	if sprite != null:
		sprite.scale = Vector2(SIZE, SIZE)
	glow = PointLight2D.new()
	glow.texture = Fx.radial_texture()
	glow.texture_scale = 1.6
	glow.color = TEAL
	glow.energy = 0.6
	glow.position = Vector2(0, -30)
	add_child(glow)

## Black plate, a black hood and mantle: a towering shape with the Rift's teal in it.
func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.body = GUARD_FACES[0]
	s.gear = {"head": 1, "torso": 3, "hands": 3, "feet": 3, "back": 3}
	s.dyes = {"head": [0.5, 0.15, 0.22, -2.0], "back": [0.5, 0.5, 0.25, -1.0, 0.5], "torso": [0.5, 0.25, 0.35, -1.0, 0.5],
		"hands": [0.5, 0.25, 0.35, -1.0, 0.5], "feet": [0.5, 0.25, 0.35, -1.0, 0.5]}
	return s

func _sprite_height() -> float:
	return 30.0 * SIZE

func damage_mult(cause: String) -> float:
	if cause == "shock":
		return 0.0
	if is_open():
		return 1.0 if knights.is_empty() else 0.5   # (Doubled in Enemy.take_damage: he's stunned.)
	if not knights.is_empty():
		return WARD * (0.5 if cause == "blade" or cause == "bolt" else 1.0)
	if cause == "blade" or cause == "bolt":
		return 0.5
	return 1.0

## The Rift feeds him: lightning mends him a little.
func shock(_stun: float, _dmg: int = 1) -> void:
	if invulnerable or move == "climb" or state == State.DYING:
		return
	health = mini(health + 2, max_health)
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 10), "HE DRINKS IT", TEAL)

func _boss_tick(delta: float) -> void:
	_t += delta
	if glow != null:
		glow.energy = 0.5 + 0.15 * sin(_t * 2.2)
	_tend_ward()
	queue_redraw()

func status_text() -> String:
	var s := super.status_text()
	return "WARDED" if s == "" and not knights.is_empty() else s

## Who's holding the ward; when the last of them falls it breaks, and he reels.
func _tend_ward() -> void:
	var had := not knights.is_empty()
	knights = get_tree().get_nodes_in_group("enemy").filter(func(e: Node) -> bool: return e is Oathbound and not e.is_dying())
	if had and knights.is_empty() and move != "climb" and not invulnerable:
		Fx.ring(self, global_position, 120.0, Color(TEAL, 0.9))
		stagger(WARD_BREAK, "THE WARD BREAKS!")
	elif not had and not knights.is_empty():
		Fx.ring(self, global_position, 60.0, Color(TEAL, 0.9))

func _on_threshold(t: float) -> void:
	var game := get_tree().get_first_node_in_group("game")
	var hud: Node = game.get("hud") if game != null else null
	Sfx.ui(self, "gong", -2.0)
	match t:
		0.75:
			_court(1, 2, 0, "MY OATHBOUND!")
		0.5:
			_court(1, 1, 1, "THE DARK IS MINE.")
			for torch in get_tree().get_nodes_in_group("torch"):
				if not torch.brazier:
					torch.extinguish()
			if hud != null:
				hud.show_hint("The lights are out. His shards glow: watch for them.", "", 6.0)
		0.25:
			_court(2, 2, 1, "KNEEL.")

## His court steps out of the dark round you.
func _court(oath: int, beasts: int, hollow: int, line: String) -> void:
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 26), line, TEAL)
	_voice("shout")
	var near := player.global_position if _player_alive() else global_position
	var spawns := []
	for i in oath: spawns.append(OATHBOUND_SCENE)
	for i in beasts: spawns.append(BEAST_SCENE)
	for i in hollow: spawns.append(HOLLOWED_SCENE)
	for sc: PackedScene in spawns:
		var e: Node2D = sc.instantiate()
		summon(e, free_spot_near(near, 180.0, 320.0, 16.0))
		Fx.ring(e, e.position, 34.0, Color(TEAL, 0.8))

# --- Moves --------------------------------------------------------------------------------

func _pick_move(dist: float) -> String:
	if ready_for("step") and dist >= 120.0:
		return "step"
	if ready_for("shards") and dist >= SHARD_MIN and dist <= SHARD_RANGE:
		return "shards"
	return ""

func _move_windup(m: String) -> float:
	return {"shards": 0.5, "step": 0.45}.get(m, 0.5)

func _on_windup(m: String) -> void:
	match m:
		"shards":
			Sfx.play(self, "coil_hum", Vector2.INF, -2.0)
		"step":
			Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 12), "...", TEAL)

func _launch(m: String) -> void:
	match m:
		"shards":
			cooldown("shards", 3.6 if health > max_health / 2 else 2.6)
			var n := 5 if health > max_health / 2 else 7
			var aim := dir_to_player()
			for i in n:
				var spread := (i - (n - 1) * 0.5) * 0.16
				throw_at("shard", aim.rotated(spread), 560.0, SHARD_RANGE + 60.0, false, _shard_hit, Callable())
			Sfx.play(self, "throw", Vector2.INF, 0.0, 0.8)
			_finish_move()
		"step":
			cooldown("step", 7.0 if health > max_health / 2 else 5.0)
			var target := player.global_position if _player_alive() else global_position
			_step_to = free_spot_near(target, 40.0, 70.0, radius)
			_step_hit = false
			invulnerable = true
			set_deferred("collision_layer", 0)
			set_deferred("collision_mask", 0)
			var tw := create_tween()
			tw.tween_property(self, "modulate:a", 0.0, 0.25)
			Sfx.play(self, "whoomph", Vector2.INF, -2.0, 0.6)
			move = "step"
			_set_state(State.CHARGE)

func _move_tick(m: String, _delta: float) -> void:
	if m != "step":
		_finish_move()
		return
	if state_time >= STEP_TIME:
		global_position = _step_to
		modulate.a = 1.0
		invulnerable = false
		collision_layer = L.ENEMY
		collision_mask = L.ENEMY_WALK_MASK
		Sfx.play(self, "swing_heavy", Vector2.INF, 2.0, 0.7)
		_step_hit = blast(global_position, STEP_RADIUS, 3, 620.0)
		_check_hazards()
		if state == State.DYING or move != "step":
			return
		move = ""
		if _step_hit:
			Fx.popup(player, player.global_position + Vector2(0, -44), "OUT OF THE DARK", TEAL)
			_set_state(State.RECOVER)
		else:
			stagger(OVERREACH, "OVERREACHED!")

func _move_cancelled(m: String) -> void:
	if m == "step":
		modulate.a = 1.0
		invulnerable = false
		collision_layer = L.ENEMY
		collision_mask = L.ENEMY_WALK_MASK

func _shard_hit(p: Node) -> void:
	p.take_damage(2, p.global_position - dir_to_player() * 10.0, 300.0)
	if p.has_method("stagger"):
		p.stagger(0.6)

# --- Looks ----------------------------------------------------------------------------------

## The dark round him, the shards turning in it, his eyes in the hood; and where he'll step out.
func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	var top := -_sprite_height()
	for k in 4:
		var r := 26.0 + k * 9.0 + 3.0 * sin(_t * 1.7 + k)
		o.draw_circle(Vector2(0, top * 0.45), r, Color(0.02, 0.03, 0.05, 0.12 * modulate.a))
	# The ward: a shell of the Rift round him, and a thread to each knight who holds it.
	if not knights.is_empty():
		o.draw_arc(Vector2(0, top * 0.45), 44.0 + 2.0 * sin(_t * 3.0), 0.0, TAU, 40, Color(TEAL, 0.55 * modulate.a), 3.0)
		for kn: Variant in knights:
			if not is_instance_valid(kn):
				continue
			var to := o.to_local((kn as Node2D).global_position) + Vector2(0, -16)
			var from := Vector2(0, top * 0.45)
			var pts := PackedVector2Array()
			for i in 13:
				var u := i / 12.0
				pts.append(from.lerp(to, u) + (to - from).orthogonal().normalized() * sin(u * PI * 3.0 + _t * 5.0) * 4.0 * sin(u * PI))
			o.draw_polyline(pts, Color(TEAL, 0.5 * modulate.a), 2.0)
	for k in 5:
		var a := _t * 1.3 + k * TAU / 5.0
		var c := Vector2(cos(a) * 34.0, top * 0.5 + sin(a) * 12.0)
		var d := Vector2(0, -5)
		o.draw_colored_polygon(PackedVector2Array([c + d, c + Vector2(3, 0), c - d, c - Vector2(3, 0)]), Color(TEAL, 0.85 * modulate.a))
	var eye := Vector2(0, top + 9.0)
	o.draw_circle(eye + Vector2(-3.5, 0), 1.6, Color(TEAL, modulate.a))
	o.draw_circle(eye + Vector2(3.5, 0), 1.6, Color(TEAL, modulate.a))
	if move == "step":
		var k2 := clampf(state_time / STEP_TIME, 0.0, 1.0)
		var land := o.to_local(_step_to)
		o.draw_circle(land, 22.0 * (0.4 + 0.6 * k2), Color(0, 0, 0, 0.45))
		o.draw_arc(land, STEP_RADIUS, 0.0, TAU, 40, Color(TEAL, 0.2 + 0.6 * k2), 2.0 + 2.0 * k2)

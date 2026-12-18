extends "res://scripts/Boss.gd"
## THE PIT MASTER, Master of the Drop (wave 20, the last fight).
## The showman: top hat, long red coat trimmed with gold, white gloves, a cane.
##
## He can't be beaten down, only thrown down. Blows break his POISE (the bar); at zero he's
## STAGGERED for a few seconds and can be kicked about. Kick him into the Drop and he's
## hauled out again on a chain... into the next act. The third time he goes in, he stays.
## Each act he changes the rules:
##   Act I    the Pit Master alone: cane, thrown cleavers, and the swinging chain.
##   Act II   OIL THE FLOOR! Slicks everywhere (both of you slide further), and hounds.
##   Act III  LIGHTS OUT! Every torch doused, more hounds, and he swings far more often.
## CLEAVERS: thrown knives, more at a time each act.
## THE CHAIN: he swings over the arena on a hook from the rafters (out of reach) and comes
## down on you. Watch for the shadow on the floor and get out from under it.

const Grease = preload("res://scripts/Grease.gd")
const HOUND_SCENE = preload("res://scenes/Hound.tscn")

const ACTS := 3
const POISE_MAX := 26.0
const POISE_REGEN := 3.0        # Per second, once he's gone a while untouched.
const POISE_REGEN_DELAY := 2.0
const STAGGER_TIME := 4.0
const HURL_MIN := 150.0
const HURL_RANGE := 540.0
const SWING_TIME := 0.95
const SWING_RADIUS := 100.0
const MAX_HOUNDS := 4

var act := 1
var poise := POISE_MAX
var _since_hit := 0.0
var _swing_from := Vector2.ZERO
var _swing_to := Vector2.ZERO

func _ready() -> void:
	boss_name = "THE PIT MASTER"
	boss_title = "Master of the Drop"
	boss_hint = "He can't be beaten down, only thrown down. Break his POISE to stagger him,\nthen kick him into the Drop. Three times."
	sheet = "res://assets/art/chars/bosses/pit_master.png"
	voice = "pitmaster"
	max_health = ACTS
	radius = 18.0
	walk_speed = 80.0
	chase_speed = 140.0
	attack_range = 54.0
	windup_time = 0.45
	lunge_speed = 460.0
	lunge_damage = 2
	lunge_knock = 440.0
	recover_time = 0.5
	shout_text = "WELCOME TO THE DROP!"
	bounty = 0   # The run is over: the victory pays in score (Main.VICTORY_BONUS).
	fall_share = 1.0 / ACTS
	cds = {"hurl": 1.5, "swing": 5.0, "hounds": 3.0}
	super._ready()

# --- Poise: the bar he's really fighting with ---------------------------------------------

func bar_ratio() -> float:
	if state == State.STUNNED:
		return 0.0
	return clampf(poise / POISE_MAX, 0.0, 1.0)

func bar_label() -> String:
	return "POISE"

func phase_pips() -> Vector2i:
	return Vector2i(act, ACTS)

func status_text() -> String:
	if move == "swing":
		return "ON THE CHAIN"
	return super.status_text()

func take_damage(amount: int, cause: String, _allow_sneak: bool = true) -> void:
	if state == State.DYING:
		return
	if is_unaware():
		_wake_alert()
	if invulnerable or move == "climb":
		_shrug("UNTOUCHABLE")
		return
	hit_flash = 0.12
	_since_hit = 0.0
	if state == State.STUNNED:
		_voice("hurt")
		return   # Already reeling: what he needs now is a kick.
	var k: float = {"shock": 6.0, "fire": 1.5, "crush": 6.0, "friendly": 2.0}.get(cause, 3.0)
	_break_poise(amount * k)

## Kicks hit his poise hard. Staggered, he goes flying like anyone.
func apply_knockback(impulse: Vector2, stun: float, impact: bool = false) -> void:
	if state == State.DYING or invulnerable or move == "climb":
		return
	if is_open():
		super.apply_knockback(impulse, stun, impact)
		return
	hit_flash = 0.06
	_since_hit = 0.0
	_break_poise(impulse.length() / 70.0 * (1.5 if impact else 1.0))
	if state != State.STUNNED and impulse.length() > 200.0:
		_shrug("STEADY")

func _break_poise(amount: float) -> void:
	poise -= amount
	_voice("hurt")
	if poise <= 0.0:
		poise = 0.0
		Sfx.ui(self, "crowd_ooh", -4.0)
		stagger(STAGGER_TIME, "POISE BROKEN!")

func shock(stun: float, dmg: int = 1) -> void:
	if invulnerable or move == "climb" or state == State.DYING:
		return
	shock_flash = 0.5
	Fx.popup(self, global_position + Vector2(0, -60), "ZAP!", Color(0.56, 0.88, 0.78))
	Sfx.play(self, "zap")
	take_damage(dmg, "shock", false)
	if state != State.STUNNED and state != State.DYING:
		stun_duration = stun * 0.5
		_set_state(State.STUNNED)

func _boss_tick(delta: float) -> void:
	_since_hit += delta
	if state == State.STUNNED:
		return
	if poise <= 0.0:
		poise = POISE_MAX * 0.6   # Back on his feet.
		_voice("shout")
		Sfx.play(self, "pitmaster_laugh")
	elif _since_hit >= POISE_REGEN_DELAY:
		poise = minf(poise + POISE_REGEN * delta, POISE_MAX)

# --- The Drop: the only way to beat him ------------------------------------------------------

func _fall_text() -> String:
	return "INTO THE DROP!" if health > 1 else "THE MASTER FALLS!"

func _climb_out_text() -> String:
	return "NOT YET!"

func _after_climb() -> void:
	act = ACTS - health + 1
	poise = POISE_MAX
	_wake_alert()   # Hauled out fresh: no free kick back in.
	_begin_act(act)

func _begin_act(n: int) -> void:
	Sfx.ui(self, "gong", -2.0)
	Sfx.ui(self, "crowd_roar", -4.0)
	Sfx.play(self, "pitmaster_laugh")
	var game := get_tree().get_first_node_in_group("game")
	var hud: Node = game.get("hud") if game != null else null
	match n:
		2:
			Fx.popup(self, global_position + Vector2(0, -80), "ACT II:  OIL THE FLOOR!", Color(1.0, 0.8, 0.4))
			if hud != null:
				hud.show_hint("ACT II: OIL THE FLOOR!\nEveryone slides further on oil: him too.", "", 6.0)
			_grease_floor()
			cooldown("hounds", 2.0)
		3:
			Fx.popup(self, global_position + Vector2(0, -80), "ACT III:  LIGHTS OUT!", Color(1.0, 0.8, 0.4))
			if hud != null:
				hud.show_hint("ACT III: LIGHTS OUT!\nOne more fall and he's done.", "", 6.0)
			for t in get_tree().get_nodes_in_group("torch"):
				if not t.brazier:
					t.extinguish()
			cooldown("hounds", 2.0)
			cooldown("swing", 1.0)

func _grease_floor() -> void:
	var c := global_position
	if _player_alive():
		c = c.lerp(player.global_position, 0.5)
	for i in 7:
		var g := Grease.new()
		g.radius = randf_range(55.0, 80.0)
		g.life = 60.0
		g.position = free_spot_near(c, 60.0 + i * 30.0, 160.0 + i * 50.0, 10.0)
		get_parent().add_child(g)
	Sfx.play(self, "splat")

# --- Moves --------------------------------------------------------------------------------

func _pick_move(dist: float) -> String:
	if act >= 2 and ready_for("hounds") and minions_alive() < MAX_HOUNDS:
		return "hounds"
	if ready_for("swing") and dist >= 160.0:
		return "swing"
	var clear := _line_clear(player.global_position, L.WORLD)   # Throws fly over low cover.
	if ready_for("hurl") and clear and dist >= HURL_MIN and dist <= HURL_RANGE:
		return "hurl"
	return ""

func _move_windup(m: String) -> float:
	return {"hounds": 0.8, "swing": 0.55, "hurl": 0.45}.get(m, 0.5)

func _on_windup(m: String) -> void:
	match m:
		"hounds":
			Fx.popup(self, global_position + Vector2(0, -72), "RELEASE THE DOGS!", Color(1.0, 0.4, 0.3))
			_voice("shout")
		"swing":
			Sfx.play(self, "chain_rattle")
		"hurl":
			Sfx.play(self, "swing", Vector2.INF, -4.0, 1.3)

func _launch(m: String) -> void:
	match m:
		"hounds":
			cooldown("hounds", 16.0)
			_release_hounds(2)
			_finish_move()
		"hurl":
			cooldown("hurl", 3.2 - 0.6 * act)
			var n := act
			var aim := dir_to_player()
			for i in n:
				var spread := (i - (n - 1) * 0.5) * 0.22
				throw_at("cleaver", aim.rotated(spread), 620.0, HURL_RANGE + 40.0, false, _cleaver_hit, Callable())
			Sfx.play(self, "throw")
			_finish_move()
		"swing":
			cooldown("swing", 10.0 - 2.5 * act)
			_swing_from = global_position
			var target := player.global_position if _player_alive() else global_position
			_swing_to = free_spot_near(target, 0.0, 60.0, radius)
			invulnerable = true
			set_deferred("collision_layer", 0)
			set_deferred("collision_mask", 0)
			Sfx.play(self, "chain_throw")
			Sfx.ui(self, "crowd_ooh", -8.0)
			move = "swing"
			_set_state(State.CHARGE)

func _move_tick(m: String, _delta: float) -> void:
	if m == "swing":
		var k := clampf(state_time / SWING_TIME, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		global_position = _swing_from.lerp(_swing_to, e)
		if sprite != null:
			sprite.position.y = -sin(k * PI) * 70.0   # Up on the chain.
		if k >= 1.0:
			_land()

func _land() -> void:
	if sprite != null:
		sprite.position.y = 0.0
	invulnerable = false
	collision_layer = L.ENEMY
	collision_mask = L.ENEMY_WALK_MASK
	Sfx.play(self, "slam", Vector2.INF, 3.0)
	if blast(global_position, SWING_RADIUS, 2, 480.0):
		Fx.popup(player, player.global_position + Vector2(0, -44), "FLATTENED", Color(1.0, 0.45, 0.3))
		Sfx.play(self, "pitmaster_laugh", Vector2.INF, -2.0)
	_check_hazards()
	if state != State.DYING and move == "swing":
		_finish_move()

func _move_cancelled(m: String) -> void:
	if m == "swing":
		if sprite != null:
			sprite.position.y = 0.0
		invulnerable = false
		collision_layer = L.ENEMY
		collision_mask = L.ENEMY_WALK_MASK

func _cleaver_hit(p: Node) -> void:
	p.take_damage(1, p.global_position - dir_to_player() * 10.0, 260.0)

func _release_hounds(n: int) -> void:
	Sfx.play(self, "hound_bark")
	var l := level()
	var kennels := []
	if l != null:
		for k in l.kennels:
			kennels.append(k + l.global_position)
	for i in n:
		var h: Node2D = HOUND_SCENE.instantiate()
		if kennels.is_empty():
			summon(h, free_spot_near(global_position, 90.0, 260.0, 14.0))
		else:
			# Out of the kennels, through the doors, and straight for you.
			var k: Vector2 = kennels[i % kennels.size()]
			summon(h, free_spot_near(k, 0.0, 60.0, 14.0))
			Fx.popup(h, k + Vector2(0, -30), "THE KENNELS!", Color(1.0, 0.6, 0.35))
	for door in get_tree().get_nodes_in_group("kennel_door"):
		door.open_door()

# --- Looks ----------------------------------------------------------------------------------

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	if move == "swing":
		# The chain from the rafters, and his shadow where he'll come down.
		var k := clampf(state_time / SWING_TIME, 0.0, 1.0)
		var land := o.to_local(_swing_to)
		o.draw_arc(land, SWING_RADIUS, 0.0, TAU, 40, Color(1.0, 0.45, 0.3, 0.25 + 0.5 * k), 2.0 + 2.0 * k)
		o.draw_circle(land, 18.0 * (0.5 + 0.5 * k), Color(0, 0, 0, 0.35))
		var hook := o.to_local(_swing_from.lerp(_swing_to, 0.5) + Vector2(0, -260))
		var body := Vector2(0, -sin(k * PI) * 70.0 - 40.0)
		o.draw_line(hook, body, Color(0, 0, 0, 0.5), 3.5)
		o.draw_line(hook, body, Color(0.72, 0.72, 0.78), 2.0)

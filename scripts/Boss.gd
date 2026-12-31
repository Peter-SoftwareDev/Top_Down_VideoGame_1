extends "res://scripts/Enemy.gd"
## BOSS: the base for the four champions of the Drop (Gaolwarden.gd, SluiceMother.gd,
## Forgemaster.gd, PitMaster.gd). Each one comes with its own moves, weaknesses and look;
## what they share is here.
##
## - A name and a health bar on the HUD (no pips under the feet).
## - No sneak kills, and they stand their ground against kicks, rocks and shoves... unless
##   they're STAGGERED (a move gone wrong, a wall, lightning). Then they can be kicked about
##   like anyone, and every hit does double.
## - The Drop doesn't kill them outright. A fall costs a big share of their health
##   (`fall_share`), then they haul themselves out at the rim, winded for a moment.
## - Moves: `_pick_move` chooses one when the player is in sight; its wind-up is the telegraph
##   (`_move_windup`); `_launch` sets it off; long moves run in the CHARGE state through
##   `_move_tick` and end with `_finish_move`. Each move has its own cooldown in `cds`.

const BossProjectile = preload("res://scripts/BossProjectile.gd")

## Shown on the HUD's boss bar and the intro card.
var boss_name := "BOSS"
var boss_title := ""
## One line of advice shown when the boss walks in.
var boss_hint := ""
var boss_hint_pad := ""
## Points for the kill (on top of the usual cause multiplier).
var bounty := 400   # A flat purse for bringing him down (no style multipliers).
## The ready-made 40x52 sheet in assets/art/chars/bosses/.
var sheet := ""
## Share of max health a fall into a pit costs.
var fall_share := 0.34
## Health fractions that trigger `_on_threshold` once each as the boss is worn down.
var thresholds: Array = []
## Where the boss walks in, if the player isn't standing right there.
var arena_spot := Vector2.INF

## The floor this boss is fighting on (null in the old test room).
func level() -> Node:
	for l in get_tree().get_nodes_in_group("level"):
		if l.rect().grow(40.0).has_point(global_position):
			return l
	return null
var invulnerable := false
## Do blows on him while he's staggered keep him down? If not, a stagger runs out on time.
var stagger_renews := false   # (No boss can be held down by a flurry: see the knockdown rules.)

## --- No stun-locking a boss -------------------------------------------------------------
## A KNOCKDOWN is one stretch of him off his feet (stunned or sent flying, wall slams included).
## - Nothing makes a knockdown last longer than it started out: a flurry of kicks and cuts while
##   he's down sends him about, but doesn't keep him down.
## - When he's back up he's STEADY for STEADY_TIME: kicks, cuts and slams can't knock him down
##   again (a ring shows it).
## - Knockdowns close together get shorter (KNOCKDOWN_FADE each, never under MIN_KNOCKDOWN);
##   it wears off at a step per FATIGUE_DECAY seconds.
## Earned staggers (a move of his gone wrong, a dodged chain, lightning, a fall, frost) still
## land in full, steady or not.
const STEADY_TIME := 3.0
const KNOCKDOWN_FADE := 0.65
const MIN_KNOCKDOWN := 0.5
const FATIGUE_DECAY := 8.0
var steady_t := 0.0
var knockdown_fatigue := 0.0
var _down := false
var _down_left := 0.0
var _earned_next := false
var _steady_said := 0.0
## The move in progress ("" for none) and each move's cooldown.
var move := ""
var cds := {}
var _dmg_frac := 0.0
var _crossed := {}
## The last spot the boss stood on solid floor: where it climbs back out after a fall.
var last_safe := Vector2.ZERO
var _climb_text := ""
var _pain_cd := 0.0
var _shrug_cd := 0.0

func _ready() -> void:
	heavy = true
	if get_node_or_null("CollisionShape2D") == null:
		var cs := CollisionShape2D.new()
		cs.name = "CollisionShape2D"
		cs.shape = CircleShape2D.new()
		add_child(cs)
	feint_chance = 0.0
	tell = "ring"   # Each move draws its own tell on top.
	footing_max = 0.0   # Bosses have their own stagger.
	can_brace = false
	drops_blade = false
	show_pips = false
	super._ready()
	add_to_group("boss")
	last_safe = global_position

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.sheet_path = sheet
	s.frame_size = Vector2i(52, 68)
	s.lift = 24.0
	return s

func _sprite_height() -> float:
	return 56.0

func _body_weight() -> float:
	return 0.3

func start_hunting() -> void:
	super.start_hunting()
	feint_chance = 0.0
	combo_chance = 0.25

# --- The HUD --------------------------------------------------------------------------------

## 0..1 for the bar under the name.
func bar_ratio() -> float:
	return clampf(float(health) / float(max_health), 0.0, 1.0)

func bar_label() -> String:
	return ""

## Phases as (current, total), or (0, 0) for a boss without phases.
func phase_pips() -> Vector2i:
	return Vector2i.ZERO

## A word or two next to the bar: what state the boss is in right now.
func status_text() -> String:
	if move == "climb":
		return "CLIMBING OUT"
	if state == State.STUNNED:
		return "STAGGERED"
	if burn_time > 0.0:
		return "BURNING"
	return ""

# --- Taking punishment ---------------------------------------------------------------------

## How much of each kind of damage gets through (multiplied into every hit).
func damage_mult(_cause: String) -> float:
	return 1.0

## Wide open: staggered, so kicks move it and hits do double.
func is_open() -> bool:
	return state == State.STUNNED

func take_damage(amount: int, cause: String, _allow_sneak: bool = true) -> void:
	if state == State.DYING:
		return
	if invulnerable:
		_shrug("UNTOUCHABLE")
		return
	_dmg_frac += amount * damage_mult(cause)
	var dmg := int(floor(_dmg_frac + 0.001))
	_dmg_frac -= dmg
	if dmg <= 0:
		hit_flash = 0.05
		if cause != "fire":
			_shrug("NO EFFECT" if damage_mult(cause) <= 0.0 else "CLANG")
		return
	var before := health
	super.take_damage(dmg, cause, false)
	if state != State.DYING:
		_check_thresholds(before)

func _check_thresholds(before: int) -> void:
	for t in thresholds:
		var line: float = t * max_health
		if not _crossed.has(t) and before > line and health <= line:
			_crossed[t] = true
			_on_threshold(t)

## Worn down past one of `thresholds`.
func _on_threshold(_t: float) -> void:
	pass

func _shrug(text: String) -> void:
	if _shrug_cd > 0.0:
		return
	_shrug_cd = 0.7
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), text, Color(0.8, 0.8, 0.8))
	Sfx.play(self, "clang" if text == "CLANG" else "hit_blunt", Vector2.INF, -4.0, 0.8)

## Kicks and rocks don't shift a boss that's set its feet. A staggered one goes flying.
func apply_knockback(impulse: Vector2, stun: float, impact: bool = false) -> void:
	if state == State.DYING or invulnerable or move == "climb":
		return
	if is_open():
		# Keep what's left of the stagger: kicking him along doesn't wake him up.
		var left := stun_duration - state_time if state == State.STUNNED else 0.0
		_apply_push(impulse, maxf(stun, left) if stagger_renews else left)
		return
	hit_flash = 0.06
	if impact:
		_apply_push(impulse * 0.25, 0.0)
	elif impulse.length() > 200.0:
		_shrug("BRACED")

## Thrown off balance by a move gone wrong: `t` seconds wide open.
func stagger(t: float, text: String = "STAGGERED", earned: bool = true) -> void:
	if state == State.DYING:
		return
	if not earned and steady_t > 0.0 and not _down:
		_say_steady()
		return
	_cancel_move()
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), text, Color(0.75, 0.85, 1.0))
	Sfx.play(self, "slam", Vector2.INF, -3.0, 0.8)
	knock_velocity = Vector2.ZERO
	set_deferred("collision_mask", L.ENEMY_WALK_MASK)
	stun_duration = t
	if earned:
		_earned_next = true
	_set_state(State.STUNNED)

## Lightning can't reach a boss that's out of the fight (climbing out of a pit, under water).
func shock(stun: float, dmg: int = 1) -> void:
	if invulnerable or move == "climb":
		return
	_earned_next = true   # Lightning is earned.
	super.shock(stun, dmg)
	_earned_next = false

## Frostglass only holds a boss for a moment.
func freeze(t: float) -> void:
	_earned_next = true
	super.freeze(minf(t, 1.0))
	_earned_next = false

## Wasps bother a boss, briefly.
func confuse(t: float) -> void:
	super.confuse(t * 0.35)

## A boss on fire keeps fighting.
func _do_panic(delta: float) -> void:
	_do_chase(delta)

func _voice(kind: String, volume_db: float = 0.0) -> void:
	if kind == "hurt":
		if _pain_cd > 0.0:
			return
		_pain_cd = 0.8
	kind = {"huh": "", "cough": "", "burn": "hurt", "fall": "die"}.get(kind, kind)
	if kind != "":
		super._voice(kind, volume_db)

# --- Into the Drop ------------------------------------------------------------------------

## Falls and drownings land here first. Return true if the boss lives through it.
func _survives_fall(_cause: String) -> bool:
	var dmg := ceili(max_health * fall_share)
	if health - dmg <= 0:
		health = 0
		return false
	var before := health
	health -= dmg
	_start_climb(_fall_text(), dmg)
	_check_thresholds(before)
	return true

func _fall_text() -> String:
	return "INTO THE DROP!"

func _die(cause: String) -> void:
	if state == State.DYING:
		return
	if (cause == "pit" or cause == "water") and move != "climb" and _survives_fall(cause):
		return
	_cancel_move()
	invulnerable = false
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 20), boss_name + " FALLS!", Color(1.0, 0.85, 0.4))
	Sfx.ui(self, "crowd_roar")
	Fx.shake(self, 12.0)
	super._die(cause)
	Fx.hitstop(self, 1.2, 0.25)

## Down into the pit... and, a moment later, back up at the rim.
func _start_climb(text: String, dmg: int) -> void:
	_cancel_move()
	move = "climb"
	invulnerable = true
	_climb_text = text
	knock_velocity = Vector2.ZERO
	pending_stun = 0.0
	velocity = Vector2.ZERO
	burn_time = 0.0
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	_set_state(State.CHARGE)
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), text, Color(1.0, 0.75, 0.4))
	if dmg > 0:
		Fx.popup(self, global_position + Vector2(0, -_sprite_height() + 10), "-%d" % dmg, Color(1.0, 0.4, 0.3))
	Fx.hitstop(self, 0.4, 0.3)
	_voice("hurt")
	Sfx.play(self, "body_fall")
	Sfx.ui(self, "crowd_ooh", -4.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector2(0.45, 0.45), 0.5).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "modulate:a", 0.0, 0.5)

const CLIMB_TIME := 1.6
func _do_climb(_delta: float) -> void:
	velocity = Vector2.ZERO
	if state_time >= CLIMB_TIME and global_position != last_safe:
		global_position = last_safe
		Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), _climb_out_text(), Color(1.0, 0.6, 0.4))
		_voice("shout")
		var tw := create_tween().set_parallel(true)
		tw.tween_property(self, "scale", Vector2.ONE, 0.35)
		tw.tween_property(self, "modulate:a", 1.0, 0.35)
	if state_time >= CLIMB_TIME + 0.4:
		move = ""
		invulnerable = false
		scale = Vector2.ONE
		modulate.a = 1.0
		collision_layer = L.ENEMY
		collision_mask = L.ENEMY_WALK_MASK
		# Winded from the climb: a short chance to send him straight back down.
		stun_duration = 1.0
		_earned_next = true   # Winded from the climb: earned by putting him in.
		_set_state(State.STUNNED)
		_after_climb()

func _climb_out_text() -> String:
	return "CLIMBS OUT"

func _after_climb() -> void:
	pass

# --- Moves -------------------------------------------------------------------------------

## Choose a move to start now (the player is in sight, `dist` away), or "" for none.
func _pick_move(_dist: float) -> String:
	return ""

func _move_windup(_m: String) -> float:
	return 0.6

## A move's wind-up has begun (sound, popup).
func _on_windup(_m: String) -> void:
	pass

## The wind-up is over: do it. Either finish at once (`_finish_move`) or go into
## the CHARGE state and carry on in `_move_tick`.
func _launch(_m: String) -> void:
	_finish_move()

func _move_tick(_m: String, _delta: float) -> void:
	_finish_move()

## The move was cut short (staggered, knocked, killed): tidy up anything it left behind.
func _move_cancelled(_m: String) -> void:
	pass

func ready_for(m: String) -> bool:
	return cds.get(m, 0.0) <= 0.0

func cooldown(m: String, t: float) -> void:
	cds[m] = t

func _choose_attack() -> bool:
	if not _player_alive():
		return false
	var m := _pick_move(global_position.distance_to(player.global_position))
	if m != "":
		move = m
		velocity = Vector2.ZERO
		windup_duration = _move_windup(m)
		_set_state(State.WINDUP)
		_on_windup(m)
		return true
	move = ""
	return super._choose_attack()

func _start_attack() -> void:
	if move == "":
		super._start_attack()
	else:
		_launch(move)

func _do_special(delta: float) -> void:
	if move == "climb":
		_do_climb(delta)
	elif move == "":
		_set_state(State.ALERT)
	else:
		_move_tick(move, delta)

func _finish_move(recover: bool = true) -> void:
	move = ""
	_set_state(State.RECOVER if recover else State.ALERT)

func _cancel_move() -> void:
	if move != "" and move != "climb":
		var m := move
		move = ""
		_move_cancelled(m)

func _set_state(s: State) -> void:
	if s == State.KNOCKED or s == State.STUNNED or s == State.DYING:
		_cancel_move()
	_knockdown_rules(s)
	super._set_state(s)

## See "No stun-locking a boss" above.
func _knockdown_rules(s: State) -> void:
	var earned := _earned_next
	_earned_next = false
	var down_now := s == State.STUNNED or s == State.KNOCKED
	if down_now and not _down:
		# A new knockdown.
		if s == State.STUNNED:
			if steady_t > 0.0 and not earned:
				stun_duration = 0.0   # Steady: he shrugs it off.
				_say_steady()
				return
			if not earned:
				stun_duration = maxf(stun_duration * pow(KNOCKDOWN_FADE, knockdown_fatigue), MIN_KNOCKDOWN)
			_down = true
			_down_left = stun_duration
		else:
			_down = true
			_down_left = maxf(stun_duration, 1.0)
	elif down_now and _down and s == State.STUNNED:
		# Still the same knockdown: it can't run longer than it has left (earned ones excepted).
		if earned:
			_down_left = maxf(_down_left, stun_duration)
		else:
			stun_duration = minf(stun_duration, maxf(_down_left, 0.05))
	elif not down_now and _down and s != State.DYING:
		# Back on his feet.
		_down = false
		steady_t = STEADY_TIME
		knockdown_fatigue += 1.0

func _say_steady() -> void:
	if _steady_said > 0.0:
		return
	_steady_said = 0.8
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "STEADY", Color(0.85, 0.85, 0.75))

# --- Main loop ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.DYING:
		return
	steady_t = maxf(steady_t - delta, 0.0)
	_steady_said = maxf(_steady_said - delta, 0.0)
	knockdown_fatigue = maxf(knockdown_fatigue - delta / FATIGUE_DECAY, 0.0)
	if _down:
		_down_left -= delta
	for k in cds.keys():
		cds[k] = maxf(cds[k] - delta, 0.0)
	_pain_cd = maxf(_pain_cd - delta, 0.0)
	_shrug_cd = maxf(_shrug_cd - delta, 0.0)
	has_token = true   # A boss never waits its turn.
	# ...and never loses you: it always knows where you are, even out of sight.
	if hunting and _player_alive() and move != "climb":
		target_point = player.global_position
	if move != "climb" and state != State.KNOCKED and (collision_mask & L.HAZARD_EDGE) != 0 \
			and not Fx.in_hazard(self, global_position):
		last_safe = global_position
	_boss_tick(delta)
	super._physics_process(delta)

## Per-frame upkeep for each boss (timers, auras).
func _boss_tick(_delta: float) -> void:
	pass

# --- Helpers for the moves ---------------------------------------------------------------

## Throw something at the player: `kind` picks the look ("lasso", "manacle", "harpoon",
## "cleaver"). `on_hit(player)` or `on_miss(where)` is called when it lands.
func throw_at(kind: String, dir: Vector2, speed: float, reach: float, tethered: bool, on_hit: Callable, on_miss: Callable) -> Node2D:
	var p := BossProjectile.new()
	p.kind = kind
	p.boss = self
	p.dir = dir.normalized()
	p.speed = speed
	p.reach = reach
	p.tethered = tethered
	p.on_hit = on_hit
	p.on_miss = on_miss
	p.position = global_position + p.dir * (radius + 6.0) + Vector2(0, -14)
	get_parent().add_child(p)
	return p

## A clear spot of floor (no wall, cover, pit or water) between `r0` and `r1` from `pos`,
## reachable from it in a straight line. Falls back to `pos`.
func free_spot_near(pos: Vector2, r0: float, r1: float, body_r: float = 20.0) -> Vector2:
	var space := get_world_2d().direct_space_state
	var q := PhysicsShapeQueryParameters2D.new()
	var c := CircleShape2D.new()
	c.radius = body_r
	q.shape = c
	q.collision_mask = L.WORLD | L.LOW_COVER | L.HAZARD_EDGE | L.HAZARD_ZONE
	q.collide_with_areas = true
	q.exclude = [get_rid()]
	for ring in 6:
		var r := lerpf(r0, r1, ring / 5.0)
		var a0 := randf() * TAU
		for k in 12:
			var p := pos + Vector2.from_angle(a0 + k * TAU / 12.0) * r
			q.transform = Transform2D(0.0, p)
			if not space.intersect_shape(q, 1).is_empty():
				continue
			var ray := PhysicsRayQueryParameters2D.create(pos, p, L.WORLD | L.LOW_WALL)
			if space.intersect_ray(ray).is_empty():
				return p
	return pos

## Bring in a helper (prisoners, hounds): it joins the wave and hunts at once.
func summon(e: Node2D, pos: Vector2) -> void:
	e.position = pos
	var game := get_tree().get_first_node_in_group("game")
	if game != null and game.has_method("add_minion"):
		game.add_minion(e)
	else:
		get_parent().add_child(e)
		e.start_hunting()
	e.add_to_group("minion")
	Fx.ring(self, pos, 30.0, Color(1.0, 0.5, 0.3, 0.8))

func minions_alive() -> int:
	var n := 0
	for m in get_tree().get_nodes_in_group("minion"):
		if not m.is_dying():
			n += 1
	return n

## Hurt the player (and knock guards about) within `r` of `pos`. Mid-dodge, you're clear.
func blast(pos: Vector2, r: float, dmg: int, knock: float) -> bool:
	var hit := false
	if _player_alive() and player.global_position.distance_to(pos) <= r and player.dodge_time <= 0.0:
		player.take_damage(dmg, pos, knock)
		hit = true
	for e in get_tree().get_nodes_in_group("enemy"):
		if e != self and not e.is_dying() and e.global_position.distance_to(pos) <= r:
			var away: Vector2 = (e.global_position - pos).normalized()
			e.apply_knockback(away * knock * 0.8, 0.6, true)
	Fx.ring(self, pos, r, Color(1.0, 0.75, 0.45, 0.85))
	Fx.shake(self, 8.0)
	return hit

## Where is the player standing on the screen, roughly (for aiming).
func dir_to_player() -> Vector2:
	if not _player_alive():
		return facing
	return (player.global_position - global_position).normalized()

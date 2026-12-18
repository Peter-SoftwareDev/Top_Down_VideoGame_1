extends "res://scripts/Boss.gd"
## THE GAOLWARDEN, Keeper of the Cells (wave 5).
## An iron mask with a red slit, a red cloak, a ring of keys and a long chain.
##
## LASSO: he whirls the chain overhead (listen for it), then throws it. Caught, you're reeled
## in, and a moment later flung towards the nearest pit. DODGE while he's reeling to tear free:
## the chain whips back and he staggers. Sidestep the throw and the chain drags him off balance.
## Either way, that's your chance to kick him into his own pit.
## MANACLES: thrown cuffs. Caught, you're slowed and can't dodge for a couple of seconds.
## THE CELLS: worn down, he unlocks the cells. The prisoners attack whoever's nearest,
## the Warden included. He doesn't just stand there: each time a prisoner lands a blow, he
## clubs the nearest one back into line (at most every SWAT_COOLDOWN), so a pack wears him
## down but can't finish him alone. Lead them in while you fight him too.
## Up close he clubs you with the ring of keys.
## A fall costs him a third of his health; three and he's done.

const Prisoner = preload("res://scripts/Prisoner.gd")

const LASSO_MIN := 110.0
const LASSO_RANGE := 380.0
const LASSO_SPEED := 760.0
const LASSO_COOLDOWN := 5.0
const REEL_TIME := 0.6        # The window to dodge free.
const REEL_PULL := 260.0
const PIT_SEARCH := 460.0     # How far he'll fling you to reach a pit.
const MANACLE_RANGE := 460.0
const MANACLE_TIME := 2.4
const MANACLE_COOLDOWN := 8.0
## Where the cell block is (the west side of the hall, round the cell pit).
const CELLS := Vector2(300, 560)

var _fling_text := ""
const SWAT_COOLDOWN := 1.0
const SWAT_REACH := 90.0
var _swat_cd := 0.0

func _ready() -> void:
	boss_name = "THE GAOLWARDEN"
	boss_title = "Keeper of the Cells"
	boss_hint = "When he whirls the chain, be ready to DODGE. Caught? Dodge while he reels you in.\nA staggered boss can be kicked: into a pit it costs him a third of his health."
	sheet = "res://assets/art/chars/bosses/gaolwarden.png"
	voice = "warden"
	max_health = 40
	radius = 20.0
	walk_speed = 70.0
	chase_speed = 118.0
	attack_range = 58.0
	windup_time = 0.6
	lunge_speed = 400.0
	lunge_damage = 2
	lunge_knock = 480.0
	recover_time = 0.6
	shout_text = "BACK TO YOUR CELL!"
	conductive = true   # Keys, chain and an iron mask.
	bounty = 400
	thresholds = [0.7, 0.4]
	arena_spot = Vector2(560, 760)
	cds = {"lasso": 1.5, "manacles": 5.0}
	super._ready()

func _physics_process(delta: float) -> void:
	_swat_cd = maxf(_swat_cd - delta, 0.0)
	super._physics_process(delta)

func take_damage(amount: int, cause: String, allow_sneak: bool = true) -> void:
	super.take_damage(amount, cause, allow_sneak)
	if cause == "friendly" and state != State.DYING:
		_swat_prisoner()

## A prisoner got a blow in: the Warden clubs the nearest one, hard.
func _swat_prisoner() -> void:
	if _swat_cd > 0.0 or invulnerable or move == "climb":
		return
	var best: Node = null
	var bd := SWAT_REACH
	for p in get_tree().get_nodes_in_group("prisoner"):
		if p.is_dying():
			continue
		var d := global_position.distance_to(p.global_position)
		if d < bd:
			bd = d
			best = p
	if best == null:
		return
	_swat_cd = SWAT_COOLDOWN
	var dir: Vector2 = (best.global_position - global_position).normalized()
	facing = dir
	best.take_damage(99, "friendly", false)
	if not best.is_dying():
		best.apply_knockback(dir * 420.0, 0.6)
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "BACK IN LINE!", Color(1.0, 0.55, 0.4))
	Fx.sparks(best, best.global_position + Vector2(0, -12), dir, "blunt")
	Sfx.play(self, "hit_blunt", Vector2.INF, 0.0, 0.8)

func _fall_text() -> String:
	return "INTO HIS OWN PIT!"

func _pick_move(dist: float) -> String:
	var clear := _line_clear(player.global_position, L.WORLD)   # Throws fly over low cover.
	if ready_for("lasso") and clear and dist >= LASSO_MIN and dist <= LASSO_RANGE:
		return "lasso"
	if ready_for("manacles") and clear and player.manacled <= 0.0 and dist >= 140.0 and dist <= MANACLE_RANGE:
		return "manacles"
	return ""

func _move_windup(m: String) -> float:
	return {"lasso": 0.8, "manacles": 0.5, "cells": 1.0}.get(m, 0.6)

func _on_windup(m: String) -> void:
	match m:
		"lasso":
			Sfx.play(self, "chain_rattle")
		"manacles":
			Sfx.play(self, "keys")
		"cells":
			Fx.popup(self, global_position + Vector2(0, -70), "RELEASE THEM!", Color(1.0, 0.35, 0.3))
			_voice("shout")

func _launch(m: String) -> void:
	match m:
		"lasso":
			cooldown("lasso", LASSO_COOLDOWN)
			Sfx.play(self, "chain_throw")
			throw_at("lasso", dir_to_player(), LASSO_SPEED, LASSO_RANGE + 40.0, true, _lasso_caught, _lasso_missed)
			move = "lasso_out"
			_set_state(State.CHARGE)
		"manacles":
			cooldown("manacles", MANACLE_COOLDOWN)
			Sfx.play(self, "throw")
			throw_at("manacle", dir_to_player(), 560.0, MANACLE_RANGE + 40.0, false, _manacle_hit, Callable())
			_finish_move()
		"cells":
			_open_cells(_pending_cells)
			_finish_move()

func _move_tick(m: String, _delta: float) -> void:
	velocity = Vector2.ZERO
	match m:
		"lasso_out":
			if state_time > 1.5:
				_finish_move()   # Lost the chain somewhere.
		"reel":
			_reel()

# --- The lasso ------------------------------------------------------------------------------

func _lasso_caught(p: Node) -> void:
	if move != "lasso_out":
		return
	move = "reel"
	state_time = 0.0
	p.hooked_by = self
	Fx.popup(p, p.global_position + Vector2(0, -44), "CAUGHT!  DODGE!", Color(1.0, 0.45, 0.35))
	Sfx.play(p, "chain_snap")
	Fx.shake(self, 4.0)

func _lasso_missed(_where: Vector2) -> void:
	if move != "lasso_out":
		return
	Sfx.play(self, "chain_snap", Vector2.INF, -3.0)
	stagger(1.6, "OFF BALANCE")

func _reel() -> void:
	if not _player_alive():
		_finish_move()
		return
	var to_me := global_position - player.global_position
	if player.dodge_time > 0.0:
		# Torn free: the chain whips back and he stumbles.
		player.hooked_by = null
		Fx.popup(player, player.global_position + Vector2(0, -44), "BROKE FREE!", Color(0.7, 1.0, 0.7))
		Sfx.play(self, "chain_snap")
		Sfx.ui(self, "crowd_cheer", -8.0)
		stagger(1.8, "OFF BALANCE")
		return
	facing = to_me.normalized() * -1.0
	if to_me.length() > radius + 26.0:
		player.hurt_velocity = to_me.normalized() * REEL_PULL
	if state_time >= REEL_TIME:
		_fling()

## The end of the reel: hurl the player at the nearest pit, or failing that, at the floor.
func _fling() -> void:
	player.hooked_by = null
	var pit := nearest_pit_point(player.global_position, PIT_SEARCH)
	if pit != Vector2.INF:
		var d := player.global_position.distance_to(pit) + 50.0
		var speed := minf(sqrt(2.0 * player.HURT_FRICTION * d), 1250.0)
		player.yank((pit - player.global_position).normalized() * speed)
		Fx.popup(player, player.global_position + Vector2(0, -44), "THROWN!", Color(1.0, 0.45, 0.35))
		Fx.popup(self, global_position + Vector2(0, -70), "IN YOU GO!", Color(1.0, 0.35, 0.3))
	else:
		player.take_damage(1, global_position, 520.0)
	Sfx.play(self, "chain_snap")
	_voice("shout")
	Fx.shake(self, 6.0)
	_finish_move()

func _move_cancelled(m: String) -> void:
	if m == "reel" and _player_alive() and player.hooked_by == self:
		player.hooked_by = null

## The nearest point just inside a pit, within `reach` of `pos` (INF if none).
func nearest_pit_point(pos: Vector2, reach: float) -> Vector2:
	var best := Vector2.INF
	var bd := reach
	for h in get_tree().get_nodes_in_group("hazard"):
		if h.kill_cause() != "pit":
			continue
		var r: Rect2 = h.area
		r.position += h.global_position
		var inner := r.grow(-24.0)
		var p := Vector2(clampf(pos.x, inner.position.x, inner.end.x), clampf(pos.y, inner.position.y, inner.end.y))
		var d := pos.distance_to(p)
		if d < bd and _clear_throw(pos, p):
			bd = d
			best = p
	return best

## Nothing solid between you and the pit (you'd hit the wall first).
func _clear_throw(a: Vector2, b: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, L.WORLD | L.LOW_WALL)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()

func _manacle_hit(p: Node) -> void:
	p.manacle(MANACLE_TIME)

# --- The cells --------------------------------------------------------------------------------

var _pending_cells := 0
func _on_threshold(t: float) -> void:
	_pending_cells = 2 if t > 0.5 else 3
	# Next chance he gets, he opens the cells (it's a move: it can be interrupted, and comes back).
	cooldown("cells", 0.0)

func _choose_attack() -> bool:
	if _pending_cells > 0 and state == State.ALERT:
		move = "cells"
		velocity = Vector2.ZERO
		windup_duration = _move_windup("cells")
		_set_state(State.WINDUP)
		_on_windup("cells")
		return true
	return super._choose_attack()

func _open_cells(n: int) -> void:
	_pending_cells = 0
	var cells := _cells()
	Sfx.play(self, "cell_doors", cells[0])
	Sfx.ui(self, "crowd_roar", -6.0)
	for door in get_tree().get_nodes_in_group("cell_door"):
		door.open_door()
	for i in n:
		var p := Prisoner.new()
		var c := CollisionShape2D.new()
		c.name = "CollisionShape2D"
		c.shape = CircleShape2D.new()
		p.add_child(c)
		var c0: Vector2 = cells[i % cells.size()]
		summon(p, free_spot_near(c0, 0.0, 120.0, 14.0))
	Fx.popup(self, cells[0] + Vector2(0, -40), "THE CELLS ARE OPEN!", Color(1.0, 0.6, 0.35))

## Where the prisoners come from, nearest first: the floor's cells, or the old test room's.
func _cells() -> Array:
	var l := level()
	var out := []
	if l != null and not l.cells.is_empty():
		for c in l.cells:
			out.append(c + l.global_position)
		var me := global_position
		out.sort_custom(func(a, b): return a.distance_to(me) < b.distance_to(me))
		return out
	return [CELLS]

# --- Looks ----------------------------------------------------------------------------------

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING or move == "climb":
		return
	var hand := Vector2(0, -26)
	if state == State.WINDUP and move == "lasso":
		# The chain whirling overhead, faster as the throw comes.
		var k := clampf(state_time / windup_duration, 0.0, 1.0)
		var a := state_time * (10.0 + 20.0 * k)
		var c := Vector2(0, -58)
		o.draw_arc(c, 18.0, 0.0, TAU, 24, Color(0.7, 0.7, 0.75, 0.25 + 0.3 * k), 1.5)
		var tip := c + Vector2(cos(a) * 18.0, sin(a) * 6.0)
		o.draw_line(hand, tip, Color(0.72, 0.72, 0.78), 2.0)
		o.draw_circle(tip, 4.0, Color(0.72, 0.72, 0.78))
	if move == "reel" and _player_alive():
		var to := o.to_local(player.global_position + Vector2(0, -14))
		o.draw_line(hand, to, Color(0, 0, 0, 0.5), 4.0)
		o.draw_line(hand, to, Color(0.72, 0.72, 0.78), 2.0)
		var n := int(hand.distance_to(to) / 8.0)
		for i in n:
			o.draw_circle(hand.lerp(to, float(i) / maxf(n, 1)), 1.6, Color(0.82, 0.82, 0.88))

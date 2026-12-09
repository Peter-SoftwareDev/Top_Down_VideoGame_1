extends Node2D
## The squad brain (the wave game): the hunters fight as a team rather than a queue.
##
## Attack slots: only a few may attack at once (BASE_SLOTS, one more every three waves), and
## the slots are handed out by ANGLE round you, not just by distance, so the attackers come at
## you from different sides, preferring whoever is behind you. Slots are re-planned a few
## times a second (with some stickiness), and anyone mid-attack keeps his.
##
## Everyone else gets a role and a spot to hold:
##   flank   opposite the attacker: a pincer
##   cut     across your way out (where you're heading, or the open ground), closing it off
##   ring    spread evenly round you, closing in
## Spots are kept off walls and away from pit edges, and away from where a friend has just
## died (a pit, fire, a crush...: "don't stand there"). Cowards without help, the sly and the
## ranged do their own thing (see Enemy.gd / Temperament.gd).
##
## Formations, by who's in the fight:
##   SHIELD WALL  shieldbearers and crossbowmen together: the shields form a line between you
##                and the crossbows, which shoot from behind it (and never through a friend:
##                see Crossbowman.gd). Kick a shield aside or get round the end of the line.
##   HERDING      a Gaoler is up: the others stand on your far side from him, pushing you into
##                his charge lane. Sidestep the charge and he still hits the wall.
##   HARRYING     hounds dart in for a bite and back out, in turns, to keep you busy.
##   SUPPORT      furnace hands hang back behind the line, ready to blow fire at you.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Temperament = preload("res://scripts/Temperament.gd")

const BASE_SLOTS := 2
const PLAN_EVERY := 0.25
const RING_RADIUS := 118.0
const FLANK_RADIUS := 105.0
const CUT_RADIUS := 145.0
const DANGER_TIME := 10.0
const DANGER_RADIUS := 90.0
const DANGER_CAUSES := ["pit", "water", "fire", "crush", "steam", "shock"]

var main: Node
## The formation this moment: "", "shield_wall" or "herd".
var formation := ""
## Places to avoid: [{pos, t}] (a friend died there recently).
var danger: Array = []
var _plan_t := 0.0

func _ready() -> void:
	add_to_group("squad")

func _physics_process(delta: float) -> void:
	for d in danger.duplicate():
		d.t -= delta
		if d.t <= 0.0:
			danger.erase(d)
	if main == null or main.player == null or main.player.is_dead:
		return
	_plan_t -= delta
	if _plan_t <= 0.0:
		_plan_t = PLAN_EVERY
		plan()

## A friend died here in a way worth remembering.
func remember(pos: Vector2, cause: String) -> void:
	if DANGER_CAUSES.has(cause):
		danger.append({"pos": pos, "t": DANGER_TIME})

func is_dangerous(p: Vector2) -> bool:
	for d in danger:
		if p.distance_to(d.pos) < DANGER_RADIUS:
			return true
	return false

## Push away from remembered danger (for movement).
func danger_push(p: Vector2) -> Vector2:
	var push := Vector2.ZERO
	for d in danger:
		var v: Vector2 = p - d.pos
		var l := v.length()
		if l < DANGER_RADIUS and l > 0.1:
			push += v / l * (1.0 - l / DANGER_RADIUS)
	return push

func slots() -> int:
	return BASE_SLOTS + int(main.wave) / 3

## Who attacks, and where everyone else stands.
func plan() -> void:
	var me: Vector2 = main.player.global_position
	var aim: Vector2 = main.player.aim
	var melee: Array = []
	var holders: Array = []
	var xbows: Array = []
	var shields: Array = []
	var gaoler: Node = null
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.hunting or e.is_dying() or e.is_in_group("boss"):
			continue
		e.squad_role = ""
		var kind := Temperament.kind_of(e)
		if e.ranged:
			if kind == "Crossbowman":
				xbows.append(e)
			continue
		if kind == "Shieldbearer" and e.state != e.State.WINDUP and e.state != e.State.LUNGE:
			shields.append(e)
		if kind == "Gaoler" and e.state != e.State.CHARGE:
			gaoler = e
		if not e.wants_token():
			e.has_token = false
			continue
		if e.state == e.State.WINDUP or e.state == e.State.LUNGE or e.state == e.State.CHARGE or e.state == e.State.RECOVER:
			if e.has_token:
				holders.append(e)   # Mid-attack: he keeps his slot.
				continue
		melee.append(e)
	# The shield wall: shields screen the crossbows (and hold the line instead of queueing).
	formation = ""
	if not shields.is_empty() and not xbows.is_empty():
		formation = "shield_wall"
		_shield_wall(me, shields, xbows)
		for e in shields:
			melee.erase(e)
			e.has_token = false
	elif gaoler != null:
		formation = "herd"
	# Hand out the rest of the slots: priority first, then spread round you, preferring behind.
	var free := slots() - holders.size()
	var chosen: Array = holders.duplicate()
	var pool := melee.duplicate()
	while free > 0 and not pool.is_empty():
		var best: Node = null
		var best_score := INF
		for e in pool:
			var to: Vector2 = e.global_position - me
			var d := to.length()
			var score: float = d - 300.0 * float(e.token_priority())
			var gap: float = PI
			for c in chosen:
				gap = minf(gap, absf(angle_difference(to.angle(), (c.global_position - me).angle())))
			score -= 55.0 * gap                                  # a different side from the others
			score -= 40.0 * maxf(0.0, -aim.dot(to.normalized()))  # behind you
			if e.has_token:
				score -= 35.0                                    # stickiness: no flapping
			if score < best_score:
				best_score = score
				best = e
		chosen.append(best)
		pool.erase(best)
		free -= 1
	for e in melee + holders:
		e.has_token = chosen.has(e)
	# Roles for the ones waiting. Hounds harry, furnace hands support, whatever else.
	var waiting: Array = []
	for e in pool:
		var kind := Temperament.kind_of(e)
		if kind == "Hound":
			_harry(e, me)
		elif kind == "FurnaceHand":
			_give(e, "support", me, _crowd_side(me), 165.0)
		else:
			waiting.append(e)
	if waiting.is_empty():
		return
	if formation == "herd" and gaoler != null:
		# Stand on the far side of you from the Gaoler: drive you into his lane.
		var away: float = (me - gaoler.global_position).angle()
		for i in waiting.size():
			var ang: float = away + (float(i) - (waiting.size() - 1) * 0.5) * 0.45
			_give(waiting[i], "herd", me, ang, 115.0)
		return
	var lead_angle: float = aim.angle()
	if not chosen.is_empty():
		lead_angle = (chosen[0].global_position - me).angle()
	var vel: Vector2 = main.player.velocity
	var escape: float = vel.angle() if vel.length() > 40.0 else _open_side(me)
	var assigned: Array = []
	# A flanker (two in a big squad) opposite the lead attacker.
	var n_flank := 2 if waiting.size() >= 6 else 1
	for k in n_flank:
		var ang: float = lead_angle + PI + (0.35 if k == 1 else 0.0) * (1 if k % 2 == 0 else -1)
		var e: Node = _nearest_to(waiting, assigned, me + Vector2.from_angle(ang) * FLANK_RADIUS)
		if e != null:
			_give(e, "flank", me, ang, FLANK_RADIUS)
			assigned.append(e)
	# Cutters across the way out.
	var n_cut := mini(2, waiting.size() - assigned.size()) if main.wave >= 4 else 0
	for k in n_cut:
		var ang: float = escape + (0.5 if k == 0 else -0.5)
		var e: Node = _nearest_to(waiting, assigned, me + Vector2.from_angle(ang) * CUT_RADIUS)
		if e != null:
			_give(e, "cut", me, ang, CUT_RADIUS)
			assigned.append(e)
	# The rest spread evenly round you, each keeping roughly his side.
	var rest: Array = waiting.filter(func(x): return not assigned.has(x))
	rest.sort_custom(func(a, b): return (a.global_position - me).angle() < (b.global_position - me).angle())
	for i in rest.size():
		var base: float = (rest[0].global_position - me).angle()
		var ang: float = base + TAU * i / float(rest.size())
		var r: float = RING_RADIUS * (0.8 if rest[i].temperament == Temperament.BLOODTHIRSTY else 1.0)
		_give(rest[i], "ring", me, ang, r)

## Shields in a line between you and the crossbows; the crossbows behind them.
func _shield_wall(me: Vector2, shields: Array, xbows: Array) -> void:
	var c := Vector2.ZERO
	for x in xbows:
		c += x.global_position
	c /= xbows.size()
	var dir := (c - me).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	var side := dir.orthogonal()
	shields.sort_custom(func(a, b): return side.dot(a.global_position - me) < side.dot(b.global_position - me))
	for i in shields.size():
		var off: float = (float(i) - (shields.size() - 1) * 0.5) * 38.0
		var e: Node = shields[i]
		e.squad_role = "wall"
		var p: Vector2 = me + dir * 105.0 + side * off
		e.squad_spot = p if _clear(p, false) else safe_spot(me, (p - me).angle(), 105.0)
		e.squad_spot_ms = Time.get_ticks_msec()
	xbows.sort_custom(func(a, b): return side.dot(a.global_position - me) < side.dot(b.global_position - me))
	for i in xbows.size():
		var off: float = (float(i) - (xbows.size() - 1) * 0.5) * 55.0
		var x: Node = xbows[i]
		x.squad_role = "behind"
		var p: Vector2 = me + dir * 225.0 + side * off
		x.squad_spot = p if _clear(p, false) else safe_spot(me, (p - me).angle(), 225.0)
		x.squad_spot_ms = Time.get_ticks_msec()

## A hound darts in for a bite and back out; the pack takes turns (staggered by hound).
func _harry(e: Node, me: Vector2) -> void:
	var phase := fmod(Time.get_ticks_msec() * 0.001 + float(e.get_instance_id() % 97) * 0.37, 2.6)
	var ang: float = (e.global_position - me).angle() + 0.25 * e._orbit_dir
	if phase < 0.8:
		_give(e, "harry_in", me, ang, 30.0)
	else:
		_give(e, "harry_out", me, ang, 150.0)

## Which side of you the crowd is on (for those who hang back behind it).
func _crowd_side(me: Vector2) -> float:
	return _open_side(me) + PI

func _nearest_to(list: Array, taken: Array, p: Vector2) -> Node:
	var best: Node = null
	var bd := INF
	for e in list:
		if taken.has(e):
			continue
		var d: float = e.global_position.distance_to(p)
		if d < bd:
			bd = d
			best = e
	return best

## Give `e` a role and a safe spot near angle `ang`, `r` from `centre`.
func _give(e: Node, role: String, centre: Vector2, ang: float, r: float) -> void:
	e.squad_role = role
	e.squad_spot = safe_spot(centre, ang, r, e.temperament == Temperament.BLOODTHIRSTY)
	e.squad_spot_ms = Time.get_ticks_msec()

## A spot near the wanted one that isn't in a wall, on a pit's edge or where a friend just died.
## (The bloodthirsty don't mind the edge.)
func safe_spot(centre: Vector2, ang: float, r: float, reckless: bool = false) -> Vector2:
	for k in 9:
		var da: float = (0.0 if k == 0 else (0.3 * ceil(k / 2.0) * (1.0 if k % 2 == 1 else -1.0)))
		var rr := r * (1.0 if k < 5 else 0.8)
		var p := centre + Vector2.from_angle(ang + da) * rr
		if _clear(p, reckless):
			return p
	return centre + Vector2.from_angle(ang) * r

func _clear(p: Vector2, reckless: bool) -> bool:
	var space := get_world_2d().direct_space_state
	var q := PhysicsPointQueryParameters2D.new()
	q.position = p
	q.collision_mask = L.WORLD | L.LOW_WALL
	if not space.intersect_point(q, 1).is_empty():
		return false
	if reckless:
		return Fx.hazard_at(self, p) == ""
	if is_dangerous(p):
		return false
	for o in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
		if Fx.hazard_at(self, p + o) != "":
			return false
	return true

## Which way is the open ground from `p`? (Away from the crowd round you.)
func _open_side(p: Vector2) -> float:
	var c := Vector2.ZERO
	var n := 0
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying():
			c += e.global_position
			n += 1
	if n == 0:
		return 0.0
	return (p - c / n).angle()

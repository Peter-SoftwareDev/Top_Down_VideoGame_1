extends "res://scripts/Boss.gd"
## THE SLUICE MOTHER, She Who Keeps the Cistern (wave 10).
## Bloated and drowned-grey, hung with weed, a lantern in one hand and a harpoon in the other.
##
## FLOOD: she opens the sluices: the floor round the cistern goes under, then the channel
## bank, then the middle of the hall. Flooded floor is shallow (you can stand in it), but
## footsteps splash, fire won't burn there... and lightning runs right through it.
## DIVE: from any water she sinks out of reach and glides under the surface towards you,
## then bursts up beneath you (watch for the ring of bubbles). Lightning in the water drags
## her up, stunned.
## HARPOON: a barbed harpoon on a line. Caught, you're hauled in for a gutting blow. DODGE to cut the line.
## While she's wet, Rift lightning hurts her five times over. Fire just hisses off her.
## Knock her into deep water and she's home: she just dives. Into a pit, though...
## When she dies the floods drain.

const FloodWater = preload("res://scripts/FloodWater.gd")
const Lightning = preload("res://scripts/Lightning.gd")

## The floods, in order: round the cistern, the channel bank, the west of the hall.
const FLOODS := [Rect2(840, 470, 540, 430), Rect2(120, 1000, 1240, 380), Rect2(240, 420, 600, 480)]
const HARPOON_MIN := 120.0
const HARPOON_RANGE := 420.0
const HARPOON_COOLDOWN := 6.0
const HAUL_PULL := 330.0
const HAUL_TIME := 1.1
const DIVE_SPEED := 250.0
const DIVE_MAX := 2.6
const SURFACE_TELL := 0.7
const SURFACE_RADIUS := 95.0
const DIVE_COOLDOWN := 7.0

var floods_done := 0
var floods_due := 1
var _surface_at := Vector2.ZERO
var _bubbles: AudioStreamPlayer2D
var lantern: PointLight2D

func _ready() -> void:
	boss_name = "THE SLUICE MOTHER"
	boss_title = "She Who Keeps the Cistern"
	boss_hint = "She floods the floor and hides beneath it. Flooded floor carries lightning:\nkick a Rift coil or throw a Rift shard while she's in the water."
	sheet = "res://assets/art/chars/bosses/sluice_mother.png"
	voice = "sluice"
	max_health = 50
	radius = 22.0
	walk_speed = 60.0
	chase_speed = 95.0
	attack_range = 64.0
	windup_time = 0.65
	lunge_speed = 380.0
	lunge_damage = 2
	lunge_knock = 460.0
	recover_time = 0.7
	shout_text = "DOWN YOU GO..."
	conductive = true   # Soaked through.
	fire_immune = true
	bounty = 500
	thresholds = [0.66, 0.33]
	arena_spot = Vector2(980, 855)
	cds = {"harpoon": 2.0, "dive": 4.0, "flood": 1.0}
	super._ready()
	lantern = PointLight2D.new()
	lantern.texture = Fx.radial_texture()
	lantern.texture_scale = 1.6
	lantern.color = Color(1.0, 0.8, 0.45)
	lantern.energy = 0.9
	lantern.position = Vector2(-16, -28)
	add_child(lantern)
	_bubbles = Sfx.loop(self, "bubbles", -6.0, false)

func ignite() -> void:
	if not is_dying():
		Fx.popup(self, global_position + Vector2(0, -60), "hiss", Color(0.75, 0.8, 0.85))
		Sfx.play(self, "douse", Vector2.INF, -6.0)

func damage_mult(cause: String) -> float:
	if cause == "shock":
		return 5.0 if is_wet(global_position) else 2.0
	if cause == "fire":
		return 0.0
	return 1.0

func status_text() -> String:
	if move == "under" or move == "surface":
		return "SUBMERGED"
	if is_wet(global_position) and move != "climb":
		var s := super.status_text()
		return "IN THE WATER" + ("  " + s if s != "" else "")
	return super.status_text()

## Is there water here: a flooded or wet floor, or deep water?
func is_wet(p: Vector2) -> bool:
	var f := Fx.floor_at(self, p)
	if f != null and f.material_at(p) == "water":
		return true
	return Fx.hazard_at(self, p) == "water"

## Deep water is her home: knocked in, she simply dives.
func _survives_fall(cause: String) -> bool:
	if cause == "water":
		if move != "under":
			_cancel_move()
			_dive_now()
		return true
	return super._survives_fall(cause)

## Out of the water with a dive ready: she makes for the nearest water to slip into.
func _do_chase(delta: float) -> void:
	if ready_for("dive") and not is_wet(global_position) and _player_alive():
		var f := Fx.floor_at(self, global_position)
		var w: Vector2 = f.nearest_water(global_position, 320.0) if f != null else Vector2.INF
		if w != Vector2.INF and global_position.distance_to(player.global_position) > 90.0:
			_move_toward(w, chase_speed, delta)
			return
	super._do_chase(delta)

func _on_threshold(_t: float) -> void:
	floods_due = mini(floods_due + 1, _floods().size())

func _pick_move(dist: float) -> String:
	if floods_done < floods_due and ready_for("flood"):
		return "flood"
	var clear := _line_clear(player.global_position, L.WORLD)   # Throws fly over low cover.
	if ready_for("dive") and is_wet(global_position) and dist > 110.0:
		return "dive"
	if ready_for("harpoon") and clear and dist >= HARPOON_MIN and dist <= HARPOON_RANGE:
		return "harpoon"
	return ""

func _move_windup(m: String) -> float:
	return {"flood": 1.1, "dive": 0.5, "harpoon": 0.65}.get(m, 0.6)

func _on_windup(m: String) -> void:
	match m:
		"flood":
			Fx.popup(self, global_position + Vector2(0, -72), "OPEN THE SLUICES!", Color(0.6, 0.85, 1.0))
			_voice("shout")
		"dive":
			Sfx.play(self, "splash_small")
		"harpoon":
			Sfx.play(self, "reel", Vector2.INF, -6.0)

func _launch(m: String) -> void:
	match m:
		"flood":
			cooldown("flood", 3.0)
			_flood(floods_done)
			floods_done += 1
			_finish_move()
		"dive":
			_dive_now()
		"harpoon":
			cooldown("harpoon", HARPOON_COOLDOWN)
			Sfx.play(self, "harpoon")
			throw_at("harpoon", dir_to_player(), 650.0, HARPOON_RANGE + 40.0, true, _harpooned, _harpoon_missed)
			move = "harpoon_out"
			_set_state(State.CHARGE)

func _move_tick(m: String, delta: float) -> void:
	match m:
		"harpoon_out":
			velocity = Vector2.ZERO
			if state_time > 1.5:
				_finish_move()
		"haul":
			_haul()
		"under":
			_swim(delta)
		"surface":
			velocity = Vector2.ZERO
			if state_time >= SURFACE_TELL:
				_burst_up()

func _move_cancelled(m: String) -> void:
	if m == "haul" and _player_alive() and player.hooked_by == self:
		player.hooked_by = null
	if m == "under" or m == "surface":
		_come_up()

# --- Flood ----------------------------------------------------------------------------------

func _flood(i: int) -> void:
	var floods := _floods()
	if i >= floods.size():
		return
	var r: Rect2 = floods[i]
	var f := Fx.floor_at(self, r.get_center())
	if f == null:
		return
	f.flood(r)
	_water_node()
	Sfx.play(self, "flood", r.get_center(), 2.0)
	Sfx.ui(self, "crowd_ooh", -6.0)
	Fx.shake(self, 5.0)
	Fx.popup(self, r.get_center(), "THE FLOOR FLOODS", Color(0.6, 0.85, 1.0))

## Her floods, in world space: the floor's own if it has some, else the old test room's.
func _floods() -> Array:
	var l := level()
	if l != null and not l.floods.is_empty():
		var out := []
		for r in l.floods:
			out.append(Rect2(r.position + l.global_position, r.size))
		return out
	return FLOODS

func _water_node() -> Node2D:
	return FloodWater.ensure(get_tree())

func _die(cause: String) -> void:
	var was_dying := state == State.DYING
	super._die(cause)
	if state == State.DYING and not was_dying:
		for f in get_tree().get_nodes_in_group("floor"):
			if not f.flood_rects.is_empty():
				f.drain()
			var w := get_tree().get_first_node_in_group("flood_water")
			if w != null:
				w.drain()
			Fx.popup(self, global_position + Vector2(0, -90), "THE WATERS DRAIN", Color(0.6, 0.85, 1.0))
		if _bubbles != null:
			_bubbles.stop()

# --- Dive -----------------------------------------------------------------------------------

func _dive_now() -> void:
	cooldown("dive", DIVE_COOLDOWN)
	move = "under"
	invulnerable = true
	velocity = Vector2.ZERO
	knock_velocity = Vector2.ZERO
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	Sfx.play(self, "submerge")
	Fx.ring(self, global_position, 40.0, Color(0.6, 0.8, 1.0, 0.9))
	_bubbles.play()
	lantern.enabled = false
	_set_state(State.CHARGE)
	if sprite != null:
		var tw := create_tween()
		tw.tween_property(sprite, "modulate:a", 0.1, 0.35)   # Her shape, faint under the water.

## The spot to come up at: right under you if you're in the water, else the wet spot nearest you.
func _surface_target() -> Vector2:
	if not _player_alive():
		return global_position
	var p := player.global_position
	if is_wet(p):
		return p
	var to_me := global_position - p
	var n := int(to_me.length() / 16.0)
	for i in n:
		var q := p + to_me * (float(i) / maxf(n, 1))
		if is_wet(q) and Fx.hazard_at(self, q) == "":
			return q
	return global_position

func _swim(delta: float) -> void:
	var goal := _surface_target()
	var to := goal - global_position
	if to.length() > 8.0:
		var step := to.normalized() * minf(DIVE_SPEED * delta, to.length())
		if is_wet(global_position + step * 4.0):
			global_position += step
			facing = to.normalized()
	# Bubbles mark where she is.
	if randf() < delta * 10.0:
		Fx.ring(self, global_position + Vector2(randf_range(-10, 10), randf_range(-6, 6)), 8.0, Color(0.7, 0.85, 1.0, 0.6))
	var near := _player_alive() and global_position.distance_to(player.global_position) < 30.0
	if (state_time > 0.6 and (to.length() <= 8.0 or near)) or state_time >= DIVE_MAX:
		# She can't come up in deep water where you can't reach: slide to the nearest floor.
		if Fx.hazard_at(self, global_position) != "":
			global_position = free_spot_near(global_position, 30.0, 140.0, radius)
		_surface_at = global_position
		move = "surface"
		_set_state(State.CHARGE)   # Restarts the clock for the tell.
		Sfx.play(self, "bubbles", Vector2.INF, -2.0)

func _burst_up() -> void:
	_come_up()
	Sfx.play(self, "splash", Vector2.INF, 2.0)
	if blast(global_position, SURFACE_RADIUS, 2, 460.0):
		Fx.popup(player, player.global_position + Vector2(0, -44), "DRAGGED UNDER", Color(0.6, 0.85, 1.0))
	_voice("shout")
	_finish_move()

func _come_up() -> void:
	invulnerable = false
	if sprite != null:
		sprite.modulate.a = 1.0
	collision_layer = L.ENEMY
	collision_mask = L.ENEMY_WALK_MASK
	if _bubbles != null:
		_bubbles.stop()
	if lantern != null:
		lantern.enabled = true
	# If she came up in deep water after all, she stands at its edge.
	if Fx.hazard_at(self, global_position) != "":
		global_position = free_spot_near(global_position, 30.0, 200.0, radius)

## Lightning in the water finds her even under it: up she comes, stunned.
func shock(stun: float, dmg: int = 1) -> void:
	if move == "under" or move == "surface":
		_cancel_move()
		Fx.popup(self, global_position + Vector2(0, -70), "DRAGGED UP!", Color(0.56, 0.88, 0.78))
		Sfx.ui(self, "crowd_roar", -6.0)
		super.shock(stun * 1.3, dmg)
		return
	super.shock(stun, dmg)

# --- Harpoon --------------------------------------------------------------------------------

func _harpooned(p: Node) -> void:
	if move != "harpoon_out":
		return
	move = "haul"
	state_time = 0.0
	p.hooked_by = self
	p.take_damage(1, global_position, 0.0)
	Fx.popup(p, p.global_position + Vector2(0, -44), "HOOKED!  DODGE!", Color(1.0, 0.45, 0.35))
	Sfx.play(self, "reel")

func _harpoon_missed(_where: Vector2) -> void:
	if move == "harpoon_out":
		_finish_move()

func _haul() -> void:
	velocity = Vector2.ZERO
	if not _player_alive():
		_finish_move()
		return
	var to_me := global_position - player.global_position
	facing = -to_me.normalized()
	if player.dodge_time > 0.0:
		player.hooked_by = null
		Fx.popup(player, player.global_position + Vector2(0, -44), "LINE CUT!", Color(0.7, 1.0, 0.7))
		Sfx.play(self, "chain_snap", Vector2.INF, -4.0, 0.7)
		stagger(1.2, "LINE CUT")
		return
	if to_me.length() <= radius + 34.0:
		# Hauled right in: the gutting blow.
		player.hooked_by = null
		player.take_damage(2, global_position, 480.0)
		Fx.popup(self, global_position + Vector2(0, -70), "GUTTED", Color(1.0, 0.35, 0.3))
		Sfx.play(self, "hit_flesh")
		_finish_move()
		return
	player.hurt_velocity = to_me.normalized() * HAUL_PULL
	if state_time >= HAUL_TIME:
		player.hooked_by = null
		_finish_move()

# --- Looks ----------------------------------------------------------------------------------

func _update_sprite(delta: float) -> void:
	super._update_sprite(delta)
	if sprite != null and move != "under" and is_wet(global_position) and move != "climb":
		sprite.position.y = 4.0   # Wading.
	elif sprite != null:
		sprite.position.y = 0.0

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	if move == "surface":
		var k := clampf(state_time / SURFACE_TELL, 0.0, 1.0)
		o.draw_arc(Vector2.ZERO, SURFACE_RADIUS, 0.0, TAU, 40, Color(0.7, 0.9, 1.0, 0.3 + 0.5 * k), 2.0 + 2.0 * k)
		o.draw_arc(Vector2.ZERO, SURFACE_RADIUS * k, 0.0, TAU, 32, Color(0.7, 0.9, 1.0, 0.5), 1.5)
	if move == "haul" and _player_alive():
		var hand := Vector2(10, -24)
		var to := o.to_local(player.global_position + Vector2(0, -14))
		o.draw_line(hand, to, Color(0, 0, 0, 0.5), 3.5)
		o.draw_line(hand, to, Color(0.55, 0.45, 0.3), 2.0)

extends CharacterBody2D
## Basic fortress guard.
##
## Senses: a vision cone. Seeing the player fills a suspicion meter (faster up close);
## when it's full the guard stops to shout, which brings nearby guards running.
## Kill or knock a guard mid-shout and the alarm never goes off.
## After an alert, a guard stays wary for the rest of the room: it sees further,
## notices faster, sweeps its surroundings and adds your last known spot to its patrol.
## Combat: a telegraphed lunge, sometimes delayed as a feint.
## Physics: knockback slides it over pit rims and into water; it passes pushes on to
## guards and crates it hits, and a hard wall slam stuns it.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const CharacterSprite = preload("res://scripts/CharacterSprite.gd")
const Body = preload("res://scripts/Body.gd")
const GUARD_GEAR := {"back": 2, "head": 2, "torso": 2, "hands": 2, "feet": 3}
## How his weapon (`weapon`, GuardArms.gd) is drawn on a layered human: the "weapon" gear tier
## (tools/pixelart/weapons.py TIERS) for each look (weapon_look()). The Gaoler's club, a furnace
## hand's hammer or tongs and the Rift-touched's glass are in their own sheets.
## ("falchion", tier 2, is drawn but no guard carries one yet.)
const WEAPON_LAYERS := {"sword": 1, "falchion": 2, "axe": 3, "mace": 4, "cudgel": 5, "spear": 6, "sergeant": 7,
	"short_spear": 8, "crossbow": 9}
## The sprite a dropped blade lies and flies as (Thrown.SHEETS), by weapon_look(): the sword
## he carried. Whether he drops it at all is his weapon's (GuardArms "blade").
const DROP_LOOKS := {"sword": "blade", "sergeant": "blade_sergeant", "glass": "blade_glass"}
## The attack each weapon plays, so the wind-up says what's coming: a spear drawn back for a long
## thrust, an axe, a club or a hammer raised high overhead, a mace or cudgel cocked behind the
## head. Anything else: the sword's strike (cocked over the shoulder, a descending cut).
const ATTACK_ANIMS := {"spear": "thrust", "tongs": "thrust", "axe": "smash", "club": "smash", "hammer": "smash",
	"mace": "slash", "cudgel": "slash"}
## The Gaolwarden's men share a uniform but not a face: each guard wears one of these bodies
## (skin, hair, beard and scars differ; tools/pixelart/humans.py GUARD_FACES).
const GUARD_FACES := ["guard", "guard_1", "guard_2", "guard_3", "guard_4", "guard_5"]

signal died(enemy: Node, cause: String)

## CHARGE is only used by enemy types that charge (see Gaoler.gd).
enum State { PATROL, INVESTIGATE, SHOUT, ALERT, WINDUP, LUNGE, RECOVER, KNOCKED, STUNNED, DYING, CHARGE }

@export var max_health: int = 3
@export var walk_speed: float = 70.0
@export var chase_speed: float = 125.0
## Global positions to walk between, in order. Leave empty for a guard that stands still.
@export var patrol_points: PackedVector2Array = PackedVector2Array()
## Direction a standing guard faces, in degrees. 0 = right, 90 = down, 180 = left.
@export var facing_degrees: float = 0.0
@export var vision_range: float = 380.0
@export var vision_angle_degrees: float = 100.0

const RADIUS := 14.0
const CLOSE_SENSE := 55.0          # Notices the player this close even from behind.
# Suspicion
const NOTICE_TIME_NEAR := 0.3      # Seconds of sight to raise the alarm, up close...
const NOTICE_TIME_FAR := 1.3       # ...and at the edge of vision.
const SUSPICION_DECAY := 0.4       # Per second while the player is out of sight.
const SUSPICION_INVESTIGATE := 0.25
const CROUCH_NOTICE_MULT := 1.5
# Light: in pitch darkness an unaware guard sees only this share of its normal range.
const DARK_SIGHT_MULT := 0.35
const DARK_SIGHT_MULT_ALERTED := 0.6
const RELIGHT_REACH := 70.0
# Bodies
const BODY_LOOK_INTERVAL := 0.2
const BODY_ALARM_RADIUS := 420.0
const BODY_WEIGHT := 1.0   # A crouching player in the open takes longer to notice.
# Alarm
const SHOUT_TIME := 0.5            # Window to silence a guard before the alarm goes off.
const ALARM_RADIUS := 330.0
# Wariness after an alert
const WARY_RANGE_MULT := 1.15
const WARY_NOTICE_MULT := 0.65
const WARY_SPEED_MULT := 1.2
const WARY_PAUSE := 1.6
# Attack
const ATTACK_RANGE := 46.0
const WINDUP_TIME := 0.45          # The telegraph. Long enough to dodge or shove.
const FEINT_CHANCE := 0.3          # Chance of holding the wind-up longer.
const FEINT_EXTRA_MIN := 0.25
const FEINT_EXTRA_MAX := 0.45
const LUNGE_TIME := 0.16
const LUNGE_SPEED := 430.0
const LUNGE_KNOCK := 380.0         # How hard a landed lunge throws the player.
const RECOVER_TIME := 0.55         # Opening after an attack.
# Knockback
const KNOCK_FRICTION := 1500.0
const KNOCK_END_SPEED := 45.0
const WALL_SLAM_SPEED := 330.0     # Hitting a wall faster than this stuns.
const WALL_SLAM_STUN := 1.2
const CHAIN_TRANSFER := 0.8        # Share of push passed to whatever it crashes into.
const STUNNED_KNOCK_BONUS := 1.6   # Stunned guards fly further.
const CRUMBLE_MIN_SPEED := 300.0   # Only a real shove (not a weapon tap) breaks a rim.
# Movement
const LOSE_TRACK_TIME := 2.5
const PATROL_PAUSE := 0.8
const INVESTIGATE_LOOK_TIME := 1.8
const STUCK_TIME := 0.6
const DETOUR_TIME := 0.8
const CONE_RAYS := 14

# Per-type tunables. Enemy types (Gaoler.gd, Hound.gd) change these before calling super._ready().
var radius := RADIUS
## Big, armoured bodies (Gaolers, shield guards, bosses): rotten planks give way under them.
var heavy := false
## What killing him pays (before style multipliers): his share of the wave's prize pool, set by
## Main when the wave comes in. The default is a wave-1 guard's share.
var pay := 40
## How big a share of the pool he's worth, by how much trouble he is.
var pay_weight := 1.0
var close_sense := CLOSE_SENSE
var close_sense_through_walls := false   # Hounds smell you behind cover.
## Can a disguise fool this enemy? (Hounds go by smell.)
var fooled_by_looks := true
## Combat mode: always knows where the player is, never needs to notice or shout.
var hunting := false
## Combat mode: only enemies holding an attack slot attack; the rest circle the player.
var has_token := true
## Ranged enemies keep their distance and don't need an attack slot.
var ranged := false
## Chance to follow a lunge with a quick second strike.
var combo_chance := 0.0
const ORBIT_RADIUS := 105.0
## The squad brain's orders (Squad.gd): "flank", "cut", "ring" (or "" for none), and where.
var squad_role := ""
var squad_spot := Vector2.INF
## How long ago (game time) the squad gave him that spot. Older than SPOT_FRESH and he stops
## trusting it. Game time, not the wall clock: on a slow machine the squad still re-plans
## long before a spot goes stale.
var squad_spot_age := 0.0
const SPOT_FRESH := 0.8
var _edge_push := Vector2.ZERO
## How long he's been stuck inside a hazard's rim (see _check_hazards).
var _rim_t := 0.0
const RIM_STUCK_TIME := 0.5
var _orbit_angle := 0.0
var _orbit_dir := 1.0
# Pathfinding: follow a grid path when a straight line to the target is blocked.
const PATH_REFRESH := 0.4
const SEPARATION_RADIUS := 34.0
var _path := PackedVector2Array()
var _path_i := 0
var _path_goal := Vector2.INF
var _path_t := 0.0
const PARRY_WINDOW := 0.22   # The last part of a wind-up that a slash can parry.
const PARRY_STAGGER := 1.3
var body_alarm_pending := false
var _body_look_t := 0.0
var attack_range := ATTACK_RANGE
var windup_time := WINDUP_TIME
var feint_chance := FEINT_CHANCE
var lunge_time := LUNGE_TIME
var lunge_speed := LUNGE_SPEED
var lunge_knock := LUNGE_KNOCK
var lunge_damage := 1
var recover_time := RECOVER_TIME
var shout_time := SHOUT_TIME
var shout_text := "HEY!"
## How his wind-up shows on the floor (see _draw_tell), so each kind of attack reads at a glance:
##   "lunge"   a blade-shaped wedge out to where the lunge lands, filling as the wind-up runs
##   "pounce"  a hound's jaws closing on the spot he'll land on
##   "heavy"   a wide fan: a big swing that catches you to either side
##   "ring"    the old closing ring (bosses, whose moves draw their own tells on top)
##   ""        none: the type draws its own (an aim line, a charge lane, a gust cone)
## Every melee tell GLINTS white when the parry window opens: strike on the glint.
var tell := "lunge"
var tell_color := Color(1.0, 0.6, 0.2)
var _glinted := false
## FOOTING: how firmly he's standing. Blows wear it down (a light cut a little, a heavy blow,
## a maul or a finisher a lot); a parry or a wall slam takes it all. It comes back once he's
## been left alone a moment. At zero he's OFF BALANCE for a couple of seconds: his attack is
## cut short, he stumbles about and can't strike, and a kick LAUNCHES him (much further, and
## even a Gaoler goes). Shown on the floor round his feet; bosses use their own stagger.
const FOOT_REGEN_DELAY := 1.4
const FOOT_REGEN := 1.5          # Per second, once he's been left alone.
const OFF_BALANCE_TIME := 2.2
const LAUNCH_MULT := 2.0         # A kick on a man off balance goes this much further.
var footing_max := 4.0
var footing := 4.0
var off_balance_t := 0.0
var _foot_rest := 0.0
## BRACE: hack at him with the same clumsy opener twice running and he sets his feet and
## guards: light blows from the front glance off, and each one he stops he answers with a
## quick counter. A heavy blow or a kick breaks it; so does a rhythm chain, or going round.
const BRACE_AFTER := 2
const BRACE_WINDOW := 1.6
const BRACE_TIME := 1.0
var can_brace := true
var brace_t := 0.0
var _sloppy_hits := 0
var _sloppy_t := 0.0
## Maul: for a moment after its blow, meeting a wall crushes him for crush_dmg more wounds.
var crush_t := 0.0
var crush_dmg := 0
## Having landed a blow on you, he steps back for a moment and gives you room.
const BACK_OFF_TIME := 0.9
var back_off_t := 0.0
## "Hungry" wave (WaveMods.gd): nobody drops food.
var drops_food := true
## FROZEN solid in a rimeglass burst (Throwable.gd, IceField.gd): he can't move or attack, a
## kick sends him sliding like a block of ice, and he can be grabbed and thrown. Fire breaks
## him out. The art draws its ice shell on him while frozen_t > 0.
var frozen_t := 0.0
## GRABBED (Player.gd, grab and throw): a man off balance or stunned can be picked up. He
## struggles free after hold_time; thrown, he flies, and bowls over (and hurts) whoever he
## hits. Guards sometimes leave their blade on the floor to be thrown (drops_blade).
var hold_time := 2.0
var held_by: Node = null
var _held_t := 0.0
var thrown_t := 0.0
## How high a held man is lifted off his shadow, in pixels.
const HELD_RAISE := 6.0
var drops_blade := true
var _drops_blade_now := false
## WEAPON (GuardArms.gd): what he fights with. The art reads it to pick his sprite; the profile
## changes his reach, wind-up, recovery, tell and what his blows do. Empty for hounds, bosses
## and prisoners. Main.gd picks one as he joins a wave; otherwise his kind's default.
const GuardArms = preload("res://scripts/GuardArms.gd")
const DEFAULT_ARMS := {"Enemy": "sword", "Shieldbearer": "sword", "Crossbowman": "crossbow", "Gaoler": "club", "FurnaceHand": "hammer", "RiftTouched": "glass"}
var weapon := ""
var arm_hit := 0.0        # The weapon's own length, added to how close a lunge must come.
var arm_dmg := 0          # Extra wounds per blow.
var arm_stagger := 0.0    # Seconds a blow staggers you (blunt weapons).
var arm_armour := 0       # Extra armour points a blow cracks.
var _arm_base := {}
const Grabbable = preload("res://scripts/Grabbable.gd")
const BLADE_CHANCE := 0.35
## Flinch: the sprite jolts back along a blow for a moment (purely visual).
const FLINCH_DECAY := 160.0
var _flinch := Vector2.ZERO
var _flinch_applied := Vector2.ZERO
## Whose voice: "guard", "brute" (the Gaoler) or "hound". Sounds are <voice>_<kind>.
var voice := "guard"
var alarm_radius := ALARM_RADIUS
## Multiplies every push this enemy receives. Light enemies > 1, heavy < 1.
var knock_scale := 1.0

var health := 3
var state: State = State.PATROL
var state_time := 0.0
var facing := Vector2.RIGHT
var suspicion := 0.0
var seeing := false
var last_glimpse := Vector2.ZERO
var has_shouted := false
var wary := false
var wary_waypoint_added := false
var knock_velocity := Vector2.ZERO
var knock_peak := 0.0
var pending_stun := 0.0
var stun_duration := 0.0
var knock_hits: Array = []
var embedded_bolts := 0
var patrol_index := 0
var wait_time := 0.0
var look_time := 0.0
var home := Vector2.ZERO
var target_point := Vector2.ZERO
var unseen_time := 0.0
var windup_duration := WINDUP_TIME
var lunge_dir := Vector2.ZERO
var lunge_landed := false
var stuck_time := 0.0
var detour_time := 0.0
var detour_dir := Vector2.ZERO
var hit_flash := 0.0
var cone_points := PackedVector2Array()
var player: Node2D
## Combat branch: which of the player's weapons last hurt this guard (mastery credit).
var last_weapon := ""
## Stung by wasps: attacks whoever is nearest, friend or foe.
var confused_time := 0.0
var _confuse_target: Node2D
## Grease: brief slip cooldown so a guard doesn't fall over every frame.
var _slip_cd := 0.0
const GREASE_KNOCK_MULT := 1.8
const GREASE_FRICTION_MULT := 0.4
## Fire: a burning guard panics, runs about, takes a wound every BURN_TICK and sets light
## to straw, grease and anyone he bumps into. Water puts him out.
const BURN_TIME := 3.6
const BURN_TICK := 1.0
var burn_time := 0.0
var _burn_tick := 0.0
var _panic_dir := Vector2.ZERO
var _panic_t := 0.0
## Rift lightning: metal armour conducts. Arcs jump much further to a conductive guard.
var conductive := false
## Walks through fire without a care (the Furnace hand).
var fire_immune := false
## Health pips under the feet. Bosses show a bar on the HUD instead.
var show_pips := true
var _water_goal := Vector2.INF
var _water_stuck := 0.0
var _cough_t := 0.0
var shock_flash := 0.0
var _death_cause := ""
var feet: Area2D
var sprite: Node2D
var overlay: Node2D

# --- Temperament (the wave game; see Temperament.gd) -------------------------------------------
const Temperament = preload("res://scripts/Temperament.gd")
## "", "coward", "bloodthirsty", "sly" or "sergeant".
var temperament := ""
## Bloodthirsty: a friend fell nearby. Faster, quicker to strike, for a few seconds.
var frenzy_t := 0.0
## A coward with no way out fights like a cornered rat.
var cornered := false
var _alone_t := 0.0
var _mark_flash := 0.0
var _bark_cd := 0.0
static var _last_bark_frame := -100000
const FRENZY_TIME := 5.0
const COWARD_NERVE := 170.0     # Friends this close count as help.
const COWARD_FLEE := 190.0      # Alone and you come this close: he runs.
const COWARD_HOLD := 250.0      # Otherwise he hangs back at about this distance.
const SLY_BEHIND := 120.0

func _ready() -> void:
	add_to_group("enemy")
	add_to_group("pushable")
	motion_mode = MOTION_MODE_FLOATING
	collision_layer = L.ENEMY
	collision_mask = L.ENEMY_WALK_MASK
	health = max_health
	footing = footing_max
	home = global_position
	if weapon == "":
		weapon = DEFAULT_ARMS.get(Temperament.kind_of(self), "")
	_apply_arms()
	var body_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if body_shape != null and body_shape.shape is CircleShape2D:
		body_shape.shape = body_shape.shape.duplicate()
		body_shape.shape.radius = radius
	facing = Vector2.RIGHT.rotated(deg_to_rad(facing_degrees))
	# A tiny sensor at the guard's centre. When it overlaps a hazard's inner zone, the guard falls in.
	feet = Area2D.new()
	feet.collision_layer = 0
	feet.collision_mask = L.HAZARD_ZONE
	feet.monitorable = false
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 3.0
	cs.shape = c
	feet.add_child(cs)
	add_child(feet)
	sprite = _make_sprite()
	if sprite != null:
		add_child(sprite)
		_arm_sprite()
	overlay = Node2D.new()
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)

## Leave a body behind, with the same look as this guard.
func _spawn_body() -> void:
	var b := Body.new()
	_drops_blade_now = _roll_blade_drop()
	if sprite != null:
		b.look = {"body": sprite.body, "gear": sprite.gear.duplicate(), "dyes": sprite.dyes.duplicate(), "sheet_path": sprite.sheet_path,
			"frame_size": sprite.frame_size, "lift": sprite.lift}
		if _drops_blade_now:
			b.look.gear.erase("weapon")   # It's lying beside him instead.
	b.weight = _body_weight()
	b.radius = radius
	b.position = global_position
	if _death_cause == "fire" or _death_cause == "shock":
		b.modulate = Color(0.32, 0.28, 0.26)   # Charred.
	get_parent().add_child(b)

func _body_weight() -> float:
	return BODY_WEIGHT

## The character's look. Enemy types override this.
func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	var face: String = GUARD_FACES.pick_random()
	s.body = face
	s.gear = GUARD_GEAR.duplicate()
	return s

## How his weapon looks: his weapon's id, but a sergeant's sword is the better, gilt one.
## (A Shieldbearer's spear is a short one: see Shieldbearer.gd.)
func weapon_look() -> String:
	if weapon == "sword" and temperament == Temperament.SERGEANT:
		return "sergeant"
	return weapon

## Put his weapon in his sprite's hand: the weapon layer of a layered human. Characters drawn
## as one sheet override this (a furnace hand's hammer or tongs).
func _arm_sprite() -> void:
	if sprite == null or not ("gear" in sprite) or sprite.sheet_path != "":
		return
	var g: Dictionary = sprite.gear.duplicate()
	var look := weapon_look()
	if WEAPON_LAYERS.has(look):
		g["weapon"] = WEAPON_LAYERS[look]
	else:
		g.erase("weapon")
	if g != sprite.gear:
		sprite.set_all_gear(g)

func _update_sprite(delta: float) -> void:
	if sprite == null:
		return
	# Frozen in Rimeglass (frozen_t, set by the frost mechanics): an ice shell, the pose held.
	var fz: Variant = get("frozen_t")
	if sprite.has_method("set_frozen"):
		sprite.set_frozen(clampf(float(fz) / 0.25, 0.0, 1.0) if fz != null else 0.0)
	var action := ""
	var phase := 0.0
	var atk: String = ATTACK_ANIMS.get(weapon, "strike")
	match state:
		State.WINDUP:
			action = atk; phase = 0.0                               # hold the wind-up pose
		State.LUNGE:
			action = atk; phase = 0.4 + 0.6 * clampf(state_time / lunge_time, 0.0, 1.0)
		State.RECOVER:
			action = atk; phase = 1.0
	var tumbling := state == State.KNOCKED and thrown_t > 0.0
	if held_by != null:
		action = "held"            # lifted off his feet, kicking
	elif tumbling:
		action = "tumble"          # thrown: sprawling through the air
	sprite.animate(facing, velocity.length() > 10.0, state == State.STUNNED and held_by == null, action, phase, delta)
	# Held up: the sprite rises off its shadow.
	var raise := Vector2(0, -HELD_RAISE if held_by != null else 0.0)
	sprite.position += _flinch + raise - _flinch_applied
	_flinch_applied = _flinch + raise
	if tumbling:
		# Hurled: he goes over backwards along his flight, less as he slows.
		var k := clampf(knock_velocity.length() / 500.0, 0.0, 1.0)
		sprite.rotation = clampf(knock_velocity.x / 200.0, -1.0, 1.0) * 0.9 * k
	else:
		sprite.rotation = sin(Time.get_ticks_msec() * 0.018) * 0.16 if off_balance_t > 0.0 and state != State.KNOCKED else 0.0
	var tint := Color.WHITE
	if state == State.WINDUP:
		tint = Color.WHITE.lerp(Color(1.0, 0.55, 0.25), clampf(state_time / windup_duration, 0.0, 1.0))
	elif state == State.STUNNED:
		tint = Color(0.65, 0.7, 1.0)
	if frenzy_t > 0.0 and state != State.WINDUP:
		tint = tint * Color(1.15, 0.85, 0.85)
	if burn_time > 0.0:
		tint = Color(1.0, 0.6, 0.4)
	if shock_flash > 0.0 and fmod(shock_flash, 0.1) < 0.05:
		tint = Color(0.7, 1.6, 1.4)
	if hit_flash > 0.0:
		tint = Color(2.0, 2.0, 2.0)
	sprite.set_tint(tint)

# --- Public API used by weapons, props and noise ---------------------------------

func is_dying() -> bool:
	return state == State.DYING

func is_unaware() -> bool:
	return state == State.PATROL or state == State.INVESTIGATE

## Lethal damage. Weapon hits on unaware guards kill outright (`allow_sneak`);
## hits on stunned guards do double damage.
func take_damage(amount: int, cause: String, allow_sneak: bool = true) -> void:
	if state == State.DYING:
		return
	if allow_sneak and is_unaware():
		_die("sneak")
		return
	if state == State.STUNNED:
		amount *= 2
	health -= amount
	hit_flash = 0.12
	if health <= 0:
		_die(cause)
	else:
		_voice("hurt")

## A physics push. `stun` seconds of stun begin when the guard stops sliding.
## `impact` is true when the push comes from a body crashing into this one
## (a chain hit or a crate), rather than from a kick, rock or weapon.
func apply_knockback(impulse: Vector2, stun: float, impact: bool = false) -> void:
	if state == State.DYING:
		return
	_apply_push(impulse * knock_scale, stun)

func _apply_push(impulse: Vector2, stun: float) -> void:
	if state == State.STUNNED:
		impulse *= STUNNED_KNOCK_BONUS
	if in_grease():
		impulse *= GREASE_KNOCK_MULT
	if state != State.KNOCKED:
		knock_hits.clear()
		knock_peak = 0.0
	if impulse.length() > knock_velocity.length():
		knock_velocity = impulse
	else:
		knock_velocity += impulse * 0.5
	knock_peak = maxf(knock_peak, knock_velocity.length())
	pending_stun = maxf(pending_stun, stun)
	wary = true
	set_deferred("collision_mask", L.ENEMY_KNOCK_MASK)
	_set_state(State.KNOCKED)

func hear_noise(pos: Vector2, radius: float) -> void:
	if not is_unaware():
		return
	if global_position.distance_to(pos) > radius:
		return
	if state == State.PATROL:
		Fx.popup(self, global_position + Vector2(0, -30), "?", Color(1.0, 0.85, 0.3))
		_voice("huh", -4.0)
	_investigate(pos)

func hear_alarm(source: Node, pos: Vector2, radius: float, target: Vector2) -> void:
	if source == self or not is_unaware():
		return
	if global_position.distance_to(pos) > radius:
		return
	Fx.popup(self, global_position + Vector2(0, -30), "!", Color(1.0, 0.35, 0.3))
	has_shouted = true   # Responders don't raise a second alarm.
	wary = true
	_set_state(State.ALERT)
	suspicion = 1.0
	unseen_time = 0.0
	target_point = target

# --- Main loop -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.DYING:
		return
	if held_by != null:
		_be_held(delta)
		return
	state_time += delta
	squad_spot_age += delta
	hit_flash = maxf(hit_flash - delta, 0.0)
	_flinch = _flinch.move_toward(Vector2.ZERO, FLINCH_DECAY * delta)
	crush_t = maxf(crush_t - delta, 0.0)
	thrown_t = maxf(thrown_t - delta, 0.0)
	if frozen_t > 0.0:
		frozen_t = maxf(frozen_t - delta, 0.0)
		if frozen_t > 0.0:
			if state != State.STUNNED and state != State.KNOCKED:
				_set_state(State.STUNNED)
			if state == State.STUNNED:
				stun_duration = state_time + frozen_t   # Held fast until the ice lets go.
	back_off_t = maxf(back_off_t - delta, 0.0)
	_update_footing(delta)
	frenzy_t = maxf(frenzy_t - delta, 0.0)
	_mark_flash = maxf(_mark_flash - delta, 0.0)
	_bark_cd = maxf(_bark_cd - delta, 0.0)
	_slip_cd = maxf(_slip_cd - delta, 0.0)
	if confused_time > 0.0:
		confused_time -= delta
	shock_flash = maxf(shock_flash - delta, 0.0)
	if burn_time > 0.0:
		_burn(delta)
		if state == State.DYING:
			return
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player") as Node2D

	if state == State.KNOCKED:
		_do_knocked(delta)
	elif state == State.CHARGE:
		_do_special(delta)
	else:
		match state:
			State.PATROL:
				_do_patrol(delta)
			State.INVESTIGATE:
				_do_investigate(delta)
			State.SHOUT:
				_do_shout(delta)
			State.ALERT:
				if burn_time > 0.0:
					_do_panic(delta)
				elif confused_time > 0.0:
					_do_confused(delta)
				else:
					_do_chase(delta)
				_try_slip()
			State.WINDUP:
				velocity = Vector2.ZERO
				if confused_time > 0.0 and is_instance_valid(_confuse_target):
					_face_dir((_confuse_target.global_position - global_position).normalized(), delta, 10.0)
				elif _player_alive():
					_face_dir((player.global_position - global_position).normalized(), delta, 10.0)
				if not _glinted and in_parry_window():
					_glint()
				if state_time >= windup_duration:
					if confused_time > 0.0:
						lunge_dir = facing
						lunge_landed = false
						_set_state(State.LUNGE)
					else:
						_start_attack()
			State.LUNGE:
				velocity = lunge_dir * lunge_speed
				_try_land_lunge()
				if state_time >= lunge_time:
					_set_state(State.RECOVER)
			State.RECOVER:
				velocity = velocity.move_toward(Vector2.ZERO, 2500.0 * delta)
				if state_time >= recover_time:
					_after_recover()
			State.STUNNED:
				velocity = Vector2.ZERO
				if state_time >= stun_duration:
					_wake_alert()
		var wanted := velocity
		move_and_slide()
		_track_stuck(wanted, delta)
		_check_hazards()
	# Vision cones are a stealth mechanic. In the wave game every hunter already knows where
	# you are, so they have none (and cast no rays for one).
	if hunting:
		cone_points.clear()
	else:
		_update_cone()
	_update_sprite(delta)
	queue_redraw()
	overlay.queue_redraw()

## A sound from this guard's throat ("hurt", "die", "shout", "huh", "burn", "fall", "cough").
## Hounds and brutes fall back to the nearest thing they have.
const VOICE_ALIAS := {
	"hound_hurt": "hound_yelp", "hound_shout": "hound_bark", "hound_fall": "hound_die", "hound_burn": "hound_die",
	"hound_huh": "hound_sniff", "hound_cough": "hound_sniff", "brute_shout": "brute_roar", "brute_fall": "brute_die", "brute_burn": "brute_roar",
	"brute_huh": "guard_huh", "brute_cough": "guard_cough",
}
func _voice(kind: String, volume_db: float = 0.0) -> void:
	var s: String = voice + "_" + kind
	s = VOICE_ALIAS.get(s, s)
	if Sfx.exists(s):
		Sfx.play(self, s, Vector2.INF, volume_db, 0.8 if voice == "brute" and s.begins_with("guard") else 1.0)

func _set_state(s: State) -> void:
	if s == State.LUNGE and state != State.LUNGE:
		Sfx.play(self, "swing", Vector2.INF, -5.0, 0.85)
	state = s
	state_time = 0.0
	stuck_time = 0.0
	_glinted = false

func _player_alive() -> bool:
	return player != null and is_instance_valid(player) and not player.is_dead

## Into the chase. The guard shouts first if it hasn't yet and can see the player.
func _wake_alert() -> void:
	_set_state(State.ALERT)
	suspicion = 1.0
	unseen_time = 0.0
	wary = true
	if _player_alive():
		target_point = player.global_position

func _investigate(pos: Vector2) -> void:
	target_point = pos
	look_time = INVESTIGATE_LOOK_TIME
	_set_state(State.INVESTIGATE)

# --- Senses ----------------------------------------------------------------------

func _sight_range(alerted: bool) -> float:
	var r := vision_range * (WARY_RANGE_MULT if wary else 1.0)
	return r * (1.4 if alerted else 1.0)

func _can_see_player(alerted: bool) -> bool:
	if not _player_alive():
		return false
	# Steam: nobody sees into a cloud or out of one, except right up close.
	if Fx.in_steam(self, global_position) or Fx.in_steam(self, player.global_position):
		return global_position.distance_to(player.global_position) <= 40.0
	if hunting:
		return true
	var to := player.global_position - global_position
	var dist := to.length()
	if dist > close_sense and dist > _sight_range(alerted) * _light_factor(alerted):
		return false
	if dist <= close_sense and close_sense_through_walls:
		return true
	if not alerted and dist > close_sense:
		if absf(facing.angle_to(to)) > deg_to_rad(vision_angle_degrees) * 0.5:
			return false
	return _line_clear(player.global_position, _cover_mask())

## How well the player can be seen where they stand: 1 in full light, less in darkness.
func _light_factor(alerted: bool) -> float:
	var l = player.get("light_level")
	if l == null:
		return 1.0
	return lerpf(DARK_SIGHT_MULT_ALERTED if alerted else DARK_SIGHT_MULT, 1.0, l)

## Combat mode: start hunting the player straight away.
func start_hunting() -> void:
	hunting = true
	wary = true
	has_shouted = true
	# Hunters are faster and meaner than patrolling guards.
	windup_time *= 0.85
	recover_time *= 0.7
	chase_speed *= 1.2
	lunge_speed *= 1.1
	feint_chance = maxf(feint_chance, 0.25)
	combo_chance = 0.35
	if not _arm_base.is_empty():
		# The same for his unarmed stats, so arming him later (arm()) keeps the hunter's edge.
		_arm_base.windup_time *= 0.85
		_arm_base.recover_time *= 0.7
		_arm_base.lunge_speed *= 1.1
		_arm_base.feint_chance = maxf(_arm_base.feint_chance, 0.25)
	_orbit_angle = randf() * TAU
	_orbit_dir = 1.0 if randf() < 0.5 else -1.0
	_wake_alert()

## Can a slash right now parry this enemy's attack? `bonus` widens the window
## (the skillet and the duellist's sword parry much earlier in the wind-up).
func can_be_parried(bonus: float = 0.0) -> bool:
	if state == State.WINDUP:
		return windup_duration - state_time <= PARRY_WINDOW + bonus
	return state == State.LUNGE and not lunge_landed

## Staggered by a parry: knocked back a little and left open. A riposte also hurts.
func parry(from_dir: Vector2, riposte: bool = false) -> void:
	if riposte:
		take_damage(2, "blade", false)
		if state == State.DYING:
			return
	_apply_push(from_dir * (420.0 if riposte else 180.0), PARRY_STAGGER)
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "STAGGERED", Color(0.75, 0.8, 1.0))
	_lose_footing(from_dir, false, PARRY_STAGGER)

## Stung by wasps: for `t` seconds, attack whoever is nearest, friend or foe.
func confuse(t: float) -> void:
	if state == State.DYING:
		return
	confused_time = maxf(confused_time, t)
	_confuse_target = null
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "STUNG!", Color(1.0, 0.85, 0.2))
	_voice("hurt")
	if is_unaware() or state == State.SHOUT:
		has_shouted = true
		_set_state(State.ALERT)

func _do_confused(delta: float) -> void:
	# Lash out at the nearest body: another guard if one is close, else the player.
	if not is_instance_valid(_confuse_target) or _confuse_target.is_dying() or randf() < delta * 0.5:
		_confuse_target = null
		var best := INF
		for o in get_tree().get_nodes_in_group("enemy"):
			if o == self or o.is_dying():
				continue
			var d := global_position.distance_to(o.global_position)
			if d < best:
				best = d
				_confuse_target = o
		if _confuse_target == null or best > 300.0:
			_confuse_target = player if _player_alive() else null
	if _confuse_target == null:
		velocity = Vector2.ZERO
		return
	var to := _confuse_target.global_position
	if _confuse_target != player and global_position.distance_to(to) <= attack_range + 6.0:
		_face_dir((to - global_position).normalized(), delta, 20.0)
		_begin_windup(windup_time * 0.8)
		return
	if _confuse_target == player:
		_do_chase(delta)
		return
	_move_toward(to, chase_speed, delta)

## Catch fire (or keep burning).
func ignite() -> void:
	if state == State.DYING or _in_water():
		return
	if frozen_t > 0.0:
		# The fire melts him out of the ice (and that's all it does).
		frozen_t = 0.0
		stun_duration = minf(stun_duration, state_time)
		Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "THAWED", Color(0.8, 0.92, 1.0))
		Sfx.play(self, "quench", Vector2.INF, -4.0)
		return
	if burn_time <= 0.0:
		_burn_tick = BURN_TICK * 0.6
		Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "ON FIRE!", Color(1.0, 0.55, 0.2))
		Sfx.play(self, "catch_fire")
		_voice("burn")
		_panic_t = 0.0
		if is_unaware() or state == State.SHOUT or state == State.WINDUP or state == State.RECOVER:
			has_shouted = true
			_set_state(State.ALERT)
	burn_time = BURN_TIME

func extinguish_fire() -> void:
	if burn_time <= 0.0:
		return
	burn_time = 0.0
	_water_goal = Vector2.INF
	if _in_water():
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null:
			field.steam_at(global_position, 30.0)
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "hiss", Color(0.75, 0.8, 0.85))
	Sfx.play(self, "douse")
	Fx.ring(self, global_position, 22.0, Color(0.8, 0.85, 0.9, 0.8))

func _in_water() -> bool:
	if Fx.frozen_at(self, global_position):
		return false
	var f := Fx.floor_at(self, global_position)
	return f != null and f.material_at(global_position) == "water"

func _burn(delta: float) -> void:
	if _in_water():
		extinguish_fire()
		return
	burn_time -= delta
	_burn_tick -= delta
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.touch(global_position)   # Straw and grease under a burning man go up.
	# Anyone he runs into catches too.
	for o in get_tree().get_nodes_in_group("enemy"):
		if o != self and not o.is_dying() and o.burn_time <= 0.0 \
				and o.global_position.distance_to(global_position) <= radius + o.radius + 6.0:
			o.ignite()
	if _burn_tick <= 0.0:
		_burn_tick = BURN_TICK
		take_damage(1, "fire", false)

## Burning: no thought of fighting, just running about trying to put it out.
func _do_panic(delta: float) -> void:
	# Run for the nearest puddle if there's one close enough; otherwise flail about.
	if _water_goal == Vector2.INF and _panic_t <= 0.0:
		var f := Fx.floor_at(self, global_position)
		if f != null:
			_water_goal = f.nearest_water(global_position, 320.0)
			_water_stuck = 0.0
	if _water_goal != Vector2.INF:
		_move_toward(_water_goal, chase_speed * 1.15, delta)
		_water_stuck = _water_stuck + delta if get_real_velocity().length() < 20.0 else 0.0
		if global_position.distance_to(_water_goal) < 10.0 or _water_stuck > 0.4:
			_water_goal = Vector2.INF   # There (or stuck): flail for a moment, then look again.
			_panic_t = 0.6
		return
	_panic_t -= delta
	if _panic_t <= 0.0 or get_slide_collision_count() > 0:
		_panic_t = randf_range(0.35, 0.7)
		var away := Vector2.ZERO
		if _player_alive():
			away = (global_position - player.global_position).normalized() * 0.5
		_panic_dir = (Vector2.from_angle(randf() * TAU) + away).normalized()
	velocity = _panic_dir * chase_speed * 1.1
	facing = facing.slerp(_panic_dir, minf(1.0, delta * 12.0))

## Struck by Rift lightning: hurt and stunned stiff.
func shock(stun: float, dmg: int = 1) -> void:
	if state == State.DYING:
		return
	shock_flash = 0.5
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "ZAP!", Color(0.56, 0.88, 0.78))
	Sfx.play(self, "zap")
	take_damage(dmg, "shock", false)
	if state == State.DYING:
		return
	knock_velocity = Vector2.ZERO
	pending_stun = 0.0
	set_deferred("collision_mask", L.ENEMY_WALK_MASK)
	stun_duration = maxf(stun, stun_duration - state_time if state == State.STUNNED else 0.0)
	_set_state(State.STUNNED)

func in_grease() -> bool:
	if frozen_t > 0.0 or Fx.frozen_at(self, global_position):
		return true   # Rimeglass ice (or frozen solid) is as slick as oil.
	for g in get_tree().get_nodes_in_group("grease"):
		if g.contains(global_position):
			return true
	return false

## Hurrying across grease: down he goes.
func _try_slip() -> void:
	if _slip_cd > 0.0 or velocity.length() < 60.0 or not in_grease():
		return
	_slip_cd = 1.6
	if randf() < 0.6:
		Fx.popup(self, global_position + Vector2(0, -30), "SLIP", Color(0.85, 0.8, 0.5))
		Sfx.play(self, "slip")
		_apply_push(velocity.normalized() * 160.0, 0.7)

## Is an attack about to land (used for perfect dodges)?
func attack_imminent() -> bool:
	return can_be_parried() or state == State.CHARGE

## Unaware guards notice bodies in their vision cone. Bodies in darkness are only spotted up close.
func _look_for_bodies(delta: float) -> bool:
	_body_look_t -= delta
	if _body_look_t > 0.0:
		return false
	_body_look_t = BODY_LOOK_INTERVAL
	for b in get_tree().get_nodes_in_group("body"):
		if b.discovered:
			continue
		var to: Vector2 = b.global_position - global_position
		var dist := to.length()
		var reach := _sight_range(false) * lerpf(DARK_SIGHT_MULT, 1.0, b.light)
		if dist > reach:
			continue
		if dist > close_sense and absf(facing.angle_to(to)) > deg_to_rad(vision_angle_degrees) * 0.5:
			continue
		if not _line_clear(b.global_position, L.SIGHT_MASK):
			continue
		b.discovered = true
		body_alarm_pending = true
		wary = true
		Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "!?", Color(1.0, 0.6, 0.3))
		_investigate(b.global_position)
		return true
	return false

## At the body: shout, and bring every guard in earshot to search the area.
func _raise_body_alarm() -> void:
	body_alarm_pending = false
	velocity = Vector2.ZERO
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "BODY!", Color(1.0, 0.35, 0.3))
	_voice("shout")
	Fx.alarm(self, global_position, BODY_ALARM_RADIUS, target_point)
	look_time = INVESTIGATE_LOOK_TIME * 2.0
	state_time = 6.0   # Stay here and look around.

## A guard checking out a noise relights any doused torch it finds there.
func _try_relight() -> void:
	for t in get_tree().get_nodes_in_group("torch"):
		if not t.lit and global_position.distance_to(t.global_position) <= RELIGHT_REACH:
			t.relight()

## Tall walls always block sight. Low cover (crates, barricades) only hides a crouching player.
func _cover_mask() -> int:
	return L.SIGHT_MASK if player.get("crouching") else L.WORLD

func _line_clear(to_pos: Vector2, mask: int = L.SIGHT_MASK) -> bool:
	var q := PhysicsRayQueryParameters2D.create(global_position, to_pos, mask)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()

## Fill or drain the suspicion meter. Returns true when the guard has noticed the player.
func _update_suspicion(delta: float) -> bool:
	seeing = _can_see_player(false)
	if seeing:
		last_glimpse = player.global_position
		var dist := global_position.distance_to(player.global_position)
		if dist <= close_sense:
			suspicion = 1.0
		else:
			var reach := maxf(_sight_range(false) * _light_factor(false), close_sense + 1.0)
			var t := clampf((dist - close_sense) / (reach - close_sense), 0.0, 1.0)
			var notice_time := lerpf(NOTICE_TIME_NEAR, NOTICE_TIME_FAR, t)
			if wary:
				notice_time *= WARY_NOTICE_MULT
			if player.get("crouching"):
				notice_time *= CROUCH_NOTICE_MULT
			if player.has_method("notice_multiplier"):
				notice_time *= player.notice_multiplier(dist, wary, fooled_by_looks)
			suspicion += delta / notice_time
	else:
		suspicion = maxf(suspicion - SUSPICION_DECAY * delta, 0.0)
	if suspicion >= 1.0:
		_wake_alert()
		return true
	return false

# --- Behaviours ------------------------------------------------------------------

## Is the way to `p` clear for a body this wide? (Three rays: centre and both shoulders.)
## Burning ground counts as in the way (unless he's fireproof, or already alight).
func _clear_walk(p: Vector2) -> bool:
	if _fears_fire():
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null and field.line_burning(global_position, p):
			return false
	var space := get_world_2d().direct_space_state
	var to := p - global_position
	if to.length() < 1.0:
		return true
	var side := to.normalized().orthogonal() * (radius - 2.0)
	for off in [Vector2.ZERO, side, -side]:
		var q := PhysicsRayQueryParameters2D.create(global_position + off, p + off, L.WORLD | L.LOW_WALL | L.HAZARD_EDGE)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	return true

## Where to head next on the way to `target`: straight there if the way is clear,
## otherwise the next point on a path round whatever is in the way.
func _steer_point(target: Vector2, delta: float) -> Vector2:
	if _clear_walk(target):
		_path = PackedVector2Array()
		return target
	var nav := get_tree().get_first_node_in_group("nav")
	if nav == null:
		return target
	_path_t -= delta
	if _path.is_empty() or _path_t <= 0.0 or _path_goal.distance_to(target) > 24.0:
		_path = nav.find_path(global_position, target)
		_path_i = 0
		_path_goal = target
		_path_t = PATH_REFRESH
	# Skip waypoints already reached, and any we can cut straight to.
	while _path_i < _path.size() - 1 and (global_position.distance_to(_path[_path_i]) < 10.0 or _clear_walk(_path[_path_i + 1])):
		_path_i += 1
	return _path[_path_i] if _path_i < _path.size() else target

## Keep a little space from other enemies so they don't stack into one blob.
func _separation() -> Vector2:
	var push := Vector2.ZERO
	for e in get_tree().get_nodes_in_group("enemy"):
		if e == self or e.is_dying():
			continue
		var d: Vector2 = global_position - e.global_position
		var l := d.length()
		if l > 0.01 and l < SEPARATION_RADIUS:
			push += d / l * (1.0 - l / SEPARATION_RADIUS)
	return push

func _move_toward(target: Vector2, speed: float, delta: float) -> void:
	var to := target - global_position
	if to.length() < 4.0:
		velocity = Vector2.ZERO
		return
	if frenzy_t > 0.0:
		speed *= 1.3
	if off_balance_t > 0.0:
		speed *= 0.55   # Stumbling.
	var dir := (_steer_point(target, delta) - global_position).normalized()
	dir = (dir + _separation() * 0.8 + _danger_push() * 1.8).normalized()
	if Fx.in_steam(self, global_position):
		speed *= 0.55   # Groping blind through the steam.
		_cough_t -= delta
		if _cough_t <= 0.0:
			_cough_t = randf_range(1.2, 2.2)
			Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "*cough*", Color(0.85, 0.88, 0.9))
			_voice("cough", -3.0)
	if detour_time > 0.0:
		detour_time -= delta
		dir = (dir + detour_dir * 1.5).normalized()
	velocity = dir * speed
	_face_dir(to.normalized(), delta, 6.0)

func _fears_fire() -> bool:
	return not fire_immune and burn_time <= 0.0

## Keep out of trouble: fire on the ground, live steam jets, and (when hunting you) the
## braziers, coils and valves you could kick at him, pit edges, and where a friend just died.
## The bloodthirsty don't watch their footing.
func _danger_push() -> Vector2:
	var push := Vector2.ZERO
	if hunting and temperament != Temperament.BLOODTHIRSTY:
		if (Engine.get_physics_frames() + get_instance_id()) % 4 == 0:
			_edge_push = Vector2.ZERO
			for k in 8:
				var dir := Vector2.from_angle(TAU * k / 8.0)
				if Fx.hazard_at(self, global_position + dir * 38.0) != "":
					_edge_push -= dir
			var squad := get_tree().get_first_node_in_group("squad")
			if squad != null:
				_edge_push += squad.danger_push(global_position) * 1.5
		push += _edge_push * 0.6
	if _fears_fire():
		var field := get_tree().get_first_node_in_group("fire_field")
		if field != null:
			push += field.repel(global_position)
	for k in get_tree().get_nodes_in_group("kickable"):
		var d: Vector2 = global_position - k.global_position
		var l := maxf(d.length(), 1.0)
		if k.has_method("in_jet") and k.jetting():
			if l < k.JET_LENGTH + 30.0:
				var side: Vector2 = k.vent.orthogonal()
				push += side * signf(side.dot(d) + 0.01) * 1.5
		elif hunting and temperament != Temperament.BLOODTHIRSTY and l < 48.0 and (k.get("charged") == true or (k.get("lit") == true and k.get("tipped") == false)):
			push += d / l * (1.0 - l / 48.0)
	return push

func _face_dir(dir: Vector2, delta: float, rate: float) -> void:
	if dir == Vector2.ZERO:
		return
	facing = facing.slerp(dir, minf(1.0, rate * delta)).normalized()

## Notices when the guard is pushing against something and steps sideways.
func _track_stuck(wanted: Vector2, delta: float) -> void:
	if wanted.length() < 10.0:
		stuck_time = 0.0
		return
	if get_real_velocity().length() < wanted.length() * 0.3:
		stuck_time += delta
	else:
		stuck_time = maxf(stuck_time - delta, 0.0)
	if stuck_time >= STUCK_TIME:
		stuck_time = 0.0
		if state == State.PATROL and not patrol_points.is_empty():
			patrol_index = (patrol_index + 1) % patrol_points.size()
		else:
			detour_dir = wanted.normalized().orthogonal() * (1.0 if randf() < 0.5 else -1.0)
			detour_time = DETOUR_TIME

func _patrol_speed() -> float:
	return walk_speed * (WARY_SPEED_MULT if wary else 1.0)

func _do_patrol(delta: float) -> void:
	if _update_suspicion(delta):
		return
	if _look_for_bodies(delta):
		return
	if seeing:
		# "What was that?" Stop and stare while suspicion builds.
		velocity = Vector2.ZERO
		_face_dir((player.global_position - global_position).normalized(), delta, 5.0)
		return
	if suspicion >= SUSPICION_INVESTIGATE:
		_investigate(last_glimpse)
		return
	if _on_patrol_tick(delta):
		return
	if patrol_points.is_empty():
		_move_toward(home, _patrol_speed(), delta)
		if global_position.distance_to(home) < 6.0:
			if wary:
				facing = facing.rotated(1.2 * delta)
			else:
				_face_dir(Vector2.RIGHT.rotated(deg_to_rad(facing_degrees)), delta, 4.0)
		return
	if wait_time > 0.0:
		wait_time -= delta
		velocity = Vector2.ZERO
		if wary:
			facing = facing.rotated(2.5 * delta)   # Sweep the area.
		return
	var target := patrol_points[patrol_index]
	if global_position.distance_to(target) < 8.0:
		patrol_index = (patrol_index + 1) % patrol_points.size()
		wait_time = WARY_PAUSE if wary else PATROL_PAUSE
		velocity = Vector2.ZERO
	else:
		_move_toward(target, _patrol_speed(), delta)

func _do_investigate(delta: float) -> void:
	if _update_suspicion(delta):
		return
	if not body_alarm_pending and _look_for_bodies(delta):
		return
	if seeing:
		velocity = Vector2.ZERO
		_face_dir((player.global_position - global_position).normalized(), delta, 5.0)
		target_point = last_glimpse
		return
	# Walk to the spot (give up after a few seconds if blocked), then look around.
	# Close enough? (Things like braziers are solid, so "right next to it" counts.)
	var arrive_dist := 40.0 if get_real_velocity().length() < 20.0 and state_time > 0.3 else 12.0
	if global_position.distance_to(target_point) > arrive_dist and state_time < 6.0:
		_move_toward(target_point, _investigate_speed(), delta)
	elif body_alarm_pending:
		_raise_body_alarm()
	elif _on_arrived():
		return
	else:
		velocity = Vector2.ZERO
		_try_relight()
		facing = facing.rotated(2.0 * delta)
		look_time -= delta
		if look_time <= 0.0:
			_return_to_patrol()

func _return_to_patrol() -> void:
	suspicion = 0.0
	has_shouted = false
	wait_time = 0.0
	if wary and not wary_waypoint_added:
		# Widen the patrol to cover where the intruder was last seen.
		wary_waypoint_added = true
		if patrol_points.is_empty():
			patrol_points = PackedVector2Array([home, target_point])
		else:
			patrol_points.insert(patrol_index, target_point)
	_set_state(State.PATROL)

func _do_shout(delta: float) -> void:
	velocity = Vector2.ZERO
	if _player_alive():
		_face_dir((player.global_position - global_position).normalized(), delta, 10.0)
	if state_time >= shout_time:
		has_shouted = true
		Fx.popup(self, global_position + Vector2(0, -30), shout_text, Color(1.0, 0.35, 0.3))
		_voice("shout")
		Fx.alarm(self, global_position, alarm_radius, player.global_position if _player_alive() else target_point)
		_set_state(State.ALERT)

func _do_chase(delta: float) -> void:
	if not _player_alive():
		_return_to_patrol()
		return
	if hunting and _temper_chase(delta):
		return
	if _can_see_player(true):
		target_point = player.global_position
		unseen_time = 0.0
		if not has_shouted:
			velocity = Vector2.ZERO
			_set_state(State.SHOUT)
			return
		if hunting and not ranged and not has_token and global_position.distance_to(player.global_position) > attack_range * 0.8:
			_orbit(delta)
			return
		if back_off_t > 0.0 and hunting:
			_back_off(delta)
			return
		if off_balance_t <= 0.0 and not _player_grace() and _choose_attack():
			return
	else:
		unseen_time += delta
		if unseen_time >= LOSE_TRACK_TIME:
			_investigate(target_point)
			return
	_move_toward(target_point, chase_speed, delta)

## Waiting for an attack slot: go to the spot the squad gave him (a flank, a cut-off, a place
## in the ring); without orders, circle the player at a distance like a pack.
func _orbit(delta: float) -> void:
	if squad_role != "" and squad_spot != Vector2.INF and squad_spot_age < SPOT_FRESH:
		if global_position.distance_to(squad_spot) > 10.0:
			# Go round the player, never through him: step round the circle a bit at a time.
			var c: Vector2 = player.global_position
			var my_a := (global_position - c).angle()
			var to_a := (squad_spot - c).angle()
			var r := maxf(squad_spot.distance_to(c), 100.0)
			var step := clampf(angle_difference(my_a, to_a), -0.7, 0.7)
			var goal := squad_spot if absf(angle_difference(my_a, to_a)) < 0.7 else c + Vector2.from_angle(my_a + step) * r
			_move_toward(goal, chase_speed * (0.95 if squad_role == "flank" else 0.85), delta)
		else:
			velocity = Vector2.ZERO
		_face_dir((player.global_position - global_position).normalized(), delta, 8.0)
		return
	_orbit_angle += _orbit_dir * 0.6 * delta
	var spot := player.global_position + Vector2.RIGHT.rotated(_orbit_angle) * ORBIT_RADIUS
	_move_toward(spot, chase_speed * 0.8, delta)
	_face_dir((player.global_position - global_position).normalized(), delta, 8.0)

## After an attack: sometimes straight into a quick second strike.
func _after_recover() -> void:
	if hunting and has_token and off_balance_t <= 0.0 and not _player_grace() and _player_alive() and randf() < combo_chance \
			and global_position.distance_to(player.global_position) <= attack_range + 12.0:
		velocity = Vector2.ZERO
		windup_duration = windup_time * 0.6
		_set_state(State.WINDUP)
		return
	_set_state(State.ALERT)

func _try_land_lunge() -> void:
	if lunge_landed:
		return
	if confused_time > 0.0:
		# Stung: the lunge lands on whoever is in the way, guards included.
		for o in get_tree().get_nodes_in_group("enemy"):
			if o != self and not o.is_dying() and global_position.distance_to(o.global_position) < radius + o.radius + 8.0:
				lunge_landed = true
				o.take_damage(lunge_damage, "friendly", false)
				if not o.is_dying():
					o.apply_knockback(lunge_dir * lunge_knock * 0.8, 0.3)
				Fx.popup(o, o.global_position + Vector2(0, -36), "FRIENDLY FIRE", Color(1.0, 0.7, 0.4))
				Sfx.play(o, "hit_flesh")
				return
	if not _player_alive():
		return
	if global_position.distance_to(player.global_position) < radius + 12.0 + 8.0 + arm_hit:
		lunge_landed = true
		if arm_armour > 0 and player.has_method("crack_armour"):
			player.crack_armour(arm_armour)
		var before: int = player.health + int(player.get("armor") if player.get("armor") != null else 0)
		player.take_damage(lunge_damage + backstab_bonus() + arm_dmg, global_position, lunge_knock)
		var after: int = player.health + int(player.get("armor") if player.get("armor") != null else 0)
		if arm_stagger > 0.0 and after < before and player.has_method("stagger"):
			player.stagger(arm_stagger)
		back_off_t = BACK_OFF_TIME

# --- Hooks for enemy types --------------------------------------------------------

## Called each patrol tick when the guard has nothing better to do. Return true if handled.
func _on_patrol_tick(_delta: float) -> bool:
	return false

## Called when an investigation reaches its spot. Return true to keep going instead of looking around.
func _on_arrived() -> bool:
	return false

func _investigate_speed() -> float:
	return walk_speed * 1.4

## Decide whether to attack now (the player is in sight). Return true if an attack started.
func _choose_attack() -> bool:
	if global_position.distance_to(target_point) > attack_range:
		return false
	_begin_windup(windup_time)
	return true

func _begin_windup(base_time: float) -> void:
	velocity = Vector2.ZERO
	windup_duration = base_time * (0.75 if frenzy_t > 0.0 else 1.0)
	if hunting and temperament != Temperament.SERGEANT and _sergeant_near():
		windup_duration *= 0.9   # Under the sergeant's eye.
	if hunting and _player_alive() and player.has_method("is_open") and player.is_open():
		# You're open (a chain's last hit, a heavy blow, a whiff): they pounce, no feints.
		windup_duration *= 0.75 if temperament == Temperament.SLY else 0.9
		_set_state(State.WINDUP)
		return
	if randf() < feint_chance:
		windup_duration += randf_range(FEINT_EXTRA_MIN, FEINT_EXTRA_MAX)
	_set_state(State.WINDUP)

## Called when the wind-up finishes.
func _start_attack() -> void:
	lunge_dir = facing
	lunge_landed = false
	_set_state(State.LUNGE)

## Movement for the CHARGE state (enemy types that charge).
func _do_special(_delta: float) -> void:
	_set_state(State.ALERT)

func _do_knocked(delta: float) -> void:
	# The knocked mask (no pit rims) is set deferred when the push lands; make sure it's on
	# before the first slide, or a man kicked from right at the edge bounces off the rim.
	if collision_mask != L.ENEMY_KNOCK_MASK:
		collision_mask = L.ENEMY_KNOCK_MASK
	var speed_before := knock_velocity.length()
	velocity = knock_velocity
	move_and_slide()
	var slammed := false
	var chained := false
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var other = col.get_collider()
		# Sent flying into a Rift coil or a brazier: it goes off, or over.
		if other is Node and other.get_parent() != null and speed_before > 250.0:
			var thing: Node = other.get_parent()
			if thing.has_method("shot"):
				thing.shot(self)
			elif thing.has_method("kicked") and thing.is_in_group("torch"):
				thing.kicked(knock_velocity, self)
		if other is Node and other.has_method("apply_knockback"):
			if other != self and not knock_hits.has(other) and not other.is_dying():
				knock_hits.append(other)
				other.apply_knockback(knock_velocity * CHAIN_TRANSFER, 0.4, true)
				if thrown_t > 0.0 and other.is_in_group("enemy"):
					# Thrown into his friends: they're bowled over, and it hurts.
					other.take_damage.call_deferred(1, "crush", false)
					if other.has_method("unsettle"):
						other.unsettle(2.0, knock_velocity)
				if "knock_hits" in other:
					other.knock_hits.append(self)
				knock_velocity *= 0.3
				chained = true
				if other.is_in_group("enemy"):
					Fx.popup(other, other.global_position + Vector2(0, -28), "CHAIN", Color(1.0, 0.6, 0.25))
					Sfx.play(other, "hit_blunt", Vector2.INF, -2.0)
		elif other is StaticBody2D and speed_before >= WALL_SLAM_SPEED and not slammed:
			slammed = true
			pending_stun = maxf(pending_stun, WALL_SLAM_STUN)
			_lose_footing(Vector2.ZERO, false, pending_stun)
			if crush_t > 0.0 and crush_dmg > 0:
				crush_t = 0.0
				take_damage.call_deferred(crush_dmg, "crush", false)
				Fx.popup(self, global_position + Vector2(0, -42), "CRUSHED", Color(1.0, 0.55, 0.4))
				Fx.sparks(self, global_position + Vector2(0, -10), col.get_normal(), "blunt")
				Sfx.play(self, "smash", Vector2.INF, -4.0, 0.9)
			var pl := get_tree().get_first_node_in_group("player")
			if pl != null and "upgrades" in pl and pl.upgrades.has("wallslam"):
				pending_stun *= 2.0   # Wall slam: down for longer, and it hurts.
				take_damage.call_deferred(1, "crush", false)
			knock_velocity = knock_velocity.bounce(col.get_normal()) * 0.25
			Fx.popup(self, global_position + Vector2(0, -28), "SLAM", Color(0.9, 0.9, 0.9))
			Sfx.play(self, "slam")
			Fx.shake(self, 5.0)
			Fx.hitstop(self, 0.08, 0.05)
	if not slammed and not chained:
		knock_velocity = velocity
	knock_velocity = knock_velocity.move_toward(Vector2.ZERO, KNOCK_FRICTION * (GREASE_FRICTION_MULT if in_grease() else 1.0) * delta)
	_check_hazards()
	if state == State.KNOCKED and knock_velocity.length() < KNOCK_END_SPEED:
		knock_velocity = Vector2.ZERO
		if knock_peak >= CRUMBLE_MIN_SPEED:
			for h in get_tree().get_nodes_in_group("hazard"):
				if h.try_crumble(global_position, radius):
					_die("pit")
					return
		set_deferred("collision_mask", L.ENEMY_WALK_MASK)
		if pending_stun > 0.0:
			stun_duration = pending_stun
			pending_stun = 0.0
			_set_state(State.STUNNED)
		else:
			_wake_alert()

func _check_hazards() -> void:
	if state == State.DYING:
		return
	for area in feet.get_overlapping_areas():
		var hazard = area.get_parent()
		if hazard != null and hazard.is_in_group("hazard"):
			if hazard.kill_cause() == "water" and Fx.frozen_at(self, global_position):
				continue   # Walking on rimeglass ice.
			_die(hazard.kill_cause())
			return
	# Standing inside a hazard's rim, where nobody can stand: the floor gave way under him
	# (a catwalk breaking, a rim crumbling). He goes in. (Not while being knocked about: a man
	# sent skidding to the edge still gets to teeter there.) Checked every few frames.
	# Only once he's been stuck there a moment: a momentary teeter is pushed back out by the rim.
	if state != State.KNOCKED and (Engine.get_physics_frames() + get_instance_id()) % 4 == 0:
		var cause := Fx.inside_hazard_rim(self, global_position)
		_rim_t = _rim_t + 4.0 / 60.0 if cause != "" else 0.0
		if _rim_t >= RIM_STUCK_TIME:
			_die(cause)

func _die(cause: String) -> void:
	_death_cause = cause
	burn_time = 0.0
	state = State.DYING
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	feet.set_deferred("monitoring", false)
	velocity = Vector2.ZERO
	cone_points.clear()
	queue_redraw()
	died.emit(self, cause)
	_death_sounds(cause)
	var above := global_position + Vector2(0, -26)
	var tw := create_tween().set_parallel(true)
	match cause:
		"pit":
			Fx.popup(self, above, "FELL!", Color(0.95, 0.8, 0.5))
			Fx.hitstop(self, 0.45, 0.3)
			var drift := global_position + knock_velocity.normalized() * 18.0
			tw.tween_property(self, "scale", Vector2(0.1, 0.1), 0.6).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "rotation", 5.0, 0.6)
			tw.tween_property(self, "modulate", Color(0.2, 0.2, 0.2, 0.0), 0.6)
			tw.tween_property(self, "global_position", drift, 0.6)
		"water":
			Fx.popup(self, above, "DROWNED", Color(0.55, 0.75, 1.0))
			Fx.ring(self, global_position, 36.0, Color(0.6, 0.8, 1.0, 0.9))
			Fx.hitstop(self, 0.45, 0.3)
			tw.tween_property(self, "scale", Vector2(0.6, 0.6), 0.9)
			tw.tween_property(self, "modulate", Color(0.3, 0.5, 1.0, 0.0), 0.9)
		_:
			# Bolts stuck in the guard drop where it falls. In a pit or water they're lost.
			Fx.drop(self, global_position, "bolt", embedded_bolts)
			if hunting and drops_food and randf() < 0.3:
				Fx.drop(self, global_position + Vector2(8, 4), "food", 1)
			if cause == "sneak":
				Fx.popup(self, above, "SNEAK KILL", Color(0.75, 1.0, 0.6))
			elif cause == "fire":
				Fx.popup(self, above, "BURNED", Color(1.0, 0.5, 0.2))
			elif cause == "shock":
				Fx.popup(self, above, "FRIED", Color(0.56, 0.88, 0.78))
			elif cause == "steam":
				Fx.popup(self, above, "SCALDED", Color(0.9, 0.93, 0.97))
			Fx.hitstop(self, 0.09, 0.05)
			_spawn_body.call_deferred()
			_drop_spoils.call_deferred()
			if sprite != null:
				sprite.visible = false
			tw.tween_property(self, "modulate", Color(1, 1, 1, 0), 0.15)
	tw.chain().tween_callback(queue_free)

## Its master has fallen: off it runs, out of the fight (no body, no points).
func flee() -> void:
	if state == State.DYING:
		return
	state = State.DYING
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	velocity = Vector2.ZERO
	cone_points.clear()
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 6), "FLED", Color(0.8, 0.8, 0.8))
	died.emit(self, "fled")
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.5)
	tw.tween_callback(queue_free)

func _death_sounds(cause: String) -> void:
	match cause:
		"pit":
			_voice("fall")
		"water":
			Sfx.play(self, "splash")
			Sfx.play(self, "drown", Vector2.INF, -4.0)
		"crush":
			Sfx.play(self, "crunch")
			_voice("die")
		"sneak":
			Sfx.play(self, "hit_flesh", Vector2.INF, -4.0)
			Sfx.play(self, "body_fall")
		_:
			_voice("die")
			Sfx.play(self, "body_fall", Vector2.INF, -3.0)

# --- Drawing ---------------------------------------------------------------------

func _update_cone() -> void:
	cone_points.clear()
	if state == State.KNOCKED or state == State.STUNNED or state == State.DYING or state == State.CHARGE:
		return
	var space := get_world_2d().direct_space_state
	var half := deg_to_rad(vision_angle_degrees) * 0.5
	var reach := _sight_range(false)
	for i in CONE_RAYS + 1:
		var ang := -half + (2.0 * half) * float(i) / CONE_RAYS
		var end := global_position + facing.rotated(ang) * reach
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(global_position, end, L.WORLD))
		if not hit.is_empty():
			end = hit.position
		cone_points.append(end - global_position)

## Flames licking up a burning body (drawn over the sprite).
func _draw_flames(o: CanvasItem, top: float) -> void:
	var tt := Time.get_ticks_msec() * 0.001
	for k in 5:
		var x := -9.0 + k * 4.5
		var ph := tt * (10.0 + k) + k * 1.7
		var base := Vector2(x, -2.0 - absf(x) * 0.3)
		var h := (-top) * (0.55 + 0.25 * sin(ph)) * (1.0 - absf(x) / 20.0)
		var tip := base + Vector2(sin(ph * 0.6) * 3.0, -h)
		o.draw_colored_polygon(PackedVector2Array([base + Vector2(-3.5, 0), tip, base + Vector2(3.5, 0)]), Color(1.0, 0.45, 0.1, 0.75))
		o.draw_colored_polygon(PackedVector2Array([base + Vector2(-1.8, 0), base.lerp(tip, 0.65), base + Vector2(1.8, 0)]), Color(1.0, 0.88, 0.4, 0.85))

## Extra things enemy types draw above the sprite (a shield, an aiming line).
func _draw_overlay_extra(_o: Node2D) -> void:
	pass

## How tall the sprite is above the feet (for placing icons above the head).
func _sprite_height() -> float:
	return 37.0 if sprite != null else radius + 4.0

func _base_color() -> Color:
	return Color(0.72, 0.24, 0.2)

func _draw_body(body: Color) -> void:
	draw_circle(Vector2.ZERO, radius, body)
	draw_circle(facing * (radius - 4.0), 4.0, Color(0.25, 0.05, 0.05))

## Extra overlays for enemy types (telegraphs etc.).
func _draw_extra() -> void:
	pass

func _draw() -> void:
	# Vision cone: white when calm, shading to yellow then red as suspicion builds.
	if cone_points.size() >= 2:
		var cc := Color(1, 1, 1, 0.06)
		if state == State.PATROL or state == State.INVESTIGATE:
			var calm := Color(1.0, 0.85, 0.3, 0.12) if state == State.INVESTIGATE else Color(1, 1, 1, 0.06)
			cc = calm.lerp(Color(1.0, 0.3, 0.2, 0.2), suspicion)
		else:
			cc = Color(1.0, 0.3, 0.25, 0.07)
		var cols := PackedColorArray([cc, cc, cc])
		for i in cone_points.size() - 1:
			draw_primitive(PackedVector2Array([Vector2.ZERO, cone_points[i], cone_points[i + 1]]), cols, PackedVector2Array())

	if sprite != null and sprite.is_loaded():
		# Contact shadow, and the "wary" ring on the floor around the feet.
		draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, radius + 1.0, Color(0, 0, 0, 0.35))
		if wary and state != State.DYING:
			draw_arc(Vector2.ZERO, radius + 4.0, 0.0, TAU, 24, Color(1.0, 0.75, 0.3, 0.6), 1.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		var body := _base_color()
		if state == State.STUNNED:
			body = Color(0.45, 0.45, 0.75)
		elif state == State.WINDUP:
			body = body.lerp(Color(1.0, 0.65, 0.2), clampf(state_time / windup_duration, 0.0, 1.0))
		if hit_flash > 0.0:
			body = Color.WHITE
		draw_circle(Vector2.ZERO, radius + 2.0, Color(0, 0, 0, 0.35))
		_draw_body(body)
	if state == State.WINDUP:
		_draw_tell(windup_tell(), clampf(state_time / maxf(windup_duration, 0.01), 0.0, 1.0))
	_draw_footing()
	_draw_extra()

## Drawn above the sprite: telegraphs, stun stars, health, suspicion and alert icons.
func _draw_overlay() -> void:
	var o := overlay
	var top := -_sprite_height()
	var windup_k := clampf(state_time / windup_duration, 0.0, 1.0)
	if frozen_t > 0.0 and state != State.DYING:
		_draw_frozen(o, top)

	if state == State.WINDUP:
		var kind := windup_tell()
		if kind == "ring":
			o.draw_arc(Vector2.ZERO, radius + 4.0 + 16.0 * (1.0 - windup_k), 0.0, TAU, 24, tell_color if not in_parry_window() else Color.WHITE, 2.0)
		if kind != "" and in_parry_window():
			_draw_glint(o, top)
	if brace_t > 0.0 and state != State.DYING:
		_draw_brace(o, top)
	if state == State.SHOUT:
		var sk := clampf(state_time / SHOUT_TIME, 0.0, 1.0)
		for i in 2:
			o.draw_arc(Vector2.ZERO, radius + 6.0 + i * 7.0 + sk * 6.0, -PI * 0.9, -PI * 0.1, 10, Color(1.0, 0.3, 0.25, 0.8 - i * 0.3), 2.0)
	if state == State.STUNNED:
		for k in 3:
			var a := state_time * 4.0 + k * TAU / 3.0
			o.draw_circle(Vector2(cos(a) * 12.0, top - 4.0 + sin(a) * 4.0), 2.5, Color(1.0, 1.0, 0.6))

	if show_pips and state != State.DYING and health < max_health:
		for i in max_health:
			var pc := Color(0.9, 0.3, 0.25) if i < health else Color(0.2, 0.2, 0.2)
			o.draw_rect(Rect2(-12.0 + i * 9.0, 4.0, 7.0, 3.0), pc)

	# His temperament's mark over his head (bright when it's just shown itself).
	if temperament != "" and state != State.DYING:
		var a := 0.55
		if _mark_flash > 0.0:
			a = 0.75 + 0.25 * sin(_mark_flash * 14.0)
		Temperament.draw_mark(o, temperament, Vector2(0, top - 10.0), a)

	# Suspicion meter above the head while it's building.
	if (state == State.PATROL or state == State.INVESTIGATE) and suspicion > 0.02:
		o.draw_rect(Rect2(-12, top - 10, 24, 4), Color(0, 0, 0, 0.6))
		o.draw_rect(Rect2(-12, top - 10, 24 * suspicion, 4), Color(1.0, 0.85, 0.3).lerp(Color(1.0, 0.3, 0.2), suspicion))

	if confused_time > 0.0:
		# A few wasps buzzing round his head.
		var tt := Time.get_ticks_msec() * 0.001
		for k in 5:
			var a := tt * (6.0 + k) + k * 1.3
			o.draw_circle(Vector2(cos(a) * 13.0, top - 2.0 + sin(a * 1.7) * 5.0), 1.6, Color(0.95, 0.8, 0.15))
	if burn_time > 0.0:
		_draw_flames(o, top)
	if shock_flash > 0.0:
		for k in 4:
			var a := randf() * TAU
			var p0 := Vector2.from_angle(a) * 6.0 + Vector2(0, top * 0.5)
			var p1 := p0 + Vector2.from_angle(a + randf_range(-0.8, 0.8)) * 10.0
			var p2 := p1 + Vector2.from_angle(a + randf_range(-0.8, 0.8)) * 8.0
			o.draw_polyline(PackedVector2Array([p0, p1, p2]), Color(0.56, 0.88, 0.78, 0.9), 1.5)
	_draw_overlay_extra(o)
	var font := ThemeDB.fallback_font
	# The alarm "!" is a stealth cue; in the wave game every hunter knows where you are.
	if not hunting and (state == State.ALERT or state == State.WINDUP or state == State.LUNGE or state == State.RECOVER or state == State.SHOUT or state == State.CHARGE):
		o.draw_string(font, Vector2(-3, top - 2), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.35, 0.3))
	elif state == State.INVESTIGATE and suspicion <= 0.02:
		o.draw_string(font, Vector2(-4, top - 2), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.85, 0.3))

# --- Telegraphs and hit feel ------------------------------------------------------------------------

## --- Rimeglass ---

## Caught in a rimeglass burst: frozen solid for `t` seconds.
func freeze(t: float) -> void:
	if state == State.DYING or t <= 0.0:
		return
	if burn_time > 0.0:
		extinguish_fire()
	frozen_t = maxf(frozen_t, t)
	brace_t = 0.0
	velocity = Vector2.ZERO
	if held_by == null and state != State.KNOCKED:
		_set_state(State.STUNNED)
		stun_duration = frozen_t
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "FROZEN", Color(0.8, 0.92, 1.0))

## The ice shell, drawn round him while he's frozen (placeholder until the art lands).
func _draw_frozen(o: Node2D, top: float) -> void:
	var w := radius + 6.0
	var r := Rect2(Vector2(-w, top - 4.0), Vector2(w * 2.0, -top + 10.0))
	o.draw_rect(r, Color(0.75, 0.9, 1.0, 0.38))
	o.draw_rect(r, Color(0.92, 0.98, 1.0, 0.9), false, 2.0)
	o.draw_line(r.position + Vector2(4, 6), r.position + Vector2(10, 18), Color(1, 1, 1, 0.8), 2.0)

## --- Grabbed and thrown ---

## Can he be picked up? Only off his feet (off balance, or stunned), and never a boss.
func grabbable() -> bool:
	return hunting and footing_max > 0.0 and state != State.DYING and held_by == null \
		and (off_balance() or state == State.STUNNED)

func grabbed(by: Node) -> void:
	held_by = by
	_held_t = 0.0
	off_balance_t = 0.0
	brace_t = 0.0
	knock_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	pending_stun = 0.0
	_set_state(State.STUNNED)
	stun_duration = 99.0
	by.add_collision_exception_with(self)
	add_collision_exception_with(by)
	_voice("hurt", -4.0)

## Held up in front of you: he goes where you go, and struggles.
func _be_held(delta: float) -> void:
	if not is_instance_valid(held_by) or held_by.is_dead:
		_release()
		_wake_alert()
		return
	_held_t += delta
	hit_flash = maxf(hit_flash - delta, 0.0)
	var aim: Vector2 = held_by.aim
	var spot: Vector2 = held_by.global_position + aim * hold_reach()
	# Not through a wall: hold him closer.
	var q := PhysicsRayQueryParameters2D.create(held_by.global_position, spot, L.WORLD)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		spot = held_by.global_position + aim * maxf(held_by.global_position.distance_to(hit.position) - radius, 4.0)
	global_position = spot
	velocity = Vector2.ZERO
	facing = -aim
	# Held out in front of you towards the screen, he's drawn over you; away from it, behind.
	z_index = 1 if aim.y > 0.2 else 0
	_flinch = Vector2.from_angle(_held_t * 25.0) * 2.0 * minf(_held_t / hold_time * 2.0, 1.0)   # Struggling.
	if _held_t >= hold_time:
		break_free()
		return
	_update_sprite(delta)
	queue_redraw()
	overlay.queue_redraw()

func _release() -> void:
	if is_instance_valid(held_by):
		held_by.remove_collision_exception_with(self)
		remove_collision_exception_with(held_by)
	held_by = null
	_flinch = Vector2.ZERO
	z_index = 0

## How far in front of the man holding him he hangs: close enough that the holder's hands
## (the carry animation) are on him.
func hold_reach() -> float:
	return 8.0 + radius * 0.5

## Thrown: he flies along `impulse`, back on his feet when he lands. Heavy men fly shorter.
func thrown(impulse: Vector2) -> void:
	_release()
	footing = footing_max
	thrown_t = 1.0
	_apply_push(impulse * (0.7 if heavy else 1.0), 0.8)

## He struggles free (or you let go): on his feet, angry. `shove`: he pushes you off him.
func break_free(shove: bool = true) -> void:
	var by := held_by
	_release()
	footing = footing_max * 0.5
	_wake_alert()
	if shove and is_instance_valid(by):
		by.hurt_velocity += (by.global_position - global_position).normalized() * 220.0
		Fx.ring(self, global_position, radius + 14.0, Color(1.0, 0.5, 0.4, 0.8))
		_voice("shout", -4.0)

## Does he leave his sword behind? Decided as he falls (his body then lies without it).
## Only a sword: an axe, a mace, a cudgel or a spear stays with him.
func _roll_blade_drop() -> bool:
	if not hunting or not drops_blade or not DROP_LOOKS.has(weapon_look()) or randf() >= BLADE_CHANCE:
		return false
	return Grabbable.blades_lying(get_tree()) < Grabbable.MAX_BLADES and Fx.hazard_at(self, global_position) == ""

## What he leaves behind to throw: sometimes his blade.
func _drop_spoils() -> void:
	if not _drops_blade_now:
		return
	var g := Grabbable.new()
	g.kind = "blade"
	g.look = DROP_LOOKS[weapon_look()]
	g.position = global_position + Vector2(randf_range(-10, 10), 6)
	get_parent().add_child(g)

## The player was just hit: a breather, nobody starts a new attack (Player.HIT_GRACE).
func _player_grace() -> bool:
	return hunting and _player_alive() and player.has_method("in_grace") and player.in_grace()

## Step back out of reach after landing a blow, still facing you.
func _back_off(delta: float) -> void:
	var away := (global_position - player.global_position).normalized()
	if global_position.distance_to(player.global_position) < 110.0:
		_move_toward(global_position + away * 60.0, chase_speed * 0.7, delta)
	else:
		velocity = Vector2.ZERO
	_face_dir(-away, delta, 8.0)

## --- Footing and the brace ---

func _update_footing(delta: float) -> void:
	if footing_max <= 0.0:
		return
	brace_t = maxf(brace_t - delta, 0.0)
	_sloppy_t = maxf(_sloppy_t - delta, 0.0)
	if _sloppy_t <= 0.0:
		_sloppy_hits = 0
	if off_balance_t > 0.0:
		off_balance_t -= delta
		if off_balance_t <= 0.0:
			footing = footing_max * 0.5   # Back on his feet, still shaky.
			_foot_rest = 0.0
		return
	_foot_rest += delta
	if _foot_rest >= FOOT_REGEN_DELAY:
		footing = minf(footing + FOOT_REGEN * delta, footing_max)

func off_balance() -> bool:
	return off_balance_t > 0.0 and state != State.DYING

func footing_ratio() -> float:
	return clampf(footing / footing_max, 0.0, 1.0) if footing_max > 0.0 else 1.0

## A blow (or a kick) unsettles him by `amount`. `sloppy`: the same clumsy opener again (see BRACE).
func unsettle(amount: float, from_dir: Vector2, sloppy: bool = false) -> void:
	if footing_max <= 0.0 or state == State.DYING:
		return
	_foot_rest = 0.0
	if off_balance_t > 0.0:
		return
	footing -= amount
	if footing <= 0.0:
		_lose_footing(from_dir)
		return
	if sloppy and can_brace and hunting:
		_sloppy_hits += 1
		_sloppy_t = BRACE_WINDOW
		if _sloppy_hits >= BRACE_AFTER:
			_brace()
	elif not sloppy:
		_sloppy_hits = 0

## His feet go out from under him: the attack he was making is cut short, and for a moment a
## kick will launch him. `stun`: how long he's already down for (a parry, a slam), added on.
func _lose_footing(from_dir: Vector2, push: bool = true, stun: float = 0.0) -> void:
	if footing_max <= 0.0 or state == State.DYING:
		return
	footing = 0.0
	brace_t = 0.0
	_sloppy_hits = 0
	off_balance_t = OFF_BALANCE_TIME + stun
	if push and (state == State.WINDUP or state == State.LUNGE or state == State.ALERT or state == State.RECOVER):
		_apply_push(from_dir.normalized() * 90.0, 0.35)
	Fx.ring(self, global_position, radius + 18.0, Color(1.0, 0.82, 0.35, 0.9))
	Sfx.play(self, "slip", Vector2.INF, -4.0)

## Kicked while off balance: he goes flying (nothing braces against it, not even a Gaoler's
## bulk), and is back on his feet once he lands.
func launch(impulse: Vector2, stun: float) -> void:
	if state == State.DYING:
		return
	off_balance_t = 0.0
	footing = footing_max
	_apply_push(impulse * LAUNCH_MULT * maxf(knock_scale, 1.0), stun)
	Fx.ring(self, global_position, radius + 26.0, Color(1.0, 0.85, 0.4, 0.95))

## A sling stone to the head in the middle of a wind-up: the attack (a charge too) is broken off.
func interrupt(from_dir: Vector2) -> void:
	if footing_max <= 0.0 or state != State.WINDUP:
		return
	if get("charge_pending") != null:
		set("charge_pending", false)
	_apply_push(from_dir.normalized() * 60.0, 0.45)
	Fx.ring(self, global_position + Vector2(0, -_sprite_height() * 0.6), 18.0, Color(1.0, 1.0, 1.0, 0.9))

func _brace() -> void:
	brace_t = BRACE_TIME
	_sloppy_hits = 0
	if _player_alive():
		facing = (player.global_position - global_position).normalized()
	Sfx.play(self, "clang", Vector2.INF, -8.0, 0.8)

## Does he stop a blow from `from_pos`? (Braced, facing it. Shieldbearers add their shield.)
func blocks(from_pos: Vector2) -> bool:
	if brace_t <= 0.0 or not (state == State.ALERT or state == State.RECOVER or state == State.WINDUP):
		return false
	return facing.dot((from_pos - global_position).normalized()) > 0.25

## A heavy blow (or a haymaker) smashes through his guard.
func break_guard(from_dir: Vector2) -> void:
	if brace_t <= 0.0:
		return
	brace_t = 0.0
	unsettle(2.0, from_dir)
	Sfx.play(self, "clang", Vector2.INF, -2.0, 0.85)

## He stopped one of your blows with his brace: he answers at once.
func blocked_blow() -> void:
	if brace_t <= 0.0 or not hunting or not _player_alive():
		return
	if (state == State.ALERT or state == State.RECOVER) and global_position.distance_to(player.global_position) <= attack_range + 24.0:
		brace_t = 0.0
		facing = (player.global_position - global_position).normalized()
		velocity = Vector2.ZERO
		windup_duration = windup_time * 0.6
		_set_state(State.WINDUP)

## Which tell this wind-up shows (types with more than one attack override this).
func windup_tell() -> String:
	return tell

## Where his lunge will reach, from his centre.
func lunge_reach() -> float:
	return radius + lunge_speed * lunge_time + arm_hit

## Take up weapon `id` (GuardArms.gd), from his unarmed stats: reach, wind-up, recovery, tell...
func arm(id: String) -> void:
	weapon = id
	_apply_arms()

func _apply_arms() -> void:
	if _arm_base.is_empty():
		_arm_base = {"attack_range": attack_range, "lunge_speed": lunge_speed, "windup_time": windup_time,
			"recover_time": recover_time, "lunge_knock": lunge_knock, "feint_chance": feint_chance, "tell": tell}
	for k in _arm_base:
		set(k, _arm_base[k])
	var p := GuardArms.profile(weapon)
	attack_range += float(p.get("reach", 0.0))
	lunge_speed *= float(p.get("lunge", 1.0))
	windup_time *= float(p.get("windup", 1.0))
	recover_time *= float(p.get("recover", 1.0))
	lunge_knock *= float(p.get("knock", 1.0))
	feint_chance = maxf(feint_chance, float(p.get("feint", 0.0)))
	arm_hit = float(p.get("hit", 0.0))
	arm_dmg = int(p.get("dmg", 0))
	arm_stagger = float(p.get("stagger", 0.0))
	arm_armour = int(p.get("armour", 0))
	if String(p.get("tell", "")) != "" and tell != "ring":
		tell = String(p.tell)
	drops_blade = bool(p.get("blade", false))
	_arm_sprite()

## Is he in the last moment of a wind-up, where a slash parries him?
func in_parry_window() -> bool:
	return state == State.WINDUP and windup_duration - state_time <= PARRY_WINDOW

## The parry window opens: the tell flashes white, with a faint ring of steel if he's close.
func _glint() -> void:
	_glinted = true
	if windup_tell() == "" or not _player_alive():
		return
	if global_position.distance_to(player.global_position) <= 260.0:
		Sfx.play(self, "clang", Vector2.INF, -16.0, 2.3)

## A blow landed on him from `dir`: the sprite jolts back `px` pixels and settles.
func flinch(dir: Vector2, px: float) -> void:
	if state == State.DYING:
		return
	_flinch = (_flinch + dir.normalized() * px).limit_length(10.0)

## The wind-up on the floor (under him). `k` is how far through it he is, 0..1.
func _draw_tell(kind: String, k: float) -> void:
	if kind == "" or kind == "ring":
		return
	var glint := in_parry_window()
	var c := tell_color
	var edge := Color(1, 1, 1, 0.95) if glint else Color(c.r, c.g, c.b, 0.55)
	var fill := Color(c.r, c.g, c.b, 0.12 + 0.3 * k)
	var side := facing.orthogonal()
	match kind:
		"lunge":
			# A blade-shaped wedge to where the lunge lands; it fills from his feet to the tip.
			var reach := lunge_reach()
			var w := radius * 0.9
			var base := facing * (radius * 0.6)
			var tip := facing * reach
			var shoulder := facing * (reach - 14.0)
			var outline := PackedVector2Array([base + side * w, shoulder + side * w, tip, shoulder - side * w, base - side * w])
			draw_colored_polygon(outline, Color(c.r, c.g, c.b, 0.1))
			var f := base.lerp(tip, k)
			var fw := w * (1.0 if f.length() < shoulder.length() else (reach - f.length()) / 14.0)
			draw_colored_polygon(PackedVector2Array([base + side * w, f + side * fw, f - side * fw, base - side * w]), fill)
			outline.append(outline[0])
			draw_polyline(outline, edge, 2.0 if glint else 1.2)
		"pounce":
			# Two jaws closing on the spot he'll land on.
			var at := facing * lunge_reach()
			var gap := 0.9 * (1.0 - k) + 0.15
			var r := 13.0
			for sgn: float in [-1.0, 1.0]:
				var mid := facing.angle() + PI + sgn * (PI * 0.5 + gap)
				draw_arc(at, r, mid - 0.9, mid + 0.9, 10, edge, 2.5 if glint else 2.0)
				for t: float in [-0.5, 0.0, 0.5]:
					var p := at + Vector2.from_angle(mid + t) * r
					draw_line(p, p + (at - p) * 0.35, edge, 1.5)
			draw_line(Vector2.ZERO, at, Color(c.r, c.g, c.b, 0.15 + 0.2 * k), 1.0)
		"thrust":
			# A spear: a long, narrow line to its point.
			var reach := lunge_reach()
			var w := 5.0
			var base := facing * (radius * 0.6)
			var tip := facing * reach
			var outline := PackedVector2Array([base + side * w, tip - facing * 10.0 + side * w, tip, tip - facing * 10.0 - side * w, base - side * w])
			draw_colored_polygon(outline, Color(c.r, c.g, c.b, 0.1))
			draw_line(base, base.lerp(tip, k), Color(c.r, c.g, c.b, 0.35 + 0.4 * k), w * 1.6)
			outline.append(outline[0])
			draw_polyline(outline, edge, 2.0 if glint else 1.2)
		"slam":
			# An overhead blow: a circle where it will come down, closing as the wind-up runs.
			var at := facing * (lunge_reach() - 6.0)
			var r := 26.0
			draw_circle(at, r, Color(c.r, c.g, c.b, 0.08 + 0.25 * k))
			draw_arc(at, r, 0.0, TAU, 28, edge, 2.5 if glint else 1.5)
			draw_arc(at, r * (1.6 - 0.6 * k), 0.0, TAU, 28, Color(c.r, c.g, c.b, 0.5 * k), 1.5)
		"heavy":
			# A wide fan: a big swing that catches you to either side.
			var reach := lunge_reach()
			var half := deg_to_rad(65.0)
			var a := facing.angle()
			var pts := PackedVector2Array([Vector2.ZERO])
			for i in 13:
				pts.append(Vector2.from_angle(a - half + 2.0 * half * i / 12.0) * reach)
			draw_colored_polygon(pts, Color(c.r, c.g, c.b, 0.08))
			var inner := PackedVector2Array([Vector2.ZERO])
			for i in 13:
				inner.append(Vector2.from_angle(a - half + 2.0 * half * i / 12.0) * reach * maxf(k, 0.05))
			draw_colored_polygon(inner, fill)
			draw_arc(Vector2.ZERO, reach, a - half, a + half, 16, edge, 2.5 if glint else 1.5)

## Footing, on the floor round his feet: a pale arc that shrinks as he's unsettled (only once
## he's been hit); off balance, a bright gold ring that wobbles.
func _draw_footing() -> void:
	if footing_max <= 0.0 or state == State.DYING or not hunting:
		return
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
	var r := radius + 12.0
	if off_balance_t > 0.0:
		var t := Time.get_ticks_msec() * 0.012
		var pulse := 0.7 + 0.3 * sin(t * 1.7)
		draw_arc(Vector2(sin(t) * 3.0, 0), r, 0.0, TAU, 28, Color(1.0, 0.95, 0.45, pulse), 4.0)
		draw_arc(Vector2(-sin(t) * 3.0, 0), r + 6.0, 0.0, TAU, 28, Color(1.0, 0.95, 0.45, pulse * 0.45), 2.5)
	elif footing < footing_max - 0.01:
		var k := footing_ratio()
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 28, Color(0, 0, 0, 0.4), 4.0)
		draw_arc(Vector2.ZERO, r, PI * 0.5 - PI * k, PI * 0.5 + PI * k, 24, Color(0.8, 0.88, 1.0, 0.6 + 0.35 * (1.0 - k)), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## A guard set to stop you: his weapon held crossways in front of him.
func _draw_brace(o: Node2D, top: float) -> void:
	var side := facing.orthogonal()
	var at := facing * (radius + 4.0) + Vector2(0, top * 0.4)
	o.draw_line(at + side * 11.0, at - side * 11.0, Color(0.15, 0.15, 0.18, 0.9), 5.0)
	o.draw_line(at + side * 10.0, at - side * 10.0, Color(0.85, 0.88, 0.95), 2.5)

## A star of light on his weapon while the parry window is open.
func _draw_glint(o: Node2D, top: float) -> void:
	var at := facing * (radius + 4.0) + Vector2(0, top * 0.45)
	var t := Time.get_ticks_msec() * 0.03
	var l := 7.0 + 2.0 * sin(t)
	o.draw_line(at - Vector2(l, 0), at + Vector2(l, 0), Color(1, 1, 1, 0.95), 2.0)
	o.draw_line(at - Vector2(0, l), at + Vector2(0, l), Color(1, 1, 1, 0.95), 2.0)
	o.draw_circle(at, 2.5, Color(1.0, 0.95, 0.7))

# --- Temperament -----------------------------------------------------------------------------------

## Give him a character: stats, behaviour, his look and his mark (see Temperament.gd).
func set_temperament(t: String) -> void:
	temperament = t
	match t:
		Temperament.COWARD:
			chase_speed *= 1.3
			max_health += 1
		Temperament.BLOODTHIRSTY:
			lunge_damage += 1
			lunge_speed *= 1.15
			attack_range += 6.0
			recover_time *= 1.4
			combo_chance = maxf(combo_chance, 0.5)
		Temperament.SLY:
			max_health = maxi(max_health - 1, 2)
			windup_time *= 0.8
			feint_chance = maxf(feint_chance, 0.5)
		Temperament.SERGEANT:
			max_health += 2
	health = max_health
	_mark_flash = 3.0
	_apply_look()

## Layered humans dress the part (a coward's hood, a sly man's dark cloak...).
func _apply_look() -> void:
	if sprite == null or not ("dyes" in sprite) or sprite.sheet_path != "":
		return
	var look: Dictionary = Temperament.LOOKS.get(temperament, {})
	var g: Dictionary = sprite.gear.duplicate()
	var changes: Dictionary = look.get("gear", {})
	for slot in changes:
		if int(changes[slot]) < 0:
			g.erase(slot)
		else:
			g[slot] = int(changes[slot])
	sprite.dyes = look.get("dyes", {}).duplicate()
	sprite.set_all_gear(g)
	_arm_sprite()   # A sergeant's better sword.

## A shout over his head (a coward's cry for help, a sergeant's order). Kept sparse.
func bark(text: String, color: Color = Color(1.0, 0.85, 0.6)) -> bool:
	var now := Engine.get_physics_frames()   # Game time, not the wall clock.
	if _bark_cd > 0.0 or now - _last_bark_frame < 54:
		return false
	_last_bark_frame = now
	_bark_cd = 4.0
	_mark_flash = 1.5
	Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 18), text, color)
	_voice("shout", -5.0)
	return true

## Friends (fighters, not dying) within `r`.
func allies_near(r: float) -> int:
	var n := 0
	for o in get_tree().get_nodes_in_group("enemy"):
		if o != self and not o.is_dying() and o.global_position.distance_to(global_position) <= r:
			n += 1
	return n

## Is the player busy with someone else (being attacked or attacking up close)?
func player_engaged() -> bool:
	if not _player_alive():
		return false
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == self or o.is_dying():
			continue
		if o.global_position.distance_to(player.global_position) < 90.0 \
				and (o.state == State.WINDUP or o.state == State.LUNGE or o.state == State.RECOVER):
			return true
	return player.get("swing_time") != null and float(player.swing_time) > 0.0 and _nearest_other_to_player() < 80.0

func _nearest_other_to_player() -> float:
	var best := INF
	for o in get_tree().get_nodes_in_group("enemy"):
		if o != self and not o.is_dying():
			best = minf(best, o.global_position.distance_to(player.global_position))
	return best

## Is he behind the player (out of the way the player is facing)?
func behind_player() -> bool:
	if not _player_alive():
		return false
	var aim: Vector2 = player.get("aim") if player.get("aim") != null else Vector2.RIGHT
	return aim.dot((global_position - player.global_position).normalized()) < -0.3

## Is the player tied up: mid-swing, recovering from one, or just out of a dodge?
func player_busy() -> bool:
	if not _player_alive():
		return false
	return float(player.get("swing_time")) > 0.0 or float(player.get("primary_cd")) > 0.15 or player_engaged()

## Extra wounds for a blow from behind: the sly man's ambush, the coward's stab in the back.
func backstab_bonus() -> int:
	if not behind_player():
		return 0
	match temperament:
		Temperament.SLY:
			return 1
		Temperament.COWARD:
			return lunge_damage
	return 0

## Does he want an attack slot? (Cowards only with help; the sly make their own chances.)
func wants_token() -> bool:
	match temperament:
		Temperament.COWARD:
			return coward_brave()
		Temperament.SLY:
			return allies_near(400.0) == 0
	return true

## Who's first in line for an attack slot.
func token_priority() -> int:
	return {Temperament.BLOODTHIRSTY: 2, Temperament.SERGEANT: 1}.get(temperament, 0)

func coward_brave() -> bool:
	if cornered:
		return true
	var squad := get_tree().get_first_node_in_group("squad")
	if squad != null and squad.mood() != "steady":
		return false   # The squad's wavering: he's off.
	return allies_near(COWARD_NERVE) >= 2 or player_engaged()

## A friend fell close by.
func ally_fell(_pos: Vector2, _cause: String) -> void:
	if temperament == Temperament.BLOODTHIRSTY and not is_dying():
		frenzy_t = FRENZY_TIME
		_mark_flash = FRENZY_TIME
		bark("BLOOD!", Color(1.0, 0.35, 0.3))

## What his temperament makes him do instead of the usual chase. True if handled.
func _temper_chase(delta: float) -> bool:
	match temperament:
		Temperament.COWARD:
			return _coward_chase(delta)
		Temperament.SLY:
			return _sly_chase(delta)
	return false

func _coward_chase(delta: float) -> bool:
	# Nobody left to hide behind, or nowhere to run for long: he turns and fights.
	# (Only while it lasts: once friends are about again, he's a coward again.)
	var others := allies_near(INF)
	_alone_t = _alone_t + delta if allies_near(COWARD_NERVE) == 0 else 0.0
	var was := cornered
	cornered = others == 0 or _alone_t > 8.0
	if cornered and not was:
		_mark_flash = 2.0
		bark("Stay BACK!", Color(1.0, 0.7, 0.5))
	if coward_brave():
		return false
	var me := global_position
	var dist := me.distance_to(player.global_position)
	if dist < COWARD_FLEE:
		# Run for the others (or just away), crying for help.
		var goal := me + (me - player.global_position).normalized() * 160.0
		var centre := Vector2.ZERO
		var n := 0
		for o in get_tree().get_nodes_in_group("enemy"):
			if o != self and not o.is_dying():
				centre += o.global_position
				n += 1
		if n > 0:
			centre /= n
			var to_friends := (centre - me).normalized()
			var to_you := (player.global_position - me).normalized()
			if to_friends.dot(to_you) < 0.2:
				goal = centre   # They're not past you: run to them.
			else:
				# They're on your far side: break away sideways and go round.
				goal = me + (-to_you).rotated(0.9 * _orbit_dir) * 160.0
		_move_toward(goal, chase_speed * 1.1, delta)
		if bark(["Help! HELP!", "Not alone!", "Lads, to me!"][randi() % 3], Temperament.COLORS[temperament]):
			Fx.alarm(self, me, alarm_radius, player.global_position)
		return true
	# Hang back at a safe distance, watching.
	var hold := player.global_position + (me - player.global_position).normalized() * COWARD_HOLD
	_move_toward(hold, chase_speed * 0.7, delta)
	_face_dir((player.global_position - me).normalized(), delta, 6.0)
	return true

func _sly_chase(delta: float) -> bool:
	var me := global_position
	var aim: Vector2 = player.aim
	var dist := me.distance_to(player.global_position)
	if ranged:
		# A sly crossbowman takes his shots from the side or behind.
		if aim.dot((me - player.global_position).normalized()) > 0.3 and dist < 320.0:
			var side := player.global_position + (-aim).rotated(0.9 * _orbit_dir) * 230.0
			_move_toward(side, chase_speed, delta)
			_face_dir((player.global_position - me).normalized(), delta, 8.0)
			return true
		return false
	if has_token:
		return false
	# Strike while you're busy and he's at your back.
	if behind_player() and player_busy() and dist <= attack_range + 6.0 and _player_alive() and off_balance_t <= 0.0 and not _player_grace():
		_mark_flash = 1.0
		_begin_windup(windup_time)
		return true
	# Otherwise work round behind you, and keep out of your sight line.
	var spot: Vector2 = player.global_position - aim * SLY_BEHIND + aim.orthogonal() * 35.0 * _orbit_dir
	if aim.dot((me - player.global_position).normalized()) > 0.5 and dist < 230.0:
		spot = player.global_position + (me - player.global_position).normalized().rotated(1.2 * _orbit_dir) * 200.0
	_move_toward(spot, chase_speed * 1.05, delta)
	_face_dir((player.global_position - me).normalized(), delta, 8.0)
	return true

## Is a friend standing in the line from here to `to` (for shots)?
func friend_in_line(to: Vector2) -> bool:
	var a := global_position
	var seg := to - a
	var len2 := seg.length_squared()
	if len2 < 1.0:
		return false
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == self or o.is_dying():
			continue
		var t := clampf((o.global_position - a).dot(seg) / len2, 0.0, 1.0)
		if t <= 0.02:
			continue
		if (a + seg * t).distance_to(o.global_position) < o.radius + 4.0:
			return true
	return false

func _sergeant_near() -> bool:
	for o in get_tree().get_nodes_in_group("enemy"):
		if o != self and not o.is_dying() and o.temperament == Temperament.SERGEANT and o.global_position.distance_to(global_position) < 280.0:
			return true
	return false

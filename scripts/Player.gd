extends CharacterBody2D
## The fighter. A hotbar of weapons and throwables (Arsenal.gd), the kick (a physics push on
## charges that refill one at a time), the dodge, and grab and throw. Bolts for bows and
## crossbows are limited; pick them up again where they land.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Pad = preload("res://scripts/Pad.gd")
const Bolt = preload("res://scripts/Bolt.gd")
const Rock = preload("res://scripts/Rock.gd")
const Arsenal = preload("res://scripts/Arsenal.gd")
const Throwable = preload("res://scripts/Throwable.gd")
const Thrown = preload("res://scripts/Thrown.gd")
const Grabbable = preload("res://scripts/Grabbable.gd")
const Icons = preload("res://scripts/Icons.gd")
const CharacterSprite = preload("res://scripts/CharacterSprite.gd")
const Assets = preload("res://scripts/Assets.gd")

signal health_changed(current: int, maximum: int)
signal died

@export var max_health: int = 5
## Uses of the kick / stun rock before waiting on the cooldown. Upgrade target.
@export var secondary_max_charges: int = 1
@export var bolts: int = 6
@export var max_bolts: int = 10
## Aim at the mouse. Tests turn this off and set `aim` directly.
@export var mouse_aim: bool = true
## True while you're playing with a gamepad (the last thing you touched). Switches aiming to the
## right stick and the on-screen prompts to pad buttons. Static so menus and the HUD can ask.
static var using_pad := false
## Gamepad aim assist: aim within this angle of a guard snaps most of the way onto him.
const ASSIST_ANGLE := 30.0
const ASSIST_RANGE := 360.0
## Debug panel: nothing hurts you.
var god := false
## Shackled by the Gaolwarden's manacles: slow, and no dodging, until they fall off.
const MANACLE_SLOW := 0.5
var manacled := 0.0
## Hooked by a lasso or a harpoon: whoever is reeling you in. A dodge breaks free.
var hooked_by: Node = null

const RADIUS := 12.0
const TARGET_RADIUS := 14.0
const SPEED := 200.0
const DODGE_SPEED := 560.0
const DODGE_TIME := 0.2
const DODGE_COOLDOWN := 0.7
const HIT_INVULN := 1.0
## After a hit, a breather: no new attacks start on you for this long (Enemy.gd), so a crowd
## can't chain-hit you while you're still reeling. Get out.
const HIT_GRACE := 0.9
var grace_t := 0.0
## How many times you've fallen in (pits, water, molten iron): for the playtest bot.
var falls := 0
## "Glass" wave (WaveMods.gd): every hit on you does this much more.
var extra_hurt := 0
## Frozen solid in a frostglass splash (yours): seconds left. Dodge or fire breaks you out.
var frozen_t := 0.0
## Between waves (Main.gd sets this): you move BREAK_SPEED times faster, to shop and get about.
const BREAK_SPEED := 1.6
var between_waves := false
## ICE (frostglass): on it you're slippery. You speed up and slow down slowly (ICE_ACCEL), and a
## knock slides you much further.
const ICE_ACCEL := 520.0
const ICE_HURT_FRICTION := 0.3
var on_ice := false
var _walk_vel := Vector2.ZERO
## "Sheer drop" wave (WaveMods.gd): a fall kills you outright.
var falls_kill := false

## GRAB AND THROW (the wave game; grab: Q, middle mouse, pad B). Grab what's in front of you:
## a man OFF BALANCE or STUNNED, a crate, a dead guard's blade, a Rift stone. Grab again (or
## attack) to throw it where you aim; dodge to let go. You can't attack or kick while you hold
## something, and a man is heavy (you walk slowly). He struggles free after a couple of
## seconds (Enemy.gd), but while you hold him, his friends' bolts hit him, not you.
const GRAB_REACH := 46.0
const THROW_FORCE := 760.0
var held: Node = null       # A man, while you hold him.
## Where a thing held over your head is drawn (its centre above your feet), so your raised
## hands (the carry_over animation) hold it from below.
const HOLD_OVER := {"crate": -46.0, "blade": -38.0, "rift": -40.0}
var held_thing := ""        # Or a thing: "crate", "blade", "rift".
var held_look := ""         # Which sprite it shows (a sergeant's sword, glass): Thrown.draw_thing.
var grab_target: Node = null   # What a grab would take right now (a hand shows over it).
const SWING_FX_TIME := 0.15
const HURT_FRICTION := 1400.0
# Falling
const PIT_FALL_DAMAGE := 2
const WATER_FALL_DAMAGE := 1
const FALL_INVULN := 1.2
# Crossbow
# Kick
const SHOVE_RANGE := 70.0
const SHOVE_ARC := 100.0
const SHOVE_FORCE := 500.0          # About 84px of slide: the kick upgrades build it up.
const SHOVE_STUN := 0.35
const SHOVE_COOLDOWN := 1.1         # Time to refill one charge.
# Blade
const SLASH_RANGE := 58.0
const SLASH_ARC := 120.0
const SLASH_COOLDOWN := 0.3
# Combat branch: weapons live in Arsenal.gd (stats per level, racks, forks).
const PERFECT_DODGE_REACH := 80.0   # Dodge this close to an attack about to land: perfect dodge.
## How far a throwable is lobbed at most.
const ROCK_RANGE := 420.0

var health := 5
var is_dead := false
var aim := Vector2.RIGHT
var primary_cd := 0.0
var charges := 1
var charge_cd := 0.0
var dodge_time := 0.0
var dodge_cd := 0.0
var dodge_dir := Vector2.ZERO
var invuln := 0.0
var hurt_velocity := Vector2.ZERO
var knocked := false
var last_safe := Vector2.ZERO
var _rim_t := 0.0
var swing_time := 0.0
var swing_kind := ""
## How long the current swing animation lasts, which body animation it plays,
## which way a slash sweeps (+1 / -1), and whether it's the spinning finisher.
var swing_dur := SWING_FX_TIME
var swing_anim := ""
var swing_side := 1.0
var swing_spin := false
## The maul lands a beat after you swing it.
const MAUL_DELAY := 0.19
var _smash_timer := 0.0
var _smash := {}
var combo_step := 0
## Combat branch: the weapon in hand, and upgrades taken (id -> times taken).
var weapon := "rusty"

## --- Origins: who you were before the Drop (picked on the menu, before a run) -------------
## The Brawler: no weapons ever (the racks sell him throwables), bare fists that knock men off
## their feet, more health, a harder kick; kick while holding a man to SUPLEX him (he's hurt and
## everyone round him floored); a man held up in front of you takes the blows meant for you;
## a man you throw floors whoever he hits; 6 throws a man before NO GRIP, not 4. His own tree,
## GRAPPLE, stands in for CROWD.
const ORIGINS := {
	"fighter": {"name": "Pit Fighter", "icon": "sword", "chips": [["sword", "Any weapon"], ["boot", "Kick"], ["hands", "Grab"]]},
	"brawler": {"name": "Brawler", "icon": "fist", "chips": [["fist", "Fists only"], ["heart", "+2"], ["hands", "Suplex"], ["shield", "Human shield"]]},
}
static var chosen_origin := "fighter"   # Set by the menu; read when a run starts.
var origin_id := "fighter"
const SUPLEX_RING := 75.0

func is_brawler() -> bool:
	return origin_id == "brawler"

## At the start of a run (after Main's weak start): the chosen origin's kit.
func apply_origin(id: String) -> void:
	origin_id = id if ORIGINS.has(id) else "fighter"
	if is_brawler():
		owned = ["fists"]
		weapon = "fists"
		max_health += 2
		health = max_health
		kick_force *= 1.15
		health_changed.emit(health, max_health)

## Throws a man takes before he's wise to it (Enemy.thrown: NO GRIP).
func max_throws() -> int:
	return (6 + 2 * int(upgrades.get("grapplers", 0))) if is_brawler() else 4

## How much longer than usual you can hold a man before he struggles free.
func grip_mult() -> float:
	if upgrades.has("ironclinch"):
		return 1000.0
	return (1.25 if is_brawler() else 1.0) + 0.4 * int(upgrades.get("grip", 0))

func throw_mult() -> float:
	return (1.4 if upgrades.has("heave") else 1.0) * pow(1.06, int(upgrades.get("grapplemastery", 0)))

## Kick while holding a man (the Brawler): slam him down at your feet. He's hurt, and everyone
## close is knocked off their feet.
func suplex() -> void:
	var e := held
	if e == null or not is_instance_valid(e):
		return
	held = null
	var pile := upgrades.has("piledriver")
	_swing("heave", 0.3, "heave")
	Sfx.play(self, "slam", Vector2.INF, -2.0, 0.9)
	Fx.popup(self, global_position + Vector2(0, -50), "PILEDRIVER!" if pile else "SUPLEX!", Color(1.0, 0.8, 0.45))
	var at: Vector2 = e.global_position
	var ring := SUPLEX_RING * (1.4 if pile else 1.0)
	Fx.ring(self, at, ring, Color(0.9, 0.8, 0.6, 0.8))
	e.suplexed(self, 3 if pile else 2)
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == e or o.is_dying() or not o.has_method("unsettle"):
			continue
		if o.global_position.distance_to(at) <= ring:
			o.unsettle(99.0, (o.global_position - at).normalized())
	add_shake(7.0)
	kick_camera(aim, 6.0)
	Fx.hitstop(self, STOP_HEAVY, 0.05)
var upgrades := {}
## Capstones you may take: one per boss beaten (UpgradeTree.capstone_slots; Main sets it).
var capstone_slots := 0
## Hotbar: weapons and throwables you own, in the order you got them. 1-9 / mouse wheel.
var owned: Array[String] = ["rusty"]
## The weapon the last purchase replaced ("" if none): it goes back on its rack.
var last_replaced := ""
## The upgrade trees are open: you can walk about and buy at racks, but not fight.
var menu_open := false
## Upgrade state: a Haymaker being wound up (seconds held), the kick's power multiplier,
## double dodge, and the crowd favourite's once-a-floor save.
var _kick_hold := -1.0
var _kick_power := 1.0
var _dodge_chain := 0
var _last_dodge_ms := -100000
var favourite_ready := true
## Per weapon: level (1-4), the level IV fork ("a"/"b"), and mastery (kills with it).
var levels := {}
var forks := {}
## Level VI's forge (Arsenal.FORGE): weapon -> "keen" or "brutal".
var forks2 := {}
## Bosses beaten this run: weapon levels V and VI wait on them (Arsenal.BOSSES_NEED).
var bosses_beaten := 0
var mastery := {}
## Throwables carried (jar of wasps, bucket of grease).
var items := {"wasps": 0, "grease": 0, "firepot": 0, "riftshard": 0, "frostglass": 0}
## Fire: you burn like anyone else. Roll (dodge) or step in water to put yourself out.
const BURN_TIME := 4.0
const BURN_TICK := 1.1
var burn_time := 0.0
var _burn_tick := 0.0
## Rift lightning: a shock stiffens you for a moment.
const SHOCK_TIME := 0.6
var shocked := 0.0
## Fire arrows: hold the bow or crossbow near a flame (or shoot through one) to light the shot.
const LIGHT_REACH := 60.0
const ARROW_LIT_TIME := 12.0
var arrow_lit := 0.0
const SWAP_DELAY := 0.2
## Bow: holding the draw.
var drawing := false
var draw_t := 0.0
## Kick upgrades (Boot tree).
var kick_damage := 0
var kick_stun := SHOVE_STUN
var kick_arc := SHOVE_ARC
## Hide tree.
var second_wind_ready := false
var _dodge_stumbled: Array = []
var _last_cd := SLASH_COOLDOWN
var kick_force := SHOVE_FORCE
var bonus_armor := 0
var dodge_cooldown := DODGE_COOLDOWN
var _swing_reach := SLASH_RANGE
var _swing_arc := SLASH_ARC
var combo_timer := 0.0
var crit_ready := false
var swing_dir := Vector2.RIGHT
var shake := 0.0
## Camera kick: a push of the view along a blow (yours or theirs) that springs back.
var _cam_kick := Vector2.ZERO
## A red flash round the screen's edge when you're hurt (the HUD draws it).
var hurt_flash := 0.0
## Hit-stop by weight (real seconds of near-freeze): a cut, a heavy blow, the blow that kills.
const STOP_LIGHT := 0.06
const STOP_HEAVY := 0.11
const STOP_KILL := 0.05
const STOP_PARRY := 0.16

## COMMITTED ATTACKS (melee). Holding the button no longer swings over and over.
##   TAP     a light blow. Tap again in rhythm (as the last one finishes, not while it's still
##           going) and the chain goes on to its finisher. Mash, and the chain breaks: you're
##           back to the opener, and guards brace against the same clumsy opener (Enemy.gd).
##   HOLD    wind up a heavy blow (you walk slowly); let go to strike. Full power at
##           HEAVY_CHARGE: more damage, a big knock, and it breaks a man's footing and guard.
## A chain's last hit and a heavy blow leave you OPEN for a moment (no attacking; a dodge
## still cancels it), and so does a blow that hits nothing. They pounce on openings.
const TAP_TIME := 0.16
const HEAVY_CHARGE := 0.45
const HEAVY_SLOW := 0.5
const CHAIN_WINDOW := 0.3
const CHAIN_BUFFER := 0.08
const FINISH_RECOVERY := 0.18
const HEAVY_RECOVERY := 0.2
const WHIFF_RECOVERY := 0.06
## How much a blow unsettles (see Enemy.gd, footing): a light cut 1, a chain's end 2, a full
## heavy 4, times the weapon's weight.
const FOOT_MULT := {"maul": 2.0, "skillet": 1.5, "flail": 1.5, "pike": 1.2, "fists": 1.6}
const KICK_FOOT := 1.0
var _press_t := -1.0
var _charge := 0.0
var _queued := false
var _mashed := false
var _swing_sloppy := false
var open_t := 0.0
var feet: Area2D
var sprite: Node2D
var overlay: Node2D
# Footsteps: a sound for each step, by floor material.
const STEP_INTERVAL := 0.38
const STEP_MATERIALS := ["straw", "sand", "stone", "brick", "wood", "water", "iron"]
var floor_material := "stone"

# --- Gear effects -------------------------------------------------------------------
## Your armour is the pieces you wear. Each soaks this much of a blow ("armor") and is then
## knocked off: it flies off you and lands on the floor, where you can grab it back (mid-fight
## if you dare; it's lost in a pit or water). Whatever's still lying there comes back when the
## wave is cleared. The big bronze pieces (cuirass and helm) take two (they dent first), but
## they're heavy: each makes your roll shorter, and in both, rotten boards give under you.
const GEAR_STATS := {
	"head": {1: {"armor": 1}, 2: {"armor": 1}, 3: {"armor": 2, "heavy": true}},
	"torso": {1: {"armor": 1}, 2: {"armor": 1}, 3: {"armor": 2, "heavy": true}},
	"hands": {0: {"armor": 0}, 1: {"armor": 1}, 2: {"armor": 1}, 3: {"armor": 1}},
	"feet": {1: {"armor": 1}, 2: {"armor": 1}, 3: {"armor": 1}},
	"back": {1: {"armor": 1}, 2: {"armor": 1}, 3: {"armor": 1}},
}
const GEAR_SLOTS := ["torso", "head", "feet", "hands", "back"]
## Each heavy piece makes your roll this much shorter.
const HEAVY_ROLL := 0.1
## Wear this many heavy pieces and rotten boards give under you, as under a Gaoler.
const HEAVY_BOARDS := 2
## How far a piece flies when it's knocked off you.
const SHED_DIST := Vector2(55.0, 90.0)
const GEAR_NAMES := {
	"hands": {0: "broken shackles", 1: "cloth wraps", 2: "leather gloves", 3: "bronze gauntlets"},
	"feet": {1: "rag foot-wraps", 2: "leather boots", 3: "iron greaves"},
	"torso": {1: "leather jerkin", 2: "Gaolwarden mail and tabard", 3: "bronze cuirass"},
	"head": {1: "hood", 2: "Gaolwarden helm", 3: "imperial bronze helm"},
	"back": {1: "tattered cloak", 2: "Gaolwarden cloak", 3: "Rift-teal mantle"},
}
## Relics taken this run (Relics.gd): each bends a rule.
var relics := {}
const Relics = preload("res://scripts/Relics.gd")
const IceField = preload("res://scripts/IceField.gd")
const BURST_REACH := 110.0        # Burst plate, Come back swinging: how far they reach.
const ECHO_DELAY := 0.32          # Second boot: the free kick follows this long after.
const COLD_FREEZE := 1.6          # Cold blood: how long he's frozen.
const PAIN_REACH := 85.0          # Shared pain: how near the next man must be.
const BOULDER_ROLL := 0.75
var _echo_t := 0.0
var _echoing := false
var _dodge_from := Vector2.ZERO

func has_relic(id: String) -> bool:
	return relics.has(id)

func take_relic(id: String) -> void:
	relics[id] = true
	Fx.popup(self, global_position + Vector2(0, -70), String(Relics.ALL[id].name).to_upper(), Relics.ALL[id].tint)
	Fx.ring(self, global_position, 60.0, Relics.ALL[id].tint)
	if id == "glassedge":
		_restore_armour()   # (Nothing left in it.)

## Everyone within `reach` is thrown back off his feet.
func _burst(reach: float, color: Color) -> void:
	Fx.ring(self, global_position, reach, color)
	Sfx.play(self, "slam")
	add_shake(6.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		var d: Vector2 = e.global_position - global_position
		if not e.is_dying() and d.length() <= reach:
			e.apply_knockback((d.normalized() if d.length() > 1.0 else aim) * 340.0, 0.9)

## Frost foot: water ahead of a roll freezes before you get there.
func _freeze_ahead() -> void:
	for d: float in [30.0, 70.0, 110.0]:
		var at := global_position + dodge_dir * d
		if Fx.hazard_at(self, at) == "water" or Fx.inside_hazard_rim(self, at) == "water":
			# One patch, long enough that the roll ends on it with ice to spare.
			IceField.ensure(self).add_patch(at + dodge_dir * 60.0, 95.0)
			Fx.frost_burst(self, at + dodge_dir * 40.0, 70.0)
			return

## Cinder step: a line of fire from where the roll began, stopping short of where you are.
func _cinder_trail() -> void:
	var field := get_tree().get_first_node_in_group("fire_field")
	var line := global_position - _dodge_from
	if field == null or line.length() < 50.0:
		return
	var d := 0.0
	while d <= line.length() - 44.0:
		field.ignite_at(_dodge_from + line.normalized() * d, field.FUEL.spark)
		d += 14.0

## Armour points left, all told: on your pieces, then your skin (bonus_armor: upgrades).
var armor: int:
	get: return _bonus_left + _hits_left()
	set(v): _set_armor(v)
## Armour when whole: every piece you wear, every piece knocked off you that's still lying
## about (its empty shield shows on the HUD), and your skin. (Set directly: skin.)
var armor_max: int:
	get: return bonus_armor + _pieces_max()
	set(v):
		var was := bonus_armor
		bonus_armor = maxi(v - _pieces_max(), 0)
		_bonus_left = clampi(_bonus_left + maxi(bonus_armor - was, 0), 0, bonus_armor)   # New skin comes whole.
## Points left on each piece you wear (slot -> points).
var piece_hits := {}
## Pieces knocked off you and still lying where they landed (slot -> GearPickup).
var shed := {}
var _bonus_left := 0
var _step_timer := 0.0
var _step_player: AudioStreamPlayer2D
var _step_sounds := {}
## Footstep loudness in dB per material.
const STEP_VOLUME := {"straw": -14.0, "sand": -13.0, "stone": -10.0, "brick": -11.0, "wood": -6.0, "water": -6.0, "iron": -3.0}

@onready var camera: Camera2D = $Camera2D

func _ready() -> void:
	add_to_group("player")
	motion_mode = MOTION_MODE_FLOATING
	collision_layer = L.PLAYER
	collision_mask = L.PLAYER_MASK
	health = max_health
	charges = secondary_max_charges
	last_safe = global_position
	_setup_step_sounds()
	sprite = CharacterSprite.new()
	sprite.gear = {"hands": 0}   # Broken shackles.
	add_child(sprite)
	_restore_armour()
	# Weapon, swing arcs and aim guides draw on top of the sprite.
	overlay = Node2D.new()
	add_child(overlay)
	overlay.draw.connect(_draw_overlay)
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

# --- Info for the HUD ------------------------------------------------------------

func loadout_name() -> String:
	var lv: int = levels.get(weapon, 1)
	var nm: String = Arsenal.WEAPONS[weapon].name
	if Arsenal.max_level(weapon) > 1:
		nm += "  " + Arsenal.level_name(weapon, lv, forks.get(weapon, ""), forks2.get(weapon, ""))
	return nm

func primary_name() -> String:
	match Arsenal.WEAPONS[weapon].kind:
		"crossbow", "bow": return "Shoot  (%d bolts)" % bolts
		"sling": return "Sling"
		"throw": return "Throw  x%d" % items.get(weapon, 0)
	return "Attack"

func secondary_name() -> String:
	return "Kick"

func primary_ready() -> float:
	return 1.0 - clampf(primary_cd / maxf(_last_cd, 0.01), 0.0, 1.0)

## Thunderfoot: kick charges come back faster.
var kick_cd_mult := 1.0
func _secondary_cooldown() -> float:
	return SHOVE_COOLDOWN * kick_cd_mult

## Progress towards the next charge (1.0 when all charges are full).
func secondary_ready() -> float:
	if charges >= secondary_max_charges:
		return 1.0
	return 1.0 - clampf(charge_cd / _secondary_cooldown(), 0.0, 1.0)

func dodge_ready() -> float:
	return 1.0 - clampf(dodge_cd / (dodge_cooldown + DODGE_TIME), 0.0, 1.0)

# --- Main loop -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if is_dead:
		velocity = velocity.move_toward(Vector2.ZERO, 1500.0 * delta)
		move_and_slide()
		queue_redraw()
		return

	primary_cd = maxf(primary_cd - delta, 0.0)
	dodge_cd = maxf(dodge_cd - delta, 0.0)
	invuln = maxf(invuln - delta, 0.0)
	grace_t = maxf(grace_t - delta, 0.0)
	shocked = maxf(shocked - delta, 0.0)
	manacled = maxf(manacled - delta, 0.0)
	swing_time = maxf(swing_time - delta, 0.0)
	if burn_time > 0.0:
		_burn(delta)
		if is_dead:
			return
	_light_arrow(delta)
	if _smash_timer > 0.0:
		_smash_timer -= delta
		if _smash_timer <= 0.0:
			_land_smash()
	combo_timer = maxf(combo_timer - delta, 0.0)
	open_t = maxf(open_t - delta, 0.0)
	if combo_timer <= 0.0:
		combo_step = 0
	if charges < secondary_max_charges:
		charge_cd -= delta
		if charge_cd <= 0.0:
			charges += 1
			charge_cd = _secondary_cooldown() if charges < secondary_max_charges else 0.0

	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if using_pad:
		# The guard a blow would find right now (the ring), with the stick at rest.
		pad_lock = _pad_target(float(wstats().get("reach", SLASH_RANGE)) + 60.0) if _pad_stick_idle() else null
		overlay.queue_redraw()
		# Twin-stick: the right stick aims; with it at rest you face where you're walking.
		var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
		if stick.length() > 0.3:
			aim = _assist(stick.normalized())
		elif input.length() > 0.3 and not drawing:
			aim = _assist(input.normalized())
	elif mouse_aim:
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length() > 2.0:
			aim = to_mouse.normalized()
	if god:
		health = max_health
		invuln = maxf(invuln, 0.2)
	if _echo_t > 0.0:
		_echo_t -= delta
		if _echo_t <= 0.0 and not is_dead and not knocked and not is_holding():
			_echoing = true   # Second boot: the free kick (which has no echo of its own).
			_shove()
			_echoing = false
	if dodge_time > 0.0:
		dodge_time -= delta
		velocity = dodge_dir * DODGE_SPEED * roll_scale()
		if upgrades.has("shadowstep"):
			_shadow_stumble()
		if dodge_time <= 0.0:
			_end_dodge()
	elif frozen_t > 0.0:
		# Frozen solid (your own frostglass's splash): nothing moves but what hits you. A dodge
		# breaks you out, at the cost of the dodge.
		frozen_t = maxf(frozen_t - delta, 0.0)
		velocity = hurt_velocity
		hurt_velocity = hurt_velocity.move_toward(Vector2.ZERO, HURT_FRICTION * 0.4 * delta)
		_cancel_attack_input()
		if Input.is_action_just_pressed("dodge") and dodge_cd <= 0.0:
			frozen_t = 0.0
			dodge_cd = dodge_cooldown
			Fx.ring(self, global_position, 26.0, Color(0.85, 0.95, 1.0, 0.9))
			Sfx.play(self, "crate_break", Vector2.INF, -6.0, 1.6)
	else:
		var speed := SPEED
		if last_stand():
			speed *= 1.25
		if drawing:
			speed *= 0.55   # Drawing a bow: slow, steady steps.
		if _charge > 0.0:
			speed *= HEAVY_SLOW   # Winding up a heavy blow.
		if held != null:
			speed *= 0.6   # Carrying a man.
		elif held_thing != "":
			speed *= 0.85
		if shocked > 0.0:
			speed *= 0.3
		if manacled > 0.0:
			speed *= MANACLE_SLOW
		if between_waves:
			speed *= BREAK_SPEED
		on_ice = Fx.frozen_at(self, global_position)
		var want := input * speed
		if on_ice:
			# Slippery: your feet only slowly catch up with where you want to go.
			_walk_vel = _walk_vel.move_toward(want, ICE_ACCEL * delta)
		else:
			_walk_vel = want
		velocity = _walk_vel + hurt_velocity
		hurt_velocity = hurt_velocity.move_toward(Vector2.ZERO, HURT_FRICTION * (ICE_HURT_FRICTION if on_ice else 1.0) * delta)
		# On a pad, A, X and the d-pad work the upgrade trees while they're open: no rolling,
		# picking up or swapping weapons by accident as you buy.
		var pad_menu := menu_open and using_pad
		if Input.is_action_just_pressed("dodge") and dodge_cd <= 0.0 and manacled <= 0.0 and not pad_menu:
			start_dodge(input if input != Vector2.ZERO else aim)
		if Input.is_action_just_pressed("interact") and not pad_menu:
			pick_up()
		if Input.is_action_just_pressed("weapon_next") and not pad_menu:
			cycle_weapon(1)
		if Input.is_action_just_pressed("weapon_prev") and not pad_menu:
			cycle_weapon(-1)
		if not menu_open:
			_update_grab()
		if menu_open:
			drawing = false   # Clicking the trees' buttons mustn't swing or kick.
			_cancel_attack_input()
		elif is_holding():
			_cancel_attack_input()
			if Input.is_action_just_pressed("primary"):
				throw_held()
		elif weapon == "bow":
			# Hold to draw, release to loose.
			if Input.is_action_pressed("primary"):
				if primary_cd <= 0.0 and bolts > 0:
					if not drawing:
						Sfx.play(self, "bow_draw")
					drawing = true
					draw_t += delta
			elif drawing:
				use_primary()
		elif Arsenal.WEAPONS[weapon].kind != "melee":
			if Input.is_action_just_pressed("primary"):
				use_primary()
		else:
			_melee_input(delta)
		if upgrades.has("chargekick") and not menu_open and not is_holding():
			# Haymaker: hold to wind up, let go to kick.
			if Input.is_action_just_pressed("secondary") and charges > 0:
				_kick_hold = 0.0
			elif _kick_hold >= 0.0 and Input.is_action_pressed("secondary"):
				var was := _kick_hold
				_kick_hold = minf(_kick_hold + delta, 1.0)
				if was < 1.0 and _kick_hold >= 1.0:
					Fx.ring(self, global_position, 26.0, Color(1.0, 0.8, 0.4, 0.9))
					Sfx.play(self, "ui", Vector2.INF, -6.0, 1.6)
			elif _kick_hold >= 0.0:
				_kick_power = 1.0 + 1.5 * _kick_hold
				_kick_hold = -1.0
				use_secondary()
				_kick_power = 1.0
		elif Input.is_action_just_pressed("secondary") and not menu_open and held != null and is_brawler():
			suplex()
		elif Input.is_action_just_pressed("secondary") and not menu_open and not is_holding():
			use_secondary()
	move_and_slide()
	_update_knocked()
	_update_sprite(delta)
	_footsteps(delta)
	queue_redraw()

## While being thrown by a hit, the player can slide over a rim and fall in.
func _update_knocked() -> void:
	if knocked:
		for area in feet.get_overlapping_areas():
			var hazard = area.get_parent()
			if hazard != null and hazard.is_in_group("hazard"):
				_fall(hazard.kill_cause())
				return
		if hurt_velocity.length() < 20.0:
			knocked = false
			collision_mask = L.PLAYER_MASK
	elif dodge_time <= 0.0:
		# The ground can go from under you: a crumbling rim bites into the floor you stand on.
		# (A direct query: the feet's overlap list lags a frame behind a respawn.)
		var under := Fx.hazard_at(self, global_position)
		if under == "":
			# Stuck inside a hazard's rim (the floor broke away round you) for a moment: in you go.
			var rim := Fx.inside_hazard_rim(self, global_position)
			_rim_t = _rim_t + get_physics_process_delta_time() if rim != "" else 0.0
			if _rim_t >= 0.5:
				under = rim
		if under != "":
			_rim_t = 0.0
			_fall(under)
			return
		if _rim_t <= 0.0:
			last_safe = global_position   # Only firm ground counts (not a rim you're teetering on).

## Where to put you back after a fall: the last firm ground, or near it if that has since
## crumbled away too.
## Never a spot inside a hazard or its rim: put back there, you'd fall straight in again, and
## again, every frame (a molten spill or a flood over your last footing could do that).
func _safe_ground() -> Vector2:
	if _firm(last_safe):
		return last_safe
	var space := get_world_2d().direct_space_state
	var q := PhysicsPointQueryParameters2D.new()
	q.collision_mask = L.WORLD | L.LOW_COVER | L.HAZARD_EDGE
	for r in range(24, 1600, 16):
		for i in 24:
			var cand := last_safe + Vector2.RIGHT.rotated(TAU * i / 24.0) * float(r)
			q.position = cand
			if _firm(cand) and space.intersect_point(q, 1).is_empty():
				return cand
	return last_safe

## Solid floor: not in a hazard, not on its rim.
func _firm(pos: Vector2) -> bool:
	return Fx.hazard_at(self, pos) == "" and Fx.inside_hazard_rim(self, pos) == ""

func _footsteps(delta: float) -> void:
	var floor_node := Fx.floor_at(self, global_position)
	floor_material = floor_node.material_at(global_position) if floor_node != null else "stone"
	var moving := velocity.length() > 40.0 and not knocked
	if not moving:
		_step_timer = minf(_step_timer, STEP_INTERVAL * 0.5)
		return
	_step_timer -= delta
	if _step_timer > 0.0:
		return
	_step_timer = STEP_INTERVAL
	_play_step(floor_material)

## Footstep sounds: every WAV named <material>_<n>.wav in assets/audio/steps, played with a
## little random pitch and volume so repeats don't sound mechanical.
func _setup_step_sounds() -> void:
	_step_player = AudioStreamPlayer2D.new()
	_step_player.max_distance = 900.0
	Sfx._ensure_bus()
	_step_player.bus = Sfx.BUS   # The same stone-hall echo as everything else.
	add_child(_step_player)
	for mat in STEP_MATERIALS:
		var rnd := AudioStreamRandomizer.new()
		rnd.random_pitch = 1.12
		rnd.random_volume_offset_db = 2.0
		for i in 8:
			var path := "res://assets/audio/steps/%s_%d.wav" % [mat, i]
			var snd := Assets.sound(path) if Assets.exists(path) else null
			if snd != null:
				rnd.add_stream(-1, snd)
		if rnd.streams_count > 0:
			_step_sounds[mat] = rnd

func _play_step(mat: String) -> void:
	if not _step_sounds.has(mat):
		return
	_step_player.stream = _step_sounds[mat]
	_step_player.volume_db = STEP_VOLUME.get(mat, -10.0)
	_step_player.play()

func gear() -> Dictionary:
	return sprite.gear if sprite != null else {}

## Put on a piece of gear, whole. Returns the tier it replaced (-1 if the slot was empty).
func equip(slot: String, tier: int) -> int:
	var old: int = gear().get(slot, -1)
	sprite.set_gear(slot, tier)
	if shed.has(slot):
		# Something else on in its place: a piece knocked off earlier is just gear lying there now.
		var s0: Variant = shed[slot]
		if is_instance_valid(s0):
			s0.shed = false
		shed.erase(slot)
	var pts := piece_armour(slot, tier)
	if pts > 0 and not has_relic("glassedge"):
		piece_hits[slot] = pts
	else:
		piece_hits.erase(slot)
	return old

## How much a piece soaks.
static func piece_armour(slot: String, tier: int) -> int:
	return int(GEAR_STATS.get(slot, {}).get(tier, {}).get("armor", 0))

static func piece_heavy(slot: String, tier: int) -> bool:
	return bool(GEAR_STATS.get(slot, {}).get(tier, {}).get("heavy", false))

## Heavy pieces you're wearing.
func heavy_count() -> int:
	var n := 0
	for slot: String in GEAR_SLOTS:
		if gear().has(slot) and piece_heavy(slot, int(gear()[slot])):
			n += 1
	return n

## Heavy enough that rotten boards give under you (RottenPlank.gd).
func is_heavy() -> bool:
	return heavy_count() >= HEAVY_BOARDS or has_relic("boulder")

## How far a roll takes you, by the weight you wear (1: no heavy pieces).
func roll_scale() -> float:
	return maxf(1.0 - HEAVY_ROLL * heavy_count(), 0.5) * (BOULDER_ROLL if has_relic("boulder") else 1.0)

func _hits_left() -> int:
	var n := 0
	for v: int in piece_hits.values():
		n += v
	return n

func _pieces_max() -> int:
	var n := 0
	for slot: String in GEAR_SLOTS:
		if gear().has(slot):
			n += piece_armour(slot, int(gear()[slot]))
		elif shed.has(slot) and is_instance_valid(shed[slot]):
			n += piece_armour(slot, int(shed[slot].tier))
	return n

func _set_armor(v: int) -> void:
	if v >= armor:
		_restore_armour()
	else:
		_soak(armor - v, Vector2.ZERO)

## Whole again (a wave cleared, bandages from the debug panel): every piece knocked off you that's
## still lying about is back on, every dent beaten out, and your skin's armour is back.
func _restore_armour() -> void:
	for slot: String in shed.keys():
		var g: Variant = shed[slot]
		if is_instance_valid(g) and not gear().has(slot):
			sprite.set_gear(slot, int(g.tier))
			g.queue_free()
	shed.clear()
	piece_hits.clear()
	for slot: String in GEAR_SLOTS:
		if gear().has(slot):
			var pts := piece_armour(slot, int(gear()[slot]))
			if pts > 0:
				piece_hits[slot] = pts
	_bonus_left = bonus_armor
	if has_relic("glassedge"):
		piece_hits.clear()   # Your armour soaks nothing.
		_bonus_left = 0

## A blow of `amount` on your armour: the piece with the most left takes it (it dents, or it's
## knocked off, flying away from `from_dir`), then the next, then your skin. Returns what gets
## through to you.
func _soak(amount: int, from_dir: Vector2) -> int:
	while amount > 0:
		var best := ""
		for slot: String in GEAR_SLOTS:
			if int(piece_hits.get(slot, 0)) > int(piece_hits.get(best, 0)):
				best = slot
		if best == "":
			break
		var take := mini(int(piece_hits[best]), amount)
		piece_hits[best] = int(piece_hits[best]) - take
		amount -= take
		if int(piece_hits[best]) <= 0:
			_knock_off(best, from_dir)
		else:
			Fx.popup(self, global_position + Vector2(0, -40), "DENT", Color(0.8, 0.82, 0.9))
			Sfx.play(self, "clang", Vector2.INF, -2.0, 0.8)
	if amount > 0 and _bonus_left > 0:
		var t := mini(_bonus_left, amount)
		_bonus_left -= t
		amount -= t
		Fx.popup(self, global_position + Vector2(0, -36), "ARMOUR", Color(0.75, 0.8, 0.9))
		Sfx.play(self, "clang", Vector2.INF, -2.0)
	return amount

## A piece knocked off you: it flies off and lands a little way away, to be grabbed back.
func _knock_off(slot: String, from_dir: Vector2) -> void:
	var tier := int(gear().get(slot, 1))
	sprite.set_gear(slot, -1)
	piece_hits.erase(slot)
	var g: Area2D = (load("res://scripts/GearPickup.gd") as GDScript).new()
	g.slot = slot
	g.tier = tier
	g.shed = true
	var dir := from_dir.normalized() if from_dir.length() > 0.1 else Vector2.from_angle(randf() * TAU)
	dir = dir.rotated(randf_range(-0.6, 0.6))
	g.position = global_position
	g.toss(dir * randf_range(SHED_DIST.x, SHED_DIST.y))
	shed[slot] = g
	get_parent().add_child.call_deferred(g)
	Sfx.play(self, "clang", Vector2.INF, 0.0, 1.1)
	Fx.sparks(self, global_position + Vector2(0, -18), dir, "steel")
	if has_relic("burstplate"):
		_burst(BURST_REACH, Color(1.0, 0.8, 0.5, 0.9))

## A piece knocked off you landed somewhere it can't be got back (a pit, the water).
func lose_shed(g: Node) -> void:
	for slot: String in shed.keys():
		if shed[slot] == g:
			shed.erase(slot)

## The gear you're standing on (closest piece), or null.
func gear_at_feet() -> Node:
	var best: Node = null
	var best_d := INF
	for g in get_tree().get_nodes_in_group("gear_pickup"):
		var d: float = global_position.distance_to(g.global_position)
		if d <= g.REACH + RADIUS and d < best_d:
			best = g
			best_d = d
	return best

## Interact: put on the gear you're standing on.
func pick_up() -> bool:
	if is_dead:
		return false
	var g := gear_at_feet()
	if g != null:
		g.take(self)
		return true
	var r := rack_at_feet()
	if r != null:
		return r.buy(self)
	return false

## The rack you're standing at, or null.
func rack_at_feet() -> Node:
	var best: Node = null
	var best_d := INF
	for r in get_tree().get_nodes_in_group("rack"):
		var d: float = global_position.distance_to(r.global_position)
		if d <= r.REACH + RADIUS and d < best_d:
			best = r
			best_d = d
	return best

## What putting this piece on would change, e.g. "armour +1, heavy".
func gear_change_text(slot: String, tier: int) -> String:
	var cur0: int = gear().get(slot, -1)
	var parts := []
	var a0 := piece_armour(slot, cur0)
	var a1 := piece_armour(slot, tier)
	if a0 != a1:
		parts.append("armour %+d" % (a1 - a0))
	if piece_heavy(slot, tier) and not piece_heavy(slot, cur0):
		parts.append("heavy")
	elif piece_heavy(slot, cur0) and not piece_heavy(slot, tier):
		parts.append("lighter")
	var cur: int = gear().get(slot, -1)
	if cur >= 0:
		parts.append("replaces " + GEAR_NAMES[slot].get(cur, "?"))
	return ", ".join(parts)

## Skin armour changed (an upgrade): whole again.
func _recalc_gear() -> void:
	_restore_armour()

func gear_summary() -> String:
	return "armour %d/%d" % [armor, armor_max] if armor_max > 0 else ""

func _update_sprite(delta: float) -> void:
	if sprite == null:
		return
	# Frozen in Frostglass (frozen_t, set by the frost mechanics): an ice shell, the pose held.
	var fz: Variant = get("frozen_t")
	if sprite.has_method("set_frozen"):
		sprite.set_frozen(clampf(float(fz) / 0.25, 0.0, 1.0) if fz != null else 0.0)
	var moving := velocity.length() > 20.0
	var action := ""
	var phase := 0.0
	if swing_time > 0.0:
		action = swing_anim if swing_anim != "" else ("kick" if swing_kind == "shove" else "strike")
		phase = 1.0 - swing_time / swing_dur
	elif is_holding():
		action = "carry" if held != null else "carry_over"   # walking with it: CharacterSprite picks *_walk
	sprite.animate(aim, moving, false, action, phase, delta)
	var a := 1.0
	if invuln > 0.0 and int(invuln * 20.0) % 2 == 0:
		a = 0.35
	var tint := Color(1, 1, 1, a)
	if burn_time > 0.0:
		tint = Color(1.0, 0.65, 0.45, a)
	if shocked > 0.0 and fmod(shocked, 0.1) < 0.05:
		tint = Color(0.7, 1.6, 1.4, a)
	sprite.set_tint(tint)
	overlay.queue_redraw()

func _process(delta: float) -> void:
	if camera != null:
		camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake + _cam_kick
	shake = move_toward(shake, 0.0, 30.0 * delta)
	_cam_kick = _cam_kick.lerp(Vector2.ZERO, 1.0 - exp(-16.0 * delta))
	hurt_flash = maxf(hurt_flash - delta, 0.0)

func add_shake(amount: float) -> void:
	shake = maxf(shake, amount)
	if amount >= 3.0:   # The big knocks come through the pad too.
		Pad.rumble(clampf(amount / 14.0, 0.1, 0.8), clampf((amount - 4.0) / 12.0, 0.0, 0.9), 0.12 + amount * 0.01)

## Push the view `px` pixels along `dir`; it springs back over about a fifth of a second.
func kick_camera(dir: Vector2, px: float) -> void:
	_cam_kick = (_cam_kick + dir.normalized() * px).limit_length(12.0)

# --- Actions ---------------------------------------------------------------------

func use_primary() -> void:
	if primary_cd > 0.0 or is_dead or shocked > 0.0:
		return
	var wk: String = Arsenal.WEAPONS[weapon].kind
	if wk != "crossbow" and wk != "bow" and wk != "sling" and wk != "throw":
		_pad_face_target(float(wstats().get("reach", SLASH_RANGE)) + 60.0)
	match Arsenal.WEAPONS[weapon].kind:
		"crossbow": _fire_crossbow()
		"bow": _loose_arrow()
		"sling": _fire_sling()
		"throw": _throw_item()
		_: _slash()
	_last_cd = maxf(primary_cd, 0.01)

# --- Combat branch: weapons, hotbar, levels -------------------------------------

## Stats of the weapon in hand at its current level.
func wstats(id: String = "") -> Dictionary:
	if id == "":
		id = weapon
	return Arsenal.stats(id, levels.get(id, 1), forks.get(id, ""), forks2.get(id, ""))

func owns(id: String) -> bool:
	return owned.has(id)

## Add a weapon (or throwable) to the hotbar. Returns false if already owned.
func give_weapon(id: String, equip_now: bool = true) -> bool:
	if Arsenal.is_throwable(id):
		if items.get(id, 0) >= max_items():
			return false
		items[id] = items.get(id, 0) + 1
		if not owned.has(id):
			owned.append(id)
			_sort_hotbar()
		return true
	if owned.has(id):
		return false
	# One weapon per class: a new one replaces what you carried in that class.
	var old := carried_in_class(Arsenal.weapon_class(id))
	var was_held := old != "" and weapon == old
	if old != "":
		owned.erase(old)
		last_replaced = old
		Fx.popup(self, global_position + Vector2(0, -58), "%s  ->  %s" % [Arsenal.WEAPONS[old].short, Arsenal.WEAPONS[id].short], Color(0.9, 0.85, 0.6))
	else:
		last_replaced = ""
	owned.append(id)
	_sort_hotbar()
	# Levels and mastery stay with the weapon: buy it back later and it's as you left it.
	if not levels.has(id):
		levels[id] = 1
		mastery[id] = 0
	bolts = mini(bolts + Arsenal.WEAPONS[id].get("ammo", 0), max_bolts)
	if equip_now or was_held:
		switch_to(id)
	return true

## The weapon you carry in a class ("sidearm", "heavy", "ranged"), or "".
func carried_in_class(c: String) -> String:
	for w in owned:
		if not Arsenal.is_throwable(w) and Arsenal.weapon_class(w) == c:
			return w
	return ""

## Keep the hotbar in a fixed order: 1 sidearm, 2 two-hander, 3 ranged, then throwables.
func _sort_hotbar() -> void:
	owned.sort_custom(func(a, b): return Arsenal.slot_rank(a) < Arsenal.slot_rank(b))

func switch_to(id: String) -> void:
	if not owned.has(id) or id == weapon:
		return
	weapon = id
	combo_step = 0
	drawing = false
	draw_t = 0.0
	primary_cd = maxf(primary_cd, SWAP_DELAY)
	_last_cd = SWAP_DELAY
	Fx.popup(self, global_position + Vector2(0, -40), Arsenal.WEAPONS[id].name, Color(0.9, 0.9, 0.8))
	Sfx.play(self, "equip")

func switch_slot(i: int) -> void:
	if i >= 0 and i < owned.size():
		switch_to(owned[i])

func cycle_weapon(step: int) -> void:
	if owned.size() > 1:
		switch_slot(posmod(owned.find(weapon) + step, owned.size()))

## (Whether you're on a pad or the mouse and keyboard is noticed by Pad.gd, menus included.)

## On a pad with the right stick at rest, a blow or a kick goes to a guard: the nearest in front
## of you (a wide cone), else one right beside you. The stick, when held, aims exactly as pushed.
const PAD_CONE := 55.0      # Half-angle, degrees.
const PAD_CLOSE := 70.0     # Beside you: any direction.
var pad_lock: Node2D = null # The guard your next blow would go to (shown with a ring).

func _pad_target(reach: float) -> Node2D:
	var best: Node2D = null
	var best_d := INF
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying():
			continue
		var to: Vector2 = e.global_position - global_position
		var dist := to.length()
		if dist > reach:
			continue
		var ahead := absf(aim.angle_to(to)) <= deg_to_rad(PAD_CONE)
		if not ahead and dist > PAD_CLOSE:
			continue
		var score := dist + (0.0 if ahead else 60.0)   # In front wins over beside you.
		if score < best_d:
			best_d = score
			best = e
	return best

func _pad_stick_idle() -> bool:
	return Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down").length() <= 0.3

func _pad_face_target(reach: float) -> void:
	if not using_pad or not _pad_stick_idle():
		return
	var t := _pad_target(reach)
	if t != null:
		aim = (t.global_position - global_position).normalized()

## A little help on a stick: bend the aim onto a guard who's nearly in line.
func _assist(dir: Vector2) -> Vector2:
	var best: Node2D = null
	var best_angle := deg_to_rad(ASSIST_ANGLE)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying():
			continue
		var to: Vector2 = e.global_position - global_position
		if to.length() > ASSIST_RANGE:
			continue
		var a := absf(dir.angle_to(to))
		if a < best_angle:
			best_angle = a
			best = e
	if best == null:
		return dir
	return dir.slerp((best.global_position - global_position).normalized(), 0.75)

func _unhandled_input(event: InputEvent) -> void:
	if is_dead or get_tree().paused:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var i: int = event.physical_keycode - KEY_1
		if i >= 0 and i <= 8:
			switch_slot(i)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cycle_weapon(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_weapon(1)

## A kill credited to a weapon. Returns true when this kill makes a new level available.
func add_mastery(id: String) -> bool:
	if not owned.has(id) or Arsenal.is_throwable(id):
		return false
	mastery[id] = mastery.get(id, 0) + 1
	var nxt: int = levels.get(id, 1) + 1
	if nxt <= Arsenal.max_level(id) and mastery[id] == Arsenal.MASTERY_NEED.get(nxt, -1):
		Fx.popup(self, global_position + Vector2(0, -70), "%s: level %s ready" % [Arsenal.WEAPONS[id].short.to_upper(), Arsenal.ROMAN[nxt]], Color(1.0, 0.85, 0.4))
		Sfx.ui(self, "chime", -4.0)
		return true
	return false

## Can level `level` of weapon `id` be bought (mastery-wise)?
func level_unlocked(id: String, level: int) -> bool:
	return owned.has(id) and levels.get(id, 1) == level - 1 and level <= Arsenal.max_level(id) \
		and mastery.get(id, 0) >= Arsenal.MASTERY_NEED.get(level, 999) \
		and bosses_beaten >= int(Arsenal.BOSSES_NEED.get(level, 0))

func _mark(e: Node) -> void:
	if "last_weapon" in e:
		e.last_weapon = weapon

func _fire_crossbow() -> void:
	var st := wstats()
	if bolts <= 0:
		primary_cd = 0.3
		Fx.popup(self, global_position + Vector2(0, -24), "No bolts", Color(0.8, 0.8, 0.8))
		return
	bolts -= 1
	primary_cd = st.reload
	_swing("shoot", 0.18, "strike")
	Sfx.play(self, "crossbow_shot")
	_spawn_bolt(aim, st.dmg, st.knock, st.get("pierce", 0))
	arrow_lit = 0.0
	add_shake(1.5)

func _spawn_bolt(dir: Vector2, dmg: int, knock: float, pierce: int = 0, arrow: bool = false, downed_mult: int = 1) -> void:
	var b := Bolt.new()
	b.downed_mult = downed_mult
	b.direction = dir
	b.damage = dmg
	b.knock = knock
	b.pierce = pierce
	b.weapon_id = weapon
	b.arrow = arrow
	b.flaming = arrow_lit > 0.0 or upgrades.has("flametipped")
	b.position = global_position + dir * (RADIUS + 6.0)
	get_parent().add_child(b)

## Bow: hold to draw, release to shoot. The longer the draw, the harder the arrow.
func draw_ratio() -> float:
	return clampf(draw_t / float(wstats("bow").draw), 0.0, 1.0) if weapon == "bow" else 0.0

func _loose_arrow() -> void:
	var st := wstats()
	var ratio := draw_ratio()
	drawing = false
	draw_t = 0.0
	if bolts <= 0:
		primary_cd = 0.3
		Fx.popup(self, global_position + Vector2(0, -24), "No arrows", Color(0.8, 0.8, 0.8))
		return
	var full := ratio >= 1.0
	var dmg: int = st.dmg_full if full else st.dmg_quick
	var knock: float = lerpf(st.knock_quick, st.knock_full, ratio)
	primary_cd = st.cd
	_swing("shoot", 0.16, "strike")
	Sfx.play(self, "bow_shot", Vector2.INF, lerpf(-7.0, 0.0, ratio))
	var shots: int = st.get("volley", 1) if full else 1
	for i in shots:
		if bolts <= 0:
			break
		bolts -= 1
		var spread := (i - (shots - 1) * 0.5) * 0.18
		_spawn_bolt(aim.rotated(spread), dmg, knock, 0, true, int(st.get("downed_mult", 1)))
	arrow_lit = 0.0
	if full:
		add_shake(2.0)

func _fire_sling() -> void:
	var st := wstats()
	primary_cd = st.cd
	_swing("throw", 0.2, "strike")
	Sfx.play(self, "sling")
	var r := Rock.new()
	r.knock = st.knock
	r.stun = st.stun
	r.damage = st.dmg
	r.drops = false
	r.weapon_id = weapon
	r.foot = float(st.get("foot", 0.0))
	r.interrupts = st.get("interrupts", false)
	r.setup(global_position + aim * (RADIUS + 4.0), _rock_target())
	get_parent().add_child(r)

func _throw_item() -> void:
	var n: int = items.get(weapon, 0)
	if n <= 0:
		primary_cd = 0.3
		Fx.popup(self, global_position + Vector2(0, -24), "None left", Color(0.8, 0.8, 0.8))
		return
	items[weapon] = n - 1
	primary_cd = 0.6
	_swing("throw", 0.2, "strike")
	Sfx.play(self, "throw")
	var t := Throwable.new()
	t.kind = weapon
	var game := get_tree().get_first_node_in_group("game")
	t.stats = Arsenal.item_stats(weapon, game.item_quality() if game != null and game.has_method("item_quality") else 0)
	t.setup(global_position + aim * (RADIUS + 4.0), _rock_target())
	get_parent().add_child(t)
	if items[weapon] <= 0:
		# The last one's gone: off the hotbar, and back to your main weapon. (Buying or
		# picking one up puts it back.)
		var spent := weapon
		owned.erase(spent)
		if not owned.is_empty():
			switch_to(owned[0])

func use_secondary() -> void:
	if charges <= 0 or is_dead:
		return
	_pad_face_target(SHOVE_RANGE + 70.0)
	if charges >= secondary_max_charges:
		charge_cd = _secondary_cooldown()
	charges -= 1
	_shove()

func collect(kind: String, amount: int) -> bool:
	if kind == "bolt":
		if bolts >= max_bolts:
			return false
		bolts = mini(bolts + amount, max_bolts)
	elif kind == "food":
		if health >= max_health:
			return false
		health = mini(health + amount, max_health)
		health_changed.emit(health, max_health)
		Fx.popup(self, global_position + Vector2(0, -24), "+%d health" % amount, Color(0.7, 1.0, 0.6))
		Sfx.play(self, "eat")
		return true
	else:
		return false
	Fx.popup(self, global_position + Vector2(0, -24), "+%d %s" % [amount, kind + ("s" if amount > 1 else "")], Color(1.0, 0.95, 0.7))
	Sfx.play(self, "ammo")
	return true

func _in_arc(e: Node2D, reach: float, arc_degrees: float, dir: Vector2 = Vector2.ZERO) -> bool:
	if dir == Vector2.ZERO:
		dir = aim
	var to := e.global_position - global_position
	var d := to.length()
	var r: float = e.radius if "radius" in e else TARGET_RADIUS
	if d > reach + r:
		return false
	if d < RADIUS + r + 6.0 or arc_degrees >= 360.0:
		return true
	return absf(dir.angle_to(to)) <= deg_to_rad(arc_degrees) * 0.5

func _swing(kind: String, dur: float = SWING_FX_TIME, anim: String = "") -> void:
	swing_kind = kind
	swing_dir = aim
	swing_time = dur
	swing_dur = dur
	swing_anim = anim
	swing_spin = false

func start_dodge(dir: Vector2) -> void:
	dodge_dir = dir
	dodge_time = DODGE_TIME
	_dodge_from = global_position
	if has_relic("frostfoot"):
		_freeze_ahead()
	dodge_cd = dodge_cooldown + DODGE_TIME
	if upgrades.has("doubledodge"):
		# The first dodge leaves a second one ready straight after; the second costs the cooldown.
		if Time.get_ticks_msec() - _last_dodge_ms > 1500:
			_dodge_chain = 0
		if _dodge_chain == 0:
			dodge_cd = DODGE_TIME + 0.05
			_dodge_chain = 1
		else:
			_dodge_chain = 0
		_last_dodge_ms = Time.get_ticks_msec()
	Sfx.play(self, "dodge")
	_cancel_attack_input()
	drop_held()
	open_t = 0.0   # A dodge gets you out of an opening.
	if burn_time > 0.0:
		extinguish_fire("rolled it out")
	drawing = false
	draw_t = 0.0
	if upgrades.has("shadowstep"):
		_dodge_stumbled.clear()
		collision_mask = L.PLAYER_MASK & ~L.ENEMY   # Slip straight through guards.
	# Perfect dodge: slipping an attack that's about to land slows time and readies a critical hit.
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("attack_imminent") and e.attack_imminent() and global_position.distance_to(e.global_position) <= PERFECT_DODGE_REACH:
			crit_ready = true
			if has_relic("coldblood") and e.has_method("freeze"):
				e.freeze(COLD_FREEZE)
			Fx.popup(self, global_position + Vector2(0, -44), "PERFECT DODGE", Color(0.7, 0.95, 1.0))
			Sfx.ui(self, "slowmo", -4.0)
			Fx.hitstop(self, 0.5, 0.35)
			break

## Shadow step: guards you dodge through stumble.
func _shadow_stumble() -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying() or _dodge_stumbled.has(e):
			continue
		if e.global_position.distance_to(global_position) <= RADIUS + e.radius + 4.0:
			_dodge_stumbled.append(e)
			e.apply_knockback(dodge_dir.orthogonal() * 160.0 * (1.0 if randf() < 0.5 else -1.0), 0.7)
			Fx.popup(e, e.global_position + Vector2(0, -30), "STUMBLE", Color(0.75, 0.85, 1.0))

func _end_dodge() -> void:
	if Fx.frozen_at(self, global_position):
		_walk_vel = dodge_dir * SPEED   # A roll on the ice carries you on, sliding.
	if upgrades.has("shadowstep") and not knocked:
		collision_mask = L.PLAYER_MASK
	if has_relic("cinderstep") and not knocked:
		_cinder_trail()
	if upgrades.has("rollkick"):
		_shove()   # A free kick out of the roll: no charge spent.

func _shove() -> void:
	if has_relic("echo") and not _echoing:
		_echo_t = ECHO_DELAY
	_swing("shove", 0.22, "kick")
	Sfx.play(self, "kick")
	# A scuff of dust where the planted foot pushes off.
	Fx.ring(self, global_position + aim * 10.0 + Vector2(0, 6), 14.0, Color(0.7, 0.62, 0.5, 0.5))
	var hit := false
	var launched := false
	var force := kick_force * (1.6 if crit_ready else 1.0) * _kick_power
	var haymaker := _kick_power >= 1.8
	if haymaker:
		Fx.popup(self, global_position + Vector2(0, -44), "HAYMAKER!", Color(1.0, 0.8, 0.4))
	for e in get_tree().get_nodes_in_group("pushable"):
		if e.is_dying():
			continue
		if _in_arc(e, SHOVE_RANGE, kick_arc):
			if upgrades.has("kindling") and e.get("burn_time") != null and e.burn_time > 0.0:
				var field := get_tree().get_first_node_in_group("fire_field")
				if field != null:
					field.ignite_area(e.global_position, 56.0, field.FUEL.coals)
					Fx.popup(e, e.global_position + Vector2(0, -40), "KINDLING", Color(1.0, 0.6, 0.25))
			if haymaker and e.has_method("break_guard"):
				e.break_guard(aim)
			# Push straight along the aim so it's easy to predict where things go.
			var dmg := kick_damage + (1 if haymaker else 0)
			if dmg > 0 and e.is_in_group("enemy"):
				e.take_damage(dmg, "blade", false)
				if e.is_dying():
					continue
			if e.has_method("off_balance") and e.off_balance():
				# Off balance: nothing to brace against. He goes flying.
				e.launch(aim * force, kick_stun + 0.5)
				launched = true
			else:
				e.apply_knockback(aim * force, kick_stun)
				if e.has_method("unsettle") and not e.is_dying():
					e.unsettle(KICK_FOOT, aim)
			Sfx.play(e, "hit_blunt" if e.is_in_group("enemy") else "crate_hit", Vector2.INF, -2.0)
			if e.has_method("flinch"):
				e.flinch(aim, 6.0)
			Fx.sparks(e, e.global_position + Vector2(0, -6), aim, "blunt")
			hit = true
	# Braziers tip over and spill their coals; Rift coils discharge.
	for k in get_tree().get_nodes_in_group("kickable"):
		if _in_arc(k, SHOVE_RANGE, kick_arc) and k.kicked(aim, self):
			hit = true
	if not hit and upgrades.has("earthshaker"):
		_stamp()
		hit = true
	if hit:
		crit_ready = false
		add_shake(4.0)
		kick_camera(aim, 7.0 if launched else (5.0 if haymaker else 3.5))
		Fx.hitstop(self, STOP_HEAVY if haymaker or launched else STOP_LIGHT, 0.05)
		if launched:
			Sfx.play(self, "smash", Vector2.INF, -6.0, 1.3)

# --- Grab and throw ---------------------------------------------------------------------

func is_holding() -> bool:
	return held != null or held_thing != ""

## Each frame: let go of a man who's died or broken free, look for something to grab, and
## grab or throw on the button.
func _update_grab() -> void:
	if held != null and (not is_instance_valid(held) or held.is_dying() or held.get("held_by") != self):
		held = null
	grab_target = null if is_holding() else _find_grab()
	if Input.is_action_just_pressed("grab"):
		if is_holding():
			throw_held()
		else:
			try_grab()

## The nearest thing in front of you within reach that can be grabbed.
func _find_grab() -> Node:
	var best: Node = null
	var best_d := INF
	var pools := [get_tree().get_nodes_in_group("enemy"), get_tree().get_nodes_in_group("grabbable"), get_tree().get_nodes_in_group("crate")]
	for pool: Array in pools:
		for n in pool:
			if n.is_in_group("enemy") and not (n.has_method("grabbable") and (n.grabbable() \
					or (upgrades.has("titangrip") and n.has_method("titan_grabbable") and n.titan_grabbable()))):
				continue
			if n.is_in_group("crate") and n.is_dying():
				continue
			if not _in_arc(n, GRAB_REACH, 200.0):
				continue
			var d: float = global_position.distance_to(n.global_position)
			if d < best_d:
				best_d = d
				best = n
	return best

## Reaching for a man who's been thrown too often: he won't be picked up yet. Say so.
var _no_grip_said := 0.0
func _grip_refused() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _no_grip_said < 0.8:
		return
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.has_method("grip_refused") and e.grip_refused() and _in_arc(e, GRAB_REACH, 200.0):
			_no_grip_said = now
			Fx.popup(e, e.global_position + Vector2(0, -40), "NO GRIP", Color(0.85, 0.8, 0.7))
			Sfx.play(self, "hit_blunt", Vector2.INF, -10.0, 1.3)
			return

## The Brawler's human shield: a blow from in front of you lands on the man you're holding up.
func _shielded_by_held(from_pos: Vector2) -> bool:
	if not is_brawler() or held == null or not is_instance_valid(held) or held.is_dying():
		return false
	var to := from_pos - global_position
	return to.length() < 1.0 or absf(aim.angle_to(to)) <= deg_to_rad(75.0)

## Headbutt (GRAPPLE): reach for a man still on his feet and knock him off them.
var _headbutt_cd := 0.0
func _headbutt() -> bool:
	if not upgrades.has("headbutt") or Time.get_ticks_msec() / 1000.0 < _headbutt_cd:
		return false
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying() or not e.has_method("unsettle") or float(e.get("footing_max")) <= 0.0:
			continue
		if _in_arc(e, GRAB_REACH, 120.0):
			_headbutt_cd = Time.get_ticks_msec() / 1000.0 + 1.5
			_swing("shove", 0.18, "grab")
			e.take_damage(1, "blade", false)
			if not e.is_dying():
				e.unsettle(99.0, aim)
			Fx.popup(e, e.global_position + Vector2(0, -40), "HEADBUTT", Color(1.0, 0.75, 0.5))
			Sfx.play(self, "hit_blunt", Vector2.INF, -2.0, 0.85)
			add_shake(3.0)
			return true
	return false

## Grab what's in front of you. True if you took hold of something.
func try_grab() -> bool:
	if is_holding() or is_dead:
		return false
	var t := _find_grab()
	if t == null:
		if _headbutt():
			return false
		_grip_refused()
		return false
	_swing("grab", 0.2, "grab")
	if t.is_in_group("enemy"):
		held = t
		t.grabbed(self)
		Sfx.play(self, "hit_blunt", Vector2.INF, -6.0, 0.8)
	elif t.is_in_group("crate"):
		held_thing = "crate"
		held_look = ""
		t.queue_free()
		Sfx.play(self, "crate_hit", Vector2.INF, -4.0)
	else:
		held_thing = t.kind
		held_look = String(t.get("look")) if t.get("look") != null else ""
		t.queue_free()
		Sfx.play(self, "equip", Vector2.INF, -4.0)
	return true

## Throw what you hold, along your aim.
func throw_held() -> void:
	if not is_holding():
		return
	_swing("heave", 0.24, "heave")
	Sfx.play(self, "throw")
	if held != null:
		var e := held
		held = null
		e.thrown(aim * THROW_FORCE * throw_mult())
		add_shake(3.0)
		kick_camera(aim, 5.0)
	else:
		var t := Thrown.new()
		t.kind = held_thing
		t.look = held_look
		t.dir = aim
		t.position = global_position + aim * 16.0
		t.through = has_relic("runthrough")
		get_parent().add_child(t)
		held_thing = ""
		held_look = ""

## Let go without throwing (a dodge): a man shakes free; a thing drops at your feet.
func drop_held() -> void:
	if held != null:
		var e := held
		held = null
		if is_instance_valid(e) and not e.is_dying():
			e.break_free(false)
	elif held_thing != "":
		var g := Grabbable.new()
		g.kind = held_thing
		g.look = held_look
		g.position = global_position + aim * 14.0
		get_parent().add_child(g)
		held_thing = ""
		held_look = ""

# --- Committed attacks ---------------------------------------------------------------

## Tap for light blows in rhythm, hold for a heavy one (see TAP_TIME).
## On a pad a light blow goes the moment you pull the trigger (no waiting to see if it's a hold),
## and heavy blows have a button of their own (RB, "heavy"): hold to wind up, let go to strike.
func _pad_melee_input(delta: float) -> void:
	if Input.is_action_just_pressed("primary"):
		_cancel_attack_input()
		press_light()
	if Input.is_action_just_pressed("heavy"):
		_press_t = 0.0
		_charge = 0.0
	elif _press_t >= 0.0 and Input.is_action_pressed("heavy"):
		_press_t += delta
		if primary_cd <= 0.0 and not is_dead and shocked <= 0.0:
			var was := _charge
			_charge = minf(_charge + delta, HEAVY_CHARGE)
			if was < HEAVY_CHARGE and _charge >= HEAVY_CHARGE:
				Fx.ring(self, global_position, 30.0, Color(1.0, 0.95, 0.8, 0.9))
				Sfx.play(self, "ui", Vector2.INF, -8.0, 1.8)
	elif _press_t >= 0.0:
		var charged := _charge
		_cancel_attack_input()
		heavy_blow(maxf(charged, 0.05) / HEAVY_CHARGE)   # A quick tap: a light-wound heavy.
	if _queued and primary_cd <= 0.0:
		_queued = false
		_light_now()

func _melee_input(delta: float) -> void:
	if using_pad:
		_pad_melee_input(delta)
		return
	var tap := TAP_TIME
	if Input.is_action_just_pressed("primary"):
		_press_t = 0.0
		_charge = 0.0
	elif _press_t >= 0.0 and Input.is_action_pressed("primary"):
		_press_t += delta
		if _press_t >= tap and primary_cd <= 0.0 and not is_dead and shocked <= 0.0:
			var was := _charge
			_charge = minf(_charge + delta, HEAVY_CHARGE)
			if was < HEAVY_CHARGE and _charge >= HEAVY_CHARGE:
				Fx.ring(self, global_position, 30.0, Color(1.0, 0.95, 0.8, 0.9))
				Sfx.play(self, "ui", Vector2.INF, -8.0, 1.8)
	elif _press_t >= 0.0:
		var held := _press_t
		var charged := _charge
		_cancel_attack_input()
		if charged > 0.0:
			heavy_blow(charged / HEAVY_CHARGE)
		elif held < tap or primary_cd <= 0.0:
			press_light()
	if _queued and primary_cd <= 0.0:
		_queued = false
		_light_now()

func _cancel_attack_input() -> void:
	_press_t = -1.0
	_charge = 0.0

## How far a heavy blow is wound up, 0..1 (for drawing).
func heavy_ratio() -> float:
	return clampf(_charge / HEAVY_CHARGE, 0.0, 1.0)

## Open: after a chain's last hit, a heavy blow or a whiff. You can't attack (you can dodge).
func is_open() -> bool:
	return open_t > 0.0

## Just hit: nobody starts a new attack on you for a moment.
func in_grace() -> bool:
	return grace_t > 0.0

## Can a tap right now carry the chain on?
func chain_window() -> bool:
	return primary_cd <= 0.0 and combo_timer > 0.0 and combo_step > 0

## A tap. Ready: swing. Just before you're ready: it's queued (that's rhythm). Earlier, in the
## middle of a swing: you're mashing, and the chain breaks.
func press_light() -> void:
	if primary_cd > 0.0:
		if primary_cd <= CHAIN_BUFFER and open_t <= 0.0:
			_queued = true
		else:
			_mashed = true
		return
	_light_now()

func _light_now() -> void:
	if primary_cd > 0.0 or is_dead or shocked > 0.0:
		return
	if _mashed:
		combo_step = 0
	_swing_sloppy = _mashed
	_mashed = false
	use_primary()

## Let go of a wound-up blow. `k`: how far it was wound up, 0..1.
func heavy_blow(k: float) -> void:
	if primary_cd > 0.0 or is_dead or shocked > 0.0 or Arsenal.WEAPONS[weapon].kind != "melee":
		return
	k = clampf(k, 0.0, 1.0)
	var st: Dictionary = wstats().duplicate()
	var hits: int = st.dmg.size()
	var last := hits - 1
	var top := 0
	for d: int in st.dmg:
		top = maxi(top, d)
	var anim: String = Arsenal.WEAPONS[weapon].anim
	if st.get("whirl", false):
		_swing("slash", 0.32, "slash")
		swing_spin = true
	elif anim == "smash":
		_swing("slash", 0.38, "smash")
	elif anim == "thrust":
		_swing("slash", 0.24, "thrust")
		hurt_velocity += aim * float(st.get("lunge", 60.0)) * 1.4
	else:
		_swing("slash", 0.3, "slash")
		swing_spin = st.get("spin", false)
	_swing_sound(anim)
	Sfx.play(self, "swing_heavy", Vector2.INF, -4.0, 1.25)
	var dmg := top + (1 if k >= 0.99 else 0)
	var knock: float = float(st.knock[last]) * (1.2 + 0.5 * k)
	_swing_arc = st.arc[last]
	_swing_reach = float(st.reach) * 1.08
	if crit_ready:
		dmg *= 2
		knock *= 1.5
	st["heavy"] = true
	st["foot"] = (2.0 + 2.0 * k) * float(FOOT_MULT.get(weapon, 1.0))
	st["stun"] = maxf(float(st.get("stun", 0.0)), 0.4 * k)
	if st.has("heavy_bong"):
		# Skillet: the held blow rings every head around.
		st["bong_radius"] = maxf(float(st.get("bong_radius", 0.0)), float(st.heavy_bong))
	if st.get("whirl", false):
		# Flail: the held blow whirls right round and hooks everyone in reach.
		_swing_arc = 360.0
	primary_cd = float(st.cd[last]) + HEAVY_RECOVERY
	open_t = primary_cd
	combo_step = 0
	combo_timer = 0.0
	if st.has("delay"):
		_smash = {"dmg": dmg, "knock": knock, "st": st}
		_smash_timer = st.delay
		return
	_resolve_blow(dmg, knock, true, st)

func _slash() -> void:
	var st := wstats()
	var hits: int = st.dmg.size()
	var step := combo_step % hits
	primary_cd = st.cd[step]
	var anim: String = Arsenal.WEAPONS[weapon].anim
	var finisher := hits >= 3 and step == hits - 1
	if anim == "smash":
		_swing("slash", 0.38, "smash")
	elif anim == "thrust":
		_swing("slash", 0.2, "thrust")
		hurt_velocity += aim * float(st.get("lunge", 60.0))     # step into it
	elif finisher and st.get("spin", false):
		_swing("slash", 0.3, "slash")
		swing_spin = true
	else:
		_swing("slash", 0.3 if finisher else 0.17, "slash")
		swing_side = -1.0 if step % 2 == 1 else 1.0
	_swing_sound(anim)
	var dmg: int = st.dmg[step]
	var knock: float = st.knock[step]
	_swing_arc = st.arc[step]
	_swing_reach = st.reach
	if crit_ready:
		dmg *= 2
		knock *= 1.5
	var chain_end := hits >= 2 and step == hits - 1
	st = st.duplicate()
	st["sloppy"] = _swing_sloppy
	st["foot"] = (2.0 if chain_end else 1.0) * float(FOOT_MULT.get(weapon, 1.0)) * (1.0 + 0.5 * int(upgrades.get("knuckles", 0)) if weapon == "fists" else 1.0)
	if chain_end and st.get("finisher_breaks", false):
		st["foot"] = 99.0   # Sword: a clean chain's last cut takes his footing.
	_swing_sloppy = false
	if chain_end:
		primary_cd += FINISH_RECOVERY
		open_t = primary_cd
	combo_step = (step + 1) % hits
	combo_timer = primary_cd + CHAIN_WINDOW
	if st.has("delay"):
		# Raise it, bring it down: the blow lands a beat later, where you aimed when you swung.
		_smash = {"dmg": dmg, "knock": knock, "st": st}
		_smash_timer = st.delay
		return
	_resolve_blow(dmg, knock, finisher, st)

## Every weapon cuts the air differently.
func _swing_sound(anim: String) -> void:
	if anim == "smash":
		Sfx.play(self, "swing_heavy")
	elif weapon == "flail":
		Sfx.play(self, "flail")
	elif anim == "thrust":
		Sfx.play(self, "thrust")
	else:
		Sfx.play(self, "swing", Vector2.INF, 0.0, 0.92 if weapon == "skillet" else 1.0)

## What a landed blow sounds like: blades cut, heavy things thud (the skillet rings on its own).
func _impact_sound(e: Node, finisher: bool) -> void:
	if weapon == "skillet":
		return
	var blunt := weapon == "maul" or weapon == "flail"
	Sfx.play(e, "hit_blunt" if blunt else "hit_flesh", Vector2.INF, 2.0 if finisher else 0.0)

## The maul comes down: shockwave, dust, then the hit itself.
func _land_smash() -> void:
	if is_dead:
		return
	var at := global_position + swing_dir * (_swing_reach * 0.6)
	Fx.ring(self, at, _swing_reach * 0.9, Color(0.9, 0.85, 0.7, 0.7))
	Fx.ring(self, at, 26.0, Color(0.6, 0.55, 0.45, 0.8))
	Sfx.play(self, "smash", at)
	add_shake(5.0)
	var st: Dictionary = _smash.st
	_resolve_blow(_smash.dmg, _smash.knock, true, st)
	if st.has("quake"):
		# Quake: everyone near the impact is knocked off their feet.
		Fx.ring(self, at, st.quake, Color(1.0, 0.8, 0.5, 0.8))
		for e in get_tree().get_nodes_in_group("enemy"):
			if not e.is_dying() and e.global_position.distance_to(at) <= st.quake:
				e.apply_knockback((e.global_position - at).normalized() * 160.0, 0.9)

func _resolve_blow(dmg: int, knock: float, finisher: bool, st: Dictionary) -> void:
	var dir := swing_dir
	var hit := false
	var parried := false
	var blocked := false
	var bonged: Array = []
	var killed := false
	var parry_at := Vector2.INF
	var block_at := Vector2.INF
	var blunt := weapon == "maul" or weapon == "flail" or weapon == "skillet"
	if st.get("reflect", false):
		_swat_bolts(dir, st)
	for e in get_tree().get_nodes_in_group("pushable"):
		if e.is_dying():
			continue
		if _in_arc(e, _swing_reach, _swing_arc, dir):
			# Parry: a blow in the last moment of a guard's wind-up (or into his lunge) staggers him.
			# Some weapons (the skillet, a duellist's sword) parry much earlier.
			if e.has_method("can_be_parried") and e.can_be_parried(st.get("parry_bonus", 0.0)):
				e.parry(dir, upgrades.has("riposte") or st.get("riposte", false))
				_mark(e)
				parried = true
				parry_at = e.global_position
				if has_relic("backhand"):
					e.apply_knockback(dir * kick_force, kick_stun)
				continue
			# A shield stops blows from the front, unless you're swinging something heavy enough.
			# The flail's chain goes round it.
			if not st.get("wraps", false) and e.has_method("blocks") and e.blocks(global_position):
				# A maul smashes any guard; a heavy blow smashes a man's brace (not a shield).
				if st.get("breaks_shields", false) or (st.get("heavy", false) and e.get("guard_up") == null):
					e.break_guard(dir)
				else:
					blocked = true
					block_at = e.global_position
					if e.has_method("blocked_blow"):
						e.blocked_blow()
					continue
			_mark(e)
			var cut := dmg * (2 if last_stand() else 1) * (2 if has_relic("glassedge") else 1)
			e.take_damage(cut, "blade")
			if has_relic("sharedpain") and e.is_in_group("enemy"):
				_share_pain(e)
			_impact_sound(e, finisher)
			Fx.sparks(e, e.global_position + Vector2(0, -14), dir, "blunt" if blunt else "steel")
			if e.is_dying():
				killed = true
			elif e.has_method("flinch"):
				e.flinch(dir, 8.0 if finisher else 5.0)
			var kn := knock
			var edge := _edge_behind(e, dir) if st.get("edge_push", false) and kn > 0.0 and not e.is_dying() else -1.0
			if edge >= 0.0:
				# Pike: a drop behind him. He teeters, and the thrust carries him over.
				kn = maxf(kn, sqrt(2.0 * 1500.0 * (edge + 24.0)))
				if e.has_method("unsettle"):
					e.unsettle(99.0, dir)
				Fx.ring(e, e.global_position, 30.0, Color(1.0, 0.95, 0.45, 0.9))
			if st.has("crush") and "crush_t" in e:
				e.crush_t = 1.0   # Maul: if he meets a wall now, he's crushed.
				e.crush_dmg = int(st.crush)
			if kn < 0.0:
				# Yank: pull him in, to land just in front of you (a whirl: on his own side).
				# Speed for a slide that stops about 30 px in front of you (knock friction 1500).
				var side: Vector2 = (e.global_position - global_position).normalized() if _swing_arc >= 360.0 else dir
				var pull: Vector2 = global_position + side * 30.0 - e.global_position
				var v := sqrt(2.0 * 1500.0 * maxf(pull.length(), 0.0)) * clampf(absf(kn) / 300.0, 0.85, 1.3)
				e.apply_knockback(pull.normalized() * v, st.get("stun", 0.0))
				Fx.popup(e, e.global_position + Vector2(0, -30), "YANK", Color(0.9, 0.8, 0.6))
			else:
				e.apply_knockback(dir * kn, st.get("stun", 0.0))
			if not e.is_dying() and e.has_method("unsettle"):
				e.unsettle(float(st.get("foot", 2.0 if finisher else 1.0)), dir, st.get("sloppy", false))
			if weapon == "skillet":
				bonged.append(e)
			hit = true
	for e in bonged:
		_bong(e, st)
	if blocked:
		Fx.popup(self, global_position + Vector2(0, -44), "BLOCKED", Color(0.8, 0.8, 0.85))
		Sfx.play(self, "shield_block", global_position + dir * 20.0)
		Fx.sparks(self, block_at.lerp(global_position, 0.4) + Vector2(0, -12), -dir, "block")
		hurt_velocity = -dir * 220.0
		combo_step = 0
		add_shake(3.0)
		kick_camera(-dir, 4.0)
		Fx.hitstop(self, STOP_LIGHT, 0.05)
		return
	if parried:
		Fx.popup(self, global_position + Vector2(0, -44), "PARRY", Color(1.0, 0.95, 0.6))
		Sfx.play(self, "parry", global_position + dir * 16.0)
		Fx.sparks(self, parry_at.lerp(global_position, 0.5) + Vector2(0, -14), -dir, "parry")
		Fx.hitstop(self, STOP_PARRY, 0.05)
		add_shake(5.0)
		kick_camera(dir, 4.0)
	if not hit and not parried:
		# A blow into thin air: you're open a moment longer.
		primary_cd += WHIFF_RECOVERY
		open_t = maxf(open_t, primary_cd)
	if hit:
		crit_ready = false
		var weighty := finisher or blunt
		add_shake(6.0 if finisher else 2.0)
		kick_camera(dir, (6.0 if weighty else 3.0) + (2.0 if killed else 0.0))
		Fx.hitstop(self, (STOP_HEAVY if weighty else STOP_LIGHT) + (STOP_KILL if killed else 0.0), 0.05)

## Shared pain: the man nearest the one you cut is cut too.
func _share_pain(from: Node2D) -> void:
	var near: Node2D = null
	var best := PAIN_REACH
	for o in get_tree().get_nodes_in_group("enemy"):
		var d: float = o.global_position.distance_to(from.global_position)
		if o != from and not o.is_dying() and d <= best:
			best = d
			near = o
	if near != null:
		_mark(near)
		near.take_damage(1, "blade", false)
		Fx.sparks(near, near.global_position + Vector2(0, -14), (near.global_position - from.global_position).normalized(), "steel")

## Pike: how far behind him (along `dir`) a drop, water or fire starts; -1 if none close.
func _edge_behind(e: Node2D, dir: Vector2) -> float:
	var r: float = float(e.get("radius")) if e.get("radius") != null else 12.0
	for i in range(1, 8):
		var d := r + 10.0 * i
		if Fx.hazard_at(self, e.global_position + dir * d) != "":
			return d
	return -1.0

## The skillet rings out. With Dinner bell, everyone around is stunned too.
func _bong(e: Node, st: Dictionary) -> void:
	Fx.popup(e, e.global_position + Vector2(randf_range(-8, 8), -40), "BONG!", Color(1.0, 0.9, 0.5))
	Sfx.play(e, "bong")
	Fx.ring(e, e.global_position, 30.0, Color(1.0, 0.9, 0.5, 0.8))
	var r: float = st.get("bong_radius", 0.0)
	if r > 0.0:
		Fx.ring(e, e.global_position, r, Color(1.0, 0.85, 0.4, 0.7))
		for o in get_tree().get_nodes_in_group("enemy"):
			if o != e and not o.is_dying() and o.global_position.distance_to(e.global_position) <= r:
				o.apply_knockback((o.global_position - e.global_position).normalized() * 120.0, 0.9)

## Skillet: crossbow bolts in front of you are batted straight back at whoever shot them.
func _swat_bolts(dir: Vector2, st: Dictionary) -> void:
	for b in get_tree().get_nodes_in_group("bolt"):
		if not b.hostile or b.done:
			continue
		var to: Vector2 = b.global_position - global_position
		if to.length() <= _swing_reach + 40.0 and absf(dir.angle_to(to)) <= deg_to_rad(_swing_arc) * 0.6:
			var back: Vector2 = (b.shooter.global_position - b.global_position).normalized() if is_instance_valid(b.shooter) else -b.direction
			b.reflect(back, st.get("reflect_mult", 1))
			Fx.popup(self, b.global_position + Vector2(0, -20), "RETURNED!", Color(1.0, 0.9, 0.5))
			Sfx.play(self, "clang", b.global_position, -3.0, 1.3)

## Combat branch: apply an upgrade bought between waves (see UpgradeTree.gd).
## "lvl:<weapon>" raises a weapon one level; "fork:<weapon>:<a|b>" takes level IV.
func apply_upgrade(id: String) -> void:
	upgrades[id] = upgrades.get(id, 0) + 1
	if id.begins_with("lvl:"):
		var w := id.substr(4)
		levels[w] = levels.get(w, 1) + 1
		combo_step = 0
	elif id.begins_with("fork2:"):
		var parts2 := id.split(":")
		levels[parts2[1]] = 6
		forks2[parts2[1]] = parts2[2]
		combo_step = 0
	elif id.begins_with("fork:"):
		var parts := id.split(":")
		levels[parts[1]] = 4
		forks[parts[1]] = parts[2]
		combo_step = 0
	match id:
		"kick1":
			kick_force *= 1.17
		"thunderfoot":
			secondary_max_charges += 1
			charges = secondary_max_charges
			kick_cd_mult *= 0.7
		"kickmastery":
			kick_force *= 1.06
		"unbreakable":
			max_health += 2
			health = mini(health + 2, max_health)
		"toughness":
			max_health += 1
			health = mini(health + 1, max_health)
		"charge":
			secondary_max_charges += 1
			charges = secondary_max_charges
		"hobnails":
			kick_damage = 1
			kick_stun = 0.8
		"mule":
			kick_force *= 1.6
		"sweep":
			kick_arc = 180.0
		"hearty":
			max_health += 1
			health = mini(health + 2, max_health)
		"step":
			dodge_cooldown *= 0.8
		"ironskin":
			bonus_armor += 1
			_recalc_gear()
			armor = armor_max
		"secondwind":
			second_wind_ready = true
		"collar":
			bonus_armor += 1
			_recalc_gear()
			armor = armor_max
	health_changed.emit(health, max_health)

func _rock_target() -> Vector2:
	var to := (get_global_mouse_position() - global_position) if mouse_aim and not using_pad else aim * ROCK_RANGE
	return global_position + to.limit_length(ROCK_RANGE)

# --- Elements ----------------------------------------------------------------------

## Catch fire (standing in flames, or a burning guard's touch). Not mid-roll.
func ignite() -> void:
	if is_dead or dodge_time > 0.0 or floor_material == "water":
		return
	if frozen_t > 0.0:
		frozen_t = 0.0   # The fire melts you out (and that's all it does).
		Sfx.play(self, "quench", Vector2.INF, -4.0)
		return
	if burn_time <= 0.0:
		_burn_tick = BURN_TICK * 0.5
		Fx.popup(self, global_position + Vector2(0, -44), "ON FIRE! Roll!", Color(1.0, 0.55, 0.2))
		Sfx.play(self, "catch_fire")
	burn_time = BURN_TIME

func extinguish_fire(why: String = "put out") -> void:
	if burn_time <= 0.0:
		return
	burn_time = 0.0
	Fx.popup(self, global_position + Vector2(0, -40), why, Color(0.75, 0.85, 0.95))
	Sfx.play(self, "douse")
	Fx.ring(self, global_position, 22.0, Color(0.8, 0.85, 0.9, 0.8))

func _burn(delta: float) -> void:
	if floor_material == "water":
		extinguish_fire("hiss")
		var f := get_tree().get_first_node_in_group("fire_field")
		if f != null:
			f.steam_at(global_position, 30.0)
		return
	burn_time -= delta
	_burn_tick -= delta
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null:
		field.touch(global_position)   # You set the straw alight as you run.
	if _burn_tick <= 0.0:
		_burn_tick = BURN_TICK / pow(0.65, upgrades.get("asbestos", 0))   # Asbestos: less often.
		_hurt(1, "BURNING")

## Fire and lightning hurt straight through armour, with no knockback.
func _hurt(amount: int, text: String) -> void:
	if is_dead or god:
		return
	if amount >= health and second_wind_ready and upgrades.has("secondwind"):
		second_wind_ready = false
		amount = health - 1
		Fx.popup(self, global_position + Vector2(0, -50), "SECOND WIND", Color(1.0, 0.95, 0.6))
	amount = _crowd_saves(amount)
	health = maxi(health - amount, 0)
	Fx.popup(self, global_position + Vector2(0, -30), text, Color(1.0, 0.5, 0.35))
	Sfx.play(self, "player_hurt")
	add_shake(4.0)
	health_changed.emit(health, max_health)
	if health <= 0:
		_die()

## Thrown or dragged by something (a boss's chain, a harpoon line): no damage, just the push.
## Like a hit, it can carry you over a pit's rim.
func yank(push: Vector2) -> void:
	if is_dead:
		return
	hurt_velocity = push
	knocked = true
	drawing = false
	draw_t = 0.0
	collision_mask = L.PLAYER_KNOCK_MASK

## Shackled: half speed and no dodging for `t` seconds.
## A blunt blow (a mace, a cudgel, a hammer; GuardArms.gd): dazed for `t` seconds, slowed and
## unable to dodge, like a manacle but shorter.
func stagger(t: float) -> void:
	if is_dead or god:
		return
	manacled = maxf(manacled, t)
	Fx.ring(self, global_position + Vector2(0, -20), 18.0, Color(0.9, 0.9, 0.6, 0.9))

## A mace cracks armour as well as hurting: `n` points of it gone before the blow lands.
func crack_armour(n: int) -> void:
	if armor <= 0 or god or invuln > 0.0 or dodge_time > 0.0:
		return
	_soak(n, Vector2.ZERO)
	Fx.popup(self, global_position + Vector2(0, -50), "CRACK", Color(0.75, 0.8, 0.9))

## Caught in a frostglass splash: frozen solid for `t` seconds (not mid-roll).
func freeze(t: float) -> void:
	if is_dead or god or dodge_time > 0.0:
		return
	frozen_t = maxf(frozen_t, t)
	drop_held()
	Fx.popup(self, global_position + Vector2(0, -44), "FROZEN", Color(0.8, 0.92, 1.0))

func manacle(t: float) -> void:
	if is_dead or god:
		return
	manacled = maxf(manacled, t)
	Fx.popup(self, global_position + Vector2(0, -40), "MANACLED", Color(0.75, 0.75, 0.8))
	Sfx.play(self, "manacle")

## Caught in a steam valve's jet: scalded and shoved along it.
func scald(push: Vector2) -> void:
	if is_dead:
		return
	_hurt(1, "SCALDED")
	hurt_velocity = push
	knocked = true
	collision_mask = L.PLAYER_KNOCK_MASK

## Struck by Rift lightning. Mid-roll you're off the ground and it misses you.
func shock(amount: int = 1) -> bool:
	if is_dead or dodge_time > 0.0:
		return false
	if upgrades.has("insulated"):
		Fx.popup(self, global_position + Vector2(0, -36), "insulated", Color(0.7, 0.9, 1.0))
		return false
	shocked = SHOCK_TIME
	Sfx.play(self, "zap")
	drawing = false
	draw_t = 0.0
	if amount > 0:
		_hurt(amount, "ZAPPED")
	Fx.hitstop(self, 0.1, 0.05)
	return true

## Is a lit flame (torch, brazier, or fire on the floor) within reach?
func near_flame(reach: float = LIGHT_REACH) -> bool:
	for t in get_tree().get_nodes_in_group("torch"):
		if t.lit and t.global_position.distance_to(global_position) <= reach + (8.0 if t.brazier else 0.0):
			return true
	var field := get_tree().get_first_node_in_group("fire_field")
	return field != null and field.burning_near(global_position, reach * 0.6)

## A bow or crossbow held near a flame lights the next shot.
func _light_arrow(delta: float) -> void:
	if arrow_lit > 0.0:
		arrow_lit -= delta
		if arrow_lit <= 0.0:
			Fx.popup(self, global_position + Vector2(0, -36), "arrow burnt out", Color(0.7, 0.65, 0.6))
		return
	if not Arsenal.uses_bolts(weapon) or bolts <= 0:
		return
	if near_flame():
		arrow_lit = ARROW_LIT_TIME
		Fx.popup(self, global_position + Vector2(0, -40), "FIRE ARROW", Color(1.0, 0.6, 0.25))
		Sfx.play(self, "ignite_small", Vector2.INF, -6.0)

func take_damage(amount: int, from_pos: Vector2, knock: float = 320.0) -> void:
	if is_dead or invuln > 0.0 or dodge_time > 0.0 or god:
		return
	if _shielded_by_held(from_pos):
		held.take_damage(amount, "friendly", false)
		Fx.popup(held, held.global_position + Vector2(0, -40), "SHIELD", Color(0.85, 0.85, 0.75))
		Sfx.play(self, "hit_blunt", Vector2.INF, -4.0, 0.8)
		return
	amount += extra_hurt
	if armor > 0:
		amount = _soak(amount, global_position - from_pos)
	if amount >= health and second_wind_ready and upgrades.has("secondwind"):
		second_wind_ready = false
		amount = health - 1
		Fx.popup(self, global_position + Vector2(0, -50), "SECOND WIND", Color(1.0, 0.95, 0.6))
		Fx.hitstop(self, 0.4, 0.3)
	amount = _crowd_saves(amount)
	health = maxi(health - amount, 0)
	invuln = HIT_INVULN
	grace_t = HIT_GRACE
	Sfx.play(self, "hit_blunt")
	Sfx.play(self, "player_hurt")
	hurt_velocity = (global_position - from_pos).normalized() * (0.0 if has_relic("boulder") else knock)
	knocked = true
	collision_mask = L.PLAYER_KNOCK_MASK
	add_shake(6.0)
	kick_camera(global_position - from_pos, 9.0)
	hurt_flash = 0.35
	Fx.hitstop(self, 0.08, 0.05)
	health_changed.emit(health, max_health)
	if health <= 0:
		_die()

func _fall(cause: String) -> void:
	falls += 1
	knocked = false
	hurt_velocity = Vector2.ZERO
	collision_mask = L.PLAYER_MASK
	var spared := has_relic("backdrop") and not falls_kill
	var dmg := 0 if god or spared else (health if falls_kill else (WATER_FALL_DAMAGE if cause == "water" else PIT_FALL_DAMAGE))
	Fx.popup(self, global_position + Vector2(0, -24), {"pit": "FELL!", "water": "SPLASH!", "fire": "SEARED!"}.get(cause, "FELL!"), Color(1.0, 0.5, 0.4))
	Sfx.play(self, "splash" if cause == "water" else ("quench" if cause == "fire" else "body_fall"))
	Sfx.play(self, "player_hurt")
	if cause == "water":
		Fx.ring(self, global_position, 30.0, Color(0.6, 0.8, 1.0, 0.9))
		burn_time = 0.0
	Fx.hitstop(self, 0.4, 0.3)
	health = maxi(health - dmg, 0)
	health_changed.emit(health, max_health)
	last_safe = _safe_ground()
	global_position = last_safe
	if camera != null:
		camera.reset_smoothing()
	invuln = FALL_INVULN
	if spared:
		_burst.call_deferred(BURST_REACH, Color(0.8, 0.65, 1.0, 0.9))
	if cause == "fire" and not god:
		ignite.call_deferred()   # Out of the mould, still burning: roll or find water.
	if health <= 0:
		_die()

func _die() -> void:
	is_dead = true
	Pad.rumble(1.0, 1.0, 0.5)
	Sfx.play(self, "player_die")
	if sprite != null:
		sprite.set_lying(true)
		sprite.set_tint(Color(0.55, 0.5, 0.5))
	died.emit()

# --- Drawing ---------------------------------------------------------------------

func _draw() -> void:
	# Under the sprite: a contact shadow and the dodge trail.
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, RADIUS, Color(0, 0, 0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if sprite == null or not sprite.is_loaded():
		# Art missing: fall back to the old gray-box body so you're never invisible.
		draw_circle(Vector2.ZERO, RADIUS, Color(0.86, 0.8, 0.64) if not is_dead else Color(0.3, 0.28, 0.25))
		draw_circle(aim * 5.0, 4.0, Color(0.3, 0.25, 0.2))
	if is_dead:
		return
	if dodge_time > 0.0:
		draw_circle(-dodge_dir * 10.0 + Vector2(0, -10), RADIUS * 0.9, Color(0.86, 0.8, 0.64, 0.25))
		draw_circle(-dodge_dir * 20.0 + Vector2(0, -10), RADIUS * 0.75, Color(0.86, 0.8, 0.64, 0.12))
	_draw_attack_cues()

## On the floor round your feet: a heavy blow winding up (an arc filling round you, white when
## it's full), and the chain's beat (a bright notch where you're aiming while a tap carries on).
func _draw_attack_cues() -> void:
	draw_set_transform(Vector2(0, 2), 0.0, Vector2(1.0, 0.45))
	var r := RADIUS + 10.0
	if _charge > 0.0:
		var k := heavy_ratio()
		var full := k >= 1.0
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 4.0)
		draw_arc(Vector2.ZERO, r, -PI * 0.5, -PI * 0.5 + TAU * k, 32, Color(1, 1, 1, 0.95) if full else Color(1.0, 0.8, 0.45, 0.85), 4.0 if full else 3.0)
	elif chain_window():
		var a := aim.angle()
		draw_arc(Vector2.ZERO, r, a - 0.45, a + 0.45, 8, Color(1.0, 0.95, 0.7, 0.9), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

## On top of the sprite: swing arcs, the weapon and aim guides.
func _draw_overlay() -> void:
	if is_dead:
		return
	var o := overlay
	# Grab and throw: a hand over what you could grab; what you carry, over your head.
	if is_instance_valid(grab_target) and not is_holding():
		var at: Vector2 = grab_target.global_position - global_position + Vector2(0, -46)
		at += Vector2(0, sin(Time.get_ticks_msec() * 0.008) * 2.0)
		# A dark disc with a pale rim behind the hand: the brown glove on brown boards (or a
		# crate) otherwise gets lost.
		o.draw_circle(at, 9.5, Color(0.06, 0.05, 0.07, 0.78))
		o.draw_arc(at, 9.5, 0.0, TAU, 24, Color(0.93, 0.84, 0.62, 0.85), 1.5)
		Icons.draw(o, "hands", at, 0.8)
	if held_thing != "":
		Thrown.draw_thing(o, held_thing, Vector2(0, HOLD_OVER.get(held_thing, -40.0)), 0.0, 1.0, held_look)
	# On a pad: where your next cut goes (a chevron on the floor), and the guard it would find.
	if using_pad and not menu_open:
		var foot := Vector2(0, 6)
		var tip := foot + aim * 46.0
		var side := aim.orthogonal() * 7.0
		o.draw_polyline(PackedVector2Array([tip - aim * 8.0 + side, tip, tip - aim * 8.0 - side]), Color(1.0, 0.9, 0.6, 0.75), 2.5)
		if is_instance_valid(pad_lock) and not pad_lock.is_dying():
			var lp: Vector2 = pad_lock.global_position - global_position + Vector2(0, 4)
			o.draw_arc(lp, float(pad_lock.get("radius")) + 8.0, 0.0, TAU, 24, Color(1.0, 0.9, 0.6, 0.55), 2.0)
	var hand := Vector2(0, -9)   # Weapons are held at chest height.
	var alpha := 1.0
	# Where the weapon points right now, and how far it's pushed out (the pike's lunge).
	var wd := aim
	var ext := 0.0
	if swing_time > 0.0 and swing_kind == "shove":
		var k := swing_time / swing_dur
		var a := swing_dir.angle()
		var arc := deg_to_rad(kick_arc)
		for i in 3:
			o.draw_arc(Vector2.ZERO, SHOVE_RANGE * (0.55 + 0.2 * i), a - arc * 0.5, a + arc * 0.5, 18, Color(0.8, 0.9, 1.0, 0.5 * k), 3.0)
		# Speed lines along the kick.
		for i in 3:
			var off := swing_dir.orthogonal() * (i - 1) * 6.0
			o.draw_line(swing_dir * 10.0 + off, swing_dir * (SHOVE_RANGE * (0.5 + 0.5 * (1.0 - k))) + off, Color(1, 1, 1, 0.35 * k), 2.0)
	elif swing_time > 0.0 and swing_kind == "slash":
		var t := 1.0 - swing_time / swing_dur
		var a0 := swing_dir.angle()
		var reach := _swing_reach
		match swing_anim:
			"thrust":
				# Draw back, drive it out, hold, pull back.
				if t < 0.2:
					ext = -8.0 * t / 0.2
				elif t < 0.4:
					ext = lerpf(-8.0, 30.0, (t - 0.2) / 0.2)
				elif t < 0.7:
					ext = 30.0
				else:
					ext = lerpf(30.0, 0.0, (t - 0.7) / 0.3)
				wd = swing_dir
				if t >= 0.2:
					var fade := 1.0 - t
					var tip := hand + wd * (RADIUS + 38.0 + ext)
					for i in 3:
						var off := wd.orthogonal() * (i - 1) * 3.0
						o.draw_line(tip - wd * (50.0 + i * 10.0) + off, tip + off, Color(0.85, 0.9, 1.0, 0.45 * fade), 1.5)
			"smash":
				# Up and behind, over the head, then down hard in front.
				var ang: float
				if t < 0.5:
					var u := t / 0.5
					ang = lerpf(-2.7, 0.0, u * u)
				else:
					ang = 0.0
				wd = swing_dir.rotated(ang)
				ext = (-6.0 if t < 0.5 else 4.0)
				if t >= 0.5:
					var fade := 1.0 - (t - 0.5) / 0.5
					o.draw_arc(swing_dir * reach * 0.6, reach * (0.3 + 0.5 * (1.0 - fade)), 0.0, TAU, 24, Color(0.9, 0.85, 0.7, 0.5 * fade), 3.0)
				elif t > 0.3:
					_draw_trail(o, hand, a0 - 1.2, a0 + ang, reach * 0.4, reach * 0.85, 0.35)
			_:
				# Slash: wind back, sweep across, follow through. Alternate sides through the combo;
				# the sword's finisher is a full spin.
				var u: float = clampf((t - 0.12) / 0.55, 0.0, 1.0)
				u = 1.0 - (1.0 - u) * (1.0 - u)
				var start: float
				var end_: float
				if swing_spin:
					start = 0.6
					end_ = 0.6 - TAU
				else:
					var half := deg_to_rad(_swing_arc) * 0.5 + 0.3
					start = swing_side * half
					end_ = -swing_side * half
				var cur := lerpf(start, end_, u)
				wd = swing_dir.rotated(cur)
				var fade := 1.0 - maxf(t - 0.6, 0.0) / 0.4
				if u > 0.0:
					_draw_trail(o, hand, a0 + start, a0 + cur, reach * 0.4, reach, 0.6 * fade)
	if burn_time > 0.0:
		_draw_body_flames(o)
	if arrow_lit > 0.0 and Arsenal.uses_bolts(weapon):
		var tip := hand + aim * (RADIUS + 14.0)
		var fl := 1.0 + sin(Time.get_ticks_msec() * 0.03) * 0.25
		o.draw_circle(tip, 4.0 * fl, Color(1.0, 0.5, 0.15, 0.9))
		o.draw_circle(tip + Vector2(0, -1), 2.0 * fl, Color(1.0, 0.95, 0.6))
	if is_holding() or (swing_time > 0.0 and swing_kind in ["grab", "heave"]):
		pass   # Both hands are full: the weapon is slung.
	elif weapon == "crossbow":
		_draw_crossbow(o, hand, alpha)
	else:
		_draw_weapon(o, hand, wd, ext, alpha)

func _draw_body_flames(o: CanvasItem) -> void:
	var tt := Time.get_ticks_msec() * 0.001
	for k in 5:
		var x := -8.0 + k * 4.0
		var ph := tt * (10.0 + k) + k * 1.9
		var base := Vector2(x, -1.0 - absf(x) * 0.3)
		var h := 18.0 * (0.6 + 0.3 * sin(ph)) * (1.0 - absf(x) / 18.0)
		var tip := base + Vector2(sin(ph * 0.6) * 3.0, -h)
		o.draw_colored_polygon(PackedVector2Array([base + Vector2(-3.0, 0), tip, base + Vector2(3.0, 0)]), Color(1.0, 0.45, 0.1, 0.75))
		o.draw_colored_polygon(PackedVector2Array([base + Vector2(-1.5, 0), base.lerp(tip, 0.65), base + Vector2(1.5, 0)]), Color(1.0, 0.88, 0.4, 0.85))

func _draw_crossbow(o: CanvasItem, hand: Vector2, alpha: float) -> void:
	var base := hand + aim * 4.0
	var tip := hand + aim * (RADIUS + 10.0)
	var side := aim.orthogonal() * 7.0
	o.draw_line(base, tip, Color(0.55, 0.4, 0.25, alpha), 3.0)
	o.draw_line(tip - aim * 5.0 + side, tip - aim * 5.0 - side, Color(0.6, 0.5, 0.4, alpha), 2.0)
	if primary_cd > 0.0:
		o.draw_arc(Vector2.ZERO, RADIUS + 5.0, -PI * 0.5, -PI * 0.5 + TAU * primary_ready(), 24, Color(1, 1, 1, 0.5), 2.0)
	elif bolts > 0:
		o.draw_line(hand + aim * (RADIUS + 12.0), hand + aim * 160.0, Color(1.0, 0.9, 0.6, 0.12), 1.0)

const WOOD := Color(0.45, 0.32, 0.2)
const IRON := Color(0.5, 0.52, 0.58)
const STEEL := Color(0.82, 0.84, 0.9)

## The weapon in hand, pointing along `wd` (it moves with the swing), pushed out by `ext`.
func _draw_weapon(o: CanvasItem, hand: Vector2, wd: Vector2, ext: float, alpha: float) -> void:
	var side := wd.orthogonal()
	match weapon:
		"fists":
			# Two taped fists up in a guard; the lead one shoots out with a punch.
			# (The overlay is drawn unlit: muted tones, or they glow against the shaded body.)
			var skin := Color(0.5, 0.37, 0.29, alpha)
			var tape := Color(0.62, 0.58, 0.5, alpha)
			for k in [-1.0, 1.0]:
				var f: Vector2 = hand + wd * (RADIUS * 0.55 + (maxf(ext, 0.0) * 0.6 if k > 0.0 else 0.0)) + side * k * 4.0
				o.draw_circle(f, 2.6, skin)
				o.draw_arc(f, 2.6, 0.0, TAU, 10, tape, 1.0)
		"maul":
			o.draw_line(hand + wd * 2.0, hand + wd * (RADIUS + 12.0 + ext), Color(WOOD, alpha), 3.0)
			var head := hand + wd * (RADIUS + 12.0 + ext)
			o.draw_line(head - side * 6.0, head + side * 6.0, Color(IRON, alpha), 6.0)
		"pike":
			o.draw_line(hand + wd * (ext - 8.0), hand + wd * (RADIUS + 30.0 + ext), Color(WOOD, alpha), 2.0)
			o.draw_line(hand + wd * (RADIUS + 30.0 + ext), hand + wd * (RADIUS + 38.0 + ext), Color(STEEL, alpha), 3.0)
		"skillet":
			# A short handle and a round black pan; it rings gold for a moment when it lands.
			var pan := hand + wd * (RADIUS + 9.0)
			o.draw_line(hand + wd * 3.0, pan - wd * 5.0, Color(WOOD, alpha), 3.0)
			o.draw_circle(pan, 6.5, Color(0.16, 0.15, 0.15, alpha))
			o.draw_arc(pan, 6.5, 0.0, TAU, 14, Color(0.42, 0.4, 0.38, alpha), 1.5)
			if swing_time > 0.0 and swing_kind == "slash":
				o.draw_arc(pan, 9.0, 0.0, TAU, 14, Color(1.0, 0.9, 0.5, 0.6 * swing_time / swing_dur), 1.5)
		"flail":
			# The ball swings on its chain; during an attack it flies out to full reach.
			var reach: float = wstats().reach
			var out := 16.0
			if swing_time > 0.0 and swing_kind == "slash":
				out = 16.0 + maxf(ext, 0.0) / 30.0 * (reach - 16.0)
			else:
				wd = wd.rotated(sin(Time.get_ticks_msec() * 0.012) * 0.5)   # idle sway
			var handle := hand + wd * 8.0
			var ball := hand + wd * out + side * sin(out * 0.05) * 4.0
			o.draw_line(hand, handle, Color(WOOD, alpha), 3.0)
			var links := maxi(int(handle.distance_to(ball) / 6.0), 1)
			for i in links + 1:
				o.draw_circle(handle.lerp(ball, float(i) / links), 1.3, Color(0.6, 0.6, 0.62, alpha))
			o.draw_circle(ball, 5.0, Color(IRON, alpha))
			for k in 6:
				o.draw_circle(ball + Vector2.from_angle(k * TAU / 6.0) * 5.5, 1.3, Color(STEEL, alpha))
		"bow":
			# The limbs bend and the string comes back as you draw.
			var pull := draw_ratio()
			var grip := hand + aim * (RADIUS + 2.0)
			var bend := 4.0 + pull * 3.0
			var top := grip + aim.orthogonal() * 11.0 - aim * bend
			var bot := grip - aim.orthogonal() * 11.0 - aim * bend
			o.draw_polyline(PackedVector2Array([top, grip + aim.orthogonal() * 6.0, grip, grip - aim.orthogonal() * 6.0, bot]), Color(WOOD, alpha), 2.0)
			var nock := grip - aim * (2.0 + pull * 12.0)
			o.draw_line(top, nock, Color(0.9, 0.88, 0.8, 0.8 * alpha), 1.0)
			o.draw_line(nock, bot, Color(0.9, 0.88, 0.8, 0.8 * alpha), 1.0)
			if drawing and bolts > 0:
				o.draw_line(nock, grip + aim * 6.0, Color(0.85, 0.7, 0.45, alpha), 1.5)
				if pull >= 1.0:
					o.draw_arc(Vector2.ZERO, RADIUS + 6.0, 0.0, TAU, 24, Color(1.0, 0.9, 0.5, 0.7), 2.0)
				else:
					o.draw_arc(Vector2.ZERO, RADIUS + 6.0, -PI * 0.5, -PI * 0.5 + TAU * pull, 24, Color(1, 1, 1, 0.45), 2.0)
		"sling":
			var whirl := Time.get_ticks_msec() * 0.02 if swing_time <= 0.0 else 0.0
			var pouch := hand + Vector2.from_angle(whirl) * 7.0 + aim * 6.0
			o.draw_line(hand, pouch, Color(0.7, 0.6, 0.45, alpha), 1.0)
			o.draw_circle(pouch, 2.5, Color(0.62, 0.6, 0.56, alpha))
			_draw_target_ring(o)
		"wasps", "grease", "firepot", "riftshard", "frostglass":
			var at := hand + aim * (RADIUS + 3.0)
			if items.get(weapon, 0) > 0:
				if weapon == "frostglass":
					o.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(4, 0), at + Vector2(0, 6), at + Vector2(-4, 0)]), Color(0.75, 0.88, 1.0, alpha))
					o.draw_line(at + Vector2(0, -5), at + Vector2(0, 4), Color(1, 1, 1, alpha), 1.0)
				elif weapon == "firepot":
					o.draw_circle(at, 5.0, Color(0.55, 0.3, 0.18, alpha))
					o.draw_line(at + Vector2(0, -5), at + Vector2(1, -9), Color(0.85, 0.8, 0.7, alpha), 1.5)
					o.draw_circle(at + Vector2(1, -10), 1.8 + sin(Time.get_ticks_msec() * 0.03) * 0.5, Color(1.0, 0.6, 0.2, alpha))
				elif weapon == "riftshard":
					o.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(4, 0), at + Vector2(0, 6), at + Vector2(-4, 0)]), Color(0.25, 0.6, 0.53, alpha))
					o.draw_line(at + Vector2(0, -5), at + Vector2(0, 4), Color(0.56, 0.88, 0.78, alpha), 1.0)
				elif weapon == "wasps":
					o.draw_circle(at, 5.0, Color(0.75, 0.6, 0.3, 0.8 * alpha))
					o.draw_rect(Rect2(at + Vector2(-3, -7), Vector2(6, 2)), Color(0.5, 0.4, 0.3, alpha))
					for k in 3:
						o.draw_circle(at + Vector2.from_angle(Time.get_ticks_msec() * 0.01 + k * 2.1) * 2.5, 0.9, Color(0.1, 0.08, 0.02, alpha))
				else:
					o.draw_rect(Rect2(at - Vector2(5, 5), Vector2(10, 10)), Color(0.42, 0.34, 0.22, alpha))
					o.draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 3)), Color(0.7, 0.66, 0.4, alpha))
			_draw_target_ring(o)
		_:
			var blade := Color(0.6, 0.5, 0.4, alpha) if weapon == "rusty" else Color(0.8, 0.82, 0.86, alpha)
			o.draw_line(hand + wd * 6.0, hand + wd * (RADIUS + (10.0 if weapon == "rusty" else 13.0)), blade, 3.0)

## Where a thrown or slung thing will land.
func _draw_target_ring(o: CanvasItem) -> void:
	var target_local := _rock_target() - global_position
	o.draw_arc(target_local, 10.0, 0.0, TAU, 16, Color(0.9, 0.9, 0.85, 0.3 if primary_cd <= 0.0 else 0.1), 1.5)
	o.draw_dashed_line(aim * (RADIUS + 6.0), target_local, Color(1, 1, 1, 0.07), 1.0, 6.0)

## A fading crescent from angle a_from to a_to: the path a blade just cut.
func _draw_trail(o: CanvasItem, c0: Vector2, a_from: float, a_to: float, r_in: float, r_out: float, strength: float) -> void:
	var n := maxi(int(absf(a_to - a_from) / 0.08), 1)
	for i in n:
		var t0 := float(i) / n
		var t1 := float(i + 1) / n
		var b0 := lerpf(a_from, a_to, t0)
		var b1 := lerpf(a_from, a_to, t1)
		# Brightest at the leading edge, thinner and fainter at the tail.
		var inner := lerpf(r_out - 4.0, r_in, t1)
		# The outer (blade tip) edge is bright, the inner edge fades out.
		var tip0 := Color(1.0, 0.97, 0.9, strength * t0 * t0)
		var tip1 := Color(1.0, 0.97, 0.9, strength * t1 * t1)
		var pts := PackedVector2Array([c0 + Vector2.from_angle(b0) * r_out, c0 + Vector2.from_angle(b1) * r_out,
				c0 + Vector2.from_angle(b1) * inner, c0 + Vector2.from_angle(b0) * lerpf(r_out - 4.0, r_in, t0)])
		o.draw_primitive(pts, PackedColorArray([tip0, tip1, Color(tip1, tip1.a * 0.15), Color(tip0, tip0.a * 0.15)]), PackedVector2Array())

# --- Upgrades with new abilities ------------------------------------------------------

## How many of each throwable you can carry (Bandolier adds to it).
func max_items() -> int:
	return Arsenal.MAX_ITEMS + upgrades.get("bandolier", 0)

## Last stand: on your last point of health.
func last_stand() -> bool:
	return upgrades.has("laststand") and health == 1 and not is_dead

## Crowd favourite: once a floor, a blow that would kill you leaves you on 2.
func _crowd_saves(amount: int) -> int:
	if amount >= health and favourite_ready and upgrades.has("favourite"):
		favourite_ready = false
		Fx.popup(self, global_position + Vector2(0, -60), "THE CROWD WON'T LET YOU DIE", Color(1.0, 0.85, 0.4))
		Sfx.ui(self, "crowd_roar", -2.0)
		Fx.hitstop(self, 0.5, 0.3)
		return health - 2   # Negative when you're on 1: you're lifted to 2.
	return amount

## Earthshaker: a kick that meets nothing stamps the ground and knocks everyone close down.
func _stamp() -> void:
	Fx.popup(self, global_position + Vector2(0, -40), "STAMP!", Color(0.9, 0.8, 0.6))
	Fx.ring(self, global_position, 110.0, Color(0.8, 0.7, 0.55, 0.9))
	Sfx.play(self, "slam")
	add_shake(7.0)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying():
			continue
		var d: Vector2 = e.global_position - global_position
		if d.length() <= 110.0:
			e.apply_knockback(d.normalized() * 260.0, 1.2)

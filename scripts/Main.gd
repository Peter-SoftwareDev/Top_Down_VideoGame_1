extends Node2D
## Pit Fights: waves of hunters on four floors, a boss at the bottom of each (the wave game).

const Fx = preload("res://scripts/Fx.gd")
const Lightning = preload("res://scripts/Lightning.gd")
const Arsenal = preload("res://scripts/Arsenal.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const DebugPanel = preload("res://scripts/DebugPanel.gd")

## Your best score ever (kept on disk, see SaveData.gd).
var best_score := 0
## Show the first three waves' tips: until you've once reached wave 4.
var tips := true
var debug_panel: Node

const GUARD_SCENE = preload("res://scenes/Enemy.tscn")
const HOUND_SCENE = preload("res://scenes/Hound.tscn")
const GAOLER_SCENE = preload("res://scenes/Gaoler.tscn")
const XBOW_SCENE = preload("res://scenes/Crossbowman.tscn")
const SHIELD_SCENE = preload("res://scenes/Shieldbearer.tscn")
const FURNACE_SCENE = preload("res://scenes/FurnaceHand.tscn")
const TOUCHED_SCENE = preload("res://scenes/RiftTouched.tscn")
## The late fighters (wave 16 on, and the fights after the victory): a reward for getting so far.
const CHAMPION_SCENE = preload("res://scenes/Champion.tscn")
const HUNTER_SCENE = preload("res://scenes/PaleHunter.tscn")
const HOLLOWED_SCENE = preload("res://scenes/Hollowed.tscn")
## The bosses, at waves 5, 10, 15 and 20. The Pit Master is the last fight of the run.
const GAOLWARDEN = preload("res://scripts/Gaolwarden.gd")
const SLUICE_MOTHER = preload("res://scripts/SluiceMother.gd")
const FORGEMASTER = preload("res://scripts/Forgemaster.gd")
const PIT_MASTER = preload("res://scripts/PitMaster.gd")
## Fifteen rounds into the fights after the victory, the man behind it all comes for you.
const OSWIN = preload("res://scripts/Oswin.gd")
const OSWIN_WAVE := 35
const BOSS_WAVES := {5: GAOLWARDEN, 10: SLUICE_MOTHER, 15: FORGEMASTER, 20: PIT_MASTER, OSWIN_WAVE: OSWIN}
const LAST_WAVE := 20
## The Pit Master has fallen: the run is won (true during the victory moment).
var won := false
## After the victory: every floor is joined up and the fights go on for as long as you last.
var free_play := false

# --- Floors --------------------------------------------------------------------------------
## The run's four floors, five waves each, a boss at the end of each (see tools/levels/floors.py).
const FLOOR_SCENES := ["res://scenes/floors/prison.tscn", "res://scenes/floors/cistern.tscn",
	"res://scenes/floors/foundry.tscn", "res://scenes/floors/arena.tscn"]
const WAVES_PER_FLOOR := 5
## Where each floor sits once they're all joined up: one floor's size plus the wall between.
const FLOOR_PITCH := Vector2(2240, 2040)
## Tests use the old single test room (the map in Main.tscn) instead of the floors.
static var use_test_room := false
## Set by the main menu's Tutorial button: a guided practice instead of a run (Tutorial.gd).
static var tutorial := false
## Every run its own (RunDraw.gd, Relics.gd): scarce racks, a warband on each floor, and a relic
## to choose after each boss. The tests turn it off, except for the ones about it.
static var varied_runs := true
const RunDraw = preload("res://scripts/RunDraw.gd")
const Relics = preload("res://scripts/Relics.gd")
const RelicChoice = preload("res://scripts/RelicChoice.gd")
var run_draw := RunDraw.new()
## Relics you've earned and not chosen yet, and the moment's wait before the choice comes up.
var relics_due := 0
var _relic_wait := 0.0
const RELIC_WAIT := 1.2
const RELIC_EVERY := 5   # Free play: one every fifth wave.
## The floor you're on (the one you arrived on, once they're joined up).
var level: Node2D = null
var floor_index := -1
## The world's ambient tint (see _ready). The main menu uses the same.
const GLOOM := Color(0.70, 0.68, 0.76)
## A floor's boss is down: the cage has come for you. The next wave waits until you ride it.
var cage_due := false
var descending := false
var nav: Node
const Descent = preload("res://scripts/Descent.gd")
const SteamValve = preload("res://scripts/SteamValve.gd")
## Steam valves on the Foundry's pipes: [position, which way the jet blows].
const VALVES := [
	[Vector2(160, 1448), Vector2.DOWN],     # under the west divider
	[Vector2(2050, 1448), Vector2.DOWN],    # under the east divider
	[Vector2(1100, 1792), Vector2.DOWN],    # the furnace stack's south face
	[Vector2(16, 1700), Vector2.RIGHT],     # the Foundry's west wall
]
## The crowd's demand each wave (from wave 2): meet it for a purse of bonus points.
## "causes": kills that count. "kind": untouched (take no hit) or chain (a chain this long).
const CHALLENGES := [
	{"id": "fire", "text": "Burn %d of them", "need": 2, "causes": ["fire"]},
	{"id": "shock", "text": "Fry %d with lightning", "need": 2, "causes": ["shock"]},
	{"id": "drop", "text": "Send %d into the Drop", "need": 2, "causes": ["pit"]},
	{"id": "drown", "text": "Drown %d", "need": 1, "causes": ["water"]},
	{"id": "crush", "text": "Crush %d", "need": 1, "causes": ["crush"]},
	{"id": "friendly", "text": "Make them kill %d of their own", "need": 1, "causes": ["friendly"]},
	{"id": "steam", "text": "Scald %d with steam", "need": 1, "causes": ["steam"]},
	{"id": "untouched", "text": "Clear the wave without a scratch", "need": 1, "kind": "untouched"},
	{"id": "chain", "text": "Chain %d kills", "need": 3, "kind": "chain"},
]
var challenge := {}
const UpgradeTree = preload("res://scripts/UpgradeTree.gd")
const Controls = preload("res://scripts/Controls.gd")
const Rack = preload("res://scripts/Rack.gd")
## The Pit Master's racks: [kind, item/slot, tier, position]. The good stuff is in risky spots.
const RACKS := [
	["weapon", "skillet", 0, Vector2(230, 170)],     # near the start: cheap and cheerful
	["weapon", "sling", 0, Vector2(60, 300)],
	["weapon", "sword", 0, Vector2(60, 560)],
	["weapon", "flail", 0, Vector2(330, 600)],       # on the cell pit's lip
	["weapon", "pike", 0, Vector2(700, 215)],        # on the chasm's north rim
	["weapon", "crossbow", 0, Vector2(1360, 120)],
	["weapon", "maul", 0, Vector2(1100, 845)],       # squeezed between the cistern and the wall
	["weapon", "bow", 0, Vector2(1820, 315)],        # out on the bridge
	["item", "wasps", 0, Vector2(470, 860)],
	["item", "grease", 0, Vector2(1300, 450)],
	["ammo", "", 0, Vector2(1360, 230)],
	["heal", "", 0, Vector2(60, 860)],
	["armour", "head", 2, Vector2(880, 110)],
	["armour", "torso", 2, Vector2(960, 110)],
	["armour", "feet", 3, Vector2(840, 845)],
	["armour", "torso", 3, Vector2(2100, 320)],     # the far end of the bridge
	["armour", "hands", 3, Vector2(1100, 1820)],    # in the furnace's heat
	["item", "grease", 0, Vector2(380, 1600)],
	["heal", "", 0, Vector2(2100, 1900)],
	["item", "firepot", 0, Vector2(1560, 1300)],    # the straw-strewn Dark Hall
	["item", "riftshard", 0, Vector2(1750, 1500)],  # the Foundry doorway
	["item", "riftshard", 0, Vector2(1340, 840)],   # the cistern's east walk
]
## Rift coils bolted to iron: kick one to charge the plating it stands on.
const COILS := [
	Vector2(520, 1650),    # the casting pits' plating (runs right along the slag channel)
	Vector2(1100, 1590),   # in front of the furnace
	Vector2(1570, 304),    # the foot of the bridge's iron catwalk
]
const FireField = preload("res://scripts/FireField.gd")
const IceField = preload("res://scripts/IceField.gd")
const FloorEvents = preload("res://scripts/FloorEvents.gd")
const Temperament = preload("res://scripts/Temperament.gd")
const SquadScript = preload("res://scripts/Squad.gd")
## The hunters' squad brain (the wave game): who attacks, flanks and cuts you off.
var squad: Node
var temper_rng := RandomNumberGenerator.new()
## Wave modifiers (WaveMods.gd): offered for the next wave, chosen ones, and the wave's own.
const WaveMods = preload("res://scripts/WaveMods.gd")
var mod_rng := RandomNumberGenerator.new()
const GuardArms = preload("res://scripts/GuardArms.gd")
var arms_rng := RandomNumberGenerator.new()
var mods_offered: Array = []
var mods_next: Array = []
var mods_active: Array = []
const AmbienceScript = preload("res://scripts/Ambience.gd")
const MusicScript = preload("res://scripts/Music.gd")
const Pad = preload("res://scripts/Pad.gd")
const FloorBuilder = preload("res://scripts/FloorBuilder.gd")
## Which of the generated maps this run gets (a new map every run, when that's on).
var map_seed := randi()
## The layered fight music (the wave game only; the stealth room keeps its silence).
var music: Node
## Now and then a wave comes with something happening on the floor (see FloorEvents.gd).
var events: Node
const RiftCoil = preload("res://scripts/RiftCoil.gd")
## Combat: how many hunters may attack at once (the rest circle). Grows with the waves.
const BASE_ATTACK_SLOTS := 2
var drafting := false
var gear_dropped_this_wave := false
const GearPickup = preload("res://scripts/GearPickup.gd")
## Where waves come in: doorways and corners of the main hall.
const SPAWNS := [Vector2(80, 80), Vector2(1320, 80), Vector2(80, 470), Vector2(1330, 330), Vector2(300, 860), Vector2(1000, 860), Vector2(1380, 360), Vector2(360, 960),
	Vector2(150, 1950), Vector2(2050, 1950), Vector2(1100, 1950), Vector2(1600, 1500), Vector2(1800, 1000)]
## Waves come in from doorways about this far from you: out of sight, but not a long walk.
const SPAWN_DIST := 650.0
## How many hunters are on the floor at once. A big wave doesn't all pour in together: the rest
## wait as RESERVES and come in from a doorway, one for each that falls, so late waves stay long
## and hard without burying you under a crowd with no way out.
const FLOOR_CAP_BASE := 8
const FLOOR_CAP_MAX := 12
## Pay weights of the reserves (the same as each type's pay_weight), so the wave's purse is
## split fairly before they've arrived.
const RESERVE_WEIGHT := {"Enemy": 1.0, "Hound": 0.7, "Shieldbearer": 1.5, "Crossbowman": 1.2, "Gaoler": 2.5, "FurnaceHand": 1.6, "RiftTouched": 1.6, "Champion": 2.4, "PaleHunter": 1.6, "Hollowed": 3.0}
var reserve: Array = []
const CHAIN_TIME := 3.0          # Kill again within this to keep the chain going.
## The break between waves: time to buy at the racks, spend in the upgrade trees and learn the
## floor. Press Ready (R / Y) to start the next wave early.
const WAVE_BREAK := 25.0
const FIRST_BREAK := 15.0   # Before the first wave of a floor.
## The economy. Each wave has a prize pool, split between its fighters by how much trouble each
## is (Enemy.pay_weight): a bigger wave is a harder fight, not a richer one. Style multiplies
## a kill's share: the way he died, and keeping a chain going. Bosses pay a flat purse.
## Over a run, a fair player earns about 60% of everything on the racks and in the trees, and a
## stylish one about 90%: you can't have it all, so choose.
const POOL_BASE := 90
const POOL_PER_WAVE := 18
const MIN_PAY := 10
const CAUSE_MULT := {"pit": 2.5, "water": 2.5, "crush": 1.75, "friendly": 1.75, "fire": 1.75, "shock": 1.75, "steam": 1.75}
const CHAIN_STEP := 0.25   # Each kill in a chain after the first adds 25%...
const CHAIN_MAX := 2.0     # ...up to double.
const MULT_MAX := 4.0      # Everything stacked together never pays more than 4x.
const INTEREST_CAP := 50
const VICTORY_BONUS := 1500   # Score only: the run is over.
## Pay per unit of pool weight this wave (minions a boss calls in are paid at this rate).
var pay_rate := 30.0

var wave := 0
var score := 0
## Points you can spend in the shop between waves. Score is everything you ever earned.
var purse := 0
## Crowd tree: chains last longer (Showman); environment kills pay more (Bloodsport).
var chain_bonus := 0.0
var chain := 0
var _ooh_at := 0   # The crowd's "oooh" waits a moment between falls.
var chain_timer := 0.0
var wave_alive := 0
var wave_break := 0.0

@onready var player = $Player
@onready var hud = $HUD

## Kills this run by cause ("blade", "pit", "water", "fire"...): for the end-of-run tally.
var kills := {}
## The rest of the end-of-run tally (RunSummary.gd).
var run_time := 0.0
var best_chain := 0
var bosses_down := 0
var _slow_until_ms := 0
var _slow_scale := 1.0

## Leaving (a new scene, or quitting): let any sprite builds still running finish first.
func _exit_tree() -> void:
	preload("res://scripts/CharacterSprite.gd").wait_all()

## The scene's old test room comes with guards of its own: take them out before they're built
## (each one's look costs time). Waves bring their own.
func _enter_tree() -> void:
	var enemies := get_node_or_null("Enemies")
	if enemies == null:
		return
	for e in enemies.get_children():
		enemies.remove_child(e)
		e.queue_free()

func _ready() -> void:
	temper_rng.randomize()
	add_to_group("game")
	Engine.time_scale = 1.0
	# Gloom: darken everything a little (cool in the shadows), then light the player and the
	# torches. Lifted from a near-black (0.36, 0.36, 0.46) so a long fight is easy on the eyes;
	# torch pools still stand out.
	var dark := CanvasModulate.new()
	dark.color = GLOOM
	add_child(dark)
	var lamp := PointLight2D.new()
	lamp.texture = Fx.radial_texture()
	# A glow round you so you can see where you're going.
	lamp.texture_scale = 3.0
	lamp.energy = 0.75
	lamp.color = Color(1.0, 0.93, 0.82)
	lamp.height = 20.0
	player.add_child(lamp)

	# Popups and rings go on their own layer so the darkness doesn't hide them.
	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 1
	fx_layer.follow_viewport_enabled = true
	fx_layer.add_to_group("fx_layer")
	add_child(fx_layer)

	Controls.apply_saved()
	preload("res://scripts/Display.gd").apply_saved()
	Pad.ensure(get_tree())
	# Esc pauses; R restarts the room any time (the pause menu handles both).
	var pause_menu := preload("res://scripts/PauseMenu.gd").new()
	pause_menu.main = self
	add_child(pause_menu)
	best_score = SaveData.best_score()
	tips = not SaveData.value("tips_done", false)
	nav = preload("res://scripts/NavGrid.gd").new()
	add_child(nav)
	# Fire draws just above the floor, under everyone standing in it.
	var fire := FireField.new()
	add_child(fire)
	move_child(fire, get_node("Floor").get_index() + 1)
	# Frostglass ice: on the floor and the water, under everyone (IceField.gd).
	var ice := IceField.new()
	add_child(ice)
	move_child(ice, fire.get_index() + 1)
	for pos in COILS:
		var coil := RiftCoil.new()
		coil.position = pos
		get_node("Props").add_child(coil)
	for v in VALVES:
		var valve := SteamValve.new()
		valve.position = v[0]
		valve.vent = v[1]
		get_node("Props").add_child(valve)
	events = FloorEvents.new()
	events.main = self
	add_child(events)
	debug_panel = DebugPanel.new()
	debug_panel.main = self
	add_child(debug_panel)
	if use_test_room:
		_clear_map_for_waves()
		_place_racks()
	else:
		_load_floor(0)
	get_tree().call_group("kickable", "rearm")   # Every brazier lit, every coil charged.
	player.bolts = 0   # No bow or crossbow yet.
	player.died.connect(_on_player_died)
	player.health_changed.connect(_on_player_health)
	var crowd := Sfx.ambience(self, "crowd", -12.0)   # The stands murmur through the whole fight.
	if crowd != null:
		crowd.bus = AmbienceScript.ensure_bus()   # The pause menu's Ambience volume covers it.
	music = MusicScript.new()
	music.main = self
	add_child(music)
	squad = SquadScript.new()
	squad.main = self
	add_child(squad)
	hud.setup(self, player)
	# A weak start: everything else is earned between waves.
	player.weapon = "rusty"
	player.max_health = 4
	player.health = 4
	player.secondary_max_charges = 1
	player.charges = 1
	player.apply_origin("fighter" if tutorial else String(load("res://scripts/Player.gd").chosen_origin))
	wave_break = 2.0
	if tutorial:
		# The guided practice: no waves, nothing can hurt you (Tutorial.gd).
		var tut := preload("res://scripts/Tutorial.gd").new()
		tut.main = self
		tut.player = player
		add_child(tut)
		return
	if level != null:
		wave_break = FIRST_BREAK
		_announce_floor()
		if player.is_brawler():
			hud.show_message("THE BRAWLER\nNo weapons: punch them off their feet, grab and throw.\nKick while holding a man: SUPLEX. He shields you from the front.", true)
		else:
			hud.show_message("PIT FIGHTS\nFour floors, five waves each, a boss at the bottom of each.\nEnvironment kills and chains score more.", true)
	else:
		hud.show_message("PIT FIGHTS\nSurvive the waves. Environment kills and chains score more.")

## The wave game doesn't use the stealth room's loot: scattered gear, ammo and crate
## contents go. Crates stay as things to kick guards into.
func _clear_map_for_waves() -> void:
	for n in get_tree().get_nodes_in_group("pickup"):
		n.remove_from_group("pickup")
		n.remove_from_group("gear_pickup")
		n.queue_free()
	for c in get_node("Props").get_children():
		if "contents" in c:
			c.contents = "nothing"

func _place_racks() -> void:
	for r in RACKS:
		var rack := Rack.new()
		rack.kind = r[0]
		if r[0] == "armour":
			rack.slot = r[1]
			rack.tier = r[2]
		else:
			rack.item = r[1]
		rack.position = r[3]
		get_node("Props").add_child(rack)

## One hunter per wave carries a piece of gear; better gear later on.
func _maybe_drop_gear(enemy: Node) -> void:
	if gear_dropped_this_wave or enemy.scene_file_path.contains("Hound"):
		return
	# Exactly one drop per wave, from a random kill: 1 in (hunters still standing).
	if randf() >= 1.0 / maxf(wave_alive, 1.0):
		return
	gear_dropped_this_wave = true
	var slots := ["torso", "torso", "head", "head", "feet", "hands", "back"]
	var slot: String = slots.pick_random()
	var tier := 1
	if wave >= 6:
		tier = randi_range(2, 3)
	elif wave >= 3:
		tier = randi_range(1, 2)
	var g := GearPickup.new()
	g.slot = slot
	g.tier = tier
	g.position = enemy.global_position
	get_node("Props").add_child.call_deferred(g)

func _physics_process(delta: float) -> void:
	# Between waves you get about faster (to the racks and back before the countdown ends).
	player.between_waves = wave_alive <= 0 and not player.is_dead and not descending
	if not player.is_dead and not tutorial:
		run_time += delta
	if player.is_dead or won or descending:
		return
	chain_timer = maxf(chain_timer - delta, 0.0)
	if chain_timer <= 0.0:
		chain = 0
	if squad == null:
		_update_attack_slots()   # (The squad brain plans the attacks when there is one.)
	if Input.is_action_just_pressed("trees") and Engine.get_physics_frames() - _trees_key_frame > 2:
		_trees_key()   # (A press with no key event behind it; the key itself is caught in _input.)
	_offer_relic(delta)
	if cage_due:
		var cage: Node = level.cage() if level != null else null
		if cage != null and cage.waiting() and cage.has_player(player) and Input.is_action_just_pressed("interact"):
			_descend()
		return
	if wave_alive <= 0:
		# The break waits while the upgrade trees are open (time to choose); Ready skips the rest.
		if Input.is_action_just_pressed("ready"):
			ready_up()
		if not drafting or wave_break <= 0.0:
			wave_break -= delta
		if wave_break <= 0.0:
			_spawn_wave()

## Between waves: start the next wave now.
func ready_up() -> void:
	if wave_alive > 0 or cage_due or descending:
		return
	wave_break = 0.0

## Tab: caught before anything else sees it (a focused button would take it to move focus),
## so it always works. Open, it closes the trees, whatever brought them up and whenever.
var _trees_key_frame := -100
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("trees") and not event.is_echo():
		_trees_key_frame = Engine.get_physics_frames()
		get_viewport().set_input_as_handled()
		_trees_key()

func _trees_key() -> void:
	if drafting:
		toggle_trees()
	elif wave_alive <= 0 and not player.is_dead and not won and not descending:
		toggle_trees()

## Between waves: open or close the upgrade trees.
func toggle_trees() -> void:
	if drafting:
		for c in get_children():
			if c.get_script() == UpgradeTree:
				c.finish()
	elif wave_alive <= 0 and not player.is_dead:
		_open_draft()

## The closest melee hunters get to attack; everyone else circles and waits their turn.
func _update_attack_slots() -> void:
	var melee := []
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.hunting and not e.ranged and not e.is_dying() and not e.is_in_group("boss"):
			if e.wants_token():
				melee.append(e)
			else:
				e.has_token = false   # A coward without help, a sly man waiting his chance.
	melee.sort_custom(func(a, b):
		var a_busy: bool = a.state == a.State.WINDUP or a.state == a.State.LUNGE or a.state == a.State.CHARGE
		var b_busy: bool = b.state == b.State.WINDUP or b.state == b.State.LUNGE or b.state == b.State.CHARGE
		if a_busy != b_busy:
			return a_busy
		if a.token_priority() != b.token_priority():
			return a.token_priority() > b.token_priority()
		return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	var slots := BASE_ATTACK_SLOTS + wave / 3
	for i in melee.size():
		melee[i].has_token = i < slots

## Each wave brings something new, then mixes everything. Every fifth wave is a boss with
## a small escort (the boss scripts are built with .new(); everything else is a scene).
func _wave_roster(n: int) -> Array:
	match n:
		1: return [GUARD_SCENE, GUARD_SCENE, GUARD_SCENE]
		2: return [GUARD_SCENE, GUARD_SCENE, GUARD_SCENE, XBOW_SCENE]
		3: return [GUARD_SCENE, GUARD_SCENE, SHIELD_SCENE, XBOW_SCENE, HOUND_SCENE]
		4: return [GUARD_SCENE, GUARD_SCENE, FURNACE_SCENE, HOUND_SCENE, HOUND_SCENE, GAOLER_SCENE]
		5: return [GAOLWARDEN, GUARD_SCENE, GUARD_SCENE]
		10: return [SLUICE_MOTHER, XBOW_SCENE, XBOW_SCENE, SHIELD_SCENE]
		15: return [FORGEMASTER, FURNACE_SCENE, FURNACE_SCENE, SHIELD_SCENE]
		20: return [PIT_MASTER]
		OSWIN_WAVE:   # He comes with his court.
			return [OSWIN, preload("res://scenes/Oathbound.tscn"), preload("res://scenes/Oathbound.tscn"),
				preload("res://scenes/RiftBeast.tscn"), preload("res://scenes/RiftBeast.tscn"), HOLLOWED_SCENE]
	# Thinner than it was on the later floors (playtest: too easy to get trapped): about a fifth
	# fewer guards, hounds and Rift-touched by waves 12-19, and a floor cap on top (floor_cap).
	var r := []
	for i in 2 + n / 3: r.append(GUARD_SCENE)
	for i in n / 3: r.append(SHIELD_SCENE)
	for i in n / 3: r.append(XBOW_SCENE)
	for i in n / 3: r.append(HOUND_SCENE)
	if n % 3 == 1: r.append(GAOLER_SCENE)
	for i in n / 4: r.append(FURNACE_SCENE)
	for i in (n - 3) / 4: r.append(TOUCHED_SCENE)
	# The last floor and beyond: champions, Pale Hunters and the Hollowed, more as it goes on.
	if n >= 16:
		for i in 1 + (n - 16) / 3: r.append(CHAMPION_SCENE)
		for i in 1 + (n - 16) / 2: r.append(HUNTER_SCENE)
	if n >= 17:
		for i in 1 + (n - 17) / 4: r.append(HOLLOWED_SCENE)
	return r

## Between waves: the upgrade trees. They don't stop the game: walk about and buy at the racks.
## The break waits while they're open; attacks wait until they're closed.
func _open_draft() -> void:
	if drafting or get_tree().get_first_node_in_group("relic_choice") != null:
		return   # (A relic to choose first: the trees open after it.)
	drafting = true
	player.menu_open = true
	var tree := UpgradeTree.new()
	tree.main = self
	tree.player = player
	tree.bought.connect(_on_upgrade_bought)
	tree.closed.connect(_on_shop_closed)
	add_child(tree)

func _on_upgrade_bought(id: String) -> void:
	player.apply_upgrade(id)
	match id:
		"showman":
			chain_bonus += 1.0

func _on_shop_closed() -> void:
	drafting = false
	player.menu_open = false

func _spawn_wave() -> void:
	if drafting:
		toggle_trees()   # The wave's here: put the trees away.
	wave += 1
	gear_dropped_this_wave = false
	# Last round's frostglass ice cracks and goes: mind where you're standing.
	var ice := get_tree().get_first_node_in_group("ice_field")
	if ice != null:
		ice.thaw()
	player.second_wind_ready = true
	if player.upgrades.has("interest") and purse > 0:
		var gain := mini(int(purse * 0.1), INTEREST_CAP)
		purse += gain
		Fx.popup(player, player.global_position + Vector2(0, -80), "+%d interest" % gain, Color(1.0, 0.85, 0.4))
		Sfx.ui(self, "coins", -4.0)
	hud.show_message("")
	Fx.popup(player, player.global_position + Vector2(0, -60), "WAVE %d" % wave, Color(1.0, 0.5, 0.4))
	Sfx.ui(self, "gong", -2.0)
	# Between waves the Pit Master's staff right the braziers and recharge the coils.
	if wave > 1:
		get_tree().call_group("kickable", "rearm")
		get_tree().call_group("repairable", "rearm")   # New boards on the catwalks.
	_new_challenge()
	_tutorial()
	mods_active = mods_next.duplicate()
	mods_next.clear()
	mods_offered.clear()
	player.extra_hurt = 1 if mods_active.has("glass") else 0
	player.falls_kill = mods_active.has("sheer")
	var roster := _wave_roster(wave)
	if band() != "":
		roster = RunDraw.shape(roster, band(), wave, RESERVE_WEIGHT)
	if mods_active.has("crowd"):
		for k in 4: roster.append(GUARD_SCENE)
	if mods_active.has("bolts"):
		for k in 2: roster.append(XBOW_SCENE)
	# Come in from doorways a fair way off (not on top of you, not across the whole map).
	var spots := _spawn_points()
	spots.sort_custom(func(a, b): return absf(a.distance_to(player.global_position) - SPAWN_DIST) < absf(b.distance_to(player.global_position) - SPAWN_DIST))
	var parent := get_node("Enemies")
	reserve.clear()
	var cap := floor_cap()
	if roster.size() > cap:
		roster.shuffle()   # A mix on the floor and a mix in reserve (big waves have no boss).
		# The late fighters are the wave's reward for getting this far: on the floor from the start.
		var late := roster.filter(func(x): return x == CHAMPION_SCENE or x == HUNTER_SCENE or x == HOLLOWED_SCENE)
		var rest := roster.filter(func(x): return not (x == CHAMPION_SCENE or x == HUNTER_SCENE or x == HOLLOWED_SCENE))
		roster = late + rest
	for i in roster.size():
		if i >= cap and roster[i] is PackedScene:
			reserve.append(roster[i])   # They'll come in as the others fall.
			continue
		var e: Node2D = roster[i].instantiate() if roster[i] is PackedScene else roster[i].new()
		e.position = spots[i % 4] + Vector2(randf_range(-30, 30), randf_range(-30, 30))
		_dress_for_wave(e, roster[i])
		var boss := "boss_name" in e
		parent.add_child(e)
		if not boss:
			e.make_veteran(veteran_rank())
		if boss and level != null and level.boss_spot != Vector2.INF:
			e.arena_spot = level.world(level.boss_spot)   # This floor's ground for its boss.
		if boss and e.arena_spot != Vector2.INF and e.arena_spot.distance_to(player.global_position) > 260.0:
			e.global_position = e.arena_spot   # Bosses walk in on their home ground.
			e.last_safe = e.arena_spot
			e.home = e.arena_spot
		e.died.connect(_on_enemy_died)
		e.start_hunting()
		_harden(e)
		_apply_mods(e)
		if boss:
			_announce_boss(e)
	wave_alive = roster.size()
	_make_elites(parent)
	_introduce_late_fighters(roster)
	_share_pool()
	# Some of them have a character of their own (none on wave 1; more as the waves go on).
	var fighters := []
	for e in parent.get_children():
		if e.is_in_group("enemy") and not e.is_in_group("boss") and not e.is_dying() and e.temperament == "":
			fighters.append(e)
	Temperament.assign(fighters, wave, temper_rng)
	if squad != null:
		squad.wave_started(fighters.size() + reserve.size())
	if level != null and events != null:
		events.wave_started(wave, BOSS_WAVES.has(wave))
	if wave > 20 and (wave - 21) % 10 == 5:
		hud.show_hint("The heat rises: their blows land harder.", "", 6.0)

## --- Veterans and heat --------------------------------------------------------------------
## Veteran rank: each floor's men are better than the last's (0-3), and after the victory the
## heat adds to it (Enemy.make_veteran).
func veteran_rank() -> int:
	return clampi((wave - 1) / WAVES_PER_FLOOR, 0, 3) + heat()

## The heat, after the victory: 1 from wave 21, one more every 5 waves. Each step lets in
## another elite trait, makes more of them elites, and the crowd pays more.
const HEAT_PAY := 0.15
const ELITE_ORDER := ["swift", "ironshod", "burning", "vengeful", "brute"]
const ELITE_ICON := {"swift": ["wing", Color(0.55, 0.9, 1.0)], "ironshod": ["boot", Color(0.7, 0.72, 0.78)],
	"burning": ["flame", Color(1.0, 0.5, 0.2)], "vengeful": ["skull", Color(0.95, 0.3, 0.3)], "brute": ["heart", Color(0.8, 0.45, 0.9)]}
func heat() -> int:
	return 0 if wave <= 20 else 1 + (wave - 21) / 5

## Blows land harder as the heat rises, so the health you keep buying stays worth having:
## +1 from wave 26, +2 from wave 36, and so on.
func heat_damage() -> int:
	return heat() / 2

## How hard this wave's men hit: 2 at least from wave 6 (those who hit harder still do), and
## more with the heat.
func _harden(e: Node) -> void:
	if wave >= 6:
		e.lunge_damage = maxi(e.lunge_damage, 2)
	e.lunge_damage += heat_damage()

## The warband holding this floor (or this step of the heat), "" if none.
func band() -> String:
	if not varied_runs or tutorial or level == null:
		return ""
	return run_draw.band(floor_index if heat() == 0 else FLOOR_SCENES.size() - 1 + heat())

## A floor's title card: what it's called, and who holds it this time.
func _announce_floor() -> void:
	var b := band()
	hud.announce_boss(level.title, level.subtitle if b == "" else "%s.  %s." % [String(level.subtitle).trim_suffix("."), RunDraw.BANDS[b].say])

## Only some of a floor's racks are stocked, a different few each run.
func _stock_racks(l: Node) -> void:
	if varied_runs and not tutorial:
		run_draw.stock(get_tree().get_nodes_in_group("rack").filter(func(r: Node) -> bool: return l.is_ancestor_of(r)), player)

## A relic's owed, the wave's done and nothing else is up: choose one. Then the trees open.
func _offer_relic(delta: float) -> void:
	if relics_due <= 0 or wave_alive > 0 or get_tree().get_first_node_in_group("run_summary") != null:
		return
	_relic_wait -= delta
	if _relic_wait > 0.0:
		return
	relics_due -= 1
	var offered := Relics.offer(run_draw.rng, player.relics)
	if offered.is_empty():
		purse += Relics.COIN   # You have them all.
		return
	if drafting:
		toggle_trees()
	var c := RelicChoice.new()
	c.offered = offered
	c.chosen.connect(_on_relic_chosen)
	add_child(c)

func _on_relic_chosen(id: String) -> void:
	if id == "":
		purse += Relics.COIN
	else:
		player.take_relic(id)
	if relics_due <= 0:
		_open_draft.call_deferred()

## The elite traits the heat has let in so far.
func elite_traits() -> Array:
	return ELITE_ORDER.slice(0, mini(heat(), ELITE_ORDER.size()))

var elite_rng := RandomNumberGenerator.new()
func _make_elites(parent: Node) -> void:
	var traits := elite_traits()
	if traits.is_empty():
		return
	var fighters := []
	for e in parent.get_children():
		if e.is_in_group("enemy") and not e.is_in_group("boss") and not e.is_dying() and e.elite == "":
			fighters.append(e)
	var n := mini(heat() + 1, 7)
	for i in mini(n, fighters.size()):
		var k := elite_rng.randi() % fighters.size()
		var e: Node = fighters[k]
		fighters.remove_at(k)
		e.make_elite(traits[elite_rng.randi() % traits.size()])

## The racks: throwables are better further down (Arsenal.item_stats), and everything costs a
## little more each floor, and more again with the heat.
func item_quality() -> int:
	if free_play:
		return 2
	return clampi(floor_index - 1, 0, 2)

func price_scale() -> float:
	return 1.0 + 0.12 * maxi(floor_index, 0) + 0.1 * heat()

## The first time each late fighter turns up in a run, a tip on how to beat him.
const LATE_TIPS := {
	"Champion": ["A SWORN CHAMPION: he parries any blow from the front.\nKick him off his feet, then cut him.", ""],
	"PaleHunter": ["PALE HUNTERS throw nets: caught, you can't roll.\nRoll through the throw, or keep cover between you.", ""],
	"Hollowed": ["THE HOLLOWED: stuns barely hold him and blades wear him down slowly.\nKick him into the room: pits, water, fire.", ""],
}
var _late_seen := {}
func _introduce_late_fighters(roster: Array) -> void:
	for sc in roster:
		if not sc is PackedScene:
			continue
		var kind: String = (sc as PackedScene).resource_path.get_file().get_basename()
		if LATE_TIPS.has(kind) and not _late_seen.has(kind):
			_late_seen[kind] = true
			hud.show_hint(LATE_TIPS[kind][0], "", 10.0)
			return   # One at a time; the next wave introduces the next.

## How many may be on the floor at once this wave (the rest wait in reserve).
func floor_cap() -> int:
	return mini(FLOOR_CAP_BASE + wave / 4, FLOOR_CAP_MAX) + (4 if mods_active.has("crowd") else 0)

## This wave's modifiers, on a hunter who's just joined.
func _apply_mods(e: Node) -> void:
	if mods_active.has("sharp"):
		e.lunge_damage += 1
	if mods_active.has("quick"):
		e.windup_time *= 0.75
	if mods_active.has("steady") and e.footing_max > 0.0:
		e.footing_max *= 1.5
		e.footing = e.footing_max
	if mods_active.has("hungry"):
		e.drops_food = false

## Take or drop one of the modifiers offered for the next wave.
func toggle_mod(id: String) -> void:
	if not mods_offered.has(id):
		return
	if mods_next.has(id):
		mods_next.erase(id)
	else:
		mods_next.append(id)
	Sfx.ui(self, "coins" if mods_next.has(id) else "ui", -6.0)

## Wave-dependent stats for a hunter about to join, and what he carries (GuardArms.gd).
func _dress_for_wave(e: Node, sc: Variant) -> void:
	if sc is PackedScene:
		var w := GuardArms.pick((sc as PackedScene).resource_path.get_file().get_basename(), wave, arms_rng)
		if w != "":
			e.weapon = w
	if sc == GUARD_SCENE:
		e.max_health = 3 + wave / 4
		e.footing_max = 4.0 + floorf(wave / 8.0)   # Steadier men later on.

## One of the reserves comes in, from a doorway a fair way off.
func _call_reserve() -> void:
	if reserve.is_empty() or won:
		return
	var sc: PackedScene = reserve.pop_front()
	var spots := _spawn_points()
	spots.sort_custom(func(a, b): return absf(a.distance_to(player.global_position) - SPAWN_DIST) < absf(b.distance_to(player.global_position) - SPAWN_DIST))
	var e: Node2D = sc.instantiate()
	e.position = spots[randi() % mini(2, spots.size())] + Vector2(randf_range(-30, 30), randf_range(-30, 30))
	_dress_for_wave(e, sc)
	get_node("Enemies").add_child(e)
	e.make_veteran(veteran_rank())
	e.died.connect(_on_enemy_died)
	e.start_hunting()
	_harden(e)
	_apply_mods(e)
	e.pay = maxi(MIN_PAY, roundi(pay_rate * e.pay_weight))
	Temperament.assign([e], wave, temper_rng)

## Split this wave's prize pool between everyone in it (reserves included).
func _share_pool() -> void:
	var total := 0.0
	var fighters := []
	for sc: PackedScene in reserve:
		total += float(RESERVE_WEIGHT.get(sc.resource_path.get_file().get_basename(), 1.0))
	for e in get_node("Enemies").get_children():
		if e.is_in_group("enemy") and not e.is_in_group("boss") and not e.is_dying():
			fighters.append(e)
			total += e.pay_weight
	if total <= 0.0:
		return
	pay_rate = float(POOL_BASE + POOL_PER_WAVE * wave) * WaveMods.purse_mult(mods_active) * (1.0 + HEAT_PAY * heat()) / total
	for e in fighters:
		e.pay = maxi(MIN_PAY, roundi(pay_rate * e.pay_weight))

## What a kill is worth with style: how he died, the chain, and your upgrades (capped).
func kill_multiplier(cause: String) -> float:
	var mult: float = CAUSE_MULT.get(cause, 1.0)
	if player.upgrades.has("pyromaniac") and (cause == "fire" or cause == "steam"):
		mult = CAUSE_MULT.pit
	if player.upgrades.has("bloodsport") and (cause == "pit" or cause == "water" or cause == "crush"):
		mult *= 1.5
	mult *= minf(1.0 + CHAIN_STEP * (chain - 1), CHAIN_MAX)
	mult = minf(mult, MULT_MAX)
	# Tier V: the crowd pays a legend more (on top of the cap).
	if player.upgrades.has("legend"):
		mult *= 1.25
	mult *= 1.0 + 0.06 * int(player.upgrades.get("fame", 0))
	if cause == "fire" or cause == "steam" or cause == "shock":
		mult *= 1.0 + 0.08 * int(player.upgrades.get("elementalist", 0))
	return mult

func _announce_boss(b: Node) -> void:
	hud.announce_boss(b.boss_name, b.boss_title)
	hud.show_hint(b.boss_hint, b.boss_hint_pad, 12.0 + hud.CARD_TIME)
	Sfx.ui(self, "crowd_roar", -2.0)
	Fx.shake(self, 6.0)

## A boss calls in help (prisoners, hounds): they join the wave.
func add_minion(e: Node2D) -> void:
	get_node("Enemies").add_child(e)
	e.died.connect(_on_enemy_died)
	wave_alive += 1
	if squad != null:
		squad.reinforced()
	e.pay = maxi(MIN_PAY, roundi(pay_rate * e.pay_weight * 0.5))
	e.start_hunting()

## Debug panel: jump straight to wave `n` (whatever was fighting has been cleared away).
func debug_start_wave(n: int) -> void:
	if level != null and not free_play:
		var f := floor_for_wave(n)
		if f != floor_index:
			_load_floor(f)
	cage_due = false
	wave = n - 1
	wave_alive = 0
	wave_break = 0.0
	_spawn_wave()

## The first three waves teach the basics, once (until you've reached wave 4).
const TIPS := {
	1: ["Wave 1.  %s to attack,  %s to KICK.\nKick guards over a pit's edge or into deep water: those kills pay x2.5.", ["LMB", "RMB"], ["RT", "LT"]],
	2: ["Points are money. Stand at a rack and press %s to buy, even mid-wave.\nKick a brazier over to spill burning coals, or a Rift coil for lightning.", ["F"], ["X"]],
	3: ["Swing just as a guard's wind-up ends to PARRY him.\n%s just before a hit lands: a PERFECT DODGE slows time and your next hit counts double.", ["Dodge (Space)"], ["Dodge (A)"]],
}
func _tutorial() -> void:
	if not tips:
		return
	if wave >= 4:
		tips = false
		SaveData.store("tips_done", true)
		return
	var t: Array = TIPS.get(wave, [])
	if not t.is_empty():
		var kb: Array = t[1].map(func(k: String) -> String: return Controls.remap(k) if Controls.DEFAULT_LABELS.has(k) else k)
		hud.show_hint(t[0] % kb, t[0] % t[2], 14.0)

func _process(_delta: float) -> void:
	if _slow_until_ms > 0 and Time.get_ticks_msec() >= _slow_until_ms:
		_slow_until_ms = 0
		_slow_scale = 1.0
		Engine.time_scale = 1.0

## Slow time for `duration` real seconds. Overlapping calls keep the strongest slowdown.
func hitstop(duration: float, time_scale: float) -> void:
	var now := Time.get_ticks_msec()
	var until := now + int(duration * 1000.0)
	if _slow_until_ms > now:
		_slow_scale = minf(_slow_scale, time_scale)
		_slow_until_ms = maxi(_slow_until_ms, until)
	else:
		_slow_scale = time_scale
		_slow_until_ms = until
	Engine.time_scale = _slow_scale

func _on_enemy_died(enemy: Node, cause: String) -> void:
	if cause == "fled":
		if squad != null:
			squad.fighter_down(enemy)
		# A boss's helpers scatter when it falls: they leave the wave, no points.
		wave_alive -= 1
		if wave_alive <= 0 and not won:
			_wave_cleared()
		return
	kills[cause] = kills.get(cause, 0) + 1
	if squad != null:
		squad.remember(enemy.global_position, cause)
		squad.fighter_down(enemy)
	for o in get_tree().get_nodes_in_group("enemy"):
		if o != enemy and not o.is_dying() and o.has_method("ally_fell") and o.global_position.distance_to(enemy.global_position) < 260.0:
			o.ally_fell(enemy.global_position, cause)
	var boss := enemy.is_in_group("boss")
	if boss:
		_boss_down(enemy)
	chain = chain + 1 if chain_timer > 0.0 else 1
	best_chain = maxi(best_chain, chain)
	chain_timer = CHAIN_TIME + chain_bonus
	_kill_upgrades(enemy)
	# Elemental fury: the room's kills give you a kick back.
	if player.upgrades.has("stormheart") and cause in ["fire", "steam", "shock", "pit", "water"] \
			and player.charges < player.secondary_max_charges:
		player.charges += 1
	_challenge_kill(cause)
	# A boss pays a flat purse; everyone else their share of the pool, with style.
	var points: int = enemy.bounty if boss else roundi(enemy.pay * kill_multiplier(cause))
	score += points
	purse += points
	var label := "+%d" % points
	if not boss and CAUSE_MULT.has(cause):
		label += "  %s" % cause.to_upper()
	if not boss and chain > 1:
		label += "  CHAIN %d" % chain
	Fx.popup(enemy, enemy.global_position + Vector2(0, -44), label, Color(1.0, 0.85, 0.4))
	# The stands love a good fall.
	if (cause == "pit" or cause == "water" or chain >= 4) and Time.get_ticks_msec() > _ooh_at:
		_ooh_at = Time.get_ticks_msec() + 2500
		Sfx.ui(self, "crowd_ooh", -6.0)
	if "last_weapon" in enemy and enemy.last_weapon != "":
		player.add_mastery(enemy.last_weapon)
	if cause != "pit" and cause != "water":   # Gear that fell in the Drop is gone.
		_maybe_drop_gear(enemy)
	if (cause == "pit" or cause == "water") and player.upgrades.has("drop"):
		player.collect("food", 1)
	wave_alive -= 1
	_call_reserve.call_deferred()   # Deaths can come from inside a physics callback.
	if wave_alive <= 0 and not won:
		_wave_cleared()

var _cleared_wave := -1
func _wave_cleared() -> void:
	if tutorial:
		return   # Practice guards falling isn't a wave won.
	if _cleared_wave == wave:
		return   # Already cleared (a boss's helpers fleeing one by one count down past zero).
	_cleared_wave = wave
	mods_active.clear()
	player.extra_hurt = 0
	player.falls_kill = false
	mods_next.clear()
	mods_offered = WaveMods.offer(mod_rng, wave + 1, BOSS_WAVES.keys())
	if events != null:
		events.end_event()
	if music != null:
		music.wave_cleared()
	get_tree().call_group("rack", "ping")   # The break: here's what's on offer.
	if challenge.get("kind", "") == "untouched" and not challenge.failed:
		_challenge_progress(1)
	if varied_runs and free_play and wave % RELIC_EVERY == 0 and not BOSS_WAVES.has(wave):
		relics_due += 1
		_relic_wait = RELIC_WAIT
	wave_break = WAVE_BREAK
	if player.upgrades.has("dressing") and player.health < player.max_health:
		player.health += 1   # Field dressing.
		player.health_changed.emit(player.health, player.max_health)
		Fx.popup(player, player.global_position + Vector2(0, -80), "+1 field dressing", Color(0.6, 1.0, 0.6))
	if player.upgrades.has("unbreakable") and player.health < player.max_health:
		player.health = mini(player.health + 2, player.max_health)   # Unbreakable.
		player.health_changed.emit(player.health, player.max_health)
		Fx.popup(player, player.global_position + Vector2(0, -98), "+2 unbreakable", Color(0.6, 1.0, 0.6))
	if cage_due and level != null and level.cage() != null:
		level.cage().call_down()
		hud.announce_boss("THE CAGE IS COMING DOWN", "Step in and ride it to the next floor")
		hud.show_hint("Follow the arrow to the cage, step in, press %s." % Controls.remap("F"),
			"Follow the arrow to the cage, step in, press X.", 30.0)
	player.armor = player.armor_max
	Fx.popup(player, player.global_position + Vector2(0, -60), "WAVE %d CLEARED" % wave, Color(0.7, 1.0, 0.6))
	Sfx.ui(self, "crowd_cheer", -2.0)
	get_tree().create_timer(1.2).timeout.connect(func(): if not player.is_dead and not won and not drafting and not descending and relics_due <= 0: _open_draft())

## A boss is down: its helpers scatter, you're patched up, and after the Pit Master, it's over.
func _boss_down(b: Node) -> void:
	bosses_down += 1
	if varied_runs:
		relics_due += 1
		_relic_wait = RELIC_WAIT
	player.capstone_slots = mini(player.capstone_slots + 1, UpgradeTree.MAX_CAPSTONES)
	player.bosses_beaten += 1
	Fx.popup(player, player.global_position + Vector2(0, -122), "A NEW CAPSTONE", Color(1.0, 0.9, 0.5))
	for m in get_tree().get_nodes_in_group("minion"):
		if not m.is_dying():
			m.flee.call_deferred()   # After the boss itself has left the wave.
	# Your wounds come down with you: no free heal (bandages are on the racks).
	Fx.popup(player, player.global_position + Vector2(0, -100), "THE CROWD GOES WILD", Color(1.0, 0.85, 0.4))
	if level != null and not free_play and b.get_script() != PIT_MASTER and floor_index < FLOOR_SCENES.size() - 1:
		cage_due = true   # After the shop, the cage comes down for you.
	if b.get_script() == OSWIN:
		score += VICTORY_BONUS
		purse += VICTORY_BONUS / 2
		hud.announce_boss("OSWIN GARROW IS DOWN", "The Drop is yours. The crowd wants more.")
		Sfx.ui(self, "gong")
		Sfx.ui(self, "crowd_roar")
		SaveData.record_run(score, wave, true)
		best_score = SaveData.best_score()
	if b.get_script() == PIT_MASTER:
		won = true
		_victory.call_deferred()

## The run is won.
func _victory() -> void:
	won = true
	score += VICTORY_BONUS
	Sfx.ui(self, "gong")
	Sfx.ui(self, "crowd_cheer")
	var new_best := SaveData.record_run(score, wave, true)
	best_score = SaveData.best_score()
	if level != null:
		get_tree().create_timer(5.0).timeout.connect(_connect_world)
	# The tally, with a choice: back to the menu, or fight on in the joined-up fortress.
	_after(2.5, func() -> void: _show_summary(true, new_best))

# --- The crowd's demands -----------------------------------------------------------------

func _new_challenge() -> void:
	challenge = {}
	if wave < 2:
		return
	var options := CHALLENGES.duplicate()
	options.shuffle()
	var last: String = get_meta("last_challenge", "")
	var pick: Dictionary = options[0] if options[0].id != last else options[1]
	set_meta("last_challenge", pick.id)
	challenge = pick.duplicate(true)
	challenge.have = 0
	challenge.done = false
	challenge.failed = false
	challenge.reward = 50 + 10 * wave
	Fx.popup(player, player.global_position + Vector2(0, -82), "THE CROWD WANTS: " + challenge_text(), Color(1.0, 0.75, 0.45))

func challenge_text() -> String:
	if challenge.is_empty():
		return ""
	var t: String = challenge.text
	return t % challenge.need if t.contains("%d") else t

func _challenge_kill(cause: String) -> void:
	if challenge.is_empty() or challenge.done or challenge.failed:
		return
	if challenge.has("causes") and challenge.causes.has(cause):
		_challenge_progress(1)
	elif challenge.get("kind", "") == "chain" and chain >= challenge.need:
		_challenge_progress(challenge.need)

func _challenge_progress(n: int) -> void:
	challenge.have = mini(challenge.have + n, challenge.need)
	if challenge.have >= challenge.need:
		challenge.done = true
		if player.upgrades.has("encore"):
			challenge.reward *= 2   # Encore: the crowd pays double.
		score += challenge.reward
		purse += challenge.reward
		Fx.popup(player, player.global_position + Vector2(0, -90), "THE CROWD ROARS!  +%d" % challenge.reward, Color(1.0, 0.85, 0.3))
		if player.upgrades.has("gifts"):
			var gift: String = ["wasps", "grease", "firepot", "riftshard", "frostglass"].pick_random()
			if player.give_weapon(gift, false):
				Fx.popup(player, player.global_position + Vector2(0, -110), "A GIFT FROM THE STANDS: " + Arsenal.WEAPONS[gift].name, Color(1.0, 0.8, 0.5))
		Sfx.ui(self, "crowd_roar")
		Fx.shake(self, 4.0)

func _on_player_health(current: int, _max: int) -> void:
	if challenge.get("kind", "") == "untouched" and not challenge.done and current < get_meta("last_health", current):
		if not challenge.failed:
			challenge.failed = true
			Fx.popup(player, player.global_position + Vector2(0, -70), "The crowd jeers", Color(0.8, 0.5, 0.45))
			Sfx.ui(self, "crowd_boo", -3.0)
	set_meta("last_health", current)

func _on_player_died() -> void:
	if won and not free_play:
		return
	Sfx.ui(self, "crowd_roar", -4.0)
	var new_best := false
	if free_play:
		# The run was already won (and recorded); only a better score is kept.
		if score > SaveData.best_score():
			SaveData.store("best_score", score)
			new_best = true
	else:
		new_best = SaveData.record_run(score, wave)
	best_score = SaveData.best_score()
	# A moment to see yourself fall, then the tally.
	_after(1.6, func() -> void: _show_summary(false, new_best))

## Call `f` after `t` seconds, on a timer that goes when this scene does (never late, into the
## next one).
func _after(t: float, f: Callable) -> void:
	var tm := Timer.new()
	tm.one_shot = true
	tm.wait_time = t
	tm.process_mode = Node.PROCESS_MODE_ALWAYS
	tm.timeout.connect(f)
	tm.timeout.connect(tm.queue_free)
	add_child(tm)
	tm.start()

## The end of a run: what it came to, in pictures, then back to the menu (RunSummary.gd).
func _show_summary(victory: bool, new_best: bool) -> void:
	if not is_inside_tree() or get_tree().get_first_node_in_group("run_summary") != null:
		return
	var rs := preload("res://scripts/RunSummary.gd").new()
	rs.main = self
	rs.victory = victory
	rs.new_best = new_best
	add_child(rs)

# --- Floors -----------------------------------------------------------------------------------

## Which floor a wave is fought on (0-3). After the run is won, wherever you are.
static func floor_for_wave(n: int) -> int:
	return clampi((n - 1) / WAVES_PER_FLOOR, 0, FLOOR_SCENES.size() - 1)

## Where waves come in: the floor's doorways (every floor's, once they're joined up).
func _spawn_points() -> Array:
	if level == null:
		return SPAWNS.duplicate()
	var out := []
	for l in get_tree().get_nodes_in_group("level"):
		out.append_array(l.world_spawns())
	return out

## Go to floor `i`: the old floor (and everything lying about on it) goes, the new one comes in,
## and you're standing in its cage.
func _load_floor(i: int) -> void:
	if level == null:
		# First floor of the run: the old test room's map leaves.
		for n in ["Floor", "Hazards", "Walls", "Torches", "Gear"]:
			var old := get_node_or_null(n)
			if old != null:
				remove_child(old)
				old.queue_free()
		for c in get_node("Props").get_children():
			get_node("Props").remove_child(c)
			c.queue_free()
	else:
		remove_child(level)
		level.queue_free()
	_clear_leftovers()
	player.favourite_ready = true   # Crowd favourite: once per floor.
	var tpl: Node2D = load(FLOOR_SCENES[i]).instantiate()
	if FloorBuilder.enabled() and FloorBuilder.has_floor(tpl.id) and not tutorial:
		# A new map every run (Options): this floor built from its sections (FloorBuilder.gd).
		level = FloorBuilder.build(tpl.id, map_seed + i * 7919, tpl)
	else:
		level = tpl
	add_child(level)
	move_child(level, 0)
	_stock_racks(level)
	floor_index = i
	nav.bounds = level.rect()
	_rebuild_nav_soon()
	get_tree().call_group("kickable", "rearm")
	player.global_position = level.world(level.start)
	player.last_safe = player.global_position
	player.hurt_velocity = Vector2.ZERO
	if player.camera != null:
		player.camera.reset_smoothing()
	if level.cage() != null:
		level.cage().arrived()
	get_tree().call_group("rack", "ping")   # A new floor: here's where the racks are.

## Bodies, dropped ammo and gear, grease, steam, fire, floods: none of it comes down with you.
func _clear_leftovers() -> void:
	for g in ["body", "bolt", "grease", "steam", "pickup", "gear_pickup", "enemy", "flood_water"]:
		for n in get_tree().get_nodes_in_group(g):
			if n == player:
				continue
			n.remove_from_group(g)
			n.queue_free()
	for c in get_node("Props").get_children():
		c.queue_free()
	if events != null:
		events.reset()
	var fire := get_tree().get_first_node_in_group("fire_field")
	if fire != null:
		fire.clear()
		fire.scorched.clear()
		fire._kind.clear()
	var ice := get_tree().get_first_node_in_group("ice_field")
	if ice != null:
		ice._gone()   # A new floor: no ice from the last one.

func _rebuild_nav_soon() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if is_instance_valid(nav):
		nav.rebuild()

func cage_ready() -> bool:
	return cage_due and not descending

## Into the cage and down to the next floor.
func _descend() -> void:
	descending = true
	var next := floor_index + 1
	var info: Node2D = load(FLOOR_SCENES[next]).instantiate()
	var ride := Descent.new()
	ride.depth = next + 1
	ride.title = info.title
	ride.subtitle = info.subtitle
	info.free()
	player.velocity = Vector2.ZERO
	get_tree().paused = true
	ride.midpoint.connect(func(): _load_floor(next))
	ride.done.connect(_arrived)
	add_child(ride)

func _arrived() -> void:
	get_tree().paused = false
	descending = false
	cage_due = false
	wave_break = FIRST_BREAK
	_rebuild_nav_soon()
	_announce_floor()
	Sfx.ui(self, "crowd_cheer", -6.0)

## The camera stays inside the world: one floor, or all four once they're joined up (Player.tscn
## starts it at one floor's size).
func fit_camera(bounds: Rect2) -> void:
	var cam: Camera2D = player.camera if player != null else null
	if cam == null:
		return
	var r := bounds.grow(40.0)
	cam.limit_left = int(floor(r.position.x))
	cam.limit_top = int(floor(r.position.y))
	cam.limit_right = int(ceil(r.end.x))
	cam.limit_bottom = int(ceil(r.end.y))
	cam.reset_smoothing()

## The run is won: every floor is brought in around the arena and the gates between them open.
## The fights carry on wherever you go.
func _connect_world() -> void:
	if level == null or free_play:
		return
	var here: Vector2i = level.grid
	for i in FLOOR_SCENES.size():
		if i == floor_index:
			continue
		var l: Node2D = load(FLOOR_SCENES[i]).instantiate()
		l.position = Vector2(l.grid - here) * FLOOR_PITCH
		add_child(l)
		move_child(l, 0)
		_stock_racks(l)
	var bounds := Rect2()
	var first := true
	for l in get_tree().get_nodes_in_group("level"):
		bounds = l.rect() if first else bounds.merge(l.rect())
		first = false
		l.open_gates()
	nav.bounds = bounds.grow(40.0)
	fit_camera(bounds)
	_rebuild_nav_soon()
	get_tree().call_group("kickable", "rearm")
	won = false
	free_play = true
	wave_alive = 0
	wave_break = 6.0
	hud.show_message("")
	hud.show_hint("The gates are open: all four floors are joined up.\nWander where you like. The crowd still wants blood: the waves keep coming.", "", 12.0)
	Sfx.ui(self, "crowd_roar", -2.0)

# --- Upgrades that act on kills ---------------------------------------------------------------

var _kill_count := 0
func _kill_upgrades(enemy: Node) -> void:
	_kill_count += 1
	# Showstopper: every 5-kill chain refills your kicks and dodge and readies a critical hit.
	if player.upgrades.has("showstopper") and chain > 0 and chain % 5 == 0:
		player.charges = player.secondary_max_charges
		player.dodge_cd = 0.0
		player.crit_ready = true
		Fx.popup(player, player.global_position + Vector2(0, -96), "SHOWSTOPPER!", Color(1.0, 0.8, 0.4))
		Sfx.ui(self, "crowd_roar", -4.0)
	# Stormcaller: every 4th kill brings lightning down on the nearest guard still standing.
	if player.upgrades.has("stormcaller") and _kill_count % 4 == 0:
		var best: Node2D = null
		var bd := 600.0
		for e in get_tree().get_nodes_in_group("enemy"):
			if e == enemy or e.is_dying():
				continue
			var d: float = e.global_position.distance_to(player.global_position)
			if d < bd:
				bd = d
				best = e
		if best != null:
			Fx.popup(best, best.global_position + Vector2(0, -50), "STORMCALLER", Color(0.6, 0.85, 1.0))
			Lightning.strike.call_deferred(self, best.global_position)

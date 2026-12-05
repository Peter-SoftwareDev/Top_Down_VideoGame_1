extends Node2D
## M0 combat sandbox: one room to test whether physics combat is fun.

const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const LoadoutSelect = preload("res://scripts/LoadoutSelect.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const DebugPanel = preload("res://scripts/DebugPanel.gd")

## The loadout picked on the select screen. Survives room resets (R); the pause menu's
## "Change loadout" clears it.
static var chosen_loadout := -1

## Which game this is. "combat": the Pit Fights prototype (waves, combo, score).
## "sandbox": the original stealth test room. Tests set mode_override.
@export var mode: String = "combat"
static var mode_override := ""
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
## The bosses, at waves 5, 10, 15 and 20. The Pit Master is the last fight of the run.
const GAOLWARDEN = preload("res://scripts/Gaolwarden.gd")
const SLUICE_MOTHER = preload("res://scripts/SluiceMother.gd")
const FORGEMASTER = preload("res://scripts/Forgemaster.gd")
const PIT_MASTER = preload("res://scripts/PitMaster.gd")
const BOSS_WAVES := {5: GAOLWARDEN, 10: SLUICE_MOTHER, 15: FORGEMASTER, 20: PIT_MASTER}
const LAST_WAVE := 20
## The Pit Master has fallen: the run is won.
var won := false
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
const CHAIN_TIME := 3.0          # Kill again within this to keep the chain going.
const WAVE_BREAK := 3.0
const CAUSE_MULT := {"pit": 3.0, "water": 3.0, "crush": 2.0, "friendly": 2.0, "fire": 2.0, "shock": 2.0, "steam": 2.0}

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

var kills := {"bolt": 0, "blade": 0, "sneak": 0, "pit": 0, "water": 0, "crush": 0}
var enemies_total := 0
var enemies_left := 0
var _slow_until_ms := 0
var _slow_scale := 1.0

func _ready() -> void:
	add_to_group("game")
	Engine.time_scale = 1.0
	# Gloom: darken everything, then light the player and the torches.
	var dark := CanvasModulate.new()
	dark.color = Color(0.36, 0.36, 0.46)
	add_child(dark)
	var lamp := PointLight2D.new()
	lamp.texture = Fx.radial_texture()
	# A faint glow so you can see where you're going. Guards ignore it: only torches
	# and braziers make you visible (see the light meter).
	lamp.texture_scale = 2.0
	lamp.energy = 0.55
	lamp.color = Color(1.0, 0.93, 0.82)
	lamp.height = 20.0
	player.add_child(lamp)

	# Popups and noise rings go on their own layer so the darkness doesn't hide them.
	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 1
	fx_layer.follow_viewport_enabled = true
	fx_layer.add_to_group("fx_layer")
	add_child(fx_layer)

	if mode_override != "":
		mode = mode_override
	# Esc pauses; R restarts the room any time (the pause menu handles both).
	var pause_menu := preload("res://scripts/PauseMenu.gd").new()
	pause_menu.main = self
	add_child(pause_menu)
	best_score = SaveData.best_score()
	tips = not SaveData.value("tips_done", false)
	var nav := preload("res://scripts/NavGrid.gd").new()
	add_child(nav)
	# Fire draws just above the floor, under everyone standing in it.
	var fire := FireField.new()
	add_child(fire)
	move_child(fire, get_node("Floor").get_index() + 1)
	for pos in COILS:
		var coil := RiftCoil.new()
		coil.position = pos
		get_node("Props").add_child(coil)
	for v in VALVES:
		var valve := SteamValve.new()
		valve.position = v[0]
		valve.vent = v[1]
		get_node("Props").add_child(valve)
	player.brawler_kit = mode == "combat"
	debug_panel = DebugPanel.new()
	debug_panel.main = self
	add_child(debug_panel)
	if mode == "combat":
		# The stealth room's guards leave; waves of hunters come in instead.
		for e in get_tree().get_nodes_in_group("enemy"):
			e.remove_from_group("enemy")
			e.remove_from_group("pushable")
			e.queue_free()
		_clear_map_for_waves()
		_place_racks()
		get_tree().call_group("kickable", "rearm")   # Every brazier lit, every coil charged.
		player.bolts = 0   # No bow or crossbow yet.
		player.died.connect(_on_player_died)
		player.health_changed.connect(_on_player_health)
		Sfx.ambience(self, "crowd", -12.0)   # The stands murmur through the whole fight.
		hud.setup(self, player)
		_apply_loadout(1)   # Blade + kick
		# A weak start: everything else is earned between waves.
		player.weapon = "rusty"
		player.max_health = 4
		player.health = 4
		player.secondary_max_charges = 1
		player.charges = 1
		wave_break = 2.0
		hud.show_message("PIT FIGHTS\nSurvive the waves. Environment kills and chains score more.")
		return
	for e in get_tree().get_nodes_in_group("enemy"):
		e.died.connect(_on_enemy_died)
		enemies_total += 1
	enemies_left = enemies_total
	player.died.connect(_on_player_died)
	hud.setup(self, player)

	if chosen_loadout < 0:
		get_tree().paused = true
		var select := LoadoutSelect.new()
		select.chosen.connect(_on_loadout_chosen)
		add_child(select)
	else:
		_apply_loadout(chosen_loadout)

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

func _on_loadout_chosen(loadout: int) -> void:
	chosen_loadout = loadout
	_apply_loadout(loadout)
	get_tree().paused = false

func _apply_loadout(loadout: int) -> void:
	player.loadout = loadout
	player.charges = player.secondary_max_charges

func _physics_process(delta: float) -> void:
	if mode != "combat" or player.is_dead or won:
		return
	chain_timer = maxf(chain_timer - delta, 0.0)
	if chain_timer <= 0.0:
		chain = 0
	_update_attack_slots()
	if wave_alive <= 0 and not drafting:
		wave_break -= delta
		if wave_break <= 0.0:
			_spawn_wave()

## The closest melee hunters get to attack; everyone else circles and waits their turn.
func _update_attack_slots() -> void:
	var melee := []
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.hunting and not e.ranged and not e.is_dying() and not e.is_in_group("boss"):
			melee.append(e)
	melee.sort_custom(func(a, b):
		var a_busy: bool = a.state == a.State.WINDUP or a.state == a.State.LUNGE or a.state == a.State.CHARGE
		var b_busy: bool = b.state == b.State.WINDUP or b.state == b.State.LUNGE or b.state == b.State.CHARGE
		if a_busy != b_busy:
			return a_busy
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
	var r := []
	for i in 2 + n / 2: r.append(GUARD_SCENE)
	for i in n / 3: r.append(SHIELD_SCENE)
	for i in n / 3: r.append(XBOW_SCENE)
	for i in n / 2 - 1: r.append(HOUND_SCENE)
	if n % 3 == 1: r.append(GAOLER_SCENE)
	for i in n / 4: r.append(FURNACE_SCENE)
	for i in (n - 3) / 3: r.append(TOUCHED_SCENE)
	return r

## Between waves: the shop, where points buy upgrades.
func _open_draft() -> void:
	drafting = true
	var tree := UpgradeTree.new()
	tree.main = self
	tree.player = player
	tree.bought.connect(_on_upgrade_bought)
	tree.closed.connect(_on_shop_closed)
	get_tree().paused = true
	add_child(tree)

func _on_upgrade_bought(id: String) -> void:
	player.apply_upgrade(id)
	match id:
		"showman":
			chain_bonus += 1.5

func _on_shop_closed() -> void:
	get_tree().paused = false
	drafting = false
	wave_break = 2.0

func _spawn_wave() -> void:
	wave += 1
	gear_dropped_this_wave = false
	player.second_wind_ready = true
	if player.upgrades.has("interest") and purse > 0:
		var gain := int(purse * 0.1)
		purse += gain
		Fx.popup(player, player.global_position + Vector2(0, -80), "+%d interest" % gain, Color(1.0, 0.85, 0.4))
		Sfx.ui(self, "coins", -4.0)
	hud.show_message("")
	Fx.popup(player, player.global_position + Vector2(0, -60), "WAVE %d" % wave, Color(1.0, 0.5, 0.4))
	Sfx.ui(self, "gong", -2.0)
	# Between waves the Pit Master's staff right the braziers and recharge the coils.
	if wave > 1:
		get_tree().call_group("kickable", "rearm")
	_new_challenge()
	_tutorial()
	var roster := _wave_roster(wave)
	# Come in from doorways a fair way off (not on top of you, not across the whole map).
	var spots := SPAWNS.duplicate()
	spots.sort_custom(func(a, b): return absf(a.distance_to(player.global_position) - SPAWN_DIST) < absf(b.distance_to(player.global_position) - SPAWN_DIST))
	var parent := get_node("Enemies")
	for i in roster.size():
		var e: Node2D = roster[i].instantiate() if roster[i] is PackedScene else roster[i].new()
		e.position = spots[i % 4] + Vector2(randf_range(-30, 30), randf_range(-30, 30))
		if roster[i] == GUARD_SCENE:
			e.max_health = 3 + wave / 4
		var boss := "boss_name" in e
		parent.add_child(e)
		if boss and e.arena_spot != Vector2.INF and e.arena_spot.distance_to(player.global_position) > 260.0:
			e.global_position = e.arena_spot   # Bosses walk in on their home ground.
			e.last_safe = e.arena_spot
			e.home = e.arena_spot
		e.died.connect(_on_enemy_died)
		e.start_hunting()
		if wave >= 6:
			e.lunge_damage = 2   # Late waves hit twice as hard.
		if boss:
			_announce_boss(e)
	wave_alive = roster.size()

func _announce_boss(b: Node) -> void:
	hud.announce_boss(b.boss_name, b.boss_title)
	hud.show_hint(b.boss_hint, b.boss_hint_pad, 12.0 + hud.CARD_TIME)
	Sfx.ui(self, "crowd_roar", -2.0)
	Fx.shake(self, 6.0)

## A boss calls in help (prisoners, hounds): they join the wave.
func add_minion(e: Node2D) -> void:
	get_node("Enemies").add_child(e)
	if mode == "combat":
		e.died.connect(_on_enemy_died)
		wave_alive += 1
	e.start_hunting()

## Debug panel: jump straight to wave `n` (whatever was fighting has been cleared away).
func debug_start_wave(n: int) -> void:
	wave = n - 1
	wave_alive = 0
	wave_break = 0.0
	_spawn_wave()

## The first three waves teach the basics, once (until you've reached wave 4).
const TIPS := {
	1: ["Wave 1.  %s to attack,  %s to KICK.\nKick guards over a pit's edge or into deep water: those kills score x3.", ["LMB", "RMB"], ["RT", "LT"]],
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
		hud.show_hint(t[0] % t[1], t[0] % t[2], 14.0)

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
		# A boss's helpers scatter when it falls: they leave the wave, no points.
		wave_alive -= 1
		if wave_alive <= 0 and mode == "combat" and not won:
			_wave_cleared()
		return
	kills[cause] = kills.get(cause, 0) + 1
	var boss := enemy.is_in_group("boss")
	if boss and mode == "combat":
		_boss_down(enemy)
	if mode == "combat":
		var base := 400 if enemy.max_health >= 6 else (60 if enemy.max_health <= 1 else 100)
		if boss:
			base = enemy.bounty
		chain = chain + 1 if chain_timer > 0.0 else 1
		chain_timer = CHAIN_TIME + chain_bonus
		_challenge_kill(cause)
		var mult: float = CAUSE_MULT.get(cause, 1.0)
		if player.upgrades.has("bloodsport") and (cause == "pit" or cause == "water" or cause == "crush"):
			mult *= 1.5
		var points := int(base * mult * (1.0 + 0.5 * (chain - 1)))
		score += points
		purse += points
		var label := "+%d" % points
		if CAUSE_MULT.has(cause):
			label += "  x%d %s" % [int(CAUSE_MULT[cause]), cause.to_upper()]
		if chain > 1:
			label += "  CHAIN x%d" % chain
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
		if wave_alive <= 0 and not won:
			_wave_cleared()
		return
	enemies_left -= 1
	if enemies_left <= 0 and not player.is_dead:
		hud.show_message("Room cleared!\nPress R to reset the room and try another approach.")

func _wave_cleared() -> void:
	if challenge.get("kind", "") == "untouched" and not challenge.failed:
		_challenge_progress(1)
	wave_break = WAVE_BREAK
	player.armor = player.armor_max
	Fx.popup(player, player.global_position + Vector2(0, -60), "WAVE %d CLEARED" % wave, Color(0.7, 1.0, 0.6))
	Sfx.ui(self, "crowd_cheer", -2.0)
	get_tree().create_timer(1.2).timeout.connect(func(): if not player.is_dead and not won: _open_draft())

## A boss is down: its helpers scatter, you're patched up, and after the Pit Master, it's over.
func _boss_down(b: Node) -> void:
	for m in get_tree().get_nodes_in_group("minion"):
		if not m.is_dying():
			m.flee.call_deferred()   # After the boss itself has left the wave.
	player.health = player.max_health
	player.health_changed.emit(player.health, player.max_health)
	Fx.popup(player, player.global_position + Vector2(0, -100), "THE CROWD GOES WILD", Color(1.0, 0.85, 0.4))
	if b.get_script() == PIT_MASTER:
		won = true
		_victory.call_deferred()

## The run is won.
func _victory() -> void:
	won = true
	Sfx.ui(self, "gong")
	Sfx.ui(self, "crowd_cheer")
	var new_best := SaveData.record_run(score, wave, true)
	best_score = SaveData.best_score()
	var again := "Press %s to fight again." % ("Back" if player.using_pad else "R")
	var head := "VICTORY!  The Pit Master has fallen."
	hud.show_message("%s\nScore %d%s   Runs won: %d\n%s" % [head, score, "  (NEW BEST!)" if new_best else "", SaveData.victories(), again])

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
	challenge.reward = 100 + 30 * wave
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
		score += challenge.reward
		purse += challenge.reward
		Fx.popup(player, player.global_position + Vector2(0, -90), "THE CROWD ROARS!  +%d" % challenge.reward, Color(1.0, 0.85, 0.3))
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
	if won:
		return
	if mode == "combat":
		Sfx.ui(self, "crowd_roar", -4.0)
		var new_best := SaveData.record_run(score, wave)
		best_score = SaveData.best_score()
		var again := "Press %s to fight again." % ("Back" if player.using_pad else "R")
		if new_best:
			hud.show_message("NEW BEST!  Score %d on wave %d\n%s" % [score, wave, again])
		else:
			hud.show_message("You fell on wave %d.  Score %d   (best %d, wave %d)\n%s" % [wave, score, best_score, SaveData.best_wave(), again])
		return
	hud.show_message("You died.\nPress R to try again.")

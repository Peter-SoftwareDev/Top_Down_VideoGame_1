extends SceneTree
## Automated checks for the game. Run from the project folder:
##   godot --headless --path . -s tests/run_tests.gd
## Prints PASS/FAIL per check and exits with the number of failures.
## Headless checks for the M0 sandbox interactions.

const MainScript = preload("res://scripts/Main.gd")
const EnemyScript = preload("res://scripts/Enemy.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const PlayerScript = preload("res://scripts/Player.gd")
const Fx = preload("res://scripts/Fx.gd")
const Bolt = preload("res://scripts/Bolt.gd")
const Grabbable = preload("res://scripts/Grabbable.gd")
const GuardArms = preload("res://scripts/GuardArms.gd")
const Lightning = preload("res://scripts/Lightning.gd")
const Throwable = preload("res://scripts/Throwable.gd")
const Arsenal = preload("res://scripts/Arsenal.gd")
const Pad = preload("res://scripts/Pad.gd")
const MusicScript = preload("res://scripts/Music.gd")
const Temperament = preload("res://scripts/Temperament.gd")
const Assets = preload("res://scripts/Assets.gd")
var fails := 0
var scene: Node
var deaths := {}

func _initialize() -> void:
	# Never touch the real save: best scores and tips go to a scratch file for the tests.
	SaveData.use_file("user://test_save.cfg")
	SaveData.wipe()
	# Most checks use the old single test room (positions in Main.tscn); the floors have their own.
	MainScript.use_test_room = true
	MainScript.varied_runs = false   # The same racks, waves and breaks every time (see _varied_runs).
	_run.call_deferred()

## The old test room in the wave game, with the waves held off, and two guards where the room
## had them (Sentry and LedgeGuard), for the tests that work on one.
func _fresh() -> void:
	if scene != null:
		scene.queue_free()
		await process_frame
	scene = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.wave_break = 1e9
	scene.hud.show_message("")
	deaths.clear()
	await physics_frame
	for spec in [["Sentry", Vector2(1250, 200)], ["LedgeGuard", Vector2(600, 460)]]:
		var e := _guard(spec[1])
		e.name = spec[0]
	scene.wave_alive = 0
	var p = scene.get_node("Player")
	p.mouse_aim = false

func _count_tokens() -> int:
	var n := 0
	for e in get_nodes_in_group("enemy"):
		if e.hunting and not e.ranged and e.has_token:
			n += 1
	return n

## A hunting guard (not unaware, so weapon hits don't count as sneak kills).
func _guard(pos: Vector2) -> Node:
	var g: Node = load("res://scenes/Enemy.tscn").instantiate()
	g.position = pos
	scene.get_node("Enemies").add_child(g)
	g.died.connect(func(en, cause): deaths[en.name] = cause)
	g.start_hunting()
	return g

func _step(n: int) -> void:
	for i in n:
		await physics_frame

func _check(name: String, ok: bool, info: Variant = "") -> void:
	print(("PASS " if ok else "FAIL ") + name + ("" if str(info) == "" else "  (" + str(info) + ")"))
	if not ok:
		fails += 1

func _run() -> void:
	var p: Node = null
	var g: Node = null

	# ===== Combat branch: Pit Fights =====
	# C1. Waves of hunters arrive.
	if scene != null:
		scene.queue_free()
		await process_frame
	scene = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene); current_scene = scene
	p = scene.get_node("Player"); p.mouse_aim = false
	await _step(170)
	var hunters := get_nodes_in_group("enemy")
	var all_hunting := hunters.size() >= 3
	for e in hunters:
		if not e.hunting:
			all_hunting = false
	_check("wave 1 of hunters arrives", scene.wave == 1 and all_hunting, [scene.wave, hunters.size()])
	_check("the kick is the second action", p.secondary_name() == "Kick", p.secondary_name())
	_check("weak start: rusty blade, 4 health, 1 kick", p.weapon == "rusty" and p.max_health == 4 and p.secondary_max_charges == 1, [p.weapon, p.max_health])
	_check("only a few hunters attack at once", _count_tokens() <= 2 + scene.wave / 3, _count_tokens())

	# C2. The wave's prize pool is shared out; a pit kill pays x2.5, and chains pay more (capped).
	var pool_paid := 0
	for e in hunters:
		pool_paid += e.pay
	var pool: int = MainScript.POOL_BASE + MainScript.POOL_PER_WAVE * scene.wave
	_check("the wave's prize pool is split between its fighters", absi(pool_paid - pool) <= hunters.size(), [pool_paid, pool])
	var h0 = hunters[0]
	var s0: int = scene.score
	scene.chain_timer = 0.0
	scene._on_enemy_died(h0, "pit")
	_check("a pit kill pays x2.5", scene.score - s0 == roundi(h0.pay * 2.5), [scene.score - s0, h0.pay])
	var s1: int = scene.score
	scene._on_enemy_died(hunters[1], "blade")
	_check("a quick second kill chains and pays 25% more", scene.chain == 2 and scene.score - s1 == roundi(hunters[1].pay * 1.25), [scene.chain, scene.score - s1])
	scene.chain = 30
	_check("a chain never more than doubles a kill, and style stacks to x4 at most",
		is_equal_approx(scene.kill_multiplier("blade"), 2.0) and scene.kill_multiplier("pit") <= MainScript.MULT_MAX, [scene.kill_multiplier("blade"), scene.kill_multiplier("pit")])
	scene.chain = 2

	# C3. The third slash of the combo is a heavy finisher (the sword grows it at level II).
	await _fresh()
	p = scene.get_node("Player")
	p.give_weapon("sword")
	p.levels.sword = 3
	g = scene.get_node("Enemies/Sentry")
	g.max_health = 50; g.health = 50
	g.start_hunting()
	p.global_position = g.global_position + Vector2(-40, 0)
	p.aim = Vector2.RIGHT
	var knocks := []
	for i in 3:
		p.primary_cd = 0.0
		g.global_position = p.global_position + Vector2(40, 0)
		g.knock_velocity = Vector2.ZERO
		p.use_primary()
		knocks.append(g.knock_velocity.length())
		await _step(4)
	_check("combo finisher knocks hardest", knocks[2] > knocks[0] * 3.0, knocks)

	# C4. Slashing at the end of a wind-up parries it.
	await _fresh()
	p = scene.get_node("Player")
	pass
	g = scene.get_node("Enemies/Sentry")
	g.start_hunting()
	p.global_position = g.global_position + Vector2(-40, 0)
	p.aim = Vector2.RIGHT
	await _step(1)
	g.feint_chance = 0.0
	g._begin_windup(0.45)
	g.state_time = 0.35
	var hp_p: int = p.health
	p.use_primary()
	await _step(30)
	_check("parry staggers the guard", (g.state == g.State.STUNNED or g.state == g.State.KNOCKED) and p.health == hp_p, [g.state, p.health])

	# C5. Dodging an attack that's about to land is a perfect dodge.
	await _fresh()
	p = scene.get_node("Player")
	g = scene.get_node("Enemies/Sentry")
	g.start_hunting()
	p.global_position = g.global_position + Vector2(-40, 0)
	await _step(1)
	g.feint_chance = 0.0
	g._begin_windup(0.45)
	g.state_time = 0.35
	p.start_dodge(Vector2.LEFT)
	_check("perfect dodge readies a critical hit", p.crit_ready)

	# C6. Food heals.
	await _fresh()
	p = scene.get_node("Player")
	p.health = 2
	_check("food heals", p.collect("food", 1) and p.health == 3, p.health)

	# ===== Combat branch, round 2 =====
	# N1. Pathfinding: a guard walks round a pillar instead of pushing into it.
	await _fresh()
	await _step(3)
	g = scene.get_node("Enemies/LedgeGuard")
	g.global_position = Vector2(380, 420)
	scene.get_node("Player").god = true
	scene.get_node("Player").global_position = Vector2(490, 420)   # The far side of the pillar.
	var round_pillar := false
	for i in 300:
		await physics_frame
		if g.global_position.distance_to(Vector2(490, 420)) < 45.0:
			round_pillar = true
			break
	_check("guard paths round a pillar", round_pillar, g.global_position)

	# X1. The Crossbowman aims, fires, and his bolt hurts.
	await _fresh()
	p = scene.get_node("Player")
	for e in get_nodes_in_group("enemy"):
		e.global_position = Vector2(2100, 1350)
	var xb = load("res://scenes/Crossbowman.tscn").instantiate()
	xb.position = Vector2(500, 600)
	scene.get_node("Enemies").add_child(xb)
	xb.start_hunting()
	p.global_position = Vector2(500, 820)
	var hp_x: int = p.health
	var aimed := false
	for i in 240:
		await physics_frame
		if xb.state == xb.State.WINDUP:
			aimed = true
		if p.health < hp_x:
			break
	_check("crossbowman aims before firing", aimed)
	_check("crossbow bolt hurts the player", p.health < hp_x, p.health)

	# S1. The Shieldbearer blocks a frontal slash; a kick breaks his guard; a maul smashes through.
	await _fresh()
	p = scene.get_node("Player")
	p.weapon = "rusty"
	var sb = load("res://scenes/Shieldbearer.tscn").instantiate()
	sb.position = Vector2(600, 600)
	scene.get_node("Enemies").add_child(sb)
	await _step(2)
	sb.start_hunting()
	sb.facing = Vector2.LEFT
	p.global_position = sb.global_position + Vector2(-40, 0)
	p.aim = Vector2.RIGHT
	var sb_hp: int = sb.health
	p.primary_cd = 0.0
	p.use_primary()
	_check("shield blocks a frontal slash", sb.health == sb_hp, sb.health)
	sb.facing = Vector2.LEFT
	p.charges = 1
	p.use_secondary()
	_check("a kick breaks his guard", not sb.guard_up, sb.guard_up)
	await _fresh()
	p = scene.get_node("Player")
	p.weapon = "maul"
	sb = load("res://scenes/Shieldbearer.tscn").instantiate()
	sb.position = Vector2(600, 600)
	scene.get_node("Enemies").add_child(sb)
	await _step(2)
	sb.start_hunting()
	sb.facing = Vector2.LEFT
	p.global_position = sb.global_position + Vector2(-40, 0)
	p.aim = Vector2.RIGHT
	sb_hp = sb.health
	p.primary_cd = 0.0
	sb.set_physics_process(false)   # Hold him still: a guard who starts a wind-up gets parried instead.
	p.use_primary()
	_check("the maul lands a beat later, not on the click", sb.health == sb_hp, sb.health)
	await _step(20)
	_check("a maul smashes through the shield", sb.health < sb_hp and not sb.guard_up, [sb.health, sb.guard_up])

	# D1. Weapons: a hotbar of owned weapons, levels gated by mastery, level IV forks.
	await _fresh()
	p = scene.get_node("Player")
	pass
	_check("you start with only the rusty blade", p.owned == ["rusty"] and p.weapon == "rusty", p.owned)
	p.give_weapon("pike")
	_check("a new weapon joins the hotbar and goes in hand", p.owned == ["rusty", "pike"] and p.weapon == "pike", p.owned)
	p.switch_slot(0)
	_check("switching back keeps both", p.weapon == "rusty" and p.owns("pike"))
	_check("a new weapon starts at level I (one thrust)", p.wstats("pike").dmg.size() == 1 and p.levels.pike == 1, p.wstats("pike"))
	_check("level II needs mastery first", not p.level_unlocked("pike", 2))
	for i in 3:
		p.add_mastery("pike")
	var ready_now: bool = p.add_mastery("pike")
	_check("4 pike kills unlock level II", ready_now and p.level_unlocked("pike", 2), p.mastery)
	p.apply_upgrade("lvl:pike")
	_check("level II: a two-thrust combo", p.levels.pike == 2 and p.wstats("pike").dmg.size() == 2, p.wstats("pike"))
	p.levels.pike = 3
	p.mastery.pike = 15
	p.apply_upgrade("fork:pike:b")
	_check("level IV Long step: huge reach", p.levels.pike == 4 and p.wstats("pike").reach == 125.0, p.wstats("pike").reach)
	_check("buying a weapon twice is refused", not p.give_weapon("pike"))
	p.give_weapon("wasps"); p.give_weapon("wasps"); p.give_weapon("wasps")
	_check("throwables stack to three", p.items.wasps == 3 and not p.give_weapon("wasps"), p.items)
	var mh: int = p.max_health
	p.apply_upgrade("hearty")
	_check("hearty raises max health", p.max_health == mh + 1)
	var kf: float = p.kick_force
	p.apply_upgrade("kick1")
	_check("stronger kick", p.kick_force > kf)

	# D3. Each new weapon does its thing.
	await _fresh()
	p = scene.get_node("Player")
	for e in get_nodes_in_group("enemy"):
		e.remove_from_group("enemy"); e.remove_from_group("pushable"); e.queue_free()
	await _step(2)
	p.mouse_aim = false
	p.global_position = Vector2(600, 600); p.aim = Vector2.RIGHT
	# Skillet: BONG stuns.
	p.give_weapon("skillet")
	var g1 := _guard(Vector2(640, 600))
	g1.max_health = 9; g1.health = 9
	await _step(2)
	p.primary_cd = 0.0; p.use_primary()
	await _step(60)
	_check("skillet: BONG stuns", g1.state == g1.State.STUNNED or g1.pending_stun > 0.0 or g1.stun_duration >= 0.5, [g1.state, g1.stun_duration])
	_check("skillet hits count towards its mastery", g1.last_weapon == "skillet", g1.last_weapon)
	g1.queue_free()
	# Skillet II swats a crossbow bolt back.
	p.levels.skillet = 2
	var shooter := _guard(Vector2(900, 600))
	shooter.set_physics_process(false)
	var hb: Node2D = load("res://scripts/Bolt.gd").new()
	hb.hostile = true; hb.shooter = shooter; hb.direction = Vector2.LEFT
	hb.position = Vector2(640, 600)
	scene.add_child(hb)
	await _step(1)
	p.global_position = Vector2(600, 600); p.primary_cd = 0.0; p.use_primary()
	_check("skillet II swats bolts back at the shooter", not hb.hostile and hb.direction.x > 0.5, [hb.hostile, hb.direction])
	await _step(30)
	shooter.queue_free()
	# Flail: hook and yank.
	p.give_weapon("flail")
	var g2 := _guard(Vector2(700, 600))
	g2.max_health = 9; g2.health = 9
	await _step(2)
	var d0: float = g2.global_position.distance_to(p.global_position)
	p.global_position = Vector2(600, 600); p.aim = Vector2.RIGHT; p.primary_cd = 0.0; p.use_primary()
	await _step(15)
	_check("flail yanks a guard towards you", g2.global_position.distance_to(p.global_position) < d0 - 30.0, [d0, g2.global_position.distance_to(p.global_position)])
	g2.queue_free()
	# Crossbow IV Piercing: one bolt, two guards.
	p.give_weapon("crossbow")
	p.levels.crossbow = 4; p.forks.crossbow = "a"
	var g3 := _guard(Vector2(700, 600)); var g4 := _guard(Vector2(780, 600))
	g3.max_health = 9; g3.health = 9; g4.max_health = 9; g4.health = 9
	g3.set_physics_process(false); g4.set_physics_process(false)
	await _step(2)
	p.global_position = Vector2(600, 600); p.primary_cd = 0.0; p.use_primary()
	await _step(20)
	_check("piercing bolt hits two guards", g3.health < 9 and g4.health < 9, [g3.health, g4.health])
	g3.queue_free(); g4.queue_free()
	# Bow: a full draw hits harder than a tap.
	p.give_weapon("bow")
	p.bolts = 6
	p.draw_t = 0.0; p.primary_cd = 0.0; p.use_primary()
	_check("bow tap spends an arrow", p.bolts == 5, p.bolts)
	await _step(90)   # Let that arrow fly off.
	p.levels.bow = 2
	var g5 := _guard(Vector2(700, 600)); g5.max_health = 9; g5.health = 9; g5.set_physics_process(false)
	await _step(2)
	p.global_position = Vector2(600, 600); p.drawing = true; p.draw_t = 5.0; p.primary_cd = 0.0; p.use_primary()
	await _step(15)
	_check("full draw at level II hits for 2", g5.health == 7, g5.health)
	g5.queue_free()
	# Sling: stuns, and stones are never picked up (infinite).
	p.give_weapon("sling")
	var g6 := _guard(Vector2(720, 600)); g6.max_health = 9; g6.health = 9
	await _step(2)
	var rocks_before: int = get_nodes_in_group("pickup").filter(func(n): return n.kind == "rock").size()
	p.global_position = Vector2(600, 600); p.primary_cd = 0.0; p.use_primary()
	await _step(40)
	_check("sling stone stuns", g6.state == g6.State.STUNNED or g6.state == g6.State.KNOCKED, g6.state)
	_check("sling stones aren't left lying around", get_nodes_in_group("pickup").filter(func(n): return n.kind == "rock").size() == rocks_before)
	g6.queue_free()
	# Wasps: stung guards attack each other.
	# The jar lands at full throw range (420 px) when aiming without a mouse.
	var g7 := _guard(Vector2(1000, 640)); var g8 := _guard(Vector2(1040, 640))
	g7.max_health = 9; g7.health = 9; g8.max_health = 9; g8.health = 9
	g7.set_physics_process(false); g8.set_physics_process(false)
	await _step(2)
	p.give_weapon("wasps")
	p.global_position = Vector2(600, 640); p.aim = Vector2.RIGHT
	p.switch_to("wasps"); p.primary_cd = 0.0; p.use_primary()
	await _step(60)
	g7.set_physics_process(true); g8.set_physics_process(true)
	_check("wasps sting the guards", g7.confused_time > 0.0 and g8.confused_time > 0.0, [g7.confused_time, g8.confused_time])
	var hurt := false
	for i in 12:
		await _step(20)
		if not is_instance_valid(g7) or not is_instance_valid(g8) or g7.health < 9 or g8.health < 9:
			hurt = true
			break
	_check("stung guards hurt each other", hurt)
	for gg in [g7, g8]:
		if is_instance_valid(gg):
			gg.queue_free()
	# Grease: hits slide further.
	var g9 := _guard(Vector2(400, 300)); var g10 := _guard(Vector2(400, 500))
	g9.set_physics_process(false); g10.set_physics_process(false)
	var slick: Node2D = load("res://scripts/Grease.gd").new()
	slick.position = Vector2(400, 500)
	scene.add_child(slick)
	await _step(2)
	g9.apply_knockback(Vector2(300, 0), 0.0); g10.apply_knockback(Vector2(300, 0), 0.0)
	_check("grease makes guards slide further", g10.knock_velocity.length() > g9.knock_velocity.length() * 1.5, [g9.knock_velocity.length(), g10.knock_velocity.length()])
	g9.queue_free(); g10.queue_free()

	# D2. Clearing a wave opens the draft (combat mode).
	if scene != null:
		scene.queue_free()
		await process_frame
	scene = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene); current_scene = scene
	p = scene.get_node("Player"); p.mouse_aim = false
	await _step(170)
	for e in get_nodes_in_group("enemy"):
		e.take_damage(99, "blade", false)
	await _step(100)
	_check("clearing a wave opens the upgrade trees (without pausing)", scene.drafting and not paused, [scene.drafting, paused])
	_check("kills earn spendable points", scene.purse > 0 and scene.purse == scene.score, [scene.purse, scene.score])
	var tree: Node = null
	for n in scene.get_children():
		if n.has_signal("bought"):
			tree = n
	var score_before: int = scene.score
	scene.purse = 100
	_check("can't buy what you can't afford", not tree.buy("kick1") and scene.purse == 100, scene.purse)
	scene.purse = 1000
	var kf2: float = p.kick_force
	_check("buying spends points and applies it", tree.buy("kick1") and scene.purse == 880 and p.kick_force > kf2, [scene.purse, p.kick_force])
	_check("a ranked step can be bought again, dearer each rank", tree.price_of("kick1") == 190 and tree.buy("kick1") and p.upgrades.kick1 == 2, tree.price_of("kick1"))
	_check("deeper steps wait for later in the run (tier II after wave 2)", scene.wave < 2 and tree.price_of("hobnails") == -1, tree.price_of("hobnails"))
	scene.wave = 2
	_check("later steps stay locked until the one before is taken", tree.price_of("charge") == -1, tree.price_of("charge"))
	_check("a fork: take one side...", tree.buy("hobnails") and p.kick_damage == 1)
	_check("...and the other side closes", tree.price_of("mule") == -1 and not tree.buy("mule"))
	var late0: int = scene.wave
	scene.wave = MainScript.UpgradeTree.BOTH_WAVE
	var both1: int = tree.price_of("mule")
	scene.purse = 9000
	var kf3: float = p.kick_force
	_check("late in a run the fork's other side opens too, at its own price", both1 == 1200 and tree.buy("mule") and p.kick_force > kf3 and p.kick_damage == 1, both1)
	_check("...and the next one costs more", MainScript.UpgradeTree.both_taken(p) == 1 and tree.price_of("mule") == -1)
	p.upgrades["secondwind"] = 1
	_check("...by a fixed step", tree.price_of("ironskin") == 1800, tree.price_of("ironskin"))
	p.upgrades.erase("secondwind")
	p.upgrades.erase("mule")
	p.kick_force = kf3
	scene.wave = late0
	_check("after the fork, the next step opens", tree.price_of("charge") == 260, tree.price_of("charge"))
	scene.purse = 5000
	var charges0: int = p.secondary_max_charges
	tree.buy("charge")
	scene.wave = 11
	_check("Spare boots adds a kick charge", p.secondary_max_charges == charges0 + 1)
	_check("tier III opens later still", tree.buy("wallslam"), tree.price_of("wallslam"))
	_check("no capstone before you've beaten a boss", tree.price_of("chargekick") == -1, tree.price_of("chargekick"))
	p.capstone_slots = 1   # (A boss down.)
	_check("a capstone is a new ability (Haymaker)...", tree.buy("chargekick") and p.upgrades.has("chargekick"))
	p.upgrades["hearty"] = 1; p.upgrades["step"] = 1; p.upgrades["ironskin"] = 1; p.upgrades["dressing"] = 1; p.upgrades["rollkick"] = 1
	_check("...one per boss beaten: with one boss down, no second", tree.price_of("laststand") == -1 and not tree.buy("doubledodge"), tree.price_of("laststand"))
	p.capstone_slots = 2
	_check("...beat another and a second capstone opens", tree.price_of("laststand") == 700, tree.price_of("laststand"))
	p.capstone_slots = 0
	for u in ["hearty", "step", "ironskin", "dressing", "rollkick", "wallslam", "chargekick"]:
		p.upgrades.erase(u)   # Keep the rest of these checks plain.
	scene.wave = 1
	scene.purse = 1000
	p.give_weapon("pike")
	_check("weapon level needs mastery", tree.price_of("lvl:pike") == -1)
	p.mastery.pike = 4
	_check("with mastery, level II is for sale", tree.price_of("lvl:pike") == 150 and tree.buy("lvl:pike") and p.levels.pike == 2, p.levels)
	_check("spending doesn't lower your score", scene.score >= score_before, [scene.score, score_before])
	tree.finish()
	await _step(3)
	_check("leaving the trees resumes the fight", not paused and not scene.drafting, paused)

	# R1. Racks on the map sell weapons and armour for points.
	var racks := get_nodes_in_group("rack")
	_check("the hall has weapon racks", racks.filter(func(r): return r.kind == "weapon").size() >= 6, racks.size())
	var sword_rack: Node = racks.filter(func(r): return r.item == "sword")[0]
	p.global_position = sword_rack.global_position
	await _step(2)
	_check("standing at a rack offers it", p.rack_at_feet() == sword_rack)
	scene.purse = 10
	_check("can't buy a weapon without the points", not p.pick_up() and not p.owns("sword"))
	scene.purse = 1000
	_check("F buys the sword and puts it in hand", p.pick_up() and p.owns("sword") and p.weapon == "sword" and scene.purse == 700, [p.weapon, scene.purse])
	_check("the rack is then empty", sword_rack.sold_out and not p.pick_up())
	var mail_rack: Node = racks.filter(func(r): return r.kind == "armour" and r.slot == "torso" and r.tier == 2)[0]
	p.global_position = mail_rack.global_position
	await _step(2)
	var am: int = p.armor_max
	_check("armour stands put the armour on you", p.pick_up() and p.gear().get("torso", -1) == 2 and p.armor_max > am, p.gear())
	# Mastery: kills are credited to the weapon that last hurt the guard.
	var mg := _guard(p.global_position + Vector2(200, 0))
	await _step(2)
	var before_m: int = p.mastery.get("sword", 0)
	mg.last_weapon = "sword"
	mg.died.connect(scene._on_enemy_died)
	mg.take_damage(99, "pit", false)
	await _step(2)
	_check("a kill (even in a pit) feeds the last weapon's mastery", p.mastery.sword == before_m + 1, p.mastery)

	# W1. The wave game clears the stealth room's loot; one hunter per wave drops gear.
	_check("no scattered gear or ammo in the wave game", get_nodes_in_group("pickup").filter(func(n): return n.kind == "gear" or n.kind == "bolt" or n.kind == "rock").size() <= 1,
		get_nodes_in_group("pickup").size())
	var crate_loot := 0
	for cr in scene.get_node("Props").get_children():
		if "contents" in cr and cr.contents != "nothing":
			crate_loot += 1
	_check("crates are empty in the wave game", crate_loot == 0, crate_loot)
	var gear_before: int = get_nodes_in_group("gear_pickup").size()
	await _step(160)   # The next wave comes in.
	for e in get_nodes_in_group("enemy"):
		e.take_damage(99, "blade", false)
	await _step(200)
	_check("a cleared wave leaves at most one piece of gear", get_nodes_in_group("gear_pickup").size() - gear_before <= 1,
		get_nodes_in_group("gear_pickup").size() - gear_before)
	for n in scene.get_children():
		if n.has_signal("bought"):
			n.finish()
	await _step(3)
	# P1. Esc pauses the game (not over the draft); the menu resumes it.
	var pm: Node = null
	for n in scene.get_children():
		if n.has_method("resume") and n.has_method("restart"):
			pm = n
	_check("the pause menu is in the scene", pm != null)
	var esc := InputEventAction.new(); esc.action = "menu"; esc.pressed = true
	pm._unhandled_input(esc)
	_check("Esc pauses", paused and pm.open, [paused, pm.open])
	pm._unhandled_input(esc)
	_check("Esc again resumes", not paused and not pm.open, [paused, pm.open])
	scene.drafting = true; paused = true
	pm._unhandled_input(esc)
	_check("Esc doesn't open the menu over the upgrade draft", not pm.open)
	paused = false; scene.drafting = false

	# A1. Each weapon plays its own attack animation.
	var anims := {}
	for wpn in ["rusty", "sword", "pike", "maul"]:
		p.weapon = wpn; p.combo_step = 0; p.primary_cd = 0.0
		p.use_primary()
		anims[wpn] = p.swing_anim
		await _step(30)
	p.charges = 1
	p.use_secondary()
	anims["kick"] = p.swing_anim
	_check("blade slashes, pike thrusts, maul smashes, boot kicks",
		anims == {"rusty": "slash", "sword": "slash", "pike": "thrust", "maul": "smash", "kick": "kick"}, anims)

	await _elements()
	await _elements2()
	await _sounds()
	await _quickwins()
	await _bosses()
	await _floors()
	await _weapon_classes()
	await _between_waves()
	await _upgrade_abilities()
	await _floor_events()
	await _music()
	await _temperaments()
	await _squad()
	await _formations()
	await _morale()
	await _visuals()
	await _combat_footsteps()
	await _feedback_fixes()
	await _hit_feel()
	await _committed_attacks()
	await _tabletops()
	await _weapon_jobs()
	await _breathing_room()
	await _wave_mods()
	await _grab_and_throw()
	_grab_art()
	await _weapon_art()
	await _warden_vs_prisoners()
	_upgrade_symbols()
	await _controls_and_options()
	await _main_menu()
	await _tutorial_steps()
	await _first_steps_and_the_cage()
	await _menu_floors()
	await _every_light_kicks()
	await _guard_arms()
	await _frostglass()
	await _frostglass_art()
	await _sprite_builds()
	await _break_speed_and_ice()
	await _shots_over_low_cover()
	await _ice_thaw_warning()
	await _catwalk_warnings()
	await _catwalk_crew()
	await _run_summary()
	await _display_settings()
	await _shots_over_braziers()
	await _sluice_crowd()
	await _hounds_bark()
	await _trees_tab_key()
	await _armour_hud()
	await _tier_five()
	await _late_fighters()
	await _rebalance()
	await _oswin()
	await _memory_caps()
	await _gamepad()
	await _procedural_floor()
	await _boss_stunlock()
	await _brawler()
	await _ambience()
	await _armour_pieces()
	await _heavy_armour_boards()
	await _relics()
	await _varied_runs()

	print("FAILURES: %d" % fails)
	quit(fails)

## T1. Cups, plates and candles on a table sit wholly on its top on every floor: nothing hangs
## off an edge (see check_tabletops in tools/levels/floors.py, which also checks this when the
## floors are written).
func _tabletops() -> void:
	var DecorScript: Script = load("res://scripts/Decor.gd")
	var WallScript: Script = load("res://scripts/Wall.gd")
	for path in MainScript.FLOOR_SCENES:
		var lvl: Node2D = load(path).instantiate()
		root.add_child(lvl)
		var tables: Array[Rect2] = []
		for w in lvl.find_children("*", "", true, false):
			if w.get_script() == WallScript and w.style == "table":
				var sz: Vector2 = w.size
				tables.append(Rect2((w as Node2D).global_position - sz * 0.5, sz))
		var on_tables := 0
		var off: Array[String] = []
		for d in lvl.find_children("*", "", true, false):
			if d.get_script() != DecorScript:
				continue
			var inf: Dictionary = d.info()
			if inf.get("anchor", "stand") != "stand":
				continue
			var sv: Array = inf.get("size", [16, 16])
			var s := Vector2(float(sv[0]), float(sv[1]))
			var p: Vector2 = (d as Node2D).global_position
			var r := Rect2(p - Vector2(s.x * 0.5, s.y), s)
			for t in tables:
				if t.intersects(r):
					on_tables += 1
					if not t.encloses(r):
						off.append("%s at %s" % [d.kind, p])
		_check("everything on a table sits on its top (%s)" % path.get_file(), off.is_empty(), "%d on tables; hanging off: %s" % [on_tables, off])
		lvl.queue_free()
		await process_frame

## Fire and Rift lightning.
func _elements() -> void:
	await _fresh()
	await _clear_guards()
	var p = scene.get_node("Player")
	var field = get_first_node_in_group("fire_field")
	var floor_node = get_first_node_in_group("floor")
	_check("the fire field is in the scene", field != null)
	p.global_position = Vector2(80, 1300)   # Out of the way.

	# F1. Kick a brazier over: coals spray the way you kicked and the guard in the spray burns.
	var br = scene.get_node("Torches/BrazierMiddle")
	p.global_position = br.global_position + Vector2(-40, 0)
	p.aim = Vector2.RIGHT
	var g = _guard(br.global_position + Vector2(70, 0))
	g.set_physics_process(false)
	await _step(1)
	p.charges = 1
	p.use_secondary()
	_check("kicking a brazier tips it over and puts out its light", br.tipped and not br.lit, [br.tipped, br.lit])
	_check("its coals burn the floor in front of it", field.burning.size() >= 4 and field.is_burning(br.global_position + Vector2(60, 0)), field.burning.size())
	_check("nothing burns behind the kick", not field.is_burning(br.global_position + Vector2(-70, 0)))
	_check("a guard in the spray catches fire", g.burn_time > 0.0, g.burn_time)
	g.chase_speed = 0.0   # Too stunned to run off (into a puddle, which would put him out).
	g.set_physics_process(true)
	var gname: String = g.name
	var hp0: int = g.health
	await _step(80)
	_check("burning hurts him", deaths.has(gname) or g.health < hp0, [hp0, deaths])
	await _step(200)
	_check("the fire kills him (cause: fire)", deaths.get(gname) == "fire", deaths)
	br.rearm()
	_check("between waves the brazier is set upright and lit", not br.tipped and br.lit)
	await _step(320)
	_check("coals on bare stone burn out", field.burning.is_empty(), field.burning.size())

	# F2. You burn too: it hurts through armour; a roll puts it out.
	await _fresh()
	await _clear_guards()
	p = scene.get_node("Player")
	field = get_first_node_in_group("fire_field")
	var dry := _dry_spot(field)
	p.global_position = dry
	await _step(1)
	var hp: int = p.health
	var arm: int = p.armor
	p.ignite()
	_check("the player can catch fire", p.burn_time > 0.0)
	await _step(45)
	_check("burning hurts the player, straight through armour", p.health == hp - 1 and p.armor == arm, [hp, p.health, arm, p.armor])
	p.start_dodge(Vector2.RIGHT)
	_check("a roll puts you out", p.burn_time <= 0.0)
	await _step(20)
	p.global_position = dry
	field.ignite_at(p.global_position, 3.0)
	await _step(8)
	_check("standing in fire sets you alight", p.burn_time > 0.0)
	p.burn_time = 0.0
	field.clear()

	# F3. Fire spreads through straw (and leaves it scorched), but not over water or bare stone.
	var straw := Vector2.INF
	var wet := Vector2.INF
	for x in range(1460, 2180, 32):
		for y in range(660, 1380, 32):
			var c = field.cell_of(Vector2(x, y))
			if straw == Vector2.INF and field.kind_at(c) == "straw" and field.kind_at(c + Vector2i(1, 0)) == "straw" and field.kind_at(c + Vector2i(0, 1)) == "straw":
				straw = field.center_of(c)
	for x in range(0, 2200, 32):
		for y in range(0, 1400, 32):
			if wet == Vector2.INF and field.kind_at(field.cell_of(Vector2(x, y))) in ["water", "hole"]:
				wet = Vector2(x, y)
	_check("the Dark Hall has straw to burn", straw != Vector2.INF)
	field.ignite_at(straw, field.FUEL.spark)
	await _step(150)
	var spread_n: int = field.burning.size()
	_check("fire spreads through straw", spread_n >= 4, spread_n)
	_check("nothing burns on water or over a hole", wet != Vector2.INF and not field.ignite_at(wet, 5.0), wet)
	for c in field.burning:
		field.burning[c].fuel = 0.01
	await _step(2)
	_check("burnt straw is scorched and won't burn again", field.scorched.has(field.cell_of(straw)) and not field.ignite_cell(field.cell_of(straw), 0.0, false), field.scorched.size())
	field.clear()
	p.global_position = Vector2(80, 80)

	# F4. Grease goes up all at once: WHOOMPH.
	var gr = load("res://scripts/Grease.gd").new()
	gr.position = dry
	scene.add_child(gr)
	await _step(1)
	field.touch(dry)
	_check("a spark in grease lights the whole slick", gr.burning and field.burning.size() >= 12, field.burning.size())
	field.clear()

	# F5. A fire pot splashes burning pitch, even on stone.
	var pot = load("res://scripts/Throwable.gd").new()
	pot.kind = "firepot"
	pot.stats = {"radius": 60.0}
	await _step(320)   # The grease burns away.
	field.clear()
	pot.setup(dry + Vector2(-200, 0), dry)
	scene.add_child(pot)
	await _step(40)
	_check("a fire pot bursts into a pool of fire", field.is_burning(dry) and field.burning.size() >= 8, field.burning.size())
	field.clear()

	# F6. Fire arrows: hold a bow or crossbow near a flame, or shoot through one.
	await _fresh()
	await _clear_guards()
	p = scene.get_node("Player")
	field = get_first_node_in_group("fire_field")
	p.give_weapon("crossbow")
	p.bolts = 6
	br = scene.get_node("Torches/BrazierMiddle")
	p.global_position = br.global_position + Vector2(-45, 0)
	await _step(2)
	_check("a crossbow near a brazier lights the bolt", p.arrow_lit > 0.0)
	p.global_position = br.global_position + Vector2(0, -200)
	g = _guard(p.global_position + Vector2(160, 0))
	g.set_physics_process(false)
	p.aim = Vector2.RIGHT
	p.primary_cd = 0.0
	p.use_primary()
	_check("firing uses up the flame", p.arrow_lit <= 0.0)
	await _step(12)
	_check("a fire bolt sets the guard alight", is_instance_valid(g) and g.burn_time > 0.0, deaths)
	if is_instance_valid(g):
		g.queue_free()
	await _step(70)
	field.clear()
	# Through the flame: the shot catches fire passing the brazier.
	p.global_position = br.global_position + Vector2(-170, 0)
	g = _guard(br.global_position + Vector2(120, 0))
	g.set_physics_process(false)
	await _step(2)
	_check("not lit when far from a flame", p.arrow_lit <= 0.0)
	p.aim = Vector2.RIGHT
	p.primary_cd = 0.0
	p.use_primary()
	await _step(20)
	_check("a bolt shot through a brazier catches and lights the guard", is_instance_valid(g) and g.burn_time > 0.0, deaths)
	_check("the brazier is still lit (player shots don't douse it in the brawler)", br.lit)
	if is_instance_valid(g):
		g.queue_free()

	# F7. Water puts a burning guard out.
	floor_node = get_first_node_in_group("floor")   # (The room was rebuilt since the start.)
	var puddle := Vector2.INF
	for x in range(0, 2200, 16):
		for y in range(0, 2000, 16):
			if puddle == Vector2.INF and floor_node.material_at(Vector2(x, y)) == "water" and not Fx_in_hazard(Vector2(x, y)):
				puddle = Vector2(x, y)
	g = _guard(puddle)
	g.set_physics_process(false)
	g.burn_time = 2.0
	g.set_physics_process(true)
	await _step(2)
	_check("water puts out a burning guard", g.burn_time <= 0.0, [puddle, g.burn_time])
	g.queue_free()

	# L1. A Rift coil charges the iron plating it stands on: a guard far off on it is shocked.
	await _fresh()
	await _clear_guards()
	p = scene.get_node("Player")
	floor_node = get_first_node_in_group("floor")
	var coils := get_nodes_in_group("rift_coil")
	_check("Rift coils are bolted to the Foundry iron", coils.size() >= 3 and floor_node.material_at(coils[0].global_position) == "iron")
	var coil = coils[0]
	var reg: Dictionary = floor_node.region(coil.global_position)
	var far := Vector2.INF
	for c in reg:
		var w: Vector2 = floor_node.cell_center(c)
		if w.distance_to(coil.global_position) > 280.0 and w.distance_to(coil.global_position) < 420.0 and not Fx_in_hazard(w) and floor_node.material_at(w + Vector2(8, 8)) == "iron" and floor_node.material_at(w - Vector2(8, 8)) == "iron":
			far = w
			break
	g = _guard(far)
	var g_stone = _guard(coil.global_position + Vector2(0, -170))
	p.global_position = Vector2(200, 1150)
	await _step(2)
	g.set_physics_process(false)
	g_stone.set_physics_process(false)
	var ghp: int = g.health
	var shp: int = g_stone.health
	p.global_position = coil.global_position + Vector2(-36, -24)
	p.aim = (coil.global_position - p.global_position).normalized()
	var php: int = p.health
	var on_iron: bool = floor_node.material_at(p.global_position) == "iron"
	p.charges = 1
	p.use_secondary()
	_check("kicking a coil overloads it: a moment's warning before it goes", coil.charged and coil.fuse > 0.0, coil.fuse)
	await _step(int(coil.FUSE * 60.0) + 10)   # (The kick's hit-stop holds the fuse up 4 or 5 frames.)
	_check("...then it discharges", not coil.charged)
	_check("lightning runs across the plating to a guard 300px away", g.health < ghp and g.state == g.State.STUNNED, [far, ghp, g.health, g.state])
	_check("a guard off the iron, out of reach, is untouched", g_stone.health == shp, [shp, g_stone.health])
	if on_iron:
		_check("standing on the same plates, it gets you too", p.health < php, [php, p.health])
	coil.kicked(Vector2.RIGHT)
	await _step(int(coil.FUSE * 60.0) + 4)
	_check("a spent coil does nothing until it's recharged", g.health == ghp - 1)
	coil.rearm()
	_check("between waves the coil is recharged", coil.charged)
	# Set it off from a distance: a sling stone, or a guard thrown into it.
	var stone: Node2D = load("res://scripts/Rock.gd").new()
	stone.setup(coil.global_position + Vector2(-90, -14), coil.global_position + Vector2(40, -14))
	scene.add_child(stone)
	await _step(12)
	_check("a stone thrown at a coil sets it off from a distance", coil.fuse > 0.0 or not coil.charged, coil.fuse)
	await _step(int(coil.FUSE * 60.0) + 4)
	coil.rearm()
	var flung = _guard(coil.global_position + Vector2(-70, 0))
	await _step(2)
	flung.thrown(Vector2.RIGHT * 700.0)
	await _step(20)
	_check("...and so does a man thrown into it", coil.fuse > 0.0 or not coil.charged, coil.fuse)
	await _step(int(coil.FUSE * 60.0) + 4)
	if is_instance_valid(flung):
		flung.queue_free()
	coil.rearm()

	# L2. Arcs leap far to armoured guards, but only short hops to ordinary ones.
	await _fresh()
	await _clear_guards()
	p = scene.get_node("Player")
	var o := _dry_spot(get_first_node_in_group("fire_field"), 170.0, 70.0)
	p.global_position = o + Vector2(0, 300)
	var a = _guard(o + Vector2(0, -20))
	var sb = load("res://scenes/Shieldbearer.tscn").instantiate()
	sb.position = o + Vector2(130, -20)
	scene.get_node("Enemies").add_child(sb)
	sb.start_hunting()
	var plain = _guard(o + Vector2(-130, -20))
	await _step(2)
	for e in [a, sb, plain]:
		e.set_physics_process(false)
	var hps := [a.health, sb.health, plain.health]
	var hit: Array = load("res://scripts/Lightning.gd").strike(scene, o)
	_check("the strike shocks the guard under it", hit.has(a) and a.health < hps[0], hps)
	_check("it arcs 130px to an armoured Shieldbearer, for double", hit.has(sb) and sb.health == hps[1] - 2, [hps[1], sb.health])
	_check("it doesn't jump 130px to an unarmoured guard", not hit.has(plain) and plain.health == hps[2])
	# Mid-roll you're off the ground.
	p.global_position = o + Vector2(0, 20)
	p.start_dodge(Vector2.DOWN)
	php = p.health
	load("res://scripts/Lightning.gd").strike(scene, o)
	_check("a roll dodges the lightning", p.health == php)
	for i in 200:
		if p.dodge_time <= 0.0:
			break
		await _step(1)
	p.invuln = 0.0
	p.global_position = o + Vector2(0, 20)
	php = p.health
	load("res://scripts/Lightning.gd").strike(scene, o)
	_check("standing in the strike, it hurts you", p.health == php - 1 and p.shocked > 0.0, [php, p.health])

	# L3. A Rift shard thrown into grease: lightning and a WHOOMPH.
	field = get_first_node_in_group("fire_field")
	gr = load("res://scripts/Grease.gd").new()
	p.global_position = o + Vector2(0, 300)
	gr.position = o
	scene.add_child(gr)
	var shard = load("res://scripts/Throwable.gd").new()
	shard.kind = "riftshard"
	shard.setup(o + Vector2(-100, 0), o)
	scene.add_child(shard)
	await _step(30)
	_check("a Rift shard's lightning sets grease alight", gr.burning and field.burning.size() > 5, field.burning.size())
	field.clear()

	# S1. Fire and shock kills pay x1.75, and racks sell the new throwables.
	_check("fire and shock kills pay x1.75", MainScript.CAUSE_MULT.get("fire") == 1.75 and MainScript.CAUSE_MULT.get("shock") == 1.75)
	var rack_items := []
	for r in MainScript.RACKS:
		rack_items.append(r[1])
	_check("racks sell fire pots and Rift shards", rack_items.has("firepot") and rack_items.has("riftshard"))

## Sandbox guards out of the way, for element tests.
func _clear_guards() -> void:
	for e in get_nodes_in_group("enemy"):
		e.remove_from_group("enemy")
		e.queue_free()
	await _step(1)

## A dry patch of bare floor: every cell within an `rx` x `ry` ellipse of it is bare
## (no straw, water, holes or walls), so fire only burns there if fuelled.
func _dry_spot(field: Node, rx: float = 100.0, ry: float = 100.0) -> Vector2:
	for y in range(48, 1980, 32):
		for x in range(48, 2160, 32):
			var c: Vector2 = field.center_of(field.cell_of(Vector2(x, y)))
			var ok := true
			for dx in range(-int(rx / 32.0) - 1, int(rx / 32.0) + 2):
				for dy in range(-int(ry / 32.0) - 1, int(ry / 32.0) + 2):
					var off := Vector2(dx, dy) * 32.0
					if (off.x * off.x) / (rx * rx) + (off.y * off.y) / (ry * ry) > 1.0:
						continue
					if field.kind_at(field.cell_of(c + off)) != "bare" or Fx_in_hazard(c + off + Vector2(10, 10)):
						ok = false
						break
				if not ok:
					break
			if ok:
				return c
	push_error("no dry spot")
	return Vector2(700, 1150)

## Guards and the elements: fire avoidance, steam, valves, the Furnace hand, the Rift-touched,
## and the crowd's demands.
func _elements2() -> void:
	await _fresh()
	await _clear_guards()
	var p = scene.get_node("Player")
	var field = get_first_node_in_group("fire_field")
	var floor_node = get_first_node_in_group("floor")
	var o := _dry_spot(field, 170.0, 110.0)

	# G1. Guards won't walk through fire to get at you.
	for dy in range(-3, 4):
		field.ignite_at(o + Vector2(0, dy * 32), 30.0)
	p.global_position = o + Vector2(90, 0)
	var g = _guard(o + Vector2(-90, 0))
	var burned := false
	for i in 150:
		await _step(1)
		p.global_position = o + Vector2(90, 0)
		p.invuln = 1.0
		if g.burn_time > 0.0:
			burned = true
	_check("a guard won't walk through a wall of fire to reach you", not burned and not g.is_dying(), g.global_position)
	g.queue_free()
	field.clear()

	# G2. A burning guard runs for water.
	var puddle: Vector2 = floor_node.nearest_water(Vector2(1000, 600), 2000.0)
	var start := puddle + Vector2(140, 0)
	if field.kind_at(field.cell_of(start)) != "bare":
		start = puddle + Vector2(-140, 0)
	g = _guard(start)
	g.max_health = 20
	g.health = 20
	p.global_position = start + Vector2(0, 300)
	await _step(2)
	g.ignite()
	var put_out := false
	for i in 190:   # Less than the time it takes to burn out by itself.
		await _step(1)
		if g.burn_time <= 0.0:
			put_out = true
			break
	_check("a burning guard runs to a puddle and puts himself out", put_out, [puddle, g.global_position, g.burn_time])
	g.queue_free()

	# S1. Fire meeting water makes steam; nobody sees into it or out of it.
	await _step(2)
	for c in get_nodes_in_group("steam"):
		c.queue_free()
	await _step(1)
	field.ignite_at(puddle, field.FUEL.coals)
	await _step(1)
	var clouds := get_nodes_in_group("steam")
	_check("coals in a puddle make a cloud of steam", clouds.size() >= 1)
	if clouds.size() >= 1:
		clouds[0].radius = 70.0
		clouds[0].feed(70.0)
		var cpos: Vector2 = clouds[0].global_position
		g = _guard(cpos + Vector2(10, 0))
		p.global_position = cpos + Vector2(140, 0)
		await _step(12)
		_check("a guard in steam is blind", not g._can_see_player())
		g.global_position = cpos + Vector2(-200, 0)
		p.global_position = cpos
		await _step(1)
		_check("and can't see you hiding in it", not g._can_see_player())
		g.queue_free()

	# S2. A kicked steam valve scalds and shoves whoever is in the jet.
	await _fresh()
	await _clear_guards()
	p = scene.get_node("Player")
	var valves := get_nodes_in_group("steam_valve")
	_check("steam valves are fitted to the Foundry pipes", valves.size() >= 3)
	var v = valves[0]
	g = _guard(v.global_position + v.vent * 80.0)
	g.set_physics_process(false)
	var ghp: int = g.health
	p.global_position = v.global_position + v.vent * 40.0 + v.vent.orthogonal() * 50.0
	p.aim = (v.global_position - p.global_position).normalized()
	await _step(2)
	p.charges = 1
	p.use_secondary()
	_check("kicking a valve opens the jet", v.jetting())
	g.set_physics_process(true)
	await _step(6)
	_check("the jet scalds and shoves a guard", g.health < ghp and g.state == g.State.KNOCKED or deaths.size() > 0, [ghp, g.health])
	var php: int = p.health
	p.global_position = v.global_position + v.vent * 60.0
	await _step(30)
	_check("the jet scalds you too", p.health < php, [php, p.health])
	for i in 200:
		if not v.jetting():
			break
		await _step(1)
	await _step(2)
	_check("when it stops it leaves a cloud of steam", get_nodes_in_group("steam").size() >= 1)
	_check("a spent valve is recharged between waves", not v.charged)
	v.rearm()

	# N1. The Furnace hand: fireproof, and his gust carries fire onto you.
	await _fresh()
	await _clear_guards()
	p = scene.get_node("Player")
	field = get_first_node_in_group("fire_field")
	o = _dry_spot(field, 170.0, 110.0)
	var fh = load("res://scenes/FurnaceHand.tscn").instantiate()
	fh.position = o + Vector2(-120, 0)
	scene.get_node("Enemies").add_child(fh)
	fh.start_hunting()
	await _step(2)
	fh.set_physics_process(false)
	field.ignite_at(fh.global_position, 5.0)
	field._expose()
	_check("the Furnace hand doesn't catch fire", fh.burn_time <= 0.0)
	field.clear()
	p.global_position = o + Vector2(20, 0)
	p.burn_time = 0.0
	p.arrow_lit = 5.0
	fh.gust(Vector2.RIGHT)
	_check("his gust shoves you and snuffs a lit arrow", p.hurt_velocity.x > 200.0 and p.arrow_lit <= 0.0, p.hurt_velocity)
	_check("with no fire about, the gust doesn't set you alight", p.burn_time <= 0.0)
	await _step(30)
	p.global_position = o + Vector2(20, 0)
	field.ignite_at(o + Vector2(-50, 0), 5.0)
	fh.gust(Vector2.RIGHT)
	_check("a gust through fire carries it onto you", p.burn_time > 0.0)
	_check("and spreads the fire downwind", field.is_burning(o + Vector2(-50, 0) + Vector2(64, 0)))
	p.burn_time = 0.0
	field.clear()
	fh.queue_free()

	# N2. The Rift-touched: lightning overcharges him; he discharges when he dies.
	var rt = load("res://scenes/RiftTouched.tscn").instantiate()
	rt.position = o
	scene.get_node("Enemies").add_child(rt)
	rt.start_hunting()
	var near = _guard(o + Vector2(36, 0))
	p.global_position = o + Vector2(0, 300)
	await _step(2)
	rt.set_physics_process(false)
	near.set_physics_process(false)
	var rhp: int = rt.health
	rt.shock(1.6, 2)
	_check("lightning overcharges a Rift-touched instead of hurting him", rt.health == rhp and rt.overcharge > 0.0)
	var nhp: int = near.health
	rt.take_damage(10, "blade", false)
	await _step(8)
	_check("when he dies he discharges into whoever is next to him", near.is_dying() or near.health < nhp, [nhp, near.health])

	# C1. The crowd's demand pays a bonus.
	await _fresh()
	scene.wave_break = 9999.0
	scene.wave = 3
	scene._new_challenge()
	_check("from wave 2 the crowd makes a demand", not scene.challenge.is_empty() and scene.challenge_text() != "")
	scene.challenge = MainScript.CHALLENGES[0].duplicate(true)
	scene.challenge.merge({"have": 0, "done": false, "failed": false, "reward": 190})
	var purse0: int = scene.purse
	scene._challenge_kill("fire")
	scene._challenge_kill("blade")
	_check("only the kills it asks for count", scene.challenge.have == 1)
	scene._challenge_kill("fire")
	_check("meeting the demand pays a bonus", scene.challenge.done and scene.purse == purse0 + 190, [scene.purse, purse0])

func Fx_in_hazard(pos: Vector2) -> bool:
	return load("res://scripts/Fx.gd").in_hazard(scene, pos)

## Sound: every sound the code asks for exists, and the main events actually make a noise.
func _sounds() -> void:
	const SfxScript = preload("res://scripts/Sfx.gd")
	var missing: Array = []
	var re := RegEx.new()
	re.compile("Sfx\\.(?:play|ui|loop|ambience)\\([^,\"\\n]*,\\s*\"([a-z_]+)\"")
	var vre := RegEx.new()
	vre.compile("_voice\\(\"([a-z]+)\"")
	var kinds := {}
	var dir := DirAccess.open("res://scripts")
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var text := FileAccess.get_file_as_string("res://scripts/" + f)
		for m in re.search_all(text):
			if not SfxScript.exists(m.get_string(1)) and not missing.has(m.get_string(1)):
				missing.append(m.get_string(1))
		for m in vre.search_all(text):
			kinds[m.get_string(1)] = true
	for kind in kinds.keys() + ["hurt", "die", "fall"]:
		for v in ["guard", "brute", "hound"]:
			var s: String = v + "_" + kind
			s = EnemyScript.VOICE_ALIAS.get(s, s)
			if not SfxScript.exists(s) and not missing.has(s):
				missing.append(s)
	_check("every sound the game plays exists", missing.is_empty(), missing)

	await _fresh()
	await _clear_guards()
	var p = scene.get_node("Player")
	var bus := AudioServer.get_bus_index("SFX")
	_check("the SFX bus has the room's echo", bus != -1 and AudioServer.get_bus_effect(bus, 0) is AudioEffectReverb, bus)

	# A kick at a valve: the valve clanks and the jet roars.
	var v = get_nodes_in_group("steam_valve")[0]
	var before := _players_with("steam_jet")
	v.kicked(Vector2.DOWN, p)
	await _step(1)
	_check("a steam jet is heard", _players_with("steam_jet") > before)

	# Lightning cracks.
	var Lightning = load("res://scripts/Lightning.gd")
	Lightning.strike(scene, p.global_position + Vector2(400, 0))
	await _step(1)
	_check("lightning is heard", _players_with("lightning") > 0)

	# A charged coil hums, and stops when it's spent.
	var coil = get_nodes_in_group("rift_coil")[0]
	await _step(2)
	var hum: AudioStreamPlayer2D = coil._hum
	var looped: bool = hum != null and hum.stream is AudioStreamWAV and hum.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
	var humming: bool = hum != null and hum.playing
	coil.kicked(Vector2.DOWN, p)
	await _step(int(coil.FUSE * 60.0) + 10)   # (The kick's hit-stop costs a few frames.)
	await process_frame
	_check("a charged coil hums on a loop and goes quiet once spent", looped and humming and not coil.humming, [looped, humming])

	# A fire roars, louder the bigger it is.
	var field = get_first_node_in_group("fire_field")
	field.clear()
	field.ignite_at(_dry_spot(field, 40.0, 40.0), 30.0)
	await _step(3)
	var roaring := 0
	for r in field._roars:
		if r != null and r.playing:
			roaring += 1
	_check("burning ground roars", roaring == 1, roaring)
	field.clear()
	await _step(3)

	# A pile-up of the same sound in one instant is thinned out.
	var n0 := _players_with("bong")
	for i in 8:
		SfxScript.play(p, "bong")
	await _step(1)
	_check("the same sound can't stack up endlessly", _players_with("bong") - n0 <= SfxScript.THROTTLE_COUNT, _players_with("bong") - n0)

	# Guards: a hurt grunt on a hit, a death cry when they go.
	var g = _guard(p.global_position + Vector2(200, 0))
	g.max_health = 5
	g.health = 5
	await _step(1)
	var hurt_before := _players_with("guard_hurt")
	g.take_damage(1, "blade", false)
	await _step(1)
	_check("a guard grunts when hit", _players_with("guard_hurt") > hurt_before)
	g.take_damage(10, "blade", false)
	await _step(1)
	_check("a guard cries out when he dies", _players_with("guard_die") > 0)

## How many sound players in the scene are playing `sound`.
func _players_with(sound: String) -> int:
	var SfxScript = load("res://scripts/Sfx.gd")
	var want: AudioStream = SfxScript.stream(sound)
	var n := 0
	for c in scene.find_children("*", "AudioStreamPlayer2D", true, false) + scene.find_children("*", "AudioStreamPlayer", true, false):
		if c.stream == want and c.playing:
			n += 1
	return n

## A fresh Pit Fights (combat) room.
func _combat_scene() -> void:
	if scene != null:
		scene.queue_free()
		await process_frame
	scene = load("res://scenes/Main.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var p = scene.get_node("Player")
	p.mouse_aim = false
	await _step(2)

## Saved best score, gamepad, the debug panel, the first waves' tips.
func _quickwins() -> void:
	# Q1. The best score is kept on disk.
	SaveData.wipe()
	var first := SaveData.record_run(1200, 5)
	var worse := SaveData.record_run(300, 2)
	SaveData.use_file(SaveData.path)   # Forget what's loaded: read it back from disk.
	_check("the best score and wave are saved and read back", first and not worse and SaveData.best_score() == 1200 and SaveData.best_wave() == 5 and SaveData.value("runs", 0) == 2,
		[SaveData.best_score(), SaveData.best_wave(), SaveData.value("runs", 0)])
	# A save from before the rebalance: its inflated best is kept aside, and the best starts again.
	var old_cfg := ConfigFile.new()
	old_cfg.set_value("run", "best_score", 759080)
	old_cfg.set_value("run", "best_wave", 20)
	old_cfg.set_value("run", "runs", 3)
	old_cfg.save(SaveData.path)
	SaveData.use_file(SaveData.path)
	_check("an old save's inflated best score is set aside, not compared", SaveData.best_score() == 0 and SaveData.value("legacy_best", 0) == 759080 and SaveData.value("runs", 0) == 3,
		[SaveData.best_score(), SaveData.value("legacy_best", 0)])
	SaveData.wipe()

	# Q2. Every main action has a gamepad button or stick.
	var unbound: Array = []
	for act in ["move_up", "move_down", "move_left", "move_right", "aim_up", "aim_down", "aim_left", "aim_right",
			"primary", "secondary", "dodge", "interact", "menu", "ready", "trees", "weapon_next", "weapon_prev", "grab"]:
		var pad: bool = not (load("res://scripts/Pad.gd").trigger_binds.get(act, []) as Array).is_empty()   # (Triggers: Pad.gd.)
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				pad = true
		if not pad:
			unbound.append(act)
	_check("every action can be done on a gamepad", unbound.is_empty(), unbound)

	await _combat_scene()
	var p = scene.get_node("Player")
	var panel = scene.debug_panel

	# Q3. The tips for wave 1 show (fresh save), in the right buttons.
	await _step(150)
	_check("wave 1 shows a tip about kicking", scene.wave == 1 and scene.hud.hint.contains("KICK") and scene.hud.hint.contains("RMB") and scene.hud.hint_pad.contains("LT"),
		[scene.wave, scene.hud.hint])

	# Q4. Debug panel: start any wave, spawn, give, points, god mode.
	panel.start_wave(6)
	await _step(2)
	var n_enemies := get_nodes_in_group("enemy").size()
	_check("the debug panel starts wave 6", scene.wave == 6 and n_enemies > 0 and scene.wave_alive == n_enemies + scene.reserve.size(), [scene.wave, n_enemies, scene.reserve.size(), scene.wave_alive])
	var alive0: int = scene.wave_alive
	var h = panel.spawn("res://scenes/Hound.tscn")
	await _step(1)
	_check("the debug panel spawns a hunting hound", is_instance_valid(h) and h.hunting and scene.wave_alive == alive0 + 1)
	panel.give_all()
	panel.add_points(500)
	var purse0: int = scene.purse
	_check("the debug panel gives the best weapon of each class, every throwable, and points", p.owns("sword") and p.owns("maul") and p.owns("crossbow") and p.items.get("firepot", 0) > 0 and purse0 >= 500, [p.owned, purse0])
	p.god = true
	var hp0: int = p.health
	p.invuln = 0.0
	p.take_damage(3, p.global_position + Vector2(20, 0))
	p._hurt(2, "BURNING")
	_check("god mode: nothing hurts", p.health == hp0 and not p.is_dead, p.health)
	p.god = false
	_check("reaching wave 4 ends the tips for good", not scene.tips and SaveData.value("tips_done", false))
	panel.clear_wave()
	await _step(3)

	# Q5. Gamepad: the right stick aims, with a little assist onto a guard nearly in line.
	panel.start_wave(1)
	for e in get_nodes_in_group("enemy"):
		e.queue_free()
	await _step(2)
	PlayerScript.using_pad = true
	Input.action_press("aim_right", 1.0)
	await _step(2)
	var straight: Vector2 = p.aim
	var g = _guard(p.global_position + Vector2(250, 0).rotated(deg_to_rad(14)))
	g.set_physics_process(false)
	await _step(2)
	var bent: Vector2 = p.aim
	Input.action_release("aim_right")
	_check("the right stick aims", straight.x > 0.97, straight)
	_check("aim assist bends a near-miss onto the guard", rad_to_deg(bent.angle()) > 8.0 and rad_to_deg(bent.angle()) <= 14.5, rad_to_deg(bent.angle()))
	g.queue_free()
	# LB / RB switch weapons.
	var w0: String = p.weapon
	Input.action_press("weapon_next")
	await _step(1)
	Input.action_release("weapon_next")
	await _step(1)
	_check("RB switches weapon", p.weapon != w0, [w0, p.weapon])
	PlayerScript.using_pad = false

	# Q6. Dying writes the run to the save, and a new best is announced.
	scene.score = 4321
	p.god = false
	p.invuln = 0.0
	p.health = 1
	p.take_damage(5, p.global_position + Vector2(20, 0))
	await _step(2)
	var rs_best: Node = null
	var tb := Time.get_ticks_msec()
	while Time.get_ticks_msec() - tb < 4000 and rs_best == null:
		await process_frame
		rs_best = get_first_node_in_group("run_summary")
	_check("a new best score is saved and shown on the run's tally", SaveData.best_score() == 4321 and rs_best != null and rs_best.new_best, [SaveData.best_score(), rs_best])
	if rs_best != null:
		rs_best.queue_free()
	await process_frame
	# A new room remembers it, and no more tips.
	await _combat_scene()
	await _step(150)
	_check("a new room knows the best score and skips the tips", scene.best_score == 4321 and scene.hud.hint == "", [scene.best_score, scene.hud.hint])

# --- Bosses ------------------------------------------------------------------------------------

## A boss built straight from its script, already hunting, at `pos`.
func _boss(script_path: String, pos: Vector2) -> Node:
	var b: Node = load(script_path).new()
	b.position = pos
	scene.get_node("Enemies").add_child(b)
	b.died.connect(func(en, cause): deaths[str(en.get_instance_id())] = cause)
	b.start_hunting()
	return b

func _free_enemies() -> void:
	for e in get_nodes_in_group("enemy"):
		e.remove_from_group("enemy")
		e.remove_from_group("pushable")
		e.remove_from_group("boss")
		e.remove_from_group("minion")
		e.queue_free()
	# A boss's fall slows time for a moment: don't let it run into the next check.
	scene._slow_until_ms = 0
	Engine.time_scale = 1.0
	await _step(2)

## The run's shape, and each boss's signature mechanics.
func _bosses() -> void:
	# B1. Bosses every fifth wave, the Pit Master last.
	await _combat_scene()
	var p = scene.get_node("Player")
	var shape := []
	for n in [5, 10, 15, 20]:
		shape.append(scene._wave_roster(n)[0] == scene.BOSS_WAVES[n])
	var plain := true
	for n in [1, 4, 6, 9, 11, 19]:
		for r in scene._wave_roster(n):
			if r is GDScript:
				plain = false
	_check("bosses come at waves 5, 10, 15 and 20, and only then", shape == [true, true, true, true] and plain, shape)

	# B2. Wave 5: the Gaolwarden walks in with an escort, announced, with a bar on the HUD.
	scene.debug_panel.start_wave(5)
	await _step(2)
	var w = get_first_node_in_group("boss")
	_check("wave 5 brings the Gaolwarden, announced by name", w != null and w.boss_name == "THE GAOLWARDEN" and scene.hud.card_name == "THE GAOLWARDEN" and scene.wave_alive == 3,
		[w, scene.hud.card_name, scene.wave_alive])
	_check("a boss has no health pips but a bar", not w.show_pips and is_equal_approx(w.bar_ratio(), 1.0))

	# B3. He won't be kicked about... until he's staggered.
	await _free_enemies()
	p.god = true
	p.global_position = Vector2(200, 300)
	w = _boss("res://scripts/Gaolwarden.gd", Vector2(330, 560))
	await _step(3)
	var hp0: int = w.health
	w.apply_knockback(Vector2(0, 600), 0.35)
	await _step(1)
	_check("a boss braces against a kick", w.state != w.State.KNOCKED)
	w.take_damage(4, "blade", true)
	_check("no sneak kills on a boss", w.health == hp0 - 4 and not w.is_dying(), w.health)

	# B4. Staggered and kicked into the cell pit: a third of his health, then he climbs out.
	w.health = w.max_health
	w.stagger(3.0)
	await _step(1)
	w.apply_knockback(Vector2(0, 950), 0.35)
	var fell := false
	for i in 60:
		await physics_frame
		if w.move == "climb":
			fell = true
			break
	_check("a staggered boss can be kicked into a pit", fell and w.health == w.max_health - ceili(w.max_health * w.fall_share), [fell, w.health])
	await _step(150)
	_check("...and climbs back out at the rim, winded", w.move == "" and not w.invulnerable and not Fx_in_hazard(w.global_position) and w.state == w.State.STUNNED and w.modulate.a > 0.9,
		[w.move, w.global_position, w.state])

	# B5. The lasso: caught, then a dodge tears free and leaves him off balance.
	w.health = w.max_health
	w._wake_alert()
	w.global_position = Vector2(560, 760)
	p.global_position = Vector2(800, 780)
	w.set_physics_process(true)
	w.move = "lasso"
	w._launch("lasso")
	var caught := false
	for i in 40:
		await physics_frame
		if w.move == "reel":
			caught = true
			break
	_check("the lasso catches you", caught and p.hooked_by == w)
	p.start_dodge(Vector2.RIGHT)
	await _step(2)
	_check("a dodge breaks the lasso and staggers him", p.hooked_by == null and w.state == w.State.STUNNED and w.move == "", [w.state, w.move])

	# B6. Caught and not dodging: flung at the nearest pit.
	await _step(int(2.0 * 60))
	w._wake_alert()
	p.god = false
	p.health = p.max_health
	p.invuln = 0.0
	w.global_position = Vector2(300, 330)
	p.global_position = Vector2(300, 560)
	await _step(2)
	w.move = "lasso"
	w._launch("lasso")
	var hp_p: int = p.health
	var thrown := false
	for i in 120:
		await physics_frame
		if p.health < hp_p:
			thrown = true
			break
	_check("not dodging the reel: thrown into the pit", thrown and p.health == hp_p - p.PIT_FALL_DAMAGE, [p.health, hp_p])
	p.god = true

	# B7. Manacles: no dodging for a while.
	p.god = false
	w._manacle_hit(p)
	p.dodge_cd = 0.0
	Input.action_press("dodge")
	await _step(1)
	Input.action_release("dodge")
	_check("manacled: you can't dodge", p.manacled > 0.0 and p.dodge_time <= 0.0, [p.manacled, p.dodge_time])
	p.manacled = 0.0
	p.god = true

	# B8. Worn down, he opens the cells: prisoners who attack whoever's nearest.
	scene.wave_alive = 1
	w.died.connect(scene._on_enemy_died)
	w.global_position = Vector2(560, 760)
	p.global_position = Vector2(900, 160)
	w._wake_alert()
	w.take_damage(int(w.max_health * 0.35), "blade", false)
	var prisoners := 0
	for i in 120:
		await physics_frame
		prisoners = get_nodes_in_group("prisoner").size()
		if prisoners > 0:
			break
	_check("at 70% the Gaolwarden lets two prisoners out", prisoners == 2 and scene.wave_alive == 3, [prisoners, scene.wave_alive])
	var pr = get_nodes_in_group("prisoner")[0]
	pr.global_position = w.global_position + Vector2(40, 0)
	pr._pick_foe()
	_check("a prisoner goes for the nearest body, the Warden included", pr.foe == w, pr.foe)

	# B9. The Warden falls: his prisoners flee, the wave's over, and the bounty is paid.
	var score0: int = scene.score
	w.take_damage(999, "blade", false)
	await _step(3)
	_check("the Warden's death scatters the prisoners and ends the wave", w.is_dying() and get_nodes_in_group("prisoner").filter(func(x): return not x.is_dying()).is_empty() and scene.wave_alive == 0,
		[scene.wave_alive])
	_check("a boss pays its flat bounty", w.bounty == 400 and scene.score - score0 >= w.bounty and scene.score - score0 < w.bounty * 2, scene.score - score0)
	# The shop opens after the wave (once the slow-motion of his fall has played out): close it.
	for i in 3000:
		await physics_frame
		if scene.drafting:
			break
	await _free_enemies()
	paused = false
	var UpgradeTreeScript = load("res://scripts/UpgradeTree.gd")
	for c in scene.get_children():
		if c.get_script() == UpgradeTreeScript:
			c.queue_free()
	scene.drafting = false

	# B10. The Sluice Mother floods the floor: water underfoot, no fire, lightning carries.
	var floor_node = get_first_node_in_group("floor")
	var field = get_first_node_in_group("fire_field")
	var spot := Vector2(900, 520)
	var before: String = floor_node.material_at(spot)
	var sm = _boss("res://scripts/SluiceMother.gd", Vector2(980, 855))
	sm.set_physics_process(false)
	sm._flood(0)
	await _step(2)
	_check("the flood turns the floor to water", before != "water" and floor_node.material_at(spot) == "water", [before, floor_node.material_at(spot)])
	_check("nothing burns on flooded floor", not field.ignite_at(spot, field.FUEL.pitch))
	var g = _guard(Vector2(1320, 500))
	g.set_physics_process(false)
	var Lightning = load("res://scripts/Lightning.gd")
	var hit: Array = Lightning.strike(scene, spot)
	_check("lightning runs through the flood", hit.has(g), hit.size())
	g.queue_free()

	# B11. Wet, she takes lightning five times over.
	sm.global_position = Vector2(900, 560)
	sm.state = sm.State.ALERT   # (The strike above stunned her too.)
	sm.health = sm.max_health
	var hp1: int = sm.health
	sm.shock(1.0, 2)
	_check("lightning hurts her five times over in the water", hp1 - sm.health == 10, hp1 - sm.health)
	_check("fire just hisses off her", (func(): sm.ignite(); return sm.burn_time <= 0.0).call())

	# B12. The dive: out of reach, under the water, then bursting up under you.
	sm.state = sm.State.ALERT
	sm.set_physics_process(true)
	p.god = false
	p.health = p.max_health
	p.invuln = 0.0
	p.global_position = Vector2(1000, 520)
	sm.global_position = Vector2(880, 560)
	await _step(2)
	sm._dive_now()
	var hp2: int = sm.health
	sm.take_damage(5, "blade", false)
	_check("diving: blows can't reach her", sm.health == hp2 and sm.invulnerable)
	var hp_p2: int = p.health
	var burst := false
	for i in 300:
		await physics_frame
		if sm.move == "":
			burst = true
			break
	_check("she surfaces under you and the burst hurts", burst and p.health == hp_p2 - 2 and not sm.invulnerable, [burst, p.health, hp_p2, sm.global_position])
	# Lightning drags her up.
	p.invuln = 0.0
	p.god = true
	sm._dive_now()
	await _step(5)
	sm.shock(1.6, 2)
	_check("lightning drags her up out of the water, stunned", sm.move == "" and not sm.invulnerable and sm.state == sm.State.STUNNED, [sm.move, sm.state])

	# B13. The harpoon hauls you in; a dodge cuts the line.
	sm._wake_alert()
	p.global_position = sm.global_position + Vector2(260, 0)
	sm.move = "harpoon_out"
	sm._set_state(sm.State.CHARGE)
	sm._harpooned(p)
	var d0: float = p.global_position.distance_to(sm.global_position)
	await _step(20)
	var d1: float = p.global_position.distance_to(sm.global_position)
	_check("the harpoon hauls you in", d1 < d0 - 30.0 and p.hooked_by == sm, [d0, d1])
	p.start_dodge(Vector2.UP)
	await _step(2)
	_check("a dodge cuts the line", p.hooked_by == null and sm.state == sm.State.STUNNED)

	# B14. Her death drains the floods.
	sm.take_damage(999, "blade", false)
	await _step(2)
	_check("when she dies the floods drain", floor_node.material_at(spot) == before and floor_node.flood_rects.is_empty(), floor_node.material_at(spot))
	await _free_enemies()

	# B15. The Forgemaster: armour, fire, and quenching.
	var fm = _boss("res://scripts/Forgemaster.gd", Vector2(1250, 1540))
	fm.set_physics_process(false)
	await _step(1)
	var hp3: int = fm.health
	fm.take_damage(4, "blade", false)
	_check("his hot armour lets through a quarter", hp3 - fm.health == 1, hp3 - fm.health)
	fm.ignite()
	_check("fire means nothing to him", fm.burn_time <= 0.0 and fm.damage_mult("fire") == 0.0)
	fm.set_physics_process(true)
	field.steam_at(fm.global_position, 50.0)
	await _step(10)
	_check("steam quenches him: brittle", fm.brittle > 0.0 and fm.status_text().begins_with("BRITTLE"), fm.brittle)
	hp3 = fm.health
	fm.take_damage(2, "blade", false)
	_check("brittle, every blow does triple", hp3 - fm.health == 6, hp3 - fm.health)
	var pos0: Vector2 = fm.global_position
	fm.apply_knockback(Vector2(-560, 0), 0.35)
	await _step(15)
	_check("brittle, a kick moves him", fm.global_position.distance_to(pos0) > 40.0, fm.global_position.distance_to(pos0))
	for s in get_nodes_in_group("steam"):
		s.queue_free()
	fm.brittle = 0.0
	await _step(70)

	# B16. The hammer quake knocks braziers over. Slag runs towards you.
	var brazier: Node = null
	for t in get_nodes_in_group("torch"):
		if t.brazier and not t.tipped:
			brazier = t
			break
	fm.global_position = brazier.global_position + Vector2(0, 160)
	fm._quake()
	_check("the hammer quake knocks nearby braziers over", brazier.tipped)
	field.clear()
	fm.global_position = Vector2(1250, 1540)
	p.global_position = Vector2(900, 1540)
	fm._wake_alert()
	await _step(70)
	fm.move = "slag"
	fm._launch("slag")
	await _step(40)
	var slag := 0
	for c in field.burning.keys():
		var cp: Vector2 = field.center_of(c)
		if cp.x < fm.global_position.x and cp.x > p.global_position.x and absf(cp.y - 1540.0) < 60.0:
			slag += 1
	_check("slag runs along the floor towards you", slag >= 6, slag)
	field.clear()
	await _free_enemies()

	# B17. The Pit Master: poise, not health. Break it and he's staggered.
	var pm = _boss("res://scripts/PitMaster.gd", Vector2(700, 560))
	pm.set_physics_process(false)
	await _step(1)
	pm.take_damage(3, "blade", false)
	_check("blows break the Pit Master's poise, not his health", pm.health == pm.max_health and pm.poise < pm.POISE_MAX, [pm.health, pm.poise])
	for i in 4:
		pm.take_damage(3, "blade", false)
	_check("poise broken: he's staggered", pm.state == pm.State.STUNNED and pm.bar_ratio() == 0.0, pm.state)

	# B18. Each fall into the Drop starts the next act; the third ends the run in victory.
	pm.set_physics_process(true)
	scene.wave = 20
	scene.wave_alive = 1
	pm.died.connect(scene._on_enemy_died)
	var acts := []
	for k in 3:
		pm.global_position = Vector2(700, 200)   # North of the chasm.
		if pm.state != pm.State.STUNNED:
			pm.stagger(3.0)
		await _step(1)
		pm.apply_knockback(Vector2(0, 900), 0.35)
		for i in 60:
			await physics_frame
			if pm.move == "climb" or pm.is_dying():
				break
		if pm.is_dying():
			break
		await _step(140)
		acts.append(pm.act)
		if k == 0:
			_check("Act II greases the floor", not get_nodes_in_group("grease").is_empty())
	await _step(3)
	_check("each fall starts the next act", acts == [2, 3], acts)
	_check("the third fall ends him, and the run is won", pm.is_dying() and scene.won and SaveData.victories() == 1,
		[pm.is_dying(), scene.won, scene.hud.message])
	p.god = false
	await _free_enemies()

	# B19. Every boss has its voice.
	var SfxScript = load("res://scripts/Sfx.gd")
	var mute := []
	for v in ["warden", "sluice", "forge", "pitmaster"]:
		for k in ["shout", "hurt", "die"]:
			if not SfxScript.exists(v + "_" + k):
				mute.append(v + "_" + k)
	_check("every boss has a voice", mute.is_empty(), mute)

# --- The floors -----------------------------------------------------------------------------

func _floor_scene() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)   # The nav grid builds itself a couple of frames in.

## Sends `e` sliding off along `dir` as if kicked hard.
func _shove(e: Node, dir: Vector2, speed: float = 700.0) -> void:
	e.apply_knockback(dir * speed, 1.0, true)

func _floors() -> void:
	# F1. A run starts on floor 1 standing in the cage, and the test room's map is gone.
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var lv = scene.level
	_check("a run starts on floor 1, the Holding Cells, standing in its cage",
		lv != null and lv.id == "prison" and scene.floor_index == 0 and lv.cage().has_player(p),
		[lv.id if lv != null else null, p.global_position])
	_check("only the floor's own map is loaded", scene.get_node_or_null("Walls") == null and get_nodes_in_group("floor").size() == 1
		and get_nodes_in_group("level").size() == 1 and get_nodes_in_group("rack").size() >= 15, get_nodes_in_group("rack").size())
	var decor := get_nodes_in_group("decor")
	var solid_decor := 0
	var unknown := []
	for d in decor:
		if d.info().is_empty():
			unknown.append(d.kind)
		if d.info().get("solid", null) is Array:
			solid_decor += 1
	_check("the floor is furnished: beds, tables, hangings, rugs, some of them solid low cover", decor.size() >= 60 and solid_decor >= 10 and unknown.is_empty(), [decor.size(), solid_decor, unknown])
	var bed: Node2D = null
	for d in decor:
		if d.kind == "straw_bed":
			bed = d
			break
	var q := PhysicsPointQueryParameters2D.new()
	q.position = bed.global_position + Vector2(0, -8)
	q.collision_mask = 64
	_check("a straw bed is low cover you walk round", not lv.get_world_2d().direct_space_state.intersect_point(q).is_empty())
	var field = get_first_node_in_group("fire_field")
	var bed_spot: Vector2 = bed.global_position + Vector2(0, -12)
	_check("straw bedding is fuel for a fire you start", field.kind_at(field.cell_of(bed_spot)) == "straw", field.kind_at(field.cell_of(bed_spot)))
	# The ground going from under you: a crumbling rim bites into the floor you're standing on.
	var chasm: Node2D = null
	for h in get_nodes_in_group("hazard"):
		if h.crumbles and h.global_position.distance_to(lv.world(Vector2(1620, 1780))) < 40.0:
			chasm = h
	p.god = false
	p.health = p.max_health
	p.invuln = 0.0
	var edge: Vector2 = lv.world(Vector2(1500, 1780))
	while Fx.hazard_at(p, edge) != "":
		edge.y -= 2.0
	p.global_position = edge + Vector2(0, -14)
	await _step(4)
	var before_hp: int = p.health
	var fell := false
	for k in 6:
		chasm.try_crumble(p.global_position, 12.0)
		await _step(4)
		if p.health < before_hp:
			fell = true
			break
	await _step(2)
	_check("when the rim crumbles under you, you fall and come back on firm ground",
		fell and Fx.hazard_at(p, p.global_position) == "", [fell, p.health, lv.to_local(p.global_position)])
	p.god = true
	var map := []
	for n in [1, 5, 6, 10, 11, 15, 16, 20, 25]:
		map.append(MainScript.floor_for_wave(n))
	_check("five waves a floor, the boss last on each", map == [0, 0, 1, 1, 2, 2, 3, 3, 3], map)
	_check("the floor's material map is read (timber in the barracks)", Fx.floor_at(scene, Vector2(1300, 1250)).material_at(Vector2(1300, 1250)) == "wood")

	# F2. The Gaolwarden holds the Judgement Hall; his cells are the floor's cells, and their doors open.
	scene.debug_start_wave(5)
	await _step(2)
	var w = get_first_node_in_group("boss")
	_check("the Gaolwarden comes in on this floor's ground", w != null and w.arena_spot.distance_to(lv.world(lv.boss_spot)) < 1.0,
		[w.arena_spot if w != null else null])
	var doors := get_nodes_in_group("cell_door")
	w.global_position = Vector2(400, 400)
	w._open_cells(3)
	await _step(4)
	var near := 0
	for pr in get_nodes_in_group("prisoner"):
		for c in lv.cells:
			if pr.global_position.distance_to(lv.world(c)) < 140.0:
				near += 1
				break
	_check("his cells are the cell rows: the bars swing open and prisoners pour out", doors.size() >= 10 and doors.all(func(d): return d.door_open) and near == 3,
		[doors.size(), near])

	# F3. A floor's boss down: no free heal, and after the shop the cage comes down for you.
	p.god = false
	p.invuln = 1e6
	p.health = 2
	p.health_changed.emit(p.health, p.max_health)
	for e in get_nodes_in_group("enemy"):
		if e != w and not e.is_in_group("minion"):
			e.take_damage(99, "blade", false)
	await _step(5)
	w._die("blade")
	for i in 3000:
		await physics_frame
		if scene.drafting:
			break
	await _free_enemies()
	_check("a floor's boss down: your wounds stay, and the cage is due", scene.cage_due and p.health == 2, [scene.cage_due, p.health])
	for c in scene.get_children():
		if c.has_signal("bought"):
			c.finish()
	await _step(3)
	var cage = lv.cage()
	_check("leaving the shop calls the cage down, and no wave starts", (cage.mode == cage.Mode.LOWERING or cage.waiting()) and scene.wave_alive == 0, cage.mode)
	await _step(200)
	scene.wave_break = 0.0
	await _step(20)
	_check("the next wave waits for you to ride the cage", scene.wave == 5 and scene.wave_alive == 0 and cage.waiting(), [scene.wave, cage.mode])

	# F4. Step in, press F: down you go. Everything comes with you.
	p.give_weapon("maul")
	var weapons_before: Array = p.hotbar.duplicate() if "hotbar" in p else []
	p.global_position = lv.world(lv.start)
	await _step(2)
	Input.action_press("interact")
	await _step(2)
	Input.action_release("interact")
	_check("in the cage, F starts the ride down", scene.descending and paused, [scene.descending, paused])
	var t0 := Time.get_ticks_msec()
	while scene.descending and Time.get_ticks_msec() - t0 < 15000:   # The ride takes a few real seconds.
		await process_frame
	scene.wave_break = 1e9
	await _step(4)
	lv = scene.level
	_check("you arrive on floor 2, the Weeping Cistern, in its cage", lv.id == "cistern" and scene.floor_index == 1 and lv.cage().has_player(p) and not paused,
		[lv.id, p.global_position, paused])
	_check("your wounds and your weapons come down with you", p.health == 2 and p.owns("maul") and (weapons_before.is_empty() or p.hotbar == weapons_before),
		[p.health, p.owns("maul")])
	_check("the floor above is gone", get_nodes_in_group("level").size() == 1 and get_nodes_in_group("floor").size() == 1 and get_nodes_in_group("cell_door").is_empty())
	scene.wave_break = 1e9

	# F5. Rotten planks give way under a heavy body; boards are relaid between waves.
	var plank = get_nodes_in_group("plank")[0]
	var gaoler: Node = load("res://scenes/Gaoler.tscn").instantiate()
	gaoler.position = plank.global_position
	scene.get_node("Enemies").add_child(gaoler)
	var gd := []
	gaoler.died.connect(func(_e, cause): gd.append(cause))
	gaoler.set_physics_process(false)
	await _step(80)
	_check("a rotten catwalk gives way under a Gaoler, and he drowns", plank.broken and gd == ["water"], [plank.broken, gd])
	plank.rearm()
	await _step(4)
	var g2 = _guard(plank.global_position + Vector2(0, -100))
	g2.set_physics_process(false)
	await _step(60)
	_check("new boards between waves, and a light guard can stand on them", not plank.broken and not g2.is_dying(), plank.broken)
	await _free_enemies()

	# F6. Kick a sluice: the surge sweeps whoever's in its channel into the reservoir.
	var sluice = get_nodes_in_group("sluice")[0]
	var ch: Rect2 = sluice.world_channel()
	var g3 = _guard(ch.position + Vector2(ch.size.x * 0.5, 90.0))   # just below the gate
	await _step(2)
	sluice.kicked(Vector2.DOWN)
	var flooded: bool = Fx.floor_at(scene, ch.get_center()).material_at(ch.get_center()) == "water"
	for i in 240:
		await physics_frame
		if g3.is_dying():
			break
	_check("a sluice floods its channel and washes a guard into the water", flooded and deaths.get(g3.name) == "water", [flooded, deaths.get(g3.name)])
	_check("an opened sluice is spent until the next wave", not sluice.kicked(Vector2.DOWN))
	await _free_enemies()
	# F6b. Walk up to a charged gate: it shows how to work it, and kicking its wheel opens it.
	await _step(int(sluice.FLOOD_TIME * 60.0) + 10)
	sluice.rearm()
	var wheel: Vector2 = sluice.global_position + sluice.wheel_pos()
	var side: Vector2 = (wheel - sluice.global_position).normalized()
	p.global_position = wheel + side * 40.0 + sluice.flow * 20.0
	p.aim = (wheel - p.global_position).normalized()
	await _step(30)
	_check("near a charged sluice, the wheel lights up with a kick prompt", sluice._hint > 0.9, sluice._hint)
	p.charges = maxi(p.charges, 1)
	p._shove()
	_check("kicking the sluice's wheel opens the gate", not sluice.charged)
	await _step(int(sluice.FLOOD_TIME * 60.0) + 10)

	# F7. Floor 3: knock a guard into a casting mould and he burns; carts run people down; tanks quench.
	scene._load_floor(2)
	await _step(6)
	lv = scene.level
	_check("the debug loader puts you on the Cinder Foundry", lv.id == "foundry")
	var mould: Node = null
	for h in get_nodes_in_group("hazard"):
		if h.kill_cause() == "fire":
			mould = h
			break
	var g4 = _guard(mould.global_position + Vector2(0, -mould.size.y * 0.5 - 30.0))
	await _step(2)
	_shove(g4, Vector2.DOWN, 500.0)
	for i in 120:
		await physics_frame
		if g4.is_dying():
			break
	_check("a guard knocked into molten iron dies by fire", deaths.get(g4.name) == "fire", deaths.get(g4.name))

	var cart = get_nodes_in_group("ore_cart")[1]
	var ends: Array = cart.rail_world()
	var dir: Vector2 = (ends[1] - ends[0]).normalized()
	var g5 = _guard(cart.global_position - dir * 160.0)
	g5.set_physics_process(false)
	await _step(2)
	cart.kicked(-dir)
	for i in 120:
		await physics_frame
		if g5.is_dying() or g5.health < g5.max_health:
			break
	_check("a kicked ore cart runs a guard down", g5.health < g5.max_health or deaths.get(g5.name) == "crush", [g5.health, deaths.get(g5.name)])
	await _step(200)
	_check("a cart only rolls along its rail", absf((cart.global_position - ends[0]).cross(dir)) < 1.0)
	await _free_enemies()

	var tank = get_nodes_in_group("quench_tank")[0]
	var fm = _boss("res://scripts/Forgemaster.gd", tank.global_position + Vector2(0, 120))
	fm.set_physics_process(false)
	await _step(2)
	tank.kicked(Vector2.DOWN)
	var wet: bool = Fx.floor_at(scene, fm.global_position).material_at(fm.global_position) == "water"
	fm.set_physics_process(true)
	await _step(10)
	_check("a tipped quench tank floods the floor in front of it, and the Forgemaster turns brittle", wet and fm.brittle > 0.0, [wet, fm.brittle])
	tank.rearm()
	await _step(2)
	_check("the tank is righted and the floor drained between waves", tank.charged and Fx.floor_at(scene, fm.global_position).material_at(fm.global_position) != "water")
	await _free_enemies()

	# F8. Floor 4: the Pit Master's hounds come out of the kennels.
	scene._load_floor(3)
	await _step(6)
	lv = scene.level
	var pmb = _boss("res://scripts/PitMaster.gd", lv.world(lv.boss_spot))
	pmb.set_physics_process(false)
	pmb._release_hounds(2)
	await _step(3)
	var from_kennel := 0
	for h in get_nodes_in_group("minion"):
		for k in lv.kennels:
			if h.global_position.distance_to(lv.world(k)) < 100.0:
				from_kennel += 1
	_check("the Pit Master's hounds come out of the kennels, and the kennel bars open", from_kennel == 2 and get_nodes_in_group("kennel_door").all(func(d): return d.door_open), from_kennel)
	await _free_enemies()

	# F9. Victory joins every floor: gates open, the fights go on.
	scene.wave = 20
	scene.won = true
	scene._connect_world()
	await _step(4)
	var levels := get_nodes_in_group("level")
	var ids := []
	for l in levels:
		ids.append(l.id)
	ids.sort()
	await _step(200)
	var gates := get_nodes_in_group("gate")
	_check("after the Pit Master, all four floors are loaded side by side", ids == ["arena", "cistern", "foundry", "prison"] and scene.free_play and not scene.won, ids)
	_check("every gate between them is open", gates.size() == 8 and gates.all(func(g): return g.is_open), gates.size())
	var prison_lv: Node = levels.filter(func(l): return l.id == "prison")[0]
	var arena_lv: Node = levels.filter(func(l): return l.id == "arena")[0]
	_check("the floors sit where their gates meet (the Prison above the Arena)", prison_lv.position == arena_lv.position + Vector2(0, -2040), prison_lv.position)
	var path: PackedVector2Array = scene.nav.find_path(arena_lv.world(Vector2(1100, 1000)), prison_lv.world(Vector2(1100, 600)))
	_check("you can walk from the Arena up into the Prison", path.size() > 10 and path[path.size() - 1].distance_to(prison_lv.world(Vector2(1100, 600))) < 40.0, path.size())
	var cam: Camera2D = scene.player.camera
	_check("...and the camera can follow you onto every joined floor", cam.limit_top <= int(prison_lv.position.y) and cam.limit_bottom >= int(arena_lv.position.y + 2000.0)
		and cam.limit_right >= int(arena_lv.position.x + 4400.0), [cam.limit_left, cam.limit_top, cam.limit_right, cam.limit_bottom])
	_check("each floor's material is read by position", Fx.floor_at(scene, prison_lv.world(Vector2(1300, 1250))).material_at(prison_lv.world(Vector2(1300, 1250))) == "wood"
		and Fx.floor_at(scene, arena_lv.world(Vector2(1100, 1000))).material_at(arena_lv.world(Vector2(1100, 1000))) == "sand")
	scene.wave_break = 0.0
	await _step(3)
	_check("the waves keep coming after the victory", scene.wave == 21 and scene.wave_alive > 0, [scene.wave, scene.wave_alive])
	await _free_enemies()

	# F10. No restart key: restarting is a debug button in the Esc menu.
	var pmenu: Node = null
	for n in scene.get_children():
		if n.has_method("resume") and n.has_method("restart"):
			pmenu = n
	var r := InputEventAction.new(); r.action = "restart"; r.pressed = true
	var before_scene := current_scene
	pmenu._unhandled_input(r)
	await _step(2)
	_check("R no longer restarts the run", current_scene == before_scene and is_instance_valid(scene) and not pmenu.open)
	scene.queue_free()
	scene = null
	await process_frame

# --- Weapon classes: one of each, the better one replaces the lesser -------------------------

func _weapon_classes() -> void:
	await _combat_scene()
	var p = scene.get_node("Player")
	p.god = true
	scene.wave_break = 1e9
	_check("you start with the rusty blade as your sidearm", p.owned == ["rusty"] and p.carried_in_class("sidearm") == "rusty")
	p.give_weapon("sword")
	_check("a sword replaces the rusty blade in the same slot", p.owned == ["sword"] and p.weapon == "sword" and not p.owns("rusty"), p.owned)
	p.give_weapon("crossbow", false)
	p.give_weapon("pike", false)
	p.give_weapon("wasps")
	_check("the hotbar is ordered: sidearm, two-hander, ranged, throwables", p.owned == ["sword", "pike", "crossbow", "wasps"], p.owned)
	p.switch_to("crossbow")
	p.levels.crossbow = 3
	p.give_weapon("sling")
	_check("a ranged weapon replaces the ranged one, and goes in hand if that was held", p.owned == ["sword", "pike", "sling", "wasps"] and p.weapon == "sling", [p.owned, p.weapon])
	p.give_weapon("crossbow")
	_check("buy one back and its levels are as you left them", p.levels.crossbow == 3 and p.owned[2] == "crossbow", p.levels)

	# Racks: the prompt warns, half the old price comes back, and the old weapon's rack restocks.
	var racks := get_nodes_in_group("rack")
	var maul_rack: Node = racks.filter(func(r): return r.kind == "weapon" and r.item == "maul")[0]
	var pike_rack: Node = racks.filter(func(r): return r.kind == "weapon" and r.item == "pike")[0]
	pike_rack.sold_out = true
	_check("a rack says what it would replace", maul_rack.detail(p).begins_with("Replaces your Pike"), maul_rack.detail(p))
	scene.purse = 1000
	maul_rack.buy(p)
	var back: int = Arsenal.trade_in("pike")
	_check("buying the maul trades in the pike: half its price back, and its rack restocked",
		p.owns("maul") and not p.owns("pike") and scene.purse == 1000 - maul_rack.price + back and not pike_rack.sold_out, [scene.purse, pike_rack.sold_out])
	scene.queue_free()
	scene = null
	await process_frame

# --- The break between waves --------------------------------------------------------------------

func _between_waves() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	_check("the first wave of a floor waits %d seconds" % int(MainScript.FIRST_BREAK), scene.wave == 0 and scene.wave_break > 10.0, scene.wave_break)
	# Ready starts it now.
	Input.action_press("ready")
	await _step(2)
	Input.action_release("ready")
	await _step(2)
	_check("Ready (R) starts the wave straight away", scene.wave == 1 and scene.wave_alive > 0, [scene.wave, scene.wave_alive])
	for e in get_nodes_in_group("enemy"):
		e.take_damage(99, "blade", false)
	for i in 3000:
		await physics_frame
		if scene.drafting:
			break
	_check("after a wave: the upgrade trees open, the game is NOT paused, and a long break starts",
		scene.drafting and not paused and scene.wave_break > 20.0, [scene.drafting, paused, scene.wave_break])
	var before: Vector2 = p.global_position
	Input.action_press("move_right")
	await _step(30)
	Input.action_release("move_right")
	_check("you can walk about with the trees open", p.global_position.x > before.x + 30.0, p.global_position - before)
	var cd: float = p.primary_cd
	Input.action_press("primary")
	await _step(3)
	Input.action_release("primary")
	_check("but clicking doesn't swing your weapon", p.primary_cd <= cd and p.combo_step == 0, p.primary_cd)
	var t0: float = scene.wave_break
	await _step(60)
	_check("the break waits while the trees are open", absf(scene.wave_break - t0) < 0.01, [t0, scene.wave_break])
	Input.action_press("trees")
	await _step(2)
	Input.action_release("trees")
	await _step(2)
	_check("Tab closes the trees, and your attacks come back", not scene.drafting and not p.menu_open)
	Input.action_press("trees")
	await _step(2)
	Input.action_release("trees")
	await _step(2)
	_check("Tab opens them again between waves", scene.drafting and p.menu_open)
	scene.ready_up()
	await _step(6)
	_check("Ready brings the wave in and puts the trees away", scene.wave == 2 and not scene.drafting and not p.menu_open, [scene.wave, scene.drafting])
	Input.action_press("trees")
	await _step(2)
	Input.action_release("trees")
	await _step(2)
	_check("no trees mid-wave", not scene.drafting)
	scene.queue_free()
	scene = null
	await process_frame

# --- The upgrades' new abilities ----------------------------------------------------------------

func _upgrade_abilities() -> void:
	await _combat_scene()
	var p = scene.get_node("Player")
	scene.wave_break = 1e9
	for e in get_nodes_in_group("enemy"):
		e.remove_from_group("enemy"); e.remove_from_group("pushable"); e.queue_free()
	await _step(2)
	p.mouse_aim = false
	p.global_position = Vector2(600, 600)
	p.aim = Vector2.RIGHT

	# Haymaker: a fully wound kick sends a guard much further than a tap.
	p.apply_upgrade("chargekick")
	var g1 := _guard(Vector2(640, 600))
	g1.max_health = 9; g1.health = 9
	await _step(1)
	p.charges = p.secondary_max_charges
	p._kick_power = 1.0
	p.use_secondary()
	var tap: float = g1.knock_velocity.length()
	await _step(60)
	g1.global_position = Vector2(640, 600)
	g1.knock_velocity = Vector2.ZERO
	await _step(2)
	p.charges = p.secondary_max_charges
	p._kick_power = 2.5
	p.use_secondary()
	p._kick_power = 1.0
	_check("Haymaker: a full wind-up kicks 2.5x as hard, and wounds", g1.knock_velocity.length() > tap * 2.0 and g1.health < 9, [tap, g1.knock_velocity.length(), g1.health])
	await _free_enemies()

	# Earthshaker: a kick at nothing knocks down everyone close.
	p.upgrades.erase("chargekick")
	p.apply_upgrade("earthshaker")
	var g2 := _guard(Vector2(560, 680))   # beside and behind you: not in the kick's arc
	await _step(1)
	p.charges = p.secondary_max_charges
	p.use_secondary()
	await _step(2)
	_check("Earthshaker: kicking the air stamps everyone close off their feet", g2.state == g2.State.KNOCKED or g2.state == g2.State.STUNNED, g2.state)
	await _free_enemies()

	# Double dodge: a second roll straight after the first.
	p.apply_upgrade("doubledodge")
	p.dodge_cd = 0.0
	p.start_dodge(Vector2.RIGHT)
	var first_cd: float = p.dodge_cd
	await _step(20)
	p.start_dodge(Vector2.LEFT)
	_check("Double dodge: the first roll leaves a second ready, the second costs the cooldown", first_cd < 0.5 and p.dodge_cd > 0.5, [first_cd, p.dodge_cd])

	# Last stand: on 1 health, hits count double.
	p.apply_upgrade("laststand")
	p.dodge_time = 0.0
	p.global_position = Vector2(600, 600)
	p.aim = Vector2.RIGHT
	p.health = 1
	var g3 := _guard(Vector2(640, 600))
	g3.max_health = 9; g3.health = 9
	await _step(1)
	p.weapon = "rusty"; p.combo_step = 0; p.primary_cd = 0.0
	p.use_primary()
	await _step(20)
	_check("Last stand: on your last health your blows count double", g3.health == 7, g3.health)
	p.health = p.max_health
	await _free_enemies()

	# Crowd favourite: once a floor, the crowd won't let you die.
	p.apply_upgrade("favourite")
	p.health = 1
	p.invuln = 0.0
	p.take_damage(3, p.global_position + Vector2(20, 0))
	var saved: bool = not p.is_dead and p.health == 2
	p.invuln = 0.0
	p.health = 1
	p.take_damage(3, p.global_position + Vector2(20, 0))
	_check("Crowd favourite saves you once (on 2), not twice", saved and p.is_dead, [saved, p.is_dead])
	p.is_dead = false
	p.health = p.max_health

	# Insulated, asbestos, bandolier, patron, flame-tipped.
	p.apply_upgrade("insulated")
	_check("Insulated: lightning doesn't shock you", not p.shock(1))
	p.apply_upgrade("bandolier"); p.apply_upgrade("bandolier")
	_check("Bandolier: carry 5 of each throwable", p.max_items() == 5)
	var rack: Node = get_nodes_in_group("rack").filter(func(r): return r.kind == "weapon")[0]
	var full: int = rack.cost()
	p.apply_upgrade("patron"); p.apply_upgrade("patron")
	_check("Patron: racks 20% cheaper after two ranks", rack.cost() == int(round(full * 0.8)), [full, rack.cost()])
	p.apply_upgrade("flametipped")
	p.give_weapon("crossbow")
	p.bolts = 4
	p.primary_cd = 0.0
	p.use_primary()
	await _step(1)
	var lit := false
	for b in get_nodes_in_group("bolt"):
		lit = lit or b.flaming
	_check("Flame-tipped: every bolt flies alight", lit)

	# Pyromaniac and Field dressing, through the game.
	p.apply_upgrade("pyromaniac")
	var g4 := _guard(Vector2(900, 900))
	g4.died.connect(scene._on_enemy_died)
	scene.wave_alive = 1
	var s0: int = scene.score
	scene.chain_timer = 0.0
	g4.take_damage(99, "fire", false)
	await _step(2)
	_check("Pyromaniac: fire kills pay like falls (x2.5)", scene.score - s0 == roundi(g4.pay * 2.5), [scene.score - s0, g4.pay])
	scene.queue_free()
	scene = null
	await process_frame

## Floor events: themed things happening on some waves, undone when the wave is over.
func _floor_events() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var ev = scene.events
	_check("the floor events are running", ev != null and ev.active == "")
	# The rules: never wave 1, never a boss wave, never two waves running; about a third of waves.
	var started := 0
	var bad := false
	for i in 200:
		ev._last_wave = -10
		ev.wave_started(1, false)
		bad = bad or ev.active != ""
		ev.wave_started(5, true)
		bad = bad or ev.active != ""
		ev._last_wave = 6
		ev.wave_started(7, false)
		bad = bad or ev.active != ""
		ev._last_wave = -10
		ev.wave_started(8, false)
		if ev.active != "":
			started += 1
		ev.end_event()
	_check("events never come on wave 1, a boss wave, or two waves running; about a third of waves",
		not bad and started > 40 and started < 110, [bad, started])

	# The Holding Cells: lights out, and back on when the wave is cleared.
	scene.debug_start_wave(2)
	await _step(3)
	ev.wave_started(scene.wave, false, "lights_out")
	var dark := 0
	for t in get_nodes_in_group("torch"):
		if not t.brazier and not t.lit:
			dark += 1
	_check("Lights out: the wall torches gutter out, the braziers stay lit", ev.active == "lights_out" and dark >= 5, dark)
	scene.debug_panel.clear_wave()
	await _step(5)
	var still_dark := 0
	for t in get_nodes_in_group("torch"):
		if not t.brazier and not t.lit:
			still_dark += 1
	_check("...and they're lit again when the wave is cleared", ev.active == "" and still_dark == 0, still_dark)

	# The Weeping Cistern: a flood surge.
	scene._load_floor(1)
	await _step(6)
	scene.debug_start_wave(7)
	await _step(3)
	ev.wave_started(scene.wave, false, "flood_surge")
	var fl = ev._flood_floor
	var mid: Vector2 = ev._flood.get_center()
	_check("Flood surge: a stretch of the Cistern floods", ev.active == "flood_surge" and fl != null and fl.is_flooded(mid), mid)
	scene.debug_panel.clear_wave()
	await _step(5)
	_check("...and drains when the wave is cleared", not fl.is_flooded(mid))

	# The Cinder Foundry: a molten spill, with a warning first.
	scene._load_floor(2)
	await _step(6)
	scene.debug_start_wave(12)
	await _step(3)
	for e in get_nodes_in_group("enemy"):
		e.set_physics_process(false)   # Hold still: nobody wanders into it.
	ev.wave_started(scene.wave, false, "molten_spill")
	var warned: Array = ev._warnings.map(func(w): return w.pos)
	_check("Molten spill: the cracks glow first, nothing molten yet", ev.active == "molten_spill" and warned.size() >= 1 and ev._spills.is_empty(), warned.size())
	await _step(int(ev.SPILL_WARN * 60.0) + 10)
	var molten := warned.size() > 0 and Fx.hazard_at(p, warned[0]) == "fire"
	_check("...then a pool of molten iron spills there, away from you", molten and ev._spills.size() == warned.size()
		and warned[0].distance_to(p.global_position) >= 150.0, [ev._spills.size(), warned[0].distance_to(p.global_position)])
	scene.debug_panel.clear_wave()
	await _step(5)
	_check("...and it cools away when the wave is cleared", warned.size() > 0 and Fx.hazard_at(p, warned[0]) == "")

	# The Arena: gifts from the stands.
	scene._load_floor(3)
	await _step(6)
	scene.debug_start_wave(17)
	await _step(3)
	for e in get_nodes_in_group("enemy"):
		e.set_physics_process(false)
	p.items = {"wasps": 0, "grease": 0, "firepot": 0, "riftshard": 0}
	var before: Array = get_nodes_in_group("pickup")
	ev.wave_started(scene.wave, false, "gifts")
	var drops: Array = get_nodes_in_group("pickup").filter(func(d): return d.get_script() == preload("res://scripts/ItemDrop.gd") and not before.has(d))
	_check("Gifts from the stands: the crowd throws three throwables into the ring", ev.active == "gifts" and drops.size() == 3, drops.size())
	await _step(80)
	var d0 = drops[0]
	var what: String = d0.item
	p.global_position = d0.global_position
	await _step(4)
	_check("...and walking over one picks it up", p.items.get(what, 0) >= 1 and not is_instance_valid(d0), [what, p.items])
	scene.debug_panel.clear_wave()
	await _step(3)

## The layered fight music.
func _music() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var m = scene.music
	var loaded := 0
	for i in m.LAYERS.size():
		var st: AudioStream = m.stream.get_sync_stream(i)
		if st != null and st.get("loop") == true:
			loaded += 1
	_check("the music's four layers are loaded, looping, and playing together", m != null and loaded == 4 and m.player.playing, loaded)
	m._listen()
	_check("between waves: only the drone", m.target.drone == 1.0 and m.target.drums == 0.0 and m.target.pulse == 0.0 and m.target.lead == 0.0, m.target)
	scene.debug_start_wave(3)
	await _step(3)
	for e in get_nodes_in_group("enemy"):
		e.set_physics_process(false)
		e.global_position = p.global_position + Vector2(600, 0)
	m._listen()
	var far_pulse: float = m.target.pulse
	_check("a wave brings in the drums; the pulse is low while they're far off", m.target.drums == 1.0 and far_pulse < 0.5 and m.target.lead == 0.0, m.target)
	var k := 0
	for e in get_nodes_in_group("enemy"):
		e.global_position = p.global_position + Vector2(60 + 30 * k, 0)
		k += 1
	m._listen()
	_check("closing in raises the pulse and brings in the lead", m.target.pulse > far_pulse and m.target.lead > 0.5, m.target)
	m._process(3.0)
	_check("the layers rise to meet it", m.weight.drums > 0.9 and m.weight.lead > 0.5, m.weight)
	scene.debug_panel.clear_wave()
	await _step(3)
	m._process(0.3)
	_check("on the wave's last kill everything but the drone drops out at once", m.weight.drums < 0.1 and m.weight.lead < 0.1 and m.weight.drone > 0.9, m.weight)
	# A boss brings his own music, which grows as he weakens.
	scene.debug_start_wave(5)
	await _step(3)
	var w: Node = get_first_node_in_group("boss")
	m._listen()
	_check("the Gaolwarden walks in to his own music; the wave music bows out",
		m.boss_track == "warden" and m.boss_player.playing and m.boss_target.base == 1.0 and m.boss_target.mid == 0.0
		and m.target.drums == 0.0 and m.target.drone == 0.0, [m.boss_track, m.boss_target, m.target])
	w.health = int(w.max_health * 0.5)
	m._listen()
	var mid_in: bool = m.boss_target.mid == 1.0 and m.boss_target.high == 0.0
	w.health = int(w.max_health * 0.2)
	m._listen()
	_check("worn down, his music grows: a second layer past two thirds, the third at the end", mid_in and m.boss_target.high == 1.0, m.boss_target)
	m._process(3.0)
	_check("the boss layers rise to meet it", m.boss_weight.base > 0.9 and m.boss_weight.high > 0.9, m.boss_weight)
	scene.debug_panel.clear_wave()
	await _step(3)
	m._process(0.4)
	_check("when he falls his music drops out at once", m.boss_weight.base < 0.1 and m.boss_weight.high < 0.1, m.boss_weight)
	m._process(5.0)
	_check("...and is unloaded once it has faded", m.boss_track == "" and not m.boss_player.playing, m.boss_track)
	# Every boss has his own three layers; the Pit Master's follow his acts.
	var files := 0
	for file in m.BOSS_MUSIC:
		for layer in m.BOSS_LAYERS:
			if Assets.exists("res://assets/audio/music/boss_%s_%s.ogg" % [m.BOSS_MUSIC[file], layer]):
				files += 1
	var pm = load("res://scripts/PitMaster.gd").new()
	pm.act = 3
	var pm_stage: int = MusicScript.boss_stage(pm)
	pm.free()
	_check("every boss has music (three layers each; Oswin borrows the Warden's march for now); the Pit Master's acts drive his",
		files == 3 * m.BOSS_MUSIC.size() and m.BOSS_MUSIC.size() == 5 and pm_stage == 3, [files, pm_stage])
	# The pause menu's music setting.
	var before := MusicScript.volume_setting()
	var menu: Node = null
	for c in scene.get_children():
		if c.has_method("cycle_music"):
			menu = c
	var seen := []
	for i in 4:
		menu.cycle_music()
		seen.append(MusicScript.volume_setting())
	var bus := AudioServer.get_bus_index("Music")
	MusicScript.set_volume_setting(0.0)
	var muted := AudioServer.is_bus_mute(bus)
	MusicScript.set_volume_setting(before)
	_check("the pause menu steps the music volume down to off and round again (saved)", seen.size() == 4 and seen.has(0.0) and seen.has(1.0) and muted, seen)
	# The soundtrack: Dungeon or The High Road (Celtic).
	var was := MusicScript.soundtrack_setting()
	MusicScript.set_soundtrack_setting("dungeon", self)
	menu.cycle_soundtrack()
	var celtic := 0
	for i in m.LAYERS.size():
		var st: AudioStream = m.stream.get_sync_stream(i)
		if st != null and st.get("loop") == true:
			celtic += 1
	_check("the pause menu switches to The High Road: its four Celtic layers load, loop and play (saved)",
		m.soundtrack == "celtic" and MusicScript.soundtrack_setting() == "celtic" and celtic == 4 and m.player.playing
		and Assets.exists("res://assets/audio/music/celtic_lead.ogg"), [m.soundtrack, celtic])
	# Every soundtrack in the menu: its four layers are there, load, and are the same length (so
	# they stay locked together when they loop). Loaded directly, not swapped into the live player.
	var broken: Array = []
	for name: String in MusicScript.SOUNDTRACKS.keys():
		var prefix: String = MusicScript.SOUNDTRACKS[name][0]
		var lengths: Array = []
		for layer: String in m.LAYERS:
			var st: AudioStream = Assets.sound(MusicScript.DIR + prefix + layer + ".ogg")
			if st != null:
				lengths.append(st.get_length())
		var same: bool = lengths.size() == 4 and float(lengths.max()) - float(lengths.min()) < 0.01 and float(lengths.min()) > 10.0
		if not same:
			broken.append([name, lengths])
	_check("every soundtrack (Dungeon, High Road, Last Banner, Wolf Road, Lament, Wild Hunt, Reivers, Creeping Dark) has four layers of one length",
		broken.is_empty() and MusicScript.SOUNDTRACKS.size() == 8, broken)
	MusicScript.set_soundtrack_setting(was, self)

## Enemy temperaments: coward, bloodthirsty, sly, sergeant.
func _temperaments() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	_check("no temperaments on wave 1; more as the waves go on", Temperament.chance(1) == 0.0 and Temperament.chance(10) > Temperament.chance(3))
	scene.temper_rng.seed = 7
	scene.debug_start_wave(8)
	await _step(3)
	var counts := {}
	for e in get_nodes_in_group("enemy"):
		if not e.is_dying():
			counts[e.temperament] = counts.get(e.temperament, 0) + 1
	_check("a wave's fighters get temperaments, and from wave 6 one is their sergeant",
		counts.get("sergeant", 0) == 1 and counts.size() >= 3, counts)
	scene.debug_panel.clear_wave()
	await _step(5)
	# Out on the Arena's sand, one at a time.
	scene._load_floor(3)
	await _step(8)
	scene.wave_break = 1e9
	scene.squad.wave_started(5)   # A fresh squad, steady (as a new wave would be).
	p.global_position = scene.level.world(Vector2(1100, 760))
	p.aim = Vector2.RIGHT
	await _step(2)

	# Looks: dressed for the part.
	var g = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	g.set_temperament("coward")
	var gear: Dictionary = g.sprite.gear
	_check("a coward wears a hood, no cloak, and a mustard tabard", gear.get("head") == 1 and not gear.has("back")
		and g.sprite.dyes.has("torso") and absf(float(g.sprite.dyes.torso[0]) - 0.125) < 0.01, [gear, g.sprite.dyes.keys()])
	var img: Image = g.sprite._sprite.texture.diffuse_texture.get_image()
	var yellowish := 0
	for y in range(0, 44):
		for x in range(0, 32):
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and c.s > 0.3 and c.h > 0.08 and c.h < 0.17:
				yellowish += 1
	_check("...and the dye really shows on his sprite", yellowish > 15, yellowish)

	# A coward alone runs from you and won't attack; with friends near he's brave.
	var far = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(1)
	far.set_physics_process(false)
	far.global_position = p.global_position + Vector2(-520, 0)   # Friends exist, just not close.
	g.global_position = p.global_position + Vector2(110, 0)
	var d0: float = g.global_position.distance_to(p.global_position)
	for i in 50:
		await physics_frame
	var fled: bool = g.global_position.distance_to(p.global_position) > d0 + 25.0
	_check("a coward caught alone runs and doesn't attack", fled and g.state != g.State.WINDUP and not g.wants_token(),
		[g.global_position.distance_to(p.global_position), g.state])
	var friends := []
	for k in 2:
		var f = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
		friends.append(f)
	await _step(2)
	for k in 2:
		friends[k].global_position = g.global_position + Vector2(0, -40 + 80 * k)
	_check("...but with two friends beside him he'll take his turn", g.coward_brave() and g.wants_token())
	for f in friends + [far]:
		f.take_damage(999, "blade", false)
	await _step(3)
	g._coward_chase(1.0 / 60.0)
	_check("left as the last one standing, a coward is cornered and fights", g.cornered and g.wants_token())
	g.global_position = p.global_position + Vector2(-30, 0)
	_check("a coward's stab in the back hits double", g.behind_player() and g.backstab_bonus() == g.lunge_damage)
	g.take_damage(999, "blade", false)
	await _step(3)

	# Bloodthirsty: first in line, hits harder, frenzies when a friend falls.
	var b = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	var v = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	var base_dmg: int = b.lunge_damage
	b.set_temperament("bloodthirsty")
	_check("a bloodthirsty man is first in line for an attack, hits for one more, bare-headed",
		b.token_priority() > 0 and b.lunge_damage == base_dmg + 1 and not b.sprite.gear.has("head"), [b.lunge_damage, b.sprite.gear])
	v.global_position = b.global_position + Vector2(30, 0)
	v.died.connect(scene._on_enemy_died)
	scene.wave_alive = 2
	v.take_damage(999, "blade", false)
	await _step(2)
	_check("...and when a friend falls beside him he goes into a frenzy", b.frenzy_t > 0.0, b.frenzy_t)
	b.take_damage(999, "blade", false)
	await _step(3)

	# Sly: works round behind you, strikes while you're busy, a wound more from behind.
	var sly = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	var bait = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	sly.set_temperament("sly")
	bait.set_physics_process(false)
	bait.global_position = p.global_position + Vector2(60, 80)
	sly.global_position = p.global_position + Vector2(160, 0)
	p.aim = Vector2.RIGHT
	_check("a sly man waits for his own chance instead of an attack slot", not sly.wants_token())
	var behind := false
	for i in 240:
		p.aim = Vector2.RIGHT
		await physics_frame
		if sly.behind_player():
			behind = true
			break
	_check("...works his way round behind you", behind, scene.level.to_local(sly.global_position))
	sly.global_position = p.global_position + Vector2(-38, 0)
	p.swing_time = 0.3
	sly._sly_chase(1.0 / 60.0)
	_check("...strikes while you're mid-swing, and a blow from behind hurts one more",
		sly.state == sly.State.WINDUP and sly.backstab_bonus() == 1, [sly.state])
	p.swing_time = 0.0
	scene.debug_panel.clear_wave()
	await _step(3)

## The squad brain: attackers from different sides, flankers, safe spots, danger memory.
func _squad() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(3)
	await _step(8)
	scene.wave_break = 1e9
	var sq = scene.squad
	var centre: Vector2 = scene.level.world(Vector2(1100, 1000))
	p.global_position = centre
	p.aim = Vector2.RIGHT
	scene.wave = 1
	var right := []
	for k in 4:
		var e = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
		right.append(e)
	var left = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	for k in 4:
		right[k].global_position = centre + Vector2(80 + 15 * k, -30 + 20 * k)
		right[k].set_physics_process(false)
	left.global_position = centre + Vector2(-150, 0)
	left.set_physics_process(false)
	sq.plan()
	var holders: Array = get_nodes_in_group("enemy").filter(func(x): return x.has_token)
	_check("attack slots go to men on different sides (the one behind you included), not just the nearest two",
		holders.size() == 2 and left.has_token, holders.size())
	var lead: Node = holders[0] if holders[0] != left else holders[1]
	var flanker: Node = null
	for e in get_nodes_in_group("enemy"):
		if e.squad_role == "flank":
			flanker = e
	var lead_a: float = (lead.global_position - centre).angle()
	_check("a waiting man is sent round to flank, opposite the attacker",
		flanker != null and absf(angle_difference((flanker.squad_spot - centre).angle(), lead_a)) > 2.2, flanker.squad_spot - centre if flanker != null else null)
	var roles := {}
	for e in get_nodes_in_group("enemy"):
		roles[e.squad_role] = roles.get(e.squad_role, 0) + 1
	_check("the rest hold the ring round you", roles.get("ring", 0) >= 1, roles)
	# They go to their spots. (The squad's re-planning is paused and the order kept fresh, so
	# this checks the walk itself, not whether a re-plan happens to swap his role meanwhile.)
	for e in get_nodes_in_group("enemy"):
		e.set_physics_process(true)
	var w: Node = flanker
	sq.set_physics_process(false)
	for i in 150:   # He goes round you, not through you: a longer way than the straight line.
		w.squad_spot_age = 0.0
		await physics_frame
	sq.set_physics_process(true)
	_check("...and go there", w.global_position.distance_to(w.squad_spot) < 40.0, w.global_position.distance_to(w.squad_spot))
	scene.debug_panel.clear_wave()
	await _step(3)
	# Spots keep off the Drop's edge and away from where a friend just died.
	var rim: Vector2 = scene.level.world(Vector2(800, 600))   # The north pit runs y 380-520.
	var spot: Vector2 = sq.safe_spot(rim, -PI / 2, 118.0)
	var edge_ok := true
	for o in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 30), Vector2(0, -30)]:
		if Fx.hazard_at(p, spot + o) != "":
			edge_ok = false
	var reckless: Vector2 = sq.safe_spot(rim, -PI / 2, 60.0, true)
	_check("a squad spot that would be on the Drop's edge moves off it (the bloodthirsty don't mind)",
		edge_ok and Fx.hazard_at(p, reckless) == "", [scene.level.to_local(spot)])
	sq.remember(centre + Vector2(118, 0), "pit")
	var avoid: Vector2 = sq.safe_spot(centre, 0.0, 118.0)
	_check("...and away from where a friend has just gone in", avoid.distance_to(centre + Vector2(118, 0)) >= 80.0 and sq.is_dangerous(centre + Vector2(110, 0)),
		avoid - centre)
	sq.danger.clear()
	# On the move, they feel for the edge.
	var g = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	g.set_physics_process(false)
	var rim_at: Vector2 = scene.level.world(Vector2(800, 450))
	while Fx.hazard_at(p, rim_at) != "":
		rim_at.y += 2.0
	g.global_position = rim_at + Vector2(0, 18)   # Just below the pit's rim.
	Engine.get_physics_frames()
	var push := Vector2.ZERO
	for i in 4:
		await physics_frame
		push = g._danger_push()
	g.set_temperament("bloodthirsty")
	var reckless_push: Vector2 = g._danger_push()
	_check("on the move they shy away from a pit's edge; the bloodthirsty don't", push.y > 0.2 and reckless_push.length() < 0.05, [push, reckless_push])
	scene.debug_panel.clear_wave()
	await _step(3)

## Formations: the shield wall (and clean shots), herding for the Gaoler, hounds harrying.
func _formations() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(3)
	await _step(8)
	scene.wave_break = 1e9
	var sq = scene.squad
	var centre: Vector2 = scene.level.world(Vector2(1100, 1000))
	p.global_position = centre
	p.aim = Vector2.RIGHT
	scene.wave = 6
	var shields := []
	for k in 2:
		shields.append(scene.debug_panel.spawn("res://scenes/Shieldbearer.tscn"))
	var xb = scene.debug_panel.spawn("res://scenes/Crossbowman.tscn")
	await _step(2)
	for k in 2:
		shields[k].global_position = centre + Vector2(-60 + 120 * k, 120)
	xb.global_position = centre + Vector2(0, 260)
	sq.plan()
	var line_ok := true
	for sh in shields:
		var v: Vector2 = sh.squad_spot - centre
		if sh.squad_role != "wall" or v.dot(Vector2.DOWN) < 80.0:
			line_ok = false
	var xv: Vector2 = xb.squad_spot - centre
	_check("shieldbearers and a crossbowman form a shield wall: the shields in a line towards him, the crossbow behind",
		sq.formation == "shield_wall" and line_ok and xb.squad_role == "behind" and xv.dot(Vector2.DOWN) > 180.0,
		[sq.formation, shields[0].squad_role, xb.squad_role, xv])
	# Never through a friend: a shield straight in his line of fire, and he holds his shot.
	for sh in shields:
		sh.set_physics_process(false)
	shields[0].global_position = (xb.global_position + p.global_position) * 0.5
	xb.shot_cd = 0.0
	_check("a crossbowman won't shoot with a friend in the line", xb.friend_in_line(p.global_position) and not xb._choose_attack())
	shields[0].global_position = centre + Vector2(-200, 0)
	shields[1].global_position = centre + Vector2(200, 0)
	_check("...and shoots once the line is clear", not xb.friend_in_line(p.global_position) and xb._choose_attack())
	scene.debug_panel.clear_wave()
	await _step(3)
	# Herding: with a Gaoler up, the others stand on your far side from him.
	var gaoler = scene.debug_panel.spawn("res://scenes/Gaoler.tscn")
	var men := []
	for k in 4:
		men.append(scene.debug_panel.spawn("res://scenes/Enemy.tscn"))
	await _step(2)
	gaoler.set_physics_process(false)
	gaoler.global_position = centre + Vector2(-200, 0)
	for k in 4:
		men[k].set_physics_process(false)
		men[k].global_position = centre + Vector2(0, -150 + 75 * k)
	sq.plan()
	var herders := 0
	for m in men:
		if m.squad_role == "herd" and (m.squad_spot - centre).x > 30.0:
			herders += 1
	_check("with a Gaoler up, the others herd you: they stand on your far side from him", sq.formation == "herd" and herders >= 1, [sq.formation, herders])
	scene.debug_panel.clear_wave()
	await _step(3)
	# Hounds harry: in and out, in turns.
	var hounds := []
	for k in 3:
		hounds.append(scene.debug_panel.spawn("res://scenes/Hound.tscn"))
	var blocker := []
	for k in 3:
		blocker.append(scene.debug_panel.spawn("res://scenes/Enemy.tscn"))
	await _step(2)
	for h in hounds + blocker:
		h.set_physics_process(false)
	for k in 3:
		blocker[k].global_position = centre + Vector2(50, -40 + 40 * k)   # They hold the slots.
		hounds[k].global_position = centre + Vector2(-150, -60 + 60 * k)
	var seen := {}
	var most_in := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2800:
		sq.plan()
		var n_in := 0
		for h in hounds:
			if not h.has_token:
				seen[h.squad_role] = true
				if h.squad_role == "harry_in":
					n_in += 1
		most_in = maxi(most_in, n_in)
		await process_frame
	_check("hounds without a slot harry: darting in and back out, one at a time", seen.has("harry_in") and seen.has("harry_out") and most_in == 1, [seen.keys(), most_in])
	scene.debug_panel.clear_wave()
	await _step(3)

## Morale and the sergeant; orders; the behind-you warning.
func _morale() -> void:
	await _floor_scene()
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(3)
	await _step(8)
	scene.wave_break = 1e9
	var sq = scene.squad
	var centre: Vector2 = scene.level.world(Vector2(1100, 1000))
	p.global_position = centre
	p.aim = Vector2.RIGHT
	scene.wave = 9
	var men := []
	for k in 6:
		men.append(scene.debug_panel.spawn("res://scenes/Enemy.tscn"))
	var sarge = scene.debug_panel.spawn_temper("sergeant")
	var coward = scene.debug_panel.spawn_temper("coward")
	var brute = scene.debug_panel.spawn_temper("bloodthirsty")
	await _step(2)
	var all: Array = men + [sarge, coward, brute]
	for k in all.size():
		all[k].set_physics_process(false)
		all[k].global_position = centre + Vector2.from_angle(TAU * k / all.size()) * 140.0
	sq.wave_started(all.size())
	var slots0: int = sq.slots()
	_check("a fresh squad is steady", sq.mood() == "steady" and sq.morale == 1.0)
	# Men near the sergeant wind up quicker under his eye.
	men[0].global_position = sarge.global_position + Vector2(40, 0)
	men[0].feint_chance = 0.0
	men[0]._begin_windup(men[0].windup_time)
	var quick: bool = is_equal_approx(men[0].windup_duration, men[0].windup_time * 0.9)
	men[0]._set_state(men[0].State.ALERT)
	# The sergeant falls: a heavy blow to their nerve.
	sarge.died.connect(scene._on_enemy_died)
	var before: float = sq.morale
	sarge.take_damage(999, "blade", false)
	await _step(2)
	_check("the sergeant's men wind up quicker; when he falls their nerve takes a heavy blow",
		quick and before - sq.morale > 0.4, [before, sq.morale])
	for k in 3:
		men[k].died.connect(scene._on_enemy_died)
		men[k].take_damage(999, "blade", false)
	await _step(2)
	sq._update_mood()
	sq.plan()
	_check("as they fall the squad wavers: fewer attack at once, the coward runs, the bloodthirsty go berserk",
		sq.mood() != "steady" and sq.slots() < slots0 and not coward.coward_brave() and brute.frenzy_t > 0.0,
		[sq.mood(), sq.slots(), slots0, brute.frenzy_t])
	sq.reinforced()
	_check("reinforcements steady them a little", sq.morale > 0.0)
	scene.debug_panel.clear_wave()
	await _step(3)
	# Orders: a living sergeant calls them.
	var s2 = scene.debug_panel.spawn_temper("sergeant")
	await _step(2)
	sq._order_ms.clear()
	Enemy_last_bark_reset()
	sq.order("flank", "Flank him!", null)
	_check("the sergeant barks the squad's orders", s2._bark_cd > 0.0, s2._bark_cd)
	scene.debug_panel.clear_wave()
	await _step(3)
	# The behind-you warning: someone winding up at your back is drawn on a ring round you.
	var back = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	back.set_physics_process(false)
	back.global_position = centre + Vector2(-60, 0)
	p.aim = Vector2.RIGHT
	back._begin_windup(1.0)
	var threats: Array = sq.behind_threats()
	p.aim = Vector2.LEFT
	var facing_him: Array = sq.behind_threats()
	_check("a wind-up behind you gets a warning chevron (not one you're facing)", threats.size() == 1 and threats[0][0] == back and facing_him.is_empty(),
		[threats.size(), facing_him.size()])
	scene.debug_panel.clear_wave()
	await _step(3)

func Enemy_last_bark_reset() -> void:
	EnemyScript._last_bark_frame = -100000

## The picture language: icons for everything, racks that show their state, pings.
func _visuals() -> void:
	var Icons = load("res://scripts/Icons.gd")
	var missing := []
	for id in Arsenal.WEAPONS:
		if not Icons.has(id):
			missing.append(id)
	for n in ["head", "torso", "hands", "feet", "back", "ammo", "heal", "coin", "skull", "heart", "shield", "crowd", "hourglass", "tree", "flag", "boot", "cage"]:
		if not Icons.has(n):
			missing.append(n)
	_check("every weapon, throwable, piece of gear, supply and HUD symbol has an icon", missing.is_empty(), missing)
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var rack: Node = null
	for r in get_nodes_in_group("rack"):
		if r.kind == "weapon" and r.item == "sword":
			rack = r
	scene.purse = 0
	var poor: String = rack.state()
	scene.purse = rack.cost()
	var can: String = rack.state()
	p.global_position = rack.global_position
	await _step(2)
	rack.buy(p)
	var after: String = rack.state()
	_check("a rack shows what you can do: can't afford, can buy, then sold", poor == "poor" and can == "buy" and after == "sold", [poor, can, after])
	var heal: Node = null
	for r in get_nodes_in_group("rack"):
		if r.kind == "heal":
			heal = r
	p.health = p.max_health
	scene.purse = 9999
	_check("...and a tick when there's nothing it can do for you (full health here)", heal.state() == "have", heal.state())
	for r in get_nodes_in_group("rack"):
		r._ping = 0.0
	scene.debug_start_wave(1)
	await _step(3)
	scene.debug_panel.clear_wave()
	await _step(3)
	var pinged := 0
	for r in get_nodes_in_group("rack"):
		if r._ping > 0.0:
			pinged += 1
	_check("when a wave is cleared, the racks ping (here's what's on offer)", pinged >= 10, pinged)

## The wave game draws no footstep noise rings (a stealth cue); the steps still sound.
func _combat_footsteps() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var Ring = load("res://scripts/fx/Ring.gd")
	var rings_before := _count_script(root, Ring)
	p.velocity = Vector2(200, 0)
	p.equip("feet", 3)   # Iron greaves.
	for i in 6:
		p._step_timer = 0.0
		p._footsteps(0.05)
	var rings_after := _count_script(root, Ring)
	_check("footsteps sound, and draw no rings", rings_after == rings_before and p._step_player.playing,
		[rings_before, rings_after])
	p.velocity = Vector2.ZERO

func _count_script(n: Node, sc: Script) -> int:
	var c := 1 if n.get_script() == sc else 0
	for ch in n.get_children():
		c += _count_script(ch, sc)
	return c

## Player feedback: spent throwables leave the hotbar; nobody gets stuck where a floor broke.
func _feedback_fixes() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	p.give_weapon("wasps", false)
	p.give_weapon("wasps", false)
	p.switch_to("wasps")
	for k in 2:
		p.primary_cd = 0.0
		p._throw_item()
	_check("the last throwable thrown leaves the hotbar, and you're back on your weapon",
		not p.owned.has("wasps") and p.weapon == p.owned[0] and p.items.get("wasps", 0) == 0, [p.owned, p.weapon])
	p.give_weapon("wasps", false)
	_check("...and picking one up puts it back", p.owned.has("wasps") and p.items.wasps == 1, p.owned)
	await _step(30)
	# The Cistern: a catwalk breaks; a guard left in the strip between the new water's rim and
	# the water (where nobody can stand) goes in rather than standing there forever.
	scene._load_floor(1)
	await _step(8)
	var plank: Node = get_nodes_in_group("plank")[0]
	plank.break_up("TEST")
	await _step(4)
	var c: Vector2 = plank.area().get_center()
	var g = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(1)
	g.global_position = c + Vector2(plank.area().size.x * 0.5 - 4.0, 0)
	var in_rim: bool = Fx.inside_hazard_rim(g, g.global_position) != "" and Fx.hazard_at(g, g.global_position) == ""
	await _step(60)
	_check("a guard trapped where a catwalk broke away goes into the water", in_rim and g.is_dying(), [in_rim, g.is_dying(), g.global_position - c])

## Hit feel and readable wind-ups: each kind of attack has its own tell, the tell glints in the
## parry window, blows flinch, spark, kick the camera and stop time by weight, and getting hit
## flashes the screen's edge.
func _hit_feel() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	p.mouse_aim = false
	scene.wave_break = 1e9
	var tells := {}
	for path in ["res://scenes/Enemy.tscn", "res://scenes/Hound.tscn", "res://scenes/Gaoler.tscn", "res://scenes/Crossbowman.tscn", "res://scenes/RiftTouched.tscn"]:
		var e = scene.debug_panel.spawn(path)
		tells[e.get_script().resource_path.get_file()] = e.windup_tell()
		e.queue_free()
	_check("each kind of attack has its own tell (lunge, pounce, heavy fan; the crossbow keeps its aim line)",
		tells == {"Enemy.gd": "lunge", "Hound.gd": "pounce", "Gaoler.gd": "heavy", "Crossbowman.gd": "", "RiftTouched.gd": "lunge"}, tells)
	await _step(2)
	var gz = scene.debug_panel.spawn("res://scenes/Gaoler.tscn")
	gz.charge_pending = true
	_check("the Gaoler's charge shows its lane instead", gz.windup_tell() == "", gz.windup_tell())
	gz.queue_free()
	# The glint matches the parry window exactly.
	var g = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	g.global_position = p.global_position + Vector2(40, 0)
	g.windup_duration = 0.45
	g._set_state(g.State.WINDUP)
	g.state_time = 0.1
	var early: bool = g.in_parry_window() or g.can_be_parried()
	g.state_time = 0.3
	_check("the tell glints exactly when a slash would parry", not early and g.in_parry_window() and g.can_be_parried(), [early, g.in_parry_window()])
	g.state_time = 0.0
	g._set_state(g.State.ALERT)
	# A landed blow: flinch, sparks, a camera kick and a hit-stop.
	g.health = 99
	g.max_health = 99
	p.global_position = g.global_position - Vector2(40, 0)
	p.aim = Vector2.RIGHT
	p.swing_dir = Vector2.RIGHT
	var sparks_before := _count_script(scene, Fx.Sparks)
	p._cam_kick = Vector2.ZERO
	p._swing_arc = 120.0
	p._swing_reach = 60.0
	p._resolve_blow(1, 0.0, false, {})
	var kicked: Vector2 = p._cam_kick
	var flinch: Vector2 = g._flinch
	_check("a landed blow flinches him away from you, throws sparks and kicks the camera along the blow",
		flinch.x > 3.0 and _count_script(scene, Fx.Sparks) > sparks_before and kicked.x > 2.0, [flinch, kicked])
	await _step(20)
	_check("...and the flinch and the camera kick settle back", g._flinch.length() < 0.5 and p._cam_kick.length() < 0.5, [g._flinch, p._cam_kick])
	# Getting hit: the screen's edge flashes red.
	p.god = false
	p.invuln = 0.0
	p.health = 4
	p.take_damage(1, p.global_position + Vector2(30, 0))
	_check("getting hit flashes the screen's edge and kicks the view away from the blow", p.hurt_flash > 0.2 and p._cam_kick.x < -2.0, [p.hurt_flash, p._cam_kick])
	p.god = true
	g.queue_free()
	await _step(2)

## Committed attacks, footing and the brace: holding doesn't auto-swing; taps in rhythm chain,
## mashing breaks the chain; a full heavy blow knocks a guard off balance and a kick launches
## him; mashing the same opener makes him brace and counter; openings get punished.
func _committed_attacks() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	p.mouse_aim = false
	scene.wave_break = 1e9
	p.aim = Vector2.RIGHT
	# Holding the button winds up a heavy blow; nothing swings until you let go.
	Input.action_press("primary")
	var swung := false
	for i in 40:
		await physics_frame
		swung = swung or p.swing_time > 0.0
	var full: float = p.heavy_ratio()
	Input.action_release("primary")
	await _step(1)
	_check("holding attack winds up a heavy blow instead of swinging over and over", not swung and full >= 1.0, [swung, full])
	_check("...letting go strikes once, and leaves you open", p.swing_time > 0.0 and p.is_open() and p.combo_step == 0, [p.swing_time, p.open_t])
	await _step(60)
	# Rhythm: tap as each blow finishes and the chain goes on to its end (rusty blade: 2 hits).
	p.press_light()
	var s1: int = p.combo_step
	while p.primary_cd > 0.0:
		await physics_frame
	p.press_light()
	_check("a tap in rhythm carries the chain on to its last hit, which leaves you open", s1 == 1 and p.combo_step == 0 and p.is_open(), [s1, p.combo_step, p.open_t])
	await _step(60)
	# Mashing: a tap in the middle of a swing breaks the chain: the next blow is the opener again.
	p.press_light()
	await _step(2)
	p.press_light()   # Too early.
	while p.primary_cd > 0.0:
		await physics_frame
	p.press_light()
	_check("mashing breaks the chain: back to the opener", p.combo_step == 1, [p.combo_step, p.open_t])
	await _step(60)
	# A full heavy blow takes a guard's footing; a kick then launches him much further.
	var g = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	var g2 = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	for e in [g, g2]:
		e.health = 99
		e.max_health = 99
	g2.global_position = p.global_position + Vector2(0, 400)
	g.global_position = p.global_position + Vector2(40, 0)
	g.velocity = Vector2.ZERO
	g._set_state(g.State.ALERT)
	p.combo_step = 0
	p.primary_cd = 0.0
	p.heavy_blow(1.0)
	var off: bool = g.off_balance()
	await _step(40)
	_check("a full heavy blow knocks a guard off balance", off and g.off_balance(), [g.footing, g.off_balance_t])
	var attacked := false
	for i in 20:
		await physics_frame
		attacked = attacked or g.state == g.State.WINDUP or g.state == g.State.LUNGE
	_check("...and a man off balance can't attack", not attacked, g.state)
	p.global_position = g.global_position - Vector2(40, 0)
	p.aim = Vector2.RIGHT
	p.charges = 1
	p._shove()
	var launch: float = g.knock_velocity.length()
	await _step(90)
	g2.global_position = p.global_position + Vector2(40, 0)
	g2._set_state(g2.State.ALERT)
	g2.velocity = Vector2.ZERO
	p.aim = Vector2.RIGHT
	p.charges = 1
	p._shove()
	var plain: float = g2.knock_velocity.length()
	_check("a kick on a man off balance launches him (about twice as far)", launch > plain * 1.7, [launch, plain])
	await _step(90)
	# Mash the same opener at a guard and he braces: the next blow glances off and he counters.
	var b = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	b.health = 99
	b.max_health = 99
	b.footing_max = 20.0
	b.footing = 20.0
	b.global_position = p.global_position + Vector2(40, 0)
	p.aim = Vector2.RIGHT
	for k in 2:
		b._set_state(b.State.ALERT)
		b.facing = Vector2.LEFT
		p.primary_cd = 0.0
		p._mashed = true
		p._light_now()
		await _step(3)
		b.global_position = p.global_position + Vector2(40, 0)
	_check("mashing the same opener makes a guard brace", b.brace_t > 0.0, [b.brace_t, b._sloppy_hits])
	b._set_state(b.State.ALERT)
	b.facing = Vector2.LEFT
	b.global_position = p.global_position + Vector2(40, 0)
	var hp: int = b.health
	p.primary_cd = 0.0
	p._light_now()
	_check("...a light blow glances off his brace, and he answers at once", b.health == hp and b.state == b.State.WINDUP, [hp, b.health, b.state])
	b._set_state(b.State.ALERT)
	b._brace()
	b.facing = Vector2.LEFT
	p.primary_cd = 0.0
	p.combo_step = 0
	p.heavy_blow(1.0)
	_check("...a heavy blow smashes through the brace", b.brace_t <= 0.0 and b.health < hp, [b.brace_t, b.health])
	await _step(30)
	# Openings: they wind up faster (and never feint) while you're open.
	b._set_state(b.State.ALERT)
	p.open_t = 0.5
	b._begin_windup(0.45)
	_check("while you're open they strike faster", b.windup_duration < 0.44, b.windup_duration)
	p.open_t = 0.0
	b._set_state(b.State.ALERT)
	# The Gaoler can't be kicked about... unless he's off balance.
	var gz = scene.debug_panel.spawn("res://scenes/Gaoler.tscn")
	await _step(2)
	gz.health = 99
	gz.global_position = p.global_position + Vector2(40, 0)
	p.aim = Vector2.RIGHT
	p.charges = 1
	p._shove()
	var still: float = gz.knock_velocity.length()
	await _step(20)
	gz._lose_footing(Vector2.ZERO, false)
	gz.global_position = p.global_position + Vector2(40, 0)
	p.charges = 1
	p._shove()
	_check("the Gaoler shrugs off kicks, but off balance even he goes flying", still < 1.0 and gz.knock_velocity.length() > 300.0, [still, gz.knock_velocity.length()])
	# A parry takes his footing too.
	b.footing = b.footing_max
	b.off_balance_t = 0.0
	b.parry(Vector2.RIGHT)
	_check("a parry knocks a man off balance", b.off_balance(), b.off_balance_t)
	# A shieldbearer hit from behind turns his shield on you.
	for e in [g, g2, b, gz]:
		if is_instance_valid(e):
			e.queue_free()
	await _step(2)
	var sb = scene.debug_panel.spawn("res://scenes/Shieldbearer.tscn")
	await _step(2)
	sb.health = 99
	sb.global_position = p.global_position + Vector2(40, 0)
	sb.facing = Vector2.RIGHT   # Back to you.
	sb._set_state(sb.State.ALERT)
	sb.take_damage(1, "blade")
	await _step(30)
	_check("a shieldbearer hit from behind turns his shield on you", sb.facing.dot(Vector2.LEFT) > 0.7, sb.facing)
	for e in [g, g2, b, gz, sb]:
		if is_instance_valid(e):
			e.queue_free()
	await _step(2)

## A fresh guard (or other) for a job test: tough enough not to die of the blow itself.
func _job_dummy(path: String, at: Vector2, face: Vector2) -> Node:
	var e = scene.debug_panel.spawn(path)
	await _step(2)
	e.health = 99
	e.max_health = 99
	e.global_position = at
	e.facing = face
	e.velocity = Vector2.ZERO
	e._set_state(e.State.ALERT)
	return e

func _arm(p: Node, id: String) -> void:
	p.give_weapon(id, true)
	p.switch_to(id)
	p.primary_cd = 0.0
	p.combo_step = 0
	p.open_t = 0.0

## Every weapon's job (Arsenal.gd): what only it does.
func _weapon_jobs() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	p.mouse_aim = false
	scene.wave_break = 1e9
	var space: PhysicsDirectSpaceState2D = p.get_world_2d().direct_space_state
	var home: Vector2 = p.global_position
	# PIKE: a guard with a drop behind him goes over the edge.
	var hz: Node2D = null
	for h in get_nodes_in_group("hazard"):
		if Fx.hazard_at(p, h.global_position) == "pit":
			hz = h
			break
	var out := Vector2.ZERO
	var edge := Vector2.ZERO
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var q: Vector2 = hz.global_position
		while Fx.hazard_at(p, q) != "" and q.distance_to(hz.global_position) < 1500.0:
			q += d * 4.0
		var clear: bool = space.intersect_ray(PhysicsRayQueryParameters2D.create(q, q + d * 110.0, 1 | 64)).is_empty()
		if clear:
			out = d
			edge = q
			break
	p.global_position = edge + out * 80.0
	var g = await _job_dummy("res://scenes/Enemy.tscn", edge + out * 22.0, out)
	p.global_position = edge + out * 80.0
	p.aim = -out
	await _arm(p, "pike")
	p.use_primary()
	for i in 90:
		await physics_frame
		if g.is_dying():
			break
	_check("pike: a thrust at a man with a drop behind him drives him over the edge", g.is_dying() and g._death_cause == "pit", [g.is_dying(), g._death_cause, out])
	await _step(10)
	# A man standing right at the rim, kicked, goes in (he used to bounce off the rim the
	# first frame, as if it were a wall, before the knocked collision mask took effect).
	var rg = await _job_dummy("res://scenes/Enemy.tscn", edge + out * 20.0, out)
	rg.footing = rg.footing_max
	p.global_position = edge + out * 62.0
	p.aim = -out
	p.charges = 1
	p._shove()
	for i in 60:
		await physics_frame
		if rg.is_dying():
			break
	_check("a kick at a man standing right at a pit's rim sends him in", rg.is_dying() and rg._death_cause == "pit", [rg.is_dying(), rg.global_position - edge])
	await _step(10)
	# FLAIL: goes round a shield, and the held whirl hooks men on every side.
	p.global_position = home
	var sb = await _job_dummy("res://scenes/Shieldbearer.tscn", p.global_position + Vector2(90, 0), Vector2.LEFT)
	p.aim = Vector2.RIGHT
	await _arm(p, "flail")
	var hp: int = sb.health
	p.use_primary()
	_check("flail: the chain goes round a raised shield", sb.health < hp and sb.guard_up, [hp, sb.health])
	sb.queue_free()
	await _step(30)
	var l = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + Vector2(-90, 0), Vector2.RIGHT)
	var r = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + Vector2(90, 0), Vector2.LEFT)
	p.aim = Vector2.RIGHT
	p.primary_cd = 0.0
	p.heavy_blow(1.0)
	_check("flail: a held blow whirls round and hooks men on both sides", l.knock_velocity.x > 50.0 and r.knock_velocity.x < -50.0, [l.knock_velocity, r.knock_velocity])
	l.queue_free()
	r.queue_free()
	await _step(30)
	# MAUL: a man it sends into a wall is crushed.
	var wall_dir := Vector2.ZERO
	var wall_at := Vector2.ZERO
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var hit = space.intersect_ray(PhysicsRayQueryParameters2D.create(p.global_position, p.global_position + d * 1500.0, 1))
		if not hit.is_empty() and Fx.hazard_at(p, hit.position - d * 60.0) == "":
			wall_dir = d
			wall_at = hit.position
			break
	var m = await _job_dummy("res://scenes/Enemy.tscn", wall_at - wall_dir * 60.0, -wall_dir)
	p.global_position = wall_at - wall_dir * 110.0
	p.aim = wall_dir
	await _arm(p, "maul")
	var mh: int = m.health
	p.use_primary()
	await _step(40)
	_check("maul: a man it sends into a wall is crushed (2 wounds more)", mh - m.health >= 3, [mh, m.health, wall_dir])
	m.queue_free()
	p.global_position = home
	await _step(10)
	# SWORD: a clean chain's last cut takes his footing outright.
	var sw = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + p.aim * 45.0, -p.aim)
	sw.footing_max = 8.0
	sw.footing = 8.0
	await _arm(p, "sword")
	p.press_light()
	while p.primary_cd > 0.0:
		await physics_frame
	sw.global_position = p.global_position + p.aim * 45.0
	sw._set_state(sw.State.ALERT)
	p.press_light()
	_check("sword: a clean chain's last cut takes even a steady man's footing", sw.off_balance(), [sw.footing, p.combo_step])
	sw.queue_free()
	await _step(30)
	# SKILLET: a held blow rings every head around.
	var a1 = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + p.aim * 40.0, -p.aim)
	var a2 = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + p.aim * 40.0 + p.aim.orthogonal() * 70.0, -p.aim)
	await _arm(p, "skillet")
	for e in [a1, a2]:
		e._set_state(e.State.ALERT)   # Not mid wind-up: the skillet would parry instead.
	p.heavy_blow(1.0)
	_check("skillet: a held BONG rings the heads of the men around", a2.state == a2.State.KNOCKED or a2.state == a2.State.STUNNED, a2.state)
	a1.queue_free()
	a2.queue_free()
	await _step(30)
	# SLING: a stone breaks a wind-up (even a Gaoler's charge) and knocks footing off from afar.
	var gz = await _job_dummy("res://scenes/Gaoler.tscn", p.global_position + p.aim * 200.0, -p.aim)
	gz.charge_pending = true
	gz.windup_duration = 5.0
	gz._set_state(gz.State.WINDUP)
	await _arm(p, "sling")
	var f0: float = gz.footing
	p.use_primary()
	for i in 40:
		await physics_frame
		if gz.state != gz.State.WINDUP:
			break
	_check("sling: a stone breaks off a wind-up, even the Gaoler's charge, and shakes his footing", gz.state != gz.State.WINDUP and not gz.charge_pending and gz.footing < f0, [gz.state, gz.footing, f0])
	gz.queue_free()
	await _step(10)
	# BOW: an arrow hits a man off his feet twice as hard.
	var bw = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + p.aim * 120.0, -p.aim)
	bw._lose_footing(Vector2.ZERO, false)
	await _arm(p, "bow")
	var bh: int = bw.health
	p._spawn_bolt(p.aim, 1, 0.0, 0, true, 2)
	for i in 20:
		await physics_frame
		if bw.health < bh:
			break
	_check("bow: an arrow into a man off his feet hits twice as hard", bh - bw.health == 2, [bh, bw.health])
	bw.queue_free()
	await _step(2)

## Breathing room (playtest: "easy to get trapped"): a capped crowd on the floor with the rest in
## reserve, no more than three attackers at once, a breather after you're hit, and the man who
## hit you steps back.
func _breathing_room() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.debug_start_wave(12)
	await _step(3)
	var on_floor := 0
	for e in get_nodes_in_group("enemy"):
		if not e.is_dying():
			on_floor += 1
	var total: int = scene._wave_roster(12).size()
	_check("a big wave doesn't all pour in: the rest wait in reserve", on_floor == scene.floor_cap() and scene.wave_alive == total and scene.reserve.size() == total - on_floor,
		[on_floor, scene.floor_cap(), scene.wave_alive, total, scene.reserve.size()])
	var before: int = scene.reserve.size()
	for e in get_nodes_in_group("enemy"):
		if not e.is_dying():
			e.take_damage(999, "blade", false)
			break
	await _step(2)
	on_floor = 0
	for e in get_nodes_in_group("enemy"):
		if not e.is_dying():
			on_floor += 1
	_check("...one comes in for each that falls", scene.reserve.size() == before - 1 and on_floor == scene.floor_cap(), [scene.reserve.size(), on_floor])
	_check("no more than three attack at once, however late the wave", scene.squad.slots() <= 3, scene.squad.slots())
	scene.debug_panel.clear_wave()
	await _step(10)
	_check("clearing the wave (debug) sends the reserves home too", scene.reserve.is_empty() and scene.wave_alive <= 0, [scene.reserve.size(), scene.wave_alive])
	# After you're hit: a breather, and the man who hit you backs off.
	var g = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	g.health = 99
	p.god = false
	p.health = 4
	p.invuln = 0.0
	g.global_position = p.global_position + Vector2(30, 0)
	g.lunge_dir = Vector2.LEFT
	g.lunge_landed = false
	g._set_state(g.State.LUNGE)
	g._try_land_lunge()
	p.god = true
	_check("a landed blow gives you a breather", p.health < 4 and p.in_grace() and g.back_off_t > 0.0, [p.health, p.grace_t, g.back_off_t])
	g._set_state(g.State.ALERT)
	g.global_position = p.global_position + Vector2(40, 0)
	var attacked := false
	var d0: float = g.global_position.distance_to(p.global_position)
	for i in 40:
		await physics_frame
		attacked = attacked or g.state == g.State.WINDUP
	_check("...nobody starts an attack on you meanwhile, and he steps back", not attacked and g.global_position.distance_to(p.global_position) > d0 + 10.0,
		[attacked, d0, g.global_position.distance_to(p.global_position)])
	g.queue_free()
	await _step(2)

## Wave modifiers (WaveMods.gd): risk for reward, chosen between waves.
func _wave_mods() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.debug_start_wave(7)
	await _step(3)
	var plain_rate: float = scene.pay_rate
	var plain_cap: int = scene.floor_cap()
	scene.debug_panel.clear_wave()
	for i in 120:
		await physics_frame
		if scene.drafting:
			break
	var offered: Array = scene.mods_offered.duplicate()
	var uniq := {}
	for id in offered:
		uniq[id] = true
	_check("after a wave: three different modifiers are offered for the next", offered.size() == 3 and uniq.size() == 3, offered)
	# The cards are in the break screen; clicking one takes it.
	var cards: Array = []
	for t in scene.get_children():
		if t.has_method("_mods_row"):
			for b in t.find_children("*", "Button", true, false):
				if b.toggle_mode:
					cards.append(b)
	_check("...shown as cards in the break screen", cards.size() == 3, cards.size())
	if cards.size() == 3:
		cards[0].button_pressed = true
		_check("...clicking a card takes it", scene.mods_next.size() == 1, scene.mods_next)
		cards[0].button_pressed = false
		_check("...clicking again drops it", scene.mods_next.is_empty(), scene.mods_next)
	# Take every modifier there is (by hand, for the test) and check what each does.
	scene.mods_offered = ["sharp", "quick", "crowd", "bolts", "steady", "glass", "hungry", "sheer"]
	for id in scene.mods_offered:
		scene.toggle_mod(id)
	scene.debug_start_wave(7)
	await _step(3)
	var g: Node = null
	for e in get_nodes_in_group("enemy"):
		if e.get_script().resource_path.ends_with("Enemy.gd") and not e.is_dying():
			g = e
			break
	var xb := 0
	for e in get_nodes_in_group("enemy"):
		if e.get_script().resource_path.ends_with("Crossbowman.gd"):
			xb += 1
	for sc in scene.reserve:
		if sc == scene.XBOW_SCENE:
			xb += 1
	var base_xb := 0
	for sc in scene._wave_roster(7):
		if sc == scene.XBOW_SCENE:
			base_xb += 1
	_check("the modifiers take hold: sharper, quicker, steadier men who drop no food, and you're glass",
		g.lunge_damage >= 3 and g.windup_time < 0.4 and g.footing_max >= 6.0 and not g.drops_food and p.extra_hurt == 1,
		[g.lunge_damage, g.windup_time, g.footing_max, g.drops_food, p.extra_hurt])
	_check("...a swarm (four more, more room on the floor) and two more crossbowmen",
		scene.wave_alive == scene._wave_roster(7).size() + 6 and scene.floor_cap() == plain_cap + 4 and xb == base_xb + 2,
		[scene.wave_alive, scene._wave_roster(7).size(), scene.floor_cap(), xb, base_xb])
	_check("...and the purse grows by their bonuses", scene.pay_rate > plain_rate * 2.0, [plain_rate, scene.pay_rate])
	# Sheer drop: a fall kills you.
	p.god = false
	p.health = 4
	p._fall("pit")
	_check("sheer drop: a fall kills you outright", p.falls_kill and p.is_dead, [p.falls_kill, p.health])
	p.is_dead = false
	p.health = 4
	p.god = true
	scene.debug_panel.clear_wave()
	for i in 120:
		await physics_frame
		if scene.drafting:
			break
	_check("they last one wave", scene.mods_active.is_empty() and p.extra_hurt == 0 and not p.falls_kill, [scene.mods_active, p.extra_hurt])
	# Nothing's offered before a boss wave.
	scene.debug_start_wave(4)
	await _step(3)
	scene.debug_panel.clear_wave()
	for i in 120:
		await physics_frame
		if scene.drafting:
			break
	_check("no modifiers before a boss wave", scene.mods_offered.is_empty(), scene.mods_offered)
	if scene.drafting:
		scene.toggle_trees()
	await _step(2)

## Grab and throw (Player.gd): men off their feet, crates, dead men's blades, Rift stones.
func _grab_and_throw() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	p.mouse_aim = false
	scene.wave_break = 1e9
	p.aim = Vector2.RIGHT
	var home: Vector2 = p.global_position
	var g = await _job_dummy("res://scenes/Enemy.tscn", home + Vector2(36, 0), Vector2.LEFT)
	_check("you can't grab a man standing firm", not p.try_grab() and p.held == null)
	g._lose_footing(Vector2.ZERO, false)
	g.global_position = home + Vector2(36, 0)
	_check("a man off balance can be grabbed", p.try_grab() and p.held == g and g.held_by == p, [p.held, g.off_balance()])
	Input.action_press("move_down")
	await _step(20)
	Input.action_release("move_down")
	_check("...you carry him (carry art), and he hangs kicking (held art)",
		p.sprite.anim in ["carry", "carry_walk"] and g.sprite.anim == "held", [p.sprite.anim, g.sprite.anim])
	_check("...he goes where you go, held in front of you", g.global_position.distance_to(p.global_position + p.aim * g.hold_reach()) < 8.0, g.global_position - p.global_position)
	# A hostile bolt hits him, not you.
	var hp: int = g.health
	p.god = false
	p.health = 4
	p.invuln = 0.0
	var b := Bolt.new()
	b.hostile = true
	b.direction = Vector2.LEFT
	b.position = g.global_position + Vector2(80, 0)
	scene.add_child(b)
	await _step(8)
	_check("...and while you hold him, their bolts hit him, not you", g.health < hp and p.health == 4, [hp, g.health, p.health])
	p.god = true
	# Throw him into a friend.
	var f = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + Vector2(150, 0), Vector2.LEFT)
	var fh: int = f.health
	p.aim = Vector2.RIGHT
	p.throw_held()
	_check("thrown, he flies", p.held == null and g.held_by == null and g.knock_velocity.length() > 500.0, g.knock_velocity)
	await physics_frame
	_check("...you heave him (heave art), and he tumbles through the air (tumble art)",
		p.sprite.anim == "heave" and g.sprite.anim == "tumble", [p.sprite.anim, g.sprite.anim])
	for i in 40:
		await physics_frame
	_check("...and bowls over the friend he hits, hurting him", f.health < fh and f.state != f.State.ALERT, [fh, f.health, f.state])
	await _step(60)
	# He struggles free if you hold him too long.
	g._lose_footing(Vector2.ZERO, false)
	g.global_position = p.global_position + p.aim * 36.0
	p.try_grab()
	var freed := false
	for i in 150:
		await physics_frame
		if g.held_by == null:
			freed = true
			break
	_check("a held man struggles free after a couple of seconds", freed and p.held == null, [freed, g.held_by])
	# No endless wall-juggling: thrown four times running, he can't be grabbed for a while.
	var grabs := 0
	g.throws_in_row = 0   # (Thrown once already, above.)
	for i in 6:
		g._lose_footing(Vector2.ZERO, false)
		g.global_position = p.global_position + p.aim * 36.0
		if not p.try_grab():
			break
		grabs += 1
		p.throw_held()
		await _step(3)
	_check("a man can be thrown four times running, then not grabbed again for a while", grabs == g.MAX_THROWS and g.no_grip_t > 0.0, [grabs, g.no_grip_t])
	g.no_grip_t = 0.0
	g._lose_footing(Vector2.ZERO, false)
	g.global_position = p.global_position + p.aim * 36.0
	_check("...and after the rest he can be grabbed again", p.try_grab(), g.no_grip_t)
	p.drop_held()
	g.queue_free()
	f.queue_free()
	await _step(30)
	# A crate: grab it, throw it into a man.
	p.global_position = home
	p.aim = Vector2.RIGHT
	var crate = load("res://scripts/Crate.gd").new()
	crate.position = home + Vector2(34, 0)
	scene.add_child(crate)
	var t = await _job_dummy("res://scenes/Enemy.tscn", home + Vector2(200, 0), Vector2.LEFT)
	await _step(2)
	p.global_position = home
	_check("a crate can be picked up", p.try_grab() and p.held_thing == "crate", p.held_thing)
	await _step(20)
	_check("...and carried over your head (carry_over art)", p.sprite.anim in ["carry_over", "carry_over_walk"], p.sprite.anim)
	var th: int = t.health
	t.global_position = home + Vector2(200, 0)
	t._set_state(t.State.ALERT)
	p.throw_held()
	for i in 40:
		await physics_frame
	_check("...and thrown into a man, it hurts him and knocks him back", t.health < th, [th, t.health])
	# A blade: lands again where it falls, to be thrown again.
	var bl := Grabbable.new()
	bl.kind = "blade"
	bl.position = home + Vector2(30, 0)
	scene.add_child(bl)
	await _step(30)
	p.global_position = home
	p.aim = Vector2.RIGHT
	t.global_position = home + Vector2(200, 0)
	t._set_state(t.State.ALERT)
	t.health = 99
	_check("a dead man's blade can be picked up", p.try_grab() and p.held_thing == "blade", p.held_thing)
	p.throw_held()
	for i in 40:
		await physics_frame
	var lying := 0
	for n in get_nodes_in_group("grabbable"):
		if n.kind == "blade":
			lying += 1
	_check("...thrown, it cuts (two wounds) and lands to be picked up again", t.health == 97 and lying == 1, [t.health, lying])
	# Dodge: let go.
	for n in get_nodes_in_group("grabbable"):
		n.global_position = p.global_position + p.aim * 30.0
	p.try_grab()
	p.dodge_cd = 0.0
	p.start_dodge(Vector2.DOWN)
	_check("dodging lets go of what you hold", not p.is_holding(), p.held_thing)
	t.queue_free()
	await _step(30)
	# A Rift-touched leaves a Rift stone; thrown, it calls down lightning.
	for n in get_nodes_in_group("grabbable"):
		n.queue_free()
	var rt = await _job_dummy("res://scenes/RiftTouched.tscn", home + Vector2(0, 120), Vector2.UP)
	rt.take_damage(999, "blade", false)
	await _step(60)
	var stones := 0
	for n in get_nodes_in_group("grabbable"):
		if n.kind == "rift":
			stones += 1
	_check("a Rift-touched leaves a Rift stone behind", stones == 1, stones)
	var v = await _job_dummy("res://scenes/Enemy.tscn", home + Vector2(220, 0), Vector2.LEFT)
	await _step(60)
	p.global_position = home
	for n in get_nodes_in_group("grabbable"):
		n.global_position = home + Vector2(30, 0)
	p.aim = Vector2.RIGHT
	v.global_position = home + Vector2(220, 0)
	v._set_state(v.State.ALERT)
	var vh: int = v.health
	_check("a Rift stone can be picked up", p.try_grab() and p.held_thing == "rift", p.held_thing)
	v.set_physics_process(false)   # Hold still: a squad sidestep would take him off the stone's line.
	p.throw_held()
	for i in 40:
		await physics_frame
	_check("...thrown, it strikes Rift lightning where it lands", v.health < vh or v.shock_flash > 0.0 or v.state == v.State.STUNNED, [vh, v.health, v.state])
	v.queue_free()
	await _step(2)


## G1. The grab-and-throw art is all there: every new animation row has a figure in every frame
## (humans, the Gaoler, the hound), the sheets are the height CharacterSprite expects, and the
## things you throw have their frames (tools/pixelart/characters.py and items.py).
func _grab_art() -> void:
	var CS: Script = load("res://scripts/CharacterSprite.gd")
	var Assets: Script = load("res://scripts/Assets.gd")
	var anims: Array = CS.ANIMS
	var sheets := {"res://assets/art/chars/human/body_prisoner.png": Vector2i(48, 56),
		"res://assets/art/chars/human/body_guard.png": Vector2i(48, 56),
		"res://assets/art/chars/gaoler.png": Vector2i(56, 60),
		"res://assets/art/chars/hound.png": Vector2i(40, 28)}
	var new_anims := ["grab", "carry", "carry_walk", "carry_over", "carry_over_walk", "heave", "held", "tumble"]
	for path: String in sheets:
		var img: Image = Assets.image(path)
		var fs: Vector2i = sheets[path]
		var empty: Array[String] = []
		if img == null or img.get_height() != CS.ROWS * fs.y or img.get_width() != CS.COLS * fs.x:
			_check("character sheet %s is %d rows of %dx%d frames" % [path.get_file(), CS.ROWS, fs.x, fs.y], false, img.get_size() if img else "missing")
			continue
		for di in CS.DIRS.size():
			for a: String in new_anims:
				var row: int = di * anims.size() + anims.find(a)
				for f in int(CS.NFRAMES[a]):
					if not _has_pixels(img, Rect2i(f * fs.x, row * fs.y, fs.x, fs.y)):
						empty.append("%s %s %d" % [CS.DIRS[di], a, f])
		_check("%s has every grab-and-throw frame" % path.get_file(), empty.is_empty(), empty)
	var Th: Script = load("res://scripts/Thrown.gd")
	for what: String in Th.SHEETS:
		var img: Image = Assets.image("res://assets/art/items/%s.png" % what)
		var size: int = Th.SHEETS[what][0]
		var n: int = Th.SHEETS[what][1]
		var ok: bool = img != null and img.get_size() == Vector2i(size * n, size)
		if ok:
			for f in n:
				ok = ok and _has_pixels(img, Rect2i(f * size, 0, size, size))
		_check("the %s has its %d frames of art" % [what, n], ok, img.get_size() if img else "missing")
	_check("a blade lying at a quarter turn shows its quarter-turn frame", Th.frame_for("blade", PI * 0.5) == 4 and Th.frame_for("blade", -PI * 0.5) == 12, Th.frame_for("blade", PI * 0.5))

func _has_pixels(img: Image, r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if img.get_pixel(x, y).a > 0.0:
				return true
	return false
## Playtest bug: the prisoners killed the Gaolwarden on their own. He clubs them back now:
## a pack hurts him, but can't finish him without you.
func _warden_vs_prisoners() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.debug_start_wave(5)
	await _step(5)
	var gw: Node = null
	for e in get_nodes_in_group("boss"):
		gw = e
	for e in get_nodes_in_group("enemy"):
		if e != gw:
			e.take_damage(999, "blade", false)
	p.global_position = gw.global_position + Vector2(0, 900)
	p.set_physics_process(false)
	gw._open_cells(5)
	await _step(2)
	for pr in get_nodes_in_group("prisoner"):
		pr.global_position = gw.global_position + Vector2.from_angle(randf() * TAU) * 70.0
	var hp0: int = gw.health
	for i in 1500:
		await physics_frame
		if gw.is_dying():
			break
	p.set_physics_process(true)
	_check("a pack of prisoners wears the Gaolwarden down, but can't kill him alone", not gw.is_dying() and gw.health < hp0 and gw.health > hp0 / 4, [hp0, gw.health])
	scene.debug_panel.clear_wave()
	await _step(5)


## The upgrade trees speak in pictures: every upgrade has a symbol, and its icons exist.
func _upgrade_symbols() -> void:
	var UT: Script = load("res://scripts/UpgradeTree.gd")
	var Ic: Script = load("res://scripts/Icons.gd")
	var missing := []
	for t in UT.TREES:
		for step in t.nodes:
			for o in (step.fork if step.has("fork") else [step]):
				var sym: Array = UT.SYMBOLS.get(o.id, [])
				if sym.is_empty() or not Ic.has(sym[0]) or (sym[1] != "" and not Ic.has(sym[1])):
					missing.append(o.id)
	_check("every upgrade has a symbol, drawn from icons that exist", missing.is_empty(), missing)

## Options: rebind a control, see every prompt follow it, swap on a clash, save, reset.
func _controls_and_options() -> void:
	var C: Script = load("res://scripts/Controls.gd")
	C.reset()
	_check("the default kick is the right mouse button", C.kb_label("secondary") == "RMB" and C.remap("RMB") == "RMB", C.kb_label("secondary"))
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	C.rebind("secondary", k)
	_check("rebind the kick to K: the action and every RMB prompt follow", C.kb_label("secondary") == "K" and C.remap("RMB") == "K"
		and InputMap.action_has_event("secondary", k), [C.kb_label("secondary"), C.remap("RMB")])
	var f := InputEventKey.new()
	f.physical_keycode = KEY_F
	C.rebind("dodge", f)
	_check("rebind dodge to F (taken by Buy): the two swap, nothing left unbound", C.kb_label("dodge") == "F" and C.kb_label("interact") == "Space", [C.kb_label("dodge"), C.kb_label("interact")])
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	_check("Esc can't be taken: it always pauses", not C.rebind("grab", esc) and C.kb_label("grab") == "Q", C.kb_label("grab"))
	InputMap.load_from_project_settings()
	SaveData.use_file(SaveData.path)   # Read the save back from disk.
	C.apply_saved()
	_check("the rebinds are saved and come back next time", C.kb_label("secondary") == "K" and C.kb_label("dodge") == "F", [C.kb_label("secondary"), C.kb_label("dodge")])
	# The Options screen: a key button per control; click one, press a key, it's bound.
	var o: Control = load("res://scripts/Options.gd").new()
	root.add_child(o)
	await process_frame
	_check("Options lists every rebindable control", o._buttons.size() == C.REBINDABLE.size(), o._buttons.size())
	o._start_rebind("grab")
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	o._input(g)
	_check("...click one, press a key: it's bound, and the button shows it", C.kb_label("grab") == "G" and o._buttons["grab"].text == "G", [C.kb_label("grab"), o._buttons["grab"].text])
	o.queue_free()
	C.reset()
	_check("Reset puts every control back", C.kb_label("secondary") == "RMB" and C.kb_label("dodge") == "Space" and C.kb_label("grab") == "Q")
	await process_frame

## The main menu: Fight, Tutorial, Options, Quit, over the Holding Cells.
func _main_menu() -> void:
	var m: Control = load("res://scenes/Menu.tscn").instantiate()
	root.add_child(m)
	for i in 3:
		await process_frame
	var names := []
	for b in m.find_children("*", "Button", true, false):
		names.append(b.text)
	_check("the main menu offers Fight, Tutorial, Options and Quit", names == ["Fight", "Tutorial", "Options", "Quit"], names)
	var mm: Node = m.get_node_or_null("MenuMusic")
	var mix_ok: bool = mm != null and mm.player.playing and mm.target.drone >= 1.0 and mm.target.lead > 0.0 and mm.target.drums == 0.0
	for i in 40:
		await process_frame
	_check("the menu plays the soundtrack quietly: drone, bass and tune, no drums", mix_ok and mm.weight.lead > 0.0 and mm.weight.drums == 0.0,
		[mm != null, mm.target if mm != null else null, mm.weight if mm != null else null])
	m.open_options()
	await process_frame
	_check("...and Options opens over it", not m._menu.visible and m.find_children("*", "GridContainer", true, false).size() == 1)
	m.queue_free()
	await process_frame
	_check("the game starts at the main menu", ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/Menu.tscn")

## The tutorial: one step at a time, each ticked off when done; no waves, no harm.
func _tutorial_steps() -> void:
	MainScript.tutorial = true
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	var tut: Node = null
	for c in scene.get_children():
		if c.get_script() == load("res://scripts/Tutorial.gd"):
			tut = c
	_check("Tutorial from the menu: a guided practice, you can't be hurt", tut != null and p.god and tut.current() == "move", tut.current() if tut else null)
	if tut == null:
		MainScript.tutorial = false
		return
	var order := []
	var drop_ok := false
	for i in 20:
		if tut.current() == "done":
			break
		if not order.is_empty() and order.back() == tut.current():
			await _step(20)   # Still ticking off the last one.
			continue
		order.append(tut.current())
		match tut.current():
			"move":
				p.global_position += Vector2(0, 0)
				tut._moved = 300.0
			"attack":
				var gs: Array = tut._live_guards()
				if not gs.is_empty():
					gs[0].health -= 3
			"kick":
				var gk: Array = tut._live_guards()
				if not gk.is_empty():
					gk[0].apply_knockback(Vector2.RIGHT * 300.0, 0.3)
			"dodge":
				for d in 6:   # A practice guard's blow can stagger you out of a dodge: try again.
					if tut.current() != "dodge" or tut._done_t > 0.0:
						break
					p.dodge_cd = 0.0
					p.start_dodge(Vector2.RIGHT)
					await _step(30)
			"grab":
				var gg: Array = tut._live_guards()
				if not gg.is_empty():
					gg[0].thrown(Vector2.RIGHT * 500.0)
			"drop":
				var gd: Array = tut._live_guards()
				drop_ok = tut._drop_spot != Vector2.INF and not gd.is_empty() and gd[0].global_position.distance_to(tut._drop_spot) < 30.0
				if not gd.is_empty():
					gd[0]._die("pit")
			"elements":
				tut._elem_i = tut.ELEMENTS.size()
			"buy":
				scene.purse -= 50
			"trees":
				scene.toggle_trees()
		await _step(70)
	_check("the steps go move, attack, kick, into the pit, dodge, grab, buy, upgrades, the elements", order == ["move", "attack", "kick", "drop", "dodge", "grab", "buy", "trees", "elements"], order)
	_check("...the pit step puts a guard by the edge of a real pit or pool", drop_ok)
	_check("...then you're ready: Fight or the menu", tut.current() == "done" and tut._end != null, tut.current())
	_check("...and no wave came while you practised", scene.wave == 0, scene.wave)
	MainScript.tutorial = false

## W1. Guards are armed: every weapon layer shows in every frame a guard plays (all three
## facings, every attack), the sprite follows his weapon (Enemy.weapon, GuardArms.gd), a
## sergeant has the better sword, the wind-up shows which weapon is coming, and a dropped blade
## lies as the one he carried.
func _weapon_art() -> void:
	var CS: Script = load("res://scripts/CharacterSprite.gd")
	var Assets: Script = load("res://scripts/Assets.gd")
	var EnemyScript: Script = load("res://scripts/Enemy.gd")
	var anims: Array = CS.ANIMS
	var played := ["idle", "walk", "crouch", "strike", "kick", "slash", "thrust", "smash", "held", "tumble"]
	for w: String in EnemyScript.WEAPON_LAYERS:
		var path := "res://assets/art/chars/human/weapon_%d.png" % EnemyScript.WEAPON_LAYERS[w]
		var img: Image = Assets.image(path)
		var empty: Array[String] = []
		if img == null or img.get_size() != Vector2i(CS.COLS * 48, CS.ROWS * 56):
			_check("the %s layer is a full sheet" % w, false, img.get_size() if img else "missing")
			continue
		for di in CS.DIRS.size():
			for a: String in played:
				var row: int = di * anims.size() + anims.find(a)
				for f in int(CS.NFRAMES[a]):
					if not _has_pixels(img, Rect2i(f * 48, row * 56, 48, 56)):
						empty.append("%s %s %d" % [CS.DIRS[di], a, f])
		_check("the %s is in his hand in every frame he plays" % w, empty.is_empty(), empty)
	var tongs: Image = Assets.image("res://assets/art/chars/furnace_hand_tongs.png")
	_check("a furnace hand with tongs has his own sheet", tongs != null and tongs.get_size() == Vector2i(CS.COLS * 48, CS.ROWS * 56), tongs.get_size() if tongs else "missing")
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	var p = scene.player
	p.god = true
	var home: Vector2 = p.global_position
	var g = await _job_dummy("res://scenes/Enemy.tscn", home + Vector2(120, 0), Vector2.LEFT)
	var drawn := {}
	for w in ["sword", "spear", "axe", "mace", "cudgel"]:
		g.arm(w)
		drawn[w] = g.sprite.gear.get("weapon", 0)
	_check("a guard is drawn with the weapon he fights with", drawn == {"sword": 1, "spear": 6, "axe": 3, "mace": 4, "cudgel": 5}, drawn)
	var poses := {}
	for w in ["sword", "spear", "axe", "mace"]:
		g.arm(w)
		g._set_state(g.State.WINDUP)
		g._update_sprite(0.016)
		poses[w] = g.sprite.anim
	g._set_state(g.State.ALERT)
	_check("the wind-up shows what's coming: a cut, a long thrust, an axe raised high, a mace cocked back",
		poses == {"sword": "strike", "spear": "thrust", "axe": "smash", "mace": "slash"}, poses)
	g.arm("sword")
	g.set_temperament("sergeant")
	_check("...and a sergeant has the better sword", g.weapon_look() == "sergeant" and g.sprite.gear.get("weapon") == 7, g.weapon_look())
	g.arm("axe")
	var any_axe := false
	for i in 40:
		any_axe = any_axe or g._roll_blade_drop()
	g.arm("sword")
	var any_sword := false
	for i in 40:
		any_sword = any_sword or g._roll_blade_drop()
	_check("an axe is never left to throw; a sword sometimes is", not any_axe and any_sword, [any_axe, any_sword])
	g._drops_blade_now = true
	g._drop_spoils()
	var lying := ""
	for n in get_nodes_in_group("grabbable"):
		lying = n.look
	_check("...and the sergeant's sword lies on the floor as his gilt sword", lying == "blade_sergeant", lying)
	var sb = await _job_dummy("res://scenes/Shieldbearer.tscn", home + Vector2(-120, 0), Vector2.RIGHT)
	sb.arm("spear")
	var xb = await _job_dummy("res://scenes/Crossbowman.tscn", home + Vector2(0, 120), Vector2.UP)
	var fh = await _job_dummy("res://scenes/FurnaceHand.tscn", home + Vector2(0, -120), Vector2.DOWN)
	fh.arm("tongs")
	_check("a Shieldbearer's spear is a short one, a crossbowman holds his crossbow, a furnace hand his tongs",
		sb.sprite.gear.get("weapon") == 8 and xb.sprite.gear.get("weapon") == 9 and fh.sprite.sheet_path.ends_with("furnace_hand_tongs.png"),
		[sb.sprite.gear.get("weapon"), xb.sprite.gear.get("weapon"), fh.sprite.sheet_path])
	var Th: Script = load("res://scripts/Thrown.gd")
	var missing: Array = []
	for k: String in EnemyScript.DROP_LOOKS:
		if not Th.SHEETS.has(EnemyScript.DROP_LOOKS[k]):
			missing.append(k)
	_check("every blade that can be dropped has its sprite", missing.is_empty(), missing)
	for n in [g, sb, xb, fh]:
		n.queue_free()
	for n in get_nodes_in_group("grabbable"):
		n.queue_free()
	await _step(4)

## Guards fight by what they carry (GuardArms.gd).
## A sluice's surge through a crowd: water carries everyone into the reservoir (heavies too),
## and it's a current, not a blow: no SLAM, STAGGERED or GUARD BROKEN spam, no hitstops.
func _sluice_crowd() -> void:
	await _floor_scene()
	scene.player.god = true
	scene._load_floor(1)
	await _step(10)
	scene.player.global_position = Vector2(2020, 1200)
	var pops := {}
	var hook := func(n: Node) -> void:
		if n.get("text") is String and n.get("color") is Color:
			pops[n.text] = pops.get(n.text, 0) + 1
	node_added.connect(hook)
	var kinds := ["Enemy", "Shieldbearer", "Gaoler", "Hound", "Crossbowman", "FurnaceHand", "RiftTouched"]
	var drowned := {}
	var total := 0
	var shoved_ids := {}   # Shoved out sideways on purpose: they may land anywhere.
	for s in get_nodes_in_group("sluice"):
		s.rearm()
		var across := Vector2(-s.flow.y, s.flow.x)
		var gs := []
		for i in kinds.size():
			var g: Node = load("res://scenes/%s.tscn" % kinds[i]).instantiate()
			g.position = s.global_position + s.flow * (30.0 + (i / 2) * 40.0) + across * (-30.0 if i % 2 == 0 else 30.0)
			scene.get_node("Enemies").add_child(g)
			g.died.connect(func(en, cause): drowned[en.get_instance_id()] = cause)
			g.start_hunting()
			gs.append(g)
		total += gs.size() - 1
		shoved_ids[gs[0].get_instance_id()] = true
		await _step(2)
		s.open_gate()
		var shoved := false
		for f in 1500:   # (Drownings in a row slow time down: wait for them, not the clock.)
			await physics_frame
			if not shoved and is_instance_valid(gs[0]) and gs[0].current_t > 0.0:
				shoved = true   # The water has him: he's shoved hard into the side wall.
				gs[0].apply_knockback(across * 700.0, 0.5, true)
			if gs.all(func(x): return not is_instance_valid(x) or x.is_dying()):
				break
			if f > 120 and s._front < 0.0 and not gs.any(func(x): return is_instance_valid(x) and not x.is_dying() and (x.state == x.State.KNOCKED or x.current_t > 0.0)):
				break   # The current is spent and nobody's still sliding.
		for g in gs:
			if is_instance_valid(g) and not g.is_dying():
				g.queue_free()
		await _step(int(s.FLOOD_TIME * 60) + 5)
	node_added.disconnect(hook)
	var wet := 0
	for id in drowned:
		if drowned[id] == "water" and not shoved_ids.has(id):
			wet += 1
	_check("a sluice's surge washes a whole crowd into the reservoir, the Gaoler and shieldbearer too", wet == total, [wet, total])
	_check("the surge is a current, not a blow: no slam, stagger or broken-guard spam", pops.get("SLAM", 0) <= 3 and pops.get("STAGGERED", 0) == 0 and pops.get("GUARD BROKEN", 0) == 0 and pops.get("TOO HEAVY", 0) == 0, pops)

## Hounds bark: whatever the pack is shouting, a hound says it as a dog would.
func _hounds_bark() -> void:
	await _fresh()
	await _free_enemies()
	var said := []
	var hook := func(n: Node) -> void:
		if n.get("text") is String and n.get("color") is Color:
			said.append(n.text)
	node_added.connect(hook)
	var h: Node = load("res://scenes/Hound.tscn").instantiate()
	h.position = Vector2(1250, 200)
	scene.get_node("Enemies").add_child(h)
	h.set_physics_process(false)   # It stays put (it's what it says that's tested).
	await _step(2)
	h.bark("Flank him!")
	var order_said: String = said.back() if not said.is_empty() else ""
	await _step(60)   # (Barks are spaced out.)
	h._bark_cd = 0.0
	h.bark("Run! RUN!")
	var fear_said: String = said.back() if not said.is_empty() else ""
	_check("a hound told to shout an order barks it instead", h.BARKS.has(order_said), order_said)
	_check("...and when the pack breaks, it yelps", h.YELPS.has(fear_said), fear_said)
	# With a man near, the morale cries are his; the hound doesn't say them.
	var g := _guard(Vector2(1300, 200))
	await _step(2)
	var who: Node = scene.squad._anyone_near(Vector2(1250, 200), 400.0)
	_check("a man near gives the pack's cries, not the hound", who == g, who)
	node_added.disconnect(hook)
	await _free_enemies()

## Tab, the real key: it always closes the upgrade trees, opened by hand or by the end of a
## wave, with a tile focused (the UI would take Tab to move focus), even mid-wave.
func _tab_key(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_TAB
	e.physical_keycode = KEY_TAB
	e.pressed = down
	Input.parse_input_event(e)
	await _step(3)

func _trees_tab_key() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	scene.wave_break = 30.0
	scene._open_draft()   # As the end of a wave brings them up.
	await _step(10)
	for t in scene.get_children():
		if t.get_script() == scene.UpgradeTree:
			var bs: Array = t.find_children("*", "Button", true, false)
			bs[3].focus_mode = Control.FOCUS_ALL
			bs[3].grab_focus()
	await _step(2)
	await _tab_key(true)
	await _tab_key(false)
	var closed: bool = not scene.drafting
	await _tab_key(true)
	await _tab_key(false)
	var reopened: bool = scene.drafting
	scene.wave_alive = 3   # However it happened, the trees are up with a wave on.
	await _tab_key(true)
	await _tab_key(false)
	_check("Tab closes the upgrades, though they opened by themselves and a tile has focus", closed, closed)
	_check("...opens them again between waves, and closes them even with a wave on", reopened and not scene.drafting, [reopened, scene.drafting])
	scene.wave_alive = 0

## The HUD shows each armour piece, a knocked-off one included (greyed, to be picked up).
func _armour_hud() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.equip("torso", 3)
	p.equip("head", 2)
	p.armor = p.armor_max
	await _step(2)
	var before: int = scene.hud._armour_piece_count()
	p.god = false
	for i in 2:
		p.invuln = 0.0
		p.take_damage(1, p.global_position + Vector2(30, 0), 100.0)
		await _step(4)
	var after: int = scene.hud._armour_piece_count()
	_check("the HUD shows a picture per armour piece, and keeps one knocked off (to pick up again)",
		before == 2 and after == 2 and p.shed.has("torso"), [before, after, p.shed.keys()])
	p.god = true

## Tier V (wave 16 on): a new perk per tree that doesn't wait on a capstone, then a mastery you
## can buy again and again, dearer each rank.
func _tier_five() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene.wave = 15
	scene.purse = 20000
	scene._open_draft()
	await _step(3)
	var tree: Node = null
	for n in scene.get_children():
		if n.has_signal("bought"):
			tree = n
	for u in ["kick1", "hobnails", "charge", "sweep"]:
		p.upgrades[u] = 3 if u == "kick1" else (2 if u == "charge" else 1)
	_check("tier V waits for wave 16", tree.price_of("thunderfoot") == -1, tree.price_of("thunderfoot"))
	scene.wave = 16
	_check("...then opens without a capstone above it (they're earned from bosses)", tree.price_of("thunderfoot") == 900 and p.capstone_slots == 0, tree.price_of("thunderfoot"))
	var charges0: int = p.secondary_max_charges
	tree.buy("thunderfoot")
	_check("Thunderfoot: another kick charge, and they come back faster", p.secondary_max_charges == charges0 + 1 and p.kick_cd_mult < 1.0, [p.secondary_max_charges, p.kick_cd_mult])
	var kf: float = p.kick_force
	var prices := []
	for i in 3:
		prices.append(tree.price_of("kickmastery"))
		tree.buy("kickmastery")
	_check("a mastery can be bought again and again, dearer each time", prices == [500, 700, 900] and p.upgrades.get("kickmastery", 0) == 3 and p.kick_force > kf * 1.18, [prices, p.kick_force / kf])
	var m0: float = scene.kill_multiplier("blade")
	p.upgrades["legend"] = 1
	p.upgrades["fame"] = 2
	_check("Legend of the Pit and Fame: kills pay more", is_equal_approx(scene.kill_multiplier("blade"), m0 * 1.25 * 1.12), [m0, scene.kill_multiplier("blade")])
	for u in ["kick1", "hobnails", "charge", "sweep", "thunderfoot", "kickmastery", "legend", "fame"]:
		p.upgrades.erase(u)
	scene.toggle_trees()
	await _step(2)

## The late fighters (wave 16 on): a Sworn champion parries until he's knocked off his feet, a
## Pale Hunter's net tangles you, the Hollowed shrugs off stuns but can be kicked about.
func _late_fighters() -> void:
	await _fresh()
	Engine.time_scale = 1.0
	var p = scene.get_node("Player")
	p.god = true
	p.weapon = "rusty"
	var r16: Array = scene._wave_roster(16).map(func(x): return x.resource_path.get_file().get_basename())
	var r17: Array = scene._wave_roster(17).map(func(x): return x.resource_path.get_file().get_basename())
	var r12: Array = scene._wave_roster(12).map(func(x): return x.resource_path.get_file().get_basename())
	_check("wave 16 brings champions and Pale Hunters, 17 the Hollowed too; none before",
		r16.has("Champion") and r16.has("PaleHunter") and r17.has("Hollowed") and not r12.has("Champion") and not r12.has("Hollowed"), [r16, r17])
	# The champion.
	var c = load("res://scenes/Champion.tscn").instantiate()
	c.position = Vector2(1250, 260)
	scene.get_node("Enemies").add_child(c)
	await _step(2)
	c.start_hunting()
	c.set_physics_process(false)
	c.facing = Vector2.LEFT
	c._set_state(c.State.ALERT)
	p.global_position = c.global_position + Vector2(-40, 0)
	p.aim = Vector2.RIGHT
	var hp: int = c.health
	p.primary_cd = 0.0
	p.use_primary()
	await _step(20)
	_check("a Sworn champion parries a blow from the front", c.health == hp, [hp, c.health])
	c._set_state(c.State.ALERT)   # (His answer to the parry would be parried in turn: not this test.)
	c._lose_footing(Vector2.RIGHT, false)
	c.facing = Vector2.LEFT
	p.primary_cd = 0.0
	p.combo_step = 0
	p.use_primary()
	await _step(20)
	_check("...knocked off his feet, he can be cut", c.health < hp, [hp, c.health])
	c.queue_free()
	# The Pale Hunter's net.
	var h = load("res://scenes/PaleHunter.tscn").instantiate()
	h.position = Vector2(1250, 260)
	scene.get_node("Enemies").add_child(h)
	await _step(2)
	h.start_hunting()
	p.global_position = h.global_position + Vector2(-200, 0)
	p.manacled = 0.0
	var net: Node2D = load("res://scripts/Net.gd").new()
	net.position = h.global_position
	net.target = p.global_position
	net.thrower = h
	scene.add_child(net)
	for i in 60:
		await physics_frame
		if p.manacled > 0.0:
			break
	_check("a Pale Hunter's net tangles you: slowed, no rolling", p.manacled > 0.0, p.manacled)
	_check("...and he rushes in", h._rush_t > 0.0, h._rush_t)
	h.queue_free()
	# The Hollowed.
	var w = load("res://scenes/Hollowed.tscn").instantiate()
	w.position = Vector2(1250, 260)
	scene.get_node("Enemies").add_child(w)
	await _step(2)
	w.start_hunting()
	w.apply_knockback(Vector2.RIGHT * 600.0, 2.0)
	_check("the Hollowed can be kicked about (unlike a Gaoler)", w.knock_velocity.length() > 300.0, w.knock_velocity)
	_check("...but stuns barely hold him", w.pending_stun <= 0.6, w.pending_stun)
	_check("...and he takes a lot of cutting", w.max_health >= 10, w.max_health)
	w.queue_free()
	await _step(2)

## The rebalance: veterans each floor, the heat and its elites after the victory, weapon
## levels V and VI, better (and dearer) racks further down.
func _rebalance() -> void:
	await _fresh()
	Engine.time_scale = 1.0
	var p = scene.get_node("Player")
	p.god = true
	# Veterans.
	scene.wave = 3
	var r1: int = scene.veteran_rank()
	scene.wave = 17
	var r4: int = scene.veteran_rank()
	var g := _guard(Vector2(1250, 260))
	await _step(2)
	var hp0: int = g.max_health
	var wu0: float = g.windup_time
	g.make_veteran(r4)
	_check("each floor's men are veterans of a higher rank (0 on the first, 3 on the last)", r1 == 0 and r4 == 3, [r1, r4])
	_check("...tougher and quicker, and he wears it (bronze gauntlets, helm, cuirass)", g.max_health > hp0 and g.windup_time < wu0
		and int(g.sprite.gear.get("hands", 0)) == 3 and int(g.sprite.gear.get("head", 0)) == 3 and int(g.sprite.gear.get("torso", 0)) == 3,
		[g.max_health, g.windup_time, g.sprite.gear])
	# Heat and elites.
	scene.wave = 20
	var h20: int = scene.heat()
	scene.wave = 26
	var h26: int = scene.heat()
	_check("after the victory the heat rises every 5 waves, letting in elite traits", h20 == 0 and h26 == 2 and scene.elite_traits() == ["swift", "ironshod"], [h20, h26, scene.elite_traits()])
	# Blows land harder as the heat rises.
	g.lunge_damage = 1
	scene.wave = 5
	scene._harden(g)
	var hd5: int = g.lunge_damage
	scene.wave = 21
	scene._harden(g)
	var hd21: int = g.lunge_damage
	scene.wave = 26
	scene._harden(g)
	_check("blows: 2 from wave 6, 3 from wave 26 (the heat)", hd5 == 1 and hd21 == 2 and g.lunge_damage == 3, [hd5, hd21, g.lunge_damage])
	scene.wave = 21
	g.lunge_damage = 3
	scene._harden(g)
	_check("...and a man who already hits harder keeps it", g.lunge_damage == 3, g.lunge_damage)
	scene.wave = 26
	var pw: float = g.pay_weight
	var ks: float = g.knock_scale
	g.make_elite("ironshod")
	_check("an elite shows his trait and pays more (Iron-shod: kicks barely shift him)", g.elite == "ironshod" and g.pay_weight > pw and g.knock_scale < ks, [g.elite, g.pay_weight, g.knock_scale])
	g.queue_free()
	scene.wave = 1
	# Weapon levels V and VI.
	p.give_weapon("sword", true)
	p.levels["sword"] = 4
	p.forks["sword"] = "a"
	p.mastery["sword"] = 99
	p.bosses_beaten = 1
	_check("level V waits on a second boss beaten", not p.level_unlocked("sword", 5), p.bosses_beaten)
	p.bosses_beaten = 2
	var d4: Array = p.wstats("sword").dmg
	p.apply_upgrade("lvl:sword")
	var d5: Array = p.wstats("sword").dmg
	_check("level V, Masterwork: +1 damage a hit", p.levels["sword"] == 5 and d5[0] == d4[0] + 1, [d4, d5])
	_check("level VI waits on a third boss", not p.level_unlocked("sword", 6))
	p.bosses_beaten = 3
	var cd5: Array = p.wstats("sword").cd
	p.apply_upgrade("fork2:sword:keen")
	_check("level VI forks: Keen is 15% faster", p.levels["sword"] == 6 and p.wstats("sword").cd[0] < cd5[0] * 0.9, [cd5, p.wstats("sword").cd])
	# Racks.
	var q0: int = scene.item_quality()
	var ps0: float = scene.price_scale()
	scene.floor_index = 3
	_check("further down the racks are dearer, and their throwables better", scene.price_scale() > ps0 and scene.item_quality() == 2 and q0 == 0, [ps0, scene.price_scale(), scene.item_quality()])
	var fp: Dictionary = Arsenal.item_stats("firepot", 2)
	_check("...a masterwork fire pot splashes half again as wide", is_equal_approx(fp.radius, Arsenal.stats("firepot").radius * 1.5), fp)
	scene.floor_index = 0

## Oswin Garrow (wave 35): blades half bite, the Rift feeds him, he steps out of the dark, his
## court comes out as he's worn down.
func _oswin() -> void:
	await _fresh()
	Engine.time_scale = 1.0
	var p = scene.get_node("Player")
	p.god = true
	var r: Array = scene._wave_roster(scene.OSWIN_WAVE)
	_check("wave 35 is Oswin Garrow, with his court", r[0] == scene.OSWIN and r.size() >= 5, r.size())
	var o: Node = _boss("res://scripts/Oswin.gd", Vector2(1250, 260))
	await _step(4)
	_check("he towers over everyone", o.sprite.scale.x > 1.5 and o.boss_name == "OSWIN GARROW", o.sprite.scale)
	var hp: int = o.health
	o.take_damage(4, "blade")
	_check("blades only half bite", o.health == hp - 2, [hp, o.health])
	var hp2: int = o.health
	o.shock(1.0, 3)
	_check("the Rift feeds him", o.health > hp2, [hp2, o.health])
	var before := get_nodes_in_group("enemy").size()
	o.take_damage(int(o.max_health * 0.5), "fire")
	await _step(6)
	var kn: Array = o.knights.duplicate()
	_check("his sworn knights ward him", not kn.is_empty() and o.status_text() == "WARDED" and o.damage_mult("blade") < 0.2, [kn.size(), o.status_text()])
	o.invulnerable = false
	for k: Node in kn:
		k.take_damage(99, "blade")
	await _step(3)
	_check("the last knight down, the ward breaks and he reels", o.is_open() and o.knights.is_empty(), o.status_text())
	var hp3: int = o.health
	o.take_damage(5, "blade")
	_check("...and staggered he takes double, not more", o.health == hp3 - 10, [hp3, o.health])
	o.stun_duration = 0.4
	o.state_time = 0.0
	o.apply_knockback(Vector2.RIGHT * 100.0, 2.0)
	_check("...and blows don't hold him down", o.pending_stun <= 0.4 and o.stun_duration <= 0.4, [o.pending_stun, o.stun_duration])
	_check("worn down, his court steps out of the dark", get_nodes_in_group("enemy").size() > before + 1, [before, get_nodes_in_group("enemy").size()])
	await _free_enemies()

## A long run doesn't eat memory: sprite sheets nobody wears any more are let go, and the dead
## don't pile up without end.
func _memory_caps() -> void:
	await _fresh()
	var CS: Script = load("res://scripts/CharacterSprite.gd")
	var made := []
	for i in 80:
		var s: Node2D = CS.new()
		s.body = "guard"
		s.gear = {"torso": 2}
		s.dyes = {"torso": [float(i) / 80.0, 1.0, 1.0, -1.0]}
		scene.add_child(s)
		made.append(s)
	await _step(2)
	for s in made:
		s.queue_free()
	await _step(2)
	var s2: Node2D = CS.new()
	s2.body = "guard"
	s2.gear = {"torso": 1}
	scene.add_child(s2)
	await _step(2)
	_check("sprite sheets nobody is wearing are let go (the cache stays small)", CS._cache.size() <= CS.CACHE_MAX, CS._cache.size())
	s2.queue_free()
	var Bd: Script = load("res://scripts/Body.gd")
	for i in 60:
		var b: Node2D = Bd.new()
		b.position = Vector2(300 + (i % 10) * 20, 300 + (i / 10) * 20)
		scene.add_child(b)
	await _step(2)
	_check("the dead don't pile up without end", get_nodes_in_group("body").size() <= 40, get_nodes_in_group("body").size())

## The gamepad: noticed everywhere (menus too), the d-pad picks buttons and swaps weapons (it
## doesn't walk), B backs out of menus, and in the trees A buys without rolling you away.
func _pad_button(idx: int, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = idx
	e.pressed = down
	Input.parse_input_event(e)

func _pad_press(idx: int) -> void:
	_pad_button(idx, true)
	await _step(2)
	_pad_button(idx, false)
	await _step(2)

func _gamepad() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var mv_pad := false
	for a in ["move_up", "move_down", "move_left", "move_right"]:
		for ev in InputMap.action_get_events(a):
			if ev is InputEventJoypadButton:
				mv_pad = true
	var wn := false
	for ev in InputMap.action_get_events("weapon_next"):
		if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_DPAD_RIGHT:
			wn = true
	var stick_ui := false
	for ev in InputMap.action_get_events("ui_down"):
		if ev is InputEventJoypadMotion:
			stick_ui = true
	var a_ok := false
	for ev in InputMap.action_get_events("ui_accept"):
		if ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_A:
			a_ok = true
	_check("the d-pad doesn't walk you, it swaps weapons; in menus A presses and the stick or d-pad move", not mv_pad and wn and stick_ui and a_ok, [mv_pad, wn, stick_ui, a_ok])
	PlayerScript.using_pad = false
	await _pad_press(JOY_BUTTON_X)
	_check("touching the pad is noticed anywhere", PlayerScript.using_pad)
	# The trees on a pad: A doesn't roll you, B puts them away; the stick walks, the d-pad picks.
	scene.mods_offered = load("res://scripts/WaveMods.gd").MODS.keys().slice(0, 2)
	scene._open_draft()
	await _step(3)
	var stick_in_trees := false
	for ev in InputMap.action_get_events("ui_down"):
		if ev is InputEventJoypadMotion:
			stick_in_trees = true
	_check("while the trees are open, only the d-pad moves between tiles (the stick walks you)", not stick_in_trees)
	PlayerScript.using_pad = true
	p.dodge_cd = 0.0
	Input.action_press("dodge")
	await _step(2)
	Input.action_release("dodge")
	_check("with the trees open on a pad, A presses buttons and doesn't roll you", p.dodge_time <= 0.0, p.dodge_time)
	# Moving round the trees: right goes on to the next tree at once, LB/RB jump trees, and taking
	# a dare keeps the lit button lit.
	var ut = scene.get_node_or_null("UpgradeTree")
	if ut == null:
		for c in scene.get_children():
			if c.has_method("_wire_focus"):
				ut = c
	await _step(2)
	var cols: Array = ut._cols
	var first_tree_tile: Button = cols[0][0][cols[0][0].size() - 1]
	first_tree_tile.grab_focus()
	await process_frame
	var right_to: Node = first_tree_tile.get_node_or_null(first_tree_tile.focus_neighbor_right)
	_check("on a pad, right from a tree's tile goes straight to the next tree", right_to != null and (cols[1][0] as Array).has(right_to), right_to)
	(cols[0][0][0] as Button).grab_focus()
	await process_frame
	await _pad_press(JOY_BUTTON_RIGHT_SHOULDER)
	await process_frame
	_check("RB jumps to the next tree", (cols[1][0] as Array).has(get_root().gui_get_focus_owner()))
	_check("the dares are on offer in this test", not ut._mod_buttons.is_empty())
	if not ut._mod_buttons.is_empty():
		var mb: Button = ut._mod_buttons[0]
		var key: String = mb.get_meta("fkey")
		mb.grab_focus()
		await process_frame
		mb.button_pressed = not mb.button_pressed   # (Emits toggled: the dare is taken, the trees rebuild.)
		await _step(3)
		var f: Control = get_root().gui_get_focus_owner()
		_check("taking a dare on a pad keeps it lit (you can move on from it)", f != null and f.get_meta("fkey", "") == key, f)
	await _pad_press(JOY_BUTTON_B)
	await _step(2)
	_check("B puts the trees away", not scene.drafting)
	# The pause menu: B resumes.
	var pm: Node = null
	for n in scene.get_children():
		if n.has_method("resume") and n.has_method("pause"):
			pm = n
	pm.pause()
	await _step(2)
	await _pad_press(JOY_BUTTON_B)
	_check("B closes the pause menu", not pm.open and not paused, [pm.open, paused])
	var stick_back := false
	for ev in InputMap.action_get_events("ui_down"):
		if ev is InputEventJoypadMotion:
			stick_back = true
	_check("...and with them closed the stick moves through menus again", stick_back)
	# The trigger: pressed past half, only let go under 0.3, so a resting finger doesn't flicker it.
	var rt := func(v: float) -> void:
		var e := InputEventJoypadMotion.new()
		e.axis = JOY_AXIS_TRIGGER_RIGHT
		e.axis_value = v
		Input.parse_input_event(e)
	rt.call(0.25)
	await process_frame
	var light_touch := Input.is_action_pressed("primary")
	rt.call(0.6)
	await process_frame
	var pulled := Input.is_action_pressed("primary")
	rt.call(0.4)
	await process_frame
	var eased := Input.is_action_pressed("primary")
	rt.call(0.1)
	await process_frame
	_check("the attack trigger: a light touch does nothing, half a pull attacks, easing off a little keeps it held", not light_touch and pulled and eased and not Input.is_action_pressed("primary"), [light_touch, pulled, eased])
	# On a pad: the trigger swings the moment it's pulled; RB holds for a heavy blow.
	PlayerScript.using_pad = true
	var mel: Node = scene.get_node("Player")
	mel.primary_cd = 0.0
	mel.open_t = 0.0
	Input.action_press("primary")
	await physics_frame
	await physics_frame
	var swung_at_once: bool = mel.primary_cd > 0.0
	Input.action_release("primary")
	for i in 90:
		await physics_frame
	mel.primary_cd = 0.0
	mel.open_t = 0.0
	Input.action_press("heavy")
	for i in 20:
		await physics_frame
	var winding: float = mel.heavy_ratio()
	Input.action_release("heavy")
	await physics_frame
	await physics_frame
	_check("on a pad, the trigger cuts at once and RB winds up a heavy blow", swung_at_once and winding > 0.3 and mel.primary_cd > 0.0, [swung_at_once, winding, mel.primary_cd])
	PlayerScript.using_pad = false
	for i in 90:
		await physics_frame
	# A cut with the stick at rest goes to the guard beside you, not where you last walked.
	await _free_enemies()
	PlayerScript.using_pad = true
	p.aim = Vector2.RIGHT
	var gd := _guard(p.global_position + Vector2(0, 48))
	gd.set_physics_process(false)
	await _step(2)
	p.primary_cd = 0.0
	p.use_primary()
	_check("on a pad, with the stick at rest, a cut turns to the guard beside you", p.aim.dot(Vector2.DOWN) > 0.9, p.aim)
	gd.queue_free()
	PlayerScript.using_pad = false
	PlayerScript.using_pad = false
	_check("pad vibration can be turned off in Options (and is on by default)", Pad.vibration())

## A new map every run (Options, FloorBuilder.gd): the Holding Cells built from their sections.
## Every generated floor sells what the hand-made one does, has the boss's ground, cells and
## wave entrances, starts you in the cage, and you can walk from there to the boss and to
## every rack.
func _procedural_floor() -> void:
	var FB: Script = load("res://scripts/FloorBuilder.gd")
	var was: bool = FB.enabled()
	FB.set_enabled(true)
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var bad := []
	var checked := 0
	for k in 10:
		scene.map_seed = k * 31
		scene._load_floor(0)
		await _step(4)
		var lv: Node = scene.level
		var racks := get_nodes_in_group("rack").size()
		var start: Vector2 = lv.world(lv.start)
		var far := []
		for r in get_nodes_in_group("rack"):
			var path: PackedVector2Array = scene.nav.find_path(start, r.global_position)
			if path.size() < 2 or path[path.size() - 1].distance_to(r.global_position) > 60.0:
				far.append(r.item)
		var bp: PackedVector2Array = scene.nav.find_path(start, lv.world(lv.boss_spot))
		var boss_ok: bool = bp.size() > 2 and bp[bp.size() - 1].distance_to(lv.world(lv.boss_spot)) < 60.0
		var ok: bool = lv.has_meta("layout") and racks == 20 and lv.spawns.size() >= 6 and lv.boss_spot != Vector2.INF \
			and lv.cells.size() >= 3 and lv.cage() != null and lv.cage().has_player(p) and boss_ok and far.is_empty() and lv.gates().size() == 2
		if not ok:
			bad.append([lv.get_meta("layout", -1), racks, lv.spawns.size(), lv.cells.size(), boss_ok, far])
		checked += 1
	_check("ten generated Holding Cells floors: all sell everything, all walkable from the cage to the boss and every rack", bad.is_empty() and checked == 10, bad)
	FB.set_enabled(was)
	scene._load_floor(0)
	await _step(4)
	_check("...and with the switch off, the hand-made floor is back", not scene.level.has_meta("layout"))

## No stun-locking a boss: a flurry while he's down doesn't keep him down, then he's steady for a
## moment, and knockdowns close together get shorter. Earned staggers still land.
func _boss_stunlock() -> void:
	await _fresh()
	Engine.time_scale = 1.0
	var p = scene.get_node("Player")
	p.god = true
	var b: Node = _boss("res://scripts/Gaolwarden.gd", Vector2(1250, 260))
	await _step(4)
	b.stagger(1.5, "TEST")
	var down := 0
	for i in 240:
		if i % 10 == 0 and b.state == b.State.STUNNED:
			b.apply_knockback(Vector2.RIGHT.rotated(i * 0.7) * 300.0, 1.2)   # A flurry of kicks.
		await physics_frame
		if b.state == b.State.STUNNED or b.state == b.State.KNOCKED:
			down += 1
		elif down > 0:
			break
	_check("a flurry of kicks on a staggered boss doesn't keep him down (1.5 s stagger, plus his last slide)", down <= 135, down)
	_check("...back up, he's steady for a moment", b.steady_t > 2.0, b.steady_t)
	b.apply_knockback(Vector2.RIGHT * 600.0, 1.2, true)
	b._set_state(b.State.STUNNED)
	await physics_frame
	_check("...and while steady, kicks and slams don't knock him down again", b.state != b.State.STUNNED or b.stun_duration <= 0.05, [b.state, b.stun_duration])
	b.stagger(1.0, "EARNED")
	_check("...but an earned stagger (a move of his gone wrong) still lands", b.state == b.State.STUNNED and b.stun_duration >= 1.0, b.stun_duration)
	await _free_enemies()
	# The Pit Master's poise: spammable, so it waits out his steadiness, and breaks for less each time.
	var pm: Node = _boss("res://scripts/PitMaster.gd", Vector2(1250, 260))
	await _step(4)
	pm.poise = 0.1
	pm._break_poise(1.0)
	var first: float = pm.stun_duration
	pm.steady_t = 0.0
	pm._set_state(pm.State.ALERT)
	pm.steady_t = 0.0
	pm.poise = 0.1
	pm._break_poise(1.0)
	var second: float = pm.stun_duration
	pm._set_state(pm.State.ALERT)
	pm.poise = 0.1
	pm._break_poise(1.0)
	_check("knockdowns close together get shorter; steady, his poise won't break at all", second < first * 0.8 and pm.state != pm.State.STUNNED, [first, second, pm.state])
	await _free_enemies()

## The Brawler origin: fists only (his weapon racks hold throwables), more health, his own
## GRAPPLE tree, suplex, the human shield, a thrown man floors whoever he hits, 6 throws.
func _brawler() -> void:
	PlayerScript.chosen_origin = "brawler"
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.mouse_aim = false
	scene.wave_break = 1e9
	var weapon_racks := 0
	for r in get_nodes_in_group("rack"):
		if r.kind == "weapon" and not Arsenal.is_throwable(r.item):
			weapon_racks += 1
	_check("the Brawler: bare fists, 2 more health, no weapons on the racks", p.weapon == "fists" and p.owned == ["fists"] and p.max_health == 6 and weapon_racks == 0,
		[p.weapon, p.owned, p.max_health, weapon_racks])
	var titles: Array = load("res://scripts/UpgradeTree.gd").trees_for(p).map(func(t): return t.title)
	_check("...his GRAPPLE tree stands in for CROWD", titles == ["KICK", "SURVIVE", "GRAPPLE", "ELEMENTS"], titles)
	_check("...and a man takes 6 throws before NO GRIP, not 4", p.max_throws() == 6)
	p.aim = Vector2.RIGHT
	var home: Vector2 = p.global_position
	var g = await _job_dummy("res://scenes/Enemy.tscn", home + Vector2(36, 0), Vector2.LEFT)
	var other = await _job_dummy("res://scenes/Enemy.tscn", home + Vector2(70, 40), Vector2.LEFT)
	g.health = 10
	g._lose_footing(Vector2.ZERO, false)
	g.global_position = home + Vector2(36, 0)
	_check("...he grabs a man off his feet", p.try_grab() and p.held == g)
	var hp0: int = p.health
	p.invuln = 0.0
	p.take_damage(2, p.global_position + Vector2(80, 0))
	var g_after: int = g.health
	_check("...a blow from in front lands on the man he holds (human shield)", p.health == hp0 and g_after < 10, [p.health, g.health])
	other.global_position = g.global_position + Vector2(20, 30)
	await _step(1)
	p.suplex()
	await _step(2)
	_check("SUPLEX: he's slammed down hurt, and the man beside him is floored", p.held == null and g.health < g_after and other.off_balance(), [p.held, g.health, other.off_balance()])
	await _free_enemies()
	PlayerScript.chosen_origin = "fighter"
	await _combat_scene()
	await _step(2)
	_check("the Pit Fighter keeps the rusty blade and 4 health", scene.player.weapon == "rusty" and scene.player.max_health == 4, [scene.player.weapon, scene.player.max_health])

func _guard_arms() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var defaults := {}
	for path in ["res://scenes/Enemy.tscn", "res://scenes/Shieldbearer.tscn", "res://scenes/Crossbowman.tscn", "res://scenes/Gaoler.tscn", "res://scenes/FurnaceHand.tscn", "res://scenes/RiftTouched.tscn", "res://scenes/Hound.tscn"]:
		var e = scene.debug_panel.spawn(path)
		defaults[Temperament.kind_of(e)] = e.weapon
		e.queue_free()
	_check("every kind carries its own weapon by default (hounds none)",
		defaults == {"Enemy": "sword", "Shieldbearer": "sword", "Crossbowman": "crossbow", "Gaoler": "club", "FurnaceHand": "hammer", "RiftTouched": "glass", "Hound": ""}, defaults)
	var rng := RandomNumberGenerator.new()
	var early := {}
	var late := {}
	for i in 200:
		early[GuardArms.pick("Enemy", 1, rng)] = true
		late[GuardArms.pick("Enemy", 8, rng)] = true
	_check("wave 1 guards carry swords; later waves bring spears, axes, maces and cudgels too",
		early.keys() == ["sword"] and late.has("spear") and late.has("axe") and late.has("mace") and late.has("cudgel"), [early.keys(), late.keys()])
	await _step(2)
	# Each profile against a swordsman.
	var g = await _job_dummy("res://scenes/Enemy.tscn", p.global_position + Vector2(300, 0), Vector2.LEFT)
	var sw := {"range": g.attack_range, "reach": g.lunge_reach(), "windup": g.windup_time, "recover": g.recover_time}
	g.arm("spear")
	_check("spear: strikes from further back, but is slow to recover; a narrow thrust",
		g.attack_range > sw.range + 20.0 and g.lunge_reach() > sw.reach * 1.3 and g.recover_time > sw.recover and g.windup_tell() == "thrust" and not g.drops_blade,
		[g.attack_range, g.lunge_reach(), g.recover_time, g.windup_tell()])
	g.arm("axe")
	_check("axe: a slower wind-up, a wide cleave", g.windup_time > sw.windup * 1.3 and g.windup_tell() == "heavy" and g.arm_dmg == 1, [g.windup_time, g.windup_tell()])
	g.arm("glass")
	_check("glass: fast and erratic", g.windup_time < sw.windup and g.feint_chance >= 0.5 and g.drops_blade, [g.windup_time, g.feint_chance])
	g.arm("hammer")
	_check("hammer: a slam where it comes down", g.windup_tell() == "slam" and g.arm_dmg == 1, g.windup_tell())
	g.arm("sword")
	_check("...and back to a sword: today's speed and reach, and a blade to drop",
		is_equal_approx(g.attack_range, sw.range) and is_equal_approx(g.windup_time, sw.windup) and g.drops_blade, [g.attack_range, g.windup_time])
	# Blows: an axe hits harder; a mace staggers you and cracks armour; a cudgel staggers less.
	var results := {}
	for w in ["sword", "axe", "mace", "cudgel"]:
		g.arm(w)
		p.god = false
		p.health = 6
		p.max_health = 6
		p.armor = 2
		p.armor_max = 2
		p.invuln = 0.0
		p.manacled = 0.0
		p.dodge_time = 0.0
		g.global_position = p.global_position + Vector2(24, 0)
		g.lunge_dir = Vector2.LEFT
		g.lunge_landed = false
		g._set_state(g.State.LUNGE)
		g._try_land_lunge()
		results[w] = [6 + 2 - p.health - p.armor, p.manacled, p.armor]
		p.god = true
		g._set_state(g.State.ALERT)
	_check("an axe hits for one more than a sword", results.axe[0] == results.sword[0] + 1, results)
	_check("a mace staggers you and cracks armour; a cudgel staggers you less, and a sword not at all",
		results.mace[1] > results.cudgel[1] and results.cudgel[1] > 0.0 and results.sword[1] == 0.0 and results.mace[2] < results.cudgel[2], results)
	g.queue_free()
	await _step(2)


## Playtest: the opening banner stayed too long; the cage ride ran backwards at the end; and
## nobody could tell they had to take the cage after a floor's boss.
func _first_steps_and_the_cage() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	_check("a run opens with its banner", scene.hud.message != "" and scene.hud.card_time > 0.0)
	Input.action_press("move_right")
	await _step(12)
	Input.action_release("move_right")
	await _step(2)
	_check("...which goes the moment you start moving", scene.hud.message == "" and scene.hud.card_time <= 0.5, [scene.hud.message, scene.hud.card_time])
	# The descent: the shaft never runs backwards, and it slows right down as the cage lands.
	var D: Script = load("res://scripts/Descent.gd")
	var ride = D.new()
	var last := -1.0
	var backwards := false
	var t := 0.0
	while t < D.FADE * 2.0 + D.RIDE:
		ride._t = t
		if t >= D.FADE and t <= D.FADE + D.RIDE:
			ride._scroll += D.shaft_speed((t - D.FADE) / D.RIDE) / 60.0
		if ride._scroll < last:
			backwards = true
		last = ride._scroll
		t += 1.0 / 60.0
	ride.free()
	_check("the cage ride never runs backwards, and eases to a stop as it lands", not backwards and D.shaft_speed(1.0) < D.shaft_speed(0.5) * 0.1, [backwards, D.shaft_speed(1.0), D.shaft_speed(0.5)])
	# After a floor's boss: a big card, the cage comes down, the trees' button sends you to it.
	scene.wave = 5
	scene.wave_alive = 0
	scene.cage_due = true
	scene._wave_cleared()
	await _step(2)
	_check("after a floor's boss, a big card says the cage is coming down", scene.hud.card_name == "THE CAGE IS COMING DOWN", scene.hud.card_name)
	await _step(90)
	var to_cage: Button = null
	for c in scene.get_children():
		if c.get_script() == scene.UpgradeTree:
			for b in c.find_children("*", "Button", true, false):
				if b.text == "To the cage":
					to_cage = b
	_check("...and the upgrades' Fight button becomes To the cage", to_cage != null)
	if to_cage != null:
		to_cage.pressed.emit()
		await _step(2)
	_check("...which closes them so you can go", not scene.drafting)
	scene.cage_due = false

## The main menu's backdrop: every floor in turn, starting from a random one.
func _menu_floors() -> void:
	var m: Control = load("res://scenes/Menu.tscn").instantiate()
	root.add_child(m)
	await process_frame
	var seen := {}
	for i in 4:
		seen[m._title] = true
		m._floor_t = m.SHOW_TIME
		await process_frame
		await process_frame
	_check("behind the menu, each of the four floors scrolls past in turn", seen.size() == 4, seen.keys())
	m.queue_free()
	await process_frame


## Playtest: every flame you can see can be kicked: braziers tip, wall torches fall, candles are
## snuffed and lantern posts go over; all set back between waves.
func _every_light_kicks() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var lights := 0
	var unkickable := []
	for t in get_nodes_in_group("torch"):
		lights += 1
		if not t.is_in_group("kickable"):
			unkickable.append(t.name)
	for d in get_nodes_in_group("decor"):
		if d.light != null:
			lights += 1
			if not d.is_in_group("kickable"):
				unkickable.append(d.name)
	_check("every light on the floor can be kicked", lights > 0 and unkickable.is_empty(), [lights, unkickable])
	var wall_torch: Node = null
	for t in get_nodes_in_group("torch"):
		if not t.brazier and t.lit:
			wall_torch = t
	if wall_torch != null:
		_check("kick a wall torch: it falls from its bracket and goes out", wall_torch.kicked(Vector2.DOWN) and wall_torch.tipped and not wall_torch.lit)
		wall_torch.rearm()
		_check("...and it's back in its bracket, lit, by the next wave", not wall_torch.tipped and wall_torch.lit)
	var lamp: Node = null
	for d in get_nodes_in_group("decor"):
		if d.light != null:
			lamp = d
	if lamp != null:
		_check("kick a candle or lantern: knocked over and snuffed", lamp.kicked(Vector2.RIGHT) and lamp.knocked and not lamp.light.enabled)
		lamp.rearm()
		_check("...and set back, lit, by the next wave", not lamp.knocked and lamp.light.enabled)

## Frostglass (Throwable.gd, IceField.gd): a frost throwable. Freezes men, turns deep water to
## walkable ice until the next wave, melts under fire, stops lightning.
func _frostglass() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(1)   # The Cistern.
	await _step(10)
	scene.wave_break = 1e9
	_check("frostglass is sold on the racks", get_nodes_in_group("rack").any(func(r): return r.item == "frostglass"))
	# The reservoir's edge, and dry floor beside it.
	var hz: Node2D = null
	for h in get_nodes_in_group("hazard"):
		if h.kill_cause() == "water" and h.size.x > 150.0 and h.size.y > 150.0:
			hz = h
			break
	var space: PhysicsDirectSpaceState2D = p.get_world_2d().direct_space_state
	var out := Vector2.ZERO
	var edge := Vector2.ZERO
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
		var q: Vector2 = hz.global_position
		while (Fx.hazard_at(p, q) != "" or Fx.inside_hazard_rim(p, q) != "") and q.distance_to(hz.global_position) < 2000.0:
			q += d * 4.0
		if space.intersect_ray(PhysicsRayQueryParameters2D.create(q, q + d * 120.0, 1 | 64)).is_empty():
			out = d
			edge = q
			break
	var ice = scene.get_tree().get_first_node_in_group("ice_field")
	# How each guard died, from the game's own signal (a drowned man is freed soon after).
	var deaths := {}
	var watch := func(e: Node) -> void:
		var id := e.get_instance_id()
		e.died.connect(func(_x, cause): deaths[id] = cause)
	# Burst on the edge: the water freezes; a guard in the splash is frozen solid.
	var g = await _job_dummy("res://scenes/Enemy.tscn", edge + out * 40.0, -out)
	watch.call(g)
	var gid: int = g.get_instance_id()
	p.global_position = edge + out * 200.0
	var t := Throwable.new()
	t.kind = "frostglass"
	t.stats = Arsenal.stats("frostglass")
	t.setup(edge, edge)
	scene.add_child(t)
	await _step(12)
	_check("a frostglass burst freezes the water's edge and the man in the splash", ice.covers(edge - out * 40.0) and g.frozen_t > 0.0 and g.state == g.State.STUNNED, [ice.patches.size(), g.frozen_t, g.state])
	var attacked := false
	for i in 30:
		await physics_frame
		attacked = attacked or g.state == g.State.WINDUP or g.state == g.State.LUNGE
	_check("...frozen, he's helpless, and can be grabbed", not attacked and g.grabbable(), [attacked, g.state])
	# Kicked frozen across the ice, he slides like a block.
	p.global_position = g.global_position + out * 40.0
	p.aim = -out
	p.charges = 1
	p._shove()
	var slide: float = g.knock_velocity.length()
	_check("...and a kick sends him sliding far across the ice", slide > p.kick_force * 1.5, [slide, p.kick_force])
	await _step(80)
	_check("...right off the far side of the ice, into the water", deaths.get(gid, "") == "water", deaths)
	g = await _job_dummy("res://scenes/Enemy.tscn", edge - out * 45.0, -out)
	watch.call(g)
	gid = g.get_instance_id()
	g.freeze(3.0)
	await _step(40)
	_check("a man on the frozen water stands on it, and doesn't go in", not g.is_dying() and hz.inside_rim(g.global_position), [g.is_dying(), g.global_position - edge])
	# You walk out onto the frozen reservoir.
	p.global_position = edge + out * 30.0
	var falls: int = p.falls
	var start: Vector2 = p.global_position
	Input.action_press(["move_right", "move_left", "move_down", "move_up"][[Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN].find(out)])
	await _step(25)
	Input.action_release("move_right")
	Input.action_release("move_left")
	Input.action_release("move_down")
	Input.action_release("move_up")
	var walked: float = (p.global_position - start).dot(-out)
	_check("you can walk out onto frozen water", walked > 45.0 and p.falls == falls and hz.inside_rim(p.global_position), [walked, p.falls - falls, hz.inside_rim(p.global_position)])
	# The next wave: the ice cracks, then it's gone, and whoever's on the water goes in.
	g.frozen_t = 0.0
	g.global_position = edge - out * 50.0
	g._set_state(g.State.STUNNED)
	g.stun_duration = 99.0
	scene.debug_start_wave(7)
	await _step(30)
	var still: bool = not g.is_dying() and p.falls == falls and ice.cracking > 0.0
	for i in 150:
		await physics_frame
	_check("the next wave: the ice cracks (a warning), then thaws, and whoever's on the water goes in",
		still and deaths.get(gid, "") == "water" and p.falls > falls and ice.patches.is_empty(), [still, deaths, p.falls - falls, ice.patches.size()])
	scene.debug_panel.clear_wave()
	await _step(10)
	# Fire melts it back to water at once, dropping whoever's on it.
	ice.add_patch(edge, 90.0)
	await _step(3)
	var f = await _job_dummy("res://scenes/Enemy.tscn", edge - out * 40.0, -out)
	watch.call(f)
	var fid: int = f.get_instance_id()
	f._set_state(f.State.STUNNED)
	f.stun_duration = 99.0
	await _step(10)
	var on_ice: bool = not f.is_dying()
	var field = scene.get_tree().get_first_node_in_group("fire_field")
	field.ignite_area(edge - out * 40.0, 40.0, field.FUEL.pitch)
	await _step(20)
	_check("fire melts the ice, and the man on it drops into the water", on_ice and deaths.get(fid, "") == "water", [on_ice, deaths])
	ice._gone()
	await _step(5)
	# Lightning doesn't run through ice: a man on frozen puddle water isn't a conductor.
	var fl = Fx.floor_at(p, p.global_position)
	var wet := Vector2.INF
	for y in range(0, 2000, 16):
		for x in range(0, 2200, 16):
			var w: Vector2 = scene.level.world(Vector2(x, y))
			var fn = Fx.floor_at(p, w)
			if fn != null and fn.material_at(w) == "water" and Fx.hazard_at(p, w) == "" and Fx.inside_hazard_rim(p, w) == "":
				wet = w
				break
		if wet != Vector2.INF:
			break
	var c = await _job_dummy("res://scenes/Enemy.tscn", wet, Vector2.LEFT)
	c.conductive = false
	var before: bool = Lightning.conductive(c)
	ice.add_patch(wet, 60.0)
	_check("frozen water doesn't carry Rift lightning", before and not Lightning.conductive(c), [before, wet])
	ice._gone()
	# Your own splash freezes you too; a dodge breaks you out.
	p.god = false
	p.dodge_time = 0.0
	p.freeze(3.0)
	var frozen: bool = p.frozen_t > 0.0
	var at: Vector2 = p.global_position
	Input.action_press("move_up")
	await _step(10)
	Input.action_release("move_up")
	var held_still: bool = p.global_position.distance_to(at) < 2.0
	p.dodge_cd = 0.0
	Input.action_press("dodge")
	await _step(2)
	Input.action_release("dodge")
	_check("caught in your own splash you're frozen too, until a dodge breaks you out", frozen and held_still and p.frozen_t <= 0.0, [frozen, held_still, p.frozen_t])
	p.god = true
	for e in [c]:
		if is_instance_valid(e):
			e.queue_free()
	await _step(2)


## R1. Frostglass art: the icon (appended last, so no other icon moved), the thrown stone's
## frames, tileable ice for floor and water and the cracks of a thaw, the frozen shell over a
## figure (its pose held while frozen), and the burst.
func _frostglass_art() -> void:
	var Assets: Script = load("res://scripts/Assets.gd")
	var idx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/ui/icons.json")).icons
	var last := 0
	for k in idx:
		last = maxi(last, int(idx[k]))
	_check("the frostglass icon is there, last in the atlas", idx.has("frostglass") and int(idx.frostglass) == last, idx.get("frostglass"))
	var full := true
	for n in ["ice_floor", "ice_water"]:
		var img: Image = Assets.image("res://assets/art/fx/%s.png" % n)
		full = full and img != null and img.get_size() == Vector2i(64, 64) and not img.detect_alpha()
	var thaw: Image = Assets.image("res://assets/art/fx/ice_thaw.png")
	_check("ice tiles for floor and water are solid 64x64; the thaw is cracks on clear",
		full and thaw != null and thaw.detect_alpha() != Image.ALPHA_NONE and _has_pixels(thaw, Rect2i(0, 0, 64, 64)), full)
	var CS: Script = load("res://scripts/CharacterSprite.gd")
	var s = CS.new()
	s.body = "guard"
	root.add_child(s)
	await process_frame
	s.animate(Vector2.DOWN, true, false, "", 0.0, 0.0)
	s.set_frozen(1.0)
	var held: int = s._sprite.frame
	for i in 10:
		s.animate(Vector2.RIGHT, true, false, "", 0.0, 0.05)
	var iced: bool = s._sprite.material is ShaderMaterial and s._sprite.frame == held
	s.set_frozen(0.0)
	_check("frozen, a figure wears the ice shell and holds his pose; thawed, it's gone", iced and s._sprite.material == null, [iced, s._sprite.material])
	s.queue_free()
	var Fx: Script = load("res://scripts/Fx.gd")
	var before := root.get_child_count()
	Fx.frost_burst(root, Vector2.ZERO, 40.0)
	var FrostArt: Script = load("res://scripts/FrostArt.gd")
	_check("the frost burst appears, and an ice patch keeps its shape for a seed",
		get_nodes_in_group("fx_layer").size() > 0 or root.get_child_count() > before and FrostArt.outline(Vector2.ZERO, 40.0, 3) == FrostArt.outline(Vector2.ZERO, 40.0, 3), root.get_child_count())
	await _step(2)

## Playtest: pressing Fight froze the game. Every guard's look (body, gear, dyes, weapon) was
## built pixel by pixel in script, up to three times each, for fifteen stealth-room guards a run
## throws away. Now: no stealth guards in a run, one build per look, outlines from engine image
## ops, and (in the game) the building done off the main thread.
func _sprite_builds() -> void:
	var CS: Script = load("res://scripts/CharacterSprite.gd")
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	_check("a run doesn't build the stealth room's guards", scene.get_node("Enemies").get_child_count() == 0, scene.get_node("Enemies").get_child_count())
	await _step(4)
	# The outline is still there: pixels just outside the figure, dark.
	var e = scene.debug_panel.spawn("res://scenes/Enemy.tscn")
	await _step(2)
	var s = e.sprite
	var layers: Dictionary = s._layer_images()
	var raw := Image.create(s.COLS * s.frame_size.x, s.ROWS * s.frame_size.y, false, Image.FORMAT_RGBA8)
	raw.blend_rect(layers["body"], Rect2i(Vector2i.ZERO, raw.get_size()), Vector2i.ZERO)
	var outlined: Image = s._compose_from({"body": layers["body"]}, {})
	var edge := 0
	for y in range(0, s.frame_size.y):
		for x in range(0, s.frame_size.x):
			if raw.get_pixel(x, y).a == 0.0 and outlined.get_pixel(x, y).a > 0.0:
				edge += 1
				_check_dark(outlined.get_pixel(x, y))
	_check("each figure gets its outline", edge > 20 and not _dark_fail, edge)
	e.queue_free()
	# In the game, looks are built off the main thread; everyone ends up wearing their own.
	CS.force_threads = true
	CS._cache.clear()
	var guards := []
	for i in 4:
		guards.append(scene.debug_panel.spawn("res://scenes/Enemy.tscn"))
	var done := false
	for i in 600:
		await process_frame
		done = guards.all(func(g): return is_instance_valid(g) and g.sprite.is_loaded() and CS._cache.has(g.sprite._key()) and g.sprite._sprite.texture == CS._cache[g.sprite._key()])
		if done and CS._pending.is_empty():
			break
	CS.force_threads = false
	_check("built in the background, every guard ends up in his own look", done and CS._pending.is_empty(), [done, CS._pending.size()])
	for g in guards:
		if is_instance_valid(g):
			g.queue_free()
	await _step(2)

var _dark_fail := false
func _check_dark(c: Color) -> void:
	if c.v > 0.6:
		_dark_fail = true


## Between waves you get about faster; on frostglass ice you're slippery.
func _break_speed_and_ice() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var home: Vector2 = p.global_position
	var walk := func(frames: int) -> float:
		var a: Vector2 = p.global_position
		Input.action_press("move_right")
		for i in frames:
			await physics_frame
		Input.action_release("move_right")
		return p.global_position.distance_to(a)
	var free: float = await walk.call(20)
	p.global_position = home
	scene.debug_start_wave(2)
	await _step(3)
	p.global_position = home
	var fighting: float = await walk.call(20)
	_check("between waves you move faster than in a fight", p.BREAK_SPEED > 1.0 and free > fighting * 1.4, [free, fighting])
	scene.debug_panel.clear_wave()
	await _step(5)
	scene.debug_start_wave(2)
	await _step(3)
	# Off the ice you stop when you let go; on it you slide on.
	p.global_position = home
	await walk.call(20)
	var at: Vector2 = p.global_position
	await _step(10)
	var stopped: float = p.global_position.distance_to(at)
	var ice = scene.get_tree().get_first_node_in_group("ice_field")
	p.global_position = home
	ice.add_patch(home, 200.0)
	await _step(2)
	var on_ice: float = await walk.call(20)
	at = p.global_position
	await _step(10)
	var slid: float = p.global_position.distance_to(at)
	_check("on ice you're slippery: slow to get going, and you slide on when you let go",
		stopped < 1.0 and slid > 15.0 and on_ice < fighting, [stopped, slid, on_ice, fighting])
	ice._gone()
	scene.debug_panel.clear_wave()
	await _step(5)

## Bolts, arrows, sling stones and thrown things fly over tables, crates, braziers and half
## walls; walls and pillars still stop them, and thrown crates still hit men.
func _shots_over_low_cover() -> void:
	await _fresh()
	var p = scene.get_node("Player")
	p.god = true
	var L = load("res://scripts/Layers.gd")
	var low: int = L.PROP | L.LOW_WALL
	var b := Bolt.new()
	b.hostile = true
	var r = load("res://scripts/Rock.gd").new()
	var t = load("res://scripts/Thrown.gd").new()
	scene.add_child(b)
	scene.add_child(r)
	scene.add_child(t)
	_check("bolts, stones and thrown things fly over low cover, and stop at walls",
		b.collision_mask & low == 0 and r.collision_mask & low == 0 and t.collision_mask & low == 0
		and b.collision_mask & L.WORLD and r.collision_mask & L.WORLD and t.collision_mask & L.WORLD
		and t.collision_mask & L.ENEMY, [b.collision_mask, r.collision_mask, t.collision_mask])
	b.queue_free()
	r.queue_free()
	t.queue_free()
	for e in get_nodes_in_group("enemy"):
		e.queue_free()
	await _step(2)
	# A guard behind a table and a crate: your bolt flies over both and hits him.
	var from: Vector2 = p.global_position + Vector2(0, 300)
	var table = load("res://scripts/Wall.gd").new()
	table.low = true
	table.style = "table"
	table.size = Vector2(120, 40)
	table.position = from + Vector2(80, 0)
	scene.add_child(table)
	var crate = load("res://scripts/Crate.gd").new()
	crate.position = from + Vector2(150, 0)
	scene.add_child(crate)
	var g = _guard(from + Vector2(240, 0))
	g.set_physics_process(false)
	g.health = 99
	await _step(3)
	var hp: int = g.health
	var shot := Bolt.new()
	shot.direction = Vector2.RIGHT
	shot.weapon_id = "crossbow"
	shot.position = from
	scene.add_child(shot)
	await _step(30)
	_check("a bolt flies over a table and a crate into the man behind them", g.health < hp and not crate.is_dying(), [hp, g.health])
	# A crossbowman's bolt flies over them into you.
	g.queue_free()
	await _step(2)
	p.god = false
	p.health = p.max_health
	p.global_position = from + Vector2(240, 0)
	var hurt: int = p.health
	var foe := Bolt.new()
	foe.hostile = true
	foe.direction = Vector2.RIGHT
	foe.damage = 1
	foe.position = from
	scene.add_child(foe)
	await _step(30)
	_check("...and so does a crossbowman's, into you", p.health < hurt, [hurt, p.health])
	p.god = true
	# A thrown crate still crashes into a man.
	var g2 = _guard(from + Vector2(240, 0))
	g2.set_physics_process(false)
	g2.health = 99
	await _step(2)
	var hp2: int = g2.health
	var th = load("res://scripts/Thrown.gd").new()
	th.kind = "crate"
	th.dir = Vector2.RIGHT
	th.position = from
	scene.add_child(th)
	await _step(30)
	_check("...and a thrown crate flies over the table into him", g2.health < hp2, [hp2, g2.health])
	table.queue_free()
	if is_instance_valid(crate):
		crate.queue_free()
	await _free_enemies()

## Frostglass over the reservoir warns for the break's last ten seconds: cracks spreading, a
## pulsing edge, groans, and a badge over you while you stand on it. Then it cracks and goes.
func _ice_thaw_warning() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(1)   # The Cistern.
	await _step(10)
	scene.wave_break = 1e9
	var hz: Node2D = null
	for h in get_nodes_in_group("hazard"):
		if h.kill_cause() == "water" and h.size.x > 150.0 and h.size.y > 150.0:
			hz = h
			break
	var ice = load("res://scripts/IceField.gd").ensure(p)
	var spot: Vector2 = hz.global_position + Vector2(0, hz.size.y * 0.25)
	ice.add_patch(spot, 90.0)
	await _step(6)
	p.global_position = spot
	p.velocity = Vector2.ZERO
	await _step(4)
	var calm: bool = ice.warn == 0.0 and not ice.player_at_risk() and ice.thaw_amount() == 0.0
	scene.wave_break = 9.0
	await _step(4)
	var early: float = ice.thaw_amount()
	var at_risk: bool = ice.player_at_risk() and ice._badge.visible
	scene.wave_break = 2.0
	await _step(4)
	var late: float = ice.thaw_amount()
	_check("ten seconds before the wave the ice starts warning, cracking more as the countdown runs down",
		calm and early > 0.0 and late > early and ice.warn > 0.5, [calm, early, late, ice.warn])
	_check("...with a badge over you while you're standing on frozen water", at_risk, [ice.player_at_risk(), ice._badge.visible])
	var falls: int = p.falls
	_check("...and you're still on your feet (it's a warning)", p.falls == falls and not p.is_dead)
	scene.wave_break = 0.05
	await _step(10)
	var cracking: bool = ice.cracking > 0.0 and ice.thaw_amount() >= late
	await _step(150)
	_check("then the wave: the ice cracks for two seconds and goes, and you go in",
		cracking and ice.patches.is_empty() and p.falls > falls, [cracking, ice.patches.size(), p.falls - falls])
	scene.debug_panel.clear_wave()
	await _step(5)

## Rotten catwalks show their state: weight on them sets off a creak badge and a pulsing
## outline, the first time with a hint; if you're on one when it goes, the boards give first.
func _catwalk_warnings() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(1)   # The Cistern.
	await _step(10)
	scene.wave_break = 1e9
	var Plank = load("res://scripts/RottenPlank.gd")
	Plank.hint_shown = false
	var plank = get_nodes_in_group("plank")[0]
	p.global_position = plank.global_position + Vector2(300, 0)
	var gaoler: Node = load("res://scenes/Gaoler.tscn").instantiate()
	gaoler.position = plank.global_position
	scene.get_node("Enemies").add_child(gaoler)
	gaoler.set_physics_process(false)
	await _step(12)
	_check("a heavy man on a rotten catwalk: it creaks, a badge goes up, and it's not gone yet",
		plank.warning() and plank.danger() > 0.0 and not plank.broken, [plank.warning(), plank.danger(), plank.broken])
	_check("...and the first time, a hint says why", plank._hint_t > 0.0 and Plank.hint_shown)
	var d0: float = plank.danger()
	await _step(20)
	_check("...the strain builds while he stands there", plank.danger() > d0 and not plank.broken, [d0, plank.danger()])
	await _step(70)
	_check("...then it breaks", plank.broken)
	await _free_enemies()
	await _step(2)
	plank.rearm()
	await _step(4)
	var g2 = _guard(plank.global_position + Vector2(0, 200))
	g2.set_physics_process(false)
	Plank.hint_shown = true
	plank._hint_t = 0.0
	await _step(4)
	_check("no warning with nothing heavy on it", not plank.warning(), plank.danger())
	await _free_enemies()
	# You're on it when it goes: the boards give, and you have a moment to get off.
	var r: Rect2 = plank.area()
	var wide: bool = r.size.x >= r.size.y
	var off: Vector2 = (Vector2(r.size.x * 0.5 + 40.0, 0.0) if wide else Vector2(0.0, r.size.y * 0.5 + 40.0))
	p.global_position = r.get_center() + off * 0.8
	p.velocity = Vector2.ZERO
	await _step(2)
	var falls: int = p.falls
	plank.break_up("TEST")
	await _step(2)
	var gave: bool = plank.giving > 0.0 and not plank.broken and plank.warning()
	p.global_position = r.get_center() + off * 1.3
	await _step(70)
	_check("the boards give under you first, and you get off in time", gave and plank.broken and p.falls == falls, [gave, plank.broken, p.falls - falls])
	plank.rearm()
	await _step(4)
	p.global_position = r.get_center()
	await _step(2)
	plank.break_up("TEST")
	await _step(70)
	_check("...stay on, and you go in", plank.broken and p.falls > falls, [plank.broken, p.falls - falls])
	await _step(60)
	plank.rearm()
	await _step(4)

## Break every catwalk round the Cistern's island with you on it: the crew throw a new board
## down within a few seconds. And guards stranded out there get a board too.
func _catwalk_crew() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(1)   # The Cistern.
	await _step(10)
	scene.wave_break = 1e9
	var planks: Array = get_nodes_in_group("plank")
	var island := Vector2.ZERO
	for pl in planks:
		island += pl.global_position / float(planks.size())
	var crew = get_first_node_in_group("catwalk_crew")
	var nav = get_first_node_in_group("nav")
	p.global_position = island
	p.velocity = Vector2.ZERO
	for pl in planks:
		pl.break_up("TEST")
	await _step(10)
	var all_broken: bool = planks.all(func(pl): return pl.broken)
	var far: Vector2 = planks[0].global_position + (planks[0].global_position - island).normalized() * 400.0
	var cut_off: bool = nav.find_path(island, far).is_empty() or not _reachable(nav, island, far)
	var relaid0: int = crew.relaid
	await _step(140)
	var waited: bool = crew.relaid == relaid0
	await _step(120)
	_check("all the catwalks to the island down with you on it: you're cut off, for a moment",
		crew != null and all_broken and cut_off and waited, [crew != null, all_broken, cut_off, waited])
	_check("...then the crew throw a new board down, and you can walk off",
		crew.relaid > relaid0 and planks.any(func(pl): return not pl.broken) and _reachable(nav, p.global_position, far), [crew.relaid, relaid0])
	# A guard stranded on the island mid-wave, you on the far side: he gets a board too.
	for pl in planks:
		pl.rearm()
	await _step(4)
	p.global_position = far
	var g = _guard(island)
	g.set_physics_process(false)
	g.health = 99
	scene.wave_alive = 1
	await _step(4)
	for pl in planks:
		pl.break_up("TEST")
	await _step(10)
	var stranded: bool = not g.is_dying() and not _reachable(nav, far, island)
	var relaid1: int = crew.relaid
	await _step(260)
	_check("a guard stranded on the island mid-wave: the crew lay a board so the wave can be finished",
		stranded and crew.relaid > relaid1 and _reachable(nav, far, g.global_position), [stranded, crew.relaid - relaid1])
	scene.wave_alive = 0
	await _free_enemies()
	for pl in planks:
		pl.rearm()
	await _step(4)

func _reachable(nav: Node, a: Vector2, b: Vector2) -> bool:
	var i: int = nav.cell_index(b)
	return i >= 0 and nav.reachable_from(a)[i] == 1


## Playtest: the end of a run shows what it came to, then takes you back to the menu.
func _run_summary() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	scene.score = 1234
	scene.kills = {"pit": 3, "blade": 2, "fire": 1}
	scene.best_chain = 4
	scene.run_time = 125.0
	p.invuln = 0.0
	p.take_damage(99, p.global_position + Vector2(-30, 0))
	var rs: Node = null
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000:
		await process_frame
		rs = get_first_node_in_group("run_summary")
		if rs != null:
			break
	_check("you fell", p.is_dead, p.health)
	_check("when you fall, the run's tally comes up (and the game stops behind it)", rs != null and paused, [rs, paused])
	if rs == null:
		return
	var texts := []
	for l in rs.find_children("*", "Label", true, false):
		texts.append(l.text)
	_check("...with the score and the run's numbers", texts.has("1234") and texts.has("6") and texts.has("4") and texts.has("2:05"), texts)
	var names := []
	for b in rs.find_children("*", "Button", true, false):
		names.append(b.text)
	_check("...and a way back to the menu, or straight into another run", names == ["Main menu", "Fight again"], names)
	var pm: Node = null
	for n in scene.get_children():
		if n.has_method("resume") and n.has_method("restart"):
			pm = n
	var esc := InputEventAction.new(); esc.action = "menu"; esc.pressed = true
	pm._unhandled_input(esc)
	_check("Esc doesn't open the pause menu over it", not pm.open)
	rs.queue_free()
	paused = false
	await process_frame


## Playtest: a proper fullscreen, and the mouse kept in the window (no stray clicks outside).
func _display_settings() -> void:
	var D: Script = load("res://scripts/Display.gd")
	_check("fullscreen and a confined mouse by default", D.fullscreen() and D.confine_mouse())
	D.set_fullscreen(false)
	D.set_confine_mouse(false)
	SaveData.use_file(SaveData.path)
	_check("both are switches, and saved", not D.fullscreen() and not D.confine_mouse())
	var f11 := InputEventKey.new()
	f11.physical_keycode = KEY_F11
	f11.pressed = true
	_check("F11 flips fullscreen", D.handle_key(f11) and D.fullscreen())
	var o: Control = load("res://scripts/Options.gd").new()
	root.add_child(o)
	await process_frame
	var switches := o.find_children("*", "CheckButton", true, false)
	_check("Options has a switch for each (pad vibration and new maps too)", switches.size() == 4, switches.size())
	o.queue_free()
	D.set_confine_mouse(true)
	await process_frame


## No shot puts a brazier out: they fly over the bowl. Your arrows and bolts catch fire in it.
func _shots_over_braziers() -> void:
	await _fresh()
	var p = scene.get_node("Player")
	p.god = true
	var torch: Node2D = null
	for t in get_nodes_in_group("torch"):
		if t.get("brazier") == true and t.lit:
			torch = t
			break
	if torch == null:
		var T = load("res://scripts/Torch.gd")
		torch = T.new()
		torch.brazier = true
		torch.position = p.global_position + Vector2(0, 200)
		scene.add_child(torch)
		await _step(2)
	var from: Vector2 = torch.global_position + Vector2(-120, 0)
	p.global_position = from + Vector2(0, -150)
	var lit_by := []
	for kind in ["weapon", "plain", "hostile", "rock"]:
		var shot: Node
		if kind == "rock":
			shot = load("res://scripts/Rock.gd").new()
			shot.setup(from, from + Vector2(240, 0))
		else:
			shot = Bolt.new()
			shot.direction = Vector2.RIGHT
			shot.position = from
			shot.weapon_id = "crossbow" if kind == "weapon" else ""
			shot.hostile = kind == "hostile"
		scene.add_child(shot)
		await _step(10)   # Past the flame.
		if kind != "rock" and is_instance_valid(shot):
			lit_by.append(shot.flaming)
		await _step(14)
		if not torch.lit:
			break
	_check("bolts, arrows and stones fly over a brazier and leave it lit; bolts catch fire in it, theirs too",
		torch.lit and lit_by == [true, true, true], [torch.lit, lit_by])
	# Their bolt, lit by the brazier, sets you alight where it hits.
	p.god = false
	p.health = p.max_health
	p.global_position = torch.global_position + Vector2(160, 0)
	p.velocity = Vector2.ZERO
	var hb := Bolt.new()
	hb.direction = Vector2.RIGHT
	hb.position = from
	hb.hostile = true
	scene.add_child(hb)
	for i in 60:
		await physics_frame
		if p.burn_time > 0.0:
			break
	_check("...and a burning bolt of theirs sets you on fire", p.burn_time > 0.0, p.burn_time)
	p.extinguish_fire()
	p.god = true

# --- Ambience: each floor's beds and one-shots (Ambience.gd) ---------------------------------

func _ambience() -> void:
	const AmbienceScript = preload("res://scripts/Ambience.gd")
	const SfxScript = preload("res://scripts/Sfx.gd")
	# Every sound the settings name is there and loads (all its variations).
	var missing: Array = []
	for id: String in AmbienceScript.FLOORS:
		var cfg: Dictionary = AmbienceScript.FLOORS[id]
		var names: Array = []
		for b: Array in cfg["beds"]:
			names.append(b[0])
		for sh: Dictionary in cfg["shots"]:
			names.append(sh["sound"])
		for n: String in names:
			var st := SfxScript.stream(n)
			if st == null or (st is AudioStreamRandomizer and (st as AudioStreamRandomizer).streams_count < 1):
				missing.append(n)
	_check("every floor's ambience sounds exist and load", missing.is_empty()
		and AmbienceScript.FLOORS.keys() == ["prison", "cistern", "foundry", "arena"], missing)

	# The run starts in the Penance Cells, and its ambience starts with it.
	await _floor_scene()
	scene.wave_break = 1e9
	scene.player.god = true
	var lv = scene.level
	var amb = lv.ambience()
	var n_beds: int = AmbienceScript.FLOORS["prison"]["beds"].size() * AmbienceScript.BED_SPOTS.size()
	_check("the Penance Cells' ambience beds play, spread over the floor, on the Ambience bus",
		amb != null and amb.floor_id == "prison" and amb.beds.size() == n_beds
		and amb.beds.all(func(b): return b.playing and b.stream != null and b.bus == "Ambience" and lv.rect().has_point(b.global_position)),
		[amb.beds.size() if amb != null else -1, n_beds])
	var bus := AudioServer.get_bus_index("Ambience")
	_check("the Ambience bus feeds the SFX bus (its echo, and the Sound volume)", bus != -1 and AudioServer.get_bus_send(bus) == &"SFX")
	# Its one-shots come now and then, somewhere on this floor.
	for k in amb._wait.size():
		amb._wait[k] = 0.0
	amb._gap = 0.0
	for i in 3:
		await process_frame   # The ambience runs in _process (physics frames can bunch up).
	var shots: Array = amb.get_children().filter(func(c): return c is AudioStreamPlayer2D and not amb.beds.has(c))
	_check("its one-shots (drips, chains, a far-off moan...) play on this floor", amb.shots_played >= 1 and shots.size() >= 1
		and shots.all(func(c): return lv.rect().grow(1.0).has_point(c.global_position) and c.bus == "Ambience"),
		[amb.shots_played, shots.size()])
	# Every kind of one-shot on every floor plays.
	var silent: Array = []
	for id: String in AmbienceScript.FLOORS:
		for sh: Dictionary in AmbienceScript.FLOORS[id]["shots"]:
			if amb.play_shot(sh, scene.player.global_position) == null:
				silent.append(sh["sound"])
	_check("every floor's one-shots play", silent.is_empty(), silent)

	# Down to the Weeping Cistern: the Cells' ambience goes with the floor, the Cistern's starts.
	scene._load_floor(1)
	await _step(3)
	var cis = scene.level.ambience()
	_check("a new floor brings its own ambience and the old floor's stops", not is_instance_valid(amb) and cis != null and cis.floor_id == "cistern"
		and cis.beds.size() > 0 and cis.beds.all(func(b): return b.playing) and get_nodes_in_group("ambience").size() == 1)

	# After the Pit Master: every floor is joined up, each keeps its ambience in its own rooms.
	scene.wave = 20
	scene.won = true
	scene._connect_world()
	await _step(3)
	var ambs := get_nodes_in_group("ambience")
	var ids := []
	var placed := true
	for a in ambs:
		ids.append(a.floor_id)
		var r: Rect2 = a.get_parent().rect()
		for b in a.beds:
			placed = placed and r.has_point(b.global_position) and b.playing
	ids.sort()
	_check("with the floors joined up, each floor's ambience plays from its own rooms", ids == ["arena", "cistern", "foundry", "prison"] and placed, ids)
	var here := 0
	for a in ambs:
		if a._here(scene.player.global_position):
			here += 1
	_check("one-shots only come from the floor you're on (or the one through the gate)", here >= 1 and here <= 2, here)

	# The pause menu's Sound and Ambience volumes.
	var menu: Node = null
	for c in scene.get_children():
		if c.has_method("cycle_ambience"):
			menu = c
	var was_amb := AmbienceScript.volume_setting()
	var was_sfx := SfxScript.volume_setting()
	var seen := []
	for i in 4:
		menu.cycle_ambience()
		seen.append(AmbienceScript.volume_setting())
	AmbienceScript.set_volume_setting(0.0)
	var amb_muted := AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience"))
	AmbienceScript.set_volume_setting(0.4)
	var amb_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience"))
	menu.cycle_sound()
	var sfx_changed := SfxScript.volume_setting() != was_sfx
	SfxScript.set_volume_setting(0.0)
	var sfx_muted := AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX"))
	AmbienceScript.set_volume_setting(was_amb)
	SfxScript.set_volume_setting(was_sfx)
	_check("the pause menu steps the Ambience and Sound volumes (saved) and they set their buses",
		seen.size() == 4 and seen.has(0.0) and seen.has(1.0) and amb_muted and absf(amb_db - linear_to_db(0.4)) < 0.1
		and sfx_changed and sfx_muted and not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), seen)
	# Options (from the pause menu or the main menu) has Music, Sound and Ambience sliders.
	var opts: Control = load("res://scripts/Options.gd").new()
	root.add_child(opts)
	await process_frame
	var sliders := opts.find_children("*", "HSlider", true, false)
	if sliders.size() == 3:
		(sliders[1] as HSlider).value = 0.35
		(sliders[2] as HSlider).value = 0.55
	var slid := [SfxScript.volume_setting(), AmbienceScript.volume_setting()]
	opts.queue_free()
	AmbienceScript.set_volume_setting(was_amb)
	SfxScript.set_volume_setting(was_sfx)
	_check("Options has Music, Sound and Ambience sliders, and they set the volumes",
		sliders.size() == 3 and absf(float(slid[0]) - 0.35) < 0.01 and absf(float(slid[1]) - 0.55) < 0.01, [sliders.size(), slid])
	scene.queue_free()
	scene = null
	await process_frame

## Armour is the pieces you wear: each soaks a blow (the bronze cuirass and helm dent first) and is
## knocked off onto the floor, to be grabbed back; lost in a pit; back when the wave's cleared.
## The cuirass and helm are heavy: they shorten your roll.
func _armour_pieces() -> void:
	await _fresh()
	var p = scene.get_node("Player")
	p.god = false
	p.health = p.max_health
	p.equip("torso", 2)
	p.equip("head", 3)
	p.armor = p.armor_max
	var hit := func(dmg: int) -> void:
		p.invuln = 0.0
		p.dodge_time = 0.0
		p.take_damage(dmg, p.global_position + Vector2(-30, 0), 0.0)
	_check("mail (1) and a bronze helm (2): three armour", p.armor == 3 and p.armor_max == 3, [p.armor, p.armor_max])
	hit.call(1)
	_check("a blow dents the bronze helm; it stays on", p.armor == 2 and p.gear().get("head", -1) == 3 and p.health == p.max_health, [p.armor, p.gear()])
	hit.call(1)
	await _step(1)
	var flying: Array = get_nodes_in_group("gear_pickup").filter(func(g): return g.shed)
	_check("the next knocks the mail off you", not p.gear().has("torso") and flying.size() == 1 and flying[0].slot == "torso"
		and p.armor == 1 and p.armor_max == 3 and p.health == p.max_health, [p.gear(), flying.size(), p.armor, p.armor_max])
	await _step(30)
	var g: Node = flying[0]
	var d: float = g.global_position.distance_to(p.global_position)
	_check("...it flies off, away from the blow, and lands on the floor", d > 40.0 and g.global_position.x > p.global_position.x - 5.0, [d, g.global_position - p.global_position])
	p.global_position = g.global_position
	await _step(2)
	_check("grab it back, and it's on you again, whole", p.pick_up() and p.gear().get("torso", -1) == 2 and p.armor == 2 and p.shed.is_empty(), [p.gear(), p.armor])
	# A big blow: the piece is knocked off and the rest gets through.
	p.equip("head", 1)
	p.armor = p.armor_max
	hit.call(3)
	await _step(1)
	_check("a hard blow knocks pieces off and the rest gets through", p.armor == 0 and p.health == p.max_health - 1, [p.armor, p.health])
	await _step(30)
	p.armor = p.armor_max   # The wave's cleared.
	await _step(2)
	_check("clearing the wave puts everything knocked off back on you", p.gear().get("torso", -1) == 2 and p.gear().get("head", -1) == 1
		and p.armor == 2 and get_nodes_in_group("gear_pickup").filter(func(x): return x.shed).is_empty(), [p.gear(), p.armor])
	# Knocked into a pit: gone.
	var hz: Node2D = get_nodes_in_group("hazard")[0]
	var pit_at: Vector2 = hz.global_position
	p.global_position = pit_at + Vector2(0, -float(hz.get("size").y) * 0.5 - 70.0)
	await _step(2)
	if Fx.hazard_at(p, pit_at) != "":
		p.equip("back", 1)
		p.armor = p.armor_max
		p.equip("torso", 2)
		p.invuln = 0.0
		p.dodge_time = 0.0
		var before: int = p.armor_max
		p.take_damage(1, p.global_position + Vector2(0, -60), 0.0)   # One piece goes...
		var lost := ""
		for slot in p.shed.keys():
			lost = slot
			p.shed[slot].global_position = pit_at
			p.shed[slot]._fly = Vector2.ZERO
		await _step(80)   # (The blow's hit-stop slows the flight.)
		_check("a piece knocked into a pit is gone (and doesn't come back)", lost != "" and not p.shed.has(lost) and p.armor_max == before - 1, [lost, p.armor_max, before])
		p.armor = p.armor_max
	# Weight.
	p.sprite.set_all_gear({"hands": 0})
	p.armor = p.armor_max
	var light: float = p.roll_scale()
	p.equip("head", 3)
	var one: float = p.roll_scale()
	var one_heavy: bool = p.is_heavy()
	p.equip("feet", 3)
	p.equip("hands", 3)
	var greaves: float = p.roll_scale()
	var greaves_heavy: bool = p.is_heavy()
	p.equip("torso", 3)
	_check("the bronze helm and cuirass each shorten your roll, and in both you're heavy; greaves and gauntlets don't",
		light == 1.0 and one < light and greaves == one and not greaves_heavy and p.roll_scale() < one
		and not one_heavy and p.is_heavy(), [light, one, greaves, p.roll_scale()])
	p.sprite.set_all_gear({"hands": 0})
	_check("the card says so: armour, and heavy", p.gear_change_text("torso", 3).begins_with("armour +2") and p.gear_change_text("torso", 3).contains("heavy"), p.gear_change_text("torso", 3))
	p.sprite.set_all_gear({"hands": 0})
	p.armor = p.armor_max
	p.god = true
	await _free_enemies()

## Heavy armour on a rotten catwalk: it creaks and gives under you, like under a Gaoler.
func _heavy_armour_boards() -> void:
	MainScript.use_test_room = false
	await _combat_scene()
	MainScript.use_test_room = true
	await _step(4)
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	scene._load_floor(1)   # The Cistern.
	await _step(10)
	scene.wave_break = 1e9
	var plank = get_nodes_in_group("plank")[0]
	p.equip("torso", 2)
	p.global_position = plank.global_position
	p.velocity = Vector2.ZERO
	await _step(20)
	var light_ok: bool = not plank.warning() and not plank.broken
	p.equip("torso", 3)
	p.equip("head", 3)
	await _step(12)
	var warned: bool = plank.warning() and not plank.broken
	await _step(90)
	_check("light armour crosses a rotten catwalk; in heavy armour it creaks, warns and gives under you",
		light_ok and warned and (plank.broken or plank.giving > 0.0), [light_ok, warned, plank.broken, plank.giving])
	await _step(60)
	plank.rearm()
	p.sprite.set_all_gear({"hands": 0})
	p.armor = p.armor_max
	await _step(4)

## Relics (Relics.gd): each one changes a rule, tried here by doing the thing it's about.
func _relics() -> void:
	await _fresh()
	var p = scene.get_node("Player")
	var Relics = load("res://scripts/Relics.gd")
	var Icons = load("res://scripts/Icons.gd")
	_check("a dozen relics, each with a picture, a name and a line", Relics.ALL.size() == 12 and Relics.ALL.values().all(func(d):
		return Icons.has(d.sym[0]) and (d.sym[1] == "" or Icons.has(d.sym[1])) and d.name != "" and d.desc.length() < 90), Relics.ALL.size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var o: Array = Relics.offer(rng, {"echo": true})
	_check("three are offered, all different, none you have", o.size() == 3 and not o.has("echo") and o[0] != o[1] and o[1] != o[2] and o[0] != o[2], o)
	await _free_enemies()
	await _step(2)
	var home := Vector2(300, 420)
	var foe := func(at: Vector2) -> Node:
		var g: Node = _guard(at)
		g.max_health = 30
		g.health = 30
		g.set_physics_process(false)
		return g
	var ready := func() -> void:
		p.global_position = home
		p.velocity = Vector2.ZERO
		p.hurt_velocity = Vector2.ZERO
		p.knocked = false
		p.aim = Vector2.RIGHT
		p.invuln = 0.0
		p.dodge_time = 0.0
		p.dodge_cd = 0.0
		p.primary_cd = 0.0
		p.crit_ready = false
		p.burn_time = 0.0
		p.health = p.max_health
		p.is_dead = false
		p.relics.clear()
	p.god = false

	# Glass edge: twice the cut, no armour.
	ready.call()
	p.equip("torso", 2)
	var g = foe.call(home + Vector2(34, 0))
	await _step(1)
	var cut := func() -> int:
		var h: int = g.health
		p.swing_dir = Vector2.RIGHT
		p._swing_reach = 60.0
		p._swing_arc = 120.0
		g._set_state(g.State.ALERT)
		g.brace_t = 0.0
		p._resolve_blow(2, 0.0, false, {})
		return h - int(g.health)
	var plain: int = cut.call()
	p.take_relic("glassedge")
	var glass: int = cut.call()
	p.invuln = 0.0
	var hp: int = p.health
	p.take_damage(1, home + Vector2(-20, 0), 0.0)
	_check("Glass edge: your blade cuts twice as deep, and your mail soaks nothing", plain == 2 and glass == 4 and p.armor == 0 and p.health == hp - 1, [plain, glass, p.armor, p.health, hp])

	# Shared pain: the man beside him is cut too, but not one across the room.
	ready.call()
	var g2 = foe.call(home + Vector2(34, 60))
	var g3 = foe.call(home + Vector2(400, 200))
	p.take_relic("sharedpain")
	p._swing_arc = 40.0
	await _step(1)
	var h2: int = g2.health
	p.swing_dir = Vector2.RIGHT
	p._swing_reach = 50.0
	p._resolve_blow(2, 0.0, false, {})
	_check("Shared pain: the nearest man is cut too, a far one isn't", g2.health == h2 - 1 and g3.health == 30, [h2, g2.health, g3.health])
	g2.queue_free()
	g3.queue_free()

	# Second boot: one kick, one charge, two boots.
	ready.call()
	await _step(30)
	ready.call()
	p.take_relic("echo")
	g.global_position = home + Vector2(34, 0)
	var kicks := [0]
	var kick_hp: int = g.health
	p.kick_damage = 1
	p.charges = 1
	p.use_secondary()
	for i in 60:
		await physics_frame
		g.global_position = home + Vector2(34, 0)
	kicks[0] = kick_hp - int(g.health)
	_check("Second boot: a kick is followed by one more, free", kicks[0] == 2, kicks)
	p.kick_damage = 0

	# Boulder: blows don't move you; you roll shorter and you're heavy.
	ready.call()
	p.take_relic("boulder")
	p.take_damage(1, home + Vector2(-20, 0))
	var stood: bool = p.hurt_velocity == Vector2.ZERO
	_check("Boulder: a blow doesn't move you, and you're heavy on your feet", stood and p.is_heavy() and p.roll_scale() < 0.8, [p.hurt_velocity, p.roll_scale()])

	# Burst plate: the piece goes, and so does the man who knocked it off.
	ready.call()
	await _step(60)
	ready.call()
	p.sprite.set_all_gear({"hands": 0})
	p.equip("torso", 1)
	p.armor = p.armor_max
	p.take_relic("burstplate")
	g.set_physics_process(true)
	g.global_position = home + Vector2(50, 0)
	g._set_state(g.State.ALERT)
	await _step(1)
	p.take_damage(1, g.global_position, 0.0)
	_check("Burst plate: your jerkin's knocked off and he's thrown back", not p.gear().has("torso") and g.knock_velocity.x > 60.0, [p.gear(), g.knock_velocity])
	await _step(40)

	# Cold blood: dodge his swing at the last moment and he freezes.
	ready.call()
	p.take_relic("coldblood")
	g.frozen_t = 0.0
	g.global_position = home + Vector2(40, 0)
	g._set_state(g.State.LUNGE)
	var due: bool = g.attack_imminent()
	p.start_dodge(Vector2.LEFT)
	_check("Cold blood: a perfect dodge freezes him solid", due and g.frozen_t > 1.0, [due, g.frozen_t])
	await _step(40)

	# Come back swinging: a fall costs nothing.
	ready.call()
	p.take_relic("backdrop")
	hp = p.health
	p._fall("pit")
	var free: bool = p.health == hp
	p.falls_kill = true
	p._fall("pit")
	_check("Come back swinging: falls are free (but not over a Sheer drop)", free and p.is_dead, [free, p.is_dead])
	p.falls_kill = false
	await _step(20)
	g.queue_free()
	await _free_enemies()
	await _step(4)

	# Run through: a thrown crate goes through one man into the next.
	ready.call()
	p.aim = Vector2.DOWN
	var a = foe.call(home + Vector2(0, 80))
	var b = foe.call(home + Vector2(0, 160))
	p.take_relic("runthrough")
	p.held_thing = "crate"
	await _step(2)
	p.throw_held()
	await _step(60)
	_check("Run through: a thrown crate goes through one man and into the next", a.health < 30 and b.health < 30, [a.health, b.health])
	a.queue_free()
	b.queue_free()

	# Cinder step: fire behind your roll, not under you.
	ready.call()
	p.take_relic("cinderstep")
	var field = get_first_node_in_group("fire_field")
	p.start_dodge(Vector2.RIGHT)
	await _step(16)
	_check("Cinder step: your roll leaves fire where it began, and none under you", field.is_burning(home + Vector2(4, 0)) and not field.is_burning(p.global_position) and p.burn_time <= 0.0,
		[field.is_burning(home + Vector2(4, 0)), p.global_position - home, p.burn_time])
	field.clear()

	# Storm wall: slammed into a wall, he brings the lightning down.
	ready.call()
	p.take_relic("stormwall")
	var w = load("res://scripts/Wall.gd").new()
	w.size = Vector2(40, 200)
	w.position = home + Vector2(260, 0)
	scene.add_child(w)
	var s1 = _guard(home + Vector2(190, 0))
	s1.max_health = 30
	s1.health = 30
	await _step(2)
	s1._set_state(s1.State.ALERT)
	s1.apply_knockback(Vector2(900, 0), 0.4)
	await _step(50)
	_check("Storm wall: slam a man into a wall and lightning strikes him", s1.health < 30, s1.health)
	w.queue_free()
	p.relics.clear()
	p.god = true
	await _free_enemies()

## Every run its own: a few of the racks stocked, a band on each floor, and a relic to choose
## when a boss falls.
func _varied_runs() -> void:
	MainScript.use_test_room = false
	MainScript.varied_runs = true
	await _combat_scene()
	await _step(4)
	var RunDraw = load("res://scripts/RunDraw.gd")
	var p = scene.player
	p.god = true
	scene.wave_break = 1e9
	var on_sale := func(kind: String) -> Array:
		return get_nodes_in_group("rack").filter(func(r): return r.kind == kind).map(func(r): return r.item)
	var w1: Array = on_sale.call("weapon")
	var classes := {}
	for w in w1:
		classes[Arsenal.weapon_class(w)] = true
	_check("a floor stocks three weapons, one of each class, and two throwables", w1.size() == 3 and classes.size() == 3 and on_sale.call("item").size() == 2
		and get_nodes_in_group("rack").any(func(r): return r.kind == "heal"), [w1, on_sale.call("item")])
	p.give_weapon("sword")
	scene._load_floor(1)
	await _step(10)
	scene.wave_break = 1e9
	var w2: Array = on_sale.call("weapon")
	_check("the next floor stocks others, and not what you carry", w2.size() == 3 and not w2.has("sword") and w2.filter(func(w): return w1.has(w)).size() <= 1, [w1, w2])

	# A map built from sections (FloorBuilder.gd) is stocked the same way.
	var had = SaveData.value("procedural_floors", false)
	SaveData.store("procedural_floors", true)
	scene._load_floor(0)
	await _step(6)
	_check("a generated map stocks three weapons and two throwables too", on_sale.call("weapon").size() == 3 and on_sale.call("item").size() == 2, [on_sale.call("weapon"), on_sale.call("item")])
	SaveData.store("procedural_floors", had)
	scene._load_floor(1)
	await _step(6)
	scene.wave_break = 1e9

	# Two runs, two draws; four floors, four bands.
	var draws := {}
	var bands_ok := true
	for i in 12:
		var d = RunDraw.new()
		var got := []
		for f in 4:
			var bd: String = d.band(f)
			bands_ok = bands_ok and not got.has(bd) and int(RunDraw.BANDS[bd].from) <= f
			got.append(bd)
		d.band(9)   # Deep into the heat.
		draws[str(got)] = true
	_check("each floor has a band of its own, and runs draw differently", bands_ok and draws.size() >= 5, [bands_ok, draws.size()])

	# A band changes who comes, not how much.
	var weigh := func(r: Array) -> float:
		var t := 0.0
		for sc in r:
			t += float(scene.RESERVE_WEIGHT.get(RunDraw.type_of(sc), 1.0))
		return t
	var fair := true
	var felt := true
	var why := []
	for n in [6, 7, 8, 9, 11, 12, 13, 14, 16, 17, 18, 19, 24, 33]:
		var base: Array = scene._wave_roster(n)
		for bid in RunDraw.BANDS:
			var r: Array = RunDraw.shape(base, bid, n, scene.RESERVE_WEIGHT)
			var who: Array = RunDraw.BANDS[bid].who
			var count := func(x: Array) -> int: return x.filter(func(sc): return who.has(RunDraw.type_of(sc))).size()
			if absf(weigh.call(r) - weigh.call(base)) > 1.0:
				fair = false
				why.append([n, bid, weigh.call(base), weigh.call(r)])
			if count.call(r) <= count.call(base) or float(count.call(r)) > r.size() * 0.55:
				felt = false
				why.append([n, bid, count.call(base), count.call(r), r.size()])
	_check("a band's waves weigh the same as before", fair, why)
	_check("...but there are more of its own, and never only them", felt, why)
	_check("the first two waves and the boss waves are left alone", RunDraw.shape(scene._wave_roster(2), "pack", 2, scene.RESERVE_WEIGHT) == scene._wave_roster(2)
		and RunDraw.shape(scene._wave_roster(10), "pack", 10, scene.RESERVE_WEIGHT) == scene._wave_roster(10))

	# A boss falls: three relics, the fight waits, you take one, then the trees open.
	scene.debug_start_wave(10)
	await _step(10)
	for e in get_nodes_in_group("enemy"):
		if not e.is_in_group("boss"):
			e._die("blade")
	for e in get_nodes_in_group("boss"):
		e._die("blade")
	var choice: Node = null
	for i in 400:
		await physics_frame
		choice = get_first_node_in_group("relic_choice")
		if choice != null:
			break
	_check("a boss falls: three relics to choose from, and the fight waits", choice != null and choice.offered.size() == 3 and paused and not scene.drafting, choice)
	if choice != null:
		var want: String = choice.offered[1]
		choice.pick(want)
		var early: bool = p.relics.is_empty()
		choice._opened -= 1000
		choice.pick(want)
		await _step(5)
		_check("...a last swing can't choose for you; then you take one, and the trees open", early and p.relics.has(want) and p.relics.size() == 1 and not paused and scene.drafting,
			[early, p.relics.keys(), paused, scene.drafting])
	if scene.drafting:
		scene.toggle_trees()

	# Coin instead.
	scene.relics_due = 1
	for i in 200:
		await physics_frame
		choice = get_first_node_in_group("relic_choice")
		if choice != null:
			break
	var purse: int = scene.purse
	choice._opened -= 1000
	choice.pick("")
	await _step(3)
	_check("...or take coin instead", scene.purse == purse + load("res://scripts/Relics.gd").COIN and p.relics.size() == 1, [purse, scene.purse])
	if scene.drafting:
		scene.toggle_trees()

	# Frost foot, by the reservoir: roll at the water and cross it.
	p.relics = {"frostfoot": true}
	var hz: Node2D = null
	for h in get_nodes_in_group("hazard"):
		if h.kill_cause() == "water" and h.size.x > 150.0 and h.size.y > 150.0:
			hz = h
			break
	var edge: Vector2 = hz.global_position
	while Fx.hazard_at(p, edge) != "" or Fx.inside_hazard_rim(p, edge) != "":
		edge.y -= 4.0
	p.global_position = edge + Vector2(0, -20)
	p.velocity = Vector2.ZERO
	var falls: int = p.falls
	await _step(2)
	p.dodge_cd = 0.0
	p.start_dodge(Vector2.DOWN)
	await _step(16)
	_check("Frost foot: roll at the water and it freezes; you're standing on it", hz.inside_rim(p.global_position) and p.falls == falls and Fx.frozen_at(p, p.global_position),
		[p.global_position - edge, p.falls - falls])

	# The Pit Master's relic waits for the tally and the joined-up floors.
	p.relics.clear()
	scene.relics_due = 0
	scene.debug_start_wave(20)
	await _step(10)
	for e in get_nodes_in_group("boss"):
		e._die("blade")
	var tally: Node = null
	var too_soon := false
	for i in 900:
		await physics_frame
		too_soon = too_soon or (tally != null and is_instance_valid(tally) and get_first_node_in_group("relic_choice") != null)
		if tally == null:
			tally = get_first_node_in_group("run_summary")
		if scene.free_play:
			break
	await _step(100)
	too_soon = too_soon or get_first_node_in_group("relic_choice") != null
	var told: bool = tally != null
	if told:
		tally.fight_on()
	for i in 200:
		await physics_frame
		choice = get_first_node_in_group("relic_choice")
		if choice != null:
			break
	_check("the Pit Master's relic waits for the tally, then you choose it in free play", told and not too_soon and choice != null and scene.free_play, [told, too_soon, choice, scene.free_play])
	_check("...and all four floors are stocked for free play, a few weapons each", on_sale.call("weapon").size() == 12, on_sale.call("weapon"))
	if choice != null:
		choice._opened -= 1000
		choice.pick(choice.offered[0])
	await _step(3)
	MainScript.varied_runs = false
	MainScript.use_test_room = true
	p.relics.clear()
	paused = false

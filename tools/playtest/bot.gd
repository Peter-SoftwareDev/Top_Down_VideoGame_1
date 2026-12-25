extends "res://tests/run_tests.gd"
## Playtest bot: plays waves and reports how long each took and how often it was hit.
## It has plenty of health (so hits are counted, not fatal) and fights simply: walk to the
## nearest enemy, mash attack, dodge some wind-ups, kick now and then. Since attacks commit
## (no auto-repeat; rhythm chains, held heavy blows, guards that brace against mashing), this
## dumb bot should struggle on late waves: if it doesn't, the fights are too shallow.
## SKILL=1 plays properly instead (rhythm taps, heavy blows into braced guards, kicks men off
## balance), to measure the gap between mashing and playing well.
## GEAR= dresses it first (refilled at the start of each wave), to weigh armour:
##   none, light (cloth and leather in every slot), mid (mail, a Gaolwarden helm, foot-wraps),
##   heavy (bronze and iron everywhere). PICKUP=1 grabs back pieces knocked off it when nobody's
##   close. Each wave then also reports the damage that got through and what the armour did.
## VARY=1 plays a varied run (RunDraw.gd, Relics.gd): scarce racks, warbands, and a relic taken
## at random when one's offered. Without it every run is the same, for comparing versions.
## ECON=1 plays one run straight through (FROM=1 TO=25 by default: every floor, the bosses, then
## free play) and shops at every break as a fair player would (see _econ_shop), printing an
## "ECON" line per wave: time, hits, damage, coin earned, spent, what's still worth buying.
## Weapon levels include V and VI where the game has them (fork2), and a boss wave that times
## out has the boss finished off for the bot ("forced"), so the run goes on as after a win.
## It keeps the bot's big health pool (so it never dies) but counts "would have died": a
## player's real hearts, healed by the bandages it buys. SEED=n offsets the runs' seeds, so
## several processes can run different runs side by side.
##   FROM=3 TO=8 RUNS=2 godot --headless --path . -s tools/playtest/bot.gd

const KITS := {
	"none": {},
	"light": {"head": 1, "torso": 2, "hands": 2, "feet": 2, "back": 2},
	"mid": {"head": 2, "torso": 2, "feet": 1},
	"heavy": {"head": 3, "torso": 3, "hands": 3, "feet": 3, "back": 3},
}

const HEALTH := 80

func _press_dir(dir: Vector2) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	if dir.x > 0.05: Input.action_press("move_right", dir.x)
	if dir.x < -0.05: Input.action_press("move_left", -dir.x)
	if dir.y > 0.05: Input.action_press("move_down", dir.y)
	if dir.y < -0.05: Input.action_press("move_up", -dir.y)

func _tap(action: String) -> void:
	Input.action_press(action)
	await physics_frame
	Input.action_release(action)

func _release() -> void:
	for a in ["move_left", "move_right", "move_up", "move_down", "primary", "secondary", "dodge", "interact"]:
		Input.action_release(a)

func _move_to(p: Node2D, goal: Vector2) -> void:
	var space = p.get_world_2d().direct_space_state
	var dir := (goal - p.global_position).normalized()
	var q := PhysicsRayQueryParameters2D.create(p.global_position, goal, 1 | 64 | 512)
	if not space.intersect_ray(q).is_empty():
		var path: PackedVector2Array = scene.nav.find_path(p.global_position, goal)
		if path.size() > 1:
			var nxt: Vector2 = path[1] if path[1].distance_to(p.global_position) > 10.0 or path.size() < 3 else path[2]
			dir = (nxt - p.global_position).normalized()
	_press_dir(dir)

func _run() -> void:
	var from := int(OS.get_environment("FROM")) if OS.get_environment("FROM") != "" else 1
	var to := int(OS.get_environment("TO")) if OS.get_environment("TO") != "" else 5
	var runs := int(OS.get_environment("RUNS")) if OS.get_environment("RUNS") != "" else 1
	var skill := OS.get_environment("SKILL") == "1"
	var holding := false
	var totals := {}
	var econ := OS.get_environment("ECON") == "1"
	if econ and OS.get_environment("FROM") == "":
		from = 1
	if econ and OS.get_environment("TO") == "":
		to = 25
	var seed_off := int(OS.get_environment("SEED")) if OS.get_environment("SEED") != "" else 0
	for r0 in runs:
		var r := r0 + seed_off
		seed(1000 + r)
		if "varied_runs" in MainScript:
			MainScript.varied_runs = OS.get_environment("VARY") == "1"
		MainScript.use_test_room = false
		await _combat_scene()
		MainScript.use_test_room = true
		await _step(6)
		var p = scene.player
		var base_max: int = p.max_health   # A player's real hearts (ECON counts them).
		var ec := {"vh": base_max, "total": 0, "died": 0, "maxed": {}, "earned": 0, "last": 0}
		p.max_health = HEALTH
		p.health = HEALTH
		p.mouse_aim = false
		var kit: Dictionary = KITS.get(OS.get_environment("GEAR"), {})
		for slot in kit:
			p.equip(slot, int(kit[slot]))
		p.armor = p.armor_max
		var arm := [0, 0, 0, 0]   # damage through, armour soaked, pieces knocked off, picked back up
		var hits := [0]
		var tally := {}
		var t_game := [0.0]
		var falls_seen := [0]
		p.health_changed.connect(func(c, _m):
			if c > hits[1]:
				ec.vh = mini(int(ec.vh) + c - int(hits[1]), _vmax(p, base_max))   # Bandages, upgrades.
			if c < hits[1]:
				hits[0] += 1
				arm[0] += hits[1] - c
				ec.vh = int(ec.vh) - (int(hits[1]) - c)
				# Pinned: hit again within 1.5 s of the last hit (trapped, chain-hit).
				if p.get_meta("bot_t", -1e9) > 0.0 and t_game[0] - float(p.get_meta("bot_t", -1e9)) < 1.5:
					hits[3] += 1
				p.set_meta("bot_t", t_game[0])
				if p.burn_time > 0.0:
					hits[2] += 1
				# Where the hit came from, for waves that go badly.
				var nf: int = int(p.get("falls")) if p.get("falls") != null else 0
				var src := "fell" if nf != falls_seen[0] else ("burning" if p.burn_time > 0.0 else ("shocked" if p.shocked > 0.0 else ""))
				falls_seen[0] = nf
				if src == "":
					var nd := 1e9
					for o in get_nodes_in_group("enemy"):
						if not o.is_dying() and o.global_position.distance_to(p.global_position) < nd:
							nd = o.global_position.distance_to(p.global_position)
							src = "%s/%s" % [o.get_script().resource_path.get_file().get_basename(), o.State.keys()[o.state]]
				tally[src] = tally.get(src, 0) + 1
			hits[1] = c)
		hits.append(p.health)
		hits.append(0)   # [2]: hits taken while on fire
		hits.append(0)   # [3]: hits taken within 1.5 s of the one before (pinned)
		if OS.get_environment("LATE") == "1":
			await _late_kit(p)
			ec.vh = _vmax(p, base_max)
		for w in range(from, to + 1):
			var w_choice := ""
			if econ:
				w_choice = _econ_pick_weapon(p)
				ec.earned = 0
				ec.died_w = 0
			var pb: int = scene.purse
			scene.debug_start_wave(w)
			if econ:
				ec.earned = maxi(int(scene.purse) - pb, 0)   # Interest.
				ec.last = scene.purse
			await _step(3)
			var h0: int = hits[0]
			var b0: int = hits[2]
			var pin0: int = hits[3]
			tally.clear()
			p.armor = p.armor_max   # (A cleared wave refills it in the game.)
			var a0: Array = arm.duplicate()
			var last_armor: int = p.armor
			var last_shed := 0
			var t := 0.0
			var dodge_cd := 0.0
			while scene.wave_alive > 0 and t < 150.0 and not p.is_dead:
				await physics_frame
				t += 1.0 / 60.0
				t_game[0] += 1.0 / 60.0
				hits[1] = p.health
				if OS.get_environment("WHY") == "1":
					_watch_boss(t)
				if scene.drafting:
					scene.toggle_trees()   # The upgrade menu blocks attacks: close it.
				if p.health < 20:
					p.health = HEALTH
					hits[1] = HEALTH
				if econ:
					if int(ec.vh) <= 0:
						ec.died = int(ec.died) + 1   # A player would have died here.
						ec.died_w = int(ec.died_w) + 1
						ec.vh = _vmax(p, base_max)
					if scene.purse > int(ec.last):
						ec.earned = int(ec.earned) + scene.purse - int(ec.last)
					ec.last = scene.purse
				dodge_cd -= 1.0 / 60.0
				if p.armor < last_armor:
					arm[1] += last_armor - p.armor
				last_armor = p.armor
				var shed_now: int = (p.get("shed") as Dictionary).size() if p.get("shed") != null else 0
				if shed_now > last_shed:
					arm[2] += shed_now - last_shed
				last_shed = shed_now
				var e: Node2D = null
				var bd := 1e9
				for o in get_nodes_in_group("enemy"):
					if not o.is_dying() and o.global_position.distance_to(p.global_position) < bd:
						bd = o.global_position.distance_to(p.global_position)
						e = o
				if e == null:
					_release()
					continue
				if OS.get_environment("PICKUP") == "1" and shed_now > 0 and bd > 110.0:
					# A piece knocked off nearby and nobody close: go and grab it back.
					var near: Node2D = null
					for g in (p.get("shed") as Dictionary).values():
						if is_instance_valid(g) and g._air <= 0.0 and g.global_position.distance_to(p.global_position) < 160.0:
							near = g
					if near != null:
						Input.action_release("primary")
						if near.global_position.distance_to(p.global_position) < 18.0:
							_press_dir(Vector2.ZERO)
							if p.pick_up():
								arm[3] += 1
						else:
							_move_to(p, near.global_position)
						continue
				p.aim = (e.global_position - p.global_position).normalized()
				if skill and p.invuln > 0.0 and p.dodge_time <= 0.0:
					# Just hit: get out. Dodge (if ready), then walk away from the crowd while
					# you're still invulnerable, as a person would.
					var crowd := Vector2.ZERO
					for o in get_nodes_in_group("enemy"):
						if not o.is_dying() and o.global_position.distance_to(p.global_position) < 200.0:
							crowd += (p.global_position - o.global_position).normalized()
					var away: Vector2 = crowd.normalized() if crowd != Vector2.ZERO else -p.aim
					Input.action_release("primary")
					holding = false
					_press_dir(away)
					if p.dodge_cd <= 0.0:
						await _tap("dodge")
					continue
				var threat: Node2D = null
				for o in get_nodes_in_group("enemy"):
					if not o.is_dying() and "state" in o and o.state == o.State.WINDUP and o.global_position.distance_to(p.global_position) < 80.0:
						threat = o
				if threat != null and dodge_cd <= 0.0 and (skill or randf() < 0.5):
					_press_dir((p.global_position - threat.global_position).normalized().rotated(randf_range(-1.2, 1.2)))
					await _tap("dodge")
					dodge_cd = 1.0
					continue
				if bd > 46.0:
					_move_to(p, e.global_position)
				else:
					_press_dir(Vector2.ZERO)
				# A button-masher: taps as fast as a hand can (about 8 a second) whenever
				# anyone's close. No rhythm, no heavy blows: a depth check, not a good player.
				var reach: float = float(p.wstats().get("reach", 52.0)) + float(e.radius) - 2.0
				if skill:
					# SKILL=1: taps in rhythm, a heavy blow into a braced guard, and kicks a
					# man who's lost his footing.
					if holding and p._press_t < 0.0:
						Input.action_release("primary")   # A dodge cancelled the wind-up.
						holding = false
					var braced: bool = float(e.get("brace_t") if e.get("brace_t") != null else 0.0) > 0.0
					if bd < 50.0 and e.has_method("off_balance") and e.off_balance() and p.charges > 0:
						Input.action_release("primary")
						await _tap("secondary")
						continue
					if bd < 70.0 and braced and p.primary_cd <= 0.0:
						Input.action_press("primary")   # Hold: wind up a heavy blow...
						holding = true
					elif holding and (p.heavy_ratio() >= 1.0 or bd >= 80.0):
						Input.action_release("primary")   # ...and let it go.
						holding = false
					elif not holding and bd < reach and p.primary_cd <= 0.05 and not p.is_open():
						Input.action_press("primary")
						await physics_frame
						Input.action_release("primary")
					elif not holding:
						Input.action_release("primary")
				elif bd < 70.0 and Engine.get_physics_frames() % 8 == 0:
					Input.action_press("primary")
				else:
					Input.action_release("primary")
				var shielded: bool = e.get("guard_up") == true
				if bd < 50.0 and p.charges > 0 and (randf() < 0.03 or shielded):
					await _tap("secondary")   # Kick a raised shield aside; otherwise now and then.
			_release()
			var row: Array = totals.get(w, [0.0, 0, 0, 0, 0])
			row[0] += t
			row[1] += hits[0] - h0
			row[2] += 1
			row[3] += 1 if t >= 150.0 else 0
			row[4] += hits[3] - pin0
			totals[w] = row
			if hits[0] - h0 >= 40 or OS.get_environment("WHY") == "1":
				print("BOT   where the hits came from: ", tally)
			print("BOT run %d wave %d: %.0f s, %d hits (%d pinned, %d while burning)%s" % [r, w, t, hits[0] - h0, hits[3] - pin0, hits[2] - b0, "  (TIMED OUT)" if t >= 150.0 else ""])
			if not kit.is_empty():
				print("BOT   armour: %d damage through, %d soaked, %d pieces knocked off, %d grabbed back" % [arm[0] - a0[0], arm[1] - a0[1], arm[2] - a0[2], arm[3] - a0[3]])
			row.resize(9)
			for k in 4:
				row[5 + k] = int(row[5 + k] if row[5 + k] != null else 0) + arm[k] - int(a0[k])
			var forced := 0
			if econ and t >= 150.0:
				# ECON: a boss the bot can't finish in time is finished for it (counted as "forced"),
				# so his bounty is paid and the run goes on as it would after a win.
				for b in get_nodes_in_group("boss"):
					if not b.is_dying():
						b._die("blade")
						forced += 1
				await _step(30)
			ec.forced = forced
			if scene.wave_alive > 0:
				scene.debug_panel.clear_wave()
			await _step(5)
			if econ:
				await _econ_break(p, ec, w, base_max, t, hits[0] - h0, arm[0] - int(a0[0]), w_choice, r)
	for w in totals:
		var row: Array = totals[w]
		print("BOT SUMMARY wave %d: avg %.0f s, avg %.1f hits, avg %.1f pinned, timeouts %d, avg damage through %.1f, soaked %.1f, knocked off %.1f, grabbed back %.1f" % [w, row[0] / row[2], float(row[1]) / row[2], float(row[4]) / row[2], row[3],
			float(row[5]) / row[2], float(row[6]) / row[2], float(row[7]) / row[2], float(row[8]) / row[2]])
	quit(0)

## LATE=1: start as the ECON runs stood after wave 30 (every tree step, first side of each fork, a
## few masteries, both blades mastered, tier 2 armour), in the joined-up fortress. For tuning the
## late waves without playing the thirty before them: LATE=1 ECON=1 FROM=31 TO=35.
func _late_kit(p: Node) -> void:
	scene._connect_world()
	await _step(20)
	scene.relics_due = 0
	p.bosses_beaten = 4
	p.capstone_slots = 4
	for tr: Dictionary in UT.TREES:
		for step: Dictionary in tr.nodes:
			var o: Dictionary = step.fork[0] if step.has("fork") else step
			for k in (2 if o.get("repeat", false) else UT.ranks_of(o)):
				scene._on_upgrade_bought(String(o.id))
	for wid: String in ["sword", "pike"]:
		p.give_weapon(wid, true)
		p.levels[wid] = 6
		p.forks[wid] = "a"
		p.forks2[wid] = "keen"
		p.mastery[wid] = 999
	for slot: String in ["head", "torso", "hands", "feet", "back"]:
		p.equip(slot, 2)
	p.armor = p.armor_max

## WHY=1: every big bite out of a boss (a tenth of his health or more), and when.
var _boss_hp := {}
func _watch_boss(t: float) -> void:
	for b in get_nodes_in_group("boss"):
		var id: int = b.get_instance_id()
		var was: int = _boss_hp.get(id, b.max_health)
		if was - int(b.health) >= maxi(b.max_health / 10, 1):
			print("BOT   %.0f s: %s down to %d of %d (%s)" % [t, b.boss_name, b.health, b.max_health, b.status_text() if b.status_text() != "" else "worn down"])
			_boss_hp[id] = int(b.health)

# --- ECON: a fair player's shopping -----------------------------------------------------------

const UT := preload("res://scripts/UpgradeTree.gd")

func _vmax(p: Node, base_max: int) -> int:
	return base_max + int(p.max_health) - HEALTH   # Hearty and the like raise it.

func _melee(p: Node) -> Array:
	return p.owned.filter(func(w: String) -> bool: return Arsenal.weapon_class(w) in ["sidearm", "heavy"])

## Fight with the melee weapon furthest from its next level (so both level up), or the
## sidearm once everything's mastered.
func _econ_pick_weapon(p: Node) -> String:
	var best := ""
	var best_k := INF
	for w: String in _melee(p):
		var lv: int = p.levels.get(w, 1)
		if lv >= Arsenal.max_level(w):
			continue
		var k := float(lv) * 1000.0 + float(p.mastery.get(w, 0))
		if k < best_k:
			best_k = k
			best = w
	if best == "":
		var m := _melee(p)
		best = String(m[0]) if not m.is_empty() else String(p.owned[0])
	p.switch_slot(p.owned.find(best))
	return best

## After a wave: let the clear settle (coin, the crowd's reward, the victory), then shop.
func _econ_break(p: Node, ec: Dictionary, w: int, base_max: int, t: float, nhits: int, dmg: int, wpn: String, r: int) -> void:
	for i in 150:
		await physics_frame
		if scene.purse > int(ec.last):
			ec.earned = int(ec.earned) + scene.purse - int(ec.last)
		ec.last = scene.purse
	# Heals at the end of a wave (Field dressing, Unbreakable) went through health_changed.
	if scene.won or get_first_node_in_group("run_summary") != null:
		# The Pit Master's down: past the tally, into free play.
		for i in 600:
			var rs := get_first_node_in_group("run_summary")
			if rs != null:
				rs.fight_on()
			if scene.free_play and get_first_node_in_group("run_summary") == null:
				break
			await physics_frame
		await _step(10)
	var pick := get_first_node_in_group("relic_choice")
	if pick != null:
		pick._opened -= 1000
		var id: String = pick.offered[randi() % pick.offered.size()]
		pick.pick(id)
		print("RELIC|%d|%d|%s" % [r, w, id])
		await _step(3)
		ec.last = scene.purse
	ec.total = int(ec.total) + int(ec.earned)
	var before: int = scene.purse
	var bought := _econ_shop(p, ec, base_max)
	var spent := before - int(scene.purse)
	ec.last = scene.purse
	await _step(2)
	for wid: String in _melee(p):
		if Arsenal.max_level(wid) > 1 and int(p.levels.get(wid, 1)) >= Arsenal.max_level(wid) and not (ec.maxed as Dictionary).has(wid):
			ec.maxed[wid] = w
	var left := _econ_left(p)
	print("ECON|%d|%d|%.0f|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%s|%s|%s|%d" % [r, w, t, nhits, dmg, int(ec.earned), int(ec.total), spent,
		scene.purse, left[0], left[1], left[2], left[3], left[4], int(ec.died_w), wpn, ",".join(bought), JSON.stringify(ec.maxed), int(ec.get("forced", 0))])

## Spend the purse, in a fair player's order: bandages when down two hearts; a weapon level
## the moment it's earned; a better sidearm (the Gaolwarden's sword), then a two-hander (the
## pike); the cheapest open upgrade; then any armour that's an upgrade, cheapest first.
func _econ_shop(p: Node, ec: Dictionary, base_max: int) -> Array:
	if not scene.drafting:
		scene._open_draft()
	var tree: Node = null
	for c in scene.get_children():
		if c.get_script() == UT:
			tree = c
	var bought := []
	for guard in 80:
		var did := ""
		if int(ec.vh) <= _vmax(p, base_max) - 2:
			for rk in get_nodes_in_group("rack"):
				if rk.kind == "heal" and rk.blocked_reason(p) == "" and rk.buy(p):
					did = "bandages"
					break
		if did == "" and tree != null:
			for wid: String in _melee(p):
				for id: String in ["lvl:" + wid, "fork:%s:a" % wid, "fork2:%s:keen" % wid]:
					var pr: int = tree.price_of(id)
					if did == "" and pr >= 0 and pr <= scene.purse and tree.buy(id):
						did = id
		if did == "":
			var wanted := ["sword", "pike"]
			if OS.get_environment("VARY") == "1":
				# Whatever's stocked: a proper sidearm first, then a two-hander.
				wanted = []
				for c: String in ["sidearm", "heavy"]:
					if p.owned.any(func(o: String) -> bool: return o != "rusty" and Arsenal.weapon_class(o) == c):
						continue
					for rk in get_nodes_in_group("rack"):
						if rk.kind == "weapon" and Arsenal.weapon_class(rk.item) == c:
							wanted.append(rk.item)
			for item: String in wanted:
				if did != "" or p.owns(item) or (item == "pike" and not p.owns("sword") and OS.get_environment("VARY") != "1"):
					continue
				for rk in get_nodes_in_group("rack"):
					if rk.kind == "weapon" and rk.item == item and rk.blocked_reason(p) == "" and rk.buy(p):
						did = item
						break
		if did == "" and tree != null:
			var cheapest := ""
			var cp := 1 << 30
			for tr: Dictionary in UT.TREES:
				for i in tr.nodes.size():
					var step: Dictionary = tr.nodes[i]
					for o: Dictionary in (step.fork if step.has("fork") else [step]):
						var pr: int = tree.price_of(String(o.id))
						if pr >= 0 and pr < cp:
							cp = pr
							cheapest = o.id
			if cheapest != "" and cp <= scene.purse and tree.buy(cheapest):
				did = cheapest
		if did == "":
			var best: Node = null
			for rk in get_nodes_in_group("rack"):
				if rk.kind == "armour" and rk.blocked_reason(p) == "" and String(rk.detail(p)).begins_with("armour +") \
						and (best == null or rk.cost() < best.cost()):
					best = rk
			if best != null and best.buy(p):
				did = "%s%d" % [best.slot, best.tier]
		if did == "":
			break
		bought.append(did)
	if tree != null:
		tree.finish()
	return bought

## What's still worth buying: [open upgrades' value, open masteries (repeatable), weapon levels
## earned but not bought, weapon levels still to earn (their prices), armour upgrades on racks].
func _econ_left(p: Node) -> Array:
	var tree_v := 0
	var masteries := 0
	for tr: Dictionary in UT.TREES:
		for i in tr.nodes.size():
			var step: Dictionary = tr.nodes[i]
			for o: Dictionary in (step.fork if step.has("fork") else [step]):
				if UT.node_state(p, tr, i, o, scene.wave) == "open":
					if o.price is Dictionary:
						masteries += 1
					else:
						tree_v += UT.next_price(p, o)
	var lv_open := 0
	var lv_left := 0
	for wid: String in _melee(p):
		var lv: int = p.levels.get(wid, 1)
		for nxt in range(lv + 1, Arsenal.max_level(wid) + 1):
			var pr: int = int(Arsenal.LEVEL_PRICE.get(nxt, 0))
			if nxt == lv + 1 and p.level_unlocked(wid, nxt):
				lv_open += pr
			else:
				lv_left += pr
	var armour := 0
	for rk in get_nodes_in_group("rack"):
		if rk.kind == "armour" and not rk.sold_out and String(rk.detail(p)).begins_with("armour +"):
			armour += rk.cost()
	return [tree_v, masteries, lv_open, lv_left, armour]

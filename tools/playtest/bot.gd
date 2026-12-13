extends "res://tests/run_tests.gd"
## Playtest bot: plays waves and reports how long each took and how often it was hit.
## It has plenty of health (so hits are counted, not fatal) and fights simply: walk to the
## nearest enemy, mash attack, dodge some wind-ups, kick now and then. Since attacks commit
## (no auto-repeat; rhythm chains, held heavy blows, guards that brace against mashing), this
## dumb bot should struggle on late waves: if it doesn't, the fights are too shallow.
## SKILL=1 plays properly instead (rhythm taps, heavy blows into braced guards, kicks men off
## balance), to measure the gap between mashing and playing well.
##   FROM=3 TO=8 RUNS=2 godot --headless --path . -s tools/playtest/bot.gd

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
	for r in runs:
		seed(1000 + r)
		MainScript.use_test_room = false
		await _combat_scene()
		MainScript.use_test_room = true
		await _step(6)
		var p = scene.player
		p.max_health = HEALTH
		p.health = HEALTH
		p.mouse_aim = false
		p.light_override = -1.0
		var hits := [0]
		var tally := {}
		var t_game := [0.0]
		var falls_seen := [0]
		p.health_changed.connect(func(c, _m):
			if c < hits[1]:
				hits[0] += 1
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
		for w in range(from, to + 1):
			scene.debug_start_wave(w)
			await _step(3)
			var h0: int = hits[0]
			var b0: int = hits[2]
			var pin0: int = hits[3]
			tally.clear()
			var t := 0.0
			var dodge_cd := 0.0
			while scene.wave_alive > 0 and t < 150.0 and not p.is_dead:
				await physics_frame
				t += 1.0 / 60.0
				t_game[0] += 1.0 / 60.0
				hits[1] = p.health
				if scene.drafting:
					scene.toggle_trees()   # The upgrade menu blocks attacks: close it.
				if p.health < 20:
					p.health = HEALTH
					hits[1] = HEALTH
				dodge_cd -= 1.0 / 60.0
				var e: Node2D = null
				var bd := 1e9
				for o in get_nodes_in_group("enemy"):
					if not o.is_dying() and o.global_position.distance_to(p.global_position) < bd:
						bd = o.global_position.distance_to(p.global_position)
						e = o
				if e == null:
					_release()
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
			if scene.wave_alive > 0:
				scene.debug_panel.clear_wave()
			await _step(5)
	for w in totals:
		var row: Array = totals[w]
		print("BOT SUMMARY wave %d: avg %.0f s, avg %.1f hits, avg %.1f pinned, timeouts %d" % [w, row[0] / row[2], float(row[1]) / row[2], float(row[4]) / row[2], row[3]])
	quit(0)

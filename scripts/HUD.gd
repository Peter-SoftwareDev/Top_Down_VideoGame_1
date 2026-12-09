extends CanvasLayer

const Player = preload("res://scripts/Player.gd")
## Health, loadout, cooldowns, room status, kill tally and controls.

var main: Node
var player: Node
var message := ""
var canvas: Control
## A tip box near the top (the first waves' tutorial): keyboard and gamepad wording.
var hint := ""
var hint_pad := ""
var hint_time := 0.0
## The boss's name card when it walks in.
var card_name := ""
var card_title := ""
var card_time := 0.0
const CARD_TIME := 3.5

func _ready() -> void:
	layer = 10
	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)
	canvas.draw.connect(_draw_hud)

func setup(main_node: Node, player_node: Node) -> void:
	main = main_node
	player = player_node

func show_message(text: String) -> void:
	message = text

## Show a tip for `seconds`. `pad_text` is the same tip in gamepad buttons.
func show_hint(text: String, pad_text: String = "", seconds: float = 12.0) -> void:
	hint = text
	hint_pad = pad_text if pad_text != "" else text
	hint_time = seconds

## The button for an action, in whatever you're playing with.
func key(kb: String, pad: String) -> String:
	return pad if Player.using_pad else kb

## A boss walks in: its name, large, across the top of the screen for a few seconds.
func announce_boss(boss_name: String, title: String) -> void:
	card_name = boss_name
	card_title = title
	card_time = CARD_TIME

func _process(delta: float) -> void:
	hint_time = maxf(hint_time - delta, 0.0)
	card_time = maxf(card_time - delta, 0.0)
	canvas.queue_redraw()

func _text(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	canvas.draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _text_width(text: String, font_size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _bar(pos: Vector2, label: String, ratio: float) -> void:
	_text(pos + Vector2(0, 10), label, 12, Color(0.8, 0.78, 0.72))
	canvas.draw_rect(Rect2(pos + Vector2(0, 15), Vector2(120, 6)), Color(0.15, 0.15, 0.15))
	var c := Color(0.9, 0.85, 0.6) if ratio >= 1.0 else Color(0.5, 0.48, 0.4)
	canvas.draw_rect(Rect2(pos + Vector2(0, 15), Vector2(120 * ratio, 6)), c)

## Arrows at the screen edge pointing to dropped ammo that's out of view.
func _draw_offscreen_pickups(vp: Vector2) -> void:
	var xf := canvas.get_viewport().get_canvas_transform()
	var margin := 26.0
	var inner := Rect2(Vector2(margin, margin), vp - Vector2(margin, margin) * 2.0)
	var centre := vp * 0.5
	for p in get_tree().get_nodes_in_group("pickup"):
		if p.kind == "gear":
			continue   # Gear stays where it was placed; arrows are for ammo you dropped.
		if player.global_position.distance_to(p.global_position) > 1400.0:
			continue
		var sp: Vector2 = xf * p.global_position
		if inner.has_point(sp):
			continue
		var dir := (sp - centre).normalized()
		# Push from the centre to the edge of the inner rectangle.
		var tx := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
		var ty := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
		var at := centre + dir * minf(tx, ty)
		var c: Color = {"bolt": Color(1.0, 0.78, 0.4, 0.85), "rock": Color(0.75, 0.82, 0.95, 0.85), "gear": Color(0.6, 1.0, 0.8, 0.85), "gift": Color(1.0, 0.6, 0.85, 0.9)}.get(p.kind, Color.WHITE)
		var side := dir.orthogonal() * 7.0
		canvas.draw_colored_polygon(PackedVector2Array([at + dir * 10.0, at - dir * 4.0 + side, at - dir * 4.0 - side]), c)

## "[F] Put on bronze cuirass" / "[F] Buy Iron maul - 400" over the player.
func _draw_pickup_prompt() -> void:
	if player.is_dead:
		return
	var line1 := ""
	var line2 := ""
	var g: Node = player.gear_at_feet()
	if g != null:
		line1 = "[%s]  Put on " % key("F", "X") + g.item_name()
		line2 = player.gear_change_text(g.slot, g.tier)
	else:
		var r: Node = player.rack_at_feet()
		if r == null:
			return
		var why: String = r.blocked_reason(player)
		if r.sold_out:
			line1 = r.title() + "  (sold)"
		else:
			line1 = ("[%s]  Buy " % key("F", "X") if why == "" else "") + r.title() + "  -  %d points" % r.price
		line2 = why if why != "" else r.detail(player)
	var xf := canvas.get_viewport().get_canvas_transform()
	var at: Vector2 = xf * player.global_position + Vector2(0, -62)
	var w := maxf(_text_width(line1, 15), _text_width(line2, 12)) + 20.0
	var h := 44.0 if line2 != "" else 26.0
	canvas.draw_rect(Rect2(at.x - w * 0.5, at.y - 18, w, h), Color(0, 0, 0, 0.65))
	_text(Vector2(at.x - _text_width(line1, 15) * 0.5, at.y), line1, 15, Color(0.75, 1.0, 0.85))
	if line2 != "":
		var good: bool = line2.begins_with("armour +")
		var bad: bool = line2.begins_with("armour -") or line2.begins_with("need") or line2.ends_with("(max)") or line2 == "sold out" or line2 == "already yours"
		var c := Color(0.6, 1.0, 0.6) if good else (Color(1.0, 0.6, 0.5) if bad else Color(0.78, 0.76, 0.7))
		_text(Vector2(at.x - _text_width(line2, 12) * 0.5, at.y + 18), line2, 12, c)

## Kill tally or wave box, pickup prompts, controls and the centre message.
func _draw_status_and_help(vp: Vector2, light: Color) -> void:
	var k: Dictionary = main.kills
	var lines := [
		"Guards left: %d / %d" % [main.enemies_left, main.enemies_total],
		"Bolt %d   Blade %d   Sneak %d" % [k.bolt, k.blade, k.sneak],
		"Pit %d   Water %d   Crush %d" % [k.pit, k.water, k.crush],
	]
	if main.mode == "combat":
		lines = [
			"Wave %d   (%d left)" % [main.wave, maxi(main.wave_alive, 0)],
			"Points %d   Score %d   Best %d" % [main.purse, main.score, maxi(main.best_score, main.score)],
			"Chain %d  (x%.2f)" % [main.chain, minf(1.0 + main.CHAIN_STEP * (main.chain - 1), main.CHAIN_MAX)] if main.chain > 1 else "Pit / water x2.5   crush / fire / shock x1.75",
		]
		if main.squad != null and main.wave_alive > 0 and main.squad.mood() != "steady":
			lines.append("Their nerve: %s" % main.squad.mood().to_upper())
		if main.events != null and main.events.active != "":
			lines.append("Floor: %s" % main.events.display_name())
		if not main.challenge.is_empty():
			var ch: Dictionary = main.challenge
			var st := "DONE" if ch.done else ("failed" if ch.failed else "%d/%d" % [ch.have, ch.need])
			lines.append("Crowd: %s  (%s, +%d)" % [main.challenge_text(), st, ch.reward])
	var box_w := 300.0 if lines.size() <= 3 else 380.0
	canvas.draw_rect(Rect2(vp.x - box_w - 12, 12, box_w, 14 + lines.size() * 20), Color(0, 0, 0, 0.5))
	for i in lines.size():
		_text(Vector2(vp.x - box_w, 34 + i * 20), lines[i], 14, light)
	if main.mode == "combat" and main.chain_timer > 0.0:
		canvas.draw_rect(Rect2(vp.x - box_w, 22 + lines.size() * 20, (box_w - 24) * main.chain_timer / (main.CHAIN_TIME + main.chain_bonus), 3), Color(1.0, 0.75, 0.3))
	if player.crit_ready:
		_text(Vector2(24, 160), "CRITICAL READY: next hit counts double", 14, Color(0.7, 0.95, 1.0))

	_draw_offscreen_pickups(vp)
	_draw_pickup_prompt()
	if main.mode == "combat":
		_draw_hotbar(vp)
		_draw_break(vp)

	var help := [
		"WASD move  |  Mouse aim  |  LMB attack (hold to draw a bow)  |  RMB kick  |  hit a wind-up to PARRY",
		"1-9 / wheel switch weapon  |  Space dodge (rolls out fire)  |  F buy / pick up  |  Tab upgrades  |  R ready  |  Esc pause",
	]
	if Player.using_pad:
		help = [
			"Left stick move  |  Right stick aim  |  RT attack (hold to draw a bow)  |  LT kick  |  hit a wind-up to PARRY",
			"LB / RB switch weapon  |  A dodge  |  X buy / pick up  |  B crouch  |  Back upgrades  |  Y ready  |  Start pause",
		]
	if main.get("drafting"):
		help = []   # The upgrade trees have their own footer.
	for i in help.size():
		_text(Vector2(16, vp.y - 34 + i * 18), help[i], 13, Color(0.8, 0.78, 0.72, 0.8))

	_draw_boss(vp)
	_draw_hint(vp)
	_draw_message(vp, light)

## Top centre while a boss is up: name, title, its bar (health, or the Pit Master's poise),
## act pips and what state it's in. Plus the name card when it first walks in.
func _draw_boss(vp: Vector2) -> void:
	var boss: Node = null
	for b in get_tree().get_nodes_in_group("boss"):
		if not b.is_dying():
			boss = b
			break
	if card_time > 0.0:
		var a := clampf(card_time / 0.6, 0.0, 1.0) * clampf((CARD_TIME - card_time) / 0.3, 0.0, 1.0)
		var nw := _text_width(card_name, 40)
		canvas.draw_rect(Rect2(0, vp.y * 0.28 - 50, vp.x, 92), Color(0, 0, 0, 0.55 * a))
		_text(Vector2((vp.x - nw) * 0.5, vp.y * 0.28), card_name, 40, Color(1.0, 0.82, 0.55, a))
		var tw := _text_width(card_title, 18)
		_text(Vector2((vp.x - tw) * 0.5, vp.y * 0.28 + 30), card_title, 18, Color(0.9, 0.85, 0.75, a))
	if boss == null:
		return
	var w := minf(460.0, vp.x - 2.0 * 450.0)
	w = maxf(w, 260.0)
	var x := (vp.x - w) * 0.5
	var y := 14.0
	canvas.draw_rect(Rect2(x - 10, y - 4, w + 20, 62), Color(0, 0, 0, 0.55))
	_text(Vector2(x, y + 14), boss.boss_name, 17, Color(1.0, 0.8, 0.55))
	_text(Vector2(x, y + 50), boss.boss_title, 12, Color(0.75, 0.72, 0.66))
	var ratio: float = boss.bar_ratio()
	var label: String = boss.bar_label()
	var bar := Rect2(x, y + 22, w, 12)
	canvas.draw_rect(bar, Color(0.15, 0.1, 0.1))
	var col := Color(0.85, 0.22, 0.18) if label == "" else Color(0.95, 0.8, 0.35)
	canvas.draw_rect(Rect2(bar.position, Vector2(w * ratio, 12)), col)
	canvas.draw_rect(bar, Color(0.6, 0.5, 0.4, 0.8), false, 1.0)
	if label != "":
		_text(Vector2(x + 4, y + 32), label, 10, Color(0.1, 0.08, 0.05))
	var pips: Vector2i = boss.phase_pips()
	for i in pips.y:
		var pc := Color(1.0, 0.8, 0.4) if i < pips.x else Color(0.3, 0.27, 0.22)
		canvas.draw_rect(Rect2(x + w - (pips.y - i) * 16.0, y + 4, 12, 12), pc)
	var st: String = boss.status_text()
	if st != "":
		var sc := Color(0.7, 0.9, 1.0)
		if st.begins_with("STAGGER") or st.begins_with("BRITTLE"):
			sc = Color(0.6, 1.0, 0.7)
		_text(Vector2(x + w - _text_width(st, 13), y + 51), st, 13, sc)

func _draw_hint(vp: Vector2) -> void:
	if hint_time <= 0.0 or hint == "" or card_time > 0.0:
		return   # (A boss's name card goes first.)
	var a := clampf(hint_time / 0.8, 0.0, 1.0)
	var parts := (hint_pad if Player.using_pad else hint).split("\n")
	var w := 0.0
	for s in parts:
		w = maxf(w, _text_width(s, 15))
	w += 36.0
	var h := parts.size() * 22.0 + 18.0
	var top := 128.0
	canvas.draw_rect(Rect2((vp.x - w) * 0.5, top, w, h), Color(0.05, 0.04, 0.03, 0.78 * a))
	canvas.draw_rect(Rect2((vp.x - w) * 0.5, top, 4, h), Color(1.0, 0.75, 0.4, a))
	for i in parts.size():
		_text(Vector2((vp.x - w) * 0.5 + 18, top + 26 + i * 22), parts[i], 15, Color(1.0, 0.93, 0.8, a))

## Bottom centre: every weapon and throwable you own, its level, ammo and mastery.
func _draw_hotbar(vp: Vector2) -> void:
	const A = preload("res://scripts/Arsenal.gd")
	var owned: Array = player.owned
	var w := 86.0
	var h := 50.0
	var gap := 6.0
	var total := owned.size() * (w + gap) - gap
	var x0 := (vp.x - total) * 0.5
	var y0 := vp.y - h - 54.0
	for i in owned.size():
		var id: String = owned[i]
		var info: Dictionary = A.WEAPONS[id]
		var r := Rect2(x0 + i * (w + gap), y0, w, h)
		var current: bool = id == player.weapon
		canvas.draw_rect(r, Color(0.08, 0.07, 0.06, 0.85))
		canvas.draw_rect(r, Color(1.0, 0.85, 0.4) if current else Color(0.3, 0.28, 0.25), false, 2.0 if current else 1.0)
		_text(r.position + Vector2(4, 12), str(i + 1), 11, Color(0.6, 0.58, 0.54))
		_text(r.position + Vector2(16, 14), info.short, 13, Color(0.95, 0.92, 0.85) if current else Color(0.75, 0.73, 0.68))
		var cls: String = A.weapon_class(id)
		var tag: String = {"sidearm": "1H", "heavy": "2H", "ranged": "RNG"}.get(cls, "")
		if tag != "":
			_text(r.position + Vector2(w - 6 - _text_width(tag, 9), 12), tag, 9, Color(0.55, 0.53, 0.5))
		var sub := ""
		if A.is_throwable(id):
			sub = "x%d" % player.items.get(id, 0)
		else:
			var lv: int = player.levels.get(id, 1)
			sub = A.ROMAN[lv] if A.max_level(id) > 1 else ""
			if lv >= 4:
				sub = "IV " + A.WEAPONS[id].forks[player.forks.get(id, "a")].name
			if A.uses_bolts(id):
				sub += "  %d bolts" % player.bolts
		_text(r.position + Vector2(5, 32), sub, 11, Color(1.0, 0.85, 0.45))
		# Mastery towards the next level.
		var lv2: int = player.levels.get(id, 1)
		if not A.is_throwable(id) and lv2 < A.max_level(id):
			var need: int = A.MASTERY_NEED[lv2 + 1]
			var k := clampf(float(player.mastery.get(id, 0)) / need, 0.0, 1.0)
			canvas.draw_rect(Rect2(r.position + Vector2(4, h - 9), Vector2(w - 8, 4)), Color(0.2, 0.2, 0.2))
			canvas.draw_rect(Rect2(r.position + Vector2(4, h - 9), Vector2((w - 8) * k, 4)), Color(0.5, 0.9, 0.5) if k >= 1.0 else Color(0.7, 0.65, 0.5))
	_text(Vector2(x0, y0 - 6), "Points %d" % main.purse, 13, Color(1.0, 0.85, 0.4))

func _draw_hud() -> void:
	if player == null or main == null:
		return
	var vp := canvas.size
	var light := Color(0.95, 0.92, 0.85)

	canvas.draw_rect(Rect2(12, 12, 412, 96), Color(0, 0, 0, 0.5))
	for i in player.max_health:
		var hc := Color(0.85, 0.2, 0.2) if i < player.health else Color(0.25, 0.2, 0.2)
		canvas.draw_rect(Rect2(24 + i * 22, 24, 18, 18), hc)
	var ax: int = 24 + player.max_health * 22 + 10
	for i in player.armor_max:
		var ac := Color(0.7, 0.75, 0.82) if i < player.armor else Color(0.22, 0.23, 0.26)
		canvas.draw_rect(Rect2(ax + i * 16, 27, 12, 12), ac)
	var gs: String = player.gear_summary()
	if gs != "":
		_text(Vector2(ax + player.armor_max * 16 + 8, 38), gs, 13, Color(0.78, 0.82, 0.9))
	_text(Vector2(24, 62), player.loadout_name(), 16, light)
	_bar(Vector2(24, 72), key("LMB", "RT") + "  " + player.primary_name(), player.primary_ready())
	_bar(Vector2(160, 72), key("RMB", "LT") + "  " + player.secondary_name(), player.secondary_ready())
	_bar(Vector2(296, 72), "Dodge", player.dodge_ready())
	# Charge pips for the kick / rock.
	for i in player.secondary_max_charges:
		var cc := Color(0.9, 0.85, 0.6) if i < player.charges else Color(0.3, 0.3, 0.28)
		canvas.draw_rect(Rect2(250 - i * 10, 76, 7, 7), cc)

	# Light meter: how visible you are right now (stealth only).
	if main.mode == "combat":
		_draw_status_and_help(vp, light)
		return
	var lv: float = player.light_level
	var label := "LIT" if lv >= 0.6 else ("DIM" if lv >= 0.25 else "DARK")
	var eye := Vector2(30, 128)
	canvas.draw_rect(Rect2(12, 112, 412, 30), Color(0, 0, 0, 0.5))
	canvas.draw_circle(eye, 8.0, Color(0.15, 0.15, 0.15))
	canvas.draw_circle(eye, 8.0 * (0.35 + 0.65 * lv), Color(1.0, 0.8, 0.45).lerp(Color(0.35, 0.4, 0.55), 1.0 - lv))
	_text(Vector2(46, 133), label, 14, Color(1.0, 0.85, 0.55) if lv >= 0.6 else Color(0.7, 0.75, 0.9))
	var fm: String = player.floor_material
	var loud: float = player.footstep_noise()
	var step_label := "silent" if loud <= 0.0 else ("quiet" if loud < 60.0 else ("LOUD" if loud >= 140.0 else "noisy"))
	_text(Vector2(100, 133), "Floor: %s (%s)" % [fm, step_label], 14, Color(1.0, 0.6, 0.45) if loud >= 100.0 else Color(0.78, 0.76, 0.7))
	if player.crouching:
		_text(Vector2(270, 133), "CROUCHED", 14, Color(0.75, 0.82, 1.0))

	_draw_status_and_help(vp, light)

func _draw_message(vp: Vector2, light: Color) -> void:
	if message != "":
		var parts := message.split("\n")
		var h := parts.size() * 34.0 + 24.0
		canvas.draw_rect(Rect2(0, vp.y * 0.5 - h * 0.5, vp.x, h), Color(0, 0, 0, 0.6))
		for i in parts.size():
			var fs := 28 if i == 0 else 16
			var w := _text_width(parts[i], fs)
			_text(Vector2((vp.x - w) * 0.5, vp.y * 0.5 - h * 0.5 + 44 + i * 34), parts[i], fs, light)

## Between waves: how long until the next one, and how to skip ahead or open the trees.
func _draw_break(vp: Vector2) -> void:
	if main.wave_alive > 0 or main.won or player.is_dead or main.get("descending") or main.wave_break > 999.0:
		return
	if main.drafting:
		return   # The trees show their own countdown.
	var pad: bool = player.using_pad
	var head := "THE CAGE IS WAITING" if main.get("cage_due") else ("WAVE %d IN %d" % [main.wave + 1, ceili(maxf(main.wave_break, 0.0))])
	var sub := ("%s upgrades" % ("Back" if pad else "Tab")) if main.get("cage_due") else ("%s ready    %s upgrades    %s buy at a rack" % ["Y" if pad else "R", "Back" if pad else "Tab", "X" if pad else "F"])
	var w := maxf(_text_width(head, 22), _text_width(sub, 13)) + 40.0
	var top := 14.0
	canvas.draw_rect(Rect2((vp.x - w) * 0.5, top, w, 54), Color(0, 0, 0, 0.55))
	var hurry: bool = main.wave_break < 5.0 and not main.get("cage_due")
	_text(Vector2((vp.x - _text_width(head, 22)) * 0.5, top + 25), head, 22, Color(1.0, 0.55, 0.4) if hurry else Color(1.0, 0.88, 0.6))
	_text(Vector2((vp.x - _text_width(sub, 13)) * 0.5, top + 45), sub, 13, Color(0.8, 0.78, 0.72))

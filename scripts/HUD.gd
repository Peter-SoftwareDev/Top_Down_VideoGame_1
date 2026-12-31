extends CanvasLayer

const Player = preload("res://scripts/Player.gd")
const Icons = preload("res://scripts/Icons.gd")
const Controls = preload("res://scripts/Controls.gd")
const RunDraw = preload("res://scripts/RunDraw.gd")
const Relics = preload("res://scripts/Relics.gd")
const UpgradeTree = preload("res://scripts/UpgradeTree.gd")
const WaveMods = preload("res://scripts/WaveMods.gd")
const Arsenal = preload("res://scripts/Arsenal.gd")
## Health, loadout, cooldowns, room status, kill tally and controls.

var main: Node
var player: Node
var message := ""
var _clear_on_move := false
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

## `until_move`: it goes (and the floor's title card with it) the moment you start moving
## (playtest: the opening banner stayed too long and confused new players).
func show_message(text: String, until_move: bool = false) -> void:
	message = text
	_clear_on_move = until_move and text != ""

## Show a tip for `seconds`. `pad_text` is the same tip in gamepad buttons.
func show_hint(text: String, pad_text: String = "", seconds: float = 12.0) -> void:
	hint = text
	hint_pad = pad_text if pad_text != "" else text
	hint_time = seconds

## The button for an action, in whatever you're playing with.
func key(kb: String, pad: String) -> String:
	return pad if Player.using_pad else Controls.remap(kb)

## A boss walks in: its name, large, across the top of the screen for a few seconds.
func announce_boss(boss_name: String, title: String) -> void:
	card_name = boss_name
	card_title = title
	card_time = CARD_TIME

func _process(delta: float) -> void:
	hint_time = maxf(hint_time - delta, 0.0)
	card_time = maxf(card_time - delta, 0.0)
	if _clear_on_move and player != null and player.velocity.length() > 30.0:
		_clear_on_move = false
		message = ""
		card_time = minf(card_time, 0.5)   # The title card fades out quickly too.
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

## Hunters out of view, at the screen's edge: a faint tick for each one about, and a bright
## arrow (in the colour of his tell) for anyone winding up, aiming or charging. A double arrow
## means it comes from range (a bolt, a gust, a charge).
func _draw_offscreen_threats(vp: Vector2) -> void:
	if player.is_dead:
		return
	var xf := canvas.get_viewport().get_canvas_transform()
	var margin := 18.0
	var inner := Rect2(Vector2(margin, margin), vp - Vector2(margin, margin) * 2.0)
	var centre := vp * 0.5
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.025)
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying() or not e.hunting:
			continue
		if player.global_position.distance_to(e.global_position) > 1100.0:
			continue
		var sp: Vector2 = xf * e.global_position
		if Rect2(Vector2.ZERO, vp).has_point(sp):
			continue
		var dir := (sp - centre).normalized()
		var tx := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
		var ty := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
		var at := centre + dir * minf(tx, ty)
		var side := dir.orthogonal()
		var winding: bool = e.state == e.State.WINDUP
		if not winding and e.state != e.State.CHARGE:
			canvas.draw_colored_polygon(PackedVector2Array([at + dir * 5.0, at - dir * 2.0 + side * 4.0, at - dir * 2.0 - side * 4.0]), Color(0.9, 0.85, 0.8, 0.35))
			continue
		var k: float = clampf(e.state_time / maxf(e.windup_duration, 0.01), 0.0, 1.0) if winding else 1.0
		var c: Color = e.tell_color
		c.a = 0.55 + 0.45 * maxf(k, pulse)
		var size := 9.0 + 6.0 * k
		var far: bool = e.ranged or (winding and e.windup_tell() == "") or e.state == e.State.CHARGE
		var n := 2 if far else 1
		for i in n:
			var b := at - dir * (i * size * 0.8)
			canvas.draw_colored_polygon(PackedVector2Array([b + dir * size, b - dir * size * 0.3 + side * size * 0.8, b - dir * size * 0.3 - side * size * 0.8]), c)
			canvas.draw_polyline(PackedVector2Array([b + dir * size, b - dir * size * 0.3 + side * size * 0.8, b - dir * size * 0.3 - side * size * 0.8, b + dir * size]), Color(0, 0, 0, 0.6), 1.5)

## A red flash round the screen's edge when you're hurt.
func _draw_hurt_flash(vp: Vector2) -> void:
	var f: float = player.hurt_flash
	if f <= 0.0:
		return
	var a := clampf(f / 0.35, 0.0, 1.0) * 0.5
	var c0 := Color(0.85, 0.05, 0.05, a)
	var c1 := Color(0.85, 0.05, 0.05, 0.0)
	var w := 70.0
	var edges := [
		[Vector2(0, 0), Vector2(vp.x, 0), Vector2(vp.x, w), Vector2(0, w)],
		[Vector2(0, vp.y), Vector2(vp.x, vp.y), Vector2(vp.x, vp.y - w), Vector2(0, vp.y - w)],
		[Vector2(0, 0), Vector2(0, vp.y), Vector2(w, vp.y), Vector2(w, 0)],
		[Vector2(vp.x, 0), Vector2(vp.x, vp.y), Vector2(vp.x - w, vp.y), Vector2(vp.x - w, 0)],
	]
	for q: Array in edges:
		canvas.draw_polygon(PackedVector2Array(q), PackedColorArray([c0, c0, c1, c1]))

## Bubbles at the screen's edge for racks out of view, each with its item's icon and an arrow.
## Between waves: every rack you can afford, and the nearest weapon racks even if you can't yet
## (dim) so you learn where they are. Mid-wave: bandages, when you're hurt and can pay.
## A floor's boss is beaten: the way down. Off screen, a big pulsing arrow at the edge with the
## cage in it; on screen, an arrow bobbing over the cage until you're standing in it.
func _draw_cage_pointer(vp: Vector2) -> void:
	if player.is_dead or not main.has_method("cage_ready") or not main.cage_ready():
		return
	var lv: Node = main.get("level")
	var cage: Node = lv.cage() if lv != null else null
	if cage == null or not cage.waiting() or cage.has_player(player):
		return
	var xf := canvas.get_viewport().get_canvas_transform()
	var sp: Vector2 = xf * cage.global_position
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
	var gold := Color(1.0, 0.82, 0.35)
	if Rect2(Vector2.ZERO, vp).grow(-30.0).has_point(sp):
		var bob := sin(Time.get_ticks_msec() * 0.009) * 6.0
		var tip := sp + Vector2(0, -70 + bob)
		canvas.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-16, -20), tip + Vector2(-6, -20), tip + Vector2(-6, -40), tip + Vector2(6, -40), tip + Vector2(6, -20), tip + Vector2(16, -20)]), Color(gold, 0.75 + 0.25 * pulse))
		return
	var inner := Rect2(Vector2(60, 150), vp - Vector2(120, 150 + 160))
	var centre := vp * 0.5
	var dir := (sp - centre).normalized()
	var tx := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
	var ty := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
	var at := centre + dir * minf(tx, ty)
	canvas.draw_circle(at, 30.0 + pulse * 3.0, Color(0.05, 0.045, 0.05, 0.85))
	canvas.draw_arc(at, 30.0 + pulse * 3.0, 0.0, TAU, 32, Color(gold, 0.7 + 0.3 * pulse), 3.0)
	Icons.draw(canvas, "cage", at, 1.5)
	var tip := at + dir * (44.0 + pulse * 4.0)
	var side := dir.orthogonal()
	canvas.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 16.0 + side * 11.0, tip - dir * 16.0 - side * 11.0]), gold)

func _draw_offscreen_racks(vp: Vector2) -> void:
	if player.is_dead or main.get("descending"):
		return
	var between: bool = main.wave_alive <= 0
	var xf := canvas.get_viewport().get_canvas_transform()
	# Keep clear of the panels: the top boxes, the hotbar and the controls along the bottom.
	var inner := Rect2(Vector2(44, 140), vp - Vector2(88, 140 + 150))
	var centre := vp * 0.5
	var shown: Array = []
	var weapons: Array = []
	for r in get_tree().get_nodes_in_group("rack"):
		var st: String = r.state()
		if st == "sold" or st == "have":
			continue
		var sp: Vector2 = xf * r.global_position
		if Rect2(Vector2.ZERO, vp).grow(-12.0).has_point(sp):
			continue   # On screen: you can see the rack itself.
		if between and st == "buy":
			shown.append([r, st])
		elif between and r.kind == "weapon":
			weapons.append([r, st])
		elif not between and st == "buy" and r.kind == "heal" and player.health <= 2:
			shown.append([r, st])
	weapons.sort_custom(func(a, b): return a[0].global_position.distance_to(player.global_position) < b[0].global_position.distance_to(player.global_position))
	shown.append_array(weapons.slice(0, 3))
	shown.sort_custom(func(a, b): return a[0].global_position.distance_to(player.global_position) < b[0].global_position.distance_to(player.global_position))
	var placed: Array = []
	for e in shown.slice(0, 7):
		var r: Node = e[0]
		var sp: Vector2 = xf * r.global_position
		var dir := (sp - centre).normalized()
		var tx := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
		var ty := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
		var at := centre + Vector2(0, -20) + dir * minf(tx, ty)
		for q in placed:   # Don't stack bubbles on top of each other.
			if at.distance_to(q) < 54.0:
				at += dir.orthogonal() * 54.0
		placed.append(at)
		var buy: bool = e[1] == "buy"
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
		var ring := Color(1.0, 0.85, 0.4, 0.65 + 0.35 * pulse) if buy else Color(0.75, 0.72, 0.68, 0.8)
		canvas.draw_circle(at, 23.0, Color(0.05, 0.04, 0.05, 0.85))
		canvas.draw_arc(at, 23.0, 0.0, TAU, 32, ring, 2.5)
		Icons.draw(canvas, Icons.for_item(r.kind, r.item, r.slot), at, 1.3)
		var tip := at + dir * 31.0
		var side := dir.orthogonal() * 7.0
		canvas.draw_colored_polygon(PackedVector2Array([tip + dir * 9.0, tip + side, tip - side]), ring)
		# Its price under the bubble (red if you can't pay yet).
		var tag := "%d" % r.cost()
		var tw := _text_width(tag, 12) + 14.0
		canvas.draw_rect(Rect2(at.x - tw * 0.5, at.y + 18, tw, 15), Color(0.05, 0.04, 0.05, 0.85))
		Icons.draw(canvas, "coin", Vector2(at.x - tw * 0.5 + 6, at.y + 25.5), 0.42)
		_text(Vector2(at.x - tw * 0.5 + 12, at.y + 30), tag, 12, Color(1.0, 0.85, 0.4) if buy else Color(1.0, 0.5, 0.45))

## Over the player at a rack or a piece of gear: a picture card. The thing's icon, the button,
## and the price in coin (red if you can't pay; a tick if it's yours already). A weapon that
## would replace one you carry shows the swap: old icon -> new. One short line of text at most.
func _draw_pickup_prompt() -> void:
	if player.is_dead:
		return
	var xf := canvas.get_viewport().get_canvas_transform()
	var at: Vector2 = xf * player.global_position + Vector2(0, -78)
	var pad: bool = Player.using_pad
	var g: Node = player.gear_at_feet()
	var icon := ""
	var st := "buy"
	var price := -1
	var note := ""
	var swap_from := ""
	if g != null:
		icon = g.slot
		note = player.gear_change_text(g.slot, g.tier)
	else:
		var r: Node = player.rack_at_feet()
		if r == null:
			return
		icon = Icons.for_item(r.kind, r.item, r.slot)
		st = r.state()
		price = r.cost()
		if st == "have":
			note = r.blocked_reason(player)
		elif r.kind == "armour":
			note = player.gear_change_text(r.slot, r.tier)
		elif r.kind == "weapon":
			var old: String = player.carried_in_class(Arsenal.weapon_class(r.item))
			if old != "" and old != r.item:
				swap_from = old
			note = Arsenal.WEAPONS[r.item].name
		else:
			note = r.title()
	if st == "sold":
		return
	var w := 150.0 if swap_from == "" else 196.0
	var box := Rect2(at.x - w * 0.5, at.y - 30, w, 64 if note != "" else 48)
	canvas.draw_rect(box, Color(0.04, 0.035, 0.04, 0.78))
	canvas.draw_rect(box, Color(1.0, 0.85, 0.4, 0.55) if st == "buy" else Color(0.4, 0.38, 0.36, 0.6), false, 1.5)
	var x := box.position.x + 26.0
	if swap_from != "":
		Icons.draw(canvas, swap_from, Vector2(x, at.y - 6), 1.4, Color(0.6, 0.6, 0.62))
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(x + 22, at.y - 12), Vector2(x + 32, at.y - 6), Vector2(x + 22, at.y)]), Color(0.9, 0.85, 0.7))
		x += 46.0
	Icons.draw(canvas, icon, Vector2(x, at.y - 6), 1.6, Color.WHITE if st == "buy" else Color(0.6, 0.6, 0.62))
	x += 34.0
	var kw := Icons.control(canvas, "F", "X", pad, Vector2(x + 11, at.y - 6), 22.0, Color.WHITE if st == "buy" else Color(1, 1, 1, 0.35))
	x += kw + 10.0
	if st == "have":
		canvas.draw_polyline(PackedVector2Array([Vector2(x, at.y - 6), Vector2(x + 5, at.y), Vector2(x + 14, at.y - 13)]), Color(0.55, 0.95, 0.5), 3.0)
	elif price >= 0:
		Icons.draw(canvas, "coin", Vector2(x + 8, at.y - 6), 0.75)
		_text(Vector2(x + 19, at.y), "%d" % price, 17, Color(1.0, 0.85, 0.4) if st == "buy" else Color(1.0, 0.45, 0.4))
	if note != "":
		var good: bool = note.begins_with("armour +")
		var bad: bool = note.begins_with("armour -") or st == "poor"
		var c := Color(0.6, 1.0, 0.6) if good else (Color(1.0, 0.6, 0.5) if bad else Color(0.82, 0.8, 0.74))
		_text(Vector2(at.x - _text_width(note, 12) * 0.5, at.y + 28), note, 12, c)

## Kill tally or wave box, pickup prompts, controls and the centre message.
## The wave game's HUD (fewer words, more pictures).
func _draw_combat_hud(vp: Vector2, light: Color) -> void:
	_draw_wave_box(vp, light)
	if player.crit_ready:
		_text(Vector2(24, 160), "CRITICAL READY", 14, Color(0.7, 0.95, 1.0))
	_draw_offscreen_pickups(vp)
	_draw_offscreen_racks(vp)
	_draw_cage_pointer(vp)
	_draw_pickup_prompt()
	_draw_hotbar(vp)
	_draw_break(vp)
	if not main.get("drafting") and (main.wave <= 3 or main.wave_alive <= 0):
		_draw_controls_strip(vp)
	_draw_boss(vp)
	_draw_hint(vp)
	_draw_message(vp, light)

## Top right: the wave in pictures. Skull and how many are left, coin and your points, the
## chain, their nerve, the floor's event, and the crowd's demand under a horn.
func _draw_wave_box(vp: Vector2, light: Color) -> void:
	var extra: Array = []
	if main.squad != null and main.wave_alive > 0 and main.squad.mood() != "steady":
		extra.append(["nerve", "Their nerve: %s" % main.squad.mood().to_upper()])
	if main.events != null and main.events.active != "":
		extra.append(["event", main.events.display_name()])
	if not main.challenge.is_empty():
		extra.append(["crowd", ""])
	if not main.mods_active.is_empty():
		extra.append(["mods", ""])
	if main.has_method("heat") and main.heat() > 0:
		extra.append(["heat", ""])
	var h := 14.0 + (2 + extra.size()) * 26.0
	var w := 270.0
	var x0 := vp.x - w - 12.0
	canvas.draw_rect(Rect2(x0, 12, w, h), Color(0, 0, 0, 0.5))
	var y := 32.0
	Icons.draw(canvas, "skull", Vector2(x0 + 20, y - 5), 0.9)
	_text(Vector2(x0 + 36, y + 2), "%d" % maxi(main.wave_alive, 0), 20, light)
	_text(Vector2(x0 + 76, y), "WAVE %d" % main.wave, 13, Color(0.7, 0.68, 0.62))
	if main.band() != "":   # Who holds this floor.
		var bd: Dictionary = RunDraw.BANDS[main.band()]
		Icons.draw(canvas, bd.icon, Vector2(x0 + 146, y - 5), 0.8, bd.tint)
	if main.chain > 1:
		var mult := minf(1.0 + main.CHAIN_STEP * (main.chain - 1), main.CHAIN_MAX)
		_text(Vector2(x0 + 164, y + 1), "CHAIN %d  x%.2f" % [main.chain, mult], 13, Color(1.0, 0.75, 0.3))
		if main.chain_timer > 0.0:
			canvas.draw_rect(Rect2(x0 + 164, y + 5, 92.0 * main.chain_timer / (main.CHAIN_TIME + main.chain_bonus), 3), Color(1.0, 0.75, 0.3))
	y += 26.0
	Icons.draw(canvas, "coin", Vector2(x0 + 20, y - 5), 0.9)
	_text(Vector2(x0 + 36, y + 2), "%d" % main.purse, 20, Color(1.0, 0.85, 0.4))
	_text(Vector2(x0 + 110, y), "%d  /  best %d" % [main.score, maxi(main.best_score, main.score)], 12, Color(0.65, 0.63, 0.58))
	for e in extra:
		y += 26.0
		if e[0] == "mods":
			# This wave's modifiers as icons, and what they do to the purse.
			var mx := x0 + 20.0
			for id: String in main.mods_active:
				var m: Dictionary = WaveMods.MODS[id]
				Icons.draw(canvas, m.icon, Vector2(mx, y - 5), 0.9, m.tint)
				mx += 26.0
			_text(Vector2(mx + 4, y), "x%.2f" % WaveMods.purse_mult(main.mods_active), 13, Color(1.0, 0.85, 0.4))
		elif e[0] == "heat":
			# After the victory: the heat, and the elite traits it has let in.
			Icons.draw(canvas, "flame", Vector2(x0 + 20, y - 5), 0.9, Color(1.0, 0.45, 0.2))
			_text(Vector2(x0 + 36, y), "HEAT %d" % main.heat(), 14, Color(1.0, 0.6, 0.35))
			var hx := x0 + 110.0
			for t: String in main.elite_traits():
				Icons.draw(canvas, main.ELITE_ICON[t][0], Vector2(hx, y - 5), 0.7, main.ELITE_ICON[t][1])
				hx += 22.0
		elif e[0] == "crowd":
			var ch: Dictionary = main.challenge
			Icons.draw(canvas, "crowd", Vector2(x0 + 20, y - 5), 0.9)
			var st := "DONE" if ch.done else ("failed" if ch.failed else "%d/%d" % [ch.have, ch.need])
			var c := Color(0.6, 1.0, 0.6) if ch.done else (Color(0.7, 0.55, 0.5) if ch.failed else light)
			_text(Vector2(x0 + 36, y), "%s  %s" % [main.challenge_text(), st], 13, c)
		else:
			_text(Vector2(x0 + 14, y), e[1], 13, Color(1.0, 0.7, 0.5))

## The controls as pictures along the bottom (the first waves, and between waves): each button
## beside what it does.
func _draw_controls_strip(vp: Vector2) -> void:
	var pad: bool = Player.using_pad
	var y := vp.y - 22.0
	var x := 12.0
	var pairs := [["LMB", "RT", "weapon"], ["RMB", "LT", "boot"], ["Space", "A", "roll"], ["Q", "B", "hands"], ["F", "X", "coin"], ["Tab", "View", "tree"], ["R", "Y", "flag"]]
	for pr in pairs:
		# Measure the button first, so each pair sits in its own box with a gap between.
		var font := ThemeDB.fallback_font
		var kw := 24.0
		if pad or (pr[0] != "LMB" and pr[0] != "RMB"):
			var label: String = pr[1] if pad else pr[0]
			kw = maxf(22.0, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 13.0)
		var bw := kw + 38.0
		canvas.draw_rect(Rect2(x, y - 17, bw, 34), Color(0, 0, 0, 0.5))
		Icons.control(canvas, pr[0], pr[1], pad, Vector2(x + 6 + kw * 0.5, y), 22.0)
		var ic := Vector2(x + kw + 22, y)
		match pr[2]:
			"weapon":
				Icons.draw(canvas, player.weapon, ic, 1.0)
			"roll":
				Icons.roll(canvas, ic)
			_:
				Icons.draw(canvas, pr[2], ic, 1.0)
		x += bw + 8.0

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
	var tut := get_tree().get_first_node_in_group("tutorial")
	if tut != null and float(tut.card_bottom) > 0.0:
		top = float(tut.card_bottom) + 10.0   # Under the tutorial's card, not over it.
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
		Icons.draw(canvas, id, r.position + Vector2(w * 0.5, 19), 1.25, Color.WHITE if current else Color(0.7, 0.7, 0.72))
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
				sub = A.level_name(id, lv, player.forks.get(id, "a"), player.forks2.get(id, ""))
			if A.uses_bolts(id):
				sub += "  %d bolts" % player.bolts
		_text(r.position + Vector2(w - 5 - _text_width(sub, 11), h - 13), sub, 11, Color(1.0, 0.85, 0.45))
		# Mastery towards the next level.
		var lv2: int = player.levels.get(id, 1)
		if not A.is_throwable(id) and lv2 < A.max_level(id):
			var need: int = A.MASTERY_NEED[lv2 + 1]
			var k := clampf(float(player.mastery.get(id, 0)) / need, 0.0, 1.0)
			canvas.draw_rect(Rect2(r.position + Vector2(4, h - 9), Vector2(w - 8, 4)), Color(0.2, 0.2, 0.2))
			canvas.draw_rect(Rect2(r.position + Vector2(4, h - 9), Vector2((w - 8) * k, 4)), Color(0.5, 0.9, 0.5) if k >= 1.0 else Color(0.7, 0.65, 0.5))
	Icons.draw(canvas, "coin", Vector2(x0 + 8, y0 - 10), 0.6)
	_text(Vector2(x0 + 18, y0 - 5), "%d" % main.purse, 13, Color(1.0, 0.85, 0.4))

func _draw_hud() -> void:
	if player == null or main == null:
		return
	var vp := canvas.size
	_draw_offscreen_threats(vp)
	_draw_hurt_flash(vp)
	_draw_vitals()
	_draw_relics()
	_draw_combat_hud(vp, Color(0.95, 0.92, 0.85))

## Top left, in pictures: hearts for health, shields for armour, then each action as its icon,
## its button and a bar that fills as it comes ready (the kick's charges as pips).
## Each piece of armour you have: its picture, and a pip under it for each hit it has left. One
## knocked off (lying on the floor to pick up again) shows greyed and struck through. Returns
## where the row ends.
func _armour_piece_count() -> int:
	if player.get("piece_hits") == null:
		return 0
	var n := 0
	var gear: Dictionary = player.gear()
	for slot: String in player.GEAR_SLOTS:
		if (gear.has(slot) and player.piece_armour(slot, int(gear[slot])) > 0) \
				or (not gear.has(slot) and player.shed.has(slot) and is_instance_valid(player.shed[slot])):
			n += 1
	return n

func _draw_armour_pieces(x: float) -> float:
	if player.get("piece_hits") == null:
		return x
	var gear: Dictionary = player.gear()
	for slot: String in player.GEAR_SLOTS:
		var worn: bool = gear.has(slot) and player.piece_armour(slot, int(gear[slot])) > 0
		var lying: bool = not worn and player.shed.has(slot) and is_instance_valid(player.shed[slot])
		if not worn and not lying:
			continue
		var tier: int = int(gear[slot]) if worn else int(player.shed[slot].tier)
		var full: int = player.piece_armour(slot, tier)
		var left: int = int(player.piece_hits.get(slot, 0)) if worn else 0
		var at := Vector2(x + 9, 27)
		canvas.draw_circle(at, 10.0, Color(0.85, 0.8, 0.7, 0.22) if worn else Color(0.8, 0.25, 0.2, 0.3))
		Icons.draw(canvas, slot, at, 0.72, Color.WHITE if worn else Color(0.7, 0.66, 0.64, 0.55))
		if lying:
			canvas.draw_line(at + Vector2(-8, 8), at + Vector2(8, -8), Color(0.9, 0.35, 0.3, 0.9), 2.0)
		for k in full:
			var px := at + Vector2((k - (full - 1) * 0.5) * 7.0 - 2.5, 11.0)
			canvas.draw_rect(Rect2(px, Vector2(5, 4)), Color(0.75, 0.85, 1.0) if k < left else Color(0.25, 0.25, 0.28))
		x += 22.0
	return x + 4.0

func _draw_vitals() -> void:
	var pad: bool = Player.using_pad
	var skin_n: int = int(player.get("bonus_armor")) if player.get("bonus_armor") != null else 0
	var row_end: float = 30.0 + player.max_health * 24.0 + 12.0 + _armour_piece_count() * 22.0 + skin_n * 20.0
	canvas.draw_rect(Rect2(12, 12, maxf(300.0, row_end), 92), Color(0, 0, 0, 0.5))
	for i in player.max_health:
		Icons.draw(canvas, "heart", Vector2(30 + i * 24, 30), 0.85, Color.WHITE if i < player.health else Color(0.25, 0.22, 0.24, 0.9))
	var ax: float = 30.0 + player.max_health * 24.0 + 8.0
	ax = _draw_armour_pieces(ax)
	# Armour from upgrades (your skin): plain shields after the pieces.
	var skin: int = int(player.get("bonus_armor")) if player.get("bonus_armor") != null else player.armor_max
	var skin_left: int = int(player.get("_bonus_left")) if player.get("_bonus_left") != null else player.armor
	for i in skin:
		Icons.draw(canvas, "shield", Vector2(ax + i * 20, 30), 0.7, Color.WHITE if i < skin_left else Color(0.25, 0.25, 0.28, 0.9))
	var rows := [[player.weapon, "LMB", "RT", player.primary_ready()], ["boot", "RMB", "LT", player.secondary_ready()], ["roll", "Space", "A", player.dodge_ready()]]
	for k in rows.size():
		var x := 24.0 + k * 96.0
		var y := 64.0
		var row: Array = rows[k]
		if row[0] == "roll":
			Icons.roll(canvas, Vector2(x + 10, y), 8.0)
		else:
			Icons.draw(canvas, row[0], Vector2(x + 10, y), 0.95)
		# The key just right of the picture, however wide it is ("Space" is).
		var kw := Icons.control_width(row[1], row[2], pad, 18.0)
		Icons.control(canvas, row[1], row[2], pad, Vector2(maxf(x + 40.0, x + 24.0 + kw * 0.5), y), 18.0, Color(1, 1, 1, 0.85))
		var ratio: float = row[3]
		canvas.draw_rect(Rect2(x, y + 16, 80, 5), Color(0.15, 0.15, 0.15))
		canvas.draw_rect(Rect2(x, y + 16, 80 * ratio, 5), Color(0.9, 0.85, 0.6) if ratio >= 1.0 else Color(0.5, 0.48, 0.4))
		if row[0] == "boot":
			for i in player.secondary_max_charges:
				canvas.draw_rect(Rect2(x + 74 - i * 9, y - 6, 6, 6), Color(0.9, 0.85, 0.6) if i < player.charges else Color(0.3, 0.3, 0.28))

## The relics you carry, as pictures under your vitals.
func _draw_relics() -> void:
	var x := 28.0
	for id: String in player.relics:
		var d: Dictionary = Relics.ALL[id]
		canvas.draw_circle(Vector2(x, 122), 14.0, Color(0, 0, 0, 0.5))
		UpgradeTree._draw_symbol(canvas, d.sym, Vector2(x, 122), 0.9, d.tint)
		x += 34.0

func _draw_message(vp: Vector2, light: Color) -> void:
	if message != "":
		var parts := message.split("\n")
		var h := parts.size() * 34.0 + 24.0
		canvas.draw_rect(Rect2(0, vp.y * 0.5 - h * 0.5, vp.x, h), Color(0, 0, 0, 0.6))
		for i in parts.size():
			var fs := 28 if i == 0 else 16
			var w := _text_width(parts[i], fs)
			_text(Vector2((vp.x - w) * 0.5, vp.y * 0.5 - h * 0.5 + 44 + i * 34), parts[i], fs, light)

## Between waves: a big countdown under an hourglass, and the three things you can do, as
## buttons with pictures: ready (flag), upgrades (tree), buy (coin). The cage when it's waiting.
func _draw_break(vp: Vector2) -> void:
	if main.wave_alive > 0 or main.won or player.is_dead or main.get("descending") or main.wave_break > 999.0:
		return
	if main.drafting:
		return   # The trees show their own countdown.
	var pad: bool = Player.using_pad
	var cx := vp.x * 0.5
	var top := 14.0
	canvas.draw_rect(Rect2(cx - 150, top, 300, 72), Color(0, 0, 0, 0.55))
	if main.get("cage_due"):
		var glow := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.008)
		canvas.draw_rect(Rect2(cx - 150, top, 300, 72), Color(1.0, 0.82, 0.35, 0.5 + 0.4 * glow), false, 3.0)
		Icons.draw(canvas, "cage", Vector2(cx - 60, top + 26), 1.6)
		_text(Vector2(cx - 30, top + 34), "DOWN", 22, Color(1.0, 0.88, 0.6))
		Icons.control(canvas, "F", "X", pad, Vector2(cx + 70, top + 26), 24.0)
		Icons.control(canvas, "Tab", "View", pad, Vector2(cx - 30, top + 56), 18.0)
		Icons.draw(canvas, "tree", Vector2(cx - 2, top + 56), 0.8)
		return
	var n := ceili(maxf(main.wave_break, 0.0))
	var hurry: bool = main.wave_break < 5.0
	Icons.draw(canvas, "hourglass", Vector2(cx - 92, top + 24), 1.4)
	_text(Vector2(cx - 62, top + 38), "%d" % n, 32, Color(1.0, 0.55, 0.4) if hurry else Color(1.0, 0.88, 0.6))
	Icons.draw(canvas, "skull", Vector2(cx + 50, top + 22), 1.0)
	_text(Vector2(cx + 66, top + 30), "%d" % (main.wave + 1), 18, Color(0.9, 0.86, 0.78))
	var x := cx - 120.0
	for pr in [["R", "Y", "flag"], ["Tab", "View", "tree"], ["F", "X", "coin"]]:
		var kw := Icons.control(canvas, pr[0], pr[1], pad, Vector2(x + 12, top + 58), 18.0)
		Icons.draw(canvas, pr[2], Vector2(x + kw + 16, top + 58), 0.8)
		x += kw + 52.0

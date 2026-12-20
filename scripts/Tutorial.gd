extends CanvasLayer
## The guided practice (Main.tutorial, from the main menu): one thing at a time, each shown
## as a card at the top of the screen (a picture, the button, a few words) that ticks off
## when you've done it. You can't be hurt, and no waves come; practice guards are spawned
## as they're needed. At the end: straight into a run, or back to the menu.

const Sfx = preload("res://scripts/Sfx.gd")
const Icons = preload("res://scripts/Icons.gd")
const Player = preload("res://scripts/Player.gd")
const Controls = preload("res://scripts/Controls.gd")
const GUARD := "res://scenes/Enemy.tscn"
const MENU_SCENE := "res://scenes/Menu.tscn"

## Each step: [id, icon, keyboard control, pad control, words].
const STEPS := [
	["move", "feet", "WASD", "L stick", "Move about"],
	["attack", "sword", "LMB", "RT", "Hit the guard three times"],
	["kick", "boot", "RMB", "LT", "Kick him"],
	["drop", "pit", "RMB", "LT", "Kick him into the pit"],
	["dodge", "roll", "Space", "A", "Dodge twice"],
	["grab", "hands", "Q", "B", "Kick him down, then grab and throw him"],
	["buy", "coin", "F", "X", "Stand at a rack and buy something"],
	["trees", "tree", "Tab", "Back", "Open the upgrades"],
	["elements", "flame", "F", "X", ""],
	["done", "flag", "", "", "You're ready"],
]

## The elements, one card each: [icon, words]. F (or a few seconds) for the next.
const ELEMENTS := [
	["pit", "Pits and deep water: kick men in. Those kills pay the most."],
	["flame", "Fire: kick a brazier over, or light oil. On fire? Roll, or find water."],
	["bolt", "Rift coils: kick or shoot one, then get clear. Iron and water carry the shock."],
	["wing", "Steam valves: kick one for a scalding jet. Nobody sees through steam."],
	["frostglass", "Frostglass freezes water to walk on, and men solid. It thaws when the next wave comes."],
	["wall", "Rotten boards creak under heavy men, and give way. Listen for it."],
]
const ELEMENT_TIME := 7.0
## The card's width less what's left of its words (the picture, the key, the tick), with room
## for the widest key: the words are wrapped to fit in this.
const TEXT_INSET := 230.0

var main: Node
var player: Node
var step := 0
var _done_t := 0.0          # A moment on the tick before the next step.
var _moved := 0.0
var _last_pos := Vector2.ZERO
var _hits_from := 0
var _dodges := 0
var _was_dodging := false
var _owned_from := 0
var _purse_from := 0
var _guards: Array = []
var _drop_spot := Vector2.INF
var _drop_into := "pit"
var _dropped := false
var _elem_i := 0
var _elem_t := 0.0
var _card: Control
var _end: Control
## Where the card ends on screen: the HUD's tips go below it, not over it.
var card_bottom := 0.0

func _ready() -> void:
	layer = 40
	add_to_group("tutorial")
	process_mode = Node.PROCESS_MODE_ALWAYS
	player.god = true            # Practice: nothing here can hurt you.
	main.wave_break = 1e9        # And no waves come.
	main.purse = 400             # Enough for something on a rack.
	_last_pos = player.global_position
	_card = Control.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_card.draw.connect(_draw_card)
	add_child(_card)
	_begin()

func current() -> String:
	return STEPS[step][0]

func _process(delta: float) -> void:
	if main == null or player == null:
		return
	main.wave_break = 1e9
	_card.queue_redraw()
	if _done_t > 0.0:
		_done_t -= delta
		if _done_t <= 0.0:
			step += 1
			_begin()
		return
	if (current() == "attack" or current() == "kick" or current() == "grab") and _live_guards().is_empty():
		_guards_needed(1)   # He fell in somewhere: here's another.
	if current() == "drop" and not _dropped and _live_guards().is_empty():
		_place_drop_guard()   # He wandered off somehow: another, by the edge.
	if current() == "elements":
		_elem_t += delta
		if _elem_t >= ELEMENT_TIME or Input.is_action_just_pressed("interact"):
			_elem_i += 1
			_elem_t = 0.0
	if _check():
		Sfx.ui(self, "coins")
		_done_t = 0.9

## Set up what the step needs.
func _begin() -> void:
	match current():
		"attack":
			_guards_needed(1)
			_hits_from = _damage_dealt()
		"kick", "grab":
			_guards_needed(1)
		"drop":
			_free_guards()
			_find_drop_spot()
			_place_drop_guard()
		"elements":
			_elem_i = 0
			_elem_t = 0.0
		"buy":
			_free_guards()
			_owned_from = player.owned.size()
			_purse_from = main.purse
		"trees":
			_free_guards()
		"done":
			if main.drafting:
				main.toggle_trees()
			_show_end()

## Has the step been done?
func _check() -> bool:
	match current():
		"move":
			_moved += player.global_position.distance_to(_last_pos)
			_last_pos = player.global_position
			return _moved > 250.0
		"attack":
			return _damage_dealt() - _hits_from >= 3
		"kick":
			for g in _live_guards():
				if g.state == g.State.KNOCKED:
					return true
		"dodge":
			var d: bool = player.dodge_time > 0.0
			if d and not _was_dodging:
				_dodges += 1
			_was_dodging = d
			return _dodges >= 2
		"grab":
			for g in _live_guards():
				if g.get("thrown_t") != null and g.thrown_t > 0.0:
					return true
		"buy":
			return player.owned.size() > _owned_from or main.purse < _purse_from
		"trees":
			return main.drafting
		"drop":
			return _dropped
		"elements":
			return _elem_i >= ELEMENTS.size()
	return false

## The nearest spot of plain floor beside a pit or deep water, with a clear run at the edge.
func _find_drop_spot() -> void:
	var Fx: Script = load("res://scripts/Fx.gd")
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var best := Vector2.INF
	var best_d := INF
	var me: Vector2 = player.global_position
	for y in range(-1400, 1401, 40):
		for x in range(-1400, 1401, 40):
			var h := me + Vector2(x, y)
			var kind: String = Fx.hazard_at(player, h)
			if kind != "pit" and kind != "water":
				continue
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0)
				var s := h - d * 80.0
				if Fx.hazard_at(player, s) != "" or Fx.inside_hazard_rim(player, s) != "" or Fx.hazard_at(player, s - d * 40.0) != "":
					continue
				if not space.intersect_ray(PhysicsRayQueryParameters2D.create(s - d * 60.0, s, 1)).is_empty():
					continue
				var dist := me.distance_to(s)
				if dist < best_d:
					best_d = dist
					best = s
					_drop_into = kind
	_drop_spot = best

## A guard by the edge who stays put: kick him in.
func _place_drop_guard() -> void:
	if _drop_spot == Vector2.INF:
		_dropped = true   # This floor has nowhere to drop a man: skip it.
		return
	var g: Node = main.debug_panel.spawn(GUARD)
	g.global_position = _drop_spot
	g.health = 99
	g.max_health = 99
	g.chase_speed = 0.0   # He holds his ground, so you can line up the kick.
	g.died.connect(func(_e: Node, cause: String) -> void:
		if cause == "pit" or cause == "water":
			_dropped = true)
	_guards.append(g)

## The practice guards: kept alive (lots of health), one at a time, a little way ahead of you.
func _guards_needed(n: int) -> void:
	var live := _live_guards()
	for g in live:
		g.health = 99
	for i in n - live.size():
		var g: Node = main.debug_panel.spawn(GUARD)
		g.health = 99
		g.max_health = 99
		_guards.append(g)

func _live_guards() -> Array:
	return _guards.filter(func(g): return is_instance_valid(g) and not g.is_dying())

func _free_guards() -> void:
	for g in _live_guards():
		g.queue_free()
	_guards.clear()
	main.wave_alive = 0

func _damage_dealt() -> int:
	var n := 0
	for g in _live_guards():
		n += 99 - int(g.health)
	return n

## The card: progress pips, the picture, the button, the words; a tick when it's done.
func _draw_card() -> void:
	if current() == "done":
		card_bottom = 0.0
		return
	var vp := _card.size
	var s: Array = STEPS[step].duplicate()
	if s[0] == "elements":
		var e: Array = ELEMENTS[mini(_elem_i, ELEMENTS.size() - 1)]
		s[1] = e[0]
		s[4] = e[1]
	elif s[0] == "drop":
		s[4] = "Kick him into the %s" % ("water" if _drop_into == "water" else "pit")
		_draw_pointer()
	var pad: bool = Player.using_pad
	# The words wrap, and the card grows to fit them: nothing is ever cut off. A long line gets
	# the wider card and a smaller size before it wraps.
	var font := ThemeDB.fallback_font
	var fs := 18
	var w := 520.0
	if s[0] == "elements" or font.get_string_size(s[4], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - TEXT_INSET:
		w = 600.0
		fs = 16
	var th := font.get_multiline_string_size(s[4], HORIZONTAL_ALIGNMENT_LEFT, w - TEXT_INSET, fs).y
	var box := Rect2(vp.x * 0.5 - w * 0.5, 120, w, maxf(74.0, th + 46.0))
	card_bottom = box.end.y
	_card.draw_rect(box, Color(0.05, 0.045, 0.05, 0.85))
	_card.draw_rect(box, Color(0.75, 0.62, 0.35, 0.8), false, 2.0)
	if s[0] == "elements":
		var font2 := ThemeDB.fallback_font
		_card.draw_string(font2, Vector2(box.end.x - 70, box.position.y + 14), "%d / %d" % [mini(_elem_i + 1, ELEMENTS.size()), ELEMENTS.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 0.67, 0.6))
	# Progress: one pip per step.
	var n := STEPS.size() - 1
	for i in n:
		var c := Color(0.45, 0.75, 0.45) if i < step or (i == step and _done_t > 0.0) else (Color(0.95, 0.85, 0.55) if i == step else Color(0.3, 0.29, 0.28))
		_card.draw_circle(Vector2(box.position.x + w * 0.5 + (i - (n - 1) * 0.5) * 14.0, box.position.y + 10), 3.5, c)
	var y := box.position.y + 20 + (box.size.y - 20) * 0.5
	var x := box.position.x + 34
	if s[1] == "roll":
		Icons.roll(_card, Vector2(x, y), 11.0)
	else:
		Icons.draw(_card, s[1], Vector2(x, y), 1.4)
	x += 34
	var kb: String = s[2]
	if s[0] == "move":
		kb = "".join(["move_up", "move_left", "move_down", "move_right"].map(func(a: String) -> String: return Controls.kb_label(a)))
	if kb != "":
		var kw := Icons.control(_card, kb, s[3], pad, Vector2(x + 18, y), 26.0)
		x += kw + 22
	var room := minf(box.end.x - x - 40.0, w - TEXT_INSET)
	_card.draw_multiline_string(font, Vector2(x, y - th * 0.5 + font.get_ascent(fs)), s[4], HORIZONTAL_ALIGNMENT_LEFT, room, fs, -1, Color(0.95, 0.92, 0.85))
	if _done_t > 0.0:
		var c := Vector2(box.end.x - 26, y)
		_card.draw_polyline(PackedVector2Array([c + Vector2(-10, 0), c + Vector2(-3, 8), c + Vector2(11, -9)]), Color(0.45, 0.85, 0.45), 4.0)

## An arrow over the guard to kick in, bobbing (or at the screen's edge, pointing his way).
func _draw_pointer() -> void:
	var gs := _live_guards()
	if gs.is_empty():
		return
	var xf := _card.get_viewport().get_canvas_transform()
	var sp: Vector2 = xf * gs[0].global_position
	var vp := _card.size
	var gold := Color(1.0, 0.82, 0.35)
	if Rect2(Vector2.ZERO, vp).grow(-30.0).has_point(sp):
		var tip := sp + Vector2(0, -56 + sin(Time.get_ticks_msec() * 0.009) * 6.0)
		_card.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-14, -18), tip + Vector2(-5, -18), tip + Vector2(-5, -34), tip + Vector2(5, -34), tip + Vector2(5, -18), tip + Vector2(14, -18)]), gold)
		return
	var c := vp * 0.5
	var dir := (sp - c).normalized()
	var at := c + dir * minf(vp.x, vp.y) * 0.42
	_card.draw_colored_polygon(PackedVector2Array([at + dir * 22.0, at - dir * 8.0 + dir.orthogonal() * 14.0, at - dir * 8.0 - dir.orthogonal() * 14.0]), gold)

## The end: into a run, or back to the menu.
func _show_end() -> void:
	_end = Control.new()
	_end.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_end)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.7)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_end.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var title := Label.new()
	title.text = "You're ready."
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.98, 0.86, 0.55))
	col.add_child(title)
	var tip := Label.new()
	tip.text = "Kick them into pits and water: those kills pay most."
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 16)
	tip.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	col.add_child(tip)
	var fight := _end_button(col, "flag", "Fight", start_run)
	_end_button(col, "cage", "Main menu", to_menu)
	fight.grab_focus.call_deferred()

func start_run() -> void:
	main.get_script().tutorial = false
	get_tree().paused = false
	get_tree().reload_current_scene()

func to_menu() -> void:
	main.get_script().tutorial = false
	get_tree().paused = false
	get_tree().change_scene_to_file(MENU_SCENE)

func _end_button(parent: Control, icon: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = Icons.texture(icon)
	b.custom_minimum_size = Vector2(240, 46)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

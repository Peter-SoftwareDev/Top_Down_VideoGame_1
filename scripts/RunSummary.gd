extends CanvasLayer
## The end of a run, in pictures: how far you got, your score (a star for a new best), the
## tiles of the run (kills, best chain, time, floors, bosses), what your kills died of, then
## back to the main menu (or straight into another run). After a victory you can also fight on.

const Sfx = preload("res://scripts/Sfx.gd")
const Icons = preload("res://scripts/Icons.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const MENU_SCENE := "res://scenes/Menu.tscn"
const GOLD := Color(0.75, 0.62, 0.35)

var main: Node
var victory := false
var new_best := false
var _root: Control
var _first: Button

## How each kind of kill shows in the tally: [icon, tint]. Anything else is "blade".
const CAUSES := [
	["pit", "pit", Color(1, 1, 1)],
	["water", "pit", Color(0.55, 0.75, 1.0)],
	["fire", "flame", Color(1, 1, 1)],
	["shock", "bolt", Color(1, 1, 1)],
	["crush", "wall", Color(1, 1, 1)],
	["blade", "sword", Color(1, 1, 1)],
]

func _ready() -> void:
	layer = 70
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("run_summary")
	if not victory:
		get_tree().paused = true   # The fight's over: nothing moves behind the tally.
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_root.modulate.a = 0.0
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.04, 0.96)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)

	col.add_child(_label("VICTORY" if victory else "YOU FELL", 46, Color(0.98, 0.86, 0.55) if victory else Color(0.95, 0.55, 0.45)))
	var where := "wave %d" % main.wave
	if main.get("level") != null:
		where = "%s  -  wave %d" % [String(main.level.title).capitalize(), main.wave]
	col.add_child(_label(where, 18, Color(0.8, 0.77, 0.7)))

	# The score, large, with a star for a new best.
	var score_row := HBoxContainer.new()
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 10)
	score_row.add_child(_icon("coin", 2.0))
	score_row.add_child(_label("%d" % main.score, 40, Color(1.0, 0.85, 0.4)))
	if new_best:
		score_row.add_child(_icon("star", 1.6))
		score_row.add_child(_label("new best", 16, Color(1.0, 0.85, 0.4)))
	else:
		score_row.add_child(_label("best %d" % SaveData.best_score(), 15, Color(0.7, 0.67, 0.6)))
	col.add_child(score_row)

	# The run in tiles.
	var kills := 0
	for c in main.kills:
		kills += int(main.kills[c])
	var t := int(main.run_time)
	var tiles := HBoxContainer.new()
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	tiles.add_theme_constant_override("separation", 10)
	tiles.add_child(_tile("skull", "%d" % kills, "kills"))
	tiles.add_child(_tile("crowd", "%d" % main.best_chain, "best chain"))
	tiles.add_child(_tile("hourglass", "%d:%02d" % [t / 60, t % 60], "time"))
	tiles.add_child(_tile("cage", "%d" % (int(main.get("floor_index")) + 1), "floor"))
	tiles.add_child(_tile("star", "%d" % main.bosses_down, "bosses"))
	col.add_child(tiles)

	# How they fell.
	var causes := HBoxContainer.new()
	causes.alignment = BoxContainer.ALIGNMENT_CENTER
	causes.add_theme_constant_override("separation", 16)
	var counted := {}
	for spec in CAUSES:
		counted[spec[0]] = 0
	for c in main.kills:
		var k: String = c if counted.has(c) else ("fire" if c == "steam" else "blade")
		counted[k] += int(main.kills[c])
	for spec in CAUSES:
		var n: int = counted[spec[0]]
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.add_child(_icon(spec[1], 1.0, spec[2] if n > 0 else Color(1, 1, 1, 0.3)))
		cell.add_child(_label("%d" % n, 16, Color(0.9, 0.88, 0.82) if n > 0 else Color(0.5, 0.48, 0.45)))
		causes.add_child(cell)
	col.add_child(causes)

	# The relics that made it this run.
	if not main.player.relics.is_empty():
		var kept := HBoxContainer.new()
		kept.alignment = BoxContainer.ALIGNMENT_CENTER
		kept.add_theme_constant_override("separation", 10)
		for id: String in main.player.relics:
			var d: Dictionary = preload("res://scripts/Relics.gd").ALL[id]
			var pic := Control.new()
			pic.custom_minimum_size = Vector2(36, 36)
			pic.draw.connect(func() -> void: preload("res://scripts/UpgradeTree.gd")._draw_symbol(pic, d.sym, pic.size * 0.5, 1.3, d.tint))
			kept.add_child(pic)
		col.add_child(kept)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	col.add_child(buttons)
	_first = _button(buttons, "flag", "Main menu", to_menu)
	if victory:
		_button(buttons, "sword", "Fight on", fight_on)
	_button(buttons, "skull", "Fight again", fight_again)
	_first.grab_focus.call_deferred()
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_root, "modulate:a", 1.0, 0.5)

## Back to the main menu, gracefully: a fade, then the menu.
## Gone (a new scene, or Fight on): the game runs again.
func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false

func to_menu() -> void:
	Sfx.ui(self, "ui")
	_leave(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))

func fight_again() -> void:
	Sfx.ui(self, "ui")
	_leave(func() -> void: get_tree().reload_current_scene())

## After a victory: keep playing in the joined-up fortress.
func fight_on() -> void:
	Sfx.ui(self, "ui")
	get_tree().paused = false
	queue_free()

func _leave(then: Callable) -> void:
	for b in _root.find_children("*", "Button", true, false):
		b.disabled = true
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fade)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(fade, "color:a", 1.0, 0.4)
	tw.tween_callback(func() -> void:
		get_tree().paused = false
		Engine.time_scale = 1.0
		then.call())

func _tile(icon: String, value: String, caption: String) -> Control:
	var p := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.1, 0.09, 0.08, 0.95)
	box.border_color = Color(0.35, 0.3, 0.22)
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", box)
	p.custom_minimum_size = Vector2(104, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var ic := _icon(icon, 1.5)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	v.add_child(_label(value, 22, Color(0.95, 0.92, 0.85)))
	v.add_child(_label(caption, 12, Color(0.62, 0.6, 0.55)))
	return p

func _icon(name: String, scale: float, tint: Color = Color.WHITE) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 24) * scale
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: Icons.draw(c, name, c.size * 0.5, scale, tint))
	return c

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _button(parent: Control, icon: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = Icons.texture(icon)
	b.custom_minimum_size = Vector2(190, 46)
	b.add_theme_font_size_override("font_size", 19)
	var states := {"normal": Color(0.12, 0.11, 0.1, 0.95), "hover": Color(0.24, 0.21, 0.16), "pressed": Color(0.3, 0.25, 0.17), "focus": Color(0.24, 0.21, 0.16)}
	for st in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[st]
		box.border_color = GOLD if st != "normal" else Color(0.35, 0.31, 0.25)
		box.set_border_width_all(2)
		box.set_corner_radius_all(5)
		b.add_theme_stylebox_override(st, box)
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

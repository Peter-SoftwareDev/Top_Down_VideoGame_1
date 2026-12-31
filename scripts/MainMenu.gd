extends Control
## The main menu, where the game starts: Fight (a run), Tutorial (a guided practice),
## Options (controls and music), Quit. Behind it, the camera drifts over each floor in turn.

const Sfx = preload("res://scripts/Sfx.gd")
const Icons = preload("res://scripts/Icons.gd")
const Controls = preload("res://scripts/Controls.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const Options = preload("res://scripts/Options.gd")
const MainScript = preload("res://scripts/Main.gd")
const MusicScript = preload("res://scripts/Music.gd")
const Display = preload("res://scripts/Display.gd")
const Pad = preload("res://scripts/Pad.gd")
const PlayerScript = preload("res://scripts/Player.gd")

const GAME_SCENE := "res://scenes/Main.tscn"
const GOLD := Color(0.75, 0.62, 0.35)

var _menu: Control
var _layer: CanvasLayer   # The menu sits on its own layer, out of the drifting camera's way.
var _first: Button
var _cam: Camera2D
var _t := 0.0

## The menu plays the chosen soundtrack quietly: its drone, bass and tune, no drums. With no
## fight to follow, the music keeps the mix it's given. Picking a soundtrack in Options swaps
## it here too.
const MENU_MIX := {"drone": 1.0, "drums": 0.0, "pulse": 0.55, "lead": 0.7}
var music: Node

func _start_music() -> void:
	music = MusicScript.new()
	music.name = "MenuMusic"
	music.target = MENU_MIX.duplicate()
	add_child(music)

func _ready() -> void:
	Controls.apply_saved()
	Display.apply_saved()
	Pad.ensure(get_tree())
	MusicScript.apply_bus_volume()
	_start_music()
	get_tree().paused = false
	Engine.time_scale = 1.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # Crisp pixel icons.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop()
	var under := CanvasLayer.new()
	under.layer = 5
	add_child(under)
	_backdrop_overlay(under)
	_layer = CanvasLayer.new()
	_layer.layer = 10
	add_child(_layer)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.04, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(shade)
	_menu = Control.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layer.add_child(_menu)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(col)
	col.add_child(_label("PIT FIGHTS", 54, Color(0.98, 0.86, 0.55)))
	col.add_child(_label("in the Drop", 22, Color(0.8, 0.74, 0.62)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 16)
	col.add_child(gap)
	_first = _button(col, "flag", "Fight", play)
	_button(col, "hands", "Tutorial", tutorial)
	_button(col, "tree", "Options", open_options)
	_button(col, "cage", "Quit", quit)
	# Your best, in pictures: the score and the furthest wave.
	var best := HBoxContainer.new()
	best.alignment = BoxContainer.ALIGNMENT_CENTER
	best.add_theme_constant_override("separation", 8)
	col.add_child(best)
	if SaveData.best_score() > 0:
		best.add_child(_icon("coin"))
		best.add_child(_label("best %d" % SaveData.best_score(), 16, Color(1.0, 0.85, 0.4)))
		best.add_child(_icon("skull"))
		best.add_child(_label("wave %d" % SaveData.best_wave(), 16, Color(0.85, 0.83, 0.78)))
	_first.grab_focus.call_deferred()

## Behind the menu, each floor in turn (starting from a random one): the camera drifts across
## it for a few seconds, its name in the corner, then it fades to the next. A taste of the
## places a run goes through.
const SHOW_TIME := 9.0
const FADE := 1.0
var _world: Node2D
var _floor_i := 0
var _floor_t := 0.0
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _fader: ColorRect
var _floor_name: Label

func _backdrop() -> void:
	_cam = Camera2D.new()
	_cam.zoom = Vector2(0.9, 0.9)
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_cam)
	_cam.make_current()
	_floor_i = randi() % MainScript.FLOOR_SCENES.size()
	_show_floor(_floor_i)

func _backdrop_overlay(layer_node: CanvasLayer) -> void:
	_fader = ColorRect.new()
	_fader.color = Color(0.01, 0.01, 0.015, 1.0)
	_fader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fader.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer_node.add_child(_fader)
	_floor_name = Label.new()
	_floor_name.add_theme_font_size_override("font_size", 18)
	_floor_name.add_theme_color_override("font_color", Color(0.85, 0.78, 0.62))
	_floor_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_floor_name.position = Vector2(24, -48)
	_floor_name.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer_node.add_child(_floor_name)
	_floor_name.text = _title

var _title := ""

func _show_floor(i: int) -> void:
	if _world != null:
		_world.queue_free()
	var path: String = MainScript.FLOOR_SCENES[i]
	if not ResourceLoader.exists(path):
		return
	_world = Node2D.new()
	_world.process_mode = Node.PROCESS_MODE_DISABLED   # Scenery only: nothing in it runs.
	var dark := CanvasModulate.new()
	dark.color = Color(0.70, 0.68, 0.76)   # The game's gloom (Main.GLOOM).
	_world.add_child(dark)
	var floor_scene: Node2D = load(path).instantiate()
	for n in floor_scene.find_children("*", "", true, false):
		if n.get_script() != null and String(n.get_script().resource_path).ends_with("Rack.gd"):
			n.queue_free()   # No price tags on the scenery.
	_world.add_child(floor_scene)
	add_child(_world)
	move_child(_world, 0)
	_title = String(floor_scene.get("title")).capitalize() if floor_scene.get("title") != null else ""
	if _floor_name != null:
		_floor_name.text = _title
	# A slow drift from one side of the floor towards the other, through the middle.
	var size: Vector2 = floor_scene.get("size") if floor_scene.get("size") != null else Vector2(2200, 2000)
	var inset := Vector2(560, 380)
	var a := Vector2(randf_range(inset.x, size.x * 0.45), randf_range(inset.y, size.y - inset.y))
	_from = a
	_to = Vector2(size.x - a.x, size.y - a.y).clamp(inset, size - inset)
	_floor_t = 0.0

func _process(delta: float) -> void:
	_t += delta
	_floor_t += delta
	if _cam != null:
		var k := clampf(_floor_t / SHOW_TIME, 0.0, 1.0)
		_cam.position = _from.lerp(_to, k * k * (3.0 - 2.0 * k))
	if _fader != null:
		var fade_in := 1.0 - clampf(_floor_t / FADE, 0.0, 1.0)
		var fade_out := clampf((_floor_t - SHOW_TIME + FADE) / FADE, 0.0, 1.0)
		_fader.color.a = maxf(fade_in, fade_out)
		if _floor_name != null:
			_floor_name.modulate.a = 1.0 - maxf(fade_in, fade_out)
	if _floor_t >= SHOW_TIME:
		_floor_i = (_floor_i + 1) % MainScript.FLOOR_SCENES.size()
		_show_floor(_floor_i)

func _unhandled_input(event: InputEvent) -> void:
	if Display.handle_key(event):
		get_viewport().set_input_as_handled()
	elif _picker != null and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_picker()

## Fight: first, who you were before the Drop (Player.ORIGINS), in pictures. The last pick is lit.
var _picker: Control
func play() -> void:
	Sfx.ui(self, "ui")
	_menu.visible = false
	_picker = Control.new()
	_picker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_picker)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picker.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	center.add_child(col)
	col.add_child(_label("WHO WERE YOU?", 34, Color(0.98, 0.86, 0.55)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	var last: String = String(SaveData.value("origin", "fighter"))
	var lit: Button = null
	for id: String in PlayerScript.ORIGINS:
		var card := _origin_card(id)
		row.add_child(card)
		if lit == null or id == last:
			lit = card
	var back := _button(col, "", "Back", _close_picker)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lit.grab_focus.call_deferred()

func _origin_card(id: String) -> Button:
	var o: Dictionary = PlayerScript.ORIGINS[id]
	var b := Button.new()
	b.custom_minimum_size = Vector2(250, 230)
	var states := {"normal": Color(0.12, 0.11, 0.1, 0.92), "hover": Color(0.24, 0.21, 0.16, 0.95),
		"pressed": Color(0.3, 0.25, 0.17), "focus": Color(0.24, 0.21, 0.16, 0.95)}
	for st in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[st]
		box.border_color = GOLD if st != "normal" else Color(0.35, 0.31, 0.25)
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		b.add_theme_stylebox_override(st, box)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var big := Control.new()
	big.custom_minimum_size = Vector2(0, 64)
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.draw.connect(func() -> void: Icons.draw(big, o.icon, big.size * 0.5, 2.6))
	v.add_child(big)
	var name_l := _label(o.name, 24, Color(0.98, 0.9, 0.7))
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name_l)
	for chip: Array in o.chips:
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 6)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := _icon(chip[0])
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(ic)
		var cl := _label(chip[1], 15, Color(0.85, 0.83, 0.78))
		cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(cl)
		v.add_child(h)
	b.pressed.connect(start_as.bind(id))
	return b

func _close_picker() -> void:
	if _picker != null:
		_picker.queue_free()
		_picker = null
	_menu.visible = true
	_first.grab_focus.call_deferred()

## Start a run as this origin (remembered for next time).
func start_as(id: String) -> void:
	PlayerScript.chosen_origin = id
	SaveData.store("origin", id)
	MainScript.tutorial = false
	_go()

func tutorial() -> void:
	MainScript.tutorial = true
	_go()

func _go() -> void:
	Sfx.ui(self, "ui")
	MainScript.use_test_room = false
	get_tree().change_scene_to_file(GAME_SCENE)

func open_options() -> void:
	Sfx.ui(self, "ui")
	_menu.visible = false
	var o := Options.new()
	o.closed.connect(func() -> void:
		_menu.visible = true
		_first.grab_focus.call_deferred())
	_layer.add_child(o)

func quit() -> void:
	get_tree().quit()

func _button(parent: Control, icon: String, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = Icons.texture(icon)
	b.expand_icon = false
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(260, 48)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_constant_override("h_separation", 16)
	var states := {"normal": Color(0.12, 0.11, 0.1, 0.9), "hover": Color(0.24, 0.21, 0.16, 0.95),
		"pressed": Color(0.3, 0.25, 0.17), "focus": Color(0.24, 0.21, 0.16, 0.95)}
	for st in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[st]
		box.border_color = GOLD if st != "normal" else Color(0.35, 0.31, 0.25)
		box.set_border_width_all(2)
		box.set_corner_radius_all(5)
		box.content_margin_left = 18
		b.add_theme_stylebox_override(st, box)
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.92, 0.7))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.7))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _icon(name: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 24)
	c.draw.connect(func() -> void: Icons.draw(c, name, c.size * 0.5, 1.0))
	return c

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

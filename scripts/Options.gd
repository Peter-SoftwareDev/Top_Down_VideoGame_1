extends Control
## Options, from the main menu or the pause menu: the controls (each action as its picture,
## its key or mouse button, and its gamepad button), click a key to change it, and the music.
## Emits `closed` when you go back.

const Sfx = preload("res://scripts/Sfx.gd")
const Icons = preload("res://scripts/Icons.gd")
const Controls = preload("res://scripts/Controls.gd")
const MusicScript = preload("res://scripts/Music.gd")
const AmbienceScript = preload("res://scripts/Ambience.gd")
const Display = preload("res://scripts/Display.gd")
const Pad = preload("res://scripts/Pad.gd")
const FloorBuilder = preload("res://scripts/FloorBuilder.gd")

signal closed

const GOLD := Color(0.75, 0.62, 0.35)
const PAD_NAMES := {0: "A", 1: "B", 2: "X", 3: "Y", 4: "View", 6: "Start", 9: "LB", 10: "RB",
	11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}

var _waiting := ""            # The action waiting for a new key, or "".
var _buttons := {}            # action -> its key Button
var _first: Button
var _soundtrack: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # Crisp pixel icons.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.94)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)
	col.add_child(_label("OPTIONS", 30, Color(0.95, 0.92, 0.85)))

	# The controls: picture, name, key (click to change), gamepad.
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	# Two columns: the controls on the left, the window and the sound on the right (so it all
	# fits a small window).
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 40)
	col.add_child(sides)
	sides.add_child(grid)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 12)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	sides.add_child(right)
	for h in ["", "", "Keyboard / mouse", "Gamepad"]:
		grid.add_child(_label(h, 13, Color(0.6, 0.58, 0.54)))
	for row in Controls.REBINDABLE:
		var action: String = row[0]
		grid.add_child(_icon(row[1]))
		grid.add_child(_label(row[2], 15, Color(0.88, 0.86, 0.8), HORIZONTAL_ALIGNMENT_LEFT))
		var b := Button.new()
		b.custom_minimum_size = Vector2(170, 30)
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(_start_rebind.bind(action))
		_style(b)
		_buttons[action] = b
		if _first == null:
			_first = b
		grid.add_child(b)
		grid.add_child(_label(_pad_label(action), 14, Color(0.7, 0.68, 0.62)))
	# The fixed ones: aiming, weapons, pause.
	for fixed in [["bow", "Aim", "Mouse", "Right stick"], ["sword", "Heavy blow", "Hold attack", "RB (hold)"], ["sword", "Switch weapon", "1-9, wheel", "D-pad left / right"],
			["", "Pause", "Esc", "Start  (B: back)"]]:
		grid.add_child(_icon(fixed[0]))
		grid.add_child(_label(fixed[1], 15, Color(0.88, 0.86, 0.8), HORIZONTAL_ALIGNMENT_LEFT))
		grid.add_child(_label(fixed[2], 15, Color(0.6, 0.58, 0.54)))
		grid.add_child(_label(fixed[3], 14, Color(0.7, 0.68, 0.62)))
	_refresh()

	# The window: fullscreen (F11), and the mouse kept inside it.
	var screen := VBoxContainer.new()
	screen.add_theme_constant_override("separation", 6)
	right.add_child(screen)
	for spec in [["Fullscreen  (F11)", Display.fullscreen(), Display.set_fullscreen], ["Keep the mouse in the window", Display.confine_mouse(), Display.set_confine_mouse],
			["Pad vibration", Pad.vibration(), Pad.set_vibration],
			["New map every run (Holding Cells, early)", FloorBuilder.enabled(), FloorBuilder.set_enabled]]:
		var cb := CheckButton.new()
		cb.text = spec[0]
		cb.button_pressed = spec[1]
		cb.add_theme_font_size_override("font_size", 15)
		var setter: Callable = spec[2]
		cb.toggled.connect(func(on: bool) -> void:
			Sfx.ui(self, "ui")
			setter.call(on))
		screen.add_child(cb)
	# The music.
	var music := HBoxContainer.new()
	music.add_theme_constant_override("separation", 10)
	music.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(music)
	music.add_child(_label("Music", 15, Color(0.88, 0.86, 0.8)))
	var vol := HSlider.new()
	vol.min_value = 0.0
	vol.max_value = 1.0
	vol.step = 0.05
	vol.custom_minimum_size = Vector2(200, 24)
	vol.value = MusicScript.volume_setting()
	vol.value_changed.connect(func(v: float) -> void: MusicScript.set_volume_setting(v))
	music.add_child(vol)
	_soundtrack = Button.new()
	_soundtrack.custom_minimum_size = Vector2(240, 30)
	_soundtrack.pressed.connect(_cycle_soundtrack)
	_style(_soundtrack)
	music.add_child(_soundtrack)
	_soundtrack.text = MusicScript.SOUNDTRACKS[MusicScript.soundtrack_setting()][1]
	# Sound effects (the ambience included), and the floors' ambience and the crowd on their own.
	_volume_row(right, "Sound", Sfx.volume_setting(), func(v: float) -> void: Sfx.set_volume_setting(v))
	_volume_row(right, "Ambience", AmbienceScript.volume_setting(), func(v: float) -> void: AmbienceScript.set_volume_setting(v))

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 16)
	right.add_child(foot)
	var reset := Button.new()
	reset.text = "Reset controls"
	reset.custom_minimum_size = Vector2(180, 38)
	reset.pressed.connect(func() -> void:
		Controls.reset()
		_refresh())
	_style(reset)
	foot.add_child(reset)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(180, 38)
	back.pressed.connect(close)
	_style(back, true)
	foot.add_child(back)
	_first.grab_focus.call_deferred()

func close() -> void:
	_waiting = ""
	Sfx.ui(self, "ui")
	closed.emit()
	queue_free()

func _start_rebind(action: String) -> void:
	Sfx.ui(self, "ui")
	_waiting = action
	_refresh()

## While a control waits for its new key, the next key or mouse button press is it. Esc
## cancels; otherwise Esc closes Options.
func _input(event: InputEvent) -> void:
	if _waiting == "":
		var pad_back: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B
		if pad_back or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			close()
		return
	var ev: InputEvent = null
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			_waiting = ""
			_refresh()
			get_viewport().set_input_as_handled()
			return
		ev = event
	elif event is InputEventMouseButton and event.pressed:
		ev = event
	if ev == null:
		return
	get_viewport().set_input_as_handled()
	var action := _waiting
	_waiting = ""
	if Controls.rebind(action, ev):
		Sfx.ui(self, "ui")
	_refresh()

func _refresh() -> void:
	for action: String in _buttons:
		var b: Button = _buttons[action]
		b.text = "press a key..." if action == _waiting else Controls.kb_label(action)

func _volume_row(col: Control, what: String, value: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	row.add_child(_label(what, 15, Color(0.88, 0.86, 0.8)))
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.custom_minimum_size = Vector2(200, 24)
	s.value = value
	s.value_changed.connect(on_change)
	row.add_child(s)

func _cycle_soundtrack() -> void:
	var names: Array = MusicScript.SOUNDTRACKS.keys()
	var i := names.find(MusicScript.soundtrack_setting())
	MusicScript.set_soundtrack_setting(names[(i + 1) % names.size()], get_tree())
	_soundtrack.text = MusicScript.SOUNDTRACKS[MusicScript.soundtrack_setting()][1]

static func _pad_label(action: String) -> String:
	var parts := []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton:
			parts.append(PAD_NAMES.get(ev.button_index, "Button %d" % ev.button_index))
		elif ev is InputEventJoypadMotion:
			match ev.axis:
				JOY_AXIS_TRIGGER_LEFT: parts.append("LT")
				JOY_AXIS_TRIGGER_RIGHT: parts.append("RT")
				JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y:
					if not parts.has("Left stick"):
						parts.append("Left stick")
	for axis in load("res://scripts/Pad.gd").trigger_binds.get(action, []):   # (Driven by Pad.gd.)
		parts.append("LT" if axis == JOY_AXIS_TRIGGER_LEFT else "RT")
	return " / ".join(parts) if not parts.is_empty() else "-"

func _icon(name: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(28, 28)
	c.draw.connect(func() -> void:
		if name == "roll":
			Icons.roll(c, c.size * 0.5, 9.0)
		elif name != "":
			Icons.draw(c, name, c.size * 0.5, 1.0))
	return c

func _label(text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _style(b: Button, lit: bool = false) -> void:
	var states := {"normal": Color(0.16, 0.15, 0.13), "hover": Color(0.26, 0.23, 0.17),
		"pressed": Color(0.32, 0.27, 0.18), "focus": Color(0.26, 0.23, 0.17)}
	for st in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[st]
		box.border_color = GOLD if (lit or st == "focus" or st == "hover") else Color(0.3, 0.29, 0.28)
		box.set_border_width_all(2)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(5)
		b.add_theme_stylebox_override(st, box)
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	b.add_theme_color_override("font_focus_color", Color(1.0, 0.95, 0.8))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.8))

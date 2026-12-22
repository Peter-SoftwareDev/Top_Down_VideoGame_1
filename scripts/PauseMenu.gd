extends CanvasLayer
## Esc pauses: Resume, Options (controls and music), back to the main menu, Quit, and a
## debug button to restart the run from scratch.

const Sfx = preload("res://scripts/Sfx.gd")

var main: Node
var open := false
var _panel: Control
var _resume_button: Button
var _music_button: Button
var _soundtrack_button: Button
var _sound_button: Button
var _ambience_button: Button
const MusicScript = preload("res://scripts/Music.gd")
const Options = preload("res://scripts/Options.gd")
const MENU_SCENE := "res://scenes/Menu.tscn"
const AmbienceScript = preload("res://scripts/Ambience.gd")
const MUSIC_STEPS := [1.0, 0.7, 0.4, 0.0]

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = Control.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.visible = false
	add_child(_panel)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.8)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	center.add_child(column)
	column.add_child(_label("PAUSED", 32, Color(0.95, 0.92, 0.85)))
	_resume_button = _button(column, "Resume   (Esc)", resume)
	_button(column, "Options", open_options)
	_button(column, "Restart run   (debug)", restart)
	_button(column, "Quit to menu", quit_to_menu)
	_button(column, "Quit to desktop", quit)

## Options (controls and music) over the pause menu; back here when it closes.
func open_options() -> void:
	_panel.visible = false
	var o := Options.new()
	o.closed.connect(func() -> void:
		_panel.visible = true
		_resume_button.grab_focus.call_deferred())
	add_child(o)

func quit_to_menu() -> void:
	open = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(MENU_SCENE)

func _music_text() -> String:
	var v := MusicScript.volume_setting()
	return "Music: off" if v <= 0.0 else "Music: %d%%" % roundi(v * 100.0)

## Step the music volume down through 100 / 70 / 40 / off (saved).
func cycle_music() -> void:
	var v := MusicScript.volume_setting()
	var i := 0
	for k in MUSIC_STEPS.size():
		if absf(MUSIC_STEPS[k] - v) < 0.05:
			i = k
	MusicScript.set_volume_setting(MUSIC_STEPS[(i + 1) % MUSIC_STEPS.size()])
	if _music_button != null:
		_music_button.text = _music_text()

func _volume_text(what: String, v: float) -> String:
	return what + (": off" if v <= 0.0 else ": %d%%" % roundi(v * 100.0))

## The next step down 100 / 70 / 40 / off from `v` (and round again).
func _next_step(v: float) -> float:
	var i := 0
	for k in MUSIC_STEPS.size():
		if absf(MUSIC_STEPS[k] - v) < 0.05:
			i = k
	return MUSIC_STEPS[(i + 1) % MUSIC_STEPS.size()]

## Sound effects, ambience included (saved).
func cycle_sound() -> void:
	Sfx.set_volume_setting(_next_step(Sfx.volume_setting()))
	if _sound_button != null:
		_sound_button.text = _volume_text("Sound", Sfx.volume_setting())

## Just the floors' ambience and the crowd (saved).
func cycle_ambience() -> void:
	AmbienceScript.set_volume_setting(_next_step(AmbienceScript.volume_setting()))
	if _ambience_button != null:
		_ambience_button.text = _volume_text("Ambience", AmbienceScript.volume_setting())

func _soundtrack_text() -> String:
	return "Soundtrack: " + MusicScript.SOUNDTRACKS[MusicScript.soundtrack_setting()][1]

## Switch to the next wave soundtrack (Music.SOUNDTRACKS), saved; the music swaps over at once.
func cycle_soundtrack() -> void:
	var names: Array = MusicScript.SOUNDTRACKS.keys()
	var i := names.find(MusicScript.soundtrack_setting())
	MusicScript.set_soundtrack_setting(names[(i + 1) % names.size()], get_tree())
	if _soundtrack_button != null:
		_soundtrack_button.text = _soundtrack_text()

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 40)
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(func(): Sfx.ui(self, "ui"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _unhandled_input(event: InputEvent) -> void:
	if preload("res://scripts/Display.gd").handle_key(event):
		get_viewport().set_input_as_handled()
		return
	# B on a pad: back out of the pause menu (as Start does).
	if open and _panel.visible and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		get_viewport().set_input_as_handled()
		resume()
		return
	if event.is_action_pressed("menu"):
		if get_tree().get_first_node_in_group("run_summary") != null:
			return   # The run's over: the tally has its own buttons.
		if not _panel.visible and open:
			return   # Options is open over us: it handles Esc.
		get_viewport().set_input_as_handled()
		if open:
			resume()
		elif not get_tree().paused or _player_dead():   # Not over the upgrade draft or loadout select.
			pause()

func pause() -> void:
	open = true
	_panel.visible = true
	get_tree().paused = true
	_resume_button.grab_focus.call_deferred()

func resume() -> void:
	open = false
	_panel.visible = false
	get_tree().paused = false

func restart() -> void:
	open = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()

func quit() -> void:
	get_tree().quit()

func _player_dead() -> bool:
	var p := get_tree().get_first_node_in_group("player")
	return p != null and p.is_dead

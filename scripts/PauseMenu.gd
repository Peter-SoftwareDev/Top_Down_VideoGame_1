extends CanvasLayer
## Esc pauses: Resume, Quit, the controls, and a debug button to restart the run from
## scratch. (Runs are long now: there's no restart key to hit by accident.)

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
	_music_button = _button(column, _music_text(), cycle_music)
	_soundtrack_button = _button(column, _soundtrack_text(), cycle_soundtrack)
	_sound_button = _button(column, _volume_text("Sound", Sfx.volume_setting()), cycle_sound)
	_ambience_button = _button(column, _volume_text("Ambience", AmbienceScript.volume_setting()), cycle_ambience)
	_button(column, "Restart run   (debug)", restart)
	if main != null and main.mode != "combat":
		_button(column, "Change loadout", change_loadout)
	_button(column, "Quit to desktop", quit)
	var controls := _label("\n".join([
		"WASD move   |   Mouse aim",
		"LMB attack (hold to draw a bow)   |   RMB kick",
		"1-9 / mouse wheel switch weapon   |   F buy at a rack, pick up gear",
		"Space dodge   |   C / Ctrl crouch",
		"Attack into a guard's wind-up to PARRY",
		"Kick guards into pits, water and each other",
		"Kick a brazier over to spill burning coals; kick a Rift coil to charge the iron",
		"Hold a bow or crossbow near a flame to light the shot",
		"On fire? Roll (Space) or step in water",
		"G try on gear (sandbox)",
	]), 14, Color(0.68, 0.66, 0.6))
	column.add_child(controls)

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
	_sound_button.text = _volume_text("Sound", Sfx.volume_setting())

## Just the floors' ambience and the crowd (saved).
func cycle_ambience() -> void:
	AmbienceScript.set_volume_setting(_next_step(AmbienceScript.volume_setting()))
	_ambience_button.text = _volume_text("Ambience", AmbienceScript.volume_setting())

func _soundtrack_text() -> String:
	return "Soundtrack: " + MusicScript.SOUNDTRACKS[MusicScript.soundtrack_setting()][1]

## Switch to the next wave soundtrack (Music.SOUNDTRACKS), saved; the music swaps over at once.
func cycle_soundtrack() -> void:
	var names: Array = MusicScript.SOUNDTRACKS.keys()
	var i := names.find(MusicScript.soundtrack_setting())
	MusicScript.set_soundtrack_setting(names[(i + 1) % names.size()], get_tree())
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
	if event.is_action_pressed("menu"):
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

func change_loadout() -> void:
	main.get_script().chosen_loadout = -1
	restart()

func quit() -> void:
	get_tree().quit()

func _player_dead() -> bool:
	var p := get_tree().get_first_node_in_group("player")
	return p != null and p.is_dead

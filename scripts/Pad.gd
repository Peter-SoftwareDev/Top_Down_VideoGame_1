extends Node
## The gamepad, everywhere: one of these sits at the root (ensure()) and notices whether you're
## on a pad or the mouse and keyboard, in the menus as much as in a fight (Player.using_pad is
## what everything reads). It also gives the pad its feel: rumble(), and the menus' rules
## (pad_menus(): the d-pad moves through buttons; the sticks walk and aim).

const SaveData = preload("res://scripts/SaveData.gd")

static func ensure(tree: SceneTree) -> void:
	pad_menus()
	if tree.root.get_node_or_null("Pad") != null:
		return
	var p: Node = load("res://scripts/Pad.gd").new()
	p.name = "Pad"
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	tree.root.add_child.call_deferred(p)

## Every menu works on a pad: A presses the lit button, B backs out (the project's accept and
## cancel had only keys), and the left stick or the d-pad move between buttons.
static func pad_menus() -> void:
	_ensure_button("ui_accept", JOY_BUTTON_A)
	_ensure_button("ui_cancel", JOY_BUTTON_B)

static func _ensure_button(action: String, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		return
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and ev.button_index == button:
			return
	var e := InputEventJoypadButton.new()
	e.button_index = button
	InputMap.action_add_event(action, e)

## While the upgrade trees are open (they don't stop the fight), the left stick walks you about,
## so only the d-pad moves between their tiles; everywhere else the stick does too.
static var _stick_ui := {}
static func menus_on_dpad(on: bool) -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		if not InputMap.has_action(a):
			continue
		if on:
			for ev in InputMap.action_get_events(a):
				if ev is InputEventJoypadMotion:
					_stick_ui[a] = _stick_ui.get(a, []) + [ev]
					InputMap.action_erase_event(a, ev)
		else:
			for ev in _stick_ui.get(a, []):
				InputMap.action_add_event(a, ev)
			_stick_ui.erase(a)

func _input(event: InputEvent) -> void:
	var P: Script = load("res://scripts/Player.gd")
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		if not P.using_pad:
			P.using_pad = true
			_focus_something()
	elif (event is InputEventMouseMotion and event.relative.length() > 3.0) or event is InputEventMouseButton or event is InputEventKey:
		P.using_pad = false

## Picked up the pad on a menu with nothing lit: light its first button.
func _focus_something() -> void:
	var vp := get_viewport()
	if vp.gui_get_focus_owner() != null:
		return
	for b in get_tree().root.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn.is_visible_in_tree() and btn.focus_mode != Control.FOCUS_NONE and not btn.disabled:
			btn.grab_focus()
			return

# --- Rumble -------------------------------------------------------------------------------

static func vibration() -> bool:
	return bool(SaveData.value("vibration", true))

static func set_vibration(on: bool) -> void:
	SaveData.store("vibration", on)
	if not on:
		for d in Input.get_connected_joypads():
			Input.stop_joy_vibration(d)

## A shake of the pad: `weak` (the light motor) and `strong` 0..1, for `seconds`. Only when
## you're playing on it and haven't turned it off.
static func rumble(weak: float, strong: float, seconds: float) -> void:
	var P: Script = load("res://scripts/Player.gd")
	if not P.using_pad or not vibration() or DisplayServer.get_name() == "headless":
		return
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)

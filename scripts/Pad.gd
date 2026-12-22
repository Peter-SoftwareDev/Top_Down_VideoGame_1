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

## Menus move with the d-pad (and the keys), not the sticks: in the upgrade trees the left stick
## walks you about while the d-pad picks a tile.
static func pad_menus() -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		if not InputMap.has_action(a):
			continue
		for ev in InputMap.action_get_events(a):
			if ev is InputEventJoypadMotion:
				InputMap.action_erase_event(a, ev)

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

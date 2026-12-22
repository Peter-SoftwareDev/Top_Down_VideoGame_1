extends RefCounted
## Rebindable controls. The keyboard-and-mouse binding of each action in REBINDABLE can be
## changed in Options (Options.gd); the change is saved (SaveData, "binds") and applied at
## start-up by apply_saved(). Gamepad buttons stay as they are.
##
## Prompts are drawn with the DEFAULT label of a control ("F", "RMB", ...). remap() turns a
## default label into whatever that action is bound to now, so every prompt follows a rebind
## without knowing about it (Icons.control and HUD.key call it).

const SaveData = preload("res://scripts/SaveData.gd")

## The actions you can rebind, in the order Options lists them: [action, icon, name].
const REBINDABLE := [
	["move_up", "feet", "Move up"],
	["move_down", "feet", "Move down"],
	["move_left", "feet", "Move left"],
	["move_right", "feet", "Move right"],
	["primary", "sword", "Attack"],
	["secondary", "boot", "Kick"],
	["dodge", "roll", "Dodge"],
	["grab", "hands", "Grab / throw"],
	["interact", "coin", "Buy, pick up"],
	["trees", "tree", "Upgrades"],
	["ready", "flag", "Fight (next wave)"],
]

## The default label each prompt is drawn with, and the action it stands for.
const DEFAULT_LABELS := {
	"LMB": "primary", "RMB": "secondary", "Space": "dodge", "F": "interact",
	"Tab": "trees", "R": "ready", "Q": "grab",
}

## Never bound to anything else: Esc always pauses.
const RESERVED := [KEY_ESCAPE]

## The keyboard-or-mouse event an action answers to (the first one), or null.
static func kb_event(action: String) -> InputEvent:
	if not InputMap.has_action(action):
		return null
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey or ev is InputEventMouseButton:
			return ev
	return null

## A short label for an event: "F", "Space", "LMB", "MMB"...
static func label_of(ev: InputEvent) -> String:
	if ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_LEFT: return "LMB"
			MOUSE_BUTTON_RIGHT: return "RMB"
			MOUSE_BUTTON_MIDDLE: return "MMB"
			MOUSE_BUTTON_WHEEL_UP: return "Wheel up"
			MOUSE_BUTTON_WHEEL_DOWN: return "Wheel down"
			MOUSE_BUTTON_XBUTTON1: return "Mouse 4"
			MOUSE_BUTTON_XBUTTON2: return "Mouse 5"
		return "Mouse %d" % ev.button_index
	if ev is InputEventKey:
		var code: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
		return OS.get_keycode_string(code)
	return "?"

## What an action is bound to on keyboard and mouse now, as a label.
static func kb_label(action: String) -> String:
	var ev := kb_event(action)
	return label_of(ev) if ev != null else "-"

## A prompt's default label, turned into the current binding of its action.
static func remap(kb: String) -> String:
	var action: String = DEFAULT_LABELS.get(kb, "")
	if action == "":
		return kb
	return kb_label(action)

## Every keyboard-or-mouse event an action answers to.
static func kb_events(action: String) -> Array:
	var out := []
	if InputMap.has_action(action):
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey or ev is InputEventMouseButton:
				out.append(ev)
	return out

## Bind `action` to `ev` (a key or a mouse button): it replaces the action's keyboard and
## mouse bindings (a default's spare key, like E for kick, goes too). If another rebindable
## action used `ev`, it takes this action's old binding in exchange, so nothing is left
## unbound. Returns false for a reserved key.
static func rebind(action: String, ev: InputEvent) -> bool:
	if ev is InputEventKey and RESERVED.has(ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode):
		return false
	var clean := _clean(ev)
	var old := kb_event(action)
	for row in REBINDABLE:
		var other: String = row[0]
		if other == action:
			continue
		for theirs in kb_events(other):
			if _same(theirs, clean):
				InputMap.action_erase_event(other, theirs)
				if kb_events(other).is_empty() and old != null:
					InputMap.action_add_event(other, _clean(old))
	_set_only(action, clean)
	save()
	return true

static func _set_only(action: String, ev: InputEvent) -> void:
	for e in kb_events(action):
		InputMap.action_erase_event(action, e)
	InputMap.action_add_event(action, ev)

## Back to the bindings the game ships with.
static func reset() -> void:
	InputMap.load_from_project_settings()
	load("res://scripts/Pad.gd").pad_menus()   # (Menus still move on the d-pad, not the sticks.)
	SaveData.store("binds", {})

static func save() -> void:
	var d := {}
	for row in REBINDABLE:
		var ev := kb_event(row[0])
		if ev is InputEventMouseButton:
			d[row[0]] = ["mouse", ev.button_index]
		elif ev is InputEventKey:
			d[row[0]] = ["key", ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode]
	SaveData.store("binds", d)

## Put the saved bindings back (at start-up).
static func apply_saved() -> void:
	var d: Variant = SaveData.value("binds", {})
	if not d is Dictionary:
		return
	for action: String in d:
		var spec: Array = d[action]
		if spec.size() != 2 or not InputMap.has_action(action):
			continue
		var ev: InputEvent
		if spec[0] == "mouse":
			ev = InputEventMouseButton.new()
			ev.button_index = int(spec[1])
		else:
			ev = InputEventKey.new()
			ev.physical_keycode = int(spec[1])
		_set_only(action, ev)

static func _clean(ev: InputEvent) -> InputEvent:
	if ev is InputEventMouseButton:
		var m := InputEventMouseButton.new()
		m.button_index = ev.button_index
		return m
	var k := InputEventKey.new()
	k.physical_keycode = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	return k

static func _same(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	if a is InputEventKey and b is InputEventKey:
		var ka: int = a.physical_keycode if a.physical_keycode != 0 else a.keycode
		var kb: int = b.physical_keycode if b.physical_keycode != 0 else b.keycode
		return ka == kb
	return false

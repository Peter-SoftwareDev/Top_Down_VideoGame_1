extends RefCounted
## The window: fullscreen or not, and whether the mouse is kept inside it (playtest: it was too
## easy to click outside the game while aiming). Both are saved (SaveData) and applied at start
## (the menu and the game call apply_saved()); Options has a switch for each, and F11 flips
## fullscreen anywhere.

const SaveData = preload("res://scripts/SaveData.gd")

static func fullscreen() -> bool:
	return bool(SaveData.value("fullscreen", true))

static func confine_mouse() -> bool:
	return bool(SaveData.value("confine_mouse", true))

static func set_fullscreen(on: bool) -> void:
	SaveData.store("fullscreen", on)
	_apply_window()

static func set_confine_mouse(on: bool) -> void:
	SaveData.store("confine_mouse", on)
	_apply_mouse()

static func toggle_fullscreen() -> void:
	set_fullscreen(not fullscreen())

static func apply_saved() -> void:
	_apply_window()
	_apply_mouse()

## Headless runs (the tests) have no window to change.
static func _has_window() -> bool:
	return DisplayServer.get_name() != "headless"

static func _apply_window() -> void:
	if not _has_window():
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen() else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want:
		DisplayServer.window_set_mode(want)

static func _apply_mouse() -> void:
	if not _has_window():
		return
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED if confine_mouse() else Input.MOUSE_MODE_VISIBLE

## F11, from anywhere that passes input here (the menu, the game).
static func handle_key(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F11:
		toggle_fullscreen()
		return true
	return false

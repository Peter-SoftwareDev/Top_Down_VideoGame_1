extends Control
## The main menu, where the game starts: Fight (a run), Tutorial (a guided practice),
## Options (controls and music), Quit. Behind it, the camera drifts slowly over the Holding
## Cells by torchlight.

const Sfx = preload("res://scripts/Sfx.gd")
const Icons = preload("res://scripts/Icons.gd")
const Controls = preload("res://scripts/Controls.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const Options = preload("res://scripts/Options.gd")
const MainScript = preload("res://scripts/Main.gd")
const MusicScript = preload("res://scripts/Music.gd")

const GAME_SCENE := "res://scenes/Main.tscn"
const BACKDROP := "res://scenes/floors/prison.tscn"
const GOLD := Color(0.75, 0.62, 0.35)

var _menu: Control
var _layer: CanvasLayer   # The menu sits on its own layer, out of the drifting camera's way.
var _first: Button
var _cam: Camera2D
var _t := 0.0

func _ready() -> void:
	Controls.apply_saved()
	MusicScript.apply_bus_volume()
	get_tree().paused = false
	Engine.time_scale = 1.0
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST   # Crisp pixel icons.
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop()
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

## The Holding Cells as a backdrop, lit by their own torches, under the game's gloom.
func _backdrop() -> void:
	if not ResourceLoader.exists(BACKDROP):
		return
	var world := Node2D.new()
	world.process_mode = Node.PROCESS_MODE_DISABLED   # Scenery only: nothing in it runs.
	var dark := CanvasModulate.new()
	dark.color = Color(0.36, 0.36, 0.46)
	world.add_child(dark)
	var floor_scene: Node2D = load(BACKDROP).instantiate()
	for n in floor_scene.find_children("*", "", true, false):
		if n.get_script() != null and String(n.get_script().resource_path).ends_with("Rack.gd"):
			n.queue_free()   # No price tags on the scenery.
	world.add_child(floor_scene)
	add_child(world)
	_cam = Camera2D.new()
	_cam.position = Vector2(1100, 700)
	_cam.zoom = Vector2(0.9, 0.9)
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_cam)
	_cam.make_current()

func _process(delta: float) -> void:
	_t += delta
	if _cam != null:
		_cam.position = Vector2(1100 + sin(_t * 0.05) * 700.0, 900 + sin(_t * 0.033) * 450.0)

func play() -> void:
	MainScript.tutorial = false
	_go()

func tutorial() -> void:
	MainScript.tutorial = true
	_go()

func _go() -> void:
	Sfx.ui(self, "ui")
	MainScript.mode_override = ""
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

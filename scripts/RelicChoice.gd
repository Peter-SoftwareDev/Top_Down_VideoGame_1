extends CanvasLayer
## Choose a relic (Relics.gd): three cards, one pick, or coin instead. The fight waits. Click a
## card, press 1-3, or move with the arrows or the pad and press the button. For the first half
## second nothing can be picked, so a last swing at the boss doesn't choose for you.

signal chosen(id: String)   # "" for the coin.

const Relics = preload("res://scripts/Relics.gd")
const UpgradeTree = preload("res://scripts/UpgradeTree.gd")
const Icons = preload("res://scripts/Icons.gd")
const Sfx = preload("res://scripts/Sfx.gd")

const GUARD_MS := 500
const CARD := Vector2(230, 270)

var offered: Array[String] = []
var _opened := 0
var _done := false
var _buttons: Array[Button] = []

func _ready() -> void:
	layer = 65
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("relic_choice")
	_opened = Time.get_ticks_msec()
	get_tree().paused = true
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.04, 0.86)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 22)
	center.add_child(col)
	col.add_child(_label("CHOOSE ONE", 34, Color(0.98, 0.86, 0.55)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	col.add_child(row)
	for i in offered.size():
		row.add_child(_card(i))
	var skip := _button(Vector2(150, 44), "")
	var face := HBoxContainer.new()
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(_picture(["coin", "", ""], 1.2, Color.WHITE))
	face.add_child(_label("+%d" % Relics.COIN, 18, Color(1.0, 0.85, 0.4)))
	skip.add_child(face)
	var holder := CenterContainer.new()
	holder.add_child(skip)
	col.add_child(holder)
	if not _buttons.is_empty():
		_buttons[0].grab_focus.call_deferred()
	Sfx.ui(self, "chime")

func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var i: int = event.physical_keycode - KEY_1
		if i >= 0 and i < offered.size():
			get_viewport().set_input_as_handled()
			pick(offered[i])

## Take `id` ("" for the coin).
func pick(id: String) -> void:
	if _done or Time.get_ticks_msec() - _opened < GUARD_MS or (id != "" and not offered.has(id)):
		return
	_done = true
	remove_from_group("relic_choice")
	get_tree().paused = false
	Sfx.ui(self, "coins" if id == "" else "equip")
	chosen.emit(id)
	queue_free()

func _card(i: int) -> Button:
	var id := offered[i]
	var d: Dictionary = Relics.ALL[id]
	var b := _button(CARD, id)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 12)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_picture(d.sym, 4.0, d.tint))
	v.add_child(_label(String(d.name), 20, Color(1.0, 0.92, 0.75)))
	var text := _label(String(d.desc), 15, Color(0.85, 0.82, 0.76))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(CARD.x - 28.0, 84)
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	v.add_child(text)
	b.add_child(v)
	return b

func _button(size: Vector2, id: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = size
	for st: String in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.1, 0.085, 0.08) if st == "normal" else Color(0.17, 0.14, 0.11)
		box.set_border_width_all(1 if st == "normal" else 3)
		box.border_color = Color(0.45, 0.38, 0.25) if st == "normal" else Color(1.0, 0.82, 0.4)
		box.set_corner_radius_all(6)
		box.draw_center = st != "focus"
		b.add_theme_stylebox_override(st, box)
	b.pressed.connect(func() -> void: pick(id))
	_buttons.append(b)
	return b

func _picture(sym: Array, scale: float, tint: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(26, 26) * scale
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: UpgradeTree._draw_symbol(c, sym, c.size * 0.5, scale, tint))
	return c

func _label(text: String, fs: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	return l

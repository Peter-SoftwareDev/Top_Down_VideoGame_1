extends RefCounted
## The game's picture vocabulary: icons for every weapon, throwable, piece of gear and supply,
## and the HUD's symbols (coin, skull, horn, hourglass, ...), from assets/art/ui/icons.png
## (drawn by tools/pixelart/icons.py). Plus keycaps and mouse buttons, drawn in code, so a
## prompt can show the button itself instead of a sentence about it.

const Assets = preload("res://scripts/Assets.gd")
const Controls = preload("res://scripts/Controls.gd")
const DIR := "res://assets/art/ui/"

static var _tex: Texture2D
static var _index := {}
static var _size := 24
static var _cols := 8

static func _load() -> void:
	if _tex != null:
		return
	_tex = Assets.texture(DIR + "icons.png")
	var f := FileAccess.open(DIR + "icons.json", FileAccess.READ)
	if f != null:
		var data: Variant = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			_index = data.get("icons", {})
			_size = int(data.get("size", 24))
			_cols = int(data.get("cols", 8))

## Stand-ins for icons the art hasn't drawn yet: [the icon to use, a tint]. The real icon wins as
## soon as it's in icons.json.
const FALLBACK := {"frostglass": ["riftshard", Color(0.8, 0.9, 1.2)], "fists": ["fist", Color.WHITE]}

static func has(name: String) -> bool:
	_load()
	return _index.has(name) or (FALLBACK.has(name) and _index.has(FALLBACK[name][0]))

## The icon actually drawn for `name`, and its tint (a stand-in's).
static func _resolve(name: String) -> Array:
	if not _index.has(name) and FALLBACK.has(name):
		return FALLBACK[name]
	return [name, Color.WHITE]

## The icon for something on a rack or in your hands.
static func for_item(kind: String, item: String, slot: String = "") -> String:
	match kind:
		"weapon", "item":
			return item
		"armour":
			return slot
	return kind

## Icon `name` as a texture of its own (for a Button's icon), or null.
static func texture(name: String) -> Texture2D:
	_load()
	name = _resolve(name)[0]
	if _tex == null or not _index.has(name):
		return null
	var i: int = int(_index[name])
	var a := AtlasTexture.new()
	a.atlas = _tex
	a.region = Rect2((i % _cols) * _size, (i / _cols) * _size, _size, _size)
	return a

## Draw icon `name` centred at `at`, `scale` times its 24 px size.
static func draw(ci: CanvasItem, name: String, at: Vector2, scale: float = 1.0, tint: Color = Color.WHITE) -> void:
	_load()
	var res := _resolve(name)
	name = res[0]
	tint = tint * (res[1] as Color)
	if _tex == null or not _index.has(name):
		return
	var i: int = int(_index[name])
	var src := Rect2((i % _cols) * _size, (i / _cols) * _size, _size, _size)
	var s := _size * scale
	ci.draw_texture_rect_region(_tex, Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), src, tint)

## A keycap with `label` on it ("F", "Tab", "Space"...), centred at `at`. Returns its width.
static func keycap(ci: CanvasItem, label: String, at: Vector2, h: float = 22.0, tint: Color = Color.WHITE) -> float:
	var font := ThemeDB.fallback_font
	var fs := int(h * 0.6)
	var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := maxf(h, tw + h * 0.6)
	var r := Rect2(at - Vector2(w, h) * 0.5, Vector2(w, h))
	ci.draw_rect(Rect2(r.position + Vector2(0, 3), r.size), Color(0.05, 0.04, 0.05, 0.85 * tint.a))
	ci.draw_rect(r, Color(0.86, 0.82, 0.72, tint.a) * Color(tint.r, tint.g, tint.b, 1.0))
	ci.draw_rect(r.grow(-2.0), Color(0.95, 0.92, 0.84, tint.a) * Color(tint.r, tint.g, tint.b, 1.0))
	ci.draw_string(font, Vector2(at.x - tw * 0.5, at.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.15, 0.12, 0.1, tint.a))
	return w

## The pad's View button (two little overlapping windows, the small button left of centre; Back
## or Select on older pads), as a round cap, centred at `at`.
static func view_button(ci: CanvasItem, at: Vector2, h: float = 22.0, tint: Color = Color.WHITE) -> float:
	var r := h * 0.5
	var t := Color(tint.r, tint.g, tint.b, 1.0)
	ci.draw_circle(at + Vector2(0, 3), r, Color(0.05, 0.04, 0.05, 0.85 * tint.a))
	ci.draw_circle(at, r, Color(0.86, 0.82, 0.72, tint.a) * t)
	ci.draw_circle(at, r - 2.0, Color(0.95, 0.92, 0.84, tint.a) * t)
	var ink := Color(0.15, 0.12, 0.1, tint.a)
	var s := h * 0.26
	ci.draw_rect(Rect2(at + Vector2(-s * 1.15, -s * 0.95), Vector2(s * 1.4, s * 1.1)), ink, false, 1.6)
	ci.draw_rect(Rect2(at + Vector2(-s * 0.25, -s * 0.15), Vector2(s * 1.4, s * 1.1)), Color(0.95, 0.92, 0.84, tint.a) * t)
	ci.draw_rect(Rect2(at + Vector2(-s * 0.25, -s * 0.15), Vector2(s * 1.4, s * 1.1)), ink, false, 1.6)
	return h

## A mouse with its left or right button lit ("L" / "R"), centred at `at`.
static func mouse(ci: CanvasItem, button: String, at: Vector2, h: float = 24.0, tint: Color = Color.WHITE) -> float:
	var w := h * 0.7
	var body := Color(0.86, 0.82, 0.72, tint.a)
	var lit := Color(1.0, 0.68, 0.28, tint.a)
	var r := w * 0.5
	var top := at + Vector2(0, -h * 0.5 + r)
	var bot := at + Vector2(0, h * 0.5 - r)
	# A rounded body: two half-discs and the middle.
	for c in [top + Vector2(0, 3), bot + Vector2(0, 3)]:
		ci.draw_circle(c, r, Color(0.05, 0.04, 0.05, 0.85 * tint.a))
	ci.draw_circle(top, r, body)
	ci.draw_circle(bot, r, body)
	ci.draw_rect(Rect2(Vector2(at.x - r, top.y), Vector2(w, bot.y - top.y)), body)
	# The lit button: one quarter of the top.
	var sgn := -1.0 if button == "L" else 1.0
	var pts := PackedVector2Array([top, top + Vector2(sgn * (r - 1.5), 0)])
	for k in 7:
		var a := -PI * 0.5 + sgn * (PI * 0.5) * (1.0 - k / 6.0)
		pts.append(top + Vector2(cos(a), sin(a)) * (r - 1.5))
	pts.append(top + Vector2(0, -(r - 1.5)))
	pts.append(top + Vector2(0, 2))
	ci.draw_colored_polygon(pts, lit)
	ci.draw_line(top + Vector2(0, -r + 1), top + Vector2(0, 3), Color(0.3, 0.27, 0.24, tint.a), 1.0)
	ci.draw_line(Vector2(at.x - r + 1, top.y + 3), Vector2(at.x + r - 1, top.y + 3), Color(0.3, 0.27, 0.24, tint.a), 1.0)
	return w

## The control for an action as a picture: a mouse button, or a keycap. `pad` swaps in the
## gamepad button name.
static func control(ci: CanvasItem, kb: String, pad: String, using_pad: bool, at: Vector2, h: float = 22.0, tint: Color = Color.WHITE) -> float:
	if using_pad:
		if pad == "View":
			return view_button(ci, at, h, tint)
		return keycap(ci, pad, at, h, tint)
	kb = Controls.remap(kb)   # Follow a rebind (Options).
	if kb == "LMB" or kb == "RMB":
		return mouse(ci, kb.left(1), at, h + 2.0, tint)
	return keycap(ci, kb, at, h, tint)

## How wide control() would draw, without drawing it (to lay things out beside it).
static func control_width(kb: String, pad: String, using_pad: bool, h: float = 22.0) -> float:
	var label := pad if using_pad else Controls.remap(kb)
	if using_pad and label == "View":
		return h
	if not using_pad and (label == "LMB" or label == "RMB"):
		return (h + 2.0) * 0.7
	var fs := int(h * 0.6)
	return maxf(h, ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + h * 0.6)

## A small dodge-roll glyph (a curling arrow), for the controls strip.
static func roll(ci: CanvasItem, at: Vector2, r: float = 9.0, c: Color = Color(0.92, 0.88, 0.8)) -> void:
	ci.draw_arc(at, r, PI * 0.15, PI * 1.6, 14, c, 2.5)
	var tip := at + Vector2.from_angle(PI * 0.15) * r
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(5, -1), tip + Vector2(-3, -5), tip + Vector2(-2, 4)]), c)

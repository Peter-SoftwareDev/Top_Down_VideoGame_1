extends Node2D
## A layered ("paper-doll") pixel-art character.
##
## Humans are built at runtime from layer sheets in assets/art/chars/human/: a body plus
## whatever gear is equipped (back, head, torso, hands, feet; each by tier). The layers are
## stacked in the right order for each facing, outlined, and given a normal map so torchlight
## shades them. Change gear with set_gear() and the look updates immediately.
## Non-human characters use one ready-made sheet (sheet_path) instead.
##
## Sheet layout (from tools/pixelart/characters.py): 8 columns x 48 rows of 48x56 frames for
## humans (wide and tall enough for a weapon held out or raised). For each direction
## (down, up, right; left = right mirrored): idle(4), walk(8), crouch(4), strike(3), kick(4),
## slash(4), thrust(4), smash(4), then grab and throw: grab(4), carry(4), carry_walk(8),
## carry_over(4), carry_over_walk(8), heave(4), held(4), tumble(4).

const HUMAN_DIR := "res://assets/art/chars/human/"
const Assets = preload("res://scripts/Assets.gd")
const COLS := 8
const ROWS := 48
const DIRS := ["down", "up", "right"]
const ANIMS := ["idle", "walk", "crouch", "strike", "kick", "slash", "thrust", "smash",
	"grab", "carry", "carry_walk", "carry_over", "carry_over_walk", "heave", "held", "tumble"]
const NFRAMES := {"idle": 4, "walk": 8, "crouch": 4, "strike": 3, "kick": 4, "slash": 4, "thrust": 4, "smash": 4,
	"grab": 4, "carry": 4, "carry_walk": 8, "carry_over": 4, "carry_over_walk": 8, "heave": 4, "held": 4, "tumble": 4}
## Looping animations play on a clock; the rest follow the action's phase.
const FPS := {"idle": 3.0, "walk": 13.0, "crouch": 7.0, "carry": 3.0, "carry_walk": 10.0, "carry_over": 3.0,
	"carry_over_walk": 11.0, "held": 9.0, "tumble": 10.0}
## Holding a load ("carry": a man in front of you; "carry_over": a thing over your head): pass
## it as the action and animate() picks the walking version while you move.
const CARRIES := ["carry", "carry_over"]
## Each layer keeps only the pixels where it lies in front of the body (see
## tools/pixelart/humans.py), so the order only settles gear against gear. Facing you, the
## cloak comes after the torso and hands: what shows of it is the drape over the shoulders.
const ORDER := {
	"down": ["body", "feet", "torso", "hands", "back", "weapon", "head"],
	"right": ["back", "body", "feet", "torso", "hands", "weapon", "head"],
	"up": ["body", "feet", "torso", "hands", "weapon", "back", "head"],
}
const OUTLINE := Color(0.051, 0.043, 0.078)

## Body layer for humans ("prisoner", or one of the guard faces "guard", "guard_1".."guard_5").
## Ignored when sheet_path is set.
@export var body: String = "prisoner"
## A ready-made sheet for non-humans (the Gaoler, hounds). Leave empty for a layered human.
@export_file("*.png") var sheet_path: String = ""
@export var frame_size: Vector2i = Vector2i(48, 56)
## How far above the node's origin the sprite's centre sits (feet near the origin).
@export var lift: float = 21.0

var gear := {}
## Cloth dyes per layer: slot -> [hue 0..1 (or < 0 to keep the hue), saturation x, value x].
## Only coloured cloth changes: grey metal, leather browns and the outline are left alone.
## A guard's temperament shows in his colours this way (see Temperament.gd).
var dyes := {}
## Built sheets, shared between characters that look the same.
static var _cache := {}
var dir := "down"
var anim := "idle"
## A sheet with its own animations (the Fiore master, tools/pixelart/fiore.py) sets these:
## its rows per direction, their frame counts and clock rates, and which rows are its idle,
## walk and crouch.
var anim_list: Array = ANIMS
var anim_frames: Dictionary = NFRAMES
var anim_fps: Dictionary = FPS
var base_anims: Array = ["idle", "walk", "crouch"]
var _phase := 0.0
var _t := 0.0
var _sprite: Sprite2D
## Frozen in Rimeglass (0..1): an ice shell over the figure (shaders/frozen.gdshader), frost
## motes drifting off it, and the pose held still. See set_frozen().
var frozen := 0.0
var _frost_fx: Node2D
const FROZEN_SHADER := preload("res://shaders/frozen.gdshader")
const FrostArt = preload("res://scripts/FrostArt.gd")

func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.hframes = COLS
	_sprite.vframes = DIRS.size() * anim_list.size()
	anim = base_anims[0]
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.position = Vector2(0, -lift)
	add_child(_sprite)
	rebuild()

## Equip `tier` in `slot` (back, head, torso, hands, feet, weapon). Tier < 0 removes it.
func set_gear(slot: String, tier: int) -> void:
	if tier < 0:
		gear.erase(slot)
	else:
		gear[slot] = tier
	rebuild()

func set_all_gear(new_gear: Dictionary) -> void:
	gear = new_gear.duplicate()
	rebuild()

func rebuild() -> void:
	if _sprite == null:
		return
	var key := sheet_path if sheet_path != "" else body + str(gear) + str(dyes)
	if not _cache.has(key):
		var img: Image = _load_image(sheet_path) if sheet_path != "" else _compose()
		if img == null:
			push_warning("Character art missing (%s): drawing simple shapes instead." % key)
			return
		if sheet_path == "":
			pass   # Human sheets are outlined in _compose(); full sheets come outlined already.
		var ct := CanvasTexture.new()
		ct.diffuse_texture = ImageTexture.create_from_image(img)
		ct.normal_texture = ImageTexture.create_from_image(_normal_map(img))
		_cache[key] = ct
	_sprite.texture = _cache[key]
	_apply_frame()

func _load_image(path: String) -> Image:
	if not Assets.exists(path):
		return null
	return Assets.image(path)

## False if the art couldn't be loaded; the character then falls back to simple shapes.
func is_loaded() -> bool:
	return _sprite != null and _sprite.texture != null

func _compose() -> Image:
	var fw := frame_size.x
	var fh := frame_size.y
	var out := Image.create(COLS * fw, ROWS * fh, false, Image.FORMAT_RGBA8)
	var body_img := _load_image(HUMAN_DIR + "body_%s.png" % body)
	if body_img == null:
		return null
	var layers := {"body": body_img}
	for slot in gear:
		layers[slot] = _load_image(HUMAN_DIR + "%s_%d.png" % [slot, gear[slot]])
		if dyes.has(slot) and layers[slot] != null:
			layers[slot] = _dye(layers[slot], dyes[slot])
	for di in DIRS.size():
		var d: String = DIRS[di]
		var band := Rect2i(0, di * ANIMS.size() * fh, COLS * fw, ANIMS.size() * fh)
		for slot in ORDER[d]:
			var layer: Image = layers.get(slot)
			if layer != null:
				out.blend_rect(layer, band, band.position)
	_outline(out, fw, fh)
	return out

## Recolour the cloth in a layer. d = [hue, saturation x, value x, from, width]:
##   from >= 0   only pixels whose hue is within `width` of `from` (one cloth, not the belt)
##   from = -1   any coloured pixel (near-greys, i.e. metal, are left alone)
##   from = -2   grey cloth too (a hood, a tattered cloak): it takes on a little of the hue
static func _dye(src: Image, d: Array) -> Image:
	var img := src.duplicate() as Image
	var hue: float = d[0]
	var sat: float = d[1]
	var val: float = d[2]
	var from: float = d[3] if d.size() > 3 else -1.0
	var width: float = d[4] if d.size() > 4 else 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.05 or c.v < 0.1:
				continue
			var s0 := c.s
			if from == -2.0:
				s0 = c.s + 0.22
			elif c.s < 0.16:
				continue
			elif from >= 0.0:
				var dh := absf(c.h - from)
				if minf(dh, 1.0 - dh) > width:
					continue
			img.set_pixel(x, y, Color.from_hsv(hue, clampf(s0 * sat, 0.0, 1.0), clampf(c.v * val, 0.0, 1.0), c.a))
	return img

## A selective 1px outline round each frame's silhouette (never across frame edges): each
## edge pixel is a dark shade of the colour it borders, lighter on the lit (top and left)
## side and near-black on the shadow side, as in the baked sheets (tools/pixelart/characters.py).
func _outline(img: Image, fw: int, fh: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var src := img.duplicate()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.0:
				continue
			var acc := Color(0, 0, 0, 0)
			var n := 0
			var lit := 0
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var xx: int = x + o.x
				var yy: int = y + o.y
				if xx < 0 or yy < 0 or xx >= w or yy >= h:
					continue
				if xx / fw != x / fw or yy / fh != y / fh:
					continue
				var c: Color = src.get_pixel(xx, yy)
				if c.a > 0.0:
					acc += c
					n += 1
					lit += 1 if (o.x > 0 or o.y > 0) else -1   # figure to the right/below: our lit side
			if n > 0:
				var avg := acc / float(n)
				var k := 0.42 if lit > 0 else 0.16
				img.set_pixel(x, y, Color(avg.r * k + OUTLINE.r * (1.0 - k), avg.g * k + OUTLINE.g * (1.0 - k), avg.b * k + OUTLINE.b * (1.0 - k), 1.0))

## A simple normal map: rounded at the silhouette edges, with a little relief from brightness.
func _normal_map(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var n := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var height := PackedFloat32Array()
	height.resize(w * h)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			height[y * w + x] = c.a * (0.6 + c.get_luminance() * 0.4)
	for y in h:
		for x in w:
			var a := img.get_pixel(x, y).a
			if a <= 0.0:
				n.set_pixel(x, y, Color(0.5, 0.5, 1.0, 0.0))
				continue
			var hl := height[y * w + maxi(x - 1, 0)]
			var hr := height[y * w + mini(x + 1, w - 1)]
			var hu := height[maxi(y - 1, 0) * w + x]
			var hd := height[mini(y + 1, h - 1) * w + x]
			var v := Vector3(-(hr - hl) * 1.5, (hd - hu) * 1.5, 1.0).normalized()
			n.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5, 1.0))
	return n

## Call every frame: picks direction and animation, and advances the frame.
## `action` is "" or an animation ("strike", "kick", "grab", "heave"...); `phase` (0..1) is how
## far through the action we are, so attacks play in step with the game rather than on a timer.
## Looping actions ("carry", "carry_over", "held", "tumble") ignore phase and play on a clock.
func animate(facing: Vector2, moving: bool, crouching: bool, action: String, phase: float, delta: float) -> void:
	if frozen > 0.0:
		if _frost_fx != null:
			_frost_fx.queue_redraw()
		return   # Frozen solid: the pose holds.
	var new_dir := dir
	if facing.length() > 0.01:
		if absf(facing.x) > absf(facing.y) * 1.1:
			new_dir = "right"
			_sprite.flip_h = facing.x < 0.0
		else:
			new_dir = "down" if facing.y > 0.0 else "up"
			_sprite.flip_h = false
	var new_anim: String = action if action != "" else (base_anims[2] if crouching else (base_anims[1] if moving else base_anims[0]))
	if action in CARRIES and moving:
		new_anim = action + "_walk"
	_phase = clampf(phase, 0.0, 1.0)
	if new_anim != anim or new_dir != dir:
		_t = 0.0
	dir = new_dir
	anim = new_anim
	if not (anim == base_anims[2] and not moving):
		_t += delta
	_apply_frame()

## Frozen solid (k 0..1; 0 = thawed): the ice shell fades in, motes of frost drift off him, and
## while frozen his pose holds (animate() stops changing the frame).
func set_frozen(k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if _sprite == null or k == frozen:
		if k > 0.0 and _frost_fx != null:
			_frost_fx.queue_redraw()
		return
	frozen = k
	if k > 0.0 and not (_sprite.material is ShaderMaterial):
		var m := ShaderMaterial.new()
		m.shader = FROZEN_SHADER
		_sprite.material = m
	if _sprite.material is ShaderMaterial:
		(_sprite.material as ShaderMaterial).set_shader_parameter("frost", k)
		if k == 0.0:
			_sprite.material = null
	if _frost_fx == null:
		_frost_fx = Node2D.new()
		_frost_fx.z_index = 1
		add_child(_frost_fx)
		_frost_fx.draw.connect(_draw_frost)
	_frost_fx.queue_redraw()

func _draw_frost() -> void:
	if frozen > 0.0:
		FrostArt.draw_frost_motes(_frost_fx, Vector2(0, -lift), float(frame_size.x) * 0.4, Time.get_ticks_msec() * 0.001, int(6 * frozen))

func _apply_frame() -> void:
	if _sprite == null or _sprite.texture == null:
		return
	var row := DIRS.find(dir) * anim_list.size() + anim_list.find(anim)
	var n: int = anim_frames[anim]
	var col: int
	if anim_fps.has(anim):
		col = int(_t * float(anim_fps[anim])) % n
	else:
		col = clampi(int(_phase * n), 0, n - 1)
	_sprite.frame = row * COLS + col

func set_tint(c: Color) -> void:
	if _sprite != null:
		_sprite.modulate = c

func set_lying(lying: bool) -> void:
	if _sprite != null:
		_sprite.rotation = PI * 0.5 if lying else 0.0
		_sprite.position = Vector2(0, -lift * (0.2 if lying else 1.0))

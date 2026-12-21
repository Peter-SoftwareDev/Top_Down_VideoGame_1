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
## Built sheets, shared between characters that look the same. Every face, kit and dye makes
## its own (about 8 MB with its normal map), so once there are more than CACHE_MAX, the ones
## nobody on the floor is wearing any more are let go (see _trim_cache).
static var _cache := {}
const CACHE_MAX := 48

## Let go of sheets nobody is using (only the cache holds them), oldest first, until the cache
## is back under CACHE_MAX.
static func _trim_cache() -> void:
	if _cache.size() <= CACHE_MAX:
		return
	for k in _cache.keys():
		if _cache.size() <= CACHE_MAX * 3 / 4:
			break
		var t: Object = _cache[k]
		# (Reading it here adds one: 2 means the cache is the only holder.)
		if t != _stand_in and t.get_reference_count() <= 3 and not _pending.has(k):
			t = null
			if _cache[k].get_reference_count() <= 2:
				_cache.erase(k)
var dir := "down"
var anim := "idle"
var _phase := 0.0
var _t := 0.0
var _sprite: Sprite2D
## Frozen in Frostglass (0..1): an ice shell over the figure (shaders/frozen.gdshader), frost
## motes drifting off it, and the pose held still. See set_frozen().
var frozen := 0.0
var _frost_fx: Node2D
const FROZEN_SHADER := preload("res://shaders/frozen.gdshader")
const FrostArt = preload("res://scripts/FrostArt.gd")

func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.hframes = COLS
	_sprite.vframes = ROWS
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
	if not threaded():
		_build_now()
		return
	# Changes made together (a new guard's look, gear and weapon all land in one frame) are
	# built once, after the frame.
	if not _queued:
		_queued = true
		_build_now.call_deferred()

## In the game, sheets are built off the main thread so a fight never stops for one (playtest:
## pressing Fight froze the game while guards' sheets were built). Headless runs (the tests)
## build them at once, so what they check is there straight away.
static func threaded() -> bool:
	return use_threads and (force_threads or DisplayServer.get_name() != "headless")
static var use_threads := true
static var force_threads := false   # Tests: the background path, headless.
## Sheets being built in the background: key -> the sprites waiting for it.
static var _pending := {}
## The last human sheet built: worn for a moment by anyone whose own is still being built.
static var _stand_in: CanvasTexture
var _queued := false

func _key() -> String:
	return sheet_path if sheet_path != "" else body + str(gear) + str(dyes)

func _build_now() -> void:
	_queued = false
	if _sprite == null or not is_inside_tree():
		return
	var key := _key()
	if _cache.has(key):
		_sprite.texture = _cache[key]
		_apply_frame()
		return
	_trim_cache()
	if sheet_path != "":
		var img := _load_image(sheet_path)
		if img == null:
			push_warning("Character art missing (%s): drawing simple shapes instead." % key)
			return
		_cache[key] = _make_texture(img, _normal_map(img))
		_sprite.texture = _cache[key]
		_apply_frame()
		return
	if not threaded():
		var img2 := _compose()
		if img2 == null:
			push_warning("Character art missing (%s): drawing simple shapes instead." % key)
			return
		_finish(key, img2, _normal_map(img2))
		return
	# In the background: load the layers here (the loader isn't for threads), compose,
	# outline and shade there, and hand the result back to this thread.
	if _sprite.texture == null and _stand_in != null:
		_sprite.texture = _stand_in
		_apply_frame()
	if _pending.has(key):
		_pending[key].append(weakref(self))
		return
	_pending[key] = [weakref(self)]
	var layers := _layer_images()
	if layers.is_empty():
		_pending.erase(key)
		push_warning("Character art missing (%s): drawing simple shapes instead." % key)
		return
	var dye_map := dyes.duplicate(true)
	var task := WorkerThreadPool.add_task(_build_job.bind(key, layers, dye_map, frame_size))
	_tasks[key] = task

## Background tasks by key (each is waited on when its result comes in, which frees it).
static var _tasks := {}

## The background half of a build: images and numbers in, images out. Static and touching no
## node (a guard can be freed while his look is being built).
static func _build_job(key: String, layers: Dictionary, dye_map: Dictionary, fsize: Vector2i) -> void:
	var img := _compose_images(layers, dye_map, fsize)
	var nrm := _normal_map(img)
	_finish_build.call_deferred(key, img, nrm)

## Back on the main thread: cache the sheet and give it to everyone waiting for it.
static func _finish_build(key: String, img: Image, nrm: Image) -> void:
	if _tasks.has(key):
		WorkerThreadPool.wait_for_task_completion(_tasks[key])
		_tasks.erase(key)
	_trim_cache()
	var ct := _make_texture(img, nrm)
	_cache[key] = ct
	_stand_in = ct
	var waiting: Array = _pending.get(key, [])
	_pending.erase(key)
	for w in waiting:
		var cs = w.get_ref()
		if cs != null and is_instance_valid(cs) and cs._sprite != null and cs._key() == key:
			cs._sprite.texture = ct
			cs._apply_frame()

static func _make_texture(img: Image, nrm: Image) -> CanvasTexture:
	var ct := CanvasTexture.new()
	ct.diffuse_texture = ImageTexture.create_from_image(img)
	ct.normal_texture = ImageTexture.create_from_image(nrm)
	return ct

## Built here and now (headless): cache it and wear it.
func _finish(key: String, img: Image, nrm: Image) -> void:
	if _pending.has(key):
		_pending[key].append(weakref(self))
	else:
		_pending[key] = [weakref(self)]
	_finish_build(key, img, nrm)

## Let any builds still running finish (before the game or a scene goes away).
static func wait_all() -> void:
	for k in _tasks.keys():
		WorkerThreadPool.wait_for_task_completion(_tasks[k])
	_tasks.clear()

## Layer and sheet images, read from disk once and shared (they're only ever read: dyeing
## works on a copy).
static var _images := {}
func _load_image(path: String) -> Image:
	if _images.has(path):
		return _images[path]
	var img: Image = Assets.image(path) if Assets.exists(path) else null
	_images[path] = img
	return img

## False if the art couldn't be loaded; the character then falls back to simple shapes.
func is_loaded() -> bool:
	return _sprite != null and _sprite.texture != null

func _compose() -> Image:
	var layers := _layer_images()
	return null if layers.is_empty() else _compose_from(layers, dyes.duplicate(true))

## The body and gear layer images, or {} if the body art is missing.
func _layer_images() -> Dictionary:
	var body_img := _load_image(HUMAN_DIR + "body_%s.png" % body)
	if body_img == null:
		return {}
	var layers := {"body": body_img}
	for slot in gear:
		layers[slot] = _load_image(HUMAN_DIR + "%s_%d.png" % [slot, gear[slot]])
	return layers

## Dye, stack the layers in each facing's order, then outline.
func _compose_from(layers: Dictionary, dye_map: Dictionary) -> Image:
	return _compose_images(layers, dye_map, frame_size)

## The same, static and touching no node: safe off the main thread.
static func _compose_images(layers: Dictionary, dye_map: Dictionary, fsize: Vector2i) -> Image:
	var fw := fsize.x
	var fh := fsize.y
	var lay := layers.duplicate()
	for slot in dye_map:
		if lay.get(slot) != null:
			lay[slot] = _dye(lay[slot], dye_map[slot])
	var out := Image.create(COLS * fw, ROWS * fh, false, Image.FORMAT_RGBA8)
	for di in DIRS.size():
		var d: String = DIRS[di]
		var band := Rect2i(0, di * ANIMS.size() * fh, COLS * fw, ANIMS.size() * fh)
		for slot in ORDER[d]:
			var layer: Image = lay.get(slot)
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

## A selective 1px outline round the silhouette: each edge pixel a dark shade of the colour it
## borders, lighter on the lit side (top and left) and darker on the shadow side, as in the
## baked sheets (tools/pixelart/characters.py). Built from the engine's own image operations
## (darker copies of the figure stamped one pixel to each side under it, the figure on top):
## doing it pixel by pixel in script took over a second a guard, and froze the game as a run
## began (playtest). `fw`, `fh` are kept for callers; the frames leave a margin round each figure.
static func _outline(img: Image, _fw: int, _fh: int) -> void:
	var size := img.get_size()
	var rect := Rect2i(Vector2i.ZERO, size)
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for spec in [[0.16, Vector2i(1, 0)], [0.16, Vector2i(0, 1)], [0.42, Vector2i(-1, 0)], [0.42, Vector2i(0, -1)]]:
		var dark := img.duplicate() as Image
		dark.adjust_bcs(float(spec[0]), 1.0, 1.0)
		out.blend_rect(dark, rect, spec[1])
	out.blend_rect(img, rect, Vector2i.ZERO)
	img.copy_from(out)

## A simple normal map: rounded at the silhouette edges, with a little relief from brightness.
## Worked on the raw bytes (much faster than a pixel at a time).
static func _normal_map(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var src := img.duplicate() as Image
	if src.get_format() != Image.FORMAT_RGBA8:
		src.convert(Image.FORMAT_RGBA8)
	var d := src.get_data()
	var height := PackedFloat32Array()
	height.resize(w * h)
	for i in w * h:
		var o := i * 4
		var al := d[o + 3]
		if al == 0:
			continue
		var lum := (0.2126 * d[o] + 0.7152 * d[o + 1] + 0.0722 * d[o + 2]) / 255.0
		height[i] = al / 255.0 * (0.6 + lum * 0.4)
	var n := PackedByteArray()
	n.resize(w * h * 4)
	for y in h:
		var row := y * w
		var up := maxi(y - 1, 0) * w
		var dn := mini(y + 1, h - 1) * w
		for x in w:
			var i := row + x
			var o := i * 4
			if d[o + 3] == 0:
				n[o] = 128
				n[o + 1] = 128
				n[o + 2] = 255
				continue
			var dx := -(height[row + mini(x + 1, w - 1)] - height[row + maxi(x - 1, 0)]) * 1.5
			var dy := (height[dn + x] - height[up + x]) * 1.5
			var inv := 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			n[o] = int((dx * inv * 0.5 + 0.5) * 255.0)
			n[o + 1] = int((dy * inv * 0.5 + 0.5) * 255.0)
			n[o + 2] = int((inv * 0.5 + 0.5) * 255.0)
			n[o + 3] = 255
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, n)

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
	var new_anim := action if action != "" else ("crouch" if crouching else ("walk" if moving else "idle"))
	if action in CARRIES and moving:
		new_anim = action + "_walk"
	_phase = clampf(phase, 0.0, 1.0)
	if new_anim != anim or new_dir != dir:
		_t = 0.0
	dir = new_dir
	anim = new_anim
	if not (anim == "crouch" and not moving):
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
	var row := DIRS.find(dir) * ANIMS.size() + ANIMS.find(anim)
	var n: int = NFRAMES[anim]
	var col: int
	if FPS.has(anim):
		col = int(_t * float(FPS[anim])) % n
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

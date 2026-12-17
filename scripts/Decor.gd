@tool
extends Node2D
## A piece of set dressing: a rug, a tapestry, a straw bed, an armour stand, a table's cups.
##
## The art and how each kind sits in the world come from assets/art/decor/ (written by
## tools/pixelart/decor.py): "floor" kinds lie flat and centred on the node; "stand" kinds stand
## with their bottom edge on the node; "wall" kinds hang on a wall's face, bottom edge on the
## node. Some have a low solid base (you walk round them, guards see over them) and candles and
## lanterns give off a little light. Those lights can be kicked (every flame you can see can):
## candles are knocked flat and snuffed, a candelabra or a lantern post goes over and spills
## its flame (it lights straw and oil there). They're set back between waves (rearm).

const L = preload("res://scripts/Layers.gd")
const Assets = preload("res://scripts/Assets.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Fx = preload("res://scripts/Fx.gd")
const DIR := "res://assets/art/decor/"

@export var kind: String = "barrel":
	set(value):
		kind = value
		queue_redraw()
## Mirror it left to right, so a room's repeats don't all match.
@export var flip: bool = false:
	set(value):
		flip = value
		queue_redraw()

static var _meta: Dictionary = {}
static var _tex: Dictionary = {}

var light: PointLight2D
var _t := 0.0
## Kicked over (a light): snuffed and lying down until the next wave.
var knocked := false
## Used by the player's kick (see Player._in_arc).
var radius := 12.0

static func meta() -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open(DIR + "decor.json", FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_meta = parsed
	return _meta

static func texture_for(k: String) -> Texture2D:
	if not _tex.has(k):
		var ct := CanvasTexture.new()
		ct.diffuse_texture = Assets.texture(DIR + k + ".png")
		if Assets.exists(DIR + k + "_n.png"):
			ct.normal_texture = Assets.texture(DIR + k + "_n.png")
		ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_tex[k] = ct
	return _tex[k]

func info() -> Dictionary:
	var m: Dictionary = meta()
	return m.get(kind, {})

## The floor area it covers (fire spreads into it if it's fuel).
func footprint() -> Rect2:
	var s := _size()
	if info().get("anchor", "stand") == "floor":
		return Rect2(global_position - s * 0.5, s)
	return Rect2(global_position - Vector2(s.x * 0.5, minf(s.y, 30.0)), Vector2(s.x, minf(s.y, 30.0)))

## Scorch it once the fire has been through.
func scorch() -> void:
	modulate = Color(0.45, 0.4, 0.38)

func _ready() -> void:
	add_to_group("decor")
	var d := info()
	if d.get("fuel", false):
		add_to_group("decor_fuel")
	# Drawn in tree order with the floor and props (rugs sit in a node just after the floor),
	# under the people.
	z_index = 0
	if Engine.is_editor_hint():
		return
	var solid: Variant = d.get("solid", null)
	if solid is Array and (solid as Array).size() == 2:
		var body := StaticBody2D.new()
		body.collision_layer = L.LOW_WALL
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(float(solid[0]), float(solid[1]))
		cs.shape = rect
		cs.position = Vector2(0, -rect.size.y * 0.5)
		body.add_child(cs)
		add_child(body)
	var lr: Variant = d.get("light", null)
	if lr != null and float(lr) > 0.0:
		light = PointLight2D.new()
		light.texture = Fx.radial_texture()
		light.texture_scale = float(lr) / 128.0
		light.color = Color(1.0, 0.72, 0.42)
		light.energy = 0.8
		light.height = 20.0
		light.position = Vector2(0, -_size().y * 0.7)
		add_child(light)
		add_to_group("kickable")
		set_process(true)
	else:
		set_process(false)

func _process(delta: float) -> void:
	_t += delta
	if light != null:
		light.energy = 0.75 + 0.08 * sin(_t * 9.0) + 0.05 * sin(_t * 23.0)

## Kicked: a light goes over. Returns true if anything happened.
func kicked(dir: Vector2, _by: Node = null) -> bool:
	if light == null or knocked:
		return false
	knocked = true
	light.enabled = false
	var side := 1.0 if dir.x >= 0.0 else -1.0
	var tall := _size().y > 24.0
	if tall:
		rotation = side * 1.35   # Over it goes, the way you kicked.
	Sfx.play(self, "brazier_crash" if tall else "douse", Vector2.INF, -8.0 if tall else -4.0, 1.4)
	Fx.popup(self, global_position + Vector2(0, -26), "CRASH!" if tall else "snuffed", Color(1.0, 0.7, 0.35) if tall else Color(0.75, 0.72, 0.7))
	var field := get_tree().get_first_node_in_group("fire_field")
	if field != null and tall:
		field.ignite_area(global_position + Vector2(side * _size().y * 0.8, 0), 20.0, field.FUEL.spark)
	queue_redraw()
	return true

## Stood back up and relit between waves.
func rearm() -> void:
	if light == null:
		return
	knocked = false
	rotation = 0.0
	light.enabled = true
	queue_redraw()

func _size() -> Vector2:
	var s: Variant = info().get("size", [16, 16])
	return Vector2(float(s[0]), float(s[1]))

func _draw() -> void:
	var d := info()
	if d.is_empty():
		if Engine.is_editor_hint():
			draw_rect(Rect2(-8, -8, 16, 16), Color(1, 0, 1, 0.5))
		return
	var s := _size()
	var origin := -s * 0.5 if d.get("anchor", "stand") == "floor" else Vector2(-s.x * 0.5, -s.y)
	var rect := Rect2(origin, s)
	if d.get("anchor", "stand") == "stand":
		# A soft contact shadow so things sit on the floor rather than float over it.
		var sh := PackedVector2Array()
		for i in 16:
			var a := TAU * i / 16.0
			sh.append(Vector2(cos(a) * s.x * 0.5, sin(a) * minf(4.0, s.x * 0.18) - 1.0))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.28))
	# Mirrored round the node's own x, so a flipped piece stands exactly where it would unflipped
	# (a rect with a negative width is drawn a whole width to the side, not mirrored in place).
	if flip:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1, 1))
	draw_texture_rect(texture_for(kind), rect, false, Color(0.55, 0.5, 0.48) if knocked else Color.WHITE)
	if flip:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

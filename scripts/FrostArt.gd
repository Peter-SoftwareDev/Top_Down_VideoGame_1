extends RefCounted
## How Frostglass ice looks (art: tools/pixelart/frost.py). Static helpers the frost mechanics
## call from their own _draw():
##
##   FrostArt.draw_patch(ci, centre, radius, "floor" or "water", thaw, seed)
##       a sheet of ice: an irregular round patch tiled with the ice texture in world space,
##       a frosty rim and a moving glint. thaw (0..1) is the warning before it breaks: the
##       cracks spread over it, it darkens and turns glassy, and the rim breaks up.
##   FrostArt.draw_hole(ci, centre, radius, water, seed)
##       a hole melted through the ice (by fire or steam): water (or wet floor) showing through
##       a ragged, broken edge, with a darker ring of meltwater round it.
##   FrostArt.draw_frost_motes(ci, centre, radius, t)
##       a few drifting motes of frost (round a frozen man, or over fresh ice).
##
## The caller's CanvasItem needs texture_repeat enabled (draw_patch turns it on the first time).

const Assets = preload("res://scripts/Assets.gd")
const DIR := "res://assets/art/fx/"
const TILE := 64.0
## The pale blue-white of frost: the rim, motes and glints. Never the Rift's teal.
const RIM := Color(0.93, 0.97, 1.0)
const DEEP := Color(0.42, 0.52, 0.64)

static var _tex := {}

static func texture(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = Assets.texture(DIR + name + ".png") if Assets.exists(DIR + name + ".png") else null
	return _tex[name]

## The outline of a patch: a circle roughened by a few lobes, the same every frame for a seed.
static func outline(centre: Vector2, radius: float, seed: int, n: int = 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var ph := float(seed % 97) * 0.37
	for i in n:
		var a := TAU * i / n
		var r := radius * (1.0 + 0.09 * sin(a * 3.0 + ph) + 0.05 * sin(a * 7.0 + ph * 2.3))
		pts.append(centre + Vector2.from_angle(a) * r)
	return pts

static func draw_patch(ci: CanvasItem, centre: Vector2, radius: float, kind: String = "floor", thaw: float = 0.0, seed: int = 0) -> void:
	if ci.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
		ci.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	thaw = clampf(thaw, 0.0, 1.0)
	var pts := outline(centre, radius, seed)
	var uvs := PackedVector2Array()
	var origin := (ci as Node2D).global_position if ci is Node2D else Vector2.ZERO
	for p in pts:
		uvs.append((p + origin) / TILE)   # World-space, so neighbouring patches line up.
	var tex := texture("ice_water" if kind == "water" else "ice_floor")
	# Thawing: darker and wetter, a little see-through.
	var tint := Color(1, 1, 1, 0.92).lerp(Color(0.68, 0.76, 0.86, 0.8), thaw)
	if tex != null:
		ci.draw_polygon(pts, PackedColorArray([tint]), uvs, tex)
		var cracks := texture("ice_thaw")
		if cracks != null and thaw > 0.0:
			ci.draw_polygon(pts, PackedColorArray([Color(1, 1, 1, minf(thaw * 1.4, 1.0))]), uvs, cracks)
	else:
		ci.draw_colored_polygon(pts, Color(0.78, 0.86, 0.94, 0.85).lerp(DEEP, thaw * 0.5))
	# The rim: a soft halo of hoarfrost and a bright edge, breaking up as it thaws.
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, Color(RIM.r, RIM.g, RIM.b, 0.22 * (1.0 - thaw)), 5.0)
	for i in pts.size():
		var keep := fposmod(sin(float(i * 12 + seed) * 1.7) * 0.5 + 0.5, 1.0) > thaw * 0.9
		if keep:
			ci.draw_line(pts[i], pts[(i + 1) % pts.size()], Color(RIM.r, RIM.g, RIM.b, 0.85 - 0.4 * thaw), 1.5)
	# A glint sliding across the ice (gone once it's wet).
	if thaw < 0.6:
		var t := Time.get_ticks_msec() * 0.001 + seed
		var g := centre + Vector2(cos(t * 0.7) * radius * 0.5, sin(t * 0.45) * radius * 0.3)
		var a := (0.5 + 0.5 * sin(t * 3.1)) * (1.0 - thaw / 0.6)
		ci.draw_line(g - Vector2(3, 0), g + Vector2(3, 0), Color(1, 1, 1, 0.8 * a), 1.0)
		ci.draw_line(g - Vector2(0, 3), g + Vector2(0, 3), Color(1, 1, 1, 0.8 * a), 1.0)

static func draw_frost_motes(ci: CanvasItem, centre: Vector2, radius: float, t: float, count: int = 6) -> void:
	for i in count:
		var ph := float(i) * 2.399
		var life := fposmod(t * 0.6 + ph * 0.31, 1.0)
		var p := centre + Vector2(cos(ph) * radius * 0.7, sin(ph) * radius * 0.35) + Vector2(sin(t * 2.0 + ph) * 2.0, -life * 14.0)
		ci.draw_rect(Rect2(p.round(), Vector2.ONE * (2.0 if i % 3 == 0 else 1.0)), Color(RIM.r, RIM.g, RIM.b, 0.9 * (1.0 - life)))

static func draw_hole(ci: CanvasItem, centre: Vector2, radius: float, water: bool = true, seed: int = 0) -> void:
	# The broken edge: much rougher than a patch's rim (ice snaps, it doesn't curve).
	var n := 18
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var jag := 0.78 + 0.22 * fposmod(sin(float(i * 37 + seed) * 12.9898) * 43758.5453, 1.0)
		pts.append(centre + Vector2.from_angle(a) * radius * jag)
	# Meltwater soaking the ice round it.
	ci.draw_circle(centre, radius * 1.22, Color(DEEP.r, DEEP.g, DEEP.b, 0.35))
	# What shows through: dark water with a slow ripple, or bare wet floor.
	if water:
		ci.draw_colored_polygon(pts, Color(0.07, 0.14, 0.2, 0.92))
		var t := Time.get_ticks_msec() * 0.001 + seed
		var k := fposmod(t * 0.5, 1.0)
		ci.draw_arc(centre, radius * (0.2 + 0.5 * k), 0.0, TAU, 20, Color(0.5, 0.65, 0.78, 0.35 * (1.0 - k)), 1.0)
	else:
		ci.draw_colored_polygon(pts, Color(0.08, 0.07, 0.08, 0.55))
	# The broken lip: a bright edge of ice, with a splinter or two lying in the hole.
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, Color(RIM.r, RIM.g, RIM.b, 0.85), 1.5)
	for i in range(0, n, 6):
		var a := TAU * (i + 0.5) / n
		var p := centre + Vector2.from_angle(a) * radius * 0.55
		var d := Vector2.from_angle(a + 1.3) * 2.5
		ci.draw_colored_polygon(PackedVector2Array([p - d, p + d.orthogonal() * 0.5, p + d]), Color(0.8, 0.88, 0.95, 0.8))

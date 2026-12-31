extends Area2D
## Something you threw (Player.gd, grab and throw): a crate, a dead man's blade or a Rift stone.
## It flies straight along your aim until it hits someone or something, or runs out of range.
##   crate  crashes into him (a wound, a big knock, footing) and splinters
##   blade  cuts (two wounds) and lands on the floor, to be picked up again
##   rift   calls down Rift lightning where it lands (Lightning.gd): mind your own feet

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const Lightning = preload("res://scripts/Lightning.gd")
const Grabbable = preload("res://scripts/Grabbable.gd")
const Assets = preload("res://scripts/Assets.gd")

const SPEED := 640.0
const RANGE := 380.0
const STATS := {
	"crate": {"dmg": 1, "knock": 460.0, "foot": 2.0, "stun": 0.5, "cause": "crush", "r": 12.0},
	"blade": {"dmg": 2, "knock": 200.0, "foot": 1.0, "stun": 0.0, "cause": "blade", "r": 6.0},
	"rift": {"dmg": 0, "knock": 120.0, "foot": 1.0, "stun": 0.0, "cause": "shock", "r": 7.0},
}

var kind := "crate"
var look := ""   # Which sprite (a sergeant's sword, glass): see draw_thing.
var dir := Vector2.RIGHT
## Run through (Relics.gd): it goes on through every man it hits, until a wall or its range.
var through := false
var travelled := 0.0
var done := false
var spin := 0.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = L.PROJECTILE_MASK | L.TORCH   # Over crates and tables, into men.
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = float(STATS[kind].r)
	cs.shape = c
	add_child(cs)
	z_index = 6
	body_entered.connect(_on_body_entered)
	area_entered.connect(func(a: Area2D) -> void:
		if not done and a.get_parent().has_method("shot"):
			a.get_parent().shot(self)   # A Rift coil: set it off.
			_land(global_position - dir * 10.0))

func _physics_process(delta: float) -> void:
	if done:
		return
	position += dir * SPEED * delta
	travelled += SPEED * delta
	spin += delta * (14.0 if kind == "blade" else 5.0)
	queue_redraw()
	if travelled >= RANGE:
		_land(global_position)

func _on_body_entered(body: Node) -> void:
	if done or body.is_in_group("player"):
		return
	if body.is_in_group("enemy"):
		if body.is_dying():
			return
		var st: Dictionary = STATS[kind]
		if int(st.dmg) > 0:
			body.take_damage(int(st.dmg), String(st.cause), false)
		if not body.is_dying():
			body.apply_knockback(dir * float(st.knock), float(st.stun))
			if body.has_method("unsettle"):
				body.unsettle(float(st.foot), dir)
			if body.has_method("flinch"):
				body.flinch(dir, 8.0)
		Sfx.play(body, "hit_blunt" if kind != "blade" else "hit_flesh")
		Fx.sparks(body, body.global_position + Vector2(0, -12), dir, "blunt" if kind == "crate" else "steel")
		Fx.hitstop(self, 0.07, 0.05)
		if not through:
			_land(global_position)
	elif body.has_method("apply_knockback"):
		body.apply_knockback(dir * 300.0, 0.0)   # Another crate: knocked aside.
		_land(global_position - dir * 8.0)
	else:
		_land(global_position - dir * 10.0)   # A wall.

## It comes down: a crate splinters, a blade lands to be picked up again, a Rift stone strikes.
func _land(at: Vector2) -> void:
	if done:
		return
	done = true
	match kind:
		"crate":
			Sfx.play(self, "crate_break")
			Fx.ring(self, at, 26.0, Color(0.75, 0.55, 0.35, 0.9))
			Fx.sparks(self, at, dir, "blunt")
		"blade":
			if Fx.hazard_at(self, at) == "":
				var g := Grabbable.new()
				g.kind = "blade"
				g.look = look
				g.position = at
				get_parent().add_child.call_deferred(g)
				Sfx.play(self, "clang", at, -8.0, 1.4)
			else:
				Sfx.play(self, "splash_small", at, -6.0)
		"rift":
			Lightning.strike.call_deferred(self, at)
	queue_free.call_deferred()

func _draw() -> void:
	draw_thing(self, kind, Vector2.ZERO, spin, 1.0, look)

## How each thing looks, on the floor, carried over your head, or in the air. The art is in
## assets/art/items/ (tools/pixelart/items.py): one strip of frames per thing, the frame picked
## by `angle` (the crate tumbles through 8, the blade turns through 16; the Rift stone pulses).
## Falls back to simple shapes if the art is missing.
const ITEM_DIR := "res://assets/art/items/"
const SHEETS := {"crate": [32, 8], "blade": [24, 16], "blade_sergeant": [24, 16], "blade_glass": [24, 16], "rift": [16, 4], "frostglass": [16, 8]}
static var _tex := {}

static func _sheet(what: String) -> Texture2D:
	if not _tex.has(what):
		var t: Texture2D = null
		if Assets.exists(ITEM_DIR + what + ".png"):
			var ct := CanvasTexture.new()
			ct.diffuse_texture = Assets.texture(ITEM_DIR + what + ".png")
			if Assets.exists(ITEM_DIR + what + "_n.png"):
				ct.normal_texture = Assets.texture(ITEM_DIR + what + "_n.png")
			ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			t = ct
		_tex[what] = t
	return _tex[what]

## Which frame of `what` shows at `angle` (radians).
static func frame_for(what: String, angle: float) -> int:
	var n: int = SHEETS[what][1]
	if what == "rift":
		return int(Time.get_ticks_msec() / 130) % n
	return posmod(roundi(angle / TAU * n), n)

## `look` picks another sprite for the same kind of thing: "blade_sergeant"
## or "blade_glass" for a blade (the one the guard carried; see Enemy.DROP_LOOKS).
static func draw_thing(ci: CanvasItem, what: String, at: Vector2, angle: float = 0.0, alpha: float = 1.0, look: String = "") -> void:
	if what == "rift":
		# Its light, under the stone.
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.012)
		ci.draw_circle(at, 10.0, Color(0.56, 0.88, 0.78, 0.18 * pulse * alpha))
		ci.draw_circle(at, 6.0, Color(0.6, 0.95, 0.85, 0.22 * pulse * alpha))
	var sheet := look if SHEETS.has(look) else what
	var tex := _sheet(sheet) if SHEETS.has(sheet) else null
	if tex != null:
		var size: int = SHEETS[sheet][0]
		var src := Rect2(frame_for(sheet, angle) * size, 0, size, size)
		var half := Vector2(size, size) * 0.5
		ci.draw_texture_rect_region(tex, Rect2((at - half).round(), Vector2(size, size)), src, Color(1, 1, 1, alpha))
		return
	ci.draw_set_transform(at, angle, Vector2.ONE)
	match what:
		"crate":
			var r := Rect2(Vector2(-11, -11), Vector2(22, 22))
			ci.draw_rect(r, Color(0.48, 0.34, 0.2, alpha))
			ci.draw_rect(r, Color(0.3, 0.2, 0.12, alpha), false, 2.0)
		"blade":
			ci.draw_line(Vector2(-3, 0), Vector2(12, 0), Color(0.82, 0.85, 0.9, alpha), 2.0)
			ci.draw_line(Vector2(-9, 0), Vector2(-4, 0), Color(0.4, 0.28, 0.16, alpha), 2.5)
		"rift":
			ci.draw_colored_polygon(PackedVector2Array([Vector2(0, -7), Vector2(5, 0), Vector2(0, 7), Vector2(-5, 0)]), Color(0.3, 0.55, 0.5, alpha))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

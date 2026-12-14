extends "res://scripts/Enemy.gd"
## RIFT-TOUCHED: a guard who went too close to the Rift and came back full of it. Shards of
## Rift-glass grow out of his shoulders and he hums.
##
## Lightning can't hurt him: it OVERCHARGES him (faster, harder-hitting) instead. His blows
## shock you stiff. And when he dies the charge goes out of him all at once: a Rift-lightning
## strike where he falls, with all its arcs. Kill him on iron, in water, or in a crowd of
## armoured guards, and he takes them with him (shock kills score x2).

const Lightning = preload("res://scripts/Lightning.gd")
const OVERCHARGE_TIME := 4.0

var overcharge := 0.0
var _glow: PointLight2D
var _base_chase := 0.0

func _ready() -> void:
	pay_weight = 1.6
	radius = 13.0
	walk_speed = 70.0
	chase_speed = 112.0
	conductive = true
	max_health = 3
	tell_color = Color(0.56, 0.88, 0.78)   # His lunge carries a shock.
	super._ready()
	_base_chase = chase_speed
	_glow = PointLight2D.new()
	_glow.texture = Fx.radial_texture()
	_glow.texture_scale = 0.8
	_glow.color = Color(0.56, 0.88, 0.78)
	_glow.energy = 0.6
	_glow.position = Vector2(0, -14)
	add_child(_glow)

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.sheet_path = "res://assets/art/chars/rift_touched.png"
	return s

func start_hunting() -> void:
	super.start_hunting()
	_base_chase = chase_speed

## Lightning feeds him.
func shock(_stun: float, _dmg: int = 1) -> void:
	if state == State.DYING:
		return
	if overcharge <= 0.0:
		Fx.popup(self, global_position + Vector2(0, -_sprite_height() - 8), "OVERCHARGED", Color(0.56, 0.88, 0.78))
		Sfx.play(self, "overcharge")
	overcharge = OVERCHARGE_TIME
	shock_flash = 0.4

func _physics_process(delta: float) -> void:
	if overcharge > 0.0:
		overcharge -= delta
	chase_speed = _base_chase * (1.4 if overcharge > 0.0 else 1.0)
	if _glow != null:
		_glow.energy = (1.2 if overcharge > 0.0 else 0.55) + sin(Time.get_ticks_msec() * 0.02) * 0.1
	super._physics_process(delta)

func _try_land_lunge() -> void:
	var was := lunge_landed
	super._try_land_lunge()
	if lunge_landed and not was and _player_alive() and global_position.distance_to(player.global_position) < radius + 30.0:
		player.shock(1 if overcharge > 0.0 else 0)

func _die(cause: String) -> void:
	super._die(cause)
	if _glow != null:
		_glow.enabled = false
	# The charge goes out of him: a strike where he falls.
	Fx.popup(self, global_position + Vector2(0, -50), "DISCHARGE!", Color(0.56, 0.88, 0.78))
	Lightning.strike(self, global_position)

## He leaves a Rift stone, still charged: pick it up and throw it for a strike of your own.
func _drop_spoils() -> void:
	if not hunting or Fx.hazard_at(self, global_position) != "":
		return
	var g := Grabbable.new()
	g.kind = "rift"
	g.position = global_position + Vector2(0, 6)
	get_parent().add_child(g)

func _draw_overlay_extra(o: Node2D) -> void:
	if state == State.DYING:
		return
	# A constant faint crackle; a lot more when overcharged.
	var n := 3 if overcharge > 0.0 else (1 if randf() < 0.3 else 0)
	for k in n:
		var a := randf() * TAU
		var p0 := Vector2(0, -16) + Vector2.from_angle(a) * 6.0
		var p1 := p0 + Vector2.from_angle(a + randf_range(-0.9, 0.9)) * 9.0
		var p2 := p1 + Vector2.from_angle(a + randf_range(-0.9, 0.9)) * 7.0
		o.draw_polyline(PackedVector2Array([p0, p1, p2]), Color(0.56, 0.88, 0.78, 0.9), 1.2)

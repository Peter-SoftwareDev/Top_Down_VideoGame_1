extends Area2D
## A piece of gear lying on the floor. Stand on it and press F (interact) to put it on;
## walking over it does nothing, so you never change clothes by accident. Whatever you
## were wearing in that slot is set down beside you, so you can always swap back.
##
## It shows what it is in pictures: the slot's icon, a shield mark for each point of armour it
## soaks, and a weight if it's heavy. A piece knocked off you (Player._knock_off) flies off,
## lands, and glows orange: yours, grab it back. If it lands in a pit or the water, it's gone.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const PickupMarker = preload("res://scripts/fx/PickupMarker.gd")
const Icons = preload("res://scripts/Icons.gd")

@export_enum("back", "head", "torso", "hands", "feet") var slot: String = "head"
@export var tier: int = 1

const TIER_COLORS := [Color(0.6, 0.6, 0.62), Color(0.62, 0.5, 0.38), Color(0.7, 0.28, 0.25), Color(0.85, 0.65, 0.3)]
## How close you must stand to pick it up.
const REACH := 26.0

var _t := 0.0
## Knocked off the player: theirs, to grab back (it comes back on its own when the wave's cleared).
var shed := false
## Flying through the air after being knocked off: the rest of the flight, and how long it lasts.
var _fly := Vector2.ZERO
var _air := 0.0
const AIR_TIME := 0.35

## Knocked off: fly `by` (from where it is) and land.
func toss(by: Vector2) -> void:
	_fly = by / AIR_TIME
	_air = AIR_TIME

func _ready() -> void:
	collision_layer = 0
	collision_mask = L.PLAYER
	monitorable = false
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = REACH
	cs.shape = c
	add_child(cs)
	z_index = 0   # Above the floor (which draws at 0, first), below characters.
	add_to_group("pickup")
	add_to_group("gear_pickup")
	_add_marker.call_deferred()

var kind: String:
	get: return "gear"

func _add_marker() -> void:
	if not is_inside_tree():
		return   # Cleared away before it was ever shown (a new floor).
	var m := PickupMarker.new()
	m.target = self
	m.kind = "gear"
	var layer := get_tree().get_first_node_in_group("fx_layer")
	(layer if layer != null else get_parent()).add_child(m)
	m.global_position = global_position

func _physics_process(delta: float) -> void:
	_t += delta
	if _air > 0.0:
		var step := minf(delta, _air)
		var to := global_position + _fly * step
		# It clatters off walls rather than flying through them.
		var q := PhysicsRayQueryParameters2D.create(global_position, to, L.WORLD | L.LOW_WALL)
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			to = hit.position + hit.normal * 6.0
			_fly = _fly.bounce(hit.normal) * 0.4
		global_position = to
		_air -= step
		if _air <= 0.0:
			_land()
	queue_redraw()

## Down on the floor, or into a pit or the water, and gone.
func _land() -> void:
	Sfx.play(self, "clang", Vector2.INF, -6.0, 1.3)
	if Fx.hazard_at(self, global_position) != "" or Fx.inside_hazard_rim(self, global_position) != "":
		Sfx.play(self, "splash_small", Vector2.INF, -4.0)
		Fx.ring(self, global_position, 16.0, Color(0.7, 0.8, 1.0, 0.8))
		var p := get_tree().get_first_node_in_group("player")
		if p != null and p.has_method("lose_shed"):
			p.lose_shed(self)
		queue_free()

func item_name() -> String:
	var names: Dictionary = (load("res://scripts/Player.gd") as GDScript).GEAR_NAMES
	return names[slot][tier]

## Put it on `player`. The piece it replaces lands a short way off, to the side.
func take(player: Node) -> void:
	var old: int = player.equip(slot, tier)
	Fx.popup(player, player.global_position + Vector2(0, -44), "+ " + item_name(), Color(0.75, 0.95, 0.85))
	Sfx.play(player, "gear")
	if old >= 0 and not (slot == "hands" and old == 0):   # Broken shackles are just thrown away.
		var drop: Area2D = (load("res://scripts/GearPickup.gd") as GDScript).new()
		drop.slot = slot
		drop.tier = old
		var side: Vector2 = player.aim.orthogonal() if "aim" in player else Vector2.RIGHT
		drop.position = player.global_position - side * 34.0 + Vector2(0, 6)
		get_parent().add_child.call_deferred(drop)
	queue_free()

func _draw() -> void:
	var c: Color = TIER_COLORS[clampi(tier, 0, 3)]
	var lift := Vector2(0, -sin((1.0 - _air / AIR_TIME) * PI) * 22.0) if _air > 0.0 else Vector2.ZERO
	if _air > 0.0:
		draw_circle(Vector2.ZERO, 7.0, Color(0, 0, 0, 0.3))   # Its shadow on the floor.
	var glow := 0.35 + sin(_t * (6.0 if shed else 3.0)) * 0.15
	var ring := Color(1.0, 0.6, 0.25, glow + 0.25) if shed else Color(0.7, 1.0, 0.85, glow)
	draw_arc(lift, 15.0, 0.0, TAU, 24, ring, 2.0 if shed else 1.5)
	# The piece, as its slot's picture, in its metal's colour.
	Icons.draw(self, slot, lift, 1.0, c.lightened(0.35))
	# A shield mark for each point of armour it soaks, and a weight if it's heavy.
	var Player: GDScript = load("res://scripts/Player.gd")
	var pts: int = Player.piece_armour(slot, tier)
	var heavy: bool = Player.piece_heavy(slot, tier)
	var w := pts * 9.0 + (10.0 if heavy else 0.0)
	var x := -w * 0.5 + 4.0
	for i in pts:
		Icons.draw(self, "shield", lift + Vector2(x, 17.0), 0.45)
		x += 9.0
	if heavy:
		var b := lift + Vector2(x + 1.0, 17.0)
		draw_colored_polygon(PackedVector2Array([b + Vector2(-4, -1), b + Vector2(4, -1), b + Vector2(5, 4), b + Vector2(-5, 4)]), Color(0.55, 0.55, 0.6))
		draw_arc(b + Vector2(0, -2), 2.0, PI, TAU, 8, Color(0.55, 0.55, 0.6), 1.2)

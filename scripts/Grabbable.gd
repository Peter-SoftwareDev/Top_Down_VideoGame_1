extends Node2D
## Something lying on the floor to pick up and throw (grab: Q / middle mouse / pad B; see
## Player.gd): a dead guard's blade, or the Rift stone a Rift-touched leaves behind. Crates on
## the floor, and men off their feet, can be grabbed too. Things left lying fade after a while.

const LIFE := 30.0
const MAX_BLADES := 6

var kind := "blade"
## Which sprite it lies as (Thrown.SHEETS): a sergeant's sword, a shard of glass. "" = the kind's own.
var look := ""
var life := LIFE
var _angle := 0.0

func _ready() -> void:
	add_to_group("grabbable")
	z_index = 1
	_angle = randf() * TAU if kind == "blade" else 0.0

func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	# Contact shadow, then the thing itself, fading in its last few seconds.
	var a := clampf(life / 4.0, 0.0, 1.0)
	draw_set_transform(Vector2(0, 3), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, 9.0, Color(0, 0, 0, 0.3 * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	load("res://scripts/Thrown.gd").draw_thing(self, kind, Vector2.ZERO, _angle, a, look)

## How many blades are lying about (a cap, so the floor doesn't fill with them).
static func blades_lying(tree: SceneTree) -> int:
	var n := 0
	for g in tree.get_nodes_in_group("grabbable"):
		if g.kind == "blade":
			n += 1
	return n

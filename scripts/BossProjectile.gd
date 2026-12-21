extends Node2D
## Something a boss throws: the Gaolwarden's lasso and manacles, the Sluice Mother's harpoon,
## the Pit Master's cleavers. It flies straight, over low cover, and stops at walls. It catches the
## player unless they're mid-dodge. A tethered one (lasso, harpoon) trails a chain or rope
## back to the thrower's hand.
## When it lands, `on_hit(player)` or `on_miss(where)` is called and it's gone.

const L = preload("res://scripts/Layers.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")

var kind := "lasso"
var boss: Node2D
var dir := Vector2.RIGHT
var speed := 700.0
var reach := 400.0
var hit_radius := 18.0
var tethered := false
var on_hit: Callable
var on_miss: Callable
var _travel := 0.0
var _done := false
var _t := 0.0

func _ready() -> void:
	z_index = 2
	if kind == "cleaver":
		hit_radius = 14.0

func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if boss == null or not is_instance_valid(boss) or boss.is_dying() or (boss.move == "" and tethered):
		queue_free()   # The thrower was knocked out of it: the line goes slack.
		return
	var step := dir * speed * delta
	var to := global_position + step
	var space := get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(global_position, to, L.WORLD)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		global_position = hit.position
		if kind == "cleaver" or kind == "harpoon":
			Sfx.play(self, "bolt_hit", Vector2.INF, -2.0, 0.7)
		_finish(false)
		return
	global_position = to
	_travel += step.length()
	var p := get_tree().get_first_node_in_group("player") as Node2D
	if p != null and not p.is_dead and p.dodge_time <= 0.0 \
			and p.global_position.distance_to(global_position + Vector2(0, 14)) <= hit_radius + 12.0:
		_finish(true, p)
		return
	if _travel >= reach:
		_finish(false)
	queue_redraw()

func _finish(caught: bool, p: Node = null) -> void:
	_done = true
	if caught:
		if on_hit.is_valid():
			on_hit.call(p)
	elif on_miss.is_valid():
		on_miss.call(global_position)
	queue_free()

func _draw() -> void:
	if tethered and boss != null and is_instance_valid(boss):
		var hand := to_local(boss.global_position + Vector2(0, -22))
		var line := Color(0.55, 0.55, 0.6) if kind == "lasso" else Color(0.55, 0.45, 0.3)
		draw_line(hand, Vector2.ZERO, Color(0, 0, 0, 0.5), 3.5)
		draw_line(hand, Vector2.ZERO, line, 2.0)
		if kind == "lasso":
			# Links along the chain.
			var n := int(hand.length() / 8.0)
			for i in n:
				draw_circle(hand.lerp(Vector2.ZERO, float(i) / maxf(n, 1)), 1.6, Color(0.72, 0.72, 0.78))
	match kind:
		"lasso":
			var spin := _t * 18.0
			draw_arc(Vector2.ZERO, 11.0, spin, spin + TAU, 16, Color(0, 0, 0, 0.5), 4.0)
			draw_arc(Vector2.ZERO, 11.0, spin, spin + TAU, 16, Color(0.72, 0.72, 0.78), 2.0)
		"manacle":
			var side := dir.orthogonal() * 5.0
			var wob := Vector2.from_angle(_t * 20.0) * 2.0
			for s in [side + wob, -side - wob]:
				draw_arc(s, 5.0, 0.0, TAU, 12, Color(0, 0, 0, 0.5), 3.5)
				draw_arc(s, 5.0, 0.0, TAU, 12, Color(0.6, 0.6, 0.66), 2.0)
			draw_line(side + wob, -side - wob, Color(0.6, 0.6, 0.66), 1.5)
		"harpoon":
			var back := -dir * 26.0
			draw_line(back, Vector2.ZERO, Color(0, 0, 0, 0.5), 4.0)
			draw_line(back, Vector2.ZERO, Color(0.5, 0.36, 0.2), 2.5)
			var o := dir.orthogonal() * 5.0
			draw_colored_polygon(PackedVector2Array([dir * 8.0, -dir * 3.0 + o, -dir * 3.0 - o]), Color(0.65, 0.68, 0.72))
		"shard":
			# A splinter of the Rift, glowing teal.
			var f2 := dir
			var o3 := f2.orthogonal() * 3.0
			draw_colored_polygon(PackedVector2Array([f2 * 9.0, o3, -f2 * 5.0, -o3]), Color(0.35, 0.95, 0.85))
			draw_line(-f2 * 5.0, -f2 * 14.0, Color(0.35, 0.95, 0.85, 0.35), 3.0)
		"cleaver":
			var a := _t * 22.0
			var f := Vector2.from_angle(a)
			var o2 := f.orthogonal()
			draw_colored_polygon(PackedVector2Array([f * 9.0 + o2 * 4.0, f * 9.0 - o2 * 3.0, -f * 2.0 - o2 * 3.0, -f * 2.0 + o2 * 4.0]), Color(0.75, 0.75, 0.8))
			draw_line(-f * 2.0, -f * 9.0, Color(0.45, 0.3, 0.18), 3.0)

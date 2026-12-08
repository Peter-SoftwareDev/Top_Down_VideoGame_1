extends "res://scripts/Enemy.gd"
## PRISONER: let out of the cells by the Gaolwarden, half-starved and out of his mind.
## He goes for whoever is nearest: you, a guard, or the Warden himself. Lead a pack of them
## past the Warden and let them do your work for you.

var foe: Node2D
var _retarget := 0.0

func _ready() -> void:
	pay_weight = 0.4
	max_health = 2
	radius = 12.0
	walk_speed = 90.0
	chase_speed = 150.0
	windup_time = 0.4
	feint_chance = 0.1
	lunge_damage = 1
	shout_text = "FREE!"
	super._ready()
	add_to_group("prisoner")

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.body = "prisoner"
	return s

## The nearest body that isn't another prisoner.
func _pick_foe() -> void:
	foe = player if _player_alive() else null
	var best := global_position.distance_to(player.global_position) if foe != null else INF
	for o in get_tree().get_nodes_in_group("enemy"):
		if o == self or o.is_dying() or o.is_in_group("prisoner"):
			continue
		var d := global_position.distance_to(o.global_position)
		if d < best:
			best = d
			foe = o

func _physics_process(delta: float) -> void:
	_retarget -= delta
	if _retarget <= 0.0 or foe == null or not is_instance_valid(foe) or (foe != player and foe.is_dying()):
		_retarget = 0.5
		_pick_foe()
	super._physics_process(delta)

func _do_chase(delta: float) -> void:
	if foe == null or foe == player:
		super._do_chase(delta)
		return
	var to := foe.global_position
	if global_position.distance_to(to) <= attack_range + foe.radius - 8.0:
		_face_dir((to - global_position).normalized(), delta, 20.0)
		_begin_windup(windup_time)
		return
	_move_toward(to, chase_speed, delta)

func _start_attack() -> void:
	super._start_attack()
	if foe != null and is_instance_valid(foe) and foe != player:
		lunge_dir = (foe.global_position - global_position).normalized()
		facing = lunge_dir

func _try_land_lunge() -> void:
	if foe == null or not is_instance_valid(foe) or foe == player or lunge_landed:
		super._try_land_lunge()
		return
	if foe.is_dying():
		return
	if global_position.distance_to(foe.global_position) < radius + foe.radius + 8.0:
		lunge_landed = true
		foe.take_damage(lunge_damage, "friendly", false)
		if not foe.is_dying():
			foe.apply_knockback(lunge_dir * lunge_knock * 0.6, 0.3)
		Fx.popup(foe, foe.global_position + Vector2(0, -40), "RIOT!", Color(1.0, 0.7, 0.4))
		Sfx.play(foe, "hit_flesh")

func _base_color() -> Color:
	return Color(0.7, 0.6, 0.45)

extends Node2D
## M0 combat sandbox: one room to test whether physics combat is fun.

const Fx = preload("res://scripts/Fx.gd")
const LoadoutSelect = preload("res://scripts/LoadoutSelect.gd")
const EnemyScript = preload("res://scripts/Enemy.gd")

## The loadout picked on the select screen. Survives room resets (R); Esc clears it.
static var chosen_loadout := -1

## Which game this is. "stealth": the Ghost Run prototype (steal the key, reach the exit,
## no lethal weapon, a rating at the end). "sandbox": the original test room.
@export var mode: String = "stealth"
static var mode_override := ""

var run_time := 0.0
var times_spotted := 0
var times_caught := 0
var takedowns := 0
var bodies_found := 0
var escaped_run := false

@onready var player = $Player
@onready var hud = $HUD

var kills := {"bolt": 0, "blade": 0, "sneak": 0, "pit": 0, "water": 0, "crush": 0}
var enemies_total := 0
var enemies_left := 0
var _slow_until_ms := 0
var _slow_scale := 1.0

func _ready() -> void:
	add_to_group("game")
	Engine.time_scale = 1.0
	# Gloom: darken everything, then light the player and the torches.
	var dark := CanvasModulate.new()
	dark.color = Color(0.36, 0.36, 0.46)
	add_child(dark)
	var lamp := PointLight2D.new()
	lamp.texture = Fx.radial_texture()
	# A faint glow so you can see where you're going. Guards ignore it: only torches
	# and braziers make you visible (see the light meter).
	lamp.texture_scale = 2.0
	lamp.energy = 0.55
	lamp.color = Color(1.0, 0.93, 0.82)
	lamp.height = 20.0
	player.add_child(lamp)

	# Popups and noise rings go on their own layer so the darkness doesn't hide them.
	var fx_layer := CanvasLayer.new()
	fx_layer.layer = 1
	fx_layer.follow_viewport_enabled = true
	fx_layer.add_to_group("fx_layer")
	add_child(fx_layer)

	if mode_override != "":
		mode = mode_override
	EnemyScript.show_ghosts = mode == "stealth"
	EnemyScript.show_routes = false
	for e in get_tree().get_nodes_in_group("enemy"):
		e.died.connect(_on_enemy_died)
		e.spotted.connect(func(): times_spotted += 1)
		e.body_found.connect(func(): bodies_found += 1)
		enemies_total += 1
	enemies_left = enemies_total
	player.died.connect(_on_player_died)
	hud.setup(self, player)
	var objective_nodes := get_tree().get_nodes_in_group("warden_key") + get_tree().get_nodes_in_group("exit_door")
	if mode == "stealth":
		player.stealth_kit = true
		player.caught_mode = true
		_apply_loadout(1)
		hud.show_message("GHOST RUN\nSteal the Warden's key and reach the door at the far end of the Bridge.\nNo lethal weapon. Get grabbed and you're thrown back in your cell.")
		get_tree().create_timer(5.0).timeout.connect(func(): if not escaped_run: hud.show_message(""))
		return
	for n in objective_nodes:
		n.queue_free()

	if chosen_loadout < 0:
		get_tree().paused = true
		var select := LoadoutSelect.new()
		select.chosen.connect(_on_loadout_chosen)
		add_child(select)
	else:
		_apply_loadout(chosen_loadout)

func _on_loadout_chosen(loadout: int) -> void:
	chosen_loadout = loadout
	_apply_loadout(loadout)
	get_tree().paused = false

func _apply_loadout(loadout: int) -> void:
	player.loadout = loadout
	player.charges = player.secondary_max_charges

func _physics_process(delta: float) -> void:
	if mode == "stealth" and not escaped_run:
		run_time += delta
		EnemyScript.show_routes = Input.is_action_pressed("observe")

func player_caught() -> void:
	times_caught += 1
	# The guards who were chasing lose you; they'll search where they last saw you.
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_unaware() and not e.is_dying() and e.state != e.State.KNOCKED and e.state != e.State.STUNNED:
			e._investigate(e.target_point)

## Rank from how cleanly the escape went.
func rank() -> String:
	if times_spotted == 0 and times_caught == 0 and bodies_found == 0 and kills_count() == 0:
		return "GHOST"
	if times_caught == 0 and bodies_found == 0 and kills_count() == 0:
		return "SHADOW"
	if times_caught == 0:
		return "THIEF"
	return "ESCAPEE"

func kills_count() -> int:
	var n := 0
	for cause in kills:
		if cause != "knockout":
			n += kills[cause]
	return n

func escaped() -> void:
	if escaped_run:
		return
	escaped_run = true
	var m := int(run_time) / 60
	var sec := int(run_time) % 60
	hud.show_message("ESCAPED  -  rank: %s\nTime %d:%02d   Spotted %d   Caught %d   Takedowns %d   Kills %d   Bodies found %d\nPress R to run it again." % [rank(), m, sec, times_spotted, times_caught, takedowns, kills_count(), bodies_found])

func _process(_delta: float) -> void:
	if _slow_until_ms > 0 and Time.get_ticks_msec() >= _slow_until_ms:
		_slow_until_ms = 0
		_slow_scale = 1.0
		Engine.time_scale = 1.0
	if Input.is_action_just_pressed("restart"):
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
	elif Input.is_action_just_pressed("menu"):
		chosen_loadout = -1
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()

## Slow time for `duration` real seconds. Overlapping calls keep the strongest slowdown.
func hitstop(duration: float, time_scale: float) -> void:
	var now := Time.get_ticks_msec()
	var until := now + int(duration * 1000.0)
	if _slow_until_ms > now:
		_slow_scale = minf(_slow_scale, time_scale)
		_slow_until_ms = maxi(_slow_until_ms, until)
	else:
		_slow_scale = time_scale
		_slow_until_ms = until
	Engine.time_scale = _slow_scale

func _on_enemy_died(_enemy: Node, cause: String) -> void:
	kills[cause] = kills.get(cause, 0) + 1
	if cause == "knockout":
		takedowns += 1
	enemies_left -= 1
	if enemies_left <= 0 and not player.is_dead:
		hud.show_message("Room cleared!\nPress R to reset the room and try another approach.")

func _on_player_died() -> void:
	hud.show_message("You died.\nPress R to try again.")

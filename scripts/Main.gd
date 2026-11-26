extends Node2D
## M0 combat sandbox: one room to test whether physics combat is fun.

const Fx = preload("res://scripts/Fx.gd")
const LoadoutSelect = preload("res://scripts/LoadoutSelect.gd")

## The loadout picked on the select screen. Survives room resets (R); Esc clears it.
static var chosen_loadout := -1

## Which game this is. "combat": the Pit Fights prototype (waves, combo, score).
## "sandbox": the original stealth test room. Tests set mode_override.
@export var mode: String = "combat"
static var mode_override := ""
static var best_score := 0

const GUARD_SCENE = preload("res://scenes/Enemy.tscn")
const HOUND_SCENE = preload("res://scenes/Hound.tscn")
const GAOLER_SCENE = preload("res://scenes/Gaoler.tscn")
## Where waves come in: doorways and corners of the main hall.
const SPAWNS := [Vector2(80, 80), Vector2(1320, 80), Vector2(80, 470), Vector2(1330, 330), Vector2(300, 860), Vector2(1000, 860), Vector2(1380, 360), Vector2(360, 960)]
const CHAIN_TIME := 3.0          # Kill again within this to keep the chain going.
const WAVE_BREAK := 3.0
const CAUSE_MULT := {"pit": 3.0, "water": 3.0, "crush": 2.0}

var wave := 0
var score := 0
var chain := 0
var chain_timer := 0.0
var wave_alive := 0
var wave_break := 0.0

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
	player.brawler_kit = mode == "combat"
	if mode == "combat":
		# The stealth room's guards leave; waves of hunters come in instead.
		for e in get_tree().get_nodes_in_group("enemy"):
			e.remove_from_group("enemy")
			e.remove_from_group("pushable")
			e.queue_free()
		player.died.connect(_on_player_died)
		hud.setup(self, player)
		_apply_loadout(1)   # Blade combo + kick
		wave_break = 2.0
		hud.show_message("PIT FIGHTS\nSurvive the waves. Environment kills and chains score more.")
		return
	for e in get_tree().get_nodes_in_group("enemy"):
		e.died.connect(_on_enemy_died)
		enemies_total += 1
	enemies_left = enemies_total
	player.died.connect(_on_player_died)
	hud.setup(self, player)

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
	if mode != "combat" or player.is_dead:
		return
	chain_timer = maxf(chain_timer - delta, 0.0)
	if chain_timer <= 0.0:
		chain = 0
	if wave_alive <= 0:
		wave_break -= delta
		if wave_break <= 0.0:
			_spawn_wave()

func _spawn_wave() -> void:
	wave += 1
	hud.show_message("")
	Fx.popup(player, player.global_position + Vector2(0, -60), "WAVE %d" % wave, Color(1.0, 0.5, 0.4))
	var roster := []
	for i in 2 + wave:
		roster.append(GUARD_SCENE)
	for i in wave / 2:
		roster.append(HOUND_SCENE)
	if wave % 3 == 0:
		roster.append(GAOLER_SCENE)
	# Come in from the doorways furthest from the player.
	var spots := SPAWNS.duplicate()
	spots.sort_custom(func(a, b): return a.distance_to(player.global_position) > b.distance_to(player.global_position))
	var parent := get_node("Enemies")
	for i in roster.size():
		var e: Node2D = roster[i].instantiate()
		e.position = spots[i % 4] + Vector2(randf_range(-30, 30), randf_range(-30, 30))
		if roster[i] == GUARD_SCENE:
			e.max_health = 3 + wave / 3
		parent.add_child(e)
		e.died.connect(_on_enemy_died)
		e.start_hunting()
	wave_alive = roster.size()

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

func _on_enemy_died(enemy: Node, cause: String) -> void:
	kills[cause] = kills.get(cause, 0) + 1
	if mode == "combat":
		var base := 400 if enemy.max_health >= 6 else (60 if enemy.max_health <= 1 else 100)
		chain = chain + 1 if chain_timer > 0.0 else 1
		chain_timer = CHAIN_TIME
		var points := int(base * CAUSE_MULT.get(cause, 1.0) * (1.0 + 0.5 * (chain - 1)))
		score += points
		var label := "+%d" % points
		if CAUSE_MULT.has(cause):
			label += "  x%d %s" % [int(CAUSE_MULT[cause]), cause.to_upper()]
		if chain > 1:
			label += "  CHAIN x%d" % chain
		Fx.popup(enemy, enemy.global_position + Vector2(0, -44), label, Color(1.0, 0.85, 0.4))
		wave_alive -= 1
		if wave_alive <= 0:
			wave_break = WAVE_BREAK
			Fx.popup(player, player.global_position + Vector2(0, -60), "WAVE %d CLEARED" % wave, Color(0.7, 1.0, 0.6))
		return
	enemies_left -= 1
	if enemies_left <= 0 and not player.is_dead:
		hud.show_message("Room cleared!\nPress R to reset the room and try another approach.")

func _on_player_died() -> void:
	if mode == "combat":
		best_score = maxi(best_score, score)
		hud.show_message("You fell on wave %d.  Score %d   (best %d)\nPress R to fight again." % [wave, score, best_score])
		return
	hud.show_message("You died.\nPress R to try again.")

extends Node2D
## A floor's ambience: a few quiet looping beds placed around the floor, and one-shots (a drip,
## a far-off moan, a hammer in the distance) that come now and then at random places around
## you. Every floor (Level.gd) makes its own when it comes in, as a child, so it moves with the
## floor and goes when the floor does; once every floor is joined up each one is heard from its
## own rooms and fades as you walk out of them.
##
## Everything goes through the "Ambience" bus, which feeds the SFX bus (its echo and limiter, and
## the pause menu's Sound volume); the pause menu's Ambience setting turns just this up or down.
##
## All the settings are in FLOORS below: tune them there.

const Sfx = preload("res://scripts/Sfx.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const BUS := "Ambience"

## Per floor (Level.id):
##   beds:  [sound, volume dB]. Each bed loops at four points spread over the floor, each starting
##          somewhere different in the loop, so it fills the floor evenly and never phases.
##   shots: sound, volume dB, every: [min, max] seconds between two of them (random in between,
##          so nothing comes round on a beat), pitch: [low, high] random playback rate, and where:
##            "near"     somewhere 300-900 px from you, on this floor
##            "far"      somewhere 700-1300 px from you (barely there; voices from the cells)
##            "cells" / "kennels"   one of the floor's cells or kennels (Level.cells, Level.kennels)
## Each sound has several recorded or synthesized variations (tools/audio/foley.py, sfx.py), and
## no variation plays twice running.
const FLOORS := {
	"prison": {   # The Penance Cells: stone, iron and the people locked up in it.
		"beds": [["amb_dungeon", -15.0], ["amb_wind_grate", -19.0]],
		"shots": [
			{"sound": "amb_drip", "db": -12.0, "every": [2.5, 7.0], "pitch": [0.85, 1.15], "where": "near"},
			{"sound": "amb_chains", "db": -17.0, "every": [9.0, 20.0], "pitch": [0.85, 1.05], "where": "cells"},
			{"sound": "amb_moan", "db": -15.0, "every": [12.0, 26.0], "pitch": [0.9, 1.1], "where": "cells"},
			{"sound": "amb_cry", "db": -17.0, "every": [25.0, 50.0], "pitch": [0.9, 1.1], "where": "far"},
			{"sound": "amb_sob", "db": -18.0, "every": [30.0, 60.0], "pitch": [0.95, 1.05], "where": "cells"},
			{"sound": "guard_cough", "db": -20.0, "every": [18.0, 40.0], "pitch": [0.8, 1.0], "where": "far"},
			{"sound": "amb_door_far", "db": -16.0, "every": [25.0, 55.0], "pitch": [0.8, 1.0], "where": "far"},
			{"sound": "amb_rat", "db": -20.0, "every": [14.0, 35.0], "pitch": [0.9, 1.2], "where": "near"},
		],
	},
	"cistern": {   # The Weeping Cistern: water everywhere, and rotten wood over it.
		"beds": [["amb_drips_bed", -14.0], ["amb_water_lap", -17.0], ["amb_dungeon", -22.0]],
		"shots": [
			{"sound": "amb_drip", "db": -10.0, "every": [1.5, 5.0], "pitch": [0.8, 1.25], "where": "near"},
			{"sound": "amb_trickle", "db": -16.0, "every": [8.0, 18.0], "pitch": [0.9, 1.1], "where": "near"},
			{"sound": "amb_creak", "db": -16.0, "every": [10.0, 24.0], "pitch": [0.85, 1.1], "where": "near"},
			{"sound": "amb_gurgle", "db": -15.0, "every": [16.0, 35.0], "pitch": [0.75, 1.0], "where": "far"},
		],
	},
	"foundry": {   # The Cinder Foundry: the furnaces never go out.
		"beds": [["amb_furnace", -13.0], ["amb_fire_bed", -19.0]],
		"shots": [
			{"sound": "amb_hammer_far", "db": -17.0, "every": [6.0, 16.0], "pitch": [0.9, 1.05], "where": "far"},
			{"sound": "amb_bellows", "db": -14.0, "every": [9.0, 20.0], "pitch": [0.9, 1.1], "where": "near"},
			{"sound": "amb_steam", "db": -18.0, "every": [10.0, 24.0], "pitch": [0.85, 1.1], "where": "near"},
			{"sound": "amb_metal_tick", "db": -16.0, "every": [4.0, 11.0], "pitch": [0.9, 1.2], "where": "near"},
		],
	},
	"arena": {   # The Arena: open to the sky; the crowd (Main) is in the stands all run.
		"beds": [["amb_wind", -18.0]],
		"shots": [
			{"sound": "amb_banner", "db": -16.0, "every": [5.0, 13.0], "pitch": [0.9, 1.1], "where": "near"},
			{"sound": "amb_hound", "db": -15.0, "every": [9.0, 22.0], "pitch": [0.9, 1.1], "where": "kennels"},
		],
	},
}
## Two one-shots never start closer together than this (keeps it sparse when timers line up).
const MIN_GAP := 0.8
## How far ambience carries (px): a bit over a floor, so joined floors blend at the gates.
const BED_DISTANCE := 1500.0
const SHOT_DISTANCE := 1700.0
## Where the beds sit, as fractions of the floor's size.
const BED_SPOTS := [Vector2(0.25, 0.25), Vector2(0.75, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.75)]
const VOLUME_STEPS := [1.0, 0.7, 0.4, 0.0]

## Level.id of the floor this belongs to.
var floor_id := ""
var beds: Array[AudioStreamPlayer2D] = []
## How many one-shots have played (tests).
var shots_played := 0
var _wait: Array[float] = []
var _gap := 0.0

func _ready() -> void:
	add_to_group("ambience")
	var cfg: Dictionary = FLOORS.get(floor_id, {})
	if cfg.is_empty():
		return
	var bus := ensure_bus()
	var size := _rect().size
	for bed: Array in cfg["beds"]:
		for spot: Vector2 in BED_SPOTS:
			var p := Sfx.loop(self, bed[0], bed[1])
			if p == null:
				continue
			p.bus = bus
			p.position = spot * size
			p.max_distance = BED_DISTANCE
			p.attenuation = 1.0
			p.panning_strength = 0.6
			beds.append(p)
	for shot: Dictionary in cfg["shots"]:
		_wait.append(randf_range(0.1, 0.6) * float(shot["every"][1]))   # Staggered, soon after you arrive.

func _process(delta: float) -> void:
	var cfg: Dictionary = FLOORS.get(floor_id, {})
	if cfg.is_empty() or not Sfx.enabled:
		return
	_gap -= delta
	var shots: Array = cfg["shots"]
	for k in shots.size():
		_wait[k] -= delta
		if _wait[k] > 0.0 or _gap > 0.0:
			continue
		var shot: Dictionary = shots[k]
		_wait[k] = randf_range(shot["every"][0], shot["every"][1])
		var listener := _listener()
		if listener == Vector2.INF or not _here(listener):
			continue   # You're on another floor: it can't be heard from there anyway.
		play_shot(shot, listener)

## Play one of this floor's one-shots now (tests call it directly).
func play_shot(shot: Dictionary, listener: Vector2) -> AudioStreamPlayer2D:
	var s := Sfx.stream(shot["sound"])
	if s == null:
		return null
	var p := AudioStreamPlayer2D.new()
	p.stream = s
	p.bus = ensure_bus()
	p.volume_db = shot["db"]
	p.pitch_scale = randf_range(shot["pitch"][0], shot["pitch"][1])
	p.max_distance = SHOT_DISTANCE
	p.attenuation = 1.0
	p.panning_strength = 0.8
	add_child(p)
	p.global_position = _where(shot["where"], listener)
	p.finished.connect(p.queue_free)
	p.play()
	shots_played += 1
	_gap = MIN_GAP
	return p

func _where(kind: String, listener: Vector2) -> Vector2:
	var level := get_parent()
	var spots := PackedVector2Array()
	if (kind == "cells" or kind == "kennels") and level != null and level.get(kind) is PackedVector2Array:
		spots = level.get(kind)
	if not spots.is_empty():
		return _rect().position + spots[randi() % spots.size()]
	var r := randf_range(700.0, 1300.0) if kind == "far" else randf_range(300.0, 900.0)
	var p := listener + Vector2.RIGHT.rotated(randf() * TAU) * r
	var rect := _rect().grow(-40.0)
	return p.clamp(rect.position, rect.end)

func _rect() -> Rect2:
	var level := get_parent()
	if level != null and level.has_method("rect"):
		return level.call("rect")
	return Rect2(global_position, Vector2(2200, 2000))

## You (the camera) are on this floor, or close enough to its walls to hear it.
func _here(pos: Vector2) -> bool:
	return _rect().grow(200.0).has_point(pos)

func _listener() -> Vector2:
	var cam: Camera2D = null
	if get_viewport() != null:
		cam = get_viewport().get_camera_2d()
	if cam != null:
		return cam.get_screen_center_position()
	var p := get_tree().get_first_node_in_group("player") as Node2D
	return p.global_position if p != null else Vector2.INF

# --- The bus and its volume (pause menu) -------------------------------------------------------

static func ensure_bus() -> String:
	if AudioServer.get_bus_index(BUS) == -1:
		Sfx.ensure_bus()   # The SFX bus has to be there (and to its left) to send to.
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, Sfx.BUS)
		apply_volume()
	return BUS

static func volume_setting() -> float:
	return clampf(float(SaveData.value("ambience_volume", 1.0)), 0.0, 1.0)

static func set_volume_setting(v: float) -> void:
	SaveData.store("ambience_volume", clampf(v, 0.0, 1.0))
	apply_volume()

static func apply_volume() -> void:
	var i := AudioServer.get_bus_index(BUS)
	if i == -1:
		return
	var v := volume_setting()
	AudioServer.set_bus_mute(i, v <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))

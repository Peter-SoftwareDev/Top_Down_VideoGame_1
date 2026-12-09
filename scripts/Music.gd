extends Node
## The fight music: four layers (tools/audio/music.py) playing in lock-step, faded up and down
## with the fight.
##
##   drone   always: the floor's air (and all there is between waves)
##   drums   a wave is on
##   pulse   they're closing in (more of it the more hunters are near you)
##   lead    the thick of it: crowded close, you're nearly dead, or a boss is up
##
## When the last of a wave falls, everything but the drone drops out at once. Layers come in
## over a second or so and go out more slowly, so it breathes rather than flickers.

const Assets = preload("res://scripts/Assets.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const DIR := "res://assets/audio/music/"
const LAYERS := ["drone", "drums", "pulse", "lead"]
const BUS := "Music"
const SILENT_DB := -60.0
const RISE := 0.9     # Per second, in layer weight (0..1).
const FALL := 0.35
const DROP := 4.0     # How fast layers drop out on the wave's last kill.

var main: Node
var player: AudioStreamPlayer
var stream: AudioStreamSynchronized
## Current and wanted loudness of each layer, 0..1.
var weight := {"drone": 0.0, "drums": 0.0, "pulse": 0.0, "lead": 0.0}
var target := {"drone": 1.0, "drums": 0.0, "pulse": 0.0, "lead": 0.0}
var _dropping := false
var _think := 0.0

static func volume_setting() -> float:
	return clampf(float(SaveData.value("music_volume", 0.7)), 0.0, 1.0)

static func set_volume_setting(v: float) -> void:
	SaveData.store("music_volume", clampf(v, 0.0, 1.0))
	apply_bus_volume()

static func apply_bus_volume() -> void:
	var i := _ensure_bus()
	var v := volume_setting()
	AudioServer.set_bus_mute(i, v <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))

static func _ensure_bus() -> int:
	var i := AudioServer.get_bus_index(BUS)
	if i != -1:
		return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, BUS)
	AudioServer.set_bus_send(i, "Master")
	var limit := AudioEffectLimiter.new()
	limit.ceiling_db = -1.0
	AudioServer.add_bus_effect(i, limit)
	return i

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # Plays on through the cage ride and the pause menu.
	add_to_group("music")
	apply_bus_volume()
	stream = AudioStreamSynchronized.new()
	stream.stream_count = LAYERS.size()
	for i in LAYERS.size():
		var s: AudioStream = Assets.sound(DIR + LAYERS[i] + ".ogg")
		if s == null:
			continue
		if "loop" in s:
			s.loop = true
		stream.set_sync_stream(i, s)
		stream.set_sync_stream_volume(i, SILENT_DB)
	player = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = BUS
	add_child(player)
	player.play()

## The wave's last enemy just fell: the music drops out to the drone.
func wave_cleared() -> void:
	_dropping = true
	for k in ["drums", "pulse", "lead"]:
		target[k] = 0.0

func _process(delta: float) -> void:
	_think -= delta
	if _think <= 0.0:
		_think = 0.25
		_listen()
	for i in LAYERS.size():
		var k: String = LAYERS[i]
		var w: float = weight[k]
		var to: float = target[k]
		var rate := RISE if to > w else (DROP if _dropping else FALL)
		weight[k] = move_toward(w, to, rate * delta)
		stream.set_sync_stream_volume(i, SILENT_DB if weight[k] <= 0.001 else linear_to_db(weight[k]))
	if _dropping and weight.drums <= 0.0 and weight.pulse <= 0.0 and weight.lead <= 0.0:
		_dropping = false

## How intense is the fight right now?
func _listen() -> void:
	if main == null or main.player == null:
		return
	target.drone = 1.0
	if main.player.is_dead or main.descending or main.wave_alive <= 0:
		if not _dropping:
			for k in ["drums", "pulse", "lead"]:
				target[k] = 0.0
		return
	_dropping = false
	var me: Vector2 = main.player.global_position
	var near := 0
	var close := 0
	var boss := false
	for e in get_tree().get_nodes_in_group("enemy"):
		if e.is_dying():
			continue
		if e.is_in_group("boss"):
			boss = true
		var d: float = e.global_position.distance_to(me)
		if d < 380.0:
			near += 1
		if d < 200.0:
			close += 1
	var hurt: bool = main.player.health <= 2
	target.drums = 1.0
	target.pulse = 1.0 if boss else clampf(0.35 + 0.22 * near, 0.0, 1.0)
	target.lead = 1.0 if boss else clampf(0.3 * (close - 1), 0.0, 1.0)
	if hurt:
		target.lead = maxf(target.lead, 0.75)

extends RefCounted
## Sound effects. Every sound is a set of variations, assets/audio/sfx/<name>_<n>.wav,
## synthesized by tools/audio/sfx.py (drop recorded WAVs with the same names in to replace
## them). Each play picks a random variation with a little random pitch and volume, so nothing
## repeats exactly.
##
##   Sfx.play(node, "bong")                     at the node's position, heard in the world
##   Sfx.play(node, "splash", pos, -6.0)        somewhere else, quieter
##   Sfx.ui(node, "gong")                       not positional (interface, the crowd, the gong)
##   var p := Sfx.loop(node, "fire", -8.0)      a looping emitter that follows `node`
##
## Everything goes through the "SFX" bus, which adds the dungeon's echo (a stone-hall reverb)
## and a limiter so a big pile-up doesn't clip.

const Assets = preload("res://scripts/Assets.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const DIR := "res://assets/audio/sfx/"
const BUS := "SFX"
## How far a sound carries, in pixels (about a screen and a half).
const MAX_DISTANCE := 1300.0
## The same sound can only start this many times within THROTTLE_MS (a wave of guards dying
## at once shouldn't sound like a machine gun).
const THROTTLE_COUNT := 3
const THROTTLE_MS := 70

static var _streams := {}
static var _recent := {}
static var _bus := -1
## Set false to silence everything (tests don't need it: headless audio is a dummy driver).
static var enabled := true

## Make sure the SFX bus (echo and limiter) is there.
static func ensure_bus() -> void:
	_ensure_bus()

static func _ensure_bus() -> void:
	if _bus != -1 and _bus < AudioServer.bus_count and AudioServer.get_bus_name(_bus) == BUS:
		return
	_bus = AudioServer.get_bus_index(BUS)
	if _bus != -1:
		return
	AudioServer.add_bus()
	_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_bus, BUS)
	AudioServer.set_bus_send(_bus, "Master")
	apply_volume()
	var verb := AudioEffectReverb.new()
	verb.room_size = 0.62
	verb.damping = 0.55
	verb.spread = 0.7
	verb.predelay_msec = 28.0
	verb.predelay_feedback = 0.25
	verb.hipass = 0.15
	verb.dry = 1.0
	verb.wet = 0.17
	AudioServer.add_bus_effect(_bus, verb)
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(_bus, limit)

## The pause menu's Sound volume (0-1, saved): everything on the SFX bus, ambience included.
static func volume_setting() -> float:
	return clampf(float(SaveData.value("sound_volume", 1.0)), 0.0, 1.0)

static func set_volume_setting(v: float) -> void:
	SaveData.store("sound_volume", clampf(v, 0.0, 1.0))
	_ensure_bus()
	apply_volume()

static func apply_volume() -> void:
	var i := AudioServer.get_bus_index(BUS)
	if i == -1:
		return
	var v := volume_setting()
	AudioServer.set_bus_mute(i, v <= 0.0)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))

## All the variations of a sound, as one randomizing stream (null if there are none).
static func stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	var rnd := AudioStreamRandomizer.new()
	rnd.random_pitch = 1.07
	rnd.random_volume_offset_db = 1.5
	rnd.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for i in 16:
		var path := DIR + "%s_%d.wav" % [sound, i]
		if not Assets.exists(path):
			break
		var s := Assets.sound(path)
		if s != null:
			rnd.add_stream(-1, s)
	var out: AudioStream = rnd if rnd.streams_count > 0 else null
	if out == null:
		push_warning("No sound named " + sound)
	_streams[sound] = out
	return out

static func exists(sound: String) -> bool:
	return Assets.exists(DIR + sound + "_0.wav")

static func _throttled(sound: String) -> bool:
	var now := Time.get_ticks_msec()
	var times: Array = _recent.get(sound, [])
	while not times.is_empty() and now - times[0] > THROTTLE_MS:
		times.pop_front()
	if times.size() >= THROTTLE_COUNT:
		return true
	times.append(now)
	_recent[sound] = times
	return false

static func _host(from: Node) -> Node:
	var tree := from.get_tree()
	return tree.current_scene if tree.current_scene != null else tree.root

## Play a sound in the world at `pos` (default: where `from` is).
static func play(from: Node, sound: String, pos: Vector2 = Vector2.INF, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer2D:
	if not enabled or from == null or not from.is_inside_tree() or _throttled(sound):
		return null
	var s := stream(sound)
	if s == null:
		return null
	_ensure_bus()
	var p := AudioStreamPlayer2D.new()
	p.stream = s
	p.bus = BUS
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.max_distance = MAX_DISTANCE
	p.attenuation = 1.4
	p.panning_strength = 0.8
	if pos == Vector2.INF:
		pos = from.global_position if from is Node2D else Vector2.ZERO
	_host(from).add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()
	return p

## A sound that isn't anywhere in particular: the gong, the crowd, the interface.
## Keeps playing while the game is paused.
static func ui(from: Node, sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer:
	if not enabled or from == null or not from.is_inside_tree() or _throttled(sound):
		return null
	var s := stream(sound)
	if s == null:
		return null
	_ensure_bus()
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = BUS
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	_host(from).add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p

## A looping sound attached to `owner` (it moves with it and stops when it's freed).
## Returns the player so the caller can change its volume, stop or start it.
static func loop(owner: Node, sound: String, volume_db: float = 0.0, autoplay: bool = true) -> AudioStreamPlayer2D:
	if owner == null:
		return null
	var path := DIR + sound + "_0.wav"
	if not Assets.exists(path):
		push_warning("No sound named " + sound)
		return null
	var wav := Assets.sound(path)
	if wav is AudioStreamWAV:
		wav = wav.duplicate()
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_ensure_bus()
	var p := AudioStreamPlayer2D.new()
	p.stream = wav
	p.bus = BUS
	p.volume_db = volume_db
	p.max_distance = MAX_DISTANCE
	p.attenuation = 1.6
	owner.add_child(p)
	if autoplay and enabled:
		p.play(randf() * wav.get_length())   # Start somewhere random so loops don't phase.
	return p

## A looping sound that isn't anywhere in particular (the crowd in the stands).
static func ambience(owner: Node, sound: String, volume_db: float = 0.0) -> AudioStreamPlayer:
	if owner == null:
		return null
	var path := DIR + sound + "_0.wav"
	if not Assets.exists(path):
		push_warning("No sound named " + sound)
		return null
	var wav := Assets.sound(path)
	if wav is AudioStreamWAV:
		wav = wav.duplicate()
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_ensure_bus()
	var p := AudioStreamPlayer.new()
	p.stream = wav
	p.bus = BUS
	p.volume_db = volume_db
	owner.add_child(p)
	if enabled:
		p.play()
	return p

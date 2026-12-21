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
##
## Each boss has his own music (tools/audio/boss_music.py), three layers that grow with the
## fight: "base" as he walks in, "mid" once he's worn past two thirds, "high" for the last third
## (the Pit Master's follow his three acts). It takes over from the wave music while he's up.

const Assets = preload("res://scripts/Assets.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const DIR := "res://assets/audio/music/"
const LAYERS := ["drone", "drums", "pulse", "lead"]
## The wave soundtracks (same four layers each): the file prefix and the name in the menu.
##   dungeon  tools/audio/music.py: hurdy-gurdy, frame drums, plucked bass, shawm
##   celtic   tools/audio/celtic.py, "The High Road": a jig on whistle, fiddle and uilleann pipes,
##            bodhran, bouzouki, harp
##   epic, danger, lament  tools/audio/celtic_moods.py, in the same Celtic style:
##            "The Last Banner" (epic: orchestra and Highland pipes), "The Wolf Road" (danger: a
##            7/8 reel), "Lament for the Fallen" (sad: a slow air on the low whistle)
##   hunt, reivers, creep  tools/audio/celtic_dark.py, more danger: "The Wild Hunt" (a chase in
##            11/8, hurdy-gurdy and hunting horns), "The Reivers" (a raid in 5/4, Highland pipes),
##            "The Creeping Dark" (stealth, slow 6/8, pizzicato and a heartbeat)
const SOUNDTRACKS := {"dungeon": ["", "Dungeon"], "celtic": ["celtic_", "The High Road (Celtic)"],
	"epic": ["epic_", "The Last Banner (Epic)"], "danger": ["danger_", "The Wolf Road (Danger)"],
	"lament": ["lament_", "Lament for the Fallen (Sad)"], "hunt": ["hunt_", "The Wild Hunt (Chase)"],
	"reivers": ["reivers_", "The Reivers (Raid)"], "creep": ["creep_", "The Creeping Dark (Stealth)"]}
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

const BOSS_LAYERS := ["base", "mid", "high"]
## Boss script file -> its music.
const BOSS_MUSIC := {"Gaolwarden": "warden", "SluiceMother": "sluice", "Forgemaster": "forge", "PitMaster": "pitmaster", "Oswin": "warden"}
var boss_player: AudioStreamPlayer
var boss_stream: AudioStreamSynchronized
## Whose music is loaded ("" for none), and the boss layers' loudness.
var boss_track := ""
var boss_weight := {"base": 0.0, "mid": 0.0, "high": 0.0}
var boss_target := {"base": 0.0, "mid": 0.0, "high": 0.0}

static func soundtrack_setting() -> String:
	var v := str(SaveData.value("soundtrack", "dungeon"))
	return v if SOUNDTRACKS.has(v) else "dungeon"

## Switch the wave soundtrack (saved). A playing Music node swaps over in time.
static func set_soundtrack_setting(name: String, tree: SceneTree = null) -> void:
	if not SOUNDTRACKS.has(name):
		return
	SaveData.store("soundtrack", name)
	if tree != null:
		for m in tree.get_nodes_in_group("music"):
			m.load_soundtrack(name)

var soundtrack := ""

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
	player = AudioStreamPlayer.new()
	player.bus = BUS
	add_child(player)
	load_soundtrack(soundtrack_setting())
	boss_player = AudioStreamPlayer.new()
	boss_player.bus = BUS
	add_child(boss_player)

## Load a wave soundtrack's four layers and start them together (keeping the current mix).
func load_soundtrack(name: String) -> void:
	if name == soundtrack and stream != null:
		return
	soundtrack = name
	var prefix: String = SOUNDTRACKS[name][0]
	stream = AudioStreamSynchronized.new()
	stream.stream_count = LAYERS.size()
	for i in LAYERS.size():
		var s: AudioStream = Assets.sound(DIR + prefix + LAYERS[i] + ".ogg")
		if s == null:
			continue
		if "loop" in s:
			s.loop = true
		stream.set_sync_stream(i, s)
		var w: float = weight[LAYERS[i]]
		stream.set_sync_stream_volume(i, SILENT_DB if w <= 0.001 else linear_to_db(w))
	player.stream = stream
	player.play()

## Load a boss's music and start it from the top (its layers silent until _process raises them).
func _start_boss(track: String) -> void:
	boss_track = track
	boss_stream = AudioStreamSynchronized.new()
	boss_stream.stream_count = BOSS_LAYERS.size()
	for i in BOSS_LAYERS.size():
		var s: AudioStream = Assets.sound(DIR + "boss_%s_%s.ogg" % [track, BOSS_LAYERS[i]])
		if s == null:
			continue
		if "loop" in s:
			s.loop = true
		boss_stream.set_sync_stream(i, s)
		boss_stream.set_sync_stream_volume(i, SILENT_DB)
	for k in BOSS_LAYERS:
		boss_weight[k] = 0.0
	boss_player.stream = boss_stream
	boss_player.play()

## The wave's last enemy just fell: the music drops out to the drone.
func wave_cleared() -> void:
	_dropping = true
	for k in ["drums", "pulse", "lead"]:
		target[k] = 0.0
	for k in BOSS_LAYERS:
		boss_target[k] = 0.0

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
	var boss_quiet := true
	if boss_track != "":
		var all_quiet := true
		for i in BOSS_LAYERS.size():
			var k: String = BOSS_LAYERS[i]
			var to: float = boss_target[k]
			var rate := RISE * 1.5 if to > boss_weight[k] else (DROP if _dropping else FALL)
			boss_weight[k] = move_toward(boss_weight[k], to, rate * delta)
			boss_stream.set_sync_stream_volume(i, SILENT_DB if boss_weight[k] <= 0.001 else linear_to_db(boss_weight[k]))
			if boss_weight[k] > 0.0 or to > 0.0:
				all_quiet = false
		boss_quiet = boss_weight.base <= 0.0 and boss_weight.mid <= 0.0 and boss_weight.high <= 0.0
		if all_quiet:   # He's gone and his music has faded: unload it.
			boss_player.stop()
			boss_track = ""
	# The drop-out is over once every layer but the drone (his included) has gone.
	if _dropping and boss_quiet and weight.drums <= 0.0 and weight.pulse <= 0.0 and weight.lead <= 0.0:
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
			for k in BOSS_LAYERS:
				boss_target[k] = 0.0
		return
	if _listen_boss():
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
	for k in BOSS_LAYERS:
		boss_target[k] = 0.0
	var hurt: bool = main.player.health <= 2
	target.drums = 1.0
	target.pulse = 1.0 if boss else clampf(0.35 + 0.22 * near, 0.0, 1.0)
	target.lead = 1.0 if boss else clampf(0.3 * (close - 1), 0.0, 1.0)
	if hurt:
		target.lead = maxf(target.lead, 0.75)

## A boss is up: his own music takes over, and grows as he weakens. Returns true if so.
func _listen_boss() -> bool:
	var boss: Node = null
	for b in get_tree().get_nodes_in_group("boss"):
		if not b.is_dying():
			boss = b
			break
	if boss == null:
		return false
	var file: String = boss.get_script().resource_path.get_file().get_basename()
	var track: String = BOSS_MUSIC.get(file, "")
	if track == "":
		return false
	if track != boss_track:
		_start_boss(track)
	# The wave music bows out (the drone too: his music has its own air).
	for k in LAYERS:
		target[k] = 0.0
	var stage := boss_stage(boss)
	boss_target.base = 1.0
	boss_target.mid = 1.0 if stage >= 2 else 0.0
	boss_target.high = 1.0 if stage >= 3 else 0.0
	return true

## How far into the fight: 1 fresh, 2 worn past two thirds, 3 the last third. The Pit Master
## can't be worn down, only thrown down: his stage is his act.
static func boss_stage(boss: Node) -> int:
	if "act" in boss:
		return clampi(int(boss.act), 1, 3)
	var frac := float(boss.health) / maxf(float(boss.max_health), 1.0)
	return 3 if frac <= 0.34 else (2 if frac <= 0.67 else 1)

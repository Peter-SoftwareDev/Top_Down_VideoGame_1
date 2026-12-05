extends RefCounted
## What the game remembers between sessions: your best score and wave, how many runs you've
## fought, and whether you've seen the first-waves tips. Kept in user://pitfights.cfg
## (on Windows that's under %APPDATA%\Godot\app_userdata\<project>).

static var path := "user://pitfights.cfg"
static var _cfg: ConfigFile

static func _data() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)   # Missing on the very first run: that's fine, everything starts at 0.
	return _cfg

static func value(key: String, default: Variant = null) -> Variant:
	return _data().get_value("run", key, default)

static func store(key: String, v: Variant) -> void:
	_data().set_value("run", key, v)
	_cfg.save(path)

static func best_score() -> int:
	return int(value("best_score", 0))

static func best_wave() -> int:
	return int(value("best_wave", 0))

## A run is over (`won`: the Pit Master fell). Returns true if it beat the best score.
static func record_run(score: int, wave: int, won: bool = false) -> bool:
	var d := _data()
	if won:
		d.set_value("run", "victories", victories() + 1)
	var new_best := score > best_score()
	if new_best:
		d.set_value("run", "best_score", score)
		d.set_value("run", "best_wave", wave)
	d.set_value("run", "furthest_wave", maxi(int(value("furthest_wave", 0)), wave))
	d.set_value("run", "runs", int(value("runs", 0)) + 1)
	d.save(path)
	return new_best

## How many runs have ended with the Pit Master in the Drop.
static func victories() -> int:
	return int(value("victories", 0))

## Use another file (tests), or forget what's loaded so it's read again.
static func use_file(new_path: String) -> void:
	path = new_path
	_cfg = null

## Wipe everything (the debug panel's "Reset save").
static func wipe() -> void:
	_cfg = ConfigFile.new()
	_cfg.save(path)

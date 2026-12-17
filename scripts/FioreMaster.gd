extends "res://scripts/Enemy.gd"
## PROTOTYPE (branch fiore-longsword, not for main): the Master of the longsword, a challenge
## fighter built on Fiore dei Liberi's Il Fior di Battaglia (c. 1400-1410). Art:
## tools/pixelart/fiore.py.
##
## He fights from Fiore's guards (poste), and the guard he settles into is the tell for the
## blow that follows:
##   posta di donna (sword on the shoulder)      -> fendente, a heavy descending cut
##   posta di finestra (hilt by the head)        -> punta, a long thrust
##   dente di zenghiaro (hilt low at the hip)    -> sottano, a rising cut
##   coda longa (blade trailing behind)          -> mezzano, a wide sweep
## Between attacks he stands in porta di ferro or posta longa. His blows use the ordinary lunge
## for now; the floor tell (Enemy._draw_tell) matches the blow. Can't be grabbed.

const BLOWS := {"fendente": "donna", "punta": "finestra", "sottano": "dente", "mezzano": "coda"}
const BLOW_TELLS := {"fendente": "heavy", "punta": "thrust", "sottano": "lunge", "mezzano": "heavy"}
const WAITING_GUARDS := ["ferro", "longa", "ferro"]
const ANIMS := ["f_idle", "f_walk", "f_stun", "donna", "finestra", "dente", "ferro", "longa", "coda",
	"fendente", "punta", "sottano", "mezzano"]
const NFRAMES := {"f_idle": 4, "f_walk": 8, "f_stun": 4, "donna": 2, "finestra": 2, "dente": 2, "ferro": 2,
	"longa": 2, "coda": 2, "fendente": 4, "punta": 4, "sottano": 4, "mezzano": 4}
const FPS := {"f_idle": 3.0, "f_walk": 12.0, "f_stun": 6.0, "donna": 2.0, "finestra": 2.0, "dente": 2.0,
	"ferro": 2.0, "longa": 2.0, "coda": 2.0}

var blow := "fendente"
var _waiting_guard := "ferro"
var _guard_t := 0.0

func _ready() -> void:
	max_health = 10
	footing_max = 8.0
	drops_blade = false
	can_brace = false
	weapon = "longsword"
	super._ready()

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.sheet_path = "res://assets/art/chars/fiore_master.png"
	s.frame_size = Vector2i(64, 60)
	s.lift = 23.0
	s.anim_list = ANIMS
	s.anim_frames = NFRAMES
	s.anim_fps = FPS
	s.base_anims = ["f_idle", "f_walk", "f_stun"]
	return s

func grabbable() -> bool:
	return false

## Each wind-up picks one of Fiore's four blows; he shows its guard, and the floor shows its tell.
func _set_state(s: State) -> void:
	if s == State.WINDUP and state != State.WINDUP:
		blow = BLOWS.keys().pick_random()
		tell = BLOW_TELLS[blow]
	super._set_state(s)

func _update_sprite(delta: float) -> void:
	if sprite == null:
		return
	var action := ""
	var phase := 0.0
	match state:
		State.WINDUP:
			action = BLOWS[blow]                     # the guard that announces the blow
		State.LUNGE:
			action = blow; phase = 0.25 + 0.75 * clampf(state_time / lunge_time, 0.0, 1.0)
		State.RECOVER:
			action = blow; phase = 1.0
		State.STUNNED, State.KNOCKED:
			action = "f_stun"
		_:
			if hunting and velocity.length() <= 10.0:
				# Waiting on you: he shifts between guards every couple of seconds.
				_guard_t -= delta
				if _guard_t <= 0.0:
					_guard_t = randf_range(1.6, 2.6)
					_waiting_guard = WAITING_GUARDS.pick_random()
				action = _waiting_guard
	sprite.animate(facing, velocity.length() > 10.0, false, action, phase, delta)
	sprite.position += _flinch - _flinch_applied
	_flinch_applied = _flinch
	var tint := Color.WHITE
	if state == State.WINDUP:
		tint = Color.WHITE.lerp(Color(1.0, 0.7, 0.45), clampf(state_time / windup_duration, 0.0, 1.0) * 0.6)
	if hit_flash > 0.0:
		tint = Color(2.0, 2.0, 2.0)
	sprite.set_tint(tint)
	var fz: Variant = get("frozen_t")
	sprite.set_frozen(clampf(float(fz) / 0.25, 0.0, 1.0) if fz != null else 0.0)

func _sprite_height() -> float:
	return 40.0

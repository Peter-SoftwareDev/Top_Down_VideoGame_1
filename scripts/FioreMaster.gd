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
## Between attacks he stands in porta di ferro or posta longa. Can't be grabbed.
##
## Each blow fights differently (BLOW_STATS), and he picks the one the moment calls for:
##   fendente  a slow, heavy descending cut: one more wound, a wide edge, staggers you
##   punta     the long thrust, fast: he takes it from well outside a sword's reach
##   sottano   a short rising cut from below, and it catches you mid-roll if you dodge in close
##   mezzano   the wide sweep: it lands all round him, so circling him is no escape
## His waiting guards matter too:
##   porta di ferro  the iron gate, a counter-guard: hit him in it and he turns the blow aside and
##                   answers at once with a fast rising cut. Wait it out, or bait the guard change.
##   posta longa     the long guard: come too close and he steps back to keep you on his point.
## And Fiore's exchange: parried, he sometimes steps through instead of reeling, with a pommel
## strike to the face.

const BLOWS := {"fendente": "donna", "punta": "finestra", "sottano": "dente", "mezzano": "coda"}
const BLOW_TELLS := {"fendente": "heavy", "punta": "thrust", "sottano": "lunge", "mezzano": "heavy", "pommel": "lunge"}
const WAITING_GUARDS := ["ferro", "longa", "ferro"]
const ANIMS := ["f_idle", "f_walk", "f_stun", "donna", "finestra", "dente", "ferro", "longa", "coda",
	"fendente", "punta", "sottano", "mezzano", "pommel"]
const NFRAMES := {"f_idle": 4, "f_walk": 8, "f_stun": 4, "donna": 2, "finestra": 2, "dente": 2, "ferro": 2,
	"longa": 2, "coda": 2, "fendente": 4, "punta": 4, "sottano": 4, "mezzano": 4, "pommel": 4}
const FPS := {"f_idle": 3.0, "f_walk": 12.0, "f_stun": 6.0, "donna": 2.0, "finestra": 2.0, "dente": 2.0,
	"ferro": 2.0, "longa": 2.0, "coda": 2.0}

## Each blow's stats, applied over his own (multipliers, and extras as in GuardArms.gd):
const BLOW_STATS := {
	"fendente": {"windup": 1.35, "hit": 6.0, "dmg": 1, "stagger": 0.5, "knock": 1.2, "recover": 1.1},
	"punta": {"windup": 0.75, "reach": 40.0, "lunge": 1.55, "hit": 16.0, "recover": 1.35},
	"sottano": {"windup": 0.85, "reach": -8.0, "lunge": 0.7, "hit": 4.0},
	"mezzano": {"windup": 1.1, "lunge": 0.35, "hit": 34.0, "knock": 1.3},
	"pommel": {"windup": 1.0, "reach": -14.0, "lunge": 0.5, "knock": 1.5},
}
const COUNTER_COOLDOWN := 2.0
const COUNTER_WINDUP := 0.3
const POMMEL_WINDUP := 0.3
const LONGA_KEEP := 70.0
## Chance a parried blow turns into his step-through and pommel strike instead of a stagger.
var step_through_chance := 0.4
var _chosen := ""         # The blow he means to throw (else one at random).
var _counter_cd := 0.0
var _deflect_frame := -1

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

## Each wind-up throws one of Fiore's blows (the one he chose, else one at random); he shows its
## guard, the floor shows its tell, and the blow's own reach, speed and weight take over.
func _set_state(s: State) -> void:
	if s == State.WINDUP and state != State.WINDUP:
		blow = _chosen if _chosen != "" else BLOWS.keys().pick_random()
		_chosen = ""
		_apply_blow(blow)
		windup_duration *= float(BLOW_STATS[blow].get("windup", 1.0))
	super._set_state(s)

func _apply_blow(b: String) -> void:
	var st: Dictionary = BLOW_STATS.get(b, {})
	if not _arm_base.is_empty():
		attack_range = float(_arm_base.attack_range) + float(st.get("reach", 0.0))
		lunge_speed = float(_arm_base.lunge_speed) * float(st.get("lunge", 1.0))
		recover_time = float(_arm_base.recover_time) * float(st.get("recover", 1.0))
		lunge_knock = float(_arm_base.lunge_knock) * float(st.get("knock", 1.0))
	arm_hit = float(st.get("hit", 0.0))
	arm_dmg = int(st.get("dmg", 0))
	arm_stagger = float(st.get("stagger", 0.0))
	tell = BLOW_TELLS.get(b, "lunge")

## Which blow the moment calls for, from where you stand. "" if you're out of even the point's reach.
func choose_blow(to_player: Vector2) -> String:
	var base: float = float(_arm_base.get("attack_range", attack_range))
	var d := to_player.length()
	var beside := facing.dot(to_player.normalized()) < 0.5
	if d > base + float(BLOW_STATS.punta.reach):
		return ""
	if d > base:
		return "punta"                                   # Out of a cut's reach: the thrust.
	if beside:
		return "mezzano"                                 # Circling him: the sweep.
	if d < radius + 26.0:
		return "sottano" if randf() < 0.6 else "mezzano"  # Right on top of him: from below.
	return "fendente" if randf() < 0.6 else "punta"

func _choose_attack() -> bool:
	if not _player_alive():
		return false
	var b := choose_blow(player.global_position - global_position)
	if b == "":
		return false
	_chosen = b
	_begin_windup(windup_time)
	return true

## Sottano catches a roll that comes in close; mezzano lands all round him (its long hit reach,
## from where he stands).
func _try_land_lunge() -> void:
	if _player_alive() and not lunge_landed and blow == "sottano" and player.dodge_time > 0.0 \
			and global_position.distance_to(player.global_position) < radius + 40.0:
		player.dodge_time = 0.0   # Rolled in close: the rising cut meets you.
	super._try_land_lunge()

func _physics_process(delta: float) -> void:
	_counter_cd = maxf(_counter_cd - delta, 0.0)
	# Posta longa: too close, and he gives ground to keep you on his point.
	if hunting and state == State.ALERT and _waiting_guard == "longa" and back_off_t <= 0.0 and _player_alive() \
			and global_position.distance_to(player.global_position) < LONGA_KEEP:
		back_off_t = 0.35
	super._physics_process(delta)

## Porta di ferro, the counter-guard: a blow into it is turned aside and answered at once.
func in_counter_guard() -> bool:
	return hunting and state == State.ALERT and _waiting_guard == "ferro" and _counter_cd <= 0.0

func take_damage(amount: int, cause: String, allow_sneak: bool = true) -> void:
	if cause == "blade" and in_counter_guard():
		_counter_cd = COUNTER_COOLDOWN
		_deflect_frame = Engine.get_physics_frames()
		Sfx.play(self, "parry")
		Fx.sparks(self, global_position + Vector2(0, -20), facing, "parry")
		if _player_alive():
			facing = (player.global_position - global_position).normalized()
		_chosen = "sottano"
		_begin_windup(COUNTER_WINDUP / float(BLOW_STATS.sottano.windup))
		return
	super.take_damage(amount, cause, allow_sneak)

## The blow he just turned aside doesn't move him or shake his footing.
func _deflecting() -> bool:
	return _deflect_frame == Engine.get_physics_frames()

func apply_knockback(impulse: Vector2, stun: float, impact: bool = false) -> void:
	if _deflecting():
		return
	super.apply_knockback(impulse, stun, impact)

func unsettle(amount: float, from_dir: Vector2, sloppy: bool = false) -> void:
	if _deflecting():
		return
	super.unsettle(amount, from_dir, sloppy)

func flinch(dir: Vector2, px: float) -> void:
	if _deflecting():
		return
	super.flinch(dir, px)

## Fiore's exchange: parried, he sometimes steps through with a pommel strike instead of reeling.
func parry(from_dir: Vector2, riposte: bool = false) -> void:
	if not riposte and randf() < step_through_chance and _player_alive():
		Sfx.play(self, "clang", Vector2.INF, -2.0, 0.8)
		facing = (player.global_position - global_position).normalized()
		_chosen = "pommel"
		_begin_windup(POMMEL_WINDUP)
		return
	super.parry(from_dir, riposte)

func _update_sprite(delta: float) -> void:
	if sprite == null:
		return
	var action := ""
	var phase := 0.0
	match state:
		State.WINDUP:
			# The guard that announces the blow; the pommel strike shows its own gathering.
			action = "pommel" if blow == "pommel" else BLOWS.get(blow, "ferro")
		State.LUNGE:
			action = blow if (BLOWS.has(blow) or blow == "pommel") else "sottano"
			phase = 0.25 + 0.75 * clampf(state_time / lunge_time, 0.0, 1.0)
		State.RECOVER:
			action = blow if (BLOWS.has(blow) or blow == "pommel") else "sottano"; phase = 1.0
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

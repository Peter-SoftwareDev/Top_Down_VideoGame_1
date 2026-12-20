extends "res://scripts/Gaoler.gd"
## HOLLOWED (waves 17 on, and after the victory): one of Oswin Garrow's men who reached for the
## Rift's shards, again and again, until they hollowed him out. Grey and hollow-eyed, huge, and
## he barely feels a thing.
##
## He charges like a Gaoler, but nothing stops him for long: stuns and staggers last a quarter
## as long, and blades only wear him down slowly (lots of health). He CAN be kicked, though:
## kick him, throw things at him, drop him in a pit or the water. The room is how you beat him.

func _ready() -> void:
	super._ready()
	pay_weight = 3.0
	max_health = 12
	health = max_health
	chase_speed = 120.0
	walk_speed = 80.0
	windup_time = 0.45
	knock_scale = 0.75   # Unlike a Gaoler, a kick moves him: that's the way to beat him.
	footing_max = 0.0    # Never off balance (so never grabbed either).
	lunge_damage = 2
	# Ashen and bigger than a Gaoler: the Rift has drained the colour out of him.
	modulate = Color(0.58, 0.62, 0.74)
	if sprite != null:
		sprite.scale = Vector2(1.15, 1.15)

## Kicks move him (a Gaoler shrugs them off): no stagger, no "too heavy".
func apply_knockback(impulse: Vector2, stun: float, _impact: bool = false) -> void:
	if state == State.DYING:
		return
	_apply_push(impulse * knock_scale, stun)

## Stuns barely hold him.
func _apply_push(impulse: Vector2, stun: float) -> void:
	super._apply_push(impulse, stun * 0.25)

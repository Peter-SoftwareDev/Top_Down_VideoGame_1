extends "res://scripts/Champion.gd"
## OATHBOUND: Oswin Garrow's sworn knights, in blackened plate and teal mantles. A champion's
## parry and footwork, and they hit harder.

func _ready() -> void:
	super._ready()
	pay_weight = 2.6
	max_health = 7
	health = max_health
	lunge_damage = 3

func _make_sprite() -> Node2D:
	var s := CharacterSprite.new()
	s.body = GUARD_FACES.pick_random()
	s.gear = {"head": 3, "torso": 3, "hands": 3, "feet": 3, "back": 3}
	s.dyes = {"head": [0.55, 0.2, 0.4, -1.0, 0.5], "torso": [0.55, 0.2, 0.4, -1.0, 0.5], "hands": [0.55, 0.2, 0.4, -1.0, 0.5],
		"feet": [0.55, 0.2, 0.4, -1.0, 0.5], "back": [0.48, 1.2, 0.9, 0.5, 0.16]}
	return s

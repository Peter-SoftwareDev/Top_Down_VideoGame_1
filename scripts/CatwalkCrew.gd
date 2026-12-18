extends Node
## The Pit Master's crew watch the catwalks (RottenPlank.gd): the show must go on. If broken
## catwalks leave anyone stranded mid-fight (you on the Cistern's island, or guards out there
## with no way to reach you) for STRANDED_TIME, they throw a new board down on the broken catwalk
## nearest you that bridges the gap: a chain rattle, a thud, dust. Another one after that if it
## still takes more than one board.
##
## Stranded means: you can't walk to a guard who's still in the fight, or you're cut off on a
## small part of the floor (less than SMALL_SHARE of it), between waves too (the racks, the cage).

const STRANDED_TIME := 3.0
const SMALL_SHARE := 0.35
const CHECK_EVERY := 0.25

## How long someone has been stranded.
var stranded_t := 0.0
## Boards thrown down so far (for the tests).
var relaid := 0
var _check_cd := 0.0

func _ready() -> void:
	add_to_group("catwalk_crew")

func _physics_process(delta: float) -> void:
	_check_cd -= delta
	if _check_cd > 0.0:
		return
	_check_cd = CHECK_EVERY
	var plank := _plank_to_lay()
	if plank == null:
		stranded_t = 0.0
		return
	stranded_t += CHECK_EVERY
	if stranded_t >= STRANDED_TIME:
		stranded_t = 0.0
		relaid += 1
		plank.relay()
		_check_cd = 1.0   # Give the nav grid time to take the new board in.

## The broken catwalk to lay a board on, if anyone's stranded right now (else null).
func _plank_to_lay() -> Node:
	var broken: Array = []
	for pl in get_tree().get_nodes_in_group("plank"):
		if pl.broken:
			broken.append(pl)
	if broken.is_empty():
		return null
	var game := get_tree().get_first_node_in_group("game")
	if game != null and (game.get("mode") != "combat" or game.get("descending") == true):
		return null
	var p := get_tree().get_first_node_in_group("player") as Node2D
	var nav := get_tree().get_first_node_in_group("nav")
	if p == null or p.is_dead or nav == null or not nav.ready_to_use:
		return null
	var reach: PackedByteArray = nav.reachable_from(p.global_position)
	if nav.cell_index(p.global_position) < 0:
		return null   # Mid-fall, or out on the water: wait until you're on your feet.
	var stranded := false
	var fighting := game == null or int(game.get("wave_alive")) > 0
	if fighting:
		for e in get_tree().get_nodes_in_group("enemy"):
			if e.is_dying():
				continue
			var i: int = nav.cell_index(e.global_position)
			if i >= 0 and reach[i] == 0:
				stranded = true
				break
	if not stranded:
		var mine := 0
		for b in reach:
			mine += b
		stranded = float(mine) < float(nav.open_count()) * SMALL_SHARE
	if not stranded:
		return null
	# A catwalk with one end on your side and the other across the gap, the nearest first.
	var best: Node = null
	var best_d := INF
	for pl in broken:
		var r: Rect2 = pl.area()
		var along := Vector2(r.size.x * 0.5 + 24.0, 0.0) if r.size.x >= r.size.y else Vector2(0.0, r.size.y * 0.5 + 24.0)
		var a: int = nav.cell_index(r.get_center() - along)
		var b: int = nav.cell_index(r.get_center() + along)
		var in_a := a >= 0 and reach[a] == 1
		var in_b := b >= 0 and reach[b] == 1
		if in_a == in_b:
			continue
		var d := p.global_position.distance_to(r.get_center())
		if d < best_d:
			best_d = d
			best = pl
	return best

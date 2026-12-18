extends Node2D
## One floor of the run: its map, and what the game needs to know about it.
##
## Each floor is its own scene in scenes/floors/ (laid out by tools/levels/floors.py,
## floor art baked by tools/pixelart/bake_floor.py). Main loads one at a time during the run;
## once the Pit Master falls, all four are loaded side by side and their gates open.
##
## Children: Floor, Hazards, Walls, Torches, Props (racks, crates, valves, coils, the floor's
## own machinery), Gates (sealed until the run is won) and the Cage (the lift between floors).

## Short id, matching the baked art: "prison", "cistern", "foundry", "arena".
@export var id: String = ""
## Shown on the descent card, e.g. "THE PENANCE CELLS".
@export var title: String = ""
@export var subtitle: String = ""
## Which floor of the run (1-4).
@export var depth: int = 1
@export var size: Vector2 = Vector2(2200, 2000)
## Where you stand when you arrive (inside the cage).
@export var start: Vector2 = Vector2(1100, 1000)
## Where waves come in: doorways and dark corners.
@export var spawns: PackedVector2Array = PackedVector2Array()
## The boss's home ground on this floor.
@export var boss_spot: Vector2 = Vector2.INF
## The Gaolwarden's cells: where his prisoners pour out.
@export var cells: PackedVector2Array = PackedVector2Array()
## The Sluice Mother's floods, in the order she opens them.
@export var floods: Array[Rect2] = []
## The Pit Master's kennels: where his hounds come in.
@export var kennels: PackedVector2Array = PackedVector2Array()
## Where this floor sits once every floor is joined up (in floors; see Main._connect_world).
@export var grid: Vector2i = Vector2i.ZERO

const AmbienceScript = preload("res://scripts/Ambience.gd")

func _ready() -> void:
	add_to_group("level")
	# The floor's own sounds (drips, wind, the furnaces...): see Ambience.FLOORS.
	var amb: Node2D = AmbienceScript.new()
	amb.name = "Ambience"
	amb.floor_id = id
	add_child(amb)

func ambience() -> Node:
	return get_node_or_null("Ambience")

func rect() -> Rect2:
	return Rect2(position, size)

func world(p: Vector2) -> Vector2:
	return p + position

func world_spawns() -> Array:
	var out := []
	for s in spawns:
		out.append(s + position)
	return out

func cage() -> Node:
	return get_node_or_null("Cage")

func gates() -> Array:
	var g := get_node_or_null("Gates")
	return g.get_children() if g != null else []

## The run is won: every gate on this floor opens.
func open_gates() -> void:
	for g in gates():
		g.open()

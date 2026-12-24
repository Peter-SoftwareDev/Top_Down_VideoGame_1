extends RefCounted
## What this run drew: the things that make it unlike the last one (Main.run_draw).
##
## RACKS: each floor stocks three of the eight weapons (one of each class: a sidearm, a
## two-hander, something ranged) and two of the five throwables. It would rather stock what you
## don't own and what the last floor didn't have, so the stock turns over as you go down.
##
## WARBANDS: each floor of the run is held by a different kind of enemy. From wave 3 its waves
## swap about half of the plain guards, and half of the other specialists, for the band's own,
## at the same total weight (Main.RESERVE_WEIGHT), so it's a different fight, not a harder one.
## After the victory a new band takes over with each step of the heat. Boss waves keep their
## own escorts.

const Arsenal = preload("res://scripts/Arsenal.gd")

const THROWABLES := 2

## Each band: who's in it (dealt in turn), the first floor (0-3) it can hold, its picture and a
## few words. The words describe; they aren't names.
const BANDS := {
	"pack": {"who": ["Hound"], "from": 0, "icon": "feet", "tint": Color(0.95, 0.7, 0.45), "say": "Hounds hold this floor"},
	"bows": {"who": ["Crossbowman"], "from": 0, "share": 0.35, "icon": "crossbow", "tint": Color(1.0, 0.85, 0.6), "say": "Crossbows hold this floor"},
	"shields": {"who": ["Shieldbearer"], "from": 0, "icon": "shield", "tint": Color(0.75, 0.85, 1.0), "say": "Shields hold this floor"},
	"gaolers": {"who": ["Gaoler"], "from": 1, "icon": "lock", "tint": Color(0.85, 0.75, 0.6), "say": "Gaolers hold this floor"},
	"furnace": {"who": ["FurnaceHand"], "from": 1, "icon": "flame", "tint": Color(1.0, 0.6, 0.3), "say": "Furnace hands hold this floor"},
	"rift": {"who": ["RiftTouched"], "from": 1, "icon": "riftshard", "tint": Color(0.6, 0.95, 0.9), "say": "The Rift-touched hold this floor"},
}
const FIRST_WAVE := 3
## A band is never more than this share of a wave (or its own "share"): the rest are guards and
## a few others.
const MAX_SHARE := 0.45
## The types a band can push out (champions and the other late fighters always stay).
const COMMON := ["Shieldbearer", "Crossbowman", "Hound", "Gaoler", "FurnaceHand", "RiftTouched"]

var rng := RandomNumberGenerator.new()
## The band on each floor, and then for each step of the heat.
var bands: Array[String] = []
## What the last floor stocked.
var last_stock: Array[String] = []

func _init() -> void:
	rng.randomize()

## The band holding stage `i` (floors 0-3, then one for each step of the heat).
func band(i: int) -> String:
	while bands.size() <= i:
		var f := bands.size()
		var options: Array = BANDS.keys().filter(func(b: String) -> bool:
			return int(BANDS[b].from) <= f and not bands.slice(maxi(f - 4, 0)).has(b))
		bands.append(String(options[rng.randi() % options.size()]))
	return bands[i]

# --- Racks ----------------------------------------------------------------------------------

## Choose what `racks` stock; the rest are taken away. Returns the items kept.
func stock(racks: Array, player: Node) -> Array[String]:
	var on_sale := {}   # item -> rack
	for r in racks:
		if r.kind == "weapon" or r.kind == "item":
			on_sale[r.item] = r
	var keep: Array[String] = []
	for c: String in Arsenal.CLASS_ORDER:
		keep.append_array(_pick((Arsenal.CLASSES[c] as Array).filter(func(w: String) -> bool: return on_sale.has(w)), 1, player))
	keep.append_array(_pick(on_sale.keys().filter(func(w: String) -> bool: return Arsenal.is_throwable(w)), THROWABLES, player))
	for item: String in on_sale:
		if not keep.has(item):
			on_sale[item].remove_from_group("rack")
			on_sale[item].queue_free()
	last_stock = keep
	return keep

## `n` of `options`: at random, but anything you own or saw on the last floor comes last.
func _pick(options: Array, n: int, player: Node) -> Array[String]:
	var ranked := []
	for o: String in options:
		var stale := (2.0 if player.owned.has(o) and not Arsenal.is_throwable(o) else 0.0) + (1.0 if last_stock.has(o) else 0.0)
		ranked.append([stale + rng.randf() * 0.9, o])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[String] = []
	for r: Array in ranked.slice(0, n):
		out.append(r[1])
	return out

# --- Warbands -------------------------------------------------------------------------------

static func type_of(sc: Variant) -> String:
	return (sc as PackedScene).resource_path.get_file().get_basename() if sc is PackedScene else ""

## `roster` as this band fights it. `weights`: Main.RESERVE_WEIGHT.
static func shape(roster: Array, band_id: String, wave: int, weights: Dictionary) -> Array:
	if wave < FIRST_WAVE or roster.any(func(sc: Variant) -> bool: return not sc is PackedScene):
		return roster   # The teaching waves, and the bosses with their own escorts.
	var who: Array = BANDS[band_id].who
	var out := []
	var freed := 0.0
	var seen := {}
	for sc: PackedScene in roster:
		var t := type_of(sc)
		seen[t] = int(seen.get(t, 0)) + 1
		var goes: bool = (t == "Enemy" or COMMON.has(t)) and not who.has(t) and int(seen[t]) % 2 == 0
		if goes:
			freed += float(weights.get(t, 1.0))
		else:
			out.append(sc)
	var mine := out.filter(func(sc: PackedScene) -> bool: return who.has(type_of(sc))).size()
	var k := 0
	while freed > 0.4:
		var next: String = who[k % who.size()]
		var share := float(mine + 1) / float(out.size() + 1)
		if share > float(BANDS[band_id].get("share", MAX_SHARE)) or float(weights.get(next, 1.0)) > freed + 0.5:
			next = "Enemy"
		else:
			mine += 1
			k += 1
		out.append(load("res://scenes/%s.tscn" % next))
		freed -= float(weights.get(next, 1.0))
	return out

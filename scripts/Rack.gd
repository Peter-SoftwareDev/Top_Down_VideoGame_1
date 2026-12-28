extends Node2D
## The Pit Master's racks: weapons, armour and supplies around the hall, bought with points.
## Stand at one and press F (interact). Open any time, even mid-wave; the good stuff
## is in risky spots (the bridge, a chasm's edge, beside the cistern).
##
##   weapon  one of each weapon, kept for the run once bought (the rack is then empty)
##   armour  a piece of gear, put on straight away (one per stand)
##   item    a throwable (wasps, grease, fire pot, Rift shard); restocks, carry up to 3
##   ammo    a bundle of bolts for the crossbow and bow; restocks
##   heal    bandages; restock

const Arsenal = preload("res://scripts/Arsenal.gd")
const Fx = preload("res://scripts/Fx.gd")
const Sfx = preload("res://scripts/Sfx.gd")
const GearPickup = preload("res://scripts/GearPickup.gd")
const Icons = preload("res://scripts/Icons.gd")

## The rack's category, by its pennant: weapons red, armour steel, throwables green,
## supplies (bandages, bolts) bone.
const PENNANT := {"weapon": Color(0.62, 0.16, 0.14), "armour": Color(0.45, 0.52, 0.62), "item": Color(0.3, 0.5, 0.28),
	"heal": Color(0.85, 0.82, 0.74), "ammo": Color(0.78, 0.64, 0.42)}

const REACH := 26.0
const AMMO_BUNDLE := 8
const HEAL_AMOUNT := 2

@export_enum("weapon", "armour", "item", "ammo", "heal") var kind: String = "weapon"
## Weapon or item id (see Arsenal.gd).
@export var item: String = "sword"
## For armour: which slot and tier.
@export var slot: String = "torso"
@export var tier: int = 2
@export var price: int = 0

var sold_out := false
var _t := 0.0
## Rings going out from the rack, so you notice it (the start of a break, a new floor).
var _ping := 0.0
var _lamp: PointLight2D
## The icon, price and glow: drawn unshaded, so they read even in the dark.
var _sign: Node2D

## The Brawler never takes up a weapon: his weapon racks hold throwables instead.
const BRAWLER_STOCK := ["grease", "firepot", "frostglass", "wasps"]

func _ready() -> void:
	add_to_group("rack")
	if kind == "weapon" and load("res://scripts/Player.gd").chosen_origin == "brawler" \
			and not Arsenal.is_throwable(item):
		kind = "item"
		item = BRAWLER_STOCK[absi(hash(String(name) + str(position))) % BRAWLER_STOCK.size()]
		price = 0
	z_index = 0   # Above the floor (which draws at 0, first), below characters.
	if price <= 0:
		price = default_price()
	# A small lantern on each rack so you can find them in the gloom.
	var lamp := PointLight2D.new()
	lamp.texture = Fx.radial_texture()
	lamp.texture_scale = 0.55
	lamp.energy = 0.7
	lamp.color = Color(1.0, 0.85, 0.6)
	lamp.position = Vector2(0, -10)
	add_child(lamp)
	_lamp = lamp
	_sign = Node2D.new()
	var mat := CanvasItemMaterial.new()
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_sign.material = mat
	_sign.draw.connect(_draw_sign)
	add_child(_sign)

## What it costs you right now (Patron takes 10% off per rank).
func cost() -> int:
	var p := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var off: int = p.upgrades.get("patron", 0) if p != null and "upgrades" in p else 0
	var m := _main() if is_inside_tree() else null
	var ps: float = m.price_scale() if m != null and m.has_method("price_scale") else 1.0
	return int(round(price * ps * (1.0 - 0.1 * off)))

func default_price() -> int:
	match kind:
		"weapon", "item":
			return Arsenal.WEAPONS[item].price
		"armour":
			return {1: 80, 2: 200, 3: 380}.get(tier, 200) + (60 if slot == "torso" else 0)
		"ammo":
			return 60
		"heal":
			return 100
	return 100

func title() -> String:
	match kind:
		"weapon":
			return Arsenal.WEAPONS[item].name
		"item":
			var m := _main() if is_inside_tree() else null
			var q: int = m.item_quality() if m != null and m.has_method("item_quality") else 0
			return (Arsenal.QUALITY_NAME[q] + " " if q > 0 else "") + Arsenal.WEAPONS[item].name
		"armour":
			var names: Dictionary = (load("res://scripts/Player.gd") as GDScript).GEAR_NAMES
			return names[slot][tier]
		"ammo":
			return "Bundle of %d bolts" % AMMO_BUNDLE
		"heal":
			return "Bandages (+%d health)" % HEAL_AMOUNT
	return "?"

func _main() -> Node:
	return get_tree().get_first_node_in_group("game")

## Why this can't be bought right now ("" if it can).
func blocked_reason(player: Node) -> String:
	if sold_out:
		return "sold out"
	match kind:
		"weapon":
			if player.owns(item):
				return "already yours"
		"item":
			if player.items.get(item, 0) >= player.max_items():
				return "carrying %d (max)" % player.max_items()
		"ammo":
			if player.bolts >= player.max_bolts:
				return "bolts full"
		"heal":
			if player.health >= player.max_health:
				return "at full health"
	var m := _main()
	if m != null and m.purse < cost():
		return "need %d more" % (cost() - m.purse)
	return ""

## The second line of the prompt: what it does for you.
func detail(player: Node) -> String:
	match kind:
		"weapon":
			var old: String = player.carried_in_class(Arsenal.weapon_class(item))
			if old != "" and old != item:
				var back := Arsenal.trade_in(old)
				return "Replaces your %s%s.  %s" % [Arsenal.WEAPONS[old].name, (" (+%d trade-in)" % back) if back > 0 else "", Arsenal.WEAPONS[item].desc]
			return "%s.  %s" % [Arsenal.CLASS_NAMES[Arsenal.weapon_class(item)], Arsenal.WEAPONS[item].desc]
		"item":
			return Arsenal.WEAPONS[item].desc
		"armour":
			return player.gear_change_text(slot, tier)
		"ammo":
			return "for the crossbow and bow (you have %d)" % player.bolts
	return ""

func buy(player: Node) -> bool:
	var m := _main()
	if m == null or blocked_reason(player) != "":
		if m != null and blocked_reason(player) != "":
			Fx.popup(player, player.global_position + Vector2(0, -44), blocked_reason(player), Color(0.85, 0.7, 0.6))
			Sfx.ui(self, "ui")
		return false
	var paid := cost()
	m.purse -= paid
	match kind:
		"weapon":
			player.give_weapon(item)
			sold_out = true
			var old: String = player.last_replaced
			if old != "":
				# The old one goes back on its rack (if it came from one here), half its price back.
				var back := Arsenal.trade_in(old)
				m.purse += back
				if back > 0:
					Fx.popup(player, player.global_position + Vector2(0, -70), "+%d trade-in" % back, Color(1.0, 0.85, 0.4))
				for r in get_tree().get_nodes_in_group("rack"):
					if r.kind == "weapon" and r.item == old:
						r.sold_out = false
						r.queue_redraw()
		"item":
			player.give_weapon(item, false)
		"armour":
			var old: int = player.equip(slot, tier)
			if old >= 0 and not (slot == "hands" and old == 0):
				var drop := GearPickup.new()
				drop.slot = slot
				drop.tier = old
				drop.position = global_position + Vector2(0, 34)
				get_parent().add_child.call_deferred(drop)
			sold_out = true
		"ammo":
			player.bolts = mini(player.bolts + AMMO_BUNDLE, player.max_bolts)
		"heal":
			player.health = mini(player.health + HEAL_AMOUNT, player.max_health)
			player.health_changed.emit(player.health, player.max_health)
	Fx.popup(player, player.global_position + Vector2(0, -50), "-%d  %s" % [paid, title()], Color(1.0, 0.85, 0.4))
	Sfx.ui(self, "coins")
	Fx.ring(self, global_position, 26.0, Color(1.0, 0.85, 0.4, 0.8))
	queue_redraw()
	return true

func _process(delta: float) -> void:
	_t += delta
	_ping = maxf(_ping - delta, 0.0)
	if _lamp != null:
		_lamp.energy = 1.0 if state() == "buy" else 0.55
	queue_redraw()
	if _sign != null:
		_sign.queue_redraw()

## "buy" (you can, now), "poor" (not enough points), "have" (yours already, or full), "sold".
func state() -> String:
	if sold_out:
		return "sold"
	var p := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if p == null:
		return "poor"
	var why := blocked_reason(p)
	if why == "":
		return "buy"
	return "poor" if why.begins_with("need") else "have"

## Send rings out from the rack for a moment (it's worth a look).
func ping() -> void:
	_ping = 1.6

## The rack itself: two posts, a beam, a base, and the pennant of its kind.
func _draw() -> void:
	var wood := Color(0.36, 0.25, 0.16)
	draw_rect(Rect2(-19, -34, 4, 36), wood.darkened(0.25))
	draw_rect(Rect2(15, -34, 4, 36), wood.darkened(0.25))
	draw_rect(Rect2(-22, -36, 44, 5), wood)
	draw_rect(Rect2(-22, -1, 44, 4), wood.darkened(0.1))
	var pc: Color = PENNANT.get(kind, Color(0.6, 0.5, 0.4))
	var wave := sin(_t * 2.4) * 1.2
	draw_colored_polygon(PackedVector2Array([Vector2(-19, -34), Vector2(-9 + wave, -31), Vector2(-19, -26)]), pc)

## The sign: what's on offer (its icon, large), its price with a coin, and how it stands.
func _draw_sign() -> void:
	var st := state()
	var at := Vector2(0, -17)
	if _ping > 0.0:
		for k in 2:
			var f := fmod(1.6 - _ping + k * 0.5, 1.0)
			_sign.draw_arc(at, 16.0 + f * 30.0, 0.0, TAU, 32, Color(1.0, 0.85, 0.4, (1.0 - f) * 0.8), 2.5)
	if st == "sold":
		return
	if st == "buy":
		var glow := 0.45 + sin(_t * 3.5) * 0.2
		_sign.draw_circle(at, 15.0, Color(1.0, 0.82, 0.4, 0.16 + 0.08 * sin(_t * 3.5)))
		_sign.draw_arc(at, 16.0, 0.0, TAU, 28, Color(1.0, 0.85, 0.4, glow), 2.0)
	var tint := Color.WHITE if st == "buy" else Color(0.55, 0.55, 0.58, 0.9)
	Icons.draw(_sign, Icons.for_item(kind, item, slot), at, 1.0, tint)
	if kind == "armour":
		for k in clampi(tier, 1, 3):   # Pips for how good it is.
			_sign.draw_rect(Rect2(-6 + k * 5, -5, 3, 3), Color(1.0, 0.85, 0.45) if st == "buy" else Color(0.5, 0.48, 0.45))
	# The price: a coin and the number (red if you can't pay, a tick if it's yours).
	var font := ThemeDB.fallback_font
	if st == "have":
		_sign.draw_circle(Vector2(0, 11), 6.0, Color(0.1, 0.08, 0.06, 0.85))
		_sign.draw_polyline(PackedVector2Array([Vector2(-3, 11), Vector2(-1, 13.5), Vector2(3.5, 8)]), Color(0.55, 0.95, 0.5), 2.0)
		return
	var tag := "%d" % cost()
	var w := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 14.0
	_sign.draw_rect(Rect2(-w * 0.5 - 2, 5, w + 4, 13), Color(0.1, 0.08, 0.06, 0.88))
	Icons.draw(_sign, "coin", Vector2(-w * 0.5 + 5, 11.5), 0.42)
	_sign.draw_string(font, Vector2(-w * 0.5 + 11, 16), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(1.0, 0.85, 0.4) if st == "buy" else Color(0.95, 0.45, 0.4))

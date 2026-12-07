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

func _ready() -> void:
	add_to_group("rack")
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

## What it costs you right now (Patron takes 10% off per rank).
func cost() -> int:
	var p := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	var off: int = p.upgrades.get("patron", 0) if p != null and "upgrades" in p else 0
	return int(round(price * (1.0 - 0.1 * off)))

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
		"weapon", "item":
			return Arsenal.WEAPONS[item].name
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
	queue_redraw()

func _draw() -> void:
	# A plank frame on two posts, with what's on offer hung on it.
	var wood := Color(0.36, 0.25, 0.16)
	draw_rect(Rect2(-16, -22, 3, 26), wood.darkened(0.2))
	draw_rect(Rect2(13, -22, 3, 26), wood.darkened(0.2))
	draw_rect(Rect2(-18, -22, 36, 4), wood)
	draw_rect(Rect2(-18, -2, 36, 3), wood.darkened(0.1))
	if not sold_out:
		_draw_goods()
		var glow := 0.3 + sin(_t * 3.0) * 0.12
		draw_arc(Vector2(0, -8), 22.0, 0.0, TAU, 24, Color(1.0, 0.85, 0.4, glow), 1.5)
	# Price tag (or SOLD).
	var font := ThemeDB.fallback_font
	var tag := "SOLD" if sold_out else "%d" % cost()
	var w := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_rect(Rect2(-w * 0.5 - 3, 6, w + 6, 13), Color(0.1, 0.08, 0.06, 0.85))
	draw_string(font, Vector2(-w * 0.5, 16), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.85, 0.4) if not sold_out else Color(0.6, 0.55, 0.5))

func _draw_goods() -> void:
	var steel := Color(0.8, 0.82, 0.86)
	var iron := Color(0.5, 0.52, 0.58)
	var wood := Color(0.5, 0.36, 0.22)
	match item if kind == "weapon" or kind == "item" else kind:
		"sword":
			draw_line(Vector2(0, -18), Vector2(0, 2), steel, 3.0); draw_line(Vector2(-5, -14), Vector2(5, -14), wood, 2.0)
		"pike":
			draw_line(Vector2(-14, -4), Vector2(12, -18), wood, 2.0); draw_line(Vector2(12, -18), Vector2(17, -21), steel, 3.0)
		"maul":
			draw_line(Vector2(0, -16), Vector2(0, 2), wood, 3.0); draw_rect(Rect2(-7, -19, 14, 6), iron)
		"skillet":
			draw_circle(Vector2(-2, -10), 7.0, Color(0.16, 0.15, 0.15)); draw_line(Vector2(5, -10), Vector2(14, -10), wood, 3.0)
		"flail":
			draw_line(Vector2(-8, -18), Vector2(-8, -8), wood, 3.0)
			for i in 4:
				draw_circle(Vector2(-8 + i * 3, -7 + i * 2), 1.2, Color(0.6, 0.6, 0.62))
			draw_circle(Vector2(6, 0), 5.0, iron)
		"crossbow":
			draw_line(Vector2(0, -18), Vector2(0, 0), wood, 3.0); draw_line(Vector2(-9, -14), Vector2(9, -14), wood.lightened(0.2), 2.0)
		"bow":
			draw_arc(Vector2(4, -9), 11.0, PI * 0.6, PI * 1.4, 10, wood, 2.0); draw_line(Vector2(-1, -19), Vector2(-1, 1), Color(0.9, 0.88, 0.8), 1.0)
		"sling":
			draw_line(Vector2(-6, -18), Vector2(0, -6), Color(0.7, 0.6, 0.45), 1.0); draw_line(Vector2(6, -18), Vector2(0, -6), Color(0.7, 0.6, 0.45), 1.0); draw_circle(Vector2(0, -5), 3.0, Color(0.62, 0.6, 0.56))
		"wasps":
			draw_circle(Vector2(0, -9), 7.0, Color(0.75, 0.6, 0.3)); draw_rect(Rect2(-4, -18, 8, 3), Color(0.5, 0.4, 0.3))
			for k in 4:
				draw_circle(Vector2(-6, -10) + Vector2.from_angle(_t * 7.0 + k * 1.6) * 9.0, 1.0, Color(0.95, 0.8, 0.15))
		"grease":
			draw_rect(Rect2(-7, -16, 14, 14), Color(0.42, 0.34, 0.22)); draw_rect(Rect2(-6, -15, 12, 4), Color(0.7, 0.66, 0.4))
		"firepot":
			draw_circle(Vector2(0, -9), 7.0, Color(0.55, 0.3, 0.18)); draw_rect(Rect2(-3, -18, 6, 3), Color(0.85, 0.8, 0.7))
			draw_circle(Vector2(1, -21), 2.0 + sin(_t * 18.0) * 0.6, Color(1.0, 0.6, 0.2))
		"riftshard":
			draw_colored_polygon(PackedVector2Array([Vector2(0, -20), Vector2(6, -10), Vector2(0, 0), Vector2(-6, -10)]), Color(0.25, 0.6, 0.53))
			draw_line(Vector2(0, -18), Vector2(0, -2), Color(0.56, 0.88, 0.78, 0.6 + 0.4 * sin(_t * 9.0)), 1.5)
		"armour":
			var c: Color = GearPickup.TIER_COLORS[clampi(tier, 0, 3)]
			draw_rect(Rect2(-8, -18, 16, 15), c.darkened(0.25)); draw_rect(Rect2(-8, -18, 16, 4), c)
		"ammo":
			for i in 4:
				draw_line(Vector2(-8 + i * 5, -18), Vector2(-8 + i * 5, -3), Color(0.85, 0.7, 0.45), 2.0)
		"heal":
			draw_rect(Rect2(-7, -17, 14, 12), Color(0.85, 0.82, 0.75)); draw_rect(Rect2(-2, -15, 4, 8), Color(0.8, 0.2, 0.2)); draw_rect(Rect2(-5, -12, 10, 2), Color(0.8, 0.2, 0.2))

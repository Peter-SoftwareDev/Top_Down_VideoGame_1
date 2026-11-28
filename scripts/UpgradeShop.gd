extends CanvasLayer
## Between waves: spend your points. Four upgrades on offer, buy as many as you can
## afford (or save up), reroll for a price, then start the next wave. Pauses the game.
## Points come from kills; style pays: pit/water kills x3, crushes and friendly fire x2,
## chains add more (see Main.gd).

signal bought(id: String)
signal closed

const POOL := {
	"sword": {"title": "Gaolwarden's sword", "kind": "WEAPON", "price": 350, "desc": "A three-hit combo. The third hit is a\nspinning finisher that throws guards."},
	"maul": {"title": "Iron maul", "kind": "WEAPON", "price": 450, "desc": "One slow, brutal swing. Huge knockback\nand it smashes straight through shields."},
	"pike": {"title": "Pike", "kind": "WEAPON", "price": 350, "desc": "Long reach in a narrow line. Skewers\neveryone in front of you, keeps them away."},
	"boots": {"title": "Hobnailed boots", "kind": "KICK", "price": 250, "desc": "Kick 40% harder and carry one more\nkick charge.", "max": 2},
	"collar": {"title": "Iron collar", "kind": "DEFENCE", "price": 200, "desc": "+1 armour point: absorbs a hit.\nArmour refills after every wave.", "max": 3},
	"hearty": {"title": "Hearty", "kind": "DEFENCE", "price": 250, "desc": "+1 maximum health, and heal 2.", "max": 3},
	"riposte": {"title": "Riposte", "kind": "SKILL", "price": 300, "desc": "Parries also deal 2 damage and throw\nthe attacker back hard.", "max": 1},
	"drop": {"title": "Feed the Drop", "kind": "SKILL", "price": 250, "desc": "Every pit or water kill heals 1.", "max": 1},
	"step": {"title": "Quick step", "kind": "SKILL", "price": 200, "desc": "Dodge cooldown 40% shorter.", "max": 1},
	"mend": {"title": "Field dressing", "kind": "HEAL", "price": 150, "desc": "Heal to full health now."},
}
const OFFERS := 4
## Each copy of the same upgrade costs this much more than the last.
const REPEAT_MULT := 1.5
const REROLL_BASE := 40

var main: Node
var player: Node
var options: Array = []
var sold := {}
var reroll_cost := REROLL_BASE
var _ui: Control

## Upgrades the player can still take (never the weapon already in hand), shuffled.
static func roll(p: Node, count: int = OFFERS) -> Array:
	var eligible := []
	for id in POOL:
		var info: Dictionary = POOL[id]
		if info.kind == "WEAPON" and p.weapon == id:
			continue
		if info.has("max") and p.upgrades.get(id, 0) >= info.max:
			continue
		if id == "mend" and p.health >= p.max_health:
			continue
		eligible.append(id)
	eligible.shuffle()
	return eligible.slice(0, count)

static func price_of(id: String, p: Node) -> int:
	var n: int = p.upgrades.get(id, 0)
	return int(round(POOL[id].price * pow(REPEAT_MULT, n) / 10.0)) * 10

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	if options.is_empty():
		options = roll(player)
	_build()

func _build() -> void:
	if _ui != null:
		_ui.queue_free()
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	column.add_child(_label("Wave %d cleared" % main.wave, 30, Color(0.95, 0.92, 0.85)))
	column.add_child(_label("Points to spend:  %d" % main.purse, 22, Color(1.0, 0.85, 0.4)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	for i in options.size():
		var id: String = options[i]
		var info: Dictionary = POOL[id]
		var cost := price_of(id, player)
		var b := Button.new()
		b.custom_minimum_size = Vector2(250, 180)
		b.add_theme_font_size_override("font_size", 14)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var note := ""
		if info.kind == "WEAPON":
			note = "\n(replaces your %s)" % player.WEAPONS[player.weapon].name.to_lower()
		if sold.has(i):
			b.text = "[%d]  %s\n\nBOUGHT" % [i + 1, info.title]
			b.disabled = true
		else:
			var afford: bool = cost <= main.purse
			var price_line := "%d points" % cost if afford else "%d points  (need %d more)" % [cost, cost - main.purse]
			b.text = "[%d]  %s\n%s\n\n%s%s\n\n%s" % [i + 1, info.title, info.kind, info.desc, note, price_line]
			b.disabled = not afford
		b.pressed.connect(buy.bind(i))
		row.add_child(b)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 14)
	column.add_child(bottom)
	var rr := Button.new()
	rr.text = "[Q]  Reroll offers  (%d)" % reroll_cost
	rr.custom_minimum_size = Vector2(240, 44)
	rr.disabled = reroll_cost > main.purse
	rr.pressed.connect(reroll)
	bottom.add_child(rr)
	var go := Button.new()
	go.text = "[Space]  Next wave"
	go.custom_minimum_size = Vector2(240, 44)
	go.pressed.connect(finish)
	bottom.add_child(go)
	# Mouse or keys only: no keyboard focus, so Space can't buy a card by accident.
	for btn in [rr, go] + row.get_children():
		btn.focus_mode = Control.FOCUS_NONE
		_style(btn)
	column.add_child(_label("Unspent points carry over. Pit and water kills pay x3, crushes x2, and chains pay more.", 14, Color(0.6, 0.58, 0.54)))

## Solid cards: bright when you can buy, dim when you can't.
func _style(b: Button) -> void:
	var states := {"normal": Color(0.16, 0.15, 0.13), "hover": Color(0.26, 0.23, 0.17),
		"pressed": Color(0.32, 0.27, 0.18), "disabled": Color(0.08, 0.08, 0.09)}
	for st in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[st]
		box.border_color = Color(0.75, 0.62, 0.35) if st != "disabled" else Color(0.22, 0.22, 0.24)
		box.set_border_width_all(2)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(12)
		b.add_theme_stylebox_override(st, box)
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.8))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.44, 0.42))

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

## Buy offer i. Returns false if it's sold or you can't afford it.
func buy(i: int) -> bool:
	if i < 0 or i >= options.size() or sold.has(i):
		return false
	var id: String = options[i]
	var cost := price_of(id, player)
	if cost > main.purse:
		return false
	main.purse -= cost
	sold[i] = true
	bought.emit(id)
	_build()
	return true

func reroll() -> bool:
	if reroll_cost > main.purse:
		return false
	main.purse -= reroll_cost
	reroll_cost += REROLL_BASE
	options = roll(player)
	sold.clear()
	_build()
	return true

func finish() -> void:
	closed.emit()
	queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var i: int = event.keycode - KEY_1
	if i >= 0 and i < options.size():
		buy(i)
	elif event.physical_keycode == KEY_Q:
		reroll()
	elif event.physical_keycode == KEY_SPACE or event.physical_keycode == KEY_ENTER:
		finish()
	else:
		return
	get_viewport().set_input_as_handled()

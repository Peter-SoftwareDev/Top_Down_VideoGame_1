extends CanvasLayer
## Between waves: pick one of three upgrades. Pauses the game while open.

signal chosen(id: String)

const POOL := {
	"sword": {"title": "Gaolwarden's sword", "kind": "WEAPON", "desc": "A three-hit combo. The third hit is a heavy\nfinisher that throws guards across the room."},
	"maul": {"title": "Iron maul", "kind": "WEAPON", "desc": "One slow, brutal swing. Huge knockback\nand it smashes straight through shields."},
	"pike": {"title": "Pike", "kind": "WEAPON", "desc": "Long reach in a narrow line. Skewers\neveryone in front of you, keeps them away."},
	"boots": {"title": "Hobnailed boots", "kind": "KICK", "desc": "Kick 40% harder and carry one more\nkick charge.", "max": 2},
	"collar": {"title": "Iron collar", "kind": "DEFENCE", "desc": "+1 armour point: absorbs a hit.\nArmour refills after every wave.", "max": 3},
	"hearty": {"title": "Hearty", "kind": "DEFENCE", "desc": "+1 maximum health, and heal 2.", "max": 3},
	"riposte": {"title": "Riposte", "kind": "SKILL", "desc": "Parries also deal 2 damage and throw\nthe attacker back hard.", "max": 1},
	"drop": {"title": "Feed the Drop", "kind": "SKILL", "desc": "Every pit or water kill heals 1.", "max": 1},
	"step": {"title": "Quick step", "kind": "SKILL", "desc": "Dodge cooldown 40% shorter.", "max": 1},
	"mend": {"title": "Field dressing", "kind": "HEAL", "desc": "Heal to full health now."},
}

var options: Array = []

## Three different upgrades the player can still take (never the weapon already in hand).
static func roll(player: Node) -> Array:
	var eligible := []
	for id in POOL:
		var info: Dictionary = POOL[id]
		if info.kind == "WEAPON" and player.weapon == id:
			continue
		if info.has("max") and player.upgrades.get(id, 0) >= info.max:
			continue
		if id == "mend" and player.health >= player.max_health:
			continue
		eligible.append(id)
	eligible.shuffle()
	return eligible.slice(0, 3)

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	center.add_child(column)
	column.add_child(_label("Choose an upgrade", 30, Color(0.95, 0.92, 0.85)))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	for i in options.size():
		var info: Dictionary = POOL[options[i]]
		var b := Button.new()
		b.custom_minimum_size = Vector2(300, 170)
		b.text = "[%d]  %s\n%s\n\n%s" % [i + 1, info.title, info.kind, info.desc]
		b.add_theme_font_size_override("font_size", 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_pick.bind(i))
		row.add_child(b)
		if i == 0:
			b.grab_focus.call_deferred()
	column.add_child(_label("Click a card or press 1, 2 or 3.", 14, Color(0.6, 0.58, 0.54)))

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var i: int = event.keycode - KEY_1
		if i >= 0 and i < options.size():
			_pick(i)

func _pick(i: int) -> void:
	chosen.emit(options[i])
	queue_free()

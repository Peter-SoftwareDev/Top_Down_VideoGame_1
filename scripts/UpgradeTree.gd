extends CanvasLayer
## Between waves: spend points on upgrade trees. Each tree is a chain of small steps;
## some steps are forks where you take ONE of two options for the rest of the run.
## Weapons have their own track: once a weapon's mastery (kills with it) is high enough,
## its next level can be bought here, and level IV is a fork between two versions.
## Weapons themselves are bought from the racks on the map, not here.
## It doesn't pause the game: you can walk about behind it (attacks wait until it's closed),
## but the break before the next wave waits while it's open (playtest: too little time to
## read and choose). Ready starts the wave; Tab closes and reopens it.

const Sfx = preload("res://scripts/Sfx.gd")

const Arsenal = preload("res://scripts/Arsenal.gd")
const WaveMods = preload("res://scripts/WaveMods.gd")
const Icons = preload("res://scripts/Icons.gd")
const RISK := Color(0.85, 0.35, 0.3)
var _mods_total: Label

signal bought(id: String)
signal closed

## A node is {id, name, desc, price, tier}, plus optional:
##   ranks    bought more than once (price is then a list, one per rank): small, steady gains
##   capstone the big new ability at the end of a tree. One per boss you've beaten (the player's
##            capstone_slots, at most four): beat a boss, earn another.
## A fork is {"fork": [node, node]}: take one and the other closes for the run.
## A step opens once you own at least one rank of the step above it, and deeper tiers open
## only as the run goes on (see TIER_WAVE): you can't rush a tree on the first floor.
const TIER_WAVE := {1: 0, 2: 2, 3: 6, 4: 11, 5: 16}
## Tier V, the last floor and beyond: a new perk in each tree (no capstone needed above it),
## then a mastery you can buy again and again, each rank dearer ("repeat": price is
## {base, step}: base + step x ranks owned).
## Late in a run every fork opens up: after wave BOTH_WAVE you may take the other side too, at a
## price that climbs with each one you take. So the trees go on giving new abilities, not just
## masteries, long after the first pass through them.
const BOTH_WAVE := 30
const BOTH_PRICE := {"base": 1200, "step": 600}
const TREES := [
	{"title": "KICK", "sub": "your kick", "nodes": [
		{"id": "kick1", "name": "Stronger kick", "desc": "+17% kick force per rank.", "price": [120, 190, 280], "ranks": 3, "tier": 1},
		{"fork": [
			{"id": "hobnails", "name": "Hobnails", "desc": "Kicks hit for 1 and stun twice as long.", "price": 340, "tier": 2},
			{"id": "mule", "name": "Mule kick", "desc": "Kick 60% harder: launch them across the room.", "price": 340, "tier": 2}]},
		{"id": "charge", "name": "Spare boots", "desc": "+1 kick charge per rank.", "price": [260, 420], "ranks": 2, "tier": 2},
		{"fork": [
			{"id": "sweep", "name": "Sweep", "desc": "Kick a half circle around you.", "price": 450, "tier": 3},
			{"id": "wallslam", "name": "Wall slam", "desc": "Anyone slammed into a wall takes a wound and stays down twice as long.", "price": 450, "tier": 3}]},
		{"fork": [
			{"id": "chargekick", "name": "Haymaker", "desc": "NEW: hold kick to wind up (up to 1 s), release for up to 2.5x force that smashes shields and wounds.", "price": 750, "tier": 4, "capstone": true},
			{"id": "earthshaker", "name": "Earthshaker", "desc": "NEW: a kick that hits nobody stamps the ground: everyone close is knocked off their feet.", "price": 750, "tier": 4, "capstone": true}]},
		{"id": "thunderfoot", "name": "Thunderfoot", "desc": "+1 kick charge, and your charges come back 30% faster.", "price": 900, "tier": 5},
		{"id": "kickmastery", "name": "Kick mastery", "desc": "+6% kick force per rank. No limit.", "price": {"base": 500, "step": 200}, "ranks": 99, "repeat": true, "tier": 5},
	]},
	{"title": "SURVIVE", "sub": "staying alive", "nodes": [
		{"id": "hearty", "name": "Hearty", "desc": "+1 max health and heal 2, per rank.", "price": [150, 260, 400], "ranks": 3, "tier": 1},
		{"id": "step", "name": "Quick step", "desc": "Dodge cooldown 20% shorter per rank.", "price": [170, 290], "ranks": 2, "tier": 1},
		{"fork": [
			{"id": "ironskin", "name": "Iron skin", "desc": "+1 armour, refilled every wave.", "price": 350, "tier": 2},
			{"id": "secondwind", "name": "Second wind", "desc": "Once a wave, a killing blow leaves you on 1.", "price": 350, "tier": 2}]},
		{"id": "dressing", "name": "Field dressing", "desc": "Heal 1 at the end of every wave.", "price": 400, "tier": 3},
		{"fork": [
			{"id": "shadowstep", "name": "Shadow step", "desc": "Dodge through guards; they stumble.", "price": 450, "tier": 3},
			{"id": "rollkick", "name": "Roll kick", "desc": "Every dodge ends in a free kick.", "price": 450, "tier": 3}]},
		{"fork": [
			{"id": "laststand", "name": "Last stand", "desc": "NEW: on your last point of health you hit twice as hard and move 25% faster.", "price": 700, "tier": 4, "capstone": true},
			{"id": "doubledodge", "name": "Double dodge", "desc": "NEW: two dodges back to back before the cooldown.", "price": 700, "tier": 4, "capstone": true}]},
		{"id": "unbreakable", "name": "Unbreakable", "desc": "+2 max health, and heal 2 at the end of every wave.", "price": 900, "tier": 5},
		{"id": "toughness", "name": "Toughness", "desc": "+1 max health per rank. No limit.", "price": {"base": 600, "step": 300}, "ranks": 99, "repeat": true, "tier": 5},
	]},
	{"title": "CROWD", "sub": "points and style", "nodes": [
		{"id": "showman", "name": "Showman", "desc": "Kill chains last 1 s longer per rank.", "price": [130, 220], "ranks": 2, "tier": 1},
		{"id": "patron", "name": "Patron", "desc": "Everything on the racks 10% cheaper per rank.", "price": [200, 330], "ranks": 2, "tier": 1},
		{"fork": [
			{"id": "bloodsport", "name": "Bloodsport", "desc": "+50% points for pit, water and crush kills.", "price": 350, "tier": 2},
			{"id": "interest", "name": "Purse interest", "desc": "Unspent points grow 10% each wave (at most +50).", "price": 350, "tier": 2}]},
		{"id": "encore", "name": "Encore", "desc": "The crowd's demands pay double.", "price": 400, "tier": 3},
		{"fork": [
			{"id": "drop", "name": "Feed the Drop", "desc": "Every pit or water kill heals 1.", "price": 450, "tier": 3},
			{"id": "gifts", "name": "Gifts from the stands", "desc": "Meet a demand and the crowd throws you a throwable.", "price": 450, "tier": 3}]},
		{"fork": [
			{"id": "favourite", "name": "Crowd favourite", "desc": "NEW: once per floor, a killing blow leaves you standing on 2 (the crowd won't let you die).", "price": 750, "tier": 4, "capstone": true},
			{"id": "showstopper", "name": "Showstopper", "desc": "NEW: every 5-kill chain refills your kicks and dodge and readies a critical hit.", "price": 750, "tier": 4, "capstone": true}]},
		{"id": "legend", "name": "Legend of the Pit", "desc": "Every kill pays 25% more.", "price": 900, "tier": 5},
		{"id": "fame", "name": "Fame", "desc": "Every kill pays 6% more per rank. No limit.", "price": {"base": 500, "step": 200}, "ranks": 99, "repeat": true, "tier": 5},
	]},
	{"title": "ELEMENTS", "sub": "fire, steam, lightning", "nodes": [
		{"id": "asbestos", "name": "Asbestos", "desc": "Burning hurts you 35% less often per rank.", "price": [150, 250], "ranks": 2, "tier": 1},
		{"id": "pyromaniac", "name": "Pyromaniac", "desc": "Fire and steam kills pay like falls: x2.5 instead of x1.75.", "price": 300, "tier": 2},
		{"fork": [
			{"id": "kindling", "name": "Kindling", "desc": "Kick a burning guard and the fire bursts out around him.", "price": 400, "tier": 2},
			{"id": "insulated", "name": "Insulated", "desc": "Rift lightning never shocks you.", "price": 400, "tier": 2}]},
		{"id": "bandolier", "name": "Bandolier", "desc": "Carry 1 more of each throwable per rank (3 -> 5).", "price": [300, 450], "ranks": 2, "tier": 3},
		{"fork": [
			{"id": "stormcaller", "name": "Stormcaller", "desc": "NEW: every 4th kill calls Rift lightning down on the nearest guard.", "price": 750, "tier": 4, "capstone": true},
			{"id": "flametipped", "name": "Flame-tipped", "desc": "NEW: every bow and crossbow shot flies alight.", "price": 750, "tier": 4, "capstone": true}]},
		{"id": "stormheart", "name": "Elemental fury", "desc": "A kill by fire, steam, lightning, a pit or water gives you back a kick charge.", "price": 900, "tier": 5},
		{"id": "elementalist", "name": "Elementalist", "desc": "Fire, steam and lightning kills pay 8% more per rank. No limit.", "price": {"base": 500, "step": 200}, "ranks": 99, "repeat": true, "tier": 5},
	]},
]

## The Brawler's own tree (Player.ORIGINS): it stands in for CROWD (ORIGIN_TREES).
const GRAPPLE := {"title": "GRAPPLE", "sub": "grabs and throws", "nodes": [
	{"id": "grip", "name": "Iron grip", "desc": "Hold a guard 40% longer per rank.", "price": [120, 200], "ranks": 2, "tier": 1},
	{"id": "knuckles", "name": "Hard knuckles", "desc": "Punches knock guards off their feet 50% faster per rank.", "price": [150, 260], "ranks": 2, "tier": 1},
	{"fork": [
		{"id": "heave", "name": "Heave", "desc": "Throws fly 40% harder.", "price": 340, "tier": 2},
		{"id": "bowling", "name": "Bowling", "desc": "A guard you throw hurts everyone he hits for 2.", "price": 340, "tier": 2}]},
	{"id": "grapplers", "name": "Old tricks", "desc": "+2 throws a guard before NO GRIP, per rank.", "price": [300, 450], "ranks": 2, "tier": 3},
	{"fork": [
		{"id": "piledriver", "name": "Piledriver", "desc": "Suplex hits for 3 and floors a wider ring.", "price": 450, "tier": 3},
		{"id": "headbutt", "name": "Headbutt", "desc": "Grab at a guard on his feet: a headbutt knocks him off them.", "price": 450, "tier": 3}]},
	{"fork": [
		{"id": "titangrip", "name": "Titan grip", "desc": "NEW: grab guards straight off their feet (never bosses).", "price": 750, "tier": 4, "capstone": true},
		{"id": "rampage", "name": "Rampage", "desc": "NEW: throw a guard into another, or a wall, and get a kick charge back.", "price": 750, "tier": 4, "capstone": true}]},
	{"id": "ironclinch", "name": "Iron clinch", "desc": "Guards you hold never break free.", "price": 900, "tier": 5},
	{"id": "grapplemastery", "name": "Grapple mastery", "desc": "+6% throw force per rank. No limit.", "price": {"base": 500, "step": 200}, "ranks": 99, "repeat": true, "tier": 5},
]}
## Origin: [index in TREES it replaces, its tree].
const ORIGIN_TREES := {"brawler": [2, GRAPPLE]}

## The four trees this player sees (an origin swaps one for its own).
static func trees_for(p: Node) -> Array:
	var out: Array = TREES.duplicate()
	var o = p.get("origin_id") if p != null else null
	if o != null and ORIGIN_TREES.has(o):
		out[ORIGIN_TREES[o][0]] = ORIGIN_TREES[o][1]
	return out

const GOLD := Color(0.75, 0.62, 0.35)
const GREEN := Color(0.45, 0.75, 0.45)
const CAPSTONE := Color(0.85, 0.5, 0.95)

var main: Node
var player: Node
var _ui: Control
var _timer_label: Label

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	load("res://scripts/Pad.gd").menus_on_dpad(true)   # The stick walks you; the d-pad picks tiles.
	_build()

func _exit_tree() -> void:
	load("res://scripts/Pad.gd").menus_on_dpad(false)

static func ranks_of(option: Dictionary) -> int:
	return option.get("ranks", 1)

## The price of the next rank of `option` for this player.
static func next_price(p: Node, option: Dictionary) -> int:
	if rival_taken(p, option.id) and p.upgrades.get(option.id, 0) == 0:
		return int(BOTH_PRICE.base) + int(BOTH_PRICE.step) * both_taken(p)
	var pr = option.price
	if pr is Dictionary:   # A mastery: dearer each rank.
		return int(pr.base) + int(pr.step) * int(p.upgrades.get(option.id, 0))
	if pr is Array:
		return pr[clampi(p.upgrades.get(option.id, 0), 0, pr.size() - 1)]
	return pr

## The state of one option: "owned" (every rank), "other" (the other branch was taken),
## "capstone" (every capstone slot is used: beat another boss), "locked" (take the step above first),
## "tier" (not this early in the run), or "open". (`wave` left out: as in the early game.)
static func node_state(p: Node, tree: Dictionary, index: int, option: Dictionary, wave: int = 999) -> String:
	var id: String = option.id
	if p.upgrades.get(id, 0) >= ranks_of(option):
		return "owned"
	if rival_taken(p, id):
		return "open" if wave >= BOTH_WAVE and wave < 999 else "other"   # (A second capstone needs no slot.)
	if option.get("capstone", false) and p.upgrades.has(id) == false and capstones_taken(p).size() >= capstone_slots(p):
		return "capstone"
	if index > 0 and not _step_taken(p, _step_before(tree, index)):
		return "locked"
	if wave < TIER_WAVE.get(option.get("tier", 1), 0):
		return "tier"
	return "open"

## Has the other side of this upgrade's fork been taken?
static func rival_taken(p: Node, id: String) -> bool:
	var f := find_option(id)
	if f.is_empty():
		return false
	var step: Dictionary = f[0].nodes[f[1]]
	if step.has("fork"):
		for o in step.fork:
			if o.id != id and p.upgrades.has(o.id):
				return true
	return false

## How many forks you hold both sides of.
static func both_taken(p: Node) -> int:
	var n := 0
	for t in trees_for(p):
		for step in t.nodes:
			if step.has("fork") and step.fork.all(func(o: Dictionary) -> bool: return p.upgrades.has(o.id)):
				n += 1
	return n

## The capstones you've taken this run.
static func capstones_taken(p: Node) -> Array:
	var out := []
	for t in trees_for(p):
		for step in t.nodes:
			for o in (step.fork if step.has("fork") else [step]):
				if o.get("capstone", false) and p.upgrades.has(o.id):
					out.append(o.id)
	return out

## How many capstones you may take: one per boss beaten, at most MAX_CAPSTONES.
const MAX_CAPSTONES := 4
static func capstone_slots(p: Node) -> int:
	var n = p.get("capstone_slots")
	return clampi(int(n) if n != null else 0, 0, MAX_CAPSTONES)

## The step that has to be taken before step `index`: the one above it, passing over a capstone
## (capstones are earned from bosses; what's below one doesn't wait for it).
static func _step_before(tree: Dictionary, index: int) -> Dictionary:
	var i := index - 1
	while i > 0 and _is_capstone_step(tree.nodes[i]):
		i -= 1
	return tree.nodes[i]

static func _is_capstone_step(step: Dictionary) -> bool:
	for o in (step.fork if step.has("fork") else [step]):
		if o.get("capstone", false):
			return true
	return false

static func _step_taken(p: Node, step: Dictionary) -> bool:
	if step.has("fork"):
		for o in step.fork:
			if p.upgrades.has(o.id):
				return true
		return false
	return p.upgrades.has(step.id)

## Find a tree option by id (for tests and buying).
static func find_option(id: String) -> Array:
	for t in TREES + [GRAPPLE]:
		for i in t.nodes.size():
			var step: Dictionary = t.nodes[i]
			for o in (step.fork if step.has("fork") else [step]):
				if o.id == id:
					return [t, i, o]
	return []

## Buy a tree option or a weapon level. Returns false if it isn't open or affordable.
func buy(id: String) -> bool:
	var price := price_of(id)
	if price < 0 or price > main.purse:
		return false
	main.purse -= price
	Sfx.ui(self, "coins")
	bought.emit(id)
	_build()
	return true

## The price of `id` if it can be bought right now, else -1.
func price_of(id: String) -> int:
	if id.begins_with("lvl:"):
		var w := id.substr(4)
		var nxt: int = player.levels.get(w, 1) + 1
		if nxt == 4 or nxt >= 6 or not player.level_unlocked(w, nxt):
			return -1   # (IV and VI are forks.)
		return Arsenal.LEVEL_PRICE[nxt]
	if id.begins_with("fork2:"):
		var w3: String = id.split(":")[1]
		if not player.level_unlocked(w3, 6):
			return -1
		return Arsenal.LEVEL_PRICE[6]
	if id.begins_with("fork:"):
		var w2: String = id.split(":")[1]
		if not player.level_unlocked(w2, 4):
			return -1
		return Arsenal.LEVEL_PRICE[4]
	var f := find_option(id)
	if f.is_empty() or node_state(player, f[0], f[1], f[2], main.wave) != "open":
		return -1
	return next_price(player, f[2])

func finish() -> void:
	closed.emit()
	queue_free()

## B on a pad puts the trees away (as View does); LB / RB jump between the trees.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_B:
				get_viewport().set_input_as_handled()
				finish()
			JOY_BUTTON_LEFT_SHOULDER:
				get_viewport().set_input_as_handled()
				_jump_tree(-1)
			JOY_BUTTON_RIGHT_SHOULDER:
				get_viewport().set_input_as_handled()
				_jump_tree(1)

## Start the next wave now (the Ready button; R or Y also works, through Main).
func ready_now() -> void:
	if main != null and main.has_method("ready_up"):
		main.ready_up()
	finish()

func _process(_delta: float) -> void:
	if _timer_label != null and main != null:
		_timer_label.text = _countdown_text()

func _countdown_text() -> String:
	if main.get("cage_due"):
		return "The cage is down: ride it to the next floor"
	return "%d  paused" % ceili(maxf(main.wave_break, 0.0))

# --- UI ----------------------------------------------------------------------------
# Pictures, not paragraphs: every upgrade is a tile (its symbol, a small badge, its price in
# coins, pips for ranks). Only the tile you point at (or reach with the d-pad) is put into
# words, in the card at the bottom. The break waits while this is open (Main.gd).

## Each upgrade's picture: [base icon, badge icon or "" , badge text]. Badge text ("x2")
## is drawn in place of a badge icon.
const SYMBOLS := {
	"grip": ["hands", "plus", ""], "knuckles": ["fist", "plus", ""], "heave": ["hands", "arrow", ""],
	"bowling": ["hands", "skull", ""], "grapplers": ["hands", "", "+2"], "piledriver": ["fist", "arc", ""],
	"headbutt": ["fist", "star", ""], "titangrip": ["hands", "star", ""], "rampage": ["hands", "boot", ""],
	"ironclinch": ["hands", "shield", ""], "grapplemastery": ["hands", "plus", ""],
	"kick1": ["boot", "plus", ""], "hobnails": ["boot", "star", ""], "mule": ["boot", "arrow", ""],
	"charge": ["boot", "", "+1"], "sweep": ["boot", "arc", ""], "wallslam": ["wall", "star", ""],
	"chargekick": ["fist", "boot", ""], "earthshaker": ["feet", "arc", ""],
	"hearty": ["heart", "plus", ""], "step": ["feet", "wing", ""], "ironskin": ["shield", "plus", ""],
	"secondwind": ["heart", "star", ""], "dressing": ["heal", "", ""], "shadowstep": ["feet", "skull", ""],
	"rollkick": ["wing", "boot", ""], "laststand": ["heart", "fist", ""], "doubledodge": ["wing", "", "x2"],
	"showman": ["crowd", "hourglass", ""], "patron": ["coin", "", "-10%"], "bloodsport": ["pit", "coin", ""],
	"interest": ["coin", "plus", ""], "encore": ["crowd", "", "x2"], "drop": ["pit", "heart", ""],
	"gifts": ["crowd", "firepot", ""], "favourite": ["crowd", "heart", ""], "showstopper": ["crowd", "star", ""],
	"asbestos": ["flame", "shield", ""], "pyromaniac": ["flame", "coin", ""], "kindling": ["flame", "boot", ""],
	"insulated": ["bolt", "shield", ""], "bandolier": ["firepot", "plus", ""], "stormcaller": ["bolt", "skull", ""],
	"flametipped": ["bow", "flame", ""],
	"thunderfoot": ["boot", "bolt", ""], "kickmastery": ["boot", "plus", "+6%"],
	"unbreakable": ["heart", "shield", ""], "toughness": ["heart", "plus", "+1"],
	"legend": ["crowd", "coin", ""], "fame": ["coin", "plus", "+6%"],
	"stormheart": ["flame", "boot", "+1"], "elementalist": ["bolt", "coin", "+8%"],
}
const TREE_ICON := {"KICK": "boot", "SURVIVE": "heart", "CROWD": "crowd", "ELEMENTS": "flame", "GRAPPLE": "hands"}
const TILE := Vector2(58, 50)

var _card_icon: Control
var _card_title: Label
var _card_text: Label
var _card_tail: Label
var _card_sym: Array = []
var _first_tile: Button = null
## The pad's way round the tiles (see _wire_focus): one column per tree (and the weapons), a row
## per step, the buttons in a row left to right; which button was lit (kept across a rebuild).
var _cols: Array = []
var _cur_col = null
var _focus_key := ""
var _mod_buttons: Array = []
var _shut: Button
var _go: Button

func _build() -> void:
	if _ui != null:
		_ui.queue_free()
	_first_tile = null
	_cols = []
	_mod_buttons = []
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.35)   # See-through: you can still see yourself behind it.
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	margin.add_theme_constant_override("margin_top", 100)   # Below the HUD: health and the wave box stay in view.
	_ui.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	# The head: your purse, the (paused) break, and the wave modifiers on offer.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	column.add_child(head)
	head.add_child(_icon_rect("coin", 1.4))
	head.add_child(_label("%d" % main.purse, 26, Color(1.0, 0.85, 0.4)))
	# Capstones: a star for each one you may take (one per boss beaten): gold while it's yours
	# to spend, dim once spent.
	var slots := capstone_slots(player)
	if slots > 0:
		var taken := capstones_taken(player).size()
		var stars := HBoxContainer.new()
		stars.add_theme_constant_override("separation", 0)
		stars.tooltip_text = "Capstones: one for each boss you've beaten"
		for i in slots:
			stars.add_child(_tinted_icon("star", 0.9, Color(0.42, 0.38, 0.32) if i < taken else Color(1.0, 0.85, 0.35)))
		var back := PanelContainer.new()
		var box := _box(Color(0.06, 0.055, 0.05, 0.92), Color(0.75, 0.62, 0.35, 0.6))
		box.set_content_margin_all(3)
		back.add_theme_stylebox_override("panel", box)
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		back.tooltip_text = stars.tooltip_text
		back.add_child(stars)
		head.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	# The modifiers on offer sit in the middle of the head (or on a row of their own under it
	# when the cage's longer message needs the room).
	var mods := _mods_row()
	var own_row: bool = main.get("cage_due") == true
	if mods != null and not own_row:
		head.add_child(mods)
		var spacer2 := Control.new()
		spacer2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(spacer2)
	head.add_child(_icon_rect("hourglass", 1.2))
	_timer_label = _label(_countdown_text(), 20, Color(1.0, 0.75, 0.5))
	head.add_child(_timer_label)
	if mods != null and own_row:
		column.add_child(mods)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)
	# Two trees down each side, the middle left clear so you can see yourself walking about.
	var trees := trees_for(player)
	row.add_child(_tree_column(trees[0]))
	row.add_child(_tree_column(trees[1]))
	var middle := Control.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_stretch_ratio = 0.6
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(middle)
	row.add_child(_tree_column(trees[2]))
	row.add_child(_tree_column(trees[3]))
	row.add_child(_weapon_column())

	# The card: what the tile you're pointing at does, in one line.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	column.add_child(bottom)
	column.add_child(_legend())
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(Color(0.07, 0.065, 0.06, 0.92), Color(0.35, 0.3, 0.22)))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 64)
	bottom.add_child(card)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 12)
	card.add_child(ch)
	_card_icon = Control.new()
	_card_icon.custom_minimum_size = Vector2(56, 56)
	_card_icon.draw.connect(func() -> void:
		if not _card_sym.is_empty():
			_draw_symbol(_card_icon, _card_sym, Vector2(28, 28), 2.0, Color.WHITE))
	ch.add_child(_card_icon)
	var cv := VBoxContainer.new()
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_theme_constant_override("separation", 2)
	ch.add_child(cv)
	_card_title = _label("", 18, Color(0.95, 0.88, 0.65), HORIZONTAL_ALIGNMENT_LEFT)
	cv.add_child(_card_title)
	_card_text = _label("", 15, Color(0.85, 0.83, 0.78), HORIZONTAL_ALIGNMENT_LEFT, true)
	cv.add_child(_card_text)
	_card_tail = _label("", 15, Color(1.0, 0.85, 0.4), HORIZONTAL_ALIGNMENT_RIGHT)
	ch.add_child(_card_tail)
	_show_card([], "", "", "")
	var pad: bool = player != null and player.get("using_pad")
	var shut := Button.new()
	shut.text = "%s  Close" % ("B" if pad else "Tab")
	shut.custom_minimum_size = Vector2(120, 64)
	shut.pressed.connect(finish)
	_style(shut, false, GOLD)
	shut.set_meta("fkey", "close")
	_shut = shut
	bottom.add_child(shut)
	var go := Button.new()
	go.expand_icon = false
	go.custom_minimum_size = Vector2(150, 64)
	if main.get("cage_due") == true:
		# No more waves here: the way on is the cage. This closes the trees so you can go to it.
		go.icon = Icons.texture("cage")
		go.text = "To the cage"
		go.pressed.connect(finish)
	else:
		go.icon = Icons.texture("flag")
		go.text = "%s  Fight" % ("Y" if pad else "R")
		go.pressed.connect(ready_now)
	_style(go, true, GOLD)
	go.set_meta("fkey", "go")
	_go = go
	bottom.add_child(go)
	_wire_focus.call_deferred(pad)

## The pad's way round: left and right go straight to the next tree (but between a fork's two
## sides first), up and down through a tree's steps, the dares above the trees and Close and
## Fight below them. The lit button stays lit when you buy or take a dare (the trees rebuild).
func _wire_focus(pad: bool) -> void:
	if not is_inside_tree():
		return
	var all: Array = []
	for col in _cols:
		for row in col:
			all.append_array(row)
	all.append_array(_mod_buttons)
	for b in [_shut, _go]:
		if b != null:
			all.append(b)
	for b in all:
		var btn := b as Button
		btn.focus_mode = Control.FOCUS_ALL
		var k: String = btn.get_meta("fkey", "")
		btn.focus_entered.connect(func() -> void: _focus_key = k)
	var top_row: Array = _mod_buttons
	var bottom_row: Array = [_shut, _go].filter(func(x): return x != null)
	for c in _cols.size():
		var col: Array = _cols[c]
		for r in col.size():
			var row: Array = col[r]
			for i in row.size():
				var b: Button = row[i]
				if r > 0:
					_link(b, SIDE_TOP, col[r - 1][mini(i, col[r - 1].size() - 1)])
				elif not top_row.is_empty():
					_link(b, SIDE_TOP, top_row[mini(c * top_row.size() / maxi(_cols.size(), 1), top_row.size() - 1)])
				if r < col.size() - 1:
					_link(b, SIDE_BOTTOM, col[r + 1][mini(i, col[r + 1].size() - 1)])
				elif not bottom_row.is_empty():
					_link(b, SIDE_BOTTOM, bottom_row[0 if c < _cols.size() - 1 else bottom_row.size() - 1])
				if i > 0:
					_link(b, SIDE_LEFT, row[i - 1])
				elif c > 0:
					var pc: Array = _cols[c - 1]
					var prow: Array = pc[mini(r, pc.size() - 1)]
					_link(b, SIDE_LEFT, prow[prow.size() - 1])
				if i < row.size() - 1:
					_link(b, SIDE_RIGHT, row[i + 1])
				elif c < _cols.size() - 1:
					var nc: Array = _cols[c + 1]
					_link(b, SIDE_RIGHT, nc[mini(r, nc.size() - 1)][0])
	for b in top_row:
		if not _cols.is_empty():
			_link(b, SIDE_BOTTOM, _cols[0][0][0])
	for b in bottom_row:
		if not _cols.is_empty():
			var last: Array = _cols[0]
			_link(b, SIDE_TOP, last[last.size() - 1][0])
	if not pad:
		return
	# Light the same button as before the rebuild (or the first one you can buy).
	var target: Button = null
	for b in all:
		if _focus_key != "" and (b as Button).get_meta("fkey", "") == _focus_key:
			target = b
	if target == null:
		target = _first_tile if _first_tile != null else (all[0] if not all.is_empty() else null)
	if target != null:
		target.grab_focus()

func _link(b: Button, side: Side, to: Button) -> void:
	if to == null or to == b:
		return
	b.set("focus_neighbor_" + ["left", "top", "right", "bottom"][side], b.get_path_to(to))

## LB / RB: the tree to the left or right, at the same step.
func _jump_tree(step: int) -> void:
	var f := get_viewport().gui_get_focus_owner()
	for c in _cols.size():
		for r in (_cols[c] as Array).size():
			if (_cols[c][r] as Array).has(f):
				var nc: int = clampi(c + step, 0, _cols.size() - 1)
				var col: Array = _cols[nc]
				(col[mini(r, col.size() - 1)][0] as Button).grab_focus()
				return
	if not _cols.is_empty():
		(_cols[0][0][0] as Button).grab_focus()

## The key to the tiles' marks, in pictures and a word each.
func _legend() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	for pair in [["lock", "take the one above first"], ["hourglass", "later in the run"], ["star", "capstone: one per boss beaten"]]:
		h.add_child(_icon_rect(pair[0], 0.8))
		h.add_child(_label(pair[1] + "     ", 12, Color(0.62, 0.6, 0.55)))
	h.add_child(_label("A fork: pick one side." if main.wave < BOTH_WAVE else "Every fork is open: take the other side too.", 12, Color(0.62, 0.6, 0.55)))
	return h

func _show_card(sym: Array, title: String, text: String, tail: String) -> void:
	_card_sym = sym
	if title == "":
		title = "Point at a symbol"
		text = "Its name and what it does show here. Click to buy."
	_card_title.text = title
	_card_text.text = text
	_card_tail.text = tail
	_card_icon.queue_redraw()

## An upgrade's picture: the base icon, and the badge in a dark disc at its lower right.
static func _draw_symbol(ci: CanvasItem, sym: Array, at: Vector2, scale: float, tint: Color) -> void:
	if sym.is_empty():
		return
	Icons.draw(ci, sym[0], at + Vector2(-2, -2) * scale, scale * 0.95, tint)
	var bc := at + Vector2(8, 8) * scale
	if sym[1] != "" or sym[2] != "":
		ci.draw_circle(bc, 6.5 * scale, Color(0.05, 0.045, 0.05, 0.92 * tint.a))
		ci.draw_arc(bc, 6.5 * scale, 0.0, TAU, 20, Color(0.75, 0.62, 0.35, 0.8 * tint.a), 1.0)
	if sym[1] != "":
		Icons.draw(ci, sym[1], bc, scale * 0.48, tint)
	elif sym[2] != "":
		var font := ThemeDB.fallback_font
		var fs := int(7.5 * scale)
		var w := font.get_string_size(sym[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(font, bc + Vector2(-w * 0.5, fs * 0.36), sym[2], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.9, 0.6, tint.a))

func _icon_rect(name: String, scale: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 24) * scale
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: Icons.draw(c, name, c.size * 0.5, scale))
	return c

func _box(bgc: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bgc
	box.set_border_width_all(1)
	box.border_color = border
	box.set_corner_radius_all(4)
	box.set_content_margin_all(8)
	return box

## Risk for reward (WaveMods.gd): the modifiers offered for the next wave, as cards. Each shows
## its cost in red (a skull: they get stronger; a heart: you get weaker) and its pay in green
## (a coin, +N%). Click to take one (it lights red), again to drop it. The total pay is on the
## right.
const PAY := Color(0.5, 0.9, 0.45)
func _mods_row() -> Control:
	var offered: Array = main.get("mods_offered") if main.get("mods_offered") != null else []
	if offered.is_empty():
		return null
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	var lead := HBoxContainer.new()
	lead.add_theme_constant_override("separation", 4)
	lead.add_child(_tinted_icon("skull", 1.0, RISK))
	lead.add_child(_label("Dare?", 15, Color(0.95, 0.75, 0.6)))
	h.add_child(lead)
	for id: String in offered:
		var m: Dictionary = WaveMods.MODS[id]
		var b := Button.new()
		b.toggle_mode = true
		b.tooltip_text = m.desc
		b.custom_minimum_size = Vector2(180, 48)
		b.button_pressed = main.mods_next.has(id)
		_style(b, b.button_pressed, RISK)
		b.focus_mode = Control.FOCUS_ALL   # The d-pad can reach these.
		b.set_meta("fkey", "mod:" + id)
		_mod_buttons.append(b)
		var inner := MarginContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in ["left", "right"]:
			inner.add_theme_constant_override("margin_" + side, 10)
		for side in ["top", "bottom"]:
			inner.add_theme_constant_override("margin_" + side, 2)
		b.add_child(inner)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", -2)
		inner.add_child(v)
		var top := HBoxContainer.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(_tinted_icon(m.icon, 0.95, m.tint))
		top.add_child(_label(m.label, 15, Color(0.96, 0.92, 0.84), HORIZONTAL_ALIGNMENT_LEFT))
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.add_child(gap)
		top.add_child(_tinted_icon("coin", 0.7, Color.WHITE))
		top.add_child(_label("+%d%%" % roundi(float(m.bonus) * 100.0), 15, PAY))
		v.add_child(top)
		var cost := HBoxContainer.new()
		cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost.add_theme_constant_override("separation", 4)
		cost.add_child(_tinted_icon("skull" if m.get("who", "foe") == "foe" else "heart", 0.7, RISK))
		cost.add_child(_label(str(m.get("short", m.desc)), 13, Color(1.0, 0.55, 0.5), HORIZONTAL_ALIGNMENT_LEFT))
		v.add_child(cost)
		for l in v.find_children("*", "Label", true, false):
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.toggled.connect(func(_on: bool) -> void:
			main.toggle_mod(id)
			_style(b, main.mods_next.has(id), RISK)
			b.focus_mode = Control.FOCUS_ALL
			_update_mods_total())
		h.add_child(b)
	_mods_total = _label("", 18, PAY)
	_mods_total.custom_minimum_size = Vector2(96, 0)
	h.add_child(_mods_total)
	_update_mods_total()
	return h

## A picture, tinted.
func _tinted_icon(name: String, scale: float, tint: Color) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(24, 24) * scale
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func() -> void: Icons.draw(c, name, c.size * 0.5, scale, tint))
	return c

func _update_mods_total() -> void:
	if _mods_total != null:
		var m := WaveMods.purse_mult(main.mods_next)
		_mods_total.text = "+%d%% coin" % roundi((m - 1.0) * 100.0) if m > 1.0 else ""

func _panel(icon: String, title: String) -> Array:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(0.09, 0.085, 0.08, 0.88), Color(0.25, 0.22, 0.18)))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true   # The pad's lit tile scrolls into view.
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_BEGIN
	scroll.add_child(v)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(_icon_rect(icon, 1.3))
	head.add_child(_label(title, 16, Color(0.95, 0.85, 0.6)))
	v.add_child(head)
	return [panel, v]

## A step: one tile, or a fork's two tiles side by side. A thin line joins it to the step above.
func _step_row(tiles: Array) -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 4)
	for k in tiles.size():
		if k > 0:
			h.add_child(_label("/", 16, GOLD))
		h.add_child(tiles[k])
	if _cur_col != null:
		_cur_col.append(tiles)
	return h

func _joint() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 6)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: c.draw_line(Vector2(c.size.x * 0.5, 0), Vector2(c.size.x * 0.5, c.size.y), Color(0.4, 0.36, 0.3), 2.0))
	return c

func _tree_column(t: Dictionary) -> Control:
	var pv := _panel(TREE_ICON.get(t.title, "tree"), t.title)
	var v: VBoxContainer = pv[1]
	_cur_col = []
	for i in t.nodes.size():
		var step: Dictionary = t.nodes[i]
		var tiles := []
		for o in (step.fork if step.has("fork") else [step]):
			var ob := _option_button(t, i, o)
			ob.set_meta("fkey", String(o.id))
			tiles.append(ob)
		v.add_child(_step_row(tiles))
	_cols.append(_cur_col)
	_cur_col = null
	return pv[0]

## One upgrade as a tile. Its state is in the drawing: a tick when taken, a lock or an
## hourglass when it can't be had yet, crossed out when its fork went the other way, the price
## red when you're short. The card says the rest.
func _option_button(t: Dictionary, i: int, o: Dictionary) -> Button:
	var st := node_state(player, t, i, o, main.wave)
	var price := next_price(player, o)
	var ranks := ranks_of(o)
	var have: int = player.upgrades.get(o.id, 0)
	var cap: bool = o.get("capstone", false)
	var can: bool = st == "open" and price <= main.purse
	var sym: Array = SYMBOLS.get(o.id, ["tree", "", ""])
	var b := _tile(sym, st, price, can, cap, have, ranks)
	b.pressed.connect(func() -> void:
		if can:
			buy(o.id)
		else:
			Sfx.ui(self, "ui"))
	var tail := ""
	match st:
		"owned": tail = "Taken"
		"other": tail = "Closed: you took the other side  (opens after wave %d)" % BOTH_WAVE
		"capstone": tail = "Beat another boss for another capstone"
		"locked": tail = "%d   (take the one above first)" % price
		"tier": tail = "%d   (opens after wave %d)" % [price, TIER_WAVE[o.get("tier", 1)]]
		_: tail = "%d" % price if price <= main.purse else "%d   (%d short)" % [price, price - main.purse]
	var title: String = o.name + ("   (rank %d of %d)" % [mini(have + (0 if st == "owned" else 1), ranks), ranks] if ranks > 1 else "")
	if o.get("repeat", false):
		title = o.name + ("   (rank %d)" % (have + 1))
	if cap:
		title += "   (capstone)"
	var desc: String = String(o.desc).replace("NEW: ", "")
	_hook_card(b, sym, title, desc, tail)
	return b

func _tile(sym: Array, st: String, price: int, can: bool, cap: bool, have: int = 0, ranks: int = 1) -> Button:
	var b := Button.new()
	b.custom_minimum_size = TILE
	b.focus_mode = Control.FOCUS_ALL
	var border := Color(0.3, 0.29, 0.28)
	if st == "owned":
		border = GREEN
	elif can:
		border = CAPSTONE if cap else GOLD
	var states := {"normal": Color(0.14, 0.13, 0.12), "hover": Color(0.24, 0.21, 0.16), "pressed": Color(0.3, 0.25, 0.17), "focus": Color(0.24, 0.21, 0.16)}
	for k in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[k] if st != "owned" else Color(0.12, 0.17, 0.12)
		box.border_color = border if k != "focus" else Color(1.0, 0.95, 0.75)
		box.set_border_width_all(2 if k != "focus" else 3)
		box.set_corner_radius_all(6)
		b.add_theme_stylebox_override(k, box)
	var dim: bool = st != "open" and st != "owned"
	b.draw.connect(func() -> void:
		var c := b.size * 0.5 + Vector2(0, -4)
		var tint := Color(1, 1, 1, 0.35) if dim else Color.WHITE
		if st == "open" and not can:
			tint = Color(1, 1, 1, 0.75)
		_draw_symbol(b, sym, c, 1.3, tint)
		# Rank pips along the top.
		if ranks > 9:
			if have > 0:   # A mastery: how many ranks, as a number.
				var f2 := ThemeDB.fallback_font
				var t2 := "x%d" % have
				b.draw_string(f2, Vector2(b.size.x * 0.5 - f2.get_string_size(t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x * 0.5, 10), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, GREEN)
		elif ranks > 1:
			for r in ranks:
				var px := b.size.x * 0.5 + (r - (ranks - 1) * 0.5) * 8.0
				b.draw_circle(Vector2(px, 6), 2.6, GREEN if r < have else Color(0.3, 0.29, 0.28))
		if cap:
			Icons.draw(b, "star", Vector2(9, 9), 0.42)
		match st:
			"owned":
				b.draw_polyline(PackedVector2Array([Vector2(b.size.x - 17, b.size.y - 11), Vector2(b.size.x - 12, b.size.y - 6), Vector2(b.size.x - 4, b.size.y - 16)]), GREEN, 3.0)
			"locked":
				Icons.draw(b, "lock", Vector2(b.size.x - 11, 11), 0.6)
			"tier":
				Icons.draw(b, "hourglass", Vector2(b.size.x - 11, 11), 0.6)
			"other", "capstone":
				b.draw_line(Vector2(10, 10), b.size - Vector2(10, 10), Color(0.75, 0.3, 0.25, 0.8), 3.0)
		if st != "owned" and st != "other" and st != "capstone" and price >= 0:
			var font := ThemeDB.fallback_font
			var txt := "%d" % price
			var col := Color(1.0, 0.85, 0.4) if can else (Color(0.95, 0.45, 0.35) if st == "open" else Color(0.55, 0.53, 0.5))
			var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
			b.draw_string(font, Vector2((b.size.x - w) * 0.5 + 5, b.size.y - 4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, col)
			Icons.draw(b, "coin", Vector2((b.size.x - w) * 0.5 - 3, b.size.y - 8), 0.38))
	if _first_tile == null and can:
		_first_tile = b
	return b

func _hook_card(b: Control, sym: Array, title: String, text: String, tail: String) -> void:
	b.mouse_entered.connect(func() -> void: _show_card(sym, title, text, tail))
	b.focus_entered.connect(func() -> void: _show_card(sym, title, text, tail))

func _weapon_column() -> Control:
	var pv := _panel("sword", "WEAPONS")
	var v: VBoxContainer = pv[1]
	_cur_col = []
	var any := false
	for w in player.owned:
		if Arsenal.max_level(w) <= 1:
			continue
		if not any:
			any = true
		else:
			v.add_child(_joint())
		var lv: int = player.levels.get(w, 1)
		var info: Dictionary = Arsenal.WEAPONS[w]
		var m: int = player.mastery.get(w, 0)
		if lv >= Arsenal.max_level(w):
			var done := _tile([w, "", Arsenal.ROMAN[lv]], "owned", -1, false, false)
			done.set_meta("fkey", "done:" + String(w))
			_hook_card(done, [w, "", Arsenal.ROMAN[lv]], "%s   %s" % [info.name, Arsenal.level_name(w, lv, player.forks.get(w, ""), player.forks2.get(w, ""))], "Mastered.", "")
			v.add_child(_step_row([done]))
			continue
		var nxt := lv + 1
		var need: int = Arsenal.MASTERY_NEED[nxt]
		var price: int = Arsenal.LEVEL_PRICE[nxt]
		var bosses_need: int = int(Arsenal.BOSSES_NEED.get(nxt, 0))
		var ready: bool = m >= need and player.bosses_beaten >= bosses_need
		var opts := []
		if nxt == 6:
			for f2 in ["keen", "brutal"]:
				opts.append({"id": "fork2:%s:%s" % [w, f2], "name": "VI  " + Arsenal.FORGE[f2].name, "desc": Arsenal.FORGE[f2].desc, "badge": "VI"})
		elif nxt == 5:
			opts.append({"id": "lvl:" + w, "name": "V  Masterwork", "desc": "+1 damage every hit, and a harder knock.", "badge": "V"})
		elif nxt == 4:
			for f in ["a", "b"]:
				var fk: Dictionary = info.forks[f]
				opts.append({"id": "fork:%s:%s" % [w, f], "name": "IV  " + fk.name, "desc": fk.desc, "badge": "IV" + f})
		else:
			opts.append({"id": "lvl:" + w, "name": "Level " + Arsenal.ROMAN[nxt], "desc": _level_desc(w, nxt), "badge": Arsenal.ROMAN[nxt]})
		var tiles := []
		for o: Dictionary in opts:
			var can: bool = ready and price <= main.purse
			var sym := [w, "", o.badge]
			var b := _tile(sym, "open" if ready else "locked", price, can, false)
			var id: String = o.id
			b.set_meta("fkey", id)
			b.pressed.connect(func() -> void:
				if can:
					buy(id)
				else:
					Sfx.ui(self, "ui"))
			var tail := "%d" % price if ready else "%d   (%d / %d kills with it)" % [price, mini(m, need), need]
			if m >= need and player.bosses_beaten < bosses_need:
				tail = "%d   (opens after you've beaten %d bosses)" % [price, bosses_need]
			if ready and price > main.purse:
				tail = "%d   (%d short)" % [price, price - main.purse]
			_hook_card(b, sym, "%s   %s" % [info.name, o.name], o.desc, tail)
			tiles.append(b)
		v.add_child(_step_row(tiles))
	if not any:
		v.add_child(_label("Buy a weapon from a rack.", 13, Color(0.7, 0.68, 0.62), HORIZONTAL_ALIGNMENT_CENTER, true))
	if not (_cur_col as Array).is_empty():
		_cols.append(_cur_col)
	_cur_col = null
	return pv[0]

## A short line on what the next level changes.
func _level_desc(w: String, lv: int) -> String:
	var a := Arsenal.stats(w, lv - 1)
	var b := Arsenal.stats(w, lv)
	var parts := []
	if a.has("dmg") and b.has("dmg"):
		if typeof(b.dmg) == TYPE_ARRAY:
			if b.dmg.size() > a.dmg.size():
				parts.append("%d-hit combo" % b.dmg.size())
			var sa := 0
			var sb := 0
			for x in a.dmg: sa += x
			for x in b.dmg: sb += x
			if sb > sa and b.dmg.size() == a.dmg.size():
				parts.append("more damage")
		elif b.dmg > a.dmg:
			parts.append("hits for %d" % b.dmg)
	for key in ["cd", "reload", "draw"]:
		if a.has(key) and b.has(key):
			var ca: float = a[key][0] if typeof(a[key]) == TYPE_ARRAY else a[key]
			var cb: float = b[key][0] if typeof(b[key]) == TYPE_ARRAY else b[key]
			if cb < ca - 0.01:
				parts.append("faster")
	if b.get("reach", 0.0) > a.get("reach", 0.0) + 1.0:
		parts.append("longer reach")
	if b.get("stun", 0.0) > a.get("stun", 0.0):
		parts.append("longer stun")
	if b.get("reflect", false) and not a.get("reflect", false):
		parts.append("swats bolts back at the shooter")
	if b.get("dmg_full", 0) > a.get("dmg_full", 0):
		parts.append("full draw hits for %d" % b.dmg_full)
	if b.get("knock") != null and a.get("knock") != null and typeof(b.knock) != TYPE_ARRAY and b.knock > a.knock + 1.0:
		parts.append("harder knock")
	if parts.is_empty():
		return "Stronger."
	var text := ", ".join(parts)
	return text[0].to_upper() + text.substr(1) + "."

func _label(text: String, size: int, color: Color, align: int = HORIZONTAL_ALIGNMENT_CENTER, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _style(b: Button, lit: bool, accent: Color) -> void:
	if b.focus_mode != Control.FOCUS_ALL:   # (Restyling a lit button mustn't drop the pad's focus.)
		b.focus_mode = Control.FOCUS_NONE
	var states := {"normal": Color(0.16, 0.15, 0.13), "hover": Color(0.26, 0.23, 0.17),
		"pressed": Color(0.32, 0.27, 0.18), "disabled": Color(0.1, 0.1, 0.1)}
	for st in states:
		var box := StyleBoxFlat.new()
		box.bg_color = states[st]
		box.border_color = accent if lit else Color(0.24, 0.24, 0.26)
		box.set_border_width_all(2)
		box.set_corner_radius_all(4)
		box.set_content_margin_all(7)
		b.add_theme_stylebox_override(st, box)
	b.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.8))
	b.add_theme_color_override("font_disabled_color", Color(0.8, 0.95, 0.8) if lit else Color(0.5, 0.49, 0.47))

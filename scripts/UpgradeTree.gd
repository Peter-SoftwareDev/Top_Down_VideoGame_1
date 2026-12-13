extends CanvasLayer
## Between waves: spend points on upgrade trees. Each tree is a chain of small steps;
## some steps are forks where you take ONE of two options for the rest of the run.
## Weapons have their own track: once a weapon's mastery (kills with it) is high enough,
## its next level can be bought here, and level IV is a fork between two versions.
## Weapons themselves are bought from the racks on the map, not here.
## It doesn't pause the game: you can walk about behind it (attacks wait until it's closed),
## and the break before the next wave keeps counting down. Tab closes and reopens it.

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
##   capstone the big new ability at the end of a tree. ONLY ONE CAPSTONE PER RUN.
## A fork is {"fork": [node, node]}: take one and the other closes for the run.
## A step opens once you own at least one rank of the step above it, and deeper tiers open
## only as the run goes on (see TIER_WAVE): you can't rush a tree on the first floor.
const TIER_WAVE := {1: 0, 2: 2, 3: 6, 4: 11}
const TREES := [
	{"title": "BOOT", "sub": "your kick", "nodes": [
		{"id": "kick1", "name": "Stronger kick", "desc": "+15% kick force per rank.", "price": [120, 190, 280], "ranks": 3, "tier": 1},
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
	]},
	{"title": "HIDE", "sub": "staying alive", "nodes": [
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
	]},
]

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
	_build()

static func ranks_of(option: Dictionary) -> int:
	return option.get("ranks", 1)

## The price of the next rank of `option` for this player.
static func next_price(p: Node, option: Dictionary) -> int:
	var pr = option.price
	if pr is Array:
		return pr[clampi(p.upgrades.get(option.id, 0), 0, pr.size() - 1)]
	return pr

## The state of one option: "owned" (every rank), "other" (the other branch was taken),
## "capstone" (you've taken another capstone), "locked" (take the step above first),
## "tier" (not this early in the run), or "open".
static func node_state(p: Node, tree: Dictionary, index: int, option: Dictionary, wave: int = 999) -> String:
	var id: String = option.id
	if p.upgrades.get(id, 0) >= ranks_of(option):
		return "owned"
	var step: Dictionary = tree.nodes[index]
	if step.has("fork"):
		for o in step.fork:
			if o.id != id and p.upgrades.has(o.id):
				return "other"   # The other branch was taken.
	if option.get("capstone", false) and p.upgrades.has(id) == false and capstone_taken(p) != "":
		return "capstone"
	if index > 0 and not _step_taken(p, tree.nodes[index - 1]):
		return "locked"
	if wave < TIER_WAVE.get(option.get("tier", 1), 0):
		return "tier"
	return "open"

## The capstone you've taken this run, or "".
static func capstone_taken(p: Node) -> String:
	for t in TREES:
		for step in t.nodes:
			for o in (step.fork if step.has("fork") else [step]):
				if o.get("capstone", false) and p.upgrades.has(o.id):
					return o.id
	return ""

static func _step_taken(p: Node, step: Dictionary) -> bool:
	if step.has("fork"):
		for o in step.fork:
			if p.upgrades.has(o.id):
				return true
		return false
	return p.upgrades.has(step.id)

## Find a tree option by id (for tests and buying).
static func find_option(id: String) -> Array:
	for t in TREES:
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
		if nxt >= 4 or not player.level_unlocked(w, nxt):
			return -1
		return Arsenal.LEVEL_PRICE[nxt]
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
		return "The cage is waiting"
	return "Next wave in %d" % ceili(maxf(main.wave_break, 0.0))

# --- UI ----------------------------------------------------------------------------

func _build() -> void:
	if _ui != null:
		_ui.queue_free()
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ui)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05, 0.25)   # See-through: the game goes on behind it.
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	margin.add_theme_constant_override("margin_top", 112)   # Below the HUD: health and the wave box stay in view.
	_ui.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	head.add_child(_label("Wave %d cleared" % main.wave, 24, Color(0.95, 0.92, 0.85)))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(30, 0)
	head.add_child(gap)
	_timer_label = _label(_countdown_text(), 22, Color(1.0, 0.6, 0.45))
	head.add_child(_timer_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	head.add_child(_label("Points:  %d" % main.purse, 22, Color(1.0, 0.85, 0.4)))
	var mods := _mods_row()
	if mods != null:
		column.add_child(mods)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(row)
	# Two trees down each side, the middle left clear so you can see yourself walking about.
	row.add_child(_tree_column(TREES[0]))
	row.add_child(_tree_column(TREES[1]))
	var middle := Control.new()
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.size_flags_stretch_ratio = 0.9
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(middle)
	row.add_child(_tree_column(TREES[2]))
	row.add_child(_tree_column(TREES[3]))
	row.add_child(_weapon_column())

	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 20)
	column.add_child(bottom)
	var foot := _label("Forks close their other side for the run.  Deeper steps open as the run goes on.  Only ONE capstone per run.  You can walk about with this open.", 13, Color(0.6, 0.58, 0.54), HORIZONTAL_ALIGNMENT_LEFT, true)
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.custom_minimum_size = Vector2(200, 0)
	bottom.add_child(foot)
	var pad: bool = player != null and player.get("using_pad")
	var shut := Button.new()
	shut.text = "[%s]  Close" % ("Back" if pad else "Tab")
	shut.custom_minimum_size = Vector2(130, 38)
	shut.pressed.connect(finish)
	_style(shut, false, GOLD)
	bottom.add_child(shut)
	var go := Button.new()
	go.text = "[%s]  Ready: next wave" % ("Y" if pad else "R")
	go.custom_minimum_size = Vector2(220, 38)
	go.pressed.connect(ready_now)
	go.disabled = main.get("cage_due") == true
	_style(go, true, GOLD)
	bottom.add_child(go)
	if pad:
		go.grab_focus.call_deferred()   # So the d-pad can move round the buttons.

## Risk for reward (WaveMods.gd): the modifiers offered for the next wave, as icon cards. Click
## to take one (it lights red), again to drop it. The purse multiplier shows on the right.
func _mods_row() -> Control:
	var offered: Array = main.get("mods_offered") if main.get("mods_offered") != null else []
	if offered.is_empty():
		return null
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 10)
	h.add_child(_label("Next wave", 16, Color(0.95, 0.75, 0.6)))
	for id: String in offered:
		var m: Dictionary = WaveMods.MODS[id]
		var b := Button.new()
		b.toggle_mode = true
		b.icon = Icons.texture(m.icon)
		b.expand_icon = true
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.text = "%s  +%d%%" % [m.label, roundi(float(m.bonus) * 100.0)]
		b.tooltip_text = m.desc
		b.custom_minimum_size = Vector2(150, 46)
		b.add_theme_color_override("icon_normal_color", m.tint)
		b.add_theme_color_override("icon_pressed_color", m.tint)
		b.add_theme_color_override("icon_hover_color", m.tint)
		b.add_theme_color_override("icon_hover_pressed_color", m.tint)
		b.button_pressed = main.mods_next.has(id)
		_style(b, b.button_pressed, RISK)
		b.focus_mode = Control.FOCUS_ALL   # The d-pad can reach these.
		b.toggled.connect(func(_on: bool) -> void:
			main.toggle_mod(id)
			_style(b, main.mods_next.has(id), RISK)
			b.focus_mode = Control.FOCUS_ALL
			_update_mods_total())
		h.add_child(b)
	_mods_total = _label("", 18, Color(1.0, 0.85, 0.4))
	h.add_child(_mods_total)
	_update_mods_total()
	return h

func _update_mods_total() -> void:
	if _mods_total != null:
		var m := WaveMods.purse_mult(main.mods_next)
		_mods_total.text = "Purse  x%.2f" % m if m > 1.0 else ""

func _panel(title: String, sub: String) -> Array:
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.09, 0.085, 0.08, 0.88)
	box.set_border_width_all(1)
	box.border_color = Color(0.25, 0.22, 0.18)
	box.set_corner_radius_all(4)
	box.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", box)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.0
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var l := _label(title, 18, Color(0.95, 0.85, 0.6))
	v.add_child(l)
	v.add_child(_label(sub, 12, Color(0.6, 0.58, 0.54), HORIZONTAL_ALIGNMENT_CENTER, true))
	return [panel, v]

func _tree_column(t: Dictionary) -> Control:
	var pv := _panel(t.title, t.sub)
	var v: VBoxContainer = pv[1]
	for i in t.nodes.size():
		var step: Dictionary = t.nodes[i]
		if i > 0:
			v.add_child(_label("|", 12, Color(0.4, 0.38, 0.34)))
		if step.has("fork"):
			v.add_child(_option_button(t, i, step.fork[0]))
			v.add_child(_label("- or -", 11, Color(0.75, 0.62, 0.35)))
			v.add_child(_option_button(t, i, step.fork[1]))
		else:
			v.add_child(_option_button(t, i, step))
	return pv[0]

func _option_button(t: Dictionary, i: int, o: Dictionary) -> Button:
	var st := node_state(player, t, i, o, main.wave)
	var price := next_price(player, o)
	var ranks := ranks_of(o)
	var have: int = player.upgrades.get(o.id, 0)
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 12)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var tail := ""
	match st:
		"owned": tail = "TAKEN"
		"other": tail = "closed (other branch)"
		"capstone": tail = "closed (one capstone per run)"
		"locked": tail = "%d  (locked)" % price
		"tier": tail = "%d  (after wave %d)" % [price, TIER_WAVE[o.get("tier", 1)]]
		_: tail = "%d points" % price if price <= main.purse else "%d  (need %d)" % [price, price - main.purse]
	var name: String = o.name
	if ranks > 1:
		name += "  %s/%s" % [Arsenal.ROMAN[mini(have + (0 if st == "owned" else 1), 4)], Arsenal.ROMAN[ranks]]
	if o.get("capstone", false):
		name = "CAPSTONE: " + name
	b.text = "%s  -  %s\n%s" % [name, tail, o.desc]
	var can: bool = st == "open" and price <= main.purse
	b.disabled = not can
	b.pressed.connect(buy.bind(o.id))
	_style(b, can or st == "owned", GREEN if st == "owned" else (CAPSTONE if o.get("capstone", false) else GOLD))
	return b

func _weapon_column() -> Control:
	var pv := _panel("WEAPONS", "kills with a weapon unlock its next level")
	var v: VBoxContainer = pv[1]
	var any := false
	for w in player.owned:
		if Arsenal.max_level(w) <= 1:
			continue
		any = true
		var lv: int = player.levels.get(w, 1)
		var info: Dictionary = Arsenal.WEAPONS[w]
		var m: int = player.mastery.get(w, 0)
		var line := "%s   %s" % [info.name, Arsenal.level_name(w, lv, player.forks.get(w, ""))]
		v.add_child(_label(line, 14, Color(0.92, 0.9, 0.84), HORIZONTAL_ALIGNMENT_LEFT))
		if lv >= Arsenal.max_level(w):
			v.add_child(_label("mastered", 12, GREEN, HORIZONTAL_ALIGNMENT_LEFT))
			continue
		var nxt := lv + 1
		var need: int = Arsenal.MASTERY_NEED[nxt]
		var price: int = Arsenal.LEVEL_PRICE[nxt]
		v.add_child(_label("mastery %d / %d kills" % [mini(m, need), need], 12, Color(0.7, 0.68, 0.62) if m < need else GREEN, HORIZONTAL_ALIGNMENT_LEFT))
		var opts := []
		if nxt == 4:
			for f in ["a", "b"]:
				var fk: Dictionary = info.forks[f]
				opts.append({"id": "fork:%s:%s" % [w, f], "name": "IV " + fk.name, "desc": fk.desc})
		else:
			opts.append({"id": "lvl:" + w, "name": "Level " + Arsenal.ROMAN[nxt], "desc": _level_desc(w, nxt)})
		for k in opts.size():
			if k > 0:
				v.add_child(_label("- or -", 11, GOLD))
			var o: Dictionary = opts[k]
			var b := Button.new()
			b.custom_minimum_size = Vector2(0, 46)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override("font_size", 12)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var can: bool = m >= need and price <= main.purse
			var tail := "%d points" % price if m >= need else "%d  (needs mastery)" % price
			if m >= need and price > main.purse:
				tail = "%d  (need %d)" % [price, price - main.purse]
			b.text = "%s  -  %s\n%s" % [o.name, tail, o.desc]
			b.disabled = not can
			b.pressed.connect(buy.bind(o.id))
			_style(b, can, GOLD)
			v.add_child(b)
		v.add_child(_label(" ", 6, Color.WHITE))
	if not any:
		v.add_child(_label("Buy a weapon from a rack in the hall. Its upgrades appear here.", 13, Color(0.7, 0.68, 0.62), HORIZONTAL_ALIGNMENT_LEFT, true))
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

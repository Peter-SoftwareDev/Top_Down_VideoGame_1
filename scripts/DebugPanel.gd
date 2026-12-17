extends CanvasLayer
## F1: a testing panel. Start any wave, spawn any enemy beside you, give yourself any weapon or
## item, add points, top up, god mode, wipe the save. The game pauses while it's open.

const Arsenal = preload("res://scripts/Arsenal.gd")
const SaveData = preload("res://scripts/SaveData.gd")
const Sfx = preload("res://scripts/Sfx.gd")

## Enemy types the panel can spawn: [button label, scene].
const ENEMIES := [
	["Guard", "res://scenes/Enemy.tscn"], ["Crossbowman", "res://scenes/Crossbowman.tscn"],
	["Shieldbearer", "res://scenes/Shieldbearer.tscn"], ["Hound", "res://scenes/Hound.tscn"],
	["Gaoler", "res://scenes/Gaoler.tscn"], ["Furnace hand", "res://scenes/FurnaceHand.tscn"],
	["Rift-touched", "res://scenes/RiftTouched.tscn"], ["Fiore master (prototype)", "res://scenes/FioreMaster.tscn"], ["Prisoner", "res://scripts/Prisoner.gd"],
	["Gaolwarden", "res://scripts/Gaolwarden.gd"], ["Sluice Mother", "res://scripts/SluiceMother.gd"],
	["Forgemaster", "res://scripts/Forgemaster.gd"], ["Pit Master", "res://scripts/PitMaster.gd"],
]

var main: Node
var open := false
var _panel: PanelContainer
var _wave_box: SpinBox
var _god: CheckButton
var _was_paused := false

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.position = Vector2(20, 120)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.08, 0.93)
	style.border_color = Color(0.9, 0.5, 0.3)
	style.set_border_width_all(2)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	_panel.add_child(col)
	col.add_child(_label("DEBUG  (F1 to close)", 16, Color(1.0, 0.6, 0.4)))

	if main.mode == "combat":
		var row := HBoxContainer.new()
		col.add_child(row)
		row.add_child(_label("Wave", 14, Color(0.85, 0.85, 0.85)))
		_wave_box = SpinBox.new()
		_wave_box.min_value = 1
		_wave_box.max_value = 30
		_wave_box.value = maxi(main.wave, 1)
		row.add_child(_wave_box)
		row.add_child(_button("Start it", func(): start_wave(int(_wave_box.value))))
		row.add_child(_button("Clear wave", clear_wave))
		row.add_child(_button("Floor event", floor_event))

	col.add_child(_label("Spawn beside you", 13, Color(0.7, 0.7, 0.7)))
	col.add_child(_grid(ENEMIES.map(func(e): return [e[0], spawn.bind(e[1])]), 4))
	if main.mode == "combat":
		col.add_child(_label("Spawn a guard with a temperament", 13, Color(0.7, 0.7, 0.7)))
		col.add_child(_grid([["Coward", spawn_temper.bind("coward")], ["Bloodthirsty", spawn_temper.bind("bloodthirsty")],
			["Sly", spawn_temper.bind("sly")], ["Sergeant", spawn_temper.bind("sergeant")]], 4))

	if main.mode == "combat":
		col.add_child(_label("Give", 13, Color(0.7, 0.7, 0.7)))
		var gifts: Array = []
		for id in Arsenal.WEAPONS.keys():
			if id != "rusty":
				gifts.append([Arsenal.WEAPONS[id].short, give.bind(id)])
		gifts.append(["Best of each + items", give_all])
		gifts.append(["Max levels", max_levels])
		col.add_child(_grid(gifts, 5))
		col.add_child(_grid([["+500 points", add_points.bind(500)], ["+5000 points", add_points.bind(5000)]], 2))

	var row2 := HBoxContainer.new()
	col.add_child(row2)
	row2.add_child(_button("Heal + armour + ammo", heal))
	_god = CheckButton.new()
	_god.text = "God mode"
	_god.button_pressed = main.player.god
	_god.toggled.connect(func(on): main.player.god = on)
	row2.add_child(_god)
	col.add_child(_grid([["Reset save (best, tips)", reset_save], ["Close", toggle]], 2))
	_panel.visible = false

func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(action)
	return b

func _grid(items: Array, cols: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = cols
	for it in items:
		var b := _button(it[0], it[1])
		b.custom_minimum_size = Vector2(110, 0)
		g.add_child(b)
	return g

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug"):
		get_viewport().set_input_as_handled()
		toggle()

func toggle() -> void:
	open = not open
	_panel.visible = open
	if open:
		_was_paused = get_tree().paused
		get_tree().paused = true
		if _wave_box != null:
			_wave_box.value = maxi(main.wave + 1, 1)
	else:
		get_tree().paused = _was_paused
	Sfx.ui(self, "ui")

# --- What the buttons do (also called by the tests) -----------------------------------

## Throw away whatever's fighting and start wave `n` now.
func start_wave(n: int) -> void:
	for e in get_tree().get_nodes_in_group("enemy"):
		e.remove_from_group("enemy")
		e.remove_from_group("pushable")
		e.queue_free()
	main.debug_start_wave(n)
	if open:
		toggle()

## Set off this floor's event on the wave being fought now (it ends with the wave).
func floor_event() -> void:
	if main.events == null or main.level == null or main.wave_alive <= 0:
		return
	var options: Array = main.events.BY_FLOOR.get(main.level.id, [])
	if not options.is_empty():
		main.events.wave_started(main.wave, false, options[0])
	if open:
		toggle()

func clear_wave() -> void:
	main.wave_alive -= main.reserve.size()   # The reserves never come.
	main.reserve.clear()
	for e in get_tree().get_nodes_in_group("enemy"):
		if not e.is_dying():
			e.take_damage(999, "blade", false)

## Spawn an enemy a short way off in the direction you're aiming, already hunting you.
## Scenes are instanced; scripts (bosses, prisoners) are built with new().
func spawn(scene_path: String) -> Node:
	var p: Node2D = main.player
	var res: Resource = load(scene_path)
	var e: Node2D = res.instantiate() if res is PackedScene else res.new()
	if e.get_node_or_null("CollisionShape2D") == null:
		var cs := CollisionShape2D.new()
		cs.name = "CollisionShape2D"
		cs.shape = CircleShape2D.new()
		e.add_child(cs)
	var spot: Vector2 = p.global_position + p.aim * 160.0
	var space := p.get_world_2d().direct_space_state
	var q := PhysicsRayQueryParameters2D.create(p.global_position, spot, 1 | 8 | 64)   # walls, pit rims, half walls
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		spot = hit.position - p.aim * 24.0
	e.position = spot
	main.get_node("Enemies").add_child(e)
	if main.mode == "combat":
		e.died.connect(main._on_enemy_died)
		main.wave_alive += 1
	e.start_hunting()
	if "boss_name" in e:
		main._announce_boss(e)
	return e

## A guard with a temperament (see Temperament.gd), beside you.
func spawn_temper(t: String) -> Node:
	var e := spawn("res://scenes/Enemy.tscn")
	if e != null:
		e.set_temperament(t)
	return e

func give(id: String) -> void:
	main.player.give_weapon(id, not Arsenal.is_throwable(id))
	if Arsenal.uses_bolts(id):
		main.player.bolts = main.player.max_bolts

## The best weapon of each class (you carry one of each) and every throwable.
func give_all() -> void:
	for c in Arsenal.CLASS_ORDER:
		main.player.give_weapon((Arsenal.CLASSES[c] as Array).back(), false)
	for id in Arsenal.WEAPONS.keys():
		if Arsenal.is_throwable(id):
			main.player.give_weapon(id, false)
	main.player.bolts = main.player.max_bolts

func max_levels() -> void:
	var p: Node = main.player
	for id in p.owned:
		if Arsenal.is_throwable(id):
			continue
		while p.levels.get(id, 1) < Arsenal.max_level(id) - 1:
			p.apply_upgrade("lvl:" + id)

func add_points(n: int) -> void:
	main.purse += n
	main.score += n

func heal() -> void:
	var p: Node = main.player
	p.health = p.max_health
	p.armor = p.armor_max
	p.bolts = p.max_bolts
	p.health_changed.emit(p.health, p.max_health)

func reset_save() -> void:
	SaveData.wipe()
	main.best_score = 0

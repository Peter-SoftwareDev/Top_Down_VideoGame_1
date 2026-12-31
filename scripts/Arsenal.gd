extends RefCounted
## Combat branch: every weapon, what it costs on the racks, and how it grows.
##
## A weapon is bought once (on a rack on the map) and kept for the run. It starts at
## level I, deliberately modest. Kills with it fill its MASTERY; once the mastery is
## there, the next level can be bought between waves. Level IV is a fork: pick one of
## two versions, which shapes how the weapon plays.
##
## Melee weapons are combos: one entry per hit in dmg / knock / arc / cd.
## A negative knock pulls the guard towards you (the flail).
##
## Every weapon has a JOB, the thing only it does (its "job" entry, merged into its stats at
## every level). They all work through footing (see Enemy.gd): wear it down, then kick.
##   skillet   "heavy_bong": a held blow rings every head around (stuns them all)
##   sword     "finisher_breaks": a clean chain's last cut takes his footing outright
##   pike      "edge_push": a thrust at a man with a drop, water or fire behind him takes his
##             footing and drives him over the edge
##   flail     "wraps": goes round shields and braced guards; "whirl": a held blow swings
##             all the way round and hooks everyone in reach
##   maul      "crush": a man it sends into a wall takes this many wounds more
##   sling     "foot": each stone knocks this much footing off, from afar; "interrupts": a
##             stone breaks a wind-up (even the Gaoler's charge)
##   bow       "downed_mult": arrows hit a man off his feet (off balance or stunned) this many
##             times as hard

## Kills with a weapon needed before each level can be bought, and its price.
const MASTERY_NEED := {2: 4, 3: 9, 4: 15, 5: 25, 6: 40}
const LEVEL_PRICE := {2: 150, 3: 250, 4: 400, 5: 650, 6: 950}
const ROMAN := ["", "I", "II", "III", "IV", "V", "VI"]
## Past the fork, every weapon with one grows on: V "Masterwork" (+1 damage a hit, a harder knock),
## then VI, a second fork (FORGE). Each opens only once you've beaten this many bosses.
const BOSSES_NEED := {5: 2, 6: 3}
const FORGE := {
	"keen": {"name": "Keen", "desc": "15% faster: every swing, draw and reload."},
	"brutal": {"name": "Brutal", "desc": "Knocks 40% harder: drive them into the room."},
}
## Carry limit for throwables.
const MAX_ITEMS := 3

const WEAPONS := {
	"rusty": {
		"name": "Rusty blade", "short": "Blade", "kind": "melee", "anim": "slash", "price": 0,
		"levels": [
			{"dmg": [1, 1], "knock": [110.0, 170.0], "arc": [100.0, 100.0], "cd": [0.3, 0.42], "reach": 52.0},
		],
		"desc": "What you walked in with. It will not get better.",
	},
	"fists": {
		"name": "Bare fists", "short": "Fists", "kind": "melee", "anim": "thrust", "price": 0,
		"desc": "Quick jabs that knock a man off his feet. Then grab him.",
		"levels": [
			{"dmg": [1, 1, 1], "knock": [60.0, 60.0, 240.0], "arc": [70.0, 70.0, 90.0], "cd": [0.16, 0.16, 0.36], "reach": 44.0},
			{"dmg": [1, 1, 1], "knock": [70.0, 70.0, 300.0], "arc": [72.0, 72.0, 95.0], "cd": [0.14, 0.14, 0.34], "reach": 46.0},
			{"dmg": [1, 1, 2], "knock": [80.0, 80.0, 380.0], "arc": [75.0, 75.0, 100.0], "cd": [0.13, 0.13, 0.32], "reach": 48.0},
		],
		"forks": {
			"a": {"name": "Iron knuckles", "desc": "Every punch hits for 2.", "set": {"dmg": [2, 2, 2]}},
			"b": {"name": "Flurry", "desc": "A four-punch chain, faster.", "set": {"dmg": [1, 1, 1, 2], "knock": [70.0, 70.0, 70.0, 420.0], "arc": [75.0, 75.0, 75.0, 100.0], "cd": [0.1, 0.1, 0.1, 0.32]}},
		},
	},
	"sword": {
		"name": "Gaolwarden's sword", "short": "Sword", "kind": "melee", "anim": "slash", "price": 300,
		"desc": "Keep the rhythm: a clean chain's last cut takes his footing.",
		"job": {"finisher_breaks": true},
		"levels": [
			{"dmg": [1, 1], "knock": [120.0, 150.0], "arc": [100.0, 100.0], "cd": [0.28, 0.38], "reach": 54.0},
			{"dmg": [1, 1, 1], "knock": [120.0, 120.0, 420.0], "arc": [105.0, 105.0, 140.0], "cd": [0.24, 0.24, 0.45], "reach": 56.0},
			{"dmg": [1, 1, 2], "knock": [130.0, 130.0, 560.0], "arc": [110.0, 110.0, 150.0], "cd": [0.2, 0.2, 0.45], "reach": 58.0},
		],
		"forks": {
			"a": {"name": "Whirlwind", "desc": "The finisher is a full spin that hits all around you.", "set": {"spin": true, "arc": [110.0, 110.0, 360.0], "knock": [130.0, 130.0, 620.0]}},
			"b": {"name": "Duellist", "desc": "Faster cuts, a wider parry window, and every parry ripostes.", "set": {"cd": [0.17, 0.17, 0.4], "parry_bonus": 0.12, "riposte": true}},
		},
	},
	"pike": {
		"name": "Pike", "short": "Pike", "kind": "melee", "anim": "thrust", "price": 300,
		"desc": "Long reach. Drives men back, and over any edge behind them.",
		"job": {"edge_push": true},
		"levels": [
			{"dmg": [1], "knock": [220.0], "arc": [30.0], "cd": [0.45], "reach": 84.0, "lunge": 120.0},
			{"dmg": [1, 1], "knock": [240.0, 240.0], "arc": [32.0, 32.0], "cd": [0.36, 0.36], "reach": 90.0, "lunge": 150.0},
			{"dmg": [1, 2], "knock": [300.0, 320.0], "arc": [36.0, 36.0], "cd": [0.32, 0.32], "reach": 98.0, "lunge": 170.0},
		],
		"forks": {
			"a": {"name": "Skewer", "desc": "Both thrusts hit for 2 and drive guards back hard.", "set": {"dmg": [2, 2], "knock": [380.0, 420.0]}},
			"b": {"name": "Long step", "desc": "Huge reach and a lunge that carries you into the thrust.", "set": {"reach": 125.0, "lunge": 280.0}},
		},
	},
	"maul": {
		"name": "Iron maul", "short": "Maul", "kind": "melee", "anim": "smash", "price": 400,
		"desc": "Smashes shields. A man it sends into a wall is crushed.",
		"job": {"crush": 2},
		"levels": [
			{"dmg": [1], "knock": [520.0], "arc": [120.0], "cd": [0.85], "reach": 58.0, "breaks_shields": true, "delay": 0.24},
			{"dmg": [2], "knock": [600.0], "arc": [130.0], "cd": [0.78], "reach": 60.0, "breaks_shields": true, "delay": 0.22},
			{"dmg": [2], "knock": [700.0], "arc": [140.0], "cd": [0.62], "reach": 62.0, "breaks_shields": true, "delay": 0.19},
		],
		"forks": {
			"a": {"name": "Quake", "desc": "The slam stuns everyone close by.", "set": {"quake": 110.0}},
			"b": {"name": "Heft", "desc": "Swing it almost as fast as a sword.", "set": {"cd": [0.42], "delay": 0.14}},
		},
	},
	"skillet": {
		"name": "Cook's skillet", "short": "Skillet", "kind": "melee", "anim": "slash", "price": 200,
		"desc": "BONG. Easy to parry with. Hold it and every head around rings.",
		"job": {"heavy_bong": 85.0},
		"levels": [
			{"dmg": [1], "knock": [200.0], "arc": [120.0], "cd": [0.42], "reach": 48.0, "stun": 0.5, "parry_bonus": 0.25},
			{"dmg": [1], "knock": [220.0], "arc": [120.0], "cd": [0.4], "reach": 50.0, "stun": 0.6, "parry_bonus": 0.25, "reflect": true},
			{"dmg": [1, 1], "knock": [220.0, 260.0], "arc": [120.0, 120.0], "cd": [0.32, 0.4], "reach": 50.0, "stun": 0.9, "parry_bonus": 0.3, "reflect": true},
		],
		"forks": {
			"a": {"name": "Dinner bell", "desc": "Every BONG stuns everyone around the one you hit.", "set": {"bong_radius": 90.0}},
			"b": {"name": "Cast iron", "desc": "Hits for 2, and swatted bolts fly back twice as deadly.", "set": {"dmg": [2, 2], "reflect_mult": 2}},
		},
	},
	"flail": {
		"name": "Chain flail", "short": "Flail", "kind": "melee", "anim": "thrust", "price": 350,
		"desc": "Goes round shields. Hooks a man and yanks him to your boot.",
		"job": {"wraps": true, "whirl": true},
		"levels": [
			{"dmg": [1], "knock": [-260.0], "arc": [50.0], "cd": [0.75], "reach": 110.0, "stun": 0.3},
			{"dmg": [1], "knock": [-280.0], "arc": [55.0], "cd": [0.6], "reach": 115.0, "stun": 0.5},
			{"dmg": [2], "knock": [-300.0], "arc": [60.0], "cd": [0.55], "reach": 125.0, "stun": 0.5},
		],
		"forks": {
			"a": {"name": "Grapple", "desc": "Yanked guards land at your feet stunned for a second.", "set": {"knock": [-380.0], "stun": 1.0}},
			"b": {"name": "Morning star", "desc": "A wide, spiked swing that hooks several at once.", "set": {"arc": [100.0], "dmg": [2]}},
		},
	},
	"crossbow": {
		"name": "Crossbow", "short": "Xbow", "kind": "crossbow", "anim": "strike", "price": 350, "ammo": 8,
		"desc": "Slow to reload, hits hard at range. Comes with 8 bolts.",
		"levels": [
			{"dmg": 1, "reload": 1.2, "knock": 160.0},
			{"dmg": 2, "reload": 1.1, "knock": 180.0},
			{"dmg": 2, "reload": 0.8, "knock": 200.0},
		],
		"forks": {
			"a": {"name": "Piercing", "desc": "Bolts punch through two guards.", "set": {"pierce": 2}},
			"b": {"name": "Repeater", "desc": "Reloads in under half a second.", "set": {"reload": 0.45}},
		},
	},
	"bow": {
		"name": "Shortbow", "short": "Bow", "kind": "bow", "anim": "strike", "price": 300, "ammo": 8,
		"desc": "Hold to draw. Hits a man off his feet twice as hard. Uses bolts as arrows.",
		"job": {"downed_mult": 2},
		"levels": [
			{"dmg_quick": 1, "dmg_full": 1, "draw": 0.9, "knock_quick": 100.0, "knock_full": 300.0, "cd": 0.3},
			{"dmg_quick": 1, "dmg_full": 2, "draw": 0.8, "knock_quick": 110.0, "knock_full": 340.0, "cd": 0.3},
			{"dmg_quick": 1, "dmg_full": 2, "draw": 0.55, "knock_quick": 120.0, "knock_full": 380.0, "cd": 0.25},
		],
		"forks": {
			"a": {"name": "Volley", "desc": "A full draw looses three arrows in a fan.", "set": {"volley": 3}},
			"b": {"name": "Hunter", "desc": "A full draw hits for 3 and knocks guards flying.", "set": {"dmg_full": 3, "knock_full": 560.0}},
		},
	},
	"sling": {
		"name": "Sling", "short": "Sling", "kind": "sling", "anim": "strike", "price": 150,
		"desc": "Endless stones. Knocks men off their feet from afar, and breaks their wind-ups.",
		"job": {"foot": 2.0, "interrupts": true},
		"levels": [
			{"dmg": 0, "knock": 260.0, "stun": 0.6, "cd": 0.9},
			{"dmg": 0, "knock": 300.0, "stun": 1.0, "cd": 0.75},
			{"dmg": 1, "knock": 320.0, "stun": 1.0, "cd": 0.7},
		],
		"forks": {
			"a": {"name": "Heavy stone", "desc": "Hurls guards back and stuns them for longer.", "set": {"knock": 520.0, "stun": 1.6}},
			"b": {"name": "Quick hands", "desc": "Sling a stone every 0.4 seconds.", "set": {"cd": 0.4}},
		},
	},
	"wasps": {
		"name": "Jar of wasps", "short": "Wasps", "kind": "throw", "anim": "strike", "price": 120,
		"desc": "Shatters into a cloud. Stung guards go berserk and attack each other.",
		"levels": [{"radius": 85.0, "confuse": 5.0}],
	},
	"grease": {
		"name": "Bucket of oil", "short": "Oil", "kind": "throw", "anim": "strike", "price": 100,
		"desc": "A slick of oil. Guards slip in it and slide twice as far when hit.",
		"levels": [{"radius": 80.0, "life": 15.0}],
	},
	"firepot": {
		"name": "Fire pot", "short": "Fire", "kind": "throw", "anim": "strike", "price": 150,
		"desc": "A jar of burning pitch. Splashes a pool of fire. Lights oil and straw. Mind your feet.",
		"levels": [{"radius": 60.0}],
	},
	"riftshard": {
		"name": "Rift shard", "short": "Rift", "kind": "throw", "anim": "strike", "price": 180,
		"desc": "Shatters into Rift lightning. Arcs through iron floors, water and armoured guards.",
		"levels": [{}],
	},
	"frostglass": {
		"name": "Frostglass", "short": "Frost", "kind": "throw", "anim": "strike", "price": 175,
		"desc": "A pale Rift stone that drinks heat. Freezes a circle: water to walk on, men solid. Mind your feet.",
		"levels": [{"radius": 90.0, "splash": 60.0, "freeze": 3.0}],
	},
}

## Weapons come in three classes, and you carry ONE of each: buying a weapon of a class you
## already hold replaces the old one (it goes back to its rack, and you get half its price
## back). Weakest first in each list. Throwables are carried alongside, up to 3 of each.
const CLASSES := {
	"sidearm": ["rusty", "skillet", "sword"],
	"heavy": ["flail", "pike", "maul"],
	"ranged": ["sling", "bow", "crossbow"],
}
const CLASS_ORDER := ["sidearm", "heavy", "ranged"]
const CLASS_NAMES := {"sidearm": "Sidearm", "heavy": "Two-hander", "ranged": "Ranged", "throw": "Throwable"}

## "sidearm", "heavy", "ranged", or "throw" for throwables.
static func weapon_class(id: String) -> String:
	for c in CLASSES:
		if (CLASSES[c] as Array).has(id):
			return c
	return "throw" if is_throwable(id) else "sidearm"

## Hotbar order: sidearm, two-hander, ranged, then the throwables.
static func slot_rank(id: String) -> int:
	var c := weapon_class(id)
	var i := CLASS_ORDER.find(c)
	if i >= 0:
		return i
	return 10 + WEAPONS.keys().find(id)

## What you get back for a weapon you trade in for a better one of its class.
static func trade_in(id: String) -> int:
	return int(WEAPONS.get(id, {}).get("price", 0) / 2)

static func max_level(id: String) -> int:
	var w: Dictionary = WEAPONS[id]
	return w.levels.size() + (3 if w.has("forks") else 0)

## Stats for a weapon at a level (1-based). Level IV is level III with the fork applied.
static func stats(id: String, level: int = 1, fork: String = "", fork2: String = "") -> Dictionary:
	var w: Dictionary = WEAPONS.get(id, WEAPONS["rusty"])
	var levels: Array = w.levels
	var s: Dictionary = (levels[clampi(level, 1, levels.size()) - 1] as Dictionary).duplicate(true)
	var job: Dictionary = w.get("job", {})
	for k in job:
		s[k] = job[k]
	if level >= 4 and w.has("forks") and w.forks.has(fork):
		var over: Dictionary = w.forks[fork].set
		for k in over:
			s[k] = over[k]
	if level >= 5 and w.has("forks"):
		if s.has("dmg"):
			s["dmg"] = _scaled(s.dmg, 1.0, 1)
		if s.has("knock"):
			s["knock"] = _scaled(s.knock, 1.1)
		if s.has("dmg_full"):
			s["dmg_full"] = int(s.dmg_full) + 1
	if level >= 6 and fork2 == "keen":
		for k in ["cd", "reload", "draw"]:
			if s.has(k):
				s[k] = _scaled(s[k], 0.85)
	elif level >= 6 and fork2 == "brutal" and s.has("knock"):
		s["knock"] = _scaled(s.knock, 1.4)
	return s

## A stat (a number, or a list of them, one per hit) times `mult`, plus `add`.
static func _scaled(v: Variant, mult: float, add: int = 0) -> Variant:
	if v is Array:
		var out := []
		for x in v:
			out.append(int(x) + add if (x is int) else float(x) * mult + add)
		return out
	if v is int:
		return int(v) + add
	if v is float:
		return float(v) * mult + add
	return v

## Throwables get better further down (Main.item_quality: 0 plain, 1 fine, 2 masterwork):
## a quarter more radius and time a step.
const QUALITY_NAME := ["", "Fine", "Masterwork"]
static func item_stats(id: String, quality: int) -> Dictionary:
	var s := stats(id)
	var k := 1.0 + 0.25 * clampi(quality, 0, 2)
	for key in ["radius", "splash", "life", "confuse", "freeze"]:
		if s.has(key):
			s[key] = float(s[key]) * k
	return s

static func level_name(id: String, level: int, fork: String = "", fork2: String = "") -> String:
	if level >= 6 and FORGE.has(fork2):
		return "VI " + FORGE[fork2].name
	if level == 5:
		return "V Masterwork"
	if level >= 4 and WEAPONS[id].has("forks") and WEAPONS[id].forks.has(fork):
		return "IV " + WEAPONS[id].forks[fork].name
	return ROMAN[clampi(level, 0, 6)]

static func is_throwable(id: String) -> bool:
	return WEAPONS.get(id, {}).get("kind", "") == "throw"

static func uses_bolts(id: String) -> bool:
	var k: String = WEAPONS.get(id, {}).get("kind", "")
	return k == "crossbow" or k == "bow"

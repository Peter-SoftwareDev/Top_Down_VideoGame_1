extends RefCounted
## Wave modifiers: risk for reward. Between waves you're offered three for the next wave (from
## wave 2, never a boss wave). Take any, all or none: each makes the wave harder and raises its
## purse by its bonus (they add up). Shown as icon cards in the break screen (UpgradeTree.gd) and
## as icons in the wave box while the wave is on (HUD.gd). The effects are applied in Main.gd.
##
##   sharp    they hit for one more
##   quick    their wind-ups are a quarter shorter
##   crowd    four more guards, and room for four more on the floor
##   bolts    two more crossbowmen
##   steady   half again as much footing
##   glass    every hit on you does one more
##   hungry   nobody drops food
##   sheer    a fall (pit, water, molten iron) kills you, as it does them

const MODS := {
	"sharp": {"icon": "sword", "tint": Color(1.0, 0.45, 0.4), "label": "Sharp", "desc": "They hit for one more.", "bonus": 0.6, "who": "foe", "short": "Hit +1"},
	"quick": {"icon": "hourglass", "tint": Color(1.0, 0.75, 0.4), "label": "Quick", "desc": "Their wind-ups are a quarter shorter.", "bonus": 0.5, "who": "foe", "short": "Faster attacks"},
	"crowd": {"icon": "skull", "tint": Color(1.0, 0.6, 0.55), "label": "Swarm", "desc": "Four more guards, and room for four more on the floor.", "bonus": 0.4, "who": "foe", "short": "+4 guards"},
	"bolts": {"icon": "crossbow", "tint": Color(1.0, 0.8, 0.6), "label": "Bolts", "desc": "Two more crossbowmen.", "bonus": 0.3, "who": "foe", "short": "+2 crossbows"},
	"steady": {"icon": "feet", "tint": Color(0.75, 0.85, 1.0), "label": "Steady", "desc": "They have half again as much footing.", "bonus": 0.4, "who": "foe", "short": "Harder to topple"},
	"glass": {"icon": "heart", "tint": Color(0.8, 0.8, 0.9), "label": "Glass", "desc": "Every hit on you does one more.", "bonus": 0.5, "who": "you", "short": "Hits on you +1"},
	"hungry": {"icon": "heal", "tint": Color(0.6, 0.55, 0.5), "label": "Hungry", "desc": "Nobody drops food.", "bonus": 0.25, "who": "you", "short": "No food drops"},
	"sheer": {"icon": "pit", "tint": Color(0.75, 0.5, 0.95), "label": "Sheer drop", "desc": "A fall kills you, as it does them.", "bonus": 0.75, "who": "you", "short": "Falls kill you"},
}
const OFFERED := 3
const FROM_WAVE := 2

## Three different modifiers for wave `next_wave`, or none (too early, or a boss wave).
static func offer(rng: RandomNumberGenerator, next_wave: int, boss_waves: Array) -> Array:
	if next_wave < FROM_WAVE or boss_waves.has(next_wave):
		return []
	var ids: Array = MODS.keys()
	var out: Array = []
	while out.size() < OFFERED and not ids.is_empty():
		var id: String = ids[rng.randi() % ids.size()]
		ids.erase(id)
		out.append(id)
	return out

## Each card shows its cost and its pay: `who` is who it favours ("foe": they get stronger,
## a red skull; "you": you get weaker, a red heart), `short` the cost in a few words, and the
## pay is the bonus, a green coin and +N%.

## The purse multiplier for a set of modifiers: 1 + the sum of their bonuses.
static func purse_mult(ids: Array) -> float:
	var m := 1.0
	for id: String in ids:
		m += float(MODS.get(id, {}).get("bonus", 0.0))
	return m

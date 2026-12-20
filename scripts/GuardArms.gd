extends RefCounted
## What each hunter fights with, and how that changes the way he fights. Enemy.weapon holds the
## id (the art reads it to pick the sprite); Enemy._apply_arms() applies the profile below to
## his stats once he's ready. Main.gd picks a weapon for each hunter as he joins a wave (pick()),
## with more variety as the waves go on, the way temperaments come in.
##
##   sword    the baseline: today's speed and reach
##   spear    strikes from further back (long reach and lunge, a narrow thrust), but is slow to
##            recover: get inside it
##   axe      a slower wind-up, hits for one more and cleaves wide
##   mace     blunt: staggers you (slowed, no dodging for a moment) and cracks an extra point of armour
##   cudgel   a lighter mace: a shorter stagger, no armour cracking
##   club     the Gaoler's: heavy, slow, wide
##   hammer   a furnace hand's overhead slam: a long wind-up and a blow that lands where it falls
##   tongs    a furnace hand's quick, short jab
##   glass    a Rift-touched's shard blade: fast and erratic (short wind-ups, lots of feints)
##   crossbow a crossbowman's (his close-in jab is a sword's)
##
## Each reads on the wind-up: the tell's shape (Enemy._draw_tell) and its length (windup).
## Only blades (sword, glass) drop a blade to throw when he dies (Grabbable.gd).

## Multipliers on the hunter's own stats (1.0 = as he is), and extras:
##   reach     added to attack_range (he starts his attack from further out)
##   lunge     multiplies the lunge's distance (speed)
##   hit       added to how close the lunge must come to land (the weapon's own length)
##   dmg       added to every blow
##   tell      the wind-up's shape on the floor ("" keeps his own)
##   stagger   seconds you're staggered by a blow; armour: extra armour points cracked
##   blade     drops a blade (to throw) when he dies
const PROFILES := {
	"sword": {"tell": "lunge", "blade": true},
	"spear": {"reach": 28.0, "lunge": 1.35, "hit": 14.0, "windup": 1.1, "recover": 1.5, "tell": "thrust"},
	"axe": {"windup": 1.35, "dmg": 1, "hit": 6.0, "recover": 1.2, "knock": 1.3, "tell": "heavy"},
	"mace": {"windup": 1.15, "stagger": 0.6, "armour": 1, "knock": 1.15, "tell": "lunge"},
	"cudgel": {"windup": 1.05, "stagger": 0.35, "tell": "lunge"},
	"club": {"windup": 1.25, "knock": 1.25, "hit": 6.0, "tell": "heavy"},
	"hammer": {"windup": 1.35, "dmg": 1, "hit": 10.0, "recover": 1.3, "stagger": 0.4, "tell": "slam"},
	"tongs": {"windup": 0.85, "reach": -6.0, "lunge": 0.8, "recover": 0.85, "tell": "lunge"},
	"glass": {"windup": 0.75, "feint": 0.5, "recover": 0.7, "tell": "lunge", "blade": true},
	"crossbow": {},
}

## What each kind of hunter may carry, and from which wave: [id, weight, from_wave].
const ARMS := {
	"Enemy": [["sword", 6.0, 1], ["spear", 2.0, 3], ["axe", 1.5, 4], ["cudgel", 1.5, 2], ["mace", 1.0, 6]],
	"Shieldbearer": [["sword", 3.0, 1], ["spear", 2.0, 1]],
	"Champion": [["sword", 1.0, 1]],
	"PaleHunter": [["spear", 1.0, 1]],
	"Crossbowman": [["crossbow", 1.0, 1]],
	"Gaoler": [["club", 1.0, 1]],
	"FurnaceHand": [["hammer", 1.0, 1], ["tongs", 1.0, 1]],
	"RiftTouched": [["glass", 1.0, 1]],
}

## A weapon for a hunter of `kind` (his script's name) joining wave `wave`.
static func pick(kind: String, wave: int, rng: RandomNumberGenerator) -> String:
	var options: Array = ARMS.get(kind, [])
	var total := 0.0
	for o: Array in options:
		if wave >= int(o[2]):
			total += float(o[1])
	if total <= 0.0:
		return ""
	var r := rng.randf() * total
	for o: Array in options:
		if wave >= int(o[2]):
			r -= float(o[1])
			if r <= 0.0:
				return String(o[0])
	return String(options[0][0])

static func profile(id: String) -> Dictionary:
	return PROFILES.get(id, {})

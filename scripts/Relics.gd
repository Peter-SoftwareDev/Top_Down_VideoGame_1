extends RefCounted
## Relics: after each boss (and every fifth wave of free play) you choose one of three. Each
## changes a RULE, not a number, so the run bends round what you've taken. You keep them for the
## run. The effects live where they act (Player.has_relic; Enemy.gd for the wall slam).
##
## `sym` is its picture: [icon, badge icon, badge text], as in the upgrade trees. Names are
## placeholders until the story's settled.

const ALL := {
	"stormwall": {"name": "Storm wall", "sym": ["wall", "bolt", ""], "tint": Color(0.65, 0.85, 1.0), "desc": "Men slammed into a wall call down lightning. It can hit you too."},
	"burstplate": {"name": "Burst plate", "sym": ["torso", "star", ""], "tint": Color(1.0, 0.8, 0.5), "desc": "A piece of armour knocked off you bursts: everyone close is thrown back."},
	"frostfoot": {"name": "Frost foot", "sym": ["feet", "frostglass", ""], "tint": Color(0.75, 0.92, 1.0), "desc": "Roll at water and it freezes ahead of you."},
	"cinderstep": {"name": "Cinder step", "sym": ["feet", "flame", ""], "tint": Color(1.0, 0.6, 0.3), "desc": "Your roll leaves a line of fire behind you."},
	"runthrough": {"name": "Run through", "sym": ["hands", "arrow", ""], "tint": Color(0.95, 0.9, 0.75), "desc": "Crates and blades you throw go straight through men and keep going."},
	"glassedge": {"name": "Glass edge", "sym": ["sword", "", "x2"], "tint": Color(1.0, 0.55, 0.5), "desc": "Your blade hits twice as hard. Your armour soaks nothing."},
	"boulder": {"name": "Boulder", "sym": ["torso", "lock", ""], "tint": Color(0.75, 0.72, 0.68), "desc": "Blows can't move you. Your roll is shorter, and rotten boards break under you."},
	"backdrop": {"name": "Come back swinging", "sym": ["pit", "back", ""], "tint": Color(0.8, 0.65, 1.0), "desc": "Falling costs you nothing, and you land with a slam that floors everyone close."},
	"echo": {"name": "Second boot", "sym": ["boot", "", "x2"], "tint": Color(1.0, 0.85, 0.55), "desc": "Every kick is followed by another, free."},
	"sharedpain": {"name": "Shared pain", "sym": ["heart", "skull", ""], "tint": Color(1.0, 0.5, 0.6), "desc": "When your blade cuts a man, whoever's nearest him is cut too."},
	"coldblood": {"name": "Cold blood", "sym": ["hourglass", "frostglass", ""], "tint": Color(0.7, 0.9, 1.0), "desc": "A perfect dodge freezes the man who swung."},
	"backhand": {"name": "Backhand", "sym": ["fist", "boot", ""], "tint": Color(1.0, 0.9, 0.6), "desc": "A parry hurls him back like a kick."},
}
const OFFERED := 3
## Take none of them and you get coin instead.
const COIN := 200

## Three you don't have (fewer once you've nearly all of them).
static func offer(rng: RandomNumberGenerator, have: Dictionary) -> Array[String]:
	var ids: Array = ALL.keys().filter(func(id: String) -> bool: return not have.has(id))
	var out: Array[String] = []
	while out.size() < OFFERED and not ids.is_empty():
		var id: String = ids[rng.randi() % ids.size()]
		ids.erase(id)
		out.append(id)
	return out

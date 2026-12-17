extends RefCounted
## Temperaments: in the wave game, a fighter may have a character of his own. Each has a clear
## strength and a clear way to beat it, a mark over his head, and his own colours.
##
##   COWARD        Won't attack unless two friends are close, or you're busy with someone else.
##                 Caught alone, he runs for the others, shouting for help. Quick on his feet and
##                 a little tougher, and a blow from behind while you're tied up hits double.
##                 Beat him: get him alone; a running man is easy to kick into something.
##                 Looks: a hood instead of a helm, no cloak, a mustard-yellow tabard.
##   BLOODTHIRSTY  Always first in, chases hard, hits for one more and lunges further; when a
##                 friend falls near him he goes into a frenzy. Reckless: a long recovery after
##                 every attack, and he doesn't watch his footing (lead him along a pit edge).
##                 Looks: bare-headed, bronze gauntlets, a dark crimson tabard.
##   SLY           Hangs back and works round behind you while you fight the others; strikes
##                 while you're mid-swing, with a quicker wind-up, more feints, and one more
##                 wound from behind. Fragile, and if you turn to face him he backs away: keep a
##                 wall at your back. Looks: a dark hood and cloak, a near-black tabard.
##   SERGEANT      (One a wave, from wave 6.) Tougher; barks the orders that tighten the squad
##                 (see Squad.gd). Kill him first and they lose their formation and their nerve.
##                 Looks: the crested bronze helm with its crest dyed blue, and a royal-blue
##                 cloak and sash (the sash across his chest shows his rank from the front).

const COWARD := "coward"
const BLOODTHIRSTY := "bloodthirsty"
const SLY := "sly"
const SERGEANT := "sergeant"

const NAMES := {COWARD: "Coward", BLOODTHIRSTY: "Bloodthirsty", SLY: "Sly", SERGEANT: "Sergeant"}
const COLORS := {COWARD: Color(0.95, 0.88, 0.55), BLOODTHIRSTY: Color(0.9, 0.2, 0.18), SLY: Color(0.6, 0.75, 0.62), SERGEANT: Color(1.0, 0.8, 0.3)}

## Which temperaments each kind of fighter can have (by script file). Bosses and prisoners
## have none; sergeants are picked separately (guards and shieldbearers only).
const ALLOWED := {
	"Enemy": [COWARD, BLOODTHIRSTY, SLY],
	"Crossbowman": [COWARD, SLY],
	"Shieldbearer": [COWARD, BLOODTHIRSTY],
	"Hound": [COWARD, BLOODTHIRSTY],
	"Gaoler": [BLOODTHIRSTY],
	"FurnaceHand": [BLOODTHIRSTY, SLY],
	"RiftTouched": [BLOODTHIRSTY, SLY],
}
const SERGEANT_FROM := ["Enemy", "Shieldbearer"]

## Gear changes (tier, or -1 to take it off) and cloth dyes for layered humans.
## A dye is [hue, saturation x, value x, from hue (-1 any colour, -2 grey cloth too), width].
const LOOKS := {
	COWARD: {"gear": {"head": 1, "back": -1, "feet": 2},
		"dyes": {"torso": [0.125, 0.9, 1.08, 0.0, 0.07], "head": [0.13, 0.9, 1.0, -2.0]}},
	BLOODTHIRSTY: {"gear": {"head": -1, "back": -1, "hands": 3},
		"dyes": {"torso": [0.985, 1.2, 0.72, 0.0, 0.07]}},
	SLY: {"gear": {"head": 1, "back": 1},
		"dyes": {"head": [0.36, 0.9, 0.5, -2.0], "back": [0.36, 0.9, 0.55, -2.0], "torso": [0.36, 0.5, 0.5, 0.0, 0.07]}},
	SERGEANT: {"gear": {"head": 3, "back": 4, "weapon": 7},
		# The crest's red sits at hue 0.97-0.04; the helm's bronze starts at 0.07, so the
		# window (0.005 +- 0.045) takes the crest and leaves the bowl.
		"dyes": {"back": [0.62, 1.0, 0.95, 0.0, 0.09], "head": [0.62, 1.0, 0.95, 0.005, 0.045]}},
}

## How likely a fighter on wave `n` is to have a temperament.
static func chance(wave: int) -> float:
	return 0.0 if wave < 2 else minf(0.2 + 0.06 * wave, 0.7)

static func kind_of(e: Node) -> String:
	var sc: Script = e.get_script()
	return sc.resource_path.get_file().get_basename() if sc != null else ""

## Pick temperaments for a wave's fighters (not bosses or their minions).
static func assign(fighters: Array, wave: int, rng: RandomNumberGenerator) -> void:
	var p := chance(wave)
	var sergeant_done := wave < 6 or fighters.size() < 5
	fighters.shuffle()
	for e in fighters:
		var k := kind_of(e)
		if not sergeant_done and SERGEANT_FROM.has(k):
			e.set_temperament(SERGEANT)
			sergeant_done = true
			continue
		var options: Array = ALLOWED.get(k, [])
		if options.is_empty() or rng.randf() >= p:
			continue
		e.set_temperament(options[rng.randi() % options.size()])

## Draw his mark over his head: a white flag, a drop of blood, a dagger, a sergeant's chevrons.
static func draw_mark(o: CanvasItem, t: String, at: Vector2, alpha: float) -> void:
	var c: Color = COLORS[t]
	c.a = alpha
	var dark := Color(0.08, 0.06, 0.08, alpha * 0.8)
	match t:
		COWARD:
			o.draw_line(at + Vector2(-3, 4), at + Vector2(-3, -6), dark, 2.0)
			o.draw_line(at + Vector2(-3, 4), at + Vector2(-3, -6), Color(0.75, 0.65, 0.5, alpha), 1.0)
			o.draw_colored_polygon(PackedVector2Array([at + Vector2(-2, -6), at + Vector2(5, -5), at + Vector2(3, -3), at + Vector2(5, -1), at + Vector2(-2, -1)]), c)
		BLOODTHIRSTY:
			o.draw_circle(at + Vector2(0, 1), 3.2, dark)
			o.draw_circle(at + Vector2(0, 1), 2.6, c)
			o.draw_colored_polygon(PackedVector2Array([at + Vector2(-2.4, 0), at + Vector2(0, -5), at + Vector2(2.4, 0)]), c)
		SLY:
			o.draw_line(at + Vector2(0, 5), at + Vector2(0, -6), dark, 3.0)
			o.draw_line(at + Vector2(0, 2), at + Vector2(0, -6), Color(0.85, 0.88, 0.9, alpha), 1.5)
			o.draw_line(at + Vector2(-3, 2), at + Vector2(3, 2), c, 1.5)
			o.draw_line(at + Vector2(0, 3), at + Vector2(0, 5), Color(0.5, 0.35, 0.2, alpha), 1.5)
		SERGEANT:
			for k in 2:
				var y := float(k) * 3.5 - 3.0
				o.draw_polyline(PackedVector2Array([at + Vector2(-4, y - 2), at + Vector2(0, y + 1), at + Vector2(4, y - 2)]), dark, 2.5)
				o.draw_polyline(PackedVector2Array([at + Vector2(-4, y - 2), at + Vector2(0, y + 1), at + Vector2(4, y - 2)]), c, 1.5)

# Art direction: characters and set dressing

What we aim for, why, and where each rule lives in the sprite pipeline
(`tools/pixelart/sprite_engine.py`, `people.py`, `humans.py`, `characters.py`).
Collected from pixel-art tutorials, artist write-ups and game art breakdowns, and checked
against our own sprites.

## The look

Grounded, beautiful medieval. Muted earthy colour, believable anatomy, period clothing and
armour, and a single warm key light that makes every figure feel like it's standing in the
torchlit room. Readable first: a figure must read from its silhouette alone before any
shading is added.

## Form and light

- **One key light, upper left.** Shade every form from that light: lit side, a turn into
  shadow, the far side dark. Never shade around the edges of a shape (pillow shading); it
  flattens forms and is the most common mistake. *Engine:* every part has a real surface
  normal and is lit from `LIGHT`; polygons get only a gentle edge rounding.
- **Soft wrap, no hard terminator.** Light wraps a little past the edge of a form.
  *Engine:* `b = 0.2 + 0.72 * (d * 0.7 + 0.3) ** 1.15`.
- **A faint bounce, never pure black.** Deep shadows keep a little reflected light; the
  darkest tone of every ramp is a hue-shifted dark, not black. *Engine:* a faint rim term
  (0.12) on edges turned away from the light.

## Colour

- **Hue-shift every ramp.** Shadows lean cool (towards purple/blue), highlights warm
  (towards yellow). Saturation is strongest in the mid tones and shadows; highlights are
  muted. Six or seven tones per material.
- **A muted, earthy palette.** Undyed linen, wool, woad blue, madder red, velvet, quilted
  cloth, leather, grey iron, aged bronze. Keep saturated colour for what matters: Rift glass,
  molten metal, blood.
- **Natural skin.** No grey or pink "toy" skin.


**Brightness.** The world is gloomy, not black: the ambient tint (`Main.GLOOM`, a cool
(0.70, 0.68, 0.76)) leaves floors, walls and figures readable everywhere, so long fights are easy
on the eyes, and torches still throw warm pools that stand out. (It was near-black when the game
was a stealth game; who can see you is still decided by `Fx.light_level`, not by what's drawn.)
Draw art for this level: a floor or wall that only reads under a torch is too dark. Keep floors
**mid-value** too, and clear of the combat overlay colours drawn over them at low alpha: wind-up
orange and white glints, hound and Gaoler red, Rift teal, the pale blue footing arc, the yellow
off-balance ring, and Frostglass's pale blue-white ice. Very pale stone would swallow them (the
Cistern's cool stone is the closest today).
## Clusters, not noise

- **No dithering on characters.** At 32-52 px it reads as noise, and because a dither pattern
  is fixed to the screen while the figure moves, it shimmers from frame to frame ("boiling").
  *Engine:* `Pixels.tone()` bands tones cleanly.
- **No lone pixels.** A single pixel of a tone surrounded by another reads as a speck.
  *Engine:* `_declutter()` folds it into its neighbours.
- **Contact lines.** Where one part passes in front of another, the part behind darkens one
  step along the edge, so overlapping limbs separate.

## Outline

- **Selective outline.** The outline takes a dark shade of the colour it borders, lighter on
  the lit side (top and left) and near-black on the shadow side. No uniform black line.
  *Engine:* `characters.outline()` for finished sheets; `CharacterSprite._outline()` at runtime
  for stacked human layers. Keep the two in step.

## Materials

- **Metal reads by reflection.** Polished metal mirrors its surroundings: a dark band where it
  reflects the floor and walls below the horizon, a pale band above, and a small, sharp
  highlight. Keep reflections muted; oversaturated glints look like plastic. *Engine:* the
  metal branch in `Frame._write()`.
- **Cloth** is matte: broad soft forms, a few folds drawn as dark creases with a lit edge
  above, hems that hang and swing.
- **Glow** (molten metal, Rift glass) is reserved and small: seams and cracks, not whole
  surfaces.

## Proportion and anatomy

- **Measure from real landmarks.** Chin, shoulder (acromion), hip joint, knee and ankle sit
  where they do on a real man, scaled to the body below the chin; only the head is drawn a
  little large for readability. That makes people about **five heads** tall (bosses and brutes
  keep the same rule on bigger bodies). *Engine:* `HUMAN`, `BRUTE` and `BOSS` in `people.py`.
- **Shoulders wider than the chest.** The arms hang *outside* the trunk, so there is a sliver of
  daylight between arm and waist, closed by the hands at the hips. A chest as wide as the
  shoulders makes a sack with the arms glued to it. Hanging arms sit a little in front of the
  trunk, so a contact line separates them.
- **A visible neck**, the shoulders sloping down from it; shoulders set too low read as hunched.
- **Tapered limbs**: a shoulder cap, the upper arm narrowing to the elbow, a forearm that
  swells below the elbow and narrows to the wrist; a thigh tapering to the knee and a calf.
- **Hands reach mid-thigh**: the wrist level with the crotch. In profile the hanging hand sits
  at the side of the thigh, a little forward, never at the groin.
- **Elbows bow outward**, never in towards the body. Facing the camera, an arm swinging towards
  or away from you bends mostly in depth, so the elbow stays near the line from shoulder to hand
  (foreshortened, not splayed into a hands-on-hips pose).
- **Contrapposto at rest**: the pelvis slides over the weight leg and that hip rises, the weight
  leg slants in so its foot sits under the body, the free leg's knee softens and turns in, the
  shoulders tilt the other way and the head settles over the weight foot. Keep it gentle: at
  this size a strong shift reads as a drunken lean.
- **Feet clear the frame.** Every figure stands a pixel above the bottom of its frame so the
  outline under the soles isn't cut off (`_foot_room()`; the game's `lift` is a pixel lower).

## Animation

- **Walk**: contact and passing poses; 8 frames. The body is **highest on the passing pose**
  and lowest on contact (about a pixel). A step is about two thirds of a leg long, not a
  lunge. The front foot lands **heel first** (toe up) and the back foot **pushes off its toes**
  (heel up). Arms swing opposite the legs; facing you, only the arm swinging towards you
  rises, never both at once.
- **Planted feet stay put**; a sliding foot reads as skating.
- **Secondary motion**: cloaks, capes, hoods and long robes trail the body by a beat and swing.
  In profile they stream back; facing you they swing side to side. Attacks throw the cloth the
  other way from the lunge. *Engine:* `J["sway"]`, `J["trail"]`, `humans.swayed()`.
- **Idle**: breathing lifts the **chest and shoulders** (the hips stay put), a stirring cloak,
  and a **blink**.
- **Attacks come off a braced stance**: the lead foot (the off-hand side) steps in, the rear foot
  braces behind, the knees soften; a thrust is a lunge. Feet together makes every blow look
  weightless. Wind-ups read clearly: a fist drawn back beside the ribs, a blade cocked by the
  ear, two hands gathered above the head for a smash (never arms straight up: that's cheering).
- **Attack timing**: short anticipation (too long feels like input lag), a decisive strike pose,
  hold the impact a little, a longer recovery. The game draws weapon trails, so the body
  doesn't need smear frames.
- **Sub-pixel movement for free**: rendering at 4x and reducing means small motions shift edge
  pixels rather than jumping whole pixels, which keeps idles smooth.
- **Grab and throw** (8 more rows per direction): `grab` stoops and reaches low, takes hold and
  hauls up to the chest. `carry` / `carry_walk` hold a man up in front at chest height, leaning
  back against his weight; the walk with him is shorter-strided and wider-footed and sinks
  harder onto each step, the hands jolting with it. `carry_over` / `carry_over_walk` hold a
  crate, blade or stone over the head, hands under it. `heave` is the throw, and it must not
  read as a strike: **both hands**, wound back behind the head, brought over, released forward
  off a long step, then a follow-through. The man being held plays `held` (lifted, hands
  clawing at the arms holding him, legs kicking; the game raises the sprite off its shadow
  and draws him over you when he is held towards the screen), and when thrown, `tumble`
  (sprawled, arms flung out, legs kicked up; the game tips the sprite back along his flight).
  The hound is lifted by the scruff with its legs paddling, and goes over and over when thrown.
  Bosses can't be grabbed, but their sheets carry the rows so every sheet has the same layout.
- **Throwables** (`tools/pixelart/items.py`, drawn only through `Thrown.draw_thing`): a nailed
  plank crate with an X brace and iron corner straps (8 tumbling frames), a guard's arming
  sword (16 turns, for lying at any angle and spinning in flight), and a Rift stone, a dark
  crystal with teal light that pulses (4 frames, over a soft glow). While your hands are full
  the weapon is slung (not drawn). The grab prompt (the hand icon) sits on a dark disc with a
  pale rim: on its own the brown glove disappears against boards and crates.

## Faces

- **Two eyes a pixel either side of the bridge of the nose, under a brow.** The brow is the
  skin under it one tone darker (it keeps the light's direction); without it a face this small
  reads blank. A shadow under the nose, a mouth if there's no beard. *Engine:*
  `humans.body_details()`; brows and shadows only ever land on bare skin.
- **Hair from behind**: cropped hair stops at the nape, so the neck shows; long hair falls to
  the collar.
- Helmets and hoods throw the brow into shadow; the eyes look out from under the brim.
- **One uniform, many faces.** The guards share their gear but not their face: six bodies
  (`humans.GUARD_FACES`) vary skin (fair, ruddy, olive, dark), hair (cropped, shaggy, bald;
  dark, red, fair, grey) and beard (full, short along the jaw, a drooping moustache, stubble,
  clean-shaven), and one carries an old scar. Each guard picks one at random
  (`Enemy.GUARD_FACES`). Under a coif the skin and beard still show, so they stay people.
- **A bald crown is round**: a lone pixel on the top row of the head is trimmed.

## Arms and armour

Grounded first: every piece is modelled on a real one, worn the way it was worn. The old
empire's relics (tier 3) and the bosses are where a little fantasy is allowed: bronze of an
older age, Rift glass, forge heat in the seams.

| Piece | Modelled on | What makes it read |
|---|---|---|
| Hood | 14th-century hood with a shoulder cape and liripipe | the face in shadow under the rim; the tail down the back |
| Gaolwarden helm | kettle hat (chapel de fer) over a mail coif | a domed crown with a ridge; the brim's top seen from above as a crescent *above* the eyes, never a band across them (that reads as goggles) |
| Imperial bronze helm | Roman imperial-Gallic helm | brow ridge, hinged cheek pieces framing the face, a flared neck guard, a fore-and-aft crest |
| Leather jerkin | sleeveless jerkin over a linen shirt | front lacing, a belt, a short flared skirt; the shirt sleeves show |
| Mail and tabard | mail hauberk with elbow sleeves, open-sided tabard | mail as **rows of rings** (every other row a tone darker on the lit side, counted from the chest so it moves with the body); never a checker, which is dither noise. The tabard belted, the key on the breast |
| Bronze cuirass | anatomical muscle cuirass with pteruges | sternum and pectoral lines, two shoulder lames, leather strips with studs; the Rift-glass inset |
| Gloves, gauntlets | gauntlet-cuffed gloves; hourglass gauntlets | a flared cuff wider than the wrist |
| Leg wraps, boots, greaves | winingas; calf boots; greaves, poleyns, sabatons | cross-gartering; a turned-down boot top; a knee cop with a side wing |
| Cloaks | a half-circle cloak pinned on the right shoulder | from the front it hangs *behind* you: only the drape over the shoulders and the brooch show (not a coat). From behind, folds fall from the shoulders |
| Shieldbearer's helm (guards only, tier 4) | Norman nasal helm (11th-12th century) over the coif | a tall cone with a lit ridge, apex tipped forward, a brow band, a nasal bar between the eyes: a pointed silhouette beside the kettle hat's brim |
| Shieldbearer's brigandine (guards only, tier 4) | 15th-century brigandine over a mail hauberk | red cloth studded with **rows of brass rivet heads** (staggered, one row per plate), the mail's sleeves and hem below, small iron spaulders. Worn by the Shieldbearer |
| Sergeant's cloak and sash (guards only, back tier 4) | a field sash worn as the mark of rank | the cloak plus a sash from the right shoulder across the chest to a knot and tails at the left hip, drawn on the cloak layer so it lies over the tabard. Red in the sheet; the sergeant temperament dyes it, the cloak and his helm's crest royal blue, so he reads from the front, not only from behind |
| Gaolwarden (boss) | 13th-century great helm | the flat top plate seen from above, a drum narrowing to the crown, a brass cross down the face with the sights either side |
| Forgemaster (boss) | hounskull bascinet, plate harness | the snouted visor and mail aventail, a ridged breastplate, a fauld of lames at the hips, **laminated pauldrons** stepping down the arm and couters at the elbows. Round balls for shoulders and knees read as a toy soldier |

Plate is metal (reflected horizon band, sharp glint); mail is a duller, matte grey (`mail`
ramp) so the two read apart at a glance.

**Weapons in hand** (`tools/pixelart/weapons.py`). Every guard is armed, in every animation
row. A weapon is drawn in its own coordinates (along it from the fist, across it) and laid into
the frame at the weapon hand, at an angle picked per animation frame, so it follows the pose:
hanging point-down and a little forward at rest, swinging with the arm on the walk, cocked
back over the shoulder on the wind-up and brought down in a descending cut on the strike,
flailing loose when he's lifted off his feet or thrown. Facing you or away it is foreshortened
when it points along your line of sight, and drawn behind the head when raised. On the human
paper-doll it is its own layer ("weapon", the tier = the index in `weapons.TIERS`), between
the cloak and the helmet. The human frame is 48x56 and the Gaoler's 56x60 so a weapon held out
or raised stays inside the frame.

| Who | Carries | What makes it read |
|---|---|---|
| Guard (`Enemy.weapon`, picked by `GuardArms.gd`) | arming sword, bearded axe, flanged mace, cudgel, boar spear (a falchion is drawn too, unused) | the cross guard and bright fuller on a sword; the axe's hooked beard; the mace's flanges; the cudgel's swell and iron band; the spear's leaf head and lugs, **gripped low and stood upright beside him at rest**, levelled to attack |
| Sergeant | a longer sword with a gilt guard and pommel and a blue grip | gold where the others are iron and bronze, the blue of his sash |
| Shieldbearer | a sword, or a short spear behind the shield | the same leaf head on a shorter shaft |
| Crossbowman | a crossbow levelled in both hands; a short sword in its scabbard on the off hip | the prod across the stock; the scabbard's iron chape |
| Gaoler | a heavy iron-banded club | twice banded, thick at the end, scaled to the brute |
| Furnace Hand | a smith's hammer, or tongs with a glowing bar in the jaws (one sheet each) | a square iron head on a short haft; the orange of the hot iron (the bellows are drawn by the game) |
| Rift-Touched | a jagged blade of Rift glass grown out of his forearm | teal crystal from the elbow past the fist, a brighter core |

**The wind-up says which weapon is coming** (`Enemy.ATTACK_ANIMS`): a sword is cocked over the
shoulder and comes down in a cut (`strike`); a spear (or tongs) is drawn back and driven out in a
long thrust (`thrust`); an axe, the Gaoler's club and a hammer go up high overhead and come down
(`smash`); a mace or cudgel is cocked behind the head and swept (`slash`). Facing you the blow
comes down across him rather than straight at you, so it never foreshortens to nothing; from
behind it shows outside him or past his shoulder.

A blade he drops is drawn from the same shapes (`tools/pixelart/items.py`: `blade`,
`blade_sergeant`, `blade_glass`), so the one on the floor is the one he carried. Which weapons
drop one is the weapon's (`GuardArms.gd`: sword and glass). Pommels and guards are plain wheels,
discs and bars.

**Temperament colours** (`scripts/Temperament.gd`, `CharacterSprite._dye`). A coward, a
bloodthirsty or a sly guard, and the sergeant's cloak, are recoloured at runtime by hue: only
saturated cloth near the target hue changes; grey metal, mail, leather and outlines don't.
So when redrawing gear, keep the Gaolwarden cloth (tabard, brigandine, cloak) on the `red`
ramp, keep trims, keys, brooches and rivets on `gold` (outside the dye's hue window), and keep
iron and mail grey. A new cloth colour on a uniform piece will escape the dyes.

**Paper-doll order.** Each gear layer keeps only the pixels where it lies in front of the body,
so the stacking order in `CharacterSprite.ORDER` only settles gear against gear. The cloak
goes after the torso and hands facing you (so its drape over the shoulders shows) and from
behind; in profile it goes first. `characters.lineup()` stacks the preview the same way.

## Checklist for new characters

1. Silhouette reads in solid black.
2. Five-head proportions from real landmarks, shoulders wider than the chest, a visible neck,
   outward elbows, hands at mid-thigh.
3. Materials from the muted ramps; saturated colour only where it means something.
4. Metal shows its reflected band; cloth folds and hems hang.
5. Anything that hangs (cape, robe, hood, weed, chains) is given sway.
6. Attacks come off a braced stance; armour is modelled on a real piece.
7. Faces: brows, eyes, a shadow under the nose; a blink in the idle.
8. Look at it at 1x in the game's torchlight, not only zoomed in.

## Set dressing

Furnishings (`tools/pixelart/decor.py`) are drawn with the same renderer, ramps, light and
selective outline as the people, so a room and the people in it look painted by one hand.

- **Three-quarter top-down.** Boxes show a lit top and a darker front face; cylinders (barrels,
  mugs, candles) a round-shaded body and an elliptical lit top.
- **Furniture is scaled to the people**: a bed is about as long as a person is tall, a mug a
  couple of pixels.
- **Rugs lie flat, without an outline**: borders, a medallion and a lattice, a fringe at the ends,
  some wear in the middle.
- **Hangings**: vertical folds that catch the light, a rod with finials, tassels at the hem.
- **Things on a table sit wholly on its top**: every drawn pixel and the contact shadow inside
  the tabletop with a pixel or two to spare, nothing hanging off an edge or standing half on it.
  Set them forward on a narrow table so the tallest cup clears its far edge. `floors.py` refuses
  to write a floor that breaks this (`check_tabletops`), and the game's tests check the built
  scenes too. A flipped piece is mirrored round its own position (`Decor.gd`), so flipping
  never moves it.
- **Theme each room.** The cells get straw, buckets and chains; the hall gets a runner and
  hangings; working rooms get their tools. Keep saturated colour for hangings and rugs, the
  places a room's owner would have spent money.
- **Floors are scaled to the people too.** A person is about 40 px tall, so a flagstone is
  roughly half that: courses of about 15–27 px, worn, with grime drifting into the corners
  (`dressed_slabs(scale=0.42, worn=0.8)` on the Holding Cells). Floorboards are 7 px wide. Big
  slabs or broad planks read as bathroom tile.
- **Things flush with the floor match the floor's value.** A pit's coping, a basin's kerb: stay
  close to the floor's own value so the opening reads by its darkness, not by a bright frame.
  Check the value in a screenshot, not in the albedo: the floor renders darker than its colours
  suggest once the gloom and normals have had their say.
- **Raised things show their height**: a low wall is rough, unmortared blocks with a short front
  face and a stone or two fallen at its foot, not a heap of pebbles; a crate is a boarded lid
  with battens and iron corners and casts a shadow down and right.

## The world map

`tools/worldmap/` builds the map of [WORLD.md](WORLD.md) from the land up, following its
"Rules for the map". What makes it believable, and what to keep if it's changed:

- **Shape, then climate, then water, then people.** The heightmap carries the story's bones
  (`terrain.py`: the spine of the Teeth, the three pass saddles, the March's plateau, the Rift,
  the Inner Sea and the Narrows, the Vela's and the Zarrin Rud's valleys); rain comes off the
  ocean on westerly winds and is wrung out on windward slopes; rivers carve their valleys and
  drain to a sea, the Rift or the Salt Waste. Settlements and roads come last (`people.py`), from
  what the land offers.
- **Ports only at harbours**: a river mouth, a sheltered bay, the Narrows. **Cities** at
  confluences and crossings with farmland round them; **towns** on the fertile land that feeds
  them, so they thin out on uplands and vanish in the desert except along the river.
- **Roads** are least-cost paths: cheap in valleys and on gentle ground, dear on slopes, in
  marsh and forest, nearly impossible in the mountains except up the pass corridors, and dear
  across big rivers except at a town's bridge. Each road makes the next cheaper along it, so they
  join into networks. Bridges at towns, fords in the country.
- **The look**: parchment, an inked coast with ripple lines, the sea in a pale wash; mountains as
  lit peaks with a hatched east face (light from the north-west, like the sprites), hills as arcs,
  woods as little trees (round crowns in the west, conifers in the north), strip fields round
  the settlements; the Rift an inked abyss with cliff hachures, the unknown east fading to mist.
  Names in each people's style; region names in letter-spaced red capitals, seas and rivers in
  blue italic, the dead lands in dark italic.
- **Landmarks break the land up.** A uniform terrain reads as noise: give each region features
  its people would name (a lone volcano, a great peak, lakes, a fen, hills a river cuts through,
  a sand sea, islands). Big water is surrounded by peoples: a landmark sea has shores on every
  side. The Rift wanders, sends chasms into the land and closes as canyons; its far side shows
  for a hundred kilometres before the mist takes it, so the world doesn't simply stop.
- **Every edge has a reason.** The map shows the known world inside a frame of what bounds
  it: the Western Ocean (storms, deep water, no farther shore found), the Everlasting Ice to the
  north behind its tundra, the black-gravel desert and the Sunwall to the south. Nobody lives on
  them, and past them the paper fades to blank. Lush land with no one in it reads as a mistake.
- **The Rift can't be walked round.** It runs on as a canyon under the northern ice and down
  through the waterless desert to the Sunwall's foot: wherever it ends, another barrier begins.
- **Secret things stay off it**: the wyrmkite riders' eyries.

## Frostglass (frost)

A Rift stone gone cold. Its colour is the `rime` ramp, **pale blue-white, never the Rift's teal**,
so frost and Rift lightning never read alike.

- **The stone** (icon `frostglass`, appended last in `icons.py`; thrown sprite `items.py`
  `frostglass`, 8 turning frames, drawn by `Thrown.draw_thing`): a faceted gem, lit top facet
  bright, the shadow facet cool, frost glints. The Rift shard is a long single splinter; this is
  a squat cut stone.
- **Ice** (`tools/pixelart/frost.py` → `assets/art/fx/ice_floor.png`, `ice_water.png`,
  `ice_thaw.png`; drawn by `FrostArt.draw_patch`): tileable 64x64 textures laid in world space,
  so patches line up. Floor ice is a pale sheet with fine cracks, each with a bright lip on its
  lit side; frozen water is darker and deeper, with trapped bubbles and long straight cracks. A
  patch is a roughened circle with a soft halo of hoarfrost, a bright rim and a slow glint.
- **Melted holes** (`FrostArt.draw_hole`): fire or steam punches a hole through, and the edge
  is ragged (ice snaps, it doesn't curve) with a bright broken lip, a splinter or two lying in
  it, dark water with a slow ripple (or wet floor) showing through, and a darker ring of
  meltwater soaking the ice round it.
- **Thaw** (the warning before it breaks): the thaw cracks fade in over the ice, it darkens and
  goes glassy, the rim breaks up and the glint goes out.
- **Frozen solid** (`shaders/frozen.gdshader` via `CharacterSprite.set_frozen`, switched on by
  `frozen_t` in `Enemy`/`Player._update_sprite`): the figure turns to ice (light tones lighter),
  a crust of hoarfrost lines the silhouette inside and a rind of ice one pixel outside, a few
  pixels glint, motes of frost drift up, and **the pose holds**. It is unshaded: frozen is a
  state to spot at a glance, so the ice keeps its own pale light instead of sinking into the dark.
  Works on every CharacterSprite (humans, the Gaoler, hounds, the player).
- **The burst** (`Fx.frost_burst`): a white flash squashed onto the floor, a frosty ring, ice
  splinters thrown out and snow settling over the splash.

## Icons and the HUD

The HUD and the racks speak in pictures first, words second (`tools/pixelart/icons.py`,
`scripts/Icons.gd`).

- **One icon per thing**, 24x24, drawn with the character renderer (same light, ramps and
  selective outline), so an icon on a rack belongs to the same world as the people. Weapons lie
  on the diagonal, hilt at bottom left, point at top right.
- **Show the button, not its name**: keycaps and a mouse with the right button lit, beside the
  picture of what it does.
- **State by colour, not text**: gold and pulsing = you can, now; dimmed with a red price = not
  yet; a green tick = nothing it can do for you.
- **Signs read in the dark**: a rack's icon, price and glow are drawn unshaded; the rack itself
  is lit like everything else.
- **At most one short line of text** on a prompt (an item's name, what armour changes).
- **Draw the feature that names the thing, big.** A flail is its chain (three fat links with
  holes, the ball hanging free), a skillet its rim (a lit oval round a dark inside), a cloak
  its gathered collar, brooch and folds, a bucket its staves, hoops and bail. Without that
  feature a flail is a mace, a skillet a ball, a cloak a tent.
- **Only real objects.** No parts from two things at once (a nasal bar under a kettle hat's
  brim reads as a mushroom stem). Gear icons show the pieces the guards actually wear.
- **Shade contrast inside the icon**, not just against the background: a rim lighter than the
  inside, a cuff darker than the glove; two dark irons side by side read as one blob.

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

- About **five and a half heads** tall for people (bosses and brutes keep the same rule on
  bigger bodies). Small sprites tend to exaggerate the head; we deliberately don't, for a
  grounded look.
- **Sloping shoulders**, a chest that narrows to the waist, the cloth spreading again over
  the hips.
- **Tapered limbs**: a shoulder cap, the upper arm narrowing to the elbow, a forearm that
  swells below the elbow and narrows to the wrist; a thigh tapering to the knee and a calf.
- **Elbows bow outward**, never in towards the body; hanging arms are nearly straight, with the
  forearm angling slightly away from the body (the carrying angle).
- **Contrapposto at rest**: weight on one leg, the hip shifted, shoulders tilting the other way.

## Animation

- **Walk**: contact and passing poses; 8 frames. The body is **highest on the passing pose**
  and lowest on contact (about a pixel). Arms swing opposite the legs.
- **Planted feet stay put**; a sliding foot reads as skating.
- **Secondary motion**: cloaks, capes, hoods and long robes trail the body by a beat and swing.
  In profile they stream back; facing you they swing side to side. Attacks throw the cloth the
  other way from the lunge. *Engine:* `J["sway"]`, `J["trail"]`, `humans.swayed()`.
- **Idle**: a breathing rise and fall, a stirring cloak, and a **blink**.
- **Attacks**: short anticipation (too long feels like input lag), a decisive strike pose,
  hold the impact a little, a longer recovery. The game draws weapon trails, so the body
  doesn't need smear frames.
- **Sub-pixel movement for free**: rendering at 4x and reducing means small motions shift edge
  pixels rather than jumping whole pixels, which keeps idles smooth.

## Checklist for new characters

1. Silhouette reads in solid black.
2. Five-and-a-half-head proportions, sloping shoulders, outward elbows.
3. Materials from the muted ramps; saturated colour only where it means something.
4. Metal shows its reflected band; cloth folds and hems hang.
5. Anything that hangs (cape, robe, hood, weed, chains) is given sway.
6. Faces: brows, eyes, a shadow under the nose; a blink in the idle.
7. Look at it at 1x in the game's torchlight, not only zoomed in.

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
- **Theme each room.** The cells get straw, buckets and chains; the hall gets a runner and
  hangings; working rooms get their tools. Keep saturated colour for hangings and rugs, the
  places a room's owner would have spent money.

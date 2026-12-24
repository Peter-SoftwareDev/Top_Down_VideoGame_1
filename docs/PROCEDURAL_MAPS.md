# Procedural floors from prebaked sections

**Goal:** a new map every run, built from hand-made rooms that fit together, with a great
variety of interesting rooms, and a map that still flows: no dead ends to be trapped in, the set
pieces where they belong, every floor still feeling like its floor.

**Status:** the Holding Cells can be built from sections in the game, with their art: Options,
*New map every run (Holding Cells, early)*, off by default. `tools/levels/sections.py` holds the
catalogue (thirteen rooms, the Treadwheel landmark among them) and the generator; its `--export`
writes the catalogue and 300 layouts to `assets/levels/sections_cells.json`. `scripts/FloorBuilder.gd`
turns the run's layout into the floor, stitching the rooms' baked art (`tools/pixelart/bake_section.py`,
mirrored copies by `tools/pixelart/mirror_sections.py`) and dressing the doorways and sealed sockets.
All 300 are checked in the game: every rack, the boss's ground and every wave entrance can be
walked to from the cage.

```
python3 tools/levels/sections.py              # preview maps for seeds 1-6 (build/map_previews/)
python3 tools/levels/sections.py 42 7 99      # those seeds
python3 tools/levels/sections.py --check      # check the catalogue (nothing blocks a doorway)
python3 tools/levels/sections.py --export     # catalogue + 300 layouts for the game
```

**In the game** (`scripts/FloorBuilder.gd`): the run picks one of the layouts. Each room's walls,
pits, rotten planks, torches, racks and dressing become the same nodes the hand-made floors use.
Walls go between the rooms with doorways where the layout opens them, and the floor's outer wall
keeps the hand-made floor's gates (so the floors still join up after the victory). The hand-made
floor's 20 racks are shuffled over the rooms' rack spots, then their corners, so the floor sells
exactly what it always did. Wave entrances are where a rim room has a door socket on its outer
side. Shallow water paints the material map.

Roadmap item 4 (`docs/ROADMAP.md`). Gameplay leads; art makes the kit.

---

## The idea in one picture

A floor stays 2200 x 2000 (so the camera, the cage, joining the floors after the victory and the
waves all work as now). It's a **grid of 4 x 4 cells, 550 x 500 each**. Each cell holds one
**section**: a small room made by hand, with its walls, hazards, racks, torches and dressing laid
out inside. A section can span more than one cell: the boss's ground is 2 x 2, and long halls
could be 2 x 1.

Every side of a section has a **door socket** in its middle (120 px wide, like today's gates). A
section says which sides it can open on. The generator joins neighbours through their sockets.
An unused socket gets a **wall cap** (a short length of wall that seals it).

## How a floor is built (the generator)

1. **The boss's ground** goes first: the 2 x 2 hall, somewhere along the floor.
2. **The cage** you arrive in goes in the free cell farthest from it.
3. **Doorways:** a random spanning tree over the rooms (everything joined), then **a few more
   doorways for loops** (3 now). Loops mean there are always two ways round a fight: you can't
   be cornered in a dead end.
4. **Every other cell** gets a section whose door sides cover the doorways it needs. The pick is
   weighted:
   - **The floor's needs come first:** at least 2 rooms with racks, 2 hazard rooms and 3 wave
     entrances.
   - **Entrances belong on the rim,** since the waves come in from outside.
   - **No room more than twice** on a floor, and **never the same room twice side by side**.
     The limit gives way only if nothing else fits.
5. **Mirroring** doubles the catalogue for free: top-down walls don't rotate well, but they do
   flip left to right.

**What 500 seeds give today:** no failures, every room reachable, and no room more than twice
on most floors (three or four times on about a sixth, because the catalogue is still small).

## Rules that keep the map flowing (now, and next)

| Rule | Why | Status |
|---|---|---|
| Everything reachable from the cage | Obvious | Done (checked) |
| 3+ loops | No dead-end traps; fights can circle | Done |
| Cage far from the boss | The floor is a journey | Done |
| Nothing solid or deadly in a doorway's approach (120 wide, 90 deep) | Doorways are never traps | Done (`--check`) |
| Racks, hazards and entrances guaranteed | Each floor plays its game | Done |
| No repeats side by side, ≤2 of a room | Variety | Done |
| Hazard rooms not next to the cage | A fair start | Next |
| Racks spread apart | You walk the floor to shop | Next |
| **Open seams:** some neighbours joined by a wide arch, not a door | Breathing room; the map stops feeling like boxes | Next |
| **2–3 socket positions per side** (left, middle, right) | Fights don't always funnel through the middle | Next |
| A **landmark** room per floor (always there, somewhere) | You learn the floor's identity, not its layout | Next |
| **2 x 1 halls** and **L-shaped** rooms | Shape variety | Next |
| **Run seed** on the tally; share a good map | Players love this | Later |

## The art kit (with the art chat)

Today `tools/pixelart/bake_floor.py` paints **a whole floor** as one image (albedo, normal map,
and the material map that drives footsteps, fire and lightning). For sections:

- **Each section is baked on its own:** `<floor>_<section>_albedo/normal/materials.png`, 550 x 500
  (or 1100 x 1000), from the section's layout. Mirrored variants flip the sprite (and the normal
  map's red channel).
- **Seams:** where two sections meet, their floors must join cleanly. A 32 px band at each edge
  in the floor's **neutral material** (e.g. worn flagstone in the Cells), with the section's own
  materials blending into it, means any two sections butt together.
- **Doorway and wall-cap pieces:** a threshold (worn stone, a door frame, a portcullis track) for
  an open socket, and a sealed version for a capped one, per floor style.
- **Room dressing sets:** each room type gets its own decor so it reads at a glance (cells: straw
  beds, buckets, chains; barracks: bunks, a weapon stand; storeroom: crates and sacks). The decor
  sprites exist (`tools/pixelart/decor.py`); the room sets choose and arrange them.
- **Landmarks** per floor: a big, unmistakable piece (the Judgement Hall's dais, the cistern's
  great reservoir, the foundry's furnace, the arena's ring).

### Art kit: what exists now (the Holding Cells)

- **Section floors:** `python3 tools/pixelart/bake_section.py` bakes every Cells section into
  `assets/art/sections/cells_<id>_{albedo,normal,materials}.png`. Each room type has its own floor
  (rock and straw in the cell row, boards in the barracks and round the treadwheel, earth in the
  kennels, a channel and grate in the drain, rough rock round the oubliette and the drop, a bronze
  inlay in the Judgement Hall) over the neutral dressed slabs.
  - **Seam band:** a 32 px border course of kerb slabs runs along every edge, so any two sections
    butt together, meeting across a double kerb.
  - **Materials** are baked at full resolution (id x 40 per pixel). The floor's 16 px grid doesn't
    divide 550 x 500, so the game samples cell centres from these when it builds a floor.
  - **Mirroring:** flip left to right and invert the normal map's red channel. Never flip decor
    sprites: mirror their positions only, because they're lit from the upper left.
- **Doorways and caps** (decor.py, placed per socket by the game):
  - an open doorway: `threshold_cells_ns`/`_ew` (a worn sill across the seam, 120 x 64) and
    `quoin_cells` (dressed stone on the wall ends, 40 x 52; `quoin_cells_top` on north-south walls);
  - a sealed socket: `cap_cells_ns` (a bricked-up arch with a lintel on the wall's face) and
    `cap_cells_ew` (rubble infill seen from above).
- **Dressing:** `DRESSING` in `sections.py` replaces each room's decor features, so a room reads
  at a glance. New pieces: crate, crate_stack, bunk, chains, stocks, cauldron, ledger_desk.
  `--check` now also keeps solid dressing out of doorways.
- **The landmark:** `treadwheel`, the great treadwheel crane that winds the cage chain up from
  the Drop. It has its own section ("landmark" tag, once). The generator should always place it.
- **Mock-ups:** `python3 tools/pixelart/mock_floor.py 1 2 3` renders generated floors in the real
  art (`build/map_previews/mock_cells_<seed>.png`): baked floors, walls with the doorways cut,
  thresholds, caps, dressing, torchlight. Two are kept here: [seed 2](procedural/mock_cells_2.png),
  [seed 3](procedural/mock_cells_3.png).

Landmarks for the other floors (proposed): the Cistern's water-lifting wheel (a noria), the
Foundry's water-driven trip-hammer, and the Arena's great portcullis gate.

## A catalogue to grow (ideas for each floor)

**The Holding Cells** (prototype): cage landing, cell row, guard post, oubliette, chain bridge,
storeroom, drain, barracks, kennels, crossroads, long hall, the Judgement Hall (boss).
To add: the records room (ledger desks and shelves of paper: fire spreads fast if you light it),
the stocks yard (an open courtyard with low walls and the stocks), the drop shaft (a pit you can
kick men down, its rim crumbling), the warden's quarters (a locked rack), the scullery (a cauldron
on its stones, straw underfoot), the wash-house (a trough channel of standing water: lightning)
and the gatehouse (a portcullis track across the floor). The treadwheel is the floor's landmark.
(The art chat suggests dropping the bell tower.)

**The Weeping Cistern:** sluice channel (a gate and its channel), pump room (steam valves), catwalk
span (rotten boards over deep water), flooded vault (ankle water everywhere: lightning heaven),
filter beds (standing water in grids), pipe gallery (low cover of pipes), well shaft (a pit into
the reservoir), boathouse (a moored skiff to kick men into the water from), the great reservoir
(boss 2 x 2).

**The Cinder Foundry:** casting floor (molten moulds), quench room (tanks: steam on demand), ore
track (carts that run along a rail between two doorways), bellows hall (gusts across the room),
slag heap (molten runnels that change), crucible lift (a hanging crucible to tip), cooling yard
(iron plates that conduct), coal store (fire spreads), the furnace (boss 2 x 2).

**The Arena:** the stands (the crowd throws things), the kennel tunnels, the armoury under the
stands (two racks), a stretch of the Drop's rim, the prize room, the chain lift, the champion's
gate (the late fighters come in here), the ring (boss 2 x 2).

**Shared** (any floor, restyled): crossroads, long hall, storeroom, landing.

Aim for **12–16 sections per floor** to start: with mirroring, about 25 variants, and no two runs
alike.

## Getting it into the game (phases)

1. **Prototype** (done): catalogue, generator, previews, checks.
2. **One floor in the game** (done, gray-box): the Holding Cells built from sections at the start of a run, behind
   an Options switch ("New map every run") so the hand-made floor stays the default while it's
   tuned. Sections become scenes (walls, hazards, props) placed at their cells; the Level takes its
   spawn points, boss spot and cage from the sections' markers; the nav grid is rebuilt; floor art
   uses the baked section images (gray-box until art has them).
3. **The art kit** for the Cells (seams, doorways, caps, dressing sets, the landmark).
4. **The other three floors**, each with its machinery (sluices, catwalks, moulds, kennels) living
   inside its sections.
5. **Variety rules** from the table above, and tuning with the playtest bot (fights per room,
   how often you're cornered, time to cross a floor).

## Open questions

- **Size:** keep 2200 x 2000, or let floors grow (5 x 4 cells) now that they can vary?
- **Fixed rooms:** should each floor keep one or two hand-placed, always-there rooms (the landmark,
  the cage), with the rest generated?
- **Seen before:** should a run's map show on the pause screen as you explore?
- **Daily seed:** one map for everyone each day, with a leaderboard?

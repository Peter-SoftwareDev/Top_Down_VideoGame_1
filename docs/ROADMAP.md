# Roadmap: what we're refining

The big open items for the game, tracked over time. The early game is starting to feel good;
these are what's left to get right. We take them a little at a time: each item has where it
stands now, the questions to answer, and the next step. Update the item (and the log at the
bottom) whenever something moves.

**Status:** Not started → Exploring (options on the table) → Decided → Building → Done.
**Who:** which chat leads it. Gameplay is this one; story, art and music have their own.

| # | Item | Status | Who leads |
|---|---|---|---|
| 1 | [Story and world building](#1-story-and-world-building) | Exploring | Story chat |
| 2 | [Armour: scalable, satisfying, useful](#2-armour) | Exploring | Gameplay |
| 3 | [Permanent gains between runs](#3-permanent-gains-between-runs) | Not started | Gameplay + story |
| 4 | [Levels: larger maps, generated from prebaked sections](#4-levels) | Exploring (prototype) | Gameplay + art |
| 5 | [Art: beauty, scale, a real lived-in world](#5-art) | Exploring | Art chat |
| 6 | [The late game: powerful, challenged, always a goal](#6-the-late-game) | Exploring | Gameplay |
| 7 | [Foley](#7-foley) | Building | Audio |
| 8 | [Guards who feel alive: shouts, chatter, humour](#8-guards-who-feel-alive) | Not started | Gameplay + story |
| 9 | [Music: more beauty and variety](#9-music) | Not started | Music + story |
| 10 | [Every run different: choices that shape a run](#10-every-run-different) | Building | Gameplay |

---

## 1. Story and world building

**Goal:** a decided story and world. It may change the game's names and themes, its endings,
and how you arrive at the start of a run.

**Now:** a story bible exists (`docs/WORLD.md`: Oswin Garrow, the Iron Tally, the Rift,
Gloamhold) and is being rewritten in the story chat. Names in the game (bosses, floors, the
"Pit Master", the trees) are placeholders until it's decided.

**Questions:** Who are you, and why do you come back? How do you arrive (the cage, a cell,
something else)? What endings are there? Which names change?

**Next:** settle the frame for a run (who you are, how you arrive, how a run ends), since items 3,
6, 8 and 9 hang on it.

## 2. Armour

**Goal:** a scalable armour system that's satisfying and useful. The current one isn't there yet.

**Now:**
- Every piece you wear soaks a point of a blow, then it's knocked off. You can grab it back.
- The bronze cuirass and helm take two and are heavy: a shorter roll, and rotten catwalks give
  under you.
- Pieces only go up to tier 3, so armour stops growing early.
- Bot data: a full kit (7 points) lets a careful player through almost unhurt (8 damage over
  waves 3-8, against 20 for the old system). Against heavy damage it matches the old system.

**Questions:** What does armour look like at wave 30, so it scales with the late game? What makes
it feel satisfying (sound, the knock-off moment, upgrading a piece)? Should pieces be found, bought,
forged or upgraded? How does it tie into run choices (item 10)?

**Next:** gather what isn't landing when you play it, then propose two or three directions.

## 3. Permanent gains between runs

**Goal:** a reason to play again: things that carry over between runs, and world building around
them.

**Now:** nothing carries over except the best score, best wave and a count of victories
(`SaveData.gd`).

**Questions:** What carries over (unlocked weapons and items, starting choices, a place that
grows, people you free, lore)? How do we keep each run fair, so it's choices that open up rather
than raw power? How does it fit the story (item 1)?

**Next:** wait on item 1's frame, then propose a meta loop.

## 4. Levels

**Goal:**
- larger maps;
- better art for them;
- debugging the maps we create;
- possibly a generated map each run, put together from prebaked sections in many varieties.

**Now:** four handmade floors written by `tools/levels/floors.py`. That script already checks some
mistakes (tables, doorways, racks). The hazards are player-made only.

**Questions:**
- How big is a floor?
- How are sections joined, and what do they promise each other (doorways, hazards, racks)?
- What checks must every generated map pass, such as everything reachable and no soft-locks? (The
  Cistern island soft-lock shows the kind of thing.)

**Prototype (2026-12-24):** `docs/PROCEDURAL_MAPS.md` and `tools/levels/sections.py`. A floor
is a 4 x 4 grid of 550 x 500 sections with a door socket mid-side; the generator places the
boss's 2 x 2 ground, then the cage far from it, a spanning tree plus 3 loops of doorways, and
sections matched to the doorways (racks, hazards and rim entrances guaranteed; no room twice
side by side). Twelve Holding Cells rooms; preview maps per seed. 500 seeds: no failures, all
reachable. The art chat has the brief for the section art kit (seams, doorways, caps, dressing
sets, landmarks).

**In the game (2026-12-24):** Options, *New map every run (Holding Cells, early)*, off by default.
`scripts/FloorBuilder.gd` builds the run's layout (from `--export`'s 300) with the hand-made floor's
gates and racks. Checked in the game: all 300 layouts are walkable from the cage to every rack,
the boss and every wave entrance. Gray-box floor until the art chat's section bake lands.

**Next:** the sections' baked art; then the variety rules (open seams, 2–3 socket positions,
2 x 1 halls, a landmark per floor); then playtests and the bot on generated floors.

## 5. Art

**Goal:**
- more beauty;
- realistic set pieces;
- stories told by the world itself;
- a feeling of scale, of a real outdoors and a lived-in place.

**Now:** led by the art chat (`docs/ART_DIRECTION.md`, `docs/ASSET_ROADMAP.md`). The levels were
just brightened, since this is no longer a stealth game.

**Next:** the art chat proposes a direction for scale and the outdoors. It ties into item 4's
sections.

## 6. The late game

**Goal:** reaching the late game should be awesome, not a drop-off or a slog. The player is
powerful, properly challenged, and rewarded for going on. There's never a "can't get any better,
just waiting to die" moment: always a goal.

**Now:**
- Baseline before the rebalance (`tools/playtest/baseline_4a58de0.md`):
  - weapons maxed by waves 8-10;
  - the upgrade trees run dry around wave 27;
  - the bot never beat the Pit Master.
- The rebalance (main a29c95b) added:
  - veterans and elites;
  - heat after wave 20;
  - weapon levels V and VI;
  - masteries;
  - Oswin Garrow at wave 35.
- Measured after it (`tools/playtest/after_3b66ae3.md`, before relics and warbands):
  - weapons now max out at waves 15-18, and the Pit Master can be beaten;
  - one-off upgrades run out at waves 30-31; after that only repeatable masteries are left;
  - weak spots it found: Oswin fell faster than the waves before him, the heat stopped pressing on
    a masher who kept buying health, and the Pit Master paid no coin.
- Those are fixed (2026-12-25). Masher bot, 4 runs from the same wave-30 kit, before and after:
  - Oswin has a ward to break (his knights) and takes 62 s, was 30;
  - blows land 1 harder every second step of the heat: would-have-died 5.5 times over waves 31-34,
    was 3.5;
  - the Pit Master pays 1000;
  - after wave 30 every fork's other side can be bought (11 more abilities, dearer each time).
- Long runs no longer eat memory (main 4be9752): unused sprite sheets are dropped and old bodies
  fade out. A 25-wave run had reached 2.9 GB; it now levels off at 600–830 MB.

**Questions:** What are the goals past wave 20 (bosses, places, build-defining finds)? Does it end,
or go on forever? What makes the player feel strong *and* tested?

**The ending (the user's idea, 2026-12-31):** Oswin Garrow is the last enemy you should fight.
Killing him sets off relentless, endless waves; a new place opens up, and you run through it to
escape, to the outside world or into the Rift.

**Proposed, not decided:** the men never stop coming, so standing to fight always loses; a one-way
run through a new place, using the room to slow them; a fork near the end, out or into the Rift,
each its own ending. What the endings mean waits on item 1.

**Next:** agree the shape of the escape, then a gray-box of it to play.

## 7. Foley

**Goal:** keep improving the sound of the fighting and the world.

**Now:** the fights, breakables and footsteps use recorded CC0 foley (`tools/audio/foley.py`,
`assets/audio/CREDITS.md`). Voices and much else are still synthesized.

**Next:** list the sounds that still feel thin when you play, and replace the worst first.

## 8. Guards who feel alive

**Goal:** guards who feel real: more shouts, chatter and reactions, with some humour.

**Now:** guards bark short lines in fights (`Enemy.bark`), and hounds bark. Voices are
synthesized.

**Questions:**
- What do they react to: a friend falling, a kick into the pit, fire, your armour flying off, being
  outnumbered?
- Who are they, so the lines fit the story?
- Text, voice, or both?

**Next:** a list of moments and sample lines to review. The lines wait on item 1 for names and tone.

## 9. Music

**Goal:** more beautiful music, and more variety.

**Now:** themes per floor and per boss (`assets/audio/music`). The Sluice Mother's music works,
but her name and background feel weird.

**Next:** a new name and background for her (with item 1), keeping the music. Then a list of
where the music needs variety.

## 10. Every run different

**Goal:** no two runs alike. Choices that limit you, or make you pick one thing over another,
so every run is your own.

**Before (checked in the code, main 3b66ae3):**
- **Always the same:** the start (rusty blade), the four floors and their order, the boss on each,
  and the guards in each wave (`Main._wave_roster` is a fixed list per wave number).
- **Nothing is scarce:** every floor's racks sell all 8 weapons and all 5 throwables. The trees hold
  36 upgrades in a run, and in the baseline the bot had 32-33 of them by wave 25. The real decisions
  are 11 either/or forks, the weapon forks and one weapon per class.
- **What does vary:** guards' weapons and temperaments, which 3 of 8 dares are offered, one possible
  event per floor, gear drops and the crowd's demands. Small things, none of which shape a run.

**History:** upgrades were once a random draft, then a random shop, and were replaced by the trees on
purpose. So the trees stay plannable; the variety comes from elsewhere.

**Built 2026-12-24 (first version, to be played):**
1. **Relics:** after each boss (and every fifth wave of free play), choose 1 of 3, or 200 coin.
   Twelve so far; each changes a rule, not a number (`Relics.gd`).
2. **Scarce racks:** a floor stocks 3 of the 8 weapons (one per class) and 2 of the 5 throwables
   (`RunDraw.gd`).
3. **Warbands:** each floor is held by one of six kinds of enemy, drawn per run. Same total weight,
   different fight (`RunDraw.gd`).

**Still ideas (names are placeholders):**
4. **A vow at the start** (on hold, the user's call 2026-12-31): 1 of 3 opening kits, each with a
   strength and a cost. Origins (main fba9c0b) now cover part of this: fit the vows round them.
5. **Commit to two trees:** only two of the four go to the bottom. (Risk: coin runs out of uses
   sooner, against item 6.)
6. **Routes:** the cage offers two ways down, showing the danger and the prize. Waits on item 4.

**Next:** play it. Which relics change how you play, which never get picked? Do the bands feel
different enough? Then more relics, and vows. The relic and band names wait on item 1.

---

## Log

- 2026-12-21: list created from the user's notes. Item 6: after-measurement running on main 6fe06ae (`tools/playtest/after_6fe06ae.md` when done).
- 2026-12-21: item 6: memory leak in long runs fixed (main 4be9752; found by the bot's after-runs).
- 2026-12-24: item 10 opened: what varies today, and six ideas. Item 6's after-measurement was lost
  when the container shut down (nothing had been saved); restarted on main 3b66ae3.
- 2026-12-24: item 10: first version of relics, scarce racks and warbands built.
- 2026-12-24: item 4: procedural-floor prototype (docs/PROCEDURAL_MAPS.md, tools/levels/sections.py); art brief sent.
- 2026-12-24: item 4: the Holding Cells built from sections in the game, behind an Options switch (gray-box).
- 2026-12-24: item 4: the Holding Cells' generated floors get their art (the art chat's section kit), the Treadwheel landmark on every floor, doorway and cap dressing.
- 2026-12-25: item 6: late-game fixes: Oswin's ward, harder blows with the heat, a bounty for the Pit Master, forks open after wave 30.
- 2026-12-31: item 6: the ending is Oswin, then an escape (the user's idea); a shape for it proposed. Item 10: vows on hold.

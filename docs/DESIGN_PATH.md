# Design Path: From a Pile of Good Ideas to a Great Game

This is a study of what makes games great, applied to this game, with a step-by-step path from here to a finished first act. Recommendations are marked as such: nothing here is decided until you decide it.

---

## Part 1: What great game design comes down to

### 1. Design for the feeling, then build the rules
The most widely taught design framework (MDA: Mechanics, Dynamics, Aesthetics) makes a simple point: **players experience the feeling first and the rules last; designers usually work the other way round.** Rules produce behaviour, and behaviour produces feelings. A small rule change can ripple out into a completely different feeling.

So the first job is to name the feelings you're after, and judge every mechanic by whether it produces them.

### 2. Pillars: three or four sentences that decide everything
Pillars are the few core ideas a game lives by. They're the reference point for every decision: *does this serve a pillar? If not, cut it or change it.* Good pillars are specific enough to say "no" to things. Pair them with **anti-pillars**: what the game is deliberately *not*.

### 3. A loop at every timescale
Great games have a satisfying loop at each scale:
- **Seconds:** the moment-to-moment verbs (move, look, kick, throw, hide).
- **Minutes:** a room (read it, plan, act, adapt).
- **An hour:** a run (descend, gather, choose, survive the boss).
- **Weeks:** meta-progression and story (unlock, learn, go deeper).

A weak loop at any scale leaks out of the whole game.

### 4. Interesting decisions
A good decision has no obvious answer: a real trade-off, enough information to reason about it, and consequences you live with. "Kill the guard and take his Tallow, or leave him and stay unseen" is interesting. "Take the free +1 health" is not.

### 5. Consistent systems create player stories
Systemic games (immersive sims) rest on **player agency, open spaces, a world with consistent rules, and behaviour emerging from systems meeting**. The payoff is moments the designer never scripted. The cost is real: every new system multiplies the interactions to support, and levels must be built to use them.

### 6. In stealth, readability is everything
The strongest advice from stealth designers:
- **Give the player complete information about the enemies' senses**, so play is *intentional* rather than lucky.
- **Detection should be gradual, not binary**: a middle state between unaware and alert.
- **Abrupt failure feels like being ejected from the game.** The best stealth games let you *recover* when spotted.
- Realism isn't enough: players need clear, consistent feedback to understand how the AI thinks.

### 7. Roguelite progression: options, not crutches
- Permanent upgrades should **open strategies and soften onboarding**, not make the run easier by themselves. Otherwise players grind instead of learning, and runs get repetitive.
- **Deaths must feel fair**: if death feels unavoidable, players don't come back.
- Variety comes from **recombination** (rooms, enemies, items meeting in new ways), not from sheer content.

### 8. Teach, test, twist
Introduce each mechanic safely, then test it under pressure, then twist it (combine it with something else). The first floor is the tutorial, delivered through level design rather than text.

### 9. Feel and juice, with restraint
Hit stop, shake, sound and animation make actions satisfying, but clarity comes first: an effect should never hide a telegraph.

### 10. Scope and iteration decide whether games get finished
- **Build broad, rough prototypes of the whole loop before polishing a slice.** One studio's polished single-level slice hid the true cost of the full game, and they never shipped.
- **Playtest continuously**, not once.
- **Cut what doesn't serve a pillar**, however much you like it.

---

## Part 2: Where this game stands today

**Strengths**
- A distinctive core: **physics as the main verb in a stealth game**: kicking guards into the Drop, chain reactions, crates, crumbling rims.
- Readable systems: vision cones, suspicion meters, light meter, noise rings, telegraphs.
- Smart enemy roles: the Gaoler ignores kicks, hounds ignore disguises and darkness.
- A strong setting: a prison descending into the Rift, toward the Hollowreach and home.
- Real tooling: generated floors, layered characters, a test suite.

**Risks**
- **System sprawl:** about 20 systems, one test room, no real level yet. This is the classic trap.
- **No locked identity:** pillars and target feelings were never written down, so every new idea seems equally good.
- **Undecided economy:** kill rewards and Tallow affect almost everything else.
- **The run loop doesn't exist yet:** no floor, exit, refuge or death screen, so nobody has felt a run.

**Diagnosis:** the systems are ahead of the game. The next step is not more systems; it's **a real floor that uses them**.

---

## Part 3: A refined identity (recommendation)

**Pitch:** *A prisoner escapes downward through a fortress built into a bottomless rift: read each room, then break it, kicking guards into the dark, dousing torches and slipping deeper while your light and luck run out.*

**Target feelings** (in order):
1. **Cleverness:** "I saw the angle nobody else would."
2. **Dread:** the dark, the Drop, the sound of a hound sniffing.
3. **Desperate improvisation:** spotted, outnumbered, and you still get out.
4. **Wonder:** the deeper places are strange and beautiful.

**Pillars**
1. **Read the room, then break it.** Every sense, rule and threat is visible; every room can be solved in several ways.
2. **The Drop is your weapon.** The environment (pits, water, crates, fire) is your strongest tool, and you never feel weak while it's around.
3. **Every resource is a gamble.** Light, ammo, armour and Tallow are always a little short; taking one means risking another.
4. **Descend into a hand-made dark.** Each floor is deeper, darker and stranger than the last, and looks crafted rather than generated.

**Anti-pillars**
- **Not a combat power fantasy:** fighting is possible, but the environment always beats raw damage.
- **Not trial-and-error stealth:** being seen starts a scramble, not a reload.
- **Not a grind:** meta-progression unlocks options, not power.
- **Not procedural mush:** rooms are designed by hand, then arranged per run.

### How the pillars answer the open questions
| Open question | What the pillars suggest |
|---|---|
| Kill rewards | **Loot with a price** (Pillar 3): guards carry Tallow, but searching takes time and leaves evidence. Pickpocketing gives the same loot to non-lethal players. |
| Pit kills | **The Drop remembers** (Pillar 2): a clean kill now, the loot on the floor below. It makes the signature move pay off twice. |
| Tallow and lantern fuel | **The same resource** (Pillar 3): light now or wealth later is the game's purest gamble. |
| Darkness | **Escalating with depth** (Pillar 4): torch-lit prison, then dim waterworks, then furnace glow, then a true dark lit only by the Hollowreach's own glows. |
| Gear | **Trade-offs, not upgrades** (Pillar 3): already built: armour is loud, the disguise breaks when you sneak. |

---

## Part 4: The path

Each phase has a goal and a clear test for when it's done. **Don't skip ahead:** polishing art before the loop is fun is how projects die.

### Phase 0: Lock the identity (about 1–2 weeks)
- Agree on the **pitch, target feelings, pillars and anti-pillars** (Part 3 as a starting point).
- Decide the **economy** (kill rewards, Tallow, lantern, darkness).
- **Freeze new systems.** New ideas go into a "later" list unless they serve a pillar better than something existing.
- **Done when:** the design fits on one page, and you can answer "should we add X?" using only the pillars.

### Phase 1: The whole loop, in gray-box (about 4–8 weeks)
- **Floor 1, the Penance Cells,** as 6–8 hand-built rooms, each with at least three solutions.
- Rooms **arranged into a floor per run**; main key, one optional key room, the exit.
- **Teach, test, twist** in the room order: kick and pits first, then stealth and light, then bodies and the disguise.
- A **refuge** between floors, a **death screen** (what you lost, what you kept), and a minimal economy.
- **Done when:** a new player can finish a floor in 15–20 minutes, understands why they died, and *wants another run*.

### Phase 2: Find the fun (ongoing, most intensively 4–6 weeks)
- **Playtest every one or two weeks** with someone new. Watch silently; ask three questions afterwards: *What was the best moment? When were you confused? When were you bored?*
- Track simple numbers: how players die, how often they're spotted, how they kill (the kill tally already does this).
- **Tune and cut.** Anything nobody uses, or that muddies a pillar, goes.
- **Done when:** testers tell stories ("I kicked him into the pit and the other one tripped over the body") without being prompted.

### Phase 3: The vertical slice (about 6–10 weeks)
- Bring **Floor 1 to near-final quality:** art (hand-drawn characters on the layer system, generated environments with hand-placed detail), sound and music, lighting, UI.
- Check that the art pipeline can make Floors 2 and 3 at a reasonable cost.
- **Done when:** a 30-second clip makes a stranger say "what game is that?", and you could put up a store page.

### Phase 4: Act 1 in production (about 3–6 months)
- Floors 2 and 3 (the Weeping Cistern and the Cinder Foundry), the first boss, the full enemy roster for Act 1, and floor rewards and meta-unlocks.
- Keep the playtest rhythm and the automated tests.
- **Done when:** Act 1 is a complete 30–45-minute run that you'd be proud to release as a demo.

### Phase 5: Polish and launch
- **Accessibility:** remappable controls, gamepad aiming, colour-blind-safe signals, a stealth-leniency option.
- **Visibility:** a demo for a game festival, a devlog with the most shareable moments, a store page early for wishlists.
- Then decide: release Act 1, or continue into the Lowmarch.

### Habits that run through every phase
- **A one-page design and a decision log**, so choices aren't relitigated.
- **The "later" list:** good ideas parked, not lost.
- **Weekly cadence:** build, play it yourself, playtest every other week, cut.
- **Keep the tools investment:** generators and bakes are what make a small team look big.

---

## Part 5: Reading and watching list
- *MDA: A Formal Approach to Game Design and Game Research*: Hunicke, LeBlanc and Zubek (short and free).
- *The Art of Game Design: A Book of Lenses*: Jesse Schell (questions to ask about any design).
- *A Theory of Fun for Game Design*: Raph Koster (why learning feels like fun).
- *Game Feel*: Steve Swink (juice and control, in depth).
- *The Gamer's Brain*: Celia Hodent (readability, onboarding and UX).
- *Spelunky*: Derek Yu (how a roguelike gets designed and finished).
- Nels Anderson's stealth design rules (*Mark of the Ninja*).
- Martin Walsh, "Modeling Perception and Awareness in *Splinter Cell: Blacklist*" (GDC 2014).
- Randy Smith on level building for stealth (GDC 2002 and 2006).
- Mark Brown's (*Game Maker's Toolkit*) videos on immersive sims and stealth.

## Sources
- [MDA paper (Hunicke, LeBlanc, Zubek)](https://users.cs.northwestern.edu/%7Ehunicke/MDA.pdf) · [MDA framework (Wikipedia)](https://en.wikipedia.org/wiki/MDA_framework) · [Revisiting the MDA framework (Game Developer)](https://www.gamedeveloper.com/design/revisiting-the-mda-framework)
- [Mark of the Ninja's five stealth design rules (Game Developer)](https://gamedeveloper.com/design/-i-mark-of-the-ninja-i-s-five-stealth-design-rules) · [Nels Anderson's rules (PC Gamer)](https://pcgamer.com/stealth-game-design-mark-of-the-ninja) · [Bringing balance to stealth AI in Splinter Cell: Blacklist (Game Developer)](https://gamedeveloper.com/design/bringing-balance-to-stealth-ai-in-splinter-cell-blacklist) · [The problems of modern stealth design (Game Developer)](https://www.gamedeveloper.com/design/lesson-the-problems-of-modern-stealth-design-and-how-invisible-inc-solves-them) · [Randy Smith, GDC 2002](https://www.scribd.com/presentation/720268810/RandySmith-GDC-2002)
- [The pitfalls of meta game design (Game Developer)](https://www.gamedeveloper.com/design/the-pitfalls-of-meta-game-design) · [How to design roguelite meta-progression (Bugnet)](https://bugnet.io/blog/how-to-design-a-roguelite-meta-progression) · [Why we can't stop playing these roguelites (Feed Me Design)](https://www.feedme.design/why-we-cant-stop-playing-these-roguelites)
- [Five pillars of immersive sims (80.lv)](https://80.lv/articles/five-pillars-of-immersive-sims) · [A phenomenological analysis of the immersive sim (Paidia)](https://paidia.de/?p=16745) · [When bugs become features (PC Gamer)](https://pcgamer.com/when-bugs-become-features-why-dynamic-game-systems-surprise-their-creators)
- [What you should take out of pre-production (Game Developer)](https://www.gamedeveloper.com/game-platforms/what-you-should-take-out-of-pre-production) · [Vertical slices kill indie games (Wayline)](https://www.wayline.io/blog/vertical-slices-kill-indie-games-2024) · [Vertical slice vs prototype (Bugnet)](https://bugnet.io/blog/vertical-slice-vs-prototype-what-to-build-first)

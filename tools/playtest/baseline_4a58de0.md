# Balance baseline: main at 4a58de0

Made by `tools/playtest/bot.gd` with `ECON=1` (one run straight through waves 1-25, shopping
at every break) and `tools/playtest/econ_report.py`. Columns:

- **time**: seconds to clear the wave (150 = timed out). **hits / dmg**: hits taken and
  damage that got through armour.
- **earned**: coin that wave (kills, crowd rewards, interest). **total**: earned so far.
  **spent**: on the break after it. **purse**: left after shopping.
- **open**: what was still worth buying at the end of the break, at current prices: tree
  nodes open now (+ repeatable masteries open), weapon levels earned but not bought, weapon
  levels still to earn, armour upgrades on the racks. **open = 0 with coin in the purse** is
  the "ran out of things to buy" signal.
- **died**: times a player with real hearts (healed only by the bandages the bot buys) would
  have died that wave. The bot itself has a big health pool and plays on.

The shopping order (a fair player's): bandages when down two hearts; a weapon level as soon
as it's earned; the Gaolwarden's sword, then the pike; the cheapest open tree node; then
armour upgrades. It fights with whichever melee weapon is furthest from its next level.

## Headlines

Six runs: three with the button-masher, three with `SKILL=1`. Both bots earn almost the same coin, because pay is
set by the waves rather than by play.

- **Coin:** about 135 a wave at the start, 650-1,000 on floors 2-3, 1,000-1,300 on floor 4,
  1,300-1,800 in waves 21-25. About **12,700 by wave 19** and **19,500 by wave 25**.
- **Never ran out of things to buy:** the bot spent nearly everything at every break (under 250 left after
  shopping). Open tree nodes were still worth 2,300-3,700 through floors 1-3, **peaked at about 8,500-9,150 at
  waves 18-20** (tier V opens at wave 16), and fell to about **2,700-3,200 by wave 25**. At about 1,700 a wave,
  the tree runs dry around **wave 27**, leaving only the repeatable masteries.
- **Weapons max out early:** the Gaolwarden's sword (bought at wave 4-5) maxed at **wave 8-10** in all six runs,
  and the pike (bought at wave 5) at **wave 8-10**. After floor 2 there's nothing left to buy for weapons.
- **What it bought, per run:** 35-36 tree nodes, 6 weapon levels, 2 weapons, 6-8 armour pieces, and 10-25
  bandages. Bandages are the second biggest spend: a real player with 5 hearts gets hurt a lot.
- **Bosses:** the Gaolwarden (5), Sluice Mother (10) and Forgemaster (15) went down, at 650-1,100 coin
  each. **The Pit Master (wave 20) was never killed** (150 s timeout in 4 of 6 runs; the others got no bounty
  either). So waves 21-25 here are **more waves on the last floor, not post-victory free play**, and the
  totals miss the Pit Master's bounty.
- **Danger:** with real hearts, the masher would have died about once a wave from wave 7 on. `SKILL=1` would have
  died 3-16 times a wave, worst at boss waves (wave 15: 16).

Caveats:
- `SKILL=1` currently plays worse than the masher (it got slower and takes far more damage after recent
  changes), so treat it as a weak player, not a good one.
- The bot only uses the sword and the pike, never ranged weapons or throwables, and doesn't take the wave dares.
- Timeouts end a wave by clearing it, so a timed-out wave pays less than a real clear would.

## mash, run 0

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 7 | 2 | 2 | 0 | 135 | 135 | 100 | 35 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 6 | 3 | 3 | 1 | 244 | 379 | 250 | 29 | 1590 (+0) | 0 | 0 | 860 | kick1, showman |
| 3 | 18 | 4 | 4 | 1 | 254 | 633 | 150 | 133 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 4 | 14 | 4 | 6 | 1 | 207 | 840 | 300 | 40 | 1870 (+0) | 0 | 800 | 860 | sword |
| 5 | 25 | 3 | 6 | 1 | 580 | 1420 | 620 | 0 | 3090 (+0) | 0 | 1600 | 860 | pike, asbestos, step |
| 6 | 28 | 6 | 15 | 2 | 324 | 1744 | 200 | 124 | 3090 (+0) | 150 | 1450 | 840 | bandages, bandages |
| 7 | 28 | 7 | 11 | 1 | 398 | 2142 | 500 | 22 | 3090 (+0) | 500 | 800 | 840 | bandages, bandages, lvl:sword, lvl:pike |
| 8 | 21 | 6 | 13 | 2 | 574 | 2716 | 500 | 96 | 3090 (+0) | 800 | 0 | 840 | lvl:sword, lvl:pike |
| 9 | 28 | 3 | 4 | 0 | 498 | 3214 | 590 | 4 | 3180 (+0) | 400 | 0 | 840 | fork:sword:a, kick1 |
| 10 | 39 | 10 | 14 | 2 | 957 | 4171 | 920 | 41 | 3790 (+0) | 0 | 0 | 756 | bandages, fork:pike:a, patron, showman |
| 11 | 25 | 7 | 9 | 1 | 639 | 4810 | 510 | 170 | 3680 (+0) | 0 | 0 | 1080 | asbestos, hearty |
| 12 | 55 | 7 | 11 | 1 | 675 | 5485 | 660 | 185 | 3110 (+0) | 0 | 0 | 1080 | bandages, kick1, step |
| 13 | 54 | 5 | 10 | 1 | 599 | 6084 | 720 | 64 | 3280 (+0) | 0 | 0 | 960 | bandages, pyromaniac, patron |
| 14 | 46 | 7 | 13 | 0 | 879 | 6963 | 760 | 183 | 3920 (+0) | 0 | 0 | 960 | bandages, bandages, hobnails, charge |
| 15 | 25 | 5 | 9 | 1 | 1165 | 8128 | 1180 | 168 | 2920 (+0) | 0 | 0 | 960 | bandages, ironskin, bloodsport, hearty |
| 16 | 50 | 6 | 9 | 1 | 1274 | 9402 | 1200 | 242 | 3420 (+0) | 0 | 0 | 960 | dressing, encore, kindling |
| 17 | 39 | 11 | 20 | 2 | 1507 | 10909 | 1620 | 129 | 8450 (+0) | 0 | 0 | 960 | bandolier, charge, sweep, shadowstep |
| 18 | 46 | 9 | 16 | 1 | 1065 | 11974 | 980 | 214 | 9500 (+0) | 0 | 0 | 960 | bandages, drop, bandolier |
| 19 | 50 | 12 | 17 | 0 | 1151 | 13125 | 1084 | 281 | 8100 (+0) | 0 | 0 | 656 | bandages, laststand, head3 |
| 20 | 150 (timeout) | 1 | 2 | 0 | 0 | 13125 | 80 | 201 | 8100 (+0) | 0 | 0 | 656 | bandages |
| 21 | 150 (timeout) | 26 | 36 | 3 | 1055 | 14180 | 1134 | 122 | 6600 (+0) | 0 | 0 | 352 | bandages, chargekick, back3 |
| 22 | 80 | 21 | 28 | 1 | 1709 | 15889 | 1810 | 21 | 2700 (+1) | 0 | 0 | 352 | bandages, bandages, favourite, thunderfoot |
| 23 | 65 | 12 | 18 | 1 | 1893 | 17782 | 1840 | 74 | 4200 (+1) | 0 | 0 | 2352 | bandages, bandages, bandages, bandages, kickmastery, kickmastery, back2, head2 |
| 24 | 83 | 17 | 28 | 2 | 1205 | 18987 | 1278 | 1 | 2700 (+1) | 0 | 0 | 1616 | stormcaller, feet2, hands2, torso2 |
| 25 | 68 | 18 | 23 | 2 | 1306 | 20293 | 1284 | 23 | 2700 (+1) | 0 | 0 | 1312 | bandages, kickmastery, hands3 |

Weapons at max level: pike at wave 10, sword at wave 9

## mash, run 1

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 7 | 1 | 1 | 0 | 135 | 135 | 120 | 15 | 620 (+0) | 0 | 0 | 860 | kick1 |
| 2 | 8 | 1 | 1 | 0 | 152 | 287 | 100 | 67 | 1300 (+0) | 0 | 0 | 860 | bandages |
| 3 | 17 | 3 | 3 | 0 | 192 | 479 | 130 | 129 | 1590 (+0) | 0 | 0 | 860 | showman |
| 4 | 14 | 2 | 3 | 1 | 205 | 684 | 300 | 34 | 1590 (+0) | 0 | 800 | 860 | sword |
| 5 | 31 | 2 | 2 | 0 | 782 | 1466 | 700 | 116 | 1870 (+0) | 0 | 1450 | 860 | bandages, lvl:sword, pike, hearty |
| 6 | 28 | 3 | 5 | 0 | 303 | 1769 | 400 | 19 | 2270 (+0) | 250 | 1050 | 840 | bandages, lvl:pike, asbestos |
| 7 | 25 | 4 | 7 | 1 | 514 | 2283 | 520 | 13 | 3090 (+0) | 650 | 400 | 840 | bandages, lvl:sword, step |
| 8 | 26 | 4 | 8 | 1 | 457 | 2740 | 400 | 70 | 3090 (+0) | 250 | 400 | 840 | fork:sword:a |
| 9 | 37 | 10 | 28 | 4 | 602 | 3342 | 540 | 132 | 3180 (+0) | 400 | 0 | 840 | bandages, lvl:pike, kick1 |
| 10 | 28 | 4 | 6 | 1 | 1040 | 4382 | 1070 | 102 | 3540 (+0) | 0 | 0 | 756 | fork:pike:a, patron, showman, asbestos |
| 11 | 28 | 5 | 6 | 0 | 789 | 5171 | 630 | 261 | 3400 (+0) | 0 | 0 | 1080 | bandages, hearty, kick1 |
| 12 | 30 | 5 | 7 | 0 | 802 | 5973 | 1010 | 53 | 3280 (+0) | 0 | 0 | 960 | bandages, step, pyromaniac, patron |
| 13 | 33 | 10 | 18 | 2 | 690 | 6663 | 600 | 143 | 3920 (+0) | 0 | 0 | 960 | hobnails, charge |
| 14 | 33 | 6 | 12 | 1 | 665 | 7328 | 700 | 108 | 3320 (+0) | 0 | 0 | 960 | ironskin, bloodsport |
| 15 | 46 | 3 | 5 | 1 | 1107 | 8435 | 1200 | 15 | 3920 (+0) | 0 | 0 | 960 | hearty, dressing, encore |
| 16 | 49 | 11 | 19 | 2 | 1396 | 9831 | 1120 | 291 | 5550 (+0) | 0 | 0 | 960 | kindling, bandolier, charge |
| 17 | 46 | 12 | 18 | 2 | 895 | 10726 | 900 | 286 | 8450 (+0) | 0 | 0 | 960 | sweep, shadowstep |
| 18 | 55 | 6 | 14 | 1 | 890 | 11616 | 900 | 276 | 9500 (+0) | 0 | 0 | 960 | drop, bandolier |
| 19 | 47 | 8 | 12 | 0 | 1054 | 12670 | 1084 | 246 | 8100 (+0) | 0 | 0 | 656 | bandages, laststand, head3 |
| 20 | 150 (timeout) | 38 | 38 | 5 | 0 | 12670 | 80 | 166 | 8100 (+0) | 0 | 0 | 656 | bandages |
| 21 | 150 (timeout) | 52 | 55 | 6 | 1403 | 14073 | 1486 | 83 | 6600 (+0) | 0 | 0 | 0 | bandages, chargekick, back3, torso3 |
| 22 | 14 | 1 | 2 | 0 | 107 | 14180 | 160 | 30 | 6600 (+0) | 0 | 0 | 2160 | back2 |
| 23 | 47 | 8 | 11 | 0 | 1204 | 15384 | 1070 | 164 | 5100 (+0) | 0 | 0 | 1376 | favourite, feet2, hands2 |
| 24 | 41 | 10 | 13 | 1 | 2197 | 17581 | 2310 | 51 | 2700 (+1) | 0 | 0 | 1680 | stormcaller, thunderfoot, kickmastery, head2 |
| 25 | 57 | 10 | 10 | 0 | 1587 | 19168 | 1600 | 38 | 2700 (+1) | 0 | 0 | 1680 | kickmastery, kickmastery |

Weapons at max level: pike at wave 10, sword at wave 8

## mash, run 2

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 9 | 2 | 2 | 0 | 135 | 135 | 100 | 35 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 17 | 2 | 2 | 0 | 134 | 269 | 100 | 69 | 550 (+0) | 0 | 0 | 860 | bandages |
| 3 | 11 | 3 | 3 | 0 | 194 | 463 | 250 | 13 | 1590 (+0) | 0 | 0 | 860 | kick1, showman |
| 4 | 13 | 1 | 1 | 0 | 245 | 708 | 150 | 108 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 5 | 25 | 2 | 2 | 0 | 603 | 1311 | 600 | 111 | 1870 (+0) | 0 | 1600 | 860 | sword, pike |
| 6 | 20 | 2 | 4 | 0 | 381 | 1692 | 400 | 92 | 2270 (+0) | 250 | 1200 | 840 | bandages, lvl:sword, asbestos |
| 7 | 24 | 5 | 9 | 1 | 470 | 2162 | 500 | 62 | 2270 (+0) | 250 | 800 | 840 | bandages, lvl:sword, lvl:pike |
| 8 | 25 | 5 | 9 | 1 | 603 | 2765 | 650 | 15 | 2270 (+0) | 0 | 400 | 840 | lvl:pike, fork:pike:a |
| 9 | 43 | 5 | 15 | 2 | 501 | 3266 | 500 | 16 | 2270 (+0) | 0 | 0 | 840 | bandages, fork:sword:a |
| 10 | 23 | 6 | 12 | 2 | 978 | 4244 | 960 | 34 | 3790 (+0) | 0 | 0 | 576 | step, kick1, patron, showman, back2 |
| 11 | 30 | 10 | 14 | 2 | 630 | 4874 | 430 | 234 | 3540 (+0) | 0 | 0 | 1080 | bandages, bandages, asbestos |
| 12 | 41 | 5 | 6 | 1 | 576 | 5450 | 540 | 270 | 3400 (+0) | 0 | 0 | 1080 | hearty, kick1 |
| 13 | 56 | 9 | 12 | 1 | 583 | 6033 | 590 | 263 | 3610 (+0) | 0 | 0 | 1080 | step, pyromaniac |
| 14 | 32 | 4 | 5 | 0 | 706 | 6739 | 760 | 209 | 2860 (+0) | 0 | 0 | 960 | bandages, patron, hobnails |
| 15 | 61 | 9 | 11 | 1 | 1076 | 7815 | 1120 | 165 | 3320 (+0) | 0 | 0 | 960 | bandages, bandages, charge, ironskin, bloodsport |
| 16 | 35 | 5 | 6 | 0 | 977 | 8792 | 1104 | 38 | 3420 (+0) | 0 | 0 | 352 | hearty, dressing, head3 |
| 17 | 70 | 4 | 5 | 0 | 781 | 9573 | 800 | 19 | 3420 (+0) | 0 | 0 | 352 | encore, kindling |
| 18 | 77 | 19 | 29 | 3 | 1058 | 10631 | 800 | 277 | 5550 (+0) | 0 | 0 | 352 | bandages, bandolier, charge |
| 19 | 52 | 13 | 18 | 1 | 1633 | 12264 | 1800 | 110 | 9500 (+0) | 0 | 0 | 352 | sweep, shadowstep, drop, bandolier |
| 20 | 150 (timeout) | 2 | 3 | 0 | 0 | 12264 | 80 | 30 | 9500 (+0) | 0 | 0 | 656 | bandages |
| 21 | 73 | 13 | 25 | 2 | 1635 | 13899 | 1450 | 215 | 6600 (+0) | 0 | 0 | 352 | laststand, chargekick |
| 22 | 102 | 25 | 38 | 3 | 1185 | 15084 | 1182 | 218 | 3600 (+0) | 0 | 0 | 0 | bandages, favourite, torso3 |
| 23 | 70 | 14 | 19 | 2 | 1678 | 16762 | 1400 | 496 | 2700 (+1) | 0 | 0 | 0 | thunderfoot, kickmastery |
| 24 | 23 | 11 | 13 | 0 | 573 | 17335 | 1020 | 49 | 4200 (+1) | 0 | 0 | 2000 | bandages, bandages, kickmastery, head2 |
| 25 | 53 | 14 | 17 | 1 | 2301 | 19636 | 2338 | 12 | 2700 (+1) | 0 | 0 | 1264 | stormcaller, kickmastery, back2, feet2, hands2, torso2 |

Weapons at max level: pike at wave 8, sword at wave 9

## skill, run 0

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 11 | 4 | 6 | 1 | 117 | 117 | 100 | 17 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 16 | 4 | 6 | 1 | 126 | 243 | 120 | 23 | 1300 (+0) | 0 | 0 | 860 | kick1 |
| 3 | 26 | 7 | 9 | 2 | 152 | 395 | 100 | 75 | 1300 (+0) | 0 | 0 | 860 | bandages |
| 4 | 27 | 11 | 17 | 4 | 337 | 732 | 300 | 112 | 1300 (+0) | 0 | 800 | 860 | sword |
| 5 | 64 | 19 | 30 | 7 | 739 | 1471 | 730 | 121 | 1870 (+0) | 0 | 1450 | 860 | lvl:sword, pike, showman, hearty |
| 6 | 42 | 17 | 29 | 4 | 344 | 1815 | 350 | 115 | 1870 (+0) | 250 | 1050 | 840 | bandages, bandages, lvl:pike |
| 7 | 104 | 37 | 44 | 8 | 405 | 2220 | 500 | 20 | 1870 (+0) | 400 | 400 | 840 | lvl:sword, lvl:pike |
| 8 | 33 | 9 | 15 | 2 | 394 | 2614 | 250 | 164 | 2270 (+0) | 800 | 0 | 840 | bandages, asbestos |
| 9 | 123 | 47 | 64 | 11 | 576 | 3190 | 570 | 170 | 3090 (+0) | 400 | 0 | 840 | fork:sword:a, step |
| 10 | 68 | 26 | 47 | 8 | 770 | 3960 | 790 | 150 | 3180 (+0) | 0 | 0 | 840 | bandages, bandages, fork:pike:a, kick1 |
| 11 | 34 | 17 | 35 | 5 | 730 | 4690 | 670 | 210 | 3540 (+0) | 0 | 0 | 1080 | patron, showman, asbestos |
| 12 | 56 | 21 | 43 | 7 | 538 | 5228 | 540 | 208 | 3400 (+0) | 0 | 0 | 1080 | hearty, kick1 |
| 13 | 87 | 31 | 58 | 8 | 527 | 5755 | 680 | 55 | 3610 (+0) | 0 | 0 | 1080 | bandages, step, pyromaniac |
| 14 | 63 | 23 | 39 | 5 | 909 | 6664 | 760 | 204 | 2860 (+0) | 0 | 0 | 960 | bandages, patron, hobnails |
| 15 | 93 | 44 | 77 | 12 | 961 | 7625 | 1040 | 125 | 3320 (+0) | 0 | 0 | 960 | bandages, charge, ironskin, bloodsport |
| 16 | 150 (timeout) | 60 | 91 | 13 | 853 | 8478 | 880 | 98 | 3420 (+0) | 0 | 0 | 960 | bandages, hearty, dressing |
| 17 | 83 | 35 | 80 | 9 | 735 | 9213 | 784 | 49 | 3920 (+0) | 0 | 0 | 656 | bandages, encore, head3 |
| 18 | 127 | 59 | 93 | 12 | 1379 | 10592 | 1200 | 228 | 5550 (+0) | 0 | 0 | 656 | bandages, kindling, bandolier, charge |
| 19 | 102 | 31 | 45 | 5 | 900 | 11492 | 900 | 228 | 8450 (+0) | 0 | 0 | 656 | sweep, shadowstep |
| 20 | 150 (timeout) | 16 | 28 | 4 | 0 | 11492 | 0 | 228 | 8450 (+0) | 0 | 0 | 656 |  |
| 21 | 150 (timeout) | 65 | 113 | 13 | 936 | 12428 | 1060 | 104 | 9500 (+0) | 0 | 0 | 656 | bandages, bandages, drop, bandolier |
| 22 | 43 | 14 | 27 | 2 | 1209 | 13637 | 1180 | 133 | 8100 (+0) | 0 | 0 | 2512 | bandages, bandages, bandages, bandages, laststand, back2 |
| 23 | 35 | 14 | 22 | 1 | 1437 | 15074 | 1438 | 132 | 6600 (+0) | 0 | 0 | 1312 | bandages, bandages, chargekick, feet2, hands2, torso2 |
| 24 | 44 | 14 | 26 | 2 | 1663 | 16737 | 1660 | 135 | 3600 (+0) | 0 | 0 | 1776 | bandages, bandages, favourite, stormcaller |
| 25 | 40 | 29 | 38 | 4 | 2402 | 19139 | 2340 | 197 | 2700 (+1) | 0 | 0 | 1616 | bandages, thunderfoot, kickmastery, kickmastery, head2 |

Weapons at max level: pike at wave 10, sword at wave 9

## skill, run 1

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 9 | 2 | 2 | 0 | 117 | 117 | 100 | 17 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 56 | 25 | 25 | 6 | 149 | 266 | 100 | 66 | 550 (+0) | 0 | 0 | 860 | bandages |
| 3 | 18 | 6 | 6 | 1 | 150 | 416 | 100 | 116 | 550 (+0) | 0 | 0 | 860 | bandages |
| 4 | 14 | 2 | 2 | 0 | 220 | 636 | 220 | 116 | 1300 (+0) | 0 | 0 | 860 | bandages, kick1 |
| 5 | 56 | 18 | 33 | 7 | 884 | 1520 | 980 | 20 | 1870 (+0) | 0 | 1600 | 860 | bandages, sword, pike, showman, hearty |
| 6 | 34 | 13 | 25 | 4 | 319 | 1839 | 200 | 139 | 1870 (+0) | 150 | 1450 | 840 | bandages, bandages |
| 7 | 60 | 20 | 38 | 6 | 254 | 2093 | 300 | 93 | 1870 (+0) | 500 | 800 | 840 | lvl:sword, lvl:pike |
| 8 | 150 (timeout) | 48 | 65 | 11 | 309 | 2402 | 350 | 52 | 2270 (+0) | 500 | 800 | 840 | bandages, bandages, asbestos |
| 9 | 150 (timeout) | 16 | 29 | 5 | 509 | 2911 | 500 | 61 | 2270 (+0) | 800 | 0 | 840 | lvl:sword, lvl:pike |
| 10 | 123 | 51 | 81 | 15 | 1116 | 4027 | 1160 | 17 | 3180 (+0) | 0 | 0 | 840 | fork:sword:a, fork:pike:a, step, kick1 |
| 11 | 17 | 7 | 8 | 1 | 805 | 4832 | 670 | 152 | 3540 (+0) | 0 | 0 | 1080 | patron, showman, asbestos |
| 12 | 125 | 40 | 64 | 10 | 719 | 5551 | 630 | 241 | 3400 (+0) | 0 | 0 | 1080 | bandages, hearty, kick1 |
| 13 | 116 | 38 | 52 | 7 | 588 | 6139 | 680 | 149 | 3610 (+0) | 0 | 0 | 1080 | bandages, step, pyromaniac |
| 14 | 88 | 28 | 54 | 8 | 790 | 6929 | 930 | 9 | 3920 (+0) | 0 | 0 | 960 | patron, hobnails, charge |
| 15 | 150 (timeout) | 67 | 104 | 16 | 1021 | 7950 | 780 | 250 | 3320 (+0) | 0 | 0 | 960 | bandages, ironskin, bloodsport |
| 16 | 67 | 29 | 61 | 8 | 1007 | 8957 | 960 | 297 | 3420 (+0) | 0 | 0 | 960 | bandages, bandages, hearty, dressing |
| 17 | 51 | 21 | 50 | 6 | 1449 | 10406 | 1520 | 226 | 5550 (+0) | 0 | 0 | 960 | encore, kindling, bandolier, charge |
| 18 | 52 | 20 | 42 | 5 | 824 | 11230 | 900 | 150 | 8450 (+0) | 0 | 0 | 960 | sweep, shadowstep |
| 19 | 70 | 23 | 37 | 3 | 949 | 12179 | 1060 | 39 | 9500 (+0) | 0 | 0 | 960 | bandages, bandages, drop, bandolier |
| 20 | 42 | 14 | 25 | 3 | 88 | 12267 | 0 | 127 | 9500 (+0) | 0 | 0 | 3280 |  |
| 21 | 134 | 49 | 90 | 10 | 852 | 13119 | 940 | 39 | 8100 (+0) | 0 | 0 | 2816 | bandages, laststand, back2 |
| 22 | 88 | 37 | 61 | 7 | 1345 | 14464 | 1310 | 74 | 6600 (+0) | 0 | 0 | 2336 | bandages, chargekick, head2, feet2, hands2 |
| 23 | 104 | 38 | 67 | 6 | 1775 | 16239 | 1708 | 141 | 3600 (+0) | 0 | 0 | 1920 | favourite, stormcaller, torso2 |
| 24 | 60 | 23 | 38 | 3 | 1421 | 17660 | 1560 | 2 | 2700 (+1) | 0 | 0 | 1920 | bandages, bandages, thunderfoot, kickmastery |
| 25 | 122 | 32 | 53 | 6 | 2135 | 19795 | 1904 | 233 | 2700 (+1) | 0 | 0 | 1616 | kickmastery, kickmastery, hands3 |

Weapons at max level: pike at wave 10, sword at wave 10

## skill, run 2

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 10 | 2 | 2 | 0 | 117 | 117 | 100 | 17 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 14 | 2 | 2 | 0 | 190 | 307 | 100 | 107 | 550 (+0) | 0 | 0 | 860 | bandages |
| 3 | 18 | 4 | 5 | 1 | 152 | 459 | 250 | 9 | 1590 (+0) | 0 | 0 | 860 | kick1, showman |
| 4 | 24 | 6 | 8 | 2 | 199 | 658 | 150 | 58 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 5 | 51 | 24 | 46 | 8 | 869 | 1527 | 920 | 7 | 3090 (+0) | 0 | 1600 | 860 | sword, pike, asbestos, step |
| 6 | 30 | 9 | 18 | 3 | 261 | 1788 | 150 | 118 | 3090 (+0) | 250 | 1200 | 840 | lvl:sword |
| 7 | 38 | 11 | 19 | 3 | 374 | 2162 | 350 | 142 | 3090 (+0) | 150 | 1050 | 840 | bandages, lvl:sword |
| 8 | 26 | 4 | 7 | 1 | 737 | 2899 | 690 | 189 | 3180 (+0) | 400 | 400 | 840 | bandages, lvl:pike, lvl:pike, kick1 |
| 9 | 93 | 28 | 57 | 9 | 367 | 3266 | 500 | 56 | 3180 (+0) | 400 | 0 | 840 | bandages, fork:sword:a |
| 10 | 110 | 35 | 59 | 11 | 770 | 4036 | 700 | 126 | 4010 (+0) | 0 | 0 | 756 | bandages, fork:pike:a, patron |
| 11 | 54 | 14 | 29 | 4 | 370 | 4406 | 400 | 96 | 3790 (+0) | 0 | 0 | 1080 | bandages, bandages, showman |
| 12 | 82 | 23 | 43 | 7 | 708 | 5114 | 790 | 14 | 3400 (+0) | 0 | 0 | 1080 | asbestos, hearty, kick1 |
| 13 | 67 | 25 | 42 | 6 | 869 | 5983 | 770 | 113 | 3610 (+0) | 0 | 0 | 1080 | bandages, bandages, step, pyromaniac |
| 14 | 34 | 15 | 22 | 2 | 1046 | 7029 | 1110 | 49 | 3920 (+0) | 0 | 0 | 960 | bandages, bandages, patron, hobnails, charge |
| 15 | 125 | 67 | 126 | 21 | 992 | 8021 | 1004 | 37 | 3320 (+0) | 0 | 0 | 656 | ironskin, bloodsport, hands3 |
| 16 | 150 (timeout) | 29 | 59 | 8 | 853 | 8874 | 880 | 10 | 3420 (+0) | 0 | 0 | 960 | bandages, hearty, dressing |
| 17 | 60 | 30 | 60 | 7 | 1231 | 10105 | 960 | 281 | 3420 (+0) | 0 | 0 | 960 | bandages, bandages, encore, kindling |
| 18 | 140 | 46 | 76 | 9 | 1306 | 11411 | 1330 | 257 | 7050 (+0) | 0 | 0 | 960 | bandages, bandages, bandolier, charge, sweep |
| 19 | 60 | 19 | 38 | 3 | 1254 | 12665 | 1510 | 1 | 9500 (+0) | 0 | 0 | 960 | bandages, bandages, shadowstep, drop, bandolier |
| 20 | 150 (timeout) | 25 | 40 | 5 | 0 | 12665 | 0 | 1 | 9500 (+0) | 0 | 0 | 960 |  |
| 21 | 80 | 27 | 50 | 6 | 1571 | 14236 | 1450 | 122 | 6600 (+0) | 0 | 0 | 960 | laststand, chargekick |
| 22 | 117 | 57 | 90 | 10 | 1221 | 15457 | 1214 | 129 | 3600 (+0) | 0 | 0 | 656 | bandages, bandages, favourite, head3 |
| 23 | 144 | 67 | 114 | 13 | 1107 | 16564 | 980 | 256 | 2700 (+1) | 0 | 0 | 656 | bandages, thunderfoot |
| 24 | 117 | 46 | 81 | 8 | 2370 | 18934 | 2564 | 62 | 2700 (+1) | 0 | 0 | 352 | bandages, bandages, kickmastery, kickmastery, kickmastery, back3 |
| 25 | 26 | 8 | 13 | 1 | 533 | 19467 | 560 | 35 | 4200 (+1) | 0 | 0 | 2032 | bandages, head2, feet2, hands2 |

Weapons at max level: pike at wave 10, sword at wave 9

## Averages per wave

### mash (3 runs)

| wave | time | hits | dmg | died | earned | total | purse after shop | tree open | lv earned | lv to earn |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 8 | 1.7 | 1.7 | 0.0 | 135 | 135 | 28 | 573 | 0 | 0 |
| 2 | 10 | 2.0 | 2.0 | 0.3 | 177 | 312 | 55 | 1147 | 0 | 0 |
| 3 | 15 | 3.3 | 3.3 | 0.3 | 213 | 525 | 92 | 1683 | 0 | 0 |
| 4 | 14 | 2.3 | 3.3 | 0.7 | 219 | 744 | 61 | 1777 | 0 | 533 |
| 5 | 27 | 2.3 | 3.3 | 0.3 | 655 | 1399 | 76 | 2277 | 0 | 1550 |
| 6 | 25 | 3.7 | 8.0 | 0.7 | 336 | 1735 | 78 | 2543 | 217 | 1233 |
| 7 | 26 | 5.3 | 9.0 | 1.0 | 461 | 2196 | 32 | 2817 | 467 | 667 |
| 8 | 24 | 5.0 | 10.0 | 1.3 | 545 | 2740 | 60 | 2817 | 350 | 267 |
| 9 | 36 | 6.0 | 15.7 | 2.0 | 534 | 3274 | 51 | 2877 | 267 | 0 |
| 10 | 30 | 6.7 | 10.7 | 1.7 | 992 | 4266 | 59 | 3707 | 0 | 0 |
| 11 | 28 | 7.3 | 9.7 | 1.0 | 686 | 4952 | 222 | 3540 | 0 | 0 |
| 12 | 42 | 5.7 | 8.0 | 0.7 | 684 | 5636 | 169 | 3263 | 0 | 0 |
| 13 | 48 | 8.0 | 13.3 | 1.3 | 624 | 6260 | 157 | 3603 | 0 | 0 |
| 14 | 37 | 5.7 | 10.0 | 0.3 | 750 | 7010 | 167 | 3367 | 0 | 0 |
| 15 | 44 | 5.7 | 8.3 | 1.0 | 1116 | 8126 | 116 | 3387 | 0 | 0 |
| 16 | 45 | 7.3 | 11.3 | 1.0 | 1216 | 9342 | 190 | 4130 | 0 | 0 |
| 17 | 52 | 9.0 | 14.3 | 1.3 | 1061 | 10403 | 145 | 6773 | 0 | 0 |
| 18 | 59 | 11.3 | 19.7 | 1.7 | 1004 | 11407 | 256 | 8183 | 0 | 0 |
| 19 | 50 | 11.0 | 15.7 | 0.3 | 1279 | 12686 | 212 | 8567 | 0 | 0 |
| 20 | 150 | 13.7 | 14.3 | 1.7 | 0 | 12686 | 132 | 8567 | 0 | 0 |
| 21 | 124 | 30.3 | 38.7 | 3.7 | 1364 | 14051 | 140 | 6600 | 0 | 0 |
| 22 | 65 | 15.7 | 22.7 | 1.3 | 1000 | 15051 | 90 | 4300 | 0 | 0 |
| 23 | 61 | 11.3 | 16.0 | 1.0 | 1592 | 16643 | 245 | 4000 | 0 | 0 |
| 24 | 49 | 12.7 | 18.0 | 1.0 | 1325 | 17968 | 34 | 3200 | 0 | 0 |
| 25 | 59 | 14.0 | 16.7 | 1.0 | 1731 | 19699 | 24 | 2700 | 0 | 0 |

Max level reached: pike at wave [8, 10, 10] (3/3 runs), sword at wave [8, 9, 9] (3/3 runs)

### skill (3 runs)

| wave | time | hits | dmg | died | earned | total | purse after shop | tree open | lv earned | lv to earn |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 10 | 2.7 | 3.3 | 0.3 | 117 | 117 | 17 | 550 | 0 | 0 |
| 2 | 29 | 10.3 | 11.0 | 2.3 | 155 | 272 | 65 | 800 | 0 | 0 |
| 3 | 21 | 5.7 | 6.7 | 1.3 | 151 | 423 | 67 | 1147 | 0 | 0 |
| 4 | 22 | 6.3 | 9.0 | 2.0 | 252 | 675 | 95 | 1490 | 0 | 267 |
| 5 | 57 | 20.3 | 36.3 | 7.3 | 831 | 1506 | 49 | 2277 | 0 | 1550 |
| 6 | 35 | 13.0 | 24.0 | 3.7 | 308 | 1814 | 124 | 2277 | 217 | 1233 |
| 7 | 67 | 22.7 | 33.7 | 5.7 | 344 | 2158 | 85 | 2277 | 350 | 750 |
| 8 | 70 | 20.3 | 29.0 | 4.7 | 480 | 2638 | 135 | 2573 | 567 | 400 |
| 9 | 122 | 30.3 | 50.0 | 8.3 | 484 | 3122 | 96 | 2847 | 533 | 0 |
| 10 | 100 | 37.3 | 62.3 | 11.3 | 885 | 4008 | 98 | 3457 | 0 | 0 |
| 11 | 35 | 12.7 | 24.0 | 3.3 | 635 | 4643 | 153 | 3623 | 0 | 0 |
| 12 | 88 | 28.0 | 50.0 | 8.0 | 655 | 5298 | 154 | 3400 | 0 | 0 |
| 13 | 90 | 31.3 | 50.7 | 7.0 | 661 | 5959 | 106 | 3610 | 0 | 0 |
| 14 | 62 | 22.0 | 38.3 | 5.0 | 915 | 6874 | 87 | 3567 | 0 | 0 |
| 15 | 123 | 59.3 | 102.3 | 16.3 | 991 | 7865 | 137 | 3320 | 0 | 0 |
| 16 | 122 | 39.3 | 70.3 | 9.7 | 904 | 8770 | 135 | 3420 | 0 | 0 |
| 17 | 65 | 28.7 | 63.3 | 7.3 | 1138 | 9908 | 185 | 4297 | 0 | 0 |
| 18 | 106 | 41.7 | 70.3 | 8.7 | 1170 | 11078 | 212 | 7017 | 0 | 0 |
| 19 | 77 | 24.3 | 40.0 | 3.7 | 1034 | 12112 | 89 | 9150 | 0 | 0 |
| 20 | 114 | 18.3 | 31.0 | 4.0 | 29 | 12141 | 119 | 9150 | 0 | 0 |
| 21 | 121 | 47.0 | 84.3 | 9.7 | 1120 | 13261 | 88 | 8067 | 0 | 0 |
| 22 | 83 | 36.0 | 59.3 | 6.3 | 1258 | 14519 | 112 | 6100 | 0 | 0 |
| 23 | 94 | 39.7 | 67.7 | 6.7 | 1440 | 15959 | 176 | 4300 | 0 | 0 |
| 24 | 74 | 27.7 | 48.3 | 4.3 | 1818 | 17777 | 66 | 3000 | 0 | 0 |
| 25 | 63 | 23.0 | 34.7 | 3.7 | 1690 | 19467 | 155 | 3200 | 0 | 0 |

Max level reached: pike at wave [10, 10, 10] (3/3 runs), sword at wave [9, 9, 10] (3/3 runs)


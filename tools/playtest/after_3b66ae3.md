# Economy and difficulty after the rebalance (3b66ae3)

## What it says

Main 3b66ae3 against 4a58de0 (before the rebalance), re-run with the same bot, seeds and
boss-finishing rule. Three runs per bot each side, so small gaps between them mean nothing. Before: waves
1-25. After: waves 1-35. No relics, scarce racks or warbands: those came later.

- **Weapons last longer.** Both now top out at waves 15-18 (before: 6-10).
- **There's always something to buy, but the variety ends.** One-off tree upgrades run out at
  waves 30-31 and armour by about 31-35. After that only the four repeatable masteries are left,
  though their rising prices still take nearly all the coin.
- **Waves 1-20 are about as hard as before** for the masher, or slightly harder (waves 11-15). The other bot does a little better
  on most floors.
- **The Pit Master can be beaten.** 4 of 6 runs beat him inside 150 s (before: 0 of 6). The two
  misses are mashers who took only 2 and 6 hits in 150 s: a stand-off, not a loss.
- **The heat doesn't press harder on a masher who keeps buying.** Would-have-died per floor goes
  7.7, 6.0, 3.3 over waves 21-35, though damage taken rises: more health outruns it. The other
  bot's goes 42, 34, 30.
- **Oswin is a soft finish for the masher.** He falls in 21-55 s, when the waves before him take
  80-114 s. The other bot needs 79-108 s. He has 160 health and meets level VI weapons.
- **The Pit Master pays nothing** (0-111 coin for wave 20, both versions): he has no bounty.
- **Late waves get long for the other bot**: 12 of its 45 waves after 20 hit the 150 s limit,
  8 of them in one run (which never finished its armour either).

## Before and after, floor by floor

### mash (3 runs before, 3 after)

| floor (waves) | s / wave | hits / wave | dmg / wave | would-die / floor | coin earned on floor | still spendable at its end (+masteries) | purse left | ran dry (waves) | timeouts (forced bosses) |
|---|---|---|---|---|---|---|---|---|---|
| 1 (1-5) | 15 → 15 | 2.0 → 2.7 | 2.6 → 3.3 | 1.3 → 2.3 | 1450 → 1446 | 3130 (+0) → 2903 (+0) | 67 → 79 | 0 → 0 | 0 (0) → 0 (0) |
| 2 (6-10) | 28 → 32 | 5.4 → 5.9 | 10.4 → 10.7 | 6.7 → 6.7 | 2701 → 2519 | 4559 (+0) → 4688 (+0) | 68 → 41 | 0 → 0 | 0 (0) → 0 (0) |
| 3 (11-15) | 36 → 40 | 6.0 → 6.9 | 10.0 → 11.4 | 4.3 → 7.0 | 4055 → 3787 | 3977 (+0) → 5592 (+0) | 113 → 89 | 0 → 0 | 0 (0) → 1 (0) |
| 4 (16-20) | 73 → 71 | 10.4 → 8.3 | 14.4 → 14.3 | 5.7 → 6.7 | 4216 → 4124 | 11857 (+0) → 7548 (+0) | 39 → 149 | 0 → 0 | 3 (3) → 3 (2) |
| 5 (21-25) | 70 → 73 | 12.9 → 14.7 | 19.3 → 22.0 | 6.0 → 7.7 | 7434 → 7122 | 2736 (+1) → 8028 (+0) | 326 → 181 | 0 → 0 | 0 (0) → 1 (0) |
| 6 (26-30) | - → 87 | - → 18.9 | - → 26.4 | - → 6.0 | - → 11114 | - → 2346 (+4) | - → 197 | - → 0 | - → 0 (0) |
| 7 (31-35) | - → 87 | - → 20.0 | - → 27.1 | - → 3.3 | - → 23154 | - → 0 (+4) | - → 873 | - → 0 | - → 0 (0) |

Weapons at max level (wave per run): before pike [9, 10, 10], sword [6, 8, 9]; after pike [16, 17, 17], sword [15, 15, 15]

### skill (3 runs before, 3 after)

| floor (waves) | s / wave | hits / wave | dmg / wave | would-die / floor | coin earned on floor | still spendable at its end (+masteries) | purse left | ran dry (waves) | timeouts (forced bosses) |
|---|---|---|---|---|---|---|---|---|---|
| 1 (1-5) | 47 → 28 | 13.5 → 8.4 | 17.1 → 12.3 | 17.7 → 10.7 | 1504 → 1374 | 2997 (+0) → 3130 (+0) | 70 → 91 | 0 → 0 | 1 (0) → 0 (0) |
| 2 (6-10) | 71 → 77 | 25.7 → 23.1 | 41.4 → 42.5 | 35.0 → 35.3 | 2463 → 2585 | 4239 (+0) → 4123 (+0) | 120 → 124 | 0 → 0 | 1 (0) → 3 (1) |
| 3 (11-15) | 79 → 72 | 33.9 → 31.5 | 61.9 → 54.2 | 46.3 → 42.3 | 3767 → 3544 | 4379 (+0) → 5766 (+0) | 146 → 170 | 0 → 0 | 2 (2) → 1 (0) |
| 4 (16-20) | 105 → 80 | 40.1 → 29.8 | 67.7 → 53.7 | 41.7 → 35.3 | 4309 → 4091 | 11771 (+0) → 7948 (+0) | 68 → 106 | 0 → 0 | 5 (3) → 0 (0) |
| 5 (21-25) | 112 → 117 | 41.4 → 43.1 | 68.8 → 74.3 | 38.0 → 42.3 | 7281 → 7826 | 3575 (+1) → 8028 (+0) | 186 → 92 | 0 → 0 | 3 (0) → 3 (0) |
| 6 (26-30) | - → 122 | - → 50.3 | - → 76.8 | - → 34.0 | - → 11703 | - → 2504 (+4) | - → 323 | - → 0 | - → 5 (0) |
| 7 (31-35) | - → 123 | - → 56.6 | - → 94.7 | - → 30.0 | - → 24016 | - → 389 (+4) | - → 676 | - → 0 | - → 4 (0) |

Weapons at max level (wave per run): before pike [10, 10, 10], sword [9, 9, 10]; after pike [17, 18, 18], sword [15, 16, 17]

# Every run

Made by `tools/playtest/bot.gd` with `ECON=1` (one run straight through the waves, shopping
at every break) and `tools/playtest/econ_report.py`. Columns:

- **time**: seconds to clear the wave (150 = timed out). **hits / dmg**: hits taken and
  damage that got through armour.
- **earned**: coin that wave (kills, crowd rewards, interest). **total**: earned so far.
  **spent**: on the break after it. **purse**: left after shopping.
- **open**: what was still worth buying at the end of the break, at current prices: tree
  nodes open now (+ repeatable masteries open), weapon levels earned but not bought, weapon
  levels still to earn, armour upgrades on the racks. **open = 0 with coin in the purse** is
  the "ran out of things to buy" signal.
- **boss forced**: the bot couldn't finish the boss in 150 s, so he was killed for it (his
  bounty paid) and the run went on as after a win.
- **died**: times a player with real hearts (healed only by the bandages the bot buys) would
  have died that wave. The bot itself has a big health pool and plays on.

The shopping order (a fair player's): bandages when down two hearts; a weapon level as soon
as it's earned; the Gaolwarden's sword, then the pike; the cheapest open tree node; then
armour upgrades. It fights with whichever melee weapon is furthest from its next level.

## mash, run 0

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 8 | 0 | 0 | 0 | 135 | 135 | 120 | 15 | 620 (+0) | 0 | 0 | 860 | kick1 |
| 2 | 10 | 2 | 2 | 0 | 242 | 377 | 230 | 27 | 1590 (+0) | 0 | 0 | 860 | bandages, showman |
| 3 | 23 | 3 | 4 | 0 | 209 | 586 | 100 | 136 | 1590 (+0) | 0 | 0 | 860 | bandages |
| 4 | 14 | 2 | 4 | 1 | 275 | 861 | 300 | 111 | 1590 (+0) | 0 | 2400 | 860 | sword |
| 5 | 24 | 5 | 7 | 1 | 765 | 1626 | 850 | 26 | 2270 (+0) | 0 | 4650 | 860 | bandages, lvl:sword, pike, hearty, asbestos |
| 6 | 32 | 3 | 6 | 0 | 331 | 1957 | 224 | 133 | 2270 (+0) | 150 | 4500 | 941 | bandages, bandages |
| 7 | 37 | 10 | 20 | 3 | 439 | 2396 | 570 | 2 | 3090 (+0) | 400 | 3850 | 941 | lvl:pike, lvl:pike, step |
| 8 | 24 | 4 | 8 | 1 | 384 | 2780 | 224 | 162 | 3090 (+0) | 650 | 3600 | 941 | bandages, bandages |
| 9 | 43 | 10 | 18 | 2 | 458 | 3238 | 552 | 68 | 3180 (+0) | 800 | 3200 | 941 | bandages, lvl:sword, kick1 |
| 10 | 33 | 6 | 11 | 2 | 791 | 4029 | 800 | 59 | 3180 (+0) | 1300 | 1900 | 941 | fork:sword:a, fork:pike:a |
| 11 | 21 | 6 | 6 | 1 | 808 | 4837 | 850 | 17 | 4010 (+0) | 650 | 1900 | 1339 | lvl:sword, patron |
| 12 | 31 | 6 | 13 | 2 | 607 | 5444 | 470 | 154 | 3540 (+0) | 650 | 1900 | 1339 | showman, asbestos |
| 13 | 39 | 6 | 11 | 1 | 617 | 6061 | 762 | 9 | 3540 (+0) | 0 | 1900 | 1339 | bandages, lvl:pike |
| 14 | 35 | 7 | 13 | 2 | 683 | 6744 | 540 | 152 | 3400 (+0) | 0 | 1900 | 1339 | hearty, kick1 |
| 15 | 31 | 8 | 13 | 2 | 1052 | 7796 | 950 | 254 | 3400 (+0) | 950 | 0 | 1339 | fork2:sword:keen |
| 16 | 50 | 9 | 14 | 1 | 920 | 8716 | 1072 | 102 | 3400 (+0) | 0 | 0 | 1469 | bandages, fork2:pike:keen |
| 17 | 48 | 4 | 6 | 0 | 981 | 9697 | 1042 | 41 | 3280 (+0) | 0 | 0 | 1305 | bandages, step, pyromaniac, patron |
| 18 | 44 | 10 | 17 | 1 | 1212 | 10909 | 1059 | 194 | 3620 (+0) | 0 | 0 | 1305 | bandages, hobnails, charge, ironskin |
| 19 | 65 | 12 | 23 | 3 | 1267 | 12176 | 1150 | 311 | 3420 (+0) | 0 | 0 | 1305 | bloodsport, hearty, dressing |
| 20 | 150 (timeout), boss forced | 2 | 4 | 0 | 0 | 12176 | 109 | 202 | 3420 (+0) | 0 | 0 | 4461 | bandages |
| 21 | 55 | 9 | 15 | 1 | 1127 | 13303 | 1100 | 229 | 5970 (+0) | 0 | 0 | 4792 | encore, kindling, bandolier |
| 22 | 63 | 15 | 26 | 2 | 1330 | 14633 | 1554 | 5 | 8450 (+0) | 0 | 0 | 4114 | charge, sweep, shadowstep, back2 |
| 23 | 150 (timeout) | 40 | 46 | 5 | 1456 | 16089 | 1368 | 93 | 9500 (+0) | 0 | 0 | 3880 | bandages, bandages, drop, bandolier, head2 |
| 24 | 57 | 16 | 20 | 1 | 1441 | 17530 | 1450 | 84 | 6600 (+0) | 0 | 0 | 3880 | laststand, chargekick |
| 25 | 69 | 12 | 21 | 1 | 1592 | 19122 | 1500 | 176 | 3600 (+0) | 0 | 0 | 3880 | favourite, stormcaller |
| 26 | 63 | 14 | 26 | 2 | 1832 | 20954 | 1900 | 108 | 2700 (+1) | 0 | 0 | 3168 | thunderfoot, kickmastery, feet2, hands2 |
| 27 | 76 | 18 | 27 | 2 | 2618 | 23572 | 2500 | 226 | 1800 (+2) | 0 | 0 | 3168 | kickmastery, kickmastery, unbreakable |
| 28 | 91 | 15 | 20 | 0 | 1830 | 25402 | 1824 | 232 | 1800 (+2) | 0 | 0 | 2520 | toughness, toughness, torso2 |
| 29 | 108 | 21 | 28 | 1 | 1805 | 27207 | 1874 | 163 | 900 (+3) | 0 | 0 | 1572 | legend, fame, head3 |
| 30 | 75 | 22 | 30 | 1 | 3457 | 30664 | 3474 | 146 | 0 (+4) | 0 | 0 | 1098 | fame, fame, stormheart, elementalist, back3 |
| 31 | 92 | 27 | 34 | 1 | 3307 | 33971 | 3284 | 169 | 0 (+4) | 0 | 0 | 0 | elementalist, elementalist, kickmastery, torso3 |
| 32 | 93 | 22 | 26 | 0 | 4303 | 38274 | 3666 | 806 | 0 (+4) | 0 | 0 | 0 | bandages, bandages, fame, elementalist, toughness |
| 33 | 114 | 19 | 24 | 0 | 4278 | 42552 | 4166 | 918 | 0 (+4) | 0 | 0 | 0 | bandages, bandages, kickmastery, fame, elementalist |
| 34 | 113 | 24 | 29 | 0 | 5287 | 47839 | 6000 | 205 | 0 (+4) | 0 | 0 | 0 | kickmastery, toughness, fame, elementalist |
| 35 | 21 | 1 | 1 | 0 | 6546 | 54385 | 5100 | 1651 | 0 (+4) | 0 | 0 | 0 | kickmastery, fame, elementalist |

Weapons at max level: pike at wave 16, sword at wave 15

## mash, run 1

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 8 | 0 | 0 | 0 | 135 | 135 | 120 | 15 | 620 (+0) | 0 | 0 | 860 | kick1 |
| 2 | 10 | 1 | 1 | 0 | 142 | 277 | 130 | 27 | 1590 (+0) | 0 | 0 | 860 | showman |
| 3 | 16 | 1 | 1 | 0 | 172 | 449 | 150 | 49 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 4 | 14 | 2 | 3 | 0 | 268 | 717 | 250 | 67 | 2270 (+0) | 0 | 0 | 860 | bandages, asbestos |
| 5 | 29 | 2 | 3 | 0 | 580 | 1297 | 500 | 147 | 2270 (+0) | 0 | 2400 | 860 | bandages, bandages, sword |
| 6 | 22 | 2 | 2 | 0 | 365 | 1662 | 400 | 112 | 2270 (+0) | 0 | 2000 | 941 | lvl:sword, lvl:sword |
| 7 | 23 | 6 | 12 | 2 | 417 | 2079 | 400 | 129 | 2270 (+0) | 0 | 1600 | 941 | fork:sword:a |
| 8 | 28 | 2 | 4 | 0 | 463 | 2542 | 506 | 86 | 3090 (+0) | 0 | 4000 | 941 | pike, step |
| 9 | 43 | 10 | 24 | 3 | 464 | 3006 | 400 | 150 | 3090 (+0) | 400 | 3200 | 941 | lvl:pike, lvl:pike |
| 10 | 33 | 5 | 8 | 1 | 817 | 3823 | 952 | 15 | 3180 (+0) | 400 | 2550 | 941 | bandages, lvl:sword, kick1 |
| 11 | 35 | 15 | 22 | 4 | 635 | 4458 | 600 | 50 | 4010 (+0) | 650 | 1900 | 1339 | fork:pike:a, patron |
| 12 | 31 | 4 | 7 | 1 | 673 | 5131 | 650 | 73 | 4010 (+0) | 0 | 1900 | 1339 | lvl:pike |
| 13 | 27 | 3 | 5 | 0 | 659 | 5790 | 730 | 2 | 3680 (+0) | 0 | 1900 | 1339 | showman, asbestos, hearty |
| 14 | 36 | 4 | 8 | 1 | 623 | 6413 | 392 | 233 | 3400 (+0) | 0 | 1900 | 1339 | bandages, kick1 |
| 15 | 16 | 5 | 10 | 1 | 1234 | 7647 | 1464 | 3 | 3110 (+0) | 950 | 0 | 1339 | bandages, bandages, fork2:sword:keen, step |
| 16 | 49 | 11 | 17 | 2 | 933 | 8580 | 752 | 184 | 3280 (+0) | 950 | 0 | 1305 | bandages, pyromaniac, patron |
| 17 | 48 | 7 | 11 | 1 | 1025 | 9605 | 1059 | 150 | 3280 (+0) | 0 | 0 | 1305 | bandages, fork2:pike:keen |
| 18 | 150 (timeout) | 14 | 25 | 3 | 881 | 10486 | 709 | 322 | 3920 (+0) | 0 | 0 | 1305 | bandages, hobnails, charge |
| 19 | 44 | 12 | 22 | 2 | 1026 | 11512 | 1318 | 30 | 2920 (+0) | 0 | 0 | 1305 | bandages, bandages, ironskin, bloodsport, hearty |
| 20 | 150 (timeout), boss forced | 6 | 11 | 1 | 23 | 11535 | 0 | 53 | 2920 (+0) | 0 | 0 | 4461 |  |
| 21 | 70 | 11 | 17 | 2 | 1513 | 13048 | 1551 | 15 | 3420 (+0) | 0 | 0 | 4114 | bandages, dressing, encore, kindling, back2 |
| 22 | 82 | 13 | 18 | 1 | 1356 | 14404 | 1170 | 201 | 7050 (+0) | 0 | 0 | 4114 | bandolier, charge, sweep |
| 23 | 70 | 15 | 23 | 2 | 1235 | 15639 | 1368 | 68 | 9950 (+0) | 0 | 0 | 3880 | bandages, bandages, shadowstep, drop, head2 |
| 24 | 65 | 14 | 20 | 1 | 1950 | 17589 | 1900 | 118 | 6600 (+0) | 0 | 0 | 3880 | bandolier, laststand, chargekick |
| 25 | 88 | 19 | 30 | 2 | 1380 | 18969 | 1218 | 280 | 5100 (+0) | 0 | 0 | 2524 | favourite, feet2, hands2 |
| 26 | 84 | 13 | 20 | 1 | 1857 | 20826 | 1974 | 163 | 2700 (+1) | 0 | 0 | 2046 | stormcaller, thunderfoot, torso2 |
| 27 | 82 | 17 | 22 | 1 | 2321 | 23147 | 2350 | 134 | 2700 (+1) | 0 | 0 | 2046 | bandages, bandages, kickmastery, kickmastery, kickmastery |
| 28 | 86 | 17 | 25 | 1 | 2418 | 25565 | 2525 | 27 | 1800 (+2) | 0 | 0 | 2046 | bandages, unbreakable, toughness, toughness |
| 29 | 92 | 19 | 28 | 1 | 1798 | 27363 | 1400 | 425 | 900 (+3) | 0 | 0 | 2046 | legend, fame |
| 30 | 97 | 18 | 22 | 0 | 2464 | 29827 | 2500 | 389 | 0 (+4) | 0 | 0 | 2046 | fame, fame, stormheart |
| 31 | 98 | 18 | 26 | 1 | 3797 | 33624 | 3705 | 481 | 0 (+4) | 0 | 0 | 1168 | elementalist, elementalist, elementalist, kickmastery, head3 |
| 32 | 95 | 27 | 38 | 2 | 3664 | 37288 | 3984 | 161 | 0 (+4) | 0 | 0 | 0 | fame, elementalist, toughness, torso3 |
| 33 | 80 | 25 | 26 | 0 | 3848 | 41136 | 3900 | 109 | 0 (+4) | 0 | 0 | 0 | kickmastery, fame, elementalist |
| 34 | 106 | 15 | 19 | 0 | 4975 | 46111 | 4633 | 451 | 0 (+4) | 0 | 0 | 0 | bandages, kickmastery, toughness, fame |
| 35 | 55 | 15 | 30 | 1 | 6890 | 53001 | 7132 | 209 | 0 (+4) | 0 | 0 | 0 | bandages, bandages, bandages, bandages, elementalist, kickmastery, fame, elementalist |

Weapons at max level: pike at wave 17, sword at wave 15

## mash, run 2

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 8 | 1 | 1 | 0 | 169 | 169 | 100 | 69 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 8 | 6 | 6 | 2 | 238 | 407 | 220 | 87 | 1300 (+0) | 0 | 0 | 860 | bandages, kick1 |
| 3 | 12 | 9 | 9 | 2 | 227 | 634 | 300 | 14 | 1300 (+0) | 0 | 2400 | 860 | sword |
| 4 | 20 | 2 | 3 | 0 | 201 | 835 | 100 | 115 | 1300 (+0) | 150 | 2250 | 860 | bandages |
| 5 | 20 | 5 | 6 | 1 | 580 | 1415 | 630 | 65 | 1590 (+0) | 0 | 2000 | 860 | bandages, lvl:sword, lvl:sword, showman |
| 6 | 24 | 4 | 5 | 1 | 354 | 1769 | 412 | 7 | 2270 (+0) | 400 | 1600 | 941 | bandages, hearty, asbestos |
| 7 | 25 | 4 | 5 | 0 | 409 | 2178 | 282 | 134 | 3090 (+0) | 400 | 1600 | 941 | bandages, step |
| 8 | 27 | 5 | 10 | 1 | 454 | 2632 | 512 | 76 | 3090 (+0) | 0 | 1600 | 941 | bandages, fork:sword:a |
| 9 | 38 | 6 | 8 | 1 | 640 | 3272 | 526 | 190 | 3180 (+0) | 0 | 4000 | 941 | pike, kick1 |
| 10 | 52 | 11 | 20 | 3 | 770 | 4042 | 912 | 48 | 3180 (+0) | 0 | 3200 | 941 | bandages, lvl:sword, lvl:pike |
| 11 | 24 | 11 | 18 | 2 | 752 | 4794 | 650 | 150 | 3180 (+0) | 0 | 2550 | 1488 | lvl:pike, fork:pike:a |
| 12 | 150 (timeout) | 4 | 6 | 1 | 576 | 5370 | 650 | 76 | 3180 (+0) | 0 | 1900 | 1488 | lvl:pike |
| 13 | 47 | 5 | 7 | 0 | 610 | 5980 | 544 | 142 | 3790 (+0) | 0 | 1900 | 1339 | bandages, patron, showman |
| 14 | 28 | 5 | 8 | 0 | 843 | 6823 | 790 | 195 | 3400 (+0) | 0 | 1900 | 1339 | asbestos, hearty, kick1 |
| 15 | 47 | 15 | 24 | 3 | 990 | 7813 | 1174 | 11 | 3400 (+0) | 950 | 0 | 1339 | bandages, bandages, fork2:sword:keen |
| 16 | 58 | 13 | 19 | 3 | 844 | 8657 | 712 | 143 | 3610 (+0) | 950 | 0 | 1469 | bandages, step, pyromaniac |
| 17 | 52 | 10 | 21 | 2 | 1007 | 9664 | 950 | 200 | 3610 (+0) | 0 | 0 | 1469 | fork2:pike:keen |
| 18 | 60 | 8 | 16 | 1 | 1207 | 10871 | 1402 | 5 | 3620 (+0) | 0 | 0 | 1305 | bandages, patron, hobnails, charge, ironskin |
| 19 | 52 | 5 | 6 | 0 | 1046 | 11917 | 750 | 301 | 2920 (+0) | 0 | 0 | 1305 | bloodsport, hearty |
| 20 | 45 | 2 | 3 | 0 | 0 | 11917 | 109 | 192 | 2920 (+0) | 0 | 0 | 4461 | bandages |
| 21 | 61 | 16 | 32 | 2 | 1331 | 13248 | 1434 | 89 | 3420 (+0) | 0 | 0 | 4792 | bandages, bandages, dressing, encore, kindling |
| 22 | 61 | 9 | 15 | 1 | 1524 | 14772 | 1521 | 92 | 7050 (+0) | 0 | 0 | 4114 | bandages, bandolier, charge, sweep, back2 |
| 23 | 68 | 8 | 12 | 0 | 1395 | 16167 | 1368 | 119 | 9950 (+0) | 0 | 0 | 3880 | bandages, bandages, shadowstep, drop, head2 |
| 24 | 63 | 11 | 14 | 0 | 1281 | 17448 | 1267 | 133 | 8100 (+0) | 0 | 0 | 3880 | bandages, bandolier, laststand |
| 25 | 75 | 12 | 21 | 2 | 1455 | 18903 | 1500 | 88 | 5100 (+0) | 0 | 0 | 3880 | chargekick, favourite |
| 26 | 68 | 21 | 23 | 1 | 2302 | 21205 | 2275 | 115 | 2700 (+1) | 0 | 0 | 4142 | bandages, stormcaller, thunderfoot, kickmastery |
| 27 | 85 | 26 | 33 | 3 | 1858 | 23063 | 1725 | 248 | 2700 (+1) | 0 | 0 | 4142 | bandages, kickmastery, kickmastery |
| 28 | 74 | 21 | 31 | 2 | 1832 | 24895 | 2000 | 80 | 1800 (+2) | 0 | 0 | 3418 | bandages, bandages, unbreakable, toughness, feet2 |
| 29 | 92 | 20 | 30 | 1 | 2533 | 27428 | 2425 | 188 | 900 (+3) | 0 | 0 | 2694 | bandages, bandages, bandages, toughness, legend, hands2 |
| 30 | 126 | 22 | 31 | 1 | 2418 | 29846 | 2549 | 57 | 900 (+3) | 0 | 0 | 2994 | bandages, fame, fame, fame, torso2 |
| 31 | 100 | 32 | 49 | 2 | 2971 | 32817 | 2871 | 157 | 0 (+4) | 0 | 0 | 2683 | bandages, bandages, stormheart, elementalist, elementalist, hands3 |
| 32 | 102 | 26 | 40 | 2 | 3236 | 36053 | 3100 | 293 | 0 (+4) | 0 | 0 | 2683 | elementalist, kickmastery, fame |
| 33 | 94 | 17 | 18 | 0 | 4734 | 40787 | 4743 | 284 | 0 (+4) | 0 | 0 | 1168 | bandages, elementalist, toughness, kickmastery, head3, back3 |
| 34 | 109 | 25 | 33 | 0 | 4480 | 45267 | 4366 | 398 | 0 (+4) | 0 | 0 | 1168 | bandages, bandages, fame, elementalist, kickmastery |
| 35 | 38 | 7 | 13 | 1 | 7145 | 52412 | 6784 | 759 | 0 (+4) | 0 | 0 | 0 | toughness, fame, elementalist, kickmastery, torso3 |

Weapons at max level: pike at wave 17, sword at wave 15

## skill, run 0

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 9 | 4 | 6 | 1 | 135 | 135 | 120 | 15 | 620 (+0) | 0 | 0 | 860 | kick1 |
| 2 | 11 | 2 | 2 | 0 | 135 | 270 | 130 | 20 | 1590 (+0) | 0 | 0 | 860 | showman |
| 3 | 24 | 7 | 7 | 2 | 152 | 422 | 150 | 22 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 4 | 21 | 3 | 5 | 0 | 189 | 611 | 200 | 11 | 1870 (+0) | 0 | 0 | 860 | bandages, bandages |
| 5 | 47 | 18 | 33 | 5 | 769 | 1380 | 650 | 130 | 2270 (+0) | 0 | 2400 | 860 | bandages, bandages, sword, asbestos |
| 6 | 150 (timeout) | 19 | 41 | 7 | 264 | 1644 | 262 | 132 | 2270 (+0) | 250 | 2000 | 941 | bandages, lvl:sword |
| 7 | 34 | 16 | 22 | 4 | 693 | 2337 | 762 | 63 | 2270 (+0) | 0 | 1600 | 941 | bandages, lvl:sword, fork:sword:a |
| 8 | 96 | 35 | 53 | 9 | 429 | 2766 | 394 | 98 | 3090 (+0) | 0 | 1600 | 941 | bandages, bandages, step |
| 9 | 32 | 20 | 37 | 6 | 888 | 3654 | 950 | 36 | 4010 (+0) | 0 | 4000 | 847 | bandages, bandages, pike, kick1, patron |
| 10 | 150 (timeout), boss forced | 6 | 8 | 1 | 1116 | 4770 | 1120 | 32 | 3540 (+0) | 0 | 3350 | 847 | lvl:sword, showman, asbestos |
| 11 | 48 | 21 | 45 | 8 | 831 | 5601 | 800 | 63 | 3540 (+0) | 0 | 2550 | 1339 | lvl:pike, lvl:pike, fork:pike:a |
| 12 | 66 | 20 | 33 | 5 | 544 | 6145 | 540 | 67 | 3400 (+0) | 650 | 1900 | 1339 | hearty, kick1 |
| 13 | 49 | 15 | 36 | 4 | 606 | 6751 | 514 | 159 | 3110 (+0) | 650 | 1900 | 1339 | bandages, bandages, step |
| 14 | 54 | 19 | 30 | 4 | 622 | 7373 | 650 | 131 | 3110 (+0) | 0 | 1900 | 1339 | lvl:pike |
| 15 | 105 | 81 | 129 | 19 | 990 | 8363 | 854 | 267 | 3280 (+0) | 1900 | 0 | 1190 | bandages, bandages, pyromaniac, patron |
| 16 | 112 | 49 | 73 | 10 | 859 | 9222 | 818 | 308 | 3920 (+0) | 1900 | 0 | 1305 | bandages, bandages, hobnails, charge |
| 17 | 73 | 23 | 41 | 5 | 1146 | 10368 | 1168 | 286 | 3920 (+0) | 950 | 0 | 1305 | bandages, bandages, fork2:sword:keen |
| 18 | 46 | 15 | 27 | 3 | 1211 | 11579 | 1300 | 197 | 3620 (+0) | 0 | 0 | 1305 | fork2:pike:keen, ironskin |
| 19 | 83 | 34 | 68 | 9 | 941 | 12520 | 968 | 170 | 2920 (+0) | 0 | 0 | 1305 | bandages, bandages, bloodsport, hearty |
| 20 | 95 | 28 | 46 | 5 | 111 | 12631 | 109 | 172 | 2920 (+0) | 0 | 0 | 4461 | bandages |
| 21 | 150 (timeout) | 58 | 95 | 10 | 1336 | 13967 | 1434 | 74 | 3420 (+0) | 0 | 0 | 4792 | bandages, bandages, dressing, encore, kindling |
| 22 | 150 (timeout) | 61 | 97 | 12 | 1229 | 15196 | 1170 | 133 | 7050 (+0) | 0 | 0 | 4792 | bandolier, charge, sweep |
| 23 | 128 | 31 | 58 | 6 | 1622 | 16818 | 1584 | 171 | 9500 (+0) | 0 | 0 | 4792 | bandages, bandages, shadowstep, drop, bandolier |
| 24 | 81 | 36 | 66 | 7 | 1445 | 18263 | 1450 | 166 | 6600 (+0) | 0 | 0 | 4792 | laststand, chargekick |
| 25 | 94 | 26 | 49 | 5 | 2104 | 20367 | 2085 | 185 | 3600 (+0) | 0 | 0 | 3880 | bandages, favourite, stormcaller, back2, head2 |
| 26 | 62 | 36 | 48 | 5 | 2194 | 22561 | 2350 | 29 | 2700 (+1) | 0 | 0 | 4142 | bandages, bandages, thunderfoot, kickmastery, kickmastery |
| 27 | 74 | 38 | 61 | 7 | 1806 | 24367 | 1800 | 35 | 1800 (+2) | 0 | 0 | 4142 | kickmastery, unbreakable |
| 28 | 99 | 47 | 69 | 6 | 1753 | 26120 | 1750 | 38 | 1800 (+2) | 0 | 0 | 3418 | toughness, toughness, feet2 |
| 29 | 86 | 44 | 63 | 4 | 2733 | 28853 | 2674 | 97 | 900 (+3) | 0 | 0 | 2046 | legend, fame, fame, hands2, torso2 |
| 30 | 140 | 71 | 117 | 8 | 3284 | 32137 | 3000 | 381 | 0 (+4) | 0 | 0 | 2046 | fame, stormheart, elementalist, elementalist |
| 31 | 101 | 58 | 94 | 6 | 3566 | 35703 | 3738 | 209 | 0 (+4) | 0 | 0 | 1168 | bandages, elementalist, kickmastery, fame, head3 |
| 32 | 88 | 47 | 70 | 4 | 4178 | 39881 | 3866 | 521 | 0 (+4) | 0 | 0 | 1168 | bandages, bandages, elementalist, toughness, kickmastery |
| 33 | 149 | 65 | 102 | 6 | 4793 | 44674 | 4684 | 630 | 0 (+4) | 0 | 0 | 0 | fame, elementalist, kickmastery, torso3 |
| 34 | 134 | 62 | 84 | 5 | 5327 | 50001 | 4500 | 1457 | 0 (+4) | 0 | 0 | 0 | toughness, fame, elementalist |
| 35 | 84 | 50 | 104 | 7 | 8425 | 58426 | 8800 | 1082 | 0 (+4) | 0 | 0 | 0 | kickmastery, fame, elementalist, toughness, kickmastery |

Weapons at max level: pike at wave 18, sword at wave 17

## skill, run 1

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 12 | 4 | 5 | 1 | 117 | 117 | 0 | 117 | 550 (+0) | 0 | 0 | 860 |  |
| 2 | 27 | 8 | 8 | 2 | 157 | 274 | 250 | 24 | 1590 (+0) | 0 | 0 | 860 | kick1, showman |
| 3 | 30 | 7 | 9 | 2 | 191 | 465 | 150 | 65 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 4 | 25 | 11 | 16 | 2 | 176 | 641 | 200 | 41 | 1870 (+0) | 0 | 0 | 860 | bandages, bandages |
| 5 | 56 | 18 | 34 | 5 | 745 | 1386 | 650 | 136 | 2270 (+0) | 0 | 2400 | 860 | bandages, bandages, sword, asbestos |
| 6 | 49 | 13 | 32 | 4 | 295 | 1681 | 262 | 169 | 2270 (+0) | 250 | 2000 | 941 | bandages, lvl:sword |
| 7 | 150 (timeout) | 58 | 82 | 15 | 299 | 1980 | 362 | 106 | 2270 (+0) | 400 | 1600 | 941 | bandages, lvl:sword |
| 8 | 51 | 12 | 22 | 3 | 371 | 2351 | 448 | 29 | 2270 (+0) | 400 | 4000 | 941 | bandages, pike |
| 9 | 61 | 26 | 51 | 9 | 535 | 2886 | 550 | 14 | 2270 (+0) | 250 | 3600 | 941 | fork:sword:a, lvl:pike |
| 10 | 98 | 35 | 64 | 12 | 796 | 3682 | 650 | 160 | 2270 (+0) | 250 | 2950 | 941 | lvl:sword |
| 11 | 23 | 11 | 13 | 2 | 965 | 4647 | 1010 | 115 | 3180 (+0) | 0 | 2550 | 1488 | lvl:pike, fork:pike:a, step, kick1 |
| 12 | 58 | 20 | 37 | 6 | 503 | 5150 | 544 | 74 | 3790 (+0) | 650 | 1900 | 1339 | bandages, patron, showman |
| 13 | 49 | 19 | 38 | 6 | 614 | 5764 | 622 | 66 | 3680 (+0) | 650 | 1900 | 1339 | bandages, asbestos, hearty |
| 14 | 67 | 25 | 50 | 7 | 567 | 6331 | 392 | 241 | 3400 (+0) | 650 | 1900 | 1339 | bandages, kick1 |
| 15 | 134 | 66 | 116 | 18 | 992 | 7323 | 1052 | 181 | 3110 (+0) | 950 | 950 | 1339 | bandages, lvl:pike, step |
| 16 | 60 | 17 | 28 | 3 | 961 | 8284 | 1072 | 70 | 3110 (+0) | 950 | 0 | 1469 | bandages, fork2:sword:keen |
| 17 | 57 | 27 | 53 | 7 | 776 | 9060 | 544 | 302 | 3610 (+0) | 950 | 0 | 1469 | bandages, bandages, pyromaniac |
| 18 | 75 | 31 | 64 | 8 | 1320 | 10380 | 1524 | 98 | 3280 (+0) | 0 | 0 | 1305 | bandages, bandages, fork2:pike:keen, patron |
| 19 | 102 | 36 | 70 | 10 | 860 | 11240 | 950 | 8 | 3620 (+0) | 0 | 0 | 1305 | hobnails, charge, ironskin |
| 20 | 81 | 33 | 56 | 8 | 69 | 11309 | 0 | 77 | 3620 (+0) | 0 | 0 | 4461 |  |
| 21 | 123 | 51 | 95 | 13 | 1124 | 12433 | 1101 | 100 | 2920 (+0) | 0 | 0 | 4114 | bandages, bloodsport, hearty, back2 |
| 22 | 93 | 49 | 82 | 9 | 1605 | 14038 | 1500 | 205 | 5970 (+0) | 0 | 0 | 4114 | dressing, encore, kindling, bandolier |
| 23 | 94 | 40 | 77 | 9 | 1386 | 15424 | 1554 | 37 | 8450 (+0) | 0 | 0 | 3880 | charge, sweep, shadowstep, head2 |
| 24 | 127 | 47 | 79 | 9 | 1250 | 16674 | 1134 | 153 | 9500 (+0) | 0 | 0 | 3202 | drop, bandolier, feet2 |
| 25 | 128 | 25 | 28 | 1 | 3204 | 19878 | 3301 | 56 | 3600 (+0) | 0 | 0 | 2524 | bandages, laststand, chargekick, favourite, stormcaller, hands2 |
| 26 | 150 (timeout) | 41 | 51 | 5 | 3242 | 23120 | 3125 | 173 | 2700 (+1) | 0 | 0 | 4116 | bandages, thunderfoot, kickmastery, kickmastery, kickmastery |
| 27 | 150 (timeout) | 62 | 94 | 10 | 2509 | 25629 | 2650 | 32 | 1800 (+2) | 0 | 0 | 4116 | bandages, bandages, unbreakable, toughness, toughness |
| 28 | 122 | 56 | 81 | 6 | 1908 | 27537 | 1849 | 91 | 900 (+3) | 0 | 0 | 3468 | bandages, legend, fame, torso2 |
| 29 | 133 | 53 | 87 | 6 | 2287 | 29824 | 2324 | 54 | 900 (+3) | 0 | 0 | 2994 | bandages, bandages, fame, fame, hands3 |
| 30 | 124 | 50 | 76 | 5 | 3669 | 33493 | 3474 | 249 | 0 (+4) | 0 | 0 | 2520 | stormheart, elementalist, elementalist, elementalist, feet3 |
| 31 | 132 | 62 | 93 | 6 | 3522 | 37015 | 3699 | 72 | 0 (+4) | 0 | 0 | 2683 | bandages, bandages, bandages, kickmastery, fame, elementalist |
| 32 | 95 | 46 | 67 | 3 | 4073 | 41088 | 3933 | 212 | 0 (+4) | 0 | 0 | 2683 | bandages, toughness, kickmastery, fame |
| 33 | 148 | 55 | 91 | 5 | 4453 | 45541 | 4300 | 365 | 0 (+4) | 0 | 0 | 2683 | elementalist, kickmastery, toughness |
| 34 | 129 | 56 | 91 | 5 | 4516 | 50057 | 4700 | 181 | 0 (+4) | 0 | 0 | 2683 | fame, elementalist, kickmastery |
| 35 | 79 | 54 | 108 | 7 | 8135 | 58192 | 8243 | 73 | 0 (+4) | 0 | 0 | 1168 | bandages, fame, elementalist, toughness, kickmastery, head3, back3 |

Weapons at max level: pike at wave 18, sword at wave 16

## skill, run 2

| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 10 | 3 | 3 | 0 | 171 | 171 | 100 | 71 | 550 (+0) | 0 | 0 | 860 | bandages |
| 2 | 39 | 14 | 17 | 4 | 126 | 297 | 120 | 77 | 1300 (+0) | 0 | 0 | 860 | kick1 |
| 3 | 29 | 8 | 11 | 2 | 160 | 457 | 230 | 7 | 1590 (+0) | 0 | 0 | 860 | bandages, showman |
| 4 | 32 | 9 | 12 | 3 | 186 | 643 | 150 | 43 | 1870 (+0) | 0 | 0 | 860 | hearty |
| 5 | 41 | 10 | 17 | 3 | 714 | 1357 | 750 | 7 | 2270 (+0) | 0 | 4800 | 860 | sword, pike, asbestos |
| 6 | 42 | 13 | 23 | 4 | 228 | 1585 | 112 | 123 | 2270 (+0) | 150 | 4650 | 941 | bandages |
| 7 | 51 | 17 | 36 | 6 | 412 | 1997 | 400 | 135 | 2270 (+0) | 150 | 4250 | 941 | lvl:sword, lvl:sword |
| 8 | 63 | 24 | 60 | 9 | 282 | 2279 | 262 | 155 | 2270 (+0) | 250 | 4000 | 941 | bandages, lvl:pike |
| 9 | 55 | 20 | 47 | 7 | 355 | 2634 | 420 | 90 | 3090 (+0) | 400 | 3600 | 941 | lvl:pike, step |
| 10 | 69 | 32 | 60 | 10 | 791 | 3425 | 702 | 179 | 3180 (+0) | 400 | 3200 | 941 | bandages, fork:sword:a, kick1 |
| 11 | 40 | 13 | 22 | 3 | 673 | 4098 | 772 | 80 | 3180 (+0) | 650 | 2550 | 1488 | bandages, bandages, bandages, fork:pike:a |
| 12 | 64 | 25 | 51 | 8 | 606 | 4704 | 668 | 18 | 3790 (+0) | 1300 | 1900 | 1339 | bandages, bandages, patron, showman |
| 13 | 150 (timeout) | 55 | 67 | 12 | 562 | 5266 | 362 | 218 | 3540 (+0) | 1300 | 1900 | 1339 | bandages, asbestos |
| 14 | 50 | 20 | 44 | 7 | 596 | 5862 | 650 | 164 | 3540 (+0) | 650 | 1900 | 1339 | lvl:sword |
| 15 | 129 | 63 | 102 | 18 | 961 | 6823 | 1062 | 63 | 3540 (+0) | 650 | 950 | 1339 | bandages, fork2:sword:keen |
| 16 | 59 | 23 | 42 | 7 | 1079 | 7902 | 910 | 232 | 3680 (+0) | 950 | 0 | 1469 | lvl:pike, hearty |
| 17 | 60 | 31 | 60 | 8 | 887 | 8789 | 950 | 169 | 3680 (+0) | 0 | 0 | 1469 | fork2:pike:keen |
| 18 | 90 | 37 | 64 | 8 | 895 | 9684 | 814 | 250 | 3110 (+0) | 0 | 0 | 1469 | bandages, bandages, kick1, step |
| 19 | 120 | 38 | 73 | 9 | 1115 | 10799 | 1230 | 135 | 3920 (+0) | 0 | 0 | 1305 | pyromaniac, patron, hobnails, charge |
| 20 | 85 | 25 | 41 | 6 | 43 | 10842 | 109 | 69 | 3920 (+0) | 0 | 0 | 4461 | bandages |
| 21 | 101 | 49 | 92 | 14 | 1231 | 12073 | 1100 | 200 | 2920 (+0) | 0 | 0 | 4792 | ironskin, bloodsport, hearty |
| 22 | 138 | 45 | 70 | 7 | 1278 | 13351 | 1434 | 44 | 3420 (+0) | 0 | 0 | 4792 | bandages, bandages, dressing, encore, kindling |
| 23 | 90 | 32 | 55 | 6 | 1418 | 14769 | 1287 | 175 | 7050 (+0) | 0 | 0 | 4792 | bandages, bandolier, charge, sweep |
| 24 | 150 (timeout) | 54 | 96 | 11 | 1888 | 16657 | 2050 | 13 | 8100 (+0) | 0 | 0 | 4792 | shadowstep, drop, bandolier, laststand |
| 25 | 106 | 43 | 76 | 8 | 1358 | 18015 | 1335 | 36 | 6600 (+0) | 0 | 0 | 3880 | bandages, chargekick, back2, head2 |
| 26 | 110 | 37 | 69 | 7 | 2080 | 20095 | 2000 | 116 | 3600 (+0) | 0 | 0 | 2694 | favourite, stormcaller, feet2, hands2 |
| 27 | 133 | 54 | 90 | 10 | 1702 | 21797 | 1724 | 94 | 2700 (+1) | 0 | 0 | 2046 | thunderfoot, kickmastery, torso2 |
| 28 | 150 (timeout) | 59 | 94 | 10 | 2082 | 23879 | 2074 | 102 | 2700 (+1) | 0 | 0 | 1098 | kickmastery, kickmastery, head3 |
| 29 | 150 (timeout) | 51 | 70 | 7 | 2094 | 25973 | 1824 | 372 | 1800 (+2) | 0 | 0 | 2046 | unbreakable, toughness, torso2 |
| 30 | 150 (timeout) | 56 | 82 | 6 | 1766 | 27739 | 1800 | 338 | 900 (+3) | 0 | 0 | 2046 | toughness, legend |
| 31 | 150 (timeout) | 74 | 125 | 9 | 3275 | 31014 | 3266 | 347 | 0 (+4) | 0 | 0 | 2178 | bandages, bandages, fame, fame, fame, stormheart |
| 32 | 150 (timeout) | 58 | 97 | 6 | 2871 | 33885 | 3004 | 214 | 0 (+4) | 0 | 0 | 1673 | bandages, bandages, bandages, elementalist, elementalist, elementalist, feet3 |
| 33 | 150 (timeout) | 51 | 86 | 5 | 4150 | 38035 | 3938 | 426 | 0 (+4) | 0 | 0 | 1168 | bandages, kickmastery, fame, elementalist, back3 |
| 34 | 150 (timeout) | 60 | 103 | 8 | 3439 | 41474 | 3800 | 65 | 0 (+4) | 0 | 0 | 1168 | toughness, kickmastery, fame |
| 35 | 108 | 51 | 106 | 8 | 7326 | 48800 | 6517 | 874 | 0 (+4) | 0 | 0 | 0 | bandages, elementalist, kickmastery, toughness, fame, torso3 |

Weapons at max level: pike at wave 17, sword at wave 15

## Averages per wave

### mash (3 runs)

| wave | time | hits | dmg | died | earned | total | purse after shop | tree open | lv earned | lv to earn |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 8 | 0.3 | 0.3 | 0.0 | 146 | 146 | 33 | 597 | 0 | 0 |
| 2 | 9 | 3.0 | 3.0 | 0.7 | 207 | 354 | 47 | 1493 | 0 | 0 |
| 3 | 17 | 4.3 | 4.7 | 0.7 | 203 | 556 | 66 | 1587 | 0 | 800 |
| 4 | 16 | 2.0 | 3.3 | 0.3 | 248 | 804 | 98 | 1720 | 50 | 1550 |
| 5 | 24 | 4.0 | 5.3 | 0.7 | 642 | 1446 | 79 | 2043 | 0 | 3017 |
| 6 | 26 | 3.0 | 4.3 | 0.3 | 350 | 1796 | 84 | 2270 | 183 | 2700 |
| 7 | 28 | 6.7 | 12.3 | 1.7 | 422 | 2218 | 88 | 2817 | 267 | 2350 |
| 8 | 26 | 3.7 | 7.3 | 0.7 | 434 | 2651 | 108 | 3090 | 217 | 3067 |
| 9 | 41 | 8.7 | 16.7 | 2.0 | 521 | 3172 | 136 | 3150 | 400 | 3467 |
| 10 | 39 | 7.3 | 13.0 | 2.0 | 793 | 3965 | 41 | 3180 | 567 | 2550 |
| 11 | 27 | 10.7 | 15.3 | 2.3 | 732 | 4696 | 72 | 3733 | 433 | 2117 |
| 12 | 71 | 4.7 | 8.7 | 1.3 | 619 | 5315 | 101 | 3577 | 217 | 1900 |
| 13 | 38 | 4.7 | 7.7 | 0.3 | 629 | 5944 | 51 | 3670 | 0 | 1900 |
| 14 | 33 | 5.3 | 9.7 | 1.0 | 716 | 6660 | 193 | 3400 | 0 | 1900 |
| 15 | 31 | 9.3 | 15.7 | 2.0 | 1092 | 7752 | 89 | 3303 | 950 | 0 |
| 16 | 52 | 11.0 | 16.7 | 2.0 | 899 | 8651 | 143 | 3430 | 633 | 0 |
| 17 | 49 | 7.0 | 12.7 | 1.0 | 1004 | 9655 | 130 | 3390 | 0 | 0 |
| 18 | 85 | 10.7 | 19.3 | 1.7 | 1100 | 10755 | 174 | 3720 | 0 | 0 |
| 19 | 54 | 9.7 | 17.0 | 1.7 | 1113 | 11868 | 214 | 3087 | 0 | 0 |
| 20 | 115 | 3.3 | 6.0 | 0.3 | 8 | 11876 | 149 | 3087 | 0 | 0 |
| 21 | 62 | 12.0 | 21.3 | 1.7 | 1324 | 13200 | 111 | 4270 | 0 | 0 |
| 22 | 69 | 12.3 | 19.7 | 1.3 | 1403 | 14603 | 99 | 7517 | 0 | 0 |
| 23 | 96 | 21.0 | 27.0 | 2.3 | 1362 | 15965 | 93 | 9800 | 0 | 0 |
| 24 | 62 | 13.7 | 18.0 | 0.7 | 1557 | 17522 | 112 | 7100 | 0 | 0 |
| 25 | 77 | 14.3 | 24.0 | 1.7 | 1476 | 18998 | 181 | 4600 | 0 | 0 |
| 26 | 72 | 16.0 | 23.0 | 1.3 | 1997 | 20995 | 129 | 2700 | 0 | 0 |
| 27 | 81 | 20.3 | 27.3 | 2.0 | 2266 | 23261 | 203 | 2400 | 0 | 0 |
| 28 | 84 | 17.7 | 25.3 | 1.0 | 2027 | 25287 | 113 | 1800 | 0 | 0 |
| 29 | 97 | 20.0 | 28.7 | 1.0 | 2045 | 27333 | 259 | 900 | 0 | 0 |
| 30 | 99 | 20.7 | 27.7 | 0.7 | 2780 | 30112 | 197 | 300 | 0 | 0 |
| 31 | 97 | 25.7 | 36.3 | 1.3 | 3358 | 33471 | 269 | 0 | 0 | 0 |
| 32 | 97 | 25.0 | 34.7 | 1.3 | 3734 | 37205 | 420 | 0 | 0 | 0 |
| 33 | 96 | 20.3 | 22.7 | 0.0 | 4287 | 41492 | 437 | 0 | 0 | 0 |
| 34 | 109 | 21.3 | 27.0 | 0.0 | 4914 | 46406 | 351 | 0 | 0 | 0 |
| 35 | 38 | 7.7 | 14.7 | 0.7 | 6860 | 53266 | 873 | 0 | 0 | 0 |

Max level reached: pike at wave [16, 17, 17] (3/3 runs), sword at wave [15, 15, 15] (3/3 runs)

### skill (3 runs)

| wave | time | hits | dmg | died | earned | total | purse after shop | tree open | lv earned | lv to earn |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 10 | 3.7 | 4.7 | 0.7 | 141 | 141 | 68 | 573 | 0 | 0 |
| 2 | 26 | 8.0 | 9.0 | 2.0 | 139 | 280 | 40 | 1493 | 0 | 0 |
| 3 | 28 | 7.3 | 9.0 | 2.0 | 168 | 448 | 31 | 1777 | 0 | 0 |
| 4 | 26 | 7.7 | 11.0 | 1.7 | 184 | 632 | 32 | 1870 | 0 | 0 |
| 5 | 48 | 15.3 | 28.0 | 4.3 | 743 | 1374 | 91 | 2270 | 0 | 3200 |
| 6 | 80 | 15.0 | 32.0 | 5.0 | 262 | 1637 | 141 | 2270 | 217 | 2883 |
| 7 | 78 | 30.3 | 46.7 | 8.3 | 468 | 2105 | 101 | 2270 | 183 | 2483 |
| 8 | 70 | 23.7 | 45.0 | 7.0 | 361 | 2465 | 94 | 2543 | 217 | 3200 |
| 9 | 49 | 22.0 | 45.0 | 7.3 | 593 | 3058 | 47 | 3123 | 217 | 3733 |
| 10 | 106 | 24.3 | 44.0 | 7.7 | 901 | 3959 | 124 | 2997 | 217 | 3167 |
| 11 | 37 | 15.0 | 26.7 | 4.3 | 823 | 4782 | 86 | 3300 | 217 | 2550 |
| 12 | 63 | 21.7 | 40.3 | 6.3 | 551 | 5333 | 53 | 3660 | 867 | 1900 |
| 13 | 83 | 29.7 | 47.0 | 7.3 | 594 | 5927 | 148 | 3443 | 867 | 1900 |
| 14 | 57 | 21.3 | 41.3 | 6.0 | 595 | 6522 | 179 | 3350 | 433 | 1900 |
| 15 | 123 | 70.0 | 115.7 | 18.3 | 981 | 7503 | 170 | 3310 | 1167 | 633 |
| 16 | 77 | 29.7 | 47.7 | 6.7 | 966 | 8469 | 203 | 3570 | 1267 | 0 |
| 17 | 63 | 27.0 | 51.3 | 6.7 | 936 | 9406 | 252 | 3737 | 633 | 0 |
| 18 | 70 | 27.7 | 51.7 | 6.3 | 1142 | 10548 | 182 | 3337 | 0 | 0 |
| 19 | 102 | 36.0 | 70.3 | 9.3 | 972 | 11520 | 104 | 3487 | 0 | 0 |
| 20 | 87 | 28.7 | 47.7 | 6.3 | 74 | 11594 | 106 | 3487 | 0 | 0 |
| 21 | 125 | 52.7 | 94.0 | 12.3 | 1230 | 12824 | 125 | 3087 | 0 | 0 |
| 22 | 127 | 51.7 | 83.0 | 9.3 | 1371 | 14195 | 127 | 5480 | 0 | 0 |
| 23 | 104 | 34.3 | 63.3 | 7.0 | 1475 | 15670 | 128 | 8333 | 0 | 0 |
| 24 | 119 | 45.7 | 80.3 | 9.0 | 1528 | 17198 | 111 | 8067 | 0 | 0 |
| 25 | 109 | 31.3 | 51.0 | 4.7 | 2222 | 19420 | 92 | 4600 | 0 | 0 |
| 26 | 107 | 38.0 | 56.0 | 5.7 | 2505 | 21925 | 106 | 3000 | 0 | 0 |
| 27 | 119 | 51.3 | 81.7 | 9.0 | 2006 | 23931 | 54 | 2100 | 0 | 0 |
| 28 | 124 | 54.0 | 81.3 | 7.3 | 1914 | 25845 | 77 | 1800 | 0 | 0 |
| 29 | 123 | 49.3 | 73.3 | 5.7 | 2371 | 28217 | 174 | 1200 | 0 | 0 |
| 30 | 138 | 59.0 | 91.7 | 6.3 | 2906 | 31123 | 323 | 300 | 0 | 0 |
| 31 | 128 | 64.7 | 104.0 | 7.0 | 3454 | 34577 | 209 | 0 | 0 | 0 |
| 32 | 111 | 50.3 | 78.0 | 4.3 | 3707 | 38285 | 316 | 0 | 0 | 0 |
| 33 | 149 | 57.0 | 93.0 | 5.3 | 4465 | 42750 | 474 | 0 | 0 | 0 |
| 34 | 138 | 59.3 | 92.7 | 6.0 | 4427 | 47177 | 568 | 0 | 0 | 0 |
| 35 | 90 | 51.7 | 106.0 | 7.3 | 7962 | 55139 | 676 | 0 | 0 | 0 |

Max level reached: pike at wave [17, 18, 18] (3/3 runs), sword at wave [15, 16, 17] (3/3 runs)


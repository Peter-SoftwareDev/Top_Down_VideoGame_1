#!/usr/bin/env python3
"""Turn the playtest bot's ECON lines into a markdown report.

    python3 tools/playtest/econ_report.py TITLE OUT.md mash_0.txt skill_0.txt ...

Each input file is the bot's output for one run (ECON=1, see bot.gd). The file name's first
part ("mash" or "skill") names the bot. Writes a table per run, then averages per bot.
"""
import json
import os
import sys
from collections import defaultdict

COLS = ["run", "wave", "time", "hits", "dmg", "earned", "total", "spent", "purse",
        "tree_open", "masteries", "lv_open", "lv_left", "armour_open", "would_die",
        "weapon", "bought", "maxed", "forced"]


def read(path):
    rows = []
    timeouts = set()
    for line in open(path):
        line = line.rstrip("\n")
        if line.startswith("BOT run") and "TIMED OUT" in line:
            timeouts.add(int(line.split("wave ")[1].split(":")[0]))
        if not line.startswith("ECON|"):
            continue
        parts = line.split("|")[1:]
        row = dict(zip(COLS, parts))
        for k in COLS[:15]:
            row[k] = int(float(row[k]))
        row["maxed"] = json.loads(row["maxed"]) if row["maxed"] else {}
        row["forced"] = int(row.get("forced", 0) or 0)
        row["timeout"] = row["wave"] in timeouts
        rows.append(row)
    return rows


def main():
    title, out, files = sys.argv[1], sys.argv[2], sys.argv[3:]
    lines = [f"# {title}", ""]
    lines += [
        "Made by `tools/playtest/bot.gd` with `ECON=1` (one run straight through waves 1-25, shopping",
        "at every break) and `tools/playtest/econ_report.py`. Columns:",
        "",
        "- **time**: seconds to clear the wave (150 = timed out). **hits / dmg**: hits taken and",
        "  damage that got through armour.",
        "- **earned**: coin that wave (kills, crowd rewards, interest). **total**: earned so far.",
        "  **spent**: on the break after it. **purse**: left after shopping.",
        "- **open**: what was still worth buying at the end of the break, at current prices: tree",
        "  nodes open now (+ repeatable masteries open), weapon levels earned but not bought, weapon",
        "  levels still to earn, armour upgrades on the racks. **open = 0 with coin in the purse** is",
        "  the \"ran out of things to buy\" signal.",
        "- **boss forced**: the bot couldn't finish the boss in 150 s, so he was killed for it (his",
        "  bounty paid) and the run went on as after a win.",
        "- **died**: times a player with real hearts (healed only by the bandages the bot buys) would",
        "  have died that wave. The bot itself has a big health pool and plays on.",
        "",
        "The shopping order (a fair player's): bandages when down two hearts; a weapon level as soon",
        "as it's earned; the Gaolwarden's sword, then the pike; the cheapest open tree node; then",
        "armour upgrades. It fights with whichever melee weapon is furthest from its next level.",
        "",
    ]
    per_bot = defaultdict(list)
    for f in files:
        rows = read(f)
        if not rows:
            continue
        bot = os.path.basename(f).split("_")[0]
        per_bot[bot].append(rows)
        lines.append(f"## {bot}, run {rows[0]['run']}")
        lines.append("")
        lines.append("| wave | time | hits | dmg | died | earned | total | spent | purse | tree open (+mast.) | lv earned | lv to earn | armour | bought |")
        lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
        for r in rows:
            t = f"{r['time']}{' (timeout)' if r['timeout'] else ''}{', boss forced' if r['forced'] else ''}"
            lines.append(f"| {r['wave']} | {t} | {r['hits']} | {r['dmg']} | {r['would_die']} | {r['earned']} | {r['total']} | {r['spent']} | {r['purse']} | "
                         f"{r['tree_open']} (+{r['masteries']}) | {r['lv_open']} | {r['lv_left']} | {r['armour_open']} | {r['bought'].replace(',', ', ')} |")
        maxed = rows[-1]["maxed"]
        lines.append("")
        lines.append("Weapons at max level: " + (", ".join(f"{w} at wave {v}" for w, v in maxed.items()) if maxed else "none"))
        lines.append("")
    lines.append("## Averages per wave")
    lines.append("")
    for bot, runs in per_bot.items():
        lines.append(f"### {bot} ({len(runs)} runs)")
        lines.append("")
        lines.append("| wave | time | hits | dmg | died | earned | total | purse after shop | tree open | lv earned | lv to earn |")
        lines.append("|---|---|---|---|---|---|---|---|---|---|---|")
        waves = sorted({r["wave"] for rows in runs for r in rows})
        for w in waves:
            rs = [r for rows in runs for r in rows if r["wave"] == w]
            def avg(k):
                return sum(r[k] for r in rs) / len(rs)
            lines.append(f"| {w} | {avg('time'):.0f} | {avg('hits'):.1f} | {avg('dmg'):.1f} | {avg('would_die'):.1f} | {avg('earned'):.0f} | {avg('total'):.0f} | {avg('purse'):.0f} | {avg('tree_open'):.0f} | {avg('lv_open'):.0f} | {avg('lv_left'):.0f} |")
        lines.append("")
        maxes = defaultdict(list)
        for rows in runs:
            for wpn, wv in rows[-1]["maxed"].items():
                maxes[wpn].append(wv)
        lines.append("Max level reached: " + (", ".join(f"{w} at wave {sorted(v)} ({len(v)}/{len(runs)} runs)" for w, v in maxes.items()) if maxes else "no weapon"))
        lines.append("")
    open(out, "w").write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()

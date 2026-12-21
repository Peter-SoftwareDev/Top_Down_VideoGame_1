#!/usr/bin/env python3
"""Compare two sets of ECON runs (tools/playtest/bot.gd) floor by floor.

    python3 tools/playtest/econ_compare.py BEFORE_DIR AFTER_DIR [OUT.md]

Each directory holds the bot's output files, one per run, named mash_*.txt or skill_*.txt.
Prints (and writes, if OUT is given) a markdown table per bot: per floor (five waves), the
average time to clear a wave, hits taken a wave, coin earned on the floor, and what was still
worth buying at the floor's last break; plus whether the shop ever ran dry.
"""
import glob
import os
import sys
from collections import defaultdict

sys.path.insert(0, os.path.dirname(__file__))
from econ_report import read  # noqa: E402


def floors(rows_by_run):
    """{floor: dict of averages} over runs. Floor 1 is waves 1-5, and so on."""
    out = {}
    for f in range(1, 8):
        lo, hi = (f - 1) * 5 + 1, f * 5
        runs = [[r for r in rows if lo <= r["wave"] <= hi] for rows in rows_by_run]
        runs = [r for r in runs if r]
        if not runs:
            continue
        waves = [r for rs in runs for r in rs]
        last = [rs[-1] for rs in runs]
        out[f] = {
            "waves": f"{lo}-{hi}",
            "time": sum(r["time"] for r in waves) / len(waves),
            "hits": sum(r["hits"] for r in waves) / len(waves),
            "dmg": sum(r["dmg"] for r in waves) / len(waves),
            "died": sum(r["would_die"] for r in waves) / len(runs),
            "earned": sum(sum(r["earned"] for r in rs) for rs in runs) / len(runs),
            "open": sum(r["tree_open"] + r["lv_open"] + r["armour_open"] for r in last) / len(last),
            "lv_to_earn": sum(r["lv_left"] for r in last) / len(last),
            "masteries": sum(r["masteries"] for r in last) / len(last),
            "purse": sum(r["purse"] for r in last) / len(last),
            "timeouts": sum(1 for r in waves if r["timeout"]),
            "forced": sum(r["forced"] for r in waves),
            "dry": sum(1 for r in waves if r["tree_open"] + r["lv_open"] + r["armour_open"] == 0 and r["masteries"] == 0),
            "dry_but_mastery": sum(1 for r in waves if r["tree_open"] + r["lv_open"] + r["armour_open"] == 0 and r["masteries"] > 0),
        }
    return out


def load(d):
    by_bot = defaultdict(list)
    for f in sorted(glob.glob(os.path.join(d, "*.txt"))):
        rows = read(f)
        if rows:
            by_bot[os.path.basename(f).split("_")[0]].append(rows)
    return by_bot


def maxed(rows_by_run):
    m = defaultdict(list)
    for rows in rows_by_run:
        for w, v in rows[-1]["maxed"].items():
            m[w].append(v)
    return ", ".join(f"{w} {sorted(v)}" for w, v in sorted(m.items())) or "none"


def main():
    before, after = load(sys.argv[1]), load(sys.argv[2])
    lines = []
    for bot in sorted(set(before) | set(after)):
        b, a = floors(before.get(bot, [])), floors(after.get(bot, []))
        lines.append(f"### {bot} ({len(before.get(bot, []))} runs before, {len(after.get(bot, []))} after)")
        lines.append("")
        lines.append("| floor (waves) | s / wave | hits / wave | dmg / wave | would-die / floor | coin earned on floor | still spendable at its end (+masteries) | purse left | ran dry (waves) | timeouts (forced bosses) |")
        lines.append("|---|---|---|---|---|---|---|---|---|---|")
        for f in sorted(set(b) | set(a)):
            def cell(k, fmt="{:.0f}"):
                x = fmt.format(b[f][k]) if f in b else "-"
                y = fmt.format(a[f][k]) if f in a else "-"
                return f"{x} → {y}"
            def opn(d):
                return f"{d['open']:.0f} (+{d['masteries']:.0f})" if d else "-"
            dry = f"{b[f]['dry'] if f in b else '-'} → {a[f]['dry'] if f in a else '-'}"
            to = f"{(str(b[f]['timeouts']) + ' (' + str(b[f]['forced']) + ')') if f in b else '-'} → {(str(a[f]['timeouts']) + ' (' + str(a[f]['forced']) + ')') if f in a else '-'}"
            waves = (a.get(f) or b.get(f))["waves"]
            lines.append(f"| {f} ({waves}) | {cell('time')} | {cell('hits', '{:.1f}')} | {cell('dmg', '{:.1f}')} | {cell('died', '{:.1f}')} | {cell('earned')} | "
                         f"{opn(b.get(f))} → {opn(a.get(f))} | {cell('purse')} | {dry} | {to} |")
        lines.append("")
        lines.append(f"Weapons at max level (wave per run): before {maxed(before.get(bot, []))}; after {maxed(after.get(bot, []))}")
        lines.append("")
    text = "\n".join(lines)
    print(text)
    if len(sys.argv) > 3:
        open(sys.argv[3], "w").write(text + "\n")


if __name__ == "__main__":
    main()

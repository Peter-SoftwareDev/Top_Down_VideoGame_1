"""Build the recorded (foley) sound effects from CC0 sound packs.

Most of the game's sounds are synthesized by sfx.py and footsteps.py. The ones listed in
RECIPES below are made from real recordings instead: each variation is one recording (or a
couple layered, e.g. a crate splitting and then its boards clattering down), trimmed of
silence, resampled to the game's rate and matched in loudness to the synthesized sound it
replaces, so the mix doesn't change. The files keep the same names, so nothing else changes.

Every recording comes from a pack on OpenGameArt whose page says CC0 (public domain). The
packs are not kept in the repo: `fetch` downloads them. Each written file's sources are
listed in assets/audio/CREDITS.md.

Needs numpy, scipy, ffmpeg (to decode) and 7z (to unpack some packs).
Run:  python3 tools/audio/foley.py fetch PACKS_DIR              (download and unpack the packs)
      python3 tools/audio/foley.py build PACKS_DIR [names...]   (write the sounds, and CREDITS.md)
      python3 tools/audio/foley.py list                         (which sounds are recorded)
To go back to the synthesized version of a sound: python3 tools/audio/sfx.py --synth <name>
(or footsteps.py --synth).
"""
import os, sys, wave, subprocess, zipfile, urllib.request
import numpy as np
from scipy.signal import resample_poly

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sfx  # noqa: E402  (its filters, normalize and registered loudness levels)

ROOT = sfx.ROOT
SR = sfx.SR
OGA = "https://opengameart.org"

# key: (title, author, page, files on the page). Every page was checked to say CC0.
PACKS = {
    "kenney_rpg": ("RPG Audio (50 RPG sound effects)", "Kenney", "/content/50-rpg-sound-effects",
                   ["RPGsounds_Kenney.zip"]),
    "starninjas_sword": ("20 Sword Sound Effects (Attacks and Clashes)", "StarNinjas",
                         "/content/20-sword-sound-effects-attacks-and-clashes",
                         ["sword_-_starninjas_1.zip", "sword_clash_-_starninjas_0.zip"]),
    "starninjas_impact": ("10 Impact/Shield Blocks", "StarNinjas", "/content/10-impactshield-blocks",
                          ["impact_-_starninjas.zip"]),
    "indep_hits": ("37 hits/punches", "Independent.nu", "/content/37-hitspunches",
                   ["independent_nu_ljudbank-hits_and_punches.7z"]),
    "indep_wood": ("35 wooden cracks/hits/destructions", "Independent.nu",
                   "/content/35-wooden-crackshitsdestructions",
                   ["independent_nu_ljudbank-wood_crack_hit_destruction.7z"]),
    "rd_breaking": ("75 CC0 breaking / falling / hit sfx", "rubberduck",
                    "/content/75-cc0-breaking-falling-hit-sfx", ["sfx_breaking_and_falling.zip"]),
    "rd_metalwood": ("100 CC0 metal and wood SFX", "rubberduck", "/content/100-cc0-metal-and-wood-sfx",
                     ["100-CC0-wood-metal-SFX.zip"]),
    "rd_100": ("100 CC0 SFX", "rubberduck", "/content/100-cc0-sfx", ["100-CC0-SFX_0.zip"]),
    "rd_100b": ("100 CC0 SFX #2", "rubberduck", "/content/100-cc0-sfx-2", ["sfx_100_v2.zip"]),
    "rd_rpg": ("80 CC0 RPG SFX", "rubberduck", "/content/80-cc0-rpg-sfx", ["80-CC0-RPG-SFX_0.zip"]),
    "swishes": ("Swishes Sound Pack", "artisticdude", "/content/swishes-sound-pack", ["swishes.zip"]),
    "qb_impact": ("Impact", "qubodup", "/content/impact", ["qubodupImpact.7z"]),
    "qb_punch": ("Punch", "qubodup", "/content/punch", ["qubodupPunch.7z"]),
    "metal_impact": ("Metal Impact Sounds", "BMacZero", "/content/metal-impact-sounds",
                     ["clink1_0.wav", "clink2.wav", "clink3.wav"]),
    "iron_door": ("Iron Door", "themightyglider", "/content/iron-door", ["iron_door_0.ogg"]),
    "fantozzi": ("Fantozzi's Footsteps (Grass/Sand & Stone)", "Fantozzi",
                 "/content/fantozzis-footsteps-grasssand-stone", ["Fantozzi-footsteps.7z"]),
}

def L(pack, path, gain=0.0, delay=0.0, rate=1.0):
    """One layer: a recording (path inside the pack), its gain in dB, when it starts after the
    first layer's onset (s), and a playback-rate change (0.8 = slower and lower)."""
    return dict(pack=pack, path=path, gain=gain, delay=delay, rate=rate)

def V(*layers, max_len=1.0, gate=-30.0, lp=None):
    """One variation: its layers, the longest it may last (s; it fades out there), where the
    onset is found (dB below the peak; higher for recordings with a noisy lead-in), and an
    optional low-pass (Hz) to take out a recording's hiss or whine."""
    return dict(layers=layers, max_len=max_len, gate=gate, lp=lp)

SW = "x/swishes/swish-%d.wav"
HIT = "x/hits/hit%02d.mp3.flac"
KEN = "x/OGG/%s.ogg"
CLASH = "x/sword_clash.%d.ogg"
STEP = "x/sfx100v2_footstep_%s.ogg"
FZ = "x/Fantozzi-footsteps/flac/Fantozzi-%s.flac"

# name: (folder, variations). Folder "sfx" is matched to sfx.py's level for that sound;
# "steps" to the synthesized footsteps (STEP_LEVEL).
RECIPES = {
    # --- Combat ---
    "swing": ("sfx", [V(L("swishes", SW % k, rate=0.85), max_len=0.25) for k in (1, 3, 7, 8, 9)]),
    # A maul or axe moves slower and pushes more air: two swishes slowed down, overlapping.
    "swing_heavy": ("sfx", [V(L("swishes", SW % a, rate=r), L("swishes", SW % b, -3, 0.07, r * 0.9), max_len=0.5)
                            for a, b, r in ((4, 7, 0.58), (5, 8, 0.55), (6, 3, 0.6))]),
    "thrust": ("sfx", [V(L("swishes", SW % k), max_len=0.18) for k in (10, 12, 13)]),
    "hit_flesh": ("sfx", [
        V(L("qb_impact", "x/qubodupImpact/qubodupImpactMeat01.flac"), max_len=0.35),
        V(L("qb_impact", "x/qubodupImpact/qubodupImpactMeat02.flac"), max_len=0.35),
        V(L("indep_hits", HIT % 10), L("kenney_rpg", KEN % "chop", -6), max_len=0.35),
        V(L("indep_hits", HIT % 26), L("kenney_rpg", KEN % "chop", -6, rate=0.9), max_len=0.35),
        V(L("indep_hits", HIT % 30), L("kenney_rpg", KEN % "chop", -7, rate=1.1), max_len=0.35),
    ]),
    "hit_blunt": ("sfx", [V(L("qb_punch", "x/qubodupPunch/qubodupPunch%02d.flac" % k), max_len=0.4)
                          for k in (1, 2, 3, 4)]),
    "kick": ("sfx", [
        V(L("qb_punch", "x/qubodupPunch/qubodupPunch05.flac"), max_len=0.25),
        V(L("indep_hits", HIT % 13), max_len=0.25),
        V(L("indep_hits", HIT % 22), max_len=0.25),
    ]),
    "body_fall": ("sfx", [
        V(L("rd_breaking", "x/bfh1_hit_02.ogg"), max_len=0.5),
        V(L("kenney_rpg", KEN % "dropLeather"), L("rd_breaking", "x/bfh1_wood_hit_02.ogg", -3), max_len=0.5),
        V(L("kenney_rpg", KEN % "dropLeather", rate=0.85), L("rd_metalwood", "x/wood_hit_07.ogg", -4, 0.02),
          max_len=0.5),
    ]),
    "parry": ("sfx", [V(L("starninjas_sword", CLASH % k), max_len=1.0, gate=-15) for k in (1, 10, 9)]),
    "clang": ("sfx", [V(L("metal_impact", f), max_len=0.6) for f in ("clink1_0.wav", "clink2.wav", "clink3.wav")]),
    "shield_block": ("sfx", [V(L("starninjas_impact", "x/impact.%d.ogg" % k), max_len=0.4, gate=-18)
                             for k in (4, 5, 8)]),
    # --- Breakables ---
    "crate_hit": ("sfx", [V(L("rd_metalwood", "x/wood_hit_%02d.ogg" % k), max_len=0.3) for k in (3, 8, 9)]),
    "crate_break": ("sfx", [
        V(L("rd_metalwood", "x/wood_breaking_01.ogg"), L("rd_metalwood", "x/wood_falling_03.ogg", -5, 0.15), max_len=0.8),
        V(L("rd_metalwood", "x/wood_breaking_02.ogg"), L("rd_metalwood", "x/wood_falling_04.ogg", -5, 0.12), max_len=0.8),
        V(L("rd_breaking", "x/bfh1_wood_breaking_03.ogg"), L("rd_metalwood", "x/wood_falling_02.ogg", -5, 0.14),
          max_len=0.8),
    ]),
    "jar_smash": ("sfx", [
        V(L("rd_breaking", "x/bfh1_breaking_02.ogg"), max_len=0.6),
        V(L("rd_breaking", "x/bfh1_breaking_03.ogg"), max_len=0.6),
        V(L("rd_100", "x/dishes_02.ogg"), max_len=0.6),
    ]),
    "plank_break": ("sfx", [V(L("indep_wood", "x/wood_impact/crack%02d.mp3.flac" % k), max_len=1.0)
                            for k in (7, 9, 10)]),
    "chain_rattle": ("sfx", [V(L("rd_rpg", "x/chain_%02d.ogg" % k), max_len=0.95, lp=8500) for k in (1, 2, 3)]),
    "cell_doors": ("sfx", [
        V(L("iron_door", "iron_door_0.ogg", -2), L("rd_metalwood", "x/metal_slam_01.ogg", 0, 0.75), max_len=1.6),
        V(L("rd_metalwood", "x/metal_open_01.ogg"), L("rd_metalwood", "x/metal_close_01.ogg", 0, 0.8), max_len=1.6),
    ]),
    # --- Footsteps ---
    "stone": ("steps", [V(L("fantozzi", FZ % k), max_len=0.22) for k in ("StoneL1", "StoneL2", "StoneR1", "StoneR3")]),
    "wood": ("steps", [V(L("rd_100b", STEP % ("wood_%02d" % k)), max_len=0.3) for k in (1, 2, 3, 4)]),
    "water": ("steps", [V(L("rd_100b", STEP % f, rate=r), max_len=0.4)
                        for f, r in (("wet_01", 1.0), ("wet_02", 1.0), ("wet_03", 1.0), ("wet_02", 0.88))]),
}

STEPS_SR = 22050
# The synthesized footsteps' loudness (loudest 50 ms, dB) and peak ceiling.
STEP_LEVEL = {"stone": -14.1, "wood": -13.6, "water": -12.6}
STEP_PEAK = 0.9

def recorded():
    """Names of the sounds built here (sfx.py and footsteps.py skip them unless asked)."""
    return {n for n, (folder, _) in RECIPES.items() if folder == "sfx"}, \
           {n for n, (folder, _) in RECIPES.items() if folder == "steps"}

# ---------------------------------------------------------------------------------

def decode(path, rate=1.0):
    """Any audio file -> mono float at SR (played `rate` times faster, which also shifts pitch)."""
    sr_in = int(round(SR / rate))
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(sr_in),
                        "-f", "f32le", "-"], capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.float32).astype(float)

def envelope(x, win=0.005):
    w = max(1, int(SR * win))
    return np.sqrt(np.convolve(x * x, np.ones(w) / w, mode="same"))

def onset(x, gate_db):
    e = envelope(x)
    idx = np.nonzero(e > e.max() * 10 ** (gate_db / 20))[0]
    return max(0, (idx[0] if len(idx) else 0) - int(SR * 0.004))

def tail_end(x, floor_db=-50.0):
    e = envelope(x, 0.01)
    idx = np.nonzero(e > e.max() * 10 ** (floor_db / 20))[0]
    return (idx[-1] if len(idx) else len(x)) + int(SR * 0.01)

def render(var, packs_dir):
    out = np.zeros(int(SR * (var["max_len"] + 2.0)))
    for layer in var["layers"]:
        x = decode(os.path.join(packs_dir, layer["pack"], layer["path"]), layer["rate"])
        x = sfx.hp(x, 25)
        x = x[onset(x, var["gate"]):]
        x = x / (np.max(np.abs(x)) + 1e-9) * 10 ** (layer["gain"] / 20)   # layers mixed by peak
        s = int(SR * layer["delay"])
        n = min(len(x), len(out) - s)
        out[s:s + n] += x[:n]
    if var["lp"]:
        out = sfx.lp(out, var["lp"], 4)
    end = min(tail_end(out), int(SR * var["max_len"]))
    x = out[:max(end, int(SR * 0.05))].copy()
    fade = min(len(x) // 3, int(SR * 0.04))
    x[-fade:] *= np.linspace(1, 0, fade) ** 2
    x[:int(SR * 0.002)] *= np.linspace(0, 1, int(SR * 0.002))
    return x

def loudness(x):
    w = int(SR * 0.05)
    c = np.convolve(x * x, np.ones(w) / w, mode="valid") if len(x) > w else x * x
    return 20 * np.log10(np.sqrt(np.max(c)) + 1e-9)

def write_wav(path, x, sr):
    data = np.clip(x * 32767, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())

def build(packs_dir, only):
    credits = {}
    for name, (folder, variations) in RECIPES.items():
        if only and name not in only:
            continue
        if folder == "sfx":
            count, level = sfx.S[name][1], sfx.S[name][2]
            assert len(variations) == count, f"{name}: sfx.py has {count} variations, recipe {len(variations)}"
        else:
            level = STEP_LEVEL[name]
        for i, var in enumerate(variations):
            x = render(var, packs_dir)
            y = sfx.normalize(x, level)            # same loudness rule as the synthesized sounds
            if folder == "steps":
                y *= min(1.0, STEP_PEAK / (np.max(np.abs(y)) + 1e-9))
            report = f"loud {loudness(y):6.1f} dB  peak {20 * np.log10(np.max(np.abs(y)) + 1e-9):5.1f} dBFS"
            sr = SR
            if folder == "steps":
                y = resample_poly(y, 441, 640)       # 32000 -> 22050, like footsteps.py
                sr = STEPS_SR
            path = os.path.join(ROOT, "assets", "audio", folder, f"{name}_{i}.wav")
            write_wav(path, y, sr)
            credits[f"{folder}/{name}_{i}.wav"] = var["layers"]
            print(f"{folder}/{name}_{i}.wav  {len(y) / sr:.2f}s  {report}")
    write_credits(credits)

def write_credits(new):
    """Rewrite assets/audio/CREDITS.md, keeping entries for files not rebuilt this run."""
    path = os.path.join(ROOT, "assets", "audio", "CREDITS.md")
    rows = {}
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            if line.startswith("| `"):
                rows[line.split("`")[1]] = line.rstrip("\n")
    for f, layers in new.items():
        src = "<br>".join(
            f"{PACKS[l['pack']][1]}, *{PACKS[l['pack']][0]}*: `{os.path.basename(l['path'])}`"
            + (f" (rate {l['rate']:g})" if l["rate"] != 1 else "")
            + (f" + {l['delay']:g} s" if l["delay"] else "")
            for l in layers)
        rows[f] = f"| `{f}` | {src} | CC0 |"
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("# Audio credits\n\n"
                 "Everything under `assets/audio/` is made for this game by the scripts in `tools/audio/`"
                 " (synthesized), except the files below, which are built by `tools/audio/foley.py` from"
                 " recordings released under **CC0 1.0** (public domain dedication,"
                 " https://creativecommons.org/publicdomain/zero/1.0/). CC0 needs no attribution;"
                 " we list the sources anyway, with thanks.\n\n"
                 "## Packs\n\n| Pack | Author | Source | Licence |\n|---|---|---|---|\n")
        used = sorted({l["pack"] for f in RECIPES.values() for v in f[1] for l in v["layers"]})
        for k in used:
            title, author, page, _ = PACKS[k]
            fh.write(f"| {title} | {author} | {OGA}{page} | CC0 |\n")
        fh.write("\n## Files\n\nEach file is trimmed, resampled and loudness-matched; layered sources are"
                 " mixed (\"+ 0.15 s\" = starts 0.15 s after the first).\n\n"
                 "| File | Recorded from | Licence |\n|---|---|---|\n")
        for f in sorted(rows):
            fh.write(rows[f] + "\n")

def fetch(packs_dir):
    """Download each pack into PACKS_DIR/<key>/ and unpack archives into PACKS_DIR/<key>/x/."""
    for key, (_, _, _, files) in PACKS.items():
        d = os.path.join(packs_dir, key)
        os.makedirs(d, exist_ok=True)
        for f in files:
            dest = os.path.join(d, f)
            if not os.path.exists(dest):
                print("download", f)
                urllib.request.urlretrieve(f"{OGA}/sites/default/files/{f}", dest)
            x = os.path.join(d, "x")
            if f.endswith(".zip"):
                with zipfile.ZipFile(dest) as z:
                    z.extractall(x)
            elif f.endswith(".7z"):
                subprocess.run(["7z", "x", "-y", "-o" + x, dest], check=True, capture_output=True)

if __name__ == "__main__":
    args = sys.argv[1:]
    if not args or args[0] not in ("fetch", "build", "list") or (args[0] != "list" and len(args) < 2):
        sys.exit(__doc__)
    if args[0] == "list":
        a, b = recorded()
        print("sfx:", " ".join(sorted(a)))
        print("steps:", " ".join(sorted(b)))
    elif args[0] == "fetch":
        fetch(args[1])
    else:
        build(args[1], set(args[2:]))

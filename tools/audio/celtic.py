"""Synthesize "The High Road": a Celtic soundtrack for the wave fights (Scottish / Irish epic).

The same four layers as the dungeon soundtrack (music.py), so the game mixes it the same way
(scripts/Music.gd); pick it in the pause menu. B minor, 6/8 jig time (an eighth = 228 BPM),
16 bars, 25.3 s.

  drone  "the air": a soft bagpipe drone on B and F#, a Celtic harp rippling the chords, low
         strings                                                      (always)
  drums  the bodhran in 6/8 (bass strokes and light tipper strokes, triplet rolls into each
         phrase), an occasional kick drum and a big drum on the phrase starts  (a wave is on)
  pulse  upright bass on the dotted beats, a strummed bouzouki in eighths  (they're closing in)
  lead   tin whistle and violin together: the whistle has the tune for eight bars with the fiddle
         an octave below; then the fiddle sings and the whistle soars above; a choir underneath
                                                                      (the thick of it)
At the peak of a fight all four play: the full band.

The tin whistle is modelled as a nearly pure tone with a little second and third harmonic,
breath noise, a "chiff" at each tongued note, quick finger changes between notes, and the
traditional ornaments: cuts (a flick to a higher note) and rolls on long notes.

  python3 tools/audio/celtic.py
Writes assets/audio/music/celtic_<layer>.ogg.
"""
import os, sys
import numpy as np

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
import music
import boss_music as B
from sfx import SR, N, tt, env, lp, hp, bp, modes, resonators, ks_pluck, thump, white
from music import hz, saw, write_ogg
from boss_music import Track, put, hall, bowed, harp, choir

T = Track(228, 16, per_bar=6)    # a "beat" here is an eighth note
CHORDS = ["Bm", "Bm", "G", "G", "D", "D", "A", "A", "Bm", "G", "D", "A", "G", "A", "Bm", "Bm"]
TRI = {"Bm": (59, 62, 66), "G": (55, 59, 62), "D": (57, 62, 66), "A": (57, 61, 64), "Em": (55, 59, 64)}
ROOT = {"Bm": 35, "G": 31, "D": 38, "A": 33, "Em": 40}

# The tune: (eighth, length in eighths, MIDI).
TUNE_A = [(0, 2, 78), (2, 1, 81), (3, 2, 83), (5, 1, 81),
          (6, 1, 78), (7, 1, 76), (8, 1, 74), (9, 3, 78),
          (12, 2, 79), (14, 1, 78), (15, 2, 76), (17, 1, 74),
          (18, 1, 76), (19, 1, 78), (20, 1, 79), (21, 3, 83),
          (24, 2, 81), (26, 1, 78), (27, 2, 74), (29, 1, 78),
          (30, 1, 81), (31, 1, 83), (32, 1, 85), (33, 3, 86),
          (36, 2, 85), (38, 1, 83), (39, 2, 81), (41, 1, 78),
          (42, 3, 76), (45, 3, 73)]
FIDDLE_B = [(48, 3, 71), (51, 3, 74), (54, 4, 79), (58, 1, 78), (59, 1, 76),
            (60, 3, 78), (63, 3, 74), (66, 4, 76), (70, 2, 73),
            (72, 3, 79), (75, 3, 83), (78, 4, 81), (82, 1, 79), (83, 1, 78),
            (84, 6, 78), (90, 3, 74), (93, 3, 73)]
DESCANT_B = [(48, 6, 86), (54, 6, 83), (60, 6, 81), (66, 6, 85), (72, 6, 83), (78, 6, 85), (84, 6, 86), (90, 6, 85)]


# --- Instruments ----------------------------------------------------------------------------------
def whistle(rng, notes, total, level=1.0, ornament=True):
    """A tin whistle phrase. notes: (eighth, length, MIDI, loudness). Long notes get a roll,
    some notes a cut; each note is tongued (a chiff) unless it follows straight on."""
    n = N(total)
    f0 = np.zeros(n)
    amp = np.zeros(n)
    chiff = np.zeros(n)
    e8 = T.beat
    for i, (b, length, m, vel) in enumerate(sorted(notes)):
        s, e = N(b * e8), min(N((b + length) * e8), n)
        if e <= s:
            continue
        f = hz(m)
        seg = np.full(e - s, f)
        L = e - s
        dur = L / SR
        # Ornaments: a cut (a flick up to the note above) on some note starts; a roll on long notes.
        if ornament and dur > 0.45 and rng.random() < 0.6:
            c = N(0.035)
            seg[:c] = hz(m + 2)
            if dur > 0.7:          # roll: note, cut, note, tap below, note
                k = L // 2
                seg[k:k + N(0.03)] = hz(m + 2)
                seg[k + N(0.07):k + N(0.1)] = hz(m - 2)
        elif ornament and rng.random() < 0.2:
            seg[:N(0.03)] = hz(m + 3)
        tl = np.arange(L) / SR
        vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * tl) * np.clip((tl - 0.35) / 0.3, 0, 1)
        f0[s:e] = seg * vib
        shape = np.clip(tl / 0.02, 0, 1) * np.clip((dur - tl) / 0.05, 0, 1)
        swell = 1 + 0.12 * np.sin(np.pi * np.clip(tl / dur, 0, 1))
        amp[s:e] = np.maximum(amp[s:e], vel * shape * swell)
        ch = N(0.03)
        k_ = np.arange(min(ch, n - s)) / SR
        chiff[s:s + ch] += vel * (1 - np.exp(-k_ / 0.0015)) * np.exp(-k_ / 0.008)   # the tongue, ~1.5 ms
    f0 = np.where(f0 > 0, f0, np.maximum.accumulate(np.where(f0 > 0, f0, hz(74))))
    f0 *= 1 + 0.0012 * sfx.smooth_noise(rng, n, 3)
    ph = 2 * np.pi * np.cumsum(f0) / SR
    tone = np.sin(ph) + 0.12 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph) + 0.02 * np.sin(4 * ph)
    breath = bp(white(rng, n), 1500, 9000) * 0.05 + sfx.tv_bandpass(white(rng, n), f0, 8.0) * 0.12
    y = (tone + breath) * amp + bp(white(rng, n), 2000, 9000) * chiff * 0.25
    return hp(y, 300) * level


def bodhran(rng, bass=True, vel=1.0):
    """The goatskin frame drum: a deep bass stroke (the hand behind the skin bends its pitch)
    or a light top stroke with the tipper's tip."""
    if bass:
        n = N(0.6)
        body = thump(rng, 0.6, 120 * rng.uniform(0.96, 1.04), 78, 0.16)
        skin = bp(white(rng, n), 150, 1200) * env(n, 0.001, 0.025) * 0.5
        return (body + skin) * vel
    n = N(0.25)
    body = thump(rng, 0.25, 210 * rng.uniform(0.95, 1.05), 160, 0.05) * 0.5
    skin = bp(white(rng, n), 600, 4000) * env(n, 0.0008, 0.018) * 0.7
    return (body + skin) * vel


def kick(rng, vel=1.0):
    n = N(0.9)
    return (thump(rng, 0.9, 110, 44, 0.22) * 1.3 + bp(white(rng, n), 1500, 6000) * env(n, 0.0005, 0.004) * 0.3) * vel


def big_drum(rng, vel=1.0):
    return B.drum(rng, big=True) * vel


def bouzouki(rng, tones, down=True, vel=1.0):
    """A strum across paired steel courses (each note doubled, an octave or unison)."""
    y = np.zeros(N(1.2))
    order = tones if down else tones[::-1]
    for k, m in enumerate(order):
        for det, octv in ((1.0, 0), (1.0015, 12 if m < 60 else 0)):
            p = ks_pluck(hz(m + octv) * det, 1.2, rng, damping=0.997, bright=0.75)
            put(y, p * (0.6 if octv else 0.8), k * 0.012 + rng.uniform(0, 0.003))
    y = resonators(y, [210, 480, 1300, 2600], [4, 5, 6, 6], [0.8, 0.6, 0.4, 0.2]) * 0.4 + y * 0.6
    return hp(y, 120) * vel


def upright_bass(rng, m, dur):
    p = ks_pluck(hz(m), dur + 0.4, rng, damping=0.9975, bright=0.25)
    return lp(resonators(p, [90, 180], [3, 4], [0.6, 0.4]) * 0.5 + p, 900)


def pipes_drone(rng, n):
    """A bagpipe's drones (B and F#), softened: reedy sawtooths through a little body."""
    t = tt(n)
    y = np.zeros(n)
    for m, a in ((47, 1.0), (54, 0.6), (35, 0.5)):
        y += a * saw(hz(m) * (1 + 0.0007 * np.sin(2 * np.pi * 0.3 * t)), n, rng, 30)
    y = resonators(y, [400, 900, 1900], [3, 4, 5], [0.8, 0.6, 0.35]) * 0.6 + lp(y, 1200) * 0.4
    return y * (0.85 + 0.15 * np.sin(2 * np.pi * t / (T.loop / 2)))


# --- Layers ------------------------------------------------------------------------------------------
def layer_drone(rng):
    n = N(T.loop + 2.0)
    bed = pipes_drone(rng, n) * 0.35
    out = T.buf()
    # Crossfade the sustained drone over the loop point (it carries straight on).
    nl, c = N(T.loop), N(1.5)
    d = bed[:nl].copy()
    f = np.linspace(0, 1, c)
    d[:c] = d[:c] * np.sqrt(f) + bed[nl:nl + c] * np.sqrt(1 - f)
    out[:nl] += d
    for bar, c_ in enumerate(CHORDS):
        tones = TRI[c_]
        arp = [tones[0], tones[1], tones[2], tones[0] + 12, tones[2], tones[1]]
        for k, m in enumerate(arp):   # the harp, in eighths
            put(out, harp(rng, m, 2.4, 0.8 if k in (0, 3) else 0.55) * 0.45, T.at(bar * 6 + k) + rng.uniform(0, 0.008))
        if bar % 2 == 0:
            put(out, B.pad(rng, [m - 12 for m in TRI[c_]], T.at(12) + 0.6, 800, 1.4) * 0.7, T.at(bar * 6))
    return T.fold(hall(out, 2.6, 0.33))


def layer_drums(rng):
    out = T.buf()
    accents = [1.0, 0.45, 0.55, 0.85, 0.45, 0.6]
    for bar in range(T.bars):
        t0 = bar * 6
        roll = bar % 4 == 3
        for k in range(6):
            if roll and k >= 3:
                continue
            put(out, bodhran(rng, bass=k in (0, 3), vel=accents[k] * rng.uniform(0.9, 1.05)), T.at(t0 + k) + rng.uniform(-0.004, 0.004))
        if roll:   # a triplet roll into the next phrase, growing
            for j in range(9):
                put(out, bodhran(rng, bass=j % 3 == 0, vel=0.45 + 0.06 * j), T.at(t0 + 3 + j / 3.0))
        if bar % 4 == 0:
            put(out, big_drum(rng, 0.9), T.at(t0))
            put(out, kick(rng, 1.0), T.at(t0))
        elif bar % 2 == 0:
            put(out, kick(rng, 0.8), T.at(t0))
        if bar in (7, 15):
            put(out, kick(rng, 0.7), T.at(t0 + 3))
    return T.fold(hall(out, 1.8, 0.2))


def layer_pulse(rng):
    out = T.buf()
    for bar, c_ in enumerate(CHORDS):
        t0 = bar * 6
        r = ROOT[c_]
        for k, iv in ((0, 0), (3, 7)):   # bass on the dotted beats: root, fifth
            put(out, upright_bass(rng, r + 12 + iv, T.at(3) * 0.95) * 0.9, T.at(t0 + k))
        voicing = [ROOT[c_] + 24, ROOT[c_] + 31] + [m for m in TRI[c_]]
        for k in range(6):   # strummed eighths: down on the beats, up between
            down = k in (0, 3)
            put(out, bouzouki(rng, voicing, down, 0.85 if down else 0.5) * 0.45, T.at(t0 + k))
    return T.fold(hall(out, 2.0, 0.25))


def layer_lead(rng):
    total = T.loop + B.TAIL
    out = T.buf()
    # Section A: the whistle has the tune, the fiddle shadows it an octave below.
    out += whistle(rng, [(b, l, m, 0.9) for b, l, m in TUNE_A], total) * 1.1
    out += bowed(rng, [(b, l, m - 12, 0.55) for b, l, m in TUNE_A], T.beat, total, "violin", vib_depth=0.008, legato=0.04) * 0.9
    # Section B: the fiddle sings, the whistle soars above it.
    out += bowed(rng, [(b, l, m, 0.9) for b, l, m in FIDDLE_B], T.beat, total, "violin", vib_depth=0.012) * 1.6
    out += whistle(rng, [(b, l, m, 0.55) for b, l, m in DESCANT_B], total, ornament=False) * 0.8
    for bar in range(0, T.bars, 2):   # the choir, for the lift
        put(out, choir(rng, (TRI[CHORDS[bar]][0], TRI[CHORDS[bar]][2]), T.at(12) + 0.5, "a", 1.0) * 0.7, T.at(bar * 6))
    return T.fold(hall(out, 2.6, 0.32))


LAYERS = {"drone": (layer_drone, -22.0), "drums": (layer_drums, -18.5), "pulse": (layer_pulse, -21.0), "lead": (layer_lead, -20.5)}


def main():
    for name, (fn, level) in LAYERS.items():
        rng = np.random.default_rng(sum(map(ord, "celtic" + name)))
        x = fn(rng)
        path = os.path.join(music.OUT, "celtic_%s.ogg" % name)
        write_ogg(path, x, level)
        print("wrote", os.path.relpath(path, sfx.ROOT), "%.2f s" % (len(x) / SR))


if __name__ == "__main__":
    main()

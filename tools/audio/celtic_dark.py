"""Three more dangerous soundtracks, kin to "The Wolf Road" (celtic_moods.py): Celtic instruments,
an odd meter, and every note inside one key (no chord from outside it, so the music never seems
to lurch into another key). Same four layers as every wave soundtrack (scripts/Music.gd), stereo.

  "The Wild Hunt"     A CHASE. A minor, 11/8 (3+3+3+2: three gallops and a stumble), an eighth
                      = 0.13 s, 24 bars = 34.32 s. In the old stories the Wild Hunt rides the
                      sky with its hounds, and whoever sees it is swept along. A fiddle with the
                      galloping tune, then a tin whistle with it; a HURDY-GURDY whose drone strings
                      hold the ground and whose buzzing bridge (the "dog") rattles the gallop;
                      bodhran and big drum; and when the tune comes round again, HUNTING HORNS
                      call and the uilleann pipes join. Between waves: the hurdy-gurdy's drone,
                      wind, and hounds baying somewhere far off.

  "The Reivers"       A RAID. B minor, 5/4 (3+2: a heavy step and a short one), an eighth = 0.3
                      s, 16 bars = 48 s. The border raiders ride: the HIGHLAND PIPES with the
                      tune (B minor sits naturally on the chanter), war drums and the pipe band's
                      tenor drums and snare, trombones grinding a riff, cellos, and the war band
                      shouting "HEY!" as the B part comes in; men's voices hum the chords
                      under the pipes.

  "The Creeping Dark" STEALTH. A minor, 6/8 slow and creeping, an eighth = 0.3 s, 24 bars = 43.2
                      s. Something is moving in the dark. Pizzicato strings tiptoe; the backs of
                      the bows tap the strings (col legno) like a clock; a heartbeat; harp
                      harmonics like drops in a cave; the low whistle feeling its way, then a
                      high, thin violin; a hushed choir at the end.

New instrument models here: the hurdy-gurdy (a wheel-bowed drone with its slow rotation, and the
buzzing bridge), pizzicato strings, col legno taps, harp harmonics, the hunting horn's calls,
distant hounds, and a war band's shout.

  python3 tools/audio/celtic_dark.py              (all three)
  python3 tools/audio/celtic_dark.py hunt [lead]  (one piece, or some of its layers)
Writes assets/audio/music/<hunt|reivers|creep>_<layer>.ogg.
"""
import os, sys
import numpy as np

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
import music
import celtic as C
import celtic_moods as M
from sfx import SR, N, tt, env, lp, hp, bp, modes, resonators, ks_pluck, white, voice
from music import hz, saw
from celtic_moods import Piece, root, tone, section, horns, war_drum, snare, snare_roll, timp_roll, timpani
from celtic_moods import highland, highland_drones, choir_chord, dark_drone, secs, offset, cymbal_swell, crash, tame

M.TONES.update({"Dm": (2, 5, 9), "F#m": (6, 9, 1)})
A_MINOR = (9, 11, 0, 2, 4, 5, 7)
B_MINOR = (11, 1, 2, 4, 6, 7, 9)


# --- New instruments --------------------------------------------------------------------------------
def gurdy_drone(rng, n, notes=(45, 52), bright=1.0):
    """The hurdy-gurdy's drone strings, bowed by a rosined wheel: a rich, nasal, steady tone that
    breathes with the wheel's turning (about 2.5 turns a second)."""
    t = tt(n)
    wheel = 1 + 0.06 * np.sin(2 * np.pi * 2.4 * t + 0.4 * sfx.smooth_noise(rng, n, 0.5))
    y = np.zeros(n)
    for k_, m in enumerate(notes):
        f = hz(m) * (1 + 0.0008 * sfx.smooth_noise(rng, n, 0.6))
        y += saw(f, n, rng, 40) * (1.0 if k_ == 0 else 0.7)
    y = resonators(y, [320, 750, 1500, 2600], [4, 5, 6, 6], [1.0, 0.8, 0.5, 0.25]) * 0.55 + lp(y, 2500 * bright) * 0.45
    y += bp(white(rng, n), 2000, 7000) * 0.02                      # rosin on the wheel
    return y * wheel


def gurdy_buzz(rng, m, dur, vel=1.0):
    """The "dog": the trompette string's loose bridge, set rattling against the soundboard by a
    flick of the wheel. A burst of a harsh pulse train at the string's pitch."""
    n = N(dur)
    t = tt(n)
    f = hz(m)
    ph = (np.cumsum(np.full(n, f)) / SR) % 1.0
    pulse = np.where(ph < 0.12, 1.0, 0.0) - 0.12                  # the bridge slapping the board
    rattle = pulse * (1 + 0.5 * rng.standard_normal(n) * (ph < 0.12))
    e = np.clip(t / 0.004, 0, 1) * np.exp(-t / (dur * 0.45))
    y = resonators(rattle, [600, 1400, 3000], [3, 4, 5], [1.0, 0.7, 0.4]) * 0.5 + rattle * 0.3
    return hp(y * e, 200) * vel * 0.35


def pizz(rng, m, vel=1.0, low=False):
    """A plucked violin, viola or cello string: short, round, with the body's knock."""
    dur = 0.9 if low else 0.6
    p = ks_pluck(hz(m), dur, rng, damping=0.992 if low else 0.988, bright=0.35)
    scale = 0.5 if low else 1.0
    y = resonators(p, [275 * scale, 460 * scale, 1050 * scale, 2400 * scale], [6, 7, 8, 8], [0.6, 0.5, 0.35, 0.2]) * 0.6 + p * 0.5
    thumb = bp(white(rng, N(0.012)), 600, 3000) * env(N(0.012), 0.0005, 0.003) * 0.2
    y[:len(thumb)] += thumb
    return lp(y, 4500) * vel * np.clip((dur - tt(len(y))) / 0.15, 0, 1)


def col_legno(rng, vel=1.0):
    """The wood of the bow tapped on the string: a dry click with a faint pitch."""
    n = N(0.05)
    y = modes(n, [rng.uniform(1700, 1900), rng.uniform(3100, 3400), 5200], [1, .5, .25], [.008, .005, .003], rng)
    return (y + bp(white(rng, n), 2000, 8000) * env(n, 0.0002, 0.0015) * 0.4) * vel


def harmonic(rng, m, dur=2.5, vel=1.0):
    """A harp harmonic (the string touched at its middle): almost a pure tone, glassy, ringing."""
    n = N(dur)
    t = tt(n)
    f = hz(m)
    y = np.sin(2 * np.pi * f * t) + 0.12 * np.sin(4 * np.pi * f * t + 0.5) + 0.03 * np.sin(6 * np.pi * f * t)
    return y * np.clip(t / 0.002, 0, 1) * np.exp(-t / (dur * 0.35)) * vel


def hunting_horn(rng, notes, total):
    """A natural horn (no valves): only the notes of its harmonic series, bright and brassy."""
    return horns(rng, [(t, l, m, min(1.0, v * 1.15)) for t, l, m, v in notes], total, players=2)


def hound_bay(rng, dur=1.4, pitch=1.0):
    """A hound baying, far off: a long rising-falling 'aroooo'."""
    f0 = 330 * pitch
    return voice(rng, dur, [(0, f0 * 0.8), (0.25, f0 * 1.1), (dur * 0.7, f0), (dur, f0 * 0.7)],
                 [(0, "u"), (0.3, "o"), (dur, "u")], [(0, 0), (0.15, 1), (dur * 0.75, 0.8), (dur, 0)],
                 scale=1.55, oq=0.5, breath=0.12, rough=0.05, vib=(0.01, 6.0))


def war_shout(rng, word="hey", men=7):
    """A war band shouting together: several men, not quite together, not quite in tune."""
    d = 0.5
    y = np.zeros(N(d + 0.1))
    for _ in range(men):
        f = rng.uniform(150, 230)
        v = voice(rng, d, [(0, f * 1.15), (0.12, f * 1.2), (d, f * 0.8)], [(0, "e"), (0.15, "ae"), (d, "e")],
                  [(0, 0), (0.04, 1.0), (0.25, 0.7), (d, 0)], scale=rng.uniform(0.92, 1.05), oq=0.4, breath=0.1,
                  rough=0.15, asp_pts=[(0, 1.0), (0.05, 0.0), (d, 0)])
        C.put1(y, v / np.sqrt(men), N(rng.uniform(0, 0.04)))
    return y


def wind(rng, n, level=1.0):
    w = sfx.tv_bandpass(white(rng, n), 450 + 300 * sfx.smooth_noise(rng, n, 0.2), 3.0)
    return w * (0.5 + 0.5 * sfx.smooth_noise(rng, n, 0.15) ** 2) * level


def bodhran_bar(rng, p, out, bar, pattern, pan=-0.1, gain=1.0):
    """Play one bar of a bodhran pattern on sixteenths (see celtic.GROOVES for the letters)."""
    kinds = {"B": (0.05, 0.0, 1.0), "b": (0.1, 0.1, 0.7), "T": (0.75, 0.8, 0.75), "t": (0.7, 0.5, 0.42), "g": (0.55, 0.2, 0.22)}
    for slot, ch in enumerate(pattern):
        if ch == ".":
            continue
        where, press, vel = kinds[ch]
        e = bar * p.bar + slot / 2.0
        p.put(out, C.bodhran(rng, where, press + rng.uniform(-0.05, 0.05), vel * gain * rng.uniform(0.92, 1.05), slot % 2 == 0),
              p.at(e) + rng.normal(0, 0.002), pan)


# =================================================================================================
# 1. "The Wild Hunt" (11/8: 3+3+3+2)
# =================================================================================================
HU = Piece(0.13, 11, (3, 3, 3, 2), 24,
           ["Am", "Am", "G", "Am", "F", "G", "Em", "Am",
            "F", "G", "Am", "Am", "F", "G", ("Dm", "Em"), "Am",
            "Am", "Am", "G", "Am", "F", "G", "Em", "Am"],
           A_MINOR, 44, split=6)


def _bars(bars):
    out = []
    for b, notes in enumerate(bars):
        for n_ in notes:
            e, l, m = n_[:3]
            out.append((b * 11 + e, l, m, n_[3] if len(n_) > 3 else ""))
    return out


HU_A = _bars([
    [(0, 2, 76), (2, 1, 72), (3, 2, 69), (5, 1, 72), (6, 2, 76), (8, 1, 79), (9, 2, 81)],
    [(0, 1, 81), (1, 1, 79), (2, 1, 76), (3, 2, 72), (5, 1, 76), (6, 3, 69, "r"), (9, 1, 72), (10, 1, 74)],
    [(0, 2, 79), (2, 1, 74), (3, 2, 71), (5, 1, 74), (6, 2, 79), (8, 1, 81), (9, 2, 83)],
    [(0, 1, 81), (1, 1, 79), (2, 1, 76), (3, 2, 72), (5, 1, 71), (6, 3, 69, "r"), (9, 2, 76)],
    [(0, 2, 77), (2, 1, 72), (3, 2, 69), (5, 1, 72), (6, 2, 77), (8, 1, 79), (9, 2, 81)],
    [(0, 2, 83), (2, 1, 81), (3, 2, 79), (5, 1, 74), (6, 2, 71), (8, 1, 74), (9, 2, 79)],
    [(0, 1, 76), (1, 1, 79), (2, 1, 83), (3, 2, 79), (5, 1, 76), (6, 2, 71), (8, 1, 74), (9, 2, 76)],
    [(0, 3, 69, "r"), (3, 2, 72), (5, 1, 76), (6, 3, 81, "c"), (9, 1, 79), (10, 1, 76)],
])
HU_B = offset(_bars([
    [(0, 2, 84), (2, 1, 81), (3, 2, 77), (5, 1, 81), (6, 2, 84), (8, 1, 86), (9, 2, 84)],
    [(0, 2, 83), (2, 1, 79), (3, 2, 74), (5, 1, 79), (6, 2, 83), (8, 1, 84), (9, 2, 86)],
    [(0, 3, 88, "c"), (3, 1, 86), (4, 1, 84), (5, 1, 83), (6, 2, 81), (8, 1, 84), (9, 2, 88)],
    [(0, 1, 88), (1, 1, 86), (2, 1, 84), (3, 2, 81), (5, 1, 79), (6, 3, 76, "r"), (9, 2, 81)],
    [(0, 2, 84), (2, 1, 81), (3, 2, 77), (5, 1, 81), (6, 2, 84), (8, 1, 86), (9, 2, 84)],
    [(0, 2, 86), (2, 1, 83), (3, 2, 79), (5, 1, 83), (6, 2, 86), (8, 1, 88), (9, 2, 86)],
    [(0, 2, 77), (2, 1, 81), (3, 2, 86), (5, 1, 84), (6, 2, 83), (8, 1, 79), (9, 2, 76)],
    [(0, 3, 81, "r"), (3, 2, 76), (5, 1, 72), (6, 3, 69, "r"), (9, 2, 76)],
]), 88)
HU_A2 = offset(HU_A, 176)


def hunt_drone(rng):
    p = HU
    out = p.buf()
    nl = N(p.T.loop + 2.0)
    # The hurdy-gurdy's drones on A and E (it never changes: every chord here sits over it).
    p.put(out, C.loop_bed(gurdy_drone(rng, nl, (45, 52)), 1.5, p.T.loop) * 0.05, 0, -0.15)
    p.put(out, C.loop_bed(wind(rng, nl), 2.0, p.T.loop) * 0.02, 0, 0.5)
    # Low strings holding each chord's root and fifth, swelling.
    lo = []
    for bar in range(p.T.bars):
        for e0, e1, name in p.segments(bar):
            lo.append((p.at(e0), p.at(e1) - p.at(e0), root(p, name, 36), 0.45))
    p.put(out, section(rng, lo, p.total, "cello", 3, 0.004, 0.2), 0, -0.35)
    # Hounds baying somewhere far off, and a hunting horn answering from the hills.
    far = p.buf()
    for k, (bar, pitch, pan) in enumerate(((1, 1.0, 0.7), (5, 1.08, -0.6), (12, 0.95, 0.5), (19, 1.12, -0.7), (21, 1.0, 0.6))):
        p.put(far, lp(hound_bay(rng, 1.3 + 0.3 * rng.random(), pitch), 2500) * 0.12, p.at(bar * 11 + 3), pan)
    call = [(p.at(10 * 11), p.at(2), 57, 0.6), (p.at(10 * 11 + 2), p.at(1), 64, 0.6), (p.at(10 * 11 + 3), p.at(6), 69, 0.6)]
    p.put(far, lp(hunting_horn(rng, call, p.total), 1800) * 0.25, 0, 0.6)
    out += C.stereo_hall(far, 3.5, 0.7, seed=55)
    return p.fold(out, 2.4, 0.3, 51)


HU_GROOVE = {   # 22 sixteenths: 6 + 6 + 6 + 4
    "gallop": "B.gtT." + "b.gtT." + "b.gtT." + "T.T.",
    "drive":  "B.tgTt" + "b.tgTt" + "b.tgTt" + "BtTt",
    "fill":   "B.gtT." + "b.gtT." + "TtTtTt" + "TtTt",
    "sparse": "B....." + "b....." + "b....t" + "T...",
}
HU_FORM = (["sparse", "gallop", "gallop", "gallop", "gallop", "gallop", "gallop", "fill"] +
           ["drive", "gallop", "drive", "gallop", "drive", "gallop", "drive", "fill"] +
           ["drive"] * 7 + ["fill"])


def hunt_drums(rng):
    p = HU
    out = p.buf()
    for bar, g in enumerate(HU_FORM):
        bodhran_bar(rng, p, out, bar, HU_GROOVE[g])
        # The big drum on the first gallop and on the stumbling 2 at the end of the bar.
        p.put(out, war_drum(rng, 0.85, 0.95), p.at(bar * 11), 0.05)
        p.put(out, war_drum(rng, 0.6 if bar < 8 else 0.75, 1.1), p.at(bar * 11 + 9), 0.05)
        if bar >= 8:   # bones on the gallops
            for k in (0, 2, 3, 5, 6, 8, 9):
                p.put(out, C.bones(rng, 0.25 if k % 3 == 0 else 0.15), p.at(bar * 11 + k) + rng.normal(0, 0.002), 0.5)
        if bar % 8 == 7:
            p.put(out, timp_roll(rng, 45, p.at(11) - 0.05, 0.08, 0.7), p.at(bar * 11), 0.0)
    return p.fold(out, 1.8, 0.2, 52)


def hunt_pulse(rng):
    p = HU
    out = p.buf()
    # Cellos galloping (long-short in each 3, two shorts in the 2): root, fifth, octave.
    cel = []
    for bar in range(p.T.bars):
        for k, steps, v in ((0, 0, 1.0), (2, 0, 0.6), (3, 4, 0.85), (5, 0, 0.6), (6, 7, 0.9), (8, 4, 0.6), (9, 0, 0.95), (10, 4, 0.7)):
            e = bar * 11 + k
            r = root(p, p.chord(e), 40)
            cel.append((p.at(e), p.unit * 0.7, p.degree_above(r, steps), v))
    p.put(out, section(rng, cel, p.total, "cello", 3, 0.0, 0.01, 0.004) * 0.7, 0, -0.3)
    # The hurdy-gurdy's dog, rattling the gallops (from the second phrase on).
    for bar in range(4, p.T.bars):
        for k in (0, 3, 6, 9):
            p.put(out, gurdy_buzz(rng, 57, p.unit * (2.2 if k < 9 else 1.6), 1.0 if k == 0 else 0.75), p.at(bar * 11 + k), 0.35)
    # The bouzouki chopping the gallops in the B part and after.
    for bar in range(8, p.T.bars):
        for k in (0, 3, 6, 9):
            name = p.chord(bar * 11 + k)
            v = [root(p, name, 40), tone(p, name, 2, 40), root(p, name, 40) + 12, tone(p, name, 1, 55)]
            p.put(out, lp(C.bouzouki(rng, v, True, 0.8 if k == 0 else 0.6, 0.09), 2400) * 0.28, p.at(bar * 11 + k), -0.45)
    # The bass on 1 and on the 2.
    for bar in range(p.T.bars):
        for k in (0, 9):
            p.put(out, C.upright_bass(rng, root(p, p.chord(bar * 11 + k), 33), p.at(2), 0.7), p.at(bar * 11 + k), 0.0)
    return p.fold(out, 2.0, 0.22, 53)


def hunt_lead(rng):
    p = HU
    out = p.buf()
    # A: the fiddle. B: fiddle and whistle together. A again: all, with hunting horns and pipes.
    p.put(out, C.fiddle(rng, HU_A + HU_B + HU_A2, p.total, vib=0.0, st=p.st, bright=0.1) * 0.85, 0, -0.25)
    p.put(out, C.whistle(rng, HU_B + HU_A2, p.total, p.st) * 0.85, 0, 0.3)
    p.put(out, C.pipes(rng, [(e, l, m - 12, o) for e, l, m, o in HU_A2], p.total, p.st) * 0.45, 0, 0.05)
    # The hunting horns: each bar of the last part, the chord called out in the horn's own notes.
    calls = []
    for bar in range(16, 24):
        name = p.chord(bar * 11)
        r = root(p, name, 50)
        for k, l, m in ((0, 2, r), (2, 1, tone(p, name, 2, r)), (3, 3, r + 12)):
            calls.append((p.at(bar * 11 + k), p.at(bar * 11 + k + l) - p.at(bar * 11 + k), m, 0.85 if k == 0 else 0.7))
    p.put(out, hunting_horn(rng, calls, p.total) * 0.45, 0, -0.45)
    return p.fold(out, 2.2, 0.28, 54)


# =================================================================================================
# 2. "The Reivers" (5/4: 3+2)
# =================================================================================================
RV = Piece(0.3, 10, (6, 4), 16,
           ["Bm", "Bm", "A", "Bm", "G", "A", "Bm", "Bm",
            "G", "A", "D", "A", "G", "Em", "A", "Bm"],
           B_MINOR, 40)

RV_A = [(b * 10 + e, l, m, "") for b, bar in enumerate([
    [(0, 3, 71), (3, 1, 73), (4, 2, 74), (6, 2, 78), (8, 2, 74)],
    [(0, 2, 76), (2, 2, 74), (4, 2, 73), (6, 4, 71)],
    [(0, 3, 69), (3, 1, 73), (4, 2, 76), (6, 2, 81), (8, 2, 76)],
    [(0, 2, 78), (2, 2, 76), (4, 2, 74), (6, 4, 71)],
    [(0, 3, 79), (3, 1, 78), (4, 2, 74), (6, 2, 71), (8, 2, 74)],
    [(0, 3, 76), (3, 1, 74), (4, 2, 73), (6, 2, 69), (8, 2, 73)],
    [(0, 2, 71), (2, 2, 74), (4, 2, 78), (6, 2, 81), (8, 2, 78)],
    [(0, 6, 71), (6, 2, 74), (8, 2, 73)],
]) for e, l, m in bar]
RV_B = [(80 + b * 10 + e, l, m, "") for b, bar in enumerate([
    [(0, 3, 79), (3, 1, 81), (4, 2, 79), (6, 2, 78), (8, 2, 74)],
    [(0, 3, 76), (3, 1, 78), (4, 2, 76), (6, 2, 73), (8, 2, 69)],
    [(0, 3, 78), (3, 1, 79), (4, 2, 81), (6, 2, 78), (8, 2, 74)],
    [(0, 2, 76), (2, 2, 73), (4, 2, 69), (6, 4, 76)],
    [(0, 3, 79), (3, 1, 78), (4, 2, 79), (6, 2, 81), (8, 2, 79)],
    [(0, 3, 76), (3, 1, 74), (4, 2, 71), (6, 2, 79), (8, 2, 76)],
    [(0, 2, 73), (2, 2, 76), (4, 2, 81), (6, 2, 76), (8, 2, 73)],
    [(0, 6, 71), (6, 2, 74), (8, 2, 73)],
]) for e, l, m in bar]


def reivers_drone(rng):
    p = RV
    out = p.buf()
    nl = N(p.T.loop + 2.0)
    p.put(out, C.loop_bed(dark_drone(rng, nl, 35), 1.5, p.T.loop) * 0.035, 0, -0.2)
    p.put(out, C.loop_bed(wind(rng, nl), 2.0, p.T.loop) * 0.015, 0, 0.5)
    # Men humming the chords, low, like a war band waiting in the heather ("mm" / "oo").
    for bar in range(p.T.bars):
        name = p.chords[bar]
        pcs = M.TONES[name]
        men = (pc_lo(pcs[0], 40), pc_lo(pcs[2], 45))
        p.put(out, M.B.choir(rng, men, p.at(10) + 0.5, "oo", 0.95) * 0.55, p.at(bar * 10), -0.3 if bar % 2 else 0.3)
    # Cellos and basses holding the roots.
    lo = [(p.at(bar * 10), p.at(10), root(p, p.chords[bar], 35), 0.45) for bar in range(p.T.bars)]
    p.put(out, section(rng, lo, p.total, "cello", 3, 0.004, 0.25), 0, -0.1)
    return p.fold(out, 3.0, 0.35, 61)


def pc_lo(pc, lo):
    return M.pc_at_or_above(pc, lo)


def reivers_drums(rng):
    p = RV
    out = p.buf()
    for bar in range(p.T.bars):
        b_part = bar >= 8
        # War drums: BOOM . . boom . . BOOM . boom .   (the heavy 3, then the short 2)
        for k, v, pitch in ((0, 1.0, 0.9), (3, 0.5, 1.15), (6, 0.9, 0.95), (8, 0.55, 1.15)):
            p.put(out, war_drum(rng, v * rng.uniform(0.95, 1.02), pitch), p.at(bar * 10 + k), 0.05 if k % 2 == 0 else -0.2)
        # The pipe band's tenor drums, swung over the head (a softer, higher boom), on 2 and 4.
        for k in (2, 8):
            p.put(out, war_drum(rng, 0.35, 1.7), p.at(bar * 10 + k), 0.35)
        # The snare: flams on the off-steps, a march of sixteenths in the B part.
        if not b_part:
            for k in (4, 9):
                p.put(out, snare(rng, 0.25), p.at(bar * 10 + k) - 0.025, 0.2)
                p.put(out, snare(rng, 0.55), p.at(bar * 10 + k), 0.2)
        else:
            for j in range(20):
                acc = 0.75 if j in (0, 12) else 0.45 if j % 2 == 0 else 0.25
                p.put(out, snare(rng, acc * rng.uniform(0.9, 1.05)), p.at(bar * 10 + j * 0.5) + rng.normal(0, 0.003), 0.2)
        if bar % 4 == 0:
            p.put(out, timpani(rng, root(p, p.chords[bar], 35), 0.9), p.at(bar * 10), 0.0)
    # Into the B part: a snare roll and a cymbal swell; the war band shouts on the downbeat.
    p.put(out, snare_roll(rng, p.at(4), 0.12, 0.55), p.at(7 * 10 + 6), 0.2)
    p.put(out, cymbal_swell(rng, p.at(4)), p.at(7 * 10 + 6), 0.35)
    p.put(out, crash(rng, 0.6), p.at(80), 0.35)
    for bar, pan in ((8, -0.3), (12, 0.3)):
        p.put(out, war_shout(rng) * 0.5, p.at(bar * 10) - 0.03, pan)
    return p.fold(out, 2.4, 0.26, 62)


def reivers_pulse(rng):
    p = RV
    out = p.buf()
    # Trombones grinding the riff: root . . root . . fifth . octave .
    for bar in range(p.T.bars):
        name = p.chords[bar]
        r = root(p, name, 38)
        for k, steps, v in ((0, 0, 1.0), (3, 0, 0.7), (6, 4, 0.9), (8, 7, 0.75)):
            m = p.degree_above(r, steps)
            p.put(out, M.trombone(rng, m, p.unit * (2.4 if k in (0, 3) else 1.6), v) * 0.45, p.at(bar * 10 + k), 0.15)
    # Cellos chugging the eighths under it.
    cel = []
    for bar in range(p.T.bars):
        r = root(p, p.chords[bar], 47)
        for k in range(10):
            cel.append((p.at(bar * 10 + k), p.unit * 0.55, r if k not in (6, 7) else p.degree_above(r, 4) - 12, 0.95 if k in (0, 6) else 0.55))
    p.put(out, section(rng, cel, p.total, "cello", 3, 0.0, 0.01, 0.005) * 0.55, 0, -0.35)
    for bar in range(p.T.bars):
        for k in (0, 6):
            p.put(out, C.upright_bass(rng, root(p, p.chords[bar], 35), p.at(3), 0.75), p.at(bar * 10 + k), 0.0)
    return p.fold(out, 2.4, 0.24, 63)


def reivers_lead(rng):
    p = RV
    out = p.buf()
    # The Highland pipes have the tune all the way, over their drones (tuned to B here).
    p.put(out, highland(rng, RV_A + RV_B, p.total, p.st), 0, 0.0)
    nl = N(p.T.loop + 2.0)
    p.put(out, C.loop_bed(highland_drones(rng, nl, 47), 1.5, p.T.loop) * 0.045, 0, 0.0)
    # In the B part the horns double the tune an octave down, and the war band sings "ah".
    p.put(out, horns(rng, secs(p, RV_B, -12, 0.8), p.total) * 0.6, 0, -0.35)
    for bar in range(8, 16):
        name = p.chords[bar]
        choir_chord(rng, out, p, name, p.at(bar * 10), p.at(10) + 0.4, "a", 0.7, men=(47, 50), women=(64, 66))
    return p.fold(out, 2.6, 0.3, 64)


# =================================================================================================
# 3. "The Creeping Dark" (slow 6/8)
# =================================================================================================
CR = Piece(0.3, 6, (3, 3), 24,
           ["Am", "Am", "F", "G", "Am", "Am", "Dm", "Em",
            "F", "G", "Am", "Em", "F", "G", ("Dm", "Em"), "Am",
            "Am", "Am", "F", "G", "Am", "Am", "Dm", "Em"],
           A_MINOR, 24, split=3)

CR_A = [(0, 3, 69, ""), (3, 1, 71, ""), (4, 2, 72, ""),
        (6, 2, 71, ""), (8, 1, 69, ""), (9, 3, 64, "s"),
        (12, 3, 65, ""), (15, 1, 69, ""), (16, 2, 72, ""),
        (18, 6, 71, "r"),
        (24, 3, 69, ""), (27, 1, 71, ""), (28, 2, 72, ""),
        (30, 2, 74, ""), (32, 1, 72, ""), (33, 3, 76, "s"),
        (36, 3, 77, ""), (39, 1, 76, ""), (40, 2, 74, ""),
        (42, 6, 71, "r")]
CR_B = [(48, 3, 77, ""), (51, 1, 76, ""), (52, 2, 72, ""),
        (54, 3, 74, ""), (57, 1, 72, ""), (58, 2, 71, ""),
        (60, 3, 72, ""), (63, 1, 71, ""), (64, 2, 69, ""),
        (66, 6, 71, "r"),
        (72, 2, 72, ""), (74, 1, 74, ""), (75, 3, 77, "s"),
        (78, 2, 79, ""), (80, 1, 77, ""), (81, 3, 74, ""),
        (84, 3, 77, ""), (87, 3, 71, ""),
        (90, 6, 69, "r")]
CR_A2 = offset(CR_A, 96)


def creep_drone(rng):
    p = CR
    out = p.buf()
    nl = N(p.T.loop + 2.0)
    p.put(out, C.loop_bed(dark_drone(rng, nl, 33), 1.5, p.T.loop) * 0.04, 0, -0.2)
    p.put(out, C.loop_bed(wind(rng, nl), 2.0, p.T.loop) * 0.02, 0, 0.5)
    # High violins, hushed, holding a cold A and E far above everything.
    glass = [(p.at(bar * 6), p.at(24), 88 if (bar // 4) % 2 else 81, 0.25) for bar in range(0, p.T.bars, 4)]
    p.put(out, section(rng, glass, p.total, "violin", 3, 0.002, 0.4) * 1.2, 0, 0.45)
    # Harp harmonics, like drops falling in a cave: a chord tone every bar and a half.
    for k in range(0, p.T.bars * 6, 9):
        name = p.chord(k)
        m = tone(p, name, int(rng.integers(0, 3)), 76)
        p.put(out, harmonic(rng, m, 3.0, 0.12), p.at(k), float(rng.uniform(-0.6, 0.6)))
    return p.fold(out, 3.4, 0.45, 71)


def creep_drums(rng):
    p = CR
    out = p.buf()
    for bar in range(p.T.bars):
        # A heartbeat: lub-dub on 1.
        p.put(out, war_drum(rng, 0.55, 0.8), p.at(bar * 6), 0.0)
        p.put(out, war_drum(rng, 0.35, 0.85), p.at(bar * 6) + 0.17, 0.0)
        # The bows' wood ticking the eighths, like a clock in an empty room.
        for k in range(6):
            p.put(out, col_legno(rng, 0.25 if k % 3 == 0 else 0.15), p.at(bar * 6 + k) + rng.normal(0, 0.003), 0.4 if k % 2 else -0.4)
        if bar >= 8:   # a soft frame drum joins on the 4
            p.put(out, C.bodhran(rng, 0.2, 0.15, 0.35), p.at(bar * 6 + 3), -0.15)
        if bar % 8 == 7:
            p.put(out, timp_roll(rng, 40, p.at(6) - 0.1, 0.04, 0.45), p.at(bar * 6), 0.0)
    return p.fold(out, 3.0, 0.35, 72)


def creep_pulse(rng):
    p = CR
    out = p.buf()
    # Pizzicato strings tiptoeing: the cellos step root - fifth, the violas creep up and back.
    for bar in range(p.T.bars):
        for k, steps, low, v in ((0, 0, True, 1.0), (3, 4, True, 0.75), (1, 2, False, 0.5), (2, 4, False, 0.45),
                                 (4, 2, False, 0.5), (5, 1, False, 0.4)):
            e = bar * 6 + k
            r = root(p, p.chord(e), 40 if low else 57)
            p.put(out, pizz(rng, p.degree_above(r, steps), v, low) * (0.6 if low else 1.4), p.at(e) + rng.normal(0, 0.004), -0.35 if low else 0.35)
    # In the B part, a low bowed line creeps under it.
    cr = []
    for bar in range(8, 16):
        for e0, e1, name in p.segments(bar):
            cr.append((p.at(e0), p.at(e1) - p.at(e0), root(p, name, 36), 0.4))
    p.put(out, section(rng, cr, p.total, "cello", 2, 0.004, 0.3) * 0.6, 0, -0.1)
    return p.fold(out, 2.8, 0.32, 73)


def creep_lead(rng):
    p = CR
    out = p.buf()
    # A: the low whistle feels its way. B: a high, thin violin. A again: both, with a hushed choir.
    p.put(out, C.whistle(rng, CR_A + CR_A2, p.total, p.st, low=True) * 1.1, 0, 0.15)
    p.put(out, C.fiddle(rng, [(e, l, m + 12, o) for e, l, m, o in CR_B + CR_A2], p.total, vib=0.006, st=p.st, bright=0.12) * 0.7, 0, -0.25)
    for bar in range(16, 24):
        name = p.chord(bar * 6)
        choir_chord(rng, out, p, name, p.at(bar * 6), p.at(6) + 0.6, "oo", 0.55)
    return p.fold(out, 3.2, 0.38, 74)


PIECES = {
    "hunt": {"drone": (hunt_drone, -22.5), "drums": (hunt_drums, -20.5), "pulse": (hunt_pulse, -22.0), "lead": (hunt_lead, -21.0)},
    "reivers": {"drone": (reivers_drone, -22.5), "drums": (reivers_drums, -20.5), "pulse": (reivers_pulse, -22.0), "lead": (reivers_lead, -20.5)},
    "creep": {"drone": (creep_drone, -23.0), "drums": (creep_drums, -23.0), "pulse": (creep_pulse, -22.0), "lead": (creep_lead, -21.0)},
}


def main():
    args = sys.argv[1:]
    which = [a for a in args if a in PIECES] or list(PIECES)
    layers = [a for a in args if a in ("drone", "drums", "pulse", "lead")]
    for piece in which:
        for name, (fn, level) in PIECES[piece].items():
            if layers and name not in layers:
                continue
            rng = np.random.default_rng(sum(map(ord, piece + name)))
            x = tame(fn(rng), level)
            path = os.path.join(music.OUT, "%s_%s.ogg" % (piece, name))
            C.write_ogg(path, x, level, filtered=True)
            print("wrote", os.path.relpath(path, sfx.ROOT), "%.3f s" % (len(x) / SR))


if __name__ == "__main__":
    main()

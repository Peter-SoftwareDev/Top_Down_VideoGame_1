"""Three more wave soundtracks in the High Road's Celtic style (celtic.py), each aimed at a feeling.
They use the same four layers (drone, drums, pulse, lead), so the game mixes them the same way
(scripts/Music.gd); pick one in the pause menu. All in stereo.

  "The Last Banner"     EPIC, climactic. D major, 4/4 at 75 BPM, 16 bars = 51.2 s. A full
                        orchestra with a pipe band: the horns take the anthem first, over strings
                        driving the eighths, war drums, timpani and a pipe-band snare; then a
                        cymbal swell and the HIGHLAND PIPES take it up, with the violins an
                        octave above, the horns answering and a choir. Scotch snaps in the tune
                        (the short-long "snap" of Scottish music); the mixolydian flat seventh
                        (C major in D) that makes it sound old.

  "The Wolf Road"       DANGEROUS, survival. E minor, in 7/8 (2+2+3: a limp, never quite settled),
                        an eighth = 0.16 s, 32 bars = 35.84 s. A jagged fiddle reel played near
                        the bridge (sul ponticello: glassy, nervous), the low whistle in the
                        dark, uilleann pipes; cellos and basses hammering a spiccato ostinato;
                        the bodhran in sixteenths with a big drum limping on the 2+2+3, bones;
                        tremolo strings underneath; horns stabbing in the last part. Every note
                        is in E natural minor: the chords are Em, D and C, and each phrase ends
                        on the old modal cadence C - D - Em.

  "Lament for the Fallen"  SLOW and SAD. E minor, 3/4 at 60 BPM, played with rubato (it slows
                        into the end of each phrase and moves on through the middle), 24 bars =
                        72 s. A slow air: the LOW WHISTLE (hollow and breathy, with a singer's
                        vibrato), then a SOLO CELLO, then the uilleann pipes with the violins an
                        octave above and a choir. A string orchestra and harp underneath, a
                        heartbeat drum and soft timpani; the raised seventh (a B major chord)
                        for the ache at the end of the B part.

New instrument models here (the rest come from celtic.py and boss_music.py):
  string sections  several bowed players a part, each a little out of time and tune with the
                   others (that's what makes a section sound like a section), with tremolo.
  french horns     a brass tone whose brightness follows the breath, a lip "scoop" up into
                   each note; low brass (trombones) for the stabs.
  highland pipes   a loud, bright chanter on a conical bore, every note separated by a grace
                   note (a piper can't tongue), over two tenor drones and a bass drone on A.
  pipe-band snare  tuned high and tight, with bright wires; rolls.
  crash cymbal and a cymbal swell, timpani rolls, a war drum.

  python3 tools/audio/celtic_moods.py                 (all three)
  python3 tools/audio/celtic_moods.py epic [lead]     (one piece, or some of its layers)
Writes assets/audio/music/<epic|danger|lament>_<layer>.ogg.
"""
import os, sys
import numpy as np

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
import music
import boss_music as B
import celtic as C
from sfx import SR, N, tt, env, lp, hp, bp, modes, resonators, white
from music import hz, saw
from boss_music import Track, TAIL
from celtic import put, sbuf, stereo_hall, loop_bed, write_ogg, Style, pc_at_or_above

TONES = {"D": (2, 6, 9), "C": (0, 4, 7), "G": (7, 11, 2), "A": (9, 1, 4), "Bm": (11, 2, 6),
         "Em": (4, 7, 11), "Am": (9, 0, 4), "F": (5, 9, 0), "B": (11, 3, 6), "E": (4, 8, 11)}


class Piece:
    def __init__(self, unit, bar_units, groups, bars, chords, scale, phrase, at=None, split=None):
        self.unit = unit                     # seconds per unit (an eighth note)
        self.split = split                   # where a bar of two chords changes (default: halfway)
        self.bar = bar_units
        self.T = Track(60.0 / unit, bars, per_bar=bar_units)
        self.chords = chords
        self.at = at or (lambda e: float(e) * unit)
        self.st = Style(self.at, groups, scale, phrase)
        self.total = self.T.loop + TAIL

    def chord(self, e):
        c = self.chords[int(e // self.bar) % self.T.bars]
        if isinstance(c, str):
            return c
        if self.split is not None and len(c) == 2:
            return c[0] if e % self.bar < self.split - 1e-9 else c[1]
        return c[min(len(c) - 1, int((e % self.bar) / (self.bar / len(c))))]

    def segments(self, bar):
        """The chords in a bar: (first unit, last unit, chord name), in units from the top."""
        c = self.chords[bar % self.T.bars]
        e0 = bar * self.bar
        if isinstance(c, str):
            return [(e0, e0 + self.bar, c)]
        cuts = [self.split] if self.split is not None and len(c) == 2 else [self.bar * k / len(c) for k in range(1, len(c))]
        edges = [0] + list(cuts) + [self.bar]
        return [(e0 + edges[k], e0 + edges[k + 1], c[k]) for k in range(len(c))]

    def degree_above(self, m, steps):
        """The note `steps` steps up the piece's scale from `m` (m in the scale)."""
        x, k = m, 0
        while k < steps:
            x += 1
            if x % 12 in self.st.scale:
                k += 1
        return x

    def buf(self):
        return sbuf(self.T)

    def put(self, out, x, at, pan=0.0, gain=1.0):
        put(out, x, at, pan, gain, loop=self.T.loop)

    def fold(self, x, rt60, wet, seed):
        return self.T.fold(stereo_hall(x, rt60, wet, seed=seed))


def root(p, name, lo):
    return pc_at_or_above(TONES[name][0], lo)


def tone(p, name, k, lo):
    return pc_at_or_above(TONES[name][k], lo)


# --- Orchestra --------------------------------------------------------------------------------------
CAL = {"violin": 0.017, "cello": 0.0045}      # boss_music.bowed -> the plucked instruments' level


def section(rng, notes, total, kind="violin", players=3, vib=0.007, legato=0.1, spread=0.012):
    """A string section: `players` bowed strings on the same part, each a little early or late,
    a few cents sharp or flat, with their own vibrato. notes: (start s, length s, MIDI, vel)."""
    y = None
    for _ in range(players):
        mine = [(max(0.0, t + rng.normal(0, spread)), l, m + rng.normal(0, 0.07), v * rng.uniform(0.88, 1.0))
                for t, l, m, v in notes]
        p = B.bowed(rng, mine, 1.0, total, "violin" if kind == "violin" else "cello",
                    vib_depth=vib * rng.uniform(0.8, 1.2), legato=legato)
        y = p if y is None else y + p
    return y * CAL["violin" if kind == "violin" else "cello"] / np.sqrt(players)


def tremolo(notes, rate=0.065):
    """Bowed tremolo: each note chopped into quick bow strokes."""
    out = []
    for t, l, m, v in notes:
        k = 0
        while k * rate < l - 1e-6:
            d = min(rate, l - k * rate)
            out.append((t + k * rate, d * 0.92, m, v * (0.85 + 0.15 * (k % 2))))
            k += 1
    return out


def horn(rng, m, dur, vel=1.0):
    """A French horn: a brass buzz whose brightness follows the breath, a little lip scoop up into
    the note, the bell's round tone."""
    n = N(dur + 0.25)
    t = tt(n)
    f = hz(m) * (1 - 0.012 * np.exp(-t / 0.035)) * (1 + 0.0015 * sfx.smooth_noise(rng, n, 3))
    src = saw(f, n, rng, 28)
    shape = np.clip(t / 0.07, 0, 1) ** 1.5 * np.clip((dur + 0.25 - t) / 0.25, 0, 1)
    swell = 1 + 0.15 * np.sin(np.pi * np.clip(t / max(dur, 0.1), 0, 1))
    cut = 220 + 1500 * vel * shape * swell
    y = sfx.tv_lowpass(src, cut)
    y = sfx.tv_lowpass(y, cut * 1.3)
    y = resonators(y, [380, 820, 1900], [2.5, 3.5, 4], [1.0, 0.6, 0.2]) * 0.6 + y * 0.4
    return hp(y * shape * swell * vel, 70) * 0.28


def horns(rng, notes, total, players=3, pan=0.0):
    """A horn section. notes: (start s, length s, MIDI, vel)."""
    y = np.zeros(N(total))
    for t, l, m, v in notes:
        for _ in range(players):
            C.put1(y, horn(rng, m + rng.normal(0, 0.06), l, v * rng.uniform(0.9, 1.0)) / np.sqrt(players),
                   N(max(0.0, t + rng.normal(0, 0.012))))
    return y


def trombone(rng, m, dur, vel=1.0):
    return B.brass(rng, m, dur, vel) * 0.24


def timpani(rng, m, vel=1.0):
    return B.timpani(rng, m, vel) * 1.0


def timp_roll(rng, m, dur, v0=0.15, v1=0.8):
    """A timpani roll that grows (single strokes, quick, alternating hands)."""
    y = np.zeros(N(dur + 2.5))
    k = 0
    t = 0.0
    while t < dur:
        v = v0 + (v1 - v0) * (t / dur) ** 1.5
        C.put1(y, timpani(rng, m, v * (0.92 if k % 2 else 1.0)) * 0.55, N(t))
        t += 0.062 + rng.uniform(-0.004, 0.004)
        k += 1
    return y


def war_drum(rng, vel=1.0, pitch=1.0):
    """A big drum (taiko-sized): the skin's low thud, its overtones, and the slap of the stick."""
    n = N(1.8)
    t = tt(n)
    f = 58 * pitch * (1 + 0.12 * np.exp(-t / 0.03))
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = sum(a * np.exp(-t / d) * np.sin(r * ph) for r, a, d in ((1, 1.0, 0.5), (1.594, 0.35, 0.22), (2.136, 0.2, 0.15), (2.296, 0.25, 0.12)))
    y += bp(white(rng, n), 80, 900) * env(n, 0.001, 0.04) * 0.5
    y += bp(white(rng, n), 1000, 5000) * env(n, 0.0005, 0.006) * 0.25
    return y * np.clip(t / 0.002, 0, 1) * vel


def snare(rng, vel=1.0):
    """A pipe-band snare: tuned high and tight, bright wires, a crisp crack."""
    n = N(0.35)
    t = tt(n)
    shell = modes(n, [340, 560, 870], [1, 0.5, 0.3], [0.05, 0.03, 0.02], rng)
    wires = hp(white(rng, n), 2800) * env(n, 0.0008, 0.07) * 0.9
    crack = bp(white(rng, n), 1500, 9000) * env(n, 0.0003, 0.004) * 0.8
    return (shell * 0.5 + wires + crack) * vel * np.clip(t / 0.0006, 0, 1)


def snare_roll(rng, dur, v0, v1):
    y = np.zeros(N(dur + 0.4))
    t, k = 0.0, 0
    while t < dur:
        v = v0 + (v1 - v0) * (t / dur)
        C.put1(y, snare(rng, v * (0.8 if k % 2 else 1.0)) * 0.55, N(t))
        t += 0.045
        k += 1
    return y


def crash(rng, vel=1.0, dur=3.5):
    n = N(dur)
    t = tt(n)
    y = hp(white(rng, n), 3500) * env(n, 0.001, 0.9) * 0.6
    y += modes(n, list(rng.uniform(3000, 9000, 14)), list(rng.uniform(0.1, 0.3, 14)), list(rng.uniform(0.4, 1.4, 14)), rng)
    y += bp(white(rng, n), 600, 3000) * env(n, 0.001, 0.08) * 0.4
    return y * vel


def cymbal_swell(rng, dur):
    """A soft mallet roll on a suspended cymbal, growing into the downbeat."""
    n = N(dur)
    t = tt(n)
    y = bp(white(rng, n), 2500, 12000) * (t / dur) ** 2.5
    return y * (1 + 0.15 * np.sin(2 * np.pi * 14 * t)) * 0.3


def highland(rng, notes, total, st):
    """The Highland pipes' chanter: loud, bright, buzzing; a piper can't tongue, so every note
    is set off by a grace note."""
    n = N(total)
    notes = [(e, l, m, o if o else "c") for e, l, m, o in notes]
    steps, level, events = C._performance(rng, notes, n, "pipes", st)
    f0 = C._pitch_line(steps, n, 0.0012)
    amp, _ = C._articulate(rng, level, events, "pipes")
    amp *= 1 + 0.008 * sfx.smooth_noise(rng, n, 4)
    ph = 2 * np.pi * np.cumsum(f0) / SR
    src = np.zeros(n)
    for k in range(1, 40):
        src += np.where(f0 * k < 9000, 1.0, 0.0) * np.sin(k * ph) / k ** 0.62
    src += bp(white(rng, n), 2500, 8000) * 0.05
    y = resonators(src, [1250, 2400, 3500, 4600], [4, 5, 6, 6], [1.0, 0.8, 0.5, 0.25]) * 0.6 + lp(src, 4500) * 0.4
    return hp(y * amp, 280) * 0.42


def highland_drones(rng, n, root=45):
    """Two tenor drones and a bass drone an octave below (on A unless `root` says otherwise):
    buzzing cane reeds on cylindrical bores (odd harmonics strong), beating slowly together."""
    y = np.zeros(n)
    for m, a, beat in ((root, 1.0, 0.0), (root + 12, 0.8, 0.13), (root + 12, 0.8, -0.09)):
        f = hz(m) * (1 + beat / hz(m) + 0.0003 * sfx.smooth_noise(rng, n, 0.4))
        ph = 2 * np.pi * np.cumsum(f) / SR + rng.uniform(0, 6.28)
        for k in range(1, 40):
            if hz(m) * k > 7500:
                break
            y += a * np.sin(k * ph) / k ** 0.8 * (1.0 if k % 2 else 0.55)
    return resonators(y, [600, 1500, 3000], [3, 4, 5], [0.6, 0.5, 0.3]) * 0.4 + y * 0.6


def dark_drone(rng, n, m):
    """A reed drone (like the pipes' drones) an octave apart on `m`, darkened, slowly beating."""
    y = np.zeros(n)
    for mm, a, beat in ((m, 1.0, 0.0), (m + 12, 0.6, 0.09)):
        f = hz(mm) * (1 + beat / hz(mm) + 0.0004 * sfx.smooth_noise(rng, n, 0.3))
        ph = 2 * np.pi * np.cumsum(f) / SR + rng.uniform(0, 6.28)
        for k in range(1, 30):
            if hz(mm) * k > 3000:
                break
            y += a * np.sin(k * ph) / k * (1.0 if k % 2 else 0.35)
    return lp(y, 600)


def choir_chord(rng, out, p, name, at, dur, vowel="a", gain=1.0, men=(47, 52), women=(64, 66)):
    pcs = TONES[name]
    m = (pc_at_or_above(pcs[0], men[0]), pc_at_or_above(pcs[2], men[1]))
    w = (pc_at_or_above(pcs[1], women[0]), pc_at_or_above(pcs[0], women[1]))
    p.put(out, B.choir(rng, m, dur, vowel, 1.0) * 0.5 * gain, at, -0.45)
    p.put(out, B.choir(rng, w, dur, vowel, 1.18) * 0.38 * gain, at, 0.45)


def secs(p, notes, shift=0, vel=0.8):
    """Tune notes (unit, length, MIDI, ornament) -> (start s, length s, MIDI, vel) for the
    orchestra, legato (each note runs into the next)."""
    return [(p.at(e), p.at(e + l) - p.at(e), m + shift, vel) for e, l, m, o in notes]


def offset(notes, k):
    return [(e + k, l, m, o) for e, l, m, o in notes]


# =================================================================================================
# 1. EPIC: "The Last Banner"
# =================================================================================================
EP = Piece(0.4, 8, (2, 2, 2, 2), 16,
           ["D", "C", "G", "D", "D", "C", ("G", "A"), "D",
            "Bm", "G", "D", "A", "Bm", "G", ("Em", "A"), "D"],
           (2, 4, 6, 7, 9, 11, 1), 32)

EP_A = [(0, 2, 69, ""), (2, 3, 74, ""), (5, 1, 76, ""), (6, 2, 78, ""),
        (8, 3, 79, ""), (11, 1, 78, ""), (12, 2, 76, ""), (14, 2, 72, ""),
        (16, 4, 74, ""), (20, 2, 71, ""), (22, 2, 74, ""),
        (24, 5, 69, ""), (29, 1, 66, ""), (30, 2, 69, ""),
        (32, 2, 69, ""), (34, 3, 74, ""), (37, 1, 76, ""), (38, 2, 78, ""),
        (40, 2, 79, ""), (42, 3, 81, ""), (45, 1, 79, ""), (46, 2, 76, ""),
        (48, 0.5, 74, ""), (48.5, 1.5, 76, ""), (50, 2, 78, ""), (52, 3, 76, ""), (55, 1, 73, ""),
        (56, 8, 74, "")]
EP_B = [(64, 3, 78, ""), (67, 1, 76, ""), (68, 2, 74, ""), (70, 2, 78, ""),
        (72, 0.5, 74, ""), (72.5, 1.5, 79, ""), (74, 2, 79, ""), (76, 2, 78, ""), (78, 2, 76, ""),
        (80, 3, 78, ""), (83, 1, 76, ""), (84, 2, 74, ""), (86, 2, 69, ""),
        (88, 0.5, 76, ""), (88.5, 3.5, 81, ""), (92, 2, 79, ""), (94, 2, 76, ""),
        (96, 2, 78, ""), (98, 3, 81, ""), (101, 1, 78, ""), (102, 2, 74, ""),
        (104, 3, 79, ""), (107, 1, 78, ""), (108, 2, 76, ""), (110, 2, 74, ""),
        (112, 2, 76, ""), (114, 2, 79, ""), (116, 0.5, 78, ""), (116.5, 1.5, 76, ""), (118, 2, 73, ""),
        (120, 8, 74, "")]


def epic_drone(rng):
    p = EP
    out = p.buf()
    # The low strings hold the chords, swelling with each bar: basses and cellos on the root,
    # violas on the third and fifth (moving to the nearest note of the next chord).
    bass, cel, vla1, vla2 = [], [], [], []
    for bar in range(p.T.bars):
        c = p.chords[bar]
        names = [c] if isinstance(c, str) else list(c)
        for k, name in enumerate(names):
            t0 = p.at(bar * 8 + k * 8 / len(names))
            d = p.at(8 / len(names))
            bass.append((t0, d, root(p, name, 31), 0.55))
            cel.append((t0, d, root(p, name, 43), 0.5))
            vla1.append((t0, d, tone(p, name, 1, 57), 0.4))
            vla2.append((t0, d, tone(p, name, 2, 62), 0.36))
    p.put(out, section(rng, bass, p.total, "cello", 2, 0.004, 0.2) * 0.9, 0, -0.1)
    p.put(out, section(rng, cel, p.total, "cello", 3, 0.006, 0.2), 0, -0.35)
    p.put(out, section(rng, vla1, p.total, "violin", 2, 0.006, 0.2) * 0.55, 0, 0.3)
    p.put(out, section(rng, vla2, p.total, "violin", 2, 0.006, 0.2) * 0.5, 0, 0.45)
    # The harp, rippling up through the chord on the eighths.
    for bar in range(p.T.bars):
        for k in range(8):
            e = bar * 8 + k
            name = p.chord(e)
            pcs = TONES[name]
            ladder = sorted(pc_at_or_above(q, 62) for q in pcs) + [pc_at_or_above(pcs[0], 74), pc_at_or_above(pcs[1], 74)]
            m = ladder[(0, 1, 2, 3, 4, 3, 2, 1)[k]] if k else root(p, name, 50)
            p.put(out, C.harp(rng, m, 1.6, 0.55 if k % 2 else 0.7), p.at(e) + rng.uniform(0, 0.01), float(np.clip((m - 64) / 20, -0.4, 0.5)))
    return p.fold(out, 3.0, 0.36, 21)


def epic_drums(rng):
    p = EP
    out = p.buf()
    for bar in range(p.T.bars):
        t0 = p.at(bar * 8)
        b_part = bar >= 8
        # War drums: BOOM . . boom BOOM . boom .
        for k, v in ((0, 1.0), (3, 0.55), (4, 0.85), (6, 0.55)):
            p.put(out, war_drum(rng, v * rng.uniform(0.95, 1.02), 1.0 if k in (0, 4) else 1.25), p.at(bar * 8 + k), -0.15 if k % 2 else 0.1)
        if bar % 4 == 3:   # a fill on the toms into the next phrase: sixteenths over beats 3 and 4
            for j in range(8):
                p.put(out, war_drum(rng, 0.35 + 0.07 * j, 1.6 - 0.05 * j), p.at(bar * 8 + 4 + j * 0.5), 0.3 - 0.08 * j)
        # Timpani on the phrase starts.
        if bar % 4 == 0:
            p.put(out, timpani(rng, root(p, p.chords[bar] if isinstance(p.chords[bar], str) else p.chords[bar][0], 38), 0.8), t0, 0.0)
        # The pipe-band snare: flams on 2 and 4 in the A part, a march of sixteenths in the B part.
        if not b_part:
            for k in (2, 6):
                p.put(out, snare(rng, 0.3), p.at(bar * 8 + k) - 0.025, 0.2)
                p.put(out, snare(rng, 0.65), p.at(bar * 8 + k), 0.2)
        else:
            for j in range(16):
                acc = 0.75 if j % 4 == 0 else 0.45 if j % 2 == 0 else 0.28
                if j in (12, 13, 14, 15) and bar % 2 == 1:
                    continue
                p.put(out, snare(rng, acc * rng.uniform(0.9, 1.05)), p.at(bar * 8 + j * 0.5) + rng.normal(0, 0.003), 0.2)
            if bar % 2 == 1:
                p.put(out, snare_roll(rng, p.at(2) - 0.05, 0.25, 0.7), p.at(bar * 8 + 6), 0.2)
    # Into the B part: a roll on the snare and timpani, a cymbal swell, and the crash.
    p.put(out, snare_roll(rng, p.at(4), 0.12, 0.5), p.at(7 * 8 + 4), 0.2)
    p.put(out, timp_roll(rng, 45, p.at(8), 0.1, 0.9), p.at(7 * 8), 0.0)
    p.put(out, cymbal_swell(rng, p.at(8)), p.at(7 * 8), 0.35)
    p.put(out, crash(rng, 0.8), p.at(8 * 8), 0.35)
    # And at the end, back into the top.
    p.put(out, timp_roll(rng, 38, p.at(4), 0.1, 0.7), p.at(15 * 8 + 4), 0.0)
    p.put(out, crash(rng, 0.35), 0.0, -0.35)
    return p.fold(out, 2.6, 0.26, 22)


def epic_pulse(rng):
    p = EP
    out = p.buf()
    # Violas and cellos driving the eighths, spiccato: root root fifth root | root root octave fifth.
    vla, cel, cb = [], [], []
    for bar in range(p.T.bars):
        for k in range(8):
            e = bar * 8 + k
            name = p.chord(e)
            r = root(p, name, 43)
            iv = (0, 0, 7, 0, 0, 0, 12, 7)[k]
            v = 0.95 if k % 2 == 0 else 0.6
            cel.append((p.at(e), p.unit * 0.55, r + iv, v))
            vla.append((p.at(e), p.unit * 0.5, tone(p, name, 2, 55) if k % 2 else tone(p, name, 1, 55), v * 0.8))
        # The basses on 1 and 3, pizzicato.
        for k in (0, 4):
            name = p.chord(bar * 8 + k)
            p.put(out, C.upright_bass(rng, root(p, name, 31), p.at(3), 0.9), p.at(bar * 8 + k), 0.0)
    p.put(out, section(rng, cel, p.total, "cello", 3, 0.002, 0.02, 0.006) * 0.8, 0, -0.3)
    p.put(out, section(rng, vla, p.total, "violin", 3, 0.002, 0.02, 0.006) * 0.45, 0, 0.3)
    # Low brass (trombones) punching the downbeats in the B part.
    for bar in range(8, 16):
        name = p.chord(bar * 8)
        for m in (root(p, name, 38), tone(p, name, 2, 45), tone(p, name, 1, 50)):
            p.put(out, trombone(rng, m, p.unit * 1.6, 0.9) * 0.45, p.at(bar * 8), 0.1)
    return p.fold(out, 2.4, 0.25, 23)


def epic_lead(rng):
    p = EP
    out = p.buf()
    # A: the horns have the anthem, the violins with them.
    p.put(out, horns(rng, secs(p, EP_A, -12, 0.85), p.total) * 1.0, 0, -0.25)
    vio = secs(p, EP_A, 0, 0.55) + secs(p, EP_B, 12, 0.7)
    p.put(out, section(rng, vio, p.total, "violin", 4, 0.008, 0.08) * 0.5, 0, 0.3)
    # B: the Highland pipes take it up, the horns answering with the harmony.
    p.put(out, highland(rng, EP_B, p.total, p.st), 0, 0.0)
    n0, n1 = N(p.at(64)) - N(0.3), N(p.T.loop)
    dr = np.zeros(N(p.total))
    seg = highland_drones(rng, n1 - n0 + N(0.4)) * 0.05
    seg *= np.clip(tt(len(seg)) / 0.3, 0, 1) * np.clip((tt(len(seg))[-1] - tt(len(seg))) / 0.4, 0, 1)
    dr[n0:n0 + len(seg)] = seg[:len(dr) - n0]
    p.put(out, dr, 0, 0.0)
    harm = []
    for bar in range(8, 16):
        for k in (0, 4):
            name = p.chord(bar * 8 + k)
            harm.append((p.at(bar * 8 + k), p.at(4), tone(p, name, 1, 57), 0.6))
    p.put(out, horns(rng, harm, p.total) * 0.55, 0, -0.35)
    for bar in range(8, 16):
        name = p.chord(bar * 8)
        choir_chord(rng, out, p, name, p.at(bar * 8), p.at(8) + 0.4, "a", 0.75)
    return p.fold(out, 2.8, 0.32, 24)


# =================================================================================================
# 2. DANGER: "The Wolf Road" (7/8)
# =================================================================================================
# Every chord is in E natural minor: i, the flat VII (D) and flat VI (C). The phrase ends on the
# old modal cadence C - D - Em (flat VI, flat VII, i) with no chord from outside the key.
DG = Piece(0.16, 7, (2, 2, 3), 32,
           (["Em", "Em", "Em", "D", "C", "D", ("C", "D"), "Em"] * 4),
           (4, 6, 7, 9, 11, 0, 2), 28, split=4)

DG_A = [(0, 1, 76, ""), (1, 1, 76, ""), (2, 1, 71, ""), (3, 1, 74, ""), (4, 1, 76, ""), (5, 1, 78, ""), (6, 1, 79, ""),
        (7, 2, 78, "c"), (9, 1, 76, ""), (10, 1, 74, ""), (11, 3, 71, "c"),
        (14, 1, 76, ""), (15, 1, 76, ""), (16, 1, 71, ""), (17, 1, 74, ""), (18, 1, 76, ""), (19, 1, 79, ""), (20, 1, 81, ""),
        (21, 2, 83, "c"), (23, 1, 81, ""), (24, 1, 79, ""), (25, 3, 78, "r"),
        (28, 1, 79, ""), (29, 1, 76, ""), (30, 1, 72, ""), (31, 1, 76, ""), (32, 1, 79, ""), (33, 1, 81, ""), (34, 1, 79, ""),
        (35, 1, 78, ""), (36, 1, 74, ""), (37, 1, 69, ""), (38, 1, 74, ""), (39, 3, 78, "r"),
        (42, 1, 76, ""), (43, 1, 74, ""), (44, 1, 76, ""), (45, 1, 79, ""), (46, 1, 78, ""), (47, 1, 76, ""), (48, 1, 74, ""),
        (49, 2, 76, "c"), (51, 2, 71, ""), (53, 3, 76, "r")]


def danger_drone(rng):
    p = DG
    out = p.buf()
    # Cellos and basses in a hushed tremolo on the chord's root and fifth (no third: open, cold).
    lo, hi = [], []
    for bar in range(p.T.bars):
        for e0, e1, name in p.segments(bar):
            t0, d = p.at(e0), p.at(e1) - p.at(e0)
            lo.append((t0, d, root(p, name, 28), 0.5))
            hi.append((t0, d, tone(p, name, 2, 40), 0.42))
    p.put(out, section(rng, tremolo(lo), p.total, "cello", 2, 0.0, 0.01, 0.004) * 0.9, 0, -0.25)
    p.put(out, section(rng, tremolo(hi), p.total, "cello", 2, 0.0, 0.01, 0.004) * 0.8, 0, 0.25)
    # High violins, barely there, holding a cold E and B (from the second half, higher).
    glass = []
    for bar in range(0, p.T.bars, 4):
        glass.append((p.at(bar * 7), p.at(28), 83 if bar < 16 else 88, 0.3))
    p.put(out, section(rng, glass, p.total, "violin", 3, 0.003, 0.3) * 0.35, 0, 0.45)
    # A dark drone (the uilleann drones on E, filtered down) and a slow wind.
    nl = N(p.T.loop + 2.0)
    p.put(out, loop_bed(dark_drone(rng, nl, 28), 1.5, p.T.loop) * 0.03, 0, -0.3)
    wind = sfx.tv_bandpass(white(rng, nl), 500 + 300 * sfx.smooth_noise(rng, nl, 0.2), 3.0) * (0.5 + 0.5 * sfx.smooth_noise(rng, nl, 0.15) ** 2)
    p.put(out, loop_bed(wind, 2.0, p.T.loop) * 0.012, 0, 0.5)
    # The harp, low and sparse: a dull pluck on each bar's limping 3.
    for bar in range(p.T.bars):
        p.put(out, C.harp(rng, root(p, p.chord(bar * 7 + 4), 40), 1.4, 0.6), p.at(bar * 7 + 4), -0.4)
        if bar % 2:
            p.put(out, C.harp(rng, tone(p, p.chord(bar * 7 + 6), 2, 52), 1.2, 0.4), p.at(bar * 7 + 6), 0.3)
    return p.fold(out, 2.6, 0.32, 31)


DG_GROOVE = {   # 14 sixteenths, grouped 4 + 4 + 6
    "lope":  "B.g.T.g.B.g.t.",
    "drive": "B.tgT.tgB.tgtg",
    "push":  "B.tgTtgtB.tgTt",
    "fill":  "B.tgTtTtBtTtTt",
}
DG_FORM = (["lope"] * 3 + ["fill"] + ["lope", "lope", "drive", "fill"] +
           ["drive"] * 3 + ["fill"] + ["drive", "push", "drive", "fill"] +
           ["push", "drive", "push", "fill"] * 2 + ["push", "drive", "push", "fill"] * 2)


def danger_drums(rng):
    p = DG
    out = p.buf()
    for bar, g in enumerate(DG_FORM):
        busy = bar >= 16
        for slot, ch in enumerate(DG_GROOVE[g]):
            if ch == ".":
                continue
            e = bar * 7 + slot / 2.0
            where, press, vel = {"B": (0.05, 0.0, 1.0), "T": (0.75, 0.8, 0.75), "t": (0.7, 0.5, 0.42), "g": (0.55, 0.2, 0.22)}[ch]
            if g == "fill" and slot >= 8:
                vel *= 0.8 + 0.06 * (slot - 8)
            p.put(out, C.bodhran(rng, where, press + rng.uniform(-0.05, 0.05), vel * rng.uniform(0.92, 1.05), slot % 2 == 0),
                  p.at(e) + rng.normal(0, 0.002), -0.1)
        # The big drum limps on the 2+2+3: on 1 and on the 3-group.
        p.put(out, war_drum(rng, 0.8, 0.95), p.at(bar * 7), 0.05)
        p.put(out, war_drum(rng, 0.55 if not busy else 0.7, 1.05), p.at(bar * 7 + 4), 0.05)
        if busy and bar % 2:
            p.put(out, war_drum(rng, 0.4, 1.3), p.at(bar * 7 + 2), -0.2)
        if bar >= 8:   # bones rattling the sixteenths' off-beats
            for k in range(7):
                p.put(out, C.bones(rng, 0.22 if k in (0, 2, 4) else 0.13), p.at(bar * 7 + k + 0.5) + rng.normal(0, 0.002), 0.5)
        if bar % 8 == 7:
            p.put(out, timp_roll(rng, 40, p.at(7) - 0.05, 0.1, 0.75), p.at(bar * 7), 0.0)
    return p.fold(out, 1.8, 0.2, 32)


def danger_pulse(rng):
    p = DG
    out = p.buf()
    # Cellos and basses hammering a spiccato ostinato in 7/8.
    cel, cb = [], []
    for bar in range(p.T.bars):
        # root, root, octave, root, fifth, root, and the seventh *of the scale* above the root
        # (D over E, C over D, B over C): never a note from outside the key.
        for k, steps in enumerate((0, 0, 7, 0, 4, 0, 6)):
            e = bar * 7 + k
            r = root(p, p.chord(e), 40)
            v = 1.0 if k in (0, 2, 4) else 0.6
            cel.append((p.at(e), p.unit * 0.6, p.degree_above(r, steps), v))
        for k in (0, 4):
            cb.append((p.at(bar * 7 + k), p.unit * 1.2, root(p, p.chord(bar * 7 + k), 40) - 12, 0.9))
    p.put(out, section(rng, cel, p.total, "cello", 3, 0.0, 0.01, 0.004) * 0.75, 0, -0.3)
    p.put(out, section(rng, cb, p.total, "cello", 2, 0.0, 0.01, 0.004) * 0.3, 0, 0.0)
    # The bouzouki chopping the group starts (from the second part).
    for bar in range(8, p.T.bars):
        for k in (0, 2, 4):
            name = p.chord(bar * 7 + k)
            v = [root(p, name, 40), tone(p, name, 2, 40), root(p, name, 40) + 12, tone(p, name, 1, 55)]
            p.put(out, lp(C.bouzouki(rng, v, True, 0.8 if k == 0 else 0.6, 0.08), 2200) * 0.22, p.at(bar * 7 + k), 0.4)
    # A violin tremolo that rises with each phrase in the B parts.
    tr = []
    for bar in range(16, 32):
        for e0, e1, name in p.segments(bar):
            tr.append((p.at(e0), p.at(e1) - p.at(e0), tone(p, name, 0, 64 + 2 * (bar % 4)), 0.35 + 0.1 * (bar % 4)))
    p.put(out, section(rng, tremolo(tr), p.total, "violin", 3, 0.0, 0.01, 0.004) * 0.45, 0, 0.35)
    return p.fold(out, 2.0, 0.22, 33)


def danger_lead(rng):
    p = DG
    out = p.buf()
    A1, A2, B1, B2 = (offset(DG_A, k * 56) for k in range(4))
    # A1: the fiddle alone, near the bridge. A2: the low whistle answers in the dark, then the
    # fiddle. B1: fiddle and uilleann pipes together. B2: everyone, horns stabbing.
    fid = A1 + [n_ for n_ in A2 if n_[0] >= 56 + 28] + B1 + B2
    p.put(out, C.fiddle(rng, fid, p.total, vib=0.0, st=p.st, bright=0.18) * 0.85, 0, -0.2)
    low = [(e, l, m - 12, o) for e, l, m, o in A2 if e < 56 + 28] + [(e, l, m - 12, o) for e, l, m, o in B2]
    p.put(out, C.whistle(rng, low, p.total, p.st, low=True) * 1.1, 0, 0.25)
    p.put(out, C.pipes(rng, B1 + B2, p.total, p.st) * 0.5, 0, 0.05)
    stabs = []
    for bar in range(24, 32):
        for k in (0, 4):
            name = p.chord(bar * 7 + k)
            stabs.append((p.at(bar * 7 + k), p.unit * 1.3, root(p, name, 50), 0.95))
            stabs.append((p.at(bar * 7 + k), p.unit * 1.3, tone(p, name, 2, 50), 0.85))
    p.put(out, horns(rng, stabs, p.total, 2) * 0.6, 0, -0.35)
    return p.fold(out, 2.2, 0.28, 34)


# =================================================================================================
# 3. SAD: "Lament for the Fallen" (3/4, rubato)
# =================================================================================================
def _rubato(unit, phrase, a=0.12):
    w = 2 * np.pi / phrase

    def at(e):
        return float(unit * (e + a * np.sin(w * e) / w))
    return at


LM = Piece(0.5, 6, (2, 2, 2), 24,
           ["Em", "Em", "C", "D", "Em", "G", ("Am", "D"), "Em",
            "C", "G", "Am", "Em", "C", "G", ("Am", "B"), "Em",
            "Em", "Em", "C", "D", "Em", "G", ("Am", "D"), "Em"],
           (4, 6, 7, 9, 11, 0, 2), 24, at=_rubato(0.5, 24))

LM_A = [(0, 2, 71, ""), (2, 3, 76, "c"), (5, 1, 78, ""),
        (6, 4, 79, "s"), (10, 1, 78, ""), (11, 1, 76, ""),
        (12, 2, 79, ""), (14, 3, 76, "c"), (17, 1, 74, ""),
        (18, 6, 74, "r"),
        (24, 2, 71, ""), (26, 3, 76, "c"), (29, 1, 78, ""),
        (30, 2, 79, ""), (32, 2, 81, "c"), (34, 2, 83, ""),
        (36, 3, 81, "r"), (39, 1, 79, ""), (40, 2, 78, ""),
        (42, 6, 76, "s")]
LM_B = [(48, 2, 76, ""), (50, 2, 79, ""), (52, 2, 84, "s"),
        (54, 4, 83, ""), (58, 1, 81, ""), (59, 1, 79, ""),
        (60, 2, 81, ""), (62, 3, 84, "c"), (65, 1, 83, ""),
        (66, 6, 83, "r"),
        (72, 3, 88, "s"), (75, 1, 86, ""), (76, 2, 84, ""),
        (78, 3, 83, "c"), (81, 1, 81, ""), (82, 2, 79, ""),
        (84, 2, 81, ""), (86, 2, 78, ""), (88, 2, 75, ""),
        (90, 6, 76, "s")]
LM_A2 = [(e + 96, l, m, o) for e, l, m, o in LM_A if not 30 <= e < 36] + \
        [(126, 2, 79, ""), (128, 2, 83, "c"), (130, 2, 86, "")]


def lament_drone(rng):
    p = LM
    out = p.buf()
    # A string orchestra holding the chords: basses, cellos, violas, second violins.
    parts = {"cb": [], "vc": [], "va": [], "v2": []}
    for bar in range(p.T.bars):
        c = p.chords[bar]
        names = [c] if isinstance(c, str) else list(c)
        for k, name in enumerate(names):
            e0, e1 = bar * 6 + k * 6 / len(names), bar * 6 + (k + 1) * 6 / len(names)
            t0, d = p.at(e0), p.at(e1) - p.at(e0)
            parts["cb"].append((t0, d, root(p, name, 28), 0.45))
            parts["vc"].append((t0, d, root(p, name, 40), 0.42))
            parts["va"].append((t0, d, tone(p, name, 2, 55), 0.36))
            parts["v2"].append((t0, d, tone(p, name, 1, 62), 0.3))
    p.put(out, section(rng, parts["cb"], p.total, "cello", 2, 0.004, 0.35) * 0.8, 0, -0.05)
    p.put(out, section(rng, parts["vc"], p.total, "cello", 3, 0.006, 0.35), 0, -0.4)
    p.put(out, section(rng, parts["va"], p.total, "violin", 3, 0.007, 0.35) * 0.55, 0, 0.25)
    p.put(out, section(rng, parts["v2"], p.total, "violin", 3, 0.007, 0.35) * 0.45, 0, 0.5)
    return p.fold(out, 3.4, 0.4, 41)


def lament_drums(rng):
    p = LM
    out = p.buf()
    for bar in range(p.T.bars):
        # A heartbeat: a soft deep drum on 1, an echo just after.
        p.put(out, war_drum(rng, 0.55, 0.85), p.at(bar * 6), 0.0)
        p.put(out, war_drum(rng, 0.3, 0.9), p.at(bar * 6 + 1), 0.0)
        # A frame drum, brushed, on 3.
        p.put(out, C.bodhran(rng, 0.3, 0.1, 0.3), p.at(bar * 6 + 4), -0.2)
        if bar % 8 == 7:   # timpani rolls into each part
            p.put(out, timp_roll(rng, 40, p.at(bar * 6 + 6) - p.at(bar * 6 + 2), 0.05, 0.5), p.at(bar * 6 + 2), 0.0)
        if bar % 4 == 0:
            p.put(out, timpani(rng, 40, 0.55), p.at(bar * 6), 0.0)
    return p.fold(out, 3.0, 0.35, 42)


def lament_pulse(rng):
    p = LM
    out = p.buf()
    # The harp: a slow 3/4 arpeggio, the bass on 1, the chord rising through the bar.
    for bar in range(p.T.bars):
        for k in range(6):
            e = bar * 6 + k
            name = p.chord(e)
            pcs = TONES[name]
            if k == 0:
                m = root(p, name, 40)
            else:
                ladder = [tone(p, name, 2, 52), pc_at_or_above(pcs[0], 59), tone(p, name, 1, 62), tone(p, name, 2, 64), pc_at_or_above(pcs[0], 71)]
                m = ladder[(None, 0, 1, 2, 3, 4)[k] if bar % 2 == 0 else (None, 4, 3, 2, 1, 0)[k]]
            p.put(out, C.harp(rng, m, 2.6, 0.8 if k == 0 else 0.5), p.at(e) + rng.uniform(0, 0.015), float(np.clip((m - 60) / 18, -0.5, 0.5)))
    # A cello countermelody under the last part.
    cm = []
    for bar in range(16, 24):
        name = p.chords[bar] if isinstance(p.chords[bar], str) else p.chords[bar][0]
        cm.append((p.at(bar * 6), p.at(bar * 6 + 4) - p.at(bar * 6), tone(p, name, 1, 52), 0.5))
        cm.append((p.at(bar * 6 + 4), p.at(bar * 6 + 6) - p.at(bar * 6 + 4), tone(p, name, 2, 52), 0.42))
    p.put(out, section(rng, cm, p.total, "cello", 2, 0.008, 0.15) * 0.7, 0, -0.3)
    return p.fold(out, 3.2, 0.38, 43)


def lament_lead(rng):
    p = LM
    out = p.buf()
    # A: the low whistle. B: a solo cello. A again: the uilleann pipes, the violins an octave
    # above, a choir.
    p.put(out, C.whistle(rng, LM_A, p.total, p.st, low=True) * 1.25, 0, 0.15)
    vc = B.bowed(rng, secs(p, LM_B, -12, 0.85), 1.0, p.total, "cello", vib_depth=0.011, legato=0.12) * CAL["cello"] * 5.5
    p.put(out, vc, 0, -0.15)
    p.put(out, C.pipes(rng, LM_A2, p.total, p.st) * 0.8, 0, 0.05)
    p.put(out, section(rng, secs(p, LM_A2, 12, 0.5), p.total, "violin", 4, 0.008, 0.12) * 0.55, 0, 0.35)
    for bar in range(16, 24):
        c = p.chords[bar]
        name = c if isinstance(c, str) else c[0]
        choir_chord(rng, out, p, name, p.at(bar * 6), p.at(bar * 6 + 6) - p.at(bar * 6) + 0.6, "oo", 0.8)
    return p.fold(out, 3.4, 0.38, 44)


PIECES = {
    "epic": {"drone": (epic_drone, -22.0), "drums": (epic_drums, -20.5), "pulse": (epic_pulse, -21.5), "lead": (epic_lead, -20.0)},
    "danger": {"drone": (danger_drone, -22.5), "drums": (danger_drums, -20.5), "pulse": (danger_pulse, -22.5), "lead": (danger_lead, -21.5)},
    "lament": {"drone": (lament_drone, -22.0), "drums": (lament_drums, -24.0), "pulse": (lament_pulse, -22.0), "lead": (lament_lead, -20.5)},
}


def tame(x, rms_db, knee=0.35, ceiling=0.65):
    """Set the layer's loudness, then round off the rare peaks above `knee` toward `ceiling` (a
    soft limiter), so all four layers together stay near full scale."""
    x = C.rumble_cut(x)
    x = x * (10 ** (rms_db / 20) / (np.sqrt(np.mean(x ** 2)) + 1e-12))
    a = np.abs(x)
    over = a > knee
    r = ceiling - knee
    x[over] = np.sign(x[over]) * (knee + r * np.tanh((a[over] - knee) / r))
    return x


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
            write_ogg(path, x, level, filtered=True)
            print("wrote", os.path.relpath(path, sfx.ROOT), "%.3f s" % (len(x) / SR))


if __name__ == "__main__":
    main()

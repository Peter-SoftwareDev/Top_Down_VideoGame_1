"""Synthesize each boss's own fight music: three layers per boss that grow with the fight.

  base   from the moment he walks in
  mid    once he's worn down past two thirds (the Pit Master: Act II)
  high   the last third (the Pit Master: Act III)

  The Gaolwarden     "The Warden's March"   C minor, 84 BPM. A low chant of the condemned and
                     a heavy drum; chains and iron; then a sackbut (old trombone) takes the tune.
  The Sluice Mother  "Lament of the Deep"   A minor, 72 BPM. A SOLO VIOLIN sings over harp and
                     strings, with dripping water; timpani and plucked bass as she weakens; at the
                     end a cello answers the violin and a choir comes in.
  The Forgemaster    "Hammer and Flame"     E Phrygian, 126 BPM. Anvils ring out the rhythm over
                     war drums and driving cellos; brass stabs; then a screaming shawm.
  The Pit Master     "The Grand Finale"     D minor waltz, 3/4 at 150 BPM, a danse macabre. Oom-pah-
                     pah and a fairground organ; the crowd claps and roars; in Act III a frantic
                     FIDDLE takes over.

Every instrument is a small model (see sfx.py and music.py). The violin and cello are bowed
strings: a band-limited sawtooth (the Helmholtz motion of a bowed string) whose brightness
follows the bow pressure, legato glides between notes, a delayed, slightly wandering vibrato,
bow noise, then the instrument body (about fifty resonant modes, with the air and wood
resonances and the "bridge hill" around 2.5 kHz), and a hall.

  python3 tools/audio/boss_music.py           (all four)
  python3 tools/audio/boss_music.py sluice    (just one)
Writes assets/audio/music/boss_<name>_<layer>.ogg.
"""
import os, sys
import numpy as np
from scipy.signal import fftconvolve, lfilter

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
import music
from sfx import SR, N, tt, env, lp, hp, bp, modes, resonators, ks_pluck, thump, white, voice
from music import hz, saw, write_ogg

OUT = music.OUT
TAIL = 5.0


class Track:
    def __init__(self, bpm, bars, per_bar=4):
        self.beat = 60.0 / bpm
        self.bars = bars
        self.per_bar = per_bar
        self.loop = bars * per_bar * self.beat

    def buf(self):
        return np.zeros(N(self.loop + TAIL))

    def at(self, beat):
        return beat * self.beat

    def fold(self, x):
        n = N(self.loop)
        y = x[:n].copy()
        tail = x[n:]
        y[:len(tail)] += tail
        return y


def put(out, x, at):
    i = N(at)
    m = min(len(x), len(out) - i)
    if m > 0:
        out[i:i + m] += x[:m]


# --- Space ---------------------------------------------------------------------------------------
def hall(x, rt60=2.4, wet=0.32, seed=7, bright=3500.0):
    """A synthetic hall: a few early reflections, then a dense exponentially decaying tail.
    Apply it before folding a loop (T.fold(hall(x))), so the reverb of the loop's end carries
    on over its start."""
    rng = np.random.default_rng(seed)
    n = N(rt60 * 1.2)
    t = tt(n)
    ir = rng.standard_normal(n) * np.exp(-6.9 * t / rt60) * np.clip(t / 0.02, 0, 1)
    ir = lp(ir, bright, 1)
    for d, g in ((0.011, 0.5), (0.019, 0.4), (0.027, 0.33), (0.041, 0.25)):
        ir[N(d)] += g * 8
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    w = fftconvolve(x, ir)[:len(x)]
    w *= np.sqrt(np.mean(x ** 2) + 1e-12) / (np.sqrt(np.mean(w ** 2)) + 1e-12)
    return x * (1 - wet) + w * wet


# --- Bowed strings --------------------------------------------------------------------------------
def _body_ir(rng, scale=1.0, n_modes=52):
    """The wooden box: resonant modes with the violin's characteristic humps."""
    n = N(0.12)
    t = tt(n)
    ir = np.zeros(n)
    peaks = [(275, 2.2, 25), (460, 1.6, 22), (550, 1.0, 18), (1050, 0.8, 20), (2400, 1.5, 14), (2900, 1.2, 14), (3300, 0.7, 16)]
    for f, a, q in peaks:
        f *= scale
        ir += a * np.exp(-np.pi * f / q * t) * np.sin(2 * np.pi * f * t)
    for _ in range(n_modes):
        f = np.exp(rng.uniform(np.log(200), np.log(7000))) * scale
        q = rng.uniform(12, 40)
        a = rng.uniform(0.15, 0.6) * (1.0 if f < 4500 else 0.4)
        ir += a * np.exp(-np.pi * f / q * t) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28))
    return ir / (np.max(np.abs(ir)) + 1e-9)


def bowed(rng, notes, beat, total, kind="violin", vib_depth=0.011, legato=0.07, level=1.0):
    """A phrase on a bowed string. notes: (start beat, length in beats, MIDI, loudness 0..1).
    Notes that follow on closely are slurred: the pitch glides and the bow doesn't stop."""
    n = N(total)
    t = tt(n)
    f0 = np.zeros(n)
    amp = np.zeros(n)
    notes = sorted(notes)
    for i, (b, length, m, vel) in enumerate(notes):
        s, e = N(b * beat), N((b + length) * beat)
        e = min(e, n)
        f = hz(m)
        nxt = notes[i + 1] if i + 1 < len(notes) else None
        slur = nxt is not None and abs(nxt[0] - (b + length)) < 0.01
        # Pitch: hold, then glide into the next note if slurred.
        seg = np.full(e - s, f)
        if slur:
            g = min(N(legato), (e - s) // 3)
            if g > 2:
                seg[-g:] = np.exp(np.linspace(np.log(f), np.log(hz(nxt[2])), g))
        f0[s:e] = seg
        # Vibrato: starts after a moment, deepens, and wanders a little in rate and depth.
        L = e - s
        tl = np.arange(L) / SR
        onset = np.clip((tl - 0.16) / 0.35, 0, 1)
        rate = 5.6 + 0.4 * sfx.smooth_noise(rng, L, 1.5)
        vph = 2 * np.pi * np.cumsum(rate) / SR
        depth = vib_depth * (0.6 + 0.4 * min(1.0, length * beat / 1.2)) * (1 + 0.25 * sfx.smooth_noise(rng, L, 2))
        f0[s:e] *= 1 + depth * onset * np.sin(vph + rng.uniform(0, 6.28))
        # The bow: a soft attack, a swell on long notes (messa di voce), a dip on a bow change.
        att = 0.035 if slur or (i > 0 and abs(notes[i - 1][0] + notes[i - 1][1] - b) < 0.01) else 0.08
        swell = 1 + (0.25 * np.sin(np.pi * np.clip(tl / (length * beat), 0, 1)) if length * beat > 0.8 else 0)
        rel = min(0.12, L / SR * 0.3)
        shape = np.clip(tl / att, 0, 1) * np.clip((L / SR - tl) / rel, 0, 1) if not slur else np.clip(tl / att, 0, 1)
        if not slur and i > 0 and abs(notes[i - 1][0] + notes[i - 1][1] - b) < 0.01:
            shape = np.maximum(shape, 0.82)   # A separate bow stroke but no gap: only a small dip.
        amp[s:e] = np.maximum(amp[s:e], vel * swell * shape)
    # Release tails after the last note of each phrase.
    amp = lfilter([1 - 0.9993], [1, -0.9993], amp) * 0.35 + amp * 0.65
    f0 = np.where(f0 > 0, f0, np.maximum.accumulate(np.where(f0 > 0, f0, 1.0)))
    f0 *= 1 + 0.0015 * sfx.smooth_noise(rng, n, 3)          # a player's tiny drift
    ph = 2 * np.pi * np.cumsum(f0) / SR
    # Helmholtz motion: a sawtooth; harder bowing = brighter (shallower spectral tilt).
    src = np.zeros(n)
    tilt = 1.15 - 0.35 * np.clip(amp, 0, 1)
    for k in range(1, 40):
        if np.min(f0) * k > 9000:
            break
        hk = np.where(f0 * k < 9000, 1.0, 0.0)
        src += hk * np.sin(k * ph) / np.power(k, tilt)
    src *= amp
    src += bp(white(rng, n), 2500, 7500) * amp * 0.035          # rosin and bow hair
    body = _body_ir(rng, 1.0 if kind == "violin" else 0.48)
    y = fftconvolve(src, body)[:n]
    y = hp(y, 180 if kind == "violin" else 60)
    return y * level


# --- Other instruments ---------------------------------------------------------------------------
def harp(rng, m, dur=2.5, vel=1.0):
    p = ks_pluck(hz(m), dur, rng, damping=0.9985, bright=0.7)
    return resonators(p, [300, 900, 2200], [3, 4, 5], [0.6, 0.5, 0.25]) * 0.5 + p * 0.6 * vel


def pluck_bass(rng, m, dur=1.2):
    return lp(ks_pluck(hz(m), dur, rng, damping=0.994, bright=0.3), 1500)


def pad(rng, tones, dur, cutoff=1100, att=1.2):
    n = N(dur)
    e = np.clip(tt(n) / att, 0, 1) * np.clip((dur - tt(n)) / 0.8, 0, 1)
    y = np.zeros(n)
    for m in tones:
        for det in (-0.004, 0.0, 0.005):
            vib = 1 + 0.003 * np.sin(2 * np.pi * 5.0 * tt(n) + rng.uniform(0, 6))
            y += saw(hz(m) * (1 + det) * vib, n, rng, 18)
    return lp(y, cutoff) * e * 0.2


def choir(rng, tones, dur, vowel="a", scale=1.0):
    y = np.zeros(N(dur))
    for m in tones:
        for k in range(3):   # three singers a part
            f = hz(m) * (1 + rng.uniform(-0.004, 0.004))
            v = voice(rng, dur, [(0, f), (dur, f)], [(0, vowel), (dur, vowel)],
                      [(0, 0), (0.6, 1), (dur - 0.6, 1), (dur, 0)], scale=scale, oq=0.65, breath=0.1,
                      jitter=0.006, shimmer=0.04, vib=(0.004, 5.0 + rng.uniform(-0.4, 0.4)))
            y[:len(v)] += v
    return y / max(1, len(tones))


def brass(rng, m, dur, vel=1.0):
    """A sackbut (Renaissance trombone): a sawtooth whose filter opens with the breath."""
    n = N(dur + 0.15)
    t = tt(n)
    f = hz(m) * (1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.25) / 0.3, 0, 1))
    src = saw(f, n, rng, 30)
    shape = np.clip(t / 0.05, 0, 1) * np.clip((dur + 0.15 - t) / 0.15, 0, 1)
    cut = 300 + 2200 * vel * np.clip(t / 0.12, 0, 1) * (0.75 + 0.25 * shape)
    y = sfx.tv_lowpass(src, cut)
    y = resonators(y, [520, 1150, 2400], [3, 4, 4], [1.0, 0.7, 0.3]) * 0.5 + y * 0.5
    return y * shape * vel


def drum(rng, big=False, pitch=1.0):
    if big:
        return thump(rng, 1.8, 90 * pitch, 42 * pitch, 0.6) * 1.4 + bp(white(rng, N(1.8)), 60, 500) * env(N(1.8), 0.002, 0.1) * 0.5
    return thump(rng, 0.7, 140 * pitch, 70 * pitch, 0.2) + bp(white(rng, N(0.7)), 200, 1500) * env(N(0.7), 0.001, 0.035) * 0.45


def timpani(rng, m, vel=1.0):
    f = hz(m)
    n = N(2.5)
    return (modes(n, [f, f * 1.5, f * 1.98, f * 2.44], [1, .5, .35, .2], [1.2, .8, .5, .3], rng) * env(n, 0.003, 1.4)
            + bp(white(rng, n), 100, 900) * env(n, 0.001, 0.03) * 0.3) * vel


def anvil(rng, pitch=1.0, vel=1.0):
    n = N(1.6)
    f = 1180 * pitch
    return (modes(n, [f, f * 1.47, f * 2.09, f * 2.76, f * 3.9], [1, .7, .5, .3, .2], [.9, .6, .4, .25, .15], rng)
            * env(n, 0.0005, 0.7) + bp(white(rng, n), 2000, 8000) * env(n, 0.0005, 0.006) * 0.6) * vel


def chains(rng, dur=0.35):
    n = N(dur)
    y = np.zeros(n)
    for _ in range(9):
        k = modes(N(0.12), [rng.uniform(2500, 5500), rng.uniform(5000, 8000)], [1, .5], [.04, .02], rng)
        put(y, k * rng.uniform(0.3, 1.0), rng.uniform(0, dur * 0.8))
    return y


def drip(rng, vel=1.0):
    """A water drop: a short rising Minnaert chirp."""
    n = N(0.12)
    f = np.interp(tt(n), [0, 0.06], [rng.uniform(900, 1500), rng.uniform(1800, 2600)])
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.001, 0.03) * vel


def snare(rng, vel=1.0):
    n = N(0.3)
    return (hp(white(rng, n), 1500) * env(n, 0.001, 0.07) * 0.7 + thump(rng, 0.3, 240, 180, 0.05) * 0.5) * vel


def clap(rng, vel=1.0):
    n = N(0.25)
    y = np.zeros(n)
    for k in range(4):   # many hands, not quite together
        put(y, bp(white(rng, N(0.06)), 900, 3500) * env(N(0.06), 0.001, 0.012), k * 0.006 + rng.uniform(0, 0.004))
    return y * vel


def organ(rng, tones, dur):
    n = N(dur)
    t = tt(n)
    y = np.zeros(n)
    for m in tones:
        for k, a in ((1, 1.0), (2, 0.6), (3, 0.35), (4, 0.25), (6, 0.12), (8, 0.1)):
            y += a * np.sin(2 * np.pi * hz(m) * k * t * (1 + 0.004 * np.sin(2 * np.pi * 6.5 * t)))
    return y * np.clip(t / 0.02, 0, 1) * np.clip((dur - t) / 0.05, 0, 1) * 0.15


def shawm(rng, m, dur):
    return music._shawm(rng, m, dur)


# =================================================================================================
# 1. The Gaolwarden: "The Warden's March"
# =================================================================================================
def warden():
    T = Track(84, 8)
    CH = [(48, (48, 55, 63)), (48, (48, 55, 63)), (44, (44, 51, 60)), (44, (44, 51, 60)),
          (41, (41, 48, 56)), (43, (43, 50, 59)), (48, (48, 55, 63)), (43, (43, 50, 59))]
    rng = np.random.default_rng(11)
    base = T.buf()
    for bar, (root, tones) in enumerate(CH):
        t0 = T.at(bar * 4)
        if bar % 2 == 0:   # The chant of the condemned: low "oo" on root and fifth, two bars at a time.
            put(base, choir(rng, (root - 12, root - 5), T.at(8) + 0.6, "oo", 0.85) * 1.6, t0)
        put(base, drum(rng, big=True), t0)
        put(base, drum(rng, big=True, pitch=1.1) * 0.7, t0 + T.at(2))
        put(base, chains(rng) * 0.5, t0 + T.at(3.5))
    base = T.fold(hall(base, 2.8, 0.3))
    mid = T.buf()
    for bar, (root, tones) in enumerate(CH):
        t0 = T.at(bar * 4)
        for e in range(8):   # Cellos sawing an ostinato on the root, octaves and the fifth.
            m = root - 12 + (0, 12, 7, 12, 0, 12, 7, 10)[e]
            put(mid, bowed(rng, [(0, 0.48, m, 0.9 if e % 2 == 0 else 0.7)], T.beat, 0.6, "cello", vib_depth=0.004), t0 + T.at(e * 0.5))
        for b in (1, 3):   # The keys on his belt, the iron of the cells.
            put(mid, anvil(rng, 0.55 if b == 1 else 0.6, 0.35), t0 + T.at(b))
    mid = T.fold(hall(mid, 2.4, 0.25))
    TUNE = [(0, 2, 60), (2, 1, 63), (3, 1, 62), (4, 1.5, 60), (5.5, .5, 55), (6, 2, 60), (8, 2, 56), (10, 1, 60), (11, 1, 63),
            (12, 3, 62), (15, 1, 60), (16, 2, 65), (18, 1, 63), (19, 1, 62), (20, 2, 67), (22, 1, 65), (23, 1, 62),
            (24, 2, 63), (26, 1, 62), (27, 1, 60), (28, 3, 59), (31, 1, 62)]
    high = T.buf()
    for b, length, m in TUNE:
        put(high, brass(rng, m - 12, length * T.beat * 0.93, 0.9), T.at(b))
        put(high, brass(rng, m - 24, length * T.beat * 0.93, 0.6) * 0.5, T.at(b))
    high = T.fold(hall(high, 2.6, 0.3))
    return T, {"base": base, "mid": mid, "high": high}


# =================================================================================================
# 2. The Sluice Mother: "Lament of the Deep" (the violin)
# =================================================================================================
def sluice():
    T = Track(72, 8)
    CH = [(45, (57, 60, 64)), (41, (53, 57, 60)), (48, (55, 60, 64)), (43, (55, 59, 62)),
          (45, (57, 60, 64)), (38, (50, 53, 57)), (40, (52, 56, 59)), (40, (52, 56, 59))]
    rng = np.random.default_rng(22)
    VIOLIN = [(0, 1.5, 69, .7), (1.5, .5, 72, .75), (2, 2, 76, .9),
              (4, 1.5, 77, .85), (5.5, .5, 76, .75), (6, 1, 74, .75), (7, 1, 72, .7),
              (8, 2, 76, .85), (10, 1.5, 79, .9), (11.5, .5, 77, .8),
              (12, 1, 76, .8), (13, 1, 74, .75), (14, 2, 71, .7),
              (16, 1, 72, .8), (17, 1, 76, .85), (18, 2, 81, 1.0),
              (20, 1.5, 81, .95), (21.5, .5, 79, .85), (22, 1, 77, .85), (23, 1, 74, .8),
              (24, 1.5, 76, .9), (25.5, .5, 77, .85), (26, 1, 76, .8), (27, .5, 74, .75), (27.5, .5, 72, .75),
              (28, 2, 71, .8), (30, 1, 68, .75), (31, 1, 71, .7)]
    base = T.buf()
    for bar, (root, tones) in enumerate(CH):
        t0 = T.at(bar * 4)
        put(base, pad(rng, tones, T.at(4) + 0.8, 900, 1.5) * 0.8, t0)
        arp = [tones[0], tones[1], tones[2], tones[0] + 12, tones[2], tones[1], tones[0] + 12, tones[2] + 12]
        for k, m in enumerate(arp):   # the harp, rippling in eighths
            put(base, harp(rng, m, 2.5, 0.8 if k % 2 == 0 else 0.6) * 0.5, t0 + T.at(k * 0.5) + rng.uniform(0, 0.01))
        for _ in range(2):            # water dripping in the dark
            put(base, drip(rng, rng.uniform(0.15, 0.35)), t0 + rng.uniform(0, T.at(4)))
    violin = bowed(rng, VIOLIN, T.beat, T.loop + TAIL, "violin", vib_depth=0.012) * 1.6
    base += violin
    base = T.fold(hall(base, 3.0, 0.38))
    mid = T.buf()
    for bar, (root, tones) in enumerate(CH):
        t0 = T.at(bar * 4)
        put(mid, timpani(rng, root, 1.0), t0)
        put(mid, timpani(rng, root + 7 if root < 45 else root - 5, 0.6), t0 + T.at(2.5))
        for b in (0, 1, 2, 3):
            put(mid, pluck_bass(rng, root - 12 + (0, 7, 12, 7)[b]) * 0.8, t0 + T.at(b))
    mid = T.fold(hall(mid, 2.6, 0.3))
    CELLO = [(0, 4, 57, .6), (4, 4, 53, .65), (8, 3, 55, .7), (11, 1, 52, .6), (12, 4, 50, .65),
             (16, 2, 57, .75), (18, 2, 60, .8), (20, 4, 62, .8), (24, 4, 59, .75), (28, 2, 56, .7), (30, 2, 52, .65)]
    high = T.buf()
    high += bowed(rng, CELLO, T.beat, T.loop + TAIL, "cello", vib_depth=0.009) * 1.3
    for bar in range(0, 8, 2):
        root, tones = CH[bar]
        put(high, choir(rng, (tones[0], tones[2]), T.at(8) + 0.5, "a", 1.0) * 1.2, T.at(bar * 4))
    high = T.fold(hall(high, 3.0, 0.4))
    return T, {"base": base, "mid": mid, "high": high}


# =================================================================================================
# 3. The Forgemaster: "Hammer and Flame"
# =================================================================================================
def forge():
    T = Track(126, 8)
    CH = [40, 41, 40, 41, 45, 43, 41, 47]   # Em F Em F Am G F B
    TRI = {40: (52, 55, 59), 41: (53, 57, 60), 45: (57, 60, 64), 43: (55, 59, 62), 47: (59, 63, 66)}
    rng = np.random.default_rng(33)
    base = T.buf()
    for bar, root in enumerate(CH):
        t0 = T.at(bar * 4)
        for e in range(8):   # two anvils, hammered in eighths with the accents of a smith's rhythm
            accent = e in (0, 3, 6)
            put(base, anvil(rng, 1.0 if accent else 1.33, 0.9 if accent else 0.4), t0 + T.at(e * 0.5))
        put(base, drum(rng, big=True), t0)
        put(base, drum(rng), t0 + T.at(1.5))
        put(base, drum(rng), t0 + T.at(2))
        put(base, drum(rng, big=bar % 2 == 1) * 0.8, t0 + T.at(3))
        for s in range(16):  # cellos driving sixteenths on the root
            m = root - 12 + (0, 0, 12, 0)[s % 4]
            put(base, bowed(rng, [(0, 0.23, m, 0.85 if s % 4 == 0 else 0.6)], T.beat, 0.3, "cello", vib_depth=0.0), t0 + T.at(s * 0.25))
    base = T.fold(hall(base, 1.8, 0.22))
    mid = T.buf()
    for bar, root in enumerate(CH):
        t0 = T.at(bar * 4)
        for b in (0.5, 1.5, 2.5, 3.5):   # brass stabs on the off-beats
            for m in TRI[root]:
                put(mid, brass(rng, m - 12, T.beat * 0.3, 1.0) * 0.4, t0 + T.at(b))
        put(mid, sfx.whoosh(rng, 0.9, [(0, 300), (0.4, 900), (0.9, 300)], q=1.2) * 0.25, t0 + T.at(2))   # the bellows
    mid = T.fold(hall(mid, 1.8, 0.25))
    TUNE = [(0, 1, 76), (1, .5, 77), (1.5, .5, 76), (2, 2, 71), (4, 1, 77), (5, 1, 76), (6, 2, 74),
            (8, 1, 76), (9, .5, 79), (9.5, .5, 77), (10, 1, 76), (11, 1, 71), (12, 1.5, 72), (13.5, .5, 71), (14, 2, 69),
            (16, 1, 72), (17, 1, 76), (18, 2, 81), (20, 1, 79), (21, 1, 74), (22, 2, 71),
            (24, 1, 72), (25, 1, 71), (26, 1, 69), (27, 1, 72), (28, 2, 71), (30, 1, 75), (31, 1, 78)]
    high = T.buf()
    for b, length, m in TUNE:
        put(high, shawm(rng, m, length * T.beat * 0.9), T.at(b))
    for bar in range(8):
        for k in range(4):   # war-drum roll into each bar's last beat
            put(high, drum(rng, pitch=1.3) * (0.4 + 0.15 * k), T.at(bar * 4 + 3 + k * 0.25))
    high = T.fold(hall(high, 2.0, 0.28))
    return T, {"base": base, "mid": mid, "high": high}


# =================================================================================================
# 4. The Pit Master: "The Grand Finale" (a danse macabre, with the fiddle)
# =================================================================================================
def pitmaster():
    T = Track(150, 16, per_bar=3)
    CH = ["Dm", "Dm", "A", "A", "Dm", "Dm", "Gm", "A", "Bb", "Bb", "Gm", "Gm", "Dm", "A", "Dm", "A"]
    TRI = {"Dm": (50, 53, 57), "A": (45, 49, 52), "Gm": (43, 46, 50), "Bb": (46, 50, 53)}
    rng = np.random.default_rng(44)
    base = T.buf()
    for bar, c in enumerate(CH):
        t0 = T.at(bar * 3)
        tones = TRI[c]
        put(base, pluck_bass(rng, tones[0] - 12, 0.9) * 1.2, t0)                     # oom
        put(base, drum(rng) * 0.7, t0)
        for b in (1, 2):                                                              # pah pah
            put(base, organ(rng, [m + 12 for m in tones], T.beat * 0.7), t0 + T.at(b))
            put(base, clap(rng, 0.5), t0 + T.at(b))
    base = T.fold(hall(base, 2.2, 0.3))
    mid = T.buf()
    for bar, c in enumerate(CH):
        t0 = T.at(bar * 3)
        for e in range(6):
            put(mid, snare(rng, 0.7 if e == 0 else 0.35), t0 + T.at(e * 0.5))
        if bar % 4 == 0:   # The crowd: HEY!
            y = voice(rng, 0.5, [(0, 140), (0.5, 120)], [(0, "e"), (0.5, "e")], [(0, 0), (0.03, 1), (0.35, 0.7), (0.5, 0)],
                      scale=0.95, oq=0.4, breath=0.15, asp_pts=[(0, 1), (0.05, 0)])
            for k in range(5):
                put(mid, y * 0.4, t0 + rng.uniform(0, 0.03))
        for m in TRI[c]:   # brass on the downbeat
            put(mid, brass(rng, m - 12, T.beat * 0.8, 0.9) * 0.3, t0)
    mid = T.fold(hall(mid, 2.0, 0.28))
    # The fiddle: frantic eighths round the chord, a turn at the end of each phrase.
    FIDDLE = []
    for bar, c in enumerate(CH):
        r, third, fifth = (m + 24 for m in TRI[c])
        if bar % 4 == 3:
            FIDDLE += [(bar * 3, 1, fifth, .9), (bar * 3 + 1, .5, third + 1 if c == "A" else third, .85),
                       (bar * 3 + 1.5, .5, third, .85), (bar * 3 + 2, 1, r, .9)]
        else:
            seq = [r + 12, fifth, third, fifth, r + 12, third + 12] if bar % 2 == 0 else [fifth + 12, r + 12, fifth, third, fifth, r + 12]
            FIDDLE += [(bar * 3 + k * 0.5, 0.5, m, .95 if k % 3 == 0 else .75) for k, m in enumerate(seq)]
    high = bowed(rng, FIDDLE, T.beat, T.loop + TAIL, "violin", vib_depth=0.007, legato=0.03) * 1.6
    high = T.fold(hall(high, 2.2, 0.3))
    return T, {"base": base, "mid": mid, "high": high}


BOSSES = {"warden": (warden, (-19, -20, -20)), "sluice": (sluice, (-18, -20, -20)),
          "forge": (forge, (-18.5, -21.5, -21.5)), "pitmaster": (pitmaster, (-18, -20, -19))}


def main(only):
    os.makedirs(OUT, exist_ok=True)
    for name, (fn, levels) in BOSSES.items():
        if only and name not in only:
            continue
        T, layers = fn()
        for (layer, x), lvl in zip(layers.items(), levels):
            path = os.path.join(OUT, "boss_%s_%s.ogg" % (name, layer))
            write_ogg(path, x, lvl)
        print("wrote boss_%s_*.ogg  (%.2f s loop)" % (name, T.loop))


if __name__ == "__main__":
    main(sys.argv[1:])

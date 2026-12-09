"""Synthesize the fight music: four layers that loop together and are mixed live by the game.

Like the sound effects (sfx.py), nothing is sampled: every instrument is a small model.
All four stems are the same 8 bars (96 BPM, 4/4, exactly 20 s) in D minor, over the old dark
cadence i - VII - VI - V (Dm, C, Bb, A), so any mix of them works and they loop seamlessly.

  drone   hurdy-gurdy drone on D and A, a slow swell, a tolling bell   (always: the floor's air)
  drums   frame drums, a big war drum on the downbeats, a shaker      (a wave is on)
  pulse   a plucked bass ostinato and low bowed strings on the chords (they're closing in)
  lead    a shawm (medieval double reed) playing the tune              (the thick of it, a boss)

The game (scripts/Music.gd) plays them in lock-step and fades each layer up or down.

  python3 tools/audio/music.py
Writes assets/audio/music/<layer>.ogg (needs numpy, scipy and ffmpeg with libvorbis).
"""
import os, sys, subprocess, tempfile, wave
import numpy as np

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
from sfx import SR, N, tt, env, lp, hp, bp, modes, resonators, ks_pluck, thump, white

OUT = os.path.join(sfx.ROOT, "assets", "audio", "music")
BPM = 96.0
BEAT = 60.0 / BPM
BARS = 8
LOOP = BARS * 4 * BEAT            # 20 s exactly
TAIL = 4.0                        # Rendered past the end and folded back onto the start.
CHORDS = [("D", 38, (50, 53, 57)), ("D", 38, (50, 53, 57)), ("C", 36, (48, 52, 55)), ("C", 36, (48, 52, 55)),
          ("Bb", 34, (46, 50, 53)), ("Bb", 34, (46, 50, 53)), ("A", 33, (45, 49, 52)), ("A", 33, (45, 49, 52))]
# The tune: (beat, length in beats, MIDI note).
MELODY = [(0, 1, 74), (1, 1, 69), (2, .5, 77), (2.5, .5, 76), (3, 1, 74),
          (4, 1.5, 72), (5.5, .5, 74), (6, 1, 76), (7, 1, 69),
          (8, 1, 76), (9, 1, 79), (10, .5, 77), (10.5, .5, 76), (11, .5, 74), (11.5, .5, 76),
          (12, 2, 72), (14, 1, 67), (15, 1, 72),
          (16, 1, 74), (17, 1, 77), (18, 1.5, 82), (19.5, .5, 81),
          (20, 1, 79), (21, 1, 77), (22, 2, 74),
          (24, 1, 76), (25, 1, 73), (26, .5, 76), (26.5, .5, 77), (27, 1, 76),
          (28, 1, 69), (29, 1, 73), (30, 2, 76)]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def buf():
    return np.zeros(N(LOOP + TAIL))


def put(out, x, at):
    i = N(at)
    m = min(len(x), len(out) - i)
    if m > 0:
        out[i:i + m] += x[:m]


def fold(x):
    """Wrap everything rendered past the loop's end back onto its start: a seamless loop."""
    n = N(LOOP)
    y = x[:n].copy()
    tail = x[n:]
    y[:len(tail)] += tail
    return y


def saw(f, n, rng, harmonics=24, phase=None):
    """A band-limited sawtooth (additive), `f` a number or a per-sample array."""
    f = np.broadcast_to(np.asarray(f, float), (n,))
    ph = 2 * np.pi * np.cumsum(f) / SR + (rng.uniform(0, 2 * np.pi) if phase is None else phase)
    y = np.zeros(n)
    for k in range(1, harmonics + 1):
        if np.max(f) * k >= SR * 0.45:
            break
        y += np.sin(k * ph) / k
    return y


# --- Layers --------------------------------------------------------------------------------------
def loop_bed(x, cross=1.5):
    """A sustained sound rendered a little past the loop: crossfade its overrun into its
    start, so it carries straight on across the loop point (folding would double it)."""
    n, c = N(LOOP), N(cross)
    y = x[:n].copy()
    f = np.linspace(0, 1, c)
    y[:c] = y[:c] * np.sqrt(f) + x[n:n + c] * np.sqrt(1 - f)
    return y


def drone(rng):
    n = N(LOOP + 2.0)
    t = tt(n)
    swell = 0.75 + 0.25 * np.sin(2 * np.pi * t / (LOOP / 2) - np.pi / 2)
    wobble = 1 + 0.004 * np.sin(2 * np.pi * 0.23 * t)
    out = np.zeros(n)
    for m, a in ((38, 1.0), (45, 0.7), (50, 0.35)):
        tone = saw(hz(m) * wobble, n, rng, 14) + 0.5 * saw(hz(m) * 1.003 * wobble, n, rng, 14)
        out += a * tone
    out = resonators(out, [280, 620, 1250], [3, 4, 5], [1.0, 0.6, 0.3]) * 0.3 + lp(out, 700) * 0.7
    # The wheel's buzz, very low.
    out += 0.05 * bp(white(rng, n), 900, 2600) * (0.6 + 0.4 * np.sin(2 * np.pi * 3.2 * t) ** 2)
    out *= swell
    bed = loop_bed(out)
    out = buf()
    out[:len(bed)] = bed
    # A distant bell tolls at the top of the loop and halfway.
    for bar in (0, 4):
        root = CHORDS[bar][1] + 24
        f0 = hz(root)
        b = modes(N(6), [f0, f0 * 2.0, f0 * 2.4, f0 * 3.0, f0 * 4.2], [1, .5, .35, .25, .12], [3.5, 2.2, 1.6, 1.1, .7], rng)
        put(out, b * env(N(6), 0.003, 9) * 0.9, bar * 4 * BEAT)
    return fold(out)


def _frame_drum(rng, big=False):
    if big:
        body = thump(rng, 1.6, 95, 46, 0.55) * 1.4
        skin = bp(white(rng, N(1.6)), 80, 600) * env(N(1.6), 0.002, 0.08) * 0.5
    else:
        body = thump(rng, 0.7, 150, 72, 0.18)
        skin = bp(white(rng, N(0.7)), 200, 1600) * env(N(0.7), 0.001, 0.035) * 0.45
    return body + skin


def _tak(rng):
    n = N(0.25)
    return (bp(white(rng, n), 1200, 5200) * env(n, 0.0008, 0.025) * 0.6
            + modes(n, [640, 1480, 2250], [.5, .3, .2], [.05, .035, .02], rng))


def drums(rng):
    out = buf()
    for bar in range(BARS):
        t0 = bar * 4 * BEAT
        if bar % 4 == 0:
            put(out, _frame_drum(rng, True), t0)
        for b in (0, 1.5, 2):
            put(out, _frame_drum(rng) * (1.0 if b == 0 else 0.75), t0 + b * BEAT + rng.uniform(-0.004, 0.004))
        put(out, _tak(rng), t0 + 3 * BEAT)
        if bar % 4 == 3:   # A fill into the next phrase.
            for k in range(4):
                put(out, _frame_drum(rng) * (0.5 + 0.15 * k), t0 + (3 + k * 0.25) * BEAT)
        for e in range(8):   # Shaker on the eighths, the off-beats stronger.
            n = N(0.08)
            s = hp(white(rng, n), 5000) * env(n, 0.004, 0.018) * (0.16 if e % 2 else 0.09)
            put(out, s, t0 + e * 0.5 * BEAT)
    return fold(out)


def pulse(rng):
    out = buf()
    # Plucked bass: root, root, octave, root on the eighths, with a pick-up into each bar.
    pattern = [0, 0, 12, 0, 7, 0, 12, 10]
    for bar, (_, root, _) in enumerate(CHORDS):
        t0 = bar * 4 * BEAT
        for e, iv in enumerate(pattern):
            m = root + iv + 12
            p = ks_pluck(hz(m), 1.2, rng, damping=0.994, bright=0.35) * (1.0 if e % 2 == 0 else 0.7)
            put(out, lp(p, 1800), t0 + e * 0.5 * BEAT)
    # Low bowed strings holding each chord (two bars each), swelling in.
    for bar in range(0, BARS, 2):
        _, _, tones = CHORDS[bar]
        dur = 8 * BEAT + 0.6
        n = N(dur)
        e = np.clip(tt(n) / 1.2, 0, 1) * np.clip((dur - tt(n)) / 0.6, 0, 1)
        pad = np.zeros(n)
        for m in tones:
            for det in (-0.004, 0.0, 0.005):
                vib = 1 + 0.003 * np.sin(2 * np.pi * 5.0 * tt(n) + rng.uniform(0, 6))
                pad += saw(hz(m) * (1 + det) * vib, n, rng, 18)
        put(out, lp(pad, 1100) * e * 0.25, bar * 4 * BEAT)
    return fold(out)


def _shawm(rng, m, dur):
    n = N(dur + 0.12)
    t = tt(n)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.6 * t) * np.clip((t - 0.18) / 0.3, 0, 1)
    src = saw(hz(m) * vib, n, rng, 30)
    voice = resonators(src, [750, 1250, 2700, 3400], [4, 5, 6, 7], [1.0, 0.9, 0.45, 0.2])
    voice += 0.02 * bp(white(rng, n), 1500, 4000)                    # breath on the reed
    shape = np.clip(t / 0.035, 0, 1) * np.clip((dur + 0.12 - t) / 0.12, 0, 1)
    return voice * shape


def lead(rng):
    out = buf()
    for beat, length, m in MELODY:
        put(out, _shawm(rng, m, length * BEAT * 0.92), beat * BEAT)
    # A second voice a third below on the long notes, for weight.
    for beat, length, m in MELODY:
        if length >= 1.5:
            put(out, _shawm(rng, m - 3 if m % 12 in (2, 9, 4) else m - 4, length * BEAT * 0.92) * 0.45, beat * BEAT)
    return fold(out)


LAYERS = {"drone": (drone, -20.0), "drums": (drums, -16.0), "pulse": (pulse, -19.0), "lead": (lead, -20.0)}


def write_ogg(path, x, rms_db):
    x = hp(np.nan_to_num(x), 30)
    rms = np.sqrt(np.mean(x ** 2)) + 1e-9
    x = x * (10 ** (rms_db / 20) / rms)
    peak = np.max(np.abs(x))
    if peak > 0.95:
        x *= 0.95 / peak
    data = np.clip(x * 32767, -32768, 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "x.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", path], check=True)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, (fn, level) in LAYERS.items():
        rng = np.random.default_rng(sum(map(ord, name)))
        x = fn(rng)
        path = os.path.join(OUT, name + ".ogg")
        write_ogg(path, x, level)
        print("wrote", os.path.relpath(path, sfx.ROOT), "%.1f s" % (len(x) / SR))


if __name__ == "__main__":
    main()

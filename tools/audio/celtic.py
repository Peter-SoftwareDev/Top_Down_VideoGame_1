"""Synthesize "The High Road": a Celtic soundtrack for the wave fights (an Irish / Scottish jig).

The same four layers as the dungeon soundtrack (music.py), so the game mixes them the same way
(scripts/Music.gd); pick it in the pause menu. B minor, 6/8 jig time, a dotted quarter = 88.9 BPM
(an eighth = 0.225 s), 32 bars = 43.2 s, in STEREO. The tune is a real jig in the traditional
AABB form, eight bars a part:

  A1  the whistle has the tune; the fiddle holds a harmony under it
  A2  whistle and fiddle together in unison, each ornamenting in its own way (heterophony)
  B1  the high part: the fiddle leads, the uilleann pipes an octave below; the whistle rests
  B2  everyone: whistle, fiddle and pipes, with a choir underneath

  drone  "the air": soft uilleann-pipe drones on B, a Celtic harp playing the changes in the
         jig's rhythm, and a cello                                      (always)
  drums  the bodhran: a deep goatskin drum played with a tipper in the jig's own rhythm, down and
         up strokes on every eighth, accents on 1 and 4, the left hand changing its pitch; its
         ornaments sit on the eighth / sixteenth grid ("di-di-DUM" triplets on 5 and 6, and
         sixteenth runs into each part). Bones in the B parts, a deep frame drum on the big
         downbeats, and a "Hup!" going into the B part                  (a wave is on)
  pulse  a strummed Irish bouzouki (open, droning voicings), an upright bass, and in the B parts
         cellos driving the eighths                                     (they're closing in)
  lead   the tune                                                       (the thick of it)

Everything plays with the jig's lilt: in each group of three eighths the first is a touch long.

The instruments are models (see the functions below):
  tin whistle   a strong fundamental with harmonics falling ~8 dB an octave (purer in the upper
                octave), breath noise tuned to the note and a wider hiss, a tongued "chiff" on the
                notes that start a beat, slurs elsewhere, and the traditional ornaments: cuts
                (a flick to a note above), taps, rolls (note-cut-note-tap-note across three
                eighths), slides; and it takes a breath at the end of each phrase.
  fiddle        a bowed string (Helmholtz sawtooth, brighter as the bow digs in, through the
                violin body's resonances), Irish style: little vibrato, the third eighth of a
                beat slurred into the next ("into the beat" for the lilt), bow changes with a
                small dip and a little rosin scratch, cuts and rolls like the whistle's.
  uilleann pipes  a double reed on a conical bore: a full, reedy harmonic series, no dynamics
                (the bag keeps the pressure), so it's phrased with cuts and short silences.
  bodhran       a circular membrane (its inharmonic modes), struck in the middle for the deep
                note or near the rim for the high one, the tension spike at each stroke, the
                left hand raising the pitch and damping it, the tipper's click.
  harp, bouzouki, bass  plucked strings (Karplus-Strong) through their bodies.

  python3 tools/audio/celtic.py            (writes assets/audio/music/celtic_<layer>.ogg)
  python3 tools/audio/celtic.py demo DIR   (also writes demo mixes to DIR)
"""
import os, sys, subprocess, tempfile, wave
import numpy as np
from scipy.signal import fftconvolve, lfilter

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
import music
import boss_music as B
from sfx import SR, N, tt, env, lp, hp, bp, modes, resonators, ks_pluck, white, voice
from music import hz, saw
from boss_music import Track, TAIL

E = 0.225                              # one eighth note, seconds
T = Track(60.0 / E, 32, per_bar=6)     # a "beat" here is an eighth; the loop is 43.2 s exactly
LILT = (0.0, 1.09, 2.03, 3.0)          # where the eighths of each beat fall (the first is long)


def lt(e):
    """Time (s) of eighth `e` (fractions for sixteenths), with the jig's lilt."""
    g = np.floor(e / 3.0)
    return float((3 * g + np.interp(e - 3 * g, (0, 1, 2, 3), LILT)) * E)


# --- Harmony and the tune ---------------------------------------------------------------------------
SCALE = (11, 1, 2, 4, 6, 7, 9)          # B minor
TONES = {"Bm": (11, 2, 6), "D": (2, 6, 9), "A": (9, 1, 4), "G": (7, 11, 2), "Em": (4, 7, 11)}
CHORDS = (["Bm", "Bm", "A", "A", "Bm", "G", "A", ("A", "Bm")] +          # A1
          ["Bm", "D", "A", "A", "Bm", "Em", "A", ("A", "Bm")] +          # A2
          ["Bm", "A", "G", "A", "Bm", "D", ("G", "A"), "Bm"] +           # B1
          ["Bm", "A", "G", "A", "G", "D", ("G", "A"), "Bm"])             # B2


def chord_at(e):
    c = CHORDS[int(e // 6) % 32]
    return c if isinstance(c, str) else c[0 if e % 6 < 3 else 1]


def pc_at_or_above(pc, lo):
    m = lo
    while m % 12 != pc:
        m += 1
    return m


# (eighth, length in eighths, MIDI, ornament): r roll, c cut, s slide.
A_PART = [(0, 3, 83, "r"), (3, 1, 83, "c"), (4, 1, 81, ""), (5, 1, 78, ""),
          (6, 1, 74, ""), (7, 1, 76, ""), (8, 1, 78, ""), (9, 2, 81, "c"), (11, 1, 78, ""),
          (12, 3, 76, "r"), (15, 1, 76, "c"), (16, 1, 74, ""), (17, 1, 76, ""),
          (18, 1, 81, ""), (19, 1, 76, ""), (20, 1, 81, ""), (21, 2, 85, "c"), (23, 1, 81, ""),
          (24, 3, 83, "r"), (27, 1, 83, "c"), (28, 1, 85, ""), (29, 1, 86, ""),
          (30, 2, 88, "s"), (32, 1, 86, ""), (33, 1, 83, ""), (34, 1, 79, ""), (35, 1, 83, ""),
          (36, 2, 85, "c"), (38, 1, 81, ""), (39, 1, 76, ""), (40, 1, 81, ""), (41, 1, 85, ""),
          (42, 1, 86, ""), (43, 1, 85, ""), (44, 1, 81, ""), (45, 2, 83, "c"), (47, 1, 78, "")]
# The second time through, a player varies it: "BcB" instead of the first roll, and the
# second ending lands on a long B.
A_VAR = {0: [(0, 1, 83, ""), (1, 1, 85, ""), (2, 1, 83, "")],
         24: [(24, 1, 83, ""), (25, 1, 81, ""), (26, 1, 83, "")],
         45: [(45, 3, 83, "r")]}
B_PART = [(0, 1, 86, ""), (1, 1, 83, ""), (2, 1, 86, ""), (3, 2, 90, "c"), (5, 1, 86, ""),
          (6, 1, 88, ""), (7, 1, 85, ""), (8, 1, 88, ""), (9, 2, 93, "s"), (11, 1, 88, ""),
          (12, 2, 91, "c"), (14, 1, 90, ""), (15, 1, 88, ""), (16, 1, 86, ""), (17, 1, 83, ""),
          (18, 1, 85, ""), (19, 1, 81, ""), (20, 1, 76, ""), (21, 3, 81, "r"),
          (24, 1, 86, ""), (25, 1, 83, ""), (26, 1, 86, ""), (27, 2, 90, "c"), (29, 1, 86, ""),
          (30, 2, 93, "c"), (32, 1, 90, ""), (33, 1, 86, ""), (34, 1, 90, ""), (35, 1, 93, ""),
          (36, 1, 91, ""), (37, 1, 90, ""), (38, 1, 88, ""), (39, 2, 85, "c"), (41, 1, 81, ""),
          (42, 1, 83, ""), (43, 1, 86, ""), (44, 1, 85, ""), (45, 3, 83, "r")]
B_END = {45: [(45, 2, 83, "c"), (47, 1, 78, "")]}      # the last bar leads back to the top


def part(notes, offset, var=None):
    out = []
    skip = set()
    if var:
        for k, repl in var.items():
            for n_ in notes:
                if n_[0] >= k and n_[0] < k + sum(r[1] for r in repl):
                    skip.add(n_[0])
    for n_ in notes:
        if n_[0] not in skip:
            out.append(n_)
    if var:
        for repl in var.values():
            out += repl
    return [(e + offset, l, m, o) for e, l, m, o in sorted(out)]


A1 = part(A_PART, 0)
A2 = part(A_PART, 48, A_VAR)
B1 = part(B_PART, 96)
B2 = part(B_PART, 144, B_END)


def upper(m, scale=SCALE):
    """The cut's note: the scale note two steps up (a flick of the finger above)."""
    k = 0
    x = m
    while k < 2:
        x += 1
        if x % 12 in scale:
            k += 1
    return x


def lower(m, scale=SCALE):
    x = m - 1
    while x % 12 not in scale:
        x -= 1
    return x


class Style:
    """How a piece's tune is played: where its units fall in time (`at`: unit -> seconds, with
    any lilt or swing), how its bar is grouped into beats (the jig: (3, 3) eighths; 7/8 as
    (2, 2, 3)), its scale (for the ornaments' notes) and how many units a phrase lasts (the
    whistle breathes at the end of each)."""

    def __init__(self, at, groups, scale, phrase):
        self.at = at
        self.groups = tuple(groups)
        self.bar = sum(groups)
        self.starts = tuple(int(sum(groups[:i])) for i in range(len(groups)))
        self.scale = scale
        self.phrase = phrase

    def _pos(self, e):
        """(index of the beat group, how far into it) for unit e."""
        x = e % self.bar
        g = max(i for i, s0 in enumerate(self.starts) if s0 <= x + 1e-9)
        return g, x - self.starts[g]

    def onbeat(self, e):
        return abs(self._pos(e)[1]) < 1e-9

    def accent(self, e):
        g, off = self._pos(e)
        if off < 1e-9:
            return 1.0 if g == 0 else 0.92
        return 0.8 if off <= 1 + 1e-9 else 0.86

    def breath(self, e):
        q = e / self.phrase
        return abs(q - round(q)) < 1e-9


JIG = Style(lt, (3, 3), SCALE, 24)


# --- Stereo plumbing -------------------------------------------------------------------------------
def sbuf(track=None):
    return np.zeros((N((track or T).loop + TAIL), 2))


def put(out, x, at, pan=0.0, gain=1.0, loop=None):
    """Mix mono `x` into stereo `out` at time `at`, panned (-1 left .. 1 right, equal power)."""
    i = N(at)
    if i < 0:
        i += N(loop or T.loop)  # just before the top of the loop: it belongs at the end
    m = min(len(x), len(out) - i)
    if m <= 0:
        return
    a = (pan + 1) * np.pi / 4
    out[i:i + m, 0] += x[:m] * np.cos(a) * gain
    out[i:i + m, 1] += x[:m] * np.sin(a) * gain


def stereo_hall(x, rt60=2.4, wet=0.3, seed=7, bright=4200.0, pre=0.018):
    """A hall with a different (decorrelated) tail in each ear. Apply it before folding."""
    rng = np.random.default_rng(seed)
    n = N(rt60 * 1.2)
    t = tt(n)
    mono = x.mean(axis=1)
    out = x * (1 - wet)
    wets = []
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-6.9 * t / rt60) * np.clip((t - pre) / 0.03, 0, 1)
        ir = lp(ir, bright, 1)
        for d in rng.uniform(0.008, 0.045, 6):
            ir[N(d)] += rng.uniform(2, 5) * rng.choice((-1, 1))
        ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
        wets.append(fftconvolve(mono + 0.35 * x[:, ch], ir)[:len(x)])
    w = np.stack(wets, axis=1)
    w *= np.sqrt(np.mean(x ** 2) + 1e-12) / (np.sqrt(np.mean(w ** 2)) + 1e-12)
    return out + w * wet


def loop_bed(x, cross=1.5, loop=None):
    """A sustained sound rendered past the loop: crossfade its overrun into its start."""
    nl, c = N(loop or T.loop), N(cross)
    y = x[:nl].copy()
    f = np.linspace(0, 1, c)
    y[:c] = y[:c] * np.sqrt(f) + x[nl:nl + c] * np.sqrt(1 - f)
    return y


def rumble_cut(x):
    """Take out anything below 30 Hz."""
    return hp(np.nan_to_num(x), 30, 2) if x.ndim == 1 else np.stack([hp(x[:, c], 30) for c in range(2)], axis=1)


def write_ogg(path, x, rms_db, filtered=False):
    x = x if filtered else rumble_cut(x)
    rms = np.sqrt(np.mean(x ** 2)) + 1e-9
    x = x * (10 ** (rms_db / 20) / rms)
    peak = np.max(np.abs(x))
    if peak > 0.95:
        x *= 0.95 / peak
    data = np.clip(x * 32767, -32768, 32767).astype(np.int16)
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, "x.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", path], check=True)


# --- Melodic lines: pitch and breath/bow ------------------------------------------------------------
def _pitch_line(steps, n, tau):
    """steps: (sample, MIDI) changes, held until the next. Smoothed (fingers take a moment)."""
    steps = sorted(steps)
    idx = np.array([max(0, min(n - 1, s)) for s, _ in steps])
    val = np.array([m for _, m in steps], float)
    pos = np.searchsorted(idx, np.arange(n), side="right") - 1
    m = val[np.clip(pos, 0, len(val) - 1)]
    a = np.exp(-1.0 / (tau * SR))
    m = lfilter([1 - a], [1, -a], m - m[0]) + m[0]
    return 440.0 * 2 ** ((m - 69) / 12.0)


def _performance(rng, notes, n, kind, st=JIG):
    """Turn (eighth, length, MIDI, ornament) into pitch steps, a level curve and articulation
    events, the way a whistler, a fiddler or a piper plays them."""
    steps, level, events = [], np.zeros(n), []
    notes = sorted(notes)
    jit = {"whistle": 0.006, "fiddle": 0.009, "pipes": 0.004}[kind]
    starts = [max(0.0, st.at(e) + rng.normal(0, jit)) for e, _, _, _ in notes]
    for i, (e, length, m, orn) in enumerate(notes):
        t0 = starts[i]
        nxt = notes[i + 1] if i + 1 < len(notes) else None
        joined = nxt is not None and abs(nxt[0] - (e + length)) < 1e-6
        t1 = starts[i + 1] if joined else st.at(e + length) - 0.03
        if kind == "whistle" and st.breath(e + length):
            t1 -= 0.09                          # a breath at the end of each phrase
        s, s1 = N(t0), N(t1)
        if s1 <= s:
            continue
        m = m + rng.normal(0, 0.03)             # a few cents out, like any player
        steps.append((s, m))
        # Ornaments are always grace notes: in time, not stealing the beat.
        cut = 0.022 if kind != "fiddle" else 0.03
        if orn == "c" or (kind == "pipes" and st.onbeat(e) and orn == ""):
            steps += [(s, upper(round(m), st.scale)), (s + N(cut), m)]
        if orn == "r" and length >= 3:
            for k, o in ((1, upper(round(m), st.scale)), (2, lower(round(m), st.scale))):
                g = N(st.at(e + k * length / 3.0) - t0) + s
                steps += [(g, o), (g + N(cut), m)]
                events.append(("finger", g))
        if orn == "s":
            for j in range(1, 7):
                steps.append((s + N(0.012 * (j - 1)), m - 1.6 * (1 - j / 6)))
        # How strongly each note is played: the lilt's accents on 1 and 4.
        acc = st.accent(e)
        if kind == "pipes":
            acc = 1.0                           # the bag gives no dynamics
        reg = 1.0 + 0.012 * (m - 81) if kind == "whistle" else 1.0
        tl = np.arange(s1 - s) / SR
        dur = (s1 - s) / SR
        swell = 1 + (0.12 * np.sin(np.pi * np.clip(tl / dur, 0, 1)) if dur > 0.4 else 0)
        level[s:s1] = np.maximum(level[s:s1], acc * reg * swell)
        # Articulation: tongue / new bow / pipe chanter closed, or slurred straight on.
        prev = notes[i - 1] if i > 0 else None
        follows = prev is not None and abs(prev[0] + prev[1] - e) < 1e-6
        same = follows and prev[2] == notes[i][2]
        if kind == "whistle":
            sep = (not follows) or (st.onbeat(e) and orn != "c" and rng.random() < 0.85) or (same and orn != "c")
        elif kind == "fiddle":
            into = prev is not None and prev[1] == 1 and st.onbeat(prev[0] + prev[1]) and not st.onbeat(prev[0])
            sep = (not follows) or not into or same and orn != "c"
        else:
            sep = (not follows) or (not st.onbeat(e) and rng.random() < 0.35)
        events.append(("sep" if sep else "slur", s, s1))
    if not steps:
        steps = [(0, 74)]
    return steps, level, events


def _articulate(rng, level, events, kind):
    n = len(level)
    mask = np.ones(n)
    noise_at = []
    for ev in events:
        if ev[0] == "finger":
            g = ev[1]
            mask[g:g + N(0.012)] *= 0.82
            continue
        k, s, s1 = ev
        if k == "sep":
            gap = {"whistle": 0.016, "fiddle": 0.012, "pipes": 0.03}[kind]
            att = {"whistle": 0.007, "fiddle": 0.02, "pipes": 0.004}[kind]
            floor = {"whistle": 0.0, "fiddle": 0.45, "pipes": 0.0}[kind]
            g = N(gap)
            a0 = max(0, s - g)
            mask[a0:s] = np.minimum(mask[a0:s], np.linspace(1, floor, s - a0))
            ra = N(att)
            mask[s:s + ra] = np.minimum(mask[s:s + ra], np.linspace(floor, 1, len(mask[s:s + ra])))
            noise_at.append(s)
        else:
            mask[s:s + N(0.008)] *= 0.88
    y = level * mask
    a = np.exp(-1.0 / (0.002 * SR))
    y = lfilter([1 - a], [1, -a], y)
    return y, noise_at


def whistle(rng, notes, total, st=JIG, low=False):
    """A tin whistle in D playing `notes` (see _performance). low: the low whistle, an octave
    down: a wide bore, hollow and breathy, with a slow singer's vibrato on long notes."""
    n = N(total)
    steps, level, events = _performance(rng, notes, n, "whistle", st)
    f0 = _pitch_line(steps, n, 0.0025)
    amp, tongued = _articulate(rng, level, events, "whistle")
    amp *= 1 + 0.035 * sfx.smooth_noise(rng, n, 2.5)              # the breath is never quite steady
    t = tt(n)
    # A breath vibrato on long notes only (traditional players use very little).
    if low:
        held = np.zeros(n)
        for ev in events:
            if ev[0] != "finger" and (ev[2] - ev[1]) / SR > 0.5:
                seg = np.arange(ev[2] - ev[1]) / SR
                held[ev[1]:ev[2]] = np.clip((seg - 0.35) / 0.5, 0, 1)
        f0 = f0 * (1 + 0.0045 * held * np.sin(2 * np.pi * 5.0 * t + 0.4 * sfx.smooth_noise(rng, n, 1)))
        amp = amp * (1 + 0.06 * held * np.sin(2 * np.pi * 5.0 * t + 1.2))
    ph = 2 * np.pi * np.cumsum(f0) / SR
    high = np.clip((f0 - hz(84)) / (hz(96) - hz(84)), 0, 1)       # second octave: purer
    tilt = 1.45 + 0.45 * high - 0.25 * np.clip(amp, 0, 1.2)       # ~8 dB/octave roll-off
    if low:
        tilt = tilt + 0.35
    tone = np.zeros(n)
    for k in range(1, 7):
        tone += np.where(f0 * k < SR * 0.45, 1.0, 0.0) * np.sin(k * ph + 0.3 * k) / np.power(k, tilt * 1.33)
    # Breath: noise tuned to the note (the jet's turbulence in the bore) and a wider hiss.
    hiss = bp(white(rng, n), 1800, 9000) * 0.035
    tuned = sfx.tv_bandpass(white(rng, n), f0, 9.0) * 0.11 + sfx.tv_bandpass(white(rng, n), f0 * 2, 9.0) * 0.04
    if low:
        tuned *= 1.7
        hiss *= 0.6
    y = (tone + tuned + hiss) * amp
    # The tongue's "chiff": a short noisy burst and a flash of the octave as the note speaks.
    chiff = np.zeros(n)
    for s in tongued:
        k_ = N(0.03)
        burst = bp(white(rng, k_), 1500, 8000) * env(k_, 0.001, 0.007) * 0.22
        octv = np.sin(2 * ph[s:s + k_]) * env(len(ph[s:s + k_]), 0.002, 0.012) * 0.25
        chiff[s:s + len(octv)] += (burst[:len(octv)] + octv) * level[s]
    y += chiff * (0.6 if low else 1.0)
    return hp(y, 160 if low else 350)


def fiddle(rng, notes, total, drone=None, vib=0.0035, st=JIG, bright=0.0):
    """An Irish fiddle. drone: an optional (eighth, length, MIDI) list of open-string notes bowed
    with the tune (double stops)."""
    n = N(total)
    steps, level, events = _performance(rng, notes, n, "fiddle", st)
    f0 = _pitch_line(steps, n, 0.005)
    amp, bows = _articulate(rng, level, events, "fiddle")
    t = tt(n)
    # A little vibrato, only on longer notes and only after the note has settled.
    long_ = np.zeros(n)
    for ev in events:
        if ev[0] != "finger" and (ev[2] - ev[1]) / SR > 0.4:
            seg = np.arange(ev[2] - ev[1]) / SR
            long_[ev[1]:ev[2]] = np.clip((seg - 0.2) / 0.25, 0, 1)
    f0 = f0 * (1 + vib * long_ * np.sin(2 * np.pi * 5.8 * t))
    f0 *= 1 + 0.0012 * sfx.smooth_noise(rng, n, 3)

    def bowed_src(f, a):
        ph = 2 * np.pi * np.cumsum(f) / SR
        tilt = 1.2 - 0.38 * np.clip(a, 0, 1.2) - bright      # bright: sul ponticello, by the bridge
        s_ = np.zeros(n)
        for k in range(1, 36):
            s_ += np.where(f * k < 9500, 1.0, 0.0) * np.sin(k * ph) / np.power(k, tilt)
        return s_ * a

    src = bowed_src(f0, amp)
    if drone:
        dsteps, dlev, devs = _performance(rng, [(e, l, m, "") for e, l, m in drone], n, "fiddle", st)
        damp, _ = _articulate(rng, dlev, devs, "fiddle")
        src += bowed_src(_pitch_line(dsteps, n, 0.005), damp * amp * 0.16)
    src += bp(white(rng, n), 2500, 7500) * amp * 0.03                 # rosin and bow hair
    for s in bows:                                                    # the bow biting at a change
        k_ = N(0.02)
        put1(src, bp(white(rng, k_), 1200, 6000) * env(k_, 0.001, 0.006) * 0.12 * level[s], s)
    y = fftconvolve(src, B._body_ir(rng, 1.0))[:n]
    return hp(y, 190) * 0.107          # calibrated: the same loudness as the whistle, note for note


def pipes(rng, notes, total, st=JIG):
    """The uilleann pipes' chanter: a double reed in a conical bore."""
    n = N(total)
    steps, level, events = _performance(rng, notes, n, "pipes", st)
    f0 = _pitch_line(steps, n, 0.0015)
    amp, _ = _articulate(rng, level, events, "pipes")
    amp *= 1 + 0.006 * sfx.smooth_noise(rng, n, 4)                 # the arm on the bag
    ph = 2 * np.pi * np.cumsum(f0) / SR
    src = np.zeros(n)
    for k in range(1, 30):
        src += np.where(f0 * k < 7500, 1.0, 0.0) * np.sin(k * ph) / k ** 0.85
    src += bp(white(rng, n), 2000, 6000) * 0.04                     # reed buzz
    y = resonators(src, [1050, 1750, 2900, 4100], [4, 5, 6, 6], [1.0, 0.7, 0.45, 0.2]) * 0.6 + lp(src, 3000) * 0.4
    return hp(y * amp, 220) * 0.68     # calibrated to the whistle


def put1(out, x, i):
    m = min(len(x), len(out) - i)
    if m > 0:
        out[i:i + m] += x[:m]


# --- Accompaniment instruments -----------------------------------------------------------------------
def harp(rng, m, dur=2.2, vel=1.0):
    """A Celtic (lever) harp: a long-ringing plucked string, warm, in a small box."""
    p = ks_pluck(hz(m), dur, rng, damping=0.9988, bright=0.55)
    p *= np.clip((dur - tt(len(p))) / 0.3, 0, 1)
    y = resonators(p, [220, 640, 1500, 2700], [3, 4, 5, 5], [0.5, 0.45, 0.3, 0.15]) * 0.5 + p * 0.65
    return lp(y, 6000) * vel


def bouzouki(rng, tones, down=True, vel=1.0, ring=1.0):
    """One strum across paired steel courses (the low courses in octaves). A short `ring` is a
    damped "chop"."""
    dur = ring + 0.25
    y = np.zeros(N(dur))
    order = tones if down else tones[::-1]
    for k, m in enumerate(order):
        pairs = ((0, 0.75), (12, 0.45)) if m < 55 else ((0, 0.75), (0.08, 0.6))
        for octv, a in pairs:
            p = ks_pluck(hz(m + octv), dur, rng, damping=0.9975, bright=0.8 if down else 0.65)
            put1(y, p * a, N(k * (0.011 if down else 0.008) + rng.uniform(0, 0.003)))
    y *= np.clip((dur - tt(len(y))) / 0.25, 0, 1) * np.clip((ring + 0.04 - tt(len(y))) / 0.04 + 1, 0, 1)
    y = resonators(y, [190, 420, 1150, 2500], [4, 5, 6, 6], [0.8, 0.6, 0.4, 0.2]) * 0.4 + y * 0.6
    return hp(y, 110) * vel


def cello(rng, notes, total, vib=0.004, legato=0.03):
    """The boss tracks' bowed cello (boss_music.bowed; notes in seconds), calibrated to sit with
    the plucked instruments here."""
    return B.bowed(rng, notes, 1.0, total, "cello", vib_depth=vib, legato=legato) * 0.0045


def upright_bass(rng, m, dur, vel=1.0):
    p = ks_pluck(hz(m), dur + 0.3, rng, damping=0.9965, bright=0.3)
    p *= np.clip((dur + 0.3 - tt(len(p))) / 0.15, 0, 1)
    y = resonators(p, [75, 150, 420], [3, 4, 5], [0.6, 0.45, 0.2]) * 0.5 + p
    thumb = bp(white(rng, N(0.03)), 300, 1500) * env(N(0.03), 0.001, 0.006) * 0.15
    y[:len(thumb)] += thumb
    return lp(y, 1100) * vel


# Circular membrane modes (ratios to the fundamental) and how strongly a stroke at the centre
# or near the rim excites each.
MEMBRANE = np.array([1.0, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501, 3.600, 3.652])
CENTRE = np.array([1.0, 0.12, 0.05, 0.55, 0.03, 0.18, 0.02, 0.08, 0.25, 0.02])
RIM = np.array([0.25, 0.8, 0.75, 0.25, 0.65, 0.45, 0.55, 0.3, 0.15, 0.35])


def bodhran(rng, where=0.0, press=0.0, vel=1.0, down=True):
    """One tipper stroke. where: 0 = the middle of the skin (the deep note) .. 1 = by the rim
    (the high, dry one). press: how hard the left hand presses the back of the skin (raises the
    pitch, shortens the ring)."""
    dur = 0.7
    n = N(dur)
    t = tt(n)
    f1 = 74 * (1 + 0.55 * press) * rng.uniform(0.98, 1.02)
    f = f1 * (1 + 0.07 * vel * np.exp(-t / 0.025))                 # the tension spike of the blow
    w = CENTRE * (1 - where) + RIM * where
    damp = (0.28 - 0.17 * press) * (1 - 0.55 * where)
    y = np.zeros(n)
    ph = 2 * np.pi * np.cumsum(f) / SR
    for r, a in zip(MEMBRANE, w):
        d = damp / (r ** 0.6)
        y += a * np.exp(-t / d) * np.sin(r * ph + rng.uniform(0, 6.28))
    y *= np.clip(t / 0.0015, 0, 1)
    click = bp(white(rng, N(0.012)), 1200, 6500) * env(N(0.012), 0.0003, 0.0025) * (0.35 + 0.3 * where)
    knock = modes(N(0.02), [950, 2100], [0.5, 0.25], [0.006, 0.004], rng)    # the tipper's wood
    skin = bp(white(rng, N(0.06)), 120, 1400) * env(N(0.06), 0.0008, 0.012) * 0.35
    y[:len(click)] += click
    y[:len(knock)] += knock * 0.4
    y[:len(skin)] += skin
    return y * vel * (1.0 if down else 0.9)


def deep_drum(rng, vel=1.0):
    """A big frame drum on the big downbeats."""
    n = N(1.6)
    t = tt(n)
    f = 52 * (1 + 0.1 * np.exp(-t / 0.04))
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = sum(a * np.exp(-t / d) * np.sin(r * ph) for r, a, d in ((1, 1.0, 0.55), (1.594, 0.3, 0.25), (2.296, 0.25, 0.18)))
    y += bp(white(rng, n), 60, 700) * env(n, 0.002, 0.05) * 0.4
    return y * np.clip(t / 0.003, 0, 1) * vel


def bones(rng, vel=1.0):
    n = N(0.06)
    y = modes(n, [rng.uniform(2100, 2500), rng.uniform(3600, 4200), 5300], [1, .6, .3], [.012, .008, .005], rng)
    return (y + bp(white(rng, n), 2500, 9000) * env(n, 0.0003, 0.002) * 0.5) * vel


def hup(rng):
    """A player's shout into the next part."""
    d = 0.42
    return voice(rng, d, [(0, 190), (0.12, 215), (d, 150)], [(0, "uh"), (d, "uh")],
                 [(0, 0), (0.05, 1.0), (0.22, 0.7), (d, 0)], scale=1.0, oq=0.45, breath=0.08, rough=0.08,
                 asp_pts=[(0, 0.9), (0.06, 0.0), (d, 0)])


def pipe_drones(rng, n, detune=0.0):
    """The uilleann pipes' drones (bass, baritone, tenor, all on B): reeds on cylindrical bores,
    so the odd harmonics dominate; a slow warble where they beat."""
    t = tt(n)
    y = np.zeros(n)
    for m, a, beat in ((35, 0.8, 0.0), (47, 1.0, 0.11), (59, 0.55, -0.17)):
        f = hz(m) * (1 + detune) * (1 + beat / hz(m) + 0.0004 * sfx.smooth_noise(rng, n, 0.3))
        ph = 2 * np.pi * np.cumsum(f) / SR + rng.uniform(0, 6.28)
        for k in range(1, 26):
            if hz(m) * k > 6000:
                break
            y += a * np.sin(k * ph) / k * (1.0 if k % 2 else 0.35)
    y = resonators(y, [480, 1100, 2300], [3, 4, 5], [0.7, 0.5, 0.25]) * 0.5 + lp(y, 1500) * 0.5
    return y * (0.9 + 0.1 * np.sin(2 * np.pi * t / (T.loop / 2)))


# --- Layers ------------------------------------------------------------------------------------------
def layer_drone(rng):
    out = sbuf()
    nl = N(T.loop + 2.0)
    for pan, dt in ((-0.55, -0.0004), (0.55, 0.0005)):             # two sets of drones, wide
        bed = loop_bed(pipe_drones(rng, nl, dt), 1.5) * 0.028
        put(out, bed, 0, pan)
    # The harp: bass on 1 (and 4), the right hand rolling the chord up and down in eighths.
    for bar in range(T.bars):
        sec = bar // 8
        for k in range(6):
            e = bar * 6 + k
            c = chord_at(e)
            pcs = TONES[c]
            root = pc_at_or_above(pcs[0], 43)
            ladder = sorted(pc_at_or_above(p, 59) for p in pcs) + [pc_at_or_above(pcs[0], 71)]
            if k in (0, 3):
                if k == 0 or sec >= 1:
                    m = root if k == 0 else root + 7
                    put(out, harp(rng, m, 2.4, 0.95), lt(e) + rng.uniform(0, 0.006), -0.35)
            fig = (0, 1, 2, 3, 2, 1) if bar % 2 == 0 else (3, 2, 1, 2, 1, 0)
            if sec == 0 and k in (1, 4) and bar % 4 != 3:
                continue                                              # A1 is sparer
            m = ladder[fig[k]]
            v = (0.75 if k in (0, 3) else 0.55) * rng.uniform(0.9, 1.05)
            put(out, harp(rng, m, 1.8, v), lt(e) + rng.uniform(0, 0.008), float(np.clip((m - 64) / 20, -0.3, 0.6)))
    # A cello holding the bass line, one bowed note a bar, swelling.
    cel = []
    for bar in range(T.bars):
        c = CHORDS[bar]
        name = c if isinstance(c, str) else c[0]
        cel.append((bar * 6 * E, 6 * E, pc_at_or_above(TONES[name][0], 43), 0.5))
    put(out, cello(rng, cel, T.loop + TAIL, 0.005, 0.15) * 0.3, 0, -0.2)
    return T.fold(stereo_hall(out, 2.8, 0.34, seed=3))


# Bodhran patterns for one bar, on sixteenths (12 slots): B deep (middle of the skin), b a
# softer deep note, T high (pressed, by the rim), t a light high stroke, g a ghost, . nothing.
GROOVES = {
    "plain":   "B.g.t.B.g.t.",
    "lift":    "B.g.T.b.g.T.",
    "trip":    "B.g.t.B.ttT.",     # di-di-DUM: the jig triplet on 5 and 6
    "press":   "B.t.T.b.tTt.",
    "fill":    "B.g.T.TtTtTt",     # sixteenths into the next part
    "fill2":   "B.ttT.BtTtTt",
    "sparse":  "B.....b...t.",
}
FORM = (["sparse", "plain", "plain", "trip", "plain", "lift", "plain", "fill"] +
        ["plain", "lift", "plain", "trip", "plain", "lift", "trip", "fill2"] +
        ["lift", "press", "lift", "trip", "lift", "press", "trip", "fill"] +
        ["lift", "press", "lift", "trip", "press", "lift", "trip", "fill2"])


def layer_drums(rng):
    out = sbuf()
    for bar, g in enumerate(FORM):
        pat = GROOVES[g]
        busy = bar >= 16
        for slot, ch in enumerate(pat):
            if ch == ".":
                continue
            e = bar * 6 + slot / 2.0
            down = slot % 4 == 0 or slot % 2 == 1                 # the tipper alternates down / up
            kind = {"B": (0.05, 0.0, 1.0), "b": (0.1, 0.1, 0.7), "T": (0.75, 0.75, 0.72),
                    "t": (0.7, 0.45, 0.42), "g": (0.55, 0.2, 0.22)}[ch]
            where, press, vel = kind
            # The left hand moves through the bar: in the B parts it presses for a higher song.
            press = min(1.0, press + (0.15 if busy and ch in "Tt" else 0) + rng.uniform(-0.05, 0.05))
            if g.startswith("fill") and slot >= 6:
                vel *= 0.75 + 0.05 * (slot - 6)                     # the run grows into the downbeat
            put(out, bodhran(rng, where, press, vel * rng.uniform(0.92, 1.05), down),
                lt(e) + rng.normal(0, 0.003), -0.08)
        if bar % 8 == 0:
            put(out, deep_drum(rng, 0.6 if bar else 0.5), lt(bar * 6), 0.0)
        if busy and bar % 2 == 0 and bar % 8:
            put(out, deep_drum(rng, 0.3), lt(bar * 6), 0.0)
        if busy:                                                    # bones in the B parts
            for k in range(6):
                if k in (1, 4) and rng.random() < 0.5:
                    continue
                put(out, bones(rng, 0.32 if k in (0, 3) else 0.2), lt(bar * 6 + k) + rng.normal(0, 0.003), 0.5)
                if k == 5 and bar % 2 == 1:                          # a bones trill into the next bar
                    put(out, bones(rng, 0.16), lt(bar * 6 + 5.5), 0.5)
    put(out, hup(rng) * 0.22, lt(15 * 6 + 4.6), -0.4)               # "Hup!" into the B part
    return T.fold(stereo_hall(out, 1.6, 0.18, seed=5))


VOICING = {"Bm": [47, 54, 59, 66], "A": [45, 52, 59, 64], "G": [43, 50, 59, 62],
           "D": [50, 57, 62, 66], "Em": [52, 59, 64, 67]}


def layer_pulse(rng):
    out = sbuf()
    strum = ((True, 1.0, False), (False, 0.42, True), (True, 0.6, True),
             (True, 0.9, False), (False, 0.42, True), (True, 0.62, True))
    for bar in range(T.bars):
        for k, (down, v, chop) in enumerate(strum):
            e = bar * 6 + k
            c = chord_at(e)
            ring = 0.07 if chop else lt(e + 3) - lt(e) - 0.02
            t = lt(e) + rng.normal(0, 0.004)
            put(out, bouzouki(rng, VOICING[c], down, v, ring) * 0.5, t, -0.4)
            if bar >= 16:                                              # double-tracked in the B parts
                put(out, bouzouki(rng, VOICING[c], down, v * 0.8, ring) * 0.4, t + 0.009, 0.45)
        # The bass: the root on 1, the fifth on 4, a step toward the next chord on 6.
        c0, c1 = chord_at(bar * 6), chord_at(bar * 6 + 3)
        nxt = chord_at((bar + 1) * 6 % (T.bars * 6))
        r0 = pc_at_or_above(TONES[c0][0], 35)
        r1 = pc_at_or_above(TONES[c1][0], 35)
        put(out, upright_bass(rng, r0, lt(3) * 0.95, 0.65), lt(bar * 6), 0.0)
        if c1 != c0:
            put(out, upright_bass(rng, r1, lt(3) * 0.95, 0.58), lt(bar * 6 + 3), 0.0)
        else:
            put(out, upright_bass(rng, r0 + 7 if r0 + 7 <= 47 else r0 - 5, lt(2) * 0.95, 0.55), lt(bar * 6 + 3), 0.0)
            if nxt != c0 or bar % 2:
                tgt = pc_at_or_above(TONES[nxt][0], 35)
                step = tgt + (2 if tgt + 2 <= 47 and rng.random() < 0.5 else -1)
                while step % 12 not in SCALE:
                    step -= 1
                put(out, upright_bass(rng, step, E * 0.9, 0.45), lt(bar * 6 + 5), 0.0)
    # Cellos drive the eighths in the B parts (root, root, fifth, root, root, octave).
    cel = []
    for bar in range(16, 32):
        for k, iv in enumerate((0, 0, 7, 0, 0, 12)):
            e = bar * 6 + k
            r = pc_at_or_above(TONES[chord_at(e)][0], 47)
            t0, t1 = lt(e), lt(e + 1)
            cel.append((t0, (t1 - t0) * 0.72, r + iv - 12 if r + iv > 62 else r + iv, 0.95 if k in (0, 3) else 0.62))
    put(out, cello(rng, cel, T.loop + TAIL, 0.002, 0.02) * 0.5, 0, 0.25)
    return T.fold(stereo_hall(out, 2.0, 0.22, seed=9))


def _harmony(notes, lo=62):
    """A held harmony under the tune: a chord tone a third to a sixth below, a dotted quarter
    at a time."""
    out = []
    for g in range(0, 48, 3):
        e = notes[0][0] - notes[0][0] % 48 + g
        mel = [m for ee, l, m, o in notes if ee <= e < ee + l]
        if not mel:
            continue
        pcs = TONES[chord_at(e)]
        cands = [m for m in range(lo, mel[0] - 2) if m % 12 in pcs]
        if cands:
            out.append((e, 3, cands[-1], ""))
    return out


def layer_lead(rng):
    total = T.loop + TAIL
    out = sbuf()
    # A1: the whistle, the fiddle holding a harmony under it.
    out_w = whistle(rng, A1 + A2 + B2, total)
    put(out, out_w * 1.0, 0, 0.22)
    put(out, fiddle(rng, _harmony(A1), total) * 0.17, 0, -0.3)
    # A2 on: the fiddle with the tune, droning an open string under its long notes in the B parts.
    drone = [(e, l, 69 if chord_at(e) in ("A", "D") else 62) for e, l, m, o in B1 + B2 if l >= 2]
    put(out, fiddle(rng, A2 + B1 + B2, total, drone=drone) * 0.85, 0, -0.25)
    # The pipes, an octave below, in the B parts.
    put(out, pipes(rng, [(e, l, m - 12, o) for e, l, m, o in B1 + B2], total) * 0.5, 0, 0.05)
    # B2: a choir underneath, men and women, an "ah".
    for bar in range(24, 32):
        c = CHORDS[bar]
        name = c if isinstance(c, str) else c[0]
        pcs = TONES[name]
        men = (pc_at_or_above(pcs[0], 47), pc_at_or_above(pcs[2], 52))
        women = (pc_at_or_above(pcs[1], 64), pc_at_or_above(pcs[0], 66))
        d = 6 * E + 0.5
        put(out, B.choir(rng, men, d, "a", 1.0) * 0.5, lt(bar * 6), -0.45)
        put(out, B.choir(rng, women, d, "a", 1.18) * 0.38, lt(bar * 6), 0.45)
    return T.fold(stereo_hall(out, 2.6, 0.3, seed=11))


LAYERS = {"drone": (layer_drone, -22.0), "drums": (layer_drums, -21.0), "pulse": (layer_pulse, -21.5), "lead": (layer_lead, -20.5)}


def main():
    only = [a for a in sys.argv[1:] if a in LAYERS]
    for name, (fn, level) in LAYERS.items():
        if only and name not in only:
            continue
        rng = np.random.default_rng(sum(map(ord, "celtic" + name)))
        x = fn(rng)
        path = os.path.join(music.OUT, "celtic_%s.ogg" % name)
        write_ogg(path, x, level)
        print("wrote", os.path.relpath(path, sfx.ROOT), "%.3f s" % (len(x) / SR))


if __name__ == "__main__":
    main()

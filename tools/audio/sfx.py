"""Synthesize every sound effect in the game from physical models (no samples).

Writes assets/audio/sfx/<name>_<n>.wav (32 kHz, mono, 16-bit), several variations per sound.
The game picks up whatever WAVs are in that folder with these names, so any of them can be
replaced with recorded foley (tools/audio/foley.py does that for some).

How things are modelled:
- Metal (blades, the skillet, the gong, coins, braziers): banks of inharmonic decaying modes
  with slightly detuned pairs for the shimmer, struck by a short noise burst.
- Wood (crates, shields, bows): noise bursts through low-Q wooden resonances, plus splinters.
- Strings (bow, crossbow): Karplus-Strong plucked strings, heavily damped, with the stock's thump.
- Air (swings, throws, gusts, steam): noise through a band-pass filter whose centre sweeps
  (the "doppler" of something passing your ear).
- Fire: low roar plus Poisson-timed crackles and pops. Water: Minnaert bubble chirps and spray.
- Lightning: a burst of sharp impulses (the crack), tearing crackle, then a long rumble.
- Voices (guards, hounds, the crowd): a glottal pulse source with jitter and shimmer through
  cascaded formant resonators that glide between vowels.
The room's echo is added in the game (a reverb on the SFX bus), so these are dry.

Needs numpy and scipy:  pip install numpy scipy
Run:  python3 tools/audio/sfx.py            (all sounds)
      python3 tools/audio/sfx.py bong gong  (just these)
The combat, breakable and footstep sounds listed in tools/audio/foley.py are recorded foley
now; this script skips them unless given --synth (e.g. sfx.py --synth parry).
"""
import os, sys, wave, zlib
import numpy as np
from scipy.signal import butter, sosfilt, lfilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sfx")
SR = 32000

# ---------------------------------------------------------------------------------
# DSP building blocks
# ---------------------------------------------------------------------------------

def N(d):
    return int(round(d * SR))

def tt(n):
    return np.arange(n) / SR

def _sos(kind, f, order):
    nyq = SR / 2
    if kind == "band":
        lo, hi = f
        lo = max(lo, 10.0)
        hi = min(hi, nyq * 0.95)
        return butter(order, [lo, hi], "band", fs=SR, output="sos")
    return butter(order, min(f, nyq * 0.95), kind, fs=SR, output="sos")

def bp(x, lo, hi, order=2):
    return sosfilt(_sos("band", (lo, hi), order), x)

def lp(x, f, order=2):
    return sosfilt(_sos("low", f, order), x)

def hp(x, f, order=2):
    return sosfilt(_sos("high", f, order), x)

def white(rng, n):
    return rng.standard_normal(n)

def pink(rng, n):
    X = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / SR)
    X /= np.sqrt(np.maximum(f, 20.0))
    y = np.fft.irfft(X, n)
    return y / (np.std(y) + 1e-9)

def brown(rng, n):
    y = lfilter([1.0], [1.0, -0.995], rng.standard_normal(n))
    y = hp(y, 20)
    return y / (np.std(y) + 1e-9)

def env(n, attack, decay, hold=0.0):
    """Linear attack, optional hold, exponential decay (time constant `decay`)."""
    t = tt(n)
    a = np.clip(t / max(attack, 1e-5), 0, 1)
    d = np.exp(-np.maximum(t - attack - hold, 0) / max(decay, 1e-5))
    return a * d

def keys(n, pts):
    """Piecewise-linear curve through (time, value) points."""
    ts, vs = zip(*pts)
    return np.interp(tt(n), ts, vs)

def smooth_noise(rng, n, rate):
    """Slowly wandering random curve around 0 (about `rate` changes per second), std ~1."""
    m = max(int(n / SR * rate) + 3, 4)
    pts = rng.standard_normal(m)
    y = np.interp(np.linspace(0, m - 1, n), np.arange(m), pts)
    return lp(y, max(rate, 1.0), 1) if rate > 2 else y

def place(out, x, at):
    """Mix `x` into `out` starting at time `at` (seconds); clips at the end."""
    i = N(at)
    if i >= len(out):
        return out
    m = min(len(x), len(out) - i)
    out[i:i + m] += x[:m]
    return out

def tv_bandpass(x, fc, q):
    """Band-pass whose centre follows the array `fc` (state-variable filter, stable at any fc)."""
    fc = np.broadcast_to(np.asarray(fc, dtype=float), x.shape)
    q = np.broadcast_to(np.asarray(q, dtype=float), x.shape)
    g = np.tan(np.pi * np.clip(fc, 20, SR * 0.45) / SR)
    k = 1.0 / q
    a1 = 1.0 / (1.0 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    y = np.empty_like(x)
    ic1 = ic2 = 0.0
    for i in range(len(x)):
        v3 = x[i] - ic2
        v1 = a1[i] * ic1 + a2[i] * v3
        v2 = ic2 + a2[i] * ic1 + a3[i] * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        y[i] = v1 * k[i]
    return y

def tv_lowpass(x, fc):
    """One-pole low-pass with a moving cutoff."""
    fc = np.broadcast_to(np.asarray(fc, dtype=float), x.shape)
    a = 1 - np.exp(-2 * np.pi * np.clip(fc, 10, SR * 0.45) / SR)
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s)
        y[i] = s
    return y

def modes(n, freqs, amps, decays, rng, detune=0.0015, phase=True):
    """A bank of decaying sines (struck metal, glass, stone). Each mode gets a slightly
    detuned twin so it beats and shimmers like a real object."""
    t = tt(n)
    y = np.zeros(n)
    for f, a, d in zip(freqs, amps, decays):
        if f >= SR * 0.47:
            continue
        p1 = rng.uniform(0, 2 * np.pi) if phase else 0
        p2 = rng.uniform(0, 2 * np.pi) if phase else 0
        f2 = f * (1 + rng.uniform(-detune, detune))
        y += a * np.exp(-t / d) * (0.6 * np.sin(2 * np.pi * f * t + p1) + 0.4 * np.sin(2 * np.pi * f2 * t + p2))
    return y

def resonators(x, freqs, qs, gains):
    """Run `x` through a parallel bank of two-pole resonators (wood, body cavities)."""
    y = np.zeros(len(x))
    for f, q, g in zip(freqs, qs, gains):
        if f >= SR * 0.47:
            continue
        bw = f / q
        r = np.exp(-np.pi * bw / SR)
        th = 2 * np.pi * f / SR
        y += g * lfilter([1 - r], [1, -2 * r * np.cos(th), r * r], x)
    return y

def ks_pluck(f0, dur, rng, damping=0.996, bright=0.5):
    """Karplus-Strong plucked string: a noise burst circulating in a filtered delay line."""
    n = N(dur)
    L = max(int(SR / f0), 2)
    burst = np.zeros(n)
    exc = rng.uniform(-1, 1, L)
    exc = lfilter([bright, 1 - bright], [1], exc)   # softer pluck = duller burst
    burst[:L] = exc
    a = np.zeros(L + 2)
    a[0] = 1
    a[L] = -damping * 0.5
    a[L + 1] = -damping * 0.5
    return lfilter([1.0], a, burst)

def whoosh(rng, dur, f_pts, q=1.6, amp_pts=None, colour="white"):
    """Air rushing past: noise through a sweeping band-pass."""
    n = N(dur)
    src = pink(rng, n) if colour == "pink" else white(rng, n)
    fc = keys(n, f_pts)
    y = tv_bandpass(src, fc, q)
    if amp_pts is None:
        amp_pts = [(0, 0), (dur * 0.45, 1), (dur, 0)]
    a = keys(n, amp_pts)
    return y * a * a

def click(rng, n_len, lo=1500, hi=9000, decay=0.002):
    n = max(n_len, 8)
    return bp(white(rng, n), lo, hi) * env(n, 0.0001, decay)

def grains(rng, n, count, t0, t1, make, falloff=0.0):
    """Scatter `count` small events between t0 and t1 seconds. `make(rng, k)` returns one."""
    out = np.zeros(n)
    for k in range(count):
        at = rng.uniform(t0, t1)
        g = make(rng, k)
        amp = np.exp(-falloff * (at - t0)) if falloff else 1.0
        place(out, g * amp, at)
    return out

def thump(rng, dur, f_start, f_end, decay, attack=0.002):
    """A body blow or heavy impact: a sine that drops in pitch as it dies."""
    n = N(dur)
    f = keys(n, [(0, f_start), (min(decay * 2, dur), f_end), (dur, f_end)])
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * env(n, attack, decay)

def loopify(x, cross):
    """Make a seamless loop: fade the tail over the head."""
    c = N(cross)
    body = x[:-c].copy()
    fade = np.linspace(0, 1, c)
    body[:c] = body[:c] * np.sqrt(fade) + x[-c:] * np.sqrt(1 - fade)
    return body

# ---------------------------------------------------------------------------------
# Voices: glottal source through gliding formants
# ---------------------------------------------------------------------------------

# Adult male formants F1-F4 (Hz).
VOWELS = {
    "a": (730, 1090, 2440, 3400), "e": (530, 1840, 2480, 3500), "i": (270, 2290, 3010, 3600),
    "o": (570, 840, 2410, 3300), "u": (300, 870, 2240, 3300), "uh": (640, 1190, 2390, 3400),
    "ae": (660, 1720, 2410, 3400), "er": (490, 1350, 1690, 3300), "oo": (440, 1020, 2240, 3300),
    "m": (250, 1100, 2300, 3300),
}
BANDWIDTHS = (90, 110, 160, 220)

def voice(rng, dur, f0_pts, vowel_pts, amp_pts, scale=1.0, oq=0.55, breath=0.06, rough=0.0,
          jitter=0.012, shimmer=0.08, asp_pts=None, bw_mult=1.0, vib=(0.0, 5.5), block=48):
    """One voice. f0_pts/amp_pts: (time, value); vowel_pts: (time, vowel name).
    scale > 1 is a smaller head (higher formants: hounds, youths); < 1 a bigger one (brutes).
    oq: open quotient (low = pressed, bright shouting; high = breathy). rough: creak/growl.
    asp_pts: (time, level) of breathy aspiration such as the 'h' of 'hey'."""
    n = N(dur)
    t = tt(n)
    f0 = keys(n, f0_pts)
    f0 = f0 * (1 + jitter * smooth_noise(rng, n, 30)) * (1 + vib[0] * np.sin(2 * np.pi * vib[1] * t))
    ph = np.cumsum(f0) / SR
    cyc = np.floor(ph).astype(int)
    phi = ph - cyc
    # KLGLOTT88-style flow pulse, differentiated (lip radiation).
    x = np.clip(phi / oq, 0, 1)
    flow = np.where(phi < oq, 27 / 4 * x * x * (1 - x), 0.0)
    src = np.diff(flow, prepend=0.0) * SR / np.maximum(f0, 40) * 0.05
    per = 1 + shimmer * rng.standard_normal(cyc.max() + 2)
    src *= per[cyc]
    if rough > 0:
        sub = np.where(cyc % 2 == 0, 1.0, 1.0 - rough)            # period doubling = growl
        src *= sub * (1 + rough * 0.5 * rng.standard_normal(cyc.max() + 2)[cyc])
    asp = bp(white(rng, n), 400, 7000) * (0.4 + flow) * breath
    if asp_pts is not None:
        asp = asp + bp(white(rng, n), 500, 7000) * keys(n, asp_pts) * 0.6
    exc = src + asp
    # Formant trajectories.
    ts = [p[0] for p in vowel_pts]
    F = []
    for k in range(4):
        vs = [VOWELS[p[1]][k] * scale for p in vowel_pts]
        F.append(np.interp(t, ts, vs))
    y = exc
    for k in range(4):
        bwk = BANDWIDTHS[k] * bw_mult * (scale ** 0.5)
        zi = np.zeros(2)
        outk = np.empty(n)
        for s in range(0, n, block):
            e = min(s + block, n)
            f = F[k][s]
            r = np.exp(-np.pi * bwk / SR)
            B = 2 * r * np.cos(2 * np.pi * min(f, SR * 0.45) / SR)
            C = -r * r
            A = 1 - B - C
            outk[s:e], zi = lfilter([A], [1, -B, -C], y[s:e], zi=zi)
        y = outk
    return y * keys(n, amp_pts)

# ---------------------------------------------------------------------------------
# The sounds
# ---------------------------------------------------------------------------------

S = {}            # name -> (generator(rng, i), variations, loudness dB, is_loop)

def sound(name, count=3, level=-14.0, loop=False):
    def deco(fn):
        S[name] = (fn, count, level, loop)
        return fn
    return deco

# --- Swings and throws ----------------------------------------------------------

@sound("swing", 5, -18)
def _swing(rng, i):
    d = rng.uniform(0.2, 0.26)
    top = rng.uniform(2600, 3800)
    y = whoosh(rng, d, [(0, 900), (d * 0.45, top), (d, 1100)], q=rng.uniform(1.6, 2.4))
    return y + 0.3 * whoosh(rng, d, [(0, 4000), (d * 0.5, 7500), (d, 5000)], q=3)

@sound("swing_heavy", 3, -15)
def _swing_heavy(rng, i):
    d = rng.uniform(0.42, 0.5)
    y = whoosh(rng, d, [(0, 160), (d * 0.6, rng.uniform(520, 700)), (d, 220)], q=1.2, colour="pink",
               amp_pts=[(0, 0), (d * 0.65, 1), (d, 0)])
    return y + 0.4 * whoosh(rng, d, [(0, 900), (d * 0.6, 1800), (d, 900)], q=1.5,
                            amp_pts=[(0, 0), (d * 0.65, 1), (d, 0)])

@sound("thrust", 3, -17)
def _thrust(rng, i):
    d = rng.uniform(0.13, 0.17)
    y = whoosh(rng, d, [(0, 1500), (d * 0.3, rng.uniform(3500, 4500)), (d, 2000)], q=2.2,
               amp_pts=[(0, 0), (d * 0.25, 1), (d, 0)])
    # The haft creaks in the hands.
    return place(y, 0.15 * resonators(click(rng, N(0.01), 300, 2000), [420, 980], [12, 10], [1, 0.6]), 0)

@sound("flail", 3, -15)
def _flail(rng, i):
    d = 0.45
    n = N(d)
    y = whoosh(rng, d, [(0, 600), (0.2, 1800), (d, 800)], q=1.4, amp_pts=[(0, 0), (0.2, 1), (d, 0)])
    def link(r, k):
        f = r.uniform(2500, 6500)
        return modes(N(0.06), [f, f * 1.73, f * 2.41], [1, 0.5, 0.3], [0.02, 0.012, 0.008], r) * r.uniform(0.3, 1)
    chain = grains(rng, n, 26, 0.0, 0.32, link)
    return y * 0.8 + chain * 0.5

@sound("kick", 3, -17)
def _kick(rng, i):
    d = 0.16
    y = whoosh(rng, d, [(0, 500), (0.07, 1300), (d, 600)], q=1.3, colour="pink")
    flutter = 1 + 0.5 * np.sin(2 * np.pi * rng.uniform(28, 40) * tt(len(y)))
    return y * flutter

@sound("throw", 3, -20)
def _throw(rng, i):
    d = 0.24
    return whoosh(rng, d, [(0, 700), (0.1, rng.uniform(1600, 2200)), (d, 800)], q=1.5)

@sound("sling", 3, -16)
def _sling(rng, i):
    d = 0.42
    n = N(d)
    t = tt(n)
    rate = keys(n, [(0, 5), (0.3, 11), (d, 11)])
    am = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate) / SR) ** 2
    w = whoosh(rng, d, [(0, 600), (0.3, 1400), (d, 1000)], q=1.6, amp_pts=[(0, 0), (0.28, 1), (0.36, 0.5), (d, 0)]) * am
    snap = click(rng, N(0.03), 1200, 5000, 0.004) * 1.5
    return place(w, snap, 0.3)

# --- Blows -------------------------------------------------------------------------

def _squelch(rng, n, amount=1.0):
    wet = resonators(bp(white(rng, n), 200, 2200) * env(n, 0.002, 0.03),
                     [rng.uniform(350, 550), rng.uniform(900, 1300)], [4, 5], [1, 0.5])
    bubbles = grains(rng, n, 3, 0.01, 0.05, lambda r, k: _bubble(r, r.uniform(500, 1100), 0.02) * 0.25)
    return (wet + bubbles) * amount

@sound("hit_flesh", 5, -13)
def _hit_flesh(rng, i):
    d = 0.3
    n = N(d)
    body = thump(rng, d, rng.uniform(110, 140), 50, 0.05)
    slice_ = bp(white(rng, n), 2000, 7000) * env(n, 0.001, 0.018) * 0.6
    cloth = bp(white(rng, n), 600, 3000) * env(n, 0.001, 0.01) * 0.6
    return body * 0.9 + _squelch(rng, n) * 1.2 + slice_ + cloth

@sound("hit_blunt", 4, -12)
def _hit_blunt(rng, i):
    d = 0.32
    n = N(d)
    body = thump(rng, d, rng.uniform(90, 120), 45, 0.07)
    slap = bp(white(rng, n), 500, 4000) * env(n, 0.0005, 0.012)
    return body * 1.2 + slap * 0.9 + _squelch(rng, n, 0.5)

@sound("body_fall", 3, -15)
def _body_fall(rng, i):
    d = 0.6
    n = N(d)
    y = thump(rng, d, 85, 45, 0.06) + bp(white(rng, n), 300, 2500) * env(n, 0.002, 0.03) * 0.6
    y = place(y, thump(rng, 0.2, 70, 40, 0.04) * 0.4 + bp(white(rng, N(0.2)), 300, 2000) * env(N(0.2), 0.002, 0.02) * 0.2, rng.uniform(0.09, 0.14))
    def tink(r, k):
        f = r.uniform(1800, 4000)
        return modes(N(0.08), [f, f * 2.2], [1, 0.4], [0.03, 0.015], r)
    return y + grains(rng, n, 5, 0.0, 0.15, tink) * 0.12

@sound("slam", 3, -12)
def _slam(rng, i):
    d = 0.5
    n = N(d)
    y = thump(rng, d, 75, 38, 0.09) * 1.3
    stone = bp(white(rng, n), 200, 3000) * env(n, 0.0005, 0.02)
    dust = bp(white(rng, n), 2000, 8000) * env(n, 0.01, 0.12) * 0.12
    def grit(r, k):
        return click(r, N(0.01), 2000, 8000, 0.0015) * r.uniform(0.1, 0.4)
    return y + stone + dust + grains(rng, n, 14, 0.01, 0.3, grit, 6)

@sound("smash", 3, -10)
def _smash(rng, i):
    """The maul hits the floor: a heavy thud, a crack in the paving, pebbles skittering."""
    d = 1.0
    n = N(d)
    y = thump(rng, d, 70, 32, 0.14) * 1.4
    crack = resonators(white(rng, n) * env(n, 0.0003, 0.006), [rng.uniform(400, 700), 1500, 3100], [6, 8, 10], [1, 0.6, 0.4]) * 1.2
    def pebble(r, k):
        f = r.uniform(1800, 5000)
        return modes(N(0.05), [f, f * 1.6, f * 2.7], [1, 0.5, 0.3], [0.012, 0.007, 0.004], r) * r.uniform(0.2, 0.9)
    peb = grains(rng, n, 28, 0.03, 0.6, pebble, 4)
    dust = lp(white(rng, n), 3000) * env(n, 0.03, 0.25) * 0.08
    return y + crack + peb * 0.6 + dust

@sound("bong", 3, -9)
def _bong(rng, i):
    """A cast-iron skillet on a skull: circular-plate modes, long ring, dull contact thud."""
    d = 1.6
    n = N(d)
    f0 = rng.uniform(300, 360)
    ratios = [1.0, 1.59, 2.14, 2.30, 2.65, 2.92, 3.50, 4.06, 4.15, 5.16]
    amps = [1.0, 0.7, 0.45, 0.5, 0.3, 0.3, 0.2, 0.15, 0.12, 0.08]
    decs = [0.9, 0.6, 0.45, 0.42, 0.3, 0.26, 0.2, 0.15, 0.14, 0.09]
    ring = modes(n, [f0 * r for r in ratios], amps, decs, rng, detune=0.004)
    contact = thump(rng, d, 160, 70, 0.03) * 0.8 + bp(white(rng, n), 800, 6000) * env(n, 0.0003, 0.004) * 0.5
    return ring * env(n, 0.0008, 10) + contact

@sound("parry", 3, -11)
def _parry(rng, i):
    """Steel on steel: a bright inharmonic ring and the scrape of edges sliding."""
    d = 1.0
    n = N(d)
    f0 = rng.uniform(1500, 2100)
    ratios = [1.0, 2.76, 5.40, 1.07, 3.9, 6.6]
    ring = modes(n, [f0 * r for r in ratios], [1, 0.7, 0.4, 0.5, 0.3, 0.2], [0.55, 0.3, 0.15, 0.4, 0.2, 0.1], rng, detune=0.003)
    scrape = whoosh(rng, 0.16, [(0, 7000), (0.16, 3000)], q=4) * 0.6
    hit = bp(white(rng, n), 2000, 10000) * env(n, 0.0002, 0.003)
    return place(ring * 0.8 + hit, scrape, 0.005)

@sound("clang", 3, -12)
def _clang(rng, i):
    """A blade glancing off iron armour."""
    d = 0.6
    n = N(d)
    f0 = rng.uniform(700, 1000)
    ring = modes(n, [f0, f0 * 2.31, f0 * 3.7, f0 * 5.1], [1, 0.6, 0.4, 0.2], [0.25, 0.15, 0.08, 0.05], rng)
    return ring + bp(white(rng, n), 1500, 9000) * env(n, 0.0002, 0.004) * 0.8 + thump(rng, d, 200, 100, 0.02) * 0.4

@sound("shield_block", 3, -11)
def _shield_block(rng, i):
    """Bossed wooden shield: a deep hollow thunk and a short ring from the iron rim."""
    d = 0.4
    n = N(d)
    wood = resonators(white(rng, n) * env(n, 0.0004, 0.004),
                      [rng.uniform(150, 190), rng.uniform(340, 420), rng.uniform(700, 900), 1500], [6, 8, 9, 10], [1.2, 0.8, 0.5, 0.3])
    rim = modes(n, [rng.uniform(650, 800) * r for r in (1, 2.6, 4.3)], [0.4, 0.25, 0.1], [0.12, 0.06, 0.04], rng)
    return wood * 1.4 + rim + thump(rng, d, 120, 70, 0.03) * 0.5

@sound("crunch", 2, -12)
def _crunch(rng, i):
    """A crate pinning a guard against a wall: wood and bone giving way."""
    d = 0.5
    n = N(d)
    y = _crate_knock(rng, n) + thump(rng, d, 90, 40, 0.06)
    cr = grains(rng, n, 30, 0.0, 0.08, lambda r, k: click(r, N(0.004), 900, 5000, 0.0012) * r.uniform(0.3, 1))
    return y + cr * 0.8 + _squelch(rng, n, 0.6)

# --- Bows and bolts ---------------------------------------------------------------

@sound("bow_draw", 2, -24)
def _bow_draw(rng, i):
    """Wood and string creaking as the bow bends: stick-slip pulses through the limbs."""
    d = 0.7
    n = N(d)
    rate = keys(n, [(0, 25), (d, 70)]) * (1 + 0.25 * smooth_noise(rng, n, 12))
    ph = np.cumsum(rate) / SR
    pulses = np.diff(np.floor(ph), prepend=0) * rng.uniform(0.5, 1, n)
    creak = resonators(pulses, [rng.uniform(500, 650), rng.uniform(1100, 1400), 2300], [14, 12, 10], [1, 0.6, 0.3])
    stretch = bp(white(rng, n), 2000, 6000) * 0.02
    return (creak + stretch) * keys(n, [(0, 0), (0.08, 1), (d - 0.05, 1), (d, 0)])

@sound("bow_shot", 4, -13)
def _bow_shot(rng, i):
    d = 0.45
    n = N(d)
    string = np.zeros(n)
    string = place(string, lp(ks_pluck(rng.uniform(85, 110), d, rng, 0.93, 0.2), 1800) * env(n, 0.001, 0.06), 0)
    slap = bp(white(rng, n), 900, 4500) * env(n, 0.0003, 0.008)
    limb = thump(rng, d, 180, 110, 0.03) * 0.5
    fly = whoosh(rng, 0.25, [(0, 3000), (0.25, 1200)], q=2, amp_pts=[(0, 0.8), (0.25, 0)]) * 0.5
    return place(string * 0.9 + slap + limb, fly, 0.01)

@sound("crossbow_shot", 3, -11)
def _crossbow_shot(rng, i):
    """Trigger click, a heavy string thwack, the steel prod ringing, the stock kicking back."""
    d = 0.55
    n = N(d)
    trig = click(rng, N(0.01), 3000, 9000, 0.0008) * 0.5
    string = lp(ks_pluck(rng.uniform(65, 80), d, rng, 0.92, 0.2), 1500) * env(n, 0.001, 0.07)
    slap = bp(white(rng, n), 600, 5000) * env(n, 0.0002, 0.01) * 1.4
    prod = modes(n, [rng.uniform(550, 650) * r for r in (1, 2.75, 5.2)], [0.3, 0.2, 0.1], [0.14, 0.07, 0.04], rng)
    stock = thump(rng, d, 140, 70, 0.035) * 0.8
    fly = whoosh(rng, 0.22, [(0, 2500), (0.22, 1000)], q=2, amp_pts=[(0, 0.8), (0.22, 0)]) * 0.4
    y = np.zeros(n)
    y = place(y, trig, 0)
    return place(y, string * 0.8 + slap + prod + stock + np.pad(fly, (0, n - len(fly))), 0.012)

@sound("bolt_hit", 4, -15)
def _bolt_hit(rng, i):
    """A bolt striking stone or wood: a sharp crack, the shaft buzzing, a few chips."""
    d = 0.35
    n = N(d)
    crack = resonators(white(rng, n) * env(n, 0.0002, 0.002), [rng.uniform(900, 1400), 2600, 4200], [5, 8, 8], [1, 0.6, 0.4])
    buzz = np.sin(2 * np.pi * rng.uniform(140, 190) * tt(n)) * env(n, 0.002, 0.05) * (1 + np.sign(np.sin(2 * np.pi * 85 * tt(n)))) * 0.1
    chips = grains(rng, n, 5, 0.005, 0.08, lambda r, k: click(r, N(0.006), 2500, 8000, 0.0015) * r.uniform(0.2, 0.6))
    return crack * 1.4 + buzz + chips

@sound("bolt_snap", 2, -17)
def _bolt_snap(rng, i):
    d = 0.25
    n = N(d)
    snap = resonators(white(rng, n) * env(n, 0.0002, 0.003), [1800, 3500], [6, 8], [1, 0.6])
    return snap + place(np.zeros(n), resonators(white(rng, N(0.1)) * env(N(0.1), 0.0002, 0.003), [1200, 2600], [8, 8], [0.4, 0.2]), 0.07)

@sound("rock_hit", 4, -14)
def _rock_hit(rng, i):
    """Stone on stone: a dry clack, then a bounce or two and a short roll."""
    d = 0.5
    n = N(d)
    def clack(r, amp):
        f = r.uniform(1400, 2400)
        m = N(0.08)
        return (modes(m, [f, f * 1.48, f * 2.6, f * 3.9], [1, 0.7, 0.4, 0.2], [0.012, 0.008, 0.005, 0.003], r) +
                bp(white(r, m), 1500, 8000) * env(m, 0.0002, 0.003)) * amp
    y = np.zeros(n)
    y = place(y, clack(rng, 1.0), 0)
    t = rng.uniform(0.09, 0.13)
    y = place(y, clack(rng, 0.45), t)
    y = place(y, clack(rng, 0.2), t + rng.uniform(0.06, 0.09))
    roll = bp(white(rng, n), 1500, 6000) * keys(n, [(0, 0), (t + 0.1, 0), (t + 0.15, 0.08), (d, 0)])
    return y + roll

# --- Props: crates, jars, grease, wasps ------------------------------------------

def _crate_knock(rng, n):
    return resonators(white(rng, n) * env(n, 0.0005, 0.004),
                      [rng.uniform(130, 180), rng.uniform(260, 340), rng.uniform(550, 700), rng.uniform(1100, 1400)],
                      [5, 7, 8, 9], [1.3, 0.9, 0.5, 0.3])

@sound("crate_hit", 3, -13)
def _crate_hit(rng, i):
    d = 0.35
    n = N(d)
    return _crate_knock(rng, n) * 1.5 + thump(rng, d, 110, 70, 0.025) * 0.5

@sound("crate_break", 3, -10)
def _crate_break(rng, i):
    """Planks cracking, splinters, then the boards clattering to the floor."""
    d = 1.0
    n = N(d)
    y = _crate_knock(rng, n) * 1.5
    snaps = grains(rng, n, 7, 0.0, 0.07, lambda r, k: resonators(white(r, N(0.06)) * env(N(0.06), 0.0002, 0.002),
                   [r.uniform(700, 1600), r.uniform(2000, 3500)], [5, 6], [1, 0.6]) * r.uniform(0.5, 1.2))
    splinters = grains(rng, n, 30, 0.0, 0.2, lambda r, k: click(r, N(0.008), 2500, 9000, 0.0015) * r.uniform(0.1, 0.5))
    def plank(r, k):
        m = N(0.2)
        return resonators(white(r, m) * env(m, 0.0003, 0.003), [r.uniform(200, 420), r.uniform(700, 1100), r.uniform(1600, 2200)], [9, 10, 10], [1, 0.6, 0.3])
    planks = grains(rng, n, 6, 0.12, 0.6, plank, 3) * 0.8
    return y + snaps + splinters + planks

@sound("jar_smash", 3, -12)
def _jar_smash(rng, i):
    """Fired clay shattering: a bright crack and shards tinkling as they scatter."""
    d = 0.8
    n = N(d)
    crack = resonators(white(rng, n) * env(n, 0.0002, 0.003), [rng.uniform(1800, 2600), 4100, 6200], [6, 9, 10], [1, 0.7, 0.5]) * 1.3
    body = modes(n, [rng.uniform(900, 1200) * r for r in (1, 2.3, 3.9)], [0.4, 0.3, 0.2], [0.04, 0.025, 0.015], rng)
    def shard(r, k):
        f = r.uniform(3000, 9000)
        return modes(N(0.05), [f, f * 1.5], [1, 0.5], [r.uniform(0.008, 0.025), 0.006], r) * r.uniform(0.2, 0.8)
    return crack + body + grains(rng, n, 28, 0.01, 0.5, shard, 4) * 0.6

@sound("splat", 3, -13)
def _splat(rng, i):
    """A bucket of grease hitting the floor: a thick slap and gloopy bubbles."""
    d = 0.6
    n = N(d)
    slap = lp(white(rng, n), 1400) * env(n, 0.003, 0.06) * 1.5
    glop = grains(rng, n, 6, 0.03, 0.3, lambda r, k: _bubble(r, r.uniform(120, 300), r.uniform(0.04, 0.08)) * 0.5)
    slosh = lp(white(rng, n), 700) * env(n, 0.05, 0.15) * 0.3
    return slap + glop + slosh

@sound("slip", 2, -16)
def _slip(rng, i):
    d = 0.35
    n = N(d)
    f = keys(n, [(0, 1300), (0.15, 1900), (d, 1500)]) * (1 + 0.04 * np.sin(2 * np.pi * 45 * tt(n)))
    squeak = np.sin(2 * np.pi * np.cumsum(f) / SR) * keys(n, [(0, 0), (0.02, 0.6), (0.16, 0.4), (0.2, 0), (d, 0)])
    return squeak * 0.4 + _splat(rng, i)[:n] * 0.5

@sound("wasps", 1, -18, loop=True)
def _wasps(rng, i):
    """A cloud of angry wasps: buzzing wingbeats wandering in pitch and distance."""
    d = 3.5
    n = N(d)
    y = np.zeros(n)
    for w in range(9):
        f = rng.uniform(170, 240) * (1 + 0.08 * smooth_noise(rng, n, 3)) * (1 + 0.02 * smooth_noise(rng, n, 25))
        ph = np.cumsum(f) / SR
        saw = 2 * (ph % 1) - 1
        amp = 0.4 + 0.6 * np.clip(0.5 + 0.5 * smooth_noise(rng, n, 2), 0, 1)
        y += saw * amp
    y = bp(y, 180, 5000) + bp(white(rng, n), 2000, 6000) * 0.05
    return loopify(y, 0.4)

# --- Fire ----------------------------------------------------------------------------

def _crackles(rng, n, rate, big=0.15):
    out = np.zeros(n)
    count = int(rate * n / SR)
    for k in range(count):
        at = rng.uniform(0, n / SR)
        if rng.random() < big:
            m = N(0.04)
            g = resonators(white(rng, m) * env(m, 0.0002, 0.002), [rng.uniform(900, 2500), rng.uniform(3000, 5000)], [5, 6], [1, 0.5]) * rng.uniform(0.6, 1.4)
        else:
            g = click(rng, N(rng.uniform(0.002, 0.006)), 1500, 9000, rng.uniform(0.0005, 0.0015)) * rng.uniform(0.2, 0.8)
        place(out, g, at)
    return out

@sound("fire", 1, -20, loop=True)
def _fire(rng, i):
    """A burning floor: a low breathy roar that swells and falls, and wood crackling."""
    d = 4.5
    n = N(d)
    roar = lp(brown(rng, n), 450) * (0.6 + 0.4 * np.clip(smooth_noise(rng, n, 1.5), -1, 1))
    flutter = bp(pink(rng, n), 120, 600) * (0.5 + 0.5 * np.abs(smooth_noise(rng, n, 8))) * 0.6
    hiss = bp(white(rng, n), 2500, 7000) * 0.03
    return loopify(roar * 0.8 + flutter + hiss + _crackles(rng, n, 22) * 0.8, 0.5)

@sound("whoomph", 3, -9)
def _whoomph(rng, i):
    """Grease or pitch going up all at once: a rushing swell of flame and a deep thump."""
    d = 1.4
    n = N(d)
    src = pink(rng, n)
    fc = keys(n, [(0, 150), (0.18, rng.uniform(1800, 2600)), (0.6, 700), (d, 400)])
    rush = tv_lowpass(tv_lowpass(src, fc), fc) * env(n, 0.06, 0.35) * 3
    sub = thump(rng, d, 70, 40, 0.18, attack=0.03) * 1.2
    return rush + sub + _crackles(rng, n, 30) * keys(n, [(0, 0), (0.2, 0.8), (d, 0.1)])

@sound("catch_fire", 3, -13)
def _catch_fire(rng, i):
    """Clothes catching: a smaller, quicker whoosh of flame."""
    d = 0.7
    n = N(d)
    src = pink(rng, n)
    fc = keys(n, [(0, 300), (0.1, 2500), (d, 600)])
    return tv_lowpass(src, fc) * env(n, 0.03, 0.2) * 2 + _crackles(rng, n, 25) * 0.6

@sound("ignite_small", 2, -16)
def _ignite_small(rng, i):
    """An arrow or a torch catching."""
    d = 0.5
    n = N(d)
    src = pink(rng, n)
    fc = keys(n, [(0, 400), (0.06, 3000), (d, 800)])
    return tv_lowpass(src, fc) * env(n, 0.015, 0.12) * 2 + _crackles(rng, n, 15) * 0.4

@sound("brazier_crash", 3, -9)
def _brazier_crash(rng, i):
    """An iron brazier going over: the bowl clangs and bounces, coals scatter and flare."""
    d = 1.4
    n = N(d)
    f0 = rng.uniform(190, 240)
    bowl_r = [1.0, 1.52, 2.27, 2.94, 3.8, 5.1]
    def bowl(r, amp):
        return modes(N(1.0), [f0 * x for x in bowl_r], [1, 0.8, 0.6, 0.4, 0.3, 0.2], [0.5, 0.35, 0.25, 0.18, 0.12, 0.08], r) * amp + \
            bp(white(r, N(1.0)), 800, 6000) * env(N(1.0), 0.0003, 0.005) * amp
    y = np.zeros(n)
    y = place(y, bowl(rng, 1.0), 0)
    y = place(y, bowl(rng, 0.45), rng.uniform(0.14, 0.2))
    y = place(y, bowl(rng, 0.2), rng.uniform(0.3, 0.36))
    def coal(r, k):
        f = r.uniform(1500, 4500)
        return modes(N(0.04), [f, f * 1.7], [1, 0.4], [0.01, 0.005], r) * r.uniform(0.2, 0.7)
    coals = grains(rng, n, 35, 0.02, 0.6, coal, 3)
    flare = _catch_fire(rng, 0) * 0.5
    return y * 0.9 + coals * 0.7 + place(np.zeros(n), flare, 0.05)

@sound("douse", 3, -15)
def _douse(rng, i):
    """A flame snuffed: a sharp hiss with a few sizzling pops."""
    d = 0.8
    n = N(d)
    hiss = bp(white(rng, n), 2500, 9000) * env(n, 0.005, 0.18)
    return hiss + _crackles(rng, n, 25, 0.0) * env(n, 0.01, 0.2) * 0.5

# --- Water ----------------------------------------------------------------------------

def _bubble(rng, f0, dur):
    """A single bubble (Minnaert resonance): a sine chirping upward as it rises, dying fast."""
    m = N(dur)
    f = f0 * (1 + keys(m, [(0, 0), (dur, rng.uniform(0.6, 1.4))]))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(m, 0.001, dur * 0.35)

@sound("splash", 3, -10)
def _splash(rng, i):
    """A body hitting deep water: the slap, the plunge, spray falling back, then bubbles."""
    d = 1.5
    n = N(d)
    slap = bp(white(rng, n), 300, 9000) * env(n, 0.001, 0.03) * 1.4
    plunge = thump(rng, d, 110, 50, 0.08) * 0.9
    spray = bp(white(rng, n), 1500, 9000) * env(n, 0.02, 0.25) * 0.4
    drops = grains(rng, n, 50, 0.08, 0.8, lambda r, k: _bubble(r, r.uniform(1200, 3200), r.uniform(0.008, 0.02)) * r.uniform(0.1, 0.4), 2)
    bubbles = grains(rng, n, 14, 0.1, 1.0, lambda r, k: _bubble(r, r.uniform(200, 650), r.uniform(0.03, 0.08)) * r.uniform(0.2, 0.6), 2)
    slosh = lp(white(rng, n), 600) * keys(n, [(0, 0), (0.2, 0.3), (d, 0)]) * (0.5 + 0.5 * np.sin(2 * np.pi * 2.5 * tt(n)))
    return slap + plunge + spray + drops + bubbles + slosh

@sound("splash_small", 3, -15)
def _splash_small(rng, i):
    d = 0.6
    n = N(d)
    slap = bp(white(rng, n), 500, 8000) * env(n, 0.001, 0.02)
    drops = grains(rng, n, 14, 0.02, 0.3, lambda r, k: _bubble(r, r.uniform(1000, 2800), r.uniform(0.008, 0.02)) * r.uniform(0.1, 0.4), 3)
    bubbles = grains(rng, n, 4, 0.03, 0.3, lambda r, k: _bubble(r, r.uniform(300, 800), r.uniform(0.03, 0.06)) * 0.4)
    return slap + drops + bubbles

@sound("drown", 2, -14)
def _drown(rng, i):
    """Going under: a muffled struggle and a run of bubbles breaking the surface."""
    d = 1.6
    n = N(d)
    bubbles = grains(rng, n, 22, 0.0, 1.2, lambda r, k: _bubble(r, r.uniform(150, 500), r.uniform(0.04, 0.12)) * r.uniform(0.3, 1), 1.5)
    struggle = lp(white(rng, n), 500) * keys(n, [(0, 0.6), (0.6, 0.3), (1.0, 0)]) * (0.5 + 0.5 * np.abs(smooth_noise(rng, n, 6)))
    return bubbles + struggle * 0.6

# --- Rift lightning ---------------------------------------------------------------

@sound("lightning", 3, -7)
def _lightning(rng, i):
    """A close strike: the ripping crack of the channel, crackling, then a rolling boom."""
    d = 3.0
    n = N(d)
    crack = np.zeros(n)
    t0 = 0.0
    for k in range(rng.integers(8, 14)):
        t0 += rng.uniform(0.001, 0.008)
        crack = place(crack, hp(white(rng, N(0.004)), 1200) * env(N(0.004), 0.0001, rng.uniform(0.0005, 0.0015)) * rng.uniform(0.5, 1.5), t0)
    tear = bp(white(rng, n), 800, 9000) * (np.abs(smooth_noise(rng, n, 300)) ** 2) * keys(n, [(0, 0), (0.01, 1), (0.25, 0.3), (0.5, 0)]) * 0.8
    boom = lp(brown(rng, n), 180) * keys(n, [(0, 0), (0.05, 1), (0.4, 0.7), (d, 0)]) ** 1.5
    boom *= 0.6 + 0.4 * np.abs(smooth_noise(rng, n, 4))
    sub = thump(rng, d, 55, 30, 0.35, attack=0.02)
    return crack * 1.3 + tear * 0.8 + boom * 3.0 + sub * 1.6

@sound("zap", 4, -12)
def _zap(rng, i):
    """Current through a body: a harsh buzz that sputters, with sparks snapping."""
    d = rng.uniform(0.45, 0.6)
    n = N(d)
    f = rng.uniform(95, 130) * (1 + 0.05 * smooth_noise(rng, n, 40))
    ph = np.cumsum(f) / SR
    buzz = np.sign(np.sin(2 * np.pi * ph)) * 0.5 + (2 * (ph % 1) - 1) * 0.5
    buzz = bp(buzz, 90, 6000)
    gate = (smooth_noise(rng, n, 60) > -0.3).astype(float)
    gate = lp(gate, 300, 1)
    sparks = grains(rng, n, 18, 0.0, d * 0.8, lambda r, k: click(r, N(0.005), 2000, 10000, 0.0008) * r.uniform(0.4, 1.2))
    return (buzz * gate * 0.7 + sparks) * env(n, 0.003, d * 0.5, hold=d * 0.2)

@sound("coil_hum", 1, -24, loop=True)
def _coil_hum(rng, i):
    """A charged Rift coil: a transformer-like hum, slowly beating, with an occasional tick."""
    d = 3.0
    n = N(d)
    t = tt(n)
    f0 = 100.0   # Exactly 100 so harmonics line up with the loop length.
    y = sum(a * np.sin(2 * np.pi * f0 * h * t + rng.uniform(0, 6)) for h, a in ((1, 1.0), (2, 0.6), (3, 0.35), (4, 0.2), (6, 0.1), (9, 0.05)))
    y *= 1 + 0.15 * np.sin(2 * np.pi * (1 / 1.5) * t)
    ticks = grains(rng, n, 5, 0.1, d - 0.2, lambda r, k: click(r, N(0.004), 3000, 10000, 0.0006) * 0.3)
    return loopify(np.concatenate([y + ticks, y[:N(0.3)]]), 0.3)

@sound("overcharge", 2, -13)
def _overcharge(rng, i):
    """The Rift-touched soaking up a strike: a rising electric whine."""
    d = 0.9
    n = N(d)
    f = keys(n, [(0, 180), (0.6, 900), (d, 1000)])
    ph = np.cumsum(f) / SR
    whine = (2 * (ph % 1) - 1) * keys(n, [(0, 0), (0.1, 0.5), (0.7, 0.6), (d, 0)])
    return place(bp(whine, 150, 7000), _zap(rng, 0) * 0.4, 0.1)

@sound("coil_spent", 2, -18)
def _coil_spent(rng, i):
    d = 0.3
    n = N(d)
    return modes(n, [rng.uniform(380, 460) * r for r in (1, 2.4, 4.1)], [1, 0.4, 0.2], [0.05, 0.03, 0.02], rng) + thump(rng, d, 120, 80, 0.02) * 0.4

# --- Steam ----------------------------------------------------------------------------

@sound("steam_jet", 2, -10)
def _steam_jet(rng, i):
    """A valve cracked open: a squeal, then a scalding jet roaring out for a couple of seconds."""
    d = 3.0
    n = N(d)
    sq_n = N(0.2)
    sq_f = keys(sq_n, [(0, 1500), (0.2, 2300)]) * (1 + 0.02 * smooth_noise(rng, sq_n, 60))
    squeal = np.sin(2 * np.pi * np.cumsum(sq_f) / SR) * keys(sq_n, [(0, 0), (0.03, 0.5), (0.17, 0.4), (0.2, 0)])
    turb = np.clip(1 + 0.3 * smooth_noise(rng, n, 25), 0.55, 1.6)
    jet = bp(white(rng, n), 1500, 11000, 3) * turb
    body = bp(pink(rng, n), 250, 1200) * 0.35 * turb
    shape = keys(n, [(0, 0), (0.15, 0), (0.2, 1.3), (0.4, 1.0), (2.6, 0.9), (d, 0)])
    return place(np.zeros(n), squeal * 0.5, 0) + (jet + body) * shape

@sound("steam_hiss", 3, -14)
def _steam_hiss(rng, i):
    """Fire meeting water: a fizzing sizzle with spitting pops that dies away."""
    d = 1.6
    n = N(d)
    hiss = bp(white(rng, n), 3000, 11000) * env(n, 0.03, 0.5)
    fizz = _crackles(rng, n, 60, 0.0) * env(n, 0.01, 0.4) * 0.6
    return hiss + fizz

@sound("valve", 2, -15)
def _valve(rng, i):
    """The valve wheel kicked round: an iron clank and a short screech."""
    d = 0.4
    n = N(d)
    clank = modes(n, [rng.uniform(500, 620) * r for r in (1, 2.2, 3.7, 5.3)], [1, 0.6, 0.4, 0.2], [0.15, 0.08, 0.05, 0.03], rng)
    return clank + bp(white(rng, n), 1500, 8000) * env(n, 0.0003, 0.004)

# --- Air, earth, the furnace hand ---------------------------------------------------

@sound("gust", 3, -12)
def _gust(rng, i):
    """A bellows blast: the leather creaks, then a wide rush of air."""
    d = 0.8
    n = N(d)
    rush = lp(pink(rng, n), 1800) * keys(n, [(0, 0), (0.12, 1), (0.3, 0.8), (d, 0)]) * 1.5
    whump = thump(rng, d, 70, 45, 0.08, attack=0.03) * 0.6
    rate = keys(n, [(0, 20), (0.15, 45)])
    ph = np.cumsum(rate) / SR
    creak = resonators(np.diff(np.floor(ph), prepend=0) * keys(n, [(0, 1), (0.15, 1), (0.2, 0), (d, 0)]), [380, 820], [10, 8], [1, 0.6]) * 0.6
    return rush + whump + creak

@sound("crumble", 2, -9)
def _crumble(rng, i):
    """A pit rim giving way: a deep rumble and rocks tumbling away into the dark."""
    d = 2.2
    n = N(d)
    rumble = lp(brown(rng, n), 160) * keys(n, [(0, 0), (0.08, 1), (0.8, 0.6), (d, 0)]) * 1.5
    def rock(r, k):
        f = r.uniform(300, 1500)
        m = N(0.12)
        return (modes(m, [f, f * 1.6, f * 2.5], [1, 0.5, 0.3], [0.03, 0.02, 0.01], r) + bp(white(r, m), 400, 4000) * env(m, 0.0003, 0.006)) * r.uniform(0.3, 1)
    rocks = grains(rng, n, 40, 0.0, 1.6, rock, 1.2)
    rocks = tv_lowpass(rocks, keys(n, [(0, 8000), (d, 900)]))   # Falling away, further down.
    dust = bp(white(rng, n), 2000, 8000) * env(n, 0.05, 0.5) * 0.1
    return rumble + rocks * 1.2 + dust

@sound("dodge", 3, -19)
def _dodge(rng, i):
    """A roll: clothes rushing and a scuff of boots on stone."""
    d = 0.4
    n = N(d)
    cloth = whoosh(rng, 0.3, [(0, 500), (0.15, 1500), (0.3, 700)], q=1.0, colour="pink") * (1 + 0.6 * np.sin(2 * np.pi * 30 * tt(N(0.3))))
    scuff = bp(white(rng, N(0.12)), 1200, 6000) * keys(N(0.12), [(0, 0), (0.02, 1), (0.12, 0)]) * 0.5
    y = np.zeros(n)
    y = place(y, cloth, 0)
    return place(y, scuff, 0.24)

@sound("slowmo", 1, -12)
def _slowmo(rng, i):
    """A perfect dodge: time drags, a swelling rush and a deep drop."""
    d = 1.0
    n = N(d)
    swell = tv_lowpass(pink(rng, n), keys(n, [(0, 4000), (0.4, 600), (d, 200)])) * keys(n, [(0, 0), (0.15, 1), (d, 0)])
    drop = thump(rng, d, 160, 35, 0.3, attack=0.05) * 0.8
    return swell * 1.5 + drop

# --- Pickups, money, interface --------------------------------------------------

def _coin(rng, amp=1.0):
    f = rng.uniform(3200, 4800)
    m = N(0.4)
    return modes(m, [f, f * 1.53, f * 2.29, f * 0.62], [1, 0.7, 0.4, 0.3], [0.15, 0.1, 0.06, 0.2], rng, detune=0.002) * amp

@sound("coins", 3, -15)
def _coins(rng, i):
    d = 0.7
    n = N(d)
    y = np.zeros(n)
    t = 0.0
    for k in range(rng.integers(4, 7)):
        t += rng.uniform(0.03, 0.09)
        y = place(y, _coin(rng, rng.uniform(0.4, 1.0)), t)
    purse = bp(white(rng, n), 800, 4000) * env(n, 0.005, 0.06) * 0.3
    return y + purse

@sound("gear", 3, -16)
def _gear(rng, i):
    """Putting gear on: leather creaking, cloth, a buckle clinking."""
    d = 0.5
    n = N(d)
    rustle = bp(white(rng, n), 800, 5000) * (np.abs(smooth_noise(rng, n, 25)) ** 2) * keys(n, [(0, 0), (0.05, 1), (0.35, 0.6), (d, 0)]) * 0.5
    buckle = modes(N(0.2), [rng.uniform(2500, 3500) * r for r in (1, 1.9, 3.1)], [1, 0.5, 0.3], [0.05, 0.03, 0.02], rng) * 0.5
    return place(rustle, buckle, rng.uniform(0.15, 0.3))

@sound("ammo", 2, -17)
def _ammo(rng, i):
    """Bolts gathered up: wooden shafts clattering together."""
    d = 0.3
    n = N(d)
    def shaft(r, k):
        m = N(0.05)
        return resonators(white(r, m) * env(m, 0.0002, 0.002), [r.uniform(1500, 2600), r.uniform(3500, 5000)], [10, 10], [1, 0.5]) * r.uniform(0.4, 1)
    return grains(rng, n, 6, 0.0, 0.15, shaft)

@sound("eat", 2, -16)
def _eat(rng, i):
    d = 0.45
    n = N(d)
    def bite(r, k):
        m = N(0.08)
        return grains(r, m, 12, 0.0, 0.03, lambda rr, kk: click(rr, N(0.003), 1000, 6000, 0.001) * rr.uniform(0.3, 1))
    y = np.zeros(n)
    y = place(y, bite(rng, 0) * 1.2, 0)
    y = place(y, bite(rng, 0) * 0.5, 0.2)
    return y

@sound("equip", 2, -20)
def _equip(rng, i):
    d = 0.3
    n = N(d)
    slide = bp(white(rng, n), 1500, 7000) * keys(n, [(0, 0), (0.08, 0.6), (0.18, 0), (d, 0)])
    tick = modes(N(0.1), [rng.uniform(1800, 2400) * r for r in (1, 2.7)], [1, 0.4], [0.03, 0.02], rng)
    return place(slide, tick * 0.7, 0.17)

@sound("ui", 2, -20)
def _ui(rng, i):
    n = N(0.06)
    return resonators(white(rng, n) * env(n, 0.0002, 0.002), [rng.uniform(1100, 1300), 2600], [12, 12], [1, 0.4])

@sound("chime", 1, -14)
def _chime(rng, i):
    """A small hand bell (a weapon level ready): bell partials hum, prime, tierce, quint, nominal."""
    d = 2.0
    n = N(d)
    f = 880.0
    return modes(n, [f * r for r in (0.5, 1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0)], [0.4, 1, 0.6, 0.4, 0.5, 0.25, 0.2, 0.1],
                 [1.2, 0.8, 0.6, 0.5, 0.35, 0.25, 0.2, 0.12], rng, detune=0.001) + np.pad(click(rng, N(0.01), 2000, 8000, 0.001) * 0.3, (0, n - N(0.01)))

@sound("gong", 1, -8)
def _gong(rng, i):
    """The wave gong: a big tam-tam struck hard. High partials bloom a moment after the strike."""
    d = 5.0
    n = N(d)
    t = tt(n)
    f0 = 82.0
    y = np.zeros(n)
    count = 60
    for k in range(count):
        f = f0 * (1 + k * rng.uniform(0.35, 0.6) + rng.uniform(0, 0.3)) if k else f0
        if f > 9000:
            break
        rise = 0.01 + 0.5 * (f / 4000.0) ** 1.2
        dec = 3.5 / (1 + f / 600.0) + 0.3
        a = (1 / (1 + k * 0.25)) * (1 - np.exp(-t / rise)) * np.exp(-t / dec)
        y += a * np.sin(2 * np.pi * f * t * (1 - 0.0006 * np.exp(-t / 0.4)) + rng.uniform(0, 6))
    strike = thump(rng, d, 90, 60, 0.05) * 0.6 + bp(white(rng, n), 300, 3000) * env(n, 0.001, 0.02) * 0.5
    return y + strike

# --- Voices ----------------------------------------------------------------------------

def _guard_voice(rng, d, f0s, vs, amps, **kw):
    return voice(rng, d, f0s, vs, amps, **kw)

@sound("guard_hurt", 6, -13)
def _guard_hurt(rng, i):
    d = rng.uniform(0.22, 0.32)
    f = rng.uniform(120, 160)
    v = rng.choice(["uh", "a", "ae", "er"])
    return voice(rng, d, [(0, f * 1.3), (0.05, f * 1.1), (d, f * 0.8)], [(0, v), (d, "uh")],
                 [(0, 0), (0.012, 1), (d * 0.6, 0.7), (d, 0)], oq=0.45, rough=rng.uniform(0.1, 0.35),
                 asp_pts=[(0, 0), (d * 0.7, 0), (d, 0.4)], scale=rng.uniform(0.95, 1.08))

@sound("guard_die", 4, -12)
def _guard_die(rng, i):
    d = rng.uniform(0.7, 0.95)
    f = rng.uniform(130, 170)
    return voice(rng, d, [(0, f * 1.25), (0.1, f * 1.15), (d * 0.7, f * 0.75), (d, f * 0.45)],
                 [(0, "a"), (d * 0.5, "a"), (d, "uh")], [(0, 0), (0.02, 1), (d * 0.6, 0.6), (d, 0)],
                 oq=0.5, rough=keys_rough(rng), jitter=0.03, asp_pts=[(0, 0), (d * 0.75, 0), (d, 0.5)], scale=rng.uniform(0.95, 1.06))

def keys_rough(rng):
    return rng.uniform(0.25, 0.5)

@sound("guard_shout", 3, -9)
def _guard_shout(rng, i):
    """'HEY!': breathy h, then a pressed, loud 'e' gliding toward 'i'."""
    d = 0.42
    f = rng.uniform(190, 230)
    return voice(rng, d, [(0, f * 0.9), (0.08, f * 1.15), (0.3, f * 1.05), (d, f * 0.8)],
                 [(0, "e"), (0.08, "e"), (0.3, "i"), (d, "i")], [(0, 0), (0.05, 0.05), (0.08, 1), (0.3, 0.9), (d, 0)],
                 oq=0.38, breath=0.03, asp_pts=[(0, 0.0), (0.015, 1.0), (0.07, 0.7), (0.09, 0)], scale=rng.uniform(0.97, 1.05))

@sound("guard_huh", 3, -16)
def _guard_huh(rng, i):
    """'Huh?': a rising, questioning grunt."""
    d = 0.3
    f = rng.uniform(110, 130)
    return voice(rng, d, [(0, f), (d, f * 1.45)], [(0, "uh"), (d, "uh")], [(0, 0), (0.04, 0.05), (0.06, 1), (d, 0)],
                 oq=0.6, asp_pts=[(0, 0), (0.01, 0.7), (0.05, 0)], scale=rng.uniform(0.95, 1.05))

@sound("guard_cough", 3, -16)
def _guard_cough(rng, i):
    d = 0.6
    n = N(d)
    y = np.zeros(n)
    t = 0.0
    for k in range(rng.integers(2, 4)):
        m = N(0.14)
        burst = voice(rng, 0.14, [(0, 140), (0.14, 110)], [(0, "a"), (0.14, "uh")], [(0, 0), (0.005, 1), (0.14, 0)],
                      oq=0.8, breath=0.6, asp_pts=[(0, 1), (0.14, 0.2)])
        y = place(y, burst * (1 - k * 0.25), t)
        t += rng.uniform(0.15, 0.2)
    return y

@sound("guard_burn", 3, -10)
def _guard_burn(rng, i):
    """A man on fire: a high, strained, wavering scream."""
    d = rng.uniform(1.0, 1.3)
    f = rng.uniform(300, 380)
    return voice(rng, d, [(0, f * 0.8), (0.1, f), (d * 0.8, f * 0.9), (d, f * 0.6)], [(0, "a"), (d * 0.5, "ae"), (d, "a")],
                 [(0, 0), (0.05, 1), (d * 0.8, 0.8), (d, 0)], oq=0.35, rough=0.25, jitter=0.03, vib=(0.04, 6.5),
                 bw_mult=1.4, scale=1.03)

@sound("guard_fall", 3, -10)
def _guard_fall(rng, i):
    """Falling into the Drop: a scream dropping away into the dark, then a far-off thud."""
    d = 2.2
    n = N(d)
    f = rng.uniform(280, 340)
    scream = voice(rng, 1.7, [(0, f), (0.2, f * 1.05), (1.7, f * 0.6)], [(0, "a"), (1.0, "a"), (1.7, "o")],
                   [(0, 0), (0.04, 1), (1.7, 0.0)], oq=0.38, rough=0.2, jitter=0.025, vib=(0.03, 6), bw_mult=1.3)
    scream = tv_lowpass(scream, keys(N(1.7), [(0, 9000), (1.7, 700)]))
    far = place(np.zeros(n), lp(thump(rng, 0.3, 70, 40, 0.05) + white(rng, N(0.3)) * env(N(0.3), 0.001, 0.02) * 0.4, 500) * 0.12, 1.9)
    return place(far, scream, 0)

@sound("brute_hurt", 3, -11)
def _brute_hurt(rng, i):
    d = 0.4
    f = rng.uniform(80, 95)
    return voice(rng, d, [(0, f * 1.2), (d, f * 0.8)], [(0, "uh"), (d, "o")], [(0, 0), (0.02, 1), (d, 0)],
                 oq=0.45, rough=0.5, scale=0.85, jitter=0.03)

@sound("brute_die", 2, -10)
def _brute_die(rng, i):
    d = 1.2
    f = rng.uniform(85, 100)
    return voice(rng, d, [(0, f * 1.2), (d * 0.6, f * 0.8), (d, f * 0.4)], [(0, "a"), (d, "o")],
                 [(0, 0), (0.03, 1), (d * 0.6, 0.6), (d, 0)], oq=0.5, rough=0.6, scale=0.84, jitter=0.04,
                 asp_pts=[(0, 0), (d * 0.7, 0), (d, 0.5)])

@sound("brute_roar", 2, -8)
def _brute_roar(rng, i):
    """The Gaoler lowers his shoulder: a deep, rough bellow."""
    d = 0.9
    f = rng.uniform(95, 115)
    return voice(rng, d, [(0, f * 0.8), (0.15, f * 1.1), (d, f * 0.9)], [(0, "uh"), (0.15, "a"), (d, "a")],
                 [(0, 0), (0.1, 1), (d * 0.8, 0.9), (d, 0)], oq=0.35, rough=0.7, scale=0.82, jitter=0.04, bw_mult=1.3)

@sound("hound_bark", 4, -10)
def _hound_bark(rng, i):
    """A big hound: a sharp, rough 'ruff' with a fast pitch fall."""
    d = rng.uniform(0.16, 0.22)
    f = rng.uniform(380, 460)
    return voice(rng, d, [(0, f * 1.1), (0.03, f), (d, f * 0.6)], [(0, "u"), (0.025, "a"), (d, "uh")],
                 [(0, 0), (0.008, 1), (d * 0.5, 0.6), (d, 0)], oq=0.35, rough=0.6, scale=1.25, jitter=0.05,
                 breath=0.25, bw_mult=1.6)

@sound("hound_yelp", 3, -12)
def _hound_yelp(rng, i):
    d = 0.22
    f = rng.uniform(800, 950)
    return voice(rng, d, [(0, f), (0.04, f * 1.15), (d, f * 0.6)], [(0, "i"), (d, "e")], [(0, 0), (0.01, 1), (d, 0)],
                 oq=0.4, scale=1.35, jitter=0.03, bw_mult=1.3)

@sound("hound_die", 2, -12)
def _hound_die(rng, i):
    d = 0.8
    f = rng.uniform(650, 750)
    return voice(rng, d, [(0, f * 1.1), (d, f * 0.5)], [(0, "i"), (d, "u")], [(0, 0), (0.02, 1), (d * 0.5, 0.5), (d, 0)],
                 oq=0.5, scale=1.35, jitter=0.04, vib=(0.05, 9), breath=0.15)

@sound("hound_sniff", 2, -18)
def _hound_sniff(rng, i):
    d = 0.4
    n = N(d)
    y = np.zeros(n)
    for k in range(3):
        m = N(0.07)
        y = place(y, bp(white(rng, m), 1800, 7000) * keys(m, [(0, 0), (0.02, 1), (0.07, 0)]), k * rng.uniform(0.1, 0.13))
    return y

@sound("player_hurt", 4, -11)
def _player_hurt(rng, i):
    d = rng.uniform(0.25, 0.32)
    f = rng.uniform(140, 165)
    return voice(rng, d, [(0, f * 1.3), (0.05, f * 1.1), (d, f * 0.85)], [(0, rng.choice(["uh", "a"])), (d, "uh")],
                 [(0, 0), (0.008, 1), (d * 0.5, 0.6), (d, 0)], oq=0.42, rough=0.2, scale=1.04,
                 asp_pts=[(0, 0), (d * 0.6, 0), (d, 0.5)])

@sound("player_die", 1, -10)
def _player_die(rng, i):
    d = 1.3
    f = 150
    return voice(rng, d, [(0, f * 1.2), (0.2, f), (d, f * 0.5)], [(0, "a"), (d * 0.6, "uh"), (d, "m")],
                 [(0, 0), (0.03, 1), (d * 0.6, 0.5), (d, 0)], oq=0.5, rough=0.35, scale=1.04, jitter=0.03,
                 asp_pts=[(0, 0), (d * 0.8, 0), (d, 0.6)])

# --- The crowd ------------------------------------------------------------------------

def _crowd(rng, d, people, shout_pts, f0_range, vowels, f0_bend=(0.9, 1.15), cheer=True, syllables=0.0):
    """Many voices at once, each with its own pitch, vowel and timing, heard from the stands."""
    n = N(d)
    y = np.zeros(n)
    for p in range(people):
        f = rng.uniform(*f0_range) * (1.8 if rng.random() < 0.3 else 1.0)    # some higher voices
        start = rng.uniform(0, d * 0.15)
        length = d - start - rng.uniform(0, d * 0.2)
        if length < 0.2:
            continue
        v0, v1 = rng.choice(vowels), rng.choice(vowels)
        amp = [(0, 0), (min(0.15, length * 0.2), 1), (length, 0)]
        if syllables:
            # Talk: a stream of syllables.
            ts = np.arange(0, length, 1 / syllables)
            amp = [(0, 0)] + [(t, rng.uniform(0.2, 1) if k % 2 == 0 else 0.05) for k, t in enumerate(ts[1:])] + [(length, 0)]
        v = voice(rng, length, [(0, f * f0_bend[0]), (length * 0.3, f * f0_bend[1]), (length, f * f0_bend[0])],
                  [(0, v0), (length, v1)], amp, oq=rng.uniform(0.35, 0.6), rough=rng.uniform(0, 0.3),
                  jitter=0.03, scale=rng.uniform(0.92, 1.15) * (1.12 if f > 200 else 1.0), block=128)
        y = place(y, v * rng.uniform(0.4, 1.0), start)
    y *= keys(n, shout_pts)
    y = lp(y, 5000)                   # the stands are a way off
    return y

@sound("crowd_cheer", 2, -11)
def _crowd_cheer(rng, i):
    d = 2.8
    n = N(d)
    y = _crowd(rng, d, 36, [(0, 0.3), (0.3, 1), (1.6, 0.8), (d, 0)], (100, 160), ["a", "e", "ae", "o"])
    claps = grains(rng, n, 160, 0.2, d - 0.3, lambda r, k: bp(white(r, N(0.012)), 800, 5000) * env(N(0.012), 0.0003, 0.003) * r.uniform(0.1, 0.4))
    stomp = sum(place(np.zeros(n), thump(rng, 0.2, 60, 40, 0.05) * 0.3, t) for t in np.arange(0.3, d - 0.4, 0.42))
    return y + claps * 0.6 + stomp

@sound("crowd_roar", 1, -9)
def _crowd_roar(rng, i):
    d = 3.5
    n = N(d)
    y = _crowd(rng, d, 48, [(0, 0.2), (0.25, 1), (2.2, 0.9), (d, 0)], (110, 170), ["a", "o", "e"], f0_bend=(0.95, 1.25))
    claps = grains(rng, n, 260, 0.2, d - 0.3, lambda r, k: bp(white(r, N(0.012)), 800, 5000) * env(N(0.012), 0.0003, 0.003) * r.uniform(0.1, 0.4))
    return y + claps * 0.6

@sound("crowd_ooh", 2, -12)
def _crowd_ooh(rng, i):
    d = 1.6
    return _crowd(rng, d, 28, [(0, 0), (0.25, 1), (1.0, 0.7), (d, 0)], (100, 150), ["oo", "o"], f0_bend=(0.95, 1.2))

@sound("crowd_boo", 1, -12)
def _crowd_boo(rng, i):
    d = 2.0
    return _crowd(rng, d, 30, [(0, 0), (0.3, 1), (1.4, 0.7), (d, 0)], (90, 130), ["u", "oo"], f0_bend=(1.0, 0.85))

@sound("crowd", 1, -24, loop=True)
def _crowd_loop(rng, i):
    """The stands between moments: a restless murmur of talk."""
    d = 6.0
    y = _crowd(rng, d + 0.6, 26, [(0, 1), (d + 0.6, 1)], (100, 150), ["a", "e", "i", "o", "u", "uh", "er"], syllables=4.5)
    return loopify(lp(y, 2500), 0.6)

# ---------------------------------------------------------------------------------

# --- Bosses ------------------------------------------------------------------------------

def _chain_links(rng, n, t0, t1, count, f_lo=2200, f_hi=5200, amp=1.0):
    """Iron links knocking together: short, bright, inharmonic tinks."""
    def link(r, k):
        f = r.uniform(f_lo, f_hi)
        m = N(0.05)
        return (modes(m, [f, f * 1.47, f * 2.21], [1, 0.6, 0.3], [0.018, 0.012, 0.007], r)
                + bp(white(r, m), 2500, 10000) * env(m, 0.0002, 0.002) * 0.6) * r.uniform(0.3, 1) * amp
    return grains(rng, n, count, t0, t1, link, 1.0)

@sound("chain_rattle", 3, -13)
def _chain_rattle(rng, i):
    """A length of chain swung overhead: a whirring swish with links clattering on each turn."""
    d = 0.9
    n = N(d)
    t = tt(n)
    swing = whoosh(rng, d, [(0, 500), (d, 900)], q=1.4, amp_pts=[(0, 0.1), (0.2, 0.6), (d, 0.8)])
    swing *= 0.6 + 0.4 * np.sin(2 * np.pi * 3.2 * t) ** 2
    return swing + _chain_links(rng, n, 0.0, d, 60, amp=0.8)

@sound("chain_throw", 3, -11)
def _chain_throw(rng, i):
    """The lasso let fly: a whip of air and the chain paying out link by link."""
    d = 0.7
    n = N(d)
    crack = whoosh(rng, 0.25, [(0, 600), (0.25, 2400)], q=2.0, amp_pts=[(0, 0), (0.18, 1), (0.25, 0)])
    pay = _chain_links(rng, n, 0.05, 0.6, 45)
    return place(np.zeros(n), crack, 0) + pay * np.linspace(1, 0.3, n)

@sound("chain_snap", 2, -10)
def _chain_snap(rng, i):
    """A chain yanked taut, then whipping loose."""
    d = 0.5
    n = N(d)
    jerk = modes(n, [420, 980, 1700], [1, 0.5, 0.3], [0.08, 0.05, 0.03], rng) * 0.6
    return jerk + _chain_links(rng, n, 0.0, 0.35, 30, amp=1.2) + bp(white(rng, n), 1500, 7000) * env(n, 0.0005, 0.01)

@sound("keys", 3, -16)
def _keys(rng, i):
    """The Gaolwarden's great ring of keys jangling as he walks."""
    d = 0.45
    n = N(d)
    return _chain_links(rng, n, 0.0, 0.3, 14, f_lo=1800, f_hi=3600) + _chain_links(rng, n, 0.0, 0.3, 6, f_lo=4000, f_hi=6500, amp=0.5)

@sound("manacle", 2, -12)
def _manacle(rng, i):
    """Iron cuffs snapping shut."""
    d = 0.45
    n = N(d)
    y = np.zeros(n)
    for k, at in enumerate((0.0, 0.07)):
        m = N(0.3)
        f = rng.uniform(1300, 1700)
        snap = modes(m, [f, f * 2.2, f * 3.9], [1, 0.5, 0.3], [0.09, 0.05, 0.03], rng) + bp(white(rng, m), 2000, 9000) * env(m, 0.0002, 0.003)
        y = place(y, snap * (1 - 0.3 * k), at)
    return y

@sound("cell_doors", 2, -9)
def _cell_doors(rng, i):
    """Cell doors thrown open: bolts drawn, rusty hinges groaning, iron bars banging back."""
    d = 1.6
    n = N(d)
    t = tt(n)
    bolt = place(np.zeros(n), modes(N(0.2), [900, 2100], [1, 0.4], [0.05, 0.03], rng) * 0.8, 0.0)
    f = keys(n, [(0, 0), (0.15, 0), (0.2, 160), (1.0, 230), (1.1, 0)])
    rate = np.cumsum(f) / SR
    pulses = np.diff(np.floor(rate), prepend=0.0)
    groan = resonators(pulses, [310, 740, 1500], [14, 12, 10], [1, 0.7, 0.4]) * keys(n, [(0, 0), (0.2, 1), (1.0, 0.7), (1.1, 0)])
    bang = place(np.zeros(n), (modes(N(0.5), [180, 410, 870, 1400], [1, 0.7, 0.5, 0.3], [0.2, 0.12, 0.08, 0.05], rng) + thump(rng, 0.5, 90, 50, 0.06)) * 1.2, 1.12)
    scrape = bp(white(rng, n), 600, 2600) * keys(n, [(0, 0), (0.2, 0.5), (1.0, 0.35), (1.1, 0)]) * (0.6 + 0.4 * np.sin(2 * np.pi * 7 * t))
    groan = groan / (np.max(np.abs(groan)) + 1e-9) * 1.4
    return bolt + groan + scrape * 0.5 + bang * 0.45

@sound("harpoon", 3, -11)
def _harpoon(rng, i):
    """A harpoon thrown: a heavy shaft through the air and the wet rope hissing after it."""
    d = 0.8
    n = N(d)
    shaft = whoosh(rng, 0.35, [(0, 300), (0.35, 1200)], q=2.2, amp_pts=[(0, 0), (0.25, 1), (0.35, 0)])
    rope = bp(white(rng, n), 1200, 5000) * keys(n, [(0, 0), (0.15, 0.4), (d, 0)]) * (0.6 + 0.4 * smooth_noise(rng, n, 40))
    return place(np.zeros(n), shaft, 0) + rope * 0.5

@sound("reel", 2, -13)
def _reel(rng, i):
    """Hauling in: a ratchet clicking fast and the rope creaking taut."""
    d = 0.8
    n = N(d)
    rate = keys(n, [(0, 18), (d, 28)])
    ph = np.cumsum(rate) / SR
    ticks = resonators(np.diff(np.floor(ph), prepend=0.0), [1900, 3300], [18, 14], [1, 0.5])
    creak = resonators(np.diff(np.floor(np.cumsum(keys(n, [(0, 60), (d, 90)])) / SR), prepend=0.0), [420, 900], [10, 8], [1, 0.5])
    return ticks + creak * 0.5

@sound("flood", 1, -8)
def _flood(rng, i):
    """Sluices opened: a deep surge of water pouring in, churning, settling."""
    d = 3.2
    n = N(d)
    roar = lp(brown(rng, n), 500) * keys(n, [(0, 0), (0.3, 1), (1.6, 0.8), (d, 0)]) * 1.4
    rush = bp(pink(rng, n), 300, 3000) * keys(n, [(0, 0), (0.4, 0.8), (2.0, 0.5), (d, 0)]) * (0.7 + 0.3 * smooth_noise(rng, n, 3))
    bubbles = grains(rng, n, 80, 0.2, 2.8, lambda r, k: _bubble(r, r.uniform(150, 900), r.uniform(0.03, 0.09)) * r.uniform(0.1, 0.5), 0.5)
    return roar + rush + bubbles

@sound("submerge", 2, -11)
def _submerge(rng, i):
    """Slipping under: a heavy gulp of water and a rush of bubbles."""
    d = 1.0
    n = N(d)
    gulp = thump(rng, d, 160, 70, 0.1, attack=0.02) * 0.8
    bubbles = grains(rng, n, 30, 0.05, 0.8, lambda r, k: _bubble(r, r.uniform(180, 600), r.uniform(0.04, 0.1)) * r.uniform(0.3, 1), 1.2)
    return gulp + bubbles

@sound("bubbles", 1, -18, loop=True)
def _bubbles(rng, i):
    """Something big moving under the water."""
    d = 3.0
    n = N(d)
    b = grains(rng, n, 70, 0.0, d, lambda r, k: _bubble(r, r.uniform(150, 700), r.uniform(0.03, 0.1)) * r.uniform(0.2, 1), 0)
    churn = lp(brown(rng, n), 300) * 0.4
    return loopify(b + churn, 0.3)

@sound("anvil", 3, -7)
def _anvil(rng, i):
    """The Forgemaster's hammer on stone: a huge iron ring, a ground-shaking thud, grit flying."""
    d = 2.2
    n = N(d)
    f0 = rng.uniform(260, 320)
    ring = modes(n, [f0, f0 * 2.76, f0 * 5.4, f0 * 8.9, f0 * 13.3], [1, 0.8, 0.5, 0.3, 0.15], [0.9, 0.6, 0.35, 0.2, 0.1], rng)
    boom = thump(rng, d, 70, 32, 0.25) * 2.0
    grit = grains(rng, n, 30, 0.0, 0.5, lambda r, k: bp(white(r, N(0.03)), 1500, 8000) * env(N(0.03), 0.0005, 0.008) * r.uniform(0.2, 0.7), 2)
    return ring * 0.7 + boom + grit + bp(white(rng, n), 800, 9000) * env(n, 0.0002, 0.01) * 1.5

@sound("quench", 2, -9)
def _quench(rng, i):
    """Red-hot iron plunged into water: a violent, roaring hiss that dies to a crackle."""
    d = 2.0
    n = N(d)
    hiss = bp(white(rng, n), 2500, 11000) * keys(n, [(0, 0), (0.02, 1), (0.6, 0.6), (d, 0)]) * (0.7 + 0.3 * smooth_noise(rng, n, 25))
    boil = grains(rng, n, 120, 0.0, 1.6, lambda r, k: _bubble(r, r.uniform(500, 2500), r.uniform(0.005, 0.02)) * r.uniform(0.1, 0.5), 1)
    body = lp(brown(rng, n), 300) * env(n, 0.01, 0.4) * 0.8
    return hiss * 1.2 + boil + body

@sound("pitmaster_laugh", 3, -10)
def _pitmaster_laugh(rng, i):
    """The showman's laugh: a run of 'ha's, booming then falling away."""
    count = int(rng.integers(4, 7))
    d = 0.16 * count + 0.5
    n = N(d)
    y = np.zeros(n)
    f = rng.uniform(140, 165)
    for k in range(count):
        dd = 0.15
        fk = f * (1.15 - 0.06 * k)
        h = voice(rng, dd, [(0, fk * 1.1), (dd, fk * 0.85)], [(0, "a"), (dd, "a")], [(0, 0), (0.02, 1), (dd, 0)],
                  oq=0.42, asp_pts=[(0, 1), (0.03, 0)], scale=0.92, rough=0.15)
        y = place(y, h * (1 - 0.1 * k), 0.16 * k)
    return y

def _boss_voice(rng, kind, d, f, vowels, scale, rough, oq=0.42, **kw):
    """Shout, hurt or die, from one throat."""
    if kind == "shout":
        return voice(rng, d, [(0, f * 0.85), (0.1, f * 1.15), (d * 0.75, f * 1.05), (d, f * 0.8)], vowels,
                     [(0, 0), (0.06, 1), (d * 0.75, 0.9), (d, 0)], oq=oq * 0.85, rough=rough, scale=scale, jitter=0.03, **kw)
    if kind == "hurt":
        return voice(rng, d, [(0, f * 1.2), (d, f * 0.8)], vowels, [(0, 0), (0.02, 1), (d * 0.6, 0.6), (d, 0)],
                     oq=oq, rough=rough, scale=scale, jitter=0.03, **kw)
    return voice(rng, d, [(0, f * 1.2), (d * 0.5, f), (d, f * 0.4)], vowels, [(0, 0), (0.04, 1), (d * 0.6, 0.7), (d, 0)],
                 oq=oq, rough=rough * 1.2, scale=scale, jitter=0.05, asp_pts=[(0, 0), (d * 0.7, 0), (d, 0.5)], **kw)

def _iron_mask(x):
    """A voice behind an iron mask: hollow and boxy."""
    return resonators(x, [700, 1450, 2600], [7, 9, 10], [0.9, 0.6, 0.3]) * 0.6 + lp(x, 2600) * 0.6

BOSS_VOICES = {
    # name: (f0, formant scale, roughness, vowels for shout/hurt/die, post-process)
    "warden": (100, 0.86, 0.45, ("o", "uh", "a"), _iron_mask),
    "sluice": (85, 0.8, 0.7, ("u", "o", "o"), lambda x: tv_lowpass(x, np.full(len(x), 1400.0)) * 1.3),
    "forge": (78, 0.8, 0.55, ("a", "uh", "a"), _iron_mask),
    "pitmaster": (150, 0.93, 0.15, ("a", "uh", "a"), None),
}
for _name, (_f, _sc, _rough, _vow, _post) in BOSS_VOICES.items():
    for _kind, _dur, _count, _lvl in (("shout", 0.8, 3, -8), ("hurt", 0.35, 4, -11), ("die", 1.8, 1, -8)):
        def _make(rng, i, f=_f, sc=_sc, rough=_rough, vow=_vow, post=_post, kind=_kind, dur=_dur):
            v = vow[("shout", "hurt", "die").index(kind)]
            f = f * rng.uniform(0.95, 1.05)
            y = _boss_voice(rng, kind, dur * rng.uniform(0.9, 1.1), f, [(0, v), (dur, "uh" if kind != "shout" else v)], sc, rough)
            return post(y) if post is not None else y
        sound(f"{_name}_{_kind}", _count, _lvl)(_make)

# --- The floors' machinery: gates, the cage, planks, sluices, tanks, carts -------------------

def _creak(rng, dur, f_lo, f_hi, rate):
    """Wood under strain: a stick-slip friction squeal (a rough sawtooth whose pitch wanders),
    shaped by the resonances of a long board."""
    n = N(dur)
    f = keys(n, [(0, f_lo), (dur * 0.5, (f_lo + f_hi) / 2), (dur, f_hi)]) * (1 + 0.06 * smooth_noise(rng, n, rate))
    ph = np.cumsum(f) / SR
    saw = 2 * (ph % 1) - 1
    stick = (smooth_noise(rng, n, rate * 6) > -0.3).astype(float)   # it catches and slips
    y = resonators(saw * stick, [f_lo * 1.0, 820, 1650, 2900], [8, 6, 7, 9], [0.4, 0.6, 0.35, 0.2])
    return y * keys(n, [(0, 0), (dur * 0.15, 1), (dur * 0.8, 0.8), (dur, 0)])

@sound("portcullis", 1, -8)
def _portcullis(rng, i):
    """A portcullis winched up: a heavy ratchet clacking, chains, iron grinding in its grooves, then a boom."""
    d = 2.6
    n = N(d)
    clacks = grains(rng, n, 26, 0.0, 2.1, lambda r, k: modes(N(0.08), [r.uniform(700, 900), 1900, 3300], [1, 0.4, 0.2], [0.03, 0.02, 0.01], r) * r.uniform(0.5, 1))
    grind = bp(pink(rng, n), 200, 1600) * keys(n, [(0, 0), (0.2, 0.5), (2.0, 0.5), (2.2, 0)]) * (0.7 + 0.3 * smooth_noise(rng, n, 8))
    chain = _chain_links(rng, n, 0.0, 2.1, 50, f_lo=1500, f_hi=3500, amp=0.5)
    boom = place(np.zeros(n), thump(rng, 0.5, 80, 40, 0.15) + modes(N(0.5), [140, 380, 610], [1, 0.5, 0.3], [0.3, 0.2, 0.1], rng) * 0.5, 2.15)
    return clacks * 0.7 + grind * 0.8 + chain + boom

@sound("winch", 2, -12)
def _winch(rng, i):
    """The cage's winch: a slow ratchet, a long groan of rope and timber, chain running over a pulley."""
    d = 2.4
    n = N(d)
    ratchet = grains(rng, n, 18, 0.0, d, lambda r, k: click(r, N(0.01), 500, 3000, 0.004) * r.uniform(0.5, 1))
    groan = _creak(rng, d, 110, 160, 1.5) * 0.6
    chain = _chain_links(rng, n, 0.0, d, 70, f_lo=1400, f_hi=3200, amp=0.4)
    return ratchet + groan + chain

@sound("cage_land", 2, -10)
def _cage_land(rng, i):
    """The cage bumping down onto the floor: a timber thud, iron bars rattling, a chain going slack."""
    d = 0.9
    n = N(d)
    thud = thump(rng, d, 120, 55, 0.09) + resonators(white(rng, n) * env(n, 0.001, 0.01), [180, 420, 900], [6, 7, 8], [0.6, 0.4, 0.2])
    bars = modes(n, [620, 1530, 2900], [0.4, 0.3, 0.2], [0.25, 0.15, 0.08], rng)
    return thud + bars + _chain_links(rng, n, 0.05, 0.6, 25, amp=0.6)

@sound("plank_creak", 4, -12)
def _plank_creak(rng, i):
    """A rotten board groaning under a heavy step."""
    d = rng.uniform(0.35, 0.6)
    return _creak(rng, d, rng.uniform(140, 220), rng.uniform(200, 320), rng.uniform(3, 7))

@sound("plank_break", 3, -8)
def _plank_break(rng, i):
    """Boards splintering and giving way: a sharp crack, tearing fibres, broken wood clattering down."""
    d = 1.1
    n = N(d)
    crack = bp(white(rng, n), 800, 7000) * env(n, 0.0003, 0.012) * 1.5 + thump(rng, d, 160, 60, 0.05)
    tear = grains(rng, n, 60, 0.0, 0.35, lambda r, k: click(r, N(0.006), 600, 5000, 0.002) * r.uniform(0.3, 1), 3.0)
    snaps = grains(rng, n, 6, 0.02, 0.3, lambda r, k: resonators(white(r, N(0.15)) * env(N(0.15), 0.0005, 0.008), [r.uniform(300, 600), r.uniform(900, 1400)], [10, 10], [0.6, 0.4]))
    clatter = grains(rng, n, 10, 0.25, 0.9, lambda r, k: _crate_knock(r, N(0.12)) * r.uniform(0.2, 0.6), 2.0)
    return crack + tear + snaps * 1.2 + clatter

@sound("sluice", 1, -7)
def _sluice(rng, i):
    """A sluice gate bursting open: a heavy timber bang, the gate slamming back, and a roaring rush of water."""
    d = 2.4
    n = N(d)
    bang = thump(rng, 0.6, 140, 50, 0.12) + resonators(white(rng, N(0.6)) * env(N(0.6), 0.0005, 0.02), [160, 380, 760], [6, 7, 8], [0.8, 0.5, 0.3])
    rush = bp(pink(rng, n), 250, 4000) * keys(n, [(0, 0), (0.1, 1), (1.2, 0.8), (d, 0)]) * (0.8 + 0.2 * smooth_noise(rng, n, 6))
    roar = lp(brown(rng, n), 400) * keys(n, [(0, 0), (0.15, 1), (d, 0)]) * 1.2
    return place(np.zeros(n), bang, 0) + rush + roar

@sound("tank_tip", 2, -9)
def _tank_tip(rng, i):
    """A full quench tank toppling: staves creak, it booms on the floor and the water gushes out."""
    d = 1.6
    n = N(d)
    creak = _creak(rng, 0.3, 160, 120, 5)
    boom = thump(rng, 0.8, 90, 45, 0.18) + modes(N(0.8), [230, 560, 1150], [0.7, 0.4, 0.2], [0.4, 0.2, 0.1], rng) * 0.5
    gush = bp(pink(rng, n), 300, 3500) * keys(n, [(0, 0), (0.32, 0), (0.4, 1), (d, 0)])
    bubbles = grains(rng, n, 30, 0.35, 1.3, lambda r, k: _bubble(r, r.uniform(200, 800), r.uniform(0.03, 0.08)) * r.uniform(0.2, 0.5), 1.0)
    return place(np.zeros(n), creak, 0) + place(np.zeros(n), boom, 0.3) + gush + bubbles

@sound("cart_roll", 1, -14, loop=True)
def _cart_roll(rng, i):
    """An ore cart rolling: iron wheels rumbling over the rail joints, the ore shifting inside."""
    d = 2.0
    n = N(d)
    rumble = lp(brown(rng, n), 300) * (0.8 + 0.2 * smooth_noise(rng, n, 10))
    joints = np.zeros(n)
    for at in np.arange(0.05, d, 0.25):
        joints = place(joints, thump(rng, 0.08, 200, 90, 0.02) + place(np.zeros(N(0.08)), click(rng, N(0.02), 800, 4000, 0.004) * 0.4, 0), at)
    grit = bp(white(rng, n), 1500, 6000) * 0.05 * (smooth_noise(rng, n, 20) > 0.5)
    squeal = modes(n, [2400, 3700], [0.03, 0.02], [5, 5], rng) * (0.5 + 0.5 * smooth_noise(rng, n, 2))
    return loopify(rumble + joints + grit + squeal, 0.2)

@sound("cart_crash", 3, -8)
def _cart_crash(rng, i):
    """A loaded cart slamming into the buffer: a great iron clang and the ore jolting."""
    d = 1.2
    n = N(d)
    f0 = rng.uniform(180, 240)
    clang = modes(n, [f0, f0 * 2.4, f0 * 4.1, f0 * 6.7], [1, 0.6, 0.4, 0.2], [0.5, 0.3, 0.18, 0.1], rng)
    hit = thump(rng, d, 110, 50, 0.08) + bp(white(rng, n), 800, 8000) * env(n, 0.0003, 0.01)
    ore = grains(rng, n, 25, 0.0, 0.4, lambda r, k: _crate_knock(r, N(0.05)) * r.uniform(0.1, 0.4), 4.0)
    return clang + hit + ore

# --- Ambience: the floors' far-off voices and machinery ------------------------------
# (The rest of the floors' ambience is recorded: see tools/audio/foley.py. The game plays
# these quietly and far away, through Ambience.gd.)

def _far(x, cutoff=2200):
    """Heard through stone from a few cells away: the highs gone, a little thinner."""
    return hp(lp(x, cutoff, 2), 120)

@sound("amb_moan", 4, -16)
def _amb_moan(rng, i):
    """A prisoner moaning in a far cell: a long, falling 'oh' that sinks into 'uh'."""
    d = rng.uniform(1.4, 2.1)
    f = rng.uniform(95, 135) * (1.6 if i == 3 else 1.0)       # one of them is a woman
    v0 = ["o", "oo", "a", "o"][i]
    x = voice(rng, d, [(0, f * 1.12), (d * 0.3, f * 1.05), (d, f * 0.78)], [(0, v0), (d * 0.6, v0), (d, "uh")],
              [(0, 0), (0.25, 0.8), (d * 0.5, 1), (d, 0)], oq=0.65, breath=0.12, rough=rng.uniform(0.05, 0.25),
              jitter=0.025, vib=(0.012, 4.5), scale=1.08 if i == 3 else rng.uniform(0.95, 1.03))
    return _far(x)

@sound("amb_cry", 3, -15)
def _amb_cry(rng, i):
    """Someone crying out down the corridor: a rising, breaking 'aah!' or 'hey...'."""
    d = rng.uniform(0.8, 1.1)
    f = rng.uniform(170, 230)
    v = ["a", "e", "ae"][i]
    x = voice(rng, d, [(0, f * 0.85), (0.15, f * 1.2), (d * 0.6, f * 1.1), (d, f * 0.7)], [(0, v), (d, "uh")],
              [(0, 0), (0.06, 1), (d * 0.55, 0.8), (d, 0)], oq=0.42, breath=0.07, rough=rng.uniform(0.2, 0.4),
              jitter=0.035, asp_pts=[(0, 0.5), (0.05, 0), (d, 0)], scale=rng.uniform(0.98, 1.06))
    return _far(x, 2600)

@sound("amb_sob", 2, -17)
def _amb_sob(rng, i):
    """Quiet sobbing: short catching breaths, each a small breathy 'uh'."""
    d = rng.uniform(2.0, 2.6)
    n = N(d)
    y = np.zeros(n)
    t = 0.05
    f = rng.uniform(150, 200) * (1.5 if i == 1 else 1.0)
    while t < d - 0.4:
        m = rng.uniform(0.16, 0.3)
        g = voice(rng, m, [(0, f * 1.1), (m, f * 0.85)], [(0, "uh"), (m, "er")], [(0, 0), (0.03, 1), (m, 0)],
                  oq=0.7, breath=0.25, jitter=0.04, asp_pts=[(0, 0.6), (0.04, 0.1), (m, 0.3)],
                  scale=1.06 if i == 1 else 1.0)
        y = place(y, g * rng.uniform(0.5, 1.0), t)
        t += m + rng.uniform(0.05, 0.25)
    inhale = bp(white(rng, N(0.45)), 600, 4000) * keys(N(0.45), [(0, 0), (0.3, 0.25), (0.45, 0)])
    y = place(y, inhale, d - 0.5)
    return _far(y, 2400)

@sound("amb_bellows", 3, -15)
def _amb_bellows(rng, i):
    """A great forge bellows worked across the hall: a slow draw, then the long push of air
    into the coals, the leather and the beam creaking."""
    d = rng.uniform(2.2, 2.8)
    n = N(d)
    draw = 0.9
    air = lp(pink(rng, n), 1100) * keys(n, [(0, 0), (draw * 0.6, 0.25), (draw, 0.1), (draw + 0.25, 1.0),
                                                (d * 0.8, 0.6), (d, 0)])
    roar = lp(brown(rng, n), 300) * keys(n, [(0, 0), (draw + 0.3, 0), (draw + 0.6, 0.7), (d, 0)]) * 0.8
    rate = keys(n, [(0, 6), (draw, 14), (draw + 0.2, 8), (d, 4)])
    ph = np.cumsum(rate * rng.uniform(0.8, 1.2)) / SR
    ticks = np.diff(np.floor(ph), prepend=0) * keys(n, [(0, 1), (draw + 0.4, 1), (draw + 0.6, 0.3), (d, 0.2)])
    creak = resonators(ticks, [rng.uniform(300, 420), rng.uniform(700, 900)], [12, 9], [1, 0.5]) * 0.9
    return _far(air * 1.4 + roar + creak, 1800)

@sound("amb_metal_tick", 4, -16)
def _amb_metal_tick(rng, i):
    """Hot iron ticking as it cools: a few tiny, bright, uneven ticks."""
    d = 0.9
    n = N(d)
    y = np.zeros(n)
    t = 0.0
    f0 = rng.uniform(2500, 4200)
    for k in range(rng.integers(2, 5)):
        m = N(0.08)
        tick = modes(m, [f0, f0 * 2.3, f0 * 3.9], [1, 0.5, 0.25], [0.012, 0.008, 0.005], rng)
        tick += bp(white(rng, m), 2000, 9000) * env(m, 0.0002, 0.002) * 0.8
        y = place(y, tick * rng.uniform(0.4, 1.0), t)
        t += rng.uniform(0.08, 0.3)
    return y

def normalize(x, level_db):
    """Scale to a target loudness (RMS of the loudest 50 ms). Sharp transients that would clip
    are soft-limited (up to about 6 dB), the way a real recording saturates, rather than
    pulling the whole sound down."""
    w = N(0.05)
    sq = x * x
    c = np.convolve(sq, np.ones(w) / w, mode="valid") if len(x) > w else sq
    loud = np.sqrt(np.max(c)) + 1e-9
    g = 10 ** (level_db / 20) / loud
    peak = np.max(np.abs(x)) * g
    if peak > 0.97 * 2.0:
        g *= 0.97 * 2.0 / peak
    y = x * g
    if np.max(np.abs(y)) > 0.7:
        # Soft knee from 0.7 up: transparent below it, tanh-shaped above.
        a = np.abs(y)
        over = a > 0.7
        a[over] = 0.7 + 0.27 * np.tanh((a[over] - 0.7) / 0.27)
        y = np.sign(y) * a
    return y

def trim(x):
    """Cut the tail once it has died away below -60 dB of the peak."""
    pk = np.max(np.abs(x)) + 1e-12
    idx = np.nonzero(np.abs(x) > pk * 1e-3)[0]
    end = min(len(x), (idx[-1] if len(idx) else 0) + N(0.02))
    return x[:max(end, N(0.03))]

def write(path, x, level_db, loop):
    x = np.nan_to_num(x)
    x = hp(x, 25)
    if not loop:
        x = trim(x)
    x = normalize(x, level_db)
    if not loop:
        fade = min(len(x) // 4, N(0.015))
        x[-fade:] *= np.linspace(1, 0, fade)
        x[:N(0.001)] *= np.linspace(0, 1, N(0.001))
    data = np.clip(x * 32767, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())

def main(only, synth=False):
    """Write the sounds in `only` (all if empty). Sounds that tools/audio/foley.py builds from
    recordings are skipped unless `synth` (--synth), which puts the synthesized ones back."""
    import foley
    recorded = set() if synth else foley.recorded()[0]
    os.makedirs(OUT, exist_ok=True)
    for name, (fn, count, level, loop) in S.items():
        if only and name not in only:
            continue
        if name in recorded:
            print(f"{name}: recorded (foley.py), skipped; --synth to synthesize it")
            continue
        for i in range(count):
            rng = np.random.default_rng(zlib.crc32(f"{name}:{i}".encode()))
            write(os.path.join(OUT, f"{name}_{i}.wav"), fn(rng, i), level, loop)
        print(f"{name}: {count}")

if __name__ == "__main__":
    args = sys.argv[1:]
    main({a for a in args if a != "--synth"}, "--synth" in args)

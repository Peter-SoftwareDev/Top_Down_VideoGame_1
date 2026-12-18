"""Synthesize placeholder footstep sounds, 4 variations per floor material.

Writes assets/audio/steps/<material>_<n>.wav (22.05 kHz, mono, 16-bit).
Materials: stone, brick, straw, iron, water, wood (planks), sand. The game picks up whatever WAVs
are in that folder with these names: stone, wood and water are recorded foley now
(tools/audio/foley.py), so this script skips them unless given --synth.
Run: python3 tools/audio/footsteps.py [--synth]
"""
import os, sys, wave
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "steps")
SR = 22050

def bandpass(x, lo, hi):
    """FFT band-pass with soft edges (no SciPy needed)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    mask = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) * 1 / (1 + (f / hi) ** 4)
    return np.fft.irfft(X * mask, len(x))

def env(n, attack, decay):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)

def stone(rng, dull=False):
    n = int(SR * 0.16)
    noise = rng.standard_normal(n)
    hi = 2400 if dull else 3600
    tap = bandpass(noise, 250, hi) * env(n, 0.001, 0.025)
    t = np.arange(n) / SR
    thump = np.sin(2 * np.pi * rng.uniform(90, 130) * t) * env(n, 0.002, 0.03) * 0.6
    scuff = bandpass(rng.standard_normal(n), 1500, 6000) * env(n, 0.01, 0.05) * 0.15
    return tap + thump + scuff

def straw(rng):
    n = int(SR * 0.3)
    out = np.zeros(n)
    for _ in range(rng.integers(18, 30)):      # many tiny crackles
        start = int(rng.uniform(0, 0.18) * SR)
        m = int(SR * rng.uniform(0.004, 0.012))
        if start + m < n:
            out[start:start + m] += rng.standard_normal(m) * np.hanning(m) * rng.uniform(0.3, 1.0)
    return bandpass(out, 1200, 7000) * env(n, 0.02, 0.12) * 0.8

def iron(rng):
    n = int(SR * 0.45)
    t = np.arange(n) / SR
    base = rng.uniform(380, 520)
    ring = sum(np.sin(2 * np.pi * base * r * t + rng.uniform(0, 6)) * a * np.exp(-t / d)
               for r, a, d in ((1.0, 0.5, 0.12), (2.76, 0.3, 0.08), (5.4, 0.2, 0.05), (8.9, 0.1, 0.03)))
    hit = bandpass(rng.standard_normal(n), 800, 8000) * env(n, 0.0005, 0.012)
    return (ring * 0.7 + hit) * env(n, 0.0008, 0.25)

def water(rng):
    n = int(SR * 0.35)
    t = np.arange(n) / SR
    slap = bandpass(rng.standard_normal(n), 400, 5000) * env(n, 0.003, 0.05)
    bubbles = np.zeros(n)
    for _ in range(rng.integers(3, 6)):        # rising "bloop" chirps
        start = int(rng.uniform(0.02, 0.15) * SR); m = int(SR * rng.uniform(0.03, 0.06))
        if start + m < n:
            tt = np.arange(m) / SR
            f0 = rng.uniform(500, 900)
            bubbles[start:start + m] += np.sin(2 * np.pi * (f0 * tt + 4000 * tt * tt)) * np.hanning(m) * 0.35
    return slap + bubbles

def wood(rng):
    """A hollow plank knock (a low resonance under the boards) plus a short creak."""
    n = int(SR * 0.4)
    t = np.arange(n) / SR
    f0 = rng.uniform(140, 190)
    knock = sum(np.sin(2 * np.pi * f0 * r * t + rng.uniform(0, 6)) * a * np.exp(-t / d)
                for r, a, d in ((1.0, 0.6, 0.06), (2.3, 0.3, 0.035), (4.1, 0.15, 0.02)))
    tap = bandpass(rng.standard_normal(n), 300, 3000) * env(n, 0.001, 0.015)
    creak = np.zeros(n)
    if rng.uniform() < 0.75:                     # the rotten boards complain
        start = int(rng.uniform(0.04, 0.1) * SR); m = int(SR * rng.uniform(0.12, 0.2))
        tt = np.arange(m) / SR
        f = rng.uniform(320, 520) + 140 * np.sin(2 * np.pi * rng.uniform(2, 5) * tt)
        saw = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * (rng.uniform(0.2, 1, m) > 0.55)
        creak[start:start + m] = bandpass(saw, 400, 3500) * np.hanning(m) * 0.25
    return knock * 0.8 + tap + creak

def sand(rng):
    """Soft grit: a muffled thud and a fine crunch."""
    n = int(SR * 0.25)
    thud = bandpass(rng.standard_normal(n), 80, 600) * env(n, 0.004, 0.03)
    crunch = bandpass(rng.standard_normal(n) * (rng.uniform(0, 1, n) > 0.7), 1500, 6000) * env(n, 0.01, 0.07) * 0.4
    return thud + crunch

GEN = {"stone": lambda r: stone(r), "brick": lambda r: stone(r, dull=True), "straw": straw, "iron": iron, "water": water, "wood": wood, "sand": sand}
LEVEL = {"stone": 0.45, "brick": 0.4, "straw": 0.35, "iron": 0.55, "water": 0.5, "wood": 0.5, "sand": 0.3}

def write(path, x):
    x = x / (np.max(np.abs(x)) + 1e-9)
    fade = min(len(x), int(SR * 0.01))
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (x * 32767 * 0.9).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())

if __name__ == "__main__":
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import foley
    recorded = set() if "--synth" in sys.argv[1:] else foley.recorded()[1]
    os.makedirs(OUT, exist_ok=True)
    for mat, fn in GEN.items():
        if mat in recorded:
            print(f"{mat}: recorded (foley.py), skipped")
            continue
        for i in range(4):
            rng = np.random.default_rng(sum(map(ord, mat)) * 10 + i)   # same sounds every run
            write(os.path.join(OUT, f"{mat}_{i}.wav"), fn(rng) * LEVEL[mat])
    print("Wrote footsteps to", OUT)

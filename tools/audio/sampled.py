"""Render a piece with RECORDED instruments instead of the synthesized models.

The composition stays exactly what the piece's code plays: this runs the piece's own layer
functions, and as each instrument is called, captures its notes (with the tune's ornaments
turned into real grace notes) and the loudness the synthesized part had. The notes are then
played through a SoundFont of real instrument recordings (FluidSynth), each part matched to the
loudness of the part it replaces, panned the same way, and put through the same hall, loop fold
and soft limiter. Parts with no good recording to stand in for them (the bodhran, bones, reed
drones, wind) keep their synthesized models.

SoundFont: MuseScore General (MIT licence; parts public domain / CC0), from the Ubuntu package
musescore-general-soundfont-lossless; FluidSynth from the fluidsynth package. Its "Expr."
instruments (strings, fiddle, whistle, horns) take their loudness from MIDI CC2 (breath), which
lets a note swell and fade like a player's.

  python3 tools/audio/sampled.py danger [OUTDIR]
Writes <OUTDIR or assets/audio/music>/danger_<layer>.ogg.
"""
import os, sys, subprocess, tempfile
import numpy as np
import mido

HERE = os.path.dirname(__file__)
sys.path.insert(0, HERE)
import sfx
import music
import celtic as C
import celtic_moods as M
from sfx import SR, N

SF = "/usr/share/sounds/sf2/MuseScore_General_Full.sf2"
TPS = 1920          # MIDI ticks per second (960 per beat at 120 BPM)


# --- Which recording plays which part: (bank, program, driven by CC2) --------------------------------
def patch_for(kind, art, pitch):
    low = pitch < 41
    table = {
        "fiddle": (17, 110, True), "whistle": (17, 78, True), "pipes": (0, 109, False),
        "horns": (17, 60, True), "harp": (0, 46, False), "bouzouki": (8, 25, False),
        "timpani": (0, 47, False), "war": (0, 116, False),
    }
    if kind in table:
        return table[kind]
    if kind == "cello":            # a section with the cello's body: celli, or basses down low
        art = art.replace("low", "")
        return {"trem": (51 if low else 41, 44, True), "short": (50 if low else 40, 48, False)}.get(art, (51 if low else 41, 49, True))
    art = art.replace("low", "")
    return {"trem": (21, 44, True), "short": (20, 48, False)}.get(art, (21, 49, True))   # violins


# Per-part adjustments after loudness matching, where a recording's own character needs it: the
# basses' recorded notes ring on much longer than the synthesized ones, so they pile up.
TRIM = {("cello", "shortlow"): 0.5}


# --- Capturing the notes ------------------------------------------------------------------------------
class Capture:
    def __init__(self):
        self.parts = {}
        self.pending = []
        self.fold_args = None


cap = Capture()
ORIG = {}


class TremList(list):
    """The notes tremolo() chopped up, remembering the held notes they came from."""
    orig = []


def _melodic(notes, st, kind):
    """A tune's notes, with the ornaments the synthesized players add written out as grace notes."""
    ev = []
    notes = sorted(notes)
    g = 0.025 if kind == "pipes" else 0.035
    for i, (e, l, m, o) in enumerate(notes):
        t0, t1 = st.at(e), st.at(e + l)
        nxt = notes[i + 1] if i + 1 < len(notes) else None
        joined = nxt is not None and abs(nxt[0] - (e + l)) < 1e-6
        end = t1 + (0.015 if joined else -0.03)
        v = st.accent(e)
        start = t0
        if o == "c" or (kind == "pipes" and st.onbeat(e) and o == ""):
            ev.append((t0, g, C.upper(round(m), st.scale), v * 0.75))
            start = t0 + g
        if o == "r" and l >= 3:
            a1, a2 = st.at(e + l / 3), st.at(e + 2 * l / 3)
            ev += [(start, a1 - start, m, v), (a1, g, C.upper(round(m), st.scale), v * 0.75),
                   (a1 + g, a2 - a1 - g, m, v * 0.9), (a2, g, C.lower(round(m), st.scale), v * 0.75),
                   (a2 + g, end - a2 - g, m, v * 0.9)]
        else:
            ev.append((start, end - start, m, v))
    return ev


def _wrap():
    ORIG.update(section=M.section, horns=M.horns, tremolo=M.tremolo, war_drum=M.war_drum,
                timp_roll=M.timp_roll, fiddle=C.fiddle, whistle=C.whistle, pipes=C.pipes,
                harp=C.harp, bouzouki=C.bouzouki, put=M.Piece.put, fold=M.Piece.fold)

    def tremolo(notes, rate=0.065):
        r = TremList(ORIG["tremolo"](notes, rate))
        r.orig = list(notes)
        return r

    def section(rng, notes, total, kind="violin", *a, **k):
        y = ORIG["section"](rng, notes, total, kind, *a, **k)
        if isinstance(notes, TremList):
            ev, art = notes.orig, "trem"
        else:
            ev, art = notes, "short" if np.median([l for t, l, m, v in notes]) < 0.25 else "long"
        low = "low" if np.median([m for t, l, m, v in ev]) < 41 else ""
        cap.pending.append(((kind, art + low), list(ev)))
        return y

    def horns(rng, notes, total, *a, **k):
        y = ORIG["horns"](rng, notes, total, *a, **k)
        cap.pending.append((("horns", ""), list(notes)))
        return y

    def tune(kind):
        def f(rng, notes, total, *a, **k):
            y = ORIG[kind](rng, notes, total, *a, **k)
            st = k.get("st") or next((x for x in a if isinstance(x, C.Style)), C.JIG)
            cap.pending.append(((kind, ""), _melodic(notes, st, kind)))
            return y
        return f

    def harp(rng, m, dur=2.2, vel=1.0):
        cap.pending.append((("harp", ""), [(0.0, dur, m, vel)]))
        return ORIG["harp"](rng, m, dur, vel)

    def bouzouki(rng, tones, down=True, vel=1.0, ring=1.0):
        order = tones if down else tones[::-1]
        cap.pending.append((("bouzouki", ""), [(k * 0.011, ring + 0.04, m, vel) for k, m in enumerate(order)]))
        return ORIG["bouzouki"](rng, tones, down, vel, ring)

    def timp_roll(rng, m, dur, v0=0.15, v1=0.8):
        ev, t = [], 0.0
        while t < dur:
            ev.append((t, 0.06, m, v0 + (v1 - v0) * (t / dur) ** 1.5))
            t += 0.062
        cap.pending.append((("timpani", "roll"), ev))
        return ORIG["timp_roll"](rng, m, dur, v0, v1)

    def war_drum(rng, vel=1.0, pitch=1.0):
        cap.pending.append((("war", ""), [(0.0, 0.6, int(round(41 + 12 * np.log2(pitch))), vel)]))
        return ORIG["war_drum"](rng, vel, pitch)

    def put(self, out, x, at, pan=0.0, gain=1.0):
        if not cap.pending:
            return ORIG["put"](self, out, x, at, pan, gain)
        key, ev = cap.pending[0]
        cap.pending.clear()
        part = cap.parts.setdefault(key, {"events": [], "pan": [], "synth": np.zeros(N(self.total))})
        part["events"] += [(t + at, l, m, v) for t, l, m, v in ev]
        part["pan"].append(pan)
        xm = x if x.ndim == 1 else x.mean(axis=1)
        C.put1(part["synth"], xm * gain, max(0, N(at)))

    def fold(self, x, rt60, wet, seed):
        cap.fold_args = (rt60, wet, seed)
        return ORIG["fold"](self, x, rt60, wet, seed)

    M.tremolo, M.section, M.horns, M.timp_roll, M.war_drum = tremolo, section, horns, timp_roll, war_drum
    C.fiddle, C.whistle, C.pipes, C.harp, C.bouzouki = tune("fiddle"), tune("whistle"), tune("pipes"), harp, bouzouki
    M.Piece.put, M.Piece.fold = put, fold


# --- Playing the notes on the recordings ---------------------------------------------------------------
def _midi(events, bank, prog, expr, total, path):
    mid = mido.MidiFile(ticks_per_beat=960)
    tr = mido.MidiTrack()
    mid.tracks.append(tr)
    msgs = [(0, 0, mido.Message("control_change", control=0, value=bank)),
            (0, 1, mido.Message("program_change", program=prog)),
            (0, 2, mido.Message("control_change", control=7, value=110))]
    # The same key can't sound twice at once: end each note just before that key is struck again.
    ev = sorted((max(0.0, t), max(0.02, l), int(m), v) for t, l, m, v in events)
    last = {}
    fixed = []
    for i in range(len(ev) - 1, -1, -1):
        t, l, m, v = ev[i]
        if m in last and t + l > last[m] - 0.004:
            l = max(0.015, last[m] - 0.004 - t)
        last[m] = t
        fixed.append((t, l, m, v))
    for t, l, m, v in fixed:
        on, off = int(t * TPS), int((t + l) * TPS)
        if expr:
            msgs.append((on, 3, mido.Message("control_change", control=2, value=int(np.clip(35 + 90 * v, 1, 127)))))
        msgs.append((on, 4, mido.Message("note_on", note=int(np.clip(m, 0, 127)), velocity=int(np.clip(40 + 80 * v, 1, 127)))))
        msgs.append((off, 0, mido.Message("note_off", note=int(np.clip(m, 0, 127)), velocity=0)))
    msgs.append((int(total * TPS), 5, mido.Message("control_change", control=7, value=110)))   # holds the end open
    msgs.sort(key=lambda z: (z[0], z[1]))
    now = 0
    for tick, _, msg in msgs:
        tr.append(msg.copy(time=tick - now))
        now = tick
    mid.save(path)


def render_part(key, events, total, d):
    pitch = float(np.median([m for _, _, m, _ in events]))
    bank, prog, expr = patch_for(key[0], key[1], pitch)
    mpath, rpath = os.path.join(d, "p.mid"), os.path.join(d, "p.raw")
    _midi(events, bank, prog, expr, total, mpath)
    # 32-bit float output: quiet recordings lose nothing when they're brought up to level.
    subprocess.run(["fluidsynth", "-ni", "-q", "-r", str(SR), "-g", "0.6", "-T", "raw", "-O", "float",
                    "-o", "synth.reverb.active=0", "-o", "synth.chorus.active=0", "-o", "synth.polyphony=512",
                    "-F", rpath, SF, mpath], check=True, capture_output=True)
    y = np.fromfile(rpath, dtype=np.float32).astype(float).reshape(-1, 2).mean(axis=1)
    out = np.zeros(N(total))
    out[:min(len(y), len(out))] = y[:len(out)]
    return out


def active_rms(x, frame=0.05):
    n = N(frame)
    k = len(x) // n
    f = np.sqrt(np.mean(x[:k * n].reshape(k, n) ** 2, axis=1))
    on = f > f.max() * 10 ** (-30 / 20)
    return float(np.sqrt(np.mean(f[on] ** 2))) if on.any() else 0.0


def render_layer(p, fn, seed):
    global cap
    cap = Capture()
    kept = fn(np.random.default_rng(seed))       # the synthesized parts we keep, with their hall
    rt60, wet, hseed = cap.fold_args
    out = p.buf()
    report = []
    with tempfile.TemporaryDirectory() as d:
        for key, part in cap.parts.items():
            y = render_part(key, part["events"], p.total, d)
            target, now = active_rms(part["synth"]), active_rms(y)
            if now > 0:
                y *= target / now * TRIM.get(key, 1.0)
            else:
                report.append("SILENT %s/%s" % key)
            pan = float(np.mean(part["pan"]))
            C.put(out, y, 0, pan, 1.0, loop=p.T.loop)
            report.append("%s/%s (%d notes, x%.2f)" % (key[0], key[1] or "-", len(part["events"]), target / now if now else 0))
    return p.T.fold(C.stereo_hall(out, rt60, wet, seed=hseed)) + kept, report


PIECES = {"danger": (lambda: M.DG, {"drone": (M.danger_drone, -22.5), "drums": (M.danger_drums, -20.5),
                                    "pulse": (M.danger_pulse, -22.5), "lead": (M.danger_lead, -21.5)})}


def main():
    piece = sys.argv[1] if len(sys.argv) > 1 else "danger"
    outdir = sys.argv[2] if len(sys.argv) > 2 else music.OUT
    os.makedirs(outdir, exist_ok=True)
    _wrap()
    getp, layers = PIECES[piece]
    p = getp()
    for name, (_, level) in layers.items():
        fn = layers[name][0]
        x, report = render_layer(p, fn, sum(map(ord, piece + name)))
        x = M.tame(x, level)
        path = os.path.join(outdir, "%s_%s.ogg" % (piece, name))
        C.write_ogg(path, x, level, filtered=True)
        print("wrote", path, "%.3f s" % (len(x) / SR), "| recorded:", ", ".join(report))


if __name__ == "__main__":
    main()

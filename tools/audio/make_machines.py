#!/usr/bin/env python3
"""The engines, rotors, jets and tracks of every aircraft and vehicle, built from what makes the noise
in the real machine: blade counts and rotor speeds, shaft speeds and compressor blades, cylinders and firing order,
track link pitch, the size and speed of a jet, and with real blades, jets, trucks and tanks out of recordings/ worked
in. CC0 like the rest (audio/LICENSE.md). Guns and explosions: make_real.py.

    python3 tools/audio/make_machines.py             # all of them, a few processes at a time
    python3 tools/audio/make_machines.py rotor_uh60  # only names starting with that

Loops play at pitch 1.0 at 100 % rotor speed, 100 % engine speed, or the rpm or road speed given in
scripts/audio/sound_table.gd. A loop holds a whole number of turns and all its noise is periodic, so it has no seam.
All loops have the same loudness (RMS), so the levels in the game mean something.
"""
import os
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_sounds import write  # noqa: E402

SR = 32000
TAU = 2 * np.pi


# --- building blocks (everything of length n is periodic) -------------------------------------------------------
def noise(n, lo, hi, tilt, r, sr=SR):
    """Periodic noise lo..hi Hz with a slope in dB per octave, RMS 1."""
    spec = np.fft.rfft(r.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / sr)
    f[0] = 1e-3
    g = 1 / np.sqrt(1 + (lo / f) ** 6) / np.sqrt(1 + (f / hi) ** 6) * (np.maximum(f, 5) / 500.0) ** (tilt / 6.02)
    g[0] = 0
    x = np.fft.irfft(spec * g, n)
    return x / (np.std(x) + 1e-12)


def slow(n, hi, r, sr=SR):
    """A slow periodic wander, RMS 1, nothing in it above `hi` Hz."""
    f = np.fft.rfftfreq(n, 1 / sr)
    spec = np.zeros(len(f), complex)
    k = np.nonzero((f > 0) & (f <= hi))[0]
    if len(k) == 0:
        return np.zeros(n)
    spec[k] = r.standard_normal(len(k)) + 1j * r.standard_normal(len(k))
    x = np.fft.irfft(spec, n)
    return x / (np.std(x) + 1e-12)


def ring(x, ir):
    """Circular convolution."""
    n = len(x)
    h = np.zeros(n)
    m = min(n, len(ir))
    h[:m] = ir[:m]
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(h), n)


def place(n, at, shape, amp):
    """`shape` at each time in `at` (samples, may be fractional), wrapped round."""
    out = np.zeros(n)
    idx = np.floor(at).astype(int)
    frac = at - idx
    np.add.at(out, idx % n, amp * (1 - frac))
    np.add.at(out, (idx + 1) % n, amp * frac)
    return ring(out, shape)


def tones(n, hz, r, wander=0.0012, breath=0.3, fuzz=0.25, sr=SR):
    """A machine's tone: it holds its pitch within `wander`, its loudness breathes with the air, and it has a skirt of noise."""
    t = np.arange(n) / sr
    cycles = max(1, round(hz * n / sr))
    ph = TAU * cycles * t * sr / n + np.minimum(wander * hz * 0.12, 1.2) * slow(n, 3.0, r)
    side = slow(n, min(30 + hz * 0.012, 120), r)
    return np.sin(ph + r.uniform(0, TAU)) * np.clip(1 + breath * slow(n, 5.0, r), 0.15, 2.5) + fuzz * side * np.sin(ph + 1.0)


def rms(x, db=-17.0, crest=0.97):
    """Same loudness for all; what sticks out is bent over softly, not cut."""
    x = x - np.mean(x)
    for _ in range(3):
        x = x / (np.std(x) + 1e-12) * 10 ** (db / 20)
        x = np.where(np.abs(x) > 0.6, np.sign(x) * (0.6 + 0.37 * np.tanh((np.abs(x) - 0.6) / 0.37)), x)
    return np.clip(x, -crest, crest)


def whole(turn_hz, seconds):
    """Samples of a loop with a whole number of turns, and that number."""
    turns = max(1, round(turn_hz * seconds))
    return int(round(turns / turn_hz * SR)), turns


# --- recordings ---------------------------------------------------------------------------------------------------
REC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings")


def recording(name):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(REC, name + ".ogg"), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float)


def filt(x, lo, hi):
    """Band-pass of something periodic."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    f[0] = 1e-3
    return np.fft.irfft(np.fft.rfft(x) / np.sqrt(1 + (lo / f) ** 6) / np.sqrt(1 + (f / hi) ** 6), len(x))


def looped(name, n, pitch=1.0, flat=False):
    """A steady stretch of a recording as a loop of n samples: its end fades into its beginning."""
    x = steady(recording(name)) if flat else recording(name)
    x = np.interp(np.arange(int(len(x) / pitch)) * pitch, np.arange(len(x)), x)
    fade = int(0.6 * SR)
    while len(x) < n + fade:                    # too short: on with it from the start, crossfaded the same way
        k = np.sin(np.linspace(0, np.pi / 2, fade))
        x = np.concatenate([x[:-fade], x[-fade:] * k[::-1] + x[:fade] * k, x[fade:]])
    k = np.sin(np.linspace(0, np.pi / 2, fade))
    y = x[:n].copy()
    y[:fade] = x[:fade] * k + x[n:n + fade] * k[::-1]
    return y / np.std(y)


def steady(x, seconds=0.5):
    """An aircraft going by, held at one loudness."""
    w = int(seconds * SR)
    total = np.concatenate([[0], np.cumsum(np.pad(x ** 2, w, "reflect"))])
    power = (total[2 * w + 1:] - total[: -2 * w - 1])[: len(x)] / (2 * w + 1)
    power = np.concatenate([power, np.full(len(x) - len(power), power[-1])])
    return x / np.sqrt(power + 1e-9)


def beat_loop(name, hz, want, seconds, flat=False):
    """A recording whose blades or rounds come `hz` times a second, as a loop of `seconds` in which they come `want` times:
    it closes on a beat, where the recording fits itself best."""
    x = recording(name)
    if flat:
        x = steady(x)
    pitch = want / hz
    x = filt(np.interp(np.arange(int(len(x) / pitch)) * pitch, np.arange(len(x)), x), 30, 15500)
    n = int(round(round(seconds * want) / want * SR))
    fade, beat = int(min(0.35, 2.5 / want) * SR), int(SR / want)
    top = len(x) - n - fade
    if top < 0:
        raise ValueError("%s is too short for %.1f s" % (name, seconds))
    low = filt(x, 40, 1200)
    lead = min(top, beat)                              # the loop starts at `lead`; what runs on past its end fades into that start
    best = max(range(max(-beat // 2, -lead), min(beat // 2, top - lead) + 1, 4), key=lambda d: np.dot(low[lead: lead + fade], low[lead + n + d: lead + n + d + fade]))
    k = np.sin(np.linspace(0, np.pi / 2, fade))
    y = x[lead: lead + n + best].copy()
    y[:fade] = y[:fade] * k + x[lead + n + best: lead + n + best + fade] * k[::-1]
    return np.interp(np.arange(n) * len(y) / n, np.arange(len(y)), y, period=len(y)) / np.std(y)


def blade_cuts(name, hz):
    """The single blade passes of a recorded helicopter whose blades go by about `hz` times a second."""
    x = recording(name)
    e = np.abs(filt(x, 80, 1500))
    w = int(0.012 * SR)
    e = np.convolve(e, np.hanning(w), "same")
    best = max(np.arange(hz * 0.93, hz * 1.07, 0.02), key=lambda h: abs(np.sum((e - e.mean()) * np.exp(-1j * TAU * h * np.arange(len(e)) / SR))))
    p = SR / best
    cuts, at = [], int(np.argmax(e[: int(p)]))
    while at + p * 1.7 < len(x):
        a = max(int(at - p * 0.25), 0)
        at = a + int(np.argmax(e[a: a + int(p * 0.5)]))            # it wanders a little: on to the next peak
        start = at - int(p * 0.45)
        if start >= 0:
            cuts.append(x[start: start + int(p * 1.35)])
        at += int(p)
    m = min(len(c) for c in cuts)
    cuts = [c[:m] for c in cuts]
    return cuts, int(p * 0.45)


# --- rotors -------------------------------------------------------------------------------------------------------
# blades, rpm, radius m, chord m, loudness of the wash's low end (disc loading), extra for a rigid or tandem rotor
ROTORS = {
    "uh60": (4, 258, 8.18, 0.53, 1.0), "ah64": (4, 289, 7.32, 0.53, 1.0), "uh1b": (2, 324, 6.71, 0.53, 1.25), "ah1f": (2, 324, 6.71, 0.76, 1.15), "uh1y": (4, 330, 7.44, 0.63, 0.95),
    "ah1z": (4, 330, 7.32, 0.63, 0.95), "ch47": (3, 225, 9.14, 0.81, 1.2), "ch53": (6, 185, 11.0, 0.66, 1.15), "mi8": (5, 192, 10.65, 0.52, 1.1), "mi17": (5, 192, 10.65, 0.52, 1.1),
    "mi35": (5, 240, 8.65, 0.58, 1.1), "mi24v": (5, 240, 8.65, 0.58, 1.1),
    "gazelle": (3, 378, 5.25, 0.30, 0.7), "bo105": (4, 424, 4.92, 0.27, 0.8), "mh6": (5, 492, 4.17, 0.17, 0.6), "mi2": (3, 246, 7.25, 0.40, 0.85),
    "mi6": (5, 120, 17.5, 1.0, 1.4),
}
# What tells them apart to the ear. Recording its blade passes are cut from and how many a second go by there; pitch of
# those cuts (big slow blades lower); where the whop sits, Hz; how hard it edges (1 = middling); how deep the beat goes
# (high: silence between the blades, low: a continuous roar); hiss; how much of it is the recording.
CHARACTER = {
    "uh60": ("heli_fast", 20.0, 0.92, 175, 0.8, 1.2, 0.55, 0.9),          # a quick soft chop with a lot of air in it
    "ah64": ("heli_fast_near", 19.6, 0.80, 150, 1.5, 1.7, 0.25, 0.9),     # a harder, lower growl
    "uh1b": ("heli_two_blade", 11.7, 0.88, 105, 1.3, 2.6, 0.30, 1.6),     # wop, wop, wop
    "ah1f": ("huey_hover", 10.73, 1.12, 245, 2.0, 2.9, 0.22, 1.3),         # the same rotor on a thin body: drier, sharper
    "uh1y": ("heli_fast", 20.0, 1.05, 285, 0.6, 0.8, 0.40, 0.7),          # smooth, nearly a purr
    "ah1z": ("heli_fast_near", 19.6, 1.18, 400, 1.1, 1.0, 0.30, 0.7),     # the same rotor, leaner and higher
    "ch47": ("heli_two_blade", 11.7, 0.74, 95, 1.9, 2.0, 0.35, 1.2),      # wocka-wocka: the rear blades cut the front ones' wake
    "ch53": ("heli_turbine", 15.0, 0.70, 90, 0.7, 0.7, 0.75, 0.8),        # a roar that flutters
    "mi8": ("heli_hover", 11.5, 0.78, 125, 0.9, 1.4, 0.60, 0.9),          # broad and chuffing
    "mi17": ("heli_hover", 11.5, 1.02, 225, 1.1, 1.3, 0.70, 0.8),
    "mi35": ("heli_fast_near", 19.6, 0.78, 145, 1.7, 1.2, 0.45, 0.9),     # fast, heavy, loaded
    "mi24v": ("heli_two_blade", 11.7, 0.80, 118, 1.6, 1.0, 0.65, 0.8),
    "gazelle": ("heli_turbine", 15.0, 1.35, 330, 0.7, 1.0, 0.45, 0.6),    # light, the fan does the talking
    "bo105": ("heli_hover", 11.5, 1.40, 390, 2.6, 2.0, 0.20, 0.7),        # the stiff rotor crackles
    "mh6": ("heli_fast", 20.0, 1.55, 520, 1.0, 0.55, 0.65, 0.5),          # a buzz
    "mi2": ("heli_two_blade", 11.7, 1.18, 230, 1.0, 1.8, 0.35, 0.8),      # small, hollow
    "mi6": ("heli_two_blade", 11.7, 0.55, 62, 1.2, 2.2, 0.55, 1.1),       # ten great slow beats
}


def blade_times(kind, r, seconds=4.0):
    blades, rpm, radius, chord, low = ROTORS[kind]
    n, turns = whole(rpm / 60, seconds)
    per_turn = [k / blades for k in range(blades)]
    if kind == "ch47":              # two rotors, the blades of one half way between those of the other
        per_turn = sorted(per_turn + [k / 3 + 1 / 6 for k in range(3)])
    at = np.array([(t + p) for t in range(turns) for p in per_turn]) * n / turns
    own = 1 + 0.09 * r.standard_normal(len(per_turn))          # no two blades track the same
    if kind == "ch47":
        own[1::2] *= 0.72                                       # the rear rotor cuts the front one's wake
    if blades == 2:
        own[:] = [1.0, 0.82]
    amp = np.tile(own, turns)
    return n, at, amp, len(per_turn) * rpm / 60


def voice(x, centre, edgy):
    """The size of the thing in its tone: a ridge where its whop sits, and from there up the darker the bigger it is."""
    f = np.maximum(np.fft.rfftfreq(len(x), 1 / SR), 20)
    ridge = 9 * np.exp(-0.5 * (np.log2(f / (centre * 1.5)) / 0.5) ** 2) + 5 * np.exp(-0.5 * (np.log2(f / (centre * 6.3)) / 0.3) ** 2) * min(edgy, 2)
    slope = np.clip(1.9 * np.log2(centre / 190.0), -3.0, 2.6) * np.clip(np.log2(f / 200.0), -2, 4.5)
    return np.fft.irfft(np.fft.rfft(x) * 10 ** ((ridge + slope) / 20), len(x))


# the real type was recorded: cut, blades a second there, seconds of the loop, how much of the built one goes under it
REAL_ROTORS = {"uh60": ("uh60_hover", 17.20, 8.0, 0.0), "uh1b": ("huey_hover", 10.73, 8.0, 0.0), "ch47": ("chinook", 12.31, 4.0, 0.45)}


def rotor(kind):
    if kind not in REAL_ROTORS:
        return built_rotor(kind)
    source, hz, seconds, under = REAL_ROTORS[kind]
    want = ROTORS[kind][0] * ROTORS[kind][1] / 60
    x = beat_loop(source, hz, want, seconds, under > 0)
    if under:
        x = x + under * built_rotor(kind)[: len(x)] / 10 ** (-17 / 20)
    return rms(x)


def built_rotor(kind):
    r = np.random.default_rng(100 + list(ROTORS).index(kind))
    blades, rpm, radius, chord, low = ROTORS[kind]
    source, source_hz, pitch, centre, edgy, deep, airy, real = CHARACTER[kind]
    n, at, amp, bpf = blade_times(kind, r)
    vt = rpm / 60 * TAU * radius
    period = SR / bpf
    # the pressure of a blade going by: a doublet as long as the chord takes, spread by the distance along the span
    w = chord / vt * SR * 1.9 / edgy ** 0.5
    t = np.arange(int(w * 14)) - w * 5
    push = -(t / w) * np.exp(-0.5 * (t / w) ** 2)
    shaken = amp * np.clip(1 + 0.12 * r.standard_normal(len(at)), 0.4, 1.7)
    pulse = place(n, at + r.standard_normal(len(at)) * SR * 0.0006, push, shaken)
    pulse /= np.std(pulse)
    # the whop: turbulence cut by the blade, swelling as it comes and falling off faster
    k = np.arange(int(period)) / period
    swell = np.where(k < 0.34, np.sin(np.pi / 2 * np.minimum(k / 0.34, 1)) ** 2.2, np.exp(-(k - 0.34) / 0.15))
    gate = place(n, at - period * 0.34, swell, shaken)
    gate = np.clip(gate / np.max(gate), 0, 1)
    body = noise(n, centre * 0.6, centre * 2.4, -2.0, r) * gate ** deep
    # the hiss of the trailing edges rises and falls with the blade nearest to you
    edge = noise(n, 700, 5200, -3.5, r) * (0.30 / deep + gate ** (0.6 * deep)) * np.clip(1 + 0.15 * slow(n, 2.0, r), 0.4, 2)
    wash = noise(n, 25, 160, -3.0, r) * (0.55 + 0.45 * gate)
    x = 0.5 * low * edgy ** 0.5 * pulse + 1.1 * body / np.std(body) + airy * edge / np.std(edge) + 0.4 * low * wash
    x /= np.std(x)
    # and real blades: single passes cut from the recording, set down where this rotor's blades go by
    cuts, peak = blade_cuts(source, source_hz)
    true = np.zeros(n)
    length = int(len(cuts[0]) / pitch)
    window = np.interp(np.arange(length), [0, 0.12 * length, 0.55 * length, length - 1], [0, 1, 1, 0])
    if length > period * 1.9:                    # they come faster here: shorter cuts, or it all runs together
        window *= np.exp(-np.maximum(np.arange(length) - peak / pitch - period * 0.35, 0) / (period * 0.45))
    for i, when in enumerate(at):
        c = cuts[r.integers(len(cuts))]
        c = np.interp(np.arange(length) * pitch, np.arange(len(c)), c) * window
        true[(int(when) - int(peak / pitch) + np.arange(length)) % n] += c / (np.std(c) + 1e-9) * shaken[i]
    true = filt(true, centre * 0.35, 9000)
    x += real * true / np.std(true)
    x = voice(x, centre, edgy)
    # the ground and the airframe throw it back once, a little later
    ir = np.zeros(int(0.03 * SR))
    ir[0], ir[int(0.0065 * SR)], ir[int(0.019 * SR)] = 1.0, 0.35, 0.2
    return rms(ring(x, ir))


def slap(kind):
    """Blade slap: each blade hits the tip vortex of the one before it. Sharp cracks in twos and threes."""
    if kind == "uh1b":                                          # a real one, coming straight at you
        return rms(filt(beat_loop("huey_slap", 10.88, 10.8, 5.0, True), 90, 12000), -18.0)
    r = np.random.default_rng(200 + list(ROTORS).index(kind))
    blades, rpm, radius, chord, low = ROTORS[kind]
    n, at, amp, bpf = blade_times(kind, r)
    vt = rpm / 60 * TAU * radius
    w = (0.13 * chord / vt * SR * 2.6 + 4) * (190.0 / CHARACTER[kind][3]) ** 0.45      # a small rotor cracks, a big one bangs
    t = np.arange(int(w * 16)) - w * 5
    crack = -(t / w) * np.exp(-0.5 * (t / w) ** 2)
    x = np.zeros(n)
    for late, loud in ((0.0, 1.0), (0.0042, 0.55), (0.0091, 0.32)):
        hit = np.exp(0.35 * r.standard_normal(len(at)))
        x += place(n, at + late * SR + r.standard_normal(len(at)) * 7, crack, amp * hit * loud)
    x /= np.std(x)
    m = int(0.16 * SR)
    tail = r.standard_normal(m) * np.exp(-np.arange(m) / SR / 0.028)
    tail[0] = 0
    air = ring(np.abs(x) * x, tail)
    f = np.fft.rfftfreq(n, 1 / SR)
    air = np.fft.irfft(np.fft.rfft(air) / (1 + (f / 1300) ** 2) * (f / (f + 90)), n)
    thud = noise(n, 60, 350, -2, r) * place(n, at, np.exp(-np.arange(int(0.07 * SR)) / SR / 0.014), amp)
    return rms(x + 0.45 * air / np.std(air) + 0.5 * thud / np.std(thud), -18.0)


# tail rotor: blades, rpm, how rough. The Gazelle has a fan of 13 blades in the fin.
TAILS = {"uh60": (4, 1190, 0.5), "ah64": (4, 1403, 0.8), "uh1b": (2, 1654, 0.6), "uh1y": (4, 1660, 0.5), "ch53": (4, 790, 0.7), "mi8": (3, 1124, 0.7),
    "bo105": (2, 2219, 0.7), "mh6": (2, 2848, 0.7), "mi2": (2, 1445, 0.7), "ah1f": (2, 1655, 0.9), "ah1z": (4, 1590, 0.8), "mi17": (3, 1124, 0.9), "mi35": (4, 1000, 0.8), "mi24v": (3, 1112, 0.6), "mi6": (4, 676, 0.8), "gazelle": (13, 5774, 0.3)}


def tail(kind):
    r = np.random.default_rng(300 + list(TAILS).index(kind))
    blades, rpm, rough = TAILS[kind]
    shaft = rpm / 60
    n, turns = whole(shaft, 3.0)
    x = np.zeros(n)
    if kind == "gazelle":
        for h, a in ((1, 1.0), (2, 0.35), (3, 0.12)):
            x += a * tones(n, h * blades * shaft, r, 0.002, 0.35, 0.5)
            for side in (-2, -1, 1, 2):
                x += a * 0.22 * tones(n, (h * blades + side) * shaft, r, 0.002, 0.4, 0.3)
        return rms(x / np.std(x) + 0.7 * noise(n, 500, 5000, -4, r), -18.0)
    # AH-64: the four blades stand at 55 and 125 degrees, so it buzzes at half the note and in between
    spots = [0, 55 / 360, 0.5, 235 / 360] if kind == "ah64" else [k / blades for k in range(blades)]
    at = np.array([t + p for t in range(turns) for p in spots]) * n / turns
    own = np.tile(1 + 0.12 * r.standard_normal(len(spots)), turns) * (1 + 0.08 * r.standard_normal(len(at)))
    w = SR * 0.00055
    t = np.arange(int(w * 12)) - w * 5
    x = place(n, at, -(t / w) * np.exp(-0.5 * (t / w) ** 2), own)
    f = np.fft.rfftfreq(n, 1 / SR)
    x = np.fft.irfft(np.fft.rfft(x) / (1 + (f / 420.0) ** 1.6), n)
    gate = place(n, at, np.exp(-np.arange(int(SR / shaft / blades)) / (SR / shaft / blades) / 0.3), own)
    hiss = noise(n, 350, 3500, -4, r) * gate
    return rms(x / np.std(x) + rough * hiss / np.std(hiss), -18.0)


# --- turboshafts and turboprops ----------------------------------------------------------------------------------
# gas generator rev/s, the orders of it that carry, gearbox tones Hz, roar of the exhaust, hiss, engines
TURBINES = {
    "t700": (745, ((1, .5), (2, .32), (3, .16), (5, .12), (8, .10)), ((1130, .30), (2260, .16), (3420, .1)), 0.9, 0.35, 2),
    "t53": (419, ((1, .25), (3, .75), (7, .55), (11, .4), (13, .3)), ((540, .16), (1080, .1)), 1.0, 0.3, 1),
    "t55": (312, ((1, .3), (2, .3), (5, .4), (9, .5), (13, .25)), ((620, .3), (1870, .35), (3010, .15)), 1.2, 0.3, 2),
    "t64": (283, ((1, .35), (3, .3), (6, .4), (11, .45), (17, .2)), ((760, .22), (2090, .25)), 1.3, 0.3, 2),
    "tv3": (325, ((1, .4), (2, .25), (4, .35), (9, .5), (14, .35)), ((1010, .30), (2030, .3), (2710, .15)), 1.25, 0.4, 2),
    "d25v": (170, ((1, .5), (3, .35), (9, .4), (17, .45), (24, .2)), ((430, .35), (1290, .3)), 1.6, 0.3, 2),
    "gtd350": (750, ((1, .55), (2, .35), (3, .2), (6, .12)), ((910, .3), (1825, .25)), 0.8, 0.35, 2),
    "astazou": (725, ((1, .7), (2, .45), (3, .2), (4, .15), (7, .1)), ((1450, .2), (2350, .12)), 0.7, 0.35, 1),
    "a250": (850, ((1, .6), (2, .35), (3, .18), (5, .12)), ((1240, .25), (2210, .22)), 0.6, 0.3, 1),
    "t56": (230, ((1, .3), (4, .3), (8, .35), (13, .55), (20, .35)), ((1020, .15), (2990, .3)), 1.1, 0.35, 4),
}


# The engines as each helicopter wears them: the engine, the tones of its own gearboxes, how it lets the gas out
# (roar), how open the intakes are (hiss).
FITTED = {
    "uh60": ("t700", ((1130, .45), (2260, .22), (3420, .12)), 0.75, 0.45), "ah64": ("t700", ((870, .3), (1980, .5), (2960, .2)), 0.45, 0.25),   # the Apache's exhausts are cooled and hushed
    "uh1y": ("t700", ((1390, .3), (2540, .2)), 1.1, 0.3), "ah1z": ("t700", ((1660, .5), (3320, .3)), 0.9, 0.5),
    "uh1b": ("t53", ((540, .16), (1080, .1)), 1.0, 0.3), "ah1f": ("t53", ((730, .4), (1460, .3), (2190, .1)), 0.7, 0.4), "ch47": ("t55", ((620, .3), (1870, .45), (3010, .2)), 1.2, 0.3),
    "ch53": ("t64", ((760, .22), (2090, .25)), 1.7, 0.3), "mi8": ("tv3", ((1010, .30), (2030, .3), (2710, .15)), 1.35, 0.35), "mi17": ("tv3", ((1180, .4), (2370, .45), (3160, .25)), 0.9, 0.6),
    "mi35": ("tv3", ((1420, .6), (2130, .5), (3550, .3)), 0.8, 0.5), "mi24v": ("tv3", ((1420, .75), (2840, .55)), 1.1, 0.35), "mi2": ("gtd350", ((910, .3), (1825, .25)), 0.8, 0.35),
    "mi6": ("d25v", ((430, .35), (1290, .3)), 1.6, 0.3), "gazelle": ("astazou", ((1450, .2), (2350, .12)), 0.7, 0.35), "bo105": ("a250", ((1240, .25), (2210, .22)), 0.8, 0.3),
    "mh6": ("a250", ((1890, .5), (3150, .35)), 0.4, 0.5),
}


def turbine(kind):
    r = np.random.default_rng(400 + (list(FITTED) + list(TURBINES)).index(kind))
    n1, orders, gears, roar, hiss, engines = TURBINES[FITTED[kind][0] if kind in FITTED else kind]
    if kind in FITTED:
        _, gears, roar, hiss = FITTED[kind]
    n = SR * 5
    whine = np.zeros(n)
    for e in range(engines):        # two engines never turn exactly alike: they beat
        off = 1 + (0.0043 * e if engines < 4 else 0.0011 * e)
        for order, a in orders:
            whine += a * tones(n, n1 * order * off, r, 0.0015, 0.32, 0.4)
            whine += a * 0.16 * tones(n, n1 * (order + 0.5) * off, r, 0.002, 0.4, 0.4)
    for hz, a in gears:             # gear teeth, with the shaft's turn on both sides
        for side, k in ((0, 1.0), (-1, 0.35), (1, 0.3)):
            whine += a * (2.4 if kind in FITTED else 1.1) * k * tones(n, hz + side * 21.5, r, 0.0005, 0.2, 0.12)
    stream = noise(n, 60, 700, -3.0, r) * np.clip(1 + 0.22 * slow(n, 7, r), 0.3, 2)
    burn = noise(n, 250, 2600, -4.0, r) * np.clip(1 + 0.18 * slow(n, 11, r), 0.3, 2)
    air = noise(n, 3500, 11000, -1.0, r)
    return rms(whine / np.std(whine) + roar * (0.75 * stream + 0.45 * burn) + hiss * 0.55 * air, -18.0)


def prop(kind="c130"):
    """Four Hamilton Standard propellers of four blades at 1,020 rpm, held almost but not quite in step."""
    r = np.random.default_rng(480)
    n = SR * 8
    x = np.zeros(n)
    for e in range(4):
        base = 68.0 + (e - 1.5) * 0.125
        for h in range(1, 16):
            x += 0.86 ** h * (1.25 if h in (2, 3) else 1.0) * tones(n, base * h, r, 0.0004, 0.12, 0.08)
    rip = noise(n, 200, 3200, -4.5, r) * (1 + 0.5 * np.sin(TAU * 68 * np.arange(n) / SR)) * np.clip(1 + 0.15 * slow(n, 3, r), 0.3, 2)
    real = looped("hercules", n, 1.0, True)                          # four of them going over
    return rms(x / np.std(x) + 0.55 * rip / np.std(rip) + 0.35 * noise(n, 30, 200, -3, r) + 1.3 * real, -17.0)


# --- jets --------------------------------------------------------------------------------------------------------
# fan or low shaft rev/s, carrying orders (fan blades and the buzz-saw below them), hiss of the intake, engines
WHINES = {
    "tf34": (122.8, ((28, 1.0), (56, .22), (14, .12), (3, .1), (7, .1)), 0.5, 2),          # the A-10's moan
    "f110": (133, ((32, .7), (4, .18), (9, .2), (16, .3), (23, .25)), 0.9, 1),
    "f100": (173, ((3, .16), (7, .22), (12, .3), (19, .3), (28, .4)), 0.9, 2),
    "j79": (124, ((21, .8), (2, .2), (6, .35), (10, .4), (14, .35), (42, .2)), 0.7, 2),     # its howl
    "rd33": (182, ((3, .2), (8, .28), (13, .4), (20, .45), (28, .25)), 0.85, 2),
    "rb199": (200, ((2, .16), (6, .25), (11, .3), (23, .55)), 0.8, 2),
    "al21": (139, ((4, .25), (9, .35), (15, .4), (21, .55), (31, .2)), 0.8, 1),
    "r95": (148, ((2, .2), (5, .3), (11, .4), (18, .55), (24, .3)), 0.75, 2),
}


def whine(kind):
    r = np.random.default_rng(500 + list(WHINES).index(kind))
    n1, orders, hiss, engines = WHINES[kind]
    n = SR * 5
    x = np.zeros(n)
    for e in range(engines):
        off = 1 + 0.0037 * e
        for order, a in orders:
            if n1 * order < SR * 0.42:
                x += a * tones(n, n1 * order * off, r, 0.0016, 0.35, 0.55)
                x += a * 0.2 * tones(n, n1 * (order - 1) * off, r, 0.002, 0.4, 0.5)
                x += a * 0.2 * tones(n, n1 * (order + 1) * off, r, 0.002, 0.4, 0.5)
    rush = noise(n, 700, 9000, -2.5, r) * np.clip(1 + 0.12 * slow(n, 6, r), 0.4, 2)
    source, pitch, much = {"tf34": ("jet_taxi", 0.96, 0.6), "f110": ("jet_whine", 0.9, 0.9), "f100": ("jet_whine", 1.12, 0.9), "j79": ("jet_f4", 1.0, 1.3), "rd33": ("jet_f105", 1.25, 0.9),
        "rb199": ("jet_whine", 1.3, 0.8), "al21": ("jet_f105", 0.95, 1.2), "r95": ("jet_taxi", 0.75, 0.8)}[kind]
    x = x / np.std(x) + much * filt(looped(source, n, pitch), 350, 9500)
    return rms(x / np.std(x) + hiss * 0.8 * rush + 0.3 * noise(n, 120, 900, -3, r), -18.0)


def steepen(x, k):
    """What loud sound does to itself on its way through the air: the peaks run ahead, the fronts become shocks."""
    n = len(x)
    at = np.arange(n) - k * x
    at = np.maximum.accumulate(at)
    long_at = np.concatenate([at[-4000:] - n, at, at[:4000] + n]) + np.arange(n + 8000) * 1e-7
    long_x = np.concatenate([x[-4000:], x, x[:4000]])
    return np.interp(np.arange(n), long_at, long_x)


def roar(kind):
    """Jet noise: the mixing of the exhaust with the air round it. Deeper the bigger the nozzle."""
    seed, peak, shock, seconds = {"jet_roar": (560, 210, 6, 7), "jet_burner": (561, 105, 26, 7)}[kind]
    r = np.random.default_rng(seed)
    n = SR * seconds
    f = np.fft.rfftfreq(n, 1 / SR)
    f[0] = 1e-3
    g = 1 / np.sqrt((peak / f) ** 3.2 + (f / peak) ** 1.9)        # the haystack
    g[0] = 0
    x = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * g, n)
    x /= np.std(x)
    x += 0.18 * (x ** 2 - 1)                                      # the crackle: sharp up, slow down
    x = steepen(x, shock)
    x *= np.clip(1 + 0.16 * slow(n, 4, r) + 0.08 * slow(n, 14, r), 0.35, 2)
    if kind == "jet_burner":                                      # the flame's own howl in the pipe
        x += 0.10 * tones(n, 74, r, 0.02, 0.6, 0.9) + 0.35 * noise(n, 28, 80, 0, r)
    x = x / np.std(x) + (0.9 * looped("jet_steady", n, 1.0) if kind == "jet_roar" else 0.8 * filt(looped("f15_takeoff", n, 1.0, True), 30, 1800))
    return rms(x, -16.0)


# --- piston engines ----------------------------------------------------------------------------------------------
# cylinders, strokes, rpm of the loop, diesel knock, exhaust pipe m, turbo Hz (0 = none), bangs' unevenness, deep
PISTONS = {
    "v8_diesel": (8, 4, 1800, 0.8, 3.2, 0, 0.16, 1.0),          # Humvee 6.2 l
    "i6_diesel": (6, 4, 1500, 0.9, 3.0, 6900, 0.12, 1.1),       # M-ATV's Caterpillar
    "multifuel": (6, 4, 1600, 1.0, 1.6, 5400, 0.2, 1.1),        # M35's LDT-465: the whistler
    "v8_petrol": (8, 4, 2000, 0.12, 3.8, 0, 0.2, 1.0),          # Ural-375, BRDM-2, BTR-70
    "i4_diesel": (4, 4, 2000, 0.8, 3.0, 0, 0.14, 0.7),          # the pickup
    "v12_diesel": (12, 4, 1500, 0.55, 1.2, 0, 0.2, 1.5),        # T-72 and the Scud's truck
    "v6_diesel": (6, 4, 1800, 0.7, 1.0, 0, 0.24, 1.25),         # BMP-2, Shilka
    "v6_twostroke": (6, 2, 1800, 0.65, 1.0, 1980, 0.14, 0.9),   # M113's Detroit Diesel, the blower screams
    "v8_turbo": (8, 4, 1900, 0.7, 1.2, 6100, 0.14, 1.35),       # Bradley's Cummins VTA-903
}


def piston(kind):
    r = np.random.default_rng(600 + list(PISTONS).index(kind))
    cyl, strokes, rpm, knock, pipe, turbo, uneven, deep = PISTONS[kind]
    cycle_hz = rpm / 60 / (2 if strokes == 4 else 1)
    n, cycles = whole(cycle_hz, 4.0)
    order = np.arange(cyl) / cyl
    if kind in ("v8_petrol", "v8_diesel"):         # each pipe gets four of the eight, unevenly spaced: the burble
        order = order + np.array([0, .02, -.015, .01, 0, -.02, .018, -.008])
    if kind in ("v6_diesel", "v12_diesel"):
        order = order + 0.022 * np.where(np.arange(cyl) % 2, 1, -1)
    at = np.array([c + o for c in range(cycles) for o in order]) * n / cycles
    own = np.tile(1 + uneven * r.standard_normal(cyl), cycles) * (1 + 0.07 * r.standard_normal(len(at)))
    at = at + r.standard_normal(len(at)) * SR * 0.00012
    # out of the exhaust valve: a hard puff, then the pipe rings at its quarter waves
    t = np.arange(int(0.09 * SR)) / SR
    puff = np.exp(-t / 0.0045) * np.sin(TAU * 95 * t + 0.5) + 0.5 * np.exp(-t / 0.0018) * np.sin(TAU * 260 * t)
    x = place(n, at, puff, own)
    ir = np.zeros(int(0.12 * SR))
    ir[0] = 1
    back, k = 2 * pipe / 480.0, 1
    while k * back < 0.11:
        ir[int(k * back * SR)] += (-0.52) ** k
        k += 1
    x = ring(x, ir)
    f = np.fft.rfftfreq(n, 1 / SR)
    cut = 900 / deep
    x = np.fft.irfft(np.fft.rfft(x) / (1 + (f / cut) ** 1.8) * (f / (f + 22)), n)
    x /= np.std(x)
    rasp = noise(n, 150, 2600, -4, r) * place(n, at, np.exp(-np.arange(int(0.03 * SR)) / SR / 0.006), own)
    x += 0.45 * rasp / np.std(rasp)
    # diesel knock: the block and the covers rung by each bang
    m = int(0.02 * SR)
    u = np.arange(m) / SR
    rattle = sum(a * np.exp(-u / d) * np.sin(TAU * h * u + p) for h, a, d, p in ((1150, 1, .0022, 0), (1840, .8, .0016, 1), (2900, .5, .0011, 2), (4300, .3, .0008, 0.4)))
    k = place(n, at + 0.0009 * SR, rattle, own * np.exp(0.3 * r.standard_normal(len(at))))
    x += knock * 0.5 * k / np.std(k)
    # valves and gears, the fan and the air going in
    tick = place(n, np.arange(cycles * cyl * 2) * n / (cycles * cyl * 2), rattle[:200] * np.hanning(400)[200:], 1 + 0.4 * r.standard_normal(cycles * cyl * 2))
    x += 0.1 * tick / np.std(tick) + 0.16 * noise(n, 300, 3500, -4, r)
    x += 0.1 * tones(n, rpm / 60 * 7, r, 0.001, 0.3, 0.4) + 0.05 * tones(n, rpm / 60 * 31, r, 0.001, 0.3, 0.3)
    if turbo:
        a = {"multifuel": 0.34, "v6_twostroke": 0.42}.get(kind, 0.12)
        x += a * (tones(n, turbo, r, 0.006, 0.35, 0.5) + 0.3 * tones(n, turbo * 1.5, r, 0.006, 0.4, 0.5))
    source = {"multifuel": ("army_truck", 1.0, 1.1), "v12_diesel": ("light_tank", 0.9, 0.7), "v6_diesel": ("bulldozer", 1.1, 0.6), "i6_diesel": ("army_truck", 0.85, 0.5)}.get(kind)
    if source:                                       # a real one of its kind under it
        x = x / np.std(x) + source[2] * filt(looped(source[0], n, source[1]), 60, 9000)
    return rms(x, -17.0)


def tank_turbine(kind):
    """The gas turbine tanks: almost no exhaust note, a whistle and a rush of air."""
    r = np.random.default_rng(650 if kind == "agt1500" else 651)
    n = SR * 5
    n1 = 375 if kind == "agt1500" else 440
    x = sum(a * tones(n, hz, r, 0.002, 0.3, 0.45) for hz, a in ((n1, .35), (2 * n1, .3), (n1 * 5.03, .55), (n1 * 7.4, .3), (n1 * 11, .22)))
    fan = tones(n, 610, r, 0.002, 0.2, 0.3) + 0.4 * tones(n, 1220, r, 0.002, 0.2, 0.3)
    low = noise(n, 45, 420, -2.5, r) * np.clip(1 + 0.2 * slow(n, 6, r), 0.3, 2)
    x = x / np.std(x) + 0.3 * fan + 1.0 * low + 0.6 * noise(n, 500, 7000, -3, r)
    if kind == "agt1500":                            # the M1A1's own
        x = 0.6 * x / np.std(x) + 1.4 * looped("abrams_turbine", n)
    return rms(x, -18.0)


# --- running gear, at 8 m/s ----------------------------------------------------------------------------------------
def track(kind):
    steel = kind == "track_steel"
    r = np.random.default_rng(700 if steel else 701)
    link = 0.137 if steel else 0.152                    # pitch of a link, m
    links = round(8 / link * 5)
    n = SR * 5
    at = np.arange(links) * n / links + r.standard_normal(links) * SR * 0.0011
    loud = np.exp(0.38 * r.standard_normal(links))
    u = np.arange(int(0.06 * SR)) / SR
    modes = ((390, 1, .011), (815, .9, .009), (1430, .8, .007), (2380, .6, .005), (3650, .4, .004)) if steel else ((210, 1, .010), (470, .8, .007), (930, .4, .005), (1700, .2, .003))
    clank = sum(a * np.exp(-u / d) * np.sin(TAU * h * u + i) for i, (h, a, d) in enumerate(modes))
    x = place(n, at, clank, loud)
    x /= np.std(x)
    # the sprocket teeth, and the road wheels rolling over the joints
    teeth = place(n, (np.arange(links) + 0.45) * n / links, clank[: len(u) // 2] * np.exp(-u[: len(u) // 2] / 0.004), np.exp(0.5 * r.standard_normal(links)))
    x += 0.45 * teeth / np.std(teeth)
    grind = noise(n, 70, 900, -3, r) * np.clip(1 + 0.35 * slow(n, 9, r), 0.1, 2.5)
    x += (0.55 if steel else 0.9) * grind + 0.12 * noise(n, 1500, 7000, -3, r)
    if steel:                                           # dry pins squeal now and then
        for hz in (1130, 1490, 1980):
            x += 0.5 * tones(n, hz, r, 0.012, 0.3, 0.5) * np.clip(slow(n, 1.6, r) - 0.9, 0, 1.5)
    x = x / np.std(x) + (0.9 * filt(looped("tanks_close", n, 1.0), 200, 9000) if steel else 0.4 * filt(looped("tanks_close", n, 0.8), 150, 3000))
    return rms(x, -18.0)


def tyres(_kind):
    r = np.random.default_rng(710)
    n = SR * 5
    lugs = tones(n, 62, r, 0.01, 0.4, 0.5) + 0.6 * tones(n, 124, r, 0.01, 0.4, 0.5)
    stones = place(n, r.uniform(0, n, 260), np.exp(-np.arange(200) / 22) * np.sin(np.arange(200) * 0.55), np.exp(0.9 * r.standard_normal(260)))
    return rms(noise(n, 60, 1400, -3.5, r) * np.clip(1 + 0.2 * slow(n, 6, r), 0.3, 2) + 0.3 * lugs + 0.3 * stones / np.std(stones), -20.0)


# --- guns ---------------------------------------------------------------------------------------------------------
def tail_off(x, seconds):
    k = min(len(x), int(seconds * SR))
    x[-k:] *= np.linspace(1, 0, k) ** 2
    return x


def lowpass_sweep(x, f_from, f_to, tau):
    """A one-pole low-pass whose corner sinks with time: the high notes of an echo die first."""
    out = np.zeros(len(x))
    block = 256
    y1 = y2 = 0.0
    for s in range(0, len(x), block):
        fc = f_to + (f_from - f_to) * np.exp(-s / SR / tau)
        a = 1 - np.exp(-TAU * fc / SR)
        for i in range(s, min(s + block, len(x))):
            y1 += a * (x[i] - y1)
            y2 += a * (y1 - y2)
            out[i] = y2
    return out


def bang(seed, size, seconds, echo, hard, far=False):
    """A blast: shock, the gas behind it, its reflection off the ground, then the land answering. `size` 1 = 120 mm gun."""
    r = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    d = 0.010 * size ** 0.5
    wave = (1 - t / d) * np.exp(-t / d)                              # Friedlander's curve
    dirt = r.standard_normal(n)
    gas = lowpass_sweep(dirt, 5200, 130 / size ** 0.4, 0.045 * size ** 0.4) * (np.exp(-t / (0.11 * size ** 0.5)) + 0.22 * np.exp(-t / (0.42 * size ** 0.3)))
    x = 1.3 * wave + hard * gas / np.max(np.abs(gas))
    late = int(0.011 * SR)
    x[late:] += 0.55 * x[:-late]
    roll = lowpass_sweep(r.standard_normal(n), 1500, 110, 0.5)
    shape = np.zeros(n)
    for _ in range(11):                                              # hills and woods, each at its own distance
        a = r.uniform(0.02, seconds * 0.5)
        shape += np.where(t > a, np.exp(-(t - a) / r.uniform(0.18, 0.55)) * np.clip((t - a) / 0.05, 0, 1), 0) * np.exp(-a * 1.5)
    roll = roll / np.std(roll) * shape / np.max(shape)
    x = np.tanh(x * 1.8) + echo * 0.30 * roll
    if far:
        x = lowpass_sweep(x, 420, 95, 0.5)
        x *= np.clip(t / 0.012, 0, 1)
    x = tail_off(x, seconds * 0.45)
    return np.tanh(x / np.max(np.abs(x)) * 1.5) / np.tanh(1.5) * 0.95


JOBS = {}
for _k in ROTORS:
    JOBS["rotor_" + _k] = (rotor, _k)
    JOBS["slap_" + _k] = (slap, _k)
for _k in TAILS:
    JOBS["tail_" + _k] = (tail, _k)
for _k in list(FITTED) + ["t56"]:
    JOBS["turbine_" + _k] = (turbine, _k)
JOBS["prop_c130"] = (prop, "c130")
for _k in WHINES:
    JOBS["whine_" + _k] = (whine, _k)
JOBS["jet_roar"], JOBS["jet_burner"] = (roar, "jet_roar"), (roar, "jet_burner")
for _k in PISTONS:
    JOBS["engine_" + _k] = (piston, _k)
for _k in ("agt1500", "gtd1250"):
    JOBS["engine_" + _k] = (tank_turbine, _k)
JOBS["track_steel"], JOBS["track_rubber"], JOBS["tyres"] = (track, "track_steel"), (track, "track_rubber"), (tyres, "")


def run(name):
    make, arg = JOBS[name]
    write(name, make(arg), SR, 3)


if __name__ == "__main__":
    wanted = [k for k in JOBS if len(sys.argv) < 2 or any(k.startswith(a) for a in sys.argv[1:])]
    with ProcessPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
        list(pool.map(run, wanted))

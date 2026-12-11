#!/usr/bin/env python3
"""Synthesises the AH-6J / MH-6J Little Bird's sounds from scratch (CC0, see audio/LICENSE.md).

Reuses the helpers in make_sounds.py. Writes audio/littlebird_*.ogg.
    python3 tools/audio/make_littlebird_sounds.py
The M134s and the 2.75 in rockets use the existing minigun_* and ffar_rocket_* sounds.
Loops are seamless: every tone and pulse train has a whole number of cycles per loop.

The MD 500 family's sound: a small five-blade rotor at ~492 rpm gives a fast (41 Hz) buzzing
"chop" rather than a slap, under the Allison 250's high turbine whine and the two-blade tail
rotor's ~98 Hz drone.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import band, fade_out, norm, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(530)
BLADE_HZ = 41.0          # 492 rpm x 5 blades


def smooth_noise(n, sr, hi, seed):
    """Periodic slow random signal, roughly -1..1, band-limited below hi Hz."""
    local = np.random.default_rng(seed)
    spec = np.fft.rfft(local.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / sr)
    spec[f > hi] = 0
    spec[0] = 0
    out = np.fft.irfft(spec, n)
    return out / (np.max(np.abs(out)) + 1e-9)


def blade_pass(sr, k, amp, f0):
    """One pass of a short, narrow blade: a quick thump with a little swish."""
    thump = np.sin(2 * np.pi * f0 * k / sr) * np.exp(-k / sr / 0.012)
    swish = band(rng.standard_normal(len(k)), sr, 200, 1800) * np.exp(-k / sr / 0.010)
    return amp * (thump + 0.5 * swish)


def littlebird_rotor_loop():
    """2 s loop, 82 blade passages (41 Hz): play at pitch_scale = rpm% * 41/41."""
    sr = 22050
    n = sr * 2
    slaps = 82
    period = n // slaps
    x = np.zeros(n)
    k = np.arange(period * 3)
    for i in range(slaps):
        # five blades: one slightly out of track gives the MD 500 its little lilt
        amp = (1.0, 0.9, 0.95, 0.92, 0.97)[i % 5] * (1 + 0.04 * rng.standard_normal())
        np.add.at(x, (i * period + k) % n, blade_pass(sr, k, amp, 95))
    rumble = shaped_noise(n, sr, 25, 250, tilt=-4)
    x = norm(x) + 0.25 * rumble
    write("littlebird_rotor_loop", norm(soft_clip(norm(x), 1.5)), sr)


def tail_rotor(n, sr, load, seed=0):
    """Two blades at ~2933 rpm: a 98 Hz drone with harmonics, buzzier with load."""
    t = np.arange(n) / sr
    x = np.zeros(n)
    for i, (f, a) in enumerate(((98.0, 1.0), (196.0, 0.6), (294.0, 0.35), (490.0, 0.15))):
        x += a * np.sin(2 * np.pi * f * t + i) * (0.75 + 0.25 * smooth_noise(n, sr, 8, 300 + i + seed))
    return norm(x) * load


def allison(n1, sr, seed=0):
    """Allison 250-C20/C30: a free turbine with the classic high whistle (~900 Hz gas producer
    tone and a bright 3.6 kHz compressor line) over a soft exhaust roar."""
    n = len(n1)
    drift = 0.002 * smooth_noise(n, sr, 0.5, 30 + seed)
    fs = 900.0 * n1 * (1 + drift)
    ph = 2 * np.pi * np.cumsum(fs) / sr
    x = np.zeros(n)
    for i, (k, a) in enumerate(((1, 0.5), (2, 0.35), (4, 0.9), (6, 0.25))):
        x += a * np.sin(k * ph + i) * (0.8 + 0.2 * smooth_noise(n, sr, 6.0, 40 + i + seed))
    load = np.clip(n1, 0, 1)
    roar = shaped_noise(n, sr, 90, 4000, tilt=-3.0) * (0.8 + 0.2 * smooth_noise(n, sr, 8.0, 80 + seed))
    hiss = shaped_noise(n, sr, 5000, 10000)
    return 0.5 * norm(x) * load ** 1.5 + 0.4 * roar * load ** 2 + 0.06 * hiss * load ** 2


def littlebird_turbine_loop():
    """Allison + tail rotor at flight power, 2 s seamless loop (pitch_scale = rpm%)."""
    sr = 44100
    n = sr * 2
    x = allison(np.ones(n), sr) + 0.45 * tail_rotor(n, sr, 1.0)
    write("littlebird_turbine_loop", norm(soft_clip(norm(x), 1.2), 0.85), sr)


def _rotor_run(rate, sr, n, f0=95):
    phase = np.cumsum(rate) / sr
    rotor = np.zeros(n)
    k = np.arange(int(0.08 * sr))
    last = 0
    idx = np.nonzero(np.diff(np.floor(phase)) > 0)[0]
    for i in idx:
        seg = blade_pass(sr, k, min(1.0, 0.2 + rate[i] / BLADE_HZ), f0)
        m = min(len(k), n - i)
        rotor[i:i + m] += seg[:m]
    return rotor


def littlebird_startup():
    """Starter whine, light-off, the Allison winds up, rotor and tail rotor come up. ~11 s."""
    sr = 44100
    T = 11.0
    t = np.arange(int(T * sr)) / sr
    n = len(t)
    n1 = np.maximum(0.25 * np.clip(t / 2.0, 0, 1) + 0.75 * np.clip((t - 2.2) / 6.5, 0, 1) ** 0.8, 1e-3)
    spool = np.clip((t - 2.6) / 7.5, 0, 1) ** 1.2
    rate = BLADE_HZ * spool
    eng = allison(n1, sr, seed=5)
    tail = tail_rotor(n, sr, spool ** 1.5, seed=3)
    starter = np.sin(2 * np.pi * np.cumsum(600 + 1300 * np.minimum(t / 3, 1)) / sr) * np.where(t < 3.5, 1, np.exp(-(t - 3.5) / 0.5)) * 0.2
    lo = int(2.2 * sr)
    k = np.arange(int(0.5 * sr))
    whoomp = np.zeros(n)
    whoomp[lo:lo + len(k)] = band(rng.standard_normal(len(k)), sr, 40, 500) * np.exp(-k / sr / 0.12)
    x = 0.55 * norm(eng) + 0.3 * tail + starter + 0.6 * whoomp + 0.7 * norm(_rotor_run(rate, sr, n))
    write("littlebird_startup", fade_out(norm(x, 0.85), sr, 0.3), sr)


def littlebird_shutdown():
    """Engine off: the whine winds down over 7 s, the rotor slows over 10 s."""
    sr = 44100
    T = 10.0
    t = np.arange(int(T * sr)) / sr
    n = len(t)
    n1 = np.maximum((1 - np.clip(t / 7.0, 0, 1)) ** 1.5, 1e-3)
    rate = BLADE_HZ * np.exp(-t / 3.2)
    eng = allison(n1, sr, seed=9) * np.exp(-t / 5)
    tail = tail_rotor(n, sr, np.exp(-t / 2.5), seed=4)
    x = 0.6 * norm(eng) + 0.3 * tail + 0.7 * norm(_rotor_run(rate, sr, n))
    write("littlebird_shutdown", fade_out(norm(x, 0.8), sr, 1.0), sr)


def main():
    for j in (littlebird_rotor_loop, littlebird_turbine_loop, littlebird_startup, littlebird_shutdown):
        j()


if __name__ == "__main__":
    main()

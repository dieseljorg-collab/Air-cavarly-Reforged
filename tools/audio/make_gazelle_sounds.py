#!/usr/bin/env python3
"""Synthesises the SA.342M Gazelle's sounds from scratch (CC0, see audio/LICENSE.md).

Reuses the helpers in make_sounds.py. Writes audio/gazelle_*.ogg, m621_*.ogg, sneb_rocket_*.ogg,
hot_launch.ogg.
    python3 tools/audio/make_gazelle_sounds.py
Loops are seamless: every tone and pulse train has a whole number of cycles per loop.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import band, fade_out, norm, reverb, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(1967)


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
    """One pass of a narrow, stiff 3-blade rotor: a soft thump and a short swish, much less
    crack than the Huey's wide two-blade rotor."""
    thump = np.sin(2 * np.pi * f0 * k / sr) * np.exp(-k / sr / 0.03)
    swish = band(rng.standard_normal(len(k)), sr, 150, 1400) * np.exp(-k / sr / 0.02)
    return amp * (thump + 0.55 * swish)


def gazelle_rotor_loop():
    """378 rpm x 3 blades = 18.9 Hz blade passage. 2 s loop with 38 passages (19 Hz):
    play at pitch_scale = rpm% * 18.9/19."""
    sr = 22050
    n = sr * 2
    slaps = 38
    period = n // slaps
    x = np.zeros(n)
    k = np.arange(period * 3)
    for i in range(slaps):
        amp = (1.0, 0.93, 0.96)[i % 3] * (1 + 0.04 * rng.standard_normal())
        np.add.at(x, (i * period + k) % n, blade_pass(sr, k, amp, 68))
    rumble = shaped_noise(n, sr, 20, 200, tilt=-4)
    x = norm(x) + 0.3 * rumble
    write("gazelle_rotor_loop", norm(soft_clip(norm(x), 1.4)), sr)


def fenestron(n, sr, load, seed=0):
    """The shrouded fan: 13 unevenly spaced blades at ~5774 rpm (about 96 Hz shaft): the uneven
    spacing spreads the 1.25 kHz blade tone into a broad buzz, with a hollow duct resonance."""
    t = np.arange(n) / sr
    x = np.zeros(n)
    for i, f in enumerate((1250.0, 1154.0, 1346.0, 2500.0, 96.0 * 7, 96.0 * 19)):
        x += (1.0 if i == 0 else 0.35) * np.sin(2 * np.pi * f * t * 1.0 + i) * (0.7 + 0.3 * smooth_noise(n, sr, 12, 200 + i + seed))
    buzz = band(rng.standard_normal(n), sr, 900, 2600) * (0.6 + 0.4 * smooth_noise(n, sr, 20, 210 + seed))
    return (0.5 * norm(x) + 0.5 * norm(buzz)) * load


def astazou(n1, sr, seed=0):
    """Turbomeca Astazou XIV: a single-shaft turbine running at constant speed (~43,000 rpm,
    717 Hz shaft) with a high, thin whine on top of a soft exhaust roar."""
    n = len(n1)
    drift = 0.002 * smooth_noise(n, sr, 0.6, 30 + seed)
    fs = 717.0 * n1 * (1 + drift)
    ph = 2 * np.pi * np.cumsum(fs) / sr
    x = np.zeros(n)
    for i, (k, a) in enumerate(((1, 0.25), (2, 0.5), (3, 0.9), (5, 0.35), (9, 0.18))):
        x += a * np.sin(k * ph + i) * (0.8 + 0.2 * smooth_noise(n, sr, 6.0, 40 + i + seed))
    load = np.clip(n1, 0, 1)
    roar = shaped_noise(n, sr, 80, 3500, tilt=-3.5) * (0.8 + 0.2 * smooth_noise(n, sr, 8.0, 80 + seed))
    hiss = shaped_noise(n, sr, 4500, 10000)
    return 0.45 * norm(x) * load ** 1.5 + 0.45 * roar * load ** 2 + 0.05 * hiss * load ** 2


def gazelle_turbine_loop():
    """Astazou + fenestron at flight power, 2 s seamless loop (pitch_scale = rpm%)."""
    sr = 44100
    n = sr * 2
    x = astazou(np.ones(n), sr) + 0.35 * fenestron(n, sr, 1.0)
    write("gazelle_turbine_loop", norm(soft_clip(norm(x), 1.2), 0.85), sr)


def gazelle_startup():
    """Starter whine, light-off, the Astazou winds up, the rotor starts and the fenestron's buzz
    rises with it. About 12 s."""
    sr = 44100
    T = 12.0
    t = np.arange(int(T * sr)) / sr
    n = len(t)
    n1 = np.maximum(0.25 * np.clip(t / 2.0, 0, 1) + 0.75 * np.clip((t - 2.5) / 7.0, 0, 1) ** 0.8, 1e-3)
    rate = 18.9 * np.clip((t - 3.0) / 8.0, 0, 1) ** 1.2
    eng = astazou(n1, sr, seed=5)
    fan = fenestron(n, sr, np.clip((t - 3.0) / 8.0, 0, 1) ** 1.5, seed=3)
    starter = np.sin(2 * np.pi * np.cumsum(700 + 1100 * np.minimum(t / 3, 1)) / sr) * np.where(t < 4, 1, np.exp(-(t - 4) / 0.6)) * 0.2
    lo = int(2.4 * sr)
    k = np.arange(int(0.5 * sr))
    whoomp = np.zeros(n)
    whoomp[lo:lo + len(k)] = band(rng.standard_normal(len(k)), sr, 40, 500) * np.exp(-k / sr / 0.12)
    phase = np.cumsum(rate) / sr
    rotor = np.zeros(n)
    k = np.arange(int(0.2 * sr))
    last = 0
    for i in range(n):
        if int(phase[i]) > last:
            last = int(phase[i])
            seg = blade_pass(sr, k, min(1.0, 0.25 + rate[i] / 18.9), 66)
            m = min(len(k), n - i)
            rotor[i:i + m] += seg[:m]
    x = 0.55 * norm(eng) + 0.25 * fan + starter + 0.7 * whoomp + 0.7 * norm(rotor)
    write("gazelle_startup", fade_out(norm(x, 0.85), sr, 0.3), sr)


def gazelle_shutdown():
    """Engine off: the whine winds down over 8 s, the rotor slows over 10 s."""
    sr = 44100
    T = 10.0
    t = np.arange(int(T * sr)) / sr
    n = len(t)
    n1 = np.maximum((1 - np.clip(t / 8.0, 0, 1)) ** 1.5, 1e-3)
    rate = 18.9 * np.exp(-t / 3.5)
    eng = astazou(n1, sr, seed=9) * np.exp(-t / 5)
    fan = fenestron(n, sr, np.exp(-t / 2.5), seed=4)
    phase = np.cumsum(rate) / sr
    rotor = np.zeros(n)
    k = np.arange(int(0.2 * sr))
    last = 0
    for i in range(n):
        if int(phase[i]) > last:
            last = int(phase[i])
            seg = blade_pass(sr, k, rate[i] / 18.9 + 0.1, 66)
            m = min(len(k), n - i)
            rotor[i:i + m] += seg[:m]
    x = 0.6 * norm(eng) + 0.25 * fan + 0.7 * norm(rotor)
    write("gazelle_shutdown", fade_out(norm(x, 0.8), sr, 1.0), sr)


def m621_shot(sr, local, k):
    """One 20 mm round: a deep, heavy boom with a hard crack, much more low end than a rifle."""
    crack = band(local.standard_normal(len(k)), sr, 900, 9000) * np.exp(-k / sr / 0.005)
    blast = band(local.standard_normal(len(k)), sr, 40, 900) * np.exp(-k / sr / 0.07)
    thump = np.sin(2 * np.pi * 70 * k / sr * (1 - 0.35 * np.minimum(k / sr / 0.06, 1))) * np.exp(-k / sr / 0.05)
    return soft_clip(norm(crack + 1.4 * blast + 1.2 * thump), 2.8)


def m621_burst_loop():
    """GIAT M621 at about 750 rpm: 25 rounds in a 2 s loop (12.5 /s), heavy and even."""
    sr = 44100
    n = sr * 2
    x = np.zeros(n)
    k = np.arange(int(0.4 * sr))
    for i in range(25):
        local = np.random.default_rng(1300 + i)
        shot = m621_shot(sr, local, k) * (1 + 0.06 * local.standard_normal())
        np.add.at(x, (int(i * n / 25) + k) % n, shot)
    x += 0.25 * shaped_noise(n, sr, 40, 900, tilt=-3)
    write("m621_burst_loop", norm(soft_clip(norm(x), 1.6)), sr)


def sneb_rocket(name, seed_off):
    """68 mm SNEB leaving the pod: ignition bang, hard motor roar, a short fading whoosh."""
    sr = 44100
    local = np.random.default_rng(820 + seed_off)
    n = int(2.0 * sr)
    t = np.arange(n) / sr
    pop = band(local.standard_normal(n), sr, 80, 5000) * np.exp(-t / 0.02)
    motor = band(local.standard_normal(n), sr, 350, 7000) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.5)
    tone = np.sin(2 * np.pi * np.cumsum(950 - 500 * np.minimum(t / 1.0, 1)) / sr) * np.exp(-t / 0.35) * 0.1
    x = reverb(1.6 * pop + motor + tone, sr, 1.0, 0.3, 150, 5000)[:n]
    write(name, fade_out(norm(x), sr, 0.4), sr)


def hot_launch():
    """HOT: the gas generator kicks the missile out of the tube (a deep 'whoomp'), the booster
    roars for a second, then the long sustainer hiss fades away downrange. About 5 s."""
    sr = 44100
    n = int(5.0 * sr)
    t = np.arange(n) / sr
    whoomp = (band(rng.standard_normal(n), sr, 30, 400) + 0.8 * np.sin(2 * np.pi * 45 * t)) * np.exp(-t / 0.12)
    boost = band(rng.standard_normal(n), sr, 200, 6000) * np.clip((t - 0.05) / 0.05, 0, 1) * np.exp(-np.maximum(t - 0.1, 0) / 0.6)
    sustain = band(rng.standard_normal(n), sr, 1500, 9000) * np.clip((t - 0.8) / 0.3, 0, 1) * np.exp(-np.maximum(t - 0.9, 0) / 1.6)
    x = reverb(1.4 * whoomp + 0.9 * boost + 0.35 * sustain, sr, 1.4, 0.35, 120, 4000)[:n]
    write("hot_launch", fade_out(norm(x), sr, 0.6), sr)


def door(name, opening):
    """Light hinged door: handle click, short hinge, latch."""
    sr = 44100
    n = int(0.7 * sr)
    t = np.arange(n) / sr
    x = band(rng.standard_normal(n), sr, 1800, 8000) * np.exp(-t / 0.003) * 0.8
    i0 = int((0.5 if opening else 0.4) * sr)
    kk = np.arange(n - i0)
    latch = np.zeros(n)
    latch[i0:] = band(rng.standard_normal(len(kk)), sr, 300, 3000) * np.exp(-kk / sr / 0.015)
    write(name, fade_out(norm(x + latch, 0.7), sr, 0.1), sr)


def main():
    jobs = [gazelle_rotor_loop, gazelle_turbine_loop, gazelle_startup, gazelle_shutdown, m621_burst_loop,
            lambda: sneb_rocket("sneb_rocket_0", 0), lambda: sneb_rocket("sneb_rocket_1", 1), hot_launch,
            lambda: door("gazelle_door_open", True), lambda: door("gazelle_door_close", False)]
    for j in jobs:
        j()


if __name__ == "__main__":
    main()

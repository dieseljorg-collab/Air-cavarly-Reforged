#!/usr/bin/env python3
"""Second-pass UH-60 Black Hawk sounds (CC0, synthesised, see audio/LICENSE.md).

Replaces rotor_loop, turbine_loop, turbine_start and minigun_loop/spinup/spindown with richer
versions (same names, same loop lengths, so GameAudio needs no change), and adds
bh_tailrotor_loop, bh_turbine_stop, bh_cabin_loop, bh_door_open, bh_door_close.
    python3 tools/audio/make_bh_sounds.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import band, fade_out, norm, reverb, shaped_noise, soft_clip, write  # noqa: E402
import make_mi8_sounds as m8  # noqa: E402

rng = np.random.default_rng(1974)


def rotor_loop():
    """Four-blade UH-60 rotor: 32 blade passages in 2 s (16 Hz, GameAudio scales to 17.2 Hz) = 8 whole
    revolutions. Sharper, higher 'chop' than the Mi-8, blade-vortex crack on the advancing blade,
    a once-per-rev throb and the transmission whine underneath."""
    sr = 22050
    n = sr * 2
    slaps = 32
    period = n // slaps
    t = np.arange(n) / sr
    x = np.zeros(n)
    k = np.arange(period * 3)
    blade_amp = [1.0, 0.88, 0.95, 0.83]
    for i in range(slaps):
        amp = blade_amp[i % 4] * (1 + 0.05 * rng.standard_normal())
        thump = np.sin(2 * np.pi * 66 * k / sr * (1 - 0.3 * np.minimum(k / sr / 0.03, 1))) * np.exp(-k / sr / 0.032)
        chop = band(rng.standard_normal(len(k)), sr, 150, 1200) * np.exp(-k / sr / 0.016)
        crack = band(rng.standard_normal(len(k)), sr, 900, 4500) * np.exp(-k / sr / 0.004)
        np.add.at(x, (i * period + k) % n, amp * (thump + 0.65 * chop + 0.35 * crack))
    throb = 0.25 * np.sin(2 * np.pi * 4 * t) ** 2
    rumble = shaped_noise(n, sr, 22, 240, tilt=-4)
    hiss = shaped_noise(n, sr, 300, 4000, tilt=-5) * (0.55 + 0.45 * np.cos(np.pi * slaps * t / 2) ** 2)
    whine = 0.06 * np.sin(2 * np.pi * 1015 * t) + 0.03 * np.sin(2 * np.pi * 2030 * t)
    x = norm(x) * (0.85 + throb) + 0.35 * rumble + 0.12 * hiss + whine
    write("rotor_loop", norm(soft_clip(norm(x), 1.35)), sr)


def turbine_loop():
    """Two T700-GE-701C: high whine with harmonics and beat, combustion roar, exhaust hiss. 2 s loop."""
    sr = 44100
    n = sr * 2
    t = np.arange(n) / sr
    wob = 0.06 * np.sin(2 * np.pi * 0.5 * t)
    x = np.zeros(n)
    for f, a in ((1180, 0.5), (1191, 0.4), (2360, 0.22), (3540, 0.1), (4720, 0.04), (7800, 0.03)):
        x += a * np.sin(2 * np.pi * (round(f * 2) / 2) * t + wob)
    roar = shaped_noise(n, sr, 50, 2500, tilt=-3)
    hiss = shaped_noise(n, sr, 2500, 10000)
    x = 0.5 * x / np.max(np.abs(x)) + 0.65 * roar + 0.14 * hiss
    write("turbine_loop", norm(x, 0.8), sr)


def turbine_start():
    """APU whine, starter engage, light-off pop and both engines spooling to idle. 9 s, as before."""
    sr = 44100
    t = np.arange(int(9.0 * sr)) / sr
    n = len(t)
    apu = np.sin(2 * np.pi * np.cumsum(2600 + 1600 * np.minimum(t / 1.5, 1)) / sr) * np.exp(-np.maximum(t - 3.0, 0) / 2.0)
    p = np.clip((t - 0.6) / 8.0, 0, 1)
    f = 150 + 1030 * (1 - (1 - p) ** 2)
    ph = 2 * np.pi * np.cumsum(f) / sr
    whine = (np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph) + 0.3 * np.sin(1.009 * ph)) * np.clip((t - 0.6) / 0.8, 0, 1)
    starter = np.sin(2 * np.pi * np.cumsum(80 + 300 * np.clip((t - 0.6) / 2.0, 0, 1)) / sr) * (t > 0.6) * np.exp(-np.maximum(t - 2.8, 0) / 0.6)
    roar = band(rng.standard_normal(n), sr, 60, 2500) * np.clip((t - 2.0) / 3.0, 0, 1)
    pop = band(rng.standard_normal(n), sr, 70, 900) * np.exp(-np.maximum(t - 2.0, 0) / 0.2) * (t > 2.0)
    x = 0.22 * apu + 0.42 * whine + 0.25 * starter + 0.6 * norm(roar) + 0.5 * norm(pop)
    write("turbine_start", fade_out(norm(x, 0.8), sr, 1.0), sr)


def bh_turbine_stop():
    sr = 44100
    t = np.arange(int(9.0 * sr)) / sr
    f = 1180 - 1060 * (1 - (1 - t / 9.0) ** 2.0)
    ph = 2 * np.pi * np.cumsum(f) / sr
    x = (np.sin(ph) + 0.35 * np.sin(2 * ph)) * np.exp(-t / 3.5) + 0.8 * norm(band(rng.standard_normal(len(t)), sr, 50, 2500)) * np.exp(-t / 1.0)
    write("bh_turbine_stop", fade_out(norm(x, 0.8), sr, 1.0), sr)


def bh_tailrotor_loop():
    """Four-blade canted tail rotor, ~1190 rpm: 80 Hz buzz (1 s loop, whole cycles)."""
    sr = 22050
    n = sr
    t = np.arange(n) / sr
    x = sum(a * np.sin(2 * np.pi * h * t + rng.uniform(0, 6.28)) for h, a in ((80, 1.0), (160, 0.55), (240, 0.3), (320, 0.18), (400, 0.1)))
    rasp = shaped_noise(n, sr, 400, 3000) * (0.4 + 0.6 * np.sin(np.pi * 80 * t) ** 8)
    write("bh_tailrotor_loop", norm(0.8 * norm(x) + 0.3 * rasp, 0.7), sr)


def bh_cabin_loop():
    """Inside the cabin with doors open: thumping rotor, transmission whine, wind buffet. 2 s loop."""
    sr = 22050
    n = sr * 2
    t = np.arange(n) / sr
    thr = np.zeros(n)
    period = n // 32
    k = np.arange(period * 3)
    for i in range(32):
        np.add.at(thr, (i * period + k) % n, np.sin(2 * np.pi * 52 * k / sr) * np.exp(-k / sr / 0.05))
    gear = 0.45 * np.sin(2 * np.pi * 1015 * t) + 0.2 * np.sin(2 * np.pi * 507.5 * t)
    wind = shaped_noise(n, sr, 80, 2500, tilt=-3) * (0.7 + 0.3 * np.sin(2 * np.pi * 1.5 * t) ** 2)
    x = 0.9 * norm(thr) + 0.2 * gear + 0.55 * wind
    write("bh_cabin_loop", norm(x, 0.75), sr)


def minigun_loop():
    """M134 at 3000 rpm: 50 rounds/s ripping 'brrrt', motor whine at 3 revolutions per 50 rounds, links and brass. 1 s loop."""
    sr = 44100
    n = sr
    t = np.arange(n) / sr
    x = np.zeros(n)
    k = np.arange(int(0.04 * sr))
    for i in range(50):
        local = np.random.default_rng(300 + i)
        crack = band(local.standard_normal(len(k)), sr, 800, 10000) * np.exp(-k / sr / 0.004)
        body = band(local.standard_normal(len(k)), sr, 80, 900) * np.exp(-k / sr / 0.014)
        thump = np.sin(2 * np.pi * 120 * k / sr) * np.exp(-k / sr / 0.01)
        np.add.at(x, (i * (n // 50) + k) % n, (crack + 1.2 * body + 0.8 * thump) * (1 + 0.1 * local.standard_normal()))
    motor = 0.12 * np.sin(2 * np.pi * 500 * t) + 0.06 * np.sin(2 * np.pi * 1500 * t)
    brass = shaped_noise(n, sr, 3000, 9000) * 0.08
    roar = shaped_noise(n, sr, 40, 600, tilt=-3) * 0.4
    x = soft_clip(norm(x), 2.4) + motor + brass + roar
    write("minigun_loop", norm(x), sr)


def minigun_spin(up):
    sr = 44100
    dur = 0.4 if up else 1.3
    t = np.arange(int(dur * sr)) / sr
    p = np.clip(t / (0.35 if up else 1.2), 0, 1)
    speed = p ** 0.8 if up else (1 - p) ** 1.6
    ph = 2 * np.pi * np.cumsum(60 + 440 * speed) / sr
    x = np.sin(ph) + 0.45 * np.sin(3 * ph) + 0.2 * np.sin(6 * ph)
    clatter = band(rng.standard_normal(len(t)), sr, 600, 5000) * (0.5 + 0.5 * np.sign(np.sin(ph * 1.5)))
    x = (0.7 * x + 0.3 * clatter * speed) * (0.3 + 0.7 * speed)
    x = fade_out(x, sr, 0.05)
    x[: int(0.01 * sr)] *= np.linspace(0, 1, int(0.01 * sr))
    write("minigun_spinup" if up else "minigun_spindown", norm(x, 0.6), sr)


def main():
    for j in (rotor_loop, turbine_loop, turbine_start, bh_turbine_stop, bh_tailrotor_loop, bh_cabin_loop, minigun_loop,
              lambda: minigun_spin(True), lambda: minigun_spin(False),
              lambda: m8.door_slide("bh_door_open", True), lambda: m8.door_slide("bh_door_close", False)):
        j()


if __name__ == "__main__":
    main()

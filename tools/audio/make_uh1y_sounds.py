#!/usr/bin/env python3
"""UH-1Y Venom rotor sound (CC0, synthesised, see audio/LICENSE.md).
    python3 tools/audio/make_uh1y_sounds.py
Writes audio/uh1y_rotor_loop.ogg. The Venom has the Black Hawk's engines (two T700s), so it
reuses turbine_loop / turbine_start / bh_turbine_stop, and the minigun_* sounds for its GAU-17s.

A four-blade soft-in-plane composite rotor at ~330 rpm: 22 blade passages a second, a quicker,
flatter "whop" than the UH-60's, with a strong blade-vortex crack in turns, plus the Bell's
higher transmission whine and the four-blade tail rotor's drone.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import band, norm, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(2008)
BLADE_HZ = 22.0          # 4 blades x 330 rpm


def uh1y_rotor_loop():
    """2 s loop, 44 blade passages (22 Hz) = 11 whole revolutions."""
    sr = 22050
    n = sr * 2
    slaps = 44
    period = n // slaps
    t = np.arange(n) / sr
    x = np.zeros(n)
    k = np.arange(period * 3)
    blade_amp = [1.0, 0.9, 0.96, 0.86]
    for i in range(slaps):
        amp = blade_amp[i % 4] * (1 + 0.05 * rng.standard_normal())
        thump = np.sin(2 * np.pi * 74 * k / sr * (1 - 0.3 * np.minimum(k / sr / 0.025, 1))) * np.exp(-k / sr / 0.026)
        chop = band(rng.standard_normal(len(k)), sr, 160, 1400) * np.exp(-k / sr / 0.013)
        crack = band(rng.standard_normal(len(k)), sr, 1000, 5000) * np.exp(-k / sr / 0.0035)
        np.add.at(x, (i * period + k) % n, amp * (thump + 0.6 * chop + 0.4 * crack))
    throb = 0.22 * np.sin(2 * np.pi * 5.5 * t) ** 2          # once per rev (5.5 Hz)
    rumble = shaped_noise(n, sr, 22, 260, tilt=-4)
    hiss = shaped_noise(n, sr, 300, 4500, tilt=-5) * (0.55 + 0.45 * np.cos(np.pi * slaps * t / 2) ** 2)
    whine = 0.07 * np.sin(2 * np.pi * 1210 * t) + 0.03 * np.sin(2 * np.pi * 2420 * t)
    tail = 0.10 * np.sin(2 * np.pi * 111 * t) * (0.7 + 0.3 * np.sin(2 * np.pi * 27.5 * t))   # 4 x 1660 rpm / 60
    x = norm(x) * (0.85 + throb) + 0.35 * rumble + 0.12 * hiss + whine + tail
    write("uh1y_rotor_loop", norm(soft_clip(norm(x), 1.35)), sr)


if __name__ == "__main__":
    uh1y_rotor_loop()

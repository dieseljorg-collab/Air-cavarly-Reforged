#!/usr/bin/env python3
"""CH-47D Chinook rotor sound (CC0, synthesised, see audio/LICENSE.md).
    python3 tools/audio/make_ch47_sounds.py
Writes audio/ch47_rotor_loop.ogg. The turbines reuse turbine_loop / turbine_start.

Two three-blade 60 ft rotors at 225 rpm, meshing: each gives 11.25 blade passes a second, the
aft one half a pass behind the forward one, so the ear hears 22.5 thuds a second that alternate
deep (forward rotor, nearer the cockpit) and harder (aft rotor, its blades cutting the forward
rotor's wake): the Chinook's heavy "wokka-wokka". A slow once-per-rev throb at 3.75 Hz, the
combining and forward gearboxes' whine and the sync-shaft hum on top.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import band, norm, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(1962)
BLADE_HZ = 11.25         # per rotor: 3 blades x 225 rpm


def ch47_rotor_loop():
    """4 s loop: 45 blade passes per rotor = 15 whole revolutions."""
    sr = 22050
    n = sr * 4
    slaps = 45
    period = n / slaps
    t = np.arange(n) / sr
    x = np.zeros(n)
    k = np.arange(int(period * 3))
    for rotor, (f0, amp0, crack_amp, offs) in enumerate(((58.0, 1.0, 0.35, 0.0), (70.0, 0.85, 0.75, 0.5))):
        blade_amp = [1.0, 0.92, 0.96] if rotor == 0 else [0.94, 1.0, 0.9]
        for i in range(slaps):
            amp = amp0 * blade_amp[i % 3] * (1 + 0.05 * rng.standard_normal())
            thump = np.sin(2 * np.pi * f0 * k / sr * (1 - 0.35 * np.minimum(k / sr / 0.035, 1))) * np.exp(-k / sr / 0.040)
            chop = band(rng.standard_normal(len(k)), sr, 120, 1100) * np.exp(-k / sr / 0.018)
            crack = band(rng.standard_normal(len(k)), sr, 700, 4200) * np.exp(-k / sr / 0.005)
            start = int(round((i + offs) * period))
            np.add.at(x, (start + k) % n, amp * (thump + 0.55 * chop + crack_amp * crack))
    throb = 0.25 * np.sin(2 * np.pi * 3.75 * t) ** 2
    rumble = shaped_noise(n, sr, 18, 220, tilt=-4)
    hiss = shaped_noise(n, sr, 300, 4000, tilt=-5) * (0.6 + 0.4 * np.cos(np.pi * 2 * slaps * t / 4) ** 2)
    whine = 0.06 * np.sin(2 * np.pi * 980 * t) + 0.025 * np.sin(2 * np.pi * 1960 * t) + 0.03 * np.sin(2 * np.pi * 1490 * t)
    hum = 0.05 * np.sin(2 * np.pi * 116.25 * t)        # sync shaft
    x = norm(x) * (0.85 + throb) + 0.4 * rumble + 0.12 * hiss + whine + hum
    write("ch47_rotor_loop", norm(soft_clip(norm(x), 1.4)), sr)


if __name__ == "__main__":
    ch47_rotor_loop()

#!/usr/bin/env python3
"""C-130H propeller sound (CC0, synthesised, see audio/LICENSE.md).
    python3 tools/audio/make_c130_sounds.py
Writes audio/c130_prop_loop.ogg. The turbines reuse turbine_loop / turbine_start.

Four four-blade propellers at 1,020 rpm: 68 blade passes a second each, a deep buzzing drone with strong
harmonics. The engines are never quite in step, so the four drones beat slowly against each other, the
Hercules' well-known "wow-wow". Whole numbers of cycles in 8 s, so the loop has no seam.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import norm, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(1954)
SECONDS = 8


def c130_prop_loop():
    sr = 22050
    n = sr * SECONDS
    t = np.arange(n) / sr
    x = np.zeros(n)
    # each propeller's blade rate, in cycles per loop: 68 Hz, a fraction apart
    for cycles, level in ((544, 1.0), (546, 0.9), (541, 0.85), (545, 0.8)):
        f = cycles / SECONDS
        for h in range(1, 13):
            x += level * h ** -0.85 * np.sin(2 * np.pi * f * h * t + rng.uniform(0, 2 * np.pi))
        # one blade a little off the others: the propeller's own turn, 17 Hz
        x += level * 0.22 * np.sin(2 * np.pi * f * t) * np.sin(2 * np.pi * round(cycles / 4) / SECONDS * t)
    rush = shaped_noise(n, sr, 150, 3500, tilt=-4) * (0.7 + 0.3 * np.sin(2 * np.pi * 68 * t))
    rumble = shaped_noise(n, sr, 25, 160, tilt=-3)
    whine = 0.05 * np.sin(2 * np.pi * 1720 * t) + 0.03 * np.sin(2 * np.pi * 2310 * t)
    x = norm(x) + 0.30 * rush + 0.25 * rumble + whine
    write("c130_prop_loop", norm(soft_clip(norm(x), 1.5)), sr)


if __name__ == "__main__":
    c130_prop_loop()

#!/usr/bin/env python3
"""Synthesises the radar warning receiver's tones from scratch (CC0, see audio/LICENSE.md).

    python3 tools/audio/make_radar_sounds.py      # writes audio/rwr_*.ogg
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import SR, norm, t_axis, write  # noqa: E402

TAU = 2 * np.pi


def buzz(t, hz):
    """A thin, rasping tone, as a radar's pulses sound in a headset (whole hertz: it loops)."""
    return sum(np.sin(TAU * hz * k * t) / k for k in (1, 2, 3, 5))


def gate(t, period, on, edge=0.004):
    """1 for the first `on` seconds of each `period`, with soft edges."""
    p = t % period
    return np.clip(np.minimum(p, on - p) / edge, 0, 1)


def main():
    t = t_axis(0.42)
    write("rwr_new", norm(buzz(t, 1250) * gate(t, 0.14, 0.07), 0.5))              # three chirps: a new radar
    t = t_axis(2.0)
    write("rwr_track", norm(buzz(t, 620) * gate(t, 0.5, 0.16), 0.4))              # it follows us
    warble = np.where(gate(t, 0.125, 0.0625, 1e-9) > 0, buzz(t, 1520), buzz(t, 1120))
    write("rwr_lock", norm(warble * gate(t, 0.0625, 0.0615, 0.002), 0.45))        # its guns are laid


if __name__ == "__main__":
    main()

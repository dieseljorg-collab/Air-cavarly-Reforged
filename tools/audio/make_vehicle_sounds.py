#!/usr/bin/env python3
"""Engines of the ground vehicles the player rides in (VehicleRide), synthesised like the rest of audio/
(see make_sounds.py), CC0:
    truck_engine_loop   a six cylinder truck diesel at about 1000 rpm, 4 s loop
    track_engine_loop   a big V8 diesel (Cummins VTA-903 class) with a turbocharger whistle, 4 s loop
    track_clatter_loop  track links over sprocket and road wheels at about 8 m/s, 4 s loop
The game moves pitch and loudness with the engine and the speed.
    python3 tools/audio/make_vehicle_sounds.py
"""
import numpy as np

from make_sounds import SR, norm, shaped_noise, soft_clip, write

SECONDS = 4
N = SR * SECONDS
rng = np.random.default_rng(1988)


def train(per_second, decay, freqs, uneven, seed):
    """Ringing knocks, a whole number of them per loop, wrapped round so that the loop has no seam."""
    r = np.random.default_rng(seed)
    count = int(per_second * SECONDS)
    out = np.zeros(N)
    m = int(SR * decay * 6)
    t = np.arange(m) / SR
    hit = np.exp(-t / decay) * sum(a * np.sin(2 * np.pi * f * t + p) for f, a, p in freqs)
    level = 1 + uneven * r.standard_normal(8)            # the same cylinders again and again
    for k in range(count):
        at = int((k + 0.06 * uneven * r.standard_normal()) * N / count)
        idx = (at + np.arange(m)) % N
        out[idx] += hit * level[k % 8] * (1 + 0.08 * r.standard_normal())
    return out


def tone(freq, seconds=SECONDS):
    return np.sin(2 * np.pi * round(freq * seconds) / seconds * np.arange(N) / SR)


def truck():
    fire = train(50, 0.016, [(62, 1.0, 0.2), (118, 0.6, 1.0), (190, 0.3, 0.4)], 0.22, 1)
    knock = train(50, 0.0028, [(1450, 1.0, 0.0), (2300, 0.6, 0.5), (3400, 0.25, 0.9)], 0.35, 2)
    x = norm(fire) * 0.75 + norm(knock) * 0.16
    x += shaped_noise(N, SR, 60, 900, -3) * 0.14 + shaped_noise(N, SR, 1200, 5000, -2) * 0.035
    x += tone(25) * 0.12 + tone(640) * 0.012 + tone(1280) * 0.008      # the shaft, the fan and the gears
    return soft_clip(x * 1.3)


def tracked():
    fire = train(80, 0.012, [(80, 1.0, 0.1), (160, 0.7, 0.8), (245, 0.35, 0.3)], 0.28, 3)
    knock = train(80, 0.002, [(1150, 1.0, 0.0), (1900, 0.6, 0.6)], 0.3, 4)
    x = norm(fire) * 0.7 + norm(knock) * 0.12
    x += shaped_noise(N, SR, 45, 700, -3) * 0.22 + shaped_noise(N, SR, 900, 4500, -2) * 0.05
    x += tone(20) * 0.16 + tone(40) * 0.12
    wobble = 1 + 0.25 * tone(1.25)
    x += (tone(2350) * 0.02 + tone(2362) * 0.014 + tone(4712) * 0.006) * wobble      # the turbocharger
    return soft_clip(x * 1.3)


def clatter():
    links = train(52, 0.006, [(410, 1.0, 0.0), (870, 0.8, 0.7), (1630, 0.5, 0.2), (2900, 0.3, 1.1)], 0.45, 5)
    wheels = train(26, 0.02, [(95, 1.0, 0.0), (210, 0.6, 0.4)], 0.4, 6)
    squeal = tone(1180) * (0.5 + 0.5 * tone(2.0)) ** 4 * 0.03 + tone(1510) * (0.5 + 0.5 * tone(3.25)) ** 6 * 0.02
    return soft_clip(norm(links) * 0.55 + norm(wheels) * 0.35 + shaped_noise(N, SR, 90, 2500, -3) * 0.2 + squeal)


if __name__ == "__main__":
    write("truck_engine_loop", norm(truck()))
    write("track_engine_loop", norm(tracked()))
    write("track_clatter_loop", norm(clatter()))

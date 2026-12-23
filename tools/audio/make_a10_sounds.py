#!/usr/bin/env python3
"""Synthesises the A-10 cockpit's sounds from scratch (CC0, see audio/LICENSE.md).

    python3 tools/audio/make_a10_sounds.py        # writes audio/a10_*.ogg
Loops are seamless: tones have a whole number of cycles per loop and noise is periodic.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import SR, band, env, norm, shaped_noise, soft_clip, t_axis, write  # noqa: E402

TAU = 2 * np.pi


def tone(sec, hz, amp=1.0, ph=0.0):
    t = t_axis(sec)
    return amp * np.sin(TAU * round(hz * sec) / sec * t + ph)


def loop(name, x, peak=0.7):
    write(name, norm(x, peak))


def morse(word, hz, sec):
    code = {"H": "....", "O": "---", "G": "--.", "I": "..", "R": ".-."}
    n = int(sec * SR)
    out = np.zeros(n)
    p = 0.2
    for ch in word:
        for s in code[ch]:
            d = 0.1 if s == "." else 0.3
            a, b = int(p * SR), int((p + d) * SR)
            t = np.arange(b - a) / SR
            out[a:b] = np.sin(TAU * hz * t) * np.minimum(1, np.minimum(t, d - t) / 0.006)
            p += d + 0.1
        p += 0.2
    return out


def main():
    n = 2 * SR
    t = t_axis(2.0)
    # turbines: whine with its blade tones over a broad rush of air
    apu = sum(tone(2, f, a, f) for f, a in [(612, .35), (1224, .2), (3061, .28), (4310, .1)])
    loop("a10_apu_loop", apu * 0.5 + shaped_noise(n, SR, 300, 6000, -2) * 0.9, 0.6)
    fan = sum(tone(2, f, a, f) for f, a in [(118, .3), (236, .16), (943, .22), (1886, .26), (2829, .12), (5210, .05)])
    fan *= 1 + 0.08 * tone(2, 3) + 0.05 * tone(2, 7.5)
    loop("a10_engine_loop", fan * 0.6 + shaped_noise(n, SR, 60, 2500, -4) * 0.8, 0.6)
    loop("a10_static", shaped_noise(n, SR, 350, 3200) * (0.8 + 0.2 * tone(2, 5)), 0.35)
    growl = np.sign(np.sin(TAU * 105 * t)) * 0.3 + shaped_noise(n, SR, 200, 1400) * 0.7
    loop("a10_growl", growl * (0.75 + 0.25 * tone(2, 21)), 0.4)
    loop("a10_morse_tcn", morse("HOG", 1350, 6), 0.35)
    loop("a10_morse_ils", morse("IHOG", 1020, 6), 0.35)
    loop("a10_rwr", np.where((t * 8 % 1) < 0.5, np.sign(np.sin(TAU * 1500 * t)), np.sign(np.sin(TAU * 1000 * t))) * 0.3, 0.3)
    blip = np.zeros(n)
    k = int(0.05 * SR)
    blip[:k] = np.sin(TAU * 1800 * t[:k]) * np.hanning(k)
    loop("a10_iff", blip, 0.3)
    t4 = t_axis(4.2)
    m = len(t4)
    phase = t4 / 4.2
    shape = np.where(phase < 0.4, np.abs(np.sin(np.pi * phase / 0.4)) ** 0.7, 0) + 0.7 * np.where((phase > 0.48) & (phase < 0.92), np.sin(np.pi * np.clip((phase - 0.48) / 0.44, 0, 1)) ** 0.8, 0)
    loop("a10_breath", shaped_noise(m, SR, 500, 2600) * shape, 0.35)
    loop("a10_horn", soft_clip(tone(2, 250) + 0.5 * tone(2, 500) + 0.3 * tone(2, 750)) * ((t * 4 % 1) < 0.55), 0.4)
    loop("a10_stall", np.sign(np.sin(TAU * 900 * t)) * ((t * 5 % 1) < 0.5) * 0.3, 0.3)
    loop("a10_air", shaped_noise(n, SR, 150, 4500, -3), 0.4)
    loop("a10_rain", shaped_noise(n, SR, 900, 9000), 0.4)
    loop("a10_inverter", tone(2, 400) * 0.5 + tone(2, 800) * 0.25 + tone(2, 1200) * 0.1, 0.18)
    # the gun: 65 rounds a second is a note, not shots
    gun = np.zeros(n)
    for i in range(130):
        a = int(i * SR / 65)
        s = env(int(0.05 * SR), SR, 0.0006, 0.007)
        idx = (np.arange(len(s)) + a) % n
        gun[idx] += s * rng_noise(len(s), i) * (0.85 + 0.15 * np.sin(i * 1.7))
    loop("a10_gun_loop", soft_clip(gun * 2.2 + tone(2, 65, 0.6) + tone(2, 130, 0.35) + shaped_noise(n, SR, 40, 900, -3) * 0.5), 0.95)
    tail = rng_noise(int(1.2 * SR), 5) * env(int(1.2 * SR), SR, 0.002, 0.25)
    write("a10_gun_end", norm(fade_out(band(tail, SR, 50, 1800)), 0.8))
    # one-shots
    def hit(sec, lo, hi, decay, seed, ring=0.0, hz=0):
        k = int(sec * SR)
        x = band(rng_noise(k, seed), SR, lo, hi) * env(k, SR, 0.001, decay)
        x = x / (np.max(np.abs(x)) + 1e-9)
        if ring:
            x += ring * np.sin(TAU * hz * np.arange(k) / SR) * env(k, SR, 0.001, decay * 2)
        return fade_out(x)
    write("a10_click", norm(np.concatenate([hit(0.02, 1500, 9000, 0.003, 1), hit(0.05, 900, 6000, 0.006, 2, 0.3, 2100)]), 0.6))
    write("a10_relay", norm(hit(0.12, 300, 5000, 0.012, 3, 0.4, 700), 0.6))
    write("a10_clunk", norm(hit(0.5, 60, 1400, 0.05, 4, 0.8, 95), 0.85))
    write("a10_hiss", norm(hit(2.2, 700, 9000, 0.6, 6), 0.6))
    write("a10_pop", norm(hit(0.4, 100, 3000, 0.03, 7, 0.6, 140), 0.7))
    k = int(2.5 * SR)
    tt = np.arange(k) / SR
    whoomp = band(rng_noise(k, 8), SR, 40, 700) * np.minimum(tt / 0.3, 1) * np.exp(-np.maximum(tt - 0.4, 0) / 0.6)
    write("a10_light", norm(fade_out(whoomp), 0.6))
    write("a10_tone", norm(tone(0.6, 1020) * np.hanning(int(0.6 * SR)) ** 0.2, 0.35))
    k = int(2.0 * SR)
    boom = band(rng_noise(k, 9), SR, 40, 6000) * env(k, SR, 0.002, 0.5)
    write("a10_eject", norm(fade_out(soft_clip(boom * 5)), 0.95))


def fade_out(x):
    k = len(x) // 4
    return np.concatenate([x[:-k], x[-k:] * np.linspace(1, 0, k) ** 2])


def rng_noise(n, seed):
    return np.random.default_rng(1972 + seed).standard_normal(n)


if __name__ == "__main__":
    main()

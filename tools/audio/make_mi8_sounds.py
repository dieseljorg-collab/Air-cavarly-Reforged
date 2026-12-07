#!/usr/bin/env python3
"""Synthesises the Mi-8 gunship's sounds from scratch (CC0, see audio/LICENSE.md).

Reuses the helpers in make_sounds.py. Writes audio/mi8_*.ogg, dshk_*.ogg, s5_rocket_*.ogg.
    python3 tools/audio/make_mi8_sounds.py
Loops are seamless: every tone and pulse train has a whole number of cycles per loop.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import make_sounds as ms  # noqa: E402
from make_sounds import band, env, fade_out, norm, reverb, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(1967)


def lowpass(x, sr, hi):
    return band(x, sr, 5, hi)


def mi8_rotor_loop():
    """Five-blade main rotor, 2 s loop with 30 blade passages (15 Hz) = 6 whole revolutions.
    At 100 % (192 rpm) the real blade rate is 16 Hz, so play it at pitch_scale = rpm% * 16/15.
    Heavier and slower than the UH-60 slap: deep 'wop', long body, one blade a little louder."""
    sr = 22050
    n = sr * 2
    slaps = 30
    period = n // slaps
    x = np.zeros(n)
    k = np.arange(period * 4)
    blade_amp = [1.0, 0.9, 0.95, 0.84, 0.92]
    for i in range(slaps):
        amp = blade_amp[i % 5] * (1 + 0.06 * rng.standard_normal())
        f0 = 44 + 3 * (i % 5)
        thump = np.sin(2 * np.pi * f0 * k / sr * (1 - 0.25 * np.minimum(k / sr / 0.06, 1))) * np.exp(-k / sr / 0.055)
        wop = band(rng.standard_normal(len(k)), sr, 90, 700) * np.exp(-k / sr / 0.03)
        crack = band(rng.standard_normal(len(k)), sr, 600, 2500) * np.exp(-k / sr / 0.006)
        slap = amp * (thump + 0.6 * wop + 0.18 * crack)
        np.add.at(x, (i * period + k) % n, slap)
    rumble = shaped_noise(n, sr, 18, 200, tilt=-4)
    hiss = shaped_noise(n, sr, 250, 3000, tilt=-5)
    breathe = 0.55 + 0.45 * np.cos(np.pi * slaps * np.arange(n) / n) ** 2
    x = norm(x) + 0.42 * rumble + 0.1 * hiss * breathe
    write("mi8_rotor_loop", norm(soft_clip(norm(x), 1.4)), sr)


def mi8_tailrotor_loop():
    """Three-blade tail rotor at 1124 rpm: 56 Hz buzz with a raspy edge. 1 s loop."""
    sr = 22050
    n = sr
    t = np.arange(n) / sr
    x = np.zeros(n)
    for h, a in ((56, 1.0), (112, 0.5), (168, 0.35), (224, 0.2), (280, 0.12)):
        x += a * np.sin(2 * np.pi * h * t + rng.uniform(0, 6.28))
    rasp = shaped_noise(n, sr, 300, 2200) * (0.5 + 0.5 * np.sin(2 * np.pi * 56 * t) ** 8)
    write("mi8_tailrotor_loop", norm(0.8 * norm(x) + 0.35 * rasp, 0.7), sr)


def turbine_tones(t, base, wob=0.0):
    x = np.zeros_like(t)
    for f, a in ((base, 0.55), (base * 2, 0.25), (base * 1.012, 0.35), (base * 3, 0.08), (base * 4.31, 0.05)):
        f = round(f * 2) / 2
        x += a * np.sin(2 * np.pi * f * t + wob)
    return x


def mi8_turbine_loop():
    """Two TV3-117 turboshafts behind the dust filters, exhaust through the EVU boxes:
    the Mi-8's characteristic high howl over a muffled roar, plus the gearbox whine. 2 s loop."""
    sr = 44100
    n = sr * 2
    t = np.arange(n) / sr
    wob = 30 * 0.002 * np.sin(2 * np.pi * 0.5 * t)
    howl = turbine_tones(t, 1520, wob)
    gear = 0.35 * np.sin(2 * np.pi * 652 * t) + 0.15 * np.sin(2 * np.pi * 1304 * t)
    roar = shaped_noise(n, sr, 40, 1400, tilt=-4)
    hiss = shaped_noise(n, sr, 3000, 9000)
    x = 0.5 * howl / np.max(np.abs(howl)) + 0.25 * gear + 0.7 * roar + 0.08 * hiss
    write("mi8_turbine_loop", norm(x, 0.8), sr)


def spool(sr, seconds, f_from, f_to, curve):
    t = np.arange(int(seconds * sr)) / sr
    f = f_from + (f_to - f_from) * curve(t / seconds)
    ph = 2 * np.pi * np.cumsum(f) / sr
    return t, f, ph


def mi8_turbine_start():
    """AI-9V APU start (high whine), then both engines spool and light off. About 14 s."""
    sr = 44100
    t, f, ph = spool(sr, 14.0, 300, 1520, lambda u: np.clip((u - 0.18) / 0.82, 0, 1) ** 0.7)
    apu_t = t < 4.0
    apu = np.where(apu_t, 1, np.exp(-(t - 4.0) / 1.5)) * (np.sin(2 * np.pi * np.cumsum(3000 + 2200 * np.minimum(t / 2.5, 1)) / sr) * 0.3)
    eng = (np.sin(ph) + 0.4 * np.sin(2 * ph) + 0.25 * np.sin(1.012 * ph)) * np.clip((t - 2.5) / 3, 0, 1)
    n = len(t)
    roar = band(rng.standard_normal(n), sr, 40, 1400) * np.clip((t - 4.5) / 4, 0, 1) ** 1.5
    pop = np.zeros(n)
    i0 = int(5.2 * sr)
    k = np.arange(int(0.4 * sr))
    pop[i0:i0 + len(k)] = band(rng.standard_normal(len(k)), sr, 60, 800) * np.exp(-k / sr / 0.08)
    x = 0.5 * apu + 0.45 * norm(eng) + 0.6 * norm(roar) + 0.8 * pop
    write("mi8_turbine_start", fade_out(norm(x, 0.8), sr, 0.2), sr)


def mi8_turbine_stop():
    """Engines cut: howl falls away over 10 s, roar dies first."""
    sr = 44100
    t, f, ph = spool(sr, 10.0, 1520, 120, lambda u: 1 - (1 - u) ** 2.2)
    n = len(t)
    eng = (np.sin(ph) + 0.4 * np.sin(2 * ph)) * np.exp(-t / 4.0)
    roar = band(rng.standard_normal(n), sr, 40, 1400) * np.exp(-t / 1.2)
    write("mi8_turbine_stop", fade_out(norm(0.6 * eng + 0.7 * roar, 0.8), sr, 1.0), sr)


def mi8_cabin_loop():
    """Inside the cabin: rotor and gearbox through the airframe, heavy low-pass. 2 s loop."""
    sr = 22050
    n = sr * 2
    t = np.arange(n) / sr
    thr = np.zeros(n)
    period = n // 30
    k = np.arange(period * 3)
    for i in range(30):
        np.add.at(thr, (i * period + k) % n, np.sin(2 * np.pi * 40 * k / sr) * np.exp(-k / sr / 0.07))
    gear = 0.5 * np.sin(2 * np.pi * 652 * t) + 0.2 * np.sin(2 * np.pi * 1304 * t) + 0.15 * np.sin(2 * np.pi * 326 * t)
    rumble = shaped_noise(n, sr, 20, 500, tilt=-3)
    rattle = shaped_noise(n, sr, 800, 4000) * (0.4 + 0.6 * (np.sin(np.pi * 30 * t) ** 6))
    x = 0.9 * norm(thr) + 0.25 * gear + 0.6 * rumble + 0.06 * rattle
    write("mi8_cabin_loop", norm(x, 0.75), sr)


def dshk_shot(name, seed_off):
    """12.7 mm DShK: deep muzzle blast, sharp crack, bolt clank, long outdoor tail."""
    sr = 44100
    local = np.random.default_rng(500 + seed_off)
    n = int(1.4 * sr)
    k = np.arange(n)
    crack = band(local.standard_normal(n), sr, 700, 9000) * np.exp(-k / sr / 0.006)
    boom = band(local.standard_normal(n), sr, 30, 600) * np.exp(-k / sr / 0.09)
    thump = np.sin(2 * np.pi * 85 * k / sr * (1 - 0.35 * np.minimum(k / sr / 0.06, 1))) * np.exp(-k / sr / 0.06)
    clank = np.zeros(n)
    i0 = int(0.045 * sr)
    kk = np.arange(int(0.05 * sr))
    ring = sum(np.sin(2 * np.pi * f * kk / sr) for f in (1850, 2730, 4100)) * np.exp(-kk / sr / 0.012)
    clank[i0:i0 + len(kk)] = ring
    x = soft_clip(norm(1.1 * crack + 1.6 * boom + 1.2 * thump), 3.0) + 0.15 * clank
    x = reverb(x, sr, 1.2, 0.45, 100, 3000)[:n]
    write(name, fade_out(norm(x), sr, 0.25), sr)


def dshk_burst_loop():
    """DShK at 600 rpm: 10 shots a second, 1 s loop, for holding the trigger."""
    sr = 44100
    n = sr
    x = np.zeros(n)
    k = np.arange(int(0.35 * sr))
    for i in range(10):
        local = np.random.default_rng(900 + i)
        crack = band(local.standard_normal(len(k)), sr, 700, 9000) * np.exp(-k / sr / 0.006)
        boom = band(local.standard_normal(len(k)), sr, 30, 600) * np.exp(-k / sr / 0.07)
        thump = np.sin(2 * np.pi * 85 * k / sr) * np.exp(-k / sr / 0.05)
        shot = soft_clip(norm(crack + 1.5 * boom + thump), 2.5) * (1 + 0.08 * local.standard_normal())
        np.add.at(x, (i * (n // 10) + k) % n, shot)
    x += 0.25 * shaped_noise(n, sr, 60, 900, tilt=-3)
    write("dshk_burst_loop", norm(soft_clip(norm(x), 1.5)), sr)


def s5_rocket(name, seed_off):
    """S-5/S-8 rocket leaving a UB-32 pod: ignition pop, motor hiss that rises and fades away."""
    sr = 44100
    local = np.random.default_rng(700 + seed_off)
    n = int(2.2 * sr)
    t = np.arange(n) / sr
    pop = band(local.standard_normal(n), sr, 80, 3000) * np.exp(-t / 0.025)
    motor = band(local.standard_normal(n), sr, 400, 7000) * np.clip(t / 0.03, 0, 1) * np.exp(-t / 0.55)
    tone = np.sin(2 * np.pi * np.cumsum(900 - 500 * np.minimum(t / 1.2, 1)) / sr) * np.exp(-t / 0.4) * 0.15
    x = 1.4 * pop + motor + tone
    x = reverb(x, sr, 1.0, 0.3, 150, 5000)[:n]
    write(name, fade_out(norm(x), sr, 0.4), sr)


def door_slide(name, opening):
    """Cabin sliding door on its rail: latch clack, roller rumble, end-stop thud."""
    sr = 44100
    n = int(1.4 * sr)
    t = np.arange(n) / sr
    x = np.zeros(n)
    def clack(at, f, dec, amp):
        i0 = int(at * sr)
        kk = np.arange(n - i0)
        x[i0:] += amp * (band(rng.standard_normal(len(kk)), sr, 400, 5000) * np.exp(-kk / sr / 0.01)
                         + 0.6 * np.sin(2 * np.pi * f * kk / sr) * np.exp(-kk / sr / dec))
    clack(0.02, 900 if opening else 700, 0.03, 1.0)
    roll = band(rng.standard_normal(n), sr, 60, 900) * ((t > 0.2) & (t < 0.95)) * (0.6 + 0.4 * np.sin(2 * np.pi * 14 * t))
    x += 0.5 * roll
    clack(0.97, 140, 0.12, 1.3)
    write(name, fade_out(norm(x, 0.8), sr, 0.15), sr)


def switch_click():
    sr = 44100
    n = int(0.08 * sr)
    k = np.arange(n)
    x = band(rng.standard_normal(n), sr, 1500, 8000) * np.exp(-k / sr / 0.004) + 0.4 * np.sin(2 * np.pi * 2400 * k / sr) * np.exp(-k / sr / 0.01)
    write("cockpit_switch", norm(x, 0.6), sr)


def main():
    jobs = [mi8_rotor_loop, mi8_tailrotor_loop, mi8_turbine_loop, mi8_turbine_start, mi8_turbine_stop, mi8_cabin_loop,
            lambda: dshk_shot("dshk_shot_0", 0), lambda: dshk_shot("dshk_shot_1", 1), dshk_burst_loop,
            lambda: s5_rocket("s5_rocket_0", 0), lambda: s5_rocket("s5_rocket_1", 1),
            lambda: door_slide("mi8_door_open", True), lambda: door_slide("mi8_door_close", False), switch_click]
    for j in jobs:
        j()


if __name__ == "__main__":
    main()

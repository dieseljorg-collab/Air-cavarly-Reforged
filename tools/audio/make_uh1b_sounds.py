#!/usr/bin/env python3
"""Synthesises the UH-1B Huey's sounds from scratch (CC0, see audio/LICENSE.md).

Reuses the helpers in make_sounds.py. Writes audio/uh1b_*.ogg, m60_*.ogg, ffar_rocket_*.ogg.
    python3 tools/audio/make_uh1b_sounds.py
Loops are seamless: every tone and pulse train has a whole number of cycles per loop.
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from make_sounds import band, fade_out, norm, reverb, shaped_noise, soft_clip, write  # noqa: E402

rng = np.random.default_rng(1962)


def blade_slap(sr, k, amp, f0, crack_amt):
    """One pass of a wide two-blade Huey rotor: deep thump, the hollow 'whop', then the
    sharp blade-vortex crack that makes the Huey audible miles away."""
    thump = np.sin(2 * np.pi * f0 * k / sr * (1 - 0.3 * np.minimum(k / sr / 0.05, 1))) * np.exp(-k / sr / 0.045)
    whop = band(rng.standard_normal(len(k)), sr, 70, 500) * np.exp(-k / sr / 0.028)
    crack = band(rng.standard_normal(len(k)), sr, 500, 3500) * np.exp(-k / sr / 0.005)
    return amp * (thump + 0.7 * whop + crack_amt * crack)


def uh1b_rotor_loop():
    """Two-blade main rotor at 324 rpm = 10.8 Hz blade passage. 2 s loop with 22 passages
    (11 Hz): play at pitch_scale = rpm% * 10.8/11. Alternate blades differ slightly, which gives
    the lopsided 'whop-WHOP' of a teetering rotor."""
    sr = 22050
    n = sr * 2
    slaps = 22
    period = n // slaps
    x = np.zeros(n)
    k = np.arange(period * 3)
    for i in range(slaps):
        amp = (1.0 if i % 2 == 0 else 0.86) * (1 + 0.05 * rng.standard_normal())
        x_s = blade_slap(sr, k, amp, 52 if i % 2 == 0 else 49, 0.55)
        np.add.at(x, (i * period + k) % n, x_s)
    rumble = shaped_noise(n, sr, 18, 180, tilt=-4)
    swish = shaped_noise(n, sr, 300, 2500, tilt=-4) * (0.5 + 0.5 * np.cos(np.pi * slaps * np.arange(n) / n) ** 2)
    x = norm(x) + 0.35 * rumble + 0.12 * swish
    write("uh1b_rotor_loop", norm(soft_clip(norm(x), 1.6)), sr)


def uh1b_rotor_slap_loop():
    """Same rotor in a descent or hard turn: heavy blade slap, louder cracks. 2 s loop."""
    sr = 22050
    n = sr * 2
    slaps = 22
    period = n // slaps
    x = np.zeros(n)
    k = np.arange(period * 3)
    for i in range(slaps):
        amp = (1.0 if i % 2 == 0 else 0.9) * (1 + 0.05 * rng.standard_normal())
        np.add.at(x, (i * period + k) % n, blade_slap(sr, k, amp, 55, 1.4))
    x = norm(x) + 0.3 * shaped_noise(n, sr, 18, 180, tilt=-4)
    write("uh1b_rotor_slap_loop", norm(soft_clip(norm(x), 2.2)), sr)


def uh1b_tailrotor_loop():
    """Two-blade tail rotor at about 1650 rpm: 55 Hz buzz with a light rasp. 1 s loop."""
    sr = 22050
    n = sr
    t = np.arange(n) / sr
    x = np.zeros(n)
    for h, a in ((55, 1.0), (110, 0.6), (165, 0.3), (220, 0.18), (275, 0.1)):
        x += a * np.sin(2 * np.pi * h * t + rng.uniform(0, 6.28))
    rasp = shaped_noise(n, sr, 350, 2500) * (0.5 + 0.5 * np.sin(2 * np.pi * 55 * t) ** 10)
    write("uh1b_tailrotor_loop", norm(0.8 * norm(x) + 0.3 * rasp, 0.7), sr)


def smooth_noise(n, sr, hi, seed):
    """Periodic slow random signal, roughly -1..1, band-limited below hi Hz."""
    local = np.random.default_rng(seed)
    spec = np.fft.rfft(local.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / sr)
    spec[f > hi] = 0
    spec[0] = 0
    out = np.fft.irfft(spec, n)
    return out / (np.max(np.abs(out)) + 1e-9)


def t53_engine(n1, sr, seed=0, rotor_rate=None):
    """Lycoming T53 model driven by an N1 curve (fraction of 25,150 rpm, per sample).

    Layers, all locked to the gas-generator shaft (419 Hz at 100 %):
      - compressor blade-pass tones (7, 11, 13, 23 blades) with shaft-order sidebands, which
        give the gritty, buzz-saw edge instead of a clean sine;
      - each tone breathes: amplitude and a narrow band of noise around it wander with airflow;
      - a lower 3rd-order howl (about 1.26 kHz) that carries the classic Huey whistle;
      - burner rumble and exhaust roar with turbulence, chopped by the rotor wash;
      - output-shaft gear mesh with rotor sidebands, and intake hiss.
    Periodic when n1 is constant and len is a whole number of 0.5 s blocks."""
    n = len(n1)
    t = np.arange(n) / sr
    drift = 0.0022 * smooth_noise(n, sr, 0.6, 30 + seed) + 0.0008 * smooth_noise(n, sr, 4.0, 31 + seed)
    fs = 419.0 * n1 * (1 + drift)
    ph = 2 * np.pi * np.cumsum(fs) / sr
    load = np.clip(n1, 0, 1)
    x = np.zeros(n)
    tones = ((3, 0.55, 0.05), (7, 0.42, 0.25), (11, 0.32, 0.35), (13, 0.30, 0.4), (23, 0.12, 0.5), (1, 0.06, 0.0), (2, 0.05, 0.0))
    for i, (k, a, sb) in enumerate(tones):
        breath = 0.7 + 0.3 * smooth_noise(n, sr, 6.0, 40 + i + seed)
        narrow = smooth_noise(n, sr, 90.0 + 10 * k, 60 + i + seed)
        carrier = np.sin(k * ph + i)
        tone = carrier * breath + 0.35 * narrow * np.sin(k * ph + 1.3 * i)
        if sb:
            tone += sb * (np.sin((k - 1) * ph + 0.7 * i) + np.sin((k + 1) * ph + 2.1 * i)) * 0.5
        # high orders fade in later in the spool-up
        x += a * tone * np.clip((load - 0.08 * k / 13) / 0.5, 0, 1)
    x /= np.max(np.abs(x)) + 1e-9
    rate = rotor_rate if rotor_rate is not None else np.full(n, 11.0)
    rph = 2 * np.pi * np.cumsum(rate) / sr
    chop = 1 - 0.18 * (0.5 + 0.5 * np.cos(rph)) ** 3
    turb = 0.75 + 0.25 * smooth_noise(n, sr, 9.0, 80 + seed)
    rumble = shaped_noise(n, sr, 25, 260, tilt=-3) * (0.8 + 0.2 * smooth_noise(n, sr, 3.0, 81 + seed))
    roar = shaped_noise(n, sr, 90, 3200, tilt=-3.5) * turb * chop
    hiss = shaped_noise(n, sr, 4500, 11000) * turb
    gear = (np.sin(2 * np.pi * np.cumsum(540 * n1) / sr) + 0.4 * np.sin(2 * np.pi * np.cumsum(1080 * n1) / sr)
            + 0.25 * np.sin(2 * np.pi * np.cumsum(540 * n1) / sr + rph) + 0.25 * np.sin(2 * np.pi * np.cumsum(540 * n1) / sr - rph))
    out = (0.42 * x * load ** 1.5 * chop + 0.38 * rumble * load ** 2 + 0.55 * roar * load ** 2.2
           + 0.06 * hiss * load ** 2 + 0.09 * gear * load ** 2)
    return out


def uh1b_turbine_loop():
    """T53 at flight idle-to-cruise power, 2 s seamless loop (play at pitch_scale = N1%)."""
    sr = 44100
    n = sr * 2
    x = t53_engine(np.ones(n), sr)
    write("uh1b_turbine_loop", norm(soft_clip(norm(x), 1.2), 0.85), sr)


def spool(sr, seconds, f_from, f_to, curve):
    t = np.arange(int(seconds * sr)) / sr
    f = f_from + (f_to - f_from) * curve(t / seconds)
    ph = 2 * np.pi * np.cumsum(f) / sr
    return t, f, ph


def uh1b_startup():
    """Starter-generator whine, igniter ticks, light-off whoomp, then the T53 spools up and the
    rotor starts turning: slow 'whop... whop' that speeds up to flight rpm. About 16 s."""
    sr = 44100
    T = 16.0
    t = np.arange(int(T * sr)) / sr
    n = len(t)
    n1 = 0.22 * np.clip(t / 2.5, 0, 1) + 0.78 * np.clip((t - 3.0) / 11.0, 0, 1) ** 0.8
    n1 = np.maximum(n1, 1e-3)
    rate = 10.8 * np.clip((t - 4.0) / 11.0, 0, 1) ** 1.3
    eng = t53_engine(n1, sr, seed=5, rotor_rate=np.maximum(rate, 0.01))
    starter = np.sin(2 * np.pi * np.cumsum(600 + 900 * np.minimum(t / 4, 1)) / sr)
    starter = (starter + 0.3 * np.sign(starter)) * np.where(t < 6, 1, np.exp(-(t - 6) / 0.8)) * 0.2
    ticks = np.zeros(n)
    kk = np.arange(int(0.012 * sr))
    for i in range(int(1.5 * 4), int(6 * 4)):
        i0 = int(i / 4 * sr)
        ticks[i0:i0 + len(kk)] += band(rng.standard_normal(len(kk)), sr, 2000, 9000) * np.exp(-kk / sr / 0.002)
    lo = int(3.2 * sr)
    k = np.arange(int(0.6 * sr))
    whoomp = np.zeros(n)
    whoomp[lo:lo + len(k)] = band(rng.standard_normal(len(k)), sr, 40, 500) * np.exp(-k / sr / 0.15)
    phase = np.cumsum(rate) / sr
    rotor = np.zeros(n)
    k = np.arange(int(0.25 * sr))
    last = 0
    for i in range(n):
        if int(phase[i]) > last:
            last = int(phase[i])
            amp = min(1.0, 0.25 + rate[i] / 10.8)
            seg = blade_slap(sr, k, amp, 50, 0.3 * rate[i] / 10.8)
            m = min(len(k), n - i)
            rotor[i:i + m] += seg[:m]
    x = 0.55 * norm(eng) + starter + 0.25 * ticks + 0.8 * whoomp + 0.8 * norm(rotor)
    write("uh1b_startup", fade_out(norm(x, 0.85), sr, 0.3), sr)


def uh1b_shutdown():
    """Engine cut: the T53 winds down over 10 s, rotor slaps slow down over 12 s."""
    sr = 44100
    T = 12.0
    t = np.arange(int(T * sr)) / sr
    n = len(t)
    n1 = np.maximum((1 - np.clip(t / 9.5, 0, 1)) ** 1.6, 1e-3)
    rate = 10.8 * np.exp(-t / 4.5)
    eng = t53_engine(n1, sr, seed=9, rotor_rate=rate) * np.exp(-t / 6)
    phase = np.cumsum(rate) / sr
    rotor = np.zeros(n)
    k = np.arange(int(0.25 * sr))
    last = 0
    for i in range(n):
        if int(phase[i]) > last:
            last = int(phase[i])
            seg = blade_slap(sr, k, rate[i] / 10.8 + 0.1, 50, 0.4 * rate[i] / 10.8)
            m = min(len(k), n - i)
            rotor[i:i + m] += seg[:m]
    x = 0.6 * norm(eng) + 0.8 * norm(rotor)
    write("uh1b_shutdown", fade_out(norm(x, 0.8), sr, 1.0), sr)


def uh1b_cabin_loop():
    """Open-door cabin: rotor thump through the airframe, wind blast past the doors,
    transmission whine overhead. 2 s loop."""
    sr = 22050
    n = sr * 2
    t = np.arange(n) / sr
    thr = np.zeros(n)
    period = n // 22
    k = np.arange(period * 3)
    for i in range(22):
        np.add.at(thr, (i * period + k) % n, np.sin(2 * np.pi * 42 * k / sr) * np.exp(-k / sr / 0.06))
    gear = 0.45 * np.sin(2 * np.pi * 540 * t) + 0.2 * np.sin(2 * np.pi * 1080 * t)
    wind = shaped_noise(n, sr, 80, 3000, tilt=-2) * (0.8 + 0.2 * np.sin(2 * np.pi * 1.5 * t))
    x = 0.9 * norm(thr) + 0.2 * gear + 0.55 * wind
    write("uh1b_cabin_loop", norm(x, 0.75), sr)


def m60_shot(name, seed_off):
    """7.62 mm M60D: sharp crack, punchy blast, bolt clatter, outdoor tail. Lighter than the .50."""
    sr = 44100
    local = np.random.default_rng(600 + seed_off)
    n = int(1.1 * sr)
    k = np.arange(n)
    crack = band(local.standard_normal(n), sr, 1200, 11000) * np.exp(-k / sr / 0.004)
    blast = band(local.standard_normal(n), sr, 60, 1500) * np.exp(-k / sr / 0.05)
    thump = np.sin(2 * np.pi * 120 * k / sr * (1 - 0.3 * np.minimum(k / sr / 0.04, 1))) * np.exp(-k / sr / 0.03)
    clatter = np.zeros(n)
    kk = np.arange(int(0.03 * sr))
    i0 = int(0.035 * sr)
    clatter[i0:i0 + len(kk)] = sum(np.sin(2 * np.pi * f * kk / sr) for f in (2300, 3400, 5100)) * np.exp(-kk / sr / 0.008)
    x = soft_clip(norm(1.3 * crack + 1.2 * blast + 0.8 * thump), 3.0) + 0.12 * clatter
    x = reverb(x, sr, 1.0, 0.4, 150, 4000)[:n]
    write(name, fade_out(norm(x), sr, 0.25), sr)


def m60_burst_loop():
    """M60 at about 550 rpm: 9 shots in a 1 s loop, slightly uneven like an open-bolt gun."""
    sr = 44100
    n = sr
    x = np.zeros(n)
    k = np.arange(int(0.3 * sr))
    offs = [0, 0.112, 0.221, 0.335, 0.444, 0.556, 0.667, 0.779, 0.889]
    for i, o in enumerate(offs):
        local = np.random.default_rng(950 + i)
        crack = band(local.standard_normal(len(k)), sr, 1200, 11000) * np.exp(-k / sr / 0.004)
        blast = band(local.standard_normal(len(k)), sr, 60, 1500) * np.exp(-k / sr / 0.045)
        thump = np.sin(2 * np.pi * 120 * k / sr) * np.exp(-k / sr / 0.03)
        shot = soft_clip(norm(1.2 * crack + blast + 0.7 * thump), 2.5) * (1 + 0.08 * local.standard_normal())
        np.add.at(x, (int(o * n) + k) % n, shot)
    x += 0.2 * shaped_noise(n, sr, 80, 1200, tilt=-3)
    write("m60_burst_loop", norm(soft_clip(norm(x), 1.5)), sr)


def ffar_rocket(name, seed_off):
    """2.75 in FFAR leaving an XM-3 tube: ignition crack, hard motor hiss, fading whoosh."""
    sr = 44100
    local = np.random.default_rng(720 + seed_off)
    n = int(2.0 * sr)
    t = np.arange(n) / sr
    pop = band(local.standard_normal(n), sr, 100, 5000) * np.exp(-t / 0.018)
    motor = band(local.standard_normal(n), sr, 500, 8000) * np.clip(t / 0.02, 0, 1) * np.exp(-t / 0.45)
    tone = np.sin(2 * np.pi * np.cumsum(1100 - 600 * np.minimum(t / 1.0, 1)) / sr) * np.exp(-t / 0.35) * 0.12
    x = 1.5 * pop + motor + tone
    x = reverb(x, sr, 1.0, 0.3, 150, 5000)[:n]
    write(name, fade_out(norm(x), sr, 0.4), sr)


def door_slide(name, opening):
    """Huey cabin door on its rails: latch, rollers, end-stop bang."""
    sr = 44100
    n = int(1.3 * sr)
    t = np.arange(n) / sr
    x = np.zeros(n)

    def clack(at, f, dec, amp):
        i0 = int(at * sr)
        kk = np.arange(n - i0)
        x[i0:] += amp * (band(rng.standard_normal(len(kk)), sr, 400, 5000) * np.exp(-kk / sr / 0.01)
                         + 0.6 * np.sin(2 * np.pi * f * kk / sr) * np.exp(-kk / sr / dec))
    clack(0.02, 1000 if opening else 760, 0.03, 1.0)
    roll = band(rng.standard_normal(n), sr, 80, 1200) * ((t > 0.15) & (t < 0.85)) * (0.6 + 0.4 * np.sin(2 * np.pi * 18 * t))
    x += 0.45 * roll
    clack(0.88, 170, 0.1, 1.3)
    write(name, fade_out(norm(x, 0.8), sr, 0.15), sr)


def pilot_door(name, opening):
    """Hinged cockpit door: handle click, hinge creak, latch thunk."""
    sr = 44100
    n = int(0.9 * sr)
    t = np.arange(n) / sr
    x = band(rng.standard_normal(n), sr, 1500, 7000) * np.exp(-t / 0.004) * 0.8
    creak = np.sin(2 * np.pi * np.cumsum(420 + 80 * np.sin(2 * np.pi * 3 * t)) / sr) * ((t > 0.1) & (t < 0.6)) * 0.15
    i0 = int((0.65 if opening else 0.55) * sr)
    kk = np.arange(n - i0)
    thunk = np.zeros(n)
    thunk[i0:] = band(rng.standard_normal(len(kk)), sr, 80, 1200) * np.exp(-kk / sr / 0.03)
    write(name, fade_out(norm(x + creak + thunk, 0.8), sr, 0.1), sr)


def main():
    jobs = [uh1b_rotor_loop, uh1b_rotor_slap_loop, uh1b_tailrotor_loop, uh1b_turbine_loop, uh1b_startup, uh1b_shutdown,
            uh1b_cabin_loop, lambda: m60_shot("m60_shot_0", 0), lambda: m60_shot("m60_shot_1", 1), m60_burst_loop,
            lambda: ffar_rocket("ffar_rocket_0", 0), lambda: ffar_rocket("ffar_rocket_1", 1),
            lambda: door_slide("uh1b_door_open", True), lambda: door_slide("uh1b_door_close", False),
            lambda: pilot_door("uh1b_pilotdoor_open", True), lambda: pilot_door("uh1b_pilotdoor_close", False)]
    for j in jobs:
        j()


if __name__ == "__main__":
    main()

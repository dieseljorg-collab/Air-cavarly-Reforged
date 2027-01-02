"""Sounds of parachutes, made here: the cloth of the canopy cracking open, a man coming down on the ground, and a jet's brake
parachute: the door, the line running out, the big canopy filling, and its flapping behind the tail.
    python tools/ejection/sounds.py      (needs numpy and ffmpeg)"""
import subprocess

import numpy as np

R = 44100
rng = np.random.default_rng(7)


def band(x, lo, hi):
    f = np.fft.rfftfreq(len(x), 1 / R)
    k = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * k, len(x))


def save(name, x):
    x = (x / np.abs(x).max() * .89 * 32767).astype("<i2")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(R), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", f"audio/{name}.ogg"], input=x.tobytes(), check=True)


def chute():
    t = np.arange(int(R * 2.6)) / R
    n = lambda: rng.standard_normal(len(t))                                       # noqa: E731
    # the lines run out with a rising hiss, the cloth flutters, then one deep crack and the air rushing round it
    hiss = band(n(), 1400, 7000) * np.clip(t / .35, 0, 1) ** 2 * (t < .36) * .5
    rate = 2 * np.pi * np.cumsum(17 + 16 * np.clip(t / .5, 0, 1)) / R
    flap = band(n(), 250, 2600) * np.clip(np.sin(rate), 0, 1) ** 3 * np.exp(-((t - .42) / .22) ** 2) * 1.5
    d = np.clip(t - .55, 0, None)
    on = t >= .55
    crack = band(n(), 300, 5200) * on * np.exp(-d / .035) * 2.4
    boom = np.sin(2 * np.pi * (46 * d + 2.6 * (1 - np.exp(-d / .04)))) * on * np.exp(-d / .16) * 1.5 + band(n(), 40, 260) * on * np.exp(-d / .20) * 3.0
    shiver = band(n(), 200, 1900) * on * (1 + .7 * np.sin(2 * np.pi * 9.5 * d)) * np.exp(-d / .55) * .55
    x = hiss + flap + crack + boom + shiver
    save("chute_open", x * np.clip((2.6 - t) / .4, 0, 1))


def landing():
    t = np.arange(int(R * 1.3)) / R
    n = lambda: rng.standard_normal(len(t))                                       # noqa: E731
    x = np.zeros(len(t))
    # boots, hip, shoulder, and the kit that follows
    for at, loud, low, length in ((0, 1.0, 62, .060), (.05, .55, 75, .05), (.27, .85, 52, .085), (.50, .5, 58, .08), (.74, .22, 80, .05)):
        d = np.clip(t - at, 0, None)
        on = t >= at
        x += loud * on * (np.sin(2 * np.pi * low * d) * np.exp(-d / length) + 2.2 * band(n(), 60, 700) * np.exp(-d / (length * .8)) + .35 * band(n(), 900, 4200) * np.exp(-d / .03))
    rustle = band(n(), 700, 5200) * (np.exp(-((t - .2) / .16) ** 2) + .7 * np.exp(-((t - .58) / .18) ** 2)) * .30
    save("body_land", x + rustle)



def drag_chute():
    t = np.arange(int(R * 3.6)) / R
    n = lambda: rng.standard_normal(len(t))                                       # noqa: E731
    clunk = sum(k * np.sin(2 * np.pi * f * t) * np.exp(-t / d) for k, f, d in ((1, 142, .03), (.6, 410, .018), (.35, 1130, .009))) + band(n(), 500, 5000) * np.exp(-t / .012) * 1.3
    run = band(n(), 900, 5200) * np.clip(t / .5, 0, 1) ** 1.5 * (t < .72) * .38                                # the line
    at = .95                                     # it fills: a soft thump you feel in the frame
    d = np.clip(t - at, 0, None)
    on = t >= at
    thump = np.sin(2 * np.pi * (31 * d + 1.9 * (1 - np.exp(-d / .06)))) * on * np.exp(-d / .24) * 2.0 + band(n(), 30, 190) * on * np.exp(-d / .26) * 3.4
    crack = band(n(), 260, 3200) * on * np.exp(-d / .05) * 1.5
    beat = np.clip(np.sin(2 * np.pi * np.cumsum(11 - 2.2 * np.clip(d, 0, 2)) / R), 0, 1) ** 2
    flap = band(n(), 120, 1500) * on * (.25 + beat) * np.exp(-d / 1.0) * .8
    save("drag_chute", (clunk * .8 + run + thump + crack + flap) * np.clip((3.6 - t) / .7, 0, 1))


chute()
landing()
drag_chute()

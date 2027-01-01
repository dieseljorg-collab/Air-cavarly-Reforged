"""Two sounds of the ejection, made here: the cloth of the canopy cracking open, and a man coming down on the ground.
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


chute()
landing()

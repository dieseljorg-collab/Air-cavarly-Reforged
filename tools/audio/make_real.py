#!/usr/bin/env python3
"""The guns, rockets, explosions, hits, doors and wind, out of real recordings (recordings/, listed in CUTS).

The recordings are old film and tape: honest shots and blasts, but nothing much above 7 kHz and little below 100 Hz.
Each sound is therefore the recording, plus the two ends the tape lost: the pressure wave's deep push, computed from
the size of the charge (bang() in make_machines.py), and the sharp edge of the crack. A gun that fires bursts repeats
its real shot at the weapon's own rate of fire. CC0 like the recordings (audio/LICENSE.md).

    python3 tools/audio/make_real.py                     # every sound
    python3 tools/audio/make_real.py rifle blast         # only names starting with these
    python3 tools/audio/make_real.py --cut <folder>      # cuts recordings/*.ogg again out of the archive.org FLACs
"""
import glob
import os
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_machines import REC, SR, bang, filt, looped, noise, place, recording, rms, tail_off  # noqa: E402
from make_sounds import write  # noqa: E402

# cut: (start of the recording's name, second it begins, seconds, begins with a bang). The items on archive.org are in audio/LICENSE.md
CUTS = {
    "rifle_a": ("G35-17", 2.32, 1.5, True), "rifle_b": ("G35-17", 8.15, 1.4, True), "rifle_c": ("G35-17", 6.20, 1.5, True),
    "rifle_open_a": ("GUNRif_Rifle_shots_with_good", 8.68, 3.2, True),
    "rifle_field_a": ("R12-09", 0.28, 2.0, True), "rifle_field_b": ("R12-09", 17.66, 2.0, True),
    "fifty_a": ("GUNAuto_50_cal_Browning", 2.10, 0.85, True), "fifty_b": ("R12-10", 7.50, 0.85, True),
    "gun37_a": ("GUNArtl_squad", 3.38, 2.6, True), "gun37_b": ("G33-02", 3.61, 2.4, True), "gun37_c": ("G33-02", 16.4, 2.4, True),
    "gun75_a": ("R12-37", 13.68, 3.6, True), "gun75_b": ("R12-37", 9.62, 3.2, True),
    "gun155": ("R12-36", 8.25, 3.6, True), "gun_big": ("R12-38", 5.47, 3.9, True),
    "gun_away_a": ("G33-20", 10.22, 3.3, True), "gun_away_b": ("G33-20", 4.28, 5.6, True),
    "blast_a": ("R30-06", 3.15, 5.0, True), "blast_b": ("R30-06", 9.75, 5.0, True), "blast_c": ("EXPLReal_Single_heavy_explosions_1", 0.03, 5.0, True),
    "blast_away_a": ("G33-32", 25.69, 5.7, True), "blast_away_b": ("G33-32", 15.4, 5.5, True),
    "grenade_a": ("G33-03", 7.90, 2.6, True), "grenade_b": ("EXPLReal_Grenade", 0.03, 3.5, True),
    "bazooka_a": ("GUNArtl_Bazooka_shooting", 1.34, 2.6, True), "bazooka_b": ("GUNArtl_Bazooka_shooting", 6.18, 2.6, True),
    "rocket": ("AERORckt_Small", 0.03, 1.78, True), "flare_gun": ("GUNMisc-FLARE_Flare_gun_fires", 0.07, 0.9, True),
    "passing_a": ("BLLTImpt_Bullets_flying", 8.54, 0.8, True),
    "metal_a": ("BLLTImpt_Shooting_gallery_hitting", 2.82, 0.8, True), "metal_b": ("BLLTImpt_Shooting_gallery_hitting", 1.60, 0.8, True), "metal_c": ("BLLTImpt_Shooting_gallery_hitting", 25.67, 0.8, True),
    "slide_door": ("R19-29", 0.42, 4.2, False), "car_door_a": ("G31-14", 3.28, 0.9, True), "car_door_b": ("G31-14", 7.13, 0.9, True),
    "wind": ("WIND_Jim", 8.0, 12.0, False),
}


def cut(folder):
    for name, (start, at, seconds, hit) in CUTS.items():
        src = sorted(glob.glob(os.path.join(folder, glob.escape(start) + "*.flac")))[0]
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", src, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
        x = np.frombuffer(raw, "<f4").astype(float)
        a = int(at * SR)
        if hit:                                     # to the very edge of the bang, however roughly `at` was read off
            near = np.abs(x[max(a - SR // 5, 0): a + SR // 3])
            a = max(a - SR // 5, 0) + int(np.argmax(near > 0.35 * near.max()))
            a = max(a - int(0.004 * SR), 0)
        x = x[a: a + int(seconds * SR)]
        x = x / np.max(np.abs(x)) * 0.9
        x[-int(0.05 * SR):] *= np.linspace(1, 0, int(0.05 * SR))
        dst = os.path.join(REC, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", dst], input=x.astype("<f4").tobytes(), check=True)


# --- helpers ------------------------------------------------------------------------------------------------------
def take(name, seconds, pitch=1.0, fade=0.45):
    """A cut at another pitch (a bigger or smaller gun), `seconds` long, its hiss faded out with its echo. Peak 1."""
    x = recording(name)
    n = int(seconds * SR)
    x = np.interp(np.arange(n) * pitch, np.arange(len(x)), x, right=0.0)
    n0 = min(n, int(len(recording(name)) / pitch))
    x[:n0] = tail_off(x[:n0], n0 / SR * fade)
    k = min(int(0.002 * SR), n)
    x[:k] *= np.linspace(0, 1, k)
    return x / np.max(np.abs(x))


def punch(x, seconds, tail):
    """Film and tape squashed every bang to one level. Out of the squeeze again: the shot itself at full strength, over in
    about `seconds`, and what comes back from the land at `tail` of it."""
    at = int(np.argmax(np.abs(x) > 0.4 * np.max(np.abs(x))))
    t = np.maximum(np.arange(len(x)) - at, 0) / SR
    return x * (tail + (1 - tail) * np.exp(-t / seconds))


def edge(x, seed, amount, ms=6.0):
    """The top of the crack, which the tape did not hold: it starts with the bang and is over in a few milliseconds."""
    r = np.random.default_rng(seed)
    n = len(x)
    at = int(np.argmax(np.abs(x) > 0.4 * np.max(np.abs(x))))
    t = np.arange(n - at) / SR
    y = x.copy()
    y[at:] += amount * filt(r.standard_normal(1 << 18), 4500, 14000)[: n - at] * (np.exp(-t / (ms / 1000)) + 0.12 * np.exp(-t / (ms / 120)))
    return y


def push(x, seed, size, amount):
    """The pressure wave under the bang, for a charge of `size` (1 = a 120 mm gun)."""
    b = bang(seed, size, len(x) / SR, 0.6, 0.6)
    f = np.fft.rfftfreq(len(b), 1 / SR)
    b = np.fft.irfft(np.fft.rfft(b) * (f / 40.0) ** 2 / (1 + (f / 40.0) ** 2) / (1 + (f / 160.0) ** 4), len(b))
    b = b / np.max(np.abs(b))
    at = int(np.argmax(np.abs(x) > 0.4 * np.max(np.abs(x))))
    y = x.copy()
    y[at:] += 0.65 * amount * b[: len(x) - at]
    return y


def loud(x, target, peak=0.95):
    """As loud as wanted: the loudest tenth of a second at `target` dB (of what a phone's speaker can play, 140 Hz and up),
    its peaks rounded off, not cut."""
    w = int(0.1 * SR)
    for _ in range(4):
        y = filt(np.concatenate([x, np.zeros(SR // 4)]), 140, 16000)
        m = np.sqrt(np.max(np.convolve(y ** 2, np.ones(w) / w, "valid")))
        x = x * 10 ** (target / 20) / m
        x = np.where(np.abs(x) > 0.6, np.sign(x) * (0.6 + (peak - 0.6) * np.tanh((np.abs(x) - 0.6) / (peak - 0.6))), x)
    return x


# --- shots, rockets, blasts: name -> (cut, pitch, seconds, sharp edge, (charge size, deep push), loudness) ------------------
SHOTS = {
    "rifle_0": ("rifle_a", 1.0, 1.4, 0.35, (0.03, 0.15), -11), "rifle_1": ("rifle_b", 1.04, 1.3, 0.35, (0.03, 0.15), -11), "rifle_2": ("rifle_c", 0.97, 1.4, 0.35, (0.03, 0.15), -11),
    "mg_shot": ("rifle_field_a", 0.95, 1.5, 0.4, (0.04, 0.25), -11), "sniper_shot": ("rifle_open_a", 0.92, 3.0, 0.4, (0.05, 0.3), -11),
    "m60_shot_0": ("rifle_field_a", 0.93, 1.4, 0.4, (0.04, 0.3), -11), "m60_shot_1": ("rifle_field_b", 0.93, 1.4, 0.4, (0.04, 0.3), -11),
    "heavy_mg_0": ("fifty_a", 1.0, 0.85, 0.35, (0.08, 0.5), -9), "heavy_mg_1": ("fifty_b", 1.0, 0.85, 0.35, (0.08, 0.5), -9),
    "dshk_shot_0": ("fifty_a", 0.94, 0.9, 0.35, (0.09, 0.55), -9), "dshk_shot_1": ("fifty_b", 0.94, 0.9, 0.35, (0.09, 0.55), -9),
    "autocannon_0": ("gun37_a", 1.3, 1.8, 0.35, (0.18, 0.6), -9), "autocannon_1": ("gun37_b", 1.3, 1.7, 0.35, (0.18, 0.6), -9), "autocannon_2": ("gun37_c", 1.3, 1.7, 0.35, (0.18, 0.6), -9),
    "cannon_tank_0": ("gun75_a", 0.86, 3.9, 0.3, (1.0, 0.8), -8), "cannon_tank_1": ("gun75_b", 0.84, 3.6, 0.3, (1.1, 0.8), -8),
    "howitzer_0": ("gun155", 1.0, 3.5, 0.2, (1.5, 0.8), -8), "howitzer_1": ("gun_big", 1.0, 3.8, 0.2, (1.6, 0.8), -8),
    "cannon_far_0": ("gun_away_a", 0.92, 3.5, 0.0, None, -8), "cannon_far_1": ("gun_away_b", 0.95, 5.2, 0.0, None, -8),
    "blast_0": ("blast_a", 0.95, 5.0, 0.3, (2.2, 0.8), -7), "blast_1": ("blast_b", 0.9, 5.4, 0.3, (2.8, 0.8), -7), "blast_2": ("blast_c", 1.0, 4.9, 0.3, (2.0, 0.7), -7),
    "blast_far_0": ("blast_away_a", 0.95, 6.0, 0.0, None, -7), "blast_far_1": ("blast_away_b", 0.88, 6.2, 0.0, None, -7),
    "explosion_0": ("grenade_a", 1.0, 2.5, 0.4, (0.5, 0.6), -9), "explosion_1": ("grenade_b", 0.92, 3.7, 0.35, (0.8, 0.6), -8),
    "bullet_crack": ("passing_a", 1.15, 0.6, 0.6, None, -22),
}


PUNCH = {"rifle": (0.035, 0.2), "mg_": (0.04, 0.2), "sniper": (0.045, 0.22), "m60": (0.04, 0.2), "heavy": (0.05, 0.22), "dshk": (0.05, 0.22), "autocannon": (0.06, 0.2),
         "cannon_tank": (0.16, 0.22), "howitzer": (0.2, 0.25), "cannon_far": (0.6, 0.35), "blast_far": (0.9, 0.35), "blast": (0.3, 0.28), "explosion": (0.12, 0.2), "bullet": (0.012, 0.12)}


def shot(name):
    src, pitch, seconds, sharp, deep, db = SHOTS[name]
    seed = 900 + list(SHOTS).index(name)
    x = punch(take(src, seconds, pitch), *next(v for k, v in PUNCH.items() if name.startswith(k)))
    if deep:
        x = push(x, seed, *deep)
    if sharp:
        x = edge(x, seed, sharp, 3.0 if name == "bullet_crack" else 6.0)
    return loud(x, db)


# name -> (motor cut, its pitch, launch cut, pitch, seconds, launch level, seconds the motor lasts as it flies off, loudness)
ROCKETS = {
    "rpg_launch": ("rocket", 0.95, "bazooka_a", 1.0, 2.6, 1.0, 0.9, -10),
    "ffar_rocket_0": ("rocket", 1.0, "bazooka_b", 1.25, 2.4, 0.55, 1.1, -12), "ffar_rocket_1": ("rocket", 1.05, "bazooka_a", 1.3, 2.4, 0.55, 1.1, -12),
    "s5_rocket_0": ("rocket", 1.14, "bazooka_a", 1.45, 2.4, 0.5, 1.0, -13), "s5_rocket_1": ("rocket", 1.2, "bazooka_b", 1.5, 2.4, 0.5, 1.0, -13),
    "sneb_rocket_0": ("rocket", 1.08, "bazooka_b", 1.4, 2.4, 0.6, 1.0, -12), "sneb_rocket_1": ("rocket", 1.12, "bazooka_a", 1.35, 2.4, 0.6, 1.0, -12),
    "hot_launch": ("rocket", 0.8, "bazooka_a", 0.9, 5.0, 0.8, 2.6, -11),
}


def rocket(name):
    motor, mp, launch, lp, seconds, level, burn, db = ROCKETS[name]
    r = np.random.default_rng(940 + list(ROCKETS).index(name))
    n = int(seconds * SR)
    t = np.arange(n) / SR
    m = take(motor, seconds, mp, 0.5)
    # the motor burns on as it leaves: the recorded roar's own spectrum, dying away with distance
    body = recording(motor)[int(0.05 * SR): int(0.5 * SR)]
    spec = np.interp(np.fft.rfftfreq(n, 1 / SR), np.fft.rfftfreq(len(body), 1 / SR), np.convolve(np.abs(np.fft.rfft(body)), np.hanning(25) / 12.5, "same"))
    roar = np.fft.irfft(spec * np.exp(2j * np.pi * r.random(len(spec))), n)
    roar = roar / np.max(np.abs(roar)) * np.clip(t / 0.05, 0, 1) * np.exp(-t / burn) * np.clip((seconds - t) / (seconds * 0.4), 0, 1)
    hiss = filt(r.standard_normal(n), 3000, 12000) * np.exp(-t / (burn * 0.35)) * np.clip(t / 0.01, 0, 1)
    return loud(0.8 * m + 0.55 * roar + 0.07 * hiss + level * take(launch, seconds, lp), db)


# --- bursts: rounds a second, the shot, its pitch, seconds of it that count in the din, loop seconds, loudness of the loop --------
BURSTS = {
    "m60_burst_loop": (9.0, ["rifle_field_a", "rifle_field_b"], 0.93, 0.6, 2.0, 0.04, -12.0), "dshk_burst_loop": (10.0, ["fifty_a", "fifty_b"], 0.94, 0.6, 2.0, 0.09, -8.5),
    "m621_burst_loop": (12.5, ["gun37_a", "gun37_b", "gun37_c"], 1.45, 0.5, 2.0, 0.14, -8.0), "minigun_loop": (50.0, ["rifle_a", "rifle_b", "rifle_c"], 0.97, 0.3, 2.0, 0.03, -14.0),
    "gun_m61_loop": (100.0, ["gun37_a", "gun37_b", "fifty_a"], 1.7, 0.25, 2.0, 0.10, -13.0), "gun_gsh623_loop": (90.0, ["gun37_a", "gun37_c", "fifty_b"], 1.55, 0.25, 2.0, 0.13, -13.0),
    "gun_gsh302_loop": (45.0, ["gun37_b", "gun37_c"], 1.3, 0.3, 2.0, 0.2, -13.0), "gun_30mm_loop": (30.0, ["gun37_a", "gun37_b", "gun37_c"], 1.35, 0.35, 2.0, 0.17, -13.0),
    "gun_bk27_loop": (28.0, ["gun37_a", "gun37_c"], 1.38, 0.3, 2.0, 0.18, -13.0), "gun_gsh301_loop": (25.0, ["gun37_b", "gun37_a"], 1.28, 0.35, 2.0, 0.24, -13.0),
    "gun_gau8_loop": (65.0, ["gun37_a", "gun37_b", "gun37_c"], 1.3, 0.3, 2.0, 0.24, -13.0), "gun_m197_loop": (11.0, ["gun37_a", "gun37_b", "fifty_a"], 1.6, 0.45, 2.0, 0.12, -13.0),
    "a10_gun_loop": (65.0, ["gun37_a", "gun37_b", "gun37_c"], 1.3, 0.3, 2.0, 0.24, -7.0),
}


def burst(name):
    rate, cuts, pitch, keep, seconds, size, db = BURSTS[name]
    r = np.random.default_rng(960 + list(BURSTS).index(name))
    n = int(seconds * SR)
    count = int(round(rate * seconds))
    at = np.arange(count) * n / count + r.standard_normal(count) * SR * min(0.0012, 0.012 / rate)
    x = np.zeros(n)
    voices = {100.0: 6, 90.0: 6, 65.0: 7, 50.0: 6}.get(rate, len(cuts))
    for k in range(voices):      # every barrel sounds a little different
        g = punch(take(cuts[k % len(cuts)], keep, pitch * (1 + 0.015 * r.standard_normal()), 0.8), min(0.03, 0.3 / rate), 0.14)
        g = edge(push(g, 970 + k, size, 0.5), 980 + k, 0.35, min(5.0, 220 / rate))
        who = np.arange(count) % voices == k
        x += place(n, at[who], g, (1 + 0.08 * r.standard_normal(count))[who])
    if rate > 40:                                   # the motor and gears that turn the barrels
        x = x / np.std(x) + 0.12 * noise(n, 300, 2500, -2, r)
    return rms(np.tanh(x / np.std(x) * 0.7), db)


# --- everything else ----------------------------------------------------------------------------------------------
def hit(k):
    x = take("metal_" + "abc"[k], 0.55, [0.9, 0.78, 1.05][k], 0.6)
    return loud(edge(x, 990 + k, 0.4, 2.0), -17)


def flare(_k):
    x = take("flare_gun", 0.9, 1.0, 0.5)
    r = np.random.default_rng(995)
    t = np.arange(len(x)) / SR
    return loud(edge(x, 996, 0.3) + 0.05 * filt(r.standard_normal(len(x)), 2500, 11000) * np.clip(t / 0.04, 0, 1) * np.exp(-t / 0.35) * np.clip((0.9 - t) / 0.2, 0, 1), -15)


def gun_end(_k):
    """The last round's thunder coming back from the hills."""
    x = take("blast_away_a", 2.2, 1.25, 0.7)
    return loud(x, -12)


# name -> (cut, from second, seconds, pitch, loudness); an opening door starts with the latch, a closing one ends in the slam
DOORS = {
    "bh_door_open": ("slide_door", 0.0, 1.5, 1.0, -16), "bh_door_close": ("slide_door", 2.05, 1.6, 1.0, -15),
    "mi8_door_open": ("slide_door", 0.0, 1.7, 0.86, -14), "mi8_door_close": ("slide_door", 1.95, 1.8, 0.86, -14),
    "uh1b_door_open": ("slide_door", 0.0, 1.4, 1.14, -16), "uh1b_door_close": ("slide_door", 2.15, 1.4, 1.14, -15),
    "gazelle_door_open": ("car_door_a", 0.0, 0.7, 1.25, -23), "gazelle_door_close": ("car_door_b", 0.0, 0.7, 1.2, -20),
    "uh1b_pilotdoor_open": ("car_door_a", 0.0, 0.8, 1.05, -20), "uh1b_pilotdoor_close": ("car_door_b", 0.0, 0.8, 1.0, -16),
}


def door(name):
    src, start, seconds, pitch, db = DOORS[name]
    x = recording(src)[int(start * SR):]
    n = int(seconds * SR)
    x = np.interp(np.arange(n) * pitch, np.arange(len(x)), x, right=0.0)
    n0 = min(n, int((len(recording(src)) - start * SR) / pitch))
    k = int(0.01 * SR)
    x[:k] *= np.linspace(0, 1, k)
    x[:n0] = tail_off(x[:n0], 0.25)
    return loud(x, db, 0.9)


def wind(_k):
    n = 8 * SR
    r = np.random.default_rng(999)
    x = looped("wind", n) + 0.25 * noise(n, 2000, 9000, -4, r) * np.clip(1 + 0.3 * slow_gust(n, r), 0.3, 2)
    return rms(x, -16.0)


def slow_gust(n, r):
    return np.sum([np.sin(2 * np.pi * (k * np.arange(n) / n + r.random())) / k ** 0.5 for k in range(1, 7)], 0) / 1.6


JOBS = {k: (shot, k) for k in SHOTS} | {k: (rocket, k) for k in ROCKETS} | {k: (burst, k) for k in BURSTS} | {k: (door, k) for k in DOORS}
JOBS |= {"hit_metal_%d" % k: (hit, k) for k in range(3)} | {"flare_pop": (flare, 0), "a10_gun_end": (gun_end, 0), "wind_loop": (wind, 0)}


def run(name):
    make, arg = JOBS[name]
    write(name, make(arg), SR, 3, real=True)


if __name__ == "__main__":
    if sys.argv[1:2] == ["--cut"]:
        cut(sys.argv[2])
        sys.exit()
    wanted = [k for k in JOBS if len(sys.argv) < 2 or any(k.startswith(a) for a in sys.argv[1:])]
    with ProcessPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
        list(pool.map(run, wanted))

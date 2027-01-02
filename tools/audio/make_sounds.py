#!/usr/bin/env python3
"""Synthesises every sound effect in audio/ from scratch, so no third-party recordings are used.

The output is original work released under CC0 (see audio/LICENSE.md). Radio voice lines are
spoken by espeak-ng (its GPL covers the program, not the audio it produces) and then run through a
radio filter here.

Needs: python3 with numpy, ffmpeg (with libvorbis), espeak-ng.
    python3 tools/audio/make_sounds.py            # writes audio/*.ogg

Loops are built so the last sample flows into the first: noise is shaped in the frequency domain
(which makes it periodic), and every tone and impulse train has a whole number of cycles per loop.
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "audio")
SR = 44100
rng = np.random.default_rng(1969)


# --- helpers ---------------------------------------------------------------------------------
def t_axis(seconds, sr=SR):
    return np.arange(int(seconds * sr)) / sr


def shaped_noise(n, sr, lo, hi, tilt=0.0):
    """Periodic noise of length n, band-limited to lo..hi Hz with a spectral tilt (dB/octave)."""
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / sr)
    f[0] = 1e-3
    gain = 1 / (1 + (lo / f) ** 4) / (1 + (f / hi) ** 4)
    if tilt:
        gain *= (f / 1000.0) ** (tilt / 6.02)
    out = np.fft.irfft(spec * gain, n)
    return out / (np.max(np.abs(out)) + 1e-9)


def band(x, sr, lo, hi):
    """Zero-phase band-pass by FFT (fine for one-shots)."""
    n = len(x)
    pad = 1 << int(np.ceil(np.log2(n * 2)))
    spec = np.fft.rfft(x, pad)
    f = np.fft.rfftfreq(pad, 1 / sr)
    f[0] = 1e-3
    gain = 1 / (1 + (lo / f) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(spec * gain, pad)[:n]


def env(n, sr, attack, decay):
    t = np.arange(n) / sr
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / decay)


def reverb(x, sr, seconds, amount, lo=200, hi=4000):
    """Cheap outdoor tail: convolve with decaying band-limited noise."""
    n = int(seconds * sr)
    ir = band(rng.standard_normal(n), sr, lo, hi) * np.exp(-np.arange(n) / sr / (seconds / 5))
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    wet = np.convolve(x, ir)
    dry = np.concatenate([x, np.zeros(len(wet) - len(x))])
    return dry + amount * wet


def norm(x, peak=0.89):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def soft_clip(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def fade_out(x, sr, seconds):
    n = min(len(x), int(seconds * sr))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n) ** 2
    return x


# made from real recordings by make_real.py, and the radio by make_radio.py: the older scripts leave these alone
REAL = ("rifle_", "mg_shot", "sniper_shot", "m60_", "heavy_mg_", "dshk_", "autocannon_", "cannon_", "howitzer_", "blast_", "explosion_", "bullet_crack", "rpg_launch",
        "ffar_rocket_", "s5_rocket_", "sneb_rocket_", "hot_launch", "m621_burst_loop", "minigun_loop", "gun_", "a10_gun_", "hit_metal_", "flare_pop", "wind_loop",
        "bh_door_", "mi8_door_", "uh1b_door_", "uh1b_pilotdoor_", "gazelle_door_", "radio_", "uh1b_startup", "m16_", "hellfire_launch")


def write(name, x, sr=SR, quality=3, real=False):
    if name.startswith(REAL) and not real:
        print(f"{name}: kept, it is made from recordings")
        return
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())
    dst = os.path.join(OUT, name + ".ogg")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis",
                    "-q:a", str(quality), dst], check=True)
    os.unlink(tmp)
    print(f"{name}.ogg  {len(x) / sr:5.2f}s  {os.path.getsize(dst) // 1024} KB")


# --- helicopter ------------------------------------------------------------------------------
def rotor_loop():
    """Main rotor blade slap: 32 slaps in 2 s (16 Hz). The game sets pitch_scale so 100 % rotor
    RPM gives the UH-60's 17.2 Hz blade passage (4 blades x 258 rpm)."""
    sr = 22050
    n = sr * 2
    slaps = 32
    period = n // slaps
    x = np.zeros(n)
    # each slap: a low thump plus a short burst of mid noise, slightly different each time
    k = np.arange(period * 3)
    for i in range(slaps):
        amp = 1.0 + 0.12 * rng.standard_normal()
        if i % 2:
            amp *= 0.86      # blades are never perfectly matched
        thump = np.sin(2 * np.pi * 62 * k / sr) * np.exp(-k / sr / 0.035)
        crack = band(rng.standard_normal(len(k)), sr, 180, 1400) * np.exp(-k / sr / 0.012)
        slap = amp * (thump + 0.55 * crack)
        idx = (i * period + k) % n          # wrap around so the loop stays seamless
        np.add.at(x, idx, slap)
    rumble = shaped_noise(n, sr, 25, 260, tilt=-3)
    hiss = shaped_noise(n, sr, 300, 3500, tilt=-4)
    # the hiss "breathes" with each blade passage
    breathe = 0.6 + 0.4 * np.cos(2 * np.pi * slaps * np.arange(n) / n) ** 2
    x = norm(x) + 0.35 * rumble + 0.12 * hiss * breathe
    write("rotor_loop", norm(soft_clip(norm(x), 1.3)), sr)


def turbine_loop():
    """Two T700 turboshafts: a whine with harmonics, a compressor buzz and an exhaust roar.
    2 s loop, every tone a whole number of cycles."""
    sr = 44100
    n = sr * 2
    t = np.arange(n) / sr
    x = np.zeros(n)
    for f, a in ((1180, 0.5), (2360, 0.22), (3540, 0.08), (1196, 0.35), (5900, 0.05)):
        f = round(f * 2) / 2                   # whole cycles in 2 s
        wob = 0.002 * np.sin(2 * np.pi * 0.5 * t)
        x += a * np.sin(2 * np.pi * f * t + 40 * wob)
    roar = shaped_noise(n, sr, 60, 2500, tilt=-3)
    hiss = shaped_noise(n, sr, 2500, 9000)
    x = 0.55 * x / np.max(np.abs(x)) + 0.6 * roar + 0.15 * hiss
    write("turbine_loop", norm(x, 0.8), sr)


def turbine_start():
    """Starter whine and light-off, about 9 s, matching the rotor spool-up."""
    sr = 44100
    t = t_axis(9.0, sr)
    p = np.clip(t / 8.0, 0, 1)
    f = 180 + 1000 * (1 - (1 - p) ** 2)
    phase = 2 * np.pi * np.cumsum(f) / sr
    whine = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.1 * np.sin(3 * phase)
    starter = np.sin(2 * np.pi * np.cumsum(90 + 260 * np.clip(t / 2.5, 0, 1)) / sr) * np.exp(-np.maximum(t - 2.0, 0) / 1.0)
    roar = band(rng.standard_normal(len(t)), sr, 60, 2500) * np.clip((t - 1.6) / 3.0, 0, 1)
    pop = band(rng.standard_normal(len(t)), sr, 80, 900) * np.exp(-np.maximum(t - 1.6, 0) / 0.25) * (t > 1.6)
    x = 0.45 * whine * np.clip(t / 0.5, 0, 1) + 0.25 * starter + 0.6 * roar / np.max(np.abs(roar)) + 0.4 * pop / np.max(np.abs(pop))
    x = fade_out(x, sr, 1.0)
    write("turbine_start", norm(x, 0.8), sr)


def wind_loop():
    sr = 22050
    n = sr * 4
    x = shaped_noise(n, sr, 80, 2200, tilt=-4)
    gust = 0.75 + 0.25 * np.sin(2 * np.pi * np.arange(n) / n) ** 2
    write("wind_loop", norm(x * gust, 0.7), sr)


# --- weapons ---------------------------------------------------------------------------------
def gunshot(sr, body_hz, crack_ms, tail_s, low=1.0, bright=1.0):
    n = int((0.25 + tail_s) * sr)
    k = np.arange(n)
    crack = band(rng.standard_normal(n), sr, 900, 9000) * np.exp(-k / sr / (crack_ms / 1000)) * bright
    boom = band(rng.standard_normal(n), sr, 40, 900) * np.exp(-k / sr / 0.05) * low
    thump = np.sin(2 * np.pi * body_hz * k / sr * (1 - 0.3 * np.minimum(k / sr / 0.05, 1))) * np.exp(-k / sr / 0.04) * low
    x = soft_clip(norm(crack + 1.2 * boom + 0.8 * thump), 2.5)
    x = reverb(x, sr, tail_s, 0.35)[:n]
    return fade_out(norm(x), sr, 0.1)


def minigun_loop():
    """M134 at 3000 rpm: 50 shots a second, a ripping buzz, plus the drive motor. 1 s loop."""
    sr = 44100
    n = sr
    x = np.zeros(n)
    shot_len = int(0.03 * sr)
    k = np.arange(shot_len)
    for i in range(50):
        s = band(rng.standard_normal(shot_len), sr, 150, 8000) * np.exp(-k / sr / 0.006)
        s += 0.8 * np.sin(2 * np.pi * (110 + 15 * rng.standard_normal()) * k / sr) * np.exp(-k / sr / 0.012)
        idx = (i * (n // 50) + k) % n
        np.add.at(x, idx, s * (1 + 0.1 * rng.standard_normal()))
    t = np.arange(n) / sr
    motor = 0.18 * np.sin(2 * np.pi * 400 * t) + 0.08 * np.sin(2 * np.pi * 1200 * t)
    body = shaped_noise(n, sr, 60, 700)
    x = soft_clip(norm(x), 2.2) + motor + 0.35 * body
    write("minigun_loop", norm(x), sr)


def minigun_spin(up):
    """Barrel motor spinning up (0.35 s) or winding down (1.2 s)."""
    sr = 44100
    dur = 0.4 if up else 1.3
    t = t_axis(dur, sr)
    p = np.clip(t / (0.35 if up else 1.2), 0, 1)
    speed = p if up else (1 - p) ** 1.5
    f = 60 + 340 * speed
    ph = 2 * np.pi * np.cumsum(f) / sr
    x = np.sin(ph) + 0.4 * np.sin(3 * ph) + 0.2 * np.sin(6 * ph)
    rattle = band(rng.standard_normal(len(t)), sr, 500, 4000) * (0.3 + 0.7 * speed) * (0.5 + 0.5 * np.sign(np.sin(ph * 6 / 4)))
    x = (0.7 * x + 0.25 * rattle) * (0.3 + 0.7 * speed)
    x = fade_out(x, sr, 0.05)
    if up:
        x[: int(0.01 * sr)] *= np.linspace(0, 1, int(0.01 * sr))
    write("minigun_spinup" if up else "minigun_spindown", norm(x, 0.6), sr)


def explosion(name, size):
    sr = 44100
    dur = 2.5 + size
    n = int(dur * sr)
    k = np.arange(n)
    t = k / sr
    blast = band(rng.standard_normal(n), sr, 25, 2500) * np.exp(-t / (0.25 + 0.2 * size))
    sub = np.sin(2 * np.pi * (45 - 15 * np.minimum(t / 0.4, 1)) * t) * np.exp(-t / 0.35)
    crack = band(rng.standard_normal(n), sr, 1500, 9000) * np.exp(-t / 0.015)
    debris = np.zeros(n)
    for _ in range(int(25 + 30 * size)):
        at = int(rng.uniform(0.15, 1.6) * sr)
        ln = int(0.02 * sr)
        if at + ln < n:
            debris[at: at + ln] += band(rng.standard_normal(ln), sr, 1500, 7000) * np.exp(-np.arange(ln) / sr / 0.004) * rng.uniform(0.05, 0.25)
    x = soft_clip(norm(1.2 * blast + 1.0 * sub + 0.4 * crack), 3.0) + debris
    x = reverb(x, sr, 1.8, 0.5, 80, 2000)[:n]
    write(name, fade_out(norm(x), sr, 0.6), sr)


def rpg_launch():
    sr = 44100
    t = t_axis(1.4, sr)
    pop = band(rng.standard_normal(len(t)), sr, 60, 3000) * np.exp(-t / 0.04)
    whoosh = band(rng.standard_normal(len(t)), sr, 400, 6000) * np.clip(t / 0.05, 0, 1) * np.exp(-t / 0.45)
    x = soft_clip(norm(1.4 * pop + 0.8 * whoosh), 2.0)
    x = reverb(x, sr, 1.0, 0.3)[: len(t)]
    write("rpg_launch", fade_out(norm(x), sr, 0.3), sr)


def metal_hit(name, f0):
    """A round through the airframe skin: sharp tick plus a short metallic ring."""
    sr = 44100
    t = t_axis(0.35, sr)
    tick = band(rng.standard_normal(len(t)), sr, 1500, 10000) * np.exp(-t / 0.004)
    ring = sum(a * np.sin(2 * np.pi * f0 * r * t) * np.exp(-t / d) for r, a, d in ((1, 1, 0.06), (2.76, 0.5, 0.03), (5.4, 0.3, 0.02)))
    thud = band(rng.standard_normal(len(t)), sr, 80, 600) * np.exp(-t / 0.02)
    write(name, norm(1.3 * tick + 0.35 * ring + 0.6 * thud), sr)


def bullet_crack():
    """A supersonic round passing close: a snap."""
    sr = 44100
    t = t_axis(0.25, sr)
    x = band(rng.standard_normal(len(t)), sr, 1200, 10000) * np.exp(-t / 0.003)
    x = reverb(x, sr, 0.3, 0.2)[: len(t)]
    write("bullet_crack", norm(x, 0.8), sr)


# --- cockpit warnings ------------------------------------------------------------------------
def tone(sr, freqs, seconds, gate=None):
    t = t_axis(seconds, sr)
    x = sum(np.sin(2 * np.pi * f * t) for f in freqs) / len(freqs)
    x = np.sign(x) * np.abs(x) ** 0.6           # a bit buzzier, like a panel speaker
    if gate is not None:
        x *= gate(t)
    e = np.clip(np.minimum(t / 0.005, (seconds - t) / 0.01), 0, 1)
    return x * e


def warnings():
    sr = 22050
    write("caution_chime", norm(np.concatenate([tone(sr, [880], 0.15), np.zeros(int(0.05 * sr)), tone(sr, [660], 0.2)]), 0.55), sr)
    # red warning: fast warble, loops while any red warning is on (0.5 s)
    t_len = 0.5
    t = t_axis(t_len, sr)
    f = np.where((t * 8).astype(int) % 2 == 0, 1100, 750)
    x = np.sin(2 * np.pi * np.cumsum(f) / sr)
    x = np.sign(x) * np.abs(x) ** 0.6
    write("warning_loop", norm(x, 0.45), sr)
    write("hit_alarm", norm(tone(sr, [1500, 1520], 0.08), 0.4), sr)


def missile_warning():
    """Missile launch warning: a fast rising sweep repeated three times (1.2 s), and a flare pop."""
    sr = 22050
    parts = []
    for _ in range(3):
        t = t_axis(0.32, sr)
        f = 900 + 1400 * t / 0.32
        x = np.sin(2 * np.pi * np.cumsum(f) / sr)
        x = np.sign(x) * np.abs(x) ** 0.6
        x *= np.clip(np.minimum(t / 0.005, (0.32 - t) / 0.01), 0, 1)
        parts += [x, np.zeros(int(0.08 * sr))]
    write("missile_warning", norm(np.concatenate(parts), 0.5), sr)
    # flare cartridge: a sharp thump and a short hiss as it lights
    n = int(0.45 * sr)
    pop = shaped_noise(n, sr, 200, 4000) * env(n, sr, 0.002, 0.05)
    hiss = shaped_noise(n, sr, 2000, 8000) * env(n, sr, 0.03, 0.35) * 0.35
    write("flare_pop", norm(pop + hiss, 0.7), sr)


def low_rotor_horn():
    """Low rotor RPM: a steady two-tone horn that loops while the rotor is slow in the air."""
    sr = 22050
    x = tone(sr, [600, 610], 0.5)
    write("low_rotor_horn", norm(x, 0.4), sr)


def fire_bottle():
    """Engine fire bottle: the squib's pop, then the halon rushing out and dying away (~1.4 s)."""
    sr = 22050
    n = int(1.4 * sr)
    pop = band(rng.standard_normal(int(0.03 * sr)), sr, 300, 6000) * np.linspace(1, 0, int(0.03 * sr))
    hiss = band(rng.standard_normal(n), sr, 1500, 9000)
    t = np.arange(n) / sr
    hiss *= np.clip(t / 0.04, 0, 1) * np.exp(-t / 0.45)
    thump = np.sin(2 * np.pi * 70 * t) * np.exp(-t / 0.06)
    x = np.concatenate([pop, np.zeros(n - len(pop))]) * 0.8 + hiss * 0.7 + thump * 0.6
    write("fire_bottle", norm(fade_out(x, sr, 0.2), 0.7), sr)


# --- radio -----------------------------------------------------------------------------------
RADIO_LINES = {
    "radio_troops_out": "Troops out, troops out!",
    "radio_ropes_out": "Ropes out. Hold the hover.",
    "radio_moving_out": "Squad moving out.",
    "radio_area_secure": "Area secure. Ready for pickup.",
    "radio_pickup": "Copy, we're coming to you.",
    "radio_boarding": "All aboard. Go, go!",
    "radio_left_behind": "Wait! We still have men on the ground!",
    "radio_hover_lost": "Hover lost, hold it steady!",
    "radio_wounded": "Wounded treated. Back in the fight.",
    "radio_man_down": "Man down! Man down!",
    "radio_contact": "Contact! Taking fire!",
    "radio_rpg": "R P G!",
    "radio_taking_hits": "We're taking hits!",
    "radio_engine_fire": "Engine fire!",
    "radio_going_down": "Mayday, mayday, we're going down!",
    "radio_copilot_controls": "I have the controls.",
    "radio_smoke_target": "From our green smoke, enemy marked with red smoke. Cleared hot!",
    "radio_target_down": "Good hits! Target down!",
    "radio_mayday_crew": "Mayday, mayday! Aircraft down, crew down. We need pickup!",
    "radio_csar_smoke": "We see you! Popping smoke!",
    "radio_csar_aboard": "Crew aboard. Get us out of here!",
    "radio_bingo": "Bingo fuel. Turning for home.",
    "radio_fuel_low": "Fuel low! We need to set down now.",
    "radio_medevac_request": "Dustoff, dustoff! Nine line medevac request. Urgent surgical, we need pickup now!",
    "radio_medevac_smoke": "Dustoff, we hear you. Green smoke out.",
    "radio_medevac_loaded": "Patients loaded. Go, go!",
    "radio_medevac_delivered": "Patients at the aid station. Good flying, dustoff.",
    "radio_engine_out": "Engine failure! Lower the collective!",
    "radio_tail_rotor": "We've lost the tail rotor!",
    "radio_hydraulics": "Hydraulics failure! Controls are heavy!",
    "radio_tail_jam": "Pedals are jammed! Fly it with the collective!",
}


def speak(text, voice, pitch, speed):
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        tmp = f.name
    subprocess.run(["espeak-ng", "-v", voice, "-p", str(pitch), "-s", str(speed), "-w", tmp, text], check=True)
    with wave.open(tmp, "rb") as w:
        sr = w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768
    os.unlink(tmp)
    return x, sr


def radio(name, text, voice):
    x, sr = speak(text, *voice)
    x = band(x, sr, 400, 2800)
    x = soft_clip(norm(x) * 1.0, 3.0)            # overdriven handset
    hiss = band(rng.standard_normal(len(x)), sr, 800, 5000) * 0.06
    squelch_on = band(rng.standard_normal(int(0.06 * sr)), sr, 600, 5000) * 0.5
    squelch_off = band(rng.standard_normal(int(0.12 * sr)), sr, 600, 5000) * np.linspace(0.6, 0, int(0.12 * sr))
    pad = np.zeros(int(0.05 * sr))
    out = np.concatenate([squelch_on, pad, 0.8 * x + hiss, squelch_off])
    write(name, norm(out, 0.8), sr, quality=1)


def all_radio():
    voices = [("en-us", 40, 175), ("en-gb", 30, 180), ("en-us+m3", 25, 170)]
    for i, (name, text) in enumerate(RADIO_LINES.items()):
        radio(name, text, voices[i % len(voices)])


def main():
    only = sys.argv[1:]
    jobs = {
        "rotor": rotor_loop, "turbine": turbine_loop, "turbine_start": turbine_start, "wind": wind_loop,
        "minigun": minigun_loop, "spinup": lambda: minigun_spin(True), "spindown": lambda: minigun_spin(False),
        "rifle": lambda: [write(f"rifle_{i}", gunshot(SR, 180 + 30 * i, 6, 0.9)) for i in range(3)],
        "mg": lambda: write("mg_shot", gunshot(SR, 140, 8, 1.0, low=1.3)),
        "sniper": lambda: write("sniper_shot", gunshot(SR, 110, 10, 1.6, low=1.6, bright=1.3)),
        "explosion": lambda: (explosion("explosion_0", 0.6), explosion("explosion_1", 1.0)),
        "rpg": rpg_launch,
        "hits": lambda: (metal_hit("hit_metal_0", 640), metal_hit("hit_metal_1", 910), metal_hit("hit_metal_2", 1270)),
        "crack": bullet_crack, "warnings": warnings, "radio": all_radio,
        "radio_fuel": lambda: (radio("radio_bingo", RADIO_LINES["radio_bingo"], ("en-gb", 30, 180)),
                               radio("radio_fuel_low", RADIO_LINES["radio_fuel_low"], ("en-us", 40, 175))),
        "fire_bottle": fire_bottle,
        "low_rotor": low_rotor_horn,
        "missile_warning": missile_warning,
        "radio_failures": lambda: [radio(n, RADIO_LINES[n], v) for n, v in (
            ("radio_engine_out", ("en-us", 40, 175)), ("radio_tail_rotor", ("en-gb", 30, 180)),
            ("radio_hydraulics", ("en-us+m3", 25, 170)), ("radio_tail_jam", ("en-us", 40, 175)))],
        "radio_medevac": lambda: [radio(n, RADIO_LINES[n], v) for n, v in (
            ("radio_medevac_request", ("en-us", 40, 175)), ("radio_medevac_smoke", ("en-gb", 30, 180)),
            ("radio_medevac_loaded", ("en-us+m3", 25, 170)), ("radio_medevac_delivered", ("en-gb", 30, 180)))],
    }
    for k, fn in jobs.items():
        if not only or k in only:
            fn()


if __name__ == "__main__":
    main()

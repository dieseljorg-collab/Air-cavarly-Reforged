"""The cockpit's warning voice: every line one after the other in audio/cockpit_voice.ogg, and
data/cockpit_voice.json saying where each line starts and how long it is (VoiceWarnings).

Spoken by Piper with the same voice file as the crew (make_crew_voices.py says where to get it), by a
woman who is not in the crew, slower and flatter, with a small warning-computer filter.

    python tools/audio/make_cockpit_voice.py <folder with en-us-libritts-high.onnx>
"""
import json
import os
import sys

import numpy as np
from piper import PiperVoice, SynthesisConfig

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_sounds import ROOT, band, norm, soft_clip, write

SPEAKER = 46        # LibriTTS: a woman with a calm, even voice
GAP = 0.25          # s of silence between lines
NUMBERS = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]

LINES = {
    "engine_fire": "Engine fire.",
    "engine_1": "Number one.", "engine_2": "Number two.", "engine_3": "Number three.", "engine_4": "Number four.",
    "engine_left": "Left engine.", "engine_right": "Right engine.",
    "missile": "Missile! Missile!",
    "vortex": "Vortex ring! Fly forward!",
    "blade_stall": "Blade stall! Slow down!",
    "bingo": "Bingo fuel.",
    "fuel_low": "Fuel low.",
}


def main():
    folder = sys.argv[1]
    lines = dict(LINES)
    for i, n in enumerate(NUMBERS):
        lines["clock_%d" % (i + 1)] = n + " o'clock."
    path = os.path.join(folder, "en-us-libritts-high.onnx")
    voice = PiperVoice.load(path, path + ".json")
    sr = voice.config.sample_rate
    cfg = SynthesisConfig(speaker_id=SPEAKER, length_scale=1.2, noise_scale=0.4, noise_w_scale=0.5)
    parts, where, at = [np.zeros(int(GAP * sr))], {}, GAP
    for key, text in lines.items():
        x = np.concatenate([c.audio_float_array for c in voice.synthesize(text, cfg)]).astype(float)
        loud = np.nonzero(np.abs(x) > 0.02 * np.max(np.abs(x)))[0]
        x = x[max(loud[0] - int(0.02 * sr), 0):loud[-1] + int(0.06 * sr)]
        x = soft_clip(norm(band(x, sr, 220, 5200)), 1.8)
        # the short metallic echo of a small box behind the panel
        d = int(0.011 * sr)
        x[d:] += 0.3 * x[:-d]
        x = norm(x, 0.85)
        fade = int(0.01 * sr)
        x[:fade] *= np.linspace(0, 1, fade)
        x[-fade:] *= np.linspace(1, 0, fade)
        where[key] = [round(at, 3), round(len(x) / sr, 3)]
        parts += [x, np.zeros(int(GAP * sr))]
        at += (len(x) + int(GAP * sr)) / sr
    write("cockpit_voice", np.concatenate(parts), sr, quality=2)
    with open(os.path.join(ROOT, "data", "cockpit_voice.json"), "w") as f:
        json.dump(where, f, indent=None, separators=(",", ":"))
        f.write("\n")


if __name__ == "__main__":
    main()

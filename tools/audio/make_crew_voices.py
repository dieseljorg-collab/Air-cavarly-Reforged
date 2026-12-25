"""The crew's intercom voices: one sound file per voice (audio/crew_voice_<n>.ogg) with every line
one after the other, and data/crew/voices.json saying where each line starts and how long it is.

Spoken by Piper (https://github.com/rhasspy/piper, MIT) with its "en-us-libritts-high" voice, trained
on LibriTTS (http://www.openslr.org/60/, CC BY 4.0), then run through an intercom filter here.

Needs: python3 with piper-tts and numpy, ffmpeg, and the voice unpacked from
https://github.com/rhasspy/piper/releases/download/v0.0.2/voice-en-us-libritts-high.tar.gz
    python tools/audio/make_crew_voices.py <folder with en-us-libritts-high.onnx>
"""
import json
import os
import sys

import numpy as np
from piper import PiperVoice, SynthesisConfig

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_sounds import ROOT, band, norm, rng, soft_clip, write

# LibriTTS speakers: four men and a woman
SPEAKERS = [3, 7, 47, 41, 21]
GAP = 0.25          # s of silence between lines
NUMBERS = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]

LINES = {
    "infantry": "Infantry!", "vehicle": "Vehicle!", "armour": "Armor!", "rpg": "R. P. G. team!",
    "aircraft": "Enemy aircraft!", "missile_team": "Missile team!",
    "break": "Missile! Break, break!",
    "hit": "I'm hit! I'm hit!", "fight_on": "I'm hit, but I can still fight!",
    "controls": "I have the controls!", "pilot_hit": "The pilot is hit!",
    "is_hit": "is hit!", "is_dead": "is dead!",
    "got_one": "Got him!", "target_down": "Target down!",
    "ready": "Ready to go.", "home": "Good to be home.", "down_ok": "I'm okay. I made it.",
}


def main():
    folder = sys.argv[1]
    names = json.load(open(os.path.join(ROOT, "data", "crew", "names.json")))["names"]
    lines = dict(LINES)
    for i, n in enumerate(NUMBERS):
        lines["clock_%d" % (i + 1)] = n + " o'clock!"
    for n in names:
        lines["name_" + n.lower()] = n + "!"
    path = os.path.join(folder, "en-us-libritts-high.onnx")
    voice = PiperVoice.load(path, path + ".json")
    sr = voice.config.sample_rate
    index = []
    for v, speaker in enumerate(SPEAKERS):
        cfg = SynthesisConfig(speaker_id=speaker, length_scale=0.85)
        parts, where, at = [np.zeros(int(GAP * sr))], {}, GAP
        for key, text in lines.items():
            x = np.concatenate([c.audio_float_array for c in voice.synthesize(text, cfg)]).astype(float)
            loud = np.nonzero(np.abs(x) > 0.02 * np.max(np.abs(x)))[0]
            x = x[max(loud[0] - int(0.02 * sr), 0):loud[-1] + int(0.06 * sr)]
            x = soft_clip(norm(band(x, sr, 280, 3600)), 2.2)
            x = norm(x + band(rng.standard_normal(len(x)), sr, 500, 4500) * 0.03, 0.8)
            fade = int(0.01 * sr)
            x[:fade] *= np.linspace(0, 1, fade)
            x[-fade:] *= np.linspace(1, 0, fade)
            where[key] = [round(at, 3), round(len(x) / sr, 3)]
            parts += [x, np.zeros(int(GAP * sr))]
            at += (len(x) + int(GAP * sr)) / sr
        write("crew_voice_%d" % v, np.concatenate(parts), sr, quality=1)
        index.append(where)
    with open(os.path.join(ROOT, "data", "crew", "voices.json"), "w") as f:
        json.dump(index, f, indent=None, separators=(",", ":"))


if __name__ == "__main__":
    main()

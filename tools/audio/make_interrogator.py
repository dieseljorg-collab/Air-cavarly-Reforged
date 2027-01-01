"""The Soviet officer who questions a captured pilot: audio/interrogator.ogg with every line one after the other, and
data/captive/lines.json: where each line starts, how long it is, what he says, and how far his mouth is open (20 a second).

Spoken by Piper (MIT) with the crew's voice file (make_crew_voices.py says where to get it), a little lower, in a small room.
    python tools/audio/make_interrogator.py <folder with en-us-libritts-high.onnx>
"""
import json
import os
import sys

import numpy as np
from piper import PiperVoice, SynthesisConfig

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_sounds import ROOT, band, norm, write

SPEAKER = int(os.environ.get("SPEAKER", 66))
LOWER = 0.88
GAP = 0.3
LINES = {
    "halt": "Do not move! Hands where I can see them!",
    "sit": "Sit down. You are a long way from home, pilot.",
    "map": "This map was in your helicopter. All your positions are on it.",
    "photos": "We have photographs as well. So think, before you answer.",
    "q_tank": "Your anti tank missiles. Where do they wait for us?",
    "q_air": "What do you have against our helicopters?",
    "q_fly": "Your helicopters. Which way do they come, and where do they land?",
    "again": "I will ask you once more.",
    "truth_1": "Good. You see? We can be reasonable.",
    "truth_2": "Thank you. Write that down.",
    "silent_1": "Name, rank and number. Of course. We have all night.",
    "silent_2": "Do not be foolish. Nobody is coming for you.",
    "broke": "There. That was not so difficult, was it?",
    "lie_ok_1": "Hm. So that is how it is.",
    "lie_ok_2": "Interesting. The General will want to hear this.",
    "lie_bad_1": "You are lying! Our scouts were there this morning.",
    "lie_bad_2": "Do you take me for a fool?",
    "end_all": "You have been most helpful. Take him away.",
    "end_some": "That is enough for our attack. Take him away.",
    "end_none": "Nothing. No matter. We have your map. Take him away.",
}


def main():
    path = os.path.join(sys.argv[1], "en-us-libritts-high.onnx")
    voice = PiperVoice.load(path, path + ".json")
    sr = voice.config.sample_rate
    r = np.random.default_rng(88)
    n = int(0.28 * sr)                     # a log room: short and dull
    room = band(r.standard_normal(n), sr, 150, 2600) * np.exp(-np.arange(n) / sr / 0.055)
    room[: int(0.006 * sr)] = 0
    room /= np.sqrt(np.sum(room ** 2))
    parts, where, at = [np.zeros(int(GAP * sr))], {}, GAP
    for key, text in LINES.items():
        hard = key in ("halt", "lie_bad_1", "lie_bad_2")
        cfg = SynthesisConfig(speaker_id=SPEAKER, length_scale=(0.86 if hard else 1.06) * LOWER, noise_scale=0.7, noise_w_scale=0.8)
        x = np.concatenate([c.audio_float_array for c in voice.synthesize(text, cfg)]).astype(float)
        on = np.nonzero(np.abs(x) > 0.02 * np.max(np.abs(x)))[0]
        x = x[max(on[0] - int(0.03 * sr), 0): on[-1] + int(0.05 * sr)]
        x = np.interp(np.arange(0, len(x) - 1, LOWER), np.arange(len(x)), x)
        step = sr // 20
        env = np.array([np.sqrt(np.mean(x[i:i + step] ** 2)) for i in range(0, len(x), step)])
        env = np.clip(env / np.percentile(env, 92), 0, 1)
        x = norm(band(x, sr, 70, 8500), 0.8)
        y = np.concatenate([x, np.zeros(n)])
        y[: len(x) + n - 1] += np.convolve(x, room) * (0.16 if key != "halt" else 0.0)
        y = norm(y, 0.88 if hard else 0.74)
        where[key] = {"at": round(at, 3), "len": round(len(x) / sr, 3), "text": text, "mouth": [round(float(e), 2) for e in env]}
        parts += [y, np.zeros(int(GAP * sr))]
        at += (len(y) + int(GAP * sr)) / sr
    write("interrogator", np.concatenate(parts), sr, quality=2)
    os.makedirs(os.path.join(ROOT, "data", "captive"), exist_ok=True)
    with open(os.path.join(ROOT, "data", "captive", "lines.json"), "w") as f:
        json.dump(where, f, separators=(",", ":"))
    print("%.0f s, %d lines" % (at, len(where)))


if __name__ == "__main__":
    main()

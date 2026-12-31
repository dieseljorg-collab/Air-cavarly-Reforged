"""The radio calls (audio/radio_*.ogg): spoken by Piper with the crew's voice file (make_crew_voices.py says where to
get it), each kind of caller a man of his own, and sent through a military set: 300 to 3000 Hz, squashed by the
transmitter, a little static, the squelch opening and closing.

    python tools/audio/make_radio.py <folder with en-us-libritts-high.onnx> [names]
"""
import os
import sys

import numpy as np
from piper import PiperVoice, SynthesisConfig

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_sounds import RADIO_LINES, band, norm, soft_clip, write

# LibriTTS speakers, all men: squad leader, the other pilot, medic on the ground
SQUAD, PILOT, MEDIC = 52, 41, 47
CALLER = {"radio_medevac": MEDIC, "radio_csar": SQUAD, "radio_mayday_crew": MEDIC}
OURS = ("radio_pickup", "radio_ropes", "radio_left", "radio_hover", "radio_taking", "radio_engine", "radio_going", "radio_copilot", "radio_bingo", "radio_fuel", "radio_tail", "radio_hydraulics", "radio_rpg", "radio_target_down")
CALM = ("radio_area_secure", "radio_wounded", "radio_bingo", "radio_medevac_smoke", "radio_medevac_delivered", "radio_moving", "radio_ropes")


def main():
    path = os.path.join(sys.argv[1], "en-us-libritts-high.onnx")
    voice = PiperVoice.load(path, path + ".json")
    sr = voice.config.sample_rate
    r = np.random.default_rng(1966)
    for name, text in RADIO_LINES.items():
        if sys.argv[2:] and name not in sys.argv[2:]:
            continue
        who = next((v for k, v in CALLER.items() if name.startswith(k)), PILOT if name.startswith(OURS) else SQUAD)
        cfg = SynthesisConfig(speaker_id=who, length_scale=0.98 if name.startswith(CALM) else 0.84, noise_scale=0.75, noise_w_scale=0.8)
        x = np.concatenate([c.audio_float_array for c in voice.synthesize(text, cfg)]).astype(float)
        on = np.nonzero(np.abs(x) > 0.02 * np.max(np.abs(x)))[0]
        x = norm(x[max(on[0] - int(0.02 * sr), 0): on[-1] + int(0.05 * sr)])
        x = band(x, sr, 300, 3000)
        level = np.sqrt(np.convolve(x ** 2, np.hanning(int(0.03 * sr)) / (0.015 * sr), "same")) + 0.03     # the transmitter evens the voice out
        x = band(soft_clip(norm(x / level ** 0.6), 2.0), sr, 280, 3400)
        pad = np.zeros(int(0.04 * sr))
        body = np.concatenate([pad, 0.8 * norm(x), pad])
        body += 0.035 * band(r.standard_normal(len(body)), sr, 500, 4500)
        key, tail = int(0.03 * sr), int(0.11 * sr)
        opening = band(r.standard_normal(key), sr, 500, 4000) * 0.12
        closing = band(r.standard_normal(tail), sr, 500, 4500) * 0.16 * np.linspace(1, 0, tail) ** 0.5
        write(name, norm(np.concatenate([opening, body, closing]), 0.8), sr, quality=1, real=True)


if __name__ == "__main__":
    main()

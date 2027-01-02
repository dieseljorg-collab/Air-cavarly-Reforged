"""The Venom's plain colours were so light that the sun bleached the whole aircraft white: every light paint and cloth is
taken down to the grey of the photos. Run once after an export: python tools/uh1y/tone.py models/uh1y.glb"""
import json
import struct
import sys

KEEP = ("Nav", "Glass", "Screen", "Red", "Yellow", "Light", "Flash", "Skin_", "Face", "Lens", "Window", "MFD", "Placard", "Visor")
f = sys.argv[1]
d = open(f, "rb").read()
n = struct.unpack("<I", d[12:16])[0]
j, rest = json.loads(d[20:20 + n]), d[20 + n:]
if j["asset"].get("extras", {}).get("toned"):
    sys.exit("already done")
for m in j["materials"]:
    p = m.get("pbrMetallicRoughness", {})
    c = p.get("baseColorFactor")
    if c and "baseColorTexture" not in p and not any(k in m["name"] for k in KEEP) and sum(c[:3]) / 3 > .09 and "FlightSuit" not in m["name"]:
        k = .095 / .213 if m["name"] in ("UH1Y_Skin", "UH1Y_Frame") else .5
        p["baseColorFactor"] = [round(x * k, 4) for x in c[:3]] + [c[3]]
        print(m["name"], [round(x, 2) for x in c], "->", p["baseColorFactor"])
j["asset"].setdefault("extras", {})["toned"] = True
s = json.dumps(j, separators=(",", ":")).encode()
s += b" " * (-len(s) % 4)
open(f, "wb").write(struct.pack("<4sII", b"glTF", 2, 20 + len(s) + len(rest)) + struct.pack("<I4s", len(s), b"JSON") + s + rest)

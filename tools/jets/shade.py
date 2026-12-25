"""The game's sun bleaches pale paint: darkens the paint of an exported jet by a factor on its base colour.
    python3 tools/jets/shade.py models/mig29.glb 0.62      (build.py --export does it where the spec has `shade`)"""
import json
import struct
import sys


def shade(path, k):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    for m in j["materials"]:
        if m["name"].endswith("_Paint"):
            m["pbrMetallicRoughness"]["baseColorFactor"] = [k, k, k, 1.0]
    t = json.dumps(j, separators=(",", ":")).encode()
    t += b" " * (-len(t) % 4)
    rest = b[20 + n:]
    open(path, "wb").write(b[:8] + struct.pack("<I", 20 + len(t) + len(rest)) + struct.pack("<I", len(t)) + b[16:20] + t + rest)


if __name__ == "__main__":
    shade(sys.argv[1], float(sys.argv[2]))

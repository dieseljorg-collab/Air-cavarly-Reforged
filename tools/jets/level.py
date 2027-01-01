"""Puts an aircraft's ailerons, elevators and rudder in the middle in its .glb at rest. Blender writes the pose of a clip's
first frame, the stick hard over, and that is what one sees wherever nobody moves the controls (menu picture, parked ones).
python tools/jets/level.py models/f15.glb ...   (build.py --export does it by itself)"""
import json
import struct
import sys

CLIPS = ("Aileron", "Elevator", "Rudder")
WIDE = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}


def level(path):
    """Returns the names of the parts it moved."""
    data = open(path, "rb").read()
    n = struct.unpack("<I", data[12:16])[0]
    doc, rest = json.loads(data[20:20 + n]), data[20 + n:]
    moved = []
    for clip in doc.get("animations", []):
        if clip["name"].split(".")[0] not in CLIPS:
            continue
        for ch in clip["channels"]:
            if ch["target"]["path"] != "rotation":
                continue
            acc = doc["accessors"][clip["samplers"][ch["sampler"]]["output"]]
            view = doc["bufferViews"][acc["bufferView"]]
            at = 8 + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
            keys = [struct.unpack_from("<4f", rest, at + 16 * i) for i in range(acc["count"])]
            if max(abs(a - b) for k in keys for a, b in zip(k, keys[0])) < 1e-3:
                continue                                # this clip does not move it
            node, mid = doc["nodes"][ch["target"]["node"]], keys[len(keys) // 2]
            if max(abs(a - b) for a, b in zip(node.get("rotation", (0, 0, 0, 1)), mid)) > 1e-3:
                node["rotation"] = [round(v, 7) for v in mid]
                moved.append(node["name"])
    if moved:
        text = json.dumps(doc, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        out = struct.pack("<4sII", b"glTF", 2, 20 + len(text) + len(rest)) + struct.pack("<II", len(text), 0x4E4F534A) + text + rest
        open(path, "wb").write(out)
    return moved


if __name__ == "__main__":
    for p in sys.argv[1:]:
        print(p, level(p) or "was level")

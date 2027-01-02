"""Cuts the rear of a jet's brake parachute housing off its body, so that it opens in the game: nodes <Jet>_ChuteDoor_L / _R
(petals hinged at their front edge), _B (a cap hinged at the bottom) or _Off (a lid the parachute takes along), and
<Jet>_ChuteBay, the dark inside that only shows when it is open. tools/jets/build.py does it on export; does nothing twice.

    python3 tools/dragchute/tail_doors.py models/mig21.glb ..."""
import json
import os
import struct
import sys

import numpy as np

# jet: the housing's box (half width, y from, y to, z from), game frame; where it is cut (z); how it opens
CUTS = {"rf4": (.12, 2.44, 2.90, 7.69, 7.98, "B"), "mig21": (.16, 2.08, 2.42, 4.5, 5.50, "LR"), "mig23": (.14, 2.98, 3.29, 4.6, 7.10, "LR"),
        "mig29": (.22, 1.66, 2.10, 5.5, 5.75, "O"), "su17": (.20, 2.44, 2.84, 6.3, 7.55, "LR"), "su24": (.28, 2.95, 3.51, 9.1, 9.50, "LR")}
DEEP = .22                     # m the dark inside goes in
THICK = .008
TYPES = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


class Glb:
    def __init__(self, path):
        raw = open(path, "rb").read()
        n = struct.unpack("<I", raw[12:16])[0]
        self.d, self.b = json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])

    def read(self, i):
        a = self.d["accessors"][i]
        v = self.d["bufferViews"][a["bufferView"]]
        k = WIDE[a["type"]]
        return np.frombuffer(bytes(self.b), TYPES[a["componentType"]], a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)

    def add(self, x, like=None, index=False):
        """A new accessor; like: one whose type it takes over."""
        while len(self.b) % 4: self.b.append(0)
        a = {k: v for k, v in (self.d["accessors"][like] if like is not None else {}).items() if k in ("componentType", "normalized", "type")}
        a = a or {"componentType": 5125 if index else 5126, "type": "SCALAR" if index else "VEC%d" % x.shape[1]}
        x = np.asarray(x).astype(TYPES[a["componentType"]])
        if a["componentType"] == 5126 and a["type"] == "VEC3": a.update(min=[float(q) for q in x.min(0)], max=[float(q) for q in x.max(0)])
        self.d["bufferViews"].append({"buffer": 0, "byteOffset": len(self.b), "byteLength": x.nbytes, "target": 34963 if index else 34962})
        self.b += x.tobytes()
        self.d["accessors"].append(dict(a, bufferView=len(self.d["bufferViews"]) - 1, byteOffset=0, count=len(x)))
        return len(self.d["accessors"]) - 1

    def save(self, path):
        while len(self.b) % 4: self.b.append(0)
        self.d["buffers"][0]["byteLength"] = len(self.b)
        j = json.dumps(self.d, separators=(",", ":"), ensure_ascii=False).encode()
        j += b" " * (-len(j) % 4)
        open(path, "wb").write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(self.b)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(self.b), b"BIN\0") + bytes(self.b))


def halves(tris, side):
    """The part of triangles (corners as full vertices, x first) on one side of x = 0."""
    out = []
    for t in tris:
        p = []
        for i in range(3):
            a, c = t[i], t[(i + 1) % 3]
            if a[0] * side >= -1e-6: p.append(a)
            if a[0] * side * c[0] * side < -1e-12 and min(abs(a[0]), abs(c[0])) > 1e-6: p.append(a + (c - a) * (a[0] / (a[0] - c[0])))
        out += [np.array([p[0], p[i], p[i + 1]]) for i in range(1, len(p) - 1)]
    return [t for t in out if np.linalg.norm(np.cross(t[1][:3] - t[0][:3], t[2][:3] - t[0][:3])) > 1e-9]


def rim(tris):
    """Edges with a triangle on one side only."""
    seen = {}
    for t in tris:
        k = [tuple(np.round(v[:3], 4)) for v in t]
        for i in range(3):
            e = frozenset((k[i], k[(i + 1) % 3]))
            if len(e) == 2: seen.setdefault(e, []).append((t[i][:3], t[(i + 1) % 3][:3]))
    return [v[0] for v in seen.values() if len(v) == 1]


def flat(tris):
    """Positions and normals of plain triangles."""
    p = np.array(tris).reshape(-1, 3, 3)
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    return p.reshape(-1, 3), np.repeat(n, 3, axis=0)


def cut(path):
    jet = os.path.basename(path)[:-4]
    if jet not in CUTS: return
    g = Glb(path)
    d = g.d
    if any("_ChuteBay" in x.get("name", "") for x in d["nodes"]): return print(jet, "has its doors")
    at = next(i for i, x in enumerate(d["nodes"]) if x.get("name", "").endswith("_Body") and "mesh" in x)
    name = d["nodes"][at]["name"][:-5]
    parent = next(x for x in d["nodes"] if at in x.get("children", []))
    prim = d["meshes"][d["nodes"][at]["mesh"]]["primitives"][0]
    keys = ["POSITION", "NORMAL", "TEXCOORD_0", "COLOR_0"]
    col = [g.read(prim["attributes"][k]).astype(float) for k in keys]
    V = np.hstack(col)
    F = g.read(prim["indices"]).reshape(-1, 3).astype(int)
    hw, y0, y1, z0, zc, how = CUTS[jet]
    # the housing is a piece of its own: whole pieces that lie inside the box
    weld = np.unique(V[:, :3].round(4), axis=0, return_inverse=True)[1].reshape(-1)
    up = np.arange(weld.max() + 1)

    def root(a):
        while up[a] != a:
            up[a] = up[up[a]]
            a = up[a]
        return a
    for a, b, c in weld[F]:
        up[root(b)] = root(a)
        up[root(c)] = root(a)
    of = np.array([root(k) for k in weld])
    inside = (abs(V[:, 0]) < hw) & (V[:, 1] > y0) & (V[:, 1] < y1) & (V[:, 2] > z0)
    piece = [r for r in np.unique(of[inside]) if inside[of == r].all()]
    mine = np.isin(of[F[:, 0]], piece) & (V[F][:, :, 2].min(1) > zc - .002)
    tris = [V[f] for f in F[mine]]
    hold = [V[f] for f in F[np.isin(of[F[:, 0]], piece) & ~mine]]
    z = min(t[:, 2].min() for t in tris)
    assert len(tris) > 15 and abs(z - zc) < .01, (jet, len(tris), z)
    mid = np.array([0, np.mean([t[:, 1].mean() for t in tris]), z])
    for m in ("Chute_Inside", "Chute_Bay"):
        c = (.13, .15, .10) if m == "Chute_Inside" else (.012, .012, .011)
        d["materials"].append({"name": m, "doubleSided": True, "pbrMetallicRoughness": {"baseColorFactor": [*c, 1], "metallicFactor": 0, "roughnessFactor": .9}})
    inner, dark = len(d["materials"]) - 2, len(d["materials"]) - 1

    def node(tag, prims, origin):
        d["meshes"].append({"name": name + tag, "primitives": prims})
        d["nodes"].append({"name": name + tag, "mesh": len(d["meshes"]) - 1, "translation": [float(q) for q in origin]})
        parent["children"].append(len(d["nodes"]) - 1)

    def plain(ts, mat, origin):
        p, n = flat(ts)
        return {"attributes": {"POSITION": g.add(p - origin), "NORMAL": g.add(n)}, "indices": g.add(np.arange(len(p)).reshape(-1, 1), index=True), "material": mat}
    parts = {"LR": (("_ChuteDoor_L", -1), ("_ChuteDoor_R", 1)), "B": (("_ChuteDoor_B", 0),), "O": (("_ChuteDoor_Off", 0),)}[how]
    for tag, side in parts:
        ts = halves(tris, side) if side else tris
        front = [v for t in ts for v in t if v[2] < z + .004]
        origin = np.array({1: [max(v[0] for v in front), mid[1], z], -1: [min(v[0] for v in front), mid[1], z], 0: [0, min(v[1] for v in front), z]}[side], float)
        x = np.array(ts).reshape(-1, V.shape[1])
        out, k = {}, 0
        for key, c in zip(keys, col):
            q = x[:, k:k + c.shape[1]]
            if key == "NORMAL": q = q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9)
            out[key] = g.add(q - origin if key == "POSITION" else q, prim["attributes"][key])
            k += c.shape[1]
        # its inside: the same skin a little further in, and the edge between the two
        axis = lambda p: np.array([0, mid[1], p[2]])                                                         # noqa: E731
        s = lambda p: p + (axis(p) - p) * min(THICK / max(np.linalg.norm(p - axis(p)), 1e-6), .5) - np.array([0, 0, THICK if p[2] > z + .02 else 0])      # noqa: E731
        ins = [[s(t[0][:3]), s(t[2][:3]), s(t[1][:3])] for t in ts]
        for a, b in rim(ts): ins += [[a, b, s(b)], [a, s(b), s(a)]]
        node(tag, [{"attributes": out, "indices": g.add(np.arange(len(x)).reshape(-1, 1), index=True), "material": prim["material"]}, plain(ins, inner, origin)], origin)
    # the dark inside, seen through the opening
    edge = [e for e in rim(tris) if max(e[0][2], e[1][2]) < z + .004]
    if not edge: edge = [e for e in rim(hold) if min(e[0][2], e[1][2]) > z - .004]
    push = lambda p, k, deep: np.array([p[0] * k, mid[1] + (p[1] - mid[1]) * k, z - deep])                      # noqa: E731
    lip, bay = [], []
    for a, b in edge:
        lip += [[push(a, 1, 0), push(b, 1, 0), push(b, .93, .002)], [push(a, 1, 0), push(b, .93, .002), push(a, .93, .002)]]
        bay += [[push(a, .93, .002), push(b, .93, .002), push(b, .80, DEEP)], [push(a, .93, .002), push(b, .80, DEEP), push(a, .80, DEEP)], [push(a, .80, DEEP), push(b, .80, DEEP), np.array([0, mid[1], z - DEEP])]]
    node("_ChuteBay", [plain(lip, inner, mid), plain(bay, dark, mid)], mid)
    a = d["accessors"][prim["indices"]]                       # the shorter list goes where the old one was
    v = d["bufferViews"][a["bufferView"]]
    left = F[~mine].reshape(-1).astype(TYPES[a["componentType"]])
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    g.b[o:o + left.nbytes] = left.tobytes()
    a["count"] = len(left)
    v["byteLength"] = left.nbytes
    a.pop("min", None), a.pop("max", None)
    g.save(path)
    print(jet, "door of", len(tris), "triangles,", len(edge), "edges round the hole, radius %.3f, hook at y %.3f z %.3f" % (max(abs(e[0][0]) for e in edge), mid[1], z))


if __name__ == "__main__":
    for p in sys.argv[1:]: cut(p)

"""Finds parts that are inside out (their faces look inward, so the game shows their far inner side) in finished models.
python tools/pits/inside_out.py [--fix] models/pits/f16.glb [more .glb] -> every closed part whose volume is negative;
--fix turns them round in the file itself (for models that are not built again)."""
import json, struct, sys
import numpy as np

KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}


def load(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + n]), d[20 + n + 8:]


def read(j, raw, i):
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]
    w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]; t = KIND[a["componentType"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0); step = v.get("byteStride", 0) or w * t().itemsize
    return np.ndarray((a["count"], w), t, raw, o, (step, t().itemsize)).copy()


def parts(p, f):
    """Groups of triangles that hang together, as (triangles, closed?)."""
    _, at = np.unique(np.round(p, 5), axis=0, return_inverse=True)
    f = at.reshape(-1)[f]
    root = np.arange(at.max() + 1)
    while True:                                          # every point takes the lowest number among its neighbours
        low = root[f].min(1); new = root.copy()
        for k in range(3):
            np.minimum.at(new, f[:, k], low)
        new = new[new]
        if (new == root).all():
            break
        root = new
    lab = root[f[:, 0]]; order = np.argsort(lab, kind="stable"); cut = np.flatnonzero(np.diff(lab[order])) + 1
    for g in np.split(order, cut):
        t = f[g]; t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
        if len(t):
            e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]); big = int(at.max()) + 1
            a, b = e[:, 0].astype(np.int64) * big + e[:, 1], e[:, 1].astype(np.int64) * big + e[:, 0]
            yield g, np.isin(a, b).mean() > .999


def put(raw, j, i, rows, new):
    """Writes the given rows of an accessor back."""
    a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; t = KIND[a["componentType"]]; w = new.shape[1]
    np.ndarray((a["count"], w), t, raw, v.get("byteOffset", 0) + a.get("byteOffset", 0), (v.get("byteStride", 0) or w * t().itemsize, t().itemsize))[rows] = new


def check(path, tiny=2e-8, fix=False):
    j, raw = load(path); bad = []; raw = bytearray(raw)
    for m in j["meshes"]:
        for q in m["primitives"]:
            p = read(j, raw, q["attributes"]["POSITION"]).astype(float); f = read(j, raw, q["indices"]).reshape(-1, 3).astype(int)
            for g, closed in parts(p, f):
                v = p[f[g]]; c = v.mean((0, 1)); v = v - c
                vol = np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2])).sum() / 6
                if closed and vol < -tiny:
                    bad.append((m["name"], j["materials"][q["material"]]["name"] if "material" in q else "-", len(g), c, np.ptp(v.reshape(-1, 3), axis=0), vol))
                    if fix:
                        a = j["accessors"][q["indices"]]; b = j["bufferViews"][a["bufferView"]]
                        flat = np.ndarray((a["count"] // 3, 3), KIND[a["componentType"]], raw, b.get("byteOffset", 0) + a.get("byteOffset", 0))
                        flat[g] = flat[g][:, ::-1].copy()
                        own = np.unique(f[g]); put(raw, j, q["attributes"]["NORMAL"], own, -read(j, raw, q["attributes"]["NORMAL"])[own])
    if fix and bad:
        d = open(path, "rb").read()
        open(path, "wb").write(d[:len(d) - len(raw)] + raw)
    return bad


if __name__ == "__main__":
    fix = "--fix" in sys.argv
    for path in [a for a in sys.argv[1:] if a != "--fix"]:
        bad = check(path, fix=fix)
        print(path, "parts inside out:", len(bad))
        for n, mt, k, c, s, vol in sorted(bad, key=lambda b: b[5])[:40]:
            print("   %-28s %-18s %4d tris at %s size %s" % (n, mt, k, np.round(c, 3), np.round(s, 3)))

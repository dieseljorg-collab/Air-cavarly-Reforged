"""Builds models/oilfield/pump_jack.glb and storage_tanks.glb from the two Sketchfab downloads
(licences in models/licenses/): python3 tools/oilfield/build_oilfield.py <pump jack dir> <tanks dir>

The pump jack comes as one mesh. Its loose pieces are sorted into the parts that move, each a node
of its own with its origin on its pivot (scripts/world/pump_jack.gd drives them):
  Base, Beam (walking beam and horse head, on the bearing), Crank (counterweights, on the gearbox
  shaft), Pitman (the two arms, hanging from the crank pin), Rod (polished rod and its clamp).
The tanks are sorted into BigTank, Spheres and Separator, each standing on the origin and joined to
one mesh per material. Textures are scaled down for phones. Needs numpy, scipy and Pillow."""
import io, json, os, struct, sys
import numpy as np
from PIL import Image
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "models", "oilfield")
COMP = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

# pump jack, in the download's metres: the middle of the bearing and of the gearbox shaft, and the
# crank pin and equalizer end of the pitman arms as modelled
SCALE = 1.7                                  # the download is a 4.7 m toy; these are 8 m tall
BEARING = np.array([2.5, 3.41, 1.0])
SHAFT = np.array([4.03, 1.71, 1.0])
PIN = np.array([3.95, 1.72, 1.0])
GROUND = 0.99


def load(folder):
    g = json.load(open(os.path.join(folder, "scene.gltf")))
    raw = open(os.path.join(folder, "scene.bin"), "rb").read()

    def acc(i):
        a = g["accessors"][i]
        v = g["bufferViews"][a["bufferView"]]
        w, t = WIDTH[a["type"]], np.dtype(COMP[a["componentType"]])
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", w * t.itemsize)
        rows = np.lib.stride_tricks.as_strided(np.frombuffer(raw, np.uint8, offset=off)[:step * (a["count"] - 1) + w * t.itemsize],
                                               (a["count"], w * t.itemsize), (step, 1))
        return np.ascontiguousarray(rows).view(t).reshape(a["count"], w)

    parts = []

    def walk(i, m):
        n = g["nodes"][i]
        if "matrix" in n:
            m = m @ np.array(n["matrix"], float).reshape(4, 4).T
        for p in g["meshes"][n["mesh"]]["primitives"] if "mesh" in n else []:
            at = p["attributes"]
            nm = np.linalg.inv(m[:3, :3]).T
            nor = acc(at["NORMAL"]) @ nm.T
            parts.append({"name": n["name"], "mat": p["material"],
                          "v": acc(at["POSITION"]) @ m[:3, :3].T + m[:3, 3],
                          "n": nor / np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9),
                          "uv": acc(at["TEXCOORD_0"]).copy(), "f": acc(p["indices"]).reshape(-1, 3).astype(np.int64)})
        for c in n.get("children", []):
            walk(c, m)

    for r in g["scenes"][g.get("scene", 0)]["nodes"]:
        walk(r, np.eye(4))
    return g, parts


def pick(part, faces):
    used, inv = np.unique(faces, return_inverse=True)
    return {"mat": part["mat"], "v": part["v"][used], "n": part["n"][used], "uv": part["uv"][used], "f": inv.reshape(-1, 3)}


def join(parts):
    """one mesh per material"""
    out = {}
    for p in parts:
        q = out.setdefault(p["mat"], {"mat": p["mat"], "v": [], "n": [], "uv": [], "f": [], "c": 0})
        for k in ("v", "n", "uv"):
            q[k].append(p[k])
        q["f"].append(p["f"] + q["c"])
        q["c"] += len(p["v"])
    return [{k: (np.concatenate(v) if isinstance(v, list) else v) for k, v in q.items()} for q in out.values()]


def picture(folder, g, tex, size):
    im = Image.open(os.path.join(folder, g["images"][g["textures"][tex]["source"]]["uri"])).convert("RGB")
    im.thumbnail((size, size), Image.LANCZOS)
    b = io.BytesIO()
    im.save(b, "JPEG", quality=86)
    return b.getvalue()


def write(path, folder, g, nodes, mats):
    """nodes: [name, [meshes], translation]; mats: material index -> (colour px, normal px, metal, rough)"""
    blob, views, accs = bytearray(), [], []

    def view(data, target=None):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)} | ({"target": target} if target else {}))
        blob.extend(data)
        return len(views) - 1

    def acc(a, kind, comp, target):
        d = {"bufferView": view(a.tobytes(), target), "componentType": comp, "count": len(a), "type": kind}
        if kind == "VEC3":
            d |= {"min": a.min(0).tolist(), "max": a.max(0).tolist()}
        accs.append(d)
        return len(accs) - 1

    out = {"asset": {"version": "2.0", "generator": "build_oilfield.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
           "nodes": [], "meshes": [], "materials": [], "textures": [], "images": []}

    def texture(data):
        out["images"].append({"mimeType": "image/jpeg", "name": "tex%d" % len(out["images"]), "bufferView": view(data)})
        out["textures"].append({"source": len(out["images"]) - 1})
        return {"index": len(out["textures"]) - 1}

    index = {}
    for m, (cs, ns, metal, rough) in mats.items():
        src = g["materials"][m]
        d = {"name": src["name"], "pbrMetallicRoughness": {"metallicFactor": metal, "roughnessFactor": rough,
             "baseColorTexture": texture(picture(folder, g, src["pbrMetallicRoughness"]["baseColorTexture"]["index"], cs))}}
        if ns and "normalTexture" in src:
            d["normalTexture"] = texture(picture(folder, g, src["normalTexture"]["index"], ns))
        index[m] = len(out["materials"])
        out["materials"].append(d)
    tris = 0
    for name, meshes, at in nodes:
        prims = []
        for q in meshes:
            tris += len(q["f"])
            prims.append({"material": index[q["mat"]], "indices": acc(q["f"].astype(np.uint16).ravel(), "SCALAR", 5123, 34963),
                          "attributes": {"POSITION": acc(q["v"].astype(np.float32), "VEC3", 5126, 34962),
                                         "NORMAL": acc(q["n"].astype(np.float32), "VEC3", 5126, 34962),
                                         "TEXCOORD_0": acc(q["uv"].astype(np.float32), "VEC2", 5126, 34962)}})
        out["meshes"].append({"name": name, "primitives": prims})
        out["nodes"].append({"name": name, "mesh": len(out["meshes"]) - 1, "translation": [float(x) for x in at]})
    out |= {"bufferViews": views, "accessors": accs, "buffers": [{"byteLength": len(blob)}]}
    js = json.dumps(out, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js
                + struct.pack("<II", len(blob), 0x004E4942) + blob)
    print(os.path.normpath(path), "%d triangles, %d KB" % (tris, os.path.getsize(path) // 1024))


def pump_jack(folder):
    g, parts = load(folder)
    p = parts[0]
    # loose pieces: triangles that share a corner position
    _, weld = np.unique(np.round(p["v"], 5), axis=0, return_inverse=True)
    weld = weld.ravel()
    e = weld[p["f"]]
    a, b = np.concatenate([e[:, 0], e[:, 1]]), np.concatenate([e[:, 1], e[:, 2]])
    _, label = connected_components(coo_matrix((np.ones(len(a)), (a, b)), shape=(weld.max() + 1,) * 2), False)
    groups = {k: [] for k in ("Base", "Beam", "Crank", "Pitman", "Rod")}
    for c in np.unique(label[e[:, 0]]):
        f = p["f"][label[e[:, 0]] == c]
        q = p["v"][f].reshape(-1, 3)
        lo, hi = q.min(0), q.max(0)
        mid = (lo + hi) / 2
        width = (hi - lo)[2]
        if hi[0] < 0.75 and hi[1] < 2.85:                      # the wellhead; its thin top is the rod
            thin = p["v"][f][:, :, 1].max(1) > 1.95
            groups["Rod"].append(pick(p, f[thin]))
            groups["Base"].append(pick(p, f[~thin]))
        elif hi[1] < 2.95 and hi[0] < 0.5:                      # the clamp on the rod
            groups["Rod"].append(pick(p, f))
        elif hi[1] > 5.0 and width < 0.14 and lo[1] < 3.0 or 0.05 < width < 0.14 and lo[1] > 3.45 and abs(mid[2] - 1.0) < 0.03:
            # the two bridles: only what lies on the horse head turns with it, the rest hangs (Cable)
            f = f[p["v"][f][:, :, 1].min(1) > 3.6]
            groups["Beam"].append(pick(p, f))
        elif mid[1] > 3.9 or (lo[1] > 2.6 and mid[0] > 2.45 and mid[1] < 3.0) or (mid[0] < 2.6 and hi[1] > 4.5):
            groups["Beam"].append(pick(p, f))
        elif width > 1.0 or (hi[0] - lo[0]) < 0.3 and mid[0] < 3 or mid[0] < 2.7:
            groups["Base"].append(pick(p, f))
        elif mid[1] > 2.1 or hi[1] < 1.8 and (hi[0] - lo[0]) < 0.1:
            groups["Pitman"].append(pick(p, f))
        elif width < 0.1:
            groups["Crank"].append(pick(p, f))
        else:
            groups["Base"].append(pick(p, f))
    base = np.array([0.0, GROUND, 0.0])
    middle = np.array([BEARING[0], 0.0, BEARING[2]])
    origin = {"Base": base + middle, "Beam": BEARING, "Crank": SHAFT, "Pitman": PIN, "Rod": np.array([0.31, GROUND, 1.0])}
    nodes = []
    for name, lst in groups.items():
        for q in lst:
            if name == "Rod":                                   # reaches down into the wellhead at the top of the stroke
                low = q["v"][:, 1] < 1.95
                q["v"][low, 1] = 1.0
            q["v"] = (q["v"] - origin[name]) * SCALE
        nodes.append([name, join(lst), (origin[name] - base - middle) * SCALE])
        print("  ", name, len(lst), "pieces")
    write(os.path.join(OUT, "pump_jack.glb"), folder, g, nodes, {0: (1024, 512, 0.25, 0.65)})


def tanks(folder):
    g, parts = load(folder)
    groups = {"BigTank": [], "Spheres": [], "Separator": []}
    for p in parts:
        lo, hi = p["v"].min(0), p["v"].max(0)
        if p["mat"] == 3:
            p["mat"] = 0
        groups["Separator" if lo[2] > -5 and lo[0] > -5 else "BigTank" if lo[2] > -10 else "Spheres"].append(p)
    nodes = []
    for name, lst in groups.items():
        every = np.concatenate([p["v"] for p in lst])
        c = (every.min(0) + every.max(0)) / 2
        c[1] = 0.0
        for p in lst:
            p["v"] = p["v"] - c
        print("  ", name, "size", np.round(every.max(0) - every.min(0), 1))
        nodes.append([name, join(lst), [0, 0, 0]])
    write(os.path.join(OUT, "storage_tanks.glb"), folder, g, nodes,
          {0: (512, 256, 0.3, 0.7), 1: (1024, 512, 0.2, 0.75), 2: (512, 256, 0.0, 0.85), 4: (1024, 512, 0.15, 0.8)})


pump_jack(sys.argv[1])
tanks(sys.argv[2])

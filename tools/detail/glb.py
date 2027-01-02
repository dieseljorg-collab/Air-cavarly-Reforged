"""Reads a .glb as the game sees it (metres, y up, every part at rest): numpy arrays, no Blender."""
import io
import json
import struct

import numpy as np

TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


OWN = ("A10_Front", "A10_Glass", "A10_Canopy_Hinge", "A10_NoseDoor_Hinge", "A10_Windscreen", "LB_MH6", "LB_AH6", "Gz_DoorGuns", "Gz_Bench")


class Glb:
    def __init__(self, path):
        d = open(path, "rb").read()
        n = struct.unpack("<I", d[12:16])[0]
        self.j, self.bin = json.loads(d[20:20 + n]), d[28 + n:]
        self.nodes, self.mats = self.j["nodes"], self.j.get("materials", [])
        self.parent = {c: i for i, q in enumerate(self.nodes) for c in q.get("children", [])}
        self.moved = {c["target"]["node"] for a in self.j.get("animations", []) for c in a["channels"]}
        # parts the game hides on their own (the pilot's view, a variant): what sits on them must go with them
        self.moved |= {i for i, q in enumerate(self.nodes) if q["name"] in OWN}
        self._world, self._img = {}, {}

    def read(self, k):
        a = self.j["accessors"][k]
        v = self.j["bufferViews"][a["bufferView"]]
        t, w = np.dtype(TYPES[a["componentType"]]), WIDE[a["type"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", 0) or t.itemsize * w
        raw = np.frombuffer(self.bin, np.uint8, count=step * (a["count"] - 1) + t.itemsize * w, offset=at)
        raw = np.lib.stride_tricks.as_strided(raw, (a["count"], t.itemsize * w), (step, 1))
        out = np.frombuffer(raw.tobytes(), t).reshape(a["count"], w)
        if a.get("normalized"):
            out = out.astype(np.float32) / np.iinfo(t).max
        return out

    def local(self, i):
        q = self.nodes[i]
        if "matrix" in q:
            return np.array(q["matrix"], float).reshape(4, 4).T
        x, y, z, w = q.get("rotation", (0, 0, 0, 1))
        m = np.eye(4)
        m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                              [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(q.get("scale", (1, 1, 1)))
        m[:3, 3] = q.get("translation", (0, 0, 0))
        return m

    def world(self, i):
        if i not in self._world:
            self._world[i] = self.world(self.parent[i]) @ self.local(i) if i in self.parent else self.local(i)
        return self._world[i]

    def chain(self, i):
        out = [i]
        while out[-1] in self.parent:
            out.append(self.parent[out[-1]])
        return out

    def mover(self, i):
        """The nearest part up the tree that an animation moves, -1 for the airframe."""
        return next((k for k in self.chain(i) if k in self.moved), -1)

    def parts(self):
        """(node, material, points, normals, uvs, triangles) of everything that is not skinned, in the model's frame."""
        for i, q in enumerate(self.nodes):
            if "mesh" not in q or "skin" in q:
                continue
            m = self.world(i)
            nm = np.linalg.inv(m[:3, :3]).T
            for p in self.j["meshes"][q["mesh"]]["primitives"]:
                if p.get("mode", 4) != 4 or "material" not in p:
                    continue
                v = self.read(p["attributes"]["POSITION"]).astype(float) @ m[:3, :3].T + m[:3, 3]
                n = self.read(p["attributes"]["NORMAL"]).astype(float) @ nm.T
                n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
                uv = self.read(p["attributes"]["TEXCOORD_0"]) if "TEXCOORD_0" in p["attributes"] else np.zeros((len(v), 2))
                yield i, p["material"], v, n, uv, self.read(p["indices"]).reshape(-1, 3).astype(int)

    def image(self, ref):
        from PIL import Image
        if ref is None:
            return None
        t = self.j["textures"][ref["index"]]
        s = t.get("source", t.get("extensions", {}).get("EXT_texture_webp", {}).get("source"))
        if s not in self._img:
            v = self.j["bufferViews"][self.j["images"][s]["bufferView"]]
            at = v.get("byteOffset", 0)
            self._img[s] = np.asarray(Image.open(io.BytesIO(self.bin[at:at + v["byteLength"]])).convert("RGB")).astype(float) / 255
        return self._img[s]

    def sample(self, mat, uv, which="colour"):
        """A material's colour (sRGB) or (occlusion, roughness, metalness) at a texture place."""
        m = self.mats[mat].get("pbrMetallicRoughness", {})
        img = self.image(m.get("baseColorTexture" if which == "colour" else "metallicRoughnessTexture"))
        if which == "colour":
            f = np.array(m.get("baseColorFactor", (1, 1, 1, 1))[:3])
            f = np.where(f <= .0031308, f * 12.92, 1.055 * np.maximum(f, 1e-9) ** (1 / 2.4) - .055)
        else:
            f = np.array((1, m.get("roughnessFactor", 1), m.get("metallicFactor", 1)))
        if img is None:
            return f
        h, w = img.shape[:2]
        return img[int(uv[1] % 1 * h) % h, int(uv[0] % 1 * w) % w] * f

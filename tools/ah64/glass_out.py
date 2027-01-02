"""Turns the Apache's canopy panes that look inwards the right way out, in place in models/ah64.glb, so that the glass can be
drawn from one side only: python tools/ah64/glass_out.py (safe to run again)."""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "detail"))
from build import panes          # noqa: E402
from glb import TYPES, Glb       # noqa: E402

F = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "models", "ah64.glb")
g = Glb(F)
d = bytearray(open(F, "rb").read())
base = len(d) - len(g.bin)
for i, q in enumerate(g.nodes):
    for p in g.j["meshes"][q["mesh"]]["primitives"] if "mesh" in q else []:
        if "Glass" not in g.mats[p["material"]]["name"] or "BlastShield" in g.mats[p["material"]]["name"]:
            continue
        m = g.world(i)
        v = g.read(p["attributes"]["POSITION"]) @ m[:3, :3].T + m[:3, 3]
        t = g.read(p["indices"]).reshape(-1, 3).astype(int)
        n = g.read(p["attributes"]["NORMAL"]).copy()
        fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        mid = v[t].mean(1)
        out = mid - np.stack([mid[:, 0] * 0, mid[:, 1] * 0 + 2.2, np.clip(mid[:, 2], -2.2, -.6)], 1)
        own = np.array(panes(v, t))
        done = dropped = 0
        area = np.linalg.norm(fn, axis=1)
        inward = np.einsum("ij,ij->i", fn, out) < 0
        for k in np.unique(own):
            s = own == k
            c = mid[s].mean(0)
            if abs(c[0]) > 1 or c[2] > .5 or not (s & inward).any():
                continue
            a, b = area[s & inward].sum(), area[s & ~inward].sum()
            w = np.flatnonzero(s & inward)
            if abs(a - b) < .2 * b:                 # the same pane once more for the inside: not needed, the glass draws both
                t[w, 1:] = t[w, :1]
                dropped += len(w)
            else:
                t[w] = t[w][:, ::-1]
                done += len(w)
        f = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        near = np.abs(mid[:, 0]) < 1
        want = np.zeros_like(n)
        for c in range(3):
            np.add.at(want, t[near][:, c], f[near])
        n[np.einsum("ij,ij->i", n @ m[:3, :3].T, want) < 0] *= -1
        for acc, arr in ((p["indices"], t.reshape(-1, 1)), (p["attributes"]["NORMAL"], n)):
            a = g.j["accessors"][acc]
            b = g.j["bufferViews"][a["bufferView"]]
            assert not b.get("byteStride") or b["byteStride"] == 12 and acc != p["indices"]
            raw = arr.astype(TYPES[a["componentType"]]).tobytes()
            at = base + b.get("byteOffset", 0) + a.get("byteOffset", 0)
            d[at:at + len(raw)] = raw
        print(q["name"], "turned", done, "dropped", dropped, "of", len(t))
open(F, "wb").write(d)

"""Finds switches, lamps and needles that the pilot cannot see because something stands before them: a panel that ran in
behind another one, a wall in front of a lever.
python tools/pits/hidden.py models/pits/su17.glb data/cockpits/full/su17.json hull.bin [eye2x,y,z] -> parts of which hardly
anything shows. hull.bin: 32 bit floats, the pilot's eye and then the aircraft's own triangles (without glass and plain cockpit)."""
import json, os, sys
import bpy  # noqa: F401  (brings mathutils)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from inside_out import load, read


def look(glb, table, hull, more=()):
    j, raw = load(glb); T, I = [], []
    for m in j["meshes"]:
        if m["name"] in ("glass", "hud"):
            continue
        for q in m["primitives"]:
            at = q["attributes"]; f = read(j, raw, q["indices"]).reshape(-1, 3).astype(int)
            T.append(read(j, raw, at["POSITION"])[f]); I.append(np.round(read(j, raw, at["TEXCOORD_1"])[f[:, 0], 0]).astype(int))
    h = np.fromfile(hull, np.float32); eye = h[:3].astype(float); h = h[3:].reshape(-1, 3, 3)
    T = np.concatenate(T + [h]).astype(float); I = np.concatenate(I + [np.full(len(h), -1)])
    N = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); area = np.linalg.norm(N, axis=1); ok = area > 1e-12
    T, N, I, area = T[ok], N[ok] / area[ok][:, None], I[ok], area[ok]
    tree = BVHTree.FromPolygons(T.reshape(-1, 3).tolist(), np.arange(len(T) * 3).reshape(-1, 3).tolist())
    eyes = [eye + np.array(d) for d in ((0, 0, 0), (-.06, .02, -.04), (.06, .02, -.04), *more)]
    out = []
    for k, r in enumerate(json.load(open(table))["items"], 1):
        mine = np.flatnonzero(I == k)
        if not len(mine):
            continue
        mine = mine[np.argsort(-area[mine])[:60]]; C = T[mine].mean(1); best, who, gap = 0, {}, []
        for e in eyes:
            d = C - e; far = np.linalg.norm(d, axis=1); d /= far[:, None]; front = np.einsum("ij,ij->i", d, N[mine]) < -.05
            seen = 0.0; all_ = area[mine][front].sum() + 1e-12
            for c, u, L, a in zip(C[front], d[front], far[front], area[mine][front]):
                o = Vector(e); g = 0.0
                while True:                              # past the backs of sheets, which the game does not draw
                    p, _, t, s = tree.ray_cast(o, Vector(u), L - g + .01)
                    if p is None:
                        t = -1; break
                    if N[t] @ u < 0:
                        break
                    o = p + Vector(u) * 1e-5; g += s + 1e-5
                if t < 0 or I[t] == k:
                    seen += a
                else:
                    who[int(I[t])] = who.get(int(I[t]), 0) + 1; gap.append((L - g - s, *(np.array(p) - eye)))
            best = max(best, seen / all_)
        out.append((best, r, who, np.median(gap, 0) if gap else np.zeros(4)))
    return out


if __name__ == "__main__":
    more = [tuple(float(x) for x in a.split(",")) for a in sys.argv[4:]]
    res = look(*sys.argv[1:4], more); items = json.load(open(sys.argv[2]))["items"]
    name = lambda k: "aircraft" if k < 0 else "housing" if not k else items[k - 1]["id"]            # noqa: E731
    for best, r, who, gap in sorted(res, key=lambda q: q[0]):
        if best < .3:
            print("  %3d %%  %-12s %-9s %-46s behind %s, %.0f mm before it, %.2f %.2f %.2f from the eye" % (best * 100, r["id"], r["kind"], r["name"][:46], ", ".join(name(k) for k in sorted(who, key=who.get, reverse=True)[:3]), gap[0] * 1000, *gap[1:]))

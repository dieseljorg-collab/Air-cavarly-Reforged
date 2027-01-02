"""Finds where the screws of an aircraft go: in a row round every pane, seated flat on the frame that holds it, on the
outside and towards the pilot. Nothing is typed in: the edge of each pane is followed, the frame beside it is felt for
with rays, and a screw is set only where its whole head lies on flat metal."""
import bpy  # noqa: F401  (brings mathutils)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from glb import Glb

NOT_FRAME = ("Pilot", "Gunner", "Crew", "Seat", "Missile", "Rotor", "Blade", "Bomb", "Pod", "Rocket", "Troop", "Wiper", "Gun", "Sight", "Hud", "HUD", "Cyclic", "Collective", "Stick",
             "Pedal", "Screen", "Panel_", "Dash", "Load", "Tank", "PitPanel", "PitScreens", "_Pit")
NOT_PANE = ("Missile", "Sight", "Hud", "Light", "Nvg", "Flir", "Bomb")


def is_glass(name):
    return "Glass" in name and "Hud" not in name and "BlastShield" not in name


class Skin:
    """All the metal of an aircraft, to shoot rays at. `flat`: how far the metal may fall away under a head (m)."""
    flat = .0011

    def __init__(self, g):
        self.g, vs, fs, self.tri = g, [], [], []
        n0 = 0
        for i, m, v, n, uv, t in g.parts():
            names = g.nodes[i]["name"]
            if is_glass(g.mats[m]["name"]) or g.mats[m].get("alphaMode") in ("BLEND", "MASK") or any(s in names for s in NOT_FRAME):
                continue
            vs.append(v)
            fs.append(t + n0)
            self.tri += [(i, m, uv[q]) for q in t]
            n0 += len(v)
        self.v, self.f = np.concatenate(vs), np.concatenate(fs)
        self.tree = BVHTree.FromPolygons(self.v.tolist(), self.f.tolist(), all_triangles=True)

    def hit(self, p, d, far):
        q, n, k, dist = self.tree.ray_cast(Vector(p), Vector(d), far)
        if q is None:
            return None
        n = np.array(n)
        return np.array(q), n if n @ d < 0 else -n, k, dist

    def colour(self, p, k, which="colour"):
        a, b, c = self.v[self.f[k]]
        w = np.linalg.lstsq(np.array([a, b, c]).T @ np.eye(3), p, rcond=None)[0] if abs(np.linalg.det(np.array([a, b, c]))) > 1e-9 else np.ones(3) / 3
        w = np.clip(w, 0, 1); w /= max(w.sum(), 1e-9)
        i, m, uv = self.tri[k]
        return self.g.sample(m, w @ uv, which)

    def seat(self, p, n, r, up=.05, down=.035):
        """Shoots down at p: where a head of radius r lies flat (point, normal, triangle), else None."""
        h = self.hit(p + n * up, -n, up + down)
        if h is None or h[1] @ n < .72:
            return None
        q, m, k, _ = h
        x = np.cross(m, (0, 0, 1) if abs(m[2]) < .9 else (1, 0, 0)); x /= np.linalg.norm(x)
        y = np.cross(m, x)
        for j in range(6):
            a = j * np.pi / 3
            e = self.hit(q + (x * np.cos(a) + y * np.sin(a)) * r + m * .012, -m, .0145)
            if e is None or abs(e[3] - .012) > self.flat or e[1] @ m < .86 - (self.flat - .0011) * 120:
                return None
        return q, m, k


def loops(v, n, t):
    """The edges of the panes: [(points, which way is out of the pane, normals)], points about 5 mm apart."""
    _, first, w = np.unique(np.round(v, 4), axis=0, return_index=True, return_inverse=True)
    w = w.reshape(-1)
    v, q = v[first], w[t]
    q = q[(q[:, 0] != q[:, 1]) & (q[:, 1] != q[:, 2]) & (q[:, 0] != q[:, 2])]
    fn = np.cross(v[q[:, 1]] - v[q[:, 0]], v[q[:, 2]] - v[q[:, 0]])
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    edges = {}
    for k, tri in enumerate(q):
        for a, b in ((0, 1), (1, 2), (2, 0)):
            edges.setdefault((min(tri[a], tri[b]), max(tri[a], tri[b])), []).append(k)
    border = {}
    solid = not any(len(f) == 1 for f in edges.values())
    for e, f in edges.items():
        if len(f) == 1:
            border[e] = f[0]
        elif solid and len(f) == 2 and fn[f[0]] @ fn[f[1]] < .5:      # a thick pane: the sharp edges of its bigger faces
            ar = [np.linalg.norm(np.cross(v[q[k][1]] - v[q[k][0]], v[q[k][2]] - v[q[k][0]])) for k in f]
            border[e] = f[int(np.argmax(ar))]
    nxt = {}
    for a, b in border:
        nxt.setdefault(a, []).append(b)
        nxt.setdefault(b, []).append(a)
    left, out = set(border), []
    while left:
        a, b = left.pop()
        line = [a, b]
        for _ in range(2):
            while True:
                e = [(c, (min(line[-1], c), max(line[-1], c))) for c in nxt[line[-1]]]
                e = [(c, k) for c, k in e if k in left]
                if not e:
                    break
                left.discard(e[0][1])
                line.append(e[0][0])
            line.reverse()
        pts, outs, nrm = [], [], []
        for a, b in zip(line, line[1:]):
            k = border[(min(a, b), max(a, b))]
            far = next(c for c in q[k] if c not in (a, b))
            d = v[b] - v[a]
            L = np.linalg.norm(d)
            o = np.cross(d / L, fn[k])
            if o @ (v[far] - v[a]) > 0:
                o = -o
            m = max(1, int(round(L / .005)))
            for i in range(m):
                pts.append(v[a] + d * (i + .5) / m); outs.append(o); nrm.append(fn[k])
        out.append([np.array(x) for x in (pts, outs, nrm)])
    return out


def soft(a, k):
    """Running mean along a line, so that the row does not jump at the pane's corners."""
    if len(a) < 2 * k + 1:
        return a
    p = np.concatenate([a[:1].repeat(k, 0), a, a[-1:].repeat(k, 0)])
    c = np.cumsum(np.concatenate([np.zeros((1, 3)), p]), 0)
    m = (c[2 * k + 1:] - c[:-2 * k - 1]) / (2 * k + 1)
    return m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)


def round_panes(g, skin, centre, step=.045, r=.0062, inside=True, outside=True, start=.004):
    """[(point, normal, triangle it sits on, is it inside)]"""
    got, taken = [], {}

    def free(p, gap):
        c = tuple(np.floor(p / .03).astype(int))
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for q in taken.get((c[0] + dx, c[1] + dy, c[2] + dz), ()):
                        if np.linalg.norm(q - p) < gap:
                            return False
        return True

    for i, m, v, n, uv, t in g.parts():
        nm = g.nodes[i]["name"]
        if not is_glass(g.mats[m]["name"]) or any(s in nm for s in NOT_PANE):
            continue
        for pts, outs, nrm in loops(v, n, t):
            length = len(pts) * .005
            if length < .35:
                continue
            # which side of the pane is the sky
            mid = pts.mean(0)
            if np.mean([a @ (b - (centre[0] if abs(b[0]) < .25 else 0, centre[1], np.clip(b[2], centre[2] - .2, centre[2] + 9))) for a, b in zip(nrm[::7], pts[::7])]) < 0:
                nrm = -nrm
            outs, nrm = soft(outs, 5), soft(nrm, 5)
            count = max(4, int(round(length / step)))
            at = ((np.arange(count) + .5) * len(pts) / count).astype(int)
            for side in ((1,) if outside else ()) + ((-1,) if inside else ()):
                best = []
                for k in at:
                    p, o, w = pts[k], outs[k], nrm[k] * side
                    run = []
                    for d in np.arange(start, .050, .003):
                        if skin.seat(p + o * d, w, r + .0015) is not None:
                            run.append(d)
                        elif run:
                            break
                    best.append(run[0] + min((run[-1] - run[0]) / 2, .010) if run else np.nan)
                best = np.array(best)
                for c, k in enumerate(at):
                    near = best[[j % count for j in range(c - 3, c + 4)]]
                    if np.isnan(near).sum() > 3 or np.isnan(best[c]):       # no lone screws
                        continue
                    p, o, w = pts[k], outs[k], nrm[k] * side
                    s = None
                    for d in (float(np.nanmedian(near)), best[c]):
                        s = s or skin.seat(p + o * d, w, r + .001)
                    if s is None or not free(s[0], step * .62):
                        continue
                    taken.setdefault(tuple(np.floor(s[0] / .03).astype(int)), []).append(s[0])
                    got.append((s[0], s[1], s[2], side < 0))
    return got


if __name__ == "__main__":
    import sys
    import time
    for a in sys.argv[1:]:
        t0 = time.time()
        g = Glb("models/%s.glb" % a)
        s = Skin(g)
        q = round_panes(g, s, np.array((0, 1.5, -2.0)))
        print(a, "out", sum(not x[3] for x in q), "in", sum(x[3] for x in q), "%.0f s" % (time.time() - t0))

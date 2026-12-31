"""A small mesh builder: plain Python in, one GLB out. Every corner carries what the cockpit's
shader needs: which moving part it belongs to, roughness, metal and which lighting circuit.

Frame while modelling: x right, y forward, z up, metres. Written out in Godot's (x, z, -y).
"""
import json
import math
import struct
import numpy as np


def eye():
    return np.eye(4)


def move(x, y, z):
    m = np.eye(4); m[:3, 3] = (x, y, z); return m


def turn(axis, deg):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    x, y, z = np.array(axis, float) / np.linalg.norm(axis)
    m = np.eye(4)
    m[:3, :3] = [[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                 [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                 [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]]
    return m


def lin(c):
    return tuple(((v / 255 + .055) / 1.055) ** 2.4 if v > 10 else v / 255 / 12.92 for v in c)


def inward(V, T):
    """Is this a closed part (every edge has a neighbour) that is inside out?"""
    if len(T) < 4:
        return False
    v = V[T] - V[T].mean((0, 1))
    if np.einsum("ij,ij->i", v[:, 0], np.cross(v[:, 1], v[:, 2])).sum() >= 0:
        return False
    at = np.unique(np.round(V, 6), axis=0, return_inverse=True)[1].reshape(-1)[T]
    e = np.concatenate([at[:, [0, 1]], at[:, [1, 2]], at[:, [2, 0]]]); e = e[e[:, 0] != e[:, 1]]
    big = int(at.max()) + 1
    return bool(np.isin(e[:, 0] * big + e[:, 1], e[:, 1] * big + e[:, 0]).all())


class Geo:
    def __init__(self, mats, white):
        self.mats, self.white = mats, white
        self.out = {}                 # surface -> list of arrays
        self.mx = eye()
        self.item = 0
        self.home = 0                 # the moving part everything without a number of its own rides on
        self.tris = 0
        self.coarse = 1.0             # below 1: rounder things get fewer sides

    def add(self, verts, faces, mat, smooth=40.0, uv=None, col=None):
        """uv: one (u, v) per vertex. smooth: degrees below which neighbours share a normal."""
        surf, c, rough, metal, cls = self.mats[mat]
        c = lin(col or c)
        V = np.asarray(verts, float)
        V = (self.mx[:3, :3] @ V.T).T + self.mx[:3, 3]
        flip = np.linalg.det(self.mx[:3, :3]) < 0
        tri, fid = [], []
        for k, f in enumerate(faces):
            f = tuple(reversed(f)) if flip else tuple(f)
            for j in range(1, len(f) - 1):
                tri.append((f[0], f[j], f[j + 1])); fid.append(k)
        if not tri:
            return
        T = np.array(tri)
        N = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        area = np.linalg.norm(N, axis=1)
        keep = area > 1e-13
        T, N, area = T[keep], N[keep], area[keep]
        if inward(V, T):                                  # a closed part whose faces look inward: turned the right way out
            T, N = T[:, ::-1], -N
        F = N / area[:, None]
        corner = np.repeat(F[:, None], 3, 1)
        if smooth > 0:
            at = {}
            key = [tuple(q) for q in np.round(V * 1e6).astype(np.int64)]
            for t in range(len(T)):
                for i in T[t]:
                    at.setdefault(key[i], []).append(t)
            lim = math.cos(math.radians(smooth))
            for t in range(len(T)):
                for c3 in range(3):
                    near = at[key[T[t, c3]]]
                    if len(near) > 1:
                        near = np.array(near)
                        near = near[F[near] @ F[t] > lim]
                        s = N[near].sum(0)
                        corner[t, c3] = s / (np.linalg.norm(s) + 1e-20)
        P = V[T].reshape(-1, 3)
        n = len(P)
        U = np.asarray(uv, float)[T].reshape(-1, 2) if uv is not None else np.tile(self.white, (n, 1))
        self.out.setdefault(surf, []).append(np.hstack([P, corner.reshape(-1, 3), U, np.tile((*c, metal), (n, 1)),
                                                        np.tile((self.item or self.home, cls + min(rough, .98)), (n, 1))]))
        self.tris += len(T)

    # --- shapes, in the current frame ---------------------------------------------------------------
    def box(self, c, s, mat, bevel=0.0, **kw):
        x, y, z = (q / 2 for q in s)
        b = min(bevel, x * .9, y * .9, z * .9)
        if b <= 0:
            v = [(i * x + c[0], j * y + c[1], k * z + c[2]) for k in (-1, 1) for j in (-1, 1) for i in (-1, 1)]
            return self.add(v, [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)], mat, 0, **kw)
        ring = lambda X, Y, Z: [(X - b, -Y, Z), (X, -Y + b, Z), (X, Y - b, Z), (X - b, Y, Z), (-X + b, Y, Z), (-X, Y - b, Z), (-X, -Y + b, Z), (-X + b, -Y, Z)]
        rs = [ring(x - b, y - b, -z), ring(x, y, -z + b), ring(x, y, z - b), ring(x - b, y - b, z)]
        self.loft([[(p[0] + c[0], p[1] + c[1], p[2] + c[2]) for p in r] for r in rs], mat, 20, **kw)

    def loft(self, rings, mat, smooth=40.0, cap=(True, True), close=True, uv=None, col=None, flip=False):
        n = len(rings[0])
        v = [p for r in rings for p in r]
        f = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rings) - 1) for i in range(n if close else n - 1)]
        if cap[0]:
            f.append(tuple(range(n - 1, -1, -1)))
        if cap[1]:
            f.append(tuple((len(rings) - 1) * n + i for i in range(n)))
        if flip:
            f = [tuple(reversed(q)) for q in f]
        self.add(v, f, mat, smooth, uv, col)

    def lathe(self, prof, mat, at=(0, 0, 0), seg=16, axis="z", smooth=40.0, cap=(False, True), col=None, sx=1.0):
        """(radius, height) pairs from the bottom up, spun round `axis`."""
        if self.coarse < 1:
            seg = max(6, round(seg * self.coarse), min(seg, getattr(self, "fine", 0)) if seg >= 28 else 0)      # fine: big rims stay this round

        def q(r, h, a):
            x, y = r * math.cos(a) * sx, r * math.sin(a)
            p = {"z": (x, y, h), "x": (h, x, y), "y": (y, h, x)}[axis]
            return tuple(p[i] + at[i] for i in range(3))
        self.loft([[q(max(r, 1e-6), h, math.tau * (i + .5) / seg) for i in range(seg)] for r, h in prof], mat, smooth, cap, col=col)

    def tube(self, pts, r, mat, seg=8, close=False, cap=True, col=None, flat=1.0):
        P = [np.array(p, float) for p in pts]
        n, rings, last = len(P), [], None
        for i, p in enumerate(P):
            a, b = P[i - 1] if i or close else p, P[(i + 1) % n] if i < n - 1 or close else p
            t = b - a; t /= np.linalg.norm(t)
            if last is None:
                ref = np.array((0, 0, 1.)) if abs(t[2]) < .9 else np.array((0, 1., 0))
                u = np.cross(ref, t)
            else:
                u = last - t * (last @ t)
            u /= np.linalg.norm(u); w = np.cross(t, u); last = u
            rr = r[i] if hasattr(r, "__len__") else r
            rings.append([tuple(p + (u * math.cos(k * math.tau / seg) + w * math.sin(k * math.tau / seg) * flat) * rr) for k in range(seg)])
        if close:
            rings.append(rings[0])
        self.loft(rings, mat, 50, (cap and not close, cap and not close), col=col)

    def prism(self, poly, h0, h1, mat, holes=(), uvf=None, top=None, bottom=False, smooth=0, bevel=0.0):
        """A flat outline (counter-clockwise, in x and y) from h0 up to h1, with holes through it."""
        from mathutils.geometry import tessellate_polygon
        from mathutils import Vector
        loops = [list(poly)] + [list(h) for h in holes]
        inner = loops[0]
        if bevel:
            inner = inset(loops[0], bevel)
        flat = [inner] + loops[1:]
        pts = [p for lp in flat for p in lp]
        tr = tessellate_polygon([[Vector((p[0], p[1], 0)) for p in lp] for lp in flat])
        f = []
        for a, b, c in tr:
            A, B, C = pts[a], pts[b], pts[c]
            f.append((a, b, c) if (B[0] - A[0]) * (C[1] - A[1]) - (B[1] - A[1]) * (C[0] - A[0]) > 0 else (a, c, b))
        self.add([(p[0], p[1], h1) for p in pts], f, top or mat, 0, [uvf(*p) for p in pts] if uvf else None)
        if bottom:
            self.add([(p[0], p[1], h0) for p in pts], [tuple(reversed(q)) for q in f], mat, 0)
        for k, lp in enumerate(loops):
            n = len(lp)
            rings = [[(p[0], p[1], h0) for p in lp], [(p[0], p[1], h1 - (bevel if k == 0 else 0)) for p in lp]]
            if bevel and k == 0:
                rings.append([(p[0], p[1], h1) for p in inner])
            self.loft(rings, mat, 30 if n > 10 else smooth, (False, False), flip=k > 0)

    def quad(self, c, w, h, mat, uv=None, up=(0, 1, 0), right=(1, 0, 0), col=None):
        c, r, u = np.array(c, float), np.array(right, float) * w / 2, np.array(up, float) * h / 2
        q = uv or None
        self.add([c - r - u, c + r - u, c + r + u, c - r + u], [(0, 1, 2, 3)], mat, 0,
                 [(q[0], q[3]), (q[2], q[3]), (q[2], q[1]), (q[0], q[1])] if q else None, col)

    def disc(self, c, r, mat, uvf=None, seg=32):
        pts = [(c[0], c[1])] + [(c[0] + r * math.cos(k * math.tau / seg), c[1] + r * math.sin(k * math.tau / seg)) for k in range(seg)]
        self.add([(p[0], p[1], c[2]) for p in pts], [(0, k + 1, (k + 1) % seg + 1) for k in range(seg)], mat, 0, [uvf(*p) for p in pts] if uvf else None)


def inset(poly, d):
    n, out = len(poly), []
    for i in range(n):
        a, b, c = (np.array(poly[(i + k) % n], float) for k in (-1, 0, 1))
        e, f = (b - a) / np.linalg.norm(b - a), (c - b) / np.linalg.norm(c - b)
        n1, n2 = np.array((-e[1], e[0])), np.array((-f[1], f[0]))
        m = n1 + n2
        out.append(tuple(b + m * d / max(.3, 1 + n1 @ n2)))
    return out


def circle(x, y, r, seg=28):
    return [(x + r * math.cos(k * math.tau / seg), y + r * math.sin(k * math.tau / seg)) for k in range(seg)]


def split_long(rows, limit):
    """Cut big triangles so that shading baked into corners has somewhere to live."""
    out = [rows.reshape(-1, 3, rows.shape[1])]
    for _ in range(7):
        t = out.pop()
        e = np.stack([np.linalg.norm(t[:, i, :3] - t[:, (i + 1) % 3, :3], axis=1) for i in range(3)], 1)
        big = e.max(1) > limit
        out.append(t[~big])
        if not big.any():
            break
        b, k = t[big], e[big].argmax(1)
        r = np.arange(len(b))
        A, B, C = b[r, k], b[r, (k + 1) % 3], b[r, (k + 2) % 3]
        M = (A + B) / 2
        out.append(np.concatenate([np.stack([A, M, C], 1), np.stack([M, B, C], 1)]))
    return np.concatenate(out).reshape(-1, rows.shape[1])


def write_glb(path, meshes):
    """meshes: name -> rows of (pos 3, normal 3, uv 2, colour 3 + metal, item + class.rough)."""
    blob, views, acc, js = b"", [], [], []

    def put(a, kind, target, mm=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append(dict(buffer=0, byteOffset=len(blob), byteLength=a.nbytes, target=target))
        ct = {"float32": 5126, "uint32": 5125}[a.dtype.name]
        d = dict(bufferView=len(views) - 1, componentType=ct, count=len(a), type=kind)
        if mm:
            d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(d); blob += a.tobytes()
        return len(acc) - 1

    for name, rows in meshes.items():
        rows = rows.copy()
        rows[:, 0:3] = np.stack([rows[:, 0], rows[:, 2], -rows[:, 1]], 1)
        rows[:, 3:6] = np.stack([rows[:, 3], rows[:, 5], -rows[:, 4]], 1)
        u, inv = np.unique(np.round(rows, 5), axis=0, return_inverse=True)
        u = u.astype(np.float32)
        u[:, 8:11] = np.sqrt(np.clip(u[:, 8:11], 0, 1))      # stored in 8 bits: keeps the dark paints apart (the shader squares it)
        nn = np.linalg.norm(u[:, 3:6], axis=1, keepdims=True); u[:, 3:6] /= np.maximum(nn, 1e-9)
        prim = dict(attributes=dict(POSITION=put(u[:, 0:3], "VEC3", 34962, True), NORMAL=put(u[:, 3:6], "VEC3", 34962), TEXCOORD_0=put(u[:, 6:8], "VEC2", 34962),
                                    TEXCOORD_1=put(u[:, 12:14], "VEC2", 34962), COLOR_0=put(u[:, 8:12], "VEC4", 34962)),
                    indices=put(inv.astype(np.uint32).reshape(-1), "SCALAR", 34963), material=len(js))
        js.append(dict(name=name, primitives=[prim]))
        print(f"  {name}: {len(inv) // 3} triangles, {len(u)} vertices")
    g = dict(asset=dict(version="2.0", generator="tools/a10"), scene=0, scenes=[dict(nodes=list(range(len(js))))], nodes=[dict(name=m["name"], mesh=k) for k, m in enumerate(js)],
             meshes=js, materials=[dict(name=m["name"]) for m in js], buffers=[dict(byteLength=len(blob))], bufferViews=views, accessors=acc)
    s = json.dumps(g, separators=(",", ":")).encode(); s += b" " * (-len(s) % 4); blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(s) + len(blob)) + struct.pack("<I4s", len(s), b"JSON") + s + struct.pack("<I4s", len(blob), b"BIN\0") + blob)

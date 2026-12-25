"""What our own helicopters share on top of tools/mil/mil_lib.py: parts that follow one hull's skin,
textured panels, linings, pylons, lettering. One `Own` per helicopter holds its frame, its hull loft
and its name prefix; painted skins are the objects called <prefix>_*."""
import math

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image, ImageDraw

import heli_lib as S
import mil_lib as K
import uh60_paint as UP            # Pan, Flat, font: the panel drawing kit


def rect(x, y):
    return [(x[0], y[0]), (x[1], y[0]), (x[1], y[1]), (x[0], y[1])]


def shrink(poly, g):
    """The polygon drawn in by g towards its middle (small gaps round doors)."""
    n = len(poly)
    out = []
    area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    sg = 1 if area > 0 else -1
    for i in range(n):
        p, a, c = Vector(poly[i]), Vector(poly[i - 1]), Vector(poly[(i + 1) % n])
        d1, d2 = (p - a).normalized(), (c - p).normalized()
        n1, n2 = Vector((-d1.y, d1.x)) * sg, Vector((-d2.y, d2.x)) * sg
        b = (n1 + n2) / max(1 + n1.dot(n2), .2)
        out.append(tuple(p + b * g))
    return out


def lerp_table(rows):
    """Smooth functions of the first column, one per other column."""
    xs = [r[0] for r in rows]
    fs = [K.pchip(xs, [r[k] for r in rows]) for k in range(1, len(rows[0]))]
    return lambda x: tuple(f(x) for f in fs)


class Corners:
    """Half sections with straight sides and rounded corners: stations (x, [(s, y, r), ...]) from the base's outer
    corner to the top centre line. The Loft interface that skins, cuts and paint need."""
    ARC = 4

    def __init__(self, st, inset=0.0):
        self.st = st
        X = [r[0] for r in st]
        self.x0, self.x1, self.inset = X[0], X[-1], inset
        self.k = len(st[0][1])
        self.f = [[K.pchip(X, [r[1][k][c] for r in st]) for c in range(3)] for k in range(self.k)]

    def keys(self, x):
        p = [[f(x) for f in fs] for fs in self.f]
        i = self.inset
        if not i:
            return p
        # drawn in square to each side; the closing base goes up by the same
        q = [(0.0, p[0][1])] + [(a[0], a[1]) for a in p]
        out = []
        for j in range(1, len(q)):
            a, b = Vector(q[j - 1]), Vector(q[j])
            c = Vector(q[j + 1]) if j + 1 < len(q) else Vector((-q[j - 1][0], q[j - 1][1]))
            d1, d2 = (b - a), (c - b)
            d1 = d1.normalized() if d1.length > 1e-6 else Vector((1, 0))
            d2 = d2.normalized() if d2.length > 1e-6 else d1
            n1, n2 = Vector((-d1.y, d1.x)), Vector((-d2.y, d2.x))
            m = (n1 + n2) / max(1 + n1.dot(n2), .35)
            out.append([max(b.x + m.x * i, 0.0) if j + 1 < len(q) else 0.0, b.y + m.y * i, max(p[j - 1][2] - i, .004)])
        return out

    def side(self, x, n=0):
        ks = self.keys(x)
        out = []
        q = [(-ks[0][0], ks[0][1])] + [(a[0], a[1]) for a in ks] + [(-ks[-2][0], ks[-2][1])]
        for j, (s, y, r) in enumerate(ks[:-1]):
            p, a, b = Vector((s, y)), Vector(q[j]), Vector(q[j + 2])
            da, db = a - p, b - p
            r = min(r, da.length * .48, db.length * .48)
            da, db = (v.normalized() if v.length > 1e-9 else Vector((0, 0)) for v in (da, db))
            pa, pb = p + da * r, p + db * r
            for i in range(self.ARC + 1):
                t = i / self.ARC
                w = pa * (1 - t) ** 2 + p * 2 * t * (1 - t) + pb * t * t
                out.append((w.y, max(w.x, 0.0)))
        out.append((ks[-1][1], 0.0))
        return out

    def half(self, x, y):
        pts = self.side(x)
        best = 0.0
        for (y0, s0), (y1, s1) in zip(pts, pts[1:]):
            if min(y0, y1) - 1e-9 <= y <= max(y0, y1) + 1e-9:
                t = (y - y0) / (y1 - y0) if abs(y1 - y0) > 1e-9 else 0.0
                best = max(best, s0 + (s1 - s0) * t)
        return best

    def sec(self, x):
        pts = self.side(x)
        w = max(p[1] for p in pts)
        return pts[0][0], (pts[0][0] + pts[-1][0]) / 2, pts[-1][0], w, 2, 2

    def _near(self, x, y, s):
        pts = self.side(x)
        s, best = abs(s), None
        for i, ((y0, s0), (y1, s1)) in enumerate(zip(pts, pts[1:])):
            dy, ds = y1 - y0, s1 - s0
            t = max(0.0, min(1.0, ((y - y0) * dy + (s - s0) * ds) / max(dy * dy + ds * ds, 1e-12)))
            e = math.hypot(y0 + dy * t - y, s0 + ds * t - s)
            if best is None or e < best[0]:
                best = (e, i, t)
        return pts, best

    def value(self, x, y, s):
        return 1.0 if self._near(x, y, s)[1][0] < .02 else 0.0

    def normal(self, x, y, s, h=.01):
        pts, (_, i, t) = self._near(x, y, s)

        def seg(j):
            j = max(0, min(j, len(pts) - 2))
            a, b = pts[j], pts[j + 1]
            v = Vector((-(b[1] - a[1]), b[0] - a[0]))
            return v.normalized() if v.length > 1e-7 else Vector((0, 1))

        def vert(j):
            """Corner points carry the tangent's normal, so the flat sides stay flat."""
            q = j % (self.ARC + 1)
            if j >= len(pts) - 1:
                return Vector((1, 0))
            if q == 0:
                return seg(j - 1) if j else seg(0)
            if q == self.ARC:
                return seg(j)
            return (seg(j - 1) + seg(j)).normalized()
        n = vert(i) * (1 - t) + vert(i + 1) * t
        n = n.normalized() if n.length > 1e-6 else Vector((1, 0))

        def off(xx):
            q = self.side(min(max(xx, self.x0), self.x1))
            a, b = q[i], q[i + 1]
            return (a[0] + (b[0] - a[0]) * t) * n.x + (a[1] + (b[1] - a[1]) * t) * n.y
        nx = -(off(x + h) - off(x - h)) / (2 * h)
        return Vector((nx, n.x, n.y if s >= 0 else -n.y)).normalized()


class Own:
    def __init__(self, F, POD, prefix, n=24):
        self.F, self.D, self.POD, self.pre, self.N = F, F.D, POD, prefix, n
        self.kit = K.Kit(F)

    # --- on the skin ---
    def on(self, x, y, sd, e=0.0):
        return (x, y, sd * (self.POD.half(x, y) + e))

    def nose_x(self, s, y, x1=2.2):
        """Where the skin is at height y, s to the side, on the front of the hull."""
        lo, hi = self.POD.x0, x1
        for _ in range(30):
            mid = (lo + hi) / 2
            sec = self.POD.sec(mid)
            inside = sec[0] < y < sec[2] and self.POD.half(mid, y) > abs(s)
            lo, hi = (lo, mid) if inside else (mid, hi)
        return hi

    def roof(self, x, s=0.0, loft=None):
        yb, yc, yt, w, nt, nb = (loft or self.POD).sec(x)
        return yc + (yt - yc) * max(1 - min(abs(s) / w, .999) ** nt, 0) ** (1 / nt)

    def belly(self, x, s=0.0):
        yb, yc, yt, w, nt, nb = self.POD.sec(x)
        return yc - (yc - yb) * max(1 - min(abs(s) / w, .999) ** nb, 0) ** (1 / nb)

    def side_cut(self, poly, sd, m, r=.05, s0=.6, s1=1.9):
        return K.prism_side("c", self.F, K.round_poly(poly, r) if r else poly, sd * s0, sd * s1, m)

    def front_cut(self, poly, sd, m, x0, x1, r=.05):
        return K.prism_front("c", self.F, K.round_poly([(sd * s, y) for s, y in poly], r) if r else [(sd * s, y) for s, y in poly], x0, x1, m)

    def frame_line(self, name, poly, sd, w, mat, r=.05, e=.004, seg=4):
        p = K.round_poly(poly, r)
        return self.kit.tube(name, [self.on(x, y, sd, e) for x, y in p + p[:1]], w, mat, seg)

    def nose_line(self, name, pts, sd, w, mat, e=.004, seg=4, x1=2.2):
        """A tube along the front skin through (s, y) points."""
        return self.kit.tube(name, [(self.nose_x(sd * s, y, x1) - e, y, sd * s) for s, y in pts], w, mat, seg)

    def panel_on(self, poly, sd, e, t, mat, holes=(), r=.03, ny=10, hr=.13):
        """A flat-lying panel following the skin `e` outside it, t thick, with rounded holes."""
        D = self.D
        x0, x1 = min(p[0] for p in poly), max(p[0] for p in poly)
        y0, y1 = min(p[1] for p in poly), max(p[1] for p in poly)
        vs, fs, nx = [], [], 2
        for off in (e, e + t):
            for i in range(nx + 1):
                for j in range(ny + 1):
                    x, y = x0 - .02 + (x1 - x0 + .04) * i / nx, y0 - .02 + (y1 - y0 + .04) * j / ny
                    vs.append(D(*self.on(x, y, sd, off)))
        q = (nx + 1) * (ny + 1)
        ix = lambda k, i, j: k * q + i * (ny + 1) + j       # noqa: E731
        for i in range(nx):
            for j in range(ny):
                fs += [(ix(0, i, j), ix(0, i, j + 1), ix(0, i + 1, j + 1), ix(0, i + 1, j)), (ix(1, i, j), ix(1, i + 1, j), ix(1, i + 1, j + 1), ix(1, i, j + 1))]
        for i in range(nx):
            fs += [(ix(0, i, 0), ix(0, i + 1, 0), ix(1, i + 1, 0), ix(1, i, 0)), (ix(0, i, ny), ix(1, i, ny), ix(1, i + 1, ny), ix(0, i + 1, ny))]
        for j in range(ny):
            fs += [(ix(0, 0, j), ix(1, 0, j), ix(1, 0, j + 1), ix(0, 0, j + 1)), (ix(0, nx, j), ix(0, nx, j + 1), ix(1, nx, j + 1), ix(1, nx, j))]
        ob = S.mesh_object("panel", vs, fs, mat, True)
        S.fix_normals(ob)
        K.boolean(ob, self.side_cut(poly, sd, mat, r, .3, 2.2), 'INTERSECT')
        for h in holes:
            K.boolean(ob, self.side_cut(h, sd, mat, hr, .3, 2.2))
        ob.data.set_sharp_from_angle(angle=.6)
        return ob

    # --- bodies ---
    def rings(self, name, secs, mat, seg=24, caps=(True, True), e=2.3):
        """Rounded tubes lying along x: rings (x, cy, cs, rs, ry)."""
        vs, fs = [], []
        for x, cy, cs, rs, ry in secs:
            for i in range(seg):
                a = 2 * math.pi * i / seg
                c, s = math.cos(a), math.sin(a)
                k = (abs(c) ** e + abs(s) ** e) ** (-1 / e)
                vs.append(self.D(x, cy + ry * k * s, cs + rs * k * c))
        for k in range(len(secs) - 1):
            for i in range(seg):
                j = (i + 1) % seg
                fs.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
        if caps[0]:
            fs.append(tuple(range(seg))[::-1])
        if caps[1]:
            fs.append(tuple(range((len(secs) - 1) * seg, len(secs) * seg)))
        ob = S.mesh_object(name, vs, fs, mat, True)
        S.fix_normals(ob)
        ob.data.set_sharp_from_angle(angle=.7)
        return ob

    def pylon(self, name, plan, base, top, mat, flare=None, rows=(0, .06, .15, .3, .5, .7, .85), r=.07, crown=.02):
        """A tower standing on the hull. plan: [(x, half width)] front to back, closed on the centre line at
        both ends; base(x), top(x) heights; flare(t, x) widens it at height share t. Rounded top edge."""
        D = self.D
        ring = [(x, w) for x, w in plan] + [(x, -w) for x, w in reversed(plan) if w > 1e-6]
        nr = len(ring)
        vs, fs = [], []
        lv = [("w", t) for t in rows] + [("r", 0.0), ("r", .6), ("r", 1.0)]
        for kind, t in lv:
            for x, w in ring:
                y0, y1 = base(x), top(x)
                sg = 1 if w >= 0 else -1
                aw = abs(w)
                rr = min(r, max(y1 - y0, 0) * .3, max(aw, .001) * .8)
                if kind == "w":
                    y = y0 + (y1 - rr - y0) * t
                    q = aw * (flare(t, x) if flare else 1.0)
                else:
                    a = t * math.pi / 2
                    y = y1 - rr + rr * math.sin(a)
                    q = aw * (flare(1.0, x) if flare else 1.0) - rr * (1 - math.cos(a))
                vs.append(D(x, y, sg * q))
        for k in range(len(lv) - 1):
            for i in range(nr):
                j = (i + 1) % nr
                fs.append((k * nr + i, k * nr + j, (k + 1) * nr + j, (k + 1) * nr + i))
        # the top: a crowned strip down the middle
        m = len(plan)
        o = (len(lv) - 1) * nr
        mid = []
        for i, (x, w) in enumerate(plan):
            mid.append(len(vs))
            vs.append(D(x, top(x) + crown * min(w * 4, 1), 0))
        st = {i: o + i for i in range(m)}
        neg = [i for i in range(m) if plan[i][1] > 1e-6]
        pt = {i: o + m + k for k, i in enumerate(reversed(neg))}
        for i in range(m - 1):
            for side in (st, pt):
                a, b = side.get(i, st[i]), side.get(i + 1, st[i + 1])
                f = [a, b, mid[i + 1], mid[i]]
                fs.append(tuple(f))
        ob = S.mesh_object(name, vs, fs, mat, True)
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(ob.data)
        bm.free()
        ob.data.set_sharp_from_angle(angle=.75)
        return ob

    def mirror_add(self, b, node, parts):
        """Parts built to starboard joined, and their port copy. Painted skins stay objects of their own."""
        for o in [o for o in parts if o.name.startswith(self.pre + "_")]:
            parts.remove(o)
            b.add(node, o, K.mirrored(K.copy(o, o.name.split(".")[0] + "_port")))
        if not parts:
            return
        ob = S.join("pair", parts)
        ob.data.transform(ob.matrix_world)
        ob.matrix_world.identity()
        b.add(node, ob, K.mirrored(K.copy(ob, "pairL")))

    # --- textured faces ---
    def quad(self, b, region, c, u0=0.0, v0=0.0, w=None, h=None, name="pq"):
        """A textured panel: corners lower left, lower right, upper right, upper left as the crew see it."""
        r = b.atlas.regions[region]
        w, h = w or r["w"] / r["ppm"], h or r["h"] / r["ppm"]
        ob = S.mesh_object(name, c, [(0, 1, 2, 3)], b.m["skin"], False)
        uvl = ob.data.uv_layers.new(name="UVMap")
        for li, (u, v) in enumerate(((u0, v0), (u0 + w, v0), (u0 + w, v0 + h), (u0, v0 + h))):
            uvl.data[li].uv = b.atlas.uv(region, u, v)
        return ob

    def face_poly(self, b, region, f, w, h, pts, d=.001, name="pq"):
        """A panel of any outline cut from the region's picture: pts in panel metres from its middle."""
        ob = S.mesh_object(name, [f.p(u, v, d) for u, v in pts], [tuple(range(len(pts)))], b.m["skin"], False)
        uvl = ob.data.uv_layers.new(name="UVMap")
        for li, l in enumerate(ob.data.loops):
            u, v = pts[l.vertex_index]
            uvl.data[li].uv = b.atlas.uv(region, u + w / 2, v + h / 2)
        if ob.data.polygons[0].normal.dot(f.n) < 0:
            ob.data.flip_normals()
        return ob

    def bezels(self, b, node, region, f, w, h, rmin=.015):
        for u, v, r, _ in b.atlas.dials.get(region, []):
            if r >= rmin:
                b.add(node, K.lathe("rim", [(r * 1.20, 0), (r * 1.17, .010), (r * 1.03, .011), (r * 1.0, .002)], f.p(u - w / 2, v - h / 2, .0), f.n, b.m["pdark"], 14, caps=False))

    def deck(self, b, node, x0, x1, y, step, cols, wall, region="floor", slope=0.0):
        """Textured floor from wall to wall. slope: rise a metre going aft."""
        n = max(1, round((x1 - x0) / step))
        for i in range(n):
            a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
            ya, yc = y + slope * (a - x0), y + slope * (c - x0)
            wa, wc = (wall(q) if callable(wall) else wall for q in (a, c))
            for j in range(cols):
                p, q = -1 + 2 * j / cols, -1 + 2 * (j + 1) / cols
                b.add(node, self.quad(b, region, [self.D(c, yc, p * wc), self.D(c, yc, q * wc), self.D(a, ya, q * wa), self.D(a, ya, p * wa)]))

    def lining(self, b, nodes, wall, x0, x1, tile, region="quilt", per=3, front="pit"):
        """Quilt on the cabin's inner faces (material `cabin`) between x0 and x1; `front` paint ahead of x0."""
        F, tab = self.F, {}

        def row(x, y, s):
            k = round(x, 3)
            if k not in tab:
                tab[k] = wall.side(x, self.N)
            sd = tab[k]
            best = (9e9, 0.0)
            for i in range(len(sd) - 1):
                (ya, s0), (yb, s1) = sd[i], sd[i + 1]
                dy, ds = yb - ya, s1 - s0
                t = max(0.0, min(1.0, ((y - ya) * dy + (abs(s) - s0) * ds) / max(dy * dy + ds * ds, 1e-12)))
                e = (ya + dy * t - y) ** 2 + (s0 + ds * t - abs(s)) ** 2
                if e < best[0]:
                    best = (e, i + t)
            return best[1]
        a = b.atlas
        r = a.regions[region]
        w = r["w"] / r["ppm"]
        for node in nodes:
            for ob in b.nodes.get(node, []):
                me = ob.data
                names = [m.name if m else "" for m in me.materials]
                if b.m["cabin"].name not in names or K.SKIN not in names:
                    continue
                ic, isk = names.index(b.m["cabin"].name), names.index(K.SKIN)
                me.materials.append(b.m[front])
                ip = len(me.materials) - 1
                uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
                for p in me.polygons:
                    if p.material_index != ic:
                        continue
                    cx, cy, cs = F.inv(p.center)
                    if cx < x0:
                        p.material_index = ip
                    elif cx < x1 - .01:
                        kx = math.floor((cx - x0) / tile)
                        kr = math.floor(row(cx, cy, cs) / per)
                        p.material_index = isk
                        for li in p.loop_indices:
                            x, y, s = F.inv(me.vertices[me.loops[li].vertex_index].co)
                            u = min(max((x - x0) / tile - kx, 0), 1)
                            v = min(max(row(x, y, s) / per - kr, 0), 1)
                            uvl.data[li].uv = a.uv(region, u * w, v * w)

    def band(self, wall, x, w, d, mat, n=14, y0=None):
        """A frame round the inside of `wall`: w along x, d deep."""
        verts, faces, path = [], [], []

        def ring(xx, e):
            sd = [p for p in wall.side(xx, 48) if y0 is None or p[0] >= y0]
            h = [sd[round(i * (len(sd) - 1) / n)] for i in range(n + 1)]
            yc = wall.sec(xx)[1]
            wd, ht = wall.sec(xx)[3], wall.sec(xx)[2] - yc
            q = [((y - yc) * (1 - e / ht) + yc, s * (1 - e / wd)) for y, s in h]
            return [self.D(xx, y, s) for y, s in q] + [self.D(xx, y, -s) for y, s in reversed(q[:-1])]
        path = [ring(x - w / 2, -.002), ring(x - w / 2, d), ring(x + w / 2, d), ring(x + w / 2, -.002)]
        m = len(path[0])
        for p in path:
            verts += p
        for k in range(3):
            faces += [(k * m + i, k * m + i + 1, (k + 1) * m + i + 1, (k + 1) * m + i) for i in range(m - 1)]
        ob = S.mesh_object("rib", verts, faces, mat, False)
        c0 = self.D(x, wall.sec(x)[1], 0)
        if sum((c0 - p.center).dot(p.normal) for p in ob.data.polygons if abs(self.F.inv(p.center)[0] - x) < w * .3) < 0:
            ob.data.flip_normals()
        return ob

    def strip(self, b, region, at, x0, x1, y0, y1, sd, n, m=2):
        """A marking: region laid over at(x, y, side), readable on both sides."""
        a = b.atlas
        r = a.regions[region]
        w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
        vs, fs, uv = [], [], []
        for i in range(n + 1):
            for j in range(m + 1):
                x, y = x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * j / m
                vs.append(self.D(*at(x, y, sd)))
                uv.append(a.uv(region, w * (i / n if sd < 0 else 1 - i / n), h * j / m))
        k = m + 1
        for i in range(n):
            for j in range(m):
                fs.append((i * k + j, i * k + j + 1, i * k + j + k + 1, i * k + j + k))
        ob = S.mesh_object("decal", vs, fs, b.m["skin"], True)
        if ob.data.polygons[0].normal.x * sd < 0:
            ob.data.flip_normals()
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            uvl.data[l.index].uv = uv[l.vertex_index]
        return ob

    def m134(self, b, node, barrels, gx, y, sd, s0, hider=True):
        """An M134 lying fore and aft, muzzles at gx: rotor housing, motor, delinker and flash hider in `node`,
        the six barrels in a node of their own."""
        F, D, m, tube, box = self.F, self.D, b.m, self.kit.tube, self.kit.box
        gm, st, ax = m["gunm"], m["steel_d"], F.dir(1, 0)
        s = sd * s0
        c = lambda x, dy=0.0, ds=0.0: D(gx + x, y + dy, s + sd * ds)          # noqa: E731
        A = lambda *q: b.add(node, *q)          # noqa: E731
        A(K.lathe("mrh", [(.040, -.02), (.066, -.012), (.070, .0), (.070, .060), (.080, .068), (.080, .190), (.072, .200), (.072, .270), (.060, .285), (.052, .330), (0, .335)], c(0.600), ax, gm, 22, caps=False))
        A(K.lathe("mmo", [(0, -.052), (.036, -.050), (.040, -.040), (.040, .110), (.034, .120), (0, .122)], c(0.680, .118, -.030), ax, st, 16, caps=False), box("mmb", (gx + 0.700, y + .075, s - sd * .030), (.075, .060, .050), gm, .008))
        A(K.lathe("mdl", [(.0, -.045), (.052, -.044), (.056, -.034), (.056, .034), (.052, .044), (0, .045)], c(0.760, .062, -.080), F.dir(0, .4, 1), gm, 16, caps=False), box("mdb", (gx + 0.760, y + .02, s - sd * .080), (.110, .100, .055), gm, .010))
        # barrels
        A = lambda *q: b.add(barrels, *q)          # noqa: E731
        for k in range(6):
            a = 2 * math.pi * k / 6
            u = Vector((math.cos(a), 0, math.sin(a))) * .0335
            A(K.lathe("bar", [(.0045, .020), (.0052, .0), (.0100, .0), (.0100, .560), (.0125, .575), (.0125, .620)], c(.020) + u, ax, gm, 8, caps=False))
        for t in (.120, .330, .540):
            A(K.lathe("bcl", [(.020, -.008), (.049, -.008), (.051, -.005), (.051, .005), (.049, .008), (.020, .008)], c(t), ax, gm, 18, caps=False))
        A(K.lathe("bce", [(.030, .0), (.049, .0), (.050, .010), (.050, .030)], c(.550), ax, gm, 18, caps=False))
        if not hider:
            return
        # the long flash hider: a slotted can round all six muzzles
        b.add(node, K.lathe("fhd", [(.050, -.050), (.056, -.052), (.058, -.045), (.058, .085), (.054, .090), (.051, .085), (.050, -.050)], c(0), ax, gm, 20, caps=False))
        for k in (-1, 1):          # its stays back to the housing
            b.add(node, tube("fst", [(gx + .075, y + k * .054, s), (gx + 0.300, y + k * .062, s), (gx + 0.602, y + k * .066, s)], .0055, gm, 6))

    def m134_nodes(self, b, pre, nm, axis, muzzle, parent, root):
        """Objects of a pilot's minigun: <pre>_M134_<nm>, its barrels (turning about their own Z), a muzzle
        empty and the flash under the root."""
        K.join(b, "%s_M134_%s" % (pre, nm), ("m134_" + nm,), parent)
        # The exporter turns Blender's Y (the line the gun lies along) into the game's Z, so the node stays unturned.
        pv = S.empty("%s_Pivot_%s" % (pre, nm), axis, parent, .1)
        bpy.context.view_layer.update()
        q = K.join(b, "%s_M134_Barrels_%s" % (pre, nm), ("barrels_" + nm,), pv)
        q.data.transform(pv.matrix_world.inverted() @ q.matrix_world)
        q.matrix_world = pv.matrix_world
        S.parent_keep(q, parent)
        bpy.data.objects.remove(pv)
        mz = S.empty("%s_Gun_Muzzle_%s" % (pre, nm), muzzle, parent, .1)
        mz.rotation_euler = (math.radians(90), 0, 0)
        fl = [K.lathe("fls", [(.030, 0), (.075, -.07), (.055, -.16), (0, -.36)], muzzle, self.F.dir(1, 0), b.m["flash"], 8, smooth=False, caps=False)]
        for k in range(5):
            t = 2 * math.pi * k / 5
            d = Vector((math.cos(t), 0, math.sin(t)))
            fl.append(K.lathe("flt", [(.026, 0), (.016, .07), (0, .15)], muzzle + Vector((0, .04, 0)), d + Vector((0, .7, 0)), b.m["flash"], 5, smooth=False, caps=False))
        b.add("flash_" + nm, *fl)
        K.join(b, "%s_Gun_Flash_%s" % (pre, nm), ("flash_" + nm,), root)


def chute(p, w, mat, dark):
    """Linked feed chute along p: flat plates edge to edge, dark behind the gaps."""
    path = [p[0]]
    for i in range(len(p) - 1):
        a, c = p[max(i - 1, 0)], p[min(i + 2, len(p) - 1)]
        for t in (1 / 3, 2 / 3, 1):
            q = .5 * ((2 * p[i]) + (p[i + 1] - a) * t + (2 * a - 5 * p[i] + 4 * p[i + 1] - c) * t * t + (3 * p[i] - a - 3 * p[i + 1] + c) * t ** 3)
            path.append(q)
    out = [S.tube("chd", path, w * .62, 6, dark, True)]
    ln = [0.0]
    for i in range(len(path) - 1):
        ln.append(ln[-1] + (path[i + 1] - path[i]).length)
    n = int(ln[-1] / .026)
    for k in range(n):
        t = (k + .5) * ln[-1] / n
        i = max(j for j in range(len(ln) - 1) if ln[j] <= t)
        q = path[i].lerp(path[i + 1], (t - ln[i]) / (ln[i + 1] - ln[i]))
        d = (path[i + 1] - path[i]).normalized()
        u = Vector((0, 1, 0)) - d * d.y
        u = u.normalized() if u.length > .1 else Vector((0, 0, 1))
        v = d.cross(u)
        vs = [q + d * (e * .010) + u * (a * w) + v * (c * w * .44) for e in (-1, 1) for a, c in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        ob = S.mesh_object("chl", vs, [(0, 1, 2, 3), (4, 5, 6, 7)] + [(j, (j + 1) % 4, 4 + (j + 1) % 4, 4 + j) for j in range(4)], mat, False)
        S.fix_normals(ob)
        out.append(ob)
    return out


def lettering(a, region, txt, col, corner, src=None, alpha=225, fit=(.96, .74), side="L"):
    """Lettering over a copy of the paint that lies under it. corner(t, e) -> atlas pixel for t 0..1
    along the drawing's x and e 0 (bottom) or 1 (top)."""
    src = src or a.img
    r = a.regions[region]
    w, h = r["w"], r["h"]
    im = Image.new("RGB", (w, h))
    cs = [[corner(i / 8 if side == "L" else 1 - i / 8, e) for e in (0, 1)] for i in range(9)]
    for i in range(w):
        f = (i + .5) / w * 8
        k = min(int(f), 7)
        f -= k
        lo, hi = ([cs[k][e][c] * (1 - f) + cs[k + 1][e][c] * f for c in (0, 1)] for e in (0, 1))
        for j in range(h):
            t = 1 - (j + .5) / h
            im.putpixel((i, j), src.getpixel((min(max(int(lo[0] + (hi[0] - lo[0]) * t), 0), a.SIZE - 1), min(max(int(lo[1] + (hi[1] - lo[1]) * t), 0), a.SIZE - 1))))
    if txt:
        f = UP.font(200)
        bb = f.getbbox(txt)
        t = Image.new("L", (bb[2] - bb[0], bb[3] - bb[1]), 0)
        ImageDraw.Draw(t).text((-bb[0], -bb[1]), txt, fill=alpha, font=f)
        t = t.resize((int(w * fit[0]), int(h * fit[1])), Image.LANCZOS)
        im.paste(col, (int(w * (1 - fit[0]) / 2), int(h * (1 - fit[1]) / 2)), t)
    a.img.paste(im, (r["x"], r["y"]))

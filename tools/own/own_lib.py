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

    def strip(self, b, region, at, x0, x1, y0, y1, sd, n):
        """A marking: region laid over at(x, y, side), readable on both sides."""
        a = b.atlas
        r = a.regions[region]
        w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
        vs, fs, uv = [], [], []
        for i in range(n + 1):
            for j in range(3):
                x, y = x0 + (x1 - x0) * i / n, (y0 if j == 0 else y1 if j == 2 else (y0 + y1) / 2)
                vs.append(self.D(*at(x, y, sd)))
                uv.append(a.uv(region, w * (i / n if sd < 0 else 1 - i / n), h * j / 2))
        for i in range(n):
            for j in range(2):
                fs.append((i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3))
        ob = S.mesh_object("decal", vs, fs, b.m["skin"], True)
        if ob.data.polygons[0].normal.x * sd < 0:
            ob.data.flip_normals()
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            uvl.data[l.index].uv = uv[l.vertex_index]
        return ob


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

"""Shared kit for the Mil helicopters modelled from drawings (tools/mil/: Mi-17, Mi-35M).

Frames
  Drawing (x, y, s): x metres aft of the nose tip, y metres above the drawing's fuselage datum
  line, s metres to starboard.
  Model (Blender): nose +Y, up +Z, starboard +X, origin on the ground under the rotor mast.
  Frame maps one to the other: on its wheels the fuselage sits nose-up by `pitch`.

Paint
  Everything opaque shares one texture atlas. Skins are unwrapped along the fuselage (u) and
  round the section (v), both sides sharing the same paint; every flat-coloured part points at a
  small swatch. So an aircraft costs one draw call per moving part, plus its glass.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "heli"))
import heli_lib as S          # noqa: E402

SKIN = "SKIN"                 # stand-in materials while building: SKIN keeps its own UVs


class Frame:
    def __init__(self, x_mast, y_ground, pitch_deg):
        """x_mast: the mast's x at hub height; y_ground(x_mast) = y_ground at the mast's foot."""
        self.p = math.radians(pitch_deg)
        self.c, self.s = math.cos(self.p), math.sin(self.p)
        self.o = Vector((x_mast, y_ground))

    def D(self, x, y, s=0.0):
        a, b = self.o.x - x, y - self.o.y
        return Vector((s, a * self.c - b * self.s, a * self.s + b * self.c))

    def dir(self, dx, dy, ds=0.0):
        return Vector((ds, -dx * self.c - dy * self.s, -dx * self.s + dy * self.c))

    def inv(self, v):
        a, b = v[1] * self.c + v[2] * self.s, -v[1] * self.s + v[2] * self.c
        return self.o.x - a, b + self.o.y, v[0]


def pchip(xs, ys):
    """Monotone cubic interpolation (no overshoot). Works on numbers; clamps at the ends."""
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, n - 1):
        if d[i - 1] * d[i] > 0:
            w1, w2 = 2 * h[i] + h[i - 1], h[i] + 2 * h[i - 1]
            m[i] = (w1 + w2) / (w1 / d[i - 1] + w2 / d[i])

    def f(x):
        if x <= xs[0]:
            return ys[0]
        if x >= xs[-1]:
            return ys[-1]
        i = 0
        while xs[i + 1] < x:
            i += 1
        t = (x - xs[i]) / h[i]
        t2, t3 = t * t, t * t * t
        return ((2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * h[i] * m[i]
                + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * h[i] * m[i + 1])
    return f


# --- lofted skins ---------------------------------------------------------------------------------
class Loft:
    """Superelliptic sections along x: stations (x, y_bottom, y_widest, y_top, half_width, n_top,
    n_bottom)."""

    def __init__(self, st, inset=0.0):
        self.st = st
        xs = [r[0] for r in st]
        self.x0, self.x1 = xs[0], xs[-1]
        self.f = [pchip(xs, [r[k] for r in st]) for k in range(1, 7)]
        self.inset = inset

    def sec(self, x):
        yb, yc, yt, w, nt, nb = (f(x) for f in self.f)
        i = self.inset
        return yb + i, yc, yt - i, max(w - i, 0.004), nt, nb

    def side(self, x, n):
        """n+1 points (y, s) from the keel up the starboard side to the top."""
        yb, yc, yt, w, nt, nb = self.sec(x)
        out = []
        for i in range(n + 1):
            a = -math.pi / 2 + math.pi * i / n
            ca, sa = max(math.cos(a), 0.0), math.sin(a)
            e = nt if sa > 0 else nb
            hh = (yt - yc) if sa > 0 else (yc - yb)
            # parameterised so the points spread evenly round the corners
            k = (abs(ca) ** e + abs(sa) ** e) ** (-1.0 / e)
            out.append((yc + hh * k * sa, w * k * ca))
        out[0], out[-1] = (yb, 0.0), (yt, 0.0)
        return out

    def half(self, x, y):
        yb, yc, yt, w, nt, nb = self.sec(x)
        t, e = ((y - yc) / max(yt - yc, 1e-6), nt) if y >= yc else ((yc - y) / max(yc - yb, 1e-6), nb)
        return 0.0 if t >= 1 else w * (1 - t ** e) ** (1.0 / e)

    def value(self, x, y, s):
        yb, yc, yt, w, nt, nb = self.sec(x)
        t, e = ((y - yc) / max(yt - yc, 1e-6), nt) if y >= yc else ((yc - y) / max(yc - yb, 1e-6), nb)
        return ((abs(s) / w) ** e + max(t, 0.0) ** e) ** (1.0 / e)

    def normal(self, x, y, s, h=0.004):
        g = [(self.value(x + a, y + b, s + c) - self.value(x - a, y - b, s - c)) for a, b, c in ((h, 0, 0), (0, h, 0), (0, 0, h))]
        v = Vector(g)
        return v.normalized() if v.length > 1e-9 else Vector((-1, 0, 0))


class Profile:
    """Half sections given as key points (s, y) from base to top centre, the same number at each
    station: engine cowlings and other shapes no ellipse fits."""

    def __init__(self, st):
        self.st = st
        xs = [r[0] for r in st]
        self.x0, self.x1 = xs[0], xs[-1]
        n = len(st[0][1])
        self.fs = [pchip(xs, [r[1][k][0] for r in st]) for k in range(n)]
        self.fy = [pchip(xs, [r[1][k][1] for r in st]) for k in range(n)]
        self.n = n

    def side(self, x, n):
        ks = [(self.fy[k](x), self.fs[k](x)) for k in range(self.n)]
        # Catmull-Rom through the key points, resampled to n+1 points of even parameter
        out = []
        for i in range(n + 1):
            u = i / n * (self.n - 1)
            j = min(int(u), self.n - 2)
            t = u - j
            p0, p1, p2 = ks[max(j - 1, 0)], ks[j], ks[j + 1]
            p3 = ks[j + 2] if j + 2 < self.n else (p1[0], -p1[1])      # mirrored across the top
            out.append(tuple(0.5 * (2 * p1[c] + (p2[c] - p0[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t * t
                                    + (3 * p1[c] - p0[c] - 3 * p2[c] + p3[c]) * t ** 3) for c in (0, 1)))
        out[-1] = (out[-1][0], 0.0)
        return [(y, max(s, 0.0)) for y, s in out]

    def _at(self, x, y, s, n=80):
        """Index of the outline point nearest (y, |s|) at x, and its distance."""
        pts = self.side(x, n)
        i = min(range(len(pts)), key=lambda k: (pts[k][0] - y) ** 2 + (pts[k][1] - abs(s)) ** 2)
        return pts, i, math.hypot(pts[i][0] - y, pts[i][1] - abs(s))

    def value(self, x, y, s):
        """1 on the surface (within half an outline step), else 0: all loft_normals asks."""
        return 1.0 if self._at(x, y, s)[2] < .025 else 0.0

    def normal(self, x, y, s, h=0.01):
        pts, i, _ = self._at(x, y, s)
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        ny, ns = -(b[1] - a[1]), b[0] - a[0]                # square to the outline, outward
        k = math.hypot(ny, ns) or 1.0
        ny, ns = ny / k, ns / k
        if i == len(pts) - 1:
            ny, ns = 1.0, 0.0
        p, q = self.side(min(x + h, self.x1), 80)[i], self.side(max(x - h, self.x0), 80)[i]
        nx = -((p[0] - q[0]) * ny + (p[1] - q[1]) * ns) / (2 * h)
        return Vector((nx, ny, ns if s >= 0 else -ns)).normalized()


def skin(name, fr, loft, xs, n, mat, closed=True, smooth=True):
    """Mesh of a loft over stations xs with n steps per side. A Loft closes under the keel; a
    Profile is closed across its base. Ends are capped when `closed`."""
    verts, faces, rings = [], [], []
    for x in xs:
        sd = loft.side(x, n)
        ring = [(y, s) for y, s in sd] + [(y, -s) for y, s in reversed(sd[(0 if sd[0][1] > 1e-6 else 1):-1])]
        rings.append(range(len(verts), len(verts) + len(ring)))
        verts += [fr.D(x, y, s) for y, s in ring]
    m = min(len(r) for r in rings)
    for a, b in zip(rings, rings[1:]):
        for i in range(m):
            j = (i + 1) % m
            faces.append((a[i], a[j], b[j], b[i]))
    if closed:
        faces.append(tuple(rings[0])[::-1])
        faces.append(tuple(rings[-1]))
    ob = S.mesh_object(name, verts, faces, mat, smooth)
    S.fix_normals(ob)
    return ob


# --- solids and cuts -------------------------------------------------------------------------------
def prism_side(name, fr, poly, s0, s1, mat):
    """Side-view polygon [(x, y)] pulled from s0 to s1."""
    return S.prism(name, [fr.D(x, y, s0) for x, y in poly], fr.D(0, 0, s0), fr.D(0, 0, s1), mat)


def prism_front(name, fr, poly, x0, x1, mat):
    """Front-view polygon [(s, y)] pulled from x0 to x1."""
    return S.prism(name, [fr.D(x0, y, s) for s, y in poly], fr.D(x0, 0, 0), fr.D(x1, 0, 0), mat)


def prism_top(name, fr, poly, y0, y1, mat):
    """Plan-view polygon [(x, s)] pulled from y0 to y1."""
    return S.prism(name, [fr.D(x, y0, s) for x, s in poly], fr.D(0, y0, 0), fr.D(0, y1, 0), mat)


def disc_poly(cx, cy, r, n=20, ry=None):
    return [(cx + r * math.cos(2 * math.pi * i / n), cy + (ry or r) * math.sin(2 * math.pi * i / n)) for i in range(n)]


def round_poly(pts, r=0.05, n=3):
    """A polygon with its corners rounded."""
    out = []
    m = len(pts)
    for i in range(m):
        p, a, b = Vector(pts[i]), Vector(pts[i - 1]), Vector(pts[(i + 1) % m])
        da, db = (a - p), (b - p)
        rr = min(r, da.length * 0.45, db.length * 0.45)
        pa, pb = p + da.normalized() * rr, p + db.normalized() * rr
        for k in range(n + 1):
            t = k / n
            out.append(tuple(pa * (1 - t) ** 2 + p * 2 * t * (1 - t) + pb * t * t))
    return out


def copy(ob, name):
    o = ob.copy()
    o.data = ob.data.copy()
    o.name = name
    bpy.context.scene.collection.objects.link(o)
    return o


def boolean(ob, cutter, op='DIFFERENCE', keep=False):
    if len(ob.data.polygons) == 0:
        return ob
    md = ob.modifiers.new("b", 'BOOLEAN')
    md.operation, md.object, md.solver = op, cutter, 'MANIFOLD'
    md.material_mode = 'TRANSFER'
    n = len(ob.data.polygons)
    S.apply_mods(ob)
    if len(ob.data.polygons) == 0 and op == 'DIFFERENCE':
        raise RuntimeError("boolean wiped %s with %s (%d faces before)" % (ob.name, cutter.name, n))
    if not keep:
        S.delete([cutter])
    return ob


def cutters(obs, name):
    """Several non-overlapping cutters as one object."""
    return S.join(name, obs)


def drop_faces(ob, test):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    kill = [f for f in bm.faces if test(f, ob.data.materials[f.material_index].name if ob.data.materials else "")]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def loft_normals(ob, fr, loft, names=(SKIN,), sharp=35.0, tol=0.02):
    """Exact loft normals on the skin faces, so holes cut in it leave no shading dents. Other
    faces keep angle-based smoothing."""
    me = ob.data
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(sharp))
    me.update()
    base = [Vector(c.vector) for c in me.corner_normals]
    ok = {i for i, m in enumerate(me.materials) if m and m.name in names}
    cache = {}
    for p in me.polygons:
        if p.material_index not in ok:
            continue
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            if vi not in cache:
                x, y, s = fr.inv(ob.matrix_world @ me.vertices[vi].co)
                n = None
                if loft.x0 + 0.02 < x < loft.x1 - 0.01 and abs(loft.value(x, y, s) - 1) < tol:
                    g = loft.normal(x, y, s)
                    n = fr.dir(g.x, g.y, g.z).normalized()
                cache[vi] = n
            n = cache[vi]
            if n is not None:
                base[li] = n if n.dot(p.normal) > 0.5 else p.normal
    me.normals_split_custom_set([tuple(v) for v in base])
    return ob


# --- the atlas --------------------------------------------------------------------------------------
class Atlas:
    """SIZE x SIZE paint. Regions are unwrapped skins; swatches are flat colours (one per plain
    material, made on demand)."""
    SIZE = 2048

    def __init__(self, ppm=180.0):
        from PIL import Image
        self.ppm = ppm
        self.img = Image.new("RGB", (self.SIZE, self.SIZE), (60, 62, 55))
        self.orm = Image.new("RGB", (self.SIZE // 4, self.SIZE // 4), (255, 190, 0))
        self.relief = None         # Atlas.raise_skin(): how high the skin stands, for the jets' normal map
        self.regions = {}
        self.sw = {}
        self.dials = {}            # panel region -> [(u, v, radius, kind)]
        self.sw_box = (0, self.SIZE)              # columns free for swatches, laid from the bottom up
        self.sw_at = [0, self.SIZE - 24]

    def region(self, name, x0, y0, w, h, u0=0.0, v0=0.0, ppm=None):
        """Pixel box (x0, y0) sized w x h; its corner is (u0, v0) metres."""
        self.regions[name] = dict(x=x0, y=y0, w=w, h=h, u0=u0, v0=v0, ppm=ppm or self.ppm)

    def raise_skin(self):
        """From here on the canvases also press their seams and screws into a relief and give the skin its sheen."""
        from PIL import Image
        self.relief = np.zeros((self.SIZE, self.SIZE), np.float32)
        self.orm = Image.new("RGB", (self.SIZE // 2, self.SIZE // 2), (255, 128, 0))

    def normal_map(self):
        from PIL import Image
        gy, gx = np.gradient(self.relief)
        n = np.stack([-gx, gy, np.ones_like(gx)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        im = Image.fromarray(np.clip(n * 127.5 + 128, 0, 255).astype(np.uint8))
        return im

    def px(self, name, u, v):
        r = self.regions[name]
        return r["x"] + (u - r["u0"]) * r["ppm"], r["y"] + r["h"] - (v - r["v0"]) * r["ppm"]

    def uv(self, name, u, v):
        r = self.regions[name]
        x, y = self.px(name, u, v)
        x = min(max(x, r["x"] + 1), r["x"] + r["w"] - 1)
        y = min(max(y, r["y"] + 1), r["y"] + r["h"] - 1)
        return x / self.SIZE, 1 - y / self.SIZE

    def swatch(self, mat):
        """UV of the flat colour of a plain material."""
        key = mat.name
        if key in self.sw:
            return self.sw[key]
        b = mat.node_tree.nodes.get("Principled BSDF")
        col = [srgb(c) for c in b.inputs["Base Color"].default_value[:3]]
        x, y = self.sw_at
        self.img.paste(tuple(col), (x, y, x + 24, y + 24))
        o = (255, int(255 * b.inputs["Roughness"].default_value), int(255 * b.inputs["Metallic"].default_value))
        q = self.SIZE // self.orm.size[0]
        self.orm.paste(o, (x // q, y // q, x // q + 24 // q, y // q + 24 // q))
        self.sw[key] = ((x + 12) / self.SIZE, 1 - (y + 12) / self.SIZE)
        self.sw_at[0] += 24
        if self.sw_at[0] > self.sw_box[1] - 24:
            self.sw_at = [self.sw_box[0], y - 24]
        return self.sw[key]

    def material(self, name):
        def img(kind, pil, data):
            p = os.path.join(bpy.app.tempdir, "%s_%s.png" % (name.lower(), kind))
            pil.save(p)
            im = bpy.data.images.load(p)
            im.name = "%s_%s" % (name.lower(), kind)
            if data:
                im.colorspace_settings.name = "Non-Color"
            im.pack()
            return im
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.use_backface_culling = True
        t = m.node_tree
        p = t.nodes["Principled BSDF"]
        c = t.nodes.new("ShaderNodeTexImage")
        c.image = img("paint", self.img, False)
        t.links.new(c.outputs[0], p.inputs["Base Color"])
        o = t.nodes.new("ShaderNodeTexImage")
        o.image = img("orm", self.orm, True)
        sep = t.nodes.new("ShaderNodeSeparateColor")
        t.links.new(o.outputs[0], sep.inputs[0])
        t.links.new(sep.outputs[1], p.inputs["Roughness"])
        t.links.new(sep.outputs[2], p.inputs["Metallic"])
        if self.relief is not None:
            r = t.nodes.new("ShaderNodeTexImage")
            r.image = img("normal", self.normal_map(), True)
            nm = t.nodes.new("ShaderNodeNormalMap")
            t.links.new(r.outputs[0], nm.inputs["Color"])
            t.links.new(nm.outputs[0], p.inputs["Normal"])
        t.nodes.active = c
        return m


def srgb(c):
    c = max(min(c, 1.0), 0.0)
    return int(round(255 * (12.92 * c if c < 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055)))


def girth_table(loft, n=64, step=0.05):
    """[(x, ys, ss, arc)] fine half sections for looking up arc lengths."""
    out = []
    k = int(math.ceil((loft.x1 - loft.x0) / step))
    for i in range(k + 1):
        x = loft.x0 + (loft.x1 - loft.x0) * i / k
        sd = np.array(loft.side(x, n))
        arc = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(sd, axis=0).T))])
        out.append((sd, arc))
    return loft.x0, (loft.x1 - loft.x0) / k, out


def girth(tab, x, y, s):
    """Arc length from the keel (or base) to the section point nearest (y, s)."""
    x0, st, rows = tab
    f = min(max((x - x0) / st, 0), len(rows) - 1)
    i = int(f)
    j = min(i + 1, len(rows) - 1)
    r = []
    for k in (i, j):
        sd, arc = rows[k]
        p, q = sd[:-1], sd[1:]
        d = q - p
        t = np.clip(((np.array([y, abs(s)]) - p) * d).sum(1) / np.maximum((d * d).sum(1), 1e-12), 0, 1)
        e = p + d * t[:, None] - np.array([y, abs(s)])
        b = int((e * e).sum(1).argmin())
        r.append(arc[b] + (arc[b + 1] - arc[b]) * t[b])
    return r[0] + (r[1] - r[0]) * (f - i)


def unwrap(ob, fn):
    """Give the SKIN faces UVs: fn(x, y, s, vertex normal hint) -> (u, v) in 0..1, model verts."""
    me = ob.data
    uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    idx = {i for i, m in enumerate(me.materials) if m and m.name == SKIN}
    cache = {}
    mw = ob.matrix_world
    for p in me.polygons:
        if p.material_index in idx:
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index
                if vi not in cache:
                    cache[vi] = fn(mw @ me.vertices[vi].co)
                uvl.data[li].uv = cache[vi]
    return ob


def own_material(m):
    """Glass, muzzle flashes and the live instruments stay materials of their own."""
    return "Glass" in m.name or "Flash" in m.name or m.name in ("PIT_GaugeFace", "PIT_ScreenMFD")


def paint_flat(ob, atlas, final, keep=("PIT_GaugeFace", "PIT_ScreenMFD")):
    """Swap an object's plain materials for the atlas one, each face on its colour's swatch. SKIN
    faces keep their UVs; glass and the live instruments keep their materials."""
    me = ob.data
    uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    for l in [l for l in me.uv_layers if l.name != "UVMap"]:
        me.uv_layers.remove(l)
    uvl = me.uv_layers["UVMap"]
    mats, idx = [], []
    for p in me.polygons:
        m = me.materials[p.material_index]
        own = m.name in keep or own_material(m)
        t = m if own else final
        if not own and m.name != SKIN:
            uv = atlas.swatch(m)
            for li in p.loop_indices:
                uvl.data[li].uv = uv
        if t not in mats:
            mats.append(t)
        idx.append(mats.index(t))
    me.materials.clear()
    for m in mats:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", idx)
    me.update()
    me.validate()


# --- lifting surfaces and blades ----------------------------------------------------------------------
def foil(name, secs, mat, n=8, camber=0.0):
    """Surface through sections [(leading edge, trailing edge, up vector, thickness)] (model)."""
    prof = []
    for i in range(n + 1):
        t = (1 - math.cos(math.pi * i / n)) / 2
        yt = 5 * (0.2969 * math.sqrt(t) - 0.1260 * t - 0.3516 * t * t + 0.2843 * t ** 3 - 0.1036 * t ** 4)
        prof.append((t, yt))
    ring = [(t, y, 1) for t, y in prof] + [(t, y, -1) for t, y in reversed(prof[1:-1])]
    verts, faces = [], []
    m = len(ring)
    for le, te, up, th in secs:
        le, te, up = Vector(le), Vector(te), Vector(up).normalized()
        for t, y, sg in ring:
            verts.append(le + (te - le) * t + up * (sg * y * th + camber * 4 * t * (1 - t)))
    for k in range(len(secs) - 1):
        for i in range(m):
            j = (i + 1) % m
            faces.append((k * m + i, k * m + j, (k + 1) * m + j, (k + 1) * m + i))
    faces.append(tuple(range(m))[::-1])
    faces.append(tuple(range((len(secs) - 1) * m, len(secs) * m)))
    ob = S.mesh_object(name, verts, faces, mat, True)
    S.fix_normals(ob)
    return ob


def lathe(name, prof, centre, axis, mat, seg=18, smooth=True, caps=True):
    """(radius, distance along axis) pairs spun round axis."""
    ax = Vector(axis).normalized()
    u = ax.orthogonal().normalized()
    w = ax.cross(u)
    c = Vector(centre)
    verts, faces = [], []
    for r, t in prof:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            verts.append(c + ax * t + (u * math.cos(a) + w * math.sin(a)) * max(r, 1e-4))
    for k in range(len(prof) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
    if caps:
        faces.append(tuple(range(seg))[::-1])
        faces.append(tuple(range((len(prof) - 1) * seg, len(prof) * seg)))
    ob = S.mesh_object(name, verts, faces, mat, smooth)
    ob.data.set_sharp_from_angle(angle=math.radians(38))
    if caps:
        S.fix_normals(ob)
    return ob


def turned(ob, pivot, axis, deg):
    S.rotate_mesh(ob, Vector(pivot), Vector(axis), deg)
    return ob


def bevel_auto(ob, deg=35):
    ob.data.set_sharp_from_angle(angle=math.radians(deg))
    return ob


# --- parts in drawing coordinates ------------------------------------------------------------------
def xs(a, b, step):
    n = max(1, int(round((b - a) / step)))
    return [a + (b - a) * i / n for i in range(n + 1)]


class Build:
    """Collects the parts of each node; finish() paints and joins them."""

    def __init__(self, m):
        self.m = m
        self.nodes = {}

    def add(self, node, *obs):
        self.nodes.setdefault(node, []).extend(o for o in obs if o is not None)
        return obs[0] if len(obs) == 1 else obs


def half_of(prof, x, y):
    """A section's half width at (x, y), for things that stand off it."""
    pts = prof.side(x, 40)
    for (y0, s0), (y1, s1) in zip(pts, pts[1:]):
        if y0 <= y <= y1:
            return s0 + (s1 - s0) * (y - y0) / max(y1 - y0, 1e-6)
    return 0.0


class Kit:
    """Simple parts placed in the drawing frame F."""

    def __init__(self, F):
        self.F, self.D = F, F.D

    def tube(self, name, pts, r, mat, seg=8, radii=None):
        return S.tube(name, [self.D(*p) for p in pts], r, seg, mat, True, radii)

    def box(self, name, c, size, mat, bevel=0.0, tilt=0.0):
        """Drawing-frame box: size along (x, y, s)."""
        return S.box(name, self.D(*c), (size[2], size[0], size[1]), mat, rot=(self.F.p + math.radians(tilt), 0, 0), bevel=bevel)

    def shell(self, name, secs, mat, r=.10, sharp=.6):
        """A box-like body through rounded rectangles (x, s0, s1, y0, y1)."""
        vs, fs = [], []
        for x, s0, s1, y0, y1 in secs:
            rr = min(r, abs(s1 - s0) * .45, (y1 - y0) * .45)
            ring = round_poly([(s0, y0), (s1, y0), (s1, y1), (s0, y1)], rr * 1.6, 3)
            n = len(ring)
            vs += [self.D(x, y, s) for s, y in ring]
        for k in range(len(secs) - 1):
            for i in range(n):
                j = (i + 1) % n
                fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
        fs += [tuple(range(n))[::-1], tuple(range((len(secs) - 1) * n, len(secs) * n))]
        ob = S.mesh_object(name, vs, fs, mat, True)
        S.fix_normals(ob)
        ob.data.set_sharp_from_angle(angle=sharp)
        return ob

    def beside(self, prof, name, secs, gap, mat, r=.10, sharp=.6):
        """A box-like body whose inboard side follows the cowling `prof` at `gap`: sections (x, outer s, y0, y1),
        `gap` a number or one per section. Built to starboard; mirrored() makes the port one."""
        vs, fs, k = [], [], 5
        for i, (x, s1, y0, y1) in enumerate(secs):
            g = gap[i] if isinstance(gap, (list, tuple)) else gap
            inner = [(min(half_of(prof, x, y) + g, s1 - .06), y) for y in (y1 + (y0 - y1) * t / (k - 1) for t in range(k))]
            rr = min(r, (y1 - y0) * .4, (s1 - inner[0][0]) * .4, (s1 - inner[-1][0]) * .4)
            outer = []
            for cy, a0 in ((y0 + rr, -90), (y1 - rr, 0)):
                outer += [(s1 - rr + rr * math.cos(math.radians(a0 + 30 * q)), cy + rr * math.sin(math.radians(a0 + 30 * q))) for q in range(4)]
            ring = inner + outer
            n = len(ring)
            vs += [self.D(x, y, s) for s, y in ring]
        for q in range(len(secs) - 1):
            for i in range(n):
                j = (i + 1) % n
                fs.append((q * n + i, q * n + j, (q + 1) * n + j, (q + 1) * n + i))
        fs += [tuple(range(n))[::-1], tuple(range((len(secs) - 1) * n, len(secs) * n))]
        ob = S.mesh_object(name, vs, fs, mat, True)
        S.fix_normals(ob)
        ob.data.set_sharp_from_angle(angle=sharp)
        return ob


def mirrored(ob):
    """The port side's copy of a part built to starboard, in place."""
    ob.data.transform(Matrix.Scale(-1, 4, (1, 0, 0)))
    ob.data.flip_normals()
    return ob


def wheel(name, c, r, w, m, hub_r=.5):
    c = Vector(c)
    t = lathe(name, [(r * hub_r, -w * .36), (r * .78, -w * .5), (r * .93, -w * .43), (r * .985, -w * .25), (r, 0), (r * .985, w * .25), (r * .93, w * .43), (r * .78, w * .5), (r * hub_r, w * .36)],
                (0, 0, 0), (1, 0, 0), m["tyre"], 26, caps=False)
    h = lathe(name + "h", [(0, -w * .30), (r * .16, -w * .30), (r * .2, -w * .2), (r * .42, -w * .22), (r * .5, -w * .40), (r * .54, -w * .36), (r * .54, w * .36), (r * .5, w * .40), (r * .42, w * .22), (r * .2, w * .2), (r * .16, w * .30), (0, w * .30)],
                (0, 0, 0), (1, 0, 0), m["olive"], 20, caps=False)
    ob = S.join(name, [t, h])
    ob.location = c
    return ob


# --- joining and painting -----------------------------------------------------------------------
def join(b, name, keys, parent):
    obs = [o for k in keys for o in b.nodes.get(k, [])]
    if not obs:
        return None
    bpy.context.view_layer.update()
    for o in obs:
        S.apply_mods(o)
        if not o.data.uv_layers.get("UVMap"):
            o.data.uv_layers.new(name="UVMap")
    if os.environ.get("MIL_COUNT"):
        n = {}
        for o in obs:
            k = o.name.split(".")[0]
            n[k] = n.get(k, 0) + sum(len(p.vertices) - 2 for p in o.data.polygons)
        print("COUNT", name, sorted(n.items(), key=lambda t: -t[1])[:14])
    ob = S.join(name, obs)
    S.parent_keep(ob, parent)
    return ob


def finish_paint(a, root, name):
    """Every plain colour gets its swatch, then all opaque parts share one material."""
    obs = [o for o in root.children_recursive if o.type == 'MESH']
    for o in obs:
        if o.data.users > 1:
            o.data = o.data.copy()
        for mt in o.data.materials:
            if mt.name != SKIN and not own_material(mt):
                a.swatch(mt)
    mat = a.material(name)
    a.img.save("/tmp/%s_atlas.png" % name.lower())
    for o in obs:
        paint_flat(o, a, mat)
    return mat


def stats(root):
    tot = surf = 0
    for o in root.children_recursive:
        if o.type == 'MESH':
            t = sum(len(p.vertices) - 2 for p in o.data.polygons)
            n = len({p.material_index for p in o.data.polygons})
            tot, surf = tot + t, surf + n
            print("  %-28s %6d tris %d" % (o.name, t, n))
    print("TOTAL", tot, "tris", surf, "surfaces")


# --- looking at it ------------------------------------------------------------------------------------
def ortho(path, fr, kind, ppm, size, origin):
    """Workbench render lined up pixel for pixel with a drawing crop. origin: the pixel of the
    drawing's (0, 0). kind: 'side' (port side, nose left), 'front', 'plan' (from above, nose left,
    starboard up), 'belly' (from below)."""
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light, sh.color_type, sh.show_cavity = 'STUDIO', 'TEXTURE', True
    sh.background_type = 'WORLD'
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (1, 1, 1)
    w, h = size
    sc.render.resolution_x, sc.render.resolution_y = w, h
    cam = bpy.data.objects.get("OrthoCam")
    if cam is None:
        cam = bpy.data.objects.new("OrthoCam", bpy.data.cameras.new("OrthoCam"))
        sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = max(w, h) / ppm
    cam.data.clip_end = 200
    a, b = (w / 2 - origin[0]) / ppm, (origin[1] - h / 2) / ppm      # middle of the picture
    if kind == 'side':
        r, u, c = fr.dir(1, 0), fr.dir(0, 1), fr.D(a, b, -40)
    elif kind == 'front':
        r, u, c = fr.dir(0, 0, -1), fr.dir(0, 1), fr.D(-40, b, -a)
    elif kind == 'plan':
        r, u, c = fr.dir(1, 0), fr.dir(0, 0, 1), fr.D(a, 40, b)
    else:
        r, u, c = fr.dir(1, 0), fr.dir(0, 0, -1), fr.D(a, -40, -b)
    z = r.cross(u)
    m = Matrix((r, u, z)).transposed().to_4x4()
    m.translation = c
    cam.matrix_world = m
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def overlay(fr, ref, out, box, org, ppm, kind):
    """The model over a sheet, lined up pixel for pixel: crop box in sheet pixels, where the
    drawing's (0, 0) sits, pixels per metre."""
    from PIL import Image
    Image.MAX_IMAGE_PIXELS = None
    ortho(out, fr, kind, ppm, (box[2] - box[0], box[3] - box[1]), (org[0] - box[0], org[1] - box[1]))
    im = Image.open(ref).convert("RGB").crop(box)
    r = Image.open(out).convert("RGB")
    Image.composite(Image.new("RGB", im.size, (230, 0, 0)), r, im.convert("L").point(lambda v: 255 if v < 128 else 0)).save(out)


def quick(path, eye, target, lens=24, res=(960, 540)):
    """A Workbench look from anywhere (about a second), for checking fits and inside views."""
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_shadows = 'STUDIO', 'TEXTURE', True, 'BOTH', False
    sh.show_backface_culling = True                  # as the game draws it
    sh.background_type = 'WORLD'
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (.55, .65, .8)
    sc.render.resolution_x, sc.render.resolution_y = res
    cam = bpy.data.objects.get("QuickCam")
    if cam is None:
        cam = bpy.data.objects.new("QuickCam", bpy.data.cameras.new("QuickCam"))
        sc.collection.objects.link(cam)
    cam.data.lens, cam.data.clip_start, cam.data.clip_end = lens, .02, 300
    cam.location = eye
    cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def beauty(path, eye, target, lens=50, res=(1280, 720), samples=24):
    """A Cycles picture on a plain apron, for showing the person."""
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples, sc.cycles.use_denoising = samples, True
    sc.cycles.max_bounces, sc.cycles.transparent_max_bounces = 4, 8
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.view_settings.view_transform = 'AgX'
    w = sc.world or bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background") or w.node_tree.nodes.new("ShaderNodeBackground")
    bg.inputs[0].default_value = (0.55, 0.68, 0.85, 1)
    bg.inputs[1].default_value = 0.9
    if bpy.data.objects.get("Apron") is None:
        S.mesh_object("Apron", [(-200, -200, 0), (200, -200, 0), (200, 200, 0), (-200, 200, 0)], [(0, 1, 2, 3)],
                      S.material("ApronMat", (0.36, 0.33, 0.27), 0.95))
        sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
        sun.data.energy, sun.data.angle = 4.0, 0.01
        sun.rotation_euler = (math.radians(40), math.radians(12), math.radians(140))
        sc.collection.objects.link(sun)
    bpy.data.objects["Apron"].hide_render = eye[2] < 0              # looked at from below, in the air
    cam = bpy.data.objects.get("BeautyCam")
    if cam is None:
        cam = bpy.data.objects.new("BeautyCam", bpy.data.cameras.new("BeautyCam"))
        sc.collection.objects.link(cam)
    cam.data.lens, cam.data.clip_start = lens, 0.03
    cam.location = eye
    cam.rotation_euler = (Vector(target) - Vector(eye)).to_track_quat('-Z', 'Y').to_euler()
    sc.camera = cam
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def sheet(b, views, out, names, cols=2):
    """Quick views side by side in one picture. A view returns (eye, target, lens[, frame, hidden])."""
    from PIL import Image
    ims = []
    for n in names:
        v = views[n](b)
        bpy.context.scene.frame_set(v[3] if len(v) > 3 else 1)
        hide = [o for o in bpy.data.objects if o.name.startswith(tuple(v[4]) if len(v) > 4 else ("\0",))]
        for o in hide:
            o.hide_render = True
        p = out + ".tmp.png"
        quick(p, *v[:3])
        ims.append(Image.open(p).convert("RGB"))
        for o in hide:
            o.hide_render = False
    w, h = ims[0].size
    W = Image.new("RGB", (w * cols, h * ((len(ims) + cols - 1) // cols)))
    for i, im in enumerate(ims):
        W.paste(im, ((i % cols) * w, (i // cols) * h))
    W.save(out)


def write_dials(name, b, kinds, screens=None):
    """data/cockpits entry: which painted dials the game draws live, and where (Godot frame).
    screens: {region: [(u, v, w, h, page)]} painted displays that get a live page."""
    import json
    import os
    g = lambda v: [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]       # noqa: E731
    out, scr = [], []
    for rg, f, w, h in b.live:
        for u, v, sw, sh, page in (screens or {}).get(rg, []):
            scr.append({"center": g(f.p(u - w / 2, v - h / 2, .0025)), "normal": g(f.n), "up": g(f.up), "size": [round(sw, 4), round(sh, 4)], "page": page})
        for i, kind in kinds.get(rg, {}).items():
            u, v, r, _ = b.atlas.dials[rg][i]
            d = {"center": g(f.p(u - w / 2, v - h / 2, .0025)), "normal": g(f.n), "up": g(f.up), "radius": round(r, 4)}
            if isinstance(kind, tuple):          # (kind, zero, sweep, full): the painted face stays, with its own scale
                d["scale"] = [round(q, 4) for q in kind[1:]]
                kind = kind[0]
            d["kind"] = kind
            out.append(d)
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "cockpits", name + ".json")
    with open(path, "w") as f:
        f.write('{\n "screens": [' + ("\n  " + ",\n  ".join(json.dumps(d) for d in scr) if scr else "") + '],\n "dials": [\n  ' + ",\n  ".join(json.dumps(d) for d in out) + "]\n}\n")

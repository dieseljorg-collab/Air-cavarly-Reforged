"""Small modelling helpers for the M1A1 build (tools/abrams/), for headless Blender (bpy).

Model frame: nose +Y, up +Z, right +X, metres, origin on the ground under the hull's middle.
A Part gathers geometry by material name and becomes one mesh object.
"""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix


class Part:
    def __init__(self, name, origin=(0, 0, 0)):
        self.name = name
        self.origin = Vector(origin)
        self.bm = bmesh.new()
        self.mats = []
        self.mx = Matrix.Identity(4)      # applied to everything added

    def _mat(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def add(self, verts, faces, mat, smooth=False):
        k = self._mat(mat)
        vs = [self.bm.verts.new(self.mx @ Vector(v)) for v in verts]
        out = []
        for f in faces:
            try:
                fc = self.bm.faces.new([vs[i] for i in f])
            except ValueError:
                continue
            fc.material_index = k
            fc.smooth = smooth
            out.append(fc)
        return vs, out

    # --- solids ----------------------------------------------------------------------------
    def hexa(self, p, mat, bevel=0.0):
        """Eight corners: bottom four (counter-clockwise from above), then the top four."""
        f = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        vs, fs = self.add(p, f, mat)
        if bevel > 0:
            self._bevel(vs, fs, bevel, mat)

    def _bevel(self, vs, fs, w, mat):
        es = {e for f in fs for e in f.edges}
        bmesh.ops.bevel(self.bm, geom=list(es) + vs, offset=w, segments=1, affect='EDGES', profile=0.5,
                        material=self._mat(mat))

    def box(self, c, s, mat, bevel=0.0, rot=None):
        x, y, z = s[0] / 2, s[1] / 2, s[2] / 2
        m = Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix.Identity(4))
        p = [m @ Vector(q) for q in [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z),
                                     (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]]
        self.hexa(p, mat, bevel)

    def span(self, a, b, mat, bevel=0.0):
        """A box from corner a to corner b."""
        self.box([(a[i] + b[i]) / 2 for i in range(3)], [abs(a[i] - b[i]) for i in range(3)], mat, bevel)

    def prism(self, poly, axis, a, b, mat, bevel=0.0, smooth=False):
        """A flat outline pulled along `axis` ('x': (y, z) points, 'y': (x, z), 'z': (x, y))."""
        n = len(poly)

        def at(p, t):
            return {'x': (t, p[0], p[1]), 'y': (p[0], t, p[1]), 'z': (p[0], p[1], t)}[axis]
        v = [at(p, a) for p in poly] + [at(p, b) for p in poly]
        f = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
        f += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
        vs, fs = self.add(v, f, mat, smooth)
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        if bevel > 0:
            self._bevel(vs, fs, bevel, mat)

    def loft(self, rings, mat, smooth=False, cap=True, closed=True):
        """Rings of the same number of points, skinned one to the next."""
        n = len(rings[0])
        v = [p for r in rings for p in r]
        f = []
        for k in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                f.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
        vs, fs = self.add(v, f, mat, smooth)
        if cap:
            for r, idx in ((0, range(n)), (len(rings) - 1, range(n - 1, -1, -1))):
                fc = self.bm.faces.new([vs[r * n + i] for i in idx])
                fc.material_index = self._mat(mat)
                fs.append(fc)
        bmesh.ops.recalc_face_normals(self.bm, faces=fs)
        return vs, fs

    def lathe(self, prof, centre, axis, mat, seg=16, smooth=True, offs=None, cap=True):
        """(radius, distance along axis) pairs spun round `axis`; `offs` shifts each ring."""
        ax = Vector(axis).normalized()
        u = ax.orthogonal().normalized() if abs(ax.z) > 0.9 else Vector((0, 0, 1)).cross(ax).normalized()
        w = ax.cross(u)
        c = Vector(centre)
        rings = []
        for k, (r, t) in enumerate(prof):
            o = Vector(offs[k]) if offs else Vector()
            rings.append([c + ax * t + o + (u * math.cos(a) + w * math.sin(a)) * max(r, 1e-4)
                          for a in [math.tau * (i + 0.5) / seg for i in range(seg)]])
        return self.loft(rings, mat, smooth, cap)

    def facing(self, made, point):
        """Turn the faces of a loft or lathe to look at a point: for walls seen from inside."""
        for f in made[1]:
            f.normal_update()
            if f.normal.dot(self.mx @ Vector(point) - f.calc_center_median()) < 0:
                f.normal_flip()

    def cyl(self, a, b, r, mat, seg=10, smooth=True, r2=None):
        a, b = Vector(a), Vector(b)
        self.lathe([(r, 0), (r if r2 is None else r2, (b - a).length)], a, b - a, mat, seg, smooth)

    def pipe(self, pts, r, mat, seg=6, close=False):
        """A round bar along a line of points."""
        pts = [Vector(p) for p in pts]
        n = len(pts)
        rings = []
        for i, p in enumerate(pts):
            a = pts[i - 1] if i > 0 else (pts[-1] if close else p)
            b = pts[(i + 1) % n] if (i < n - 1 or close) else p
            t = ((b - p).normalized() if b != p else Vector()) + ((p - a).normalized() if a != p else Vector())
            t.normalize()
            up = Vector((0, 0, 1)) if abs(t.z) < 0.95 else Vector((0, 1, 0))
            u = t.cross(up).normalized()
            w = u.cross(t)
            rings.append([p + (u * math.cos(k * math.tau / seg) + w * math.sin(k * math.tau / seg)) * r for k in range(seg)])
        if close:
            rings.append(rings[0])
        self.loft(rings, mat, True, cap=not close)

    def bolts(self, pts, axis, r, h, mat, seg=6):
        for p in pts:
            self.lathe([(r, 0), (r, h)], p, axis, mat, seg, False)

    def label(self, c, right, up, w, h, rect, mat="Panel"):
        """A flat picture: `rect` is its (u0, v0, u1, v1) in the panel sheet. It faces right x up."""
        c, r, u = Vector(c), Vector(right).normalized() * (w / 2), Vector(up).normalized() * (h / 2)
        _, fs = self.add([c - r - u, c + r - u, c + r + u, c - r + u], [(0, 1, 2, 3)], mat)
        uv = self.bm.loops.layers.uv.get("Panel") or self.bm.loops.layers.uv.new("Panel")
        for f in fs:
            for lp, (a, b) in zip(f.loops, ((0, 1), (2, 1), (2, 3), (0, 3))):
                lp[uv].uv = (rect[a], rect[b])

    def sheet(self, loops, mat, up):
        """A flat plate with holes: the outline first, then each hole, all in one plane."""
        k = self._mat(mat)
        es = []
        for lp in loops:
            vs = [self.bm.verts.new(self.mx @ Vector(p)) for p in lp]
            es += [self.bm.edges.new((vs[i], vs[(i + 1) % len(vs)])) for i in range(len(vs))]
        got = bmesh.ops.triangle_fill(self.bm, edges=es, use_beauty=True)
        for f in got["geom"]:
            if isinstance(f, bmesh.types.BMFace):
                f.material_index = k
                f.normal_update()
                if f.normal.dot(Vector(up)) < 0:
                    f.normal_flip()

    # --- into Blender ------------------------------------------------------------------------
    def build(self, parent=None, sharp=35.0):
        me = bpy.data.meshes.new(self.name)
        self.bm.transform(Matrix.Translation(-self.origin))
        self.bm.normal_update()
        self.bm.to_mesh(me)
        for m in self.mats:
            me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
        me.set_sharp_from_angle(angle=math.radians(sharp))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        if parent:
            ob.parent = parent
            ob.location = self.origin - Vector(parent["at"])
        else:
            ob.location = self.origin
        ob["at"] = self.origin
        return ob

"""Shaping with Blender's own tools: a Solid is a Blender object that starts as a primitive or a drawn outline
and is worked on with Extrude, Bisect (knife), Loop Cut, and the Bevel, Boolean, Mirror, Solidify, Array,
Subdivision, Displace, Shrinkwrap, Screw and Decimate modifiers, the way one works by hand in the editor.
`to(part, material)` applies it all and puts the result into one of the kit's parts.

    hull = extrude(profile, 'x', -1.7, 1.7)
    hull.slice((0, 2, 1.6), (0, .2, 1)).cut(cube((1.4, 0, .5), (.7, 9, 1))).bevel(.015).to(b, PAINT)

Parts made with craft.Part get weighted normals: a flat plate stays flat in the light and only its rounded edge
catches the sun, which is what makes a welded hull look real without more triangles.
"""
import math
import bpy
import bmesh
import kit
from mathutils import Matrix, Vector

V = Vector


class Part(kit.Part):
    def build(self, parent=None, sharp=35.0):
        weld = [i for i, e in enumerate(self.bm.edges) if not e.smooth]       # Solid.to marked them
        ob = super().build(parent, sharp)
        for i in weld:
            ob.data.edges[i].use_edge_sharp = True
        m = ob.modifiers.new("light", 'WEIGHTED_NORMAL')
        m.keep_sharp, m.weight, m.mode = True, 90, 'FACE_AREA'
        bpy.ops.object.select_all(action='DESELECT')
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.modifier_apply(modifier="light")
        ob.select_set(False)
        return ob


def _focus(ob):
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def _material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Solid:
    def __init__(self, ob):
        self.ob = ob
        self.smooth = True
        ob.data.materials.clear()

    # --- edit mode ---------------------------------------------------------------------------------
    def _edit(self, fn):
        _focus(self.ob)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        fn()
        bpy.ops.object.mode_set(mode='OBJECT')
        return self

    def slice(self, at, normal):
        """Knife through a plane and throw away what lies on the normal's side; the cut is closed."""
        self.apply()
        return self._edit(lambda: bpy.ops.mesh.bisect(plane_co=at, plane_no=V(normal).normalized(), use_fill=True, clear_outer=True))

    def loops(self, n):
        """Loop cuts: every face divided n times."""
        self.apply()
        return self._edit(lambda: bpy.ops.mesh.subdivide(number_cuts=n))

    def taper(self, where, scale, pivot):
        """Scale the vertices for which where(co) holds about `pivot`: a selected end pulled in."""
        self.apply()
        p, s = V(pivot), V(scale)
        for v in self.ob.data.vertices:
            if where(v.co):
                v.co = p + V(a * b for a, b in zip(v.co - p, s))
        return self

    def move(self, where, by):
        self.apply()
        for v in self.ob.data.vertices:
            if where(v.co):
                v.co += V(by)
        return self

    def proportional(self, at, by, radius):
        """Grab a point with proportional editing: what is near follows it."""
        self.apply()
        at, by = V(at), V(by)
        for v in self.ob.data.vertices:
            f = max(0.0, 1 - (v.co - at).length / radius)
            v.co += by * (f * f * (3 - 2 * f))
        return self

    # --- modifiers ---------------------------------------------------------------------------------
    def _mod(self, kind, **kw):
        m = self.ob.modifiers.new(kind, kind)
        for k, v in kw.items():
            setattr(m, k, v)
        return self

    def bevel(self, w, seg=2, angle=28, hold=True):
        return self._mod('BEVEL', width=w, segments=seg, limit_method='ANGLE', angle_limit=math.radians(angle), use_clamp_overlap=hold, harden_normals=False, miter_outer='MITER_ARC' if seg > 2 else 'MITER_SHARP')

    def _bool(self, others, op, mat):
        for o in others:
            o.apply()
            if mat:
                o.ob.data.materials.clear()
                o.ob.data.materials.append(_material(mat))
                if not self.ob.data.materials:
                    self.ob.data.materials.append(_material("Self"))
            self._mod('BOOLEAN', operation=op, object=o.ob, solver='EXACT', material_mode='TRANSFER')
            self.apply()
            bpy.data.objects.remove(o.ob)
        return self

    def cut(self, *others, mat=None):
        """Boolean difference; `mat` colours the walls and the floor of the hole."""
        return self._bool(others, 'DIFFERENCE', mat)

    def join(self, *others, mat=None):
        return self._bool(others, 'UNION', mat)

    def mirror(self, axis=0):
        """Mirrored over x = 0 as in the editor."""
        empty = bpy.data.objects.new("middle", None)
        bpy.context.scene.collection.objects.link(empty)
        self._mod('MIRROR', use_axis=[i == axis for i in range(3)], mirror_object=empty, use_clip=True)
        self.apply()
        bpy.data.objects.remove(empty)
        return self

    def solidify(self, t, offset=-1.0):
        return self._mod('SOLIDIFY', thickness=t, offset=offset, use_even_offset=True)

    def subsurf(self, n=1, simple=False):
        return self._mod('SUBSURF', levels=n, render_levels=n, subdivision_type='SIMPLE' if simple else 'CATMULL_CLARK')

    def array(self, n, step):
        return self._mod('ARRAY', count=n, use_relative_offset=False, use_constant_offset=True, constant_offset_displace=V(step))

    def crumple(self, strength, size=.15, seed=0):
        """Displace with a cloud texture: canvas, nets, packs."""
        t = bpy.data.textures.new("folds", 'CLOUDS')
        t.noise_scale = size
        t.noise_depth = 2
        empty = bpy.data.objects.new("folds", None)
        empty.location = (seed * 3.7, seed * 1.3, seed * 2.1)
        bpy.context.scene.collection.objects.link(empty)
        bpy.context.view_layer.update()
        self._mod('DISPLACE', texture=t, strength=strength, mid_level=.5, texture_coords='OBJECT', texture_coords_object=empty)
        self.apply()
        bpy.data.objects.remove(empty)
        return self

    def relax(self, factor=.5, times=2):
        """The Smooth brush over the whole thing."""
        return self._mod('SMOOTH', factor=factor, iterations=times)

    def decimate(self, ratio):
        return self._mod('DECIMATE', ratio=ratio)

    def drape(self, target, off=.005):
        """Shrinkwrap onto another solid."""
        target.apply()
        self._mod('SHRINKWRAP', target=target.ob, offset=off, wrap_method='NEAREST_SURFACEPOINT')
        self.apply()
        return self

    def turn(self, m):
        self.apply()
        self.ob.data.transform(m.to_4x4())
        return self

    def copy(self):
        self.apply()
        ob = self.ob.copy()
        ob.data = self.ob.data.copy()
        bpy.context.scene.collection.objects.link(ob)
        s = Solid.__new__(Solid)
        s.ob, s.smooth = ob, self.smooth
        return s

    def apply(self):
        if self.ob.modifiers:
            dg = bpy.context.evaluated_depsgraph_get()
            dg.update()
            me = bpy.data.meshes.new_from_object(self.ob.evaluated_get(dg), depsgraph=dg)
            self.ob.modifiers.clear()
            self.ob.data = me
        return self

    def to(self, part, mat=kit.PAINT, smooth=True):
        """Into `part`, in its frame (mirrored and turned with it)."""
        self.apply()
        bm = bmesh.new()
        bm.from_mesh(self.ob.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=.0004)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=.0004)
        bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(.4), verts=bm.verts, edges=bm.edges, delimit={'MATERIAL'})
        # two big plates that meet at a shallow angle keep a crisp weld line between them
        bm.normal_update()
        crisp = [e for e in bm.edges if len(e.link_faces) == 2 and min(f.calc_area() for f in e.link_faces) > .03 and e.calc_face_angle(0) > math.radians(3)]
        big = [f for f in bm.faces if len(f.verts) > 4]
        bmesh.ops.triangulate(bm, faces=big, ngon_method='BEAUTY')
        bm.verts.index_update()
        names = [m.name if m else "Self" for m in self.ob.data.materials]
        co = [v.co.copy() for v in bm.verts]
        crisp = [tuple(v.index for v in e.verts) for e in crisp if e.is_valid]
        groups = {}
        for f in bm.faces:
            n = names[f.material_index] if f.material_index < len(names) else "Self"
            groups.setdefault(mat if n.startswith("Self") else n, []).append(tuple(v.index for v in f.verts))
        flip = part.mx.determinant() < 0
        vs = [part.bm.verts.new(part.mx @ c) for c in co]
        for m, fs in groups.items():
            k = part._mat(m)
            for f in fs:
                try:
                    g = part.bm.faces.new([vs[i] for i in (reversed(f) if flip else f)])
                except ValueError:
                    continue
                g.material_index, g.smooth = k, smooth
        for a, b in crisp:
            e = part.bm.edges.get((vs[a], vs[b]))
            if e:
                e.smooth = False
        bm.free()
        bpy.data.objects.remove(self.ob)
        return part


# --- what one starts from ---------------------------------------------------------------------------------
def cube(c, s, rot=None):
    """A cube of size s with its middle at c."""
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = Solid(bpy.context.object)
    return o.turn(Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix.Identity(4)) @ Matrix.Diagonal((*s, 1)))


def span(a, b):
    return cube([(p + q) / 2 for p, q in zip(a, b)], [abs(p - q) for p, q in zip(a, b)])


def tube(a, b, r, seg=24, r2=None):
    """A cylinder or cone from a to b."""
    a, b = V(a), V(b)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=seg, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
    o = Solid(bpy.context.object)
    return o.turn(Matrix.Translation((a + b) / 2) @ d.to_track_quat('Z', 'Y').to_matrix().to_4x4())


def ball(c, r, seg=20, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=r)
    return Solid(bpy.context.object).turn(Matrix.Translation(c))


def sheet(c, s, n=(8, 8)):
    """A flat grid, for cloth."""
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=n[0], y_subdivisions=n[1], size=1)
    return Solid(bpy.context.object).turn(Matrix.Translation(c) @ Matrix.Diagonal((s[0], s[1], 1, 1)))


def extrude(poly, axis, a, b):
    """An outline drawn in the side view ('x': (y, z)), the front view ('y': (x, z)) or the plan ('z': (x, y)),
    filled and pulled from a to b with Extrude."""
    at = {'x': lambda p, t: (t, p[0], p[1]), 'y': lambda p, t: (p[0], t, p[1]), 'z': lambda p, t: (p[0], p[1], t)}[axis]
    me = bpy.data.meshes.new("outline")
    me.from_pydata([at(p, a) for p in poly], [], [tuple(range(len(poly)))])
    ob = bpy.data.objects.new("outline", me)
    bpy.context.scene.collection.objects.link(ob)
    s = Solid(ob)

    def pull():
        bpy.ops.mesh.extrude_region_move(TRANSFORM_OT_translate=dict(value=V(at((0, 0), b)) - V(at((0, 0), a))))
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.mesh.normals_make_consistent(inside=False)
    return s._edit(pull)


def bridge(rings):
    """Outlines one behind the other, joined with Bridge Edge Loops and closed at both ends."""
    me = bpy.data.meshes.new("rings")
    n = len(rings[0])
    f = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rings) - 1) for i in range(n)]
    f += [tuple(range(n)), tuple(range(len(rings) * n - n, len(rings) * n))]
    me.from_pydata([tuple(p) for r in rings for p in r], [], f)
    ob = bpy.data.objects.new("rings", me)
    bpy.context.scene.collection.objects.link(ob)
    return Solid(ob)._edit(lambda: bpy.ops.mesh.normals_make_consistent(inside=False))


def rounded(w, h, r, n=3):
    """A rectangle with round corners as an outline for extrude()."""
    o = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            o.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return o


def lid(part, c, n, up, w, h, r, t, mat=kit.PAINT, bevel=.008, seg=3):
    """A plate with round corners lying on a wall whose outward way is n."""
    n = V(n).normalized()
    u = (V(up) - n * V(up).dot(n)).normalized()
    a = u.cross(n)
    m = Matrix.Translation(c) @ Matrix(((a.x, u.x, n.x), (a.y, u.y, n.y), (a.z, u.z, n.z))).to_4x4()
    s = extrude(rounded(w, h, r, seg), 'z', -.006, t).turn(m)
    if bevel:
        s.bevel(bevel, 1)
    return s.to(part, mat)


def cloth(part, c, s, folds=.03, size=.16, seed=1, mat=kit.CANVAS, ratio=.45, level=3, rot=None):
    """A bundle of canvas or net: a cube rounded with Subdivision, crumpled with Displace, thinned with Decimate."""
    o = cube((0, 0, 0), s).loops(1).subsurf(level - 1)
    o.apply()
    o.crumple(folds, size, seed)
    return o.decimate(ratio).turn(Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix.Identity(4))).to(part, mat)

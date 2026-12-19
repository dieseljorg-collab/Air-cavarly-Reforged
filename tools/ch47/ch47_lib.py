"""CH-47D Chinook: shared helpers for the Blender build scripts (tools/ch47/).

Run inside Blender (desktop through the MCP bridge, or headless `bpy`). Nothing here touches
the scene on import; ch47_build.py calls these. Helpers are the Mi-24 / UH-1Y set.

Frames
------
Drawing frame (D): Boeing general arrangement 145X1001 (YCH-47D / CH-47D, the person's
ch47d_ga_145x1001.png, 8000 x 2466). 134.9 px per metre (3.427 px/in: the 609.06 in overall
length, 270 in wheelbase and 466.69 in rotor spacing agree within 0.5 %). The side view draws the
fuselage level (WL 0 = row 1932.5); the static ground line through the tyres slopes 2.0 deg.
    x  aft from the nose tip (px 2840), y  up from row 2200, s  to starboard.
    WL (in) -> y = 1.983 + 0.0254 WL;  STA (in) -> x ~ 0.0254 STA - 0.578.
Model frame (Blender): nose +Y, Z up, +X starboard, origin on the ground under X_REF (half way
between the rotor hubs), the fuselage sitting PITCH nose-up on its wheels.
"""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

PPM = 134.9
PITCH = math.radians(2.0)      # fuselage nose-up on its wheels (static ground line)
HUB_F = (1.655, 4.534)         # forward rotor hub (drawing x, y); shaft tilted 9 deg forward
HUB_A = (13.512, 5.925)        # aft rotor hub; shaft tilted 4 deg forward
SHAFT_TILT_F = math.radians(9.0)
SHAFT_TILT_A = math.radians(4.0)
X_REF = 0.5 * (HUB_F[0] + HUB_A[0])
WHEEL_F = (5.646, 0.437)       # forward wheel centre (static, fully extended)
WHEEL_A = (12.485, 0.682)
TYRE_R = 0.346

_c, _s = math.cos(PITCH), math.sin(PITCH)


def ground_y(x):
    """Drawing-frame y of the ground line under drawing x (through the tyre bottoms)."""
    return WHEEL_F[1] - TYRE_R + math.tan(PITCH) * (x - WHEEL_F[0])


def _rot(x, y):
    y0 = X_REF - x
    return y0 * _c - y * _s, y0 * _s + y * _c


_gy, _gz = _rot(X_REF, ground_y(X_REF))
SHIFT_Y = -_gy
SHIFT_Z = -_gz


def D(x, y, s=0.0):
    """Drawing (x aft, y up, s starboard) -> model Vector."""
    yy, zz = _rot(x, y)
    return Vector((s, yy + SHIFT_Y, zz + SHIFT_Z))


def D_dir(dx, dy, ds=0.0):
    """A direction in the drawing frame -> model frame."""
    return D(dx, dy, ds) - D(0, 0, 0)


FUSE_ROT = Matrix.Rotation(PITCH, 4, 'X')


# --- interpolation ------------------------------------------------------------------------------

def pchip(xs, ys):
    """Monotone cubic interpolation (no overshoot) through (xs, ys). Returns f(x)."""
    n = len(xs)
    h = [xs[i + 1] - xs[i] for i in range(n - 1)]
    d = [(ys[i + 1] - ys[i]) / h[i] for i in range(n - 1)]
    m = [0.0] * n
    m[0], m[-1] = d[0], d[-1]
    for i in range(1, n - 1):
        if d[i - 1] * d[i] <= 0:
            m[i] = 0.0
        else:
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


class Loft:
    """A body of superelliptic sections along drawing x.

    stations: (x, y_bottom, y_widest, y_top, half_width, n_top, n_bottom). The half-width at
    height y is W * (1 - |t|^n)^(1/n), t = (y - y_widest) / (y_top - y_widest) above the widest
    line and (y_widest - y) / (y_widest - y_bottom) below it."""

    def __init__(self, stations, s0=0.0):
        self.st = stations
        self.s0 = s0
        xs = [r[0] for r in stations]
        self.x0, self.x1 = xs[0], xs[-1]
        self.f = [pchip(xs, [r[k] for r in stations]) for k in range(1, 7)]

    def sec(self, x):
        return [f(x) for f in self.f]     # yb, yc, yt, W, nt, nb

    def ring(self, x, n_side):
        """Points (y, s) around the section, bottom centre, up the starboard side, top, down
        port. 2 * n_side points."""
        yb, yc, yt, W, nt, nb = self.sec(x)
        pts = []
        for i in range(n_side + 1):
            a = -math.pi / 2 + math.pi * i / n_side
            ca, sa = math.cos(a), math.sin(a)
            n = nt if sa > 0 else nb
            hh = (yt - yc) if sa > 0 else (yc - yb)
            s = W * abs(ca) ** (2.0 / n)
            y = yc + hh * math.copysign(abs(sa) ** (2.0 / n), sa)
            pts.append((y, s))
        left = [(y, -s) for (y, s) in reversed(pts[1:-1])]
        return pts + left

    def half_width(self, x, y):
        yb, yc, yt, W, nt, nb = self.sec(x)
        if y >= yc:
            t = (y - yc) / max(yt - yc, 1e-6)
            n = nt
        else:
            t = (yc - y) / max(yc - yb, 1e-6)
            n = nb
        if t >= 1.0:
            return 0.0
        return W * (1 - t ** n) ** (1.0 / n)


def loft_mesh(name, loft, xs, n_side, cap_front=True, cap_back=True, s_offset=0.0, mat=None):
    verts, faces = [], []
    rings = []
    for x in xs:
        r = loft.ring(x, n_side)
        base = len(verts)
        for (y, s) in r:
            verts.append(D(x, y, s + s_offset))
        rings.append(base)
    m = 2 * n_side
    for k in range(len(xs) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(m):
            j = (i + 1) % m
            faces.append((a + i, a + j, b + j, b + i))
    if cap_front:
        c = len(verts)
        yb, yc, yt, W, nt, nb = loft.sec(xs[0])
        verts.append(D(xs[0], yc, s_offset))
        for i in range(m):
            faces.append((c, rings[0] + (i + 1) % m, rings[0] + i))
    if cap_back:
        c = len(verts)
        yb, yc, yt, W, nt, nb = loft.sec(xs[-1])
        verts.append(D(xs[-1], yc, s_offset))
        for i in range(m):
            faces.append((c, rings[-1] + i, rings[-1] + (i + 1) % m))
    ob = mesh_object(name, verts, faces, mat)
    fix_normals(ob)
    return ob


# --- objects ------------------------------------------------------------------------------------

def collection(name, parent=None):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(col)
    return col


def clear(prefixes):
    """Delete objects whose names start with any of the prefixes (and their orphan meshes)."""
    if isinstance(prefixes, str):
        prefixes = [prefixes]
    for ob in list(bpy.data.objects):
        if any(ob.name.startswith(p) for p in prefixes):
            data = ob.data
            bpy.data.objects.remove(ob, do_unlink=True)
            if data is not None and data.users == 0:
                if isinstance(data, bpy.types.Mesh):
                    bpy.data.meshes.remove(data)


def link(ob, col_name="CH47"):
    col = collection(col_name)
    for c in ob.users_collection:
        c.objects.unlink(ob)
    col.objects.link(ob)
    return ob


def mesh_object(name, verts, faces, mat=None, col="CH47", smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    link(ob, col)
    if mat is not None:
        me.materials.append(mat)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return ob


def fix_normals(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def empty(name, loc=(0, 0, 0), parent=None, col="CH47", size=0.3):
    ob = bpy.data.objects.get(name)
    if ob is None:
        ob = bpy.data.objects.new(name, None)
        link(ob, col)
    ob.empty_display_size = size
    ob.location = loc
    if parent:
        ob.parent = parent
    return ob


def parent_keep(child, parent):
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_world = mw


def set_origin(ob, point):
    """Move ob's origin to `point` (world) without moving its mesh."""
    p = Vector(point)
    mw = ob.matrix_world
    local = mw.inverted() @ p
    ob.data.transform(Matrix.Translation(-local))
    ob.matrix_world = mw @ Matrix.Translation(local)


def join(name, obs):
    obs = [o for o in obs if o is not None]
    if not obs:
        return None
    if len(obs) == 1:
        obs[0].name = name
        obs[0].data.name = name
        return obs[0]
    ctx = {"active_object": obs[0], "selected_editable_objects": obs, "selected_objects": obs,
           "object": obs[0]}
    with bpy.context.temp_override(**ctx):
        bpy.ops.object.join()
    obs[0].name = name
    obs[0].data.name = name
    return obs[0]


def apply_mods(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    old = ob.data
    ob.modifiers.clear()
    ob.data = me
    if old.users == 0:
        bpy.data.meshes.remove(old)
    return ob


def boolean(target, cutter, op='DIFFERENCE', solver='MANIFOLD', apply=True):
    """MANIFOLD by default: EXACT wiped the shelled hull on the second side's door cut."""
    m = target.modifiers.new("bool", 'BOOLEAN')
    m.operation = op
    m.object = cutter
    try:
        m.solver = solver
    except TypeError:
        solver = m.solver = 'EXACT'
    if solver == 'EXACT':
        m.use_hole_tolerant = True
    if apply:
        apply_mods(target)
    return target


# --- primitives (all in model space) -------------------------------------------------------------

def tube(name, pts, radius, segs=8, mat=None, cap=True, col="CH47", radii=None):
    """A round tube through model-space points."""
    pts = [Vector(p) for p in pts]
    verts, faces = [], []
    n = len(pts)
    prev_x = None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_x is None:
            up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
            xa = t.cross(up).normalized()
        else:
            xa = (prev_x - t * prev_x.dot(t)).normalized()
        ya = t.cross(xa).normalized()
        prev_x = xa
        r = radii[i] if radii else radius
        for k in range(segs):
            a = 2 * math.pi * k / segs
            verts.append(p + (xa * math.cos(a) + ya * math.sin(a)) * r)
    for i in range(n - 1):
        for k in range(segs):
            a, b = i * segs + k, i * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    if cap:
        faces.append(tuple(range(segs))[::-1])
        faces.append(tuple(range((n - 1) * segs, n * segs)))
    ob = mesh_object(name, verts, faces, mat, col)
    fix_normals(ob)
    return ob


def box(name, center, size, mat=None, rot=None, col="CH47", bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    link(ob, col)
    if mat:
        me.materials.append(mat)
    ob.location = center
    if rot is not None:
        ob.rotation_euler = rot
    if bevel > 0:
        b = ob.modifiers.new("bev", 'BEVEL')
        b.width = bevel
        b.segments = 2
        apply_mods(ob)
    return ob


def cylinder(name, p0, p1, r0, r1=None, segs=16, mat=None, col="CH47", cap=True):
    return tube(name, [p0, p1], r0, segs, mat, cap, col, radii=[r0, r0 if r1 is None else r1])


def uv_sphere(name, center, radius, segs=16, rings=8, mat=None, col="CH47", scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    link(ob, col)
    ob.location = center
    if mat:
        me.materials.append(mat)
    return ob


def prism(name, outline, p_from, p_to, mat=None, col="CH47"):
    """Extrude a closed outline (list of model-space points on the start plane) by p_to - p_from."""
    off = Vector(p_to) - Vector(p_from)
    n = len(outline)
    verts = [Vector(p) for p in outline] + [Vector(p) + off for p in outline]
    faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    ob = mesh_object(name, verts, faces, mat, col, smooth=False)
    fix_normals(ob)
    return ob


def wing_mesh(name, sections, mat=None, col="CH47", thick=0.12, n=12):
    """A lifting surface from sections [(le_point, chord_dir, up_dir, chord, thickness)].
    Symmetric NACA-ish profile, n points per surface. All model space."""
    verts, faces = [], []
    prof = []
    for i in range(n + 1):
        t = (1 - math.cos(math.pi * i / n)) / 2
        yt = 5 * (0.2969 * math.sqrt(t) - 0.1260 * t - 0.3516 * t * t + 0.2843 * t ** 3 - 0.1036 * t ** 4)
        prof.append((t, yt))
    ring = [(t, yt) for t, yt in prof] + [(t, -yt) for t, yt in reversed(prof[1:-1])]
    m = len(ring)
    for (le, cd, up, chord, th) in sections:
        le, cd, up = Vector(le), Vector(cd).normalized(), Vector(up).normalized()
        for (t, yt) in ring:
            verts.append(le + cd * (t * chord) + up * (yt * th * chord))
    for k in range(len(sections) - 1):
        for i in range(m):
            j = (i + 1) % m
            faces.append((k * m + i, k * m + j, (k + 1) * m + j, (k + 1) * m + i))
    faces.append(tuple(range(m))[::-1])
    last = (len(sections) - 1) * m
    faces.append(tuple(range(last, last + m)))
    ob = mesh_object(name, verts, faces, mat, col)
    fix_normals(ob)
    return ob


# --- materials ------------------------------------------------------------------------------------

def material(name, color, rough=0.6, metal=0.0, alpha=1.0, emission=None, image=None):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            mat.surface_render_method = 'BLENDED'
        except Exception:
            pass
        mat.use_backface_culling = False
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    if image is not None:
        tex = nt.nodes.get("SkinImage") or nt.nodes.new("ShaderNodeTexImage")
        tex.name = "SkinImage"
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.diffuse_color = (*color, alpha)
    return mat


def by_side_view_uv(ob, scale=0.05, layer="UVMap"):
    """UVs from the drawing side view: u = x / 20, v = (y + 2) / 6 (the skin texture's layout)."""
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name=layer)
    uv = me.uv_layers.active.data
    inv = model_to_drawing
    for poly in me.polygons:
        for li in poly.loop_indices:
            v = ob.matrix_world @ me.vertices[me.loops[li].vertex_index].co
            x, y, s = inv(v)
            uv[li].uv = (x / 20.0 + 0.0, (y + 2.0) / 6.0)


def model_to_drawing(v):
    """Inverse of D()."""
    yy, zz = v.y - SHIFT_Y, v.z - SHIFT_Z
    y0 = yy * _c + zz * _s
    y = -yy * _s + zz * _c
    return X_REF - y0, y, v.x

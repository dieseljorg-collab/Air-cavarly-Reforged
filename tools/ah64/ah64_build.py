"""AH-64A Apache build steps. exec() this file inside Blender after ah64_lib.py (see build_all.py),
then call the step functions. Each step deletes and rebuilds only its own objects.

Numbers are read off the person's AH-64D three-view (tools/ah64/README.md says how) in the
drawing frame: x aft from the TADS nose, y up from the ground, s starboard, metres. Built as the
A model: no mast radar, the short forward avionics bays (no EFAB), T700-GE-701 engines."""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

L = ah64_lib  # noqa: F821  (set by build_all.py)
D = L.D
COL = "AH64"

REF_DIR = os.environ.get("AH64_REF_DIR", r"C:\Users\diesel\Documents\AirCavalryReforged\ah64_ref")
PPM = L.PPM


def _mesh(name, verts, faces, mat=None, smooth=True):
    return L.mesh_object(name, verts, faces, mat, COL, smooth)


def tube(name, pts, r, segs=8, mat=None, cap=True, radii=None):
    return L.tube(name, pts, r, segs, mat, cap, COL, radii)


def box(name, center, size, mat=None, rot=None, bevel=0.0):
    return L.box(name, center, size, mat, rot, COL, bevel)


def cyl(name, p0, p1, r0, r1=None, segs=16, mat=None, cap=True):
    return L.cylinder(name, p0, p1, r0, r1, segs, mat, COL, cap)


def sphere(name, c, r, segs=16, rings=8, mat=None, scale=(1, 1, 1)):
    return L.uv_sphere(name, c, r, segs, rings, mat, COL, scale)


def fbox(name, x, y, s, size, mat, bevel=0.0, tilt=0.0):
    """A box in the fuselage frame: centre (x, y, s), size (lateral, along x, up)."""
    return box(name, D(x, y, s), size, mat, rot=(L.PITCH + tilt, 0, 0), bevel=bevel)


# --- reference planes ----------------------------------------------------------------------------

def _ref_empty(name, path, center, x_axis, y_axis, width_m):
    if not os.path.exists(path):
        path = os.path.splitext(path)[0] + ".jpg"
    if not os.path.exists(path):
        return None
    img = bpy.data.images.get(os.path.basename(path)) or bpy.data.images.load(path)
    ob = bpy.data.objects.get(name)
    if ob is None:
        ob = bpy.data.objects.new(name, None)
        L.link(ob, "Reference")
    ob.empty_display_type = 'IMAGE'
    ob.data = img
    ob.empty_display_size = width_m
    ob.empty_image_offset = (-0.5, -0.5)
    ob.use_empty_image_alpha = True
    ob.color[3] = 0.55
    ob.show_empty_image_only_axis_aligned = True
    x, y = Vector(x_axis).normalized(), Vector(y_axis).normalized()
    z = x.cross(y)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = center
    ob.matrix_world = m
    return ob




# ==== reused helpers ====
def rounded(points, r, n=4):
    """Round the corners of a closed 2D polygon by radius r (n points per corner)."""
    out = []
    k = len(points)
    for i in range(k):
        p0, p1, p2 = Vector(points[i - 1]), Vector(points[i]), Vector(points[(i + 1) % k])
        a, b = (p0 - p1), (p2 - p1)
        rr = min(r, a.length * 0.45, b.length * 0.45)
        a.normalize(), b.normalize()
        q0, q1 = p1 + a * rr, p1 + b * rr
        for j in range(n + 1):
            t = j / n
            out.append((q0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + q1 * t * t).to_tuple())
    return out


def _side_prism(name, poly, side, depth=(0.3, 1.6)):
    return L.prism(name, [D(x, y, side * depth[0]) for (x, y) in poly], D(0, 0, side * depth[0]), D(0, 0, side * depth[1]), col=COL)


def _through_prism(name, poly):
    return L.prism(name, [D(x, y, -1.6) for (x, y) in poly], D(0, 0, -1.6), D(0, 0, 1.6), col=COL)


def _surface_piece(name, solid, cutter, mat, sink=0.0, shell=0.0, interior=None):
    """The part of the closed hull's skin inside `cutter`: glass (sunk a little) or a shelled
    skin panel (a door)."""
    from mathutils.bvhtree import BVHTree
    bvh = BVHTree.FromObject(solid, bpy.context.evaluated_depsgraph_get())
    g = solid.copy()
    g.data = solid.data.copy()
    g.name = name
    L.link(g, COL)
    L.boolean(g, cutter, 'INTERSECT')
    bm = bmesh.new()
    bm.from_mesh(g.data)

    def near(co):
        dist = bvh.find_nearest(co)[3]
        return dist is not None and dist < 0.002
    on = {v.index: near(v.co) for v in bm.verts}
    drop = [f for f in bm.faces if not all(on[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    if sink:
        for v in bm.verts:
            loc, nrm, idx, dist = bvh.find_nearest(v.co)
            if nrm is not None:
                v.co -= nrm * sink
    bm.to_mesh(g.data)
    bm.free()
    g.data.materials.clear()
    g.data.materials.append(mat)
    if shell:
        g.data.materials.append(interior or mat)
        sol = g.modifiers.new("shell", 'SOLIDIFY')
        sol.thickness = shell
        sol.offset = -1.0
        sol.material_offset = 1
        L.apply_mods(g)
    return g


def _frame_strip(name, poly2d, to3d, r, mat):
    """A thin round frame around a closed outline (2D points mapped to model space by to3d)."""
    pts = [to3d(p) for p in poly2d]
    pts.append(pts[0])
    return tube(name, pts, r, 6, mat, cap=False)


def _blade(name, r0, r1, chord, mats, droop=0.0, tip_sweep=0.35, twist=0.0):
    """A blade along +X from the hub (model frame, at the hub height), chord along Y."""
    n = 14
    secs = []
    for i in range(n + 1):
        r = r0 + (r1 - r0) * i / n
        c = chord
        sweep = 0.0
        if r > r1 - 0.55:                      # swept, tapered tip
            t = (r - (r1 - 0.55)) / 0.55
            c = chord * (1 - 0.45 * t)
            sweep = tip_sweep * t * t
        if r < r0 + 0.6:
            c = chord * (0.55 + 0.45 * (r - r0) / 0.6)
        le = Vector((r, c * 0.25 - sweep, -droop * (r - r0) / (r1 - r0)))
        secs.append((le, Vector((0, -1, 0)), Vector((0, 0, 1)), c, 0.10))
    return L.wing_mesh(name, secs, mats["blade"], col=COL)


def _clip(ob, clip, keys, path="rotation_euler", index=None, interp='LINEAR'):
    ad = ob.animation_data or ob.animation_data_create()
    act = bpy.data.actions.new("%s_%s" % (clip, ob.name))
    ad.action = act
    for f, v in keys:
        if index is None:
            setattr(ob, path, v)
            ob.keyframe_insert(path, frame=f)
        else:
            getattr(ob, path)[index] = v
            ob.keyframe_insert(path, index=index, frame=f)
    try:
        curves = act.layers[0].strips[0].channelbags[0].fcurves
    except Exception:
        curves = act.fcurves
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = interp
    tr = ad.nla_tracks.new()
    tr.name = clip
    st = tr.strips.new(clip, 1, act)
    st.name = clip
    ad.action = None
    return tr


def _render(path, engine, res, hide):
    sc = bpy.context.scene
    sc.render.engine = engine
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    if engine == "BLENDER_WORKBENCH":
        sh = sc.display.shading
        sh.light = 'STUDIO'
        sh.color_type = 'TEXTURE'
        sh.show_cavity = True
        sh.show_shadows = False
        sh.show_object_outline = True
    hidden = []
    for ob in sc.objects:
        if any(ob.name.startswith(h) for h in hide) and not ob.hide_render:
            ob.hide_render = True
            hidden.append(ob)
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    for ob in hidden:
        ob.hide_render = False




def export_glb(path):
    sel = [o for o in L.collection(COL).all_objects]
    bpy.ops.object.select_all(action='DESELECT')
    for o in sel:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[ROOT]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_extras=True,
                              export_animations=True, export_animation_mode='NLA_TRACKS', export_apply=True,
                              export_yup=True, export_image_format='AUTO')


def tri_count():
    n = 0
    for ob in L.collection(COL).all_objects:
        if ob.type == 'MESH':
            n += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    return n


# ==== CH-47D ====================================================================================


def fbox(name, x, y, s, size, mat, bevel=0.0, tilt=0.0):
    """A box in the drawing frame: centre (x, y, s), size (lateral, along x, up)."""
    return box(name, D(x, y, s), size, mat, rot=(tilt, 0, 0), bevel=bevel)


def P(px, py, s=0.0):
    """Side-view sheet pixel (+ lateral metres) -> model point."""
    x, y = L.px_side(px, py)
    return D(x, y, s)


def sx(px):
    return (px - L.NOSE_PX) / PPM


def sy(py):
    return (L.GROUND_ROW - py) / PPM


# ==== AH-64A ====================================================================================

# crops (sheet px) for the reference planes and the overlay renders (tools/ah64/make_refs.py)
SIDE_CROP = (0, 520, 1200, 912)        # side view: x = (px - 63) / PPM, y = (889 - py) / PPM
TOP_CROP = (40, 40, 1200, 400)         # top view (centreline row 205; drawn ~4 % short, widths only)
FRONT_CROP = (700, 250, 1110, 640)     # front view: s = (906 - px) / PPM, y = (630 - py) / PPM
TOP_ROW0, TOP_NOSE_PX = 205.0, 75.0
FRONT_CX, FRONT_GROUND = 906.0, 630.0


def _side_center(crop):
    x0, y0, x1, y1 = crop
    return sx((x0 + x1) / 2), sy((y0 + y1) / 2)


def _top_center(crop):
    x0, y0, x1, y1 = crop
    return ((x0 + x1) / 2 - TOP_NOSE_PX) / PPM, (TOP_ROW0 - (y0 + y1) / 2) / PPM


def _front_center(crop):
    x0, y0, x1, y1 = crop
    return (FRONT_CX - (x0 + x1) / 2) / PPM, (FRONT_GROUND - (y0 + y1) / 2) / PPM


def build_refs():
    x0, y0, x1, y1 = SIDE_CROP
    cx, cy = _side_center(SIDE_CROP)
    _ref_empty("REF_Side", os.path.join(REF_DIR, "ref_side.png"), D(cx, cy, -3.0), L.D_dir(1, 0), L.D_dir(0, 1), (x1 - x0) / PPM)
    x0, y0, x1, y1 = TOP_CROP
    cx, cs = _top_center(TOP_CROP)
    _ref_empty("REF_Top", os.path.join(REF_DIR, "ref_top.png"), D(cx, -0.2, cs), L.D_dir(1, 0), L.D_dir(0, 0, 1), (x1 - x0) / PPM)
    x0, y0, x1, y1 = FRONT_CROP
    cs, cy = _front_center(FRONT_CROP)
    _ref_empty("REF_Front", os.path.join(REF_DIR, "ref_front.png"), D(-4.0, cy, cs), Vector((-1, 0, 0)), Vector((0, 0, 1)), (y1 - y0) / PPM)
    col = bpy.data.collections.get("Reference")
    if col:
        col.hide_render = True


# --- materials -----------------------------------------------------------------------------------

def mats():
    return {
        # US Army AH-64A: Aeroflex green-black (FS 34031), dark canopy frames
        "skin": L.material("AH64_Skin", (0.065, 0.075, 0.055), 0.75),
        "skin_dark": L.material("AH64_SkinDark", (0.045, 0.05, 0.04), 0.8),
        "glass": L.material("AH64_Glass", (0.40, 0.46, 0.48), 0.05, alpha=0.25),
        "frame": L.material("AH64_Frame", (0.04, 0.045, 0.035), 0.6),
        "dark": L.material("AH64_Dark", (0.02, 0.02, 0.02), 0.8),
        "metal": L.material("AH64_Metal", (0.40, 0.40, 0.41), 0.4, 0.8),
        "steel": L.material("AH64_Steel", (0.24, 0.24, 0.25), 0.35, 0.9),
        "interior": L.material("AH64_Interior", (0.14, 0.15, 0.14), 0.85),
        "blade": L.material("AH64_Blade", (0.05, 0.055, 0.045), 0.6),
        "seat": L.material("AH64_Seat", (0.07, 0.07, 0.065), 0.8),
        "flight_suit": L.material("AH64_FlightSuit", (0.13, 0.14, 0.09), 0.9),
        "canvas": L.material("AH64_Canvas", (0.30, 0.29, 0.20), 0.95),
        "helmet": L.material("AH64_Helmet", (0.20, 0.21, 0.17), 0.5),
        "skin_face": L.material("AH64_Face", (0.70, 0.52, 0.42), 0.7),
        "panel": L.material("AH64_Panel", (0.05, 0.055, 0.06), 0.7),
        "gauge": L.material("AH64_Gauge", (0.01, 0.01, 0.012), 0.2, emission=(0.02, 0.03, 0.02)),
        "cushion": L.material("AH64_Cushion", (0.12, 0.12, 0.10), 0.95),
        "harness": L.material("AH64_Harness", (0.22, 0.20, 0.12), 0.9),
        "screen": L.material("AH64_Screen", (0.04, 0.07, 0.05), 0.3, emission=(0.02, 0.07, 0.03)),
        "lens": L.material("AH64_Lens", (0.10, 0.08, 0.04), 0.1, 0.5),
        "exhaust": L.material("AH64_Exhaust", (0.09, 0.08, 0.07), 0.5, 0.5),
        "rubber": L.material("AH64_Rubber", (0.025, 0.025, 0.025), 0.9),
        "missile": L.material("AH64_Missile", (0.10, 0.12, 0.08), 0.6),
        "rocket": L.material("AH64_Rocket", (0.55, 0.55, 0.50), 0.5),
        "stencil": L.material("AH64_Stencil", (0.01, 0.01, 0.01), 0.7),
        "flash": L.material("AH64_Flash", (1.0, 0.75, 0.3), 0.5, emission=(1.0, 0.6, 0.2)),
        "light_red": L.material("AH64_NavRed", (0.8, 0.05, 0.05), 0.3, emission=(1.0, 0.0, 0.0)),
        "light_green": L.material("AH64_NavGreen", (0.05, 0.8, 0.1), 0.3, emission=(0.0, 1.0, 0.0)),
        "light_white": L.material("AH64_NavWhite", (0.9, 0.9, 0.9), 0.3, emission=(1.0, 1.0, 1.0)),
    }


# --- fuselage: one hard-edged loft from the nose bulkhead to the end of the boom ------------------------
# The Apache is built of flat panels: every section is a polygon (flat belly, a bottom chamfer, sides
# flaring slightly out up to the sill or shoulder, then the canopy / deck sides leaning in to a flat
# top, with a small top chamfer). Side view gives the rows (px), the top and front views the half
# widths (m): wb at the belly, ws at the sill, wt across the top; cb / ct are the chamfers.
_CORE = [
    # px, top row, bottom row, sill row, wb, ws, wt, cb, ct
    (102, 733, 787, 762, 0.26, 0.36, 0.20, 0.08, 0.06),
    (112, 727, 790, 757, 0.33, 0.45, 0.24, 0.08, 0.06),
    (128, 736, 793, 758, 0.40, 0.50, 0.30, 0.09, 0.06),
    (158, 747, 797, 750, 0.45, 0.53, 0.46, 0.10, 0.04),
    (180, 722, 799, 748, 0.47, 0.55, 0.30, 0.10, 0.02),
    (200, 701, 801, 747, 0.49, 0.56, 0.27, 0.10, 0.02),
    (230, 686, 804, 746, 0.51, 0.57, 0.27, 0.10, 0.02),
    (270, 673, 808, 744, 0.52, 0.58, 0.28, 0.10, 0.02),
    (300, 668, 812, 743, 0.53, 0.59, 0.29, 0.10, 0.02),
    (340, 667, 817, 742, 0.54, 0.60, 0.30, 0.10, 0.02),
    (358, 654, 818, 742, 0.55, 0.61, 0.42, 0.10, 0.08),
    (400, 655, 822, 742, 0.56, 0.63, 0.48, 0.10, 0.10),
    (480, 661, 828, 742, 0.56, 0.63, 0.48, 0.10, 0.10),
    (530, 676, 830, 745, 0.55, 0.62, 0.45, 0.10, 0.10),
    (600, 698, 833, 748, 0.52, 0.59, 0.40, 0.10, 0.10),
    (636, 706, 835, 752, 0.50, 0.57, 0.38, 0.10, 0.10),
    (668, 749, 837, 778, 0.45, 0.53, 0.36, 0.09, 0.08),
    (700, 751, 838, 788, 0.43, 0.51, 0.34, 0.09, 0.08),
    (800, 765, 842, 800, 0.36, 0.43, 0.28, 0.08, 0.07),
    (900, 777, 845, 810, 0.27, 0.34, 0.22, 0.07, 0.06),
    (1000, 789, 847, 818, 0.20, 0.26, 0.17, 0.05, 0.05),
    (1068, 795, 848, 822, 0.16, 0.21, 0.14, 0.04, 0.04),
]


class PolyLoft:
    """Hard-edged sections along drawing x. Each station: (x, yb, ys, yt, wb, ws, wt, cb, ct[, ledge])."""

    def __init__(self, stations):
        self.st = stations
        xs = [r[0] for r in stations]
        self.x0, self.x1 = xs[0], xs[-1]
        self.f = [L.pchip(xs, [r[k] for r in stations]) for k in range(1, 9)]
        self.f_ledge = L.pchip(xs, [(r[9] if len(r) > 9 else 0.0) for r in stations])

    def sec(self, x):
        return [f(x) for f in self.f]

    def half(self, x):
        """Starboard outline from the belly centre to the top centre: [(y, s)]."""
        yb, ys, yt, wb, ws, wt, cb, ct = self.sec(x)
        cb = min(cb, 0.45 * (ys - yb), 0.45 * wb)
        ct = min(ct, 0.45 * max(yt - ys, 0.0), 0.45 * wt)
        k = (ws - wb) / max(ys - yb, 1e-6)
        lg = max(0.0, self.f_ledge(x))
        pts = [(yb, 0.0), (yb, wb - cb), (yb + cb, wb + k * cb), (ys, ws)]
        if yt - ys > 0.05:
            y1 = ys + 0.012
            w1 = ws - lg
            kt = (wt - w1) / (yt - y1)
            pts += [(y1, w1), (yt - ct, wt - kt * ct), (yt, wt - ct * 1.2)]
        else:
            pts += [(ys + 0.5 * (yt - ys), ws - 0.01), (yt, ws - 0.03), (yt, ws - 0.04)]
        pts.append((yt, 0.0))
        return pts

    def ring(self, x, n_side=None):
        h = self.half(x)
        while len(h) < 8:                   # same point count everywhere (doubled corner)
            h.insert(-1, h[-2])
        right = h
        left = [(y, -s) for (y, s) in reversed(h[1:-1])]
        return right + left

    def half_width(self, x, y):
        h = self.half(x)
        for (y0, s0), (y1, s1) in zip(h, h[1:]):
            if y0 <= y <= y1 and y1 > y0:
                return s0 + (s1 - s0) * (y - y0) / (y1 - y0)
        return 0.0


# the canopy sits on a ledge: its base is this much narrower than the fuselage sides under it
_LEDGE = {158: 0.05, 180: 0.07, 200: 0.07, 230: 0.07, 270: 0.07, 300: 0.07, 340: 0.07, 358: 0.03}


def core_stations():
    return [(sx(px), sy(bot), sy(sill), sy(top), wb, ws, wt, cb, ct, _LEDGE.get(px, 0.0))
            for px, top, bot, sill, wb, ws, wt, cb, ct in _CORE]


CORE = core_stations()
core_loft = PolyLoft(CORE)


def poly_loft_mesh(name, loft, xs, mat, s_offset=0.0, sharp_deg=28.0):
    verts, faces, rings = [], [], []
    for x in xs:
        r = loft.ring(x)
        rings.append(len(verts))
        for (y, s) in r:
            verts.append(D(x, y, s + s_offset))
    m = len(loft.ring(xs[0]))
    for k in range(len(xs) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(m):
            j = (i + 1) % m
            faces.append((a + i, a + j, b + j, b + i))
    faces.append(tuple(rings[0] + i for i in range(m))[::-1])
    faces.append(tuple(rings[-1] + i for i in range(m)))
    ob = _mesh(name, verts, faces, mat)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(ob.data)
    bm.free()
    L.fix_normals(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.set_sharp_from_angle(angle=math.radians(sharp_deg))
    return ob


def _loft_xs(stations, step):
    xs = []
    for (a, *_), (b, *_) in zip(stations, stations[1:]):
        n = max(1, int(math.ceil((b - a) / step)))
        xs += [a + (b - a) * i / n for i in range(n)]
    return xs + [stations[-1][0]]


# forward avionics bays (the cheek sponsons): side view top row 750, bottom follows the belly;
# outer edge 1.10 m from the centreline (top view), the AH-64A's short ones end at the wing's
# trailing edge (the D's long EFAB extension in the drawing is left off)
FAB_S = 0.80
_FAB = [
    (124, 766, 787, 0.05),
    (130, 755, 795, 0.18),
    (145, 751, 799, 0.26),
    (180, 750, 803, 0.30),
    (360, 750, 817, 0.30),
    (450, 751, 822, 0.30),
    (495, 754, 820, 0.26),
    (520, 762, 812, 0.14),
    (532, 772, 802, 0.03),
]


def fab_stations():
    # a slab-sided box: flat top, vertical outer wall, a big chamfer along the outer bottom edge
    return [(sx(px), sy(b), sy(t) - 0.02, sy(t), w, w, w * 0.92, min(0.12, w * 0.4), min(0.04, w * 0.2))
            for px, t, b, w in _FAB]


def build_fuselage(m):
    L.clear(["AH64_Core", "AH64_FAB"])
    core = poly_loft_mesh("AH64_Core", core_loft, _loft_xs(CORE, 0.08), m["skin"])
    out = [core]
    fl = PolyLoft(fab_stations())
    for side in (1, -1):
        out.append(poly_loft_mesh("AH64_FAB_" + ("R" if side > 0 else "L"), fl, _loft_xs(fl.st, 0.08), m["skin"], s_offset=side * FAB_S))
    return out


# --- canopy: flat panes in heavy frames, traced from the side view ------------------------------------
# Two glazed bays: the CPG's (windscreen + side window, from the nose up to the blast-shield post)
# and the pilot's (side window and roof up to the slanted rear frame). Under the windows and on the
# double post between the bays it is opaque skin, as on the real aircraft.
CANOPY_PANES = [
    [(160, 750), (171, 726), (188, 698), (230, 684), (270, 673), (270, 720), (210, 737)],   # CPG
    [(279, 672), (320, 671), (356, 670), (344, 697), (331, 722), (279, 729)],              # pilot
]
FRAME_X_PX = [188, 229, 270, 279, 320]   # windscreen header, CPG roof bow, blast-shield post, pilot roof bow


def build_canopy(m):
    L.clear(["AH64_Canopy", "AH64_Glass", "AH64_CanopyFrame"])
    solid = bpy.data.objects["AH64_Core"]
    glass = []
    polys = []
    for i, pane in enumerate(CANOPY_PANES):
        poly = [L.px_side(px, py) for px, py in pane]
        polys.append(poly)
        cut = L.prism("TMP_can%d" % i, [D(x, y, -1.0) for x, y in poly], D(0, 0, -1.0), D(0, 0, 1.0), col=COL)
        glass.append(_surface_piece("AH64_Glass%d" % i, solid, cut, m["glass"], sink=0.0))
        L.boolean(solid, cut, 'DIFFERENCE')       # open the skin under the glass (the crew show through)
        bpy.data.objects.remove(cut, do_unlink=True)
    glass = L.join("AH64_Glass", glass)
    parts = []
    # frames round every pane, both sides, riding on the skin; flat-ish square section like the real ones
    for i, poly in enumerate(polys):
        for side in (1, -1):
            pts = []
            for (x, y) in poly + [poly[0]]:
                yt = core_loft.sec(x)[2]
                yy = min(y, yt - 0.015)
                pts.append(D(x, yy, side * (core_loft.half_width(x, yy) + 0.012)))
            # subdivide long straight runs so the frame follows the curved skin
            fine = [pts[0]]
            for q in pts[1:]:
                a = fine[-1]
                n = max(1, int((q - a).length / 0.10))
                for k in range(1, n + 1):
                    v = a.lerp(q, k / n)
                    xd = X_OF(v)
                    yd = v.z
                    yt = core_loft.sec(xd)[2]
                    yd = min(yd, yt - 0.015)
                    fine.append(D(xd, yd, side * (core_loft.half_width(xd, yd) + 0.012)))
            parts.append(tube("AH64_CanopyFrame_P%d%d" % (i, side), fine, 0.028, 4, m["frame"], cap=False))
    # bows across the roof at the frame stations, and the roof's centre spine
    for px in FRAME_X_PX:
        x = sx(px)
        sill = sy(735)
        pts = []
        for (y, s) in core_loft.ring(x):
            if y >= sill - 0.02:
                q = D(x, y + 0.012, s + math.copysign(0.014, s) if abs(s) > 1e-6 else 0.0)
                if not pts or (q - pts[-1]).length > 1e-4:
                    pts.append(q)
        if len(pts) > 2:
            parts.append(tube("AH64_CanopyFrame_Bow%d" % px, pts, 0.035, 4, m["frame"], cap=True))
    spine = []
    for k in range(26):
        x = sx(188) + (sx(356) - sx(188)) * k / 25
        spine.append(D(x, core_loft.sec(x)[2] + 0.012, 0.0))
    parts.append(tube("AH64_CanopyFrame_Spine", spine, 0.03, 4, m["frame"]))
    # door hinges / handles and the windscreen wiper base
    for side in (1, -1):
        parts.append(fbox("AH64_Canopy_Handle%d" % side, sx(250), sy(712), side * (core_loft.half_width(sx(250), sy(712)) + 0.03), (0.02, 0.10, 0.03), m["metal"]))
        parts.append(fbox("AH64_Canopy_Handle2%d" % side, sx(305), sy(708), side * (core_loft.half_width(sx(305), sy(708)) + 0.03), (0.02, 0.10, 0.03), m["metal"]))
    return [glass, L.join("AH64_CanopyFrame", parts)]


def X_OF(v):
    """Model point -> drawing x."""
    return L.X_REF - v.y


# --- nose: TADS turret (sight) and PNVS (pilot's night vision) ---------------------------------------
# Both sit ON the nose, no gaps: the TADS is a big drum (0.76 m across) whose back half is buried in
# the nose bulkhead (side view px 64-118, rows 733-789); the PNVS is a small turret sitting right on
# top of the nose above it (px 96-116, rows 708-730). Front view: day sight window starboard, FLIR port.
TADS_X, TADS_Y0, TADS_Y1, TADS_R = 0.42, 1.37, 2.13, 0.38
PNVS_X, PNVS_Y, PNVS_R = 0.62, 2.33, 0.13


def build_nose(m):
    L.clear(["AH64_TADS", "AH64_PNVS"])
    c0, c1 = D(TADS_X, TADS_Y0 + 0.10), D(TADS_X, TADS_Y1)
    fwd = Vector((0, 1, 0))
    up = Vector((0, 0, 1))
    mid = D(TADS_X, 0.5 * (TADS_Y0 + TADS_Y1))
    drum = cyl("AH64_TADS_Drum", c0, c1, TADS_R, segs=40, mat=m["skin"])
    b = drum.modifiers.new("bev", 'BEVEL')
    b.width = 0.06
    b.segments = 3
    b.limit_method = 'ANGLE'
    L.apply_mods(drum)
    parts = [
        drum,
        # rounded bottom of the turret
        sphere("AH64_TADS_Bottom", c0, TADS_R, 40, 10, m["skin"], scale=(1.0, 1.0, 0.30)),
        # mount collar where the turret meets the nose bulkhead (fills the joint)
        fbox("AH64_TADS_Collar", 0.66, 0.5 * (TADS_Y0 + TADS_Y1) + 0.04, 0, (0.66, 0.30, 0.80), m["skin"], bevel=0.05),
        # day sight / DVO window (starboard) and the two FLIR / laser windows (port)
        box("AH64_TADS_DayWin", mid + fwd * (TADS_R - 0.03) + Vector((0.17, 0, 0.04)), (0.26, 0.06, 0.30), m["lens"], bevel=0.03),
        cyl("AH64_TADS_FlirWin", mid + fwd * (TADS_R - 0.04) + Vector((-0.17, 0, 0.12)), mid + fwd * (TADS_R + 0.02) + Vector((-0.17, 0, 0.12)), 0.09, segs=20, mat=m["lens"]),
        cyl("AH64_TADS_LaserWin", mid + fwd * (TADS_R - 0.04) + Vector((-0.17, 0, -0.12)), mid + fwd * (TADS_R + 0.02) + Vector((-0.17, 0, -0.12)), 0.07, segs=20, mat=m["lens"]),
        box("AH64_TADS_Split", mid + fwd * (TADS_R + 0.0), (0.035, 0.04, 0.62), m["skin_dark"]),
    ]
    turret = L.join("AH64_TADS", parts)
    # PNVS: turret on a short collar sitting on the nose top, window forward
    pc = D(PNVS_X, PNVS_Y)
    yt = core_loft.sec(PNVS_X + 0.05)[2]
    pnvs = L.join("AH64_PNVS", [
        cyl("AH64_PNVS_Base", D(PNVS_X + 0.04, yt - 0.06), D(PNVS_X + 0.04, PNVS_Y - 0.06), PNVS_R + 0.03, segs=24, mat=m["skin"]),
        sphere("AH64_PNVS_Head", pc, PNVS_R, 24, 12, m["skin"], scale=(1.0, 1.0, 0.85)),
        cyl("AH64_PNVS_Win", pc + fwd * (PNVS_R - 0.04), pc + fwd * (PNVS_R + 0.01), 0.075, segs=20, mat=m["lens"]),
    ])
    return [turret, pnvs]


# --- engines: two T700s high on the sides, black-hole IR suppressors behind -------------------------
# Traced: nacelle px 395-578 in the side and top views (x 4.55-7.06), outer edge 1.34 m from the
# centreline in the top and front views, inner side against the fuselage; front view rounded square
# 0.74 wide x 0.70 tall, centre 2.52 m up. Suppressor px 575-645 (x 7.02-7.98). Under each nacelle a
# fairing runs down to the shelf over the wing root, and a fillet closes it to the fuselage side.
ENG_S, ENG_Y = 0.97, 2.52
ENG_HW, ENG_HH = 0.37, 0.35
ENG_X0, ENG_X1 = 4.55, 7.06
SUPP_X1 = 7.98


def _nacelle(name, x0, x1, y, s, hw, hh, mat, nose=0.45, tail=0.10, n_e=0.30, segs=32):
    """Rounded-square nacelle (superellipse section) with a rounded cowl nose."""
    xs = []
    for k in range(9):
        t = k / 8
        xs.append((x0 + nose * (1 - math.cos(t * math.pi / 2)), 0.55 + 0.45 * math.sin(t * math.pi / 2)))
    for k in range(1, 6):
        xs.append((x0 + nose + (x1 - x0 - nose - tail) * k / 5, 1.0))
    xs.append((x1, 0.96))
    verts, faces = [], []
    for (x, f) in xs:
        for k in range(segs):
            a = 2 * math.pi * k / segs
            ca, sa = math.cos(a), math.sin(a)
            cy = math.copysign(abs(ca) ** n_e, ca)
            cs = math.copysign(abs(sa) ** n_e, sa)
            verts.append(D(x, y + hh * f * cy, s + hw * f * cs))
    n = len(xs)
    for i in range(n - 1):
        for k in range(segs):
            a, b = i * segs + k, i * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    faces.append(tuple(range(segs))[::-1])
    faces.append(tuple(range((n - 1) * segs, n * segs)))
    ob = _mesh(name, verts, faces, mat)
    L.fix_normals(ob)
    return ob


def build_engines(m):
    L.clear(["AH64_Engine"])
    out = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        s = side * ENG_S
        parts = [_nacelle("AH64_Engine_Nacelle" + sfx, ENG_X0, ENG_X1, ENG_Y, s, ENG_HW, ENG_HH, m["skin"])]
        # intake: dark ring and the starter hub in the cowl nose
        parts.append(cyl("AH64_Engine_Intake" + sfx, D(ENG_X0 - 0.01, ENG_Y, s), D(ENG_X0 + 0.10, ENG_Y, s), 0.27, segs=28, mat=m["dark"]))
        parts.append(cyl("AH64_Engine_IntakeLip" + sfx, D(ENG_X0 - 0.02, ENG_Y, s), D(ENG_X0 + 0.02, ENG_Y, s), 0.29, segs=28, mat=m["skin_dark"]))
        parts.append(cyl("AH64_Engine_Hub" + sfx, D(ENG_X0 - 0.06, ENG_Y, s), D(ENG_X0 + 0.04, ENG_Y, s), 0.07, 0.12, segs=16, mat=m["metal"]))
        # fillet between the nacelle's inner side and the fuselage, full length
        parts.append(fbox("AH64_Engine_Fillet" + sfx, 0.5 * (ENG_X0 + ENG_X1) + 0.15, ENG_Y - 0.02, side * 0.45,
                          (0.50, ENG_X1 - ENG_X0 - 0.35, 0.60), m["skin"], bevel=0.06))
        # fairing under the nacelle, down to the shelf over the wing root
        parts.append(fbox("AH64_Engine_Fairing" + sfx, 0.5 * (ENG_X0 + ENG_X1) + 0.25, 2.10, side * 0.78,
                          (0.52, ENG_X1 - ENG_X0 - 0.70, 0.40), m["skin"], bevel=0.08))
        # cowl panel lines and latches on the outboard side
        for xk in (5.05, 5.95, 6.70):
            parts.append(fbox("AH64_Engine_Seam%s%d" % (sfx, int(xk * 100)), xk, ENG_Y, side * (ENG_S + ENG_HW + 0.004), (0.01, 0.015, 0.60), m["skin_dark"]))
        parts.append(fbox("AH64_Engine_Louvre" + sfx, 6.40, ENG_Y - 0.20, side * (ENG_S + ENG_HW + 0.006), (0.01, 0.50, 0.05), m["dark"]))
        # black-hole IR suppressor: a box the nacelle's size, three vertical exhaust tubes on its
        # outer side ("organ pipes"), slots and the turned-out ejector at the back
        sx0 = ENG_X1 - 0.04
        parts.append(fbox("AH64_Engine_Supp" + sfx, 0.5 * (sx0 + SUPP_X1), ENG_Y - 0.10, side * (ENG_S - 0.03),
                          (2 * ENG_HW - 0.04, SUPP_X1 - sx0, 2 * ENG_HH + 0.05), m["skin"], bevel=0.07))
        for k in range(3):
            xk = sx0 + 0.20 + 0.25 * k
            parts.append(cyl("AH64_Engine_Pipe%s%d" % (sfx, k), D(xk, ENG_Y - 0.42, side * (ENG_S + ENG_HW - 0.02)),
                             D(xk, ENG_Y + 0.22, side * (ENG_S + ENG_HW - 0.02)), 0.10, segs=16, mat=m["exhaust"]))
            parts.append(fbox("AH64_Engine_Slot%s%d" % (sfx, k), xk + 0.11, ENG_Y - 0.10, side * (ENG_S + ENG_HW - 0.01),
                              (0.03, 0.04, 0.55), m["dark"]))
        parts.append(fbox("AH64_Engine_Ejector" + sfx, SUPP_X1 - 0.05, ENG_Y - 0.10, side * (ENG_S + 0.05),
                          (0.56, 0.12, 0.56), m["dark"]))
        out.append(L.join("AH64_Engine_" + sfx, parts))
    # the deck between the engines over the gearbox (side view top row ~650) and its aft fairing
    out.append(L.join("AH64_Engine_Deck", [
        fbox("AH64_Engine_Deck_Gear", 5.10, sy(652) - 0.25, 0, (1.20, 1.90, 0.50), m["skin"], bevel=0.10),
        fbox("AH64_Engine_Deck_Mast", 5.28, sy(650), 0, (0.60, 0.80, 0.16), m["skin"], bevel=0.06),
        fbox("AH64_Engine_Deck_Aft", 6.75, sy(670) - 0.25, 0, (1.10, 1.50, 0.50), m["skin"], bevel=0.10),
    ]))
    return out


# --- stub wings with four pylons: M261 rocket pods inboard, M272 Hellfire launchers outboard ------------
WING_Y = 1.92
WING_ROOT, WING_TIP = 0.60, 2.56
WING_LE, WING_CHORD, WING_TIP_CHORD = 4.85, 1.12, 0.98
PYLONS = (1.62, 2.37)


def build_wings(m):
    L.clear(["AH64_Wing", "AH64_Pylon", "AH64_Pod", "AH64_Hellfire", "RocketPod"])
    out = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        secs = [(D(WING_LE, WING_Y, side * WING_ROOT), L.D_dir(1, 0), L.D_dir(0, 1), WING_CHORD, 0.13),
                (D(WING_LE + 0.06, WING_Y + 0.02, side * WING_TIP), L.D_dir(1, 0), L.D_dir(0, 1), WING_TIP_CHORD, 0.11)]
        w = L.wing_mesh("AH64_Wing_" + sfx, secs, m["skin"], col=COL)
        out.append(w)
        # flap-like trailing edge strip and the tip cap
        out.append(fbox("AH64_Wing_Tip" + sfx, WING_LE + 0.55, WING_Y + 0.02, side * (WING_TIP + 0.03), (0.06, 0.95, 0.11), m["skin_dark"], bevel=0.02))
        for k, ps in enumerate(PYLONS):
            s = side * ps
            out.append(fbox("AH64_Pylon_%s%d" % (sfx, k), WING_LE + 0.45, WING_Y - 0.20, s, (0.10, 0.70, 0.32), m["skin_dark"], bevel=0.02))
            if k == 0:
                # M261: 19 tubes, 1.68 m long, 0.40 m across
                c = D(WING_LE + 0.45, WING_Y - 0.60, s)
                pod = cyl("AH64_Pod_" + sfx, c + Vector((0, 0.84, 0)), c + Vector((0, -0.84, 0)), 0.20, segs=24, mat=m["skin"])
                face = cyl("AH64_Pod_Face" + sfx, c + Vector((0, 0.845, 0)), c + Vector((0, 0.80, 0)), 0.17, segs=24, mat=m["dark"])
                tubes = []
                for ring, n in ((0.0, 1), (0.085, 6), (0.16, 12)):
                    for j in range(n):
                        a = 2 * math.pi * j / n
                        o = Vector((ring * math.cos(a), 0, ring * math.sin(a)))
                        tubes.append(cyl("AH64_Pod_Tube%s%d%d" % (sfx, n, j), c + o + Vector((0, 0.85, 0)), c + o + Vector((0, 0.80, 0)), 0.035, segs=8, mat=m["rocket"]))
                out.append(L.join("AH64_Pod_" + sfx, [pod, face] + tubes))
                mz = L.empty("RocketPod_" + sfx, c + Vector((0, 0.86, 0)), col=COL, size=0.15)
                out.append(mz)
            else:
                # M272 launcher: rails for 2 x 2 Hellfires
                c = D(WING_LE + 0.40, WING_Y - 0.48, s)
                rack = [box("AH64_Hellfire_Rack" + sfx, c, (0.42, 1.10, 0.10), m["skin_dark"], bevel=0.02)]
                for (dx, dz) in ((-0.13, -0.12), (0.13, -0.12), (-0.13, -0.36), (0.13, -0.36)):
                    p0 = c + Vector((dx, 0.80, dz))
                    p1 = c + Vector((dx, -0.83, dz))
                    rack.append(cyl("AH64_Hellfire_Body%s%.2f%.2f" % (sfx, dx, dz), p0 - Vector((0, 0.12, 0)), p1, 0.089, segs=14, mat=m["missile"]))
                    rack.append(cyl("AH64_Hellfire_Nose%s%.2f%.2f" % (sfx, dx, dz), p0 - Vector((0, 0.12, 0)), p0, 0.089, 0.03, segs=14, mat=m["missile"]))
                if True:
                    rack.append(box("AH64_Hellfire_Rail" + sfx, c + Vector((0, 0, -0.24)), (0.40, 1.00, 0.04), m["skin_dark"]))
                out.append(L.join("AH64_Hellfire_" + sfx, rack))
    return out


# --- landing gear: trailing-arm mains on the sponsons, tail wheel under the boom ---------------------
def _wheel(name, centre, r, w, m):
    tyre = cyl(name + "_Tyre", centre + Vector((-w / 2, 0, 0)), centre + Vector((w / 2, 0, 0)), r, segs=24, mat=m["rubber"])
    hub = cyl(name + "_Hub", centre + Vector((-w / 2 - 0.01, 0, 0)), centre + Vector((w / 2 + 0.01, 0, 0)), r * 0.55, segs=16, mat=m["metal"])
    return [tyre, hub]


def build_gear(m):
    L.clear(["AH64_Gear"])
    parts = []
    mx, my = L.WHEEL_M
    for side in (1, -1):
        s = side * 1.015
        c = D(mx, my, s)
        parts += _wheel("AH64_Gear_Main%d" % side, c, L.TYRE_M, 0.20, m)
        # trailing arm from the sponson's lower front corner back to the axle, and the shock strut
        pivot = D(mx - 0.75, 1.05, side * 0.95)
        parts.append(tube("AH64_Gear_Arm%d" % side, [pivot, D(mx, my, side * 0.90)], 0.06, 10, m["steel"]))
        parts.append(tube("AH64_Gear_Axle%d" % side, [D(mx, my, side * 0.88), c + Vector((-side * 0.10, 0, 0))], 0.04, 8, m["steel"]))
        parts.append(tube("AH64_Gear_Strut%d" % side, [D(mx - 0.05, 1.12, side * 0.88), D(mx - 0.15, my + 0.10, side * 0.90)], 0.05, 10, m["metal"]))
    tx, ty = L.WHEEL_T
    # tail wheel: trailing fork hinged under the fin root (side view px 1077, row 812), shock strut
    # from the same block to the fork, wheel at px 1123 row 875
    piv = (sx(1077), sy(812))
    parts.append(fbox("AH64_Gear_TailBlock", piv[0] + 0.05, piv[1] + 0.06, 0, (0.26, 0.34, 0.20), m["skin"], bevel=0.04))
    parts += _wheel("AH64_Gear_Tail", D(tx, ty, 0), L.TYRE_T, 0.12, m)
    for k in (1, -1):
        parts.append(tube("AH64_Gear_TailFork%d" % k, [D(piv[0], piv[1] - 0.02, k * 0.09), D(tx, ty, k * 0.09)], 0.035, 8, m["steel"]))
    parts.append(tube("AH64_Gear_TailAxle", [D(tx, ty, -0.11), D(tx, ty, 0.11)], 0.03, 8, m["steel"]))
    parts.append(tube("AH64_Gear_TailShock", [D(piv[0] + 0.12, piv[1] + 0.02, 0), D(tx - 0.12, ty + 0.30, 0)], 0.045, 10, m["metal"]))
    parts.append(tube("AH64_Gear_TailShockRod", [D(tx - 0.12, ty + 0.30, 0), D(tx - 0.05, ty + 0.12, 0)], 0.028, 8, m["steel"]))
    return [L.join("AH64_Gear", parts)]


# --- tail: swept fin, stabilator, tail rotor gearbox -----------------------------------------------------
FIN_PX = [(1000, 789), (1040, 735), (1090, 655), (1130, 628), (1183, 622), (1185, 632), (1160, 745), (1152, 806), (1072, 812), (1068, 800)]
STAB = dict(x0=sx(1072), x1=sx(1150), y=sy(803), half=1.70)


def build_tail(m):
    L.clear(["AH64_Fin", "AH64_Stab", "AH64_TailGearbox"])
    fin_poly = rounded([L.px_side(px, py) for px, py in FIN_PX], 0.08, 3)
    fin = L.prism("AH64_Fin", [D(x, y, -0.13) for x, y in fin_poly], D(0, 0, -0.13), D(0, 0, 0.13), m["skin"], col=COL)
    bev = fin.modifiers.new("bev", 'BEVEL')
    bev.width = 0.06
    bev.segments = 3
    L.apply_mods(fin)
    secs = []
    for s in (-STAB["half"], STAB["half"]):
        secs.append((D(STAB["x0"] + (0.05 if abs(s) > 1 else 0), STAB["y"], s), L.D_dir(1, 0), L.D_dir(0, 1), STAB["x1"] - STAB["x0"] - 0.05, 0.12))
    stab = L.wing_mesh("AH64_Stab", secs, m["skin"], col=COL)
    tx, ty = L.TR_HUB
    gb = L.join("AH64_TailGearbox", [
        fbox("AH64_TailGearbox_Box", tx + 0.05, ty, -0.10, (0.30, 0.50, 0.40), m["skin"], bevel=0.06),
        cyl("AH64_TailGearbox_Shaft", D(tx, ty, -0.20), D(tx, ty, -0.42), 0.07, segs=14, mat=m["steel"]),
    ])
    return [fin, stab, gb]


# --- rotors: four-blade main rotor (14.63 m, counter-clockwise from above), scissor tail rotor -----------
ROTOR_R = 7.315
BLADE_CHORD = 0.533
TR_R = 1.40
TR_S = -0.46            # the tail rotor plane, port side of the fin


def _blade(name, r0, r1, chord, mats, droop=0.0, tip_sweep=0.35, twist=0.0):
    n = 14
    secs = []
    for i in range(n + 1):
        r = r0 + (r1 - r0) * i / n
        c = chord
        sweep = 0.0
        if r > r1 - 0.45:                      # swept tip (AH-64 blades sweep back 20 deg)
            t = (r - (r1 - 0.45)) / 0.45
            c = chord * (1 - 0.35 * t)
            sweep = tip_sweep * t
        if r < r0 + 0.5:
            c = chord * (0.6 + 0.4 * (r - r0) / 0.5)
        le = Vector((r, c * 0.25 - sweep, -droop * (r - r0) / (r1 - r0)))
        secs.append((le, Vector((0, -1, 0)), Vector((0, 0, 1)), c, 0.10))
    return L.wing_mesh(name, secs, mats["blade"], col=COL)


def build_rotors(m):
    L.clear(["AH64_Rotor", "AH64_TailRotor", "Blade_", "TailBlade_"])
    hx, hy = L.HUB
    base = L.empty("AH64_Rotor", D(hx, hy), col=COL, size=1.0)
    spin = L.empty("AH64_Rotor_Spin", (0, 0, 0), col=COL, size=0.8)
    spin.parent = base
    spin.matrix_parent_inverse = Matrix()
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        b = _blade("Blade_%d" % (k + 1), 0.72, ROTOR_R, BLADE_CHORD, m, droop=0.12, tip_sweep=0.16)
        b.parent = spin
        b.matrix_parent_inverse = Matrix()
        b.rotation_euler = (0, 0, a)
        hb = L.join("AH64_Rotor_Hub%d" % k, [
            box("AH64_Rotor_Strap%d" % k, Vector((0.42, 0, 0)), (0.70, 0.20, 0.10), m["steel"], bevel=0.02),
            box("AH64_Rotor_Grip%d" % k, Vector((0.68, 0, 0)), (0.36, 0.28, 0.16), m["metal"], bevel=0.03),
            cyl("AH64_Rotor_Link%d" % k, Vector((0.50, -0.16, 0.0)), Vector((0.44, -0.18, -0.38)), 0.02, segs=8, mat=m["steel"]),
            cyl("AH64_Rotor_Damper%d" % k, Vector((0.18, 0.16, 0.0)), Vector((0.55, 0.12, 0.0)), 0.045, segs=10, mat=m["dark"]),
        ])
        L.set_origin(hb, (0, 0, 0))         # turn the hub arm about the mast, not about its own centre
        hb.parent = spin
        hb.matrix_parent_inverse = Matrix()
        hb.rotation_euler = (0, 0, a)
    cap = cyl("AH64_Rotor_Cap", Vector((0, 0, -0.12)), Vector((0, 0, 0.16)), 0.26, 0.16, segs=24, mat=m["metal"])
    cap.parent = spin
    cap.matrix_parent_inverse = Matrix()
    mast = cyl("AH64_Rotor_Mast", D(hx, sy(652)), D(hx, hy - 0.05), 0.13, 0.12, segs=18, mat=m["steel"])
    swash = cyl("AH64_Rotor_Swash", D(hx, hy - 0.42), D(hx, hy - 0.36), 0.34, segs=24, mat=m["metal"])
    # tail rotor: four blades in two pairs 55 deg apart (scissor), turning about the lateral axis
    tx, ty = L.TR_HUB
    tbase = L.empty("AH64_TailRotor", D(tx, ty, TR_S), col=COL, size=0.5)
    tbase.rotation_euler = (0, math.pi / 2, 0)          # local Z -> model -X (port)
    tspin = L.empty("AH64_TailRotor_Spin", (0, 0, 0), col=COL, size=0.4)
    tspin.parent = tbase
    tspin.matrix_parent_inverse = Matrix()
    for k, a in enumerate((0.0, math.radians(55), math.pi, math.pi + math.radians(55))):
        tb = _blade("TailBlade_%d" % (k + 1), 0.16, TR_R, 0.254, m, droop=0.0, tip_sweep=0.0)
        tb.parent = tspin
        tb.matrix_parent_inverse = Matrix()
        tb.location = (0, 0, 0.05 if k % 2 else -0.05)
        tb.rotation_euler = (0, 0, a)
    thub = cyl("AH64_TailRotor_Hub", Vector((0, 0, -0.10)), Vector((0, 0, 0.12)), 0.10, segs=14, mat=m["metal"])
    thub.parent = tspin
    thub.matrix_parent_inverse = Matrix()
    return [base, mast, swash, tbase]


# --- M230 30 mm chain gun under the nose -----------------------------------------------------------------
# Hierarchy the game's DoorGunner reads (as the Mi-24's nose gun): DoorGun_Mount_L > DoorGun_Yaw_L
# (turns about Z) > DoorGun_Pitch_L (tilts about X) > gun meshes and DoorGun_Flash_L, barrel along +Y.
# The turret hangs from the chin between the forward avionics bays; it slews +-110 deg, +11/-60 deg.
GUN_PIVOT = (2.10, 0.84)          # the barrel's axis under the turret
GUN_LEN = 1.68


def build_gun(m):
    L.clear(["AH64_Gun", "DoorGun_"])
    gx, gy = GUN_PIVOT
    base = D(gx, gy)
    mount = L.empty("DoorGun_Mount_L", base, col=COL, size=0.15)
    yaw = L.empty("DoorGun_Yaw_L", (0, 0, 0), mount, col=COL, size=0.12)
    pitch = L.empty("DoorGun_Pitch_L", (0, 0, 0), yaw, col=COL, size=0.10)
    for k, v in (("yaw_min_deg", -110.0), ("yaw_max_deg", 110.0), ("pitch_min_deg", -60.0), ("pitch_max_deg", 11.0)):
        yaw[k] = v
    o = Vector((0, 0, 0))
    # the turret's fixed part on the airframe
    fixed = L.join("AH64_Gun_Turret", [
        cyl("AH64_Gun_Ring", base + Vector((0, 0, 0.30)), base + Vector((0, 0, 0.16)), 0.22, 0.20, segs=24, mat=m["skin_dark"]),
        cyl("AH64_Gun_Post", base + Vector((0, 0, 0.18)), base + Vector((0, 0, 0.04)), 0.09, segs=14, mat=m["steel"]),
    ])
    parts = [
        box("DoorGun_Yoke", o + Vector((0, 0.0, 0.07)), (0.34, 0.36, 0.10), m["skin_dark"], bevel=0.03),
        box("DoorGun_Receiver", o + Vector((0, -0.05, 0.0)), (0.20, 0.75, 0.18), m["steel"], bevel=0.02),
        cyl("DoorGun_Shroud", o + Vector((0, 0.30, 0.0)), o + Vector((0, 0.80, 0.0)), 0.075, segs=14, mat=m["steel"]),
        cyl("DoorGun_Barrel", o + Vector((0, 0.30, 0.0)), o + Vector((0, GUN_LEN - 0.30, 0.0)), 0.045, segs=12, mat=m["steel"]),
        cyl("DoorGun_Brake", o + Vector((0, GUN_LEN - 0.30, 0.0)), o + Vector((0, GUN_LEN - 0.20, 0.0)), 0.055, segs=12, mat=m["steel"]),
        box("DoorGun_Feed", o + Vector((0.12, -0.20, 0.02)), (0.10, 0.25, 0.10), m["skin_dark"]),
    ]
    gun = L.join("DoorGun_Gun_L", parts)
    gun.parent = pitch
    flash = cyl("DoorGun_Flash_L", o + Vector((0, GUN_LEN - 0.20, 0)), o + Vector((0, GUN_LEN + 0.25, 0)), 0.10, 0.01, segs=10, mat=m["flash"])
    flash.parent = pitch
    chute = tube("AH64_Gun_Chute", [D(gx + 0.10, gy + 0.25, 0.15), D(gx + 0.45, gy + 0.30, 0.28), D(gx + 0.85, 0.98, 0.32)], 0.06, 8, m["skin_dark"])
    return [mount, fixed, chute]


# --- cockpits: CPG in front, pilot behind and higher; seats, consoles, crew ---------------------------
CPG_SEAT = (2.42, 1.48, 0.0)
PILOT_SEAT = (3.55, 1.72, 0.0)
CPG_EYE = (2.28, 2.33)
PILOT_EYE = (3.42, 2.55)


def _seat(name, at, m):
    x, y, s = at
    return [
        fbox(name + "_Pan", x, y - 0.04, s, (0.46, 0.46, 0.09), m["seat"], bevel=0.02),
        fbox(name + "_Back", x + 0.26, y + 0.36, s, (0.48, 0.08, 0.74), m["seat"], bevel=0.02),
        fbox(name + "_Armour", x + 0.31, y + 0.38, s, (0.58, 0.05, 0.85), m["interior"]),
    ]


def _crew(name, seat, m, floor):
    x, y, s = seat

    def Q(fwd, up, lat):
        return D(x - fwd, y + up, s + lat)
    parts = []
    for k in (1, -1):
        hip, knee, foot = (0.0, 0.10, k * 0.11), (0.45, 0.14, k * 0.12), (0.62, floor - y + 0.07, k * 0.13)
        parts.append(tube(name + "_Thigh%d" % k, [Q(*hip), Q(*knee)], 0.075, 10, m["flight_suit"]))
        parts.append(tube(name + "_Shin%d" % k, [Q(*knee), Q(*foot)], 0.058, 10, m["flight_suit"]))
    parts.append(tube(name + "_Torso", [Q(0.0, 0.12, 0), Q(-0.06, 0.55, 0)], 0.17, 12, m["flight_suit"], radii=[0.16, 0.19]))
    parts.append(tube(name + "_Vest", [Q(0.04, 0.22, 0), Q(-0.02, 0.50, 0)], 0.2, 12, m["canvas"], radii=[0.19, 0.21]))
    parts.append(tube(name + "_Neck", [Q(-0.06, 0.58, 0), Q(-0.04, 0.70, 0)], 0.05, 8, m["skin_face"]))
    parts.append(sphere(name + "_Head", Q(-0.03, 0.80, 0), 0.10, 14, 8, m["skin_face"]))
    parts.append(sphere(name + "_Helmet", Q(-0.05, 0.83, 0), 0.13, 16, 8, m["helmet"], scale=(1.0, 1.0, 0.95)))
    parts.append(box(name + "_IHADSS", Q(0.08, 0.82, 0.10), (0.04, 0.06, 0.05), m["dark"]))
    for k in (1, -1):
        sh, hand = (-0.06, 0.54, k * 0.21), (-0.40, 0.18, k * 0.17)
        el = ((sh[0] + hand[0]) / 2 - 0.05, (sh[1] + hand[1]) / 2 - 0.12, k * 0.24)
        parts.append(tube(name + "_Arm%d" % k, [Q(*sh), Q(*el)], 0.05, 8, m["flight_suit"]))
        parts.append(tube(name + "_Fore%d" % k, [Q(*el), Q(*hand)], 0.042, 8, m["flight_suit"]))
    return L.join(name, parts)


def _panel_face(name, x, y, w, h, tilt, m, dials, mfd=None):
    """An instrument panel: a slab tilted back by `tilt` (rad) with round gauges and an optional
    display. Returns parts. (x, y) is the panel face centre in the drawing frame."""
    parts = [fbox(name, x + 0.04, y, 0, (w, 0.08, h), m["panel"], tilt=-tilt)]
    n = Vector((0, 1, 0))
    n.rotate(Matrix.Rotation(-tilt, 3, 'X'))
    up = Vector((0, 0, 1))
    up.rotate(Matrix.Rotation(-tilt, 3, 'X'))
    c = D(x, y, 0)
    for i, (u, v, r) in enumerate(dials):
        p0 = c + Vector((u, 0, 0)) + up * v
        parts.append(cyl(name + "_Dial%d" % i, p0 - n * 0.005, p0 + n * 0.012, r, segs=14, mat=m["dark"]))
        parts.append(cyl(name + "_Face%d" % i, p0 + n * 0.012, p0 + n * 0.016, r * 0.82, segs=14, mat=m["gauge"]))
    if mfd:
        u, v, sw, sh = mfd
        p0 = c + Vector((u, 0, 0)) + up * v
        bez = box(name + "_MFD", p0 + n * 0.01, (sw + 0.05, 0.03, sh + 0.05), m["dark"], rot=(-tilt, 0, 0))
        scr = box(name + "_MFDScr", p0 + n * 0.026, (sw, 0.01, sh), m["screen"], rot=(-tilt, 0, 0))
        parts += [bez, scr]
        for k in range(5):                     # bezel buttons
            for side in (-1, 1):
                q = p0 + n * 0.03 + Vector((side * (sw / 2 + 0.018), 0, 0)) + up * (-sh / 2 + sh * (k + 0.5) / 5)
                parts.append(box(name + "_Btn%d%d" % (k, side), q, (0.012, 0.012, 0.012), m["metal"], rot=(-tilt, 0, 0)))
    return parts


def _console(name, x0, x1, y, s, m, w=0.16):
    """A side console with switch panels and knobs."""
    parts = [fbox(name, 0.5 * (x0 + x1), y - 0.10, s, (w, x1 - x0, 0.22), m["panel"])]
    n = int((x1 - x0) / 0.14)
    for k in range(n):
        xk = x0 + 0.07 + 0.14 * k
        parts.append(fbox(name + "_Plate%d" % k, xk, y + 0.012, s, (w - 0.03, 0.12, 0.006), m["interior"]))
        for j in (-1, 1):
            parts.append(cyl(name + "_Knob%d%d" % (k, j), D(xk, y + 0.015, s + j * 0.035), D(xk, y + 0.045, s + j * 0.035), 0.012, segs=8, mat=m["metal"]))
    return parts


def _station(tag, seat, floor, panel_x, m):
    """One crew station: armoured seat, floor and pedals, cyclic, collective, consoles, panel."""
    x, y, s = seat
    parts = []
    # armoured seat: bucket, side armour wings, headrest, cushions, harness
    parts += [
        fbox("AH64_Ck_SeatPan" + tag, x - 0.02, y - 0.06, 0, (0.50, 0.50, 0.10), m["seat"], bevel=0.02),
        fbox("AH64_Ck_SeatCush" + tag, x - 0.04, y + 0.01, 0, (0.42, 0.44, 0.05), m["cushion"], bevel=0.015),
        fbox("AH64_Ck_SeatBack" + tag, x + 0.27, y + 0.38, 0, (0.50, 0.08, 0.80), m["seat"], tilt=0.12, bevel=0.02),
        fbox("AH64_Ck_SeatBackCush" + tag, x + 0.22, y + 0.36, 0, (0.40, 0.05, 0.62), m["cushion"], tilt=0.12, bevel=0.015),
        fbox("AH64_Ck_Head" + tag, x + 0.33, y + 0.90, 0, (0.30, 0.10, 0.20), m["cushion"], tilt=0.12, bevel=0.03),
        fbox("AH64_Ck_SeatBucket" + tag, x - 0.02, y - 0.17, 0, (0.54, 0.54, 0.12), m["interior"]),
        fbox("AH64_Ck_SeatRail" + tag, x + 0.10, y - 0.30, 0, (0.30, 0.50, 0.18), m["steel"]),
    ]
    for k in (1, -1):
        parts.append(fbox("AH64_Ck_SeatWing%s%d" % (tag, k), x + 0.12, y + 0.20, k * 0.27, (0.04, 0.42, 0.55), m["seat"], tilt=0.12))
        parts.append(fbox("AH64_Ck_Strap%s%d" % (tag, k), x + 0.18, y + 0.42, k * 0.10, (0.05, 0.02, 0.60), m["harness"], tilt=0.12))
    # floor, pedals, cyclic between the knees, collective on the left
    parts.append(fbox("AH64_Ck_Floor" + tag, x - 0.30, floor, 0, (0.86, 1.30, 0.04), m["interior"]))
    for k in (1, -1):
        parts.append(fbox("AH64_Ck_Pedal%s%d" % (tag, k), x - 0.78, floor + 0.12, k * 0.16, (0.10, 0.04, 0.20), m["steel"], tilt=0.6))
    parts.append(tube("AH64_Ck_Cyclic" + tag, [D(x - 0.40, floor + 0.02, 0), D(x - 0.42, y + 0.30, 0)], 0.018, 8, m["dark"]))
    parts.append(cyl("AH64_Ck_CyclicBoot" + tag, D(x - 0.40, floor + 0.02, 0), D(x - 0.40, floor + 0.12, 0), 0.06, 0.03, segs=10, mat=m["dark"]))
    parts.append(fbox("AH64_Ck_CyclicGrip" + tag, x - 0.42, y + 0.36, 0, (0.05, 0.06, 0.13), m["dark"], bevel=0.015))
    parts.append(tube("AH64_Ck_Collective" + tag, [D(x + 0.05, y - 0.02, -0.33), D(x - 0.38, y + 0.10, -0.33)], 0.02, 8, m["dark"]))
    parts.append(fbox("AH64_Ck_CollGrip" + tag, x - 0.42, y + 0.12, -0.33, (0.06, 0.12, 0.08), m["dark"], bevel=0.015))
    # side consoles left and right of the seat, from the panel back to the seat
    for k in (1, -1):
        parts += _console("AH64_Ck_Console%s%d" % (tag, k), x - 0.65, x + 0.15, y + 0.12, k * 0.40, m)
    # cockpit side wall liners under the sill (dark, so the skin is not seen from inside)
    sill = core_loft.sec(x)[1]
    for k in (1, -1):
        hw = core_loft.half_width(x, sill - 0.1) - 0.03
        parts.append(fbox("AH64_Ck_Liner%s%d" % (tag, k), x - 0.30, 0.5 * (floor + sill), k * hw, (0.02, 1.30, sill - floor), m["interior"]))
    # instrument panel and glareshield
    top = core_loft.sec(panel_x)[2]
    py = top - 0.38
    if tag == "CPG":
        dials = [(-0.26, 0.06, 0.035), (-0.18, 0.06, 0.035), (-0.26, -0.04, 0.035), (-0.18, -0.04, 0.035),
                 (0.20, 0.06, 0.035), (0.27, 0.06, 0.03), (0.20, -0.04, 0.035), (0.27, -0.04, 0.03)]
        parts += _panel_face("AH64_Ck_Panel" + tag, panel_x, py - 0.08, 0.68, 0.26, 0.45, m, dials, mfd=(0.0, 0.0, 0.18, 0.15))
        # the ORT (optical relay tube, the CPG's TADS sight) on its column, with handgrips and eyepiece hood
        ox, oy = panel_x + 0.30, py + 0.10
        parts += [
            fbox("AH64_Ck_ORT_Column", ox - 0.06, oy - 0.25, 0, (0.18, 0.16, 0.40), m["panel"], bevel=0.02),
            fbox("AH64_Ck_ORT", ox, oy, 0, (0.34, 0.36, 0.26), m["panel"], bevel=0.04, tilt=-0.15),
            fbox("AH64_Ck_ORT_Hood", ox + 0.21, oy + 0.06, 0, (0.22, 0.10, 0.13), m["dark"], bevel=0.03),
            box("AH64_Ck_ORT_Screen", D(ox - 0.17, oy + 0.02, 0), (0.18, 0.01, 0.12), m["screen"]),
        ]
        for k in (1, -1):
            parts.append(fbox("AH64_Ck_ORT_Grip%d" % k, ox + 0.08, oy - 0.08, k * 0.24, (0.05, 0.06, 0.16), m["dark"], bevel=0.015))
            parts.append(tube("AH64_Ck_ORT_Arm%d" % k, [D(ox + 0.02, oy - 0.04, k * 0.16), D(ox + 0.08, oy - 0.04, k * 0.23)], 0.02, 6, m["dark"]))
    else:
        dials = []
        for row, v in enumerate((0.09, 0.0, -0.09)):
            for col, u in enumerate((-0.30, -0.22, -0.14, 0.14, 0.22, 0.30)):
                dials.append((u, v, 0.034))
        parts += _panel_face("AH64_Ck_Panel" + tag, panel_x, py, 0.74, 0.30, 0.40, m, dials, mfd=(0.0, 0.0, 0.18, 0.17))
        # head-up / standby compass on the glareshield
        parts.append(fbox("AH64_Ck_Compass", panel_x - 0.02, py + 0.25, 0.20, (0.06, 0.06, 0.06), m["dark"]))
    parts.append(fbox("AH64_Ck_Glare" + tag, panel_x - 0.06, py + 0.19, 0, (0.76, 0.32, 0.05), m["panel"], tilt=0.05))
    parts.append(fbox("AH64_Ck_GlareLip" + tag, panel_x - 0.21, py + 0.17, 0, (0.76, 0.03, 0.05), m["dark"]))
    return parts


def build_cockpit(m):
    L.clear(["AH64_Cockpit", "AH64_Ck_", "AH64_CPG", "AH64_Pilot", "DoorGunner_L", "AH64_BlastShield"])
    parts = []
    parts += _station("CPG", CPG_SEAT, 1.30, 1.62, m)
    parts += _station("Pilot", PILOT_SEAT, 1.52, 2.90, m)
    # bulkhead behind the pilot (the avionics bay wall) and the frame under the blast shield
    bx = sx(356) + 0.05
    sill = core_loft.sec(bx)[1]
    parts.append(fbox("AH64_Ck_AftWall", bx, 0.5 * (1.45 + core_loft.sec(bx)[2]), 0, (1.00, 0.04, core_loft.sec(bx)[2] - 1.45), m["interior"]))
    cp = L.join("AH64_Cockpit", parts)
    # the transparent blast shield between the two cockpits, in a frame (at the double canopy post)
    shx = sx(274)
    top = core_loft.sec(shx)[2]
    shield = fbox("AH64_BlastShield", shx, 0.5 * (1.60 + top - 0.04), 0, (0.98, 0.03, top - 0.04 - 1.60), m["glass"])
    sframe = L.join("AH64_BlastShield_Frame", [
        fbox("AH64_BlastShield_Lower", shx, 1.75, 0, (1.0, 0.06, 0.32), m["interior"]),
    ])
    cpg = _crew("DoorGunner_L", CPG_SEAT, m, 1.30)     # the CPG works the gun (hidden in his own view)
    pil = _crew("AH64_Pilot", PILOT_SEAT, m, 1.52)
    return [cp, shield, sframe, cpg, pil]


# --- small details --------------------------------------------------------------------------------
def build_details(m):
    L.clear(["AH64_Detail", "AH64_Light"])
    parts = []
    # air data sensor arms over the mast, wire cutters, antennas
    hx, hy = L.HUB
    parts.append(tube("AH64_Detail_WireCutTop", [P(150, 742), P(156, 724)], 0.015, 6, m["steel"]))
    parts.append(tube("AH64_Detail_WireCutLow", [P(205, 806), P(200, 824)], 0.015, 6, m["steel"]))
    parts.append(tube("AH64_Detail_Antenna", [P(598, 697), P(598, 680)], 0.012, 6, m["dark"]))
    parts.append(tube("AH64_Detail_AntennaB", [P(540, 832), P(545, 855)], 0.012, 6, m["dark"]))
    for side in (1, -1):
        parts.append(fbox("AH64_Detail_Step%d" % side, sx(300), sy(790), side * 1.11, (0.04, 0.30, 0.05), m["dark"]))
        parts.append(fbox("AH64_Detail_Chaff%d" % side, sx(900), sy(820), side * 0.31, (0.06, 0.30, 0.10), m["skin_dark"]))
    lights = [
        sphere("AH64_Light_Red", D(WING_LE + 0.30, WING_Y + 0.06, -WING_TIP - 0.05), 0.05, 10, 6, m["light_red"]),
        sphere("AH64_Light_Green", D(WING_LE + 0.30, WING_Y + 0.06, WING_TIP + 0.05), 0.05, 10, 6, m["light_green"]),
        sphere("AH64_Light_Tail", D(sx(1185), sy(625), 0), 0.05, 10, 6, m["light_white"]),
        sphere("AH64_Light_Beacon", D(sx(640), sy(705), 0), 0.07, 12, 6, m["light_red"]),
    ]
    return [L.join("AH64_Detail", parts)] + lights


def build_markings(m):
    L.clear(["AH64_Mark"])
    out = []
    for side in (1, -1):
        x = sx(830)
        y = sy(805)
        out.append(_text("AH64_Mark_Army%d" % side, "U.S. ARMY", 0.20, D(x, y, side * (core_loft.half_width(x, y) + 0.004)), side, m["stencil"]))
        x2 = sx(960)
        y2 = sy(815)
        out.append(_text("AH64_Mark_Serial%d" % side, "86-9010", 0.12, D(x2, y2, side * (core_loft.half_width(x2, y2) + 0.004)), side, m["stencil"]))
    return out


def _text(name, body, size, at, side, mat):
    cu = bpy.data.curves.new(name, 'FONT')
    cu.body = body
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.extrude = 0.002
    ob = bpy.data.objects.new(name, cu)
    L.link(ob, COL)
    xa = L.D_dir(1, 0).normalized() * (-1 if side > 0 else 1)
    ya = L.D_dir(0, 1).normalized()
    za = xa.cross(ya)
    mw = Matrix((xa, ya, za)).transposed().to_4x4()
    mw.translation = at
    ob.matrix_world = mw
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    mo = bpy.data.objects.new(name + "_M", me)
    L.link(mo, COL)
    mo.matrix_world = mw
    me.materials.clear()
    me.materials.append(mat)
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.curves.remove(cu)
    mo.name = name
    return mo


# --- animation clips (NLA tracks; frames 1-61 at 30 fps like the other aircraft) -------------------------
def build_clips(m=None):
    for ob in bpy.data.objects:
        if ob.animation_data:
            ob.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    _clip(bpy.data.objects["AH64_Rotor_Spin"], "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    _clip(bpy.data.objects["AH64_TailRotor_Spin"], "TailRotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    sc.frame_set(1)


# --- previews -------------------------------------------------------------------------------------
VIEWS = {
    "side_left": ((-40, -2.5, 2.2), (0, -2.5, 2.2), 17.0),
    "side_right": ((40, -2.5, 2.2), (0, -2.5, 2.2), 17.0),
    "front34": ((-9.0, 11.0, 4.0), (0, 0.0, 1.8), 0),
    "rear34": ((8.0, -16.0, 5.0), (0, -3.0, 1.8), 0),
    "top": ((0, -2.5, 40), (0, -2.5, 0), 17.0),
    "front": ((0, 40, 2.0), (0, 0, 2.0), 7.0),
    "nose": ((-3.5, 9.0, 2.6), (0, 3.2, 1.8), 0),
    "canopy_top": ((0, 2.2, 12), (0, 2.2, 0), 4.5),
    "front_low": ((0.0, 25.0, 2.2), (0, 0, 2.0), -60),
    "cockpit": ("D", (3.70, 2.75, 0.0), (1.2, 2.0, 0.0), -16),
    "tail_low": ((6.0, -13.5, 1.0), (0, -9.0, 1.0), 0),
    "cutaway": ((-6.0, 3.6, 2.4), (0, 3.6, 2.0), 4.5),
    "top_hi": ((0.3, -2.0, 30), (0, -2.0, 0), 18.0),
    "hub_top": ((0.4, 0.3, 9.0), (0, 0, 3.8), 3.2),
    "nose_side": ((-12, 4.3, 1.9), (0, 4.3, 1.9), 3.2),
    "canopy_side": ((-14, 2.4, 2.5), (0, 2.4, 2.4), 4.4),
    "canopy_34": ((-4.5, 6.5, 3.6), (0, 2.6, 2.3), 0),
}


def preview(path, view, engine="BLENDER_WORKBENCH", res=(1600, 900), hide=("REF_", "DoorGun_Flash")):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    spec = VIEWS[view]
    if spec[0] == "D":
        spec = (D(*spec[1]), D(*spec[2]), spec[3])
    loc, at, ortho = spec
    cam.location = loc
    d = Vector(at) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO' if ortho > 0 else 'PERSP'
    if ortho > 0:
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = -ortho if ortho < 0 else 40
    cam.data.clip_start = 0.02
    cam.data.clip_end = 300
    sc.camera = cam
    _render(path, engine, res, hide)


def drawing_view(path, crop, view="side"):
    """An ortho render that lines up pixel for pixel with a crop of a sheet (for overlays)."""
    x0, y0, x1, y1 = crop
    w, h = int(x1 - x0), int(y1 - y0)
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.clip_start = 0.1
    cam.data.clip_end = 300
    if view == "front":       # along the fuselage axis (the sheet's front view is in the fuselage frame)
        cs, cy = _front_center(crop)
        cam.data.ortho_scale = max(w, h) / PPM
        fwd = L.D_dir(1, 0).normalized()
        up = L.D_dir(0, 1).normalized()
        loc = D(-60, cy, cs)
    elif view == "side":
        cx, cy = _side_center(crop)
        cam.data.ortho_scale = max(w, h) / PPM
        fwd = Vector((1, 0, 0))
        up = L.D_dir(0, 1).normalized()
        loc = D(cx, cy, -60)
    else:
        cx, cs = _top_center(crop)
        cam.data.ortho_scale = max(w, h) / PPM
        fwd = -L.D_dir(0, 1).normalized()
        up = Vector((1, 0, 0))
        loc = D(cx, 60, cs)
    zc = -fwd
    xc = up.cross(zc).normalized()
    mw = Matrix((xc, up, zc)).transposed().to_4x4()
    mw.translation = loc
    cam.matrix_world = mw
    sc.camera = cam
    _render(path, "BLENDER_WORKBENCH", (w, h), ("REF_",))


# --- whole build and export -----------------------------------------------------------------------------
ROOT = "AH64"
STEPS = ["fuselage", "canopy", "nose", "engines", "wings", "gear", "tail", "rotors", "gun", "cockpit", "details", "markings", "clips"]


def build_all(refs=True, steps=None):
    for name in ("Cube",):
        ob = bpy.data.objects.get(name)
        if ob is not None:
            bpy.data.objects.remove(ob, do_unlink=True)
    m = mats()
    if refs:
        build_refs()
    for st in steps or STEPS:
        globals()["build_" + st](m)
    root = bpy.data.objects.get(ROOT) or L.empty(ROOT, (0, 0, 0), col=COL, size=1.0)
    for ob in L.collection(COL).objects:
        if ob is not root and ob.parent is None:
            ob.parent = root
    return root

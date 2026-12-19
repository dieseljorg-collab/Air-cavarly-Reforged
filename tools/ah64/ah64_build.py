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
        "flight_suit": L.material("AH64_FlightSuit", (0.26, 0.27, 0.19), 0.9),
        "canvas": L.material("AH64_Canvas", (0.30, 0.29, 0.20), 0.95),
        "helmet": L.material("AH64_Helmet", (0.20, 0.21, 0.17), 0.5),
        "skin_face": L.material("AH64_Face", (0.70, 0.52, 0.42), 0.7),
        "panel": L.material("AH64_Panel", (0.05, 0.055, 0.06), 0.7),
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
    """Hard-edged sections along drawing x. Each station: (x, yb, ys, yt, wb, ws, wt, cb, ct)."""

    def __init__(self, stations):
        self.st = stations
        xs = [r[0] for r in stations]
        self.x0, self.x1 = xs[0], xs[-1]
        self.f = [L.pchip(xs, [r[k] for r in stations]) for k in range(1, 9)]

    def sec(self, x):
        return [f(x) for f in self.f]

    def half(self, x):
        """Starboard outline from the belly centre to the top centre: [(y, s)]."""
        yb, ys, yt, wb, ws, wt, cb, ct = self.sec(x)
        cb = min(cb, 0.45 * (ys - yb), 0.45 * wb)
        ct = min(ct, 0.45 * max(yt - ys, 0.0), 0.45 * wt)
        k = (ws - wb) / max(ys - yb, 1e-6)
        pts = [(yb, 0.0), (yb, wb - cb), (yb + cb, wb + k * cb), (ys, ws)]
        if yt - ys > 0.02:
            kt = (wt - ws) / (yt - ys)
            pts += [(yt - ct, wt - kt * ct), (yt, wt - ct * 1.2)]
        else:
            pts += [(yt, ws - 0.02)]
        pts.append((yt, 0.0))
        return pts

    def ring(self, x, n_side=None):
        h = self.half(x)
        while len(h) < 7:                   # same point count everywhere (doubled corner)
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


def core_stations():
    return [(sx(px), sy(bot), sy(sill), sy(top), wb, ws, wt, cb, ct)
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


# --- canopy: the glazed top of the core between the windscreen and the pilot's back ------------
CANOPY_PX = [(158, 748), (178, 722), (196, 700), (230, 685), (270, 672), (300, 667), (346, 666),
             (354, 676), (357, 742), (282, 741), (200, 745)]
FRAME_X_PX = [196, 276, 282, 352]       # windscreen arch, CPG/pilot blast shield, pilot rear arch


def build_canopy(m):
    L.clear(["AH64_Canopy", "AH64_Glass", "AH64_CanopyFrame"])
    solid = bpy.data.objects["AH64_Core"]
    poly = [L.px_side(px, py) for px, py in CANOPY_PX]
    cut = L.prism("TMP_can", [D(x, y, -1.0) for x, y in poly], D(0, 0, -1.0), D(0, 0, 1.0), col=COL)
    glass = _surface_piece("AH64_Glass", solid, cut, m["glass"], sink=0.0)
    # open the skin under the glass (no z-fighting, and the crew show through)
    L.boolean(solid, cut, 'DIFFERENCE')
    if bpy.data.objects.get("TMP_can"):
        bpy.data.objects.remove(bpy.data.objects["TMP_can"], do_unlink=True)
    # frames: the outline on both sides and over the top, and the arches across
    parts = []
    for side in (1, -1):
        pts = []
        for (x, y) in poly:
            pts.append(D(x, y, side * (core_loft.half_width(x, y) + 0.006)))
        pts.append(pts[0])
        parts.append(tube("AH64_CanopyFrame_Side%d" % side, pts, 0.022, 6, m["frame"], cap=False))
    for px in FRAME_X_PX:
        x = sx(px)
        ring = core_loft.ring(x)
        sill = sy(745)
        pts = []
        for (y, s) in ring:                 # bottom -> starboard -> top -> port: keep the ordered run over the top
            if y >= sill - 0.02:
                q = D(x, y + 0.006, s + math.copysign(0.012, s) if abs(s) > 1e-6 else 0.0)
                if not pts or (q - pts[-1]).length > 1e-4:
                    pts.append(q)
        if len(pts) > 2:
            parts.append(tube("AH64_CanopyFrame_Arch%d" % px, pts, 0.03, 6, m["frame"], cap=True))
    return [glass, L.join("AH64_CanopyFrame", parts)]


# --- nose: TADS turret (sight) and PNVS (pilot's night vision) ---------------------------------------
TADS_C, TADS_R = (85, 765), 21          # side px; drawing x 0.30, y 1.70
PNVS_C = (88, 719)


def build_nose(m):
    L.clear(["AH64_TADS", "AH64_PNVS"])
    c = P(*TADS_C)
    r = TADS_R / PPM
    turret = L.join("AH64_TADS", [
        cyl("AH64_TADS_Drum", c + Vector((-r * 1.05, 0, 0)), c + Vector((r * 1.05, 0, 0)), r, segs=28, mat=m["skin"]),
        cyl("AH64_TADS_Neck", c + Vector((0, -0.10, 0)), c + Vector((0, -0.35, 0)), r * 0.55, segs=20, mat=m["skin_dark"]),
        # the two sensor windows facing forward, one each side of the drum
        cyl("AH64_TADS_DayTV", c + Vector((-0.20, r * 0.55, 0.02)), c + Vector((-0.20, r * 1.02, 0.02)), 0.10, segs=16, mat=m["lens"]),
        cyl("AH64_TADS_FLIR", c + Vector((0.20, r * 0.55, 0.0)), c + Vector((0.20, r * 1.02, 0.0)), 0.12, segs=16, mat=m["lens"]),
        box("AH64_TADS_Shroud", c + Vector((0, 0.02, r * 0.85)), (0.55, 0.34, 0.10), m["skin"], bevel=0.03),
    ])
    p = P(*PNVS_C)
    pnvs = L.join("AH64_PNVS", [
        sphere("AH64_PNVS_Ball", p, 0.13, 20, 10, m["skin"], scale=(1.0, 1.0, 0.9)),
        cyl("AH64_PNVS_Win", p + Vector((0, 0.06, 0)), p + Vector((0, 0.14, 0)), 0.07, segs=14, mat=m["lens"]),
        cyl("AH64_PNVS_Neck", p + Vector((0, -0.08, -0.05)), p + Vector((0, -0.10, -0.20)), 0.07, segs=12, mat=m["skin_dark"]),
    ])
    return [turret, pnvs]


# --- engines: two T700s high on the sides, black-hole IR suppressors behind -------------------------
ENG_S, ENG_Y = 0.97, 2.40
NACELLE = [(5.42, 0.20), (5.45, 0.30), (5.52, 0.35), (5.70, 0.37), (6.70, 0.37), (7.00, 0.34), (7.10, 0.28)]


def _revolve(name, prof, y, s, segs, mat, cap_front=False, cap_back=False, scale_y=1.0):
    verts, faces = [], []
    for (x, r) in prof:
        for k in range(segs):
            a = 2 * math.pi * k / segs
            ca, sa = math.cos(a), math.sin(a)
            # squarish: superellipse n 3
            e = 2.0 / 3.0
            cy = math.copysign(abs(ca) ** e, ca)
            cs = math.copysign(abs(sa) ** e, sa)
            verts.append(D(x, y + r * cy * scale_y, s + r * cs))
    n = len(prof)
    for i in range(n - 1):
        for k in range(segs):
            a, b = i * segs + k, i * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    if cap_front:
        faces.append(tuple(range(segs))[::-1])
    if cap_back:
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
        parts = [_revolve("AH64_Engine_Nacelle" + sfx, NACELLE, ENG_Y, s, 32, m["skin"], scale_y=0.95)]
        parts.append(_revolve("AH64_Engine_Intake" + sfx, [(5.44, 0.25), (5.60, 0.22)], ENG_Y, s, 24, m["dark"], cap_back=True))
        parts.append(cyl("AH64_Engine_Hub" + sfx, D(5.40, ENG_Y, s), D(5.55, ENG_Y, s), 0.08, 0.10, segs=14, mat=m["metal"]))
        # pylon from the fuselage to the nacelle
        parts.append(fbox("AH64_Engine_Pylon" + sfx, 6.25, ENG_Y - 0.05, side * 0.70, (0.40, 1.30, 0.38), m["skin"], bevel=0.05))
        # black-hole suppressor: a flat box with the exhaust turned out and down, the louvred cover
        sup = fbox("AH64_Engine_Supp" + sfx, 7.55, sy(726), side * 0.95, (0.42, 0.95, 0.62), m["skin"], bevel=0.06)
        parts.append(sup)
        for k in range(3):
            parts.append(fbox("AH64_Engine_Louvre%s%d" % (sfx, k), 7.40 + 0.22 * k, sy(712), side * 1.17, (0.04, 0.16, 0.30), m["exhaust"], tilt=0.3))
        parts.append(fbox("AH64_Engine_ExhOut" + sfx, 7.80, sy(735), side * 1.16, (0.04, 0.40, 0.26), m["dark"]))
        out.append(L.join("AH64_Engine_" + sfx, parts))
    # aft avionics bay / APU fairing between the suppressors and the deck over the gearbox
    out.append(L.join("AH64_Engine_Deck", [
        fbox("AH64_Engine_Deck_Gear", 5.05, sy(656) - 0.08, 0, (0.95, 1.6, 0.20), m["skin"], bevel=0.08),
        fbox("AH64_Engine_Deck_Mast", 5.28, sy(650), 0, (0.55, 0.75, 0.20), m["skin"], bevel=0.08),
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
    parts += _wheel("AH64_Gear_Tail", D(tx, ty, 0), L.TYRE_T, 0.12, m)
    parts.append(tube("AH64_Gear_TailFork", [D(tx - 0.45, sy(846), 0), D(tx, ty, 0.08)], 0.04, 8, m["steel"]))
    parts.append(tube("AH64_Gear_TailFork2", [D(tx - 0.45, sy(846), 0), D(tx, ty, -0.08)], 0.04, 8, m["steel"]))
    parts.append(tube("AH64_Gear_TailShock", [D(tx - 0.10, sy(820), 0), D(tx - 0.05, ty + 0.15, 0)], 0.04, 8, m["metal"]))
    return [L.join("AH64_Gear", parts)]


# --- tail: swept fin, stabilator, tail rotor gearbox -----------------------------------------------------
FIN_PX = [(1000, 789), (1040, 735), (1090, 655), (1130, 628), (1183, 622), (1185, 632), (1160, 745), (1152, 800), (1070, 800)]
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
        b = _blade("Blade_%d" % (k + 1), 0.62, ROTOR_R, BLADE_CHORD, m, droop=0.12, tip_sweep=0.16)
        b.parent = spin
        b.matrix_parent_inverse = Matrix()
        b.rotation_euler = (0, 0, a)
        hb = L.join("AH64_Rotor_Hub%d" % k, [
            box("AH64_Rotor_Strap%d" % k, Vector((0.40, 0, 0)), (0.55, 0.20, 0.10), m["steel"], bevel=0.02),
            box("AH64_Rotor_Grip%d" % k, Vector((0.62, 0, 0)), (0.30, 0.28, 0.16), m["metal"], bevel=0.03),
            cyl("AH64_Rotor_Link%d" % k, Vector((0.50, -0.16, 0.0)), Vector((0.44, -0.18, -0.38)), 0.02, segs=8, mat=m["steel"]),
            cyl("AH64_Rotor_Damper%d" % k, Vector((0.18, 0.16, 0.0)), Vector((0.55, 0.12, 0.0)), 0.045, segs=10, mat=m["dark"]),
        ])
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


def build_cockpit(m):
    L.clear(["AH64_Cockpit", "AH64_CPG", "AH64_Pilot", "DoorGunner_L"])
    parts = []
    for tag, seat, floor, x_panel in (("CPG", CPG_SEAT, 1.30, 1.70), ("Pilot", PILOT_SEAT, 1.52, 2.95)):
        x, y, s = seat
        parts += _seat("AH64_Cockpit_Seat" + tag, seat, m)
        parts.append(fbox("AH64_Cockpit_Floor" + tag, x - 0.25, floor, 0, (0.80, 1.05, 0.04), m["interior"]))
        top = core_loft.sec(x_panel)[2]
        parts.append(fbox("AH64_Cockpit_Panel" + tag, x_panel, top - 0.42, 0, (0.70, 0.16, 0.40), m["panel"], tilt=-0.35))
        parts.append(fbox("AH64_Cockpit_Screen" + tag, x_panel + 0.09, top - 0.40, 0, (0.40, 0.01, 0.22), m["screen"], tilt=-0.35))
        parts.append(fbox("AH64_Cockpit_Glare" + tag, x_panel - 0.05, top - 0.20, 0, (0.72, 0.30, 0.06), m["panel"]))
        for k in (1, -1):
            parts.append(fbox("AH64_Cockpit_Console%s%d" % (tag, k), x + 0.0, y + 0.10, k * 0.40, (0.14, 0.90, 0.22), m["panel"]))
    cpg_opt = fbox("AH64_Cockpit_ORT", 1.92, 2.00, 0, (0.30, 0.32, 0.24), m["panel"], bevel=0.03)   # CPG's sight unit
    parts.append(cpg_opt)
    cp = L.join("AH64_Cockpit", parts)
    cpg = _crew("DoorGunner_L", CPG_SEAT, m, 1.30)     # the CPG works the gun (hidden in his own view)
    pil = _crew("AH64_Pilot", PILOT_SEAT, m, 1.52)
    return [cp, cpg, pil]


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
    "cockpit": ("D", (3.70, 2.75, 0.0), (1.2, 2.0, 0.0), -16),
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

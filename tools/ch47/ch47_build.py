"""CH-47D Chinook build steps. exec() this file inside Blender after ch47_lib.py (see build_all.py),
then call the step functions. Each step deletes and rebuilds only its own objects.

Every number below is read off the Boeing general arrangement 145X1001 (tools/ch47/README.md says
how): the drawing frame is x aft from the nose tip, y up, s starboard, in metres. Widths come from
its top and front views, cross-section shapes from the 1:96 sheet's sections A-A, B-B, V-V."""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

L = ch47_lib  # noqa: F821  (set by build_all.py)
D = L.D
COL = "CH47"

REF_DIR = os.environ.get("CH47_REF_DIR", r"C:\Users\diesel\Documents\AirCavalryReforged\ch47_ref")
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

# crops (sheet px) the reference planes and the overlay renders use (tools/ch47/make_refs.py)
SIDE_CROP = (2700, 1150, 5000, 2250)   # GA sheet: x = (px - 2840) / PPM, y = (2200 - py) / PPM
TOP_CROP = (2700, 420, 5000, 990)      # GA sheet: x = (px - 2840) / PPM, s = (702.4 - py) / PPM
FRONT_CROP = (0, 0, 1119, 1566)        # front sheet: s = (555 - px) / FRONT_PPM, y = 1.983 + (1030 - py) / FRONT_PPM
SIDE_ROW0, TOP_ROW0 = 2200.0, 702.4
NOSE_PX = 2840.0
FRONT_PPM, FRONT_CX, FRONT_ROW_WL0 = 194.5, 555.0, 1030.0


def _side_center(crop):
    x0, y0, x1, y1 = crop
    return ((x0 + x1) / 2 - NOSE_PX) / PPM, (SIDE_ROW0 - (y0 + y1) / 2) / PPM


def _top_center(crop):
    x0, y0, x1, y1 = crop
    return ((x0 + x1) / 2 - NOSE_PX) / PPM, (TOP_ROW0 - (y0 + y1) / 2) / PPM


def _front_center(crop):
    x0, y0, x1, y1 = crop
    return (FRONT_CX - (x0 + x1) / 2) / FRONT_PPM, 1.983 + (FRONT_ROW_WL0 - (y0 + y1) / 2) / FRONT_PPM


def build_refs():
    x0, y0, x1, y1 = SIDE_CROP
    cx, cy = _side_center(SIDE_CROP)
    _ref_empty("REF_Side", os.path.join(REF_DIR, "ref_side.png"), D(cx, cy, -4.0), L.D_dir(-1, 0), L.D_dir(0, 1), (x1 - x0) / PPM)
    x0, y0, x1, y1 = TOP_CROP
    cx, cs = _top_center(TOP_CROP)
    _ref_empty("REF_Top", os.path.join(REF_DIR, "ref_top.png"), D(cx, -0.3, cs), L.D_dir(-1, 0), L.D_dir(0, 0, 1), (x1 - x0) / PPM)
    x0, y0, x1, y1 = FRONT_CROP
    cs, cy = _front_center(FRONT_CROP)
    _ref_empty("REF_Front", os.path.join(REF_DIR, "ref_front.png"), D(-6.0, cy, cs), Vector((-1, 0, 0)),
               L.D_dir(0, 1).normalized(), (y1 - y0) / FRONT_PPM)
    col = bpy.data.collections.get("Reference")
    if col:
        col.hide_render = True


# --- materials -----------------------------------------------------------------------------------

def mats():
    return {
        # US Army CH-47D: olive drab (FS 34087-ish), black walkways, dark interior
        "skin": L.material("CH47_Skin", (0.105, 0.115, 0.075), 0.7),
        "skin_dark": L.material("CH47_SkinDark", (0.07, 0.075, 0.05), 0.75),
        "glass": L.material("CH47_Glass", (0.45, 0.52, 0.55), 0.05, alpha=0.25),
        "frame": L.material("CH47_Frame", (0.06, 0.065, 0.045), 0.6),
        "dark": L.material("CH47_Dark", (0.03, 0.03, 0.03), 0.8),
        "metal": L.material("CH47_Metal", (0.42, 0.42, 0.43), 0.4, 0.8),
        "steel": L.material("CH47_Steel", (0.26, 0.26, 0.27), 0.35, 0.9),
        "interior": L.material("CH47_Interior", (0.30, 0.32, 0.27), 0.85),
        "insulation": L.material("CH47_Insulation", (0.36, 0.37, 0.30), 0.95),
        "floor": L.material("CH47_Floor", (0.12, 0.12, 0.11), 0.9),
        "blade": L.material("CH47_Blade", (0.06, 0.065, 0.05), 0.6),
        "blade_tip": L.material("CH47_BladeTip", (0.80, 0.72, 0.15), 0.5),
        "seat": L.material("CH47_Seat", (0.07, 0.07, 0.065), 0.8),
        "web": L.material("CH47_Web", (0.45, 0.10, 0.07), 0.9),
        "canvas": L.material("CH47_Canvas", (0.30, 0.29, 0.20), 0.95),
        "tube": L.material("CH47_Tube", (0.55, 0.55, 0.55), 0.4, 0.7),
        "flight_suit": L.material("CH47_FlightSuit", (0.26, 0.27, 0.19), 0.9),
        "helmet": L.material("CH47_Helmet", (0.20, 0.21, 0.17), 0.5),
        "skin_face": L.material("CH47_Face", (0.70, 0.52, 0.42), 0.7),
        "panel": L.material("CH47_Panel", (0.05, 0.055, 0.06), 0.7),
        "screen": L.material("CH47_Screen", (0.04, 0.07, 0.05), 0.3, emission=(0.02, 0.07, 0.03)),
        "exhaust": L.material("CH47_Exhaust", (0.13, 0.11, 0.09), 0.5, 0.6),
        "rubber": L.material("CH47_Rubber", (0.025, 0.025, 0.025), 0.9),
        "stencil": L.material("CH47_Stencil", (0.02, 0.02, 0.02), 0.7),
        "flash": L.material("CH47_Flash", (1.0, 0.75, 0.3), 0.5, emission=(1.0, 0.6, 0.2)),
        "light_red": L.material("CH47_NavRed", (0.8, 0.05, 0.05), 0.3, emission=(1.0, 0.0, 0.0)),
        "light_green": L.material("CH47_NavGreen", (0.05, 0.8, 0.1), 0.3, emission=(0.0, 1.0, 0.0)),
        "light_white": L.material("CH47_NavWhite", (0.9, 0.9, 0.9), 0.3, emission=(1.0, 1.0, 1.0)),
    }


# --- hull ----------------------------------------------------------------------------------------
# (x, y_bottom, y_widest, y_top, half_width, n_top, n_bottom). Top and bottom lines from column
# scans of the GA side view, half-widths from its top view. Section B-B: a tall rounded box, flat
# floor, the roof corners well rounded. x 0.62-1.0 is the windscreen rising to the roof; from
# x 11.4 the floor line climbs as the loading ramp to the tail.
HULL = [
    (-0.02, 1.80, 1.90, 1.98, 0.22, 2.2, 2.2),
    (0.03, 1.64, 1.88, 2.05, 0.50, 2.4, 2.4),
    (0.10, 1.52, 1.87, 2.10, 0.66, 2.5, 2.5),
    (0.22, 1.39, 1.87, 2.17, 0.77, 2.6, 2.6),
    (0.40, 1.29, 1.89, 2.26, 0.88, 2.7, 2.8),
    (0.62, 1.19, 1.93, 2.34, 0.96, 2.8, 3.0),
    (0.80, 1.13, 1.97, 2.66, 1.02, 2.8, 3.2),
    (1.00, 1.09, 2.02, 3.00, 1.07, 2.8, 3.4),
    (1.15, 1.06, 2.08, 3.15, 1.11, 2.9, 3.6),
    (1.30, 1.04, 2.13, 3.27, 1.15, 3.0, 3.8),
    (1.55, 1.02, 2.20, 3.33, 1.18, 3.1, 4.0),
    (1.80, 0.98, 2.27, 3.37, 1.22, 3.2, 4.3),
    (2.15, 0.97, 2.33, 3.40, 1.27, 3.3, 4.6),
    (2.60, 0.95, 2.38, 3.41, 1.32, 3.4, 5.0),
    (3.00, 0.93, 2.40, 3.41, 1.35, 3.5, 5.2),
    (3.60, 0.92, 2.42, 3.41, 1.37, 3.5, 5.4),
    (11.00, 0.89, 2.42, 3.40, 1.37, 3.5, 5.4),
    (11.60, 0.92, 2.45, 3.39, 1.37, 3.5, 5.0),
    (12.20, 1.05, 2.50, 3.38, 1.37, 3.5, 4.4),
    (12.80, 1.27, 2.58, 3.38, 1.37, 3.5, 3.8),
    (13.40, 1.52, 2.68, 3.38, 1.37, 3.5, 3.4),
    (14.00, 1.80, 2.80, 3.38, 1.36, 3.5, 3.0),
    (14.50, 2.15, 2.92, 3.38, 1.30, 3.4, 2.8),
    (15.00, 2.58, 3.05, 3.37, 1.15, 3.0, 2.6),
    (15.30, 2.90, 3.12, 3.32, 0.85, 2.6, 2.4),
    (15.45, 3.05, 3.12, 3.18, 0.30, 2.2, 2.2),
]
hull_loft = L.Loft(HULL)
HULL_N = 32


def hull_xs():
    xs = [-0.02, -0.01, 0.0, 0.015, 0.03, 0.05, 0.075, 0.10, 0.14, 0.19, 0.25, 0.32]
    x = 0.40
    while x < 3.6:
        xs.append(round(x, 3))
        x += 0.08
    while x < 11.0:
        xs.append(round(x, 3))
        x += 0.4
    while x < 15.3:
        xs.append(round(x, 3))
        x += 0.15
    xs += [15.36, 15.41, 15.45]
    return xs


def build_hull(m):
    L.clear(["CH47_Hull"])
    return L.loft_mesh("CH47_Hull", hull_loft, hull_xs(), HULL_N, mat=m["skin"])


# --- side fuel pods (sponsons), from x 3.6 to the ramp ------------------------------------------------
POD_S = 1.30           # pod section centre; outer edge s 1.90 (149 in overall over the pods)
POD = [
    (3.60, 1.32, 1.50, 1.68, 0.08, 2.0, 2.0),
    (3.70, 1.14, 1.48, 1.84, 0.30, 2.2, 2.2),
    (3.90, 1.04, 1.46, 1.96, 0.46, 2.4, 2.6),
    (4.30, 0.99, 1.45, 2.04, 0.57, 2.5, 3.0),
    (5.00, 0.98, 1.45, 2.06, 0.60, 2.5, 3.0),
    (11.40, 0.98, 1.45, 2.06, 0.60, 2.5, 3.0),
    (11.90, 1.02, 1.50, 2.05, 0.55, 2.5, 3.0),
    (12.30, 1.15, 1.58, 2.02, 0.40, 2.4, 2.6),
    (12.55, 1.35, 1.66, 1.95, 0.16, 2.2, 2.2),
]
pod_loft = L.Loft(POD)


def build_pods(m):
    L.clear(["CH47_Pod"])
    xs = [3.60, 3.63, 3.67, 3.72, 3.80, 3.90, 4.05, 4.30, 4.6, 5.0] + [5.0 + 0.8 * i for i in range(1, 8)] + [11.4, 11.65, 11.9, 12.1, 12.3, 12.45, 12.55]
    out = []
    solid = L.loft_mesh("TMP_PodHull", hull_loft, hull_xs(), HULL_N)
    for side in (1, -1):
        pod = L.loft_mesh("CH47_Pod_" + ("R" if side > 0 else "L"), pod_loft, sorted(set(xs)), 20, s_offset=side * POD_S, mat=m["skin"])
        L.boolean(pod, solid, 'DIFFERENCE', apply=True)     # nothing of the pod inside the cabin
        out.append(pod)
    bpy.data.objects.remove(solid, do_unlink=True)
    return out


# --- forward pylon (transmission + rotor head fairing), tunnel cover, aft pylon --------------------
# Side outlines from the GA side view; widths from the front view (both pylons about 1.15 m).
FWD_PYLON = [
    (1.04, 3.00, 3.60, 4.02, 0.18, 6.0, 6.0),
    (1.12, 3.00, 3.60, 4.09, 0.36, 6.0, 6.0),
    (1.30, 3.00, 3.62, 4.16, 0.48, 6.0, 6.0),
    (1.80, 3.05, 3.65, 4.27, 0.56, 6.0, 6.0),
    (2.40, 3.10, 3.65, 4.38, 0.58, 6.0, 6.0),
    (3.30, 3.15, 3.65, 4.38, 0.55, 6.0, 6.0),
    (3.47, 3.20, 3.65, 4.30, 0.45, 6.0, 6.0),
]
TUNNEL = [
    (3.35, 3.20, 3.38, 3.53, 0.30, 4.0, 4.0),
    (10.90, 3.20, 3.38, 3.53, 0.30, 4.0, 4.0),
]
AFT_PYLON = [
    (10.55, 3.25, 3.42, 3.53, 0.30, 6.0, 6.0),
    (10.80, 3.25, 3.55, 3.72, 0.45, 6.0, 6.0),
    (11.05, 3.25, 3.70, 3.97, 0.55, 6.0, 6.0),
    (11.20, 3.25, 3.80, 4.30, 0.58, 6.0, 6.0),
    (11.35, 3.25, 3.90, 4.75, 0.60, 6.0, 6.0),
    (11.55, 3.25, 4.00, 5.02, 0.60, 6.0, 6.0),
    (11.90, 3.25, 4.10, 5.22, 0.60, 6.0, 6.0),
    (12.40, 3.25, 4.20, 5.38, 0.60, 6.0, 6.0),
    (12.95, 3.25, 4.30, 5.52, 0.60, 6.0, 6.0),
    (13.10, 3.25, 4.30, 5.64, 0.60, 6.0, 6.0),
    (14.40, 3.25, 4.30, 5.65, 0.60, 6.0, 6.0),
    (14.85, 3.25, 4.30, 5.58, 0.60, 6.0, 6.0),
    (15.15, 3.20, 4.30, 5.50, 0.58, 6.0, 6.0),
    (15.30, 3.08, 4.25, 5.40, 0.52, 5.0, 5.0),
    (15.40, 3.02, 4.20, 5.22, 0.26, 3.0, 3.0),
]

# Aft fuselage shoulders: on the real aircraft the aft pylon flares out at its foot into the
# rounded rear of the fuselage, so from behind the pylon, the cargo door and the ramp read as
# one tall body (GA side view: the pylon's trailing edge runs straight down to the rear tip at
# WL ~117 in, x 15.39). Without this the hull's rear end stuck out behind the narrow pylon as
# a thin flat oval ledge.
# (x, top of the flare, share of the hull's width at its foot); the foot sits on the hull at
# y 3.20, so its width comes from the hull itself and the two meet without a step. A concave
# flank (n 0.85) climbs from the fuselage side to the pylon wall; its crown stays inside the
# pylon except behind it, where it closes down as the tail cone over the cargo door.
AFT_SHOULDER_RUN = [(12.90, 4.10, 0.60), (13.50, 4.75, 0.97), (14.10, 5.00, 0.99), (14.60, 5.00, 0.99),
                    (15.00, 4.80, 0.99), (15.20, 4.30, 0.99), (15.32, 3.80, 0.99)]


def aft_shoulder_stations():
    st = []
    for x, yt, k in AFT_SHOULDER_RUN:
        w = hull_loft.half_width(x, 3.20) * k - 0.01
        st.append((x, 3.15, 3.20, yt, w, 0.85, 2.0))
    st.append((15.43, 3.06, 3.10, 3.45, 0.22, 1.2, 2.0))
    return st


def _loft_xs(stations, step):
    xs = []
    for (a, *_), (b, *_) in zip(stations, stations[1:]):
        n = max(1, int(math.ceil((b - a) / step)))
        xs += [a + (b - a) * i / n for i in range(n)]
    return xs + [stations[-1][0]]


def build_pylons(m):
    L.clear(["CH47_FwdPylon", "CH47_Tunnel", "CH47_AftPylon", "CH47_AftShoulder"])
    fp = L.loft_mesh("CH47_FwdPylon", L.Loft(FWD_PYLON), _loft_xs(FWD_PYLON, 0.12), 24, mat=m["skin"])
    tu = L.loft_mesh("CH47_Tunnel", L.Loft(TUNNEL), _loft_xs(TUNNEL, 0.5), 16, mat=m["skin"])
    ap = L.loft_mesh("CH47_AftPylon", L.Loft(AFT_PYLON), _loft_xs(AFT_PYLON, 0.12), 24, mat=m["skin"])
    sst = aft_shoulder_stations()
    sh = L.loft_mesh("CH47_AftShoulder", L.Loft(sst), _loft_xs(sst, 0.08), 40, mat=m["skin"])
    return [fp, tu, ap, sh]


# --- engines: two T55 nacelles on the aft pylon -------------------------------------------------------
ENG_Y, ENG_S = 3.68, 1.22      # WL 66, 48 in either side of the centreline
# (x, radius) along the nacelle: intake lip, body, taper to the exhaust
NACELLE = [(11.12, 0.30), (11.16, 0.355), (11.24, 0.39), (11.40, 0.405), (11.90, 0.41), (12.30, 0.395),
           (12.50, 0.36), (12.60, 0.30)]
EXHAUST = [(12.58, 0.27), (13.15, 0.255)]


def _revolve(name, prof, y, s, segs, mat, cap_front=False, cap_back=False):
    verts, faces = [], []
    for (x, r) in prof:
        for k in range(segs):
            a = 2 * math.pi * k / segs
            verts.append(D(x, y + r * math.cos(a), s + r * math.sin(a)))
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
    L.clear(["CH47_Engine"])
    out = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        s = side * ENG_S
        parts = [_revolve("CH47_Engine_Nacelle" + sfx, NACELLE, ENG_Y, s, 32, m["skin"])]
        # inner wall of the intake and the particle-separator dome in its mouth
        parts.append(_revolve("CH47_Engine_Lip" + sfx, [(11.12, 0.30), (11.30, 0.28)], ENG_Y, s, 32, m["skin_dark"]))
        parts.append(_revolve("CH47_Engine_Dome" + sfx, [(10.88, 0.0), (10.92, 0.10), (11.00, 0.18), (11.12, 0.23), (11.30, 0.25)], ENG_Y, s, 24, m["metal"]))
        parts.append(_revolve("CH47_Engine_Exhaust" + sfx, EXHAUST, ENG_Y, s, 24, m["exhaust"]))
        # open pipe: straight dark inner wall and the turbine's centre cone, not a dome
        parts.append(_revolve("CH47_Engine_ExhIn" + sfx, [(13.15, 0.245), (12.70, 0.245)], ENG_Y, s, 24, m["dark"], cap_back=True))
        parts.append(_revolve("CH47_Engine_ExhCone" + sfx, [(12.72, 0.15), (12.90, 0.10), (13.02, 0.0)], ENG_Y, s, 16, m["exhaust"]))
        # mounting fairing under the nacelle and the strut to the pylon
        prof = [(11.2, 3.30), (11.35, 3.08), (12.0, 2.97), (12.8, 3.02), (13.15, 3.20), (13.10, 3.45), (11.3, 3.45)]
        inner, outer = side * (ENG_S - 0.17), side * (ENG_S + 0.17)
        f = L.prism("CH47_Engine_Fairing" + sfx, [D(x, y, inner) for (x, y) in prof], D(0, 0, inner), D(0, 0, outer), m["skin"], col=COL)
        bev = f.modifiers.new("bev", 'BEVEL')
        bev.width = 0.06
        bev.segments = 3
        L.apply_mods(f)
        parts.append(f)
        strut = [(11.55, 3.50), (11.75, 3.85), (12.85, 3.85), (12.95, 3.50)]
        st = L.prism("CH47_Engine_Strut" + sfx, [D(x, y, side * 0.55) for (x, y) in strut], D(0, 0, side * 0.55), D(0, 0, side * (ENG_S - 0.2)), m["skin"], col=COL)
        parts.append(st)
        out.append(L.join("CH47_Engine_" + sfx, parts))
    return out


# --- landing gear: twin-wheel forward gear on the pods, single steerable aft wheels -------------------
FWD_GEAR_S = (1.39, 1.73)      # tyre centres, front view
AFT_GEAR_S = 1.60
TYRE_W = 0.17


def _wheel(name, centre, r, w, m):
    x, y, s = centre
    tyre = _revolve(name + "_Tyre", [(0, 0)], y, s, 4, m["rubber"])        # placeholder, replaced below
    bpy.data.objects.remove(tyre, do_unlink=True)
    a, b = D(x, y, s - w / 2), D(x, y, s + w / 2)
    t = cyl(name + "_Tyre", a, b, r, segs=24, mat=m["rubber"])
    bev = t.modifiers.new("bev", 'BEVEL')
    bev.width = 0.05
    bev.segments = 3
    L.apply_mods(t)
    hub = cyl(name + "_Hub", D(x, y, s - w / 2 - 0.01), D(x, y, s + w / 2 + 0.01), r * 0.55, segs=16, mat=m["metal"])
    return [t, hub]


def build_gear(m):
    L.clear(["CH47_Gear"])
    parts = []
    xf, yf = L.WHEEL_F
    xa, ya = L.WHEEL_A
    r = L.TYRE_R
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        g = []
        s0, s1 = FWD_GEAR_S
        for k, s in enumerate((s0, s1)):
            g += _wheel("CH47_Gear_F%s%d" % (sfx, k), (xf, yf, side * s), r, TYRE_W, m)
        sm = side * (s0 + s1) / 2
        g.append(cyl("CH47_Gear_FAxle" + sfx, D(xf, yf, side * s0), D(xf, yf, side * s1), 0.05, segs=10, mat=m["steel"]))
        g.append(cyl("CH47_Gear_FStrut" + sfx, D(xf + 0.05, yf, sm), D(xf - 0.02, 1.05, sm), 0.075, segs=12, mat=m["metal"]))
        g.append(cyl("CH47_Gear_FOleo" + sfx, D(xf + 0.03, yf + 0.35, sm), D(xf - 0.02, 1.05, sm), 0.10, segs=12, mat=m["skin"]))
        g.append(cyl("CH47_Gear_FDrag" + sfx, D(xf + 0.03, yf + 0.30, sm), D(xf + 0.75, 1.02, sm * 0.92), 0.045, segs=8, mat=m["skin"]))
        # aft: one wheel on a trailing arm under the pod's tail
        sa = side * AFT_GEAR_S
        g += _wheel("CH47_Gear_A%s" % sfx, (xa, ya, sa), r, 0.22, m)
        g.append(cyl("CH47_Gear_AFork" + sfx, D(xa, ya, sa - side * 0.17), D(xa, ya, sa), 0.045, segs=10, mat=m["steel"]))
        g.append(cyl("CH47_Gear_AStrut" + sfx, D(xa, ya + 0.05, sa - side * 0.17), D(xa - 0.12, 1.30, side * 1.42), 0.08, segs=12, mat=m["metal"]))
        g.append(cyl("CH47_Gear_AOleo" + sfx, D(xa - 0.05, ya + 0.40, sa - side * 0.17), D(xa - 0.12, 1.30, side * 1.42), 0.105, segs=12, mat=m["skin"]))
        g.append(cyl("CH47_Gear_ABrace" + sfx, D(xa - 0.04, ya + 0.30, sa - side * 0.17), D(xa - 0.75, 1.15, side * 1.32), 0.045, segs=8, mat=m["skin"]))
        parts.append(L.join("CH47_Gear_" + sfx, g))
    return parts


# --- rotors: two three-blade rotors, 60 ft, the forward one turning anticlockwise (from above) --------
ROTOR_R = 9.144
BLADE_CHORD = 0.81      # 32 in
AFT_PHASE = math.pi / 3  # aft rotor's blade angle offset (see build_clips)


def _shaft_axis(tilt):
    """Unit shaft axis in the model frame: tilted forward (towards -x drawing) by `tilt`."""
    return L.D_dir(-math.sin(tilt), math.cos(tilt)).normalized()


def _rotor(name, hub, tilt, m, blade_prefix, spin_sign):
    hx, hy = hub
    axis = _shaft_axis(tilt)
    centre = D(hx, hy)
    rot = axis.to_track_quat('Z', 'Y').to_matrix().to_4x4()
    # orient so local +Y points forward-ish (model +Y) projected on the disc
    fwd = Vector((0, 1, 0))
    fwd = (fwd - axis * fwd.dot(axis)).normalized()
    xax = fwd.cross(axis).normalized()
    mw = Matrix((xax, fwd, axis)).transposed().to_4x4()
    mw.translation = centre
    base = L.empty(name, (0, 0, 0), col=COL, size=1.2)
    base.matrix_world = mw
    root = L.empty(name + "_Spin", (0, 0, 0), col=COL, size=1.0)     # turns about its local Z (the shaft)
    root.parent = base
    root.matrix_parent_inverse = Matrix()
    root.matrix_basis = Matrix()
    for k in range(3):
        a = k * 2 * math.pi / 3
        b = _blade("%s%d" % (blade_prefix, k + 1), 0.95, ROTOR_R, BLADE_CHORD, m, droop=0.30, tip_sweep=0.0)
        b.parent = root
        b.matrix_parent_inverse = Matrix()
        b.location = (0, 0, 0)
        b.rotation_euler = (0, 0, a)
        # pitch housing, lag damper and pitch link
        hsg = box("%s_Housing%d" % (name, k), (0, 0, 0), (0.62, 0.26, 0.22), m["metal"], bevel=0.03)
        hsg.data.transform(Matrix.Translation((0.62, 0, 0)))
        arm = box("%s_Arm%d" % (name, k), (0, 0, 0), (0.45, 0.22, 0.16), m["steel"], bevel=0.02)
        arm.data.transform(Matrix.Translation((0.25, 0, 0)))
        damp = cyl("%s_Damper%d" % (name, k), Vector((0.20, 0.20, 0.02)), Vector((0.80, 0.16, 0.02)), 0.05, segs=10, mat=m["dark"])
        link = cyl("%s_Link%d" % (name, k), Vector((0.55, -0.20, -0.05)), Vector((0.42, -0.25, -0.55)), 0.022, segs=8, mat=m["steel"])
        hb = L.join("%s_HubBits%d" % (name, k), [hsg, arm, damp, link])
        hb.parent = root
        hb.matrix_parent_inverse = Matrix()
        hb.rotation_euler = (0, 0, a)
    cap = cyl("%s_HubCap" % name, Vector((0, 0, -0.10)), Vector((0, 0, 0.22)), 0.30, 0.18, segs=24, mat=m["metal"])
    cap.parent = root
    cap.matrix_parent_inverse = Matrix()
    nut = cyl("%s_HubNut" % name, Vector((0, 0, 0.22)), Vector((0, 0, 0.36)), 0.10, 0.07, segs=16, mat=m["steel"])
    nut.parent = root
    nut.matrix_parent_inverse = Matrix()
    # shaft and swashplate (static, not spinning)
    shaft = cyl("%s_Shaft" % name, centre - axis * 0.75, centre + axis * 0.05, 0.12, segs=16, mat=m["steel"])
    swash = cyl("%s_Swash" % name, centre - axis * 0.62, centre - axis * 0.55, 0.36, segs=24, mat=m["metal"])
    return base, [shaft, swash]


def build_rotors(m):
    L.clear(["CH47_RotorF", "CH47_RotorA", "BladeF_", "BladeA_"])
    rf, sf = _rotor("CH47_RotorF", L.HUB_F, L.SHAFT_TILT_F, m, "BladeF_", 1)
    ra, sa = _rotor("CH47_RotorA", L.HUB_A, L.SHAFT_TILT_A, m, "BladeA_", -1)
    # stagger: the aft rotor's blades sit half-way between the forward rotor's (they mesh)
    bpy.data.objects["CH47_RotorA_Spin"].rotation_euler = (0, 0, AFT_PHASE)
    return [rf, ra] + sf + sa




# --- glazing, crew door, gun window, cabin windows, ramp and cargo door ------------------------------

def _fv(px, py):
    """Front-sheet pixel -> (s, y) in the drawing frame."""
    return ((FRONT_CX - px) / FRONT_PPM, 1.983 + (FRONT_ROW_WL0 - py) / FRONT_PPM)


# front view panes, sheet px of the starboard one (the port one mirrors), and how far aft the
# cutter reaches (it must stop short of the side skin behind the pane)
FRONT_PANES = {
    "WindC": ([(512, 860), (598, 860), (598, 968), (512, 968)], 1.10, False),
    "Wind": ([(388, 858), (500, 858), (500, 970), (380, 975)], 1.10, True),
    "Brow": ([(385, 845), (470, 845), (472, 800), (430, 795)], 1.45, True),
    "Chin": ([(334, 1000), (360, 985), (392, 990), (430, 1038), (480, 1088), (508, 1130), (505, 1175),
              (460, 1180), (400, 1150), (352, 1105), (334, 1060)], 0.85, True),
}
# side view panes (x, y), both sides; depth = from what |s| the cutter starts
SIDE_PANES = {
    "Corner": ([(0.64, 2.34), (0.94, 2.89), (1.20, 2.89), (1.00, 2.34)], 0.86),
    "DoorUp": ([(1.08, 2.30), (1.29, 2.89), (1.65, 2.89), (1.79, 2.50), (1.68, 2.30)], 0.60),
    "DoorLow": ([(0.77, 1.58), (1.03, 2.23), (1.64, 2.23), (1.42, 1.58)], 0.60),
    "Eyebrow": ([(1.06, 2.95), (1.58, 2.95), (1.53, 3.20), (1.30, 3.16), (1.12, 3.05)], 0.62),
}
CABIN_WINDOWS = [(4.97, 2.50), (6.98, 2.50), (9.05, 2.50), (11.07, 2.52)]
WIN_R = 0.21
CREW_DOOR = [(2.45, 1.02), (2.45, 2.95), (3.27, 2.95), (3.27, 1.02)]      # starboard, split at y 1.95
CREW_DOOR_SPLIT = 1.95
CREW_DOOR_WIN = (2.86, 2.48, 0.22)
GUN_WINDOW = [(2.45, 2.05), (2.45, 2.90), (3.30, 2.90), (3.30, 2.05)]     # port escape window
RAMP_HINGE = (12.15, 1.12)
RAMP_POLY = [(12.15, 0.60), (12.15, 1.12), (14.20, 2.14), (15.80, 2.14), (15.80, 0.60)]
CARGO_DOOR_POLY = [(14.20, 2.14), (15.80, 2.14), (15.80, 3.05), (14.90, 3.05)]
CARGO_DOOR_HINGE = (15.25, 3.05)
RAMP_OPEN_DEG = 44.0        # tip on the ground (the sheet's "ramp open")


def _closed_hull():
    return L.loft_mesh("TMP_HullSolid", hull_loft, hull_xs(), HULL_N)


def _front_prism(name, poly_sy, x_end):
    return L.prism(name, [D(-0.6, y, s) for (s, y) in poly_sy], D(-0.6, 0, 0), D(x_end, 0, 0), col=COL)


def _through_prism(name, poly, half=2.2):
    return L.prism(name, [D(x, y, -half) for (x, y) in poly], D(0, 0, -half), D(0, 0, half), col=COL)


def _circle(c, r, n=20):
    return [(c[0] + r * math.cos(2 * math.pi * k / n), c[1] + r * math.sin(2 * math.pi * k / n)) for k in range(n)]


def build_glazing_and_doors(m):
    L.clear(["CH47_Glass", "CH47_CrewDoor", "CH47_GunWindow", "CH47_Ramp", "CH47_CargoDoor", "CH47_Frame", "TMP_", "CUT_"])
    hull = bpy.data.objects["CH47_Hull"]
    solid = _closed_hull()
    if len(hull.data.materials) < 2:
        hull.data.materials.append(m["interior"])
    sol = hull.modifiers.new("shell", 'SOLIDIFY')
    sol.thickness = 0.035
    sol.offset = -1.0
    sol.material_offset = 1
    sol.use_even_offset = True
    L.apply_mods(hull)
    glass, out = [], []

    def cut_glass(key, make_cutter, sink=0.012):
        c = make_cutter("CUT_" + key)
        L.boolean(hull, c, 'DIFFERENCE')
        c = make_cutter("CUT_" + key)
        g = _surface_piece("CH47_Glass_" + key, solid, c, m["glass"], sink=sink)
        bpy.data.objects.remove(c, do_unlink=True)
        glass.append(g)

    for key, (pix, x_end, mirror) in FRONT_PANES.items():
        sides = (1, -1) if mirror else (1,)
        for side in sides:
            poly = [_fv(px, py) for (px, py) in pix]
            poly = [(side * s, y) for (s, y) in poly]
            if side < 0:
                poly.reverse()
            poly = rounded(poly, 0.035)
            cut_glass("%s_%d" % (key, side), lambda n, p=poly, xe=x_end: _front_prism(n, p, xe))
    for key, (poly, depth) in SIDE_PANES.items():
        for side in (1, -1):
            pr = rounded(poly, 0.04)
            cut_glass("%s_%d" % (key, side), lambda n, p=pr, sd=side, dp=depth: _side_prism(n, p, sd, (dp, 1.7)))
    for k, c in enumerate(CABIN_WINDOWS):
        for side in (1, -1):
            if side > 0 and k == -1:
                continue
            cut_glass("Cabin%d_%d" % (k, side), lambda n, p=_circle(c, WIN_R), sd=side: _side_prism(n, p, sd, (1.0, 1.7)))
    # round window in the port escape panel, square frame round it is the gun window below
    # crew door (starboard): upper half hinges up inside, lower half folds down as steps
    up_poly = [(x, max(y, CREW_DOOR_SPLIT)) for (x, y) in CREW_DOOR]
    lo_poly = [(x, min(y, CREW_DOOR_SPLIT)) for (x, y) in CREW_DOOR]
    for key, poly in (("Up", up_poly), ("Low", lo_poly)):
        pr = rounded(poly, 0.04)
        door = _surface_piece("CH47_CrewDoor" + key, solid, _side_prism("TMP_cd", pr, 1, (0.6, 1.7)), m["skin"], shell=0.03, interior=m["interior"])
        out.append(door)
    L.boolean(hull, _side_prism("TMP_cd2", rounded(CREW_DOOR, 0.04), 1, (0.6, 1.7)), 'DIFFERENCE')
    dw = _circle(CREW_DOOR_WIN[:2], CREW_DOOR_WIN[2])
    L.boolean(out[0], _side_prism("TMP_dw", dw, 1, (0.3, 1.9)), 'DIFFERENCE')
    g = _surface_piece("CH47_Glass_CrewDoor", solid, _side_prism("TMP_dw2", dw, 1, (0.6, 1.7)), m["glass"], sink=0.015)
    L.set_origin(out[0], D(CREW_DOOR[0][0] + 0.4, CREW_DOOR[1][1], hull_loft.half_width(2.86, 2.95) - 0.1))
    L.set_origin(out[1], D(CREW_DOOR[0][0] + 0.4, CREW_DOOR[0][1], hull_loft.half_width(2.86, 1.05)))
    L.parent_keep(g, out[0])
    # port gun / escape window: hinged at its top, swings in and up
    pr = rounded(GUN_WINDOW, 0.04)
    gw = _surface_piece("CH47_GunWindow", solid, _side_prism("TMP_gw", pr, -1, (0.6, 1.7)), m["skin"], shell=0.03, interior=m["interior"])
    L.boolean(hull, _side_prism("TMP_gw2", pr, -1, (0.6, 1.7)), 'DIFFERENCE')
    pw = _circle((2.875, 2.50), 0.22)
    L.boolean(gw, _side_prism("TMP_gwc", pw, -1, (0.3, 1.9)), 'DIFFERENCE')
    g2 = _surface_piece("CH47_Glass_GunWindow", solid, _side_prism("TMP_gwc2", pw, -1, (0.6, 1.7)), m["glass"], sink=0.015)
    L.set_origin(gw, D(2.875, 2.90, -hull_loft.half_width(2.875, 2.90)))
    L.parent_keep(g2, gw)
    out.append(gw)
    # loading ramp and the cargo door above it
    ramp = _surface_piece("CH47_Ramp", solid, _through_prism("TMP_rp", RAMP_POLY), m["skin"], shell=0.04, interior=m["floor"])
    L.boolean(hull, _through_prism("TMP_rp2", RAMP_POLY), 'DIFFERENCE')
    L.set_origin(ramp, D(*RAMP_HINGE))
    cdoor = _surface_piece("CH47_CargoDoor", solid, _through_prism("TMP_cg", CARGO_DOOR_POLY, 1.12), m["skin"], shell=0.03, interior=m["interior"])
    L.boolean(hull, _through_prism("TMP_cg2", CARGO_DOOR_POLY, 1.12), 'DIFFERENCE')
    L.set_origin(cdoor, D(*CARGO_DOOR_HINGE))
    out += [ramp, cdoor]
    for ob in list(bpy.data.objects):
        if ob.name.startswith(("TMP_", "CUT_")):
            bpy.data.objects.remove(ob, do_unlink=True)
    # dark seams so the doors and the ramp read from outside
    seams = []

    def on_skin(side, out_by=0.004):
        return lambda p: D(p[0], p[1], side * (hull_loft.half_width(p[0], p[1]) + out_by))
    seams.append(_frame_strip("CH47_Frame_CrewDoor", rounded(CREW_DOOR, 0.04), on_skin(1), 0.010, m["dark"]))
    seams.append(tube("CH47_Frame_CrewSplit", [on_skin(1)((x, CREW_DOOR_SPLIT)) for x in (2.47, 2.86, 3.25)], 0.008, 6, m["dark"]))
    seams.append(_frame_strip("CH47_Frame_GunWindow", rounded(GUN_WINDOW, 0.04), on_skin(-1), 0.010, m["dark"]))
    for side in (1, -1):
        edge = [(12.15 + 0.1 * i, 1.12 + 0.0498 * i) for i in range(21)]
        pts = [on_skin(side)(p) for p in edge if hull_loft.half_width(*p) > 0.05]
        seams.append(tube("CH47_Frame_Ramp%d" % side, pts, 0.012, 6, m["dark"]))
        pts = [on_skin(side)((x, 2.14)) for x in (14.2, 14.5, 14.8, 15.1) if hull_loft.half_width(x, 2.14) > 0.05]
        if len(pts) > 1:
            seams.append(tube("CH47_Frame_Cargo%d" % side, pts, 0.010, 6, m["dark"]))
    return glass + out + [L.join("CH47_Frame", seams)]


# --- cockpit -----------------------------------------------------------------------------------------
PIT_FLOOR = 1.30
PILOT_SEATS = [(1.72, 1.85, 0.55), (1.72, 1.85, -0.55)]   # right seat = pilot in command
EYE = (1.43, 2.62)          # the sheet's pilot's eye (line of sight 20 deg down over the nose)



# ==== reused: seats, crew, text, slab ====
def _seat(name, at, m, facing=(-1, 0), back_h=0.75, armour=True):
    """Seat at (x, pan y, s). facing (dx, ds): the way the sitter looks, in the drawing frame."""
    x, y, s = at
    fx, fs = facing
    back = (x - fx * 0.26, s - fs * 0.26)
    yaw = math.atan2(fs, -fx) if (fx, fs) != (-1, 0) else 0.0
    parts = []
    pan = fbox(name + "_Pan", x - fx * 0.02, y - 0.04, s - fs * 0.02, (0.48, 0.46, 0.09), m["seat"], bevel=0.02)
    bk = fbox(name + "_Back", back[0], y + back_h / 2, back[1], (0.50, 0.08, back_h), m["seat"], bevel=0.02)
    for ob in (pan, bk):
        if fs:  # side-facing
            ob.rotation_euler = (L.PITCH, 0, math.copysign(math.pi / 2, -fs))
    parts += [pan, bk]
    if armour:
        wing = fbox(name + "_Armour", back[0] - fx * 0.05, y + back_h / 2 + 0.05, back[1] - fs * 0.05, (0.60, 0.05, back_h + 0.15), m["interior"])
        if fs:
            wing.rotation_euler = (L.PITCH, 0, math.copysign(math.pi / 2, -fs))
        parts.append(wing)
    base = fbox(name + "_Base", x, (y + PIT_FLOOR) / 2, s, (0.32, 0.32, max(y - PIT_FLOOR - 0.06, 0.05)), m["panel"])
    parts.append(base)
    return parts


def _crew(name, seat, m, facing=1, hands=((-0.42, 0.10), (-0.30, -0.05)), helmet="helmet", floor=PIT_FLOOR):
    """A seated crewman facing the nose (facing=1) or, with facing=('s', side), outboard."""
    x, y, s = seat
    out = isinstance(facing, tuple)

    def P(fwd, up, lat):
        # fwd: towards where he looks; lat: to his right
        if not out:
            return D(x - fwd, y + up, s + lat)
        side = facing[1]
        return D(x - lat * side, y + up, s + fwd * side)
    parts = []
    for k in (1, -1):
        hip = (0.0, 0.10, k * 0.11)
        knee = (0.45, 0.12, k * 0.12)
        foot = (0.55, floor - y + 0.07, k * 0.13)
        parts.append(tube(name + "_Thigh%d" % k, [P(*hip), P(*knee)], 0.075, 10, m["flight_suit"]))
        parts.append(tube(name + "_Shin%d" % k, [P(*knee), P(*foot)], 0.058, 10, m["flight_suit"]))
        parts.append(tube(name + "_Boot%d" % k, [P(foot[0] - 0.05, foot[1], foot[2]), P(foot[0] + 0.16, foot[1] - 0.02, foot[2])], 0.055, 8, m["dark"]))
    parts.append(tube(name + "_Torso", [P(0.0, 0.12, 0), P(-0.06, 0.55, 0)], 0.17, 12, m["flight_suit"], radii=[0.16, 0.19]))
    parts.append(tube(name + "_Vest", [P(0.04, 0.22, 0), P(-0.02, 0.50, 0)], 0.2, 12, m["canvas"], radii=[0.19, 0.21]))
    parts.append(tube(name + "_Shoulders", [P(-0.06, 0.56, -0.2), P(-0.06, 0.56, 0.2)], 0.09, 10, m["flight_suit"]))
    parts.append(tube(name + "_Neck", [P(-0.06, 0.58, 0), P(-0.04, 0.70, 0)], 0.05, 8, m["skin_face"]))
    head = P(-0.03, 0.80, 0)
    parts.append(sphere(name + "_Head", head, 0.10, 14, 8, m["skin_face"]))
    parts.append(sphere(name + "_Helmet", P(-0.05, 0.83, 0), 0.128, 16, 8, m[helmet], scale=(1.0, 1.0, 0.95)))
    parts.append(tube(name + "_Visor", [P(0.07, 0.82, -0.08), P(0.08, 0.82, 0.08)], 0.035, 8, m["dark"]))
    for k, (hf, hu) in zip((1, -1), hands):
        sh = (-0.06, 0.54, k * 0.21)
        hand = (-hf, hu, k * 0.18)
        elbow = ((sh[0] + hand[0]) / 2 - 0.05, (sh[1] + hand[1]) / 2 - 0.12, k * 0.25)
        parts.append(tube(name + "_Arm%d" % k, [P(*sh), P(*elbow)], 0.05, 8, m["flight_suit"]))
        parts.append(tube(name + "_Fore%d" % k, [P(*elbow), P(*hand)], 0.042, 8, m["flight_suit"]))
        parts.append(sphere(name + "_Hand%d" % k, P(*hand), 0.045, 8, 6, m["dark"]))
    return L.join(name, parts)


def _text(name, body, size, at, side, mat, up=0.0):
    cu = bpy.data.curves.new(name, 'FONT')
    cu.body = body
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.extrude = 0.002
    ob = bpy.data.objects.new(name, cu)
    L.link(ob, COL)
    # text lies in its local XY: x along the fuselage (reads nose-to-tail on the right side,
    # tail-to-nose on the left), y up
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


def _slab(name, quad, n, t, mat):
    """A thin plate: quad (4 model points) pushed t along n."""
    vs = list(quad) + [q + n * t for q in quad]
    fs = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return _mesh(name, vs, fs, mat, smooth=False)




def pilot_eye(side=1):
    return D(EYE[0], EYE[1], side * 0.55)


def build_cockpit(m):
    L.clear(["CH47_Pit", "CH47_Pilot_", "CH47_Cyclic", "CH47_Collective"])
    parts = []
    xs = [0.55 + 0.1 * i for i in range(19)]
    edge = [(x, hull_loft.half_width(x, PIT_FLOOR) - 0.04) for x in xs]
    verts = [D(x, PIT_FLOOR, w) for x, w in edge] + [D(x, PIT_FLOOR, -w) for x, w in reversed(edge)]
    parts.append(_mesh("CH47_Pit_Floor", verts, [tuple(range(len(verts)))], m["floor"], smooth=False))
    # instrument panel with its glareshield, a centre pedestal, overhead console
    tilt = math.radians(14)
    up = L.D_dir(math.sin(tilt), math.cos(tilt)).normalized()
    face_n = L.D_dir(math.cos(tilt), -math.sin(tilt)).normalized()
    pc = D(1.00, 2.08, 0)
    parts.append(box("CH47_Pit_Panel", pc - face_n * 0.05, (1.80, 0.10, 0.48), m["panel"], rot=(L.PITCH + tilt, 0, 0), bevel=0.01))
    parts.append(box("CH47_Pit_Glareshield", pc + up * 0.26 - face_n * 0.12, (1.82, 0.30, 0.04), m["panel"], rot=(L.PITCH, 0, 0), bevel=0.01))
    for k, sx in enumerate((0.75, 0.38, -0.38, -0.75)):
        c = pc + Vector((sx, 0, 0)) + up * 0.03 + face_n * 0.003
        parts.append(box("CH47_Pit_Screen%d" % k, c, (0.22, 0.01, 0.20), m["screen"], rot=(L.PITCH + tilt, 0, 0)))
        parts.append(box("CH47_Pit_Bezel%d" % k, c - face_n * 0.01, (0.28, 0.02, 0.26), m["dark"], rot=(L.PITCH + tilt, 0, 0)))
    for j in range(3):          # round standby gauges in the middle
        c = pc + Vector((-0.12 + 0.12 * j, 0, 0)) - up * 0.05 + face_n * 0.003
        parts.append(cyl("CH47_Pit_Gauge%d" % j, c - face_n * 0.01, c + face_n * 0.01, 0.045, segs=16, mat=m["dark"]))
    parts.append(fbox("CH47_Pit_Pedestal", 1.40, 1.55, 0, (0.34, 0.80, 0.50), m["panel"], bevel=0.01, tilt=-0.25))
    parts.append(fbox("CH47_Pit_Overhead", 1.75, 3.05, 0, (0.50, 0.80, 0.14), m["panel"], bevel=0.02))
    # bulkhead behind the seats, with a walkway to the cabin
    ring = hull_loft.ring(2.30, 28)
    for side in (1, -1):
        verts = [D(2.30, y, sd * 0.985) for (y, sd) in ring if sd * side > 0.40 and y > PIT_FLOOR - 0.02]
        if len(verts) > 2:
            verts.append(D(2.30, PIT_FLOOR, side * 0.40))
            parts.append(_mesh("CH47_Pit_Bulkhead%d" % side, verts, [tuple(range(len(verts)))], m["interior"], smooth=False))
    for k, seat in enumerate(PILOT_SEATS):
        parts += _seat("CH47_Pit_Seat%d" % k, seat, m)
    cockpit = L.join("CH47_Pit", parts)
    ctrls = []
    for k, (x, y, sd) in enumerate(PILOT_SEATS):
        cyc = tube("CH47_Cyclic_%d" % k, [D(x - 0.45, PIT_FLOOR, sd), D(x - 0.47, PIT_FLOOR + 0.62, sd)], 0.016, 8, m["dark"])
        L.set_origin(cyc, D(x - 0.45, PIT_FLOOR, sd))
        col = tube("CH47_Collective_%d" % k, [D(x + 0.05, y - 0.05, sd - 0.30 * (1 if sd > 0 else -1)), D(x - 0.40, y + 0.08, sd - 0.30 * (1 if sd > 0 else -1))], 0.02, 8, m["dark"])
        L.set_origin(col, D(x + 0.05, y - 0.05, sd - 0.30 * (1 if sd > 0 else -1)))
        ctrls += [cyc, col]
    for ob in ctrls:
        L.parent_keep(ob, cockpit)
    pilots = [_crew("CH47_Pilot_R", PILOT_SEATS[0], m, hands=((-0.46, 0.40), (-0.05, 0.12))),
              _crew("CH47_Pilot_L", PILOT_SEATS[1], m, hands=((-0.05, 0.12), (-0.46, 0.40)))]
    return [cockpit] + pilots


# --- cargo bay: floor, insulation lining, red troop seats along both walls, gunner mounts -------------
CABIN_FLOOR = 1.15
CABIN_X = (2.30, 12.15)
TROOP_X = [3.75 + 0.52 * i for i in range(14)]       # seat centres along each wall
GUN_MOUNTS = {"R": (2.86, 2.20, 1.18), "L": (2.875, 2.30, -1.26)}


def build_cabin(m):
    L.clear(["CH47_Cabin", "GunnerMount_"])
    parts = []
    x0, x1 = CABIN_X
    xs = [x0 + (x1 - x0) * i / 20 for i in range(21)]
    edge = [(x, hull_loft.half_width(x, CABIN_FLOOR) - 0.04) for x in xs]
    verts = [D(x, CABIN_FLOOR, w) for x, w in edge] + [D(x, CABIN_FLOOR, -w) for x, w in reversed(edge)]
    parts.append(_mesh("CH47_Cabin_Floor", verts, [tuple(range(len(verts)))], m["floor"], smooth=False))
    for k in range(7):           # roller and tie-down rails
        parts.append(fbox("CH47_Cabin_Rail%d" % k, (x0 + x1) / 2, CABIN_FLOOR + 0.008, -0.9 + 0.3 * k, (0.05, x1 - x0, 0.016), m["metal"]))
    # quilted insulation panels on the walls between the frames, frames every 0.52 m
    for side in (1, -1):
        for i, x in enumerate(TROOP_X):
            ring = [(y, sd) for (y, sd) in hull_loft.ring(x - 0.26, 24) if sd * side > 0.3 and CABIN_FLOOR < y < 3.2]
            ring.sort()
            pts = [D(x - 0.26, y, sd - side * 0.07) for (y, sd) in ring]
            if len(pts) > 1:
                parts.append(tube("CH47_Cabin_Frame%d%d" % (side, i), pts, 0.03, 6, m["interior"]))
        # troop seats: red webbing on a tube frame, backs against the wall, facing in
        for i, x in enumerate(TROOP_X):
            if 3.2 < x < 3.35:
                continue
            hw = hull_loft.half_width(x, 1.6) - 0.08
            sy = CABIN_FLOOR + 0.42
            parts.append(fbox("CH47_Cabin_Pan%d%d" % (side, i), x, sy, side * (hw - 0.22), (0.42, 0.46, 0.03), m["web"]))
            parts.append(fbox("CH47_Cabin_Back%d%d" % (side, i), x, sy + 0.38, side * (hw - 0.01), (0.04, 0.46, 0.60), m["web"]))
            parts.append(tube("CH47_Cabin_Leg%d%d" % (side, i), [D(x - 0.22, sy, side * (hw - 0.42)), D(x - 0.22, CABIN_FLOOR, side * (hw - 0.42))], 0.012, 6, m["tube"]))
        parts.append(tube("CH47_Cabin_SeatRail%d" % side, [D(TROOP_X[0] - 0.24, CABIN_FLOOR + 0.42, side * (hull_loft.half_width(5, 1.6) - 0.52)),
                                                         D(TROOP_X[-1] + 0.24, CABIN_FLOOR + 0.42, side * (hull_loft.half_width(5, 1.6) - 0.52))], 0.015, 8, m["tube"]))
    # ceiling: the overhead drive-shaft cover runs the whole length
    parts.append(fbox("CH47_Cabin_ShaftCover", (x0 + x1) / 2, 3.20, 0, (0.55, x1 - x0, 0.12), m["interior"], bevel=0.02))
    # rescue hatch in the floor (centre) and the cargo hook well
    parts.append(fbox("CH47_Cabin_Hatch", 7.30, CABIN_FLOOR + 0.006, 0, (0.75, 0.75, 0.012), m["dark"]))
    cabin = L.join("CH47_Cabin_Interior", parts)
    out = [cabin]
    for sfx, (x, y, s) in GUN_MOUNTS.items():
        out.append(L.empty("GunnerMount_" + sfx, D(x, y, s), col=COL, size=0.15))
    return out


# --- small details: pitots, antennas, lights, steps, IR jammer, flare dispensers ---------------------
def build_details(m):
    L.clear(["CH47_Detail", "CH47_Light"])
    parts = []
    for side in (1, -1):
        parts.append(cyl("CH47_Detail_Pitot%d" % side, D(-0.55, 2.04, side * 0.47), D(0.05, 2.04, side * 0.47), 0.018, segs=8, mat=m["metal"]))
        parts.append(cyl("CH47_Detail_PitotB%d" % side, D(-0.05, 2.04, side * 0.47), D(0.10, 2.04, side * 0.47), 0.04, segs=8, mat=m["metal"]))
        # flare dispensers on the aft pylon sides, IR jammer domes on the pods
        parts.append(fbox("CH47_Detail_Flares%d" % side, 14.55, 3.55, side * 0.62, (0.06, 0.40, 0.25), m["dark"]))
        parts.append(sphere("CH47_Detail_Jammer%d" % side, D(11.55, 2.12, side * 1.62), 0.12, 12, 6, m["dark"]))
        # pod steps and the fuel filler
        for k, x in enumerate((4.4, 4.7)):
            parts.append(fbox("CH47_Detail_Step%d%d" % (side, k), x, 1.85 - 0.25 * k, side * 1.70, (0.06, 0.22, 0.05), m["metal"]))
    for k, (x, y) in enumerate(((4.2, 0.90), (8.0, 0.89), (11.0, 0.89))):     # cargo hooks under the belly
        parts.append(fbox("CH47_Detail_Hook%d" % k, x, y - 0.04, 0, (0.10, 0.25, 0.08), m["steel"]))
    parts.append(fbox("CH47_Detail_Antenna", 7.0, 3.62, 0, (0.03, 0.25, 0.18), m["dark"], tilt=-0.3))
    parts.append(fbox("CH47_Detail_Antenna2", 4.3, 0.84, 0, (0.03, 0.30, 0.12), m["dark"], tilt=0.3))
    lights = [
        sphere("CH47_Light_Red", D(5.0, 2.06, -1.75), 0.05, 10, 6, m["light_red"]),
        sphere("CH47_Light_Green", D(5.0, 2.06, 1.75), 0.05, 10, 6, m["light_green"]),
        sphere("CH47_Light_Tail", D(15.40, 3.15, 0), 0.05, 10, 6, m["light_white"]),
        sphere("CH47_Light_Beacon", D(14.0, 5.67, 0), 0.08, 12, 6, m["light_red"]),
    ]
    return [L.join("CH47_Detail", parts)] + lights


def build_markings(m):
    L.clear(["CH47_Mark"])
    parts = []
    for side in (1, -1):
        for x, y, txt, size in ((13.6, 4.75, "U.S. ARMY", 0.34), (13.6, 4.30, "90-00218", 0.22)):
            if x > 12:
                hw = 0.605
            else:
                hw = hull_loft.half_width(x, y) + 0.004
            parts.append(_text("CH47_Mark_%s%d" % (txt, side), txt, size, D(x, y, side * hw), side, m["stencil"]))
    return [L.join("CH47_Mark", parts)]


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
    # forward rotor anticlockwise, aft clockwise (seen from above); one turn per clip, both in the
    # same clip so the game spins them together
    _clip(bpy.data.objects["CH47_RotorF_Spin"], "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    # the rotors mesh: both blades cross the overlap moving to starboard, so the aft rotor runs
    # 60 deg (half a blade gap) out of step and the two never sweep the overlap together
    _clip(bpy.data.objects["CH47_RotorA_Spin"], "Rotor_Spin", [(1, AFT_PHASE), (61, AFT_PHASE - 2 * math.pi)], index=2)
    up = bpy.data.objects["CH47_CrewDoorUp"]
    _clip(up, "CabinDoor_R_Open", [(1, 0.0), (61, math.radians(80))], index=1, interp='BEZIER')
    low = bpy.data.objects["CH47_CrewDoorLow"]
    _clip(low, "CabinDoor_R_Open", [(1, 0.0), (61, math.radians(95))], index=1, interp='BEZIER')
    gw = bpy.data.objects["CH47_GunWindow"]
    _clip(gw, "CabinDoor_L_Open", [(1, 0.0), (61, math.radians(-85))], index=1, interp='BEZIER')
    ramp = bpy.data.objects["CH47_Ramp"]
    _clip(ramp, "Ramp_Open", [(1, 0.0), (61, math.radians(RAMP_OPEN_DEG))], index=0, interp='BEZIER')
    cd = bpy.data.objects["CH47_CargoDoor"]
    _clip(cd, "Ramp_Open", [(1, 0.0), (61, math.radians(75))], index=0, interp='BEZIER')
    for k in (0, 1):
        cyc = bpy.data.objects["CH47_Cyclic_%d" % k]
        _clip(cyc, "Cyclic_Pitch", [(1, -0.18), (61, 0.18)], index=0)
        _clip(cyc, "Cyclic_Roll", [(1, -0.18), (61, 0.18)], index=1)
        col = bpy.data.objects["CH47_Collective_%d" % k]
        _clip(col, "Collective", [(1, 0.0), (61, 0.30)], index=0)
    sc.frame_set(1)


# --- previews -------------------------------------------------------------------------------------
VIEWS = {
    "side_left": ((-40, 0.0, 3.0), (0, 0.0, 3.0), 19.0),
    "side_right": ((40, 0.0, 3.0), (0, 0.0, 3.0), 19.0),
    "front34": ((-11.0, 16.0, 5.0), (0, 1.5, 2.5), 0),
    "rear34": ((11.0, -17.0, 6.0), (0, -2.0, 2.6), 0),
    "top": ((0, 0, 40), (0, 0, 0), 21.0),
    "front": ((0, 40, 3.0), (0, 0, 3.0), 8.0),
    "front_low": ((0.0, 18.0, 2.4), (0, 0, 2.6), -38),
    "nose_left": ((-6.0, 10.5, 3.0), (0, 5.0, 2.3), 0),
    "cockpit": ("D", (3.2, 2.70, 0.0), (0.8, 2.05, 0.0), -16),
    "cabin_in": ("D", (2.8, 2.60, 0.0), (12.0, 1.8, 0.0), -16),
    "rear": ((0.0, -24.0, 6.0), (0, -8.0, 4.0), 0),
    "rear_close": ((0.0, -15.0, 5.5), (0, -9.0, 4.2), 0),
    "ramp_in": ("D", (17.5, 2.6, 0.0), (8.0, 1.7, 0.0), -24),
}


def preview(path, view, engine="BLENDER_WORKBENCH", res=(1600, 900), hide=("REF_", "CH47_Flash")):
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
        cam.data.ortho_scale = max(w, h) / FRONT_PPM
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
ROOT = "CH47"
STEPS = ["hull", "pods", "pylons", "engines", "gear", "rotors", "glazing_and_doors", "cockpit", "cabin", "details", "markings", "clips"]


def build_all(refs=True, steps=None):
    for name in ("Cube",):          # bpy's factory scene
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

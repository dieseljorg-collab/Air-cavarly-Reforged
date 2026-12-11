"""Mi-24A Hind build steps. exec() this file inside Blender after mi24_lib.py (see build_all.py),
then call the step functions. Each step deletes and rebuilds only its own objects."""
import math
import os
import bpy
from mathutils import Vector, Matrix

L = mi24_lib  # noqa: F821  (set by build_all.py)
D = L.D

REF_DIR = os.environ.get("MI24_REF_DIR", r"C:\Users\diesel\Documents\AirCavalryReforged\mi24a_ref")
PPM = 159.0


# --- reference planes ----------------------------------------------------------------------------

def _ref_empty(name, path, center, x_axis, y_axis, width_m):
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


def build_refs():
    # side: gear-up view crop (0,150)-(3300,1200); x=(px-280)/159, y=(800-py)/159
    w, h = 3300 / PPM, 1050 / PPM
    cx, cy = (1650 - 280) / PPM, (800 - 675) / PPM
    _ref_empty("REF_Side", os.path.join(REF_DIR, "ref_side.png"), D(cx, cy, 3.0),
               L.D_dir(1, 0), L.D_dir(0, 1), w)
    # belly: crop (0,3800)-(3300,4560); x=(px-140)/159-0.9, s=(py-4141)/159
    cx, cs = (1650 - 140) / PPM - 0.9, (4180 - 4141) / PPM
    _ref_empty("REF_Bottom", os.path.join(REF_DIR, "ref_belly.png"), D(cx, -1.6, cs),
               L.D_dir(1, 0), Vector((-1, 0, 0)), 3300 / PPM)
    # front (ground frame): crop (1650,2750)-(3050,3900); X=-(px-2318)/159, Z=(3760-py)/159
    cx, cz = -(2350 - 2318) / PPM, (3760 - 3325) / PPM
    _ref_empty("REF_Front", os.path.join(REF_DIR, "ref_front.png"), Vector((cx, 12.0, cz)),
               Vector((-1, 0, 0)), Vector((0, 0, 1)), 1400 / PPM)
    col = bpy.data.collections.get("Reference")
    if col:
        col.hide_render = True


# --- hull ----------------------------------------------------------------------------------------
# (x, y_bottom, y_widest, y_top, half_width, n_top, n_bottom), drawing frame.
# Every station follows the AiV sheet's side and belly views. x -0.1..4: the Mi-24A greenhouse,
# kept inside the drawing's nose envelope (top line rises smoothly over both seats instead of the
# V's two stepped bubbles). Aft of x 4: sections V..I.
HULL = [
    (-0.10, -0.58, -0.47, -0.36, 0.10, 2.2, 2.2),
    (-0.04, -0.68, -0.44, -0.22, 0.30, 2.4, 2.3),
    (0.05, -0.75, -0.40, -0.10, 0.42, 2.7, 2.4),
    (0.20, -0.81, -0.34, 0.06, 0.52, 3.0, 2.6),
    (0.40, -0.85, -0.28, 0.20, 0.61, 3.4, 2.8),
    (0.65, -0.88, -0.22, 0.33, 0.69, 3.8, 3.0),
    (0.95, -0.89, -0.18, 0.45, 0.75, 4.2, 3.1),
    (1.50, -0.90, -0.15, 0.64, 0.80, 4.5, 3.3),
    (2.20, -0.90, -0.12, 0.90, 0.85, 4.6, 3.4),
    (2.80, -0.90, -0.08, 1.00, 0.87, 4.6, 3.5),
    (3.50, -0.90, -0.02, 1.00, 0.88, 4.5, 3.6),
    (4.40, -0.90, 0.05, 1.02, 0.88, 4.5, 3.6),
    (6.60, -0.88, 0.10, 1.05, 0.88, 4.5, 3.6),
    (7.40, -0.86, 0.15, 1.05, 0.86, 4.2, 3.4),
    (8.20, -0.62, 0.32, 1.25, 0.72, 3.4, 2.8),
    (9.00, -0.35, 0.50, 1.50, 0.58, 2.8, 2.5),
    (9.90, 0.00, 0.82, 1.64, 0.47, 2.3, 2.2),
    (12.20, 0.42, 1.03, 1.62, 0.37, 2.2, 2.1),
    (14.60, 0.80, 1.22, 1.60, 0.27, 2.1, 2.0),
    (15.40, 0.95, 1.30, 1.62, 0.23, 2.1, 2.0),
]
hull_loft = L.Loft(HULL)


def hull_xs():
    xs = [-0.10, -0.088, -0.07, -0.045, -0.015, 0.02, 0.06, 0.11, 0.17, 0.24, 0.31, 0.39]
    x = 0.48
    while x < 4.6:
        xs.append(round(x, 3))
        x += 0.09
    while x < 9.6:
        xs.append(round(x, 3))
        x += 0.2
    while x < 15.4:
        xs.append(round(x, 3))
        x += 0.35
    xs.append(15.4)
    return xs


def build_hull(mats):
    L.clear(["Mi24_Hull"])
    ob = L.loft_mesh("Mi24_Hull", hull_loft, hull_xs(), 24, mat=mats["skin"])
    return ob


# --- materials -----------------------------------------------------------------------------------

def mats():
    return {
        "skin": L.material("Mi24_Skin", (0.42, 0.44, 0.30), 0.7),
        "belly": L.material("Mi24_Belly", (0.55, 0.68, 0.78), 0.6),
        "glass": L.material("Mi24_Glass", (0.55, 0.65, 0.70), 0.05, alpha=0.22),
        "frame": L.material("Mi24_Frame", (0.36, 0.38, 0.27), 0.6),
        "dark": L.material("Mi24_Dark", (0.06, 0.06, 0.06), 0.8),
        "metal": L.material("Mi24_Metal", (0.45, 0.45, 0.45), 0.4, 0.8),
        "tyre": L.material("Mi24_Tyre", (0.03, 0.03, 0.03), 0.9),
        "interior": L.material("Mi24_Interior", (0.30, 0.42, 0.42), 0.8),
        "blade": L.material("Mi24_Blade", (0.12, 0.13, 0.12), 0.6),
        "red": L.material("Mi24_Red", (0.6, 0.05, 0.03), 0.5),
        "missile": L.material("Mi24_Missile", (0.33, 0.36, 0.26), 0.6),
        "pod": L.material("Mi24_Pod", (0.40, 0.42, 0.38), 0.5, 0.3),
        "seat": L.material("Mi24_Seat", (0.10, 0.10, 0.09), 0.8),
        "flight_suit": L.material("Mi24_FlightSuit", (0.32, 0.30, 0.22), 0.9),
        "helmet": L.material("Mi24_Helmet", (0.75, 0.75, 0.72), 0.5),
        "skin_face": L.material("Mi24_Face", (0.72, 0.55, 0.45), 0.7),
        "panel": L.material("Mi24_Panel", (0.08, 0.09, 0.09), 0.7),
        "flash": L.material("Mi24_Flash", (1.0, 0.75, 0.3), 0.5, emission=(1.0, 0.6, 0.2)),
        "light_red": L.material("Mi24_NavRed", (0.8, 0.05, 0.05), 0.3, emission=(1.0, 0.0, 0.0)),
        "light_green": L.material("Mi24_NavGreen", (0.05, 0.8, 0.1), 0.3, emission=(0.0, 1.0, 0.0)),
    }


# --- engines and gearbox deck ---------------------------------------------------------------------
DECK = [
    (3.90, 0.90, 1.10, 1.30, 0.30, 2.5, 2.5),
    (4.30, 0.90, 1.30, 2.00, 0.64, 2.6, 3.0),
    (4.80, 0.90, 1.35, 2.15, 0.74, 2.7, 3.0),
    (6.00, 0.90, 1.35, 2.20, 0.76, 2.7, 3.0),
    (7.40, 0.90, 1.35, 2.18, 0.74, 2.6, 3.0),
    (8.30, 1.00, 1.40, 2.05, 0.56, 2.8, 2.6),
    (9.20, 1.10, 1.45, 1.83, 0.40, 2.4, 2.4),
    (9.90, 1.20, 1.45, 1.66, 0.30, 2.2, 2.2),
]
deck_loft = L.Loft(DECK)
INTAKE = dict(x=3.62, y=1.36, s=0.34, r=0.31)   # front view: intakes almost touch
NACELLE = [
    (3.62, 1.05, 1.36, 1.67, 0.31, 2.0, 2.0),
    (4.00, 1.00, 1.38, 1.78, 0.36, 2.1, 2.1),
    (4.60, 0.98, 1.41, 1.91, 0.38, 2.3, 2.2),
    (7.30, 0.98, 1.41, 1.91, 0.38, 2.3, 2.2),
    (7.70, 1.08, 1.44, 1.82, 0.30, 2.1, 2.1),
]
nacelle_loft = L.Loft(NACELLE)


def build_deck(mats):
    L.clear(["Mi24_Deck", "Mi24_Nacelle", "Mi24_Intake", "Mi24_Exhaust", "Mi24_FanHump"])
    xs = [3.90 + i * 0.1 for i in range(61)]
    deck = L.loft_mesh("Mi24_Deck", deck_loft, xs, 16, mat=mats["skin"])
    parts = [deck]
    nx = [3.62, 3.64, 3.68, 3.75, 3.85, 4.0, 4.2, 4.4, 4.6, 5.2, 6.0, 6.8, 7.3, 7.5, 7.7]
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        nac = L.loft_mesh("Mi24_Nacelle_" + sfx, nacelle_loft, nx, 14, cap_front=False,
                          s_offset=side * INTAKE["s"], mat=mats["skin"])
        parts.append(nac)
        # intake: dark duct with the engine's bullet nose a little way in
        c0 = D(INTAKE["x"] + 0.01, INTAKE["y"], side * INTAKE["s"])
        c1 = D(INTAKE["x"] + 0.45, INTAKE["y"], side * INTAKE["s"])
        duct = L.cylinder("Mi24_Intake_" + sfx, c0, c1, INTAKE["r"] - 0.012, segs=20, mat=mats["dark"])
        lip = L.tube("Mi24_IntakeLip_" + sfx, [D(INTAKE["x"] + 0.005 * k, INTAKE["y"], side * INTAKE["s"]) for k in range(2)],
                     INTAKE["r"] - 0.005, 24, mats["metal"], cap=False)
        cone = L.cylinder("Mi24_IntakeCone_" + sfx, D(INTAKE["x"] + 0.12, INTAKE["y"], side * INTAKE["s"]),
                          D(INTAKE["x"] + 0.40, INTAKE["y"], side * INTAKE["s"]), 0.03, 0.13, segs=16, mat=mats["metal"])
        # exhaust: short pipe turned out and down from the nacelle's tail (no IR screens on the A)
        p = [D(7.45, 1.48, side * 0.50), D(7.75, 1.45, side * 0.64), D(8.05, 1.38, side * 0.80)]
        ex = L.tube("Mi24_Exhaust_" + sfx, p, 0.20, 18, mats["skin"], cap=False, radii=[0.19, 0.2, 0.21])
        ex_in = L.tube("Mi24_ExhaustIn_" + sfx, [p[1], p[2]], 0.18, 18, mats["dark"], cap=True)
        parts += [duct, lip, cone, ex, ex_in]
    # main gearbox oil-cooler fan intake: the domed hump behind the rotor
    hump = L.uv_sphere("Mi24_FanHump", D(8.55, 1.98), 0.32, 20, 10, mats["skin"], scale=(0.85, 1.25, 0.55))
    grille = L.cylinder("Mi24_FanGrille", D(8.25, 2.05), D(8.18, 2.07), 0.22, segs=20, mat=mats["dark"])
    parts += [hump, grille]
    return parts


# --- tail: fin, stabiliser, skid --------------------------------------------------------------------

TAIL_ROTOR = dict(x=16.97, y=2.93, s=0.42, r=1.95)      # starboard on the early Mi-24A


def build_tail(mats):
    L.clear(["Mi24_Fin", "Mi24_Stab", "Mi24_TailSkid", "Mi24_TailGearbox"])
    lat = Vector((1, 0, 0))
    le0, te0 = D(15.15, 1.40), D(16.45, 0.98)
    le1, te1 = D(17.25, 3.62), D(18.05, 3.45)
    fin = L.wing_mesh("Mi24_Fin", [
        (le0, te0 - le0, lat, (te0 - le0).length, 0.15),
        (le1, te1 - le1, lat, (te1 - le1).length, 0.15)], mats["skin"])
    tg = L.uv_sphere("Mi24_TailGearbox", D(TAIL_ROTOR["x"] + 0.05, TAIL_ROTOR["y"], 0.10), 0.22, 16, 8,
                     mats["skin"], scale=(1.1, 1.5, 1.0))
    sec = []
    for s in (-1.72, 0.0, 1.72):          # belly view: root chord 0.78, tip 0.53, LE swept a little
        le = D(14.82 + abs(s) * 0.047, 1.22, s)
        chord = 0.78 - abs(s) * 0.145
        sec.append((le, L.D_dir(1, 0), Vector((0, 0, 1)), chord, 0.12))
    stab = L.wing_mesh("Mi24_Stab", sec, mats["skin"])
    skid = L.tube("Mi24_TailSkid", [D(15.15, 0.98), D(15.65, 0.55), D(16.0, 0.20), D(16.2, 0.14)], 0.045, 10,
                  mats["metal"], radii=[0.06, 0.05, 0.045, 0.04])
    return [fin, tg, stab, skid]


# --- greenhouse glazing ---------------------------------------------------------------------------

def rounded(points, r, n=4):
    """Round the corners of a closed 2D polygon by radius r (n points per corner)."""
    out = []
    m = len(points)
    for i in range(m):
        p0, p1, p2 = Vector(points[i - 1]), Vector(points[i]), Vector(points[(i + 1) % m])
        a, b = (p0 - p1), (p2 - p1)
        la, lb = a.length, b.length
        rr = min(r, la * 0.45, lb * 0.45)
        a.normalize(), b.normalize()
        q0, q1 = p1 + a * rr, p1 + b * rr
        for k in range(n + 1):
            t = k / n
            # quadratic bezier through the corner
            out.append((q0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + q1 * t * t).to_tuple())
    return out


def _side_top(x, k=0.80):
    yb, yc, yt, W, nt, nb = hull_loft.sec(x)
    return yc + k * (yt - yc)


SILL = -0.12
SILL_FRONT = -0.30


def side_panes():
    """Side window outlines in the side view (x, y), same both sides except the left door."""
    p1 = [(0.30, SILL_FRONT)] + [(x, _side_top(x) - 0.02) for x in (0.50, 0.8, 1.05, 1.28)] + [(1.28, SILL)]
    p1[1] = (0.50, _side_top(0.50) - 0.04)
    p2 = [(1.40, SILL), (1.40, _side_top(1.40) - 0.02), (2.15, _side_top(2.15) - 0.02),
          (2.88, _side_top(2.88) - 0.02), (2.88, SILL)]
    p3 = [(3.05, 0.02), (3.05, 0.86), (3.85, 0.86), (3.85, 0.02)]
    return {"P1": rounded(p1, 0.06), "P2": rounded(p2, 0.07), "P3": rounded(p3, 0.13, 5)}


def roof_panes():
    """Roof glazing in the top view (x, s): two panes either side of a centre frame."""
    out = {}
    xs = [0.30, 0.55, 0.85, 1.2, 1.6, 2.0, 2.4]
    for side in (1, -1):
        edge = []
        for x in xs:
            yb, yc, yt, W, nt, nb = hull_loft.sec(x)
            w = hull_loft.half_width(x, yc + 0.88 * (yt - yc)) - 0.05
            edge.append((x, side * w))
        poly = [(0.30, side * 0.05)] + edge + [(2.4, side * 0.05)]
        out["Roof_" + ("R" if side > 0 else "L")] = rounded(poly, 0.05)
    return out


def front_panes():
    """Windscreen in the front view (s, y): a centre pane and two corner panes."""
    return {
        "Front_C": rounded([(-0.22, -0.22), (-0.20, 0.14), (0.20, 0.14), (0.22, -0.22)], 0.05),
        "Front_R": rounded([(0.29, -0.24), (0.27, 0.12), (0.46, 0.08), (0.52, -0.24)], 0.05),
        "Front_L": rounded([(-0.52, -0.24), (-0.46, 0.08), (-0.27, 0.12), (-0.29, -0.24)], 0.05),
    }


def pane_cutters():
    """(name, prism object) for every pane, as cutters through the hull shell."""
    cutters = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        for key, poly in side_panes().items():
            pts = [D(x, y, side * 0.35) for (x, y) in poly]
            cutters.append(("%s_%s" % (key, sfx), L.prism("CUT_%s_%s" % (key, sfx), pts, D(0, 0, side * 0.35), D(0, 0, side * 1.4))))
    for key, poly in roof_panes().items():
        pts = [D(x, 0.0, s) for (x, s) in poly]
        cutters.append((key, L.prism("CUT_" + key, pts, D(0, 0.0, 0), D(0, 2.0, 0))))
    for key, poly in front_panes().items():
        pts = [D(0.5, y, s) for (s, y) in poly]
        cutters.append((key, L.prism("CUT_" + key, pts, D(0.5, 0, 0), D(-0.6, 0, 0))))
    return cutters


def build_glazing(mats, hull=None):
    """Shell the hull (inside faces get the interior colour), cut every pane out of it and fill
    each hole with a glass patch that follows the hull surface."""
    from mathutils.bvhtree import BVHTree
    L.clear(["Mi24_Glass", "CUT_", "Mi24_HullSolid"])
    hull = hull or bpy.data.objects["Mi24_Hull"]
    # a closed copy to intersect the glass from
    solid = hull.copy()
    solid.data = hull.data.copy()
    solid.name = "Mi24_HullSolid"
    L.link(solid)
    bvh = BVHTree.FromObject(solid, bpy.context.evaluated_depsgraph_get())
    if len(hull.data.materials) < 2:
        hull.data.materials.append(mats["interior"])
    sol = hull.modifiers.new("shell", 'SOLIDIFY')
    sol.thickness = 0.03
    sol.offset = -1.0
    sol.material_offset = 1
    sol.use_even_offset = True
    L.apply_mods(hull)
    glass = []
    for key, cut in pane_cutters():
        L.boolean(hull, cut, 'DIFFERENCE')
        g = solid.copy()
        g.data = solid.data.copy()
        g.name = "Mi24_Glass_" + key
        L.link(g)
        L.boolean(g, cut, 'INTERSECT')
        # keep only the faces lying on the hull skin, then sink them a little
        me = g.data
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(me)
        drop = []
        for f in bm.faces:
            c = f.calc_center_median()
            loc, nrm, idx, dist = bvh.find_nearest(c)
            if dist is None or dist > 0.003:
                drop.append(f)
        bmesh.ops.delete(bm, geom=drop, context='FACES')
        for v in bm.verts:
            loc, nrm, idx, dist = bvh.find_nearest(v.co)
            if nrm is not None:
                v.co -= nrm * 0.012
        bm.to_mesh(me)
        bm.free()
        me.materials.clear()
        me.materials.append(mats["glass"])
        glass.append(g)
        bpy.data.objects.remove(cut, do_unlink=True)
    bpy.data.objects.remove(solid, do_unlink=True)
    g = L.join("Mi24_Glass", glass)
    return g


# --- previews -------------------------------------------------------------------------------------
VIEWS = {
    # name: (camera location, look-at, ortho scale or 0 for perspective lens 50)
    "side_left": ((-30, -4.0, 2.4), (0, -4.0, 2.4), 22.0),
    "side_right": ((30, -4.0, 2.4), (0, -4.0, 2.4), 22.0),
    "front34": ((-9.0, 13.0, 4.0), (0, 1.5, 1.8), 0),
    "rear34": ((10.0, -16.0, 5.0), (0, -3.0, 2.2), 0),
    "top": ((0, -4.0, 40), (0, -4.0, 0), 22.0),
    "front": ((0, 30, 2.3), (0, 0, 2.3), 9.0),
    "nose_left": ((-7.0, 8.5, 2.6), (0, 3.6, 1.6), 0),
    "nose_right": ((6.5, 8.5, 2.4), (0, 3.6, 1.6), 0),
    "cockpit_close": ((-3.2, 6.2, 2.9), (0, 3.4, 1.7), 0),
}


def preview(path, view, engine="BLENDER_WORKBENCH", res=(1600, 900), hide=("REF_", "DoorGun_Flash")):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    loc, at, ortho = VIEWS[view]
    cam.location = loc
    d = Vector(at) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO' if ortho else 'PERSP'
    if ortho:
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = 45
    cam.data.clip_end = 200
    sc.camera = cam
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


# --- stub wings, pylons, UB-32 pods, wingtip Falanga launchers ----------------------------------------
WING = dict(x_le=6.55, root_s=0.80, root_y=0.80, root_chord=1.55, tip_s=3.33, tip_chord=1.15,
            tip_x_le=6.78, anhedral=math.radians(12.0), thick=0.15)
PYLONS_S = (1.62, 2.42)
POD = dict(len=1.7, r=0.26, drop=0.62, x_front=6.20)   # front/belly views


def wing_y(s):
    return WING["root_y"] - (abs(s) - WING["root_s"]) * math.tan(WING["anhedral"])


def wing_le_x(s):
    t = (abs(s) - WING["root_s"]) / (WING["tip_s"] - WING["root_s"])
    return WING["x_le"] + t * (WING["tip_x_le"] - WING["x_le"])


def wing_chord(s):
    t = (abs(s) - WING["root_s"]) / (WING["tip_s"] - WING["root_s"])
    return WING["root_chord"] + t * (WING["tip_chord"] - WING["root_chord"])


def pod_center(s):
    return (POD["x_front"] + POD["len"] / 2, wing_y(s) - POD["drop"], s)


def falanga_rails(side):
    """Drawing (x_front, y, s) of the two missiles on one wingtip launcher: upper, lower."""
    s = side * (WING["tip_s"] + 0.16)
    y = wing_y(WING["tip_s"])
    return [(6.30, y - 0.10, s), (6.30, y - 0.55, s + side * 0.05)]


def _falanga(name, front, side, mats):
    """9M17 Falanga: 1.16 m body, cruciform rear wings (0.68 m span), small front canards."""
    x, y, s = front
    parts = [L.tube(name + "_Body", [D(x + 0.0, y, s), D(x + 0.12, y, s), D(x + 1.10, y, s), D(x + 1.16, y, s)], 0.071, 12,
                    mats["missile"], radii=[0.015, 0.071, 0.071, 0.05])]
    for k in range(4):
        a = math.radians(45 + 90 * k)
        dvec = Vector((math.sin(a), 0, math.cos(a)))       # (s, -, y) in the section plane
        root = D(x + 0.72, y + dvec.z * 0.07, s + dvec.x * 0.07)
        tip = D(x + 0.80, y + dvec.z * 0.34, s + dvec.x * 0.34)
        tip_te = D(x + 1.02, y + dvec.z * 0.34, s + dvec.x * 0.34)
        root_te = D(x + 1.08, y + dvec.z * 0.07, s + dvec.x * 0.07)
        parts.append(L.prism(name + "_Fin%d" % k, [root, tip, tip_te, root_te],
                             Vector((0, 0, 0)), D_dir_perp(dvec) * 0.012, mats["missile"]))
        c_root = D(x + 0.18, y + dvec.z * 0.07, s + dvec.x * 0.07)
        c_tip = D(x + 0.24, y + dvec.z * 0.16, s + dvec.x * 0.16)
        c_te = D(x + 0.32, y + dvec.z * 0.07, s + dvec.x * 0.07)
        parts.append(L.prism(name + "_Can%d" % k, [c_root, c_tip, c_te], Vector((0, 0, 0)),
                             D_dir_perp(dvec) * 0.008, mats["missile"]))
    return L.join(name, parts)


def D_dir_perp(dvec):
    """Model direction perpendicular to a fin lying along (s, y) direction dvec."""
    return L.D_dir(0, -dvec.x, dvec.z)


def build_wings(mats):
    L.clear(["Mi24_Wing", "Mi24_Pylon", "Mi24_UB32", "Mi24_Falanga", "Mi24_TipLauncher"])
    out = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        sec = []
        for s in (WING["root_s"] - 0.25, WING["root_s"], WING["tip_s"]):
            ss = max(s, WING["root_s"])
            le = D(wing_le_x(ss), wing_y(ss), side * s)
            up = L.D_dir(0, math.cos(WING["anhedral"]), side * math.sin(WING["anhedral"]))
            sec.append((le, L.D_dir(1, 0), up, wing_chord(ss), WING["thick"]))
        wing = L.wing_mesh("Mi24_Wing_" + sfx, sec, mats["skin"])
        out.append(wing)
        for i, s in enumerate(PYLONS_S):
            cx, cy, _ = pod_center(s)
            wy = wing_y(s)
            py = L.prism("Mi24_Pylon_%s%d" % (sfx, i), [D(6.85, wy - 0.02, side * s - 0.04), D(7.65, wy - 0.02, side * s - 0.04),
                                                          D(7.55, cy + POD["r"] - 0.03, side * s - 0.04), D(6.95, cy + POD["r"] - 0.03, side * s - 0.04)],
                         Vector((0, 0, 0)), Vector((0.08, 0, 0)), mats["skin"])
            out.append(py)
            out.append(_ub32("Mi24_UB32_%s%d" % (sfx, i), side * s, mats))
        # wingtip launcher: a down-swept beam with two rails on the outboard side
        tip_y = wing_y(WING["tip_s"])
        ts = side * (WING["tip_s"] + 0.02)
        beam = L.prism("Mi24_TipLauncher_" + sfx, [D(6.45, tip_y + 0.05, ts), D(7.55, tip_y + 0.05, ts),
                                                    D(7.40, tip_y - 0.70, ts), D(6.55, tip_y - 0.70, ts)],
                       Vector((0, 0, 0)), Vector((side * 0.07, 0, 0)), mats["skin"])
        out.append(beam)
        for k, (x, y, s) in enumerate(falanga_rails(side)):
            rail = L.box("Mi24_TipLauncher_Rail_%s%d" % (sfx, k), (D(x + 0.62, y, s) + D(x + 0.62, y, side * (WING["tip_s"] + 0.06))) / 2,
                         (0.08, 1.0, 0.05), mats["metal"])
            rail.rotation_euler = (L.PITCH, 0, 0)
            out.append(rail)
            out.append(_falanga("Mi24_Falanga_%s%d" % (sfx, k), (x, y, s), side, mats))
    return out


def _ub32(name, s, mats):
    cx, cy, _ = pod_center(s)
    x0, x1 = POD["x_front"], POD["x_front"] + POD["len"]
    r = POD["r"]
    body = L.tube(name + "_Body", [D(x0, cy, s), D(x0 + 0.05, cy, s), D(x1 - 0.35, cy, s), D(x1 - 0.1, cy, s), D(x1, cy, s)],
                  r, 20, mats["pod"], radii=[r * 0.97, r, r, r * 0.7, r * 0.25])
    face = L.cylinder(name + "_Face", D(x0 - 0.005, cy, s), D(x0 + 0.02, cy, s), r * 0.93, segs=20, mat=mats["dark"])
    tubes = []
    # 32 tubes: rings of 1 + 7 + 11 + 13 (the UB-32's honeycomb face)
    k = r / 0.21
    for ring, n in ((0.0, 1), (0.06 * k, 7), (0.115 * k, 11), (0.165 * k, 13)):
        for k in range(n):
            a = 2 * math.pi * k / n
            ys, ss = cy + ring * math.cos(a), s + ring * math.sin(a)
            tubes.append(L.cylinder(name + "_T%d_%d" % (n, k), D(x0 - 0.012, ys, ss), D(x0 + 0.01, ys, ss), 0.024 * k,
                                    segs=8, mat=mats["metal"], cap=False))
    return L.join(name, [body, face] + tubes)


# --- landing gear (tricycle, retractable; drawn down) -----------------------------------------------

def _wheel(name, axle_d, radius, width, mats, segs=24):
    x, y, s = axle_d
    tyre = L.tube(name + "_Tyre", [D(x, y, s - width / 2), D(x, y, s - width / 2 + 0.03), D(x, y, s + width / 2 - 0.03), D(x, y, s + width / 2)],
                  radius, segs, mats["tyre"], radii=[radius * 0.82, radius, radius, radius * 0.82])
    hub = L.cylinder(name + "_Hub", D(x, y, s - width / 2 - 0.01), D(x, y, s + width / 2 + 0.01), radius * 0.55, segs=16, mat=mats["belly"])
    return [tyre, hub]


def build_gear(mats):
    L.clear(["Mi24_Gear", "Mi24_GearFairing"])
    parts = []
    mx, my, mr = L.MAIN_WHEEL
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        s = side * L.TRACK
        parts += _wheel("Mi24_Gear_Main" + sfx, (mx, my, s), mr, 0.30, mats)
        # oleo leg from the sponson down to the axle, and the drag strut from the wing root
        parts.append(L.tube("Mi24_Gear_Oleo" + sfx, [D(7.35, -0.30, side * 0.92), D(mx + 0.1, my + 0.10, s - side * 0.20)], 0.07, 12, mats["metal"]))
        parts.append(L.tube("Mi24_Gear_Drag" + sfx, [D(6.70, 0.55, side * 0.92), D(mx, my + 0.05, s - side * 0.20)], 0.05, 10, mats["metal"]))
        parts.append(L.tube("Mi24_Gear_Axle" + sfx, [D(mx, my, s - side * 0.22), D(mx, my, s)], 0.05, 10, mats["metal"]))
        # sponson the leg folds back into
        parts.append(L.uv_sphere("Mi24_GearFairing_" + sfx, D(7.75, -0.45, side * 0.78), 0.4, 18, 10, mats["skin"], scale=(0.55, 1.6, 0.55)))
    nx, ny, nr = L.NOSE_WHEEL
    for side in (1, -1):
        parts += _wheel("Mi24_Gear_Nose" + ("R" if side > 0 else "L"), (nx, ny, side * 0.17), nr, 0.17, mats)
    parts.append(L.tube("Mi24_Gear_NoseLeg", [D(2.40, -0.85, 0), D(2.48, -1.25, 0), D(nx, ny, 0)], 0.06, 12, mats["metal"]))
    parts.append(L.tube("Mi24_Gear_NoseAxle", [D(nx, ny, -0.26), D(nx, ny, 0.26)], 0.04, 10, mats["metal"]))
    parts.append(L.tube("Mi24_Gear_NoseDrag", [D(3.05, -0.86, 0), D(nx + 0.05, ny + 0.25, 0)], 0.035, 8, mats["metal"]))
    return L.join("Mi24_Gear", parts)


# --- rotors -----------------------------------------------------------------------------------------
MAIN_R = 8.65         # 17.3 m rotor
MAIN_CHORD = 0.58
TAIL_R = 1.95


def build_rotors(mats):
    L.clear(["Mi24_MainRotor", "Mi24_TailRotor", "Mi24_Mast", "Mi24_Swash"])
    hub = L.HUB
    parts = [L.cylinder("Mi24_MainRotor_HubDisc", hub + Vector((0, 0, -0.12)), hub + Vector((0, 0, 0.10)), 0.42, segs=20, mat=mats["metal"]),
             L.cylinder("Mi24_MainRotor_Cap", hub + Vector((0, 0, 0.10)), hub + Vector((0, 0, 0.32)), 0.16, 0.10, segs=16, mat=mats["metal"])]
    cone = math.radians(2.5)
    for k in range(5):
        a = 2 * math.pi * k / 5
        d = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-math.sin(a), math.cos(a), 0))        # the blade's chord direction (leading edge first)
        root = hub + d * 0.40
        parts.append(L.tube("Mi24_MainRotor_Arm%d" % k, [root, hub + d * 1.05], 0.075, 10, mats["metal"]))
        parts.append(L.box("Mi24_MainRotor_Damper%d" % k, hub + d * 0.65 + Vector((0, 0, 0.14)), (0.08, 0.08, 0.08), mats["dark"]))
        sec = []
        for r in (1.05, 1.6, MAIN_R - 0.3, MAIN_R):
            le = hub + d * r + Vector((0, 0, -(r * math.sin(cone)) * 0.2)) + t * (MAIN_CHORD * 0.25)
            ch = MAIN_CHORD if r > 1.5 else MAIN_CHORD * 0.6
            sec.append((le, -t, Vector((0, 0, 1)), ch, 0.11))
        parts.append(L.wing_mesh("Mi24_MainRotor_Blade%d" % k, sec, mats["blade"]))
    rotor = L.join("Mi24_MainRotor", parts)
    L.set_origin(rotor, hub)
    deck_top = D(L.X_MAST, 2.18).z
    mast = L.cylinder("Mi24_Mast", Vector((0, 0, deck_top - 0.1)), hub + Vector((0, 0, -0.12)), 0.14, segs=16, mat=mats["metal"])
    swash = L.cylinder("Mi24_Swash", Vector((0, 0, deck_top + 0.06)), Vector((0, 0, deck_top + 0.16)), 0.36, segs=20, mat=mats["metal"])
    # tail rotor (starboard, three blades), spins about the model X axis
    th = D(TAIL_ROTOR["x"], TAIL_ROTOR["y"], TAIL_ROTOR["s"])
    tparts = [L.cylinder("Mi24_TailRotor_Hub", th + Vector((-0.12, 0, 0)), th + Vector((0.10, 0, 0)), 0.13, segs=16, mat=mats["metal"]),
              L.cylinder("Mi24_TailRotor_Shaft", D(TAIL_ROTOR["x"], TAIL_ROTOR["y"], 0.10), th, 0.06, segs=10, mat=mats["metal"])]
    for k in range(3):
        a = 2 * math.pi * k / 3
        d = Vector((0, math.cos(a), math.sin(a)))
        t = Vector((0, -math.sin(a), math.cos(a)))
        sec = [(th + d * r + t * 0.06, -t, Vector((1, 0, 0)), 0.25 if r > 0.4 else 0.16, 0.10) for r in (0.15, 0.45, TAIL_R)]
        tparts.append(L.wing_mesh("Mi24_TailRotor_Blade%d" % k, sec, mats["blade"]))
    tail = L.join("Mi24_TailRotor", tparts)
    L.set_origin(tail, th)
    return [rotor, tail, mast, swash]


# --- doors and cabin windows -------------------------------------------------------------------------
CABIN_DOOR = dict(x0=4.08, x1=5.30, top=0.86, split=0.16, bottom=-0.58)
CABIN_WINDOWS = [(4.32, 0.47), (4.92, 0.47), (5.62, 0.47), (6.21, 0.47)]     # centre x, y; 0.27 m square
COCKPIT_DOOR = dict(x0=2.98, x1=3.94, y0=-0.26, y1=0.90)


def _closed_hull():
    ob = L.loft_mesh("TMP_HullSolid", hull_loft, hull_xs(), 24)
    return ob


def _skin_piece(name, solid, cutter, mats, thickness=0.03):
    """The part of the hull skin inside `cutter`, as its own shelled panel."""
    from mathutils.bvhtree import BVHTree
    import bmesh
    bvh = BVHTree.FromObject(solid, bpy.context.evaluated_depsgraph_get())
    g = solid.copy()
    g.data = solid.data.copy()
    g.name = name
    L.link(g)
    L.boolean(g, cutter, 'INTERSECT')
    bm = bmesh.new()
    bm.from_mesh(g.data)
    drop = [f for f in bm.faces if (bvh.find_nearest(f.calc_center_median())[3] or 1) > 0.003]
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    bm.to_mesh(g.data)
    bm.free()
    g.data.materials.clear()
    g.data.materials.append(mats["skin"])
    g.data.materials.append(mats["interior"])
    sol = g.modifiers.new("shell", 'SOLIDIFY')
    sol.thickness = thickness
    sol.offset = -1.0
    sol.material_offset = 1
    L.apply_mods(g)
    return g


def _glass_piece(name, solid, cutter, mats):
    from mathutils.bvhtree import BVHTree
    import bmesh
    bvh = BVHTree.FromObject(solid, bpy.context.evaluated_depsgraph_get())
    g = solid.copy()
    g.data = solid.data.copy()
    g.name = name
    L.link(g)
    L.boolean(g, cutter, 'INTERSECT')
    bm = bmesh.new()
    bm.from_mesh(g.data)
    drop = [f for f in bm.faces if (bvh.find_nearest(f.calc_center_median())[3] or 1) > 0.003]
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    for v in bm.verts:
        loc, nrm, idx, dist = bvh.find_nearest(v.co)
        if nrm is not None:
            v.co -= nrm * 0.012
    bm.to_mesh(g.data)
    bm.free()
    g.data.materials.clear()
    g.data.materials.append(mats["glass"])
    return g


def _side_prism(name, poly, side):
    return L.prism(name, [D(x, y, side * 0.35) for (x, y) in poly], D(0, 0, side * 0.35), D(0, 0, side * 1.4))


def _square(cx, cy, h=0.135, r=0.05):
    return rounded([(cx - h, cy - h), (cx - h, cy + h), (cx + h, cy + h), (cx + h, cy - h)], r)


def build_doors(mats):
    """Cabin doors (upper half hinges up, lower half folds down as a step), cabin windows, and the
    pilot's door on the left of the greenhouse. Each door's origin sits on its hinge line."""
    L.clear(["Mi24_CabinDoor", "Mi24_CabinGlass", "Mi24_CockpitDoor", "TMP_"])
    hull = bpy.data.objects["Mi24_Hull"]
    solid = _closed_hull()
    d = CABIN_DOOR
    out = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        up = rounded([(d["x0"], d["split"] + 0.02), (d["x0"], d["top"]), (d["x1"], d["top"]), (d["x1"], d["split"] + 0.02)], 0.09)
        lo = rounded([(d["x0"], d["bottom"]), (d["x0"], d["split"] - 0.02), (d["x1"], d["split"] - 0.02), (d["x1"], d["bottom"])], 0.09)
        whole = rounded([(d["x0"], d["bottom"]), (d["x0"], d["top"]), (d["x1"], d["top"]), (d["x1"], d["bottom"])], 0.09)
        c_up, c_lo = _side_prism("TMP_up", up, side), _side_prism("TMP_lo", lo, side)
        upper = _skin_piece("Mi24_CabinDoor_Up_" + sfx, solid, c_up, mats)
        lower = _skin_piece("Mi24_CabinDoor_Low_" + sfx, solid, c_lo, mats)
        L.boolean(hull, _side_prism("TMP_whole", whole, side), 'DIFFERENCE')
        glass = []
        for i, (cx, cy) in enumerate(CABIN_WINDOWS):
            cut = _side_prism("TMP_win", _square(cx, cy), side)
            target = upper if cx < d["x1"] else hull
            L.boolean(target, cut, 'DIFFERENCE')
            gp = _glass_piece("Mi24_CabinGlass_%s%d" % (sfx, i), solid, cut, mats)
            glass.append((gp, target is upper))
        for ob in list(bpy.data.objects):
            if ob.name.startswith("TMP_") and ob is not solid:
                bpy.data.objects.remove(ob, do_unlink=True)
        # hinge lines: along the fuselage at the top / bottom edge of the opening
        s_top = side * hull_loft.half_width((d["x0"] + d["x1"]) / 2, d["top"])
        s_bot = side * hull_loft.half_width((d["x0"] + d["x1"]) / 2, d["bottom"])
        for ob, hy, hs in ((upper, d["top"], s_top), (lower, d["bottom"], s_bot)):
            L.set_origin(ob, D(d["x0"], hy, hs))
            ob.rotation_mode = 'YXZ'
            ob.rotation_euler = (L.PITCH, 0, 0)
            # keep the mesh where it is: bake the inverse rotation into the mesh
            ob.data.transform(L.FUSE_ROT.inverted())
        bpy.context.view_layer.update()
        for gp, on_door in glass:
            if on_door:
                L.parent_keep(gp, upper)
        out += [upper, lower] + [gp for gp, _ in glass]
    # pilot's door, left side, hinged at its front edge
    c = COCKPIT_DOOR
    poly = rounded([(c["x0"], c["y0"]), (c["x0"], c["y1"]), (c["x1"], c["y1"]), (c["x1"], c["y0"])], 0.14, 5)
    cut = _side_prism("TMP_cd", poly, -1)
    door = _skin_piece("Mi24_CockpitDoor_L", solid, cut, mats)
    L.boolean(hull, _side_prism("TMP_cd2", poly, -1), 'DIFFERENCE')
    win = _side_prism("TMP_p3", side_panes()["P3"], -1)
    L.boolean(door, win, 'DIFFERENCE')
    g = bpy.data.objects.get("Mi24_Glass")
    # move the left rear pane's glass onto the door
    dg = _glass_piece("Mi24_CockpitDoor_L_Glass", solid, win, mats)
    if g is not None:
        _remove_glass_where(g, lambda x, y, s: x > 2.95 and s < -0.3)
    hs = -hull_loft.half_width(c["x0"], 0.35)
    L.set_origin(door, D(c["x0"], 0.35, hs))
    door.rotation_mode = 'ZXY'
    door.rotation_euler = (L.PITCH, 0, 0)
    door.data.transform(L.FUSE_ROT.inverted())
    bpy.context.view_layer.update()
    L.parent_keep(dg, door)
    for ob in list(bpy.data.objects):
        if ob.name.startswith("TMP_"):
            bpy.data.objects.remove(ob, do_unlink=True)
    out += [door, dg]
    return out


def _remove_glass_where(g, test):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(g.data)
    mw = g.matrix_world
    drop = [f for f in bm.faces if test(*L.model_to_drawing(mw @ f.calc_center_median()))]
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    bm.to_mesh(g.data)
    bm.free()


# --- cockpit interior and crew -------------------------------------------------------------------------
GUNNER_SEAT = (1.20, -0.46, -0.16)     # drawing x, seat pan y, s (front seat, operates the nose gun)
PILOT_SEAT = (2.45, -0.16, 0.28)       # behind and above, a little to starboard
ENGINEER_SEAT = (3.45, -0.20, -0.38)
FLOOR_Y = -0.66


def pilot_eye():
    x, y, s = PILOT_SEAT
    return D(x - 0.06, y + 0.80, s)


def gunner_eye():
    x, y, s = GUNNER_SEAT
    return D(x - 0.06, y + 0.80, s)


def _seat(name, at, mats, back_h=0.62, armour=True):
    x, y, s = at
    parts = [L.box(name + "_Pan", D(x - 0.02, y - 0.04, s), (0.46, 0.46, 0.08), mats["seat"], rot=(L.PITCH, 0, 0), bevel=0.02),
             L.box(name + "_Back", D(x + 0.22, y + back_h / 2, s), (0.46, 0.07, back_h), mats["seat"], rot=(L.PITCH - math.radians(10), 0, 0), bevel=0.02),
             L.box(name + "_Base", D(x + 0.02, (y + FLOOR_Y) / 2, s), (0.30, 0.30, max(y - FLOOR_Y - 0.05, 0.05)), mats["panel"], rot=(L.PITCH, 0, 0))]
    if armour:
        parts.append(L.box(name + "_Armour", D(x + 0.28, y + back_h / 2, s), (0.52, 0.03, back_h + 0.1), mats["interior"], rot=(L.PITCH - math.radians(10), 0, 0)))
    return parts


def _crew(name, seat, mats, hands_fwd=0.42, hands_y=0.12):
    """A seated crewman: hips just above the seat pan, facing the nose."""
    x, y, s = seat
    hip = (x + 0.05, y + 0.10)
    parts = []
    # legs: thighs forward, shins down to the floor
    for side in (1, -1):
        ss = s + side * 0.11
        knee = (hip[0] - 0.45, hip[1] + 0.02)
        foot = (knee[0] - 0.12, FLOOR_Y + 0.07)
        parts.append(L.tube(name + "_Thigh%d" % side, [D(hip[0], hip[1], ss), D(*knee, ss)], 0.075, 10, mats["flight_suit"]))
        parts.append(L.tube(name + "_Shin%d" % side, [D(*knee, ss), D(*foot, ss)], 0.058, 10, mats["flight_suit"]))
        parts.append(L.box(name + "_Boot%d" % side, D(foot[0] - 0.06, foot[1] - 0.02, ss), (0.11, 0.26, 0.09), mats["dark"], rot=(L.PITCH, 0, 0)))
    # torso leaning back a touch, shoulders, head with helmet and visor
    sh = (hip[0] + 0.06, hip[1] + 0.50)
    parts.append(L.tube(name + "_Torso", [D(hip[0], hip[1] + 0.02, s), D(sh[0], sh[1] - 0.06, s)], 0.17, 12, mats["flight_suit"],
                        radii=[0.16, 0.19]))
    parts.append(L.uv_sphere(name + "_Shoulders", D(sh[0], sh[1] - 0.06, s), 0.1, 12, 6, mats["flight_suit"], scale=(2.1, 1.0, 1.0)))
    head = D(sh[0] - 0.02, sh[1] + 0.20, s)
    parts.append(L.tube(name + "_Neck", [D(sh[0], sh[1] - 0.02, s), D(sh[0] - 0.01, sh[1] + 0.10, s)], 0.05, 8, mats["skin_face"]))
    parts.append(L.uv_sphere(name + "_Head", head, 0.10, 14, 8, mats["skin_face"], scale=(0.9, 1.05, 1.1)))
    parts.append(L.uv_sphere(name + "_Helmet", head + L.D_dir(0.01, 0.03), 0.125, 16, 8, mats["helmet"], scale=(1.0, 1.1, 0.95)))
    parts.append(L.box(name + "_Visor", head + L.D_dir(-0.10, 0.02), (0.17, 0.03, 0.06), mats["dark"], rot=(L.PITCH, 0, 0)))
    # arms to the controls
    for side in (1, -1):
        ss = s + side * 0.21
        elbow = (sh[0] - 0.12, sh[1] - 0.30)
        hand = (hip[0] - hands_fwd, hip[1] + hands_y)
        parts.append(L.tube(name + "_Arm%d" % side, [D(sh[0], sh[1] - 0.08, ss), D(*elbow, ss)], 0.05, 8, mats["flight_suit"]))
        parts.append(L.tube(name + "_Fore%d" % side, [D(*elbow, ss), D(*hand, ss - side * 0.06)], 0.042, 8, mats["flight_suit"]))
        parts.append(L.uv_sphere(name + "_Hand%d" % side, D(*hand, ss - side * 0.06), 0.045, 8, 6, mats["dark"]))
    return L.join(name, parts)


def build_cockpit(mats):
    L.clear(["Mi24_Pit", "Mi24_Pilot", "DoorGunner_L", "Mi24_Engineer"])
    parts = []
    # floor and rear bulkhead
    xs = [0.35 + 0.1 * i for i in range(37)]
    edge = [(x, hull_loft.half_width(x, FLOOR_Y) - 0.04) for x in xs]
    verts = [D(x, FLOOR_Y, w) for x, w in edge] + [D(x, FLOOR_Y, -w) for x, w in reversed(edge)]
    parts.append(L.mesh_object("Mi24_Pit_Floor", verts, [tuple(range(len(verts)))], mats["interior"], smooth=False))
    ring = hull_loft.ring(3.98, 24)
    verts = [D(3.98, y * 0.97 + 0.0, s * 0.95) for (y, s) in ring]
    parts.append(L.mesh_object("Mi24_Pit_Bulkhead", verts, [tuple(range(len(verts)))], mats["interior"], smooth=False))
    # seats
    parts += _seat("Mi24_Pit_GunnerSeat", GUNNER_SEAT, mats, back_h=0.5, armour=False)
    parts += _seat("Mi24_Pit_PilotSeat", PILOT_SEAT, mats)
    parts += _seat("Mi24_Pit_EngSeat", ENGINEER_SEAT, mats, back_h=0.45)
    # gunner: low panel in the nose, the gun sight and the gun's control handles
    parts.append(L.box("Mi24_Pit_GunnerPanel", D(0.55, -0.16, 0), (0.80, 0.06, 0.28), mats["panel"], rot=(L.PITCH - math.radians(35), 0, 0)))
    parts.append(L.box("Mi24_Pit_GunSight", D(0.66, -0.02, GUNNER_SEAT[2]), (0.09, 0.16, 0.09), mats["dark"], rot=(L.PITCH, 0, 0)))
    parts.append(L.cylinder("Mi24_Pit_GunSightLens", D(0.57, 0.0, GUNNER_SEAT[2]), D(0.56, 0.0, GUNNER_SEAT[2]), 0.035, segs=12, mat=mats["glass"]))
    parts.append(L.tube("Mi24_Pit_GunHandles", [D(0.84, -0.12, GUNNER_SEAT[2] - 0.2), D(0.84, -0.12, GUNNER_SEAT[2] + 0.2)], 0.022, 8, mats["metal"]))
    # pilot: instrument panel above and behind the gunner's head, cyclic, collective, pedals
    px, py, ps = PILOT_SEAT
    # pilot's panel low and to the right, so he looks over the gunner's head and out of the nose
    parts.append(L.box("Mi24_Pit_PilotPanel", D(px - 0.78, py + 0.22, ps + 0.12), (0.56, 0.05, 0.24), mats["panel"], rot=(L.PITCH - math.radians(25), 0, 0)))
    for i in range(5):
        gx = ps - 0.10 + 0.1 * i
        for gy in (0.17, 0.29):
            parts.append(L.cylinder("Mi24_Pit_Dial%d_%d" % (i, int(gy * 100)), D(px - 0.81, py + gy, gx), D(px - 0.80, py + gy, gx), 0.035, segs=12, mat=mats["metal"]))
    parts.append(L.tube("Mi24_Pit_Cyclic", [D(px - 0.30, FLOOR_Y, ps), D(px - 0.33, py + 0.22, ps)], 0.018, 8, mats["dark"]))
    parts.append(L.tube("Mi24_Pit_Collective", [D(px - 0.05, py + 0.02, ps - 0.30), D(px - 0.35, py + 0.18, ps - 0.30)], 0.02, 8, mats["dark"]))
    for side in (1, -1):
        parts.append(L.box("Mi24_Pit_Pedal%d" % side, D(px - 0.72, FLOOR_Y + 0.12, ps + side * 0.12), (0.08, 0.04, 0.22), mats["metal"], rot=(L.PITCH - 0.6, 0, 0)))
    parts.append(L.box("Mi24_Pit_SideConsole", D(2.3, -0.20, 0.62), (0.18, 1.1, 0.12), mats["panel"], rot=(L.PITCH, 0, 0)))
    parts.append(L.box("Mi24_Pit_SideConsoleL", D(1.9, -0.25, -0.62), (0.18, 1.4, 0.12), mats["panel"], rot=(L.PITCH, 0, 0)))
    cockpit = L.join("Mi24_Pit", parts)
    pilot = _crew("Mi24_Pilot", PILOT_SEAT, mats, hands_fwd=0.40, hands_y=0.20)
    gunner = _crew("DoorGunner_L", GUNNER_SEAT, mats, hands_fwd=0.38, hands_y=0.20)
    return [cockpit, pilot, gunner]


# --- nose gun: A-12.7 on the NUV-1 flexible mount ------------------------------------------------------
GUN_PIVOT = (0.06, -0.40, 0.0)


def build_nose_gun(mats):
    """Hierarchy the game's DoorGunner reads: DoorGun_Mount_L > DoorGun_Yaw_L (turns about Z) >
    DoorGun_Pitch_L (tilts about X) > gun meshes and DoorGun_Flash_L. Barrel along +Y."""
    L.clear(["DoorGun_"])
    p = D(*GUN_PIVOT)
    mount = L.empty("DoorGun_Mount_L", p, size=0.15)
    yaw = L.empty("DoorGun_Yaw_L", (0, 0, 0), mount, size=0.12)
    pitch = L.empty("DoorGun_Pitch_L", (0, 0, 0), yaw, size=0.1)
    for k, v in (("yaw_min_deg", -60.0), ("yaw_max_deg", 60.0), ("pitch_min_deg", -40.0), ("pitch_max_deg", 15.0)):
        yaw[k] = v
    o = Vector((0, 0, 0))
    gparts = [L.uv_sphere("DoorGun_Ball", o, 0.15, 18, 10, mats["skin"]),
              L.box("DoorGun_Receiver", o + Vector((0, -0.18, 0.0)), (0.10, 0.55, 0.13), mats["dark"]),
              L.cylinder("DoorGun_Jacket", o + Vector((0, 0.05, 0.0)), o + Vector((0, 0.42, 0.0)), 0.038, segs=12, mat=mats["dark"]),
              L.cylinder("DoorGun_Barrel", o + Vector((0, 0.42, 0.0)), o + Vector((0, 1.02, 0.0)), 0.022, segs=10, mat=mats["dark"]),
              L.cylinder("DoorGun_Brake", o + Vector((0, 1.02, 0.0)), o + Vector((0, 1.12, 0.0)), 0.034, segs=10, mat=mats["dark"]),
              L.box("DoorGun_AmmoChute", o + Vector((0.08, -0.25, -0.05)), (0.08, 0.2, 0.05), mats["metal"])]
    gun = L.join("DoorGun_Gun_L", gparts)
    gun.parent = pitch
    flash = L.cylinder("DoorGun_Flash_L", o + Vector((0, 1.12, 0)), o + Vector((0, 1.45, 0)), 0.07, 0.01, segs=10, mat=mats["flash"])
    flash.parent = pitch
    return [mount, yaw, pitch, gun, flash]


# --- small details ------------------------------------------------------------------------------------

def build_details(mats):
    L.clear(["Mi24_Detail", "Mi24_Pitot", "Mi24_Beacon", "Mi24_Antenna", "Mi24_NavLight"])
    parts = [
        L.tube("Mi24_Pitot", [D(0.20, -0.10, -0.46), D(-0.30, -0.12, -0.50), D(-1.05, -0.12, -0.50)], 0.018, 8, mats["metal"],
               radii=[0.035, 0.022, 0.012]),
        L.uv_sphere("Mi24_Beacon", D(9.05, 1.86), 0.09, 12, 6, mats["light_red"], scale=(1, 1, 1.3)),
        L.tube("Mi24_Antenna1", [D(10.9, 1.62), D(11.15, 1.95)], 0.012, 6, mats["metal"]),
        L.tube("Mi24_Antenna2", [D(12.3, 1.61), D(12.0, 2.05)], 0.012, 6, mats["metal"]),
        L.tube("Mi24_AntennaWire", [D(10.95 + 0.25, 1.95), D(17.0, 3.5)], 0.004, 4, mats["dark"]),
        L.uv_sphere("Mi24_NavLight_R", D(7.4, wing_y(WING["tip_s"]) + 0.08, WING["tip_s"] + 0.05), 0.04, 8, 4, mats["light_green"]),
        L.uv_sphere("Mi24_NavLight_L", D(7.4, wing_y(WING["tip_s"]) + 0.08, -WING["tip_s"] - 0.05), 0.04, 8, 4, mats["light_red"]),
        L.uv_sphere("Mi24_NavLight_Tail", D(18.0, 3.30), 0.04, 8, 4, mats["helmet"]),
    ]
    # step and handholds under the pilot's door, landing light under the nose
    parts.append(L.box("Mi24_Detail_Step", D(3.4, -0.75, -0.92), (0.06, 0.35, 0.04), mats["metal"], rot=(L.PITCH, 0, 0)))
    parts.append(L.cylinder("Mi24_Detail_LandLight", D(1.6, -0.88, 0.3), D(1.6, -0.92, 0.3), 0.09, segs=12, mat=mats["helmet"]))
    return parts


# --- paint: Soviet two-tone camouflage, light blue undersides, red stars --------------------------------
TEX_W, TEX_H = 2048, 1024
SKIN_COLORS = {"sand": (0.46, 0.42, 0.29), "green": (0.24, 0.28, 0.16), "brown": (0.31, 0.24, 0.15),
               "blue": (0.50, 0.62, 0.70)}


def _noise(rng, w, h, cells_x, cells_y):
    import numpy as np
    g = rng.random((cells_y + 1, cells_x + 1))
    xs = np.linspace(0, cells_x, w)
    ys = np.linspace(0, cells_y, h)
    x0 = np.floor(xs).astype(int).clip(0, cells_x - 1)
    y0 = np.floor(ys).astype(int).clip(0, cells_y - 1)
    fx = xs - x0
    fy = ys - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    a = g[y0][:, x0]
    b = g[y0][:, x0 + 1]
    c = g[y0 + 1][:, x0]
    d = g[y0 + 1][:, x0 + 1]
    top = a + (b - a) * fx[None, :]
    bot = c + (d - c) * fx[None, :]
    return top + (bot - top) * fy[:, None]


def skin_image():
    """The texture: u = x / 20, v = (y + 2) / 6 in the drawing frame (by_side_view_uv)."""
    import numpy as np
    img = bpy.data.images.get("Mi24_SkinTex")
    if img is not None:
        bpy.data.images.remove(img)
    rng = np.random.default_rng(24)
    w, h = TEX_W, TEX_H
    n = _noise(rng, w, h, 14, 5) * 0.65 + _noise(rng, w, h, 40, 14) * 0.25 + _noise(rng, w, h, 120, 40) * 0.10
    n2 = _noise(rng, w, h, 18, 6) * 0.7 + _noise(rng, w, h, 60, 20) * 0.3
    col = np.zeros((h, w, 3))
    col[:] = SKIN_COLORS["sand"]
    col[n > 0.52] = SKIN_COLORS["green"]
    col[(n2 > 0.63) & (n <= 0.52)] = SKIN_COLORS["brown"]
    # fine grain so large panels don't look like plastic
    col *= (0.94 + 0.06 * _noise(rng, w, h, 400, 200))[:, :, None]
    v = (np.arange(h) + 0.5) / h
    y = v * 6.0 - 2.0
    col[y < -0.60] = SKIN_COLORS["blue"]
    col[(y >= -0.60) & (y < -0.58)] *= 0.7
    # panel lines: frames along the fuselage and a few stringers
    u = (np.arange(w) + 0.5) / w
    x = u * 20.0
    for fx in [0.95, 1.40, 2.95, 4.05, 4.6, 5.32, 5.95, 6.55, 7.42, 8.25, 9.0, 9.9, 10.8, 11.7, 12.6, 13.5, 14.4]:
        i = int(fx / 20.0 * w)
        col[:, i:i + 2] *= 0.72
    for fy in [-0.35, 0.95, 1.30, 1.80]:
        j = int((fy + 2.0) / 6.0 * h)
        col[j:j + 2, int(4.0 / 20 * w):] *= 0.78
    # red star with a white edge on the tail boom (both sides share the UVs)
    cx, cy, R = 11.6, 1.22, 0.30
    X, Y = np.meshgrid(x, y)
    ang = np.arctan2(X - cx, (Y - cy) * 1.0)
    rad = np.hypot(X - cx, Y - cy)
    k = (ang + np.pi) / (2 * np.pi / 5)
    frac = np.abs(k - np.round(k))
    # radius of a 5-point star outline at this angle (outer R, inner 0.382 R)
    r_star = R * (0.382 + (1 - 0.382) * (1 - frac * 2) ** 2.2)
    col[(rad < r_star + 0.035)] = (0.9, 0.9, 0.88)
    col[(rad < r_star)] = (0.65, 0.05, 0.04)
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = col
    img = bpy.data.images.new("Mi24_SkinTex", w, h, alpha=False)
    img.pixels.foreach_set(rgba.ravel())
    img.pack()
    return img


def _uv(ob, fn):
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers.active.data
    mw = ob.matrix_world
    for poly in me.polygons:
        for li in poly.loop_indices:
            x, y, s = L.model_to_drawing(mw @ me.vertices[me.loops[li].vertex_index].co)
            uv[li].uv = fn(x, y, s)


def side_uv(x, y, s):
    return (x / 20.0, (y + 2.0) / 6.0)


def top_uv(x, y, s):
    return (x / 20.0, 0.6 + s / 12.0)


def build_paint(mats):
    img = skin_image()
    L.material("Mi24_Skin", (0.45, 0.45, 0.32), 0.65, image=img)
    bpy.context.view_layer.update()
    for ob in bpy.data.objects:
        if ob.type != 'MESH' or not ob.data.materials:
            continue
        names = [m.name for m in ob.data.materials if m]
        if "Mi24_Skin" not in names:
            continue
        flat = ob.name.startswith(("Mi24_Wing", "Mi24_Stab"))
        _uv(ob, top_uv if flat else side_uv)
        if flat or ob.name.startswith(("Mi24_Pylon", "Mi24_TipLauncher", "Mi24_GearFairing", "Mi24_Nacelle", "Mi24_Exhaust")):
            if "Mi24_Belly" not in names:
                ob.data.materials.append(mats["belly"])
            bi = [m.name for m in ob.data.materials].index("Mi24_Belly")
            si = names.index("Mi24_Skin")
            rot = ob.matrix_world.to_3x3()
            for p in ob.data.polygons:
                if p.material_index == si and (rot @ p.normal).z < -0.45:
                    p.material_index = bi


# --- animation clips (NLA tracks; frames 1-61 at 30 fps like the other aircraft) -------------------------

def _clip(ob, clip, keys, path="rotation_euler", index=None, interp='LINEAR'):
    """keys: [(frame, value or tuple)]. Pushes the keys into an NLA track called `clip`."""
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
        bag = act.layers[0].strips[0].channelbags[0]
        curves = bag.fcurves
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


def build_clips():
    for ob in bpy.data.objects:
        if ob.animation_data:
            ob.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    rot = bpy.data.objects["Mi24_MainRotor"]
    # Soviet rotors turn clockwise seen from above
    _clip(rot, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    tail = bpy.data.objects["Mi24_TailRotor"]
    # 1124 / 240 rpm: about five tail turns per main-rotor turn
    _clip(tail, "TailRotor_Spin", [(1, 0.0), (61, 5 * 2 * math.pi)], index=0)
    for sfx, side in (("L", -1), ("R", 1)):
        up = bpy.data.objects["Mi24_CabinDoor_Up_" + sfx]
        lo = bpy.data.objects["Mi24_CabinDoor_Low_" + sfx]
        # upper half swings up and out about its top hinge, lower half folds down as a step
        _clip(up, "CabinDoor_%s_Open" % sfx, [(1, 0.0), (61, side * math.radians(-100))], index=1, interp='BEZIER')
        _clip(lo, "CabinDoor_%s_Open" % sfx, [(1, 0.0), (61, side * math.radians(95))], index=1, interp='BEZIER')
    door = bpy.data.objects["Mi24_CockpitDoor_L"]
    _clip(door, "CockpitDoor_L_Open", [(1, 0.0), (61, math.radians(-95))], index=2, interp='BEZIER')
    sc.frame_set(1)


# --- whole build and export -----------------------------------------------------------------------------
ROOT = "Mi24A"


def build_all(refs=True):
    m = mats()
    if refs:
        build_refs()
    h = build_hull(m)
    build_deck(m)
    build_tail(m)
    build_glazing(m, h)
    build_doors(m)
    build_wings(m)
    build_gear(m)
    build_rotors(m)
    build_cockpit(m)
    build_nose_gun(m)
    build_details(m)
    build_paint(m)
    build_clips()
    root = L.empty(ROOT, (0, 0, 0), size=1.0)
    for ob in L.collection("Mi24A").objects:
        if ob is not root and ob.parent is None:
            ob.parent = root
    return root


def export_glb(path):
    sel = [o for o in L.collection("Mi24A").all_objects]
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
    for ob in L.collection("Mi24A").all_objects:
        if ob.type == 'MESH':
            n += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    return n

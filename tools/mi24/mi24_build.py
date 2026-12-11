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
        "duct": L.material("Mi24_Duct", (0.32, 0.33, 0.31), 0.5, 0.4),
        "needle": L.material("Mi24_Needle", (0.95, 0.95, 0.9), 0.4, emission=(0.35, 0.35, 0.33)),
        "amber": L.material("Mi24_Amber", (0.9, 0.55, 0.1), 0.4, emission=(0.6, 0.35, 0.05)),
        "lamp_r": L.material("Mi24_LampRed", (0.7, 0.08, 0.05), 0.4, emission=(0.5, 0.02, 0.0)),
        "lamp_g": L.material("Mi24_LampGreen", (0.15, 0.6, 0.15), 0.4, emission=(0.05, 0.4, 0.05)),
        "lamp_w": L.material("Mi24_LampWhite", (0.9, 0.9, 0.8), 0.4, emission=(0.5, 0.5, 0.45)),
        "adi_sky": L.material("Mi24_AdiSky", (0.25, 0.45, 0.65), 0.5),
        "adi_ground": L.material("Mi24_AdiGround", (0.35, 0.22, 0.12), 0.6),
        "floor": L.material("Mi24_Floor", (0.16, 0.17, 0.16), 0.9),
        "canvas": L.material("Mi24_Canvas", (0.33, 0.32, 0.22), 0.95),
        "cushion": L.material("Mi24_Cushion", (0.22, 0.24, 0.17), 0.95),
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
        # open duct: its wall faces inwards, the engine's face sits 0.7 m down it
        ip = [D(INTAKE["x"] + 0.005 + 0.1 * k, INTAKE["y"], side * INTAKE["s"]) for k in range(8)]
        duct = L.tube("Mi24_Intake_" + sfx, ip, INTAKE["r"] - 0.012, 24, mats["duct"], cap=False,
                      radii=[INTAKE["r"] - 0.012 - 0.012 * k for k in range(8)])
        duct.data.flip_normals()
        face = L.cylinder("Mi24_IntakeFace_" + sfx, D(INTAKE["x"] + 0.70, INTAKE["y"], side * INTAKE["s"]),
                          D(INTAKE["x"] + 0.72, INTAKE["y"], side * INTAKE["s"]), INTAKE["r"] - 0.09, segs=24, mat=mats["dark"])
        blades = []
        for k in range(14):
            a = 2 * math.pi * k / 14
            ca, sa = math.cos(a), math.sin(a)
            blades.append(L.tube("Mi24_IntakeBlade_%s%d" % (sfx, k),
                                 [D(INTAKE["x"] + 0.69, INTAKE["y"] + 0.07 * ca, side * INTAKE["s"] + 0.07 * sa),
                                  D(INTAKE["x"] + 0.69, INTAKE["y"] + 0.20 * ca, side * INTAKE["s"] + 0.20 * sa)], 0.012, 4, mats["metal"]))
        duct = L.join("Mi24_Intake_" + sfx, [duct, face] + blades)
        lip = L.tube("Mi24_IntakeLip_" + sfx, [D(INTAKE["x"] + 0.005 * k, INTAKE["y"], side * INTAKE["s"]) for k in range(2)],
                     INTAKE["r"] - 0.005, 24, mats["metal"], cap=False)
        cone = L.cylinder("Mi24_IntakeCone_" + sfx, D(INTAKE["x"] + 0.38, INTAKE["y"], side * INTAKE["s"]),
                          D(INTAKE["x"] + 0.69, INTAKE["y"], side * INTAKE["s"]), 0.03, 0.10, segs=16, mat=mats["metal"])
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
    "door_left": ((-5.5, 2.5, 2.4), (0, 0.4, 2.2), 0),
    "pilot_view": ((0.28, 3.52, 2.45), (0.28, 6.0, 1.75), -16),
    "gunner_view": ((-0.16, 4.78, 2.24), (-0.16, 7.0, 1.55), -16),
    "cabin": ((0.0, -1.2, 2.0), (0.0, 2.2, 1.2), -16),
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
    # third value: > 0 ortho scale, 0 a 45 mm lens, < 0 that lens in mm (wide views from the seats)
    cam.data.type = 'ORTHO' if ortho > 0 else 'PERSP'
    if ortho > 0:
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = -ortho if ortho < 0 else 45
    cam.data.clip_start = 0.02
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


MAIN_HINGE = (7.35, -0.30, 0.92)      # drawing x, y, |s|: top of the main oleo, in the sponson
NOSE_HINGE = (2.40, -0.85)
MAIN_STOWED = (7.98, -0.40, 0.98)    # drawing x, y, |s| of the main wheel when up: in the fairing
GEAR_UP_NOSE = math.radians(-85)     # nose leg folds back, the wheels stay half out (as on the real one)


def build_gear(mats):
    """Retractable tricycle gear, drawn down. Each leg (with its wheels and struts) is one object
    whose origin is its hinge; the Gear_Retract clip folds them back (0 down, 1 up)."""
    L.clear(["Mi24_Gear", "Mi24_GearFairing"])
    out = []
    mx, my, mr = L.MAIN_WHEEL
    static = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        s = side * L.TRACK
        hx, hy, hs = MAIN_HINGE
        parts = _wheel("Mi24_GearMain" + sfx, (mx, my, s), mr, 0.30, mats)
        parts.append(L.tube("Mi24_GearMain_Oleo" + sfx, [D(hx, hy, side * hs), D(mx + 0.1, my + 0.10, s - side * 0.20)], 0.07, 12, mats["metal"]))
        parts.append(L.tube("Mi24_GearMain_Brace" + sfx, [D(hx - 0.35, hy - 0.05, side * hs), D(mx, my + 0.05, s - side * 0.20)], 0.045, 10, mats["metal"]))
        parts.append(L.tube("Mi24_GearMain_Axle" + sfx, [D(mx, my, s - side * 0.22), D(mx, my, s)], 0.05, 10, mats["metal"]))
        leg = L.join("Mi24_GearMain_" + sfx, parts)
        L.set_origin(leg, D(hx, hy, side * hs))
        out.append(leg)
        # sponson fairing the leg folds back into
        static.append(L.uv_sphere("Mi24_GearFairing_" + sfx, D(7.95, -0.40, side * 0.86), 0.44, 20, 10, mats["skin"], scale=(0.62, 1.75, 0.62)))
    nx, ny, nr = L.NOSE_WHEEL
    hx, hy = NOSE_HINGE
    parts = []
    for side in (1, -1):
        parts += _wheel("Mi24_GearNoseW" + ("R" if side > 0 else "L"), (nx, ny, side * 0.17), nr, 0.17, mats)
    parts.append(L.tube("Mi24_GearNose_Leg", [D(hx, hy, 0), D(hx + 0.08, -1.25, 0), D(nx, ny, 0)], 0.06, 12, mats["metal"]))
    parts.append(L.tube("Mi24_GearNose_Axle", [D(nx, ny, -0.26), D(nx, ny, 0.26)], 0.04, 10, mats["metal"]))
    parts.append(L.tube("Mi24_GearNose_Drag", [D(hx + 0.45, hy - 0.02, 0), D(nx + 0.05, ny + 0.25, 0)], 0.035, 8, mats["metal"]))
    nose = L.join("Mi24_GearNose", parts)
    L.set_origin(nose, D(hx, hy, 0))
    out.append(nose)
    # nose wheel well: a dark recess under the nose the leg folds into
    static.append(L.box("Mi24_GearWell", D(2.85, -0.86, 0), (0.42, 0.85, 0.05), mats["dark"], rot=(L.PITCH, 0, 0)))
    out.append(L.join("Mi24_GearFairing", static))
    return out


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
    # a skin face has every corner on the skin; a cutter wall face has corners deep inside. (Face
    # centres misjudge the boolean's long curved n-gons and punched holes in the doors.)
    def near(co):
        dist = bvh.find_nearest(co)[3]
        return dist is not None and dist < 0.002
    on = {v.index: near(v.co) for v in bm.verts}
    drop = [f for f in bm.faces if not all(on[v.index] for v in f.verts)]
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
    # a skin face has every corner on the skin; a cutter wall face has corners deep inside. (Face
    # centres misjudge the boolean's long curved n-gons and punched holes in the doors.)
    def near(co):
        dist = bvh.find_nearest(co)[3]
        return dist is not None and dist < 0.002
    on = {v.index: near(v.co) for v in bm.verts}
    drop = [f for f in bm.faces if not all(on[v.index] for v in f.verts)]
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
        # both halves share the opening's rounded outline and meet at the split with a hairline
        # gap, so the closed door shows no slot into the cabin
        n = 4
        whole = rounded([(d["x0"], d["bottom"]), (d["x0"], d["top"]), (d["x1"], d["top"]), (d["x1"], d["bottom"])], 0.09, n)
        gap = 0.004
        c0, c1, c2, c3 = (whole[k * (n + 1):(k + 1) * (n + 1)] for k in range(4))
        up = [(d["x0"], d["split"] + gap)] + c1 + c2 + [(d["x1"], d["split"] + gap)]
        lo = [(d["x0"], d["split"] - gap), (d["x1"], d["split"] - gap)] + c3 + c0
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
    parts.append(L.box("Mi24_Pit_GunSight", D(0.76, 0.17, GUNNER_SEAT[2]), (0.08, 0.10, 0.07), mats["dark"], rot=(L.PITCH, 0, 0)))
    parts.append(L.cylinder("Mi24_Pit_GunSightLens", D(0.82, 0.19, GUNNER_SEAT[2]), D(0.81, 0.19, GUNNER_SEAT[2]), 0.035, segs=12, mat=mats["glass"]))
    parts.append(L.tube("Mi24_Pit_GunHandles", [D(0.84, -0.12, GUNNER_SEAT[2] - 0.2), D(0.84, -0.12, GUNNER_SEAT[2] + 0.2)], 0.022, 8, mats["metal"]))
    # pilot: instrument panel above and behind the gunner's head, cyclic, collective, pedals
    px, py, ps = PILOT_SEAT
    # pilot's panel low and to the right, so he looks over the gunner's head and out of the nose
    parts.append(L.tube("Mi24_Pit_Cyclic", [D(px - 0.30, FLOOR_Y, ps), D(px - 0.33, py + 0.22, ps)], 0.018, 8, mats["dark"]))
    parts.append(L.tube("Mi24_Pit_Collective", [D(px - 0.05, py + 0.02, ps - 0.30), D(px - 0.35, py + 0.18, ps - 0.30)], 0.02, 8, mats["dark"]))
    for side in (1, -1):
        parts.append(L.box("Mi24_Pit_Pedal%d" % side, D(px - 0.72, FLOOR_Y + 0.12, ps + side * 0.12), (0.08, 0.04, 0.22), mats["metal"], rot=(L.PITCH - 0.6, 0, 0)))
    parts.append(L.box("Mi24_Pit_SideConsole", D(2.3, -0.20, 0.62), (0.18, 1.1, 0.12), mats["panel"], rot=(L.PITCH, 0, 0)))
    parts.append(L.box("Mi24_Pit_SideConsoleL", D(1.9, -0.25, -0.62), (0.18, 1.4, 0.12), mats["panel"], rot=(L.PITCH, 0, 0)))
    static, moving = build_instruments(mats)
    parts += static
    cockpit = L.join("Mi24_Pit", parts)
    for ob in moving:
        if ob.parent is None:
            L.parent_keep(ob, cockpit)
    pilot = _crew("Mi24_Pilot", PILOT_SEAT, mats, hands_fwd=0.40, hands_y=0.20)
    gunner = _crew("DoorGunner_L", GUNNER_SEAT, mats, hands_fwd=0.38, hands_y=0.20)
    return [cockpit, pilot, gunner]


# --- instruments: panels with working gauges (needles move in the game via Gauge_* clips) -------------
# Each gauge needle is its own object under a pivot empty whose Z points out of the dial face, so a
# clip only turns it about local Z. HeliAnimator drives the clips (helicopter.gd sets their values).
GAUGE_CLIPS = []      # (object name, clip, [(frame, value)], euler index): built in build_clips


def _dial_image(kind):
    """256 px dial faces: 'arc' (300 deg scale), 'full' (360 deg), 'compass', 'clock', 'vsi'."""
    import numpy as np
    name = "Mi24_Dial_" + kind
    img = bpy.data.images.get(name)
    if img is not None:
        return img
    n = 256
    yy, xx = np.mgrid[0:n, 0:n]
    dx, dy = (xx + 0.5) / n * 2 - 1, (yy + 0.5) / n * 2 - 1
    r = np.hypot(dx, dy)
    th = np.degrees(np.arctan2(-dx, dy))            # degrees anticlockwise from straight up
    col = np.zeros((n, n, 4), dtype=np.float32)
    col[..., 3] = 1.0
    col[..., :3] = 0.03
    if kind in ("arc", "vsi"):
        lo, hi, major, minor = (-150, 150, 30, 10) if kind == "arc" else (-170, 170, 34, 17)
        on = (th >= lo) & (th <= hi)
    else:
        on = np.ones_like(th, dtype=bool)
        major, minor = (30, 6) if kind == "clock" else (30, 10)
    big = on & (r > 0.70) & (r < 0.92) & (np.abs((th + 720) % major - major / 2) > major / 2 - 2.2)
    small = on & (r > 0.80) & (r < 0.92) & (np.abs((th + 720) % minor - minor / 2) > minor / 2 - 1.1)
    col[big | small, :3] = 0.92
    if kind == "compass":
        # N mark: a red triangle at the top of the card, white letters' places as bars at E, S, W
        tri = (dy > 0.45) & (dy < 0.66) & (np.abs(dx) < (0.66 - dy) * 0.55)
        col[tri, :3] = (0.85, 0.15, 0.1)
        for a in (90, 180, 270):
            ca, sa = np.cos(np.radians(a)), np.sin(np.radians(a))
            u, v = dx * ca + dy * sa, -dx * sa + dy * ca
            col[(v > 0.48) & (v < 0.62) & (np.abs(u) < 0.04), :3] = 0.92
    if kind == "arc":
        col[(r > 0.93) & (r < 0.97) & (th > 90) & (th < 150), :3] = (0.8, 0.12, 0.1)    # red limit arc
    col[r > 0.985, :3] = 0.0
    img = bpy.data.images.new(name, n, n, alpha=False)
    img.pixels.foreach_set(col.ravel())
    img.pack()
    return img


def _dial_mat(kind):
    return L.material("Mi24_DialMat_" + kind, (0.05, 0.05, 0.05), 0.5, image=_dial_image(kind))


def _panel_frame(center, tilt_deg):
    """World matrix for a panel facing aft (towards the crew), tilted back by tilt_deg."""
    t = math.radians(tilt_deg)
    zax = L.D_dir(math.cos(t), math.sin(t)).normalized()       # out of the panel, towards the crew
    xax = Vector((1, 0, 0))                                      # the crew's right
    yax = zax.cross(xax).normalized()
    m = Matrix((xax, yax, zax)).transposed().to_4x4()
    m.translation = center
    return m


def _disc_verts(r, segs, z=0.0):
    return [Vector((r * math.cos(2 * math.pi * k / segs), r * math.sin(2 * math.pi * k / segs), z)) for k in range(segs)]


def _face(name, M, u, v, r, mat, z=0.004, segs=28):
    vs = [M @ (Vector((u, v, 0)) + p) for p in _disc_verts(r, segs, z)]
    ob = L.mesh_object(name, vs, [tuple(range(segs))], mat, smooth=False)
    uvl = ob.data.uv_layers.new(name="UVMap")
    for li, loop in enumerate(ob.data.loops):
        k = loop.vertex_index
        a = 2 * math.pi * k / segs
        uvl.data[li].uv = (0.5 + 0.5 * math.cos(a), 0.5 + 0.5 * math.sin(a))
    return ob


def _bezel(name, M, u, v, r, mats):
    # a short ring standing proud of the panel round the glass
    outer = [M @ (Vector((u, v, 0)) + p) for p in _disc_verts(r + 0.008, 24, 0.0)]
    top = [M @ (Vector((u, v, 0)) + p) for p in _disc_verts(r + 0.008, 24, 0.012)]
    inner = [M @ (Vector((u, v, 0)) + p) for p in _disc_verts(r, 24, 0.012)]
    vs = outer + top + inner
    faces = []
    for k in range(24):
        k1 = (k + 1) % 24
        faces.append((k, k1, 24 + k1, 24 + k))
        faces.append((24 + k, 24 + k1, 48 + k1, 48 + k))
    return L.mesh_object(name, vs, faces, mats["metal"], smooth=False)


def _needle(name, M, u, v, r, mats, angle_deg, clip=None, end_deg=None, length=0.82, width=0.006, mat=None):
    """A needle on its own pivot; clip turns it from angle_deg (value 0) to end_deg (value 1)."""
    piv = L.empty(name + "_Pivot", (0, 0, 0), size=0.02)
    piv.matrix_world = M @ Matrix.Translation(Vector((u, v, 0.009)))
    L_ = r * length
    vs = [Vector((-width, -0.15 * L_, 0)), Vector((width, -0.15 * L_, 0)), Vector((width * 0.4, L_, 0)), Vector((-width * 0.4, L_, 0))]
    hand = L.mesh_object(name + "_Hand", vs, [(0, 1, 2, 3)], mat or mats["needle"], smooth=False)
    hand.parent = piv
    hand.rotation_mode = 'XYZ'
    hand.rotation_euler = (0, 0, math.radians(angle_deg))
    if clip:
        GAUGE_CLIPS.append((hand.name, clip, [(1, math.radians(angle_deg)), (61, math.radians(end_deg))], 2))
    return [piv, hand]


def _adi(name, M, u, v, r, mats):
    """Attitude ball: sky above, earth below, a white horizon; pitch about X, roll about Z."""
    piv = L.empty(name + "_Pivot", (0, 0, 0), size=0.02)
    piv.matrix_world = M @ Matrix.Translation(Vector((u, v, -0.02)))
    ball = L.uv_sphere(name + "_Ball", Vector((0, 0, 0)), r * 0.98, 32, 16, mats["adi_sky"])
    me = ball.data
    me.materials.append(mats["adi_ground"])
    me.materials.append(mats["needle"])
    for p in me.polygons:
        cy = p.center.y
        p.material_index = 2 if abs(cy) < r * 0.04 else (0 if cy > 0 else 1)
    ball.parent = piv
    ball.matrix_parent_inverse.identity()
    ball.location = (0, 0, 0)
    ball.rotation_mode = 'XYZ'
    ball.rotation_euler = (0, 0, 0)
    GAUGE_CLIPS.append((ball.name, "Gauge_AttitudePitch", [(1, math.radians(-30)), (61, math.radians(30))], 0))
    GAUGE_CLIPS.append((ball.name, "Gauge_AttitudeRoll", [(1, math.radians(-60)), (61, math.radians(60))], 2))
    # fixed aircraft symbol in front of the ball
    sym = [M @ Vector((u + a, v + b, 0.012)) for a, b in ((-0.75 * r, 0.006), (-0.2 * r, 0.006), (-0.2 * r, -0.006), (-0.75 * r, -0.006),
                                                           (0.2 * r, 0.006), (0.75 * r, 0.006), (0.75 * r, -0.006), (0.2 * r, -0.006))]
    wing = L.mesh_object(name + "_Symbol", sym, [(0, 1, 2, 3), (4, 5, 6, 7)], mats["amber"], smooth=False)
    return [piv, ball, wing]


def _panel(prefix, M, w, h, gauges, mats, lights=8):
    """Panel slab with gauges. gauges: [(kind, u, v, r, clip or None, a0, a1)]. Returns
    (static meshes to join, moving objects)."""
    static, moving = [], []
    slab = [M @ Vector(p) for p in ((-w / 2, -h / 2, -0.03), (w / 2, -h / 2, -0.03), (w / 2, h / 2, -0.03), (-w / 2, h / 2, -0.03),
                                       (-w / 2, -h / 2, 0.0), (w / 2, -h / 2, 0.0), (w / 2, h / 2, 0.0), (-w / 2, h / 2, 0.0))]
    static.append(L.mesh_object(prefix + "_Slab", slab, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)],
                                mats["panel"], smooth=False))
    # glare shield: a hood over the top edge, towards the crew
    hood = [M @ Vector(p) for p in ((-w / 2 - 0.02, h / 2, 0.0), (w / 2 + 0.02, h / 2, 0.0), (w / 2 + 0.02, h / 2 + 0.01, 0.13),
                                       (-w / 2 - 0.02, h / 2 + 0.01, 0.13), (-w / 2 - 0.02, h / 2 + 0.035, 0.0), (w / 2 + 0.02, h / 2 + 0.035, 0.0),
                                       (w / 2 + 0.02, h / 2 + 0.035, 0.13), (-w / 2 - 0.02, h / 2 + 0.035, 0.13))]
    static.append(L.mesh_object(prefix + "_Hood", hood, [(0, 1, 2, 3), (4, 7, 6, 5), (3, 2, 6, 7), (0, 3, 7, 4), (1, 5, 6, 2)],
                                mats["panel"], smooth=False))
    for i, g in enumerate(gauges):
        kind, u, v, r, clip, a0, a1 = g
        tag = "%s_G%d" % (prefix, i)
        static.append(_bezel(tag + "_Bezel", M, u, v, r, mats))
        if kind == "adi":
            moving += _adi(tag, M, u, v, r, mats)
            continue
        if kind == "compass":
            # the card turns; a fixed lubber line on the bezel
            piv = L.empty(tag + "_Pivot", (0, 0, 0), size=0.02)
            piv.matrix_world = M @ Matrix.Translation(Vector((u, v, 0.004)))
            card = _face(tag + "_Card", Matrix.Identity(4), 0, 0, r, _dial_mat("compass"), z=0.0)
            card.parent = piv
            card.rotation_mode = 'XYZ'
            GAUGE_CLIPS.append((card.name, clip, [(1, 0.0), (61, 2 * math.pi)], 2))
            moving += [piv, card]
            moving += _needle(tag + "_Lubber", M, u, v, r, mats, 0.0, length=0.95, width=0.003, mat=mats["amber"])
            continue
        static.append(_face(tag + "_Face", M, u, v, r, _dial_mat(kind)))
        if kind == "clock":
            moving += _needle(tag + "_Min", M, u, v, r, mats, 0.0, clip, -360.0)
            moving += _needle(tag + "_Hour", M, u, v, r, mats, 0.0, clip, -30.0, length=0.55, width=0.008)
        else:
            moving += _needle(tag + "_N", M, u, v, r, mats, a0, clip, a1)
    # caution light strip along the bottom edge
    for k in range(lights):
        u = -w / 2 + 0.04 + k * (w - 0.08) / max(lights - 1, 1)
        m = mats["lamp_r"] if k % 4 == 0 else (mats["lamp_g"] if k % 3 == 0 else mats["amber"])
        c = M @ Vector((u, -h / 2 + 0.025, 0.006))
        b = L.box(prefix + "_Lamp%d" % k, c, (0.022, 0.012, 0.014), m)
        b.rotation_euler = M.to_euler()
        static.append(b)
    return static, moving


ARC = ("arc", -150 + 300, -150)          # (kind, angle at 0, angle at 1): value 0 at 7 o'clock, clockwise


def build_instruments(mats):
    """Pilot's and gunner's instrument panels. Returns (static meshes, moving objects)."""
    GAUGE_CLIPS.clear()
    px, py, ps = PILOT_SEAT
    Mp = _panel_frame(D(px - 0.70, py + 0.36, ps), 22.0)
    p_g = [
        ("adi", 0.0, 0.045, 0.058, None, 0, 0),
        ("arc", -0.135, 0.045, 0.046, "Gauge_Airspeed", 150, -150),
        ("full", 0.135, 0.045, 0.046, "Gauge_Altimeter", 0, -360),
        ("vsi", 0.245, 0.045, 0.040, "Gauge_VerticalSpeed", 260, -80),
        ("compass", 0.0, -0.085, 0.050, "Gauge_Heading", 0, 0),
        ("arc", -0.135, -0.085, 0.040, "Gauge_RadarAlt", 150, -150),
        ("clock", 0.245, -0.085, 0.034, "Gauge_Clock", 0, 0),
        ("arc", -0.245, 0.045, 0.036, None, 40, 0),        # engine rpm (static)
        ("arc", -0.245, -0.085, 0.036, None, -20, 0),      # gas temperature
        ("arc", 0.135, -0.085, 0.034, None, 75, 0),        # rotor rpm
    ]
    s1, m1 = _panel("Mi24_Pit_PPanel", Mp, 0.60, 0.25, p_g, mats)
    gx, gy, gs = GUNNER_SEAT
    Mg = _panel_frame(D(gx - 0.62, gy + 0.30, gs), 28.0)
    g_g = [
        ("adi", 0.0, 0.03, 0.040, None, 0, 0),
        ("arc", -0.10, 0.03, 0.036, "Gauge_Airspeed", 150, -150),
        ("full", 0.10, 0.03, 0.036, "Gauge_Altimeter", 0, -360),
        ("clock", -0.10, -0.055, 0.028, "Gauge_Clock", 0, 0),
        ("arc", 0.10, -0.055, 0.030, None, 10, 0),         # weapons bus voltage
    ]
    s2, m2 = _panel("Mi24_Pit_GPanel", Mg, 0.32, 0.18, g_g, mats, lights=5)
    # gunner's Falanga guidance sight (periscopic, to his right) and its control box with the thumb stick
    sight = [L.box("Mi24_Pit_AtgmSight", D(gx - 0.40, gy + 0.50, gs + 0.26), (0.13, 0.26, 0.18), mats["panel"], rot=(L.PITCH, 0, 0), bevel=0.01),
             L.cylinder("Mi24_Pit_AtgmEyecup", D(gx - 0.27, gy + 0.56, gs + 0.26), D(gx - 0.22, gy + 0.565, gs + 0.26), 0.035, 0.045, segs=14, mat=mats["seat"], cap=False),
             L.box("Mi24_Pit_AtgmBox", D(gx - 0.05, gy + 0.25, gs + 0.36), (0.16, 0.26, 0.10), mats["panel"], rot=(L.PITCH, 0, 0)),
             L.tube("Mi24_Pit_AtgmStick", [D(gx - 0.08, gy + 0.30, gs + 0.36), D(gx - 0.10, gy + 0.40, gs + 0.36)], 0.016, 8, mats["dark"])]
    # switch rows on the side consoles
    sw = []
    for (cx, cs, n) in ((2.3, 0.62, 9), (1.9, -0.62, 11)):
        for k in range(n):
            x = cx - 0.45 + k * 0.1
            sw.append(L.tube("Mi24_Pit_Sw%d_%d" % (int(cx * 10), k), [D(x, -0.14, cs), D(x - 0.01, -0.10, cs)], 0.006, 5, mats["metal"]))
            sw.append(L.box("Mi24_Pit_SwLamp%d_%d" % (int(cx * 10), k), D(x + 0.04, -0.135, cs), (0.02, 0.012, 0.01),
                            mats["amber"] if k % 2 else mats["lamp_g"]))
    return s1 + s2 + sight + sw, m1 + m2


# --- troop cabin ----------------------------------------------------------------------------------
CABIN_X = (4.00, 7.30)
# troop seats as the game places them (AircraftDef._mi24a seats, Godot frame)
CABIN_SEATS_GODOT = [(-0.17, 0.99, -1.58), (0.17, 0.99, -1.58), (-0.17, 0.97, -1.18), (0.17, 0.97, -1.18),
                     (-0.17, 0.94, -0.78), (0.17, 0.94, -0.78), (-0.17, 0.92, -0.38), (0.17, 0.92, -0.38)]


def build_cabin(mats):
    """Troop compartment: floor, back-to-back benches for eight, frames, ceiling, rear bulkhead,
    handrails and lights."""
    L.clear(["Mi24_Cabin_"])
    parts = []
    x0, x1 = CABIN_X
    seats = [L.model_to_drawing(Vector((gx, -gz, gy))) for gx, gy, gz in CABIN_SEATS_GODOT]
    fy = sum(y for _, y, _ in seats) / len(seats)          # floor height the game stands troops on
    # floor with rubber treads
    xs = [x0 + (x1 - x0) * i / 24 for i in range(25)]
    edge = [(x, hull_loft.half_width(x, fy) - 0.03) for x in xs]
    vs = [D(x, fy, w) for x, w in edge] + [D(x, fy, -w) for x, w in reversed(edge)]
    parts.append(L.mesh_object("Mi24_Cabin_Floor", vs, [tuple(range(len(vs)))], mats["floor"], smooth=False))
    for k in range(int((x1 - x0) / 0.22)):
        x = x0 + 0.1 + k * 0.22
        parts.append(L.box("Mi24_Cabin_Tread%d" % k, D(x, fy + 0.008, 0), (2 * (hull_loft.half_width(x, fy) - 0.12), 0.05, 0.012),
                           mats["seat"], rot=(L.PITCH, 0, 0)))
    # benches: a centre backrest, seat pans either side, tube legs
    sx0 = min(x for x, _, _ in seats) - 0.25
    sx1 = max(x for x, _, _ in seats) + 0.25
    seat_h = 0.43
    parts.append(L.box("Mi24_Cabin_Backrest", D((sx0 + sx1) / 2, fy + 0.72, 0), (0.05, sx1 - sx0, 0.55), mats["canvas"], rot=(L.PITCH, 0, 0), bevel=0.01))
    parts.append(L.box("Mi24_Cabin_Spine", D((sx0 + sx1) / 2, fy + 0.22, 0), (0.06, sx1 - sx0, 0.44), mats["interior"], rot=(L.PITCH, 0, 0)))
    for side in (1, -1):
        parts.append(L.box("Mi24_Cabin_Pan%d" % side, D((sx0 + sx1) / 2, fy + seat_h, side * 0.27), (0.38, sx1 - sx0, 0.05), mats["canvas"],
                           rot=(L.PITCH, 0, 0), bevel=0.01))
        for k, (x, _, _) in enumerate(seats[::2]):
            parts.append(L.tube("Mi24_Cabin_Leg%d_%d" % (side, k), [D(x, fy, side * 0.42), D(x, fy + seat_h - 0.03, side * 0.42)], 0.015, 6, mats["metal"]))
        for k, (x, _, _) in enumerate(seats[::2]):
            # one cushion and one back pad per place, so the bench reads as eight seats
            parts.append(L.box("Mi24_Cabin_Cushion%d_%d" % (side, k), D(x, fy + seat_h + 0.04, side * 0.27), (0.34, 0.34, 0.05), mats["cushion"],
                               rot=(L.PITCH, 0, 0), bevel=0.015))
            parts.append(L.box("Mi24_Cabin_Pad%d_%d" % (side, k), D(x, fy + 0.78, side * 0.05), (0.04, 0.34, 0.36), mats["cushion"],
                               rot=(L.PITCH, 0, 0), bevel=0.012))
    # frames round the walls and a flat ceiling
    ceil = 0.86
    for k in range(8):
        x = x0 + 0.15 + k * (x1 - x0 - 0.3) / 7
        ring = [(y, sv) for (y, sv) in hull_loft.ring(x, 32) if fy < y < ceil]
        for side in (1, -1):
            pts = sorted([(y, sv) for (y, sv) in ring if sv > 0.05], key=lambda t: t[0])
            if len(pts) >= 2:
                parts.append(L.tube("Mi24_Cabin_Frame%d_%d" % (k, side), [D(x, y, side * (w - 0.04)) for y, w in pts], 0.025, 5, mats["interior"]))
    cw = hull_loft.half_width((x0 + x1) / 2, ceil) - 0.04
    parts.append(L.box("Mi24_Cabin_Ceiling", D((x0 + x1) / 2, ceil, 0), (2 * cw, x1 - x0, 0.03), mats["interior"], rot=(L.PITCH, 0, 0)))
    for side in (1, -1):
        parts.append(L.tube("Mi24_Cabin_Rail%d" % side, [D(x0 + 0.2, ceil - 0.08, side * 0.35), D(x1 - 0.2, ceil - 0.08, side * 0.35)], 0.014, 6, mats["metal"]))
    for k, x in enumerate((x0 + 0.9, x1 - 0.9)):
        parts.append(L.box("Mi24_Cabin_Light%d" % k, D(x, ceil - 0.02, 0), (0.18, 0.10, 0.03), mats["lamp_w"], rot=(L.PITCH, 0, 0)))
    # rear bulkhead with a first-aid box and an extinguisher
    ring = hull_loft.ring(x1, 24)
    vs = [D(x1, y * 0.97, sv * 0.95) for (y, sv) in ring]
    parts.append(L.mesh_object("Mi24_Cabin_RearWall", vs, [tuple(range(len(vs)))], mats["interior"], smooth=False))
    parts.append(L.box("Mi24_Cabin_FirstAid", D(x1 - 0.06, 0.35, 0.45), (0.25, 0.08, 0.18), mats["helmet"], rot=(L.PITCH, 0, 0)))
    parts.append(L.cylinder("Mi24_Cabin_Ext", D(x1 - 0.1, fy + 0.15, -0.55), D(x1 - 0.1, fy + 0.62, -0.55), 0.06, segs=12, mat=mats["red"]))
    return L.join("Mi24_Cabin_Interior", parts)


# --- nose gun: A-12.7 on the NUV-1 flexible mount ------------------------------------------------------
GUN_PIVOT = (0.22, -0.80, 0.0)    # NUV-1 ball under the chin, as on the real Mi-24A


def build_nose_gun(mats):
    """Hierarchy the game's DoorGunner reads: DoorGun_Mount_L > DoorGun_Yaw_L (turns about Z) >
    DoorGun_Pitch_L (tilts about X) > gun meshes and DoorGun_Flash_L. Barrel along +Y."""
    L.clear(["DoorGun_", "Mi24_GunBlister"])
    p = D(*GUN_PIVOT)
    mount = L.empty("DoorGun_Mount_L", p, size=0.15)
    yaw = L.empty("DoorGun_Yaw_L", (0, 0, 0), mount, size=0.12)
    pitch = L.empty("DoorGun_Pitch_L", (0, 0, 0), yaw, size=0.1)
    for k, v in (("yaw_min_deg", -60.0), ("yaw_max_deg", 60.0), ("pitch_min_deg", -40.0), ("pitch_max_deg", 15.0)):
        yaw[k] = v
    o = Vector((0, 0, 0))
    # the fixed blister the ball turns in, part of the airframe
    blister = L.uv_sphere("Mi24_GunBlister", p + Vector((0, -0.05, 0.02)), 0.20, 20, 10, mats["skin"], scale=(1.0, 1.35, 0.75))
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
    return [mount, yaw, pitch, gun, flash, blister]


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
    # angle from straight up, so one point stands upright
    ang = np.arctan2(X - cx, Y - cy)
    rad = np.hypot(X - cx, Y - cy)
    sector = 2 * np.pi / 5
    a = np.mod(ang, sector)
    t = np.minimum(a, sector - a)              # angle from the nearest point
    beta = sector / 2

    def star_r(Ro):
        # the edge from a point (Ro, 0) to the notch (0.382 Ro, beta), in polar form
        ri = 0.382 * Ro
        return Ro * ri * np.sin(beta) / (ri * np.sin(beta - t) + Ro * np.sin(t))
    col[rad < star_r(R + 0.05)] = (0.9, 0.9, 0.88)
    col[rad < star_r(R)] = (0.65, 0.05, 0.04)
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
    # landing gear: 0 down and locked, 1 up. Legs turn about the lateral (model X) axis.
    _clip(bpy.data.objects["Mi24_GearNose"], "Gear_Retract", [(1, 0.0), (61, GEAR_UP_NOSE)], index=0, interp='BEZIER')
    # main legs swing up, back and in, so the wheels end in the sponson fairings beside the cabin
    mx, my, mr = L.MAIN_WHEEL
    for sfx, side in (("L", -1), ("R", 1)):
        ob = bpy.data.objects["Mi24_GearMain_" + sfx]
        hinge = D(MAIN_HINGE[0], MAIN_HINGE[1], side * MAIN_HINGE[2])
        v = D(mx, my, side * L.TRACK) - hinge
        t = D(*MAIN_STOWED[:2], side * MAIN_STOWED[2]) - hinge
        t = t.normalized() * v.length
        q = v.rotation_difference(t)
        ob.rotation_mode = 'QUATERNION'
        ob.rotation_quaternion = (1, 0, 0, 0)
        _clip(ob, "Gear_Retract", [(1, (1.0, 0.0, 0.0, 0.0)), (61, tuple(q))], path="rotation_quaternion", interp='BEZIER')
    for name, clip, keys, idx in GAUGE_CLIPS:
        _clip(bpy.data.objects[name], clip, keys, index=idx)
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
    build_cabin(m)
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

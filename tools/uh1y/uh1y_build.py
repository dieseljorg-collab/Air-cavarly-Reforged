"""UH-1Y Venom build steps. exec() this file inside Blender after uh1y_lib.py (see build_all.py),
then call the step functions. Each step deletes and rebuilds only its own objects.

Every number below is read off the person's three-view (tools/uh1y/README.md says how): the
drawing frame is x aft from the nose tip, y up, s starboard, in metres."""
import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

L = uh1y_lib  # noqa: F821  (set by build_all.py)
D = L.D
COL = "UH1Y"

REF_DIR = os.environ.get("UH1Y_REF_DIR", r"C:\Users\diesel\Documents\AirCavalryReforged\uh1y_ref")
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


# crops of bell-uh-1y.jpg (tools/uh1y/make_refs.py writes them): (x0, y0, x1, y1) in sheet px
SIDE_CROP = (0, 0, 1900, 700)        # x = (px - 379.5) / PPM, y = (650 - py) / PPM
TOP_CROP = (0, 700, 1900, 1275)      # x = (px - 381) / PPM, s = (939 - py) / PPM
FRONT_CROP = (1940, 160, 2340, 690)  # s = -(px - 2096.6) / PPM, z = (676 - py) / PPM - FRONT_DZ
FRONT_DZ = 0.52


def build_refs():
    x0, y0, x1, y1 = SIDE_CROP
    w, h = (x1 - x0) / PPM, (y1 - y0) / PPM
    cx, cy = ((x0 + x1) / 2 - 379.5) / PPM, (650 - (y0 + y1) / 2) / PPM
    _ref_empty("REF_Side", os.path.join(REF_DIR, "ref_side.png"), D(cx, cy, -3.0), L.D_dir(-1, 0), L.D_dir(0, 1), w)
    x0, y0, x1, y1 = TOP_CROP
    cx, cs = ((x0 + x1) / 2 - 381) / PPM, (939 - (y0 + y1) / 2) / PPM
    _ref_empty("REF_Top", os.path.join(REF_DIR, "ref_top.png"), D(cx, -0.6, cs), L.D_dir(-1, 0), L.D_dir(0, 0, 1), (x1 - x0) / PPM)
    x0, y0, x1, y1 = FRONT_CROP
    cs, cz = -((x0 + x1) / 2 - 2096.6) / PPM, (676 - (y0 + y1) / 2) / PPM - FRONT_DZ
    _ref_empty("REF_Front", os.path.join(REF_DIR, "ref_front.png"), Vector((cs, 12.0, cz)), Vector((-1, 0, 0)),
               Vector((0, 0, 1)), (x1 - x0) / PPM)
    col = bpy.data.collections.get("Reference")
    if col:
        col.hide_render = True


# --- materials -----------------------------------------------------------------------------------

def mats():
    return {
        # USMC gunship grey (FS 36118-ish), dark interior, green-tinted roof windows
        "skin": L.material("UH1Y_Skin", (0.20, 0.215, 0.225), 0.62),
        "glass": L.material("UH1Y_Glass", (0.50, 0.58, 0.62), 0.05, alpha=0.22),
        "glass_green": L.material("UH1Y_GlassGreen", (0.25, 0.55, 0.42), 0.05, alpha=0.45),
        "frame": L.material("UH1Y_Frame", (0.12, 0.125, 0.13), 0.55),
        "dark": L.material("UH1Y_Dark", (0.035, 0.035, 0.037), 0.8),
        "metal": L.material("UH1Y_Metal", (0.42, 0.42, 0.43), 0.4, 0.8),
        "steel": L.material("UH1Y_Steel", (0.28, 0.28, 0.29), 0.35, 0.9),
        "interior": L.material("UH1Y_Interior", (0.17, 0.18, 0.17), 0.85),
        "blade": L.material("UH1Y_Blade", (0.09, 0.095, 0.10), 0.6),
        "blade_tip": L.material("UH1Y_BladeTip", (0.75, 0.72, 0.62), 0.5),
        "seat": L.material("UH1Y_Seat", (0.07, 0.07, 0.065), 0.8),
        "flight_suit": L.material("UH1Y_FlightSuit", (0.28, 0.29, 0.20), 0.9),
        "helmet": L.material("UH1Y_Helmet", (0.22, 0.23, 0.20), 0.5),
        "skin_face": L.material("UH1Y_Face", (0.70, 0.52, 0.42), 0.7),
        "panel": L.material("UH1Y_Panel", (0.05, 0.055, 0.06), 0.7),
        "screen": L.material("UH1Y_Screen", (0.05, 0.08, 0.06), 0.3, emission=(0.02, 0.08, 0.04)),
        "duct": L.material("UH1Y_Duct", (0.10, 0.10, 0.10), 0.6, 0.3),
        "exhaust": L.material("UH1Y_Exhaust", (0.16, 0.14, 0.12), 0.5, 0.6),
        "floor": L.material("UH1Y_Floor", (0.10, 0.105, 0.10), 0.9),
        "canvas": L.material("UH1Y_Canvas", (0.30, 0.29, 0.20), 0.95),
        "sling": L.material("UH1Y_Sling", (0.20, 0.13, 0.08), 0.85),
        "strap": L.material("UH1Y_Strap", (0.80, 0.80, 0.76), 0.6),
        "pod": L.material("UH1Y_Pod", (0.24, 0.26, 0.22), 0.55, 0.2),
        "flir": L.material("UH1Y_Flir", (0.30, 0.31, 0.32), 0.45, 0.3),
        "lens": L.material("UH1Y_Lens", (0.08, 0.05, 0.12), 0.05, 0.6),
        "stencil": L.material("UH1Y_Stencil", (0.05, 0.05, 0.05), 0.7),
        "needle": L.material("UH1Y_Needle", (0.95, 0.95, 0.9), 0.4, emission=(0.35, 0.35, 0.33)),
        "flash": L.material("UH1Y_Flash", (1.0, 0.75, 0.3), 0.5, emission=(1.0, 0.6, 0.2)),
        "light_red": L.material("UH1Y_NavRed", (0.8, 0.05, 0.05), 0.3, emission=(1.0, 0.0, 0.0)),
        "light_green": L.material("UH1Y_NavGreen", (0.05, 0.8, 0.1), 0.3, emission=(0.0, 1.0, 0.0)),
        "light_white": L.material("UH1Y_NavWhite", (0.9, 0.9, 0.9), 0.3, emission=(1.0, 1.0, 1.0)),
    }


# --- hull ----------------------------------------------------------------------------------------
# (x, y_bottom, y_widest, y_top, half_width, n_top, n_bottom), drawing frame. Top and bottom lines
# from column scans of the side view, widths from the top and front views. x 0.9-1.5 is the
# windscreen, which on the drawing rises in a straight line from the nose top to the roof.
HULL = [
    (0.00, 1.17, 1.20, 1.23, 0.08, 2.4, 2.4),
    (0.04, 1.07, 1.20, 1.31, 0.32, 2.6, 2.6),
    (0.10, 0.99, 1.22, 1.39, 0.47, 2.8, 2.9),
    (0.20, 0.93, 1.24, 1.47, 0.60, 3.0, 3.2),
    (0.35, 0.88, 1.27, 1.56, 0.73, 3.2, 3.4),
    (0.55, 0.84, 1.30, 1.65, 0.83, 3.4, 3.5),
    (0.75, 0.81, 1.33, 1.72, 0.90, 3.6, 3.6),
    (0.92, 0.79, 1.36, 1.77, 0.95, 3.8, 3.6),
    (1.10, 0.77, 1.40, 2.04, 0.99, 4.0, 3.6),
    (1.30, 0.75, 1.45, 2.31, 1.03, 4.5, 3.6),
    (1.50, 0.72, 1.50, 2.56, 1.06, 5.0, 3.6),
    (1.70, 0.70, 1.53, 2.60, 1.08, 5.5, 3.6),
    (2.00, 0.68, 1.55, 2.58, 1.10, 6.0, 3.6),
    (2.40, 0.67, 1.56, 2.50, 1.11, 6.5, 3.6),
    (3.00, 0.66, 1.56, 2.49, 1.12, 6.5, 3.6),
    (5.00, 0.68, 1.56, 2.49, 1.12, 6.5, 3.6),
    (5.40, 0.73, 1.58, 2.48, 1.12, 6.5, 3.5),
    (6.00, 0.85, 1.62, 2.42, 1.11, 5.5, 3.3),
    (6.40, 0.95, 1.66, 2.37, 1.08, 4.6, 3.1),
    (6.80, 1.06, 1.72, 2.32, 0.92, 3.8, 2.9),
    (7.20, 1.18, 1.78, 2.29, 0.66, 3.0, 2.6),
    (7.60, 1.26, 1.82, 2.28, 0.46, 2.6, 2.4),
    (8.00, 1.31, 1.84, 2.29, 0.36, 2.4, 2.3),
    (10.00, 1.58, 2.02, 2.47, 0.29, 2.3, 2.2),
    (12.00, 2.03, 2.30, 2.60, 0.22, 2.2, 2.2),
    (12.75, 2.22, 2.42, 2.62, 0.18, 2.2, 2.2),
]
hull_loft = L.Loft(HULL)


def hull_xs():
    xs = [0.0, 0.01, 0.025, 0.045, 0.07, 0.10, 0.14, 0.19, 0.25, 0.32]
    x = 0.40
    while x < 2.6:
        xs.append(round(x, 3))
        x += 0.06
    while x < 8.2:
        xs.append(round(x, 3))
        x += 0.12
    while x < 12.75:
        xs.append(round(x, 3))
        x += 0.3
    xs.append(12.75)
    return xs


def build_hull(m):
    L.clear(["UH1Y_Hull"])
    return L.loft_mesh("UH1Y_Hull", hull_loft, hull_xs(), 28, mat=m["skin"])


# --- transmission fairing ("doghouse"), engine deck, intakes, exhausts -------------------------------
DOGHOUSE = [
    (2.15, 2.30, 2.44, 2.50, 0.36, 2.6, 2.0),
    (2.40, 2.30, 2.50, 2.66, 0.50, 2.8, 2.0),
    (2.80, 2.30, 2.55, 2.80, 0.55, 3.0, 2.0),
    (3.20, 2.30, 2.60, 2.92, 0.55, 3.0, 2.0),
    (3.50, 2.30, 2.70, 3.12, 0.48, 5.0, 2.0),
    (3.80, 2.30, 2.85, 3.50, 0.44, 6.0, 2.0),
    (4.05, 2.30, 2.95, 3.80, 0.42, 6.0, 2.0),
    (4.30, 2.30, 3.00, 3.92, 0.42, 6.0, 2.0),
    (5.00, 2.30, 3.00, 3.92, 0.42, 6.0, 2.0),
    (5.30, 2.30, 3.00, 3.84, 0.43, 4.0, 2.0),
    (5.60, 2.30, 2.95, 3.60, 0.42, 3.4, 2.0),
    (5.85, 2.30, 2.90, 3.36, 0.30, 2.6, 2.0),
]
doghouse_loft = L.Loft(DOGHOUSE)
ENGINE_DECK = [
    (3.45, 2.30, 2.78, 3.06, 0.97, 3.0, 3.0),
    (3.70, 2.30, 2.80, 3.12, 1.00, 3.2, 3.0),
    (4.40, 2.30, 2.82, 3.22, 1.00, 3.4, 3.0),
    (5.00, 2.30, 2.85, 3.38, 1.00, 3.6, 3.0),
    (5.50, 2.30, 2.86, 3.50, 1.00, 3.8, 3.0),
    (6.20, 2.28, 2.86, 3.55, 0.96, 3.8, 3.0),
    (6.70, 2.25, 2.82, 3.33, 0.80, 3.4, 2.8),
    (7.10, 2.22, 2.76, 3.06, 0.60, 3.0, 2.6),
    (7.45, 2.22, 2.74, 2.95, 0.44, 2.6, 2.4),
]
deck_loft = L.Loft(ENGINE_DECK)
INTAKE = dict(x=3.42, y=2.88, s=0.72, r=0.21, tall=1.28)     # front view: two round intakes beside the doghouse
EXHAUST = [(6.95, 2.90, 0.58), (7.35, 2.93, 0.82), (7.72, 2.97, 0.98)]


def build_deck(m):
    L.clear(["UH1Y_Doghouse", "UH1Y_Deck", "UH1Y_Intake", "UH1Y_Exhaust"])
    xs = [2.15 + i * 0.05 for i in range(75)]
    dog = L.loft_mesh("UH1Y_Doghouse", doghouse_loft, xs, 16, mat=m["skin"])
    xs = [3.45 + i * 0.05 for i in range(81)]
    deck = L.loft_mesh("UH1Y_Deck", deck_loft, xs, 18, mat=m["skin"])
    parts = [dog, deck]
    I = INTAKE
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        # an upright oval opening with a rounded lip; the duct runs back dark into the cowl
        def oval(x, r, k=24):
            return [D(x, I["y"] + I["tall"] * r * math.cos(2 * math.pi * j / k), side * (I["s"] + r * math.sin(2 * math.pi * j / k)))
                    for j in range(k)]
        rings = [oval(I["x"] - 0.02, I["r"] + 0.05), oval(I["x"], I["r"] + 0.03), oval(I["x"] + 0.01, I["r"]),
                 oval(I["x"] + 0.12, I["r"] - 0.01), oval(I["x"] + 0.45, I["r"] - 0.03)]
        verts, faces = [], []
        for ri, ring in enumerate(rings):
            verts += ring
        n = 24
        for ri in range(len(rings) - 1):
            for j in range(n):
                faces.append((ri * n + j, ri * n + (j + 1) % n, (ri + 1) * n + (j + 1) % n, (ri + 1) * n + j))
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
        lip = _mesh("UH1Y_IntakeLip_" + sfx, verts, faces, m["skin"])
        lip.data.materials.append(m["dark"])
        for k, poly in enumerate(lip.data.polygons):
            if k >= 2 * n:
                poly.material_index = 1
        L.fix_normals(lip)
        parts.append(L.join("UH1Y_Intake_" + sfx, [lip]))
        # exhaust: the T700's pipe turns out of the deck and back, oval exit
        p = [D(x, y, side * s) for (x, y, s) in EXHAUST]
        ex = tube("UH1Y_Exhaust_" + sfx, p, 0.21, 20, m["exhaust"], cap=False, radii=[0.20, 0.21, 0.22])
        ex_in = tube("UH1Y_ExhaustIn_" + sfx, [p[1], p[2] - (p[2] - p[1]).normalized() * 0.01], 0.195, 20, m["dark"], cap=True)
        parts += [ex, ex_in]
    return parts


# --- tail: fin, synchronised elevator, tail skid, tail rotor gearbox ----------------------------------
TAIL_ROTOR = dict(x=13.30, y=3.95, s=-0.58, r=1.485)    # 9 ft 9 in, on the port side


def build_tail(m):
    L.clear(["UH1Y_Fin", "UH1Y_Elevator", "UH1Y_TailSkid", "UH1Y_TailGearbox", "UH1Y_IntGearbox"])
    lat = Vector((1, 0, 0))
    secs = []
    for (y, le, te) in ((2.40, 11.78, 12.95), (3.20, 12.48, 13.38), (4.18, 13.12, 13.68)):
        a, b = D(le, y), D(te, y)
        secs.append((a, b - a, lat, (b - a).length, 0.14))
    fin = L.wing_mesh("UH1Y_Fin", secs, m["skin"], col=COL)
    tg = sphere("UH1Y_TailGearbox", D(TAIL_ROTOR["x"] + 0.02, TAIL_ROTOR["y"], -0.16), 0.17, 16, 8, m["skin"], scale=(1.2, 1.6, 1.3))
    ig = sphere("UH1Y_IntGearbox", D(12.25, 2.62, 0.0), 0.15, 14, 8, m["skin"], scale=(0.9, 1.8, 0.8))
    sec = []
    for s in (-1.52, 0.0, 1.52):          # top view: root chord 0.81 (2 ft 8 in), LE swept, 5 ft half span
        le = D(12.02 + abs(s) * 0.17, 2.38, s)
        chord = 0.81 - abs(s) * 0.12
        sec.append((le, L.D_dir(1, 0), L.D_dir(0, 1), chord, 0.13))
    elev = L.wing_mesh("UH1Y_Elevator", sec, m["skin"], col=COL)
    # end plates on the elevator tips
    plates = [fbox("UH1Y_ElevatorTip%d" % k, 12.48, 2.38, sd * 1.52, (0.02, 0.36, 0.16), m["skin"], bevel=0.005) for k, sd in enumerate((1, -1))]
    skid = tube("UH1Y_TailSkid", [D(12.20, 2.17), D(12.9, 2.08), D(13.5, 2.02), D(13.78, 2.06)], 0.035, 10,
                m["steel"], radii=[0.05, 0.04, 0.035, 0.03])
    return [fin, tg, ig, elev, skid] + plates


# --- skid landing gear ------------------------------------------------------------------------------
SKID_X = (2.05, 5.75)        # straight part of the skid tube
CROSS_X = (2.55, 5.05)       # front and rear cross tubes


def build_skids(m):
    L.clear(["UH1Y_Skid", "UH1Y_Cross", "UH1Y_Step"])
    parts = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        s = side * L.SKID_TRACK
        pts = []
        for k in range(7):       # upturned toe
            a = math.radians(90 - 15 * k)
            pts.append(D(SKID_X[0] - 0.30 * math.cos(a) + 0.0, L.ground_y(SKID_X[0]) + 0.05 + 0.33 * (1 - math.sin(a)), s))
        pts.reverse()
        pts = [D(SKID_X[0] - 0.32, L.ground_y(SKID_X[0]) + 0.42, s)] + pts
        x = SKID_X[0] + 0.2
        while x < SKID_X[1]:
            pts.append(D(x, L.ground_y(x) + 0.05, s))
            x += 0.4
        pts.append(D(SKID_X[1], L.ground_y(SKID_X[1]) + 0.05, s))
        parts.append(tube("UH1Y_Skid_" + sfx, pts, 0.05, 12, m["steel"]))
        # skid shoes (wear plates) and the boarding step on the front cross tube
        parts.append(fbox("UH1Y_Step_" + sfx, CROSS_X[0] + 0.45, L.ground_y(CROSS_X[0] + 0.45) + 0.30, side * 1.22,
                          (0.18, 0.45, 0.03), m["steel"]))
    for k, xc in enumerate(CROSS_X):
        top = 0.43 if k == 0 else 0.30
        prof = [(1.295, 0.06), (1.275, 0.13), (1.225, 0.21), (1.15, 0.29), (1.03, 0.36), (0.88, 0.41), (0.70, 0.43), (0.35, 0.44), (0.0, 0.44)]
        prof = [(s, y * top / 0.44) for (s, y) in prof]
        pts = [D(xc, L.ground_y(xc) + y, -s) for (s, y) in prof] + [D(xc, L.ground_y(xc) + y, s) for (s, y) in reversed(prof[:-1])]
        parts.append(tube("UH1Y_Cross_%d" % k, pts, 0.055, 12, m["steel"]))
        # saddles clamping the cross tube to the belly
        for side in (1, -1):
            parts.append(fbox("UH1Y_CrossSaddle_%d%d" % (k, side), xc, L.ground_y(xc) + top + 0.07, side * 0.62,
                              (0.16, 0.16, 0.16), m["skin"], bevel=0.02))
    return parts


# --- rotors -----------------------------------------------------------------------------------------
MAIN_R = 7.44          # 48 ft 10 in disc
BLADE_CHORD = 0.58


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


def build_rotors(m):
    L.clear(["UH1Y_MainRotor", "UH1Y_Mast", "UH1Y_Swash", "UH1Y_TailRotor", "Blade_", "TailBlade_", "UH1Y_Hub", "UH1Y_TailHub"])
    hz = L.HUB.z
    rotor = L.empty("UH1Y_MainRotor", (0, 0, hz), col=COL, size=1.0)
    parts = []
    mast = cyl("UH1Y_Mast", D(L.X_MAST, 3.70), Vector((0, 0, hz + 0.25)), 0.09, segs=16, mat=m["metal"])
    swash = cyl("UH1Y_Swash", Vector((0, 0, hz - 0.42)), Vector((0, 0, hz - 0.36)), 0.30, segs=24, mat=m["steel"])
    for k in range(4):
        a = k * math.pi / 2
        b = _blade("Blade_%d" % (k + 1), 0.95, MAIN_R, BLADE_CHORD, m, droop=0.18)
        b.parent = rotor
        b.location = (0, 0, 0)
        b.rotation_euler = (0, 0, a)
        # composite yoke arm (the hingeless rotor's flexbeam), blade grip and pitch horn
        arm = box("UH1Y_HubArm_%d" % k, (0, 0, 0), (1.0, 0.16, 0.07), m["dark"], bevel=0.01)
        arm.data.transform(Matrix.Translation((0.5, 0, 0)))
        grip = box("UH1Y_HubGrip_%d" % k, (0, 0, 0), (0.55, 0.20, 0.13), m["metal"], bevel=0.02)
        grip.data.transform(Matrix.Translation((0.95, 0, 0)))
        damper = cyl("UH1Y_HubDamper_%d" % k, Vector((0.35, 0.16, 0.0)), Vector((0.95, 0.12, 0.0)), 0.045, segs=10, mat=m["steel"])
        horn = box("UH1Y_HubHorn_%d" % k, (0, 0, 0), (0.06, 0.22, 0.05), m["steel"])
        horn.data.transform(Matrix.Translation((0.78, -0.16, -0.04)))
        link = cyl("UH1Y_HubLink_%d" % k, Vector((0.80, -0.25, -0.05)), Vector((0.30 * 1.0, -0.25, -0.38)), 0.018, segs=8, mat=m["steel"])
        hub_bits = L.join("UH1Y_HubBits_%d" % k, [arm, grip, damper, horn, link])
        hub_bits.parent = rotor
        hub_bits.rotation_euler = (0, 0, a)
        parts.append(hub_bits)
    cap = cyl("UH1Y_HubCap", Vector((0, 0, -0.08)), Vector((0, 0, 0.16)), 0.26, 0.20, segs=24, mat=m["metal"])
    cap.parent = rotor
    cap.location = (0, 0, 0)
    # the yoke halves (two stacked flexbeams) and the mast nut
    yoke = cyl("UH1Y_HubNut", Vector((0, 0, 0.16)), Vector((0, 0, 0.26)), 0.10, 0.07, segs=16, mat=m["steel"])
    yoke.parent = rotor
    # tail rotor: four blades in two teetering pairs, stacked
    T = TAIL_ROTOR
    tc = D(T["x"], T["y"], T["s"])
    trot = L.empty("UH1Y_TailRotor", tc, col=COL, size=0.4)
    tparts = []
    for k in range(4):
        pair = k % 2
        a = k * math.pi / 2
        bl = _tail_blade("TailBlade_%d" % (k + 1), m)
        bl.parent = trot
        bl.location = (-0.06 * pair, 0, 0)
        bl.rotation_euler = (a, 0, 0)
    th = cyl("UH1Y_TailHub", Vector((0.08, 0, 0)), Vector((-0.16, 0, 0)), 0.09, segs=16, mat=m["metal"])
    th.parent = trot
    shaft = cyl("UH1Y_TailShaft", D(T["x"], T["y"], -0.05), tc, 0.04, segs=12, mat=m["steel"])
    return [rotor, mast, swash, trot, shaft]


def _tail_blade(name, m):
    """Tail blade along local +Z from the tail hub (spins about X), chord along Y."""
    secs = []
    r0, r1, c = 0.18, TAIL_ROTOR["r"], 0.25
    for i in range(6):
        r = r0 + (r1 - r0) * i / 5
        cc = c if r > 0.4 else c * 0.7
        le = Vector((0, cc * 0.3, r))
        secs.append((le, Vector((0, -1, 0)), Vector((1, 0, 0)), cc, 0.11))
    return L.wing_mesh(name, secs, m["blade"], col=COL)


# --- glazing: windscreen, roof windows, door and cabin windows --------------------------------------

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


# side view outlines (x, y)
WINDSCREEN = [(0.90, 1.74), (1.47, 2.57), (1.58, 2.44), (1.14, 1.53)]
PILOT_DOOR = [(1.16, 1.00), (1.16, 1.50), (1.63, 2.37), (2.10, 2.37), (2.10, 1.00)]
PILOT_DOOR_UP = [(1.25, 1.57), (1.66, 2.31), (2.05, 2.31), (2.05, 1.57)]
PILOT_DOOR_LOW = [(1.21, 1.06), (1.21, 1.46), (2.05, 1.46), (2.05, 1.06)]
HINGED_PANEL = [(2.94, 1.01), (2.94, 2.30), (3.40, 2.30), (3.40, 1.01)]
HINGED_WIN = [(3.00, 1.53), (3.00, 2.10), (3.31, 2.10), (3.31, 1.53)]
CABIN_DOOR = [(3.40, 1.01), (3.40, 2.30), (5.33, 2.30), (5.33, 1.01)]
CABIN_WINS = [[(3.59, 1.53), (3.59, 2.10), (4.30, 2.10), (4.30, 1.53)],
              [(4.49, 1.53), (4.49, 2.10), (5.15, 2.10), (5.15, 1.53)]]
DOOR_SLIDE = 1.62           # the cabin door runs back this far on its rails


def roof_windows():
    """The two green-tinted overhead windows (top view x, s)."""
    out = {}
    for side in (1, -1):
        out["Roof_" + ("R" if side > 0 else "L")] = rounded([(1.62, side * 0.10), (1.62, side * 0.80), (2.08, side * 0.84), (2.08, side * 0.10)], 0.07)
    return out


def _side_prism(name, poly, side, depth=(0.3, 1.6)):
    return L.prism(name, [D(x, y, side * depth[0]) for (x, y) in poly], D(0, 0, side * depth[0]), D(0, 0, side * depth[1]), col=COL)


def _through_prism(name, poly):
    return L.prism(name, [D(x, y, -1.6) for (x, y) in poly], D(0, 0, -1.6), D(0, 0, 1.6), col=COL)


def _closed_hull():
    return L.loft_mesh("TMP_HullSolid", hull_loft, hull_xs(), 28)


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


def build_glazing_and_doors(m):
    """Shell the hull, cut the windscreen, roof windows, the pilot doors and the cabin doors
    out of it. Doors are their own skin panels with their windows; their origins sit on the hinge
    (pilot doors) or ride the rails (cabin doors)."""
    L.clear(["UH1Y_Glass", "UH1Y_PilotDoor", "UH1Y_CabinDoor", "UH1Y_HingedPanel", "UH1Y_Frame", "TMP_", "CUT_"])
    hull = bpy.data.objects["UH1Y_Hull"]
    solid = _closed_hull()
    if len(hull.data.materials) < 2:
        hull.data.materials.append(m["interior"])
    sol = hull.modifiers.new("shell", 'SOLIDIFY')
    sol.thickness = 0.03
    sol.offset = -1.0
    sol.material_offset = 1
    sol.use_even_offset = True
    L.apply_mods(hull)
    glass, frames, out = [], [], []

    # windscreen: one cutter through both sides, the centre post left as a bar
    cut = _through_prism("CUT_Wind", rounded(WINDSCREEN, 0.05))
    L.boolean(hull, cut, 'DIFFERENCE')
    cut = _through_prism("CUT_Wind", rounded(WINDSCREEN, 0.05))
    glass.append(_surface_piece("UH1Y_Glass_Windscreen", solid, cut, m["glass"], sink=0.01))
    bpy.data.objects.remove(cut, do_unlink=True)
    post = [D(x, y, 0) for (x, y) in ((0.90, 1.79), (1.19, 2.20), (1.47, 2.61))]
    frames.append(tube("UH1Y_Frame_WindPost", post, 0.025, 8, m["frame"]))
    frames.append(tube("UH1Y_Frame_Wiper", [D(1.0, 1.93, 0.45), D(1.25, 2.30, 0.40)], 0.01, 6, m["dark"]))
    frames.append(tube("UH1Y_Frame_WiperL", [D(1.0, 1.93, -0.45), D(1.25, 2.30, -0.50)], 0.01, 6, m["dark"]))

    for key, poly in roof_windows().items():
        pts = [D(x, 2.0, s) for (x, s) in poly]
        c = L.prism("CUT_" + key, pts, D(0, 2.0, 0), D(0, 3.2, 0), col=COL)
        L.boolean(hull, c, 'DIFFERENCE')
        pts = [D(x, 2.0, s) for (x, s) in poly]
        c = L.prism("CUT_" + key, pts, D(0, 2.0, 0), D(0, 3.2, 0), col=COL)
        glass.append(_surface_piece("UH1Y_Glass_" + key, solid, c, m["glass_green"], sink=0.008))
        bpy.data.objects.remove(c, do_unlink=True)

    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        # pilot door: hinged at its front edge
        door_poly = rounded(PILOT_DOOR, 0.04)
        door = _surface_piece("UH1Y_PilotDoor_" + sfx, solid, _side_prism("TMP_pd", door_poly, side), m["skin"], shell=0.025, interior=m["interior"])
        L.boolean(hull, _side_prism("TMP_pd2", door_poly, side), 'DIFFERENCE')
        dglass = []
        for k, wp in enumerate((PILOT_DOOR_UP, PILOT_DOOR_LOW)):
            wpr = rounded(wp, 0.05)
            L.boolean(door, _side_prism("TMP_pw", wpr, side, (0.2, 1.8)), 'DIFFERENCE')
            dglass.append(_surface_piece("UH1Y_PilotDoorGlass_%s%d" % (sfx, k), solid, _side_prism("TMP_pw2", wpr, side), m["glass"], sink=0.012))
        hinge_s = side * hull_loft.half_width(1.40, 1.75)
        L.set_origin(door, D(1.40, 1.75, hinge_s))
        bpy.context.view_layer.update()
        for g in dglass:
            L.parent_keep(g, door)
        out += [door] + dglass
        # panel ahead of the sliding door with the gunner's window. When the cabin door opens it
        # steps out and rides back on the rails over the opened door, so the door gun fires out
        hp_poly = rounded(HINGED_PANEL, 0.03)
        hp = _surface_piece("UH1Y_HingedPanel_" + sfx, solid, _side_prism("TMP_hp", hp_poly, side), m["skin"], shell=0.025, interior=m["interior"])
        L.boolean(hull, _side_prism("TMP_hp2", hp_poly, side), 'DIFFERENCE')
        wpr = rounded(HINGED_WIN, 0.07)
        L.boolean(hp, _side_prism("TMP_hw", wpr, side, (0.2, 1.8)), 'DIFFERENCE')
        hg = _surface_piece("UH1Y_HingedPanelGlass_" + sfx, solid, _side_prism("TMP_hw2", wpr, side), m["glass"], sink=0.012)
        L.set_origin(hp, D(HINGED_PANEL[0][0], 1.65, side * (hull_loft.half_width(HINGED_PANEL[0][0], 1.65) + 0.015)))
        bpy.context.view_layer.update()
        L.parent_keep(hg, hp)
        out += [hp, hg]
        # sliding cabin door: rides 3 cm outside the skin on its rails
        cd_poly = rounded(CABIN_DOOR, 0.04)
        # the door rides outside the skin, so it is cut 4 cm bigger all round than its opening
        # and laps over the edges (no slot into the cabin round it)
        x0, y0 = CABIN_DOOR[0]
        x1, y1 = CABIN_DOOR[2]
        lap = 0.04
        big = rounded([(x0 - lap, y0 - lap), (x0 - lap, y1 + lap), (x1 + lap, y1 + lap), (x1 + lap, y0 - lap)], 0.06)
        cd = _surface_piece("UH1Y_CabinDoor_" + sfx, solid, _side_prism("TMP_cd", big, side), m["skin"], shell=0.025, interior=m["interior"])
        L.boolean(hull, _side_prism("TMP_cd2", cd_poly, side), 'DIFFERENCE')
        cg = []
        for k, wp in enumerate(CABIN_WINS):
            wpr = rounded(wp, 0.08)
            L.boolean(cd, _side_prism("TMP_cw", wpr, side, (0.2, 1.8)), 'DIFFERENCE')
            cg.append(_surface_piece("UH1Y_CabinDoorGlass_%s%d" % (sfx, k), solid, _side_prism("TMP_cw2", wpr, side), m["glass"], sink=0.012))
        cd.data.transform(Matrix.Translation((side * 0.03, 0, 0)))
        for g in cg:
            g.data.transform(Matrix.Translation((side * 0.03, 0, 0)))
        L.set_origin(cd, D(4.36, 1.65, side * 1.14))
        bpy.context.view_layer.update()
        for g in cg:
            L.parent_keep(g, cd)
        out += [cd] + cg
        # door rails: upper at the roof line, lower under the sill, running back over the aft cabin
        for (y, x0, x1) in ((2.36, 3.35, 7.0), (0.96, 3.35, 6.6)):
            pts = []
            x = x0
            while x <= x1 + 1e-6:
                pts.append(D(x, y, side * (hull_loft.half_width(x, y) + 0.02)))
                x += 0.25
            frames.append(tube("UH1Y_Frame_Rail_%s%d" % (sfx, int(y * 10)), pts, 0.018, 6, m["metal"]))
        for ob in list(bpy.data.objects):
            if ob.name.startswith("TMP_") and ob is not solid:
                bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.objects.remove(solid, do_unlink=True)
    for ob in list(bpy.data.objects):
        if ob.name.startswith(("CUT_", "TMP_")):
            bpy.data.objects.remove(ob, do_unlink=True)
    g = L.join("UH1Y_Glass", glass)
    f = L.join("UH1Y_Frame", frames)
    return [g, f] + out


# --- cockpit: glass panel (4 MFDs), consoles, armoured seats, controls, pilots ------------------------
PIT_FLOOR = 0.93
CABIN_FLOOR = 1.00
PILOT_SEATS = [(1.98, 1.30, 0.50), (1.98, 1.30, -0.50)]   # right seat = aircraft commander
GUNNER_SEATS = [(2.45, 1.42, 0.78), (2.45, 1.42, -0.78)]  # crew chief / gunner, facing outboard


def pilot_eye(side=1):
    x, y, s = PILOT_SEATS[0 if side > 0 else 1]
    return D(x - 0.08, y + 0.80, s)


def _mfd_image():
    """A 512 x 256 atlas: left half a flight display (horizon, tapes), right half a moving map."""
    name = "UH1Y_MFD"
    img = bpy.data.images.get(name)
    if img is None:
        img = bpy.data.images.new(name, 512, 256)
    w, h = 512, 256
    px = [0.0] * (w * h * 4)

    def put(x, y, c):
        if 0 <= x < w and 0 <= y < h:
            i = (y * w + x) * 4
            px[i:i + 4] = [c[0], c[1], c[2], 1.0]
    for y in range(h):
        for x in range(w):
            if x < 256:
                # attitude: sky over ground, 5 deg nose-up, pitch ladder, side tapes
                c = (0.10, 0.32, 0.62) if y > 128 + (x - 128) * 0.05 else (0.42, 0.26, 0.10)
                if (x < 40 or x > 216):
                    c = (0.03, 0.03, 0.03)
                    if y % 16 == 0 and (x < 34 or x > 222):
                        c = (0.8, 0.8, 0.8)
                if 40 <= x <= 216 and (y - 128) % 22 == 0 and abs(x - 128) < 28 and y != 128:
                    c = (0.9, 0.9, 0.9)
                if abs(y - 128) < 2 and (60 < x < 104 or 152 < x < 196):
                    c = (0.95, 0.85, 0.1)
                if y > 236 or y < 20:
                    c = (0.02, 0.02, 0.02)
            else:
                # map: terrain greens and tans, grid, route line, own-ship symbol
                xx, yy = x - 256, y
                v = 0.5 + 0.25 * math.sin(xx * 0.05) * math.cos(yy * 0.043) + 0.15 * math.sin((xx + yy) * 0.11)
                c = (0.25 + 0.35 * v, 0.28 + 0.30 * v, 0.14 + 0.12 * v)
                if xx % 42 == 0 or yy % 42 == 0:
                    c = (0.55, 0.55, 0.55)
                if abs((yy - 30) - (xx - 40) * 1.4) < 2 and 40 < xx < 180:
                    c = (0.9, 0.2, 0.9)
                if abs(xx - 128) < 3 and 110 < yy < 140 or abs(yy - 128) < 2 and 118 < xx < 138:
                    c = (1.0, 1.0, 1.0)
            put(x, y, c)
    img.pixels = px
    img.pack()
    return img


def _screen_mat(name, u0):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.get("MFD") or nt.nodes.new("ShaderNodeTexImage")
    tex.name = "MFD"
    tex.image = _mfd_image()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.2
    bsdf.inputs["Roughness"].default_value = 0.25
    return m


def _screen(name, center, u, v, w, h, mat, u0):
    """A flat display quad, UVs on one half of the MFD atlas (u0 0 or 0.5)."""
    c = Vector(center)
    vs = [c - u * w / 2 - v * h / 2, c + u * w / 2 - v * h / 2, c + u * w / 2 + v * h / 2, c - u * w / 2 + v * h / 2]
    ob = _mesh(name, vs, [(0, 1, 2, 3)], mat, smooth=False)
    uvl = ob.data.uv_layers.new(name="UVMap")
    for li, (a, b) in zip(range(4), ((u0, 0), (u0 + 0.5, 0), (u0 + 0.5, 1), (u0, 1))):
        uvl.data[li].uv = (a, b)
    return ob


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


def build_cockpit(m):
    L.clear(["UH1Y_Pit", "UH1Y_Pilot_", "UH1Y_Screen", "UH1Y_Cyclic", "UH1Y_Collective", "UH1Y_Pedals"])
    parts = []
    # floor from the nose bulkhead back to the cabin
    xs = [1.05 + 0.1 * i for i in range(12)]
    edge = [(x, hull_loft.half_width(x, PIT_FLOOR) - 0.03) for x in xs]
    verts = [D(x, PIT_FLOOR, w) for x, w in edge] + [D(x, PIT_FLOOR, -w) for x, w in reversed(edge)]
    parts.append(_mesh("UH1Y_Pit_Floor", verts, [tuple(range(len(verts)))], m["floor"], smooth=False))
    # nose bulkhead under the panel (avionics bay behind it)
    ring = hull_loft.ring(1.08, 28)
    verts = [D(1.08, min(y, 1.70) * 1.0, sd * 0.97) for (y, sd) in ring]
    parts.append(_mesh("UH1Y_Pit_NoseBulkhead", verts, [tuple(range(len(verts)))], m["interior"], smooth=False))
    # instrument panel: tilted back 18 deg, glareshield on top, a hood over each pair of MFDs
    tilt = math.radians(18)
    up = L.D_dir(math.sin(tilt), math.cos(tilt)).normalized()
    across = Vector((1, 0, 0))
    pc = D(1.27, 1.32, 0)
    face_n = L.D_dir(math.cos(tilt), -math.sin(tilt)).normalized()     # towards the pilots
    panel = box("UH1Y_Pit_Panel", pc - face_n * 0.04, (1.70, 0.08, 0.48), m["panel"], rot=(L.PITCH + tilt, 0, 0), bevel=0.01)
    shield = box("UH1Y_Pit_Glareshield", pc + up * 0.25 - face_n * 0.12, (1.72, 0.28, 0.04), m["panel"], rot=(L.PITCH, 0, 0), bevel=0.01)
    parts += [panel, shield]
    pfd = _screen_mat("UH1Y_ScreenPFD", 0.0)
    for k, (sx, u0) in enumerate(((0.62, 0.0), (0.30, 0.5), (-0.30, 0.5), (-0.62, 0.0))):
        c = pc + across * sx + up * 0.04 + face_n * 0.002
        sc = _screen("UH1Y_Screen_%d" % k, c, across, up, 0.20, 0.25, pfd, u0)
        if u0:
            sc.data.uv_layers[0].data[0].uv = (0.5, 0.0)
        parts.append(sc)
        bez = box("UH1Y_Pit_Bezel_%d" % k, c - face_n * 0.008, (0.27, 0.02, 0.31), m["dark"], rot=(L.PITCH + tilt, 0, 0))
        parts.append(bez)
        for j in range(6):        # bezel keys
            parts.append(box("UH1Y_Pit_Key_%d%d" % (k, j), c - up * 0.14 + across * (-0.1 + 0.04 * j), (0.022, 0.015, 0.015), m["metal"], rot=(L.PITCH + tilt, 0, 0)))
    for k, sx in enumerate((0.07, -0.07)):     # the two small standby displays in the middle
        c = pc + across * sx - up * 0.06 + face_n * 0.002
        parts.append(_screen("UH1Y_Screen_Sb%d" % k, c, across, up, 0.09, 0.09, pfd, 0.0))
    # centre console between the seats, overhead console, cockpit/cabin posts
    parts.append(fbox("UH1Y_Pit_Console", 1.62, 1.08, 0, (0.30, 0.80, 0.30), m["panel"], bevel=0.01, tilt=-0.15))
    for j in range(5):
        parts.append(fbox("UH1Y_Pit_ConsoleBox%d" % j, 1.40 + 0.14 * j, 1.24 - 0.02 * j, 0, (0.26, 0.11, 0.02), m["dark"], tilt=-0.15))
    parts.append(fbox("UH1Y_Pit_Overhead", 2.02, 2.42, 0, (0.40, 0.70, 0.14), m["panel"], bevel=0.02))
    parts.append(fbox("UH1Y_Pit_AvionicsBox", 2.25, 2.30, 0, (0.46, 0.34, 0.26), m["interior"], bevel=0.01))
    for side in (1, -1):
        parts.append(fbox("UH1Y_Pit_Post%d" % side, 2.13, 1.70, side * 0.98, (0.10, 0.10, 1.40), m["interior"]))
    # seats, controls
    for k, seat in enumerate(PILOT_SEATS):
        parts += _seat("UH1Y_Pit_Seat%d" % k, seat, m)
    cockpit = L.join("UH1Y_Pit", parts)
    ctrls = []
    for k, (x, y, sd) in enumerate(PILOT_SEATS):
        cyc = tube("UH1Y_Cyclic_%d" % k, [D(x - 0.45, PIT_FLOOR, sd), D(x - 0.47, PIT_FLOOR + 0.62, sd)], 0.016, 8, m["dark"])
        grip = tube("UH1Y_CyclicGrip_%d" % k, [D(x - 0.47, PIT_FLOOR + 0.60, sd), D(x - 0.47, PIT_FLOOR + 0.74, sd)], 0.022, 8, m["dark"])
        cyc = L.join("UH1Y_Cyclic_%d" % k, [cyc, grip])
        L.set_origin(cyc, D(x - 0.45, PIT_FLOOR, sd))
        col = tube("UH1Y_Collective_%d" % k, [D(x + 0.05, y + 0.02, sd - 0.30), D(x - 0.40, y + 0.12, sd - 0.30)], 0.02, 8, m["dark"])
        L.set_origin(col, D(x + 0.05, y + 0.02, sd - 0.30))
        ped = [fbox("UH1Y_Pedal_%d%d" % (k, j), x - 0.85, PIT_FLOOR + 0.12, sd + j * 0.13, (0.08, 0.04, 0.20), m["metal"], tilt=-0.6) for j in (1, -1)]
        ctrls += [cyc, col] + ped
    for ob in ctrls:
        L.parent_keep(ob, cockpit)
    pilots = [_crew("UH1Y_Pilot_R", PILOT_SEATS[0], m, hands=((-0.46, 0.40), (-0.05, 0.12))),
              _crew("UH1Y_Pilot_L", PILOT_SEATS[1], m, hands=((-0.05, 0.12), (-0.46, 0.40)))]
    return [cockpit] + pilots


# --- cabin: floor, crew seats facing out, troop seats, gun posts, sound-proofing --------------------------
# Troop seats as in the real Venom: a box round the transmission well stands out from the aft
# cabin wall; two sling seats on its front face look forward, three down each side look out of
# the doors. Each entry: (x, pan y, s, facing (dx, ds) in the drawing frame).
WELL = dict(x0=4.30, x1=5.42, s=0.50, top=2.42)
TROOP_SEATS = ([(4.30 - 0.25, 1.42, sd, (-1, 0)) for sd in (-0.24, 0.24)]
               + [(x, 1.42, side * (0.50 + 0.25), (0, side)) for side in (-1, 1) for x in (4.50, 4.88, 5.25)])
GUN_MOUNT = (3.22, 1.92, 1.22)        # x, y, |s| of the gun's pivot: on its pintle arm in the open gunner's window
                                      # ahead of the sliding door, barrels outside the skin so they can fire forward


def _slab(name, quad, n, t, mat):
    """A thin plate: quad (4 model points) pushed t along n."""
    vs = list(quad) + [q + n * t for q in quad]
    fs = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    return _mesh(name, vs, fs, mat, smooth=False)


def _sling_seat(name, at, facing, m):
    """Crashworthy troop seat: brown sling back with two lightening holes, sling pan, white
    straps, hung on two black posts floor to ceiling behind it. facing (dx, ds): drawing frame."""
    x, y, s = at
    fx, fs = facing

    def P(fwd, up, lat):        # fwd: the way the sitter looks; lat: to his right
        return D(x + fx * fwd + fs * lat, y + up, s + fs * fwd - fx * lat)
    parts = []
    nb = (P(0.1, 0, 0) - P(0, 0, 0)).normalized()
    up = (P(0, 0.1, 0) - P(0, 0, 0)).normalized()
    hw = 0.165                   # half width of the sling
    b0, b1 = -0.20, -0.25        # back foot and top, leaning back a little
    back = [P(b0, 0.06, -hw), P(b0, 0.06, hw), P(b1, 0.74, hw), P(b1, 0.74, -hw)]
    parts.append(_slab(name + "_Back", back, nb, 0.012, m["sling"]))
    for k in (-1, 1):            # two square lightening holes in the upper back
        c = 0.075
        hq = [P(b1 + 0.035, 0.47, k * c - 0.04), P(b1 + 0.035, 0.47, k * c + 0.04),
              P(b1 + 0.022, 0.57, k * c + 0.04), P(b1 + 0.022, 0.57, k * c - 0.04)]
        parts.append(_slab(name + "_Hole%d" % k, hq, nb, 0.003, m["dark"]))
    pan = [P(-0.19, 0.0, -hw), P(-0.19, 0.0, hw), P(0.21, 0.03, hw), P(0.21, 0.03, -hw)]
    parts.append(_slab(name + "_Pan", pan, up, 0.015, m["sling"]))
    for k in (-1, 1):
        lat = k * (hw + 0.008)
        # white tube frame up each side of the back and along the pan
        parts.append(tube(name + "_Frame%d" % k, [P(0.22, 0.035, lat), P(-0.19, 0.0, lat), P(b0, 0.06, lat), P(b1, 0.76, lat)], 0.011, 6, m["strap"]))
        # diagonal strap from the pan's front corner to the back frame
        parts.append(tube(name + "_Strap%d" % k, [P(0.20, 0.04, lat), P(b0 - 0.02, 0.40, lat)], 0.007, 4, m["strap"]))
        # black post behind, floor to ceiling
        parts.append(tube(name + "_Post%d" % k, [P(-0.29, CABIN_FLOOR - y, k * 0.17), P(-0.29, WELL["top"] - y, k * 0.17)], 0.016, 8, m["seat"]))
    parts.append(tube(name + "_FrontBar", [P(0.22, 0.035, -hw), P(0.22, 0.035, hw)], 0.012, 6, m["strap"]))
    parts.append(tube(name + "_TopBar", [P(b1, 0.76, -hw), P(b1, 0.76, hw)], 0.012, 6, m["strap"]))
    return parts


def build_cabin(m):
    L.clear(["UH1Y_Cabin_", "GunnerMount_", "UH1Y_GunPost"])
    parts = []
    xs = [2.15 + 0.1 * i for i in range(34)]
    edge = [(x, hull_loft.half_width(x, CABIN_FLOOR) - 0.03) for x in xs]
    verts = [D(x, CABIN_FLOOR, w) for x, w in edge] + [D(x, CABIN_FLOOR, -w) for x, w in reversed(edge)]
    parts.append(_mesh("UH1Y_Cabin_Floor", verts, [tuple(range(len(verts)))], m["floor"], smooth=False))
    for k in range(9):           # tie-down rails
        parts.append(fbox("UH1Y_Cabin_Rail%d" % k, 3.75, CABIN_FLOOR + 0.005, -0.8 + 0.2 * k, (0.03, 3.1, 0.01), m["metal"]))
    ring = hull_loft.ring(5.42, 28)
    verts = [D(5.42, y, sd * 0.98) for (y, sd) in ring if y >= CABIN_FLOOR - 0.01]
    parts.append(_mesh("UH1Y_Cabin_RearWall", verts, [tuple(range(len(verts)))], m["interior"], smooth=False))
    # ceiling ducts and the transmission well
    for sd in (-0.55, 0.55):
        parts.append(tube("UH1Y_Cabin_Duct%d" % int(sd * 10), [D(2.3, 2.38, sd), D(5.3, 2.38, sd)], 0.07, 10, m["interior"]))
    parts.append(fbox("UH1Y_Cabin_Well", 4.45, 2.40, 0, (0.80, 1.10, 0.10), m["interior"], bevel=0.02))
    # the transmission well: a dark box from the aft wall, floor to ceiling
    w = WELL
    parts.append(fbox("UH1Y_Cabin_WellBox", (w["x0"] + w["x1"]) / 2, (CABIN_FLOOR + w["top"]) / 2, 0,
                      (2 * w["s"], w["x1"] - w["x0"], w["top"] - CABIN_FLOOR), m["seat"], bevel=0.02))
    for k, (x, y, sd, face) in enumerate(TROOP_SEATS):
        parts += _sling_seat("UH1Y_Cabin_TSeat%d" % k, (x, y, sd), face, m)
    # crew chief / gunner seats at the front corners, facing out of the doors
    for side, seat in zip((1, -1), GUNNER_SEATS):
        x, y, sd = seat
        parts.append(fbox("UH1Y_Cabin_GSeat%d" % side, x, y, sd, (0.42, 0.44, 0.06), m["seat"], bevel=0.02))
        parts.append(fbox("UH1Y_Cabin_GBack%d" % side, x, y + 0.36, sd - side * 0.24, (0.46, 0.06, 0.62), m["seat"], bevel=0.02))
        parts.append(fbox("UH1Y_Cabin_GBase%d" % side, x, (y + CABIN_FLOOR) / 2, sd, (0.30, 0.30, y - CABIN_FLOOR - 0.05), m["panel"]))
    cabin = L.join("UH1Y_Cabin_Interior", parts)
    out = [cabin]
    # door-gun mounts: the game puts its GAU-17 + gunner module here (Godot: model frame)
    gx, gy, gs = GUN_MOUNT
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        # the module brings its own pintle mount; no rotation: it knows which way is out
        e = L.empty("GunnerMount_" + sfx, D(gx, gy, side * gs), col=COL, size=0.15)
        out.append(e)
    return out


# --- weapons: stub pylons with LAU-68 seven-tube pods, nose FLIR -------------------------------------------
POD = dict(x0=4.95, x1=6.55, y=0.98, s=1.56, r=0.20)


def build_weapons(m):
    L.clear(["UH1Y_Pylon", "UH1Y_Pod", "UH1Y_Flir", "RocketMuzzle_"])
    out = []
    P = POD
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        parts = []
        # pylon: a swept strut from the lower cabin side to the pod's bomb rack
        for dx in (0.0, 0.42):
            parts.append(tube("UH1Y_PylonStrut%d" % int(dx * 10), [D(5.35 + dx, 0.95, side * 1.02), D(5.40 + dx, P["y"] + P["r"] + 0.06, side * P["s"])], 0.04, 10, m["skin"]))
        parts.append(fbox("UH1Y_PylonRack", 5.62, P["y"] + P["r"] + 0.07, side * P["s"], (0.10, 0.75, 0.10), m["skin"], bevel=0.02))
        out.append(L.join("UH1Y_Pylon_" + sfx, parts))
        pod = []
        n = 12
        prof = [(P["x0"], 0.10), (P["x0"] + 0.03, P["r"] - 0.01), (P["x0"] + 0.06, P["r"]), (P["x1"] - 0.25, P["r"]), (P["x1"] - 0.05, P["r"] * 0.92), (P["x1"], P["r"] * 0.70)]
        pod.append(tube("UH1Y_PodBody", [D(x, P["y"], side * P["s"]) for x, _ in prof], P["r"], 20, m["pod"], radii=[r for _, r in prof]))
        # seven tubes: the front face shows their dark bores
        for k in range(7):
            if k == 0:
                dy = ds = 0.0
            else:
                a = (k - 1) * math.pi / 3
                dy, ds = 0.115 * math.cos(a), 0.115 * math.sin(a)
            c0 = D(P["x0"] - 0.005, P["y"] + dy, side * P["s"] + ds)
            pod.append(cyl("UH1Y_PodBore%d" % k, c0, c0 + L.D_dir(0.06, 0), 0.040, segs=12, mat=m["dark"]))
        out.append(L.join("UH1Y_Pod_" + sfx, pod))
        out.append(L.empty("RocketMuzzle_" + sfx, D(P["x0"] - 0.05, P["y"], side * P["s"]), col=COL, size=0.1))
    # BRITE Star FLIR turret under the nose
    flir = [cyl("UH1Y_FlirMount", D(0.42, 0.88), D(0.42, 0.70), 0.10, 0.12, segs=16, mat=m["flir"]),
            sphere("UH1Y_FlirBall", D(0.42, 0.55), 0.18, 20, 12, m["flir"]),
            cyl("UH1Y_FlirWindow", D(0.27, 0.55, 0.0), D(0.24, 0.55, 0.0), 0.10, segs=16, mat=m["lens"]),
            cyl("UH1Y_FlirLens2", D(0.29, 0.56, 0.11), D(0.26, 0.56, 0.11), 0.04, segs=12, mat=m["lens"])]
    out.append(L.join("UH1Y_Flir", flir))
    return out


# --- small details: wire cutters, antennas, lights, sensors, flare dispensers, steps ------------------------

def build_details(m):
    L.clear(["UH1Y_Det", "UH1Y_Light"])
    parts = []
    # wire strike protection: roof cutter ahead of the doghouse, chin cutter, windscreen deflector
    parts.append(fbox("UH1Y_Det_WireRoof", 1.70, 2.80, 0, (0.03, 0.50, 0.12), m["steel"], tilt=0.5))
    parts.append(tube("UH1Y_Det_WireRoofBase", [D(1.48, 2.60), D(1.95, 2.95)], 0.02, 6, m["steel"]))
    parts.append(tube("UH1Y_Det_WireChin", [D(1.05, 0.78), D(1.38, 0.46)], 0.025, 6, m["steel"]))
    parts.append(fbox("UH1Y_Det_WireChinBlade", 1.33, 0.52, 0, (0.03, 0.20, 0.06), m["steel"], tilt=-0.8))
    # antennas: blade on the roof, whip on the boom, belly blades
    parts.append(fbox("UH1Y_Det_RoofBlade", 2.45, 2.72, 0, (0.02, 0.30, 0.20), m["dark"], tilt=0.35))
    parts.append(fbox("UH1Y_Det_BoomBlade", 9.2, 2.52, 0, (0.02, 0.25, 0.18), m["dark"], tilt=0.35))
    parts.append(fbox("UH1Y_Det_BellyBlade", 3.6, 0.58, 0.0, (0.02, 0.28, 0.14), m["dark"], tilt=-0.3))
    parts.append(tube("UH1Y_Det_Whip", [D(10.6, 2.48, 0.0), D(11.6, 3.05, 0.0)], 0.008, 5, m["dark"]))
    # missile-warning sensors (nose and tail), flare dispensers on the boom root, IR jammer pod
    for side in (1, -1):
        parts.append(sphere("UH1Y_Det_MwsNose%d" % side, D(0.40, 1.36, side * 0.66), 0.06, 10, 6, m["dark"]))
        parts.append(sphere("UH1Y_Det_MwsTail%d" % side, D(7.55, 2.05, side * 0.45), 0.06, 10, 6, m["dark"]))
        parts.append(fbox("UH1Y_Det_Flares%d" % side, 7.75, 1.72, side * 0.40, (0.06, 0.30, 0.22), m["dark"]))
        parts.append(fbox("UH1Y_Det_Step%d" % side, 2.35, 1.12, side * 1.12, (0.03, 0.16, 0.08), m["steel"]))
        # pitot tubes on the nose
        parts.append(tube("UH1Y_Det_Pitot%d" % side, [D(0.55, 1.62, side * 0.45), D(0.25, 1.72, side * 0.48)], 0.012, 6, m["steel"]))
    # landing light: a round housing set into the belly with its lens (flush, not hanging)
    yb = hull_loft.sec(1.10)[0]
    parts.append(cyl("UH1Y_Det_LandLight", D(1.10, yb + 0.03, 0.0), D(1.10, yb - 0.012, 0.0), 0.10, segs=20, mat=m["steel"]))
    parts.append(cyl("UH1Y_Det_LandLens", D(1.10, yb - 0.012, 0.0), D(1.10, yb - 0.016, 0.0), 0.085, segs=20, mat=m["light_white"]))
    parts.append(fbox("UH1Y_Det_BeltBox", 2.42, 1.16, -1.11, (0.04, 0.20, 0.20), m["dark"]))
    parts.append(sphere("UH1Y_Det_TailLight", D(13.72, 2.05), 0.05, 10, 6, m["light_white"]))
    det = L.join("UH1Y_Det", parts)
    lights = [sphere("UH1Y_Light_NavR", D(5.30, 2.40, 1.12), 0.045, 10, 6, m["light_green"]),
              sphere("UH1Y_Light_NavL", D(5.30, 2.40, -1.12), 0.045, 10, 6, m["light_red"]),
              sphere("UH1Y_Light_Beacon", D(5.90, 3.58, 0.0), 0.06, 10, 6, m["light_red"])]
    return [det] + lights


# --- markings: MARINES on the boom, the side number, the star-and-bar is left off (US Marines grey on grey) -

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


def build_markings(m):
    L.clear(["UH1Y_Mark"])
    parts = []
    for side in (1, -1):
        for x, y, txt, size in ((9.6, 2.02, "MARINES", 0.26), (5.85, 1.95, "168791", 0.16), (1.55, 1.18, "UH-1Y", 0.10)):
            hw = hull_loft.half_width(x, y) + (0.035 if x > 7 else 0.006)
            parts.append(_text("UH1Y_Mark_%s%d" % (txt, side), txt, size, D(x, y, side * hw), side, m["stencil"]))
    return [L.join("UH1Y_Mark", parts)]


# --- animation clips (NLA tracks; frames 1-61 at 30 fps like the other aircraft) -------------------------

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


def build_clips():
    for ob in bpy.data.objects:
        if ob.animation_data:
            ob.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # US rotor: anticlockwise seen from above. One turn per clip.
    _clip(bpy.data.objects["UH1Y_MainRotor"], "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    # tail rotor ~1660 rpm against the main's ~330: five turns; top blade going aft
    _clip(bpy.data.objects["UH1Y_TailRotor"], "TailRotor_Spin", [(1, 0.0), (61, -5 * 2 * math.pi)], index=0)
    for sfx, side in (("L", -1), ("R", 1)):
        cd = bpy.data.objects["UH1Y_CabinDoor_" + sfx]
        y0 = cd.location.y
        aft = L.D_dir(DOOR_SLIDE, 0)
        _clip(cd, "CabinDoor_%s_Open" % sfx, [(1, tuple(cd.location)), (61, tuple(cd.location + aft))], path="location", interp='BEZIER')
        # the gunner's window panel in the same clip (same track name: the exporter merges them):
        # out 9 cm (clear of the door), then aft past the door's front edge so it stacks over the opened door
        hp = bpy.data.objects["UH1Y_HingedPanel_" + sfx]
        out_v = Vector((side * 0.09, 0, 0))
        back = L.D_dir(DOOR_SLIDE + (CABIN_DOOR[0][0] - HINGED_PANEL[0][0]) + 0.02, 0)
        _clip(hp, "CabinDoor_%s_Open" % sfx, [(1, tuple(hp.location)), (16, tuple(hp.location + out_v)),
                                             (61, tuple(hp.location + out_v + back))], path="location", interp='BEZIER')
        pd = bpy.data.objects["UH1Y_PilotDoor_" + sfx]
        # hinge on the front edge: swing the door's back edge out by 100 deg
        _clip(pd, "PilotDoor_%s_Open" % sfx, [(1, 0.0), (61, side * math.radians(100))], index=2, interp='BEZIER')
    # the aircraft commander's controls (right seat); the left seat's are joined to the cockpit
    for k in (0, 1):
        cyc = bpy.data.objects["UH1Y_Cyclic_%d" % k]
        _clip(cyc, "Cyclic_Pitch", [(1, -0.18), (61, 0.18)], index=0)
        _clip(cyc, "Cyclic_Roll", [(1, -0.18), (61, 0.18)], index=1)
        col = bpy.data.objects["UH1Y_Collective_%d" % k]
        _clip(col, "Collective", [(1, 0.0), (61, 0.30)], index=0)
    sc.frame_set(1)


# --- previews -------------------------------------------------------------------------------------
VIEWS = {
    "side_left": ((-30, -3.0, 2.2), (0, -3.0, 2.2), 20.0),
    "side_right": ((30, -3.0, 2.2), (0, -3.0, 2.2), 20.0),
    "front34": ((-8.5, 10.5, 3.6), (0, 0.8, 1.8), 0),
    "rear34": ((9.0, -14.0, 4.6), (0, -3.0, 2.0), 0),
    "top": ((0, -3.0, 40), (0, -3.0, 0), 20.0),
    "front": ((0, 30, 2.2), (0, 0, 2.2), 7.0),
    "front_low": ((0.0, 14.0, 3.2), (0, 0, 2.0), -38),
    "nose_left": ((-5.5, 7.0, 2.4), (0, 2.6, 1.6), 0),
    "pilot_view": (None, None, -18),
    "cockpit": ("D", (2.75, 2.15, 0.0), (1.0, 1.55, 0.0), -16),
    "cabin_in": ("D", (5.25, 2.15, 0.0), (2.5, 1.3, 0.0), -14),
    "door_top": ("D", (4.0, 2.9, -2.6), (4.4, 2.2, -1.1), -30),
    "cabin_side": ("D", (3.6, 2.0, -0.6), (3.0, 1.6, 1.4), -14),
    "cabin_left": ((-5.0, 1.0, 2.0), (0, 0.4, 1.5), 0),
    "cabin_door": ("D", (3.55, 2.05, -1.45), (5.0, 1.55, 0.3), -16),
}


def preview(path, view, engine="BLENDER_WORKBENCH", res=(1600, 900), hide=("REF_", "UH1Y_Flash")):
    if view == "pilot_view":
        hide = tuple(hide) + ("UH1Y_Pilot_R",)
    if view == "cabin_door":
        hide = tuple(hide) + ("UH1Y_CabinDoor_L",)
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    spec = VIEWS[view]
    if spec[0] == "D":       # camera and target in the drawing frame
        spec = (D(*spec[1]), D(*spec[2]), spec[3])
    loc, at, ortho = spec
    if loc is None:      # from the right pilot's eyes
        loc = pilot_eye(1)
        at = loc + L.D_dir(-3.0, -0.9)
    cam.location = loc
    d = Vector(at) - Vector(loc)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO' if ortho > 0 else 'PERSP'
    if ortho > 0:
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = -ortho if ortho < 0 else 40
    cam.data.clip_start = 0.02
    cam.data.clip_end = 200
    sc.camera = cam
    _render(path, engine, res, hide)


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


def drawing_view(path, crop, view="side", ppm=PPM):
    """An ortho render that lines up pixel for pixel with a crop of the sheet (for overlays).
    side: crop in sheet px of the side view; top: of the top view."""
    x0, y0, x1, y1 = crop
    w, h = int(x1 - x0), int(y1 - y0)
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = max(w, h) / ppm
    cam.data.clip_start = 0.1
    cam.data.clip_end = 200
    if view == "front":
        cs, cz = -((x0 + x1) / 2 - 2096.6) / ppm, (676 - (y0 + y1) / 2) / ppm - FRONT_DZ
        fwd = Vector((0, -1, 0))
        up = Vector((0, 0, 1))
        loc = Vector((cs, 40, cz))
    elif view == "side":
        cx, cy = ((x0 + x1) / 2 - 379.5) / ppm, (650 - (y0 + y1) / 2) / ppm
        fwd = Vector((1, 0, 0))
        up = L.D_dir(0, 1).normalized()
        loc = D(cx, cy, -40)
    else:
        cx, cs = ((x0 + x1) / 2 - 381) / ppm, (939 - (y0 + y1) / 2) / ppm
        fwd = -L.D_dir(0, 1).normalized()
        up = Vector((1, 0, 0))
        loc = D(cx, 30, cs)
    zc = -fwd
    xc = up.cross(zc).normalized()
    mw = Matrix((xc, up, zc)).transposed().to_4x4()
    mw.translation = loc
    cam.matrix_world = mw
    sc.camera = cam
    _render(path, "BLENDER_WORKBENCH", (w, h), ("REF_",))


# --- whole build and export -----------------------------------------------------------------------------
ROOT = "UH1Y"


def build_all(refs=True):
    for name in ("Cube",):          # bpy's factory scene
        ob = bpy.data.objects.get(name)
        if ob is not None:
            bpy.data.objects.remove(ob, do_unlink=True)
    m = mats()
    if refs:
        build_refs()
    build_hull(m)
    build_deck(m)
    build_tail(m)
    build_glazing_and_doors(m)
    build_skids(m)
    build_rotors(m)
    build_cockpit(m)
    build_cabin(m)
    build_weapons(m)
    build_details(m)
    build_markings(m)
    build_clips()
    root = L.empty(ROOT, (0, 0, 0), col=COL, size=1.0)
    for ob in L.collection(COL).objects:
        if ob is not root and ob.parent is None:
            ob.parent = root
    return root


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

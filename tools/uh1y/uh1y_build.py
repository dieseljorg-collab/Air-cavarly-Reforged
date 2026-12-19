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
    (0.00, 1.17, 1.20, 1.23, 0.06, 2.2, 2.2),
    (0.04, 1.08, 1.20, 1.30, 0.28, 2.3, 2.2),
    (0.10, 1.01, 1.22, 1.38, 0.42, 2.4, 2.3),
    (0.20, 0.95, 1.24, 1.46, 0.55, 2.5, 2.4),
    (0.35, 0.90, 1.27, 1.55, 0.67, 2.6, 2.5),
    (0.55, 0.86, 1.30, 1.64, 0.78, 2.8, 2.6),
    (0.75, 0.82, 1.33, 1.71, 0.86, 3.0, 2.7),
    (0.92, 0.79, 1.36, 1.77, 0.92, 3.0, 2.8),
    (1.10, 0.77, 1.40, 2.04, 0.97, 3.0, 2.9),
    (1.30, 0.75, 1.45, 2.31, 1.01, 3.2, 3.0),
    (1.50, 0.72, 1.50, 2.56, 1.04, 3.5, 3.1),
    (1.70, 0.70, 1.53, 2.60, 1.06, 4.0, 3.2),
    (2.00, 0.68, 1.55, 2.58, 1.08, 4.5, 3.3),
    (2.40, 0.67, 1.56, 2.50, 1.10, 5.0, 3.4),
    (3.00, 0.66, 1.56, 2.49, 1.11, 5.0, 3.4),
    (5.00, 0.68, 1.56, 2.49, 1.11, 5.0, 3.4),
    (5.40, 0.73, 1.58, 2.48, 1.11, 5.0, 3.4),
    (6.00, 0.85, 1.62, 2.42, 1.11, 4.6, 3.2),
    (6.40, 0.95, 1.66, 2.37, 1.08, 4.2, 3.0),
    (6.80, 1.06, 1.72, 2.32, 0.92, 3.6, 2.8),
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
    (3.50, 2.30, 2.70, 3.12, 0.50, 3.2, 2.0),
    (3.80, 2.30, 2.85, 3.50, 0.45, 3.6, 2.0),
    (4.05, 2.30, 2.95, 3.80, 0.43, 4.0, 2.0),
    (4.30, 2.30, 3.00, 3.92, 0.42, 4.5, 2.0),
    (5.00, 2.30, 3.00, 3.92, 0.42, 4.5, 2.0),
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
INTAKE = dict(x=3.42, y=2.80, s=0.72, r=0.25)     # front view: two round intakes beside the doghouse
EXHAUST = [(6.70, 2.88, 0.50), (7.25, 2.92, 0.80), (7.72, 2.96, 1.00)]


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
        c0 = D(I["x"], I["y"], side * I["s"])
        # cowl lip: a short round nacelle nose standing proud of the deck, dark duct inside it
        lip = tube("UH1Y_IntakeLip_" + sfx, [D(I["x"] + 0.01 * k * k, I["y"], side * I["s"]) for k in range(6)],
                   I["r"], 24, m["skin"], cap=False, radii=[I["r"] - 0.03 + 0.012 * k for k in range(6)])
        duct = tube("UH1Y_IntakeDuct_" + sfx, [D(I["x"] + 0.004, I["y"], side * I["s"]), D(I["x"] + 0.35, I["y"], side * I["s"])],
                    I["r"] - 0.035, 24, m["duct"], cap=False)
        duct.data.flip_normals()
        face = cyl("UH1Y_IntakeFace_" + sfx, D(I["x"] + 0.30, I["y"], side * I["s"]), D(I["x"] + 0.31, I["y"], side * I["s"]),
                   I["r"] - 0.04, segs=24, mat=m["dark"])
        screen = []
        for k in range(10):    # the particle separator's struts
            a = math.pi * k / 10
            screen.append(tube("UH1Y_IntakeBar_%s%d" % (sfx, k),
                               [c0 + L.D_dir(0.02, -0.2 * math.sin(a), -0.2 * math.cos(a)) * 1.0,
                                c0 + L.D_dir(0.02, 0.2 * math.sin(a), 0.2 * math.cos(a))], 0.006, 4, m["metal"], cap=False))
        cone = cyl("UH1Y_IntakeCone_" + sfx, D(I["x"] + 0.10, I["y"], side * I["s"]), D(I["x"] + 0.30, I["y"], side * I["s"]),
                   0.03, 0.11, segs=16, mat=m["metal"])
        parts.append(L.join("UH1Y_Intake_" + sfx, [lip, duct, face, cone] + screen))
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
        prof = [(1.295, 0.06), (1.285, 0.16), (1.25, 0.26), (1.17, 0.35), (1.03, 0.41), (0.80, top), (0.40, top), (0.0, top)]
        prof = [(s, y * (top / 0.43) if s > 0.9 else y) for (s, y) in prof]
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
        # hinged panel ahead of the sliding door (fixed shut in the game) with its window
        hp_poly = rounded(HINGED_PANEL, 0.03)
        hp = _surface_piece("UH1Y_HingedPanel_" + sfx, solid, _side_prism("TMP_hp", hp_poly, side), m["skin"], shell=0.025, interior=m["interior"])
        L.boolean(hull, _side_prism("TMP_hp2", hp_poly, side), 'DIFFERENCE')
        wpr = rounded(HINGED_WIN, 0.07)
        L.boolean(hp, _side_prism("TMP_hw", wpr, side, (0.2, 1.8)), 'DIFFERENCE')
        hg = _surface_piece("UH1Y_HingedPanelGlass_" + sfx, solid, _side_prism("TMP_hw2", wpr, side), m["glass"], sink=0.012)
        L.parent_keep(hg, hp)
        out += [hp, hg]
        # sliding cabin door: rides 3 cm outside the skin on its rails
        cd_poly = rounded(CABIN_DOOR, 0.04)
        cd = _surface_piece("UH1Y_CabinDoor_" + sfx, solid, _side_prism("TMP_cd", cd_poly, side), m["skin"], shell=0.025, interior=m["interior"])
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


# --- previews -------------------------------------------------------------------------------------
VIEWS = {
    "side_left": ((-30, -3.0, 2.2), (0, -3.0, 2.2), 20.0),
    "side_right": ((30, -3.0, 2.2), (0, -3.0, 2.2), 20.0),
    "front34": ((-8.5, 10.5, 3.6), (0, 0.8, 1.8), 0),
    "rear34": ((9.0, -14.0, 4.6), (0, -3.0, 2.0), 0),
    "top": ((0, -3.0, 40), (0, -3.0, 0), 20.0),
    "front": ((0, 30, 2.2), (0, 0, 2.2), 7.0),
    "nose_left": ((-5.5, 7.0, 2.4), (0, 2.6, 1.6), 0),
    "cabin_left": ((-5.0, 1.0, 2.0), (0, 0.4, 1.5), 0),
}


def preview(path, view, engine="BLENDER_WORKBENCH", res=(1600, 900), hide=("REF_", "UH1Y_Flash")):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    loc, at, ortho = VIEWS[view]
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
        sh.color_type = 'MATERIAL'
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
    if view == "side":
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

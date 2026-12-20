"""AH-1Z Viper, built from scratch in headless Blender (cloud bpy) for the game.

Headless:  python -I tools/ah1z/ah1z_build.py --export models/ah1z.glb [--preview <dir> [view ...]]

Every number is read off the drawingdatabase.com AH-1Z three-view (bell-ah-1z-viper.gif, 1448 x
1086; project files ah1z/ref/ah1z_threeview.png). Side view: 44.2 px per metre, nose tip px 137.5,
ground row 845, the fuselage drawn level on its skids. Top view: 42.5 px/m, nose px 117, centre
row 370.5.

Frames
------
Drawing frame:  x aft from the nose tip, y up from the ground, s to starboard (metres).
Model frame (Blender): +Y forward, Z up, +X starboard, origin on the ground under the mast.
The game reads (Godot, after the glTF Y-up flip): X = s, Y = y, Z = x - X_MAST.

Nodes the game reads: AH1Z_Rotor > AH1Z_Rotor_Spin > AH1Z_MainRotor, AH1Z_TailRotor_Hub >
AH1Z_TailRotor_Spin > AH1Z_TailRotor, the M197 chin gun as DoorGun_Mount_L > DoorGun_Yaw_L >
DoorGun_Pitch_L > DoorGun_Gun_L (+ DoorGun_Flash_L), the crew DoorGunner_L (front seat, the gunner)
and AH1Z_Pilot (back seat), the eight Hellfires AH1Z_Hellfire_1..8 and the clips Rotor_Spin and
TailRotor_Spin.

The shared mesh helpers (Loft, tube, box, wing_mesh, materials ...) come from tools/uh1y/uh1y_lib.py.
"""
import math
import os
import sys
import types

import bpy  # noqa: I001  (bpy first: it makes bmesh and mathutils importable)
import bmesh
from mathutils import Matrix, Vector

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load_lib():
    mod = types.ModuleType("uh1y_lib")
    path = os.path.join(_HERE, "..", "uh1y", "uh1y_lib.py")
    exec(compile(open(path, encoding="utf-8").read(), path, "exec"), mod.__dict__)
    return mod


L = _load_lib()
COL = "AH1Z"
ROOT = "AH1Z"

X_MAST = 5.45          # drawing x of the rotor shaft
HUB_Y = 4.15           # drawing y of the blade roots
MAIN_R = 7.32          # 48 ft disc (the UH-1Y's rotor)
TAIL_ROTOR = dict(x=14.45, y=3.20, s=-0.32, r=1.48)    # 9 ft 9 in, on the port side of the fin-tip gearbox
SKID_TRACK = 1.02      # skid half-track (front view)


def D(x, y, s=0.0):
    """Drawing (x aft, y up, s starboard) -> model Vector."""
    return Vector((s, X_MAST - x, y))


def Ddir(dx, dy, ds=0.0):
    return Vector((ds, -dx, dy))


def game(x, y, s=0.0):
    """Drawing -> Godot model coordinates (for the AircraftDef numbers)."""
    return (round(s, 3), round(y, 3), round(x - X_MAST, 3))


# --- thin wrappers on the lib with this collection ------------------------------------------------

def mesh(name, verts, faces, mat=None, smooth=True):
    return L.mesh_object(name, verts, faces, mat, COL, smooth)


def tube(name, pts, r, segs=8, mat=None, cap=True, radii=None):
    return L.tube(name, pts, r, segs, mat, cap, COL, radii)


def box(name, center, size, mat=None, rot=None, bevel=0.0):
    return L.box(name, center, size, mat, rot, COL, bevel)


def cyl(name, p0, p1, r0, r1=None, segs=16, mat=None, cap=True):
    return L.cylinder(name, p0, p1, r0, r1, segs, mat, COL, cap)


def sphere(name, c, r, segs=16, rings=8, mat=None, scale=(1, 1, 1)):
    return L.uv_sphere(name, c, r, segs, rings, mat, COL, scale)


def fbox(name, x, y, s, size, mat, bevel=0.0):
    """A box in the drawing frame: centre (x, y, s), size (lateral, along x, up)."""
    return box(name, D(x, y, s), size, mat, bevel=bevel)


def wing(name, secs, mat):
    return L.wing_mesh(name, secs, mat, col=COL)


def loft_mesh(name, loft, xs, n_side, mat, s_offset=0.0, cap_front=True, cap_back=True):
    verts, faces, rings = [], [], []
    for x in xs:
        base = len(verts)
        for (y, s) in loft.ring(x, n_side):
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
        verts.append(D(xs[0], loft.sec(xs[0])[1], s_offset))
        for i in range(m):
            faces.append((c, rings[0] + (i + 1) % m, rings[0] + i))
    if cap_back:
        c = len(verts)
        verts.append(D(xs[-1], loft.sec(xs[-1])[1], s_offset))
        for i in range(m):
            faces.append((c, rings[-1] + i, rings[-1] + (i + 1) % m))
    ob = mesh(name, verts, faces, mat)
    L.fix_normals(ob)
    return ob


def span(x0, x1, step):
    out, x = [], x0
    while x < x1 - 1e-6:
        out.append(round(x, 4))
        x += step
    out.append(x1)
    return out


# --- materials -----------------------------------------------------------------------------------

def mats():
    return {
        "skin": L.material("AH1Z_Skin", (0.215, 0.225, 0.235), 0.6),
        "glass": L.material("AH1Z_Glass", (0.42, 0.50, 0.55), 0.04, alpha=0.25),
        "frame": L.material("AH1Z_Frame", (0.14, 0.145, 0.15), 0.55),
        "dark": L.material("AH1Z_Dark", (0.035, 0.035, 0.037), 0.8),
        "metal": L.material("AH1Z_Metal", (0.42, 0.42, 0.43), 0.4, 0.8),
        "steel": L.material("AH1Z_Steel", (0.27, 0.27, 0.28), 0.35, 0.9),
        "interior": L.material("AH1Z_Interior", (0.16, 0.17, 0.17), 0.85),
        "blade": L.material("AH1Z_Blade", (0.09, 0.095, 0.10), 0.6),
        "blade_tip": L.material("AH1Z_BladeTip", (0.75, 0.72, 0.62), 0.5),
        "seat": L.material("AH1Z_Seat", (0.07, 0.07, 0.065), 0.8),
        "flight_suit": L.material("AH1Z_FlightSuit", (0.28, 0.29, 0.20), 0.9),
        "canvas": L.material("AH1Z_Canvas", (0.30, 0.29, 0.20), 0.95),
        "helmet": L.material("AH1Z_Helmet", (0.22, 0.23, 0.20), 0.5),
        "skin_face": L.material("AH1Z_Face", (0.70, 0.52, 0.42), 0.7),
        "panel": L.material("AH1Z_Panel", (0.05, 0.055, 0.06), 0.7),
        "screen": L.material("AH1Z_Screen", (0.05, 0.08, 0.06), 0.3, emission=(0.02, 0.08, 0.04)),
        "exhaust": L.material("AH1Z_Exhaust", (0.16, 0.14, 0.12), 0.5, 0.6),
        "cushion": L.material("AH1Z_Cushion", (0.12, 0.13, 0.10), 0.9),
        "strap": L.material("AH1Z_Strap", (0.30, 0.30, 0.22), 0.9),
        "bezel": L.material("AH1Z_Bezel", (0.03, 0.03, 0.035), 0.5),
        "button": L.material("AH1Z_Button", (0.55, 0.55, 0.52), 0.5),
        "gauge": L.material("AH1Z_Gauge", (0.02, 0.02, 0.02), 0.2, emission=(0.03, 0.03, 0.03)),
        "floor": L.material("AH1Z_Floor", (0.10, 0.105, 0.10), 0.9),
        "line": L.material("AH1Z_Line", (0.11, 0.115, 0.12), 0.7),
        "formation": L.material("AH1Z_Formation", (0.55, 0.75, 0.45), 0.4, emission=(0.05, 0.12, 0.04)),
        "light_white": L.material("AH1Z_LightWhite", (0.9, 0.9, 0.85), 0.2, emission=(0.4, 0.4, 0.38)),
        "duct": L.material("AH1Z_Duct", (0.09, 0.095, 0.10), 0.6, 0.2),
        "pod": L.material("AH1Z_Pod", (0.24, 0.26, 0.22), 0.55, 0.2),
        "missile": L.material("AH1Z_Missile", (0.30, 0.32, 0.24), 0.5, 0.1),
        "sensor": L.material("AH1Z_Sensor", (0.30, 0.31, 0.32), 0.45, 0.3),
        "lens": L.material("AH1Z_Lens", (0.08, 0.05, 0.12), 0.05, 0.6),
        "stencil": L.material("AH1Z_Stencil", (0.06, 0.06, 0.06), 0.7),
        "flash": L.material("AH1Z_Flash", (1.0, 0.75, 0.3), 0.5, emission=(1.0, 0.6, 0.2)),
        "light_red": L.material("AH1Z_NavRed", (0.8, 0.05, 0.05), 0.3, emission=(1.0, 0.0, 0.0)),
        "light_green": L.material("AH1Z_NavGreen", (0.05, 0.8, 0.1), 0.3, emission=(0.0, 1.0, 0.0)),
    }


# --- hull ------------------------------------------------------------------------------------------
# (x, y_bottom, y_widest, y_top, half_width, n_top, n_bottom). Top and bottom from the side view,
# widths from the top view. The canopy is part of the hull: its faces above CANOPY_SILL get glass.
HULL = [
    (0.30, 1.12, 1.58, 2.00, 0.34, 2.6, 2.6),
    (0.50, 1.04, 1.55, 2.04, 0.41, 2.6, 2.6),
    (1.00, 0.88, 1.52, 2.10, 0.46, 2.3, 2.6),
    (1.40, 0.78, 1.55, 2.45, 0.48, 2.0, 2.6),
    (1.80, 0.68, 1.58, 2.66, 0.50, 1.9, 2.7),
    (2.50, 0.57, 1.62, 2.78, 0.50, 1.9, 2.8),
    (3.20, 0.52, 1.66, 2.83, 0.51, 1.9, 2.8),
    (3.90, 0.50, 1.70, 2.87, 0.53, 2.0, 2.8),
    (4.50, 0.50, 1.74, 2.95, 0.55, 2.3, 2.8),
    (5.50, 0.52, 1.76, 3.00, 0.56, 2.5, 2.8),
    (6.50, 0.58, 1.76, 2.95, 0.55, 2.5, 2.8),
    (7.50, 0.72, 1.72, 2.72, 0.49, 2.5, 2.6),
    (8.50, 0.86, 1.64, 2.30, 0.36, 2.4, 2.4),
    (9.50, 0.98, 1.56, 2.07, 0.29, 2.4, 2.4),
    (12.0, 1.22, 1.64, 2.05, 0.23, 2.4, 2.4),
    (13.5, 1.42, 1.74, 2.06, 0.17, 2.4, 2.4),
    (14.4, 1.56, 1.80, 2.08, 0.11, 2.4, 2.4),
]
hull_loft = L.Loft(HULL)
CANOPY_X = (1.02, 3.95)
FRAME_X = (2.30, 2.42)       # the bow between the two cockpits


def canopy_sill(x):
    """y of the canopy's lower edge (side view: 1.95 at x 1.15 rising to 2.2 at x 3.6)."""
    return 1.95 + 0.25 * max(0.0, min(1.0, (x - 1.15) / 2.45))


def is_glass(x, y, s):
    if not (CANOPY_X[0] < x < CANOPY_X[1]):
        return False
    if FRAME_X[0] < x < FRAME_X[1]:
        return False
    if abs(s) < 0.035 and x < FRAME_X[0]:     # the windscreen's centre post
        return False
    edge = 0.06 if x < 1.25 or x > 3.85 else 0.0
    return y > canopy_sill(x) + 0.03 + edge


def build_hull(m):
    L.clear(["AH1Z_Hull"])
    xs = span(0.30, 1.0, 0.05) + span(1.03, 4.5, 0.06)[1:] + span(4.6, 9.5, 0.15)[1:] + span(9.8, 14.4, 0.4)[1:]
    xs = sorted(set(xs + [CANOPY_X[0], CANOPY_X[1], FRAME_X[0], FRAME_X[1]]))
    hull = loft_mesh("AH1Z_Hull", hull_loft, xs, 32, m["skin"])
    me = hull.data
    me.materials.append(m["glass"])
    for p in me.polygons:
        c = p.center
        x, y, s = X_MAST - c.y, c.z, c.x
        if is_glass(x, y, s) and p.normal.z > -0.2:
            p.material_index = 1
    return hull


def build_canopy_frame(m):
    """Frame strips along the canopy edges and the bow between the cockpits."""
    L.clear(["AH1Z_CanopyFrame"])
    parts = []

    def on_hull(x, y, side, out=0.012):
        return D(x, y, side * (hull_loft.half_width(x, y) + out))
    for side in (1, -1):
        pts = [on_hull(x, canopy_sill(x) + 0.03, side) for x in span(1.05, 3.92, 0.1)]
        parts.append(tube("AH1Z_CanopyFrame_Sill%d" % side, pts, 0.022, 6, m["frame"]))
    # the bow and the top spine
    for x in (2.36, 1.06, 3.93):
        yb, yc, yt, W, nt, nb = hull_loft.sec(x)
        pts = []
        for i in range(13):
            y = canopy_sill(x) + (yt - canopy_sill(x)) * math.sin(math.pi / 2 * i / 12)
            pts.append((x, y))
        right = [on_hull(x, y, 1) for (x, y) in pts]
        left = [on_hull(x, y, -1) for (x, y) in reversed(pts)]
        top = D(x, yt + 0.01, 0)
        parts.append(tube("AH1Z_CanopyFrame_Bow%.1f" % x, right[:-1] + [top] + left[1:], 0.03 if x > 2 else 0.025, 6, m["frame"]))
    spine = [D(x, hull_loft.sec(x)[2] + 0.012, 0) for x in span(1.2, 3.9, 0.1)]
    parts.append(tube("AH1Z_CanopyFrame_Spine", spine, 0.018, 6, m["frame"]))
    # the windscreen centre post
    post = [D(x, hull_loft.sec(x)[2] + 0.012, 0.0) for x in span(1.04, 1.70, 0.08)]
    parts.append(tube("AH1Z_CanopyFrame_Post", post, 0.02, 6, m["frame"]))
    return [L.join("AH1Z_CanopyFrame", parts)]


# --- transmission fairing, engine nacelles, intakes, exhausts -------------------------------------
DOGHOUSE = [
    (3.90, 2.72, 2.80, 2.88, 0.20, 2.2, 2.0),
    (4.20, 2.60, 2.90, 3.12, 0.38, 2.4, 2.0),
    (4.55, 2.60, 2.95, 3.40, 0.41, 2.8, 2.0),
    (4.90, 2.60, 3.00, 3.72, 0.42, 3.2, 2.0),
    (5.80, 2.60, 3.00, 3.85, 0.42, 3.2, 2.0),
    (6.60, 2.60, 2.95, 3.52, 0.40, 3.0, 2.0),
    (7.50, 2.50, 2.85, 3.30, 0.36, 2.6, 2.0),
    (8.00, 2.40, 2.70, 3.05, 0.30, 2.4, 2.0),
    (8.60, 2.25, 2.40, 2.55, 0.14, 2.2, 2.0),
]
doghouse_loft = L.Loft(DOGHOUSE)
# the T700 nacelles beside the doghouse, above the wing roots (side view y 2.0-2.95). The front is
# open: the outer skin rolls over a rounded lip into a duct that ends at the engine face.
NACELLE = [
    (4.82, 2.07, 2.47, 2.87, 0.25, 2.0, 2.0),
    (5.00, 2.04, 2.47, 2.92, 0.27, 2.0, 2.0),
    (7.60, 2.04, 2.47, 2.93, 0.27, 2.0, 2.0),
    (8.40, 2.10, 2.47, 2.85, 0.24, 2.0, 2.0),
    (8.95, 2.22, 2.50, 2.78, 0.19, 2.0, 2.0),
]
nacelle_loft = L.Loft(NACELLE)
NACELLE_S = 0.80
# lip and duct: (x, y_bottom, y_top, half_width), elliptic sections round y 2.47
INTAKE_LIP = [(4.775, 2.10, 2.84, 0.232), (4.755, 2.14, 2.80, 0.205), (4.765, 2.18, 2.76, 0.180), (4.80, 2.20, 2.74, 0.166),
              (4.88, 2.215, 2.725, 0.158)]
INTAKE_DUCT = [(5.10, 2.24, 2.70, 0.146), (5.35, 2.265, 2.675, 0.135), (5.50, 2.275, 2.665, 0.130)]
ENGINE_FACE_X = 5.50


def _ring_pts(x, yb, yt, W, s0, n=12, ring=None):
    if ring is None:
        lo = L.Loft([(x - 1, yb, 2.47, yt, W, 2.0, 2.0), (x + 1, yb, 2.47, yt, W, 2.0, 2.0)])
        ring = lo.ring(x, n)
    return [D(x, y, s + s0) for (y, s) in ring]


def _nacelle(name, side, m):
    """Outer skin (back to front), lip, duct; one mesh, the duct in the dark duct colour."""
    s0 = side * NACELLE_S
    n = 12
    rings, mats_ = [], []
    for x in reversed(span(4.82, 8.95, 0.1)):
        rings.append(_ring_pts(x, 0, 0, 0, s0, n, nacelle_loft.ring(x, n)))
        mats_.append(0)
    for (x, yb, yt, W) in INTAKE_LIP:
        rings.append(_ring_pts(x, yb, yt, W, s0, n))
        mats_.append(0)
    for (x, yb, yt, W) in INTAKE_DUCT:
        rings.append(_ring_pts(x, yb, yt, W, s0, n))
        mats_.append(1)
    k = 2 * n
    verts = [v for r in rings for v in r]
    faces, fm = [], []
    for a in range(len(rings) - 1):
        for i in range(k):
            j = (i + 1) % k
            faces.append((a * k + i, a * k + j, (a + 1) * k + j, (a + 1) * k + i))
            fm.append(mats_[a + 1])
    c = len(verts)                         # back cap (the exhaust pipe sits on it)
    verts.append(D(8.95, 2.50, s0))
    for i in range(k):
        faces.append((c, i, (i + 1) % k))
        fm.append(0)
    ob = mesh(name, verts, faces, m["skin"])
    ob.data.materials.append(m["duct"])
    for p, mi in zip(ob.data.polygons, fm):
        p.material_index = mi
    L.fix_normals(ob)
    return ob


def _engine_face(name, side, m):
    """The T700's inlet: a dark disc, a pointed spinner and twelve radial struts/guide vanes."""
    s0 = side * NACELLE_S
    x = ENGINE_FACE_X
    c = D(x, 2.47, s0)
    parts = [cyl(name + "_Disc", c + Vector((0, -0.01, 0)), c, 0.18, segs=24, mat=m["dark"])]
    parts.append(cyl(name + "_Spinner", c, D(x - 0.16, 2.47, s0), 0.07, 0.008, segs=16, mat=m["metal"]))
    for k in range(12):
        a = k * math.pi / 6
        d = Vector((math.cos(a) * 0.125, 0, math.sin(a) * 0.20))
        v = box(name + "_Vane%d" % k, c + d * 0.6 + Vector((0, 0.012, 0)), (0.012, 0.02, 0.16), m["steel"])
        v.rotation_euler = (0, -a + math.pi / 2, 0)
        parts.append(v)
    # the inlet screen's ring and cross wires just inside the lip (FOD screen)
    ring = [D(4.92, 2.47 + 0.245 * math.cos(2 * math.pi * j / 24), s0 + 0.153 * math.sin(2 * math.pi * j / 24)) for j in range(25)]
    parts.append(tube(name + "_ScreenRing", ring, 0.008, 6, m["steel"], cap=False))
    for k in range(4):
        a = k * math.pi / 4
        p0 = D(4.92, 2.47 + 0.24 * math.cos(a), s0 + 0.15 * math.sin(a))
        p1 = D(4.92, 2.47 - 0.24 * math.cos(a), s0 - 0.15 * math.sin(a))
        parts.append(cyl(name + "_Wire%d" % k, p0, p1, 0.004, segs=5, mat=m["steel"]))
    return L.join(name, parts)


def build_deck(m):
    L.clear(["AH1Z_Doghouse", "AH1Z_Nacelle", "AH1Z_Intake", "AH1Z_Exhaust", "AH1Z_Pylon", "AH1Z_EngineFace"])
    parts = [loft_mesh("AH1Z_Doghouse", doghouse_loft, span(3.90, 8.6, 0.08), 18, m["skin"])]
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        parts.append(_nacelle("AH1Z_Nacelle_" + sfx, side, m))
        parts.append(_engine_face("AH1Z_EngineFace_" + sfx, side, m))
        # the exhaust: IR suppressor turning up and out at the back of the nacelle, a slotted
        # mixer ring inside its mouth
        p = [D(8.70, 2.55, side * NACELLE_S), D(8.98, 2.63, side * (NACELLE_S + 0.03)), D(9.18, 2.76, side * (NACELLE_S + 0.09)),
             D(9.30, 2.86, side * (NACELLE_S + 0.13))]
        parts.append(tube("AH1Z_Exhaust_" + sfx, p, 0.17, 20, m["exhaust"], cap=False, radii=[0.17, 0.175, 0.185, 0.19]))
        d = (p[3] - p[2]).normalized()
        parts.append(cyl("AH1Z_ExhaustIn_" + sfx, p[2] - d * 0.05, p[3] - d * 0.03, 0.18, segs=20, mat=m["dark"]))
        parts.append(cyl("AH1Z_ExhaustCone_" + sfx, p[3] - d * 0.25, p[3] - d * 0.02, 0.09, 0.03, segs=14, mat=m["exhaust"]))
        lip = [p[3] + (Vector((math.cos(2 * math.pi * j / 20), 0, math.sin(2 * math.pi * j / 20))) -
               d * Vector((math.cos(2 * math.pi * j / 20), 0, math.sin(2 * math.pi * j / 20))).dot(d)).normalized() * 0.19
               for j in range(21)]
        parts.append(tube("AH1Z_ExhaustLip_" + sfx, lip, 0.012, 6, m["exhaust"], cap=False))
        # the fairing joining the nacelle to the doghouse
        parts.append(loft_mesh("AH1Z_Pylon_" + sfx, L.Loft([(5.0, 2.55, 2.70, 2.85, 0.28, 2, 2), (7.5, 2.55, 2.70, 2.85, 0.28, 2, 2)]),
                               span(5.0, 7.5, 0.5), 8, m["skin"], s_offset=side * 0.48))
    # the mast fairing on top of the doghouse and the antennas/air-data boom
    parts.append(cyl("AH1Z_Pylon_Mast", D(X_MAST, 3.78), D(X_MAST, 3.98), 0.28, 0.20, 20, m["skin"]))
    return parts


# --- stub wings and stores ------------------------------------------------------------------------
WING_Y = 2.00
WING_ROOT = (4.35, 6.30, 0.50)       # le, te, |s|
WING_TIP = (4.60, 6.00, 2.15)
STATIONS = {"in": 1.05, "out": 1.68}  # pylon |s|
POD = dict(x0=4.45, x1=6.30, y=1.66, r=0.21)
HELLFIRE = dict(x0=4.30, x1=5.93, r=0.089, ys=(1.40, 1.07), ds=(-0.17, 0.17))


def build_wings(m):
    L.clear(["AH1Z_Wing", "AH1Z_Pylon_", "AH1Z_Pod", "AH1Z_Rail", "AH1Z_Launcher", "AH1Z_Hellfire", "AH1Z_Tip"])
    parts, hellfires = [], []
    up = Ddir(0, 1)
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        secs = []
        for (le, te, s) in (WING_ROOT, WING_TIP):
            a = D(le, WING_Y, side * s)
            secs.append((a, Ddir(1, 0), up, te - le, 0.13))
        parts.append(wing("AH1Z_Wing_" + sfx, secs, m["skin"]))
        # wingtip station: an LAU-7 Sidewinder rail fairing (empty) and the anti-collision light
        parts.append(cyl("AH1Z_Tip_" + sfx, D(4.55, WING_Y - 0.08, side * 2.17), D(6.10, WING_Y - 0.08, side * 2.17), 0.07, segs=12, mat=m["skin"]))
        parts.append(sphere("AH1Z_TipLight_" + sfx, D(5.2, WING_Y + 0.02, side * 2.19), 0.04, 10, 6,
                            m["light_green"] if side > 0 else m["light_red"]))
        for st, s in STATIONS.items():
            ss = side * s
            parts.append(fbox("AH1Z_Pylon_%s%s" % (st, sfx), 5.30, WING_Y - 0.17, ss, (0.07, 0.95, 0.26), m["skin"], bevel=0.02))
        # inboard: LAU-61 pod of 19 Hydra 70, dark tube openings at both ends
        ss = side * STATIONS["in"]
        P = POD
        pod_pts = [D(P["x0"] - 0.10, P["y"], ss), D(P["x0"], P["y"], ss), D(P["x1"], P["y"], ss), D(P["x1"] + 0.05, P["y"], ss)]
        parts.append(tube("AH1Z_Pod_" + sfx, pod_pts, P["r"], 20, m["pod"], radii=[P["r"] * 0.80, P["r"], P["r"], P["r"] * 0.92]))
        for xe, d in ((P["x0"] - 0.105, -1), (P["x1"] + 0.055, 1)):
            for (ry, rs) in [(0, 0)] + [(0.07 * math.cos(a), 0.07 * math.sin(a)) for a in [k * math.pi / 3 for k in range(6)]] + \
                    [(0.135 * math.cos(a), 0.135 * math.sin(a)) for a in [k * math.pi / 6 for k in range(12)]]:
                if d < 0 and math.hypot(ry, rs) > 0.15:
                    continue
                parts.append(cyl("AH1Z_PodTube_%s%.2f%.2f%d" % (sfx, ry, rs, d), D(xe - d * 0.03, P["y"] + ry, ss + rs),
                                 D(xe + d * 0.002, P["y"] + ry, ss + rs), 0.026, segs=8, mat=m["dark"]))
        # outboard: M299 launcher, four AGM-114 Hellfires in two rows
        ss = side * STATIONS["out"]
        H = HELLFIRE
        parts.append(fbox("AH1Z_Launcher_" + sfx, 5.10, 1.62, ss, (0.16, 1.55, 0.14), m["pod"], bevel=0.02))
        parts.append(fbox("AH1Z_Launcher_Spine" + sfx, 5.10, 1.25, ss, (0.06, 1.45, 0.30), m["pod"], bevel=0.01))
        for row, y in enumerate(H["ys"]):
            for ds in H["ds"]:
                parts.append(fbox("AH1Z_Rail_%s%d%.2f" % (sfx, row, ds), 5.10, y + H["r"] + 0.025, ss + ds, (0.05, 1.45, 0.05), m["steel"]))
                hellfires.append((row, side, ds, _hellfire(D(H["x0"], y, ss + ds), H["x1"] - H["x0"], H["r"], m)))
    parts = [L.join("AH1Z_Wing", parts)]
    # firing order (as the AH-64's): upper row first, inboard rail first, left before right
    hellfires.sort(key=lambda h: (h[0], h[2] * h[1], h[1]))
    hf = []
    for i, (_, side, ds, ob) in enumerate(hellfires):
        ob.name = "AH1Z_Hellfire_%d" % (i + 1)
        ob.data.name = ob.name
        hf.append(ob)
    return parts + hf


def _hellfire(nose, length, r, m):
    """One AGM-114 lying along -x (nose forward) from `nose`."""
    tail = nose + Ddir(length, 0)
    body = tube("AH1Z_Hf_Body", [nose + Ddir(-0.02, 0), nose + Ddir(0.10, 0), nose + Ddir(0.22, 0), tail], r, 14, m["missile"],
                radii=[0.02, r * 0.75, r, r])
    seeker = sphere("AH1Z_Hf_Seeker", nose + Ddir(0.02, 0), r * 0.55, 12, 6, m["lens"])
    fins = []
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        d = Vector((math.cos(a), 0, math.sin(a)))
        for (x0, x1, h) in ((0.30, 0.48, 0.07), (length - 0.20, length - 0.02, 0.06)):
            c = nose + Ddir((x0 + x1) / 2, 0) + d * (r + h / 2 - 0.01)
            f = box("AH1Z_Hf_Fin", c, (0.008, x1 - x0, h), m["missile"])
            f.rotation_euler = (0, -a + math.pi / 2, 0)
            fins.append(f)
    return L.join("AH1Z_Hf", [body, seeker] + fins)


# --- tail ------------------------------------------------------------------------------------------

def build_tail(m):
    L.clear(["AH1Z_Fin", "AH1Z_Stab", "AH1Z_Ventral", "AH1Z_TailGearbox", "AH1Z_TailLight"])
    lat = Vector((1, 0, 0))
    secs = []
    for (y, le, te) in ((1.90, 12.70, 14.72), (2.60, 13.60, 14.66), (3.12, 14.20, 14.64)):
        a, b = D(le, y), D(te, y)
        secs.append((a, b - a, lat, (b - a).length, 0.15))
    fin = wing("AH1Z_Fin", secs, m["skin"])
    vsecs = []
    for (y, le, te) in ((1.62, 13.35, 14.30), (1.02, 14.40, 14.82)):
        a, b = D(le, y), D(te, y)
        vsecs.append((a, b - a, lat, (b - a).length, 0.12))
    ventral = wing("AH1Z_Ventral", vsecs, m["skin"])
    T = TAIL_ROTOR
    # the 90-degree gearbox in a fairing on the fin tip, its output housing reaching out to the
    # rotor hub on the port side (the rotor sits on it, as on the Apache)
    gb = L.join("AH1Z_TailGearbox", [
        sphere("AH1Z_TailGearboxBody", D(T["x"] + 0.02, T["y"], 0.0), 0.19, 18, 10, m["skin"], scale=(0.85, 1.7, 1.15)),
        cyl("AH1Z_TailGearboxOut", D(T["x"], T["y"], -0.02), D(T["x"], T["y"], T["s"] + 0.10), 0.14, 0.10, 18, m["skin"]),
        cyl("AH1Z_TailGearboxCap", D(T["x"], T["y"], T["s"] + 0.10), D(T["x"], T["y"], T["s"] + 0.07), 0.10, 0.08, 18, m["metal"]),
        loft_mesh("AH1Z_TailFinCap", L.Loft([(13.95, 2.95, 3.12, 3.30, 0.07, 2.0, 2.0), (14.45, 2.98, 3.18, 3.38, 0.10, 2.0, 2.0),
                                              (14.78, 3.05, 3.18, 3.30, 0.05, 2.0, 2.0)]), span(13.95, 14.78, 0.08), 10, m["skin"]),
    ])
    sec = []
    for s in (-1.62, 0.0, 1.62):
        le = D(11.95 + abs(s) * 0.40, 1.68, s)
        chord = 1.15 - abs(s) * 0.40
        sec.append((le, Ddir(1, 0), Ddir(0, 1), chord, 0.13))
    stab = wing("AH1Z_Stab", sec, m["skin"])
    light = sphere("AH1Z_TailLight", D(14.95, 3.25), 0.04, 10, 6, m["light_red"])
    return [fin, ventral, gb, stab, light]


# --- skids -------------------------------------------------------------------------------------------
SKID_X = (2.45, 5.55)
CROSS_X = (3.65, 5.35)


def build_skids(m):
    L.clear(["AH1Z_Skid", "AH1Z_Cross"])
    parts = []
    for side in (1, -1):
        s = side * SKID_TRACK
        pts = []
        for k in range(7):        # upturned toe
            a = math.radians(15 * k)
            pts.append(D(SKID_X[0] - 0.32 * math.sin(a), 0.05 + 0.32 * (1 - math.cos(a)), s))
        pts.reverse()
        x = SKID_X[0] + 0.3
        while x < SKID_X[1]:
            pts.append(D(x, 0.05, s))
            x += 0.5
        pts.append(D(SKID_X[1], 0.05, s))
        parts.append(tube("AH1Z_Skid_%d" % side, pts, 0.05, 12, m["steel"]))
    for k, xc in enumerate(CROSS_X):
        belly = hull_loft.sec(xc)[0] + 0.05
        prof = []
        for i in range(9):
            t = i / 8.0
            s = SKID_TRACK * (1 - t)
            y = 0.07 + (belly - 0.07) * math.sin(math.pi / 2 * min(1.0, t * 1.6))
            prof.append((s, y))
        pts = [D(xc, y, -s) for (s, y) in prof] + [D(xc, y, s) for (s, y) in reversed(prof[:-1])]
        parts.append(tube("AH1Z_Cross_%d" % k, pts, 0.05, 12, m["steel"]))
    return [L.join("AH1Z_Skids", parts)]


# --- rotors ------------------------------------------------------------------------------------------

def _blade(name, r0, r1, chord, m, droop=0.15, tip_sweep=0.35):
    """A blade along +X from the hub, chord along Y."""
    secs = []
    n = 14
    for i in range(n + 1):
        r = r0 + (r1 - r0) * i / n
        c, sweep = chord, 0.0
        if r > r1 - 0.55:
            t = (r - (r1 - 0.55)) / 0.55
            c = chord * (1 - 0.45 * t)
            sweep = tip_sweep * t * t
        if r < r0 + 0.6:
            c = chord * (0.55 + 0.45 * (r - r0) / 0.6)
        le = Vector((r, c * 0.25 - sweep, -droop * (r - r0) / (r1 - r0)))
        secs.append((le, Vector((0, -1, 0)), Vector((0, 0, 1)), c, 0.10))
    return wing(name, secs, m["blade"])


def _tail_blade(name, m):
    """Tail blade along local +Z from the tail hub (spins about local X), chord along Y."""
    secs = []
    r0, r1, c = 0.16, TAIL_ROTOR["r"], 0.25
    for i in range(6):
        r = r0 + (r1 - r0) * i / 5
        cc = c if r > 0.4 else c * 0.7
        secs.append((Vector((0, cc * 0.3, r)), Vector((0, -1, 0)), Vector((1, 0, 0)), cc, 0.11))
    return wing(name, secs, m["blade"])


def build_rotors(m):
    L.clear(["AH1Z_Rotor", "AH1Z_MainRotor", "AH1Z_Mast", "AH1Z_Swash", "AH1Z_TailRotor", "AH1Z_TailShaft"])
    hz = HUB_Y
    base = L.empty("AH1Z_Rotor", (0, 0, hz), col=COL, size=1.0)
    spin = L.empty("AH1Z_Rotor_Spin", (0, 0, 0), base, col=COL, size=0.8)
    blades = []
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        b = _blade("AH1Z_Blade_%d" % k, 0.95, MAIN_R, 0.58, m)
        arm = box("AH1Z_HubArm_%d" % k, (0, 0, 0), (1.0, 0.16, 0.07), m["dark"], bevel=0.01)
        arm.data.transform(Matrix.Translation((0.5, 0, 0)))
        grip = box("AH1Z_HubGrip_%d" % k, (0, 0, 0), (0.55, 0.20, 0.13), m["metal"], bevel=0.02)
        grip.data.transform(Matrix.Translation((0.95, 0, 0)))
        damper = cyl("AH1Z_HubDamper_%d" % k, Vector((0.35, 0.16, 0.0)), Vector((0.95, 0.12, 0.0)), 0.045, segs=10, mat=m["steel"])
        link = cyl("AH1Z_HubLink_%d" % k, Vector((0.80, -0.25, -0.05)), Vector((0.30, -0.25, -0.38)), 0.018, segs=8, mat=m["steel"])
        one = L.join("AH1Z_BladeSet_%d" % k, [b, arm, grip, damper, link])
        one.data.transform(Matrix.Rotation(a, 4, 'Z'))
        blades.append(one)
    cap = cyl("AH1Z_HubCap", Vector((0, 0, -0.08)), Vector((0, 0, 0.18)), 0.26, 0.20, segs=24, mat=m["metal"])
    nut = cyl("AH1Z_HubNut", Vector((0, 0, 0.18)), Vector((0, 0, 0.30)), 0.10, 0.07, segs=16, mat=m["steel"])
    rotor = L.join("AH1Z_MainRotor", blades + [cap, nut])
    rotor.parent = spin
    rotor.location = (0, 0, 0)
    mast = cyl("AH1Z_Mast", D(X_MAST, 3.85), Vector((0, 0, hz)), 0.10, segs=16, mat=m["metal"])
    swash = cyl("AH1Z_Swash", Vector((0, 0, hz - 0.30)), Vector((0, 0, hz - 0.24)), 0.30, segs=24, mat=m["steel"])
    # tail rotor: four blades in two stacked pairs, spinning about the lateral axis
    T = TAIL_ROTOR
    tc = D(T["x"], T["y"], T["s"])
    tbase = L.empty("AH1Z_TailRotor_Hub", tc, col=COL, size=0.5)
    tspin = L.empty("AH1Z_TailRotor_Spin", (0, 0, 0), tbase, col=COL, size=0.4)
    tparts = []
    for k in range(4):
        bl = _tail_blade("AH1Z_TailBlade_%d" % k, m)
        bl.data.transform(Matrix.Translation((-0.06 * (k % 2), 0, 0)) @ Matrix.Rotation(k * math.pi / 2, 4, 'X'))
        tparts.append(bl)
    tparts.append(cyl("AH1Z_TailHubC", Vector((0.08, 0, 0)), Vector((-0.16, 0, 0)), 0.09, segs=16, mat=m["metal"]))
    trot = L.join("AH1Z_TailRotor", tparts)
    trot.parent = tspin
    trot.location = (0, 0, 0)
    shaft = cyl("AH1Z_TailShaft", D(T["x"], T["y"], T["s"] + 0.08), tc, 0.045, segs=12, mat=m["steel"])
    return [base, mast, swash, tbase, shaft]


# --- nose: TSS sensor turret and the M197 chin gun ---------------------------------------------------
TSS = dict(x=0.31, y=1.50, r=0.33)
GUN_PIVOT = (1.62, 0.84)       # x, y of the turret's elevation axis
GUN_MUZZLE_X = -0.20


def build_nose(m):
    L.clear(["AH1Z_TSS", "DoorGun", "AH1Z_Turret"])
    T = TSS
    c = D(T["x"], T["y"])
    ball = sphere("AH1Z_TSS_Ball", c, T["r"], 24, 12, m["sensor"], scale=(1.0, 0.95, 1.0))
    win = []
    for k, (ds, dy, w) in enumerate(((0.12, 0.08, 0.13), (-0.12, 0.08, 0.13), (0.0, -0.14, 0.11))):
        p = c + Vector((ds, T["r"] * 0.93, dy))
        win.append(cyl("AH1Z_TSS_Win%d" % k, p - Vector((0, 0.04, 0)), p + Vector((0, 0.035, 0)), w * 0.5, segs=14, mat=m["lens"]))
    collar = cyl("AH1Z_TSS_Collar", D(T["x"] + 0.12, T["y"]), D(T["x"] + 0.02, T["y"]), 0.345, 0.35, 24, m["skin"])
    hood = loft_mesh("AH1Z_TSS_Hood", L.Loft([(0.03, 1.74, 1.86, 1.96, 0.16, 2.0, 2.0), (0.15, 1.66, 1.86, 2.00, 0.27, 2.2, 2.0),
                                                (0.40, 1.62, 1.86, 2.03, 0.35, 2.4, 2.0)]), span(0.03, 0.40, 0.06), 12, m["skin"])
    parts = [ball, collar, hood] + win
    # turret housing under the front cockpit
    gx, gy = GUN_PIVOT
    housing = sphere("AH1Z_Turret", D(gx, gy + 0.10), 0.30, 20, 10, m["skin"], scale=(1.0, 1.25, 0.75))
    parts.append(housing)
    # the gun hierarchy (as the AH-64's): barrels along +Y (forward)
    piv = D(gx, gy)
    mount = L.empty("DoorGun_Mount_L", piv, col=COL, size=0.15)
    yaw = L.empty("DoorGun_Yaw_L", (0, 0, 0), mount, col=COL, size=0.12)
    pitch = L.empty("DoorGun_Pitch_L", (0, 0, 0), yaw, col=COL, size=0.10)
    for k, v in (("yaw_min_deg", -110.0), ("yaw_max_deg", 110.0), ("pitch_min_deg", -50.0), ("pitch_max_deg", 18.0)):
        yaw[k] = v
    length = gx - GUN_MUZZLE_X
    g = []
    g.append(cyl("DoorGun_Breech", Vector((0, -0.45, -0.02)), Vector((0, 0.25, -0.02)), 0.12, segs=16, mat=m["dark"]))
    g.append(box("DoorGun_Cradle", (0, -0.1, 0.05), (0.26, 0.6, 0.12), m["dark"], bevel=0.02))
    for k in range(3):        # M197: three barrels in a ring
        a = math.pi / 2 + k * 2 * math.pi / 3
        off = Vector((0.045 * math.cos(a), 0, 0.045 * math.sin(a)))
        g.append(cyl("DoorGun_Barrel%d" % k, Vector((0, 0.2, 0)) + off, Vector((0, length, 0)) + off, 0.022, segs=8, mat=m["steel"]))
    g.append(cyl("DoorGun_Clamp", Vector((0, length - 0.35, 0)), Vector((0, length - 0.30, 0)), 0.085, segs=12, mat=m["steel"]))
    g.append(cyl("DoorGun_Clamp2", Vector((0, 0.9, 0)), Vector((0, 0.96, 0)), 0.085, segs=12, mat=m["steel"]))
    gun = L.join("DoorGun_Gun_L", g)
    gun.parent = pitch
    flash = cyl("DoorGun_Flash_L", Vector((0, length, 0)), Vector((0, length + 0.45, 0)), 0.10, 0.01, segs=10, mat=m["flash"])
    flash.parent = pitch
    return parts + [mount]


# --- cockpit: tandem seats, panels, crew ----------------------------------------------------------
FRONT_SEAT = (2.05, 1.45, 0.0)      # x, pan y, s (the gunner)
REAR_SEAT = (3.40, 1.64, 0.0)       # the pilot, higher
PIT_FLOOR = (1.00, 1.22)            # front, rear cockpit floor y


def pilot_eye():
    return D(REAR_SEAT[0] - 0.12, REAR_SEAT[1] + 0.82)


def gunner_eye():
    return D(FRONT_SEAT[0] - 0.12, FRONT_SEAT[1] + 0.82)


def _crew(name, seat, m, floor, hands=((-0.42, 0.10), (-0.30, -0.05))):
    x, y, s = seat

    def P(fwd, up, lat):
        return D(x - fwd, y + up, s + lat)
    parts = []
    for k in (1, -1):
        hip, knee, foot = (0.0, 0.10, k * 0.11), (0.45, 0.12, k * 0.12), (0.58, floor - y + 0.07, k * 0.13)
        parts.append(tube(name + "_Thigh%d" % k, [P(*hip), P(*knee)], 0.075, 10, m["flight_suit"]))
        parts.append(tube(name + "_Shin%d" % k, [P(*knee), P(*foot)], 0.058, 10, m["flight_suit"]))
        parts.append(tube(name + "_Boot%d" % k, [P(foot[0] - 0.05, foot[1], foot[2]), P(foot[0] + 0.16, foot[1] - 0.02, foot[2])], 0.055, 8, m["dark"]))
    parts.append(tube(name + "_Torso", [P(0.0, 0.12, 0), P(-0.06, 0.55, 0)], 0.17, 12, m["flight_suit"], radii=[0.16, 0.19]))
    parts.append(tube(name + "_Vest", [P(0.04, 0.22, 0), P(-0.02, 0.50, 0)], 0.2, 12, m["canvas"], radii=[0.19, 0.21]))
    parts.append(tube(name + "_Shoulders", [P(-0.06, 0.56, -0.2), P(-0.06, 0.56, 0.2)], 0.09, 10, m["flight_suit"]))
    parts.append(tube(name + "_Neck", [P(-0.06, 0.58, 0), P(-0.04, 0.70, 0)], 0.05, 8, m["skin_face"]))
    parts.append(sphere(name + "_Head", P(-0.03, 0.80, 0), 0.10, 14, 8, m["skin_face"]))
    parts.append(sphere(name + "_Helmet", P(-0.05, 0.83, 0), 0.13, 16, 8, m["helmet"], scale=(1.0, 1.0, 0.95)))
    parts.append(tube(name + "_Visor", [P(0.07, 0.82, -0.08), P(0.08, 0.82, 0.08)], 0.035, 8, m["dark"]))
    for k, (hf, hu) in zip((1, -1), hands):
        sh, hand = (-0.06, 0.54, k * 0.21), (-hf, hu, k * 0.18)
        elbow = ((sh[0] + hand[0]) / 2 - 0.05, (sh[1] + hand[1]) / 2 - 0.12, k * 0.25)
        parts.append(tube(name + "_Arm%d" % k, [P(*sh), P(*elbow)], 0.05, 8, m["flight_suit"]))
        parts.append(tube(name + "_Fore%d" % k, [P(*elbow), P(*hand)], 0.042, 8, m["flight_suit"]))
        parts.append(sphere(name + "_Hand%d" % k, P(*hand), 0.045, 8, 6, m["dark"]))
    return L.join(name, parts)


def _seat(name, seat, floor, m):
    """Crashworthy armoured seat: bucket with cushions, headrest, side armour wings, harness."""
    x, y, s = seat
    parts = [
        fbox(name + "_Pan", x - 0.02, y - 0.06, s, (0.46, 0.44, 0.06), m["seat"], bevel=0.015),
        fbox(name + "_Cushion", x - 0.04, y - 0.01, s, (0.40, 0.40, 0.05), m["cushion"], bevel=0.02),
        fbox(name + "_Back", x + 0.25, y + 0.33, s, (0.46, 0.07, 0.68), m["seat"], bevel=0.015),
        fbox(name + "_BackPad", x + 0.20, y + 0.34, s, (0.38, 0.05, 0.52), m["cushion"], bevel=0.02),
        fbox(name + "_Head", x + 0.22, y + 0.80, s, (0.26, 0.10, 0.18), m["cushion"], bevel=0.03),
        fbox(name + "_Armour", x + 0.31, y + 0.33, s, (0.54, 0.05, 0.72), m["panel"], bevel=0.01),
        fbox(name + "_Base", x + 0.02, (y + floor) / 2 - 0.06, s, (0.34, 0.34, max(y - floor - 0.12, 0.05)), m["panel"]),
    ]
    for side in (1, -1):
        parts.append(fbox(name + "_Wing%d" % side, x + 0.05, y + 0.12, s + side * 0.25, (0.03, 0.42, 0.30), m["interior"], bevel=0.01))
        # shoulder straps over the backrest and the lap belt
        parts.append(tube(name + "_Strap%d" % side, [D(x + 0.22, y + 0.66, s + side * 0.10), D(x + 0.12, y + 0.40, s + side * 0.12),
                                                    D(x + 0.02, y + 0.10, s + side * 0.06)], 0.018, 5, m["strap"]))
    parts.append(tube(name + "_Lap", [D(x + 0.10, y + 0.02, s - 0.22), D(x - 0.02, y + 0.10, s), D(x + 0.10, y + 0.02, s + 0.22)],
                      0.018, 5, m["strap"]))
    return parts


def _mfd_image():
    """A 768 x 256 atlas, three displays: flight (horizon, tapes), moving map, TSS FLIR picture."""
    name = "AH1Z_MFD"
    img = bpy.data.images.get(name)
    if img is not None:
        return img
    w, h = 768, 256
    img = bpy.data.images.new(name, w, h)
    px = [0.0] * (w * h * 4)
    for y in range(h):
        for x in range(w):
            if x < 256:
                c = (0.10, 0.32, 0.62) if y > 128 + (x - 128) * 0.06 else (0.42, 0.26, 0.10)
                if x < 40 or x > 216:
                    c = (0.03, 0.03, 0.03)
                    if y % 16 == 0 and (x < 34 or x > 222):
                        c = (0.8, 0.8, 0.8)
                if 40 <= x <= 216 and (y - 128) % 22 == 0 and abs(x - 128) < 28 and y != 128:
                    c = (0.9, 0.9, 0.9)
                if abs(y - 128) < 2 and (60 < x < 104 or 152 < x < 196):
                    c = (0.95, 0.85, 0.1)
                if y > 236 or y < 20:
                    c = (0.02, 0.02, 0.02)
            elif x < 512:
                xx, yy = x - 256, y
                v = 0.5 + 0.25 * math.sin(xx * 0.05) * math.cos(yy * 0.043) + 0.15 * math.sin((xx + yy) * 0.11)
                c = (0.25 + 0.35 * v, 0.28 + 0.30 * v, 0.14 + 0.12 * v)
                if xx % 42 == 0 or yy % 42 == 0:
                    c = (0.55, 0.55, 0.55)
                if abs((yy - 30) - (xx - 40) * 1.4) < 2 and 40 < xx < 180:
                    c = (0.9, 0.2, 0.9)
                if abs(xx - 128) < 3 and 110 < yy < 140 or abs(yy - 128) < 2 and 118 < xx < 138:
                    c = (1.0, 1.0, 1.0)
            else:
                # FLIR: grey hills, a hot vehicle, the TSS reticle and range readout
                xx, yy = x - 512, y
                horizon = 150 + 18 * math.sin(xx * 0.03) + 7 * math.sin(xx * 0.11)
                g = 0.18 + 0.06 * math.sin(xx * 0.2 + yy * 0.13) if yy > horizon else 0.08 + 0.10 * (yy - horizon) / 100.0
                if yy <= horizon:
                    g = 0.30 + 0.10 * math.sin(xx * 0.07) * math.cos(yy * 0.09) + 0.0015 * (horizon - yy)
                if 112 < xx < 146 and 104 < yy < 122:
                    g = 0.92
                if 118 < xx < 140 and 122 <= yy < 130:
                    g = 0.85
                c = (g, g * 1.02, g * 0.95)
                if (abs(xx - 128) < 2 and (abs(yy - 128) > 14 and abs(yy - 128) < 60)) or \
                        (abs(yy - 128) < 2 and (abs(xx - 128) > 14 and abs(xx - 128) < 60)):
                    c = (0.1, 1.0, 0.3)
                if yy > 232 and 20 < xx < 90 and (xx // 8) % 2 == 0:
                    c = (0.1, 1.0, 0.3)
            i = (y * w + x) * 4
            px[i:i + 4] = [c[0], c[1], c[2], 1.0]
    img.pixels = px
    img.pack()
    return img


def _screen_mat(name):
    mt = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    mt.use_nodes = True
    nt = mt.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.get("MFD") or nt.nodes.new("ShaderNodeTexImage")
    tex.name = "MFD"
    tex.image = _mfd_image()
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.2
    bsdf.inputs["Roughness"].default_value = 0.25
    return mt


def _screen(name, x, y, s, w, h, mat, page):
    """A display quad facing aft at drawing x, centre (y, s), showing atlas page 0, 1 or 2."""
    c = D(x, y, s)
    u, v = Vector((1, 0, 0)), Vector((0, 0, 1))
    vs = [c - u * w / 2 - v * h / 2, c + u * w / 2 - v * h / 2, c + u * w / 2 + v * h / 2, c - u * w / 2 + v * h / 2]
    ob = mesh(name, vs, [(0, 1, 2, 3)], mat, smooth=False)
    uvl = ob.data.uv_layers.new(name="UVMap")
    u0 = page / 3.0
    for li, (a, b) in zip(range(4), ((u0, 0), (u0 + 1 / 3.0, 0), (u0 + 1 / 3.0, 1), (u0, 1))):
        uvl.data[li].uv = (a, b)
    return ob


def _buttons(name, x, y0, y1, s0, s1, n_rows, n_cols, m, size=0.022):
    """A grid of push buttons standing proud of a panel face at drawing x (facing aft)."""
    out = []
    for r in range(n_rows):
        for c in range(n_cols):
            y = y0 + (y1 - y0) * (r + 0.5) / n_rows
            s = s0 + (s1 - s0) * (c + 0.5) / n_cols
            out.append(fbox("%s_%d_%d" % (name, r, c), x, y, s, (size, 0.012, size * 0.8), m["button"]))
    return out


def _panel(name, x, top, width, m, pages):
    """Instrument panel facing aft at x: shaped panel, glareshield, MFDs in bezels with button
    rows round them, a strip of switches below."""
    mt = _screen_mat("AH1Z_ScreenMFD")
    n = len(pages)
    h = 0.40
    parts = [fbox(name, x, top - h / 2, 0, (width, 0.07, h), m["panel"], bevel=0.012)]
    # glareshield: a hood over the screens with a rounded lip
    parts.append(fbox(name + "_Glare", x + 0.05, top + 0.015, 0, (width + 0.02, 0.18, 0.025), m["dark"], bevel=0.008))
    parts.append(tube(name + "_GlareLip", [D(x + 0.14, top + 0.01, -width / 2), D(x + 0.14, top + 0.01, width / 2)], 0.014, 8, m["dark"]))
    sw = min(0.19, (width - 0.04) / n - 0.04)
    for k, page in enumerate(pages):
        s = (k - (n - 1) / 2) * (sw + 0.045)
        yc = top - 0.16
        parts.append(fbox(name + "_Bezel%d" % k, x + 0.04, yc, s, (sw + 0.05, 0.02, sw + 0.03), m["bezel"], bevel=0.004))
        parts.append(_screen(name + "_MFD%d" % k, x + 0.0505, yc, s, sw, sw * 0.82, mt, page))
        # five bezel keys along each side of the screen
        for side in (1, -1):
            for j in range(5):
                yy = yc - sw * 0.36 + j * sw * 0.18
                parts.append(fbox(name + "_Key%d%d%d" % (k, side, j), x + 0.055, yy, s + side * (sw / 2 + 0.014),
                                  (0.014, 0.012, 0.016), m["button"]))
            for j in range(5):
                ss = s - sw * 0.36 + j * sw * 0.18
                parts.append(fbox(name + "_KeyT%d%d%d" % (k, side, j), x + 0.055, yc + side * (sw * 0.41 + 0.012), ss,
                                  (0.016, 0.012, 0.012), m["button"]))
    parts += _buttons(name + "_Sw", x + 0.04, top - h + 0.03, top - h + 0.09, -width * 0.42, width * 0.42, 1, 10, m, 0.018)
    # standby instruments: two small round gauges at the panel's edge
    for side in (1, -1):
        g = D(x + 0.04, top - 0.10, side * (width / 2 - 0.045))
        parts.append(cyl(name + "_Gauge%d" % side, g + Vector((0, 0.01, 0)), g - Vector((0, 0.012, 0)), 0.032, segs=16, mat=m["bezel"]))
        parts.append(cyl(name + "_GaugeFace%d" % side, g - Vector((0, 0.012, 0)), g - Vector((0, 0.014, 0)), 0.026, segs=16, mat=m["gauge"]))
    return parts


def _bulkhead(name, x, inset, y_top, m):
    """A wall across the cockpit at x, the hull section shrunk by `inset`, cut at y_top."""
    yb, yc, yt, W, nt, nb = hull_loft.sec(x)
    lo = L.Loft([(x - 1, yb + inset, yc, yt - inset, W - inset, nt, nb), (x + 1, yb + inset, yc, yt - inset, W - inset, nt, nb)])
    pts = [(y, s) for (y, s) in lo.ring(x, 16) if y <= y_top]
    pts = [(min(y, y_top), s) for (y, s) in pts]
    vs = [D(x, y, s) for (y, s) in pts]
    ob = mesh(name, vs, [tuple(range(len(vs)))], m["interior"], smooth=False)
    return ob


def _side_console(name, x0, x1, y, side, m, throttles=False):
    """Console along the cockpit wall: a sloped top with switch rows (and the engine levers)."""
    parts = [fbox(name, (x0 + x1) / 2, y - 0.05, side * 0.36, (0.13, x1 - x0, 0.12), m["panel"], bevel=0.01)]
    for k in range(int((x1 - x0) / 0.12)):
        xx = x0 + 0.08 + k * 0.12
        for j in range(3):
            parts.append(fbox("%s_Sw%d%d" % (name, k, j), xx, y + 0.015, side * (0.32 + j * 0.035), (0.012, 0.012, 0.025), m["button"]))
    if throttles:
        for j, ds in enumerate((0.0, 0.05)):
            p0 = D(x0 + 0.2, y, side * (0.35 + ds))
            parts.append(cyl("%s_Lever%d" % (name, j), p0, p0 + Vector((0, 0.06, 0.09)), 0.008, segs=6, mat=m["metal"]))
            parts.append(sphere("%s_Knob%d" % (name, j), p0 + Vector((0, 0.06, 0.09)), 0.018, 8, 6, m["dark"]))
    return parts


def _liner(m):
    """The cockpit's inner skin: the hull 3 cm inside itself, below the canopy sill, facing in."""
    W0 = [(r[0], r[1] + 0.03, r[2], r[3] - 0.03, r[4] - 0.03, r[5], r[6]) for r in HULL]
    ob = loft_mesh("AH1Z_Pit_Liner", L.Loft(W0), span(1.08, 3.95, 0.07), 24, m["interior"], cap_front=False, cap_back=False)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    kill = [f for f in bm.faces if f.calc_center_median().z > canopy_sill(X_MAST - f.calc_center_median().y) + 0.02]
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    for f in bm.faces:
        f.normal_flip()
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def build_cockpit(m):
    L.clear(["AH1Z_Pit", "AH1Z_PitScreens", "AH1Z_Seat", "AH1Z_Pilot", "DoorGunner_L", "AH1Z_Panel", "AH1Z_Shield"])
    parts = []
    # floors and the walls fore, aft and between the cockpits, all shaped to the hull inside
    parts.append(fbox("AH1Z_Pit_FloorF", 1.80, PIT_FLOOR[0], 0, (0.66, 1.30, 0.03), m["floor"]))
    parts.append(fbox("AH1Z_Pit_FloorR", 3.30, PIT_FLOOR[1], 0, (0.70, 1.20, 0.03), m["floor"]))
    parts.append(_liner(m))
    parts.append(_bulkhead("AH1Z_Pit_Aft", 3.92, 0.04, canopy_sill(3.92) + 0.60, m))
    parts.append(_bulkhead("AH1Z_Pit_Fwd", 1.12, 0.04, canopy_sill(1.12) - 0.04, m))
    parts.append(_bulkhead("AH1Z_Pit_Mid", 2.72, 0.04, PIT_FLOOR[1] + 0.02, m))
    # a step up to the pilot's floor
    for side in (1, -1):
        parts += _side_console("AH1Z_Pit_ConF%d" % side, 1.45, 2.30, 1.80, side, m, throttles=side < 0)
        parts += _side_console("AH1Z_Pit_ConR%d" % side, 2.85, 3.85, 2.00, side, m, throttles=side < 0)
        # canopy rails along the sills inside
        rail = [D(x, canopy_sill(x) - 0.02, side * (hull_loft.half_width(x, canopy_sill(x)) - 0.05)) for x in span(1.15, 3.9, 0.25)]
        parts.append(tube("AH1Z_Pit_Rail%d" % side, rail, 0.015, 6, m["metal"]))
    parts += _panel("AH1Z_Panel_F", 1.30, 1.98, 0.58, m, [2, 1])
    parts += _panel("AH1Z_Panel_R", 2.66, 2.08, 0.56, m, [0, 1])
    parts += _seat("AH1Z_Seat_F", FRONT_SEAT, PIT_FLOOR[0], m)
    parts += _seat("AH1Z_Seat_R", REAR_SEAT, PIT_FLOOR[1], m)
    # cyclic between the knees, collective on the left, pedals
    for (x, y, fl) in ((FRONT_SEAT[0], FRONT_SEAT[1], PIT_FLOOR[0]), (REAR_SEAT[0], REAR_SEAT[1], PIT_FLOOR[1])):
        base, top = D(x - 0.36, fl + 0.02, 0.0), D(x - 0.42, y + 0.18, 0.0)
        parts.append(cyl("AH1Z_Pit_Boot%.1f" % x, base, base + Vector((0, 0, 0.06)), 0.05, 0.035, segs=10, mat=m["dark"]))
        parts.append(cyl("AH1Z_Pit_Cyclic%.1f" % x, base, top, 0.014, segs=8, mat=m["metal"]))
        parts.append(cyl("AH1Z_Pit_Grip%.1f" % x, top, top + Vector((0, 0.02, 0.11)), 0.022, 0.026, segs=10, mat=m["dark"]))
        c0 = D(x + 0.10, y + 0.0, -0.28)
        parts.append(cyl("AH1Z_Pit_Coll%.1f" % x, c0, D(x - 0.30, y + 0.10, -0.28), 0.017, segs=8, mat=m["metal"]))
        parts.append(box("AH1Z_Pit_CollHead%.1f" % x, D(x - 0.32, y + 0.12, -0.28), (0.06, 0.09, 0.06), m["dark"], bevel=0.01))
        for side in (1, -1):
            parts.append(fbox("AH1Z_Pit_Pedal%.1f%d" % (x, side), x - 0.66, fl + 0.12, side * 0.13, (0.08, 0.03, 0.16), m["dark"]))
    screens = [o for o in parts if "_MFD" in o.name]
    pit = L.join("AH1Z_Pit", [o for o in parts if o not in screens])
    screens = L.join("AH1Z_PitScreens", screens)       # kept apart: joining into UV-less boxes loses the UVs
    # the transparent blast shield between the cockpits (under the bow)
    yb, yc, yt, W, nt, nb = hull_loft.sec(2.36)
    lo = L.Loft([(1, yb, yc, yt - 0.05, W - 0.05, nt, nb), (3, yb, yc, yt - 0.05, W - 0.05, nt, nb)])
    pts = [(y, s) for (y, s) in lo.ring(2.36, 16) if y >= PIT_FLOOR[1] + 0.75]
    shield = mesh("AH1Z_Shield", [D(2.36, y, s) for (y, s) in pts], [tuple(range(len(pts)))], m["glass"], smooth=False)
    gunner = _crew("DoorGunner_L", FRONT_SEAT, m, PIT_FLOOR[0])
    pilot = _crew("AH1Z_Pilot", REAR_SEAT, m, PIT_FLOOR[1])
    return [pit, screens, shield, gunner, pilot]


# --- details and markings ----------------------------------------------------------------------------

def _on(loft, x, y, side, out=0.004, s0=0.0):
    return D(x, y, s0 + side * (loft.half_width(x, y) + out))


def _line(name, loft, pts, side, m, s0=0.0, closed=True):
    """A recessed panel line drawn on a loft's surface through drawing (x, y) points."""
    pts = list(pts) + ([pts[0]] if closed else [])
    dense = []
    for a, b in zip(pts[:-1], pts[1:]):
        k = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1]) / 0.08))
        for i in range(k):
            t = i / k
            dense.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    dense.append(pts[-1])
    return tube(name, [_on(loft, x, y, side, 0.003, s0) for (x, y) in dense], 0.0055, 4, m["line"], cap=False)


def _ring_line(name, loft, x, m, out=0.003):
    yb, yc, yt, W, nt, nb = loft.sec(x)
    lo = L.Loft([(x - 1, yb - out, yc, yt + out, W + out, nt, nb), (x + 1, yb - out, yc, yt + out, W + out, nt, nb)])
    ring = [D(x, y, s) for (y, s) in lo.ring(x, 16)]
    return tube(name, ring + [ring[0]], 0.0055, 4, m["line"], cap=False)


def build_details(m):
    L.clear(["AH1Z_Detail"])
    parts = []
    H, G = hull_loft, doghouse_loft
    for side in (1, -1):
        sd = "%d" % side
        # canopy: hinge strip along the roof, handles and the emergency-release T handle
        hinge = [D(x, H.sec(x)[2] - 0.05, side * (H.half_width(x, H.sec(x)[2] - 0.05) + 0.012)) for x in span(1.6, 3.85, 0.15)]
        parts.append(tube("AH1Z_Detail_Hinge" + sd, hinge, 0.011, 6, m["frame"]))
        for x in (1.9, 3.2):
            y = canopy_sill(x) + 0.08
            parts.append(box("AH1Z_Detail_Handle%s%.1f" % (sd, x), _on(H, x, y, side, 0.02), (0.02, 0.12, 0.025), m["dark"]))
        # windscreen side posts
        post = [_on(H, x, y, side, 0.012) for (x, y) in ((1.12, canopy_sill(1.12) + 0.03), (1.30, 2.32), (1.48, 2.52), (1.62, 2.62))]
        parts.append(tube("AH1Z_Detail_Post" + sd, post, 0.022, 6, m["frame"]))
        # panel lines: gun-ammo bay, nose avionics door, below the canopies, aft avionics, boom joints
        parts.append(_line("AH1Z_Detail_AmmoBay" + sd, H, [(2.55, 0.85), (3.55, 0.82), (3.55, 1.45), (2.55, 1.45)], side, m))
        parts.append(_line("AH1Z_Detail_NoseDoor" + sd, H, [(0.62, 1.30), (1.05, 1.22), (1.05, 1.80), (0.62, 1.85)], side, m))
        parts.append(_line("AH1Z_Detail_SillPanel" + sd, H, [(1.30, 1.55), (2.25, 1.55), (2.25, 1.85), (1.30, 1.85)], side, m))
        parts.append(_line("AH1Z_Detail_SillPanel2" + sd, H, [(2.55, 1.62), (3.70, 1.62), (3.70, 1.95), (2.55, 1.95)], side, m))
        parts.append(_line("AH1Z_Detail_Avionics" + sd, H, [(6.35, 1.02), (7.65, 1.08), (7.65, 1.62), (6.35, 1.62)], side, m))
        parts.append(_line("AH1Z_Detail_Avionics2" + sd, H, [(4.30, 0.80), (6.10, 0.82), (6.10, 1.35), (4.30, 1.35)], side, m))
        # latches on the ammo and avionics doors
        for (x, y) in ((2.62, 1.15), (3.48, 1.15), (6.42, 1.32), (7.58, 1.32), (3.05, 1.40)):
            parts.append(box("AH1Z_Detail_Latch%s%.1f%.1f" % (sd, x, y), _on(H, x, y, side, 0.006), (0.012, 0.05, 0.02), m["frame"]))
        # doghouse cowl doors, their hinges and a cooling grille
        parts.append(_line("AH1Z_Detail_Cowl" + sd, G, [(4.45, 2.98), (5.25, 3.05), (5.25, 3.52), (4.60, 3.32)], side, m))
        parts.append(_line("AH1Z_Detail_Cowl2" + sd, G, [(6.00, 2.95), (7.30, 2.90), (7.30, 3.25), (6.00, 3.40)], side, m))
        for k in range(6):
            x = 6.25 + k * 0.15
            parts.append(_line("AH1Z_Detail_Grille%s%d" % (sd, k), G, [(x, 3.02), (x, 3.22)], side, m, closed=False))
        # nacelle cowl lines and a fire-access door
        parts.append(_line("AH1Z_Detail_Nac" + sd, nacelle_loft, [(5.25, 2.15), (7.45, 2.15), (7.45, 2.80), (5.25, 2.80)], side, m,
                           s0=side * NACELLE_S))
        # kick-in steps and handholds up the side
        for (x, y) in ((3.05, 1.05), (4.10, 2.20)):
            parts.append(box("AH1Z_Detail_Kick%s%.1f" % (sd, x), _on(H, x, y, side, 0.0), (0.03, 0.14, 0.05), m["dark"]))
        parts.append(tube("AH1Z_Detail_Grab" + sd, [_on(H, 3.70, 2.05, side, 0.0), _on(H, 3.72, 2.05, side, 0.05),
                                                  _on(H, 3.98, 2.08, side, 0.05), _on(H, 4.0, 2.08, side, 0.0)], 0.012, 6, m["steel"]))
        # missile-warning sensors (AAR-47) at the nose and tail, radar-warning spirals (APR-39)
        parts.append(sphere("AH1Z_Detail_MWS" + sd, _on(H, 0.72, 1.82, side, 0.0), 0.055, 12, 6, m["sensor"]))
        parts.append(cyl("AH1Z_Detail_MWSLens" + sd, _on(H, 0.72, 1.82, side, 0.04), _on(H, 0.72, 1.82, side, 0.056), 0.035,
                         segs=12, mat=m["lens"]))
        parts.append(sphere("AH1Z_Detail_MWSTail" + sd, _on(H, 12.6, 1.55, side, 0.0), 0.05, 12, 6, m["sensor"]))
        parts.append(cyl("AH1Z_Detail_RWR" + sd, _on(H, 0.95, 1.95, side, -0.01), _on(H, 0.95, 1.95, side, 0.02), 0.045, segs=14,
                         mat=m["sensor"]))
        # pitot tubes forward from the nose hood
        parts.append(cyl("AH1Z_Detail_Pitot" + sd, D(0.45, 1.98, side * 0.24), D(-0.15, 1.98, side * 0.24), 0.012, 0.006, 8, m["metal"]))
        # formation-light strips (nose, below the wing, boom) and the tail boom flare dispensers
        for (x, y, ln) in ((1.6, 1.25, 0.30), (6.9, 1.85, 0.30), (11.0, 1.66, 0.30)):
            parts.append(box("AH1Z_Detail_Form%s%.1f" % (sd, x), _on(H, x, y, side, 0.004), (0.01, ln, 0.05), m["formation"]))
        parts.append(fbox("AH1Z_Detail_Flares" + sd, 9.3, 1.55, side * 0.31, (0.04, 0.45, 0.20), m["dark"], bevel=0.005))
        for k in range(8):
            parts.append(fbox("AH1Z_Detail_FlareCup%s%d" % (sd, k), 9.13 + (k % 4) * 0.11, 1.50 + (k // 4) * 0.10, side * 0.331,
                              (0.005, 0.07, 0.07), m["exhaust"]))
        # static dischargers on the stabilizer tips
        parts.append(cyl("AH1Z_Detail_Static" + sd, D(13.05, 1.68, side * 1.60), D(13.30, 1.68, side * 1.60), 0.006, segs=5, mat=m["dark"]))
        # pylon sway braces against the stores
        for st in ("in", "out"):
            ss = side * STATIONS[st]
            yb = POD["y"] + POD["r"] if st == "in" else 1.69
            for dx in (-0.35, 0.35):
                for ds in (-0.07, 0.07):
                    parts.append(cyl("AH1Z_Detail_Sway%s%s%.2f%.2f" % (sd, st, dx, ds), D(5.30 + dx, WING_Y - 0.25, ss + ds * 0.6),
                                     D(5.30 + dx, yb - 0.005, ss + ds * 1.6), 0.008, segs=5, mat=m["steel"]))
    # boom joints and the tail-rotor drive-shaft cover along the top of the boom
    for x in (9.0, 11.2, 13.2):
        parts.append(_ring_line("AH1Z_Detail_Joint%.1f" % x, H, x, m))
    shaft = L.Loft([(8.5, 1.95, 2.05, 2.16, 0.07, 2.0, 2.0), (12.6, 1.95, 2.05, 2.13, 0.06, 2.0, 2.0)])
    parts.append(loft_mesh("AH1Z_Detail_ShaftCover", shaft, span(8.5, 12.6, 0.5), 8, m["skin"]))
    for x in span(8.9, 12.3, 0.85):
        parts.append(fbox("AH1Z_Detail_ShaftHinge%.1f" % x, x, 2.14, 0, (0.10, 0.03, 0.02), m["frame"]))
    # wire strike cutters above the canopy and below the chin
    parts.append(box("AH1Z_Detail_WSPS", D(1.55, 2.72) + Vector((0, 0, 0.05)), (0.03, 0.28, 0.12), m["steel"]))
    parts.append(box("AH1Z_Detail_WSPSlow", D(0.95, 0.80), (0.03, 0.30, 0.10), m["steel"]))
    # landing/search light under the nose
    parts.append(cyl("AH1Z_Detail_LandLight", D(1.05, 0.86), D(1.05, 0.81), 0.09, segs=16, mat=m["metal"]))
    parts.append(cyl("AH1Z_Detail_LandLens", D(1.05, 0.81), D(1.05, 0.805), 0.075, segs=16, mat=m["light_white"]))
    # antennas: blades on the belly and the doghouse, GPS bump, a whip
    for (x, y, h) in ((4.0, 0.52, -0.22), (7.2, 0.70, -0.18), (12.0, 1.24, -0.14)):
        parts.append(box("AH1Z_Detail_Blade%.1f" % x, D(x, y + h / 2), (0.015, 0.22, abs(h)), m["dark"]))
    parts.append(fbox("AH1Z_Detail_Ant1", 7.0, 3.62, 0, (0.02, 0.25, 0.30), m["dark"]))
    parts.append(sphere("AH1Z_Detail_GPS", D(7.6, 3.30), 0.07, 12, 6, m["sensor"], scale=(1.0, 1.0, 0.35)))
    parts.append(cyl("AH1Z_Detail_Whip", D(6.4, 3.4), D(6.6, 4.5), 0.008, segs=6, mat=m["dark"]))
    # anti-collision beacons, top of the doghouse and under the belly
    parts.append(sphere("AH1Z_Detail_Beacon", D(6.8, 3.55), 0.05, 10, 6, m["light_red"]))
    parts.append(sphere("AH1Z_Detail_BeaconLow", D(5.0, 0.52), 0.05, 10, 6, m["light_red"]))
    # tie-down rings on the skids' cross tubes and the ground-handling wheel fittings
    for x in CROSS_X:
        for side in (1, -1):
            parts.append(cyl("AH1Z_Detail_Fit%.1f%d" % (x, side), D(x, 0.05, side * (SKID_TRACK - 0.07)),
                             D(x, 0.05, side * (SKID_TRACK + 0.07)), 0.065, segs=10, mat=m["steel"]))
    return [L.join("AH1Z_Detail", parts)]


def _text(name, body, size, at, side, mat):
    cu = bpy.data.curves.new(name, 'FONT')
    cu.body = body
    cu.size = size
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.extrude = 0.002
    ob = bpy.data.objects.new(name, cu)
    L.link(ob, COL)
    xa = Ddir(1, 0).normalized() * (-1 if side > 0 else 1)
    ya = Ddir(0, 1).normalized()
    za = xa.cross(ya)
    mw = Matrix((xa, ya, za)).transposed().to_4x4()
    mw.translation = at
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
    L.clear(["AH1Z_Mark"])
    parts = []
    for side in (1, -1):
        for x, y, txt, size in ((10.6, 1.62, "MARINES", 0.24), (6.9, 1.30, "168000", 0.14)):
            hw = hull_loft.half_width(x, y) + 0.006
            parts.append(_text("AH1Z_Mark_%s%d" % (txt, side), txt, size, D(x, y, side * hw), side, m["stencil"]))
    return [L.join("AH1Z_Mark", parts)]


# --- clips -------------------------------------------------------------------------------------------

def _clip(ob, clip, keys, index):
    ad = ob.animation_data or ob.animation_data_create()
    act = bpy.data.actions.new("%s_%s" % (clip, ob.name))
    ad.action = act
    for f, v in keys:
        ob.rotation_euler[index] = v
        ob.keyframe_insert("rotation_euler", index=index, frame=f)
    try:
        curves = act.layers[0].strips[0].channelbags[0].fcurves
    except Exception:
        curves = act.fcurves
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    tr = ad.nla_tracks.new()
    tr.name = clip
    st = tr.strips.new(clip, 1, act)
    st.name = clip
    ad.action = None


def build_clips():
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # US rotor: anticlockwise seen from above; one turn per clip
    _clip(bpy.data.objects["AH1Z_Rotor_Spin"], "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], 2)
    _clip(bpy.data.objects["AH1Z_TailRotor_Spin"], "TailRotor_Spin", [(1, 0.0), (61, -2 * math.pi)], 0)
    sc.frame_set(1)


# --- whole build, export, previews ------------------------------------------------------------------

def build_all():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = mats()
    root = L.empty(ROOT, (0, 0, 0), col=COL, size=1.0)
    build_hull(m)
    build_canopy_frame(m)
    build_deck(m)
    build_wings(m)
    build_tail(m)
    build_skids(m)
    build_rotors(m)
    build_nose(m)
    build_cockpit(m)
    build_details(m)
    build_markings(m)
    build_clips()
    for ob in L.collection(COL).objects:
        if ob is not root and ob.parent is None:
            ob.parent = root
    return root


def export_glb(path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in L.collection(COL).all_objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects[ROOT]
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_extras=True,
                              export_animations=True, export_animation_mode='NLA_TRACKS', export_apply=True,
                              export_yup=True)


def tri_count():
    return sum(sum(len(p.vertices) - 2 for p in ob.data.polygons) for ob in L.collection(COL).all_objects if ob.type == 'MESH')


VIEWS = {
    "side_left": ((-40, -3.6, 2.2), (0, -3.6, 2.2), 19.0),
    "front34": ((-8.5, 10.0, 3.8), (0, 1.0, 1.8), 0),
    "rear34": ((8.0, -15.0, 5.0), (0, -3.0, 2.0), 0),
    "tail": ((-4.5, -6.0, 3.8), (-0.2, -9.0, 2.9), -35),
    "top": ((0, -3.6, 40), (0, -3.6, 0), 19.0),
    "pit_side": ((-2.2, 2.6, 2.9), (0.0, 1.8, 1.7), -20),
    "front": ((0, 40, 2.2), (0, 0, 2.2), 5.5),
    "nose": ((-3.2, 7.4, 1.8), (0, 3.6, 1.5), 0),
    "intake": ((-1.6, 2.6, 2.9), (-0.8, 0.6, 2.47), -24),
    "cockpit": ((0.0, 1.95, 2.25), (0.0, 6.0, 1.7), -18),
    "pilot_panel": (None, None, -16),
    "gunner_panel": (None, None, -16),
}


def preview(out, view):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    loc, at, ortho = VIEWS[view]
    if view == "cockpit":
        loc = pilot_eye()
        at = loc + Vector((0, 4.0, -0.8))
    if view == "pilot_panel":
        loc = pilot_eye()
        at = D(2.66, 1.85)
    if view == "gunner_panel":
        loc = gunner_eye()
        at = D(1.30, 1.75)
    cam.location = loc
    cam.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    if view == "top":
        cam.rotation_euler = (0, 0, -math.pi / 2)       # nose to the left, as the drawing
    cam.data.type = 'ORTHO' if ortho > 0 else 'PERSP'
    if ortho > 0:
        cam.data.ortho_scale = ortho
    else:
        cam.data.lens = -ortho if ortho < 0 else 40
    cam.data.clip_start = 0.02
    cam.data.clip_end = 300
    sc.camera = cam
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 1200, 700
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (0.55, 0.6, 0.68)
    if not bpy.data.objects.get("PreviewSun"):
        sun = bpy.data.objects.new("PreviewSun", bpy.data.lights.new("PreviewSun", 'SUN'))
        sun.data.energy = 4.0
        sun.rotation_euler = (math.radians(50), 0, math.radians(-40))
        sc.collection.objects.link(sun)
    hidden = []
    for n in ("DoorGun_Flash_L",) + (("AH1Z_Pilot",) if view in ("cockpit", "pilot_panel") else ("DoorGunner_L",) if view == "gunner_panel" else ()):
        ob = bpy.data.objects.get(n)
        if ob:
            ob.hide_render = True
            hidden.append(ob)
    sc.render.filepath = os.path.join(out, view + ".png")
    bpy.ops.render.render(write_still=True)
    for ob in hidden:
        ob.hide_render = False


def info():
    """Positions for the AircraftDef (Godot model frame)."""
    print("AH1Z tris", tri_count())
    print("hub", game(X_MAST, HUB_Y), "tail hub", game(TAIL_ROTOR["x"], TAIL_ROTOR["y"], TAIL_ROTOR["s"]))
    print("pilot eye", tuple(round(v, 3) for v in (pilot_eye().x, pilot_eye().z, -pilot_eye().y)))
    print("gunner eye", tuple(round(v, 3) for v in (gunner_eye().x, gunner_eye().z, -gunner_eye().y)))
    print("tss", game(TSS["x"] - TSS["r"], TSS["y"]))
    print("gun pivot", game(GUN_PIVOT[0], GUN_PIVOT[1]), "muzzle from pivot", (0, 0, -(GUN_PIVOT[0] - GUN_MUZZLE_X)))
    print("pods", [game(POD["x0"] - 0.1, POD["y"], sd * STATIONS["in"]) for sd in (-1, 1)])
    for i in range(1, 9):
        ob = bpy.data.objects["AH1Z_Hellfire_%d" % i]
        vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
        front = max(v.y for v in vs)
        cx = sum(v.x for v in vs) / len(vs)
        cz = sum(v.z for v in vs) / len(vs)
        print("hellfire", i, (round(cx, 3), round(cz, 3), round(-front, 3)))


if __name__ == "__main__":
    a = sys.argv
    build_all()
    info()
    if "--export" in a:
        export_glb(a[a.index("--export") + 1])
    if "--preview" in a:
        i = a.index("--preview")
        out = a[i + 1]
        views = [v for v in a[i + 2:] if not v.startswith("-")] or list(VIEWS)
        os.makedirs(out, exist_ok=True)
        for v in views:
            preview(out, v)

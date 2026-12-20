"""New AH-64 cockpits for the imported Apache (the import's own cockpits are a few grey boxes).

Keeps the imported outer hull and canopy glass. Strips every body face inside the two cockpits
that can't be seen from outside (rays from the face never get out past the skin and the glass),
then builds both stations from code in the game frame (Blender: X starboard, Y forward, Z up):
a liner and floor shaped to the hull's inside (measured by rays from the centre line), bulkheads,
the blast shield, armoured seats, instrument panels with MFDs, the CPG's TADS sight hood (ORT),
side consoles, cyclics, collectives, pedals and inner canopy frames.

Loaded by build_all.py as module `C` (with ah64_lib as L and ah64_build as B); ah64_import.build_all
calls C.build(body, m).
"""
import math
import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

L = ah64_lib  # noqa: F821
B = ah64_build  # noqa: F821
COL = "AH64"

# the cockpit volume in the game frame (measured on the import): front (CPG) cockpit from the bow
# frame at y 2.03 to its panel wall at 3.35, rear (pilot) cockpit from 0.62 to the bow frame at 1.92
PIT_BOX = ((-0.70, 0.70), (0.55, 3.62), (1.05, 3.00))
FLOOR_F = 1.22            # CPG floor
FLOOR_R = 1.40            # pilot floor, a step higher (the pilot sits above and behind the CPG)
MID_Y = 1.97              # the canopy bow between the cockpits: mid bulkhead + blast shield
AFT_Y = 0.68              # pilot's back wall
FWD_Y = 3.33              # CPG's front wall (behind the panel)
MAX_HW = 0.60             # the cockpit walls stand at most this far out (the sponsons and the low
                          # painted edges of the side glass are outside)
# seat pan centres; the eyes (AircraftDef cockpit_eye / gun eye) sit 0.12 ahead of and 0.80 above them
CPG_SEAT = Vector((0.0, 2.30, 1.44))
PILOT_SEAT = Vector((0.0, 0.96, 1.67))
GLASS_MAT = "mat_1-Glass.jpg"
KEEP_BELOW = 1.95         # the import's cockpit side walls below this height stay


# --- 1. strip the import's interior --------------------------------------------------------------
def _dirs(n=48):
    """n roughly even directions on the sphere (Fibonacci)."""
    out = []
    g = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(1 - z * z)
        out.append(Vector((math.cos(g * i) * r, math.sin(g * i) * r, z)))
    return out


def _in_box(p, box=PIT_BOX, pad=0.0):
    return all(box[i][0] - pad <= p[i] <= box[i][1] + pad for i in range(3))


def strip_interior(body):
    """Delete the body faces inside the cockpits that no ray from outside can reach."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    glass = {i for i, mt in enumerate(me.materials) if mt and mt.name == GLASS_MAT}
    dirs = _dirs()
    kill = []
    for f in bm.faces:
        if f.material_index in glass:
            continue
        c = f.calc_center_median()
        if not _in_box(c):
            continue
        # the side walls behind the low, half-clear painted edges of the side glass show through
        # it from outside: keep them (our liner goes on their inside)
        if c.z < KEEP_BELOW and abs(f.normal.x) > 0.7 and abs(c.x) > 0.45:
            continue
        n = f.normal
        seen = False
        for o in (c + n * 0.003, c - n * 0.003):
            for d in dirs:
                hit = tree.ray_cast(o, d, 30.0)
                if hit[0] is None:
                    seen = True
                    break
            if seen:
                break
        if not seen:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context='FACES')
    bm.to_mesh(me)
    bm.free()
    return len(kill)


# --- 2. the hull's inside, measured ---------------------------------------------------------------
class Inside:
    """Half-width of the hull's inside at (y, z) and whether that point of the wall is glass."""

    def __init__(self, body):
        self.me = body.data
        bm = bmesh.new()
        bm.from_mesh(self.me)
        bm.faces.ensure_lookup_table()
        self.mat = [f.material_index for f in bm.faces]
        self.tree = BVHTree.FromBMesh(bm)
        bm.free()
        self.glass = {i for i, mt in enumerate(self.me.materials) if mt and mt.name == GLASS_MAT}

    def wall(self, y, z, side):
        """(distance to the wall from the centre line, is_glass) going to `side` (+1 starboard)."""
        hit = self.tree.ray_cast(Vector((0.0, y, z)), Vector((side, 0.0, 0.0)), 3.0)
        if hit[0] is None:
            return None, False
        return abs(hit[0].x), self.mat[hit[2]] in self.glass

    def roof(self, y, x=0.0):
        hit = self.tree.ray_cast(Vector((x, y, 1.6)), Vector((0, 0, 1)), 3.0)
        return hit[0].z if hit[0] is not None else None

    def sill(self, y, side, cap=2.30):
        """Height where the wall turns to glass (scanning up from the floor), at most cap (the
        canopy posts are opaque all the way up)."""
        z = 1.3
        while z < cap:
            w, g = self.wall(y, z, side)
            if g:
                return z
            z += 0.01
        return cap

    def half_width(self, y, z):
        w = [self.wall(y, z, s)[0] for s in (1, -1)]
        w = [v for v in w if v is not None]
        return min(w) if w else 0.5


def report(body):
    """Print the measured inside for tuning."""
    ins = Inside(body)
    for y in (0.65, 0.9, 1.2, 1.5, 1.8, 2.1, 2.4, 2.7, 3.0, 3.3):
        row = []
        for z in (1.3, 1.5, 1.7, 1.9, 2.1, 2.3, 2.5, 2.7):
            w, g = ins.wall(y, z, 1)
            row.append("%s%s" % ("%.2f" % w if w is not None else "  - ", "g" if g else " "))
        print("y %.2f  sill %.2f/%.2f roof %s | %s" % (y, ins.sill(y, 1), ins.sill(y, -1), ins.roof(y), " ".join(row)))


# --- 3. building blocks ---------------------------------------------------------------------------
def _box(name, c, size, mat, tilt=0.0, bevel=0.0):
    """Box centred at c, size (x, y, z); tilt leans its top forward (rad, about X)."""
    return L.box(name, Vector(c), size, mat, rot=(-tilt, 0, 0) if tilt else None, col=COL, bevel=bevel)


def _cyl(name, p0, p1, r0, r1=None, segs=12, mat=None):
    return L.cylinder(name, Vector(p0), Vector(p1), r0, r1, segs, mat, COL)


def _tube(name, pts, r, segs=8, mat=None, radii=None):
    return L.tube(name, [Vector(p) for p in pts], r, segs, mat, True, COL, radii)


def _sphere(name, c, r, mat, segs=12, rings=8, scale=(1, 1, 1)):
    return L.uv_sphere(name, Vector(c), r, segs, rings, mat, COL, scale)


def _mesh(name, verts, faces, mat, smooth=False):
    return L.mesh_object(name, verts, faces, mat, COL, smooth)


class Face:
    """A panel plane facing aft at centre c, leaned back by tilt (rad): right = +X, up = along the face."""

    def __init__(self, c, tilt):
        self.c = Vector(c)
        self.tilt = tilt
        self.up = Vector((0.0, math.sin(tilt), math.cos(tilt)))
        self.n = Vector((0.0, -math.cos(tilt), math.sin(tilt)))       # out of the face, aft

    def p(self, u, v, d=0.0):
        return self.c + Vector((u, 0, 0)) + self.up * v + self.n * d

    def box(self, name, u, v, d, size, mat, bevel=0.0):
        """size: (width, height along the face, depth out of it); d = depth of its front face."""
        return _box(name, self.p(u, v, d - size[2] / 2), (size[0], size[2], size[1]), mat, self.tilt, bevel)


# --- 4. displays ----------------------------------------------------------------------------------
def _mfd_image():
    """A 1024 x 256 atlas of four green MPD pages: flight, tactical situation (map), TADS FLIR, engine."""
    name = "AH64_MFD"
    img = bpy.data.images.get(name)
    if img is not None:
        return img
    import numpy as np
    w, h = 1024, 256
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    col = np.zeros((h, w, 3), np.float32)
    green = np.array((0.25, 1.0, 0.35), np.float32)
    page = (xx // 256).astype(int)
    x = xx % 256
    y = yy

    def put(mask, c):
        col[mask] = c

    # page 0 flight: dark field, horizon line with a pitch ladder, speed + altitude tapes, heading tape
    m0 = page == 0
    put(m0, (0.01, 0.03, 0.015))
    hor = 128 + (x - 128) * 0.08
    put(m0 & (np.abs(y - hor) < 1.5) & (np.abs(x - 128) > 18) & (x > 40) & (x < 216), green)
    for k in (-2, -1, 1, 2):
        put(m0 & (np.abs(y - hor - k * 26) < 1.0) & (np.abs(x - 128) > 14) & (np.abs(x - 128) < 40), green * 0.8)
    put(m0 & (((x > 30) & (x < 33)) | ((x > 222) & (x < 225))) & (y > 50) & (y < 206), green * 0.8)
    put(m0 & ((x < 30) | (x > 225)) & (y > 50) & (y < 206) & (y % 18 < 2), green * 0.7)
    put(m0 & (y > 222) & (y < 225) & (x > 50) & (x < 206), green * 0.8)
    put(m0 & (y > 225) & (y < 236) & (x > 50) & (x < 206) & (x % 16 < 2), green * 0.7)
    put(m0 & (np.abs(x - 128) < 10) & (np.abs(y - 128) < 1.5), (1.0, 1.0, 1.0))
    # page 1 TSD: dark map with green contour lines, a route, the own-ship symbol, threat rings
    m1 = page == 1
    v = np.sin(x * 0.045) * np.cos(y * 0.038) + 0.6 * np.sin((x + y) * 0.07)
    put(m1, (0.01, 0.025, 0.02))
    put(m1 & (np.abs((v * 4) % 1.0 - 0.5) < 0.06), green * 0.35)
    put(m1 & (np.abs((y - 40) - (x - 60) * 1.3) < 1.6) & (x > 60) & (x < 170), (0.9, 0.9, 0.3))
    for cx, cy, r in ((180, 70, 34), (70, 190, 26)):
        put(m1 & (np.abs(np.hypot(x - cx, y - cy) - r) < 1.4), (1.0, 0.25, 0.2))
    put(m1 & (np.abs(x - 128) < 2) & (y > 118) & (y < 146), green)
    put(m1 & (np.abs(y - 126) < 2) & (np.abs(x - 128) < 12), green)
    # page 2 TADS FLIR: grey hills and a hot vehicle under the TADS reticle (white hot)
    m2 = page == 2
    horizon = 140 + 16 * np.sin(x * 0.03) + 6 * np.sin(x * 0.11)
    g = np.where(y > horizon, 0.20 + 0.05 * np.sin(x * 0.045 + y * 0.03) + 0.03 * np.sin(x * 0.013 - y * 0.05), 0.33 + 0.08 * np.sin(x * 0.07) * np.cos(y * 0.09))
    hot = ((x > 112) & (x < 146) & (y > 150) & (y < 166)) | ((x > 120) & (x < 136) & (y >= 166) & (y < 174))
    g = np.where(hot, 0.95, g)
    for c in range(3):
        col[..., c] = np.where(m2, g * (0.95, 1.0, 0.95)[c], col[..., c])
    ret = ((np.abs(x - 128) < 1.5) & (np.abs(y - 158) > 12) & (np.abs(y - 158) < 60)) | \
          ((np.abs(y - 158) < 1.5) & (np.abs(x - 128) > 12) & (np.abs(x - 128) < 60))
    put(m2 & ret, green)
    put(m2 & (y > 22) & (y < 30) & (x > 20) & (x < 92) & ((x // 8) % 2 == 0), green)
    # page 3 engine: four vertical bar gauges (torque, TGT, NP, NR) and text rows
    m3 = page == 3
    put(m3, (0.01, 0.03, 0.015))
    for k, lvl in enumerate((0.72, 0.64, 0.80, 0.80)):
        x0 = 36 + k * 50
        frame = (x > x0) & (x < x0 + 26) & (y > 40) & (y < 200)
        put(m3 & frame & ((x < x0 + 2) | (x > x0 + 24) | (y < 42) | (y > 198)), green * 0.8)
        put(m3 & (x > x0 + 5) & (x < x0 + 21) & (y > 198 - 156 * lvl) & (y < 196), green * 0.9)
    put(m3 & (y > 214) & (y < 222) & (x > 30) & (x < 226) & ((x // 6) % 3 != 2), green * 0.7)
    rgba = np.concatenate([col, np.ones((h, w, 1), np.float32)], axis=2)
    img = bpy.data.images.new(name, w, h)
    img.pixels = rgba[::-1].ravel()                # Blender's rows run bottom-up
    img.pack()
    return img


def _screen_mat():
    name = "AH64_ScreenMFD"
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


PAGES = 4


def _screen(name, face, u, v, w, hgt, page, d):
    """A display quad on a Face showing atlas page `page`."""
    vs = [face.p(u - w / 2, v - hgt / 2, d), face.p(u + w / 2, v - hgt / 2, d),
          face.p(u + w / 2, v + hgt / 2, d), face.p(u - w / 2, v + hgt / 2, d)]
    ob = _mesh(name, vs, [(0, 1, 2, 3)], _screen_mat())
    uvl = ob.data.uv_layers.new(name="UVMap")
    u0 = page / PAGES
    for li, (a, b) in enumerate(((u0, 0), (u0 + 1 / PAGES, 0), (u0 + 1 / PAGES, 1), (u0, 1))):
        uvl.data[li].uv = (a, b)
    return ob


def _mpd(name, face, u, v, m, page, size=0.17):
    """An MPD: bezel with six keys down each side and along the top and bottom, and the screen."""
    parts = [face.box(name + "_Bezel", u, v, 0.03, (size + 0.07, size + 0.07, 0.03), m["dark"], bevel=0.005)]
    for side in (1, -1):
        for j in range(6):
            off = -size * 0.42 + j * size * 0.168
            parts.append(face.box("%s_K%d%d" % (name, side, j), u + side * (size / 2 + 0.018), v + off, 0.036,
                                  (0.016, 0.013, 0.008), m["button"]))
            parts.append(face.box("%s_T%d%d" % (name, side, j), u + off, v + side * (size / 2 + 0.018), 0.036,
                                  (0.013, 0.016, 0.008), m["button"]))
    for j, du in enumerate((-1, 1)):
        parts.append(_cyl("%s_Knob%d" % (name, j), face.p(u + du * (size / 2 + 0.018), v + size / 2 + 0.022, 0.03),
                          face.p(u + du * (size / 2 + 0.018), v + size / 2 + 0.022, 0.045), 0.009, mat=m["dark"]))
    scr = _screen(name + "_Screen", face, u, v, size, size, page, 0.0305)
    return parts, scr


# --- 5. seats and crew ----------------------------------------------------------------------------
def _seat(name, s, floor, m):
    """Armoured crashworthy seat facing forward (+Y): pan at s, back behind, side armour, headrest."""
    x, y, z = s
    back_tilt = math.radians(-12)            # leans back
    parts = [
        _box(name + "_Pan", (x, y - 0.02, z - 0.04), (0.46, 0.46, 0.06), m["seat"], bevel=0.015),
        _box(name + "_Cushion", (x, y, z - 0.005), (0.40, 0.40, 0.05), m["cushion"], bevel=0.02),
        _box(name + "_Back", (x, y - 0.27, z + 0.36), (0.48, 0.07, 0.70), m["seat"], back_tilt, bevel=0.015),
        _box(name + "_BackPad", (x, y - 0.225, z + 0.35), (0.38, 0.05, 0.54), m["cushion"], back_tilt, bevel=0.02),
        _box(name + "_Head", (x, y - 0.25, z + 0.80), (0.26, 0.10, 0.17), m["cushion"], back_tilt, bevel=0.03),
        _box(name + "_Armour", (x, y - 0.33, z + 0.36), (0.56, 0.05, 0.80), m["armour"], back_tilt, bevel=0.01),
        _box(name + "_Base", (x, y - 0.05, (z + floor) / 2 - 0.04), (0.34, 0.34, max(z - floor - 0.08, 0.04)), m["panel"]),
    ]
    for k in (1, -1):
        parts.append(_box(name + "_Wing%d" % k, (x + k * 0.255, y - 0.08, z + 0.14), (0.03, 0.40, 0.30), m["armour"], bevel=0.008))
        # shoulder straps and the lap belt
        parts.append(_tube(name + "_Strap%d" % k, [(x + k * 0.10, y - 0.22, z + 0.66), (x + k * 0.12, y - 0.12, z + 0.40),
                                                    (x + k * 0.06, y - 0.02, z + 0.10)], 0.017, 5, m["strap"]))
    parts.append(_tube(name + "_Lap", [(x - 0.22, y - 0.10, z + 0.02), (x, y + 0.02, z + 0.10), (x + 0.22, y - 0.10, z + 0.02)],
                       0.017, 5, m["strap"]))
    return parts


def _crew(name, s, floor, m, hands):
    """A seated aviator: flight suit, survival vest, helmet with the IHADSS monocle on the right eye.
    hands: ((fwd, up, lat) right, (fwd, up, lat) left) relative to the seat pan."""
    x, y, z = s

    def Q(fwd, up, lat):
        return Vector((x + lat, y + fwd, z + up))
    parts = []
    for k in (1, -1):
        hip, knee, foot = (0.0, 0.10, k * 0.11), (0.44, 0.13, k * 0.12), (0.60, floor - z + 0.07, k * 0.13)
        parts.append(_tube(name + "_Thigh%d" % k, [Q(*hip), Q(*knee)], 0.075, 10, m["flight_suit"]))
        parts.append(_tube(name + "_Shin%d" % k, [Q(*knee), Q(*foot)], 0.058, 10, m["flight_suit"]))
        parts.append(_tube(name + "_Boot%d" % k, [Q(foot[0] - 0.05, foot[1], foot[2]), Q(foot[0] + 0.16, foot[1] - 0.02, foot[2])],
                           0.055, 8, m["dark"]))
    parts.append(_tube(name + "_Torso", [Q(0.0, 0.12, 0), Q(-0.06, 0.55, 0)], 0.17, 12, m["flight_suit"], radii=[0.16, 0.19]))
    parts.append(_tube(name + "_Vest", [Q(0.04, 0.22, 0), Q(-0.02, 0.50, 0)], 0.2, 12, m["canvas"], radii=[0.19, 0.21]))
    parts.append(_tube(name + "_Shoulders", [Q(-0.06, 0.56, -0.2), Q(-0.06, 0.56, 0.2)], 0.09, 10, m["flight_suit"]))
    parts.append(_tube(name + "_Neck", [Q(-0.06, 0.58, 0), Q(-0.04, 0.70, 0)], 0.05, 8, m["skin_face"]))
    parts.append(_sphere(name + "_Head", Q(-0.03, 0.80, 0), 0.10, m["skin_face"], 14, 8))
    parts.append(_sphere(name + "_Helmet", Q(-0.05, 0.83, 0), 0.13, m["helmet"], 16, 8, scale=(0.95, 1.0, 0.95)))
    parts.append(_tube(name + "_Visor", [Q(0.07, 0.86, -0.09), Q(0.09, 0.86, 0.0), Q(0.07, 0.86, 0.09)], 0.03, 8, m["dark"]))
    # IHADSS: the helmet display unit, a little tube down in front of the right eye
    parts.append(_cyl(name + "_HDU", Q(0.03, 0.86, 0.10), Q(0.12, 0.80, 0.06), 0.016, mat=m["metal"]))
    parts.append(_box(name + "_HDUmount", Q(0.0, 0.90, 0.12), (0.03, 0.05, 0.05), m["dark"]))
    for k, hand in zip((1, -1), hands):
        sh = (-0.06, 0.54, k * 0.21)
        el = ((sh[0] + hand[0]) / 2 - 0.08, (sh[1] + hand[1]) / 2 - 0.12, k * 0.25)
        parts.append(_tube(name + "_Arm%d" % k, [Q(*sh), Q(*el)], 0.05, 8, m["flight_suit"]))
        parts.append(_tube(name + "_Fore%d" % k, [Q(*el), Q(*hand)], 0.042, 8, m["flight_suit"]))
        parts.append(_sphere(name + "_Hand%d" % k, Q(*hand), 0.045, m["dark"], 8, 6))
    return L.join(name, parts)


# --- 6. the cockpit shell -------------------------------------------------------------------------
def _span(a, b, step):
    n = max(1, int(round((b - a) / step)))
    return [a + (b - a) * i / n for i in range(n + 1)]


def _hw(ins, y, z, glass_ok=True):
    """Inner half-width for the liner at (y, z): the nearer wall, 2 cm inside, capped at MAX_HW."""
    ws = []
    for side in (1, -1):
        w, g = ins.wall(y, z, side)
        if w is not None and (glass_ok or not g):
            ws.append(w)
    return min(min(ws) if ws else MAX_HW, MAX_HW) - 0.02


def floor_at(y):
    return FLOOR_R if y < MID_Y else FLOOR_F


def _liner(ins, m):
    """The cockpit walls below the canopy sills, 2 cm inside the hull, both sides, floor to sill."""
    parts = []
    ys = _span(AFT_Y, FWD_Y, 0.06)
    for side in (1, -1):
        verts, faces = [], []
        nz = 14
        for i, y in enumerate(ys):
            sill = ins.sill(y, side)
            fl = floor_at(y) - 0.01
            for j in range(nz + 1):
                z = fl + (sill - fl) * j / nz
                w, g = ins.wall(y, min(z, sill - 0.01), side)
                w = min(w if w is not None else MAX_HW, MAX_HW) - 0.02
                verts.append((side * w, y, z))
        for i in range(len(ys) - 1):
            for j in range(nz):
                a = i * (nz + 1) + j
                f = (a, a + nz + 1, a + nz + 2, a + 1)
                faces.append(f if side > 0 else f[::-1])
        parts.append(_mesh("AH64_Pit_Liner%d" % side, verts, faces, m["interior"], smooth=True))
        # the sill: a rounded rail along the canopy edge
        rail = [(side * (_hw(ins, y, ins.sill(y, side) - 0.02) - 0.01), y, ins.sill(y, side) - 0.005) for y in _span(AFT_Y + 0.04, FWD_Y - 0.04, 0.12)]
        parts.append(_tube("AH64_Pit_Sill%d" % side, rail, 0.018, 6, m["frame_in"]))
    return parts


def _section(ins, y, z0, z1, inset=0.0, step=0.03):
    """Outline of the hull's inside across y from z0 up to z1 (or the roof): [(x, z)] closed."""
    right, left = [], []
    z = z0
    while z <= z1 + 1e-6:
        wr, _ = ins.wall(y, z, 1)
        wl, _ = ins.wall(y, z, -1)
        if wr is None or wl is None:
            if z > (z0 + z1) / 2:
                break
            z += step
            continue
        right.append((min(wr, MAX_HW) - inset, z))
        left.append((-(min(wl, MAX_HW) - inset), z))
        z += step
    return right + left[::-1]


def _wall(name, ins, y, z0, z1, m, mat="interior"):
    pts = _section(ins, y, z0, z1, 0.015)
    vs = [(x, y, z) for x, z in pts]
    return _mesh(name, vs, [tuple(range(len(vs)))], m[mat])


def _frame_arc(name, ins, y, z0, m, r=0.035):
    """An inner canopy frame across y: up the starboard wall, over the roof, down the port wall."""
    roof = ins.roof(y)
    pts = _section(ins, y, z0, roof - 0.02, r + 0.005, 0.04)
    if not pts:
        return None
    n = len(pts) // 2
    path = [(x, y, z) for x, z in pts[:n]] + [(0.0, y, roof - r - 0.01)] + [(x, y, z) for x, z in pts[n:]]
    return _tube(name, path, r, 6, m["frame_in"])


def build(body, m):
    """Strip the import's cockpits and build ours. Returns the new objects (parent them to the root)."""
    killed = strip_interior(body)
    ins = Inside(body)
    m = dict(m)
    m["armour"] = L.material("AH64_PitArmour", (0.10, 0.11, 0.10), 0.6, 0.3)
    m["button"] = L.material("AH64_Button", (0.10, 0.10, 0.095), 0.5)
    m["strap"] = L.material("AH64_Strap", (0.20, 0.19, 0.12), 0.9)
    m["floor"] = L.material("AH64_PitFloor", (0.06, 0.065, 0.06), 0.9)
    m["frame_in"] = L.material("AH64_FrameIn", (0.035, 0.038, 0.035), 0.6)
    m["shield"] = L.material("AH64_BlastShield", (0.50, 0.55, 0.56), 0.05, alpha=0.18)
    m["placard"] = L.material("AH64_Placard", (0.55, 0.50, 0.20), 0.6)
    m["helmet"] = L.material("AH64_HelmetOD", (0.07, 0.08, 0.06), 0.5)       # olive drab, not the old light grey
    L.clear(["AH64_Pit", "AH64_Seat", "AH64_Pilot", "DoorGunner_L", "AH64_Panel", "AH64_Shield"])
    parts, screens = [], []

    # floors, the walls fore, aft and between the cockpits, the liner and the canopy frames
    parts.append(_box("AH64_Pit_FloorR", (0, (AFT_Y + MID_Y) / 2, FLOOR_R - 0.015), (2 * MAX_HW, MID_Y - AFT_Y, 0.03), m["floor"]))
    parts.append(_box("AH64_Pit_FloorF", (0, (MID_Y + FWD_Y) / 2, FLOOR_F - 0.015), (2 * MAX_HW, FWD_Y - MID_Y, 0.03), m["floor"]))
    parts.append(_box("AH64_Pit_Step", (0, MID_Y + 0.01, (FLOOR_R + FLOOR_F) / 2), (2 * MAX_HW, 0.04, FLOOR_R - FLOOR_F), m["floor"]))
    parts += _liner(ins, m)
    parts.append(_wall("AH64_Pit_Aft", ins, AFT_Y, FLOOR_R - 0.02, 3.2, m, "armour"))
    parts.append(_wall("AH64_Pit_Fwd", ins, FWD_Y, FLOOR_F - 0.02, ins.sill(FWD_Y, 1) + 0.02, m))
    mid_top = 2.02
    parts.append(_wall("AH64_Pit_Mid", ins, MID_Y, FLOOR_F - 0.02, mid_top, m, "armour"))
    for y, nm in ((MID_Y, "Bow"), (AFT_Y + 0.14, "AftArc")):
        arc = _frame_arc("AH64_Pit_Frame" + nm, ins, y, ins.sill(y, 1) - 0.03, m)
        if arc:
            parts.append(arc)
    # the blast shield above the mid bulkhead, up to the bow frame (clear acrylic)
    sh_pts = _section(ins, MID_Y + 0.03, mid_top, ins.roof(MID_Y) - 0.03, 0.03)
    shield = _mesh("AH64_Shield", [(x, MID_Y + 0.03, z) for x, z in sh_pts], [tuple(range(len(sh_pts)))], m["shield"])

    # --- pilot station (rear): glareshield over two MPDs, the up-front display, standby gauges
    pf = Face((0.0, 1.84, 1.93), math.radians(18))
    parts.append(pf.box("AH64_Panel_R", 0.0, 0.0, 0.0, (0.86, 0.40, 0.10), m["panel"], bevel=0.01))
    parts.append(pf.box("AH64_Panel_R_Glare", 0.0, 0.215, 0.12, (0.90, 0.03, 0.24), m["dark"], bevel=0.008))
    parts.append(_tube("AH64_Panel_R_Lip", [pf.p(-0.40, 0.215, 0.235), pf.p(0.40, 0.215, 0.235)], 0.010, 8, m["dark"]))
    for k, (u, page) in enumerate(((-0.22, 0), (0.22, 1))):
        p, s = _mpd("AH64_Panel_R_MPD%d" % k, pf, u, 0.0, m, page)
        parts += p
        screens.append(s)
    # EUFD (up-front display) between them and the standby attitude / airspeed / altimeter
    parts.append(pf.box("AH64_Panel_R_EUFD", 0.0, 0.10, 0.025, (0.16, 0.08, 0.025), m["dark"], bevel=0.004))
    parts.append(pf.box("AH64_Panel_R_EUFDscr", 0.0, 0.10, 0.03, (0.13, 0.05, 0.004), m["screen"]))
    for j, v in enumerate((-0.01, -0.10)):
        g = pf.p(0.0, v, 0.0)
        parts.append(_cyl("AH64_Panel_R_Gauge%d" % j, g, pf.p(0.0, v, 0.022), 0.034, segs=16, mat=m["dark"]))
        parts.append(_cyl("AH64_Panel_R_GaugeF%d" % j, pf.p(0.0, v, 0.022), pf.p(0.0, v, 0.024), 0.028, segs=16, mat=m["gauge"]))
    for j in range(8):
        parts.append(pf.box("AH64_Panel_R_Sw%d" % j, -0.36 + j * 0.103, -0.17, 0.02, (0.02, 0.02, 0.02), m["button"]))
    parts.append(pf.box("AH64_Panel_R_Placard", 0.33, 0.16, 0.012, (0.10, 0.02, 0.004), m["placard"]))
    # the pilot's panel sits on a pedestal to the floor, between the knees
    parts.append(_box("AH64_Panel_R_Ped", (0.0, 1.80, (FLOOR_R + 1.74) / 2), (0.22, 0.14, 1.74 - FLOOR_R), m["panel"], bevel=0.01))

    # --- CPG station (front): two MPDs either side of the TADS sight hood (ORT/TEDAC) with its grips
    cf = Face((0.0, 3.16, 1.70), math.radians(14))
    parts.append(cf.box("AH64_Panel_F", 0.0, 0.0, 0.0, (1.06, 0.46, 0.10), m["panel"], bevel=0.01))
    parts.append(cf.box("AH64_Panel_F_Glare", 0.0, 0.24, 0.06, (0.80, 0.025, 0.12), m["dark"], bevel=0.008))
    for k, (u, page) in enumerate(((-0.36, 3), (0.36, 1))):
        p, s = _mpd("AH64_Panel_F_MPD%d" % k, cf, u, 0.02, m, page, size=0.16)
        parts += p
        screens.append(s)
    # the sight hood: a deep shrouded display with the eyepiece face, on an arm from the panel
    parts.append(cf.box("AH64_Panel_F_TEDAC", 0.0, 0.04, 0.30, (0.30, 0.26, 0.24), m["panel"], bevel=0.02))
    parts.append(cf.box("AH64_Panel_F_Hood", 0.0, 0.19, 0.36, (0.32, 0.04, 0.30), m["dark"], bevel=0.01))
    for k in (1, -1):
        parts.append(cf.box("AH64_Panel_F_HoodSide%d" % k, k * 0.155, 0.06, 0.36, (0.02, 0.27, 0.10), m["dark"]))
    screens.append(_screen("AH64_Panel_F_TEDACscr", cf, 0.0, 0.04, 0.20, 0.17, 2, 0.302))
    for k in (1, -1):
        # the two handgrips on the sides of the sight, thumb switches on top
        g0, g1 = cf.p(k * 0.19, -0.04, 0.30), cf.p(k * 0.25, -0.12, 0.38)
        parts.append(_cyl("AH64_Panel_F_GripArm%d" % k, cf.p(k * 0.15, 0.0, 0.25), g0, 0.016, mat=m["metal"]))
        parts.append(_cyl("AH64_Panel_F_Grip%d" % k, g0, g1, 0.024, 0.027, segs=10, mat=m["dark"]))
        parts.append(_sphere("AH64_Panel_F_Thumb%d" % k, g0 + (g0 - g1).normalized() * 0.012, 0.012, m["button"], 8, 6))
    for j in range(10):
        parts.append(cf.box("AH64_Panel_F_Sw%d" % j, -0.45 + j * 0.10, -0.20, 0.02, (0.02, 0.02, 0.02), m["button"]))

    # --- side consoles, flight controls, seats and crew for both stations
    stations = (("R", PILOT_SEAT, FLOOR_R, AFT_Y + 0.12, MID_Y - 0.12, 1.86),
                ("F", CPG_SEAT, FLOOR_F, MID_Y + 0.12, FWD_Y - 0.25, 1.66))
    for tag, s, fl, y0, y1, ctop in stations:
        for k in (1, -1):
            hw = _hw(ins, (y0 + y1) / 2, ctop - 0.05) - 0.07
            parts.append(_box("AH64_Pit_Con%s%d" % (tag, k), (k * hw, (y0 + y1) / 2, (ctop + fl) / 2), (0.15, y1 - y0, ctop - fl), m["panel"], bevel=0.01))
            nrow = int((y1 - y0) / 0.11)
            for r in range(nrow):
                yy = y0 + 0.06 + r * 0.11
                for c in range(3):
                    parts.append(_box("AH64_Pit_Con%s%d_Sw%d%d" % (tag, k, r, c), (k * (hw - 0.045 + c * 0.045), yy, ctop + 0.01),
                                      (0.025, 0.012, 0.02), m["button"]))
        # power levers on the left console
        hwl = _hw(ins, (y0 + y1) / 2, ctop - 0.05) - 0.07
        for j, dx in enumerate((-0.02, 0.025)):
            p0 = Vector((-(hwl + dx), y0 + 0.18, ctop))
            parts.append(_cyl("AH64_Pit_Power%s%d" % (tag, j), p0, p0 + Vector((0, 0.07, 0.08)), 0.008, segs=6, mat=m["metal"]))
            parts.append(_sphere("AH64_Pit_PowerKnob%s%d" % (tag, j), p0 + Vector((0, 0.07, 0.08)), 0.017, m["dark"], 8, 6))
        # cyclic between the knees, collective by the left hand, pedals
        base, top = Vector((0.0, s.y + 0.36, fl + 0.01)), Vector((0.0, s.y + 0.42, s.z + 0.18))
        parts.append(_cyl("AH64_Pit_Boot%s" % tag, base, base + Vector((0, 0, 0.07)), 0.055, 0.035, segs=10, mat=m["dark"]))
        parts.append(_cyl("AH64_Pit_Cyclic%s" % tag, base, top, 0.014, segs=8, mat=m["metal"]))
        parts.append(_cyl("AH64_Pit_CycGrip%s" % tag, top, top + Vector((0, 0.02, 0.12)), 0.022, 0.026, segs=10, mat=m["dark"]))
        c0, c1 = Vector((-0.30, s.y - 0.12, s.z + 0.02)), Vector((-0.30, s.y + 0.28, s.z + 0.12))
        parts.append(_cyl("AH64_Pit_Coll%s" % tag, c0, c1, 0.017, segs=8, mat=m["metal"]))
        parts.append(_box("AH64_Pit_CollHead%s" % tag, c1 + Vector((0, 0.03, 0.01)), (0.06, 0.09, 0.06), m["dark"], bevel=0.01))
        for k in (1, -1):
            parts.append(_box("AH64_Pit_Pedal%s%d" % (tag, k), (k * 0.14, s.y + 0.70, fl + 0.12), (0.09, 0.03, 0.17), m["dark"], math.radians(-20)))
        parts += _seat("AH64_Seat_" + tag, s, fl, m)

    pilot = _crew("AH64_Pilot", PILOT_SEAT, FLOOR_R, m, ((0.42, 0.20, 0.03), (0.30, 0.13, -0.30)))
    cpg = _crew("DoorGunner_L", CPG_SEAT, FLOOR_F, m, ((0.53, 0.20, 0.24), (0.53, 0.20, -0.24)))
    pit = L.join("AH64_Pit", [o for o in parts if o is not None])
    scr = L.join("AH64_PitScreens", screens)          # kept apart: joining into UV-less boxes loses the UVs
    info = {"stripped_faces": killed, "pit_tris": sum(len(p.vertices) - 2 for p in pit.data.polygons)}
    print("AH64 cockpit:", info)
    return [pit, scr, shield, pilot, cpg]

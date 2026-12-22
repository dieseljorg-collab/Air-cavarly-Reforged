"""UH-1Y Venom v3: the cockpit in detail. exec()'d into the uh1y_build namespace (after
uh1y_mech.py); replaces build_cockpit.

Laid out from the person's 360 video of a Venom in flight (forward view from the cabin): a low,
wide instrument panel with four MFDs (the middle two close together, two small display control
units between them, lower down), a black glareshield; a long centre pedestal of control heads
running back between the seats; an overhead console hanging from the roof with an avionics box
behind it; armoured crashworthy seats with tan side wings and headrests, on stroking posts;
behind the seats, black X-braced frames with avionics racks; a red fire extinguisher on the
right-hand post. Cyclic, collective and pedals keep their names, pivots and clips for the game.

Drawing frame (x aft, y up, s starboard) as everywhere in these scripts."""
import math
import bpy
from mathutils import Vector, Matrix

AFT = L.D_dir(1, 0).normalized()
UPV = L.D_dir(0, 1).normalized()
STB = Vector((1, 0, 0))


class Boxes:
    """Many small oriented boxes collected into one mesh (keys, switches, ribs)."""

    def __init__(self):
        self.v, self.f = [], []

    def add(self, c, u, v, size):
        """Box centred at c (model), edges along u, v and n = u x v; size (su, sv, sn)."""
        u, v = Vector(u).normalized(), Vector(v).normalized()
        n = u.cross(v).normalized()
        su, sv, sn = size[0] / 2, size[1] / 2, size[2] / 2
        b = len(self.v)
        for (a, bb, cc) in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                            (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
            self.v.append(Vector(c) + u * a * su + v * bb * sv + n * cc * sn)
        for q in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            self.f.append(tuple(b + i for i in q))

    def mesh(self, name, mat):
        if not self.v:
            return None
        return _mesh(name, self.v, self.f, mat, smooth=False)


def obox(name, c, u, v, size, mat):
    bx = Boxes()
    bx.add(c, u, v, size)
    return bx.mesh(name, mat)


def P(x, y, s=0.0):
    return D(x, y, s)


def _face_axes(tilt_deg):
    """Axes of a panel face leaning its top forward by tilt: (across, up-the-face, normal to the
    pilots)."""
    t = math.radians(tilt_deg)
    up = (UPV * math.cos(t) - AFT * math.sin(t)).normalized()
    n = (AFT * math.cos(t) + UPV * math.sin(t)).normalized()
    return STB, up, n


def _keypad(bx, c, u, v, n, cols, rows, pitch, key=0.014, raise_=0.006):
    for i in range(cols):
        for j in range(rows):
            p = c + u * ((i - (cols - 1) / 2) * pitch) + v * ((j - (rows - 1) / 2) * pitch) + n * raise_ / 2
            bx.add(p, u, v, (key, key, raise_))


def _mfd(parts, keys, name, c, u, v, n, w, h, mat_screen, u0, m):
    """A multifunction display: bezel, screen (MFD atlas half u0), bezel keys all round, two
    rocker knobs at the bottom corners."""
    bw, bh = w + 0.07, h + 0.075
    parts.append(obox(name + "_Bezel", c - n * 0.012, u, v, (bw, bh, 0.03), m["dark"]))
    sc = _screen(name, c + n * 0.004, u, v, w, h, mat_screen, u0)
    parts.append(sc)
    for i in range(5):              # top and bottom rows
        for sy in (1, -1):
            keys.add(c + u * (-w * 0.38 + i * w * 0.19) + v * sy * (h / 2 + 0.019) + n * 0.006, u, v, (0.022, 0.012, 0.008))
    for j in range(4):              # side columns
        for sx in (1, -1):
            keys.add(c + u * sx * (w / 2 + 0.019) + v * (-h * 0.33 + j * h * 0.22) + n * 0.006, u, v, (0.012, 0.020, 0.008))
    for sx in (1, -1):
        parts.append(cyl(name + "_Knob%d" % sx, c + u * sx * (bw / 2 - 0.012) - v * (bh / 2 - 0.012), c + u * sx * (bw / 2 - 0.012) - v * (bh / 2 - 0.012) + n * 0.018,
                         0.009, segs=8, mat=m["metal"]))


def _armoured_seat(name, at, m, side):
    """Crashworthy armoured pilot seat: bucket and back in black, tan armour wings each side of
    the back and the headrest, stroking posts behind (chrome energy absorbers), lap belt and
    shoulder straps."""
    x, y, s = at
    parts = []
    tan = m["armour"]
    # bucket: pan and the front lip
    parts.append(obox(name + "_Pan", P(x - 0.02, y - 0.05, s), STB, AFT, (0.46, 0.46, 0.08), m["seat"]))
    parts.append(obox(name + "_Cushion", P(x - 0.03, y - 0.005, s), STB, AFT, (0.42, 0.42, 0.05), m["canvas"]))
    lean = math.radians(14)
    bu = (UPV * math.cos(lean) + AFT * math.sin(lean)).normalized()     # up the seat back
    bn = (AFT * math.cos(lean) - UPV * math.sin(lean)).normalized() * -1  # towards the sitter
    b0 = P(x + 0.23, y - 0.02, s)
    parts.append(obox(name + "_Back", b0 + bu * 0.40 - bn * 0.03, STB, bu, (0.46, 0.80, 0.07), m["seat"]))
    parts.append(obox(name + "_BackPad", b0 + bu * 0.38 + bn * 0.015, STB, bu, (0.38, 0.62, 0.04), m["canvas"]))
    # armour: two wings angled in, up the back's sides, and the headrest plate
    for k in (1, -1):
        wing_u = (bn * 0.92 - STB * k * 0.38).normalized()      # toed in a little
        c = b0 + bu * 0.46 + STB * k * 0.255 + bn * 0.07
        parts.append(obox(name + "_Wing%d" % k, c, wing_u, bu, (0.19, 0.78, 0.025), tan))
        # side of the bucket
        parts.append(obox(name + "_Side%d" % k, P(x - 0.02, y + 0.05, s + k * 0.235), AFT, UPV, (0.44, 0.16, 0.02), tan))
    parts.append(obox(name + "_Head", b0 + bu * 0.92 - bn * 0.01, STB, bu, (0.34, 0.24, 0.05), tan))
    parts.append(obox(name + "_HeadPad", b0 + bu * 0.92 + bn * 0.03, STB, bu, (0.24, 0.16, 0.04), m["canvas"]))
    # stroking posts behind the seat, floor to roof, with the chrome absorber tubes
    for k in (1, -1):
        p0 = P(x + 0.36, PIT_FLOOR, s + k * 0.17)
        p1 = P(x + 0.36, 2.45, s + k * 0.17)
        parts.append(cyl(name + "_Post%d" % k, p0, p1, 0.022, segs=10, mat=m["seat"]))
        parts.append(cyl(name + "_Stroke%d" % k, P(x + 0.32, y + 0.05, s + k * 0.17), P(x + 0.32, y + 0.62, s + k * 0.17), 0.028, segs=16, mat=m["chrome"]))
    # base under the bucket
    parts.append(obox(name + "_Base", P(x, (y + PIT_FLOOR) / 2 - 0.04, s), STB, AFT, (0.34, 0.34, y - PIT_FLOOR - 0.10), m["panel"]))
    # harness: two shoulder straps over the back, a lap belt with the rotary buckle
    for k in (1, -1):
        parts.append(tube(name + "_Shoulder%d" % k, [b0 + bu * 0.70 + STB * k * 0.09 + bn * 0.05,
                                                    P(x - 0.05, y + 0.30, s + k * 0.10), P(x - 0.12, y + 0.10, s + k * 0.03)],
                          0.012, 4, m["strap_olive"]))
        parts.append(tube(name + "_Lap%d" % k, [P(x + 0.10, y + 0.04, s + k * 0.22), P(x - 0.12, y + 0.10, s + k * 0.03)], 0.012, 4, m["strap_olive"]))
    parts.append(cyl(name + "_Buckle", P(x - 0.13, y + 0.10, s), P(x - 0.15, y + 0.11, s), 0.04, segs=12, mat=m["metal"]))
    return parts


def build_cockpit(m):
    L.clear(["UH1Y_Pit", "UH1Y_Pilot_", "UH1Y_Screen", "UH1Y_Cyclic", "UH1Y_Collective", "UH1Y_Pedal"])
    m.setdefault("armour", L.material("UH1Y_Armour", (0.48, 0.42, 0.32), 0.8))
    m.setdefault("chrome", L.material("UH1Y_Chrome", (0.80, 0.80, 0.82), 0.12, 1.0))
    m.setdefault("strap_olive", L.material("UH1Y_StrapOlive", (0.22, 0.22, 0.14), 0.9))
    m.setdefault("red", L.material("UH1Y_Red", (0.55, 0.04, 0.03), 0.4))
    m.setdefault("label", L.material("UH1Y_Label", (0.62, 0.52, 0.30), 0.7))
    m.setdefault("mesh_grey", L.material("UH1Y_MeshGrey", (0.30, 0.28, 0.25), 0.8, 0.3))
    parts = []
    keys = Boxes()        # small black keys and switches
    knobs = Boxes()       # light-grey knobs and toggles
    # floor from the nose bulkhead back to the cabin, with anti-slip mats in front of each seat
    xs = [1.05 + 0.1 * i for i in range(12)]
    edge = [(x, hull_loft.half_width(x, PIT_FLOOR) - 0.03) for x in xs]
    verts = [D(x, PIT_FLOOR, w) for x, w in edge] + [D(x, PIT_FLOOR, -w) for x, w in reversed(edge)]
    parts.append(_mesh("UH1Y_Pit_Floor", verts, [tuple(range(len(verts)))], m["floor"], smooth=False))
    for sd in (0.5, -0.5):
        parts.append(obox("UH1Y_Pit_Mat%d" % int(sd * 10), P(1.50, PIT_FLOOR + 0.004, sd), STB, AFT, (0.44, 0.60, 0.008), m["dark"]))
    # nose bulkhead under the panel (avionics bay behind it)
    ring = hull_loft.ring(1.08, 28)
    verts = [D(1.08, min(y, 1.62), sd * 0.97) for (y, sd) in ring]
    parts.append(_mesh("UH1Y_Pit_NoseBulkhead", verts, [tuple(range(len(verts)))], m["interior"], smooth=False))

    # --- instrument panel -----------------------------------------------------------------------
    u, v, n = _face_axes(16)
    pc = P(1.20, 1.40, 0.0)
    parts.append(obox("UH1Y_Pit_Panel", pc - n * 0.10, u, v, (1.86, 0.44, 0.20), m["panel"]))
    # glareshield: flat top over the panel, a lip overhanging it, sides turned down at the ends
    gs_c = P(1.08, 1.655, 0.0)
    parts.append(obox("UH1Y_Pit_Glareshield", gs_c, STB, AFT, (1.88, 0.40, 0.035), m["dark"]))
    parts.append(obox("UH1Y_Pit_GlareLip", P(1.29, 1.640, 0.0), STB, UPV, (1.88, 0.05, 0.03), m["dark"]))
    for k in (1, -1):
        parts.append(obox("UH1Y_Pit_GlareEnd%d" % k, P(1.15, 1.55, k * 0.93), AFT, UPV, (0.32, 0.22, 0.03), m["dark"]))
    screen_mat = _screen_mat("UH1Y_ScreenPFD", 0.0)
    for k, (sx, u0) in enumerate(((0.68, 0.0), (0.27, 0.5), (-0.27, 0.5), (-0.68, 0.0))):
        c = pc + u * sx + v * 0.04 + n * 0.002
        _mfd(parts, keys, "UH1Y_Screen_%d" % k, c, u, v, n, 0.215, 0.165, screen_mat, u0, m)
    # the two display control units between the middle MFDs: small screen over a key grid
    for k, sx in enumerate((0.075, -0.075)):
        c = pc + u * sx - v * 0.07 + n * 0.002
        parts.append(obox("UH1Y_Pit_DCU%d" % k, c - n * 0.01, u, v, (0.13, 0.20, 0.02), m["dark"]))
        parts.append(_screen("UH1Y_Screen_DCU%d" % k, c + v * 0.045 + n * 0.003, u, v, 0.09, 0.07, screen_mat, 0.0))
        _keypad(keys, c - v * 0.045 + n * 0.003, u, v, n, 4, 3, 0.022)
    # standby flight instrument in the middle, above the DCUs
    c = pc + v * 0.12 + n * 0.002
    parts.append(obox("UH1Y_Pit_Standby", c - n * 0.01, u, v, (0.10, 0.10, 0.02), m["dark"]))
    parts.append(_screen("UH1Y_Screen_Standby", c + n * 0.003, u, v, 0.075, 0.075, screen_mat, 0.0))
    # switch rows under the outer MFDs and along the panel bottom
    for sx in (0.68, -0.68, 0.27, -0.27):
        for i in range(6):
            knobs.add(pc + u * (sx - 0.10 + i * 0.04) - v * 0.165 + n * 0.012, u, v, (0.010, 0.010, 0.025))
    # --- centre pedestal: a front section under the panel, then control heads back to the seats --
    ped_front = P(1.36, 1.12, 0.0)
    parts.append(obox("UH1Y_Pit_PedestalFront", ped_front, STB, (UPV - AFT * 0.35).normalized(), (0.36, 0.40, 0.16), m["panel"]))
    for k in range(2):           # two CDU keypads on the front section (the big key panels in the video)
        c = P(1.43 + 0.0, 1.08 + 0.12 * k, 0.0) + AFT * 0.02
        vv = (UPV - AFT * 0.35).normalized()
        nn = STB.cross(vv).normalized()
        parts.append(obox("UH1Y_Pit_CDU%d" % k, c, STB, vv, (0.30, 0.11, 0.015), m["dark"]))
        _keypad(keys, c + nn * 0.008, STB, vv, nn, 10, 4, 0.024, key=0.016)
    ped_top = []
    x0, x1 = 1.52, 2.20
    parts.append(obox("UH1Y_Pit_Pedestal", P((x0 + x1) / 2, 0.93 + 0.13, 0.0), STB, AFT, (0.34, x1 - x0, 0.26), m["panel"]))
    for j in range(5):           # control heads: each a black faceplate with knobs and buttons
        cx = x0 + 0.07 + j * 0.13
        c = P(cx, 1.195, 0.0)
        parts.append(obox("UH1Y_Pit_Head%d" % j, c, STB, AFT, (0.31, 0.12, 0.012), m["dark"]))
        for i in range(5):
            if j % 2 == 0:
                knobs.add(c + STB * (-0.12 + i * 0.06) + UPV * 0.012, STB, AFT, (0.022, 0.022, 0.020))
            else:
                keys.add(c + STB * (-0.12 + i * 0.06) + UPV * 0.008, STB, AFT, (0.03, 0.02, 0.008))
    # --- overhead console and the avionics box behind it ------------------------------------------
    oc = P(1.92, 2.32, 0.0)
    parts.append(obox("UH1Y_Pit_Overhead", oc, STB, AFT, (0.40, 0.62, 0.16), m["panel"]))
    for i in range(6):           # circuit breakers / toggles on its underside
        for j in range(8):
            knobs.add(oc + STB * (-0.15 + i * 0.06) + AFT * (-0.25 + j * 0.07) - UPV * 0.085, STB, AFT, (0.012, 0.012, 0.022))
    ab = P(2.28, 2.20, 0.0)
    parts.append(obox("UH1Y_Pit_AvionicsBox", ab, STB, UPV, (0.48, 0.36, 0.30), m["dark"]))
    parts.append(obox("UH1Y_Pit_AvionicsLabel", ab + AFT * 0.151 + STB * 0.08, STB, UPV, (0.14, 0.10, 0.004), m["label"]))
    parts.append(obox("UH1Y_Pit_AvionicsLabel2", ab + AFT * 0.151 - STB * 0.10, STB, UPV, (0.10, 0.10, 0.004), m["label"]))
    for k in (1, -1):            # perforated covers either side of it
        parts.append(obox("UH1Y_Pit_MeshCover%d" % k, P(2.20, 2.30, k * 0.36), STB, AFT, (0.26, 0.50, 0.12), m["mesh_grey"]))

    # --- the cockpit/cabin bulkhead frames: posts and X braces behind the seats --------------------
    for side in (1, -1):
        sx0, sx1 = 0.30, 0.96
        xb = 2.40
        parts.append(cyl("UH1Y_Pit_FramePostIn%d" % side, P(xb, PIT_FLOOR, side * sx0), P(xb, 2.42, side * sx0), 0.03, segs=8, mat=m["seat"]))
        parts.append(obox("UH1Y_Pit_FramePost%d" % side, P(2.15, 1.70, side * 0.98), AFT, UPV, (0.10, 1.50, 0.10), m["interior"]))
        parts.append(tube("UH1Y_Pit_XA%d" % side, [P(xb, PIT_FLOOR + 0.30, side * sx0), P(xb, 2.30, side * sx1)], 0.022, 6, m["seat"]))
        parts.append(tube("UH1Y_Pit_XB%d" % side, [P(xb, PIT_FLOOR + 0.30, side * sx1), P(xb, 2.30, side * sx0)], 0.022, 6, m["seat"]))
        parts.append(tube("UH1Y_Pit_XH%d" % side, [P(xb, PIT_FLOOR + 0.30, side * sx0), P(xb, PIT_FLOOR + 0.30, side * sx1)], 0.022, 6, m["seat"]))
        # avionics rack boxes behind the braces, wiring looms
        for j in range(3):
            parts.append(obox("UH1Y_Pit_Rack%d%d" % (side, j), P(xb + 0.10, 1.25 + j * 0.30, side * 0.62), STB, UPV, (0.50, 0.24, 0.16), m["dark"] if j % 2 else m["interior"]))
        parts.append(tube("UH1Y_Pit_Loom%d" % side, [P(xb + 0.02, 2.35, side * 0.40), P(xb + 0.02, 1.90, side * 0.85), P(xb + 0.02, 1.20, side * 0.90)], 0.018, 6, m["strap"]))
        # door-frame grab handle
        parts.append(tube("UH1Y_Pit_Grab%d" % side, [P(1.95, 2.30, side * 0.80), P(1.97, 2.34, side * 0.72), P(1.70, 2.38, side * 0.70), P(1.66, 2.34, side * 0.78)], 0.012, 6, m["dark"]))
    # fire extinguisher on the right post
    ex = (2.28, 0.88)
    parts.append(cyl("UH1Y_Pit_Extinguisher", P(ex[0], 1.45, ex[1]), P(ex[0], 1.85, ex[1]), 0.065, segs=14, mat=m["red"]))
    parts.append(cyl("UH1Y_Pit_ExtHead", P(ex[0], 1.85, ex[1]), P(ex[0], 1.92, ex[1]), 0.03, segs=8, mat=m["metal"]))
    for yy in (1.55, 1.75):
        parts.append(tube("UH1Y_Pit_ExtStrap%d" % int(yy * 100), [P(ex[0] - 0.07, yy, ex[1]), P(ex[0], yy, ex[1] - 0.07), P(ex[0] + 0.07, yy, ex[1])], 0.008, 4, m["metal"]))

    # --- seats ------------------------------------------------------------------------------------------
    for k, seat in enumerate(PILOT_SEATS):
        parts += _armoured_seat("UH1Y_Pit_Seat%d" % k, seat, m, 1 if seat[2] > 0 else -1)
    parts.append(keys.mesh("UH1Y_Pit_Keys", m["dark"]))
    parts.append(knobs.mesh("UH1Y_Pit_Knobs", m["metal"]))
    cockpit = L.join("UH1Y_Pit", [p for p in parts if p is not None])

    # --- flight controls (their own objects: the game animates them) ------------------------------------
    ctrls = []
    for k, (x, y, sd) in enumerate(PILOT_SEATS):
        base = P(x - 0.47, PIT_FLOOR, sd)
        cp = [base, P(x - 0.47, PIT_FLOOR + 0.30, sd), P(x - 0.42, PIT_FLOOR + 0.48, sd), P(x - 0.40, PIT_FLOOR + 0.60, sd)]
        stick = tube("UH1Y_Cyclic_%d" % k, cp, 0.016, 10, m["dark"])
        boot = cyl("UH1Y_CyclicBoot_%d" % k, base, base + UPV * 0.10, 0.06, 0.03, segs=12, mat=m["seat"])
        gp = P(x - 0.40, PIT_FLOOR + 0.60, sd)
        grip = tube("UH1Y_CyclicGrip_%d" % k, [gp, gp + UPV * 0.15 - AFT * 0.02], 0.024, 10, m["dark"], radii=[0.022, 0.026])
        hat = cyl("UH1Y_CyclicHat_%d" % k, gp + UPV * 0.15, gp + UPV * 0.17 - AFT * 0.01, 0.012, segs=8, mat=m["metal"])
        trig = obox("UH1Y_CyclicTrig_%d" % k, gp + UPV * 0.10 - AFT * 0.03, STB, UPV, (0.012, 0.03, 0.012), m["metal"])
        cyc = L.join("UH1Y_Cyclic_%d" % k, [stick, boot, grip, hat, trig])
        L.set_origin(cyc, base)
        # collective: pivot beside the seat (pilot's left), lever forward-up, switch box head,
        # twist grip throttles
        pv = P(x + 0.10, y - 0.08, sd - 0.30)
        tip = P(x - 0.42, y + 0.06, sd - 0.30)
        lever = tube("UH1Y_Collective_%d" % k, [pv, tip], 0.02, 10, m["dark"])
        tg = cyl("UH1Y_CollectiveTwist_%d" % k, tip + AFT * 0.16, tip + AFT * 0.04, 0.028, segs=12, mat=m["seat"])
        head = obox("UH1Y_CollectiveHead_%d" % k, tip - AFT * 0.02 + UPV * 0.02, STB, AFT, (0.07, 0.09, 0.06), m["panel"])
        sw = Boxes()
        for i in range(3):
            sw.add(tip - AFT * (0.0 + 0.03 * i) + UPV * 0.055, STB, AFT, (0.012, 0.012, 0.02))
        swm = sw.mesh("UH1Y_CollectiveSw_%d" % k, m["metal"])
        pvb = cyl("UH1Y_CollectivePivot_%d" % k, pv + STB * 0.04, pv - STB * 0.04, 0.035, segs=10, mat=m["steel"])
        col = L.join("UH1Y_Collective_%d" % k, [lever, tg, head, swm, pvb])
        L.set_origin(col, pv)
        ped = []
        for j in (1, -1):
            arm_top = P(x - 0.86, PIT_FLOOR + 0.40, sd + j * 0.13)
            foot = P(x - 0.80, PIT_FLOOR + 0.12, sd + j * 0.13)
            arm = tube("UH1Y_PedalArm_%d%d" % (k, j), [arm_top, foot], 0.014, 6, m["metal"])
            plate = obox("UH1Y_PedalPlate_%d%d" % (k, j), foot + AFT * 0.02, STB, (UPV - AFT * 0.6).normalized(), (0.10, 0.20, 0.02), m["dark"])
            ped.append(L.join("UH1Y_Pedal_%d%d" % (k, j), [arm, plate]))
        ctrls += [cyc, col] + ped
    for ob in ctrls:
        L.parent_keep(ob, cockpit)
    pilots = [_crew("UH1Y_Pilot_R", PILOT_SEATS[0], m, hands=((-0.40, 0.42), (-0.30, 0.18))),
              _crew("UH1Y_Pilot_L", PILOT_SEATS[1], m, hands=((-0.30, 0.18), (-0.40, 0.42)))]
    return [cockpit] + pilots


VIEWS.update({
    "pit_fwd": ("D", (2.85, 2.20, 0.10), (1.10, 1.35, 0.0), -16),
    "pit_seat": ("D", (1.20, 1.90, -0.35), (2.10, 1.40, 0.45), -18),
    "pit_panel": ("D", (1.95, 2.05, 0.50), (1.15, 1.40, 0.10), -20),
})

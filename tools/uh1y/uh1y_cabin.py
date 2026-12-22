"""UH-1Y Venom v3: cabin detail on top of the v2 cabin (floor, transmission-well box with sling
seats, gunner seats, gun mounts). exec()'d into the uh1y_build namespace after uh1y_pit.py.

From the person's 360 video: the ceiling is open structure, transverse frames with big round
lightening holes, white wiring looms clamped along it, roof panels with round vents; the
transmission well and aft wall carry tan padded panels with stowage pouches; the crew chiefs sit
by the door posts on seats hung from chrome energy-absorber tubes; intercom cords hang from the
roof; tie-down rings in the floor, the cargo-hook hatch in the middle."""
import math
from mathutils import Vector

_build_cabin_v2 = build_cabin


def _hole_frame(parts, name, x, m, holes=3):
    """A transverse roof frame: a deep channel across the ceiling with round lightening holes
    (each a rim ring and a dark inset disc), just under the roof."""
    yt = hull_loft.sec(x)[2]
    y0 = yt - 0.17                  # kept shallow: the door gunners' eyes look forward under it
    hw = hull_loft.half_width(x, y0) - 0.06
    parts.append(obox(name, P(x, y0 + 0.08, 0.0), STB, UPV, (2 * hw, 0.14, 0.03), m["interior"]))
    parts.append(obox(name + "_Flange", P(x, y0, 0.0), STB, AFT, (2 * hw, 0.08, 0.012), m["interior"]))
    for i in range(holes):
        s = (i - (holes - 1) / 2) * (2 * hw / holes)
        c = P(x, y0 + 0.08, s)
        parts.append(_ring(name + "_Rim%d" % i, c, 0.048, 0.008, m["interior"], n=20, axis=_ax_x()))
        parts.append(cyl(name + "_Hole%d" % i, c - AFT * 0.016, c + AFT * 0.016, 0.042, segs=20, mat=m["dark"]))


def _ax_x():
    """Matrix taking the XY circle of _ring into a plane across the fuselage (normal = AFT)."""
    from mathutils import Matrix
    a = AFT
    b = STB
    c = a.cross(b)
    return Matrix((b, c, a)).transposed()


def _coil(name, top, length, m):
    """A coiled intercom cord hanging from the roof, a plug at the end."""
    pts = []
    n = 40
    for i in range(n + 1):
        t = i / n
        a = t * 14 * math.pi
        pts.append(top + Vector((0.018 * math.cos(a), 0.018 * math.sin(a), -length * t)))
    return [tube(name, pts, 0.005, 4, m["dark"], cap=False),
            cyl(name + "_Plug", pts[-1], pts[-1] + Vector((0, 0, -0.06)), 0.012, segs=8, mat=m["metal"])]


def build_cabin(m):
    out = _build_cabin_v2(m)
    m.setdefault("armour", L.material("UH1Y_Armour", (0.48, 0.42, 0.32), 0.8))
    m.setdefault("chrome", L.material("UH1Y_Chrome", (0.80, 0.80, 0.82), 0.12, 1.0))
    m.setdefault("strap_olive", L.material("UH1Y_StrapOlive", (0.22, 0.22, 0.14), 0.9))
    m.setdefault("loom", L.material("UH1Y_Loom", (0.78, 0.76, 0.70), 0.7))
    L.clear(["UH1Y_CabinDetail"])
    parts = []
    small = Boxes()
    # --- ceiling: frames with lightening holes, longerons, looms, roof panels with vents -------------
    for k, x in enumerate((2.55, 3.40, 4.25)):
        _hole_frame(parts, "UH1Y_CabinDetail_Frame%d" % k, x, m)
    for sd in (-0.42, 0.42):
        pts = [P(x, hull_loft.sec(x)[2] - 0.18, sd) for x in (2.30, 3.0, 3.8, 4.40)]
        parts.append(tube("UH1Y_CabinDetail_Longeron%d" % int(sd * 100), pts, 0.035, 8, m["interior"]))
        loom = [P(x, hull_loft.sec(x)[2] - 0.24, sd * 0.78 + 0.03 * math.sin(x * 7)) for x in (2.30, 2.7, 3.1, 3.5, 3.9, 4.35)]
        parts.append(tube("UH1Y_CabinDetail_Loom%d" % int(sd * 100), loom, 0.022, 8, m["loom"]))
        for x in (2.7, 3.5, 4.1):
            small.add(P(x, hull_loft.sec(x)[2] - 0.24, sd * 0.78 + 0.03 * math.sin(x * 7)), STB, AFT, (0.06, 0.02, 0.06))
    for k, (x, sd) in enumerate(((2.95, 0.0), (3.85, 0.0), (2.95, -0.70), (2.95, 0.70), (3.85, -0.70), (3.85, 0.70))):
        c = P(x, hull_loft.sec(x)[2] - 0.035, sd)
        parts.append(cyl("UH1Y_CabinDetail_Vent%d" % k, c, c - UPV * 0.02, 0.055, segs=16, mat=m["dark"]))
        parts.append(_ring("UH1Y_CabinDetail_VentRim%d" % k, c - UPV * 0.02, 0.058, 0.008, m["metal"], n=16))
    # dome lights (a red and a white lens each) and the overhead grab rails by the doors
    for k, x in enumerate((2.85, 3.95)):
        c = P(x, hull_loft.sec(x)[2] - 0.05, 0.25)
        parts.append(obox("UH1Y_CabinDetail_Dome%d" % k, c, STB, AFT, (0.12, 0.08, 0.03), m["panel"]))
        parts.append(sphere("UH1Y_CabinDetail_DomeW%d" % k, c - UPV * 0.016 - STB * 0.03, 0.02, 10, 6, m["light_white"], scale=(1, 1, 0.5)))
        parts.append(sphere("UH1Y_CabinDetail_DomeR%d" % k, c - UPV * 0.016 + STB * 0.03, 0.02, 10, 6, m["light_red"], scale=(1, 1, 0.5)))
    for side in (1, -1):
        parts.append(tube("UH1Y_CabinDetail_Grab%d" % side, [P(3.55, 2.25, side * 0.92), P(3.6, 2.32, side * 0.88),
                                                           P(5.1, 2.32, side * 0.88), P(5.15, 2.25, side * 0.92)], 0.014, 6, m["dark"]))
    # intercom cords hanging from the roof over each seat row
    for k, (x, sd) in enumerate(((3.0, 0.62), (3.0, -0.62), (4.0, 0.35), (4.0, -0.35))):
        parts += _coil("UH1Y_CabinDetail_ICS%d" % k, P(x, hull_loft.sec(x)[2] - 0.30, sd), 0.42, m)
    # --- transmission well and aft wall: tan padded panels with stowage pouches -----------------------
    w = WELL
    fx = w["x0"] - 0.012
    for j in range(2):
        for i in range(2):
            c = P(fx, CABIN_FLOOR + 0.45 + 0.60 * j, (i - 0.5) * 0.48)
            parts.append(obox("UH1Y_CabinDetail_WellPad%d%d" % (j, i), c, STB, UPV, (0.44, 0.56, 0.035), m["armour"]))
    for side in (1, -1):
        for j in range(2):
            c = P((w["x0"] + w["x1"]) / 2, CABIN_FLOOR + 0.45 + 0.60 * j, side * (w["s"] + 0.012))
            parts.append(obox("UH1Y_CabinDetail_WellSide%d%d" % (side, j), c, AFT, UPV, (w["x1"] - w["x0"] - 0.10, 0.56, 0.035), m["armour"]))
        # pouches and a first-aid kit on the aft wall beside the well
        parts.append(obox("UH1Y_CabinDetail_Pouch%d" % side, P(5.38, 1.85, side * 0.80), STB, UPV, (0.22, 0.26, 0.08), m["canvas"]))
        parts.append(obox("UH1Y_CabinDetail_FirstAid%d" % side, P(5.38, 1.45, side * 0.80), STB, UPV, (0.26, 0.18, 0.10), m["strap_olive"]))
    # --- crew chief seats: hung from chrome absorber tubes on the door posts ---------------------------
    for side, seat in zip((1, -1), GUNNER_SEATS):
        x, y, sd = seat
        for dx in (-0.16, 0.16):
            base = P(x + dx, CABIN_FLOOR, sd - side * 0.26)
            top = P(x + dx, 2.36, sd - side * 0.26)
            parts.append(cyl("UH1Y_CabinDetail_GPost%d%d" % (side, int(dx * 100)), base, top, 0.022, segs=10, mat=m["seat"]))
            parts.append(cyl("UH1Y_CabinDetail_GStroke%d%d" % (side, int(dx * 100)), P(x + dx, y + 0.10, sd - side * 0.25), P(x + dx, y + 0.85, sd - side * 0.25),
                             0.03, segs=16, mat=m["chrome"]))
        # gunner's restraint: the monkey-harness strap from the roof
        parts.append(tube("UH1Y_CabinDetail_Monkey%d" % side, [P(x + 0.30, 2.40, sd - side * 0.10), P(x + 0.20, 1.90, sd + side * 0.05)], 0.012, 4, m["strap_olive"]))
        # ammunition can for the GAU-17 on the floor ahead of the seat
        parts.append(obox("UH1Y_CabinDetail_Ammo%d" % side, P(x - 0.38, CABIN_FLOOR + 0.17, sd + side * 0.05), STB, AFT, (0.30, 0.42, 0.34), m["pod"]))
        parts.append(tube("UH1Y_CabinDetail_Chute%d" % side, [P(x - 0.38, CABIN_FLOOR + 0.34, sd + side * 0.05), P(x - 0.55, 1.70, side * 1.00),
                                                            P(GUN_MOUNT[0], GUN_MOUNT[1] - 0.06, side * (GUN_MOUNT[2] - 0.05))], 0.035, 8, m["dark"]))
    # --- floor: tie-down rings on the rails, the cargo-hook hatch ------------------------------------------
    for i in range(5):
        for j in range(4):
            c = P(2.6 + i * 0.6, CABIN_FLOOR + 0.008, -0.6 + j * 0.4)
            parts.append(_ring("UH1Y_CabinDetail_Ring%d%d" % (i, j), c, 0.025, 0.005, m["metal"], n=10))
    parts.append(obox("UH1Y_CabinDetail_HookHatch", P(3.95, CABIN_FLOOR + 0.006, 0.0), STB, AFT, (0.46, 0.46, 0.01), m["panel"]))
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        small.add(P(3.95, CABIN_FLOOR + 0.012, 0.0) + STB * 0.2 * math.cos(a) + AFT * 0.2 * math.sin(a), STB, AFT, (0.03, 0.03, 0.01))
    parts.append(small.mesh("UH1Y_CabinDetail_Clamps", m["metal"]))
    out.append(L.join("UH1Y_CabinDetail", [p for p in parts if p is not None]))
    return out

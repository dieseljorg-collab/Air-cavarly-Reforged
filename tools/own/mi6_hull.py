"""Mi-6A outside, our own model, measured off the Mi-6A drawings in Krylya Rodiny (aircraft "16", Kubinka 1992;
50 px/m) with details from photos: the navigator's round glass nose, two D-25V intakes side by side with the oil
cooler's above them, big oval exhausts, stub wings, strapped-on fuel tanks, clamshell doors.

Drawing frame: x aft of the nose tip, y above the ground, s starboard, metres. The origin is on the ground
under the main rotor."""
import math

from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O
from own_lib import rect

GY = -.08
F = K.Frame(10.77, GY, 0.0)
D = F.D
HUB = D(10.77, 6.72)
MAST = F.dir(-math.sin(math.radians(3.5)), math.cos(math.radians(3.5)))
THUB = D(31.68, 6.90, 1.27)
TAX = Vector((1, 0, 0))                        # the tail rotor stands to starboard
kit = K.Kit(F)
tube, box, shell, Build = kit.tube, kit.box, kit.shell, K.Build
AFT = F.dir(1, 0)

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([
    (-.010, 1.745, 1.805, 1.865, .060, 2.0, 2.0),
    (0.000, 1.640, 1.805, 1.970, .165, 2.0, 2.0),
    (0.030, 1.545, 1.805, 2.070, .265, 2.0, 2.0),
    (0.080, 1.480, 1.805, 2.145, .335, 2.0, 2.0),
    (0.150, 1.430, 1.810, 2.205, .385, 2.0, 2.0),
    (0.250, 1.375, 1.815, 2.270, .440, 2.0, 2.0),
    (0.500, 1.280, 1.830, 2.410, .560, 2.0, 2.05),
    (0.800, 1.185, 1.870, 2.575, .700, 2.05, 2.15),
    (1.100, 1.105, 1.900, 2.735, .820, 2.1, 2.3),
    (1.200, 1.080, 1.920, 2.790, .855, 2.2, 2.35),
    (1.400, 1.035, 1.950, 3.020, .920, 2.45, 2.5),
    (1.550, 1.005, 1.980, 3.200, .965, 2.7, 2.6),
    (1.700, .975, 2.000, 3.330, 1.005, 2.9, 2.7),
    (1.900, .940, 2.020, 3.420, 1.050, 3.1, 2.8),
    (2.200, .900, 2.050, 3.465, 1.105, 3.2, 3.0),
    (2.600, .870, 2.080, 3.500, 1.165, 3.2, 3.2),
    (3.100, .845, 2.100, 3.540, 1.235, 3.1, 3.4),
    (3.600, .825, 2.100, 3.585, 1.295, 3.0, 3.6),
    (4.500, .800, 2.100, 3.660, 1.400, 2.9, 3.8),
    (5.300, .785, 2.100, 3.725, 1.475, 2.8, 4.0),
    (6.500, .760, 2.100, 3.820, 1.555, 2.7, 4.0),
    (8.000, .730, 2.100, 3.950, 1.600, 2.6, 4.0),
    (9.200, .705, 2.100, 4.120, 1.612, 2.5, 4.0),
    (10.70, .675, 2.100, 4.500, 1.615, 2.4, 4.0),
    (11.90, .650, 2.100, 4.680, 1.615, 2.3, 4.0),
    (12.80, .632, 2.100, 4.860, 1.615, 2.25, 4.0),
    (13.50, .618, 2.110, 5.000, 1.612, 2.2, 4.0),
    (15.42, .575, 2.150, 4.870, 1.610, 2.2, 3.9),
    (16.20, .575, 2.200, 4.815, 1.605, 2.2, 3.6),
    (17.00, .625, 2.300, 4.765, 1.590, 2.2, 3.2),
    (17.60, .700, 2.400, 4.735, 1.575, 2.2, 3.0),
    (18.45, .880, 2.550, 4.680, 1.520, 2.2, 2.8),
    (19.20, 1.180, 2.750, 4.640, 1.420, 2.2, 2.6),
    (20.00, 1.770, 3.050, 4.595, 1.240, 2.2, 2.4),
    (20.50, 2.300, 3.330, 4.560, 1.070, 2.2, 2.2),
    (20.87, 2.740, 3.560, 4.540, .915, 2.2, 2.1),
    (21.15, 2.745, 3.620, 4.520, .880, 2.2, 2.1),
    (23.20, 2.805, 3.600, 4.385, .805, 2.2, 2.1),
    (25.30, 2.860, 3.550, 4.235, .715, 2.2, 2.1),
    (27.50, 2.900, 3.500, 4.095, .580, 2.2, 2.2),
    (28.40, 2.915, 3.480, 4.030, .490, 2.2, 2.2),
    (29.50, 2.975, 3.460, 3.960, .350, 2.2, 2.2),
    (30.15, 3.140, 3.500, 3.920, .245, 2.2, 2.2),
    (30.50, 3.390, 3.600, 3.880, .165, 2.1, 2.1),
    (30.78, 3.700, 3.760, 3.850, .050, 2.0, 2.0),
])
FLOOR = 1.100
BULK = 3.62                                   # where the flight deck turns into the hold
CORE = K.Loft([
    (.28, 1.50, 1.81, 2.18, .36, 2.0, 2.0), (.50, 1.36, 1.83, 2.33, .48, 2.0, 2.05), (.80, 1.26, 1.87, 2.49, .62, 2.05, 2.15), (1.10, 1.19, 1.90, 2.65, .745, 2.1, 2.3), (1.20, 1.17, 1.92, 2.70, .78, 2.2, 2.35), (1.40, 1.12, 1.95, 2.92, .845, 2.45, 2.5),
    (1.55, 1.09, 1.98, 3.10, .89, 2.7, 2.6), (1.70, 1.06, 2.00, 3.23, .93, 2.9, 2.7), (1.90, 1.03, 2.02, 3.32, .975, 3.1, 2.8), (2.20, 1.00, 2.05, 3.365, 1.03, 3.2, 3.0), (2.60, .985, 2.08, 3.40, 1.085, 3.2, 3.2), (3.10, .985, 2.10, 3.42, 1.150, 3.1, 3.5), (3.60, .985, 2.10, 3.44, 1.205, 3.1, 3.8),
    (4.50, .985, 2.10, 3.45, 1.290, 3.4, 4.6), (5.30, .985, 2.10, 3.45, 1.345, 3.6, 5.0), (6.50, .985, 2.10, 3.45, 1.400, 3.8, 5.0), (8.00, .985, 2.10, 3.45, 1.430, 4.0, 5.0), (15.42, .985, 2.10, 3.45, 1.440, 4.0, 5.0),
    (17.00, .985, 2.20, 3.45, 1.420, 4.0, 4.0), (17.60, .985, 2.30, 3.45, 1.405, 4.0, 3.5), (18.45, 1.02, 2.40, 3.45, 1.350, 3.8, 3.0), (19.20, 1.33, 2.55, 3.45, 1.250, 3.6, 2.8), (20.00, 1.93, 2.85, 3.45, 1.050, 3.2, 2.5), (20.45, 2.50, 2.98, 3.44, .820, 2.8, 2.2),
])
o = O.Own(F, POD, "MI6", 24)
on, side_cut, front_cut, rings, frame_line, roof = o.on, o.side_cut, o.front_cut, o.rings, o.frame_line, o.roof
N = 24

# --- openings ------------------------------------------------------------------------------------
PORT_R = .222
WIN_L = [(4.25, 2.56), (5.285, 2.555), (6.285, 2.525), (7.38, 2.505), (9.04, 2.475), (10.53, 2.44), (11.46, 2.43), (12.90, 2.37), (14.10, 2.345)]
WIN_R = [(4.28, 2.56), (5.28, 2.55), (6.26, 2.53), (7.10, 2.51), (7.90, 2.495), (9.02, 2.475), (10.48, 2.44), (11.42, 2.43), (12.84, 2.37), (14.10, 2.345)]
DOOR_F = rect((6.98, 7.78), (1.35, 2.99))                # port, the hold's front door
DOOR_A = rect((13.63, 14.48), (1.12, 2.83))              # both sides
W_CTR = [(.035, 2.830), (.245, 2.825), (.225, 3.165), (.035, 3.175)]
W_MID = [(.285, 2.820), (.555, 2.790), (.520, 3.125), (.265, 3.160)]
W_OUT = [(1.335, 2.730), (1.500, 2.520), (1.790, 3.130), (1.630, 3.170)]           # side view
W_BROW = [(.42, 3.235), (.74, 3.205), (.66, 3.325), (.44, 3.345)]
W_SIDE = [(1.730, 2.500), (2.310, 2.500), (2.310, 3.000), (1.985, 3.000)]
W_ENG = rect((2.865, 3.325), (2.49, 2.98))               # the flight engineer's, port only
W_RAD = rect((3.17, 3.40), (2.62, 3.08))                 # the radio man's, starboard
NOSE_W = [[(.40, 1.965), (.665, 1.945), (.665, 2.275), (.405, 2.180)], [(.40, 1.770), (.665, 1.745), (.665, 1.550), (.425, 1.585)], [(.185, 1.945), (.335, 1.955), (.335, 2.135), (.215, 2.075)], [(.185, 1.770), (.335, 1.770), (.335, 1.610), (.215, 1.650)]]
HINGE_LO, HINGE_HI = (15.45, .960), (17.50, 2.765)       # the clamshells turn about this slanting line
SILL = (15.42, 1.065)
RAMP_L, RAMP_DEG = 2.72, 25.0


def pod_xs():
    return [-.01, 0, .012, .03, .055, .08, .11, .15, .2, .25, .32, .4, .5, .62, .72, .8, .95, 1.1, 1.2, 1.3, 1.4, 1.48, 1.55, 1.63, 1.7, 1.8, 1.9, 2.05, 2.2, 2.6, 3.1, 3.6, 4.5, 5.3, 6.5, 8.0, 9.2, 10.0, 10.7, 11.9, 12.8, 13.5, 14.5, 15.42, 16.2, SPLIT, 17.6, 18.0, 18.45, 18.85, 19.2, 19.6, 20.0, 20.25, 20.5, 20.7, 20.87, 21.0, 21.15, 22.2, 23.2, 24.3, 25.3, 26.4, 27.5, 28.0, 28.4, 29.0, 29.5, 29.85, 30.15, 30.35, 30.5, 30.65, 30.78]


SPLIT = 17.0                                  # the paint's two rows meet here


def core_xs():
    return [.28, .4, .5, .65, .8, .95, 1.1, 1.2, 1.3, 1.4, 1.55, 1.7, 1.9, 2.2, 2.6, 3.1, 3.6, 4.5, 5.3, 6.5, 8.0, 10.0, 12.0, 14.0, 15.42, 16.2, 17.0, 17.6, 18.0, 18.45, 18.85, 19.2, 19.6, 20.0, 20.25, 20.45]


def inner_cut(m, inset=.03, hi=30.6):
    """The hull a little drawn in: whatever stands on the skin is trimmed by it."""
    c = K.skin("c", F, K.Loft(POD.st, inset), [x for x in pod_xs() if .5 < x < hi], N, m["olive"])
    if sum(p.center.dot(p.normal) * p.area for p in c.data.polygons) < 0:
        c.data.flip_normals()
    return c


def pane(b, solid, cut, node, sd, d=.02):
    g = K.copy(solid, "MI6_Pane")
    g.data.materials[0] = b.m["glass"]
    K.boolean(g, cut, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    for v in g.data.vertices:
        v.co.x -= sd * d
    b.add(node, g)


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("MI6_Hull", F, POD, ax, N, sk)
    solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    # the clamshells, cut from the solid tail and hollowed
    aft = [(SILL[0], -1), (SILL[0], HINGE_LO[1]), HINGE_HI, (20.875, 2.752), (21.2, 2.74), (21.2, -1)]
    K.boolean(outer, K.prism_side("c", F, aft, -2.5, 2.5, edge))
    for sd, nm in ((-1, "L"), (1, "R")):
        d = K.copy(solid, "MI6_Clam" + nm)
        K.boolean(d, K.prism_side("c", F, [(SILL[0] + .012, -1), (SILL[0] + .012, HINGE_LO[1] - .014), (HINGE_HI[0] + .004, HINGE_HI[1] - .014), (20.86, 2.740), (21.2, 2.728), (21.2, -1)], sd * .006, sd * 2.5, m["ramp"]), 'INTERSECT')
        K.boolean(d, K.skin("c", F, K.Loft(POD.st, .075), [x for x in ax if 14.0 < x < 20.8], N, m["ramp"]))
        b.add("clam" + nm, d)
    # glass
    cuts = []
    for sd, wins in ((1, WIN_R), (-1, WIN_L)):
        for x, y in wins:
            p = K.disc_poly(x, y, PORT_R, 20)
            K.boolean(outer, side_cut(p, sd, edge, 0, .6, 2.0))
            pane(b, solid, side_cut(p, sd, rub, 0, .6, 2.0), "glass", sd)
        cuts += [front_cut(W_CTR, sd, rub, .9, 2.2, .03), front_cut(W_MID, sd, rub, .9, 2.2, .03), front_cut(W_BROW, sd, rub, 1.35, 2.4, .03), side_cut(W_OUT, sd, rub, .04, .60, 1.4), side_cut(W_SIDE, sd, rub, .05, .5, 1.6)]
        cuts += [side_cut(p, sd, rub, .03, .10, 1.0) for p in NOSE_W]
    cuts += [side_cut(W_ENG, -1, rub, .05, .6, 1.6), side_cut(W_RAD, 1, rub, .05, .6, 1.6)]
    cuts.append(K.prism_front("c", F, K.disc_poly(0, 1.808, .352, 28), -.2, .45, rub))
    cuts.append(K.prism_top("c", F, K.round_poly([(.30, -.15), (.62, -.21), (.62, .21), (.30, .15)], .04), .9, 1.6, rub))
    for q in cuts:
        k = K.copy(q, "keep")
        K.boolean(outer, q)
        g = K.skin("MI6_Glass", F, K.Loft(POD.st, .010), [x for x in ax if x < 4.6], N, m["glass"])
        g.data.materials.append(rub)
        K.boolean(g, k, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
    b.add("body", outer)
    b.solid = solid
    trim(b)


def ring_on(name, x, y, r, sd, w, mat, n=20, e=.004):
    return tube(name, [on(px, py, sd, e) for px, py in K.disc_poly(x, y, r, n) + [K.disc_poly(x, y, r, n)[0]]], w, mat, 4)


def trim(b):
    """Window rings, frames of the glass nose and the windscreen, doors, wipers."""
    m = b.m
    fr, B = m["olive"], lambda *q: b.add("body", *q)          # noqa: E731
    for sd, wins in ((1, WIN_R), (-1, WIN_L)):
        for x, y in wins:
            B(ring_on("wr", x, y, PORT_R + .012, sd, .013, fr))
        B(frame_line("wf", W_SIDE, sd, .015, fr, .05))
        for y in (2.485, 3.015):          # rails the side windows slide on
            B(tube("rail", [on(x, y, sd, .012) for x in (1.95, 2.35, 2.75, 3.75 if sd < 0 else 2.95)], .013, m["steel_d"], 5))
        for p in NOSE_W:
            B(frame_line("nw", p, sd, .010, fr, .03))
        B(frame_line("wo", W_OUT, sd, .013, fr, .04))
        for p in (W_CTR, W_MID):
            q = K.round_poly(p, .03)
            B(o.nose_line("ws", [(s, y) for s, y in q + q[:1]], sd, .012, fr, .004, 4, 2.4))
        q = K.round_poly(W_BROW, .03)
        B(o.nose_line("wb", q + q[:1], sd, .010, fr, .004, 4, 2.6))
        nx = lambda s, y: o.nose_x(s, y, 2.4)          # noqa: E731
        B(tube("wip", [(nx(.30, 2.80) - .03, 2.775, sd * .30), (nx(.36, 2.95) - .035, 2.95, sd * .36), (nx(.40, 3.08) - .03, 3.08, sd * .40)], .009, m["black"], 5))
        B(tube("wbl", [(nx(s, y) - .014, y, sd * s) for s, y in ((.33, 2.88), (.40, 3.08), (.45, 3.14))], .007, m["rubber"], 4))
        # doors: a raised frame, the hinge rail behind, handle
        for poly in ([DOOR_F] if sd < 0 else []) + [DOOR_A]:
            x0, x1, y0, y1 = poly[0][0], poly[1][0], poly[0][1], poly[2][1]
            B(frame_line("df", poly, sd, .014, m["frame"], .09))
            B(tube("dh", [on(x1 + .11, y, sd, .035) for y in (y0 + .35, (y0 + y1) / 2, y1 - .28)], .017, m["olive"], 6))
            for y in (y0 + .30, y1 - .24):
                B(box("dhb", on(x1 + .06, y, sd, .022), (.14, .05, .03), m["steel_d"], .004))
            B(tube("dg", [on(x0 + .10, y0 + .75, sd, -.01), on(x0 + .10, y0 + .75, sd, .03), on(x0 + .20, y0 + .75, sd, .03)], .012, m["steel"], 5))
    # the navigator's flat round pane: a heavy ring, two uprights
    c, rr = 1.808, .356
    B(tube("nring", [(o.nose_x(rr * math.cos(a), c + rr * math.sin(a), 1) - .008, c + rr * math.sin(a), rr * math.cos(a)) for a in (2 * math.pi * i / 30 for i in range(31))], .024, m["frame"], 7))
    for s in (-.185, .185):
        B(tube("nup", [(o.nose_x(s, y, 1) - .004, y, s) for y in (1.50, 1.62, 1.75, 1.88, 2.0, 2.11)], .013, m["frame"], 5))
    B(tube("nwip", [(o.nose_x(.03, 2.02, 1) - .02, 2.02, .03), (o.nose_x(.01, 1.75, 1) - .02, 1.75, .01)], .008, m["black"], 5))
    q = K.round_poly([(.30, -.15), (.62, -.21), (.62, .21), (.30, .15)], .04)
    B(tube("ncf", [(x, o.belly(x, s) - .004, s) for x, s in q + q[:1]], .012, fr, 4))


# --- roof: engines, cooler, gearbox -------------------------------------------------------------------
COWL = K.Profile([
    (3.42, [(.60, 3.35), (.64, 3.75), (.66, 3.95), (.65, 4.10), (.58, 4.24), (.44, 4.32), (.28, 4.30), (.12, 4.22), (0, 4.20)]),
    (3.60, [(.86, 3.35), (.93, 3.75), (.96, 3.98), (.95, 4.20), (.84, 4.44), (.62, 4.54), (.37, 4.47), (.15, 4.35), (0, 4.31)]),
    (3.95, [(1.00, 3.35), (1.10, 3.77), (1.14, 4.02), (1.12, 4.28), (1.00, 4.55), (.72, 4.70), (.40, 4.65), (.16, 4.55), (0, 4.52)]),
    (4.50, [(1.10, 3.35), (1.20, 3.79), (1.23, 4.06), (1.20, 4.33), (1.06, 4.61), (.76, 4.76), (.42, 4.745), (.17, 4.715), (0, 4.71)]),
    (5.70, [(1.20, 3.40), (1.31, 3.82), (1.34, 4.11), (1.30, 4.40), (1.14, 4.68), (.80, 4.84), (.45, 4.865), (.18, 4.875), (0, 4.88)]),
    (7.70, [(1.30, 3.45), (1.39, 3.87), (1.41, 4.16), (1.37, 4.45), (1.20, 4.78), (.86, 4.95), (.50, 4.995), (.20, 5.01), (0, 5.02)]),
    (8.60, [(1.20, 3.45), (1.27, 3.87), (1.28, 4.16), (1.22, 4.45), (1.05, 4.76), (.78, 4.93), (.50, 4.985), (.20, 5.01), (0, 5.02)]),
])
CAP = K.Profile([
    (7.92, [(1.28, 3.50), (1.325, 3.95), (1.32, 4.28), (1.00, 4.70), (.72, 4.99), (.60, 5.25), (.42, 5.45), (.20, 5.52), (0, 5.53)]),
    (8.25, [(1.36, 3.55), (1.412, 3.96), (1.405, 4.31), (1.11, 4.78), (.82, 5.07), (.64, 5.31), (.44, 5.52), (.21, 5.605), (0, 5.615)]),
    (8.60, [(1.38, 3.60), (1.415, 3.98), (1.41, 4.34), (1.15, 4.80), (.90, 5.12), (.68, 5.36), (.46, 5.58), (.22, 5.665), (0, 5.68)]),
    (9.50, [(1.36, 3.70), (1.39, 4.02), (1.35, 4.42), (1.15, 4.81), (.96, 5.12), (.76, 5.40), (.50, 5.64), (.25, 5.74), (0, 5.755)]),
    (10.20, [(1.18, 3.95), (1.19, 4.28), (1.15, 4.52), (1.08, 4.80), (.96, 5.11), (.78, 5.42), (.52, 5.68), (.26, 5.79), (0, 5.81)]),
    (11.80, [(1.08, 4.15), (1.09, 4.48), (1.07, 4.68), (1.02, 4.90), (.92, 5.18), (.76, 5.46), (.50, 5.72), (.25, 5.83), (0, 5.845)]),
    (12.60, [(.86, 4.35), (.87, 4.60), (.85, 4.78), (.80, 4.96), (.72, 5.15), (.60, 5.35), (.42, 5.52), (.20, 5.61), (0, 5.62)]),
    (13.00, [(.61, 4.50), (.63, 4.70), (.61, 4.85), (.58, 4.97), (.52, 5.10), (.44, 5.22), (.30, 5.32), (.15, 5.38), (0, 5.39)]),
    (13.30, [(.35, 4.62), (.36, 4.80), (.35, 4.88), (.33, 4.95), (.30, 5.02), (.25, 5.08), (.18, 5.13), (.10, 5.17), (0, 5.18)]),
    (13.44, [(.07, 4.70), (.08, 4.85), (.08, 4.90), (.07, 4.93), (.06, 4.96), (.05, 4.98), (.04, 5.00), (.02, 5.01), (0, 5.01)]),
])


def intake(name, c, ax, r, ln, m):
    """A round mouth: rolled lip, dark duct down to the first stage, bullet and struts."""
    out = [K.lathe(name, [(r + .055, ln), (r + .062, ln * .5), (r + .055, .14), (r + .035, .03), (r + .010, -.012), (r - .018, .0), (r - .038, .05), (r - .050, .16), (r - .052, .16)][::-1], c, ax, m["olive"], 28, caps=False)]
    out.append(K.lathe(name + "d", [(r - .0385, .055), (r - .052, .16), (r - .057, .51), (.05, .51)][::-1], c, ax, m["duct"], 28, caps=False))
    out.append(K.lathe(name + "l", [(r + .046, .055), (r + .038, .02), (r + .012, -.018), (r - .021, -.004), (r - .042, .05)][::-1], c, ax, m["lip"], 28, caps=False))
    out.append(K.lathe(name + "b", [(0, .10), (.045, .112), (.085, .16), (.105, .24), (.11, .52)], c, ax, m["steel_d"], 18, caps=False))
    ax = ax.normalized()
    u = ax.orthogonal().normalized()
    w = ax.cross(u)
    for k in range(5):
        a = 2 * math.pi * k / 5 + .3
        d = u * math.cos(a) + w * math.sin(a)
        out.append(K.foil(name + "s", [(c + ax * .22 + d * q, c + ax * .40 + d * q, ax.cross(d), .16) for q in (.09, r - .045)], m["steel_d"], 3))
    for k in range(16):
        a = 2 * math.pi * k / 16
        d = u * math.cos(a) + w * math.sin(a)
        t = ax.cross(d)
        out.append(K.foil(name + "v", [(c + ax * .44 + d * q - t * .035, c + ax * .50 + d * q + t * .035, ax.cross(t), .10) for q in (.11, r - .057)], m["steel"], 2))
    return out


def ellipse_rings(name, C, X, T, nrm, secs, mat, n=30, cap=False):
    """Oval rings (half length, half height, out along nrm, shift along X)."""
    vs, fs = [], []
    for a, h, d, sh in secs:
        vs += [C + X * (sh + a * math.cos(2 * math.pi * i / n)) + T * (h * math.sin(2 * math.pi * i / n)) + nrm * d for i in range(n)]
    for k in range(len(secs) - 1):
        fs += [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for i in range(n)]
    if cap:
        fs.append(tuple(range((len(secs) - 1) * n, len(secs) * n)))
    ob = S.mesh_object(name, vs, fs, mat, True)
    ob.data.set_sharp_from_angle(angle=.7)
    return ob


def build_top(b):
    m = b.m
    sk = m["skin"]
    T = lambda *q: b.add("top", *q)          # noqa: E731
    cowl = K.skin("MI6_Cowl", F, COWL, [3.42, 3.5, 3.6, 3.72, 3.95, 4.2, 4.5, 5.1, 5.7, 6.7, 7.7, 8.2], 24, sk)
    K.boolean(cowl, inner_cut(m))
    fwd = F.dir(math.cos(math.radians(11)), -math.sin(math.radians(11)))
    mouths = [(D(3.315, 4.330, .578), fwd, .355), (D(3.315, 4.330, -.578), fwd, .355)]
    cool = (D(7.735, 5.175, 0), F.dir(.995, .06), .315)
    for c, ax, r in mouths:          # the ducts run on into the cowling
        K.boolean(cowl, K.lathe("c", [(0, -.2), (r - .03, -.2), (r - .03, .535), (0, .535)], c, ax, m["black"], 28))
    T(cowl)
    cap = K.skin("MI6_Cap", F, CAP, [7.92, 8.1, 8.3, 8.6, 9.0, 9.5, 9.85, 10.2, 10.9, 11.4, 11.8, 12.2, 12.6, 12.8, 13.0, 13.15, 13.3, 13.38, 13.44], 24, sk)
    K.boolean(cap, inner_cut(m))
    K.boolean(cap, K.lathe("c", [(0, -.2), (cool[2] - .03, -.2), (cool[2] - .03, .535), (0, .535)], cool[0], cool[1], m["black"], 28))
    well = K.lathe("c", [(0, -1.35), (.34, -1.35), (.34, -.3), (0, -.3)], HUB, MAST, m["black"], 24)
    K.boolean(cap, well)
    # the exhausts' mouths go right through the housing's flank
    pr = []
    be = math.radians(27)
    for sd in (1, -1):
        nr = F.dir(0, math.sin(be), sd * math.cos(be))
        tv = F.dir(0, math.cos(be), -sd * math.sin(be))
        C = D(8.76, 4.800, sd * 1.185)
        cut = ellipse_rings("c", C, AFT, tv, nr, [(.62, .345, -.42, -.10), (.70, .395, .5, 0)], m["black"], 30)
        me, raw = cut.data, cut
        n = 30
        fs = [tuple(p.vertices) for p in me.polygons] + [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
        cut = S.mesh_object("c", [v.co.copy() for v in me.vertices], fs, m["black"], False)
        S.delete([raw])
        S.fix_normals(cut)
        mid = sum((v.co for v in cut.data.vertices), Vector()) / (2 * n)
        if sum((p.center - mid).dot(p.normal) * p.area for p in cut.data.polygons) < 0:
            cut.data.flip_normals()
        K.boolean(cap, cut)
        ring = ellipse_rings("exr", C, AFT, tv, nr, [(.50, .30, -.62, .04), (.62, .36, -.45, .02), (.70, .405, -.28, 0), (.735, .425, -.16, 0), (.745, .435, -.03, 0), (.735, .425, .055, 0), (.705, .398, .085, 0), (.675, .372, .075, 0), (.655, .352, .02, 0)], m["olive"])
        duct = ellipse_rings("exd", C, AFT, tv, nr, [(.675, .372, .075, 0), (.650, .350, .0, 0), (.600, .335, -.18, -.05), (.520, .320, -.38, -.13), (.500, .315, -.41, -.15)], m["exhaust"], cap=True)
        for q in (ring, duct):          # outward faces outside, inward ones in the duct
            p = q.data.polygons[0]
            want = (p.center - C) - nr * (p.center - C).dot(nr)
            if (p.normal.dot(want) > 0) != (q is ring):
                q.data.flip_normals()
        pr += [ring, duct]
        for xx in (-.30, .08):          # the two guide vanes
            v = S.mesh_object("exv", [C + AFT * (xx + dx) + tv * t * .33 + nr * d for dx, d in ((-.10, -.36), (0.0, -.14), (.03, .0)) for t in (-1, 0, 1)], [(0, 1, 4, 3), (1, 2, 5, 4), (3, 4, 7, 6), (4, 5, 8, 7)], m["pipe"], True)
            S.solidify(v, .014)
            S.apply_mods(v)
            S.fix_normals(v)
            pr.append(v)
    T(cap, *pr)
    for c, ax, r in mouths:
        T(*intake("int", c, ax, r, .62, m))
    T(*intake("cool", *cool, .50, m))
    # the wedge between the engine mouths with its grille, the foot under them
    T(shell("ped", [(3.22, -.13, .13, 3.52, 3.96), (3.34, -.34, .34, 3.50, 3.95), (3.55, -.55, .55, 3.50, 3.92), (3.70, -.60, .60, 3.50, 3.90)], m["olive"], .08))
    for k in range(5):
        T(box("pgr", (3.215 + .004 * k, 3.64 + .055 * k, 0), (.02, .022, .20 - .012 * k), m["black"], 0))
    # hand rails along the roof's edges
    for sd in (1, -1):
        for x0, x1, pf, k in ((4.1, 5.6, COWL, .62), (5.85, 7.5, COWL, .62), (9.65, 11.45, CAP, .74)):
            pts = []
            for i in range(5):
                x = x0 + (x1 - x0) * i / 4
                y, s = pf.side(x, 40)[int(40 * k)]
                pts.append((x, y + .055, sd * (s + .03)))
            T(tube("hr", pts, .012, m["olive"], 5))
            for i in (0, 2, 4):
                T(tube("hrp", [(pts[i][0], pts[i][1] - .085, pts[i][2] - sd * .045), pts[i]], .010, m["olive"], 4))
    # blister over the tail drive's fan, clasps that hold the cowlings
    T(rings("blis", [(11.95, 5.80, 0, .10, .02), (12.02, 5.80, 0, .20, .07), (12.2, 5.78, 0, .27, .115), (12.45, 5.70, 0, .27, .115), (12.62, 5.62, 0, .18, .07), (12.70, 5.58, 0, .08, .02)], m["olive"], 18, e=2.0))
    for sd in (1, -1):
        for x in (5.74, 7.77):
            T(tube("clp", [(x, y, sd * (K.half_of(COWL, x, y) + .012)) for y in (3.62, 3.80, 4.0, 4.12)], .030, m["olive"], 6))
        T(shell("scp", [(3.02, sd * 1.10, sd * 1.16, 3.27, 3.33), (3.15, sd * 1.10, sd * 1.24, 3.27, 3.375), (3.66, sd * 1.12, sd * 1.27, 3.28, 3.385)] if sd > 0 else [(3.02, -1.16, -1.10, 3.27, 3.33), (3.15, -1.24, -1.10, 3.27, 3.375), (3.66, -1.27, -1.12, 3.28, 3.385)], m["olive"], .02))
        # the fitting on the shoulder that the front tank strap hangs from
        T(K.foil("bkt", [(D(9.12, 3.70, sd * 1.36), D(10.05, 3.80, sd * 1.36), F.dir(0, 0, 1), .10), (D(9.56, 3.46, sd * 1.50), D(9.76, 3.46, sd * 1.50), F.dir(0, 0, 1), .09)], m["olive"], 4))
    b.add("top", K.lathe("bcn", [(.075, -.03), (.075, .02), (.06, .03), (.058, .10), (.04, .125), (0, .13)], D(18.70, roof(18.7) + .0, 0), F.dir(0, 1), m["red_lamp"], 14, caps=False))


# --- wings, tanks, undercarriage ------------------------------------------------------------------------
def wing_at(t):
    """Leading and trailing edge (x, y) at span share t, root (s 1.2) to tip cap (s 7.2)."""
    return (10.80 + .42 * t, 4.60 + .05 * t), (13.62 - .72 * t, 3.86 + .37 * t)


def build_wings(b):
    m = b.m
    for sd in (1, -1):
        secs = []
        for t, s, th in ((0, 1.05, .150), (.10, 1.75, .150), (.5, 4.2, .150), (1.0, 7.20, .150)):
            (a, c), (e, g) = wing_at(max(t, 0))
            secs.append((D(a, c, sd * s), D(e, g, sd * s), F.dir(.25, 1), th * math.hypot(e - a, g - c)))
        for q, s, th in ((.05, 7.40, .130), (.16, 7.56, .11), (.34, 7.66, .06)):          # the round tip
            (a, c), (e, g) = wing_at(1.0)
            dx, dy = e - a, g - c
            secs.append((D(a + dx * q * .9, c + dy * q * .9, sd * s), D(e - dx * q, g - dy * q, sd * s), F.dir(.25, 1), th * math.hypot(dx, dy)))
        b.add("body", K.foil("MI6_Wing", [(x[0], x[1], x[2], x[3]) for x in secs], m["skin"], 10))
        # the root fairing swells onto the hull
        fr = []
        for s, k, th in ((1.00, 1.10, .60), (1.30, 1.05, .56), (1.62, 1.0, .46)):
            (a, c), (e, g) = wing_at(0)
            mx, my = (a + e) / 2, (c + g) / 2
            fr.append((D(mx + (a - mx) * k, my + (c - my) * k, sd * s), D(mx + (e - mx) * k, my + (g - my) * k, sd * s), F.dir(.25, 1), th))
        fr = K.foil("MI6_WRoot", fr, m["skin"], 10)
        b.add("body", fr)
        b.add("body", K.lathe("nav", [(.055, -.02), (.05, .05), (.03, .09), (0, .10)], D(11.95, 4.47, sd * 7.63), F.dir(-.1, 0, sd), m["red_lamp" if sd < 0 else "green_lamp"], 12, caps=False))


TK = (1.565, 2.10)


def build_tanks(b):
    m = b.m
    y, s = TK
    parts = [rings("MI6_Tank", [(8.67, y, s, .03, .03), (8.72, y, s, .13, .13), (8.85, y, s, .235, .235), (9.05, y, s, .325, .325), (9.30, y, s, .40, .40), (9.60, y, s, .435, .435), (10.0, y, s, .445, .445), (11.75, y, s, .445, .445), (12.15, y, s, .415, .415), (12.50, y, s, .33, .33), (12.75, y, s, .215, .215), (12.88, y, s, .11, .11), (12.93, y, s, .03, .03)], m["skin"], 24, e=2.0)]
    A = parts.append
    for x in (9.62, 11.68):
        A(tube("hoop", [(x, y + .452 * math.sin(a), s + .452 * math.cos(a)) for a in (2 * math.pi * i / 24 for i in range(25))], .020, m["frame"], 5))
        for yy in (y + .30, y - .33):          # stubs to the hull
            A(tube("tst", [(x, yy, s - .28), (x, yy - .02, POD.half(x, yy) - .02)], .030, m["olive"], 7))
        top = (x, 4.02 if x < 10 else 4.06, 1.36 if x < 10 else 1.50)
        A(tube("tbr", [top, (x, 2.02, s + .36), (x, y + .36, s + .28)], .028, m["olive"], 7))
    A(tube("trl", [(9.62, 1.90, s + .40), (11.68, 1.90, s + .40)], .024, m["olive"], 6))
    A(tube("trd", [(9.62, 2.015, s + .10), (10.8, 2.02, s - .30)], .020, m["olive"], 6))
    A(K.lathe("tcap", [(.085, 0), (.08, .02), (.02, .028), (0, .028)], D(9.40, y + .41, s - .02), F.dir(-.1, 1), m["steel_d"], 14, caps=False))
    A(tube("tpipe", [(11.35, 2.0, s - .05), (11.45, 2.13, s - .12), (11.5, 2.15, s - .35), (11.5, 2.12, 1.58)], .030, m["olive"], 7))
    o.mirror_add(b, "body", parts)


NR, MR = .35, .655
NOSE_WH, MAIN_WH = (2.90, GY + NR, .30), (12.84, GY + MR, 3.70)


def build_gear(b):
    m = b.m
    x, y, s = NOSE_WH
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        B(K.wheel("nw", D(x, y, sd * s), NR, .27, m))
    B(tube("nax", [(x, y, -.30), (x, y, .30)], .042, m["steel"], 10))
    B(tube("nol", [(x - .02, y, 0), (x - .13, .62, 0)], .050, m["chrome"], 12), tube("nst", [(x - .115, .50, 0), (x - .20, 1.0, 0)], .078, m["olive"], 14))
    B(K.lathe("ncl", [(.065, -.03), (.098, -.02), (.098, .03), (.065, .04)], D(x - .115, .52, 0), F.dir(-.15, 1), m["steel_d"], 14, caps=False), K.lathe("nkn", [(0, -.09), (.072, -.085), (.076, 0), (.072, .085), (0, .09)], D(x, y, 0), F.dir(0, 0, 1), m["olive"], 14, caps=False))
    B(tube("ntq", [(x - .05, y + .07, .0), (x + .16, .47, 0), (x - .10, .56, 0)], .019, m["steel"], 6), tube("ndr", [(x - .17, .72, 0), (x + .55, .93, 0)], .030, m["olive"], 8))
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    x, y, s = MAIN_WH
    A(K.wheel("mw", D(x, y, s), MR, .50, m))
    hub = (x, y, s - .36)
    A(tube("max", [(x, y, s + .10), hub], .070, m["steel"], 12), K.lathe("mkn", [(0, -.10), (.105, -.09), (.115, 0), (.105, .09), (0, .10)], D(*hub), F.dir(0, 0, 1), m["olive"], 14, caps=False))
    # the two arms of the lower wishbone, from the hull's sill
    for q in ((11.62, 1.02), (13.66, 1.05)):
        h = (q[0], q[1], POD.half(*q))
        A(tube("mar", [(h[0], h[1], h[2] - .06), hub], .055, m["olive"], 10, [.050, .062]), K.lathe("mfk", [(0, -.07), (.10, -.065), (.105, 0), (.10, .065), (0, .07)], D(h[0], h[1], h[2] + .03), F.dir(1, 0), m["olive"], 12, caps=False))
    # long oleo from under the wing down to the axle: outer cylinder, bright piston, lower fork
    top, low = Vector((11.78, 4.02, 1.55)), Vector((hub[0], hub[1] + .06, hub[2] + .02))
    at = lambda t: tuple(top.lerp(low, t))          # noqa: E731
    A(tube("ol1", [at(0), at(.12), at(.13), at(.62)], .07, m["olive"], 12, [.055, .055, .078, .078]), K.lathe("olc", [(.080, -.05), (.10, -.04), (.10, .04), (.080, .05)], D(*at(.62)), D(*low) - D(*top), m["steel_d"], 14, caps=False))
    A(tube("ol2", [at(.62), at(.80)], .055, m["chrome"], 12), tube("ol3", [at(.78), at(.80), at(1)], .08, m["olive"], 12, [.075, .088, .070]))
    A(tube("mhs", [(at(.6)[0], at(.6)[1], at(.6)[2] + .09), (at(.75)[0] + .10, at(.75)[1], at(.75)[2] + .08), (hub[0] + .06, hub[1] + .12, hub[2])], .010, m["black"], 5))
    A(shell("wbx", [(11.42, 1.42, 1.60, 3.90, 4.10), (12.06, 1.42, 1.60, 3.86, 4.06)], m["olive"], .03))
    o.mirror_add(b, "body", parts)


# --- the tail ----------------------------------------------------------------------------------------
def build_tail(b):
    m = b.m
    sk = m["skin"]
    Z = F.dir(0, 0, 1)
    T = lambda *q: b.add("body", *q)          # noqa: E731
    # the pylon: sections square to its sweep, thick at the root
    fin = K.foil("MI6_Fin", [(D(27.55, 3.60), D(30.55, 3.45), Z, .60), (D(27.90, 4.18), D(30.92, 3.98), Z, .58), (D(28.98, 5.10), D(31.60, 5.00), Z, .52), (D(30.10, 6.08), D(32.32, 5.98), Z, .46), (D(31.10, 6.94), D(32.86, 6.80), Z, .41), (D(31.42, 7.16), D(32.92, 7.00), Z, .37), (D(31.62, 7.25), D(32.82, 7.12), Z, .28), (D(31.80, 7.29), D(32.55, 7.22), Z, .08)], sk, 12)
    T(fin)
    # the tail gearbox and its long shaft to starboard, cooling slots at its foot
    T(rings("MI6_TGB", [(31.18, 6.86, .02, .05, .10), (31.28, 6.88, .02, .15, .20), (31.50, 6.92, .02, .225, .285), (31.78, 6.93, .02, .235, .30), (32.05, 6.93, .02, .20, .24), (32.25, 6.93, .02, .12, .14)], sk, 20, e=2.1))
    T(K.lathe("tout", [(.24, .12), (.22, .22), (.155, .42), (.125, .62), (.105, .80), (.105, .92), (.13, .93), (.13, .97), (.08, .98)], D(31.68, 6.90, 0), TAX, m["olive"], 20, caps=False))
    for k in range(6):
        for sd in (1, -1):
            T(box("tgr", (31.22 + .095 * k, 6.93 - .085 * k, sd * (.205 + .004 * k)), (.055, .075, .03), m["black"], .004, -42))
    # tailplane, its pivots
    for sd in (1, -1):
        T(K.foil("MI6_Stab", [(D(25.62, 3.60, sd * .55), D(27.32, 3.55, sd * .55), F.dir(0, 1), .20), (D(25.66, 3.60, sd * .75), D(27.24, 3.55, sd * .75), F.dir(0, 1), .20), (D(25.79, 3.60, sd * 2.15), D(26.82, 3.56, sd * 2.15), F.dir(0, 1), .145), (D(25.90, 3.60, sd * 2.40), D(26.58, 3.57, sd * 2.40), F.dir(0, 1), .10), (D(26.08, 3.595, sd * 2.50), D(26.34, 3.585, sd * 2.50), F.dir(0, 1), .03)], sk, 9))
        T(shell("spv", [(25.90, sd * .60 - .06, sd * .60 + .06, 3.42, 3.76), (26.50, sd * .60 - .06, sd * .60 + .06, 3.42, 3.76)], m["olive"], .05))
        # tail bumper's legs
        T(tube("skd", [(28.86, 2.95, sd * .20), (29.42, 2.53, sd * .02)], .028, m["olive"], 7))
    T(tube("skd2", [(29.48, 3.02, 0), (29.44, 2.56, 0)], .034, m["olive"], 8), shell("skp", [(29.30, -.05, .05, 2.50, 2.545), (29.55, -.06, .06, 2.465, 2.52)], m["steel_d"], .015))
    T(K.lathe("tlt", [(.045, 0), (.04, .035), (.02, .055), (0, .06)], D(32.89, 6.92, 0), F.dir(1, 0), m["lamp"], 12, caps=False))
    for sd in (1, -1):          # fairings where the boom is bolted on
        for x0, x1 in ((21.13, 21.36), (27.18, 27.38)):
            T(shell("bft", [(x0, *sorted((sd * (POD.half(x0, 3.62) - .05), sd * (POD.half(x0, 3.62) + .012))), 3.42 if x0 < 25 else 3.36, 3.90 if x0 < 25 else 3.78), (x1, *sorted((sd * (POD.half(x1, 3.62) - .05), sd * (POD.half(x1, 3.62) + .008))), 3.55 if x0 < 25 else 3.30, 3.78 if x0 < 25 else 3.82)], m["olive"], .02))


# --- small things ------------------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    # the navigator's 12.7 mm gun under the glass
    g = 1.375
    B(K.lathe("gbl", [(0, -.16), (.10, -.15), (.135, -.06), (.135, .05), (.09, .14), (0, .15)], D(.16, g - .02, 0), F.dir(-1, .02), m["olive"], 16, caps=False))
    B(tube("gbr", [(.10, g, 0), (-.18, g + .012, 0), (-.20, g + .013, 0), (-.80, g + .04, 0)], .03, m["steel_d"], 10, [.048, .046, .022, .020]), tube("gmz", [(-.74, g + .037, 0), (-.83, g + .041, 0)], .028, m["steel_d"], 10))
    B(tube("ggs", [(.05, g - .055, 0), (-.30, g - .038, 0)], .015, m["steel_d"], 7))
    # pitot masts either side ahead of the cockpit, yagi homing aerials
    for sd in (1, -1):
        c = on(1.10, 1.78, sd, 0)
        B(tube("yag", [c, (1.24, 1.80, c[2] + sd * .32)], .028, m["olive"], 8, [.045, .025]))
        for x in (1.10, 1.25):
            B(tube("yag2", [(x, 1.42, c[2] + sd * (.28 + .03 * (x > 1.2))), (x, 2.20, c[2] + sd * (.28 + .03 * (x > 1.2)))], .010, m["steel_d"], 5))
        B(tube("yag3", [(1.10, 1.82, c[2] + sd * .28), (1.25, 1.80, c[2] + sd * .31)], .014, m["steel_d"], 5))
        B(tube("ptm", [(.93, 1.16, sd * .22), (.90, .95, sd * .22), (.78, .94, sd * .22)], .013, m["olive"], 6))
        B(tube("step", [(3.45, .92, sd * .75), (3.58, .42, sd * .75)], .016, m["olive"], 6), tube("ant", [(5.22, .85, sd * .5), (5.42, .44, sd * .5)], .014, m["olive"], 6), tube("ant2", [(6.35, .83, sd * .5), (6.45, .47, sd * .5)], .014, m["olive"], 6))
        # landing lamps
        B(K.lathe("ll", [(.11, -.03), (.12, .03), (.10, .04), (.09, .015), (0, .006)], D(2.42, .885, sd * .45), F.dir(-.5, -.85), m["lamp"], 18, caps=False))
        for x, y in ((3.60, 1.45), (5.86, 1.46)):
            B(tube("hh", [on(x - .07, y, sd, -.01), on(x - .07, y, sd, .025), on(x + .07, y, sd, .025), on(x + .07, y, sd, -.01)], .009, m["steel"], 5))
        for q in (HINGE_LO, HINGE_HI):          # the clamshells' hinge fittings
            x, y = q
            B(K.lathe("hgf", [(0, -.17), (.075, -.165), (.085, 0), (.075, .165), (0, .17)], D(x, y, sd * (POD.half(x, y) + .02)), F.dir(HINGE_HI[0] - HINGE_LO[0], HINGE_HI[1] - HINGE_LO[1]), m["olive"], 12, caps=False))
    B(tube("aer", [(1.60, 3.24, 0), (1.23, 3.94, 0)], .020, m["steel_d"], 7, [.022, .012]), tube("aew", [(1.23, 3.93, 0), (3.30, 3.87, 0)], .004, m["black"], 4), tube("aew2", [(1.23, 3.93, 0), (1.14, 2.80, 0)], .004, m["black"], 4))
    # port side: the ammunition boxes' covers, the drain and radio blisters below
    amm = []
    for x, y0, y1 in ((1.66, 1.09, 1.42), (2.35, 1.055, 1.405), (3.06, 1.02, 1.39)):
        h = POD.half(x, y1) + .035
        amm += [D(x, y0, -h + .25), D(x, y0, -h - .01), D(x, y1, -h), D(x, y1, -h + .25)]
    amm = S.mesh_object("ammo", amm, [(k + i, k + (i + 1) % 4, k + 4 + (i + 1) % 4, k + 4 + i) for k in (0, 4) for i in range(4)] + [(0, 1, 2, 3), (8, 9, 10, 11)], m["olive"], False)
    S.fix_normals(amm)
    B(amm, tube("lid", [(x, y, -POD.half(x, y) - .03) for x, y in ((1.60, 1.43), (2.35, 1.415), (3.10, 1.40))], .020, m["olive"], 6))
    for x in (1.84, 2.20, 2.55, 2.90):
        B(box("latch", (x, 1.30, -POD.half(x, 1.40) - .045), (.04, .07, .02), m["steel_d"], .003))
    B(box("split", (2.35, 1.23, -POD.half(2.35, 1.405) - .040), (.012, .33, .006), m["black"]))
    B(shell("rad", [(5.68, -.20, .20, .70, .80), (5.74, -.24, .24, .60, .80), (6.18, -.24, .24, .60, .80), (6.24, -.20, .20, .70, .80)], m["olive"], .05), tube("radl", [(5.80, .60, .15), (5.80, .50, .15), (6.12, .50, .15), (6.12, .60, .15)], .012, m["steel"], 5))
    for x in (4.8, 9.1, 12.2):
        B(tube("drn", [(x, .83 if x < 9 else .75, .35), (x + .03, .60, .35)], .014, m["olive"], 6))
    # sling frame's four fittings under the hold
    for x in (9.62, 11.68):
        for sd in (1, -1):
            B(box("slf", (x, .665, sd * .62), (.22, .08, .12), m["steel_d"], .01))
    B(shell("adf", [(20.05, -.22, .22, 4.55, 4.62), (20.15, -.24, .24, 4.55, 4.635), (20.45, -.12, .12, 4.55, 4.60)], m["olive"], .03))
    B(box("hat", (2.65, 3.515, 0), (.46, .02, .82), m["olive"], .008))
    # auxiliary power unit in the port clamshell: intake and exhaust
    for x, y, r in ((17.50, 1.74, .165), (19.05, 2.02, .135)):
        q = POD.half(x, y)
        d = POD.normal(x, y, -q)
        n = F.dir(d.x, d.y, d.z)
        b.add("clamL", K.lathe("apu", [(r + .03, -.04), (r + .03, .018), (r + .012, .028), (r, .018), (r - .012, -.03), (0, -.03)], D(x, y, -q), n, m["olive"], 20, caps=False), K.lathe("apud", [(r - .005, .012), (r - .014, -.025), (0, -.025)], D(x, y, -q) + n * .004, n, m["black"], 20, caps=False))
    b.add("clamR", *[box("lvr", on(17.86, 2.20 + .05 * k, 1, .006), (.22, .018, .03), m["black"], 0) for k in range(5)])


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN, R_TAIL = 17.50, 3.15


def bar(name, R, r0, r1, t0, t1, z0, z1, mat):
    vs = [R(r, t, z) for z in (z0, z1) for r, t in ((r0, t0), (r1, t0), (r1, t1), (r0, t1))]
    ob = S.mesh_object(name, vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)
    S.fix_normals(ob)
    return ob


def build_rotors(b):
    """Five steel-sparred blades a metre wide on long arms; turns clockwise seen from above."""
    m = b.m
    up = MAST
    e1 = Vector((1, 0, 0))
    e2 = up.cross(e1)
    H = HUB
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    dk, st = m["hub"], m["steel_d"]
    A(K.lathe("shaft", [(.17, -1.30), (.17, -.55), (.145, -.52), (.145, -.34), (.20, -.30), (.20, -.16), (.30, -.13), (.34, -.08), (.34, .08), (.30, .13), (.20, .15), (.20, .20), (.145, .21), (.145, .33), (.13, .345), (0, .345)], H, up, dk, 28, caps=False))
    # swash plate star, the links up to the arms
    A(K.lathe("star", [(.17, -.60), (.30, -.595), (.36, -.55), (.36, -.50), (.28, -.46), (.17, -.455)], H, up, dk, 26))
    for k in range(5):
        a = math.radians(72 * k)
        dr = e1 * math.cos(a) + e2 * math.sin(a)
        dt = e1 * math.sin(a) - e2 * math.cos(a)          # the way it turns: clockwise
        R = lambda r, t=0.0, z=0.0, dr=dr, dt=dt: H + dr * r + dt * t + up * z                    # noqa: E731
        B8 = lambda n, r0, r1, t0, t1, z0, z1, mat, R=R: bar(n, R, r0, r1, t0, t1, z0, z1, mat)          # noqa: E731
        A(B8("lug", .28, .52, -.105, .105, -.075, .075, dk))
        A(K.lathe("fpin", [(0, -.17), (.055, -.165), (.062, -.14), (.062, .14), (.055, .165), (0, .17)], R(.46), dt, st, 12, caps=False))
        for t in (-.12, .12):
            A(B8("fork", .40, .68, t - .024, t + .024, -.065, .065, dk))
        A(S.tube("arm", [R(.60), R(.72), R(.74), R(.86), R(.90)], .09, 14, dk, True, [.105, .105, .085, .085, .11]))
        A(K.lathe("lpin", [(0, -.17), (.075, -.165), (.11, -.14), (.125, -.06), (.125, .06), (.11, .14), (.075, .165), (0, .17)], R(.97), up, dk, 16, caps=False))
        A(S.tube("slv", [R(1.03), R(1.10), R(1.42), R(1.44), R(1.52), R(1.56)], .1, 16, dk, True, [.095, .120, .100, .085, .118, .095]))
        A(S.tube("slv2", [R(1.55), R(1.60), R(2.28)], .075, 14, dk, True, [.078, .070, .070]))
        for r in (1.88, 2.30):
            A(K.lathe("clr", [(.071, -.025), (.095, -.02), (.095, .02), (.071, .025)], R(r), dr, st, 16, caps=False))
        A(S.tube("cuf", [R(2.28), R(2.38), R(2.52), R(2.72), R(2.80)], .1, 14, dk, True, [.082, .115, .118, .125, .085]))
        # pitch horn and link, lag damper beside the arm
        A(S.tube("horn", [R(1.18, .05, -.02), R(1.02, .24, -.05), R(.70, .33, -.09), R(.58, .33, -.10)], .035, 8, dk, True, [.050, .042, .034, .032]))
        A(S.tube("lnk", [R(.58, .33, -.10), R(.56, .25, -.62)], .020, 8, st, True))
        A(S.tube("stl", [R(.30, .10, -.53), R(.56, .25, -.63)], .035, 8, dk, True, [.050, .030]))
        A(S.uv_sphere("lkb", R(.56, .25, -.63), .038, 8, 6, st))
        p0, p1 = R(.42, -.20, .03), R(1.20, -.16, .03)
        ln = (p1 - p0).length
        A(K.lathe("dmp", [(0, 0), (.03, .004), (.032, .05), (.058, .06), (.060, .36), (.050, .38), (.020, .385), (.020, ln - .06), (.032, ln - .055), (.032, ln), (0, ln + .004)], p0, p1 - p0, st, 12, caps=False))
        A(B8("dl", .36, .48, -.24, -.10, .0, .06, dk))
        A(S.tube("hose", [R(.18, -.05, .20), R(.45, -.07, .17), R(.95, -.05, .20), R(1.55, -.03, .13)], .012, 5, m["black"], True))
        tw = lambda r: 6.0 - 6.0 * (r - 2.6) / (R_MAIN - 2.6)          # noqa: E731

        def bs(r, lead, trail, th, tip=0.0):
            z = .006 * (r - 2.6)
            tr = math.radians(tw(r))
            return (R(r, lead * math.cos(tr), z + lead * math.sin(tr)), R(r, -trail * math.cos(tr), z - trail * math.sin(tr)), up, th)
        secs = [bs(2.66, .13, .16, .200), bs(3.0, .20, .36, .195), bs(3.45, .25, .70, .185), bs(3.9, .25, .75, .178)]
        secs += [bs(3.9 + (16.9 - 3.9) * i / 7, .25, .75, .178 - .010 * i) for i in range(1, 8)]
        secs += [bs(17.30, .24, .74, .080), bs(R_MAIN, .18, .66, .020)]
        A(K.foil("MI6_Blade", secs, m["blade"], 7))
    b.add("top", K.lathe("sws", [(.18, -.92), (.27, -.92), (.27, -.68), (.34, -.67), (.34, -.62), (.18, -.61)], H, up, st, 24))
    for k in range(3):
        a = math.radians(120 * k + 30)
        d = e1 * math.cos(a) + e2 * math.sin(a)
        b.add("top", S.tube("srv", [H + d * .30 + up * -1.05, H + d * .30 + up * -.68], .028, 7, st, True))
    # tail rotor: four wide wooden-ribbed blades on a drum hub
    ax = TAX
    f1, f2 = F.dir(0, 1), F.dir(-1, 0)
    A = lambda ob: b.add("tail", ob)             # noqa: E731
    A(K.lathe("thb", [(.10, -.30), (.20, -.22), (.245, -.18), (.245, -.09), (.15, -.07), (.14, .10), (.11, .16), (.08, .18), (0, .185)], THUB, ax, dk, 20, caps=False))
    for k in range(4):
        a = math.radians(90 * k + 27)
        dr = f1 * math.cos(a) + f2 * math.sin(a)
        dt = f1 * -math.sin(a) + f2 * math.cos(a)
        R = lambda r, t=0.0, z=0.0, dr=dr, dt=dt: THUB + dr * r + dt * t + ax * z                    # noqa: E731
        A(S.tube("tsl", [R(.08), R(.24), R(.26), R(.42), R(.50), R(.62)], .06, 12, dk, True, [.080, .080, .10, .10, .075, .055]))
        A(S.tube("thn", [R(.36, .06, -.02), R(.32, .17, -.10)], .026, 7, dk, True))
        A(S.tube("tpl", [R(.32, .17, -.10), R(.20, .10, -.20)], .014, 6, st, True))
        tb = lambda r, l, t, th, d: (R(r, l * math.cos(math.radians(d)), l * math.sin(math.radians(d))), R(r, -t * math.cos(math.radians(d)), -t * math.sin(math.radians(d))), ax, th)          # noqa: E731
        A(K.foil("MI6_TBlade", [tb(.56, .06, .06, .11, 10), tb(.72, .10, .26, .11, 10), tb(1.6, .10, .245, .085, 8), tb(2.70, .095, .215, .055, 5)], m["blade"], 7))
        A(K.foil("MI6_TBlade", [tb(2.70, .095, .215, .055, 5), tb(R_TAIL, .09, .20, .035, 4)], m["tip_r"], 7))

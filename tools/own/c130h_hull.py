"""C-130H Hercules outside, our own model, measured off a C-130J five-view with a scale bar (39.75 px/m; the short J
shares the H's airframe) with the T56 nacelles, four-bladed propellers and drop tanks of the H from photos.

Drawing frame: x aft of the nose tip, y above the flat belly, s starboard, metres. The model's origin is on the
ground under the wing's quarter chord."""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O
from own_lib import rect, shrink

GY = -.70
X0 = 12.60
F = K.Frame(X0, GY, 0.0)
D = F.D
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
_ST = [
    (0.000, 1.490, 1.530, 1.570, .040, 2.0, 2.0),
    (0.020, 1.330, 1.530, 1.740, .190, 2.0, 2.0),
    (0.060, 1.210, 1.530, 1.850, .300, 2.0, 2.0),
    (0.180, 1.050, 1.530, 1.990, .450, 2.0, 2.0),
    (0.350, .920, 1.530, 2.085, .580, 2.0, 2.0),
    (0.540, .825, 1.540, 2.170, .670, 2.0, 2.0),
    (0.900, .690, 1.560, 2.290, .835, 2.0, 2.0),
    (1.100, .620, 1.580, 2.350, .925, 2.0, 2.0),
    (1.220, .580, 1.590, 2.450, .985, 1.95, 2.0),
    (1.480, .500, 1.620, 2.690, 1.110, 1.95, 2.0),
    (1.720, .425, 1.650, 2.910, 1.220, 1.95, 2.0),
    (2.060, .320, 1.690, 3.340, 1.355, 2.0, 2.0),
    (2.310, .255, 1.720, 3.570, 1.445, 2.0, 2.0),
    (2.630, .190, 1.760, 3.740, 1.560, 2.0, 2.05),
    (3.020, .110, 1.800, 3.840, 1.700, 2.0, 2.1),
    (3.390, .055, 1.840, 3.925, 1.815, 2.0, 2.15),
    (3.900, .005, 1.880, 4.015, 1.945, 2.0, 2.25),
    (4.700, .000, 1.920, 4.090, 2.060, 2.0, 2.4),
    (5.300, .000, 1.950, 4.125, 2.110, 2.0, 2.6),
    (6.200, .000, 1.950, 4.140, 2.130, 2.05, 2.8),
    (16.20, .000, 1.950, 4.140, 2.130, 2.05, 2.8),
    (17.10, .090, 1.970, 4.140, 2.130, 2.05, 3.1),
    (17.65, .220, 2.010, 4.140, 2.130, 2.05, 3.4),
    (18.50, .530, 2.100, 4.140, 2.130, 2.1, 3.7),
    (20.30, 1.300, 2.480, 4.140, 2.130, 2.2, 4.0),
    (20.90, 1.555, 2.610, 4.140, 2.125, 2.3, 4.0),
    (22.50, 2.250, 3.000, 4.140, 2.000, 2.6, 3.8),
    (23.40, 2.630, 3.240, 4.145, 1.880, 2.8, 3.6),
    (24.60, 3.140, 3.560, 4.150, 1.620, 2.8, 3.2),
    (25.90, 3.360, 3.740, 4.155, 1.360, 2.7, 2.8),
    (27.55, 3.600, 3.880, 4.160, 1.220, 2.5, 2.5),
    (28.10, 3.710, 3.940, 4.160, 1.050, 2.4, 2.4),
    (28.60, 3.820, 3.990, 4.155, .820, 2.3, 2.3),
    (29.10, 3.900, 4.030, 4.145, .600, 2.2, 2.2),
    (29.50, 3.960, 4.040, 4.120, .360, 2.1, 2.1),
    (29.72, 4.000, 4.040, 4.085, .180, 2.0, 2.0),
    (29.80, 4.030, 4.040, 4.055, .040, 2.0, 2.0),
]
POD = K.Loft(_ST)
BULK = 5.20                                   # the bulkhead between flight deck and hold
DECK = 1.66                                   # the flight deck's floor
FLOOR = .36
CEIL = 3.22
HINGE = (17.65, .345)                         # the ramp's hinge, at the floor's end
R_LOW, R_END = (20.95, 1.575), (20.80, 1.690)
D_END = (24.55, 3.310)
SLOPE = (R_END[1] - HINGE[1]) / (R_END[0] - HINGE[0])
RAMP_DEG = 41.5                               # closed to standing on the ground
RAMP_LEVEL = 23.1                             # closed to level with the floor


def _core():
    out = []
    for r in _ST:
        x, yb, yc, yt, w, nt, nb = r
        if not .9 < x < 24.5:
            continue
        g = .09
        if x < 5.3:
            out.append((x, yb + g, yc, yt - g, w - g, nt, nb))
        elif x < 17.2:
            out.append((x + (.10 if x == 5.3 else 0), max(yb + .12, .20), 1.95, CEIL + .05, 1.93, 3.2, 2.9))
        else:
            out.append((x, yb + .10, yc, max(min(CEIL + .05 + (x - 17.2) * .125, yt - .14), yc + .1), w - (.20 if x < 18 else .15 if x < 19 else .11), 3.0, nb))
    return out


CORE = K.Loft(_core())
o = O.Own(F, POD, "C130", 26)
on, side_cut, front_cut, rings, frame_line, belly, roof = o.on, o.side_cut, o.front_cut, o.rings, o.frame_line, o.belly, o.roof
N = 26

# --- openings ------------------------------------------------------------------------------------
PORT = [(5.92, 1.37), (7.42, 1.53), (8.60, 1.38), (9.85, 2.05), (15.00, 2.17), (15.97, 2.17)]          # round cabin windows
PDOOR = rect((16.66, 17.52), (.40, 2.27))                 # paratroop doors, both sides
PWIN = rect((16.90, 17.28), (1.62, 1.96))
CDOOR = rect((4.26, 5.08), (.42, 1.62))                   # crew door, port
W_MID = [(-.262, 2.790), (.262, 2.790), (.215, 3.150), (-.215, 3.150)]
W_FR = [(.330, 2.780), (.800, 2.705), (.665, 3.095), (.300, 3.150)]
W_LOW = [(1.955, 2.835), (2.115, 2.812), (2.300, 3.110), (2.165, 3.135)], [(2.205, 2.795), (2.490, 2.750), (2.620, 3.085), (2.385, 3.100)], [(2.600, 2.740), (2.955, 2.690), (3.025, 3.070), (2.725, 3.080)]
W_UP = [(2.235, 3.210), (2.375, 3.200), (2.465, 3.430), (2.330, 3.430)], [(2.455, 3.195), (2.690, 3.185), (2.750, 3.415), (2.540, 3.430)], [(2.785, 3.185), (3.020, 3.185), (3.025, 3.405), (2.830, 3.415)]
# the frames between the panes are only a hand wide, as on the five-view and in DCS
W_MID, W_FR = shrink(W_MID, -.016), shrink(W_FR, -.018)
W_LOW, W_UP = tuple(shrink(w, -.022) for w in W_LOW), tuple(shrink(w, -.022) for w in W_UP)
W_QTR = [(1.490, 2.430), (1.655, 2.400), (1.765, 2.610), (1.605, 2.640)]
W_FOOT = rect((1.86, 2.07), (1.74, 2.25)), rect((2.14, 2.36), (1.74, 2.25))

# --- wing ----------------------------------------------------------------------------------------------
SPAN, KINK = 20.20, 5.67
ENG_S, ENG_Y = (5.10, 10.27), (3.50, 3.70)
XP = 8.95                                        # propeller plane
R_PROP = 2.057


def wing_at(s):
    """Leading edge, trailing edge, thickness and mid height at s."""
    t = s / SPAN
    te = 15.95 if s <= KINK else 15.95 - 2.0 * (s - KINK) / (SPAN - KINK)
    th = .90 - .10 * s / KINK if s <= KINK else .80 - .50 * (s - KINK) / (SPAN - KINK)
    return 11.05 + .42 * t, te, th, 3.83 + .60 * t


def pod_xs():
    x = [r[0] for r in _ST]
    return sorted(set(x + [.035, .11, .26, .44, .7, 1.35, 1.6, 1.9, 2.18, 2.46, 2.8, 3.2, 3.65, 4.3, 5.0, 5.7, 7.5, 9, 10.5, 12, 13.5, 15, 16.7, 18.0, 19.0, 19.6, 21.6, 24.0, 25.2, 26.7, 27.9, 28.85, 29.3, 29.62]))


def core_xs():
    return sorted(set([r[0] for r in CORE.st] + [2.18, 2.46, 2.8, 3.2, 3.65, 4.3, 5.0, 5.32] + [6.2 + 10 * i / 12 for i in range(13)] + [18, 19, 19.6, 21.6, 24.0]))


def inner_cut(m, x0=1.0, x1=29.0):
    c = K.skin("c", F, K.Loft(POD.st, .03), [x for x in pod_xs() if x0 < x < x1], N, m["olive"])
    if sum(p.center.dot(p.normal) * p.area for p in c.data.polygons) < 0:
        c.data.flip_normals()
    return c


def pane(b, solid, cut, node, sd, e=.015):
    g = K.copy(solid, "C130_Pane")
    g.data.materials[0] = b.m["glass"]
    K.boolean(g, cut, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    for v in g.data.vertices:
        v.co.x -= sd * e
    b.add(node, g)


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("C130_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    # ramp and cargo door, cut out of the solid tail
    half = 1.56
    far = -1.2
    rp = [HINGE, R_END, R_LOW, (R_LOW[0], far), (HINGE[0], far)]
    dp = [R_END, D_END, (24.75, 3.300), (24.75, far), (R_LOW[0], far), R_LOW]
    ramp, door = K.copy(solid, "C130_RampSkin"), K.copy(solid, "C130_RearDoor")
    K.boolean(outer, K.prism_side("c", F, [HINGE, R_END, D_END, (24.77, 3.303), (24.77, far), (HINGE[0], far)], -half, half, edge))
    for q, poly in ((ramp, rp), (door, dp)):
        K.boolean(q, K.prism_side("c", F, poly, -half + .012, half - .012, m["ramp"]), 'INTERSECT')
    K.boolean(door, K.skin("c", F, K.Loft(POD.st, .07), [x for x in ax if 19.0 < x < 24.7], N, m["ramp"]))
    b.add("ramp", ramp)
    b.add("rdoor", door)
    for sd, nm in ((1, "R"), (-1, "L")):          # paratroop doors
        d = K.copy(outer, "C130_Door" + nm)
        K.boolean(d, side_cut(shrink(PDOOR, .008), sd, edge, .07, 1.0, 2.6), 'INTERSECT')
        K.boolean(d, side_cut(PWIN, sd, rub, .05, 1.0, 2.6))
        pane(b, solid, side_cut(PWIN, sd, rub, .05, 1.0, 2.6), "door_%s_glass" % nm, sd)
        b.add("door_" + nm, d)
        K.boolean(outer, side_cut(PDOOR, sd, edge, .07, 1.0, 2.6))
    d = K.copy(outer, "C130_DoorC")
    K.boolean(d, side_cut(shrink(CDOOR, .008), -1, edge, .06, .8, 2.6), 'INTERSECT')
    b.add("crewdoor", d)
    K.boolean(outer, side_cut(CDOOR, -1, edge, .06, .8, 2.6))
    cuts = []
    for sd in (1, -1):
        for x, y in PORT:
            c = lambda: K.prism_side("c", F, K.disc_poly(x, y, .155, 18), sd * 1.4, sd * 2.6, rub)          # noqa: E731,B023
            K.boolean(outer, c())
            pane(b, solid, c(), "glass", sd)
        for w in W_LOW + W_UP:
            cuts.append((side_cut(w, sd, rub, .035, .35, 2.2), .010))
        for w in W_FOOT:
            cuts.append((side_cut(w, sd, rub, .035, .6, 2.2), .010))
        cuts.append((side_cut(W_QTR, sd, rub, .03, .45, 2.0), .010))
        cuts.append((front_cut(W_FR, sd, rub, .9, 2.25, .035), .010))
    cuts.append((front_cut(W_MID, 1, rub, .9, 2.25, .035), .010))
    for q, i in cuts:
        k = K.copy(q, "keep")
        K.boolean(outer, q)
        g = K.skin("C130_Glass", F, K.Loft(POD.st, i), [x for x in ax if x < 4.0], N, m["glass"])
        g.data.materials.append(rub)
        K.boolean(g, k, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
    b.add("body", outer)
    trim(b)


def trim(b):
    m = b.m
    fr = m["frame"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    loop = lambda p, r: (lambda q: q + q[:1])(K.round_poly(p, r))          # noqa: E731
    nx = lambda s, y: o.nose_x(s, y, 3.2)          # noqa: E731
    for sd in (1, -1):
        for w in W_LOW + W_UP + W_FOOT + (W_QTR,):
            B(frame_line("wf", w, sd, .012, fr, .035))
        B(o.nose_line("nf", loop(W_FR, .035), sd, .013, fr, x1=3.2))
        for x, y in PORT:
            B(tube("pr", [on(x + .168 * math.cos(a), y + .168 * math.sin(a), sd, .002) for a in (2 * math.pi * i / 18 for i in range(19))], .012, m["olive"], 5))
        B(frame_line("pdf", PDOOR, sd, .013, m["olive"], .07))
        b.add("door_" + ("R" if sd > 0 else "L"), frame_line("pdw", PWIN, sd, .010, fr, .05), box("pdh", on(17.38, 1.30, sd, .012), (.05, .16, .03), m["steel_d"], .008))
        # wipers
        y0 = 2.72
        B(tube("wip", [(nx(.42, y0) - .01, y0, sd * .42), (nx(.42, y0) - .05, y0 + .02, sd * .42), (nx(.47, 2.96) - .035, 2.96, sd * .47)], .010, m["black"], 5))
        B(tube("wbl", [(nx(s, y) - .018, y, sd * s) for s, y in ((.44, 2.82), (.47, 2.96), (.50, 3.11))], .009, m["rubber"], 4))
        # pitot heads, the round light and vent under the quarter windows, jump doors' air deflector
        for y in (1.42, 1.10):
            B(tube("pit", [on(2.42, y, sd, 0), on(2.42, y - .02, sd, .10), on(2.30, y - .02, sd, .11), on(2.12, y - .02, sd, .09)], .016, m["steel"], 7))
        B(K.lathe("ltc", [(.075, 0), (.070, .012), (0, .014)], D(*on(1.66, 1.83, sd, -.003)), F.dir(-.45, 0, sd), m["lamp"], 14, caps=False))
        dv = [on(16.40, y, sd, .0) for y in (.45, 1.2, 2.2)]
        for q in dv:
            B(box("dfl", (q[0], q[1], q[2] + sd * .02), (.10, .62, .025), m["olive"], .006))
    B(o.nose_line("nfm", loop(W_MID, .035), 1, .013, fr, x1=3.2))
    B(frame_line("cdf", CDOOR, -1, .013, m["olive"], .06))
    # crew door: steps on its inside, hand cable
    for k in range(3):
        y = .62 + .32 * k
        b.add("crewdoor", box("cst", (4.67, y, -(POD.half(4.67, y) - .17)), (.56, .035, .20), m["ramp"], .005))
    b.add("crewdoor", box("clt", on(4.67, 1.48, -1, .012), (.14, .05, .03), m["steel_d"], .008))
    # the radome's seam and the slot of the anti-collision strip under the windscreen
    B(tube("rds", [(nx(s, 2.36 - .10 * s * s) - .004, 2.36 - .10 * s * s, s) for s in (-.22, -.1, 0, .1, .22)], .012, m["black"], 5))


def build_top(b):
    """Wing, its fairing over the hull, engines, tanks."""
    m = b.m
    sk = m["skin"]
    st = [0, 1.2, 2.4, 4.0, KINK, 8.0, 10.5, 13.0, 15.5, 17.8, 19.6, 20.05, 20.20]
    secs = []
    for s in [-q for q in reversed(st[1:])] + st:
        a = abs(s)
        le, te, th, y = wing_at(a)
        if a > 19.8:          # rounded tip
            k = {20.05: .55, 20.20: .12}[a]
            le, te, th = le + (1 - k) * .30, te - (1 - k) * .45, th * k
        secs.append((D(le, y + .05, s), D(te, y - .05, s), F.dir(0, 1), th))
    wing = K.foil("C130_Wing", secs, sk, 12)
    hx = lambda s: 14.05 if s <= KINK else 14.05 - .52 * (s - KINK) / 14.1          # noqa: E731
    b.hinges = {}
    gap = .012
    for sd, nm in ((1, "R"), (-1, "L")):
        for part, s0, s1 in (("flapi", 2.42, 5.62), ("flapo", 5.72, 13.86), ("ail", 13.98, 19.74)):
            poly = [(hx(s0), s0), (hx(s1), s1), (17, s1), (17, s0)]
            q = K.copy(wing, "C130_WingPart")
            K.boolean(q, K.prism_top("c", F, [(x + (gap if x < 16 else 0), sd * (s + (gap if s == s0 else -gap))) for x, s in poly], 2, 6, m["olive"]), 'INTERSECT')
            b.add("%s_%s" % (part, nm), q)
            K.boolean(wing, K.prism_top("c", F, [(x, sd * s) for x, s in poly], 2, 6, m["olive"]))
            y0, y1 = wing_at(s0)[3] - .04, wing_at(s1)[3] - .04
            b.hinges["%s_%s" % (part, nm)] = ((hx(s0) + .08, y0, sd * s0), (hx(s1) + .08, y1, sd * s1))
    b.add("top", wing)
    # the fairing that carries the wing across the hull's back
    fst = [(9.95, 3.80, 4.13, .85), (10.4, 3.60, 4.20, 1.35), (10.9, 3.40, 4.34, 1.72), (11.5, 3.28, 4.47, 1.92), (12.3, 3.26, 4.52, 1.98), (13.4, 3.26, 4.50, 1.98), (14.6, 3.26, 4.41, 1.96), (15.8, 3.28, 4.29, 1.90), (16.6, 3.36, 4.21, 1.82), (17.2, 3.48, 4.17, 1.62), (17.65, 3.66, 4.13, 1.30)]
    vs, fs = [], []
    n = 28
    for x, y0, y1, w in fst:
        for i in range(n):
            a = 2 * math.pi * i / n
            c, s = math.cos(a), math.sin(a)
            k = (abs(c) ** 3.2 + abs(s) ** 3.2) ** (-1 / 3.2)
            u = k * c
            vs.append(D(x, (y0 + y1) / 2 + (y1 - y0) / 2 * k * s + (.05 * (1 - u * u) if s > 0 else 0), w * u))
    for k in range(len(fst) - 1):
        for i in range(n):
            j = (i + 1) % n
            fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    fs += [tuple(range(n))[::-1], tuple(range((len(fst) - 1) * n, len(fst) * n))]
    fair = S.mesh_object("C130_Fair", vs, fs, sk, True)
    S.fix_normals(fair)
    K.boolean(fair, inner_cut(m))
    fair.data.set_sharp_from_angle(angle=.8)
    b.add("top", fair)
    # wing tips' lights, static wicks
    for sd in (1, -1):
        le, te, th, y = wing_at(19.9)
        b.add("top", K.lathe("nav", [(.055, -.02), (.052, .04), (.030, .075), (0, .082)], D(le + .32, y + .03, sd * 20.12), F.dir(-.5, 0, sd), m["red_lamp" if sd < 0 else "green_lamp"], 12, caps=False))
        for s in (14.6, 15.8, 17.0, 18.2, 19.4):
            te = wing_at(s)[1]
            y = wing_at(s)[3] - .05
            b.add("ail_" + ("R" if sd > 0 else "L"), tube("wick", [(te - .02, y, sd * s), (te + .22, y - .005, sd * s)], .004, m["black"], 4))
        for s in (3.2, 4.9, 6.6, 8.6, 11.0, 13.0):          # flap tracks
            y = wing_at(s)[3] - wing_at(s)[2] * .33
            b.add("top", shell("ftr", [(13.45, sd * s - .03, sd * s + .03, y - .10, y + .05), (13.95, sd * s - .04, sd * s + .04, y - .20, y + .05), (14.30, sd * s - .03, sd * s + .03, y - .16, y - .02)], m["olive"], .015))
    engines(b)
    pods(b)


# x, upper circle radius, lower circle drop, lower circle radius, height off the axis
NAC = [(9.23, .470, .30, .30, 0), (9.30, .490, .50, .36, 0), (9.42, .510, .58, .40, 0), (9.80, .540, .62, .44, 0), (10.4, .560, .62, .46, 0), (11.0, .560, .58, .46, 0), (11.6, .540, .52, .43, -.01), (12.3, .490, .44, .38, -.05), (13.0, .420, .34, .33, -.13), (13.6, .345, .22, .295, -.24), (14.05, .285, .10, .270, -.34), (14.32, .262, .0, .262, -.39)]


def nac_ring(i, cy, cs, n=30):
    x, r1, d, r2, dy = NAC[i]
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        c, s = math.cos(a), math.sin(a)
        if r1 >= -d * s + r2:
            p = (r1 * c, r1 * s)
        else:
            p = (r2 * c, r2 * s - d)
        out.append(D(x, cy + dy + p[1], cs + p[0]))
    return out


def engines(b):
    m = b.m
    parts = []
    A = parts.append
    ax = F.dir(1, 0)
    for cs, cy in zip(ENG_S, ENG_Y):
        vs, fs = [], []
        n = 30
        for i in range(len(NAC)):
            vs += nac_ring(i, cy, cs, n)
        for k in range(len(NAC) - 1):
            for i in range(n):
                j = (i + 1) % n
                fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
        fs += [tuple(range(n))[::-1], tuple(range((len(NAC) - 1) * n, len(NAC) * n))]
        q = S.mesh_object("C130_Nac", vs, fs, m["skin"], True)
        S.fix_normals(q)
        # the air intake under the spinner and the exhaust are bored out
        ic = D(9.0, cy - .60, cs)
        K.boolean(q, K.lathe("c", [(0, 0), (.265, 0), (.265, .85), (.20, 1.25), (0, 1.25)], ic, F.dir(1, .02), m["duct"], 22))
        K.boolean(q, K.lathe("c", [(0, 0), (.232, 0), (.222, .55), (0, .55)], D(14.40, cy - .39, cs), F.dir(-1, .13), m["exhaust"], 22))
        q.data.set_sharp_from_angle(angle=.7)
        A(q)
        # intake lip and the compressor's face deep inside
        A(K.lathe("lip", [(.262, .30), (.262, .02), (.275, -.025), (.300, -.045), (.330, -.030), (.352, .03), (.362, .14)], D(9.30, cy - .60, cs), F.dir(1, .02), m["pipe"], 24, caps=False))
        A(K.lathe("cmp", [(.20, 0), (.07, 0), (.05, -.08), (0, -.10)], D(10.18, cy - .58, cs), ax, m["steel_d"], 18, caps=False))
        for k in range(9):
            a = 2 * math.pi * k / 9
            u = F.dir(0, math.sin(a), math.cos(a))
            c0 = D(10.10, cy - .58, cs)
            A(S.box("igv", c0 + u * .13, (.012, .06, .15), m["steel_d"], rot=(0, math.pi / 2 - a, 0)))
        # the ring behind the spinner, oil cooler scoop and its flap, vents, latches
        A(K.lathe("npl", [(.455, -.02), (.470, .0), (.40, .02), (.0, .02)], D(9.215, cy, cs), ax, m["black"], 26, caps=False))
        A(shell("ocs", [(9.98, cs - .15, cs + .15, cy - 1.17, cy - 1.03), (10.10, cs - .19, cs + .19, cy - 1.19, cy - .95), (10.9, cs - .19, cs + .19, cy - 1.16, cy - .92), (11.6, cs - .10, cs + .10, cy - 1.00, cy - .88)], m["olive"], .06))
        A(shell("oci", [(9.970, cs - .125, cs + .125, cy - 1.150, cy - 1.055), (10.02, cs - .12, cs + .12, cy - 1.145, cy - 1.05)], m["black"], .03))
        A(box("ocf", (11.42, cy - 1.035, cs), (.34, .018, .22), m["olive"], .004, 14))
        for sd in (1, -1):
            A(box("nv", (10.35, cy - .18, cs + sd * .556), (.26, .13, .02), m["black"], .004))
            for k in range(3):
                A(box("nvb", (10.35, cy - .22 + .04 * k, cs + sd * .564), (.26, .012, .02), m["olive"]))
            for x in (9.62, 10.75, 11.35):
                A(box("nl", (x, cy - .02, cs + sd * .553), (.11, .035, .025), m["steel_d"], .004))
        for i, x in ((2, 9.42), (5, 11.0)):
            q = nac_ring(i, cy, cs, 30)
            A(S.tube("nj", [p for p in q] + [q[0]], .007, 4, m["olive"], True))
        A(tube("drn", [(12.15, cy - .86, cs + .10), (12.20, cy - 1.02, cs + .10)], .016, m["olive"], 6))
        A(K.lathe("tp", [(.262, .0), (.272, .03), (.268, .16), (.250, .17), (.236, .14), (.232, -.10)], D(14.30, cy - .39, cs), F.dir(1, -.13), m["exhaust"], 24, caps=False))
        A(K.lathe("tcn", [(.12, .0), (.09, .22), (0, .34)], D(13.95, cy - .345, cs), F.dir(1, -.13), m["exhaust"], 14, caps=False))
    # drop tanks on their pylons between the engines
    ts, ty = 7.62, 2.42
    prof = [(10.30, .02), (10.36, .10), (10.50, .21), (10.75, .33), (11.1, .435), (11.6, .515), (12.3, .55), (14.0, .55), (15.2, .505), (16.2, .405), (17.1, .265), (17.8, .125), (18.2, .04), (18.32, .012)]
    A(rings("C130_Tank", [(x, ty, ts, r, r) for x, r in prof], m["skin"], 24, e=2.0))
    for x in (12.4, 13.9):
        A(K.lathe("tj", [(.553, -.012), (.560, 0), (.553, .012)], D(x, ty, ts), ax, m["olive"], 24, caps=False))
    A(K.foil("C130_TPy", [(D(11.75, ty + .45, ts), D(14.9, ty + .42, ts), F.dir(0, 0, 1), .22), (D(11.5, 3.75, ts), D(14.6, 3.72, ts), F.dir(0, 0, 1), .24)], m["skin"], 7))
    o.mirror_add(b, "top", parts)


# --- the main gear's pods -----------------------------------------------------------------------------
# x, top, bottom, outer half width
_SP = [(8.70, 1.05, .82, 2.02), (8.76, 1.24, .66, 2.13), (8.90, 1.42, .50, 2.24), (9.20, 1.63, .33, 2.38), (9.75, 1.82, .16, 2.50), (10.6, 1.98, .05, 2.58), (11.5, 2.03, .00, 2.62), (14.6, 2.03, .00, 2.62), (15.5, 1.99, .06, 2.56), (16.1, 1.93, .16, 2.44), (16.42, 1.88, .27, 2.30)]


def sp_ring(x):
    y1, y0, s1 = O.lerp_table(_SP)(x)
    h, w = y1 - y0, s1 - 1.20
    sh = [(0, 1.0), (.60, .995), (.76, .975), (.87, .925), (.95, .845), (.99, .74), (1.0, .62), (1.0, .42), (.99, .28), (.955, .17), (.885, .075), (.78, .020), (.62, .0), (0, 0)]
    return [(y0 + h * v, 1.20 + w * u) for u, v in sh]


class SponSkin:
    """The pod as a 'loft' for the paint: girth runs from its bottom to its top."""
    x0, x1 = _SP[0][0], _SP[-1][0]

    def side(self, x, n):
        p = sp_ring(min(max(x, self.x0), self.x1))[::-1]
        k = len(p) - 1
        out = []
        for i in range(n + 1):
            f = i / n * k
            j = min(int(f), k - 1)
            out.append(tuple(p[j][c] + (p[j + 1][c] - p[j][c]) * (f - j) for c in (0, 1)))
        return out

    def half(self, x, y):
        p = sp_ring(min(max(x, self.x0), self.x1))
        for (ya, sa), (yb, sb) in zip(p[1:], p[2:]):
            if yb <= y <= ya:
                return sa + (sb - sa) * (ya - y) / max(ya - yb, 1e-6)
        return 1.3


NR, MR = .49, .71
NOSE_W, MAIN_W = (3.42, GY + NR, .29), [(12.24, GY + MR, 2.24), (13.76, GY + MR, 2.24)]
BAY = (11.44, 14.56, 1.84, 2.56)                       # the main wheels' opening in the pod's floor


def pods(b):
    m = b.m
    parts = []
    st = [8.70, 8.73, 8.76, 8.82, 8.90, 9.03, 9.2, 9.45, 9.75, 10.15, 10.6, 11.05, 11.5, 13.0, 14.6, 15.1, 15.5, 15.85, 16.1, 16.3, 16.42]
    vs, fs = [], []
    for x in st:
        vs += [D(x, y, s) for y, s in sp_ring(x)]
    n = len(sp_ring(12.0))
    for k in range(len(st) - 1):
        for i in range(n):
            j = (i + 1) % n
            fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    fs += [tuple(range(n))[::-1], tuple(range((len(st) - 1) * n, len(st) * n))]
    ob = S.mesh_object("C130_Spon", vs, fs, m["skin"], True)
    S.fix_normals(ob)
    K.boolean(ob, inner_cut(m))
    x0, x1, s0, s1 = BAY
    door = K.copy(ob, "C130_SponDoor")
    K.boolean(ob, box("c", ((x0 + x1) / 2, .60, (s0 + s1) / 2), (x1 - x0, 2.2, s1 - s0), m["black"]))
    K.boolean(door, box("c", ((x0 + x1) / 2, .02, (s0 + s1) / 2), (x1 - x0 - .02, .12, s1 - s0 - .02), m["olive"]), 'INTERSECT')
    ob.data.set_sharp_from_angle(angle=.8)
    parts.append(ob)
    b.nodes.setdefault("gdoor_R", []).append(door)
    b.nodes.setdefault("gdoor_L", []).append(K.mirrored(K.copy(door, "C130_SponDoorL")))
    pr = lambda x, y, e=0.0: (x, y, SponSkin().half(x, y) + e)          # noqa: E731
    # front lamps, the turbine compressor's intake and exhaust, vents
    parts.append(K.lathe("ldl", [(.125, -.05), (.12, .015), (.10, .03), (0, .035)], D(9.02, .80, 2.12), F.dir(-1, -.08, .35), m["lamp"], 16, caps=False))
    for x, y, w, h in ((9.62, 1.24, .36, .24), (15.85, 1.62, .42, .16), (15.25, .95, .30, .16)):
        parts.append(box("pvt", pr(x, y, .004), (w, h, .03), m["black"], .004))
        for k in range(4):
            parts.append(box("pvb", pr(x, y - h * .36 + h * .24 * k, .012), (w, .014, .03), m["olive"]))
    o.mirror_add(b, "body", parts)
    b.add("body", K.lathe("gtx", [(.115, -.12), (.13, .0), (.13, .05), (.112, .055), (.105, -.10), (0, -.10)], D(*pr(10.35, 1.45, .0)[:2], -pr(10.35, 1.45, .0)[2]), F.dir(.25, .1, -1), m["exhaust"], 18, caps=False))


# --- the tail ----------------------------------------------------------------------------------------
RUD_X = 27.50
ELE_X = 26.44


def build_tail(b):
    m = b.m
    sk = m["skin"]
    Z = F.dir(0, 0, 1)
    fin = K.foil("C130_Fin", [(D(22.45, 4.00), D(29.13, 4.00), Z, .74), (D(22.90, 5.30), D(28.89, 5.30), Z, .68), (D(24.10, 7.60), D(28.50, 7.60), Z, .52), (D(25.45, 10.20), D(28.03, 10.20), Z, .33), (D(25.72, 10.72), D(27.92, 10.72), Z, .28), (D(25.98, 11.02), D(27.78, 11.02), Z, .20), (D(26.30, 11.17), D(27.55, 11.17), Z, .06)], sk, 12)
    rud = K.copy(fin, "C130_FinRud")
    cut = [(RUD_X, 4.24), (30, 4.24), (30, 10.90), (RUD_X, 10.90)]
    K.boolean(fin, K.prism_side("c", F, cut, -1, 1, m["olive"]))
    K.boolean(rud, K.prism_side("c", F, [(RUD_X + .012, 4.25), (30, 4.25), (30, 10.89), (RUD_X + .012, 10.89)], -1, 1, m["olive"]), 'INTERSECT')
    b.add("rudder", rud)
    b.add("tail_", fin)
    # the dorsal fillet
    dor = K.foil("C130_FinDor", [(D(17.70, 4.00), D(26.0, 4.00), Z, .66), (D(20.2, 4.62), D(26.0, 4.62), Z, .46), (D(22.45, 5.10), D(26.0, 5.10), Z, .40), (D(22.95, 5.36), D(26.0, 5.36), Z, .36)], sk, 10)
    K.boolean(dor, inner_cut(m))
    b.add("tail_", dor)
    y = 3.98
    secs = []
    for s in (-8.05, -7.95, -7.6, -5.0, -2.4, 0, 2.4, 5.0, 7.6, 7.95, 8.05):
        a = abs(s)
        le, te, th = 23.60 + 1.55 * a / 8, 28.15 - 1.05 * a / 8, .62 - .36 * a / 8
        if a > 7.7:
            k = .55 if a < 8 else .12
            le, te, th = le + .25 * (1 - k), te - .35 * (1 - k), th * k
        secs.append((D(le, y, s), D(te, y, s), F.dir(0, 1), th))
    stab = K.foil("C130_Stab", secs, sk, 12)
    for sd, nm in ((1, "R"), (-1, "L")):
        e = K.copy(stab, "C130_StabEl")
        K.boolean(e, K.prism_top("c", F, [(ELE_X + .012, sd * 1.36), (ELE_X + .012, sd * 7.70), (30, sd * 7.70), (30, sd * 1.36)], 3, 5, m["olive"]), 'INTERSECT')
        b.add("elev", e)
        K.boolean(stab, K.prism_top("c", F, [(ELE_X, sd * 1.34), (ELE_X, sd * 7.72), (30, sd * 7.72), (30, sd * 1.34)], 3, 5, m["olive"]))
        for s in (3.0, 4.6, 6.2, 7.4):
            te = 28.15 - 1.05 * s / 8
            b.add("elev", tube("wick", [(te - .02, y, sd * s), (te + .20, y, sd * s)], .004, m["black"], 4))
        # the fairing in the corner between tailplane and hull
        g = rings("C130_Fil", [(23.25, 3.90, sd * 1.60, .02, .02), (23.6, 3.93, sd * 1.60, .14, .15), (24.2, 3.96, sd * 1.52, .26, .27), (25.3, 3.97, sd * 1.36, .28, .29), (26.2, 3.98, sd * 1.22, .20, .20), (26.42, 3.98, sd * 1.18, .16, .15)], sk, 16, e=2.0)
        b.add("tail_", g)
    b.add("tail_", stab)
    b.add("tail_", K.lathe("tlt", [(.05, 0), (.045, .04), (.025, .06), (0, .066)], D(29.79, 4.04, 0), F.dir(1, 0), m["lamp"], 12, caps=False))
    b.add("tail_", K.lathe("bcn", [(.085, -.04), (.085, .02), (.07, .03), (.066, .11), (.04, .14), (0, .15)], D(26.9, 11.16, 0), F.dir(0, 1), m["red_lamp"], 16, caps=False))
    # long wire aerials from the fin to the hull's back
    for sd in (1, -1):
        b.add("tail_", tube("wire", [(25.2, 9.6, sd * .10), (17, 7.0, sd * .62), (8.6, 4.30, sd * 1.05)], .006, m["black"], 4), tube("wmst", [(8.6, roof(8.6, 1.05) - .02, sd * 1.05), (8.6, 4.32, sd * 1.05)], .018, m["black"], 6))


# --- undercarriage ---------------------------------------------------------------------------------------
def build_gear(b):
    """Wheels, legs and doors hang in nodes of their own: they go up in flight."""
    m = b.m
    x, y, s = NOSE_W
    A = lambda *q: b.add("ngear", *q)          # noqa: E731
    for sd in (1, -1):
        A(K.wheel("nw", D(x, y, sd * s), NR, .33, m))
    A(tube("nax", [(x, y, -s), (x, y, s)], .05, m["steel"], 10), tube("nol", [(x, y, 0), (x + .03, .22, 0)], .058, m["chrome"], 12), tube("nst", [(x + .025, .14, 0), (x + .06, .78, 0)], .092, m["white"], 14))
    A(K.lathe("ncl", [(.07, -.04), (.115, -.03), (.115, .03), (.07, .04)], D(x + .025, .16, 0), F.dir(.05, 1), m["steel_d"], 14, caps=False), K.lathe("nkn", [(0, -.10), (.08, -.09), (.085, 0), (.08, .09), (0, .10)], D(x, y, 0), F.dir(0, 0, 1), m["white"], 14, caps=False))
    A(tube("ntq", [(x + .09, y + .06, 0), (x + .28, .06, 0), (x + .11, .28, 0)], .022, m["steel"], 6), tube("ndr", [(x + .05, .60, 0), (x + 1.0, .72, 0)], .04, m["white"], 8))
    A(box("tll", (x - .10, .26, .0), (.05, .10, .24), m["lamp"], .01))
    for sd, nm in ((1, "R"), (-1, "L")):
        for i, (mx, my, ms) in enumerate(MAIN_W):
            q = K.wheel("mw", D(mx, my, sd * ms), MR, .50, m)
            b.add("mgear", q)
            b.add("mgear", tube("mol", [(mx, my, sd * (ms - .275)), (mx, my + .40, sd * (ms - .275))], .045, m["chrome"], 12), tube("mst", [(mx, my + .28, sd * (ms - .275)), (mx, my + .60, sd * (ms - .275))], .055, m["white"], 12), tube("max", [(mx, my, sd * (ms - .30)), (mx, my, sd * (ms + .20))], .06, m["steel"], 10))
        b.add("mgear", tube("mtq", [(12.24, .34, sd * 1.965), (13.76, .34, sd * 1.965)], .04, m["white"], 8))


def nose_well(b):
    """The nose wheel's bay cut in the chin, its two doors."""
    m = b.m
    x0, x1, w = 2.50, 4.12, .47
    hull = next(q for q in b.nodes["body"] if q.name.startswith("C130_Hull"))
    for sd, nm in ((1, "R"), (-1, "L")):
        d = K.copy(b.solid, "C130_NDoor")
        K.boolean(d, K.prism_top("c", F, [(x0 + .01, sd * .004), (x1 - .01, sd * .004), (x1 - .01, sd * (w - .01)), (x0 + .01, sd * (w - .01))], -.4, .42, m["olive"]), 'INTERSECT')
        K.boolean(d, K.skin("c", F, K.Loft(POD.st, .035), [x for x in pod_xs() if 1.5 < x < 6], N, m["olive"]))
        b.add("ndoor_" + nm, d)
    K.boolean(hull, K.prism_top("c", F, [(x0, -w), (x1, -w), (x1, w), (x0, w)], -.4, .60, m["black"]))
    bx = []
    for sd in (1, -1):
        lo = [(x0 + (x1 - x0) * i / 6, belly(x0 + (x1 - x0) * i / 6, w) + .025) for i in range(7)]
        bx.append(S.mesh_object("nws", [D(x, y, sd * w) for x, y in lo] + [D(x1, 1.05, sd * w), D(x0, 1.05, sd * w)], [tuple(range(9))], m["black"], False))
    bx.append(S.mesh_object("nwt", [D(x0, 1.05, -w), D(x1, 1.05, -w), D(x1, 1.05, w), D(x0, 1.05, w)], [(0, 1, 2, 3)], m["black"], False))
    for x in (x0, x1):
        bx.append(S.mesh_object("nwe", [D(x, belly(x, q * w / 3) + .025, q * w / 3) for q in range(-3, 4)] + [D(x, 1.05, w), D(x, 1.05, -w)], [tuple(range(9))], m["black"], False))
    c = D((x0 + x1) / 2, .5, 0)
    for q in bx:
        for p in q.data.polygons:
            if (c - p.center).dot(p.normal) < 0:
                p.flip()
    b.add("body", *bx)


# --- small things ------------------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for x, h in ((6.6, .36), (7.95, .30), (10.0, .20)):          # blade aerials
        y = roof(x) - .02
        B(K.foil("aer", [(D(x, y), D(x + .26, y), F.dir(0, 0, 1), .035), (D(x + .16, y + h), D(x + .30, y + h), F.dir(0, 0, 1), .018)], m["olive"], 4))
    B(K.lathe("satc", [(.30, -.03), (.30, .02), (.24, .07), (.12, .10), (0, .105)], D(7.25, roof(7.25), 0), F.dir(0, 1), m["olive"], 22, caps=False))
    B(K.lathe("bcb", [(.085, -.03), (.085, .02), (.07, .03), (.066, .10), (.04, .13), (0, .14)], D(9.3, .0, 0), F.dir(0, -1), m["red_lamp"], 16, caps=False))
    B(K.foil("aerb", [(D(10.2, .02), D(10.5, .02), F.dir(0, 0, 1), .04), (D(10.35, -.25), D(10.52, -.25), F.dir(0, 0, 1), .02)], m["olive"], 4))
    # the sextant dome and the escape hatches on the back
    B(K.lathe("sext", [(.20, -.05), (.20, .015), (.17, .025), (.165, .04), (.12, .09), (0, .11)], D(4.35, roof(4.35) - .01, 0), F.dir(-.05, 1), m["olive"], 20, caps=False))
    for x, s in ((5.05, .55), (19.2, -.62)):
        B(tube("hat", [(x + .32 * math.cos(a), roof(x + .32 * math.cos(a), s + .32 * math.sin(a)) + .004, s + .32 * math.sin(a)) for a in (2 * math.pi * i / 24 for i in range(25))], .010, m["black"], 4))
    B(tube("hnd", [on(4.16, 1.30, -1, 0), on(4.16, 1.30, -1, .05), on(4.16, .85, -1, .05), on(4.16, .85, -1, 0)], .012, m["olive"], 6))


# --- propellers --------------------------------------------------------------------------------------------
PROPS = [(sd * s, y) for sd in (-1, 1) for s, y in zip(ENG_S[::-1] if sd < 0 else ENG_S, ENG_Y[::-1] if sd < 0 else ENG_Y)]          # engines 1 to 4, port to starboard


def build_props(b):
    m = b.m
    ax = F.dir(1, 0)
    for i, (s, y) in enumerate(PROPS):
        n = "prop%d" % (i + 1)
        c = D(XP, y, s)
        # spinner: a blunt cone with the flat disc at its tip, the hub barrel behind it
        b.add(n, K.lathe("spn", [(0, -.655), (.085, -.655), (.095, -.645), (.105, -.60), (.185, -.44), (.285, -.24), (.365, -.06), (.415, .09), (.430, .20), (.425, .255), (.30, .262), (0, .262)], c, ax, m["hub"], 24, caps=False))
        for k in range(4):
            a = math.pi / 4 + math.pi / 2 * k
            u, t = F.dir(0, math.sin(a), math.cos(a)), F.dir(0, -math.cos(a), math.sin(a))          # t: the way it turns, clockwise from behind
            secs, tip, cuff = [], [], []
            for r, ch, th, tw in ((.28, .30, .20, 62), (.45, .40, .150, 56), (.72, .46, .095, 48), (1.00, .49, .062, 41), (1.40, .505, .042, 33), (1.75, .490, .030, 27), (1.93, .475, .024, 24.5), (2.02, .455, .020, 23.5), (2.057, .39, .010, 23)):
                w = math.radians(tw)
                d = ax * -math.sin(w) + t * math.cos(w)          # leading edge forward and into the turn
                nn = ax * math.cos(w) + t * math.sin(w)
                p = c + u * r
                sec = (p + d * ch * .42, p - d * ch * .58, nn, th)
                if r <= .72:
                    cuff.append(sec)
                if .72 <= r <= 1.93:
                    secs.append(sec)
                if r >= 1.93:
                    tip.append(sec)
            b.add("blades%d" % (i + 1), K.foil("cuf", cuff, m["cuff"], 6), K.foil("bld", secs, m["blade"], 6), K.foil("btp", tip, m["tip_y"], 6))

"""CH-53G outside, our own model, measured off a CH/HH-53 three-view (40 px/m) with the details from photos of the
German Army's 84+11: bare engine intakes, no refuelling probe, no drop tanks, plain fuel sponsons.

Drawing frame: x aft of the nose tip, y above the flat belly, s starboard, metres. The model's origin is on the
ground under the main rotor; the fuselage stands level on its wheels."""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O
from own_lib import rect, shrink

GY = -.525
F = K.Frame(6.43, GY, 0.0)
D = F.D
HUB = D(6.43, 4.45)
MAST = F.dir(-math.sin(math.radians(4)), math.cos(math.radians(4)))
THUB = D(19.875, 4.70, -.80)
TAX = Vector((-1, 0, 0))                       # the tail rotor stands to port
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([
    (-.010, .900, .950, 1.000, .060, 2.0, 2.0),
    (0.000, .800, .950, 1.120, .260, 2.1, 2.1),
    (0.025, .735, .950, 1.215, .440, 2.3, 2.3),
    (0.050, .675, .950, 1.300, .550, 2.4, 2.4),
    (0.100, .570, .960, 1.420, .690, 2.5, 2.5),
    (0.175, .410, .970, 1.560, .840, 2.6, 2.7),
    (0.325, .240, 1.000, 1.735, .985, 2.7, 3.0),
    (0.450, .160, 1.020, 1.815, 1.060, 2.8, 3.2),
    (0.575, .105, 1.050, 1.870, 1.120, 2.9, 3.4),
    (0.700, .070, 1.070, 2.045, 1.170, 3.0, 3.7),
    (0.900, .040, 1.120, 2.330, 1.235, 3.2, 4.0),
    (1.075, .015, 1.160, 2.530, 1.280, 3.5, 4.3),
    (1.370, .000, 1.200, 2.675, 1.330, 4.0, 4.7),
    (1.600, .000, 1.220, 2.700, 1.350, 4.3, 5.0),
    (1.950, .000, 1.250, 2.700, 1.3625, 4.5, 5.0),
    (11.22, .000, 1.250, 2.700, 1.3625, 4.5, 5.0),
    (11.58, .045, 1.270, 2.700, 1.3625, 4.5, 4.9),
    (12.07, .150, 1.310, 2.700, 1.3620, 4.5, 4.7),
    (12.57, .320, 1.370, 2.700, 1.3550, 4.4, 4.4),
    (13.07, .575, 1.470, 2.700, 1.3350, 4.3, 4.1),
    (13.47, .830, 1.570, 2.700, 1.2950, 4.2, 3.8),
    (13.75, .960, 1.640, 2.700, 1.2550, 4.1, 3.7),
    (14.05, 1.060, 1.710, 2.700, 1.2050, 4.0, 3.6),
    (14.57, 1.270, 1.820, 2.700, 1.1100, 3.9, 3.5),
    (15.10, 1.590, 1.960, 2.700, .990, 3.8, 3.4),
    (15.57, 1.880, 2.120, 2.700, .880, 3.7, 3.3),
    (15.75, 1.990, 2.200, 2.700, .835, 3.6, 3.2),
    (16.15, 2.045, 2.280, 2.700, .730, 3.4, 3.2),
    (16.67, 2.050, 2.320, 2.700, .580, 3.2, 3.2),
    (17.20, 2.050, 2.340, 2.700, .420, 3.0, 3.0),
    (17.60, 2.050, 2.340, 2.680, .310, 2.8, 2.8),
    (18.00, 2.050, 2.320, 2.570, .240, 2.6, 2.6),
    (18.35, 2.070, 2.270, 2.430, .180, 2.4, 2.4),
    (18.52, 2.120, 2.230, 2.330, .100, 2.2, 2.2),
    (18.56, 2.190, 2.220, 2.250, .030, 2.0, 2.0),
])
BULK = 2.02                                   # where cockpit turns into cabin
FLOOR = .360
CORE = K.Loft([
    (0.120, .640, .960, 1.360, .580, 2.5, 2.5), (0.200, .440, .970, 1.520, .790, 2.6, 2.7), (0.325, .310, 1.000, 1.680, .925, 2.7, 3.0), (0.575, .200, 1.050, 1.810, 1.065, 2.9, 3.4), (0.700, .180, 1.070, 1.980, 1.115, 3.0, 3.7),
    (0.900, .170, 1.120, 2.265, 1.180, 3.2, 4.0), (1.075, .170, 1.160, 2.465, 1.225, 3.5, 4.3), (1.370, .170, 1.200, 2.605, 1.275, 4.0, 4.7), (1.600, .170, 1.220, 2.625, 1.290, 4.3, 5.0), (1.950, .170, 1.250, 2.600, 1.290, 4.5, 5.0),
    (2.050, .280, 1.250, 2.500, 1.200, 5.0, 6.5), (2.400, .300, 1.250, 2.440, 1.175, 5.5, 7.0), (11.22, .300, 1.250, 2.440, 1.175, 5.5, 7.0), (12.07, .330, 1.320, 2.440, 1.170, 5.2, 6.0), (13.07, .690, 1.500, 2.440, 1.150, 5.0, 4.6),
    (13.75, 1.070, 1.660, 2.440, 1.090, 4.6, 3.9), (14.57, 1.380, 1.840, 2.430, .960, 4.2, 3.6), (15.10, 1.690, 1.980, 2.420, .850, 4.0, 3.4), (15.45, 1.880, 2.090, 2.400, .770, 3.8, 3.2),
])
o = O.Own(F, POD, "CH53", 24)
on, panel_on, side_cut, front_cut, rings, frame_line, belly, roof = o.on, o.panel_on, o.side_cut, o.front_cut, o.rings, o.frame_line, o.belly, o.roof

# --- openings ------------------------------------------------------------------------------------
HATCH = rect((2.74, 3.38), (1.19, 2.04))                # port: the crew chief's window
DOORX, DOORY = (2.72, 3.40), (.375, 2.06)              # starboard crew door, split at the sill
SPLIT = 1.17
HWIN = rect((2.87, 3.25), (1.33, 1.93))
CABW = (5.85, 8.375, 10.43)                            # the narrow cabin windows
CWIN = [rect((x - .20, x + .20), (1.37, 1.97)) for x in CABW]
WSIDE = [(1.235, 2.330), (1.735, 2.330), (1.835, 1.530), (.985, 1.560)]          # the crew's sliding windows
W_MID = [(-.345, 1.790), (.345, 1.790), (.345, 2.325), (-.345, 2.325)]
W_SCR = [(.425, 1.785), (1.115, 1.740), (1.010, 2.330), (.425, 2.330)]
W_ROOF = [(.720, 2.420), (1.120, 2.420), (.990, 2.660), (.720, 2.660)]
CH_UP = [(.810, 1.690), (1.215, 1.655), (1.110, 1.075), (.655, 1.075)]
CH_LO = [(.625, 1.000), (1.080, 1.000), (.905, .480), (.700, .325), (.600, .330)]
HINGE = (11.22, .335)
R_END, R_LOW = (13.48, 1.170), (13.66, .880)
D_END = (15.66, 2.110)
SLOPE = (R_END[1] - HINGE[1]) / (R_END[0] - HINGE[0])
RAMP_DEG = 34.0
ROPE = (14.83, 1.895)
N = 24
QUILT = .575


def pod_xs():
    return [-.01, 0, .012, .025, .05, .075, .1, .14, .175, .22, .27, .325, .385, .45, .51, .575, .63, .70, .77, .83, .9, .96, 1.02, 1.075, 1.15, 1.25, 1.37, 1.48, 1.6, 1.75, 1.95, 2.3, 2.7, 3.4, 4.5, 6.0, 7.5, 9.0, 10.3, 11.22, 11.4, 11.58, 11.8, 12.07, 12.3, 12.57, 12.8, 13.07, 13.27, 13.47, 13.6, 13.75, 13.9, 14.05, 14.3, 14.57, 14.8, 15.1, 15.35, 15.57, 15.75, 15.95, 16.15, 16.4, 16.67, 16.95, 17.2, 17.4, 17.6, 17.8, 18.0, 18.2, 18.35, 18.45, 18.52, 18.56]


def core_xs():
    return [.12, .2, .325, .45, .575, .7, .8, .9, 1.0, 1.075, 1.2, 1.37, 1.6, 1.8, 1.95, BULK, 2.05, 2.4] + [2.4 + (11.22 - 2.4) * i / 15 for i in range(1, 16)] + [11.6, 12.07, 12.5, 13.07, 13.4, 13.75, 14.15, 14.57, 14.85, 15.1, 15.3, 15.45]


def disc(x, y, r, n=20):
    return K.disc_poly(x, y, r, n)


def inner_cut(m):
    """The hull a little drawn in: whatever stands on the skin is trimmed by it."""
    c = K.skin("c", F, K.Loft(POD.st, .03), [x for x in pod_xs() if .5 < x < 18.4], N, m["olive"])
    if sum(p.center.dot(p.normal) * p.area for p in c.data.polygons) < 0:
        c.data.flip_normals()
    return c


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("CH53_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    # the ramp and the upper door, cut out of the solid tail
    rp = [HINGE, R_END, R_LOW, (13.9, -1.0), (HINGE[0], -1.0)]
    dp = [R_END, D_END, (15.95, 2.110), (15.95, -1.0), (13.9, -1.0), R_LOW]
    ramp, door = K.copy(solid, "CH53_RampSkin"), K.copy(solid, "CH53_RearDoor")
    K.boolean(outer, K.prism_side("c", F, [HINGE, (13.3, HINGE[1] + SLOPE * (13.3 - HINGE[0])), (13.3, -1.1), (HINGE[0], -1.1)], -2, 2, edge))
    K.boolean(outer, K.prism_side("c", F, [(13.2, HINGE[1] + SLOPE * (13.2 - HINGE[0])), R_END, D_END, (15.95, 2.112), (15.95, -1.1), (13.2, -1.1)], -2, 2, edge))
    K.boolean(ramp, K.prism_side("c", F, rp, -2, 2, m["ramp"]), 'INTERSECT')
    K.boolean(door, K.prism_side("c", F, dp, -2, 2, m["ramp"]), 'INTERSECT')
    K.boolean(door, K.skin("c", F, K.Loft(POD.st, .05), [x for x in ax if 13.0 < x < 15.7], N, m["ramp"]))
    for q in (ramp, door):          # a hair of clearance beside the hull's edges
        for v in q.data.vertices:
            v.co.x *= .995
    b.add("ramp", ramp)
    b.add("rdoor", door)
    # doors either side: starboard the upper half slides up inside, the lower one hangs out as steps
    for sd, poly, node in ((1, rect(DOORX, (SPLIT, DOORY[1])), "door_R"), (1, rect(DOORX, (DOORY[0], SPLIT)), "step_R"), (-1, HATCH, "door_L")):
        d = K.copy(outer, "CH53_Door" + node[4:] + node[:1])
        r = 0 if node == "step_R" else .06
        K.boolean(d, side_cut(shrink(poly, .006), sd, edge, 0, .9), 'INTERSECT')
        if node != "step_R":
            K.boolean(d, side_cut(HWIN, sd, rub, .07, .9))
            pane(b, solid, side_cut(HWIN, sd, rub, .07, .9), node + "_glass", sd)
        b.add(node, d)
    K.boolean(outer, side_cut(rect(DOORX, DOORY), 1, edge, 0, .9))
    K.boolean(outer, side_cut(HATCH, -1, edge, 0, .9))
    cuts = []
    for sd in (1, -1):
        for w in CWIN:
            K.boolean(outer, side_cut(w, sd, edge, .13, .9))
            pane(b, solid, side_cut(w, sd, rub, .13, .9), "glass", sd)
        cuts.append(side_cut(WSIDE, sd, rub, .07, .8))
        cuts.append(front_cut(W_SCR, sd, rub, .45, 1.45, .05))
        cuts.append(front_cut(W_ROOF, sd, rub, 1.10, 1.52, .04))
        cuts.append(front_cut(CH_UP, sd, rub, -.1, 1.02, .05))
        cuts.append(front_cut(CH_LO, sd, rub, -.1, .75, .05))
    cuts.append(front_cut(W_MID, 1, rub, .4, 1.3, .04))
    for q in cuts:
        k = K.copy(q, "keep")
        K.boolean(outer, q)
        g = K.skin("CH53_Glass", F, K.Loft(POD.st, .010), [x for x in ax if x < 2.6], N, m["glass"])
        g.data.materials.append(rub)
        K.boolean(g, k, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
    b.add("body", outer)
    trim(b)


def pane(b, solid, cut, node, sd):
    g = K.copy(solid, "CH53_Pane")
    g.data.materials[0] = b.m["glass"]
    K.boolean(g, cut, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    for v in g.data.vertices:             # 15 mm in
        v.co.x -= sd * .015
    b.add(node, g)


def trim(b):
    """Window rings, windscreen frames, wipers, door hardware."""
    m = b.m
    fr = m["frame"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    loop = lambda p, r: (lambda q: q + q[:1])(K.round_poly(p, r))          # noqa: E731
    nx = lambda s, y: o.nose_x(s, y)          # noqa: E731
    for sd in (1, -1):
        for w in CWIN:
            B(frame_line("wr", w, sd, .013, fr, .13))
        B(frame_line("wf", WSIDE, sd, .016, fr, .07))
        B(tube("wpost", [on(1.47, 2.325, sd, -.010), on(1.47, 1.545, sd, -.010)], .012, fr, 5))
        for p, r, w in ((W_SCR, .05, .013), (CH_UP, .05, .012), (CH_LO, .05, .012)):
            B(o.nose_line("nf", loop(p, r), sd, w, fr))
        # wipers: pivot under the glass, arm, blade
        piv = (nx(.62, 1.715) - .025, 1.715, sd * .62)
        B(K.lathe("wpv", [(.034, -.05), (.034, .02), (.020, .035), (0, .035)], D(*piv), F.dir(-.6, .8), m["black"], 10, caps=False))
        B(tube("wip", [(piv[0] - .02, 1.725, piv[2]), (nx(.70, 1.92) - .040, 1.92, sd * .70), (nx(.74, 2.02) - .030, 2.02, sd * .74)], .009, m["black"], 5))
        B(tube("wbl", [(nx(s, y) - .016, y, sd * s) for s, y in ((.66, 1.83), (.74, 2.02), (.82, 2.22))], .008, m["rubber"], 4))
        # hand holds beside the cockpit, step
        B(tube("hnd", [on(2.02, 1.55, sd, 0), on(2.02, 1.55, sd, .045), on(2.02, 1.85, sd, .045), on(2.02, 1.85, sd, 0)], .010, m["olive"], 6))
        B(box("vent", (nx(.50, 1.48) + .005, 1.48, sd * .50), (.012, .10, .13), m["black"], .002, -38))
        for k in range(4):
            B(box("ventb", (nx(.50, 1.445 + .024 * k) - .002, 1.445 + .024 * k, sd * .50), (.014, .008, .13), m["olive"], 0, -38))
    B(o.nose_line("wmf", loop(W_MID, .04), 1, .013, fr))
    B(tube("wbc", [(nx(.36, 1.72) - .02, 1.72, .36), (nx(.20, 1.90) - .025, 1.90, .20), (nx(.08, 2.12) - .02, 2.12, .08)], .008, m["black"], 5))
    b.add("door_R", frame_line("hf", HWIN, 1, .011, fr, .07))
    b.add("door_L", frame_line("hf", HWIN, -1, .011, fr, .07))
    for k in range(3):          # treads on the steps' inside
        y = .52 + .24 * k
        b.add("step_R", box("trd", (3.06, y, 1.19), (.50, .025, .10), m["ramp"], .004))
    b.add("step_R", box("lt", on(3.06, 1.02, 1, .012), (.13, .05, .03), m["steel_d"], .008))
    B(frame_line("hff", HATCH, -1, .011, m["olive"], .03), frame_line("dff", rect(DOORX, DOORY), 1, .011, m["olive"], .03))


# --- the doghouse, engines, sponsons ---------------------------------------------------------------
_TD = K.pchip([1.92, 1.95, 2.0, 2.08, 2.2, 2.575, 3.07, 3.825, 4.575, 5.3, 6.0, 6.575, 7.575, 8.3, 8.8, 9.3, 9.8, 10.07, 10.2, 10.27, 10.33],
              [2.70, 2.82, 2.90, 2.96, 3.02, 3.135, 3.29, 3.50, 3.66, 3.775, 3.86, 3.925, 3.975, 3.985, 3.95, 3.825, 3.61, 3.425, 3.24, 3.08, 2.90])
PLAN_D = [(1.92, 0), (1.93, .13), (1.97, .235), (2.05, .335), (2.16, .42), (2.32, .495), (2.52, .55), (2.8, .5875), (3.4, .60), (4.2, .60), (5.0, .60), (5.8, .60), (6.6, .60), (7.4, .60), (8.2, .60), (8.8, .598), (9.15, .585), (9.45, .545), (9.72, .47), (9.95, .365), (10.12, .245), (10.23, .15), (10.30, .08), (10.33, 0)]


def o_w(plan, x):
    for (a, w0), (c, w1) in zip(plan, plan[1:]):
        if a <= x <= c:
            return w0 + (w1 - w0) * (x - a) / max(c - a, 1e-6)
    return 0.0


def d_half(x, y):
    """Half width of the doghouse at (x, y): its sides lean in."""
    t = min(max((y - 2.62) / max(_TD(x) - 2.62, .05), 0), 1)
    return o_w(PLAN_D, x) * (1 - .10 * t)


def build_top(b):
    m = b.m
    sk = m["skin"]
    T = lambda *q: b.add("top", *q)          # noqa: E731
    dog = o.pylon("CH53_Dog", PLAN_D, lambda x: roof(min(x, 15), .55) - .06, _TD, sk, lambda t, x: 1 - .10 * t + .10 * max(1 - t / .10, 0) ** 2, rows=(0, .04, .09, .2, .35, .5, .65, .8, .92), r=.16, crown=.03)
    K.boolean(dog, inner_cut(m))
    well = K.lathe("c", [(0, -.80), (.42, -.80), (.42, .5), (0, .5)], HUB, MAST, m["black"], 28)
    K.boolean(dog, well)
    T(dog)
    # the drive shaft's cover along the spine, with its joints
    T(shell("CH53_Spine", [(10.05, -.115, .115, 2.62, 2.955), (12.0, -.115, .115, 2.62, 2.92), (14.0, -.112, .112, 2.62, 2.86), (15.6, -.105, .105, 2.60, 2.80), (16.5, -.06, .06, 2.60, 2.745), (17.2, -.02, .02, 2.60, 2.712)], sk, .06))
    for x in (10.6, 11.17, 11.8, 12.4, 13.0, 13.6, 14.3, 15.0):
        yt = 2.955 - (x - 10.05) * .0245
        T(tube("tj", [(x, 2.70, -.118), (x, yt - .03, -.117), (x, yt + .003, -.08), (x, yt + .003, .08), (x, yt - .03, .117), (x, 2.70, .118)], .008, m["olive"], 4))
    # cooler grille over the crest, the round ram intakes in its front
    vs, fs = [], []
    gx = [4.70 + 1.02 * i / 6 for i in range(7)]
    gs = [-1, -.98, -.90, -.55, 0, .55, .90, .98, 1]
    for x in gx:
        for u in gs:
            y = _TD(x) + .012 if abs(u) < .92 else _TD(x) - (.08 if abs(u) < .99 else .55)
            w = (d_half(x, _TD(x)) + .008) if abs(u) < .99 else d_half(x, _TD(x) - .55) + .012
            vs.append(D(x, y + (.028 * (1 - abs(u)) if abs(u) < .92 else 0), u * w if abs(u) < .92 else math.copysign(w, u)))
    n = len(gs)
    for i in range(len(gx) - 1):
        for j in range(n - 1):
            fs.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1))
    g = S.mesh_object("grille", vs, fs, m["mesh"], False)
    if g.data.polygons[len(fs) // 2].normal.z < 0:
        g.data.flip_normals()
    T(g)
    for x in gx:
        T(tube("grr", [(x, _TD(x) - .55, -d_half(x, _TD(x) - .55) - .014), (x, _TD(x) - .08, -d_half(x, _TD(x)) - .010), (x, _TD(x) + .020, -.50), (x, _TD(x) + .042, 0), (x, _TD(x) + .020, .50), (x, _TD(x) - .08, d_half(x, _TD(x)) + .010), (x, _TD(x) - .55, d_half(x, _TD(x) - .55) + .014)], .012, m["olive"], 4))
    for sd in (1, -1):
        for y in (3.18, 3.36, 3.54):
            T(tube("grl", [(x, y, sd * (d_half(x, y) + .012)) for x in (4.70, 5.2, 5.72)], .010, m["olive"], 4))
    # the ram air hole to starboard in the front, the little scoop to port
    for s, r in ((.30, .105),):
        x = 2.10
        T(K.lathe("ram", [(r + .025, -.02), (r + .022, .025), (r + .004, .035), (r - .006, .02), (r - .02, -.18), (0, -.18)], D(x + .035, 2.86, s), F.dir(-.82, .26, .50), m["olive"], 20, caps=False))
        T(K.lathe("ramd", [(r - .022, -.06), (0, -.06)], D(x + .035, 2.86, s), F.dir(-.82, .26, .50), m["black"], 20, caps=False))
    T(tube("scoop", [(2.30, 3.00, -.33), (2.27, 3.09, -.35), (2.17, 3.115, -.36)], .034, m["olive"], 8))
    for sd in (1, -1):          # vents and handles down the after flanks
        for x, y in ((8.32, 3.40), (8.32, 2.90)):
            T(box("vnt", (x, y, sd * (d_half(x, y) + .003)), (.30, .15, .022), m["black"], .004))
            for k in range(3):
                T(box("vnb", (x, y - .045 + .045 * k, sd * (d_half(x, y) + .010)), (.30, .012, .022), m["olive"], 0))
        for x, y in ((7.2, 3.0), (7.2, 3.35), (9.1, 3.1), (3.4, 2.95)):
            T(box("ph", (x, y, sd * (d_half(x, y) + .006)), (.11, .03, .016), m["steel_d"], .004))
        for k in range(3):       # kick-in steps up to the platform
            y = 2.86 + .28 * k
            T(box("stp", (9.35 - .02 * k, y, sd * (d_half(9.35, y) + .002)), (.16, .07, .016), m["black"], .004))
    T(K.lathe("bcn", [(.075, -.03), (.075, .02), (.06, .03), (.058, .10), (.04, .125), (0, .13)], D(9.05, _TD(9.05) + .01, 0), F.dir(0, 1), m["red_lamp"], 16, caps=False))
    engines(b)
    sponsons(b)


ENG = [(3.86, 2.690, 1.560, .400, .400), (3.875, 2.690, 1.560, .425, .425), (3.93, 2.685, 1.560, .442, .444), (4.15, 2.670, 1.560, .460, .470), (4.55, 2.640, 1.560, .465, .505), (5.0, 2.630, 1.560, .460, .510), (5.45, 2.655, 1.570, .445, .485), (5.85, 2.710, 1.595, .415, .430), (6.18, 2.775, 1.640, .365, .360), (6.40, 2.815, 1.690, .320, .310), (6.52, 2.825, 1.720, .300, .292)]


def engines(b):
    """The T64s: the nose gearbox's bullet standing out of an open round intake, a fat cowling, the tailpipe
    turned outboard, the drive shaft's fairing over to the doghouse."""
    m = b.m
    parts = []
    A = parts.append
    ax = F.dir(1, 0)
    A(rings("CH53_Nac", ENG, m["skin"], 28, e=2.05, caps=(False, False)))
    x, cy, cs, r, _ = ENG[0]
    c = lambda d=0.0: D(x + d, cy, cs)          # noqa: E731
    # the lip rolls into a dark duct that ends at the compressor's face
    A(K.lathe("lip", [(.400, .0), (.388, -.012), (.372, .0), (.360, .06), (.345, .30), (.335, .62), (.10, .62)], c(), ax, m["duct"], 28, caps=False))
    for k in range(14):
        a = 2 * math.pi * k / 14
        u, t = F.dir(0, math.sin(a), math.cos(a)), F.dir(0, math.cos(a), -math.sin(a))
        A(K.foil("igv", [(c(.52) + u * q - t * .03, c(.60) + u * q + t * .03, ax.cross(u), .10) for q in (.12, .335)], m["steel_d"], 2))
    # the bullet: rounded cone, belly band, its foot running back into the engine
    A(K.lathe("bul", [(0, -.52), (.055, -.512), (.115, -.485), (.165, -.435), (.205, -.36), (.232, -.26), (.243, -.14), (.243, -.10)], c(), ax, m["olive"], 24, caps=False))
    A(K.lathe("bulb", [(.243, -.10), (.252, -.095), (.252, -.045), (.243, -.04), (.236, .10), (.20, .35), (.17, .60)], c(), ax, m["olive"], 24, caps=False))
    for k in range(3):
        a = math.radians((90, 210, 330)[k])
        u = F.dir(0, math.sin(a), math.cos(a))
        A(K.foil("ist", [(c(.05) + u * q, c(.30) + u * q, ax.cross(u), .16) for q in (.18, .365)], m["olive"], 4))
    # the shaft housing: from the bullet's side across to the doghouse, a finned cooler box standing on it
    A(tube("shf", [(3.62, 2.74, 1.44), (3.72, 2.80, 1.16), (3.84, 2.88, .82), (3.92, 2.94, .50)], .15, m["olive"], 16, [.165, .150, .155, .185]))
    A(shell("clr", [(3.52, .78, 1.10, 2.98, 3.27), (3.60, .76, 1.12, 2.95, 3.30), (3.95, .72, 1.08, 2.94, 3.30), (4.12, .66, .96, 2.94, 3.24)], m["olive"], .04))
    A(box("clrg", (3.518, 3.125, .94), (.014, .22, .25), m["black"], .003))
    for k in range(6):
        A(box("clrb", (3.512, 3.035 + .036 * k, .94), (.014, .008, .25), m["olive"]))
    # the cowling's joints, latches, cooling slots, drain
    lt = O.lerp_table(ENG)
    for xx in (4.42, 5.30, 6.02):
        cy1, cs1, rs1, ry1 = lt(xx)
        q = []
        for i in range(25):
            a = 2 * math.pi * i / 24
            q.append((xx, cy1 + (ry1 + .002) * math.sin(a), cs1 + (rs1 + .002) * math.cos(a)))
        A(tube("nj", q, .007, m["olive"], 4))
    for xx, a in ((4.7, 40), (5.1, 40), (5.6, 35), (4.7, -20), (5.2, -20)):
        cy1, cs1, rs1, ry1 = lt(xx)
        A(box("nl", (xx, cy1 + ry1 * math.sin(math.radians(a)), cs1 + rs1 * math.cos(math.radians(a))), (.10, .035, .020), m["steel_d"], .004))
    A(tube("drn", [(4.9, 2.14, 1.60), (4.93, 2.02, 1.62)], .014, m["olive"], 6))
    # tailpipe, open, turned outboard
    d = F.dir(math.cos(math.radians(24)), .05, math.sin(math.radians(24)))
    p = D(6.50, 2.826, 1.722)
    A(K.lathe("pipe", [(.296, -.03), (.305, .0), (.300, .02), (.292, .025), (.288, .12), (.296, .125), (.296, .15), (.288, .155), (.286, .22), (.276, .225), (.270, .20), (.262, -.30), (0, -.30)], p, d, m["pipe"], 28, caps=False))
    A(K.lathe("econ", [(.13, -.30), (.12, -.05), (.07, .06), (0, .09)], p, d, m["exhaust"], 16, caps=False))
    for k in range(4):
        a = math.radians(45 + 90 * k)
        e1 = Vector((0, 0, 1))
        e2 = d.cross(e1).normalized()
        u = e1 * math.sin(a) + e2 * math.cos(a)
        A(K.foil("est", [(p + d * -.20 + u * q, p + d * -.05 + u * q, d.cross(u), .12) for q in (.10, .268)], m["exhaust"], 3))
    # the cradle that carries the cowling down onto the hull's shoulder
    cr = rings("cradle", [(3.98, 2.42, 1.16, .05, .06), (4.08, 2.38, 1.17, .16, .20), (4.3, 2.34, 1.17, .22, .28), (4.8, 2.32, 1.18, .235, .31), (5.5, 2.36, 1.18, .23, .29), (5.95, 2.44, 1.18, .19, .24), (6.25, 2.52, 1.17, .11, .15), (6.38, 2.56, 1.16, .03, .04)], m["olive"], 20, e=2.4)
    K.boolean(cr, inner_cut(m))
    A(cr)
    o.mirror_add(b, "top", parts)


# x, top, bottom, outer half width
_SP = [(4.52, .840, .660, 1.500), (4.545, .920, .560, 1.700), (4.60, 1.000, .450, 1.870), (4.70, 1.080, .355, 2.030), (4.85, 1.150, .280, 2.160), (5.05, 1.205, .220, 2.255), (5.35, 1.250, .170, 2.325), (5.8, 1.275, .150, 2.355), (6.6, 1.275, .155, 2.360), (7.6, 1.262, .200, 2.350), (8.5, 1.215, .320, 2.300), (9.1, 1.150, .430, 2.190), (9.6, 1.070, .545, 2.020), (10.0, .985, .640, 1.800), (10.25, .915, .710, 1.600), (10.38, .860, .765, 1.420)]


def sp_ring(x):
    y1, y0, s1 = O.lerp_table(_SP)(x)
    h, w = y1 - y0, s1 - 1.20
    sh = [(0, 1.0), (.30, .995), (.55, .980), (.74, .935), (.88, .845), (.965, .715), (1.0, .55), (.995, .40), (.955, .265), (.87, .150), (.74, .070), (.56, .020), (.32, .003), (0, 0)]
    return [(y0 + h * v, 1.20 + w * u) for u, v in sh]


class SponSkin:
    """The sponson as a 'loft' for the paint: girth runs from its bottom to its top."""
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


def sponsons(b):
    """Fuel sponsons along both sides, the main wheels under their after halves."""
    m = b.m
    parts = []
    st = [4.52, 4.545, 4.57, 4.60, 4.65, 4.70, 4.77, 4.85, 4.95, 5.05, 5.2, 5.35, 5.55, 5.8, 6.6, 7.2, 7.6, 8.1, 8.5, 8.8, 9.1, 9.35, 9.6, 9.8, 10.0, 10.13, 10.25, 10.32, 10.38]
    vs, fs = [], []
    for x in st:
        vs += [D(x, y, s) for y, s in sp_ring(x)]
    n = len(sp_ring(6.0))
    for k in range(len(st) - 1):
        for i in range(n):
            j = (i + 1) % n
            fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    fs += [tuple(range(n))[::-1], tuple(range((len(st) - 1) * n, len(st) * n))]
    ob = S.mesh_object("CH53_Spon", vs, fs, m["skin"], True)
    S.fix_normals(ob)
    K.boolean(ob, inner_cut(m))
    ob.data.set_sharp_from_angle(angle=.8)
    parts.append(ob)
    pr = lambda x, y, e=0.0: (x, y, SponSkin().half(x, y) + e)          # noqa: E731
    for x in (5.6, 8.0):
        parts.append(K.lathe("fcap", [(.085, 0), (.082, .014), (.03, .020), (0, .020)], D(x, sp_ring(x)[3][0], sp_ring(x)[3][1]), F.dir(0, .85, .4), m["olive"], 16, caps=False))
    for x in (5.4, 7.4):
        parts.append(tube("tdr", [pr(x - .04, .30, -.01), pr(x - .035, .29, .035), pr(x + .035, .29, .035), pr(x + .04, .30, -.01)], .009, m["steel"], 5))
    parts.append(K.lathe("tll", [(.045, -.02), (.045, .03), (.03, .06), (0, .07)], D(10.36, .81, 1.40), F.dir(1, 0), m["lamp"], 12, caps=False))
    # the wheel well's dark mouth in the sponson's belly
    parts.append(shell("well", [(8.42, 1.72, 2.02, .325, .36), (8.80, 1.70, 2.12, .385, .42), (9.28, 1.72, 2.02, .478, .51)], m["black"], .02))
    o.mirror_add(b, "body", parts)
    for sd in (1, -1):
        b.add("body", K.lathe("navc", [(.045, 0), (.042, .035), (.024, .058), (0, .063)], D(4.98, .74, sd * (SponSkin().half(4.98, .74) - .006)), F.dir(-.45, 0, sd), m["red_lamp" if sd < 0 else "green_lamp"], 12, caps=False))


# --- the tail ----------------------------------------------------------------------------------------
def fin_xy(t):
    """Leading and trailing edge of the pylon at height share t from the boom's back to its head."""
    return 17.40 + 1.47 * t, 18.70 + 1.24 * t, 2.60 + 2.02 * t


def build_tail(b):
    m = b.m
    sk = m["skin"]
    Z = F.dir(0, 0, 1)
    T = lambda *q: b.add("tail_", *q)          # noqa: E731
    secs = []
    for t, th in ((-.16, .46), (0, .50), (.12, .48), (.35, .44), (.65, .41), (.90, .40), (1.0, .38)):
        a, c, y = fin_xy(t)
        if t < 0:
            a, c = 17.42, 18.50
        secs.append((D(a, y), D(c, y), Z, th / (c - a) * (c - a)))
    T(K.foil("CH53_Fin", secs, sk, 10))
    # the head: gearbox fairing with the tail rotor's shaft to port
    T(rings("CH53_Head", [(18.72, 4.76, .0, .03, .05), (18.80, 4.76, .0, .13, .17), (19.0, 4.75, .0, .20, .26), (19.35, 4.73, .0, .235, .30), (19.75, 4.71, .0, .24, .315), (20.02, 4.71, .0, .22, .29), (20.20, 4.72, .0, .15, .20), (20.28, 4.73, .0, .05, .07)], sk, 22, e=2.2))
    T(K.lathe("tout", [(.27, .14), (.24, .26), (.17, .40), (.135, .50), (.13, .62), (.10, .64)], D(19.875, 4.70, 0), TAX, m["olive"], 20, caps=False))
    for k in range(5):
        T(box("tgr", (19.60 + .05 * k, 4.88, -.232), (.022, .16, .02), m["black"]))
    # the stabiliser, gull-wing up to starboard, braced by its strut
    T(K.foil("CH53_Stab", [(D(18.83, 4.93, .10), D(20.20, 4.90, .10), F.dir(0, 1, -.1), .235), (D(18.95, 5.08, 1.45), D(20.10, 5.05, 1.45), F.dir(0, 1, -.1), .20), (D(19.08, 5.24, 2.90), D(19.98, 5.21, 2.90), F.dir(0, 1, -.1), .155), (D(19.14, 5.25, 2.985), D(19.93, 5.22, 2.985), F.dir(0, 1, -.1), .07)], sk, 9))
    T(tube("sstr", [(19.55, 4.50, .20), (19.55, 5.00, 1.12)], .035, m["olive"], 8))
    for s in (.9, 1.5, 2.1, 2.7):
        T(tube("wick", [(20.15 - .075 * (s - .1), 4.90 + .108 * (s - .1), s), (20.40 - .075 * (s - .1), 4.895 + .108 * (s - .1), s)], .004, m["black"], 4))
    T(K.lathe("tlt", [(.045, 0), (.04, .035), (.02, .055), (0, .06)], D(20.27, 4.73, 0), F.dir(1, 0), m["lamp"], 12, caps=False))
    T(K.lathe("bc2", [(.065, -.03), (.065, .02), (.055, .03), (.05, .10), (.03, .125), (0, .13)], D(19.55, 5.02, 0), F.dir(0, 1), m["red_lamp"], 14, caps=False))
    # intermediate gearbox: the grilles either side of the pylon's foot, steps up its after edge
    for sd in (1, -1):
        for k in range(8):
            t = -.02 + .032 * k
            a, c, y = fin_xy(max(t, 0))
            T(box("igb", (c - .29 + .03 * 0, 2.42 + .062 * k, sd * (.158 - .004 * k)), (.32, .030, .06), m["black"], .002, 0))
        for t in (.22, .40, .58, .76):
            a, c, y = fin_xy(t)
            xm = a + .55
            T(tube("tstp", [(xm - .08, y, sd * .19), (xm - .08, y, sd * .27), (xm + .08, y, sd * .27), (xm + .08, y, sd * .19)], .011, m["steel"], 5))
        # hand rail on the boom, tail skid's struts
        b.add("body", tube("rail", [on(15.85, 2.33, sd, -.01), on(15.87, 2.33, sd, .05), on(16.32, 2.33, sd, .055), on(16.34, 2.33, sd, -.01)], .012, m["steel"], 6))
        b.add("body", tube("skd", [(17.12, 2.07, sd * .26), (18.62, 1.04, sd * .03)], .030, m["olive"], 8))
    b.add("body", K.lathe("skj", [(.055, -.03), (.055, .03)], D(17.12, 2.06, 0), F.dir(0, 1), m["olive"], 10), tube("skd2", [(18.42, 2.13, 0), (18.52, 1.70, 0), (18.66, 1.06, 0)], .034, m["olive"], 8, [.045, .036, .028]))
    b.add("body", shell("skp", [(18.52, -.07, .07, 1.00, 1.05), (18.70, -.09, .09, .975, 1.03), (18.84, -.07, .07, 1.02, 1.06)], m["steel_d"], .02))


# --- undercarriage ---------------------------------------------------------------------------------------
NR, MR = .305, .345
NOSE_W, MAIN_W = (.545, GY + NR, 0.0), (8.875, GY + MR, 1.985)


def build_gear(b):
    m = b.m
    x, y, s = NOSE_W
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        B(K.wheel("nw", D(x, y, sd * .245), NR, .20, m))
    B(tube("nax", [(x, y, -.25), (x, y, .25)], .036, m["steel"], 10))
    B(tube("nol", [(x + .02, y, 0), (x + .06, .02, 0)], .046, m["chrome"], 12), tube("nst", [(x + .055, -.03, 0), (x + .10, .30, 0)], .072, m["olive"], 14))
    B(K.lathe("ncl", [(.060, -.03), (.088, -.02), (.088, .02), (.060, .03)], D(x + .055, -.02, 0), F.dir(.1, 1), m["steel_d"], 14, caps=False), K.lathe("nkn", [(0, -.08), (.066, -.075), (.070, 0), (.066, .075), (0, .08)], D(x, y, 0), F.dir(0, 0, 1), m["olive"], 14, caps=False))
    B(tube("ntq", [(x + .07, y + .05, 0), (x + .22, -.12, 0), (x + .10, .02, 0)], .018, m["steel"], 6))
    B(shell("nwel", [(.36, -.21, .21, .14, .22), (.62, -.22, .22, .075, .14), (1.55, -.22, .22, -.008, .05)], m["black"], .02))
    for sd in (1, -1):          # the well's two doors standing open
        B(shell("nwd", [(.72, sd * .23, sd * .25, -.17, .07), (1.50, sd * .23, sd * .25, -.19, .01)], m["olive"], .008))
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    x, y, s = MAIN_W
    for t in (-.205, .205):
        A(K.wheel("mw", D(x, y, s + t), MR, .215, m))
    A(tube("max", [(x, y, s - .22), (x, y, s + .22)], .042, m["steel"], 10))
    A(tube("mol", [(x - .005, y + .02, s), (x - .05, .20, s)], .054, m["chrome"], 12), tube("mst", [(x - .04, .13, s), (x - .09, .52, s)], .085, m["olive"], 14))
    A(K.lathe("mcl", [(.070, -.03), (.102, -.02), (.102, .02), (.070, .03)], D(x - .045, .14, s), F.dir(-.12, 1), m["steel_d"], 14, caps=False), K.lathe("mkn", [(0, -.08), (.078, -.075), (.083, 0), (.078, .075), (0, .08)], D(x, y, s), F.dir(0, 0, 1), m["olive"], 14, caps=False))
    A(tube("mtq", [(x + .07, y + .06, s), (x + .24, .04, s), (x + .05, .17, s)], .021, m["steel"], 6))
    A(tube("mdr", [(x - .03, .10, s - .02), (x - .42, .33, s - .05)], .030, m["olive"], 8))
    A(tube("mhs", [(x + .03, y + .05, s + .06), (x + .09, .05, s + .10), (x - .02, .40, s + .08)], .008, m["black"], 5))
    o.mirror_add(b, "body", parts)


# --- small things ------------------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        # pitot masts behind the cockpit roof, FM homing rods, lamps under the nose
        B(tube("pit", [(2.24, 2.50, sd * 1.14), (2.26, 2.78, sd * 1.22), (2.20, 2.835, sd * 1.23), (1.86, 2.84, sd * 1.23)], .018, m["olive"], 8, [.030, .024, .020, .013]))
        B(K.lathe("ll", [(.095, -.03), (.105, .02), (.088, .030), (.080, .010), (0, .004)], D(o.nose_x(sd * .42, .43) - .025, .43, sd * .42), F.dir(-.85, -.5), m["lamp"], 18, caps=False))
        B(tube("fmh", [(.33, 1.02 + .72, sd * .34), (.20, 1.76, sd * .34), (.17, 1.76, sd * .10)], .009, m["black"], 5))
        for x, ln in ((2.45, .22),):
            B(K.foil("stpf", [(D(x - .10, .01, sd * .95), D(x + .10, .01, sd * .95), Z0, .10), (D(x - .02, -ln, sd * .98), D(x + .14, -ln, sd * .98), Z0, .10)], m["olive"], 4))
            B(box("stpt", (x + .02, -ln, sd * .98), (.30, .025, .13), m["steel_d"], .006))
        for x, y in ((11.75, 2.45), (3.9, 2.35)):          # formation lamps
            B(box("fml", on(x, y, sd, .004), (.22, .05, .02), m["radome"], .004))
        for x in (3.6, 6.9, 10.6):
            B(tube("tdn", [on(x - .04, .16, sd, -.01), on(x - .03, .15, sd, .035), on(x + .03, .15, sd, .035), on(x + .04, .16, sd, -.01)], .009, m["steel"], 5))
        # the long rain gutter over the cabin windows
        B(tube("gut", [on(x, 2.10, sd, .004) for x in (3.6, 6, 8, 10, 12.4)], .010, m["olive"], 4))
    # the number board on its bracket under the nose
    for sd in (1, -1):
        B(tube("nbk", [(.36, .26, sd * .13), (.13, .30, sd * .13), (.02, .36, sd * .13)], .016, m["steel_d"], 6), tube("nbk2", [(.30, .27, sd * .13), (.03, .50, sd * .13)], .012, m["steel_d"], 6))
    B(box("CHboard", (-.005, .42, 0), (.016, .25, .44), m["olive"], .004))
    # doppler fairing, cargo hook on its beam, belly beacon, aerials
    B(shell("dop", [(3.18, -.20, .20, -.02, .04), (3.28, -.27, .27, -.17, .04), (3.45, -.29, .29, -.245, .04), (3.75, -.29, .29, -.245, .04), (3.9, -.26, .26, -.17, .04), (3.98, -.20, .20, -.02, .04)], m["radome"], .09))
    B(shell("hkw", [(6.10, -.24, .24, -.018, .03), (6.86, -.24, .24, -.018, .03)], m["steel_d"], .01), tube("hks", [(6.48, 0, 0), (6.48, -.10, 0)], .042, m["steel"], 8), box("hkb", (6.48, -.17, 0), (.24, .16, .10), m["olive"], .02))
    B(tube("hkc", [(6.41, -.23, 0), (6.39, -.33, 0), (6.50, -.38, 0), (6.59, -.31, 0), (6.565, -.22, 0)], .026, m["steel"], 8))
    B(K.lathe("bbc", [(.085, 0), (.08, .04), (.055, .09), (0, .10)], D(4.85, 0, .0), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    for x, y0, y1, w in ((13.15, 2.70, 3.08, .30), (12.1, 2.74, 2.98, .20)):
        B(K.foil("vhf", [(D(x, y0, -.30), D(x + w, y0, -.30), Z0, .08), (D(x + w * .5, y1, -.30), D(x + w * 1.05, y1, -.30), Z0, .08)], m["olive"], 5))
    B(K.foil("uhf", [(D(2.38, .01, .3), D(2.56, .01, .3), Z0, .08), (D(2.38, -.23, .3), D(2.54, -.23, .3), Z0, .08)], m["olive"], 4))
    B(shell("adf", [(11.0, .30, .62, 2.66, 2.70), (11.15, .28, .66, 2.66, 2.75), (11.6, .28, .66, 2.66, 2.75), (11.75, .30, .62, 2.66, 2.70)], m["radome"], .03))
    # HF wire from the hull's port side to the tail pylon
    B(tube("hf", [on(5.6, 2.30, -1, .16), on(9.5, 2.34, -1, .20), on(13.3, 2.40, -1, .16), (17.55, 2.80, -.14)], .006, m["black"], 4))
    for x in (5.6, 9.5, 13.3):
        B(tube("hfs", [on(x, 2.25, -1, -.01), on(x, 2.30 if x < 9 else 2.34 if x < 13 else 2.40, -1, .165 if x != 9.5 else .205)], .010, m["olive"], 5))
    # the crew's roof escape handles, drain masts, strip lamps, hoist fitting over the crew door
    B(shell("hst", [(2.78, 1.24, 1.40, 2.14, 2.24), (3.34, 1.24, 1.40, 2.14, 2.24)], m["olive"], .03))
    for x, s in ((4.2, .7), (7.9, -.6), (10.5, .8)):
        B(tube("drn", [(x, .01, s), (x + .04, -.12, s)], .012, m["olive"], 6))


Z0 = Vector((1, 0, 0))

# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN, R_TAIL = 11.01, 2.44


def bar(name, R, r0, r1, t0, t1, z0, z1, mat):
    vs = [R(r, t, z) for z in (z0, z1) for r, t in ((r0, t0), (r1, t0), (r1, t1), (r0, t1))]
    ob = S.mesh_object(name, vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)
    S.fix_normals(ob)
    return ob


def build_rotors(b):
    """Six blades between two hub plates, each with its sleeve, horn, lag damper and folding hinge; turns
    anticlockwise seen from above."""
    m = b.m
    up = MAST
    e1 = Vector((1, 0, 0))
    e2 = up.cross(e1)
    H = HUB
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    dk, st = m["hub"], m["steel"]
    A(K.lathe("shaft", [(.16, -.78), (.16, -.40), (.20, -.38), (.20, .24), (.0, .24)], H, up, dk, 22, caps=False))
    A(K.lathe("plu", [(.18, .180), (.56, .185), (.66, .205), (.70, .225), (.70, .262), (.66, .275), (.30, .285), (.27, .34), (.16, .36), (.155, .50), (.12, .52), (0, .52)], H, up, dk, 36, caps=False))
    A(K.lathe("pll", [(.18, -.375), (.60, -.370), (.69, -.345), (.70, -.32), (.69, -.295), (.60, -.280), (.18, -.275)], H, up, dk, 36, caps=False))
    for k in range(12):
        a = 2 * math.pi * k / 12
        d = e1 * math.cos(a) + e2 * math.sin(a)
        A(S.cylinder("hb", H + d * .215 + up * .28, H + d * .215 + up * .325, .016, None, 6, st))
    for k in range(6):
        a = math.radians(60 * k)
        dr = e1 * math.cos(a) + e2 * math.sin(a)
        dt = -e1 * math.sin(a) + e2 * math.cos(a)          # the way it turns
        R = lambda r, t=0.0, z=0.0, dr=dr, dt=dt: H + dr * r + dt * t + up * z                    # noqa: E731
        B8 = lambda n, r0, r1, t0, t1, z0, z1, mat, R=R: bar(n, R, r0, r1, t0, t1, z0, z1, mat)          # noqa: E731
        # hinge block between the plates, the vertical pin through both
        A(B8("hbk", .34, .60, -.115, .115, -.17, .10, dk))
        A(K.lathe("vpin", [(0, -.42), (.055, -.415), (.075, -.40), (.075, -.375), (.060, -.37), (.060, .28), (.082, .285), (.082, .315), (.05, .33), (0, .33)], R(.555), up, st, 12, caps=False))
        A(K.lathe("hpin", [(0, -.185), (.055, -.18), (.060, -.16), (.060, .16), (.055, .18), (0, .185)], R(.66, 0, -.02), dt, st, 12, caps=False))
        for t in (-.12, .12):
            A(B8("lug", .56, .76, t - .028, t + .028, -.09, .05, dk))
        # sleeve, its spindle bearing, the horn ahead of it with the pitch link
        A(S.tube("slv", [R(.72, 0, -.02), R(.80, 0, -.02), R(.88, 0, -.02), R(1.12, 0, -.02), R(1.20, 0, -.02), R(1.27, 0, -.02)], .1, 16, dk, True, [.085, .125, .135, .130, .115, .100]))
        A(K.lathe("slb", [(.133, -.014), (.140, -.012), (.140, .012), (.133, .014)], R(.98, 0, -.02), dr, st, 18, caps=False))
        A(S.tube("horn", [R(.98, .08, -.05), R(.90, .22, -.09), R(.74, .30, -.12)], .04, 8, dk, True, [.052, .042, .036]))
        A(S.tube("pl", [R(.74, .30, -.13), R(.54, .22, -.70)], .022, 8, st, True))
        A(S.uv_sphere("plb", R(.74, .30, -.13), .040, 8, 6, dk))
        A(B8("dst", .70, .86, -.05, .05, -.22, -.13, dk))          # droop stop
        # lag damper behind, from the hub's rim to the sleeve
        p0, p1 = R(.52, -.27, .05), R(1.10, -.17, .03)
        A(K.lathe("dmp", [(0, 0), (.032, .004), (.034, .04), (.062, .045), (.066, .07), (.066, .32), (.055, .34), (.022, .345), (.022, .47), (.034, .475), (.034, (p1 - p0).length), (0, (p1 - p0).length + .004)], p0, p1 - p0, dk, 12, caps=False))
        A(K.lathe("dmr", [(.0225, .348), (.0225, .468)], p0, p1 - p0, m["chrome"], 10, caps=False))
        A(B8("dl1", .46, .56, -.30, -.09, .01, .085, dk))
        A(B8("dl2", 1.06, 1.14, -.20, -.06, -.02, .05, dk))
        A(S.tube("hose", [R(.30, -.08, .29), R(.62, -.12, .25), R(.90, -.10, .16), R(1.22, -.06, .10)], .010, 5, m["black"], True))
        # folding hinge: two flanged rings bolted face to face
        A(K.lathe("fhg", [(.095, -.075), (.165, -.07), (.182, -.055), (.182, -.012), (.165, -.006), (.165, .006), (.182, .012), (.182, .055), (.165, .07), (.095, .075)], R(1.36, 0, -.018), dr, dk, 20, caps=False))
        for j in range(8):
            q = 2 * math.pi * j / 8
            c = R(1.36, .145 * math.cos(q), -.018 + .145 * math.sin(q))
            A(S.cylinder("fhb", c - dr * .088, c + dr * .088, .014, None, 6, st))
        # cuff and blade
        cone = .004

        def bs(r, lead, trail, th, tw):
            z = (r - 1.0) * cone - .018
            tr = math.radians(tw)
            return (R(r, lead * math.cos(tr), z + lead * math.sin(tr)), R(r, -trail * math.cos(tr), z - trail * math.sin(tr)), up, th)
        tw = lambda r: 8.0 - 8.0 * (r - 1.4) / (R_MAIN - 1.4)          # noqa: E731
        A(S.tube("cuf", [R(1.42, 0, -.017), R(1.52, 0, -.016), R(1.95, 0, -.014), R(2.12, 0, -.013)], .1, 14, dk, True, [.100, .108, .098, .082]))
        sec_ = [bs(2.0, .085, .085, .150, tw(2)), bs(2.45, .09, .10, .130, tw(2.45)), bs(2.62, .115, .18, .115, tw(2.6)), bs(2.86, .165, .495, .10, tw(2.86))]
        sec_ += [bs(r, .165, .495, .098 - .004 * i, tw(r)) for i, r in enumerate((3.4, 4.6, 5.8, 7.0, 8.2, 9.4, 10.7))]
        sec_ += [bs(10.94, .16, .49, .058, tw(10.9)), bs(R_MAIN, .135, .46, .018, tw(11))]
        A(K.foil("CH53_Blade", sec_, m["blade"], 7))
        e = [bs(q, .165, .485, .05, tw(q))[1] for q in (7.6, 9.2)]
        tab = S.mesh_object("tab", [e[0], e[0] - dt * .075, e[1] - dt * .075, e[1]], [(0, 1, 2, 3)], m["blade"], False)
        S.solidify(tab, .007)
        S.apply_mods(tab)
        A(tab)
    # swashplate low in the well, three servos on the airframe
    A(K.lathe("swr", [(.17, -.74), (.33, -.745), (.36, -.72), (.36, -.68), (.33, -.665), (.17, -.66)], H, up, dk, 26))
    for k in range(6):
        a = math.radians(60 * k) + math.atan2(.22, .54)
        d = e1 * math.cos(a) + e2 * math.sin(a)
        A(S.tube("star", [H + d * .32 + up * -.70, H + d * .585 + up * -.70], .045, 8, dk, True, [.055, .038]))
    b.add("top", K.lathe("sws", [(.17, -.82), (.37, -.825), (.40, -.80), (.40, -.765), (.37, -.755), (.17, -.75)], H, up, st, 26))
    # tail rotor: four blades on a small hub to port
    ax = TAX
    f1, f2 = F.dir(0, 1), F.dir(-1, 0)
    A = lambda ob: b.add("tail", ob)             # noqa: E731
    A(K.lathe("thb", [(.075, -.20), (.075, -.10), (.13, -.09), (.14, -.05), (.14, .05), (.12, .07), (.07, .08), (.07, .20), (.05, .21), (0, .21)], THUB, ax, dk, 18, caps=False))
    A(K.lathe("tpc", [(.05, .20), (.12, .205), (.12, .235), (0, .24)], THUB, ax, st, 14, caps=False))
    for k in range(4):
        a = math.radians(90 * k + 12)
        dr = f1 * math.cos(a) + f2 * math.sin(a)
        dt = f1 * -math.sin(a) + f2 * math.cos(a)
        R = lambda r, t=0.0, z=0.0, dr=dr, dt=dt: THUB + dr * r + dt * t + ax * z                    # noqa: E731
        A(S.tube("tsl", [R(.10), R(.20), R(.36), R(.46), R(.56)], .06, 10, dk, True, [.062, .070, .066, .052, .044]))
        A(S.tube("thn", [R(.30, .05), R(.26, .13, .03)], .024, 7, dk, True), )
        A(S.tube("tpl", [R(.26, .13, .03), R(.10, .06, .215)], .012, 6, st, True))
        tb = lambda r, l, t, th, tw_: (R(r, l * math.cos(math.radians(tw_)), l * math.sin(math.radians(tw_))), R(r, -t * math.cos(math.radians(tw_)), -t * math.sin(math.radians(tw_))), ax, th)          # noqa: E731
        A(K.foil("CH53_TBlade", [tb(.50, .05, .05, .07, 9), tb(.60, .085, .15, .062, 9), tb(.66, .09, .27, .056, 9), tb(1.5, .09, .27, .046, 6), tb(1.98, .09, .27, .040, 5)], m["blade"], 6))
        for r0, r1, mt in ((1.98, 2.14, "tip_r"), (2.14, 2.30, "tip_w"), (2.30, R_TAIL, "tip_r")):
            A(K.foil("CH53_TBlade", [tb(r0, .09, .27, .040, 4), tb(r1, .09, .27, .038, 4)], m[mt], 6))

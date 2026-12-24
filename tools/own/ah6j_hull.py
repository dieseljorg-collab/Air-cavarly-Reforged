"""AH-6J / MH-6J Little Bird outside, our own model: side and front view of the MH-6 drawing (79 px/m), the
tail lengthened by the 530F's 0.19 m, details from photos of the 160th's machines and an MD 500E's rotor head.

Drawing frame: x aft of the nose tip, y above the ground line, s starboard, metres. The model's origin is on
the ground under the mast."""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O

MAST = 2.07
F = K.Frame(MAST, 0.0, 0.0)
D = F.D
UP = F.dir(0, 1)
AFT = F.dir(1, 0)
HUB = D(MAST, 2.550)
TAIL = (7.115, 1.555, -.275)
TROT = D(*TAIL)
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build
FLOOR, FLOOR2 = .660, .745                     # the pilots' floor, the cabin's
CAB_X1 = 2.400                                 # the engine's firewall

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([                                 # the egg
    (-.004, 1.225, 1.250, 1.275, .030, 2.0, 2.0),
    (0.000, 1.165, 1.250, 1.335, .090, 2.0, 2.0),
    (0.020, 1.075, 1.252, 1.430, .175, 2.0, 2.0),
    (0.050, 1.000, 1.254, 1.505, .255, 2.0, 2.0),
    (0.100, .920, 1.257, 1.590, .340, 2.05, 2.0),
    (0.200, .812, 1.264, 1.703, .448, 2.1, 2.0),
    (0.300, .735, 1.272, 1.788, .522, 2.15, 2.0),
    (0.400, .678, 1.280, 1.858, .575, 2.2, 2.05),
    (0.500, .632, 1.288, 1.917, .610, 2.25, 2.05),
    (0.600, .592, 1.296, 1.967, .637, 2.3, 2.1),
    (0.700, .556, 1.303, 2.010, .656, 2.35, 2.1),
    (0.800, .525, 1.310, 2.047, .671, 2.4, 2.1),
    (0.900, .498, 1.316, 2.079, .682, 2.45, 2.1),
    (1.050, .464, 1.322, 2.117, .693, 2.5, 2.1),
    (1.250, .430, 1.326, 2.146, .700, 2.6, 2.1),
    (1.500, .400, 1.324, 2.155, .702, 2.6, 2.1),
    (1.750, .384, 1.315, 2.136, .699, 2.6, 2.1),
    (2.000, .382, 1.300, 2.088, .689, 2.55, 2.1),
    (2.270, .398, 1.275, 2.005, .668, 2.5, 2.1),
    (2.500, .432, 1.245, 1.918, .640, 2.4, 2.1),
    (2.750, .484, 1.210, 1.815, .597, 2.35, 2.1),
    (3.000, .546, 1.170, 1.700, .542, 2.3, 2.1),
    (3.250, .620, 1.130, 1.575, .472, 2.25, 2.1),
    (3.500, .710, 1.090, 1.440, .390, 2.2, 2.1),
    (3.700, .795, 1.060, 1.322, .315, 2.15, 2.1),
    (3.830, .858, 1.045, 1.238, .260, 2.1, 2.1),
    (3.900, .895, 1.042, 1.190, .220, 2.1, 2.1),
])
BOOM = K.Loft([                                # the boom with the keel that runs down to the engine doors
    (2.300, 1.20, 1.800, 2.045, .345, 2.4, 1.6),
    (3.000, 1.18, 1.760, 1.995, .315, 2.3, 1.5),
    (3.500, 1.14, 1.735, 1.962, .278, 2.25, 1.4),
    (3.800, 1.13, 1.725, 1.940, .248, 2.2, 1.32),
    (3.920, 1.155, 1.720, 1.930, .236, 2.2, 1.30),
    (4.050, 1.245, 1.715, 1.915, .222, 2.15, 1.32),
    (4.200, 1.345, 1.712, 1.898, .206, 2.1, 1.40),
    (4.400, 1.465, 1.712, 1.878, .186, 2.05, 1.60),
    (4.580, 1.553, 1.712, 1.861, .168, 2.0, 1.85),
    (4.700, 1.570, 1.710, 1.850, .158, 2.0, 2.0),
    (5.590, 1.540, 1.650, 1.760, .125, 2.0, 2.0),
    (6.690, 1.482, 1.565, 1.655, .098, 2.0, 2.0),
    (6.960, 1.468, 1.546, 1.628, .092, 2.0, 2.0),
    (7.010, 1.476, 1.546, 1.616, .080, 2.0, 2.0),
])
DOG = K.Loft([                                 # the cowl round the mast, open in front
    (1.800, 1.80, 1.95, 2.150, .300, 3.4, 2.0), (1.840, 1.78, 1.95, 2.235, .335, 3.6, 2.0), (1.880, 1.76, 1.95, 2.310, .345, 3.8, 2.0), (1.930, 1.75, 1.95, 2.370, .348, 4.0, 2.0), (2.000, 1.74, 1.95, 2.408, .350, 4.4, 2.0), (2.120, 1.72, 1.95, 2.415, .350, 4.6, 2.0),
    (2.400, 1.70, 1.93, 2.392, .344, 4.8, 2.0), (2.700, 1.68, 1.92, 2.362, .320, 4.8, 2.0), (3.000, 1.66, 1.90, 2.330, .284, 4.8, 2.0), (3.300, 1.66, 1.88, 2.298, .240, 4.8, 2.0), (3.600, 1.66, 1.86, 2.265, .190, 4.8, 2.0)])


def foil(name, secs, mat, n=8):
    """K.foil with each section's thickness as a share of its chord."""
    return K.foil(name, [(a, b, u, r * (Vector(b) - Vector(a)).length) for a, b, u, r in secs], mat, n)


def step(x):
    """The floor under x: the pilots' low one, up a step to the cabin's behind their seats."""
    t = min(max((x - 1.470) / .010, 0), 1)
    return FLOOR + (FLOOR2 - FLOOR) * t


class Core(K.Loft):
    """The room inside: the skin drawn in by 3 cm, flat at the floors, down to the glass under the pedals."""

    def __init__(self):
        super().__init__([r for r in POD.st if .04 < r[0] < 2.8], .030)

    def low(self, x):
        yb = K.Loft.sec(self, x)[0]
        t = min(max((x - .43) / .05, 0), 1)
        return yb + (max(step(x), yb) - yb) * t

    def sec(self, x):
        return (self.low(x),) + K.Loft.sec(self, x)[1:]

    def half(self, x, y):
        yb, yc, yt, w, nt, nb = K.Loft.sec(self, x)
        t, e = ((y - yc) / max(yt - yc, 1e-6), nt) if y >= yc else ((yc - y) / max(yc - yb, 1e-6), nb)
        return 0.0 if t >= 1 else w * (1 - t ** e) ** (1.0 / e)

    def side(self, x, n):
        yb, yc, yt, w, nt, nb = K.Loft.sec(self, x)
        y0 = self.low(x) + 1e-4
        e = self.half(x, y0)
        k = 5
        out = [(y0, e * i / k) for i in range(k)]
        t0 = min((yc - y0) / (yc - yb), .9999)
        a0 = -math.atan2(t0, max(1 - t0 ** nb, 1e-6) ** (1 / nb))
        for i in range(n - k + 1):
            a = a0 + (math.pi / 2 - a0) * i / (n - k)
            ca, sa = max(math.cos(a), 0.0), math.sin(a)
            q = nt if sa > 0 else nb
            r = (abs(ca) ** q + abs(sa) ** q) ** (-1.0 / q)
            out.append((yc + ((yt - yc) if sa > 0 else (yc - yb)) * r * sa, w * r * ca))
        out[-1] = (yt, 0.0)
        return out


CORE = Core()
o = O.Own(F, POD, "AH6J", 26)
on, side_cut, rings, frame_line, belly, roof = o.on, o.side_cut, o.rings, o.frame_line, o.belly, o.roof
N = 26

# --- openings ------------------------------------------------------------------------------------
POST, CAP = .022, .118                         # half widths: upper windscreen's post, the solid strip below it
WS_UP = [(-.10, 1.548), (.455, 1.538), (.535, 1.640), (.665, 1.768), (.820, 1.880), (.965, 1.955), (1.010, 1.985), (1.020, 2.40), (-.10, 2.40)]
WS_LO = [(-.10, 1.506), (.428, 1.496), (.398, 1.360), (.386, 1.200), (.398, 1.050), (.424, .910), (.440, .800), (.425, .742), (.26, .738), (-.10, .738)]
ROOF_W = [(1.075, .035), (1.720, .035), (1.720, .520), (1.075, .545)]
FDOOR = [(.545, .895), (1.140, .805), (1.405, 1.270), (1.530, 1.620), (1.540, 1.780), (1.455, 1.905), (1.310, 1.965), (1.130, 1.965), (.960, 1.905), (.785, 1.785), (.610, 1.590), (.555, 1.440), (.542, 1.200)]
RDOOR = [(1.480, .760), (2.335, .748), (2.375, 1.790), (1.790, 1.925), (1.700, 1.780), (1.590, 1.310)]


def pod_xs():
    return [-.004, 0, .008, .02, .035, .05, .075, .1, .14, .18, .23, .28, .34, .4, .46, .52, .58, .64, .7, .76, .82, .88, .94, 1.0, 1.08, 1.16, 1.25, 1.35, 1.5, 1.65, 1.8, 1.95, 2.1, 2.25, 2.4, 2.55, 2.7, 2.85, 3.0, 3.15, 3.3, 3.45, 3.6, 3.7, 3.78, 3.85, 3.9]


def core_xs():
    return [.055, .08, .11, .15, .2, .26, .33, .4, .43, .445, .46, .48, .54, .61, .68, .76, .82, .88, .94, 1.0, 1.08, 1.16, 1.25, 1.35, 1.468, 1.482, 1.6, 1.7, 1.8, 1.95, 2.1, 2.25, CAB_X1]


def ws_cuts(sd, mat):
    return [K.prism_side("c", F, K.round_poly(p, .03), sd * w, sd * 1.4, mat) for p, w in ((WS_UP, POST), (WS_LO, CAP))]


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("AH6J_Hull", F, POD, ax, N, sk)
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    for sd in (1, -1):
        K.boolean(outer, side_cut(FDOOR, sd, edge, .05, .30))
        K.boolean(outer, side_cut(RDOOR, sd, edge, .07, .30))
        for q in ws_cuts(sd, rub):
            glass(b, q)
            K.boolean(outer, q)
        q = K.prism_top("c", F, K.round_poly([(x, sd * s) for x, s in ROOF_W], .05), 1.9, 2.4, rub)
        glass(b, q)
        K.boolean(outer, q)
    K.boolean(outer, S.cylinder("c", D(3.60, 1.042), D(4.1, 1.042), .168, None, 32, m["black"]))
    for y, q in ((1.395, .053), (.985, .072)):          # the two holes in the nose strip
        K.boolean(outer, S.cylinder("c", D(-.1, y), D(.16, y), q, None, 24, m["black"]))
    b.add("body", outer)
    trim(b)


def glass(b, cut):
    """The skin's own shape inside a cutter, a touch below the surface."""
    q = K.copy(cut, "keep")
    q.data.materials[0] = b.m["rubber"]
    g = K.skin("LB_Pane", F, K.Loft(POD.st, .007), [x for x in pod_xs() if x < 2.0], N, b.m["glass"])
    K.boolean(g, q, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    b.add("glass", g)


def trim(b):
    m = b.m
    fr, st = m["frame"], m["steel_d"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    nx = lambda s, y: o.nose_x(s, y, 1.2)          # noqa: E731
    # riveted retaining strips: down the middle, across under the upper panes, round the glass's aft edge
    B(tube("mid", [(x, roof(x) + .002, 0) for x in (.12, .20, .30, .42, .56, .72, .88, 1.02)], .012, fr, 5))
    B(tube("trv", [(nx(sd * s, 1.527) - .001, 1.527, sd * s) for sd, ss in ((-1, (.56, .50, .42, .32, .20, .10)), (1, (.02, .10, .20, .32, .42, .50, .56))) for s in ss], .011, fr, 5))
    for sd in (1, -1):
        aft = [(.475, 1.545), (.548, 1.636), (.676, 1.760), (.828, 1.870), (.970, 1.945), (1.012, 1.980)]
        B(tube("wsu", [on(x, y, sd, .001) for x, y in aft] + [(1.036, roof(1.036, s) + .001, sd * s) for s in (.52, .40, .26, .12, 0)], .010, fr, 5))
        low = [(.440, 1.500), (.410, 1.360), (.398, 1.200), (.410, 1.050), (.436, .910), (.452, .800), (.440, .755)]
        B(tube("wsl", [on(x, y, sd, .001) for x, y in low], .010, fr, 5))
        B(tube("cps", [(nx(sd * CAP, y) - .001, y, sd * CAP) for y in (1.505, 1.40, 1.28, 1.16, 1.04, .94, .85, .78)], .007, fr, 5))
        for x, y in [(.50, 1.585), (.61, 1.70), (.75, 1.815), (.90, 1.91), (.425, 1.43), (.403, 1.28), (.403, 1.12), (.422, .98), (.445, .86)]:
            B(K.lathe("scw", [(.0085, 0), (.007, .004), (0, .005)], D(*on(x, y, sd, .008)), skin_dir(x, y, sd), st, 6, caps=False))
        # door openings' rubber, grab loops on the windscreen's arch, hinge blocks for the doors that stay at home
        B(frame_line("fdr", FDOOR, sd, .010, m["rubber"], .05, -.006), frame_line("rdr", RDOOR, sd, .010, m["rubber"], .07, -.006))
        for x, y in ((.520, 1.500), (.520, 1.010)):
            B(box("hng", on(x, y, sd, .006), (.050, .040, .022), m["olive"], .004), tube("hnp", [on(x + .024, y - .024, sd, .014), on(x + .024, y + .024, sd, .014)], .007, st, 6))
        for x, y in ((1.560, 1.200), (1.475, .905)):
            B(box("hng2", on(x, y, sd, .006), (.045, .036, .022), m["olive"], .004))
        for x, y in ((2.415, 1.420), (2.395, 1.050)):          # door latch strikers on the rear edge
            B(box("ltc", on(x, y, sd, .006), (.040, .075, .016), m["olive"], .004), box("ltd", on(x, y, sd, .016), (.018, .030, .012), st, .003))
        # tie-down ring under the front door
        B(box("tdb", on(1.030, .770, sd, .004), (.085, .055, .014), m["olive"], .004))
        x, y, s = on(1.030, .725, sd, .010)
        B(tube("tdr", [(x + .024 * math.cos(a), y + .024 * math.sin(a), s) for a in [i * math.pi / 5 for i in range(11)]], .005, m["steel"], 5))
    # the strip in the nose: landing light deep in its hole, warning placard, drift camera below in a tube of its own
    p = nx(0, 1.395)
    B(K.lathe("llr", [(.068, -.02), (.072, .000), (.064, .006), (.054, .000), (.052, -.040), (0, -.042)], D(p, 1.395), F.dir(-1, 0), m["black"], 22, caps=False), K.lathe("lll", [(.050, -.036), (.030, -.024), (0, -.020)], D(p, 1.395), F.dir(-1, 0), m["lamp"], 18, caps=False))
    B(K.lathe("llc", [(.057, .012), (.062, .050), (.050, .078), (.016, .084), (.016, .100), (0, .101)], D(p, 1.395), AFT, m["olive"], 18, caps=False))
    p = nx(0, .985)
    B(K.lathe("cmc", [(.077, .06), (.077, .108), (.070, .114), (0, .115)], D(p, .985), AFT, m["olive"], 18, caps=False))
    B(K.lathe("cmt", [(.076, -.10), (.076, .075), (.070, .082), (.060, .080), (.058, .040), (0, .036)], D(p, .985), F.dir(-1, 0), m["olive"], 22, caps=False), K.lathe("cml", [(.056, .045), (.036, .060), (0, .066)], D(p, .985), F.dir(-1, 0), m["lens"], 18, caps=False))


def skin_dir(x, y, sd, e=.03):
    """Square out of the skin at (x, y)."""
    a, c = D(*on(x, y - e, sd)), D(*on(x, y + e, sd))
    p, q = D(*on(x - e, y, sd)), D(*on(x + e, y, sd))
    n = (c - a).cross(q - p).normalized()
    return n if n.x * sd > 0 else -n


# --- cowl, mast, engine's end, boom, tail -------------------------------------------------------------------
def build_top(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    st = m["steel_d"]
    cut = K.skin("c", F, K.Loft(POD.st, .010), [q for q in pod_xs() if 1.2 < q], N, m["olive"])
    dog = K.skin("AH6J_Dog", F, DOG, [1.80, 1.82, 1.84, 1.86, 1.88, 1.905, 1.93, 1.965, 2.0, 2.06, 2.12, 2.26, 2.4, 2.55, 2.7, 2.85, 3.0, 3.15, 3.3, 3.45, 3.6], 28, m["skin"])
    K.boolean(dog, K.skin("ci", F, K.Loft([(1.70,) + DOG.st[0][1:]] + DOG.st[1:], .028), [1.70, 1.80, 1.84, 1.88, 1.93, 2.0, 2.12, 2.4, 2.60], 28, m["black"]))
    K.boolean(dog, K.prism_top("co", F, [(1.70, -.305), (1.96, -.305), (2.02, -.270), (2.08, -.225), (2.20, -.215), (2.29, -.165), (2.33, -.08), (2.33, .08), (2.29, .165), (2.20, .215), (2.08, .225), (2.02, .270), (1.96, .305), (1.70, .305)], 1.5, 3.0, m["black"]))
    K.boolean(dog, K.prism_side("ca", F, [(3.500, 1.6), (3.505, 1.95), (3.588, 2.258), (3.7, 2.5), (3.9, 2.5), (3.9, 1.6)], -1, 1, m["olive"]))
    boom = K.skin("AH6J_Boom", F, BOOM, [2.3, 2.6, 3.0, 3.25, 3.5, 3.65, 3.8, 3.86, 3.92, 3.98, 4.05, 4.12, 4.2, 4.3, 4.4, 4.5, 4.58, 4.7, 5.1, 5.59, 6.1, 6.69, 6.96, 6.99, 7.01], 22, m["skin"])
    for q, lf in ((dog, DOG), (boom, BOOM)):
        K.boolean(q, K.copy(cut, "c2"))
        K.loft_normals(q, F, lf)
        B(q)
    S.delete([cut])
    # what shows inside the open cowl: the particle separator's face, its frame and drain
    y0, y1 = 2.02, 2.355
    for i in range(9):
        for j in range(5):
            s = -.24 + .06 * i
            B(K.lathe("sep", [(.024, 0), (.024, -.012), (.017, -.012), (.015, .004)], D(2.585, y0 + .055 + .062 * j, s), AFT, st, 8, caps=False))
    B(box("sepf", (2.590, (y0 + y1) / 2, 0), (.006, y1 - y0, .60), m["olive"]))
    # static mast on its four-legged base, rubber boot, fixed swashplate ring with its three servo-less push rods
    B(K.lathe("msb", [(.150, -.500), (.150, -.440), (.105, -.420), (.080, -.36), (.074, -.30)], HUB, UP, st, 24, caps=False))
    for k in range(4):
        a = math.radians(45 + 90 * k)
        u = Vector((math.cos(a), math.sin(a), 0))
        c = HUB + u * .270
        fy = roof(F.inv(c)[0], c.x)
        foot = Vector((c.x, c.y, fy - .004))
        B(S.tube("msl", [foot, HUB + u * .085 + UP * -.340], .020, 8, m["hub"], True), S.box("msf", foot + UP * .006, (.075, .075, .018), m["hub"], bevel=.004))
    prof = [(.062, -.310)]
    for k in range(6):
        z = -.300 + .026 * k
        prof += [(.094, z), (.094, z + .008), (.074, z + .015), (.074, z + .019)]
    B(K.lathe("boot", prof + [(.060, -.140)], HUB, UP, m["rubber"], 20, caps=False))
    B(K.lathe("swf", [(.095, -.352), (.165, -.352), (.172, -.346), (.172, -.326), (.162, -.320), (.095, -.320)], HUB, UP, st, 26, caps=False))
    for a in (90, 205, 335):
        u = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        c = HUB + u * .205
        B(S.tube("prd", [Vector((c.x, c.y, roof(F.inv(c)[0], c.x) - .01)), HUB + u * .176 + UP * -.336], .010, 7, m["steel"], True), S.uv_sphere("prb", HUB + u * .176 + UP * -.336, .017, 8, 6, m["hub"]))
    # blade aerials canted out beside the cowl
    for sd in (1, -1):
        p, q = roof(2.20, .43), 2.285
        up = F.dir(0, .93, sd * .36).normalized()
        c0, c1 = D(2.10, p - .02, sd * .43), D(2.255, p - .02, sd * .43)
        n = AFT.cross(up)
        B(foil("AH6J_Ear", [(c0, c1 + AFT * .025, n, .10), (c0 + up * .29 + AFT * .055, c1 + up * .285 + AFT * .045, n, .10), (c0 + up * .30 + AFT * .075, c1 + up * .295 + AFT * .035, n, .06)], m["skin"], 7))
        B(K.lathe("erb", [(.075, -.012), (.075, .010), (.060, .016), (0, .016)], D(2.19, p, sd * .43), up, m["olive"], 16, caps=False))
        # vents in the cowl's end and its flank hatch
        B(box("vnt", (3.360, 2.180, sd * (DOG.half(3.36, 2.18) + .002)), (.090, .062, .010), m["black"], .004))
        for i in range(3):
            B(box("vnl", (3.360, 2.163 + .017 * i, sd * (DOG.half(3.36, 2.18) + .009)), (.088, .003, .014), st))
        B(box("rvt", (3.560, 2.150, sd * .105), (.012, .085, .065), m["black"], .004, -16))
    exhaust(b)
    boomkit(b)
    tail(b)


def exhaust(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    p = D(3.70, 1.042)
    B(K.lathe("exo", [(.168, .185), (.176, .205), (.172, .212), (.160, .208), (.158, .0), (.1385, -.05)], p, AFT, m["steel_d"], 32, caps=False))
    B(K.lathe("exp", [(.139, -.20), (.139, .222), (.142, .236), (.137, .240), (.132, .232), (.131, -.20), (0, -.21)], p, AFT, m["exhaust"], 32, caps=False))
    B(K.lathe("exc", [(.060, -.20), (.056, -.02), (.034, .06), (0, .085)], p, AFT, m["pipe"], 16, caps=False))
    for k in range(3):
        a = math.radians(90 + 120 * k)
        u = F.dir(0, math.sin(a), math.cos(a))
        B(foil("exs", [(p + AFT * -.12 + u * r, p + AFT * -.02 + u * r, AFT.cross(u), .14) for r in (.050, .135)], m["pipe"], 3))
    # latches of the clamshell engine doors, hinges on their upper edge
    for sd in (1, -1):
        for x, y in ((2.72, .800), (3.10, .830), (3.42, .900)):
            B(box("lch", on(x, y, sd, .003), (.030, .050, .012), m["steel_d"], .003))
        for x in (2.80, 3.35):
            y = roof(x, .34 if x < 3 else .22) - .10
            B(tube("dhg", [on(x - .05, y + .018, sd, .006), on(x + .05, y - .020, sd, .006)], .010, m["olive"], 6))


def boomkit(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    top = lambda x: BOOM.sec(x)[2]          # noqa: E731
    # homing aerial: a ring with a bar down its middle, on a foot
    x, r = 4.28, .098
    c = (x, top(x) + .055 + r, 0)
    B(tube("lpr", [(x + r * math.cos(a), c[1] + r * math.sin(a), 0) for a in [i * math.pi / 9 for i in range(19)]], .012, m["black"], 7), tube("lpb", [(x, top(x) + .02, 0), (x, c[1] + r * .7, 0)], .013, m["black"], 7), box("lpf", (x + .02, top(x) + .012, 0), (.20, .035, .045), m["olive"], .008))
    # drooped static line's clip, aerials beneath the boom, strobe
    B(foil("bau", [(D(4.72, 1.575), D(4.80, 1.572), F.dir(0, 0, 1), .16), (D(4.735, 1.490), D(4.785, 1.490), F.dir(0, 0, 1), .16)], m["black"], 4))
    B(K.lathe("stb", [(.036, -.01), (.034, .022), (.022, .034), (0, .037)], D(5.35, top(5.35)), UP, m["red_lamp"], 14, caps=False))


def tail(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    Z = F.dir(0, 0, 1)
    fin = [(1.560, 6.600, 7.060, .085), (1.640, 6.705, 7.105, .10), (1.800, 6.810, 7.170, .10), (2.000, 6.915, 7.255, .10), (2.300, 7.085, 7.385, .10), (2.500, 7.200, 7.470, .10), (2.562, 7.236, 7.492, .095)]
    B(foil("AH6J_Fin", [(D(a, y), D(c, y), Z, t) for y, a, c, t in fin], m["skin"], 9))
    low = [(1.560, 6.700, 7.060, .10), (1.460, 6.732, 7.062, .11), (1.200, 6.822, 7.082, .115), (.960, 6.898, 7.100, .12), (.925, 6.925, 7.090, .08)]
    B(foil("AH6J_Fin2", [(D(a, y), D(c, y), Z, t) for y, a, c, t in low], m["skin"], 8))
    # tail skid: a hook of steel rod
    B(tube("tsk", [(6.98, 1.00, 0), (7.010, .900, 0), (7.030, .840, 0), (7.065, .795, 0), (7.120, .775, 0), (7.175, .785, 0), (7.205, .820, 0)], .014, m["steel_d"], 8))
    # tailplane and end plates
    B(foil("AH6J_Stab", [(D(7.195 + abs(s) * .07, 2.560, s), D(7.560 - abs(s) * .03, 2.560, s), UP, .11) for s in (-.820, -.40, 0, .40, .820)], m["skin"], 9))
    for sd in (1, -1):
        nm = "R" if sd > 0 else "L"
        B(foil("AH6J_Plate" + nm, [(D(a, y, sd * (.832 + (y - 2.56) * .10)), D(c, y, sd * (.832 + (y - 2.56) * .10)), Z, t) for y, a, c, t in ((2.400, 7.290, 7.440, .05), (2.420, 7.262, 7.470, .08), (2.560, 7.222, 7.545, .07), (2.700, 7.345, 7.610, .07), (2.722, 7.390, 7.605, .05))], m["skin"], 7))
        B(K.lathe("plb", [(.020, 0), (.018, .010), (0, .013)], D(7.40, 2.56, sd * .842), F.dir(0, 0, sd), m["steel_d"], 10, caps=False))
    # fairing at the fin's top, position light on its trailing edge
    B(shell("ftf", [(7.215, -.022, .022, 2.525, 2.585), (7.30, -.036, .036, 2.505, 2.595), (7.47, -.030, .030, 2.510, 2.590), (7.555, -.012, .012, 2.535, 2.575)], m["olive"], .02))
    B(K.lathe("tll", [(.018, -.01), (.018, .012), (.012, .024), (0, .027)], D(7.355, 2.21), F.dir(1, .1), m["lamp"], 10, caps=False), K.lathe("ftb", [(.036, -.01), (.034, .022), (.022, .038), (0, .041)], D(7.10, 2.300, .012), F.dir(0, 0, 1), m["red_lamp"], 14, caps=False))
    # tail rotor's gearbox: housing at the boom's end, output shaft to port
    x, y, s = TAIL
    B(K.lathe("tgb", [(.086, -.13), (.090, -.10), (.082, -.02), (.070, .035), (.040, .060), (0, .064)], D(x, y), AFT, m["hub"], 20, caps=False))
    B(K.lathe("tgs", [(.064, .0), (.064, .080), (.050, .090), (.046, .175), (.040, .180)], D(x, y), F.dir(0, 0, -1), m["hub"], 18, caps=False))
    for k in range(6):
        a = math.radians(60 * k)
        q = D(x, y, -.082) + (F.dir(math.cos(a), math.sin(a)) * .054)
        B(K.lathe("tgn", [(.008, 0), (.008, -.014), (0, -.015)], q, F.dir(0, 0, 1), m["steel"], 6, caps=False))
    B(tube("tpc", [(6.88, 1.600, -.085), (6.98, 1.615, -.110), (7.06, 1.610, -.170)], .009, m["steel"], 6))


# --- skids -----------------------------------------------------------------------------------------------
SKID_S, SKID_R = 1.000, .036


def build_gear(b):
    m = b.m
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    s, r = SKID_S, SKID_R
    A(tube("skd", [(-.150, .210, s), (-.060, .165, s), (.060, .110, s), (.200, .062, s), (.340, .040, s), (.480, r, s), (1.5, r, s), (2.790, r, s)], r, m["gear"], 12))
    A(K.lathe("skc", [(0, -.012), (.026, -.010), (r + .003, .006), (r + .003, .050)], D(-.150, .210, s), F.dir(.90, -.45), m["steel_d"], 12, caps=False), K.lathe("ske", [(0, -.012), (.026, -.010), (r + .003, .006), (r + .003, .04)], D(2.790, r, s), F.dir(-1, 0), m["steel_d"], 12, caps=False))
    for x0, x1 in ((.42, 1.10), (1.30, 2.20)):
        A(box("wst", ((x0 + x1) / 2, .004, s), (x1 - x0, .008, .045), m["steel_d"]))
    A(box("wgp", (1.62, 2 * r + .0005, s), (.90, .004, .040), m["black"]))
    for (x0, y0), x1 in (((1.170, .555), .995), ((2.660, .585), 2.440)):
        w = POD.half(x0, y0)
        a, c = Vector((x0, y0 + .02, w - .045)), Vector((x1, .055, s - .010))
        P = lambda t, a=a, c=c: a.lerp(c, t)          # noqa: E731
        d = D(*c) - D(*a)

        def sec(t, chord, th, P=P, d=d):
            q = P(t)
            return (D(q.x - chord * .42, q.y, q.z), D(q.x + chord * .58, q.y, q.z), AFT.cross(d).normalized(), th)
        A(foil("leg", [sec(0, .175, .42), sec(.42, .170, .40), sec(.44, .148, .40), sec(1.0, .130, .40)], m["gear"], 8))
        A(foil("cuf", [sec(-.03, .230, .46), sec(.10, .215, .45), sec(.135, .190, .43)], m["olive"], 8))
        A(shell("sho", [(x1 - .115, s - .030, s + .030, .040, .085), (x1 - .070, s - .042, s + .040, .030, .125), (x1 + .070, s - .042, s + .040, .030, .125), (x1 + .115, s - .030, s + .030, .040, .085)], m["gear"], .015))
    # step pegs on the front legs, lugs for the ground wheels, tow rings
    A(tube("stp", [(1.075, .275, .868), (.880, .275, .868)], .017, m["gear"], 8), box("stt", (.945, .294, .868), (.13, .006, .030), m["black"]))
    for x in (1.93, 2.10):
        A(box("gwl", (x, .092, s), (.050, .050, .022), m["gear"], .008))
    o.mirror_add(b, "gear", parts)


# --- odds and ends on the skin -------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        lamp = m["red_lamp" if sd < 0 else "green_lamp"]
        p = on(2.965, .680, sd, -.004)
        B(K.lathe("nvb", [(.034, -.01), (.036, .010), (.028, .016)], D(*p), skin_dir(2.965, .68, sd), m["olive"], 12, caps=False), K.lathe("nav", [(.026, .008), (.024, .026), (.014, .036), (0, .038)], D(*p), skin_dir(2.965, .68, sd), lamp, 12, caps=False))
        # static port plate, hoist eyes, fuel cap (starboard), foot rail along the door sills
        B(K.lathe("spt", [(.022, -.002), (.022, .003), (.006, .004), (0, .002)], D(*on(.500, 1.255, sd)), skin_dir(.50, 1.255, sd), m["steel"], 12, caps=False))
        B(box("sil", (1.840, .738, sd * (POD.half(1.84, .738) + .002)), (.70, .012, .020), m["steel_d"], .003))
        # whip wire cutter posts: the little blade on the glass's middle strip is single, these are the flare detectors
        B(K.lathe("det", [(.036, -.03), (.038, .018), (.030, .030)], D(*on(2.505, 1.560, sd)), skin_dir(2.505, 1.56, sd), m["olive"], 14, caps=False), K.lathe("dtl", [(.028, .026), (.018, .036), (0, .040)], D(*on(2.505, 1.560, sd)), skin_dir(2.505, 1.56, sd), m["lens"], 12, caps=False))
    B(K.lathe("fcp", [(.052, -.01), (.052, .008), (.044, .014), (0, .014)], D(*on(2.560, .960, 1)), skin_dir(2.56, .96, 1), m["steel_d"], 18, caps=False), tube("fcl", [on(2.530, .960, 1, .016), on(2.590, .960, 1, .016)], .006, m["steel"], 5))
    # outside-air probe standing on the upper glass's middle strip, free-air whip on the cowl
    x = .560
    B(tube("oat", [(x, roof(x) - .005, 0), (x - .030, roof(x) + .085, 0)], .007, m["black"], 6), K.lathe("oab", [(.016, -.004), (.016, .008), (.008, .012)], D(x, roof(x)), F.dir(-.4, .9), m["black"], 10, caps=False))
    b.add("top", tube("whp", [(3.30, DOG.sec(3.3)[2] - .01, 0), (3.36, DOG.sec(3.3)[2] + .16, 0)], .004, m["black"], 5), K.lathe("whb", [(.030, -.01), (.028, .018), (.012, .034), (0, .036)], D(3.29, DOG.sec(3.29)[2]), UP, m["black"], 12, caps=False))
    # shelf under the nose with the warning receiver's horns
    B(shell("shf", [(-.030, -.105, .105, .846, .864), (.030, -.200, .200, .838, .872), (.170, -.215, .215, .830, .872), (.330, -.150, .150, .790, .868), (.44, -.06, .06, .740, .830)], m["olive"], .008))
    for s in (-.165, .165):
        B(tube("hrn", [(.060, .855, s), (-.020, .855, s), (-.155, .857, s)], .012, m["olive"], 8, [.014, .013, .004]))
    # belly: anti-collision light, blade aerials, altimeter plates, cargo hook
    B(K.lathe("bbc", [(.046, -.01), (.044, .030), (.030, .050), (0, .054)], D(1.90, belly(1.90), 0), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    for x, h in ((.82, .115), (2.62, .125)):
        B(foil("bla", [(D(x - .05, belly(x) + .015), D(x + .055, belly(x) + .015), F.dir(0, 0, 1), .16), (D(x + .005, belly(x) - h), D(x + .062, belly(x) - h), F.dir(0, 0, 1), .16)], m["black"], 4))
    for x in (2.18, 2.38):
        B(box("rap", (x, belly(x) - .004, 0), (.13, .018, .13), m["olive"], .004))
    B(box("hkb", (1.52, belly(1.52) - .008, 0), (.16, .035, .10), m["steel_d"], .006), tube("hkh", [(1.50, .365, 0), (1.49, .315, 0), (1.515, .290, 0), (1.545, .300, 0), (1.548, .325, 0)], .010, m["steel"], 7))
    for x, s in ((2.85, .20), (3.12, -.16), (3.40, .10)):
        B(tube("drn", [(x, belly(x, s) + .01, s), (x + .030, belly(x, s) - .045, s)], .007, m["olive"], 5))


# --- the gunship's group ---------------------------------------------------------------------------------------
GUN_S, GUN_Y, GUN_X = .870, .655, .800         # the miniguns' line, their muzzles
RP_S, RP_Y, RP_X = 1.330, .590, 1.330          # the rocket pods, their fronts
PLANK_Y, PLANK_X = .880, (1.840, 2.080)


def build_weapons(b):
    m = b.m
    # the plank: one flat beam through the cabin over the sills, a bracket on each sill, racks beneath
    A = lambda *q: b.add("plank", *q)          # noqa: E731
    x0, x1 = PLANK_X
    for sd in (1, -1):
        A(shell("plk", [(x0 - .012, sd * .02 - (1.41 if sd < 0 else 0), sd * .02 + (1.41 if sd > 0 else 0), PLANK_Y - .020, PLANK_Y + .020), (x0 + .012, sd * .02 - (1.42 if sd < 0 else 0), sd * .02 + (1.42 if sd > 0 else 0), PLANK_Y - .036, PLANK_Y + .034), (x1 - .012, sd * .02 - (1.42 if sd < 0 else 0), sd * .02 + (1.42 if sd > 0 else 0), PLANK_Y - .036, PLANK_Y + .034), (x1 + .012, sd * .02 - (1.41 if sd < 0 else 0), sd * .02 + (1.41 if sd > 0 else 0), PLANK_Y - .020, PLANK_Y + .020)], m["gear"], .012))
        for x in (x0 + .03, x1 - .03):          # feet on the cabin floor, struts down to the hull
            A(box("plf", (x, (FLOOR2 + PLANK_Y - .03) / 2, sd * .52), (.045, PLANK_Y - .03 - FLOOR2, .10), m["steel_d"], .006))
            A(tube("pls", [(x, .600, sd * (POD.half(x, .600) - .012)), (x, PLANK_Y - .03, sd * .715)], .015, m["gear"], 8))
        for i in range(5):          # lightening holes on top, wire run along the front edge
            A(K.lathe("plh", [(.030, .000), (.034, .002), (.034, -.004)], D((x0 + x1) / 2, PLANK_Y + .0345, sd * (.78 + .125 * i)), UP, m["black"], 14, caps=False), K.lathe("plh2", [(.029, .001), (0, .001)], D((x0 + x1) / 2, PLANK_Y + .0345, sd * (.78 + .125 * i)), UP, m["black"], 14, caps=False))
        A(tube("plw", [(x0 - .015, PLANK_Y - .010, sd * .62), (x0 - .022, PLANK_Y - .018, sd * .95), (x0 - .018, PLANK_Y - .012, sd * 1.25), (x0 + .02, PLANK_Y - .06, sd * 1.32)], .010, m["black"], 6))
    for sd, nm in ((1, "R"), (-1, "L")):
        minigun(b, sd, nm)
        rocket_pod(b, sd, nm)
    # the ball under the nose
    x, y = .125, .560
    A = lambda *q: b.add("flir", *q)          # noqa: E731
    A(K.lathe("fln", [(.120, .108), (.135, .112), (.143, .120), (.143, .192), (.150, .200), (.150, .285)], D(x, y), UP, m["olive"], 26, caps=False))
    for i in range(3):
        A(K.lathe("flg", [(.1435, .134 + .018 * i), (.146, .138 + .018 * i), (.146, .144 + .018 * i), (.1435, .148 + .018 * i)], D(x, y), UP, m["black"], 26, caps=False))
    A(K.lathe("flb", [(0, -.150)] + [(.150 * math.cos(math.radians(a)), .150 * math.sin(math.radians(a))) for a in range(-80, 50, 10)], D(x, y), UP, m["olive"], 26, caps=False))
    for s, r in ((-.055, .048), (.060, .034)):
        d = F.dir(-1, 0)
        A(K.lathe("flw", [(r + .010, .115), (r + .010, .146), (r, .148), (r, .136), (0, .136)], D(x, y - .012, s), d, m["steel_d"], 18, caps=False), K.lathe("fll", [(r, .138), (r * .6, .143), (0, .145)], D(x, y - .012, s), d, m["lens"], 16, caps=False))
    A(tube("flc", [(x + .14, y + .20, .05), (x + .24, y + .175, .06), (x + .34, belly(x + .34, .06) + .01, .06)], .012, m["black"], 6))


def minigun(b, sd, nm):
    """M134: rotor housing, delinker and motor on its cradle; the six barrels are a node of their own."""
    m = b.m
    gm, st, bk = m["gunm"], m["steel_d"], m["black"]
    s = sd * GUN_S
    c = lambda x, dy=0.0, ds=0.0: D(x, GUN_Y + dy, s + sd * ds)          # noqa: E731
    A = lambda *q: b.add("m134_" + nm, *q)          # noqa: E731
    ax = AFT
    A(K.lathe("mrh", [(.040, -.02), (.066, -.012), (.070, .0), (.070, .060), (.080, .068), (.080, .190), (.072, .200), (.072, .270), (.060, .285), (.052, .330), (0, .335)], c(1.400), ax, gm, 22, caps=False))
    A(K.lathe("mmo", [(0, -.052), (.036, -.050), (.040, -.040), (.040, .110), (.034, .120), (0, .122)], c(1.480, .118, -.030), ax, st, 16, caps=False), box("mmb", (1.500, GUN_Y + .075, s - sd * .030), (.075, .060, .050), gm, .008))
    A(K.lathe("mdl", [(.0, -.045), (.052, -.044), (.056, -.034), (.056, .034), (.052, .044), (0, .045)], c(1.560, .062, -.080), F.dir(0, .4, 1), gm, 16, caps=False), box("mdb", (1.560, GUN_Y + .02, s - sd * .080), (.110, .100, .055), gm, .010))
    A(box("mcl", (1.585, GUN_Y - .076, s), (.330, .020, .100), gm, .004))
    for q in (-.046, .046):          # cradle cheeks up to the rack under the plank
        A(K.prism_side("mck", F, [(1.43, GUN_Y - .085), (1.74, GUN_Y - .085), (1.90, GUN_Y + .150), (1.90, GUN_Y + .190), (1.80, GUN_Y + .190), (1.71, GUN_Y - .010), (1.62, GUN_Y - .052), (1.43, GUN_Y - .062)], s + q * 1.75 - .004, s + q * 1.75 + .004, gm))
    A(shell("mrk", [(1.795, s - .070, s + .070, GUN_Y + .120, PLANK_Y - .035), (1.830, s - .085, s + .085, GUN_Y + .110, PLANK_Y - .034), (2.080, s - .085, s + .085, GUN_Y + .120, PLANK_Y - .034), (2.110, s - .060, s + .060, GUN_Y + .150, PLANK_Y - .035)], m["olive"], .012))
    A(tube("mpn", [(1.86, GUN_Y + .165, s - .096), (1.86, GUN_Y + .165, s + .096)], .011, m["steel"], 8))
    A(tube("mej", [(1.560, GUN_Y - .02, s + sd * .060), (1.600, GUN_Y - .110, s + sd * .090), (1.640, GUN_Y - .215, s + sd * .105)], .030, st, 8))
    # the feed chute: out of the cabin over the sill, a loop forward and down into the delinker
    p = [D(2.120, 1.330, sd * .400), D(1.930, 1.385, sd * .480), D(1.730, 1.370, sd * .610), D(1.600, 1.250, sd * .730), D(1.545, 1.090, sd * .790), D(1.530, .920, sd * .785), D(1.560, .775, sd * .780)]
    A(*chute(p, .046, st, bk))
    # barrels
    A = lambda *q: b.add("barrels_" + nm, *q)          # noqa: E731
    for k in range(6):
        a = 2 * math.pi * k / 6
        u = Vector((math.cos(a), 0, math.sin(a))) * .0335
        A(K.lathe("bar", [(.0045, .020), (.0052, .0), (.0100, .0), (.0100, .560), (.0125, .575), (.0125, .620)], c(GUN_X + .020) + u, ax, gm, 8, caps=False))
    for t in (.120, .330, .540):
        A(K.lathe("bcl", [(.020, -.008), (.049, -.008), (.051, -.005), (.051, .005), (.049, .008), (.020, .008)], c(GUN_X + t), ax, gm, 18, caps=False))
    A(K.lathe("bce", [(.030, .0), (.049, .0), (.050, .010), (.050, .030)], c(GUN_X + .550), ax, gm, 18, caps=False))
    # the long flash hider: a slotted can round all six muzzles
    b.add("m134_" + nm, K.lathe("fhd", [(.050, -.050), (.056, -.052), (.058, -.045), (.058, .085), (.054, .090), (.051, .085), (.050, -.050)], c(GUN_X), ax, gm, 20, caps=False))
    for k in (-1, 1):          # its stays back to the housing
        b.add("m134_" + nm, tube("fst", [(GUN_X + .075, GUN_Y + k * .054, s), (1.10, GUN_Y + k * .062, s), (1.402, GUN_Y + k * .066, s)], .0055, gm, 6))
    b.gun_muzzle[nm] = c(GUN_X - .050)
    b.gun_axis[nm] = c(1.10)


def chute(p, w, mat, dark):
    """Linked feed chute along p: flat plates edge to edge, dark behind the gaps."""
    path = [p[0]]
    for i in range(len(p) - 1):
        a, c = p[max(i - 1, 0)], p[min(i + 2, len(p) - 1)]
        for t in (1 / 3, 2 / 3, 1):
            q = .5 * ((2 * p[i]) + (p[i + 1] - a) * t + (2 * a - 5 * p[i] + 4 * p[i + 1] - c) * t * t + (3 * p[i] - a - 3 * p[i + 1] + c) * t ** 3)
            path.append(q)
    out = [S.tube("chd", path, w * .62, 6, dark, True)]
    ln = [0.0]
    for i in range(len(path) - 1):
        ln.append(ln[-1] + (path[i + 1] - path[i]).length)
    n = int(ln[-1] / .026)
    for k in range(n):
        t = (k + .5) * ln[-1] / n
        i = max(j for j in range(len(ln) - 1) if ln[j] <= t)
        q = path[i].lerp(path[i + 1], (t - ln[i]) / (ln[i + 1] - ln[i]))
        d = (path[i + 1] - path[i]).normalized()
        u = Vector((0, 1, 0)) - d * d.y
        u = u.normalized() if u.length > .1 else Vector((0, 0, 1))
        v = d.cross(u)
        vs = [q + d * (e * .010) + u * (a * w) + v * (c * w * .44) for e in (-1, 1) for a, c in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        ob = S.mesh_object("chl", vs, [(0, 1, 2, 3), (4, 5, 6, 7)] + [(j, (j + 1) % 4, 4 + (j + 1) % 4, 4 + j) for j in range(4)], mat, False)
        S.fix_normals(ob)
        out.append(ob)
    return out


def rocket_pod(b, sd, nm):
    """M260: seven tubes in a plain can, white-ringed face."""
    m = b.m
    s = sd * RP_S
    r, L = .124, 1.600
    A = lambda *q: b.add("pod_" + nm, *q)          # noqa: E731
    c = D(RP_X, RP_Y, s)
    A(K.lathe("pod", [(r * .97, .0), (r, .010), (r, L - .012), (r * .97, L)], c, AFT, m["olive"], 26, caps=False))
    for x in (.10, .52, .78, L - .10):
        A(K.lathe("pbd", [(r + .0008, -.014), (r + .005, -.011), (r + .005, .011), (r + .0008, .014)], c + AFT * x, AFT, m["steel_d"], 26, caps=False))
    holes = [(0, 0)] + [(.079 * math.sin(math.radians(60 * k)), .079 * math.cos(math.radians(60 * k))) for k in range(6)]
    for xx, ff, mt in ((RP_X + .004, -1, "olive"), (RP_X + L - .004, 1, "steel_d")):
        pl = S.mesh_object("ppl", [D(xx, RP_Y + r * .97 * math.sin(2 * math.pi * i / 26), s + r * .97 * math.cos(2 * math.pi * i / 26)) for i in range(26)], [tuple(range(26))], m[mt], False)
        if pl.data.polygons[0].normal.dot(AFT * ff) < 0:
            pl.data.flip_normals()
        A(pl)
    for yy, ss in holes:
        q = D(RP_X, RP_Y + yy, s + ss)
        A(K.lathe("ptb", [(.0355, 0), (.0385, -.005), (.0385, .02), (.0355, .02), (.0355, .26), (0, .26)], q, AFT, m["black"], 14, caps=False))
        A(K.lathe("prk", [(0, .012), (.008, .020), (.022, .075), (.033, .16), (.033, .26)], q, AFT, m["round"], 10, caps=False))
        A(K.lathe("ptr", [(.036, .010), (.036, -.004), (.028, -.004), (.026, .008), (0, .008)], q + AFT * (L + .001), F.dir(-1, 0), m["black"], 10, caps=False))
    # ejector rack hung off the plank's end, sway braces
    top = RP_Y + r
    A(shell("rck", [(1.760, s - .026, s + .026, top + .012, PLANK_Y - .036), (1.795, s - .036, s + .036, top + .008, PLANK_Y - .035), (2.125, s - .036, s + .036, top + .008, PLANK_Y - .035), (2.160, s - .026, s + .026, top + .012, PLANK_Y - .036)], m["olive"], .010))
    for x in (1.830, 2.090):
        A(box("lug", (x, top + .006, s), (.030, .020, .012), m["steel"], .003))
        for q in (-1, 1):
            A(tube("swy", [(x, top + .055, s + q * .030), (x, top + .040, s + q * .072), (x, RP_Y + .098, s + q * .080)], .007, m["steel"], 6))
    A(tube("pcb", [(1.90, PLANK_Y - .04, s - sd * .05), (1.86, top + .05, s - sd * .10), (1.80, RP_Y + .06, s - sd * .112)], .008, m["black"], 6))


# --- the troop carrier's group ------------------------------------------------------------------------------------
BENCH_Y, BENCH_X, BENCH_S = .800, (1.060, 2.820), (.665, 1.075)
ROPE = (1.850, 2.030, 1.220)


def build_benches(b):
    """The planks the men ride on, and the bars overhead that the fast ropes hang from."""
    m = b.m
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    x0, x1 = BENCH_X
    s1 = BENCH_S[1]
    # the plank follows the hull inboard: straight outer edge, inner edge a finger off the skin
    n = 14
    vs, fs = [], []
    for y in (BENCH_Y - .032, BENCH_Y):
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            vs += [D(x, y, POD.half(x, BENCH_Y - .02) + .012), D(x, y, s1 - (.05 if i in (0, n) else 0))]
    q = 2 * (n + 1)
    for i in range(n):
        a = 2 * i
        fs += [(a, a + 2, a + 3, a + 1), (q + a, q + a + 1, q + a + 3, q + a + 2), (a, q + a, q + a + 2, a + 2), (a + 1, a + 3, q + a + 3, q + a + 1)]
    fs += [(0, 1, q + 1, q), (q - 2, q + q - 2, q + q - 1, q - 1)]
    pl = S.mesh_object("bpl", vs, fs, m["bench"], False)
    S.fix_normals(pl)
    A(pl)
    A(tube("bed", [(x0 + .02, BENCH_Y - .016, s1 - .05), (x0 + .13, BENCH_Y - .016, s1 + .002), (x1 - .13, BENCH_Y - .016, s1 + .002), (x1 - .02, BENCH_Y - .016, s1 - .05)], .019, m["gear"], 8))
    for k in range(3):          # non-slip strips
        A(box("bns", (1.36 + .58 * k, BENCH_Y + .001, .90), (.46, .003, .22), m["black"]))
    for x in (1.42, 1.86, 2.36):          # arms beneath and their struts to the hull
        w = POD.half(x, BENCH_Y - .05)
        A(tube("bar", [(x, BENCH_Y - .050, w - .015), (x, BENCH_Y - .050, s1 - .02)], .018, m["gear"], 8))
        A(tube("bst", [(x, .565, POD.half(x, .565) - .012), (x, BENCH_Y - .055, s1 - .13)], .014, m["gear"], 8))
        A(box("bbk", (x, BENCH_Y - .050, w + .004), (.075, .070, .024), m["steel_d"], .006), box("bbl", (x, .568, POD.half(x, .568) + .002), (.060, .050, .024), m["steel_d"], .006))
    # snap links where the men hook on
    for x in (1.10, 1.66, 2.24, 2.76):
        A(tube("lnk", [(x + .016 * math.cos(a), BENCH_Y - .062 + .024 * math.sin(a), s1 - .015) for a in [i * math.pi / 4 for i in range(9)]], .0045, m["steel"], 5))
    # rope bar: out from the roof over the rear door, braced to both door posts
    x, y, s = ROPE
    r0 = roof(x, .40)
    A(tube("rbt", [(x, r0 + .015, .40), (x, y + .008, .62), (x, y, s)], .021, m["gear"], 9), box("rbf", (x, r0 + .010, .40), (.12, .030, .10), m["steel_d"], .008))
    for xx, yy in ((1.555, 1.360), (2.460, 1.560)):
        A(tube("rbs", [on(xx, yy, 1, -.005), (x + (.05 if xx > x else -.05), y - .015, s - .03)], .018, m["gear"], 9), box("rbp", on(xx, yy, 1, .006), (.070, .085, .022), m["steel_d"], .006))
    A(shell("rbh", [(x - .075, s - .045, s + .040, y - .055, y + .040), (x - .055, s - .055, s + .055, y - .070, y + .050), (x + .055, s - .055, s + .055, y - .070, y + .050), (x + .075, s - .045, s + .040, y - .055, y + .040)], m["olive"], .015))
    A(tube("rbr", [(x + .030 * math.cos(a), y - .092 + .030 * math.sin(a), s) for a in [i * math.pi / 5 for i in range(11)]], .008, m["steel"], 6))
    A(tube("rbc", [(x + .02, r0 + .01, .46), (x + .04, y - .03, .75), (x + .03, y - .012, 1.02), (x + .02, y + .02, s - .04)], .006, m["black"], 5))
    o.mirror_add(b, "bench", parts)


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN = 4.165


def slab(name, R, pts, z0, z1, mat):
    """A plate cut to an outline [(r, t)] in the plane of the rotor, z0 to z1."""
    n = len(pts)
    vs = [R(r, t, z) for z in (z0, z1) for r, t in pts]
    ob = S.mesh_object(name, vs, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], mat, False)
    S.fix_normals(ob)
    return ob


def build_rotors(b):
    main_rotor(b)
    tail_rotor(b)


def main_rotor(b):
    """The 500's head: a hub plate under a black dome, five pitch housings with a horn, a pair of blade pins and
    an elastomeric damper lying beside each root. It turns anticlockwise seen from above."""
    m = b.m
    dk, st, od = m["hub"], m["steel"], m["steel_d"]
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    H, up = HUB, UP
    A(K.lathe("dome", [(.050, .050), (.190, .045), (.236, .032), (.240, .040), (.232, .052), (.190, .082), (.120, .108), (.052, .118)], H, up, m["dome"], 32, caps=False))
    A(K.lathe("domt", [(.054, .116), (.030, .122), (0, .123)], H, up, m["dome"], 16, caps=False))
    A(K.lathe("hub", [(.060, -.150), (.082, -.140), (.090, -.100), (.118, -.080), (.150, -.060), (.150, -.045), (.110, -.030), (.110, .030), (.150, .034), (.150, .046), (.050, .052)], H, up, dk, 25, caps=False))
    A(K.lathe("swr", [(.085, -.316), (.160, -.316), (.170, -.310), (.170, -.290), (.160, -.284), (.085, -.284)], H, up, dk, 28, caps=False))
    for k in range(5):
        a = math.radians(90 + 72 * k)
        d = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-math.sin(a), math.cos(a), 0))          # leading edge's way, anticlockwise from above
        R = lambda r, q=0.0, z=0.0, d=d, t=t: H + d * r + t * q + up * z                    # noqa: E731
        # pitch housing: a tapering box round the strap pack, rounded into a sleeve, its horn reaching ahead
        secs = [(.130, .052, .036), (.175, .056, .040), (.290, .050, .042), (.330, .046, .046), (.400, .045, .045), (.412, .049, .049), (.424, .045, .045)]
        n = 14
        vs, fs = [], []
        for r, wt, wz in secs:
            for i in range(n):
                g = 2 * math.pi * i / n
                cg, sg = math.cos(g), math.sin(g)
                e = 3.6 if r < .3 else 2.0
                kk = (abs(cg) ** e + abs(sg) ** e) ** (-1 / e)
                vs.append(R(r, wt * kk * cg, wz * kk * sg))
        for j in range(len(secs) - 1):
            fs += [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for i in range(n)]
        fs += [tuple(range(n)), tuple(range((len(secs) - 1) * n, len(secs) * n))]
        hs = S.mesh_object("phs", vs, fs, dk, True)
        S.fix_normals(hs)
        hs.data.set_sharp_from_angle(angle=.6)
        A(hs)
        A(slab("hrn", R, [(.175, .045), (.290, .045), (.275, .095), (.205, .150), (.170, .150)], -.016, .012, dk))
        A(S.tube("plk", [R(.187, .136, -.012), R(.166, .060, -.282)], .0105, 8, dk, True, [.009, .013]))
        A(S.uv_sphere("plu", R(.187, .136, -.004), .019, 8, 6, st))
        A(S.uv_sphere("pll", R(.166, .060, -.290), .019, 8, 6, st))
        A(K.lathe("plt", [(.0145, -.012), (.0145, .012)], R(.177, .10, -.14), (R(.187, .136, -.012) - R(.166, .060, -.282)), m["pred"] if k == 0 else m["white"] if k == 1 else m["green"] if k == 2 else m["blue"] if k == 3 else m["pyel"], 8, caps=False))
        A(slab("swa", R, [(.12, .025), (.185, .035), (.185, .085), (.12, .075)], -.312, -.288, dk))
        # droop stop under the housing, bolts on top
        A(slab("drp", R, [(.10, -.024), (.235, -.020), (.235, .020), (.10, .024)], -.062, -.048, od))
        for q in (.155, .245):
            A(K.lathe("hbt", [(.010, .038), (.010, .050), (0, .051)], R(q, 0, 0), up, st, 8, caps=False))
        # blade fork and its two quick pins
        fk = [(.395, -.050), (.440, -.060), (.515, -.058), (.530, -.030), (.530, .030), (.515, .056), (.440, .056), (.395, .046)]
        A(slab("fku", R, fk, .021, .037, dk))
        A(slab("fkl", R, fk, -.037, -.021, dk))
        for q in (-.032, .030):
            A(K.lathe("bpn", [(0, -.056), (.012, -.054), (.016, -.042), (.016, .042), (.020, .046), (.020, .066), (.012, .074), (0, .075)], R(.485, q), up, st, 10, caps=False))
        A(K.lathe("lmp", [(.013, .06), (.013, .100), (.006, .104), (.004, .145), (0, .146)], R(.485, .030), up, m["pmetal"], 8, caps=False))
        # damper: fat black can behind the root with a coloured band, its link to the blade's trailing side
        c0, c1 = R(.375, -.098, -.006), R(.535, -.092, -.006)
        dd = (c1 - c0).normalized()
        ln = (c1 - c0).length
        A(K.lathe("dmp", [(0, 0), (.030, .001), (.034, .006), (.034, ln - .006), (.030, ln - .001), (.012, ln), (.012, ln + .030), (0, ln + .031)], c0, dd, m["black"], 14, caps=False))
        A(K.lathe("dmb", [(.0346, .012), (.0346, .032)], c0, dd, m["pred"] if k == 0 else m["white"] if k == 1 else m["green"] if k == 2 else m["blue"] if k == 3 else m["pyel"], 14, caps=False))
        A(slab("dml", R, [(.355, -.040), (.392, -.040), (.392, -.120), (.355, -.120)], -.012, .000, dk))
        A(slab("dmk", R, [(.550, -.112), (.586, -.112), (.600, -.040), (.560, -.040)], -.010, .000, st))
        # the blade: cambered look from its twist, doubler plates at the root, swept-off tip cap
        tw = lambda r: math.radians(8.0 - 8.5 * (r - .5) / (R_MAIN - .5))          # noqa: E731

        def bs(r, lead, trail, th, d=d, t=t, R=R):
            q = tw(r)
            z = .013 * max(r - .5, 0) - .0035 * max(r - .5, 0) ** 2
            t_ = t * math.cos(q) + up * math.sin(q)
            c = R(r, 0, z)
            w = d.cross(t_)
            w = w if w.dot(up) > 0 else -w
            return (c + t_ * lead, c - t_ * trail, w, th)
        sec = [bs(.440, .034, .034, .40), bs(.520, .040, .045, .36), bs(.600, .043, .085, .22), bs(.720, .043, .126, .145)] + [bs(r, .043, .128, .135) for r in (1.0, 1.8, 2.6, 3.4, 3.95)] + [bs(4.11, .043, .128, .115), bs(R_MAIN - .010, .040, .126, .070), bs(R_MAIN, .028, .118, .030)]
        A(foil("LB_Blade", sec, m["blade"], 8))
        A(S.tube("bcf", [bs(r, .0438, .12, .1)[0] for r in (.80, 2.2, 4.10)], .0032, 4, st, True))
        for q0, q1 in ((2.95, 3.15),):          # trim tab
            e = [bs(q, .043, .127, .05)[1] for q in (q0, q1)]
            tab = S.mesh_object("tab", [e[0], e[0] - t * .032, e[1] - t * .032, e[1]], [(0, 1, 2, 3)], m["blade"], False)
            S.solidify(tab, .003)
            S.apply_mods(tab)
            A(tab)
        if k in (0,):          # drive scissors
            A(S.tube("sc1", [R(.075, -.030, -.110), R(.190, -.055, -.190)], .013, 6, dk, True))
            A(S.tube("sc2", [R(.190, -.055, -.190), R(.155, -.040, -.292)], .013, 6, dk, True))


def tail_rotor(b):
    """Two teetering pairs crossed at an uneven angle, on the port side."""
    m = b.m
    dk, st = m["hub"], m["steel"]
    A = lambda ob: b.add("trotor", ob)             # noqa: E731
    Z = F.dir(0, 0, -1)          # out to port
    A(K.lathe("trs", [(.036, -.100), (.036, .045), (.024, .060), (.024, .085), (0, .088)], TROT, Z, st, 14, caps=False))
    A(K.lathe("trw", [(.040, -.085), (.075, -.085), (.082, -.078), (.082, -.062), (.040, -.058)], TROT, Z, dk, 18, caps=False))
    for j, (a0, off) in enumerate(((35, -.022), (110, .030))):
        for k in range(2):
            a = math.radians(a0 + 180 * k)
            u = F.dir(math.cos(a), math.sin(a))
            t = Z.cross(u)
            R = lambda r, q=0.0, z=0.0, u=u, t=t, off=off: TROT + u * r + t * q + Z * (z + off)                    # noqa: E731
            A(slab("trk", R, [(0, -.040), (.090, -.036), (.150, -.030), (.150, .030), (.090, .036), (0, .040)], -.016, .016, dk))
            A(S.tube("trg", [R(.130), R(.200), R(.235)], .024, 12, dk, True, [.027, .025, .022]))
            A(slab("trh", R, [(.150, .020), (.200, .020), (.190, .072), (.160, .072)], -.008, .008, dk))
            A(S.tube("trl", [R(.175, .064, 0), TROT + u * .070 + t * .040 + Z * -.070], .007, 6, st, True))

            def bs(r, w, tw, th, u=u, t=t, off=off):
                q = math.radians(tw)
                c = t * math.cos(q) + Z * math.sin(q)
                return (TROT + u * r + Z * off + c * w * .30, TROT + u * r + Z * off - c * w * .70, u.cross(c), th)
            A(foil("LB_TBlade", [bs(.200, .060, 12, .45), bs(.245, .090, 12, .24), bs(.290, .125, 11, .15), bs(.50, .125, 9, .13), bs(.710, .125, 7, .12), bs(.728, .118, 7, .05)], m["blade"], 6))

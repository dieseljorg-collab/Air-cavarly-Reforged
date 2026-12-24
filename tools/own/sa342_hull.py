"""SA 342M Gazelle outside, our own model, measured off the two-sided drawing of a military SA 342 (155.8 px/m)
with widths from the three-view, and the details from photos of French, Cypriot and Emirati machines.

Drawing frame: x aft of the nose tip, y above the ground line, s starboard, metres. The model's origin is on
the ground under the mast."""
import math

import bpy
from mathutils import Matrix, Vector

import heli_lib as S
import mil_lib as K
import own_lib as O

F = K.Frame(2.80, 0.0, 0.0)
D = F.D
UP = F.dir(0, 1)
HUB = D(2.80, 2.790)
FAN_X, FAN_Y, FAN_R = 8.615, 1.725, .355
FAN = D(FAN_X, FAN_Y, 0)
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build
FLOOR = .585
FL = lambda x: FLOOR          # noqa: E731

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom: one skin from the glass nose to the fan's duct
POD = K.Loft([
    (-.004, .925, .950, .975, .030, 2.0, 2.0),
    (0.000, .880, .950, 1.020, .090, 2.0, 2.0),
    (0.020, .815, .950, 1.090, .180, 2.05, 2.05),
    (0.050, .765, .950, 1.145, .275, 2.1, 2.1),
    (0.100, .712, .950, 1.215, .380, 2.15, 2.15),
    (0.200, .650, .950, 1.322, .505, 2.2, 2.2),
    (0.300, .604, .950, 1.412, .580, 2.2, 2.3),
    (0.400, .570, .950, 1.492, .625, 2.2, 2.35),
    (0.500, .540, .950, 1.560, .655, 2.2, 2.4),
    (0.600, .513, .950, 1.622, .678, 2.2, 2.5),
    (0.700, .490, .952, 1.675, .695, 2.25, 2.55),
    (0.800, .473, .955, 1.718, .708, 2.3, 2.6),
    (0.900, .458, .960, 1.752, .717, 2.35, 2.7),
    (1.000, .445, .965, 1.782, .725, 2.4, 2.75),
    (1.200, .427, .970, 1.815, .734, 2.5, 2.8),
    (1.500, .411, .975, 1.835, .737, 2.6, 2.85),
    (1.800, .405, .980, 1.842, .735, 2.65, 2.85),
    (2.100, .408, .985, 1.838, .728, 2.7, 2.85),
    (2.400, .420, .990, 1.812, .712, 2.7, 2.85),
    (2.700, .436, 1.000, 1.765, .685, 2.7, 2.8),
    (3.000, .456, 1.005, 1.705, .640, 2.75, 2.75),
    (3.300, .485, 1.015, 1.640, .575, 2.8, 2.7),
    (3.600, .527, 1.030, 1.572, .505, 2.8, 2.6),
    (3.850, .590, 1.060, 1.515, .450, 2.7, 2.5),
    (4.050, .675, 1.090, 1.475, .410, 2.6, 2.4),
    (4.240, .765, 1.120, 1.450, .375, 2.4, 2.3),
    (4.400, .795, 1.135, 1.462, .358, 2.35, 2.25),
    (4.800, .855, 1.180, 1.495, .325, 2.3, 2.2),
    (5.400, .942, 1.230, 1.515, .290, 2.25, 2.2),
    (6.000, 1.030, 1.290, 1.545, .260, 2.2, 2.2),
    (6.600, 1.123, 1.355, 1.575, .232, 2.2, 2.2),
    (7.200, 1.212, 1.415, 1.603, .205, 2.2, 2.2),
    (7.700, 1.287, 1.460, 1.622, .182, 2.2, 2.2),
    (8.000, 1.325, 1.475, 1.630, .165, 2.2, 2.2),
    (8.200, 1.350, 1.480, 1.625, .140, 2.2, 2.2),
])


def foil(name, secs, mat, n=8):
    """K.foil with each section's thickness as a share of its chord."""
    return K.foil(name, [(a, b, u, r * (Vector(b) - Vector(a)).length) for a, b, u, r in secs], mat, n)


CAB_X1 = 2.560                                 # the bulkhead behind the bench


class Core(K.Loft):
    """The room inside: the skin drawn in by 3.5 cm, cut off flat at the floor; ahead of the panel the floor
    ends and the room goes on down to the glass under the pedals."""

    def __init__(self):
        super().__init__([r for r in POD.st if .04 < r[0] < 2.8], .035)

    def low(self, x):
        t = min(max((x - .70) / .06, 0), 1)
        yb = K.Loft.sec(self, x)[0]
        return yb + (max(FLOOR, yb) - yb) * t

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
FAIR = K.Loft([                               # the gearbox cowl, round-shouldered and blunt in front
    (2.322, 1.62, 1.80, 1.98, .200, 2.6, 2.0), (2.334, 1.58, 1.80, 2.048, .262, 2.8, 2.0), (2.365, 1.55, 1.80, 2.095, .302, 3.0, 2.0), (2.420, 1.50, 1.80, 2.120, .325, 3.2, 2.0), (2.60, 1.48, 1.78, 2.130, .340, 3.3, 2.0),
    (3.00, 1.44, 1.76, 2.128, .342, 3.3, 2.0), (3.25, 1.42, 1.75, 2.108, .335, 3.2, 2.0), (3.40, 1.42, 1.75, 2.078, .322, 3.0, 2.0), (3.445, 1.42, 1.75, 2.050, .305, 2.8, 2.0), (3.462, 1.44, 1.75, 2.015, .280, 2.6, 2.0)])
ENG = K.Loft([                                # the Astazou's cowl
    (3.872, 1.520, 1.840, 2.120, .285, 2.2, 2.2), (3.885, 1.495, 1.840, 2.150, .312, 2.3, 2.3), (3.930, 1.470, 1.840, 2.165, .328, 2.4, 2.4), (4.080, 1.445, 1.840, 2.172, .334, 2.4, 2.4), (4.190, 1.440, 1.850, 2.168, .326, 2.4, 2.3),
    (4.300, 1.545, 1.880, 2.156, .296, 2.3, 2.2), (4.420, 1.705, 1.930, 2.134, .240, 2.2, 2.1), (4.520, 1.825, 1.968, 2.108, .180, 2.1, 2.0), (4.555, 1.855, 1.980, 2.100, .135, 2.0, 2.0)])
o = O.Own(F, POD, "SA342", 26)
on, panel_on, side_cut, rings, frame_line, belly, roof = o.on, o.panel_on, o.side_cut, o.rings, o.frame_line, o.belly, o.roof
N = 26

# --- openings ------------------------------------------------------------------------------------
WS = [(-.10, .760), (.055, .742), (.20, .690), (.42, .622), (.655, .566), (.715, .760), (.783, .955), (.884, 1.255), (.970, 1.530), (1.034, 1.735), (1.050, 1.95), (-.10, 1.95)]
POST = .020                                    # half the windscreen's middle post
CAP = (.125, 1.262, .34)                       # the solid nose cap round the lamp: half width, top, how far aft
DOOR = [(.842, .772), (.930, 1.205), (1.066, 1.690), (1.100, 1.744), (1.300, 1.772), (1.600, 1.786), (1.900, 1.784), (1.868, 1.250), (1.832, .768)]
W_UP = [(.948, 1.232), (1.074, 1.648), (1.260, 1.690), (1.580, 1.716), (1.858, 1.714), (1.822, 1.224)]
W_LO = [(.886, .842), (.936, 1.172), (1.818, 1.160), (1.785, .828)]
RDOOR = [(1.842, .768), (1.878, 1.250), (1.910, 1.784), (2.200, 1.768), (2.392, 1.742), (2.384, .748)]
W_REAR = [(1.938, 1.206), (1.972, 1.706), (2.180, 1.700), (2.334, 1.682), (2.330, 1.202)]
ROOF_W = [(1.165, .055), (1.99, .055), (1.99, .400), (1.165, .400)]


def pod_xs():
    return [-.004, 0, .008, .02, .035, .05, .075, .1, .14, .18, .23, .28, .34, .4, .46, .52, .58, .64, .7, .76, .82, .88, .94, 1.0, 1.06, 1.12, 1.2, 1.3, 1.4, 1.5, 1.65, 1.8, 1.95, 2.1, 2.25, 2.4, 2.55, 2.7, 2.85, 3.0, 3.15, 3.3, 3.45, 3.6, 3.73, 3.85, 3.95, 4.05, 4.15, 4.24, 4.32, 4.4, 4.6, 4.8, 5.1, 5.4, 6.0, 6.6, 7.2, 7.45, 7.7, 7.85, 8.0, 8.1, 8.2]


def core_xs():
    return [.055, .08, .11, .15, .2, .26, .33, .4, .47, .54, .61, .67, .70, .72, .74, .76, .82, .88, .94, 1.0, 1.06, 1.12, 1.2, 1.3, 1.4, 1.5, 1.65, 1.8, 1.95, 2.1, 2.25, 2.4, CAB_X1]


def ws_cut(sd, mat):
    """The windscreen's half: everything the side view shows as glass, less the middle post and nose cap."""
    c = K.prism_side("c", F, K.round_poly(WS, .02), sd * POST, sd * 1.4, mat)
    w, y, x = CAP
    K.boolean(c, K.prism_front("cap", F, K.round_poly([(-w, .5), (w, .5), (w, y), (-w, y)], .04), -.3, x, mat))
    return c


def pane(b, solid, cut, node, sd, inn=.010):
    """Glass in a side window: the hull's own skin inside `cut`, drawn in a little."""
    g = K.copy(solid, "SA_Pane")
    g.data.materials[0] = b.m["glass"]
    K.boolean(g, cut, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    for v in g.data.vertices:
        v.co.x -= sd * inn
    b.add(node, g)


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("SA342_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    for sd, nm in ((1, "R"), (-1, "L")):
        for poly, wins, node in ((DOOR, (W_UP, W_LO), "pdoor_" + nm), (RDOOR, (W_REAR,), "rdoor_" + nm)):
            d = K.copy(outer, "SA342_Door" + node)
            K.boolean(d, side_cut(O.shrink(poly, .0035), sd, edge, .03, .35), 'INTERSECT')
            for w in wins:
                K.boolean(d, side_cut(w, sd, rub, .045, .35))
                pane(b, solid, side_cut(w, sd, rub, .045, .35), node + "_glass", sd)
            b.add(node, d)
            K.boolean(outer, side_cut(poly, sd, edge, .03, .35))
    front = [x for x in ax if x < 1.3]
    for sd in (1, -1):
        q = ws_cut(sd, rub)
        k = K.copy(q, "keep")
        K.boolean(outer, q)
        g = K.skin("SA_Glass", F, K.Loft(POD.st, .008), front, N, m["glass"])
        g.data.materials.append(rub)
        K.boolean(g, k, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
        K.boolean(outer, K.prism_top("c", F, K.round_poly([(x, sd * s) for x, s in ROOF_W], .04), 1.55, 2.2, rub))
    b.add("body", outer)
    trim(b)


def trim(b):
    """Window frames, seals, handles, hinges, the lamp in the nose, wipers."""
    m = b.m
    fr = m["frame"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd, nm in ((1, "R"), (-1, "L")):
        for poly in (W_UP, W_LO):
            b.add("pdoor_" + nm, frame_line("wf", poly, sd, .008, fr, .045, .001))
        b.add("rdoor_" + nm, frame_line("wf", W_REAR, sd, .008, fr, .045, .001))
        # the sliding pane in the front door's window: its two uprights and lower rail
        b.add("pdoor_" + nm, tube("spl", [on(1.375, 1.232, sd, .001), on(1.400, 1.47, sd, .001), on(1.430, 1.698, sd, .001)], .008, fr, 5), tube("spl2", [on(1.33, 1.60, sd, -.004), on(1.852, 1.60, sd, -.004)], .006, fr, 5))
        b.add("pdoor_" + nm, box("pul", on(1.445, 1.42, sd, .003), (.018, .06, .012), m["black"], .003))
        # windscreen: the post down the middle, the frame along the solid belly, the arch at its aft edge
        e = [q for q in K.round_poly(WS, .02) if .06 < q[0] < 1.050 and q[1] < 1.76]
        B(tube("wsf", [on(x, y, sd, .001) for x, y in e] + [(1.040, roof(1.040, s) + .001, sd * s) for s in (.36, .26, .16, .08, 0)], .010, fr, 5))
        w, y1, x1 = CAP
        nx = lambda s, y: o.nose_x(sd * s, y, 1.1)          # noqa: E731
        B(tube("cpf", [(nx(w, y) - .001, y, sd * w) for y in (.752, .82, .90, .98, 1.06, 1.14, 1.20)] + [(nx(w - .012, 1.240) - .001, 1.240, sd * (w - .012)), (nx(w - .04, y1) - .001, y1, sd * (w - .04)), (nx(.02, y1) - .001, y1, sd * .02)], .007, fr, 5))
        # wiper: spindle at the nose cap's top corner, arm and blade lying on the glass
        q = (nx(.09, 1.30) - .010, 1.30, sd * .09)
        B(K.lathe("wpv", [(.018, -.03), (.018, .012), (.010, .020), (0, .020)], D(*q), F.dir(-.75, .66), m["black"], 9, caps=False))
        B(tube("wip", [(q[0] - .012, q[1] + .006, q[2]), (nx(.19, 1.36) - .024, 1.36, sd * .19), (nx(.27, 1.41) - .020, 1.41, sd * .27)], .006, m["black"], 5))
        B(tube("wbl", [(nx(s, y) - .011, y, sd * s) for s, y in ((.195, 1.305), (.27, 1.41), (.335, 1.505))], .005, m["rubber"], 4))
        # handles and hinges: the front door on its leading edge, the rear one on its trailing edge
        for y in (.86, 1.17):
            x = .852 + (y - .772) * .203
            B(tube("phg", [on(x - .045, y, sd, .008), on(x + .050, y, sd, .008)], .010, m["steel_d"], 6))
        for y in (.850, 1.560):
            B(tube("rhg", [on(2.330, y, sd, .008), on(2.445, y, sd, .008)], .011, m["steel_d"], 6))
        b.add("pdoor_" + nm, box("phd", on(1.735, 1.192, sd, .009), (.085, .020, .012), m["black"], .003), tube("phl", [on(1.70, 1.192, sd, .010), on(1.705, 1.192, sd, .030), on(1.775, 1.190, sd, .030)], .006, m["pmetal"], 5))
        b.add("rdoor_" + nm, tube("rhd", [on(1.925, 1.02, sd, 0), on(1.925, 1.02, sd, .026), on(1.927, 1.11, sd, .026), on(1.927, 1.11, sd, 0)], .006, m["pmetal"], 5))
    # landing lamp under its hood on the nose cap
    B(K.lathe("nlh", [(.074, .085), (.080, .010), (.082, -.012), (.074, -.016), (.066, -.004), (.058, .018), (0, .026)], D(-.005, 1.190), F.dir(1, .30), m["sand"], 20, caps=False))
    B(K.lathe("nll", [(.064, .004), (.045, -.006), (0, -.012)], D(-.005, 1.190), F.dir(1, .30), m["lamp"], 18, caps=False))
    B(tube("nlb", [(.085, 1.15, 0), (.14, 1.12, 0)], .045, m["sand"], 8))


def faceted(name, secs, y, s, mat):
    """An eight-sided box along x: sections (x, half width, bottom, top, corner), heights from y."""
    vs, fs = [], []
    for x, w, y0, y1, c in secs:
        vs += [D(x, y + v, s + u) for u, v in ((-w + c, y0), (w - c, y0), (w, y0 + c), (w, y1 - c), (w - c, y1), (-w + c, y1), (-w, y1 - c), (-w, y0 + c))]
    for k in range(len(secs) - 1):
        fs += [(k * 8 + i, k * 8 + (i + 1) % 8, k * 8 + 8 + (i + 1) % 8, k * 8 + 8 + i) for i in range(8)]
    fs += [tuple(range(8)), tuple(range(len(secs) * 8 - 8, len(secs) * 8))]
    ob = S.mesh_object(name, vs, fs, mat, False)
    S.fix_normals(ob)
    return ob


# --- roof: glass box, sight, cowls, engine ------------------------------------------------------------------
SIGHT = (1.52, 2.240, -.20)                      # middle of the camera box on the roof


def build_top(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    fr = m["frame"]
    # the raised roof light the sight's mounted on: glass walls between frames, solid lid
    ring0 = [(1.105, .30), (1.120, .400), (1.20, .468), (1.55, .490), (1.92, .470), (2.07, .400), (2.095, .28)]
    ring1 = [(1.235, .24), (1.245, .320), (1.30, .375), (1.55, .392), (1.86, .380), (1.975, .325), (1.995, .22)]
    full = lambda r: r + [(x, -s) for x, s in reversed(r)]          # noqa: E731
    lo = [(x, roof(x, s) - .006, s) for x, s in full(ring0)]
    hi = [(x, 1.982, s) for x, s in full(ring1)]
    n = len(lo)
    g = S.mesh_object("SA_RoofGlass", [D(*p) for p in lo + hi], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m["glass"], False)
    S.fix_normals(g)
    b.add("glass", g)
    lid = S.mesh_object("SA342_Lid", [D(x, 1.976, s * 1.03) for x, y, s in hi] + [D(x, 1.996, s * 1.03) for x, y, s in hi] + [D(1.62 + (x - 1.62) * .95, 2.006, s * .95) for x, y, s in hi], [tuple(range(n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [(n + i, n + (i + 1) % n, 2 * n + (i + 1) % n, 2 * n + i) for i in range(n)] + [tuple(range(2 * n, 3 * n))], m["skin"], False)
    S.fix_normals(lid)
    B(lid)
    B(tube("rlf", [(x, y + .004, s) for x, y, s in lo + lo[:1]], .011, fr, 5), tube("rlt", [(x, y, s) for x, y, s in hi + hi[:1]], .010, fr, 5))
    for i in (1, 3, 5, n - 6, n - 4, n - 2):
        B(tube("rlp", [lo[i], hi[i]], .011, fr, 5))
    b.add("cabin", *[box("rlb", (x, 1.975, 0), (.035, .022, .74), fr) for x in (1.45, 1.80)])
    # the camera box on the roof light (the "Viviane" of the DCS SA 342M): a turntable, a big faceted box that
    # overhangs it, the day camera's and the thermal camera's windows in its face, lifting eyes
    x, y, s = SIGHT
    B(K.lathe("sgb", [(.205, -.236), (.205, -.210), (.165, -.204), (.165, -.186), (.190, -.182), (.190, -.140), (.150, -.134), (.150, -.090)], D(x + .02, y, s), UP, m["steel_d"], 28, caps=False))
    B(faceted("sgh", [(x - .285, .165, -.075, .118, .035), (x - .270, .180, -.090, .133, .045), (x + .10, .180, -.150, .150, .060), (x + .235, .180, -.120, .150, .060), (x + .300, .150, -.055, .110, .050)], y, s, m["olive"]))
    f = F.dir(-1, 0)
    B(box("sgf", (x - .292, y + .022, s), (.024, .180, .322), m["olive"], .008))          # raised face plate
    for q, r in ((-.075, .066), (.085, .044)):
        B(K.lathe("sgw", [(r + .012, .0), (r + .012, .022), (r, .024), (r, .010), (0, .010)], D(x - .303, y + .022, s + q), f, m["steel_d"], 24, caps=False), K.lathe("sgl", [(r, .011), (r * .6, .017), (0, .019)], D(x - .303, y + .022, s + q), f, m["lens"], 20, caps=False))
    B(box("sgn", (x - .306, y + .085, s + .085), (.006, .022, .060), m["lens"], .002))
    for q in (-1, 1):          # cover plates with their screws, lifting eyes
        B(box("sgp", (x - .06, y + .030, s + q * .181), (.250, .130, .006), m["olive"], .003))
        for u, v in ((-.17, -.02), (-.17, .08), (.05, -.02), (.05, .08)):
            B(K.lathe("sgs", [(.006, 0), (.006, .004), (0, .005)], D(x + u, y + v, s + q * .184), F.dir(0, 0, q), m["steel"], 6, smooth=False, caps=False))
        B(tube("sge", [(x + .03, y + .148, s + q * .09), (x + .03, y + .172, s + q * .09), (x + .07, y + .172, s + q * .09), (x + .07, y + .148, s + q * .09)], .006, m["steel_d"], 5))
    B(tube("sgc", [(x + .28, y - .02, s + .05), (x + .36, y - .08, s + .05), (x + .36, y - .20, s + .05), (x + .34, y - .262, s + .05)], .014, m["black"], 7))
    # cowls
    skn = lambda *q: K.loft_normals(q[0], F, q[1])          # noqa: E731
    cut = K.skin("c", F, K.Loft(POD.st, .012), [q for q in pod_xs() if 1.9 < q < 5.2], N, m["olive"])
    f = K.skin("SA342_Fair", F, FAIR, [2.322, 2.327, 2.334, 2.348, 2.365, 2.39, 2.42, 2.5, 2.6, 2.7, 2.8, 2.9, 3.0, 3.12, 3.25, 3.33, 3.40, 3.425, 3.445, 3.462], 22, m["skin"])
    K.boolean(f, K.copy(cut, "c2"))
    K.boolean(f, S.cylinder("c", D(2.80, 1.98), D(2.80, 2.3), .176, None, 26, m["black"]))
    e = K.skin("SA342_Eng", F, ENG, [3.872, 3.878, 3.885, 3.905, 3.93, 4.0, 4.08, 4.14, 4.19, 4.24, 4.30, 4.36, 4.42, 4.47, 4.52, 4.54, 4.555], 22, m["skin"])
    K.boolean(e, cut)
    for q, lf in ((f, FAIR), (e, ENG)):
        K.loft_normals(q, F, lf)
        B(q)
    # gearbox housing rising out of that hole: a ribbed cone, the swashplate's guide on top
    B(K.lathe("mgb", [(.172, -.70), (.172, -.655), (.150, -.650), (.143, -.60), (.128, -.455), (.140, -.448), (.140, -.425), (.110, -.420), (.074, -.415), (.074, -.33)], HUB, UP, m["steel_d"], 26, caps=False))
    for k in range(8):
        a = math.radians(45 * k + 12)
        u = Vector((math.cos(a), math.sin(a), 0))
        B(S.tube("rib", [HUB + u * .163 + UP * -.655, HUB + u * .136 + UP * -.45], .009, 4, m["steel_d"], True))
    for a in (25, 145, 265):          # servo jacks beside it
        u = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        B(S.tube("srv", [HUB + u * .165 + UP * -.70, HUB + u * .178 + UP * -.52], .024, 9, m["steel_d"], True), S.tube("srr", [HUB + u * .178 + UP * -.52, HUB + u * .180 + UP * -.395], .010, 6, m["steel"], True))
    engine(b)
    boom(b)
    fin(b)


def engine(b):
    """The Astazou in the open: mesh-wrapped intake, the ring of its plenum, its bearers, jet pipe."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    c = lambda x, y=1.905: D(x, y)          # noqa: E731
    ax = F.dir(1, 0)
    B(K.lathe("imn", [(.150, 3.44 - 3.63), (.152, .02)], c(3.63), ax, m["mesh"], 26, caps=False))
    for x in (3.475, 3.53, 3.585):
        B(K.lathe("imr", [(.153, -.006), (.158, -.004), (.158, .004), (.153, .006)], c(x), ax, m["steel_d"], 26, caps=False))
    for k in range(10):
        a = 2 * math.pi * k / 10
        B(S.tube("imb", [D(3.455, 1.905 + .156 * math.sin(a), .156 * math.cos(a)), D(3.635, 1.905 + .156 * math.sin(a), .156 * math.cos(a))], .0045, 4, m["steel_d"], True))
    # plenum: a tall drum, square-shouldered in front, rounding down to the engine cowl behind
    B(rings("SA_Plenum", [(3.628, 1.985, 0, .262, .262), (3.636, 1.985, 0, .288, .288), (3.660, 1.985, 0, .300, .302), (3.720, 1.982, 0, .302, .303), (3.780, 1.968, 0, .300, .290), (3.830, 1.940, 0, .296, .262), (3.866, 1.905, 0, .285, .235), (3.880, 1.88, 0, .262, .225)], m["black_m"], 30, (True, True), 2.05))
    B(K.lathe("plb", [(.303, -.010), (.309, -.007), (.309, .007), (.303, .010)], D(3.695, 1.984), ax, m["steel_d"], 30, caps=False))
    # bearers down to the deck
    B(shell("brd", [(3.40, -.20, .20, 1.52, 1.70), (3.46, -.25, .25, 1.50, 1.745), (3.62, -.25, .25, 1.48, 1.735), (3.84, -.23, .23, 1.46, 1.69)], m["olive"], .03))
    for sd in (1, -1):
        B(tube("bst", [(3.52, 1.56, sd * .34), (3.62, 1.80, sd * .275)], .016, m["steel_d"], 7), tube("bst2", [(3.80, 1.50, sd * .33), (3.72, 1.76, sd * .285)], .016, m["steel_d"], 7), box("bsf", (3.52, roof(3.52, .34) + .008, sd * .34), (.09, .02, .06), m["steel_d"], .004), box("bsf2", (3.80, roof(3.80, .33) + .008, sd * .33), (.09, .02, .06), m["steel_d"], .004))
        # latches and a cooling louvre on the engine cowl
        for x in (3.94, 4.17):
            B(box("lch", (x, 1.92, sd * (ENG.half(x, 1.92) + .003)), (.022, .055, .010), m["steel_d"], .002))
        for i in range(4):
            y = 1.70 + .035 * i
            B(box("lvr", (4.06, y, sd * (ENG.half(4.06, y) + .001)), (.13, .012, .010), m["black"], .002))
    # drain and bleed pipe on the port side, open ended
    B(K.lathe("dmp", [(.026, 0), (.026, .19), (.036, .20), (.036, .222), (.028, .225), (.024, .20), (.022, .05), (0, .05)], D(3.86, 1.822, -.318), F.dir(1, 0, -.18), m["steel_d"], 14, caps=False))
    # jet pipe: collar, open pipe with the cone and its struts inside
    j = F.dir(1, .070).normalized()
    p0 = D(4.545, 1.985)
    B(K.lathe("jcl", [(.122, -.02), (.128, .0), (.128, .055), (.119, .060)], p0, j, m["steel_d"], 26, caps=False))
    B(K.lathe("jet", [(.113, -.06), (.114, .30), (.117, .566), (.120, .572), (.118, .578), (.112, .574), (.108, .30), (.106, .02), (0, .02)], p0, j, m["exhaust"], 28, caps=False))
    B(K.lathe("jcn", [(.052, .02), (.048, .10), (.030, .17), (0, .20)], p0, j, m["pipe"], 14, caps=False))
    for k in range(3):
        a = math.radians(90 + 120 * k)
        u = F.dir(-math.sin(a) * .07, math.sin(a), math.cos(a)).normalized()
        B(foil("jst", [(p0 + j * .05 + u * r, p0 + j * .13 + u * r, j.cross(u), .14) for r in (.045, .108)], m["pipe"], 3))
    # heat shield under it, standing on the boom's root
    B(shell("hsh", [(4.30, -.09, .09, 1.43, 1.60), (4.42, -.085, .085, 1.44, 1.74), (4.56, -.07, .07, 1.455, 1.86), (4.66, -.05, .05, 1.80, 1.868)], m["steel_d"], .02))


def shaft_y(x):
    return 1.558 + (x - 4.5) * .0395


def boom(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    # tail drive shaft in the open along the boom's back, on its bearings
    B(tube("shf", [(4.25, shaft_y(4.25), 0), (7.12, shaft_y(7.12), 0)], .026, m["steel_d"], 12))
    for x in (4.72, 5.38, 6.38, 6.98):
        y0 = roof(x, .0)
        B(box("sbr", (x, (y0 + shaft_y(x)) / 2, 0), (.032, shaft_y(x) - y0 + .03, .075), m["olive"], .006), K.lathe("sbc", [(.030, -.022), (.043, -.020), (.043, .020), (.030, .022)], D(x, shaft_y(x)), F.dir(1, 0), m["olive"], 12, caps=False))
    for x in (5.05, 5.88):
        B(K.lathe("scp", [(.027, -.018), (.036, -.015), (.036, .015), (.027, .018)], D(x, shaft_y(x)), F.dir(1, 0), m["steel"], 10, caps=False))
    # its fairing at the tail
    B(shell("SA342_Spine", [(6.98, -.045, .045, 1.57, 1.655), (7.10, -.075, .075, 1.57, 1.690), (7.45, -.085, .085, 1.58, 1.725), (7.62, -.088, .088, 1.59, 1.760), (7.92, -.088, .088, 1.59, 1.772), (8.14, -.080, .080, 1.60, 1.80)], m["skin"], .035))
    # tailplane with its end plates
    for sd in (1, -1):
        nm = "R" if sd > 0 else "L"
        B(foil("SA342_Elev" + nm, [(D(7.445, 1.445, sd * s), D(7.835, 1.462, sd * s), UP, .125) for s in (.10, .50, .905)], m["skin"], 9))
        plate = [(7.605, 1.762), (7.850, 1.762), (7.822, 1.550), (7.735, 1.062), (7.470, 1.062), (7.405, 1.225), (7.358, 1.385), (7.465, 1.560)]
        q = K.round_poly(plate, .02)
        n = len(q)
        cy = [(7.61 + (x - 7.61) * .965, 1.41 + (y - 1.41) * .965) for x, y in q]
        vs = [D(x, y, sd * (.905 + t)) for t in (-.004, .024) for x, y in q] + [D(x, y, sd * (.905 + t)) for t in (-.012, .032) for x, y in cy]
        fs = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [(i, (i + 1) % n, 2 * n + (i + 1) % n, 2 * n + i) for i in range(n)] + [(n + i, n + (i + 1) % n, 3 * n + (i + 1) % n, 3 * n + i) for i in range(n)] + [tuple(range(2 * n, 3 * n)), tuple(range(3 * n, 4 * n))]
        pl = S.mesh_object("SA342_Plate" + nm, vs, fs, m["skin"], False)
        S.fix_normals(pl)
        B(pl)
        B(tube("elf", [on(7.42, 1.445, sd, .004), on(7.60, 1.462, sd, .012), on(7.84, 1.462, sd, .004)], .014, m["olive"], 5))
        # rod aerials along the boom on their standoffs
        for x, y in ((6.24, 1.312), (6.60, 1.348)):
            B(K.lathe("ras", [(.020, -.01), (.018, .02), (.010, .055), (0, .06)], D(*on(x, y, sd, 0)), F.dir(0, 0, sd), m["olive"], 8, caps=False))
        B(tube("rod", [(6.18, 1.306, sd * (POD.half(6.4, 1.33) + .052)), (6.74, 1.360, sd * (POD.half(6.4, 1.33) + .052))], .010, m["steel_d"], 7))
    # blade fin under the boom, the wire aerial from the belly to the tail
    B(foil("SA342_Keel", [(D(6.235, 1.09), D(6.575, 1.13), F.dir(0, 0, 1), .10), (D(6.330, .650), D(6.550, .650), F.dir(0, 0, 1), .10), (D(6.345, .636), D(6.535, .636), F.dir(0, 0, 1), .05)], m["skin"], 6))
    B(tube("wra", [(3.43, .470, 0), (6.45, .870, .021), (8.32, 1.165, 0)], .0035, m["steel_d"], 4), tube("wrs", [(3.43, belly(3.43) + .02, 0), (3.43, .462, 0)], .009, m["olive"], 6))


def fin(b):
    """Fin, the fan's duct through its foot and the small fin beneath: one thick aerofoil, bored through."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    Z = F.dir(0, 0, 1)
    rows = [(1.185, 8.330, 8.900, .16), (1.215, 8.270, 8.960, .22), (1.255, 8.160, 9.010, .25), (1.310, 7.980, 9.100, .27), (1.400, 7.900, 9.240, .285), (1.480, 7.890, 9.370, .29), (1.560, 7.890, 9.485, .29), (1.640, 7.890, 9.480, .29), (1.720, 7.900, 9.425, .285), (1.800, 7.945, 9.372, .28),
            (1.900, 8.020, 9.310, .27), (2.000, 8.090, 9.248, .25), (2.080, 8.140, 9.205, .225), (2.180, 8.202, 9.214, .195), (2.300, 8.283, 9.226, .17), (2.550, 8.448, 9.254, .135), (2.800, 8.613, 9.282, .110), (3.000, 8.745, 9.306, .092), (3.060, 8.795, 9.314, .085), (3.090, 8.840, 9.318, .070), (3.104, 8.900, 9.316, .030)]
    body = foil("SA342_Fin", [(D(a, y), D(c, y), Z, t / (c - a)) for y, a, c, t in rows], m["skin"], 13)
    K.boolean(body, S.cylinder("c", D(FAN_X, FAN_Y, -.4), D(FAN_X, FAN_Y, .4), FAN_R + .012, None, 48, m["steel_d"]))
    B(body)
    # the duct: rolled lips standing off the skin on both faces, straight wall between
    prof = [(FAN_R + .052, .118), (FAN_R + .050, .148), (FAN_R + .036, .164), (FAN_R + .016, .160), (FAN_R + .004, .138), (FAN_R, .100), (FAN_R, 0), (FAN_R, -.100), (FAN_R + .004, -.138), (FAN_R + .016, -.160), (FAN_R + .036, -.164), (FAN_R + .050, -.148), (FAN_R + .052, -.118)]
    B(K.lathe("duc", prof, FAN, Z, m["sand"], 48, caps=False))
    # stator on the port side: the gearbox pod carried on three struts
    B(K.lathe("fgb", [(0, -.150), (.090, -.146), (.138, -.125), (.152, -.095), (.152, -.030), (.146, -.020), (0, -.020)], FAN, Z, m["steel_d"], 28, caps=False))
    for a in (180, 57, -57):
        u = F.dir(math.cos(math.radians(a)), math.sin(math.radians(a)))
        t = Z.cross(u)
        B(foil("fst", [(FAN + u * r + Z * -.118, FAN + u * r + Z * -.038, t, .42) for r in (.13, FAN_R + .010)], m["steel_d"], 4))
    B(foil("SA342_Skeg", [(D(8.250, 1.235), D(8.985, 1.235), Z, .10), (D(8.375, 1.120), D(8.915, 1.120), Z, .09), (D(8.520, .990), D(8.850, 1.020), Z, .07), (D(8.600, .966), D(8.760, .985), Z, .04)], m["skin"], 7))
    # tail lamp and its guard, beacon on the fin, trim along the rudder's trailing edge
    B(K.lathe("tlb", [(.030, -.04), (.032, .010), (.024, .016)], D(9.478, 1.640), F.dir(1, .05), m["steel_d"], 12, caps=False), K.lathe("tll", [(.024, .010), (.020, .040), (0, .052)], D(9.478, 1.640), F.dir(1, .05), m["lamp"], 12, caps=False))
    B(tube("tlg", [(9.43, 1.60, .02), (9.545, 1.570, .012), (9.52, 1.50, 0), (9.40, 1.500, 0)], .007, m["steel_d"], 6))
    B(K.lathe("bcb", [(.044, -.02), (.044, .010), (.036, .018)], D(8.985, 3.100), UP, m["olive"], 14, caps=False), K.lathe("bcn", [(.036, .012), (.034, .070), (.022, .100), (0, .106)], D(8.985, 3.100), UP, m["red_lamp"], 14, caps=False))


# --- skids -----------------------------------------------------------------------------------------------
SKID_S, SKID_R = 1.005, .036
CROSS = (1.902, 3.195)


def build_gear(b):
    m = b.m
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    s, r = SKID_S, SKID_R
    A(tube("skd", [(.905, .225, s), (.985, .185, s), (1.075, .100, s), (1.150, .050, s), (1.235, r, s), (1.9, r, s), (3.2, r, s), (3.60, r + .004, s)], r, m["gear"], 12))
    A(K.lathe("skc", [(0, -.012), (.026, -.010), (r + .003, .008), (r + .003, .055)], D(.905, .225, s), F.dir(.80, -.60), m["steel_d"], 12, caps=False))
    A(K.lathe("ske", [(0, -.012), (.026, -.010), (r + .003, .006), (r + .003, .04)], D(3.60, r + .004, s), F.dir(-1, 0), m["steel_d"], 12, caps=False))
    for x0, x1 in ((1.30, 1.78), (2.25, 2.85)):          # wear strips under, walkway grip on top
        A(box("wst", ((x0 + x1) / 2, .004, s), (x1 - x0, .008, .045), m["steel_d"]), box("wgp", ((x0 + x1) / 2, 2 * r + .0005, s), (x1 - x0, .004, .040), m["black"]))
    for x in CROSS:
        # the leg: out of the belly's side, bowed out and down to its shoe
        A(S.tube("leg", [D(x, y, q) for y, q in ((.560, .42), (.585, .56), (.580, .68), (.535, .80), (.440, .895), (.300, .955), (.160, .985), (.070, s))], .040, 12, m["gear"], True, [.042, .042, .040, .038, .036, .034, .034, .036]))
        A(shell("sho", [(x - .105, s - .030, s + .030, .040, .085), (x - .045, s - .040, s + .040, .030, .165), (x + .045, s - .040, s + .040, .030, .165), (x + .105, s - .030, s + .030, .040, .085)], m["gear"], .015))
        A(K.lathe("lgc", [(.044, -.02), (.062, -.012), (.062, .016), (.044, .022)], D(x, .584, POD.half(x, .584) + .004), F.dir(0, .06, 1), m["olive"], 14, caps=False))
    for x in (2.98, 3.40):          # lugs for the ground wheels
        A(box("gwl", (x, .092, s), (.060, .050, .022), m["gear"], .008))
    # the step at the forward leg
    A(tube("stp", [(1.86, .345, .945), (1.72, .345, .945)], .016, m["gear"], 8))
    A(box("stt", (1.74, .350, 1.00), (.13, .020, .13), m["steel_d"], .005))
    o.mirror_add(b, "gear", parts)
    for x in CROSS:
        b.add("gear", tube("crs", [(x, .515, -.46), (x, .505, 0), (x, .515, .46)], .040, m["gear"], 10))


def skin_dir(x, y, sd, e=.03):
    """Square out of the skin at (x, y)."""
    a, c = D(*on(x, y - e, sd)), D(*on(x, y + e, sd))
    p, q = D(*on(x - e, y, sd)), D(*on(x + e, y, sd))
    n = (c - a).cross(q - p).normalized()
    return n if n.x * sd > 0 else -n


def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        lamp = m["red_lamp" if sd < 0 else "green_lamp"]
        p = on(2.455, 1.655, sd, -.006)
        d = F.dir(0, .25, sd)
        B(K.lathe("nvb", [(.032, -.01), (.034, .010), (.026, .016)], D(*p), d, m["olive"], 12, caps=False), K.lathe("nav", [(.024, .008), (.022, .026), (.012, .036), (0, .038)], D(*p), d, lamp, 12, caps=False))
        # access caps on the sides: the big round tank cover, the filler, hand holds
        for x, y, r in ((2.91, 1.335, .165), (2.745, 1.030, .080)):
            B(K.lathe("cap", [(r, -.03), (r, .003), (r * .93, .006)], D(*on(x, y, sd, -.004)), skin_dir(x, y, sd), m["olive"], 28, caps=False))
        B(box("hhd", on(3.480, 1.140, sd, -.004), (.165, .100, .012), m["black"], .006), frame_line("hhf", [(3.395, 1.088), (3.568, 1.088), (3.568, 1.192), (3.395, 1.192)], sd, .008, m["steel_d"], .015, .002))
        B(tube("rgt", [(x, roof(x, .50) + .010, sd * .50) for x in (2.45, 2.75, 3.10)], .007, m["olive"], 5))
    # mesh disc over the oil cooler's outlet, starboard, and the round window of its fan
    p = on(3.94, .985, 1, .002)
    ax = Vector(F.dir(.24, -.10, 1)).normalized()
    B(K.lathe("ocr", [(.205, -.05), (.215, .004), (.200, .016), (.186, .008), (.184, -.01), (0, -.01)], D(*p), ax, m["steel_d"], 30, caps=False), K.lathe("ocm", [(.186, .003), (0, .003)], D(*p), ax, m["mesh"], 30, caps=False))
    # wire cutters over the canopy and under the nose, deflector strip down the post
    blade = lambda name, pts, t: K.prism_side(name, F, pts, -t, t, m["black"])          # noqa: E731
    B(blade("cut", [(.98, roof(.98) - .01), (.90, 1.93), (.83, 2.03), (.86, 2.05), (.955, 1.965), (1.09, 1.86), (1.10, roof(1.1) - .01)], .009))
    B(blade("cut2", [(.455, belly(.455) + .015), (.330, .445), (.220, .372), (.235, .352), (.325, .355), (.400, .425), (.480, .505), (.60, belly(.6) + .012)], .009))
    # pitot under the chin, blade aerials on the belly, search lamp
    B(tube("pit", [(.30, belly(.30, .20) + .01, .20), (.28, .580, .20), (.20, .574, .20), (-.02, .586, .20)], .012, m["steel_d"], 8, [.018, .014, .012, .009]), tube("ptt", [(-.02, .586, .20), (-.080, .589, .20)], .006, m["steel"], 6))
    for x, h in ((.815, .075), (.925, .055)):
        B(foil("bla", [(D(x - .02, belly(x) + .01), D(x + .035, belly(x) + .01), F.dir(0, 0, 1), .3), (D(x - .005, belly(x) - h), D(x + .025, belly(x) - h), F.dir(0, 0, 1), .3)], m["black"], 3))
    B(K.lathe("ll", [(.090, -.02), (.098, .014), (.086, .022), (.080, .006), (0, .001)], D(1.28, belly(1.28), 0), F.dir(-.18, -1), m["lamp"], 20, caps=False))
    B(K.lathe("bbc", [(.044, -.01), (.042, .030), (.028, .048), (0, .052)], D(3.62, belly(3.62), 0), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    B(shell("dop", [(4.42, -.09, .09, .77, .83), (4.47, -.12, .12, .755, .84), (4.80, -.11, .11, .805, .88), (4.86, -.08, .08, .83, .89)], m["olive"], .02))          # Doppler box under the boom's root
    for x, s in ((2.5, .25), (3.1, -.2), (3.75, .12)):
        B(tube("drn", [(x, belly(x, s) + .01, s), (x + .025, belly(x, s) - .045, s)], .007, m["olive"], 5))
    # whip aerials on the boom's flank and VHF blade on its back
    B(foil("vhf", [(D(5.60, 1.500), D(5.80, 1.500), F.dir(0, 0, 1), .10), (D(5.72, 1.80), D(5.84, 1.80), F.dir(0, 0, 1), .10)], m["black"], 4)) if False else None


# --- weapons ------------------------------------------------------------------------------------------------
HOT_S, HOT_Y, HOT_X = (1.000, 1.215), 1.175, (2.445, 3.745)
POD_AT, GUN_AT = (2.480, .800, -1.105), (2.450, .850, 1.105)


def build_weapons(b):
    m = b.m
    # outriggers: a streamlined beam each side out of the bulkhead behind the doors, braced from below
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    for x in (2.80, 3.30):
        w = POD.half(x, .985)
        A(foil("bem", [(D(x - .070, .985, s), D(x + .070, .985, s), UP, .55) for s in (w - .03, .95, 1.29)], m["olive"], 6))
        A(tube("bst", [(x, .660, POD.half(x, .66) - .01), (x, .955, .930)], .017, m["olive"], 8))
        A(box("bpl", (x, .985, w + .002), (.19, .13, .020), m["steel_d"], .006))
    A(tube("btc", [(2.80, .985, 1.300), (3.30, .985, 1.300)], .016, m["olive"], 8))
    o.mirror_add(b, "beam", parts)
    # four HOT in their launch tubes on double cradles
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    x0, x1 = HOT_X
    r = .073
    for s in HOT_S:
        c = D(x0, HOT_Y, s)
        ax = F.dir(1, 0)
        A(K.lathe("hot", [(r, .10), (r, x1 - x0 - .12)], c, ax, m["tube"], 20, caps=False))
        A(K.lathe("hof", [(0, .012), (r * .86, .008), (r * .93, .0), (r * 1.06, .0), (r * 1.09, .012), (r * 1.09, .085), (r, .105)], c, ax, m["blue"], 20, caps=False))
        A(K.lathe("hob", [(r, x1 - x0 - .125), (r * 1.09, x1 - x0 - .11), (r * 1.09, x1 - x0 - .010), (r * 1.02, x1 - x0), (r * .92, x1 - x0), (r * .86, x1 - x0 - .012), (0, x1 - x0 - .010)], c, ax, m["pred"], 20, caps=False))
        for x, mt in ((2.62, "black"), (2.80, "yel"), (3.42, "brown")):          # bands of the round's markings
            A(K.lathe("hbn", [(r + .0008, -.012), (r + .0008, .012)], D(x, HOT_Y, s), ax, m[mt], 20, caps=False))
        for x in (2.80, 3.30):
            A(K.lathe("hcl", [(r + .001, -.024), (r + .009, -.021), (r + .009, .021), (r + .001, .024)], D(x, HOT_Y, s), ax, m["olive"], 20, caps=False))
        A(tube("hcb", [(3.62, HOT_Y - r, s), (3.60, HOT_Y - r - .045, s), (3.36, HOT_Y - r - .050, s)], .008, m["black"], 5))
    sm = sum(HOT_S) / 2
    A(shell("crd", [(2.66, sm - .055, sm + .055, 1.018, 1.075), (2.72, sm - .075, sm + .075, 1.005, 1.088), (3.38, sm - .075, sm + .075, 1.005, 1.088), (3.46, sm - .055, sm + .055, 1.018, 1.075)], m["olive"], .015))
    for x in (2.80, 3.30):
        A(box("crb", (x, 1.085, sm), (.060, .050, .30), m["olive"], .010))
    o.mirror_add(b, "hot", parts)
    rocket_pod(b)
    cannon(b)


def rocket_pod(b):
    """Twelve 68 mm SNEB in a pod under the port beam."""
    m = b.m
    x0, y, s = POD_AT
    r, L = .150, 1.36
    A = lambda ob: b.add("sneb", ob)          # noqa: E731
    ax = F.dir(1, 0)
    A(K.lathe("pod", [(r * .95, .0), (r, .012), (r, L - .20), (r * .93, L - .06), (r * .72, L), (r * .70, L + .001)], D(x0, y, s), ax, m["olive"], 24, caps=False))
    for x in (.36, .92):
        A(K.lathe("pbd", [(r + .001, -.016), (r + .006, -.013), (r + .006, .013), (r + .001, .016)], D(x0 + x, y, s), ax, m["steel_d"], 24, caps=False))
    holes = [(.046 * math.sin(math.radians(120 * k)), .046 * math.cos(math.radians(120 * k))) for k in range(3)] + [(.111 * math.sin(math.radians(40 * k + 20)), .111 * math.cos(math.radians(40 * k + 20))) for k in range(9)]
    for yy, ss in holes:
        A(K.lathe("ptb", [(.0335, 0), (.0362, -.005), (.0362, .03), (.0335, .03), (.0335, .22), (0, .22)], D(x0, y + yy, s + ss), ax, m["black"], 12, caps=False))
        A(K.lathe("prk", [(0, .030), (.010, .040), (.024, .085), (.0315, .14), (.0315, .22)], D(x0, y + yy, s + ss), ax, m["round"], 10, caps=False))
        A(K.lathe("ptr", [(.030, .0), (.030, .012), (.024, .012), (.022, .002), (0, .002)], D(x0 + L - .010, y + yy * .72, s + ss * .72), ax, m["black"], 8, caps=False))
    for xx, q, ff in ((x0 + .008, .95, -1), (x0 + L - .002, .715, 1)):
        pl = S.mesh_object("ppl", [D(xx, y + r * q * math.sin(2 * math.pi * i / 24), s + r * q * math.cos(2 * math.pi * i / 24)) for i in range(24)], [tuple(range(24))], m["olive"], False)
        if pl.data.polygons[0].normal.dot(F.dir(ff, 0)) < 0:
            pl.data.flip_normals()
        A(pl)
    top = y + r
    A(shell("rck", [(2.70, s - .030, s + .030, top - .003, .962), (2.74, s - .038, s + .038, top - .006, .968), (3.36, s - .038, s + .038, top - .006, .968), (3.40, s - .030, s + .030, top - .003, .962)], m["olive"], .012))
    for x in (2.84, 3.26):
        for q in (-1, 1):
            A(tube("swy", [(x, top + .004, s + q * .03), (x, top + .002, s + q * .068), (x, y + .122, s + q * .096)], .007, m["steel"], 6))


def cannon(b):
    """The M621 twenty millimetre under the starboard beam: receiver in its cradle, barrel, feed chute."""
    m = b.m
    x0, y, s = GUN_AT
    A = lambda ob: b.add("gun", ob)          # noqa: E731
    ax = F.dir(1, 0)
    c = D(x0, y, s)
    A(K.lathe("brl", [(.0105, .05), (.0105, .0), (.020, .0), (.024, .010), (.024, .085), (.018, .095), (.0175, .52), (.022, .53), (.026, .80), (.030, .86)], c, ax, m["gunm"], 16, caps=False))
    for k in range(6):          # slots of the muzzle brake
        a = 2 * math.pi * k / 6
        u = Vector((math.cos(a), 0, math.sin(a)))
        A(S.tube("brk", [c + u * .0235 + ax * .025, c + u * .0235 + ax * .070], .0042, 5, m["black"], True))
    A(shell("rcv", [(3.28, s - .050, s + .050, y - .060, y + .055), (3.31, s - .062, s + .062, y - .075, y + .066), (3.78, s - .062, s + .062, y - .075, y + .066), (3.98, s - .048, s + .048, y - .050, y + .050), (4.02, s - .035, s + .035, y - .036, y + .036)], m["gunm"], .014))
    A(K.lathe("spr", [(.034, -.14), (.040, -.13), (.040, .0), (.034, .005)], D(3.28, y, s), ax, m["steel_d"], 16, caps=False))
    A(shell("cdl", [(2.72, s - .034, s + .034, y + .040, .962), (2.76, s - .042, s + .042, y + .034, .968), (3.60, s - .042, s + .042, y + .050, .968), (3.66, s - .030, s + .030, y + .060, .950)], m["olive"], .012))
    A(box("clp", (2.80, y + .010, s), (.05, .085, .075), m["olive"], .010))
    # belt feed out of the cabin's side
    p = [D(3.52, y + .03, s - .05), D(3.52, y + .075, s - .15), D(3.50, .945, s - .30), D(3.48, .950, POD.half(3.48, .95) - .02)]
    A(S.tube("fch", p, .046, 8, m["steel_d"], True))
    for t in range(9):
        q = t / 9
        i = min(int(q * 3), 2)
        w = p[i].lerp(p[i + 1], q * 3 - i)
        d = (p[i + 1] - p[i]).normalized()
        A(K.lathe("fcr", [(.046, -.010), (.052, -.006), (.052, .006), (.046, .010)], w, d, m["steel_d"], 8, caps=False))
    b.gun_muzzle = c


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN = 5.25


def slab(name, R, pts, z0, z1, mat):
    """A plate cut to an outline [(r, t)] in the plane of the rotor, z0 to z1."""
    n = len(pts)
    vs = [R(r, t, z) for z in (z0, z1) for r, t in pts]
    ob = S.mesh_object(name, vs, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], mat, False)
    S.fix_normals(ob)
    return ob


def build_rotors(b):
    main_rotor(b)
    fan(b)


def main_rotor(b):
    """The semi-rigid NAT head: a three-armed star, a sleeve on each arm, two pins a blade, flap restrainers and
    a drag damper between sleeve and star. It turns clockwise seen from above."""
    m = b.m
    up, H = UP, HUB
    dk, st, od = m["hub"], m["steel"], m["steel_d"]
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    A(K.lathe("mast", [(.052, -.46), (.052, -.10), (.082, -.085), (.095, -.060), (.095, .055), (.080, .070), (.045, .078), (.045, .100), (.030, .112), (0, .115)], H, up, st, 20, caps=False))
    A(K.lathe("swr", [(.075, -.385), (.165, -.385), (.176, -.378), (.176, -.352), (.165, -.345), (.075, -.345)], H, up, dk, 28, caps=False))
    for k in range(3):
        a = math.radians(90 + 120 * k)
        d = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((math.sin(a), -math.cos(a), 0))          # the leading edge's way, clockwise from above
        R = lambda r, q=0.0, z=0.0, d=d, t=t: H + d * r + t * q + up * z                    # noqa: E731
        # the star's arm, forked round the flap hinge; the hinge pin lies across it
        A(slab("arm", R, [(.03, -.085), (.17, -.062), (.235, -.055), (.235, .055), (.17, .062), (.03, .085)], .022, .050, dk))
        A(slab("arm2", R, [(.03, -.085), (.17, -.062), (.235, -.055), (.235, .055), (.17, .062), (.03, .085)], -.050, -.022, dk))
        A(K.lathe("fpn", [(0, -.092), (.022, -.090), (.022, -.076), (.030, -.074), (.030, .074), (.022, .076), (.022, .090), (0, .092)], R(.205), t, st, 12, caps=False))
        # sleeve with its bearing housings, the horn on the leading side
        A(S.tube("slv", [R(.18), R(.225), R(.25), R(.40), R(.43), R(.46)], .05, 16, dk, True, [.040, .044, .054, .056, .064, .056]))
        A(K.lathe("slr", [(.055, -.014), (.064, -.010), (.064, .010), (.055, .014)], R(.29), d, st, 16, caps=False))
        A(slab("hrn", R, [(.26, .03), (.38, .03), (.36, .150), (.31, .178), (.265, .160)], -.024, .012, dk))
        A(S.tube("plk", [R(.305, .150, -.020), R(.170, .085, -.340)], .0115, 7, st, True, [.0125, .010]))
        A(S.uv_sphere("plu", R(.305, .150, -.010), .021, 8, 6, dk))
        A(S.uv_sphere("pll", R(.165, .083, -.350), .021, 8, 6, dk))
        A(slab("swa", R, [(.12, .04), (.19, .055), (.19, .108), (.12, .10)], -.378, -.352, dk))
        # blade fork: two plates, two pins, the damper behind
        fk = [(.43, -.052), (.52, -.075), (.70, -.080), (.735, -.050), (.735, .050), (.70, .080), (.52, .075), (.43, .052)]
        A(slab("frk", R, fk, .026, .046, dk))
        A(slab("frk2", R, fk, -.046, -.026, dk))
        for q in (-.042, .042):
            A(K.lathe("bpn", [(0, -.066), (.017, -.064), (.022, -.050), (.022, .050), (.017, .060), (.012, .074), (0, .075)], R(.66, q), up, st, 10, caps=False))
        A(S.tube("dmp", [R(.25, -.095, .0), R(.40, -.115, .0)], .023, 9, dk, True))
        A(S.tube("dmr", [R(.40, -.115, 0), R(.55, -.090, 0)], .010, 6, st, True))
        A(slab("dml", R, [(.225, -.045), (.275, -.045), (.275, -.110), (.235, -.110)], -.010, .010, dk))
        # droop stop under the sleeve
        A(slab("drp", R, [(.08, -.022), (.27, -.018), (.27, .018), (.08, .022)], -.078, -.062, dk))
        tw = lambda r: math.radians(6.5 - 7.5 * (r - .8) / (R_MAIN - .8))          # noqa: E731

        def bs(r, lead, trail, th, d=d, t=t, R=R):
            q = tw(r)
            z = .012 * max(r - .8, 0)
            t_ = t * math.cos(q) + up * math.sin(q)
            c = R(r, 0, z)
            n = d.cross(t_)
            n = n if n.dot(up) > 0 else -n
            return (c + t_ * lead, c - t_ * trail, n, th)
        sec = [bs(.60, .062, .066, .32), bs(.74, .064, .080, .30), bs(.92, .070, .150, .20), bs(1.10, .075, .212, .145), bs(1.28, .075, .225, .125)] + [bs(r, .075, .225, .118) for r in (2.0, 3.0, 4.0, 4.8)] + [bs(5.15, .075, .225, .105), bs(R_MAIN - .015, .072, .222, .075), bs(R_MAIN, .055, .205, .030)]
        A(foil("SA_Blade", sec, m["blade"], 8))
        A(S.tube("bcf", [bs(r, .0765, .22, .1)[0] for r in (1.3, 3.0, 5.2)], .0042, 4, st, True))          # steel strip on the leading edge
        e = [bs(q, .075, .224, .05)[1] for q in (3.80, 4.10)]
        tab = S.mesh_object("tab", [e[0], e[0] - t * .045, e[1] - t * .045, e[1]], [(0, 1, 2, 3)], m["blade"], False)
        S.solidify(tab, .004)
        S.apply_mods(tab)
        A(tab)
        # drive scissors to the turning ring
        if k == 0:
            A(S.tube("sc1", [R(.08, -.03, -.13), R(.175, -.03, -.24)], .013, 6, dk, True))
            A(S.tube("sc2", [R(.175, -.03, -.24), R(.150, -.03, -.355)], .013, 6, dk, True))
    # what does not turn: the lower ring
    b.add("top", K.lathe("swf", [(.080, -.432), (.158, -.432), (.186, -.424), (.186, -.398), (.170, -.392), (.080, -.392)], H, up, od, 28, caps=False))


def fan(b):
    """The fenestron: thirteen blades on a drum, uneven spacing left to the real one."""
    m = b.m
    Z = F.dir(0, 0, 1)
    A = lambda ob: b.add("fan", ob)             # noqa: E731
    A(K.lathe("fhb", [(0, .112), (.060, .110), (.105, .092), (.140, .055), (.150, .030), (.150, -.012), (0, -.012)], FAN, Z, m["hub"], 28, caps=False))
    A(K.lathe("fhc", [(0, .124), (.030, .122), (.036, .108)], FAN, Z, m["steel"], 12, caps=False))
    for k in range(13):
        a = 2 * math.pi * k / 13
        u = F.dir(math.cos(a), math.sin(a))
        t = Z.cross(u)

        def bs(r, w, tw, th):
            q = math.radians(tw)
            c = t * math.cos(q) + Z * math.sin(q)
            return (FAN + u * r + Z * .022 + c * w * .4, FAN + u * r + Z * .022 - c * w * .6, u.cross(c), th)
        A(foil("fbl", [bs(.135, .040, 38, .30), bs(.165, .052, 34, .20), bs(.24, .054, 28, .15), bs(FAN_R - .012, .054, 21, .11)], m["fanb"], 4))

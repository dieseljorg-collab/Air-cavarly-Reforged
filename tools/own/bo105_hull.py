"""Bo 105 PAH-1 outside, our own model, measured off side and front photos of Bundeswehr machines, scaled by the
published sizes (rotor 9.84 m, fuselage 8.56 m, height 3.00 m) and by NASA's table of where the rotors and the
tailplane sit.

Drawing frame: x aft of the nose tip, y above the ground line, s starboard, metres. The model's origin is on
the ground under the mast."""
import math

from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O

HUB_X, HUB_Y = 2.520, 2.820
F = K.Frame(HUB_X, 0.0, 0.0)
D = F.D
UP = F.dir(0, 1)
MAST = F.dir(-math.sin(math.radians(3)), math.cos(math.radians(3))).normalized()          # tilted 3 degrees forward
HUB = D(HUB_X, HUB_Y)
TR_X, TR_Y, TR_S, TR_R = 8.510, 3.010, -.3175, .950
TR_HUB = D(TR_X, TR_Y, TR_S)
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build
FLOOR = .660
N = 26

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([
    (0.000, 1.040, 1.170, 1.225, .100, 2.0, 2.0),
    (0.020, .940, 1.170, 1.275, .200, 2.05, 2.05),
    (0.050, .830, 1.170, 1.335, .300, 2.1, 2.1),
    (0.100, .735, 1.170, 1.415, .405, 2.1, 2.15),
    (0.200, .635, 1.170, 1.535, .525, 2.15, 2.2),
    (0.350, .545, 1.170, 1.660, .630, 2.2, 2.2),
    (0.500, .480, 1.170, 1.750, .695, 2.25, 2.25),
    (0.700, .427, 1.170, 1.850, .745, 2.3, 2.3),
    (0.900, .397, 1.175, 1.932, .770, 2.4, 2.35),
    (1.100, .382, 1.180, 1.985, .782, 2.5, 2.4),
    (1.400, .373, 1.190, 2.030, .790, 2.6, 2.4),
    (1.800, .370, 1.200, 2.050, .790, 2.7, 2.4),
    (2.400, .370, 1.200, 2.055, .790, 2.7, 2.4),
    (3.000, .373, 1.200, 2.055, .788, 2.7, 2.4),
    (3.300, .382, 1.195, 2.045, .780, 2.65, 2.4),
    (3.500, .402, 1.185, 2.010, .765, 2.6, 2.35),
    (3.670, .435, 1.170, 1.930, .735, 2.5, 2.3),
    (3.850, .505, 1.150, 1.800, .665, 2.35, 2.2),
    (4.000, .605, 1.130, 1.665, .565, 2.2, 2.1),
    (4.100, .715, 1.115, 1.560, .460, 2.1, 2.1),
    (4.180, .845, 1.105, 1.440, .330, 2.0, 2.0),
    (4.230, .960, 1.105, 1.320, .200, 2.0, 2.0),
    (4.250, 1.060, 1.110, 1.170, .070, 2.0, 2.0)])
# the engine deck running out into the tail boom, over the clamshell doors
BOOM = K.Loft([
    (3.050, 1.420, 1.740, 2.030, .590, 2.4, 2.2), (3.450, 1.440, 1.760, 2.060, .672, 2.5, 2.2), (3.700, 1.460, 1.760, 2.055, .640, 2.45, 2.2), (3.950, 1.485, 1.760, 2.040, .545, 2.35, 2.2), (4.200, 1.510, 1.760, 2.015, .410, 2.25, 2.15),
    (4.400, 1.532, 1.762, 1.992, .295, 2.15, 2.1), (4.580, 1.550, 1.765, 1.978, .218, 2.05, 2.05), (4.750, 1.565, 1.770, 1.972, .200, 2.0, 2.0), (5.500, 1.615, 1.795, 1.974, .179, 2.0, 2.0), (6.500, 1.685, 1.835, 1.984, .150, 2.0, 2.0),
    (7.300, 1.735, 1.865, 1.995, .130, 2.0, 2.0), (7.700, 1.765, 1.880, 1.992, .114, 2.0, 2.0), (7.930, 1.792, 1.880, 1.968, .084, 2.0, 2.0), (7.985, 1.835, 1.880, 1.925, .040, 2.0, 2.0)])
# gearbox and engine cowling: straight sloping flanks up to a narrow back
COWL = K.Loft([
    (2.280, 1.85, 1.97, 2.425, .545, 1.65, 2.0), (2.300, 1.85, 1.97, 2.440, .560, 1.7, 2.0), (2.700, 1.85, 1.97, 2.415, .575, 1.75, 2.0), (3.000, 1.85, 1.97, 2.375, .570, 1.8, 2.0), (3.200, 1.85, 1.97, 2.330, .545, 1.85, 2.0), (3.280, 1.85, 1.97, 2.300, .515, 1.9, 2.0), (3.300, 1.85, 1.97, 2.280, .490, 1.9, 2.0)])
CAB_X1 = 2.500                                 # the bulkhead behind the sliding doors


class Core(K.Loft):
    """The room inside: the skin drawn in by 3.5 cm, cut off flat at the floor."""

    def __init__(self):
        super().__init__([r for r in POD.st if .09 < r[0] < 2.8], .035)

    def low(self, x):
        return max(FLOOR, K.Loft.sec(self, x)[0])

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
o = O.Own(F, POD, "BO105", N)
on, panel_on, side_cut, rings, frame_line, belly, roof = o.on, o.panel_on, o.side_cut, o.rings, o.frame_line, o.belly, o.roof

# --- openings ------------------------------------------------------------------------------------
BAND = (1.140, 1.200)                          # the cross member round the nose, between the two rows of glass
WS = [(-.10, BAND[1]), (.862, BAND[1]), (.905, 1.440), (.965, 1.700), (1.035, 1.880), (1.085, 2.10), (-.10, 2.10)]
LOW = [(-.10, .790), (.735, .790), (.795, .960), (.812, BAND[0]), (-.10, BAND[0])]
POST, LOW_S = .032, .285                       # half the middle post, half the solid panel between the lower windows
DOOR = [(.905, .775), (.930, 1.190), (.985, 1.480), (1.060, 1.740), (1.150, 1.925), (1.500, 1.950), (1.500, .775)]
W_FRONT = [(.985, 1.100), (1.030, 1.390), (1.110, 1.660), (1.200, 1.850), (1.452, 1.862), (1.440, 1.100)]
SDOOR = [(1.508, .775), (1.508, 1.950), (2.150, 1.955), (2.150, .775)]
W_SLIDE = [(1.655, 1.385), (1.685, 1.858), (2.030, 1.858), (2.050, 1.385)]


def pod_xs():
    return [0, .008, .02, .035, .05, .075, .1, .14, .18, .23, .28, .34, .4, .46, .52, .58, .64, .7, .76, .82, .88, .94, 1.0, 1.06, 1.12, 1.2, 1.3, 1.4, 1.55, 1.7, 1.85, 2.0, 2.15, 2.3, 2.5, 2.75, 3.0, 3.15, 3.3, 3.42, 3.52, 3.6, 3.68, 3.76, 3.84, 3.91, 3.97, 4.03, 4.08, 4.12, 4.16, 4.19, 4.22, 4.24, 4.25]


def core_xs():
    return [.105, .13, .17, .21, .27, .33, .4, .47, .54, .61, .68, .75, .82, .88, .94, 1.0, 1.06, 1.12, 1.2, 1.3, 1.4, 1.55, 1.7, 1.85, 2.0, 2.15, 2.3, CAB_X1]


def boom_xs():
    return [3.05, 3.2, 3.35, 3.45, 3.55, 3.65, 3.75, 3.85, 3.95, 4.05, 4.15, 4.25, 4.35, 4.45, 4.55, 4.65, 4.75, 5.1, 5.5, 6.0, 6.5, 7.0, 7.3, 7.5, 7.7, 7.82, 7.93, 7.965, 7.985]


def glass_cuts(sd, mat):
    """The starboard or port half of the two rows of nose glass."""
    up = K.prism_side("c", F, K.round_poly(WS, .02), sd * POST, sd * 1.4, mat)
    lo = K.prism_side("c", F, K.round_poly(LOW, .05), sd * LOW_S, sd * 1.4, mat)
    return up, lo


def pane(b, solid, cut, node, sd, inn=.010):
    """Glass in a side window: the hull's own skin inside `cut`, drawn in a little."""
    g = K.copy(solid, "BO_Pane")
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
    outer = K.skin("BO105_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    for sd, nm in ((1, "R"), (-1, "L")):
        for poly, win, node in ((DOOR, W_FRONT, "pdoor_" + nm), (SDOOR, W_SLIDE, "sdoor_" + nm)):
            d = K.copy(outer, "BO105_Door" + node)
            K.boolean(d, side_cut(O.shrink(poly, .0035), sd, edge, .03, .35), 'INTERSECT')
            K.boolean(d, side_cut(win, sd, rub, .055, .35))
            pane(b, solid, side_cut(win, sd, rub, .055, .35), node + "_glass", sd)
            b.add(node, d)
            K.boolean(outer, side_cut(poly, sd, edge, .03, .35))
    front = [x for x in ax if x < 1.3]
    for sd in (1, -1):
        for q in glass_cuts(sd, rub):
            k = K.copy(q, "keep")
            K.boolean(outer, q)
            g = K.skin("BO_Glass", F, K.Loft(POD.st, .008), front, N, m["glass"])
            g.data.materials.append(rub)
            K.boolean(g, k, 'INTERSECT')
            K.drop_faces(g, lambda f, n: "Glass" not in n)
            b.add("glass", g)
    b.add("body", outer)
    trim(b)


def trim(b):
    """Window frames, handles, hinges, door rails, the band round the nose, wipers."""
    m = b.m
    fr = m["frame"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    nx = lambda s, y: o.nose_x(s, y, 1.25)          # noqa: E731
    for sd, nm in ((1, "R"), (-1, "L")):
        # post behind the seam of the two doors, so that no daylight shows between them
        ys = [.80, .95, 1.10, 1.25, 1.40, 1.50, 1.60, 1.70, 1.78, 1.84, 1.88, 1.91, 1.935, 1.955]
        B(tube("dps", [(1.503, y, sd * (CORE.half(1.503, y) - .011)) for y in ys], .018, fr, 8))
        b.add("pdoor_" + nm, frame_line("wf", W_FRONT, sd, .008, fr, .055, .001))
        b.add("sdoor_" + nm, frame_line("wf", W_SLIDE, sd, .008, fr, .055, .001))
        # sliding pane of the front door: its two rails
        b.add("pdoor_" + nm, tube("spl", [on(1.075, 1.500, sd, -.002), on(1.447, 1.500, sd, -.002)], .007, fr, 5), tube("spl2", [on(1.170, 1.735, sd, -.002), on(1.452, 1.735, sd, -.002)], .006, fr, 5))
        # windscreen: post, arch and sill beading
        e = [q for q in WS if q[0] > .5 and q[1] < 2.0]
        top = [(1.052, roof(1.052, s) + .001, sd * s) for s in (.44, .34, .24, .14, .05)]
        B(tube("wsa", [on(x, y, sd, .001) for x, y in e[:4]] + top, .010, fr, 5))
        B(tube("wsp", [(nx(POST, y) - .001, y, sd * POST) for y in (1.215, 1.30, 1.40, 1.50, 1.60, 1.70, 1.80, 1.88, 1.94)], .006, fr, 4))
        band = [(nx(s, y) - .004, y, sd * s) for y in (1.170,) for s in (0, .10, .20, .30, .40, .50, .60, .68)] + [on(x, 1.170, sd, .004) for x in (.55, .70, .86)]
        B(tube("bnd", band, .017, m["olive"], 6))
        low = [(nx(LOW_S, y) - .001, y, sd * LOW_S) for y in (1.13, 1.05, .96, .87, .80)] + [(nx(s, .792) - .001, .792, sd * s) for s in (.32, .40, .47)] + [on(x, .792, sd, .001) for x in (.45, .60, .72)] + [on(.788, .950, sd, .001), on(.808, 1.13, sd, .001)]
        B(tube("lwf", low, .007, fr, 5))
        # wipers parked upright either side of the post, their spindles on the roof edge
        for s0, s1 in ((.13, .10),):
            q = (nx(s0, 1.88) - .012, 1.88, sd * s0)
            B(K.lathe("wpv", [(.016, -.02), (.016, .014), (.010, .022), (0, .022)], D(*q), F.dir(-.5, .85), m["black"], 9, caps=False))
            pts = [(nx(s1, y) - k, y, sd * s1) for y, k in ((1.84, .026), (1.72, .024), (1.60, .020), (1.50, .016))]
            B(tube("wip", [q] + pts, .006, m["black"], 5), tube("wbl", [(nx(s1 + .012, y) - .012, y, sd * (s1 + .012)) for y in (1.32, 1.42, 1.52, 1.62, 1.72)], .0055, m["rubber"], 4))
            B(tube("wbk", [pts[-1], (nx(s1 + .012, 1.50) - .012, 1.50, sd * (s1 + .012))], .006, m["black"], 4))
        # hinges of the front door on its leading edge, handles
        for y in (.900, 1.300):
            x = .912 + max(y - .775, 0) * .055
            B(tube("phg", [on(x - .035, y, sd, .008), on(x + .045, y, sd, .008)], .011, m["steel_d"], 6))
        b.add("pdoor_" + nm, tube("phd", [on(1.405, 1.050, sd, 0), on(1.405, 1.050, sd, .030)], .012, m["pmetal"], 8), tube("phl", [on(1.395, 1.050, sd, .030), on(1.47, 1.052, sd, .032)], .010, m["pmetal"], 6))
        b.add("sdoor_" + nm, tube("rhd", [on(1.985, 1.300, sd, 0), on(1.985, 1.300, sd, .030)], .012, m["pmetal"], 8), tube("rhl", [on(1.975, 1.300, sd, .030), on(2.055, 1.302, sd, .032)], .010, m["pmetal"], 6))
        # the sliding door's rails: the step along the sill, the track on the flank, the gutter over the doors
        B(tube("srl", [on(x, .748, sd, .016) for x in (1.40, 1.80, 2.20, 2.65)], .018, m["olive"], 6))
        B(box("trk", on(2.565, 1.510, sd, .006), (.50, .030, .026), m["olive"], .005), box("trs", on(2.565, 1.510, sd, .021), (.46, .010, .004), m["black"]))
        B(tube("gut", [on(x, y, sd, .008) for x, y in ((1.12, 1.945), (1.30, 1.968), (1.70, 1.972), (2.20, 1.972), (2.42, 1.965))], .012, m["olive"], 5))
        # warning receiver domes on the shoulders of the roof, small lamps at the band
        p = on(1.120, 1.930, sd, -.02)
        B(K.lathe("rwr", [(.052, -.03), (.060, .010), (.060, .070), (.045, .095), (0, .105)], D(*p), F.dir(-.75, .25, sd * .75).normalized(), m["black"], 16, caps=False))
        p = on(.800, 1.170, sd, .0)
        B(tube("ptt", [p, (p[0], p[1], p[2] + sd * .050), (p[0] - .13, p[1], p[2] + sd * .055)], .009, m["steel_d"], 6))
        lamp = m["red_lamp" if sd < 0 else "green_lamp"]
        d = F.dir(0, 0, sd)
        p = on(1.505, 1.965, sd, .0)
        B(K.lathe("nav", [(.018, 0), (.018, .018), (.010, .026), (0, .028)], D(*p), d, lamp, 10, caps=False))
    # landing lamp under the chin, beacon and stub aerial on the belly
    B(K.lathe("ldl", [(.085, -.05), (.092, .030), (.082, .040), (.074, .022), (0, .016)], D(.600, belly(.600), 0), F.dir(-.42, -.91), m["lamp"], 20, caps=False))
    B(K.lathe("bcb", [(.050, -.02), (.050, .018), (.040, .024)], D(1.360, belly(1.36)), F.dir(0, -1), m["olive"], 14, caps=False), K.lathe("bcn", [(.040, .018), (.038, .055), (.026, .078), (0, .084)], D(1.360, belly(1.36)), F.dir(0, -1), m["red_lamp"], 14, caps=False))


# --- roof: air box, sight, cowlings, engines -----------------------------------------------------------------
SIGHT = (1.610, 2.265, -.355)                    # middle of the APX M397's head on the roof


def louvres(b, node, pts, sd, h, n, mat, loft=None):
    """Slats lying on the skin between two heights: pts (x0, x1, y0, y1)."""
    x0, x1, y0, y1 = pts
    L = loft or POD
    for i in range(n):
        y = y0 + (y1 - y0) * (i + .5) / n
        b.add(node, tube("lvr", [(x, y, sd * (L.half(x, y) + .002)) for x in (x0, (x0 + x1) / 2, x1)], h, mat, 4))


def build_top(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    skn = m["skin"]
    # the air box over the cabin, round in front, open mesh in its sides
    bx = shell("BO105_AirBox", [(1.165, -.36, .36, 1.94, 2.060), (1.185, -.45, .45, 1.92, 2.100), (1.250, -.525, .525, 1.90, 2.135), (1.45, -.555, .555, 1.88, 2.150), (2.00, -.570, .570, 1.88, 2.155), (2.31, -.560, .560, 1.88, 2.150)], skn, .060)
    under = lambda f, n: f.normal.z < -.25 and f.calc_center_median().z < D(0, 1.96).z          # noqa: E731
    K.drop_faces(bx, under)          # its open underside would show below the cabin ceiling
    B(bx)
    for sd in (1, -1):
        for i in range(9):
            x = 1.62 + .072 * i
            B(box("abs", (x, 2.055, sd * .567), (.030, .105, .014), m["black"], .004))
        B(box("abt", (1.92, 2.119, sd * .566), (.66, .010, .016), m["olive"], .003))
    nib = shell("nib", [(1.080, -.075, .075, 1.965, 2.035), (1.105, -.095, .095, 1.95, 2.085), (1.30, -.100, .100, 1.95, 2.150)], m["olive"], .030)
    K.drop_faces(nib, lambda f, n: f.normal.z < -.25)
    B(nib)
    # cowling with the slot louvres and the hand holds on its flanks
    cut = K.skin("c", F, K.Loft(POD.st, .012), [q for q in pod_xs() if 1.9 < q < 4.1], N, m["olive"])
    c = K.skin("BO105_Cowl", F, COWL, [2.28, 2.30, 2.4, 2.5, 2.6, 2.7, 2.85, 3.0, 3.1, 3.2, 3.25, 3.28, 3.30], 22, skn)
    K.boolean(c, cut)
    K.boolean(c, S.cylinder("c", D(HUB_X, 2.05), D(HUB_X, 2.6), .175, None, 26, m["black"]))
    K.loft_normals(c, F, COWL)
    B(c)
    for sd in (1, -1):
        w = lambda x, y, e=.004, sd=sd: (x, y, sd * (COWL.half(x, y) + e))          # noqa: E731
        B(tube("slt", [w(2.885, 2.285), w(2.965, 2.185), w(3.010, 2.115)], .012, m["black"], 5))
        B(tube("hhl", [w(2.80, 2.355), w(2.80, 2.355, .030), w(2.90, 2.335, .030), w(2.90, 2.335)], .008, m["olive"], 5))
        B(tube("mshl", [w(2.40, 2.36), w(2.66, 2.35)], .006, m["olive"], 4))
    cage(b)
    exhausts(b)
    # engine deck and boom
    f = K.skin("BO105_Boom", F, BOOM, boom_xs(), N, skn)
    K.loft_normals(f, F, BOOM)
    B(f)
    for sd in (1, -1):
        louvres(b, "top", (3.105, 3.385, 1.595, 1.885), sd, .0065, 10, m["black"])
        B(frame_line("lvf", [(3.085, 1.575), (3.085, 1.905), (3.405, 1.905), (3.405, 1.575)], sd, .008, m["olive"], .02, .002))
        q = on(3.480, 1.690, sd, 0)
        B(tube("vnt", [q, (q[0] + .02, q[1], q[2] + sd * .035), (q[0] + .06, q[1] - .01, q[2] + sd * .045)], .022, m["olive"], 8))
    mast_box(b)
    sight_head(b)
    boom(b)
    fin(b)


def cage(b):
    """The open frame in front of the gearbox: sloping posts, V braces, dark mesh behind."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    y0, y1 = 2.145, 2.450
    A0, A1 = (2.010, y0, .440), (2.165, y1, .235)          # front frame: foot and head of each post
    C0, C1 = (2.330, y0, .520), (2.330, y1, .250)
    B(shell("cgt", [(2.150, -.250, .250, y1 - .022, y1), (2.340, -.268, .268, y1 - .022, y1 + .002)], m["olive"], .010))
    for sd in (1, -1):
        q = lambda p, sd=sd: (p[0], p[1], sd * p[2])          # noqa: E731
        flat = lambda n, a, c, w=.022: B(tube(n, [a, c], w, m["olive"], 4))          # noqa: E731
        flat("cga", q(A0), q(A1)); flat("cgb", q(C0), q(C1)); flat("cgc", q(A0), q(C0)); flat("cgd", q(A1), q(C1))
        flat("cge", (2.000, y0, sd * .130), q(A1), .020)
        flat("cgf", ((A0[0] + C0[0]) / 2, y0, sd * .490), ((A1[0] + C1[0]) / 2, y1, sd * .245), .018)
    B(tube("cgg", [(A0[0], y0, -A0[2]), (A0[0] - .015, y0, 0), (A0[0], y0, A0[2])], .022, m["olive"], 4), tube("cgh", [(A1[0], y1, -A1[2]), (A1[0], y1, A1[2])], .022, m["olive"], 4))
    # what shows through it: the oil cooler's face and the front of the gearbox
    B(shell("cgk", [(2.225, -.300, .300, 2.13, 2.36), (2.300, -.420, .420, 2.13, 2.41)], m["mesh"], .02))
    B(shell("clr", [(2.120, -.200, .200, 2.14, 2.300), (2.230, -.210, .210, 2.14, 2.315)], m["steel_d"], .015))
    for i in range(6):
        B(box("clf", (2.117, 2.165 + .023 * i, 0), (.006, .006, .37), m["black"]))


def exhausts(b):
    """Two pipes out of the cowling's back, one elbow out of each flank, all open."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    for sd in (1, -1):
        p, a = D(3.270, 2.175, sd * .175), F.dir(1, .115, sd * .07).normalized()
        B(K.lathe("exc", [(.128, -.02), (.134, .010), (.134, .060), (.120, .066)], p, a, m["steel_d"], 24, caps=False))
        B(K.lathe("exh", [(.112, -.05), (.110, .10), (.114, .330), (.117, .336), (.114, .341), (.108, .336), (.104, .10), (.102, .02)], p, a, m["exhaust"], 26, caps=False))
        B(K.lathe("exn", [(.040, .02), (.034, .08), (.016, .13), (0, .14)], p, a, m["pipe"], 12, caps=False))
        w = COWL.half(3.02, 2.160)
        pts = [(3.000, 2.115, sd * (w - .10)), (3.030, 2.150, sd * (w + .01)), (3.075, 2.190, sd * (w + .085)), (3.150, 2.225, sd * (w + .120)), (3.215, 2.248, sd * (w + .132))]
        out = tube("exe", pts, .080, m["exhaust"], 20, [.074, .077, .080, .082, .084])
        # open end: a bore sunk into the last ring
        e, d = D(*pts[-1]), (D(*pts[-1]) - D(*pts[-2])).normalized()
        K.drop_faces(out, lambda f, n: (f.calc_center_median() - e).length < .004)
        B(out, K.lathe("exi", [(.084, 0), (.080, .003), (.076, -.004), (.074, -.10), (0, -.10)], e, d, m["black"], 20, caps=False))
        B(K.lathe("exr", [(.086, -.012), (.104, -.008), (.108, .010), (.090, .016)], D(3.024, 2.143, sd * (w - .012)), F.dir(.30, .38, sd * .87).normalized(), m["steel_d"], 22, caps=False))


def mast_box(b):
    """The gearbox's top, the fixed ring and its servos under the swashplate."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    up = MAST
    B(K.lathe("mgb", [(.165, -.66), (.165, -.46), (.150, -.452), (.120, -.440), (.112, -.400), (.092, -.392), (.074, -.385), (.074, -.30)], HUB, up, m["steel_d"], 24, caps=False))
    for a in (40, 160, 280):
        u = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        B(S.tube("srv", [HUB + u * .145 + up * -.47, HUB + u * .165 + up * -.36], .018, 8, m["steel_d"], True), S.tube("srr", [HUB + u * .165 + up * -.36, HUB + u * .168 + up * -.262], .009, 6, m["steel"], True))
    B(K.lathe("swf", [(.080, -.285), (.150, -.285), (.172, -.277), (.172, -.252), (.150, -.246), (.080, -.246)], HUB, up, m["steel_d"], 28, caps=False))


def sight_head(b):
    """The APX M397 on the port half of the roof: turntable, boxy head with its window forward, cable, cover ribs."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    x, y, s = SIGHT
    B(shell("BO105_SightFoot", [(x - .285, s - .115, s + .115, 2.10, 2.166), (x - .255, s - .150, s + .150, 2.10, 2.184), (x + .30, s - .150, s + .150, 2.10, 2.184), (x + .360, s - .115, s + .115, 2.10, 2.160)], m["olive"], .04))
    B(K.lathe("sgt", [(.128, 2.172 - y), (.128, 2.188 - y), (.112, 2.192 - y), (.112, 2.206 - y)], D(x - .10, y, s), UP, m["steel_d"], 26, caps=False))
    B(shell("BO105_SightHead", [(x - .275, s - .105, s + .105, y - .055, y + .100), (x - .262, s - .118, s + .118, y - .066, y + .112), (x + .06, s - .124, s + .124, y - .066, y + .118), (x + .235, s - .118, s + .118, y - .066, y + .104), (x + .330, s - .085, s + .085, y - .066, y + .040)], m["olive"], .032))
    f = F.dir(-1, 0)
    B(shell("sgw", [(x - .300, s - .078, s + .078, y - .052, y + .086), (x - .268, s - .084, s + .084, y - .058, y + .092)], m["frame"], .018))
    B(shell("sgl", [(x - .304, s - .062, s + .062, y - .036, y + .070), (x - .299, s - .062, s + .062, y - .036, y + .070)], m["lens"], .012))
    for q in (-1, 1):
        for u in (-.17, .02, .20):
            B(K.lathe("sgs", [(.007, 0), (.007, .005), (0, .006)], D(x + u, y + .02, s + q * .122), F.dir(0, 0, q), m["steel"], 6, smooth=False, caps=False))
        B(tube("sge", [(x - .06, y + .112, s + q * .06), (x - .06, y + .138, s + q * .06), (x, y + .138, s + q * .06), (x, y + .112, s + q * .06)], .006, m["steel_d"], 5))
    B(tube("sgc", [(x + .30, y - .02, s + .04), (x + .40, y - .05, s + .06), (x + .44, y - .09, s + .10), (x + .46, 2.150, s + .13)], .013, m["black"], 7))
    # blade aerial on the starboard half
    B(K.foil("vhf", [(D(1.620, 2.130, .420), D(1.835, 2.130, .420), F.dir(0, 0, 1), .034), (D(1.690, 2.300, .420), D(1.835, 2.300, .420), F.dir(0, 0, 1), .026), (D(1.725, 2.470, .420), D(1.838, 2.470, .420), F.dir(0, 0, 1), .018)], m["black"], 6), box("vhb", (1.73, 2.152, .420), (.26, .010, .075), m["black"], .004))


def spine_y(x):
    return 2.040 + (x - 4.60) * .0335


def boom(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    r = lambda x: roof(x, 0, BOOM)          # noqa: E731
    B(shell("BO105_Spine", [(4.000, -.120, .120, 1.960, 2.052), (4.300, -.090, .090, 1.930, 2.046), (4.60, -.064, .064, r(4.6) - .03, spine_y(4.6)), (5.6, -.060, .060, r(5.6) - .03, spine_y(5.6)), (6.6, -.056, .056, r(6.6) - .03, spine_y(6.6)), (7.45, -.050, .050, r(7.45) - .03, spine_y(7.45)), (7.62, -.040, .040, r(7.62) - .04, spine_y(7.60))], m["skin"], .030))
    for sd in (1, -1):          # air outlets either side of its root
        B(shell("aou", [(3.900, sd * .150 - .040, sd * .150 + .040, 1.985, 2.030), (4.06, sd * .145 - .050, sd * .145 + .050, 1.965, 2.046), (4.26, sd * .128 - .040, sd * .128 + .040, 1.950, 2.036)], m["olive"], .015), box("aom", (4.272, 1.993, sd * .125), (.012, .062, .068), m["black"], .004))
    # tailplane through the boom, end plates with the flag
    x0, x1, y = 6.975, 7.291, 1.905
    for sd in (1, -1):
        nm = "R" if sd > 0 else "L"
        B(K.foil("BO105_Elev" + nm, [(D(x0, y, sd * s), D(x1, y - .006, sd * s), UP, .036) for s in (.08, .50, .90, 1.270)], m["skin"], 9))
        B(tube("elf", [(x0 + .02, y, sd * (BOOM.half(7.0, y) + .004)), (x0 + .12, y + .018, sd * (BOOM.half(7.1, y) + .006)), (x1 - .01, y + .004, sd * (BOOM.half(7.2, y) + .004))], .014, m["olive"], 5))
        q = K.round_poly([(6.925, 1.590), (6.945, 2.215), (7.322, 2.205), (7.312, 1.575)], .022)
        n = len(q)
        cy = [(7.12 + (u - 7.12) * .955, 1.895 + (v - 1.895) * .975) for u, v in q]
        vs = [D(u, v, sd * (1.262 + t)) for t in (0, .026) for u, v in q] + [D(u, v, sd * (1.262 + t)) for t in (-.007, .033) for u, v in cy]
        fs = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [(i, (i + 1) % n, 2 * n + (i + 1) % n, 2 * n + i) for i in range(n)] + [(n + i, n + (i + 1) % n, 3 * n + (i + 1) % n, 3 * n + i) for i in range(n)] + [tuple(range(2 * n, 3 * n)), tuple(range(3 * n, 4 * n))]
        pl = S.mesh_object("BO105_Plate" + nm, vs, fs, m["skin"], False)
        S.fix_normals(pl)
        B(pl)
        d = F.dir(-.3, 0, sd).normalized()
        B(K.lathe("tnb", [(.020, 0), (.020, .022), (.016, .026)], D(6.985, 1.900, sd * 1.290), d, m["black"], 10, caps=False), K.lathe("tnl", [(.016, .022), (.013, .044), (0, .050)], D(6.985, 1.900, sd * 1.290), d, m["red_lamp" if sd < 0 else "green_lamp"], 10, caps=False))
    # Doppler dome under the boom, the box and the guard under the tail
    B(K.lathe("dop", [(.105, -.05), (.105, .030), (.092, .062), (.050, .082), (0, .088)], D(6.060, 1.665), F.dir(0, -1), m["black"], 20, caps=False))
    B(shell("tbx", [(7.420, -.050, .050, 1.625, 1.790), (7.440, -.062, .062, 1.605, 1.80), (7.800, -.058, .058, 1.590, 1.83), (7.820, -.046, .046, 1.605, 1.82)], m["black"], .02))
    B(tube("tsk", [(7.480, 1.760, .0), (7.700, 1.640, .0), (7.930, 1.500, .0), (8.020, 1.476, .0), (8.110, 1.490, 0), (8.290, 1.540, 0)], .016, m["steel_d"], 8))
    B(tube("abl", [(6.45, 1.668, .03), (6.45, 1.630, .03), (7.05, 1.665, .03), (7.05, 1.705, .03)], .008, m["steel_d"], 6))
    for x in (5.02, 5.30):
        B(K.foil("blb", [(D(x, belly_of(BOOM, x) + .012), D(x + .10, belly_of(BOOM, x) + .012), F.dir(0, 0, 1), .014), (D(x + .055, belly_of(BOOM, x) - .11), D(x + .11, belly_of(BOOM, x) - .11), F.dir(0, 0, 1), .009)], m["black"], 4))


def belly_of(loft, x):
    return loft.sec(x)[0]


def fin(b):
    """The swept fin with the tail rotor's gearbox at its head."""
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    Z = F.dir(0, 0, 1)
    rows = [(1.800, 7.470, 7.930, .10), (1.860, 7.330, 7.975, .15), (1.960, 7.310, 8.030, .165), (2.080, 7.330, 8.098, .165), (2.180, 7.390, 8.155, .162), (2.260, 7.470, 8.200, .160), (2.500, 7.725, 8.338, .152), (2.750, 7.992, 8.480, .144), (2.900, 8.152, 8.560, .140), (2.990, 8.248, 8.600, .138), (3.040, 8.306, 8.598, .120), (3.066, 8.350, 8.575, .060)]
    B(K.foil("BO105_Fin", [(D(a, y), D(c, y), Z, t) for y, a, c, t in rows], m["skin"], 11))
    # gearbox: a drum in the fin's head, the output shaft to port with its pitch slider
    ax = F.dir(0, 0, -1)
    B(K.lathe("tgb", [(0, -.105), (.060, -.102), (.075, -.085), (.082, -.02), (.082, .085), (.070, .100), (.052, .108), (.050, .175), (.036, .185), (.034, .24)], D(TR_X, TR_Y), ax, m["steel_d"], 22, caps=False))
    B(tube("tgr", [(8.440, 2.945, -.075), (8.430, 2.935, -.150), (8.470, 2.985, -.185)], .013, m["steel_d"], 6))
    B(box("tgp", (8.36, 2.935, .076), (.16, .12, .012), m["olive"], .004))
    # beacon on top, white lamp behind
    B(K.lathe("fbb", [(.042, -.03), (.042, .015), (.034, .020)], D(8.480, 3.070), UP, m["olive"], 14, caps=False), K.lathe("fbc", [(.034, .015), (.032, .052), (.022, .074), (0, .080)], D(8.480, 3.070), UP, m["red_lamp"], 14, caps=False))
    B(K.lathe("ftl", [(.022, -.03), (.024, .010), (.018, .030), (0, .036)], D(8.560, 2.880), F.dir(1, 0), m["lamp"], 12, caps=False))
    B(tube("rtr", [(7.985, 1.880, 0), (8.010, 1.880, 0)], .020, m["steel_d"], 8))


# --- skids -----------------------------------------------------------------------------------------------
SKID_S, SKID_R = 1.250, .045
CROSS = (1.360, 2.905)


def build_gear(b):
    m = b.m
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    s, r = SKID_S, SKID_R
    A(tube("skd", [(.690, .205, s), (.760, .150, s), (.850, .098, s), (.950, .063, s), (1.060, r + .003, s), (1.40, r, s), (2.4, r, s), (3.180, r, s)], r, m["gear"], 12, [.014, .026, .036, .042, r, r, r, r]))
    A(K.lathe("ske", [(0, -.012), (.030, -.010), (r + .003, .006), (r + .003, .05)], D(3.180, r, s), F.dir(-1, 0), m["gear"], 12, caps=False))
    for x0, x1 in ((1.02, 1.62), (1.95, 2.60), (2.70, 3.15)):
        A(box("wst", ((x0 + x1) / 2, .004, s), (x1 - x0, .008, .055), m["steel_d"]))
    for x in CROSS:
        A(S.tube("leg", [D(x, y, q) for y, q in ((.500, .36), (.520, .50), (.512, .62), (.468, .76), (.395, .90), (.300, 1.03), (.190, 1.145), (.070, s - .010))], .048, 12, m["gear"], True, [.050, .050, .050, .049, .048, .047, .046, .046]))
        A(shell("sho", [(x - .130, s - .040, s + .040, .040, .098), (x - .055, s - .052, s + .052, .030, .180), (x + .055, s - .052, s + .052, .030, .180), (x + .130, s - .040, s + .040, .040, .098)], m["gear"], .018))
        d = D(x, .395, .90) - D(x, .468, .76)
        A(K.lathe("lgc", [(.050, -.028), (.058, -.024), (.058, .024), (.050, .028)], D(x, .432, .830), d, m["steel_d"], 14, caps=False))
        A(K.lathe("lgf", [(.052, -.03), (.082, -.022), (.082, .010), (.052, .020)], D(x, .518, .565), F.dir(0, -.10, 1), m["olive"], 16, caps=False))
    for x in (2.62, 2.80):
        A(box("gwl", (x, .112, s), (.050, .060, .026), m["gear"], .008))
    A(tube("stp", [(1.36, .300, 1.03), (1.27, .302, 1.03), (1.18, .305, 1.03)], .015, m["gear"], 8), tube("stq", [(1.18, .305, .97), (1.18, .305, 1.17)], .016, m["steel_d"], 8))
    o.mirror_add(b, "gear", parts)
    # the deflector lip under the clamshell doors
    vs, fs = [], []
    n = 12
    for i in range(n + 1):
        t = -1 + 2 * i / n
        q = .60 * t
        x0 = 3.56 + .10 * t * t
        yb = belly(x0, q)
        for dx, dy, e in ((0, .004, 0), (.18, -.050, 0), (.37, -.030, 0), (.37, -.018, 0), (.18, -.036, 0), (0, .016, 0)):
            vs.append(D(x0 + dx, yb + dy + .10 * max(dx - .1, 0), q * (1 - dx * .25)))
    for i in range(n):
        for j in range(6):
            k = (j + 1) % 6
            fs.append((i * 6 + j, i * 6 + k, i * 6 + 6 + k, i * 6 + 6 + j))
    fs += [tuple(range(6)), tuple(range(n * 6, n * 6 + 6))]
    lip = S.mesh_object("lip", vs, fs, m["black"], True)
    S.fix_normals(lip)
    lip.data.set_sharp_from_angle(angle=.7)
    b.add("gear", lip)


def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        # clamshell doors: hinges down their edge, latch; static port, jacking lug, ground step
        for y in (.80, 1.05, 1.32):
            B(box("chg", on(3.675, y, sd, .004), (.085, .038, .014), m["olive"], .004))
        for x, y in ((3.10, 1.020), (2.62, 1.000)):
            B(K.lathe("prt", [(.026, 0), (.026, .004), (0, .005)], D(*on(x, y, sd, 0)), F.dir(0, 0, sd), m["steel_d"], 12, caps=False))
        B(tube("tie", [on(3.180, .560, sd, 0), on(3.180, .560, sd, .035), on(3.260, .560, sd, .035), on(3.260, .560, sd, 0)], .010, m["olive"], 6))
    # fuel filler to port, external power door to starboard
    p = D(*on(2.750, .905, -1, -.004))
    B(K.lathe("fcp", [(.060, -.02), (.060, .006), (.050, .010), (0, .010)], p, F.dir(0, -.12, -1).normalized(), m["black"], 18, caps=False))
    B(box("fch", on(2.750, .905, -1, .010), (.070, .012, .008), m["steel"], .002), box("epw", on(2.70, .800, 1, .002), (.14, .11, .010), m["olive"], .004))
    for x, s in ((2.05, .22), (2.75, -.2), (3.25, .12)):
        B(tube("drn", [(x, belly(x, s) + .01, s), (x + .025, belly(x, s) - .045, s)], .007, m["olive"], 5))
    for x in (1.80, 2.32):
        B(K.foil("blu", [(D(x, belly(x) + .012), D(x + .13, belly(x) + .012), F.dir(0, 0, 1), .014), (D(x + .06, belly(x) - .12), D(x + .13, belly(x) - .12), F.dir(0, 0, 1), .009)], m["black"], 4))


# --- weapons ------------------------------------------------------------------------------------------------
HOT = ((1.290, 1.300), (1.440, 1.115), (1.590, .930))          # each tube's s and y, inner to outer
HOT_X, HOT_R = (2.170, 3.470), .083


def build_weapons(b):
    m = b.m
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    # the arm out of the belly's corner, its brace down from the flank, the box at its end
    for x, r in ((2.68, .036), (3.06, .036)):
        A(tube("arm", [(x, .640, POD.half(x, .640) - .05), (x, .860, .860), (x, 1.110, 1.110)], r, m["olive"], 8))
        A(box("arf", on(x, .650, 1, .004), (.12, .13, .020), m["steel_d"], .006))
    A(shell("arp", [(2.655, 1.035, 1.165, 1.035, 1.185), (2.665, 1.030, 1.170, 1.030, 1.190), (3.075, 1.030, 1.170, 1.030, 1.190), (3.085, 1.035, 1.165, 1.035, 1.185)], m["olive"], .015))
    q = on(2.900, 1.560, 1, 0)
    A(tube("brc", [(q[0], q[1], q[2] - .005), (2.880, 1.195, 1.110)], .013, m["steel_d"], 7), box("brf", on(2.90, 1.560, 1, .003), (.09, .10, .016), m["steel_d"], .005))
    A(tube("arw", [(2.70, .700, POD.half(2.7, .70) - .01), (2.83, .92, .925), (2.70, 1.06, 1.09)], .012, m["black"], 6))
    # the stepped carrier: two ribs with a seat cut for each tube, tied by a trough
    st = [(1.150, 1.185), (1.225, 1.225), (1.365, 1.215), (1.385, 1.040), (1.515, 1.030), (1.535, .855), (1.690, .845), (1.690, .800), (1.500, .800), (1.150, 1.010)]
    for x in (2.700, 3.040):
        A(K.prism_front("rib", F, st, x - .016, x + .016, m["olive"]))
    pts = [(1.150, 1.012), (1.505, .800), (1.688, .800)]
    for (s0, y0), (s1, y1) in zip(pts, pts[1:]):
        c = [D(x, y, s) for x, s, y in ((2.69, s0, y0), (3.05, s0, y0), (3.05, s1, y1), (2.69, s1, y1))]
        t = S.mesh_object("trg", c, [(0, 1, 2, 3)], m["olive"], False)
        S.solidify(t, .008)
        S.apply_mods(t)
        A(t)
    o.mirror_add(b, "beam", parts)
    parts = []
    A = lambda *q: parts.extend(q)          # noqa: E731
    (x0, x1), r, ax = HOT_X, HOT_R, F.dir(1, 0)
    L = x1 - x0
    for s, y in HOT:
        c = D(x0, y, s)
        A(K.lathe("hot", [(r, .05), (r, L - .06)], c, ax, m["tube"], 20, caps=False))
        A(K.lathe("hof", [(0, .020), (r * .90, .016), (r * .94, .002), (r * 1.02, .0), (r * 1.07, .010), (r * 1.07, .045), (r, .055)], c, ax, m["blue"], 20, caps=False))
        A(K.lathe("hob", [(r, L - .065), (r * 1.07, L - .055), (r * 1.07, L - .008), (r * 1.0, L), (r * .92, L), (r * .88, L - .014), (0, L - .012)], c, ax, m["black"], 20, caps=False))
        for x, mt in ((x0 + .14, "black"), (x0 + .43, "yel"), (x0 + 1.02, "brown")):
            A(K.lathe("hbn", [(r + .0008, -.009), (r + .0008, .009)], D(x, y, s), ax, m[mt], 20, caps=False))
        for x in (2.700, 3.040):          # clamps
            A(K.lathe("hcl", [(r + .001, -.022), (r + .009, -.019), (r + .009, .019), (r + .001, .022)], D(x, y, s), ax, m["olive"], 20, caps=False), box("hcs", (x, y - r - .003, s), (.052, .020, .10), m["olive"], .004))
        A(tube("hcb", [(3.33, y - r, s), (3.30, y - r - .030, s), (3.06, y - r - .024, s - .02)], .008, m["black"], 5))
    o.mirror_add(b, "hot", parts)


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN = 4.920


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
    """The rigid head: a one-piece titanium star with no flap or drag hinges, a bearing sleeve in each arm, blades
    on two pins, pendulum weights on the blade necks. It turns anticlockwise seen from above."""
    m = b.m
    up, H = MAST, HUB
    dk, st, od = m["hub"], m["steel"], m["steel_d"]
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    fwd = (Vector((0, 1, 0)) - up * up.y).normalized()
    side = fwd.cross(up).normalized()
    A(K.lathe("mast", [(.058, -.42), (.058, -.17), (.088, -.155), (.104, -.140), (.104, -.105), (.092, -.090), (.100, -.055), (.104, .040), (.092, .062), (.050, .070), (.046, .086), (0, .088)], H, up, dk, 24, caps=False))
    for k in range(12):
        a = 2 * math.pi * k / 12
        u = side * math.cos(a) + fwd * math.sin(a)
        A(K.lathe("mbl", [(.010, -.104), (.010, -.092), (0, -.090)], H + u * .096, up, st, 6, smooth=False, caps=False))
    A(S.tube("eye", [H + up * (.112 + .024 * math.sin(t)) + side * .024 * math.cos(t) for t in (-1.57, -.8, 0, .8, 1.57, 2.36, 3.14, 3.93, 4.71)], .008, 6, st, True))
    A(K.lathe("swr", [(.075, -.240), (.150, -.240), (.176, -.232), (.176, -.206), (.160, -.198), (.075, -.198)], H, up, dk, 28, caps=False))
    for k in range(4):
        a = math.radians(45 + 90 * k)
        d = side * math.cos(a) + fwd * math.sin(a)
        t = up.cross(d).normalized()          # the leading edge's way, anticlockwise from above
        R = lambda r, q=0.0, z=0.0, d=d, t=t: H + d * r + t * q + up * z                    # noqa: E731
        A(S.tube("arm", [R(.05), R(.10), R(.20), R(.245)], .07, 18, dk, True, [.088, .078, .070, .070]))
        A(K.lathe("rng", [(.070, -.022), (.088, -.018), (.088, .018), (.076, .024)], R(.262), d, st, 20, caps=False))
        for j in range(8):
            q = 2 * math.pi * j / 8
            A(K.lathe("rbl", [(.007, 0), (.007, .009), (0, .010)], R(.276, .078 * math.cos(q), .078 * math.sin(q)), d, od, 6, smooth=False, caps=False))
        # sleeve head: the fork that holds the blade between two plates
        A(S.tube("slv", [R(.27), R(.33)], .066, 16, dk, True))
        fk = [(.295, -.070), (.36, -.086), (.475, -.082), (.505, -.050), (.505, .050), (.475, .082), (.36, .086), (.295, .070)]
        A(slab("frk", R, fk, .034, .058, dk))
        A(slab("frk2", R, fk, -.058, -.034, dk))
        for q in (-.052, .052):
            A(K.lathe("bpn", [(0, -.084), (.016, -.082), (.024, -.066), (.024, .066), (.016, .080), (0, .082)], R(.435, q), up, st, 10, caps=False))
        A(slab("blf", R, [(.39, -.060), (.53, -.052), (.56, -.045), (.56, .045), (.53, .052), (.39, .060)], -.030, .030, od))
        # pitch horn ahead of the blade and its link down to the swashplate
        A(slab("hrn", R, [(.300, .060), (.370, .070), (.330, .165), (.275, .190), (.235, .170), (.250, .120)], -.040, .016, od))
        A(S.tube("plk", [R(.262, .165, -.035), R(.225, .150, -.090), R(.180, .100, -.205)], .014, 8, dk, True, [.011, .018, .011]))
        A(S.uv_sphere("plu", R(.262, .165, -.030), .020, 8, 6, st))
        A(S.uv_sphere("pll", R(.178, .098, -.212), .020, 8, 6, st))
        A(slab("swa", R, [(.12, .03), (.19, .070), (.195, .125), (.12, .11)], -.236, -.206, dk))
        tw = lambda r: math.radians(8 - 8 * r / R_MAIN)          # noqa: E731
        R1 = R_MAIN

        def bs(r, lead, trail, th, d=d, t=t, R=R):
            q = tw(r)
            z = .010 * max(r - .6, 0)
            t_ = t * math.cos(q) + up * math.sin(q)
            c = R(r, 0, z)
            n = d.cross(t_)
            n = n if n.dot(up) > 0 else -n
            return (c + t_ * lead, c - t_ * trail, n, th * (lead + trail))
        # neck, then the paddle's square shoulder behind
        sec = [bs(.545, .045, .045, .52), bs(.62, .042, .044, .50), bs(.86, .044, .048, .42), bs(1.02, .055, .062, .32), bs(1.12, .066, .130, .20), bs(1.20, .068, .202, .14)] + [bs(r, .068, .202, .12) for r in (2.0, 3.0, 4.0, 4.6)] + [bs(4.85, .068, .202, .105), bs(R1 - .012, .064, .200, .075), bs(R1, .050, .185, .030)]
        A(K.foil("BO_Blade", sec, m["blade"], 8))
        A(S.tube("bcf", [bs(r, .0695, .2, .1)[0] for r in (1.25, 3.0, 4.86)], .0045, 4, st, True))
        for r in (3.55,):          # trim tab
            e = [bs(q, .068, .201, .05)[1] for q in (r, r + .30)]
            tab = S.mesh_object("tab", [e[0], e[0] - t * .045, e[1] - t * .045, e[1]], [(0, 1, 2, 3)], m["blade"], False)
            S.solidify(tab, .004)
            S.apply_mods(tab)
            A(tab)
        # pendulum absorbers: a clamp round the neck, two weights swinging ahead and two behind
        z = .010 * .26
        A(slab("pcl", R, [(.835, -.072), (.915, -.072), (.915, .072), (.835, .072)], z - .034, z + .036, od))
        for q in (-.098, .098):
            A(S.tube("ppx", [R(.875, q * .6, z + .020), R(.875, q * 1.30, z + .020)], .012, 6, st, True))
            for dr in (-.032, .032):
                A(S.tube("ppa", [R(.875 + dr, q, z + .024), R(.875 + dr * 1.3, q, z - .050)], .010, 6, st, True))
                A(S.uv_sphere("ppb", R(.875 + dr * 1.3, q, z - .072), .029, 10, 8, st))
        if k == 0:          # drive scissors to the turning ring
            A(S.tube("sc1", [R(.085, -.03, -.10), R(.175, -.03, -.155)], .013, 6, dk, True))
            A(S.tube("sc2", [R(.175, -.03, -.155), R(.150, -.03, -.212)], .013, 6, dk, True))


def tail_rotor(b):
    """Two blades on a teetering hub to port."""
    m = b.m
    Z = F.dir(0, 0, -1)
    A = lambda ob: b.add("tailrotor", ob)             # noqa: E731
    c = TR_HUB
    A(K.lathe("tsh", [(.026, -.10), (.026, .035), (.034, .040), (.034, .056), (0, .058)], c, Z, m["steel"], 12, caps=False))
    A(K.lathe("tsp", [(.040, .070), (.062, .078), (.062, .094), (.030, .100), (0, .100)], c, Z, m["steel_d"], 14, caps=False))
    for k in range(2):
        a = math.radians(70 + 180 * k)
        u = F.dir(math.cos(a), math.sin(a))
        t = Z.cross(u) * -1
        P = lambda r, q=0.0, z=0.0, u=u, t=t: c + u * r + t * q + Z * z          # noqa: E731
        A(slab("trh", P, [(-.02, -.042), (.10, -.040), (.17, -.034), (.17, .034), (.10, .040), (-.02, .042)], -.026, .026, m["hub"]))
        A(S.tube("trs", [P(.13), P(.215)], .028, 10, m["steel_d"], True))
        A(S.tube("trl", [P(.045, .055, .086), P(.165, .055, .030)], .008, 6, m["steel"], True))
        A(slab("trn", P, [(.145, .0), (.185, .0), (.185, .070), (.145, .070)], .012, .028, m["steel_d"]))
        A(S.tube("trw", [P(.175, 0, -.02), P(.175, 0, -.095)], .008, 6, m["steel_d"], True))
        A(S.uv_sphere("trb", P(.175, 0, -.10), .020, 8, 6, m["steel_d"]))

        def bs(r, lead, trail, th, u=u, t=t, P=P):
            q = math.radians(8)
            t_ = t * math.cos(q) + Z * math.sin(q)
            return (P(r) + t_ * lead, P(r) - t_ * trail, u.cross(t_), th * (lead + trail))
        A(K.foil("BO_TBlade", [bs(.205, .030, .034, .42), bs(.27, .044, .080, .20), bs(.33, .050, .130, .13), bs(.60, .050, .130, .12), bs(TR_R - .15, .050, .130, .11), bs(TR_R - .148, .050, .130, .11)], m["blade"], 6))
        A(K.foil("BO_TTip", [bs(TR_R - .150, .0503, .1303, .113), bs(TR_R - .012, .048, .128, .08), bs(TR_R, .036, .116, .03)], m["tip"], 6))

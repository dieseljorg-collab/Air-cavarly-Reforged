"""UH-1H Iroquois outside, our own model, measured off the three-view drawing in the Army's manual
(98.7 px/m side view, 97 px/m plan), with the details from photos of preserved UH-1Hs.

Drawing frame: x aft of the nose tip, y above the ground line, s starboard, metres. The drawing stands the
helicopter on its skids, so floor and doors fall 2.7 degrees going aft. The model's origin is on the ground
under the mast."""
import math

import bpy
from mathutils import Matrix, Vector

import heli_lib as S
import mil_lib as K
import own_lib as O
from own_lib import rect

F = K.Frame(3.66, 0.0, 0.0)
D = F.D
MAST = F.dir(-math.sin(math.radians(2.0)), math.cos(math.radians(2.0)))
HUB = D(3.60, 3.715)
TR_HUB = D(12.285, 3.215, -.40)
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build
FL = lambda x: .802 - .0464 * (x - 2.08)          # noqa: E731  the floor, one plane from the pedals to the engine

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom: one skin from the nose to the end of the boom
POD = K.Loft([
    (-.010, 1.120, 1.150, 1.180, .040, 2.0, 2.0),
    (0.000, 1.060, 1.150, 1.260, .210, 2.1, 2.1),
    (0.030, 1.000, 1.150, 1.345, .400, 2.2, 2.2),
    (0.100, .930, 1.150, 1.455, .610, 2.25, 2.3),
    (0.200, .862, 1.150, 1.545, .775, 2.3, 2.4),
    (0.300, .815, 1.150, 1.605, .865, 2.3, 2.45),
    (0.400, .782, 1.150, 1.650, .915, 2.3, 2.5),
    (0.500, .752, 1.150, 1.682, .945, 2.25, 2.5),
    (0.600, .725, 1.160, 1.703, .965, 2.2, 2.5),
    (0.660, .712, 1.165, 1.748, .975, 2.1, 2.55),
    (0.750, .696, 1.180, 1.845, .985, 2.0, 2.6),
    (0.850, .678, 1.200, 1.953, .998, 2.0, 2.6),
    (0.950, .660, 1.210, 2.060, 1.010, 2.2, 2.65),
    (1.050, .643, 1.230, 2.165, 1.023, 2.7, 2.7),
    (1.120, .632, 1.240, 2.236, 1.032, 3.3, 2.7),
    (1.180, .624, 1.250, 2.280, 1.040, 3.9, 2.7),
    (1.280, .610, 1.260, 2.320, 1.052, 4.3, 2.75),
    (1.400, .597, 1.275, 2.345, 1.066, 4.5, 2.8),
    (1.700, .562, 1.300, 2.355, 1.102, 4.6, 2.85),
    (2.000, .535, 1.320, 2.347, 1.160, 4.6, 2.9),
    (2.400, .502, 1.340, 2.333, 1.228, 4.6, 2.9),
    (2.800, .477, 1.350, 2.318, 1.270, 4.6, 2.9),
    (3.200, .460, 1.350, 2.300, 1.287, 4.6, 2.9),
    (3.600, .452, 1.350, 2.280, 1.283, 4.6, 2.9),
    (4.000, .460, 1.340, 2.250, 1.240, 4.5, 2.9),
    (4.450, .480, 1.330, 2.210, 1.140, 4.3, 2.9),
    (4.800, .512, 1.320, 2.165, 1.030, 4.0, 2.8),
    (5.200, .570, 1.300, 2.100, .890, 3.6, 2.7),
    (5.500, .625, 1.285, 2.030, .765, 3.3, 2.6),
    (5.800, .710, 1.285, 1.935, .625, 3.0, 2.5),
    (6.000, .780, 1.290, 1.865, .520, 2.8, 2.45),
    (6.150, .830, 1.300, 1.805, .432, 2.7, 2.4),
    (6.280, .868, 1.310, 1.762, .372, 2.6, 2.4),
    (6.600, .895, 1.330, 1.762, .358, 2.5, 2.4),
    (7.600, 1.005, 1.395, 1.790, .328, 2.4, 2.4),
    (9.000, 1.215, 1.525, 1.845, .272, 2.4, 2.4),
    (10.40, 1.445, 1.675, 1.905, .210, 2.3, 2.3),
    (11.25, 1.590, 1.765, 1.935, .165, 2.3, 2.3),
    (11.40, 1.625, 1.775, 1.920, .145, 2.2, 2.2),
    (11.50, 1.680, 1.785, 1.880, .100, 2.0, 2.0),
    (11.54, 1.760, 1.790, 1.820, .035, 2.0, 2.0),
])
CAB_X1 = 4.41                                  # the cabin's aft bulkhead


class Core(K.Loft):
    """The room inside: the skin drawn in by 4.5 cm, cut off flat at the floor; ahead of the pedals the floor
    ends and the room goes on down to the chin windows."""

    def __init__(self):
        super().__init__([r for r in POD.st if .09 < r[0] < 4.9], .045)

    def low(self, x):
        t = min(max((x - .90) / .16, 0), 1)
        yb = K.Loft.sec(self, x)[0]
        return yb + (max(FL(x), yb) - yb) * t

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
DOG = K.Loft([                                # the 'doghouse': transmission cowl, engine cowl
    (2.835, 2.100, 2.200, 2.300, .030, 2.0, 2.0), (2.850, 2.050, 2.200, 2.325, .100, 2.0, 2.0), (2.900, 2.000, 2.200, 2.380, .195, 2.1, 2.0), (3.000, 1.95, 2.190, 2.452, .300, 2.3, 2.0),
    (3.200, 1.90, 2.180, 2.525, .385, 2.6, 2.0), (3.500, 1.90, 2.160, 2.578, .432, 2.8, 2.0), (4.000, 1.90, 2.140, 2.590, .440, 2.9, 2.0), (4.600, 1.88, 2.120, 2.585, .440, 2.9, 2.0),
    (5.000, 1.85, 2.100, 2.578, .418, 2.8, 2.0), (5.500, 1.84, 2.090, 2.560, .362, 2.6, 2.2), (5.700, 1.85, 2.120, 2.542, .325, 2.4, 2.3), (5.820, 1.88, 2.160, 2.510, .290, 2.2, 2.2), (5.900, 1.93, 2.200, 2.470, .255, 2.1, 2.1),
])
o = O.Own(F, POD, "UH1", 26)
on, panel_on, side_cut, front_cut, rings, frame_line, belly, roof = o.on, o.panel_on, o.side_cut, o.front_cut, o.rings, o.frame_line, o.belly, o.roof
N = 26

# --- openings ------------------------------------------------------------------------------------
WS_LOW = [(.028, 1.700), (.14, 1.697), (.26, 1.688), (.38, 1.672), (.49, 1.649), (.59, 1.619), (.68, 1.583), (.76, 1.542), (.83, 1.498), (.89, 1.455)]          # its sill falls smoothly to a corner beside the door
WS = WS_LOW + [(.930, 1.425), (.918, 1.520), (.903, 1.620), (.890, 1.750), (.882, 1.900), (.872, 2.020), (.830, 2.125), (.500, 2.215), (.028, 2.238)]
CHIN = [(.27, 1.160), (1.20, 1.160), (1.20, .765), (.70, .765), (.50, .790), (.34, .850), (.27, .930)]
CHIN_X = .765
BROW = [(1.275, .36), (1.695, .36), (1.700, .915), (1.325, .865)]
PDOOR = [(.905, 1.375), (.912, 1.18), (.880, .935), (1.752, .888), (1.800, 2.122), (1.345, 2.148), (1.268, 2.098)]
W_TRI = [(1.010, 1.405), (1.262, 1.392), (1.287, 1.985), (1.262, 1.960)]
W_PIL = [(1.332, 1.388), (1.728, 1.368), (1.758, 2.072), (1.360, 2.094)]
W_FWD = [(2.170, 1.320), (2.440, 1.308), (2.465, 1.970), (2.195, 1.985)]
SDOOR = [(2.530, .775), (4.420, .690), (4.468, 2.025), (2.565, 2.112)]
W_S1 = [(2.722, 1.325), (3.410, 1.295), (3.435, 1.890), (2.745, 1.925)]
W_S2 = [(3.628, 1.285), (4.222, 1.258), (4.245, 1.852), (3.650, 1.880)]
PANEL_X = (2.080, 2.530)                       # the narrow hinged panel ahead of the sliding door: kept shut


def pod_xs():
    return [-.01, 0, .012, .03, .06, .1, .15, .2, .25, .3, .35, .4, .45, .5, .55, .6, .63, .66, .7, .75, .8, .85, .9, .95, 1.0, 1.05, 1.085, 1.12, 1.15, 1.18, 1.23, 1.28, 1.34, 1.4, 1.5, 1.6, 1.7, 1.85, 2.0, 2.2, 2.4, 2.6, 2.8, 3.0, 3.2, 3.4, 3.6, 3.8, 4.0, 4.2, 4.45, 4.6, 4.8, 5.0, 5.2, 5.35, 5.5, 5.65, 5.8, 5.9, 6.0, 6.08, 6.15, 6.22, 6.28, 6.4, 6.6, 7.1, 7.6, 8.3, 9.0, 9.7, 10.4, 10.9, 11.25, 11.33, 11.4, 11.46, 11.5, 11.525, 11.54]


def core_xs():
    return [.1, .17, .25, .35, .45, .55, .6, .63, .66, .7, .75, .8, .85, .9, .95, 1.0, 1.05, 1.085, 1.12, 1.15, 1.18, 1.23, 1.28, 1.4, 1.55, 1.7, 1.9, 2.1, 2.4, 2.6, 2.8, 3.0, 3.2, 3.4, 3.6, 3.8, 4.0, 4.2, CAB_X1]


def dog_xs():
    return [2.835, 2.842, 2.85, 2.87, 2.9, 2.94, 3.0, 3.08, 3.2, 3.35, 3.5, 3.75, 4.0, 4.3, 4.6, 4.8, 5.0, 5.25, 5.5, 5.6, 5.7, 5.77, 5.82, 5.87, 5.9]


def pane(b, solid, cut, node, sd, inn=.012):
    """Glass in a side window: the hull's own skin inside `cut`, drawn in a little."""
    g = K.copy(solid, "UH1_Pane")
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
    outer = K.skin("UH1_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    # sliding doors and pilots' doors, cut out with their windows
    for sd, nm in ((1, "R"), (-1, "L")):
        for poly, wins, node in ((SDOOR, (W_S1, W_S2), "door_" + nm), (PDOOR, (W_TRI, W_PIL), "pdoor_" + nm)):
            s0 = .6 if node[0] == "d" else .885
            d = K.copy(outer, "UH1_Door" + node)
            r = .03
            if node[0] == "d":                  # the door runs on past the bulkhead: thin there too
                K.boolean(d, K.skin("core2", F, CORE, [4.36, 4.42, 4.48, 4.54, 4.60], N, inn))
            K.boolean(d, side_cut(O.shrink(poly, .004), sd, edge, r, s0), 'INTERSECT')
            for w in wins:
                rr = .085 if node[0] == "d" else .03
                K.boolean(d, side_cut(w, sd, rub, rr))
                pane(b, solid, side_cut(w, sd, rub, rr), node + "_glass", sd)
            b.add(node, d)
            K.boolean(outer, side_cut(poly, sd, edge, r, s0))
        K.boolean(outer, side_cut(W_FWD, sd, rub, .05))
        pane(b, solid, side_cut(W_FWD, sd, rub, .05), "glass", sd)
    front = [x for x in ax if x < 2.0]
    for sd in (1, -1):
        for q, gl in ((front_cut(WS, sd, rub, .3, 1.32, .03), "glass"), (front_cut(CHIN, sd, rub, -.2, CHIN_X, .06), "glass"), (K.prism_top("c", F, K.round_poly([(x, sd * s) for x, s in BROW], .05), 2.0, 2.6, rub), "gglass")):
            k = K.copy(q, "keep")
            K.boolean(outer, q)
            g = K.skin("UH1_Glass", F, K.Loft(POD.st, .010), front, N, m[gl])
            g.data.materials.append(rub)
            K.boolean(g, k, 'INTERSECT')
            K.drop_faces(g, lambda f, n: "Glass" not in n)
            b.add("glass", g)
    b.add("body", outer)
    trim(b)


def trim(b):
    """Window frames, door handles and hinges, the door rails."""
    m = b.m
    fr = m["frame"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd, nm in ((1, "R"), (-1, "L")):
        for poly in (W_S1, W_S2):
            b.add("door_" + nm, frame_line("wf", poly, sd, .010, fr, .085, .002))
        for poly in (W_TRI, W_PIL):
            b.add("pdoor_" + nm, frame_line("wf", poly, sd, .008, fr, .03, .002))
        B(frame_line("wf", W_FWD, sd, .009, fr, .05, .002))
        # the pilot's sliding pane: its top bar with the latch on it
        b.add("pdoor_" + nm, tube("wbar", [on(1.350, 1.955, sd, -.004), on(1.752, 1.935, sd, -.004)], .009, fr, 5), box("wpul", on(1.42, 1.944, sd, -.008), (.05, .028, .022), m["black"], .004))
        B(o.nose_line("wsf", K.round_poly(WS, .03) + K.round_poly(WS, .03)[:1], sd, .009, fr, x1=1.4))
        cp = K.round_poly([(.99, .768), (.70, .765), (.50, .790), (.34, .850), (.27, .930), (.27, 1.160), (.99, 1.160)], .06)[4:-4]
        s0 = POD.half(CHIN_X, .768)
        ring = [(s0 - .08, .7665), (s0 - .03, .768)][::-1] + [q for q in cp if q[0] < s0 - .10] + [(s, 1.160) for s in (.40, .55, .68, .78, .86, .92, .96, .98)]
        ring = [(o.nose_x(sd * s, y, 1.0) - .001, y, sd * s) for s, y in ring] + [on(CHIN_X, y, sd) for y in (1.160, 1.08, 1.0, .92, .85, .80, .768)]
        B(tube("chf", ring + ring[:1], .008, fr, 4))
        br = K.round_poly(BROW, .05)
        B(tube("brf", [(x, roof(x, s) + .002, sd * s) for x, s in br + br[:1]], .008, fr, 4))
        # wipers from the roof edge
        nx = lambda s, y: o.nose_x(sd * s, y, 1.5)          # noqa: E731
        p = (nx(.42, 2.225) - .010, 2.250, sd * .42)
        B(K.lathe("wpv", [(.022, -.02), (.022, .02), (.012, .032), (0, .032)], D(*p), F.dir(-.6, .8), m["black"], 10, caps=False))
        B(tube("wip", [(p[0] - .015, 2.250, p[2]), (nx(.36, 2.08) - .034, 2.08, sd * .36), (nx(.30, 1.96) - .024, 1.96, sd * .30)], .007, m["black"], 5))
        B(tube("wbl", [(nx(s, y) - .013, y, sd * s) for s, y in ((.36, 2.10), (.30, 1.96), (.245, 1.82))], .006, m["rubber"], 4))
        # pilot's door: hinges ahead, handle aft, the step below
        for x, y in ((.915, 1.32), (.900, 1.02)):
            B(tube("phg", [on(x - .03, y, sd, .008), on(x + .055, y, sd, .008)], .012, m["olive"], 6))
        b.add("pdoor_" + nm, box("phd", on(1.655, 1.235, sd, .012), (.085, .022, .016), m["olive"], .004), tube("phl", [on(1.60, 1.235, sd, .018), on(1.70, 1.232, sd, .024)], .006, m["pmetal"], 5))
        # sliding door: handles, rollers on the upper rail
        b.add("door_" + nm, tube("shd", [on(2.635, 1.10, sd, .0), on(2.635, 1.10, sd, .030), on(2.632, 1.27, sd, .030), on(2.632, 1.27, sd, .0)], .008, m["pmetal"], 5))
        for x in (2.75, 4.28):
            b.add("door_" + nm, box("srl", on(x, 2.078 - .0464 * (x - 2.75), sd, .012), (.10, .030, .020), m["olive"], .004))
        # rails: over the door and on aft along the engine deck; the lower one behind the door
        for y0, x0, x1 in ((2.138, 2.10, 5.95), (.668, 4.50, 6.12)):
            pts = [on(x, (y0 if y0 > 1 else .668) - .0464 * (x - (2.10 if y0 > 1 else 4.50)) - (.02 * max(x - 4.6, 0) ** 1.6 * 4.2 if y0 > 1 else -.105 * max(x - 4.8, 0) ** 1.25), sd, .008) for x in xs(x0, x1, .19)]
            B(tube("rail", pts, .013, m["steel_d"], 4))
        # the narrow panel's hinges and latch, jettison handles, the hoist-ring plate
        for y in (1.93, 1.12):
            B(tube("nhg", [on(2.075, y + .035, sd, .008), on(2.077, y - .035, sd, .008)], .010, m["olive"], 6))
        B(box("nlt", on(2.505, 1.20, sd, .008), (.028, .09, .012), m["olive"], .003))
        B(box("stp", on(1.96, 1.83, sd, .002), (.12, .15, .010), m["olive"], .003), box("stp2", on(1.96, 1.52, sd, .002), (.12, .15, .010), m["olive"], .003))


# --- doghouse, engine, boom, fin ------------------------------------------------------------------------
def build_top(b):
    m = b.m
    dog = K.skin("UH1_Dog", F, DOG, dog_xs(), 20, m["skin"])
    c_ = K.skin("c", F, K.Loft(POD.st, .018), [x for x in pod_xs() if 1.4 < x < 6.6], N, m["olive"])
    K.boolean(dog, c_)
    # the hole round the mast, the open tail end where the jet pipe stands
    K.boolean(dog, S.cylinder("c", D(3.63, 2.42), D(3.61, 2.75), .185, None, 24, m["black"]))
    K.boolean(dog, S.cylinder("c", D(5.60, 2.165), D(6.1, 2.30), .225, None, 24, m["black"]))
    b.add("top", dog)
    B = lambda *q: b.add("top", *q)          # noqa: E731
    dh = lambda x, y, sd, e=0.0: (x, y, sd * (DOG.half(x, y) + e))          # noqa: E731
    # gearbox top under the swashplate, sunk in that hole
    B(K.lathe("mcv", [(.183, -.10), (.183, .015), (.196, .018), (.196, .028), (.17, .034), (.15, -.02), (.125, -.03), (.11, .06), (0, .06)], D(3.625, 2.575), MAST, m["steel_d"], 24, caps=False))
    # jet pipe: ejector bell round the tailpipe, open, exhaust cone and struts inside
    ax = F.dir(1, .235).normalized()
    c = lambda t: D(5.84, 2.232) + ax * t          # noqa: E731
    B(K.lathe("bell", [(.222, -.16), (.226, -.02), (.232, .10), (.240, .205), (.236, .212), (.228, .205), (.220, .08), (.212, -.16)], c(0), ax, m["exhaust"], 28, caps=False))
    B(K.lathe("bnd", [(.231, .055), (.240, .060), (.240, .085), (.232, .090)], c(0), ax, m["steel_d"], 28, caps=False))
    B(K.lathe("pipe", [(.192, -.20), (.194, .02), (.200, .135), (.196, .140), (.190, .13), (.182, -.20), (0, -.20)], c(0), ax, m["pipe"], 26, caps=False))
    B(K.lathe("econ", [(.092, -.20), (.088, -.06), (.060, .03), (.030, .065), (0, .075)], c(0), ax, m["exhaust"], 16, caps=False))
    for k in range(4):
        a = math.radians(45 + 90 * k)
        u = F.dir(-math.sin(a) * .235, math.sin(a), math.cos(a)).normalized()
        B(K.foil("est", [(c(-.17) + u * r, c(-.05) + u * r, ax.cross(u), .12) for r in (.07, .186)], m["exhaust"], 3))
    for sd in (1, -1):
        # the intake: a raised box with slats each side of the engine
        parts = []
        A = parts.append
        P0 = [(3.98, .395, .425, 2.275, 2.500), (4.03, .38, .492, 2.262, 2.535), (4.36, .38, .492, 2.248, 2.530), (4.47, .37, .445, 2.245, 2.505)]
        A(shell("ibx", P0, m["olive"], .035))
        for i in range(5):
            y = 2.300 + i * .046
            A(box("ish", (4.195, y, .4935), (.27, .030, .003), m["black"], 0, -2.4))
            A(box("isl", (4.195, y + .021, .499), (.285, .010, .016), m["olive"], .002, -2.4))
        # half-round scoop on the roof ahead of it, the smaller one over the door
        def scoop(x, y, s, L, r, mat):
            p = [(x + L * t, y - .01, s) for t in (0, .35, .75, 1)]
            sc = K.lathe("scp", [(r * .55, .004), (r * .92, 0), (r, .010), (r * .97, L * .4), (r * .55, L * .85), (0, L)], D(x, y, s), F.dir(1, -.03), mat, 14, caps=False)
            return [sc, K.lathe("scd", [(r * .56, .005), (r * .50, L * .3), (0, L * .3)], D(x, y, s), F.dir(1, -.03), m["black"], 14, caps=False)]
        parts += scoop(3.16, roof(3.16, .83) + .008, .83, .34, .072, m["olive"])
        # mesh windows, hand holds, latches along the cowl
        for x0, x1, y0, y1 in ((4.62, 4.92, 2.285, 2.49), (5.02, 5.36, 2.205, 2.43)):
            vs, n = [], 4
            for i in range(n + 1):
                for y in (y0, (y0 + y1) / 2, y1):
                    vs.append(D(*dh(x0 + (x1 - x0) * i / n, y - .05 * i / n, 1, .004)))
            g = S.mesh_object("msh", vs, [(i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3) for i in range(n) for j in range(2)], m["mesh"], True)
            if g.data.polygons[0].normal.x < 0:
                g.data.flip_normals()
            A(g)
            fr_ = [dh(x0, y0, 1, .006), dh(x0, y1, 1, .006), dh((x0 + x1) / 2, y1 - .025, 1, .006), dh(x1, y1 - .05, 1, .006), dh(x1, y0 - .05, 1, .006), dh((x0 + x1) / 2, y0 - .025, 1, .006), dh(x0, y0, 1, .006)]
            A(tube("msf", fr_, .007, m["olive"], 4))
        for x in (5.585, 5.665):
            for y in (2.12, 2.40):
                A(box("slt", dh(x, y, 1, .001), (.026, .13, .008), m["black"], .002))
        A(tube("hnd", [dh(3.55, 2.47, 1, 0), dh(3.56, 2.47, 1, .035), dh(3.74, 2.465, 1, .035), dh(3.75, 2.465, 1, 0)], .008, m["olive"], 5))
        for x, y in ((3.42, 2.33), (3.90, 2.33), (4.56, 2.27), (4.97, 2.24), (5.46, 2.18)):
            A(box("lch", dh(x, y, 1, .003), (.022, .055, .010), m["steel_d"], .002))
        o.mirror_add(b, "top", parts)
    # seams standing proud, the beacon, lifting eye
    for x in (3.98, 4.98, 5.50):
        pts = [(x, y, s) for y, s in DOG.side(x, 24) if y > roof(x, min(s, .5)) - .005]
        pts = [(x, y, s + (.003 if s > .02 else 0)) for x, y, s in pts]
        pts = pts + [(x, y, -s) for x, y, s in reversed(pts[:-1])]
        B(tube("sm", pts, .005, m["olive"], 4))
    B(K.lathe("bcn", [(.048, -.02), (.048, .035), (.040, .040), (.038, .080), (.022, .098), (0, .100)], D(5.30, 2.568), F.dir(0, 1), m["red_lamp"], 14, caps=False), K.lathe("bcb", [(.060, -.02), (.058, .018), (.046, .030)], D(5.30, 2.568), F.dir(0, 1), m["olive"], 14, caps=False))
    boom(b)


def boom(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    # tail drive shaft under its hinged cover, from the engine to the foot of the fin
    top = lambda x: 1.885 + (x - 6.1) * .0315          # noqa: E731
    st = [(5.88, .10, 1.80, 1.96), (6.00, .118, 1.70, 1.925), (6.12, .118, 1.66, 1.893)] + [(x, .115 - .006 * (x - 6.1) / 4.7, POD.sec(x)[2] - .035, top(x)) for x in (6.4, 7.6, 8.8, 10.0, 10.75)] + [(10.95, .085, 1.88, 2.052)]
    B(shell("UH1_Shaft", [(x, -w, w, y0, y1) for x, w, y0, y1 in st], m["skin"], .045))
    for x in (6.45, 7.32, 8.20, 9.08, 9.96, 10.72):          # hoops where the covers meet
        w = .118 - .006 * (x - 6.1) / 4.7
        y = POD.sec(x)[2]
        B(tube("hoop", [(x, y - .01, -w), (x, top(x) - .03, -w), (x, top(x) + .002, -w + .035), (x, top(x) + .002, w - .035), (x, top(x) - .03, w), (x, y - .01, w)], .006, m["olive"], 4))
    # fin: swept, thick at the root, with the angled gearbox's cover at its foot
    fin = [(1.76, 10.86, 11.56, .20), (1.95, 10.80, 11.82, .20), (2.10, 10.90, 11.97, .185), (2.40, 11.24, 12.17, .165), (2.80, 11.68, 12.45, .150), (3.08, 11.99, 12.62, .140), (3.26, 12.17, 12.67, .125), (3.32, 12.24, 12.64, .070)]
    B(K.foil("UH1_Fin", [(D(a, y), D(c, y), F.dir(0, 0, 1), th) for y, a, c, th in fin], m["skin"], 9))
    # gearbox at the fin's top with the rotor's shaft out to port, tail light, whip aerial
    B(K.lathe("tgb", [(0, -.13), (.06, -.125), (.085, -.09), (.092, .02), (.080, .085), (.055, .10), (.050, .22), (.040, .23), (.034, .30), (0, .30)], D(12.285, 3.215, -.03), F.dir(0, 0, -1), m["steel_d"], 18, caps=False))
    B(K.lathe("tgc", [(.052, -.10), (.075, -.08), (.075, .10), (.05, .13), (0, .135)], D(12.285, 3.225, 0), F.dir(-.35, .94), m["olive"], 16, caps=False))
    B(K.lathe("tlt", [(.026, -.02), (.026, .02), (.018, .034), (0, .038)], D(12.655, 3.12), F.dir(1, 0), m["lamp"], 10, caps=False))
    B(tube("whp", [(12.40, 3.30, .0), (12.44, 3.42, .0), (12.60, 4.42, .0)], .006, m["black"], 5, [.014, .009, .003]))
    # tail skid
    B(tube("skd", [(11.36, 1.67, 0), (11.62, 1.645, 0), (12.10, 1.600, 0), (12.60, 1.560, 0)], .022, m["steel_d"], 8, [.024, .024, .021, .017]), K.lathe("skb", [(0, -.03), (.03, -.02), (.032, .02), (0, .03)], D(12.60, 1.560), F.dir(1, -.08), m["steel"], 10, caps=False))
    # tailplane: an upside-down wing through the boom
    for sd in (1, -1):
        B(K.foil("UH1_Elev" + ("R" if sd > 0 else "L"), [(D(9.13, 1.560, sd * s), D(9.13 + c, 1.615, sd * s), F.dir(0, -1), t) for s, c, t in ((.10, .775, .105), (1.36, .775, .095), (1.392, .73, .030))], m["skin"], 9, -.018))
        B(tube("elf", [on(9.10, 1.575, sd, .004), on(9.45, 1.615, sd, .012), on(9.95, 1.635, sd, .004)], .016, m["olive"], 5))
    for x in (7.0, 8.4):          # belly drains and the blade aerial under the boom
        B(tube("drn", [(x, belly(x) + .01, 0), (x + .03, belly(x) - .05, 0)], .008, m["olive"], 5))
    B(K.foil("uhf", [(D(7.62, 1.012), D(7.84, 1.04), F.dir(0, 0, 1), .10), (D(7.74, .80), D(7.86, .81), F.dir(0, 0, 1), .10)], m["black"], 4))
    B(shell("dop", [(8.2, -.10, .10, 1.06, 1.115), (8.26, -.13, .13, 1.045, 1.115), (8.72, -.12, .12, 1.115, 1.18), (8.78, -.09, .09, 1.135, 1.19)], m["radome"], .03))


# --- skids -----------------------------------------------------------------------------------------------
SKID_S, SKID_R = 1.250, .047
CROSS = (1.985, 4.270)


def build_gear(b):
    m = b.m
    parts = []
    A = parts.append
    # tubes turned up in front, the wear shoe under them
    A(tube("skid", [(1.115, .325, SKID_S), (1.155, .262, SKID_S), (1.27, .175, SKID_S), (1.44, .095, SKID_S), (1.62, .055, SKID_S), (1.80, SKID_R + .001, SKID_S), (3.2, SKID_R + .001, SKID_S), (4.62, SKID_R + .001, SKID_S), (4.74, .062, SKID_S)], SKID_R, m["olive"], 12))
    A(K.lathe("skc", [(SKID_R + .002, -.02), (SKID_R + .002, .015), (.03, .03), (0, .034)], D(1.115, .325, SKID_S), F.dir(-.5, .85), m["steel_d"], 12, caps=False))
    A(box("shoe", (3.15, .007, SKID_S), (2.7, .014, .055), m["steel_d"], .004))
    for x in CROSS:
        A(K.lathe("ssl", [(.050, -.13), (.057, -.12), (.057, .12), (.050, .13)], D(x, SKID_R + .001, SKID_S), F.dir(1, 0), m["olive"], 12, caps=False))
        A(tube("sad", [(x, .06, SKID_S), (x, .14, SKID_S - .015)], .045, m["olive"], 10))
    A(tube("tow", [(2.55, .085, SKID_S), (2.55, .135, SKID_S), (2.62, .135, SKID_S), (2.62, .085, SKID_S)], .010, m["steel"], 5))
    # boarding step on struts from the cross tubes' line
    o.mirror_add(b, "body", parts)
    for x in CROSS:
        y = belly(x) - .020
        pts = [(x, .105, 1.243), (x, .185, 1.195), (x, .275, 1.110), (x, .350, .985), (x, .405, .825), (x, .435, .620), (x, y, .36), (x, y, 0)]
        pts = pts + [(a, q, -s) for a, q, s in reversed(pts[:-1])]
        b.add("body", tube("cross", pts, .036, m["olive"], 12))
        for sd in (1, -1):
            b.add("body", box("clm", (x, y + .012, sd * .36), (.13, .090, .10), m["steel_d"], .010))


# --- small things ------------------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        # the ventilator scoops over the chin windows
        x, y = .455, 1.345
        n = F.dir(-.55, .45, sd * .70).normalized()
        c = D(*on(x, y, sd, -.012))
        t = F.dir(1, .28, 0)
        t = (t - n * t.dot(n)).normalized()
        w = n.cross(t)
        L, W, H_ = .20, .062, .045
        top, base = [], []
        for i in range(7):
            u = i / 6
            hw = W * (1 - .55 * u * u)
            hh = H_ * (1 - u) ** .8
            top.append([c + t * (L * u - L * .4) + w * hw * math.cos(math.pi * j / 6) + n * hh * math.sin(math.pi * j / 6) for j in range(7)])
        vs = [p for r in top for p in r]
        ob = S.mesh_object("vsc", vs, [(i * 7 + j, i * 7 + j + 1, i * 7 + j + 8, i * 7 + j + 7) for i in range(6) for j in range(6)], m["olive"], True)
        if sum(f.normal.dot(n) for f in ob.data.polygons) < 0:
            ob.data.flip_normals()
        mo = S.mesh_object("vsm", [p + t * .012 for p in top[0]], [tuple(range(7))], m["black"], False)
        if mo.data.polygons[0].normal.dot(t) > 0:
            mo.data.flip_normals()
        B(ob, mo, S.tube("vsr", top[0], .006, 4, m["olive"], True))
        # position lights high and low, tie-down rings, grounding jack
        lamp = m["red_lamp" if sd < 0 else "green_lamp"]
        for x, y in ((2.485, 2.20), (1.80, .665)):
            p = on(x, y, sd, -.006)
            d = F.dir(0, .5 if y > 1 else -.5, sd)
            B(K.lathe("nvb", [(.038, -.01), (.040, .010), (.030, .016)], D(*p), d, m["olive"], 12, caps=False), K.lathe("nav", [(.027, .008), (.025, .028), (.014, .040), (0, .043)], D(*p), d, lamp, 12, caps=False))
        for x in (1.35, 4.85):
            p = on(x, .74, sd)
            B(tube("tdr", [(x - .03, .76, p[2] - sd * .01), (x - .025, .745, p[2] + sd * .03), (x + .025, .745, p[2] + sd * .03), (x + .03, .76, p[2] - sd * .01)], .007, m["steel"], 5))
        # the foot steps hung under the doors
        B(tube("stb", [(2.95, belly(2.95, .92) + .02, sd * .92), (2.95, .47, sd * 1.12)], .013, m["olive"], 6), tube("stb2", [(3.65, belly(3.65, .92) + .02, sd * .92), (3.65, .47, sd * 1.12)], .013, m["olive"], 6), box("stt", (3.30, .475, sd * 1.12), (.86, .018, .11), m["steel_d"], .005))
        # small half domes over the doors (drip-rail vents), roof rings
        x, y = 3.23, 2.135
        B(K.lathe("dom", [(.060, -.02), (.058, .015), (.040, .045), (0, .055)], D(*on(x, y, sd, -.004)), F.dir(-.25, .35, sd), m["olive"], 14, caps=False))
        B(K.lathe("lft", [(.050, .0), (.050, .012), (.030, .016), (.030, .002)], D(2.52, roof(2.52, .98) - .004, sd * .98), F.dir(0, .8, sd * .45), m["steel_d"], 14, caps=False))
    # wire cutters above and below the nose
    r = lambda x: roof(x)          # noqa: E731
    def blade(name, pts, t):
        ob = K.prism_side(name, F, pts, -t, t, m["black"])
        return ob
    B(blade("cut", [(1.36, r(1.36) - .02), (1.27, 2.55), (1.175, 2.745), (1.20, 2.775), (1.255, 2.755), (1.42, 2.60), (1.70, r(1.7) + .01), (1.66, r(1.66) - .02), (1.53, r(1.53) - .02), (1.45, 2.47), (1.40, 2.52), (1.36, 2.54), (1.44, r(1.44) - .02)], .010))
    B(blade("cut2", [(.52, belly(.52) + .02), (.44, .54), (.36, .385), (.385, .350), (.43, .375), (.56, .51), (.90, belly(.9) - .005), (.86, belly(.86) + .02), (.70, belly(.7) + .02), (.56, .585), (.53, .56), (.58, belly(.58) + .02)], .010))
    B(tube("wdf", [(1.16, r(1.16) + .004, 0), (1.05, r(1.05) + .010, 0), (.85, r(.85) + .010, 0), (.70, r(.70) + .010, 0)], .013, m["olive"], 5))          # deflector down the windscreen's middle post
    # FM homing blade on the roof with the pitot tube ahead of it, whip, GPS and loop domes
    B(K.foil("fmb", [(D(1.835, r(1.9) - .02), D(2.105, r(2.1) - .02), F.dir(0, 0, 1), .14), (D(1.865, 2.71), D(2.045, 2.71), F.dir(0, 0, 1), .14), (D(1.88, 2.722), D(2.03, 2.722), F.dir(0, 0, 1), .05)], m["olive"], 6))
    B(tube("ptm", [(1.60, r(1.6, ) - .01, .30), (1.58, 2.50, .30)], .016, m["olive"], 7), tube("ptt", [(1.72, 2.50, .30), (1.40, 2.50, .30), (1.20, 2.50, .30)], .013, m["steel_d"], 8, [.010, .015, .010]))
    B(shell("adf", [(2.12, -.14, .14, r(2.3) - .02, r(2.3) + .015), (2.22, -.17, .17, r(2.3) - .02, r(2.3) + .045), (2.48, -.17, .17, r(2.4) - .02, r(2.3) + .040), (2.62, -.13, .13, r(2.5) - .02, r(2.5) + .012)], m["radome"], .03))
    B(tube("vhw", [(2.75, r(2.75) - .01, -.42), (2.75, 2.47, -.42)], .026, m["black"], 10, [.036, .026]))
    # belly: landing and search lights, cargo hook on its beam, beacon, drains
    for x, s, rr in ((1.46, .26, .085), (1.46, -.26, .085)):
        B(K.lathe("ll", [(rr, -.02), (rr + .010, .016), (rr - .006, .024), (rr - .012, .008), (0, .003)], D(x, belly(x, s), s), F.dir(-.22, -1), m["lamp"], 18, caps=False))
    B(K.lathe("bbc", [(.048, -.01), (.045, .035), (.03, .055), (0, .06)], D(4.75, belly(4.75), 0), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    B(box("hkb", (3.62, belly(3.62) + .0, 0), (.34, .05, .22), m["steel_d"], .01), tube("hks", [(3.62, belly(3.62), 0), (3.62, .39, 0)], .030, m["steel"], 8), tube("hkc", [(3.59, .40, 0), (3.575, .345, 0), (3.62, .315, 0), (3.67, .345, 0), (3.665, .385, 0)], .014, m["steel"], 7))
    for x, s in ((2.7, .35), (4.9, -.25), (5.4, .20)):
        B(tube("drn", [(x, belly(x, s) + .01, s), (x + .03, belly(x, s) - .06, s)], .009, m["olive"], 5))
    # filler cap, grab handles and louvres on the engine room's sides
    B(K.lathe("fcp", [(.062, 0), (.060, .010), (.02, .014), (0, .014)], D(*on(4.66, 1.28, 1, -.002)), F.dir(.25, 0, 1), m["steel_d"], 16, caps=False))
    for sd in (1, -1):
        for x, y in ((4.62, 1.72), (4.62, 1.02)):
            B(tube("ghd", [on(x, y, sd, 0), on(x, y, sd, .035), on(x + .01, y + .13, sd, .035), on(x + .01, y + .13, sd, 0)], .008, m["olive"], 5))
        for i in range(6):
            B(box("lvr", on(5.18 + i * .052, 1.60, sd, -.002), (.018, .16, .012), m["black"], .002))


def build_pods(b):
    """Nineteen-tube rocket pods on the beams at the forward hard points."""
    m = b.m
    b.tubes = []
    parts = []
    A = parts.append
    x0, x1, y, s, r = 1.20, 2.72, .560, 1.660, .200
    A(K.lathe("pod", [(r * .97, .0), (r, .012), (r, x1 - x0 - .02), (r * .96, x1 - x0), (r * .5, x1 - x0 + .002)], D(x0, y, s), F.dir(1, 0), m["olive"], 24, caps=False))
    for x in (1.62, 2.38):
        A(K.lathe("pbd", [(r + .001, -.022), (r + .007, -.018), (r + .007, .018), (r + .001, .022)], D(x, y, s), F.dir(1, 0), m["steel_d"], 24, caps=False))
    hex_ = [(0, 0)] + [(q * math.sin(math.radians(a0 + 360 * k / n)), q * math.cos(math.radians(a0 + 360 * k / n))) for q, n, a0 in ((.0815, 6, 0), (.1555, 12, 15)) for k in range(n)]
    for yy, ss in hex_:
        A(K.lathe("ptb", [(.0365, .0), (.0405, -.006), (.0405, .03), (.0365, .03), (.0365, .25), (0, .25)], D(x0, y + yy, s + ss), F.dir(1, 0), m["black"], 12, caps=False))
        A(K.lathe("prk", [(.0, .055), (.012, .065), (.026, .11), (.0345, .17), (.0345, .25)], D(x0, y + yy, s + ss), F.dir(1, 0), m["round"], 10, caps=False))
        A(K.lathe("ptr", [(.0380, -.02), (.0380, .010), (.0310, .012), (.0300, .002), (0, .002)], D(x1, y + yy, s + ss), F.dir(1, 0), m["black"], 10, caps=False))
    for xx, ff in ((x0 + .010, -1), (x1 - .004, 1)):          # plates the tubes come through
        A(S.mesh_object("ppl", [D(xx, y + r * .97 * math.sin(2 * math.pi * i / 24), s + r * .97 * math.cos(2 * math.pi * i / 24)) for i in range(24)], [tuple(range(24)) if ff < 0 else tuple(reversed(range(24)))], m["olive"], False))
        pl = parts[-1]
        if pl.data.polygons[0].normal.dot(F.dir(ff, 0)) < 0:
            pl.data.flip_normals()
    # rack over the pod, beam in to the hull, its strut and sway braces
    A(shell("rck", [(1.62, s - .045, s + .045, y + r + .012, y + r + .085), (1.67, s - .055, s + .055, y + r + .012, y + r + .095), (2.36, s - .055, s + .055, y + r + .012, y + r + .095), (2.42, s - .045, s + .045, y + r + .012, y + r + .085)], m["olive"], .02))
    for x in (1.78, 2.28):
        for q in (-1, 1):
            A(tube("swy", [(x, y + r + .05, s + q * .04), (x, y + r + .03, s + q * .085), (x, y + .168, s + q * .118)], .008, m["steel"], 6))
        A(tube("bem", [(x, y + r + .055, s), (x, y + r + .055, 1.30), (x, .790, POD.half(x, .790) - .02)], .032, m["olive"], 10))
        A(tube("str", [(x, y + r + .02, s - .06), (x, POD.sec(x)[0] + .10, POD.half(x, POD.sec(x)[0] + .10) - .01)], .018, m["olive"], 8))
        A(box("hpt", (x, .790, POD.half(x, .790) + .004), (.12, .12, .030), m["steel_d"], .006))
    A(tube("cbl", [(2.03, y + r + .08, s - .04), (2.05, .90, 1.40), (2.03, .84, POD.half(2.03, .84) - .005)], .009, m["black"], 5))
    b.pod_muzzle = D(x0, y, s)
    o.mirror_add(b, "body", parts)


GUN_X, GUN_Y, GUN_S = 1.240, .865, 2.085          # the pilot's miniguns: muzzles, their line
ARM_X, ARM_Y = 1.990, .915


def build_guns(b):
    """The M21 system's miniguns outboard of the pods (DCS UH-1H manual, figures 8.2 and 8.3): a stout arm over
    the pod's rack, a turret at its end, the gun hung on the turret, the feed chute out of the hull over it all."""
    m = b.m
    b.gun_muzzle, b.gun_axis = {}, {}
    up, side = F.dir(0, 1), lambda sd: F.dir(0, 0, sd)          # noqa: E731
    parts = []
    A = parts.append
    r = POD.half(ARM_X, ARM_Y)
    A(K.prism_side("arm", F, K.round_poly([(ARM_X - .085, ARM_Y - .050), (ARM_X + .085, ARM_Y - .050), (ARM_X + .085, ARM_Y + .055), (ARM_X - .085, ARM_Y + .055)], .030), r - .03, GUN_S - .155, m["olive"]))
    for s, e in ((r + .012, .024), (1.50, .012), (GUN_S - .215, .014)):          # root flange, ribs
        A(K.prism_side("arf", F, K.round_poly([(ARM_X - .085 - e, ARM_Y - .050 - e), (ARM_X + .085 + e, ARM_Y - .050 - e), (ARM_X + .085 + e, ARM_Y + .055 + e), (ARM_X - .085 - e, ARM_Y + .055 + e)], .035), s - .014, s + .014, m["olive"]))
    for q in (-1, 1):
        for y in (ARM_Y - .058, ARM_Y + .063):
            A(K.lathe("arb", [(.010, 0), (.010, .010), (0, .012)], D(ARM_X + q * .092, y, r + .024), side(1), m["steel"], 6, smooth=False, caps=False))
    A(K.prism_front("arw", F, [(r - .02, ARM_Y - .16), (r + .10, ARM_Y - .052), (r - .02, ARM_Y - .052)], ARM_X - .012, ARM_X + .012, m["olive"]))
    # the turret: azimuth drum at the arm's end, the elevation gear beside the gun
    ts = GUN_S - .140
    A(K.lathe("trd", [(0, -.086), (.052, -.085), (.062, -.074), (.062, -.060), (.082, -.056), (.082, .058), (.074, .066), (.074, .084), (.060, .092), (0, .093)], D(ARM_X, ARM_Y, ts), up, m["olive"], 22, caps=False))
    for i in range(6):
        t = 2 * math.pi * i / 6
        A(K.lathe("trs", [(.007, 0), (.007, .006), (0, .007)], D(ARM_X + .067 * math.cos(t), ARM_Y + .084, ts + .067 * math.sin(t)), up, m["steel"], 6, smooth=False, caps=False))
    A(K.lathe("tel", [(.050, .0), (.050, .070), (.044, .078), (0, .078)], D(ARM_X, GUN_Y, ts + .010), side(1), m["steel_d"], 18, caps=False))
    A(tube("tcb", [(ARM_X + .06, ARM_Y + .070, r + .02), (ARM_X + .07, ARM_Y + .078, 1.50), (ARM_X + .06, ARM_Y + .082, ts - .10), (ARM_X + .055, ARM_Y + .10, ts - .02)], .009, m["black"], 6))
    # the port in the narrow panel the ammunition comes out of
    px, py = 2.300, 1.050
    A(box("fpo", (px, py, POD.half(px, py) + .004), (.150, .100, .024), m["steel_d"], .010))
    o.mirror_add(b, "body", parts)
    for sd, nm in ((1, "R"), (-1, "L")):
        A = lambda *q: b.add("m134_" + nm, *q)          # noqa: E731
        s = sd * GUN_S
        o.m134(b, "m134_" + nm, "barrels_" + nm, GUN_X, GUN_Y, sd, GUN_S, hider=False)
        # cradle: a saddle under the housing, cheeks fore and aft, the elevation pin
        A(box("gcr", (ARM_X + .005, GUN_Y - .086, s - sd * .010), (.270, .018, .130), m["olive"], .005))
        for x in (ARM_X - .115, ARM_X + .125):
            A(box("gck", (x, GUN_Y - .045, s - sd * .068), (.030, .090, .020), m["olive"], .004))
        A(tube("gej", [(GUN_X + .760, GUN_Y - .02, s + sd * .055), (GUN_X + .770, GUN_Y - .10, s + sd * .085), (GUN_X + .790, GUN_Y - .19, s + sd * .10)], .028, m["steel_d"], 8))
        p = [D(px, py, sd * (POD.half(px, py) + .005)), D(px - .015, py + .045, sd * 1.36), D(px - .060, py + .060, sd * 1.58), D(px - .140, py + .050, sd * 1.78), D(px - .235, py + .010, sd * 1.93), D(GUN_X + .770, GUN_Y + .110, sd * (GUN_S - .085)), D(GUN_X + .760, GUN_Y + .060, sd * (GUN_S - .085))]
        A(*O.chute(p, .046, m["steel_d"], m["black"]))
        b.gun_muzzle[nm] = D(GUN_X - .010, GUN_Y, s)
        b.gun_axis[nm] = D(GUN_X + .30, GUN_Y, s)


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN, R_TAIL = 7.355, 1.295


def bar(name, R, r0, r1, t0, t1, z0, z1, mat):
    vs = [R(r, t, z) for z in (z0, z1) for r, t in ((r0, t0), (r1, t0), (r1, t1), (r0, t1))]
    ob = S.mesh_object(name, vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)
    S.fix_normals(ob)
    return ob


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
    """The two-blade teetering head: forged yoke on its trunnion, grips with drag braces, the stabiliser bar
    square to the blades on its frame, and the long tubes from swashplate levers up to both."""
    m = b.m
    up = MAST
    e1 = Vector((0, 1, 0))
    e1 = (e1 - up * e1.dot(up)).normalized()          # a blade along the nose
    e2 = up.cross(e1)
    H = HUB
    dk, st, od = m["hub"], m["steel"], m["steel_d"]
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    W = lambda r, t, z: H + e1 * r + e2 * t + up * z                    # noqa: E731
    # mast up through a rubber boot, collar, scissors hub, retaining nut
    A(K.lathe("mast", [(.052, -1.12), (.052, -.30), (.060, -.28), (.060, .10), (.052, .11), (.052, .20), (.034, .21), (.034, .27), (0, .27)], H, up, st, 18, caps=False))
    A(K.lathe("boot", [(.055, -.62)] + [(.092 if i % 2 else .070, -.63 - i * .0145) for i in range(13)] + [(.075, -.83), (.055, -.83)], H, up, m["rubber"], 18, caps=False))
    A(K.lathe("clr", [(.055, -.42), (.085, -.415), (.090, -.38), (.085, -.345), (.055, -.34)], H, up, dk, 16, caps=False))
    # trunnion and yoke
    A(K.lathe("trn", [(0, -.235), (.045, -.233), (.050, -.21), (.080, -.205), (.082, -.14), (.055, -.13), (.055, .13), (.082, .14), (.080, .205), (.050, .21), (.045, .233), (0, .235)], H, e2, dk, 14, caps=False))
    yk = [(-.62, -.075), (-.36, -.085), (-.20, -.150), (.20, -.150), (.36, -.085), (.62, -.075), (.62, .075), (.36, .085), (.20, .150), (-.20, .150), (-.36, .085), (-.62, .075)]
    A(slab("yoke", W, yk, -.052, .052, dk))
    A(slab("yoke2", W, [(-.17, -.115), (.17, -.115), (.17, .115), (-.17, .115)], -.095, .095, dk))
    for k in range(2):
        sg = 1 if k == 0 else -1
        R = lambda r, t=0.0, z=0.0, sg=sg: H + e1 * sg * r + e2 * sg * t + up * z                    # noqa: E731  t towards the leading edge (anticlockwise)
        # grip: round barrel over the yoke's spindle, forked at the blade bolt
        A(S.tube("grp", [R(.33), R(.36), R(.44), R(.62), R(.72), R(.80)], .1, 16, dk, True, [.088, .108, .112, .104, .098, .080]))
        A(K.lathe("grs", [(.110, -.018), (.120, -.012), (.120, .012), (.110, .018)], R(.42), e1 * sg, st, 16, caps=False))
        A(slab("frk", R, [(.66, -.10), (.86, -.125), (1.00, -.075), (1.03, 0), (1.00, .075), (.86, .125), (.66, .10)], .040, .078, dk))
        A(slab("frk2", R, [(.66, -.10), (.86, -.125), (1.00, -.075), (1.03, 0), (1.00, .075), (.86, .125), (.66, .10)], -.078, -.040, dk))
        A(K.lathe("bbt", [(0, -.125), (.035, -.123), (.052, -.10), (.055, .085), (.085, .090), (.088, .118), (.045, .128), (.040, .150), (0, .152)], R(.915, .0, 0), up, dk, 14, caps=False))
        # drag brace from the grip's arm to the trailing edge
        A(S.tube("dbr", [R(.70, -.15, .0), R(.86, -.235, .0), R(1.12, -.275, .0), R(1.30, -.285, .0)], .017, 7, st, True, [.024, .017, .017, .024]))
        A(bar("dba", R, .64, .74, -.17, -.06, -.030, .030, dk))
        A(K.lathe("dbn", [(.026, -.05), (.026, .05)], R(1.0, -.258, 0), (R(1.12, -.275) - R(.86, -.235)).normalized(), dk, 6))
        A(bar("dbt", R, 1.24, 1.36, -.315, -.255, -.030, .030, dk))
        # pitch horn ahead of the grip with its rod up to the mixing lever
        A(slab("hrn", R, [(.42, .08), (.56, .08), (.40, .265), (.32, .285), (.30, .245)], -.028, .028, dk))
        # blade: thick doubled root plates, straight to the tip with ten degrees of washout
        tw = lambda r: math.radians(8.0 - 9.5 * (r - 1.0) / (R_MAIN - 1.0))          # noqa: E731

        def bs(r, lead, trail, th, sg=sg):
            q = tw(r)
            z = .004 * (r - 1) + .010 * max(r - 1, 0)          # a little coning
            t_ = e2 * sg * math.cos(q) + up * math.sin(q)
            c = R(r, 0, z)
            n = (e1 * sg).cross(t_)
            n = n if n.dot(up) > 0 else -n
            return (c + t_ * lead, c - t_ * trail, n, th)
        sec = [bs(.80, .100, .135, .175), bs(.98, .118, .215, .160), bs(1.22, .133, .36, .135), bs(1.42, .133, .400, .122)] + [bs(r, .133, .400, .118) for r in (2.0, 3.2, 4.4, 5.6, 6.7)] + [bs(7.25, .133, .400, .110), bs(R_MAIN - .015, .130, .395, .075), bs(R_MAIN, .110, .37, .030)]
        A(K.foil("UH1_Blade", sec, m["blade"], 8))
        for i, (r0, r1, w) in enumerate(((.86, 1.92, .165), (.86, 1.66, .235), (.86, 1.42, .31))):          # stepped doublers at the root
            pts = [(r0, .098), (r0 + .3, .112), (r1 - .05, .100), (r1, .06), (r1, .02 - w * .6), (r1 - .06, .04 - w), (r0 + .3, .04 - w), (r0, -.09)]
            for z, zz in ((1, .057 + .004 * (2 - i) * 0 + i * .003), (-1, .057 + i * .003)):
                q = tw(1.3)
                vs = [R(r, t * math.cos(q), .010 * (r - 1) + t * math.sin(q) + z * (zz + .010 - abs(t + .05) * .10)) for r, t in pts]
                pl = S.mesh_object("dbl", vs, [tuple(range(len(vs)))], m["blade"], False)
                if pl.data.polygons[0].normal.dot(up * z) < 0:
                    pl.data.flip_normals()
                A(pl)
        # trim tab, tip weight cover
        e = [bs(q, .133, .398, .05)[1] for q in (5.35, 5.75)]
        d = -e2 * sg
        tab = S.mesh_object("tab", [e[0], e[0] + d * .055, e[1] + d * .055, e[1]], [(0, 1, 2, 3)], m["blade"], False)
        S.solidify(tab, .005)
        S.apply_mods(tab)
        A(tab)
        # stabiliser bar: frame on the trunnion's ends, tube and weight square to the blades
        Q = lambda t, r=0.0, z=0.0, sg=sg: H + e2 * sg * t + e1 * r + up * z                    # noqa: E731
        for r in (-.062, .062):
            A(S.tube("sbf", [Q(.0, r, .285), Q(.22, r, .300), Q(.40, r * .6, .365)], .017, 7, dk, True, [.022, .020, .016]))
        A(S.tube("sbt", [Q(.36, 0, .350), Q(.48, 0, .392), Q(1.30, 0, .420)], .018, 9, m["steel"], True, [.030, .020, .016]))
        A(K.lathe("sbw", [(0, -.05), (.022, -.048), (.050, -.012), (.052, .012), (.024, .045), (.012, .06), (0, .062)], Q(1.33, 0, .421), e2 * sg, dk, 14, caps=False))
        A(bar("sbx", lambda r, t, z, Q=Q: Q(t, r, z), -.085, .085, .175, .235, .262, .322, dk))
        # damper lever down from the frame, the mixing lever and its short rod to the pitch horn
        A(S.tube("sbp", [Q(.205, .0, .29), Q(.235, .0, .06)], .013, 7, st, True))
        A(S.tube("mxl", [Q(.235, -.10, .060), Q(.245, .10, .060)], .020, 7, dk, True))
        A(S.uv_sphere("mxb", Q(.245, .10, .060), .028, 9, 6, dk))
        A(S.tube("mxr", [Q(.245, .10 * 1, .060), Q(.255, .315, .0)], .011, 6, st, True))
        # long tubes down to the scissors' ends over the swashplate
        A(S.tube("ptr", [Q(.245, -.09, .055), Q(.160, -.06, -.70)], .015, 8, m["steel"], True, [.017, .013]))
        A(S.uv_sphere("ptu", Q(.245, -.09, .055), .026, 8, 6, dk))
        A(S.uv_sphere("ptl", Q(.160, -.06, -.70), .026, 8, 6, dk))
        # scissors: levers on the mast sleeve, links to the turning ring
        A(slab("scl", lambda r, t, z, Q=Q: Q(t, r, z), [(-.085, .05), (.035, .05), (.030, .185), (-.085, .185)], -.735, -.700, dk))
        A(S.tube("sck", [Q(.165, .02, -.72), Q(.200, .02, -.905)], .014, 6, st, True))
        A(S.uv_sphere("scu", Q(.200, .02, -.905), .024, 8, 6, dk))
        A(bar("drv", R, .045, .20, -.032, .032, -.408, -.352, dk))          # drive link collar arms
        A(S.uv_sphere("drb", R(.205, 0, -.38), .034, 9, 6, dk))
    A(slab("sbc", W, [(-.105, -.12), (.105, -.12), (.105, .12), (-.105, .12)], .255, .300, dk))
    A(S.tube("sbl", [W(-.06, 0, .10), W(-.045, 0, .27)], .020, 6, dk, True))
    A(S.tube("sbl2", [W(.06, 0, .10), W(.045, 0, .27)], .020, 6, dk, True))
    A(K.lathe("slv", [(.056, -.86), (.105, -.855), (.110, -.76), (.090, -.74), (.090, -.69), (.056, -.685)], H, up, dk, 18, caps=False))
    A(K.lathe("swr", [(.12, -.895), (.225, -.895), (.235, -.905), (.235, -.930), (.225, -.940), (.12, -.940), (.12, -.895)], H, up, dk, 26, caps=False))
    # what does not turn: the lower ring, its support and the three control rods
    B = lambda ob: b.add("top", ob)             # noqa: E731
    B(K.lathe("swf", [(.09, -.945), (.215, -.945), (.228, -.955), (.228, -.985), (.200, -1.0), (.12, -1.01), (.105, -1.13), (.066, -1.13), (.060, -.945)], H, up, m["steel_d"], 26, caps=False))
    for a, L in ((20, .27), (140, .27), (255, .25)):
        u = e1 * math.cos(math.radians(a)) + e2 * math.sin(math.radians(a))
        p = H + u * .25 + up * -.968
        q = H + u * .150 + up * -1.17
        B(S.tube("csa", [H + u * .19 + up * -.968, H + u * L + up * -.968], .020, 7, m["steel_d"], True))
        B(S.uv_sphere("csb", p, .026, 8, 6, st))
        B(S.tube("csr", [p, q], .013, 7, st, True))


def tail_rotor(b):
    m = b.m
    ax = Vector((-1, 0, 0))                         # out of the port side
    H = TR_HUB
    u0 = F.dir(-.62, .785).normalized()
    A = lambda ob: b.add("tailrotor", ob)             # noqa: E731
    dk, st = m["hub"], m["steel"]
    A(K.lathe("tsh", [(.030, -.14), (.030, -.03), (.055, -.028), (.055, .028), (.034, .032), (.034, .09), (.020, .095), (.020, .145), (0, .147)], H, ax, st, 14, caps=False))
    for sg in (1, -1):
        d = u0 * sg
        t = ax.cross(d)                             # way of the leading edge
        R = lambda r, tt=0.0, z=0.0, d=d, t=t: H + d * r + t * tt + ax * z                    # noqa: E731
        A(slab("tyk", R, [(0, -.055), (.10, -.045), (.20, -.030), (.20, .030), (.10, .045), (0, .055)], -.022, .022, dk))
        A(S.tube("tgr", [R(.12), R(.16), R(.26), R(.30)], .03, 10, dk, True, [.034, .040, .038, .030]))
        A(slab("tfk", R, [(.24, -.05), (.36, -.065), (.40, -.02), (.40, .03), (.36, .05), (.24, .04)], .014, .030, dk))
        A(slab("tfk2", R, [(.24, -.05), (.36, -.065), (.40, -.02), (.40, .03), (.36, .05), (.24, .04)], -.030, -.014, dk))
        for q in (-.03, .025):
            A(S.cylinder("tbt", R(.345, q, -.040), R(.345, q, .040), .012, None, 6, st))
        A(S.tube("tph", [R(.20, .03, .02), R(.17, .10, .06)], .012, 6, dk, True))
        A(S.tube("tpl", [R(.17, .10, .06), R(.05, .085, .115)], .009, 6, st, True))
        A(S.tube("tcr", [R(0, 0, .115), R(.05, .085, .115)], .013, 6, dk, True))

        def bs(r, lead, trail, th, tw):
            q = math.radians(tw)
            t_ = t * math.cos(q) + ax * math.sin(q) * .6
            n = d.cross(t_)
            n = n if n.dot(ax) > 0 else -n
            return (R(r) + t_ * lead, R(r) - t_ * trail, n, th)
        A(K.foil("UH1_TBlade", [bs(.30, .035, .055, .20, 6), bs(.42, .055, .115, .16, 6), bs(.56, .062, .151, .14, 5), bs(.95, .062, .151, .13, 2), bs(R_TAIL - .02, .062, .151, .11, 0), bs(R_TAIL, .05, .14, .05, 0)], m["blade"], 6))
        A(S.tube("ttp", [bs(1.10, .064, .151, .1, 1)[0], bs(1.27, .064, .151, .1, 0)[0]], .006, 4, m["pred"], True))

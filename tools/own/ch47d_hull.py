"""CH-47D Chinook outside, our own model, measured off Boeing's general arrangement drawing 145X1001
(134.9 px/m: side, top, front) with the details from photos of US Army CH-47Ds.

Drawing frame: x aft of the nose tip, y above WL 0, s starboard, metres. The model's origin is on the
ground half way between the rotors."""
import math

import bpy
from mathutils import Matrix, Vector

import heli_lib as S
import mil_lib as K
import own_lib as O
from own_lib import rect, shrink

F = K.Frame(7.5825, -1.728, 1.85)            # nose-up 1 deg 51 min on its wheels
D = F.D
HUB_F, HUB_A = D(1.655, 2.568), D(13.51, 3.992)
MAST_F, MAST_A = (F.dir(-math.sin(math.radians(a)), math.cos(math.radians(a))) for a in (9.0, 4.0))
kit = K.Kit(F)
tube, box, shell, xs, Build = kit.tube, kit.box, kit.shell, K.xs, K.Build
ground = lambda x: -1.728 + (x - 7.5825) * math.tan(F.p)          # noqa: E731

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([
    (-.020, -.200, -.170, -.140, .030, 2.0, 2.0),
    (0.000, -.305, -.175, -.050, .200, 2.2, 2.2),
    (0.050, -.410, -.180, .030, .400, 2.4, 2.4),
    (0.100, -.490, -.180, .085, .530, 2.5, 2.5),
    (0.200, -.580, -.170, .165, .690, 2.5, 2.6),
    (0.350, -.680, -.160, .245, .805, 2.5, 2.7),
    (0.500, -.745, -.150, .305, .880, 2.5, 2.8),
    (0.620, -.790, -.140, .350, .925, 2.5, 2.9),
    (0.800, -.845, -.120, .640, .985, 2.4, 3.1),
    (0.900, -.872, -.110, .810, 1.012, 2.5, 3.2),
    (1.000, -.897, -.100, .980, 1.038, 2.7, 3.3),
    (1.060, -.910, -.095, 1.055, 1.053, 2.8, 3.4),
    (1.200, -.935, -.085, 1.165, 1.083, 3.0, 3.6),
    (1.400, -.967, -.070, 1.275, 1.123, 3.2, 3.9),
    (1.600, -.993, -.055, 1.340, 1.163, 3.3, 4.2),
    (1.850, -1.018, -.040, 1.387, 1.210, 3.4, 4.5),
    (2.300, -1.042, -.015, 1.422, 1.288, 3.55, 5.0),
    (3.000, -1.055, .000, 1.435, 1.352, 3.7, 5.5),
    (3.500, -1.062, .000, 1.434, 1.3716, 3.7, 5.6),
    (10.80, -1.066, .000, 1.412, 1.3716, 3.7, 5.6),
    (11.72, -1.058, .000, 1.405, 1.3716, 3.7, 5.6),
    (12.10, -1.005, .040, 1.398, 1.3716, 3.7, 5.4),
    (12.50, -.915, .110, 1.390, 1.3716, 3.6, 5.0),
    (13.00, -.765, .220, 1.375, 1.370, 3.5, 4.5),
    (13.50, -.580, .340, 1.340, 1.360, 3.4, 4.0),
    (14.00, -.345, .470, 1.285, 1.330, 3.2, 3.5),
    (14.50, -.040, .610, 1.205, 1.262, 3.0, 3.1),
    (14.90, .290, .720, 1.110, 1.120, 2.8, 2.8),
    (15.15, .540, .790, 1.030, .945, 2.6, 2.6),
    (15.30, .710, .840, .970, .760, 2.4, 2.4),
    (15.38, .795, .865, .935, .570, 2.2, 2.2),
    (15.43, .850, .880, .910, .300, 2.0, 2.0),
    (15.45, .872, .880, .888, .080, 2.0, 2.0),
])
# the inside: thin walls round the cockpit, thick frames round the cabin, the lip of the tail left solid
BULK = 2.36                                   # where cockpit turns into cabin
FLOOR = -.750
CORE = K.Loft([
    (0.120, -.440, -.180, .040, .480, 2.4, 2.5), (0.350, -.630, -.160, .195, .755, 2.5, 2.7), (0.620, -.735, -.140, .300, .875, 2.5, 2.9), (0.800, -.785, -.120, .575, .935, 2.4, 3.1),
    (1.000, -.830, -.100, .925, .988, 2.7, 3.3), (1.200, -.850, -.085, 1.110, 1.033, 3.0, 3.6), (1.600, -.850, -.055, 1.285, 1.113, 3.3, 4.2), (2.100, -.850, -.020, 1.340, 1.190, 3.5, 5.0),
    (2.300, -.830, -.010, 1.340, 1.215, 3.5, 6.0), (2.700, -.800, .000, 1.300, 1.235, 3.5, 7.0), (3.500, -.800, .000, 1.290, 1.245, 3.5, 7.0), (11.72, -.800, .000, 1.270, 1.245, 3.5, 7.0),
    (12.60, -.800, .050, 1.250, 1.245, 3.4, 6.5), (13.30, -.620, .250, 1.200, 1.235, 3.3, 4.6), (14.00, -.330, .450, 1.130, 1.205, 3.1, 3.5), (14.60, .060, .600, 1.040, 1.100, 2.9, 3.0), (15.06, .480, .730, .950, .880, 2.7, 2.7),
])
o = O.Own(F, POD, "CH47", 24)
on, panel_on, side_cut, front_cut, rings, frame_line, belly, roof = o.on, o.panel_on, o.side_cut, o.front_cut, o.rings, o.frame_line, o.belly, o.roof

# --- openings ------------------------------------------------------------------------------------
HATCH = rect((2.53, 3.36), (.045, .700))                  # port: the gunner's window
DOORX, DOORY = (2.49, 3.42), (-.745, .945)               # starboard crew door, split at the sill
SPLIT = .015
PORT_X, PORT_Y, PORT_R = (5.02, 7.045, 9.07, 11.14), .37, .245
WUP = [(1.285, .885), (1.590, .885), (1.735, .530), (1.645, .315), (1.085, .315)]
WLO = [(1.030, .235), (1.630, .235), (1.400, -.375), (.810, -.375)]
CDOOR = [(1.235, .930), (1.625, .930), (1.795, .530), (1.440, -.425), (.755, -.425)]          # the jettisonable door round them
W_MID = [(-.230, .335), (.230, .335), (.230, .880), (-.230, .880)]
W_SIDE = [(.290, .345), (.995, .270), (.865, .875), (.310, .875)]
W_ROOF = [(.360, .945), (.950, .945), (.620, 1.215), (.360, 1.075)]
_CE = [(x, y, POD.half(x, y)) for x, y in ((.880, .225), (.800, -.090), (.700, -.400))]          # its outer edge, 5 cm ahead of the door's window
CHIN = [(.840, .235)] + [(round(s, 3), y) for _, y, s in _CE] + [(.735, -.640), (.540, -.742), (.260, -.770), (.260, -.505), (.490, -.400), (.700, -.200), (.830, .060)]
HINGE = (11.76, -.760)
R_END, R_LOW = (14.12, .100), (14.25, -.200)
SLOPE = (R_END[1] - HINGE[1]) / (R_END[0] - HINGE[0])
RAMP_DEG = 29.0
ROPE = (15.34, .800)
N = 24
QUILT = .585


def pod_xs():
    return [-.02, 0, .02, .05, .1, .15, .2, .28, .35, .42, .5, .56, .62, .68, .74, .8, .85, .9, .95] + xs(1.0, 1.8, .1) + [1.95, 2.1, 2.3, 2.6, 3.0, 3.5, 4.5, 5.5, 7.0, 8.5, 10.0, 10.8, 11.3, 11.72, 11.95, 12.2, 12.5, 12.75, 13.0, 13.25, 13.5, 13.75, 14.0, 14.2, 14.35, 14.5, 14.7, 14.9, 15.05, 15.15, 15.23, 15.3, 15.35, 15.38, 15.41, 15.43, 15.45]


def core_xs():
    return [.12, .2, .35, .5, .62, .7, .8, .9, 1.0, 1.1, 1.2, 1.4, 1.6, 1.85, 2.1, 2.3, BULK] + [BULK + QUILT * i for i in range(1, 16)] + [11.72, 12.2, 12.6, 13.0, 13.3, 13.65, 14.0, 14.3, 14.6, 14.85, 15.06]


def disc(x, y, r, n=20):
    return K.disc_poly(x, y, r, n)


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("CH47_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    K.boolean(outer, K.skin("core", F, CORE, core_xs(), N, inn))
    # the ramp and the cargo door above it, cut out of the solid tail
    ra = K.prism_side("c", F, [(12.72, HINGE[1] + SLOPE * (12.72 - HINGE[0])), R_END, R_LOW, (14.7, -1.5), (12.72, -1.5)], -2, 2, edge)
    K.boolean(ra, K.prism_side("c", F, [HINGE, (12.9, HINGE[1] + SLOPE * (12.9 - HINGE[0])), (12.9, -1.5), (HINGE[0], -1.5)], -1.16, 1.16, edge), 'UNION')
    dc = K.prism_side("c", F, [R_END, (14.45, .345), (14.75, .570), (15.0, .735), (15.15, .800), (15.28, .825), (15.7, .830), (15.7, -1.5), (14.7, -1.5), R_LOW], -2, 2, edge)
    ramp, door = K.copy(solid, "CH47_RampSkin"), K.copy(solid, "CH47_CargoDoor")
    K.boolean(outer, K.copy(ra, "c"))
    # (the hull's own cut starts a little inside the ramp's, or slivers stay on the line between them)
    K.boolean(outer, K.prism_side("c", F, [(13.9, .0), (14.12, .101), (14.45, .345), (14.75, .570), (15.0, .735), (15.15, .800), (15.28, .825), (15.7, .830), (15.7, -1.6), (13.9, -1.6)], -2, 2, edge))
    K.boolean(ramp, ra, 'INTERSECT')
    K.boolean(door, dc, 'INTERSECT')
    K.boolean(door, K.skin("c", F, K.Loft(POD.st, .055), [x for x in ax if 13.4 < x < 15.35], N, m["ramp"]))
    # the ramp is hollow from its aft end: the cargo door slides in there
    hol = K.skin("c", F, K.Loft(POD.st, .035), [x for x in ax if 11.9 < x < 14.8], N, m["duct"])
    fl = lambda x, d: (x + d * math.sin(math.atan(SLOPE)), HINGE[1] + SLOPE * (x - HINGE[0]) - d * math.cos(math.atan(SLOPE)))          # noqa: E731
    K.boolean(hol, K.prism_side("c", F, [fl(12.55, .055), fl(14.6, .055), (14.8, -1.6), (12.55, -1.6)], -1.22, 1.22, m["duct"]), 'INTERSECT')
    K.boolean(ramp, hol)
    b.add("ramp", ramp)
    b.add("cargo", door)
    cuts = []
    # doors either side (the crew door's lower half stays shut in the game: only its seam is painted)
    for sd, poly, node, win in ((1, rect(DOORX, (SPLIT, DOORY[1])), "door_R", disc(2.955, .37, PORT_R)), (-1, HATCH, "door_L", disc(2.945, .37, PORT_R))):
        d = K.copy(outer, "CH47_Door" + node[4:])
        r = .10 if node == "door_L" else 0
        K.boolean(d, side_cut(shrink(poly, .006), sd, edge, r), 'INTERSECT')
        if win:
            K.boolean(d, side_cut(win, sd, rub, 0))
        b.add(node, d)
        K.boolean(outer, side_cut(poly, sd, edge, r))
        if win:
            pane(b, solid, side_cut(win, sd, rub, 0), node + "_glass", sd)
    for sd in (1, -1):
        for x in PORT_X:
            K.boolean(outer, side_cut(disc(x, PORT_Y, PORT_R), sd, edge, 0))
            if x != 9.07:
                pane(b, solid, side_cut(disc(x, PORT_Y, PORT_R), sd, rub, 0), "glass", sd)
        for poly, r in ((WUP, .05), (WLO, .06)):
            cuts.append(side_cut(poly, sd, rub, r, .5))
        cuts.append(front_cut(W_SIDE, sd, rub, .5, 1.45, .04))
        cuts.append(front_cut(W_ROOF, sd, rub, .93, 1.75, .05))
        cuts.append(front_cut(CHIN, sd, rub, -.2, 1.06, .04))
    cuts.append(front_cut(W_MID, 1, rub, .4, 1.3, .03))
    for q in cuts:
        k = K.copy(q, "keep")
        K.boolean(outer, q)
        g = K.skin("CH47_Glass", F, K.Loft(POD.st, .010), [x for x in ax if x < 2.6], N, m["glass"])
        g.data.materials.append(rub)
        K.boolean(g, k, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
    b.add("body", outer)
    trim(b)


def pane(b, solid, cut, node, sd):
    g = K.copy(solid, "CH47_Pane")
    g.data.materials[0] = b.m["glass"]
    K.boolean(g, cut, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    for v in g.data.vertices:             # 15 mm in
        v.co.x -= sd * .015
    b.add(node, g)


def trim(b):
    """Window rings, windscreen frames, door hardware."""
    m = b.m
    fr = m["frame"]
    for sd in (1, -1):
        for x in PORT_X:
            b.add("body", ring_on(x, PORT_Y, sd, PORT_R, m["frame"]))
        # the bulged observer's window
        b.add("glass", bubble(9.07, PORT_Y, sd, PORT_R - .004, .17, m["glass"]))
        for poly, r in ((WUP, .05), (WLO, .06)):
            b.add("body", frame_line("wf", poly, sd, .012, fr, r))
        # the sliding panes' middle post
        b.add("body", tube("wmid", [on(1.385, .885, sd, -.01), on(1.49, .55, sd, -.01), on(1.43, .315, sd, -.01)], .016, fr, 5))
        b.add("body", o.nose_line("wsf", K.round_poly(W_SIDE, .04) + K.round_poly(W_SIDE, .04)[:1], sd, .011, fr))
        b.add("body", o.nose_line("wrf", K.round_poly(W_ROOF, .05) + K.round_poly(W_ROOF, .05)[:1], sd, .010, fr))
        b.add("body", o.nose_line("chf", K.round_poly(CHIN, .04) + K.round_poly(CHIN, .04)[:1], sd, .010, fr))
        # wipers: arm and blade lying on the glass
        nx = lambda s, y: o.nose_x(sd * s, y)          # noqa: E731
        piv = (nx(.33, .905) - .02, .905, sd * .33)
        b.add("body", K.lathe("wpv", [(.026, -.03), (.026, .02), (.014, .035), (0, .035)], D(*piv), F.dir(-.8, .6), m["black"], 10, caps=False))
        b.add("body", tube("wip", [(piv[0] - .02, .905, piv[2]), (nx(.44, .70) - .035, .70, sd * .44), (nx(.52, .56) - .030, .56, sd * .52)], .008, m["black"], 5))
        b.add("body", tube("wbl", [(nx(s, y) - .016, y, sd * s) for s, y in ((.44, .78), (.50, .60), (.555, .43))], .007, m["rubber"], 4))
        # the two little demist fans' rings behind the chin glass
        for s, y in ((.80, -.17), (.74, -.27)):
            x = o.nose_x(sd * s, y) + .03
            b.add("body", K.lathe("fan", [(.055, 0), (.060, .010), (.055, .020), (.050, .010), (.055, 0)], D(x, y, sd * s), F.dir(-.75, -.1, sd * .6), m["pmetal"], 14, caps=False))
        # door steps, handles
        b.add("body", box("dhd", on(1.70, .05, sd, .012), (.13, .035, .025), m["black"], .006))
        b.add("body", tube("hnd", [on(1.88, .45, sd, 0), on(1.88, .45, sd, .045), on(1.88, .72, sd, .045), on(1.88, .72, sd, 0)], .010, m["olive"], 6))
    b.add("body", o.nose_line("wmf", K.round_poly(W_MID, .03) + K.round_poly(W_MID, .03)[:1], 1, .011, fr))
    b.add("body", tube("wbc", [(o.nose_x(0, .90) + .01, .90, 0), (o.nose_x(0, .86) - .022, .86, .01), (o.nose_x(0, .6) - .018, .60, .05), (o.nose_x(0, .42) - .012, .42, .09)], .008, m["black"], 5))
    # crew door: porthole ring, painted hatch frame, latch and rails; the port hatch the same
    b.add("door_R", ring_on(2.955, .37, 1, PORT_R, fr), frame_line("hf", rect((2.57, 3.34), (.055, .72)), 1, .010, m["pgrey"], .10))
    b.add("door_L", ring_on(2.945, .37, -1, PORT_R, fr))
    b.add("body", box("lt", on(2.93, -.10, 1, .02), (.05, .19, .035), m["steel_d"], .008), tube("lth", [on(2.93, -.05, 1, .03), on(2.93, -.05, 1, .06), on(2.93, -.16, 1, .06)], .010, m["steel"], 6))
    for x in (DOORX[0] - .03, DOORX[1] + .03):
        b.add("body", tube("dr", [on(x, y, 1, .006) for y in (-.74, -.4, 0, .4, .7, .92)], .012, m["olive"], 5))
    b.add("body", tube("dg", [on(x, .985, 1, .012) for x in (2.40, 2.9, 3.5)], .016, m["olive"], 5))
    b.add("body", frame_line("hff", HATCH, -1, .012, m["olive"], .10))


def ring_on(x, y, sd, r, mat, seg=20):
    return tube("ring", [on(x + r * math.cos(2 * math.pi * i / seg), y + r * math.sin(2 * math.pi * i / seg), sd, .003) for i in range(seg + 1)], .014, mat, 4)


def bubble(x, y, sd, r, h, mat):
    vs, fs, n = [D(*on(x, y, sd, h))], [], 18
    rows = (.3, .55, .75, .9, 1.0)
    for t in rows:
        for i in range(n):
            a = 2 * math.pi * i / n
            vs.append(D(*on(x + r * t * math.cos(a), y + r * t * math.sin(a), sd, h * math.sqrt(1 - t * t) - .004)))
    for i in range(n):
        fs.append((0, 1 + i, 1 + (i + 1) % n))
        for k in range(len(rows) - 1):
            p, q = 1 + k * n, 1 + (k + 1) * n
            fs.append((p + i, q + i, q + (i + 1) % n, p + (i + 1) % n))
    ob = S.mesh_object("CH47_Bubble", vs, fs, mat, True)
    if ob.data.polygons[0].normal.x * sd < 0:
        ob.data.flip_normals()
    return ob


# --- pylons, tunnel, engines, side pods -------------------------------------------------------------
_TA = K.pchip([10.95, 11.02, 11.10, 11.16, 11.22, 11.30, 11.40, 11.55, 11.75, 12.25, 13.0, 14.0, 14.2, 14.5, 14.9, 15.22, 15.24, 15.33, 15.43],
              [1.75, 2.05, 2.42, 2.72, 2.93, 3.08, 3.17, 3.235, 3.29, 3.385, 3.50, 3.66, 3.72, 3.70, 3.585, 3.515, 3.44, 2.25, .98])
PLAN_A = [(10.95, 0), (10.96, .10), (11.02, .17), (11.12, .235), (11.25, .295), (11.4, .345), (11.6, .395), (11.9, .445), (12.3, .485), (12.8, .515), (13.3, .525), (13.8, .515), (14.2, .485), (14.6, .425), (14.95, .345), (15.22, .272), (15.24, .268), (15.33, .255), (15.43, .240), (15.435, 0)]
_TF = K.pchip([1.02, 1.05, 1.09, 1.13, 1.16, 1.25, 1.6, 1.95, 2.05, 2.25, 2.6, 3.03, 3.45, 3.52], [1.10, 1.42, 1.72, 1.98, 2.075, 2.10, 2.155, 2.24, 2.36, 2.405, 2.345, 2.265, 2.185, 2.15])
PLAN_F = [(1.02, 0), (1.025, .17), (1.05, .27), (1.09, .335), (1.13, .375), (1.18, .405), (1.3, .45), (1.5, .495), (1.8, .53), (2.1, .54), (2.4, .53), (2.7, .485), (3.0, .415), (3.3, .325), (3.50, .255), (3.52, .20), (3.525, 0)]


def build_top(b):
    m = b.m
    sk = m["skin"]
    ba = lambda x: roof(min(x, 15.36), min(o_w(PLAN_A, x) * 1.5, .8)) - .05          # noqa: E731
    fa = lambda t, x: 1 + .5 * max(1 - t / .13, 0) ** 2 * min(max((x - 10.95) / .6, .2), 1) + .06 * max((t - .8) / .2, 0) * (1 if 12.6 < x < 14.4 else 0)          # noqa: E731
    def keep_out(ob, hub, up):
        """Nothing hangs into the cabin, and the well the rain shield turns in."""
        c = K.skin("c", F, K.Loft(POD.st, .03), [x for x in pod_xs() if x > .5], N, m["olive"])
        c.data.flip_normals()                       # recalculated inwards on this one
        K.boolean(ob, c)
        K.boolean(ob, K.lathe("c", [(0, -.425), (.535, -.425), (.535, .6), (0, .6)], hub, up, sk, 32))
    pa = (o.pylon("CH47_PylonA", PLAN_A, ba, _TA, sk, fa, rows=(0, .025, .06, .10, .16, .3, .5, .7, .85, .94), r=.09))
    keep_out(pa, HUB_A, MAST_A)
    b.add("top", pa)
    bf = lambda x: roof(x, min(o_w(PLAN_F, x) * 1.12, .7)) - .06          # noqa: E731
    ff = lambda t, x: 1 + .10 * max(1 - t / .2, 0) ** 2 + .17 * max((t - .55) / .45, 0) ** 1.5          # noqa: E731
    pf = (o.pylon("CH47_PylonF", PLAN_F, bf, _TF, sk, ff, rows=(0, .06, .13, .22, .45, .65, .8, .92), r=.05))
    keep_out(pf, HUB_F, MAST_F)
    b.add("top", pf)
    # drive shaft tunnel, hinged covers with their joints, the step fairing ahead of the aft pylon
    sec = lambda x0, x1, w, y: shell("CH47_Tunnel", [(x0, -w, w, 1.36, y), (x1, -w, w, 1.36, y)], sk, .05)          # noqa: E731
    b.add("top", sec(3.45, 10.70, .275, 1.548))
    b.add("top", shell("stepf", [(10.62, -.275, .275, 1.36, 1.55), (10.79, -.27, .27, 1.36, 1.93), (11.12, -.26, .26, 1.36, 1.94)], m["olive"], .05))
    for x in (4.15, 5.25, 6.35, 7.5, 8.5, 9.6):
        b.add("top", tube("tj", [(x, 1.38, -.28), (x, 1.52, -.279), (x, 1.553, -.24), (x, 1.553, .24), (x, 1.52, .279), (x, 1.38, .28)], .009, m["olive"], 4))
    for x in xs(3.8, 10.4, .55):
        b.add("top", box("tl", (x, 1.50, .280), (.06, .045, .014), m["steel_d"], .003), box("th", (x, 1.42, -.280), (.09, .03, .014), m["olive"], .003))
    # aft pylon: work platform and doors' handles, cooling grilles, the slot under the leading edge
    for sd in (1, -1):
        for x, w, y in ((11.62, .20, 3.225), (12.10, .42, 3.33)):          # intake grilles either side of the crest
            b.add("top", box("gr", (x, y, sd * (.175 if x > 12 else .15)), (w, .03, .12), m["black"], .004, 8))
            for k in range(4):
                b.add("top", box("grb", (x, y + .010, sd * ((.175 if x > 12 else .15) - .045 + k * .03)), (w, .024, .006), m["olive"], 0, 8))
        for x, y in ((12.55, 2.62), (13.25, 3.1), (14.35, 2.3), (13.6, 2.05)):
            b.add("top", box("ph", (x, y, sd * (o_w(PLAN_A, x) + .004)), (.12, .03, .016), m["steel_d"], .004))
    ty = lambda y: 15.24 + (3.44 - y) / (3.44 - .98) * .19 + .004          # noqa: E731  the back edge
    # the back of the pylon: APU exhaust with its flange, two mesh grilles, tail light and formation lamps
    b.add("top", K.lathe("apuf", [(.095, -.01), (.150, -.008), (.150, .012), (.115, .016), (.112, .060), (.098, .060), (.095, -.20), (0, -.20)], D(ty(1.42), 1.42, 0), F.dir(1, .07), m["steel_d"], 22, caps=False))
    for y in (1.70, 1.96):
        b.add("top", box("mg", (ty(y) + .002, y, 0), (.014, .205, .33), m["black"], .003, -4))
        for k in range(6):
            b.add("top", box("mgb", (ty(y) + .008, y - .085 + k * .034, 0), (.012, .006, .33), m["olive"], 0, -4))
    b.add("top", K.lathe("tll", [(.035, 0), (.032, .03), (.018, .045), (0, .05)], D(ty(3.12), 3.12, 0), F.dir(1, .05), m["lamp"], 12, caps=False), K.lathe("tl2", [(.03, 0), (.026, .02), (0, .025)], D(ty(2.22) - .012, 2.22, 0), F.dir(1, .05), m["lamp"], 10, caps=False))
    for sd in (1, -1):
        b.add("top", K.lathe("rwa", [(.05, -.05), (.05, .05), (.036, .07), (0, .075)], D(15.21, 3.10, sd * .315), F.dir(.6, 0, sd * .6), m["black"], 14, caps=False))
        b.add("top", K.lathe("rwb", [(.03, -.10), (.03, .03)], D(15.21, 3.10, sd * .27), F.dir(0, 0, sd), m["olive"], 8))
    b.add("top", K.lathe("bcn", [(.075, -.02), (.075, .02), (.06, .03), (.058, .10), (.04, .125), (0, .13)], D(14.62, 3.685, 0), F.dir(0, 1), m["red_lamp"], 16, caps=False))
    b.add("top", K.lathe("bcnb", [(.095, -.03), (.09, .015), (.07, .02)], D(14.62, 3.685, 0), F.dir(0, 1), m["olive"], 16, caps=False))
    # forward pylon: the fluted channels on its face, access door frames, cooler grille on the crest
    for sd in (1, -1):
        for s, x in ((.335, 1.092), (.445, 1.285)):
            b.add("top", tube("flt", [(x - .055, 1.34, sd * (s * .97)), (x - .02, 1.62, sd * s), (x - .018, 1.80, sd * s), (x + .005, 1.90, sd * (s + .012)), (x + .012, 2.03, sd * (s + .035))], .014, m["frame"], 5))
        b.add("top", box("fac", (1.98, 2.02, sd * .600), (.24, .14, .02), m["olive"], .006), box("fach", (1.98, 1.985, sd * .610), (.12, .02, .018), m["steel_d"], .003))
        b.add("top", tube("temp", [(1.06, 1.25, sd * .24), (.86, 1.27, sd * .25)], .010, m["olive"], 6))
    b.add("top", box("cgr", (2.95, 2.292, 0), (.42, .03, .30), m["black"], .004, 10.5))
    for k in range(6):
        b.add("top", box("cgb", (2.775 + k * .07, 2.300 + .032 - k * .0130, 0), (.012, .024, .30), m["olive"], 0, 10.5))
    engines(b)
    pods(b)


def o_w(plan, x):
    for (a, w0), (c, w1) in zip(plan, plan[1:]):
        if a <= x <= c:
            return w0 + (w1 - w0) * (x - a) / max(c - a, 1e-6)
    return 0.0


ENG_Y, ENG_S = 1.650, 1.2192


def engines(b):
    """The T55s: debris screen cone, cowling, open tailpipe with the turbine's cone inside."""
    m = b.m
    parts = []
    A = parts.append
    c = lambda x: D(x, ENG_Y, ENG_S)          # noqa: E731
    ax = F.dir(1, 0)
    nac = [(11.575, ENG_Y, ENG_S, .395, .395), (11.60, ENG_Y, ENG_S, .412, .412), (11.75, ENG_Y, ENG_S, .418, .418), (12.05, ENG_Y, ENG_S, .412, .412), (12.40, ENG_Y, ENG_S, .390, .390), (12.75, ENG_Y, ENG_S, .345, .345), (13.0, ENG_Y, ENG_S, .302, .302), (13.02, ENG_Y, ENG_S, .285, .285)]
    A(rings("CH47_Nac", nac, m["skin"], 28, e=2.0, caps=(True, False)))
    # screen: mesh cone on ribs between the nose cap and its rim
    A(K.lathe("scr", [(.130, -.60), (.215, -.47), (.330, -.25), (.440, -.06), (.468, 0)], c(11.575), ax, m["mesh"], 28, caps=False))
    for k in range(10):
        a = 2 * math.pi * k / 10
        u = F.dir(0, math.sin(a), math.cos(a))
        A(S.tube("srb", [c(11.575 + t) + u * (r + .004) for r, t in ((.130, -.60), (.215, -.47), (.330, -.25), (.440, -.06), (.468, 0))], .008, 4, m["olive"], False))
    for r, t in ((.273, -.36), (.385, -.155)):
        A(K.lathe("srg", [(r - .004, -.012), (r + .010, -.010), (r + .016, .010), (r + .004, .012)], c(11.575 + t), ax, m["olive"], 28, caps=False))
    A(K.lathe("srm", [(.400, .02), (.474, .012), (.490, 0), (.482, -.03), (.462, -.035)], c(11.575), ax, m["olive"], 28, caps=False))
    A(K.lathe("cap", [(0, -.705), (.055, -.695), (.105, -.655), (.140, -.59), (.136, -.565)], c(11.575), ax, m["olive"], 18, caps=False))
    # cross shaft fairing to the pylon, blended into the nose gearbox
    A(tube("xsh", [(11.32, 1.555, .20), (11.33, 1.585, .55), (11.34, 1.62, .86), (11.32, 1.645, 1.06)], .11, m["olive"], 14, [.13, .115, .125, .12]))
    # cowling joints, latches, cooling slots, drain mast
    for x, r in ((11.98, .419), (12.72, .353)):
        A(K.lathe("nj", [(r - .008, -.012), (r + .002, -.010), (r + .002, .010), (r - .008, .012)], c(x), ax, m["olive"], 28, caps=False))
    for a in (60, 75, 105, 120):
        u, t = F.dir(0, math.sin(math.radians(a)), math.cos(math.radians(a))), F.dir(0, math.cos(math.radians(a)), -math.sin(math.radians(a)))
        for x, r in ((12.16, .405), (12.42, .388)):
            p = c(x) + u * (r - .003)
            o_ = S.mesh_object("slot", [p + ax * dx + t * dt + u * .006 for dx, dt in ((-.07, -.018), (.07, -.018), (.07, .018), (-.07, .018))], [(0, 1, 2, 3)], m["black"], False)
            if o_.data.polygons[0].normal.dot(u) < 0:
                o_.data.flip_normals()
            A(o_)
    for a in (0, 180):
        u = F.dir(0, math.sin(math.radians(a)), math.cos(math.radians(a)))
        A(S.tube("lng", [c(x) + u * (r + .001) for x, r in ((11.62, .413), (12.05, .412), (12.4, .390), (12.75, .345), (12.99, .303))], .009, 4, m["olive"], False))
    # tailpipe: banded steel, open, with the exhaust cone and its struts in the dark
    A(K.lathe("pipe", [(.283, 0), (.283, .09), (.295, .095), (.295, .125), (.283, .13), (.283, .235), (.295, .24), (.295, .27), (.283, .275), (.285, .40), (.292, .415), (.284, .425), (.272, .42), (.268, .30), (.262, -.30), (0, -.30)], c(13.0), ax, m["pipe"], 28, caps=False))
    A(K.lathe("econ", [(.135, -.30), (.128, .02), (.105, .16), (.090, .17), (.088, .05), (0, .05)], c(13.0), ax, m["exhaust"], 18, caps=False))
    for k in range(4):
        a = math.radians(45 + 90 * k)
        u = F.dir(0, math.sin(a), math.cos(a))
        A(K.foil("est", [(c(12.92) + u * r, c(13.08) + u * r, ax.cross(u), .12) for r in (.11, .268)], m["exhaust"], 3))
    # the cradle fairing carrying the cowling down onto the hull's shoulder
    cr = (rings("cradle", [(11.33, 1.18, 1.10, .05, .08), (11.40, 1.17, 1.10, .14, .18), (11.55, 1.16, 1.11, .22, .25), (11.8, 1.15, 1.12, .255, .275), (12.5, 1.16, 1.11, .255, .265), (12.9, 1.19, 1.09, .23, .23), (13.12, 1.23, 1.06, .16, .16), (13.22, 1.26, 1.04, .06, .06)], m["olive"], 20, e=2.4))
    c_ = K.skin("c", F, K.Loft(POD.st, .03), [x for x in pod_xs() if x > .5], N, m["olive"])
    c_.data.flip_normals()
    K.boolean(cr, c_)
    A(cr)
    A(box("dmst", (12.35, .865, 1.33), (.10, .10, .03), m["steel_d"], .008))
    o.mirror_add(b, "top", parts)


_PX = [(3.53, .08, -.95, 1.385), (3.56, .09, -.99, 1.410), (3.65, .10, -1.03, 1.450), (3.80, .10, -1.05, 1.515), (4.05, .10, -1.062, 1.625), (4.40, .10, -1.066, 1.755), (4.80, .10, -1.068, 1.850), (5.20, .10, -1.069, 1.890), (11.50, .10, -1.068, 1.890), (11.90, .10, -1.015, 1.885), (12.20, .10, -.925, 1.860), (12.50, .10, -.800, 1.800), (12.75, .10, -.680, 1.720), (13.0, .09, -.550, 1.610), (13.25, .07, -.420, 1.480), (13.42, .02, -.330, 1.370)]


def pod_ring(x):
    y1, y0, s1 = O.lerp_table(_PX)(x)
    h, w = y1 - y0, s1 - 1.20
    # shares of the section: shoulder falling away from the skin, full belly, tight lower corner
    sh = [(0, 1.0), (.27, .985), (.42, .965), (.62, .905), (.80, .79), (.93, .62), (1.0, .42), (.985, .20), (.93, .105), (.82, .040), (.66, .005), (.45, 0), (.20, 0), (0, 0)]
    return [(y0 + h * v, 1.20 + w * u) for u, v in sh]


class PodSkin:
    """The side pod as a 'loft' for the paint: girth runs from its bottom to its top."""
    x0, x1 = _PX[0][0], _PX[-1][0]

    def side(self, x, n):
        p = pod_ring(min(max(x, self.x0), self.x1))[::-1]
        k = len(p) - 1
        out = []
        for i in range(n + 1):
            f = i / n * k
            j = min(int(f), k - 1)
            out.append(tuple(p[j][c] + (p[j + 1][c] - p[j][c]) * (f - j) for c in (0, 1)))
        return out

    def half(self, x, y):
        p = pod_ring(min(max(x, self.x0), self.x1))
        for (ya, sa), (yb, sb) in zip(p[1:], p[2:]):
            if yb <= y <= ya:
                return sa + (sb - sa) * (ya - y) / max(ya - yb, 1e-6)
        return 1.3


def pods(b):
    """Fuel pods along both sides, with the forward gear's bay and the aft gear's tail fairing."""
    m = b.m
    parts = []
    st = [3.53, 3.545, 3.56, 3.60, 3.65, 3.72, 3.80, 3.92, 4.05, 4.22, 4.40, 4.6, 4.80, 5.0, 5.2, 7.0, 9.0, 11.0, 11.5, 11.7, 11.9, 12.05, 12.2, 12.35, 12.5, 12.65, 12.75, 12.9, 13.0, 13.12, 13.25, 13.34, 13.42]
    vs, fs = [], []
    for x in st:
        vs += [D(x, y, s) for y, s in pod_ring(x)]
    n = len(pod_ring(4.0))
    for k in range(len(st) - 1):
        for i in range(n):
            j = (i + 1) % n
            fs.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    fs += [tuple(range(n))[::-1], tuple(range((len(st) - 1) * n, len(st) * n))]
    ob = S.mesh_object("CH47_Pod", vs, fs, m["skin"], True)
    S.fix_normals(ob)
    K.boolean(ob, K.skin("c", F, K.Loft(POD.st, .03), [x for x in pod_xs() if 2.9 < x < 14.9], N, m["olive"]))
    ob.data.set_sharp_from_angle(angle=.7)
    parts.append(ob)
    # fuel caps, tie-down rings, steps let into the pod
    pr = lambda x, y, e=0.0: (x, y, PodSkin().half(x, y) + e)          # noqa: E731
    for x in (4.9, 7.0, 9.9):
        parts.append(K.lathe("fcap", [(.075, 0), (.072, .014), (.03, .020), (0, .020)], D(*pr(x, -.10, .0)), F.dir(0, .55, .8), m["olive"], 16, caps=False))
    for x in (4.55, 8.0, 11.2):
        parts.append(tube("tdr", [pr(x - .04, -.93, -.01), pr(x - .035, -.94, .035), pr(x + .035, -.94, .035), pr(x + .04, -.93, -.01)], .009, m["steel"], 5))
    parts.append(K.lathe("nav", [(.040, 0), (.037, .03), (.02, .05), (0, .055)], D(*pr(6.1, -.55)), (1, 0, 0), m["lens"], 12, caps=False))
    o.mirror_add(b, "body", parts)
    for sd in (1, -1):
        b.add("body", K.lathe("navc", [(.042, 0), (.039, .031), (.022, .052), (0, .057)], D(3.95, -.55, sd * (PodSkin().half(3.95, -.55) - .004)), F.dir(-.35, 0, sd), m["red_lamp" if sd < 0 else "green_lamp"], 12, caps=False))


# --- undercarriage ---------------------------------------------------------------------------------------
RW = .325
FWD, AFT = (5.65, ground(5.65) + RW, 1.60), (12.47, ground(12.47) + RW, 1.735)


def build_gear(b):
    m = b.m
    parts = []
    A = parts.append
    x, y, s = FWD
    for t in (-.145, .145):
        w = K.wheel("fw", D(x, y, s + t), RW, .205, m)
        A(w)
    A(tube("fax", [(x, y, s - .20), (x, y, s + .20)], .035, m["steel"], 10))
    A(tube("fos", [(x, y + .02, s), (x, -1.12, s)], .048, m["chrome"], 12))
    A(tube("fst", [(x, -1.18, s), (x, -.98, s)], .075, m["olive"], 14))
    A(K.lathe("fcl", [(.062, -.03), (.085, -.02), (.085, .02), (.062, .03)], D(x, -1.17, s), F.dir(0, 1), m["steel_d"], 14, caps=False))
    A(K.lathe("fkn", [(0, -.07), (.07, -.065), (.075, 0), (.07, .065), (0, .07)], D(x, y, s), F.dir(0, 0, 1), m["olive"], 14, caps=False))
    A(tube("ftq", [(x + .05, y + .05, s), (x + .20, -1.26, s), (x + .07, -1.12, s)], .018, m["steel"], 6))
    A(tube("fhs", [(x - .05, y + .03, s + .03), (x - .12, -1.28, s + .05), (x - .06, -1.05, s + .04)], .008, m["black"], 5))
    A(box("fbay", (x, -1.062, s), (.44, .02, .24), m["steel_d"], .004))
    x, y, s = AFT
    A(K.wheel("aw", D(x, y, s), RW, .215, m))
    A(tube("aax", [(x, y, s - .22), (x, y, s + .06)], .036, m["steel"], 10))
    # the castoring leg inboard of the wheel, trailing link and shock strut up into the fairing
    top = -.74
    A(tube("alg", [(x - .02, y, s - .19), (x - .06, -1.0, s - .20), (x - .12, top, s - .20)], .050, m["olive"], 12, [.050, .056, .062]))
    A(tube("ash", [(x + .06, y + .06, s - .19), (x + .16, top - .04, s - .19)], .034, m["chrome"], 10))
    A(tube("ash2", [(x + .105, -.98, s - .19), (x + .19, top + .06, s - .19)], .050, m["olive"], 12))
    A(K.lathe("akn", [(0, -.06), (.062, -.055), (.068, 0), (.062, .055), (0, .06)], D(x, y, s - .19), F.dir(0, 0, 1), m["olive"], 14, caps=False))
    A(tube("ahs", [(x - .05, y + .02, s - .13), (x - .16, -1.05, s - .14), (x - .14, top, s - .15)], .008, m["black"], 5))
    o.mirror_add(b, "body", parts)


# --- small things ------------------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    B = lambda *q: b.add("body", *q)          # noqa: E731
    # pitot tubes, warning receivers, nose hatch hinge, landing and search lights
    for sd in (1, -1):
        x = o.nose_x(sd * .56, -.085)
        B(tube("pit", [(x + .06, -.085, sd * .56), (x - .06, -.085, sd * .56), (x - .30, -.085, sd * .56), (x - .62, -.085, sd * .56)], .02, m["olive"], 10, [.034, .026, .016, .011]))
        x = o.nose_x(sd * .64, -.10)
        B(K.lathe("rwr", [(.055, -.05), (.055, .035), (.045, .055), (.02, .066), (0, .068)], D(x, -.02, sd * .64), F.dir(-.75, .05, sd * .55), m["black"], 14, caps=False))
        B(tube("nkg", [(o.nose_x(sd * .30, .20) - .0, .20, sd * .30), (o.nose_x(sd * .30, .20) - .03, .23, sd * .30), (o.nose_x(sd * .30, .28) - .03, .30, sd * .30), (o.nose_x(sd * .30, .29), .29, sd * .30)], .008, m["steel"], 5))
    for x, s, r in ((1.75, 0, .11), (6.9, -.52, .085)):
        B(K.lathe("ll", [(r, -.02), (r + .012, .02), (r - .008, .030), (r - .014, .010), (0, .004)], D(x, belly(x, s), s), F.dir(-.15, -1), m["lamp"], 18, caps=False))
    B(K.lathe("bbc", [(.075, 0), (.07, .04), (.05, .08), (0, .09)], D(9.0, belly(9.0), .0), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    # FM homing 'towel racks' under the nose, blades under the cockpit
    for sd in (1, -1):
        for x, ln in ((1.12, .19), (2.25, .27)):
            y = belly(x, .30)
            B(K.foil("fmm", [(D(x - .08, y + .02, sd * .30), D(x + .06, y + .02, sd * .30), F.dir(0, 0, 1), .10), (D(x - .03, y - ln, sd * .32), D(x + .06, y - ln, sd * .32), F.dir(0, 0, 1), .10)], m["olive"], 4))
            B(tube("fmb", [(x - .22, y - ln - .01, sd * .32), (x + .16, y - ln + .015, sd * .32)], .010, m["black"], 6))
    B(tube("tow", [(1.72, belly(1.72) + .01, .16), (1.74, belly(1.72) - .13, .16), (1.98, belly(1.72) - .14, .16), (2.0, belly(2.0) + .01, .16)], .012, m["olive"], 6))
    # three cargo hooks on the centre line, the middle one on its beam
    for x in (5.80, 7.88, 9.86):
        big = 1.25 if x == 7.88 else 1.0
        B(shell("hkw", [(x - .26 * big, -.17, .17, belly(x) - .015, belly(x) + .03), (x + .26 * big, -.17, .17, belly(x) - .015, belly(x) + .03)], m["steel_d"], .01))
        B(tube("hks", [(x, belly(x), 0), (x, belly(x) - .10, 0)], .035 * big, m["steel"], 8))
        B(box("hkb", (x, belly(x) - .15 * big, 0), (.20 * big, .14 * big, .09), m["olive"], .02))
        B(tube("hkc", [(x - .07, belly(x) - .20 * big, 0), (x - .08 * big, belly(x) - .30 * big, 0), (x + .02, belly(x) - .35 * big, 0), (x + .10 * big, belly(x) - .29 * big, 0), (x + .085, belly(x) - .20 * big, 0)], .022 * big, m["steel"], 8))
    # flare dispensers on both flanks of the tail, two boxes stacked and tilted
    for sd in (1, -1):
        b.dispenser = []
        for x, y in ((13.72, .62), (13.86, .37)):
            e = .075
            B(box("m130", on(x, y, sd, e), (.31, .215, .17), m["olive"], .012, -28))
            for i in range(6):
                for j in range(4):
                    u, v = (i - 2.5) * .046, (j - 1.5) * .046
                    q, r = math.cos(math.radians(28)), math.sin(math.radians(28))
                    p = on(x, y, sd, e + .0855)
                    c = D(p[0] + u * q - v * r, p[1] + u * r + v * q, p[2] + sd * .0008)
                    cel = S.mesh_object("cel", [c + F.dir(math.cos(t * math.pi / 3), math.sin(t * math.pi / 3)) * .017 for t in range(6)], [tuple(range(6))], m["black"], False)
                    if cel.data.polygons[0].normal.x * sd < 0:
                        cel.data.flip_normals()
                    B(cel)
        # static ports, formation light strips, cabin heater ring to starboard, hand holds up the tail
        for x, y, w in ((4.35, .80, .20), (12.35, .60, .18)):
            B(panel_on(rect((x - w, x + w), (y - .028, y + .028)), sd, .001, .008, m["radome"], (), .01, 3))
        for x, y in ((12.0, .30), (12.0, -.10 + .30)):
            pass
    B(K.lathe("htr", [(.105, 0), (.105, .02), (.088, .024), (.085, -.03), (0, -.03)], D(*on(2.10, .60, 1)), (1, 0, 0), m["pgrey"], 20, caps=False))
    # HF wire down the port flank on its stand-offs
    top = [(2.30, .62), (2.42, .98), (4.2, .97), (6.4, .955), (8.55, .93), (8.62, .80), (7.35, .28)]
    B(tube("hf", [on(x, y, -1, .13) for x, y in top], .009, m["black"], 5))
    for x in (3.45, 4.35, 5.25, 6.10, 7.0, 7.9):
        B(tube("hfs", [on(x, .965, -1, .13), on(x - .12, .80, -1, .0)], .011, m["olive"], 5), tube("hfs2", [on(x, .965, -1, .13), on(x + .10, .76, -1, .0)], .009, m["olive"], 5))
    # fast rope brackets under the tail's lip, clear of the lowered ramp's flaps
    for sd in (1, -1):
        B(tube("frb", [(15.10, .84, sd * .5), (15.31, .80, sd * .5)], .024, m["olive"], 7), K.lathe("frr", [(.045, -.012), (.060, 0), (.045, .012), (.030, 0), (.045, -.012)], D(*ROPE, sd * .5), F.dir(0, 1), m["steel"], 12, caps=False))
    # aerials on the tunnel: VHF blade, GPS dome, the bar aerial on its post
    B(K.foil("vhf", [(D(7.42, 1.545), D(7.66, 1.545), F.dir(0, 0, 1), .10), (D(7.56, 1.86), D(7.68, 1.86), F.dir(0, 0, 1), .10)], m["olive"], 5))
    B(K.lathe("gps", [(.09, 0), (.085, .02), (.05, .04), (0, .045)], D(4.7, 1.55, 0), F.dir(0, 1), m["radome"], 16, caps=False))
    B(shell("adf", [(5.45, -.10, .10, 1.545, 1.58), (5.62, -.13, .13, 1.545, 1.62), (5.95, -.13, .13, 1.545, 1.62), (6.15, -.10, .10, 1.545, 1.575)], m["olive"], .04))
    # rescue hatch frame in the belly, drain masts, tail skid plate
    B(shell("hat", [(7.0, -.42, .42, belly(7) - .010, belly(7) + .02), (7.55, -.42, .42, belly(7) - .010, belly(7) + .02)], m["olive"], .01))
    for x, s in ((3.4, .5), (6.6, -.8), (10.4, .7)):
        B(tube("drn", [(x, belly(x, s) + .01, s), (x + .04, belly(x, s) - .10, s)], .012, m["olive"], 6))
    for sd in (1, -1):          # rub strips outboard of the ramp hinge
        B(tube("skd", [(x, -.985, sd * PodSkin().half(x, -.985)) for x in (9.1, 10.3, 11.5)], .016, m["olive"], 6))


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN = 9.144


def build_rotors(b):
    for tag, H, up, sense in (("F", HUB_F, MAST_F, 1), ("A", HUB_A, MAST_A, -1)):
        rotor(b, "rotor" + tag, H, up, sense)


def rotor(b, node, H, up, sense):
    """Three-bladed fully articulated head: flapping hinge at 20 cm, pitch housing, the tall lag hinge pin at
    75 cm with its damper, over the black rain shield. sense +1 turns anticlockwise seen from above."""
    m = b.m
    e1 = Vector((1, 0, 0))
    e1 = (e1 - up * e1.dot(up)).normalized()
    e2 = up.cross(e1)
    A = lambda ob: b.add(node, ob)             # noqa: E731
    dk, st = m["hub"], m["steel"]
    A(K.lathe("shaft", [(.115, -.435), (.115, -.13), (.17, -.11), (.19, -.05), (.19, .07), (.15, .10), (.09, .11), (.085, .15), (.06, .165), (0, .165)], H, up, dk, 22, caps=False))
    # rain shield: a flat drum with a round rim, lettered NO STEP on the real one
    A(K.lathe("shield", [(.12, -.275), (.30, -.27), (.43, -.285), (.475, -.31), (.492, -.345), (.480, -.385), (.445, -.405), (.12, -.405)], H, up, m["blade"], 36, caps=False))
    for k in range(12):
        a = 2 * math.pi * k / 12
        A(S.cylinder("hb", H + (e1 * math.cos(a) + e2 * math.sin(a)) * .125 + up * .09, H + (e1 * math.cos(a) + e2 * math.sin(a)) * .125 + up * .118, .012, None, 6, st))
    for k in range(3):
        a = math.radians(120 * k)
        dr = e1 * math.cos(a) + e2 * math.sin(a)
        dt = (-e1 * math.sin(a) + e2 * math.cos(a)) * sense          # the way it turns
        R = lambda r, t=0.0, z=0.0, dr=dr, dt=dt: H + dr * r + dt * t + up * z                    # noqa: E731
        B8 = lambda n, r0, r1, t0, t1, z0, z1, mat, R=R: bar(n, R, r0, r1, t0, t1, z0, z1, mat)          # noqa: E731
        # hub lugs and the horizontal pin with its bolted covers
        for t in (-.105, .105):
            A(B8("lug", .10, .27, t - .03, t + .03, -.075, .075, dk))
        A(K.lathe("hpin", [(0, -.215), (.055, -.213), (.060, -.20), (.095, -.195), (.100, -.15), (.085, -.14), (.085, .14), (.100, .15), (.095, .195), (.060, .20), (.055, .213), (0, .215)], R(.205), dt, dk, 13, caps=False))
        for sg in (-1, 1):
            for j in range(8):
                q = 2 * math.pi * j / 8
                c = R(.205 + .078 * math.cos(q), sg * .197, .078 * math.sin(q))
                A(S.cylinder("hpb", c, c + dt * sg * .012, .008, None, 5, m["yellow"] if j == 0 else st))
        # pitch housing: big barrel, tapering to the lag hinge's yoke; red index band
        A(S.tube("ph", [R(.22), R(.30), R(.36), R(.52), R(.60), R(.66)], .1, 16, dk, True, [.080, .108, .118, .112, .098, .085]))
        A(K.lathe("phb", [(.113, -.012), (.116, -.010), (.116, .010), (.112, .012)], R(.545), dr, m["pred"], 16, caps=False))
        A(B8("pa1", .30, .44, .09, .235, -.045, .035, dk))          # pitch arm out ahead of the blade
        A(S.tube("pl", [R(.33, .215, .01), R(.30, .205, -.34)], .018, 8, st, True))
        A(S.uv_sphere("plb", R(.33, .215, -.005), .032, 8, 6, dk))
        A(B8("dst", .30, .50, -.05, .05, -.165, -.10, dk))          # droop stop
        # lag hinge: tall pin between two flanged housings
        A(K.lathe("vpin", [(0, -.205), (.045, -.203), (.050, -.185), (.088, -.18), (.112, -.165), (.116, -.12), (.098, -.105), (.092, -.05), (.092, .05), (.098, .085), (.120, .098), (.122, .135), (.098, .150), (.085, .155), (.055, .172), (.05, .185), (0, .187)], R(.75), up, dk, 13, caps=False))
        for j in range(6):
            q = 2 * math.pi * j / 6 + .3
            c = R(.75 + .100 * math.cos(q), .100 * math.sin(q), .135)
            A(S.cylinder("vpb", c, c + up * .022, .011, None, 6, m["yellow"] if j % 3 == 0 else st))
        A(B8("oil", .71, .79, -.05, .05, .185, .225, dk))
        # damper along the trailing side, from the pitch housing's lug to the blade's
        p0, p1 = R(.56, -.185, .025), R(1.02, -.150, .02)
        A(K.lathe("dmp", [(0, 0), (.03, .004), (.032, .035), (.058, .04), (.062, .06), (.062, .27), (.052, .285), (.020, .29), (.020, .42), (.030, .425), (.030, (p1 - p0).length), (0, (p1 - p0).length + .004)], p0, p1 - p0, dk, 10, caps=False))
        A(K.lathe("dmr", [(.0205, .292), (.0205, .418)], p0, p1 - p0, m["chrome"], 10, caps=False))
        A(B8("dl1", .52, .60, -.215, -.07, -.03, .03, dk))
        A(B8("dl2", .985, 1.055, -.185, -.04, -.03, .045, dk))
        # blade socket and round shank
        A(S.tube("skt", [R(.80), R(.87), R(.93), R(1.02), R(1.12), R(1.20)], .08, 14, dk, True, [.075, .080, .094, .098, .090, .078]))
        cone = .004

        def bs(r, lead, trail, th, tw):
            z = (r - 1.0) * cone
            tr = math.radians(tw)
            return (R(r, lead * math.cos(tr), z + lead * math.sin(tr)), R(r, -trail * math.cos(tr), z - trail * math.sin(tr)), up, th)
        tw = lambda r: 9.5 - 12.0 * (r - 1.2) / (R_MAIN - 1.2)          # noqa: E731
        sec_ = [bs(1.14, .078, .078, .150, tw(1.14)), bs(1.60, .080, .085, .135, tw(1.6)), bs(1.90, .10, .125, .115, tw(1.9)), bs(2.20, .145, .30, .100, tw(2.2)), bs(2.55, .203, .61, .092, tw(2.55))]
        sec_ += [bs(r, .203, .61, .090 - .004 * i, tw(r)) for i, r in enumerate((3.2, 4.2, 5.2, 6.2, 7.2, 8.2, 8.9))]
        sec_ += [bs(9.10, .20, .605, .058, tw(9.1)), bs(R_MAIN, .175, .57, .020, tw(9.14))]
        A(K.foil("CH47_Blade", sec_, m["blade"], 7))
        # trim tab and the pale tracking stripe near the root
        e = [bs(q, .203, .60, .05, tw(q))[1] for q in (6.6, 7.9)]
        tab = S.mesh_object("tab", [e[0], e[0] - dt * .075, e[1] - dt * .075, e[1]], [(0, 1, 2, 3)], m["blade"], False)
        S.solidify(tab, .007)
        S.apply_mods(tab)
        A(tab)
        A(S.tube("bpl", [R(1.45, 0, .085), R(1.53, 0, .085)], .022, 6, m["pgrey"], True))


def bar(name, R, r0, r1, t0, t1, z0, z1, mat):
    vs = [R(r, t, z) for z in (z0, z1) for r, t in ((r0, t0), (r1, t0), (r1, t1), (r0, t1))]
    ob = S.mesh_object(name, vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)
    S.fix_normals(ob)
    return ob

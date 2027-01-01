"""UH-60L Black Hawk outside, our own model, measured off K. Zurek's 1/72 four views of the UH-60A
(drawingdatabase.com/sikorsky-uh-60-black-hawk, 161.7 px/m), with the L's HIRSS exhausts from photos.

Drawing frame: x aft of the nose (STA 162), y above WL 200, s starboard, metres."""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import mil_lib as K
from mil_lib import SKIN

HUB_Y = 3.02
F = K.Frame(4.60, -.530, .65)            # nose-up on its wheels; the hub stands over the origin
D = F.D
HUB = D(4.56, HUB_Y)
MAST = F.dir(math.sin(math.radians(-3.0)), math.cos(math.radians(3.0)))       # the shaft leans 3 deg forward
kit = K.Kit(F)
tube, box, shell, wheel, xs, Build = kit.tube, kit.box, kit.shell, K.wheel, K.xs, K.Build

# --- skins ---------------------------------------------------------------------------------------
# x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([
    (0.000, .500, .530, .560, .05, 2.0, 2.0),
    (0.020, .440, .530, .605, .21, 2.1, 2.1),
    (0.060, .395, .530, .665, .36, 2.2, 2.2),
    (0.120, .345, .530, .725, .49, 2.3, 2.3),
    (0.200, .290, .535, .785, .61, 2.4, 2.4),
    (0.300, .235, .540, .855, .715, 2.5, 2.5),
    (0.420, .185, .550, .930, .805, 2.6, 2.6),
    (0.560, .143, .565, 1.000, .880, 2.7, 2.7),
    (0.720, .108, .590, 1.060, .955, 2.75, 2.8),
    (0.860, .085, .620, 1.110, 1.010, 2.75, 2.9),
    (1.000, .066, .650, 1.240, 1.055, 2.6, 3.0),
    (1.200, .048, .690, 1.425, 1.100, 2.65, 3.1),
    (1.400, .033, .710, 1.605, 1.130, 2.9, 3.2),
    (1.550, .025, .720, 1.725, 1.147, 3.15, 3.3),
    (1.700, .020, .730, 1.790, 1.160, 3.4, 3.4),
    (1.900, .015, .740, 1.812, 1.172, 3.7, 3.5),
    (2.300, .015, .750, 1.812, 1.188, 4.0, 3.6),
    (3.000, .020, .760, 1.780, 1.200, 4.4, 3.7),
    (3.700, .025, .760, 1.745, 1.205, 4.8, 3.8),
    (5.400, .030, .760, 1.715, 1.205, 4.8, 3.8),
    (6.000, .040, .760, 1.700, 1.190, 4.4, 3.6),
    (6.400, .048, .760, 1.690, 1.135, 3.8, 3.4),
    (7.000, .062, .760, 1.665, .965, 3.0, 3.1),
    (7.600, .080, .760, 1.620, .715, 2.4, 2.8),
    (8.100, .098, .755, 1.545, .495, 2.0, 2.6),
    (8.400, .105, .750, 1.500, .445, 1.85, 2.6),
    (9.250, .137, .740, 1.440, .408, 1.75, 2.6),
    (10.00, .170, .720, 1.350, .372, 1.75, 2.6),
    (11.10, .213, .680, 1.200, .305, 1.8, 2.4),
    (11.35, .180, .670, 1.170, .290, 1.8, 2.3),
    (11.50, .190, .665, 1.150, .280, 1.8, 2.3),
    (12.35, .400, .720, 1.050, .230, 1.9, 2.2),
    (13.20, .560, .800, 1.030, .170, 2.0, 2.0),
    (13.70, .650, .800, .960, .110, 2.0, 2.0),
    (13.92, .690, .765, .840, .060, 2.0, 2.0),
    (13.965, .735, .760, .785, .020, 2.0, 2.0),
])


def sec(b, t, y1, r, crown=.02, y0=None, lean=.0):
    """Half section of a cowling: base half width b, top half width t, corner radius r."""
    c = (t, y1)
    a = (b, y0)
    m = lambda k: (a[0] + (t + lean - a[0]) * k, a[1] + (y1 - r - a[1]) * k)      # noqa: E731
    return [m(0), m(.4), m(.75), m(1), (t - r * .29, y1 - r * .29), (t - r, y1), (max(t - r, 0) * .5, y1 + crown * .75), (0, y1 + crown)]


# the fairing over controls, gearbox, APU and the tail drive shaft: x, base half, top half, top y, corner, crown
_FAIR = [(1.875, .06, .03, 1.835, .02, .005), (1.92, .22, .15, 1.875, .06, .015), (2.02, .40, .29, 1.935, .11, .03), (2.20, .55, .42, 1.985, .15, .04), (2.50, .69, .53, 2.065, .17, .045), (3.00, .82, .61, 2.175, .19, .045),
         (3.50, .87, .635, 2.265, .19, .04), (3.87, .88, .65, 2.32, .19, .035), (4.40, .88, .65, 2.39, .18, .03), (4.90, .88, .65, 2.425, .17, .025), (5.30, .88, .645, 2.41, .17, .025), (6.00, .87, .62, 2.345, .17, .02),
         (6.50, .86, .60, 2.32, .16, .02), (7.00, .85, .58, 2.28, .16, .02), (7.50, .80, .53, 2.13, .15, .02), (7.86, .69, .44, 2.02, .15, .02), (8.23, .47, .31, 1.90, .13, .02), (8.55, .29, .20, 1.80, .10, .015), (8.90, .175, .135, 1.70, .07, .012),
         (9.25, .140, .105, 1.62, .05, .01), (10.81, .118, .09, 1.39, .045, .01), (12.28, .095, .07, 1.18, .035, .008), (12.60, .085, .06, 1.17, .03, .006)]
_base = [(8.0, 1.60), (8.55, 1.42), (9.25, 1.38), (12.28, .98), (12.6, .95)]


def _roof(x, s):
    lo, hi = POD.sec(x)[1], POD.sec(x)[2]
    for _ in range(30):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if POD.half(x, mid) > s else (lo, mid)
    return lo


FAIR = K.Profile([(x, sec(b, t, y1, r, cr, _roof(x, b) - .03)) for x, b, t, y1, r, cr in _FAIR])

# engine nacelle rings: x, centre y, centre s, radius across, radius up
NAC = [(4.27, 2.105, .845, .330, .285), (4.29, 2.105, .850, .352, .305), (4.36, 2.105, .855, .366, .322), (4.50, 2.105, .855, .372, .328), (4.88, 2.105, .855, .372, .330), (5.50, 2.095, .850, .368, .325), (6.02, 2.065, .845, .358, .312), (6.20, 2.055, .840, .345, .300)]

# --- openings ------------------------------------------------------------------------------------
FLOOR_Y = .215
CDOOR_X, CDOOR_Y = (3.735, 5.475), (.165, 1.632)
PDOOR = [(1.150, .430), (2.125, .430), (2.125, 1.640), (1.640, 1.640), (1.150, .930)]
PWIN = [(1.245, .885), (2.065, .885), (2.065, 1.365), (2.030, 1.580), (1.690, 1.580), (1.235, .960)]
GWIN = [(2.715, .690), (3.365, .690), (3.365, 1.615), (2.715, 1.615)]            # the gunner's window, slid open
CWIN = [(3.885, 4.480), (4.695, 5.340)]
CWIN_Y = (.700, 1.500)
W_MID = [(-.262, 1.115), (.262, 1.115), (.262, 1.630), (-.262, 1.630)]
W_SIDE = [(.345, 1.105), (.70, 1.055), (1.025, .945), (.905, 1.615), (.345, 1.630)]
ROOFWIN = [(1.600, .330), (1.975, .330), (1.975, .955), (1.80, .975), (1.67, .90), (1.61, .72)]
CHIN = [(.385, .655), (.430, .790), (.560, .850), (1.075, .850), (1.085, .560), (1.075, .395), (.945, .185), (.720, .240), (.500, .390), (.410, .530)]
N = 24
QUILT_X, QUILT = 2.20, .60          # soundproofing tiles: rings of the cabin lining


def pod_xs():
    return [0.0, .008, .02, .04, .07, .12, .18, .25, .33, .42, .52, .64, .76, .86, .93] + xs(1.0, 1.9, .05) + [2.0, 2.1, 2.3, 2.5, 3.0, 3.7, 4.5, 5.4, 5.8, 6.0, 6.2, 6.4, 6.7, 7.0, 7.3, 7.6, 7.85, 8.1, 8.25, 8.4, 9.25, 10.0, 11.1, 11.22, 11.35, 11.5, 11.9, 12.35, 13.2, 13.7, 13.85, 13.92, 13.965]


def side_cut(poly, sd, m, r=.05, s0=.6, s1=1.7):
    return K.prism_side("c", F, K.round_poly(poly, r) if r else poly, sd * s0, sd * s1, m)


def shrink(poly, g):
    """The polygon drawn in by g towards its middle (small gaps round doors)."""
    n = len(poly)
    out = []
    area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    sg = 1 if area > 0 else -1
    for i in range(n):
        p, a, c = Vector(poly[i]), Vector(poly[i - 1]), Vector(poly[(i + 1) % n])
        d1, d2 = (p - a).normalized(), (c - p).normalized()
        n1, n2 = Vector((-d1.y, d1.x)) * sg, Vector((-d2.y, d2.x)) * sg
        b = (n1 + n2) / max(1 + n1.dot(n2), .2)
        out.append(tuple(p + b * g))
    return out


def rect(x, y):
    return [(x[0], y[0]), (x[1], y[0]), (x[1], y[1]), (x[0], y[1])]


def on(x, y, sd, e=0.0):
    return (x, y, sd * (POD.half(x, y) + e))


def build_pod(b):
    m = b.m
    sk, inn, rub, edge = m["skin"], m["cabin"], m["rubber"], m["edge"]
    ax = pod_xs()
    outer = K.skin("UH60_Hull", F, POD, ax, N, sk)
    solid = b.solid = K.copy(outer, "solid")
    core = K.skin("core", F, K.Loft(POD.st, .04), [x for x in ax if .3 < x < 2.15] + [QUILT_X + QUILT * i for i in range(8)], N, inn)
    K.boolean(outer, core)
    cdoor, cwins = rect(CDOOR_X, CDOOR_Y), [rect(w, CWIN_Y) for w in CWIN]
    glasscut = []
    for sd, nm in ((1, "R"), (-1, "L")):
        for node, poly, r, wins, wr in (("cdoor_", cdoor, .05, cwins, .07), ("pdoor_", PDOOR, .04, [PWIN], .07)):
            d = K.copy(outer, "UH60_Door_" + nm)
            # the cockpit door's front edge lies aslant on the nose, where its thickness shows wide: a dark seal
            K.boolean(d, side_cut(shrink(poly, .006), sd, rub if node == "pdoor_" else edge, r), 'INTERSECT')
            for w in wins:
                K.boolean(d, side_cut(w, sd, rub, wr))
            b.add(node + nm, d)
            K.boolean(outer, side_cut(poly, sd, rub if node == "pdoor_" else edge, r))
            for w in wins:                            # its panes, from the solid's own surface
                g = K.copy(solid, "UH60_DoorGlass_" + nm)
                g.data.materials[0] = m["glass"]
                K.boolean(g, side_cut(w, sd, rub, wr), 'INTERSECT')
                K.drop_faces(g, lambda f, n: "Glass" not in n)
                for v in g.data.vertices:             # 12 mm in
                    v.co.x -= sd * .012
                b.add(node + "glass_" + nm, g)
        K.boolean(outer, side_cut(GWIN, sd, edge, .04))
        glasscut.append(side_cut(CHIN, sd, rub, .05, .30))
        q = K.prism_front("c", F, K.round_poly([(sd * s, y) for s, y in W_SIDE], .05), .6, 1.62, rub)
        glasscut.append(q)
        glasscut.append(K.prism_top("c", F, K.round_poly([(x, sd * s) for x, s in ROOFWIN], .05), 1.35, 2.1, rub))
    glasscut.append(K.prism_front("c", F, K.round_poly(W_MID, .03), .6, 1.62, rub))
    # one at a time: windscreen and roof panes overlap in the air, not on the skin
    keep = [K.copy(q, "keep") for q in glasscut]
    for q in glasscut:
        K.boolean(outer, q)
    for q in keep:
        g = K.skin("UH60_Glass", F, K.Loft(POD.st, .012), [x for x in ax if x < 2.6], N, m["glass"])
        g.data.materials.append(rub)
        K.boolean(g, q, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
    b.add("body", outer)
    trim(b)


def frame_line(name, poly, sd, w, mat, r=.05, e=.004, seg=4):
    p = K.round_poly(poly, r)
    return tube(name, [on(x, y, sd, e) for x, y in p + p[:1]], w, mat, seg)


def trim(b):
    """Window frames, windscreen posts, door hardware, rails."""
    m = b.m
    for sd, nm in ((1, "R"), (-1, "L")):
        b.add("pdoor_" + nm, frame_line("pwf", PWIN, sd, .014, m["frame"]))
        for w in CWIN:
            b.add("cdoor_" + nm, frame_line("cwf", rect(w, CWIN_Y), sd, .015, m["frame"], .07))
        b.add("body", frame_line("chf", CHIN, sd, .012, m["frame"]))
        b.add("body", frame_line("gwf", GWIN, sd, .012, m["frame"], .04))
        # handles
        b.add("pdoor_" + nm, tube("hd", [on(1.88, .775, sd, .0), on(1.89, .775, sd, .03), on(2.0, .775, sd, .03), on(2.01, .775, sd, .0)], .011, m["black"], 6))
        b.add("cdoor_" + nm, tube("hd", [on(3.79, .585, sd, .0), on(3.80, .585, sd, .035), on(3.93, .585, sd, .035), on(3.94, .585, sd, .0)], .012, m["black"], 6))
        # cockpit door hinges, on the nose frame ahead of the door
        for y in (.80, .53):
            b.add("pdoor_" + nm, box("hin", on(1.24, y, sd, .012), (.16, .045, .03), m["olive"], .008))
            b.add("body", box("hinb", on(1.125, y, sd, .012), (.045, .06, .035), m["olive"], .008))
        # cabin door rails: top, bottom, aft along the tail end of the cabin
        for y, w in ((1.672, .020), (.135, .018)):
            b.add("body", tube("rail", [on(x, y, sd, .012 + .16 * max(0, (x - 6.0) / 1.2) ** 1.6) for x in xs(3.70, 7.15, .35)], w, m["olive"], 6))
        # the gunner's window panes, slid forward one behind the other: long rounded windows
        for k, e in enumerate((.018, .040)):
            x0 = 2.20 + .02 * k
            pw = rect((x0, x0 + .47), (.66, 1.625))
            ob = panel_on(pw, sd, e, .02, m["olive"], [rect((x0 + .10, x0 + .37), (.725, 1.545))])
            b.add("body", ob)
            gl = panel_on(rect((x0 + .10, x0 + .37), (.725, 1.545)), sd, e, .004, m["glass"], [], .13)
            b.add("glass", gl)
        for y in (.655, 1.635):
            b.add("body", tube("gr", [on(x, y, sd, .035) for x in xs(2.18, 3.37, .3)], .013, m["olive"], 5))
        # maintenance steps, door-jettison handle, data plate
        b.add("body", box("dp", on(2.44, .46, sd, .004), (.14, .07, .012), m["edge"], .004))
    # windscreen: outer frame bars and wipers
    fy = lambda s, y: windscreen_x(s, y)          # noqa: E731
    for sd in (1, -1):
        for s0, s1 in ((.303, .303),):
            b.add("body", tube("wpost", [(fy(sd * s0, y) - .004, y, sd * s0) for y in (1.09, 1.25, 1.4, 1.55, 1.65)], .017, m["frame"], 6))
        b.add("body", tube("wbase", [(fy(sd * s, y) - .003, y, sd * s) for s, y in ((0, 1.092), (.34, 1.085), (.70, 1.03), (1.045, .915))], .014, m["frame"], 6))
        p = K.round_poly(W_SIDE, .05)
        dense = [(p0[0] + (p1[0] - p0[0]) * i / n, p0[1] + (p1[1] - p0[1]) * i / n) for p0, p1 in zip(p, p[1:] + p[:1]) for n in [max(1, round(math.dist(p0, p1) / .05))] for i in range(n)]
        up = [q for q in dense if q[0] > .93 or q[1] > 1.55]          # round its outer post and along the top
        k = max(range(len(up)), key=lambda i: math.dist(up[i], up[i - 1]))
        b.add("body", tube("wtop", [(fy(sd * s, y) - .003, y, sd * s) for s, y in up[k:] + up[:k]], .011, m["frame"], 5))
        piv = (fy(sd * .60, 1.055) - .015, 1.055, sd * .60)
        tip = (fy(sd * .37, 1.36) - .04, 1.36, sd * .37)
        b.add("body", tube("wip", [piv, (piv[0] - .03, piv[1] + .03, piv[2]), tip], .008, m["black"], 5), K.lathe("wpv", [(.028, -.02), (.028, .03), (.016, .045), (0, .045)], D(*piv), F.dir(-.7, .7), m["black"], 10, caps=False))
        b.add("body", tube("wblade", [(fy(sd * .37, y) - .022, y, sd * .37) for y in (1.14, 1.30, 1.45, 1.57)], .007, m["rubber"], 4))


def windscreen_x(s, y):
    """Where the skin is at height y, s to the side, on the front of the pod."""
    lo, hi = POD.x0, 2.2
    for _ in range(30):
        mid = (lo + hi) / 2
        inside = POD.sec(mid)[2] > y and POD.half(mid, y) > abs(s)
        lo, hi = (lo, mid) if inside else (mid, hi)
    return hi


def panel_on(poly, sd, e, t, mat, holes=(), r=.03):
    """A flat-lying panel following the skin `e` outside it, t thick, with rounded holes."""
    x0, x1 = min(p[0] for p in poly), max(p[0] for p in poly)
    y0, y1 = min(p[1] for p in poly), max(p[1] for p in poly)
    vs, fs = [], []
    nx, ny = 2, 10
    for k, off in enumerate((e, e + t)):
        for i in range(nx + 1):
            for j in range(ny + 1):
                x, y = x0 - .02 + (x1 - x0 + .04) * i / nx, y0 - .02 + (y1 - y0 + .04) * j / ny
                vs.append(D(*on(x, y, sd, off)))
    q = (nx + 1) * (ny + 1)
    ix = lambda k, i, j: k * q + i * (ny + 1) + j       # noqa: E731
    for i in range(nx):
        for j in range(ny):
            fs += [(ix(0, i, j), ix(0, i, j + 1), ix(0, i + 1, j + 1), ix(0, i + 1, j)), (ix(1, i, j), ix(1, i + 1, j), ix(1, i + 1, j + 1), ix(1, i, j + 1))]
    for i in range(nx):
        fs += [(ix(0, i, 0), ix(0, i + 1, 0), ix(1, i + 1, 0), ix(1, i, 0)), (ix(0, i, ny), ix(1, i, ny), ix(1, i + 1, ny), ix(0, i + 1, ny))]
    for j in range(ny):
        fs += [(ix(0, 0, j), ix(1, 0, j), ix(1, 0, j + 1), ix(0, 0, j + 1)), (ix(0, nx, j), ix(0, nx, j + 1), ix(1, nx, j + 1), ix(1, nx, j))]
    ob = S.mesh_object("panel", vs, fs, mat, True)
    S.fix_normals(ob)
    K.boolean(ob, side_cut(poly, sd, mat, r), 'INTERSECT')
    for h in holes:
        K.boolean(ob, side_cut(h, sd, mat, .13))
    ob.data.set_sharp_from_angle(angle=.6)
    return ob


# --- top: fairing, engines, exhausts ----------------------------------------------------------------
def rings(name, secs, mat, seg=24, caps=(True, True), e=2.3):
    """Rounded tubes lying along x: rings (x, cy, cs, rs, ry)."""
    vs, fs = [], []
    for x, cy, cs, rs, ry in secs:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c, s = math.cos(a), math.sin(a)
            k = (abs(c) ** e + abs(s) ** e) ** (-1 / e)
            vs.append(D(x, cy + ry * k * s, cs + rs * k * c))
    for k in range(len(secs) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            fs.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
    if caps[0]:
        fs.append(tuple(range(seg))[::-1])
    if caps[1]:
        fs.append(tuple(range((len(secs) - 1) * seg, len(secs) * seg)))
    ob = S.mesh_object(name, vs, fs, mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    return ob


def keep_out(ob):
    """Cuts away whatever of a fairing would show inside the cabin: it ends within the skin."""
    ax = [x for x in pod_xs() if x < 6.6]
    return K.boolean(ob, K.skin("core2", F, K.Loft(POD.st, .02), ax, N, ob.data.materials[0]))


def mirror_add(b, node, parts):
    """Joined parts built to starboard, and their port copy. Painted skins stay objects of their own."""
    for o in [o for o in parts if o.name.startswith("UH60_")]:
        parts.remove(o)
        b.add(node, o, K.mirrored(K.copy(o, o.name.split(".")[0] + "_port")))
    ob = S.join("pair", parts)
    ob.data.transform(ob.matrix_world)
    ob.matrix_world.identity()
    p = K.mirrored(K.copy(ob, "pairL"))
    b.add(node, ob, p)


def build_top(b):
    m = b.m
    sk = m["skin"]
    fx = [1.875, 1.89, 1.92, 1.96, 2.02, 2.1, 2.2, 2.35, 2.5, 2.75, 3.0, 3.4, 3.87, 4.4, 4.9, 5.3, 6.0, 6.5, 7.0, 7.25, 7.5, 7.68, 7.86, 8.05, 8.23, 8.4, 8.55, 8.72, 8.9, 9.08, 9.25, 10.0, 10.81, 12.28, 12.6]
    h = K.skin("UH60_Fair", F, FAIR, fx, 20, sk)
    # open well round the shaft for the control rods and swashplate
    K.boolean(h, K.lathe("c", [(.52, -.95), (.52, .1)], HUB, MAST, m["duct"], 28))
    b.add("top", h)
    b.add("top", K.lathe("wrim", [(.52, -.03), (.545, -.01), (.545, .012), (.52, .02), (.515, -.03)], HUB + MAST * (2.43 - HUB_Y), MAST, m["olive"], 28, caps=False))
    parts = []
    A = parts.append
    # inlet: a lip rolling into a dark duct with the T700's particle separator swirl vanes at the back
    A(rings("UH60_Nac", NAC + [(6.32, 2.05, .835, .30, .26)], sk, 28))
    K.boolean(parts[-1], K.lathe("c", [(.255, -.2), (.25, .10), (.20, .42), (.20, .5)], D(4.27, 2.105, .85), F.dir(1, 0), m["duct"], 24))
    A(K.lathe("lip", [(.255, .015), (.262, -.012), (.285, -.028), (.312, -.020), (.327, .01)], D(4.27, 2.105, .85), F.dir(1, 0), m["olive"], 28, caps=False))
    c, ax = D(4.62, 2.105, .85), F.dir(1, 0)
    A(K.lathe("bullet", [(0, -.26), (.05, -.23), (.085, -.15), (.10, 0), (.10, .06)], c, ax, m["steel"], 16, caps=False))
    for k in range(12):
        a = 2 * math.pi * k / 12
        d = F.dir(0, math.sin(a), math.cos(a))
        t = ax.cross(d)
        A(K.foil("vane", [(c + d * r - ax * .05 - t * .03, c + d * r + ax * .05 + t * .03, t, .10) for r in (.09, .205)], m["steel_d"], 3))
    # engine starter fairing: the round-nosed bulge ahead of the inlet, inboard
    A(rings("nose", [(3.88, 2.08, .66, .04, .05), (3.90, 2.08, .665, .10, .12), (3.96, 2.08, .67, .15, .175), (4.06, 2.08, .675, .185, .215), (4.30, 2.08, .68, .20, .23), (4.60, 2.08, .68, .20, .23)], m["olive"], 20))
    # inlet anti-ice band, forward cowl joint, latches, the data window with its bolts
    A(rings("band", [(4.845, 2.105, .855, .382, .340), (4.905, 2.105, .855, .382, .340)], m["olive"], 28))
    for y in (1.92, 2.28):
        for x in (4.95, 5.90):
            g = (.372, .328, .855, 2.105) if x < 5 else (.360, .315, .846, 2.072)          # the ring there
            q = abs(y - g[3]) / g[1]
            A(box("lat", (x, y, g[2] + g[0] * (1 - q ** 2.3) ** (1 / 2.3)), (.07, .045, .025), m["steel_d"], .005))
    A(box("win", (4.62, 2.14, 1.228), (.16, .11, .012), m["black"], .004))
    # plates where the nacelle meets the roof
    A(keep_out(shell("sad", [(4.45, .58, 1.10, 1.62, 1.84), (4.9, .56, 1.13, 1.62, 1.86), (6.0, .56, 1.12, 1.60, 1.84), (6.7, .56, 1.02, 1.56, 1.80), (7.2, .55, .80, 1.55, 1.74), (7.55, .50, .58, 1.55, 1.64)], m["olive"], .06)))
    hirss(b, A)
    mirror_add(b, "top", parts)
    # APU exhaust and its intake grille, oil cooler exhaust, rotor brake scoop, ice detector
    b.add("top", K.lathe("apu", [(.15, -.06), (.15, .13), (.135, .14), (.125, .12), (.125, -.05), (0, -.05)], D(7.05, 2.27, -.30), F.dir(.25, 1), m["exhaust"], 20, caps=False))
    b.add("top", shell("ircm", [(5.80, -.27, .27, 2.34, 2.425), (6.28, -.27, .27, 2.30, 2.415)], m["olive"], .02))
    b.add("top", K.lathe("irb", [(.20, 0), (.205, .02), (.19, .05), (.185, .16), (.17, .20), (.0, .205)], D(6.04, 2.41, 0), F.dir(0, 1), m["lens_red"], 24, caps=False))
    b.add("top", box("grl", (2.22, 2.02, 0), (.21, .035, .32), m["black"], .004, 14))
    for k in range(5):
        b.add("top", box("grb", (2.145 + k * .038, 2.02 + k * .0095, 0), (.008, .045, .32), m["olive"], 0, 14))
    b.add("top", K.lathe("cap", [(.075, 0), (.07, .018), (.03, .025), (0, .026)], D(4.06, 2.345, .52), F.dir(-.1, 1), m["olive"], 16, caps=False))
    for x, y in ((9.24, 1.63), (10.81, 1.41)):                     # drive shaft cover joints
        b.add("top", tube("dsj", [(x, y + dy, s) for s, dy in ((-.118, -.17), (-.108, -.04), (-.06, .012), (.06, .012), (.108, -.04), (.118, -.17))], .010, m["olive"], 5))
    # wire-strike cutter over the cockpit, pitot masts, air data vane
    b.add("top", K.foil("wsps", [(D(1.98, 1.90), D(2.30, 1.98), F.dir(0, 0, 1), .03), (D(1.74, 2.17), D(1.90, 2.23), F.dir(0, 0, 1), .025)], m["olive"], 3))
    b.add("top", tube("wsb", [(1.765, 2.19, 0), (2.05, 2.02, 0)], .010, m["steel"], 5))
    for sd in (1, -1):
        b.add("top", K.foil("pitm", [(D(2.42, 1.77, sd * .90), D(2.58, 1.77, sd * .90), F.dir(0, 0, 1), .035), (D(2.26, 1.965, sd * .955), D(2.36, 1.965, sd * .955), F.dir(0, 0, 1), .03)], m["olive"], 4))
        b.add("top", tube("pito", [(2.36, 1.972, sd * .955), (2.12, 1.972, sd * .955)], .016, m["steel"], 8, [.018, .012]))
        # the sliding door's long rain gutter and the roof's step
        b.add("top", keep_out(shell("gut", [(2.05, sd * .90, sd * .96, 1.715, 1.755), (2.16, sd * .87, sd * 1.03, 1.70, 1.79), (2.35, sd * .86, sd * 1.07, 1.69, 1.80), (3.0, sd * .86, sd * 1.10, 1.665, 1.785), (3.3, sd * .85, sd * 1.12, 1.65, 1.77)], m["olive"], .03)))


def hirss(b, A):
    """Hover infrared suppressor on each engine: a boxy elbow behind the nacelle that turns the exhaust
    outboard, open and finned inside, a cooling-air mouth ahead of it and the flat tail fin on top."""
    m = b.m
    A(rings("coll", [(6.16, 2.055, .84, .27, .235), (6.52, 2.055, .85, .25, .22)], m["duct"], 20))
    # the outer shroud: from round behind the engine to a slanting rectangle facing out and aft
    path = [((6.30, 2.06, .86), (1, 0), .33, .27, 2.6), ((6.60, 2.07, .90), (1, .20), .325, .27, 3.4), ((6.92, 2.09, .985), (1, .55), .33, .265, 4.5), ((7.24, 2.11, 1.13), (1, .80), .35, .255, 6)]
    seg = 28

    def ring(p, inset=0.0):
        (x, y, s), (dx, ds), rw, rh, e = p
        k = math.hypot(dx, ds)
        ox, os_ = -ds / k, dx / k                    # across the flow, outboard
        out = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c, q = math.cos(a), math.sin(a)
            r = (abs(c) ** e + abs(q) ** e) ** (-1 / e)
            u, v = (rw - inset) * r * c, (rh - inset) * r * q
            out.append(D(x + ox * u, y + v, s + os_ * u))
        return out
    for inset, mat, flip in ((0.0, m["olive"], 1), (.022, m["exhaust"], -1)):
        vs = [v for p in path for v in ring(p, inset)]
        fs = [(k * seg + i, k * seg + (i + 1) % seg, (k + 1) * seg + (i + 1) % seg, (k + 1) * seg + i) for k in range(len(path) - 1) for i in range(seg)]
        ob = S.mesh_object("hirss", vs, fs, mat, True)
        # outward for the skin, inward for the lining
        c = sum((v.co for v in ob.data.vertices), Vector()) / len(vs)
        if sum((p.center - c).dot(p.normal) for p in ob.data.polygons) * flip < 0:
            ob.data.flip_normals()
        ob.data.set_sharp_from_angle(angle=.7)
        A(ob)
    # rims joining the two skins, front and back
    for p in (path[0], path[-1]):
        a, c = ring(p), ring(p, .022)
        ob = S.mesh_object("hrim", a + c, [(i, (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)], m["steel_d"], False)
        n = F.dir(-1, 0) if p is path[0] else F.dir(p[1][0], 0, p[1][1])
        if ob.data.polygons[0].normal.dot(n) < 0:
            ob.data.flip_normals()
        A(ob)
    # cooling fins across the mouth
    (x, y, s), (dx, ds), rw, rh, _ = path[-1]
    k = math.hypot(dx, ds)
    ox, os_, fx, fs_ = -ds / k, dx / k, dx / k, ds / k
    for i in range(-3, 4):
        u = i * .085
        v = [D(x + ox * u - fx * a, y + h, s + os_ * u - fs_ * a) for a, h in ((.04, -rh + .02), (.04, rh - .02), (.34, rh - .03), (.34, -rh + .03))]
        o = S.mesh_object("hfin", v, [(0, 1, 2, 3)], m["exhaust"], False)
        S.solidify(o, .010)
        S.apply_mods(o)
        A(o)
    # the inner baffle: the hot pipe ends here
    A(rings("hot", [(6.50, 2.06, .88, .20, .18), (6.84, 2.075, .93, .20, .18)], m["black"], 16))
    # flat fin over the outlet, pointing aft and out, with its bracing web
    fin = [(6.62, .62), (7.66, 1.00), (7.52, 1.36), (6.98, 1.30), (6.70, 1.18)]
    o = S.mesh_object("hplate", [D(px, 2.335 + (px - 6.62) * .115, ps) for px, ps in fin], [tuple(range(5))], m["olive"], False)
    S.solidify(o, .022)
    S.apply_mods(o)
    A(o)
    for q in (.98, 1.16):
        A(K.foil("web", [(D(6.80, 2.32, q), D(7.36, 2.32, q + .06), F.dir(0, 0, 1), .03), (D(6.80, 2.35, q), D(7.50, 2.425, q + .06), F.dir(0, 0, 1), .02)], m["olive"], 3))
    # the fairing that carries the shroud into the fuselage
    A(shell("hfair", [(6.28, .54, .80, 1.68, 2.27), (6.9, .52, .84, 1.66, 2.26), (7.3, .48, .80, 1.62, 2.13), (7.65, .42, .66, 1.60, 1.96), (7.95, .36, .50, 1.58, 1.80), (8.12, .30, .36, 1.56, 1.66)], m["olive"], .08))


# --- tail ----------------------------------------------------------------------------------------------
TAX = Vector((math.cos(math.radians(20)), 0, math.sin(math.radians(20))))     # canted tail rotor axis, to starboard and up
TAIL_HUB = D(14.53, 3.275, .415)


def build_tail(b):
    m = b.m
    sk = m["skin"]
    # the swept fin with its drive shaft fairing ahead of the front spar
    fin = [(12.55, 13.62, .88, .165), (12.62, 13.72, 1.12, .165), (12.80, 13.84, 1.35, .155), (13.30, 14.35, 1.90, .145), (13.80, 14.77, 2.46, .14), (14.22, 15.10, 2.95, .14), (14.38, 15.24, 3.15, .14)]
    ob = K.foil("UH60_Fin", [(D(a, y), D(c, y + .0), F.dir(0, 0, 1), th * 1.0 / max(c - a, .1) * (c - a) * 2) for a, c, y, th in fin], sk, 10)
    b.add("fin", ob)
    # the slatted lower trailing edge
    b.add("fin", K.foil("UH60_FinTab", [(D(13.72, 1.31), D(14.35, 1.40), F.dir(0, 0, 1), .07), (D(14.10, 1.90), D(14.80, 1.90), F.dir(0, 0, 1), .06)], sk, 4))
    for y in (1.43, 1.55, 1.69, 1.80):
        x0 = 13.80 + (y - 1.40) * .70
        b.add("fin", box("slat", (x0 + .28, y, 0), (.44, .018, .075), m["black"]))
    # intermediate gearbox: grille in the fin's root, both sides, and the gearbox pod on top
    for sd in (1, -1):
        for k in range(5):
            b.add("fin", box("igb", (12.72 + k * .035, .995 + k * .03, sd * (.158 + .003 * k)), (.022, .20 - .01 * k, .02), m["black"]))
        for t in (.18, .42, .66, .90):
            x, y = 13.10 + 1.16 * t, 1.38 + 1.35 * t
            b.add("fin", tube("stp", [(x - .02, y - .02, sd * .10), (x - .02, y - .02, sd * .20), (x + .05, y + .05, sd * .20), (x + .05, y + .05, sd * .10)], .009, m["steel"], 5))
    b.add("fin", rings("UH60_TGB", [(14.20, 3.17, -.06, .03, .05), (14.23, 3.17, -.06, .13, .15), (14.30, 3.16, -.065, .22, .235), (14.42, 3.155, -.07, .285, .295), (14.58, 3.15, -.07, .30, .305), (14.76, 3.15, -.06, .27, .265), (14.93, 3.17, -.045, .19, .18), (15.05, 3.19, -.03, .10, .10), (15.09, 3.20, -.025, .03, .03)], m["olive"], 24, e=2.0))
    b.add("fin", rings("tcone", [(14.55, 3.32, 0, .14, .12), (14.95, 3.31, 0, .115, .10), (15.22, 3.285, 0, .07, .06), (15.33, 3.27, 0, .045, .04)], m["olive"], 16, e=2.0))
    b.add("fin", K.lathe("tlt", [(.042, 0), (.036, .035), (.018, .055), (0, .06)], D(15.33, 3.27, 0), F.dir(1, 0), m["lamp"], 12, caps=False))
    for k in range(5):
        b.add("fin", box("tgr", (14.76 + k * .05, 3.12, -.332 + k * .028), (.022, .30 - k * .045, .02), m["black"]))
    b.add("fin", K.lathe("bcn", [(.055, 0), (.055, .05), (.045, .06), (.05, .07), (.05, .12), (.035, .14), (0, .145)], D(14.67, 3.43, -.03), F.dir(0, 1), m["red_lamp"], 14, caps=False))
    b.add("fin", tube("whip", [(15.10, 3.26, .02), (15.22, 3.62, .02), (15.45, 4.35, .02)], .006, m["black"], 4, [.014, .007, .004]))
    # tail rotor output housing
    b.add("fin", K.lathe("tout", [(.15, -.36), (.145, -.20), (.115, -.12), (.10, -.10), (.07, -.09)], TAIL_HUB, TAX, m["olive"], 18, caps=False))
    # the all-moving stabilator, on its hinge arms and actuator
    for sd in (1, -1):
        o = K.foil("UH60_Stab", [(D(13.49, 1.21, sd * .06), D(14.50, 1.205, sd * .06), F.dir(0, 1), .17), (D(13.52, 1.21, sd * 1.1), D(14.42, 1.205, sd * 1.1), F.dir(0, 1), .155), (D(13.555, 1.21, sd * 2.10), D(14.335, 1.205, sd * 2.10), F.dir(0, 1), .135), (D(13.60, 1.21, sd * 2.175), D(14.31, 1.205, sd * 2.175), F.dir(0, 1), .08)], sk, 8)
        b.add("stab", o)
        b.add("fin", tube("sarm", [(13.30, 1.02, sd * .16), (13.60, 1.19, sd * .20)], .035, m["olive"], 8))
        b.add("stab", K.lathe("posl", [(.03, 0), (.03, .05), (.018, .07), (0, .075)], D(13.72, 1.21, sd * 2.165), (sd, 0, 0), m["red_lamp" if sd < 0 else "green_lamp"], 10, caps=False))
        b.add("body", K.lathe("fml", [(.045, 0), (.042, .012), (0, .02)], D(*on(12.67, .725, sd)), (sd, 0, 0), m["lamp"], 12, caps=False))
        b.add("body", tube("step", [on(10.45, .665, sd, -.01), on(10.50, .665, sd, .06), on(10.70, .665, sd, .06), on(10.76, .665, sd, -.01)], .012, m["olive"], 6))
    b.add("fin", tube("sact", [(13.95, 1.62, 0), (13.98, 1.27, 0)], .03, m["steel_d"], 8))


# --- undercarriage ---------------------------------------------------------------------------------------
WHEEL = (3.46, -.215, 1.335)


def build_gear(b):
    m = b.m
    parts = []
    A = parts.append
    A(wheel("mw", D(*WHEEL), .325, .255, m))
    bpy.context.view_layer.update()
    # drag beam: faired stub on the fuselage with step and lamp, tube arm, ribbed joint, axle fork
    A(keep_out(shell("stub", [(1.875, 1.04, 1.24, .20, .30), (1.93, 1.04, 1.33, .13, .335), (2.10, 1.02, 1.365, .075, .345), (2.40, 1.00, 1.375, .03, .275), (2.62, 1.00, 1.35, .025, .20), (2.66, 1.02, 1.32, .035, .185)], m["olive"], .06)))
    A(tube("arm", [(2.62, .105, 1.17), (3.02, -.055, 1.17), (3.40, -.20, 1.17)], .062, m["olive"], 12, [.078, .062, .058]))
    for t in (.10, .22, .34):
        x = 2.62 + .8 * t
        A(K.lathe("rib", [(.07, -.018), (.088, -.012), (.088, .012), (.07, .018)], D(x, .105 - .30 * t * 1.05, 1.17), F.dir(.93, -.36), m["steel_d"], 14, caps=False))
    A(tube("axle", [(3.44, -.215, 1.10), WHEEL], .045, m["steel"], 10))
    A(K.lathe("knk", [(0, -.09), (.075, -.085), (.082, 0), (.075, .085), (0, .09)], D(3.44, -.205, 1.17), (1, 0, 0), m["olive"], 14, caps=False))
    # shock strut: two-stage, standing in the open up to the fairing under the roof
    A(tube("str1", [(3.50, -.10, 1.225), (3.515, .33, 1.265)], .042, m["chrome"], 12))
    A(K.lathe("str2", [(.0, -.01), (.075, 0), (.082, .04), (.066, .07), (.066, .52), (.078, .55), (.078, .62), (.060, .64), (.060, 1.02), (.0, 1.03)], D(3.51, .32, 1.262), (D(3.535, 1.40, 1.262) - D(3.51, .32, 1.262)).normalized(), m["olive"], 14, caps=False))
    A(tube("line", [(3.44, -.12, 1.20), (3.40, .25, 1.30), (3.43, .75, 1.335), (3.45, 1.30, 1.31)], .009, m["black"], 5))
    A(tube("tl1", [(3.47, .30, 1.30), (3.37, .10, 1.24), (3.44, -.12, 1.20)], .014, m["steel"], 6))
    A(box("sbk", (3.51, .64, 1.215), (.16, .10, .10), m["olive"], .015))
    # the bulge that takes the strut's top, on the skin under the gutter
    A(keep_out(shell("sfair", [(3.28, 1.02, 1.15, 1.50, 1.68), (3.32, 1.02, 1.26, 1.42, 1.715), (3.40, 1.02, 1.335, 1.365, 1.735), (3.52, 1.02, 1.375, 1.335, 1.745), (3.64, 1.02, 1.365, 1.35, 1.735), (3.74, 1.02, 1.30, 1.40, 1.70), (3.80, 1.02, 1.18, 1.47, 1.65)], m["olive"], .13)))
    A(keep_out(shell("sfair2", [(2.70, 1.00, 1.13, 1.655, 1.72), (3.0, 1.00, 1.21, 1.63, 1.745), (3.45, 1.00, 1.29, 1.60, 1.755), (3.72, 1.0, 1.26, 1.64, 1.75)], m["olive"], .05)))
    A(K.lathe("nav", [(.030, 0), (.028, .02), (.012, .034), (0, .036)], D(2.52, .115, 1.358), (1, 0, 0), m["lens"], 10, caps=False))
    mirror_add(b, "body", parts)
    for sd in (1, -1):
        b.add("body", K.lathe("nav2", [(.032, 0), (.03, .03), (.012, .045), (0, .047)], D(2.12, .23, sd * 1.36), (sd, 0, 0), m["red_lamp" if sd < 0 else "green_lamp"], 10, caps=False))
    # tail wheel on its trailing yoke
    tw = (12.32, -.212, 0)
    b.add("body", wheel("tw", D(*tw), .225, .15, m))
    b.add("body", tube("tstr", [(11.82, .28, 0), (11.90, .02, 0)], .05, m["olive"], 12), tube("tpis", [(11.90, .03, 0), (11.955, -.03, 0)], .035, m["chrome"], 10))
    b.add("body", shell("tyk", [(11.52, -.075, .075, .10, .24), (11.72, -.075, .075, -.01, .17), (11.95, -.06, .06, -.075, .055), (12.04, -.05, .05, -.10, .0)], m["olive"], .03))
    b.add("body", K.lathe("tcas", [(.05, -.12), (.062, -.10), (.062, .10), (.05, .13), (.0, .14)], D(12.02, .02, 0), F.dir(0, 1), m["olive"], 14, caps=False))
    for sd in (1, -1):
        b.add("body", tube("tfk", [(12.02, -.07, sd * .03), (12.09, -.10, sd * .105), (12.32, -.212, sd * .105)], .026, m["olive"], 8))
    b.add("body", tube("tax", [(12.32, -.212, -.12), (12.32, -.212, .12)], .022, m["steel"], 8))


# --- small things ------------------------------------------------------------------------------------------
def belly(x, s=0.0):
    yb, yc, yt, w, nt, nb = POD.sec(x)
    return yc - (yc - yb) * max(1 - min(abs(s) / w, .999) ** nb, 0) ** (1 / nb)


def build_small(b):
    m = b.m
    # landing and search lights in the belly, cargo hook, radar altimeter plates, aerials
    for x, s, r in ((1.42, .28, .085), (1.42, -.33, .10)):
        b.add("body", K.lathe("ll", [(r, -.02), (r + .008, .02), (r - .008, .028), (r - .012, .01), (0, .004)], D(x, belly(x, s), s), F.dir(-.15, -1), m["lamp"], 16, caps=False))
    b.add("body", shell("hkb", [(4.62, -.24, .24, .0, .06), (5.20, -.24, .24, .0, .06)], m["steel_d"], .01), tube("hook", [(4.92, .02, 0), (4.93, -.05, 0), (5.03, -.10, 0), (5.10, -.05, 0), (5.07, .0, 0)], .024, m["steel"], 8))
    for x in (5.7, 9.99):
        b.add("body", K.lathe("dopp", [(.055, 0), (.055, .10), (.04, .11), (.04, .16), (0, .165)] if x > 9 else [(.12, 0), (.115, .02), (0, .025)], D(x, belly(x), 0), F.dir(0, -1), m["black"], 14, caps=False))
    b.add("body", shell("adop", [(5.45, -.17, .17, -.005, .05), (5.95, -.17, .17, .0, .055)], m["radome"], .02))
    b.add("body", K.lathe("bbcn", [(.06, 0), (.06, .03), (.045, .06), (0, .075)], D(4.35, belly(4.35), 0), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    for x0, y0, sg in ((8.95, 1.685, 1), (11.55, 1.27, 1)):
        b.add("body", K.foil("vhf", [(D(x0, y0), D(x0 + .22, y0 - .02), F.dir(0, 0, 1), .03), (D(x0 + .17, y0 + .30), D(x0 + .30, y0 + .29), F.dir(0, 0, 1), .018)], m["olive"], 4))
    b.add("body", K.foil("uhf", [(D(7.75, belly(7.75) + .01), D(7.95, belly(7.95) + .01), F.dir(0, 0, 1), .03), (D(7.85, belly(7.8) - .22), D(7.96, belly(7.8) - .22), F.dir(0, 0, 1), .018)], m["olive"], 4))
    # belly step bars and the wire cutter under the nose
    b.add("body", K.foil("wsl", [(D(.98, .09), D(1.26, .07), F.dir(0, 0, 1), .03), (D(.80, -.10), D(.92, -.13), F.dir(0, 0, 1), .025)], m["olive"], 3))
    for sd in (1, -1):
        # sponson-like step along the belly with its pointed rear end
        b.add("body", keep_out(shell("sill", [(3.72, sd * .86, sd * 1.075, .075, .150), (5.5, sd * .86, sd * 1.075, .078, .155), (6.35, sd * .80, sd * 1.02, .085, .19), (6.72, sd * .70, sd * .93, .10, .24), (6.95, sd * .66, sd * .83, .13, .21), (7.08, sd * .69, sd * .76, .155, .18)], m["olive"], .02)))
        # boarding steps hung under the cabin doors and the crew's own under the cockpit
        for x0, x1 in ((2.35, 2.95), (5.55, 6.25)):
            b.add("body", tube("bstep", [(x0, belly(x0, .80) + .01, sd * .80), (x0 + .05, -.09, sd * .98), (x0 + .10, -.105, sd * 1.0), (x1 - .10, -.105, sd * 1.0), (x1 - .05, -.09, sd * .98), (x1, belly(x1, .75) + .01, sd * .75)], .016, m["olive"], 6))
        # flare / chaff dispenser on the tail (port: chaff; starboard: flares), aft of the cabin
        # formation light strips, static ports, nose hoist fittings, tie-downs
        for x, y, w in ((9.62, .95, .21), (6.62, 1.33, .18)):
            b.add("body", panel_on(rect((x - w, x + w), (y - .028, y + .028)), sd, .001, .008, m["radome"], (), .01))
        b.add("body", K.lathe("td", [(.045, 0), (.05, .02), (.02, .045), (0, .05)], D(*on(8.235, .52, sd)), (sd, 0, 0), m["steel_d"], 12, caps=False))
        b.add("body", tube("nk", [on(.80, 1.02, sd, .0), on(.79, 1.03, sd, .03), on(.70, .99, sd, .03), on(.69, .98, sd, .0)], .008, m["steel"], 5))
        # missile warning eyes: nose corners and tail
        b.add("body", K.lathe("mws", [(.05, -.02), (.05, .03), (.04, .035), (.032, .02), (0, .024)], D(*on(.27, .71, sd, .0)), F.dir(-.75, .25, sd * .62), m["lens"], 14, caps=False))
        # rescue hoist / drag handles by the door, static discharge wicks on the stabilator
        for s in (.7, 1.3, 1.9):
            b.add("stab", tube("wick", [(14.33, 1.205, sd * s), (14.56, 1.20, sd * s)], .004, m["black"], 4))
        b.add("body", tube("grab", [on(3.60, .95, sd, .0), on(3.60, .95, sd, .05), on(3.60, 1.15, sd, .05), on(3.60, 1.15, sd, .0)], .010, m["olive"], 6))
    # chaff and flare dispensers, on the port side of the tail as fitted
    for x, y in ((8.77, .945), (9.13, .905)):
        o = box("m130", on(x, y, -1, .055), (.27, .30, .13), m["olive"], .010, -30)
        b.add("body", o)
        for i in range(5):
            for j in range(6):
                u, v = (i - 2) * .046, (j - 2.5) * .046
                c, q = math.cos(math.radians(-30)), math.sin(math.radians(-30))
                p = on(x, y, -1, .121)
                b.add("body", K.lathe("cel", [(.017, 0), (.017, .004), (0, .0045)], D(p[0] + u * c - v * q, p[1] + u * q + v * c, p[2]), (-1, 0, 0), m["black"], 6, caps=False))


# --- rotors ---------------------------------------------------------------------------------------------------
R_MAIN, R_TAIL = 8.18, 1.676
BLADE0 = 45.0


def build_rotors(b):
    m = b.m
    up = MAST
    e1 = F.dir(-1, 0).cross(up).cross(up)
    e1 = (-e1).normalized()                       # forward in the disc
    e2 = up.cross(e1)                             # to port
    H = HUB
    A = lambda ob: b.add("rotor", ob)             # noqa: E731
    A(K.lathe("shaft", [(.105, -.78), (.105, -.40), (.125, -.38), (.125, -.24), (.20, -.20), (.215, -.13), (.20, -.10)], H, up, m["steel"], 22, caps=False))
    A(K.lathe("hubb", [(.12, -.13), (.27, -.10), (.30, -.06), (.30, .05), (.25, .08), (.16, .10), (.16, .16), (.10, .17), (.10, .15), (0, .15)], H, up, m["steel_d"], 22, caps=False))
    for k in range(12):
        a = 2 * math.pi * k / 12
        d = e1 * math.cos(a) + e2 * math.sin(a)
        A(S.cylinder("hbt", H + d * .13 + up * .165, H + d * .13 + up * .19, .012, None, 6, m["steel"]))
    for k in range(4):
        a = math.radians(BLADE0 + 90 * k)
        dr, dt = e1 * math.cos(a) + e2 * math.sin(a), -e1 * math.sin(a) + e2 * math.cos(a)        # turning: +dt (anticlockwise from above)
        R = lambda r, t=0.0, z=0.0, dr=dr, dt=dt: H + dr * r + dt * t + up * z                    # noqa: E731
        # titanium hub arm, a flat fork with the elastomeric bearing in its eye
        for z in (-.075, .075):
            A(K.foil("arm", [(R(.20, .17, z), R(.20, -.17, z), up, .11), (R(.45, .15, z), R(.45, -.15, z), up, .10), (R(.60, .11, z), R(.60, -.11, z), up, .12)], m["steel_d"], 4))
        A(S.tube("brg", [R(.34), R(.42), R(.58), R(.64)], .1, 14, m["black"], True, [.075, .10, .10, .08]))
        for j in range(4):
            A(K.lathe("bsh", [(.092, -.007), (.107, -.005), (.107, .005), (.092, .007)], R(.415 + j * .045), dr, m["steel"], 14, caps=False))
        # spindle, its nut, the pitch horn ahead of it, droop and anti-flap stops
        A(K.lathe("spin", [(.075, .62), (.082, .64), (.082, .70), (.066, .72), (.062, .84), (.115, .86), (.125, .88), (.125, .925), (.115, .94), (.07, .95), (.06, 1.0)], H, dr, m["steel_d"], 16))
        A(S.tube("horn", [R(.74, .05), R(.70, .20), R(.50, .33, -.02), R(.40, .345, -.03)], .034, 8, m["steel_d"], True, [.05, .042, .034, .03]))
        A(S.tube("plink", [R(.40, .345, -.03), R(.38, .32, -.70)], .017, 8, m["steel"], True))
        A(K.lathe("plk", [(.018, -.06), (.026, -.05), (.026, .05), (.018, .06)], R(.392, .335, -.30), up, m["steel_d"], 8))
        A(S.cylinder("dstop", R(.66, 0, -.12), R(.66, 0, -.05), .035, None, 10, m["steel"]))
        # lead-lag damper behind the arm, its reservoir and hose
        A(K.lathe("damp", [(.02, 0), (.03, .01), (.03, .06), (.052, .07), (.056, .09), (.056, .27), (.045, .29), (.022, .30), (.022, .40), (.03, .42), (0, .43)], R(.36, -.235, .02), R(.80, -.13, 0) - R(.36, -.235, .02), m["steel"], 14, caps=False))
        A(S.tube("dbr", [R(.27, -.10, .0), R(.33, -.22, .02), R(.37, -.235, .02)], .028, 7, m["steel_d"], True))
        A(S.tube("dbr2", [R(.80, 0, 0), R(.80, -.14, 0)], .026, 7, m["steel_d"], True))
        A(S.tube("hose", [R(.10, -.06, .16), R(.30, -.10, .19), R(.55, -.08, .20), R(.80, -.05, .17), R(1.02, -.03, .10), R(1.16, -.02, .05)], .009, 5, m["black"], True))
        # blade: cuff with ten bolts, 0.53 m chord, trim tab, 20 deg swept tip, coned 3 deg by its own stiffness
        cone = .005

        def bs(r, lead, trail, th, tw, sweep=0.0):
            z = (r - 1.0) * cone
            tr = math.radians(tw)
            return (R(r, lead * math.cos(tr) - sweep, z + lead * math.sin(tr)), R(r, -trail * math.cos(tr) - sweep, z - trail * math.sin(tr)), up, th)
        A(K.foil("cuff", [bs(.98, .07, .07, .13, 9), bs(1.05, .095, .095, .12, 9), bs(1.38, .10, .10, .10, 9), bs(1.46, .09, .09, .07, 9)], m["steel_d"], 5))
        for rr in (1.09, 1.15, 1.21, 1.27, 1.33):
            for tt in (-.045, .045):
                z = (rr - 1) * cone
                A(S.cylinder("bolt", R(rr, tt, z - .062), R(rr, tt, z + .062), .013, None, 6, m["steel"]))
        sec_ = [bs(1.40, .10, .10, .05, 9), bs(1.62, .115, .13, .05, 9), bs(1.75, .13, .20, .05, 8.8), bs(2.02, .13, .395, .05, 8.4)]
        for i in range(1, 9):
            r = 2.02 + (7.56 - 2.02) * i / 8
            sec_.append(bs(r, .13, .395, .049 - .001 * i, 8.4 - 11.0 * i / 8))
        sec_ += [bs(7.60, .13, .395, .041, -2.6), bs(8.10, .13, .395, .035, -3.2, .18), bs(8.18, .115, .37, .012, -3.2, .21)]
        A(K.foil("UH60_Blade", sec_, m["blade"], 7))
        ed = [bs(rr, .13, .385, .04, 8.4 - 11.0 * (rr - 2.02) / 5.54)[1] for rr in (5.7, 6.75)]
        tab = S.mesh_object("tab", [ed[0], ed[0] - dt * .06, ed[1] - dt * .06, ed[1]], [(0, 1, 2, 3)], m["blade"], False)
        S.solidify(tab, .006)
        S.apply_mods(tab)
        A(tab)
        # bifilar vibration absorber: a cross over the hub between the blades, tungsten weights at its tips
        a2 = a + math.pi / 4
        q, w = e1 * math.cos(a2) + e2 * math.sin(a2), -e1 * math.sin(a2) + e2 * math.cos(a2)
        A(K.foil("bif", [(H + q * .10 + w * .13 + up * .155, H + q * .10 - w * .13 + up * .155, up, .10), (H + q * .28 + w * .065 + up * .150, H + q * .28 - w * .065 + up * .150, up, .16), (H + q * .50 + w * .065 + up * .150, H + q * .50 - w * .065 + up * .150, up, .16)], m["steel_d"], 3))
        wt = S.box("bifw", H + q * .55 + up * .150, (.19, .115, .10), m["steel"], bevel=.012)
        S.rotate_mesh(wt, H + q * .55 + up * .150, up, math.degrees(math.atan2(w.dot(e2), w.dot(e1))) + 90)
        A(wt)
        for t in (-.05, .05):
            A(S.cylinder("bifb", H + q * .55 + w * t + up * .085, H + q * .55 + w * t + up * .215, .026, None, 10, m["steel_d"]))
    # swashplate in the well: the turning star with its scissors on the rotor, the still ring and servos on the airframe
    A(K.lathe("swr", [(.125, -.80), (.27, -.805), (.30, -.79), (.30, -.745), (.27, -.73), (.125, -.725)], H, up, m["steel_d"], 24))
    for k in range(4):
        a = math.radians(BLADE0 + 90 * k) + math.atan2(.32, .38)
        d = e1 * math.cos(a) + e2 * math.sin(a)
        A(S.tube("star", [H + d * .26 + up * -.765, H + d * .40 + up * -.765, H + d * .505 + up * -.755], .04, 8, m["steel_d"], True, [.055, .042, .03]))
    b.add("top", K.lathe("sws", [(.125, -.87), (.31, -.875), (.34, -.86), (.34, -.825), (.31, -.815), (.125, -.815)], H, up, m["steel"], 24))
    for a in (90, 210, 330):
        d = e1 * math.cos(math.radians(a)) + e2 * math.sin(math.radians(a))
        b.add("top", S.tube("srv", [H + d * .30 + up * -.86, H + d * .34 + up * -.97], .024, 7, m["chrome"], True))
    # tail rotor: two crossed flexbeam pairs, canted 20 degrees
    th = TAIL_HUB
    ax = TAX
    u1 = Vector((0, 1, 0))
    u2 = ax.cross(u1).normalized()
    T = lambda ob: b.add("tail", ob)              # noqa: E731
    T(K.lathe("thub", [(.05, -.10), (.075, -.09), (.075, .02), (.14, .03), (.155, .04), (.155, .075), (.10, .09), (.10, .12), (.05, .13), (.05, .19), (0, .195)], th, ax, m["steel_d"], 18, caps=False))
    for k in range(4):
        a = math.radians(90 * k)
        rd, tn = u1 * math.cos(a) + u2 * math.sin(a), -u1 * math.sin(a) + u2 * math.cos(a)
        off = .055 if k % 2 else .035
        c = th + ax * off
        T(K.foil("tarm", [(c + rd * .08 + tn * .08, c + rd * .08 - tn * .08, ax, .15), (c + rd * .30 + tn * .075, c + rd * .30 - tn * .075, ax, .20), (c + rd * .345 + tn * .09, c + rd * .345 - tn * .09, ax, .24)], m["steel_d"], 3))
        T(S.tube("tlnk", [th + ax * .165 + rd * .05 + tn * .02, th + ax * .16 + rd * .17 + tn * .12, th + ax * .06 + rd * .30 + tn * .13], .014, 6, m["steel"], True))
        T(S.tube("thrn", [c + rd * .32 + tn * .06, th + ax * .06 + rd * .30 + tn * .135], .018, 6, m["steel"], True))
        T(K.lathe("twt", [(.0, -.03), (.03, -.028), (.03, .028), (0, .03)], c + rd * .36 - tn * .075 + ax * .035, ax, m["steel"], 8, caps=False))

        def ts(r, le, te, t, tw):
            q = math.radians(tw)
            return (c + rd * r + tn * le * math.cos(q) + ax * le * math.sin(q), c + rd * r - tn * te * math.cos(q) - ax * te * math.sin(q), ax, t)
        T(K.foil("UH60_TBlade", [ts(.34, .09, .09, .15, 10), ts(.50, .09, .10, .13, 10), ts(.74, .09, .115, .11, 9), ts(.86, .10, .145, .095, 8), ts(1.25, .10, .145, .09, 3), ts(1.62, .10, .145, .085, -2), ts(1.676, .09, .13, .05, -2)], m["blade_t"], 6))
    b.tail_hub = th

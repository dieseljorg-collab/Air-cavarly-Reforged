"""Lockheed (General Dynamics) F-16C as the US Air Force flew it in Germany in the 1980s, from the multi-view with
sections in "Aviatsiya i Vremya" 3/99 (164 px/m). x metres aft of the radome's tip, y metres up from its axis (the
ground is at -1.62), s metres to starboard."""
import math
from functools import partial

from mathutils import Vector
from PIL import Image, ImageDraw, ImageFont

import jet_lib as L
import moving as M
from jet_lib import K, P, S, W, np
from office import lay, region_uv

GY = -1.62
J = L.Jet("F16", K.Frame(7.9, GY, 0.0))
D, F, tube, box, shell = J.D, J.F, J.tube, J.box, J.shell

# --- the blended upper body with the strakes: half sections (s, y) from the keel to the top ---------------------------
BODY = K.Profile([
    (.02, [(0, -.045), (.02, -.04), (.035, -.02), (.043, 0), (.045, .015), (.045, .025), (.042, .04), (.035, .055), (.025, .065), (.012, .072), (0, .075)]),
    (.50, [(0, -.105), (.08, -.095), (.15, -.05), (.20, .01), (.215, .06), (.215, .10), (.205, .15), (.165, .205), (.11, .235), (.05, .25), (0, .255)]),
    (1.0, [(0, -.148), (.13, -.13), (.25, -.055), (.34, .05), (.37, .13), (.37, .19), (.35, .27), (.28, .355), (.185, .405), (.09, .43), (0, .435)]),
    (1.63, [(0, -.142), (.17, -.12), (.33, -.03), (.45, .10), (.505, .20), (.505, .26), (.475, .38), (.38, .505), (.25, .585), (.12, .628), (0, .64)]),
    (2.28, [(0, -.11), (.21, -.088), (.41, 0), (.545, .12), (.592, .215), (.592, .27), (.565, .42), (.475, .59), (.34, .70), (.17, .758), (0, .775)]),
    (3.0, [(0, -.066), (.22, -.045), (.45, .05), (.61, .165), (.70, .235), (.70, .262), (.60, .45), (.50, .62), (.40, .75), (.20, .82), (0, .84)]),
    (3.87, [(0, -.022), (.24, -.005), (.50, .10), (.67, .20), (.775, .24), (.775, .26), (.64, .45), (.52, .66), (.40, .85), (.20, .95), (0, .98)]),
    (4.9, [(0, .03), (.34, .08), (.69, .18), (.88, .225), (1.0, .243), (1.0, .262), (.80, .40), (.64, .60), (.45, .87), (.21, 1.055), (0, 1.11)]),
    (5.5, [(0, .10), (.45, .13), (.78, .18), (1.0, .22), (1.16, .243), (1.16, .264), (.90, .39), (.70, .55), (.43, .85), (.20, 1.045), (0, 1.10)]),
    (6.35, [(0, .05), (.45, .09), (.76, .145), (1.05, .20), (1.345, .243), (1.345, .27), (.93, .395), (.70, .545), (.38, .84), (.14, 1.01), (0, 1.045)]),
    (7.9, [(0, .0), (.40, .03), (.76, .08), (1.05, .17), (1.36, .25), (1.36, .35), (1.03, .42), (.65, .59), (.37, .82), (.15, .97), (0, 1.0)]),
    (8.85, [(0, .0), (.38, .02), (.68, .06), (.98, .17), (1.32, .25), (1.32, .35), (.98, .43), (.60, .60), (.37, .83), (.15, .97), (0, 1.0)]),
    (10.3, [(0, .10), (.40, .13), (.69, .165), (.90, .185), (1.075, .20), (1.075, .36), (.82, .42), (.60, .59), (.42, .78), (.20, .95), (0, 1.0)]),
    (11.4, [(0, .10), (.40, .13), (.66, .16), (.90, .18), (1.07, .19), (1.07, .34), (.80, .39), (.62, .50), (.44, .73), (.20, .93), (0, .975)]),
    (12.62, [(0, .10), (.30, .12), (.60, .16), (.85, .18), (1.07, .19), (1.07, .32), (.80, .345), (.60, .39), (.40, .60), (.20, .76), (0, .80)])])
BODY_X = [.02, .12, .28, .50, .75, 1.0, 1.3, 1.63, 1.95, 2.28, 2.6, 3.0, 3.4, 3.87, 4.4, 4.9, 5.2, 5.5, 5.9, 6.35, 6.9, 7.4, 7.9, 8.85, 9.6, 10.3, 10.9, 11.4, 12.0, 12.62]
SPLIT = 6.35
# --- the intake trunk under it, which becomes the round tail with the engine --------------------------------------------
BELLY = K.Loft([
    (4.08, -.585, -.27, -.065, .655, 3.2, 2.4), (4.18, -.62, -.27, -.05, .68, 3.2, 2.4), (4.4, -.655, -.27, -.02, .705, 3.2, 2.4), (4.9, -.69, -.27, .04, .725, 3.2, 2.3), (5.5, -.685, -.15, .2, .735, 3, 2.6), (6.35, -.675, -.08, .3, .74, 3, 2.6), (7.9, -.635, 0, .4, .735, 3, 2.4),
    (8.9, -.605, .05, .6, .70, 2.6, 2.3), (10.0, -.57, .15, .85, .665, 2.2, 2.2), (11.4, -.50, .22, .982, .66, 2, 2), (12.6, -.40, .25, .93, .65, 2, 2), (13.1, -.32, .262, .845, .585, 2, 2), (13.22, -.30, .262, .825, .565, 2, 2)])
BELLY_X = [4.08, 4.12, 4.18, 4.28, 4.4, 4.6, 4.9, 5.5, 6.35, 7.1, 7.9, 8.9, 10.0, 10.7, 11.4, 12.0, 12.6, 13.1, 13.22]
# --- glass --------------------------------------------------------------------------------------------------------------
GL = [(2.30, .775, .775, .02), (2.38, .775, .85, .20), (2.52, .765, .95, .31), (2.75, .765, 1.10, .395), (3.0, .77, 1.235, .435), (3.3, .80, 1.355, .45), (3.6, .835, 1.42, .445), (3.95, .88, 1.45, .42), (4.3, .935, 1.435, .38), (4.62, .985, 1.39, .335), (5.0, 1.03, 1.32, .25), (5.45, 1.075, 1.225, .13), (5.85, 1.095, 1.125, .03)]
_g = [K.pchip([r[0] for r in GL], [r[k] for r in GL]) for k in (1, 2, 3)]
BOW = 4.62
WING = [(1.15, 6.40, 10.34, .305, .175), (1.38, 6.55, 10.35, .303, .165), (4.62, 9.13, 10.34, .275, .05)]
STAB = [(.95, 11.52, 14.05, .285, .11), (2.53, 12.905, 14.05, .015, .05), (2.83, 13.17, 13.80, -.04, .035)]
FIN = [(1.38, 10.84, 13.46, 0, .17), (3.41, 13.12, 14.40, 0, .07), (3.42, 13.13, 14.54, 0, .07), (3.58, 13.31, 14.56, 0, .055)]
ENG = .262


def can(x, q, lift=0.0):
    """A point of the glass at x: q 0 on the crown to 1 on the sill. The widest place is a little over the sill."""
    y0, y1, w = (f(x) for f in _g)
    a = q * math.pi * .60
    lo = math.cos(math.pi * .60)
    return x, y0 + (y1 - y0) * (math.cos(a) - lo) / (1 - lo) + lift * math.cos(a), (w + lift) * math.sin(min(a, math.pi / 2)) * (1 - .10 * max(a - math.pi / 2, 0) / .314)


def surf(secs, sg=1):
    """Height of a wing's skin at (x, s), above (sg 1) or below (-1)."""
    def f(x, s):
        k = next((i for i in range(len(secs) - 1) if secs[i][0] <= s <= secs[i + 1][0]), len(secs) - 2)
        a, c = secs[k], secs[k + 1]
        t = (s - a[0]) / (c[0] - a[0])
        le, te, y, th = (a[i] + (c[i] - a[i]) * t for i in range(1, 5))
        u = min(max((x - le) / (te - le), 0), 1)
        return y + sg * 5 * th * (.2969 * math.sqrt(u) - .1260 * u - .3516 * u * u + .2843 * u ** 3 - .1036 * u ** 4)
    return f


def fin_half(x, y):
    return surf([(a, b, c, 0, t) for a, b, c, _, t in FIN])(x, y)


def hull(b):
    m = b.m
    o = K.skin("F16_Hull", F, BODY, L.K_dense(BODY_X, .30), 60, m["skin"])
    K.boolean(o, K.prism_top("cut", F, [(2.58, -.20), (2.58, .20), (2.9, .355), (3.0, .378), (3.8, .378), (4.45, .34), (4.45, -.34), (3.8, -.378), (3.0, -.378), (2.9, -.355)], .10, 1.6, m["pit"]))
    # below the sills the office is as wide as its consoles
    K.boolean(o, K.prism_top("cutlow", F, [(2.99, -.426), (2.99, .426), (4.14, .426), (4.14, -.426)], .10, .625, m["pit"]))
    b.add("body", o)
    b.add("body", K.skin("F16_Belly", F, BELLY, L.K_dense(BELLY_X, .30), 28, m["skin"], closed=False))
    # pitot and the two probes by the nose
    b.add("body", tube("pitot", [(.05, .015, 0), (-.18, .012, 0), (-.55, .0, 0)], .02, m["steel"], 8, [.034, .020, .010]))
    for sd in (1, -1):
        b.add("body", tube("aoa", [(1.47, .20, sd * .49), (1.47, .19, sd * .60)], .014, m["steel_d"], 6), J.lathe("blister", [(0, -.24), (.035, -.18), (.055, -.05), (.055, .05), (.03, .18), (0, .24)], (1.98, .38, sd * .505), m["grey"], 10))
        # the shelf beside the engine with its split air brake
        b.add("body", shell("shelf", [(12.55, sd * .50, sd * 1.07, .19, .325), (12.94, sd * .61, sd * 1.07, .194, .316)], m["grey"], .03))
        for half, lo, hi in (("up", .258, 1), ("low", .254, 0)):
            rows = [(12.95, .61, .194, .316), (13.3, .68, .205, .305), (13.63, .72, .225, .285)]
            b.add("brake_%s_%s" % (half, "R" if sd > 0 else "L"), shell("brake", [(x, sd * s0, sd * 1.07, *((lo, y1) if hi else (y0, lo))) for x, s0, y0, y1 in rows], m["grey"], .02))
        # ventral fins
        v = [(9.98, -.36, .40), (11.38, -.34, .40), (11.38, -.87, .565), (10.38, -1.09, .63)]
        t = Vector((sd * .012, 0, .003))
        q = [D(x, y, sd * s) for x, y, s in v]
        e = S.mesh_object("ventral", [p + t for p in q] + [p - t for p in q], [(0, 1, 2, 3), (7, 6, 5, 4)] + [(i, i + 4, (i + 1) % 4 + 4, (i + 1) % 4) for i in range(4)], m["grey"], False)
        S.fix_normals(e)
        b.add("body", e)
    # the spine that runs up into the fin, and the housing under the rudder
    b.add("body", shell("dorsal", [(8.8, -.02, .02, .94, 1.005), (9.5, -.075, .075, .92, 1.15), (10.2, -.10, .10, .9, 1.295), (10.92, -.125, .125, .86, 1.455), (11.4, -.13, .13, .85, 1.46), (12.7, -.13, .13, .80, 1.46), (13.25, -.12, .12, .90, 1.46), (13.55, -.10, .10, .955, 1.42)], m["grey"], .05))
    b.add("body", J.blade("ant1", 0, (9.33, 9.42, 1.30), (9.18, 9.40, 1.06), .018, m["greyl"]), J.blade("ant2", 0, (6.71, 6.77, 1.11), (6.66, 6.78, 1.03), .018, m["greyl"]), J.blade("ant3", 0, (1.71, 1.77, -.24), (1.69, 1.79, -.13), .02, m["greyl"]))
    b.add("body", box("finlamp", (13.56, 1.33, 0), (.05, .12, .07), m["red_lamp"], .01))
    # the Vulcan's port in the left strake: a trough with the barrels at its end
    g = (4.42, .425, -.775)
    b.add("body", shell("gunblister", [(4.40, -.80, -.72, .40, .45), (4.62, -.84, -.62, .36, .53), (5.1, -.86, -.55, .36, .60), (5.6, -.80, -.55, .40, .56)], m["steel_d"], .05))
    b.add("body", J.lathe("gunport", [(.045, -.02), (.055, .0), (.055, .25), (0, .25)], (4.44, .43, -.775), m["black"], 12, F.dir(1, 0)))
    for i in range(6):
        a = i * math.pi / 3
        b.add("body", J.lathe("barrel", [(.010, 0), (.014, 0), (.014, .2)], (4.47, .43 + .028 * math.sin(a), -.775 + .028 * math.cos(a)), m["gunmetal"], 6))
    b.muzzle = D(*g)
    for sd in (1, -1):
        b.add("body", J.lathe("nav", [(0, -.10), (.03, -.05), (.036, 0), (.03, .08), (0, .14)], (4.62, -.27, sd * .72), m["green_lamp" if sd > 0 else "red_lamp"], 8))


def intake(b):
    """The open mouth: a rounded lip, the plate that keeps the slow air of the belly out, and the duct with the fan's face."""
    m = b.m
    n = 18
    def ring(x, inset, dx=0.0):
        sd = K.Loft([(0, *BELLY.st[0][1:]), (1, *BELLY.st[0][1:])], inset).side(.5, n)
        return [(x + dx, y, s) for y, s in sd] + [(x + dx, y, -s) for y, s in reversed(sd[1:-1])]
    rs = [ring(4.08, 0), ring(4.045, .012), ring(4.05, .030), ring(4.12, .045), ring(4.6, .06), ring(5.5, .07)]
    for lo, hi, mt in ((0, 3, "grey"), (3, len(rs) - 1, "ductw")):
        v = [D(*p) for r in rs[lo:hi + 1] for p in r]
        k = len(rs[0])
        f = [(q * k + i, q * k + (i + 1) % k, (q + 1) * k + (i + 1) % k, (q + 1) * k + i) for q in range(hi - lo) for i in range(k)]
        o = S.mesh_object("duct", v, f, m[mt], True)
        # the inside must look inwards
        c = Vector(D(4.5, -.3, 0))
        p = max(o.data.polygons, key=lambda q: abs(q.center.x))
        if (p.normal.x * (p.center.x - c.x) > 0) == (mt == "ductw"):
            o.data.flip_normals()
        b.add("body", o)
    end = [D(p[0], p[1], p[2]) for p in ring(5.48, .06)]
    for f in (False, True):
        b.add("body", S.mesh_object("dark", end, [tuple(range(len(end)))[::-1 if f else 1]], m["black"], False))
    b.add("body", J.lathe("fan", [(.0, -.20), (.09, -.08), (.12, .0), (.255, .03)], (5.40, -.31, 0), m["blade"], 18))
    b.add("body", box("splitter", (4.33, -.335, 0), (.42, .53, .035), m["ductw"], .015))
    # the plate over the mouth and the post that holds the trunk to the nose
    b.add("body", shell("plate", [(3.87, -.50, .50, -.082, -.066), (4.05, -.60, .60, -.085, -.05), (4.3, -.62, .62, -.07, -.03)], m["grey"], .02), shell("diverter", [(4.15, -.03, .03, -.06, .04), (4.6, -.22, .22, -.04, .10), (5.4, -.45, .45, .0, .2)], m["greyd"], .03))


def nozzle(b):
    m = b.m
    c = (13.1, ENG, 0)
    G = lambda n, pr, mt, seg=28: J.lathe(n, pr, c, m[mt], seg)             # noqa: E731
    b.add("body", G("nring", [(.566, .10), (.575, .12), (.572, .32), (.552, .34)], "steel_d"))
    N = 14
    for i in range(N):                              # the petals
        a0, a1 = 2 * math.pi * (i + .04) / N, 2 * math.pi * (i + .96) / N
        am = (a0 + a1) / 2
        def pt(x, r, a):
            return D(13.1 + x, ENG + r * math.sin(a), r * math.cos(a))
        rows = [(.32, .555), (.60, .535), (.85, .488), (1.05, .425)]
        v, f = [], []
        for x, r in rows:
            v += [pt(x, r - .010, a0), pt(x, r, a0 + .06), pt(x, r + .004, am), pt(x, r, a1 - .06), pt(x, r - .010, a1)]
        for k in range(3):
            f += [(k * 5 + j, k * 5 + j + 1, k * 5 + j + 6, k * 5 + j + 5) for j in range(4)]
        o = S.mesh_object("petal", v, f, m["exhaust"], True)
        if o.data.polygons[1].normal.dot(pt(.4, 1, am) - pt(.4, 0, am)) < 0:
            o.data.flip_normals()
        b.add("body", o)
    b.add("body", G("under", [(.54, .30), (.52, .60), (.47, .85), (.415, 1.045), (.40, 1.045), (.41, .95), (.36, .55), (.40, .1), (.42, -.6)], "soot"), G("inner", [(.40, 1.046), (.39, .95), (.33, .55), (.38, .1)], "steel_d"),
          G("flameh", [(.34, -.58), (.30, -.55), (.26, -.58), (.20, -.55), (.0, -.58)], "steel_d", 20), G("plug", [(.42, -.6), (0, -.6)], "black", 20), G("cone", [(.16, -.58), (.10, -.35), (0, -.25)], "soot", 14))


def canopy(b):
    m = b.m
    PO = L.polish
    cx = L.K_dense([2.30, 2.34, 2.38, 2.45, 2.52, 2.63, 2.75, 3.0, 3.3, 3.6, 3.95, 4.3, BOW], .14)
    ax = [BOW + .03, 4.78, 4.95, 5.12, 5.28, 5.42]                # the fixed glass behind the bow, and the fairing it runs out in
    fx = [5.42, 5.56, 5.70, 5.85]
    qs = [i / 20 for i in range(21)]
    three = L.frame_mats(m, m["grey"])
    for sd in (0, 1):
        fix = K.mirrored if sd else (lambda o: o)
        b.add("canopy", fix(J.grid("bubble", [[can(x, q) for q in qs] for x in cx], m["glass"])))
        b.add("body", fix(J.grid("aftglass", [[can(x, q) for q in qs] for x in ax], m["glass"])))
        b.add("body", fix(J.grid("aft", [[can(x, q, .002) for q in qs] for x in fx], m["grey"])), fix(J.grid("aftin", [[can(x, q, -.010) for q in qs] for x in fx], m["coam"], True)))

    def bow(x, w, d, on, mats, lift):
        half = PO.smooth([D(*can(x, k / 40, lift)) for k in range(41)], 26)
        pts = [Vector((-p.x, p.y, p.z)) for p in reversed(half[1:])] + half
        outs = []
        for i in range(len(pts)):
            t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            outs.append(Vector((-t.z, 0, t.x)))
        b.add(on, PO.strip("frame", pts, outs, w, d, mats))
        if on == "canopy":
            b.add(on, PO.screws("screw", pts, outs, .062, d * .70 + .0008, m["gunblack"]))
    bow(BOW - .016, .046, .026, "canopy", three, .002)
    bow(BOW + .030, .034, .030, "body", [m["coam"]] * 3, -.008)
    bow(5.42, .030, .012, "body", three, .002)
    # the sill: one rail from the port bow round the nose to the starboard one
    star = [D(*can(x, 1, .010)) for x in cx]
    x, y, w = can(cx[0], 1, .010)
    nose = [D(x - .012 * (1 - (k / 4) ** 2), y, w * k / 4) for k in range(4)]
    half = PO.smooth(nose + star, 44)
    pts = [Vector((-p.x, p.y, p.z)) for p in reversed(half[1:])] + half
    outs = []
    for i in range(len(pts)):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        outs.append((Vector((-t.y, t.x, 0)).normalized() * -1 + Vector((0, 0, .45))).normalized())
    if outs[-1].x < 0:
        outs = [Vector((-o.x, -o.y, o.z)) for o in outs]
    b.add("canopy", PO.strip("frame", pts, outs, .034, .022, three, .45))
    for sg in (1, -1):
        p = PO.smooth([D(a_, b_, c * sg) for a_, b_, c in (can(x, 1, .010) for x in ax + fx[1:])], 18)
        b.add("body", PO.strip("frame", p, [Vector((sg, 0, .45)).normalized()] * 19, .034, .022, [m["grey"], m["grey"], m["frame"]], .45))
    # dull black under the glass, from the nose to the cockpit's edge
    prof = lambda x: BODY.side(x, 60)                         # noqa: E731
    rows = []
    for x in [2.32 + .30 * i / 6 for i in range(7)]:
        w = _g[2](x) - .010
        sd = prof(x)[30:]
        rows.append([(x, float(np.interp(-abs(k) * w, [-p[1] for p in sd], [p[0] for p in sd])) + .005, k * w) for k in (i / 7 - 1 for i in range(15))])
    rows.append([(x, y - .04, z) for x, y, z in rows[-1]])
    b.add("body", J.grid("apron", rows, m["coam"]))
    rows = []                                                 # and under the glass behind the seat
    for x in [4.50 + .96 * i / 8 for i in range(9)]:
        w, sd = _g[2](x) - .008, prof(x)[30:]
        rows.append([(x, float(np.interp(-abs(k) * w, [-p[1] for p in sd], [p[0] for p in sd])) + .006, k * w) for k in (i / 7 - 1 for i in range(15))])
    b.add("body", J.grid("aftdeck", rows, m["coam"]))
    wall = [can(5.43, q, -.004) for q in qs]                  # the bulkhead where the glass ends
    sd = prof(5.43)[30:]
    foot = [(x, min(y, float(np.interp(-c, [-p[1] for p in sd], [p[0] for p in sd]))) - .01, c) for x, y, c in wall]
    for sg in (1, -1):
        for f in (False, True):
            b.add("body", J.grid("aftwall", [[(x, y, c * sg) for x, y, c in r] for r in (wall, foot)], m["coam"], f))
    cut = lambda x: float(np.interp(x, [2.58, 2.9, 3.0, 3.8, 4.45], [.20, .355, .378, .378, .34]))        # noqa: E731
    top_at = lambda x, s_: float(np.interp(-s_, [-p[1] for p in prof(x)[30:]], [p[0] for p in prof(x)[30:]]))            # noqa: E731
    for sg in (1, -1):                                        # and the ledge between the glass and the cockpit's walls
        rows = []
        for x in [2.56 + 1.99 * i / 20 for i in range(21)]:
            i0, i1 = cut(x) - .006, _g[2](x) - .002
            rows.append([(x, top_at(x, i0) - .035, sg * i0)] + [(x, top_at(x, k) + .006, sg * k) for k in (i0, (i0 + i1) / 2, max(i1, i0 + .01))])
        b.add("body", J.grid("ledge", rows, m["coam"], sg < 0))
    b.add("body", box("deck", (4.80, 1.00, 0), (.40, .10, .44), m["coam"], .02))


# --- the office: the front panel is a leaning plane, (u right, v up) from its middle ---------------------------------------
PANEL, LEAN = (3.0, .62), math.radians(14)
PW, PV = .32, (-.20, .235)                  # half its width, its lower and upper edge
EYE = (3.60, 1.14)
HUD = ((3.05, 1.195), (2.90, .945), .115)   # the glass: its upper and lower edge, half its width


def on_panel(u, v, out=0.0):
    c, n = math.cos(LEAN), math.sin(LEAN)
    return PANEL[0] - v * n + out * c, PANEL[1] + v * c + out * n, u


def plate(b, name, corners, mat):
    """Four drawing points, seen counter-clockwise from the pilot's side, the first at the lower left."""
    o = S.mesh_object(name, [D(*c) for c in corners], [(0, 1, 2, 3)], b.m[mat], False)
    b.add("pit", o)
    return o


def pit(b):
    m = b.m
    A = lambda *o: b.add("pit", *o)                    # noqa: E731
    tilt = -math.degrees(LEAN)
    P_ = lambda n, u, v, w, h, d, mat, out=0.0, r=.003: box(n, on_panel(u, v, out + d / 2), (d, h, w), m[mat], r, tilt)       # noqa: E731
    # the glare shield, the back of the panel and the head-up display on it
    A(shell("hood", [(2.56, -.15, .15, .80, .845), (2.72, -.25, .25, .80, .865), (2.90, -.325, .325, .81, .878), (2.985, -.335, .335, .835, .872)], m["coam"], .025))
    A(P_("panelback", 0, (PV[0] + PV[1]) / 2, 2 * PW, PV[1] - PV[0], .04, "pgrey", -.043))
    A(shell("hudpod", [(2.66, -.055, .055, .85, .89), (2.78, -.085, .085, .85, .935), (3.0, -.085, .085, .85, .925), (3.03, -.08, .08, .86, .915)], m["black"], .02), J.lathe("hudlens", [(0, .003), (.052, .003), (.058, 0), (.058, -.02)], (2.90, .938, 0), m["steel_d"], 20, F.dir(0, 1)))
    (xt, yt), (xb, yb), hw = HUD
    n = 7                                              # rounded upper corners
    top = [(hw - .035 + .035 * math.sin(i / (n - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(i / (n - 1) * math.pi / 2))) for i in range(n)]
    rim = [(-hw, 0), (hw, 0)] + top[::-1] + [(-u, t) for u, t in top]
    at = lambda u, t: (xb + (xt - xb) * t, yb + (yt - yb) * t, u)      # noqa: E731
    foot = lambda sd: [(xb + .02, yb - .055, sd * .070), at(sd * (hw + .002), .06), at(sd * (hw + .002), .45)]      # noqa: E731
    # the frame that carries the glass: one tube, up one side, round the corners and down the other
    A(tube("hudframe", foot(1) + [at(u, t) for u, t in top[::-1]] + [at(-u, t) for u, t in top] + foot(-1)[::-1], .0042, m["black"], 8))
    g = S.mesh_object("hudglass", [D(xb + (xt - xb) * t, yb + (yt - yb) * t, u) for u, t in rim], [tuple(range(len(rim)))], m["hudglass"], False)
    uv = g.data.uv_layers.new(name="UVMap")
    for lp in g.data.loops:
        u, t = rim[lp.vertex_index]
        uv.data[lp.index].uv = (.5 + u / (2 * hw), t)
    b.add("hud", g)
    # what stands out of the panel: the screens' frames, the keypad under the display, the gear handle
    for sd in (1, -1):
        for (u, v, w, h) in ((0, .062, .136, .012), (0, -.062, .136, .012), (.062, 0, .012, .112), (-.062, 0, .012, .112)):
            A(P_("mfd", sd * .170 + u, .025 + v, w, h, .012, "black"))
        for i in range(5):
            q = (i - 2) * .021
            for u, v in ((q, .062), (q, -.062), (.062, q), (-.062, q)):
                A(P_("key", sd * .170 + u, .025 + v, .010, .010, .016, "pgrey", 0, .001))
    A(P_("icp", 0, .176, .136, .082, .030, "pdark"))
    for i in range(4):
        for j in range(3):
            A(P_("ikey", -.039 + i * .022, .155 + j * .021, .017, .016, .035, "coam", 0, .002))
    A(P_("iknob", .050, .176, .018, .060, .036, "black"))
    A(tube("gearh", [on_panel(-.287, .02, 0), on_panel(-.287, .02, .045)], .006, m["steel"], 8), J.lathe("gearw", [(0, -.008), (.017, -.008), (.017, .008), (0, .008)], on_panel(-.287, .02, .052), m["red_lamp"], 14, F.dir(0, 0, 1)))
    A(J.lathe("ejhandle", [(.030, -.006), (.036, 0), (.030, .006), (.026, 0), (.030, -.006)], (3.40, .52, 0), m["yellow"] if "yellow" in m else m["red_lamp"], 14, F.dir(0, 0, 1)))
    # consoles with the throttle on the left, the stick on the right
    for s in (-1, 1):
        A(shell("console", [(3.06, s * .185, s * .335, .18, .60), (3.5, s * .185, s * .335, .18, .64), (4.13, s * .185, s * .335, .18, .66)], m["pdark"], .008))
        A(shell("shelf", [(3.05, s * .33, s * .424, .18, .55), (4.13, s * .33, s * .424, .18, .58)], m["pdark"], .004), box("wing", on_panel(s * .345, .0, -.02), (.02, .46, .06), m["pgrey"], .003, -math.degrees(LEAN)))
        A(tube("sill", [(2.92, .806, s * .360), (3.5, .832, s * .366), (4.2, .915, s * .350)], .022, m["coam"], 8))
    A(shell("armrest", [(3.52, .20, .32, .64, .70), (3.62, .195, .325, .64, .725), (3.90, .20, .32, .645, .735)], m["coam"], .02))
    A(J.lathe("stickb", [(.045, 0), (.038, .02), (.020, .035), (.016, .06)], (3.42, .636, .262), m["black"], 14, F.dir(0, 1)))
    A(tube("stick", [(3.42, .68, .262), (3.41, .73, .260), (3.395, .79, .255), (3.385, .825, .252)], .02, m["coam"], 10, [.016, .021, .019, .021]), box("trim", (3.392, .842, .252), (.012, .012, .012), m["steel"], .002), tube("trigger", [(3.375, .775, .255), (3.366, .755, .256)], .006, m["steel_d"], 6))
    A(shell("quadrant", [(3.22, -.31, -.215, .60, .645), (3.55, -.31, -.215, .62, .668)], m["black"], .012))
    A(tube("throttle", [(3.33, .65, -.262), (3.33, .725, -.262)], .014, m["steel_d"], 8), tube("grip", [(3.325, .735, -.300), (3.325, .745, -.225)], .024, m["coam"], 10))
    # the floor between the consoles, the pedals
    A(box("floor", (3.35, .17, 0), (1.5, .02, .40), m["pdark"]))
    for s in (-1, 1):
        A(box("pedal", (2.98, .32, s * .10), (.02, .12, .085), m["steel_d"], .004, 20))
    J.pilot(b, EYE)


GREEN, WHITE_, DIM = (120, 230, 130), (214, 216, 208), (150, 152, 146)


def _font(px):
    return ImageFont.truetype(L.FONT, px)


def art(a, b):
    """The front panel's and the consoles' faces, painted: what moves on them is laid over by the game (data/cockpits/f16.json)."""
    k = 1600.0
    img = Image.new("RGB", (int(2 * PW * k), int((PV[1] - PV[0]) * k)), (58, 61, 63))
    d = ImageDraw.Draw(img)
    X = lambda u: (u + PW) * k                          # noqa: E731
    Y = lambda v: (PV[1] - v) * k                       # noqa: E731

    def bx(u, v, w, h, fill, line=(26, 27, 28)):
        d.rectangle((X(u - w / 2), Y(v + h / 2), X(u + w / 2), Y(v - h / 2)), fill=fill, outline=line)

    def tx(u, v, t, px=9, col=WHITE_):
        d.text((X(u), Y(v)), t, font=_font(int(px * k / 1100)), fill=col, anchor="mm")

    def dial(u, v, rad, n=12, big=(), sweep=(0, 360), name=""):
        for q, c in ((rad * 1.12, (26, 27, 28)), (rad, (9, 10, 10))):
            d.ellipse((X(u - q), Y(v + q), X(u + q), Y(v - q)), fill=c)
        for i in range(n + (0 if sweep[1] == 360 else 1)):
            an = math.radians(sweep[0] + sweep[1] * i / n)
            f = rad * (.80 if i % 2 == 0 else .88)
            d.line((X(u + f * math.sin(an)), Y(v + f * math.cos(an)), X(u + rad * .97 * math.sin(an)), Y(v + rad * .97 * math.cos(an))), fill=WHITE_, width=1)
        for i, t in enumerate(big):
            an = math.radians(sweep[0] + sweep[1] * i / (len(big) if sweep[1] == 360 else len(big) - 1))
            tx(u + rad * .60 * math.sin(an), v + rad * .60 * math.cos(an), t, max(7, int(rad * 1100 * .30)))
        if name:
            tx(u, v - rad * .32, name, max(6, int(rad * 1100 * .2)), DIM)
    for sd in (1, -1):
        bx(sd * .170, .025, .145, .145, (20, 21, 22)); bx(sd * .170, .025, .108, .108, (4, 8, 7))
    bx(0, -.03, .176, .33, (50, 53, 55))
    dial(-.046, .098, .036, 16, "0 1 2 3 4 5 6 7".split(), name="KNOTS")
    dial(.046, .098, .036, 10, "0 1 2 3 4 5 6 7 8 9".split(), name="ALT")
    dial(0, .012, .042, 12)
    dial(0, -.088, .045, 36, "N 3 6 E 12 15 S 21 24 W 30 33".split())
    for u, t in ((-.064, "AOA"), (.064, "VVI")):
        bx(u, .010, .022, .070, (9, 10, 10)); tx(u, -.034, t, 8, DIM)
    bx(.064, -.088, .03, .06, (40, 42, 44)); bx(-.064, -.088, .03, .06, (40, 42, 44))
    # the threat scope and its lamps, the data display
    dial(-.135, .168, .036, 12, name=""); bx(-.215, .168, .05, .075, (34, 36, 37))
    for i in range(3):
        bx(-.215, .192 - i * .024, .040, .018, (14, 15, 15)); tx(-.215, .192 - i * .024, ("HANDOFF", "LAUNCH", "MODE")[i], 7, (196, 170, 70))
    bx(.175, .166, .180, .070, (16, 17, 18)); bx(.175, .166, .160, .054, (5, 14, 8))
    for i, t in enumerate(("UHF 251.00   STPT 1", "VHF 124.00   09:14", "M1 3 C 6400  T 31X")):
        tx(.175, .183 - i * .017, t, 11, GREEN)
    # engine instruments down the right, landing gear and stores on the left
    for i, t in enumerate(("OIL", "NOZ", "RPM", "FTIT")):
        dial(.284, .104 - i * .047, .0205, 10, "0 50 100".split(), (0, 300), t)
    dial(.284, -.085, .0225, 10, "E 1/2 F".split(), (225, 270), "FUEL")
    bx(-.284, .015, .060, .165, (44, 46, 48)); tx(-.284, .088, "GEAR", 9)
    for u, v in ((-.284, .068), (-.297, .050), (-.271, .050)):
        d.ellipse((X(u - .006), Y(v + .006), X(u + .006), Y(v - .006)), fill=(46, 120, 58))
    tx(-.284, -.052, "STORES", 8); bx(-.284, -.105, .058, .075, (24, 25, 26))
    for i in range(3):
        for j in range(2):
            q = (-.297 + j * .026, -.083 - i * .022)
            d.ellipse((X(q[0] - .006), Y(q[1] + .006), X(q[0] + .006), Y(q[1] - .006)), fill=(8, 8, 8), outline=DIM)
    for i in range(12):                                          # screws
        d.ellipse((X(-.30 + i * .0545) - 2, Y(-.185) - 2, X(-.30 + i * .0545) + 2, Y(-.185) + 2), fill=(30, 31, 32))
    tx(-.170, -.075, "MASTER ARM", 8); bx(-.170, -.100, .05, .03, (24, 25, 26)); tx(.170, -.075, "AIR COND", 8); bx(.170, -.105, .09, .04, (24, 25, 26))
    lay(a, "panel", img)
    e = .0015
    o = plate(b, "panel", [on_panel(-PW, PV[0], e), on_panel(PW, PV[0], e), on_panel(PW, PV[1], e), on_panel(-PW, PV[1], e)], "skin")
    region_uv(a, o, "panel")
    # the consoles: rows of small panels, each with its name, knobs and switches
    names = {"conl": ("FLT CONTROL", "MANUAL TRIM", "FUEL", "AUX COMM", "EXT LIGHTING", "EPU", "ELEC", "AVTR", "ECM"), "conr": ("SENSOR POWER", "HUD", "INTR LIGHTS", "AIR COND", "AVIONICS", "OXYGEN", "ZEROIZE", "KY-58", "ANTI ICE")}
    for key, sd in (("conl", -1), ("conr", 1)):
        x0, y0, w, h = 0, 0, 180, 1320
        img = Image.new("RGB", (w, h), (40, 42, 44))
        d = ImageDraw.Draw(img)
        rows = 9
        for i, t in enumerate(names[key]):
            y1 = y0 + h * i / rows
            d.rectangle((x0 + 4, y1 + 3, x0 + w - 5, y1 + h / rows - 3), fill=(54, 57, 59), outline=(22, 23, 24))
            d.text((x0 + w / 2, y1 + 11), t, font=_font(11), fill=WHITE_, anchor="mm")
            for j in range(2 + i % 3):
                cx, cy = x0 + w * (j + .5) / (2 + i % 3), y1 + h / rows * .60
                if (i + j) % 2:
                    d.ellipse((cx - 12, cy - 12, cx + 12, cy + 12), fill=(14, 15, 15), outline=DIM); d.line((cx, cy, cx + 6, cy - 9), fill=WHITE_, width=2)
                else:
                    d.rectangle((cx - 5, cy - 14, cx + 5, cy + 14), fill=(16, 17, 17)); d.rectangle((cx - 3, cy - 12, cx + 3, cy), fill=(176, 178, 172))
                    d.text((cx, cy + 20), "OFF", font=_font(8), fill=DIM, anchor="mm")
        lay(a, key, img)
        zs = [(3.08, .6018), (3.5, .6418), (4.12, .6595)]
        i0, i1 = (.195, .325) if sd > 0 else (-.325, -.195)
        for (xa, ya), (xb, yb) in zip(zs, zs[1:]):
            o = plate(b, "conart", [(xb, yb + .001, i0), (xb, yb + .001, i1), (xa, ya + .001, i1), (xa, ya + .001, i0)], "skin")
            v0, v1 = (xa - 3.08) / 1.04, (xb - 3.08) / 1.04
            region_uv(a, o, key, v0, v1)


carve = partial(M.carve, J)
hinged = partial(M.hinged, J)
FLAP = ((1.38, 9.63), (3.65, 9.86))              # the flaperon's hinge (s, x)
RUD = ((1.46, 12.70), (3.41, 13.99))             # the rudder's (y, x)


def surfaces(b):
    m = b.m
    (s0, x0), (s1, x1) = FLAP
    fy = .29
    for sd in (0, 1):
        nm, sg = ("L", -1) if sd else ("R", 1)
        fix = K.mirrored if sd else (lambda o: o)
        w = J.wing("F16_WingWhole", WING, m["skin"], 14)
        aft = (x1 - x0, 0, s1 - s0)                                # along the hinge
        back, ahead = (aft[2], 0, -aft[0]), (-aft[2], 0, aft[0])
        b.add("flap_" + nm, fix(carve(w, [((x0 + .004, fy, s0), back), ((9.8, fy, s0 + .006), (0, 0, 1)), ((9.8, fy, s1 - .006), (0, 0, -1))], "F16_WingFlap")))
        b.add("body", fix(carve(w, [((x0, fy, s0), ahead), ((9.8, fy, s1), (0, 0, -1))], "F16_WingIn")), fix(carve(w, [((9.8, fy, s1), (0, 0, 1))], "F16_WingOut")), fix(carve(w, [((9.8, fy, s0), (0, 0, -1)), ((x0, fy, s0), back)], "F16_WingRoot")))
        S.delete([w])
        b.add("stab_" + nm, J.wing("F16_Stab", STAB, m["skin"], 10, sg), tube("staract", [(12.95, .26, sg * .98), (12.95, .26, sg * 1.10)], .10, m["greyd"], 12))
        for s in (2.35, 3.25, 3.9):                   # static wicks
            b.add("body" if s > s1 else "flap_" + nm, tube("wick", [(10.33, .29, sg * s), (10.50, .29, sg * s)], .005, m["black"], 5))
        b.add("body", J.lathe("wtnav", [(0, 0), (.012, .02), (.02, .06), (0, .16)], (9.06, .278, sg * 4.62), m["green_lamp" if sg > 0 else "red_lamp"], 8))
    (y0, rx0), (y1, rx1) = RUD
    f = J.fin("F16_FinWhole", FIN, m["skin"], 12)
    back, ahead = (y1 - y0, -(rx1 - rx0), 0), (-(y1 - y0), rx1 - rx0, 0)
    b.add("rudder", carve(f, [((rx0 + .004, y0, 0), back), ((13, y1 - .006, 0), (0, -1, 0)), ((13, y0 + .02, 0), (0, 1, 0))], "F16_FinRudder"))
    b.add("body", carve(f, [((rx0, y0, 0), ahead), ((13, y1, 0), (0, -1, 0))], "F16_FinFore"), carve(f, [((13, y1, 0), (0, 1, 0))], "F16_FinTop"), carve(f, [((13, y0 + .015, 0), (0, -1, 0)), ((rx0, y0, 0), back)], "F16_FinRoot"))
    S.delete([f])
    b.add("body", box("rwr", (14.56, 3.49, 0), (.09, .14, .075), m["greyd"], .02), box("rwrf", (13.86, 3.60, 0), (.16, .07, .07), m["greyd"], .02))


def moving(b):
    """The clips as on the A-10: Aileron, Elevator and Rudder stand in the middle at rest (1 stick left, forward, left
    pedal; 61 right, back, right). Flaps_Down and SpeedBrake go from shut to open."""
    for sg, nm in ((1, "R"), (-1, "L")):
        (s0, x0), (s1, x1) = FLAP
        ends = [(x0, .29, sg * s0), (x1, .285, sg * s1)][::sg]
        mid = hinged(b, "F16_Flap_" + nm, None, *ends, "Flaps_Down", [(1, 0), (61, 20)], b.root)
        hinged(b, "F16_Aileron_" + nm, "flap_" + nm, *ends, "Aileron", [(1, 18 * sg), (31, 0), (61, -18 * sg)], mid)
        hinged(b, "F16_Elevator_" + nm, "stab_" + nm, *[(12.95, .27, sg * 1.0), (12.95, .20, sg * 1.6)][::sg], "Elevator", [(1, 10), (31, 0), (61, -20)], b.root)
        for half, d in (("up", -50), ("low", 50)):
            hinged(b, "F16_Brake_%s_%s" % (half, nm), "brake_%s_%s" % (half, nm), *[(12.95, .31 if half == "up" else .20, sg * .62), (12.95, .31 if half == "up" else .20, sg * 1.07)][::sg], "SpeedBrake", [(1, 0), (61, d)], b.root)
    y = can(BOW, 1)[1]
    hinged(b, "F16_Canopy", "canopy", (BOW + .10, y + .02, -.3), (BOW + .10, y + .02, .3), "Canopy_Open", [(1, 0), (61, 30)], b.root)
    (y0, x0), (y1, x1) = RUD
    hinged(b, "F16_Rudder", "rudder", (x0, y0, 0), (x1, y1, 0), "Rudder", [(1, -25), (31, 0), (61, 25)], b.root)


def weapons(b):
    m = b.m
    W.D = D
    b.loads = []
    lo = surf(WING, -1)
    n = 0
    for sd in (-1, 1):
        # wing tips: launch rail and Sidewinder
        b.add("body", box("rail", (9.30, .275, sd * 4.68), (2.75, .10, .10), m["greyl"], .02))
        J.store(b, "Missile_%d" % (1 if sd < 0 else 2), W.sidewinder(b, 9.15, .275, sd * 4.83), (9.15, .275, sd * 4.83))
        # outboard pylon with a rail
        s = 3.98
        b.add("body", J.blade("pyl", sd * s, (8.95, 10.05, lo(9.5, s) + .01), (8.7, 9.95, .10), .06, m["greyl"]), box("rail2", (9.25, .055, sd * s), (2.3, .09, .08), m["greyl"], .02))
        J.store(b, "Missile_%d" % (3 if sd < 0 else 4), W.sidewinder(b, 9.05, -.06, sd * s), (9.05, -.06, sd * s))
        # three bombs on a rack
        s = 3.02
        b.add("body", J.blade("pyl", sd * s, (8.25, 9.95, lo(9.0, s) + .01), (7.95, 9.75, -.02), .09, m["greyl"]), shell("rack", [(7.85, sd * s - .05, sd * s + .05, -.16, -.04), (8.1, sd * s - .10, sd * s + .10, -.20, -.02), (9.7, sd * s - .10, sd * s + .10, -.20, -.02), (9.95, sd * s - .05, sd * s + .05, -.16, -.04)], m["greyd"], .04))
        for q in (1, -1, 0):
            n += 1
            at = (8.92, -.36 if q == 0 else -.12, sd * (s + q * .27))
            e = "Bomb_%d" % n
            for dx in (-.25, .25):
                b.add("body", box("sway", (at[0] + dx, (-.20 if q == 0 else -.12), sd * (s + q * .12)), (.05, .06, .05), m["steel_d"]))
            J.store(b, e, W.mk82(b, *at), at)
            b.loads.append((e, D(*at)))
        # the 370 gallon tank
        s = 1.80
        b.add("body", J.blade("pyl", sd * s, (7.35, 9.6, lo(8.4, s) + .01), (7.0, 9.2, -.06), .10, m["greyl"]))
        b.add("body", J.lathe("tank", [(0, 0), (.08, .10), (.17, .42), (.255, .95), (.305, 1.5), (.33, 2.1), (.33, 3.2), (.30, 3.9), (.22, 4.55), (.11, 5.05), (0, 5.25)], (6.05, -.36, sd * s), m["greyl"], 22))
        for q in (0, 1):
            b.add("body", box("tf", (10.75, -.36, sd * s), (.42, .012, .62), m["greyl"], .004) if q == 0 else box("tf2", (10.75, -.36, sd * s), (.42, .5, .012), m["greyl"], .004))
    # the jamming pod on the centre line
    q = [(6.50, .05, -1.05, -.92), (6.62, .11, -1.17, -.80), (6.85, .15, -1.24, -.76), (8.95, .15, -1.24, -.76), (9.18, .11, -1.17, -.80), (9.30, .05, -1.05, -.92)]
    b.add("body", shell("ecm", [(x, -w, w, y0, y1) for x, w, y0, y1 in q], m["greyl"], .09), *[box("ecmj", (x, -1.0, 0), (.02, .40, .306), m["greyd"], .0) for x in (6.86, 7.38, 7.9, 8.42, 8.94)])
    b.add("body", J.blade("cpyl", 0, (7.2, 8.7, -.60), (7.2, 8.7, -.78), .12, m["greyl"]))


NW, MW = (4.76, -1.39, 0), (8.80, -1.275, 1.18)
NP, MP = (4.72, -.55, 0), (8.62, -.42, .50)


def gear(b):
    m = b.m
    A = lambda *o: b.add("gear_N", *o)                  # noqa: E731
    A(K.wheel("nw", D(*NW), .23, .15, m), tube("strut", [NP, (4.70, -.98, 0)], .055, m["gear"], 12), tube("piston", [(4.70, -.96, 0), (4.70, -1.12, 0)], .038, m["chrome"], 10), box("lampb", (4.60, -.90, 0), (.05, .10, .20), m["lamp"], .012))
    A(tube("fork", [(4.70, -1.10, 0), (4.70, -1.13, .11), (NW[0], NW[1], .115), (NW[0], NW[1], 0)], .026, m["gear"], 8), tube("drag", [(4.71, -.85, 0), (5.35, -.58, 0)], .03, m["gear"], 8))
    J.folding(b, "N", NP, NW, (5.55, -.45, 0), "gear_N")
    yb = lambda x, s: BELLY.sec(x)[1] - (BELLY.sec(x)[1] - BELLY.sec(x)[0]) * (1 - (abs(s) / BELLY.sec(x)[3]) ** BELLY.sec(x)[5]) ** (1 / BELLY.sec(x)[5])       # noqa: E731
    b.add("body", *[J.grid("nwell", [[(x, yb(x, s) - .003, s) for s in (-.24, 0, .24)] for x in (4.62, 5.2, 5.85)], m["black"], f) for f in (False, True)])
    J.door(b, "N", (4.62, yb(5.2, .24) - .004, -.25), (5.85, yb(5.2, .24) - .004, -.25), [(4.62, yb(4.62, .25) - .006, -.25), (4.62, yb(4.62, .25) - .006, .25), (5.85, yb(5.85, .25) - .006, .25), (5.85, yb(5.85, .25) - .006, -.25)], m["white"], 85)
    for sd, nm in ((1, "R"), (-1, "L")):
        A = lambda *o: b.add("gear_" + nm, *o)          # noqa: E731, B023
        p, w = (MP[0], MP[1], sd * MP[2]), (MW[0], MW[1], sd * MW[2])
        A(K.wheel("mw", D(*w), .345, .20, m), tube("leg", [p, (8.76, -1.02, sd * .92)], .06, m["gear"], 12), tube("rod", [(8.75, -1.0, sd * .905), (8.80, -1.22, sd * 1.02)], .042, m["chrome"], 12), tube("axle", [(8.80, -1.23, sd * 1.01), w], .045, m["steel"], 10),
          tube("drag", [(8.74, -.92, sd * .87), (7.75, -.55, sd * .45)], .032, m["gear"], 8), tube("brace", [(8.76, -1.0, sd * .90), (8.70, -.52, sd * .18)], .035, m["gear"], 8))
        J.folding(b, nm, p, w, (7.72, -.30, sd * .42), "gear_" + nm)
        b.add("body", *[J.grid("mwell", [[(x, yb(x, s) - .003, sd * s) for s in (.10, .3, .45, .58)] for x in (7.15, 8.0, 8.85)], m["black"], f) for f in (False, True)])
        hx = lambda x: yb(x, .60) - .004                    # noqa: E731
        J.door(b, "M" + nm, (7.15, hx(8.0), sd * .62), (8.85, hx(8.0), sd * .62), [(7.15, hx(7.15), sd * .61), (7.15, yb(7.15, .1) - .008, sd * .09), (8.85, yb(8.85, .1) - .008, sd * .09), (8.85, hx(8.85), sd * .61)], m["white"], sd * 100)


# --- paint --------------------------------------------------------------------------------------------------------------
# darker than the real paint: the sun of the game bleaches
DARK, MID, LIGHT = (56, 61, 65), (84, 90, 94), (104, 110, 113)


def camo(X, Sd, Y):
    """Dark grey over the wings and the back, a lighter one on the nose and tail, the lightest underneath."""
    g = np.broadcast_to(np.array(MID, np.float32), X.shape + (3,)).copy()
    w = .30 * np.sin(Sd * 1.9 + 1) + .22 * np.sin(Y * 5)
    g = L.mix(g, np.minimum(X - 4.7 - w, 11.0 + w * .8 - X) * 9 + .5, DARK)
    return g


def layout(a):
    a.sw_box, a.sw_at = (1664, 2046), [1664, 2020]
    a.region("fore", 0, 0, 1260, 640, 0, 0, 190)
    a.region("decal", 1264, 0, 540, 420)
    a.region("stab", 1240, 1360, 340, 420, .92, 0, 160)
    a.region("aft", 0, 644, 960, 510, 6.27, 0, 150)
    a.region("belly", 964, 644, 1080, 290, 4.05, 0, 117)
    a.region("fin", 964, 938, 700, 410, 10.80, 0, 180)
    a.region("wingt", 0, 1158, 600, 684, 1.13, 0, 172)
    a.region("wingb", 629, 1352, 600, 684, 1.13, 0, 172)
    a.region("panel", 1672, 944, 374, 550)              # these three lie on their side
    a.region("conl", 1264, 424, 780, 106)
    a.region("conr", 1264, 532, 780, 106)


INK = (40, 43, 46)


def skin_paint(a):
    for nm, x0, x1 in (("fore", 0, 6.63), ("aft", 6.27, 12.67)):
        c = P.Canvas(a, nm, BODY)
        c.rgb = camo(c.X, c.S, c.Y)
        low = np.where(c.X < 2.4, .12, .247)
        c.rgb = L.mix(c.rgb, (low - c.Y) * 60, LIGHT)
        c.rgb = L.mix(c.rgb, (1.62 - c.X) * 60, (78, 83, 86))
        for x in (1.63, 2.25, 2.83, 4.07, 4.83, 6.23, 6.8, 7.5, 8.7, 9.5, 10.42, 11.4, 12.6):
            if x0 < x < x1:
                c.ring(x)
        for x in np.arange(1.9, 12.6, .42):
            if x0 < x < x1:
                c.ring(x, 34, .07)
        R = lambda x, y, w, h, r=.03, **k: L.rect(c, x, y, w, h, r, **dict(dict(k=185, rivets=.05), **k)) if x0 + .1 < x < x1 - .1 else None       # noqa: E731
        if nm == "fore":
            c.line((2.25, .50), (2.83, .50), k=130, rivets=.05); c.line((2.3, .64), (4.8, .80), k=130, rivets=.05); c.line((4.8, .77), (6.6, .78), k=120, rivets=.05); c.line((2.83, .30), (6.6, .33), k=110, rivets=.06)
            for q in ((3.08, .42, .10, .10), (3.55, .50, .5, .22), (2.55, .38, .3, .16), (4.4, .62, .5, .2), (5.75, .45, .9, .14), (6.0, .92, .35, .22), (3.6, .12, .5, .14), (4.3, .13, .2, .05), (2.0, .1, .35, .16), (2.5, .05, .4, .1), (5.2, .68, .5, .12)):
                R(*q)
            c.disc(1.52, .17, .035); c.disc(3.3, .62, .012); c.disc(3.8, .55, .012)
            c.smoke(4.3, .44, 1.6, .06, .5)
            c.line((.7, .28), (1.55, .47), k=90); c.line((.7, .08), (1.4, .15), k=90)
        else:
            for i in range(5):
                for y in (.60, .86):
                    R(7.66 + i * .40 + (.06 if i > 2 else 0), y, .29, .17, .05)
            for x in (9.95, 10.9):
                R(x, .90, .78, .15, .03); R(x, .66, .80, .16, .03)
            for y in (.96, .74):
                R(11.6, y, .25, .08, .04)
            R(7.15, .88, .25, .14); R(6.6, .60, .28, .24); R(8.2, .16, .8, .10); R(11.9, .30, .5, .08)
            c.line((6.3, .47), (11.4, .45), k=110, rivets=.06)
        L.stencils(c, [(x, y, n, r) for x, y, n, r in ((2.4, .58, 6, 1), (2.95, .56, 7, 2), (3.9, .40, 6, 1), (4.95, .72, 7, 1), (6.8, .7, 6, 1), (9.6, .56, 9, 1), (11.45, .6, 6, 2), (3.4, .2, 6, 1)) if x0 < x < x1 - .3], INK)
        c.finish(31 if nm == "fore" else 32, .10)
    c = P.Canvas(a, "belly", BELLY)
    c.rgb = camo(c.X, c.S, c.Y)
    c.rgb = L.mix(c.rgb, (.18 - c.Y) * 30, LIGHT)
    for x in (4.12, 4.83, 6.23, 7.1, 8.85, 9.95, 11.4, 12.6):
        c.ring(x)
    for x in np.arange(4.5, 13.1, .45):
        c.ring(x, 40, .07)
    for q in ((5.3, -.45, .13, .10), (6.0, -.50, .66, .26), (9.05, -.32, .2, .22), (9.6, -.32, .2, .22), (10.1, -.2, .2, .15), (10.55, -.2, .2, .15), (8.0, -.2, .9, .2), (12.0, -.1, .4, .2), (12.2, .6, .5, .2), (11.0, .0, .5, .2)):
        L.rect(c, *q, .03, k=180, rivets=.05)
    L.stencils(c, [(5.0, -.2, 6, 2), (6.5, -.3, 7, 1), (9.3, -.05, 6, 1), (11.6, -.2, 7, 2)], INK)
    c.smoke(12.2, -.2, 1.2, .5, .25)
    c.finish(33, .12)
    y0 = -10.40
    le = lambda s: 6.55 + (s - 1.38) * (9.13 - 6.55) / 3.24          # noqa: E731
    for nm in ("wingt", "wingb"):
        c = P.Canvas(a, nm, L.Flat(1.13, 4.62, y0, y0 + 684 / 172))
        X = -c.Y
        c.rgb = camo(X, c.X, np.full_like(X, .3)) if nm == "wingt" else np.broadcast_to(np.array(LIGHT, np.float32), X.shape + (3,)).copy()
        c.line((1.38, -(le(1.38) + .72)), (4.6, -(le(4.6) + .33)), k=165, rivets=.055)                    # the leading edge flap
        c.line((1.38, -(le(1.38) + .95)), (4.6, -(le(4.6) + .45)), k=100, rivets=.055)
        c.line((1.38, -9.63), (3.65, -9.86), k=190); c.line((1.38, -9.55), (3.65, -9.80), (4.6, -9.98), k=130, rivets=.055); c.line((3.65, -9.86), (3.65, -10.35), k=190)
        for s, u in ((1.80, 0), (2.38, 0), (3.02, 0), (3.6, 0), (4.05, 0)):
            c.line((s, -(le(s) + .8)), (s, -9.6), k=70, rivets=.07)
        for i in range(5):
            c.line((1.4, -(8.0 + i * .32)), (4.3, -(9.1 + i * .16)), k=55, rivets=.08)
        for s, x in ((1.50, 8.05), (1.52, 8.55), (1.56, 8.95), (1.45, 9.35), (2.0, 9.15), (2.75, 8.9)):
            c.disc(s, -x, .07)
        L.stencils(c, [(1.9, -9.45, 9, 1), (2.9, -9.6, 7, 1), (2.2, -8.1, 7, 1)], INK)
        c.finish(34 if nm == "wingt" else 35, .09)
    c = P.Canvas(a, "stab", L.Flat(.92, 2.9, -14.1, -14.1 + 420 / 160))
    c.rgb = np.broadcast_to(np.array(MID, np.float32), c.X.shape + (3,)).copy()
    c.line((1.1, -12.3), (2.8, -13.35), k=150, rivets=.05)
    for s in (1.4, 1.8, 2.2):
        c.line((s, -(11.9 + (s - 1.07) * .9)), (s, -14.0), k=60, rivets=.07)
    c.finish(36, .10)
    c = P.Canvas(a, "fin", L.Flat(10.80, 14.62, 1.36, 1.36 + 410 / 180))
    c.rgb = np.broadcast_to(np.array(MID, np.float32), c.X.shape + (3,)).copy()
    c.line((12.70, 1.46), (13.98, 3.40), k=200); c.line((12.62, 1.46), (13.9, 3.40), k=120, rivets=.05); c.line((11.38, 1.48), (13.42, 3.42), k=140, rivets=.05); c.line((13.05, 3.41), (14.5, 3.41), k=190, rivets=.05)
    for y in (1.9, 2.4, 2.9):
        c.line((11.45 + (y - 1.46), y), (12.7 + (y - 1.46) * .65, y), k=60, rivets=.07)
    L.rect(c, 13.78, 3.50, .18, .09, .02); L.rect(c, 14.02, 3.50, .16, .09, .02)
    c.finish(37, .10)


def unwrap(a, b):
    tb, tn = K.girth_table(BODY), K.girth_table(BELLY)
    inv = F.inv

    def body(p):
        r = "fore" if inv(p.center)[0] < SPLIT else "aft"
        def fn(v):
            x, y, s = inv(v)
            return a.uv(r, x, K.girth(tb, x, y, s))
        return fn

    def belly(p):
        def fn(v):
            x, y, s = inv(v)
            return a.uv("belly", x, K.girth(tn, x, y, s))
        return fn
    flat = lambda r, x1: (lambda p: (lambda v: a.uv(r if r != "wing" else ("wingt" if p.normal.z > 0 else "wingb"), abs(v[0]), x1 - inv(v)[0])))       # noqa: E731
    L.unwrap_all(J, a, b, [("F16_Hull", body), ("F16_Belly", belly), ("F16_Wing", flat("wing", 10.40)), ("F16_Stab", flat("stab", 14.1)), ("F16_Fin", lambda p: (lambda v: a.uv("fin", inv(v)[0], inv(v)[1] - 1.36)))])


def star(px):
    """The low-visibility star and bars."""
    def draw(d, w, h):
        k = tuple(INK) + (255,)
        r, cx, cy = h / 2 - 2, w / 2, h / 2
        lw = max(2, int(h * .05))
        for q in (-1, 1):
            x = sorted((cx + q * r * .92, cx + q * (w / 2 - 2)))
            d.rectangle((x[0], cy - r * .5, x[1], cy + r * .06), outline=k, width=lw)
            d.line((x[0], cy - r * .22, x[1], cy - r * .22), fill=k, width=lw)
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=k)
        p = [(cx + math.sin(math.pi * i / 5) * r * (.96 if i % 2 == 0 else .37), cy - math.cos(math.pi * i / 5) * r * (.96 if i % 2 == 0 else .37)) for i in range(10)]
        d.polygon(p, fill=tuple(MID) + (255,))
    return (int(px * 1.9), px), draw


def markings(a, b):
    grey = lambda col: (lambda X, Sd, Y: np.broadcast_to(np.array(col, np.float32), X.shape + (3,)).copy())          # noqa: E731
    sz, dr = L.text("RS", 78, tuple(INK) + (255,))
    L.decal(J, a, b, "body", sz, dr, (12.72, 2.35), .72, fin_half, grey(MID))
    sz, dr = L.text("AF 85-457", 30, tuple(INK) + (255,))
    L.decal(J, a, b, "body", sz, dr, (12.38, 1.86), .80, fin_half, grey(MID))
    out = lambda x, y: float(np.interp(y, [p[0] for p in BODY.side(x, 60)][30:], [p[1] for p in BODY.side(x, 60)][30:]))      # noqa: E731
    sz, st = star(84)
    L.decal(J, a, b, "body", sz, st, (10.45, .62), .80, out, camo, nu=8, nv=6)
    L.decal(J, a, b, "body", sz, st, (9.0, 3.35), 1.0, None, camo, seen=("L",), up=(surf(WING), 1))
    L.decal(J, a, b, "body", sz, st, (9.0, 3.35), 1.0, None, grey(LIGHT), seen=("R",), up=(surf(WING, -1), -1))


def build():
    S.reset()
    m = L.mats("F16", (.16, .13, .06), .20)
    g = lambda n, c, r=.6: S.material("F16_" + n, tuple((v / 255) ** 2.2 for v in c), r)                 # noqa: E731
    m["grey"], m["greyl"], m["greyd"] = g("Grey", MID), g("GreyLight", LIGHT), g("GreyDark", (50, 54, 57))
    m["pod_c"], m["olive"] = m["greyl"], m["white"]
    m["ductw"] = g("DuctWhite", (176, 178, 176), .5)
    b = K.Build(m)
    b.root = S.empty("F16", (0, 0, 0), size=1.0)
    hull(b); intake(b); nozzle(b); canopy(b); pit(b); surfaces(b)
    a = b.atlas = K.Atlas()
    a.raise_skin()
    layout(a)
    skin_paint(a)
    gear(b)
    weapons(b)
    for o in b.nodes["body"]:
        if o.name.startswith("F16_Hull"):
            K.loft_normals(o, F, BODY)
        elif o.name.startswith("F16_Belly"):
            K.loft_normals(o, F, BELLY)
    unwrap(a, b)
    markings(a, b)
    art(a, b)
    moving(b)
    L.finish(J, b, ("body",), (("HudGlass", "hud"),))
    return b


SHEETS = {
    "side": ("/tmp/ref/dl/BLUEPRINT.png", (1960, 740, 4458, 1580), (2050, 1367), 164.0, "side"),
    "plan": ("/tmp/ref/f16_plan.png", (0, 0, 2465, 1620), (91, 811), 164.0, "plan"),
    "front": ("/tmp/ref/dl/BLUEPRINT.png", (0, 2270, 1600, 3160), (792, 2795), 164.0, "front"),
}
def seat(at, lens, f=1):
    e = D(EYE[0], EYE[1], 0)

    def view(b):
        for o in b.root.children_recursive:
            if o.name.startswith("F16_Pilot"):
                o.hide_render = True
        return tuple(e), tuple(e + Vector(at)), lens, f
    return view


SHADE = .60
VIEWS = {
    "ahead": seat((0, 1, -.22), 22), "panel": seat((0, 1, -.85), 26), "consl": seat((-.5, .7, -.9), 26), "consr": seat((.5, .7, -.9), 26), "moved": lambda b: ((-7, -10, 5), (0, -3.0, 2.0), 42, 61),
    "f34": lambda b: ((-8, 13, 3.4), (0, .1, 1.7), 42), "r34": lambda b: ((-9, -13, 5), (0, -.6, 1.9), 42), "f34r": lambda b: ((7, 13, 1.0), (0, .3, 1.7), 42), "side": lambda b: ((-20, 0, 1.9), (0, 0, 1.9), 48), "front": lambda b: ((0, 22, 1.9), (0, 0, 1.9), 48),
    "nose": lambda b: ((-3.6, 9.8, 2.9), (0, 4.6, 1.8), 45), "open": lambda b: ((-3.4, 7.6, 3.4), (0, 4.2, 2.9), 45, 61), "canopy": lambda b: ((-2.4, 6.6, 3.8), (0, 4.0, 2.6), 50), "top": lambda b: ((-4, 3, 15), (0, -.2, 2), 40), "under": lambda b: ((-6, 8, -.6), (0, .3, 1.5), 34), "up": lambda b: ((-6, 9, -3.5), (0, .3, 1.5), 40, 61),
    "gear": lambda b: ((-5.0, 6.2, .8), (-.3, 1.2, .9), 45), "intake": lambda b: ((-1.6, 6.6, .9), (0, 3.6, 1.35), 48), "exh": lambda b: ((-2.6, -9.6, 2.6), (0, -5.0, 1.9), 48), "tail": lambda b: ((-6.5, -9.0, 4.0), (0, -4.4, 3.0), 45), "stores": lambda b: ((-8, 4.6, 1.0), (-3.0, -.6, 1.6), 45),
}


def report(b):
    print("MUZZLE", L.godot(b.muzzle), "LOADS", [(n, L.godot(p)) for n, p in b.loads], "NOZZLE", L.godot(D(14.15, ENG, 0)), "TIP", L.godot(D(9.2, .28, 4.75)), "NOSE", L.godot(D(0, 0, 0)), "TAIL", L.godot(D(14.5, 3.5, 0)), "FIN", L.godot(D(14, 3.58, 0)), "WHEELS", L.godot(D(NW[0], GY, 0)), L.godot(D(MW[0], GY, MW[2])), "EYE", L.godot(D(3.60, 1.14, 0)), "TANK", L.godot(D(8.5, -.36, 1.8)), "BELLY", L.godot(D(7.9, -.63, 0)))

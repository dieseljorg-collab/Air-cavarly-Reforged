"""Sukhoi Su-25 "Frogfoot", the first production version, from the four-view at drawingdatabase.com (47.7 px/m).
x metres aft of the nose, y metres up (the ground is at -.15), s metres to starboard."""
import math

from mathutils import Matrix, Vector

import jet_lib as L
from jet_lib import K, P, S, W, np

J = L.Jet("Su25", K.Frame(7.6, -.15, 0.0))
D, F, tube, box, shell = J.D, J.F, J.tube, J.box, J.shell

# --- fuselage: (x, bottom, widest, top, half width, n top, n bottom) ---------------------------------------------
BODY = K.Loft([
    (.20, 1.20, 1.38, 1.585, .19, 2.4, 2.8), (.30, 1.135, 1.37, 1.605, .27, 2.4, 2.8), (.44, 1.095, 1.36, 1.634, .335, 2.5, 3.0), (.81, .996, 1.38, 1.768, .43, 2.5, 3.2), (1.57, .916, 1.43, 1.944, .49, 2.6, 3.6),
    (2.20, .892, 1.48, 2.075, .53, 2.8, 4.2), (2.80, .891, 1.50, 2.11, .53, 3.0, 4.5), (4.08, .888, 1.57, 2.255, .52, 3.2, 4.5), (5.83, .90, 1.65, 2.42, .52, 3.4, 4.5), (7.98, 1.018, 1.75, 2.47, .516, 3.4, 4.2),
    (9.10, 1.089, 1.79, 2.48, .514, 3.2, 3.8), (10.13, 1.153, 1.80, 2.446, .51, 3.0, 3.4), (11.05, 1.211, 1.81, 2.409, .49, 2.8, 3.0), (11.90, 1.397, 1.89, 2.375, .41, 2.5, 2.7), (12.53, 1.554, 1.95, 2.35, .345, 2.3, 2.4),
    (13.32, 1.712, 2.02, 2.326, .26, 2.1, 2.2), (14.12, 1.808, 2.055, 2.302, .18, 2, 2)])
BODY_X = [.20, .24, .30, .37, .44, .60, .81, 1.15, 1.57, 1.9, 2.20, 2.5, 2.80, 3.4, 4.08, 4.9, 5.83, 6.9, 7.98, 9.1, 10.13, 10.6, 11.05, 11.45, 11.9, 12.2, 12.53, 12.9, 13.32, 13.7, 14.12]
SPLIT = 6.9
# --- the hump: windscreen, canopy and the spine behind them ------------------------------------------------------
HUMP = K.Loft([
    (2.20, 1.90, 1.98, 2.085, .24, 2.2, 2), (2.41, 1.90, 2.02, 2.255, .32, 2.2, 2), (2.65, 1.90, 2.05, 2.422, .385, 2.2, 2), (2.87, 1.90, 2.07, 2.581, .42, 2.2, 2), (3.12, 1.90, 2.09, 2.661, .435, 2.2, 2), (3.44, 1.90, 2.12, 2.693, .44, 2.2, 2),
    (3.76, 1.90, 2.14, 2.693, .44, 2.2, 2), (4.08, 1.90, 2.16, 2.677, .44, 2.2, 2), (5.83, 1.90, 2.24, 2.605, .43, 2.4, 2), (7.98, 1.90, 2.28, 2.533, .40, 2.4, 2), (9.10, 1.90, 2.26, 2.494, .32, 2.4, 2)])


def SILL(x):
    """Where the glass meets the fuselage: the height of the skin at the hump's half width."""
    _, yc, yt, w, n, _ = BODY.sec(x)
    return yc + (yt - yc) * (1 - (HUMP.sec(x)[3] / w) ** n) ** (1 / n) - .004


# --- engines -----------------------------------------------------------------------------------------------------------
NAC_S = .92
NAC = K.Loft([
    (4.98, 1.05, 1.55, 2.02, .335, 2.7, 2.7), (5.04, 1.02, 1.55, 2.045, .36, 2.7, 2.8), (5.30, .95, 1.54, 2.09, .405, 3.0, 3.2), (5.75, .892, 1.53, 2.155, .425, 3.4, 3.6), (6.95, .812, 1.48, 2.131, .43, 3.4, 3.4), (8.14, .75, 1.40, 2.031, .43, 3.0, 3.2),
    (9.10, .701, 1.33, 1.952, .425, 2.6, 2.8), (10.06, .752, 1.31, 1.872, .42, 2.3, 2.3), (10.69, .865, 1.29, 1.713, .405, 2.05, 2.05), (11.05, .905, 1.285, 1.665, .38, 2, 2)])
NAC_X = [4.98, 5.0, 5.04, 5.14, 5.30, 5.5, 5.75, 6.3, 6.95, 7.5, 8.14, 8.6, 9.1, 9.6, 10.06, 10.4, 10.60, 10.80]
SLANT = .16                                # the lip leans back towards the bottom
WING = [(.40, 5.69, 9.17, 2.03, .33), (1.38, 6.06, 9.17, 1.98, .30), (4.10, 7.10, 9.115, 1.832, .205), (4.10, 7.00, 9.115, 1.832, .205), (6.75, 8.12, 9.06, 1.687, .10)]
STAB = [(.10, 11.72, 13.42, 2.18, .13), (2.42, 12.44, 13.27, 2.365, .055)]
FIN = [(2.30, 10.36, 13.34, 0, .27), (4.27, 11.93, 13.12, 0, .13), (4.86, 12.30, 13.04, 0, .085), (4.90, 12.42, 13.0, 0, .05)]
PYL = [2.13, 2.98, 3.90, 4.81]
PYL5 = 5.48


def wsec(s):
    """Leading x, trailing x, middle y, thickness of the wing at s."""
    for a, c in zip(WING, WING[1:]):
        if a[0] <= s <= c[0] and c[0] > a[0]:
            t = (s - a[0]) / (c[0] - a[0])
            return tuple(a[i] + (c[i] - a[i]) * t for i in range(1, 5))
    return WING[-1][1:]


def fin_half(x, y):
    k = next((i for i in range(len(FIN) - 1) if FIN[i][0] <= y <= FIN[i + 1][0]), 0)
    a, c = FIN[k], FIN[k + 1]
    t = (y - a[0]) / (c[0] - a[0])
    xl, xt, th = (a[i] + (c[i] - a[i]) * t for i in (1, 2, 4))
    u = min(max((x - xl) / (xt - xl), 0), 1)
    return 5 * (.2969 * math.sqrt(u) - .1260 * u - .3516 * u * u + .2843 * u ** 3 - .1036 * u ** 4) * th


def nac_shift(o, sd=1):
    """Lean the lip, and move a cowl from the middle out to its place."""
    for v in o.data.vertices:
        x, y, s = F.inv(v.co)
        k = min(max((5.9 - x) / .9, 0), 1)
        v.co = D(x + SLANT * k * (1.55 - y), y, s + NAC_S * sd)
    return o


def hull(b):
    m = b.m
    o = K.skin("Su25_Hull", F, BODY, L.K_dense(BODY_X, .30), 24, m["skin"])
    # the cockpit opening under the glass
    K.boolean(o, K.prism_top("cut", F, [(2.42, -.25), (2.42, .25), (2.8, .35), (3.98, .37), (3.98, -.37), (2.8, -.35)], 1.30, 2.6, m["pit"]))
    b.add("body", o)
    # laser window: the slanted glass of the nose tip
    n0 = [(.20, y, s) for y, s in BODY.side(.20, 6)]
    tip = [(.02, 1.515 + (y - 1.38) * .16, s * .55) for _, y, s in n0]
    ring = lambda r: [D(*p) for p in r] + [D(p[0], p[1], -p[2]) for p in reversed(r[1:-1])]           # noqa: E731
    a, c = ring(n0), ring(tip)
    k = len(a)
    q = S.mesh_object("laser", a + c, [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)] + [tuple(range(k, 2 * k))], m["steel_d"], True)
    S.fix_normals(q)
    q.data.set_sharp_from_angle(angle=.5)
    b.add("body", q)
    b.add("body", J.grid("laserglass", [[(.165, 1.235, -.10), (.165, 1.235, .10)], [(.035, 1.475, -.075), (.035, 1.475, .075)]], m["lens"]), J.grid("laserglass2", [[(.165, 1.235, -.10), (.165, 1.235, .10)], [(.035, 1.475, -.075), (.035, 1.475, .075)]], m["lens"], True))
    for sd, x0 in ((-1, -.90), (1, -.62)):       # the two air data booms
        y = 1.60
        b.add("body", tube("boom", [(.62, 1.62, sd * .17), (.30, y + .015, sd * .17), (x0, y, sd * .17)], .016, m["steel"], 7, [.024, .018, .009]))
        if sd < 0:
            for x in (-.28, -.18):
                for t in (0, 90):
                    b.add("body", box("vane", (x, y, sd * .17), (.05, .20 if t == 0 else .006, .006 if t == 0 else .20), m["steel_d"]))
    b.add("body", J.blade("nblade", 0, (1.33, 1.42, 2.03), (1.20, 1.46, 1.86), .03, m["olive"]))
    # spine behind the glass
    sp = K.skin("Su25_Spine", F, HUMP, L.K_dense([4.10, 4.4, 5.1, 5.83, 6.9, 7.98, 8.6, 9.10], .35), 18, m["skin"])
    b.add("body", sp)
    b.add("body", tube("mast", [(6.36, 2.60, 0), (6.66, 2.92, 0)], .03, m["olive"], 6), box("mastt", (6.68, 2.93, 0), (.46, .018, .05), m["olive"]))
    # the scoop in front of the fin, the tail cone above the jet pipe, the brake chute box
    b.add("body", shell("scoop", [(10.10, -.12, .12, 2.40, 2.57), (10.35, -.13, .13, 2.40, 2.61), (10.9, -.10, .10, 2.40, 2.60), (11.3, -.03, .03, 2.40, 2.52)], m["pod_c"], .06), box("scoopin", (10.105, 2.525, 0), (.02, .07, .17), m["black"]))
    b.add("body", J.lathe("tailcone", [(.02, -.05), (.115, .15), (.12, .9), (.115, 1.25), (.085, 1.62), (.045, 1.83), (0, 1.88)], (12.75, 2.42, 0), m["pod_c"], 16), J.lathe("taillamp", [(.03, 1.86), (.02, 1.90), (0, 1.91)], (12.75, 2.42, 0), m["lamp"], 8))
    b.add("body", J.lathe("chute", [(.21, -.02), (.215, .10), (.19, .20), (.11, .27), (0, .29)], (14.10, 2.05, 0), m["steel_d"], 18, F.dir(1, -.12)))
    for x, y, s, h in ((11.2, 1.18, 0, .16), (13.0, 1.58, 0, .13)):
        b.add("body", J.blade("ant", s, (x, x + .2, y + .06), (x + .1, x + .22, y - h), .02, m["olive"]))
    b.add("body", box("vfin", (12.18, 1.42, 0), (.55, .16, .04), m["olive"], .01, 14))
    # the gun: two barrels in a trough under the port side of the nose
    g = (.52, 1.055, -.27)
    b.add("body", shell("gunfair", [(.50, -.36, -.19, .99, 1.13), (.9, -.40, -.15, .92, 1.14), (2.0, -.38, -.17, .885, 1.10), (2.5, -.30, -.25, .90, 1.0)], m["steel_d"], .05))
    for q in (-1, 1):
        b.add("body", J.lathe("barrel", [(.013, .20), (.013, 0), (.024, 0), (.027, .02), (.027, .35)], (.36, 1.06, -.275 + q * .033), m["gunmetal"], 10), J.lathe("bore", [(.013, .04), (0, .04)], (.36, 1.06, -.275 + q * .033), m["black"], 8, F.dir(-1, 0)))
    b.muzzle = D(.36, 1.06, -.275)
    # belly: the cannon's case chute, lamps, strakes
    b.add("body", box("chutebox", (3.0, .885, -.27), (.5, .02, .12), m["black"]), shell("bblister", [(4.9, -.05, .05, .84, .95), (5.1, -.13, .13, .80, .95), (5.5, -.05, .05, .85, .95)], m["pod_c"], .06))


def can(x, q, lift=0.0):
    """A point of the glass: q 0 at the crown to 1 at the sill; ahead of the bow the front pane is flat."""
    yb, yc, yt, w, nt, nb = HUMP.sec(x)
    ys = SILL(x)
    a = q * math.pi / 2
    arch = x, ys + (yt - ys) * max(math.cos(a), 0) ** .86 + lift * math.cos(a), (w + lift) * math.sin(a) ** .92
    if x > 3.66:                                              # the opaque back of the hood runs into the spine's own section
        k = min((x - 3.66) / .40, 1)
        k = k * k * (3 - 2 * k)
        arch = x, arch[1], arch[2] + (HUMP.half(x, min(arch[1], yt)) - arch[2]) * k * (1 - q ** 6)
    k = min(max((x - 2.70) / .18, 0), 1)                      # the metal behind the flat pane bends into the bow's arch
    k = k * k * (3 - 2 * k)
    if k >= 1:
        return arch
    ps = .15 + .03 * (2.87 - min(x, 2.87)) / .65              # flat front pane, then a curved quarter pane
    if q <= .3:
        flat = x, yt + lift, ps * q / .3
    else:
        t = (q - .3) / .7
        flat = x, ys + (yt - ys) * (1 - t ** 1.35) + lift * (1 - t), ps + (w - ps) * t ** .72 + lift * t
    return tuple(f + (r - f) * k for f, r in zip(flat, arch))


BOW = (2.87, 3.05)                                            # the joint of windscreen and canopy leans: crown, sill


class Glass:
    """What the jets' metal shells with cut windows (spec_jet.framed) want to know about this canopy."""
    def __init__(self, b):
        self.b, self.q, self.D, self.F = b, {"panes": {}, "glass": [(2.20, BOW[1]), (BOW[0], 4.10)]}, D, F

    def can(self, x, t, lift=0.0):
        return can(x, t, lift)

    def sill(self, x):
        return SILL(x)


def canopy(b):
    import spec_jet
    for f in ("framed", "wrap", "fall", "bow"):
        setattr(Glass, f, getattr(spec_jet.Maker, f))
    m = dict(b.m)
    b.m.setdefault("gunblack", m["black"])
    PO = L.polish
    g = Glass(b)
    three = L.frame_mats(m, m["pod_c"])
    wind = [(.035, [(2.32, 0), (2.33, .235), (2.77, .235), (2.79, 0)]),
            (.040, [(2.43, .87), (2.45, .47), (2.77, .385), (2.885, .60), (2.945, .89)])]
    hood = [dict(r=.055, fore=(2.965, 3.145), aft=(3.60, 3.66), t=(0, .855))]
    g.framed((2.204, 2.204), (BOW[0] - .003, BOW[1] - .003), wind, three, "body", .055)
    g.framed((BOW[0] + .003, BOW[1] + .003), (4.11, 4.11), hood, three, "body", .055)
    for x in ((BOW[0] - .009, BOW[1] - .009), (BOW[0] + .009, BOW[1] + .009)):          # rubber in the joint, a rib under it
        pts, outs = g.bow(x, .02, .02)
        b.add("body", PO.strip("seal", pts, outs, .016, .014, [m["rubber"]] * 3, .55, 8), PO.strip("rib", pts, outs, .045, .030, [m["frame"]] * 3, 0, 10))
    for sg in (1, -1):                                        # the joint between the canopy's metal and the hull
        for a, c in ((2.206, BOW[1]), (BOW[1], 4.10)):
            xs = [a + (c - a) * k / 14 for k in range(15)]
            pts = [D(x, y, s * sg) for x, y, s in (can(x, 1, .003) for x in xs)]
            b.add("body", PO.strip("frame", pts, [Vector((sg, 0, .25)).normalized()] * 15, .012, .010, three))
    pts, outs = g.bow((4.10, 4.10), .05, .012, lift=.006)    # the band over the joint with the spine
    b.add("body", PO.strip("frame", pts, outs, .050, .014, three))
    front = [can(2.206, abs(v) / 10) for v in range(-10, 11)]
    front = [D(x, y - .002, s * (-1 if v < 0 else 1)) for (x, y, s), v in zip(front, range(-10, 11))]
    b.add("body", PO.strip("frame", front, [F.dir(-.5, .85)] * 21, .030, .026, three))
    b.add("body", shell("periscope", [(3.10, -.05, .05, 2.65, 2.685), (3.17, -.066, .066, 2.655, 2.735), (3.25, -.075, .075, 2.66, 2.755), (3.36, -.07, .07, 2.67, 2.74), (3.50, -.04, .04, 2.68, 2.70)], m["pod_c"], .02), box("periglass", (3.12, 2.69, 0), (.015, .035, .09), m["lens"], 0, -40))


def pit(b):
    m = b.m
    A = lambda *o: b.add("pit", *o)                    # noqa: E731
    A(box("hood", (2.62, 2.12, 0), (.36, .05, .56), m["coam"], .02, -6), box("panel", (2.80, 1.93, 0), (.03, .36, .62), m["pgrey"], .004, -6))
    for y, s, r in ((2.02, 0, .05), (1.90, 0, .05), (2.02, -.13, .04), (2.02, .13, .04), (1.90, -.13, .04), (1.90, .13, .04), (2.02, .23, .03), (2.02, -.23, .03), (1.90, .23, .03), (1.90, -.23, .03)):
        A(J.lathe("dial", [(r * 1.1, 0), (r * 1.05, .010), (.001, .010)], (2.816, y, s), m["dial"], 12))
    A(box("sight", (2.60, 2.20, 0), (.16, .11, .13), m["black"], .01), box("sightglass", (2.58, 2.32, 0), (.006, .14, .12), m["hudglass"], 0, 28))
    for s in (-1, 1):
        A(box("console", (3.35, 1.72, s * .29), (1.0, .20, .14), m["pdark"], .006))
    A(tube("stick", [(3.12, 1.45, 0), (3.10, 1.78, 0), (3.12, 1.90, 0)], .018, m["black"], 8, [.018, .018, .028]))
    J.pilot(b, (3.42, 2.42))


def engines(b):
    m = b.m
    for sd in (1, -1):
        o = nac_shift(K.skin("Su25_Nacelle", F, NAC, L.K_dense(NAC_X, .30), 22, m["skin"], closed=False), sd)
        b.add("body", o)
        # lip and duct: smaller sections of the same oval, down to the compressor's face
        secs = [(4.98, .000, 1), (4.965, .020, 1), (4.975, .045, 1), (5.05, .062, 1), (5.4, .070, 0), (5.72, .065, 0)]
        lp = NAC.sec(4.98)
        def ring(x, inset, n=22):
            lo = K.Loft([(0, lp[0] + inset, lp[1], lp[2] - inset, lp[3] - inset, 2.7, 2.7), (1, lp[0] + inset, lp[1], lp[2] - inset, lp[3] - inset, 2.7, 2.7)])
            sdv = lo.side(.5, n)
            return [(x, y, s) for y, s in sdv] + [(x, y, -s) for y, s in reversed(sdv[1:-1])]
        rs = [ring(x, i) for x, i, _ in secs]
        for lo, hi, mt in ((0, 3, "steel_d"), (3, len(rs) - 1, "duct")):
            v = [D(*p) for r in rs[lo:hi + 1] for p in r]
            k = len(rs[0])
            f = [(q * k + i, (q + 1) * k + i, (q + 1) * k + (i + 1) % k, q * k + (i + 1) % k) for q in range(hi - lo) for i in range(k)]
            b.add("body", nac_shift(S.mesh_object("duct", v, f, m[mt], True), sd))
        c = (5.72, 1.55, sd * NAC_S)
        b.add("body", J.lathe("face", [(.48, 0), (.10, .01), (.10, .03), (.06, .14), (0, .18)], c, m["soot"], 18, F.dir(-1, 0)))
        for i in range(14):                          # inlet guide vanes
            a = 2 * math.pi * i / 14
            r = Vector((math.cos(a), 0, math.sin(a)))
            t = Vector((-math.sin(a), 0, math.cos(a)))
            p = D(5.62, 1.55, sd * NAC_S)
            v = [p + r * .09 - t * .012, p + r * .09 + t * .012, p + r * .44 + t * .03, p + r * .44 - t * .03]
            b.add("body", S.mesh_object("vane", v, [(3, 2, 1, 0), (0, 1, 2, 3)], m["blade"], False))
        # jet pipe
        c = (10.80, 1.288, sd * NAC_S)
        ax = F.dir(1, -.07)
        b.add("body", K.lathe("nozzle", [(.398, -.03), (.396, .05), (.368, .29), (.352, .29), (.365, .05), (.365, -.55), (.0, -.56)], D(*c), ax, m["exhaust"], 24, caps=False))
        b.add("body", K.lathe("cone", [(.20, -.55), (.17, -.35), (.02, -.02), (0, -.02)], D(*c), ax, m["soot"], 14, caps=False), K.lathe("flameh", [(.30, -.52), (.27, -.50), (.24, -.52)], D(*c), ax, m["steel_d"], 20, caps=False))
        # the fillet between the cowl and the fuselage, with the gap that keeps the slow air out
        b.add("body", shell("fillet", [(5.35, sd * .56, sd * .50, 1.0, 2.0), (5.8, sd * .62, sd * .44, .95, 2.08), (9.6, sd * .62, sd * .44, 1.1, 1.95), (10.9, sd * .54, sd * .44, 1.35, 1.6)], m["pod_d"], .04))
        # small scoops on top of the cowl and along its side
        b.add("body", shell("sc", [(8.72, sd * .80, sd * 1.04, 1.90, 2.08), (9.1, sd * .82, sd * 1.02, 1.88, 2.05), (9.6, sd * .90, sd * .94, 1.85, 1.93)], m["pod_c"], .05), box("scin", (8.715, 2.02, sd * .92), (.012, .07, .17), m["black"]))
        b.add("body", shell("sc2", [(10.55, sd * .86, sd * .98, 1.70, 1.86), (10.85, sd * .86, sd * .98, 1.62, 1.86), (10.95, sd * .88, sd * .96, 1.62, 1.82)], m["pod_c"], .04))


def surfaces(b):
    m = b.m
    for sd in (1, -1):
        b.add("body", J.wing("Su25_Wing", WING, m["skin"], 14, sd))
        b.add("body", J.wing("Su25_Stab", STAB, m["skin"], 10, sd))
        # the pods at the tips: split air brakes at the back, a landing lamp at the front
        b.add("body", shell("Su25_WingPod", [(7.55, sd * 6.72, sd * 6.98, 1.61, 1.73), (7.75, sd * 6.67, sd * 7.09, 1.585, 1.775), (8.2, sd * 6.65, sd * 7.15, 1.57, 1.79), (9.0, sd * 6.65, sd * 7.15, 1.575, 1.785), (9.47, sd * 6.68, sd * 7.10, 1.64, 1.72)], m["skin"], .10))
        b.add("body", S.uv_sphere("podlamp", D(7.62, 1.67, sd * 6.85), 1.0, 12, 8, m["lamp"], (.11, .10, .05)), S.uv_sphere("nav", D(8.0, 1.68, sd * 7.13), .035, 8, 6, m["green_lamp" if sd > 0 else "red_lamp"], (1, 2, 1)))
        for s, a, c in ((3.0, 6.62, 7.0), (4.10, 6.95, 8.0)):
            le, te, y, th = wsec(s)
            b.add("body", box("fence", (le + .25, y + th * .30, sd * s), (.6, .05, .012), m["olive"]))
        for s in (2.2, 3.5):                          # flap track fairings
            le, te, y, th = wsec(s)
            b.add("body", shell("track", [(te - .75, sd * (s - .02), sd * (s + .02), y - .09, y), (te - .4, sd * (s - .035), sd * (s + .035), y - .13, y), (te + .12, sd * (s - .015), sd * (s + .015), y - .05, y)], m["white_b"], .02))
    b.add("body", J.fin("Su25_Fin", FIN, m["skin"], 12))
    b.add("body", box("fincap", (12.95, 4.55, 0), (.25, .05, .03), m["steel_d"]))
    for y in (3.95, 3.07, 2.68):
        b.add("body", box("rudact", (12.95 + (4.0 - y) * .08, y, 0), (.36, .045, .16), m["olive"], .015))


def fab250(b, x, y, s):
    """A 250 kg bomb; x its middle, y its top."""
    m = b.m
    c = D(x - .96, y - .165, s)
    G = lambda n, pr, mt, seg=16: K.lathe(n, pr, c, J.aft, m[mt], seg, caps=False)        # noqa: E731
    o = [G("bomb", [(.0, 0), (.06, .0), (.075, .05), (.12, .16), (.15, .36), (.150, 1.12), (.128, 1.36), (.09, 1.55), (.07, 1.90), (.0, 1.90)], "bomb"), G("nose", [(.078, .055), (.092, .06), (.098, .085)], "steel_d", 14), G("band", [(.1512, .52), (.1512, .55)], "steel_d"),
         G("ring", [(.185, 1.66), (.190, 1.66), (.190, 1.90), (.185, 1.90), (.185, 1.66)], "bomb", 18)]
    o += W.fins(m, c, J.aft, 1.38, 1.90, .06, .188, .008, 4, math.pi / 4, m["bomb"], (1.62, 1.90))
    for dx in (.74, 1.0):
        o.append(S.box("lug", c + J.aft * dx + Vector((0, 0, .155)), (.016, .05, .04), m["steel_d"]))
    return o


def b8(b, x, y, s):
    """B-8M1: twenty 80 mm rockets; x its nose."""
    m = b.m
    c = D(x, y, s)
    G = lambda n, pr, mt, seg=22: K.lathe(n, pr, c, J.aft, m[mt], seg, caps=False)        # noqa: E731
    o = [G("pod", [(.225, .0), (.245, .015), (.26, .10), (.26, 2.0), (.235, 2.40), (.17, 2.74), (.12, 2.76)], "white_g"), G("face", [(.0, .015), (.20, .015), (.225, .0)], "steel_d"), G("back", [(.12, 2.76), (.10, 2.6), (0, 2.6)], "black", 14),
         G("b1", [(.262, .55), (.262, .58)], "steel_d"), G("b2", [(.262, 1.6), (.262, 1.63)], "steel_d")]
    e1, e2 = Vector((1, 0, 0)), J.aft.cross(Vector((1, 0, 0)))
    for n, r in ((13, .178), (7, .092)):
        for i in range(n):
            a = 2 * math.pi * i / n
            p = c + (e1 * math.cos(a) + e2 * math.sin(a)) * r + J.aft * .008
            o.append(K.lathe("tb", [(.041, 0), (.0365, -.004), (.034, .10), (0, .10)], p, J.aft, m["black"], 8, caps=False))
            o.append(K.lathe("rk", [(0, .03), (.018, .05), (.030, .10)], p, J.aft, m["pod_c"], 6, caps=False))
    return o


def r60(b, x, y, s):
    """R-60 on its rail; x its nose, y its middle."""
    m = b.m
    c = D(x, y, s)
    G = lambda n, pr, mt, seg=12: K.lathe(n, pr, c, J.aft, m[mt], seg, caps=False)        # noqa: E731
    o = [G("eye", [(0, 0), (.025, .006), (.042, .04)], "seeker"), G("body", [(.042, .04), (.052, .16), (.060, .30), (.060, 2.05), (.045, 2.08), (0, 2.02)], "white"), G("band", [(.061, .62), (.061, .65)], "black")]
    o += W.fins(m, c, J.aft, .17, .27, .04, .10, .006, 4, math.pi / 4, m["steel_d"], (.23, .27)) + W.fins(m, c, J.aft, .36, .56, .05, .17, .006, 4, math.pi / 4, m["white"], (.50, .56)) + W.fins(m, c, J.aft, 1.55, 2.02, .05, .20, .006, 4, math.pi / 4, m["white"], (1.86, 2.02))
    return o


def weapons(b):
    m = b.m
    b.loads = []
    n = 0
    for i, s in enumerate(PYL + [PYL5]):
        le, te, y, th = wsec(s)
        small = i == 4
        bot = y - th * .42 - (.17 if small else .27)
        x0, x1 = (le - .25, le + .75) if small else (le - .40, le + 1.35)
        for sd in (-1, 1):
            b.add("body", J.blade("pylon", sd * s, (x0 + .22, x1, y - th * .1), (x0, x1 - .05, bot + .04), .055 if small else .085, m["white_b"]))
            b.add("body", shell("shoe", [(x0 + .08, sd * s - .03, sd * s + .03, bot, bot + .06), (x0 + .25, sd * s - .055, sd * s + .055, bot, bot + .07), (x1 - .25, sd * s - .055, sd * s + .055, bot, bot + .07), (x1 - .1, sd * s - .03, sd * s + .03, bot, bot + .06)], m["steel_d"], .02))
            mid = (x0 + x1) / 2
            if small:
                b.add("body", box("rail", (mid + .05, bot - .035, sd * s), (1.5, .07, .06), m["white_g"], .01))
                b.add("body", *r60(b, mid - 1.05, bot - .135, sd * s))
                continue
            for dx in (-.30, .30):
                for q in (-1, 1):
                    b.add("body", tube("sway", [(mid + dx, bot + .05, sd * s), (mid + dx, bot - .02, sd * s + q * .12)], .015, m["steel_d"], 6))
            if i == 2:
                b.loads.append(("pod", D(mid - 1.25, bot - .275, sd * s)))
                b.add("body", *b8(b, mid - 1.25, bot - .275, sd * s))
            else:
                n += 1
                e = "Bomb_%d" % n
                J.store(b, e, fab250(b, mid, bot + .005, sd * s), (mid, bot - .16, sd * s))
                b.loads.append((e, D(mid, bot - .16, sd * s)))


NW, MW = (4.42, .10, .04), (8.07, .24, 1.50)
NP, MP = (4.36, 1.10, .04), (7.85, 1.05, 1.02)


def gear(b):
    m = b.m
    A = lambda *o: b.add("gear_N", *o)                  # noqa: E731
    A(K.wheel("nw", D(*NW), .25, .19, m), tube("strut", [NP, (4.38, .55, .04)], .06, m["gear"], 12), tube("piston", [(4.38, .56, .04), (4.39, .40, .04)], .04, m["chrome"], 10))
    for q in (-1, 1):
        A(tube("fork", [(4.39, .42, .04), (4.44, .33, .04 + q * .13), (NW[0], NW[1], .04 + q * .13)], .026, m["gear"], 8), tube("brace", [(4.37, .70, .04 + q * .04), (3.95, 1.0, .04 + q * .10)], .022, m["gear"], 6))
    A(tube("axle", [(NW[0], NW[1], -.10), (NW[0], NW[1], .18)], .022, m["steel"], 8), box("lamp", (4.29, .66, .04), (.05, .10, .10), m["lamp"], .012))
    # mudguard
    A(shell("guard", [(4.55, -.08, .16, .30, .33), (4.68, -.08, .16, .18, .24), (4.74, -.08, .16, .02, .10)], m["gear"], .02))
    J.folding(b, "N", NP, NW, (5.36, 1.22, .04), "gear_N")
    b.add("body", box("nwell", (4.80, .896, .04), (1.34, .008, .44), m["black"]))
    for sd, nm in ((1, "R"), (-1, "L")):
        A = lambda *o: b.add("gear_" + nm, *o)          # noqa: E731, B023
        p, w = (MP[0], MP[1], sd * MP[2]), (MW[0], MW[1], sd * MW[2])
        A(K.wheel("mw", D(*w), .39, .29, m), tube("leg", [p, (7.95, .55, sd * 1.19)], .075, m["gear"], 12), tube("rod", [(7.95, .56, sd * 1.19), (8.0, .38, sd * 1.25)], .05, m["chrome"], 12),
          tube("arm", [(8.0, .40, sd * 1.25), (8.10, .28, sd * 1.30), (w[0], w[1], sd * 1.36)], .055, m["gear"], 8), tube("axle", [(w[0], w[1], sd * 1.28), w], .045, m["steel"], 10),
          tube("drag", [(7.95, .62, sd * 1.17), (7.35, 1.0, sd * 1.0)], .035, m["gear"], 8), tube("side", [(7.94, .60, sd * 1.18), (7.86, .98, sd * .72)], .03, m["gear"], 8))
        J.folding(b, nm, p, w, (6.95, 1.36, sd * .92), "gear_" + nm)
        yb = lambda x: NAC.sec(x)[0]                    # noqa: E731
        b.add("body", *[J.grid("mwell", [[(x, yb(x) - .002, sd * s) for s in (.72, 1.12)] for x in (6.55, 7.3, 8.0)], m["black"], f) for f in (False, True)])
        J.door(b, "M" + nm, (6.5, yb(6.5) - .002, sd * .68), (8.05, yb(8.05) - .002, sd * .68), [(6.5, yb(6.5) - .004, sd * .68), (6.5, yb(6.5) - .004, sd * 1.16), (8.05, yb(8.05) - .004, sd * 1.16), (8.05, yb(8.05) - .004, sd * .68)], m["blue"], -sd * 88)
        J.door(b, "N" + nm, (4.1, .886, .04 + sd * .24), (5.5, .886, .04 + sd * .24), [(4.1, .884, .04 + sd * .24), (4.1, .884, .04), (5.5, .884, .04), (5.5, .884, .04 + sd * .24)], m["blue"], sd * 88)


SHADE = .60
# --- paint --------------------------------------------------------------------------------------------------------------
GREEN, TAN, LEAF, BLUE = (54, 66, 44), (128, 110, 78), (92, 104, 62), (122, 150, 166)
Z = L.Blotches([(GREEN, .40), (TAN, .46), (LEAF, 1)], 5, 2.3)
VW = 6.0


def layout(a):
    a.sw_box, a.sw_at = (1664, 2046), [1664, 2020]
    a.region("hull", 0, 0, 1460, 420, 0, 0, 200)
    a.region("tail", 0, 424, 1500, 420, 6.8, 0, 200)
    a.region("fin", 1504, 0, 420, 364, 10.40, 0, 140)
    a.region("stab", 1504, 368, 380, 256, 0, 0, 140)
    a.region("decal", 1504, 628, 540, 214)
    a.region("wingt", 0, 848, 1020, 560, .38, 0, 150)
    a.region("wingb", 0, 1412, 1020, 560, .38, 0, 150)
    a.region("nac", 1024, 848, 1020, 280, 4.95, 0, 165)
    a.region("hump", 1024, 1132, 1020, 130, 3.95, 0, 190)


def skin_paint(a):
    rng = np.random.default_rng(6)
    for nm, x0, x1 in (("hull", .2, 7.3), ("tail", 6.8, 14.15)):
        c = P.Canvas(a, nm, BODY)
        c.rgb = Z.paint(c.X, c.S, c.Y)
        c.rgb = L.mix(c.rgb, (1.10 + .42 * np.clip((c.X - 10) / 3, 0, 1) - c.Y) * 22 + .5, BLUE)
        for x in (.44, 1.55, 2.2, 3.44, 4.98, 5.83, 6.9, 7.98, 9.1, 10.9, 11.9, 12.53, 13.32):
            if x0 < x < x1:
                c.ring(x)
        for x in np.arange(.9, 14, .47):
            if x0 < x < x1:
                c.ring(x, 38, .07)
        R = lambda x, y, w, h, *q, **k: L.rect(c, x, y, w, h, *q, **k) if x0 + .1 < x < x1 - .1 else None          # noqa: E731
        if nm == "hull":
            c.line((.44, 1.22), (2.2, 1.40), (7.2, 1.42), k=140, rivets=.05); c.line((2.2, 1.16), (3.44, 1.16), k=130)
            for x, y, w, h in ((1.15, 1.42, .72, .46), (1.85, 1.44, .55, .5), (3.5, 1.77, .26, .16), (4.33, 2.02, .42, .22), (4.2, 1.62, .24, .38), (3.85, 1.55, .13, .15), (2.55, 1.13, .55, .13), (3.25, 1.13, .3, .13), (5.6, 1.75, .5, .4), (6.4, 1.6, .5, .4)):
                R(x, y, w, h, .03, k=185, rivets=.05)
            for i in range(9):                              # the louvres of the gun bay
                R(2.36 + i * .05, 1.13, .022, .07, 0, k=0, fill=(16, 17, 16))
            for i in range(4):
                R(3.18 + i * .055, 1.13, .022, .08, 0, k=0, fill=(16, 17, 16))
            c.disc(4.42, 1.15, .07); c.disc(2.95, 1.35, .03)
            c.smoke(.45, 1.10, 2.4, .13, .6)
        else:
            c.line((7, 1.75), (12.5, 1.95), k=110, rivets=.05)
            for x, y, w, h in ((9.4, 2.25, .3, .2), (10.9, 2.12, .26, .16), (12.2, 1.75, .28, .16), (9.9, 2.27, .4, .08), (12.9, 1.80, .55, .2), (7.6, 2.2, .6, .3), (8.6, 2.2, .5, .3)):
                R(x, y, w, h, .03, k=175, rivets=.05)
            c.smoke(10.9, 1.35, 3.2, .30, .55)
        L.stencils(c, [(x, y, n, r) for x, y, n, r in ((.9, 1.62, 6, 1), (1.7, 1.74, 8, 2), (2.7, 1.62, 9, 1), (3.6, 1.40, 7, 2), (4.7, 1.8, 7, 1), (5.3, 2.2, 8, 1), (8.0, 2.1, 9, 1), (9.8, 2.05, 6, 2), (11.5, 2.15, 7, 1), (12.6, 2.1, 5, 1)) if x0 < x < x1 - .3], (188, 186, 170))
        c.finish(41 if nm == "hull" else 42, .12)
    for nm in ("wingt", "wingb"):
        c = P.Canvas(a, nm, L.Flat(.38, 7.18, -9.35, -9.35 + 560 / 150))
        X = -c.Y
        c.rgb = Z.paint(X, c.X, np.full_like(X, 2.0)) if nm == "wingt" else np.broadcast_to(np.array(BLUE, np.float32), X.shape + (3,)).copy()
        le = lambda s: wsec(s)[0]                # noqa: E731
        te = lambda s: wsec(s)[1]                # noqa: E731
        for f in (.10, .34, .70):                 # slat, spars, flaps
            c.line(*[(s, -(le(s) + (te(s) - le(s)) * f)) for s in (1.4, 2.5, 4.05, 5.4, 6.62)], k=165 if f != .34 else 110, rivets=.055)
        for s in (1.40, 2.55, 4.10, 5.05, 6.64):
            c.line((s, -le(s)), (s, -te(s)), k=165, rivets=.055)
        for s in np.arange(1.8, 6.6, .42):
            c.line((s, -(le(s) + .3)), (s, -(te(s) - .6)), k=55, rivets=.08)
        for s in (2.0, 3.2, 4.6, 5.8):
            L.rect(c, s, -(le(s) + .9), .30, .26, .03, k=130, rivets=.05)
        c.line((6.65, -8.55), (7.15, -8.55), k=190); c.line((6.9, -8.55), (6.9, -9.4), k=150)
        L.stencils(c, [(2.0, -8.45, 8, 1), (3.0, -8.45, 8, 1), (4.5, -8.55, 8, 1), (5.6, -8.6, 7, 1)], (188, 186, 170) if nm == "wingt" else (40, 44, 48))
        c.finish(43, .09)
    c = P.Canvas(a, "nac", NAC)
    c.rgb = Z.paint(c.X, .92 + c.S, c.Y)
    c.rgb = L.mix(c.rgb, (1.12 - c.Y) * 22 + .5, BLUE)
    for x in (5.14, 6.02, 7.5, 8.45, 9.12, 9.96):
        c.ring(x)
    for x in np.arange(5.5, 10.9, .5):
        c.ring(x, 45, .07)
    c.line((5.2, 1.32), (6.0, 1.32), (8.4, 1.32), (9.9, 1.32), (10.9, 1.35), k=140, rivets=.05); c.line((8.45, 1.05), (9.9, 1.16), k=150, rivets=.05)
    for x, y, w, h in ((5.30, 1.22, .17, .10), (5.52, 1.15, .16, .28), (5.78, 1.16, .28, .24), (6.85, 1.30, .26, .16), (8.8, 1.35, .24, .12), (7.2, 1.0, 1.2, .22), (9.5, 1.55, .5, .3), (10.4, 1.35, .4, .4), (6.6, 1.75, .6, .35)):
        L.rect(c, x, y, w, h, .025, k=175, rivets=.05)
    for x, y in ((8.6, 1.09), (9.0, 1.13), (9.3, 1.16), (9.8, 1.23)):
        L.rect(c, x, y, .11, .05, 0, k=0, fill=(18, 18, 17))
    for x, r in ((9.05, .055), (9.25, .065), (9.85, .06)):
        c.disc(x, 1.47, r, fill=(26, 26, 24))
    c.rgb *= (1 - .45 * np.clip((c.X - 10.2) / .85, 0, 1) ** 1.6)[..., None]
    L.stencils(c, [(5.9, 1.5, 8, 2), (7.0, 1.55, 9, 1), (8.0, 1.65, 7, 2), (9.2, 1.75, 6, 1)], (188, 186, 170))
    c.finish(44, .12)
    c = P.Canvas(a, "hump", HUMP)
    c.rgb = Z.paint(c.X, c.S, c.Y)
    for x in (4.98, 5.83, 6.55, 7.98):
        c.ring(x)
    L.rect(c, 4.55, 2.52, .25, .07, .01); L.rect(c, 7.2, 2.4, .5, .12, .02, rivets=.05); L.rect(c, 8.5, 2.36, .4, .1, .02, rivets=.05)
    c.finish(45, .12)
    c = P.Canvas(a, "fin", L.Flat(10.40, 13.4, 2.32, 2.32 + 364 / 140))
    c.rgb = Z.paint(c.X, np.full_like(c.X, .1), c.Y)
    c.line((12.6, 2.6), (12.6, 4.27), k=200, rivets=.05); c.line((11.98, 4.27), (13.15, 4.27), k=180, rivets=.05); c.line((12.62, 4.0), (13.2, 4.0), k=170); c.line((12.62, 3.55), (13.25, 3.55), k=190); c.line((10.68, 2.67), (12.02, 4.30), k=150, rivets=.05)
    for y in (2.95, 3.3, 3.7):
        c.line((11.0 + (y - 2.7) * .8, y), (12.55, y), k=80, rivets=.07)
    L.rect(c, 12.15, 4.12, .14, .16, .03); L.rect(c, 12.28, 2.75, .2, .15, .03); L.rect(c, 11.2, 2.56, .28, .15, .03); L.rect(c, 11.52, 2.56, .12, .2, .03)
    c.finish(46, .12)
    c = P.Canvas(a, "stab", L.Flat(0, 2.71, -13.5, -13.5 + 256 / 140))
    c.rgb = Z.paint(-c.Y, c.X, np.full_like(c.X, 2.3))
    c.line((.3, -12.78), (2.6, -13.0), k=180, rivets=.05); c.line((.3, -12.15), (2.6, -12.68), k=110, rivets=.05)
    for s in (.7, 1.2, 1.7, 2.2):
        c.line((s, -(11.72 + s * .3)), (s, -13.3), k=90, rivets=.06)
    c.finish(47, .12)


def unwrap(a, b):
    tb, tn, th = K.girth_table(BODY), K.girth_table(NAC), K.girth_table(HUMP)
    inv = F.inv

    def body(p):
        r = "hull" if inv(p.center)[0] < SPLIT else "tail"
        def fn(v):
            x, y, s = inv(v)
            return a.uv(r, x, K.girth(tb, x, y, s))
        return fn

    def nac(p):
        def fn(v):
            x, y, s = inv(v)
            return a.uv("nac", x, K.girth(tn, max(x, 4.98), y, abs(s) - NAC_S))
        return fn
    flat = lambda r, x1: (lambda p: (lambda v: a.uv(r if r != "wing" else ("wingt" if p.normal.z > 0 else "wingb"), abs(v[0]), x1 - inv(v)[0])))       # noqa: E731
    def hump(p):
        def fn(v):
            x, y, s = inv(v)
            return a.uv("hump", x, K.girth(th, x, y, s))
        return fn
    L.unwrap_all(J, a, b, [("Su25_Hull", body), ("Su25_Nacelle", nac), ("Su25_Spine", hump), ("Su25_Wing", flat("wing", 9.35)), ("Su25_Stab", flat("stab", 13.5)), ("Su25_Fin", lambda p: (lambda v: a.uv("fin", inv(v)[0], inv(v)[1] - 2.32)))])


def markings(a, b):
    base = lambda X, Sd, Y: Z.paint(X, Sd, Y)               # noqa: E731
    blue = lambda X, Sd, Y: np.broadcast_to(np.array(BLUE, np.float32), X.shape + (3,)).copy()          # noqa: E731
    sz, st = L.red_star(96)
    L.decal(J, a, b, "body", sz, st, (12.28, 3.52), .66, fin_half, base)
    skin = lambda x, y: BODY.half(x, y)                       # noqa: E731
    size, dr = L.text("24", 66, (224, 222, 212, 255), (30, 60, 120, 255))
    L.decal(J, a, b, "body", size, dr, (1.62, 1.55), .52, skin, base, nu=8)

    def top(sg):
        def f(x, s):
            le, te, y, th = wsec(s)
            u = min(max((x - le) / (te - le), 0), 1)
            return y + sg * 5 * th * (.2969 * math.sqrt(u) - .1260 * u - .3516 * u * u + .2843 * u ** 3 - .1036 * u ** 4)
        return f
    L.decal(J, a, b, "body", sz, st, (8.35, 5.95), .74, None, blue, up=(top(-1), -1))


def build():
    S.reset()
    m = L.mats("Su25")
    m["pod_c"], m["pod_d"], m["olive"] = (S.material("Su25_" + n, tuple((v / 255) ** 2.2 for v in c), .72) for n, c in (("PodGreen", GREEN), ("PodShade", (44, 52, 38)), ("OliveGreen", (56, 66, 46))))
    m["blue"], m["white_b"] = S.material("Su25_Blue", tuple((v / 255) ** 2.2 for v in BLUE), .7), S.material("Su25_PylonBlue", tuple((v / 255) ** 2.2 for v in (112, 136, 150)), .65)
    m["gear"] = S.material("Su25_GearGrey", (.30, .34, .35), .5, .2)
    m["rim"] = S.material("Su25_RimGreen", (.05, .13, .06), .55)
    b = K.Build(m)
    b.root = S.empty("Su25", (0, 0, 0), size=1.0)
    hull(b); canopy(b); pit(b); engines(b); surfaces(b)
    a = b.atlas = K.Atlas()
    a.raise_skin()
    layout(a)
    skin_paint(a)
    gear(b)
    weapons(b)
    for o in b.nodes["body"]:
        if o.name.startswith("Su25_Hull"):
            K.loft_normals(o, F, BODY)
        elif o.name.startswith("Su25_Spine"):
            K.loft_normals(o, F, HUMP)
    unwrap(a, b)
    markings(a, b)
    L.finish(J, b, ("body",))
    return b


R = "/tmp/ref/dl/su25-1.gif"
SHEETS = {
    "side": ("/tmp/ref/su_side.png", (0, 0, 2280, 660), (146, 724), 143.0, "side"),
    "plan": ("/tmp/ref/su_plan.png", (0, 0, 1784, 1784), (157, 867), 95.4, "plan"),
    "front": ("/tmp/ref/su_front.png", (0, 0, 1680, 1040), (297, 960), 190.8, "front"),
}
VIEWS = {
    "f34": lambda b: ((-9, 14, 3.4), (0, .3, 1.6), 40), "r34": lambda b: ((-10, -14, 5), (0, -.8, 1.7), 40), "f34r": lambda b: ((8, 14, 1.2), (0, .5, 1.6), 40), "side": lambda b: ((-22, 0, 1.8), (0, 0, 1.8), 48), "front": lambda b: ((0, 24, 1.8), (0, 0, 1.8), 48),
    "nose": lambda b: ((-3.2, 10.8, 2.6), (0, 5.4, 1.7), 45), "canopy": lambda b: ((-2.2, 6.9, 3.6), (0, 4.3, 2.4), 50), "canopyr": lambda b: ((2.6, 3.2, 3.4), (0, 4.3, 2.4), 50), "top": lambda b: ((-4, 3, 15), (0, -.2, 2), 38), "under": lambda b: ((-6, 8, .0), (0, .5, 1.4), 34), "up": lambda b: ((-6, 9, -3.5), (0, .3, 1.4), 38, 61),
    "gear": lambda b: ((-5.5, 5.6, .9), (-.4, .6, .9), 42), "gear2": lambda b: ((-4.6, -4.4, .5), (-1.0, -.4, .9), 45), "intake": lambda b: ((-1.6, 5.4, 1.9), (-.92, 2.6, 1.65), 45), "exh": lambda b: ((-3.0, -7.4, 1.8), (-.9, -3.3, 1.4), 45), "tail": lambda b: ((-5.5, -10.5, 3.6), (0, -5.2, 2.8), 45), "stores": lambda b: ((-8, 4.6, 1.2), (-3.7, -.2, 1.5), 45),
}


def report(b):
    print("MUZZLE", L.godot(b.muzzle), "LOADS", [(n, L.godot(p)) for n, p in b.loads], "NOZZLE", L.godot(D(11.3, 1.27, .92)), "TIP", L.godot(D(8.5, 1.68, 7.15)), "NOSE", L.godot(D(0, 1.5, 0)), "TAIL", L.godot(D(14.6, 2.4, 0)), "FIN", L.godot(D(12.7, 4.9, 0)), "WHEELS", L.godot(D(NW[0], -.15, NW[2])), L.godot(D(MW[0], -.15, MW[2])))

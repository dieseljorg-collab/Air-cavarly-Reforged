"""The A-10A's eleven pylons and what hangs on them: Mavericks, Mk 82s on their racks, Sidewinders and the
jamming pod. Each load is a node of its own, so that it can fall away."""
import math

from mathutils import Vector

import a10_hull as H
import heli_lib as S
import mil_lib as K

D, F = H.D, H.F
# station -> (s, front x, back x, bottom y): 1 is the port outer pylon, 11 the starboard one
_HALF = [(5.86, 6.90, 8.55, 1.70), (4.80, 7.02, 8.72, 1.585), (3.63, 6.95, 8.72, 1.435), (1.66, 7.02, 8.75, 1.37), (.61, 7.02, 8.75, 1.37)]
PYLONS = {i + 1: (-s, a, b, y) for i, (s, a, b, y) in enumerate(_HALF)}
PYLONS.update({11 - i: (s, a, b, y) for i, (s, a, b, y) in enumerate(_HALF)})
PYLONS[6] = (0.0, 7.05, 8.75, 1.37)


def pylon(b, n):
    m = b.m
    s, x0, x1, y = PYLONS[n]
    big = abs(s) > 5
    if abs(s) > .7:
        w = H.wsec(abs(s))
        top = w[2] + .02
    else:
        top = 1.66
    front = x0 - (.08 if big else -.05)
    # a slim streamlined blade: plan-form outline pulled up from the shoe to the wing
    def ring(yy, xa, xb, t):
        o = []
        for u, v in ((0, 0), (.04, .55), (.12, .9), (.25, 1), (.75, 1), (.92, .6), (1, .12)):
            o.append((xa + (xb - xa) * u, v * t))
        return [D(x, yy, s + q) for x, q in o] + [D(x, yy, s - q) for x, q in reversed(o[1:])]
    a = ring(y + .055, front, x1, .052)
    c = ring(top, front + (.22 if big else .12), x1 - .05, .050)
    k = len(a)
    v = a + c
    f = [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)] + [tuple(range(k))[::-1], tuple(range(k, 2 * k))]
    o = S.mesh_object("pylon", v, f, m["olive"], True)
    S.fix_normals(o)
    o.data.set_sharp_from_angle(angle=math.radians(35))
    b.add("pylons", o)
    b.add("pylons", H.shell("shoe", [(front + .10, s - .02, s + .02, y + .02, y + .06), (front + .28, s - .045, s + .045, y - .0, y + .06), (x1 - .22, s - .045, s + .045, y - .0, y + .06), (x1 - .02, s - .02, s + .02, y + .02, y + .06)], m["steel_d"], .015))
    mid = (front + x1) / 2
    for dx in (-.30, .30):                      # sway braces
        for q in (-1, 1):
            b.add("pylons", H.tube("sway", [(mid + dx, y + .035, s), (mid + dx, y - .005, s + q * .105)], .014, m["steel_d"], 6), H.box("pad", (mid + dx, y - .010, s + q * .108), (.05, .012, .035), m["steel_d"]))
    return mid, y


def fins(node_mats, c, ax, x0, x1, r0, r1, t, n, turn, mat, tip=None):
    """n flat fins round a body: root from x0 to x1 at r0, tip chord `tip` (x0', x1') at r1."""
    out = []
    e1 = Vector((1, 0, 0))
    e2 = ax.cross(e1)
    tp = tip or (x0, x1)
    for k in range(n):
        a = turn + 2 * math.pi * k / n
        rad = e1 * math.cos(a) + e2 * math.sin(a)
        nrm = ax.cross(rad)
        q = [(x0, r0), (x1, r0), (tp[1], r1), (tp[0], r1)]
        v = [c + ax * x + rad * r + nrm * sg * t / 2 for sg in (-1, 1) for x, r in q]
        o = S.mesh_object("fin", v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], mat, False)
        S.fix_normals(o)
        out.append(o)
    return out


AFT = F.dir(1, 0)


def mk82(b, x, y, s, turn=math.pi / 4):
    """500 lb bomb, 2.2 m long; x is its middle."""
    m = b.m
    c = D(x - 1.02, y, s)
    L = lambda n, pr, mt, seg=16: K.lathe(n, pr, c, AFT, m[mt], seg, caps=False)      # noqa: E731
    o = [L("bomb", [(.030, .06), (.055, .12), (.088, .25), (.115, .42), (.132, .62), (.1365, .80), (.1365, 1.08), (.128, 1.25), (.110, 1.42), (.085, 1.58)], "bomb"),
         L("fuze", [(.001, -.02), (.018, -.015), (.024, .02), (.030, .06)], "steel", 10), L("band", [(.1375, .845), (.1385, .85), (.1385, .90), (.1375, .905)], "yellow"),
         L("cone", [(.088, 1.55), (.080, 1.70), (.050, 2.02), (.030, 2.12), (.001, 2.13)], "bomb", 14)]
    o += fins(m, c, AFT, 1.62, 2.10, .05, .20, .010, 4, turn, m["bomb"], (1.80, 2.13))
    for dx in (.80, 1.16):
        o.append(S.box("lug", c + AFT * dx + Vector((0, 0, .148)), (.014, .05, .03), m["steel_d"]))
    return o


def maverick(b, x, y, s):
    """AGM-65B/D: 2.49 m; its launch rail stays on the pylon."""
    m = b.m
    c = D(x - 1.25, y, s)
    L = lambda n, pr, mt, seg=20: K.lathe(n, pr, c, AFT, m[mt], seg, caps=False)       # noqa: E731
    o = [L("dome", [(.001, .0), (.05, .008), (.095, .035), (.125, .08), (.138, .13)], "seeker"), L("body", [(.138, .13), (.1525, .17), (.1525, 2.38), (.140, 2.44), (.110, 2.49)], "missile"),
         L("noz", [(.110, 2.49), (.075, 2.49), (.060, 2.38), (.001, 2.36)], "black"), L("band", [(.1535, .60), (.1535, .64)], "yellow"), L("band2", [(.1535, 1.62), (.1535, 1.66)], "brown_b")]
    o += fins(m, c, AFT, 1.10, 2.16, .14, .36, .014, 4, math.pi / 4, m["missile"], (2.06, 2.16))
    o += fins(m, c, AFT, 2.20, 2.42, .14, .34, .012, 4, math.pi / 4, m["missile"], (2.24, 2.42))
    return o


def sidewinder(b, x, y, s):
    """AIM-9L/M: 2.87 m."""
    m = b.m
    c = D(x - 1.5, y, s)
    L = lambda n, pr, mt, seg=14: K.lathe(n, pr, c, AFT, m[mt], seg, caps=False)       # noqa: E731
    o = [L("eye", [(.001, .0), (.020, .006), (.034, .03)], "seeker", 12), L("head", [(.034, .03), (.046, .12), (.060, .30), (.0635, .40)], "steel"), L("tube", [(.0635, .40), (.0635, 2.84), (.058, 2.87)], "white_g"),
         L("end", [(.058, 2.87), (.040, 2.87), (.030, 2.80), (.001, 2.79)], "black"), L("band", [(.0645, 1.05), (.0645, 1.09)], "yellow"), L("band2", [(.0645, 1.60), (.0645, 1.64)], "brown_b")]
    o += fins(m, c, AFT, .42, .72, .055, .28, .008, 4, math.pi / 4, m["steel_d"], (.66, .74))
    o += fins(m, c, AFT, 2.22, 2.84, .055, .315, .008, 4, math.pi / 4, m["white_g"], (2.60, 2.84))
    return o


def ecm(b, x, y, s):
    """AN/ALQ-131 jamming pod (shallow): a long box with rounded shoulders, radomes at both ends."""
    m = b.m
    top = y
    o = []
    for x0, x1, mt in ((x - 1.40, x - 1.02, "radome"), (x + 1.02, x + 1.40, "radome")):
        f = x0 < x
        secs = [(x0, .045, .20, .16), (x0 + .10, .11, .09, .05), (x0 + .24, .14, .03, .015), (x1, .15, .0, .0)]
        if not f:
            secs = [(x0 + x1 - q[0], *q[1:]) for q in reversed(secs)]
        o.append(H.shell("ecmend", [(q, s - w, s + w, top - .52 + lo, top - hi) for q, w, lo, hi in secs], m[mt], .10))
    for i in range(4):
        a = x - 1.02 + i * .51
        o.append(H.shell("ecm", [(a + .006, s - .155, s + .155, top - .525, top), (a + .504, s - .155, s + .155, top - .525, top)], m["pod_c"], .09))
        o.append(H.box("hatch", (a + .255, top - .29, s + .157), (.34, .22, .006), m["pod_d"]))
        o.append(H.box("hatch", (a + .255, top - .29, s - .157), (.34, .22, .006), m["pod_d"]))
    o.append(H.box("join", (x, top - .26, s), (2.02, .46, .27), m["black"]))
    return o


def build(b):
    m = b.m
    b.stores = {}
    for n in PYLONS:
        s = PYLONS[n][0]
        mid, y = pylon(b, n)
        o = []
        if n in (1, 11):                        # the outer stores hang forward, clear of the open speed brakes
            mid -= .50
        if n == 1:
            o = ecm(b, mid, y - .015, s)
        elif n in (3, 9):
            b.add("pylons", H.shell("rail", [(mid - 1.0, s - .035, s + .035, y - .09, y - .03), (mid - .9, s - .06, s + .06, y - .135, y - .01), (mid + .9, s - .06, s + .06, y - .135, y - .01), (mid + 1.0, s - .04, s + .04, y - .12, y - .03)], m["steel_d"], .02))
            o = maverick(b, mid, y - .135 - .150, s)
        elif n in (4, 8):
            b.add("pylons", H.shell("ter", [(mid - .72, s - .03, s + .03, y - .11, y - .05), (mid - .55, s - .075, s + .075, y - .17, y - .01), (mid + .55, s - .075, s + .075, y - .17, y - .01), (mid + .72, s - .03, s + .03, y - .11, y - .05)], m["white_g"], .03))
            for q, dy in ((0, -.325), (-1, -.085), (1, -.085)):
                bs = s + q * .235
                turn = math.pi / 4
                o += mk82(b, mid, y + dy, bs, turn)
                for dx in (-.25, .25):          # the ejector feet that hold each bomb off the rack
                    b.add("pylons", H.tube("foot", [(mid + dx, y - .09, s + q * .03), (mid + dx, y + dy + (.13 if q == 0 else 0), bs - q * .132)], .017, m["steel_d"], 6))
        elif n in (5, 7):
            o = mk82(b, mid, y - .150, s)
        elif n == 11:
            b.add("pylons", H.box("dra", (mid + .30, y - .03, s), (.62, .06, .10), m["steel_d"], .01), H.box("draw", (mid + .30, y - .055, s), (.40, .035, .52), m["white_g"], .008))
            for q in (-1, 1):                   # two rails side by side under a cross beam
                rs = s + q * .26
                b.add("pylons", H.shell("lau", [(mid - 1.05, rs - .02, rs + .02, y - .115, y - .065), (mid - .92, rs - .036, rs + .036, y - .125, y - .03), (mid + .95, rs - .036, rs + .036, y - .125, y - .03), (mid + 1.05, rs - .02, rs + .02, y - .11, y - .04)], m["white_g"], .012))
                o += sidewinder(b, mid - .05, y - .19, rs)
        if o:
            b.add("store_%d" % n, *o)
            b.stores[n] = D(mid, y - .15, s)

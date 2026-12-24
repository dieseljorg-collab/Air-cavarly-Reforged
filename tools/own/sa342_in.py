"""The SA 342M's inside. The panel, the box hung under it, the compass box beside it and the sloping pedestal
are laid out from a straight-on photo of the real cockpit; two light seats, the levers on the ceiling, the
gunner's eyepiece hanging from the roof sight, and behind them the three-man bench. The door-gun fit (back-to-back seat, two MAGs with their gunners) is a group
of its own that the troop carrier hides."""
import math
import os
import subprocess

import bpy
from mathutils import Matrix, Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
import sa342_hull as H
import sa342_paint as T
from sa342_hull import CAB_X1, CORE, D, F, FLOOR, box, o, shell, tube

SEAT_X, SEAT_Y, SEAT_S, SEAT_W = 1.360, .800, .360, .43
FACE_X, FOOT_Y, TILT = .620, .970, 4.0         # the panel's face, its foot, how far it leans back
QUILT_X, PIT_X0 = 1.70, .72
MID = 510                                      # the photo's column that lies on the aircraft's middle line
BENCH_X, BENCH_Y, BENCH_S = 2.205, .820, (-.365, 0, .365)          # hips and pan top of the bench
at_s = lambda px: (px - MID) * T.Q          # noqa: E731


def build(b, root):
    o.lining(b, ("body", "pdoor_L", "pdoor_R", "rdoor_L", "rdoor_R"), CORE, QUILT_X, CAB_X1, .42)
    b.pans, b.live = {}, []
    floor(b)
    panel(b)
    pedestal(b)
    seats(b)
    overhead(b)
    sight(b)
    small(b)
    bulkhead(b)
    bench(b)
    crew(b, root)
    guns(b, root)


def fit(b, region, f, w, h, node="pit"):
    """Knobs, switches and dial rims standing on a painted panel."""
    a, m = b.atlas, b.m
    o.bezels(b, node, region, f, w, h)
    for u, v, r_, hh in a.knobs.get(region, []):
        b.add(node, K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], f.p(u - w / 2, v - h / 2), f.n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in a.toggles.get(region, []):
        b.add(node, S.tube("tg", [f.p(u - w / 2, v - h / 2), f.p(u - w / 2, v - h / 2 + .004, .018)], .003, 4, m["pmetal"], True))
    for u, v in a.guards.get(region, []):
        b.add(node, S.tube("grd", [f.p(u - w / 2, v - h / 2 - .014, .004), f.p(u - w / 2, v - h / 2 + .014, .013)], .008, 4, m["pred"], True))


def plate(b, region, f, w, h, r, depth, shrink=.94):
    """A painted face with rounded corners on a box running forward from it."""
    pts = K.round_poly([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], r)
    b.add("pit", o.face_poly(b, region, f, w, h, pts))
    n = len(pts)
    e = .005                                    # a rubber edge standing a little proud of the face
    vs = [f.p(u, v, .001) for u, v in pts] + [f.p(u * (1 + 2 * e / w), v * (1 + 2 * e / h), .006) for u, v in pts] + [f.p(u * (1 + 4 * e / w), v * (1 + 4 * e / h), -.004) for u, v in pts] + [f.p(u * shrink, v * shrink, -depth) for u, v in pts]
    ob = S.mesh_object("pbody", vs, [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(3) for i in range(n)] + [tuple(range(3 * n, 4 * n))], b.m["pdark"], False)
    if ob.data.polygons[2 * n].normal.dot(f.p(pts[0][0], pts[0][1]) + (f.p(pts[1][0], pts[1][1]) - f.p(pts[0][0], pts[0][1])) / 2 - f.p(0, 0)) < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    fit(b, region, f, w, h)


def floor(b):
    m = b.m
    wall = lambda x: CORE.half(x, FLOOR + .004) + .012          # noqa: E731
    o.deck(b, "pit", PIT_X0, QUILT_X, FLOOR + .003, .33, 4, wall, "floor")
    o.deck(b, "cabin", QUILT_X, CAB_X1, FLOOR + .003, .43, 4, wall, "floor")
    b.add("pit", box("lip", (PIT_X0, FLOOR - .016, 0), (.02, .040, 2 * CORE.half(PIT_X0, FLOOR) - .02), m["pit"]))


def panel(b):
    m = b.m
    w, h = T.PANEL
    t = math.radians(TILT)
    s0, s1 = at_s(290), at_s(1260)
    f = b.panel_face = P.Face(D(FACE_X, FOOT_Y + h / 2 * math.cos(t), (s0 + s1) / 2), t)
    plate(b, "pMain", f, w, h, .030, .130, .90)
    b.live.append(("pMain", f, w, h))
    # the hood: a thin lip along the top and round its shoulders, a map lamp and sun flap clipped to it
    lip = [(-w / 2 - .012, .10), (-w / 2 - .012, h / 2 - .02), (-w / 2 + .012, h / 2 + .012), (0, h / 2 + .014), (w / 2 - .012, h / 2 + .012), (w / 2 + .012, h / 2 - .02), (w / 2 + .012, .10)]
    vs = [f.p(u * k, v + (dv if v > .15 else 0), d) for d, dv, k in ((-.13, -.012, .93), (0, 0, 1), (.050, .004, 1), (.050, .009, 1.012), (-.13, -.006, .945)) for u, v in lip]
    n = len(lip)
    hd = S.mesh_object("hood", vs, [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(4) for i in range(n - 1)], m["hood"], False)
    S.fix_normals(hd)
    b.add("pit", hd)
    b.add("pit", f.box("flap", .170, h / 2 + .036, .055, (.215, .006, .125), m["pdark"], .002), *[S.tube("flh", [f.p(u, h / 2 + .012, .030), f.p(u, h / 2 + .036, .030)], .006, 6, m["pmetal"], True) for u in (.09, .25)])
    for u in (-.125, -.045):                    # ring bolts on its top
        b.add("pit", K.lathe("rgb", [(.014, 0), (.014, .012), (.008, .014)], f.p(u, h / 2 + .013, .015), f.up, m["pdark"], 10, caps=False), S.tube("rgr", [f.p(u + .010 * math.cos(q), h / 2 + .035 + .010 * math.sin(q), .015) for q in (0, 1.05, 2.1, 3.14, 4.19, 5.24, 6.28)], .0035, 5, m["pmetal"], True))
    # radar warning receiver on a bracket over its left corner
    b.add("pit", f.box("rwr", -.225, h / 2 + .068, .030, (.112, .108, .125), m["pdark"], .010), f.box("rwb", -.225, h / 2 + .010, .010, (.070, .020, .070), m["pdark"], .002), K.lathe("rws", [(.041, 0), (.041, .012), (.034, .013), (.033, .004)], f.p(-.225, h / 2 + .072, .030), f.n, m["pdark"], 20, caps=False), K.lathe("rwf", [(.034, .005), (0, .006)], f.p(-.225, h / 2 + .072, .030), f.n, m["rwr"], 20, caps=False))
    for a in (0, 90, 180, 270):          # its compass ticks
        q = Vector((math.cos(math.radians(a)), math.sin(math.radians(a))))
        b.add("pit", S.tube("rwt", [f.p(-.225 + q.x * .022, h / 2 + .072 + q.y * .022, .0365), f.p(-.225 + q.x * .031, h / 2 + .072 + q.y * .031, .0365)], .0008, 4, m["white"], True))
    b.add("pit", S.tube("tub", [f.p(w / 2 + .014, .12, -.01), f.p(w / 2 + .020, .05, -.004), f.p(w / 2 + .020, -.03, -.004), f.p(w / 2 + .012, -.10, -.01)], .006, 6, m["pmetal"], True))
    # box under the right half, compass box on the left cheek
    w2, h2 = T.SUB
    g = P.Face(f.p((at_s(725) + at_s(1190) - s0 - s1) / 2, -h / 2 - .005 - h2 / 2, -.004), t)
    pts = [(-w2 / 2 + .028, -.108), (w2 / 2 - .012, -.110), (w2 / 2, -.095), (w2 / 2, h2 / 2), (-w2 / 2, h2 / 2), (-w2 / 2, -.035), (-w2 / 2 + .012, -.050), (-w2 / 2 + .028, -.050)]
    b.add("pit", o.face_poly(b, "pSub", g, w2, h2, pts))
    c = [g.p(u, v, 0) for u, v in pts] + [g.p(u * .96, v * .96, -.10) for u, v in pts]
    n = len(pts)
    ob = S.mesh_object("sbody", c, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))], m["pdark"], False)
    S.fix_normals(ob)
    b.add("pit", ob)
    fit(b, "pSub", g, w2, h2)
    b.live.append(("pSub", g, w2, h2))
    w3, h3 = T.SIDE
    k = P.Face(f.p(-w / 2 - .004 - w3 / 2, (870 - (290 + 745) / 2) * T.Q - h / 2, -.006), t)
    plate(b, "pSide", k, w3, h3, .008, .085, .96)
    # its feet: two struts down to the floor's edge
    for s in (s1 - .05,):
        b.add("pit", tube("pst", [(FACE_X - .06, FOOT_Y + .02, s), (FACE_X - .02, .80, s + .01), (PIT_X0 + .01, FLOOR + .01, s + .02)], .012, m["pdark"], 7))


PED = ((.655, .950), (.985, .620))              # the pedestal's face: under the panel, down to the floor


def pedestal(b):
    m = b.m
    w, h = T.CON
    (x0, y0), (x1, y1) = PED
    ln = math.hypot(x1 - x0, y1 - y0)
    tilt = math.atan2(x1 - x0, y0 - y1)
    s = (at_s(310) + at_s(700)) / 2
    f = P.Face(D((x0 + x1) / 2, (y0 + y1) / 2, s), tilt)
    c = [f.p(u, v, .001) for u, v in ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2))]
    b.add("pit", o.quad(b, "pCon", c))
    fit(b, "pCon", f, w, h)
    b.add("pit", K.prism_side("ped", F, [(x0 - .002, y0 - .002), (x1 - .002, y1 - .002), (x1 + .004, FLOOR), (PIT_X0 + .01, FLOOR), (PIT_X0 - .03, FLOOR - .03), (x0 - .035, .72), (x0 - .06, y0 - .01)], s - w / 2, s + w / 2, m["pit"]))
    for q in (-1, 1):                            # edge rails, vents down its cheeks
        b.add("pit", S.tube("per", [f.p(q * (w / 2 - .001), -h / 2, .003), f.p(q * (w / 2 - .001), h / 2, .003)], .004, 4, m["pdark"], True))
        for i in range(5):
            x = .74 + .022 * i
            b.add("pit", box("pev", (x, .665, s + q * (w / 2 + .0005)), (.010, .10, .003), m["black"], 0, 0))
    # cable loom rising into the panel's back
    b.add("pit", *[tube("lom", [(x0 - .04, y0 - .03, s + q), (x0 - .045, y0 + .05, s + q * .9), (FACE_X - .07, y0 + .13, s + q * .7)], .008, m["black"], 5) for q in (-.07, -.045, -.02, .02, .05)])


def seats(b):
    """Two light seats: a padded pan and back in a tube frame on floor rails."""
    m = b.m
    w = SEAT_W
    for sd, nm in ((-1, "L"), (1, "R")):
        s = sd * SEAT_S
        b.pans[nm] = D(SEAT_X, SEAT_Y, s)
        A = lambda *q: b.add("pit", *q)          # noqa: E731
        back = lambda y: SEAT_X + .235 + (y - SEAT_Y) * .17          # noqa: E731
        A(shell("span", [(SEAT_X - .235, s - w * .44, s + w * .44, SEAT_Y - .075, SEAT_Y - .015), (SEAT_X - .20, s - w * .49, s + w * .49, SEAT_Y - .095, SEAT_Y + .002), (SEAT_X + .16, s - w * .49, s + w * .49, SEAT_Y - .105, SEAT_Y - .010), (SEAT_X + .235, s - w * .47, s + w * .47, SEAT_Y - .100, SEAT_Y - .012)], m["cloth"], .025))
        rows = [(SEAT_Y - .03, .47, .050), (SEAT_Y + .05, .49, .064), (SEAT_Y + .30, .49, .060), (SEAT_Y + .50, .46, .052), (SEAT_Y + .585, .40, .044), (SEAT_Y + .60, .34, .030)]
        seg = 14
        vs, fs = [], []
        for y, hw, th in rows:
            for i in range(seg):
                q = 2 * math.pi * i / seg
                e = 3.2
                cq, sq = math.cos(q), math.sin(q)
                k = (abs(cq) ** e + abs(sq) ** e) ** (-1 / e)
                vs.append(D(back(y) + .5 * th * k * sq, y, s + w * hw * k * cq))
        for j in range(len(rows) - 1):
            fs += [(j * seg + i, j * seg + (i + 1) % seg, (j + 1) * seg + (i + 1) % seg, (j + 1) * seg + i) for i in range(seg)]
        fs += [tuple(range(seg)), tuple(range((len(rows) - 1) * seg, len(rows) * seg))]
        bk = S.mesh_object("sback", vs, fs, m["cloth"], True)
        S.fix_normals(bk)
        bk.data.set_sharp_from_angle(angle=.8)
        A(bk)
        # head rest on two posts
        for q in (-.07, .07):
            A(tube("hrp", [(back(SEAT_Y + .56), SEAT_Y + .56, s + q), (back(SEAT_Y + .70), SEAT_Y + .70, s + q)], .009, m["pmetal"], 6))
        A(box("hrs", (back(SEAT_Y + .715), SEAT_Y + .715, s), (.062, .130, .225), m["cloth"], .022, -9))
        # frame: side tubes from the back down into the legs, runners on floor rails
        for q in (-w / 2 - .004, w / 2 + .004):
            A(tube("sfr", [(back(SEAT_Y + .52), SEAT_Y + .52, s + q), (back(SEAT_Y + .02), SEAT_Y + .02, s + q), (SEAT_X + .20, SEAT_Y - .085, s + q), (SEAT_X - .20, SEAT_Y - .085, s + q)], .012, m["pmetal"], 7))
            for x in (SEAT_X - .18, SEAT_X + .18):
                A(tube("slg", [(x, SEAT_Y - .085, s + q), (x + .015, FLOOR + .022, s + q * .93)], .011, m["pmetal"], 6))
            A(box("rail", (SEAT_X, FLOOR + .013, s + q * .93), (.60, .022, .034), m["pdark"], .003))
        # harness
        for q in (-1, 1):
            A(tube("sst", [(back(SEAT_Y + .56) - .034, SEAT_Y + .56, s + q * .07), (back(SEAT_Y + .30) - .040, SEAT_Y + .30, s + q * .085), (back(SEAT_Y + .06) - .044, SEAT_Y + .07, s + q * .13), (SEAT_X + .09, SEAT_Y + .010, s + q * .15)], .012, m["strap"], 4))
            A(tube("slb", [(SEAT_X + .17, SEAT_Y - .02, s + q * .205), (SEAT_X + .10, SEAT_Y + .010, s + q * .15), (SEAT_X + .02, SEAT_Y + .010, s + q * .05)], .012, m["strap"], 4))
        A(box("sbk", (SEAT_X + .02, SEAT_Y + .016, s), (.055, .014, .06), m["pmetal"], .004))


def overhead(b):
    """The levers on the ceiling behind the windscreen's arch: fuel flow, shut-off and rotor brake in their quadrant."""
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    top = lambda x: H.roof(x, .02, CORE)          # noqa: E731
    x0, x1 = 1.06, 1.36
    A(K.prism_side("ovq", F, [(x0, top(x0) + .02), (x0 + .02, top(x0) - .030), (x0 + .10, top(x0 + .1) - .052), (x1 - .08, top(x1) - .052), (x1, top(x1) - .015), (x1, top(x1) + .02)], -.060, .060, m["pdark"]))
    for i, (s, c, a) in enumerate(((-.036, "pred", 24), (0, "pyel", -6), (.036, "black", 34))):
        x = x0 + .15
        y = top(x) - .045
        q = math.radians(a)
        e = (x - math.sin(q) * .105, y - math.cos(q) * .105, s)
        A(box("ovs", (x, top(x) - .0535, s), (.16, .004, .008), m["black"]), tube("ovl", [(x, y, s), e], .0055, m["pmetal"], 6), S.uv_sphere("ovk", D(*e), .014, 10, 7, m[c]))
    # ceiling lamp, magnetic compass on the windscreen's post, inside mirror
    A(K.lathe("dom", [(.040, 0), (.036, .014), (.022, .024), (0, .027)], D(1.50, top(1.5) + .003, 0), F.dir(0, -1), m["lamp"], 12, caps=False))
    y = 1.60
    x = o.nose_x(0, y, 1.1) + .035
    A(box("cmp", (x + .045, y, 0), (.062, .062, .070), m["pdark"], .012), box("cmf", (x + .0775, y + .002, 0), (.004, .030, .048), m["pgrey"]), tube("cmb", [(x - .02, y + .012, 0), (x + .03, y, 0)], .008, m["pdark"], 6))


def sight(b):
    """The M397's lower half: the tube out of the roof and the gunner's binocular head before his face."""
    m = b.m
    s = -SEAT_S
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    e = P.eye_of(b.pans["L"])
    ex, ey, _ = F.inv(e)
    x, y = ex - .150, ey + .010                  # the eyepieces' ends, ahead of his eyes
    A(K.lathe("sgt", [(.085, -.02), (.085, .030), (.062, .040), (.058, .165)], D(1.330, 1.975, -.33), F.dir(-.35, -1), m["pdark"], 18, caps=False))
    A(tube("sga", [(1.275, 1.815, -.335), (1.215, 1.735, -.345), (1.130, 1.690, s), (x - .085, y + .055, s)], .040, m["pdark"], 14, [.055, .050, .043, .040]))
    A(shell("sgb", [(x - .150, s - .055, s + .055, y - .035, y + .045), (x - .130, s - .070, s + .070, y - .050, y + .062), (x - .055, s - .070, s + .070, y - .046, y + .058), (x - .035, s - .058, s + .058, y - .034, y + .040)], m["pdark"], .014))
    for q in (-.032, .032):
        A(K.lathe("sge", [(.021, -.035), (.021, -.008), (.027, .0), (.027, .012), (.019, .012), (.017, .002), (0, .002)], D(x - .012, y, s + q), F.dir(1, 0), m["rubber"], 14, caps=False), K.lathe("sgl", [(.017, .003), (0, .004)], D(x - .012, y, s + q), F.dir(1, 0), m["lens"], 12, caps=False))
    A(tube("sgc", [(x - .10, y - .045, s + .03), (x - .11, y - .13, s + .05), (.80, 1.10, -.36), (.66, 1.02, -.26)], .009, m["black"], 6))
    # his thumb-stick box on the wall side of the panel
    A(box("sgx", (.785, .905, -.400), (.070, .060, .085), m["pdark"], .008), tube("sgx2", [(.770, .880, -.400), (.745, FLOOR + .01, -.42)], .012, m["pdark"], 6), tube("sgx3", [(.795, .935, -.400), (.800, .985, -.400)], .009, m["black"], 7, [.007, .012]))


def small(b):
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    for sd, nm in ((-1, "L"), (1, "R")):
        wall = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        # door: map pocket, pull handle, release lever; the same handle on the rear door
        b.add("pdoor_" + nm, box("dpk", wall(1.36, .800, .018), (.40, .075, .030), m["pdark"], .006), tube("dhn", [wall(1.60, 1.196, -.004), wall(1.60, 1.196, .032), wall(1.72, 1.192, .032), wall(1.72, 1.192, -.004)], .008, m["pmetal"], 6), tube("dlv", [wall(1.78, 1.195, -.004), wall(1.78, 1.195, .022), wall(1.78, 1.110, .026)], .007, m["pred"], 6))
        b.add("rdoor_" + nm, tube("dhn", [wall(1.985, 1.155, -.004), wall(1.985, 1.155, .032), wall(2.10, 1.152, .032), wall(2.10, 1.152, -.004)], .008, m["pmetal"], 6), tube("dlv", [wall(1.93, 1.10, -.004), wall(1.93, 1.10, .022), wall(1.93, 1.02, .026)], .007, m["pred"], 6))
        # intercom box and lead on the post behind each pilot
        A(box("ics", wall(1.10, 1.705, .055), (.07, .05, .05), m["pdark"], .006))
        # pedal shafts and their bearings
        A(tube("psh", [(.735, FLOOR + .012, sd * (SEAT_S - .20)), (.735, FLOOR + .012, sd * (SEAT_S + .20))], .010, m["pdark"], 6))
    # the avionics boxes standing in the nose behind the solid cap
    A(shell("nbx", [(.170, -.215, .215, .745, .985), (.185, -.225, .225, .735, .995), (.400, -.225, .225, .705, .995), (.415, -.215, .215, .710, .985)], m["pgrey"], .012), box("nbl", (.29, 1.004, 0), (.20, .014, .40), m["pmetal"], .003))
    for s in (-.11, .11):
        A(tube("nbh", [(.417, .90, s - .04), (.438, .90, s - .04), (.438, .90, s + .04), (.417, .90, s + .04)], .005, m["pmetal"], 5), tube("nbc", [(.415, .80, s), (.47, .79, s), (.56, .88, s * .6), (FACE_X - .10, 1.05, s * .4)], .011, m["black"], 6))
    # extinguisher between the seats, first-aid pouch behind the port one
    e = (1.60, 0)
    A(tube("ext", [(e[0], FLOOR + .02, e[1]), (e[0], FLOOR + .30, e[1])], .045, m["pred"], 12), tube("exn", [(e[0], FLOOR + .30, e[1]), (e[0], FLOOR + .36, e[1])], .015, m["pmetal"], 6), tube("exl", [(e[0], FLOOR + .355, e[1]), (e[0] - .045, FLOOR + .372, e[1])], .008, m["pdark"], 5), box("exb", (e[0], FLOOR + .16, e[1]), (.096, .022, .096), m["pmetal"], .004))


# --- the back -----------------------------------------------------------------------------------------------
def bulkhead(b):
    """The wall behind the bench: grey padding to the shape of the hull, a firewall hatch in its middle."""
    sd = [(y, q) for y, q in CORE.side(CAB_X1, 40)]
    x = CAB_X1 - .008
    for sg in (1, -1):
        pts = [(y, 0.0) for y in (sd[0][0],)] + [p for p in sd if p[1] > 1e-4] + [(sd[-1][0], 0.0)]
        ob = S.mesh_object("wall", [D(x, y, sg * q) for y, q in pts], [tuple(range(len(pts)))], b.m["skin"], False)
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            y, q = pts[l.vertex_index]
            uvl.data[l.index].uv = b.atlas.uv("quilt", min(q / .72, 1) * .6, min((y - FLOOR) / 1.25, 1) * .6)
        if ob.data.polygons[0].normal.y < 0:
            ob.data.flip_normals()
        b.add("cabin", ob)
    b.add("cabin", o.band(CORE, 1.845, .045, .020, b.m["quiltc"], 14, 1.30))


def bench(b):
    """Three-man bench: one cushion, one back, tube frame; a node of its own, out of the way of the door guns."""
    m = b.m
    y, x0, x1 = BENCH_Y, BENCH_X - .235, BENCH_X + .20
    A = lambda *q: b.add("bench", *q)          # noqa: E731
    w = .615
    for i, s in enumerate(BENCH_S):
        hw = w / 3 - .004
        A(shell("bcu", [(x0, s - hw + .01, s + hw - .01, y - .070, y - .012), (x0 + .03, s - hw, s + hw, y - .085, y), (x1 - .02, s - hw, s + hw, y - .085, y - .006), (x1, s - hw + .01, s + hw - .01, y - .080, y - .014)], m["cloth"], .022))
        xb = CAB_X1 - .045
        A(shell("bbk", [(xb - .030, s - hw + .012, s + hw - .012, y + .02, y + .56), (xb - .018, s - hw, s + hw, y + .005, y + .575), (xb + .015, s - hw, s + hw, y + .005, y + .575)], m["cloth"], .025))
        for q in (-.16, .16):                    # lap straps lying on the cushion
            A(tube("bst", [(x1 - .02, y - .004, s + q * 1.05), (BENCH_X + .02, y + .006, s + q * .55), (BENCH_X - .02, y + .006, s + q * .15)], .011, m["strap"], 4))
        A(box("bbu", (BENCH_X - .02, y + .010, s), (.05, .012, .055), m["pmetal"], .003))
    A(tube("bfr", [(x0 + .02, y - .092, -w), (x0 + .02, y - .092, w)], .013, m["pmetal"], 7), tube("bfr2", [(x1 - .04, y - .092, -w), (x1 - .04, y - .092, w)], .013, m["pmetal"], 7))
    for s in (-w + .03, -.21, .21, w - .03):
        A(tube("blg", [(x0 + .10, y - .092, s), (x0 + .12, FLOOR + .004, s)], .011, m["pmetal"], 6), tube("blh", [(x0 + .02, y - .092, s), (x1 + .10, y - .092, s)], .011, m["pmetal"], 6), tube("blk", [(x1 - .04, y - .092, s), (x1 - .02, FLOOR + .004, s)], .011, m["pmetal"], 6))


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(0, FLOOR).z
    spec = {"cyclic_at": ((0, y + .36, fl + .01), (0, y + .36, z + .25)), "collective_at": ((-.262, y - .10, z - .06), (-.262, y + .22, z + .10)), "pedals_at": (.125, y + .625, fl + .16)}
    b.rig = C.deck("Gz", root, b.m, (("Gz_Pilot_L", b.pans["L"]), ("Gz_Pilot_R", b.pans["R"])), spec, russian=False)


# --- the door guns --------------------------------------------------------------------------------------------
GUN_AT = (2.170, 1.330, .800)                  # the pintle's head
MAN_Y = .490                                   # where the men's boots would hang with their thighs level


def old_glb(name, commit, path):
    p = "/tmp/heli_old/" + name
    if not os.path.exists(p):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "wb") as f:
            f.write(subprocess.check_output(["git", "-C", os.path.dirname(os.path.abspath(__file__)), "show", commit + ":" + path]))
    return p


def _bring(path, keep):
    """Import a glb and keep only the objects `keep` accepts, with all below them."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [q for q in bpy.data.objects if q not in before]
    top = [q for q in new if keep(q)]
    for q in top:
        S.parent_keep(q, None)
    stay = set(top)
    for q in top:
        stay |= set(q.children_recursive)
    for q in new:
        if q not in stay:
            bpy.data.objects.remove(q, do_unlink=True)
        elif q.animation_data:
            q.animation_data_clear()
    for act in list(bpy.data.actions):
        if act.users == 0:
            bpy.data.actions.remove(act)
    return {q.name.split(".0")[0]: q for q in top}


def knees_up(rig, sd, a):
    """Tip a seated man's thighs up by `a`, shins staying as they were, and make that his resting pose."""
    bpy.context.view_layer.update()
    inv = rig.matrix_world.inverted()
    for lr in "LR":
        for bone, q in (("Thigh.", -a), ("Shin.", a)):
            pb = rig.pose.bones[bone + lr]
            h = rig.matrix_world @ pb.head
            m = Matrix.Translation(h) @ Matrix.Rotation(q * sd, 4, 'Y') @ Matrix.Translation(-h)
            pb.matrix = inv @ m @ rig.matrix_world @ pb.matrix
            bpy.context.view_layer.update()
    for ob in rig.children:
        if ob.type != 'MESH':
            continue
        old = next(md for md in ob.modifiers if md.type == 'ARMATURE')
        new = ob.modifiers.new("Rig", 'ARMATURE')
        new.object = rig
        with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob]):
            bpy.ops.object.modifier_apply(modifier=old.name)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='POSE')
    bpy.ops.pose.armature_apply(selected=False)
    bpy.ops.object.mode_set(mode='OBJECT')


def guns(b, root):
    """Two MAG 58 on pintles in the rear doorways, the gunners back to back on a low seat, boots on the
    sill. Guns: the ones made for the first Gazelle (git 6ce66ef). Gunners: the Huey's rigged men."""
    m = b.m
    grp = b.gun_root = S.empty("Gz_DoorGuns", (0, 0, 0), root, .3)
    mags = _bring(old_glb("gazelle.glb", "6ce66ef", "models/gazelle.glb"), lambda q: q.name in ("DoorGun_Mount_L", "DoorGun_Mount_R"))
    men = _bring(old_glb("uh1b.glb", "5bfd1e3", "models/uh1b.glb"), lambda q: q.name.startswith("DoorGunner_Rig_") and q.type != 'MESH')
    huey = {}
    gx, gy, gs = GUN_AT
    b.mounts = {}
    for nm, sd in (("L", -1), ("R", 1)):
        q = mags["DoorGun_Mount_" + nm]
        q.location = q.location + D(gx, gy, sd * gs) - Vector((sd * .74, .54, 1.10))
        K.drop_faces(q, lambda f, n: True)          # its own post stood on a wider floor: ours is built below
        r = men["DoorGunner_Rig_" + nm]
        # the Huey gun's pintle stood at (1.12, 1.00, 1.575): the same man, moved over to this gun
        r.location = r.location + Vector((D(gx, 0, sd * gs).x - sd * 1.12, D(gx, 0).y - 1.00, MAN_Y - .722))
        for t in (q, r):
            S.parent_keep(t, grp)
        knees_up(r, sd, math.radians(24))
        huey[nm] = r
        A = lambda *z: b.add("dgun", *z)          # noqa: E731
        # pintle post: a clamp on the sill and a brace to the floor
        sill = CORE.half(gx, FLOOR + .02)
        A(tube("dgp", [(gx, FLOOR + .012, sd * (sill - .07)), (gx, FLOOR + .10, sd * (sill - .04)), (gx, gy - .20, sd * (gs - .005)), (gx, gy - .06, sd * gs)], .021, m["gunm"], 10))
        A(box("dgb", (gx, FLOOR + .012, sd * (sill - .075)), (.16, .016, .13), m["gunm"], .004), tube("dgs", [(gx + .16, FLOOR + .012, sd * (sill - .10)), (gx, gy - .26, sd * (gs - .015))], .012, m["gunm"], 7))
        A(K.lathe("dgh", [(.030, -.09), (.030, -.04), (.024, -.035)], D(gx, gy, sd * gs), F.dir(0, 1), m["gunm"], 12, caps=False))
        # ammunition boxes stacked behind the seat
        for k in range(2):
            c = (2.470, FLOOR + .10 + .195 * k, sd * .40)
            A(box("amm", c, (.155, .19, .30), m["olive"], .006), box("aml", (c[0], c[1] + .095, c[2]), (.162, .010, .306), m["strap"], .003))
    # the seat: two pans back to back round one canvas back
    hx = F.inv(huey["R"].matrix_world.translation)[0]
    man = next(q for q in huey["R"].children if q.type == 'MESH')
    at = [man.matrix_world @ v.co for v in man.data.vertices]
    mid = huey["R"].matrix_world.translation.y
    low = min(q.z for q in at if abs(q.y - mid) < .08 and q.x < .40)          # between his legs
    print("GUNNER sits at", round(low, 3), "boots", round(min(q.z for q in at), 3), "out to", round(max(q.x for q in at), 3))
    py = low + .012
    for sd in (1, -1):
        b.add("dgun", shell("dsp", [(hx - .21, sd * .355 - .175, sd * .355 + .175, py - .055, py - .004), (hx - .19, sd * .355 - .19, sd * .355 + .19, py - .060, py), (hx + .19, sd * .355 - .19, sd * .355 + .19, py - .060, py), (hx + .21, sd * .355 - .175, sd * .355 + .175, py - .055, py - .004)], m["cloth"], .015))
        b.add("dgun", box("dsb", (hx, py + .28, sd * .150), (.40, .46, .040), m["cloth"], .012))
        for x in (hx - .17, hx + .17):
            b.add("dgun", tube("dsl", [(x, py - .06, sd * .50), (x, FLOOR + .004, sd * .50)], .012, m["pmetal"], 6), tube("dsk", [(x, py - .06, sd * .15), (x, FLOOR + .004, sd * .15)], .012, m["pmetal"], 6), tube("dsu", [(x, py - .06, sd * .13), (x, py + .50, sd * .13)], .011, m["pmetal"], 6))
    bpy.context.view_layer.update()
    for nm in "LR":
        b.mounts[nm] = bpy.data.objects["DoorGun_Pitch_" + nm].matrix_world.translation.copy()

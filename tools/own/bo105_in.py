"""The Bo 105 PAH-1's inside after photos of a real one: one narrow panel standing on the console with the pilot's
flying instruments on a wing to starboard, two seats, the gunner's sight hanging from the roof in front of the port
seat with his control arm beside it, the missile electronics behind.

What the full cockpit replaces (panel, hood, console, overhead) is the node Bo_PitPanel."""
import math

import bpy
from mathutils import Vector

import bo105_hull as H
import bo105_paint as T
import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
from bo105_hull import CAB_X1, CORE, D, F, FLOOR, box, o, shell, tube

SEAT_X, SEAT_Y, SEAT_S, SEAT_W = 1.430, .935, .415, .420
FACE_X, FOOT_Y, TILT = .660, .985, 6.0          # the panel's face, its foot, how far it leans back
PANEL_S0 = -.185                                 # its port edge
QUILT_X, PIT_X0 = 1.52, .17
CON_W = .165                                     # half the console


def build(b, root):
    o.lining(b, ("body", "pdoor_L", "pdoor_R", "sdoor_L", "sdoor_R"), CORE, QUILT_X, CAB_X1, .42)
    b.pans, b.live = {}, []
    floor(b)
    panel(b)
    console(b)
    overhead(b)
    seats(b)
    sight(b)
    small(b)
    cabin(b)
    crew(b, root)


def fit(b, region, f, w, h, node="panel"):
    """Knobs, switches and dial rims standing on a painted panel."""
    a, m = b.atlas, b.m
    o.bezels(b, node, region, f, w, h)
    for u, v, r_, hh in a.knobs.get(region, []):
        b.add(node, K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], f.p(u - w / 2, v - h / 2), f.n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in a.toggles.get(region, []):
        b.add(node, S.tube("tg", [f.p(u - w / 2, v - h / 2), f.p(u - w / 2, v - h / 2 + .004, .018)], .003, 4, m["pmetal"], True))


def floor(b):
    m = b.m
    wall = lambda x: CORE.half(x, FLOOR + .004) + .012          # noqa: E731
    o.deck(b, "pit", PIT_X0 + .03, QUILT_X, FLOOR + .003, .22, 4, wall, "floor")
    o.deck(b, "cabin", QUILT_X, CAB_X1, FLOOR + .003, .43, 4, wall, "floor")
    del m


def slab_on(b, node, f, pts, depth, mat, name="pbd", shrink=1.0):
    """A solid behind a panel face: outline pts at the face, running `depth` in behind it."""
    n = len(pts)
    vs = [f.p(u, v, .0) for u, v in pts] + [f.p(u * shrink, v * shrink, -depth) for u, v in pts]
    ob = S.mesh_object(name, vs, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n)), tuple(range(n))], mat, False)
    S.fix_normals(ob)
    b.add(node, ob)


def panel(b):
    m = b.m
    w, h = T.PANEL
    t = math.radians(TILT)
    f = b.panel_face = P.Face(D(FACE_X - math.sin(t) * h / 2, FOOT_Y + h / 2 * math.cos(t), PANEL_S0 + w / 2), t)
    pts = [(u - w / 2, v - h / 2) for u, v in T.OUTLINE]
    b.add("panel", o.face_poly(b, "pMain", f, w, h, pts, .002))
    slab_on(b, "panel", f, pts, .115, m["pdark"])
    fit(b, "pMain", f, w, h)
    b.live.append(("pMain", f, w, h))
    # hood: a leather-grained lip along the top, deep over the starboard wing
    lip = [(-w / 2 - .003, -.02, .02), (-w / 2 - .004, h / 2 - .06, .075), (-w / 2 - .003, h / 2 - .016, .105), (-w / 2 + .014, h / 2 + .002, .125), (.02, h / 2 + .003, .145), (w / 2 - .038, h / 2 + .002, .165), (w / 2 - .012, h / 2 - .014, .175),
           (w / 2 + .003, h / 2 - .036, .175), (w / 2 + .006, h / 2 - .080, .160), (w / 2 + .006, .060, .085), (w / 2 + .003, .010, .03)]
    n = len(lip)
    vs = []
    for e in (0, .009):          # the inside, the outside
        for back in (True, False):
            vs += [f.p(u + (e if u > 0 else -e), v + (e if v > .2 else 0), -.115 if back else d) for u, v, d in lip]
    fs = []
    for i in range(n - 1):
        fs += [(i, i + 1, n + i + 1, n + i), (2 * n + i, 3 * n + i, 3 * n + i + 1, 2 * n + i + 1), (n + i, n + i + 1, 3 * n + i + 1, 3 * n + i), (i, 2 * n + i, 2 * n + i + 1, i + 1)]
    fs += [(0, n, 3 * n, 2 * n), (n - 1, 3 * n - 1, 4 * n - 1, 2 * n - 1)]
    hd = S.mesh_object("hood", vs, fs, m["hood"], True)
    S.fix_normals(hd)
    hd.data.set_sharp_from_angle(angle=.9)
    b.add("panel", S.tube("hdr", [f.p(u + (.0045 if u > 0 else -.0045), v + (.0045 if v > .2 else 0), d) for u, v, d in lip], .0075, 6, m["hood"], True))          # its rolled edge
    b.add("panel", hd)
    # visor round the horizon
    u0, v0, r = .185 - w / 2, .400 - h / 2, .056
    vis = [f.p(u0 - r, v0 - .035, .0), f.p(u0 - r, v0 + r, .0), f.p(u0 + r, v0 + r, .0), f.p(u0 + r, v0 - .035, .0), f.p(u0 - r, v0 + .010, .050), f.p(u0 - r, v0 + r, .062), f.p(u0 + r, v0 + r, .062), f.p(u0 + r, v0 + .010, .050)]
    vo = S.mesh_object("visor", vis, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6)], m["pdark"], False)
    S.solidify(vo, .003)
    S.apply_mods(vo)
    b.add("panel", vo)
    # a stay from the wing's lower corner to the console
    b.add("panel", S.tube("sty", [f.p(.190 - w / 2, .235 - h / 2, -.03), f.p(.190 - w / 2, .02 - h / 2, -.02)], .010, 7, m["pdark"], True))


def console(b):
    """Two decks: the switch panels right behind the instruments, then the radios, lower, between the seats."""
    m = b.m
    (w1, h1), (w2, h2) = T.DECK1, T.DECK2
    b.decks = []
    for region, (w, h), (x0, y0), (x1, y1) in (("pDeck1", T.DECK1, (.668, .985), (.948, .950)), ("pDeck2", T.DECK2, (.960, .925), (1.440, .900))):
        tilt = math.atan2(x1 - x0, y0 - y1)
        f = P.Face(D((x0 + x1) / 2, (y0 + y1) / 2, 0), tilt)
        b.decks.append(f)
        b.add("panel", o.quad(b, region, [f.p(-w / 2, -h / 2, .001), f.p(w / 2, -h / 2, .001), f.p(w / 2, h / 2, .001), f.p(-w / 2, h / 2, .001)]))
        fit(b, region, f, w, h)
        b.add("panel", K.prism_side("con", F, [(x0, y0 - .001), (x1, y1 - .001), (x1 + .006, FLOOR + .002), (x0 - (.10 if region == "pDeck1" else 0), FLOOR + .002), (x0 - (.075 if region == "pDeck1" else 0), y0 - .02)], -CON_W, CON_W, m["pit"]))
        for q in (-1, 1):          # screws along its edges
            for i in range(9):
                v = -h / 2 + h * (i + .5) / 9
                b.add("panel", K.lathe("csc", [(.0045, 0), (.0045, .0025), (0, .003)], D(*F.inv(f.p(0, v))[:2], 0) + Vector((q * CON_W, 0, -.018)), F.dir(0, 0, q), m["pmetal"], 6, smooth=False, caps=False))


def overhead(b):
    """The two red emergency fuel shut-off levers and the rotor brake on the ceiling, lamp, compass on the post."""
    m = b.m
    A = lambda *q: b.add("panel", *q)          # noqa: E731
    top = lambda x, s=0.0: H.roof(x, s, CORE)          # noqa: E731
    x0, x1 = 1.12, 1.60
    A(K.prism_side("ovq", F, [(x0, top(x0) + .02), (x0 + .02, top(x0) - .030), (x0 + .08, top(x0 + .1) - .050), (x1 - .06, top(x1) - .050), (x1, top(x1) - .012), (x1, top(x1) + .02)], -.115, .115, m["pdark"]))
    for s, c, a in ((-.045, "pred", 28), (.045, "pred", 28), (.0, "black", 40)):
        x = x0 + .15
        y = top(x) - .045
        q = math.radians(a)
        e = (x - math.sin(q) * .085, y - math.cos(q) * .085, s)
        A(tube("ovl", [(x, y, s), e], .0055, m["pmetal"], 6), S.uv_sphere("ovk", D(*e), .016, 10, 7, m[c]))
    for i in range(4):          # rows of breakers
        for j in range(9):
            A(K.lathe("cbk", [(.0055, 0), (.0055, .010), (0, .011)], D(1.345 + .045 * i, top(1.4) - .050 + .004, -.088 + .022 * j), F.dir(0, -1), m["black"], 6, smooth=False, caps=False))
    y = 1.700
    x = o.nose_x(0, y, 1.25) + .045
    A(box("cmp", (x + .040, y, 0), (.060, .060, .066), m["pdark"], .012), box("cmf", (x + .0715, y + .002, 0), (.004, .030, .046), m["pgrey"]), tube("cmb", [(x - .045, y + .016, 0), (x + .03, y, 0)], .008, m["pdark"], 6))


def seats(b):
    """Two seats: sheet pans, thick cushions, high armoured backs with a head rest."""
    m = b.m
    w = SEAT_W
    for sd, nm in ((-1, "L"), (1, "R")):
        s = sd * SEAT_S
        b.pans[nm] = D(SEAT_X, SEAT_Y, s)
        A = lambda *q: b.add("pit", *q)          # noqa: E731
        back = lambda y: SEAT_X + .175 + (y - SEAT_Y) * .13          # noqa: E731
        A(shell("span", [(SEAT_X - .235, s - w * .44, s + w * .44, SEAT_Y - .080, SEAT_Y - .015), (SEAT_X - .20, s - w * .49, s + w * .49, SEAT_Y - .100, SEAT_Y + .002), (SEAT_X + .16, s - w * .49, s + w * .49, SEAT_Y - .110, SEAT_Y - .010), (SEAT_X + .225, s - w * .47, s + w * .47, SEAT_Y - .105, SEAT_Y - .012)], m["cloth"], .030))
        # the bucket under it, tapering to its floor rails
        A(shell("sbkt", [(SEAT_X - .18, s - .17, s + .17, FLOOR + .03, SEAT_Y - .10), (SEAT_X + .20, s - .18, s + .18, FLOOR + .03, SEAT_Y - .10)], m["pgrey"], .02))
        rows = [(SEAT_Y - .03, .46, .060), (SEAT_Y + .06, .48, .074), (SEAT_Y + .32, .48, .070), (SEAT_Y + .52, .44, .060), (SEAT_Y + .60, .36, .048), (SEAT_Y + .615, .30, .034)]
        for mat, off, grow in ((m["cloth"], 0, 1.0), (m["pgrey"], .045, 1.07)):          # cushion, and the shell behind it
            seg = 14
            vs, fs = [], []
            for y, hw, th in rows:
                for i in range(seg):
                    q = 2 * math.pi * i / seg
                    cq, sq = math.cos(q), math.sin(q)
                    k = (abs(cq) ** 3.4 + abs(sq) ** 3.4) ** (-1 / 3.4)
                    vs.append(D(back(y) + off + .5 * th * (.6 if off else 1) * k * sq, y - (.02 if off else 0) + (.02 if off and y > SEAT_Y + .5 else 0), s + w * hw * grow * k * cq))
            for j in range(len(rows) - 1):
                fs += [(j * seg + i, j * seg + (i + 1) % seg, (j + 1) * seg + (i + 1) % seg, (j + 1) * seg + i) for i in range(seg)]
            fs += [tuple(range(seg)), tuple(range((len(rows) - 1) * seg, len(rows) * seg))]
            bk = S.mesh_object("sback", vs, fs, mat, True)
            S.fix_normals(bk)
            bk.data.set_sharp_from_angle(angle=.8)
            A(bk)
        for q in (-.07, .07):
            A(tube("hrp", [(back(SEAT_Y + .55) + .02, SEAT_Y + .55, s + q), (back(SEAT_Y + .69) + .02, SEAT_Y + .69, s + q)], .009, m["pmetal"], 6))
        A(box("hrs", (back(SEAT_Y + .700), SEAT_Y + .700, s), (.058, .150, .220), m["cloth"], .022, -9))
        for q in (-w / 2 + .02, w / 2 - .02):
            A(box("rail", (SEAT_X, FLOOR + .016, s + q), (.62, .026, .036), m["pmetal"], .003))
        for q in (-1, 1):          # harness
            A(tube("sst", [(back(SEAT_Y + .57) - .038, SEAT_Y + .57, s + q * .07), (back(SEAT_Y + .30) - .043, SEAT_Y + .30, s + q * .085), (back(SEAT_Y + .06) - .046, SEAT_Y + .07, s + q * .13), (SEAT_X + .09, SEAT_Y + .010, s + q * .15)], .012, m["strap"], 4))
            A(tube("slb", [(SEAT_X + .17, SEAT_Y - .02, s + q * .200), (SEAT_X + .10, SEAT_Y + .010, s + q * .15), (SEAT_X + .02, SEAT_Y + .010, s + q * .05)], .012, m["strap"], 4))
        A(box("sbk", (SEAT_X + .02, SEAT_Y + .016, s), (.055, .014, .06), m["pmetal"], .004))


def sight(b):
    """The APX M397 below the roof: a broad black housing coming down in front of the gunner, binocular eyepieces with
    their forehead pad; and the armrest with his steering stick, over the console's port edge."""
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    s, e = -.395, -.410          # the housing's middle, the eyepieces'
    top = H.roof(1.15, s, CORE) + .022
    A(shell("sgh", [(.960, s - .068, s + .070, 1.692, 1.785), (.985, s - .080, s + .088, 1.665, 1.815), (1.060, s - .090, s + .094, 1.648, 1.858), (1.110, s - .090, s + .094, 1.648, top), (1.160, s - .090, s + .094, 1.648, top), (1.192, s - .078, s + .084, 1.668, top - .015)], m["pdark"], .032))
    A(shell("sgf", [(1.188, e - .072, e + .072, 1.690, 1.830), (1.208, e - .066, e + .066, 1.695, 1.825)], m["black"], .02))
    for q in (-.033, .033):
        A(K.lathe("sgy", [(.025, -.02), (.025, .020), (.030, .026), (.030, .044), (.022, .046), (.020, .030), (0, .030)], D(1.203, 1.735, e + q), F.dir(1, 0), m["rubber"], 16, caps=False), K.lathe("sgz", [(.020, .031), (0, .035)], D(1.203, 1.735, e + q), F.dir(1, 0), m["lens"], 14, caps=False))
    A(tube("sgp", [(1.225, 1.800, e - .070), (1.243, 1.806, e - .030), (1.243, 1.806, e + .030), (1.225, 1.800, e + .070)], .014, m["rubber"], 8))
    for q in (-1, 1):          # grab handles, focus knobs
        k = .092 if q > 0 else .088
        A(tube("sgg", [(1.110, 1.790, s + q * k), (1.110, 1.782, s + q * (k + .024)), (1.110, 1.700, s + q * (k + .024)), (1.110, 1.690, s + q * k)], .009, m["black"], 7))
        A(K.lathe("sgk", [(.016, -.006), (.015, .014), (0, .015)], D(1.035, 1.715, s + q * k), F.dir(0, 0, q), m["pgrey"], 12, caps=False))
    A(box("sgd", (1.189, 1.658, s), (.012, .024, .120), m["pgrey"], .003))
    # its lead runs down the door post to the floor
    w = lambda x, y: -(CORE.half(x, y) - .022)          # noqa: E731
    A(tube("sgc", [(1.000, 1.690, s - .070), (.965, 1.640, w(.965, 1.640) + .02), (.945, 1.560, w(.945, 1.56)), (.935, 1.40, w(.935, 1.40)), (.930, 1.15, w(.930, 1.15)), (.930, .85, w(.930, .85))], .010, m["black"], 6))
    # the control arm
    q0, q1 = -.212, -.107
    A(shell("arb", [(1.000, q0 + .010, q1 - .010, 1.030, 1.110), (1.015, q0, q1, 1.010, 1.122), (1.130, q0, q1, 1.006, 1.128), (1.440, q0 + .012, q1 - .012, 1.050, 1.118), (1.460, q0 + .020, q1 - .020, 1.060, 1.110)], m["pdark"], .010))
    A(shell("arp", [(1.150, q0 + .004, q1 - .004, 1.118, 1.142), (1.180, q0 - .004, q1 + .004, 1.114, 1.158), (1.420, q0 + .002, q1 - .002, 1.108, 1.150), (1.450, q0 + .012, q1 - .012, 1.104, 1.134)], m["cloth"], .016))
    c = (q0 + q1) / 2
    A(K.lathe("ars", [(.022, 0), (.020, .008), (.008, .012), (.0085, .016), (.0105, .022), (.0105, .088), (.009, .092), (0, .093)], D(1.065, 1.124, c - .010), F.dir(.10, 1).normalized(), m["black"], 14, caps=False))
    A(S.tube("art", [D(1.030, 1.120, c + .030), D(1.026, 1.142, c + .030)], .0035, 6, m["pmetal"], True), K.lathe("ark", [(.010, 0), (.009, .016), (0, .016)], D(1.110, 1.126, c + .030), UPV, m["black"], 10, caps=False))
    for x, y in ((1.32, .900), (1.10, .915)):
        A(tube("arl", [(x, y, c), (x, 1.055, c)], .012, m["pmetal"], 8))


UPV = F.dir(0, 1)


def small(b):
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    for sd, nm in ((-1, "L"), (1, "R")):
        wall = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        b.add("pdoor_" + nm, box("dpk", wall(1.28, .885, .018), (.36, .150, .030), m["pdark"], .006), tube("dhn", [wall(1.24, 1.060, -.004), wall(1.24, 1.060, .032), wall(1.38, 1.060, .032), wall(1.38, 1.060, -.004)], .008, m["pmetal"], 6), tube("dlv", [wall(1.455, 1.050, -.004), wall(1.455, 1.050, .022), wall(1.455, .970, .026)], .007, m["pred"], 6))
        b.add("sdoor_" + nm, tube("dhn", [wall(1.60, 1.330, -.004), wall(1.60, 1.330, .032), wall(1.60, 1.200, .032), wall(1.60, 1.200, -.004)], .008, m["pmetal"], 6), tube("dlv", [wall(1.985, 1.300, -.004), wall(1.985, 1.300, .022), wall(1.920, 1.300, .026)], .007, m["pred"], 6))
        # extinguishers in the lower windows, air hoses up to the windscreen, pedal bearings
        e = (.735, .800, sd * .600)
        A(tube("ext", [(e[0], FLOOR + .035, e[2]), (e[0] - .02, .925, e[2])], .042, m["pred"], 12), tube("exn", [(e[0] - .02, .925, e[2]), (e[0] - .024, .965, e[2])], .015, m["pmetal"], 6), box("exb", (e[0] - .012, .800, e[2]), (.095, .024, .095), m["pmetal"], .004))
        hs = [(.560, FLOOR + .01, sd * .30), (.470, .84, sd * .345), (.405, 1.02, sd * .380), (.385, 1.130, sd * .400)]
        A(tube("hos", hs, .034, m["black"], 10, [.034, .030, .030, .036]))
        for i in range(7):
            q = i / 7 * 2
            j = min(int(q), 1)
            u = Vector(hs[j]).lerp(Vector(hs[j + 1]), q - j)
            A(K.lathe("hor", [(.031, -.006), (.037, 0), (.031, .006)], D(*u), D(*hs[j + 1]) - D(*hs[j]), m["black"], 10, caps=False))
        A(tube("psh", [(.735, FLOOR + .014, sd * (SEAT_S - .19)), (.735, FLOOR + .014, sd * (SEAT_S + .15))], .012, m["pdark"], 6))
        # jettison ball on the door post, intercom box behind
        A(S.uv_sphere("jet", D(*wall(.955, 1.46, .030)), .015, 10, 7, m["pred"]), tube("jea", [wall(.955, 1.46, .028), wall(.975, 1.38, .012), wall(.990, 1.30, .0)], .007, m["pmetal"], 6))


def cabin(b):
    """The back: bulkhead, and the missile system's boxes in their rack."""
    m = b.m
    sd = [(y, q) for y, q in CORE.side(CAB_X1, 40)]
    x = CAB_X1 - .008
    for sg in (1, -1):
        pts = [(sd[0][0], 0.0)] + [p for p in sd if p[1] > 1e-4] + [(sd[-1][0], 0.0)]
        ob = S.mesh_object("wall", [D(x, y, sg * q) for y, q in pts], [tuple(range(len(pts)))], m["skin"], False)
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            y, q = pts[l.vertex_index]
            uvl.data[l.index].uv = b.atlas.uv("quilt", min(q / .76, 1) * .6, min((y - FLOOR) / 1.32, 1) * .6)
        if ob.data.polygons[0].normal.y < 0:
            ob.data.flip_normals()
        b.add("cabin", ob)
    b.add("cabin", o.band(CORE, 1.535, .045, .020, m["quiltc"], 14, 1.30), o.band(CORE, 2.185, .045, .020, m["quiltc"], 14, 1.30))
    A = lambda *q: b.add("cabin", *q)          # noqa: E731
    # rack: four posts, two shelves, the boxes with their handles and leads
    for u in (1.98, 2.44):
        for s in (-.50, .50):
            A(box("rpo", (u, FLOOR + .36, s), (.026, .72, .026), m["pmetal"], .003))
    for y in (FLOOR + .10, FLOOR + .42):
        A(box("rsh", (2.21, y, 0), (.50, .012, 1.04), m["pmetal"], .002))
    for y, h, bx in ((FLOOR + .106, .25, ((-.34, .28, "pdark"), (.0, .30, "pgrey"), (.33, .26, "pdark"))), (FLOOR + .426, .22, ((-.30, .34, "pgrey"), (.11, .36, "pdark"), (.41, .16, "pgrey")))):
        for s, w, c in bx:
            A(box("rbx", (2.22, y + h / 2, s), (.42, h, w), m[c], .010))
            A(tube("rhn", [(2.010, y + h * .45, s - .05), (1.985, y + h * .45, s - .05), (1.985, y + h * .45, s + .05), (2.010, y + h * .45, s + .05)], .006, m["pmetal"], 5))
            for q in (-.3, .3):
                A(K.lathe("rcn", [(.017, 0), (.017, .022), (.013, .026), (0, .026)], D(2.010, y + h * .78, s + w * q), F.dir(-1, 0), m["pmetal"], 10, caps=False), tube("rcb", [(1.986, y + h * .78, s + w * q), (1.955, y + h * .70, s + w * q * .8), (1.965, y + .01, s + w * q * .6), (2.0, y - .01, s + w * q * .5)], .009, m["black"], 5))


def stick(name, base, grip, dark, metal, red=None):
    """The Bo 105's cyclic: a grey pipe up from the floor in front of the seat, bent over like a shepherd's crook, a
    black pistol grip on its end."""
    base, grip = Vector(base), Vector(grip)
    up = Vector((0, .12, 1)).normalized()
    fwd = Vector((0, 1, -.12)).normalized()
    side = Vector((1, 0, 0))
    low = grip - up * .060
    p = [base, base + Vector((0, .02, .10)), base + Vector((0, .055, .22)), Vector((base.x, base.y + .060, low.z - .070)), Vector((base.x, base.y + .040, low.z - .022)), Vector((base.x, (base.y + low.y) / 2 + .012, low.z - .002)), low + Vector((0, .010, -.004))]
    grey = S.material("BO_StickPipe", (.20, .23, .23), .45, .3)
    parts = [C.limb(name + "_Boot", [(base, .055), (base + Vector((0, .006, .04)), .040), (base + Vector((0, .014, .075)), .022)], dark), C.limb(name + "_Tube", [(q, .0145) for q in p], grey, 10),
             C.limb(name + "_Nut", [(p[-2].lerp(p[-1], .55), .020), (p[-1], .020)], metal), C.limb(name + "_Grip", [(low - up * .012, .024), (low, .021), (grip - up * .01, .020), (grip + up * .05, .021), (grip + up * .080, .027)], dark),
             C.block(name + "_Head", grip + up * .092 - fwd * .004, (.050, .046, .034), (side, fwd, up), dark), C.block(name + "_Trigger", grip + up * .040 + fwd * .024, (.012, .016, .034), (side, fwd, up), dark),
             C.limb(name + "_Hat", [(grip + up * .104, .009), (grip + up * .120 - fwd * .004, .011)], dark, 8)]
    for u, v in ((-.018, .100), (.014, .052), (.012, -.030)):
        c = grip + up * v + side * u - fwd * .021
        parts.append(C.limb(name + "_Btn%d" % (v * 1000), [(c + fwd * .004, .0065), (c - fwd * .006, .006)], red or metal, 8))
    return C.join(name, parts), base


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(0, FLOOR).z
    spec = {"cyclic_at": ((.018, y + .335, fl + .010), (.018, y + .315, z + .235)), "collective_at": ((-.232, y - .12, z - .145), (-.232, y + .20, z + .035)), "pedals_at": (.115, y + .625, fl + .16)}
    keep = C.build_cyclic
    C.build_cyclic = stick
    try:
        b.rig = C.deck("Bo", root, b.m, (("Bo_Pilot_L", b.pans["L"]), ("Bo_Pilot_R", b.pans["R"])), spec, russian=False)
    finally:
        C.build_cyclic = keep
    for q in bpy.data.objects:
        if q.name.startswith("Bo_Pilot"):
            q.hide_render = False

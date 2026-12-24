"""The CH-47D's inside, from photos of analogue Chinook cockpits and Army and Italian cabins: the wide black
panel under its arched glare shield, centre and overhead consoles, armoured seats, the companionway with
its radio racks, the quilted hold with its red troop seats, the bare tail frames, ramp and rollers."""
import math

import bpy
from mathutils import Vector

import ch47d_hull as H
import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
from ch47d_hull import BULK, CORE, D, F, FLOOR, box, o, tube

PIT_Y = -.540
SEAT_X, SEAT_Y, SEAT_S = 1.55, -.170, .550
PANEL_W, PANEL_H = 1.55, .400
PANEL_X, PANEL_Y, PANEL_TILT = .835, .130, 8.0
CON_W, LOW_W = .450, .310
QUILT = H.QUILT
CAB_X1 = BULK + 16 * QUILT                    # 11.72, the ramp's hinge
SEATS_X = [4.02 + .52 * i for i in range(14)]
HIP_S, PAN_Y = .82, -.330
GUN_X = 2.945


def cockpit(b):
    m = b.m
    # floor to a lip at the pedals, heel troughs running on forward over the chin windows
    o.deck(b, "pit", 1.02, BULK, PIT_Y, .45, 4, lambda x: CORE.half(x, PIT_Y) + .02, "pfloor")
    w = CORE.half(1.02, PIT_Y)
    b.add("pit", box("lip", (1.02, PIT_Y - .03, 0), (.02, .058, 2 * w - .03), m["pit"]))
    fl = D(SEAT_X, PIT_Y, 0).z
    b.pans, b.live = {}, []
    ms = dict(m)
    ms["cushion"] = m["fleece"]
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, ms))
        for t in (-.18, .18):
            b.add("pit", tube("rail", [(SEAT_X - .36, PIT_Y + .018, sd * SEAT_S + t), (SEAT_X + .42, PIT_Y + .018, sd * SEAT_S + t)], .016, m["pmetal"], 6))
            b.add("pit", tube("post", [(1.955, PIT_Y + .01, sd * SEAT_S + t), (1.935, .62, sd * SEAT_S + t)], .022, m["pdark"], 8))
        for y in (-.10, .45):
            b.add("pit", tube("postx", [(1.945, y, sd * SEAT_S - .19), (1.945, y, sd * SEAT_S + .19)], .016, m["pmetal"], 6))
        b.add("pit", tube("sadj", [(SEAT_X - .05, SEAT_Y - .06, sd * SEAT_S - .255), (SEAT_X - .20, SEAT_Y - .10, sd * SEAT_S - .265)], .008, m["pmetal"], 5), S.uv_sphere("sadk", D(SEAT_X - .20, SEAT_Y - .10, sd * SEAT_S - .265), .016, 8, 6, m["pdark"]))
        # heel troughs: bent sheet from the floor up to the pedal shaft
        for t in (-.135, .135):
            pts = [(1.02, PIT_Y + .004, .075), (.88, PIT_Y + .02, .070), (.74, PIT_Y + .10, .055), (.66, PIT_Y + .22, .040)]
            vs = [D(x, y, sd * SEAT_S + t + k * hw) for x, y, hw in pts for k in (-1, 1)]
            tr = S.mesh_object("trough", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(3)], m["pit"], True)
            S.solidify(tr, .010)
            S.apply_mods(tr)
            S.fix_normals(tr)
            b.add("pit", tr)
        b.add("pit", tube("pshaft", [(.67, PIT_Y + .235, sd * (SEAT_S - .27)), (.67, PIT_Y + .235, sd * min(SEAT_S + .27, CORE.half(.67, PIT_Y + .235) + .01))], .020, m["pdark"], 8))
        for t in (-.18, .02, .18):          # its brackets, hoses, springs
            b.add("pit", tube("pbr", [(.66, PIT_Y + .22, sd * SEAT_S + t), (.60, PIT_Y + .10, sd * SEAT_S + t * .95), (.56, max(H.belly(.56, .5) + .03, PIT_Y - .12), sd * (SEAT_S - .05) + t * .8)], .012, m["pdark"], 6))
        b.add("pit", tube("hose", [(.70, PIT_Y + .16, sd * (SEAT_S - .20)), (.62, PIT_Y + .20, sd * SEAT_S), (.68, PIT_Y + .14, sd * (SEAT_S + .18))], .008, m["hose"], 6))
        # door frame padding, map case, jettison handle striped yellow, sill pipe
        wall = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        b.add("pit", box("jet", wall(1.30, -.455, .030), (.34, .05, .03), m["yellow"], .006, 6))
        for k in (-.4, .4, 1.2):
            b.add("pit", box("jets", wall(1.30 + k * .09, -.455 - k * .0095, .0440), (.035, .052, .012), m["black"], 0, 28))
        b.add("pit", box("mapc", wall(1.93, -.10, .045), (.22, .30, .07), m["pgrey"], .010), box("mapd", wall(1.93, .03, .050), (.19, .09, .05), m["white"], .004))
        b.add("pit", box("ics", wall(1.99, .42, .045), (.10, .17, .07), m["pdark"], .008))
        b.add("pit", tube("lead", [wall(1.99, .34, .05), wall(2.02, .12, .09), wall(1.94, .20, .12), wall(1.90, .45, .10)], .007, m["black"], 5))
        b.add("pit", tube("sill", [wall(x, .27, .008) for x in (1.02, 1.3, 1.6, 1.9)], .017, m["pdark"], 7))
    main_panel(b)
    head(b)
    low(b)
    overhead(b)
    companion(b)


# What the full cockpit (tools/pits/ch47_layout.py) replaces for the player goes into the node "panel".
def main_panel(b):
    m = b.m
    w, h = PANEL_W, PANEL_H
    f = b.panel_face = P.Face(D(PANEL_X, PANEL_Y, 0), math.radians(PANEL_TILT))
    lo = -h / 2
    # corners cut away over the outboard dials, a straight foot, the middle panel a step lower
    out = [(-w / 2, lo + .055), (-w / 2 + .06, lo + .010), (-.235, lo + .010), (-.230, lo), (.230, lo), (.235, lo + .010), (w / 2 - .06, lo + .010), (w / 2, lo + .055), (w / 2, h / 2 - .135), (w / 2 - .07, h / 2 - .065), (w / 2 - .22, h / 2 - .020), (.45, h / 2), (-.45, h / 2), (-w / 2 + .22, h / 2 - .020), (-w / 2 + .07, h / 2 - .065), (-w / 2, h / 2 - .135)]
    b.add("panel", o.face_poly(b, "pMain", f, w, h, out))
    n = len(out)
    c = [f.p(u, v, 0) for u, v in out] + [f.p(u * .985, v, -.09) for u, v in out]
    ob = S.mesh_object("pbody", c, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))], m["pdark"], False)
    S.fix_normals(ob)
    b.add("pit", ob)
    o.bezels(b, "panel", "pMain", f, w, h)
    b.live.append(("pMain", f, w, h))
    for u, v, s in b.atlas.dials_sq:              # square cases round the horizons
        for du, dv, sw, sh in ((-s, 0, .007, 2 * s + .007), (s, 0, .007, 2 * s + .007), (0, s, 2 * s, .007), (0, -s, 2 * s, .007)):
            b.add("panel", f.box("sq", u - w / 2 + du, v - h / 2 + dv, .008, (sw, sh, .012), m["pdark"]))
    for u, v, sw, sh, _ in b.atlas.screens:       # raised frames round the glass of the two screens
        for du, dv, bw, bh in ((-sw / 2 - .007, 0, .010, sh + .024), (sw / 2 + .007, 0, .010, sh + .024), (0, sh / 2 + .007, sw + .004, .010), (0, -sh / 2 - .007, sw + .004, .010)):
            b.add("panel", f.box("scr", u - w / 2 + du, v - h / 2 + dv, .005, (bw, bh, .010), m["pdark"], .002))
    for sd in (-1, 1):                          # joints between the three panels
        b.add("panel", f.box("pj", sd * .232, 0, .002, (.006, h - .02, .010), m["black"]))
    for u, v, r_, hh in b.atlas.knobs["pMain"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], f.p(u - w / 2, v - h / 2), f.n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in b.atlas.toggles["pMain"]:
        b.add("panel", S.tube("tg", [f.p(u - w / 2, v - h / 2), f.p(u - w / 2, v - h / 2 + .004, .018)], .003, 4, m["pmetal"], True))
    for u in (-.075, .075):                       # the fire pull handles, lit bars standing proud
        b.add("panel", f.box("fire", u, .121, .016, (.082, .017, .020), m["white"], .003), f.box("fires", u, .121, .004, (.02, .012, .014), m["pmetal"]))
    # glare shield: two arches, one over each pilot's panel, meeting low in the middle under the compass
    path = [(-.845, .050), (-.815, .090), (-.765, .128), (-.66, .176), (-.52, .213), (-.40, .222), (-.29, .214), (-.21, .200), (-.10, .196), (0, .196)]
    path += [(-u, v) for u, v in reversed(path[:-1])]
    vs, fs = [], []
    for u, v in path:
        k = .022 / max(math.hypot(u, v), .2)
        dp = .02 + .085 * min(max((v - .05) / .13, 0), 1)
        vs += [f.p(u, v, -.10), f.p(u, v + .010, dp), f.p(u * (1 - k), v - .014, dp + .004), f.p(u * (1 - k), v - .012, -.05)]
    for i in range(len(path) - 1):
        for j in range(4):
            q = (j + 1) % 4
            fs.append((i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j))
    fs += [(0, 1, 2, 3), tuple(4 * (len(path) - 1) + j for j in (3, 2, 1, 0))]
    ob = S.mesh_object("hood", vs, fs, m["hood"], True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    b.add("pit", ob)
    # the back of the hollow under the hood: from the panel's outline out to the hood
    top = [(u, v) for u, v in path]

    def edge(u):
        pts = [p for p in out[8:]][::-1] if u < 0 else out[8:]
        pts = sorted(out[8:], key=lambda p: p[0])
        u = max(min(u, w / 2), -w / 2)
        for (a, va), (c_, vc) in zip(pts, pts[1:]):
            if a <= u <= c_:
                return u, va + (vc - va) * (u - a) / max(c_ - a, 1e-6)
        return u, h / 2 - .135
    ob = S.mesh_object("soff", [f.p(u, v - .004, -.012) for u, v in top] + [f.p(*edge(u), .001) for u, v in top], [(i, i + 1, len(top) + i + 1, len(top) + i) for i in range(len(top) - 1)], m["hood"], False)
    if ob.data.polygons[len(top) // 2].normal.dot(f.n) < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    for u in (-.60, -.42, -.24, .24, .42, .60):          # hood clips and flood lamps
        v = {.60: .176, .42: .200, .24: .184}[abs(u)]
        b.add("pit", f.box("fl", u, v, .07, (.05, .030, .045), m["pdark"], .005))
    # shelf from the hood to the foot of the windscreen
    rows = []
    for x, y, lim in ((.95, .335, .30), (.90, .345, .55), (.84, .345, .74), (.76, .335, 2), (.68, .322, 2), (.60, .305, 2), (.52, .278, 2), (.44, .235, 2)):
        rows.append((x, y, max(min(CORE.half(x, y) + .02, lim), .05)))
    vs = [D(x, y, k * s) for x, y, s in rows for k in (-1, 1)]
    ob = S.mesh_object("shelf", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(1, len(rows) - 1)], m["hood"], True)
    if ob.data.polygons[0].normal.z < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    # standby compass on the hood, panel legs and looms
    b.add("pit", box("cmpb", (.735, .352, 0), (.09, .030, .10), m["pdark"], .006), box("cmp", (.745, .405, 0), (.075, .085, .085), m["pdark"], .012))
    b.add("panel", box("cmpf", (.7845, .412, 0), (.004, .032, .056), m["pgrey"]))
    for sd in (1, -1):
        b.add("pit", tube("pst", [(.80, -.05, sd * .70), (.80, -.30, sd * .74), (.86, PIT_Y - .02, sd * .80)], .016, m["pdark"], 7))
        b.add("pit", tube("loom", [(.77, .02, sd * .34), (.70, -.12, sd * .31), (.74, -.40, sd * .28)], .022, m["black"], 7))


# the head panel hangs under the middle of the main one and leans towards the crew; the low run goes aft from it
HEAD = ((.850, -.076), (.945, -.330))
LOW = ((.985, -.300), (1.800, -.400))


def _run(b, region, p0, p1, w, node="panel"):
    """A console face from p0 (upper, forward) to p1 (lower, aft), its picture's top at p0. Returns at(u, v, d)."""
    r = b.atlas.regions[region]
    L = r["h"] / r["ppm"]
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    ln = math.hypot(dx, dy)
    nx, ny = -dy / ln, dx / ln

    def at(u, v, d=0.0):
        t = 1 - v / L
        return (p0[0] + dx * t + nx * d, p0[1] + dy * t + ny * d, u - w / 2)
    b.add(node, o.quad(b, region, [D(*at(0, 0)), D(*at(w, 0)), D(*at(w, L)), D(*at(0, L))]))
    n = F.dir(nx, ny)
    a, m = b.atlas, b.m
    for u, v, r_, hh in a.knobs[region]:
        b.add(node, K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], D(*at(u, v)), n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in a.guards[region]:
        q = [at(u, v - .018, .002), at(u, v + .016, .012)]
        b.add(node, tube("grd", q, .010, m["pred"], 4))
    for u, v in a.toggles[region]:
        b.add(node, tube("tg", [at(u, v), at(u, v + .004, .018)], .003, m["pmetal"], 4))
    for i in range(int(L / .06)):              # quarter-turn fasteners
        for u in (.008, w - .008):
            b.add(node, box("fst", at(u, .03 + i * .06, .002), (.007, .005, .007), m["pmetal"]))
    return at


def head(b):
    m = b.m
    at = _run(b, "pHead", *HEAD, CON_W)
    (x0, y0), (x1, y1) = HEAD
    e = CON_W / 2
    b.add("pit", K.prism_side("hbox", F, [(x0 - .002, y0 - .002), (x1 - .003, y1 - .002), (x1 - .02, y1 - .03), (.80, y1 - .02), (.79, y0)], -e, e, m["pdark"]))
    # the striped checklist cover and the air control pull knobs beside it
    b.add("panel", tube("hrod", [at(.445, .02, .010), at(.445, .24, .010)], .004, m["pred"], 5))
    x, y, _ = at(0, .13)
    b.add("panel", box("acp", (x + .004, y, e + .024), (.012, .20, .044), m["pdark"], .004, 20))
    for k in (-.06, 0, .06):
        p = (x + .010 - k * .35, y + k * .95, e + .024)
        b.add("panel", tube("ack", [p, (p[0] + .035, p[1] + .012, p[2])], .005, m["pmetal"], 5), tube("act", [(p[0] + .036, p[1] + .012, p[2] - .022), (p[0] + .036, p[1] + .012, p[2] + .022)], .006, m["pmetal"], 6))
    c = [D(*at(u, v, d)) for d in (.002, .020) for u, v in ((.004, .012), (.146, .012), (.146, .165), (.004, .165))]
    ck = S.mesh_object("chk", c, [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["yellow"], False)
    S.fix_normals(ck)
    b.add("panel", ck)
    lay = lambda p: S.mesh_object("chs", [D(*at(u, v, .0215)) for u, v in p], [tuple(range(len(p)))], m["black"], False)          # noqa: E731
    for p in ([(.004, .165), (.004, .125), (.110, .012), (.146, .012), (.146, .018), (.040, .165)],):
        q = lay(p)
        if q.data.polygons[0].normal.dot(F.dir(1, .4)) < 0:
            q.data.flip_normals()
        b.add("panel", q)


def low(b):
    m = b.m
    at = _run(b, "pLow", *LOW, LOW_W)
    (x0, y0), (x1, y1) = LOW
    e = LOW_W / 2
    b.add("pit", K.prism_side("lbox", F, [(x0, y0 - .003), (x1, y1 - .003), (x1 + .04, PIT_Y), (.90, PIT_Y), (.90, -.34)], -e, e, m["pit"]))
    # the big steering wheel control and the raised instrument
    b.add("panel", K.lathe("strk", [(.052, 0), (.052, .008), (.043, .012), (.041, .038), (.036, .043), (0, .043)], D(*at(.078, .335)), F.dir(.12, 1), m["pdark"], 22, caps=False))
    b.add("panel", box("strw", at(.078, .335, .0445), (.040, .003, .008), m["white"]))
    b.add("pit", tube("pbk", [(1.86, PIT_Y, .10), (1.84, -.30, .10)], .010, m["pmetal"], 7), tube("pbt", [(1.84, -.295, .055), (1.84, -.295, .145)], .013, m["pdark"], 8))


def overhead(b):
    m, a = b.m, b.atlas
    r = a.regions["pOver"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    x0, y0, x1, y1 = 1.265, .985, 1.790, 1.165          # front edge low
    ln = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
    pt = lambda u, v, d=0.0: (x0 + ux * ln * v / h + uy * d, y0 + uy * ln * v / h - ux * d, u - w / 2)          # noqa: E731
    q = o.quad(b, "pOver", [D(*pt(0, h)), D(*pt(w, h)), D(*pt(w, 0)), D(*pt(0, 0))])
    if q.data.polygons[0].normal.z > 0:
        q.data.flip_normals()
    b.add("panel", q)
    ceil = lambda x: H.roof(x, .24, CORE) + .02          # noqa: E731
    vs = [D(*pt(u, v, -.003)) for u, v in ((0, 0), (w, 0), (w, h), (0, h))] + [D(x, ceil(x), s) for x, s in ((x0 + .05, -w / 2), (x0 + .05, w / 2), (x1 + .06, w / 2), (x1 + .06, -w / 2))]
    bx = S.mesh_object("ovb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["quiltc"], False)
    S.fix_normals(bx)
    b.add("pit", bx)
    b.add("pit", tube("ovr", [pt(0, 0, .002), pt(0, h, .002), pt(w, h, .002), pt(w, 0, .002), pt(0, 0, .002)], .012, m["quiltc"], 6))
    g = lambda u, v, d=0.0: pt(u, h - v, d)          # noqa: E731  picture coordinates: its top is the front edge
    for u, v in a.toggles["pOver"]:
        b.add("panel", tube("tg", [g(u, v), g(u, v - .005, .018)], .003, m["pmetal"], 4))
    for u, v, r_, hh in a.knobs["pOver"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .90, hh), (0, hh)], D(*g(u, v)), F.dir(uy, -ux), m["pgrey"], 10, smooth=False, caps=False))
    for u, v in a.guards["pOver"]:
        b.add("panel", tube("grd", [g(u, v + .016, .004), g(u, v - .018, .014)], .010, m["pred"], 4))
    # engine condition levers in their slots, the rotor brake handle hanging to starboard, crew mirror, lamp
    for sd in (-1, 1):
        u = w / 2 + sd * .021
        b.add("panel", tube("ecl", [g(u, .205, 0), g(u, .190, .030)], .006, m["pmetal"], 6))
        b.add("panel", tube("eck", [g(u, .204, .040), g(u, .160, .036)], .017, m["pmetal"], 10))
    b.add("pit", tube("rbk", [(1.70, 1.165, .335), (1.40, 1.030, .335), (1.34, 1.005, .335)], .013, m["pdark"], 8), tube("rbh", [(1.34, .995, .290), (1.30, .975, .290), (1.30, .975, .380), (1.34, .995, .380), (1.34, .995, .290)], .009, m["black"], 6))
    b.add("pit", box("mir", (1.18, .955, .16), (.012, .075, .20), m["pdark"], .010, -12), box("mirf", (1.1875, .954, .16), (.002, .058, .18), m["chrome"], 0, -12), tube("mirs", [(1.17, .985, .16), (1.22, 1.085, .16)], .008, m["pdark"], 5))
    for sd in (1, -1):
        b.add("pit", tube("lamp", [(1.90, 1.35, sd * .30), (1.88, 1.05, sd * .32), (1.78, .98, sd * .33)], .018, m["pdark"], 8, [.009, .012, .022]))


def companion(b):
    """The bulkhead between cockpit and hold: doorway, radio racks to port, the quilted closet to starboard."""
    m, a = b.m, b.atlas
    x0, x1 = BULK - .03, BULK + .10
    yt = lambda s: H.roof(BULK + .1, s, CORE) + .02          # noqa: E731
    door = .36
    r = a.regions["rack"]
    # wall panels following the hull's section, as thick slabs
    for sd in (1, -1):
        prof = [(y, s) for y, s in CORE.side(BULK + .05, 40) if s >= door and y > FLOOR - .01]
        pts = [(FLOOR - .01, door)] + [(y, s + .02) for y, s in prof] + [(yt(door), door)]
        n = len(pts)
        vs = [D(x, y, sd * s) for x in (x0, x1) for y, s in pts]
        ob = S.mesh_object("bulk", vs, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m["quiltc"], False)
        S.fix_normals(ob)
        b.add("cabin", ob)
    b.add("cabin", box("lint", (BULK + .035, 1.17, 0), (.13, .36, 2 * door), m["quiltc"], .0))
    b.add("cabin", box("step", (BULK + .01, (PIT_Y + FLOOR) / 2 - .003, 0), (.03, PIT_Y - FLOOR - .004, 2 * door), m["pdark"]))
    b.add("cabin", tube("dfr", [(x1 + .004, FLOOR, -door), (x1 + .004, .96, -door), (x1 + .004, .985, -door + .03), (x1 + .004, .985, door - .03), (x1 + .004, .96, door), (x1 + .004, FLOOR, door)], .016, m["pmetal"], 6))
    # port: radio rack picture on the wall's aft face with boxes standing out of it
    q = o.quad(b, "rack", [D(x1 + .003, FLOOR + .02, -1.17), D(x1 + .003, FLOOR + .02, -.40), D(x1 + .003, .80, -.40), D(x1 + .003, .80, -1.17)])
    if q.data.polygons[0].normal.y > 0:
        q.data.flip_normals()
    b.add("cabin", q)
    for s, y, w, h, mat in ((-.60, -.58, .30, .24, "pdark"), (-.95, -.58, .30, .20, "pgrey"), (-.55, -.24, .22, .20, "pit"), (-.86, -.22, .32, .24, "pdark")):
        b.add("cabin", box("lru", (x1 + .045, y, s), (.09, h, w), m[mat], .008))
        b.add("cabin", tube("lruh", [(x1 + .09, y, s - .05), (x1 + .115, y, s - .04), (x1 + .115, y, s + .04), (x1 + .09, y, s + .05)], .005, m["pmetal"], 5))
        for k in (-1, 1):
            b.add("cabin", K.lathe("lruk", [(.012, 0), (.010, .014), (0, .014)], D(x1 + .09, y - h * .28, s + k * w * .3), F.dir(1, 0), m["pmetal"], 8, caps=False))
    b.add("cabin", tube("rloom", [(x1 + .02, -.05, -.46), (x1 + .05, .10, -.52), (x1 + .04, .55, -.48), (x1 + .02, .95, -.50)], .022, m["black"], 7))
    # starboard: the quilt with a canvas pocket, extinguisher and first aid kit
    q = o.quad(b, "quilt", [D(x1 + .003, FLOOR + .02, .40), D(x1 + .003, FLOOR + .02, 1.17), D(x1 + .003, .80, 1.17), D(x1 + .003, .80, .40)])
    if q.data.polygons[0].normal.y > 0:
        q.data.flip_normals()
    b.add("cabin", q)
    b.add("cabin", box("pock", (x1 + .012, .16, .80), (.024, .50, .52), m["cloth"], .008), box("pockf", (x1 + .028, .38, .80), (.010, .10, .54), m["olive"], .003))
    b.add("cabin", tube("ext", [(x1 + .07, -.60, .47), (x1 + .07, -.26, .47)], .052, m["pred"], 12), tube("extn", [(x1 + .07, -.26, .47), (x1 + .07, -.18, .47)], .018, m["pmetal"], 6), box("extc", (x1 + .03, -.42, .47), (.05, .03, .12), m["pmetal"]))
    aid(b, (x1 + .05, .60, .98), 1)


def aid(b, c, dx):
    m = b.m
    x, y, s = c
    b.add("cabin", box("aid", c, (.09, .20, .26), m["olive"], .012), box("aidw", (x + dx * .0465, y, s), (.004, .10, .10), m["white"]), box("aidx", (x + dx * .049, y, s), (.003, .075, .022), m["pred"]), box("aidy", (x + dx * .049, y, s), (.003, .022, .075), m["pred"]))


# --- the hold ---------------------------------------------------------------------------------------------------
def cabin(b):
    m = b.m
    wall = lambda y, x=6.0: CORE.half(x, y)          # noqa: E731
    o.deck(b, "cabin", BULK, CAB_X1, FLOOR, .936, 2, lambda x: CORE.half(x, FLOOR) + .02, "floor")
    for i in range(0, 17, 2):                       # the frames show between the quilts
        b.add("cabin", o.band(CORE, BULK + .13 if i == 0 else BULK + i * QUILT, .045, .028, m["quiltc"], 15, FLOOR))
    roof = lambda x, s: H.roof(x, s, CORE)          # noqa: E731
    seats(b)
    for sd in (1, -1):
        # heater duct at the shoulder, electrical trays, dome lights, seat-back pipe, floor-edge vents
        b.add("cabin", tube("duct", [(3.6, roof(3.6, .95) - .055, sd * .93), (7.5, roof(7.5, .95) - .055, sd * .93), (11.6, roof(11.6, .95) - .055, sd * .93)], .050, m["pgrey"], 8))
        b.add("cabin", tube("cab", [(2.5, roof(2.5, .3) - .012, sd * .30), (7.0, roof(7, .3) - .012, sd * .30), (12.6, roof(12.6, .3) - .012, sd * .30)], .016, m["pdark"], 6))
        for x in (3.2, 5.4, 7.7, 10.0):
            b.add("cabin", K.lathe("dome", [(.075, 0), (.068, .018), (.045, .034), (0, .038)], D(x, roof(x, .5), sd * .5), F.dir(0, -1), m["lamp"], 12, caps=False))
        for x in (6.05, 10.1):
            b.add("cabin", box("aid", (x, .84, sd * (wall(.84) - .045)), (.24, .18, .09), m["olive"], .012), box("aidw", (x, .84, sd * (wall(.84) - .0915)), (.09, .09, .003), m["white"]), box("aidx", (x, .84, sd * (wall(.84) - .0935)), (.065, .020, .003), m["pred"]), box("aidy", (x, .84, sd * (wall(.84) - .0935)), (.020, .065, .003), m["pred"]))
    # hoist hatch frame overhead and the emergency hatch in the floor
    b.add("cabin", tube("tun", [(2.6, roof(2.6, 0) - .012, 0), (12.9, roof(12.9, 0) - .012, 0)], .030, m["pgrey"], 8))
    for x in xs_(3.15, 11.5, 1.04):
        for s in (-.42, .42):
            b.add("cabin", K.lathe("tie", [(.042, 0), (.038, .007), (.020, .007), (.015, .002)], D(x, FLOOR, s), F.dir(0, 1), m["pmetal"], 8, caps=False))
    # crew chief's things by the doors: ammunition cans, flashlight, headset leads
    for sd in (1, -1):
        b.add("cabin", tube("dl", [(3.52, .80, sd * (wall(.8) - .05)), (3.55, .35, sd * (wall(.35) - .08)), (3.50, .10, sd * (wall(.1) - .06)), (3.56, .30, sd * (wall(.3) - .12))], .007, m["black"], 5))
    tail(b)


def xs_(a, c, st):
    out = []
    while a <= c:
        out.append(a)
        a += st
    return out


def seats(b):
    """Red nylon troop seats: benches slung on tubes along both walls, webbing backs hung from a pipe."""
    m = b.m
    x0, x1 = SEATS_X[0] - .26, SEATS_X[-1] + .26
    for sd in (1, -1):
        f, r = .585, 1.055                       # front and back edge of the bench
        n = 14
        vs, fs = [], []
        for i in range(2 * n + 1):               # sagging between the straps
            x = x0 + (x1 - x0) * i / (2 * n)
            dip = -.018 if i % 2 else 0.0
            vs += [D(x, PAN_Y, sd * f), D(x, PAN_Y - .012 + dip, sd * (f + r) / 2), D(x, PAN_Y - .01, sd * r)]
        for i in range(2 * n):
            for j in range(2):
                fs.append((i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3))
        pan = S.mesh_object("bench", vs, fs, m["red"], True)
        S.solidify(pan, .012)
        S.apply_mods(pan)
        S.fix_normals(pan)
        b.add("cabin", pan)
        b.add("cabin", tube("bf", [(x0 - .03, PAN_Y - .010, sd * f), (x1 + .03, PAN_Y - .010, sd * f)], .017, m["pmetal"], 7), tube("br", [(x0 - .03, PAN_Y - .016, sd * r), (x1 + .03, PAN_Y - .016, sd * r)], .015, m["pmetal"], 6))
        top = .70
        w = lambda y: CORE.half(7.0, y)          # noqa: E731
        b.add("cabin", tube("pipe", [(x0 - .1, top, sd * (w(top) - .035)), (x1 + .1, top, sd * (w(top) - .035))], .013, m["pmetal"], 6))
        for i in range(8):
            x = x0 + .05 + (x1 - x0 - .10) * i / 7
            b.add("cabin", tube("leg", [(x, PAN_Y - .02, sd * f), (x, FLOOR, sd * (f + .02))], .011, m["pmetal"], 6))
            b.add("cabin", tube("spr", [(x, PAN_Y - .02, sd * f), (x, PAN_Y - .02, sd * r), (x, -.50, sd * (w(-.5) - .01))], .010, m["pmetal"], 5))
        for i, x in enumerate(SEATS_X):
            # cloth back leaning on the wall, straps up to the pipe, lap belt
            s0, s1 = r + .012, w(.42) - .030
            vs = [D(x + u * .245, y, sd * s) for y, s in ((PAN_Y + .005, s0), (-.02, s0 + (s1 - s0) * .55), (.36, s1)) for u in (-1, 1)]
            bk = S.mesh_object("back", vs, [(0, 1, 3, 2), (2, 3, 5, 4)], m["red"], False)
            S.solidify(bk, .010)
            S.apply_mods(bk)
            S.fix_normals(bk)
            b.add("cabin", bk)
            for u in (-.17, 0, .17):
                b.add("cabin", box("strp", (x + u, (.35 + top) / 2, sd * (w(.53) - .032)), (.030, top - .33, .004), m["red2"]))
            b.add("cabin", box("belt", (x, PAN_Y + .006, sd * .86), (.40, .006, .045), m["strap"]), box("bkl", (x + .02, PAN_Y + .013, sd * .86), (.055, .014, .05), m["pmetal"]))


def tail(b):
    """Aft of the hinge the frames are bare: ribs, stringers, hydraulic lines, bottles, the ramp's actuators."""
    m = b.m
    lip = lambda x: max(-.60 + (x - 12.6) * .62, FLOOR)          # noqa: E731
    for x in (12.05, 12.45, 12.85, 13.25, 13.65, 14.05, 14.45, 14.8):
        b.add("cabin", o.band(CORE, x, .040, .050, m["prim"], 14, max(CORE.sec(x)[0] + .02, lip(x))))
    for sd in (1, -1):
        w = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        for y, r_, mat in ((.92, .016, "pmetal"), (.82, .010, "pmetal"), (.70, .010, "prim"), (.48, .013, "pmetal"), (.33, .008, "pred"), (.18, .008, "hose")):
            b.add("cabin", tube("line", [w(11.73, y, -.01), w(11.80, y, .055), w(12.6, y, .055), w(13.4, y + .03, .055), w(14.1, y + .06 if y > .3 else y + .20, .055), w(14.55, y + .08 if y > .45 else y + .36, .055)], r_, m[mat], 6))
        # hydraulic actuator of the ramp, folded with its rod to the ramp's edge
        b.add("cabin", tube("act", [(12.35, .30, sd * 1.145), (12.72, -.02, sd * 1.150)], .040, m["pmetal"], 12), tube("actb", [(12.30, .345, sd * 1.145), (12.36, .29, sd * 1.145)], .048, m["pdark"], 10))
        b.add("cabin", box("man", w(13.05, .62, .055), (.30, .20, .12), m["pgrey"], .012), box("man2", w(12.62, .62, .045), (.16, .14, .10), m["pdark"], .010))
        for x, y, mat in ((12.25, .60, "pred"), (13.45, .60, "prim"), (13.85, .72, "pmetal")):
            b.add("cabin", tube("acc", [w(x, y - .13, .12), w(x, y + .13, .12)], .050, m[mat], 12), tube("accn", [w(x, y + .13, .12), w(x, y + .19, .12)], .018, m["pmetal"], 6))
            b.add("cabin", box("acs", w(x, y, .06), (.12, .02, .12), m["pdark"]))
        b.add("cabin", K.lathe("tl", [(.08, 0), (.07, .02), (0, .035)], D(13.1, H.roof(13.1, .55, CORE), sd * .55), F.dir(0, -1), m["lamp"], 12, caps=False))
    b.add("cabin", box("apu", (13.95, .98, .0), (.75, .24, .70), m["prim"], .03), box("apud", (13.95, .855, 0), (.60, .012, .52), m["pgrey"], .003))


FLAPS = ((-.72, .52), (0, .80), (.72, .52))          # middle, width
FLAP_L = 1.10


def ramp(b):
    """The ramp's deck, its side rails with white rollers, and three loading flaps folded on it."""
    m = b.m
    sl = H.SLOPE
    ln = math.hypot(1, sl)
    top = lambda x, s, d=.003: (x - sl / ln * d, H.HINGE[1] + sl * (x - H.HINGE[0]) + d / ln, s)          # noqa: E731
    xa, xb = H.HINGE[0] + .03, H.R_END[0] - .03
    half = lambda x: min(H.POD.half(x, H.HINGE[1] + sl * (x - H.HINGE[0])) - .10, 1.13)          # noqa: E731
    n = 3
    for i in range(n):
        a, c = xa + (xb - xa) * i / n, xa + (xb - xa) * (i + 1) / n
        for j in (0, 1):
            p, q = (-1, 0) if j == 0 else (0, 1)
            b.add("ramp", o.quad(b, "floor", [D(*top(c, p * half(c))), D(*top(c, q * half(c))), D(*top(a, q * half(a))), D(*top(a, p * half(a)))]))
    for sd in (1, -1):
        b.add("ramp", tube("rrail", [top(12.95, sd * (half(12.95) + .015), .045), top(14.0, sd * (half(14.0) + .015), .045)], .020, m["pmetal"], 6))
        for k in range(12):
            x = 12.99 + k * .086
            b.add("ramp", K.lathe("roll", [(.033, -.035), (.033, .035)], D(*top(x, sd * (half(x) - .015), .055)), F.dir(1, sl), m["white"], 7))
        b.add("ramp", box("rpad", top(12.10, sd * .55, .008), (.30, .012, .25), m["black"], 0, 20))
    b.hinges = []
    th = .030
    for k, (s, w) in enumerate(FLAPS):
        c = [top(x, s + u * w / 2, d) for d in (.012, .012 + th) for x, u in ((xb - FLAP_L, -.92), (xb - FLAP_L, .92), (xb, 1), (xb, -1))]
        fl = S.mesh_object("flap", [D(*p) for p in c], [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["steel_d"], False)
        S.fix_normals(fl)
        node = "flap%d" % k
        b.add(node, fl)
        for u in (-.7, 0, .7):
            b.add(node, tube("flh", [top(xb + .005, s + u * w / 2 - .05, .025), top(xb + .005, s + u * w / 2 + .05, .025)], .016, m["pmetal"], 8))
        b.add(node, box("flg", top(xb - FLAP_L + .10, s, .046), (.03, .010, .14), m["yellow"], 0, 20))
        b.hinges.append(D(*top(xb + .005, s, .025)))


def crew(b, root):
    pan = b.pans["L"]
    fl = D(SEAT_X - .38, PIT_Y, 0).z
    y, z = pan.y, pan.z
    fp = D(SEAT_X - .72, PIT_Y, 0).z
    spec = {"cyclic_at": ((0, y + .40, fl + .01), (0, y + .40, z + .23)), "collective_at": ((-.305, y - .12, z + .0), (-.305, y + .22, z + .12)), "pedals_at": (.13, y + .70, fp + .17)}
    b.rig = C.deck("CH47", root, b.m, (("CH47_Pilot_L", b.pans["L"]), ("CH47_Pilot_R", b.pans["R"])), spec, russian=False)

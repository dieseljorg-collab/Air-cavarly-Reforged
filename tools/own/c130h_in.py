"""The C-130H's inside: the flight deck up a ladder from the crew door, two pilots at their yokes, the throttle
quadrant between them, the engineer's seat and the navigator's table; the hold with red web seats along both
walls, roller tracks, quilts, the bare tail, the ramp and the cargo door."""
import math

import bpy
from mathutils import Matrix, Vector

import c130h_hull as H
import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
from c130h_hull import BULK, CEIL, CORE, D, DECK, F, FLOOR, box, o, shell, tube

SEAT_X, SEAT_Y, SEAT_S = 2.95, 2.13, .62
PANEL_W, PANEL_H = 1.90, .62
PANEL_X, PANEL_Y, PANEL_TILT = 2.13, 2.385, 7.0
TILE = .80
CAB_X1 = BULK + 15 * TILE                       # 17.2
SEATS_X = [6.06 + .52 * i for i in range(20)]
HIP_S, PAN_Y = 1.36, FLOOR + .43
WELL = (4.16, 5.14, -.62)                      # the ladder's hole in the deck: x from, to, its inboard edge


def inside(b, root):
    o.lining(b, ("body", "door_L", "door_R"), CORE, BULK, CAB_X1 + .3, TILE, front="pit")
    cockpit(b)
    hold(b)
    seats(b)
    tail(b)
    ramp(b)
    crew(b, root)


def _plate(name, pts, mat, up=True):
    ob = S.mesh_object(name, [D(*p) for p in pts], [tuple(range(len(pts)))], mat, False)
    if (ob.data.polygons[0].normal.z > 0) != up:
        ob.data.flip_normals()
    return ob


# --- flight deck ----------------------------------------------------------------------------------------
def cockpit(b):
    m = b.m
    wall = lambda x: CORE.half(x, DECK) + .02          # noqa: E731
    x0, x1, s1 = WELL
    o.deck(b, "pit", 1.70, x0, DECK, .60, 6, wall, "pfloor")
    for a, c in ((x0, x1), (x1, BULK)):          # beside and behind the ladder's hole
        lo = s1 if a == x0 else -wall(a)
        b.add("pit", o.quad(b, "pfloor", [D(c, DECK, s1 if a == x0 else -wall(c)), D(c, DECK, wall(c)), D(a, DECK, wall(a)), D(a, DECK, lo)]))
    fl = D(SEAT_X, DECK, 0).z
    b.pans, b.live = {}, []
    ms = dict(m)
    ms["cushion"], ms["seat"] = m["mesh_c"], m["pdark"]
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, ms))
        for t in (-.18, .18):
            b.add("pit", tube("rail", [(SEAT_X - .34, DECK + .018, sd * SEAT_S + t), (SEAT_X + .55, DECK + .018, sd * SEAT_S + t)], .018, m["pmetal"], 6))
        b.add("pit", box("arm", (SEAT_X + .10, SEAT_Y + .25, sd * (SEAT_S + .27)), (.34, .045, .06), m["mesh_c"], .012))
        b.add("pit", tube("pshaft", [(2.02, DECK + .30, sd * (SEAT_S - .28)), (2.02, DECK + .30, sd * (SEAT_S + .28))], .020, m["pdark"], 8))
        w = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731,B023
        # side console, air outlet, oxygen hose, sill, grab handle by the windows
        b.add("pit", box("scon", (2.80, DECK + .25, sd * (CORE.half(2.8, DECK + .3) - .12)), (.85, .48, .20), m["pdark"], .014))
        for k in range(3):
            b.add("pit", box("scp", (2.55 + .24 * k, DECK + .494, sd * (CORE.half(2.8, DECK + .3) - .12)), (.20, .012, .17), m["pgrey" if k == 1 else "pit"], .004))
            for q in (-.05, .05):
                b.add("pit", K.lathe("kn", [(.013, 0), (.011, .018), (0, .018)], D(2.55 + .24 * k + q, DECK + .50, sd * (CORE.half(2.8, DECK + .3) - .12)), F.dir(0, 1), m["black"], 8, caps=False))
        b.add("pit", tube("sill", [w(x, 2.62, .010) for x in (2.1, 2.5, 2.9, 3.3)], .020, m["pdark"], 7))
        b.add("pit", tube("oxh", [w(3.10, 2.45, .02), w(3.12, 2.30, .10), w(3.0, 2.12, .14), w(2.94, 2.16, .10)], .014, m["black"], 6))
        b.add("pit", tube("grab", [w(2.06, 2.86, .05), w(2.05, 2.90, .10), w(2.20, 3.10, .13), w(2.22, 3.14, .07)], .012, m["pmetal"], 6))
        b.add("pit", box("ics", w(3.40, 2.70, .05), (.16, .22, .08), m["pdark"], .008))
    main_panel(b)
    quadrant(b)
    overhead(b)
    aft_deck(b)


def main_panel(b):
    m = b.m
    w, h = PANEL_W, PANEL_H
    f = b.panel_face = P.Face(D(PANEL_X, PANEL_Y, 0), math.radians(PANEL_TILT))
    lo, hi = -h / 2, h / 2
    out = [(-w / 2, lo + .10), (-w / 2 + .10, lo), (w / 2 - .10, lo), (w / 2, lo + .10), (w / 2, hi - .10), (w / 2 - .10, hi - .015), (w / 2 - .30, hi), (-w / 2 + .30, hi), (-w / 2 + .10, hi - .015), (-w / 2, hi - .10)]
    b.add("panel", o.face_poly(b, "pMain", f, w, h, out))
    n = len(out)
    c = [f.p(u, v, 0) for u, v in out] + [f.p(u * .985, v, -.10) for u, v in out]
    ob = S.mesh_object("pbody", c, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))], m["pdark"], False)
    S.fix_normals(ob)
    b.add("pit", ob)
    o.bezels(b, "panel", "pMain", f, w, h)
    b.live.append(("pMain", f, w, h))
    for u, v, s in b.atlas.dials_sq:
        for du, dv, sw, sh in ((-s, 0, .007, 2 * s + .007), (s, 0, .007, 2 * s + .007), (0, s, 2 * s, .007), (0, -s, 2 * s, .007)):
            b.add("panel", f.box("sq", u - w / 2 + du, v - h / 2 + dv, .008, (sw, sh, .012), m["pdark"]))
    for u, v, r_, hh in b.atlas.knobs["pMain"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], f.p(u - w / 2, v - h / 2), f.n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in b.atlas.toggles["pMain"]:
        b.add("panel", S.tube("tg", [f.p(u - w / 2, v - h / 2), f.p(u - w / 2, v - h / 2 + .004, .018)], .003, 4, m["pmetal"], True))
    # landing gear lever: a small wheel on a stalk; flap lever stands on the quadrant
    b.add("panel", S.tube("glv", [f.p(1.170 - w / 2, .225 - h / 2, 0), f.p(1.170 - w / 2, .205 - h / 2, .055)], .006, 6, m["pmetal"], True), K.lathe("glw", [(0, -.010), (.022, -.010), (.024, 0), (.022, .010), (0, .010)], f.p(1.170 - w / 2, .200 - h / 2, .062), Vector((1, 0, 0)), m["knob_w"], 12, caps=False))
    # the hood over it, the radar scope standing on top in the middle, compass on the centre post
    path = [(-w / 2 - .015, hi - .16), (-w / 2 - .010, hi - .09), (-w / 2 + .06, hi - .015), (-w / 2 + .20, hi + .022), (-.50, hi + .030), (0, hi + .032)]
    path += [(-u, v) for u, v in reversed(path[:-1])]
    vs, fs = [], []
    for u, v in path:
        dp = .02 + .12 * min(max((v - hi + .16) / .16, 0), 1)
        k = .020 / max(math.hypot(u, v), .2)
        vs += [f.p(u, v, -.11), f.p(u, v + .010, dp), f.p(u * (1 - k), v - .012, dp + .004), f.p(u * (1 - k), v - .010, -.05)]
    for i in range(len(path) - 1):
        for j in range(4):
            q = (j + 1) % 4
            fs.append((i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j))
    fs += [(0, 1, 2, 3), tuple(4 * (len(path) - 1) + j for j in (3, 2, 1, 0))]
    ob = S.mesh_object("hood", vs, fs, m["hood"], True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    b.add("pit", ob)
    top = PANEL_Y + hi
    rows = [(x, y, max(min(CORE.half(x, y) + .03, w / 2 - .03), .05)) for x, y in ((2.12, top + .022), (2.00, top + .016), (1.88, top + .005), (1.78, top - .02), (1.68, top - .06))]
    vs = [D(x, y, k * s) for x, y, s in rows for k in (-1, 1)]
    ob = S.mesh_object("shelf", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(rows) - 1)], m["hood"], True)
    if ob.data.polygons[0].normal.z < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    b.add("pit", box("cmpb", (2.02, 3.13, 0), (.07, .07, .075), m["pdark"], .012), box("cmpf", (2.058, 3.13, 0), (.004, .030, .050), m["pgrey"]))
    b.add("pit", box("rad", (2.09, top + .165, .0), (.20, .225, .215), m["pdark"], .012), box("rst", (2.09, top + .035, .0), (.10, .06, .10), m["pdark"], .004))
    c = D(2.191, top + .175, 0)
    b.add("pit", K.lathe("rsc", [(.088, 0), (.085, .010), (.076, .010), (.074, .002)], c, F.dir(1, 0), m["pgrey"], 24, caps=False), K.lathe("rsf", [(.075, .002), (0, .002)], c, F.dir(1, 0), m["scope"], 24, caps=False))
    for sd in (1, -1):
        b.add("pit", tube("pst", [(2.12, 2.10, sd * .86), (2.06, 1.85, sd * .90), (2.10, DECK, sd * .92)], .016, m["pdark"], 7))
        b.add("pit", tube("loom", [(2.07, 2.12, sd * .30), (2.02, 1.92, sd * .27), (2.06, DECK, sd * .24)], .026, m["black"], 7))


QX, QY, QR, QW = 2.71, 2.000, .275, .46              # the quadrant's drum: axis, radius, width


def _drum(a, d=0.0):
    """A point on the drum at a degrees forward of straight up."""
    t = math.radians(a)
    return QX - (QR + d) * math.sin(t), QY + (QR + d) * math.cos(t)


def quadrant(b):
    m = b.m
    e = QW / 2
    prof = [_drum(a) for a in range(-80, 81, 10)]
    poly = prof + [(QX - QR, DECK), (QX + QR, DECK)]
    b.add("pit", K.prism_side("qdr", F, poly, -e, e, m["pdark"]))
    # slots, one dark line per lever; condition levers to starboard of the throttles
    for i in range(4):
        for s, r in ((-.165 + .050 * i, 52), (.075 + .042 * i, 40)):
            b.add("panel", S.tube("slt", [D(*_drum(a, .001), s) for a in range(-r, r + 1, 13)], .005, 4, m["black"], True))
        s = .075 + .042 * i
        x0, y0 = _drum(22)
        x1, y1 = _drum(22, .105)
        b.add("panel", tube("cnl", [(x0, y0, s), (x1, y1, s)], .006, m["pmetal"], 6), box("cnt", (x1, y1 + .012, s), (.030, .050, .034), m["knob_w"], .005, -20))
    # flap lever at the starboard edge, trim wheel to port
    x0, y0 = _drum(-20)
    x1, y1 = _drum(-20, .09)
    b.add("panel", tube("flv", [(x0, y0, .212), (x1, y1, .212)], .006, m["pmetal"], 6), box("flk", (x1, y1, .212), (.05, .022, .030), m["pdark"], .006))
    b.add("panel", K.lathe("trw", [(.09, -.012), (.125, -.012), (.130, 0), (.125, .012), (.09, .012)], D(QX + .02, QY + .16, -e - .020), F.dir(0, 0, 1), m["pdark"], 20))
    # the pedestal running aft of it: radios, trim, autopilot
    r = b.atlas.regions["pPed"]
    w, L = r["w"] / r["ppm"], r["h"] / r["ppm"]
    y0, y1 = DECK + .445, DECK + .400
    xa, xb = QX + QR - .02, QX + QR - .02 + L
    at = lambda u, v, d=0.0: (xb + (xa - xb) * v / L, y1 + (y0 - y1) * v / L + d, (u - w / 2) * (QW / w))          # noqa: E731
    b.add("panel", o.quad(b, "pPed", [D(*at(0, 0)), D(*at(w, 0)), D(*at(w, L)), D(*at(0, L))]))
    b.add("pit", K.prism_side("pbx", F, [(xa, y0 - .003), (xb, y1 - .003), (xb + .02, DECK), (xa, DECK)], -e, e, m["pdark"]))
    for u, v, r_, hh in b.atlas.knobs["pPed"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], D(*at(u, v)), F.dir(0, 1), m["black"], 8, smooth=False, caps=False))
    for u, v in b.atlas.toggles["pPed"]:
        b.add("panel", tube("tg", [at(u, v), at(u, v + .004, .018)], .003, m["pmetal"], 4))


def overhead(b):
    m, a = b.m, b.atlas
    r = a.regions["pOver"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    x0, y0, x1, y1 = 2.300, 3.270, 2.880, 3.485
    ln = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
    pt = lambda u, v, d=0.0: (x0 + ux * ln * v / h + uy * d, y0 + uy * ln * v / h - ux * d, u - w / 2)          # noqa: E731
    q = o.quad(b, "pOver", [D(*pt(0, 0)), D(*pt(w, 0)), D(*pt(w, h)), D(*pt(0, h))])
    if q.data.polygons[0].normal.z > 0:
        q.data.flip_normals()
    b.add("panel", q)
    ceil = lambda x, s=.55: o.roof(x, s, CORE) + .03          # noqa: E731
    vs = [D(*pt(u, v, -.003)) for u, v in ((0, 0), (w, 0), (w, h), (0, h))] + [D(x, ceil(x), s) for x, s in ((x0, -w / 2), (x0, w / 2), (x1, w / 2), (x1, -w / 2))]
    bx = S.mesh_object("ovb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pdark"], False)
    S.fix_normals(bx)
    b.add("pit", bx)
    for u, v in a.toggles["pOver"]:
        b.add("panel", tube("tg", [pt(u, v), pt(u, v - .005, .018)], .003, m["pmetal"], 4))
    for u, v, r_, hh in a.knobs["pOver"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .90, hh), (0, hh)], D(*pt(u, v)), F.dir(uy, -ux), m["pgrey"], 8, smooth=False, caps=False))
    for i in range(4):          # the fire handles
        u = .235 + .21 * i
        b.add("panel", tube("fhs", [pt(u, .06, 0), pt(u, .06, .035)], .008, m["pmetal"], 6), tube("fht", [pt(u - .045, .06, .038), pt(u + .045, .06, .038)], .012, m["pred"], 8))
    for sd in (1, -1):
        b.add("pit", tube("lamp", [(3.10, 3.52, sd * .50), (3.06, 3.36, sd * .52), (2.98, 3.30, sd * .53)], .018, m["pdark"], 8, [.009, .012, .022]))


def aft_deck(b):
    """Behind the pilots: the engineer's seat, the navigator's table to starboard, the ladder to port, bunks."""
    m = b.m
    ms = dict(m)
    ms["cushion"], ms["seat"] = m["mesh_c"], m["pdark"]
    fe = D(3.86, SEAT_Y + .08, 0)
    b.add("pit", *P.seat("fes", fe, D(3.8, DECK, 0).z, ms, armour=False))
    # navigator: table, black panel with scope and instruments
    w = CORE.half(4.2, 2.35)
    b.add("pit", box("ntb", (4.25, 2.38, w - .24), (.95, .035, .50), m["pgrey"], .008), box("ntl", (3.80, 2.02, w - .24), (.03, .70, .40), m["pdark"], .004))
    b.add("pit", box("npn", (4.25, 2.72, w - .10), (.92, .52, .16), m["pdark"], .012))
    for i, (x, y, r) in enumerate(((3.95, 2.78, .085), (4.17, 2.84, .040), (4.29, 2.84, .040), (4.41, 2.84, .040), (4.17, 2.73, .040), (4.29, 2.73, .040), (4.41, 2.73, .040), (4.56, 2.80, .055))):
        c = D(x, y, w - .185)
        b.add("pit", K.lathe("ndl", [(r * 1.12, 0), (r * 1.10, .012), (r, .012), (r * .98, .003), (0, .003)], c, F.dir(0, 0, -1), m["pgrey" if i else "green_lamp"], 14, caps=False))
    for x in (3.92, 4.08, 4.24, 4.40, 4.56):
        b.add("pit", K.lathe("nkn", [(.014, 0), (.012, .018), (0, .018)], D(x, 2.57, w - .18), F.dir(0, 0, -1), m["black"], 8, caps=False))
    b.add("pit", *P.seat("nvs", D(4.30, SEAT_Y - .02, .62), D(4.3, DECK, 0).z, ms, yaw=0.0, armour=False))
    # bulkhead at the back of the flight deck, padded, the lower bunk before it
    pts = [(y, s) for y, s in CORE.side(BULK - .01, 40) if y > DECK]
    lo = CORE.half(BULK - .01, DECK)
    ring = [(DECK, lo)] + pts
    ring = ring + [(y, -s) for y, s in reversed(ring[:-1])]
    for x, mat in ((BULK - .03, "quiltc"), (BULK + .03, "prim")):
        q = S.mesh_object("bulk", [D(x, y, s) for y, s in ring], [tuple(range(len(ring)))], m[mat], False)
        if (q.data.polygons[0].normal.dot(F.dir(1, 0)) > 0) != (x > BULK):
            q.data.flip_normals()
        b.add("pit" if x < BULK else "cabin", q)
    b.add("pit", box("bnk", (4.88, DECK + .42, .52), (.60, .14, 2.0), m["cloth"], .04), box("bnf", (4.88, DECK + .18, .52), (.58, .34, 1.98), m["pdark"], .01))
    b.add("pit", box("bnk2", (4.90, DECK + 1.12, .30), (.56, .12, 1.9), m["cloth"], .04))
    for s in (-.62, 1.2):
        b.add("pit", tube("bns", [(4.64, DECK + 1.06, s), (5.14, DECK + 1.5, s)], .010, m["pmetal"], 5))
    # rail round the ladder's hole
    x0, x1, s1 = WELL
    b.add("pit", tube("wrl", [(x0, DECK, s1), (x0, DECK + .80, s1), (x1 - .5, DECK + .80, s1), (x1 - .5, DECK, s1)], .018, m["yellow"], 7))


# --- the hold --------------------------------------------------------------------------------------------
def hold(b):
    m = b.m
    x0, x1, s1 = WELL
    fw = lambda x: CORE.half(x, FLOOR) + .02          # noqa: E731
    o.deck(b, "cabin", x0, CAB_X1 + .43, FLOOR, 1.0, 3, fw, "floor")
    # under the flight deck: its underside, the wall beside the entrance, racks on the starboard half
    b.add("cabin", _plate("und", [(x0, DECK - .06, s1), (BULK, DECK - .06, s1), (BULK, DECK - .06, 1.98), (x0, DECK - .06, 1.98)], m["prim"], up=False))
    b.add("cabin", _plate("und", [(x1, DECK - .06, -1.98), (BULK, DECK - .06, -1.98), (BULK, DECK - .06, s1), (x1, DECK - .06, s1)], m["prim"], up=False))
    wl = [(FLOOR, 0.0)] + [(y, s) for y, s in CORE.side(BULK, 40) if FLOOR < y < DECK]
    for sd, a in ((1, -.42),):          # closed from just port of the middle to the starboard side
        pr = [(FLOOR, a), (FLOOR, CORE.half(BULK, FLOOR) + .02)] + [(y, s + .02) for y, s in wl[1:]] + [(DECK, CORE.half(BULK, DECK) + .02), (DECK, a)]
        for x in (BULK - .02, BULK + .03):
            q = S.mesh_object("fbh", [D(x, y, s) for y, s in pr], [tuple(range(len(pr)))], m["prim"], False)
            if (q.data.polygons[0].normal.dot(F.dir(1, 0)) > 0) != (x > BULK):
                q.data.flip_normals()
            b.add("cabin", q)
    pr = [(FLOOR, -CORE.half(x0, FLOOR) - .02)] + [(y, -s - .02) for y, s in CORE.side(x0, 40) if FLOOR < y < DECK] + [(DECK, -CORE.half(x0, DECK) - .02), (DECK, 1.7), (FLOOR, 1.3)]
    q = S.mesh_object("fwd", [D(x0 + .01, y, s) for y, s in pr], [tuple(range(len(pr)))], m["prim"], False)
    if q.data.polygons[0].normal.dot(F.dir(1, 0)) < 0:
        q.data.flip_normals()
    b.add("cabin", q)
    b.add("cabin", tube("bfr", [(BULK + .035, FLOOR, -.42), (BULK + .035, DECK - .02, -.42), (BULK + .035, DECK - .02, -1.95)], .018, m["pmetal"], 6))
    # ladder up to the flight deck
    for s in (-.72, -1.12):
        b.add("cabin", tube("lad", [(4.36, FLOOR, s), (4.24, DECK + .02, s)], .020, m["yellow"], 7))
    for k in range(5):
        y = FLOOR + .24 * (k + 1)
        b.add("cabin", tube("ldr", [(4.36 - .092 * (k + 1) * .24 / .30, y, -.72), (4.36 - .092 * (k + 1) * .24 / .30, y, -1.12)], .014, m["pmetal"], 6))
    r = b.atlas.regions["rack"]
    q = o.quad(b, "rack", [D(BULK + .035, FLOOR + .05, -.30), D(BULK + .035, FLOOR + .05, .50), D(BULK + .035, DECK - .06, .50), D(BULK + .035, DECK - .06, -.30)], h=1.19)
    if q.data.polygons[0].normal.dot(F.dir(1, 0)) < 0:
        q.data.flip_normals()
    b.add("cabin", q)
    for s, y, w, h, mat in ((-.12, .62, .32, .30, "pdark"), (.28, .62, .32, .24, "pgrey"), (-.10, 1.15, .30, .22, "pit"), (.30, 1.18, .30, .28, "pdark")):
        b.add("cabin", box("lru", (BULK + .09, y, s), (.12, h, w), m[mat], .008))
    b.add("cabin", tube("ext", [(BULK + .10, .95, .72), (BULK + .10, 1.40, .72)], .065, m["pred"], 12), tube("extn", [(BULK + .10, 1.40, .72), (BULK + .10, 1.50, .72)], .022, m["pmetal"], 6))
    b.add("cabin", box("chst", (BULK + .20, FLOOR + .30, 1.15), (.34, .56, .60), m["olive"], .012), box("aid", (BULK + .06, 1.30, 1.10), (.08, .28, .34), m["olive"], .012), box("aidx", (BULK + .102, 1.30, 1.10), (.003, .035, .12), m["pred"]), box("aidy", (BULK + .102, 1.30, 1.10), (.003, .12, .035), m["pred"]))
    # frames, ducts, cable runs, lights
    for i in range(0, 16, 1):
        b.add("cabin", o.band(CORE, BULK + .10 if i == 0 else BULK + i * TILE, .050, .035, m["quiltc"], 13, FLOOR))
    rf = lambda x, s: o.roof(x, s, CORE)          # noqa: E731
    for sd in (1, -1):
        b.add("cabin", tube("duct", [(5.4, rf(8, 1.45) - .09, sd * 1.42), (11, rf(8, 1.45) - .09, sd * 1.42), (17.0, rf(8, 1.45) - .09, sd * 1.42)], .085, m["pgrey"], 9))
        b.add("cabin", tube("cab", [(5.4, rf(8, .5) - .015, sd * .50), (17.6, rf(8, .5) - .015, sd * .50)], .020, m["pdark"], 6))
        b.add("cabin", tube("anc", [(5.5, 2.72, sd * .92), (11, 2.68, sd * .92), (17.4, 2.72, sd * .92)], .007, m["pmetal"], 5))          # static line cables
        for x in (6.8, 9.6, 12.4, 15.2):
            b.add("cabin", K.lathe("dome", [(.10, 0), (.09, .022), (.06, .040), (0, .045)], D(x, rf(x, .25), sd * .25), F.dir(0, -1), m["lamp"], 12, caps=False))
        for x in (8.2, 13.8):
            wy = CORE.half(x, 2.25)
            b.add("cabin", box("aid", (x, 2.25, sd * (wy - .05)), (.30, .22, .10), m["olive"], .012), box("aidx", (x, 2.25, sd * (wy - .1015)), (.10, .030, .003), m["pred"]), box("aidy", (x, 2.25, sd * (wy - .1015)), (.030, .10, .003), m["pred"]))
        # guide rails of the pallet system with their locks, and two lanes of rollers a side
        b.add("cabin", box("grl", ((5.7 + CAB_X1) / 2, FLOOR + .045, sd * 1.145), (CAB_X1 - 5.7, .085, .035), m["pmetal"], 0), box("grt", ((5.7 + CAB_X1) / 2, FLOOR + .085, sd * 1.130), (CAB_X1 - 5.7, .012, .065), m["pmetal"], 0))
        for i in range(11):
            b.add("cabin", box("lck", (6.2 + 1.02 * i, FLOOR + .060, sd * 1.19), (.20, .07, .07), m["yellow" if i % 5 == 0 else "pdark"], .006))
    rollers(b, "cabin", 5.75, CAB_X1 + .30, lambda x: FLOOR, (-.80, -.28, .28, .80))


def rollers(b, node, x0, x1, y, lanes, step=.41):
    """Conveyor channels on the floor with their steel rollers."""
    m = b.m
    for s in lanes:
        for t in (-.075, .075):
            b.add(node, S.mesh_object("rch", [D(x, y(x) + h, s + t + k) for x in (x0, x1) for h, k in ((0, -.008), (.050, -.008), (.050, .008), (0, .008))], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (0, 1, 2, 3), (4, 5, 6, 7)], m["steel"], False))
            S.fix_normals(b.nodes[node][-1])
        n = int((x1 - x0) / step)
        for i in range(n):
            x = x0 + (x1 - x0) * (i + .5) / n
            b.add(node, tube("rol", [(x, y(x) + .038, s - .066), (x, y(x) + .038, s + .066)], .022, m["chrome"], 6))


def seats(b):
    """Red web seats along both walls, let down; folded up against the wall when there is cargo."""
    m = b.m
    x0, x1 = SEATS_X[0] - .26, SEATS_X[-1] + .26
    n = len(SEATS_X)
    wl = lambda y: CORE.half(10.0, y)          # noqa: E731
    for sd in (1, -1):
        f, r = 1.21, 1.60
        vs, fs = [], []
        for i in range(2 * n + 1):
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
        b.add("seats", pan)
        b.add("seats", tube("bf", [(x0 - .03, PAN_Y - .010, sd * f), (x1 + .03, PAN_Y - .010, sd * f)], .018, m["pmetal"], 6), tube("br", [(x0 - .03, PAN_Y - .016, sd * r), (x1 + .03, PAN_Y - .016, sd * r)], .016, m["pmetal"], 6))
        for i in range(9):
            x = x0 + .05 + (x1 - x0 - .10) * i / 8
            b.add("seats", tube("leg", [(x, PAN_Y - .02, sd * f), (x, FLOOR, sd * (f + .01))], .012, m["pmetal"], 6))
        top = 1.92
        b.add("cabin", tube("pipe", [(x0 - .1, top, sd * (wl(top) - .045)), (x1 + .1, top, sd * (wl(top) - .045))], .015, m["pmetal"], 6))
        # open web backs: uprights and three cross bands
        for x in SEATS_X:
            for u in (-.17, .17):
                vs = [D(x + u + k * .022, y, sd * s) for y, s in ((PAN_Y, r + .01), (1.35, wl(1.35) - .11), (top, wl(top) - .05)) for k in (-1, 1)]
                b.add("seats", S.mesh_object("web", vs + [], [(0, 1, 3, 2), (2, 3, 5, 4)], m["red2"], False))
                S.solidify(b.nodes["seats"][-1], .006)
                S.apply_mods(b.nodes["seats"][-1])
                S.fix_normals(b.nodes["seats"][-1])
            b.add("seats", box("belt", (x, PAN_Y + .006, sd * 1.42), (.40, .006, .045), m["strap"]), box("bkl", (x + .02, PAN_Y + .013, sd * 1.42), (.055, .014, .05), m["pmetal"]))
        for y in (1.02, 1.30, 1.62):
            s = r + (wl(1.35) - .11 - r) * min((y - PAN_Y) / (1.35 - PAN_Y), 1) if y < 1.35 else wl(1.35) - .11 + (wl(top) - .05 - wl(1.35) + .11) * (y - 1.35) / (top - 1.35)
            b.add("seats", box("webx", ((x0 + x1) / 2, y, sd * (s - .006)), (x1 - x0, .050, .008), m["red2"]))
        # stowed: rolled up under the pipe and strapped
        b.add("stowed", tube("roll", [(x0, 1.70, sd * (wl(1.7) - .10)), ((x0 + x1) / 2, 1.69, sd * (wl(1.7) - .10)), (x1, 1.70, sd * (wl(1.7) - .10))], .075, m["red"], 9))
        for i in range(14):
            x = x0 + .2 + (x1 - x0 - .4) * i / 13
            b.add("stowed", tube("rst", [(x, top, sd * (wl(top) - .05)), (x, 1.72, sd * (wl(1.7) - .185)), (x, 1.61, sd * (wl(1.7) - .10)), (x, 1.72, sd * (wl(1.7) - .02))], .012, m["strap"], 4))


def tail(b):
    """Aft of the hinge the frames are bare: ribs, pipes, bottles, the ramp's jacks, the door's rails."""
    m = b.m
    edge = lambda x: max(H.HINGE[1] + H.SLOPE * (x - H.HINGE[0]) + .06, FLOOR)          # noqa: E731
    for i in range(12):
        x = 17.95 + .52 * i
        b.add("cabin", o.band(CORE, x, .045, .070, m["prim"], 14, max(CORE.sec(x)[0] + .03, edge(x))))
    for sd in (1, -1):
        w = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731,B023
        for y, r_, mat in ((2.90, .020, "pmetal"), (2.80, .012, "pmetal"), (2.70, .012, "prim"), (2.55, .016, "pmetal"), (2.42, .010, "pred")):
            b.add("cabin", tube("line", [w(17.4, y, .03), w(17.8, y, .085), w(19.4, y, .085), w(20.8, y + .06, .085), w(22.0, y + .40, .085)], r_, m[mat], 6))
        # ramp jacks
        b.add("cabin", tube("act", [(18.55, 2.05, sd * 1.70), (19.20, 1.20, sd * 1.66)], .055, m["pmetal"], 12), tube("actb", [(18.48, 2.14, sd * 1.70), (18.57, 2.02, sd * 1.70)], .066, m["pdark"], 10))
        b.add("cabin", box("man", w(18.70, 2.30, .10), (.36, .24, .14), m["pgrey"], .012))
        for x, y, mat in ((18.05, 1.62, "pred"), (19.65, 2.25, "prim"), (19.95, 2.25, "prim")):
            b.add("cabin", tube("acc", [w(x, y - .18, .16), w(x, y + .18, .16)], .068, m[mat], 12), box("acs", w(x, y, .08), (.16, .025, .16), m["pdark"]))
        b.add("cabin", K.lathe("tl", [(.10, 0), (.09, .025), (0, .045)], D(19.0, o.roof(19.0, .8, CORE), sd * .8), F.dir(0, -1), m["lamp"], 12, caps=False))
        for y, mat in ((2.38, "red_lamp"), (2.26, "green_lamp")):          # jump lights by the doors
            b.add("cabin", box("jmp", (17.72, y, sd * (CORE.half(17.72, y) - .03)), (.10, .09, .06), m[mat], .006))


def ramp(b):
    m = b.m
    sl = H.SLOPE
    ln = math.hypot(1, sl)
    top = lambda x, s, d=.003: (x - sl / ln * d, H.HINGE[1] + sl * (x - H.HINGE[0]) + d / ln, s)          # noqa: E731
    xa, xb = H.HINGE[0] + .03, H.R_END[0] - .02
    n = 4
    hw = 1.53
    for i in range(n):
        a, c = xa + (xb - xa) * i / n, xa + (xb - xa) * (i + 1) / n
        for p, q in ((-1, -.33), (-.33, .33), (.33, 1)):
            b.add("ramp", o.quad(b, "floor", [D(*top(c, p * hw)), D(*top(c, q * hw)), D(*top(a, q * hw)), D(*top(a, p * hw))]))
    y = lambda x: top(x, 0)[1]          # noqa: E731
    rollers(b, "ramp", xa + .06, xb - .06, y, (-.80, -.28, .28, .80))
    for sd in (1, -1):
        c0, c1 = top(xa + .06, sd * 1.145, .045), top(xb - .10, sd * 1.145, .045)
        b.add("ramp", tube("rgr", [c0, c1], .030, m["pmetal"], 6))
        b.add("ramp", tube("rjk", [top(19.20, sd * 1.40, .02), top(19.20, sd * 1.56, .06)], .035, m["pmetal"], 8))
        # the toes: small wedges that bridge from ramp to ground
        b.add("ramp", box("toe", top(xb + .06, sd * .78, -.02), (.34, .035, .62), m["steel_d"], .006, math.degrees(math.atan(sl))))
    # the cargo door's inside: cross beams
    for t in (.10, .32, .54, .76, .95):
        x = H.R_END[0] + (H.D_END[0] - H.R_END[0]) * t
        yy = H.R_END[1] + (H.D_END[1] - H.R_END[1]) * t
        wd = min(CORE.half(min(x, 24.0), yy + .3), 1.50) - .06
        b.add("rdoor", tube("dbm", [(x, yy + .015, -wd), (x, yy + .015, wd)], .034, m["prim"], 6))


# --- the crew --------------------------------------------------------------------------------------------------
class YokeRig(C.Rig):
    """A wheel on a column: the wheel turns for roll and rides on the column, which tips for pitch."""

    def moved(self, ob, clip, f, p):
        col = getattr(ob, "name", "").replace("Cyclic", "Column") if ob else ""
        if clip == "Cyclic_Pitch" and "Column" in col and col in bpy.data.objects:
            return super().moved(bpy.data.objects[col], clip, f, p)
        return super().moved(ob, clip, f, p)


def crew(b, root):
    m = b.m
    rig = b.rig = YokeRig("C130", root)
    up = lambda x, y, s: D(x, y, s)          # noqa: E731
    todo = []
    levers = [tube("thr", [(*_drum(-14, -.03), -.165 + .050 * i), (*_drum(-14, .085), -.165 + .050 * i)], .0075, m["pmetal"], 6) for i in range(4)]
    kx, ky = _drum(-14, .115)
    levers += [K.lathe("thk", [(0, -.0235), (.026, -.0235), (.033, -.016), (.033, .016), (.026, .0235), (0, .0235)], up(kx, ky, -.165 + .050 * i), F.dir(0, 0, 1), m["black"], 14, caps=False) for i in range(4)]
    thr = C.join("C130_Collective_L", levers)
    rig.collective(thr, up(QX, QY, -.09), -math.radians(32))
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = b.pans[nm]
        s = sd * SEAT_S
        base = up(2.30, DECK + .02, s)
        hub = up(2.50, 2.415, s)
        col = C.join("C130_Column_" + nm, [C.limb("cb", [(base, .07), (base + Vector((0, 0, .06)), .05), (base + Vector((0, 0, .10)), .034)], m["pdark"]), C.limb("ct", [(base, .030), (base.lerp(hub, .5) + Vector((0, .03, 0)), .030), (hub + Vector((0, .07, -.03)), .034)], m["pdark"], 10), C.limb("ch", [(hub + Vector((0, .10, -.02)), .045), (hub + Vector((0, .02, 0)), .040)], m["pdark"], 12)])
        C.settle(col, base, root)
        rig.moves[col] = {"Cyclic_Pitch": (0, -.12, .12)}
        # the wheel: a ram's horn, open at the top, thick grips either side
        R = .175
        rim = [hub + Vector((R * math.sin(math.radians(a)) * 1.06, -.035, -R * math.cos(math.radians(a)) * .80 + .055)) for a in range(-128, 129, 16)]
        parts = [S.tube("rim", rim, .015, 8, m["black"], True)]
        for k in (-1, 1):
            parts.append(S.tube("grp", [hub + Vector((k * R * 1.055, -.035, -.045)), hub + Vector((k * R * 1.06, -.035, .06)), hub + Vector((k * R * .98, -.035, .135))], .021, 8, m["black"], True))
            parts.append(S.tube("spk", [hub, hub + Vector((k * R * .5, -.03, .010)), hub + Vector((k * R * 1.04, -.035, .015))], .014, 6, m["pdark"], True))
            parts.append(S.box("btn", hub + Vector((k * R * .96, -.045, .158)), (.022, .026, .022), m["pred"] if k * sd > 0 else m["pgrey"]))
        parts.append(K.lathe("hbc", [(0, -.03), (.042, -.028), (.046, .0), (.040, .03), (0, .03)], hub + Vector((0, -.022, 0)), (0, 1, 0), m["pdark"], 14, caps=False))
        parts.append(S.box("chk", hub + Vector((0, -.055, .030)), (.12, .006, .13), m["pgrey"]))
        wh = C.join("C130_Cyclic_" + nm, parts)
        C.settle(wh, hub, col)
        rig.moves[wh] = {"Cyclic_Roll": (1, -.9, .9)}
        g = lambda k: hub + Vector((k * R * 1.055, -.035, .03))          # noqa: E731,B023
        feet = []
        for k in (1, -1):
            ft = up(2.06, DECK + .17, s + k * .13)
            ped, piv = C.build_pedal("C130_Pedal_%s%s" % (nm, "R" if k > 0 else "L"), ft, m["dark"], m["metal"], .16)
            rig.pedal(ped, piv, k)
            feet.append((ped, ft))
        hands = ((thr, up(kx, ky, -.09)), (wh, g(-1))) if nm == "L" else ((wh, g(1)), (wh, g(-1)))
        todo.append(("C130_Pilot_" + nm, pan, hands, feet))
    rig.key()
    for name, pan, hands, feet in todo:
        body = C.join(name, C.aviator(name, pan, m["flight_suit"], m["canvas"], m["skin_face"], m["helmet"], m["dark"]))
        C.settle(body, pan, root)
        rig.crew(body, pan, hands, feet, m["flight_suit"], m["dark"], m["dark"])

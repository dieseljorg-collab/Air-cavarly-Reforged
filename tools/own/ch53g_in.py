"""The CH-53G's inside: the crew's flight deck a step above the hold, the black panel with either pilot's
instruments round the engine block, mesh seats, pale quilts, two rows of folding troop seats facing each
other, the bare tail frames, the ramp and the upper door."""
import math

import bpy
from mathutils import Vector

import ch53g_hull as H
import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
from ch53g_hull import BULK, CORE, D, F, FLOOR, box, o, shell, tube

PIT_Y = .800
SEAT_X, SEAT_Y, SEAT_S = 1.500, 1.200, .560
PANEL_W, PANEL_H = 1.52, .440
PANEL_X, PANEL_Y, PANEL_TILT = .790, 1.470, 8.0
CON_W = .440
QUILT = H.QUILT
CAB_X1 = BULK + 16 * QUILT                    # 11.22, the ramp's hinge
SEATS_X = [3.82 + .52 * i for i in range(14)]
HIP_S, PAN_Y = .79, FLOOR + .425


def cockpit(b):
    m = b.m
    o.deck(b, "pit", .98, BULK, PIT_Y, .45, 4, lambda x: CORE.half(x, PIT_Y) + .02, "pfloor")
    w = CORE.half(.98, PIT_Y)
    b.add("pit", box("lip", (.98, PIT_Y - .03, 0), (.02, .058, 2 * w - .03), m["pit"]))
    fl = D(SEAT_X, PIT_Y, 0).z
    b.pans, b.live = {}, []
    ms = dict(m)
    ms["cushion"], ms["seat"] = m["mesh_c"], m["pdark"]
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, ms))
        for t in (-.18, .18):
            b.add("pit", tube("rail", [(SEAT_X - .32, PIT_Y + .018, sd * SEAT_S + t), (SEAT_X + .36, PIT_Y + .018, sd * SEAT_S + t)], .016, m["pmetal"], 6))
            b.add("pit", tube("post", [(1.895, PIT_Y + .01, sd * SEAT_S + t), (1.875, 2.02, sd * SEAT_S + t)], .020, m["pdark"], 8))
        for y in (1.28, 1.86):
            b.add("pit", tube("postx", [(1.885, y, sd * SEAT_S - .19), (1.885, y, sd * SEAT_S + .19)], .015, m["pmetal"], 6))
        for t in (-.135, .135):          # heel troughs run down over the chin windows to the pedals
            pts = [(.98, PIT_Y + .004, .075), (.86, PIT_Y + .010, .070), (.74, PIT_Y + .06, .055), (.64, PIT_Y + .16, .040)]
            vs = [D(x, y, sd * SEAT_S + t + k * hw) for x, y, hw in pts for k in (-1, 1)]
            tr = S.mesh_object("trough", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(3)], m["pit"], True)
            S.solidify(tr, .010)
            S.apply_mods(tr)
            S.fix_normals(tr)
            b.add("pit", tr)
        lim = CORE.half(.65, PIT_Y + .18) - .01
        b.add("pit", tube("pshaft", [(.65, PIT_Y + .18, sd * (SEAT_S - .27)), (.65, PIT_Y + .18, sd * min(SEAT_S + .27, lim))], .018, m["pdark"], 8))
        for t in (-.18, .18):
            b.add("pit", tube("pbr", [(.64, PIT_Y + .17, sd * SEAT_S + t), (.56, PIT_Y + .05, sd * SEAT_S + t * .9), (.50, max(H.belly(.50, .5) + .06, PIT_Y - .25), sd * (SEAT_S - .08) + t * .7)], .011, m["pdark"], 6))
        wall = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        b.add("pit", box("jet", wall(1.35, 1.42, .022), (.30, .045, .03), m["yellow"], .006))
        for k in (-.4, .4, 1.2):
            b.add("pit", box("jets", wall(1.35 + (k - .4) * .09, 1.42, .0375), (.034, .047, .004), m["black"], 0, 28))
        b.add("pit", box("mapc", wall(1.90, 1.12, .045), (.18, .28, .07), m["pgrey"], .010), box("mapd", wall(1.90, 1.25, .050), (.15, .09, .05), m["white"], .004))
        b.add("pit", box("ics", wall(1.93, 1.72, .045), (.10, .17, .07), m["pdark"], .008))
        b.add("pit", tube("lead", [wall(1.93, 1.64, .05), wall(1.96, 1.42, .09), wall(1.90, 1.50, .12), wall(1.86, 1.75, .10)], .007, m["black"], 5))
        b.add("pit", tube("sill", [wall(x, 1.49, .008) for x in (1.02, 1.3, 1.6, 1.9)], .015, m["pdark"], 7))
        # the side console beside each seat: a slim box with an air outlet
        b.add("pit", box("scon", (1.42, PIT_Y + .16, sd * (CORE.half(1.42, PIT_Y + .1) - .085)), (.62, .30, .13), m["pdark"], .012))
        b.add("pit", K.lathe("gasp", [(.032, 0), (.032, .02), (.022, .026), (0, .012)], D(1.22, PIT_Y + .31, sd * (CORE.half(1.42, PIT_Y + .1) - .085)), F.dir(0, 1), m["pmetal"], 12, caps=False))
    main_panel(b)
    console(b)
    overhead(b)
    companion(b)


# What the full cockpit replaces for the player goes into the node "panel".
def main_panel(b):
    m = b.m
    w, h = PANEL_W, PANEL_H
    f = b.panel_face = P.Face(D(PANEL_X, PANEL_Y, 0), math.radians(PANEL_TILT))
    lo, hi = -h / 2, h / 2
    out = [(-w / 2, lo + .07), (-w / 2 + .05, lo), (w / 2 - .05, lo), (w / 2, lo + .07), (w / 2, hi - .10), (w / 2 - .08, hi - .02), (w / 2 - .18, hi), (-w / 2 + .18, hi), (-w / 2 + .08, hi - .02), (-w / 2, hi - .10)]
    b.add("panel", o.face_poly(b, "pMain", f, w, h, out))
    n = len(out)
    c = [f.p(u, v, 0) for u, v in out] + [f.p(u * .985, v, -.09) for u, v in out]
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
    # glare shield: one long flat hood, its corners rounded down
    path = [(-w / 2 - .012, hi - .13), (-w / 2 - .008, hi - .085), (-w / 2 + .03, hi - .035), (-w / 2 + .10, hi + .000), (-w / 2 + .20, hi + .018), (-.40, hi + .022), (-.18, hi + .024), (0, hi + .024)]
    path += [(-u, v) for u, v in reversed(path[:-1])]
    vs, fs = [], []
    for u, v in path:
        dp = .02 + .115 * min(max((v - hi + .13) / .13, 0), 1)
        k = .020 / max(math.hypot(u, v), .2)
        vs += [f.p(u, v, -.10), f.p(u, v + .010, dp), f.p(u * (1 - k), v - .012, dp + .004), f.p(u * (1 - k), v - .010, -.05)]
    for i in range(len(path) - 1):
        for j in range(4):
            q = (j + 1) % 4
            fs.append((i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j))
    fs += [(0, 1, 2, 3), tuple(4 * (len(path) - 1) + j for j in (3, 2, 1, 0))]
    ob = S.mesh_object("hood", vs, fs, m["hood"], True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    b.add("pit", ob)
    for u in (-.60, -.36, -.12, .12, .36, .60):
        b.add("pit", f.box("fl", u, hi + (.004 if abs(u) < .5 else -.022), .07, (.05, .016, .045), m["pdark"], .004))
    # shelf from the hood to the foot of the windscreen
    top = PANEL_Y + hi
    rows = []
    for x, y in ((.80, top + .020), (.72, top + .024), (.66, top + .020), (.60, top + .000), (.54, top - .030)):
        rows.append((x, y, max(min(CORE.half(x, y) + .03, w / 2 - .02), .05)))
    vs = [D(x, y, k * s) for x, y, s in rows for k in (-1, 1)]
    ob = S.mesh_object("shelf", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(rows) - 1)], m["hood"], True)
    if ob.data.polygons[0].normal.z < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    b.add("pit", box("cmpb", (.76, top + .045, 0), (.08, .030, .09), m["pdark"], .006), box("cmp", (.77, top + .095, 0), (.075, .080, .085), m["pdark"], .012))
    b.add("panel", box("cmpf", (.8095, top + .100, 0), (.004, .032, .056), m["pgrey"]))
    for sd in (1, -1):
        b.add("pit", tube("pst", [(.78, 1.27, sd * .66), (.74, 1.02, sd * .70), (.90, PIT_Y - .02, sd * .78)], .014, m["pdark"], 7))
        b.add("pit", tube("loom", [(.74, 1.40, sd * .33), (.67, 1.22, sd * .30), (.72, .92, sd * .27)], .022, m["black"], 7))


HEAD = ((.830, 1.255), (1.000, 1.080))
LOW = ((1.000, 1.080), (1.840, 1.035))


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
        b.add(node, tube("grd", [at(u, v - .018, .002), at(u, v + .016, .012)], .010, m["pred"], 4))
    for u, v in a.toggles[region]:
        b.add(node, tube("tg", [at(u, v), at(u, v + .004, .018)], .003, m["pmetal"], 4))
    return at


def console(b):
    """The sloping head under the panel and the long run between the seats, both on one box."""
    m = b.m
    _run(b, "pHead", *HEAD, CON_W)
    at = _run(b, "pLow", *LOW, CON_W)
    e = CON_W / 2
    b.add("pit", box("kick", (.735, 1.20, 0), (.02, .26, CON_W + .04), m["pdark"]))
    (x0, y0), (x1, y1), (x2, y2) = HEAD[0], HEAD[1], LOW[1]
    b.add("pit", K.prism_side("cbox", F, [(x0, y0 - .003), (x1, y1 - .003), (x2, y2 - .003), (x2 + .03, PIT_Y), (x0 + .10, PIT_Y), (x0 - .03, y0 - .20)], -e, e, m["pit"]))
    # the crew chief's jump seat folded against the console's after end
    b.add("pit", box("jseat", (1.93, PIT_Y + .23, 0), (.05, .30, .36), m["mesh_c"], .015), tube("jsl", [(1.965, PIT_Y + .06, -.16), (1.965, PIT_Y + .40, -.16), (1.965, PIT_Y + .40, .16), (1.965, PIT_Y + .06, .16)], .010, m["pmetal"], 6))
    b.add("pit", tube("pbk", [at(.330, .10, 0), at(.330, .12, .05)], .010, m["pmetal"], 7), tube("pbt", [at(.290, .12, .052), at(.370, .12, .052)], .012, m["yellow"], 8))


def overhead(b):
    m, a = b.m, b.atlas
    r = a.regions["pOver"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    x0, y0, x1, y1 = 1.200, 2.385, 1.720, 2.470
    ln = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
    pt = lambda u, v, d=0.0: (x0 + ux * ln * v / h + uy * d, y0 + uy * ln * v / h - ux * d, u - w / 2)          # noqa: E731
    q = o.quad(b, "pOver", [D(*pt(0, h)), D(*pt(w, h)), D(*pt(w, 0)), D(*pt(0, 0))])
    if q.data.polygons[0].normal.z > 0:
        q.data.flip_normals()
    b.add("panel", q)
    ceil = lambda x: H.roof(x, .24, CORE) + .02          # noqa: E731
    vs = [D(*pt(u, v, -.003)) for u, v in ((0, 0), (w, 0), (w, h), (0, h))] + [D(x, ceil(x), s) for x, s in ((x0 + .03, -w / 2), (x0 + .03, w / 2), (x1 + .04, w / 2), (x1 + .04, -w / 2))]
    bx = S.mesh_object("ovb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pdark"], False)
    S.fix_normals(bx)
    b.add("pit", bx)
    b.add("pit", tube("ovr", [pt(0, 0, .002), pt(0, h, .002), pt(w, h, .002), pt(w, 0, .002), pt(0, 0, .002)], .010, m["pdark"], 6))
    g = lambda u, v, d=0.0: pt(u, h - v, d)          # noqa: E731
    for u, v in a.toggles["pOver"]:
        b.add("panel", tube("tg", [g(u, v), g(u, v - .005, .018)], .003, m["pmetal"], 4))
    for u, v, r_, hh in a.knobs["pOver"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .90, hh), (0, hh)], D(*g(u, v)), F.dir(uy, -ux), m["pgrey"], 10, smooth=False, caps=False))
    for u, v in a.guards["pOver"]:
        b.add("panel", tube("grd", [g(u, v + .016, .004), g(u, v - .018, .014)], .010, m["pred"], 4))
    # the two speed control levers and the red fire handles hang from its front
    for sd in (-1, 1):
        u = w / 2 + sd * .045
        b.add("panel", tube("ecl", [g(u, h - .10, 0), g(u, h - .06, .085)], .007, m["pmetal"], 6), S.uv_sphere("eck", D(*g(u, h - .058, .092)), .019, 10, 8, m["pdark"]))
        u = w / 2 + sd * .145
        b.add("panel", tube("fhs", [g(u, h - .03, 0), g(u, h - .03, .03)], .006, m["pmetal"], 6), tube("fht", [g(u - .035, h - .03, .034), g(u + .035, h - .03, .034)], .011, m["pred"], 8))
    b.add("pit", tube("rbk", [(1.60, 2.48, .30), (1.30, 2.36, .30), (1.24, 2.33, .30)], .013, m["pdark"], 8), tube("rbh", [(1.25, 2.335, .26), (1.21, 2.315, .26), (1.21, 2.315, .34), (1.25, 2.335, .34), (1.25, 2.335, .26)], .009, m["pred"], 6))
    for sd in (1, -1):
        b.add("pit", tube("lamp", [(1.86, 2.55, sd * .30), (1.85, 2.35, sd * .32), (1.76, 2.28, sd * .33)], .018, m["pdark"], 8, [.009, .012, .022]))


def companion(b):
    """The bulkhead between flight deck and hold: open doorway, relay boxes to port, quilt to starboard."""
    m = b.m
    x0, x1 = BULK - .03, BULK + .10
    yt = lambda s: H.roof(BULK + .1, s, CORE) + .02          # noqa: E731
    door = .33
    head = 2.20
    for sd in (1, -1):
        prof = [(y, s) for y, s in CORE.side(BULK + .06, 40) if s >= door and y > FLOOR - .01]
        pts = [(FLOOR - .01, door)] + [(y, s + .02) for y, s in prof] + [(yt(door), door)]
        n = len(pts)
        vs = [D(x, y, sd * s) for x in (x0, x1) for y, s in pts]
        ob = S.mesh_object("bulk", vs, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m["quiltc"], False)
        S.fix_normals(ob)
        b.add("cabin", ob)
    b.add("cabin", box("lint", (BULK + .035, (head + yt(0)) / 2, 0), (.13, yt(0) - head, 2 * door), m["quiltc"], .0))
    b.add("cabin", box("step", (BULK + .01, (PIT_Y + FLOOR) / 2 - .003, 0), (.03, PIT_Y - FLOOR - .004, 2 * door), m["pdark"]))
    b.add("cabin", box("step2", (BULK + .16, FLOOR + .21, 0), (.24, .025, .50), m["pmetal"], .004), *[tube("stl", [(BULK + .27, FLOOR + .20, s), (BULK + .22, FLOOR, s)], .012, m["pmetal"], 5) for s in (-.22, .22)])
    b.add("cabin", tube("dfr", [(x1 + .004, FLOOR, -door), (x1 + .004, head - .03, -door), (x1 + .004, head, -door + .03), (x1 + .004, head, door - .03), (x1 + .004, head - .03, door), (x1 + .004, FLOOR, door)], .016, m["pmetal"], 6))
    q = o.quad(b, "rack", [D(x1 + .003, FLOOR + .06, -1.10), D(x1 + .003, FLOOR + .06, -.37), D(x1 + .003, 1.95, -.37), D(x1 + .003, 1.95, -1.10)])
    if q.data.polygons[0].normal.y > 0:
        q.data.flip_normals()
    b.add("cabin", q)
    for s, y, w, h, mat in ((-.56, .62, .30, .24, "pdark"), (-.90, .62, .30, .20, "pgrey"), (-.52, .96, .22, .20, "pit"), (-.83, .98, .32, .24, "pdark")):
        b.add("cabin", box("lru", (x1 + .045, y, s), (.09, h, w), m[mat], .008))
        b.add("cabin", tube("lruh", [(x1 + .09, y, s - .05), (x1 + .115, y, s - .04), (x1 + .115, y, s + .04), (x1 + .09, y, s + .05)], .005, m["pmetal"], 5))
    b.add("cabin", tube("rloom", [(x1 + .02, 1.15, -.43), (x1 + .05, 1.30, -.49), (x1 + .04, 1.75, -.45), (x1 + .02, 2.15, -.47)], .022, m["black"], 7))
    q = o.quad(b, "quilt", [D(x1 + .003, FLOOR + .06, .37), D(x1 + .003, FLOOR + .06, 1.10), D(x1 + .003, 1.95, 1.10), D(x1 + .003, 1.95, .37)])
    if q.data.polygons[0].normal.y > 0:
        q.data.flip_normals()
    b.add("cabin", q)
    b.add("cabin", box("pock", (x1 + .012, 1.36, .78), (.024, .46, .48), m["cloth"], .008))
    b.add("cabin", tube("ext", [(x1 + .07, 1.42, .43), (x1 + .07, 1.76, .43)], .052, m["pred"], 12), tube("extn", [(x1 + .07, 1.76, .43), (x1 + .07, 1.84, .43)], .018, m["pmetal"], 6), box("extc", (x1 + .03, 1.60, .43), (.05, .03, .12), m["pmetal"]))


def cabin(b):
    m = b.m
    wall = lambda y, x=6.0: CORE.half(x, y)          # noqa: E731
    o.deck(b, "cabin", BULK, CAB_X1, FLOOR, .936, 2, lambda x: CORE.half(x, FLOOR) + .02, "floor")
    for i in range(0, 17, 2):
        b.add("cabin", o.band(CORE, BULK + .13 if i == 0 else BULK + i * QUILT, .045, .028, m["quiltc"], 15, FLOOR))
    roof = lambda x, s: H.roof(x, s, CORE)          # noqa: E731
    seats(b)
    for sd in (1, -1):
        b.add("cabin", tube("duct", [(3.55, roof(3.55, .90) - .055, sd * .88), (7.3, roof(7.3, .90) - .055, sd * .88), (11.1, roof(11.1, .90) - .055, sd * .88)], .050, m["pgrey"], 8))
        b.add("cabin", tube("cab", [(2.5, roof(2.5, .3) - .012, sd * .30), (7.0, roof(7, .3) - .012, sd * .30), (12.6, roof(12.6, .3) - .012, sd * .30)], .016, m["pdark"], 6))
        for x in (3.2, 5.4, 7.7, 10.0):
            b.add("cabin", K.lathe("dome", [(.075, 0), (.068, .018), (.045, .034), (0, .038)], D(x, roof(x, .5), sd * .5), F.dir(0, -1), m["lamp"], 12, caps=False))
        for x in (4.7, 9.4):
            y = 2.10
            b.add("cabin", box("aid", (x, y, sd * (wall(y) - .045)), (.24, .18, .09), m["olive"], .012), box("aidw", (x, y, sd * (wall(y) - .0915)), (.09, .09, .003), m["white"]), box("aidx", (x, y, sd * (wall(y) - .0935)), (.065, .020, .003), m["pred"]), box("aidy", (x, y, sd * (wall(y) - .0935)), (.020, .065, .003), m["pred"]))
        b.add("cabin", tube("dl", [(3.52, 1.90, sd * (wall(1.9) - .05)), (3.55, 1.45, sd * (wall(1.45) - .08)), (3.50, 1.20, sd * (wall(1.2) - .06)), (3.56, 1.40, sd * (wall(1.4) - .12))], .007, m["black"], 5))
    b.add("cabin", tube("tun", [(2.6, roof(2.6, 0) - .012, 0), (12.6, roof(12.6, 0) - .012, 0)], .030, m["pgrey"], 8))
    x = 3.0
    while x < 11.0:
        for s in (-.42, .42):
            b.add("cabin", K.lathe("tie", [(.042, 0), (.038, .007), (.020, .007), (.015, .002)], D(x, FLOOR, s), F.dir(0, 1), m["pmetal"], 8, caps=False))
        x += 1.04
    tail(b)


def seats(b):
    """Canvas benches slung on tubes along both walls, webbing backs hung from a pipe."""
    m = b.m
    x0, x1 = SEATS_X[0] - .26, SEATS_X[-1] + .26
    for sd in (1, -1):
        f, r = .555, 1.020
        n = 14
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
        b.add("cabin", pan)
        b.add("cabin", tube("bf", [(x0 - .03, PAN_Y - .010, sd * f), (x1 + .03, PAN_Y - .010, sd * f)], .017, m["pmetal"], 7), tube("br", [(x0 - .03, PAN_Y - .016, sd * r), (x1 + .03, PAN_Y - .016, sd * r)], .015, m["pmetal"], 6))
        top = 1.86
        w = lambda y: CORE.half(7.0, y)          # noqa: E731
        b.add("cabin", tube("pipe", [(x0 - .1, top, sd * (w(top) - .035)), (x1 + .1, top, sd * (w(top) - .035))], .013, m["pmetal"], 6))
        for i in range(8):
            x = x0 + .05 + (x1 - x0 - .10) * i / 7
            b.add("cabin", tube("leg", [(x, PAN_Y - .02, sd * f), (x, FLOOR, sd * (f + .02))], .011, m["pmetal"], 6))
            b.add("cabin", tube("spr", [(x, PAN_Y - .02, sd * f), (x, PAN_Y - .02, sd * r), (x, FLOOR + .24, sd * (w(FLOOR + .24) - .01))], .010, m["pmetal"], 5))
        for x in SEATS_X:
            s0, s1 = r + .012, w(1.58) - .030
            vs = [D(x + u * .245, y, sd * s) for y, s in ((PAN_Y + .005, s0), (PAN_Y + .31, s0 + (s1 - s0) * .55), (PAN_Y + .69, s1)) for u in (-1, 1)]
            bk = S.mesh_object("back", vs, [(0, 1, 3, 2), (2, 3, 5, 4)], m["red"], False)
            S.solidify(bk, .010)
            S.apply_mods(bk)
            S.fix_normals(bk)
            b.add("cabin", bk)
            for u in (-.17, 0, .17):
                b.add("cabin", box("strp", (x + u, (PAN_Y + .68 + top) / 2, sd * (w(1.66) - .032)), (.030, top - PAN_Y - .66, .004), m["red2"]))
            b.add("cabin", box("belt", (x, PAN_Y + .006, sd * .83), (.40, .006, .045), m["strap"]), box("bkl", (x + .02, PAN_Y + .013, sd * .83), (.055, .014, .05), m["pmetal"]))


def tail(b):
    """Aft of the hinge the frames are bare: ribs, pipes, bottles, the ramp's jacks."""
    m = b.m
    lip = lambda x: max(H.HINGE[1] + H.SLOPE * (x - H.HINGE[0]) + .10 if x < 13.4 else 1.22 + (x - 13.4) * .43, FLOOR)          # noqa: E731
    for x in (11.62, 12.05, 12.48, 12.91, 13.34, 13.77, 14.2, 14.63, 15.06):
        b.add("cabin", o.band(CORE, x, .040, .045, m["prim"], 14, max(CORE.sec(x)[0] + .02, lip(x))))
    for sd in (1, -1):
        w = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        for y, r_, mat in ((2.08, .016, "pmetal"), (2.00, .010, "pmetal"), (1.90, .010, "prim"), (1.74, .013, "pmetal"), (1.62, .008, "pred")):
            b.add("cabin", tube("line", [w(11.25, y, -.01), w(11.32, y, .050), w(12.4, y, .050), w(13.4, y + .03, .050), w(14.4, y + (.05 if y > 1.8 else .16), .050)], r_, m[mat], 6))
        b.add("cabin", tube("act", [(11.80, 1.62, sd * 1.095), (12.12, 1.14, sd * 1.100)], .038, m["pmetal"], 12), tube("actb", [(11.76, 1.68, sd * 1.095), (11.81, 1.61, sd * 1.095)], .046, m["pdark"], 10))
        b.add("cabin", box("man", w(12.70, 1.72, .055), (.28, .18, .11), m["pgrey"], .012))
        for x, y, mat in ((12.27, 1.72, "pred"), (13.10, 1.80, "prim")):
            b.add("cabin", tube("acc", [w(x, y - .13, .12), w(x, y + .13, .12)], .050, m[mat], 12), box("acs", w(x, y, .06), (.12, .02, .12), m["pdark"]))
        b.add("cabin", K.lathe("tl", [(.08, 0), (.07, .02), (0, .035)], D(12.3, H.roof(12.3, .55, CORE), sd * .55), F.dir(0, -1), m["lamp"], 12, caps=False))


FLAPS = ((-.66, .48), (0, .74), (.66, .48))
FLAP_L = .95


def ramp(b):
    m = b.m
    sl = H.SLOPE
    ln = math.hypot(1, sl)
    top = lambda x, s, d=.003: (x - sl / ln * d, H.HINGE[1] + sl * (x - H.HINGE[0]) + d / ln, s)          # noqa: E731
    xa, xb = H.HINGE[0] + .03, H.R_END[0] - .03
    half = lambda x: min(H.POD.half(x, H.HINGE[1] + sl * (x - H.HINGE[0])) - .10, 1.13)          # noqa: E731
    n = 3
    for i in range(n):
        a, c = xa + (xb - xa) * i / n, xa + (xb - xa) * (i + 1) / n
        for p, q in ((-1, 0), (0, 1)):
            b.add("ramp", o.quad(b, "floor", [D(*top(c, p * half(c))), D(*top(c, q * half(c))), D(*top(a, q * half(a))), D(*top(a, p * half(a)))]))
    for sd in (1, -1):
        b.add("ramp", tube("rrail", [top(11.45, sd * (half(11.45) + .010), .035), top(13.3, sd * (half(13.3) + .010), .035)], .018, m["pmetal"], 6))
        b.add("ramp", box("rpad", top(11.75, sd * .55, .008), (.30, .012, .25), m["black"], 0, 20))
        b.add("ramp", tube("rjk", [top(12.62, sd * (half(12.62) + .02), .02), top(12.62, sd * (half(12.62) + .02), .11)], .022, m["pmetal"], 8))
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
        b.hinges.append(D(*top(xb + .005, s, .025)))
    # the upper door's inside: three cross beams
    for t in (.15, .5, .85):
        x = H.R_END[0] + (H.D_END[0] - H.R_END[0]) * t
        y = H.R_END[1] + (H.D_END[1] - H.R_END[1]) * t
        wd = min(H.POD.half(x, y), 1.2) - .16
        b.add("rdoor", tube("dbm", [(x, y + .012, -wd), (x, y + .012, wd)], .026, m["prim"], 6))


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(SEAT_X, PIT_Y, 0).z
    spec = {"cyclic_at": ((0, y + .40, fl + .01), (0, y + .40, z + .23)), "collective_at": ((-.300, y - .12, z + .0), (-.300, y + .22, z + .12)), "pedals_at": (.13, y + .70, fl + .16)}
    b.rig = C.deck("CH53", root, b.m, (("CH53_Pilot_L", b.pans["L"]), ("CH53_Pilot_R", b.pans["R"])), spec, russian=False)

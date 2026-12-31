"""The UH-1H's inside, from photos of Huey cockpits: the black panel under its arched hood, the sloping
pedestal, the breaker panels overhead, armoured seats; behind them the quilted cabin with its canvas bench,
three single seats facing it, the transmission's box and the door gunners' wells either side of it."""
import math
import os
import subprocess

import bpy
from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
import uh1h_hull as H
from uh1h_hull import CAB_X1, CORE, D, F, FL, box, o, tube

SEAT_X, SEAT_Y, SEAT_S = 1.58, 1.150, .550
PANEL_W, PANEL_H = 1.10, .426
PANEL_X, PANEL_Y, PANEL_TILT = .835, 1.478, 5.0
PED_W, OVER_W = .40, .56
PIT_X0, QUILT_X = 1.06, 2.03                  # the floor's front lip; where black paint gives way to quilt
BOX_X, BOX_S = 3.58, .46                      # the transmission's box
ROWS = ((2.300, -1, .422), (3.200, 1, .442))    # hips, which way the backs lie, pan above the floor there
BACK = .355                                   # hip to seat back: the packs just fit
ROW_S = ((-.560, 0, .560), (-.485, 0, .485))     # three single seats forward, the bench clear of both doors aft
GUN_IN, GUN_DY, GUN_DZ = .06, -1.36, -.012                 # the old gun stations, moved to the wells
SLOPE = -.0464


def build(b, root):
    o.lining(b, ("body", "door_L", "door_R", "pdoor_L", "pdoor_R"), CORE, QUILT_X, CAB_X1, .6)
    cockpit(b)
    cabin(b)
    crew(b, root)
    guns(b, root)
    reflex_sight(b)


def cockpit(b):
    m = b.m
    o.deck(b, "pit", PIT_X0, QUILT_X, FL(PIT_X0) + .003, .485, 4, lambda x: CORE.half(x, FL(x) + .004) + .012, "pfloor", SLOPE)
    w = CORE.half(PIT_X0, FL(PIT_X0) + .01)
    b.add("pit", box("lip", (PIT_X0, FL(PIT_X0) - .022, 0), (.02, .05, 2 * w - .03), m["pit"]))
    fl = D(SEAT_X, FL(SEAT_X), 0).z
    b.pans, b.live = {}, []
    ms = dict(m)
    ms.update(cushion=m["seatpad"], seat=m["pit"], panel=m["pit"])
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, ms, armour=False))
        # the armoured back, short and close behind the frame: the troop bench's back stands right after it
        b.add("pit", K.prism_side("sback", F, K.round_poly([(1.846, 1.13), (1.874, 1.13), (1.930, 1.70), (1.902, 1.70)], .008), sd * SEAT_S - .255, sd * SEAT_S + .255, m["armour"]), *[box("swing", (SEAT_X + .08, SEAT_Y + .14, sd * SEAT_S + k * .255), (.40, .30, .03), m["armour"], .008) for k in (-1, 1)])
        # the sliding side armour outboard, seat rails
        b.add("pit", K.prism_side("sarm", F, K.round_poly([(1.36, 1.20), (1.88, 1.16), (1.95, 1.74), (1.80, 1.76), (1.70, 1.52), (1.40, 1.44)], .05), sd * (SEAT_S + .292), sd * (SEAT_S + .308), m["armour"]))
        for y in (1.27, 1.40):
            b.add("pit", tube("sarb", [(1.72, y, sd * (SEAT_S + .24)), (1.72, y, sd * (SEAT_S + .295))], .012, m["pmetal"], 6))
        for t in (-.19, .19):
            b.add("pit", tube("rail", [(SEAT_X - .32, FL(SEAT_X - .32) + .02, sd * SEAT_S + t), (SEAT_X + .40, FL(SEAT_X + .40) + .02, sd * SEAT_S + t)], .017, m["pmetal"], 6))
        b.add("pit", tube("sadj", [(SEAT_X - .02, SEAT_Y - .06, sd * SEAT_S + .245), (SEAT_X - .16, SEAT_Y - .10, sd * SEAT_S + .255)], .008, m["pmetal"], 5), S.uv_sphere("sadk", D(SEAT_X - .16, SEAT_Y - .10, sd * SEAT_S + .255), .016, 8, 6, m["pyel"]))
        # heel rests running on forward to the pedals, the shaft these stand on, its brackets
        for t in (-.135, .135):
            pts = [(1.06, FL(1.06) + .006, .070), (.95, FL(.95) + .020, .066), (.82, FL(.82) + .075, .056), (.74, FL(.74) + .165, .042)]
            vs = [D(x, y, sd * SEAT_S + t + k * hw) for x, y, hw in pts for k in (-1, 1)]
            tr = S.mesh_object("trough", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(3)], m["pdark"], True)
            S.solidify(tr, .010)
            S.apply_mods(tr)
            S.fix_normals(tr)
            b.add("pit", tr)
        y = FL(.76) + .17
        b.add("pit", tube("pshaft", [(.75, y, sd * (SEAT_S - .33)), (.75, y, sd * min(SEAT_S + .30, CORE.half(.75, y) + .01))], .019, m["pdark"], 8))
        for t in (-.24, .24):
            s = sd * SEAT_S + t
            b.add("pit", tube("pbr", [(.75, y, s), (.68, y - .10, s * .99), (.63, max(H.belly(.63, abs(s) * .9) + .03, .74), s * .9)], .013, m["pdark"], 6))
        # ventilator hose from the scoop down round behind the panel
        way = [(.455, 1.395, .800), (.52, 1.325, .775), (.60, 1.255, .735), (.665, 1.205, .670), (.705, 1.172, .585), (.722, 1.155, .490), (.735, 1.140, .390), (.745, 1.128, .280), (.75, 1.120, .180)]
        b.add("pit", tube("hose", [(x, y, sd * s) for x, y, s in way], .043, m["black"], 10))
        for (x, y, s), (x2, y2, s2) in zip(way, way[1:]):          # its wire coils
            for t in (.25, .75):
                b.add("pit", K.lathe("hcl", [(.042, -.010), (.049, 0), (.042, .010)], D(x + (x2 - x) * t, y + (y2 - y) * t, sd * (s + (s2 - s) * t)), F.dir(x2 - x, y2 - y, sd * (s2 - s)).normalized(), m["rubber"], 10, caps=False))
        wall = lambda x, y, e=0.0: (x, y, sd * (CORE.half(x, y) - e))          # noqa: E731
        # door jettison handle, map pocket, headset lead on the post behind the door
        b.add("pit", tube("jet", [wall(.985, 1.33, .005), wall(.985, 1.33, .045), wall(1.01, 1.23, .045), wall(1.01, 1.23, .005)], .009, m["pyel"], 6))
        b.add("pdoor_" + nm, box("dpk", wall(1.46, 1.06, .022), (.34, .17, .035), m["pdark"], .006), tube("dhi", [wall(1.60, 1.26, -.004), wall(1.60, 1.26, .035), wall(1.70, 1.255, .035), wall(1.70, 1.255, -.004)], .009, m["pmetal"], 6))
        b.add("pit", box("ics", wall(1.92, 1.98, .040), (.10, .13, .06), m["pdark"], .008), tube("lead", [wall(1.92, 1.92, .05), wall(1.95, 1.62, .06), wall(1.90, 1.40, .09), wall(1.90, 1.72, .10), wall(1.88, 1.90, .07)], .007, m["black"], 5))
        b.add("pit", tube("pbk", [(1.915, FL(1.915) + .01, sd * .245), (1.915, 2.20, sd * .245)], .014, m["pdark"], 7))
        # stencil along the door's front post, laid on in short lengths so it follows the curve
        a0, a1 = Vector((.922, 1.45)), Vector((1.128, 1.88))
        d = (a1 - a0).normalized()
        pr = Vector((-d.y, d.x)) * -.019 * sd
        if sd > 0:
            a0, a1 = a1, a0
        for i in range(6):
            p0, p1 = a0.lerp(a1, i / 6), a0.lerp(a1, (i + 1) / 6)
            c = [D(*wall(p.x, p.y, .006)) for p in (p0 + pr * sd, p1 + pr * sd, p1 - pr * sd, p0 - pr * sd)]
            b.add("pit", o.quad(b, "exit", c, .40 * i / 6, 0, .40 / 6, .045, "ex"))
    # seat belt reel boxes on the floor between the seats, extinguisher behind the starboard one
    b.add("pit", tube("ext", [(1.94, FL(1.94) + .03, .11), (1.94, FL(1.94) + .36, .11)], .050, m["pred"], 12), tube("extn", [(1.94, FL(1.94) + .36, .11), (1.94, FL(1.94) + .44, .11)], .018, m["pmetal"], 6), tube("extl", [(1.94, FL(1.94) + .43, .11), (1.89, FL(1.94) + .45, .11)], .010, m["pdark"], 5), box("exts", (1.94, FL(1.94) + .20, .11), (.108, .025, .108), m["pmetal"], .004))
    main_panel(b)
    pedestal(b)
    overhead(b)


# Everything on the panels that the player's full cockpit (tools/pits/uh1b_layout.py) brings itself goes
# into the node "panel": the game hides that one while the full cockpit shows.
def main_panel(b):
    m = b.m
    w, h = PANEL_W, PANEL_H
    f = b.panel_face = P.Face(D(PANEL_X, PANEL_Y, 0), math.radians(PANEL_TILT))
    lo = -h / 2
    # one arched plate: straight foot, square sides, the top following the hood
    arch = [(w / 2, .105), (w / 2 - .02, .128), (w / 2 - .13, .158), (w / 2 - .27, .184), (.14, .204), (0, h / 2)]
    out = [(-w / 2, lo + .03), (-w / 2 + .03, lo), (w / 2 - .03, lo), (w / 2, lo + .03)] + arch + [(-u, v) for u, v in reversed(arch[:-1])]
    b.add("panel", o.face_poly(b, "pMain", f, w, h, out))
    n = len(out)
    c = [f.p(u, v, 0) for u, v in out] + [f.p(u * .97, v * .97, -.10) for u, v in out]
    ob = S.mesh_object("pbody", c, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))], m["pdark"], False)
    S.fix_normals(ob)
    b.add("pit", ob)
    o.bezels(b, "panel", "pMain", f, w, h)
    b.live.append(("pMain", f, w, h))
    for u, v, s in b.atlas.dials_sq:
        for du, dv, sw, sh in ((-s, 0, .006, 2 * s + .006), (s, 0, .006, 2 * s + .006), (0, s, 2 * s, .006), (0, -s, 2 * s, .006)):
            b.add("panel", f.box("sq", u - w / 2 + du, v - h / 2 + dv, .009, (sw, sh, .012), m["pdark"]))
    for u, v, r_, hh in b.atlas.knobs["pMain"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], f.p(u - w / 2, v - h / 2), f.n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in b.atlas.toggles["pMain"]:
        b.add("panel", S.tube("tg", [f.p(u - w / 2, v - h / 2), f.p(u - w / 2, v - h / 2 + .004, .018)], .003, 4, m["pmetal"], True))
    # the hood: one arch from side to side, its cheeks coming down beside the panel, tapering forward to the nose
    path = [(-.578, -.085), (-.598, -.040), (-.610, .040), (-.600, .118), (-.560, .150), (-.47, .185), (-.33, .218), (-.17, .240), (0, .247)]
    path += [(-u, v) for u, v in reversed(path[:-1])]
    rows = []
    for u, v in path:
        t = min(max((v + .085) / .20, 0), 1)
        dp = .020 + .110 * t ** .7                    # how far the lip reaches aft
        q = f.p(u, v, 0)
        x, y, s = F.inv(q)
        k = 1 - .012 / max(math.hypot(u, v), .1)
        fwd = []
        for xx in (.70, .56, .42):              # down to the shelf inside the windscreen
            yy = H.roof(xx, min(abs(s), .85), CORE) - .012
            fwd.append((xx, min(y - (.835 - xx) * .16, yy), s * (1 - (.835 - xx) * .10)))
        rows.append([D(*p) for p in reversed(fwd)] + [f.p(u, v, 0), f.p(u, v + .006, dp), f.p(u * k, v - .010, dp + .004), f.p(u * k, v - .010, -.01)])
    nc = len(rows[0])
    vs = [p for r in rows for p in r]
    ob = S.mesh_object("hood", vs, [(i * nc + j, i * nc + j + 1, (i + 1) * nc + j + 1, (i + 1) * nc + j) for i in range(len(rows) - 1) for j in range(nc - 1)], m["hood"], True)
    if ob.data.polygons[(len(rows) // 2) * (nc - 1) + 3].normal.z < 0:
        ob.data.flip_normals()
    ob.data.set_sharp_from_angle(angle=.7)
    b.add("pit", ob)
    # closing strip from the panel's edge out to the hood
    def edge(u):
        pts = sorted(arch + [(-u_, v_) for u_, v_ in arch[:-1]])
        u = max(min(u, w / 2), -w / 2)
        for (a, va), (c_, vc) in zip(pts, pts[1:]):
            if a <= u <= c_:
                return u, va + (vc - va) * (u - a) / max(c_ - a, 1e-6)
        return u, .105
    seam = [((-w / 2, -.085) if i == 0 else (w / 2, -.085) if i == len(path) - 1 else edge(u) if v > .11 else (math.copysign(w / 2, u), min(v, .105))) for i, (u, v) in enumerate(path)]
    nn = len(path)
    ob = S.mesh_object("soff", [f.p(u, v, -.004) for u, v in path] + [f.p(u, v, .001) for u, v in seam], [(i, i + 1, nn + i + 1, nn + i) for i in range(nn - 1)], m["hood"], False)
    if ob.data.polygons[nn // 2].normal.dot(f.n) < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    for sd in (-1, 1):                          # pressed ribs on the cheeks, clips and lamps under the lip
        for x in (.62, .70):
            b.add("pit", tube("rib", [(x, 1.54, sd * (.612 * (1 - (.835 - x) * .10) + .001)), (x, 1.47, sd * (.608 * (1 - (.835 - x) * .10) + .001))], .009, m["hood"], 6))
        for u, v in ((.44, .178), (.22, .216)):
            b.add("pit", f.box("fl", sd * u, v, .075, (.045, .022, .040), m["pdark"], .005))
        b.add("pit", tube("pst", [(.80, 1.27, sd * .50), (.79, 1.12, sd * .50), (.82, FL(.82) + .02, sd * .235)], .016, m["pdark"], 7))
        # yellow pull handles under the panel's foot (heater and vent)
        b.add("pit", box("ypl", (.850, 1.245, sd * .355), (.10, .030, .115), m["pyel"], .010), K.lathe("ykn", [(.012, 0), (.012, .015), (.021, .020), (.021, .036), (0, .038)], D(.900, 1.240, sd * .355), F.dir(1, -.1), m["pyel"], 12, caps=False))
    b.add("pit", box("cmpb", (.86, 1.752, .30), (.05, .040, .06), m["pdark"], .006), box("cmp", (.865, 1.800, .30), (.070, .070, .080), m["pdark"], .012))
    b.add("panel", box("cmpf", (.9015, 1.803, .30), (.004, .030, .052), m["pgrey"]))


PED = ((.880, 1.258), (1.565, 1.098))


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


def pedestal(b):
    m = b.m
    at = _run(b, "pCon", *PED, PED_W)
    (x0, y0), (x1, y1) = PED
    e = PED_W / 2
    # its cheeks to the floor, the map case behind the radios with a hinged lid
    b.add("pit", K.prism_side("ped", F, [(x0, y0 - .003), (x1, y1 - .003), (1.80, 1.052), (1.82, 1.035), (1.82, FL(1.82)), (1.02, FL(1.02)), (.90, FL(.90) - .01), (.80, 1.10), (.80, y0 - .02)], -e, e, m["pit"]))
    b.add("pit", box("lid", (1.683, 1.079, 0), (.230, .008, PED_W + .012), m["pdark"], .002, -11.5))
    for sd in (1, -1):
        for k, (xa, xb, y) in enumerate(((1.02, 1.42, 1.02), (1.06, 1.46, .945))):          # pressed ribs along the cheeks
            b.add("pit", tube("prb", [(xa, y, sd * (e + .001)), (xb, y - .035, sd * (e + .001))], .010, m["pit"], 6))
        for i in range(9):
            t = .04 + i * .115
            b.add("pit", K.lathe("fs", [(.006, 0), (.005, .004), (0, .004)], D(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - .018, sd * e), F.dir(0, 0, sd), m["pmetal"], 6, caps=False))
        # yellow-topped air and fuel levers standing beside the panel's foot
    for u, v in ((.004, .690), (.330, .706), (.372, .712)):
        b.add("panel", tube("lvr", [at(u, v, .0), at(u, v + .006, .050)], .0045, m["pmetal"], 5), S.uv_sphere("lvk", D(*at(u, v + .009, .062)), .015, 10, 7, m["pyel"]))
    for u, v in ((.262, .502), (.322, .502)):          # red-topped switches
        b.add("panel", tube("rsw", [at(u, v, .012), at(u, v + .004, .038)], .0065, m["pred"], 6))


def overhead(b):
    m, a = b.m, b.atlas
    r = a.regions["pOver"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    x0, y0, x1, y1 = 1.235, 2.155, 1.810, 2.215          # front edge low
    ln = math.hypot(x1 - x0, y1 - y0)
    ux, uy = (x1 - x0) / ln, (y1 - y0) / ln
    at = lambda u, v, d=0.0: (x0 + ux * ln * v / h + uy * d, y0 + uy * ln * v / h - ux * d, u - w / 2)          # noqa: E731
    qd = o.quad(b, "pOver", [D(*at(0, 0)), D(*at(w, 0)), D(*at(w, h)), D(*at(0, h))])
    if qd.data.polygons[0].normal.z > 0:
        qd.data.flip_normals()
    b.add("panel", qd)
    ceil = lambda x: H.roof(x, .27, CORE) + .02          # noqa: E731
    vs = [D(*at(u, v, -.003)) for u, v in ((0, 0), (w, 0), (w, h), (0, h))] + [D(x, ceil(x), s) for x, s in ((x0 + .02, -w / 2), (x0 + .02, w / 2), (x1 + .04, w / 2), (x1 + .04, -w / 2))]
    bx = S.mesh_object("ovb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pit"], False)
    S.fix_normals(bx)
    b.add("pit", bx)
    n = F.dir(uy, -ux)
    for u, v in a.toggles["pOver"]:
        b.add("panel", tube("tg", [at(u, v), at(u, v + .005, .018)], .003, m["pmetal"], 4))
    for u, v, r_, hh in a.knobs["pOver"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .90, hh), (0, hh)], D(*at(u, v)), n, m["pgrey"], 10, smooth=False, caps=False))
    for u, v in a.guards["pOver"]:
        b.add("panel", tube("grd", [at(u, v - .016, .004), at(u, v + .018, .014)], .010, m["pred"], 4))
    for u, v in a.breakers:
        b.add("panel", K.lathe("brk", [(.0065, 0), (.0065, .009), (0, .009)], D(*at(u, v)), n, m["pbrk"], 6, smooth=False, caps=False))
    # frames of the green roof windows show inside; the crossbar and dome lamps behind the seats
    b.add("pit", o.band(CORE, 1.985, .05, .030, m["pit"], 14, FL(1.985)))
    for sd in (1, -1):
        b.add("pit", tube("lamp", [(1.93, H.roof(1.93, .30, CORE) + .01, sd * .30), (1.92, 2.17, sd * .31), (1.86, 2.13, sd * .32)], .018, m["pdark"], 8, [.009, .012, .022]))
    b.add("pit", tube("oat", [(1.10, H.roof(1.10, .12, CORE) + .03, .12), (1.115, H.roof(1.10, .12, CORE) - .05, .12)], .006, m["pmetal"], 6), K.lathe("oatd", [(.024, 0), (.024, .016), (0, .018)], D(1.115, H.roof(1.10, .12, CORE) - .055, .12), F.dir(.9, -.3), m["pdark"], 14, caps=False))


# --- the pilot's reflex sight -------------------------------------------------------------------------------
SIGHT = (1.120, 1.945, .550)                    # middle of its glass: straight ahead of the pilot's eye


def reflex_sight(b):
    """The XM60 infinity sight (DCS UH-1H manual, figures 8.7 and 8.8): hung from the roof on a knuckle, a
    slanted glass in a yoke, the ribbed lamp housing under it, a wire guard on the pilot's side."""
    m = b.m
    X, Y, Z = SIGHT
    dk, mt = m["pdark"], m["pmetal"]
    B = lambda *q: b.add("sight", *q)          # noqa: E731
    r, ph = .068, math.radians(38)              # the top leans aft: it throws the reticle back at the eye
    aft, up, sd = F.dir(1, 0), F.dir(0, 1), F.dir(0, 0, 1)
    u, n = up * math.cos(ph) + aft * math.sin(ph), aft * math.cos(ph) - up * math.sin(ph)
    c = D(X, Y, Z)
    g = S.mesh_object("sgl", [c + (sd * math.cos(2 * math.pi * i / 28) + u * math.sin(2 * math.pi * i / 28)) * r for i in range(28)], [tuple(range(28))], m["glass"], False)
    if g.data.polygons[0].normal.dot(aft) < 0:
        g.data.flip_normals()
    b.add("sight_glass", g)
    B(K.lathe("srm", [(r - .001, -.0015), (r + .001, -.0015), (r + .001, .0015), (r - .001, .0015), (r - .001, -.0015)], c, n, m["glass"], 28, caps=False))
    # crossbar over it, knobs, the yoke's two arms down to the lamp housing
    top, bot = Y + .062, Y - .074
    B(K.prism_front("scb", F, K.round_poly([(Z - .096, top), (Z + .096, top), (Z + .088, top + .026), (Z - .088, top + .026)], .006), X - .030, X + .036, dk))
    for k in (-1, 1):          # the yoke: flat straps, out round the glass and in to the lamp housing
        out = [(.086, top + .002), (.090, Y + .010), (.088, Y - .022), (.050, bot - .002), (.014, bot - .004)]
        inn = [(.014, bot + .008), (.045, bot + .010), (.077, Y - .017), (.079, Y + .010), (.074, top + .002)]
        pts = [(Z + k * u, v) for u, v in S.round_path(out) + S.round_path(inn)]
        B(K.prism_front("syk", F, pts, X - .012, X + .012, dk))
        B(box("sar", (X + .001, Y + .006, Z + k * .0745), (.020, .040, .011), dk, .003))
        for v in (-.006, .018):
            B(K.lathe("spv", [(.0045, 0), (.0045, .003), (0, .0035)], D(X + .012, Y + v, Z + k * .0745), aft, mt, 8, caps=False))
        B(tube("swh", [(X + .004, Y + .012, Z + k * .089), (X + .018, Y + .012, Z + k * .097), (X + .030, Y + .006, Z + k * .100)], .0085, dk, 7))
    B(K.lathe("slh", [(0, -.056), (.012, -.054), (.021, -.044), (.021, -.036)] + [q for i in range(4) for q in ((.026, -.034 + i * .011), (.026, -.028 + i * .011), (.021, -.027 + i * .011), (.021, -.024 + i * .011))] + [(.024, .010), (.017, .014), (0, .014)], D(X, bot, Z), up, dk, 18, caps=False))
    B(K.lathe("skn", [(.031, 0), (.034, .003), (.034, .020), (.031, .023), (0, .023)], D(X - .004, Y + .036, Z - .090), -sd, dk, 24, caps=False), K.lathe("skp", [(.022, .0235), (0, .0235)], D(X - .004, Y + .036, Z - .090), -sd, mt, 16, caps=False))
    B(tube("swg", S.round_path([(X + .030, Y + .006, Z + k) for k in (-.100,)] + [(X + .046, Y - .020, Z - .098), (X + .056, Y - .046, Z - .072), (X + .060, Y - .060, Z - .034), (X + .061, Y - .064, Z), (X + .060, Y - .060, Z + .034), (X + .056, Y - .046, Z + .072), (X + .046, Y - .020, Z + .098), (X + .030, Y + .006, Z + .100)]), .0042, dk, 8))
    # the arm: a boxy casting up to the knuckle, its range placard, the bracket on the roof beam
    kx = X + .125
    ky = H.roof(kx, Z, CORE) - .055
    B(K.prism_side("srb", F, K.round_poly([(X - .022, top + .022), (X + .032, top + .022), (kx + .026, ky - .010), (kx - .026, ky + .016)], .006), Z - .021, Z + .021, dk))
    B(K.lathe("skk", [(0, -.034), (.022, -.034), (.030, -.030), (.030, .030), (.022, .034), (0, .034)], D(kx, ky, Z), sd, dk, 18, caps=False))
    for k in (-1, 1):
        B(K.lathe("snu", [(.013, .034), (.013, .042), (0, .043)], D(kx, ky, Z), sd * k, mt, 6, smooth=False, caps=False))
    ry = H.roof(kx, Z, CORE)
    B(box("sbk", (kx, (ky + ry) / 2 + .018, Z), (.042, ry - ky + .036, .040), dk, .004), box("sbp", (kx, ry - .004, Z), (.090, .012, .080), dk, .003))
    d = (D(kx, ky, Z) - D(X, top, Z)).normalized()
    p = D(X + .045, top + .028, Z + .0225) + d * .006
    q = d.cross(sd).normalized() * .034
    pl = S.mesh_object("spl", [p, p + d * .060, p + d * .060 + q, p + q], [(0, 1, 2, 3)], mt, False)
    if pl.data.polygons[0].normal.dot(sd) < 0:
        pl.data.flip_normals()
    B(pl)


# --- the cabin ----------------------------------------------------------------------------------------------
def quilt(b, c, nx, ny, facing):
    """A flat quilted wall through four corners (lower left, lower right, upper right, upper left)."""
    c = [Vector(p) for p in c]
    for i in range(nx):
        for j in range(ny):
            pt = lambda s, t: (c[0] * (1 - s) + c[1] * s) * (1 - t) + (c[3] * (1 - s) + c[2] * s) * t          # noqa: E731
            q = o.quad(b, "quilt", [pt(i / nx, j / ny), pt((i + 1) / nx, j / ny), pt((i + 1) / nx, (j + 1) / ny), pt(i / nx, (j + 1) / ny)])
            if q.data.polygons[0].normal.dot(Vector(facing)) < 0:
                q.data.flip_normals()
            b.add("cabin", q)


def cabin(b):
    m = b.m
    o.deck(b, "cabin", QUILT_X, CAB_X1, FL(QUILT_X) + .003, .8, 2, lambda x: CORE.half(x, FL(x) + .004) + .012, "floor", SLOPE)
    roof = lambda x, s: H.roof(x, s, CORE)          # noqa: E731
    # the transmission's box: quilted front and sides up to the roof, access frames, the aft wall of the wells
    e = .004
    top = lambda x: roof(x, BOX_S) + .03          # noqa: E731
    b.add("cabin", K.prism_side("tbox", F, [(BOX_X, FL(BOX_X)), (CAB_X1 + .02, FL(CAB_X1)), (CAB_X1 + .02, top(CAB_X1)), (BOX_X, top(BOX_X))], -BOX_S, BOX_S, m["quiltc"]))
    quilt(b, [D(BOX_X - e, FL(BOX_X), -BOX_S), D(BOX_X - e, FL(BOX_X), BOX_S), D(BOX_X - e, top(BOX_X), BOX_S), D(BOX_X - e, top(BOX_X), -BOX_S)], 2, 3, (0, 1, 0))
    for sd in (1, -1):
        s = sd * (BOX_S + e)
        quilt(b, [D(BOX_X, FL(BOX_X), s), D(CAB_X1, FL(CAB_X1), s), D(CAB_X1, top(CAB_X1), s), D(BOX_X, top(BOX_X), s)], 2, 3, (sd, 0, 0))
        b.add("cabin", tube("tbe", [(BOX_X, FL(BOX_X), s), (BOX_X, roof(BOX_X, BOX_S) + .01, s)], .014, m["quiltc"], 6))
        # the well's aft wall follows the hull's section
        prof = [(y, q) for y, q in CORE.side(CAB_X1, 40) if q >= BOX_S and y > FL(CAB_X1) - .01]
        pts = [(FL(CAB_X1), BOX_S)] + prof + [(roof(CAB_X1, BOX_S), BOX_S)]
        x = CAB_X1 - .010
        ob = S.mesh_object("wall", [D(x, y, sd * q) for y, q in pts], [tuple(range(len(pts)))], b.m["skin"], False)
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            y, q = pts[l.vertex_index]
            uvl.data[l.index].uv = b.atlas.uv("quilt", min((q - BOX_S) / .64, 1) * .6, ((y - .66) / 1.55 % 1) * .6)
        if ob.data.polygons[0].normal.y < 0:
            ob.data.flip_normals()
        b.add("cabin", ob)
        b.add("cabin", box("aid", (CAB_X1 - .055, 1.93, sd * .76), (.09, .18, .24), m["olive"], .012), box("aidw", (CAB_X1 - .1015, 1.93, sd * .76), (.004, .09, .09), m["white"]), box("aidx", (CAB_X1 - .104, 1.93, sd * .76), (.003, .070, .020), m["pred"]), box("aidy", (CAB_X1 - .104, 1.93, sd * .76), (.003, .020, .070), m["pred"]))
        # the gunner's seat: canvas on a tube frame against the box, facing out
        gx, gy = 3.66 - (1.13 + GUN_DY), 1.130
        s0, s1 = BOX_S + .03, .88
        for x in (gx - .23, gx + .23):
            b.add("cabin", tube("gsf", [(x, gy + .70, sd * (s0 - .01)), (x, gy, sd * s0), (x, gy, sd * s1)], .013, m["pmetal"], 7), tube("gsl", [(x, gy, sd * (s1 - .05)), (x, FL(x) + .004, sd * (s1 - .10))], .012, m["pmetal"], 6))
        b.add("cabin", tube("gsr", [(gx - .23, gy, sd * s1), (gx + .23, gy, sd * s1)], .013, m["pmetal"], 7))
        b.add("cabin", box("gsp", (gx, gy + .012, sd * (s0 + s1) / 2), (.45, .022, s1 - s0), m["canvas"], .006), box("gsb", (gx, gy + .40, sd * (s0 + .002)), (.45, .56, .014), m["canvas"], .004))
        # ammunition boxes on the floor behind the gun
        for k in range(2):
            c = (4.265, FL(4.265) + .105, sd * (.62 + .22 * k))
            b.add("cabin", box("amm", c, (.27, .19, .155), m["olive"], .006), box("aml", (c[0], c[1] + .098, c[2]), (.28, .012, .162), m["strap"], .003), tube("amh", [(c[0] - .05, c[1] + .10, c[2]), (c[0] - .045, c[1] + .125, c[2]), (c[0] + .045, c[1] + .125, c[2]), (c[0] + .05, c[1] + .10, c[2])], .005, m["pmetal"], 5))
        # upper door track inside, hand straps, roof cables and dome lamps
        b.add("cabin", tube("cab", [(2.06, roof(2.06, .62) - .010, sd * .62), (3.0, roof(3.0, .62) - .010, sd * .62), (CAB_X1 - .02, roof(CAB_X1, .62) - .010, sd * .62)], .012, m["pdark"], 6))
        for x in (2.30, 3.20):
            b.add("cabin", K.lathe("dome", [(.062, 0), (.056, .016), (.038, .030), (0, .034)], D(x, roof(x, .30) + .002, sd * .30), F.dir(0, -1), m["lamp"], 12, caps=False))
    for x in (2.53, 3.10, BOX_X - .02):                      # roof bows
        b.add("cabin", o.band(CORE, x, .040, .022, m["quiltc"], 14, 2.10))
    for x in (2.30, 2.75, 3.20):
        for s in (-.55, 0, .55):
            b.add("cabin", K.lathe("tie", [(.036, 0), (.033, .007), (.018, .007), (.014, .002)], D(x, FL(x) + .003, s), F.dir(0, 1), m["pmetal"], 8, caps=False))
    seats(b)


def seats(b):
    """The three-man bench against the transmission box, ending short of the doors as in the Army's photo of a
    UH-1D/H cabin (AD0782112, figure 5), and three single canvas seats facing it, their backs to the pilots."""
    m = b.m
    for (hx, d, up), row in zip(ROWS, ROW_S):
        y = FL(hx) + up
        xf, xb = hx - d * .30, hx + d * BACK               # front rail, back frame
        high = .80 if d > 0 else .68
        ty = y + high
        tb = xb + d * .008
        # a frame for each single seat, one for the whole bench
        for s0, s1, legs in ([(s - .245, s + .245, (s - .245, s + .245)) for s in row] if d < 0 else [(-.735, .735, (-.735, -.2425, .2425, .735))]):
            b.add("cabin", tube("bf", [(xf, y - .012, s0), (xf, y - .012, s1)], .014, m["pmetal"], 7), tube("br", [(xb - d * .02, y - .012, s0), (xb - d * .02, y - .012, s1)], .014, m["pmetal"], 6))
            b.add("cabin", tube("bt", [(tb, ty, s0), (tb, ty, s1)], .013, m["pmetal"], 6))
            for s in legs:
                b.add("cabin", tube("ls", [(xf, y - .012, s), (xb - d * .02, y - .012, s)], .012, m["pmetal"], 6))
                b.add("cabin", tube("lg", [(xf + d * .10, y - .015, s), (xf + d * .14, FL(xf + d * .14) + .004, s)], .012, m["pmetal"], 6), tube("lg2", [(xb - d * .02, y - .015, s), (xb - d * .02, FL(xb) + .004, s)], .012, m["pmetal"], 6), tube("lg3", [(xf + d * .13, FL(xf) + .08, s), (xb - d * .04, y - .04, s)], .008, m["pmetal"], 5))
                b.add("cabin", tube("bp", [(xb - d * .02, y - .012, s), (tb, ty, s)], .012, m["pmetal"], 6))
        for s in row:
            hw = .232
            vs = []
            for i in range(4):                       # pan sagging a little between its rails
                x = xf + (xb - d * .02 - xf) * i / 3
                vs += [D(x, y + (.004 if i in (0, 3) else -.012), s - hw), D(x, y + (.0 if i in (0, 3) else -.022), s), D(x, y + (.004 if i in (0, 3) else -.012), s + hw)]
            pan = S.mesh_object("span", vs, [(i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3) for i in range(3) for j in range(2)], m["canvas"], True)
            S.solidify(pan, .008)
            S.apply_mods(pan)
            S.fix_normals(pan)
            b.add("cabin", pan)
            k = lambda yy: xb - d * .012 + (tb - xb + d * .012) * (yy - y) / high          # noqa: E731
            vs = [D(k(yy) + d * g, yy, s + u * hw) for yy, g in ((y + .05, 0), (y + .30, .012), (y + high - .20, .010), (ty - .02, 0)) for u in (-1, 1)]
            bk = S.mesh_object("sbk", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(3)], m["canvas"], False)
            S.solidify(bk, .008)
            S.apply_mods(bk)
            S.fix_normals(bk)
            b.add("cabin", bk)
            for u in (-.15, .15):                    # webbing sewn down the back
                b.add("cabin", box("stp", (k(y + high / 2) + d * .003, y + high / 2, s + u), (.004, high - .08, .035), m["strap"], 0, -1))
            b.add("cabin", box("belt", (hx + .02, y + .004, s), (.045, .006, .44), m["strap"]), box("bkl", (hx + .02, y + .010, s + .03), (.05, .012, .055), m["pmetal"]))


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(SEAT_X - .40, FL(SEAT_X - .40), 0).z
    fp = D(SEAT_X - .70, FL(SEAT_X - .70), 0).z
    spec = {"cyclic_at": ((0, y + .40, fl + .01), (0, y + .40, z + .23)), "collective_at": ((-.300, y - .12, z + .0), (-.300, y + .22, z + .12)), "pedals_at": (.13, y + .70, fp + .16)}
    b.rig = C.deck("UH1H", root, b.m, (("UH1H_Pilot_L", b.pans["L"]), ("UH1H_Pilot_R", b.pans["R"])), spec, russian=False)


# --- the door guns: our M60D stations and their gunners, off the first Huey -----------------------------------


OLD = "/tmp/huey_old/uh1b.glb"


def guns(b, root):
    """The stations as built for the game's first Huey (git 5bfd1e3), moved into the wells."""
    if not os.path.exists(OLD):
        os.makedirs(os.path.dirname(OLD), exist_ok=True)
        with open(OLD, "wb") as f:
            f.write(subprocess.check_output(["git", "-C", os.path.dirname(os.path.abspath(__file__)), "show", "5bfd1e3:models/uh1b.glb"]))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=OLD)
    bpy.context.view_layer.update()
    keep = ("DoorGun_Mount_", "DoorGunner_Rig_")
    new = [q for q in bpy.data.objects if q not in before]
    top = [q for q in new if q.name.startswith(keep) and q.type != 'MESH' or q.name in ("DoorGun_Mount_L", "DoorGun_Mount_R")]
    for q in top:
        S.parent_keep(q, None)
    keep = set(top)
    for q in top:
        keep |= set(q.children_recursive)
    for q in new:
        if q not in keep:
            bpy.data.objects.remove(q, do_unlink=True)
        elif q.animation_data:
            q.animation_data_clear()
    for act in list(bpy.data.actions):
        if act.users == 0:
            bpy.data.actions.remove(act)
    b.mounts = {}
    for q in top:
        q.location = q.location + Vector((GUN_IN * (1 if q.name.endswith("_L") else -1), GUN_DY, GUN_DZ))
        S.parent_keep(q, root)
    bpy.context.view_layer.update()
    for nm in "LR":
        b.mounts[nm] = bpy.data.objects["DoorGun_Pitch_" + nm].matrix_world.translation.copy()

"""The Mi-6's inside, kept simple because only the computer flies it: flight deck with both pilots, the
navigator's place in the glass nose, the bare hold with its folded seats, and the loading ramp."""
import math

import bpy
from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mi6_hull as H
import mil_lib as K
from mi6_hull import BULK, CORE, D, F, FLOOR, SILL, box, o, shell, tube

PIT_Y = 1.640
SEAT_X, SEAT_Y, SEAT_S = 2.180, 2.050, .500
PANEL_W, PANEL_H = 1.44, .42
PANEL_X, PANEL_Y, PANEL_TILT = 1.500, 2.330, 10.0


def cockpit(b):
    m = b.m
    # the flight deck stands on a step; ahead of it the navigator's lower floor
    o.deck(b, "pit", 1.36, BULK, PIT_Y, .565, 3, lambda x: CORE.half(x, PIT_Y) + .02, "pfloor")
    w = CORE.half(1.36, 1.40)
    b.add("pit", box("lip", (1.36, PIT_Y - .13, 0), (.02, .26, 2 * w - .03), m["panel"]))
    o.deck(b, "pit", .62, 1.37, 1.40, .4, 2, lambda x: CORE.half(x, 1.40) + .02, "pfloor")
    fl = D(SEAT_X, PIT_Y, 0).z
    b.pans = {}
    ms = dict(m)
    ms["seat"] = m["pdark"]
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, ms, armour=False))
        c = CORE.half(1.75, PIT_Y + .05) - .12
        b.add("pit", box("scon", (2.15, PIT_Y + .20, sd * c), (.80, .38, .16), m["panel"], .012), box("scot", (2.15, PIT_Y + .395, sd * c), (.74, .012, .12), m["pdark"]))
    # the turquoise panel, its hood and the console between the seats
    f = b.panel_face = P.Face(D(PANEL_X, PANEL_Y, 0), math.radians(PANEL_TILT))
    lo, hi = -PANEL_H / 2, PANEL_H / 2
    out = [(-.72, lo), (.72, lo), (.72, hi - .16), (.62, hi - .04), (.48, hi), (-.48, hi), (-.62, hi - .04), (-.72, hi - .16)]
    b.add("pit", o.face_poly(b, "pMain", f, PANEL_W, PANEL_H, out))
    n = len(out)
    ob = S.mesh_object("pbody", [f.p(u, v, 0) for u, v in out] + [f.p(u * .985, v, -.10) for u, v in out], [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))], m["panel"], False)
    S.fix_normals(ob)
    b.add("pit", ob)
    path = [(-.735, hi - .18), (-.70, hi - .10), (-.62, hi - .02), (-.48, hi + .02), (0, hi + .03), (.48, hi + .02), (.62, hi - .02), (.70, hi - .10), (.735, hi - .18)]
    vs, fs = [], []
    for u, v in path:
        vs += [f.p(u, v, -.12), f.p(u, v + .006, .13), f.p(u * .985, v - .012, .13), f.p(u * .985, v - .012, -.06)]
    for i in range(len(path) - 1):
        for j in range(4):
            q = (j + 1) % 4
            fs.append((i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j))
    fs += [(0, 1, 2, 3), tuple(4 * (len(path) - 1) + j for j in (3, 2, 1, 0))]
    ob = S.mesh_object("hood", vs, fs, m["hood"], True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    b.add("pit", ob)
    b.add("pit", box("con", (1.95, PIT_Y + .16, 0), (.90, .32, .30), m["panel"], .015), o.quad(b, "pCon", [D(2.38, PIT_Y + .325, -.14), D(2.38, PIT_Y + .325, .14), D(1.52, PIT_Y + .325, .14), D(1.52, PIT_Y + .325, -.14)]))
    for s in (-.05, .05):
        b.add("pit", tube("thr", [(1.75, PIT_Y + .33, s), (1.71, PIT_Y + .47, s)], .009, m["pmetal"], 6), S.uv_sphere("thk", D(1.708, PIT_Y + .475, s), .022, 8, 6, m["pdark"]))
    q = o.quad(b, "pOver", [D(1.92, H.roof(1.92, .2, CORE) - .012, -.26), D(1.92, H.roof(1.92, .2, CORE) - .012, .26), D(2.40, H.roof(2.40, .2, CORE) - .02, .26), D(2.40, H.roof(2.40, .2, CORE) - .02, -.26)])
    if q.data.polygons[0].normal.z > 0:
        q.data.flip_normals()
    b.add("pit", q)
    # navigator: seat low in the nose, a table and the gunsight's bracket
    pan = D(1.02, 1.60, 0)
    b.add("pit", *P.seat("nseat", pan, D(1.02, 1.40, 0).z, ms, armour=False, width=.40))
    b.add("pit", box("ntab", (.62, 1.55, -.30), (.34, .025, .26), m["panel"], .006), tube("nsgt", [(.42, 1.46, .16), (.42, 1.86, .16), (.38, 1.90, .08)], .018, m["pdark"], 6), box("nsg", (.36, 1.90, .06), (.14, .08, .09), m["pdark"], .01))
    b.add("pit", P.crew("nav", pan, D(1.02, 1.40, 0).z, m, ((.30, .18, .14), (.30, .16, -.18)), russian=True, legs=.46))
    # the wall behind the crew, a doorway in its middle
    door, head = .34, 3.05
    for sd in (1, -1):
        prof = [(y, s) for y, s in CORE.side(BULK, 40) if s >= door and y > FLOOR - .01]
        yt = H.roof(BULK, door, CORE) + .02
        pts = [(FLOOR - .01, door)] + [(y, s + .02) for y, s in prof] + [(yt, door)]
        n = len(pts)
        ob = S.mesh_object("bulk", [D(x, y, sd * s) for x in (BULK - .03, BULK + .03) for y, s in pts], [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m["cabin"], False)
        S.fix_normals(ob)
        b.add("cabin", ob)
        for y, h, w in ((1.55, .50, .55), (2.25, .55, .50)):
            b.add("cabin", box("rbox", (BULK + .11, y, sd * .70), (.16, h, w), m["pgrey"], .015))
    b.add("cabin", box("lint", (BULK, (head + 3.45) / 2, 0), (.06, .42, 2 * door), m["cabin"]), box("dstep", (BULK - .02, (PIT_Y + FLOOR) / 2, 0), (.03, PIT_Y - FLOOR, 2 * door), m["pdark"]), box("dst2", (BULK + .16, FLOOR + .27, 0), (.26, .025, .50), m["pmetal"], .004))


def cabin(b):
    m = b.m
    o.deck(b, "cabin", BULK, SILL[0], FLOOR, .98, 2, lambda x: CORE.half(x, FLOOR) + .02, "floor")
    for x in (4.6, 5.8, 7.95, 8.45, 9.7, 11.0, 12.1, 13.4, 14.7, 15.36):
        b.add("cabin", o.band(CORE, x, .07, .055, m["prim"], 12, FLOOR))
    for x in (16.4, 17.5, 18.5):          # frames in the open tail, down to its lower edge
        b.add("cabin", o.band(CORE, x, .06, .05, m["prim"], 12, min(H.HINGE_LO[1] + (x - H.HINGE_LO[0]) * .88 + .12, 2.84)))
    for sd in (1, -1):
        # the troop seats folded up against the wall, cargo rails, lamps, pipes
        for x0, x1 in ((4.7, 6.7), (8.1, 10.6), (10.8, 13.2)):
            n = round((x1 - x0) / .5)
            for i in range(n):
                x = x0 + (x1 - x0) * (i + .5) / n
                b.add("cabin", box("fold", (x, 1.72, sd * (CORE.half(x, 1.72) - .065)), (.44, .40, .05), m["red"], .012))
            b.add("cabin", tube("fbar", [(x0, 1.50, sd * (CORE.half(x0, 1.5) - .055)), (x1, 1.50, sd * (CORE.half(x1, 1.5) - .055))], .014, m["pmetal"], 5))
        b.add("cabin", box("trk", ((BULK + SILL[0]) / 2 + .3, FLOOR + .012, sd * .78), (SILL[0] - BULK - .9, .022, .42), m["pgrey"]))
        b.add("cabin", tube("pip", [(4.2, 3.20, sd * (CORE.half(4.2, 3.2) - .05)), (9.0, 3.20, sd * (CORE.half(9, 3.2) - .05)), (15.3, 3.20, sd * (CORE.half(15.3, 3.2) - .05))], .024, m["pmetal"], 6))
        for x in (5.6, 8.8, 11.9, 14.6):
            b.add("cabin", K.lathe("dome", [(.085, 0), (.075, .02), (.05, .04), (0, .045)], D(x, H.roof(x, .45, CORE), sd * .45), F.dir(0, -1), m["lamp"], 12, caps=False))
    b.add("cabin", tube("hoist", [(5.0, 3.40, 0), (15.2, 3.40, 0)], .045, m["pmetal"], 6))


def ramp(b):
    """Two broad boards on one frame; stowed level behind the sill, it tips down to the ground."""
    m = b.m
    x0, x1 = SILL[0] + .03, SILL[0] + H.RAMP_L
    y = SILL[1] - .01
    half = min(CORE.half(x1, y + .02), CORE.half(x0, y)) - .16
    b.add("ramp", box("rbed", ((x0 + x1) / 2, y - .045, 0), (x1 - x0, .06, 2 * half), m["ramp"], .008))
    n = 3
    for i in range(n):
        a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        for p, q in ((-1, 0), (0, 1)):
            b.add("ramp", o.quad(b, "floor", [D(c, y - .012, p * half), D(c, y - .012, q * half), D(a, y - .012, q * half), D(a, y - .012, p * half)]))
    for sd in (1, -1):
        b.add("ramp", box("rtrk", ((x0 + x1) / 2, y + .002, sd * .74), (x1 - x0 - .04, .026, .44), m["pgrey"], .004))
        b.add("ramp", tube("rrl", [(x0 + .05, y + .02, sd * (half - .02)), (x1 - .05, y + .02, sd * (half - .02))], .022, m["pmetal"], 6))
        b.add("ramp", S.prism("lipw", [D(x1, y - .075, sd * .74 - .24), D(x1, y - .010, sd * .74 - .24), D(x1 + .24, y - .075, sd * .74 - .24)], D(0, 0, 0), D(0, 0, .48), m["steel_d"]))


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(SEAT_X, PIT_Y, 0).z
    spec = {"cyclic_at": ((0, y + .40, fl + .01), (0, y + .40, z + .23)), "collective_at": ((-.285, y - .12, z), (-.285, y + .22, z + .12)), "pedals_at": (.12, y + .66, fl + .16)}
    b.rig = C.deck("MI6", root, b.m, (("MI6_Pilot_L", b.pans["L"]), ("MI6_Pilot_R", b.pans["R"])), spec, russian=True)

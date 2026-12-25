"""The Mi-35M's inside: gunner's cockpit in the nose with the sight's display, the pilot's behind
and above it with two displays, the troop cabin with its back-to-back bench.

Heights and stations from the cutaway on the Mi-24V sheet. Drawing frame as in mi35_hull."""
import math

from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
import mil_sights
import mi35_hull as H
from mi17_in import bezels, face_quad, quad
from mi35_hull import BODY, D, F, box, tube

WALL = K.Loft(BODY.st, .045)
GUN_PAN, GUN_FLOOR = (1.22, -.08), -.355
PIL_PAN, PIL_FLOOR = (2.42, .44), .10
MID_X = 1.665                                 # the wall between the cockpits
BULK = 2.97                                   # the cabin's front wall
CAB_X1, CAB_Y = 6.42, .0
SEAT_X = [3.62, 4.20, 4.78, 5.36]             # troop places, both sides of the middle
SEAT_Y, SEAT_S = .37, .26
SCREENS = True                                # the Mi-24V has dials instead (mi24v.py)


def wall_plate(b, node, x, y0, y1, mat, thick=.02, front=True, gap=.004):
    """A cross wall filling the hull's section between two heights; `front`: seen from ahead."""
    sec = [(y, s) for y, s in K.Loft(BODY.st, .045 - gap).side(x, 60) if y0 <= y <= y1]
    ends = [(y0, WALL.half(x, y0) + gap)] + sec + [(y1, WALL.half(x, y1) + gap)]
    poly = [(s, y) for y, s in ends] + [(-s, y) for y, s in reversed(ends)]
    b.add(node, K.prism_front("wall", F, poly, x, x + thick, mat))


def deck(b, node, x0, x1, y, step, cols=3):
    n = max(1, round((x1 - x0) / step))
    for i in range(n):
        a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        wa, wc = WALL.half(a, y) + .01, WALL.half(c, y) + .01
        for j in range(cols):
            p, q = -1 + 2 * j / cols, -1 + 2 * (j + 1) / cols
            b.add(node, quad(b, "floor", [D(c, y, p * wc), D(c, y, q * wc), D(a, y, q * wa), D(a, y, p * wa)]))


def rib(b, x, w=.05, d=.035, y0=CAB_Y):
    """A frame round the cabin's inside."""
    a, c = K.Loft(BODY.st, .043), K.Loft(BODY.st, .045 + d)

    def ring(l, xx):
        pts = [(y0, l.half(xx, y0))] + [p for p in l.side(xx, 24) if p[0] > y0 + .02]
        return [D(xx, y, s) for y, s in pts] + [D(xx, y, -s) for y, s in reversed(pts[:-1])]
    rows = [ring(a, x - w / 2), ring(c, x - w / 2), ring(c, x + w / 2), ring(a, x + w / 2)]
    m = min(len(r) for r in rows)
    verts = [v for r in rows for v in r[:m]]
    faces = [(k * m + i, k * m + i + 1, (k + 1) * m + i + 1, (k + 1) * m + i) for k in range(3) for i in range(m - 1)]
    ob = S.mesh_object("rib", verts, faces, b.m["pit"], False)
    c0 = D(x, .5, 0)
    if sum((c0 - p.center).dot(p.normal) for p in ob.data.polygons if abs(F.inv(p.center)[0] - x) < w * .3) < 0:
        ob.data.flip_normals()
    b.add("cabin", ob)


def console(b, x0, x1, y, floor, s0, s1):
    """Side consoles: a switch panel on top, faced down to the floor."""
    m = b.m
    # the hull narrows towards the keel: the box ends where it would meet the skin
    while floor < y - .1 and min(WALL.half(x0, floor), WALL.half(x1, floor)) < s1 + .012:
        floor += .01
    r = b.atlas.regions["pCon"]
    w = r["w"] / r["ppm"]
    for sd in (-1, 1):
        a, c = (x1, x0) if sd < 0 else (x0, x1)
        pts = [(a, y, sd * s0), (c, y, sd * s0), (c, y + .02, sd * s1), (a, y + .02, sd * s1)]
        q = quad(b, "pCon", [D(*p) for p in pts], w=min(w, x1 - x0))
        if q.data.polygons[0].normal.z < 0:
            q.data.flip_normals()
        b.add("pit", q)
        b.add("pit", box("con", ((x0 + x1) / 2, (y - .004 + floor) / 2, sd * (s0 + s1) / 2), (x1 - x0, y - .004 - floor, s1 - s0), m["pit"], .006))


def panel(b, region, f, depth=.10):
    r = b.atlas.regions[region]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    b.add("pit", face_quad(b, region, f, w, h), f.box("pbox", 0, 0, 0, (w + .012, h + .012, depth), b.m["pit"], .008))
    bezels(b, "pit", region, f, w, h)
    b.live.append((region, f, w, h))
    return w, h


def build(b, root):
    m = b.m
    b.live = []
    b.pans = {"F": D(*GUN_PAN), "R": D(*PIL_PAN)}
    # floors and walls
    deck(b, "pit", .36, MID_X, GUN_FLOOR, .5, 2)
    deck(b, "pit", MID_X + .02, BULK, PIL_FLOOR, .5, 2)
    wall_plate(b, "pit", MID_X, GUN_FLOOR - .03, .60, m["pit"])
    wall_plate(b, "pit", BULK - .02, PIL_FLOOR - .03, 1.17, m["pit"])
    wall_plate(b, "cabin", BULK + .001, CAB_Y - .04, 1.20, m["cabin"])
    gunner(b)
    pilot(b)
    for k, fl in (("F", GUN_FLOOR), ("R", PIL_FLOOR)):
        b.add("pit", *P.seat("seat", b.pans[k], D((GUN_PAN if k == "F" else PIL_PAN)[0], fl).z, m))
    g = b.pans["F"]
    C.cockpit("Mi35", root, m, (
        {"name": "Mi35_Pilot", "tag": "R", "pan": b.pans["R"], "floor": D(PIL_PAN[0] - .4, PIL_FLOOR).z, "feet": .62},
        {"name": "DoorGunner_L", "tag": "F", "pan": g, "floor": D(GUN_PAN[0] - .4, GUN_FLOOR).z, "feet": .62,
         "hands": ((g[0] + .17, g[1] + .40, g[2] + .30), (g[0] - .17, g[1] + .40, g[2] + .30))}), russian=True)
    cabin(b)


def gunner(b):
    m = b.m
    f = P.Face(D(.60, .245), math.radians(14))
    w, h = panel(b, "pGun", f)
    b.add("pit", box("hood", (.565, .385, 0), (.16, .012, w + .02), m["pdark"], .004, 4))
    # the sight's display on its column in front of him, handgrips either side
    fm = P.Face(D(.735, .43), math.radians(22))
    b.screen = fm
    if SCREENS:
        b.add("pit", *P.mfd("SightMFD", fm, 0, 0, .25, .205, m, page=3))
    b.add("pit", tube("col", [(.70, .32, 0), (.72, .0, 0), (.74, GUN_FLOOR, 0)], .035, m["pdark"], 10), box("colb", (.715, .335, 0), (.10, .06, .14), m["pdark"], .01))
    g = b.pans["F"]
    for k in (1, -1):
        h0 = Vector((k * .17, g.y + .41, g.z + .30))
        b.add("pit", S.tube("ghr", [D(.72, .29, k * .05), D(.74, .22, k * .13), h0 + Vector((0, .02, -.07))], .012, 7, m["pmetal"], True), S.tube("ghg", [h0 + Vector((0, .02, -.08)), h0 + Vector((0, -.01, .05))], .020, 9, m["pdark"], True))
    console(b, .80, 1.55, .12, GUN_FLOOR, .40, .535)
    # map case
    b.add("pit", box("map", (1.05, .0, .385), (.26, .18, .02), m["canvas"], .006))


def pilot(b):
    m = b.m
    f = P.Face(D(1.815, .80), math.radians(14))
    w, h = panel(b, "pPil", f)
    for k, pg in ((-1, 0), (1, 1)) if SCREENS else ():
        b.add("pit", *P.mfd("eng" if k > 0 else "flt", f, k * .235, .035, .25, .215, m, -.004, pg))
    b.add("pit", box("hood", (1.765, .995, 0), (.18, .014, .70), m["pdark"], .005, 4))
    mil_sights.asp17(b, F, F.inv(P.eye_of(b.pans["R"])), "pit", 1.004)
    b.add("pit", box("ped", (1.80, .46, 0), (.10, .36, .20), m["pit"], .01))
    console(b, 2.03, 2.80, .60, PIL_FLOOR, .40, .545)
    # breaker panel on the port wall behind him, oxygen bottle, first aid tin
    b.add("pit", box("brk", (2.88, .80, -.56), (.10, .36, .20), m["pdark"], .01), box("aid", (2.90, .80, .55), (.08, .18, .18), m["pgrey"], .01), box("aidx", (2.858, .80, .55), (.004, .10, .03), m["pred"]), box("aidy", (2.858, .80, .55), (.004, .03, .10), m["pred"]))


def cabin(b):
    m = b.m
    deck(b, "cabin", BULK + .021, CAB_X1, CAB_Y, .55, 3)
    for x in (3.35, 3.83, 5.20, 5.76, 6.33):
        rib(b, x)
    # back-to-back bench down the middle
    x0, x1 = SEAT_X[0] - .27, SEAT_X[-1] + .27
    b.add("cabin", box("spine", ((x0 + x1) / 2, SEAT_Y + .30, 0), (x1 - x0, .50, .03), m["pgrey"], .006))
    for sd in (-1, 1):
        for x in SEAT_X:
            b.add("cabin", box("pan", (x, SEAT_Y - .022, sd * SEAT_S), (.50, .04, .38), m["canvas"], .012), box("back", (x, SEAT_Y + .29, sd * .035), (.48, .42, .03), m["canvas"], .01))
            for t in (-.15, .15):
                b.add("cabin", box("belt", (x + t, SEAT_Y + .001, sd * SEAT_S), (.04, .008, .36), m["strap"]))
        b.add("cabin", tube("rail", [(x0, SEAT_Y - .055, sd * .42), (x1, SEAT_Y - .055, sd * .42)], .016, m["pmetal"], 6), tube("rail", [(x0, SEAT_Y - .055, sd * .10), (x1, SEAT_Y - .055, sd * .10)], .016, m["pmetal"], 6))
        for i in range(5):
            x = x0 + .03 + (x1 - x0 - .06) * i / 4
            b.add("cabin", tube("leg", [(x, SEAT_Y - .06, sd * .42), (x, CAB_Y, sd * .30)], .013, m["pmetal"], 6), tube("leg", [(x, SEAT_Y - .06, sd * .10), (x, CAB_Y, sd * .26)], .012, m["pmetal"], 6))
        # roof ducts, grab handles by the doors, equipment at the ends
        b.add("cabin", tube("duct", [(3.02, 1.17, sd * .50), (6.38, 1.17, sd * .50)], .045, m["pgrey"], 8), tube("cable", [(3.02, 1.20, sd * .30), (6.38, 1.20, sd * .30)], .014, m["pdark"], 6))
        for x in (H.DOOR_X[0] - .05, H.DOOR_X[1] + .05):
            b.add("cabin", tube("grab", [(x, .45, sd * .80), (x, .47, sd * .76), (x, .85, sd * .755), (x, .87, sd * .79)], .012, m["yellow"], 6))
        b.add("cabin", box("sill", (sum(H.DOOR_X) / 2, CAB_Y + .004, sd * .80), (1.22, .012, .09), m["pmetal"], .003))
        b.add("cabin", box("box", (6.10, .24, sd * .55), (.52, .46, .38), m["pgrey"], .015), box("boxl", (6.10, .478, sd * .55), (.46, .012, .32), m["pdark"], .004))
        # rubber seal over the joint between the door halves
        b.add("door_Low_" + ("R" if sd > 0 else "L"), box("seal", (sum(H.DOOR_X) / 2, H.DOOR_SPLIT - .008, sd * (BODY.half(4.5, .53) - .053)), (1.24, .05, .012), m["rubber"]))
        # step treads and stays inside the lower door
        nm = "R" if sd > 0 else "L"
        for i in range(3):
            y = .10 + i * .15
            b.add("door_Low_" + nm, box("tread", (sum(H.DOOR_X) / 2, y, sd * (BODY.half(4.5, y) - .058)), (1.06, .03, .026), m["pmetal"], .004))
    for x in (3.6, 5.0, 6.0):
        b.add("cabin", K.lathe("dome", [(.065, .0), (.06, .02), (.04, .035), (0, .04)], D(x, 1.255, 0), F.dir(0, -1, 0), m["lamp"], 12))

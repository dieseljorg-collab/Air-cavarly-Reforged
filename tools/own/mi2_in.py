"""Mi-2URN inside: enough for looking in through the glass, since nobody but the enemy flies it. Turquoise panel on its
box, two seats with crew and moving controls, the cabin's double bench over the fuel tank, rocket crates."""
import math

from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mi2_hull as H
import mi2_paint as T
import mil_lib as K

D, F, FLOOR = H.D, H.F, H.FLOOR
SEAT_X, SEAT_Y, SEAT_S = 1.42, .860, .340


def build(b, root):
    shell(b)
    cockpit(b)
    cabin(b)
    crew(b, root)


def wall(x, y=None):
    return H.CORE.half(x, FLOOR + .004 if y is None else y)


def shell(b):
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    H.o.deck(b, "pit", .42, H.BULK - .004, FLOOR + .003, .6, 3, lambda x: wall(x) - .004)
    # frames round the cabin and the padded roof beam between the cabin's front and the cockpit
    for x in (H.sx(560), H.sx(818), H.sx(1030)):
        A(H.o.band(H.CORE, x, .05, .035, m["pgrey"], 14))
    # the overhead panel with its rows of breakers
    y = H.CORE.sec(.98)[2] - .10
    A(K.prism_side("ovh", F, [(.98, y - .03), (1.42, y + .05), (1.42, y + .13), (.98, y + .06)], -.17, .17, m["pdark"]))
    for i in range(4):
        for j in range(6):
            t = .1 + .24 * i
            A(S.box("ovk", D(.98 + .44 * t, y - .034 + .08 * t, -.125 + .05 * j), (.014, .014, .020), m["pmetal"] if (i + j) % 3 else m["red"]))


def cockpit(b):
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    w, h = T.PANEL
    f = P.Face(D(.74, 1.085, -.17), math.radians(12))
    A(H.o.face_poly(b, "pMain", f, w, h, K.round_poly([(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2 - .01), (-w / 2, h / 2 - .01)], .05, 4), .002))
    H.o.bezels(b, "pit", "pMain", f, w, h, .030)
    # its grey box runs forward to the nose, the black hood over it
    lo, hi = (F.inv(f.p(0, v, -.012)) for v in (-h / 2 + .01, h / 2 - .02))
    ob = K.prism_side("pbx", F, [lo[:2], hi[:2], (.30, hi[1] - .02), (.24, lo[1])], -.17 - w / 2 + .012, -.17 + w / 2 - .012, m["pgrey"])
    core = K.skin("cr", F, K.Loft(H.POD.st, .05), [x for x in H.XS if .1 < x < 1.3], H.N, m["pgrey"])
    K.boolean(ob, core, 'INTERSECT')
    A(ob)
    edge = K.round_poly([(-w / 2, -h / 2 + .10), (-w / 2, h / 2), (w / 2, h / 2), (w / 2, -h / 2 + .10)], .055, 4)
    k = [q for q in edge if q[1] > -h / 2 + .13]
    k = sorted(k, key=lambda q: q[0])
    A(S.tube("hood", [f.p(u, v, .012) for u, v in [(-w / 2, 0)] + k + [(w / 2, 0)]], .016, 7, m["hood"], True))
    for u in (-.20, .20):
        A(S.tube("leg", [f.p(u, -h / 2, -.03), D(.70, FLOOR, -.17 + u * .8)], .016, 7, m["pmetal"], True))
    # the fan on top of the panel, the gunsight in front of the pilot
    c = f.p(.24, h / 2 + .10, -.02)
    A(K.lathe("fanm", [(0, -.07), (.028, -.065), (.030, .0), (.012, .02)], c, F.dir(1, 0), m["black"], 10, caps=False), S.tube("fans", [f.p(.24, h / 2 - .01, -.02), c], .008, 6, m["black"], True))
    for i in range(4):
        t = i * math.pi / 2
        u, v = Vector((math.cos(t), 0, math.sin(t))), Vector((-math.sin(t), 0, math.cos(t)))
        A(S.mesh_object("fanb", [c + Vector((0, -.022, 0)) + q for q in (u * .012, u * .05 + v * .028, u * .075, u * .05 - v * .022)], [(0, 1, 2, 3), (3, 2, 1, 0)], m["black"], False))
    s = f.p(-.17, h / 2 + .02, .0)
    A(S.box("pks", s + Vector((0, 0, .02)), (.07, .09, .07), m["black"]), S.tube("pkt", [s + Vector((0, 0, .05)), s + Vector((0, -.015, .10))], .026, 10, m["black"], True))
    g = [s + Vector((x, -.035 + .05 * (z - .08) / .10, z)) for x, z in ((-.040, .10), (.040, .10), (.040, .185), (-.040, .185))]
    A(S.tube("pkf", g + g[:1], .004, 5, m["black"], True))
    b.add("glass", S.mesh_object("pkg", g, [(0, 1, 2, 3), (3, 2, 1, 0)], m["glass"], False))
    # side consoles against the walls, a low box between the seats
    for sd in (1, -1):
        s0 = wall(1.0, .72) - .055
        A(H.shell("con", [(.95, sd * s0 - .05, sd * s0 + .05, .74, .86), (1.62, sd * s0 - .05, sd * s0 + .05, .74, .86)], m["pgrey"], .012))
        for i in range(7):
            A(S.box("csw", D(1.0 + .085 * i, .868, sd * s0), (.018, .022, .016), m["pdark"] if i % 3 else m["pmetal"]))
    A(H.shell("mid", [(1.05, -.09, .09, FLOOR, .80), (1.60, -.09, .09, FLOOR, .84)], m["pgrey"], .015), H.shell("midp", [(1.08, -.075, .075, .80, .813), (1.55, -.075, .075, .835, .848)], m["pdark"], .006))
    for i in range(3):
        for j in range(3):
            A(S.cylinder("mkn", D(1.15 + .12 * i, .81 + .010 * i, -.045 + .045 * j), D(1.15 + .12 * i, .838 + .010 * i, -.045 + .045 * j), .010, None, 8, m["pmetal"] if j == 1 else m["black"]))
    b.pans = {}
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = b.pans[nm] = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        A(*P.seat("seat" + nm, pan, D(0, FLOOR).z, m, armour=False, width=.44))


def cabin(b):
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    # the fuel tank under two benches back to back
    A(H.shell("tank", [(2.42, -.44, .44, FLOOR, .94), (3.28, -.44, .44, FLOOR, .94)], m["pgrey"], .03))
    for x0, x1, xb, lean in ((2.40, 2.80, 2.80, .05), (2.92, 3.32, 2.92, -.05)):
        for k in (-1, 0, 1):
            A(H.shell("cus", [(x0 + .01, k * .40 - .195, k * .40 + .195, .94, 1.04), (x1 - .01, k * .40 - .195, k * .40 + .195, .94, 1.04)], m["seatpad"], .03))
            A(K.prism_side("bck", F, K.round_poly([(xb - .035, 1.03), (xb + .035, 1.03), (xb + .035 + lean, 1.50), (xb - .035 + lean, 1.50)], .025), k * .40 - .19, k * .40 + .19, m["seatpad"]))
    # crates of rockets by the aft door and the cannon's belt box behind the pilot
    for x0, x1, s, y0, y1 in ((3.55, 4.40, .20, FLOOR, .86), (3.60, 4.45, -.20, FLOOR, .86), (3.58, 4.42, .21, .865, 1.10)):
        A(H.shell("crt", [(x0, s - .17, s + .17, y0 + .004, y1), (x1, s - .17, s + .17, y0 + .004, y1)], m["crate"], .010))
        for x in (x0 + .16, x1 - .16):
            A(H.box("cbd", (x, (y0 + y1) / 2 + .004, s), (.05, y1 - y0 + .010, .356), m["steel_d"]))
    A(H.shell("ammo", [(1.94, -.47, -.18, FLOOR + .004, 1.00), (2.30, -.47, -.18, FLOOR + .004, 1.00)], m["store"], .02))


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(0, FLOOR).z
    spec = {"cyclic_at": ((0, y + .36, fl + .01), (0, y + .37, z + .24)), "collective_at": ((-.262, y - .10, z - .06), (-.262, y + .22, z + .10)), "pedals_at": (.090, y + .56, fl + .195)}
    b.rig = C.deck("Mi2", root, b.m, (("Mi2_Pilot", b.pans["L"]), ("Mi2_Gunner", b.pans["R"])), spec, russian=True)

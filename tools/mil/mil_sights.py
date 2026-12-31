"""The pilots' gunsights: a lit pattern thrown on a slanted glass at the pilot's eye height. The game draws the
pattern (ReflexSight), so the glass goes on its own node, `sight_glass`; everything else on the cockpit's.

  pkv     Mi-8, Mi-17: hung from the overhead panel, glass under it (DCS Mi-8MTV2 manual, figure 11.9)
  asp17   Hind: on top of the pilot's panel (DCS Mi-24P quick start, figure 4.6)
  sfom    Gazelle: on a folding arm from the roof, shown with guns or rockets, as in the DCS SA 342L"""
import math

from mathutils import Vector

import heli_lib as S
import mil_lib as K


def _glass(b, F, c, w, h, tilt, mat, top_round=0.0):
    """The reflector: middle c (drawing frame), its top leaning aft by `tilt` (forward when negative)."""
    x, y, s = c
    ax, ay = math.sin(tilt), math.cos(tilt)
    if top_round > 0.0:
        r = top_round
        pts = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2 - r)]
        pts += [(w / 2 * math.cos(math.pi * i / 10), h / 2 - r + r * math.sin(math.pi * i / 10)) for i in range(1, 10)] + [(-w / 2, h / 2 - r)]
    else:
        k = w * .16
        pts = [(-w / 2, h / 2), (-w / 2, -h / 2 + k), (-w / 2 + k, -h / 2), (w / 2 - k, -h / 2), (w / 2, -h / 2 + k), (w / 2, h / 2)]
        pts = S.round_path(pts)
    P = lambda u, v, d=0.0: F.D(x + v * ax + d * ay, y + v * ay - d * ax, s + u)          # noqa: E731
    g = S.mesh_object("sgl", [P(u, v) for u, v in pts], [tuple(range(len(pts)))], mat, False)
    if g.data.polygons[0].normal.dot(F.dir(1, 0)) < 0:
        g.data.flip_normals()
    b.add("sight_glass", g)
    return P


def pkv(b, F, eye, node, mount):
    """`eye` and `mount` (the bracket's foot on the overhead panel) in the drawing frame."""
    m = b.m
    dk, mt = m["pdark"], m["pmetal"]
    A = lambda *q: b.add(node, *q)          # noqa: E731
    # sized so that the 200 mil ring (80 mm across at this distance) stands well inside the glass at every setting
    # used in flight; the middle of the glass lies 100 mils under the eye
    x, y, s = eye[0] - .40, eye[1] - .040, eye[2]
    w, h = .116, .164
    aft, up, sd = F.dir(1, 0), F.dir(0, 1), F.dir(0, 0, 1)
    P = _glass(b, F, (x, y, s), w, h, math.radians(-38), m["glass"])
    # its frame: a thin black rim all the way round, over the glass's border
    k = w * .16
    rim = [(-w / 2, h / 2 + .006), (-w / 2, -h / 2 + k), (-w / 2 + k, -h / 2), (w / 2 - k, -h / 2), (w / 2, -h / 2 + k), (w / 2, h / 2 + .006)]
    A(S.tube("skr", [P(u, v) for u, v in S.round_path(rim)], .0034, 8, dk, True))
    t = y + .068                                # the body's floor
    # body: a deep casting, its lens looking down on the glass, the forehead pad towards the pilot
    A(K.prism_side("skb", F, K.round_poly([(x - .075, t + .004), (x + .070, t), (x + .070, t + .052), (x + .012, t + .082), (x - .050, t + .078), (x - .090, t + .040)], .007), s - .052, s + .052, dk))
    A(K.prism_side("skp", F, K.round_poly([(x + .070, t + .004), (x + .118, t + .007), (x + .118, t + .049), (x + .070, t + .050)], .006), s - .044, s + .044, m["rubber"]))
    for v in (.012, .040):
        A(K.lathe("sks", [(.004, 0), (.004, .002), (0, .003)], F.D(x + .058, t + v, s + .052), sd, mt, 8, caps=False), K.lathe("sks", [(.004, 0), (.004, .002), (0, .003)], F.D(x - .040, t + v, s + .052), sd, mt, 8, caps=False))
    A(K.lathe("skl", [(.030, 0), (.030, .010), (.026, .010), (.026, .002), (0, .002)], F.D(x - .020, t + .003, s), -up, dk, 20, caps=False))
    # the elevation knob on its port side: a scale ring and a dished grip facing the pilot
    k = F.D(x + .046, t + .036, s - .087)
    A(K.lathe("skn", [(.026, -.020), (.036, -.016), (.036, .000), (.034, .003), (.026, .003)], k, aft, mt, 26, caps=False), K.lathe("skg", [(.026, .000), (.026, .020), (.023, .022), (.018, .010), (0, .008)], k, aft, dk, 22, caps=False))
    for i in range(20):                          # its marks, every 20 mils longer
        a = 2 * math.pi * i / 20
        d = up * math.cos(a) + sd * math.sin(a)
        A(S.tube("skm", [k + d * (.0290 if i % 5 else .0275) + aft * .0034, k + d * .0335 + aft * .0034], .0006, 3, dk, True))
    A(S.box("ska", F.D(x + .030, t + .036, s - .062), (.026, .022, .022), dk, bevel=.003))
    # stowed ring sight and sun filter in front of the glass
    A(S.tube("skf", [F.D(x - .084, t + .020, s - .046), F.D(x - .100, t + .010, s - .046), F.D(x - .100, t + .010, s + .046), F.D(x - .084, t + .020, s + .046)], .0035, 6, dk, True))
    A(F_box(F, "sfh", (x - .098, t + .020, s), (.004, .022, .084), dk))
    # the bracket: knuckle on the body's top, a post to the overhead panel; the lamp's lead
    kx, ky = x - .010, t + .104
    A(K.lathe("skk", [(0, -.026), (.017, -.026), (.017, .026), (0, .026)], F.D(kx, ky, s), sd, mt, 14, caps=False), F_box(F, "skc", (kx, t + .088, s), (.030, .022, .028), dk))
    A(S.tube("skq", [F.D(kx, ky, s), F.D(*mount)], .013, 8, mt, True), F_box(F, "skz", (mount[0], mount[1] - .004, mount[2]), (.070, .012, .060), dk))
    A(K.lathe("skx", [(.013, 0), (.013, .030), (.010, .036), (0, .036)], F.D(x - .078, t + .040, s), F.dir(-1, .35).normalized(), dk, 12, caps=False))
    A(S.tube("skw", [F.D(x - .108, t + .050, s), F.D(x - .150, t + .080, s + .010), F.D(x - .140, t + .150, s + .020), F.D((x - .10 + mount[0]) / 2, mount[1] - .06, s + .025), F.D(mount[0] - .010, mount[1], s + .022)], .0055, 6, m["rubber"], True))


def F_box(F, name, c, size, mat, bevel=.003):
    """Box in the drawing frame: size along (x, y, s)."""
    return S.box(name, F.D(*c), (size[2], size[0], size[1]), mat, bevel=bevel)


def asp17(b, F, eye, node, top):
    """The Hind's sight head standing on the pilot's panel; `top` = the coaming's height."""
    m = b.m
    dk, mt = m["pdark"], m["pmetal"]
    A = lambda *q: b.add(node, *q)          # noqa: E731
    s = eye[2]
    x = eye[0] - .50
    w, h = .140, .190
    y = eye[1] - .030
    P = _glass(b, F, (x, y, s), w, h, math.radians(30), m["glass"], .060)
    for u in (-1, 1):                           # the glass's two arms, taller at the back
        pts = [(x - .070, y - .105), (x + .020, y - .105), (x + .042, y + .040), (x + .030, y + .044), (x - .016, y - .030)]
        A(K.prism_side("sgy", F, pts, s + u * (w / 2 + .002), s + u * (w / 2 + .010), dk))
        A(S.tube("sgy2", [P(u * (w / 2 + .001), h / 2 - .062, .001), P(u * (w / 2 + .001), -h / 2 + .01, .001)], .003, 5, dk, True))
    arch = [(w / 2 * math.cos(math.pi * i / 14), h / 2 - .060 + .060 * math.sin(math.pi * i / 14)) for i in range(15)]
    A(S.tube("sgr", [P(u, v) for u, v in arch], .0026, 6, dk, True))
    for v in (.012, -.050):                     # stop pins on the port arm
        A(K.lathe("sgq", [(.006, 0), (.006, .016), (0, .017)], F.D(x + .012, y + v, s - w / 2 - .010), F.dir(0, 0, -1), mt, 10, caps=False))
    # the head: a wide sloping casting with the lens well on top
    t = y - .100
    A(K.prism_side("sgb", F, K.round_poly([(x - .110, top - .010), (x + .092, top - .010), (x + .092, t - .040), (x + .062, t), (x - .110, t)], .008), s - .098, s + .098, dk))
    A(K.lathe("sgw", [(.060, 0), (.060, .010), (.054, .010), (.052, .002), (0, .002)], F.D(x - .020, t - .001, s), F.dir(0, 1), dk, 28, caps=False), K.lathe("sgv", [(.050, .0032), (0, .0036)], F.D(x - .020, t - .001, s), F.dir(0, 1), m["lens"] if "lens" in m else m["glass"], 24, caps=False))
    for u in (-1, 1):                           # side boxes with their thumb wheels
        A(F_box(F, "sgs", (x + .040, (top + t) / 2 - .016, s + u * .118), (.110, t - top - .018, .040), dk, .006))
        A(K.lathe("sgt", [(.012, 0), (.012, .012), (0, .013)], F.D(x + .095, top + .030, s + u * .118), F.dir(1, 0), mt, 12, caps=False))
        A(K.lathe("sgu", [(.015, -.004), (.014, .016), (0, .018)], F.D(x + .092, top + .022, s + u * .062), F.dir(1, 0), m["pgrey"], 14, caps=False))
        for i, q in enumerate(("pred", "pyel")):
            if q in m:
                A(K.lathe("sgi", [(.004, 0), (.003, .003), (0, .004)], F.D(x + .078, t - .010 - i * .013, s + u * .088), F.dir(.7, .7).normalized(), m[q], 8, caps=False))
    # the mode window (six captions) and the forehead guard rail
    f = F_box(F, "sgm", (x + .092, (top + t) / 2 + .002, s), (.012, .040, .088), dk, .002)
    A(f)
    for i in range(3):
        for j in range(2):
            A(F_box(F, "sgn", (x + .0985, (top + t) / 2 - .008 + j * .019, s - .026 + i * .026), (.002, .015, .022), m["pgrey"], .0))
    A(F_box(F, "sgf", (x - .010, top - .012, s), (.190, .012, .250), dk, .003))


def sfom(b, F, eye, node, mount):
    """A small sight head on a folding arm: a lamp barrel over a clear glass."""
    m = b.m
    dk, mt = m["pdark"], m["pmetal"]
    A = lambda *q: b.add(node, *q)          # noqa: E731
    x, y, s = eye[0] - .44, eye[1] - .010, eye[2]
    w, h = .092, .100
    aft, up, sd = F.dir(1, 0), F.dir(0, 1), F.dir(0, 0, 1)
    P = _glass(b, F, (x, y, s), w, h, math.radians(-40), m["glass"])
    pts = [(-w / 2 - .003, h / 2 + .012), (-w / 2 - .003, -h / 2 + .012), (-w / 2 + .012, -h / 2 - .003), (w / 2 - .012, -h / 2 - .003), (w / 2 + .003, -h / 2 + .012), (w / 2 + .003, h / 2 + .012)]
    A(S.tube("sfr", [P(u, v) for u, v in pts], .0036, 6, dk, True))
    t = y + .044
    A(K.prism_side("sfb", F, K.round_poly([(x - .080, t), (x + .040, t), (x + .040, t + .040), (x + .010, t + .058), (x - .080, t + .050)], .008), s - .050, s + .050, dk))
    A(K.lathe("sfl", [(.036, 0), (.036, .008), (.031, .008), (.031, .002), (0, .002)], F.D(x - .022, t + .002, s), -up, dk, 20, caps=False))
    A(K.lathe("sfk", [(.018, 0), (.018, .014), (.015, .016), (0, .016)], F.D(x - .010, t + .028, s + .050), sd, mt, 16, caps=False), K.lathe("sfp", [(.010, 0), (.009, .012), (0, .013)], F.D(x + .040, t + .020, s - .028), aft, mt, 10, caps=False))
    # arm: a flat link from the head's hinge to its foot on the roof frame
    a, c = Vector((x - .020, t + .070)), Vector((mount[0], mount[1] - .018))
    d = (c - a).normalized()
    q = Vector((-d.y, d.x)) * .012
    A(K.prism_side("sfa", F, [tuple(a - d * .012 - q), tuple(c + d * .012 - q), tuple(c + d * .012 + q), tuple(a - d * .012 + q)], s - .009, s + .009, dk))
    for e in (a, c):
        A(K.lathe("sfn", [(0, -.021), (.015, -.021), (.015, .021), (0, .021)], F.D(e.x, e.y, s), sd, mt, 14, caps=False))
    A(F_box(F, "sfe", (a.x, t + .056, s), (.030, .020, .040), dk), F_box(F, "sff", (mount[0], mount[1] - .006, s), (.060, .014, .056), dk))

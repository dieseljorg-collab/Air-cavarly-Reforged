"""The Little Bird's inside: the 500's T-shaped panel on its console, two armoured seats, the cabin behind
them. The gunship carries its ammunition cans and black boxes there, the troop carrier its ropes and radios:
each fit's kit is a node of its own."""
import math



import ah6j_hull as H
import ah6j_paint as T
import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
from ah6j_hull import CAB_X1, CORE, D, F, FLOOR, FLOOR2, box, o, shell, tube

SEAT_X, SEAT_Y, SEAT_S, SEAT_W = 1.255, .945, .330, .400
FACE_X, FACE_Y, TILT = .665, 1.345, 8.0        # middle of the panel's face, how far it leans back
QUILT_X, PIT_X0 = 1.482, .490


def build(b, root):
    o.lining(b, ("body",), CORE, QUILT_X, CAB_X1, .36)
    b.pans, b.live = {}, []
    floor(b)
    panel(b)
    seats(b)
    cabin(b)
    small(b)
    ammo(b)
    lift(b)
    crew(b, root)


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


def floor(b):
    wall = lambda x: CORE.half(x, H.step(x) + .004) + .010          # noqa: E731
    o.deck(b, "pit", PIT_X0, 1.470, FLOOR + .003, .25, 4, wall, "floor")
    o.deck(b, "cabin", QUILT_X, CAB_X1, FLOOR2 + .003, .31, 4, wall, "floor")
    b.add("pit", box("lip", (PIT_X0, FLOOR - .012, 0), (.018, .034, 2 * CORE.half(PIT_X0 + .02, FLOOR) - .04), b.m["pit"]))


def loft_to(name, f, pts, back, mat):
    """Sides and back of a box whose face is the outline pts: back = [(depth, shrink u, shrink v, shift v)]."""
    n = len(pts)
    vs = [f.p(u, v, 0) for u, v in pts]
    for d, ku, kv, dv in back:
        vs += [f.p(u * ku, v * kv + dv, -d) for u, v in pts]
    k = len(back)
    ob = S.mesh_object(name, vs, [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(k) for i in range(n)] + [tuple(range(k * n, (k + 1) * n))], mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.6)
    return ob


def panel(b):
    m = b.m
    w, h = T.PANEL
    f = b.panel_face = P.Face(D(FACE_X, FACE_Y, 0), math.radians(TILT))
    pts = K.round_poly([(-w / 2 + .030, -h / 2), (w / 2 - .030, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)], .045)
    b.add("pit", o.face_poly(b, "pMain", f, w, h, pts), loft_to("pbody", f, pts, [(.08, 1.0, 1.0, 0), (.20, .86, .82, .010), (.29, .50, .45, .02)], m["pdark"]))
    fit(b, "pMain", f, w, h)
    b.live.append(("pMain", f, w, h))
    # the hood: one lip all round, deep over the top, shallow at the foot
    n = len(pts)
    e = lambda u, v, g: (u + math.copysign(g, u), v + math.copysign(g, v))          # noqa: E731
    dep = lambda v: .022 + .068 * max(min((v / h + .5 - .30) / .60, 1), 0)          # noqa: E731
    vs = [f.p(*e(u, v, g), d0 + dep(v) * k) for g, d0, k in ((.010, -.05, 0), (.012, .0, 1), (.004, .0, 1), (-.001, .0, 0)) for u, v in pts]
    hd = S.mesh_object("hood", vs, [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(3) for i in range(n)], m["hood"], True)
    S.fix_normals(hd)
    hd.data.set_sharp_from_angle(angle=.7)
    b.add("pit", hd)
    # raised frame round the sensor screen, keys standing under it
    for u, v, sw, sh, _ in b.atlas.screens:
        for du, dv, bw, bh in ((-sw / 2 - .007, 0, .011, sh + .024), (sw / 2 + .007, 0, .011, sh + .024), (0, sh / 2 + .007, sw + .004, .011), (0, -sh / 2 - .007, sw + .004, .011)):
            b.add("pit", f.box("scr", u - w / 2 + du, v - h / 2 + dv, .006, (bw, bh, .012), m["pdark"], .002))
        for i in range(7):
            b.add("pit", f.box("key", u - w / 2 - .064 + .0214 * i, .127 - h / 2, .003, (.015, .009, .006), m["pgrey"]))
    # console: its face slopes aft to the floor, cheeks swelling forward into the pedal bay
    w2, h2 = T.CON
    top, foot = (.700, 1.166), (.862, FLOOR + .030)
    ln = math.hypot(foot[0] - top[0], top[1] - foot[1])
    g = P.Face(D((top[0] + foot[0]) / 2, (top[1] + foot[1]) / 2, 0), math.atan2(foot[0] - top[0], top[1] - foot[1]))
    q = K.round_poly([(-w2 / 2, -ln / 2), (w2 / 2, -ln / 2), (w2 / 2, ln / 2), (-w2 / 2, ln / 2)], .012)
    fc = o.face_poly(b, "pCon", g, w2, ln, q)
    uvl = fc.data.uv_layers["UVMap"]
    for li, l in enumerate(fc.data.loops):
        u, v = q[l.vertex_index]
        uvl.data[li].uv = b.atlas.uv("pCon", u + w2 / 2, (v / ln + .5) * h2)
    b.add("pit", fc)
    k = ln / h2
    a = b.atlas
    for lst in (a.knobs, a.toggles, a.guards):
        lst["pCon"] = [(z[0], z[1] * k) + tuple(z[2:]) for z in lst.get("pCon", [])]
    fit(b, "pCon", g, w2, ln)
    hw = w2 / 2
    b.add("pit", K.prism_side("con", F, [(top[0] - .002, top[1] + .02), (foot[0] - .002, foot[1]), (foot[0] + .006, FLOOR), (.55, FLOOR), (.50, .80), (.47, 1.12), (.52, 1.22), (.66, 1.22)], -hw, hw, m["pdark"]))
    for sd in (-1, 1):          # access plates with quarter-turn studs on the cheeks
        b.add("pit", box("cpl", (.655, .945, sd * (hw + .003)), (.20, .30, .006), m["pit"], .003))
        for x, y in ((.57, .81), (.74, .81), (.57, 1.08), (.70, 1.08)):
            b.add("pit", K.lathe("cst", [(.007, 0), (.006, .003), (0, .003)], D(x, y, sd * (hw + .006)), F.dir(0, 0, sd), m["pmetal"], 7, caps=False))
    # cables out of the panel's back, down into the console
    for s in (-.10, -.05, .0, .06, .11):
        b.add("pit", tube("lom", [(.46, 1.36, s), (.415, 1.28, s * 1.1), (.44, 1.16, s * .9), (.50, 1.08, s * .7)], .011, m["black"], 6))


def seats(b):
    """Seats on their boxes: padded pan, ribbed back, a plate of armour round the outboard side."""
    m = b.m
    w = SEAT_W
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    back = lambda y: SEAT_X + .195 + (y - SEAT_Y) * .20          # noqa: E731
    for sd, nm in ((-1, "L"), (1, "R")):
        s = sd * SEAT_S
        b.pans[nm] = D(SEAT_X, SEAT_Y, s)
        a, c = s - w / 2, s + w / 2
        A(shell("sbx", [(1.045, a + .02, c - .02, FLOOR, SEAT_Y - .105), (1.060, a + .01, c - .01, FLOOR, SEAT_Y - .090), (1.468, a + .01, c - .01, FLOOR, SEAT_Y - .100)], m["pit"], .010))
        A(shell("span", [(SEAT_X - .215, a + .02, c - .02, SEAT_Y - .070, SEAT_Y + .000), (SEAT_X - .180, a, c, SEAT_Y - .092, SEAT_Y + .016), (SEAT_X - .05, a, c, SEAT_Y - .098, SEAT_Y + .002), (SEAT_X + .150, a, c, SEAT_Y - .100, SEAT_Y - .006), (SEAT_X + .205, a + .02, c - .02, SEAT_Y - .095, SEAT_Y - .010)], m["cloth"], .025))
        for i in range(5):                       # the back: five padded ribs on a plate
            q = a + w * (i + .5) / 5
            p = [(back(y) - .012, y, q) for y in (SEAT_Y + .010, SEAT_Y + .20, SEAT_Y + .42, SEAT_Y + .60)]
            A(tube("srb", p, w * .097, m["cloth"], 8, [w * .088, w * .100, w * .098, w * .080]))
        A(K.prism_side("spl", F, [(back(SEAT_Y - .02) + .015, SEAT_Y - .02), (back(SEAT_Y + .66) + .015, SEAT_Y + .66), (back(SEAT_Y + .66) + .030, SEAT_Y + .66), (back(SEAT_Y - .02) + .030, SEAT_Y - .02)], a - .005, c + .005, m["armour"]))
        # armour: the plate's side, cut away for the arm
        t = c + .006 if sd > 0 else a - .006
        A(K.prism_side("sar", F, [(1.300, SEAT_Y - .05), (back(SEAT_Y) + .03, SEAT_Y - .05), (back(SEAT_Y + .60) + .03, SEAT_Y + .60), (back(SEAT_Y + .60) - .10, SEAT_Y + .60), (back(SEAT_Y + .30) - .11, SEAT_Y + .33), (1.300, SEAT_Y + .14)], min(t, t + sd * .012), max(t, t + sd * .012), m["armour"]))
        y = SEAT_Y + .735
        A(box("hrs", (back(y) - .012, y, s), (.055, .120, .215), m["cloth"], .020, -10))
        for q in (-.07, .07):
            A(tube("hrp", [(back(SEAT_Y + .60) + .01, SEAT_Y + .60, s + q), (back(y) + .01, y, s + q)], .008, m["pmetal"], 6))
        for q in (-1, 1):                        # harness over the shoulders and across the lap
            A(tube("sst", [(back(SEAT_Y + .66) + .02, SEAT_Y + .665, s + q * .06), (back(SEAT_Y + .56) - .055, SEAT_Y + .56, s + q * .070), (back(SEAT_Y + .30) - .058, SEAT_Y + .30, s + q * .085), (back(SEAT_Y + .08) - .055, SEAT_Y + .08, s + q * .125), (SEAT_X + .08, SEAT_Y + .014, s + q * .14)], .012, m["strap"], 4))
            A(tube("slb", [(SEAT_X + .15, SEAT_Y - .02, s + q * .196), (SEAT_X + .09, SEAT_Y + .014, s + q * .14), (SEAT_X + .01, SEAT_Y + .016, s + q * .05)], .012, m["strap"], 4))
        A(box("sbk", (SEAT_X + .01, SEAT_Y + .022, s), (.055, .014, .06), m["pmetal"], .004))
    # between the seats: a narrow box with the engine and fuel controls on top
    A(shell("mid", [(1.000, -.095, .095, FLOOR, .800), (1.030, -.100, .100, FLOOR, .850), (1.468, -.100, .100, FLOOR, .905)], m["pdark"], .010))
    for x, s, c in ((1.10, -.045, "pred"), (1.10, .045, "black"), (1.20, 0, "pyel")):
        yt = .850 + (x - 1.03) * .126
        A(tube("mlv", [(x, yt - .005, s), (x - .015, yt + .050, s)], .005, m["pmetal"], 6), S.uv_sphere("mlk", D(x - .017, yt + .058, s), .012, 9, 6, m[c]))
    for i in range(4):
        x = 1.29 + .045 * i
        A(box("mbx", (x, .850 + (x - 1.03) * .126 + .004, 0), (.034, .012, .15), m["pgrey"], .002, 7))


def cabin(b):
    """Behind the seats: the half-height bulkhead their backs stand on, frames, the firewall's hatch, the gearbox deck."""
    m = b.m
    A = lambda *q: b.add("cabin", *q)          # noqa: E731
    x = 1.640
    out = [(FLOOR2, .0)] + [(y, CORE.half(x, y) - .004) for y in (FLOOR2 + .01, .90, 1.05, 1.20, 1.32)] + [(1.385, CORE.half(x, 1.32) - .075), (1.385, 0)]
    for sd in (1, -1):
        vs = [D(x + e + (y - FLOOR2) * .10, y, sd * q) for e in (0, .014) for y, q in out]
        n = len(out)
        ob = S.mesh_object("bhd", vs, [tuple(range(n)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m["pit"], False)
        S.fix_normals(ob)
        A(ob)
        for q in (.10, .30, .50):                # stiffeners down its aft face
            A(box("bhs", (x + .050, 1.06, sd * q), (.020, .58, .022), m["pdark"], .003, 6))
    A(o.band(CORE, 2.385, .030, .022, m["quiltc"], 14, FLOOR2 + .05))
    # hatch in the firewall, two latches; the transmission's drip tray with its oil line on the ceiling
    A(box("fwh", (CAB_X1 - .008, 1.30, 0), (.012, .62, .62), m["pit"], .005))
    for s in (-.27, .27):
        for y in (1.08, 1.52):
            A(box("fwl", (CAB_X1 - .018, y, s), (.014, .045, .030), m["pmetal"], .003))
    top = lambda x: H.roof(x, .0, CORE)          # noqa: E731
    A(shell("trn", [(1.80, -.20, .20, 1.985, top(1.80) + .01), (1.84, -.235, .235, 1.955, top(1.84) + .01), (2.24, -.235, .235, 1.880, top(2.24) + .01), (2.30, -.19, .19, 1.890, top(2.30) + .01)], m["pdark"], .015))
    A(tube("trl", [(2.10, 1.905, .16), (2.14, 1.84, .18), (2.36, 1.72, .19), (CAB_X1 - .01, 1.66, .19)], .011, m["pmetal"], 6))
    # cabin lamp
    A(K.lathe("dom", [(.034, 0), (.030, .012), (.018, .020), (0, .022)], D(1.86, 1.953, 0), F.dir(0, -1), m["red_lamp"], 12, caps=False))


def small(b):
    m = b.m
    A = lambda *q: b.add("pit", *q)          # noqa: E731
    for sd in (-1, 1):
        # grab loop on the arch of the windscreen, by the pilot's outer hand
        p = [(x, y, sd * (CORE.half(x, y) - e)) for x, y, e in ((.800, 1.805, .0), (.850, 1.745, .035), (.945, 1.790, .050), (1.020, 1.895, .035), (1.020, 1.930, .0))]
        A(tube("grb", p, .009, m["rubber"], 7))
        # intercom box and its curly lead on the post behind the door
        A(box("ics", (1.605, 1.575, sd * (CORE.half(1.60, 1.575) - .030)), (.055, .085, .045), m["pdark"], .006))
        A(tube("icl", [(1.590, 1.535, sd * (CORE.half(1.60, 1.53) - .035)), (1.560, 1.47, sd * .560), (1.500, 1.52, sd * .500)], .006, m["black"], 5))
        # pedal shafts, map pocket ahead of the door
        A(tube("psh", [(.620, FLOOR + .080, sd * (SEAT_S - .19)), (.620, FLOOR + .080, sd * (SEAT_S + .08))], .010, m["pdark"], 6))
        A(tube("dfr", [(x, y, sd * (CORE.half(x, y) - .004)) for x, y in ((.505, .84), (.480, 1.00), (.470, 1.20), (.490, 1.38), (.525, 1.52))], .014, m["pit"], 6))
    # compass hanging from the windscreen's middle strip, outside-air gauge beside it
    x = .500
    y = H.roof(x, 0) - .030
    A(tube("cmb", [(x, y + .020, 0), (x + .02, y - .015, 0)], .009, m["pdark"], 6), box("cmp", (x + .035, y - .040, 0), (.060, .058, .064), m["pdark"], .012), box("cmf", (x + .0665, y - .038, 0), (.004, .028, .044), m["pgrey"]))
    A(K.lathe("oag", [(.026, -.012), (.028, .008), (.024, .010), (.022, .004)], D(.640, H.roof(.64) - .048, 0), F.dir(1, -.25), m["pdark"], 14, caps=False), K.lathe("oaf", [(.023, .005), (0, .005)], D(.640, H.roof(.64) - .048, 0), F.dir(1, -.25), m["white"], 14, caps=False))
    # extinguisher strapped to the bulkhead between the seats, radio leads
    e = (1.575, 0.0)
    A(tube("ext", [(e[0], .930, 0), (e[0] + .02, 1.200, 0)], .040, m["pred"], 12), tube("exn", [(e[0] + .02, 1.200, 0), (e[0] + .023, 1.250, 0)], .014, m["pmetal"], 6), tube("exl", [(e[0] + .02, 1.245, 0), (e[0] - .030, 1.262, 0)], .008, m["pdark"], 5), box("exb", (e[0] + .010, 1.07, 0), (.088, .022, .088), m["pmetal"], .004, 4))


def ammo(b):
    """The gunship's cabin: a tall can of 7.62 a side, their chutes' mouths, the sight's black boxes on the plank."""
    m = b.m
    A = lambda *q: b.add("ammo", *q)          # noqa: E731
    x0, x1 = 2.100, 2.365
    for sd in (1, -1):
        a, c = sorted((sd * .085, sd * .545))
        A(shell("can", [(x0, a, c, FLOOR2 + .005, 1.425), (x1, a, c, FLOOR2 + .005, 1.425)], m["can"], .008))
        A(box("cal", ((x0 + x1) / 2, 1.430, (a + c) / 2), (x1 - x0 + .012, .016, c - a + .012), m["pdark"], .004))
        for y in (.90, 1.10, 1.30):              # pressed ribs, latches on its outboard end
            A(box("car", (x0 - .004, y, (a + c) / 2), (.010, .022, c - a - .06), m["can"], .003))
        for x in (x0 + .06, x1 - .06):
            A(box("cac", (x, 1.385, sd * .550), (.024, .075, .012), m["pmetal"], .003))
        A(tube("cah", [(x0 + .07, 1.12, sd * .546), (x0 + .07, 1.12, sd * .568), (x1 - .07, 1.12, sd * .568), (x1 - .07, 1.12, sd * .546)], .007, m["pmetal"], 6))
        A(box("cat", (x0 - .001, 1.335, sd * .400), (.030, .080, .125), m["steel_d"], .005))          # the chute's mouth
        A(tube("cas", [(x1 - .03, FLOOR2 + .01, sd * .56), (x1 - .05, 1.43, sd * .555)], .010, m["pyel"], 4))
    # black boxes standing on the plank, plugs in front
    y0 = H.PLANK_Y + .034
    for s, w, h in ((-.215, .200, .230), (.010, .210, .270), (.225, .180, .205)):
        A(box("blk", (1.945, y0 + h / 2, s), (.250, h, w), m["pdark"], .008), tube("blh", [(1.815, y0 + h * .78, s - w * .3), (1.790, y0 + h * .78, s - w * .3), (1.790, y0 + h * .78, s + w * .3), (1.815, y0 + h * .78, s + w * .3)], .006, m["pmetal"], 5))
        for i in range(3):
            q = s - w * .3 + w * .3 * i
            A(K.lathe("plg", [(.016, 0), (.016, .022), (.011, .030), (.011, .042)], D(1.820, y0 + h * .35, q), F.dir(-1, 0), m["pmetal"], 9, caps=False))
            A(tube("pll", [(1.785, y0 + h * .35, q), (1.750, y0 + h * .32, q), (1.745, y0 + .01, q * .9), (1.80, FLOOR2 + .02, q * .8)], .009, m["black"], 5))


def lift(b):
    """The troop carrier's cabin: radio rack on the firewall, the two fast ropes coiled on the floor."""
    m = b.m
    A = lambda *q: b.add("lift", *q)          # noqa: E731
    A(shell("rck", [(2.150, -.27, .27, FLOOR2 + .005, 1.080), (2.372, -.27, .27, FLOOR2 + .005, 1.080)], m["pit"], .006))
    for j, (y, h) in enumerate(((.835, .125), (.985, .130))):
        for s in (-.13, .13):
            A(box("rad", (2.143, y, s), (.022, h, .235), m["pdark"], .004), box("rdf", (2.130, y + h * .22, s - .03), (.006, h * .26, .10), m["pgrey"], .001))
            for i in range(3):
                A(K.lathe("rdk", [(.010, 0), (.009, .016), (0, .016)], D(2.132, y - h * .22, s - .06 + .055 * i), F.dir(-1, 0), m["black"], 9, caps=False))
    for sd in (1, -1):
        n, turns = 13, 4
        pts = []
        for i in range(n * turns + 1):
            t = 2 * math.pi * i / n
            r = .150 - .006 * (i // n % 2)
            pts.append((1.900 + r * math.cos(t), FLOOR2 + .024 + .036 * i / n, sd * (.395 + r * .95 * math.sin(t))))
        A(tube("rop", pts, .020, m["strap"], 5))
        A(tube("rot", [(1.900 + .15, FLOOR2 + .165, sd * .395), (1.90, FLOOR2 + .20, sd * .42), (1.80, FLOOR2 + .185, sd * .45)], .020, m["strap"], 5))


def crew(b, root):
    pan = b.pans["L"]
    y, z = pan.y, pan.z
    fl = D(0, FLOOR).z
    spec = {"cyclic_at": ((0, y + .33, fl + .01), (0, y + .33, z + .22)), "collective_at": ((-.205, y - .06, z - .06), (-.205, y + .25, z + .10)), "pedals_at": (.080, y + .585, fl + .210), "pedals_in": .070, "pedal_drop": .110}
    b.rig = C.deck("LB", root, b.m, (("LB_Pilot_L", b.pans["L"]), ("LB_Pilot_R", b.pans["R"])), spec, russian=False)

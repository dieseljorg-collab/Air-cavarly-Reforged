"""The Viper's two cockpits, alike as in the real one: a wide panel with two big displays under a deep coaming, a
small standby display and keypad on the pedestal, consoles down both sides with the stick on the right-hand one."""
import math

from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
import own_lib as O
import ah1z_hull as H
import ah1z_paint as T
from ah1z_hull import D, F, box, o, px, py, shell, tube
from sa342_in import fit

WALL = O.Corners(H.HULL.st, .034)
# seat pan (x, y), floor, panel face (x, middle height)
SEATS = {"F": dict(pan=(2.10, 1.500), floor=1.13, face=(1.350, 1.895), x0=1.06, x1=2.50), "R": dict(pan=(3.30, 1.700), floor=1.32, face=(2.585, 2.105), x0=2.53, x1=3.89)}
TILT = math.radians(10)


def build(b, root):
    m = b.m
    b.live, b.pans = [], {k: D(*v["pan"]) for k, v in SEATS.items()}
    for k, v in SEATS.items():
        station(b, k, v)
    wall(b, 2.49, .80, 1.97)
    wall(b, 3.885, .80, 2.74)
    aft_shelf(b)
    st = lambda k, nm: {"name": nm, "tag": k, "pan": b.pans[k], "floor": D(0, SEATS[k]["floor"]).z, "feet": .60, "lever": .335, "side_stick": ((.335, .16, .055), (.325, .20, .235))}          # noqa: E731
    C.cockpit("AH1Z", root, m, (st("R", "AH1Z_Pilot"), st("F", "DoorGunner_L")))


def wall(b, x, y0, y1):
    """A cross wall from side to side of the hull."""
    sec = [(y, s) for y, s in WALL.side(x) if y0 < y < y1]
    ends = [(y0, WALL.half(x, y0) + .004)] + [(y, s + .004) for y, s in sec] + [(y1, WALL.half(x, y1) + .004)]
    poly = [(s, y) for y, s in ends if s > .001] + [(-s, y) for y, s in reversed(ends) if s > .001]
    b.add("pit", K.prism_front("wall", F, poly, x, x + .02, b.m["pit"]))


def wh(x, y):
    return WALL.half(x, y)


def station(b, k, v):
    m = b.m
    fl, (fx, fy) = v["floor"], v["face"]
    o.deck(b, "pit", v["x0"], v["x1"], fl, .5, 2, lambda x: wh(x, fl) + .006, "floor")
    w, h = T.PANEL
    f = P.Face(D(fx, fy), TILT)
    # the panel's outline: shoulders rounded, foot narrowing with the hull
    pts = K.round_poly([(-w / 2 + .012, -h / 2), (w / 2 - .012, -h / 2), (w / 2, -h / 2 + .10), (w / 2, h / 2 - .02), (w / 2 - .085, h / 2), (-w / 2 + .085, h / 2), (-w / 2, h / 2 - .02), (-w / 2, -h / 2 + .10)], .045)
    b.add("panel", o.face_poly(b, "pMain", f, w, h, pts))
    n = len(pts)
    vs = [f.p(u, q, d) for d, g in ((0, 1), (.007, 1.004), (.007, 1.022), (-.095, 1.0)) for u, q in ((a * g, c * g) for a, c in pts)]
    ob = S.mesh_object("pbody", vs, [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(3) for j in range(n)] + [tuple(range(3 * n, 4 * n))], m["pdark"], False)
    S.fix_normals(ob)
    b.add("panel", ob)
    fit(b, "pMain", f, w, h, "panel")
    b.live.append(("pMain", f, w, h))
    for sd in (-1, 1):                         # eyeball air vents
        c = f.p(sd * (w / 2 - .058), .160 - h / 2)
        b.add("panel", K.lathe("vnt", [(.040, 0), (.040, .012), (.032, .014), (.029, .004), (.020, .010), (.018, .016), (0, .018)], c, f.n, m["pdark"], 18, caps=False))
    # two big displays: the gunner's left one shows the sight, the pilot's flight and map pages
    pages = {"F": (3, 1), "R": (0, 1)}[k]
    for sd, pg in zip((-1, 1), pages):
        u, q = sd * .1345, -.031
        b.add("panel", *mfd(f, u, q, .262, .196, m, pg))
        if k == "F" and sd < 0:
            b.screen = (f.p(u, q, .0165), f, .206, .152)
    # coaming: a deep lip over the panel's top and shoulders
    lip = [(-w / 2 - .010, -.045), (-w / 2 - .012, h / 2 - .035), (-w / 2 + .030, h / 2 + .002), (-w / 2 + .10, h / 2 + .018), (0, h / 2 + .024), (w / 2 - .10, h / 2 + .018), (w / 2 - .030, h / 2 + .002), (w / 2 + .012, h / 2 - .035), (w / 2 + .010, -.045)]
    rows = ((-.12, -.004), (.062, 0), (.066, .008), (-.12, .012))
    vs = [f.p(u, q + dv, d if q > 0 else min(d, .012)) for d, dv in rows for u, q in lip]
    n = len(lip)
    hd = S.mesh_object("hood", vs, [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(3) for j in range(n - 1)] + [(3 * n + j, 3 * n + j + 1, j + 1, j) for j in range(n - 1)], m["hood"], True)
    S.fix_normals(hd)
    hd.data.set_sharp_from_angle(angle=.6)
    b.add("pit", hd)
    # standby compass and its card on the coaming
    c = f.p(0, h / 2 + .062, -.02)
    b.add("pit", S.box("cmb", c, (.060, .062, .056), m["pdark"], bevel=.008), K.lathe("cmf", [(.022, 0), (.022, .004), (.019, .005), (0, .005)], c + Vector((0, -.031, 0)), (0, -1, 0), m["black"], 14, caps=False), *[S.box("cmt", c + Vector((q, -.0365, -.002)), (.003, .001, .012 if q == 0 else .007), m["white"]) for q in (-.012, -.006, 0, .006, .012)], S.box("cms", c + Vector((0, 0, -.034)), (.03, .04, .016), m["pdark"]), S.box("cmc", c + Vector((.056, -.012, -.004)), (.040, .003, .050), m["white"], rot=(math.radians(-14), 0, 0)))
    b.add("pit", tube_v([c + Vector((-.045, .02, -.03)), c + Vector((-.075, .03, .01)), c + Vector((-.13, .05, -.035))], .005, m["black"]))
    # small standby display and the keypad pedestal between the knees
    g = P.Face(D(fx + .050, fy - h / 2 - .075), math.radians(16))
    b.add("panel", *mfd(g, 0, 0, .142, .120, m, 0, .012))
    b.add("panel", g.box("sdb", 0, 0, -.001, (.130, .110, .09), m["pdark"], .006))
    pw, ph = T.PED
    x0, y0 = fx + .070, fy - h / 2 - .145
    t = math.radians(52)
    q = P.Face(D(x0 + ph / 2 * math.sin(t), y0 - ph / 2 * math.cos(t)), t)
    b.add("panel", o.quad(b, "pPed", [q.p(u, z, .001) for u, z in ((-pw / 2, -ph / 2), (pw / 2, -ph / 2), (pw / 2, ph / 2), (-pw / 2, ph / 2))]))
    fit(b, "pPed", q, pw, ph, "panel")
    x1, y1 = x0 + ph * math.sin(t), y0 - ph * math.cos(t)
    b.add("pit", K.prism_side("ped", F, [(x0, y0), (x1, y1), (x1 + .004, y1 - .03), (x1 - .05, fl), (x0 - .06, fl), (x0 - .08, y0 + .02), (x0 - .03, y0 + .03)], -pw / 2 - .004, pw / 2 + .004, m["pdark"]))
    b.add("pit", *[tube_v([D(x0 - .02, y0 + .02, s), D(x0 - .05, y0 + .10, s * 1.2), D(fx - .06, fy - .05, s * 1.5)], .010, m["black"]) for s in (-.05, -.025, .025, .05)])
    b.add("pit", *[tube_v([D(fx - .06, fy - .10, sd * .20), D(fx - .02, fl + .02, sd * .22)], .013, m["pmetal"]) for sd in (-1, 1)])
    consoles(b, k, v)
    seat(b, k, v)


def tube_v(pts, r, mat, n=6):
    return S.tube("tb", pts, r, n, mat, True)


def mfd(f, u, v, w, h, m, page, d=.012):
    """A display with its frame of keys on all four sides."""
    if "mfd_screen" not in m:
        m["mfd_screen"] = S.material("PIT_ScreenMFD", (0.01, 0.025, 0.012), 0.3, emission=(0.001, 0.006, 0.002))
    out = [f.box("mbz", u, v, d, (w, h, .030), m["pdark"], .005)]
    sw, sh = w - .056, h - .044
    vs = [f.p(u + a * sw / 2, v + c * sh / 2, d + .0045) for a, c in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    s = S.mesh_object("mscr", vs, [(0, 1, 2, 3)], m["mfd_screen"], False)
    uvl = s.data.uv_layers.new(name="UVMap")
    for li, (a, c) in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uvl.data[li].uv = ((page + a) / P.MFD_PAGES, c)
    out.append(s)
    for sd in (-1, 1):
        n = 6 if w > .2 else 4
        for i in range(n):
            out.append(f.box("mky", u + sd * (w / 2 - .013), v + (i - (n - 1) / 2) * sh / n, d + .005, (.012, .013, .008), m["button"]))
        n = 8 if w > .2 else 4
        for i in range(n):
            out.append(f.box("mkh", u + (i - (n - 1) / 2) * sw / n, v + sd * (h / 2 - .010), d + .005, (.014, .010, .008), m["button"]))
        out.append(S.tube("mrm", [f.p(u + sd * sw / 2, v - sh / 2, d + .002), f.p(u + sd * sw / 2, v + sh / 2, d + .002)], .0035, 4, m["pdark"], True))
        out.append(S.tube("mrm", [f.p(u - sw / 2, v + sd * sh / 2, d + .002), f.p(u + sw / 2, v + sd * sh / 2, d + .002)], .0035, 4, m["pdark"], True))
    return out


def consoles(b, k, v):
    """Painted consoles from the panel back beside the seat, closed down to the floor against the hull."""
    m = b.m
    px0, py0 = v["pan"]
    fx, fl = v["face"][0], v["floor"]
    xa, xb, y = fx + .10, px0 + .16, py0 + .050
    cw, ch = T.CON
    s0 = .255
    for sd in (-1, 1):
        n = 4
        for i in range(n):
            a, c = xa + (xb - xa) * i / n, xa + (xb - xa) * (i + 1) / n
            wa, wc = (min(s0 + ch, wh(q, y)) for q in (a, c))
            # the picture's right end is the front; its lower edge the inboard one to starboard
            ua, uc = cw * (1 - i / n), cw * (1 - (i + 1) / n)
            pts = [D(c, y, sd * s0), D(a, y, sd * s0), D(a, y + .012, sd * wa), D(c, y + .012, sd * wc)]
            uv = [(uc, .0), (ua, .0), (ua, wa - s0), (uc, wc - s0)]
            ob = S.mesh_object("con", pts, [(0, 1, 2, 3)], m["skin"], False)
            if ob.data.polygons[0].normal.z < 0:
                ob.data.flip_normals()
            uvl = ob.data.uv_layers.new(name="UVMap")
            for l in ob.data.loops:
                uvl.data[l.index].uv = b.atlas.uv("pCon", *uv[l.vertex_index])
            b.add("pit", ob)
        b.add("pit", box("cin", ((xa + xb) / 2, (y - .002 + fl) / 2, sd * (s0 + .006)), (xb - xa, y - .002 - fl, .012), m["pdark"]))
        for x in (xa, xb):
            w = wh(x, y)
            b.add("pit", box("cen", (x, (y + fl) / 2, sd * (s0 + w) / 2), (.012, y - fl, w - s0), m["pdark"]))
        for i in range(12):                    # knobs and switches standing on it
            x = xa + .05 + (xb - xa - .24) * i / 12
            if sd > 0 and abs(x - (px0 - .17)) < .07 or sd < 0 and x > px0 - .34:
                continue
            s = s0 + .035 + .045 * (i % 3)
            if s < wh(x, y) - .03:
                b.add("pit", K.lathe("ck", [(.009, 0), (.008, .015), (0, .015)], D(x, y + .002 + .012 * (s - s0) / .2, sd * s), F.dir(0, 1), m["pdark"], 8, smooth=False, caps=False) if i % 2 else S.tube("ct", [D(x, y + .002, sd * s), D(x - .004, y + .022, sd * s)], .003, 4, m["pmetal"], True))
        # the armament or radio panel leaning against the wall at the front end, a ledge along the sill
        b.add("pit", shell_pad(xa + .02, xa + .22, y + .016, y + .150, sd, m))
        b.add("pit", *rail(xa - .05, xb + .10, y + .10 if k == "F" else y + .13, sd, m))


def shell_pad(x0, x1, y0, y1, sd, m):
    """A box of switches leaning on the side wall."""
    vs = []
    for x in (x0, x1):
        for y, t in ((y0, .075), (y1, .045), (y1, -.004), (y0, -.004)):
            vs.append(D(x, y, sd * (wh(x, y) - t)))
    ob = S.mesh_object("pad", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (3, 0, 4, 7)], m["pdark"], False)
    S.fix_normals(ob)
    q = [ob]
    for i in range(4):
        for j in range(3):
            x, y = x0 + (x1 - x0) * (i + .5) / 4, y0 + (y1 - y0) * (j + .5) / 3
            t = .075 - .030 * (j + .5) / 3
            c = D(x, y, sd * (wh(x, y) - t))
            q.append(S.tube("pt", [c, c + Vector((-sd * .020, 0, .006))], .0035, 5, (m["pmetal"], m["white"], m["pmetal"], m["pred"])[(i + 2 * j) % 4], True))
    return S.join("pad", q)


def rail(x0, x1, y, sd, m):
    """A cable run clipped along the wall."""
    n = 7
    pts = [D(x0 + (x1 - x0) * i / (n - 1), y, sd * (wh(x0 + (x1 - x0) * i / (n - 1), y) - .008)) for i in range(n)]
    return [S.tube("cbl", pts, .009, 6, m["black"], True)] + [S.uv_sphere("clp", p, .014, 6, 4, m["pmetal"]) for p in pts[1:-1]]


def seat(b, k, v):
    m = b.m
    pan = b.pans[k]
    m2 = dict(m, seat=m["pdark"], cushion=m["cloth"], panel=m["pdark"], armour=m["armour"])
    b.add("pit", *P.seat("seat", pan, D(0, v["floor"]).z, m2, armour=False, width=.44))
    x, y = v["pan"]
    # armoured shell behind and beside it, its rails up the wall behind
    b.add("pit", box("arb", (x + .345, y + .36, 0), (.022, .82, .50), m["armour"], .008, 12))
    for sd in (-1, 1):
        b.add("pit", box("arw", (x + .13, y + .30, sd * .246), (.30, .36, .012), m["armour"], .005))
        b.add("pit", tube("srl", [(x + .20, v["floor"] + .01, sd * .16), (x + .372, y + .10, sd * .16), (x + .43 if k == "R" else x + .372, y + .10 + (.5 if k == "R" else .30), sd * .16)], .016, m["pmetal"], 7))
    b.add("pit", box("ext", (x - .24, v["floor"] + .055, -.17), (.12, .10, .08), m["pred"], .02)) if k == "R" else None


def aft_shelf(b):
    """Behind the pilot: the shelf under the rear of the canopy with its boxes, a fire bottle, hoses."""
    m = b.m
    y = 2.215
    x0, x1 = 3.76, 3.886
    w = wh(3.8, y)
    b.add("pit", box("shf", ((x0 + x1) / 2, y, 0), (x1 - x0, .014, 2 * w - .01), m["pdark"]))
    for s, bw, h, mt in ((-.30, .16, .11, "pgrey"), (.28, .20, .14, "pdark"), (0, .22, .08, "pdark")):
        b.add("pit", box("bx", (3.835, y + .007 + h / 2, s), (.085, h, bw), m[mt], .008))
    b.add("pit", tube_v([D(3.80, y + .16, .28), D(3.78, y + .24, .20), D(3.82, y + .30, .10), D(3.87, y + .30, 0)], .014, m["black"], 7))

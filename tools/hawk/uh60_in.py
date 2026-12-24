"""The UH-60L's inside, from photos (the 2015 Paris Air Show cockpit, Austrian S-70 cabin): the wide
hooded panel with round dials and vertical tapes, the centre and overhead consoles, armoured seats,
the quilted cabin with its high-backed troop seats, and the crew on their moving controls.

Everything goes on three nodes: `cabin`, `pit` and `panel` (instrument panel, console and overhead,
which the player's full cockpit of tools/pits takes the place of). Drawing frame as in uh60_hull."""
import math
import os
import subprocess

import bpy
from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_mech as M
import heli_pit as P
import mil_lib as K
import uh60_hull as H
from uh60_hull import D, F, POD, box, tube

INSET = 0.04
WALL = K.Loft(POD.st, INSET)
BULK = H.QUILT_X                              # where cockpit turns into cabin
PIT_Y = CAB_Y = H.FLOOR_Y
CAB_X1 = H.QUILT_X + 7 * H.QUILT
SEAT_X, SEAT_Y, SEAT_S = 1.82, .50, .58
PANEL_W, PANEL_H = 1.42, .37
CON_W = .47
GUN_X = 3.04
ROW_AFT, ROW_FWD = 4.10, 5.62                 # troop rows: facing aft behind the gunners, facing forward at the back
ROW_S = (-.84, -.28, .28, .84)
PAN_Y = .635


def quad(b, region, c, u0=0.0, v0=0.0, w=None, h=None, name="pq"):
    """A textured panel: corners lower left, lower right, upper right, upper left as the crew see it."""
    r = b.atlas.regions[region]
    w, h = w or r["w"] / r["ppm"], h or r["h"] / r["ppm"]
    ob = S.mesh_object(name, c, [(0, 1, 2, 3)], b.m["skin"], False)
    uvl = ob.data.uv_layers.new(name="UVMap")
    for li, (u, v) in enumerate(((u0, v0), (u0 + w, v0), (u0 + w, v0 + h), (u0, v0 + h))):
        uvl.data[li].uv = b.atlas.uv(region, u, v)
    return ob


def face_poly(b, region, f, w, h, pts, d=.001, name="pq"):
    """A panel of any outline cut from the region's picture: pts in panel metres from its middle."""
    ob = S.mesh_object(name, [f.p(u, v, d) for u, v in pts], [tuple(range(len(pts)))], b.m["skin"], False)
    uvl = ob.data.uv_layers.new(name="UVMap")
    for li, l in enumerate(ob.data.loops):
        u, v = pts[l.vertex_index]
        uvl.data[li].uv = b.atlas.uv(region, u + w / 2, v + h / 2)
    if ob.data.polygons[0].normal.dot(f.n) < 0:
        ob.data.flip_normals()
    return ob


def bezels(b, node, region, f, w, h, rmin=.015):
    for u, v, r, _ in b.atlas.dials.get(region, []):
        if r >= rmin:
            b.add(node, K.lathe("rim", [(r * 1.20, 0), (r * 1.17, .010), (r * 1.03, .011), (r * 1.0, .002)], f.p(u - w / 2, v - h / 2, .0), f.n, b.m["pdark"], 14, caps=False))


def lining(b):
    """Quilt on the cabin's walls and roof, dark paint in the cockpit."""
    tab = {}

    def row(x, y, s):
        k = round(x, 3)
        if k not in tab:
            tab[k] = WALL.side(x, H.N)
        sd = tab[k]
        best = (9e9, 0.0)
        for i in range(len(sd) - 1):
            (y0, s0), (y1, s1) = sd[i], sd[i + 1]
            dy, ds = y1 - y0, s1 - s0
            t = max(0.0, min(1.0, ((y - y0) * dy + (abs(s) - s0) * ds) / max(dy * dy + ds * ds, 1e-12)))
            e = (y0 + dy * t - y) ** 2 + (s0 + ds * t - abs(s)) ** 2
            if e < best[0]:
                best = (e, i + t)
        return best[1]
    a = b.atlas
    r = a.regions["quilt"]
    w = r["w"] / r["ppm"]
    for node in ("body", "pdoor_L", "pdoor_R", "cdoor_L", "cdoor_R"):
        for ob in b.nodes[node]:
            me = ob.data
            names = [m.name if m else "" for m in me.materials]
            if b.m["cabin"].name not in names or K.SKIN not in names:
                continue
            ic, isk = names.index(b.m["cabin"].name), names.index(K.SKIN)
            me.materials.append(b.m["pit"])
            ip = len(me.materials) - 1
            uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
            for p in me.polygons:
                if p.material_index != ic:
                    continue
                cx, cy, cs = F.inv(p.center)
                if cx < BULK:
                    p.material_index = ip
                elif cx < CAB_X1 - .01:
                    kx = math.floor((cx - BULK) / H.QUILT)
                    kr = math.floor(row(cx, cy, cs) / 3)
                    p.material_index = isk
                    for li in p.loop_indices:
                        x, y, s = F.inv(me.vertices[me.loops[li].vertex_index].co)
                        u = min(max((x - BULK) / H.QUILT - kx, 0), 1)
                        v = min(max(row(x, y, s) / 3 - kr, 0), 1)
                        uvl.data[li].uv = a.uv("quilt", u * w, v * w)


def band(x, w, d, mat, n=14, y0=None):
    """A frame round the inside: w along x, d deep."""
    verts, faces, path = [], [], []
    a, c = K.Loft(POD.st, INSET - .002), K.Loft(POD.st, INSET + d)
    for l, xx in ((a, x - w / 2), (c, x - w / 2), (c, x + w / 2), (a, x + w / 2)):
        sd = [p for p in l.side(xx, 48) if y0 is None or p[0] >= y0]
        h = [sd[round(i * (len(sd) - 1) / n)] for i in range(n + 1)]
        path.append([D(xx, y, s) for y, s in h] + [D(xx, y, -s) for y, s in reversed(h[:-1])])
    m = len(path[0])
    for p in path:
        verts += p
    for k in range(3):
        faces += [(k * m + i, k * m + i + 1, (k + 1) * m + i + 1, (k + 1) * m + i) for i in range(m - 1)]
    ob = S.mesh_object("rib", verts, faces, mat, False)
    c0 = D(x, .9, 0)
    if sum((c0 - p.center).dot(p.normal) for p in ob.data.polygons if abs(F.inv(p.center)[0] - x) < w * .3) < 0:
        ob.data.flip_normals()
    return ob


def deck(b, node, x0, x1, y, step, cols=4):
    n = max(1, round((x1 - x0) / step))
    for i in range(n):
        a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        wa, wc = WALL.half(a, y) + .015, WALL.half(c, y) + .015
        for j in range(cols):
            p, q = -1 + 2 * j / cols, -1 + 2 * (j + 1) / cols
            b.add(node, quad(b, "floor", [D(c, y, p * wc), D(c, y, q * wc), D(a, y, q * wa), D(a, y, p * wa)]))


# --- cockpit ----------------------------------------------------------------------------------------------
def cockpit(b):
    m, a = b.m, b.atlas
    X0 = .92
    deck(b, "pit", X0, BULK, PIT_Y, .56)
    w = WALL.half(X0, PIT_Y)
    b.add("pit", box("lip", (X0, PIT_Y - .03, 0), (.02, .06, 2 * w - .06), m["pit"]))
    fl = D(SEAT_X, PIT_Y, 0).z
    b.pans, b.live = {}, []
    ms = dict(m)
    ms["cushion"] = m["fleece"]
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, ms))
        # the stroking posts behind the bucket, up to the roof frame, and the outboard sliding armour
        for t in (-.17, .17):
            b.add("pit", tube("post", [(2.24, PIT_Y, sd * SEAT_S + t), (2.21, 1.52, sd * SEAT_S + t)], .024, m["pdark"], 8))
        for y in (.62, 1.15):
            b.add("pit", tube("postx", [(2.225, y, sd * SEAT_S - .19), (2.225, y, sd * SEAT_S + .19)], .018, m["pmetal"], 6))
        b.add("pit", box("arm", (1.98, 1.00, sd * (SEAT_S + .285)), (.34, .56, .018), m["armour"], .006, 8))
        b.add("pit", tube("rail", [(1.55, PIT_Y + .02, sd * SEAT_S - .15), (2.10, PIT_Y + .02, sd * SEAT_S - .15)], .018, m["pmetal"], 6), tube("rail", [(1.55, PIT_Y + .02, sd * SEAT_S + .15), (2.10, PIT_Y + .02, sd * SEAT_S + .15)], .018, m["pmetal"], 6))
    main_panel(b)
    console(b)
    overhead(b)
    # compass on the starboard windscreen post, crew mirrors, hanging leads, extinguisher, first aid
    b.add("pit", box("comp", (1.17, 1.20, .30), (.06, .05, .075), m["pdark"], .008), box("compf", (1.203, 1.20, .30), (.004, .030, .055), m["pgrey"]))
    for sd in (1, -1):
        b.add("pit", tube("lamp", [(1.63, 1.74, sd * .30), (1.62, 1.55, sd * .30), (1.58, 1.49, sd * .31)], .018, m["pdark"], 8))
        b.add("pit", tube("lead", [(2.12, 1.66, sd * .38), (2.13, 1.35, sd * .36), (2.10, 1.05, sd * .385), (2.05, .80, sd * .33)], .008, m["pdark"], 5))
        # map case and light box on the door post
        b.add("pit", box("ics", (2.10, 1.10, sd * (WALL.half(2.1, 1.10) - .035)), (.10, .16, .06), m["pdark"], .008))
        # the frame between the windscreen and the door, padded
        b.add("pit", tube("padp", [(H.windscreen_x(sd * 1.0, y) + .055, y, sd * .985) for y in (.98, 1.12, 1.28, 1.42, 1.52)], .020, m["pdark"], 7))
    b.add("pit", tube("ext", [(2.16, .35, .30), (2.16, .68, .30)], .045, m["pred"], 10), tube("extn", [(2.16, .68, .30), (2.16, .76, .30)], .016, m["pmetal"], 6))


def main_panel(b):
    m = b.m
    w, h = PANEL_W, PANEL_H
    f = b.panel_face = P.Face(D(1.03, .765, 0), math.radians(9))
    lo = -h / 2
    # lower edge: deep in the middle, arched up over each pilot's knees
    out = [(-w / 2, lo + .055), (-.50, lo + .055), (-.38, lo + .045), (-.27, lo + .012), (-.24, lo), (.24, lo), (.27, lo + .012), (.38, lo + .045), (.50, lo + .055), (w / 2, lo + .055), (w / 2, h / 2 - .06), (w / 2 - .05, h / 2), (-w / 2 + .05, h / 2), (-w / 2, h / 2 - .06)]
    b.add("panel", face_poly(b, "pMain", f, w, h, out))
    # its body, 10 cm deep, with a rolled lower lip
    n = len(out)
    c = [f.p(u, v, 0) for u, v in out] + [f.p(u * .98, v, -.10) for u, v in out]
    ob = S.mesh_object("pbody", c, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))], m["pdark"], False)
    S.fix_normals(ob)
    b.add("panel", ob)
    b.add("panel", S.tube("lip", [f.p(u, v, .004) for u, v in out[:10]], .012, 6, m["pdark"], True))
    bezels(b, "panel", "pMain", f, w, h)
    b.live.append(("pMain", f, w, h))
    # square cases round the horizon and the compass card, standing proud
    for u, v, s in b.atlas.dials_sq:
        for du, dv, sw, sh in ((-s, 0, .008, 2 * s + .008), (s, 0, .008, 2 * s + .008), (0, s, 2 * s, .008), (0, -s, 2 * s, .008)):
            b.add("panel", f.box("sq", u - w / 2 + du, v - h / 2 + dv, .010, (sw, sh, .012), m["pdark"]))
    # the glare shield: an eyebrow rolling over the panel and down past its ends
    path = [(-.755, -.115), (-.765, .02), (-.745, .13), (-.69, .205), (-.60, .245), (-.42, .272), (-.21, .285), (0, .288)]
    path += [(-u, v) for u, v in reversed(path[:-1])]
    vs, fs = [], []
    for u, v in path:
        k = .020 / math.hypot(u, v + .0)
        dp = .03 + .17 * min(max((v + .115) / .30, 0), 1)
        vs += [f.p(u, v, -.10), f.p(u, v, dp), f.p(u * (1 - k), v * (1 - k), dp), f.p(u * (1 - k), v * (1 - k), -.06)]
    for i in range(len(path) - 1):
        for j in range(4):
            q = (j + 1) % 4
            fs.append((i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j))
    fs += [(0, 1, 2, 3), tuple(4 * (len(path) - 1) + j for j in (3, 2, 1, 0))]
    ob = S.mesh_object("hood", vs, fs, m["hood"], True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    b.add("pit", ob)
    # soffit between hood and panel: closes the space over the dials
    top = [(u, v) for u, v in path if v > .12]
    ob = S.mesh_object("soff", [f.p(u, v - .004, -.004) for u, v in top] + [f.p(max(min(u, w / 2 - .03), -w / 2 + .03), h / 2 + .001, .003) for u, v in top], [(i, i + 1, len(top) + i + 1, len(top) + i) for i in range(len(top) - 1)], m["hood"], False)
    if ob.data.polygons[0].normal.dot(f.n) < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    # flood lamps under the hood with their wiring
    for u in (-.60, -.33, -.06, .10, .36, .62):
        b.add("pit", f.box("fl", u, .243 if abs(u) < .5 else .205, .09, (.055 if abs(u) < .5 else .10, .034, .05), m["pdark"], .005))
    b.add("pit", S.tube("flw", [f.p(u, .232 - .012 * (i % 2), .06) for i, u in enumerate((-.60, -.46, -.33, -.20, -.06, .10, .23, .36, .5, .62))], .004, 4, m["black"], True))
    # shelf from the hood forward to the foot of the windscreen
    rows = []
    for x, y, lim in ((1.03, 1.035, .72), (.98, 1.055, .76), (.92, 1.06, .84), (.86, 1.045, .95), (.80, 1.02, 1.1), (.72, .975, 1.2)):
        s = max(min(WALL.half(x, y) + .02, lim), .02)
        rows.append((x, y, s))
    vs = [D(x, y, k * s) for x, y, s in rows for k in (-1, 1)]
    ob = S.mesh_object("shelf", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(len(rows) - 1)], m["hood"], True)
    if ob.data.polygons[0].normal.z < 0:
        ob.data.flip_normals()
    b.add("pit", ob)
    # panel supports down to the floor, and the wiring looms behind
    for sd in (1, -1):
        b.add("pit", box("pst", (.965, .40, sd * .30), (.05, .42, .03), m["pit"], .005), tube("loom", [(.94, .60, sd * .42), (.88, .45, sd * .36), (.93, .24, sd * .33)], .02, m["black"], 6))
        b.add("pit", tube("pstb", [(.96, .62, sd * .66), (.90, .30, sd * .80)], .014, m["pmetal"], 6))


def console(b):
    """The lower console: a sloping head below the panel, then the long flat run between the seats."""
    m, a = b.m, b.atlas
    r = a.regions["pCon"]
    L = r["h"] / r["ppm"]
    w = CON_W
    p0, p1, p2 = (1.055, .600), (1.33, .475), (1.33 + (L - .302), .445)
    head = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
    q = lambda p, s, d=0.0: D(p[0], p[1] + d, s)          # noqa: E731
    h = w / 2
    b.add("panel", quad(b, "pCon", [q(p1, -h), q(p1, h), q(p0, h), q(p0, -h)], v0=L - head, h=head), quad(b, "pCon", [q(p2, -h), q(p2, h), q(p1, h), q(p1, -h)], v0=0, h=L - head))
    e = h + .008
    side = [(p0[0], p0[1] - .003), (p1[0], p1[1] - .003), (p2[0], p2[1] - .003), (p2[0], PIT_Y), (1.08, PIT_Y), (1.02, .45)]
    b.add("panel", K.prism_side("conb", F, side, -e, e, m["pit"]))
    for sd in (1, -1):
        b.add("panel", tube("coner", [(x, y + .002, sd * h) for x, y in (p0, p1, p2)], .006, m["pdark"], 5))
        for k in range(14):                                # quarter-turn fasteners along both edges
            t = (k + .5) / 14
            x, y = (p0[0] + (p1[0] - p0[0]) * t * 3, p0[1] + (p1[1] - p0[1]) * t * 3) if t < 1 / 3 else (p1[0] + (p2[0] - p1[0]) * (t - 1 / 3) * 1.5, p1[1] + (p2[1] - p1[1]) * (t - 1 / 3) * 1.5)
            b.add("panel", box("fst", (x, y + .004, sd * (h - .010)), (.010, .006, .010), m["pmetal"]))
    # things that stand up from it: knobs on the radios, guarded switches, the parking brake T, toggles
    def at(u, v, d=0.0):                                   # u, v as in the picture, from its lower left
        if v > L - head:
            t = (L - v) / head
            return (p0[0] + (p1[0] - p0[0]) * t - d * .41, p0[1] + (p1[1] - p0[1]) * t + d * .91, u - h)
        t = (L - head - v) / (L - head)
        return (p1[0] + (p2[0] - p1[0]) * t, p1[1] + (p2[1] - p1[1]) * t + d, u - h)
    b.con_at = at
    for u, v, r_, hh in a.knobs["pCon"]:
        n = Vector(D(*at(u, v, 1.0))) - Vector(D(*at(u, v)))
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], D(*at(u, v)), n, m["pdark"], 9, smooth=False, caps=False))
    for u, v in a.guards["pCon"]:
        c = at(u, v, .012)
        b.add("panel", box("grd", c, (.034, .020, .016), m["pred"], .003, -8))
    for u, v in a.toggles["pCon"]:
        b.add("panel", tube("tg", [at(u, v), at(u, v + .004, .020)], .0032, m["pmetal"], 4))
    b.add("panel", tube("pbk", [at(.205, .37), at(.205, .37, .075)], .009, m["pmetal"], 7), tube("pbt", [at(.165, .37, .080), at(.245, .37, .080)], .012, m["pdark"], 8))
    # fuel boost and stick-trim quadrant box at the front left, as in the photo
    b.add("panel", box("fbx", at(.075, .40, .035), (.09, .07, .12), m["olive"], .006))


def overhead(b):
    m, a = b.m, b.atlas
    r = a.regions["pOver"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    x0, y0, x1, y1 = 1.47, 1.600, 1.47 + h * .985, 1.66          # front edge low, rising aft
    pt = lambda u, v, d=0.0: (x0 + (x1 - x0) * v / h, y0 + (y1 - y0) * v / h - d, u - w / 2)      # noqa: E731
    # read looking up from the seats: the picture's top is the front edge
    q = quad(b, "pOver", [D(*pt(0, h)), D(*pt(w, h)), D(*pt(w, 0)), D(*pt(0, 0))])
    if q.data.polygons[0].normal.z > 0:
        q.data.flip_normals()
    b.add("panel", q)
    vs = [D(*pt(u, v, -.003)) for u, v in ((0, 0), (w, 0), (w, h), (0, h))] + [D(x, y, s) for x, y, s in ((x0 + .06, 1.70, -w / 2), (x0 + .06, 1.70, w / 2), (x1, 1.775, w / 2), (x1, 1.775, -w / 2))]
    bx = S.mesh_object("ovb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pit"], False)
    S.fix_normals(bx)
    b.add("panel", bx)
    o = lambda u, v, d=0.0: pt(u, h - v, d)                       # noqa: E731  picture coordinates
    for u, v in a.toggles["pOver"]:
        b.add("panel", tube("tg", [o(u, v), o(u, v - .006, .020)], .0032, m["pmetal"], 4))
    for u, v, r_, hh in a.knobs["pOver"]:
        b.add("panel", K.lathe("kn", [(r_, 0), (r_ * .92, hh), (0, hh)], D(*o(u, v)), F.dir(.08, -1), m["pdark"], 9, smooth=False, caps=False))
    # the engine quadrant at the front: power control levers, fuel selectors, the two fire T-handles
    b.add("panel", K.prism_side("quad", F, [(1.40, 1.655), (1.445, 1.585), (1.53, 1.575), (1.56, 1.615), (1.50, 1.68)], -.13, .13, m["pdark"]))
    for sd in (1, -1):
        b.add("panel", tube("pcl", [(1.475, 1.585, sd * .045), (1.445, 1.515, sd * .045), (1.44, 1.485, sd * .06)], .008, m["pmetal"], 6), K.lathe("pclk", [(0, -.022), (.017, -.02), (.019, .015), (0, .02)], D(1.44, 1.478, sd * .062), F.dir(0, 0, 1), m["pdark"], 10))
        b.add("panel", tube("fsl", [(1.51, 1.58, sd * .095), (1.505, 1.535, sd * .10)], .006, m["pmetal"], 5), S.uv_sphere("fslk", D(1.505, 1.53, sd * .10), .013, 8, 6, m["yellow"]))
        b.add("panel", tube("fire", [(1.40, 1.615, sd * .20), (1.44, 1.585, sd * .20)], .008, m["pmetal"], 6), tube("firet", [(1.445, 1.58, sd * .165), (1.445, 1.58, sd * .235)], .011, m["pred"], 8))
        b.add("panel", box("fireb", (1.42, 1.635, sd * .20), (.09, .05, .09), m["pit"], .006))


# --- cabin -------------------------------------------------------------------------------------------------
def troop_seat(b, x, s, facing):
    """One crashworthy seat: cloth pan and tall back on a tube frame hung from the roof, belts and
    buckle. facing +1: towards the nose."""
    m = b.m
    e = facing                                             # +1: the back is aft of the pan
    y = PAN_Y
    out = [box("tpan", (x + e * .08, y - .022, s), (.58, .035, .44), m["cloth"], .012)]
    # back leaning away, narrower towards the head
    f = lambda k: (x + e * (.385 + .055 * k), y + .02 + .78 * k)      # noqa: E731  room for a pack
    vs = []
    for k, hw in ((0, .215), (.55, .205), (.80, .13), (1.0, .125)):
        bx, by = f(k)
        vs += [D(bx, by, s - hw), D(bx, by, s + hw)]
    bk = S.mesh_object("tback", vs, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(3)], m["cloth"], False)
    S.solidify(bk, .022)
    S.apply_mods(bk)
    S.fix_normals(bk)
    out.append(bk)
    for sd in (1, -1):
        a, c = f(-.02), f(.62)
        roof = WALL.sec(x)[2] - .02
        out.append(tube("tfr", [(a[0] + e * .018, a[1], s + sd * .20), (c[0] + e * .018, c[1], s + sd * .19), (c[0] + e * .05, min(roof, 1.73), s + sd * .14)], .012, m["pmetal"], 6))
        out.append(tube("tleg", [(x + e * .36, y - .04, s + sd * .19), (x + e * .33, CAB_Y, s + sd * .19)], .012, m["pmetal"], 6))
        out.append(tube("tbr", [(x - e * .16, y - .045, s + sd * .19), (x + e * .30, CAB_Y + .02, s + sd * .19)], .010, m["pmetal"], 6))
        out.append(tube("trl", [(x - e * .20, y - .04, s + sd * .205), (x + e * .37, y - .04, s + sd * .205)], .012, m["pmetal"], 6))
        t, g = f(.72), f(.16)
        out.append(box("tblt", ((t[0] + g[0]) / 2 - e * .016, (t[1] + g[1]) / 2, s + sd * .06), (.006, .46, .042), m["strap"], 0, e * 4.0))
    out.append(box("tlap", (x + e * .04, y + .002, s), (.045, .008, .42), m["strap"]), )
    out.append(box("tbkl", (x + e * .03, y + .010, s), (.05, .018, .05), m["pmetal"], .004))
    b.add("cabin", *out)


def cabin(b):
    m = b.m
    deck(b, "cabin", BULK, CAB_X1, CAB_Y, .60)
    for x, d in ((BULK + .02, .05), (3.52, .045), (5.60, .035), (6.36, .045)):
        b.add("cabin", band(x, .06, d, m["cabin"], 14, CAB_Y))
    for s in ROW_S:
        troop_seat(b, ROW_AFT, s, -1)
        troop_seat(b, ROW_FWD, s, 1)
    roof = lambda x: WALL.sec(x)[2]                        # noqa: E731
    for sd in (1, -1):
        # heater duct and cable runs along the roof, headset leads, grab handles, door sill and track
        b.add("cabin", tube("duct", [(2.35, roof(2.35) - .07, sd * .40), (4.4, roof(4.4) - .06, sd * .40), (6.38, roof(6.3) - .06, sd * .40)], .048, m["pgrey"], 8))
        b.add("cabin", tube("cab", [(2.35, roof(2.35) - .02, sd * .17), (6.38, roof(6.3) - .018, sd * .17)], .014, m["pdark"], 6))
        b.add("cabin", box("sill", (4.605, CAB_Y + .004, sd * (WALL.half(4.6, CAB_Y) - .055)), (1.70, .010, .12), m["pmetal"], .002))
        for x in (3.62, 5.52):
            y0, y1 = .85, 1.25
            b.add("cabin", tube("grab", [(x, y0, sd * (WALL.half(x, y0) - .01)), (x, y0 + .02, sd * (WALL.half(x, y0) - .06)), (x, y1, sd * (WALL.half(x, y1) - .06)), (x, y1 + .02, sd * (WALL.half(x, y1) - .01))], .011, m["yellow"], 6))
        for x in (3.05, 5.1):
            b.add("cabin", K.lathe("dome", [(.065, .0), (.06, .018), (.04, .032), (0, .036)], D(x, roof(x) - .001, sd * .60), F.dir(0, -1), m["lamp"], 12))
        # first aid kits on the aft wall, cargo net stowed under them, avionics racks behind the pilots
        b.add("cabin", box("aid", (6.335, 1.18, sd * .52), (.13, .24, .30), m["olive"], .015), box("aidw", (6.268, 1.18, sd * .52), (.004, .10, .10), m["white"]), box("aidx", (6.265, 1.18, sd * .52), (.004, .075, .022), m["pred"]), box("aidy", (6.265, 1.18, sd * .52), (.004, .022, .075), m["pred"]))
        b.add("cabin", box("rack", (2.40, CAB_Y + .22, sd * .54), (.24, .44, .52), m["pdark"], .010))
        for j in range(3):
            b.add("cabin", box("rackb", (2.525, CAB_Y + .08 + j * .14, sd * .54), (.012, .12, .47), m["pgrey"] if j % 2 else m["pit"], .004), tube("rackh", [(2.53, CAB_Y + .08 + j * .14, sd * .70), (2.555, CAB_Y + .08 + j * .14, sd * .68), (2.555, CAB_Y + .08 + j * .14, sd * .62), (2.53, CAB_Y + .08 + j * .14, sd * .60)], .005, m["pmetal"], 5))
        # the gunner's own seat: a sling facing out of the window
        c = (GUN_X, PAN_Y - .02, sd * .42)
        b.add("cabin", box("gpan", c, (.42, .035, .36), m["cloth"], .012), box("gback", (GUN_X, PAN_Y + .28, sd * .225), (.40, .54, .025), m["cloth"], .010))
        for t in (-.19, .19):
            b.add("cabin", tube("gfr", [(GUN_X + t, CAB_Y, sd * .56), (GUN_X + t, PAN_Y - .045, sd * .58), (GUN_X + t, PAN_Y - .045, sd * .22), (GUN_X + t, PAN_Y + .62, sd * .205)], .012, m["pmetal"], 6), tube("gfr2", [(GUN_X + t, CAB_Y, sd * .24), (GUN_X + t, PAN_Y - .04, sd * .24)], .012, m["pmetal"], 6))
        b.add("cabin", tube("gx", [(GUN_X - .19, PAN_Y + .60, sd * .205), (GUN_X + .19, PAN_Y + .60, sd * .205)], .012, m["pmetal"], 6))
    # aft wall: equipment shelf and its curtain rail
    b.add("cabin", box("shelf", (6.325, .62, 0), (.16, .05, 1.5), m["pmetal"], .006), box("bag", (6.31, .73, -.22), (.12, .17, .62), m["olive"], .03), box("bag2", (6.31, .72, .42), (.12, .15, .40), m["cloth"], .03))
    b.add("cabin", tube("ext", [(3.64, .36, -1.10), (3.64, .70, -1.10)], .05, m["pred"], 10))
    for x in (3.2, 4.4, 4.9, 5.3):                       # tie-down rings in the floor
        for s in (-.72, 0, .72):
            b.add("cabin", K.lathe("tie", [(.045, 0), (.04, .007), (.02, .007), (.015, .002)], D(x, CAB_Y, s), F.dir(0, 1), m["pmetal"], 10, caps=False))


# --- people and guns -----------------------------------------------------------------------------------------
OLD = "/tmp/hawk_old/blackhawk.glb"
MOUNT = {"L": Vector((-1.30, 1.55, 1.50)), "R": Vector((1.30, 1.55, 1.50))}
OLD_FLOOR = .63
GUN_NODES = ("DoorGun_Mount_", "DoorGunner_Rig_", "DoorGun_AmmoCan_")


def load_guns():
    """The game's own M134 stations and gunners (built for its first Black Hawk, git 5bfd1e3)."""
    if not os.path.exists(OLD):
        os.makedirs(os.path.dirname(OLD), exist_ok=True)
        with open(OLD, "wb") as f:
            f.write(subprocess.check_output(["git", "-C", os.path.dirname(os.path.abspath(__file__)), "show", "5bfd1e3:models/blackhawk.glb"]))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=OLD)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    top = {}
    for o in new:
        if o.name.startswith(GUN_NODES) and (o.parent is None or not o.parent.name.startswith(GUN_NODES)):
            S.parent_keep(o, None)
            top[o.name] = o

    def under(o):
        while o is not None:
            if o.name in top:
                return True
            o = o.parent
        return False
    for o in [o for o in new if not under(o)]:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in bpy.data.objects:
        if o.animation_data:
            o.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    return top


def place_guns(b, top, root):
    b.mounts = {}
    for sd, nm in ((-1, "L"), (1, "R")):
        c = D(GUN_X, CAB_Y, 0)
        at = Vector((sd * (POD.half(GUN_X, .70) + .10), c.y, c.z + MOUNT[nm].z - OLD_FLOOR))
        b.mounts[nm] = at
        for n in GUN_NODES:
            o = top.get(n + nm)
            if o is not None:
                o.location = o.location + (at - MOUNT[nm])
                S.parent_keep(o, root)


def crew(b, root):
    pan = b.pans["L"]
    fl = D(SEAT_X - .38, PIT_Y, 0).z
    fp = D(SEAT_X - .72, PIT_Y, 0).z
    y, z = pan.y, pan.z
    spec = {"cyclic_at": ((0, y + .40, fl + .01), (0, y + .40, z + .23)),
            "collective_at": ((-.305, y - .12, z + .0), (-.305, y + .22, z + .12)),
            "pedals_at": (.13, y + .70, fp + .16)}
    b.rig = C.deck("UH60", root, b.m, (("UH60_Pilot_L", b.pans["L"]), ("UH60_Pilot_R", b.pans["R"])), spec, russian=False)


def fries(b, root):
    """Fast-rope bars over both cabin doors."""
    b.ropes = {}
    c = D(4.605, 1.715, 0)
    for sd, nm in ((-1, "L"), (1, "R")):
        s = POD.half(4.605, 1.66)
        bar, anchor = M.fries_bar("UH60_Fries_" + nm, sd * s, c.y - .30, c.y + .30, c.z + .04, .72, {"steel": b.m["olive"], "dark": b.m["frame"]}, mount_z=c.z - .03)
        b.add("body", bar)
        b.ropes[nm] = anchor

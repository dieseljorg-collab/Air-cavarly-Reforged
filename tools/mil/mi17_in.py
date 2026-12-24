"""The Mi-17's inside, from the sheet's cockpit section (details I-XII) and cabin stations: the
turquoise three-man cockpit, the quilted cabin with its folding benches, door guns and crew.

Everything static goes on two nodes, `pit` and `cabin`; the moving controls and the crew come from
heli_ctl. Drawing frame as in mi17_hull."""
import math

import bpy
from mathutils import Vector

import heli_ctl as C
import heli_lib as S
import heli_pit as P
import mil_lib as K
import mil_sights
import mi17_hull as H
from mi17_hull import D, F, POD, box, tube

INSET = 0.045
WALL = K.Loft(POD.st, INSET)                  # the inside of the skin
BULK = 2.19                                   # bulkhead between cockpit and cabin
PIT_Y, CAB_Y = -0.955, H.FLOOR_Y
PIT_X0 = 0.52                                 # the cockpit floor ends here; ahead is glass
CAB_X1 = 7.63
SEAT_X, SEAT_Y, SEAT_S = 1.60, -0.64, 0.56    # pilots' pans
BENCH = [3.95 + .58 * i for i in range(6)]    # troop places a side
BENCH_Y, BENCH_S = -0.59, 0.985
GUN_X = (H.DOOR_X[0] + H.DOOR_X[1]) / 2


def quad(b, region, c, u0=0.0, v0=0.0, w=None, h=None, name="pq"):
    """A textured panel: corners lower left, lower right, upper right, upper left as the crew see
    it, carrying the picture of an atlas region."""
    r = b.atlas.regions[region]
    w, h = w or r["w"] / r["ppm"], h or r["h"] / r["ppm"]
    ob = S.mesh_object(name, c, [(0, 1, 2, 3)], b.m["skin"], False)
    uvl = ob.data.uv_layers.new(name="UVMap")
    for li, (u, v) in enumerate(((u0, v0), (u0 + w, v0), (u0 + w, v0 + h), (u0, v0 + h))):
        uvl.data[li].uv = b.atlas.uv(region, u, v)
    return ob


def face_quad(b, region, f, w, h, d=.001, **k):
    return quad(b, region, [f.p(-w / 2, -h / 2, d), f.p(w / 2, -h / 2, d), f.p(w / 2, h / 2, d), f.p(-w / 2, h / 2, d)], **k)


def bezels(b, node, region, f, w, h, rmin=.017):
    """Raised rims round the painted dials."""
    out = []
    for u, v, r, _ in b.atlas.dials.get(region, []):
        if r < rmin:
            continue
        out.append(K.lathe("rim", [(r * 1.20, 0), (r * 1.17, .012), (r * 1.03, .013), (r * 1.0, .002)], f.p(u - w / 2, v - h / 2, .0), f.n, b.m["pdark"], 14, caps=False))
    b.add(node, *out)


def lining(b):
    """Quilt on the cabin walls, pit colour ahead of the bulkhead. After loft_normals()."""
    tab = {}

    def ring(x):
        k = round(x, 4)
        if k not in tab:
            sd = WALL.side(x, H.N)
            tab[k] = sd
        return tab[k]

    def row(x, y, s):
        """Which ring point (fractional) of the section this is."""
        sd = ring(x)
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
    for node in ("body", "door_L", "door_R"):
        for ob in b.nodes[node]:
            me = ob.data
            names = [m.name if m else "" for m in me.materials]
            if b.m["cabin"].name not in names or b.m["skin"].name not in names:
                continue
            ic, isk = names.index(b.m["cabin"].name), names.index(b.m["skin"].name)
            me.materials.append(b.m["pit"])
            ip = len(me.materials) - 1
            uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
            for p in me.polygons:
                if p.material_index != ic:
                    continue
                cx, cy, cs = F.inv(p.center)
                if cx < BULK:
                    p.material_index = ip
                elif H.QUILT_X < cx < H.QUILT_X + 4.8:
                    kx = math.floor((cx - H.QUILT_X) / .6)
                    kr = math.floor(row(cx, cy, cs) / 3)
                    p.material_index = isk
                    for li in p.loop_indices:
                        x, y, s = F.inv(me.vertices[me.loops[li].vertex_index].co)
                        u = min(max((x - H.QUILT_X) / .6 - kx, 0), 1)
                        v = min(max(row(x, y, s) / 3 - kr, 0), 1)
                        uvl.data[li].uv = a.uv("quilt", u * w, v * w)


def band(x, w, d, mat, n=12, y0=None):
    """A frame rib round the inside: w along x, d deep."""
    verts, faces = [], []
    a, c = K.Loft(POD.st, INSET - .002), K.Loft(POD.st, INSET + d)

    def half(l, xx):
        sd = l.side(xx, 44)
        lo = y0 if y0 is not None else -9
        sd = [p for p in sd if p[0] >= lo]
        return [sd[round(i * (len(sd) - 1) / n)] for i in range(n + 1)]
    path = []
    for l, xx in ((a, x - w / 2), (c, x - w / 2), (c, x + w / 2), (a, x + w / 2)):
        h = half(l, xx)
        path.append([D(xx, y, s) for y, s in h] + [D(xx, y, -s) for y, s in reversed(h[:-1])])
    m = len(path[0])
    for p in path:
        verts += p
    for k in range(3):
        for i in range(m - 1):
            faces.append((k * m + i, k * m + i + 1, (k + 1) * m + i + 1, (k + 1) * m + i))
    ob = S.mesh_object("rib", verts, faces, mat, False)
    # face the cabin
    c0 = D(x, -.1, 0)
    me = ob.data
    if sum((c0 - p.center).dot(p.normal) for p in me.polygons if abs(F.inv(p.center)[0] - x) < w * .3) < 0:
        me.flip_normals()
    return ob


def deck(b, node, x0, x1, y, step, mat_edge, cols=4, thick=.05):
    """Ribbed floor plates following the hull's sides."""
    n = max(1, round((x1 - x0) / step))
    for i in range(n):
        a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        wa, wc = WALL.half(a, y) + .01, WALL.half(c, y) + .01
        for j in range(cols):
            p, q = -1 + 2 * j / cols, -1 + 2 * (j + 1) / cols
            b.add(node, quad(b, "floor", [D(c, y, p * wc), D(c, y, q * wc), D(a, y, q * wa), D(a, y, p * wa)]))
    w = WALL.half(x0, y)
    b.add(node, S.mesh_object("lip", [D(x0, y, -w), D(x0, y, w), D(x0, y - thick, WALL.half(x0, y - thick)), D(x0, y - thick, -WALL.half(x0, y - thick))], [(0, 1, 2, 3)], mat_edge, False))


def bulkhead(b):
    m = b.m
    g = .34
    sec = [p for p in K.Loft(POD.st, INSET - .006).side(BULK, 40)]
    side = [(s, y) for y, s in sec if s > g and y > CAB_Y - .06]
    top = [(s, y) for y, s in sec if s <= g and y > 0]
    for sd in (1, -1):
        poly = [(sd * g, side[0][1])] + [(sd * s, y) for s, y in side] + [(sd * g, side[-1][1] + .01)]
        b.add("pit", K.prism_front("bulk", F, poly, BULK - .02, BULK, m["pit"]))
        b.add("cabin", K.prism_front("bulk", F, poly, BULK + .0005, BULK + .02, m["cabin"]))
        b.add("cabin", box("jamb", (BULK, -.25, sd * g), (.06, 1.56, .03), m["frame"], .006))
    lint = [(-g, .52), (g, .52), (g, side[-1][1])] + [(s, y) for s, y in top] + [(-s, y) for s, y in reversed(top)] + [(-g, side[-1][1])]
    b.add("pit", K.prism_front("bulk", F, lint, BULK - .02, BULK, m["pit"]))
    b.add("cabin", K.prism_front("bulk", F, lint, BULK + .0005, BULK + .02, m["cabin"]))
    b.add("cabin", box("jamb", (BULK, .52, 0), (.06, .03, 2 * g), m["frame"], .006))


def cockpit(b):
    m, a = b.m, b.atlas
    deck(b, "pit", PIT_X0, BULK - .01, PIT_Y, .56, m["pit"])
    bulkhead(b)
    fl = D(SEAT_X, PIT_Y, 0).z
    b.pans = {}
    for sd, nm in ((-1, "L"), (1, "R")):
        pan = D(SEAT_X, SEAT_Y, sd * SEAT_S)
        b.pans[nm] = pan
        b.add("pit", *P.seat("seat", pan, fl, m))
    # X and XII: the pilots' panels under the coaming
    # the Mi-8's own pilot has a full cockpit instead of these (tools/pits): they are a node of their own there
    node = "panel" if H.MT else "pit"
    b.live = []
    for sd, rg in ((-1, "pX"), (1, "pXII")):
        r = a.regions[rg]
        w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
        f = P.Face(D(.79, -.285, sd * .625), math.radians(9), 0.0)
        b.add(node, face_quad(b, rg, f, w, h))
        b.add(node, f.box("pbox", 0, 0, 0, (w + .012, h + .012, .10), m["pit"], .008))
        bezels(b, node, rg, f, w, h)
        b.live.append((rg, f, w, h))
        # coaming over it, and its stays down to the floor
        b.add(node, box("hood", (.765, -.068, sd * .625), (.17, .014, w + .03), m["pdark"], .005, 4))
        for t in (-.2, .2):
            b.add("pit", tube("stay", [(.72, -.48, sd * .625 + t), (.70, PIT_Y, sd * .625 + t)], .014, m["pmetal"], 6))
    # between them the engine display, on a console down to the floor
    f = P.Face(D(.735, -.30, 0), math.radians(12))
    if H.MT:
        f = None                                # the Mi-8 has nothing between the panels: open to the chin glass
    else:
        centre_display(b, f)
    # XI: the pedestal between them
    r = a.regions["pXI"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    f = P.Face(D(.93, -.70, 0), math.radians(38))
    if H.MT:                                    # wider, and longer
        f = P.Face(D(.97, -.695, 0), math.radians(52))
        k = .40 / w
        b.add(node, face_quad(b, "pXI", f, w * k, h * k), f.box("ped", 0, 0, 0, (.41, h * k + .01, .06), m["pit"], .006))
    else:
        b.add("pit", face_quad(b, "pXI", f, w, h), f.box("ped", 0, 0, 0, (w + .01, h + .01, .06), m["pit"], .006))
        bezels(b, "pit", "pXI", f, w, h)
    b.live.append(("pXI", f, w, h))
    b.add(node, box("pedb", (.94, -.875, 0), (.24, .18, .37), m["pit"], .01) if H.MT else box("pedb", (.90, -.875, 0), (.20, .18, .20), m["pit"], .01))
    # V, VI, VII overhead: a flat middle and two drooping wings
    r = a.regions["pOver"]
    h = r["h"] / r["ppm"]
    w3 = r["w"] / r["ppm"] / 3
    droop = math.radians(17)
    y1, y0 = .625, .515                                   # rear (upper) and front edge heights... faces look down and aft
    xr, xf = 1.40, 1.13
    k = h / math.hypot(xr - xf, y1 - y0)
    for i, sd in enumerate((-1, 0, 1)):
        def pt(u, up):
            # u across from the middle, up 0 (front, low edge) .. 1 (rear, high edge)
            x, y = xf + (xr - xf) * up, y0 + (y1 - y0) * up
            o = max(abs(u) - w3 / 2, 0)
            sg = 1 if u > 0 else -1
            return x, y - o * math.sin(droop) * 1.5, sg * (min(abs(u), w3 / 2) + o * math.cos(droop))
        u0, u1 = (i - 1.5) * w3 * .94, (i - .5) * w3 * .94
        c = [pt(u0, 0), pt(u1, 0), pt(u1, 1), pt(u0, 1)]
        # seen from below: up the picture is aft
        q = quad(b, "pOver", [D(*p) for p in c], u0=i * w3, w=w3)
        aim = b.pans["L"].lerp(b.pans["R"], .5) + Vector((0, .1, .8))
        if (aim - q.data.polygons[0].center).dot(q.data.polygons[0].normal) < 0:
            q.data.flip_normals()
        b.add(node, q)
        top = [(x - .02, y + .055, s) for x, y, s in c]
        vs = [D(*p) for p in [(x, y + .002, s) for x, y, s in c] + top]
        bx = S.mesh_object("ovb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pit"], False)
        S.fix_normals(bx)
        b.add(node, bx)
    # II: breaker boards behind them on the roof
    r = a.regions["pBrk"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    c = [(1.47, .655, -w / 2), (1.47, .655, w / 2), (1.74, .735, w / 2), (1.74, .735, -w / 2)]
    q = quad(b, "pBrk", [D(*p) for p in c])
    if q.data.polygons[0].normal.z > 0:
        q.data.flip_normals()
    b.add(node, q)
    vs = [D(x, y + .002, s) for x, y, s in c] + [D(x, y + .05, s) for x, y, s in c]
    bx = S.mesh_object("brb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pit"], False)
    S.fix_normals(bx)
    b.add(node, bx)
    # III and IX: side consoles under the sliding windows
    r = a.regions["pSide"]
    w = r["w"] / r["ppm"]
    x0, x1 = 1.02, 1.02 + w
    for sd in (-1, 1):
        ob = lambda x: min(1.125, WALL.half(x, -.40) - .01)      # noqa: E731
        lo = [(x0, -.60, sd * .955), (x1, -.60, sd * .955)]
        hi = [(x0, -.415, sd * ob(x0)), (x1, -.415, sd * ob(x1))]
        if H.MT:                                # the Mi-8's hang under the roof, over the windows
            lo = [(1.34, .410, sd * .838), (1.95, .440, sd * 1.000)]
            hi = [(1.39, .540, sd * .655), (1.95, .605, sd * .820)]
        c = [lo[1], lo[0], hi[0], hi[1]] if sd < 0 else [lo[0], lo[1], hi[1], hi[0]]
        # port console is read facing port: aft is on the reader's left
        q = quad(b, "pSide", [D(*p) for p in c])
        if (D(SEAT_X, .1, 0) - q.data.polygons[0].center).dot(q.data.polygons[0].normal) < 0:
            q.data.flip_normals()
        b.add(node, q)
        if H.MT:
            vs = [D(x, y + .002, s) for x, y, s in c] + [D(x, y + .04, s * 1.01) for x, y, s in c]
            bx = S.mesh_object("csb", vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], m["pit"], False)
            S.fix_normals(bx)
            b.add(node, bx)
            continue
        dn = [(x, -.80, s) for x, y, s in lo] + [(x, -.80, min(abs(s) + .10, WALL.half(x, -.8) - .01) * sd) for x, y, s in lo]
        vs = [D(*p) for p in lo + hi + dn]
        bx = S.mesh_object("csb", vs, [(0, 1, 5, 4), (4, 5, 7, 6), (0, 4, 6, 2), (1, 3, 7, 5)], m["pit"], False)
        S.fix_normals(bx)
        ce = D((x0 + x1) / 2, -.6, sd * 1.05)
        for p in bx.data.polygons:
            if (p.center - ce).dot(p.normal) < 0:
                p.flip()
        b.add(node, bx)
    # odds and ends: compass on the centre post, two fans, map lights, first aid and extinguisher
    b.add(node, S.uv_sphere("comp", D(.60, .30, 0), .038, 12, 8, m["pdark"]), tube("compa", [(.60, .33, 0), (.60, .41, 0)], .012, m["pdark"], 6))
    for sd in (-1, 1):
        c = Vector((1.02, .22, sd * .80)) if H.MT else Vector((1.02, .30, sd * .70))          # clear of the Mi-8's sight
        b.add("pit", tube("fan0", [(1.10, .40, sd * .815) if H.MT else (1.10, .44, sd * .74), tuple(c)], .010, m["pdark"], 6))
        ax = F.dir(1, -.25, -sd * .15).normalized()
        b.add("pit", K.lathe("fanh", [(.0, -.03), (.022, -.03), (.022, .02), (0, .03)], D(*c), ax, m["pdark"], 10))
        u = ax.orthogonal().normalized()
        w_ = ax.cross(u)
        for kk in range(4):
            t = math.pi / 2 * kk
            d1, d2 = u * math.cos(t) + w_ * math.sin(t), -u * math.sin(t) + w_ * math.cos(t)
            o = D(*c)
            bl = S.mesh_object("fanb", [o + d1 * .02, o + d1 * .075 - d2 * .03 + ax * .008, o + d1 * .085 + d2 * .015 - ax * .008, o + d1 * .03 + d2 * .015], [(0, 1, 2, 3)], m["rubber"], False)
            S.solidify(bl, .004)
            S.apply_mods(bl)
            b.add("pit", bl)
        b.add(node, tube("lamp", [(1.52, .50, sd * .80), (1.47, .43, sd * .77)], .02, m["pdark"], 8))
        # electrical racks behind the pilots
        b.add("pit", box("rack", (2.05, -.42, sd * .80), (.20, .95, .50), m["pit"], .012))
        for j in range(4):
            b.add("pit", box("rackb", (1.945, -.79 + j * .23, sd * .80), (.02, .19, .44), m["pdark"] if j % 2 else m["pgrey"], .006))
    if H.MT:                                    # the armed one has the pilot's gunsight
        mil_sights.pkv(b, F, F.inv(P.eye_of(b.pans["L"])), "pit", (1.115, .500, -SEAT_S))
    b.add("pit", tube("ext", [(2.08, .12, -.46), (2.08, .42, -.46)], .05, m["pred"], 10))
    b.add("pit", box("aid", (2.10, .27, .50), (.10, .22, .22), m["pgrey"], .01), box("aidx", (2.047, .27, .50), (.004, .12, .035), m["pred"]), box("aidy", (2.047, .27, .50), (.004, .035, .12), m["pred"]))


def centre_display(b, f):
    """The V-5's engine display on its console."""
    m = b.m
    b.add("pit", f.box("cen", 0, .0, 0, (.40, .33, .10), m["pit"], .008), box("cenb", (.70, -.71, 0), (.09, .50, .34), m["pit"], .008))
    b.add("pit", *P.mfd("eng", f, 0, .035, .30, .235, m, -.008, 2))
    b.add("pit", *P.switch_row("csw", f, -.14, .14, -.122, 8, m, -.018))
    b.add("pit", box("hoodc", (.70, -.115, 0), (.15, .014, .42), m["pdark"], .005, 4))


def bench(b, sd):
    m = b.m
    n = Vector((0, 0, 0))
    out = []
    x0, x1 = BENCH[0] - .29, BENCH[-1] + .29
    s_in, s_out = BENCH_S - .20, BENCH_S + .20
    for x in BENCH:
        out.append(box("pan", (x, BENCH_Y - .02, sd * BENCH_S), (.52, .035, .40), m["canvas"], .012))
        back = box("back", (x, BENCH_Y + .30, sd * (WALL.half(x, BENCH_Y + .30) - .075)), (.50, .44, .022), m["canvas"], .008)
        out.append(back)
        for t in (-.17, .17):
            out.append(box("belt", (x + t, BENCH_Y + .003, sd * BENCH_S), (.04, .008, .37), m["strap"]))
    for s in (s_in, s_out):
        out.append(tube("rail", [(x0, BENCH_Y - .045, sd * s), (x1, BENCH_Y - .045, sd * s)], .016, m["pmetal"], 6))
    yb = BENCH_Y + .54
    out.append(tube("railb", [(x0, yb, sd * (WALL.half(x0, yb) - .055)), (x1, yb, sd * (WALL.half(x1, yb) - .055))], .014, m["pmetal"], 6))
    for i in range(7):
        x = x0 + (x1 - x0) * i / 6
        out.append(tube("leg", [(x, BENCH_Y - .05, sd * (s_out - .03)), (x, CAB_Y, sd * (s_out - .06))], .013, m["pmetal"], 6))
        out.append(tube("brace", [(x, BENCH_Y - .05, sd * (s_in + .02)), (x, CAB_Y, sd * (s_out - .10))], .011, m["pmetal"], 6))
    b.add("cabin", *out)


def cabin(b):
    m = b.m
    deck(b, "cabin", BULK + .01, CAB_X1, CAB_Y, .60, m["cabin"])
    for x in (3.88, 4.79, 5.60, 6.43, 7.38):
        b.add("cabin", band(x, .055, .035, m["cabin"], 12, CAB_Y))
    # the frame at the ramp sill
    b.add("cabin", band(7.55, .06, .05, m["cabin"], 14, CAB_Y))
    for sd in (-1, 1):
        bench(b, sd)
        # heating duct and cable run under the roof, rope rail
        b.add("cabin", tube("duct", [(2.35, .70, sd * .52), (4.8, .70, sd * .52), (7.35, .69, sd * .52)], .055, m["pgrey"], 8))
        b.add("cabin", tube("cable", [(2.35, .765, sd * .30), (7.35, .755, sd * .30)], .018, m["pdark"], 6))
        b.add("cabin", tube("static", [(2.5, .62, sd * .16), (7.3, .61, sd * .16)], .006, m["pmetal"], 5))
        for x in (2.55, 4.1, 5.7, 7.25):
            b.add("cabin", tube("hang", [(x, .62, sd * .16), (x, .86, sd * .16)], .008, m["pmetal"], 5))
        # door sill plate
        b.add("cabin", box("sill", (GUN_X, CAB_Y + .004, sd * 1.10), (.74, .012, .16), m["pmetal"], .003))
        for x in (H.DOOR_X[0] - .035, H.DOOR_X[1] + .05):
            b.add("cabin", tube("grab", [(x, -.35, sd * (WALL.half(x, -.35) - .02)), (x, -.33, sd * (WALL.half(x, -.33) - .07)), (x, .05, sd * (WALL.half(x, .05) - .07)), (x, .07, sd * (WALL.half(x, .07) - .02))], .012, m["yellow"], 6))
    for x in (3.0, 4.6, 6.2):
        b.add("cabin", K.lathe("dome", [(.075, .0), (.07, .02), (.045, .04), (0, .045)], D(x, .855, 0), F.dir(0, -1, 0), m["lamp"], 12))
    # tie-down rings
    for x in (3.6, 4.6, 5.6, 6.6):
        for s in (-.45, .45):
            b.add("cabin", K.lathe("tie", [(.045, 0), (.04, .008), (.02, .008), (.015, .002)], D(x, CAB_Y, s), F.dir(0, 1, 0), m["pmetal"], 10, caps=False))
    (tail_bay if H.MT else ramp)(b)


def ramp(b):
    """The ramp's tread, its jacks' brackets, and frames round the tail bay."""
    m = b.m
    x0, x1 = H.RAMP_X[0] + .03, H.RAMP_X[1] - .03
    bot = lambda x: POD.sec(x)[0] + INSET + .012        # noqa: E731
    w = H.RAMP_S - .10
    n = 5
    for i in range(n):
        a, c = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        for j in range(3):
            p, q = -w + 2 * w * j / 3, -w + 2 * w * (j + 1) / 3
            b.add("ramp", quad(b, "floor", [D(c, bot(c), p), D(c, bot(c), q), D(a, bot(a), q), D(a, bot(a), p)]))
    for i in range(9):
        x = x0 + .15 + (x1 - x0 - .3) * i / 8
        for sd in (-1, 1):
            b.add("ramp", box("cleat", (x, bot(x) + .012, sd * w * .52), (.035, .024, w * .8), m["pmetal"], 0, 33.5))
    for sd in (-1, 1):
        b.add("ramp", tube("edge", [(x0, bot(x0) + .02, sd * (w + .02)), (8.27, bot(8.27) + .02, sd * (w + .02)), (x1, bot(x1) + .02, sd * (w + .02))], .022, m["yellow"], 6))
        # jacks folded against the side wall
        b.add("cabin", tube("jack", [(7.75, .05, sd * 1.12), (8.75, .33, sd * 1.08)], .035, m["pgrey"], 8), tube("jackr", [(8.70, .32, sd * 1.08), (9.35, .50, sd * 1.02)], .018, m["pmetal"], 8))
    for x in (8.27, 8.83, 9.40):
        o = band(x, .045, .035, m["cabin"], 12)
        K.drop_faces(o, lambda f, n: F.inv(f.calc_center_median())[1] < POD.sec(x)[0] + .22)
        b.add("cabin", o)


def tail_bay(b):
    """Behind the cabin of the Mi-8: frames in the fixed roof, ribs and hold-open stays in the doors."""
    m = b.m
    b.add("cabin", box("sillr", (7.50, CAB_Y - .01, 0), (.10, .05, 2 * WALL.half(7.5, CAB_Y) - .02), m["pmetal"], .008))
    line = lambda x: .36 + (x - 8.15) * .0482         # noqa: E731
    for x in (7.95, 8.45, 9.0, 9.5):
        o = band(x, .045, .035, m["cabin"], 16)
        lim = line(x) if x > 8.15 else -1.06 + (x - 7.52) * 2.254
        up = K.copy(o, "ribd")
        K.drop_faces(o, lambda f, n: F.inv(f.calc_center_median())[1] < lim + .03)
        b.add("cabin", o)
        for sd, nm in ((1, "R"), (-1, "L")):
            q = K.copy(up, "ribd")
            K.drop_faces(q, lambda f, n, sd=sd: F.inv(f.calc_center_median())[1] > lim - .04 or F.inv(f.calc_center_median())[2] * sd < .05)
            b.add("rear_" + nm, q)
        S.delete([up])
    # the port door carries the seal of the middle seam
    mid = [(x, POD.sec(x)[0] + INSET + .004, 0) for x in (7.54, 7.9, 8.3, 8.7, 9.1, 9.4, 9.65, 9.85, 10.0, 10.09)]
    b.add("rear_L", tube("seal", mid, .02, m["rubber"], 6))


def crew(b, root):
    """Pilots, their controls (moving), and the door guns with their gunners."""
    pan = b.pans["L"]
    fl = D(SEAT_X - .38, PIT_Y, 0).z
    fp = D(SEAT_X - .70, PIT_Y, 0).z
    y, z = pan.y, pan.z
    spec = {"cyclic_at": ((0, y + .38, fl + .01), (0, y + .40, z + .23)),
            "collective_at": ((-.315, y - .12, z + .02), (-.315, y + .20, z + .12)),
            "pedals_at": (.13, y + .70, fp + .17)}
    b.rig = C.deck("Mi17", root, b.m, (("Mi17_Pilot_L", b.pans["L"]), ("Mi17_Pilot_R", b.pans["R"])), spec, russian=True)

"""A-10A outside: hull, canopy, wings, tail, engines, gear and gun, from drawing coordinates.

Measured off the two sheets at drawingdatabase.com (three-view, 41.8 px/m; front and rear view, 164 px/m).
x metres aft of the gun's muzzle, y metres above the ground, s metres to starboard.
"""
import math

from mathutils import Matrix, Vector

import heli_lib as S
import mil_lib as K

X0 = 8.0                                 # the model's origin: on the ground under this station
F = K.Frame(X0, 0.0, 0.0)
D = F.D
kit = K.Kit(F)
tube, box, shell, xs = kit.tube, kit.box, kit.shell, K.xs

# --- fuselage: (x, bottom, widest, top, half width, n top, n bottom). Under the canopy the top runs on, to be cut away
_ST = [
    (.10, 2.03, 2.05, 2.07, .015, 2, 2), (.115, 1.98, 2.05, 2.12, .075, 2, 2), (.15, 1.93, 2.05, 2.18, .135, 2, 2), (.21, 1.885, 2.05, 2.24, .195, 2, 2),
    (.32, 1.83, 2.05, 2.31, .265, 2, 2.1), (.56, 1.735, 2.04, 2.42, .365, 2.05, 2.2), (.85, 1.67, 2.05, 2.525, .44, 2.1, 2.4), (1.10, 1.63, 2.06, 2.62, .495, 2.15, 2.6),
    (1.60, 1.59, 2.10, 2.80, .585, 2.2, 3.0), (2.10, 1.57, 2.15, 2.90, .64, 2.2, 3.5), (2.50, 1.565, 2.25, 3.02, .67, 2.2, 3.9), (2.90, 1.565, 2.30, 3.11, .68, 2.2, 4.2),
    (3.50, 1.565, 2.30, 3.21, .68, 2.2, 4.5), (4.00, 1.565, 2.35, 3.26, .68, 2.2, 4.5), (4.90, 1.565, 2.40, 3.345, .68, 2.25, 4.5), (5.20, 1.565, 2.40, 3.36, .68, 2.3, 4.5),
    (5.90, 1.57, 2.40, 3.315, .68, 2.4, 4.5), (7.00, 1.58, 2.35, 3.25, .68, 2.5, 4.5), (8.00, 1.59, 2.30, 3.17, .68, 2.5, 4.2), (9.40, 1.63, 2.25, 3.06, .68, 2.5, 3.6),
    (10.0, 1.66, 2.25, 3.01, .67, 2.45, 3.2), (11.0, 1.71, 2.25, 2.94, .61, 2.35, 2.7), (12.0, 1.765, 2.25, 2.875, .54, 2.25, 2.4), (13.0, 1.82, 2.27, 2.82, .48, 2.2, 2.2),
    (13.7, 1.855, 2.28, 2.80, .455, 2.2, 2.2), (15.0, 1.92, 2.29, 2.73, .445, 2.2, 2.2), (15.35, 1.94, 2.29, 2.70, .43, 2.2, 2.2), (15.7, 1.965, 2.27, 2.645, .385, 2.1, 2.1),
    (15.95, 2.01, 2.24, 2.54, .30, 2, 2), (16.12, 2.075, 2.23, 2.41, .20, 2, 2), (16.20, 2.15, 2.22, 2.30, .08, 2, 2)]
BODY = K.Loft(_ST)
HULL_X = [.10, .107, .115, .13, .15, .18, .21, .26, .32, .43, .56, .70, .85, .97, 1.10, 1.35, 1.60, 1.85, 2.10, 2.3, 2.50, 2.7, 2.90, 3.2, 3.50, 4.0, 4.45, 4.90, 5.20, 5.55, 5.90, 6.45, 7.0, 7.5, 8.0, 8.7, 9.40, 10.0, 10.5,
          11.0, 11.5, 12.0, 12.5, 13.0, 13.7, 14.35, 15.0, 15.35, 15.53, 15.7, 15.83, 15.95, 16.04, 16.12, 16.17, 16.20]
SPLIT = 8.0                              # the paint changes regions here
CUT = 4.0                                # ahead of this frame is a part of its own: hidden from the pilot's eye

# --- canopy ----------------------------------------------------------------------------------------
_BOW = [(0, 3.665), (.07, 3.66), (.14, 3.642), (.20, 3.612), (.26, 3.568), (.32, 3.505), (.37, 3.43), (.41, 3.34), (.44, 3.23), (.457, 3.10), (.463, 3.0), (.465, 2.93)]
SHAPE = [(s / .465, (y - 2.93) / .735) for s, y in _BOW]
POST_S = .19                            # the windscreen's flat centre pane ends here
#          top x, top y, sill x, sill y, sill s, bottom of the glass (0 at the top, 1 at the sill)
BUB = [(2.77, 3.665, 2.98, 2.93, .465), (2.90, 3.705, 3.08, 2.945, .468), (3.10, 3.74, 3.25, 2.972, .470), (3.40, 3.755, 3.48, 3.008, .467), (3.75, 3.735, 3.78, 3.053, .452),
       (4.10, 3.69, 4.10, 3.10, .423), (4.40, 3.625, 4.40, 3.155, .38), (4.65, 3.55, 4.65, 3.21, .325), (4.88, 3.475, 4.88, 3.27, .255), (5.02, 3.43, 5.02, 3.31, .19), (5.15, 3.388, 5.15, 3.345, .10)]
SILL = [(1.70, 2.79, .215), (1.90, 2.80, .285), (2.10, 2.82, .34), (2.35, 2.85, .395), (2.60, 2.885, .435), (2.80, 2.91, .455), (2.98, 2.93, .465)]
HINGE = (4.98, 3.30)
PLAN = [(x, s) for x, y, s in SILL] + [(b[2], b[4]) for b in BUB[1:]]


_shape = [K.pchip(list(range(len(SHAPE))), [p[c] for p in SHAPE]) for c in (0, 1)]
_bub = [K.pchip(list(range(len(BUB))), [p[c] for p in BUB]) for c in range(5)]


def bow_at(q):
    """The bow's outline, q 0 at the top centre to 1 at the sill: (s share, height share)."""
    return tuple(f(q * (len(SHAPE) - 1)) for f in _shape)


def bub(i, q, lift=0.0):
    tx, ty, sx, sy, ss = (f(i) for f in _bub)            # i: which station, also between two
    a, b = bow_at(q)
    return tx + (sx - tx) * (1 - b), sy + (ty + lift - sy) * b, (ss + lift) * a


def grid(name, rows, mat, flip=False):
    """Quads through rows of drawing points; the outside is where up or outboard is."""
    n = len(rows[0])
    v = [D(*p) for r in rows for p in r]
    f = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)]
    return S.mesh_object(name, v, f if flip else [q[::-1] for q in f], mat, True)


def patch(name, x0, x1, y0, y1, sd, half, mat, lift=.005, nx=6, ny=2):
    """A thin plate lying on the skin between x0..x1 and y0..y1, following half(x, y)."""
    rows = [[(x0 + (x1 - x0) * i / nx, y1 + (y0 - y1) * j / ny) for j in range(ny + 1)] for i in range(nx + 1)]
    o = grid(name, [[(x, y, half(x, y) + lift) for x, y in r] for r in rows], mat)
    return o if sd > 0 else K.mirrored(o)


def fin_half(x, y):
    """How far out the fins' outer skin is at (x, y)."""
    k = min(range(len(FIN) - 1), key=lambda i: 0 if FIN[i][0] <= y <= FIN[i + 1][0] else 1)
    a, c = FIN[k], FIN[k + 1]
    t = min(max((y - a[0]) / (c[0] - a[0]), 0), 1)
    xl, xt, th = (a[i] + (c[i] - a[i]) * t for i in (1, 2, 3))
    return FIN_S + _prof((x - xl) / (xt - xl)) * th * FIN_K


class Wind:
    """The windscreen's skin for the jets' metal shells: a flat centre pane and two quarters that bend into the bow."""
    A, B = Vector((1.70, 2.845, POST_S)), Vector((2.755, 3.631, POST_S))

    def __init__(self, b):
        self.b, self.q, self.D = b, {"panes": {"ends": 1}, "glass": [(1.70, 2.755)] * 2}, D
        self.rows = {}

    def row(self, x):
        """One line across, from the middle to the sill: points by their way along it."""
        k = round(x, 5)
        if k not in self.rows:
            t = min(max((x - self.A.x) / (self.B.x - self.A.x), 0), 1)
            p, f = self.A.lerp(self.B, t), t * (len(SILL) - 1)
            i = min(int(f), len(SILL) - 2)
            q = Vector(SILL[i]).lerp(Vector(SILL[i + 1]), f - i)
            q0 = next(v / 200 for v in range(200) if bow_at(v / 200)[0] * .465 >= POST_S)
            fa = [bow_at(q0 + (1 - q0) * v / 30) for v in range(31)]
            un = [((a - fa[0][0]) / (1 - fa[0][0]), (c - fa[0][1]) / (0 - fa[0][1])) for a, c in fa]
            up = max((t - .90) / .10, 0) ** 2 * (3 - 2 * max((t - .90) / .10, 0))          # the flat pane's metal rises into the bow
            mid = [(p.x, p.y + up * (float(_BOW_Y(POST_S * v / 8)) - 3.612 - .019), POST_S * v / 8) for v in range(8)]
            pts = [Vector(v) for v in mid] + [Vector((p.x + (q.x - p.x) * v, p.y + (q.y - p.y) * v, p.z + (q.z - p.z) * u)) for u, v in un]
            for _ in range(3):                       # the corner beside the flat pane is a small bend, not a knife edge
                pts = [pts[0]] + [(pts[v - 1] + pts[v] * 2 + pts[v + 1]) / 4 if 5 <= v <= 11 else pts[v] for v in range(1, len(pts) - 1)] + [pts[-1]]
            run = [0]
            for v, w in zip(pts, pts[1:]):
                run.append(run[-1] + (w - v).length)
            self.rows[k] = [[r / run[-1] for r in run], pts, run[-1]]
        return self.rows[k]

    def wide(self, x):
        return self.row(x)[2]

    def can(self, x, t, lift=0.0):
        r, pts, _ = self.row(x)
        i = next((v for v in range(1, len(r)) if r[v] >= t), len(r) - 1)
        p = pts[i - 1].lerp(pts[i], (t - r[i - 1]) / (r[i] - r[i - 1]))
        return tuple(p)

    def sill(self, x):
        return self.can(x, 1)[1]


def _BOW_Y(s):
    return K.pchip([v[0] for v in _BOW], [v[1] for v in _BOW])(s)


def windscreen(b, three):
    """Painted metal with three rounded panes let in, screwed round each, as on the photos."""
    import types

    import spec_jet
    m = dict(b.m, gunblack=b.m["black"])
    put = lambda on, *parts: b.add("windglass" if on == "glass" else "wind", *parts)        # noqa: E731
    w = Wind(types.SimpleNamespace(m=m, add=put))
    for f in ("framed", "wrap", "fall"):
        setattr(w, f, types.MethodType(getattr(spec_jet.Maker, f), w))
    x0, x1 = 1.70, 2.755
    mid = lambda x, s: (x, s / w.wide(x))                   # noqa: E731
    low = lambda x, d: (x, 1 - d / w.wide(x))               # noqa: E731
    panes = [(.040, [(1.79, 0), mid(1.79, .155), mid(2.52, .155), mid(2.66, .105), (2.66, 0)]),
             (.040, [low(1.86, .040), mid(1.96, .232), mid(2.60, .232), mid(2.700, .262), low(2.700, .045), low(2.3, .042)])]
    w.framed(x0, x1, panes, three, "body", .055)
    go = [D(*w.can(x0 + .003, abs(v) / 10)) for v in range(-10, 11)]
    go = [Vector((p[0] * (-1 if v < 0 else 1), p[1], p[2])) for p, v in zip(go, range(-10, 11))]
    from polish import strip
    b.add("wind", strip("A10_Base", go, [F.dir(-.5, .85)] * 21, .026, .016, three))


def build_canopy(b):
    m = b.m
    # glass from the crown to the frame, painted frame from there to the sill
    edge = [.80, .79, .775, .755, .73, .70, .66, .60, .52, .30, .10]
    ed = K.pchip(list(range(len(edge))), edge)
    last = len(BUB) - 1
    at = [i / 2 for i in range(2 * last + 1)]
    from polish import arch, screws, smooth, strip
    three = [m["olive"], m["rubber"], m["frame"]]
    for sd in (0, 1):
        fix = (lambda o: K.mirrored(o)) if sd else (lambda o: o)
        b.add("canopyglass", fix(grid("A10_Bubble", [[bub(i, ed(i) * k / 18) for k in range(19)] for i in at if i <= last - 1], m["glass"])))
        fe = [[bub(i, ed(i) + (1.0 - ed(i)) * k / 6) for k in range(7)] for i in at]
        b.add("canopy", fix(grid("A10_CanopyFrame", fe, m["skin"])))
        b.add("canopy", fix(grid("A10_CanopyFrameIn", [[(x, y - .004, s * .955) for x, y, s in r] for r in fe], m["frame"], True)))
        ends = [[bub(i, ed(i) * k / 8) for k in range(9)] for i in (last - 1, last - .5, last)]
        b.add("canopy", fix(grid("A10_CanopyFrame", ends, m["skin"])))
    # the canopy's own bow, slim, on the glass' front edge; rubber between it and the windscreen
    for node, dx, w, d, lift, mats in (("canopy", .016, .044, .030, .003, three), ("wind", -.007, .024, .020, .001, [m["rubber"]] * 3)):
        pts, outs = arch([D(x + dx, y, s) for x, y, s in (bub(0, k / 40, lift) for k in range(41))], 30)
        b.add(node, strip("A10_Bow", pts, outs, w, d, mats))
    windscreen(b, three)
    b.add("wind", box("rain", (1.66, 2.835, 0), (.05, .035, .26), m["steel_d"], .01))


def cut_box(x0, x1, y0, y1, s0, s1, mat):
    return K.prism_side("cut", F, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], s0, s1, mat)


NG = (3.20, .285, .34)                   # nose wheel: middle x, y, s
MG = (8.73, .415, 2.735)
NWELL, MWELL = (1.44, 3.42), (7.0, 8.02)
RCPT = (.66, 1.02)
GUN_AT = (1.735, -.05)                   # y, s


def build_hull(b):
    m = b.m
    hull = K.skin("A10_Hull", F, BODY, HULL_X, 20, m["skin"])
    out = [(x + (.05 if k == 0 else 0), max(s - .035, .03)) for k, (x, s) in enumerate(PLAN)]
    K.boolean(hull, K.prism_top("pit", F, [(x, s) for x, s in out] + [(x, -s) for x, s in reversed(out)], 2.22, 4.0, m["pit"]))
    K.boolean(hull, cut_box(NWELL[0], NWELL[1], 1.4, 2.20, .172, .508, m["well"]))
    K.boolean(hull, cut_box(RCPT[0], RCPT[1], 2.28, 2.9, -.155, .155, m["well"]))
    front, back = hull, K.copy(hull, "A10_HullAft")
    K.drop_faces(front, lambda f, mt: X0 - f.calc_center_median().y > CUT)
    K.drop_faces(back, lambda f, mt: X0 - f.calc_center_median().y <= CUT)
    b.add("front", front)
    b.add("hull", back)
    # refuelling slipway: ramp, receptacle and its door
    b.add("hull", K.prism_side("slip", F, [(RCPT[0], 2.27), (RCPT[1], 2.27), (RCPT[1], 2.31), (RCPT[0], 2.31)], -.15, .15, m["steel_d"]))
    b.add("hull", K.lathe("rcpt", [(.030, .0), (.052, 0), (.056, .02), (.050, .035), (.034, .035), (.030, -.0)], D(1.018, 2.475, 0), F.dir(-1, .2), m["steel"], 18, caps=False))
    b.add("hull", K.lathe("rcpt2", [(.001, .012), (.032, .012)][::-1], D(1.018, 2.475, 0), F.dir(-1, .2), m["black"], 14, caps=False))
    d = K.prism_side("aardoor", F, [(RCPT[0], BODY.sec(RCPT[0])[2] - .004), (RCPT[1], BODY.sec(RCPT[1])[2] - .004), (RCPT[1], BODY.sec(RCPT[1])[2] - .030), (RCPT[0], BODY.sec(RCPT[0])[2] - .030)], -.150, .150, m["olive"])
    b.add("aar", d)
    # wing root fillets behind the leading edge, running back to the engines
    for s in (-1, 1):
        b.add("hull", shell("fillet", [(7.7, s * .60, s * .69, 1.72, 2.20), (8.4, s * .60, s * .80, 1.70, 2.18), (9.2, s * .60, s * .93, 1.72, 2.05), (9.85, s * .55, s * .95, 1.72, 1.90), (10.6, s * .45, s * .66, 1.80, 1.86)], m["olive"], .08))
        b.add("hull", shell("lefillet", [(6.55, s * .60, s * .685, 1.86, 2.0), (6.9, s * .60, s * .73, 1.70, 2.17), (7.4, s * .60, s * .71, 1.67, 2.26), (8.2, s * .60, s * .69, 1.69, 2.2)], m["olive"], .07))
    gun(b)


def gun(b):
    """The cannon as in close-up photos: a black drum with holes round the muzzles, a wide collar behind it, then a slim tube
    round the barrels, joined to the chin by a flat-sided web."""
    m = b.m
    y, s = GUN_AT
    ax = F.dir(1, 0)
    c = D(.0, y, s)
    b.gun_c = c

    def port(o):
        o.data.transform(Matrix.Translation((s, 0, 0)))
        return o
    R = .104
    low = lambda x: y - .03 * max(0, x - .3) / .6              # noqa: E731  the tube drops a little toward the rear
    tube = K.Loft([(x, low(x) - R, low(x), low(x) + R, R, 2, 2) for x in (.232, .30, .60, .90, 1.10)] + [(1.45, 1.60, 1.66, 1.72, .07, 2, 2)])
    b.add("hull", port(K.skin("A10_GunTube", F, tube, [.232, .30, .60, .90, 1.10, 1.45], 9, m["olive"])))
    web = K.Loft([(.236, y - .01, y + .03, y + .20, .088, 7, 7), (.60, y - .03, y + .02, y + .20, .097, 7, 7), (1.10, y - .06, y, y + .16, .10, 7, 7)])
    b.add("hull", port(K.skin("A10_GunWeb", F, web, [.236, .36, .48, .60, .85, 1.10], 7, m["olive"])))
    for sd in (-1, 1):                                         # the seam strip where the web sits on the tube
        b.add("hull", S.box("webstrip", (s + sd * .098, D(.42, 0, 0).y, y + .040), (.010, .36, .012), m["olive_d"] if "olive_d" in m else m["gunmetal"]))
    # the air scoop under it, open to the front
    sc = []
    for x, hw, y0, y1 in ((.80, .150, 1.535, 1.60), (.87, .155, 1.532, 1.64), (1.0, .16, 1.53, 1.68), (1.6, .16, 1.532, 1.66), (2.1, .13, 1.555, 1.64)):
        sc.append((x, hw, y0, y1))
    def u(q, inset):
        x, hw, y0, y1 = q
        hw, y0 = hw - inset, y0 + inset
        r = .035 - inset * .5
        pts = [(-hw, y1)] + [(-hw + r - r * math.cos(k * math.pi / 6), y0 + r - r * math.sin(k * math.pi / 6)) for k in range(4)]
        pts += [(-px, py) for px, py in pts[::-1]]
        return [D(x + (py - y0) * .75, py, s + px) if x < .81 else D(x, py, s + px) for px, py in pts]
    for nm, ins, mt, flip in (("A10_GunScoop", 0, m["olive"], False), ("scoopin", .008, m["black"], True)):
        rows = [u(q, ins) for q in (sc if not flip else sc[:4])]
        n = len(rows[0])
        fs = [(i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1) for i in range(len(rows) - 1) for k in range(n - 1)]
        if flip:
            fs = [f[::-1] for f in fs]
        b.add("hull", S.mesh_object(nm, [v for r in rows for v in r], fs, mt, True))
    e0, e1 = u(sc[0], 0), u(sc[0], .008)
    b.add("hull", S.mesh_object("scooplip", e0 + e1, [(k, k + 1, len(e0) + k + 1, len(e0) + k) for k in range(len(e0) - 1)], m["olive"], False))
    # muzzle drum: front plate, wall with two rows of holes, the collar
    g = []
    drum = K.lathe("drum", [(.001, .050), (.034, .050), (.040, .040), (.088, .040), (.0985, .050), (.1005, .062), (.1005, .205), (.108, .212), (.116, .216), (.116, .238), (.001, .238)], c, ax, m["gunblack"], 42)
    K.boolean(drum, K.lathe("drumin", [(.001, .062), (.0945, .062), (.0945, .206), (.001, .206)], c, ax, m["black"], 28))
    u1, w1 = Vector((1, 0, 0)), Vector((0, 0, 1))
    for row, xh in enumerate((.098, .160)):
        for k in range(7):
            an = 2 * math.pi * (k + .5 * (row + 1)) / 7
            K.boolean(drum, K.lathe("hole", [(.001, .08), (.0125, .08), (.0125, .115), (.001, .115)], c + ax * xh, u1 * math.cos(an) + w1 * math.sin(an), m["black"], 10))
    drum.data.set_sharp_from_angle(angle=math.radians(32))
    g.append(drum)
    for k in range(7):
        an = 2 * math.pi * k / 7
        off = u1 * math.cos(an) * .068 + w1 * math.sin(an) * .068
        g.append(K.lathe("barrel", [(.0150, .07), (.0150, .003), (.0175, .0), (.0225, .0), (.0240, .003), (.0240, .024), (.0215, .027), (.0215, .206)], c + off, ax, m["gunblack"], 12, caps=False))
        g.append(K.lathe("bored", [(.0152, .055), (.001, .055)], c + off, ax, m["black"], 8, caps=False))
        g.append(K.lathe("lug", [(.001, .036), (.007, .036), (.007, .041)], c + u1 * math.cos(an + math.pi / 7) * .072 + w1 * math.sin(an + math.pi / 7) * .072, ax, m["gunblack"], 6, caps=False))
    g.append(K.lathe("hub", [(.001, .034), (.013, .034), (.016, .040), (.016, .052)], c, ax, m["gunblack"], 10, caps=False))
    b.add("gun", *g)


# --- lifting surfaces -----------------------------------------------------------------------------------
def _prof(t):
    return 5 * (0.2969 * math.sqrt(max(t, 0)) - 0.1260 * t - 0.3516 * t * t + 0.2843 * t ** 3 - 0.1036 * t ** 4)


def piece(name, secs, mat, a=0.0, z=1.0, n=9, lo=-1.0, hi=1.0, nose=0.0, vertical=False):
    """Part of a wing between chord stations a and z (metres of x, a number or one per section, or None for the whole chord).
    secs: (x le, x te, y, s, thickness, camber, lean of the up vector outboard). nose: how far its front bulges forward
    (a control surface's round leading edge); lo, hi: -1 lower skin, 0 the middle, 1 upper skin (split ailerons)."""
    verts, rings = [], []
    for i, (xl, xt, y, s, th, cam, lean) in enumerate(secs):
        ch = xt - xl
        ta = 0.0 if a is None or a == 0.0 else ((a[i] if isinstance(a, (list, tuple)) else a) - xl) / ch
        tz = 1.0 if z is None or z == 1.0 else ((z[i] if isinstance(z, (list, tuple)) else z) - xl) / ch
        up = Vector((1, 0, 0)) if vertical else Vector((math.sin(lean) * (1 if s >= 0 else -1), 0, math.cos(lean)))
        ring = []
        def pt(t, side):
            k = side * _prof(t) * th + cam * 4 * t * (1 - t)
            return D(xl + ch * t, y, s) + up * k
        ts = [ta + (tz - ta) * (1 - math.cos(math.pi * j / n)) / 2 for j in range(n + 1)] if ta < .02 else [ta + (tz - ta) * j / n for j in range(n + 1)]
        top = [pt(t, hi) for t in ts]
        bot = [pt(t, lo) for t in ts]
        ring = top + bot[::-1][(1 if tz > .999 else 0):]
        if ta >= .02 and nose:
            p, q = bot[0], top[0]
            for j in range(1, 4):
                an = math.pi * j / 4
                ring.append((p + q) / 2 + (p - q) / 2 * math.cos(an) + F.dir(-nose * math.sin(an), 0))
        elif ta < .02:
            ring.pop()
        rings.append(len(ring))
        verts += ring
    m = rings[0]
    faces = [(k * m + i, k * m + (i + 1) % m, (k + 1) * m + (i + 1) % m, (k + 1) * m + i) for k in range(len(secs) - 1) for i in range(m)]
    faces += [tuple(range(m))[::-1], tuple(range((len(secs) - 1) * m, len(secs) * m))]
    ob = S.mesh_object(name, verts, faces, mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=math.radians(40))
    return ob


BEND, TIP = 2.90, 8.38
RISE = .673                              # 7.0 degrees of dihedral, outer panels only: measured on the front view


def wsec(s):
    """The wing's section s metres out."""
    if s <= BEND:
        return (6.93, 9.93, 1.80, s, .50, .17, 0.0)
    t = (s - BEND) / (TIP - BEND)
    return (6.95 + .47 * t, 9.93 - .43 * t, 1.80 + RISE * t, s, .50 - .16 * t, .17 - .05 * t, -.13)

FLAP_X, AIL_X = 9.02, 8.72
FLAPS = ((.98, 2.80), (2.99, 5.04))
AIL = (5.14, 7.98)


def hinge_frame(name, p, q, root):
    """An empty at p whose local X runs along the hinge line toward q."""
    x = (q - p).normalized()
    z = Vector((0, 0, 1)) if abs(x.z) < .9 else Vector((0, 1, 0))
    y = z.cross(x).normalized()
    z = x.cross(y)
    e = S.empty(name, (0, 0, 0), None, .3)
    mt = Matrix((x, y, z)).transposed().to_4x4()
    mt.translation = p
    e.matrix_world = mt
    import bpy
    bpy.context.view_layer.update()
    S.parent_keep(e, root)
    return e


def on_chord(sec, x, side=0.0):
    xl, xt, y, s, th, cam, lean = sec
    t = (x - xl) / (xt - xl)
    k = side * _prof(t) * th + cam * 4 * t * (1 - t)
    return D(x, y, s) + Vector((math.sin(lean) * (1 if s >= 0 else -1), 0, math.cos(lean))) * k


def wing_tip(m):
    """The drooped tip, from close-up photos: the upper skin rolls over and down to a lower edge as thick as a finger, hollow
    underneath. Seen from the side it is a long lens, from behind a hook."""
    sec = wsec(TIP)
    xl, xt, y0 = sec[:3]
    ch, n, k1, k2 = xt - xl, 16, 9, 7
    rows = []
    for i in range(n + 1):
        t = (1 - math.cos(math.pi * i / n)) / 2 * .996 + .002
        x = xl + ch * t
        up, lo = F.inv(on_chord(sec, x, 1.0)), F.inv(on_chord(sec, x, -1.0))
        out = .05 + .325 * math.sqrt(max(0.0, 1 - (1 - min(t / .26, 1)) ** 2)) - .05 * max(0.0, (t - .8) / .2) ** 2
        drop = .035 + .155 * math.sin(math.pi / 2 * min(t / .38, 1)) - .05 * max(0.0, (t - .72) / .28)
        edge = (y0 - drop, TIP + out)
        thick = .020 + .055 * _prof(t)
        row = []
        for j in range(k1 + 1):                                 # over the top and down the outside
            q = math.pi / 2 * j / k1
            row.append((x, edge[0] + (up[1] - edge[0]) * math.cos(q) ** .85, TIP + out * math.sin(q) ** .95))
        inner = (edge[0], edge[1] - thick)
        row.append((x, edge[0] - .008, edge[1] - thick * .5))
        for j in range(k2 + 1):                                 # back up the hollow inside
            q = math.pi / 2 * j / k2
            row.append((x, inner[0] + (lo[1] - inner[0]) * math.sin(q), TIP + (inner[1] - TIP) * math.cos(q)))
        rows.append(row)
    c = len(rows[0])
    v = [D(*q) for r in rows for q in r]
    f = [(i * c + j, i * c + (j + 1) % c, (i + 1) * c + (j + 1) % c, (i + 1) * c + j) for i in range(n) for j in range(c)]
    # the ends: a strip between the outside and the inside
    for i in (0, n):
        o = i * c
        for j in range(k1):
            a, b2 = o + j, o + j + 1
            u1, u2 = (o + c - 1 - round(j * k2 / k1)), (o + c - 1 - round((j + 1) * k2 / k1))
            q = [a, b2, u2, u1] if u1 != u2 else [a, b2, u1]
            f.append(tuple(q if i else q[::-1]))
        f.append((o + k1, o + k1 + 1, o + k1 + 2) if i else (o + k1 + 2, o + k1 + 1, o + k1))
    ob = S.mesh_object("A10_WingTip", v, f, m["skin"], True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def slab(name, s0, s1, x0, x1, h0, h1, mat, skin=False):
    """A block in the aileron between s0 and s1, from h0 to h1 above its middle: metres, or with skin -1 the lower skin
    and 1 the upper."""
    v = []
    for s in (s0, s1):
        for x, h in ((x0, h0), (x1, h0), (x1, h1), (x0, h1)):
            v.append(on_chord(wsec(s), x, h) if skin else on_chord(wsec(s), x, 0.0) + Vector((0, 0, h)))
    ob = S.mesh_object(name, v, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], mat, False)
    S.fix_normals(ob)
    return ob


RODS, ROD_X = (5.57, 6.5, 7.49), AIL_X + .16
BAYS = ((5.22, 5.92), (6.02, 6.98), (7.08, 7.90))


def aileron_middle(b, key, fix):
    """What shows between the open speed brakes: the aileron's nose box, as tall as the wing is thick there and open to the
    rear in three long bays with ribs, lightening holes, a hydraulic line and the hinge fittings. The upper brake hinges on
    its top edge, the lower one on its bottom edge."""
    m = b.m
    x0, x1, h = AIL_X + .012, AIL_X + .10, .84
    box = slab("ailbox", AIL[0] + .01, AIL[1] - .01, x0, x1, -h, h, m["olive"], True)
    for s0, s1 in BAYS:
        K.boolean(box, slab("bay", s0, s1, x0 + .012, x1 + .05, -h + .14, h - .14, m["well"], True))
    b.add(key, fix(box))
    for s0, s1 in BAYS:
        n = 5 if s1 - s0 > .9 else 3
        for i in range(1, n):
            s = s0 + (s1 - s0) * i / n
            b.add(key, fix(slab("ailrib", s - .007, s + .007, x0 + .010, x1 - .010, -h + .12, h - .12, m["white_g"], True)))
        for i in range(n):
            s = s0 + (s1 - s0) * (i + .5) / n
            b.add(key, fix(K.lathe("ailhole", [(.048, 0), (.044, .006), (.036, .006)], on_chord(wsec(s), x0 + .013, .0), F.dir(1, 0), m["white_g"], 12, caps=False)))
            b.add(key, fix(K.lathe("ailhole2", [(.037, .005), (.001, .005)], on_chord(wsec(s), x0 + .013, .0), F.dir(1, 0), m["black"], 12, caps=False)))
        c0, c1 = (on_chord(wsec(s), x0 + .05, -.52) for s in (s0 + .02, s1 - .02))
        ln = (c1 - c0).length
        b.add(key, fix(K.lathe("ailline", [(.001, 0), (.011, 0), (.011, ln), (.001, ln)], c0, (c1 - c0).normalized(), m["steel"], 8, caps=False)))
    for s in (5.18, 5.97, 7.03, 7.94):
        for sg in (-1, 1):
            b.add(key, fix(slab("ailhinge", s - .024, s + .024, x0 + .02, x1 + .028, sg * .62, sg * .90, m["steel_d"], True)))


def dark_inside(ob, n, upper, whole, mat):
    """The faces two brake halves turn to each other are painted dark grey. whole: the piece runs to the trailing edge."""
    ob.data.materials.append(mat)
    k = 2 * (n + 1) - (1 if whole else 0)
    for q in ob.data.polygons:
        idx = [v % k for v in q.vertices]
        if len(idx) == 4 and all(i >= (n if whole else n + 1) if upper else i <= n for i in idx):
            q.material_index = 1


TAB = (5.14, 6.52, .16)                 # trim tab on the inboard half: it stays with the lower half


def build_wings(b):
    m = b.m
    sk = m["skin"]
    b.hinges = {}
    def P(name, secs, *a, **k):
        o = piece(name, secs, sk, *a, **k)
        return o
    for sd, nm in ((1, "R"), (-1, "L")):
        fix = (lambda o: o) if sd > 0 else K.mirrored
        side = lambda v, sd=sd: Vector((v.x * sd, v.y, v.z))      # noqa: E731
        gap = .012
        a, c = [wsec(s) for s in (.60, .98 - gap)], None
        b.add("wing", fix(P("A10_Wing", a, 0.0, 1.0)))
        for s0, s1, cut in ((.98 - gap, 2.80 + gap, FLAP_X), (2.99 - gap, 5.04 + gap, FLAP_X), (5.14 - gap, 7.98 + gap, AIL_X)):
            mid = [2.0] if s0 < 2 else ([4.0] if s0 < 4 else [6.5])
            b.add("wing", fix(P("A10_Wing", [wsec(s) for s in (s0, *mid, s1)], 0.0, cut - .006)))
        for s0, s1 in ((2.80 + gap, 2.99 - gap), (5.04 + gap, 5.14 - gap), (7.98 + gap, TIP)):
            b.add("wing", fix(P("A10_Wing", [wsec(s) for s in ((s0, 2.9, s1) if s0 < 2.9 < s1 else (s0, s1))], 0.0, 1.0)))
        b.add("wing", fix(wing_tip(m)))
        # flap track fairings: thin fins between the surfaces
        for s, x1 in ((2.895, 10.02), (5.09, 9.83)):
            y = wsec(s)[2]
            b.add("wing", shell("track", [(8.3, sd * (s - .045), sd * (s + .045), y - .02, y + .10), (9.2, sd * (s - .05), sd * (s + .05), y - .10, y + .09), (x1, sd * (s - .03), sd * (s + .03), y - .03, y + .035)], m["olive"], .03))
        for i, (s0, s1) in enumerate(FLAPS):
            key = "flap%d_%s" % (i + 1, nm)
            b.add(key, fix(P("A10_Flap", [wsec(s) for s in (s0, (s0 + s1) / 2, s1)], FLAP_X, 1.0, n=5, nose=.07)))
            b.hinges[key] = [side(on_chord(wsec(s), FLAP_X + .02, -.9)) for s in (s0, s1)]
        inner = [wsec(s) for s in (AIL[0], 5.8, TAB[1])]
        outer = [wsec(s) for s in (TAB[1], 7.2, AIL[1])]
        short = [q[1] - TAB[2] for q in inner]
        for half, lo, hi in (("up", 0.0, 1.0), ("low", -1.0, 0.0)):
            key = "ail_%s_%s" % (half, nm)
            for secs, zz in ((inner, short), (outer, None)):
                o = piece("A10_Aileron", secs, sk, AIL_X, zz, n=5, lo=lo, hi=hi)
                dark_inside(o, 5, half == "up", zz is None, m["frame"])
                b.add(key, fix(o))
            sg = 1 if half == "up" else -1
            b.hinges[key] = [side(on_chord(wsec(s), AIL_X + .01, sg * .97)) for s in AIL]
            # rod fittings on the inside
            for s in RODS:
                for q in (-.024, .024):         # a forked horn that the push rod pulls on
                    b.add(key, fix(slab("rodlug", s + q - .006, s + q + .006, ROD_X - .035, ROD_X + .030, sg * .01, sg * -.085, m["steel_d"])))
        b.add("ail_low_" + nm, fix(piece("A10_AileronTab", inner, sk, [q + .006 for q in short], 1.0, n=2)))
        b.hinges["ail_mid_" + nm] = [side(on_chord(wsec(s), AIL_X, .0)) for s in AIL]
        aileron_middle(b, "ail_mid_" + nm, fix)
        # aileron actuator fairings on top
        for s in (5.86, 7.28):
            p = F.inv(on_chord(wsec(s), 8.6, 1.0))
            b.add("wing", shell("act", [(8.42, sd * (s - .02), sd * (s + .02), p[1] - .04, p[1] + .005), (8.55, sd * (s - .05), sd * (s + .05), p[1] - .04, p[1] + .045), (8.70, sd * (s - .05), sd * (s + .05), p[1] - .05, p[1] + .035)], m["olive"], .02))
        # navigation light in the tip, chaff boxes in the tip and landing gear pod
        b.add("wing", K.lathe("nav", [(.001, -.075), (.022, -.06), (.030, 0), (.024, .06), (.001, .08)], D(8.72, 2.40, sd * 8.742), F.dir(1, 0), m["red_lamp" if sd < 0 else "green_lamp"], 10, caps=False))
        for x, r, mt in ((7.80, .055, "black"), (8.42, .022, "steel_d"), (8.90, .022, "steel_d")):      # the side window and two fittings
            b.add("wing", K.lathe("tipwin", [(r * 1.35, -.004), (r * 1.3, .008), (r, .010), (.001, .010)], D(x, 2.41, sd * (8.735 if x > 8 else 8.728)), (sd, 0, .12), m["steel_d"], 14, caps=False))
            b.add("wing", K.lathe("tipwin2", [(r * .95, .011), (.001, .013)], D(x, 2.41, sd * (8.735 if x > 8 else 8.728)), (sd, 0, .12), m[mt], 14, caps=False))
    # pitot boom ahead of the starboard wing
    s = 8.05
    q = F.inv(on_chord(wsec(s), wsec(s)[0] + .05, 0))
    b.add("wing", tube("pitot", [(q[0] + .15, q[1], s), (6.75, q[1] - .02, s), (6.25, q[1] - .02, s)], .02, m["steel"], 8, [.026, .018, .009]))
    build_tail(b)


FIN = [(1.485, 14.18, 14.50, .03), (1.53, 14.03, 14.75, .09), (1.60, 13.93, 15.02, .14), (1.70, 13.86, 15.48, .17), (1.80, 13.82, 16.0, .19), (2.0, 13.80, 15.98, .20), (3.2, 14.07, 15.85, .165), (4.30, 14.31, 15.72, .13), (4.43, 14.355, 15.70, .115), (4.50, 14.42, 15.68, .085), (4.535, 14.55, 15.45, .03)]
FIN_S, FIN_K = 2.90, 1.2
STAB = [(14.07, 15.90, 2.28, .40, .22, 0, 0), (14.07, 15.90, 2.28, 2.62, .20, 0, 0), (14.07, 15.90, 2.28, 2.84, .20, 0, 0)]
RUD_X = lambda y: 15.36 - .038 * (y - 1.7)          # noqa: E731
ELE_X = 15.12


def fsec(y, xl, xt, th, s):
    return (xl, xt, y, s, th * FIN_K, 0, 0)


def build_tail(b):
    m = b.m
    sk = m["skin"]
    for sd, nm in ((1, "R"), (-1, "L")):
        fs = [fsec(*r, sd * FIN_S) for r in FIN]
        lo = [r for r in fs if r[1] < 15.4]
        hi = [r for r in fs if r[1] > 15.4]
        b.add("fin", piece("A10_Fin", hi, sk, 0.0, [min(RUD_X(r[2]) - .006, r[1] - .02) for r in hi], vertical=True))
        b.add("fin", piece("A10_Fin", lo + [(hi[0][0], RUD_X(1.70), hi[0][2], *hi[0][3:])], sk, vertical=True))
        r = hi[:-1]
        key = "rud_" + nm
        b.add(key, piece("A10_Rudder", r, sk, [RUD_X(q[2]) + .004 for q in r], 1.0, n=4, nose=.03, vertical=True))
        b.hinges[key] = [D(RUD_X(y) + .01, y, sd * FIN_S) for y in (1.70, 4.50)]
        st = [(q[0], q[1], q[2], sd * q[3], *q[4:]) for q in STAB]
        b.add("fin", piece("A10_Stab", st, sk, 0.0, ELE_X - .006))
        el = [(q[0], q[1], q[2], sd * (.46 if k == 0 else 2.75 if k == 2 else 2.55), *q[4:]) for k, q in enumerate(st)]
        key = "ele_" + nm
        b.add(key, piece("A10_Elevator", el, sk, ELE_X + .004, 1.0, n=4, nose=.045))
        b.hinges[key] = [D(ELE_X, 2.28, sd * s) for s in (.46, 2.75)]
        b.add("fin", shell("eact", [(14.65, sd * 1.36, sd * 1.40, 2.30, 2.39), (14.95, sd * 1.35, sd * 1.41, 2.30, 2.405), (15.18, sd * 1.35, sd * 1.41, 2.30, 2.37)], m["olive"], .02))
        # position light and formation strip on the fin
        b.add("fin", K.lathe("finlamp", [(.001, -.02), (.016, -.01), (.018, .02), (.001, .05)], D(15.68, 4.36, sd * FIN_S), F.dir(1, 0), m["lamp"], 8, caps=False))
        b.add("fin", patch("strip", 14.74, 14.79, 3.78, 4.24, sd, fin_half, m["formation"], .004, 1, 3))
        b.add("fin", shell("finact", [(14.6, sd * (FIN_S - .115), sd * (FIN_S - .07), 2.07, 2.13), (14.8, sd * (FIN_S - .125), sd * (FIN_S - .06), 2.055, 2.145), (15.33, sd * (FIN_S - .115), sd * (FIN_S - .06), 2.07, 2.13)], m["olive"], .02))
    b.add("fin", K.lathe("tailamp", [(.001, .07), (.018, .05), (.026, .0), (.026, -.03)][::-1], D(16.20, 2.225, 0), F.dir(1, 0), m["lamp"], 10, caps=False))


# --- engines -------------------------------------------------------------------------------------------------
ENG_S, NAC = 1.45, 1.0
E0 = (9.77, 3.085)                       # middle of the intake; the engine's axis falls a little toward the tail
E1 = (12.95, 2.90)


def build_engines(b):
    m = b.m
    ax = F.dir(E1[0] - E0[0], E1[1] - E0[1]).normalized()
    for sd, nm in ((1, "R"), (-1, "L")):
        c = D(*E0, sd * ENG_S)
        b.eng_c = getattr(b, "eng_c", {})
        b.eng_c[nm] = (c, ax)
        out = [(.565, .0), (.600, .008), (.635, .035), (.668, .09), (.70, .18), (.728, .32), (.745, .50), (.755, .90), (.758, 1.5), (.758, 2.1), (.745, 2.42), (.705, 2.72), (.635, 3.0), (.560, 3.19)]
        nac = K.lathe("A10_Nacelle", out, c, ax, m["skin"], 44, caps=False)
        b.add("nac", nac)
        b.add("nac", K.lathe("A10_Duct", [(.468, .66), (.470, .50), (.482, .30), (.505, .15), (.530, .05), (.550, .010), (.565, 0)], c, ax, m["ductw"], 36, caps=False))
        # behind the fan: stator ring and darkness
        b.add("nac", K.lathe("stator", [(.17, .76), (.468, .76), (.468, .64)], c, ax, m["duct"], 24, caps=False))
        # fan exhaust: the cowl's inner wall, the core cowl and the hot nozzle with its plug
        b.add("nac", K.lathe("fanout", [(.545, 3.19), (.560, 3.19)], c, ax, m["steel_d"], 40, caps=False))
        b.add("nac", K.lathe("fanin", [(.545, 3.19), (.60, 2.95), (.64, 2.60), (.64, 2.30), (.36, 2.30)], c, ax, m["duct"], 32, caps=False))
        b.add("nac", K.lathe("core", [(.44, 2.30), (.445, 2.60), (.43, 2.88), (.385, 3.10), (.335, 3.28), (.305, 3.38), (.297, 3.38)], c, ax, m["exhaust"], 32, caps=False))
        b.add("nac", K.lathe("corein", [(.297, 3.38), (.30, 3.10), (.30, 2.78), (.02, 2.78)], c, ax, m["soot"], 28, caps=False))
        b.add("nac", K.lathe("plug", [(.16, 2.80), (.165, 2.95), (.13, 3.12), (.06, 3.26), (.001, 3.31)], c, ax, m["exhaust"], 18, caps=False))
        for k in range(8):                                   # struts in the hot nozzle
            a = math.pi * 2 * k / 8
            u = Vector((math.cos(a), 0, math.sin(a)))
            b.add("nac", S.box("strut", c + ax * 2.95 + u * .23, (.012, .20, .14), m["soot"], rot=(0, -a + math.pi / 2, 0)))
        # the fan
        fan = "fan_" + nm
        b.add(fan, K.lathe("spinner", [(.001, .30), (.05, .315), (.095, .36), (.135, .44), (.160, .53), (.165, .62)], c, ax, m["spinner"], 24, caps=False))
        swirl(b, fan, c, ax, m["white"])
        e1 = ax.orthogonal().normalized()
        e2 = ax.cross(e1)
        n = 30
        v, f = [], []
        for k in range(n):
            a = 2 * math.pi * k / n
            for r, tw, w in ((.150, .35, .085), (.31, .75, .095), (.463, 1.05, .10)):
                rad = e1 * math.cos(a) + e2 * math.sin(a)
                tan = ax.cross(rad)
                d = (ax * math.cos(tw) + tan * math.sin(tw)) * w * .5
                q = c + ax * .58 + rad * r
                v += [q - d, q + d]
            i = k * 6
            f += [(i, i + 1, i + 3, i + 2), (i + 2, i + 3, i + 5, i + 4), (i + 2, i + 3, i + 1, i), (i + 4, i + 5, i + 3, i + 2)]
        b.add(fan, S.mesh_object("blades", v, f, m["blade"], False))
        # the pylon to the fuselage
        P = [(9.98, .60, .70, 2.76, 2.82), (10.15, .50, .80, 2.60, 2.95), (10.6, .42, .90, 2.50, 3.00), (11.6, .36, .90, 2.46, 2.96), (12.5, .30, .90, 2.46, 2.86), (13.0, .30, .74, 2.47, 2.76), (13.4, .30, .56, 2.50, 2.68), (13.72, .30, .43, 2.54, 2.60)]
        b.add("nac", shell("A10_EnginePylon", [(x, sd * s0, sd * s1, y0, y1) for x, s0, s1, y0, y1 in P], m["olive"], .12))
        # drain mast and latches under the cowl, cooling scoop
        p = c + ax * 1.7
        b.add("nac", S.box("drain", (p.x, p.y, p.z - .80), (.02, .12, .12), m["steel_d"]))
        for t in (.75, 1.25, 1.75, 2.2):
            q = c + ax * t
            b.add("nac", S.box("latch", (q.x, q.y, q.z - .752), (.10, .05, .02), m["steel_d"], bevel=.005))
        b.add("nac", S.box("scoop", (c.x + sd * .56, (c + ax * 2.55).y, (c + ax * 2.55).z + .50), (.10, .30, .10), m["steel_d"], rot=(0, sd * math.radians(45), 0), bevel=.03))


def swirl(b, node, c, ax, mat):
    """The painted spiral on the spinner that shows the fan is turning."""
    pr = [(.012, .302), (.03, .307), (.05, .315), (.072, .334), (.095, .36), (.117, .398), (.135, .44), (.149, .487), (.160, .53)]
    e1 = ax.orthogonal().normalized()
    e2 = ax.cross(e1)
    v = []
    for i, (r, t) in enumerate(pr):
        for w in (0, .35):
            a = i * .42 + w
            v.append(c + ax * (t - .003) + (e1 * math.cos(a) + e2 * math.sin(a)) * (r + .003))
    f = [(i * 2, i * 2 + 1, i * 2 + 3, i * 2 + 2) for i in range(len(pr) - 1)]
    ob = S.mesh_object("swirl", v, f, mat, True)
    import bmesh
    bm = bmesh.new(); bm.from_mesh(ob.data)
    for q in bm.faces:
        if q.normal.dot(q.calc_center_median() - (c + ax * .5)) < 0:
            q.normal_flip()
    bm.to_mesh(ob.data); bm.free()
    b.add(node, ob)


# --- landing gear --------------------------------------------------------------------------------------------
POD = K.Loft([(5.93, 1.47, 1.50, 1.54, .03, 2, 2), (5.96, 1.41, 1.50, 1.60, .11, 2, 2), (6.03, 1.35, 1.50, 1.67, .175, 2, 2.3), (6.18, 1.29, 1.50, 1.76, .24, 2, 2.6), (6.45, 1.24, 1.52, 1.90, .30, 2, 3), (6.9, 1.205, 1.56, 2.06, .34, 2.1, 3.4), (7.25, 1.20, 1.60, 2.18, .35, 2.1, 3.5), (7.55, 1.23, 1.62, 2.12, .345, 2.1, 3.4),
              (8.0, 1.29, 1.62, 1.95, .33, 2, 3.2), (8.6, 1.41, 1.68, 1.9, .29, 2, 3), (9.1, 1.52, 1.72, 1.86, .22, 2, 2.6), (9.5, 1.62, 1.74, 1.83, .13, 2, 2.2), (9.8, 1.71, 1.75, 1.80, .03, 2, 2)])
POD_S = 2.60
POD_X = [5.93, 5.943, 5.96, 5.99, 6.03, 6.09, 6.18, 6.31, 6.45, 6.67, 6.9, 7.08, 7.25, 7.4, 7.55, 7.77, 8.0, 8.3, 8.6, 8.85, 9.1, 9.3, 9.5, 9.65, 9.8]


def build_gear(b):
    m = b.m
    # main gear pods, open underneath where the wheel sits half outside
    for sd, nm in ((1, "R"), (-1, "L")):
        pod = K.skin("A10_Pod", F, POD, POD_X, 14, m["skin"])
        pod.data.transform(Matrix.Translation((POD_S * 1.0, 0, 0)))
        K.boolean(pod, cut_box(MWELL[0], MWELL[1], .9, 1.86, 2.545, 2.905, m["well"]))
        K.boolean(pod, cut_box(MWELL[1] - .02, 8.93, .9, 1.80, 2.41, 2.63, m["well"]))
        pod = pod if sd > 0 else K.mirrored(pod)
        b.add("pod_" + nm, pod)
        # flare boxes at the back of the pod
        for x in (8.98, 9.22):
            b.add("pod_" + nm, dispenser(b, x, POD.sec(x)[0] - .0, sd * POD_S, .20, .13, -12))
        main_leg(b, sd, nm)
        b.hinges["gear_" + nm] = [D(8.73, 1.62, sd * 2.4), D(8.73, 1.62, sd * 2.4) + Vector((1, 0, 0))]
    nose_leg(b)
    b.hinges["gear_N"] = [D(3.20, 1.72, .2), D(3.20, 1.72, .2) + Vector((1, 0, 0))]


def dispenser(b, x, y, s, lx, ls, tilt=0.0):
    """An ALE-40 box: a plate of square cartridge mouths."""
    m = b.m
    o = [box("disp", (x, y + .02, s), (lx, .05, ls), m["steel_d"], .006, tilt)]
    for i in range(5):
        for j in range(3):
            o.append(box("cart", (x + (i - 2) * lx * .185, y - .006, s + (j - 1) * ls * .29), (lx * .14, .006, ls * .22), m["black"], 0, tilt))
    for q in o[1:]:
        q.location.z += math.tan(math.radians(tilt)) * (q.location.y - D(x, 0).y)
    return S.join("disp", o)


def wheel(name, r, w, m, spokes):
    """A tyre with grooves and a proper rim: bolts, hub cap, brake side."""
    t = K.lathe(name, [(r * .56, -w * .36), (r * .74, -w * .49), (r * .90, -w * .47), (r * .975, -w * .36), (r * .995, -w * .16), (r * .975, -w * .15), (r * .975, -w * .10), (r * 1.0, -w * .09), (r * 1.0, w * .09), (r * .975, w * .10), (r * .975, w * .15), (r * .995, w * .16), (r * .975, w * .36), (r * .90, w * .47), (r * .74, w * .49), (r * .56, w * .36)],
                (0, 0, 0), (1, 0, 0), m["tyre"], 34, caps=False)
    h = K.lathe(name + "h", [(.001, -w * .34), (r * .17, -w * .34), (r * .19, -w * .22), (r * .40, -w * .18), (r * .50, -w * .37), (r * .575, -w * .39), (r * .575, w * .39), (r * .50, w * .37), (r * .40, w * .18), (r * .19, w * .22), (r * .17, w * .34), (.001, w * .34)],
                (0, 0, 0), (1, 0, 0), m["rim"], 26, caps=False)
    parts = [t, h]
    for k in range(spokes):
        a = 2 * math.pi * k / spokes
        for sg in (-1, 1):
            parts.append(K.lathe("bolt", [(r * .045, 0), (r * .045, w * .03), (.001, w * .035)] if sg > 0 else [(.001, -w * .035), (r * .045, -w * .03), (r * .045, 0)], (sg * w * .20, math.cos(a) * r * .30, math.sin(a) * r * .30), (1, 0, 0), m["black"], 6, caps=False))
    return S.join(name, parts)


def main_leg(b, sd, nm):
    m = b.m
    x, y, s = MG
    k = "leg_" + nm
    st = 2.52
    T = lambda n, p, r, mt="gear", seg=10, radii=None: b.add(k, tube(n, [(q[0], q[1], sd * q[2]) for q in p], r, m[mt], seg, radii))      # noqa: E731
    T("cyl", [(x, 1.66, st), (x, .98, st)], .075, seg=14)
    T("cylring", [(x, 1.02, st), (x, .94, st)], .086, seg=14)
    T("piston", [(x, .98, st), (x, .46, st)], .048, "chrome", 12)
    T("foot", [(x, .56, st), (x, .36, st)], .062, seg=12)
    T("axle", [(x, y, st - .03), (x, y, s + .12)], .042, "steel", 10)
    T("trunnion", [(x, 1.62, st - .13), (x, 1.62, st + .13)], .06, seg=12)
    T("drag", [(x + .06, 1.05, st), (x + .30, 1.50, st)], .032)                    # drag brace behind
    T("dragact", [(x + .19, 1.30, st), (x + .30, 1.50, st)], .045, "steel_d")
    # torque links behind the leg
    for z0, z1 in ((.98, .76), (.55, .76)):
        b.add(k, K.prism_side("link", F, [(x + .06, z0 + .03), (x + .06, z0 - .03), (x + .235, z1 - .014), (x + .235, z1 + .014)], sd * (st - .028), sd * (st + .028), m["gear"]))
    T("linkpin", [(x + .23, .76, st - .045), (x + .23, .76, st + .045)], .018, "steel", 8)
    T("hose", [(x - .07, 1.5, st - .05), (x - .10, 1.1, st - .06), (x - .10, .75, st - .06), (x - .02, .46, st - .05)], .010, "rubber", 6)
    T("hose2", [(x - .06, 1.5, st + .05), (x - .09, 1.05, st + .05), (x - .11, .8, st + .03), (x - .02, .5, st + .06)], .008, "rubber", 6)
    b.add(k, K.lathe("brake", [(.05, -.07), (.17, -.07), (.17, .01), (.05, .01)], D(x, y, sd * (s - .10)), (1 if sd > 0 else -1, 0, 0), m["steel_d"], 20, caps=False))
    b.add(k, box("legdoor", (x - .16, 1.24, sd * st), (.014, .60, .20), m["olive"], .004))       # the small door carried by the leg
    b.add(k, box("dooroff", (x - .11, 1.25, sd * st), (.10, .03, .03), m["steel_d"]))
    w = wheel("mw", .415, .28, m, 9)
    w.location = D(x, y, sd * s)
    b.add("wheel_" + nm, w)


def nose_leg(b):
    m = b.m
    x, y, s = NG
    k = "leg_N"
    st = s
    T = lambda n, p, r, mt="gear", seg=10, radii=None: b.add(k, tube(n, p, r, m[mt], seg, radii))      # noqa: E731
    T("cyl", [(x, 1.76, st), (x, 1.02, st)], .066, seg=14)
    T("collar", [(x, 1.12, st), (x, 1.00, st)], .080, seg=14)
    T("piston", [(x, 1.02, st), (x, .70, st)], .042, "chrome", 12)
    # half a fork: one arm, on the starboard side of the wheel
    b.add(k, box("crown", (x, .665, st + .055), (.12, .10, .22), m["gear"], .025))
    b.add(k, K.prism_side("fork", F, [(x - .055, .70), (x + .055, .70), (x + .060, .52), (x + .040, y - .05), (x - .040, y - .05), (x - .050, .50)], st + .118, st + .160, m["gear"]))
    T("axle", [(x, y, st - .06), (x, y, st + .175)], .028, "steel")
    T("trunnion", [(x, 1.72, st - .12), (x, 1.72, st + .12)], .05, seg=12)
    T("drag", [(x + .05, 1.10, st), (x + .28, 1.60, st)], .028)
    for q in (-1, 1):                                                          # steering jacks on the collar
        T("steer", [(x - .06, 1.13, st + q * .07), (x + .14, 1.13, st + q * .07)], .026, "steel_d")
    for z0, z1 in ((1.02, .86), (.70, .86)):
        b.add(k, K.prism_side("link", F, [(x + .05, z0 + .025), (x + .05, z0 - .025), (x + .20, z1 - .012), (x + .20, z1 + .012)], st - .025, st + .025, m["gear"]))
    # landing light above, taxi light below
    for yy, r in ((1.33, .075), (.90, .062)):
        c = D(x - .13, yy, st)
        b.add(k, K.lathe("lampcan", [(r * .4, .10), (r * .95, .05), (r, .0), (r * .93, -.006)][::-1], c, F.dir(1, 0), m["steel_d"], 18, caps=False))
        b.add(k, K.lathe("lens", [(.001, -.012), (r * .5, -.010), (r * .93, -.002)], c, F.dir(1, 0), m["lamp"], 18, caps=False))
        b.add(k, box("lampbr", (x - .06, yy, st), (.10, .035, .05), m["steel_d"]))
    T("hose", [(x + .03, 1.6, st + .07), (x + .07, 1.2, st + .10), (x + .06, .9, st + .08)], .009, "rubber", 6)
    w = wheel("nw", .285, .185, m, 6)
    w.location = D(x, y, s)
    b.add("wheel_N", w)
    # doors: a long one hinged on the inboard edge ahead, a narrow one on the leg
    nose_door(b)
    # the plate behind the leg, wide above and narrow below
    out = [(x + .02, 1.56), (x + .36, 1.56), (x + .33, 1.26), (x + .15, 1.03), (x + .11, .78), (x + .03, .78)]
    b.add(k, K.prism_side("legdoor", F, out, st + .158, st + .170, m["olive"]))
    b.add(k, K.prism_side("legdoorin", F, [(p + (.012 if p < x + .1 else -.012), q + (.012 if q < 1 else -.012)) for p, q in out], st + .150, st + .159, m["white_g"]))
    for q in (1.40, 1.12):
        b.add(k, box("dooroff", (x + .045, q, st + .11), (.03, .03, .10), m["steel_d"]))


def nose_door(b):
    """The nose wheel's one door: the piece of belly that covers the well, hinged along the starboard edge and hanging open."""
    m = b.m
    s0, s1 = .186, .512

    def belly(x, s):
        yb, yc, yt, w, nt, nb = BODY.sec(x)
        return yc - (yc - yb) * (1 - min(s / w, 1) ** nb) ** (1 / nb)
    xs = [1.46 + (2.98 - 1.46) * i / 9 for i in range(10)]
    an = math.radians(80)
    faces = {}
    for nm, off in (("ndoor", 0.0), ("ndoorin", .020)):
        rows = []
        for x in xs:
            hy = belly(x, s1)
            row = []
            for j in range(8):
                s = s1 + (s0 - s1) * j / 7
                ds, dy = s - s1, belly(x, s) + off - hy
                row.append(D(x, hy - .012 + ds * math.sin(an) + dy * math.cos(an), s1 + .006 + ds * math.cos(an) - dy * math.sin(an)))
            rows.append(row)
        faces[nm] = rows
    n = 8
    for nm, mt in (("ndoor", m["olive"]), ("ndoorin", m["white_g"])):
        fs = [(i * n + j, (i + 1) * n + j, (i + 1) * n + j + 1, i * n + j + 1) for i in range(9) for j in range(7)]
        if nm == "ndoorin":
            fs = [f[::-1] for f in fs]
        o = S.mesh_object(nm, [v for r in faces[nm] for v in r], fs, mt, True)
        b.add("noseg_door", o)
    ring = lambda r: [q for q in r[0]] + [q[-1] for q in r[1:]] + r[-1][-2::-1] + [q[0] for q in r[-2:0:-1]]      # noqa: E731
    e0, e1 = ring(faces["ndoor"]), ring(faces["ndoorin"])
    k = len(e0)
    rim = S.mesh_object("ndoorrim", e0 + e1, [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)], m["olive"], False)
    S.fix_normals(rim)
    b.add("noseg_door", rim)
    for x in (1.62, 2.15, 2.72):                                # hinge arms at the top edge
        b.add("noseg_door", box("ndhinge", (x, belly(x, s1) + .004, s1 - .005), (.045, .045, .030), m["steel_d"], .006))
    b.hinges["noseg_door"] = [D(xs[0], belly(xs[0], s1), s1), D(xs[-1], belly(xs[-1], s1), s1)]


# --- the small things ---------------------------------------------------------------------------------------
def blade(b, node, x, y, s, h, c0, c1, sweep, up=1):
    """A blade antenna standing on the skin (up 1) or hanging from it (-1)."""
    pts = [(x, y - .02 * up), (x + c0, y - .02 * up), (x + sweep + c1, y + h * up), (x + sweep, y + h * up)]
    b.add(node, K.prism_side("blade", F, pts, s - .009, s + .009, b.m["olive"]))


def build_small(b):
    m = b.m
    top = lambda x: BODY.sec(x)[2]                 # noqa: E731
    bot = lambda x: BODY.sec(x)[0]                 # noqa: E731
    blade(b, "hull", 6.80, top(6.8), 0, .24, .20, .12, .05)                      # UHF/TACAN
    blade(b, "hull", 4.45, bot(4.45), 0, .19, .10, .05, .02, -1)
    blade(b, "hull", 12.26, bot(12.3), 0, .44, .30, .20, .05, -1)
    blade(b, "hull", 12.62, bot(12.6), .16, .22, .12, .05, .08, -1)
    blade(b, "hull", 12.96, bot(13.0), 0, .46, .20, .06, .32, -1)
    b.add("hull", K.lathe("beacon", [(.045, 0), (.045, .02), (.036, .05), (.015, .068), (.001, .07)], D(5.76, top(5.76) - .004, 0), (0, 0, 1), m["lamp"], 14, caps=False))
    b.add("hull", K.lathe("beacon2", [(.001, .07), (.036, .05), (.045, .02), (.045, 0)][::-1], D(11.4, bot(11.4) + .004, 0), (0, 0, -1), m["lamp"], 14, caps=False))
    for x in (7.93, 9.86):
        b.add("hull", K.lathe("cap", [(.10, 0), (.10, .006), (.09, .008), (.001, .008)], D(x, top(x) - .002, 0), (0, 0, 1), m["steel_d"], 20, caps=False))
    # air scoops of the environmental system along the spine sides
    for sd in (-1, 1):
        for x, y in ((4.95, 3.0), (6.20, 2.93)):
            h = BODY.half(x + .1, y)
            b.add("hull", shell("scoop", [(x, sd * (h - .03), sd * (h + .035), y - .05, y + .05), (x + .10, sd * (h - .03), sd * (h + .04), y - .055, y + .055), (x + .25, sd * (h - .03), sd * (h + .002), y - .03, y + .03)], m["olive"], .03))
            b.add("hull", box("scoopm", (x - .001, y, sd * (h + .008)), (.004, .07, .035), m["black"]))
        # formation light strips
        for x, y, l in ((1.32, 2.23, .36), (10.35, 2.12, .50)):
            b.add("hull", patch("strip", x - l / 2, x + l / 2, y - .025, y + .025, sd, BODY.half, m["formation"], .004))
        b.add("hull", K.lathe("rwr", [(.050, 0), (.048, .03), (.034, .055), (.001, .065)], D(.62, 1.95, sd * (BODY.half(.62, 1.95) - .015)), F.dir(-.55, .0, sd * .83), m["black"], 14, caps=False))
        b.add("hull", K.lathe("rwr2", [(.050, 0), (.048, .03), (.034, .055), (.001, .065)], D(15.62, 2.28, sd * (BODY.half(15.62, 2.28) - .015)), F.dir(.45, .0, sd * .89), m["black"], 14, caps=False))
        # angle of attack vanes and static plates
        h = BODY.half(1.18, 2.10)
        b.add("hull", tube("vane", [(1.18, 2.10, sd * (h - .01)), (1.18, 2.10, sd * (h + .05))], .012, m["steel"], 8))
        b.add("hull", box("vane2", (1.24, 2.10, sd * (h + .035)), (.14, .035, .006), m["steel"]))
    # APU exhaust on the port side under the engine, and its fairing
    b.add("hull", K.lathe("apu", [(.055, -.10), (.068, .0), (.072, .03), (.060, .03), (.055, -.08), (.001, -.09)], D(11.55, 2.05, -(BODY.half(11.55, 2.05) - .01)), F.dir(.25, 0, -.97), m["exhaust"], 18, caps=False))
    # Pave Penny laser spot tracker on its pylon at the starboard cheek
    h = .69
    b.add("hull", K.prism_side("pppylon", F, [(2.02, 1.98), (2.34, 1.98), (2.32, 1.36), (2.06, 1.36)], h - .03, h + .035, m["olive"]))
    b.add("hull", K.lathe("pave", [(.001, -.42), (.055, -.415), (.075, -.38), (.080, -.30), (.080, .30), (.070, .38), (.035, .43), (.001, .44)], D(2.22, 1.29, h), F.dir(1, 0), m["pod_c"], 20, caps=False))
    b.add("hull", K.lathe("pavel", [(.001, -.424), (.050, -.419)], D(2.22, 1.29, h), F.dir(1, 0), m["lens"], 16, caps=False))
    # pitot-like total temperature probe, tie-down rings, tail bumper
    b.add("hull", tube("ring", [(3.9, bot(3.9) + .01, .3), (3.9, bot(3.9) - .035, .3), (3.96, bot(3.9) - .035, .3), (3.96, bot(3.9) + .01, .3)], .008, m["steel_d"], 6))
    # the boarding ladder and its bay (port side): folded away it fills the bay
    lad = []
    p0, p1 = (3.80, 1.60, -.60), (3.62, .50, -.86)
    for off in (-.12, .12):
        lad.append(tube("rail", [(p0[0] + off, p0[1], p0[2]), (p1[0] + off, p1[1], p1[2])], .016, m["steel"], 8))
    for i in range(5):
        t = .12 + i * .20
        q = [p0[c] + (p1[c] - p0[c]) * t for c in range(3)]
        lad.append(tube("rung", [(q[0] - .125, q[1], q[2]), (q[0] + .125, q[1], q[2])], .014, m["steel"], 8))
    b.add("ladder", *lad)
    b.add("ladder", box("laddoor", (3.71, 1.60, -.80), (.34, .02, .26), m["olive"], .006, 0))
    # cannon gas vents under the nose
    for sd in (-1, 1):
        b.add("hull", box("vent", (1.95, 1.66, sd * (BODY.half(1.95, 1.66) + .0)), (.28, .05, .02), m["black"]))


# --- inside, as seen through the canopy --------------------------------------------------------------------
def build_pit(b):
    """A light stand-in for the cockpit, only for looking at from outside: panel, consoles, seat and pilot."""
    m = b.m
    P = lambda n, c, sz, mt, bv=0.0, tl=0.0: b.add("pit", box(n, c, sz, m[mt], bv, tl))      # noqa: E731
    P("hood", (2.52, 2.98, 0), (.50, .05, .66), "coam", .02, -4)
    P("panel", (2.70, 2.76, 0), (.03, .40, .70), "pdark", .004, -4)
    for i, (y, s, r) in enumerate(((2.86, -.13, .042), (2.86, .13, .042), (2.80, 0, .055), (2.68, 0, .055), (2.74, -.13, .042), (2.74, .13, .042), (2.86, -.23, .03), (2.74, .22, .032), (2.66, .22, .032), (2.66, .29, .032), (2.74, .29, .032))):
        b.add("pit", K.lathe("dial", [(r * 1.1, 0), (r * 1.05, .010), (.001, .010)], D(2.714, y, s), F.dir(1, 0), m["dial"], 14, caps=False))
    P("tv", (2.70, 2.86, .24), (.045, .17, .17), "steel_d", .006, -4)
    for s in (-1, 1):
        P("console", (3.35, 2.42, s * .37), (1.15, .22, .24), "pdark", .006)
        for i in range(7):
            P("cplate", (2.92 + i * .15, 2.535, s * .37), (.13, .006, .21), "pgrey" if i % 3 == 0 else "pdark")
    b.add("pit", tube("throttle", [(3.1, 2.54, -.36), (3.12, 2.70, -.32), (3.14, 2.875, -.27)], .016, m["black"], 8))
    b.add("pit", tube("stick", [(3.14, 2.25, 0), (3.09, 2.66, 0), (3.075, 2.82, 0), (3.095, 2.965, 0)], .018, m["black"], 8, [.018, .018, .021, .022]))
    b.add("pit", box("hudb", (2.62, 3.04, 0), (.20, .07, .15), m["black"], .01), box("hudg", (2.66, 3.17, 0), (.006, .19, .15), m["hudglass"], 0, 28))
    for s in (-1, 1):
        b.add("pit", box("huda", (2.66, 3.12, s * .078), (.03, .18, .006), m["black"], 0, 20))
    # ACES II seat: on its own, because the real one (tools/ejection) takes its place in the player's aircraft
    Q = lambda n, c, sz, mt, bv=0.0, tl=0.0: b.add("seat", box(n, c, sz, m[mt], bv, tl))      # noqa: E731
    Q("pan", (3.55, 2.42, 0), (.48, .20, .44), "seat", .02); Q("cushion", (3.50, 2.54, 0), (.40, .06, .38), "webbing", .02)
    Q("back", (3.86, 2.83, 0), (.10, .72, .42), "seat", .02, 13); Q("bcush", (3.79, 2.80, 0), (.05, .55, .34), "webbing", .02, 13)
    Q("head", (3.93, 3.30, 0), (.12, .24, .26), "coam", .03, 13); Q("rails", (4.02, 2.85, 0), (.08, .95, .30), "steel_d", .01, 13)
    for s in (-1, 1):
        Q("pillar", (3.90, 3.22, s * .17), (.07, .34, .05), "seat", .01, 13)
        Q("handle", (3.36, 2.60, s * .225), (.10, .10, .02), "yellow", .008)
    pilot(b)
    # deck behind the seat
    P = lambda n, c, sz, mt, bv=0.0, tl=0.0: b.add("hull", box(n, c, sz, m[mt], bv, tl))      # noqa: E731
    P("deck", (4.52, 3.06, 0), (.75, .03, .50), "coam", .0, 9)
    P("actuator", (4.45, 3.16, 0), (.5, .06, .07), "steel_d", .01, 9)


def pilot(b):
    m = b.m
    A = lambda *o: b.add("pilot", *o)                   # noqa: E731
    U = lambda n, c, r, mt, sc=(1, 1, 1), sg=14: A(S.uv_sphere(n, D(*c), r, sg, 9, m[mt], sc))           # noqa: E731
    T = lambda n, p, r, mt, rad=None: A(tube(n, p, r, m[mt], 9, rad))        # noqa: E731
    T("torso", [(3.62, 2.52, 0), (3.66, 2.75, 0), (3.71, 2.98, 0), (3.72, 3.06, 0)], .16, "suit", [.165, .165, .17, .09])
    A(box("vest", (3.60, 2.86, 0), (.24, .30, .31), m["vest"], .05, 13))
    A(box("harness", (3.50, 2.90, .07), (.03, .34, .035), m["webbing"], .004, 13), box("harness", (3.50, 2.90, -.07), (.03, .34, .035), m["webbing"], .004, 13))
    U("helmet", (3.70, 3.235, 0), .130, "helmet", (.92, 1.06, 1.02), 18)
    U("visor", (3.640, 3.262, 0), .121, "visor", (.93, .92, .60), 16)
    T("mask", [(3.60, 3.17, 0), (3.555, 3.145, 0)], .05, "black", [.058, .042])
    T("maskhose", [(3.56, 3.12, 0), (3.54, 3.0, .03), (3.52, 2.88, .10), (3.55, 2.74, .16)], .018, "rubber")
    for s in (-1, 1):
        T("thigh", [(3.60, 2.60, s * .10), (3.22, 2.68, s * .14)], .085, "suit", [.095, .07])
        T("shin", [(3.22, 2.68, s * .14), (2.98, 2.32, s * .15)], .06, "suit", [.068, .05])
        T("uarm", [(3.70, 2.98, s * .19), (3.60, 2.74, s * .27)], .055, "suit", [.065, .05])
        h = (3.17, 2.70, .02) if s > 0 else (3.14, 2.64, -.34)
        T("farm", [(3.60, 2.74, s * .27), h], .045, "suit", [.05, .036])
        U("glove", h, .045, "glove", (1, 1.1, 1), 10)

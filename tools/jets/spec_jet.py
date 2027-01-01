"""Builds a jet from a table of measurements (F-15C, Tornado, RF-4C, MiG-29, Su-24M, Su-17M4R): each of those modules
holds only what was read off its drawing, its colours and its own small parts. The computer and the player fly them.

The table `q` (x metres aft of the nose, y metres up, s metres to starboard):
  body, hump    lofts: (x, bottom, widest y, top, half width, n top, n bottom); the hump is canopy and spine
  trunk         the engine trunks beside the fuselage: the same and the s of their middle; rake: how far the lower lip
                stands behind the upper one, fade: how far back the skin still leans
  glass         [(x from, x to)], the windscreen first; crew: eyes (x, y, s)
  wings         {name: [(s, leading x, trailing x, y, thickness)]}; stab the same; fin [(y, leading x, trailing x, s, thickness)]
  nozzles       [(x, y, s, radius, radius at the end, length)], the port one is mirrored
  moves         what moves (moving.py): flap, aileron (wing, s from, s to, part of the chord where the hinge is, or (that at s from, that at s to)); stab: the
                part of its root chord where the tailplane turns; roll: the tailplanes help to roll; rudder (y from, y to,
                part of the chord, or (lower, upper)); sweep (wing, pivot x, s, degrees forward to landing, degrees back to full sweep)
  brakes        [(where, x from the hinge, x to, s or y from, to, degrees)], where: over, under, side, wing
  opens         the canopy: what lies behind the windscreen turns about a hinge (x, y, degrees), clip Canopy_Open;
                a list of hinges: every canopy has its own, and the metal between them stays
                dict(a=(x, y, s), b=(x, y, s), deg=...): one that turns sideways about the line from a to b
  lids          which panes (numbers in glass) open, when it is not all behind the windscreen
  panes         {number in glass: [(corner radius, [(x, t) ...]) ...]}: that part is a metal shell with these openings cut in it
                (framed()); round: from where the flat front bends into the arch behind it; rivets: steps of the screws
  scope         x of the periscope's foot on the canopy of a MiG
  split         two seats side by side: (half width of the windscreen's post, of the beam over the seats); the canopy is two
                halves either side of a fixed beam, nodes _CanopyL and _CanopyR, both moved by the clip Canopy_Open
  swivel        (x, y, s, parts(maker, s)): the pylon under the outer wing that turns against the sweep; swivel_load (kind, nose x, y)
  well          how far aft the cockpit is cut out of the hull, when that is farther than the glass goes
  room          the cockpit below the sills is wider than between them: (x from, x to, half width, y of its ceiling), or a list of such rooms
  frame_in      the canopy frame's colour towards the pilot (linear), else dull black
  walls_in      the same for the cockpit's walls where they are cut out of the hull
  office        the plain cockpit, see office.py"""
import math
import os

import jet_lib as L
import moving as M
from jet_lib import Image, K, Matrix, P, S, Vector, W, bpy, np
from office import COCKPITS, Office


def swung(lead, trail, pivot, deg, root, y, th, tip=.18):
    """The sections of a swinging wing turned aft by `deg` from the position it was measured in: lead and trail are its
    edges [(x, s) inner, (x, s) outer], y and th at the inner and outer end."""
    a = math.radians(deg)

    def turn(p):
        dx, ds = p[0] - pivot[0], p[1] - pivot[1]
        return pivot[0] + dx * math.cos(a) + ds * math.sin(a), pivot[1] - dx * math.sin(a) + ds * math.cos(a)
    (l0, l1), (t0, t1) = [[turn(p) for p in e] for e in (lead, trail)]
    at = lambda e0, e1, s: e0[0] + (e1[0] - e0[0]) * (s - e0[1]) / (e1[1] - e0[1])          # noqa: E731
    far = max(l1[1], t1[1])
    out = []
    for s in [root + (t1[1] - root) * i / 3 for i in range(4)] + [t1[1] + (l1[1] - t1[1]) * f for f in (.5, .92, 1)]:
        k = (s - root) / (far - root)
        le, te = at(l0, l1, s), at(t0, t1, s)
        if s > t1[1]:                             # across the slanted tip
            te = t1[0] + (l1[0] - t1[0]) * (s - t1[1]) / (l1[1] - t1[1])
        te = max(te, le + .06)
        t = th[0] + (th[1] - th[0]) * k
        out.append((s, le + (tip * .4 if s == l1[1] else 0), te, y[0] + (y[1] - y[0]) * k, t if s <= t1[1] else t * max(.25, 1 - .7 * (s - t1[1]) / (l1[1] - t1[1]))))
    return out


class Trunk:
    """An engine trunk: a loft round its own middle line, which wanders in s."""

    def __init__(self, st, rake, fade):
        self.loft = K.Loft([r[:7] for r in st])
        self.cs = K.pchip([r[0] for r in st], [r[7] for r in st])
        self.x0, self.x1, self.rake, self.fade = st[0][0], st[-1][0], rake, fade
        self.b, _, self.t = self.loft.sec(self.x0)[:3]

    def lean(self, x, y):
        k = min(max(1 - (x - self.x0) / self.fade, 0), 1)
        return x + self.rake * k * min(max((self.t - y) / (self.t - self.b), 0), 1)

    def out(self, x, y):
        return self.cs(x) + self.loft.half(x, y)

    def under(self, x, s):
        yb, yc, _, w, _, nb = self.loft.sec(x)
        return yc - (yc - yb) * max(1 - min(abs(s - self.cs(x)) / w, 1) ** nb, 0) ** (1 / nb)


class Maker:
    def __init__(self, q):
        self.q, self.n = q, q["name"]
        self.J = L.Jet(self.n, K.Frame(q["x0"], q["ground"], 0.0))
        self.D, self.F, self.tube, self.box, self.shell = self.J.D, self.J.F, self.J.tube, self.J.box, self.J.shell
        self.body, self.hump = K.Loft(q["body"]), K.Loft(q["hump"])
        self.trunk = Trunk(q["trunk"], q.get("rake", 0), q.get("fade", 1)) if "trunk" in q else None
        self.main = next(iter(q["wings"].values()))[-1:]
        self.Z = L.Blotches(q["paint"], q.get("seed", 5), q.get("cell", 2.4))
        self.length = max(q["body"][-1][0], max(r[2] for r in q["fin"]), max(r[2] for r in q["stab"]))
        self.b = None
        self.office = Office(self, q["office"])

    # --- measuring ------------------------------------------------------------------------------------------------
    @staticmethod
    def stations(st, step):
        xs = [r[0] for r in st]
        out = [xs[0]]
        for a, c in zip(xs, xs[1:]):
            n = max(1, int(math.ceil((c - a) / step)))
            out += [a + (c - a) * i / n for i in range(1, n + 1)]
        return out

    def sill(self, x):
        """Where the glass meets the fuselage: the height of the skin at the hump's half width."""
        _, yc, yt, w, n, _ = self.body.sec(x)
        return yc + (yt - yc) * max(1 - min(self.hump.sec(x)[3] / w, .985) ** n, 0) ** (1 / n) - .004

    def under(self, x, s):
        yb, yc, _, w, _, nb = self.body.sec(x)
        return yc - (yc - yb) * max(1 - min(abs(s) / w, 1) ** nb, 0) ** (1 / nb)

    @staticmethod
    def sect(secs, s):
        for a, c in zip(secs, secs[1:]):
            if a[0] <= s <= c[0] and c[0] > a[0]:
                t = (s - a[0]) / (c[0] - a[0])
                return tuple(a[i] + (c[i] - a[i]) * t for i in range(1, 5))
        return secs[-1][1:] if s > secs[-1][0] else secs[0][1:]

    @staticmethod
    def thick(u, th, n=14):
        """Half the thickness of a wing at the part u of its chord: straight between the points K.foil makes."""
        f = lambda u: 5 * th * (.2969 * math.sqrt(u) - .1260 * u - .3516 * u * u + .2843 * u ** 3 - .1036 * u ** 4)       # noqa: E731
        i = min(int(math.acos(1 - 2 * min(max(u, 0), 1)) / math.pi * n), n - 1)
        a, c = ((1 - math.cos(math.pi * k / n)) / 2 for k in (i, i + 1))
        return f(a) + (f(c) - f(a)) * (min(max(u, 0), 1) - a) / (c - a)

    def wing_at(self, x, s):
        """Leading x, trailing x, y, thickness of whichever wing part lies at (x, s), the outer one first."""
        best = None
        for secs in reversed(list(self.q["wings"].values())):
            if secs[0][0] <= s <= secs[-1][0]:
                w = self.sect(secs, s)
                best = best or w
                if w[0] <= x <= w[1]:
                    return w
        return best

    def wing_y(self, x, s, sg):
        le, te, y, th = self.wing_at(x, s)
        return y + sg * self.thick((x - le) / (te - le), th)

    def fin_out(self, x, y):
        le, te, s, th = self.sect(self.q["fin"], y)
        return s + self.thick((x - le) / (te - le), th, 12)

    # --- fuselage -------------------------------------------------------------------------------------------------------
    def hull(self):
        q, b, m = self.q, self.b, self.b.m
        o = K.skin(self.n + "_Hull", self.F, self.body, self.stations(q["body"], .30), 24, m["skin"])
        x0, x1 = q["glass"][0][0] + .22, q.get("well", q["glass"][-1][1] - .03)
        hw = lambda x: self.hump.sec(x)[3] - .045                  # noqa: E731
        xs = [x0 + (x1 - x0) * i / 6 for i in range(7)]
        lo = min(self.sill(x) for x in xs) - q.get("deep", .62)
        side = lambda sg: [(x, sg * hw(x) * (.6 if x == x0 else 1)) for x in xs]                 # noqa: E731
        self.opening = (xs, [p[1] for p in side(1)])
        inside = self.inside = m["pit"]
        if "walls_in" in q:                               # the cockpit's own paint on the cut, linear colour
            inside = self.inside = m["pit"].copy(); inside.name = self.n + "_WallsIn"
            inside.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*q["walls_in"], 1)
        o = K.boolean(o, K.prism_top("cut", self.F, side(1) + side(-1)[::-1], lo, 4, inside))
        if "room" in q:
            for a, c, w, top in q["room"] if isinstance(q["room"], list) else [q["room"]]:
                o = K.boolean(o, K.prism_top("cutlow", self.F, [(a, -w), (a, w), (c, w), (c, -w)], lo, top, inside))
        for nz in q["nozzles"]:                       # room for the jet pipes in the solid tail
            for sd in ((1, -1) if nz[2] else (1,)):
                if nz[0] - 1 < self.body.x1:
                    r = nz[3] * .97
                    o = K.boolean(o, K.lathe("cut", [(r, 0), (r, 3)], self.D(nz[0] - 1.0, nz[1], nz[2] * sd), self.F.dir(1, q.get("noz_tilt", 0)), m["black"], 24, caps=True))
        if "cone" in q:
            front = self.D(self.body.x0, 0).y
            o = K.drop_faces(o, lambda f, _: all(abs(v.co.y - front) < 1e-4 for v in f.verts))
        b.add("body", o)
        rear = q["glass"][-1][1]
        at = q.get("spine", rear + .3)
        sp = K.skin(self.n + "_Spine", self.F, self.hump, [at] + [x for x in self.stations(q["hump"], .32) if x > at + .02], 18, m["skin"])
        b.add("body", sp)
        a = q["glass"][0][0]                          # the fairing that lifts the skin to the windscreen's foot
        if 0 in q.get("panes", {}):                     # bent up to the flat pane's foot
            x0, rows = self.hump.x0, []
            for i in range(9):
                k = i / 8
                row = []
                for j in range(-20, 21):
                    _, y, w = self.can(a, abs(j) / 20)
                    w1 = math.copysign(w, j) * (.55 + .45 * k ** .7)
                    row.append((x0 + (a + .004 - x0) * k, self.top_at(x0 + (a - x0) * k, w1) + .001 + (y + .003 - self.top_at(a, w)) * k ** 1.7, w1))
                rows.append(row)
            o = self.J.grid(self.n + "_SpineFore", rows, m["skin"])
            if o.data.polygons[0].normal.z < 0:
                o.data.flip_normals()
            b.add("body", o)
        else:
            b.add("body", K.skin(self.n + "_SpineFore", self.F, self.hump, [self.hump.x0 + (a + .012 - self.hump.x0) * i / 4 for i in range(5)], 18, m["skin"]))

    def can(self, x, t, lift=0.0):
        """A point of the glass: t 0 at the crown to 1 at the sill; `flat`: half width of a flat front pane."""
        _, _, yt, w, _, _ = self.hump.sec(x)
        ys = self.sill(x)
        a = t * math.pi / 2
        fl = self.q.get("flat")
        x1 = self.q["glass"][0][1]
        if fl and "panes" in self.q and self.q["panes"].get("round", x1) < x <= x1 + 1e-6:        # the metal behind the flat pane bends into the canopy's arch
            k = (x - self.q["panes"]["round"]) / (x1 - self.q["panes"]["round"])
            k = k * k * (3 - 2 * k)
            s1 = fl * t / .3 if t <= .3 else fl + (w - fl) * ((t - .3) / .7) ** .72
            y1 = yt if t <= .3 else ys + (yt - ys) * (1 - ((t - .3) / .7) ** 1.45)
            return x, y1 + (ys + (yt - ys) * max(math.cos(a), 0) ** .88 - y1) * k + lift * math.cos(a), s1 + (w * math.sin(a) ** .93 - s1) * k + lift * math.sin(a)
        if fl and x <= x1 + 1e-6:
            fl = min(fl, w * .75)
            if t <= .3:
                return x, yt + lift, fl * t / .3
            t = (t - .3) / .7
            return x, ys + (yt - ys) * (1 - t ** 1.45) + lift * (1 - t), fl + (w - fl) * t ** .72 + lift * t
        return x, ys + (yt - ys) * max(math.cos(a), 0) ** .88 + lift * math.cos(a), (w + lift) * math.sin(a) ** .93

    def out_of(self, x, t):
        """Which way the outside lies at a point of the glass, square to it (model)."""
        e = .004
        p = [Vector(self.D(*self.can(x, min(max(k, 0), 1)))) for k in (t - e, t + e)]
        d = p[1] - p[0]
        if t <= e:
            return self.F.dir(0, 1)
        n = Vector((-d.z, 0, d.x)) if d.length > 1e-9 else self.F.dir(0, 1)
        if n.x < -1e-6 or (abs(n.x) <= 1e-6 and n.z < 0):
            n = -n
        return n.normalized()

    def fall(self, x, t):
        """How far t is down the glass, 0 at the crown to 1 at the sill, in height: a raked frame is straight from the side."""
        y0, y1 = self.can(x, 0)[1], self.can(x, 1)[1]
        return min(max((y0 - self.can(x, min(abs(t), 1))[1]) / (y0 - y1), 0), 1)

    def bow(self, x, w, d, n=28, lift=.0):
        """A frame over the glass at x, or raked from (crown, sill), from sill to sill, in one piece: points, outward directions."""
        at = (lambda t: x[0] + (x[1] - x[0]) * self.fall(x[0], t)) if isinstance(x, tuple) else lambda t: x
        half = P_ = [self.D(*self.can(at(k / 60), k / 60, lift)) for k in range(61)]
        half = L.polish.smooth(P_, n)
        whole = [Vector((-p.x, p.y, p.z)) for p in reversed(half[1:])] + half
        k = len(whole)
        out = []
        for i in range(k):
            t = (whole[min(i + 1, k - 1)] - whole[max(i - 1, 0)]).normalized()
            o = Vector((-t.z, 0, t.x))                     # the arch lies across, port to starboard
            out.append(o if o.z > 0 or abs(o.z) < 1e-9 else o)
        return whole, out

    def beside(self, x, s):
        """The t of can() where the glass is s from the middle."""
        return math.asin(min(s / self.hump.sec(x)[3], 1) ** (1 / .93)) / (math.pi / 2)

    def beam(self, xs, half, mats, lift=0.0):
        """The fixed beam along the crown between two canopy halves: a rounded box section, seen from inside too."""
        pts = [Vector(self.D(*self.can(x, 0, lift))) for x in xs]
        n = len(pts)
        outs = []
        for i in range(n):
            t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            outs.append(Vector((0, -t.z, t.y)) if t.y > 0 else Vector((0, t.z, -t.y)))
        return L.polish.strip("frame", pts, outs, 2 * half, .045, mats, .22, 18)

    def wrap(self, a, c):
        """Lays the skin of the canopy between a and c flat, in metres: there(x, t) and back(X, Y, height over the skin);
        t runs from -1 on the port sill over the crown to 1."""
        at = lambda x, u: Vector(self.D(*(lambda p: (p[0], p[1], p[2] * (1 if u >= 0 else -1)))(self.can(x, min(abs(u), 1)))))        # noqa: E731
        xs = [a + (c - a) * k / 40 for k in range(41)]
        run = [0]
        for p, q in zip(xs, xs[1:]):
            run.append(run[-1] + (at(q, 0) - at(p, 0)).length)
        half = [sum((at(x, (k + 1) / 24) - at(x, k / 24)).length for k in range(24)) for x in xs]

        def there(x, t):
            return float(np.interp(x, xs, run)), t * float(np.interp(x, xs, half))

        def back(X, Y, h=0.0):
            x = float(np.interp(X, run, xs))
            u = max(min(Y / float(np.interp(x, xs, half)), 1), -1)
            p = at(x, u)
            e, f = .004, .012
            d1 = at(min(x + e, c), u) - at(max(x - e, a), u)
            u0, u1 = max(u - f, -1), min(u + f, 1)
            n = d1.cross(at(x, u1) - at(x, u0)).normalized()
            if n.dot(p - Vector(self.D(x, self.sill(x) - .25, 0))) < 0:
                n = -n
            return p + n * h
        return there, back

    def framed(self, a, c, panes, mats, on, rivets=.05, half=None):
        """One metal shell from a to c with glazed openings cut in it, the way such a windscreen is built: `panes` are
        (corner radius, [(x, t) ...]), one that touches t 0 lies over the middle, any other is there on both sides.
        a and c can be (crown, sill) for a raked edge, and a pane dict(r, fore=(crown, sill), aft=(crown, sill), t=(top, bottom)),
        its top s metres beside the middle with `s`. `half`: two leaves that end so far from the middle, on `on`_R and `on`_L."""
        from mathutils.geometry import delaunay_2d_cdt
        from shapely import affinity
        from shapely.geometry import Point, Polygon
        from shapely.ops import unary_union
        b, m = self.b, self.b.m
        ea, ec = [e if isinstance(e, tuple) else (e, e) for e in (a, c)]
        a, c = min(ea), max(ec)
        raked = lambda e, t: e[0] + (e[1] - e[0]) * self.fall(e[0], t)        # noqa: E731
        there, back = self.wrap(a, c)
        line = lambda e0, e1, t: [there(e0 + (e1 - e0) * k / 24, t(e0 + (e1 - e0) * k / 24)) for k in range(25)]        # noqa: E731
        if half is None:
            whole = Polygon(line(ea[1], ec[1], lambda x: 1) + [there(raked(ec, t / 24), t / 24) for t in range(23, -24, -1)] + line(ec[1], ea[1], lambda x: -1) + [there(raked(ea, t / 24), t / 24) for t in range(-23, 24)])
        else:
            top = lambda x: self.beside(x, half)               # noqa: E731
            down = lambda x: [top(x) + (1 - top(x)) * k / 24 for k in range(1, 24)]        # noqa: E731
            whole = Polygon(line(ea[1], ec[1], lambda x: 1) + [there(raked(ec, t), t) for t in reversed(down(ec[0]))] + line(ec[0], ea[0], top) + [there(raked(ea, t), t) for t in down(ea[0])])
        whole = whole.buffer(0)

        def level(x, t):
            """t of a flat windscreen's side pane where it bends into the arch: the same way down the glass, so an edge stays straight."""
            sh = self.q["panes"]
            if "ends" not in sh or x <= sh.get("round", 99) or x > self.q["glass"][1][1] or on != "body" or abs(t) <= .3:
                return x, t
            want, ts = ((abs(t) - .3) / .7) ** 1.45, [.2 + .8 * k / 80 for k in range(81)]
            return x, float(np.interp(want, [self.fall(x, v) for v in ts], ts))
        cut = []
        for pane in panes:
            if isinstance(pane, dict):
                r, (f0, f1), (g0, g1), (t0, t1), s0 = pane["r"], pane["fore"], pane["aft"], pane["t"], pane.get("s")
                up = (lambda x: self.beside(x, s0)) if s0 else lambda x: t0        # noqa: E731, B023
                run = lambda e, k0, k1: [(raked(e, k0 + (k1 - k0) * k / 8), k0 + (k1 - k0) * k / 8) for k in range(8)]        # noqa: E731
                xa, xb = raked((f0, f1), up(f0)), raked((g0, g1), up(g0))
                pts = run((f0, f1), t1, up(f0)) + [(xa + (xb - xa) * k / 6, up(xa + (xb - xa) * k / 6)) for k in range(6)] + run((g0, g1), up(g0), t1)
                pts.append((raked((g0, g1), t1), t1))
            else:
                r, pts = pane
            fine = []
            for p, q in zip(pts, pts[1:] + pts[:1]):
                fine += [there(*level(p[0] + (q[0] - p[0]) * k / 6, p[1] + (q[1] - p[1]) * k / 6)) for k in range(6)]
            g = Polygon(fine).buffer(0)
            if min(t for _, t in pts) <= 0:
                g = unary_union([g, affinity.scale(g, 1, -1, origin=(0, 0))]).buffer(.0005)
                g = g.buffer(-r).buffer(r)
                cut.append(g)
            else:
                g = g.buffer(-r).buffer(r)
                cut += [g] if half is not None else [g, affinity.scale(g, 1, -1, origin=(0, 0))]

        def put(on, *parts):
            if half is None:
                b.add(on, *parts)
            else:
                port = [K.mirrored(K.copy(o, o.name + "P")) for o in parts]
                b.add(on + "_R", *parts)
                b.add(on + "_L", *port)

        def tile(g, step, edge):
            rings = []
            for ring in [g.exterior] + list(g.interiors):
                k = max(8, round(ring.length / edge))
                rings.append([ring.interpolate(i / k, normalized=True).coords[0] for i in range(k)])
            v, e = [], []
            for ring in rings:
                o = len(v)
                v += ring
                e += [(o + i, o + (i + 1) % len(ring)) for i in range(len(ring))]
            x0, y0, x1, y1 = g.bounds
            core = g.buffer(-step * .55)
            for i in range(int((x1 - x0) / step) + 1):
                for j in range(int((y1 - y0) / step) + 1):
                    p = (x0 + (i + .5) * step, y0 + (j + .5 * (i % 2)) * step)
                    if core.contains(Point(p)):
                        v.append(p)
            out = delaunay_2d_cdt([Vector(p) for p in v], e, [], 0, 1e-5)
            vs, fs = [tuple(p) for p in out[0]], [tuple(f) for f in out[2]]
            area = lambda f: (vs[f[1]][0] - vs[f[0]][0]) * (vs[f[2]][1] - vs[f[0]][1]) - (vs[f[1]][1] - vs[f[0]][1]) * (vs[f[2]][0] - vs[f[0]][0])        # noqa: E731
            fs = [f for f in fs if abs(area(f)) > 1e-8 and g.contains(Point(sum(vs[i][0] for i in f) / 3, sum(vs[i][1] for i in f) / 3))]
            return vs, fs, rings

        def sheet(name, vs, fs, h, mat, outward):
            p = [back(X, Y, h) for X, Y in vs]
            o = S.mesh_object(name, p, fs, mat, True)
            f = o.data.polygons[len(fs) // 2]
            X, Y = (sum(vs[i][k] for i in fs[len(fs) // 2]) / 3 for k in (0, 1))
            if (f.normal.dot(back(X, Y, .05) - back(X, Y, 0)) > 0) != outward:
                o.data.flip_normals()
            return o
        metal = whole
        for g in cut:
            metal = metal.difference(g)
        for g in getattr(metal, "geoms", [metal]):        # a window as long as the shell leaves a sill on each side
            if g.area > 1e-4:
                vs, fs, _ = tile(g, .042, .020)
                put(on, sheet("shell", vs, fs, .004, mats[0], True), sheet("shellin", vs, fs, -.014, mats[2], False))
        for g in cut:
            rim = g.buffer(.0015).exterior                # its edges lie inside the metal, so no light shows between them
            k = max(20, round(rim.length / .020))
            ring = [rim.interpolate(i / k, normalized=True).coords[0] for i in range(k)]
            v = [back(X, Y, h) for h in (.0034, -.0134) for X, Y in ring]
            f = [(i, (i + 1) % k, k + (i + 1) % k, k + i) for i in range(k)]
            lip = S.mesh_object("lip", v, f, mats[1], True)
            mid = sum((Vector(p) for p in v[:k]), Vector()) / k
            if lip.data.polygons[0].normal.dot(mid - lip.data.polygons[0].center) < 0:        # the rim looks into the opening
                lip.data.flip_normals()
            put(on, lip)
            gs, gf, _ = tile(g.buffer(.004), .07, .035)
            put("glass" if on == "body" else on, sheet("pane", gs, gf, -.005, m["glass"], True))
            if rivets:                                    # the screws that hold the glass
                line = g.buffer(.016).exterior
                k = round(line.length / rivets)
                v, f = [], []
                for i in range(k):
                    X, Y = line.interpolate(i / k, normalized=True).coords[0]
                    if not whole.buffer(-.006).contains(Point(X, Y)):
                        continue
                    q = len(v)
                    v += [back(X + .0045 * math.cos(j * math.pi / 3), Y + .0045 * math.sin(j * math.pi / 3), .0052) for j in range(6)]
                    f.append(tuple(range(q, q + 6)))
                o = S.mesh_object("screw", v, f, m["gunblack"], False)
                if o.data.polygons[0].normal.dot(back(*line.interpolate(0).coords[0], .05) - back(*line.interpolate(0).coords[0], 0)) < 0:
                    o.data.flip_normals()
                put(on, o)

    def periscope(self, x):
        """The TS-27 mirror in its housing on the crown of a MiG's canopy, its foot at x."""
        b, m = self.b, self.b.m
        y = lambda d: self.can(x + d, 0)[1]                # noqa: E731
        b.add("canopy", self.shell("scopebase", [(x + d, -w, w, y(d) - .012, y(d) + h) for d, w, h in ((0, .02, .004), (.05, .055, .015), (.17, .075, .018), (.29, .055, .015), (.35, .02, .004))], m["pod_c"], .02),
              self.shell("scope", [(x + d, -w, w, y(d), y(d) + h) for d, w, h in ((.06, .012, .020), (.13, .030, .050), (.24, .055, .092), (.27, .055, .092))], m["pod_c"], .012),
              self.box("scopeglass", (x + .273, y(.27) + .054, 0), (.004, .055, .085), m["lens"], .002))

    def lid(self, i):
        """The moving part that pane i belongs to, None for one that stays."""
        o = self.q.get("opens")
        if i not in self.q.get("lids", (i,)):
            return None
        return None if i == 0 or not o else "canopy%d" % i if i > 1 and isinstance(o, list) else "canopy"

    def canopy(self):
        q, b, m, can = self.q, self.b, self.b.m, self.can
        PO = L.polish
        gl = q["glass"]
        ts = [0, .15, .3] + [.3 + .7 * i / 14 for i in range(1, 15)]
        tc = [i / 18 for i in range(19)]
        r = q.get("frame", .022)
        fm = m[q.get("frame_mat", "pod_c")]
        end = q.get("spine", gl[-1][1] + .3) + .02
        if "frame_in" in q:                               # painted towards the pilot too, linear colour
            c = m["frame"] = m["frame"].copy()
            c.name = self.n + "_FrameIn"
            c.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*q["frame_in"], 1)
        three = L.frame_mats(m, fm)
        wb = q.get("bow", 2.6 * r)                        # how wide the bows are, fore and aft
        db = 1.5 * r
        D_ = lambda pts: [self.D(*p) for p in pts]             # noqa: E731

        split = q.get("split")
        post = lambda i: split[min(i, 1)] if split else 0          # noqa: E731

        def bow(x, on, w=wb):
            pts, outs = self.bow(x, w, db)
            if split and on == "canopy":
                for sg, nm in ((1, "canopy_R"), (-1, "canopy_L")):
                    k = [i for i, p in enumerate(pts) if p.x * sg > split[1] + .012]
                    p2, o2 = [pts[i] for i in k], [outs[i] for i in k]
                    b.add(nm, PO.strip("frame", p2, o2, w, db, three), PO.screws("screw", p2, o2, .062, db * .70 + .0008, m["gunblack"]))
                return
            b.add(on, PO.strip("frame", pts, outs, w, db, three), PO.screws("screw", pts, outs, .062, db * .70 + .0008, m["gunblack"]))
        shells = q.get("panes", {})

        def glazed(on, e, panes, ends, half=None):
            """One shell between the raked edges e, with the rubber at its ends and a rib under it."""
            self.framed(e[:2], e[2:], panes, three, on, shells.get("rivets", .05), half)
            for k in ends:
                x = (e[0] + .006, e[1] + .006) if k == 0 else (e[2] - .006, e[3] - .006)
                pts, outs = self.bow(x, .02, .02)
                for nm, keep in ((on, None),) if half is None else ((on + "_R", 1), (on + "_L", -1)):
                    w = [i for i, p in enumerate(pts) if keep is None or p.x * keep > half + .004]
                    p2, o2 = [pts[i] for i in w], [outs[i] for i in w]
                    b.add(nm, PO.strip("seal", p2, o2, .016, .014, [m["rubber"]] * 3, .55, 8), PO.strip("rib", p2, o2, shells.get("rib", .045), .030, [m["frame"]] * 3, 0, 10))
        for on, e, panes in shells.get("parts", []):
            glazed(on, e, panes, (0, 1))
        for i, (a, c) in enumerate(gl):
            on = self.lid(i) or "body"
            if i in shells:
                nx = gl[i + 1][0] if i + 1 < len(gl) else c + .006
                e = shells.get("ends", {}).get(i, (a, a, nx - .006, nx - .006))
                glazed(on, e, shells[i], (1,) if i == 0 else (0, 1), split[1] if split and on == "canopy" else None)
                continue
            for x in ((c,) if i == 0 else (a, c)):
                bow(x + (0 if i == 0 and gl[1][0] - c > wb * .8 else -wb * .30 if x == c else wb * .30), on)
        for sd in (0, 1):
            fix = K.mirrored if sd else (lambda o: o)
            sg = -1 if sd else 1
            side = lambda pts: [(x, y, s * sg) for x, y, s in pts]               # noqa: E731, B023

            def rail(pts, outs, w, d, on):
                b.add(on, PO.strip("frame", D_(side(pts)), [Vector((o.x * sg, o.y, o.z)) for o in outs], w, d, three))        # noqa: B023
            for i, (a, c) in enumerate(gl):
                if i in shells:
                    e = shells.get("ends", {}).get(i)
                    if e:
                        a, c = e[1], e[3]
                    if i:                                 # the joint between the canopy's metal and the sill
                        xs = [a + (c - a) * k / 14 for k in range(15)]
                        rail([can(x, 1, .003) for x in xs], [Vector((1, 0, .25)).normalized()] * 15, .010, .008, "body")
                    if i + 1 < len(gl):
                        continue
                    if e:
                        if not sd:
                            self.framed((e[2] + .004, e[3] + .004), end, [], three, "body", 0)
                        continue
                    xs = [c + (end - c) * k / 3 for k in range(4)]
                    b.add("body", fix(self.J.grid("arch", [[can(x, t, .002) for t in tc] for x in xs], fm)), fix(self.J.grid("archin", [[can(x, t, -.012) for t in tc] for x in xs], m["frame"], True)))
                    continue
                flat = i == 0 and q.get("flat")
                tt = ts if flat else tc
                n = max(3, int((c - a) / .13))
                moves = self.lid(i)
                on = ("canopy_L" if sd else "canopy_R") if moves and split else moves or "body"
                edge = lambda x: self.beside(x, post(i) + (.008 if i else -.004))        # noqa: E731, B023
                spread = lambda x: [edge(x) + (1 - edge(x)) * t for t in tt] if split else tt        # noqa: E731, B023
                b.add(on if moves else "glass", fix(self.J.grid("pane", [[can(a + (c - a) * k / n, t) for t in spread(a + (c - a) * k / n)] for k in range(n + 1)], m["glass"])))
                if split and moves:                      # the half's inner edge, beside the beam
                    xs = [a + (c - a) * k / 14 for k in range(15)]
                    rail([can(x, self.beside(x, split[1] + .016), .002) for x in xs], [Vector((.1, 0, 1)).normalized()] * 15, 1.4 * r, 1.4 * r, on)
                xs = [a + (c - a) * k / 14 for k in range(15)]
                rail([can(x, 1, .002) for x in xs], [Vector((1, 0, .25)).normalized()] * 15, 2.0 * r, 1.5 * r, on)
                if flat:                                 # the posts beside the flat pane
                    rail([can(x, .3, .002) for x in xs], [Vector((.62, .35, .70)).normalized()] * 15, 2.1 * r, 1.4 * r, "body")
                nx = gl[i + 1][0] if i + 1 < len(gl) else end
                if nx - c > .02:                      # metal between two panes, or behind the last
                    xs = [c + (nx - c) * k / 3 for k in range(4)]
                    b.add("body" if i + 1 == len(gl) or isinstance(q.get("opens"), list) else on, fix(self.J.grid("arch", [[can(x, t, .002) for t in tc] for x in xs], fm)), fix(self.J.grid("archin", [[can(x, t, -.012) for t in tc] for x in xs], m["frame"], True)))
        if split:
            xs = lambda a, c, n: [a + (c - a) * k / n for k in range(n + 1)]        # noqa: E731
            if 0 in shells:                               # the leaves close on a slim keel under the joint
                b.add("body", self.beam(xs(gl[0][1] - .03, shells["ends"][1][2] + .02, 14), split[1] + .016, three, -.030))
            else:
                b.add("body", self.beam(xs(gl[0][0] + .01, gl[0][1], 14), split[0], three), self.beam(xs(gl[0][1] - .03, gl[-1][1] + .06, 14), split[1], three))
        a = gl[0][0]
        half = [can(a, t) for t in ([i / 24 for i in range(25)])]
        ends = [(p[0], p[1] - h, p[2]) for p, h in ((can(a + .05, 1), .004), (can(a + .12, 1), .02), (can(a + .20, 1), .05))] if split else []       # it bends round into the rails at the sides
        arch = half + ends
        base = PO.smooth(D_([(x, y, -s) for x, y, s in reversed(arch[1:])] + arch), 40)
        b.add("body", PO.strip("frame", base, [self.F.dir(-.5, .85)] * 41, (1.1 if 0 in shells else 2.0) * r, (.7 if 0 in shells else 1.4) * r, three))
        foot = [(x + .004, y, s) for x, y, s in [(x, y, -s) for x, y, s in reversed(half[1:])] + half]            # nothing shows through under it
        down = [[(x, y - d, s) for x, y, s in foot] for d in (0, .07)]
        b.add("body", self.J.grid("foot", down, fm), self.J.grid("foot", down, m["coam"], True))
        # dull black from there to the cockpit's edge, under the glass
        x1, x2 = a + .28, gl[-1][1] - .03
        xs = [a + .012 + (x2 - a - .012) * i / 24 for i in range(25)]
        for sg in (1, -1):                               # and the ledge between the glass and the cockpit's walls
            rows = []
            for x in xs:
                k0, k1 = float(np.interp(x, *self.opening)) - .008, self.hump.sec(x)[3] - .004
                rows.append([(x, self.top_at(x, k0) - .035, sg * k0)] + [(x, self.top_at(x, k) + .006, sg * k) for k in (k0, (k0 + k1) / 2, k1)])      # its inner edge folds down
            b.add("body", self.J.grid("ledge", rows, self.inside if "walls_in" in q else m["coam"], sg < 0))
        xs, ks = [a + .012 + (x1 - a - .012) * i / 6 for i in range(7)], [i / 12 * 2 - 1 for i in range(13)]
        rows = [[(x, self.top_at(x, k * (self.hump.sec(x)[3] - .012)) + .005, k * (self.hump.sec(x)[3] - .012)) for k in ks] for x in xs]
        rows.append([(x, y - .04 * max(1 - abs(k / .8) ** 3, 0) if split else y - .04, z) for (x, y, z), k in zip(rows[-1], ks)])
        b.add("body", self.J.grid("apron", rows, m["coam"]))
        if "scope" in q:
            self.periscope(q["scope"])
        if q.get("scope_in"):                             # the mirror the pilot looks up into, under the periscope
            x = q["scope"] + .20
            eye = Vector(self.D(*q["crew"][0]))
            at = Vector(self.D(x, can(x, 0)[1] - .040, 0))
            b.add("canopy", *PO.mirror(at, (eye - at).normalized() + self.aft_dir(), self.F.dir(0, 1), .15, .055, m["frame"], m["looking"]),
                  self.shell("scopefoot", [(x + d, -w, w, can(x + d, 0)[1] - h, can(x + d, 0)[1] + .002) for d, w, h in ((-.13, .045, .010), (-.04, .065, .035), (.03, .065, .020), (.10, .050, .008))], m["frame"], .008))
        for x, t, w, h in q.get("mirrors", []):          # (x, place on the arch, wide, high), hung inside the bow
            for sg in ((1, -1) if t > .02 else (1,)):
                px, py, ps = can(x, t)
                o = self.out_of(x, t) if t > .02 else self.F.dir(0, 1)
                o = Vector((o.x * sg, o.y, o.z))
                at = Vector(self.D(px, py, ps * sg)) - o * (db * .7 + h * .52)
                eye = Vector(self.D(*q["crew"][0]))
                aft = (eye - at).normalized() + self.aft_dir()
                on = "canopy" if "opens" in q and x > gl[1][0] - .01 else "body"
                b.add(on, *PO.mirror(at + self.F.dir(1, 0) * .03, aft, o, w, h, m["frame"], m["looking"]), self.tube("mfoot", [self.F.inv(at + o * h * .4 + self.F.dir(1, 0) * .012), self.F.inv(at + o * (h * .52 + .012))], .008, m["frame"], 8))

    def top_at(self, x, s):
        """The height of the fuselage's skin on top."""
        _, yc, yt, w, nt, _ = self.body.sec(x)
        return yc + (yt - yc) * max(1 - (abs(s) / w) ** nt, 0) ** (1 / nt)

    def aft_dir(self):
        return self.F.dir(1, 0)

    def pit(self):
        q, b, m = self.q, self.b, self.b.m
        A = lambda *o: b.add("pit", *o)                    # noqa: E731
        self.office.build()
        for i, (x, y, s) in enumerate(q["crew"]):
            if x > q["crew"][0][0]:                 # the back seat's panel
                xp = x - .74
                wide, top = min(self.hump.sec(xp)[3], .42) * 1.7, min(self.hump.sec(xp)[2] - .10, y - .12)
                A(self.box("hood", (xp - .10, top, s), (.34, .05, wide * .86), m["coam"], .02, -6), self.box("panel", (xp + .06, top - .22, s), (.03, .40, wide * .92), m["pgrey"], .004, -6))
                for dy, ds, r in ((.12, 0, .05), (.26, 0, .05), (.12, .15, .04), (.12, -.15, .04), (.26, .15, .04), (.26, -.15, .04)):
                    A(self.J.lathe("dial", [(r * 1.1, 0), (r * 1.05, .010), (.001, .010)], (xp + .077, top - dy, s + ds), m["dial"], 12))
            have = set(b.nodes.get("pilot", []))
            haves = set(b.nodes.get("seat", []))
            self.J.pilot(b, (x, y))
            for o in list(b.nodes["pilot"]) + list(b.nodes["seat"]):
                if o not in have and o not in haves:
                    o.location = o.location + Vector((s, 0, 0))

    # --- engines ---------------------------------------------------------------------------------------------------------
    def shifted(self, o, sd):
        T = self.trunk
        for v in o.data.vertices:
            x, y, s = self.F.inv(v.co)
            v.co = self.D(T.lean(x, y), y, sd * (T.cs(x) + s))
        if sd < 0:
            o.data.flip_normals()
        return o

    def trunks(self):
        q, b, m, T = self.q, self.b, self.b.m, self.trunk
        tab = K.girth_table(T.loft)
        ax = self.F.dir(1, 0)
        for sd in (1, -1):
            o = K.skin(self.n + "_Trunk", self.F, T.loft, self.stations(q["trunk"], .30), 20, m["skin"], closed=False)
            K.loft_normals(o, self.F, T.loft)
            self.uv(o, lambda p: (lambda v: self.a.uv("trunk", self.F.inv(v)[0], K.girth(tab, *self.F.inv(v)))))
            nrm = [Vector(c.vector) for c in o.data.corner_normals]
            self.shifted(o, sd)
            if sd > 0 and not T.rake:
                o.data.normals_split_custom_set([tuple(v) for v in nrm])
            b.add("body", o)
            lp = T.loft.sec(T.x0)
            deep = q.get("duct", 1.5)

            def ring(x, inset):
                lo = K.Loft([(k, lp[0] + inset, lp[1], lp[2] - inset, lp[3] - inset, max(lp[4] - inset * 14, 2.4), max(lp[5] - inset * 14, 2.4)) for k in (0, 1)])
                h = lo.side(.5, 20)
                return [(x, y, s) for y, s in h] + [(x, y, -s) for y, s in reversed(h[1:-1])]
            rs = [ring(T.x0 + x, i) for x, i in ((0, 0), (-.012, .010), (0, .022), (.10, .032), (.5, .045), (deep * .6, .055), (deep, .065))]
            for lo, hi, mt in ((0, 3, q.get("lip", "steel_d")), (3, 6, "duct")):
                v = [self.D(*p) for r in rs[lo:hi + 1] for p in r]
                k = len(rs[0])
                f = [(j * k + i, (j + 1) * k + i, (j + 1) * k + (i + 1) % k, j * k + (i + 1) % k) for j in range(hi - lo) for i in range(k)]
                b.add("body", self.shifted_duct(S.mesh_object("duct", v, f, m[mt], True), sd))
            k = len(rs[0])
            wall = S.mesh_object("ductend", [self.D(*p) for p in rs[-1]], [tuple(range(k))], m["black"], False)
            wall = self.shifted_duct(wall, sd)
            if (wall.data.polygons[0].normal.y > 0) != (self.D(-1, 0).y > self.D(0, 0).y):
                wall.data.flip_normals()
            b.add("body", wall)
            xe = T.x0 + deep
            c = self.D(T.lean(xe, lp[1]) - .02, lp[1], sd * T.cs(T.x0))
            rf = min(lp[3], (lp[2] - lp[0]) / 2) - .075
            b.add("body", K.lathe("fan", [(rf, 0), (rf * .3, -.01), (rf * .22, -.12), (0, -.2)], c, ax, m["soot"], 18, caps=False))
            for i in range(14):
                a = 2 * math.pi * i / 14
                r, t = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
                p = c - ax * .03
                b.add("body", S.mesh_object("vane", [p + r * rf * .25 - t * .02, p + r * rf * .25 + t * .02, p + r * rf + t * .045, p + r * rf - t * .045], [(3, 2, 1, 0), (0, 1, 2, 3)], m["blade"], False))
            if q["nozzles"][0][3] < T.loft.sec(T.x1)[3] * .97 or T.loft.sec(T.x1)[4] > 2.1:         # a plate round the jet pipe
                x = T.x1 - .05
                h = T.loft.side(x, 20)
                pts = [self.D(x, y, sd * (T.cs(x) + s)) for y, s in h] + [self.D(x, y, sd * (T.cs(x) - s)) for y, s in reversed(h[1:-1])]
                nz = q["nozzles"][0]
                pipe = [self.D(x, nz[1] + nz[3] * .98 * math.sin(a), sd * (nz[2] + nz[3] * .98 * math.cos(a))) for a in (-math.pi / 2 + 2 * math.pi * i / len(pts) for i in range(len(pts)))]
                n = len(pts)
                o = S.mesh_object("endplate", pts + pipe, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], m["steel_d"], False)
                if sum(f.normal.dot(ax) * f.area for f in o.data.polygons) < 0:
                    o.data.flip_normals()
                b.add("body", o)

    def shifted_duct(self, o, sd):
        """As the skin, but the duct runs straight back from the mouth."""
        T = self.trunk
        for v in o.data.vertices:
            x, y, s = self.F.inv(v.co)
            v.co = self.D(T.lean(x, y), y, sd * (T.cs(T.x0) + s))
        if sd < 0:
            o.data.flip_normals()
        return o

    def nozzle(self, x, y, s, r0, r1, ln, petals=18, tilt=0.0):
        """A jet pipe with its ring of petals, open to the flame holders."""
        b, m = self.b, self.b.m
        ax = self.F.dir(1, tilt)
        u = ax.orthogonal().normalized()
        w = ax.cross(u)
        c = self.D(x, y, s)
        n = petals * 2

        def ring(r, t, dent):
            return [c + ax * t + (u * math.cos(2 * math.pi * i / n) + w * math.sin(2 * math.pi * i / n)) * r * (1 - (dent if i % 2 else 0)) for i in range(n)]
        for mt, prof, fl in (("exhaust", [(r0, -.10, 0), (r0, .0, 0), (r0 * .985, .05, .035), ((r0 + r1) / 2 + .02, ln * .55, .04), (r1, ln, .04)], False),
                             ("soot", [(r1, ln, .04), (r1 - .025, ln, .04), (r1 - .01, ln * .6, .03), (r0 * .82, -.05, 0), (r0 * .8, -.9, 0)], False)):
            v = [p for a in prof for p in ring(*a)]
            f = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(prof) - 1) for i in range(n)]
            o = S.mesh_object("noz", v, f, m[mt], True)
            if (o.data.polygons[0].normal.dot(o.data.vertices[0].co - c) > 0) == (mt == "soot" and False) and mt == "exhaust":
                o.data.flip_normals()
            o.data.set_sharp_from_angle(angle=.12)
            b.add("body", o)
        b.add("body", K.lathe("ringn", [(r0 + .004, -.03), (r0 + .012, -.01), (r0 + .012, .02), (r0 + .002, .04)], c, ax, m["steel_d"], 28, caps=False),
              K.lathe("cap", [(r0 * .8, -.88), (.02, -.88)], c, ax, m["black"], 18, caps=False), K.lathe("plug", [(r0 * .34, -.86), (r0 * .28, -.6), (.01, -.3)], c, ax, m["steel_d"], 14, caps=False))
        for k in (.42, .62):
            b.add("body", K.lathe("holder", [(r0 * k, -.70), (r0 * (k + .05), -.64), (r0 * (k + .10), -.70)], c, ax, m["steel_d"], 18, caps=False))

    def engines(self):
        q = self.q
        if self.trunk:
            self.trunks()
        for nz in q["nozzles"]:
            for sd in ((1, -1) if nz[2] else (1,)):
                self.nozzle(nz[0], nz[1], nz[2] * sd, *nz[3:6], tilt=q.get("noz_tilt", 0))
        if "cone" in q:                                 # a nose intake with its cone
            b, m = self.b, self.b.m
            x0, _, yc, _, w = q["body"][0][:5]
            xt, r = q["cone"]
            y0 = (q["body"][0][1] + q["body"][0][3]) / 2
            c = (x0, y0, 0)
            b.add("body", self.J.lathe("lip", [(w, 0), (w - .008, -.012), (w - .022, -.004), (w - .035, .10), (w - .05, .8)], c, m[q.get("lip", "steel_d")], 40), self.J.lathe("inend", [(w - .04, .78), (.02, .78)], c, m["black"], 24))
            for o in b.nodes["body"][-2:]:                # both are seen from ahead, from inside
                o.data.flip_normals()
            b.add("body", self.J.lathe("cone", [(r * .96, .75), (r, .35), (r * .98, .12), (r * .5, (xt - x0) * .5), (.012, xt - x0), (0, xt - x0)][::-1], c, m["radome"], 28))

    # --- wings and tail -------------------------------------------------------------------------------------------------------
    def surfaces(self):
        """Wings, tailplanes and fins, with what moves on them cut out and hung on its hinge."""
        q, b, m, n = self.q, self.b, self.b.m, self.n
        mv, X1 = q["moves"], self.X1
        hinged = lambda *a: M.hinged(self.J, b, *a)                    # noqa: E731
        skin = lambda o, fn: (self.uv(o, fn), o)[1]                   # noqa: E731
        wing_uv = lambda p: (lambda v, r="wingt" if p.normal.z > 0 else "wingb": self.a.uv(r, abs(v[0]), X1 - self.F.inv(v)[0]))       # noqa: E731
        stab_uv = lambda p: (lambda v: self.a.uv("stab", abs(v[0]), self.X2 - self.F.inv(v)[0]))       # noqa: E731
        fin_uv = lambda p: (lambda v: self.a.uv("fin", self.F.inv(v)[0], self.F.inv(v)[1]))            # noqa: E731
        sweep = mv.get("sweep")
        st, root = q["stab"], q["stab"][0]
        fi = q["fin"]
        for sg, nm in ((1, "R"), (-1, "L")):
            fix = (lambda o: o) if sg > 0 else K.mirrored
            turn = lambda p, r: [p, r][::sg]                             # a hinge that runs to starboard        # noqa: E731, B023
            for wing, secs in q["wings"].items():
                w = self.J.wing(n + "_Wing" + wing, secs, m["skin"], 14)
                at = lambda s, f, e=secs: self.sect(e, s)[0] + (self.sect(e, s)[1] - self.sect(e, s)[0]) * f          # noqa: E731
                ends = lambda f: f if isinstance(f, tuple) else (f, f)                # noqa: E731
                cuts = [(key, (e[1], at(e[1], ends(e[3])[0])), (e[2], at(e[2], ends(e[3])[1]))) for key, e in ((c, mv.get(c)) for c in ("flap", "aileron")) if e and e[0] == wing]
                cuts.sort(key=lambda c: c[1][0])
                swings = bool(sweep and sweep[0] == wing)
                node = "wing_" + nm if swings else "body"
                if not cuts:
                    b.add(node, skin(fix(w), wing_uv))
                    pieces = {}
                else:
                    pieces, fixed = M.strips(self.J, w, n + "_Wing" + wing, secs[0][3], cuts)
                    b.add(node, *[skin(fix(o), wing_uv) for o in fixed])
                    S.delete([w])
                self.moving_wing.append((sg, nm, node, {k_: skin(fix(o), wing_uv) for k_, o in pieces.items()}, cuts, secs))
            b.add("stab_" + nm, skin(self.J.wing(n + "_Stab", st, m["skin"], 10, sg), stab_uv))
            px = root[1] + (root[2] - root[1]) * mv["stab"]
            line = turn((px, root[3], sg * root[0]), (px, root[3], sg * (root[0] + .6)))
            tail = hinged("%s_Elevator_%s" % (n, nm), None, *line, "Elevator", [(1, 10), (31, 0), (61, -20)], b.root)
            self.tails.append((nm, line, tail, mv.get("roll", 0) * sg))
        twin = fi[0][3] > .3
        y0, y1, f = mv["rudder"]
        ends = f if isinstance(f, tuple) else (f, f)
        hx = lambda y: self.sect(fi, y)[0] + (self.sect(fi, y)[1] - self.sect(fi, y)[0]) * (ends[0] + (ends[1] - ends[0]) * (y - y0) / (y1 - y0))          # noqa: E731
        for sd in ((1, -1) if twin else (1,)):
            side = sd if twin else 0
            o = self.J.fin(n + "_FinWhole", [(y, a, c, s * side, t) for y, a, c, s, t in fi], m["skin"], 12)
            S.fix_normals(o)
            x0, x1, s0, s1 = hx(y0), hx(y1), self.sect(fi, y0)[2] * side, self.sect(fi, y1)[2] * side
            back, ahead = (y1 - y0, -(x1 - x0), 0), (-(y1 - y0), x1 - x0, 0)
            cut = lambda planes, name: skin(M.carve(self.J, o, planes, n + name), fin_uv)            # noqa: E731, B023
            b.add("body", cut([((x0, y0, 0), ahead), ((x0, y0, 0), (0, 1, 0)), ((x0, y1, 0), (0, -1, 0))], "_FinFore"), cut([((x0, y1, 0), (0, 1, 0))], "_FinTop"))
            if y0 > fi[0][0] + .01:
                b.add("body", cut([((x0, y0, 0), (0, -1, 0))], "_FinRoot"))
            tag = {1: "_R", -1: "_L", 0: ""}[side]
            b.add("rudder" + tag, cut([((x0 + .004, y0, 0), back), ((x0, y0 + .008, 0), (0, 1, 0)), ((x0, y1 - .008, 0), (0, -1, 0))], "_FinRudder"))
            hinged(n + "_Rudder" + tag, "rudder" + tag, (x0, y0, s0), (x1, y1, s1), "Rudder", [(1, -25), (31, 0), (61, 25)], b.root)
            S.delete([o])
        self.brakes()
        if isinstance(q.get("opens"), dict):
            o = q["opens"]
            hinged(n + "_Canopy", "canopy", o["a"], o["b"], "Canopy_Open", [(1, 0), (61, o["deg"])], b.root)
        elif "opens" in q:
            if split := "split" in q:
                x, y, deg = q["opens"]
                for tag in ("L", "R"):
                    hinged(n + "_Canopy" + tag, "canopy_" + tag, (x, y, -.3), (x, y, .3), "Canopy_Open", [(1, 0), (61, deg)], b.root)
            for i, (x, y, deg) in enumerate([] if split else q["opens"] if isinstance(q["opens"], list) else [q["opens"]]):
                hinged(n + "_Canopy" + (str(i + 1) if i else ""), self.lid(i + 1), (x, y, -.3), (x, y, .3), "Canopy_Open", [(1, 0), (61, deg)], b.root)

    def hang_wings(self):
        """After the small parts and the markings have joined the wings: wings that swing, their flaps, the tail."""
        q, b, n, mv = self.q, self.b, self.n, self.q["moves"]
        hinged = lambda *a: M.hinged(self.J, b, *a)                    # noqa: E731
        bpy.context.scene.frame_set(31)                     # what hangs on a moving part is placed while that part stands in the middle
        for sg, nm, node, pieces, cuts, secs in self.moving_wing:
            root = b.root
            if node != "body":
                _, px, ps, fore, aft = mv["sweep"]
                p, r = self.D(px, secs[0][3], sg * ps), self.D(px, secs[0][3] + 1, sg * ps)
                fr = S.axis_empty("%s_Sweep_%s_Hinge" % (n, nm), p, r - p, b.root, .2)
                root = self.J._pivot("%s_Sweep_%s" % (n, nm), p, fr)
                self.J._joined(b, "%s_Sweep_%s_Mesh" % (n, nm), node, root)
                S.clip(root, "Wing_Sweep", [(1, math.radians(fore * sg)), (31, 0), (61, math.radians(-aft * sg))], index=2, interp='LINEAR')
            if node != "body" and "swivel" in q:            # its pylon turns against the sweep and keeps pointing ahead
                x, y, s, load = q["swivel"]
                p, r = self.D(x, y, sg * s), self.D(x, y + 1, sg * s)
                fr = S.axis_empty("%s_Pylon_%s_Hinge" % (n, nm), p, r - p, root, .2)
                pv = self.J._pivot("%s_Pylon_%s" % (n, nm), p, fr)
                S.clip(pv, "Wing_Sweep", [(1, math.radians(-fore * sg)), (31, 0), (61, math.radians(aft * sg))], index=2, interp='LINEAR')
                b.add("swivel_" + nm, *load(self, sg * s))
                self.J._joined(b, "%s_Pylon_%s_Mesh" % (n, nm), "swivel_" + nm, pv)
                kind, mx, my = q["swivel_load"]
                i = self.count = self.count + 1
                at = (mx + self.LENGTH[kind] / 2, my, sg * s)
                self.J.store(b, "Missile_%d" % i, self.missile(kind, mx, my, sg * s), at, pv)
                b.loads.append(("Missile_%d" % i, self.D(*at)))
            for key, (s0, x0), (s1, x1) in cuts:
                line = [(x0, self.sect(secs, s0)[2], sg * s0), (x1, self.sect(secs, s1)[2], sg * s1)][::sg]
                b.add("%s_%s" % (key, nm), pieces[key])
                if key == "flap":
                    hinged("%s_Flap_%s" % (n, nm), "flap_" + nm, *line, "Flaps_Down", [(1, 0), (61, 35)], root)
                else:
                    hinged("%s_Aileron_%s" % (n, nm), "aileron_" + nm, *line, "Aileron", [(1, 18 * sg), (31, 0), (61, -18 * sg)], root)
        for nm, line, tail, roll in self.tails:
            if roll:
                hinged("%s_Taileron_%s" % (n, nm), "stab_" + nm, *line, "Aileron", [(1, roll), (31, 0), (61, -roll)], tail)
            else:
                self.J._joined(b, "%s_Elevator_%s_Mesh" % (n, nm), "stab_" + nm, tail)
        bpy.context.scene.frame_set(1)

    def brakes(self):
        """Plates that lie on the skin and lift at their back edge, with the dark hole under them."""
        b, m = self.b, self.b.m
        tabs = {"body": K.girth_table(self.body), "hump": K.girth_table(self.hump)}

        def over(x, s):
            y = -9
            for lo in (self.body, self.hump):
                if lo.x0 <= x <= lo.x1 and abs(s) < lo.sec(x)[3]:
                    _, yc, yt, w, nt, _ = lo.sec(x)
                    y = max(y, yc + (yt - yc) * max(1 - (abs(s) / w) ** nt, 0) ** (1 / nt))
            return y
        for i, (where, x0, x1, a0, a1, deg) in enumerate(self.q.get("brakes", [])):
            for sd in ((1, -1) if a0 >= 0 or where == "side" else (1,)):
                at = {"over": lambda x, t, h: (x, over(x, t) + h, sd * t), "under": lambda x, t, h: (x, self.under(x, t) - h, sd * t), "side": lambda x, t, h: (x, t, sd * (self.body.half(x, t) + h)),
                      "wing": lambda x, t, h: (x, self.wing_y(x, t, -1) - h, sd * t)}[where]                    # noqa: B023
                xs, ts = [x0 + (x1 - x0) * k / 5 for k in range(6)], [a0 + (a1 - a0) * k / 6 for k in range(7)]
                rows = lambda h, xs=xs, at=at: [[at(x, t, h) for t in ts] for x in xs]                         # noqa: E731, B023
                for f in (False, True):
                    b.add("body", self.J.grid("well", rows(.004), m["black"], f))
                key = "brake_%d%s" % (i, "R" if sd > 0 else "L")
                out = self.J.grid("brake", rows(.016), m["skin"])
                # the outside must look away from the aircraft
                p = out.data.polygons[len(out.data.polygons) // 2]
                mid = self.D((x0 + x1) / 2, .3, 0)
                if p.normal.dot(p.center - mid) < 0:
                    out.data.flip_normals()
                if where == "wing":
                    self.uv(out, lambda p: (lambda v: self.a.uv("wingb", abs(v[0]), self.X1 - self.F.inv(v)[0])))
                else:
                    lo = "hump" if where == "over" and over(x0, a0) - .01 > self.body.sec(x0)[2] else "body"
                    self.uv(out, lambda p, lo=lo: (lambda v: self.a.uv("hump" if lo == "hump" else "hull" if self.F.inv(p.center)[0] < self.mid else "tail", self.F.inv(v)[0], K.girth(tabs[lo], *self.F.inv(v)))))
                inn = self.J.grid("brakein", rows(.008), m["gear"])
                if inn.data.polygons[0].normal.dot(out.data.polygons[0].normal) > 0:
                    inn.data.flip_normals()
                b.add(key, out, inn)
                c0, c1 = at(x0, a0, .01), at(x0, a1, .01)
                p, r = (c0, c1) if self.D(*c1).x >= self.D(*c0).x or where == "side" else (c1, c0)
                nm = "%s_Brake_%s" % (self.n, key[6:])
                pv = self.J._pivot(nm, self.D(*p), S.axis_empty(nm + "_Hinge", self.D(*p), self.D(*r) - self.D(*p), b.root, .2))
                self.J._joined(b, nm + "_Mesh", key, pv)
                # open: the back edge goes away from the skin
                ax = (self.D(*r) - self.D(*p)).normalized()
                v = self.D(*at(x1, (a0 + a1) / 2, .01)) - self.D(*at(x0, (a0 + a1) / 2, .01))
                far = self.D(*at(x1, (a0 + a1) / 2, 1.0)) - self.D(*at(x1, (a0 + a1) / 2, 0))
                way = 1 if ax.cross(v).dot(far) > 0 else -1
                S.clip(pv, "SpeedBrake", [(1, 0), (61, math.radians(deg * way))], index=2, interp='LINEAR')

    # --- wheels ---------------------------------------------------------------------------------------------------------------
    def gear(self):
        """nose/main: x, s, radius, width, twin (half distance of two wheels or 0), pivot (x, y, s), folded wheel (x, y, s),
        stow (the wheel turns on its leg meanwhile, to stand upright in the fuselage), leg (its radius), elbow (x, y, s)."""
        q, b, m = self.q, self.b, self.b.m
        g = q["ground"]
        for part, sides in (("nose", (("N", 0),)), ("main", (("R", 1), ("L", -1)))):
            e = q[part]
            for nm, sd in sides:
                k = sd or 1
                A = lambda *o: b.add("gear_" + nm, *o)            # noqa: E731, B023
                w = (e["x"], g + e["r"], e["s"] * k)
                p = (e["pivot"][0], e["pivot"][1], e["pivot"][2] * k)
                up = (e["up"][0], e["up"][1], e["up"][2] * k)
                tw = e.get("twin", 0)
                off = 0 if tw else e["w"] * .75 * (-k if sd else 1)          # one wheel sits beside its leg
                foot = (w[0], w[1], w[2] + off)
                stow = e.get("stow")                     # the wheel turns on its leg and stands upright in the fuselage
                for d in ((-tw, tw) if tw else (0,)):
                    b.add("wheel_" + nm if stow else "gear_" + nm, K.wheel("wh", self.D(w[0], w[1], w[2] + d), e["r"], e["w"], m))
                r = e.get("leg", .075 if sd else .055)
                mid = tuple(foot[i] + (p[i] - foot[i]) * .42 for i in range(3))
                if "elbow" in e:                         # a beam out of the fuselage, a lever down from its end
                    top = p
                    p = (e["elbow"][0], e["elbow"][1], e["elbow"][2] * k)
                    mid = tuple(foot[i] + (p[i] - foot[i]) * .5 for i in range(3))
                    A(self.tube("beam", [top, p], r * 1.5, m["gear"], 14), self.tube("knee", [(p[0], p[1], p[2] - .09), (p[0], p[1], p[2] + .09)], r * 1.9, m["gear"], 16), self.tube("shock", [tuple(top[i] + (p[i] - top[i]) * .3 + (.10 if i == 1 else 0) for i in range(3)), tuple(mid[i] + (p[i] - mid[i]) * .1 for i in range(3))], r * .7, m["chrome"], 10))
                A(self.tube("leg", [p, mid], r, m["gear"], 12), self.tube("piston", [mid, foot], r * .66, m["chrome"], 10), self.tube("collar", [tuple(mid[i] + (p[i] - mid[i]) * t for i in range(3)) for t in (-.02, .06)], r * 1.25, m["gear"], 12))
                ends = (w[2] - tw - .03, w[2] + tw + .03) if tw else sorted((foot[2], w[2] - math.copysign(e["w"] * .34, off)))
                A(self.tube("axle", [(foot[0], foot[1], s) for s in ends], .032, m["steel"], 8))
                f = 1 if e["up"][0] > e["x"] else -1               # the brace is on the side it folds towards
                if not stow:
                    A(self.tube("drag", [tuple(mid[i] + (p[i] - mid[i]) * .15 for i in range(3)), (p[0] + f * .55, p[1] + .02, p[2])], .03, m["gear"], 7))
                for t in (.18, -.35):                                     # torque links
                    A(self.tube("link", [tuple(mid[i] + (foot[i] - mid[i]) * (t if t > 0 else .62) for i in range(3)), (mid[0] - f * (.07 if stow else .14), (mid[1] * 1.3 + foot[1] * .7) / 2, mid[2])], .018, m["gear"], 6))
                if not sd:
                    A(self.J.lathe("lamp", [(.07, 0), (.075, .05), (.03, .09), (0, .09)], (mid[0] - .10, mid[1] + .08, 0), m["lamp"], 12))
                if "elbow" in e:
                    p = top
                leg = self.J.folding(b, nm, p, w, up, "gear_" + nm)
                if stow:
                    far, deg = self.upright(p, w, up, foot)
                    M.hinged(self.J, b, "%s_Wheel_%s" % (self.n, nm), "wheel_" + nm, foot, far, "Gear_Up", [(1, 0), (45, deg), (61, deg)], leg)
        for i, (nm, x0, x1, s0, s1, where) in enumerate(q.get("doors", [])):
            for sd in (1, -1):
                self.door("%s%d%s" % (nm, i, "R" if sd > 0 else "L"), x0, x1, s0, s1, where, sd)

    def upright(self, p, w, up, at):
        """A wheel that stands upright when its leg has folded: a second point of the line through `at` it turns about,
        degrees."""
        p_, v0, v1 = self.D(*p), self.D(*w) - self.D(*p), self.D(*up) - self.D(*p)
        back = Matrix.Rotation(-v0.angle(v1), 3, v0.cross(v1).normalized())
        ax = Vector((1, 0, 0))
        to = back @ ax
        if to.z * (1 if w[2] > 0 else -1) > 0:              # the shorter way round
            to = -to
        ln = ax.cross(to).normalized()
        return self.F.inv(self.D(*at) + ln), math.degrees(ax.angle(to))

    def door(self, nm, x0, x1, s0, s1, where, sd):
        """A belly door that hinges at s1 (the other edge is s0) and lies on the skin of `where`: body, trunk or a wing."""
        b, m = self.b, self.b.m
        un = {"body": self.under, "trunk": self.trunk.under if self.trunk else None, "wing": lambda x, s: self.wing_y(x, s, -1)}[where]
        xs, ss = [x0 + (x1 - x0) * i / 3 for i in range(4)], [s0 + (s1 - s0) * i / 4 for i in range(5)]
        for f in (False, True):
            b.add("body", self.J.grid("well", [[(x, un(x, s) - .003, sd * s) for s in ss] for x in xs], m["black"], f))
        key = "door_" + nm
        for dy, f in ((.022, False), (.008, True)):
            for ff in (False, True):
                b.add(key, self.J.grid("door", [[(x, un(x, s) - dy, sd * s) for s in ss] for x in xs], m["door"] if not f else m["gear"], ff))
        h = lambda x: (x, un(x, s1) - .012, sd * s1)              # noqa: E731
        p = self.D(*h(x0))
        fr = S.axis_empty("%s_DoorAxis_%s" % (self.n, nm), p, self.D(*h(x1)) - p, b.root, .1)
        pv = self.J._pivot("%s_Door_%s" % (self.n, nm), p, fr)
        self.J._joined(b, "%s_DoorPanel_%s" % (self.n, nm), key, pv)
        # open: the free edge hangs down
        v = self.D(x0, un(x0, s0), sd * s0) - p
        z = fr.matrix_world.to_3x3() @ Vector((0, 0, 1))
        a = math.radians(86)
        if (Matrix.Rotation(a, 3, z) @ v).z > 0:
            a = -a
        S.clip(pv, "Gear_Up", [(1, a), (40, a), (61, 0.0)], index=2, interp='LINEAR')

    def kprism(self, poly, s0, s1, mat):
        """A flat plate: a side-view polygon [(x, y)] from s0 to s1."""
        return K.prism_side("plate", self.F, poly, s0, s1, self.b.m[mat])

    def keel(self, poly, s, lean, mat, th=.022):
        """A ventral fin: a side-view polygon [(x, y)], standing at s where it leaves the skin and leaning out below."""
        for sd in ((1, -1) if s else (1,)):
            o = self.kprism(poly, sd * s - th, sd * s + th, mat)
            top = max(y for _, y in poly)
            for v in o.data.vertices:
                v.co.x += sd * lean * (top - self.F.inv(v.co)[1])
            self.b.add("body", o)

    # --- what hangs under it -----------------------------------------------------------------------------------------------------
    def pylon(self, s, x0, x1, top, bot, t=.10, lean=.18):
        for sd in ((1, -1) if s else (1,)):
            self.b.add("body", self.J.blade("pylon", sd * s, (x0 + lean, x1, top), (x0, x1 - lean * .4, bot), t, self.b.m["pylon"]))

    def round_body(self, prof, c, mat, seg=16):
        return K.lathe("st", prof, self.D(*c), self.J.aft, self.b.m[mat], seg, caps=False)

    def missile(self, kind, x, y, s, turn=math.pi / 4):
        """A missile or bomb whose nose is at x and whose middle line runs at (y, s): its parts, and its length."""
        m, aft = self.b.m, self.J.aft
        c = self.D(x, y, s)
        R = lambda pr, mt, seg=14: self.round_body(pr, (x, y, s), mt, seg)          # noqa: E731
        fn = lambda *a, **k: W.fins(m, c, aft, *a, **k)                           # noqa: E731
        if kind == "sparrow":                        # AIM-7M, 3.66 m
            return [R([(0, 0), (.035, .10), (.075, .34), (.10, .62)], "radome"), R([(.10, .62), (.1015, .66), (.1015, 3.60), (.09, 3.66), (0, 3.64)], "white_g"), R([(.103, 1.02), (.103, 1.06)], "yellow"), R([(.103, 2.4), (.103, 2.44)], "brown_b")] \
                + fn(1.42, 1.84, .09, .51, .012, 4, turn, m["white_g"], (1.70, 1.80)) + fn(3.16, 3.60, .09, .41, .010, 4, turn, m["white_g"], (3.42, 3.58))
        if kind == "sidewinder":                     # AIM-9L, 2.87 m
            return [R([(0, 0), (.020, .006), (.034, .03)], "seeker", 10), R([(.034, .03), (.046, .12), (.060, .30), (.0635, .40)], "steel"), R([(.0635, .40), (.0635, 2.84), (.040, 2.87), (0, 2.8)], "white_g"), R([(.0645, 1.05), (.0645, 1.09)], "yellow")] \
                + fn(.42, .72, .055, .28, .008, 4, turn, m["steel_d"], (.66, .74)) + fn(2.22, 2.84, .055, .315, .008, 4, turn, m["white_g"], (2.60, 2.84))
        if kind == "r27":                            # R-27R, 4.08 m: butterfly wings half way
            return [R([(0, 0), (.04, .14), (.085, .45), (.11, .80)], "white"), R([(.11, .80), (.115, .84), (.115, 3.9), (.10, 4.02), (0, 3.98)], "white_g"), R([(.117, 1.35), (.117, 1.40)], "black"), R([(.117, 2.2), (.117, 2.24)], "steel_d")] \
                + fn(1.08, 1.28, .10, .24, .010, 4, turn, m["steel_d"], (1.18, 1.28)) + fn(1.92, 2.42, .10, .48, .014, 4, turn, m["white"], (1.80, 2.52)) + fn(3.42, 3.92, .10, .38, .012, 4, turn, m["white_g"], (3.70, 3.92))
        if kind == "r23":                            # R-23R, 4.46 m: big wings aft of the middle
            return [R([(0, 0), (.035, .12), (.075, .42), (.10, .80)], "white"), R([(.10, .80), (.102, .84), (.102, 4.36), (.085, 4.46), (0, 4.42)], "white_g"), R([(.104, 1.62), (.104, 1.66)], "black"), R([(.104, 3.2), (.104, 3.23)], "steel_d")] \
                + fn(.92, 1.14, .09, .20, .010, 4, turn, m["steel_d"], (1.06, 1.14)) + fn(2.10, 3.02, .09, .52, .012, 4, turn, m["white"], (2.84, 3.02)) + fn(3.92, 4.36, .09, .33, .010, 4, turn, m["white_g"], (4.20, 4.38))
        if kind == "r60":                            # 2.09 m
            return [R([(0, 0), (.025, .006), (.042, .04)], "seeker", 10), R([(.042, .04), (.052, .16), (.060, .30), (.060, 2.05), (.045, 2.08), (0, 2.02)], "white", 12), R([(.061, .62), (.061, .65)], "black", 12)] \
                + fn(.17, .27, .04, .10, .006, 4, turn, m["steel_d"], (.23, .27)) + fn(.36, .56, .05, .17, .006, 4, turn, m["white"], (.50, .56)) + fn(1.55, 2.02, .05, .20, .006, 4, turn, m["white"], (1.86, 2.02))
        if kind == "mk13":                           # British 1000 lb bomb, 2.2 m
            return [R([(0, 0), (.03, .01), (.05, .05), (.11, .20), (.17, .45), (.205, .75), (.21, 1.0), (.205, 1.25), (.16, 1.5), (.10, 1.75), (.06, 2.18), (0, 2.18)], "bomb", 18), R([(.2115, .92), (.2115, .97)], "yellow", 18)] \
                + fn(1.68, 2.15, .08, .25, .012, 4, turn, m["bomb"], (1.86, 2.18))
        if kind == "fab500":                         # FAB-500M-62, 2.47 m
            return [R([(0, 0), (.05, .01), (.07, .06), (.13, .30), (.18, .60), (.20, .92), (.20, 1.45), (.17, 1.75), (.11, 2.05), (.08, 2.44), (0, 2.44)], "bomb", 18), R([(.2015, 1.0), (.2015, 1.03)], "steel_d", 18), R([(.245, 2.14), (.25, 2.14), (.25, 2.46), (.245, 2.46), (.245, 2.14)], "bomb", 18)] \
                + fn(1.80, 2.44, .08, .247, .010, 4, turn, m["bomb"], (2.10, 2.44))
        if kind == "kh29":                           # Kh-29T, 3.87 m: the television eye behind its glass, small fins that steer ahead of fixed ones
            w = m["white"]
            o = [R([(0, .0), (.045, .008), (.088, .030), (.122, .064), (.146, .108), (.158, .150)], "glass", 24), R([(0, .060), (.038, .062), (.044, .070)], "lens", 16), R([(.044, .070), (.052, .066), (.054, .11), (.10, .120)], "steel_d", 16), R([(.10, .120), (.135, .145), (.158, .16)], "black", 20),
                 R([(.158, .146), (.166, .148), (.176, .190), (.190, .235), (.198, .285), (.200, .34), (.200, 3.60), (.196, 3.72), (.186, 3.80), (.172, 3.80), (.150, 3.72), (0, 3.70)], "white", 24)]
            o += [R([(.2008, x), (.2008, x + .007)], "steel_d", 24) for x in (.44, .96, 1.56, 1.90, 2.62, 3.30)]
            o += self.blades(c, .60, .88, .70, .92, .19, .335, .016, turn, w) + self.blades(c, .92, 1.36, 1.43, 1.52, .19, .405, .018, turn, w) + self.blades(c, 2.30, 3.66, 3.34, 3.80, .19, .55, .024, turn, w)
            for k in range(4):                          # the bolts along the roots of the wings
                a = turn + k * math.pi / 2
                for x in (2.62, 3.36):
                    for g in (-.10, .10):
                        o.append(S.box("lug", c + aft * x + Vector((math.cos(a + g), 0, math.sin(a + g))) * .203, (.022, .07, .022), m["steel_d"]))
            for x in (1.68, 2.18):                       # lugs on its back
                o.append(S.box("lug", c + aft * x + Vector((0, 0, .215)), (.02, .07, .04), m["steel_d"]))
            return o
        raise KeyError(kind)

    def blades(self, c, a0, a1, t0, t1, r0, r1, th, turn, mat):
        """Four fins with edges ground thin: root chord a0..a1 at r0, tip chord t0..t1 at r1."""
        aft, out = self.J.aft, []
        e1 = Vector((1, 0, 0))
        e2 = aft.cross(e1)
        for k in range(4):
            a = turn + k * math.pi / 2
            rad = e1 * math.cos(a) + e2 * math.sin(a)
            nrm = aft.cross(rad)
            v = []
            for p, q, r, h in ((a0, a1, r0, th / 2), (t0, t1, r1, th * .32)):
                e = min(.10, (q - p) * .24)
                v += [c + aft * x + rad * r + nrm * y for x, y in ((p, 0), (p + e, h), (q - e, h), (q, 0), (q - e, -h), (p + e, -h))]
            o = S.mesh_object("fin", v, [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)] + [(5, 4, 3, 2, 1, 0), (6, 7, 8, 9, 10, 11)], mat, False)
            S.fix_normals(o)
            out.append(o)
        return out

    def rail(self, x0, x1, y, s, w=.036, h=.085):
        """A launch rail: a long box with bevelled ends and a slot for the missile's feet, its underside at y."""
        m = self.b.m
        return [self.shell("rail", [(x0, s - w * .5, s + w * .5, y + h * .45, y + h * .9), (x0 + .14, s - w, s + w, y, y + h), (x1 - .10, s - w, s + w, y, y + h), (x1, s - w * .7, s + w * .7, y + h * .25, y + h)], m["pylon"], .012),
                self.box("slot", ((x0 + x1) / 2, y - .001, s), (x1 - x0 - .34, .010, w * .7), m["black"])]

    LENGTH = {"sparrow": 3.66, "sidewinder": 2.87, "r27": 4.08, "r23": 4.46, "r60": 2.09, "mk13": 2.18, "fab500": 2.46, "kh29": 3.80}
    HALF = {"sparrow": .10, "sidewinder": .064, "r27": .115, "r23": .102, "r60": .06, "mk13": .21, "fab500": .20, "kh29": .20}

    def hang(self, kind, x, y, s, turn=math.pi / 4):
        """Both sides' missile or bomb, each a node of its own so that it can leave."""
        for sd in ((1, -1) if s else (1,)):
            i = self.count = self.count + 1
            nm = "%s_%d" % ("Bomb" if kind in ("mk13", "fab500") else "Missile", i)
            self.J.store(self.b, nm, self.missile(kind, x, y, sd * s, turn), (x + self.LENGTH[kind] / 2, y, sd * s))
            self.b.loads.append((nm, self.D(x + self.LENGTH[kind] / 2, y, sd * s)))

    def tank(self, x0, x1, y, s, r, mat="pod_c", fins=True):
        ln = x1 - x0
        for sd in ((1, -1) if s else (1,)):
            pr = [(0, 0), (.25, .02), (.52, .07), (.78, .16), (.95, .28), (1, .42), (1, .58), (.93, .72), (.72, .85), (.42, .94), (.12, 1), (0, 1)]
            o = [self.round_body([(a * r, t * ln) for a, t in pr], (x0, y, sd * s), mat, 20), self.round_body([(r * 1.004, ln * .42), (r * 1.004, ln * .424)], (x0, y, sd * s), "steel_d", 20)]
            if fins:
                o += W.fins(self.b.m, self.D(x0, y, sd * s), self.J.aft, ln * .84, ln * .97, r * .35, r * 1.25, .012, 4 if fins == 4 else 3, math.pi / 4 if fins == 4 else math.pi / 2, self.b.m[mat], (ln * .91, ln * .99))
            self.b.add("body", *o)

    # --- paint -----------------------------------------------------------------------------------------------------------------------
    def uv(self, o, fn):
        L.unwrap_faces(o, fn)

    def layout(self):
        """Puts all skins on the sheet, at the finest scale at which they fit."""
        q, a = self.q, self.a
        gh = lambda lo: max(float(r[1][-1]) for r in K.girth_table(lo)[2]) + .04                # noqa: E731
        x0, x1 = self.body.x0, self.body.x1
        self.mid = mid = (x0 + x1) / 2
        ws = [w for secs in q["wings"].values() for w in secs]
        smin = min(max(min(w[0] for w in ws), 0), 1.0)
        smax, xl, self.X1 = max(w[0] for w in ws) + .03, min(w[1] for w in ws) - .04, max(w[2] for w in ws) + .04
        self.X2 = max(w[2] for w in q["stab"]) + .04
        fy0, fy1 = min(r[0] for r in q["fin"]) - .02, max(r[0] for r in q["fin"]) + .04
        fx0, fx1 = min(r[1] for r in q["fin"]) - .04, max(r[2] for r in q["fin"]) + .04
        st = q["stab"]
        it = [("hull", mid + .25 - x0, gh(self.body), x0, 0, 200), ("tail", x1 - mid + .25, gh(self.body), mid - .25, 0, 175),
              ("wingt", smax - smin, self.X1 - xl, smin, 0, 135), ("wingb", smax - smin, self.X1 - xl, smin, 0, 100),
              ("fin", fx1 - fx0, fy1 - fy0, fx0, fy0, 150), ("stab", st[-1][0] + .03 - st[0][0], self.X2 - min(w[1] for w in st) + .04, st[0][0] - .01, 0, 120),
              ("hump", self.hump.x1 - self.hump.x0, gh(self.hump), self.hump.x0, 0, 160)]
        if self.trunk:
            it.append(("trunk", self.trunk.x1 - self.trunk.x0, gh(self.trunk.loft), self.trunk.x0, 0, 175))
        size = a.SIZE
        k = 1.25
        rng = np.random.default_rng(1)
        while True:
            px = sorted([(int(h * p * k) + 2, int(w * p * k) + 2, n, u, v, p * k) for n, w, h, u, v, p in it] + [(214, 540, "decal", 0, 0, 180)] + [(h, w, n, 0, 0, 800) for n, w, h in self.office.regions()], key=lambda r: -r[0])
            place = self.pack(px, size, size - 74)
            for _ in range(60):                       # another order may fit better
                if place:
                    break
                px = [px[i] for i in rng.permutation(len(px))]
                place = self.pack(px, size, size - 74)
            if place:
                break
            k *= .98
        for (h, w, n, u, v, p), (x, y) in zip(px, place):
            a.region(n, x, y, w, h, u, v, p)
        a.sw_box, a.sw_at = (0, size), [0, size - 24]
        print(self.n, "paint scale", round(k, 2), {n: round(p) for _, _, n, _, _, p in px})

    @staticmethod
    def pack(items, wide, high):
        """Skyline packing in the given order: positions, or None when they do not fit."""
        sky, out = [(0, 0, wide)], []
        for h, w, *_ in items:
            best = None
            for i, (x, y, _) in enumerate(sky):
                if x + w > wide:
                    continue
                top = max(yy for xx, yy, ww in sky if xx < x + w and xx + ww > x)
                if top + h <= high and (best is None or (top, x) < best):
                    best = (top, x)
            if best is None:
                return None
            y, x = best
            out.append((x, y))
            new = []
            for xx, yy, ww in sky:
                if xx < x:
                    new.append((xx, yy, min(ww, x - xx)))
                if xx + ww > x + w:
                    s = max(xx, x + w)
                    new.append((s, yy, xx + ww - s))
            sky = sorted(new + [(x, y + h + 2, w)])
        return out

    def coat(self, X, Sd, Y, under=False):
        """The camouflage at a place, with the pale underside where there is one."""
        rgb = self.Z.paint(X, Sd, Y)
        be = self.q.get("belly")
        if be:
            if under:
                return np.broadcast_to(np.array(be[0], np.float32), X.shape + (3,)).copy()
            line = np.interp(X, [p[0] for p in be[1]], [p[1] for p in be[1]])
            rgb = L.mix(rgb, (line - Y) * 24 + .5, be[0])
        return rgb

    def skin_paint(self):
        q, a = self.q, self.a
        rng = np.random.default_rng(q.get("seed", 5) + 100)
        dark = lambda v: tuple(v * k for k in (1, 1, .97))                # noqa: E731
        ink = q.get("ink", (30, 32, 32))
        mid = self.mid

        def fuselage(c, lo, x0, x1, seams, marks, seed, off=0.0):
            c.rgb = self.coat(c.X, c.S + off, c.Y)
            for x in seams:
                if x0 + .03 < x < x1 - .03:
                    c.ring(x)
            for x in np.arange(x0 + .3, x1, .47):
                c.ring(x, 40, .07)
            for f, k in ((.30, 120), (-.25, 105), (.72, 100)):           # long seams at parts of the height
                pts = []
                for x in np.linspace(x0 + .05, x1 - .05, 9):
                    yb, yc, yt = lo.sec(x)[:3]
                    pts.append((x, yc + (yt - yc) * f if f > 0 else yc + (yc - yb) * f))
                c.line(*pts, k=k, rivets=.055)
            for x, y, w, h in marks:
                if x0 + w / 2 < x < x1 - w / 2:
                    L.rect(c, x, y, w, h, .03, k=185, rivets=.05)
            for _ in range(int((x1 - x0) * 2.2)):                         # small access panels, fasteners all round
                x = float(rng.uniform(x0 + .5, x1 - .5))
                yb, yc, yt = lo.sec(x)[:3]
                y = float(rng.uniform(yb + (yc - yb) * .45, yc + (yt - yc) * .8))
                w, h = float(rng.uniform(.12, .42)), float(rng.uniform(.08, .20))
                if all(abs(x - mx) > (w + mw) / 2 + .03 or abs(y - my) > (h + mh) / 2 + .03 for mx, my, mw, mh in marks):
                    marks = marks + [(x, y, w, h)]
                    L.rect(c, x, y, w, h, .025, k=150, rivets=.05)
                    if rng.random() < .3:
                        L.stencils(c, [(x - w / 2, y - h / 2 - .035, int(rng.integers(4, 9)), 1)], ink)
            for x, w, y in q.get("vents", []):
                if x0 + w < x < x1 - w and lo is self.body:
                    for i in range(int(w / .05)):
                        L.rect(c, x - w / 2 + i * .05, y, .022, .09, 0, k=0, fill=dark(17))
            if q.get("hot"):                                                # bare hot metal round the engines
                hx, col, *top = q["hot"]
                c.rgb = L.mix(c.rgb, np.minimum((c.X - hx) * 14 + .5, ((top[0] if top and lo is self.body else 99) - c.Y) * 14), col)
            c.finish(seed, .10)
        for nm, x0, x1 in (("hull", self.body.x0, mid + .25), ("tail", mid - .25, self.body.x1)):
            c = P.Canvas(a, nm, self.body)
            r0 = q.get("radome")
            keep = c.finish

            def finish(seed, wear, c=c, keep=keep):
                if r0:
                    c.rgb = L.mix(c.rgb, (r0[0] - c.X) * 60 + .5, r0[1])
                g = q.get("glare")
                if g:                                                         # the dull patch ahead of the windscreen
                    c.rgb = L.mix(c.rgb, np.minimum(np.minimum((g[2] - c.S) * 60, (c.X - g[0]) * 60), (g[1] - c.X) * 60) * (c.Y > self.body.sec(g[0])[1] + .1) + .0, g[3])
                for x, y, ln, h, am in q.get("smoke", []):
                    if x < x1:
                        c.smoke(x, y, ln, h, am)
                keep(seed, wear)
            c.finish = finish
            fuselage(c, self.body, x0, x1, q.get("seams", []), q.get("hatches", []), 41 if nm == "hull" else 42)
        if self.trunk:
            T = self.trunk
            c = P.Canvas(a, "trunk", T.loft)
            fuselage(c, T.loft, T.x0, T.x1, q.get("seams", []), q.get("trunk_hatches", []), 44, T.cs((T.x0 + T.x1) / 2))
        c = P.Canvas(a, "hump", self.hump)
        c.rgb = self.coat(c.X, c.S, c.Y + .3)
        gx = q["glass"][-1][1]
        for x in np.arange(gx + .8, self.hump.x1, .9):
            c.ring(x, 130)
        for x in np.arange(gx + 1.2, self.hump.x1 - .5, 1.3):
            yb, yc, yt = self.hump.sec(x)[:3]
            L.rect(c, x, yc + (yt - yc) * .6, .4, min(.12, (yt - yc) * .4), .02, k=140, rivets=.05)
        if g := q.get("glare"):                       # the dull patch runs up to the windscreen
            c.rgb = L.mix(c.rgb, np.minimum((g[2] + .04 - c.S) * 60, (g[1] + .1 - c.X) * 60), g[3])
        c.finish(45, .10)
        # --- wings: the sheet's v runs forward from the trailing edges
        for nm in ("wingt", "wingb"):
            r = a.regions[nm]
            c = L.T.flat_canvas(a, nm, L.Flat(r["u0"], r["u0"] + r["w"] / r["ppm"], 0, r["h"] / r["ppm"]))
            X = self.X1 - c.Y
            up = nm == "wingt"
            c.rgb = self.coat(X, c.X, np.full_like(X, .6), not up)
            at = lambda s, f: (s, self.X1 - (w0(s) + (w1(s) - w0(s)) * f))          # noqa: E731
            for secs in q["wings"].values():
                w0, w1 = (lambda s, e=secs: self.sect(e, s)[0]), (lambda s, e=secs: self.sect(e, s)[1])
                a0, a1 = max(secs[0][0], r["u0"]) + .02, secs[-1][0] - .05
                ss = list(np.linspace(a0, a1, 7))
                for f, k in ((.08, 165), (.32, 95), (.55, 90), (.74, 170)):
                    c.line(*[at(s, f) for s in ss], k=k, rivets=.055)
                for s in np.linspace(a0, a1, max(3, int((a1 - a0) / 1.1) + 1))[1:-1]:
                    c.line(at(s, 0), at(s, 1), k=150, rivets=.055)
                for s in np.arange(a0 + .3, a1, .43):
                    c.line(at(s, .1), at(s, .72), k=55, rivets=.08)
                for s in np.arange(a0 + .6, a1 - .3, .9):
                    L.rect(c, *at(s, .43), .34, .24, .03, k=130, rivets=.05)
                L.stencils(c, [(*at(s, .8), 8, 1) for s in np.arange(a0 + .4, a1 - .4, 1.2)], ink)
            c.finish(43 if up else 48, .09)
        r = a.regions["stab"]
        c = L.T.flat_canvas(a, "stab", L.Flat(r["u0"], r["u0"] + r["w"] / r["ppm"], 0, r["h"] / r["ppm"]))
        c.rgb = self.coat(self.X2 - c.Y, c.X, np.full_like(c.X, .5))
        st = q["stab"]
        at = lambda s, f: (s, self.X2 - (self.sect(st, s)[0] + (self.sect(st, s)[1] - self.sect(st, s)[0]) * f))       # noqa: E731
        ss = np.linspace(st[0][0] + .05, st[-1][0] - .05, 6)
        for f, k in ((.10, 150), (.62, 130)):
            c.line(*[at(s, f) for s in ss], k=k, rivets=.055)
        for s in ss[1:-1]:
            c.line(at(s, .1), at(s, 1), k=95, rivets=.06)
        c.finish(47, .10)
        r = a.regions["fin"]
        c = L.T.flat_canvas(a, "fin", L.Flat(r["u0"], r["u0"] + r["w"] / r["ppm"], r["v0"], r["v0"] + r["h"] / r["ppm"]))
        fi = q["fin"]
        c.rgb = self.coat(c.X, np.full_like(c.X, abs(fi[0][3])), c.Y)
        at = lambda y, f: (self.sect(fi, y)[0] + (self.sect(fi, y)[1] - self.sect(fi, y)[0]) * f, y)          # noqa: E731
        tip = q.get("fin_tip")
        if tip:                                                               # the plastic cap over the aerials
            c.rgb = L.mix(c.rgb, (c.Y - tip[0]) * 60 + .5, tip[1])
            c.line(at(tip[0], 0), at(tip[0], 1), k=180, rivets=.05)
        ys = np.linspace(fi[0][0] + .35, fi[-1][0] - .25, 6)
        c.line(*[at(y, .10) for y in ys], k=130, rivets=.055)
        c.line(*[at(y, .72) for y in ys], k=200, rivets=.055)
        for y in ys:
            c.line(at(y, .1), at(y, .72), k=85, rivets=.06)
        for y, f in ((ys[1], .3), (ys[2], .5), (ys[3], .35)):
            L.rect(c, *at(y + .15, f), .26, .17, .03, k=140, rivets=.05)
        c.line(at(ys[-1], .72), at(ys[-1], 1), k=170)
        c.finish(46, .10)

    def markings(self):
        """marks: (what, where, (x, y), metres wide, sides). what: star, us, raf, cross, flag or a text; where: body, trunk, fin, top."""
        q = self.q
        outs = {"body": self.body.half, "fin": self.fin_out}
        tabs = {"body": K.girth_table(self.body)}
        if self.trunk:
            outs["trunk"], tabs["trunk"] = self.trunk.out, K.girth_table(self.trunk.loft)
        sheet = np.asarray(self.a.img).astype(np.float32)

        def under(where):
            """The paint already on the skin there, panel lines and all, so that the plate does not show."""
            def one(x, s, y):
                if where in ("top", "under"):
                    r, u, v = "wingt" if where == "top" else "wingb", abs(s), self.X1 - x
                elif where == "fin":
                    r, u, v = "fin", x, y
                else:
                    r = "trunk" if where == "trunk" else "hull" if x < self.mid else "tail"
                    u, v = x, K.girth(tabs[where], x, y, (self.trunk.loft if where == "trunk" else self.body).half(x, y))
                px, py = self.a.px(r, u, v)
                return sheet[min(max(int(py), 0), self.a.SIZE - 1), min(max(int(px), 0), self.a.SIZE - 1)]
            return lambda X, Sd, Y: np.array([[one(x, s, y) for x, s, y in zip(*r)] for r in zip(X, np.broadcast_to(Sd, X.shape), Y)], np.float32)
        for what, where, at, wide, seen in q["marks"]:
            size, draw = {"star": lambda: L.red_star(88), "cross": lambda: iron_cross(96), "flag": lambda: flag(), "us": lambda: us_star(q["ink"]), "raf": lambda: roundel(84)}.get(what, lambda: L.text(what, 46, q["num"] + (255,), q.get("num_edge") and q["num_edge"] + (255,)))()
            if where in ("top", "under"):
                sg = 1 if where == "top" else -1
                swing = q["moves"].get("sweep")
                for one in seen:
                    L.decal(self.J, self.a, self.b, "wing_" + one if swing else "body", size, draw, at, wide, None, under(where), seen=one, up=(lambda x, s, sg=sg: self.wing_y(x, s, sg), sg))
            else:
                L.decal(self.J, self.a, self.b, "body", size, draw, at, wide, outs[where], under(where), seen=seen, nu=8)

    # --- all of it ---------------------------------------------------------------------------------------------------------------------
    def build(self):
        q, n = self.q, self.n
        S.reset()
        m = L.mats(n)
        lin = lambda c: tuple((v / 255) ** 2.2 for v in c)           # noqa: E731
        main, low = q["paint"][0][0], q["belly"][0] if q.get("belly") else q["paint"][-1][0]
        for k, nm, c, r in (("pod_c", "Pod", q.get("pod", main), .7), ("pod_d", "PodShade", [v * .8 for v in main], .7), ("door", "Door", low, .7), ("pylon", "Pylon", q.get("pylon", low), .65), ("radome", "Radome", q.get("radome", (0, (90, 88, 78)))[1], .6), ("cap", "Cap", q.get("fin_tip", (0, main))[1], .6)):
            m[k] = S.material("%s_%s" % (n, nm), lin(c), r)
        if q.get("soviet"):
            m["gear"], m["rim"] = S.material(n + "_GearGrey", (.30, .34, .35), .5, .2), S.material(n + "_RimGreen", (.05, .13, .06), .55)
            m["olive"] = m["rim"]
        else:
            m["olive"] = m["rim"]
        b = self.b = K.Build(m)
        b.root = S.empty(n, (0, 0, 0), size=1.0)
        b.loads, self.count = [], 0
        self.moving_wing, self.tails = [], []
        m["looking"] = S.material(n + "_Mirror", (.42, .45, .48), .05, 1.0)
        a = self.a = b.atlas = K.Atlas()
        a.raise_skin()
        self.layout()
        self.skin_paint()
        self.hull(); self.canopy(); self.pit(); self.engines(); self.surfaces(); self.gear()
        tb, th = K.girth_table(self.body), K.girth_table(self.hump)
        for o in b.nodes["body"]:
            if o.name.startswith(n + "_Hull"):
                K.loft_normals(o, self.F, self.body)
                self.uv(o, lambda p: (lambda v, r="hull" if self.F.inv(p.center)[0] < self.mid else "tail": a.uv(r, self.F.inv(v)[0], K.girth(tb, *self.F.inv(v)))))
            elif o.name.startswith(n + "_Spine"):
                K.loft_normals(o, self.F, self.hump)
                self.uv(o, lambda p: (lambda v: a.uv("hump", self.F.inv(v)[0], K.girth(th, *self.F.inv(v)))))
        q["extra"](self)
        self.markings()
        self.office.paint(a)
        self.hang_wings()
        L.finish(self.J, b, ("body",), (("HudGlass", "hud"),) if "hud" in b.nodes else ())
        return b

    def report(self, b):
        self.office.write(os.path.join(COCKPITS, self.n.lower() + ".json"))
        g, D, q = L.godot, self.D, self.q
        st = [w for secs in q["wings"].values() for w in secs]
        t = max(st)
        nz = q["nozzles"][0]
        print("REPORT", dict(id=self.n, muzzle=g(D(*q["muzzle"])) if "muzzle" in q else None, loads=[(n, g(p)) for n, p in b.loads], nozzle=g(D(nz[0] + nz[5], nz[1], nz[2])), tip=g(D(t[2], t[3], t[0])), nose=g(D(self.body.x0, 0)), tail=g(D(self.length, .3)),
                             fin=g(D(q["fin"][-1][1], q["fin"][-1][0], q["fin"][-1][3])), wheel_n=g(D(q["nose"]["x"], q["ground"], 0)), wheel_m=g(D(q["main"]["x"], q["ground"], q["main"]["s"])), eye=g(D(*q["crew"][0])), length=round(self.length - self.body.x0, 2), span=round(2 * t[0], 2)))

    def views(self):
        ln = self.length - self.body.x0
        k = ln / 15.0
        D = self.D
        gx = self.q["glass"][0][1]
        nz = self.q["nozzles"][0]
        eng = self.trunk.x0 if self.trunk else self.body.x0 - .8
        v = {"f34": ((-9 * k, 14 * k, 3.6), (0, .3, 1.7), 42), "r34": ((-10 * k, -14 * k, 5.5), (0, -.8, 1.9), 42), "side": ((-24 * k, 0, 2), (0, 0, 2), 50), "front": ((0, 24 * k, 2), (0, 0, 2), 50),
             "top": ((-4, 2, 18 * k), (0, -.2, 1), 38), "under": ((-6 * k, 9 * k, .1), (0, .5, 1.6), 34), "up": ((-6 * k, 10 * k, -4.0), (0, .3, 1.6), 38, 61)}
        c = D(gx + .6, self.hump.sec(gx + .6)[2] - .25)
        v["canopy"] = ((c.x - 2.6, c.y + 3.0, c.z + 1.0), tuple(c), 45)
        v["can2"] = ((-2.9, c.y + 1.7, c.z + .55), (0, c.y + .1, c.z - .05), 32)
        v["can3"] = ((-.9, c.y + 3.0, c.z + .75), (0, c.y + .25, c.z - .05), 32)
        v["can4"] = ((4.0, c.y, c.z + .25), (0, c.y, c.z - .1), 32)
        e = D(eng + 1.0, .2, self.trunk.cs(eng) if self.trunk else 0)
        v["intake"] = ((e.x + 2.6, e.y + 5.0, e.z + .7), tuple(e), 45)
        e = D(nz[0], nz[1] + .3, 0)
        v["exh"] = ((-3.4, e.y - 6.4, e.z + 1.3), tuple(e), 45)
        e = D(*self.q["crew"][0])
        for nm, to in (("ahead", (0, 1, -.22)), ("panel", (0, 1, -.85)), ("consl", (-.5, .7, -.9)), ("consr", (.5, .7, -.9))):
            v[nm] = (tuple(e), tuple(e + Vector(to)), 24)
        v["open"] = ((c.x - 3.6, c.y + 4.4, c.z + 1.0), (c.x, c.y - .5, c.z + .1), 40, 61)
        v["moved"] = ((-9 * k, -13 * k, 5), (0, -1.5, 1.9), 42, 61)
        v["moved1"] = ((-9 * k, -13 * k, 5), (0, -1.5, 1.9), 42, 1)
        e = D((self.q["nose"]["x"] + self.q["main"]["x"]) / 2, self.q["ground"] + .8, 0)
        v["gear"] = ((-7.0, e.y + 5.5, .8), tuple(e), 42)
        v.update(self.q.get("views", {}))
        return {n: (lambda b, w=w: w) for n, w in v.items()}


def us_star(ink):
    """The star with its bars, in one dark grey, as worn in the 1980s."""
    def draw(d, w, h):
        c = tuple(ink) + (255,)
        R, cx, cy = h / 2 - 1, w / 2, h / 2
        d.rectangle((2, cy - R * .32, w - 3, cy + R * .36), outline=c, width=4)
        d.ellipse((cx - R, cy - R, cx + R, cy + R), fill=c)
        d.polygon([(cx + math.sin(math.pi * k / 5) * R * (.96 if k % 2 == 0 else .37), cy - math.cos(math.pi * k / 5) * R * (.96 if k % 2 == 0 else .37)) for k in range(10)], fill=(0, 0, 0, 0))
    return (150, 78), draw


def roundel(px):
    """The dull red and blue of a camouflaged RAF aircraft."""
    def draw(d, w, h):
        d.ellipse((1, 1, w - 2, h - 2), fill=(34, 42, 76, 255))
        d.ellipse((w * .27, h * .27, w * .73, h * .73), fill=(118, 32, 28, 255))
    return (px, px), draw


def iron_cross(px):
    """The Bundeswehr's black cross with its white edges."""
    def draw(d, w, h):
        k, c = w / 2, w / 2 - 1

        def arms(a, b, col):                       # narrow in the middle, wide at the ends
            for sw in (0, 1):
                for sg in (1, -1):
                    pts = [(-a, 0), (-a - (b - a) * .25, c * .55), (-b, c), (b, c), (a + (b - a) * .25, c * .55), (a, 0)]
                    d.polygon([(k + (y * sg if sw else x), k + (x if sw else y * sg)) for x, y in pts], fill=col)
        arms(c * .30, c * .56, (196, 196, 190, 255))
        arms(c * .18, c * .44, (18, 19, 19, 255))
    return (px, px), draw


def flag():
    """Black, red and gold on the fin."""
    def draw(d, w, h):
        for i, c in enumerate(((20, 20, 20), (150, 30, 26), (206, 160, 40))):
            d.rectangle((0, h * i // 3, w, h * (i + 1) // 3), fill=c + (255,))
    return (66, 40), draw


def module(q, sheets=None):
    """What build.py wants of a jet's module."""
    k = Maker(q)
    out = dict(J=k.J, build=k.build, report=k.report, VIEWS=k.views(), SHEETS={}, SHADE=q.get('shade'))
    for nm, (path, x0, y1, ppm, kind) in (sheets or {}).items():
        im = "/tmp/ref/g/" + path
        try:
            w, h = Image.open(im).size
        except OSError:
            continue
        # the front views are laid on with x running to port
        out["SHEETS"][nm] = (im, (0, 0, w, h), (-x0 * ppm, y1 * ppm), ppm, kind)
    return out

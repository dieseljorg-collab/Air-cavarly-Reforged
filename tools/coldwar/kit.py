"""What the Cold War vehicles (tools/coldwar/) have in common: running gear, tracks that can move,
tyres and small fittings. Builds on the M1A1's and the Shilka's modelling helpers.

Frame: nose +Y, up +Z, right +X, metres, origin on the ground under the hull's middle.
A vehicle module gives NAME, SIZE (atlas), LOOK, DECALS, GEAR and parts(): [(Part, parent name)].
GEAR["wheels"]: part name -> [(y, z), ...], one mesh for both sides of each axle.
GEAR["track"]: dict(x, links, circles, sag) or absent; its shoe is the part "TrackLink".
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[1:1] = [os.path.join(HERE, "..", "abrams"), os.path.join(HERE, "..", "shilka")]
import bpy                                   # brings mathutils
from mathutils import Matrix, Vector
from parts import MIRROR, Part

PAINT, RUBBER, STEEL, GLASS, DARK, GUN, WOOD, CANVAS, LAMP, INSIDE = "Paint", "Rubber", "Steel", "Glass", "Dark", "Gun", "Wood", "Canvas", "Lamp", "Inside"         # Inside: the paint without camouflage and markings
V = Vector


def rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis)


# --- tracks -----------------------------------------------------------------------------------------
class Belt:
    """The line a track follows round `circles` [(y, z, radius)]: the first road wheel at the back,
    forward along the ground, and back over the top. It hangs by `sag` (a part of each gap) on top."""
    def __init__(self, circles, half, sag=.012):
        n = len(circles)

        def leave(a, b):
            d = V((b[0] - a[0], b[1] - a[1]))
            return math.atan2(d.y, d.x) - math.pi / 2 - math.asin(max(-1, min(1, (b[2] - a[2]) / d.length)))
        pts = []
        for i, b in enumerate(circles):
            a, c = circles[i - 1], circles[(i + 1) % n]
            a0 = leave(a, b)
            a1 = a0 + (leave(b, c) - a0 + math.pi) % math.tau - math.pi
            m = max(1, int(abs(a1 - a0) / .10))
            arc = [V((b[0] + math.cos(a0 + (a1 - a0) * k / m) * (b[2] + half), b[1] + math.sin(a0 + (a1 - a0) * k / m) * (b[2] + half))) for k in range(m + 1)]
            if pts and arc[0].x < pts[-1].x and i > 1:      # a gap on the way back: it hangs
                p, q = pts[-1], arc[0]
                gap = (q - p).length
                for k in range(1, 8):
                    f = k / 8
                    pts.append(p.lerp(q, f) - V((0, gap * sag * 4 * f * (1 - f))))
            pts += arc
        self.pts = pts + pts[:1]
        self.at = [0.0]
        for a, b in zip(self.pts, self.pts[1:]):
            self.at.append(self.at[-1] + (b - a).length)
        self.length = self.at[-1]

    def point(self, d):
        d %= self.length
        k = max(i for i in range(len(self.at) - 1) if self.at[i] <= d)
        return self.pts[k].lerp(self.pts[k + 1], (d - self.at[k]) / max(1e-6, self.at[k + 1] - self.at[k]))

    def frames(self, x, links, pitch):
        """One matrix per shoe; a shoe is modelled `pitch` long and stretched to fit exactly."""
        step = self.length / links
        out = []
        for k in range(links):
            a, b = self.point((k - .5) * step), self.point((k + .5) * step)
            c, t = (a + b) / 2, b - a
            out.append(Matrix.Translation((x, c.x, c.y)) @ Matrix.Rotation(math.atan2(t.y, t.x), 4, 'X') @ Matrix.Diagonal((1, step / pitch, 1, 1)))
        return out


def shoe(pitch, width, pins=False, pad=False, horn=.075):
    """A track shoe lying at the origin, ground side down. `pad`: rubber blocks (T130 / T157 sort);
    otherwise a bare steel shoe with a cross rib and the pin's end lugs."""
    p = Part("TrackLink")
    w, k = width / 2, pitch * .47
    def slab(x0, x1, y0, y1, z0, z1, mat, shrink=0.0):
        s = shrink
        p.add([(x0 + s, y0 + s, z0), (x1 - s, y0 + s, z0), (x1 - s, y1 - s, z0), (x0 + s, y1 - s, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)],
              [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat)
    slab(-w, w, -k, k, -.018, .016, STEEL)
    if pad:
        for a, b in ((-w * .94, -w * .10), (w * .10, w * .94)):
            slab(a, b, -k * .72, k * .72, -.045, -.017, RUBBER, .010)
    else:                                  # a rib across, open towards the plate
        for a, b in ((-w, -w * .06), (w * .06, w)):
            y0, y1 = -k * .50, k * .10
            p.add([(a, y0, -.017), (b, y0, -.017), (b, y1, -.017), (a, y1, -.017), (a, y0 + .012, -.044), (b, y0 + .012, -.044), (b, y1 - .012, -.044), (a, y1 - .012, -.044)],
                  [(7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)], STEEL)
    if pins:
        for s in (-1, 1):
            slab(s * w - .018, s * w + .018, -k * .8, k * .2, -.026, .026, STEEL)
    if horn:
        p.add([(-.020, -k * .55, .015), (.020, -k * .55, .015), (.020, k * .55, .015), (-.020, k * .55, .015), (0, -k * .2, horn), (0, k * .2, horn)],
              [(0, 1, 4), (1, 2, 5, 4), (2, 3, 5), (3, 0, 4, 5)], STEEL)
    return p


def sprocket(name, x, y, z, r, off=.20, teeth=12, hub=.6, plate=.03, depth=.05):
    """Two toothed rings on a dished hub, for the right-hand side."""
    p = Part(name, (0, y, z))
    for a in (-off - plate, off):
        ring = []
        for k in range(teeth * 4):
            t = math.tau * k / (teeth * 4)
            q = (r + .03, r + .025, r - depth, r - depth)[k % 4]
            ring.append((y + math.cos(t) * q, z + math.sin(t) * q))
        p.prism(ring, 'x', x + a, x + a + plate, STEEL)
    h = r * hub
    p.lathe([(0, -off), (h, -off), (h, off + .02), (h * 1.12, off + .035), (h * 1.05, off + .05), (h * .62, off + .035), (h * .55, off + .075), (0, off + .085)], (x, y, z), (1, 0, 0), PAINT, 20, cap=False)
    p.bolts([(x + off + .035, y + math.cos(k * math.tau / 8) * h * .84, z + math.sin(k * math.tau / 8) * h * .84) for k in range(8)], (1, 0, 0), .015, .014, STEEL)
    return p


def twin_wheel(name, x, y, z, r, w, gap, face, tyre=.05, seg=22, bolts=8, inner=True):
    """A road wheel of two rubber-tyred discs with room for the guide horns between them. `face` is
    the outer disc's shape: (part of the rim radius, metres out from the tyre's outer edge)."""
    p = Part(name, (0, y, z))
    c = (x, y, z)
    o = gap / 2
    ax = (1, 0, 0)
    p.lathe([(r - tyre, o), (r - .006, o), (r, o + .012), (r, o + w - .014), (r - .012, o + w), (r - tyre, o + w)], c, ax, RUBBER, seg, cap=False)
    rim = r - tyre
    p.lathe([(rim + .004, o + w - .002)] + [(rim * a, o + w + d) for a, d in face], c, ax, PAINT, seg, cap=False)
    if inner:
        p.lathe([(r - tyre, -o - w), (r - .006, -o - w), (r, -o - w + .012), (r, -o - .012), (r - .006, -o), (r - tyre, -o)], c, ax, RUBBER, seg, cap=False)
        p.lathe([(rim, -o - .002), (0, -o + .01)], c, ax, PAINT, seg, cap=False)
        p.lathe([(0, o - .01), (rim, o + .002)], c, ax, PAINT, seg, cap=False)
        p.cyl((x - o - .02, y, z), (x + o + .02, y, z), rim * .3, PAINT, 10)
    p.lathe([(0, -o - w + .03), (rim + .004, -o - w + .003)], c, ax, PAINT, seg, cap=False)
    if bolts:
        q = [d for a, d in face if a <= .5][0]
        p.bolts([(x + o + w + q, y + math.cos((k + .5) * math.tau / bolts) * rim * .40, z + math.sin((k + .5) * math.tau / bolts) * rim * .40) for k in range(bolts)], ax, .015, .014, STEEL)
    return p


def arm(b, y, z, ya, za, x0, x1, r=.08):
    """A swing arm from its torsion bar at (ya, za) to the wheel hub at (y, z)."""
    b.cyl((x0, ya, za), (x1, ya, za), r, PAINT, 8)
    a, c = x1 - .06, x1 + .005
    b.hexa([(a, y - .05, z - .05), (c, y - .05, z - .05), (c, ya + .05, za - .06), (a, ya + .05, za - .06),
            (a, y - .05, z + .05), (c, y - .05, z + .05), (c, ya + .02, za + .07), (a, ya + .02, za + .07)], PAINT)


def round_path(pts, r, n=5):
    """The corners of a line of points rounded off, for pipes."""
    out = [pts[0]]
    for a, p, b in zip(pts, pts[1:], pts[2:]):
        u, w = (a - p), (b - p)
        k = min(r, u.length * .5, w.length * .5)
        s, e = p + u.normalized() * k, p + w.normalized() * k
        out += [s * (1 - t) ** 2 + p * 2 * t * (1 - t) + e * t * t for t in [i / n for i in range(n + 1)]]
    return out + [pts[-1]]


# --- tyres --------------------------------------------------------------------------------------------
def tyre(name, x, y, z, r, w, rim=.52, seg=26, lugs=22, dish=-.05, hub=.10, nuts=8, chevron=True):
    """A cross-country tyre on a steel wheel, for the right-hand side: x is its middle."""
    p = Part(name, (0, y, z))
    c, ax, h = (x, y, z), (1, 0, 0), w / 2
    q = r * rim
    p.lathe([(q, -h * .80), (r * .80, -h), (r * .955, -h * .86), (r * .965, h * .86), (r * .80, h), (q, h * .80)], c, ax, RUBBER, seg, cap=False)
    # tread lugs in a herringbone, wrapped over the shoulder
    for k in range(lugs):
        for s in (-1, 1):
            a0 = math.tau * (k + (.0 if s > 0 else .5)) / lugs
            lean = .55 * math.tau / lugs if chevron else 0
            t = .24 * math.tau / lugs

            def at(ang, xx, rr):
                return (x + xx, y + math.cos(ang) * rr, z + math.sin(ang) * rr)
            lo, hi = r * .945, r
            i, o = s * h * .04, s * h * .90
            v = [at(a0 - t, i, lo), at(a0 + t, i, lo), at(a0 + lean + t, o, lo), at(a0 + lean - t, o, lo), at(a0 - t * .8, i, hi), at(a0 + t * .8, i, hi), at(a0 + lean + t * .8, o, hi * .992), at(a0 + lean - t * .8, o, hi * .992)]
            e = s * h * .93
            v += [at(a0 + lean + t, e, r * .86), at(a0 + lean - t, e, r * .86)]
            f = [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (3, 0, 4, 7), (7, 6, 8, 9), (6, 2, 8), (3, 7, 9)]
            if s < 0:
                f = [tuple(reversed(g)) for g in f]
            p.add(v, f, RUBBER)
    # the wheel: rim lip, dished disc, hub
    p.lathe([(q + .012, h * .80), (q + .010, h * .86), (q - .012, h * .86), (q - .03, h * .60), (q * .72, h + dish), (q * .45, h + dish + .01), (hub * 1.15, h + dish + .01), (hub, h + dish + .05), (hub * .7, h + dish + .075), (0, h + dish + .08)],
            c, ax, PAINT, seg, cap=False)
    p.lathe([(0, -h * .5), (q, -h * .8)], c, ax, DARK, seg, cap=False)
    p.bolts([(x + h + dish + .008, y + math.cos(k * math.tau / nuts) * q * .58, z + math.sin(k * math.tau / nuts) * q * .58) for k in range(nuts)], ax, .014, .02, STEEL)
    return p


# --- fittings -----------------------------------------------------------------------------------------
def head_lamp(b, c, r=.09, d=.12, guard=True, mat=PAINT):
    c = V(c)
    b.lathe([(0, -d), (r * .5, -d), (r * .95, -d * .55), (r, 0), (r * .92, .008), (r * .88, -.022)], c, (0, 1, 0), mat, 14, cap=False)
    b.lathe([(r * .89, -.014), (0, .004)], c, (0, 1, 0), GLASS, 14, cap=False)
    if guard:
        for x in (-r * .6, 0, r * .6):
            b.pipe([c + V((x, .0, -r * 1.25)), c + V((x, .05, -r * .8)), c + V((x, .05, r * .8)), c + V((x, .0, r * 1.25))], .007, mat, 4)


def periscope(b, c, w=.18, d=.10, h=.09, deg=0, mat=PAINT):
    r = rot('Z', -deg)
    c = V(c)
    b.box(c + V((0, 0, h / 2)), (w, d, h), mat, .012, r)
    b.box(c + r @ V((0, d / 2 + .002, 0)) + V((0, 0, h * .56)), (w * .78, .008, h * .5), GLASS, 0, r)


def handle(b, a, c, out, r=.011, mat=PAINT):
    a, c, out = V(a), V(c), V(out)
    b.pipe([a, a + out, c + out, c], r, mat, 5)


def jerry(b, c, deg=0, mat=PAINT):
    """A 20-litre can standing up."""
    r = rot('Z', deg)
    b.box(c, (.165, .345, .43), mat, .03, r)
    b.box(V(c) + V((0, 0, .235)), (.03, .20, .03), mat, .01, r)


def drum(b, a, c, r, mat=PAINT, ribs=(.25, .5, .75), seg=20):
    """A barrel or fuel tank from a to c with pressed ribs."""
    a, c = V(a), V(c)
    L = (c - a).length
    prof = [(0, 0), (r * .93, 0), (r, .015)]
    for k in ribs:
        prof += [(r, L * k - .025), (r + .012, L * k - .012), (r + .012, L * k + .012), (r, L * k + .025)]
    prof += [(r, L - .015), (r * .93, L), (0, L)]
    b.lathe(prof, a, c - a, mat, seg, cap=False)


def barrel(g, prof, x, z, mat=PAINT, seg=16, bore=.0625):
    """A gun barrel along +Y: prof [(radius, y)]; ends in an open bore."""
    r, y = prof[-1]
    g.lathe(prof + [(bore, y), (bore * .96, y - .35), (0, y - .36)], (x, 0, z), (0, 1, 0), mat, seg, cap=False)


def crate(b, c, s, mat=WOOD, deg=0):
    r = rot('Z', deg)
    c = V(c)
    b.box(c, s, mat, .006, r)
    for k in (-.3, .3):
        for sy in (-1, 1):
            b.box(c + r @ V((s[0] * k, sy * (s[1] / 2 + .008), 0)), (.07, .018, s[2]), mat, 0, r)


# --- places the player sits in ----------------------------------------------------------------------------
# A vehicle may have the parts "Shut" (hatch lids, a cab's painted windows, a truck's rear flap) and "Open" (the
# lid thrown back, the driver's place under it, a cab's inside). The game shows "Shut"; while the player looks out
# from there, "Open" instead (VehicleView.open_up). So nobody pays for an inside that is not looked at.
def cut(p, c, n, r, low=.06, high=.05, outline=None):
    """A real hole in the skin of part `p`: a disc of radius r (or `outline`, (x, y) points) round c, square to n,
    through every face lying within low / high of c."""
    from shapely.geometry import Point, Polygon
    from shapely import constrained_delaunay_triangles
    c, n = V(c), V(n).normalized()
    u = V((1, 0, 0)) - n * n.x
    u.normalize()
    w = n.cross(u)
    disc = Polygon(outline) if outline else Point(0, 0).buffer(r, quad_segs=7)
    bm, new = p.bm, []
    bm.faces.ensure_lookup_table()
    for f in list(bm.faces):
        f.normal_update()
        if abs(f.normal.dot(n)) < .6:
            continue
        o = f.verts[0].co
        flat = Polygon([((v.co - c).dot(u), (v.co - c).dot(w)) for v in f.verts])
        if not flat.is_valid or flat.intersection(disc).area < 1e-6:
            continue

        def lift(x, y):
            q = c + u * x + w * y
            return q + n * ((o - q).dot(f.normal) / n.dot(f.normal))
        h = (lift(*flat.intersection(disc).representative_point().coords[0]) - c).dot(n)
        if not -low < h < high:
            continue
        k, smooth, up = f.material_index, f.smooth, f.normal.copy()
        rest = flat.difference(disc)
        for t in constrained_delaunay_triangles(rest).geoms:
            if t.area > 1e-7:
                new.append(([lift(*q) for q in t.exterior.coords[:3]], k, smooth, up))
        bm.faces.remove(f)
    seen = {}

    def vert(q):
        k = tuple(round(a, 5) for a in q)
        if k not in seen:
            seen[k] = bm.verts.new(q)
        return seen[k]
    for pts, k, smooth, up in new:
        vs = [vert(q) for q in pts]
        if len(set(vs)) < 3 or bm.faces.get(vs):
            continue
        g = bm.faces.new(vs)
        g.material_index, g.smooth = k, smooth
        g.normal_update()
        if g.normal.dot(up) < 0:
            g.normal_flip()
    assert new, "nothing to cut at %s" % c


def frame(c, n):
    """Local (right, forward, up) to the model, on a plate that leans: x stays level."""
    n = V(n).normalized()
    u = (V((1, 0, 0)) - n * n.x).normalized()
    w = n.cross(u)
    return Matrix.Translation(c) @ Matrix(((u.x, w.x, n.x), (u.y, w.y, n.y), (u.z, w.z, n.z))).to_4x4()


def lid(p, r, thick=.035, dome=.02, seg=28, under=True):
    """A round lid lying at the origin of p.mx, its padded inside downwards."""
    p.lathe([(r, 0), (r, thick * .7), (r - .012, thick), (r * .75, thick + dome * .7), (0, thick + dome)], (0, 0, 0), (0, 0, 1), PAINT, seg, cap=False)
    if under:
        p.lathe([(0, -.022), (r * .78, -.022), (r * .84, -.012), (r * .84, 0), (r, 0)], (0, 0, 0), (0, 0, 1), PAINT, seg, cap=False)
        p.lathe([(0, -.036), (r * .60, -.036), (r * .66, -.021)], (0, 0, 0), (0, 0, 1), CANVAS, seg, cap=False)


def hatch(shut, open_, c, n, r, swing, steer="bar", thick=.035, dome=.02, grip=None, ring=.035, rise=0.0, reach=None):
    """The driver's hatch at c on a plate with normal n: its lid closed in `shut`; in `open_` the lid swung aside, the
    rim, and the man's place under it. swing: (degrees the hinge lies round from the nose, clockwise from above; how far the lid turns; stand-off); rise: how far the rim stands over the roof;
    reach: the model's x the walls may not pass (the track runs behind it)."""
    m = frame(c, n)
    shut.mx = m
    lid(shut, r + .012, thick, dome, under=False)
    if grip:
        handle(shut, (-.07, grip, thick + dome * .5), (.07, grip, thick + dome * .5), (0, 0, .035))
    at, turn, off = swing
    side = Matrix.Rotation(math.radians(-at), 4, 'Z')
    hinge = side @ Matrix.Translation((0, r + .03 + off, .02)) @ Matrix.Rotation(math.radians(-turn), 4, 'X') @ Matrix.Translation((0, -r - .03, -.02)) @ side.inverted()
    open_.mx = m @ hinge
    lid(open_, r + .012, thick, dome)
    open_.mx = m @ side
    for x in (-.07, .07):
        open_.box((x, r + .03, .012), (.035, .07, .045), STEEL, 0)
        open_.cyl((x - .03, r + .03 + off, .022), (x + .03, r + .03 + off, .022), .014, STEEL, 8)
    # rim, rubber seal and the plate's thickness, then the walls of his place, going wider below
    open_.mx = m
    open_.lathe([(r + ring, -.004), (r + ring, .012), (r + .012, .016), (r + .010, .024), (r - .004, .024)], (0, 0, 0), (0, 0, 1), PAINT, 28, cap=False)
    open_.lathe([(r + .018, .015), (r + .016, .027), (r - .002, .027), (r - .010, .018), (r - .010, .004), (r - .003, .002)], (0, 0, 0), (0, 0, 1), RUBBER, 28, cap=False)
    wide = r + .12
    old = set(open_.bm.verts)
    open_.lathe([(r - .004, .020), (r - .004, -.03 - rise), (wide, -.05 - rise), (wide, -.95), (0, -.95)], (0, 0, 0), (0, 0, 1), INSIDE, 28, cap=False)
    if reach is not None:
        for v in open_.bm.verts:
            if v not in old and abs(v.co.x) > abs(reach):
                v.co.x = reach
    # seat back and cushion, gauges on a panel ahead of him, what he steers with
    open_.box((0, -wide + .09, -.42), (.38, .09, .46), CANVAS, .03)
    open_.box((0, -.10, -.72), (.42, .42, .10), CANVAS, .03)
    f = wide - .05
    open_.box((0, f, -.24), (.40, .05, .17), DARK, .012, rot('X', -28))
    q = rot('X', -28)
    for x in (-.13, -.045, .045, .13):
        g = V((x, f, -.24)) + q @ V((0, -.027, .025))
        open_.lathe([(.034, 0), (.034, .008), (.028, .010), (.027, .002)], g, q @ V((0, -1, 0)), STEEL, 12, cap=False)
        open_.lathe([(.028, .004), (0, .005)], g, q @ V((0, -1, 0)), GLASS, 12, cap=False)
    for x in (-.10, -.03, .04, .11):
        open_.box(V((x, f, -.24)) + q @ V((0, -.030, -.045)), (.016, .014, .020), LAMP if x == .11 else STEEL, 0, q)
    if steer == "wheel":
        s = Matrix.Translation((0, f - .17, -.36)) @ Matrix.Rotation(math.radians(38), 4, 'X')
        open_.mx = m @ s
        steering_wheel(open_, .185)
    elif steer == "levers":
        for x in (-.17, .17):
            open_.pipe([(x, f - .10, -.93), (x, f - .12, -.42), (x * .96, f - .16, -.30)], .014, STEEL, 8)
            open_.cyl((x * .96, f - .16, -.30), (x * .94, f - .19, -.20), .019, RUBBER, 10)
    else:
        open_.cyl((0, f - .08, -.55), (0, f - .14, -.31), .024, STEEL, 10)
        open_.pipe([(-.20, f - .20, -.27), (-.15, f - .15, -.30), (.15, f - .15, -.30), (.20, f - .20, -.27)], .013, STEEL, 8)
        for x in (-1, 1):
            open_.cyl((x * .20, f - .20, -.27), (x * .22, f - .29, -.25), .020, RUBBER, 10)
    shut.mx = open_.mx = Matrix.Identity(4)


def steering_wheel(p, r, spokes=3, rim=.013, hub=.045):
    """At the origin of p.mx, the driver above it (+Z is the column's axis towards him)."""
    n, k = 28, 8
    v, f = [], []
    for i in range(n):
        a = math.tau * i / n
        for j in range(k):
            b = math.tau * j / k
            q = r + math.cos(b) * rim
            v.append((math.cos(a) * q, math.sin(a) * q, math.sin(b) * rim))
    for i in range(n):
        for j in range(k):
            f.append((i * k + j, (i + 1) % n * k + j, (i + 1) % n * k + (j + 1) % k, i * k + (j + 1) % k))
    p.add(v, f, RUBBER, True)
    for i in range(spokes):
        a = math.radians(90 + 360 / spokes * i + 180)
        p.pipe([(math.cos(a) * hub * .6, math.sin(a) * hub * .6, -.018), (math.cos(a) * (r - .004), math.sin(a) * (r - .004), 0)], .008, STEEL, 6)
    p.lathe([(0, -.045), (hub, -.045), (hub, -.012), (hub * .7, .004), (0, .008)], (0, 0, 0), (0, 0, 1), DARK, 16, cap=False)
    p.cyl((0, 0, -.55), (0, 0, -.04), .022, DARK, 10)


def wall(p, pts, mat, look):
    """A flat face that looks at the point `look`: insides of cabs and covers."""
    _, fs = p.add(pts, [tuple(range(len(pts)))], mat)
    p.facing((None, fs), look)


def seat(p, x, y, z, w=.46, back=.52, lean=12, mat=None, depth=.46):
    """A cushion with its front edge at y and its top at z, and the back behind it, on a tin box."""
    mat = mat or CANVAS
    p.box((x, y - depth / 2, z - .055), (w, depth, .11), mat, .035, rot('X', 4))
    r = rot('X', lean)
    p.box(V((x, y - depth - .01, z - .02)) + r @ V((0, 0, back / 2)), (w, .10, back), mat, .035, r)
    p.box((x, y - depth / 2 - .01, z - .17), (w - .06, depth - .06, .14), DARK, 0)


def gauge(p, c, r, m):
    """A round instrument facing along m's -Y."""
    c, n = V(c), m @ V((0, -1, 0))
    p.lathe([(r * 1.2, 0), (r * 1.2, .008), (r, .010), (r * .97, .002)], c, n, STEEL, 16, cap=False)
    p.lathe([(r, .004), (0, .005)], c, n, GLASS, 16, cap=False)
    p.box(c + n * .007 + m @ V((r * .22, 0, r * .28)), (r * .10, .002, r * .72), LAMP, 0, m @ rot('Y', 38))


def cabin(p, w, yb, yf, zf, zw, zt, wt=None, dash=(.30, .30), wheel=(.20, .10, 50), seats=(.50,), seat_z=.42, roof=CANVAS, back=INSIDE, wall_mat=INSIDE, gauges=((-.12, .05), (.02, .04), (.12, .04)), bench=0, depth=.46, panes=()):
    """The inside of a lorry's cab as the driver sees it (left seat): a tub of inner faces between its doors, `w` half
    the width inside, yb / yf the back wall and the fire wall, floor zf, window sills zw, roof zt (half width wt there).
    dash: (how deep, how high under the sills' line it reaches); wheel: (radius, how far over the sills, tilt from level)."""
    wt = wt or w
    ym = (yb + yf) / 2
    eye = (0, ym, (zf + zt) / 2)
    dx = seats[0]
    wall(p, [(-w, yb, zf), (w, yb, zf), (w, yf, zf), (-w, yf, zf)], DARK, eye)
    wall(p, [(-w, yf, zf), (w, yf, zf), (w, yf, zw), (-w, yf, zw)], wall_mat, eye)
    wall(p, [(-w, yb, zf), (w, yb, zf), (wt, yb, zt), (-wt, yb, zt)], back, eye)
    if roof:
        wall(p, [(-wt, yb, zt), (wt, yb, zt), (wt, yf, zt), (-wt, yf, zt)], roof, eye)
    for k in range(5):                                                        # ribs of the rubber floor mat
        p.box((0, yb + (k + .5) * (yf - yb) / 5, zf + .004), (2 * w - .10, .05, .010), RUBBER, 0)
    for s in (-1, 1):
        wall(p, [(s * w, yb, zf), (s * w, yf, zf), (s * w, yf, zw), (s * w, yb, zw)], wall_mat, eye)
        # door: pressed panel, handle, window crank, pull
        n = (-s, 0, 0)
        zc, h = (zf + zw) / 2 + .02, (zw - zf) * .70
        p.plate((s * (w - .001), ym + .02, zc), (yf - yb) * .72, h, .010, .04, wall_mat, n, (0, 0, 1))
        c = V((s * (w - .014), ym - (yf - yb) * .18, zc + h * .28))
        p.cyl(c, c + V((-s * .022, 0, 0)), .020, STEEL, 12)
        p.box(c + V((-s * .024, .045, 0)), (.010, .10, .018), STEEL, .004)
        c = V((s * (w - .014), ym + .10, zc + h * .10))
        p.cyl(c, c + V((-s * .024, 0, 0)), .018, STEEL, 12)
        p.box(c + V((-s * .028, .03, -.045)), (.008, .018, .10), STEEL, .003, rot('X', 30))
        p.cyl(c + V((-s * .030, .055, -.085)), c + V((-s * .065, .055, -.085)), .011, DARK, 10)
        # sun visor under the roof's front edge
        if roof:
            p.box((s * dx, yf - .10, zt - .035), (.36, .17, .014), CANVAS, .005, rot('X', -18))
    # dash: a rounded shelf over the whole width, instruments before the driver, grab handle on the right
    d, low = dash
    prof = [(yf + .002, zw + .010), (yf - d * .55, zw + .015), (yf - d * .82, zw - .004), (yf - d, zw - .05), (yf - d * .86, zw - low), (yf + .002, zw - low)]
    p.prism(prof, 'x', -w + .002, w - .002, DARK, .006)
    a, e = V((0, yf - d, zw - .05)), V((0, yf - d * .86, zw - low))
    m = rot('X', math.degrees(math.atan2(e.y - a.y, a.z - e.z)))
    mid = (a + e) / 2 + m @ V((0, -.001, 0))
    q = mid + V((-dx, 0, 0))
    p.box(q + m @ V((0, -.004, 0)), (.44, .012, low * .60), INSIDE, .004, m)
    for x, r in gauges:
        gauge(p, q + m @ V((x, -.011, .012)), r * .8, m)
    for k in range(6):
        p.cyl(q + m @ V((-.19 + k * .075, -.008, -low * .235)), q + m @ V((-.19 + k * .075, -.032, -low * .235)), .007, STEEL, 8)
    q = mid + V((dx, 0, 0))
    p.box(q + m @ V((0, -.004, 0)), (.36, .010, low * .60), DARK, .004, m)
    p.box(q + m @ V((0, -.014, low * .20)), (.06, .012, .016), STEEL, .003, m)
    handle(p, mid + V((dx * .45, 0, 0)) + m @ V((-.08, 0, -.0)), mid + V((dx * .45, 0, 0)) + m @ V((.08, 0, .0)), m @ V((0, -.045, 0)), .010, STEEL)
    # wheel on its column, the pedals under it, levers between the seats
    r, up, tilt = wheel
    hub = V((-dx, yf - d - .13, zw + up))
    old = p.mx
    p.mx = Matrix.Translation(hub) @ Matrix.Rotation(math.radians(tilt), 4, 'X')
    steering_wheel(p, r, 3, .012, .040)
    p.box((-.09, 0, -.09), (.15, .012, .012), STEEL, .003, rot('Z', 20))
    p.mx = old
    for x in (-.17, -.02, .12):
        c = V((-dx + x, yf - .13, zf + .14))
        p.box(c, (.075, .016, .095), RUBBER, .004, rot('X', -38))
        p.pipe([c, c + V((0, .06, .02)), c + V((0, .125, .12))], .009, STEEL, 6)
    for x, y, h, t in ((-dx + .36, yf - .46, .50, .05), (-dx + .43, yf - .42, .34, 0), (-dx + .49, yf - .42, .30, 0)):
        c = V((x, y, zf))
        p.pipe([c, c + V((0, .02, h * .5)), c + V((-t, -.06, h))], .010, STEEL, 8)
        p.lathe([(0, -.02), (.018, -.012), (.022, .006), (.014, .022), (0, .026)], c + V((-t, -.06, h)), (0, 0, 1), RUBBER, 12, cap=False)
        p.lathe([(.05, 0), (.03, .05), (.012, .07)], c, (0, 0, 1), RUBBER, 12, cap=False)
    sy = yb + .12 + depth
    for x, z, a, h in panes:                                                 # small windows in the back wall
        p.plate((x, yb + .001, z), a + .05, h + .05, .012, .05, back, (0, 1, 0), (0, 0, 1))
        p.plate((x, yb + .012, z), a, h, .006, .04, GLASS, (0, 1, 0), (0, 0, 1))
    if bench:                                                                  # one wide seat for the others
        seat(p, -dx, sy, zf + seat_z, .46, depth=depth)
        seat(p, w - bench / 2 - .04, sy, zf + seat_z, bench, depth=depth)
    else:
        for x in (-dx, dx):
            seat(p, x, sy, zf + seat_z, .46, depth=depth)


def tilt(b, shut, open_, rings, roll_z, w, bench):
    """A canvas cover over a lorry's bed: `rings` of points across it, from the front to the back. Its back curtain goes
    to `shut`; `open_` gets the canvas's inside, the hoops, the curtain rolled up at roll_z and benches (x in, x out, top, floor)."""
    b.loft(rings, CANVAS, True, cap=False)
    low = rings[0][0][2] + .02                                                      # the loft closes itself across the bed: not wanted
    for f in [f for f in b.bm.faces if all(low - .04 < v.co.z < low for v in f.verts) and min(v.co.x for v in f.verts) < -w and max(v.co.x for v in f.verts) > w]:
        b.bm.faces.remove(f)
    mid = V((0, (rings[0][0][1] + rings[-1][0][1]) / 2, rings[0][0][2] + .2))
    wall(b, rings[0], CANVAS, (0, rings[0][0][1] + 9, mid.z))
    wall(shut, rings[-1], CANVAS, (0, rings[-1][0][1] - 9, mid.z))
    shut.span((-w + .07, rings[-1][0][1] + .07, bench[3] + .01), (w - .07, rings[0][0][1] - .07, low + .04), DARK)       # shade behind the boards
    wall(open_, [V(p) - V((0, .004, 0)) for p in rings[0]], CANVAS, mid)

    def inner(p, k):
        p = V(p)
        return p + V((mid.x - p.x, 0, mid.z - p.z)).normalized() * k
    m = len(rings[0])                                                          # one smooth sheet, not a patchwork
    vs, fs = open_.add([inner(p, .008) for r in rings for p in r], [(i * m + k, i * m + k + 1, i * m + m + k + 1, i * m + m + k) for i in range(len(rings) - 1) for k in range(m - 1)], CANVAS, True)
    for f in fs:
        open_.facing((None, [f]), mid)
    for r in rings[::3]:
        open_.pipe([inner(p, .024) for p in r], .014, STEEL, 6)
    y0, y1 = rings[0][0][1], rings[-1][0][1]
    for x in (0, *[s * abs(rings[0][3][0]) * .92 for s in (-1, 1)]):
        z = max(p[2] for p in rings[0] if abs(p[0]) >= abs(x) - .02) - .045
        open_.pipe([(x, y0 - .02, z), (x, y1 + .02, z)], .011, STEEL, 6)
    open_.pipe([(-w * .80, y1 + .01, roll_z), (w * .80, y1 + .01, roll_z)], .055, CANVAS, 12)
    for x in (-.5, 0, .5):
        open_.pipe([(x, y1 + .06, roll_z + .12), (x, y1 + .07, roll_z - .05), (x, y1 - .05, roll_z - .06), (x, y1 - .06, roll_z + .03), (x, y1 + .02, roll_z + .12)], .006, DARK, 5)
    a, c, z, zf = bench
    for s in (-1, 1):
        for k in range(4):
            x0 = a + (c - a) * k / 4
            open_.span((s * (x0 + .006), y0 - .10, z - .026), (s * (x0 + (c - a) / 4 - .006), y1 + .12, z), WOOD, .004)
        n = 5
        for k in range(n):
            y = y0 - .20 - k * (y0 - y1 - .42) / (n - 1)
            open_.box((s * (a + c) / 2, y, z - .042), (c - a, .045, .032), STEEL, .004)
            open_.pipe([(s * (a + .03), y, z - .05), (s * (a + .05), y, zf)], .012, STEEL, 6)

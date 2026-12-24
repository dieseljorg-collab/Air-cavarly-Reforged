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

PAINT, RUBBER, STEEL, GLASS, DARK, GUN, WOOD, CANVAS, LAMP = "Paint", "Rubber", "Steel", "Glass", "Dark", "Gun", "Wood", "Canvas", "Lamp"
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
            e = s * h * 1.0
            v += [at(a0 + lean + t, e, r * .86), at(a0 + lean - t, e, r * .86)]
            f = [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (3, 0, 4, 7), (7, 6, 8, 9)]
            if s < 0:
                f = [tuple(reversed(g)) for g in f]
            p.add(v, f, RUBBER)
    # the wheel: rim lip, dished disc, hub
    p.lathe([(q + .012, h * .80), (q + .010, h * .86), (q - .012, h * .86), (q - .03, h * .60), (q * .72, h + dish), (q * .45, h + dish + .01), (hub * 1.15, h + dish + .01), (hub, h + dish + .05), (hub * .7, h + dish + .075), (0, h + dish + .08)],
            c, ax, PAINT, seg, cap=False)
    p.lathe([(0, -h * .5), (q, -h * .8)], c, ax, DARK, 14, cap=False)
    p.bolts([(x + h + dish + .008, y + math.cos(k * math.tau / nuts) * q * .58, z + math.sin(k * math.tau / nuts) * q * .58) for k in range(nuts)], ax, .014, .02, STEEL)
    return p


# --- fittings -----------------------------------------------------------------------------------------
def head_lamp(b, c, r=.09, d=.12, guard=True, mat=PAINT):
    c = V(c)
    b.lathe([(0, -d), (r * .5, -d), (r * .95, -d * .55), (r, 0), (r * .92, .008), (r * .88, -.012)], c, (0, 1, 0), mat, 14, cap=False)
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

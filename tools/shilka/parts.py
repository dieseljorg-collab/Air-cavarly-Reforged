"""The ZSU-23-4 Shilka, modelled for the game from the US Army three-view (FM 100-2-3) and museum
and US Navy / DoD photographs. The late form (V1 / M) with the bulged fairings along the turret.

Frame: nose +Y, up +Z, right +X, metres, origin on the ground under the hull's middle.
Side photo (1138 px wide): y = (px - 561) / 165, z = (675 - py) / 165. Front drawing: 136.6 px per
metre across 3.125 m. Known sizes: 6.535 m long over the folded-out rear flap, 3.125 m wide, 2.58 m to
the turret's hatches, 3.8 m with the dish up, 3.83 m of track on the ground, 93 shoes a side.
The lengths below were first read with the hull itself taken as 6.535 m; the wheelbase shows it is
6.26 m, so `all_parts` draws everything in to LONG of that (wheels and shoes stay round).
"""
import math
import os
import sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "abrams"))
from mathutils import Vector, Matrix
import shapes

PAINT, RUBBER, STEEL, GLASS, GRILLE, DARK, GUN, WOOD, DISH = "Paint", "Rubber", "Steel", "Glass", "Grille", "Dark", "Gun", "Wood", "Dish"
RING = Vector((0, .15, 1.76))
TRUNNION = Vector((0, .82, 2.16))
RADAR = Vector((0, -1.34, 2.47))
DISH_AT = Vector((0, -1.34, 3.22))
MUZZLES = [(-.175, 3.18, 2.02), (.175, 3.18, 2.02), (-.13, 2.98, 2.33), (.13, 2.98, 2.33)]
MUZZLE = Vector((0, 3.08, 2.175))
WHEEL_R, WHEEL_Z = .335, .415
WHEEL_Y = [2.03, 1.09, .32, -.45, -1.23, -2.02]
IDLER, SPROCKET = (2.84, .72, .235), (-2.77, .70, .255)       # y, z, radius
TRACK_X, TRACK_W = 1.285, .382
LINKS = 93
LONG = .957
HALF = 1.5625                   # half the width over the sponsons
IN = 1.06                       # where the sponsons start
DECK = 1.76
MIRROR = Matrix.Scale(-1, 4, (1, 0, 0))


class Part(shapes.Part):
    """Adds mirroring: under MIRROR the faces are wound the other way round."""
    def add(self, verts, faces, mat, smooth=False):
        if self.mx.determinant() < 0:
            faces = [tuple(reversed(f)) for f in faces]
        return super().add(verts, faces, mat, smooth)

    def lathe(self, prof, centre, axis, mat, seg=16, smooth=True, offs=None, cap=True):
        """An open lathe faces the way its profile runs: outwards while going along the axis,
        forwards while closing in on it."""
        if cap:
            return super().lathe(prof, centre, axis, mat, seg, smooth, offs, cap)
        ax = Vector(axis).normalized()
        u = ax.orthogonal().normalized() if abs(ax.z) > .9 else Vector((0, 0, 1)).cross(ax).normalized()
        w = ax.cross(u)
        a = [math.tau * (i + .5) / seg for i in range(seg)]
        v, f = [], []
        for k, (r, t) in enumerate(prof):
            c = Vector(centre) + ax * t
            v += [c + (u * math.cos(q) + w * math.sin(q)) * r for q in a] if r > 0 else [c]
            if k == 0:
                continue
            b1 = len(v) - (seg if r > 0 else 1)
            b0 = b1 - (seg if prof[k - 1][0] > 0 else 1)
            for i in range(seg):
                j = (i + 1) % seg
                f.append((b0 + i, b0 + j, b1) if r <= 0 else (b0, b1 + j, b1 + i) if prof[k - 1][0] <= 0 else (b0 + i, b0 + j, b1 + j, b1 + i))
        return self.add(v, f, mat, smooth)

    def pipe(self, pts, r, mat, seg=6, close=False):
        """A round bar along a line of points, without a twist at the bends."""
        pts = [Vector(p) for p in pts]
        n = len(pts)
        rings, u = [], None
        for i, p in enumerate(pts):
            a, b = (p - pts[i - 1]).normalized() if i else Vector(), (pts[i + 1] - p).normalized() if i < n - 1 else Vector()
            t = (a + b).normalized()
            u = t.orthogonal().normalized() if u is None else (u - t * u.dot(t)).normalized()
            w = t.cross(u)
            q = r / max(.5, t.dot(b if i == 0 else a))
            rings.append([p + (u * math.cos(k * math.tau / seg) + w * math.sin(k * math.tau / seg)) * q for k in range(seg)])
        self.loft(rings, mat, True)

    def bolts(self, pts, axis, r, h, mat, seg=4):
        for p in pts:
            self.lathe([(r * 1.1, 0), (r, h), (0, h)], p, axis, mat, 4, False, cap=False)

    def box(self, c, s, mat, bevel=0.0, rot=None):
        super().box(c, s, mat, bevel if bevel >= .010 else 0.0, rot)      # a finer edge isn't worth its triangles

    def both(self, fn):
        """Do fn(side) for the right side, then mirrored for the left."""
        for s in (1, -1):
            self.mx = Matrix.Identity(4) if s > 0 else MIRROR
            fn(s)
        self.mx = Matrix.Identity(4)

    def plate(self, c, w, h, t, r, mat, face=(1, 0, 0), up=(0, 0, 1), bevel=.006):
        """A plate with cut corners lying on a wall: `face` points out of the wall."""
        n, u = Vector(face).normalized(), Vector(up).normalized()
        a = u.cross(n)
        w, h = w / 2, h / 2
        o = [(-w + r, -h), (w - r, -h), (w - r * .3, -h + r * .3), (w, -h + r), (w, h - r), (w - r * .3, h - r * .3), (w - r, h), (-w + r, h),
             (-w + r * .3, h - r * .3), (-w, h - r), (-w, -h + r), (-w + r * .3, -h + r * .3)]
        lo = [Vector(c) + a * x + u * y - n * .004 for x, y in o]
        k = 1 - bevel / min(w, h)
        hi = [Vector(c) + a * x * k + u * y * k + n * t for x, y in o]
        self.loft([lo, [p + n * (t * .6 + .004) for p in lo], hi], mat, cap=True)


# --- the hull --------------------------------------------------------------------------------------
GD, GN = Vector((0, .849, -.528)), Vector((0, .528, .849))
GR = Matrix.Rotation(math.radians(-31.9), 3, 'X')


def glacis(x, t, h=0.0):
    """A point on the glacis: x, metres down from its top edge, height off the plate."""
    return Vector((x, 1.95, DECK)) + GD * t + GN * h


def body():
    b = Part("Body")
    b.prism([(3.22, .97), (1.95, DECK), (-2.60, DECK), (-3.25, 1.40), (-3.25, 1.08), (-3.02, .62), (-2.72, .42), (2.50, .42)], 'x', -IN, IN, PAINT, .012)
    b.both(lambda s: sponson(b, s))
    front(b)
    deck(b)
    tail(b)
    b.both(lambda s: running_gear(b, s))
    # turret race
    b.lathe([(1.03, 0), (1.03, .055), (.95, .055)], (0, RING.y, DECK - .003), (0, 0, 1), DARK, 36)
    return b


def sponson(b, s):
    # side wall: upright, leaning in a little at the top
    def ring(y, zt, zb=1.13, lean=.045):
        return [(IN - .01, y, zb), (HALF, y, zb), (HALF, y, zb + (zt - zb) * .72), (HALF - lean, y, zt), (IN - .01, y, zt)]
    b.loft([ring(2.66, 1.695), ring(2.05, 1.755), ring(-2.60, 1.755), ring(-3.05, 1.51), ring(-3.25, 1.395)], PAINT)
    b.span((IN, 2.70, 1.10), (HALF + .012, -3.27, 1.135), PAINT)                    # the fender's edge
    # front: lamps under a hood on the upright face, the fender box ahead of them
    b.hexa([(IN + .01, 2.64, 1.690), (HALF - .035, 2.64, 1.690), (HALF - .055, 2.93, 1.655), (IN + .03, 2.93, 1.655),
            (IN + .01, 2.64, 1.708), (HALF - .035, 2.64, 1.708), (HALF - .055, 2.93, 1.673), (IN + .03, 2.93, 1.673)], PAINT)
    b.hexa([(HALF - .06, 2.64, 1.57), (HALF - .04, 2.64, 1.57), (HALF - .06, 2.92, 1.62), (HALF - .08, 2.92, 1.62),
            (HALF - .06, 2.64, 1.70), (HALF - .04, 2.64, 1.70), (HALF - .06, 2.93, 1.665), (HALF - .08, 2.93, 1.665)], PAINT)
    for x in (1.19, 1.38):
        b.lathe([(.055, 0), (.088, .05), (.092, .13), (.080, .135), (.076, .115)], (x, 2.655, 1.545), (0, 1, 0), DARK if x < 1.3 else PAINT, 14, cap=False)
        b.cyl((x, 2.70, 1.545), (x, 2.768, 1.545), .077, GLASS, 14)
    b.cyl((1.45, 2.65, 1.36), (1.45, 2.74, 1.36), .032, PAINT, 8)
    b.cyl((1.45, 2.74, 1.36), (1.45, 2.755, 1.36), .026, GLASS, 8)
    b.hexa([(IN, 2.60, 1.12), (HALF + .006, 2.60, 1.12), (HALF + .006, 3.22, 1.10), (IN, 3.22, 1.10), (IN, 2.60, 1.30), (HALF + .006, 2.60, 1.30), (HALF + .006, 3.27, 1.235), (IN, 3.27, 1.235)], PAINT, .008)
    b.plate((1.31, 2.93, 1.271), .36, .42, .018, .05, PAINT, (0, .097, 1), (0, 1, -.097))
    for x in (1.21, 1.41):
        b.box((x, 3.16, 1.255), (.025, .05, .035), STEEL)
    # mud guard hanging in front of the track
    b.hexa([(IN + .02, 3.235, .86), (HALF - .01, 3.235, .86), (HALF - .01, 3.25, .86), (IN + .02, 3.25, .86),
            (IN + .02, 3.245, 1.235), (HALF - .01, 3.245, 1.235), (HALF - .01, 3.268, 1.235), (IN + .02, 3.268, 1.235)], RUBBER)
    # rear guard
    b.span((IN + .02, -3.262, .92), (HALF - .01, -3.245, 1.13), RUBBER)
    if s > 0:
        side_right(b)
    else:
        side_left(b)


def louvre_box(b, y, z, w=.16, h=.26):
    """The sheet-metal hood over an air outlet, open underneath."""
    x = HALF + .016
    b.hexa([(x - .01, y - w / 2, z - h / 2), (x + .062, y - w / 2, z - h / 2), (x + .062, y + w / 2, z - h / 2), (x - .01, y + w / 2, z - h / 2),
            (x - .01, y - w / 2, z + h / 2), (x + .012, y - w / 2, z + h / 2), (x + .012, y + w / 2, z + h / 2), (x - .01, y + w / 2, z + h / 2)], PAINT)
    b.span((x - .005, y - w * .4, z - h / 2 - .002), (x + .052, y + w * .4, z - h / 2 + .002), DARK)


def side_right(b):
    x = HALF
    # three big access panels with a louvre hood in two of them
    b.plate((x, 1.525, 1.400), 1.27, .45, .020, .07, PAINT)
    b.plate((x, -1.19, 1.385), .84, .40, .018, .07, PAINT)
    b.plate((x, -2.33, 1.375), .80, .40, .018, .07, PAINT)
    louvre_box(b, 1.83, 1.45)
    louvre_box(b, -1.20, 1.37)
    for y in (1.02, 1.40, 2.05):
        for z in (1.22, 1.57):
            b.bolts([(x + .018, y, z)], (1, 0, 0), .017, .012, STEEL, 6)
    for y, z in ((-.85, 1.25), (-.85, 1.52), (-1.53, 1.25), (-1.53, 1.52), (-1.99, 1.25), (-1.99, 1.50), (-2.66, 1.25), (-2.66, 1.47)):
        b.bolts([(x + .016, y, z)], (1, 0, 0), .014, .012, STEEL, 6)
    for z in (1.27, 1.53):
        b.cyl((x + .02, 2.165, z - .05), (x + .02, 2.165, z + .05), .018, PAINT, 6)       # hinges
    b.lathe([(.07, 0), (.07, .012), (.05, .02), (0, .02)], (x, .55, 1.50), (1, 0, 0), PAINT, 14)
    b.pipe([(x - .02, -.35, 1.60), (x + .04, -.35, 1.58), (x + .04, .15, 1.58), (x - .02, .15, 1.60)], .011, PAINT, 5)


def side_left(b):      # drawn on the right, mirrored over
    x = HALF
    # small hatches with rounded corners, a hinge in front and a clamp behind
    for y, z in ((1.80, 1.385), (.84, 1.385), (-.93, 1.42)):
        w, h = (.40, .33) if y > 0 else (.30, .33)
        b.plate((x, y, z), w, h, .022, .10, PAINT, bevel=.014)
        b.plate((x + .02, y, z), w - .10, h - .10, .010, .07, PAINT)
        for dz in (-.07, .07):
            b.box((x + .018, y + w / 2 + .02, z + dz), (.03, .07, .035), PAINT, .006)
        b.box((x + .022, y - w / 2 - .02, z), (.035, .10, .03), STEEL, .006)
    # tow cable, looped along the back half
    b.pipe([(x + .02, -.62, 1.55), (x + .025, -.98, 1.68), (x + .02, -1.35, 1.62), (x + .025, -1.70, 1.545), (x + .025, -2.05, 1.60), (x + .02, -2.45, 1.665), (x + .01, -2.66, 1.60)], .017, STEEL, 6)
    b.lathe([(.05, -.015), (.05, .015)], (x + .02, -.58, 1.52), (1, 0, 0), STEEL, 10)
    b.pipe([(x - .01, -.20, 1.27), (x + .035, -.22, 1.255), (x + .035, -.72, 1.235), (x - .01, -.74, 1.25)], .012, PAINT, 5)
    for y, z, r in ((.28, 1.50, .035), (-1.32, 1.35, .045), (-1.95, 1.37, .04), (-2.35, 1.30, .04), (.18, 1.27, .03)):
        b.lathe([(r, 0), (r, .018), (r * .6, .028), (0, .028)], (x, y, z), (1, 0, 0), PAINT, 10)
    for y in (-.45, -1.55, -2.70):
        b.box((x + .012, y, 1.47), (.03, .07, .03), PAINT, .006)


def front(b):
    # driver's hatch (left) with the pressed V, hinged at its top; the frame round it
    def slab(x, t, w, l, h, mat=PAINT, bev=.008, at=0.0):
        b.box(glacis(x, t, at + h / 2), (w, l, h), mat, bev, GR)
    hx = -.50
    b.plate(glacis(hx, .56), .92, 1.00, .018, .10, PAINT, GN, GD)
    out = [(-.37, .20), (.37, .20), (.38, .55), (.24, .84), (-.24, .84), (-.38, .55)]
    lo = [glacis(hx + x, t, .015) for x, t in out]
    hi = [glacis(hx + x * .92, .52 + (t - .52) * .92, .055) for x, t in out]
    b.loft([lo, hi], PAINT)
    for sx in (-1, 1):
        b.pipe([glacis(hx + sx * .27, .27, .058), glacis(hx + sx * .02, .77, .060)], .022, PAINT, 5)
        b.box(glacis(hx + sx * .20, .16, .05), (.05, .16, .05), PAINT, .01, GR)
    b.cyl(glacis(hx - .40, .10, .05), glacis(hx + .40, .10, .05), .026, PAINT, 8)
    slab(hx, .91, .30, .02, .035)
    # periscopes over the hatch
    for x, w in ((hx, .30), (hx + .34, .16), (hx - .34, .16)):
        b.box((x, 1.87, DECK + .045), (w, .15, .09), PAINT, .012)
        b.box((x, 1.948, DECK + .052), (w * .8, .01, .05), GLASS)
    # oval sight window between the hatch and the bolted plate
    b.plate(glacis(.06, .42), .33, .19, .035, .085, PAINT, GN, GD, .02)
    b.plate(glacis(.06, .42, .034), .23, .11, .008, .05, GLASS, GN, GD)
    b.hexa([glacis(-.11, .30, .02), glacis(.23, .30, .02), glacis(.21, .40, .075), glacis(-.09, .40, .075),
            glacis(-.11, .30, .035), glacis(.23, .30, .035), glacis(.21, .40, .090), glacis(-.09, .40, .090)][::1], PAINT)
    # the bolted plate on the right, with a round filler plate at its top
    b.plate(glacis(.62, .74), .80, 1.24, .012, .05, PAINT, GN, GD)
    b.lathe([(.23, 0), (.23, .012), (.20, .02), (0, .02)], glacis(.62, .27, .010), GN, PAINT, 22)
    b.bolts([glacis(x, t, .011) for x in (.27, .97) for t in (.22, .46, .70, .94, 1.18)] + [glacis(x, 1.30, .011) for x in (.45, .62, .79)], GN, .014, .012, STEEL, 6)
    b.bolts([glacis(x, t, .011) for x, t in ((.45, .85), (.45, 1.05), (.75, .62), (.62, .95))], GN, .016, .014, STEEL, 6)
    b.pipe([glacis(.80, .70, .03), glacis(.92, .92, .03)], .012, STEEL, 5)
    # splash boards near the bottom, on brackets
    for x0, x1 in ((-.98, -.05), (.10, .98)):
        b.box(glacis((x0 + x1) / 2, 1.17, .065), (x1 - x0, .035, .13), WOOD, .006, GR)
        for x in (x0 + .10, x1 - .10):
            b.box(glacis(x, 1.21, .045), (.03, .07, .09), PAINT, 0, GR)
    # spare tread grip plate, tow hooks, the lower plate's three eyes and round cover
    b.plate(glacis(-.62, 1.34), .40, .20, .014, .02, DARK, GN, GD)
    low = Vector((0, -.55, -.72)).normalized()                       # down the lower plate
    ln = Vector((0, .607, -.795))
    for x in (-.92, .92):
        c = glacis(x, 1.36, .0)
        b.pipe([c + GN * .0, c + GN * .09 + GD * .02, c + GN * .13 + GD * .09, c + GN * .06 + GD * .13], .024, PAINT, 6)
    for x in (-.70, 0, .70):
        c = Vector((x, 3.22, .97)) + low * .17 + ln * .005
        b.pipe([c - Vector((.075, 0, 0)), c + ln * .07 - Vector((.075, 0, 0)), c + ln * .095, c + ln * .07 + Vector((.075, 0, 0)), c + Vector((.075, 0, 0))], .019, PAINT, 6)
    b.lathe([(.10, 0), (.10, .014), (.08, .02), (0, .02)], Vector((-.10, 3.22, .97)) + low * .42, ln, PAINT, 16)


def deck(b):
    z = DECK
    # behind the turret: engine covers, filler caps and slatted grilles down the slope
    for x0, x1, y0, y1 in ((-.98, -.03, -1.30, -2.55), (.03, .98, -1.30, -2.55)):
        b.span((x0, y0, z - .004), (x1, y1, z + .018), PAINT, .006)
    for x0, x1 in ((-.90, -.12), (.12, .90)):
        b.span((x0, -1.95, z + .017), (x1, -2.48, z + .022), DARK)
        for k in range(8):
            y = -1.975 - k * .068
            b.hexa([(x0, y - .055, z + .020), (x1, y - .055, z + .020), (x1, y, z + .020), (x0, y, z + .020),
                    (x0, y - .062, z + .050), (x1, y - .062, z + .050), (x1, y - .035, z + .050), (x0, y - .035, z + .050)], PAINT)
        for x in (x0 - .012, x1 + .012, (x0 + x1) / 2):
            b.span((x - .012, -1.94, z + .015), (x + .012, -2.49, z + .056), PAINT)
    sl = Vector((0, -.65, -.36)).normalized()
    sn = Vector((0, -.36, .65)).normalized()
    top = Vector((0, -2.60, z))
    for x0, x1 in ((-.95, -.05), (.05, .95)):
        c = (x0 + x1) / 2
        r = Matrix.Rotation(math.atan2(.36, .65), 3, 'X')
        b.box(top + sl * .38 + sn * .006 + Vector((c, 0, 0)), (x1 - x0, .62, .022), PAINT, .006, r)
        b.box(top + sl * .38 + sn * .018 + Vector((c, 0, 0)), (x1 - x0 - .12, .50, .004), DARK, 0, r)
        for k in range(6):
            b.box(top + sl * (.17 + k * .084) + sn * .030 + Vector((c, 0, 0)), (x1 - x0 - .10, .045, .014), PAINT, 0, Matrix.Rotation(math.atan2(.36, .65) + .5, 3, 'X'))
    b.both(lambda s: b.lathe([(.10, 0), (.10, .03), (.075, .045), (0, .045)], (1.30, -1.55, 1.752), (0, 0, 1), PAINT, 14))
    b.both(lambda s: b.span((1.12, -1.85, 1.750), (1.44, -2.50, 1.770), PAINT, .006))
    b.both(lambda s: b.plate((1.28, .55, 1.753), .26, .95, .014, .05, PAINT, (0, 0, 1), (0, 1, 0)))
    b.both(lambda s: b.pipe([(1.44, 1.75, 1.75), (1.44, 1.75, 1.80), (1.44, 1.90, 1.80), (1.44, 1.90, 1.75)], .012, PAINT, 5))
    # shovel and crowbar strapped to the right-hand deck edge
    b.pipe([(1.44, -.10, 1.785), (1.44, -1.30, 1.785)], .013, STEEL, 6)


def tail(b):
    y = -3.25
    b.plate((0, y, 1.25), 1.20, .22, .016, .05, PAINT, (0, -1, 0))
    for x in (-.45, -.15, .15, .45):
        b.bolts([(x, y - .014, 1.33), (x, y - .014, 1.17)], (0, -1, 0), .014, .012, STEEL, 6)
    b.both(lambda s: b.box((1.40, y - .035, 1.27), (.16, .07, .10), PAINT, .01))
    b.both(lambda s: b.lathe([(.036, 0), (.036, .012), (0, .014)], (1.40, y - .07, 1.27), (0, -1, 0), GLASS, 10))
    n = Vector((0, -.894, -.447))
    for x in (-.75, .75):
        c = Vector((x, -3.13, .85))
        b.pipe([c - Vector((.07, 0, 0)), c + n * .08 - Vector((.07, 0, 0)), c + n * .11, c + n * .08 + Vector((.07, 0, 0)), c + Vector((.07, 0, 0))], .02, PAINT, 6)
    b.box((0, -3.20, .88), (.20, .14, .16), PAINT, .015)
    b.lathe([(.05, -.03), (.05, .03)], (0, -3.31, .86), (1, 0, 0), STEEL, 10)
    b.pipe([(-.95, y, 1.05), (-.95, y - .05, 1.05), (.95, y - .05, 1.05), (.95, y, 1.05)], .012, PAINT, 5)


def running_gear(b, s):
    for k, y in enumerate(WHEEL_Y):
        ya, za = y + .30, .56             # arms trail from their torsion bars
        b.cyl((IN - .02, ya, za), (1.10, ya, za), .085, PAINT, 8)
        b.hexa([(1.075, y - .05, WHEEL_Z - .05), (1.125, y - .05, WHEEL_Z - .05), (1.125, ya + .05, za - .06), (1.075, ya + .05, za - .06),
                (1.075, y - .05, WHEEL_Z + .05), (1.125, y - .05, WHEEL_Z + .05), (1.125, ya + .02, za + .07), (1.075, ya + .02, za + .07)], PAINT)
        if k in (0, 4, 5):                  # shock absorbers
            b.cyl((1.10, y + .10, .52), (1.10, y + .38, .93), .035, STEEL, 8)
    b.cyl((IN - .02, SPROCKET[0], SPROCKET[1]), (1.16, SPROCKET[0], SPROCKET[1]), .19, PAINT, 14)
    b.box((1.09, IDLER[0] - .16, IDLER[1] - .05), (.07, .40, .13), PAINT, .015)
    b.cyl((1.06, IDLER[0] - .28, .70), (1.22, IDLER[0] - .28, .70), .06, PAINT, 8)


# --- wheels and track ---------------------------------------------------------------------------
def disc_wheel(name, y, z, r, seg=20, ribs=12):
    """A pressed-steel wheel: wide tyre, dished disc with raised spokes, bolted hub."""
    p = Part(name, (0, y, z))
    x = TRACK_X
    w = .165
    p.lathe([(r - .045, -w), (r - .004, -w), (r, w - .012), (r - .012, w), (r - .045, w)], (x, y, z), (1, 0, 0), RUBBER, seg, cap=False)
    p.lathe([(r - .040, w - .001), (r - .064, w - .004), (r - .072, w - .030), (r * .30, w - .014), (r * .29, w + .014), (.052, w + .018), (.045, w + .055), (0, w + .058)],
            (x, y, z), (1, 0, 0), PAINT, seg, cap=False)
    p.lathe([(0, -w + .05), (r - .040, -w)], (x, y, z), (1, 0, 0), PAINT, 12, cap=False)
    for k in range(ribs):
        a = math.tau * (k + .5) / ribs
        d, t = Vector((0, math.cos(a), math.sin(a))), Vector((0, -math.sin(a), math.cos(a)))
        c = Vector((x + w - .026, y, z))
        r0, r1 = r * .40, r - .078
        up = Vector((.026, 0, 0))
        p.add([c + d * r0 - t * .018, c + d * r1 - t * .030, c + d * r1 + t * .030, c + d * r0 + t * .018,
               c + d * (r0 + .008) - t * .006 + up, c + d * (r1 - .012) - t * .012 + up * .8, c + d * (r1 - .012) + t * .012 + up * .8, c + d * (r0 + .008) + t * .006 + up],
              [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], PAINT)
    n = 6
    p.bolts([(x + w + .014, y + math.cos(k * math.tau / n) * r * .22, z + math.sin(k * math.tau / n) * r * .22) for k in range(n)], (1, 0, 0), .013, .014, STEEL, 5)
    return p


def sprocket():
    y, z, r = SPROCKET
    p = Part("Sprocket", (0, y, z))
    x = TRACK_X
    n = 10
    for off in (-.135, .105):
        ring = []
        for k in range(n * 4):
            a = math.tau * k / (n * 4)
            q = (r + .042, r + .036, r - .012, r - .012)[k % 4]
            ring.append((y + math.cos(a) * q, z + math.sin(a) * q))
        p.prism(ring, 'x', x + off, x + off + .030, STEEL)
    p.lathe([(.17, -.10), (.17, .136), (.205, .140), (.195, .155), (.11, .150), (.10, .185), (0, .195)], (x, y, z), (1, 0, 0), PAINT, 20, cap=False)
    p.bolts([(x + .150, y + math.cos(k * math.tau / 8) * .15, z + math.sin(k * math.tau / 8) * .15) for k in range(8)], (1, 0, 0), .014, .014, STEEL, 5)
    return p


def track_link():
    """One shoe at the origin, ground side down, the belt running along +Y."""
    p = Part("TrackLink")
    d, w = .1345, TRACK_W / 2
    k = d * .47
    # the plate, a cross rib underneath, the guide horn on top; ends are hidden by the next shoe
    v = [(-w, -k, -.016), (w, -k, -.016), (w, k, -.016), (-w, k, -.016), (-w, -k, .016), (w, -k, .016), (w, k, .016), (-w, k, .016)]
    p.add(v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], STEEL)
    p.add([(-w, -.034, -.015), (w, -.034, -.015), (w, .030, -.015), (-w, .030, -.015), (-w - .008, -.018, -.046), (w + .008, -.018, -.046), (w + .008, .010, -.046), (-w - .008, .010, -.046)],
          [(7, 6, 5, 4), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)], STEEL)
    p.add([(-.018, -.034, .015), (.018, -.034, .015), (.018, .034, .015), (-.018, .034, .015), (0, -.012, .072), (0, .012, .072)],
          [(0, 1, 4), (1, 2, 5, 4), (2, 3, 5), (3, 0, 4, 5)], STEEL)
    return p


def track_path():
    """The belt's line as (y, z) points: along the ground, up round the idler, back sagging on top
    of the road wheels and down round the sprocket."""
    t = .018
    pts = []
    idler, spr = (IDLER[0] * LONG, *IDLER[1:]), (SPROCKET[0] * LONG, *SPROCKET[1:])

    def arc(c, r, a0, a1, n):
        for k in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * k / n)
            pts.append((c[0] + math.cos(a) * r, c[1] + math.sin(a) * r))
    arc((WHEEL_Y[-1] * LONG, WHEEL_Z), WHEEL_R + t, -118, -90, 4)
    arc((WHEEL_Y[0] * LONG, WHEEL_Z), WHEEL_R + t, -90, -54, 5)
    arc(idler[:2], idler[2] + t, -54, 97, 14)
    top = WHEEL_Z + WHEEL_R + .055
    for y in (2.2, 1.8, 1.4, 1.0, .5, 0, -.5, -1.0, -1.5, -1.9, -2.2):
        end = idler[1] + idler[2] + t if y > 0 else spr[1] + spr[2] + t
        e = max(0.0, (abs(y) - 1.0) / 1.8)
        pts.append((y, top + (end - top) * e * e * .55))
    arc(spr[:2], spr[2] + t, 84, 242, 14)
    return pts


# --- the turret -----------------------------------------------------------------------------------
SLOT = .36                          # half the gap the guns work in
FRONT, BACK = 1.62, -1.76


def turret():
    t = Part("Turret", RING)
    # collar on the race
    t.lathe([(1.00, .035), (1.00, .15), (.96, .16)], RING, (0, 0, 1), PAINT, 36)
    t.bolts([(math.cos(a) * 1.0, RING.y + math.sin(a) * 1.0, 1.85) for a in [k * math.tau / 28 for k in range(28)]], (0, 0, 1), .014, .03, PAINT, 4)

    def outer(y, w, zt, z0=1.875):
        """Outline of the right-hand wall at y, bottom to top."""
        return [(w - .26, y, z0), (w - .08, y, z0 + .05), (w, y, z0 + .18), (w, y, zt - .20), (w - .10, y, zt - .03), (w - .16, y, zt)]
    rows = [(1.50, 1.16, 2.38, .10), (1.20, 1.24, 2.41, 0), (.25, 1.27, 2.46, 0)]

    def side(s):
        # the half beside the guns; its front plate leans back and is rounded into the side
        rings = []
        for y, w, zt, lean in rows:
            o = outer(y, w, zt)
            rings.append([(SLOT, y, 1.875)] + o + [(SLOT, y, zt)])
        f = [Vector(p) for p in rings[0]]
        nose = [Vector((SLOT + (p.x - SLOT) * .90, FRONT - (p.z - 1.875) * .17, p.z + (.012 if p.z < 2 else -.012))) for p in f]
        t.loft([nose] + rings, PAINT)
        cheek(t, s)
        # grab handle on the front plate, sheet roof with its overhanging rim
        t.pipe([(.78, 1.585, 2.02), (.78, 1.645, 2.03), (.78, 1.615, 2.20), (.78, 1.555, 2.21)], .012, PAINT, 5)
        t.hexa([(SLOT - .01, .20, 2.458), (1.15, .20, 2.458), (1.05, 1.56, 2.378), (SLOT - .01, 1.56, 2.378),
                (SLOT - .01, .20, 2.476), (1.15, .20, 2.476), (1.05, 1.56, 2.396), (SLOT - .01, 1.56, 2.396)], PAINT)
        # slot wall: ribs and the ammunition feed's cover, seen past the guns
        t.span((SLOT - .035, .40, 1.90), (SLOT + .01, 1.30, 1.99), DARK, .008)
        for y in (.45, 1.36):
            t.span((SLOT - .02, y - .02, 1.90), (SLOT + .01, y + .02, 2.36), PAINT)
    t.both(side)
    # the back half, across the whole width
    rings = []
    for y, w, zt in ((.25, 1.27, 2.46), (-.9, 1.25, 2.46), (-1.45, 1.17, 2.44), (BACK, 1.10, 2.42)):
        o = outer(y, w, zt)
        rings.append(o + [(-x, yy, z) for x, yy, z in reversed(o)])
    t.loft(rings, PAINT)
    # slot floor and the front sill under the guns
    t.span((-SLOT, .25, 1.86), (SLOT, 1.46, 1.905), DARK)
    t.hexa([(-SLOT, 1.42, 1.86), (SLOT, 1.42, 1.86), (SLOT, 1.60, 1.86), (-SLOT, 1.60, 1.86),
            (-SLOT, 1.42, 1.96), (SLOT, 1.42, 1.96), (SLOT, 1.58, 1.93), (-SLOT, 1.58, 1.93)], PAINT, .008)
    t.span((-SLOT, .24, 1.90), (SLOT, .262, 2.44), DARK)
    roof(t)
    rear(t)
    return t


def cheek(t, s):
    """The pressed fairing along the turret side: a hood in front, ribs and crossed panels behind."""
    back = [(-1.02, 1.52, 1.99), (-1.38, 1.37, 2.06), (-1.68, 1.09, 2.14)] if s < 0 else [(-.62, 1.52, 1.98), (-.80, 1.40, 2.00)]
    rows = [(1.40, 1.20, 2.12), (1.35, 1.32, 2.09), (1.24, 1.42, 2.07), (1.08, 1.495, 2.06), (.86, 1.535, 2.055), (.62, 1.55, 2.045), (.50, 1.55, 1.94)] + back
    rings = []
    for y, w, zb in rows:
        k = min(1.0, max(.25, (w - 1.12) / .40))
        top = 2.395 if y < 1.1 else 2.36
        z1 = zb + (2.17 - zb) * k if w > 1.22 else zb + .05
        q = min(1.10, w - .14)                  # the tail end sinks into the turret wall
        top = top if y > -1.3 else 2.38 if y > -1.6 else 2.28
        rings.append([(q, y, zb), (w - .015, y, zb), (w, y, zb + .02), (w, y, z1), (w - .035 * k, y, z1 + .055 * k), (w - .13 * k, y, z1 + .125 * k), (q + .03, y, max(top, z1 + .13 * k)), (q, y, max(top, z1 + .13 * k))])
    t.loft(rings, PAINT, smooth=True)
    x = 1.55
    # under the hood: the round-cornered lower wall with a crossed plate
    t.plate((1.262, .95, 1.985), .30, .14, .010, .02, PAINT)
    for a, c in (((.83, 1.93), (1.07, 2.04)), ((.83, 2.04), (1.07, 1.93))):
        t.pipe([(1.274, a[0], a[1]), (1.274, c[0], c[1])], .008, PAINT, 4)
    # pressed ribs, then the crossed panel
    for k in range(3):
        z = 1.985 + k * .062
        t.pipe([(x - .006, .44, z), (x + .004, .38, z), (x + .004, .10, z), (x - .006, .04, z)], .018, PAINT, 6)
    t.plate((x - .003, -.20, 2.07), .34, .23, .012, .02, PAINT)
    for a, c in (((-.35, 1.975), (-.05, 2.165)), ((-.35, 2.165), (-.05, 1.975))):
        t.pipe([(x + .010, a[0], a[1]), (x + .010, c[0], c[1])], .010, PAINT, 4)
    if s < 0:
        for k in range(3):
            z = 2.02 + k * .055
            t.pipe([(x - .014, -.44, z), (x - .006, -.50, z), (x - .035, -.98, z + .01), (x - .05, -1.04, z + .01)], .014, PAINT, 6)
        return
    # right side, behind the fairing: the electronics bay with its slatted door
    t.span((1.05, -.80, 1.93), (1.30, -1.62, 2.36), PAINT, .015)
    t.span((1.295, -.86, 1.99), (1.304, -1.34, 2.30), DARK)
    for k in range(6):
        z = 2.015 + k * .05
        t.hexa([(1.298, -1.34, z), (1.322, -1.34, z - .012), (1.322, -.86, z - .012), (1.298, -.86, z),
                (1.298, -1.34, z + .022), (1.322, -1.34, z + .006), (1.322, -.86, z + .006), (1.298, -.86, z + .022)], PAINT)
    t.plate((1.30, -1.48, 2.145), .20, .34, .012, .03, PAINT)


def roof(t):
    z = 2.46
    # commander's cupola on the left: ring of vision blocks, hatch, infra-red searchlight
    c = Vector((-.70, -.34, z - .01))
    t.lathe([(.46, 0), (.46, .045), (.40, .075), (.345, .105), (.345, .15), (.30, .165), (0, .175)], c, (0, 0, 1), PAINT, 26)
    for a in (-60, 0, 60):
        r = Matrix.Rotation(math.radians(-a), 3, 'Z')
        p = c + r @ Vector((0, .385, .105))
        t.box(p, (.19, .10, .09), PAINT, .012, r)
        t.box(p + r @ Vector((0, .051, .006)), (.14, .008, .05), GLASS, 0, r)
    t.box(c + Vector((0, -.34, .15)), (.24, .09, .05), PAINT, .012)
    t.pipe([c + Vector(q) for q in ((-.09, .0, .17), (-.09, .0, .205), (.09, .0, .205), (.09, .0, .17))], .010, PAINT, 5)
    lamp = c + Vector((0, .40, .30))
    t.cyl(lamp - Vector((0, 0, .16)), lamp, .022, PAINT, 6)
    t.lathe([(.05, -.10), (.10, -.03), (.108, .05), (.095, .055)], lamp, (0, 1, 0), PAINT, 14)
    t.cyl(lamp + Vector((0, .02, 0)), lamp + Vector((0, .048, 0)), .094, GLASS, 14)
    # operators' hatch on the right with its pressed lid and grab bar
    c = Vector((.72, -.42, z - .006))
    t.lathe([(.37, 0), (.37, .05), (.335, .055), (.335, .085), (.27, .125), (.12, .14), (0, .14)], c, (0, 0, 1), PAINT, 24)
    t.pipe([c + Vector(q) for q in ((-.10, 0, .13), (-.10, 0, .17), (.10, 0, .17), (.10, 0, .13))], .011, PAINT, 5)
    t.box(c + Vector((0, -.38, .04)), (.22, .08, .06), PAINT, .012)
    # sight heads in front of the hatches, a fan's round hood each side further forward
    for x, y, w in ((-.22, .06, .18), (.24, .02, .24)):
        t.box((x, y, z + .06), (w, .20, .13), PAINT, .015)
        t.box((x, y + .102, z + .068), (w * .74, .008, .075), GLASS)
    for x in (-.80, .84):
        t.lathe([(.12, 0), (.12, .05), (.10, .066), (0, .07)], (x, .62, 2.452), (0, 0, 1), PAINT, 16)
    t.both(lambda s: t.pipe([(1.02, .10, 2.45), (1.02, .10, 2.51), (1.02, -.02, 2.51), (1.02, -.02, 2.45)], .012, PAINT, 5))
    for x0, x1, y0, y1 in ((.42, 1.0, .32, .46), (-1.0, -.42, .32, .46)):
        t.span((x0, y0, 2.462), (x1, y1, 2.482), PAINT, .004)
    # low boxes beside the radar, the sheet deck it stands on
    t.span((-.62, -.95, z - .01), (.62, -1.72, z + .012), PAINT, .006)
    t.span((-1.02, -1.02, 2.43), (-.66, -1.62, 2.57), PAINT, .012)
    t.span((.68, -1.05, 2.43), (1.0, -1.60, 2.53), PAINT, .012)
    for y in (-1.15, -1.48):
        t.box((-1.024, y, 2.53), (.014, .04, .06), STEEL)
    # whip antenna
    t.lathe([(.045, 0), (.045, .05), (.024, .07), (.020, .16), (.008, .20)], (1.0, -1.66, 2.42), (0, 0, 1), DARK, 8)
    t.cyl((1.0, -1.66, 2.60), (1.0, -1.74, 4.1), .006, DARK, 4)


def rear(t):
    y = BACK
    # stowage bins on the back wall, a slatted air outlet between them
    for x0, x1 in ((-1.00, -.38), (.42, 1.00)):
        t.span((x0, y + .02, 1.93), (x1, y - .26, 2.32), PAINT, .015)
        t.span((x0 - .008, y + .01, 2.26), (x1 + .008, y - .27, 2.285), PAINT)
        for x in (x0 + .14, x1 - .14):
            t.box((x, y - .268, 2.235), (.035, .02, .08), STEEL)
    t.span((-.32, y - .004, 1.98), (.36, y + .02, 2.34), DARK)
    for k in range(7):
        z = 2.0 + k * .048
        t.hexa([(-.32, y - .03, z - .008), (.36, y - .03, z - .008), (.36, y + .002, z), (-.32, y + .002, z),
                (-.32, y - .03, z + .008), (.36, y - .03, z + .008), (.36, y + .002, z + .022), (-.32, y + .002, z + .022)], PAINT)


def gun():
    g = Part("Gun", TRUNNION)
    c = TRUNNION
    g.cyl((-SLOT - .01, c.y, c.z), (SLOT + .01, c.y, c.z), .085, DARK, 14)
    # cradle: two cheek plates with the receivers stacked between them
    for s in (-1, 1):
        g.prism([(.48, 2.0), (.48, 2.36), (1.02, 2.40), (1.34, 2.36), (1.40, 2.05), (1.20, 1.95), (.66, 1.95)], 'x', s * .245 - .012, s * .245 + .012, PAINT, .004)
        g.lathe([(.12, -.03), (.12, .03)], (s * .255, c.y, c.z), (1, 0, 0), PAINT, 14)
    for (mx, my, mz) in MUZZLES:
        g.box((mx, .86, mz), (.095, .80, .135), GUN, .010)
        g.box((mx, .80, mz + .075), (.06, .40, .03), GUN, .006)
        s = 1 if mx > 0 else -1
        # barrel in its water jacket with the clamps, the hose beside it, the flash hider
        g.lathe([(.040, 1.24), (.040, 1.42), (.030, 1.46), (.030, my - .72), (.034, my - .715), (.034, my - .66), (.026, my - .65), (.024, my - .17),
                 (.022, my - .16), (.036, my - .015), (.036, my), (.020, my), (.015, my - .10), (0, my - .10)], (mx, 0, mz), (0, 1, 0), GUN, 8, cap=False)
        g.pipe([(mx + s * .015, 1.22, mz - .055), (mx + s * .012, 1.50, mz - .052), (mx + s * .012, my - .50, mz - .050), (mx, my - .40, mz - .022)], .017, GUN, 5)
        for y in (1.75, my - .95, my - .55):
            g.box((mx + s * .006, y, mz - .025), (.075, .03, .115), GUN, .006)
    # braces tying the four barrels together
    for y in (2.12, 2.52):
        for z, w in ((2.02, .175), (2.33, .13)):
            g.box((0, y, z), (w * 2, .035, .05), PAINT, .006)
        for s in (-1, 1):
            g.pipe([(s * .165, y, 2.03), (s * .06, y, 2.175), (s * .125, y, 2.32)], .016, PAINT, 5)
    # water pipes and the spent-case chutes under and between the guns
    for s in (-1, 1):
        g.pipe([(s * .07, .55, 2.17), (s * .07, 1.30, 2.18), (s * .045, 1.62, 2.18), (s * .10, 1.86, 2.10)], .030, PAINT, 8)
        g.pipe([(s * .30, 1.05, 2.02), (s * .30, 1.36, 2.00), (s * .295, 1.52, 1.98)], .042, DARK, 8)
    g.hexa([(-.20, 1.10, 1.925), (.20, 1.10, 1.925), (.20, 1.70, 1.915), (-.20, 1.70, 1.915), (-.20, 1.10, 1.94), (.20, 1.10, 1.94), (.20, 1.70, 1.93), (-.20, 1.70, 1.93)], PAINT)
    return g


def radar():
    r = Part("Radar", RADAR)
    a = RADAR
    r.lathe([(.36, -.005), (.36, .05), (.31, .06), (.31, .12), (.26, .14), (0, .14)], a, (0, 0, 1), PAINT, 24)
    r.bolts([a + Vector((math.cos(k * math.tau / 10) * .335, math.sin(k * math.tau / 10) * .335, .045)) for k in range(10)], (0, 0, 1), .014, .014, STEEL, 5)
    p = DISH_AT
    for s in (-1, 1):
        # channel-section uprights, a brace behind each
        x = s * .30
        r.hexa([(x - .022, a.y - .07, a.z + .10), (x + .022, a.y - .07, a.z + .10), (x + .022, a.y + .07, a.z + .10), (x - .022, a.y + .07, a.z + .10),
                (x - .022, p.y - .045, p.z + .05), (x + .022, p.y - .045, p.z + .05), (x + .022, p.y + .045, p.z + .05), (x - .022, p.y + .045, p.z + .05)], PAINT, .006)
        r.pipe([(x, a.y - .30, a.z + .08), (x, p.y - .05, p.z - .16)], .020, PAINT, 6)
        r.box((x, a.y - .30, a.z + .08), (.07, .09, .09), PAINT, .01)
        r.lathe([(.07, -.035), (.07, .035)], (x, p.y, p.z), (1, 0, 0), PAINT, 14)
    r.pipe([(-.29, a.y - .17, a.z + .40), (.29, a.y - .17, a.z + .40)], .016, PAINT, 6)
    r.box((0, a.y - .04, a.z + .20), (.26, .24, .16), PAINT, .02)
    # wave guide looping up to the dish
    r.pipe([(.12, a.y - .10, a.z + .25), (.20, a.y - .24, a.z + .40), (.21, a.y - .27, a.z + .58), (.14, p.y - .20, p.z - .02)], .017, DARK, 6)
    return r


def dish():
    d = Part("Dish", DISH_AT)
    p = DISH_AT
    f = p.y + .30                    # the face of the drum
    c = (p.x, 0, p.z + .04)
    d.lathe([(.535, f - .20), (.535, f - .012), (.522, f)], c, (0, 1, 0), PAINT, 32, cap=False)
    d.lathe([(.522, f), (.515, f + .002), (.30, f + .012), (0, f + .016)], c, (0, 1, 0), DISH, 32, cap=False)
    d.lathe([(.548, f - .20), (.548, f - .165), (.534, f - .163)], c, (0, 1, 0), PAINT, 32, cap=False)
    d.lathe([(.12, f - .50), (.20, f - .49), (.34, f - .36), (.50, f - .225), (.548, f - .20)], c, (0, 1, 0), PAINT, 32, cap=False)
    for k in range(16):
        a = k * math.tau / 16
        d.box((c[0] + math.cos(a) * .540, f - .10, c[2] + math.sin(a) * .540), (.012, .15, .022), PAINT, 0, Matrix.Rotation(-a, 3, 'Y'))
    # gearbox and drive on the back, trunnions into the uprights
    d.box((0, p.y - .20, p.z + .02), (.34, .26, .30), PAINT, .03)
    d.box((0, p.y - .36, p.z + .06), (.20, .10, .20), PAINT, .02)
    d.cyl((-.30, p.y, p.z), (.30, p.y, p.z), .045, PAINT, 10)
    d.lathe([(.12, .33), (.13, .345), (.13, .42), (.10, .44), (0, .44)], p, (1, 0, 0), PAINT, 16)
    return d


def all_parts():
    """[(Part, parent part name or None)]; one wheel of each sort stands for its whole axle."""
    out = [(body(), None), (disc_wheel("Road", WHEEL_Y[2], WHEEL_Z, WHEEL_R), None),
            (disc_wheel("Idler", IDLER[0], IDLER[1], IDLER[2], 16, 8), None), (sprocket(), None), (track_link(), None),
            (turret(), None), (gun(), "Turret"), (radar(), "Turret"), (dish(), "Radar")]
    for p, _ in out:
        y = p.origin.y
        if p.name in ("Road", "Idler", "Sprocket"):
            p.bm.transform(Matrix.Translation((0, y * (LONG - 1), 0)))
        elif p.name != "TrackLink":
            p.bm.transform(Matrix.Diagonal((1, LONG, 1, 1)))
        p.origin = Vector((p.origin.x, y * LONG, p.origin.z))
    return out

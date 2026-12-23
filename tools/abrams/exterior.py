"""The outside of the M1A1, measured off the US Army five-view (abrams_sheet.gif, 1200 x 1855 px,
116.7 px per metre: 7.92 m hull, 3.66 m over the skirts, 4.58 m of track on the ground all agree).

Side view: y = (px - 497) / 116.7, z = (382.5 - py) / 116.7.
Top view:  y = (705.5 - px) / 116.7, x = (1138.5 - py) / 116.7 (the turret isn't symmetrical).
Front view: x from the gun's centre line, z = (1817 - py) / 116.7.
"""
import math
from mathutils import Vector, Matrix
from shapes import Part

PAINT, RUBBER, STEEL, GLASS, GRILLE, CANVAS, DARK = "Paint", "Rubber", "Steel", "Glass", "Grille", "Canvas", "Dark"
RING = Vector((0, 0.12, 1.53))
TRUNNION = Vector((0, 1.50, 1.90))
MUZZLE_Y = 5.96
CUPOLA = Vector((0.48, -0.30, 2.39))
M2_PIVOT = Vector((0.44, 0.12, 2.715))
WHEEL_R, WHEEL_Z = 0.3175, 0.42
WHEEL_Y = [2.052, 1.148, 0.446, -0.290, -1.024, -1.765, -2.545]
SPROCKET = (-3.218, 0.87)
IDLER = (3.17, 0.90)
TRACK_X, TRACK_W, PITCH = 1.4225, 0.60, 0.1937
LINKS = 78


def hull():
    b = Part("Body")
    # the tub between the tracks
    b.prism([(3.95, 1.21), (3.30, 0.69), (2.85, 0.44), (-3.30, 0.44), (-3.55, 0.60), (-3.79, 1.02), (-3.79, 1.40),
             (2.3, 1.40), (3.69, 1.262)], 'x', -1.085, 1.085, PAINT)
    # the upper hull: engine deck, turret deck, glacis falling to flat fenders at the sides
    rows = [(-3.79, 1.71, 1.71, 1.34), (-2.31, 1.71, 1.71, 1.34), (-1.22, 1.50, 1.50, 1.34), (1.25, 1.50, 1.52, 1.34),
            (2.30, 1.41, 1.415, 1.34), (3.00, 1.41, 1.340, 1.34 - 0.03), (3.45, 1.385, 1.292, 1.27), (3.69, 1.31, 1.266, 1.24)]
    b.loft([[(-1.75, y, zb), (-1.75, y, zo), (-1.03, y, zi), (1.03, y, zi), (1.75, y, zo), (1.75, y, zb)]
            for y, zo, zi, zb in rows], PAINT)
    for s in (-1, 1):
        # mud flaps, hinged on the fenders
        b.hexa([(s * 1.42 + dx, y, z) for dx, y, z in
                [(-.33, 3.70, 1.27), (.33, 3.70, 1.27), (.33, 3.90, 1.00), (-.33, 3.90, 1.00),
                 (-.33, 3.72, 1.29), (.33, 3.72, 1.29), (.33, 3.93, 1.02), (-.33, 3.93, 1.02)]], RUBBER)
        b.span((s * 1.10, 3.66, 1.285), (s * 1.75, 3.73, 1.315), PAINT, 0.008)
        # headlight clusters on the glacis, with their guards
        b.box((s * 0.86, 3.62, 1.315), (0.24, 0.14, 0.11), PAINT, 0.015)
        b.cyl((s * 0.91, 3.685, 1.315), (s * 0.91, 3.705, 1.315), 0.045, GLASS, 10)
        b.cyl((s * 0.81, 3.685, 1.315), (s * 0.81, 3.70, 1.315), 0.028, GLASS, 8)
        b.pipe([(s * 0.98, 3.54, 1.27), (s * 0.98, 3.74, 1.26), (s * 0.98, 3.74, 1.40), (s * 0.74, 3.74, 1.40),
                (s * 0.74, 3.74, 1.26)], 0.012, PAINT, 5)
        # towing eyes on the nose
        b.box((s * 0.62, 3.83, 1.13), (0.07, 0.24, 0.16), PAINT, 0.02)
        b.lathe([(0.075, -0.03), (0.075, 0.03)], (s * 0.62, 3.95, 1.10), (1, 0, 0), PAINT, 10)
        b.lathe([(0.035, -0.033), (0.035, 0.033)], (s * 0.62, 3.95, 1.10), (1, 0, 0), DARK, 8)
        b.box((s * 0.62, -3.86, 0.78), (0.07, 0.20, 0.16), PAINT, 0.02)
        # tail light boxes hung on the rear corners
        b.span((s * 1.42, -3.93, 1.42), (s * 1.74, -3.78, 1.70), PAINT, 0.012)
        b.lathe([(0.10, 0), (0.115, 0.03), (0.085, 0.055)], (s * 1.60, -3.92, 1.57), (0, -1, 0), PAINT, 12)
        b.cyl((s * 1.60, -3.965, 1.57), (s * 1.60, -3.98, 1.57), 0.07, GLASS, 10)
        b.span((s * 1.12, -3.86, 1.10), (s * 1.74, -3.79, 1.36), PAINT, 0.01)
        # fuel fillers and lifting eyes
        b.lathe([(0.12, 0), (0.12, 0.025), (0.09, 0.04), (0.0, 0.04)], (s * 1.55, -3.55, 1.71), (0, 0, 1), PAINT, 14)
        b.lathe([(0.075, 0), (0.075, 0.03), (0.0, 0.03)], (s * 1.45, 1.55, 1.485), (0, 0, 1), PAINT, 10)
        # hull lifting eyes and tow cable clips along the deck edge
        for y in (2.78, -1.60, -2.90):
            b.box((s * 1.62, y, 1.415 if y > 0 else 1.725 if y < -2.31 else 1.60), (0.05, 0.12, 0.07), PAINT, 0.012)
    # engine deck: covers, the seam between them, the slotted top grille on the left
    for x0, x1, y0, y1 in ((-1.02, -0.02, -2.33, -3.05), (0.02, 1.02, -2.33, -3.05), (-1.02, -0.02, -3.08, -3.76),
                           (0.02, 1.02, -3.08, -3.76), (1.06, 1.46, -2.40, -3.30), (-1.46, -1.06, -2.40, -3.30)):
        b.span((x0, y0, 1.70), (x1, y1, 1.722), PAINT, 0.006)
    for x in (-0.80, -0.22, 0.22, 0.80):
        for y in (-2.45, -2.93, -3.20, -3.64):
            b.bolts([(x, y, 1.722)], (0, 0, 1), 0.016, 0.01, PAINT, 5)
    for x in (-0.52, 0.52):
        for y in (-2.70, -3.42):
            b.pipe([(x - 0.09, y, 1.72), (x - 0.09, y, 1.755), (x + 0.09, y, 1.755), (x + 0.09, y, 1.72)], 0.008, PAINT, 4)
    slope = math.atan2(0.21, 1.09)
    # intake grille on the sloping step behind the turret, left
    for k in range(9):
        y = -1.33 - k * 0.10
        z = 1.50 + (-1.22 - y) * 0.21 / 1.09
        b.box((-1.60, y, z + 0.012), (0.26, 0.05, 0.02), GRILLE, 0, Matrix.Rotation(-slope, 3, 'X'))
    b.span((-1.74, -1.27, 1.505), (-1.46, -1.29, 1.535), PAINT)
    # rear: two exhaust grille doors full of slats, the frame round them, the pintle
    b.span((-1.085, -3.80, 1.46), (1.085, -3.90, 1.70), PAINT, 0.02)
    for x0, x1 in ((-1.03, -0.03), (0.03, 1.03)):
        b.span((x0, -3.79, 0.99), (x1, -3.81, 1.45), DARK)
        for a, c in (((x0, 0.99), (x0 + 0.04, 1.45)), ((x1 - 0.04, 0.99), (x1, 1.45)), ((x0, 0.99), (x1, 1.03)), ((x0, 1.41), (x1, 1.45))):
            b.span((a[0], -3.80, a[1]), (c[0], -3.87, c[1]), PAINT)
        for k in range(8):
            z = 1.055 + k * 0.047
            b.hexa([(x0 + .04, -3.815, z), (x1 - .04, -3.815, z), (x1 - .04, -3.86, z - .022), (x0 + .04, -3.86, z - .022),
                    (x0 + .04, -3.815, z + .012), (x1 - .04, -3.815, z + .012), (x1 - .04, -3.86, z - .010), (x0 + .04, -3.86, z - .010)][::1], GRILLE)
        for k in (1, 2, 3):
            x = x0 + (x1 - x0) * k / 4
            b.span((x - .008, -3.81, 1.03), (x + .008, -3.868, 1.41), GRILLE)
    b.box((0, -3.80, 0.84), (0.26, 0.10, 0.24), PAINT, 0.02)
    b.box((0, -3.91, 0.84), (0.09, 0.16, 0.12), PAINT, 0.02)
    b.lathe([(0.055, -0.03), (0.055, 0.03)], (0, -4.0, 0.82), (1, 0, 0), PAINT, 10)
    b.pipe([(0.02, -3.88, 1.03), (0.02, -3.94, 1.20), (0.02, -3.88, 1.58)], 0.012, PAINT, 5)
    # turret race: what shows of it under the turret
    b.lathe([(1.22, 0), (1.22, 0.05), (1.10, 0.05)], (0, RING.y, 1.49), (0, 0, 1), DARK, 32)
    skirts(b)
    suspension(b)
    return b


def driver_hatch():
    b = Part("DriverHatch")
    # driver: the hatch under the gun, his three periscopes
    b.lathe([(0.40, 0), (0.40, 0.025), (0.36, 0.045), (0.0, 0.05)], (0, 1.72, 1.475), (0, 0.105, 1), PAINT, 20)
    for a in (-38, 0, 38):
        r = Matrix.Rotation(math.radians(-a), 3, 'Z')
        c = Vector((0, 1.72, 0)) + r @ Vector((0, 0.40, 0))
        b.box((c.x, c.y, 1.525), (0.24, 0.11, 0.10), PAINT, 0.012, r)
        c2 = c + r @ Vector((0, 0.052, 0))
        b.box((c2.x, c2.y, 1.535), (0.19, 0.015, 0.055), GLASS, 0, r)
    return b


def skirts(b):
    px = lambda v: (v - 497) / 116.7
    joints = [px(v) for v in (678.5, 587, 513, 406, 340, 186)]
    for s in (-1, 1):
        def panel(poly, t, bevel=0.0):
            x = s * 1.829
            b.prism(poly, 'x', x - s * t, x, PAINT, bevel)
        g = 0.006
        panel([(joints[0] + g, 0.71), (3.44, 0.73), (3.70, 1.18), (3.66, 1.26), (3.10, 1.385), (joints[0] + g, 1.395)], 0.065, 0.006)
        for k in range(5):
            t = 0.065 if k < 2 else 0.02
            z1 = 1.40 if k < 3 else 1.385
            panel([(joints[k + 1] + g, 0.69), (joints[k] - g, 0.70), (joints[k] - g, z1), (joints[k + 1] + g, z1)], t)
        panel([(-2.67, 0.69), (-2.67, 1.38), (-3.79, 1.385), (-3.79, 1.17), (-3.02, 1.17), (-2.90, 1.12), (-2.845, 1.0),
               (-2.82, 0.84), (-2.76, 0.73)], 0.02)
        # brackets on the top edge, latches low down on the joints, the fender lip behind
        for v in (678.5, 587, 513, 406, 340, 236):
            y = px(v)
            b.box((s * 1.80, y - 0.05, 1.42), (0.09, 0.15, 0.05), PAINT, 0.01)
            b.bolts([(s * 1.83, y - 0.09, 1.355), (s * 1.83, y - 0.01, 1.355)], (s, 0, 0), 0.014, 0.012, PAINT, 5)
        for k in (0, 2, 4):
            b.box((s * 1.835, joints[k], 0.885), (0.03, 0.09, 0.16), PAINT, 0.008)
            b.bolts([(s * 1.85, joints[k], 0.92)], (s, 0, 0), 0.02, 0.012, STEEL, 5)
        b.span((s * 1.72, -3.79, 1.345), (s * 1.81, 3.0, 1.375), PAINT)


def suspension(b):
    for s in (-1, 1):
        for k, y in enumerate(WHEEL_Y):
            # the arm trails from its torsion bar housing on the hull to the wheel
            ya, za = y + 0.44, 0.60
            b.cyl((s * 1.07, ya, za), (s * 1.20, ya, za), 0.10, PAINT, 8)
            b.hexa([(s * 1.12 - .04, y - .06, WHEEL_Z - .05), (s * 1.12 + .04, y - .06, WHEEL_Z - .05),
                    (s * 1.12 + .04, ya + .06, za - .07), (s * 1.12 - .04, ya + .06, za - .07),
                    (s * 1.12 - .04, y - .06, WHEEL_Z + .06), (s * 1.12 + .04, y - .06, WHEEL_Z + .06),
                    (s * 1.12 + .04, ya + .02, za + .08), (s * 1.12 - .04, ya + .02, za + .08)], PAINT)
        for y in (1.62, -1.50):
            b.lathe([(0.02, 0), (0.09, 0), (0.09, 0.10), (0.02, 0.10)], (s * 1.24 - 0.05, y, 1.13), (1, 0, 0), RUBBER, 12)
            b.cyl((s * 1.06, y, 1.13), (s * 1.24, y, 1.13), 0.04, PAINT, 6)
        # final drive housing, and the arm that holds the idler
        b.cyl((s * 1.05, SPROCKET[0], SPROCKET[1]), (s * 1.30, SPROCKET[0], SPROCKET[1]), 0.23, PAINT, 14)
        b.box((s * 1.12, IDLER[0] - 0.2, IDLER[1] - 0.05), (0.10, 0.55, 0.16), PAINT, 0.02)


def wheel(name, x, y, z, s):
    """One road wheel station: outer and inner disc with a gap for the track's guide horns."""
    p = Part(name, (x, y, z))
    r = WHEEL_R
    for off, face in ((0.105, 1), (-0.255, -1)):
        a = x + s * off
        t = 0.15
        # tyre
        p.lathe([(r - .055, 0), (r - .008, .004), (r, .018), (r, t - .018), (r - .008, t - .004), (r - .055, t)], (a, y, z), (s, 0, 0), RUBBER, 24, cap=False)
        if face > 0:      # the dished outer disc, with its hub
            p.lathe([(r - .052, t - .012), (r - .075, t - .010), (r - .095, t - .050), (.165, t - .080), (.150, t - .055), (.088, t - .050), (.082, t + .012), (.060, t + .024), (0, t + .026)],
                    (a, y, z), (s, 0, 0), PAINT, 24, cap=False)
            p.bolts([(a + s * (t - .055), y + math.cos(k * math.tau / 10) * .120, z + math.sin(k * math.tau / 10) * .120) for k in range(10)],
                    (s, 0, 0), .014, .016, STEEL, 5)
        else:
            p.lathe([(r - .052, .012), (0, .05)], (a, y, z), (s, 0, 0), PAINT, 16)
    return p


def sprocket(name, x, s):
    y, z = SPROCKET
    p = Part(name, (x, y, z))
    n = 11
    for off in (0.165, -0.235):
        ring = []
        for k in range(n * 4):
            a = math.tau * k / (n * 4)
            rr = (0.375, 0.345, 0.285, 0.345)[k % 4]
            ring.append((y + math.cos(a) * rr, z + math.sin(a) * rr))
        p.prism(ring, 'x', x + s * off, x + s * (off + 0.05), STEEL)
    p.lathe([(0.24, -0.22), (0.24, 0.20), (0.27, 0.215), (0.25, 0.225), (0.215, 0.19), (0.13, 0.19), (0.12, 0.235), (0.0, 0.245)], (x, y, z), (s, 0, 0), PAINT, 22)
    p.bolts([(x + s * .19, y + math.cos(k * math.tau / 10) * .165, z + math.sin(k * math.tau / 10) * .165) for k in range(10)], (s, 0, 0), .014, .016, STEEL, 5)
    return p


def track_link():
    """One shoe of the T158 track, lying at the origin: outside (ground) down, running along +Y."""
    p = Part("TrackLink")
    h = 0.050
    w, d = TRACK_W / 2, PITCH
    for s in (-1, 1):
        p.span((s * .035, -d * .43, -h * .45), (s * (w - .035), d * .43, h * .45), STEEL)
        p.hexa([(s * .165 + sx * a, sy * c, zz) for zz, a, c in ((-h * .45 - .034, .095, .062), (-h * .45, .112, .076))
                for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))], RUBBER)
        # end connector joining this shoe to the next one
        p.hexa([(s * (w + .002) + sx * .026, d * .5 + sy * .072, zz) for zz in (-.036, .030) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))], STEEL)
    p.span((-.032, d * .5 - .06, -.034), (.032, d * .5 + .06, .028), STEEL)
    p.hexa([(-.028, d * .5 - .050, .028), (.028, d * .5 - .050, .028), (.028, d * .5 + .050, .028), (-.028, d * .5 + .050, .028),
            (-.012, d * .5 - .022, .112), (.012, d * .5 - .022, .112), (.012, d * .5 + .022, .112), (-.012, d * .5 + .022, .112)], STEEL)
    return p


def track_path(step=0.02):
    """The line the shoes follow, as evenly spaced (y, z) points: from under the rear wheel forward
    round the idler, back over the rollers and round the sprocket. TankView walks the same line."""
    t = 0.045
    # circles passed on the way (centre y, z, radius); the belt runs round them all clockwise
    c = [(WHEEL_Y[-1], WHEEL_Z, WHEEL_R + t), (WHEEL_Y[0], WHEEL_Z, WHEEL_R + t), (IDLER[0], IDLER[1], WHEEL_R + t),
         (1.62, 1.13, 0.09 + t), (-1.50, 1.13, 0.09 + t), (SPROCKET[0], SPROCKET[1], 0.315 + t)]
    pts = []
    n = len(c)
    for i in range(n):
        (y0, z0, r0), (y1, z1, r1) = c[i - 1], c[i]
        (y2, z2, r2) = c[(i + 1) % n]
        a0 = _tangent(y0, z0, r0, y1, z1, r1)
        a1 = _tangent(y1, z1, r1, y2, z2, r2)
        while a1 < a0 - math.pi:
            a1 += math.tau
        while a1 > a0 + math.pi:
            a1 -= math.tau
        m = max(1, int(abs(a1 - a0) / 0.12))
        for k in range(m + 1):
            a = a0 + (a1 - a0) * k / m
            pts.append((y1 + math.cos(a) * r1, z1 + math.sin(a) * r1))
    return pts


def _tangent(y0, z0, r0, y1, z1, r1):
    """The angle on both circles where a belt running from the first to the second leaves / meets
    them (the belt keeps them on its left)."""
    d = math.hypot(y1 - y0, z1 - z0)
    return math.atan2(z1 - z0, y1 - y0) - math.pi / 2 + math.asin(max(-1, min(1, (r1 - r0) / d))) * -1


def turret():
    t = Part("Turret", RING)
    R = dict(  # right side, then left: lower edge front to back, then the roof edge
        lo=[(.393, 2.17, 1.64), (.76, 2.20, 1.645), (1.637, 1.74, 1.68), (1.69, .45, 1.57), (1.55, -1.99, 1.74), (1.50, -2.27, 1.84)],
        hi=[(.393, 2.05, 2.235), (.60, 1.90, 2.24), (1.328, 1.547, 2.26), (1.264, .30, 2.375), (1.20, -1.99, 2.377), (1.17, -2.09, 2.30)])
    L = dict(
        lo=[(-.249, 2.17, 1.64), (-.61, 2.17, 1.645), (-1.564, 1.42, 1.68), (-1.62, .45, 1.57), (-1.50, -1.99, 1.74), (-1.45, -2.27, 1.84)],
        hi=[(-.249, 2.05, 2.235), (-.42, 1.90, 2.24), (-1.234, 1.255, 2.27), (-1.21, .30, 2.375), (-1.17, -1.99, 2.377), (-1.14, -2.09, 2.30)])
    v = []
    f = []
    for side, s in ((R, 1), (L, -1)):
        o = len(v)
        v += side["lo"] + side["hi"]
        x = side["lo"][0][0]
        v += [(x, 2.288, 1.90), (side["lo"][1][0], 2.245, 1.80)]      # the knuckle by the gun
        q = [(12, 13, 7, 6), (0, 1, 13, 12), (13, 1, 2), (13, 2, 8, 7), (2, 3, 9, 8), (3, 4, 10, 9), (4, 5, 11, 10)]
        f += [tuple(o + i for i in (c if s > 0 else c[::-1])) for c in q]
    n = 14
    # roof: the front slope and the flat behind, and the rear plate with its knuckle
    f += [(6, 7, 8, 9, n + 9, n + 8, n + 7, n + 6), (9, 10, n + 10, n + 9), (10, 11, n + 11, n + 10)]
    v += [(1.52, -2.32, 2.06), (-1.47, -2.32, 2.06)]
    f += [(11, 28, 29, n + 11), (28, 5, n + 5, 29), (11, 5, 28), (n + 11, 29, n + 5)]
    # gun embrasure behind the mantlet, open to the front
    f += [(0, 12, 6, n + 6, n + 12, n + 0)]
    # underneath: down to the turret race
    o = len(v)
    under = [(.393, 1.95, 1.60), (.85, 1.80, 1.55), (1.15, 1.10, 1.53), (1.20, .12, 1.53), (1.05, -1.25, 1.62), (1.05, -2.18, 1.78)]
    v += under + [(-x, y, z) for x, y, z in under]
    for i in range(5):
        f += [(i, o + i, o + i + 1, i + 1), (n + i, n + i + 1, o + 6 + i + 1, o + 6 + i)]
        f += [(o + i, o + 6 + i, o + 6 + i + 1, o + i + 1)]
    f += [(5, o + 5, o + 11, n + 5), (0, n, o + 6, o)]
    vs, fs = t.add(v, f, PAINT)
    import bmesh
    bmesh.ops.recalc_face_normals(t.bm, faces=fs)
    roof(t)
    sides(t)
    return t


def roof(t):
    # the plate over the gun
    t.hexa([(-.249, .95, 2.312), (.393, .95, 2.312), (.393, 2.03, 2.234), (-.249, 2.03, 2.234),
            (-.249, .95, 2.335), (.393, .95, 2.335), (.393, 2.03, 2.257), (-.249, 2.03, 2.257)], PAINT)
    for x in (-.12, .26):
        t.box((x, 1.72, 2.285), (0.16, 0.05, 0.03), PAINT, 0.008)
    # the gunner's sight housing ("doghouse"): sloping back, hooded front, two armoured doors
    x0, x1 = .535, 1.075
    t.prism([(.38, 2.30), (.38, 2.40), (.50, 2.545), (1.06, 2.555), (1.06, 2.53), (.96, 2.52), (.96, 2.28)], 'x', x0, x1, PAINT, 0.008)
    for a, b in ((x0 + .02, .755), (.765, x1 - .02)):
        t.box(((a + b) / 2, .965, 2.415), (b - a - .02, .02, .19), GLASS)
    t.box((.76, .975, 2.415), (.03, .05, .23), PAINT)
    for x in (x0, x1):
        t.box((x, 1.0, 2.42), (.025, .10, .24), PAINT)
    t.span((x0 - .02, .36, 2.33), (x1 + .06, .42, 2.36), PAINT, 0.006)
    # NBC / vent plate on the loader's side
    t.lathe([(.265, 0), (.265, .03), (.25, .045), (0, .05)], (-.763, .604, 2.335), (0, .095, 1), PAINT, 24)
    t.bolts([(-.763 + math.cos(a) * .22, .604 + math.sin(a) * .22, 2.375 - math.sin(a) * .02) for a in [k * math.tau / 8 for k in range(8)]],
            (0, 0, 1), .014, .018, PAINT, 5)
    # ammunition blow-off panels
    for x0, x1 in ((.107, .82), (-.73, -.004)):
        t.span((x0, -.89, 2.37), (x1, -1.88, 2.395), PAINT, 0.004)
        t.span((x0 + .03, -.92, 2.39), (x1 - .03, -1.85, 2.41), PAINT, 0.006)
        xm = (x0 + x1) / 2
        t.lathe([(.08, 0), (.08, .018), (0, .02)], (xm, -1.10, 2.408), (0, 0, 1), PAINT, 12)
        for x in (xm - .15, xm + .15):
            t.lathe([(.08, 0), (.08, .018), (0, .02)], (x, -1.66, 2.408), (0, 0, 1), PAINT, 12)
    # commander's fixed ring under the cupola, lifting eyes
    t.lathe([(.50, 0), (.50, .02), (.47, .03), (.40, .03)], (CUPOLA.x, CUPOLA.y, 2.372), (0, 0, 1), PAINT, 28)
    for x, y in ((1.12, -.75), (-1.08, -.75), (1.05, 1.0), (-1.05, .95)):
        t.pipe([(x - .05, y, 2.33), (x - .05, y, 2.42), (x + .05, y, 2.42), (x + .05, y, 2.33)], .014, PAINT, 5)
    # antennas, crosswind sensor mast
    for x, y in ((1.06, -2.04), (-.94, -2.04)):
        t.lathe([(.07, 0), (.07, .05), (.045, .07), (.035, .20), (.012, .26)], (x, y, 2.33), (0, 0, 1), DARK, 10)
        t.cyl((x, y, 2.58), (x, y - .10, 4.0), .007, DARK, 4)
    t.box((.02, -2.10, 2.34), (.18, .16, .10), PAINT, .012)
    t.lathe([(.055, 0), (.055, .25), (.062, .26), (.062, .30), (.050, .31), (.050, .56), (.058, .57), (.058, .64), (0, .65)], (.02, -2.10, 2.36), (0, 0, 1), PAINT, 10)
    loader(t)


def loader(t):
    c = Vector((-.505, -.30, 2.377))
    # hatch ring with the skate rail for the M240
    t.lathe([(.47, 0), (.47, .025), (.375, .025), (.375, .045), (.345, .045)], c, (0, 0, 1), PAINT, 28)
    t.lathe([(.355, .035), (.355, .062), (.30, .08), (0, .085)], c, (0, 0, 1), PAINT, 24)
    t.box((c.x, c.y, c.z + .095), (.12, .28, .03), GLASS, .008)
    t.box((c.x + .33, c.y - .24, c.z + .05), (.12, .10, .08), PAINT, .015)
    # skate, post and the machine gun, stowed pointing forward
    p = Vector((-.43, .12, 2.42))
    t.box(p, (.16, .10, .05), STEEL, .01)
    t.cyl(p, p + Vector((0, 0, .26)), .028, STEEL, 8)
    m240(t, p + Vector((0, .02, .33)))
    t.box(p + Vector((-.17, .02, .30)), (.12, .22, .17), DARK, .008)
    t.hexa([(p.x - .30, p.y + .16, p.z + .22), (p.x - .06, p.y + .16, p.z + .22), (p.x - .06, p.y + .175, p.z + .22), (p.x - .30, p.y + .175, p.z + .22),
            (p.x - .32, p.y + .12, p.z + .48), (p.x - .06, p.y + .12, p.z + .48), (p.x - .06, p.y + .135, p.z + .48), (p.x - .32, p.y + .135, p.z + .48)], PAINT)


def m240(t, c):
    t.box(c, (.07, .44, .10), DARK, .008)
    t.box(c + Vector((0, -.02, .062)), (.06, .22, .03), DARK, .006)
    t.cyl(c + Vector((0, .20, 0)), c + Vector((0, .80, 0)), .013, STEEL, 8)
    t.cyl(c + Vector((0, .20, -.035)), c + Vector((0, .52, -.035)), .012, STEEL, 6)
    t.cyl(c + Vector((0, .74, 0)), c + Vector((0, .84, 0)), .019, STEEL, 8)
    for x in (-.05, .05):
        t.cyl(c + Vector((x, -.26, -.05)), c + Vector((x, -.26, .07)), .013, DARK, 6)
    t.box(c + Vector((0, -.24, 0)), (.12, .03, .03), DARK)


def sides(t):
    # stowage boxes down both sides, thinner towards the back, with their lids and straps
    for s, y0, xf, xb, inner_f, inner_b in ((1, .40, 1.72, 1.60, 1.27, 1.22), (-1, .40, 1.66, 1.53, 1.22, 1.18)):
        y1 = -1.98
        t.hexa([(s * 1.55, y1, 1.86), (s * xb, y1, 1.86), (s * xf, y0, 1.80), (s * 1.60, y0, 1.80),
                (s * inner_b, y1, 2.36), (s * xb, y1, 2.33), (s * xf, y0, 2.32), (s * inner_f, y0, 2.37)] if s > 0 else
               [(s * xb, y1, 1.86), (s * 1.50, y1, 1.86), (s * 1.55, y0, 1.80), (s * xf, y0, 1.80),
                (s * xb, y1, 2.33), (s * inner_b, y1, 2.36), (s * inner_f, y0, 2.37), (s * xf, y0, 2.32)], PAINT, .012)
        for k in range(5):
            y = y0 - .22 - k * .48
            x = xf + (xb - xf) * (y0 - y) / (y0 - y1)
            t.box((s * (x + .004), y, 2.07), (.016, .035, .46), PAINT)
        for z in (1.95, 2.13):
            t.pipe([(s * (xf + .02), y0 - .05, z), (s * (xb + .02), y1 + .05, z + .02)], .010, PAINT, 5)
        # tow cable slung under the boxes
        t.pipe([(s * (1.70 if s > 0 else 1.64), 1.05, 1.72), (s * (1.725 if s > 0 else 1.66), .3, 1.68), (s * 1.68 if s > 0 else -1.61, -.8, 1.76), (s * 1.60 if s > 0 else -1.53, -1.85, 1.86)], .017, STEEL, 6)
        t.lathe([(.055, -.02), (.055, .02)], (s * (1.69 if s > 0 else 1.63), 1.12, 1.72), (1, 0, 0), STEEL, 10)
        smoke(t, s)
        # identification panel frame on the front of the side
        t.box((s * (1.52 if s > 0 else 1.47), .98, 1.93), (.02, .42, .20), PAINT, .004, Matrix.Rotation(s * math.radians(-29), 3, 'Y'))
    # bustle rack: three rails round the back on uprights, floor and what the crew keeps there
    for z in (1.90, 2.10, 2.30):
        t.pipe([(1.56, -1.97, z), (1.55, -2.70, z), (1.48, -2.80, z), (-1.38, -2.80, z), (-1.45, -2.70, z), (-1.48, -1.97, z)], .014, PAINT, 5)
    for x, y in ((1.555, -2.35), (1.50, -2.79), (.75, -2.80), (.05, -2.80), (-.65, -2.80), (-1.40, -2.79), (-1.465, -2.35)):
        t.cyl((x, y, 1.88), (x, y, 2.31), .012, PAINT, 5)
    for k in range(9):
        x = 1.40 - k * .33
        t.span((x - .02, -2.28, 1.875), (x + .02, -2.80, 1.89), PAINT)
    for x, w, h, m in ((1.12, .62, .30, CANVAS), (.42, .55, .24, CANVAS), (-1.02, .66, .28, CANVAS)):
        t.box((x, -2.56, 1.89 + h / 2), (w, .36, h), m, .05)
        for d in (-.18, .18):
            t.box((x + d, -2.56, 1.895 + h / 2), (.035, .37, h + .012), DARK, 0)
    for x in (-.18, -.40):
        t.box((x, -2.55, 2.03), (.17, .33, .28), PAINT, .02)     # jerry cans
        t.box((x, -2.55, 2.185), (.05, .14, .03), PAINT)


def smoke(t, s):
    """M250 smoke grenade launcher: six tubes fanned out in two rows."""
    x = 1.50 if s > 0 else -1.45
    t.box((x, .58, 2.14), (.24, .20, .22), PAINT, .02, Matrix.Rotation(-s * math.radians(25), 3, 'Z'))
    for row in range(2):
        for k in range(3):
            a = math.radians(12 + k * 22) * s
            c = Vector((x + s * (k - 1) * .085, .62, 2.09 + row * .11))
            d = Vector((math.sin(a), math.cos(a), .35)).normalized()
            t.cyl(c, c + d * .20, .040, PAINT, 8)
            t.cyl(c + d * .20, c + d * .204, .032, DARK, 8)


def gun():
    g = Part("Gun", TRUNNION)
    y0 = TRUNNION.y
    # the mantlet: a block with a rounded back on the trunnions, coax and auxiliary sight ports
    prof = [(1.62, 1.66), (2.14, 1.64), (2.20, 1.76), (2.20, 2.10), (2.06, 2.235), (1.62, 2.26)]
    g.prism(prof, 'x', -.238, .382, PAINT, .012)
    g.lathe([(.205, 0), (.205, .06), (.175, .10)], (0, 2.19, 1.90), (0, 1, 0), PAINT, 20)
    tube = [(.154, 2.24), (.154, 2.57), (.140, 2.59), (.140, 2.86), (.158, 2.87), (.158, 2.905), (.146, 2.91), (.146, 2.94), (.158, 2.945),
            (.158, 2.98), (.128, 2.99), (.128, 3.45), (.172, 3.56), (.172, 3.98), (.128, 4.07), (.134, 4.075), (.134, 4.15), (.104, 4.17),
            (.100, 5.69), (.110, 5.70), (.110, 5.73), (.098, 5.735), (.098, 5.78), (.108, 5.785), (.108, 5.82), (.082, 5.825), (.082, MUZZLE_Y),
            (.061, MUZZLE_Y), (.060, MUZZLE_Y - .30)]
    # the bore evacuator sits high on the tube
    offs = [(0, 0, .028) if 3.5 < y < 4.0 else (0, 0, 0) for r, y in tube]
    k = len(tube) - 3
    ax = Vector((0, 0, 1.90))
    g.lathe(tube[:k + 1], ax, (0, 1, 0), PAINT, 20, True, offs[:k + 1])
    rings = []
    for r, y in tube[k:]:
        rings.append([(math.cos(a) * r, y, 1.90 + math.sin(a) * r) for a in [math.tau * (i + .5) / 20 for i in range(20)]])
    g.loft(rings, DARK, True, cap=True)
    # muzzle reference sensor
    g.box((0, 5.80, 2.020), (.05, .10, .06), PAINT, .008)
    g.box((0, 5.84, 2.062), (.10, .15, .03), PAINT, .006)
    # coaxial machine gun's blast tube, the auxiliary sight's port under it
    g.cyl((.313, 2.15, 2.045), (.313, 2.72, 2.045), .042, PAINT, 10)
    g.cyl((.313, 2.721, 2.045), (.313, 2.726, 2.045), .030, DARK, 8)
    g.lathe([(.050, 0), (.050, .02), (.034, .02)], (.313, 2.195, 1.79), (0, 1, 0), PAINT, 10)
    g.cyl((.313, 2.20, 1.79), (.313, 2.217, 1.79), .034, GLASS, 8)
    return g


def cupola():
    c = Part("Cupola", CUPOLA)
    z = CUPOLA.z
    at = Vector((CUPOLA.x, CUPOLA.y, z))
    c.lathe([(.46, 0), (.45, .05), (.39, .085), (.29, .085)], at, (0, 0, 1), PAINT, 28)
    # six vision blocks round the hatch
    for k in range(6):
        a = math.radians(k * 60)
        r = Matrix.Rotation(-a, 3, 'Z')
        p = at + r @ Vector((0, .335, .145))
        c.box(p, (.30 if k == 0 else .26, .11, .13), PAINT, .012, r)
        c.box(p + r @ Vector((0, .052, .006)), (.22, .014, .075), GLASS, 0, r)
    # hatch
    c.lathe([(.29, .08), (.29, .175), (.26, .20), (0, .205)], at, (0, 0, 1), PAINT, 20)
    c.box(at + Vector((0, -.36, .19)), (.30, .10, .06), PAINT, .015)
    c.box(at + Vector((0, 0, .215)), (.16, .04, .02), PAINT)
    # gun mount: a bracket on the front of the ring, the elevation gear, the commander's sight
    p = M2_PIVOT
    c.hexa([(p.x - .16, .02, z + .08), (p.x + .16, .02, z + .08), (p.x + .16, .20, z + .06), (p.x - .16, .20, z + .06),
            (p.x - .12, .05, z + .22), (p.x + .12, .05, z + .22), (p.x + .12, .17, z + .20), (p.x - .12, .17, z + .20)], PAINT, .01)
    for x in (-.10, .10):
        c.box((p.x + x, .12, z + .27), (.03, .12, .20), PAINT, .01)
    c.lathe([(.055, -.13), (.055, .13)], p, (1, 0, 0), PAINT, 12)
    c.lathe([(.07, .13), (.07, .20), (.05, .21)], p, (1, 0, 0), PAINT, 12)
    return c


def m2hb():
    m = Part("M2", M2_PIVOT)
    p = M2_PIVOT
    r = p + Vector((0, .02, .075))
    m.box(r, (.085, .58, .13), DARK, .008)
    m.box(r + Vector((0, .02, .075)), (.075, .34, .03), DARK, .008)
    m.lathe([(.040, 0), (.040, .30), (.030, .31)], r + Vector((0, .29, .005)), (0, 1, 0), DARK, 12)
    m.cyl(r + Vector((0, .55, .005)), r + Vector((0, 1.42, .005)), .019, STEEL, 10, True, .015)
    m.lathe([(.021, 0), (.021, .07), (.008, .071)], r + Vector((0, 1.38, .005)), (0, 1, 0), STEEL, 10)
    # ammunition box and feed on the left, the sight arm on the right
    m.box(r + Vector((-.17, .02, -.03)), (.17, .32, .22), PAINT, .012)
    m.hexa([tuple(r + Vector(q)) for q in [(-.09, -.05, -.02), (-.04, -.05, .0), (-.04, .06, .0), (-.09, .06, -.02), (-.13, -.05, .09), (-.04, -.05, .05), (-.04, .06, .05), (-.13, .06, .09)]], DARK)
    m.box(r + Vector((.12, .02, .03)), (.09, .22, .09), PAINT, .012)
    m.box(r + Vector((.12, .135, .03)), (.06, .01, .06), GLASS)
    m.box(r + Vector((0, -.05, -.085)), (.10, .30, .05), PAINT, .01)
    return m


def all_parts():
    """[(Part, parent part name or None)]"""
    out = [(hull(), None), (driver_hatch(), None)]
    for s, side in ((-1, 'L'), (1, 'R')):
        x = s * TRACK_X
        for k, y in enumerate(WHEEL_Y):
            out.append((wheel("Wheel_%s%d" % (side, k), x, y, WHEEL_Z, s), None))
        out.append((wheel("Wheel_%s7" % side, x, IDLER[0], IDLER[1], s), None))
        out.append((sprocket("Wheel_%s8" % side, x, s), None))
    out.append((track_link(), None))
    out += [(turret(), None), (gun(), "Turret"), (cupola(), "Turret"), (m2hb(), "Cupola")]
    return out

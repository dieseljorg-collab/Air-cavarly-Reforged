"""T-80BV, the Soviet Group of Forces' main tank in 1988, from the US Army's Worldwide Equipment
Guide drawing (public domain) and photographs of preserved tanks (looked at, not copied).
6.98 m hull, 9.65 m with the gun, 3.58 m over the skirts, 2.20 m to the turret roof; six 670 mm
wheels, 80 shoes 580 mm wide; Kontakt-1 blocks on the glacis, turret and skirts.
"""
from kit import *

NAME, SIZE = "t80bv", 2048
RING = V((0, .20, 1.44))
TRUNNION = V((0, 1.20, 1.79))
MUZZLE = V((0, 6.16, 1.79))
WHEEL_R, WHEEL_Z = .335, .395
WHEEL_Y = [2.09, 1.25, .31, -.42, -1.35, -2.25]
IDLER, SPROCKET = (2.70, .76, .235), (-2.86, .76, .270)
ROLLERS = [1.72, .82, -.06, -.90, -1.82]
TRACK_X, TRACK_W = 1.40, .58
DECK, FENDER, HALF = 1.42, 1.10, 1.70
GREEN = (.072, .088, .042)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.035, .038, .033), .5, .5), Lamp=("clean", (.10, .11, .10), .35, .2), Canvas=("dusty", (.085, .085, .050), .95, 0))
EYE = V((0, 2.19, 1.525))                 # at the driver's middle periscope
VIEW = 1.0
VIEWS = dict(left=((0, 2.19, 1.525), (-1, 2.19, 1.525), 80), back=((0, 2.19, 1.525), (0, 1, 1.525), 80), eye=((0, 2.19, 1.525), (0, 3.2, 1.40), 80), eyel=((0, 2.19, 1.525), (-.8, 2.99, 1.45), 80), eyed=((0.00, 1.56, 1.70), (0.00, 1.97, 1.10), 80), over=((-1.60, 3.22, 2.75), (0.10, 1.52, 1.45), 50), )
DECALS = [("t80bv_number.png", -.98, 1.86, .44, .20, .9)]
NUMBER = "317"
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=80, pitch=.164, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), IDLER] + [(y, .965, .065) for y in ROLLERS] + [SPROCKET], half=.022))
# the glacis falls from the driver to the nose
G0, G1 = V((0, 2.02, DECK)), V((0, 3.36, .92))
GD = (G1 - G0).normalized()
GN = V((0, -GD.z, GD.y))
GDEG = -math.degrees(math.atan2(-GD.z, GD.y))


def glacis(x, t, h=0.0):
    return G0 + V((x, 0, 0)) + GD * t + GN * h


def block(b, c, n, u, w=.135, h=.255, t=.075):
    """One Kontakt-1 box on a surface: n out of it, u along its length."""
    n, u = V(n).normalized(), V(u).normalized()
    a = u.cross(n)
    c = V(c)
    lo = [c + a * x * (w / 2 - .004) + u * y * (h / 2 - .004) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    hi = [c + n * t + a * x * (w / 2 - .016) + u * y * (h / 2 - .016) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    mid = [p + n * (t - .014) for p in lo]
    b.add(lo + mid + hi, [(i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4)] + [(i + 4, (i + 1) % 4 + 4, (i + 1) % 4 + 8, i + 8) for i in range(4)] + [(8, 9, 10, 11)], PAINT)


def body():
    b = Part("Body")
    b.prism([(3.36, .92), (2.02, DECK), (1.4, DECK + .01), (-2.95, DECK - .01), (-3.40, 1.34), (-3.42, .92), (-3.05, .50), (2.72, .45), (3.05, .58)], 'x', -1.08, 1.08, PAINT, .012)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    front(b)
    deck(b)
    tail(b)
    b.lathe([(1.14, 0), (1.14, .045), (1.05, .05)], (0, RING.y, DECK), (0, 0, 1), DARK, 36)
    return b


def side(b, s):
    # sponson over the track: fuel tanks and boxes in one long run, falling to the front fender
    def ring(y, zt, x=HALF - .02):
        return [(1.06, y, FENDER), (x, y, FENDER), (x, y, zt - .05), (x - .07, y, zt), (1.06, y, zt + .01)]
    for y0, y1, zt in ((2.36, 1.42, 1.355), (1.40, .52, 1.375), (.50, -.42, 1.385), (-.44, -1.36, 1.385), (-1.38, -2.28, 1.385), (-2.30, -3.10, 1.36)):
        b.loft([ring(y0, zt), ring(y1, zt)], PAINT)
        if s > 0 or y0 > 1.5 or y0 < -2:
            for y in (y0 - .18, y1 + .18):
                b.box((1.66, y, zt - .09), (.05, .05, .09), STEEL)
        else:
            b.lathe([(.07, 0), (.07, .02), (.05, .03), (0, .03)], (1.42, (y0 + y1) / 2, zt), (0, 0, 1), PAINT, 12)
        b.pipe([(1.10, (y0 + y1) / 2, zt + .012), (HALF - .08, (y0 + y1) / 2, zt + .008), (HALF - .012, (y0 + y1) / 2, zt - .06), (HALF - .012, (y0 + y1) / 2, FENDER + .02)], .012, PAINT, 4)
    b.span((1.06, 2.36, FENDER - .02), (HALF + .02, -3.30, FENDER), PAINT)
    # front fender: a hump that bends down over the idler, with its rubber flap
    f = [(2.36, 1.32), (2.86, 1.235), (3.22, 1.12), (3.44, .96), (3.50, .80)]
    b.loft([[(1.06, y, z - .02), (HALF - .002, y, z - .045), (HALF - .002, y, z - .030), (HALF - .06, y, z), (1.06, y, z)] for y, z in f], PAINT, True)
    b.loft([[(HALF, y, max(FENDER - .16, z - .30) if y < 3.3 else z - .06), (HALF + .02, y, max(FENDER - .16, z - .30) if y < 3.3 else z - .06), (HALF + .02, y, z - .026), (HALF, y, z - .026)] for y, z in f], PAINT)
    b.hexa([(1.08, 3.47, .56), (HALF, 3.47, .56), (HALF, 3.485, .56), (1.08, 3.485, .56), (1.08, 3.485, .80), (HALF, 3.485, .80), (HALF, 3.505, .80), (1.08, 3.505, .80)], RUBBER)
    # spare shoes on the fender's front
    for k in range(2):
        b.box((1.24 + k * .26, 2.60, 1.30), (.24, .17, .05), STEEL, .01, rot('X', -10))
        b.box((1.24 + k * .26, 2.60, 1.335), (.03, .10, .05), STEEL, 0, rot('X', -10))
    # rear guard
    b.hexa([(1.08, -3.32, .72), (HALF, -3.32, .72), (HALF, -3.30, .72), (1.08, -3.30, .72), (1.08, -3.32, 1.10), (HALF, -3.32, 1.10), (HALF, -3.28, 1.10), (1.08, -3.28, 1.10)], RUBBER)
    b.span((1.06, -3.08, 1.095), (HALF, -3.34, 1.115), PAINT)
    # rubber skirt in sheets, bolted along its top
    x = HALF + .022
    for k in range(6):
        y0, y1 = 2.62 - k * .985, 2.62 - (k + 1) * .985 + .02
        low = .62 if k else .70
        b.hexa([(x, y1, low), (x + .016, y1, low), (x + .016, y0, low), (x, y0, low), (x, y1, 1.13), (x + .016, y1, 1.13), (x + .016, y0, 1.13), (x, y0, 1.13)], RUBBER)
        b.span((x - .004, y0 - .02, 1.075), (x + .024, y1 + .02, 1.135), PAINT)
        b.bolts([(x + .024, y0 - q, 1.105) for q in (.12, .48, .84)], (1, 0, 0), .014, .012, STEEL)
    # Kontakt-1 on the front of the skirt: a frame with three rows
    for col in range(13):
        y = 2.40 - col * .262
        for row in range(3):
            block(b, (x + .030, y, .765 + row * .142), (1, 0, 0), (0, 1, 0), .132, .252, .072)
    b.span((x + .014, 2.54, .70), (x + .032, 2.54 - 13 * .262, 1.125), PAINT)
    # tow cable along the side boxes, lifting loops
    if s < 0:
        b.pipe([(HALF - .03, y, 1.40 + .012 * math.sin(k * 1.3)) for k, y in enumerate((1.2, .6, 0, -.6, -1.2, -1.8, -2.3))], .017, STEEL, 6)
    else:
        b.pipe([(HALF - .10, 1.30, 1.40), (HALF - .10, .10, 1.41)], .016, WOOD, 6)          # shovel
        b.box((HALF - .10, 1.42, 1.40), (.19, .24, .012), STEEL)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .32, .60, 1.05, 1.15)
        if k in (0, 1, 5):
            b.cyl((1.13, y + .06, .50), (1.13, y + .22, .88), .04, STEEL, 8)
    for y in ROLLERS:
        b.cyl((1.05, y, .965), (1.20, y, .965), .030, PAINT, 6)
        b.lathe([(.030, 0), (.062, 0), (.062, .075), (.03, .078), (0, .08)], (1.18, y, .965), (1, 0, 0), RUBBER, 10)
    b.cyl((1.05, SPROCKET[0], SPROCKET[1]), (1.22, SPROCKET[0], SPROCKET[1]), .20, PAINT, 14)
    b.box((1.11, IDLER[0] - .18, IDLER[1] - .03), (.10, .44, .14), PAINT, .02)
    b.span((1.055, 2.7, .72), (1.085, -3.0, .80), PAINT)


def front(b):
    # Kontakt-1 on the glacis: three rows across, two short columns up beside the driver
    w = .148
    for row, n in ((0, 8), (1, 8), (2, 7)):
        t = 1.12 - row * .272
        for k in range(n):
            block(b, glacis((k - (n - 1) / 2) * w, t, .004), GN, GD, w, .262, .07)
    for s in (-1, 1):
        for k, (x, t) in enumerate(((.66, .64), (.81, .64), (.60, .36), (.75, .36), (.90, .42), (.55, .10), (.70, .10), (.85, .15))):
            block(b, glacis(s * x, t, .004), GN, GD, w, .262, .07)
        block(b, glacis(s * .93, 1.10, .004), GN, GD, w, .262, .07)
        # towing hook, head lamp on its bracket with the hoop guard
        c = glacis(s * .69, 1.08)
        b.pipe([c + GN * .0, c + GN * .13 + GD * .01, c + GN * .165 + GD * .08, c + GN * .13 + GD * .15, c + GN * .03 + GD * .16], .026, PAINT, 6)
        c = glacis(s * .97, .82, .15)
        head_lamp(b, c, .085, .13, False, DARK if s < 0 else PAINT)
        b.cyl(glacis(s * .97, .78), c - V((0, .05, .05)), .022, PAINT, 6)
        g = glacis(s * .97, .74)
        b.pipe([g + V((-.13, 0, 0)), g + V((-.13, 0, .24)), g + V((-.07, 0, .30)), g + V((.07, 0, .30)), g + V((.13, 0, .24)), g + V((.13, 0, 0))], .014, PAINT, 5)
        for dx in (-.05, .05):
            b.pipe([g + V((dx, 0, .30)), g + V((dx, .19, .26)), g + V((dx, .23, .10)), g + V((dx, .19, -.04))], .009, PAINT, 4)
        b.cyl(glacis(s * 1.03, 1.15, .03), glacis(s * 1.03, 1.15, .12), .028, STEEL, 8)
        c = V((s * .70, 3.30, .80))
        b.pipe([c + V((-.07, 0, 0)), c + V((-.07, .10, -.02)), c + V((.07, .10, -.02)), c + V((.07, 0, 0))], .024, PAINT, 6)
    # the driver: hatch, its cover ring, three periscopes under a hood
    b.lathe([(.32, 0), (.32, .024), (.28, .028)], (0, 1.62, DECK), (0, 0, 1), PAINT, 28)
    b.mx = Matrix.Translation((0, 1.62, DECK + .02))
    lid(b, .275, .035, .02, 28, False)
    b.mx = Matrix.Identity(4)
    handle(b, (-.07, 1.67, DECK + .065), (.07, 1.67, DECK + .065), (0, 0, .035))
    b.hexa([(-.38, 1.90, DECK), (.38, 1.90, DECK), (.36, 2.06, DECK - .01), (-.36, 2.06, DECK - .01), (-.38, 1.90, DECK + .10), (.38, 1.90, DECK + .10), (.36, 2.08, DECK + .085), (-.36, 2.08, DECK + .085)], PAINT, .012)
    for x in (-.23, 0, .23):
        b.box((x, 2.078, DECK + .036), (.17, .012, .055), GLASS)
    # splash rail and the self-dig blade under the nose, the rubber sheet across the bow
    b.pipe([glacis(-1.02, 1.30, .02), glacis(1.02, 1.30, .02)], .018, PAINT, 5)
    for x in (-.8, -.4, 0, .4, .8):
        b.box(glacis(x, 1.36, .02), (.05, .12, .05), PAINT, .01, rot('X', GDEG))
    low, ln = V((0, -.64, -.47)).normalized(), V((0, .59, -.80))
    c = V((0, 3.36, .92))
    b.box(c + low * .22 + ln * .03, (2.02, .30, .035), PAINT, .008, rot('X', math.degrees(math.atan2(low.z, low.y)) + 180))
    b.hexa([(-1.05, 3.44, .50), (1.05, 3.44, .50), (1.05, 3.452, .50), (-1.05, 3.452, .50), (-1.05, 3.42, .93), (1.05, 3.42, .93), (1.05, 3.434, .93), (-1.05, 3.434, .93)], RUBBER)


def deck(b):
    z = DECK
    # behind the turret: intake grilles, the turbine's covers with their bolts and lifting eyes
    for x0, x1, y0, y1 in ((-1.03, -.04, -1.32, -2.10), (.04, 1.03, -1.32, -2.10)):
        b.span((x0, y0, z - .02), (x1, y1, z + .022), PAINT, .006)
        b.span((x0 + .08, y0 - .07, z + .02), (x1 - .08, y1 + .07, z + .025), DARK)
        for k in range(8):
            y = y0 - .11 - k * .080
            b.hexa([(x0 + .07, y - .03, z + .022), (x1 - .07, y - .03, z + .022), (x1 - .07, y + .02, z + .022), (x0 + .07, y + .02, z + .022),
                    (x0 + .07, y - .045, z + .046), (x1 - .07, y - .045, z + .046), (x1 - .07, y - .015, z + .046), (x0 + .07, y - .015, z + .046)], PAINT)
    b.span((-1.03, -2.14, z - .02), (1.03, -2.92, z + .018), PAINT, .006)
    for x in (-.95, -.32, .32, .95):
        b.bolts([(x, y, z + .018) for y in (-2.20, -2.53, -2.86)], (0, 0, 1), .016, .012, STEEL)
    for x in (-.62, .62):
        handle(b, (x - .10, -2.52, z + .016), (x + .10, -2.52, z + .016), (0, 0, .045))
        b.lathe([(.13, 0), (.13, .02), (.10, .03), (0, .03)], (x, -2.75, z + .016), (0, 0, 1), PAINT, 14)
    b.hexa([(-1.03, -3.38, 1.345), (1.03, -3.38, 1.345), (1.03, -2.94, 1.405), (-1.03, -2.94, 1.405), (-1.03, -3.38, 1.365), (1.03, -3.38, 1.365), (1.03, -2.94, 1.428), (-1.03, -2.94, 1.428)], PAINT)


def tail(b):
    # the turbine's outlet: a wide box of louvres standing out of the back plate
    y = -3.41
    b.span((-.52, y + .05, .90), (.52, y - .17, .93), PAINT, .008)
    b.span((-.52, y + .05, 1.33), (.52, y - .17, 1.36), PAINT, .008)
    for x in (-.52, .49):
        b.span((x, y + .05, .92), (x + .03, y - .17, 1.34), PAINT)
    b.span((-.49, y - .012, .93), (.49, y - .008, 1.33), DARK)
    for k in range(7):
        z = .965 + k * .054
        b.hexa([(-.49, y - .16, z - .018), (.49, y - .16, z - .018), (.49, y - .03, z), (-.49, y - .03, z), (-.49, y - .16, z - .008), (.49, y - .16, z - .008), (.49, y - .03, z + .010), (-.49, y - .03, z + .010)], PAINT)
    for x in (-.17, .17):
        b.span((x - .010, y - .02, .93), (x + .010, y - .165, 1.33), PAINT)

    def rear(s):
        # brackets with the drop tanks, tail lamp, hook, a stowed track-grouser rack
        for dy in (.32, 1.02):
            x = dy
            b.pipe([(x, -3.40, 1.22), (x, -3.62, 1.13), (x, -3.92, 1.16), (x, -4.02, 1.30)], .020, PAINT, 5)
            b.pipe([(x, -3.40, .96), (x, -3.66, 1.12)], .016, PAINT, 5)
        b.lathe([(.05, 0), (.05, .03), (.04, .04), (0, .04)], (1.25, -3.09, 1.24), (0, -1, 0), GLASS, 10)
        c = V((.80, -3.36, .78))
        b.pipe([c + V((-.07, 0, 0)), c + V((-.07, -.12, -.01)), c + V((.07, -.12, -.01)), c + V((.07, 0, 0))], .024, PAINT, 6)
        drum(b, (.10, -3.74, 1.44), (1.06, -3.74, 1.44), .265)
        for x in (.32, .86):
            b.lathe([(.281, -.018), (.281, .018)], (x, -3.74, 1.44), (1, 0, 0), STEEL, 20)
    b.both(rear)


def turret():
    t = Part("Turret", RING)
    c = V((0, RING.y, 0))

    def plan(a):
        """Radius at angle a (0 = ahead, clockwise degrees)."""
        pts = ((0, 1.18), (22, 1.32), (45, 1.36), (70, 1.29), (95, 1.21), (130, 1.17), (180, 1.13))
        a = abs(a)
        for (a0, r0), (a1, r1) in zip(pts, pts[1:]):
            if a <= a1:
                f = (a - a0) / (a1 - a0)
                f = f * f * (3 - 2 * f)
                return r0 + (r1 - r0) * f
    N = 40
    rings = []
    for z, k in ((1.45, .86), (1.50, .945), (1.60, .995), (1.72, 1.0), (1.86, .955), (1.98, .865), (2.08, .745), (2.145, .60), (2.17, .42)):
        rings.append([c + V((math.sin(math.radians(a)) * plan(a if a <= 180 else 360 - a) * k, math.cos(math.radians(a)) * plan(a if a <= 180 else 360 - a) * k, z)) for a in [360 * i / N for i in range(N)]])
    t.loft(rings, PAINT, True)
    mantlet(t)
    era(t)
    roof(t)
    rear_gear(t)
    return t


def mantlet(t):
    # the gun's opening with its canvas collar
    t.lathe([(.30, 1.10), (.335, 1.30), (.325, 1.46), (.27, 1.60), (.235, 1.72), (.20, 1.74)], (0, 0, TRUNNION.z - .01), (0, 1, 0), CANVAS, 18, cap=False)
    for r, y in ((.335, 1.47), (.275, 1.59)):
        t.lathe([(r - .05, y - .025), (r + .012, y - .012), (r + .012, y + .012), (r - .05, y + .025)], (0, 0, TRUNNION.z - .01), (0, 1, 0), CANVAS, 18, cap=False)
    # Luna searchlight on its arm, right of the gun, and the coaxial gun's port
    l = V((.56, 1.72, 1.79))
    t.lathe([(.06, -.20), (.17, -.12), (.205, -.02), (.205, .05), (.185, .055)], l, (0, 1, 0), PAINT, 20, cap=False)
    t.lathe([(.187, .05), (.12, .064), (0, .068)], l, (0, 1, 0), LAMP, 20, cap=False)
    t.pipe([l + V((-.16, -.10, 0)), l + V((-.30, -.14, .03)), l + V((-.34, -.30, .02))], .022, PAINT, 6)
    t.pipe([l + V((.0, -.12, -.16)), l + V((0, -.38, -.10))], .025, PAINT, 6)
    t.cyl((.27, 1.44, 1.90), (.27, 1.60, 1.90), .035, DARK, 8)


def era(t):
    """The wedge of Kontakt-1 round the front: an upper and a lower box in every place."""
    def run(s, a0, a1, n, r=1.62):
        for k in range(n):
            a = math.radians(a0 + (a1 - a0) * k / (n - 1))
            d = V((s * math.sin(a), math.cos(a), 0))
            side = V((math.cos(a), -s * math.sin(a), 0))
            p = V((0, RING.y, 0)) + d * r
            up, dn = (d * .55 + V((0, 0, .84))).normalized(), (d * .62 - V((0, 0, .78))).normalized()
            for n_, z0 in ((up, 1.0), (dn, -1.0)):
                u = side.cross(n_).normalized()
                if u.z < 0:
                    u = -u
                e = p + V((0, 0, 1.76))
                ctr = e + (u if z0 > 0 else -u) * .150 - n_ * .065
                block(t, ctr, n_, u, .172, .275, .075)
            t.hexa([p - d * .30 - side * .085 + V((0, 0, 1.62)), p - d * .30 + side * .085 + V((0, 0, 1.62)), p - d * .03 + side * .085 + V((0, 0, 1.75)), p - d * .03 - side * .085 + V((0, 0, 1.75)),
                    p - d * .30 - side * .085 + V((0, 0, 1.88)), p - d * .30 + side * .085 + V((0, 0, 1.88)), p - d * .03 + side * .085 + V((0, 0, 1.77)), p - d * .03 - side * .085 + V((0, 0, 1.77))][::1], PAINT)
    run(-1, 19, 68, 9)
    run(1, 33, 68, 7)
    # flat rows on the front of the roof
    for s in (-1, 1):
        for i, (r, a0, n) in enumerate(((1.00, 16, 4), (.72, 18, 3))):
            for k in range(n):
                a = math.radians(a0 + k * (9.5 + i * 4.5))
                if s > 0 and i == 1 and k > 1:
                    continue
                d = V((s * math.sin(a), math.cos(a), 0))
                nrm = (d * (.42 - i * .15) + V((0, 0, 1))).normalized()
                u = (V((0, 0, 1)) * .001 + d - nrm * d.dot(nrm)).normalized()
                block(t, V((0, RING.y, 2.055 + i * .085)) + d * r, nrm, u, .155, .262, .065)


def roof(t):
    # gunner's sight 1G42 in its armoured box, left of the gun
    t.span((-.60, .98, 2.02), (-.34, .56, 2.29), PAINT, .014)
    t.box((-.47, .985, 2.21), (.18, .012, .11), GLASS)
    t.span((-.61, 1.04, 2.283), (-.33, .55, 2.30), PAINT)
    # night sight in front of the gunner's hatch
    t.lathe([(.085, 0), (.085, .13), (.07, .15), (0, .15)], (-.72, .40, 2.09), (0, 0, 1), PAINT, 12)
    t.box((-.72, .485, 2.18), (.10, .01, .06), GLASS)
    # gunner's hatch, left: lid with its vent
    c = V((-.56, -.10, 2.135))
    t.lathe([(.33, -.06), (.33, .03), (.295, .05), (.295, .075), (.24, .095), (0, .10)], c, (0, 0, 1), PAINT, 22)
    t.lathe([(.075, 0), (.075, .04), (.05, .05), (0, .05)], c + V((.06, -.04, .098)), (0, 0, 1), PAINT, 10)
    handle(t, c + V((-.20, .09, .08)), c + V((-.02, .15, .09)), (0, 0, .04))
    periscope(t, c + V((-.02, .36, -.02)), .20, .10, .10)
    periscope(t, c + V((-.33, .22, -.05)), .16, .09, .10, -50)
    # commander's cupola, right: ring, TKN-3 sight, OU-3 lamp and the NSVT on its mount
    c = V((.52, -.02, 2.135))
    t.lathe([(.40, -.08), (.40, .05), (.36, .085), (.34, .11), (.28, .13), (0, .15)], c, (0, 0, 1), PAINT, 26)
    for a in (-75, -38, 38, 75):
        r = rot('Z', -a)
        periscope(t, c + r @ V((0, .345, .045)), .15, .08, .085, a)
    t.box(c + V((0, .36, .10)), (.22, .15, .14), PAINT, .02)
    t.box(c + V((0, .438, .11)), (.16, .010, .07), GLASS)
    head_lamp(t, c + V((.21, .44, .17)), .085, .12, False)
    t.cyl(c + V((.21, .36, .05)), c + V((.21, .36, .15)), .02, PAINT, 6)
    nsvt(t, c + V((0, -.24, .14)))
    # antenna, vent, wind sensor mast
    t.lathe([(.05, 0), (.05, .06), (.03, .09), (.02, .20), (.008, .24)], (-.42, -.68, 2.10), (0, 0, 1), DARK, 8)
    t.cyl((-.42, -.68, 2.32), (-.42, -.72, 3.9), .006, DARK, 4)
    t.lathe([(.12, -.04), (.12, .05), (.09, .075), (0, .08)], (.02, -.52, 2.13), (0, 0, 1), PAINT, 14)
    t.cyl((.05, -.80, 2.05), (.05, -.80, 2.52), .012, PAINT, 6)
    t.cyl((.05, -.80, 2.52), (.05, -.80, 2.58), .03, DARK, 8)
    for x, y in ((-1.02, .45), (1.05, .35), (0, -.92)):
        handle(t, (x - .06, y, 1.94), (x + .06, y, 1.94), (0, 0, .16), .014)


def nsvt(t, c):
    """The 12.7 mm NSVT over the commander's hatch, pointing ahead."""
    t.box(c + V((0, 0, .05)), (.16, .14, .16), PAINT, .015)
    t.box(c + V((0, .02, .19)), (.10, .34, .10), PAINT, .012)
    g = c + V((0, .05, .285))
    t.box(g, (.085, .62, .11), GUN, .012)
    t.box(g + V((0, -.36, -.01)), (.05, .12, .07), GUN, .01)
    t.lathe([(.030, .30), (.026, .36), (.021, .40), (.019, 1.02), (.036, 1.06), (.030, 1.22), (.012, 1.22), (.010, 1.10), (0, 1.10)], g, (0, 1, 0), GUN, 10, cap=False)
    t.cyl(g + V((0, .30, -.045)), g + V((0, .66, -.045)), .014, GUN, 6)
    t.box(g + V((.20, .06, -.05)), (.17, .36, .24), PAINT, .012)          # ammunition box
    t.box(g + V((.10, .10, .03)), (.06, .12, .035), GUN, .006)
    t.pipe([g + V((-.05, -.30, -.02)), g + V((-.11, -.42, -.02)), g + V((-.11, -.52, .01))], .013, GUN, 5)
    t.box(g + V((0, -.10, .085)), (.025, .18, .05), GUN, .006)


def rear_gear(t):
    # smoke launchers: four tubes each side behind the blocks
    for s in (-1, 1):
        for k in range(4):
            a = math.radians(82 + k * 7)
            p = V((s * math.sin(a) * 1.36, RING.y + math.cos(a) * 1.36, 1.86 + (k % 2) * .11))
            d = V((s * (.62 + k * .05), .60 - k * .05, .55)).normalized()
            t.lathe([(0, -.13), (.046, -.13), (.046, .15), (.038, .15), (.036, .06), (0, .06)], p, d, PAINT, 10, cap=False)
            t.box(p - d * .10 + V((-s * .06, 0, -.02)), (.12, .05, .04), PAINT)
    # stowage boxes on the back, the wading tube strapped across them
    for x0, x1, y0, y1 in ((-1.12, -.40, -.72, -1.18), (.36, 1.10, -.72, -1.18)):
        t.span((x0, y0, 1.60), (x1, y1, 1.99), PAINT, .025)
        t.span((x0 - .01, y0 - .02, 1.965), (x1 + .01, y1 - .012, 1.995), PAINT)
        for x in (x0 + .15, x1 - .15):
            t.box((x, y1 - .012, 1.93), (.05, .03, .10), STEEL)
    drum(t, (-1.02, -1.40, 1.78), (.98, -1.40, 1.78), .185, PAINT, (.12, .88), 18)
    for x in (-.62, .58):
        t.pipe([(x, -1.17, 1.62), (x, -1.38, 1.575), (x, -1.60, 1.76), (x, -1.44, 1.985), (x, -1.17, 1.90)], .014, STEEL, 5)


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # 2A46: the sleeve's four lengths with their clamps, the fume extractor two thirds along
    prof = [(.215, 1.50), (.205, 1.74), (.165, 1.80), (.140, 1.86), (.138, 2.56), (.150, 2.57), (.150, 2.61), (.128, 2.62), (.124, 3.36), (.136, 3.37), (.136, 3.41),
            (.125, 3.42), (.172, 3.52), (.176, 3.60), (.176, 4.10), (.168, 4.20), (.118, 4.30), (.112, 4.32), (.108, 5.10), (.120, 5.11), (.120, 5.15), (.104, 5.16), (.098, 5.96), (.092, 5.98), (.092, 6.16)]
    barrel(g, prof, 0, z, PAINT, 18)
    for y in (2.2, 3.0, 4.75, 5.55):
        g.lathe([(.139 if y < 2.6 else .127 if y < 4 else .111 if y < 5 else .102, y - .012), (.147 if y < 2.6 else .135 if y < 4 else .118 if y < 5 else .110, y), (.139 if y < 2.6 else .127 if y < 4 else .111 if y < 5 else .102, y + .012)], (0, 0, z), (0, 1, 0), STEEL, 18, cap=False)
    g.bolts([(math.cos(k * math.tau / 10) * .175, 1.80, z + math.sin(k * math.tau / 10) * .175) for k in range(10)], (0, 1, 0), .014, .02, STEEL)
    return g


def openings():
    """The gun lies right over the driver's hatch, so he drives with it shut and looks through his three periscopes."""
    open_ = Part("Open")
    r, up, low = .130, .058, .050                     # how far the glasses are from his eye, and their half heights
    side = 2 * r * math.tan(math.radians(22.5))
    for k in range(8):
        open_.mx = Matrix.Translation(EYE) @ Matrix.Rotation(math.radians(-45 * k), 4, 'Z')
        w = side / 2 + .012
        if k in (0, 1, 7):
            open_.span((-w, r, up), (w, r + .02, .16), DARK)
            open_.span((-w, r, -.16), (w, r + .02, -low), DARK)
            for s in (-1, 1):
                open_.span((s * (w - .012), r, -low), (s * w, r + .02, up), DARK)
        else:
            open_.span((-w, r, -.16), (w, r + .02, .16), DARK)
    open_.mx = Matrix.Identity(4)
    for z in (-.17, .14):
        open_.span((EYE.x - .16, EYE.y - .16, EYE.z + z), (EYE.x + .16, EYE.y + .16, EYE.z + z + .02), DARK)
    return [(open_, None)]


def parts():
    face = [(.93, -.004), (.88, -.035), (.62, -.075), (.52, -.070), (.34, -.055), (.30, .015), (.20, .030), (0, .034)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, .17, .11, face), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .13, .12, [(.9, -.01), (.5, -.05), (.34, -.03), (.3, .02), (0, .03)], .02, 18, 6), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .19, 12), None), (shoe(.164, TRACK_W), None),
            (turret(), None), (gun(), "Turret")] + openings()

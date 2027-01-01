"""BRDM-2 scout car, from the five-view drawing on drawingdatabase.com (only looked at).
5.75 m long, 2.35 m wide, 2.31 m high; 13.00-18 tyres, track 1.84 m, and the same BPU-1 turret as the BTR-70.
On the drawing's side view (2000 px wide): y = (696 - px) / 222.6, z = (683 - py) / 222.6.
"""
from kit import *
import btr70

NAME, SIZE = "brdm2", 2048
LOOK = btr70.LOOK
DECALS = [("brdm2_number.png", -1.12, 1.24, .50, .20, .9)]
NUMBER = "63"
MARK = "Mark"
WZ, R, TX, TW = .535, .535, .92, .34
AXLES = [1.40, -1.57]
TOP = 1.985
RING = V((0, -.14, TOP + .008))
TRUNNION = RING + V((0, .46, .14))
MUZZLE = TRUNNION + V((0, 1.28, 0))
GEAR = dict(wheels=dict(Tyre=[(y, WZ) for y in AXLES]))
VIEW, VIEW_Z = .84, 1.15
VIEWS = dict(eye=((-.40, 1.00, 2.21), (-.40, 2.0, 1.90), 80), eyed=((-.40, 1.00, 2.21), (-.40, 1.42, 1.55), 80), face=((-1.6, 4.9, 2.5), (0, 2.0, 1.4), 40), stern=((-2.2, -5.0, 2.7), (0, -2.0, 1.4), 42), low=((2.6, .2, .5), (0, .1, .7), 60), flank=((-3.2, -2.6, 2.3), (-.9, -1.4, 1.6), 36))
HATCH = [V((s * .40, 1.06, TOP)) for s in (-1, 1)]
# the upper hull's corners on the right: base (.x, .y, .z) and roof
BASE = [V((.63, 2.16, 1.487)), V((.98, 1.40, 1.49)), V((.98, -1.40, 1.49)), V((.76, -2.84, 1.49))]
ROOF = [V((.545, 1.64, TOP - .005)), V((.82, 1.25, TOP)), V((.79, -.88, TOP)), V((.65, -2.80, 1.765))]
FENDER = 1.49
WALL = V((.495, 0, .163)).normalized()
ALONG = V((-WALL.z, 0, WALL.x))


def flat(a, b, c):
    """Normal of the plate through three points, pointing up or out to the right."""
    n = (b - a).cross(c - a).normalized()
    return n if n.z > 0 else -n


def body():
    b = Part("Body")
    hull(b)
    b.both(lambda s: side(b, s))
    nose(b)
    roof(b)
    deck(b)
    stern(b)
    under(b)
    b.lathe([(.775, -.01), (.775, .022), (.70, .032)], (0, RING.y, TOP), (0, 0, 1), PAINT, 40)
    cut(b, HATCH[0], (0, 0, 1), .275)
    cut(b, V((HATCH[0].x, HATCH[0].y, 1.46)), (0, 0, 1), .42)
    return b


def hull(b):
    # the tub between the wheels, closed up to the fenders
    b.prism([(2.10, .56), (1.60, .47), (-2.30, .47), (-2.62, .62), (-2.85, .755), (-2.85, 1.46), (2.10, 1.46)], 'x', -.71, .71, PAINT, .010)
    # upper hull: windscreen plate, cheeks, side walls leaning in, the deck falling away over the engine
    b.loft([[(-p.x, p.y, p.z), (-q.x, q.y, q.z), tuple(q), tuple(p)] for p, q in zip(BASE, ROOF)], PAINT)

    # the nose, a wedge that widens from its front edge back to the wheel arches
    def ring(x0, y0, z0, x1, y1, z1, x2, y2, z2, x3, y3, z3):
        h = [(x0, y0, z0), (x1, y1, z1), (x2, y2, z2), (x3, y3, z3)]
        return h + [(-x, y, z) for x, y, z in reversed(h)]
    b.loft([ring(.79, 2.875, 1.245, .80, 2.885, 1.255, .80, 2.885, 1.275, .79, 2.875, 1.287),
            ring(.90, 2.33, .745, 1.06, 2.34, .94, 1.165, 2.34, 1.335, .82, 2.33, 1.440),
            ring(.86, 2.15, .585, 1.10, 1.98, .87, 1.165, 1.90, 1.10, .82, 2.14, 1.4875)], PAINT)
    # fenders and side walls with the wheel arches cut out of them, the front ends drooping to the nose
    arch = [(1.72, 1.22), (1.52, 1.265), (1.30, 1.265), (1.10, 1.20), (.96, 1.07), (.88, .87), (.80, .47)]
    aft = [(-.975, .47), (-1.0, .84), (-1.09, 1.03), (-1.24, 1.16), (-1.45, 1.225), (-1.68, 1.225), (-1.89, 1.16), (-2.04, 1.03), (-2.12, .87)]
    b.both(lambda s: b.prism([(1.90, 1.10)] + arch + aft + [(-2.84, .87), (-2.84, FENDER), (1.90, FENDER)], 'x', .70, 1.172, PAINT, .010))
    b.both(lambda s: b.loft([[(.60, 2.34, 1.30), (1.165, 2.34, 1.30), (1.165, 2.34, 1.342), (.82, 2.34, 1.446), (.60, 2.34, 1.446)],
                             [(.60, 2.15, 1.20), (1.168, 2.15, 1.20), (1.168, 2.15, 1.415), (.82, 2.15, 1.488), (.60, 2.15, 1.488)],
                             [(.60, 1.89, 1.08), (1.172, 1.89, 1.10), (1.172, 1.89, FENDER - .006), (.82, 1.89, FENDER), (.60, 1.89, FENDER)]], PAINT))


def wall(y, k, h=0.0):
    """On the right upper wall: k 0 at the fender, 1 at the roof; h off the plate."""
    return V((.98, y, 1.49)).lerp(V((.805, y, TOP)), k) + WALL * h


def side(b, s):
    b.span((1.150, 1.88, FENDER - .008), (1.182, -2.84, FENDER + .008), PAINT)                 # the fender's edge
    # weld seam and the pressed strips on the lower side
    for y0, y1, z in ((.52, -.74, .755), (.48, .08, .60), (-.28, -.72, .60)):
        b.pipe([(1.176, y0, z), (1.176, y1, z)], .016, PAINT, 8)
    for y in (.68, -.86):
        b.lathe([(.082, -.01), (.082, .012), (.066, .022), (0, .026)], (1.172, y, .69), (1, 0, 0), PAINT, 18, cap=False)
    # vision blister with three blocks and the firing port under it
    c = wall(.13, .66)
    o = [(.30, .02), (.24, -.075), (-.24, -.075), (-.30, .02), (-.30, .065), (.30, .065)]
    q = [(.285, .035), (.20, -.045), (-.20, -.045), (-.285, .035), (-.285, .058), (.285, .058)]
    b.loft([[c + V((0, y, 0)) + ALONG * z for y, z in o], [c + V((0, y, 0)) + ALONG * z + WALL * .075 for y, z in q]], PAINT)
    for y in (-.185, 0, .185):
        b.box(c + V((0, y, 0)) + ALONG * .022 + WALL * .070, (.012, .135, .034), GLASS, 0, rot('Y', -math.degrees(math.asin(WALL.z)) + 8))
    b.lathe([(.055, -.01), (.055, .012), (.040, .022), (.018, .026), (.018, .04), (0, .042)], wall(.13, .28), WALL, PAINT, 16, cap=False)
    # grab rails, and a step to climb by
    for y in (1.06, -.60):
        handle(b, wall(y + .12, .72, -.005), wall(y - .12, .72, -.005), WALL * .05, .012)
    b.pipe([(1.168, .04, .56), (1.215, .04, .545), (1.215, -.24, .545), (1.168, -.24, .56)], .012, STEEL, 6)
    # exhaust: the silencer on its bracket behind a pierced shield, pipe out of the deck, tail pipe aft
    a, e = V((.995, -1.98, 1.655)), V((.945, -2.56, 1.625))
    b.lathe([(0, 0), (.055, 0), (.088, .025), (.088, .56), (.055, .585), (0, .585)], a, e - a, STEEL, 18, cap=False)
    b.pipe(round_path([V((.79, -1.74, 1.70)), V((1.0, -1.74, 1.70)), a + (e - a) * .04], .10), .040, STEEL, 12)
    t = [e, V((.93, -2.72, 1.615)), V((.925, -2.93, 1.605))]
    b.pipe(t, .032, STEEL, 14)
    b.lathe([(.032, 0), (.026, .002), (.025, -.08), (0, -.08)], t[-1], t[-1] - t[-2], DARK, 14, cap=False)
    ax = (e - a).normalized()
    up = (V((0, 0, 1)) - ax * ax.z).normalized()
    out = ax.cross(up)
    out = out if out.x > 0 else -out
    n = 9
    arc = [math.radians(-55 + 175 * i / (n - 1)) for i in range(n)]
    for i in range(6):                                                         # the shield: hoops and bars round it
        c = a + ax * (.05 + i * .096)
        b.pipe([c + (out * math.cos(t) + up * math.sin(t)) * .110 for t in arc], .010, PAINT, 6)
    for t in (arc[0], arc[2], arc[4], arc[6], arc[8]):
        d = (out * math.cos(t) + up * math.sin(t)) * .110
        b.pipe([a + ax * .035 + d, a + ax * .545 + d], .012, PAINT, 6)
    for k in (.14, .44):
        c = a + ax * k
        b.box((c.x - .01, c.y, (FENDER + c.z - .06) / 2), (.10, .035, c.z - .06 - FENDER + .02), PAINT, 0)
    # two head lamps behind their guard, side marker, tow hook
    b.box((.745, 2.44, 1.475), (.42, .035, .09), PAINT, .006)
    for x, r in ((.62, .092), (.86, .085)):
        head_lamp(b, (x, 2.50, 1.585), r, .13, False)
        b.cyl((x, 2.44, 1.48), (x, 2.44, 1.53), .02, PAINT, 8)
    x0, x1, y0 = .50, .975, 2.62
    for x in (x0, .74, x1):
        z = 1.355 - max(0, x - .82) * .30
        b.pipe([(x, y0, z), (x, y0, 1.69), (x, 2.36, 1.69), (x, 2.30, 1.43)], .010, PAINT, 6)
    for z in (1.50, 1.69):
        b.pipe([(x0, y0, z), (x1, y0, z)], .010, PAINT, 6)
    b.lathe([(0, -.03), (.036, -.03), (.036, .030), (.026, .045), (0, .047)], (1.08, 1.98, 1.535), (.3, .95, 0), LAMP, 12, cap=False)
    b.box((1.08, 1.965, 1.50), (.04, .03, .05), PAINT, 0)
    c = V((.62, 2.20, .66))
    b.box(c, (.12, .08, .14), PAINT, .012)
    b.pipe([c + V((-.03, .03, .04)), c + V((-.03, .14, .0)), c + V((.03, .14, .0)), c + V((.03, .03, .04))], .016, STEEL, 8)
    # rear lamp on the fender's end
    b.lathe([(0, -.05), (.050, -.05), (.050, .015), (.035, .03), (0, .032)], (1.08, -2.80, 1.565), (0, -1, 0), MARK, 14, cap=False)
    b.box((1.08, -2.78, 1.51), (.04, .05, .05), PAINT, 0)


def nose(b):
    a, c = V((0, 2.885, 1.281)), V((0, 2.16, 1.482))
    up = (c - a).normalized()
    n = V((0, -up.z * -1, up.y * -1))
    n = V((0, up.z, -up.y))
    n = n if n.z > 0 else -n

    def at(x, t, h=0.0):
        return a + V((x, 0, 0)) + up * t + n * h
    # winch hatch on the left, radiator filler on the right, bollard in the middle
    o = [(-.17, -.20), (.12, -.20), (.17, .20), (-.17, .20)]
    b.loft([[at(-.27 + x * k, .37 + t * k, h) for x, t in o] for k, h in ((1, -.004), (1, .016), (.95, .024))], PAINT)
    for x in (-.37, -.17):
        b.box(at(x, .585, .016), (.06, .06, .04), STEEL, .006, rot('X', -15))
    b.lathe([(.105, -.004), (.105, .014), (.088, .024), (0, .026)], at(.30, .42), n, PAINT, 22, cap=False)
    b.bolts([at(.30 + math.cos(t) * .06, .42 + math.sin(t) * .06, .026) for t in (.5, 2.6, 4.7)], n, .010, .008, STEEL)
    b.lathe([(.036, -.01), (.036, .04), (.050, .045), (.050, .062), (0, .066)], at(0, .10), n, STEEL, 14, cap=False)
    # wave board folded on the lower nose, with its two stays
    p, q = V((0, 2.885, 1.245)), V((0, 2.15, .585))
    dn = (q - p).normalized()
    m = V((0, -dn.z, dn.y))
    m = m if m.y > 0 else -m

    def lo(x, t, h=0.0):
        return p + V((x, 0, 0)) + dn * t + m * h
    o = [(-.93, .27), (.93, .27), (.98, .34), (.80, .82), (-.80, .82), (-.98, .34)]
    b.loft([[lo(x * k, .55 + (t - .55) * k, h) for x, t in o] for k, h in ((1, .022), (1, .044), (.985, .050))], PAINT)
    for s in (-1, 1):
        for x in (.30, .66):
            b.box(lo(s * x, .55, .054), (.022, .46, .016), PAINT, 0, rot('X', math.degrees(math.atan2(-dn.z, -dn.y))))
            b.box(lo(s * x, .55, .010), (.06, .30, .03), STEEL, 0, rot('X', math.degrees(math.atan2(-dn.z, -dn.y))))
        b.pipe([lo(s * .70, .02, .01), lo(s * .70, .02, .06), lo(s * .86, .33, .06)], .013, STEEL, 8)
        b.lathe([(.022, 0), (.022, .012), (0, .016)], lo(s * .86, .33, .058), m, STEEL, 10, cap=False)
    # windscreens, their armoured covers swung up over them
    a2, c2 = V((0, 2.16, 1.487)), V((0, 1.64, TOP - .005))
    w_up = (c2 - a2).normalized()
    f = V((0, w_up.z, -w_up.y))

    def w(x, t, h=0.0):
        return a2 + V((x, 0, 0)) + w_up * t + f * h
    for s in (-1, 1):
        b.plate(w(s * .29, .33), .50, .42, .022, .05, PAINT, f, w_up)
        b.plate(w(s * .29, .33, .020), .42, .34, .008, .04, DARK, f, w_up)
        b.plate(w(s * .29, .33, .025), .385, .305, .008, .035, GLASS, f, w_up)
        for x in (.13, .45):
            b.cyl(w(s * x - .035, .565, .036), w(s * x + .035, .565, .036), .018, STEEL, 10)
        q = V((s * .29, w(0, .565).y + .235, w(0, .565).z + .045))
        b.plate(q, .47, .41, .018, .05, PAINT, (0, .03, 1), (0, 1, 0))
        b.pipe([q + V((s * .20, .15, -.002)), w(s * .495, .17, .02)], .008, STEEL, 6)
    b.pipe([w(-.26, .10, .034), w(-.18, .35, .034)], .006, DARK, 4)


def roof(b):
    # the row of vision blocks round the front edge of the roof
    r0, r1 = ROOF[0], ROOF[1]
    ang = -math.degrees(math.atan2(r1.y - r0.y, r1.x - r0.x))
    for s in (-1, 1):
        for x in (.14, .42):
            periscope(b, (s * x, r0.y - .055, TOP - .010), .20, .09, .080)
        for k in (.27, .74):
            p = r0.lerp(r1, k)
            d = V((r1.y - r0.y, -(r1.x - r0.x), 0)).normalized()
            d = d if d.y < 0 else -d
            periscope(b, (s * (p.x + d.x * .06), p.y + d.y * .06, TOP - .010), .18, .09, .080, s * ang)
    # the co-driver's hatch
    b.mx = Matrix.Translation(HATCH[1])
    b.lathe([(.315, -.006), (.315, .014), (.292, .018), (.287, .018)], (0, 0, 0), (0, 0, 1), PAINT, 28, cap=False)
    lid(b, .287, .035, .02, 28, False)
    handle(b, (-.07, .10, .045), (.07, .10, .045), (0, 0, .035))
    b.mx = Matrix.Identity(4)
    # search light on its stalk, vent behind the turret
    b.cyl((.25, 1.42, TOP - .01), (.25, 1.42, 2.09), .018, PAINT, 8)
    head_lamp(b, (.25, 1.48, 2.155), .088, .13, False)
    b.lathe([(.075, -.01), (.075, .05), (.125, .055), (.125, .078), (.10, .09), (0, .094)], (-.60, -.72, TOP), (0, 0, 1), PAINT, 20, cap=False)
    # aerial on the right fender in its cup, cable drum and tow rope on the left, spade and rod
    b.lathe([(.06, 0), (.06, .05), (.034, .09), (.022, .20), (.010, .25)], (1.07, .80, FENDER), (0, 0, 1), DARK, 12)
    b.cyl((1.07, .80, 1.73), (1.07, .76, 3.42), .007, DARK, 5, r2=.004)
    c = V((-1.03, -.88, 1.735))
    for x in (-.075, .075):
        b.lathe([(0, -.006), (.19, -.006), (.20, 0), (.19, .006), (0, .006)], c + V((x, 0, 0)), (1, 0, 0), PAINT, 22, cap=False)
        for k in range(6):
            t = math.tau * k / 6
            b.box(c + V((x + (.010 if x > 0 else -.010), math.cos(t) * .11, math.sin(t) * .11)), (.008, .13, .022), PAINT, 0, rot('X', math.degrees(t)))
    prof = [(.05, -.07)] + [(.125 + (.010 if k % 2 else 0), -.066 + k * .0165) for k in range(9)] + [(.05, .07)]
    b.lathe(prof, c, (1, 0, 0), DARK, 20, cap=False)
    b.cyl(c + V((-.095, 0, 0)), c + V((.20, 0, 0)), .022, STEEL, 10)
    b.pipe([c + V((-.09, 0, 0)), c + V((-.12, 0, 0)), c + V((-.12, .08, .05)), c + V((-.16, .08, .05))], .009, STEEL, 6)
    b.pipe([(-1.09, 1.60, FENDER + .024)] + [(-1.09 + .008 * math.sin(k), 1.45 - k * .29, FENDER + .024) for k in range(1, 7)] + [(-1.10, -.62, FENDER + .024)], .017, STEEL, 8)
    for y in (1.35, .45, -.40):
        b.box((-1.09, y, FENDER + .020), (.075, .035, .050), STEEL, .008)
    b.pipe([(1.09, 1.55, FENDER + .024), (1.09, 1.02, FENDER + .024), (1.11, .92, FENDER + .024)], .017, STEEL, 8)
    b.pipe([(1.11, .92, FENDER + .024), (1.145, .80, FENDER + .024), (1.11, .68, FENDER + .024), (1.09, .56, FENDER + .024), (1.09, -1.10, FENDER + .024)], .017, STEEL, 8)
    for y in (1.35, .45, -.35, -1.0):
        b.box((1.09, y, FENDER + .020), (.075, .035, .050), STEEL, .008)
    b.cyl((1.05, -.22, FENDER + .080), (1.05, -.98, FENDER + .080), .017, WOOD, 10)                 # spade
    b.plate((1.05, -1.12, 1.546), .18, .29, .008, .04, STEEL, (0, 0, 1), (0, -1, 0))
    b.cyl((1.05, -.94, 1.565), (1.05, -1.06, 1.552), .021, STEEL, 10)
    for y in (-.36, -.86, -1.20):
        b.box((1.05, y, FENDER + .045), (.05, .03, .09), PAINT, .004)


def deck(b):
    # engine deck: three pairs of long intakes, then the four louvred outlets
    a, c = V((0, ROOF[2].y, TOP)), V((0, ROOF[3].y, ROOF[3].z))
    d = (c - a).normalized()
    n = V((0, d.z, -d.y))
    n = n if n.z > 0 else -n
    lean = rot('X', math.degrees(math.atan2(n.y * -1, n.z)))

    def at(x, t, h=0.0):
        return a + V((x, 0, 0)) + d * t + n * h
    for s in (-1, 1):
        for t in (.24, .62, 1.00):
            o = [(math.cos(k) * .115 + (.205 if math.cos(k) > 0 else -.205), math.sin(k) * .115) for k in [math.tau * (i + .5) / 20 for i in range(20)]]
            b.loft([[at(s * .385 + x * q, t + y * (1 if q == 1 else .84), h) for x, y in o] for q, h in ((1, -.004), (1, .034), (.95, .048))], PAINT)
            b.box(at(s * .385, t - .125, .012), (.09, .035, .03), STEEL, .005, lean)
        for t, h2 in ((1.44, .115), (1.72, .115)):
            b.plate(at(s * .325, t), .54, .245, .016, .03, PAINT, n, -d)
            b.plate(at(s * .325, t, .014), .48, .19, .006, .02, DARK, n, -d)
            for k in range(5):
                b.box(at(s * .325, t - .076 + k * .038, .026), (.485, .024, .005), PAINT, 0, lean @ rot('X', -35))
            for x in (.10, .325, .55):
                b.box(at(s * x, t, .024), (.014, .20, .018), PAINT, 0, lean)
    b.pipe([at(-.60, .10, .002), at(.60, .10, .002)], .006, PAINT, 5)
    b.pipe([at(-.58, 1.26, .002), at(.58, 1.26, .002)], .006, PAINT, 5)
    b.bolts([at(x, t, .001) for x in (-.64, 0, .64) for t in (.05, .81, 1.22)], n, .012, .008, STEEL)
    # battery door on the left wall
    b.mx = Matrix.Identity(4)
    q = V((-.89, -1.20, 1.735))
    m = V((-WALL.x, 0, WALL.z))
    b.plate(q + V((-.018, -.0, 0)), .36, .30, .016, .035, PAINT, m, (0, 0, 1))
    for z in (-.08, .09):
        b.box(q + V((-.022 - z * -.33, -.18, z)), (.04, .05, .04), STEEL, .006)


def stern(b):
    y = -2.86
    b.span((-1.15, y, .89), (1.15, -2.80, FENDER - .012), PAINT, .010)
    # triangular cover of the water jet, folded trim lines, the tow hooks
    tri = [(0, 1.285), (-.275, .80), (.275, .80)]

    def ring(k):
        c = V((0, .955))
        pts = [c + (V(p) - c) * k for p in tri]
        out = []
        for i, p in enumerate(pts):
            a, q = pts[i - 1], pts[(i + 1) % 3]
            for u in range(4):
                t = u / 3
                e, g = p + (a - p).normalized() * .07, p + (q - p).normalized() * .07
                out.append(e * (1 - t) ** 2 + p * 2 * t * (1 - t) + g * t * t)
        return out
    b.loft([[(p.x, y - h, p.y) for p in ring(k)] for k, h in ((1, -.005), (1, .026), (.90, .034))], PAINT)
    b.loft([[(p.x, y - h, p.y) for p in ring(k)] for k, h in ((.78, .030), (.78, .044), (.72, .050))], PAINT)
    b.box((0, y - .055, 1.0), (.022, .022, .30), STEEL, .004)
    b.pipe([(-.55, y - .002, 1.335), (.55, y - .002, 1.335)], .014, PAINT, 8)
    for s in (-1, 1):
        b.pipe([(s * .33, y - .002, 1.13), (s * .56, y - .002, 1.13)], .014, PAINT, 8)
        c = V((s * .55, y - .01, .83))
        b.box(c, (.13, .06, .15), PAINT, .012)
        b.pipe([c + V((-.03, -.03, .04)), c + V((-.03, -.13, .0)), c + V((.03, -.13, .0)), c + V((.03, -.03, .04))], .016, STEEL, 8)
        b.lathe([(0, -.04), (.070, -.04), (.070, .022), (.055, .034), (0, .036)], (s * .585, -2.835, 1.585), (0, -1, 0), PAINT, 18, cap=False)
        b.bolts([(s * 1.08, y - .001, z) for z in (.95, 1.18, 1.42)], (0, -1, 0), .012, .008, STEEL)


def under(b):
    for y in AXLES:
        b.cyl((-.82, y, WZ), (.82, y, WZ), .060, DARK, 12)
        b.lathe([(.06, -.20), (.17, -.08), (.17, .08), (.06, .20)], (.12, y, WZ), (1, 0, 0), DARK, 16)
        for s in (-1, 1):
            b.lathe([(.16, -.05), (.16, .03), (.10, .06), (0, .06)], (s * .76, y, WZ), (s, 0, 0), DARK, 16)
            # leaf springs and shock absorbers
            for k in range(4):
                L = .46 - k * .09
                b.pipe([(s * .60, y + L, WZ + .13 - k * .018), (s * .60, y, WZ + .085 - k * .018), (s * .60, y - L, WZ + .13 - k * .018)], .012, DARK, 4)
            b.cyl((s * .73, y + .10, WZ + .05), (s * .73, y + .16, 1.15), .032, DARK, 10)
    # the four small wheels it lets down to cross trenches, drawn up into the belly
    for s in (-1, 1):
        for y in (.31, -.44):
            b.lathe([(.17, -.08), (.29, -.085), (.325, -.055), (.325, .055), (.29, .085), (.17, .08)], (s * .54, y, .595), (s, 0, 0), RUBBER, 20)
            b.lathe([(.17, .06), (.07, .045), (.06, .09), (0, .09)], (s * .54, y, .595), (s, 0, 0), PAINT, 16, cap=False)


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH[0], (0, 0, 1), .275, (180, 172, .01), "wheel", grip=.10)
    return [(shut, None), (open_, None)]


def wheel(y=AXLES[0]):
    return tyre("Tyre", TX, y, WZ, R, TW, .50, 30, 20, -.05, .11, 6)


def parts():
    return [(body(), None), (wheel(), None), (btr70.turret(RING), None), (btr70.gun(TRUNNION), "Turret")] + openings()

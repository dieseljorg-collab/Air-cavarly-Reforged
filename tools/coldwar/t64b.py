"""T-64B, the main tank of the Soviet 1984 form in Germany: cast turret with its hollow-looking cheeks, smoke tubes round
the front, the searchlight LEFT of the gun, smooth fuel cells along the fenders, two wading tubes behind the turret.
Set to the published sizes: 6.54 m hull, 9.23 m with the gun ahead, 3.42 m over the skirts (3.27 m without), 2.17 m to the
turret roof, 0.50 m under the hull; six small 550 mm steel-rimmed wheels, four return rollers, 540 mm track.
"""
import craft
from craft import Part, cube, span, tube, ball, extrude, bridge, rounded
from kit import *
import t80bv

NAME, SIZE = "t64b", 2048
RING = V((0, .12, 1.40))
TRUNNION = V((0, 1.05, 1.73))
MUZZLE = V((0, 5.95, 1.73))
WHEEL_R, WHEEL_Z = .275, .325
WHEEL_Y = [1.98, 1.20, .41, -.38, -1.17, -1.95]
IDLER, SPROCKET = (2.62, .70, .220), (-2.68, .74, .255)
ROLLERS = [1.55, .50, -.60, -1.70]
TRACK_X, TRACK_W = 1.365, .52
IN, HALF, FENDER, DECK = 1.05, 1.635, 1.015, 1.36
GREEN = (.070, .086, .042)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.035, .038, .033), .5, .5), Lamp=("clean", (.10, .11, .10), .35, .2), Canvas=("dusty", (.085, .085, .050), .95, 0))
NUMBER = "628"
DECALS = [("t64b_number.png", -.395, 1.72, .36, .165, .9)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=76, pitch=.164, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), IDLER] + [(y, .880, .075) for y in ROLLERS] + [SPROCKET], half=.030))
VIEW, VIEW_Z = 1.0, 1.25
GA, GB = V((0, 3.27, .86)), V((0, 1.96, DECK))                       # nose and crest of the glacis
GD = (GB - GA).normalized()
GN = V((0, GD.z, -GD.y))
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))
EYE = V((0, 2.13, 1.462))
VIEWS = dict(eye=((0, 2.13, 1.462), (0, 3.2, 1.34), 80), left=((0, 2.13, 1.462), (-1, 2.13, 1.462), 80), over=((-1.7, 3.3, 2.75), (0, 1.6, 1.4), 50),
             turret=((-2.7, 3.0, 3.3), (0, .2, 1.75), 44), turret_r=((2.8, 2.9, 3.2), (.1, .2, 1.75), 44), turret_b=((2.3, -3.2, 3.3), (0, -.2, 1.75), 44),
             stern=((-2.6, -6.0, 2.5), (0, -2.9, 1.1), 42), nose=((2.3, 5.9, 2.3), (0, 2.7, 1.0), 42), gear=((4.4, 1.2, .85), (1.4, .4, .6), 50), muzzle=((1.0, 7.0, 2.1), (0, 5.3, 1.73), 34))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


def body():
    b = Part("Body")
    hull = extrude([(3.27, .86), (1.96, DECK), (-2.90, DECK), (-3.20, 1.24), (-3.24, .92), (-2.95, .52), (2.66, .50), (3.06, .62)], 'x', -IN, IN)
    hull.bevel(.014, 1).to(b, PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    front(b)
    deck(b)
    stern(b)
    b.lathe([(1.13, -.02), (1.13, .040), (1.04, .046), (.55, .046)], (RING.x, RING.y, DECK), (0, 0, 1), DARK, 40, cap=False)
    return b


def side(b, s):
    # the run of fuel cells and boxes that makes the T-64's smooth flank: one rounded loaf on the fender, cut into lengths
    sec = [(IN - .03, FENDER), (HALF - .01, FENDER), (HALF - .01, 1.215), (HALF - .065, 1.300), (HALF - .16, 1.335), (IN - .03, 1.345)]
    cuts = (1.84, 1.06, .18, -.72, -1.62, -2.42)
    for y0, y1 in zip(cuts, cuts[1:]):
        extrude(sec, 'y', y0 - .006, y1 + .006).bevel(.030, 2, 24).to(b, PAINT)
        c = V((1.30, (y0 + y1) / 2, 1.332))
        b.lathe([(.060, 0), (.060, .020), (.042, .028), (0, .030)], c, (0, 0, 1), PAINT, 14, cap=False)
        for y in (y0 - .16, y1 + .16):                                                # straps over it
            b.pipe([(1.07, y, 1.352), (HALF - .17, y, 1.345), (HALF - .060, y, 1.305), (HALF, y, 1.215), (HALF, y, FENDER + .01)], .009, PAINT, 4)
    # front fender: falls in a soft curve round the idler, with pressed beads and a rubber lip
    f = [(1.85, 1.345), (2.25, 1.330), (2.62, 1.265), (2.96, 1.130), (3.20, .955), (3.31, .775)]
    bridge([[(IN - .03, y, z - .016), (HALF - .005, y, z - .050), (HALF - .005, y, z - .034), (HALF - .065, y, z - .006), (IN - .03, y, z)] for y, z in f]).to(b, PAINT)
    o = [(1.85, FENDER - .02), (2.74, FENDER - .06), (2.98, .93), (3.14, .80), (3.305, .735)] + [(y, z - .040) for y, z in reversed(f)]
    extrude(o, 'x', HALF - .016, HALF).to(b, PAINT)
    for (y, z), (y1, z1) in zip(f[1:], f[2:]):
        for x in (1.24, 1.44):
            b.pipe([(x, y, z + .000), (x, y1, z1 + .000)], .014, PAINT, 5)
    bridge([[(1.08, y, z), (HALF, y, z), (HALF, y - .014, z), (1.08, y - .014, z)] for y, z in ((3.318, .80), (3.335, .56))]).to(b, RUBBER)
    # fender behind: a bin, then the curved mudguard over the sprocket
    r = [(-2.42, 1.300), (-2.74, 1.270), (-3.02, 1.160), (-3.17, 1.000), (-3.21, .84)]
    bridge([[(IN - .03, y, z), (HALF - .01, y, z - .018), (HALF - .01, y, z - .036), (IN - .03, y, z - .018)] for y, z in r]).to(b, PAINT)
    extrude([(y, z - .020) for y, z in r] + [(-3.10, .86), (-2.90, .98), (-2.42, FENDER)], 'x', HALF - .022, HALF - .008).to(b, PAINT)
    b.span((IN, 1.9, FENDER - .016), (HALF, -2.5, FENDER), PAINT)
    # skirt: six rubber-and-steel sheets hung on a rail, wavy lower edge, bolts
    x = HALF + .012
    for k in range(6):
        y0 = 2.34 - k * .80
        low = .64 if k else .70
        extrude([(y0, 1.045), (y0, low + .05), (y0 - .07, low), (y0 - .72, low), (y0 - .785, low + .05), (y0 - .785, 1.045)], 'x', x, x + .014).to(b, RUBBER)
        b.span((x - .004, y0 + .002, .985), (x + .022, y0 - .787, 1.055), PAINT)
        b.bolts([(x + .022, y0 - q, 1.020) for q in (.10, .39, .68)], (1, 0, 0), .014, .010, STEEL)
    if s < 0:
        b.pipe([V((1.20 + .012 * math.sin(k * 1.9), 1.55 - .42 * k, 1.365)) for k in range(10)], .018, STEEL, 6)
    else:
        b.cyl((1.20, 1.5, 1.366), (1.20, .15, 1.366), .016, WOOD, 6)
        b.box((1.20, 1.60, 1.362), (.19, .24, .012), STEEL, 0)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .30, .56, IN - .04, IN + .06, .07)
        if k in (0, 1, 4, 5):
            b.cyl((IN + .03, y + .06, .44), (IN + .03, y + .20, .84), .036, STEEL, 8)
    for y in ROLLERS:
        b.cyl((IN - .03, y, .880), (1.24, y, .880), .030, PAINT, 8)
        b.lathe([(.030, 0), (.074, 0), (.074, .075), (.03, .080), (0, .082)], (1.20, y, .880), (1, 0, 0), STEEL, 12, cap=False)
    tube((IN - .03, SPROCKET[0], SPROCKET[1]), (1.22, SPROCKET[0], SPROCKET[1]), .20, 18).bevel(.012, 1).to(b, PAINT)
    b.box((IN + .04, IDLER[0] - .18, IDLER[1] - .02), (.10, .42, .13), PAINT, .018)


def front(b):
    # the V-shaped splash board across the glacis, its strengthening ribs pressed beside it
    for s in (-1, 1):
        a, c = glacis(0, .62, .0), glacis(s * .98, 1.06, .0)
        o = bridge([[p - GN * .01, p + GN * .075, p + GN * .075 + GD * .014, p - GN * .01 + GD * .014] for p in (a, c)])
        o.to(b, PAINT)
        for k in (.25, .55, .85):
            p = a.lerp(c, k)
            bridge([[p + V((-.007, 0, 0)), p + V((.007, 0, 0)), p + V((.007, 0, 0)) + GN * .062, p + V((-.007, 0, 0)) + GN * .062],
                    [p + V((-.007, 0, 0)) + GD * .085, p + V((.007, 0, 0)) + GD * .085, p + V((.007, 0, 0)) + GD * .084 + GN * .004, p + V((-.007, 0, 0)) + GD * .084 + GN * .004]]).to(b, PAINT)
        # towing hook with its latch, head lamp in a cage, side lamp
        g = glacis(s * .66, .20)
        b.pipe(round_path([g, g + GN * .13, g + GN * .165 - GD * .07, g + GN * .10 - GD * .15, g - GD * .15], .05, 3), .021, PAINT, 6)
        g = glacis(s * .86, .58)
        c_ = g + V((0, .05, .145))
        head_lamp(b, c_, .085, .13, False, DARK if s < 0 else PAINT)
        b.cyl(g, c_ - V((0, .05, .05)), .022, PAINT, 6)
        b.pipe(round_path([g + V((-.13, 0, 0)), g + V((-.13, 0, .27)), g + V((.13, 0, .27)), g + V((.13, 0, 0))], .06, 3), .013, PAINT, 5)
        for dx in (-.05, .05):
            b.pipe(round_path([g + V((dx, 0, .27)), g + V((dx, .22, .25)), g + V((dx, .22, .0)), g + V((dx, .10, -.03))], .07, 3), .009, PAINT, 5)
        q = V((s * .70, 3.10, .74))
        b.pipe([q + V((-.07, 0, 0)), q + V((-.07, .12, -.02)), q + V((.07, .12, -.02)), q + V((.07, 0, 0))], .024, PAINT, 6)
    # grab irons, spare track shoes under the splash board's foot, the self-digging blade's edge beneath the nose
    for k in range(5):
        x = -.42 + k * .21
        b.box(glacis(x, .36, .016), (.19, .155, .045), STEEL, .010, GR)
        b.box(glacis(x, .36, .045), (.030, .10, .040), STEEL, .005, GR)
    b.box(V((0, 3.155, .735)), (2.02, .035, .30), PAINT, .008, rot('X', -40))
    for x in (-.8, -.27, .27, .8):
        b.box(V((x, 3.185, .735)), (.06, .035, .24), PAINT, .006, rot('X', -40))
    # the driver in the middle: hatch, collar, three periscopes under a hood
    craft.lid(b, (0, 1.60, DECK), (0, 0, 1), (0, 1, 0), .56, .46, .16, .034, seg=5)
    handle(b, (-.07, 1.64, DECK + .03), (.07, 1.64, DECK + .03), (0, 0, .040), .011)
    h = extrude([(1.86, DECK - .01), (1.86, DECK + .085), (1.93, DECK + .105), (2.035, DECK + .090), (2.045, DECK - .04)], 'x', -.36, .36)
    h.bevel(.012, 1).to(b, PAINT)
    for x in (-.23, 0, .23):
        b.box((x, 2.046, DECK + .040), (.17, .010, .055), GLASS, 0)
    for x in (-.55, .55):
        handle(b, (x, 1.70, DECK), (x, 1.82, DECK), (0, 0, .05), .012)


def deck(b):
    z = DECK
    # the flat engine roof: two long ribbed lifting covers, the ejector's exhaust grille right across the stern
    for x0, x1 in ((-.99, -.03), (.03, .99)):
        craft.lid(b, ((x0 + x1) / 2, -1.72, z), (0, 0, 1), (0, 1, 0), x1 - x0, 1.10, .04, .022)
        for k in range(6):
            b.box(((x0 + x1) / 2, -1.27 - k * .18, z + .027), (.80, .040, .020), PAINT, .006)
        b.cyl((x0 + .15, -1.155, z + .025), (x1 - .15, -1.155, z + .025), .022, PAINT, 8)
        for y in (-1.45, -2.0):
            b.lathe([(.05, 0), (.045, .018), (0, .022)], ((x0 + x1) / 2, y, z + .020), (0, 0, 1), STEEL, 10, cap=False)
    span((-1.0, -2.32, z - .01), (1.0, -2.86, z + .026)).bevel(.008, 1).to(b, PAINT)
    b.span((-.93, -2.37, z + .024), (.93, -2.81, z + .029), DARK)
    for k in range(7):
        b.box((0, -2.40 - k * .062, z + .040), (1.86, .036, .010), PAINT, 0, rot('X', -30))
    for x in (-.62, -.31, 0, .31, .62):
        b.span((x - .010, -2.37, z + .026), (x + .010, -2.81, z + .056), PAINT)


def stern(b):
    y = -3.22
    # back plate with the long exhaust outlet slot, the log for bogged tanks slung on chains, hooks, lamps
    n = V((0, -.99, .12)).normalized()
    box = span((-.92, y + .05, 1.09), (.92, y - .085, 1.235))
    box.cut(span((-.88, y - .03, 1.112), (.88, y - .2, 1.213)), mat=DARK).bevel(.008, 1).to(b, PAINT)
    for k in range(3):
        b.box((0, y - .065, 1.137 + k * .026), (1.76, .035, .007), PAINT, 0, rot('X', 25))
    for x in (-.55, 0, .55):
        b.span((x - .009, y - .03, 1.112), (x + .009, y - .082, 1.213), PAINT)
    drum(b, (-1.28, y - .215, .985), (1.28, y - .215, .985), .125, WOOD, (), 12)
    for x in (-.78, .78):
        b.pipe(round_path([V((x, y + .02, 1.08)), V((x, y - .20, 1.125)), V((x, y - .355, .99)), V((x, y - .20, .845)), V((x, y + .04, .87))], .10, 3), .014, STEEL, 6)

    def half(s):
        q = V((.62, y + .06, .70))
        b.pipe(round_path([q + V((-.07, 0, 0)), q + V((-.07, -.15, -.02)), q + V((.07, -.15, -.02)), q + V((.07, 0, 0))], .05, 3), .024, PAINT, 6)
        drum(b, (.17, y - .27, 1.56), (1.06, y - .27, 1.56), .275, PAINT, (.03, .35, .65, .97), 22)           # the two drop tanks in their cradles
        b.lathe([(.032, 0), (.032, .030), (0, .032)], (.30, y - .27, 1.834), (0, 0, 1), STEEL, 10, cap=False)
        for x in (.36, .87):
            arc = [V((x, y - .27 + .296 * math.cos(math.radians(a)), 1.56 + .296 * math.sin(math.radians(a)))) for a in range(-20, -181, -20)]
            b.pipe([V((x, y + .10, 1.325))] + arc, .018, PAINT, 6)
            b.lathe([(.276, -.02), (.284, -.016), (.284, .016), (.276, .02)], (x, y - .27, 1.56), (1, 0, 0), STEEL, 22, cap=False)
        b.lathe([(.052, -.02), (.052, .030), (.042, .035), (.040, .030)], (1.40, -3.165, 1.06), (0, -1, 0), PAINT, 14, cap=False)
        b.lathe([(.041, .030), (0, .037)], (1.40, -3.165, 1.06), (0, -1, 0), LAMP, 12, cap=False)
    b.both(half)


# --- turret ----------------------------------------------------------------------------------------------------
def plan(a):
    """The casting seen from above: the radius at `a` degrees from straight ahead, bulging cheeks, drawn-in back."""
    pts = ((0, 1.02), (14, 1.12), (30, 1.27), (48, 1.32), (70, 1.24), (95, 1.14), (125, 1.08), (155, 1.08), (180, 1.06))
    a = abs(a)
    for (a0, r0), (a1, r1) in zip(pts, pts[1:]):
        if a <= a1:
            f = (a - a0) / (a1 - a0)
            f = f * f * (3 - 2 * f)
            return r0 + (r1 - r0) * f


SHELL = ((1.415, .84), (1.45, .915), (1.53, .975), (1.63, 1.0), (1.74, .975), (1.86, .895), (1.96, .785), (2.03, .665), (2.07, .535), (2.085, .36))


def skin(a, z, h=0.0):
    """A point on the casting at angle a and height z, h out of it, and the way out there."""
    for (z0, k0), (z1, k1) in zip(SHELL, SHELL[1:]):
        if z <= z1:
            f = (z - z0) / (z1 - z0)
            k, slope = k0 + (k1 - k0) * f, (k1 - k0) / (z1 - z0)
            break
    r = plan(a)
    d = V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
    n = V((d.x, d.y, -slope * r)).normalized()
    return V((0, RING.y, 0)) + d * (r * k) + V((0, 0, z)) + n * h, n


def turret():
    t = Part("Turret", RING)
    N = 48
    shell = bridge([[V((math.sin(math.radians(a)) * plan(a if a <= 180 else 360 - a) * k, RING.y + math.cos(math.radians(a)) * plan(a if a <= 180 else 360 - a) * k, z)) for a in [-360 * i / N % 360 for i in range(N)]] for z, k in SHELL])
    shell.cut(span((-.20, 2, 1.55), (.20, RING.y + .60, 1.93)).bevel(.05, 2), mat=DARK)                     # the gun's opening
    shell.to(t, PAINT)
    # casting line round it, lifting hooks welded to the cheeks and the back
    for a, z in ((38, 1.90), (-38, 1.90), (150, 1.86), (-150, 1.86)):
        p, n = skin(a, z)
        u = V((-math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        t.pipe(round_path([p - u * .07, p - u * .06 + n * .09, p + u * .06 + n * .09, p + u * .07], .04, 3), .018, PAINT, 6)
    mantlet(t)
    roof(t)
    tubes(t)
    rear(t)
    return t


def mantlet(t):
    z = TRUNNION.z
    # canvas boot round the gun, clamped to a frame on the casting
    t.lathe([(.245, .98), (.275, 1.09), (.262, 1.19), (.225, 1.27), (.195, 1.36), (.165, 1.38), (.135, 1.375)], (0, 0, z), (0, 1, 0), CANVAS, 22, cap=False)
    for r, y in ((.270, 1.145), (.218, 1.30)):
        t.lathe([(r - .03, y - .020), (r + .010, y - .010), (r + .010, y + .010), (r - .03, y + .020)], (0, 0, z), (0, 1, 0), DARK, 22, cap=False)
    # L-4A searchlight on its bracket left of the gun, the coaxial gun's port right
    l = V((-.52, 1.50, z + .015))
    t.lathe([(0, -.24), (.07, -.24), (.165, -.13), (.200, -.02), (.200, .055), (.186, .062), (.180, .048)], l, (0, 1, 0), PAINT, 24, cap=False)
    t.lathe([(.184, .050), (.12, .060), (0, .064)], l, (0, 1, 0), LAMP, 24, cap=False)
    for dz in (-.15, .15):
        t.box(l + V((0, -.03, dz * 1.36)), (.07, .09, .04), PAINT, .008)
    t.pipe(round_path([l + V((.0, -.04, -.21)), l + V((0, -.24, -.22)), skin(-24, 1.58)[0]], .08, 3), .026, PAINT, 7)
    t.pipe(round_path([l + V((.0, -.04, .21)), l + V((0, -.20, .21)), skin(-26, 1.90)[0]], .08, 3), .020, PAINT, 7)
    t.pipe([l + V((0, -.22, .0)), l + V((.06, -.34, -.04)), skin(-20, 1.70)[0]], .012, DARK, 5)
    t.lathe([(.040, -.16), (.040, .02), (.022, .025), (.020, -.06), (0, -.06)], (.27, 1.20, z + .06), (0, 1, 0), DARK, 12, cap=False)


def roof(t):
    # gunner's 1G42 sight left of the gun in its armoured head, the missile's guidance aerial box on the right
    h = cube((-.46, .74, 2.095), (.30, .36, .27)).taper(lambda q: q.z > 2.1, (.92, .88, 1), (-.46, .70, 2.0))
    h.cut(cube((-.46, .92, 2.155), (.19, .10, .10)), mat=DARK).bevel(.014, 1).to(t, PAINT)
    t.box((-.46, .884, 2.155), (.18, .008, .09), GLASS, 0)
    b_ = cube((.36, .92, 2.02), (.30, .34, .21)).taper(lambda q: q.y > .95, (.94, 1, .70), (.36, 1.0, 1.95))
    b_.bevel(.018).to(t, PAINT)
    t.box((.36, 1.093, 2.008), (.22, .010, .105), DARK, .004)
    # night sight before the gunner's hatch
    t.lathe([(.090, -.06), (.090, .10), (.075, .125), (0, .128)], (-.74, .46, 2.03), (0, 0, 1), PAINT, 16, cap=False)
    t.box((-.74, .552, 2.09), (.10, .010, .060), GLASS, 0)
    # gunner's hatch, left
    c = V((-.50, .02, 2.075))
    t.lathe([(.33, -.09), (.33, .020), (.300, .040), (.296, .062), (.24, .082), (0, .090)], c, (0, 0, 1), PAINT, 28, cap=False)
    t.lathe([(.075, 0), (.075, .040), (.05, .052), (0, .053)], c + V((.05, -.05, .084)), (0, 0, 1), PAINT, 12, cap=False)
    handle(t, c + V((-.18, .10, .072)), c + V((-.02, .15, .076)), (0, 0, .042), .011)
    t.cyl(c + V((-.12, -.31, .045)), c + V((.12, -.31, .045)), .022, PAINT, 8)
    periscope(t, c + V((.0, .385, -.035)), .19, .09, .10)
    periscope(t, c + V((-.32, .22, -.075)), .16, .09, .11, -52)
    # commander's cupola, right: ring with its glass blocks, TKN-3 head, lamp, the remotely laid NSVT
    c = V((.48, -.02, 2.075))
    t.lathe([(.41, -.26), (.40, .060), (.365, .095), (.345, .120), (.28, .140), (0, .158)], c, (0, 0, 1), PAINT, 32, cap=False)
    for a in (-78, -42, 42, 78, 135, -135):
        periscope(t, c + rot('Z', -a) @ V((0, .345, .050)), .15, .08, .085, a)
    cube(c + V((0, .355, .115)), (.23, .15, .15)).bevel(.018).to(t, PAINT)
    t.box(c + V((0, .433, .125)), (.16, .010, .070), GLASS, 0)
    head_lamp(t, c + V((-.20, .44, .19)), .085, .12, False)
    t.cyl(c + V((-.20, .36, .05)), c + V((-.20, .36, .16)), .020, PAINT, 6)
    t80bv.nsvt(t, c + V((0, -.22, .145)))
    # aerial, ventilator, wind gauge mast
    t.lathe([(.050, -.03), (.050, .05), (.030, .08), (.020, .19), (.008, .23)], (-.52, -.58, 2.00), (0, 0, 1), DARK, 8)
    t.cyl((-.52, -.58, 2.21), (-.52, -.62, 3.8), .006, DARK, 4)
    t.lathe([(.12, -.06), (.12, .045), (.09, .07), (0, .075)], (.0, -.48, 2.055), (0, 0, 1), PAINT, 18, cap=False)
    t.cyl((.16, -.66, 1.95), (.16, -.66, 2.44), .012, PAINT, 6)
    t.cyl((.16, -.66, 2.44), (.16, -.66, 2.51), .028, DARK, 8)


def tubes(t):
    """902B smoke dischargers on the cheeks: four to the left, four to the right, on their common plates."""
    for s in (-1, 1):
        for k in range(4):
            a = s * (47 + k * 9.5)
            p, n = skin(a, 1.79 + (k % 2) * .075)
            d = (V((math.sin(math.radians(a * .72)), math.cos(math.radians(a * .72)), .42))).normalized()
            q = p + n * .115
            t.lathe([(0, -.15), (.040, -.15), (.046, -.12), (.046, .14), (.038, .145), (.036, .06), (0, .06)], q, d, PAINT, 12, cap=False)
            t.lathe([(.046, .02), (.053, .026), (.053, .050), (.046, .056)], q, d, PAINT, 12, cap=False)
            t.cyl(p - n * .02, q - d * .06, .022, PAINT, 6)
    # hand rails on the flanks for the riding infantry
        for a0, a1 in ((92, 118),):
            a_, c_ = skin(s * a0, 1.80)[0], skin(s * a1, 1.80)[0]
            o = V((s * .07, 0, .02))
            t.pipe(round_path([a_, a_ + o, c_ + o, c_], .05, 3), .013, PAINT, 6)


def rear(t):
    # boxes round the back of the casting, each with its lid, straps and buckles
    for a, w, d in ((-112, .62, .30), (-148, .62, .32), (148, .62, .32), (112, .62, .30)):
        n = V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
        r = plan(a) + d * .5 - .035
        c = V((0, RING.y, 1.685)) + n * r
        if abs(a) < 120:
            c.z += .0
        R = rot('Z', -a)
        cube((0, 0, 0), (w, d, .30)).bevel(.020).turn(Matrix.Translation(c) @ R.to_4x4()).to(t, PAINT)
        cube((0, 0, .160), (w + .016, d + .016, .026)).bevel(.006, 1).turn(Matrix.Translation(c) @ R.to_4x4()).to(t, PAINT)
        for x in (-w * .28, w * .28):
            t.box(c + R @ V((x, d / 2 + .010, .11)), (.045, .020, .10), STEEL, 0, R)
    # the two wading tubes strapped across behind, one above the other
    for y, z, r, x0, x1 in ((-1.43, 1.735, .165, -1.02, .98), (-1.24, 2.005, .120, -.86, .80)):
        drum(t, (x0, y, z), (x1, y, z), r, PAINT, (.10, .90), 22)
        for x in (x0 * .55, x1 * .55):
            t.lathe([(r + .001, -.018), (r + .006, -.014), (r + .006, .014), (r + .001, .018)], (x, y, z), (1, 0, 0), STEEL, 22, cap=False)
    for x in (-.52, .52):
        t.pipe([(x, -.96, 1.60), (x, -1.30, 1.56), (x, -1.45, 1.565)], .018, PAINT, 6)
        t.pipe([(x * .9, -.94, 1.84), (x * .9, -1.14, 1.875), (x * .9, -1.24, 1.885)], .016, PAINT, 6)


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # 2A46-2 in its thermal sleeve: four lengths with flanges and clamp bands, the extractor beyond the middle
    prof = [(.165, 1.28), (.150, 1.44), (.138, 1.47), (.136, 2.26), (.147, 2.27), (.147, 2.31), (.128, 2.32), (.124, 3.16), (.135, 3.17), (.135, 3.21),
            (.122, 3.22), (.164, 3.32), (.172, 3.38), (.172, 3.92), (.164, 4.00), (.118, 4.10), (.112, 4.12), (.108, 4.90), (.119, 4.91), (.119, 4.95), (.104, 4.96), (.098, 5.74), (.091, 5.76), (.091, 5.95)]
    barrel(g, prof, 0, z, PAINT, 22)
    for y, r in ((1.85, .137), (2.72, .126), (4.50, .110), (5.34, .101)):
        g.lathe([(r, y - .014), (r + .008, y - .008), (r + .008, y + .008), (r, y + .014)], (0, 0, z), (0, 1, 0), STEEL, 22, cap=False)
    for y in (1.50, 2.20, 2.38, 3.10, 4.18, 4.84):                                      # the sleeve's screwed seam along the top
        g.box((0, y, z + .125 if y < 3.2 else z + .110), (.035, .05, .030), STEEL, 0)
    # the muzzle end of the sleeve is bare steel where the collimator ring sits
    g.lathe([(.092, 5.80), (.101, 5.805), (.101, 5.835), (.092, 5.84)], (0, 0, z), (0, 1, 0), STEEL, 22, cap=False)
    return g


def openings():
    """He drives with the hatch shut: the gun lies over it. The same three periscopes as in the T-80."""
    old = t80bv.EYE
    t80bv.EYE = EYE
    try:
        return t80bv.openings()
    finally:
        t80bv.EYE = old


def parts():
    # the T-64's small wheel: a steel tyre round a dished aluminium disc with a big hub cap
    face = [(.94, -.004), (.90, -.018), (.80, -.046), (.58, -.052), (.50, -.018), (.34, .008), (.31, .034), (.20, .046), (0, .050)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, .15, .11, face, .030, 24, 8), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .13, .12, [(.9, -.01), (.5, -.05), (.34, -.03), (.3, .02), (0, .03)], .02, 20, 6), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .17, 12, .62, .034), None), (shoe(.164, TRACK_W, True), None),
            (turret(), None), (gun(), "Turret")] + openings()

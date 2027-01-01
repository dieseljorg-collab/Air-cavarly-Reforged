"""T-64B, the main tank of the Soviet 1984 form in Germany: cast turret with its hollow-looking cheeks, smoke tubes round
the front, the searchlight LEFT of the gun, smooth fuel cells along the fenders, two wading tubes behind the turret.
Set to the published sizes: 6.54 m hull, 9.23 m with the gun ahead, 3.42 m over the skirts (3.27 m without), 2.17 m to the
turret roof, 0.50 m under the hull; six small 550 mm steel-rimmed wheels, four return rollers, 540 mm track.
"""
import craft
from cast import Casting, boot
from craft import Part, cube, span, tube, ball, extrude, bridge, rounded
from kit import *
import mg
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
DECALS = [("t64b_number.png", -.24, 1.665, .36, .165, .9)]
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
        for x in (1.14, 1.23, 1.32, 1.41, 1.50):
            b.pipe([(x, y, z - (x - IN) * .01), (x, y1, z1 - (x - IN) * .01)], .012, PAINT, 5)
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
# The casting, after photographs of T-64B in museums and the 1976 works pictures: widest at its FOOT, which sits right on
# the deck; the cheeks lean in from there without any bulge, a soft shoulder, then a long flat fall from the cupola to the gun.
PLAN = ((0, 1.10), (22, 1.24), (45, 1.35), (68, 1.35), (90, 1.28), (112, 1.19), (135, 1.13), (158, 1.10), (180, 1.09))
# height over the foot: how far in, at the cheeks / at the back
RISE = ((1.388, .985, .985), (1.410, 1.0, 1.0), (1.56, .985, .975), (1.72, .945, .935), (1.85, .880, .890), (1.955, .765, .815), (2.035, .580, .690), (2.085, .360, .470), (2.100, .140, .200))


def _push(s):
    """The cheeks pushed out with proportional editing."""
    for x in (-1, 1):
        s.proportional((x * .80, RING.y + .86, 1.70), (x * .022, .030, 0), .55)


CAST = Casting(RING, PLAN, RISE, .045, 1.70, _push, 1.394)
casting, skin = CAST.shell, CAST.skin


def top(x, y):
    return CAST.top(x, y)[0].z


def turret():
    t = Part("Turret", RING)
    shell = casting()
    shell.cut(span((-.215, 2, 1.50), (.215, RING.y + .60, 1.955)).bevel(.06, 3), mat=DARK)                     # the gun's opening
    shell.to(t, PAINT)
    # the seam of the cast halves low round the flanks, as a raised weld; lifting hooks; the plug welds of the cheek filling
    for s in (-1, 1):
        t.pipe([skin(s * a, 1.475, .001)[0] for a in range(24, 171, 7)], .006, PAINT, 5)
        for a, z in ((30, 1.86), (152, 1.86)):
            p, n = skin(s * a, z)
            u = V((-math.cos(math.radians(s * a)), math.sin(math.radians(s * a)), 0))
            t.pipe(round_path([p - u * .07 - n * .01, p - u * .06 + n * .085, p + u * .06 + n * .085, p + u * .07 - n * .01], .04, 3), .018, PAINT, 6)
        q, n = skin(s * 33, 1.66)
        t.lathe([(.075, -.01), (.075, .006), (.068, .010), (0, .010)], q, n, PAINT, 18, cap=False)
    mantlet(t)
    roof(t)
    tubes(t)
    rear(t)
    return t


def mantlet(t):
    z = TRUNNION.z
    boot(t, CAST.ray, z, 1.36, .158, .176)
    # L-4A searchlight on its bracket left of the gun, the coaxial gun's port right
    l = V((-.52, 1.50, z + .015))
    t.lathe([(0, -.24), (.07, -.24), (.165, -.13), (.200, -.02), (.200, .055), (.186, .062), (.180, .048)], l, (0, 1, 0), PAINT, 24, cap=False)
    t.lathe([(.184, .050), (.12, .060), (0, .064)], l, (0, 1, 0), LAMP, 24, cap=False)
    for dz in (-.15, .15):
        t.box(l + V((0, -.03, dz * 1.36)), (.07, .09, .04), PAINT, .008)
    t.pipe(round_path([l + V((.0, -.04, -.21)), l + V((0, -.24, -.22)), skin(-24, 1.58)[0]], .08, 3), .026, PAINT, 7)
    t.pipe(round_path([l + V((.0, -.04, .21)), l + V((0, -.20, .21)), skin(-26, 1.90)[0]], .08, 3), .020, PAINT, 7)
    t.pipe([l + V((0, -.22, .0)), l + V((.06, -.34, -.04)), skin(-20, 1.70)[0]], .012, DARK, 5)
    t.lathe([(.052, -.16), (.052, .02), (.022, .025), (.020, -.06), (0, -.06)], (.34, 1.145, z + .05), (0, 1, 0), DARK, 12, cap=False)


def roof(t):
    # gunner's 1G42 sight left of the gun: armoured head with open shutters, its bolted foot
    x, y = -.50, .62
    z = top(x, y)
    t.box((x, y - .02, z + .006), (.38, .46, .030), PAINT, .008, rot('X', -5))
    h = cube((x, y, z + .125), (.29, .34, .25)).taper(lambda q: q.z > z + .15, (.92, .86, 1), (x, y - .05, z))
    h.cut(cube((x, y + .18, z + .150), (.20, .16, .130)), mat=DARK).bevel(.014, 2).to(t, PAINT)
    t.box((x, y + .106, z + .150), (.198, .010, .128), GLASS, 0)
    for s in (-1, 1):
        extrude([(y + .14, z + .075), (y + .235, z + .085), (y + .225, z + .235), (y + .12, z + .238)], 'x', x + s * .128 - .006, x + s * .128 + .006).bevel(.003, 1).to(t, PAINT)
    extrude([(y + .10, z + .232), (y + .255, z + .222), (y + .255, z + .232), (y + .10, z + .246)], 'x', x - .142, x + .142).bevel(.003, 1).to(t, PAINT)
    # the guided missile's aerial in its box right of the gun
    x, y = .40, .80
    z = top(x, y)
    b_ = cube((x, y, z + .085), (.27, .32, .22)).taper(lambda q: q.y > y + .05, (.94, 1, .74), (x, y, z))
    b_.bevel(.018, 2).to(t, PAINT)
    t.box((x, y + .161, z + .070), (.20, .010, .095), DARK, .004)
    for s in (-1, 1):
        t.bolts([(x + s * .138, y + q, z + .05) for q in (-.10, .04)], (s, 0, 0), .014, .010, STEEL)
    # night sight before the gunner's hatch
    x, y = -.84, .40
    z = top(x, y)
    t.lathe([(.088, -.06), (.088, .100), (.073, .125), (0, .128)], (x, y, z), (0, 0, 1), PAINT, 18, cap=False)
    t.box((x, y + .088, z + .075), (.10, .012, .060), GLASS, 0)
    # gunner's hatch, left: collar on the casting, domed lid with its ventilator, hinge, spring, handles
    c = V((-.50, -.04, 2.080))
    t.lathe([(.345, -.16), (.335, .012), (.300, .030), (.298, .055), (.245, .080), (0, .090)], c, (0, 0, 1), PAINT, 32, cap=False)
    t.lathe([(.080, -.005), (.080, .040), (.060, .052), (0, .054)], c + V((.05, -.05, .084)), (0, 0, 1), PAINT, 14, cap=False)
    handle(t, c + V((-.18, .10, .068)), c + V((-.02, .15, .072)), (0, 0, .042), .011)
    t.cyl(c + V((-.13, -.318, .040)), c + V((.13, -.318, .040)), .020, PAINT, 10)
    for s in (-.09, .09):
        t.box(c + V((s, -.255, .050)), (.045, .14, .022), PAINT, .005, rot('X', 8))
    periscope(t, c + V((.02, .400, -.045)), .19, .09, .10)
    periscope(t, c + V((-.33, .22, -.095)), .16, .09, .11, -52)
    # commander's cupola, right: the bolted bearing ring, the turning drum with its glass blocks, the hatch
    c = V((.50, -.04, 2.090))
    t.lathe([(.450, -.20), (.440, .010), (.430, .022), (.385, .024)], c, (0, 0, 1), PAINT, 36, cap=False)
    t.bolts([c + V((math.cos(k * math.tau / 20) * .412, math.sin(k * math.tau / 20) * .412, .023)) for k in range(20)], (0, 0, 1), .013, .012, STEEL)
    t.lathe([(.385, .0), (.375, .085), (.350, .112), (.300, .126), (0, .150)], c, (0, 0, 1), PAINT, 36, cap=False)
    for a in (-76, -40, 40, 76, 135, -135):
        periscope(t, c + rot('Z', -a) @ V((0, .345, .052)), .15, .08, .085, a)
    # TKN-3 sight in its swinging head, the OU-3 lamp coupled above it on a fork
    cube(c + V((0, .365, .125)), (.235, .16, .15)).taper(lambda q: q.z > c.z + .15, (.92, .85, 1), c + V((0, .34, 0))).bevel(.018, 2).to(t, PAINT)
    t.box(c + V((0, .441, .125)), (.16, .016, .070), GLASS, 0)
    for s in (-1, 1):
        t.box(c + V((s * .125, .37, .125)), (.020, .05, .05), PAINT, .006)
    l = c + V((-.245, .40, .215))
    head_lamp(t, l, .090, .13, False)
    t.pipe(round_path([c + V((-.13, .37, .125)), c + V((-.245, .36, .115)), l + V((0, -.06, -.03))], .03, 3), .014, PAINT, 7)
    mg.nsvt(t, c + V((0, -.05, .138)))
    # aerial, ventilator, wind gauge mast
    z = top(-.52, -.66)
    t.lathe([(.060, -.03), (.060, .030), (.045, .045), (.040, .085), (.024, .10), (.028, .13), (.018, .15), (.022, .18), (.010, .22)], (-.52, -.66, z), (0, 0, 1), DARK, 10)
    t.cyl((-.52, -.66, z + .20), (-.52, -.70, 3.8), .006, DARK, 4)
    z = top(0, -.50)
    t.lathe([(.12, -.06), (.12, .045), (.09, .07), (0, .075)], (.0, -.50, z), (0, 0, 1), PAINT, 20, cap=False)
    z = top(.14, -.74)
    t.lathe([(.035, -.02), (.035, .02), (.012, .03)], (.14, -.74, z), (0, 0, 1), PAINT, 10, cap=False)
    t.cyl((.14, -.74, z), (.14, -.74, 2.44), .010, PAINT, 6)
    t.lathe([(0, 0), (.024, .0), (.028, .02), (.028, .05), (.020, .07), (0, .072)], (.14, -.74, 2.43), (0, 0, 1), DARK, 10, cap=False)


def tubes(t):
    """902B smoke dischargers: four a side in one row along the cheek, all leaning forward and up, each on its welded lug."""
    for s in (-1, 1):
        for k in range(4):
            a = s * (43 + k * 9.5)
            p, n = skin(a, 1.655 + .012 * k)
            d = V((s * .42, .64, .64)).normalized()
            q = p + n * .085
            t.lathe([(0, -.150), (.034, -.150), (.046, -.135), (.046, .150), (.050, .152), (.050, .168), (.040, .168), (.036, .06), (0, .06)], q, d, PAINT, 14, cap=False)
            for y in (-.07, .05):
                t.lathe([(.046, y - .012), (.052, y - .010), (.052, y + .010), (.046, y + .012)], q, d, PAINT, 14, cap=False)
            t.cyl(p - n * .02, q - d * .01, .024, PAINT, 8)
            t.cyl(p - n * .02 - V((0, 0, .06)), q - d * .09, .016, PAINT, 7)
            t.pipe([q - d * .148, q - d * .18 - n * .03, skin(a, 1.53)[0]], .006, RUBBER, 5)
        # hand rail for the riding infantry on the shoulder
        a_, c_ = skin(s * 62, 1.88)[0], skin(s * 78, 1.88)[0]
        o = V((s * .075, 0, .03))
        t.pipe(round_path([a_, a_ + o, c_ + o, c_], .05, 3), .013, PAINT, 6)


def rear(t):
    # the stowage box on the right flank below the cupola: folded from sheet, its foot drawn in, lid with three latches
    def bin_(pts, z0, z1, drawn):
        """pts: its plan, inner edge against the casting."""
        m = sum((V((*p, 0)) for p in pts), V()) / len(pts)
        o = lambda z, k: [V((m.x + (x - m.x) * k, m.y + (y - m.y) * k, z)) for x, y in pts]
        bridge([o(z0, drawn), o(z0 + .10, 1), o(z1 - .02, 1)]).bevel(.012, 2).to(t, PAINT)
        bridge([o(z1 - .024, 1.018), o(z1, 1.018), o(z1 + .010, .97)]).bevel(.004, 1).to(t, PAINT)

    def latch(p, n, z):
        n = V((*n, 0)).normalized()
        R = rot('Z', math.degrees(math.atan2(-n.x, n.y)))
        p = V((*p, z))
        t.box(p + n * .006, (.040, .012, .095), STEEL, .002, R)
        t.cyl(p + n * .014 + R @ V((-.022, 0, .020)), p + n * .014 + R @ V((.022, 0, .020)), .007, STEEL, 6)
        t.box(p + n * .012 + V((0, 0, .050)), (.055, .014, .012), PAINT, 0, R)

    for s in (-1, 1):
        o = [(1.08, .22), (1.43, .16), (1.47, .05), (1.43, -.56), (1.30, -.66), (1.02, -.56)]
        bin_([(s * x, y) for x, y in (o if s < 0 else reversed(o))], 1.50, 1.875, .90)
        for y in (.00, -.24, -.47):
            latch((s * (1.475 - (.05 - y) * .066), y), (s, 0), 1.800)
        # corner boxes behind it, three flat lids round the back
        o = [(.98, -.70), (1.20, -.76), (1.16, -.98), (.74, -1.26), (.60, -1.12), (.70, -.86)]
        bin_([(s * x, y) for x, y in (o if s < 0 else reversed(o))], 1.52, 1.85, .92)
        latch((s * .97, -1.118), (s * .55, -.83), 1.775)
    # two spare NSVT belt boxes on a shelf across the back
    span((-.50, -1.17, 1.535), (.50, -.92, 1.55)).bevel(.003, 1).to(t, PAINT)
    for x in (-.37, .17):
        with mg.at(t, (x + .10, -1.06, 1.552), rot('Z', 90)):
            mg.box_ribbed(t, (-.07, -.21, 0), (.07, .21, .235), 3)
    # the big wading tube across the back on two bowed straps, its cover clamped on; the thin one before it
    for y, z, r, x0, x1 in ((-1.40, 1.800, .165, -.98, 1.20), (-1.12, 1.975, .105, -.80, .86)):
        t.lathe([(0, 0), (r - .03, 0), (r, .012), (r, .10), (r + .008, .102), (r + .008, .125), (r, .127), (r, x1 - x0 - .13), (r + .012, x1 - x0 - .125), (r + .012, x1 - x0 - .07), (r, x1 - x0 - .065), (r, x1 - x0 - .01), (r - .012, x1 - x0), (r - .020, x1 - x0), (r - .024, x1 - x0 - .03), (0, x1 - x0 - .03)], (x0, y, z), (1, 0, 0), PAINT, 26, cap=False)
        for k in (.33, .66):
            x = x0 + (x1 - x0) * k
            t.lathe([(r - .002, -.020), (r + .005, -.018), (r + .005, .018), (r - .002, .020)], (x, y, z), (1, 0, 0), STEEL, 26, cap=False)
            t.box((x, y + .02, z + r + .010), (.040, .05, .016), STEEL, .003)
    for x in (-.55, .55):
        t.pipe(round_path([V((x, -.90, 1.58)), V((x, -1.28, 1.56)), V((x, -1.47, 1.625))], .06, 3), .020, PAINT, 7)
        t.pipe(round_path([V((x * .8, -.84, 1.90)), V((x * .8, -1.12, 1.855))], .04, 3), .018, PAINT, 7)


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

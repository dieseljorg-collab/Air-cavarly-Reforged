"""M113A2 armoured personnel carrier, from a scaled five-view drawing. 4.86 m long, 2.69 m wide,
1.83 m to the roof, 2.5 m over the .50 calibre machine gun; five 610 mm wheels, track 381 mm wide.
The gun stands on the commander's cupola, which turns: it is the "turret" here.
"""
import mg
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m113", 2048
RING = V((0, .03, 1.86))
TRUNNION = V((0, .59, 2.27))
MUZZLE = V((0, 1.69, 2.345))
WHEEL_R, WHEEL_Z = .295, .335
WHEEL_Y = [1.38, .69, .01, -.67, -1.35]
SPROCKET, IDLER = (2.01, .60, .23), (-1.98, .46, .21)
TRACK_X, TRACK_W = 1.075, .36
IN, HALF, ROOF = .90, 1.27, 1.83
TEXTS = {"m113_number.png": "B 13"}
SIGNS = {"m113_star.png": us.star}
DECALS = [("m113_number.png", -1.98, 1.50, .46, .19, .9), ("m113_star.png", .35, 1.42, .34, .34, .85)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=63, pitch=.152, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), SPROCKET] + [IDLER], half=.040, sag=.022))
VIEW, VIEW_Z = .74, 1.35
HATCH = V((-.68, 1.00, ROOF + .055))
VIEWS = dict(eye=((-0.68, 0.94, 2.13), (-0.68, 2.00, 1.89), 80), eyed=((-0.68, 0.94, 2.13), (-0.68, 1.35, 1.54), 80), over=((-2.28, 2.60, 3.19), (-0.58, 0.90, 1.89), 50), turret=((-2.2, 2.2, 3.5), (0, .3, 2.0), 46), turret_r=((2.4, 2.8, 3.2), (.1, .5, 1.9), 46))
GA, GB = V((0, 2.38, .93)), V((0, 1.46, ROOF))
GD = (GB - GA).normalized()
GN = V((0, GD.z, -GD.y))
GDEG = -math.degrees(math.atan2(GD.z, -GD.y))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


def body():
    b = Part("Body")
    b.prism([(2.38, .93), (2.38, .72), (2.10, .43), (-2.10, .43), (-2.19, .95)], 'x', -IN, IN, PAINT, .010)
    b.prism([(2.38, .93), (1.46, ROOF), (-2.05, ROOF), (-2.19, .93)], 'x', -HALF, HALF, PAINT, .012)
    b.both(lambda s: side(b, s))
    front(b)
    roof(b)
    tail(b)
    return b


def side(b, s):
    # rubber track shroud under a rail, steel mudguard at each end
    b.span((HALF - .01, -1.92, .93), (HALF + .05, 2.02, .985), PAINT, .008)
    b.span((HALF + .012, -1.86, .56), (HALF + .034, 1.99, .935), RUBBER)
    for y in (-1.2, -.4, .4, 1.2):
        b.box((HALF + .038, y, .91), (.014, .16, .04), STEEL)
    b.prism([(2.40, .92), (2.02, .985), (1.96, .985), (1.96, .57), (2.02, .57), (2.40, .74)], 'x', HALF - .02, HALF + .055, PAINT, .008)
    b.prism([(-1.86, .985), (-2.06, .985), (-2.34, .74), (-2.38, .54), (-1.86, .54)], 'x', HALF - .02, HALF + .055, PAINT, .008)
    # above the track, fore and aft
    b.loft([[(IN, y, z), (HALF + .03, y, z), (HALF + .03, y, z + .03), (IN, y, z + .03)] for y, z in ((2.02, .90), (2.34, .90), (2.375, .74))], PAINT)
    b.loft([[(IN, y, z), (HALF + .03, y, z), (HALF + .03, y, z + .03), (IN, y, z + .03)] for y, z in ((-2.38, .70), (-2.32, .90), (-2.10, .94))], PAINT)
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .30, .52, IN - .04, IN + .03, .065)
    for y in (WHEEL_Y[0], WHEEL_Y[4]):
        b.cyl((IN + .03, y + .05, .45), (IN + .03, y - .15, .82), .032, STEEL, 8)
    b.cyl((IN - .02, SPROCKET[0], SPROCKET[1]), (1.0, SPROCKET[0], SPROCKET[1]), .165, PAINT, 14)
    b.box((.94, IDLER[0] + .16, IDLER[1] + .02), (.08, .36, .11), PAINT, .015)
    us.eye(b, (1.10, 1.30, ROOF - .005), 45)
    us.eye(b, (1.10, -1.92, ROOF - .005), -45)


def front(b):
    # trim vane hinged at the nose, lying on the glacis
    v = [(-.90, .03), (.90, .03), (.90, .86), (-.90, .86)]
    b.loft([[glacis(x, t, .035) for x, t in v], [glacis(x, t, .065) for x, t in v]], PAINT)
    for x in (-.62, .62):
        b.box(glacis(x, .02, .04), (.13, .10, .10), PAINT, .012, rot('X', GDEG))
        b.box(glacis(x, .85, .028), (.08, .10, .06), PAINT, 0, rot('X', GDEG))
    for t in (.05, .84):
        b.box(glacis(0, t, .072), (1.78, .035, .020), PAINT, 0, rot('X', GDEG))
    b.box(glacis(-.52, .52, .10), (.13, .22, .08), PAINT, .015, rot('X', GDEG))
    b.box(glacis(.18, .30, .075), (.09, .20, .03), PAINT, 0, rot('X', GDEG))
    b.cyl(glacis(-.65, .99, .07), glacis(.65, .99, .07), .030, PAINT, 8)
    for x in (-.66, .66):
        b.box(glacis(x, .99, .04), (.07, .10, .14), PAINT, .012, rot('X', GDEG))
    for s in (-1, 1):
        # lamp cluster behind a bent guard at both top corners
        y = 1.66
        for x, r in ((.96, .075), (1.15, .060)):
            head_lamp(b, (s * x, y + .02, 1.735), r, .12, False)
        b.span((s * .84, y - .20, 1.61), (s * 1.24, y + .02, 1.655), PAINT)
        for x in (.86, 1.055, 1.235):
            b.pipe([(s * x, y - .02, 1.63), (s * x, y + .07, 1.66), (s * x, y + .06, 1.82), (s * x, y - .26, 1.85)], .012, PAINT, 5)
        b.pipe([(s * .86, y + .06, 1.82), (s * 1.235, y + .06, 1.82)], .012, PAINT, 5)
        us.shackle(b, (s * .56, 2.36, .80))
        b.span((min(s * .74, s * .93), 1.98, .46), (max(s * .74, s * .93), 2.30, .86), PAINT, .02)         # final drive
        b.span((min(s * .93, s * 1.27), 2.37, .60), (max(s * .93, s * 1.27), 2.385, .755), RUBBER)
    for x, t in ((-1.08, .14), (-1.08, .30), (-1.20, .14), (-1.20, .30)):                          # smoke pots' plugs
        b.lathe([(.035, 0), (.03, .02), (0, .025)], glacis(x, t), GN, PAINT, 8)


def roof(b):
    z = ROOF
    # engine deck: louvred air outlet on the right, radiator mesh in the middle, exhaust beside it
    b.span((-.31, 1.44, z - .01), (1.24, .66, z + .022), PAINT, .006)
    b.span((.62, 1.40, z + .02), (1.20, .71, z + .027), DARK)
    for k in range(13):
        b.box((.91, 1.375 - k * .053, z + .034), (.60, .030, .010), PAINT, 0, rot('X', 24))
    b.span((-.27, 1.40, z + .02), (.40, .71, z + .027), DARK)
    for k in range(8):
        b.span((-.27, 1.36 - k * .086, z + .024), (.40, 1.345 - k * .086, z + .040), PAINT)
        b.span((-.25 + k * .088, 1.40, z + .024), (-.235 + k * .088, .71, z + .037), PAINT)
    b.lathe([(.085, 0), (.085, .05), (.06, .065), (0, .065)], (.51, 1.00, z + .015), (0, 0, 1), PAINT, 14)
    b.lathe([(.055, 0), (.055, .12), (.075, .14), (.075, .19), (.05, .20), (.045, .14), (0, .14)], (1.12, 1.30, z + .02), (0, 0, 1), STEEL, 12, cap=False)
    # driver's hatch, front left
    c = V((-.68, 1.00, z))
    b.lathe([(.40, 0), (.39, .04), (.35, .050), (.28, .054)], c, (0, 0, 1), PAINT, 28, cap=False)
    cut(b, HATCH, (0, 0, 1), .28, .09)
    for d in (-92, -46, 0, 46):
        periscope(b, c + rot('Z', -d) @ V((0, .385, -.005)), .20, .08, .11, d)
    # ring for the cupola
    b.lathe([(.47, 0), (.46, .025), (.41, .035)], (RING.x, RING.y, z), (0, 0, 1), PAINT, 28)
    # cargo hatch, hinged at the back
    b.span((-.64, -.56, z - .01), (.64, -1.40, z + .028), PAINT, .008)
    b.span((-.60, -.60, z + .02), (.60, -1.36, z + .045), PAINT, .010)
    b.cyl((-.34, -1.50, z + .05), (.34, -1.50, z + .05), .026, STEEL, 8)
    for x in (-.30, .30):
        b.box((x, -1.44, z + .035), (.07, .20, .07), PAINT, .010)
    handle(b, (.46, -.92, z + .045), (.46, -1.06, z + .045), (0, 0, .04))
    # ventilator dome, a rammer and two poles strapped down, footman loops
    b.lathe([(.17, 0), (.165, .05), (.12, .09), (0, .10)], (0, -1.84, z), (0, 0, 1), PAINT, 18)
    for y in (-1.60, -1.66):
        b.cyl((-.52, y, z + .03), (.52, y, z + .03), .018, WOOD, 6)
    for x in (-.32, .32):
        b.box((x, -1.63, z + .03), (.04, .16, .07), PAINT)
    for s in (-1, 1):
        for y in ((-.12, -.42, -1.6) if s > 0 else (.10, -.42, -.75, -1.05)):
            handle(b, (s * .86, y - .05, z - .003), (s * .86, y + .05, z - .003), (0, 0, .03), .009)
    # rolled camouflage net along the roof's right edge, lashed down
    b.cyl((1.06, .30, z + .10), (1.06, -.98, z + .10), .11, CANVAS, 18)
    for y in (.1, -.34, -.78):
        b.lathe([(.114, -.014), (.114, .014)], (1.06, y, z + .10), (0, 1, 0), DARK, 18, cap=False)
    for x, y in ((-1.14, .55), (-1.14, -.98), (1.14, -1.35)):
        us.antenna(b, (x, y, z - .005), 1.9)
        for d in (-1, 1):                                          # the bent guard round each base
            b.pipe([(x, y + d * .24, z), (x, y + d * .05, z + .16), (x, y, z + .17)], .010, PAINT, 4)


def tail(b):
    # ramp in its frame, with the door on the vehicle's left
    n = V((0, -.988, .154))
    u = V((0, .154, .988))

    def at(x, t, h=0.0):
        return V((x, -2.19, .93)) + u * t + n * h
    q = [(-.86, -.44), (.86, -.44), (.86, .93), (-.86, .93)]
    b.loft([[at(x, t, -.05) for x, t in q], [at(x, t, .07) for x, t in q], [at(x * .985, t if t < 0 else t - .012, .085) for x, t in q]], PAINT)
    o = [(-.64, -.24), (-.24, -.24), (-.06, -.06), (-.06, .78), (-.14, .86), (-.60, .86), (-.68, .78), (-.68, -.18)]
    b.loft([[at(x, t, .08) for x, t in o], [at(x, t, .115) for x, t in o]], PAINT)
    for t in (.02, .56):
        b.box(at(.02, t, .115), (.20, .035, .05), PAINT, 0)
        b.cyl(at(.09, t - .06, .12), at(.09, t + .06, .12), .022, STEEL, 8)
    b.pipe([at(-.60, .60, .13), at(-.60, .30, .14), at(-.64, .27, .14)], .015, STEEL, 5)
    for x in (-.66, 0, .66):
        b.box(at(x, -.42, .08), (.10, .09, .10), PAINT, .012)
    for x in (-.78, .78):                                          # ramp latches
        b.box(at(x, .84, .09), (.09, .04, .16), PAINT, .010)
    # drinking-water can lashed right of the door, tow cable coiled on the ramp
    pts = [at(.46 + math.sin(math.tau * k / 14) * .19, .20 + math.cos(math.tau * k / 14) * .19, .10) for k in range(15)]
    b.pipe(pts, .024, STEEL, 6)
    b.box(at(.46, .42, .10), (.12, .04, .07), PAINT, .010)
    for s in (-1, 1):
        x0, x1 = sorted((s * .92, s * 1.26))
        b.box((s * 1.10, -2.09, 1.66), (.17, .10, .15), PAINT, .015)
        b.lathe([(.055, 0), (.050, .012), (0, .02)], (s * 1.10, -2.14, 1.66), (0, -1, 0), LAMP, 12, cap=False)
        b.span((x0, -2.385, .50), (x1, -2.37, .74), RUBBER)
        if s > 0:
            jerry(b, (1.09, -2.24, 1.20), 90)
            b.box((1.09, -2.24, .965), (.38, .20, .03), PAINT)
            b.pipe([(.93, -2.12, 1.12), (.93, -2.34, 1.12), (1.25, -2.34, 1.12), (1.25, -2.12, 1.12)], .010, STEEL, 4)
        else:
            b.cyl((-1.10, -2.15, 1.05), (-1.10, -2.10, 1.50), .035, PAINT, 8)
    m = b.mx.copy()
    b.mx = Matrix.Translation(V((0, -2.18, .58))) @ Matrix.Rotation(math.pi, 4, 'Z')
    b.box((0, .06, 0), (.10, .14, .10), PAINT, .012)
    b.pipe([(0, .10, 0), (0, .20, -.01), (0, .22, .05), (0, .16, .08)], .020, STEEL, 6)
    b.mx = m


def turret():
    """The commander's cupola with five vision blocks, its lid folded back, the gun's pedestal."""
    t = Part("Turret", RING)
    z = 1.86
    t.lathe([(.40, 0), (.44, .005), (.43, .05), (.40, .10), (.30, .115), (.285, .06), (.28, -.02), (0, -.02)], (0, RING.y, z), (0, 0, 1), PAINT, 28, cap=False)
    t.lathe([(.278, -.018), (0, -.017)], (0, RING.y, z), (0, 0, 1), DARK, 20, cap=False)
    for d in (-130, -72, 72, 130, 0):
        q = V((0, RING.y, z + .015)) + rot('Z', d) @ V((0, .385, 0))
        periscope(t, q, .22, .08, .115, -d)
    # the open lid stands at the back, its inside padded
    n = V((0, .94, -.34)).normalized()
    c = V((0, RING.y - .50, z + .30))
    t.lathe([(0, -.045), (.24, -.045), (.29, -.02), (.29, .015), (.24, .02), (.22, .035), (0, .035)], c, n, PAINT, 24, cap=False)
    for x in (-.13, .13):
        t.pipe([(x, RING.y - .37, z + .07), (x, RING.y - .44, z + .07), (x, RING.y - .46, z + .14)], .025, PAINT, 6)
    t.cyl((-.18, RING.y - .43, z + .075), (.18, RING.y - .43, z + .075), .022, STEEL, 8)
    # tripod arms up to the pintle
    p = V((0, TRUNNION.y - .02, 0))
    for x in (-.30, .30):
        t.pipe([(x, RING.y + .26, z + .08), (x * .60, p.y - .16, z + .16), (x * .12, p.y, z + .22)], .024, PAINT, 6)
    t.cyl((0, p.y, z + .16), (0, p.y, z + .33), .035, PAINT, 10)
    t.lathe([(.055, 0), (.055, .03), (0, .03)], (0, p.y, z + .30), (0, 0, 1), STEEL, 10)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    c = TRUNNION
    for x in (-.075, .062):                                        # cradle
        g.span((x, c.y - .12, c.z - .06), (x + .013, c.y + .14, c.z + .04), PAINT)
    g.span((-.075, c.y - .12, c.z - .07), (.075, c.y + .14, c.z - .055), PAINT)
    g.cyl((0, c.y - .02, c.z - .10), (0, c.y - .02, c.z - .06), .03, STEEL, 8)
    mg.m2hb(g, c)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, (0, 0, 1), .28, (180, 172, .02), "levers", .040, .03, grip=.06, rise=.055)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.95, -.004), (.90, -.018), (.56, -.040), (.50, -.030), (.40, -.028), (.36, .015), (.22, .030), (0, .035)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, .115, .07, face, .055, 22, 8), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .09, .07, [(.9, -.01), (.5, -.035), (.34, -.02), (.3, .02), (0, .03)], .025, 18, 8), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .12, 10, .60, .03), None), (shoe(.152, TRACK_W, True, False, .085), None), (turret(), None), (gun(), "Turret")] + openings()

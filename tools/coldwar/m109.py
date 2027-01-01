"""M109A2 155 mm self-propelled howitzer, the US divisions' gun in Germany in 1988. From photographs of preserved
guns and models (only looked at), set to the published sizes: 9.12 m with the gun ahead, 3.15 m wide, 3.28 m over the
machine gun, 0.46 m under the hull; seven 610 mm wheels, no return rollers, 381 mm track; M185 gun, 39 calibres.
"""
import craft
import mg
import us
from craft import Part, cube, span, tube, extrude, bridge, rounded
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m109", 2048
RING = V((0, -1.00, 1.74))
TRUNNION = V((0, .10, 2.27))
MUZZLE = V((0, 5.87, 2.27))
WHEEL_R, WHEEL_Z = .305, .350
WHEEL_Y = [1.74, 1.08, .42, -.24, -.90, -1.56, -2.22]
SPROCKET, IDLER = (2.46, .68, .235), (-2.78, .56, .220)
TRACK_X, TRACK_W = 1.335, .37
IN, HALF, DECK = 1.08, 1.555, 1.70
TEXTS = {"m109_number.png": "A 25"}
SIGNS = {"m109_star.png": us.star}
DECALS = [("m109_number.png", 1.55, 1.36, .50, .20, .9), ("m109_star.png", -1.30, 1.34, .36, .36, .85)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=79, pitch=.152, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), SPROCKET] + [IDLER], half=.040, sag=.020))
VIEW, VIEW_Z = 1.05, 1.4
# the nose plate falls gently from the crest to the bow
GA, GB = V((0, 3.06, 1.22)), V((0, 1.52, DECK))
GD = (GB - GA).normalized()

GN = V((0, GD.z, -GD.y))
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


HATCH = glacis(-.86, .98)
VIEWS = dict(eye=((-.86, 2.05, 1.86), (-.86, 3.1, 1.60), 80), eyed=((-.86, 2.05, 1.86), (-.86, 2.45, 1.25), 80), over=((-2.5, 3.7, 3.0), (-.6, 1.9, 1.5), 50),
             turret=((-3.0, 2.4, 4.0), (0, -1.0, 2.3), 46), turret_r=((3.2, 1.8, 3.7), (.2, -1.0, 2.3), 46), turret_b=((2.3, -5.6, 3.7), (.1, -2.2, 2.2), 46),
             stern=((-2.7, -6.2, 2.5), (0, -3.0, 1.2), 42), nose=((2.5, 6.0, 2.7), (0, 2.6, 1.2), 42), brake=((1.6, 7.0, 2.7), (0, 5.5, 2.27), 34), gear=((4.4, 1.2, .9), (1.4, .6, .7), 50))


def body():
    b = Part("Body")
    # the tub between the tracks, and the full-width upper hull whose flanks hang over them
    tub = extrude([(2.98, 1.10), (2.86, .72), (2.52, .47), (-2.82, .47), (-3.045, .78), (-3.045, 1.10)], 'x', -IN, IN)
    tub.bevel(.012, 1).to(b, PAINT)
    up = extrude([(3.06, 1.22), (3.02, 1.03), (2.20, 1.00), (-3.05, .96), (-3.05, DECK), (1.52, DECK)], 'x', -HALF, HALF)
    up.cut(span((1.16, 3.3, .9), (1.8, 2.30, 1.12)), span((-1.8, 3.3, .9), (-1.16, 2.30, 1.12)))
    up.bevel(.012).to(b, PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    nose(b)
    deck(b)
    tail(b)
    b.lathe([(1.27, -.02), (1.27, .030), (1.18, .036)], (RING.x, RING.y, DECK), (0, 0, 1), PAINT, 44, cap=False)
    cut(b, HATCH, GN, .285, .08, .05)
    return b


def side(b, s):
    x = HALF
    # weld seams, the plugs of the flotation gear in pairs, tie-down rings along the top
    for y in (.95, -.75):
        b.box((x + .002, y, 1.34), (.006, .016, .70), PAINT, 0)
    for y in (2.35, 1.95, .62, .15, -.35, -1.75, -2.25, -2.72):
        b.bolts([(x, y, z) for z in (1.10, 1.17)], (1, 0, 0), .020, .012, PAINT)
    for y in (1.20, -.20, -1.55, -2.85):
        handle(b, (x - .002, y - .06, 1.60), (x - .002, y + .06, 1.60), (.045, 0, 0), .010)
    b.pipe([(x, 2.15, 1.005), (x, -3.0, .968)], .012, PAINT, 5)
    # fender strip with its rubber lip over the track's front, mud flap behind
    bridge([[(1.12, y, z), (x + .005, y, z), (x + .005, y, z + .018), (1.12, y, z + .018)] for y, z in ((2.28, 1.09), (2.72, 1.07), (2.86, .98))]).to(b, PAINT)
    bridge([[(1.12, y, z), (x, y, z), (x, y + .012, z), (1.12, y + .012, z)] for y, z in ((2.858, .99), (2.868, .89))]).to(b, RUBBER)
    bridge([[(1.10, y, z), (x, y, z), (x, y - .022, z + .010), (1.10, y - .022, z + .010)] for y, z in ((-3.03, 1.00), (-3.20, .88), (-3.26, .66))]).to(b, PAINT)
    # cleats of the towing pulley and a cable on the right, tools on the left
    if s > 0:
        b.pipe([V((x + .022, 1.15 - .3 * k, 1.485 + .012 * math.sin(k * 1.7))) for k in range(13)], .016, STEEL, 6)
        for y in (.9, -.3, -1.5, -2.4):
            b.box((x + .018, y, 1.485), (.045, .035, .070), PAINT, .006)
    else:
        us.tools(b, (x, .55, 1.44), (x, -1.0, 1.44), (1, 0, 0))


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .30, .55, IN - .04, IN + .06, .07)
        if k in (0, 6):
            b.cyl((IN + .03, y + .04, .48), (IN + .03, y - .16 if k == 0 else y + .20, .92), .036, STEEL, 8)
    for y in (WHEEL_Y[0] + .10, WHEEL_Y[1] + .16, WHEEL_Y[5] + .16, WHEEL_Y[6] + .46):       # bump stops
        b.box((IN + .03, y, .86), (.09, .12, .10), PAINT, .012)
    tube((IN - .03, SPROCKET[0], SPROCKET[1]), (1.24, SPROCKET[0], SPROCKET[1]), .185, 18).bevel(.012, 1).to(b, PAINT)
    b.box((IN + .03, IDLER[0] + .18, IDLER[1]), (.08, .42, .12), PAINT, .015)


def nose(b):
    def corner(s):
        # big lamp pot on the corner: a short fat drum with a flat hood, lamp and black-out lamp inside it
        c = V((1.36, 2.98, 1.235))
        p = tube(c + V((0, -.34, .015)), c + V((0, .08, 0)), .150, 22, .150)
        p.cut(tube(c + V((0, .03, 0)), c + V((0, .2, 0)), .128, 22), mat=DARK)
        p.bevel(.010, 1).to(b, PAINT)
        b.lathe([(.098, .0), (.098, .025), (.082, .028)], c + V((-.018, .018, .012)), (0, 1, 0), PAINT, 16, cap=False)
        b.lathe([(.084, .020), (0, .036)], c + V((-.018, .018, .012)), (0, 1, 0), GLASS, 16, cap=False)
        b.box(c + V((.088, .036, -.028)), (.045, .016, .045), LAMP, .004)
        extrude([(c.y - .36, c.z + .150), (c.y + .135, c.z + .150), (c.y + .135, c.z + .166), (c.y - .36, c.z + .166)], 'x', c.x - .155, c.x + .155).bevel(.005, 1).to(b, PAINT)
        # towing eye, lifting eye on the nose, final drive housing under it
        us.shackle(b, (.86, 2.985, .98))
        us.eye(b, glacis(1.28, .36, -.004), 90)
        tube((.98, SPROCKET[0], SPROCKET[1]), (1.16, SPROCKET[0], SPROCKET[1]), .30, 22).bevel(.02, 2).to(b, PAINT)
    b.both(corner)
    # bow plate with its plugs, the number plate
    n = V((0, .955, -.297)).normalized()
    R = rot('X', -math.degrees(math.atan2(.297, .955)))
    for x in (-.60, -.30, .30, .60):
        b.lathe([(.040, 0), (.036, .020), (0, .024)], V((x, 2.952, .98)), n, PAINT, 10, cap=False)
    b.box((0, 2.925, .86), (.52, .012, .13), DARK, .004, R)
    # the travel lock folded down on the glacis: two legs, a cross bar, the open jaw and its clamp
    for s in (-1, 1):
        b.pipe([glacis(s * .30, .10, .05), glacis(s * .26, .22, .10), glacis(s * .13, 1.02, .10)], .032, PAINT, 8)
        b.box(glacis(s * .30, .09, .04), (.10, .13, .12), PAINT, .015, GR)
    b.cyl(glacis(-.36, .09, .055), glacis(.36, .09, .055), .022, STEEL, 8)
    b.cyl(glacis(-.22, .55, .10), glacis(.22, .55, .10), .020, PAINT, 8)
    jaw = [glacis(math.sin(a) * .155, 1.19 - math.cos(a) * .155, .10) for a in [math.radians(-130 + k * 26) for k in range(11)]]
    b.pipe(jaw, .030, PAINT, 6)
    b.pipe([jaw[0], jaw[0] + GD * .10 + GN * .02, jaw[0] + GD * .12 + V((.07, 0, .03))], .014, STEEL, 5)
    for s in (-1, 1):                                                       # its return springs by the bow
        b.lathe([(.020, 0), (.030, .01), (.030, .28), (.020, .29)], glacis(s * .44, .10, .027), (s, 0, 0), STEEL, 8)
    # engine and transmission covers on the right: bolted plates, the two louvred grilles, the exhaust
    craft.lid(b, glacis(.50, .74), GN, GD, .98, .92, .04, .020)
    craft.lid(b, glacis(-.10, .74), GN, GD, .16, .92, .02, .012)
    b.bolts([glacis(x, t, .020) for x in (.06, .36, .66, .94) for t in (.33, 1.15)], GN, .014, .010, STEEL)
    for x in (.24, .74):
        handle(b, glacis(x, .68, .018), glacis(x, .80, .018), GN * .045, .010)
    craft.lid(b, glacis(1.24, .88), GN, GD, .42, .82, .03, .016)
    for k in range(9):
        b.box(glacis(1.24, .55 + k * .082, .022), (.34, .050, .016), DARK if k % 2 else PAINT, 0, GR)
    # the driver, left: splinter collar and three periscopes ahead of his hatch
    for x, t, d in ((-.86, .58, 0), (-1.18, .74, -42), (-.54, .74, 42)):
        b.mx = Matrix.Translation(glacis(x, t)) @ GR.to_4x4()
        periscope(b, (0, 0, -.006), .21, .10, .095, d)
        b.mx = Matrix.Identity(4)
    b.pipe(round_path([glacis(-1.42, .40, .02), glacis(-1.05, .30, .02), glacis(-.45, .30, .02), glacis(-.36, .42, .02)], .1, 3), .014, PAINT, 5)


def deck(b):
    z = DECK
    # engine grilles right of the driver, between the crest and the turret
    craft.lid(b, (.66, .88, z), (0, 0, 1), (0, 1, 0), 1.56, 1.12, .03, .022)
    for y0 in (1.36, .86):
        b.span((.02, y0, z + .018), (1.34, y0 - .42, z + .025), DARK)
        for k in range(8):
            b.box((.68, y0 - .035 - k * .050, z + .034), (1.32, .032, .010), PAINT, 0, rot('X', 24))
        for x in (.02, .46, .90, 1.34):
            b.span((x - .012, y0, z + .018), (x + .012, y0 - .42, z + .046), PAINT)
    craft.lid(b, (-.72, .76, z), (0, 0, 1), (0, 1, 0), .94, .86, .05, .018)
    b.bolts([(x, y, z + .018) for x in (-1.12, -.72, -.32) for y in (.39, 1.13)], (0, 0, 1), .014, .010, STEEL)
    for x in (-.95, -.50):
        handle(b, (x - .06, .76, z + .016), (x + .06, .76, z + .016), (0, 0, .045), .010)
    for y in (1.15, .35):
        b.lathe([(.065, 0), (.065, .018), (.045, .026), (0, .028)], (-1.38, y, z), (0, 0, 1), PAINT, 14, cap=False)
    # the exhaust's outlet at the right edge, a fire extinguisher pull in its box on the left
    tube((1.455, 1.30, z - .01), (1.455, .62, z - .01), .060, 12).to(b, STEEL)
    b.box((-1.46, 0.10, z + .03), (.10, .18, .07), PAINT, .010)
    for s in (-1, 1):
        us.eye(b, (s * 1.44, -2.88, z - .005), 90)


def tail(b):
    y = -3.05
    # the crew's rear door: a thick plate with round corners, hinges right, handle left
    lid_ = extrude(rounded(.94, .96, .08, 4), 'y', y + .01, y - .060).turn(Matrix.Translation((0, 0, 1.24)))
    lid_.bevel(.012, 1).to(b, PAINT)
    for z in (.95, 1.52):
        b.cyl((.49, y - .045, z - .07), (.49, y - .045, z + .07), .028, PAINT, 8)
        b.box((.40, y - .066, z), (.20, .016, .06), PAINT, .005)
    b.pipe([(-.32, y - .06, 1.18), (-.32, y - .10, 1.18), (-.20, y - .10, 1.14)], .014, STEEL, 6)
    b.lathe([(.055, 0), (.050, .02), (0, .024)], (0, y - .058, 1.50), (0, -1, 0), PAINT, 12, cap=False)

    def half(s):
        # a recoil spade folded up against the hull: dished plate with ribs, two arms to its pins, its chain
        o = [(.62, 1.02), (.62, 1.58), (.70, 1.66), (1.24, 1.66), (1.32, 1.58), (1.32, 1.02)]
        bridge([[V((x, y - .19 - (1.66 - z) * .16, z)) for x, z in o], [V((x, y - .215 - (1.66 - z) * .16, z)) for x, z in o]]).bevel(.006, 1).to(b, PAINT)
        for x in (.74, .97, 1.20):
            extrude([(y - .19, 1.62), (y - .06, 1.20), (y - .06, .80), (y - .12, .76), (y - .30, 1.04)], 'x', x - .014, x + .014).to(b, PAINT)
        b.cyl((.68, y - .075, .80), (1.26, y - .075, .80), .035, STEEL, 10)
        for x in (.68, 1.26):
            b.box((x, y - .03, .80), (.05, .10, .16), PAINT, .010)
        b.pipe([(.97, y - .01, 1.58), (.97, y - .10, 1.50), (.97, y - .20, 1.52)], .010, STEEL, 5)
        # tail lamp in its hoop, towing hook
        c = V((1.44, y - .01, 1.40))
        b.lathe([(.055, 0), (.055, .05), (.045, .055), (0, .056)], c, (0, -1, 0), PAINT, 14, cap=False)
        b.lathe([(.042, .056), (0, .062)], c, (0, -1, 0), LAMP, 12, cap=False)
        b.pipe([c + V((-.07, .01, -.08)), c + V((-.07, -.09, -.08)), c + V((-.07, -.09, .08)), c + V((-.07, .01, .08))], .009, PAINT, 5)
        q = V((.50, y + .03, .66))
        b.box(q, (.10, .10, .14), PAINT, .012)
        b.pipe(round_path([q + V((-.05, -.03, .02)), q + V((-.05, -.17, -.02)), q + V((.05, -.17, -.02)), q + V((.05, -.03, .02))], .04, 3), .019, STEEL, 6)
    b.both(half)
    tube((0, y + .02, .62), (0, y - .10, .62), .045, 12).to(b, STEEL)
    b.pipe(round_path([V((-.05, y - .08, .60)), V((-.05, y - .20, .60)), V((.05, y - .20, .60)), V((.05, y - .08, .60))], .04, 3), .020, STEEL, 6)


# --- turret ----------------------------------------------------------------------------------------------------
Z0, Z1 = 1.76, 2.62


def plan(f):
    """Half of the turret's outline at height share f (0 foot, 1 roof): round cheeks, flat leaning flanks, flat back."""
    def mix(a, c):
        return a + (c - a) * f
    front, half, back, r = mix(.52, .18), mix(1.42, 1.14), mix(-2.84, -2.74), mix(1.02, .74)
    pts = [(mix(.40, .36), front)]
    for k in range(9):                                                         # cheek
        a = math.radians(90 - k * 90 / 8)
        pts.append((half - r + math.cos(a) * r, front - r * 1.02 + math.sin(a) * r * 1.02))
    return pts + [(half, back)]


def flank(y, f, h=0.0):
    """A point on the right flank at height share f, h out of it."""
    half = 1.42 - .28 * f
    return V((half, y, Z0 + (Z1 - Z0) * f)) + FN * h


FN = V((Z1 - Z0, 0, .28)).normalized()
FU = V((-.28, 0, Z1 - Z0)).normalized()


def turret():
    t = Part("Turret", RING)
    rings = []
    for f in (0, .97, 1.0):
        p = plan(f)
        k = .985 if f == 1.0 else 1
        z = Z0 + (Z1 - Z0) * f + (.012 if f == 1.0 else 0)
        rings.append([V((x * k, y, z)) for x, y in p] + [V((-x * k, y, z)) for x, y in reversed(p)])
    shell = bridge(rings)
    # the embrasure the gun rises through: cut out of the front and a strip of the roof
    z = TRUNNION.z                                                  # a trough that hugs the drum below, room for its collar, open above
    shell.cut(tube((-.365, .02, z), (.365, .02, z), .400, 32), mat=DARK)
    shell.cut(tube((0, .1, z), (0, 1.2, z), .345, 28), mat=DARK)
    shell.cut(span((-.365, 1, z), (.365, -.13, Z1 + .2)), mat=DARK)
    shell.bevel(.014, 1, 40).to(t, PAINT)
    t.lathe([(1.10, -.05), (1.20, -.05), (1.20, 0)], (RING.x, RING.y, Z0 + .002), (0, 0, 1), DARK, 40, cap=False)
    roof(t)
    t.both(lambda s: flank_gear(t, s))
    bustle(t)
    return t


def roof(t):
    z = Z1 + .012
    # commander's cupola, right: bearing, drum with vision blocks, hatch and the .50 on its pintle
    c = V((.66, -1.05, z))
    t.lathe([(.47, -.03), (.47, .05), (.42, .075), (.40, .14), (.36, .165), (.30, .170), (.290, .150), (0, .175)], c, (0, 0, 1), PAINT, 30, cap=False)
    for d in range(-120, 181, 60):
        periscope(t, c + rot('Z', -d) @ V((0, .40, .055)), .20, .085, .080, d)
    t.cyl(c + V((-.12, -.33, .18)), c + V((.12, -.33, .18)), .024, PAINT, 8)
    handle(t, c + V((-.07, .05, .165)), c + V((.07, .05, .165)), (0, 0, .045), .010)
    p = c + V((0, .42, .10))
    t.box(p, (.16, .12, .10), PAINT, .015)
    t.pipe([p + V((0, 0, .02)), p + V((0, .02, .16)), p + V((0, -.02, .26))], .030, PAINT, 8)
    t.box(p + V((0, -.02, .27)), (.10, .22, .05), PAINT, .010)
    mg.m2hb(t, p + V((0, -.02, .30)))
    # gunner's side, left: the panoramic sight under its armoured hood, his own hatch, the direct sight
    h = cube((-.72, -.34, z + .13), (.40, .46, .28)).taper(lambda q: q.z > z + .2, (.86, .80, 1), (-.72, -.40, z))
    h.cut(cube((-.72, -.09, z + .155), (.27, .10, .17)), mat=DARK)
    h.bevel(.016).to(t, PAINT)
    t.box((-.72, -.143, z + .150), (.24, .008, .135), GLASS, 0)
    for x in (-.94, -.50):
        t.box((x, -.36, z + .035), (.05, .22, .05), PAINT, .010)
    craft.lid(t, (-.66, -1.20, z), (0, 0, 1), (0, 1, 0), .66, .76, .08, .040)
    t.cyl((-.96, -1.56, z + .04), (-.36, -1.56, z + .04), .024, PAINT, 8)
    handle(t, (-.74, -.94, z + .038), (-.58, -.94, z + .038), (0, 0, .045), .010)
    periscope(t, (-.98, -.74, z - .005), .18, .09, .09, -50)
    # two long folding covers over the breech, ventilator, aerial feet, lifting eyes
    for x in (-.19, .19):
        craft.lid(t, (x, -.95, z), (0, 0, 1), (0, 1, 0), .35, .98, .02, .018)
        for y in (-.60, -1.28):
            t.box((x, y, z + .022), (.30, .05, .018), PAINT, .004)
    t.lathe([(.20, 0), (.195, .05), (.15, .09), (.06, .11), (0, .112)], (0, -2.12, z), (0, 0, 1), PAINT, 22, cap=False)
    craft.lid(t, (.52, -2.20, z), (0, 0, 1), (0, 1, 0), .50, .56, .05, .020)
    craft.lid(t, (-.52, -2.20, z), (0, 0, 1), (0, 1, 0), .50, .56, .05, .020)
    for s in (-1, 1):
        us.antenna(t, (s * .98, -2.55, z - .01), 2.3)
        us.eye(t, (s * .92, -.42 if s > 0 else -.02 - .42, z - .008) if s > 0 else (-1.02, -1.72, z - .008), 90)
        us.eye(t, (s * .30, -2.58, z - .008), 0)
    craft.cloth(t, (.98, -1.88, z + .085), (.24, .62, .20), .05, .12, 5, CANVAS, .40)
    for y in (-1.72, -2.04):
        t.pipe([(.86, y, z), (.87, y, z + .17), (.98, y, z + .20), (1.09, y, z + .15), (1.10, y, z - .03)], .010, DARK, 5)


def flank_gear(t, s):
    R = Matrix((V((0, 1, 0)), FU, FN)).transposed()
    # the big side door with its hinge line at the front, handles; a jerrycan rack or the pioneer box behind
    craft.lid(t, flank(-1.30, .50), FN, FU, .84, .74, .06, .030)
    for f in (.22, .78):
        a = flank(-.86, f, .035)
        t.cyl(a - FU * .09, a + FU * .09, .028, PAINT, 8)
        t.box(flank(-.95, f, .036), (.20, .07, .016), PAINT, .004, R)
    handle(t, flank(-1.62, .42, .025), flank(-1.62, .62, .025), FN * .05, .012)
    t.lathe([(.05, 0), (.045, .018), (0, .022)], flank(-1.30, .70, .030), FN, PAINT, 12, cap=False)
    t.pipe([flank(-.42, .30, .01), flank(-.42, .30, .06), flank(-.42, .72, .06), flank(-.42, .72, .01)], .012, PAINT, 6)
    if s > 0:
        b_ = cube((0, 0, .07), (.44, .40, .15)).bevel(.016, 1)
        m = Matrix.Translation(flank(-2.18, .52)) @ R.to_4x4()
        b_.turn(m).to(t, PAINT)
        for k in (-.13, .13):
            t.box(flank(-2.18 + k, .52, .147), (.03, .42, .012), DARK, 0, R)
    else:
        for y in (-2.02, -2.30):                                                 # two water cans strapped side by side
            o = cube((0, 0, .09), (.17, .42, .165)).bevel(.025, 2)
            o.turn(Matrix.Translation(flank(y, .52)) @ R.to_4x4()).to(t, PAINT)
            for k in (-.10, .10):
                t.box(flank(y, .52, .176) + FU * k, (.10, .012, .006), DARK, 0, R)
        t.pipe([flank(-1.90, .30, .10), flank(-1.90, .30, .19), flank(-2.42, .30, .19), flank(-2.42, .30, .01)], .012, PAINT, 5)
        t.pipe([flank(-1.90, .66, .01), flank(-1.90, .66, .19), flank(-2.42, .66, .19), flank(-2.42, .66, .01)], .012, PAINT, 5)
    # slings' eye by the cheek, grab rail under the roof line
    handle(t, flank(-.50, .90, -.005), flank(-.64, .90, -.005), FN * .05, .014)
    t.pipe([flank(-1.05, .955, 0), flank(-1.05, .965, .04), flank(-2.60, .965, .04), flank(-2.60, .955, 0)], .011, PAINT, 5)


def bustle(t):
    # the A2's ammunition bustle: a flat box on the back, its two lids, and an open rack either side of it
    box = extrude([(-2.70, 1.84), (-3.30, 1.92), (-3.34, 2.02), (-3.34, 2.52), (-2.70, 2.58)], 'x', -.64, .64)
    box.bevel(.018).to(t, PAINT)
    for x in (-.32, .32):
        l = extrude(rounded(.56, .50, .04), 'y', -3.335, -3.365).turn(Matrix.Translation((x, 0, 2.26)))
        l.bevel(.008, 1).to(t, PAINT)
        for z in (2.10, 2.42):
            t.box((x, -3.370, z), (.48, .016, .035), PAINT, .004)
        handle(t, (x - .05, -3.362, 2.26), (x + .05, -3.362, 2.26), (0, -.045, 0), .010)
    for x in (-.60, 0, .60):
        t.cyl((x, -3.37, 2.14), (x, -3.37, 2.38), .018, STEEL, 8)

    def rack(s):
        zs = (1.90, 2.06, 2.22, 2.38, 2.54)
        for k, z in enumerate(zs):
            x = 1.30 - (z - 1.90) * .24
            t.pipe(round_path([V((x - .03, -2.80, z)), V((x, -3.26, z)), V((.66, -3.26, z))], .07, 3), .013, PAINT, 5)
        for x, y in ((1.26, -3.02), (.98, -3.26), (1.14, -3.26)):
            t.cyl((x + (.03 if y > -3.1 else 0), y, 1.89), (x - (.12 if y > -3.1 else 0), y, 2.55), .011, PAINT, 5)
        for x in (.76, .94, 1.12):
            t.cyl((x, -2.78, 1.895), (x, -3.26, 1.895), .011, PAINT, 5)
        if s > 0:
            craft.cloth(t, (.96, -3.02, 2.07), (.52, .38, .34), .07, .16, 2, CANVAS, .35)
        else:
            for k in range(2):
                cube((.95, -2.98, 1.99 + k * .19), (.48, .30, .17)).bevel(.012, 1).to(t, PAINT)
                t.box((.95, -3.136, 2.02 + k * .19), (.06, .014, .05), STEEL, 0)
    t.both(rack)


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # the shield: a drum across the embrasure, its front plate with the collar the cradle slides in
    d = tube((-.355, .02, z), (.355, .02, z), .385, 36)
    d.cut(span((-1, -2, 0), (1, -.26, 4)))
    d.bevel(.012, 1).to(g, PAINT)
    g.lathe([(.33, .30), (.33, .46), (.305, .50), (.235, .52), (.225, .60), (.205, .62), (.150, .625)], (0, 0, z), (0, 1, 0), PAINT, 28, cap=False)
    g.bolts([(math.cos(a) * .285, .500, z + math.sin(a) * .285) for a in [k * math.tau / 14 for k in range(14)]], (0, 1, 0), .016, .014, STEEL)
    # recoil brake and recuperator round the tube, the clamp ring that holds their rods
    for x, dz, r, y1 in ((-.20, .17, .070, 1.02), (.20, .17, .070, 1.02), (-.215, -.14, .062, .92), (.215, -.14, .062, .92)):
        tube((x, .34, z + dz), (x, y1, z + dz), r, 16).bevel(.010, 1).to(g, PAINT)
        g.lathe([(.034, y1 - .01), (.034, y1 + .06), (.022, y1 + .07), (0, y1 + .07)], (x, 0, z + dz), (0, 1, 0), STEEL, 10, cap=False)
    ring_ = tube((0, .80, z), (0, .87, z), .30, 28)
    ring_.cut(span((-1, 0, z + .235), (1, 2, z + 1)), span((-1, 0, z - 1), (1, 2, z - .205)))
    ring_.bevel(.010, 1).to(g, PAINT)
    # M185: tapering tube, the long fat fume extractor, the thread before the brake
    prof = [(.165, .58), (.160, 1.20), (.150, 1.24), (.138, 2.20), (.130, 3.32), (.142, 3.33), (.150, 3.40), (.185, 3.47), (.190, 3.52), (.190, 4.10), (.182, 4.18), (.142, 4.27), (.128, 4.30),
            (.122, 5.05), (.135, 5.06), (.135, 5.14), (.118, 5.15), (.116, 5.20)]
    g.lathe(prof, (0, 0, z), (0, 1, 0), PAINT, 22, cap=False)
    for y in (3.56, 4.06):
        g.lathe([(.190, y - .014), (.197, y - .008), (.197, y + .008), (.190, y + .014)], (0, 0, z), (0, 1, 0), PAINT, 22, cap=False)
    # the muzzle brake: a boxy drum, flat on top and below, with two great windows through its flanks
    k = bridge([[V((math.copysign(abs(math.cos(a)) ** .62, math.cos(a)) * r * 1.04, y, z + math.copysign(abs(math.sin(a)) ** .80, math.sin(a)) * r * .92)) for a in [(i + .5) * math.tau / 28 for i in range(28)]]
                for y, r in ((5.17, .135), (5.25, .190), (5.32, .222), (5.78, .222), (5.87, .175))])
    k.cut(tube((0, 5.0, z), (0, 6.2, z), .0885, 20), mat=DARK)
    k.cut(cube((0, 5.47, z), (1, .27, .225)).bevel(.05, 3), mat=DARK)
    k.cut(tube((0, 5.74, z), (0, 5.90, z), .105, 20), mat=DARK)
    k.bevel(.008, 1, 40).to(g, GUN)
    g.lathe([(.120, 5.215), (0, 5.205)], (0, 0, z), (0, 1, 0), DARK, 16, cap=False)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, GN, .285, (-90, 172, .03), "wheel", .040, .03, grip=.06, rise=.0, reach=None)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.93, -.004), (.89, -.030), (.60, -.060), (.46, -.056), (.38, -.020), (.27, .010), (.25, .050), (.15, .062), (0, .066)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[3], WHEEL_Z, WHEEL_R, .125, .085, face, .045, 24, 10), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .11, .09, [(.9, -.01), (.5, -.045), (.34, -.03), (.3, .03), (0, .04)], .030, 18, 8), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .14, 11, .66, .032), None), (shoe(.152, TRACK_W, True, True, .065), None), (turret(), None), (gun(), "Turret")] + openings()

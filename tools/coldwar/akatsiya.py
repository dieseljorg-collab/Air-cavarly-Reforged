"""2S3M Akatsiya 152 mm self-propelled howitzer of the Group of Soviet Forces in Germany, 1988. From photographs of
running and preserved guns (only looked at), set to the published sizes: 7.77 m hull, 8.40 m with the gun ahead, 3.25 m
wide, 3.05 m over the cupola, 0.45 m under the hull; six wheels at uneven distances, four return rollers, 480 mm track.
"""
import craft
from craft import Part, cube, span, tube, extrude, bridge, rounded
from kit import *

NAME, SIZE = "akatsiya", 2048
RING = V((0, -1.62, 1.70))
TRUNNION = V((0, -.62, 2.24))
MUZZLE = V((0, 4.52, 2.24))
WHEEL_R, WHEEL_Z = .365, .410
WHEEL_Y = [2.42, 1.16, .06, -.76, -1.57, -2.38]
SPROCKET, IDLER = (3.22, .82, .285), (-3.14, .74, .255)
ROLLERS = [1.85, .58, -.62, -2.00]
TRACK_X, TRACK_W = 1.345, .47
IN, HALF, FENDER, DECK = 1.06, 1.605, 1.135, 1.64
GREEN = (.076, .090, .043)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.035, .036, .033), .5, .5), Lamp=("clean", (.30, .05, .02), .35, .1), Canvas=("dusty", (.085, .085, .050), .95, 0))
NUMBER = "141"
DECALS = [("akatsiya_number.png", -2.55, 2.26, .62, .28, .9)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=109, pitch=.137, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), SPROCKET] + [(y, .960, .085) for y in ROLLERS] + [IDLER], half=.036))
VIEW, VIEW_Z = 1.12, 1.4
GA, GB = V((0, 3.62, 1.235)), V((0, 1.72, DECK))
GD = (GB - GA).normalized()
GN = V((0, GD.z, -GD.y))
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


HATCH = glacis(-.60, 1.30)
VIEWS = dict(eye=((-.60, 2.29, 1.82), (-.60, 3.4, 1.55), 80), eyed=((-.60, 2.29, 1.82), (-.60, 2.70, 1.2), 80), over=((-2.4, 4.2, 3.1), (-.3, 2.3, 1.4), 50),
             turret=((-3.0, 2.0, 4.0), (0, -1.5, 2.2), 46), turret_r=((3.4, 1.2, 3.6), (.2, -1.7, 2.3), 46), turret_b=((2.9, -6.6, 3.7), (.1, -2.9, 2.2), 46),
             stern=((-2.8, -7.0, 2.3), (0, -3.6, 1.2), 42), nose=((2.5, 6.8, 2.6), (0, 3.2, 1.2), 42), brake=((1.6, 5.7, 2.7), (0, 4.1, 2.24), 34), gear=((4.6, 1.4, 1.0), (1.4, .8, .7), 50))


def body():
    b = Part("Body")
    tub = extrude([(3.70, 1.22), (3.76, 1.10), (3.46, .62), (3.20, .47), (-3.40, .47), (-3.66, .74), (-3.72, 1.22)], 'x', -IN, IN)
    tub.bevel(.014, 1).to(b, PAINT)
    # upper hull as its cross-section: flanks lean in from the fenders; the glacis cuts it off in front
    sec = [(1.44, FENDER), (1.30, DECK)]
    up = extrude(sec + [(-x, z) for x, z in reversed(sec)], 'y', 3.70, -1.58)
    up.slice(GA, GN)
    up.bevel(.012).to(b, PAINT)
    # the narrower tail carries the ammunition; a shelf with bracing gussets either side of it
    tail_ = extrude([(-1.50, 1.05), (-1.50, DECK), (-3.62, DECK - .02), (-3.72, 1.05)], 'x', -IN - .01, IN + .01)
    tail_.bevel(.012, 1).to(b, PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    nose(b)
    deck(b)
    stern(b)
    b.lathe([(1.20, -.02), (1.20, .035), (1.10, .040)], (RING.x, RING.y, DECK), (0, 0, 1), PAINT, 44, cap=False)
    b.lathe([(.98, -.36), (1.03, -.36), (1.20, -.02)], (RING.x, RING.y, DECK), (0, 0, 1), PAINT, 44, cap=False)
    cut(b, HATCH, GN, .28, .08, .05)
    return b


def flank(y, f, h=0.0):
    """On the leaning flank of the upper hull, f up it, h out."""
    n = V((DECK - FENDER, 0, .14)).normalized()
    return V((1.44 - .14 * f, y, FENDER + (DECK - FENDER) * f)) + n * h


def side(b, s):
    FN, FU = V((DECK - FENDER, 0, .14)).normalized(), V((-.14, 0, DECK - FENDER)).normalized()
    R = Matrix((V((0, 1, 0)), FU, FN)).transposed()
    # fender: a thin sheet with a turned-down edge, curling over the sprocket and the idler
    o = [(3.30, 1.205), (3.52, 1.165), (3.70, 1.055), (3.775, .90), (3.78, .78)]
    top = [(y, z) for y, z in reversed(o)] + [(2.95, 1.215), (2.55, FENDER + .012), (-2.85, FENDER + .012), (-3.15, 1.15), (-3.38, 1.08), (-3.50, .94), (-3.52, .78)]
    bridge([[(IN - .02, y, z), (HALF, y, z), (HALF, y + (.004 if abs(y) < 3.4 else 0), z - .016), (IN - .02, y, z - .016)] for y, z in top]).to(b, PAINT)
    bridge([[(HALF - .010, y, z - .055), (HALF + .004, y, z - .055), (HALF + .004, y, z + .001), (HALF - .010, y, z + .001)] for y, z in top]).to(b, PAINT)        # its skirt edge
    for y, z in ((3.70, 1.055), (-3.38, 1.08)):                                      # stiffening beads pressed over the curl
        b.box((1.34, y, z + .004), (.46, .05, .018), PAINT, .006, rot('X', -45 if y > 0 else 45))
    bridge([[(1.12, y, z), (HALF, y, z), (HALF, y - .014, z), (1.12, y - .014, z)] for y, z in ((-3.505, .80), (-3.52, .62))]).to(b, RUBBER)
    # access panels with their bolts, stretcher eyes, the grille of the engine's air outlet
    craft.lid(b, flank(1.16, .48), FN, FU, .60, .36, .02, .014)
    craft.lid(b, flank(.20, .46), FN, FU, .92, .38, .02, .014)
    b.bolts([flank(1.16 + dy, .48 + f, .014) for dy in (-.26, 0, .26) for f in (-.29, .29)], FN, .012, .010, STEEL)
    b.bolts([flank(.20 + dy, .46 + f, .014) for dy in (-.42, -.14, .14, .42) for f in (-.31, .31)], FN, .012, .010, STEEL)
    for y in (1.62, .74, -.40, -1.20):
        handle(b, flank(y - .05, .22), flank(y + .05, .22), FN * .05, .011)
    if s > 0:
        b.box(flank(2.42, .28, .0), (.46, .24, .03), DARK, 0, R)
        for k in range(5):
            b.box(flank(2.42, .14 + k * .075, .020), (.48, .020, .030), PAINT, 0, R @ rot('X', 30))
        # shovel, saw and crowbar in their clips
        b.cyl(flank(1.0, .80, .035), flank(-.10, .80, .035), .016, WOOD, 6)
        b.box(flank(1.14, .80, .030), (.30, .19, .012), STEEL, .004, R)
        b.cyl(flank(.9, .13, .030), flank(-.7, .13, .030), .012, STEEL, 6)
        for y in (.72, .10, -.55):
            b.box(flank(y, .13, .028), (.03, .05, .05), DARK, 0, R)
    else:
        b.pipe([flank(1.9 - .42 * k, .82 + .03 * math.sin(k * 1.4), .022) for k in range(8)], .017, STEEL, 6)
        for y in (1.9, .5, -1.0):
            b.box(flank(y, .83, .028), (.04, .07, .06), PAINT, .006, R)
    # the shelf behind: gussets, batteries' box right, the rolled tarpaulin left
    for y in (-1.66, -2.62):
        extrude([(IN, FENDER), (1.46, FENDER), (IN, DECK - .10)], 'y', y - .008, y + .008).to(b, PAINT)
    if s > 0:
        cube((1.32, -2.14, FENDER + .155), (.44, .70, .29)).bevel(.016, 1).to(b, PAINT)
        for y in (-1.95, -2.33):
            b.box((1.545, y, FENDER + .23), (.014, .05, .09), STEEL, 0)
        b.box((1.32, -2.14, FENDER + .305), (.46, .72, .014), PAINT, .004)
    else:
        craft.cloth(b, (1.33, -2.14, FENDER + .145), (.40, .88, .28), .07, .15, 4, CANVAS, .40)
        for y in (-1.92, -2.36):
            b.pipe([(1.13, y, FENDER + .02), (1.14, y, FENDER + .24), (1.33, y, FENDER + .30), (1.52, y, FENDER + .22), (1.54, y, FENDER + .01)], .010, DARK, 5)
    cube((1.33, -3.02, FENDER + .09), (.40, .34, .15)).bevel(.014, 1).to(b, PAINT)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + (.36 if k < 5 else .34), .60, IN - .04, IN + .06, .08)
        if k in (0, 5):
            b.cyl((IN + .03, y + .06, .54), (IN + .03, y + (-.18 if k == 0 else .24), .94), .040, STEEL, 8)
    for y in ROLLERS:
        b.cyl((IN - .03, y, .960), (1.20, y, .960), .034, PAINT, 8)
        b.lathe([(.034, -.10), (.082, -.10), (.082, -.03), (.06, -.03), (.06, .03), (.082, .03), (.082, .10), (.03, .105), (0, .11)], (TRACK_X, y, .960), (1, 0, 0), RUBBER, 12, cap=False)
    tube((IN - .03, SPROCKET[0], SPROCKET[1]), (1.24, SPROCKET[0], SPROCKET[1]), .23, 20).bevel(.014, 1).to(b, PAINT)
    b.box((IN + .04, IDLER[0] + .20, IDLER[1] - .02), (.10, .44, .14), PAINT, .018)


def nose(b):
    # the entrenching blade folded against the bow: ribbed plate with hinge brackets
    n = V((0, .952, .306)).normalized()
    u = V((0, -.306, .952)).normalized()
    R = Matrix((V((1, 0, 0)), n, u)).transposed()
    c = V((0, 3.800, .90))
    bl = cube((0, 0, 0), (2.06, .030, .56)).bevel(.008, 1)
    bl.turn(Matrix.Translation(c) @ R.to_4x4()).to(b, PAINT)
    for x in (-.99, -.62, -.24, .24, .62, .99):
        b.box(c + n * .030 + V((x, 0, 0)), (.030, .050, .54), PAINT, .006, R)
    for t_ in (-.265, .265):
        b.box(c + n * .028 + u * t_, (2.06, .050, .030), PAINT, .006, R)
    def half(s):
        for x in (.43, .80):
            b.box(c + V((x, -.06, -.28)), (.07, .14, .08), PAINT, .012)
        # towing hook in the gap beside the blade's rib
        q = c + n * .03 + V((.80, 0, .05))
        b.pipe(round_path([q + u * .10, q + u * .08 + n * .10, q - u * .05 + n * .13, q - u * .11 + n * .05], .05, 3), .024, PAINT, 6)
        # head lamp under its wire cage at the glacis' corner
        g = glacis(1.10, .20, .0)
        c_ = g + V((0, .02, .115))
        head_lamp(b, c_, .082, .12, False, DARK if s > 0 else PAINT)
        b.cyl(g, c_ - V((0, .04, .06)), .020, PAINT, 6)
        for dx in (-.125, .125):
            b.pipe(round_path([glacis(1.10 + dx, .10, -.005), c_ + V((dx, .09, .11)), c_ + V((dx, -.13, .12)), glacis(1.10 + dx, .37, -.005)], .04, 2), .010, PAINT, 5)
        for dz in (-.05, .09):
            b.cyl(c_ + V((-.125, .088, dz)), c_ + V((.125, .088, dz)), .009, PAINT, 5)
        handle(b, glacis(1.16, .66), glacis(1.16, .78), GN * .05, .012)
    b.both(half)
    # glacis: water deflector, the travel lock folded down, transmission cover with its bolts
    b.pipe(round_path([glacis(-1.24, .52, .02), glacis(0, .44, .02), glacis(1.24, .52, .02)], .2, 4), .022, PAINT, 5)
    craft.lid(b, glacis(.48, 1.16), GN, GD, 1.30, 1.04, .05, .018)
    b.bolts([glacis(x, t, .018) for x in (-.10, .30, .68, 1.06) for t in (.70, 1.62)], GN, .016, .012, STEEL)
    for x in (.20, .76):
        handle(b, glacis(x - .06, 1.16, .016), glacis(x + .06, 1.16, .016), GN * .05, .012)
    for s in (-1, 1):
        b.pipe([glacis(.12 + s * .17, .60, .05), glacis(.12 + s * .05, 1.02, .07)], .026, PAINT, 6)
        b.box(glacis(.12 + s * .17, .58, .03), (.08, .10, .08), PAINT, .012, GR)
    b.pipe([glacis(.12 + math.sin(a) * .135, 1.15 - math.cos(a) * .135, .07) for a in [math.radians(-125 + k * 25) for k in range(11)]], .024, PAINT, 6)
    # the driver, left: his periscopes ahead of the lid
    for x, t, d in ((-.60, .92, 0), (-.90, 1.05, -38), (-.30, 1.05, 38)):
        b.mx = Matrix.Translation(glacis(x, t)) @ GR.to_4x4()
        periscope(b, (0, 0, -.006), .20, .10, .10, d)
        b.mx = Matrix.Identity(4)
    # tow cable laid across the bow
    b.pipe([V((-1.15 + .23 * k, 3.60 + .03 * math.sin(k * 1.3), 1.272 + .006 * math.cos(k * 2))) for k in range(11)], .018, STEEL, 6)


def deck(b):
    z = DECK
    # the cooling air box on the right with its raised sheet walls and slats; the intake grille beside it
    b.span((.14, 1.52, z - .01), (1.20, .30, z + .022), PAINT, .006)
    b.span((.22, 1.46, z + .018), (1.13, .36, z + .026), DARK)
    for k in range(13):
        b.box((.675, 1.42 - k * .083, z + .036), (.93, .050, .010), PAINT, 0, rot('X', 28))
    for x in (.50, .86):
        b.span((x - .012, 1.46, z + .02), (x + .012, .36, z + .056), PAINT)
    wall_ = [((1.24, 1.60), (1.24, .24)), ((.10, 1.60), (1.222, 1.60))]
    for (x0, y0), (x1, y1) in wall_:
        span((min(x0, x1) - .008, max(y0, y1) + .008, z - .01), (max(x0, x1) + .008, min(y0, y1) - .008, z + (.15 if x0 == x1 else .146))).to(b, PAINT)
    extrude([(.24, z), (.50, z), (.24, z + .15)], 'x', 1.226, 1.234).to(b, PAINT)
    craft.lid(b, (-.66, 1.10, z), (0, 0, 1), (0, 1, 0), .96, .82, .05, .018)
    b.bolts([(x, y, z + .018) for x in (-1.08, -.66, -.24) for y in (.75, 1.45)], (0, 0, 1), .016, .012, STEEL)
    handle(b, (-.72, 1.10, z + .016), (-.60, 1.10, z + .016), (0, 0, .05), .012)
    for x, y in ((-1.10, .42), (-.58, .36)):
        b.lathe([(.085, 0), (.085, .020), (.060, .030), (0, .032)], (x, y, z), (0, 0, 1), PAINT, 14, cap=False)


def stern(b):
    # back plate: the big ammunition door with two small round ports, hinges, spare track shoes, lamps
    n = V((0, -.985, -.17)).normalized()
    y = -3.70
    craft.lid(b, (0, y - .008, 1.30), (0, -.988, -.155), (0, 0, 1), 1.30, .52, .05, .030)
    for x in (-.45, .45):
        b.box((x, y + .01, 1.575), (.16, .07, .06), PAINT, .010)
        b.lathe([(.095, 0), (.095, .020), (.070, .032), (0, .034)], (x * .72, y - .035, 1.30), (0, -1, -.155), PAINT, 16, cap=False)
    b.pipe([(-.10, y - .04, 1.13), (-.10, y - .09, 1.13), (.10, y - .09, 1.13), (.10, y - .04, 1.13)], .012, PAINT, 5)

    def half(s):
        for k in range(2):
            b.box((.36 + k * .30, y - .020, .86), (.26, .05, .13), STEEL, .010)
            b.box((.36 + k * .30, y - .050, .86), (.05, .04, .10), STEEL, .006)
        c = V((.96, y - .005, 1.44))
        b.lathe([(.052, 0), (.052, .045), (.042, .05), (0, .051)], c, (0, -1, 0), PAINT, 14, cap=False)
        b.lathe([(.040, .051), (0, .058)], c, (0, -1, 0), LAMP, 12, cap=False)
        q = V((.82, y + .03, .74))
        b.box(q, (.12, .10, .15), PAINT, .014)
        b.pipe(round_path([q + V((-.06, -.03, .02)), q + V((-.06, -.17, -.02)), q + V((.06, -.17, -.02)), q + V((.06, -.03, .02))], .05, 3), .022, STEEL, 6)
        handle(b, (.88, y - .0, 1.14), (.88, y - .0, 1.28), (0, -.05, 0), .012)
    b.both(half)


# --- turret ----------------------------------------------------------------------------------------------------
Z0, Z1 = 1.715, 2.66


def outline(f):
    """Half of the plan at height share f: a round front, flat leaning flanks running back to the box."""
    def mix(a, c):
        return a + (c - a) * f
    half, front, back = mix(1.36, 1.02), mix(-.30, -.86), mix(-3.66, -3.50)
    yc = mix(-1.52, -1.62)
    pts = []
    for k in range(13):
        a = math.radians(90 - k * 90 / 12)
        pts.append((math.cos(a) * half, yc + math.sin(a) * (front - yc)))
    return pts + [(half, back)]


TN = V((Z1 - Z0, 0, .34)).normalized()
TU = V((-.34, 0, Z1 - Z0)).normalized()


def wall_at(y, f, h=0.0):
    return V((1.36 - .34 * f, y, Z0 + (Z1 - Z0) * f)) + TN * h


def turret():
    t = Part("Turret", RING)
    rings = []
    for f in (0, 1.0):
        p = outline(f)
        z = Z0 + (Z1 - Z0) * f
        rings.append([V((x, y, z)) for x, y in p] + [V((-x, y, z)) for x, y in reversed(p[1:])])
    shell = bridge(rings)
    # the box's undercut: lower back corner sliced away along the flanks and behind, as on the real one
    shell.slice((0, -3.66, 2.02), (0, -.80, -.60))
    shell.slice((0, -3.60, 2.02), (0, -1, -.16))
    shell.slice((0, -3.40, Z1), (0, -.62, .78))
    for s in (-1, 1):
        o = span((s * 1.6, -2.10, 1.5), (s * 1.0, -4.2, 2.06))
        o.slice((s * 1.27, 0, 1.86), (-s * .78, 0, .62)).slice((0, -2.10, Z0), (0, .9, .40))
        shell.cut(o)
    shell.cut(span((-.43, 0, Z0 + .14), (.43, -1.02, Z1 - .07)), mat=DARK)
    shell.cut(span((-.43, 0, Z1 - .30), (.43, -.80, Z1 + .2)), mat=DARK)
    shell.bevel(.014, 1, 32).to(t, PAINT)
    t.lathe([(1.0, -.05), (1.14, -.05), (1.14, 0)], (RING.x, RING.y, Z0 + .002), (0, 0, 1), DARK, 40, cap=False)
    roof(t)
    t.both(lambda s: flanks(t, s))
    # wash of handles and lids on the back plate
    for x in (-.55, .55):
        craft.lid(t, (x, -3.565, 2.28), (0, -1, -.16), (0, 0, 1), .62, .34, .05, .018)
        handle(t, (x - .06, -3.58, 2.28), (x + .06, -3.58, 2.28), (0, -.05, 0), .012)
    for x in (-.80, 0, .80):
        t.pipe(round_path([V((x - .07, -3.53, 2.49)), V((x - .07, -3.62, 2.47)), V((x + .07, -3.62, 2.47)), V((x + .07, -3.53, 2.49))], .03, 2), .013, PAINT, 5)
    return t


def roof(t):
    z = Z1
    # commander's cupola, left: a tall drum with its sloped foot, hatch, periscopes, searchlight and machine gun
    c = V((-.47, -1.62, z))
    t.lathe([(.47, -.04), (.45, .06), (.40, .17), (.385, .20), (.335, .215), (.325, .195), (0, .225)], c, (0, 0, 1), PAINT, 32, cap=False)
    for d in (-95, -55, 55, 95):
        t.box(c + rot('Z', -d) @ V((0, .418, .115)), (.15, .050, .060), PAINT, .010, rot('Z', -d))
        t.box(c + rot('Z', -d) @ V((0, .445, .115)), (.12, .006, .040), GLASS, 0, rot('Z', -d))
    handle(t, c + V((-.07, -.10, .21)), c + V((.07, -.10, .21)), (0, 0, .045), .011)
    t.cyl(c + V((-.15, -.32, .215)), c + V((.15, -.32, .215)), .022, PAINT, 8)
    o = cube(c + V((0, .30, .26)), (.24, .17, .16)).bevel(.016, 1)
    o.to(t, PAINT)
    t.box(c + V((0, .388, .27)), (.17, .008, .075), GLASS, 0)
    head_lamp(t, c + V((-.27, .36, .33)), .105, .14, False)
    t.cyl(c + V((-.27, .28, .16)), c + V((-.27, .28, .25)), .024, PAINT, 6)
    pkt(t, c + V((.25, .26, .33)))
    # loader's hatch right, the gunner's sight before the cupola, ventilator, aerial, lifting eyes
    c = V((.52, -1.95, z))
    craft.lid(t, c, (0, 0, 1), (0, 1, 0), .60, .72, .12, .040)
    t.cyl(c + V((-.18, -.37, .035)), c + V((.18, -.37, .035)), .024, PAINT, 8)
    handle(t, c + V((-.07, .18, .038)), c + V((.07, .18, .038)), (0, 0, .045), .011)
    periscope(t, (.52, -1.36, z - .005), .19, .10, .10)
    h = cube((-.66, -1.06, z + .10), (.30, .28, .26)).taper(lambda q: q.z > z + .15, (.88, .82, 1), (-.66, -1.10, z))
    h.cut(cube((-.66, -.91, z + .125), (.20, .10, .13)), mat=DARK)
    h.bevel(.014, 1).to(t, PAINT)
    t.box((-.66, -.942, z + .125), (.18, .008, .11), GLASS, 0)
    t.lathe([(.16, 0), (.155, .05), (.11, .085), (0, .09)], (.10, -2.72, z), (0, 0, 1), PAINT, 20, cap=False)
    craft.lid(t, (-.45, -2.72, z), (0, 0, 1), (0, 1, 0), .46, .50, .05, .018)
    t.lathe([(.055, 0), (.055, .05), (.032, .07), (.032, .13), (.018, .16), (.018, .22), (.007, .25)], (.84, -2.98, z - .01), (0, 0, 1), DARK, 8)
    t.cyl((.84, -2.98, z + .23), (.84, -3.02, z + 2.0), .006, DARK, 4)
    for x, y in ((-.86, -2.90), (.80, -1.12), (-.16, -3.20), (.80, -2.55)):
        handle(t, (x, y - .06, z - .01), (x, y + .06, z - .01), (0, 0, .085), .017)
    b = V((0, -1.14, z))
    craft.lid(t, b + V((.0, -.16, 0)), (0, 0, 1), (0, 1, 0), .62, .36, .03, .016)


def pkt(t, p):
    """7.62 mm PKT on the cupola's arm with its belt box."""
    t.pipe([p + V((-.14, -.06, -.14)), p + V((-.03, -.03, -.06)), p + V((0, 0, -.04))], .024, PAINT, 6)
    t.box(p + V((0, -.02, 0)), (.060, .42, .085), GUN, .010)
    t.box(p + V((0, -.26, .0)), (.045, .08, .05), GUN, .008)
    t.lathe([(.022, .18), (.026, .22), (.024, .46), (.013, .48), (.011, .80), (.020, .82), (.022, .90), (.008, .90), (0, .84)], p, (0, 1, 0), GUN, 10, cap=False)
    t.cyl(p + V((0, .18, -.034)), p + V((0, .50, -.030)), .011, GUN, 6)
    t.box(p + V((.115, -.02, -.05)), (.13, .26, .20), PAINT, .012)
    t.box(p + V((.055, .0, .035)), (.06, .09, .03), GUN, 0)


def flanks(t, s):
    R = Matrix((V((0, 1, 0)), TU, TN)).transposed()
    # crew door in the flank: round-cornered plate on two hinges with a T handle and a pistol port
    craft.lid(t, wall_at(-1.92, .52), TN, TU, .66, .70, .10, .026)
    for f in (.30, .76):
        a = wall_at(-1.56, f, .030)
        t.cyl(a - TU * .07, a + TU * .07, .026, PAINT, 8)
        t.box(wall_at(-1.64, f, .030), (.17, .06, .016), PAINT, .004, R)
    t.pipe([wall_at(-2.08, .58, .02), wall_at(-2.08, .58, .065), wall_at(-1.84, .58, .065), wall_at(-1.84, .58, .02)], .013, STEEL, 6)
    t.pipe([wall_at(-1.96, .58, .065), wall_at(-1.96, .44, .06)], .013, STEEL, 6)
    t.lathe([(.055, 0), (.050, .022), (0, .026)], wall_at(-1.78, .76, .024), TN, PAINT, 12, cap=False)
    t.pipe(round_path([wall_at(-1.70, .97, -.01), wall_at(-1.70, .97, .07), wall_at(-2.14, .97, .07), wall_at(-2.14, .97, -.01)], .04, 3), .014, PAINT, 6)
    # big lifting hooks fore and aft, a vision slit, tie-down lugs along the lower edge
    for y, f, k in ((-1.26, .80, .088), (-3.02, .80, 0)):                            # (the front one sits where the wall already curves in)
        t.pipe(round_path([wall_at(y, f - .07, -.02 - k), wall_at(y, f - .07, .07 - k), wall_at(y, f + .09, .075 - k), wall_at(y, f + .09, .03 - k)], .03, 3), .020, PAINT, 6)
    t.box(wall_at(-2.62, .78, .008), (.13, .075, .030), PAINT, .008, R)
    t.box(wall_at(-2.62, .78, .026), (.09, .030, .006), GLASS, 0, R)
    for y in (-2.45, -2.95, -3.35):
        a = wall_at(y, .385, 0)
        t.pipe(round_path([a + V((0, -.055, 0)), a + V((0, -.055, 0)) + TN * .06, a + V((0, .055, 0)) + TN * .06, a + V((0, .055, 0))], .025, 2), .011, PAINT, 5)
    for y in (-1.48, -2.30):
        handle(t, wall_at(y, .14, -.004), wall_at(y - .12, .14, -.004), TN * .05, .012)


def gun():
    g = Part("Gun", TRUNNION)
    c, z = TRUNNION, TRUNNION.z
    # the shield: a thick drum between the cheeks, its flat round faces towards them, studs round the rim
    d = tube((-.400, c.y, z), (.400, c.y, z), .425, 40)
    d.cut(span((-1, -3, 0), (1, c.y - .33, 4)))
    d.bevel(.016, 1).to(g, PAINT)
    for s in (-1, 1):
        for a in [math.radians(-50 + k * 17) for k in range(10)]:
            n = V((0, math.cos(a), math.sin(a)))
            g.bolts([V((s * .335, c.y, z)) + n * .423], n, .016, .016, STEEL)
    # the sleeve the tube slides in, with its armoured collar
    tube((0, c.y + .30, z - .02), (0, c.y + .98, z - .02), .205, 26, .188).bevel(.012, 1).to(g, PAINT)
    g.lathe([(.27, c.y + .36), (.27, c.y + .45), (.235, c.y + .48), (.20, c.y + .485)], (0, 0, z - .02), (0, 1, 0), PAINT, 26, cap=False)
    # recoil brake and recuperator side by side over it, domed ends
    for x, y1 in ((-.155, c.y + 1.02), (.155, c.y + 1.06)):
        g.lathe([(.115, c.y + .25), (.115, y1 - .10), (.108, y1 - .05), (.085, y1 - .015), (.045, y1), (0, y1 + .003)], (x, 0, z + .235), (0, 1, 0), PAINT, 20, cap=False)
        for y in (c.y + .56, c.y + .84):
            g.lathe([(.115, y - .020), (.123, y - .014), (.123, y + .014), (.115, y + .020)], (x, 0, z + .235), (0, 1, 0), PAINT, 20, cap=False)
    g.box((0, c.y + .62, z + .20), (.14, .40, .08), PAINT, .012)
    # D-22: stepped tube, clamp for the travel lock, fume extractor close behind the brake
    prof = [(.150, .28), (.142, .95), (.130, .96), (.126, 1.55), (.140, 1.56), (.146, 1.60), (.146, 1.68), (.140, 1.72), (.122, 1.73), (.117, 2.52), (.128, 2.53), (.150, 2.58), (.152, 2.62), (.150, 3.32), (.144, 3.38), (.122, 3.44), (.112, 3.46), (.110, 3.78)]
    g.lathe(prof, (0, 0, z), (0, 1, 0), PAINT, 22, cap=False)
    g.bolts([(math.cos(a) * .150, 2.66, z + math.sin(a) * .150) for a in [k * math.tau / 8 for k in range(8)]], (0, 1, 0), .012, .010, STEEL)
    # two-chamber brake: long boxy body, two windows a side with a web between
    k = bridge([[V((math.copysign(abs(math.cos(a)) ** .70, math.cos(a)) * r, y, z + math.copysign(abs(math.sin(a)) ** .75, math.sin(a)) * r * .94)) for a in [(i + .5) * math.tau / 28 for i in range(28)]]
                for y, r in ((3.70, .125), (3.77, .165), (3.84, .175), (4.34, .195), (4.47, .195), (4.52, .165))])
    k.cut(tube((0, 3.5, z), (0, 4.8, z), .080, 20), mat=DARK)
    k.cut(cube((0, 3.945, z), (1, .17, .20)).bevel(.035, 2), cube((0, 4.235, z), (1, .25, .22)).bevel(.035, 2), mat=DARK)
    k.cut(tube((0, 4.42, z), (0, 4.6, z), .098, 20), mat=DARK)
    k.bevel(.007, 1, 40).to(g, PAINT)
    g.lathe([(.112, 3.79), (0, 3.78)], (0, 0, z), (0, 1, 0), DARK, 16, cap=False)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, GN, .28, (-90, 172, .03), "bar", .040, .03, grip=.06, rise=.0)
    return [(shut, None), (open_, None)]


def spokes(w, y):
    """Six open pockets between flat spokes: dark wells on the dished disc."""
    x = TRACK_X + .045 + .15
    for k in range(6):
        a = math.tau * (k + .5) / 6
        d, t = V((0, math.cos(a), math.sin(a))), V((0, -math.sin(a), math.cos(a)))
        c = V((x - .052, y, WHEEL_Z))
        q = [c + d * .135 - t * .030, c + d * .262 - t * .072, c + d * .262 + t * .072, c + d * .135 + t * .030]
        craft_ = bridge([[p for p in q], [p + V((.016, 0, 0)) for p in q]])
        craft_.to(w, DARK)
    return w


def parts():
    face = [(.95, -.004), (.90, -.014), (.84, -.046), (.44, -.050), (.38, -.020), (.27, .012), (.24, .046), (.15, .058), (0, .062)]
    w = twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, .15, .09, face, .048, 24, 8)
    spokes(w, WHEEL_Y[2])
    return [(body(), None), (w, None), (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .12, .11, [(.9, -.01), (.5, -.045), (.34, -.03), (.3, .03), (0, .04)], .02, 20, 6), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .17, 14, .62, .034), None), (shoe(.137, TRACK_W), None), (turret(), None), (gun(), "Turret")] + openings()

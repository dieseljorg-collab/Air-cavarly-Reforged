"""M2 Bradley infantry fighting vehicle as it stood in Germany in 1988, from a 1:48 five-view drawing.
6.45 m long, 3.20 m wide, 2.97 m over the sight; six 610 mm wheels in two groups of three, track
533 mm wide, 82 shoes; 25 mm M242 and a two-tube TOW launcher folded against the turret's left.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m2", 2048
RING = V((.28, -.70, 1.97))
TRUNNION = V((.28, .36, 2.41))
MUZZLE = V((.28, 2.56, 2.41))
WHEEL_R, WHEEL_Z = .305, .355
WHEEL_Y = [1.90, 1.19, .43, -.55, -1.26, -1.97]
SPROCKET, IDLER = (2.80, .70, .26), (-2.56, .67, .24)
ROLLERS = [1.55, -.06, -1.62]
TRACK_X, TRACK_W = 1.245, .53
IN, HALF = .93, 1.60
ROOF = 1.93
TEXTS = {"m2_number.png": "C 24"}
SIGNS = {"m2_star.png": us.star}
DECALS = [("m2_number.png", -2.15, 1.30, .50, .20, .9), ("m2_star.png", 1.55, 1.27, .26, .26, .85)]
SPOTS = {"Muzzle": MUZZLE, "Launcher": ("Turret", V((-1.04, .20, 2.38)))}
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=82, pitch=.152, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), SPROCKET] + [(y, .85, .07) for y in ROLLERS] + [IDLER], half=.045))
VIEW, VIEW_Z = .92, 1.4
HATCH = V((-.63, 1.14, ROOF + .085))
VIEWS = dict(eye=((-0.63, 1.08, 2.27), (-0.63, 2.14, 2.02), 80), eyed=((-0.63, 1.08, 2.27), (-0.63, 1.49, 1.67), 80), over=((-2.23, 2.74, 3.32), (-0.53, 1.04, 2.02), 50), turret=((-3.0, 2.6, 4.2), (0, -.4, 2.3), 44), turret_r=((3.2, 2.6, 3.9), (.2, -.4, 2.3), 44), gear=((3.6, 1.0, .7), (1.2, .4, .6), 50))
GA, GB = V((0, 3.03, 1.13)), V((0, 1.62, ROOF))                    # the glacis from nose to roof
GD = (GB - GA).normalized()
GN = V((0, -GD.z, GD.y)) * -1 if GD.y > 0 else V((0, GD.z, -GD.y))
GDEG = -math.degrees(math.atan2(GD.z, -GD.y))
SA, SB = V((1.555, 0, 1.47)), V((1.05, 0, ROOF))                   # the sloping upper side
SN = V((SB.z - SA.z, 0, SA.x - SB.x)).normalized()


def glacis(x, t, h=0.0):
    """x across, t metres up from the nose, h off the plate."""
    return GA + V((x, 0, 0)) + GD * t + GN * h


def flank(y, k, h=0.0):
    """On the right upper side: k 0 at the skirt, 1 at the roof."""
    return SA.lerp(SB, k) + V((0, y, 0)) + SN * h


def body():
    b = Part("Body")
    # tub between the tracks, then the sponsons and the sloping upper hull in one shell
    b.prism([(3.00, 1.08), (-3.00, 1.08), (-2.92, .46), (2.42, .46), (2.86, .80)], 'x', -IN, IN, PAINT, .010)

    def ring(y, z1, z2, x1, xt, z0=1.05):
        return [(-x1, y, z0), (x1, y, z0), (x1, y, z1), (xt, y, z2), (-xt, y, z2), (-x1, y, z1)]
    b.loft([ring(3.03, 1.10, 1.13, 1.50, 1.47), ring(2.32, 1.47, 1.532, 1.555, 1.49), ring(1.62, 1.47, ROOF, 1.555, 1.05), ring(-2.98, 1.47, ROOF, 1.555, 1.05), ring(-3.06, 1.44, ROOF - .04, 1.52, 1.02)], PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    front(b)
    roof(b)
    tail(b)
    b.lathe([(.93, 0), (.93, .06), (.86, .07)], (RING.x, RING.y, ROOF - .005), (0, 0, 1), PAINT, 36)
    return b


def side(b, s):
    # skirt: a long upper armour panel, three lower ones, hinges and grab steps
    x = HALF
    prof = [(-2.76, .74), (2.62, .74), (3.02, 1.06), (3.00, 1.14), (2.32, 1.485), (-2.96, 1.485), (-2.98, 1.10)]
    b.prism(prof, 'x', x - .045, x, PAINT, .012)
    b.span((x - .10, -2.96, 1.455), (x - .005, 2.32, 1.483), PAINT)
    for y in (1.93, .12, -1.80):
        b.span((x - .01, y - .006, .74), (x + .002, y + .006, 1.12), DARK)
    b.span((x - .01, -2.90, 1.114), (x + .002, 2.96, 1.126), DARK)
    for y in (2.42, 2.10, 1.77, .99, .22, -.11, -.87, -1.69, -2.06, -2.65):
        b.box((x + .008, y, 1.115), (.024, .10, .23), PAINT)
        b.cyl((x + .02, y - .045, 1.125), (x + .02, y + .045, 1.125), .015, STEEL, 6)
    b.bolts([(x, y, z) for y in (2.2, 1.45, .62, -.35, -1.2, -2.3) for z in (1.20, 1.36)], (1, 0, 0), .022, .010, PAINT)
    for y in (2.12, .28, -.27, -2.10):
        handle(b, (x - .02, y - .09, .76), (x - .02, y + .09, .76), (.03, 0, -.09), .010)
    # upper side: the applique box amidships with its two firing-port plugs, periscopes above them
    b.loft([[tuple(flank(y, k, -.01)) for y, k in o] for o in ([(.50, .04), (-1.55, .04), (-1.18, .80), (.10, .80)],)] +
           [[tuple(flank(y, k, .075)) for y, k in ((.24, .12), (-1.30, .12), (-1.12, .70), (.04, .70))]], PAINT)
    for y in (-.02, -1.02):
        b.lathe([(.075, 0), (.070, .02), (.045, .03), (0, .03)], flank(y, .28, .075), SN, DARK, 12, cap=False)
    for y in (.36, -1.42):
        c = V((1.02, y, ROOF))
        b.box(c + V((0, 0, .04)), (.12, .22, .09), PAINT, .012)
        b.box(c + V((.062, 0, .045)), (.008, .17, .05), GLASS)
    # rear stowage: louvred box on the left flank, tow bar and tools on the right
    if s < 0:
        c = [flank(y, k, .0) for y, k in ((-2.05, .30), (-2.90, .30), (-2.90, .92), (-2.05, .92))]
        b.loft([c, [q + SN * .05 for q in c]], PAINT)
        for i in range(3):
            for j in range(2):
                y0, k0 = -2.10 - i * .27, .36 + j * .28
                b.loft([[flank(y, k, .045) for y, k in ((y0, k0), (y0 - .23, k0), (y0 - .23, k0 + .22), (y0, k0 + .22))], [flank(y, k, .053) for y, k in ((y0, k0), (y0 - .23, k0), (y0 - .23, k0 + .22), (y0, k0 + .22))]], DARK)
    else:
        us.tools(b, flank(-1.86, .35), flank(-2.86, .35), SN)
        b.pipe([flank(.95, .30, .03), flank(1.35, .30, .03)], .05, PAINT, 8)              # fire extinguisher bottle
    us.eye(b, V((1.30, 2.02, 1.665)) if s > 0 else V((1.24, 1.96, 1.70)), 60)
    us.eye(b, V((.96, -2.60, ROOF)), 45)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .33, .52, IN - .04, IN + .05, .07)
    for y in (WHEEL_Y[0], WHEEL_Y[1], WHEEL_Y[2], WHEEL_Y[5]):                       # shock absorbers
        b.cyl((IN + .03, y + .05, .45), (IN + .03, y - .22, .90), .035, STEEL, 8)
    for y in ROLLERS:
        b.cyl((IN - .02, y, .85), (1.10, y, .85), .03, PAINT, 6)
        b.lathe([(.03, 0), (.067, 0), (.067, .10), (.03, .105), (0, .105)], (1.10, y, .85), (1, 0, 0), RUBBER, 10)
    b.cyl((IN - .02, SPROCKET[0], SPROCKET[1]), (1.06, SPROCKET[0], SPROCKET[1]), .19, PAINT, 16)
    b.box((1.00, IDLER[0] + .16, IDLER[1] - .02), (.10, .40, .13), PAINT, .015)


def front(b):
    # trim vane folded on the nose, the two cooling grilles, engine access panel
    L = (GB - GA).length
    v = [(-1.44, .04), (1.44, .04), (1.44, .36), (-1.44, .36)]
    b.loft([[glacis(x, t, -.01) for x, t in v], [glacis(x * .995, .20 + (t - .20) * .94, .035) for x, t in v]], PAINT)
    b.cyl(glacis(-.72, .40, .05), glacis(.72, .40, .05), .020, PAINT, 8)
    for x in (-.72, .72):
        b.box(glacis(x, .40, .025), (.05, .06, .07), PAINT, 0, rot('X', GDEG))
    for x0, x1 in ((.06, 1.10), (-1.44, -.42)):
        a, c = .55, .82
        q = [(x0, a), (x1, a), (x1, c), (x0, c)]
        b.loft([[glacis(x, t, -.01) for x, t in q], [glacis(x, t, .015) for x, t in q]], PAINT)
        n = 6
        for k in range(n):
            w = (x1 - x0 - .04) / n
            m = x0 + .02 + w * (k + .5)
            b.box(glacis(m, (a + c) / 2, .013), (w - .025, c - a - .04, .012), DARK, 0, rot('X', GDEG))
            for j in range(-1, 2):
                b.box(glacis(m, (a + c) / 2 + j * .062, .022), (w - .025, .014, .010), PAINT, 0, rot('X', GDEG))
    for x0, x1, a, c in ((-.40, .74, .90, L - .04), (.80, 1.10, .92, 1.25)):
        q = [(x0, a), (x1, a), (x1, c), (x0, c)]
        b.loft([[glacis(x, t, -.01) for x, t in q], [glacis(x, t, .020) for x, t in q]], PAINT)
        b.bolts([glacis(x, t, .02) for x in (x0 + .05, x1 - .05) for t in (a + .05, (a + c) / 2, c - .05)], GN, .016, .012, STEEL)
    for s in (-1, 1):
        # lamp boxes let into the nose
        x0, x1 = s * .90, s * 1.42
        b.span((min(x0, x1), 2.90, 1.11), (max(x0, x1), 3.12, 1.335), PAINT, .012)
        b.span((min(x0, x1) + .02, 3.11, 1.13), (max(x0, x1) - .02, 3.123, 1.315), DARK)
        for dx, r in ((1.06, .078), (1.27, .062)):
            b.lathe([(r, 0), (r * .96, .016), (r * .8, .006), (0, .014)], (s * dx, 3.12, 1.222), (0, 1, 0), GLASS, 14, cap=False)
        us.shackle(b, (s * .43, 2.88, .82))
        b.box((s * .76, 2.80, .74), (.28, .24, .40), PAINT, .02)                      # final drive's armour
        # mud flap ahead of the track
        b.hexa([(s * 1.245 - .30, 2.93, .86), (s * 1.245 + .30, 2.93, .86), (s * 1.245 + .30, 2.95, .86), (s * 1.245 - .30, 2.95, .86),
                (s * 1.245 - .30, 2.98, 1.07), (s * 1.245 + .30, 2.98, 1.07), (s * 1.245 + .30, 3.02, 1.07), (s * 1.245 - .30, 3.02, 1.07)], RUBBER)


def roof(b):
    z = ROOF
    # engine grille ahead of the turret, exhaust louvres on the right shoulder
    b.span((-.24, 1.52, z - .01), (.78, .53, z + .03), PAINT, .008)
    b.span((-.19, 1.47, z + .025), (.73, .58, z + .034), DARK)
    for k in range(9):
        b.span((-.19, 1.44 - k * .10, z + .03), (.73, 1.425 - k * .10, z + .043), PAINT)
    for k in range(8):
        b.span((-.14 + k * .113, 1.47, z + .03), (-.125 + k * .113, .58, z + .040), PAINT)
    b.span((.84, 1.40, z - .10), (1.17, .38, z + .055), PAINT, .012)
    b.span((.87, 1.36, z + .05), (1.14, .42, z + .059), DARK)
    for k in range(10):
        b.box((1.005, 1.31 - k * .094, z + .066), (.27, .055, .012), PAINT, 0, rot('X', 28))
    b.lathe([(.095, 0), (.095, .03), (.07, .045), (0, .045)], (.52, 1.60 - .02, z - .01), (0, 0, 1), PAINT, 14)
    # driver's raised hatch ring on the left with four periscopes, his lid hinged at the back
    c = V((-.63, 1.14, z))
    b.lathe([(.43, -.02), (.41, .05), (.36, .080), (.30, .084)], c, (0, 0, 1), PAINT, 28, cap=False)
    cut(b, HATCH, (0, 0, 1), .30, .12)
    for d in (-52, -18, 18, 52):
        periscope(b, c + rot('Z', d) @ V((0, .354, .04)), .19, .09, .09, -d)
    b.box(c + V((0, -.36, .09)), (.42, .10, .07), PAINT, .012)
    b.cyl(c + V((-.24, -.40, .11)), c + V((.24, -.40, .11)), .025, STEEL, 8)
    # cargo hatch behind the turret: a shallow pyramid on a frame, with its torsion hinge
    x0, x1, y0, y1 = -.66, .62, -1.99, -2.69
    b.span((x0 - .04, y0 + .03, z - .01), (x1 + .04, y1 - .03, z + .03), PAINT, .010)
    b.loft([[(x0, y1, z + .02), (x1, y1, z + .02), (x1, y0, z + .02), (x0, y0, z + .02)], [(x0, y1, z + .055), (x1, y1, z + .055), (x1, y0, z + .055), (x0, y0, z + .055)],
            [(x0 + .20, y1 + .17, z + .17), (x1 - .20, y1 + .17, z + .17), (x1 - .20, y0 - .16, z + .17), (x0 + .20, y0 - .16, z + .17)]], PAINT)
    b.cyl((-.30, -2.80, z + .07), (.62, -2.80, z + .07), .035, PAINT, 10)
    for x in (-.22, .16, .56):
        b.box((x, -2.76, z + .05), (.06, .18, .09), PAINT, .010)
    for x, y, d in ((-.80, -2.30, 90), (-.80, -2.62, 90), (.78, -2.30, -90), (-.45, -2.90, 180), (.05, -2.90, 180), (.40, -2.90, 180)):
        periscope(b, (x, y, z - .01), .17, .08, .08, d)
    # tow cable across the back of the roof
    b.pipe([(.86, .30, z + .03), (1.0, -.30, z + .025), (1.0, -1.20, z + .025), (.94, -1.75, z + .025), (.86, -2.35, z + .025)], .016, STEEL, 6)
    b.lathe([(.055, -.015), (.055, .015)], (.86, -2.40, z + .03), (0, 0, 1), STEEL, 10)


def tail(b):
    y = -3.06
    # ramp with its door, hinges, vision block, latch
    b.prism([(-.83, .52), (.83, .52), (.83, 1.90), (-.83, 1.90)], 'y', y - .085, y + .05, PAINT, .015)
    b.bolts([(s * x, y - .085, z) for s in (-1, 1) for x, z in ((.76, .60), (.76, 1.0), (.76, 1.42), (.76, 1.83), (.25, 1.83), (.45, .60))], (0, -1, 0), .020, .012, STEEL)
    n, o = 20, []
    for k in range(n):                                       # a door with round ends, left of the middle
        a = math.tau * k / n
        o.append((-.28 + math.cos(a) * .36, 1.22 + math.sin(a) * .36 + math.copysign(.22, math.sin(a))))
    b.loft([[(x, y - .08, z) for x, z in o], [(x, y - .110, z) for x, z in o], [(-.28 + (x + .28) * .94, y - .118, 1.22 + (z - 1.22) * .96) for x, z in o]], PAINT)
    for z in (1.02, 1.42):
        b.cyl((.09, y - .125, z - .06), (.09, y - .125, z + .06), .024, STEEL, 8)
        b.box((.03, y - .118, z), (.14, .022, .045), PAINT)
    b.pipe([(-.55, y - .13, 1.05), (-.55, y - .15, 1.20), (-.48, y - .15, 1.24)], .014, STEEL, 5)
    b.lathe([(.08, 0), (.08, .02), (.05, .03), (0, .03)], (-.28, y - .118, 1.52), (0, -1, 0), PAINT, 12)
    b.box((-.28, y - .152, 1.52), (.12, .012, .06), GLASS)
    b.box((.42, y - .092, 1.52), (.14, .012, .07), GLASS)
    handle(b, (.42, y - .085, .86), (.62, y - .085, .86), (0, -.05, 0))
    for s in (-1, 1):
        # stowage boxes each side of the ramp, lamps above, flaps below
        x0, x1 = sorted((s * .92, s * 1.55))
        b.span((x0, y - .30, 1.12), (x1, y + .06, 1.47), PAINT, .018)
        b.span((x0 - .005, y - .305, 1.40), (x1 + .005, y - .02, 1.42), PAINT)
        for z in (1.18, 1.34):
            b.box((s * .97, y - .305, z), (.04, .02, .07), STEEL)
        b.box((s * 1.02, y - .03, 1.68), (.18, .10, .20), PAINT, .015)
        b.lathe([(.055, 0), (.050, .012), (0, .02)], (s * 1.02, y - .08, 1.70), (0, -1, 0), LAMP, 12, cap=False)
        b.span((x0 + .02, y - .10, .72), (x1 - .02, y - .085, 1.13), RUBBER)
        us_shackle_back(b, (s * .43, y - .08, .60))
        us.eye(b, (s * .92, y + .16, ROOF - .02), 90)
    b.box((0, y - .10, .56), (.12, .10, .10), PAINT, .012)
    b.pipe([(0, y - .14, .56), (0, y - .24, .55), (0, y - .26, .61), (0, y - .20, .64)], .022, STEEL, 6)


def us_shackle_back(b, c):
    m = b.mx.copy()
    b.mx = Matrix.Translation(V(c)) @ Matrix.Rotation(math.pi, 4, 'Z')
    us.shackle(b, (0, 0, 0))
    b.mx = m


LOW = [(1.42, .20), (1.38, -1.20), (.74, -1.92), (-.15, -1.92), (-.66, -1.68), (-.80, -.41), (-.66, .13), (-.24, .50), (.80, .50), (1.24, .36)]
HIGH = [(1.17, .02), (1.14, -1.12), (.64, -1.66), (-.13, -1.66), (-.60, -1.50), (-.78, -.41), (-.62, .02), (-.24, .13), (.80, .13), (1.06, .10)]


def turret():
    t = Part("Turret", RING)
    c = V((.28, -.70, 0))
    t.lathe([(.90, 1.96), (.90, 2.09), (.98, 2.12), (0, 2.13)], (RING.x, RING.y, 0), (0, 0, 1), PAINT, 36, cap=False)
    under = [((x - c.x) * .90 + c.x, (y - c.y) * .92 + c.y) for x, y in LOW]
    rev = lambda o, z: [(x, y, z) for x, y in reversed(o)]
    zt = 2.63
    t.loft([rev(under, 2.095), rev(LOW, 2.16), rev(LOW, 2.24), rev(HIGH, zt), rev([((x - c.x) * .985 + c.x, (y - c.y) * .985 + c.y) for x, y in HIGH], zt + .012)], PAINT)
    z = zt + .012
    # gun embrasure: a raised frame in the sloping front
    t.hexa([(-.10, .30, 2.18), (.66, .30, 2.18), (.66, .505, 2.18), (-.10, .505, 2.18), (-.10, -.10, z + .01), (.66, -.10, z + .01), (.66, .16, z + .01), (-.10, .16, z + .01)], PAINT, .012)
    # commander on the right: hatch ring of periscopes and a big lid; the gunner's plain round lid
    c = V((.55, -.88, z))
    t.lathe([(.38, -.02), (.37, .055), (.31, .075), (.31, .10), (.26, .135), (0, .145)], c, (0, 0, 1), PAINT, 24)
    for k in range(7):
        d = -100 + k * 33
        periscope(t, c + rot('Z', d) @ V((0, .41, -.01)), .19, .09, .10, -d)
    t.cyl(c + V((-.17, -.42, .06)), c + V((.17, -.42, .06)), .03, STEEL, 8)
    handle(t, c + V((-.10, .05, .14)), c + V((.10, .05, .14)), (0, 0, .04))
    c = V((-.22, -.92, z))
    t.lathe([(.29, -.02), (.29, .03), (.25, .04), (.25, .07), (.20, .09), (0, .095)], c, (0, 0, 1), PAINT, 22)
    t.cyl(c + V((-.15, -.30, .04)), c + V((.15, -.30, .04)), .028, STEEL, 8)
    for x, y, d in ((-.46, -.66, 90), (-.42, -.30, 60), (-.50, -1.10, 90)):
        periscope(t, (x, y, z - .01), .17, .08, .08, d)
    # integrated sight unit: an armoured box with two windows behind doors, open now
    t.span((-.57, -.52, z - .02), (.02, -.10, z + .31), PAINT, .018)
    for x0, x1 in ((-.54, -.30), (-.25, -.01)):
        t.span((x0, -.102, z + .045), (x1, -.092, z + .275), DARK)
        t.span((x0 + .02, -.094, z + .065), (x1 - .02, -.088, z + .255), GLASS)
    t.span((-.60, -.10, z + .295), (.05, -.04, z + .312), PAINT)
    # commander's back-up sight and the sight link on the roof's front
    t.span((.42, -.14, z - .01), (.60, -.34, z + .11), PAINT, .012)
    t.box((.51, -.134, z + .055), (.13, .010, .07), GLASS)
    # smoke dischargers at both front corners
    us.smoke(t, (.98, .31, 2.42), 1)
    us.smoke(t, (-.42, .27, 2.42), -1)
    # spent-case door, stowage rack round the back, three smoke-grenade boxes on the right rear
    for a, d in (((1.23, -1.22), 72), ((.98, -1.50), 45), ((.52, -1.80), 6)):
        t.box((a[0], a[1], 2.50), (.24, .12, .17), PAINT, .012, rot('Z', d) @ rot('X', -20))
        t.box((a[0], a[1], 2.595), (.25, .13, .018), PAINT, 0, rot('Z', d) @ rot('X', -20))
    rail = [(x * 1.0, y, 2.36) for x, y in ((.80, -1.96), (.30, -1.98), (-.16, -1.97), (-.60, -1.76))]
    for h in (0, .14):
        t.pipe([V(p) + V((0, 0, h)) for p in rail], .013, PAINT, 5)
    for p in rail:
        t.pipe([V(p) + V((0, .06, -.03)), V(p), V(p) + V((0, 0, .14)), V(p) + V((0, .10, .13))], .011, PAINT, 4)
    # a rolled tarpaulin and two packs lashed in it
    t.cyl((.70, -1.99 + .02, 2.52), (-.10, -1.98 + .02, 2.52), .095, CANVAS, 18)
    for x in (.5, .1):
        t.lathe([(.099, -.012), (.099, .012)], (x, -1.965, 2.52), (1, 0, 0), DARK, 18, cap=False)
    us.antenna(t, (1.08, -.62, z), 2.0)
    us.antenna(t, (.10, -1.52, z), 2.0)
    for x, y, d in ((1.02, -.02, 30), (-.50, -.05, 60), (.60, -1.52, 0), (-.45, -1.42, 0)):
        us.eye(t, (x, y, z - .005), d)
    # right side: stowage bin with its lid and straps
    t.hexa([(1.30, -.14, 2.22), (1.44, -.14, 2.22), (1.44, -1.02, 2.22), (1.30, -1.02, 2.22)][::-1] + [(1.14, -.14, 2.58), (1.27, -.14, 2.55), (1.27, -1.02, 2.55), (1.14, -1.02, 2.58)][::-1], PAINT, .012)
    for y in (-.32, -.84):
        t.box((1.375, y, 2.38), (.012, .05, .30), DARK, 0, rot('Y', -27))
    tow(t)
    return t


def tow(t):
    """The launcher: an armoured box for two missiles, hinged on the turret's left."""
    y0, y1 = -1.16, .16
    o = [(-.86, 2.12), (-.86, 2.60), (-.92, 2.665), (-1.20, 2.665), (-1.275, 2.58), (-1.275, 2.20), (-1.20, 2.11)]
    m = (-1.06, 2.39)
    t.loft([[(m[0] + (x - m[0]) * k, y, m[1] + (z - m[1]) * k) for x, z in o] for y, k in ((y0, .96), (y0 + .02, 1.0), (y1 - .02, 1.0), (y1, .96))], PAINT)
    for z in (2.265, 2.515):
        t.lathe([(.108, 0), (.108, .035), (.096, .035), (.092, .012), (0, .012)], (-1.065, y1 - .004, z), (0, 1, 0), PAINT, 18, cap=False)
        t.lathe([(.105, 0), (.105, .03), (.090, .03), (.086, .008), (0, .008)], (-1.065, y0 + .004, z), (0, -1, 0), PAINT, 18, cap=False)
        t.lathe([(.085, .009), (0, .014)], (-1.065, y0 + .004, z), (0, -1, 0), DARK, 18, cap=False)
        t.lathe([(.090, .013), (0, .020)], (-1.065, y1 - .004, z), (0, 1, 0), DARK, 18, cap=False)
    # hinge arm and the lift cylinder
    t.span((-.88, -.22, 2.20), (-.70, -.58, 2.52), PAINT, .02)
    t.cyl((-.83, .22, 2.30), (-.83, -.10, 2.30), .055, PAINT, 10)
    t.span((-.88, .02, 2.22), (-.72, .16, 2.38), PAINT, .012)
    for y in (-.10, -.95):
        t.span((-1.283, y - .02, 2.22), (-1.268, y + .02, 2.56), STEEL)
    t.bolts([(-1.06 + dx, y, 2.666) for dx in (-.11, .11) for y in (-.05, -.5, -1.0)], (0, 0, 1), .016, .010, STEEL)


def gun():
    g = Part("Gun", TRUNNION)
    x, z = TRUNNION.x, TRUNNION.z
    # rotor shield, the cone at the barrel's root, thin barrel with its long slotted brake
    g.cyl((x - .19, .26, z), (x + .19, .26, z), .165, PAINT, 18)
    g.lathe([(.165, .28), (.160, .44), (.075, .80), (.060, .82), (.036, .822)], (x, 0, z), (0, 1, 0), PAINT, 18, cap=False)
    barrel(g, [(.040, .80), (.034, 2.20), (.046, 2.21), (.046, 2.26), (.034, 2.27), (.042, 2.40), (.045, 2.55), (.040, 2.56)], x, z, GUN, 14, .0125)
    for k in range(5):
        y = 2.31 + k * .045
        r = .036 + .0085 * (k / 4)
        g.lathe([(r + .0015, y), (r + .0025, y + .016)], (x, 0, z), (0, 1, 0), DARK, 14, cap=False)
    g.cyl((x + .24, .30, z + .02), (x + .24, .56, z + .02), .022, GUN, 8)               # M240C beside it
    g.lathe([(.034, .54), (.034, .60), (.02, .60), (0, .57)], (x + .24, 0, z + .02), (0, 1, 0), DARK, 8, cap=False)
    g.box((x + .20, .30, z + .02), (.16, .10, .12), PAINT, .012)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, (0, 0, 1), .30, (180, 104, .02), "bar", .040, .03, grip=.06, rise=.085)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.95, -.004), (.90, -.022), (.52, -.055), (.46, -.040), (.40, -.030), (.36, .030), (.22, .045), (0, .05)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, .165, .08, face, .055, 24, 10), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .12, .08, [(.9, -.01), (.5, -.05), (.34, -.03), (.3, .03), (0, .04)], .025, 20, 8), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .17, 11, .62, .035), None), (shoe(.152, TRACK_W, True, True, .075), None), (turret(), None), (gun(), "Turret")] + openings()

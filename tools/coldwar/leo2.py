"""Leopard 2A4 as it stood with the Bundeswehr in 1988, from the makers' dimensioned four-view of the series tank
(November 1978: drawingdatabase.com, only looked at) and photographs of 2A4s; the 1985-on turret without the
cross-wind mast. Hull 7.67 m, 9.61 m with the gun, 3.70 m wide, 2.48 m to the turret roof; seven 700 mm wheels,
82 shoes 635 mm wide with a pitch of 184 mm; 120 mm L/44.
On the drawing (2000 px wide): y = (836.5 - px) / 140.8, z = (488 - py) / 140.8; plan x = (902 - py) / 140.8.
"""
import craft
import de
from craft import Part, Solid, cube, span, tube, extrude, bridge, rounded
from kit import *
from de import CAMO, LOOK, SIGN

NAME, SIZE = "leo2", 2048
RING = V((0, .572, 1.64))
TRUNNION = V((0, 1.45, 2.009))
MUZZLE = V((0, 5.79, 2.009))
WHEEL_R, WHEEL_Z = .345, .445
WHEEL_Y = [2.425, 1.573, .799, .025, -.820, -1.658, -2.51]
IDLER, SPROCKET = (3.31, .87, .275), (-3.105, .88, .270)
ROLLERS = [2.55, 1.15, -.42, -1.95]
TRACK_X, TRACK_W = 1.3925, .62
TEXTS = {"leo2_number.png": "321"}
SIGNS = {"leo2_cross.png": de.cross}
DECALS = [("leo2_cross.png", -2.06, 2.15, .30, .30, .9), ("leo2_number.png", .92, 2.145, .46, .22, .9)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=82, pitch=.184, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), IDLER] + [(y, 1.02, .085) for y in ROLLERS] + [SPROCKET], half=.050, sag=.010))
VIEW, VIEW_Z = 1.08, 1.25
GA, GB = V((0, 3.66, 1.375)), V((0, 1.62, 1.640))                    # the glacis from nose to roof
GD = (GB - GA).normalized()
GN = V((0, -GD.z, GD.y)) if GD.y < 0 else V((0, GD.z, -GD.y))
GN = GN if GN.z > 0 else -GN
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))
HATCH = GA + GD * 1.36 + V((.755, 0, 0))
HIP = 1.68                                                            # half width of the hull over the tracks
VIEWS = dict(eye=((.755, 2.24, 1.98), (.755, 3.3, 1.72), 80), eyed=((.755, 2.24, 1.98), (.755, 2.66, 1.38), 80), over=((2.4, 3.9, 3.0), (.6, 2.2, 1.6), 50), turret=((-3.0, 4.2, 4.0), (-.1, .6, 2.1), 46), turret_r=((3.4, 3.6, 3.8), (.2, .6, 2.1), 44),
             bustle=((3.0, -5.6, 3.7), (.1, -1.6, 2.0), 46), gear=((4.6, 1.2, 1.0), (1.4, .6, .8), 50), nose=((2.2, 6.4, 2.2), (.3, 3.4, 1.2), 40), stern=((-2.3, -6.6, 2.5), (0, -3.6, 1.2), 44), mant=((-1.9, 4.6, 2.7), (0, 2.0, 2.0), 40))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


def deck(y):
    """Height of the hull's roof at y: level under the turret, rising over the engine."""
    return 1.64 if y > -.75 else 1.64 + (-.75 - y) / 2.99 * .150


def body():
    b = Part("Body")
    # the whole hull drawn in the side view, pulled to its width, the track channels cut out of it
    prof = [(3.66, 1.375), (1.62, 1.64), (-.75, 1.64), (-3.74, 1.79), (-3.79, 1.755), (-3.70, 1.33), (-3.62, 1.26), (-3.50, .80), (-3.18, .56), (2.95, .52), (3.28, .68), (3.72, 1.045), (3.70, 1.33)]
    hull = extrude(prof, 'x', -HIP, HIP)
    hull.cut(extrude([(4.4, .2), (4.4, 1.30), (-3.60, 1.30), (-4.4, 1.245), (-4.4, .2)], 'x', 1.075, 2.4), extrude([(4.4, .2), (4.4, 1.30), (-3.60, 1.30), (-4.4, 1.245), (-4.4, .2)], 'x', -2.4, -1.075))
    for s in (-1, 1):                                                 # the nose's lower corners
        hull.slice((s * 1.075, 3.30, .88), (s * .55, .30, -.62))
    hull.bevel(.016).to(b, PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    nose(b)
    roof(b)
    tail(b)
    b.lathe([(1.10, 0), (1.10, .030), (1.02, .034)], (0, RING.y, 1.632), (0, 0, 1), DARK, 32)
    cut(b, HATCH, GN, .285, .05, .05)
    return b


def side(b, s):
    x = HIP
    # fender lip, then the heavy armour blocks of the front skirt, each hung on two swing arms
    b.span((x - .02, 3.30, 1.302), (1.735, -3.62, 1.325), PAINT)
    b.pipe([(1.725, 3.30, 1.345), (1.725, -3.60, 1.345)], .016, PAINT, 8)
    for y0, y1 in ((3.31, 2.67), (2.655, 2.075), (2.06, 1.47)):
        low = [(y0, .915), (y1, .915), (y1, 1.318), (y0, 1.318)]
        extrude(low, 'x', 1.735, 1.850).bevel(.014).to(b, PAINT)
        for y in (y0 - .07, y1 + .07):
            b.box((1.765, y, 1.345), (.07, .055, .06), PAINT, .012)
            b.pipe(round_path([V((1.765, y, 1.36)), V((1.745, y, 1.46)), V((1.70, y, 1.50)), V((1.66, y, 1.50))], .03, 1), .016, PAINT, 6)
        m = (y0 + y1) / 2
        b.pipe(round_path([V((1.80, m - .15, .92)), V((1.80, m - .12, .855)), V((1.80, m + .12, .855)), V((1.80, m + .15, .92))], .04, 2), .014, PAINT, 5)      # step
    extrude([(3.70, 1.05), (3.325, .915), (3.325, 1.318), (3.70, 1.298)], 'x', 1.735, 1.79).bevel(.012).to(b, PAINT)
    extrude([(1.455, .905), (1.25, .875), (1.25, 1.318), (1.455, 1.318)], 'x', 1.735, 1.790).bevel(.012).to(b, PAINT)
    # thin rear skirt with its wavy lower edge, in three sheets
    edge = [(1.24, .872), (.64, .82), (-.214, .905), (-1.068, .81), (-1.935, .905), (-2.34, .87), (-3.126, 1.075), (-3.64, 1.215)]

    def low(y):
        for (a, p), (c, q) in zip(edge, edge[1:]):
            if c <= y <= a:
                return p + (q - p) * (a - y) / (a - c)
    for y0, y1 in ((1.24, -.208), (-.220, -1.929), (-1.941, -3.64)):
        pts = [(y0, low(y0))] + [e for e in edge if y1 < e[0] < y0] + [(y1, low(y1))]
        extrude(pts + [(y1, 1.335), (y0, 1.335)], 'x', 1.742, 1.764).to(b, PAINT)
        for y in (y0 - .10, (y0 + y1) / 2, y1 + .10):
            b.box((1.752, y, 1.345), (.05, .10, .045), PAINT)
        b.bolts([(1.763, y, 1.345 + d) for y in (y0 - .10, (y0 + y1) / 2, y1 + .10) for d in (0,)], (1, 0, 0), .012, .010, STEEL)
    for y in (.64, -1.068):                                            # grab slots and the joining straps
        b.box((1.764, y, .885), (.006, .15, .042), DARK, 0)
    for y in (-.214, -1.935):
        b.pipe(round_path([V((1.768, y + .13, 1.00)), V((1.775, y + .07, .955)), V((1.775, y - .07, .955)), V((1.768, y - .13, 1.00))], .04, 3), .012, PAINT, 6)
        b.box((1.770, y, .985), (.014, .16, .030), PAINT, 0)
    # hull side over the fender: louvred cooling slot, stowage lid with hinges and catches
    c = V((x + .001, -1.01, 1.49))
    b.box(c, (.006, .27, .20), DARK, 0)
    for k in range(9):
        b.box(c + V((.006, -.120 + k * .030, 0)), (.016, .011, .20), PAINT, 0, rot('Z', 25))
    craft.lid(b, (x, -2.06, 1.545), (1, 0, 0), (0, 0, 1), .90, .235, .04, .016)
    for y in (-1.76, -2.36):
        b.box((x + .020, y, 1.43), (.03, .06, .035), STEEL, 0)
        b.box((x + .018, y, 1.63), (.025, .10, .045), PAINT, .010)
    b.lathe([(.040, 0), (.040, .015), (.026, .018), (.022, .006), (0, .006)], (x, -.05, 1.46), (1, 0, 0), PAINT, 14, cap=False)
    b.box((x + .022, .62, 1.395), (.05, .15, .11), PAINT, .012)
    b.lathe([(.040, 0), (.034, .016), (0, .02)], (x + .047, .62, 1.395), (1, 0, 0), STEEL, 12, cap=False)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        ya, za = y + .36, .63
        arm(b, y, WHEEL_Z, ya, za, 1.04, 1.16, .095)
        b.lathe([(.155, 0), (.155, .035), (.06, .055), (0, .055)], (1.075, ya, za), (1, 0, 0), PAINT, 10, cap=False)        # torsion bar cover
        if k in (0, 1, 2, 5, 6):                                       # rotary damper on the hull
            b.lathe([(.12, 0), (.12, .055), (0, .062)], (1.075, y + .02, .80), (1, 0, 0), PAINT, 10, cap=False)
            b.cyl((1.13, y + .02, .80), (1.13, y + .02, .50), .026, STEEL, 8)
    for y in ROLLERS:
        b.cyl((1.06, y, 1.02), (1.20, y, 1.02), .035, PAINT, 8)
        b.lathe([(.035, 0), (.083, 0), (.083, .09), (0, .10)], (1.17, y, 1.02), (1, 0, 0), RUBBER, 10, cap=False)
    tube((1.05, SPROCKET[0], SPROCKET[1]), (1.24, SPROCKET[0], SPROCKET[1]), .225, 16).to(b, PAINT)
    extrude([(IDLER[0] - .55, .78), (IDLER[0] + .10, .79), (IDLER[0] + .10, .95), (IDLER[0] - .50, .97)], 'x', 1.06, 1.17).to(b, PAINT)


def nose(b):
    w = 1.075
    fl = V((0, .02, -1)).normalized()
    # the two fender tips: a folded box over the idler, grousers racked on top
    def tip(s):
        t = extrude([(3.60, 1.140), (3.83, 1.140), (3.835, 1.165), (3.70, 1.305), (3.25, 1.335), (3.25, 1.30), (3.60, 1.27)], 'x', 1.085, 1.735)
        t.bevel(.010).to(b, PAINT)
        b.hexa([(1.10, 3.800, .90), (1.72, 3.800, .90), (1.72, 3.815, .90), (1.10, 3.815, .90), (1.10, 3.815, 1.145), (1.72, 3.815, 1.145), (1.72, 3.830, 1.145), (1.10, 3.830, 1.145)], RUBBER)
        for j in range(3):
            for k in range(2):
                de.grouser(b, (1.20 + j * .165, 3.33 + k * .165, 1.347 - k * .012), (0, .07, 1), (0, 1, 0), .125)
        b.pipe(round_path([V((1.12, 3.255, 1.34)), V((1.12, 3.255, 1.385)), V((1.64, 3.255, 1.385)), V((1.64, 3.255, 1.34))], .03, 1), .011, PAINT, 5)
        # side lamp and mirror
        b.lathe([(.040, 0), (.040, .05), (.045, .055), (.045, .10), (.030, .125), (0, .13)], (1.64, 3.60, 1.305), (0, 0, 1), PAINT, 12, cap=False)
        b.box((1.64, 3.642, 1.38), (.05, .012, .035), LAMP, 0)
        de.mirror(b, (1.66, 3.20, 1.34), .46, 1)
        # head lamp on the nose, the tow shackle under it
        de.lamp(b, (.90, 3.80, 1.275), .090, .12)
        b.box((.90, 3.70, 1.35), (.07, .10, .05), PAINT, .010)
        b.box((.70, 3.745, 1.10), (.16, .07, .10), PAINT, .014)
        b.pipe(round_path([V((.63, 3.775, 1.11)), V((.63, 3.81, .99)), V((.77, 3.81, .99)), V((.77, 3.775, 1.11))], .05, 4), .020, STEEL, 8)
        for k in range(3):
            de.grouser(b, (.42 + k * .145, 3.718, 1.285), (0, 1, .02), (0, 0, 1), .11)
        de.grouser(b, (.42, 3.722, 1.155), (0, 1, .02), (0, 0, 1), .11)
    b.both(tip)
    # five spare shoes in the middle of the nose in their rack
    for x in (-.165, .165):
        for z in (1.10, 1.285):
            s = cube((x, 3.755, z), (.285, .085, .155)).taper(lambda c: c.y > 3.76, (.80, 1, .62), (x, 3.755, z))
            s.bevel(.012).to(b, RUBBER)
            b.box((x, 3.725, z), (.30, .035, .172), STEEL, 0)
    for z in (1.105, 1.285):
        b.box((0, 3.755, z), (.055, .11, .13), STEEL, .012)
    for x in (-.345, .345):
        b.box((x, 3.735, 1.195), (.045, .06, .37), PAINT, .010)
        b.bolts([(x, 3.765, z) for z in (1.06, 1.195, 1.33)], (0, 1, 0), .016, .014, STEEL)
    # bolted access panel on the glacis, eye in its middle, drain flaps on the lower plate
    craft.lid(b, glacis(0, .40), GN, GD, 1.24, .46, .05, .016)
    b.bolts([glacis(x, t, .016) for x in (-.56, -.28, 0, .28, .56) for t in (.21, .59)] + [glacis(x, .40, .016) for x in (-.57, .57)], GN, .012, .009, STEEL)
    for x in (0,):
        b.pipe(round_path([glacis(x - .05, .40, .01), glacis(x - .05, .40, .09), glacis(x + .05, .40, .09), glacis(x + .05, .40, .01)], .04, 3), .017, PAINT, 6)
    n = V((0, .64, -.77))
    for x in (-.74, 0, .74):
        b.lathe([(.05, 0), (.038, .03), (0, .03)], V((x, 3.49, .855)), n, PAINT, 12, cap=False)


def roof(b):
    # driver: three periscopes round his hatch, the raised strip that keeps water off the turret ring
    for x, t, d in ((.755, 1.00, 0), (.455, 1.10, -38), (1.055, 1.10, 38)):
        b.mx = frame(glacis(x, t), GN) @ Matrix.Rotation(math.pi, 4, 'Z') if GD.y < 0 else frame(glacis(x, t), GN)
        b.mx = Matrix.Translation(glacis(x, t)) @ GR.to_4x4()
        periscope(b, (0, 0, -.004), .21, .11, .085, d)
        b.mx = Matrix.Identity(4)
    b.pipe([(math.sin(math.radians(a)) * 1.20, RING.y + math.cos(math.radians(a)) * 1.20, 1.652) for a in range(-62, 63, 9)], .022, PAINT, 5)
    for s in (-1, 1):
        for y, l in ((1.30, .62), (-.25, .62)):                        # bolted plates left and right of the ring
            craft.lid(b, (s * 1.40, y, 1.639), (0, 0, 1), (0, 1, 0), .40, l, .07, .012)
            b.bolts([(s * 1.40 + dx, y + dy, 1.651) for dx in (-.16, .16) for dy in (-.26, 0, .26)], (0, 0, 1), .011, .008, STEEL)
    # the engine deck: everything on it follows its slope
    def on(x, y, h=0.0):
        return V((x, y, deck(y) + h))
    n = V((0, .0501, 1)).normalized()
    u = V((0, 1, -.0501)).normalized()
    R = Matrix((V((1, 0, 0)), u, n)).transposed()
    big = extrude(rounded(2.30, 1.52, .16, 4), 'z', -.02, .022).turn(Matrix.Translation(on(0, -2.96)) @ R.to_4x4())
    wells = [tube(on(x, -3.05, -.06), on(x, -3.05, .2), .475, 32) for x in (-.55, .55)]
    big.cut(*wells, mat=DARK).bevel(.010, 1).to(b, PAINT)
    for x in (-.55, .55):                                              # the two round cooling grilles: rings and bars over the fans
        c = on(x, -3.05)
        b.lathe([(.505, .018), (.505, .044), (.470, .050), (.462, .020)], c, n, PAINT, 36, cap=False)
        b.lathe([(.47, .004), (0, .005)], c, n, DARK, 28, cap=False)
        for k, r in enumerate((.10, .195, .29, .385)):
            b.lathe([(r + .014, .024), (r + .012, .036), (r - .012, .036), (r - .014, .024)], c, n, STEEL, (12, 18, 22, 26)[k], cap=False)
        for k in range(12):
            a = math.tau * k / 12
            d = R @ V((math.cos(a), math.sin(a), 0))
            b.box(c + n * .026 + d * .265, (.42, .016, .014), STEEL, 0, R @ rot('Z', math.degrees(a)))
        b.lathe([(.05, .02), (.05, .044), (0, .048)], c, n, PAINT, 12, cap=False)
    # two flat air-intake drums under the bustle's sides, fillers, the crew's gun cleaning rods and tools
    for x in (-1.10, 1.10):
        b.lathe([(.27, 0), (.27, .050), (.285, .055), (.285, .075), (.26, .090), (.17, .096), (0, .096)], on(x, -1.55), n, PAINT, 28, cap=False)
        b.lathe([(.272, .006), (.272, .046)], on(x, -1.55), n, DARK, 28, cap=False)
    for x, y in ((-.62, -1.20), (.62, -1.20), (-.50, -1.95), (.50, -1.95)):
        b.lathe([(.115, 0), (.115, .018), (.095, .030), (0, .034)], on(x, y), n, PAINT, 18, cap=False)
        b.box(on(x, y, .036), (.13, .03, .018), PAINT, 0, R)
    b.both(lambda s: craft.lid(b, on(1.38, -2.10), n, u, .44, 1.20, .05, .014))
    b.both(lambda s: [b.box(on(1.38, y, .024), (.12, .07, .022), PAINT, 0, R) for y in (-1.62, -2.58)])
    # tow cables down both edges, clamped, their eyes forward
    def cable(s):
        p = [on(1.50, -.72, .035), on(1.52, -1.3, .035), on(1.50, -2.2, .035), on(1.40, -2.9, .035), on(1.26, -3.55, .04), V((1.18, -3.80, 1.80)), V((1.12, -3.91, 1.66)), V((1.06, -3.90, 1.42)), V((.98, -3.80, 1.16)), V((.94, -3.72, 1.02))]
        b.pipe(round_path(p, .16, 2), .020, STEEL, 6)
        b.lathe([(.036, -.016), (.062, -.016), (.062, .016), (.036, .016), (.036, -.016)], on(1.50, -.66, .035), n, STEEL, 14, cap=False)
        for y in (-1.3, -2.2, -2.9):
            x = 1.52 if y > -1.5 else 1.50 if y > -2.5 else 1.40
            b.box(on(x, y, .030), (.09, .035, .055), PAINT, .010)
    b.both(cable)
    # handrail round the grille panel; shovels on the left, crowbar on the right
    de.rail(b, [on(1.20, -2.34, .01), on(1.20, -2.34, .075), on(1.20, -3.66, .075), on(-1.20, -3.66, .075), on(-1.20, -2.34, .075), on(-1.20, -2.34, .01)], .014, [on(x, -3.66, .035) for x in (-1.0, 0, 1.0)])
    for k in (0, 1):
        a = on(-1.36 - k * .14, -2.78 - k * .12, .035)
        b.cyl(a, a + u * -.72, .017, WOOD, 8)
        bridge([[a + u * .0 + R @ V((w * t, l, h * (1 - t * t))) for t in (-1, -.5, 0, .5, 1)] + [a + R @ V((w * t, l, h * (1 - t * t) - .006)) for t in (1, .5, 0, -.5, -1)] for l, w, h in ((.0, .03, .012), (.05, .10, .014), (.20, .10, .010), (.27, .05, .004))]).to(b, STEEL)
        b.box(a + u * -.40, (.06, .03, .05), PAINT, 0, R)
    b.cyl(on(1.55, -2.75, .03), on(1.55, -3.55, .03), .014, STEEL, 8)


def tail(b):
    # the exhaust grille across the whole back: a frame with real slats over the dark
    z0, z1 = 1.345, 1.742

    def y(z):
        return -3.70 - (z - 1.33) / .425 * .09
    d = V((0, -(1.755 - 1.33) * .2118, .425)).normalized()
    b.hexa([(-1.60, y(z0) - .004, z0), (1.60, y(z0) - .004, z0), (1.60, y(z0) + .004, z0), (-1.60, y(z0) + .004, z0), (-1.60, y(z1) - .004, z1), (1.60, y(z1) - .004, z1), (1.60, y(z1) + .004, z1), (-1.60, y(z1) + .004, z1)], DARK)
    for k in range(13):
        z = z0 + .014 + k * (z1 - z0 - .025) / 12
        b.hexa([(-1.60, y(z) - .046, z - .020), (1.60, y(z) - .046, z - .020), (1.60, y(z) - .002, z - .004), (-1.60, y(z) - .002, z - .004),
                (-1.60, y(z) - .046, z - .010), (1.60, y(z) - .046, z - .010), (1.60, y(z) - .002, z + .006), (-1.60, y(z) - .002, z + .006)], PAINT)
    for x in (-1.635, -.54, .54, 1.635):
        w = .035 if abs(x) > 1 else .012
        b.hexa([(x - w, y(z0) - .052, z0 - .02), (x + w, y(z0) - .052, z0 - .02), (x + w, y(z0) + .01, z0 - .02), (x - w, y(z0) + .01, z0 - .02), (x - w, y(z1) - .052, z1 + .015), (x + w, y(z1) - .052, z1 + .015), (x + w, y(z1) + .01, z1 + .015), (x - w, y(z1) + .01, z1 + .015)], PAINT)
    b.span((-1.67, y(1.335) - .052, 1.318), (1.67, y(1.335) + .03, 1.342), PAINT)
    b.span((-1.67, y(1.75) - .052, 1.745), (1.67, y(1.75) + .03, 1.770), PAINT)
    # under it: round exhaust outlets, towing hitch, lifting hooks, two drain grilles
    def half(s):
        m = Matrix.Translation((.87, -3.60, 1.15)) @ Matrix.Rotation(math.radians(8), 4, 'X')
        b.mx = (MIRROR if s < 0 else Matrix.Identity(4)) @ m
        b.lathe([(.165, 0), (.165, .07), (.150, .085), (.135, .085), (.130, .03), (0, .03)], (0, 0, 0), (0, -1, 0), PAINT, 20, cap=False)
        b.lathe([(.130, .032), (0, .034)], (0, 0, 0), (0, -1, 0), DARK, 20, cap=False)
        for z in (-.08, -.04, 0, .04, .08):
            w = math.sqrt(.131 ** 2 - z * z)
            b.box((0, -.06, z), (2 * w, .026, .012), PAINT, 0, rot('X', 35))
        b.mx = MIRROR if s < 0 else Matrix.Identity(4)
        b.lathe([(.092, -.02), (.092, .012), (.082, .018), (.080, .006)], (.56, -3.523, .90), (0, -1, -.25), PAINT, 14, cap=False)
        b.lathe([(.082, .010), (0, .011)], (.56, -3.523, .90), (0, -1, -.25), DARK, 14, cap=False)
        b.box((.93, -3.60, .93), (.14, .16, .16), PAINT, .018)
        b.pipe(round_path([V((.88, -3.66, .96)), V((.88, -3.79, .95)), V((.98, -3.79, .95)), V((.98, -3.66, .96))], .05, 4), .026, STEEL, 8)
        # lamp cluster on the fender's back, mud flap in two halves
        extrude([(-3.60, 1.315), (-3.735, 1.315), (-3.715, 1.18), (-3.60, 1.18)], 'x', 1.10, 1.70).bevel(.010, 1).to(b, PAINT)
        b.box((1.24, -3.732, 1.25), (.19, .012, .065), LAMP, 0)
        b.lathe([(.052, 0), (.050, .012), (.040, .012), (0, .014)], (1.42, -3.722, 1.25), (0, -1, -.1), PAINT, 14, cap=False)
        b.box((1.57, -3.730, 1.25), (.10, .012, .05), GLASS, 0)
        extrude([(-3.735, 1.18), (-3.715, 1.18), (-3.690, .62), (-3.710, .62)], 'x', 1.095, 1.725).to(b, RUBBER)
        b.box((1.41, -3.738, 1.06), (.60, .012, .05), PAINT, 0)
    b.both(half)
    b.box((0, -3.56, .98), (.26, .16, .26), PAINT, .02)
    tube((0, -3.60, .96), (0, -3.80, .96), .060, 14).bevel(.012, 1).to(b, STEEL)
    b.lathe([(.030, -.05), (.030, .05)], (0, -3.83, .96), (0, 0, 1), STEEL, 10)
    tube((0, -3.70, 1.20), (0, -3.74, 1.20), .145, 24).bevel(.010, 1).to(b, PAINT)                 # the infantry telephone's round cover
    b.both(lambda s: craft.lid(b, (.41, -3.625, 1.17), (0, -1, .16), (0, 0, 1), .44, .25, .03, .014))


# the turret's outline in plan, right front corner first
PLAN = [(.50, 2.11), (1.288, 1.543), (1.322, -.478), (1.166, -1.83), (.826, -2.49), (-.785, -2.49), (-1.143, -1.842), (-1.219, -.408), (-1.160, 1.63), (-.48, 2.11)]


def roof_z(y):
    return 2.441 if y < .478 else 2.441 - (y - .478) * .1205


def turret():
    t = Part("Turret", RING)
    s = extrude(PLAN, 'z', 1.655, 2.60)
    # the roof: level behind, falling to the front, falling a little at the back; the shoulders cut off; the bustle's floor
    s.slice((0, 0, 2.441), (0, 0, 1)).slice((0, .478, 2.441), (0, .1205, 1)).slice((0, -1.84, 2.441), (0, -.072, 1))
    s.slice((0, -2.49, 2.39), (0, -1, -.185))
    shoulder(s, 1)
    shoulder(s, -1)
    s.cut(extrude([(.12, 1.4), (-.81, 1.833), (-3.2, 1.833), (-3.2, 1.0), (.12, 1.0)], 'x', -2, 2))
    # the gun's opening between the cheeks, and the sight's recess in the right cheek
    s.cut(cube((0, 1.90, 1.95), (.985, 1.10, 1.2)), mat=DARK)
    u = V((.787, -.567, 0)).normalized()                                  # along the right cheek
    n = V((.567, .787, 0)).normalized()
    c = V((.50, 2.11, 0)) + u * .36
    R = Matrix((u, n, V((0, 0, 1)))).transposed()
    s.cut(cube(c + n * -.10 + V((0, 0, 2.20)), (.44, .62, .245), R), mat=PAINT)
    s.bevel(.014).to(t, PAINT)
    sight(t, c, u, n, R)
    under(t)
    roof_gear(t)
    sides(t)
    bustle(t)
    return t


def shoulder(s, k):
    """Cut the long flat off the roof's edge: from nothing at y -.4 to a hand's breadth at the front."""
    a, b, c = (V((k * 1.318, -.44, 2.441)), V((k * 1.020 if k > 0 else -.889, 1.70, roof_z(1.70))), V((k * 1.288 if k > 0 else -1.162, 1.56, 2.246)))
    n = (b - a).cross(c - a).normalized()
    if n.z < 0:
        n = -n
    # the knife would go on through the back of the roof, so it only works on a wedge in front
    w = extrude([(k * .2, -.44), (k * 2.2, -.44), (k * 2.2, 2.6), (k * .2, 2.6)], 'z', 1.9, 3.0)
    w.slice(a, -n)
    s.cut(w)


def sight(t, c, u, n, R):
    """EMES 15: two windows deep in the recess, its armoured lid standing open on the roof."""
    m = c + n * -.395 + V((0, 0, 2.20))
    for d, w in ((-.10, .165), (.10, .165)):
        t.box(m + u * d + n * .006, (w, .010, .17), GLASS, 0, R)
    t.box(m + n * .010, (.022, .016, .20), PAINT, 0, R)
    for z in (-.108, .108):
        t.box(m + n * .010 + V((0, 0, z)), (.42, .020, .022), PAINT, 0, R)
    e = c + n * -.27
    z = roof_z(1.55)
    slope = rot('X', -6.9) @ R
    extrude(rounded(.56, .50, .05), 'z', -.012, .030).turn(Matrix.Translation(e + V((0, -.02, z + .004))) @ slope.to_4x4()).bevel(.010, 1).to(t, PAINT)
    extrude(rounded(.46, .36, .04), 'z', .028, .046).turn(Matrix.Translation(e + V((0, -.02, z + .004))) @ slope.to_4x4()).bevel(.008, 1).to(t, PAINT)
    for d in (-.21, .21):
        t.box(e + u * d + n * -.24 + V((0, 0, z + .030)), (.07, .07, .045), PAINT, .010, slope)
    # its door, swung back flat against the cheek
    t.box(c + u * .36 + n * .018 + V((0, 0, 2.165)), (.24, .018, .24), PAINT, 0, R)
    for z in (2.10, 2.23):
        t.cyl(c + u * .235 + n * .020 + V((0, 0, z - .025)), c + u * .235 + n * .020 + V((0, 0, z + .025)), .013, PAINT, 6)


def under(t):
    t.lathe([(1.06, 0), (1.06, .020), (1.00, .022)], (0, RING.y, 1.640), (0, 0, 1), DARK, 40)
    t.lathe([(.98, 0), (.98, .05)], (0, RING.y, 1.632), (0, 0, 1), PAINT, 40, cap=False)


def star_lid(t, c, r):
    """A hatch lid with its pressed five-armed star."""
    c = V(c)
    t.lathe([(r, 0), (r, .022), (r - .012, .032), (0, .034)], c, (0, 0, 1), PAINT, 24, cap=False)
    for k in range(6):
        a = math.tau * k / 6 + .2
        d = V((math.cos(a), math.sin(a), 0))
        t.pipe([c + d * r * .16 + V((0, 0, .034)), c + d * r * .72 + V((0, 0, .034))], .019, PAINT, 4)
    t.lathe([(.05, 0), (.045, .022), (0, .025)], c + V((0, 0, .032)), (0, 0, 1), PAINT, 12, cap=False)


def roof_gear(t):
    z = 2.441
    # commander's cupola, right: an eight-sided armoured skirt, six vision blocks, a broad ring, the lid
    c = V((.621, -.044, z))
    o = [(c.x + math.cos(math.radians(22.5 + 45 * k)) * .50, c.y + math.sin(math.radians(22.5 + 45 * k)) * .50) for k in range(8)]
    base = extrude(o, 'z', z - .01, z + .125).taper(lambda q: q.z > z + .06, (.80, .80, 1), (c.x, c.y, z))
    base.bevel(.010, 1).to(t, PAINT)
    t.lathe([(.375, .12), (.375, .150)], c, (0, 0, 1), PAINT, 32, cap=False)
    for k in range(8):
        d = 45 * k
        r = rot('Z', -d)
        q = c + r @ V((0, .405, .095))
        t.box(q, (.235, .07, .088), PAINT, .010, r @ rot('X', -8))
        t.box(q + r @ V((0, .037, .004)), (.185, .008, .058), GLASS, 0, r @ rot('X', -8))
    t.lathe([(.36, .145), (.445, .145), (.450, .150), (.450, .172), (.440, .180), (.325, .182), (.318, .172)], c, (0, 0, 1), PAINT, 30, cap=False)
    star_lid(t, c + V((0, 0, .165)), .318)
    t.box(c + V((.05, -.40, .20)), (.17, .10, .045), PAINT, .012)
    # loader's hatch, left: a low ring on studs with the MG3 on its skate rail
    c = V((-.524, -.054, z))
    t.lathe([(.395, -.01), (.395, .014), (.35, .018), (.35, .085), (.340, .085)], c, (0, 0, 1), PAINT, 28, cap=False)
    for k in range(12):
        a = math.tau * k / 12
        t.cyl(c + V((math.cos(a) * .372, math.sin(a) * .372, .01)), c + V((math.cos(a) * .372, math.sin(a) * .372, .085)), .012, PAINT, 4)
    t.lathe([(.335, .085), (.392, .085), (.396, .090), (.396, .106), (.388, .112), (.272, .114), (.268, .100)], c, (0, 0, 1), PAINT, 28, cap=False)
    star_lid(t, c + V((0, 0, .096)), .270)
    t.box(c + V((.02, -.36, .135)), (.20, .12, .05), PAINT, .012)
    mg3(t, c + V((-.06, .39, .115)))
    # PERI R17: the commander's panoramic sight in its armoured head, window forward
    c = V((.854, .47, z))
    t.lathe([(.185, -.02), (.185, .030), (.165, .045), (.150, .050)], c, (0, 0, 1), PAINT, 26, cap=False)
    h = extrude(rounded(.255, .27, .045, 3), 'z', z + .04, z + .275).turn(Matrix.Translation((c.x, c.y, 0)))
    h.cut(cube((c.x, c.y + .135, z + .165), (.150, .05, .165)), mat=DARK)
    h.bevel(.008, 1).to(t, PAINT)
    t.box((c.x, c.y + .116, z + .165), (.146, .008, .160), GLASS, 0)
    # fixed periscopes of the gunner and the loader, on the falling front of the roof
    for x, y, d in ((.60, .86, 0), (-.72, .72, 12)):
        t.mx = Matrix.Translation((x, y, roof_z(y))) @ Matrix.Rotation(math.radians(-6.9), 4, 'X')
        t.box((0, 0, .004), (.26, .20, .016), PAINT, 0, rot('Z', -d))
        periscope(t, (0, 0, .008), .19, .10, .095, d)
        t.mx = Matrix.Identity(4)
    # vane sight in the middle, lifting eyes, the two bolted plates behind the hatches
    t.box((0, 1.20, roof_z(1.20) + .025), (.05, .20, .06), PAINT, .012)
    for x, y, d in ((1.10, .02, 80), (-1.02, .10, 100), (.86, -1.02, 90), (-1.02, -1.0, 90)):
        t.mx = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(d), 4, 'Z')
        y_ = .0
        h = z if y < .478 else roof_z(y)
        extrude([(-.10, h - .02), (.10, h - .02), (.045, h + .135), (-.045, h + .135)], 'y', -.022, .022).cut(tube((0, -.1, h + .07), (0, .1, h + .07), .035, 8)).bevel(.010, 1).to(t, PAINT)
        t.mx = Matrix.Identity(4)
    p = extrude([(-.13, -.90), (-.13, -1.80), (-1.10, -1.80), (-1.16, -.52), (-1.05, -.50)][::-1], 'z', z - .01, z + .014)
    p.bevel(.006, 1).to(t, PAINT)
    t.bolts([(x, y, z + .014) for x, y in ((-.20, -1.0), (-.20, -1.35), (-.20, -1.73), (-.55, -1.73), (-.9, -1.73), (-1.05, -1.4), (-1.08, -1.05), (-1.10, -.66), (-.75, -.72), (-.45, -.84))], (0, 0, 1), .012, .009, STEEL)
    t.box((-.32, -.98, z + .024), (.035, .17, .022), PAINT, 0, rot('Z', 12))
    p = extrude([(1.14, -.52), (1.05, -1.80), (.56, -1.80), (.56, -.62)][::-1], 'z', z - .01, z + .014)
    p.bevel(.006, 1).to(t, PAINT)
    t.bolts([(x, y, z + .014) for x, y in ((.62, -.70), (.62, -1.05), (.62, -1.4), (.62, -1.73), (.82, -1.73), (.99, -1.73), (1.04, -1.35), (1.08, -.95), (1.08, -.60))], (0, 0, 1), .012, .009, STEEL)
    craft.lid(t, (.80, -1.42, z + .013), (0, 0, 1), (0, 1, 0), .24, .28, .03, .012)
    t.pipe(round_path([V((.80, -1.48, z + .02)), V((.80, -1.48, z + .06)), V((.80, -1.36, z + .06)), V((.80, -1.36, z + .02))], .02, 2), .009, STEEL, 6)
    # where the older tanks had the cross-wind mast: a flat cap; two aerials
    t.lathe([(.09, 0), (.09, .025), (.07, .035), (0, .037)], (0, -1.52, z - .002), (0, 0, 1), PAINT, 18, cap=False)
    for x in (1.0, -.98):
        t.lathe([(.055, 0), (.055, .03), (.035, .04), (.035, .09), (.022, .11), (.026, .14), (.016, .20), (.007, .24)], (x, -1.96, 2.425), (0, 0, 1), DARK, 7)
        t.cyl((x, -1.96, 2.65), (x, -2.02, 4.45), .006, DARK, 4)


def mg3(t, c):
    """The loader's 7.62 mm MG3 on its skate mount, looking ahead."""
    t.lathe([(.035, 0), (.035, .10), (.022, .11), (.022, .16)], c, (0, 0, 1), PAINT, 10)
    g = c + V((0, .0, .20))
    span(g + V((-.035, -.40, -.045)), g + V((.035, .14, .050))).bevel(.010, 1).to(t, GUN)
    t.lathe([(.033, .13), (.033, .70), (.024, .71), (.020, .76), (.030, .80), (.034, .86), (.022, .86), (.018, .80), (0, .80)], g, (0, 1, 0), GUN, 12, cap=False)
    for k in range(6):
        for a in (-.6, .6, math.pi - .6, math.pi + .6):
            d = V((math.cos(a), 0, math.sin(a)))
            t.box(g + V((0, .20 + k * .085, 0)) + d * .0325, (.006, .045, .020), DARK, 0, rot('Y', -math.degrees(a)))
    cube(g + V((0, -.52, -.005)), (.045, .24, .085)).taper(lambda q: q.y < g.y - .5, (1, 1, 1.35), g + V((0, -.5, .02))).bevel(.012, 1).to(t, GUN)
    t.pipe([g + V((0, -.28, -.04)), g + V((0, -.32, -.13))], .017, GUN, 6)
    t.box(g + V((-.14, .0, -.06)), (.16, .22, .17), PAINT, .012)
    t.box(g + V((-.06, .02, .03)), (.06, .07, .02), STEEL, 0)
    t.box(g + V((0, .66, .045)), (.008, .02, .04), GUN, 0)


def sides(t):
    # grab rails on cheeks and flanks
    for a, c in (((.66, 2.02), (1.10, 1.70)), ((-.62, 2.02), (-1.00, 1.755))):
        a, c = V((*a, 1.90)), V((*c, 1.90))
        o = V((.567, .787, 0)) if a.x > 0 else V((-.58, .81, 0))
        o = o.normalized()
        de.rail(t, [a + o * .005, a + o * .075, c + o * .075, c + o * .005], .014)
    for s, x in ((1, 1.30), (-1, -1.175)):
        de.rail(t, [(x, 1.38, 1.975), (x + s * .075, 1.38, 1.975), (x + s * .085, .25, 1.975), (x + s * .01, .25, 1.975)], .014)
    # ammunition port in the left flank: lid, hinges
    n = V((-1, -.029, 0))
    craft.lid(t, (-1.197, -.10, 1.915), n, (0, 0, 1), .36, .27, .035, .018)
    for z in (1.83, 2.00):
        t.cyl((-1.212, .10, z - .035), (-1.212, .10, z + .035), .018, PAINT, 8)
    # eight smoke dischargers a side in two staggered rows, the lower one behind its guard rail
    def bank(s):
        ang = math.atan2(1.322 - 1.166, 1.352) if s > 0 else math.atan2(1.219 - 1.143, 1.434)
        x0, y0 = (1.322, -.478) if s > 0 else (1.219, -.408)

        def wall(y):
            return x0 - (y0 - y) * math.tan(ang)
        for row, (ya, z) in enumerate(((-.66, 1.98), (-1.13, 2.24))):
            for k in range(4):
                y = ya - k * .215
                x = wall(y) + .115
                de.discharger(t, (x, y, z), V((.50, .62, .60)) if k < 2 else V((.72, .40, .58)))
                t.box((wall(y) + .045, y - .045, z - .055), (.13, .055, .05), PAINT, .010, rot('Z', 0))
            y = (ya - .32)
            t.box((wall(y) + .04, y, z - .10), (.10, .86, .022), PAINT, 0, rot('Z', -math.degrees(ang)))
        p = [V((wall(-.53) + .01, -.53, 1.88)), V((wall(-.53) + .22, -.53, 1.86)), V((wall(-.53) + .24, -.53, 2.09)), V((wall(-1.50) + .24, -1.50, 2.09)), V((wall(-1.50) + .22, -1.50, 1.86)), V((wall(-1.50) + .01, -1.50, 1.88))]
        t.pipe(round_path(p, .05, 3), .013, PAINT, 5)
    t.both(bank)
    # tall blank plates on the bustle's slanting corners
    for a, c in (((1.166, -1.83), (.826, -2.47)), ((-1.143, -1.842), (-.785, -2.47))):
        a, c = V((*a, 0)), V((*c, 0))
        d = (c - a).normalized()
        n = V((-d.y, d.x, 0))
        n = n if n.x * a.x > 0 else -n
        craft.lid(t, a.lerp(c, .40) + V((0, 0, 2.14)), n, (0, 0, 1), .22, .42, .04, .012)


def bustle(t):
    # the open rack across the back: net and tarpaulin under straps on the right, a bin on the left
    z = 2.415
    craft.cloth(t, (.60, -2.13, z + .02), (.60, .50, .20), .055, .09, 2, CANVAS, .40)
    craft.cloth(t, (.10, -2.13, z + .02), (.40, .48, .17), .040, .16, 5, CANVAS, .40)
    for x in (.45, .75, .10):
        t.pipe(round_path([V((x, -1.84, z)), V((x, -1.90, z + .135)), V((x, -2.36, z + .125)), V((x, -2.47, z - .02))], .07, 3), .012, DARK, 5)
    craft.lid(t, (-.44, -2.14, 2.412), (0, -.072, 1), (0, 1, 0), .62, .56, .03, .020)
    # on the back plate: louvred box right, stowage box and wire drum left
    n = V((0, -1, -.185)).normalized()

    def at(x, zz, h=0.0):
        return V((x, -2.49 + (2.39 - zz) * .185, zz)) + n * h
    R = rot('X', math.degrees(math.atan2(.185, 1)))
    cube(at(.40, 2.14, .055), (.86, .13, .40), R).bevel(.014).to(t, PAINT)
    t.box(at(.40, 2.14, .121), (.74, .006, .31), DARK, 0, R)
    for k in range(18):
        t.box(at(.055 + k * .0406, 2.14, .128), (.018, .014, .31), PAINT, 0, R @ rot('Z', 25))
    for x in (.10, .70):
        for zz in (1.945, 2.335):
            t.box(at(x, zz, .10), (.05, .07, .05), STEEL, 0, R)
    cube(at(-.47, 2.02, .10), (.64, .20, .26), R).bevel(.016).to(t, PAINT)
    t.box(at(-.47, 2.105, .105), (.66, .215, .018), PAINT, 0, R)
    for x in (-.66, -.30):
        t.box(at(x, 2.10, .215), (.04, .02, .07), STEEL, 0, R)
    c = at(-.52, 2.275, .12)
    for x in (-.17, .17):
        t.lathe([(.115, -.008), (.115, .008), (0, .009)], c + V((x, 0, 0)), (1, 0, 0), PAINT, 18)
    t.lathe([(.085 + .007 * (k % 2), -.16 + k * .04) for k in range(9)], c, (1, 0, 0), STEEL, 12, cap=False)
    t.pipe([at(-.72, 2.275, 0), at(-.72, 2.275, .12), at(-.33, 2.275, .12), at(-.33, 2.275, 0)], .012, PAINT, 6)


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # the mantlet: one thick block that fills the gap between the cheeks, rounded where it turns in the turret
    m = extrude([(1.30, 1.72), (2.13, 1.700), (2.155, 1.725), (2.155, 2.225), (2.13, 2.250), (1.50, 2.318), (1.36, 2.30), (1.24, 2.20), (1.20, 2.00), (1.22, 1.84)], 'x', -.468, .468)
    m.bevel(.018).to(g, PAINT)
    craft.lid(g, (0, 2.153, 1.975), (0, 1, 0), (0, 0, 1), .80, .46, .03, .018)
    g.lathe([(.040, 0), (.040, .030), (.026, .032), (.022, .010), (0, .010)], (-.30, 2.170, 2.10), (0, 1, 0), DARK, 14, cap=False)            # coaxial MG3
    g.lathe([(.040, 0), (.040, .030), (.026, .032), (.022, .010), (0, .010)], (.28, 2.170, 1.96), (0, 1, 0), DARK, 14, cap=False)             # auxiliary sight
    # the canvas over the joint with the roof
    c = craft.sheet((0, 1.60, 0), (1.06, .44), (9, 5)).crumple(.034, .10, 3).turn(Matrix.Translation((0, 1.63, 2.312)) @ Matrix.Rotation(math.radians(-7), 4, 'X') @ Matrix.Translation((0, -1.63, 0)))
    c.solidify(.030, 1).to(g, CANVAS)
    # barrel: collar, canvas sleeve, clamped heat sleeves, the smooth bulge of the fume extractor, muzzle reference
    g.lathe([(.185, 2.16), (.185, 2.20), (.168, 2.22), (.168, 2.40), (.140, 2.42), (.132, 2.50), (.132, 2.70)], (0, 0, z), (0, 1, 0), PAINT, 26, cap=False)
    s = tube((0, 2.68, z), (0, 2.91, z), .158, 24).loops(1)
    s.crumple(.022, .07, 4).to(g, CANVAS)
    prof = [(.134, 2.88), (.134, 2.93), (.126, 2.94), (.122, 3.26), (.130, 3.27), (.130, 3.34), (.135, 3.36), (.158, 3.46), (.168, 3.56), (.170, 3.66), (.166, 3.78), (.150, 3.90), (.122, 4.00), (.118, 4.02),
            (.126, 4.03), (.126, 4.09), (.114, 4.10), (.099, 5.50), (.106, 5.51), (.106, 5.57), (.092, 5.58), (.090, 5.60), (.081, 5.61), (.081, 5.79)]
    barrel(g, prof, 0, z, PAINT, 26, .060)
    g.bolts([(math.cos(a) * r, y, z + math.sin(a) * r) for y, r in ((3.305, .129), (4.06, .125), (5.54, .105)) for a in [math.tau * k / 8 for k in range(8)]], (0, 1, 0), .010, .012, STEEL)
    g.box((0, 5.72, z + .095), (.05, .09, .045), PAINT, .010)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, GN, .285, (100, 172, .03), "wheel", .045, .03, grip=.06, rise=.0, reach=1.036)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.95, -.004), (.90, -.030), (.60, -.060), (.50, -.055), (.46, -.020), (.34, -.015), (.30, .045), (.20, .058), (0, .062)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[3], WHEEL_Z, WHEEL_R, .20, .11, face, .050, 22, 6), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .18, .11, [(.9, -.01), (.5, -.05), (.34, -.03), (.3, .03), (0, .04)], .030, 18, 6), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .215, 12, .66, .04), None), (shoe(.184, TRACK_W, True, True, .085), None), (turret(), None), (gun(), "Turret")] + openings()

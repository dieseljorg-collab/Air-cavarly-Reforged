"""T-62 of 1972, as the Soviet divisions in Germany had it in 1979: the egg-shaped casting, the loader's DShKM, the infra-red
lights, five big wheels without return rollers. Set to Viktor Malginov's 1:35 five-view (drawingdatabase.com, only looked at):
hull 6.63 m, 9.3 m with the gun, 3.30 m wide, 2.33 m to the cupolas; 810 mm wheels, 96 shoes 580 mm wide with a pitch of
137 mm; 115 mm U-5TS.
"""
import craft
import mg
import t80bv
from cast import Casting
from craft import Part, cube, span, tube, ball, extrude, bridge, rounded
from kit import *

NAME, SIZE = "t62", 2048
RING = V((0, .09, 1.545))
TRUNNION = V((0, 1.12, 1.785))
MUZZLE = V((0, 6.23, 1.785))
WHEEL_R, WHEEL_Z = .410, .490
WHEEL_Y = [1.925, .985, .010, -1.085, -2.190]
IDLER, SPROCKET = (2.810, .880, .255), (-2.905, .765, .265)
TRACK_X, TRACK_W = 1.325, .56
IN, HALF, ROOF = .965, 1.648, 1.545
GREEN = (.074, .088, .044)
LOOK = dict(t80bv.LOOK, Paint=("paint", GREEN, .72, 0))
NUMBER = "417"
DECALS = [("t62_number.png", -.44, 1.765, .36, .165, .9)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=96, pitch=.140, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), IDLER] + [(y, WHEEL_Z, WHEEL_R) for y in WHEEL_Y[1:4]] + [SPROCKET], half=.030, sag=.006))
VIEW, VIEW_Z = 1.0, 1.2
GA, GB = V((0, 3.085, .950)), V((0, 1.920, ROOF))                       # nose and crest of the glacis
GD = (GB - GA).normalized()
GN = V((0, GD.z, -GD.y))
GN = GN if GN.z > 0 else -GN
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))
HATCH = V((-.590, 1.600, ROOF))
VIEWS = dict(red5=((3.0, 1.2, .9), (1.45, .3, .55), 40), red6=((2.6, .6, 1.0), (1.55, .3, .85), 25), red7=((-2.0, 3.2, 2.4), (-.5, 1.1, 1.9), 30), red1=((-.4, 4.4, 1.9), (1.0, 2.9, 1.15), 30), red2=((-.2, -1.6, 2.9), (-.6, -.2, 2.42), 30), red3=((3.5, .3, 1.15), (1.2, .1, 1.5), 40), red4=((2.2, 2.4, 2.6), (.6, .5, 2.2), 20), eye=((-.59, 1.60, 1.90), (-.59, 2.8, 1.62), 80), eyed=((-.59, 1.60, 1.90), (-.59, 2.0, 1.25), 80), turret=((-2.6, 3.2, 3.3), (0, .2, 1.85), 42), turret_r=((2.7, 3.0, 3.0), (.05, .2, 1.9), 42),
             turret_b=((2.3, -3.6, 3.5), (0, -.2, 1.85), 42), stern=((-2.5, -6.0, 2.6), (0, -2.7, 1.1), 42), nose=((-2.2, 5.6, 2.4), (-.1, 2.4, 1.2), 42), gear=((4.4, .8, 1.0), (1.4, .2, .7), 52),
             fender=((-3.6, .2, 3.0), (-1.2, -.4, 1.35), 50), dshk=((1.7, 1.9, 3.0), (.55, .15, 2.5), 40), mask=((-1.5, 3.6, 2.3), (0, 1.5, 1.8), 38))


def block(b, v, m):
    """Eight corners, four below and four above, whichever way round they are given."""
    v = [V(p) for p in v]
    if (v[1] - v[0]).cross(v[2] - v[1]).dot(v[4] - v[0]) < 0:
        v = v[3::-1] + v[:3:-1]
    b.hexa(v, m)


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


def deck(y):
    """Height of the engine roof at y."""
    return ROOF if y > -1.21 else 1.560 - (-1.21 - y) * .050


def fend(y):
    """Height of the fender at y: it falls a little to the back."""
    return 1.322 - (2.55 - y) * .0095


def body():
    b = Part("Body")
    hull = extrude([(3.085, .955), (1.920, ROOF), (-1.21, ROOF), (-1.215, 1.560), (-3.215, 1.460), (-3.225, .70), (-2.95, .475), (2.52, .475), (2.60, .525), (3.090, .915)], 'x', -IN, IN)
    for s in (-1, 1):                                                       # the lower corners drawn in to the nose
        hull.slice((s * IN, 2.55, .74), (s * .60, .12, -.50))
    hull.bevel(.014, 1).to(b, PAINT)
    b.both(lambda s: suspension(b, s))
    b.both(lambda s: fenders(b, s))
    tanks(b)
    front(b)
    roof(b)
    engine(b)
    stern(b)
    tube((0, RING.y, 1.35), (0, RING.y, ROOF - .002), 1.145, 40).bevel(.012, 1).to(b, PAINT)             # the sides swell out round the turret ring
    b.lathe([(1.12, 0), (1.12, .028), (1.04, .034)], (0, RING.y, ROOF - .004), (0, 0, 1), DARK, 36, cap=False)
    cut(b, HATCH, (0, 0, 1), .262, .05, .05)
    return b


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        ya = y + .30
        arm(b, y, WHEEL_Z, ya, .575, IN - .03, IN + .085, .085)
        if k in (0, 4):                                                       # rotary dampers with their link
            o = .33 if k == 4 else -.36
            b.lathe([(0, 0), (.150, 0), (.150, .055), (.120, .080), (0, .080)], (IN - .005, y + o, .66), (1, 0, 0), PAINT, 16, cap=False)
            b.cyl((IN + .070, y + o * .9, .70), (IN + .070, y + o * .35, .52), .028, STEEL, 7)
        b.box((IN + .03, ya - .12, .80), (.08, .12, .08), PAINT, .012)           # bump stop
    tube((IN - .03, SPROCKET[0], SPROCKET[1]), (1.17, SPROCKET[0], SPROCKET[1]), .225, 20).bevel(.016, 1).to(b, PAINT)
    extrude([(IDLER[0] - .36, .70), (IDLER[0] + .05, .80), (IDLER[0] + .06, .95), (IDLER[0] - .34, .90)], 'x', IN - .02, 1.12).bevel(.012, 1).to(b, PAINT)
    b.pipe([(IN, 2.55, .755), (IN, -2.50, .755)], .012, PAINT, 5)                # the long weld on the hull side


def fenders(b, s):
    # the sheet, its turned-up edge, struts to the hull
    block(b, [(IN - .01, 2.58, fend(2.58) - .018), (HALF, 2.58, fend(2.58) - .018), (HALF, -2.93, fend(-2.93) - .018), (IN - .01, -2.93, fend(-2.93) - .018), (IN - .01, 2.58, fend(2.58)), (HALF, 2.58, fend(2.58)), (HALF, -2.93, fend(-2.93)), (IN - .01, -2.93, fend(-2.93))], PAINT)
    block(b, [(HALF - .010, 2.14, fend(2.14) - .030), (HALF + .004, 2.14, fend(2.14) - .030), (HALF + .004, -2.91, fend(-2.91) - .030), (HALF - .010, -2.91, fend(-2.91) - .030), (HALF - .010, 2.14, fend(2.14) + .016), (HALF + .004, 2.14, fend(2.14) + .016), (HALF + .004, -2.91, fend(-2.91) + .016), (HALF - .010, -2.91, fend(-2.91) + .016)], PAINT)
    for y in (2.34, 1.05, -.05, -1.42, -2.02):
        bridge([[(IN - .01, q, fend(y) - .016), (HALF - .03, q, fend(y) - .016), (HALF - .03, q, fend(y) - .030), (IN - .01, q, fend(y) - .17)] for q in (y - .005, y + .005)]).to(b, PAINT)
    # front mudguard: falls round the idler, three long beads and one across, side cheek, hinge
    f = [(2.585, 1.322), (2.78, 1.322), (2.94, 1.300), (3.08, 1.235), (3.19, 1.130), (3.245, 1.040), (3.262, .990)]
    extrude(f + [(y - .010, z - .020) for y, z in f[::-1]], 'x', .900, HALF + .010).to(b, PAINT)
    o = f + [(3.215, .965), (3.10, 1.105), (2.95, 1.205), (2.80, 1.250), (2.585, 1.285)]
    for x in (HALF, .905):
        extrude([(y, z - .004) for y, z in o], 'x', x, x + .010).to(b, PAINT)
    for x in (1.155, 1.350, 1.545):
        b.pipe([(x, y, z - .001) for y, z in f[:5]], .012, PAINT, 5)
    b.pipe([(1.05, 3.226, 1.072), (1.60, 3.226, 1.072)], .012, PAINT, 5)
    b.cyl((1.02, 2.585, 1.336), (1.60, 2.585, 1.336), .016, PAINT, 8)
    for k in range(5):
        b.box((1.08 + k * .115, 2.60, 1.330), (.045, .050, .018), PAINT, 0)
    b.pipe([(1.56, 2.47, 1.326), (1.06, 2.24, 1.324)], .010, PAINT, 5)            # cross beads behind the hinge
    b.pipe([(1.55, 2.32, 1.326), (1.45, 2.27, 1.326)], .010, PAINT, 5)
    # diagonal stay of the mudguard, with its bottle screw
    b.cyl((IN + .01, 2.15, 1.445), (IN + .03, 2.56, 1.215), .014, STEEL, 7)
    b.cyl((IN + .016, 2.26, 1.383), (IN + .024, 2.42, 1.294), .020, STEEL, 7)
    # side marker lamp on the box's corner
    b.lathe([(.030, -.05), (.036, -.03), (.036, .040), (.030, .050), (0, .052)], (1.075, 2.17, 1.50), (0, 1, 0), PAINT, 10, cap=False)
    b.lathe([(.029, .051), (0, .060)], (1.075, 2.17, 1.50), (0, 1, 0), LAMP, 10, cap=False)
    b.cyl((1.075, 2.14, 1.33), (1.075, 2.14, 1.48), .014, PAINT, 6)
    # rear mudguard: a tray of its own, flaring out to the back
    z = 1.250
    bridge([[(x0, y, z0), (x1, y, z0), (x1, y, z0 - .016), (x0, y, z0 - .016)] for y, x0, x1, z0 in ((-2.91, .975, 1.690, z), (-3.430, .975, 1.695, z), (-3.520, .975, 1.725, 1.150), (-3.605, .975, 1.750, 1.045))]).to(b, PAINT)
    extrude([(-2.91, z), (-3.43, z), (-3.520, 1.150), (-3.595, 1.052), (-3.50, 1.080), (-3.38, 1.108), (-3.00, 1.110), (-2.925, 1.15)], 'x', 1.690, 1.702).move(lambda q: q.y < -3.45, (.028, 0, 0)).to(b, PAINT)
    b.box((1.675, -3.17, 1.252), (.035, .52, .012), PAINT, 0)
    b.bolts([(1.675, -2.95 - k * .155, 1.257) for k in range(4)], (0, 0, 1), .011, .010, STEEL)
    for x in (1.15, 1.35, 1.55):
        b.pipe([(x, -2.97, z + .001), (x, -3.34, z + .001)], .010, PAINT, 5)
    b.box((1.335, -3.40, 1.254), (.70, .030, .012), PAINT, 0)


def fuel(b, x0, x1, y0, y1, z0, z1, caps, small=False):
    """A flat fender fuel tank: two pressed halves with a seam, ring and cross beads on the lid, filler cap, straps."""
    c = V(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    w, l, h = x1 - x0, abs(y1 - y0), z1 - z0
    k = cube(c, (w, l, h)).taper(lambda q: q.z > c.z, (.90, .93, 1), c)
    k.bevel(.040, 3, 40).to(b, PAINT)
    extrude(rounded(w + .020, l + .020, .05, 2), 'z', c.z - .006, c.z + .006).turn(Matrix.Translation((c.x, c.y, 0))).to(b, PAINT)
    r = min(w, l) * .145
    t = z1 + .001
    b.lathe([(r + .012, 0), (r + .006, .008), (r - .006, .008), (r - .012, 0)], (c.x, c.y, t - .002), (0, 0, 1), PAINT, 18, cap=False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            a = math.atan2(l * .36, w * .36)
            d = V((sx * math.cos(a), sy * math.sin(a), 0))
            b.pipe([V((c.x, c.y, t)) + d * (r + .02), V((c.x, c.y, t)) + d * min(w, l) * (.48 if not small else .40)], .009, PAINT, 5)
    for x, y in caps:
        b.lathe([(.046, 0), (.046, .010), (.034, .016), (.034, .024), (0, .026)], (x, y, t - .004), (0, 0, 1), PAINT, 14, cap=False)
        b.lathe([(.014, 0), (.012, .008), (0, .009)], (x, y, t + .020), (0, 0, 1), STEEL, 6, cap=False)
    for y in (y0 - .035, y1 + .035):                                            # carrying handles and the clamps at both ends
        s = 1 if y > c.y else -1
        b.pipe([(c.x + .10, y + s * .020, c.z + h * .20), (c.x + .10, y + s * .050, c.z + h * .20), (c.x - .10, y + s * .050, c.z + h * .20), (c.x - .10, y + s * .020, c.z + h * .20)], .009, PAINT, 5)
        b.box((c.x - .14 * (1 if not small else .6), y + s * .030, c.z + h * .1), (.085, .075, h * .9), PAINT, .012)
        b.lathe([(.016, 0), (.016, .012), (0, .014)], (c.x - .14 * (1 if not small else .6), y + s * .030, c.z + h * .55), (0, 0, 1), STEEL, 6, cap=False)


def chest(b, x0, x1, y0, y1, z0, z1, clips, beads=2):
    """A pressed-steel stowage box: body, overlapping lid, clips on its outer side (y positions), beads."""
    span((x0, y0, z0), (x1, y1, z1 - .030)).bevel(.014).to(b, PAINT)
    span((x0 - .010, y0 + .010, z1 - .034), (x1 + .010, y1 - .010, z1)).bevel(.012).to(b, PAINT)
    o = x1 if abs(x1) > abs(x0) else x0
    s = 1 if o > 0 else -1
    for y in clips:
        b.box((o + s * .013, y, z1 - .060), (.012, .040, .110), STEEL, .004)
        b.cyl((o + s * .016, y - .026, z1 - .012), (o + s * .016, y + .026, z1 - .012), .009, STEEL, 6)
    for k in range(beads):
        z = z0 + (z1 - z0) * (.22 + .40 * k)
        b.pipe([(o + s * .001, y0 - .08, z), (o + s * .001, y1 + .08, z)], .009, PAINT, 5)


def tanks(b):
    # right fender: three fuel tanks, a toolbox between them, a small box askew behind the turret ring
    fuel(b, 1.020, 1.610, 2.085, 1.115, 1.335, 1.535, ((1.11, 1.25),))
    chest(b, 1.300, 1.585, 1.030, .110, 1.320, 1.495, (.86, .36), 2)
    b.pipe([(1.44, .96, 1.496), (1.44, .22, 1.496)], .010, PAINT, 5)
    k = span((-.055, -.285, 1.300), (.055, .285, 1.430)).bevel(.014, 1)
    k.turn(Matrix.Translation((1.400, -.290, 0)) @ rot('Z', -15).to_4x4()).to(b, PAINT)
    for y in (-.28, -.58):
        b.box((1.545, y, 1.312), (.075, .050, .030), PAINT, .006, rot('Z', 20))
    fuel(b, 1.020, 1.610, -.915, -1.805, 1.300, 1.500, ((1.12, -1.75),))
    fuel(b, 1.020, 1.610, -1.945, -2.850, 1.290, 1.490, ((1.51, -2.02),))
    b.pipe(round_path([V((1.30, -1.80, 1.46)), V((1.30, -1.87, 1.49)), V((1.30, -1.95, 1.45))], .04, 3), .014, RUBBER, 6)
    # left: the big box with the ribbed lid, two spare shoes, the long box, the exhaust under a small tank, another box
    chest(b, -1.645, -1.170, 2.190, 1.030, 1.325, 1.495, (1.91, 1.33), 2)
    for y in (2.04, 1.87, 1.72, 1.58, 1.42, 1.28, 1.14):
        b.pipe([(-1.235, y, 1.497), (-1.570, y, 1.497)], .010, PAINT, 5)
    for x in (-1.225, -1.580):
        b.pipe([(x, 2.12, 1.497), (x, 1.07, 1.497)], .010, PAINT, 5)
    for k in (0, 1):                                                          # spare shoes on their bolts
        x = -1.365 - k * .150
        b.box((x, .610, 1.338), (.118, .58, .034), STEEL, .008)
        for j in range(5):
            b.box((x - .075, .375 + j * .118, 1.338), (.045, .060, .040), STEEL, .010)
            b.box((x + .070, .434 + j * .118, 1.338), (.045, .060, .040), STEEL, .010)
        b.box((x, .610, 1.380), (.050, .070, .070), STEEL, .014)
    for y in (.875, .345):
        b.cyl((-1.49, y, 1.31), (-1.49, y, 1.395), .016, STEEL, 6)
    b.box((-1.635, .03, 1.38), (.010, .045, .15), PAINT, .003)
    chest(b, -1.630, -1.405, -.145, -1.370, 1.305, 1.498, (-.18 - .01, -.58, -.93, -1.32), 2)
    b.pipe([(-1.47, -.34, 1.499), (-1.47, -1.18, 1.499)], .010, PAINT, 5)
    for y in (-1.095,):
        for x in (-1.27, -1.35):
            b.pipe([(x, y - .03, 1.30), (x, y - .03, 1.345), (x, y + .03, 1.345), (x, y + .03, 1.30)], .007, STEEL, 5)
    k = bridge([[(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)] for x, y0, y1, z0, z1 in ((-.95, -1.43, -2.07, 1.285, 1.500), (-1.17, -1.49, -2.02, 1.270, 1.430), (-1.25, -1.50, -2.00, 1.250, 1.375), (-1.655, -1.51, -1.99, 1.248, 1.352))])
    k.bevel(.020, 2).to(b, PAINT)
    o = span((-1.625, -1.505, 1.228), (-1.672, -2.045, 1.362))
    o.cut(span((-1.60, -1.530, 1.258), (-1.70, -2.020, 1.335)), mat=DARK).bevel(.010, 2).to(b, PAINT)
    b.span((-1.630, -1.53, 1.258), (-1.640, -2.02, 1.335), DARK)
    b.bolts([(-1.672, -1.56 - i * .108, z) for i in range(5) for z in (1.242, 1.349)], (-1, 0, 0), .009, .008, STEEL)
    fuel(b, -1.585, -1.240, -1.475, -1.985, 1.385, 1.530, ((-1.325, -1.90),), True)
    for y in (-1.555, -1.920):
        b.box((-1.60, y, 1.395), (.030, .085, .070), PAINT, .012)
    chest(b, -1.600, -1.185, -2.060, -2.860, 1.290, 1.540, (-2.26, -2.67), 2)
    b.lathe([(.082, 0), (.078, .007), (.066, .007), (.062, 0)], (-1.385, -2.285, 1.539), (0, 0, 1), PAINT, 18, cap=False)
    for x in (-1.265, -1.505):
        b.pipe([(x, -2.38, 1.541), (x, -2.72, 1.541)], .009, PAINT, 5)
    b.box((-1.05, -2.46, 1.325), (.085, .62, .050), PAINT, .010)


def front(b):
    # splash board, cut down where the lamps look over it
    t = (3.085 - 2.60) / GD.y * -1
    for x0, x1, h in ((-.905, .215, .135), (.265, .625, .075), (.675, .905, .135)):
        p = glacis(0, t)
        block(b, [(x0, p.y - .006, p.z - .01), (x1, p.y - .006, p.z - .01), (x1, p.y + .006, p.z - .01), (x0, p.y + .006, p.z - .01), (x0, p.y - .006, p.z + h), (x1, p.y - .006, p.z + h), (x1, p.y + .006, p.z + h), (x0, p.y + .006, p.z + h)], PAINT)
    p = glacis(0, t)
    for x0, x1, h0, h1 in ((.215, .265, .135, .075), (.625, .675, .075, .135)):
        block(b, [(x0, p.y - .006, p.z - .01), (x1, p.y - .006, p.z - .01), (x1, p.y + .006, p.z - .01), (x0, p.y + .006, p.z - .01), (x0, p.y - .006, p.z + h0), (x1, p.y - .006, p.z + h1), (x1, p.y + .006, p.z + h1), (x0, p.y + .006, p.z + h0)], PAINT)
    for x in (-.79, .79):
        b.box((x, p.y + .010, p.z + .055), (.032, .014, .075), STEEL, 0)
    b.pipe([glacis(-.905, .135, .002), glacis(.905, .135, .002)], .010, PAINT, 5)
    # the two lamps under their guard: infra-red outside, white beside the middle
    for x, r, m in ((.550, .082, DARK), (.330, .078, GLASS)):
        c = V((x, 2.475, 1.375))
        b.lathe([(0, -.13), (r * .55, -.125), (r * .95, -.07), (r, 0), (r * 1.06, .006), (r * 1.06, .022), (r * .90, .024), (r * .89, .008)], c, (0, 1, 0), PAINT, 18, cap=False)
        b.lathe([(r * .91, .018), (0, .034)], c, (0, 1, 0), m, 18, cap=False)
        b.cyl((x, 2.46, 1.21), (x, 2.46, 1.31), .020, PAINT, 7)
    for x in (.655, .438, .222):
        b.pipe(round_path([V((x, 2.60, 1.21)), V((x, 2.60, 1.465)), V((x, 2.405, 1.465)), V((x, 2.405, 1.30))], .05, 3), .013, PAINT, 6)
    b.pipe([(.222, 2.60, 1.462), (.655, 2.60, 1.462)], .010, PAINT, 6)
    b.pipe([glacis(.438, .76, .02), glacis(.438, 1.285, .02)], .011, PAINT, 6)               # the cable's pipe up the glacis
    # towing hooks with their spring catches
    for x in (-.590, .590):
        c = glacis(x, .235)
        b.box(c + GN * .020, (.115, .165, .060), PAINT, .018, GR)
        b.pipe(round_path([c + GN * .03 - GD * .05, c + GN * .145 - GD * .075, c + GN * .165 + GD * .02, c + GN * .090 + GD * .105], .06, 4), .026, STEEL, 8)
        b.box(c + GN * .095 + GD * .165, (.035, .15, .022), STEEL, .004, GR)
        b.box(c + GN * .045 + GD * .225, (.050, .045, .080), PAINT, .008, GR)


def roof(b):
    z = ROOF
    # driver, left: hatch plate with its hinge post, two periscopes, the wedge that throws water aside
    b.lathe([(.055, 0), (.055, .030), (.040, .045), (0, .048)], (-.835, 1.385, z), (0, 0, 1), PAINT, 14, cap=False)
    for x, d in ((-.645, 0), (-.400, 14)):
        periscope(b, (x, 1.945, z - .012), .185, .075, .070, d)
    h = extrude([(2.035, z - .070), (1.990, z + .020), (1.975, z + .020), (1.975, z - .05)], 'x', -.80, -.28)
    h.to(b, PAINT)
    for a, c in (((-.80, 2.05), (-.72, 1.94)), ((-.13, 2.05), (-.28, 1.94))):
        bridge([[(x, y, q), (x, y - .010, q), (x, y - .010, z + .012), (x, y, z + .012)] for x, y, q in ((a[0], a[1], z - .075), (c[0], c[1], z - .02))]).to(b, PAINT)
    # bolted oval plates right, handles, the weld round the roof
    for y in (.760, .460):
        c = V((y, 1.72, z))
        bridge([[c + V((.085 * math.cos(a), .0 + .125 * math.sin(a) * (1 - .25 * abs(math.cos(a)) ** 2), h)) for a in [math.tau * k / 14 for k in range(14)]] for h in (-.01, .012)]).bevel(.004, 1).turn(Matrix.Translation(c) @ rot('Z', 90).to_4x4() @ Matrix.Translation(-c)).to(b, PAINT)
        b.bolts([c + V((d, 0, .012)) for d in (-.083, .083)], (0, 0, 1), .018, .014, STEEL)
    # the guard strip that keeps bullets off the turret's foot
    for s in (-1, 1):
        n = 16
        for r in (1.440,):
            q = [V((s * r * math.sin(math.radians(32 + 108 * k / n)), .10 + r * math.cos(math.radians(32 + 108 * k / n)), 0)) for k in range(n + 1)]
            e = lambda p, d, h: p + (V((0, .10, 0)) - p).normalized() * d + V((0, 0, z + h))        # deep enough to throw a whole shadow
            bridge([[e(p, 0, -.062), e(p, 0, .038), e(p, .022, .038), e(p, .022, -.062)] for p in q]).to(b, PAINT)
        for a in (52, 70, 90, 108, 124):
            d = V((s * math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
            p0, p1 = V((0, .10, 0)) + d * 1.06, V((0, .10, 0)) + d * 1.435
            e = V((d.y, -d.x, 0)) * .022
            block(b, [p0 - e + V((0, 0, z - .022)), p1 - e + V((0, 0, z - .022)), p1 + e + V((0, 0, z - .022)), p0 + e + V((0, 0, z - .022)), p0 - e + V((0, 0, z - .008)), p1 - e + V((0, 0, z - .008)), p1 + e + V((0, 0, z - .008)), p0 + e + V((0, 0, z - .008))], PAINT)


def engine(b):
    def on(x, y, h=0.0):
        return V((x, y, deck(y) + h))
    n = V((0, -.050, 1)).normalized()
    R = Matrix((V((1, 0, 0)), n.cross(V((1, 0, 0))), n)).transposed()

    def plate(x0, x1, y0, y1, t, r=.03, h=-.01):
        c = on((x0 + x1) / 2, (y0 + y1) / 2)
        return extrude(rounded(x1 - x0, abs(y1 - y0), r, 2), 'z', h, t).turn(Matrix.Translation(c) @ R.to_4x4())
    # the engine's lifting cover with its seventeen beads, hinge bar behind it
    plate(-.905, .905, -1.60, -2.13, .024).bevel(.008, 1).to(b, PAINT)
    for k in range(17):
        x = -.80 + k * .100
        b.pipe([on(x, -1.69, .024), on(x, -2.04, .024)], .012, PAINT, 5)
    b.cyl(on(-.97, -2.20, .030), on(.97, -2.20, .030), .016, STEEL, 8)
    for x in (-.80, -.14, .14, .80):
        b.box(on(x, -2.20, .022), (.055, .14, .050), PAINT, .010, R)
    for x in (-.675, .675):
        b.box(on(x, -1.55, .018), (.040, .13, .035), PAINT, .008, R)
    handle(b, on(-.20, -2.085, .02), on(-.33, -2.085, .02), (0, 0, .04), .010)
    # the two radiator louvres: wire mesh over slats, each in its frame
    for s in (-1, 1):
        x0, x1 = sorted((s * .018, s * .905))
        p = plate(x0, x1, -2.265, -2.760, .034, .02)
        c = on((x0 + x1) / 2, -2.5125)
        k = cube((0, 0, .03), (.835, .445, .05)).turn(Matrix.Translation(c) @ R.to_4x4())
        p.cut(k, mat=DARK).bevel(.006, 1).to(b, PAINT)
        for j in range(4):                                                   # four slats under the wire
            b.box(on((x0 + x1) / 2, -2.345 - j * .112, .016), (.830, .075, .010), DARK if j % 2 else STEEL, 0, R @ rot('X', 20))
        for j in range(11):
            b.box(on((x0 + x1) / 2, -2.310 - j * .0405, .031), (.832, .006, .006), STEEL, 0, R)
        for j in range(20):
            b.box(on(x0 + .046 + j * .0419, -2.5125, .029), (.006, .440, .006), STEEL, 0, R)
    # the fan's outlet: ribbed grille left, its bulged cover plate right
    p = plate(-.815, .020, -2.895, -3.205, .040, .012)
    p.cut(cube((0, 0, .03), (.790, .270, .05)).turn(Matrix.Translation(on(-.3975, -3.05)) @ R.to_4x4()), mat=DARK).bevel(.006, 1).to(b, PAINT)
    for k in range(9):
        b.box(on(-.79 + k * .0985, -3.05, .034), (.014, .285, .030), PAINT, 0, R)
    for k in range(8):
        b.box(on(-.3975, -2.935 - k * .033, .026), (.785, .006, .006), STEEL, 0, R)
    o = [(.090, -2.96), (.090, -3.190), (.870, -3.190), (.870, -2.925), (.56, -2.925), (.47, -2.895), (.32, -2.880), (.18, -2.905)]
    extrude(o, 'z', 1.44, 1.512).bevel(.018, 2).to(b, PAINT)
    b.lathe([(.072, -.02), (.072, .022), (.058, .030), (.056, .022), (0, .022)], on(.71, -2.855), n, PAINT, 20, cap=False)
    # bolts, lifting eyes, edge cleats
    for s in (-1, 1):
        for y in (-1.795, -2.04, -2.39, -2.95):
            b.box(on(s * .945, y, .010), (.085, .055, .022), PAINT, .010, R)
            b.bolts([on(s * .965, y, .020)], (0, 0, 1), .014, .014, STEEL)
        for y, d in ((-1.40, 30), (-2.84, -30)):
            e = on(s * .87, y, .0)
            b.pipe(round_path([e + V((-.045, .03, 0)), e + V((0, .03, .060)), e + V((.045, .03, 0))], .03, 3), .012, STEEL, 6)
        b.bolts([on(s * x, -1.255, .0) for x in (.305, .915)], (0, 0, 1), .018, .014, STEEL)
    plate(.845, .955, -1.43, -1.69, .030, .02).bevel(.006, 1).to(b, PAINT)
    b.box(on(.90, -1.56, .032), (.062, .215, .006), DARK, 0, R)
    for y, x0, x1 in ((-1.258, -.26, .26),):                                     # splash strip behind the turret
        b.pipe([V((x0, y + .016, 1.560)), V((0, y - .018, 1.560)), V((x1, y + .016, 1.560))], .012, PAINT, 5)
    b.lathe([(.055, -.01), (.055, .014), (.040, .020), (0, .020)], (.90, -1.02, ROOF), (0, 0, 1), PAINT, 14, cap=False)


def stern(b):
    y = -3.222
    n = (0, -1, 0)
    b.span((-.985, y + .03, 1.440), (.985, y - .012, 1.462), PAINT)
    # inspection covers, brackets of the drop tanks, drain bolt
    craft.lid(b, (.065, y, 1.165), n, (0, 0, 1), .235, .170, .035, .020)
    craft.lid(b, (.065, y - .018, 1.165), n, (0, 0, 1), .155, .100, .025, .012)
    b.bolts([(x, y - .020, z) for x in (-.020, .150) for z in (1.115, 1.215)], n, .020, .016, STEEL)
    craft.lid(b, (.315, y, 1.095), n, (0, 0, 1), .250, .245, .045, .022)
    b.bolts([(x, y - .022, z) for x in (.225, .405) for z in (1.005, 1.185)], n, .024, .018, STEEL)
    b.bolts([(.095 + .0, y, 1.355), (.10, y, 1.150)], n, .018, .014, STEEL)
    for x in (-.845, -.265, .090, .635):
        b.box((x, y - .012, 1.345), (.022, .030, .165), PAINT, 0)
    b.box((.315, y - .008, 1.288), (.325, .018, .026), PAINT, .003)
    b.box((.82, y - .008, 1.262), (.32, .018, .026), PAINT, .003)
    low = lambda x, z: V((x, y - .004 + max(0, .70 - z) * 1.222, z))                            # the curved weld of the lower plate
    b.pipe([low(*q) for q in ((-.84, .695), (-.13, .695), (.0, .620), (.10, .575), (.22, .558), (.36, .580), (.48, .640), (.57, .695), (.82, .695))], .010, PAINT, 5)

    def half(s):
        # drum brackets by the mudguards, hooks, the final drive's housing, lamp
        for z, h in ((1.185, .125), (1.060, .080)):
            b.box((.905, y - .030, z), (.068, .070, h), PAINT, .008)
        for x in (.885, .925):
            b.cyl((x, y - .035, 1.02), (x, y - .035, .955), .009, STEEL, 5)
        extrude([(y + .02, 1.23), (y - .135, 1.23), (y - .12, 1.40), (y - .08, 1.43), (y + .02, 1.45)], 'x', .953, .967).to(b, PAINT)
        cube((.660, y - .025, .745), (.115, .075, .150)).bevel(.018, 2).to(b, PAINT)
        b.pipe(round_path([V((.66, y - .06, .785)), V((.66, y - .135, .830)), V((.66, y - .165, .700)), V((.66, y - .060, .635))], .06, 4), .025, STEEL, 8)
        b.box((.66, y - .075, .865), (.030, .022, .130), STEEL, .004)
        b.box((.66, y - .025, .915), (.055, .060, .055), PAINT, .010)
        k = extrude([(.810, .445), (.985, .445), (.985, .890), (.930, .905), (.810, .880)], 'y', -2.60, y - .020)
        k.bevel(.022, 2).to(b, PAINT)
        b.lathe([(.032, 0), (.032, .012), (.018, .016), (.018, .026), (0, .028)], (.895, y - .020, .775), n, STEEL, 8, cap=False)
        b.box((.68, y - .006, .525), (.19, .022, .036), PAINT, .010)
        b.lathe([(.032, -.03), (.040, .0), (.040, .035), (.034, .040), (0, .046)], (1.105, -3.190, 1.375), n, LAMP, 12, cap=False)
        b.box((1.04, -3.15, 1.375), (.13, .030, .030), PAINT, .006)
    b.both(half)


# --- turret ----------------------------------------------------------------------------------------------------
PLAN = ((0, 1.385), (12, 1.400), (28, 1.350), (50, 1.340), (90, 1.345), (115, 1.355), (135, 1.340), (158, 1.305), (180, 1.290))
# height: how far in from the foot at the nose / at the flanks / at the stern
RISE = ((1.500, 1.0, 1.0, 1.0), (1.588, 1.0, 1.0, 1.0), (1.680, .997, .993, .992), (1.800, .975, .965, .975), (1.900, .930, .922, .948), (1.990, .860, .872, .895), (2.070, .745, .828, .835), (2.150, .570, .790, .770), (2.220, .370, .745, .700), (2.275, .190, .640, .560), (2.300, .080, .300, .260))
MASK = [(1.475, 1.592), (1.555, 1.650), (1.585, 1.750), (1.570, 1.850), (1.530, 1.920), (1.460, 1.975), (1.350, 2.022), (1.195, 2.060)]     # the jaws round the gun in the side view


class Turret(Casting):
    def __init__(self):
        super().__init__(RING, PLAN, (), 0, 2.0, None, None)

    def shell(self):
        n, rings = 20, []
        ease = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(max(0.0, min(1.0, (x - a) / (b - a))))
        for z, nose, side, tail in RISE:
            ring = []
            for i in range(n):
                a = -360 * i / n
                b = abs((a + 180) % 360 - 180)
                k = nose + (side - nose) * ease(26, 106, b)
                k += (tail - k) * ease(120, 172, b)
                ring.append(V((0, self.ring.y, z)) + V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0)) * self.plan(b) * k * 1.016)
            rings.append(ring)
        s = bridge(rings).subsurf(2)
        s.apply()
        return s.slice((0, 0, 1.590), (0, 0, -1))


CAST = Turret()
skin = CAST.skin


def top(x, y):
    return CAST.top(x, y)[0].z


CMD, LOAD = V((-.615, -.345, 2.300)), V((.600, -.150, 2.300))


def jaw(z):
    for (y0, z0), (y1, z1) in zip(MASK, MASK[1:]):
        if z <= z1:
            return y0 + (y1 - y0) * (max(z, z0) - z0) / (z1 - z0)
    return MASK[-1][0]


def turret():
    t = Part("Turret", RING)
    shell = CAST.shell()
    jaws = extrude(MASK + [(.90, 2.06), (.90, 1.592)], 'x', -.245, .245)
    jaws.cut(span((-.205, 1.0, 1.620), (.205, 2.0, 1.992)), mat=DARK).bevel(.012, 1).to(t, PAINT)
    shell.cut(span((-.212, .80, 1.612), (.212, 2.0, 2.004)), mat=DARK)
    shell._edit(lambda: bpy.ops.mesh.normals_make_consistent(inside=False))
    shell.to(t, PAINT)
    t.lathe([(1.06, -.03), (1.06, .10)], (0, RING.y, 1.545), (0, 0, 1), DARK, 32, cap=False)
    cupolas(t)
    mask(t)
    cheeks(t)
    roof_gear(t)
    return t


def mask(t):
    """The bolted strips over the jaws and the canvas from them to the collar on the gun."""
    for s in (-1, 1):
        for (y0, z0), (y1, z1) in zip(MASK, MASK[1:6]):
            d = V((0, y1 - y0, z1 - z0))
            for k in (.25, .75):
                p = V((s * .247, y0, z0)) + d * k - V((0, .022, 0))
                t.bolts([p], (s, 0, 0), .010, .009, STEEL)
    craft.lid(t, (0, 1.270, 2.044), (0, .30, 1), (1, 0, 0), .075, .385, .035, .012)
    t.bolts([(x, 1.365, 2.018) for x in (-.19, -.095, 0, .095, .19)], (0, .45, 1), .010, .010, STEEL)
    n, z = 40, TRUNNION.z
    rings = []
    for f, puff in ((0, 0), (.10, .018), (.26, -.008), (.42, .016), (.58, -.008), (.74, .012), (.90, -.004), (1, .002)):
        r = []
        for i in range(n):
            a = math.tau * (i + .5) / n
            c_, s_ = math.cos(a), math.sin(a)
            k = (abs(c_) ** 7 + abs(s_) ** 7) ** (-1 / 7)
            x, zz = .222 * c_ * k, 1.806 + .206 * s_ * k
            q, e = V((x, jaw(zz) - .020, zz)), V((.143 * c_, 1.800, z + .143 * s_))
            g = f ** .9
            m = V((c_, 0, s_))
            r.append(V((q.x + (e.x - q.x) * g, q.y + (e.y - q.y) * f, q.z + (e.z - q.z) * g)) + m * (puff + .005 * math.sin(i * 2.1 + f * 7)) * min(1, (e.y - q.y) / .22))
        rings.append(r)
    b = bridge(rings).subsurf(1)
    b.apply()
    b.crumple(.022, .09, 4).decimate(.45).to(t, CANVAS)


def cupolas(t):
    """Both hatches sit on bosses cast with the turret, each closed by a bolted ring."""
    for c in (CMD, LOAD):
        t.lathe([(.470, -.300), (.452, -.170), (.436, -.090), (.424, -.012), (.424, .018), (.416, .026), (.345, .028)], c, (0, 0, 1), PAINT, 40, cap=False)
        t.bolts([c + V((math.cos(k * math.tau / 20) * .385, math.sin(k * math.tau / 20) * .385, .026)) for k in range(20)], (0, 0, 1), .015, .010, STEEL)
    # commander's: turning dome, four glass blocks, the TKN-3 sight, the hatch's half moon with its spring tubes
    c = CMD
    t.lathe([(.360, .024), (.352, .060), (.318, .092), (.240, .118), (.120, .132), (0, .136)], c, (0, 0, 1), PAINT, 36, cap=False)
    for a in (-52, 52, -118, 118):
        p = c + rot('Z', -a) @ V((0, .262, .088))
        t.box(p, (.175, .085, .058), PAINT, .010, rot('Z', -a) @ rot('X', -10))
        t.box(p + rot('Z', -a) @ V((0, .044, -.002)), (.140, .006, .038), GLASS, 0, rot('Z', -a))
    h = cube(c + V((0, .285, .130)), (.215, .150, .170)).taper(lambda q: q.z > c.z + .14, (.95, .88, 1), c + V((0, .27, 0)))
    h.bevel(.018, 2).to(t, PAINT)
    t.box(c + V((0, .360, .138)), (.170, .010, .100), GLASS, .0)
    for s in (-1, 1):
        tube(c + V((s * .120, .165, .140)), c + V((s * .330, .165, .140)), .024, 10).to(t, PAINT)
        tube(c + V((s * .125, .165, .140)), c + V((s * .175, .165, .140)), .034, 10).to(t, PAINT)
        t.box(c + V((s * .330, .165, .100)), (.030, .050, .085), PAINT, .006)
    t.pipe([c + V((-.235, .09, .110)), c + V((-.255, -.06, .108)), c + V((-.215, -.19, .102))], .010, PAINT, 5)
    handle(t, c + V((-.14, -.23, .108)), c + V((.0, -.27, .106)), (0, 0, .045), .011)
    l = c + V((.0, .330, .325))                                                # OU-3, its fork on the sight
    t.lathe([(0, -.120), (.060, -.116), (.112, -.060), (.124, 0), (.132, .004), (.132, .026), (.116, .030), (.115, .012)], l, (0, 1, 0), PAINT, 22, cap=False)
    t.lathe([(.117, .022), (0, .040)], l, (0, 1, 0), DARK, 22, cap=False)
    for s in (-1, 1):
        t.pipe([c + V((s * .085, .285, .205)), c + V((s * .145, .300, .235)), l + V((s * .136, -.02, 0))], .013, PAINT, 6)
    # loader's: the hatch lid in its ring, the two balance tubes across the back, the DShKM on the front of the ring
    c = LOAD
    t.lathe([(.352, .024), (.352, .060), (.340, .070), (.322, .070), (.320, .050), (0, .051)], c, (0, 0, 1), PAINT, 32, cap=False)
    o = [(-.05, .300)] + [(.325 * math.cos(math.radians(a)), .325 * math.sin(math.radians(a))) for a in range(-250, 71, 20)]
    o = [(.318 * math.cos(math.radians(a)), .318 * math.sin(math.radians(a))) for a in range(165, 376, 15)]
    lid_ = extrude([(c.x + x, c.y + y) for x, y in o], 'z', c.z + .050, c.z + .096)
    lid_.bevel(.016, 2).to(t, PAINT)
    t.cyl(c + V((-.345, -.370, .130)), c + V((.345, -.370, .130)), .021, STEEL, 10)
    for s in (-1, 1):
        t.cyl(c + V((s * .135, -.370, .130)), c + V((s * .285, -.370, .130)), .040, PAINT, 12)
        t.box(c + V((s * .208, -.255, .112)), (.075, .250, .034), PAINT, .012)
        t.box(c + V((s * .300, -.372, .075)), (.040, .075, .110), PAINT, .008)
    handle(t, c + V((-.14, .005, .094)), c + V((.02, .005, .094)), (0, 0, .045), .011)
    periscope(t, c + V((-.115, -.175, .090)), .10, .09, .050, 180)
    extrude([(c.x + .345 * math.cos(math.radians(a)), c.y + .345 * math.sin(math.radians(a))) for a in range(38, 143, 15)], 'z', c.z + .050, c.z + .090).bevel(.006, 1).to(t, PAINT)
    mg.dshkm(t, c + V((0, .340, .050)))


def dome(t, x, y, r, h, mat=PAINT):
    """A ventilator's or sight's round foot on the casting, square to it."""
    p, n = CAST.top(x, y)
    t.lathe([(r, -.06), (r, .004), (r * .96, .016), (r * .72, .020)], p, n, mat, 24, cap=False)
    t.bolts([p + frame(p, n).to_3x3() @ V((math.cos(k * math.tau / 8) * r * .88, math.sin(k * math.tau / 8) * r * .88, .016)) for k in range(8)], n, .010, .009, STEEL)
    t.lathe([(r * .78, .0), (r * .70, h * .7), (r * .45, h), (0, h * 1.05)], p, n, mat, 20, cap=False)
    return p, n


def roof_gear(t):
    # gunner's TSh port is in the cheek; on the roof his TPN night sight in its hood, left, with the grille before it
    x, y = -.790, .420
    p, n = CAST.top(x, y)
    p = p - V((0, 0, .045))
    n = (n + V((0, 0, 2.5))).normalized()
    t.lathe([(.180, -.16), (.180, .006), (.172, .020), (.130, .024), (0, .025)], p, n, PAINT, 28, cap=False)
    t.bolts([p + V((math.cos(k * math.tau / 10) * .155, math.sin(k * math.tau / 10) * .155, .022)) for k in range(10)], (0, 0, 1), .011, .010, STEEL)
    z = p.z
    h = extrude([(y + .115, z), (y + .120, z + .165), (y - .030, z + .170), (y - .130, z + .060), (y - .130, z - .02)], 'x', x - .100, x + .100)
    h.cut(cube((x, y + .125, z + .105), (.150, .050, .110)), mat=DARK).bevel(.014, 2).to(t, PAINT)
    t.box((x, y + .104, z + .105), (.148, .006, .108), GLASS, 0)
    # gunner's periscope slit, flat in the roof
    q, n = CAST.top(-.450, .240)
    b_ = cube(q + V((0, .0, .020)), (.215, .100, .075)).bevel(.010, 1)
    b_.to(t, PAINT)
    t.box(q + V((0, .052, .028)), (.175, .006, .036), GLASS, 0)
    # mirrored on the right before the gun mount: the ventilator, and the plug in the middle of the roof
    dome(t, .600, .500, .145, .075)
    for x, y, r in ((-.0, .040, .070), (-.985, .165, .045)):
        q, n = CAST.top(x, y)
        t.lathe([(r, -.03), (r, .012), (r * .8, .020), (0, .020)], q, n, PAINT, 18, cap=False)
    # the little lamp between the cupolas on its post
    q, n = CAST.top(-.09, -.50)
    t.cyl(q - V((0, 0, .02)), q + V((0, 0, .06)), .018, PAINT, 8)
    l = q + V((0, .01, .125))
    t.lathe([(0, -.07), (.045, -.065), (.072, -.02), (.076, .020), (.080, .022), (.080, .036), (.070, .038), (.069, .022)], l, (0, 1, 0), PAINT, 16, cap=False)
    t.lathe([(.071, .032), (0, .042)], l, (0, 1, 0), GLASS, 16, cap=False)
    # the port that throws the empty cases out, high in the stern; the domed extractor left of it
    q, n = CAST.ray((0, -3, 2.085), (0, 1, 0))
    craft.lid(t, q, n, (0, 0, 1), .325, .285, .065, .024, seg=4)
    craft.lid(t, q + n * .020, n, (0, 0, 1), .255, .215, .045, .014, seg=4)
    for dz in (-.035, .035):
        m = frame(q, n)
        t.box(m @ V((.165, dz, .035)), (.170, .018, .022), PAINT, .004, m.to_3x3())
    q, n = CAST.ray((-.435, -3, 2.035), (0, 1, 0))
    t.lathe([(.138, -.02), (.136, .012), (.110, .034), (.060, .046), (0, .048)], q, n, PAINT, 24, cap=False)
    # aerial, left behind the commander
    q, n = CAST.ray((-.985, -3, 2.02), (0, 1, 0))
    q, n = CAST.top(-.935, -.740)
    t.lathe([(.046, -.04), (.046, .030), (.034, .040), (.034, .075), (.022, .09), (.026, .12), (.016, .16), (.007, .20)], q, (0, 0, 1), DARK, 10, cap=False)
    t.cyl(q + V((0, 0, .18)), q + V((0, -.05, 1.75)), .006, DARK, 4)
    # mount of the wading tube, right rear: a stay with its clamp
    a_, n = skin(128, 1.84)
    c_, m = skin(140, 2.045)
    t.cyl(a_ - n * .01, c_ + m * .090, .022, PAINT, 8)
    t.lathe([(.040, -.045), (.055, -.045), (.055, .045), (.040, .045), (.040, -.045)], c_ + m * .105, V((m.y, -m.x, .35)), PAINT, 16, cap=False)


def cheeks(t):
    # handrails for the infantry, two a side, bowed like the casting
    for s in (-1, 1):
        for a0, a1 in ((48, 93), (98, 148)):
            n = 9
            p = []
            for k in range(n + 1):
                f = k / n
                q, m = skin(s * (a0 + (a1 - a0) * f), 1.900 + .075 * math.sin(math.pi * min(1, f * 1.0)) ** .6)
                p.append(q + m * (-.01 if k in (0, n) else .055))
            q0, m0 = skin(s * (a0 + 1.5), 1.915)
            q1, m1 = skin(s * (a1 - 1.5), 1.915)
            t.pipe([p[0], q0 + m0 * .045] + p[1:-1] + [q1 + m1 * .045, p[-1]], .0125, PAINT, 6)
        # lifting hooks: front, and one in the stern
        q, n = skin(s * 41, 1.935)
        u = V((0, 0, 1)) - n * n.z
        u.normalize()
        k = extrude([(-.065, 0), (.050, 0), (.050, .030), (.075, .060), (.060, .085), (.020, .060), (-.02, .075), (-.065, .050)], 'x', -.016, .016)
        k.bevel(.006, 1).turn(Matrix.Translation(q - n * .006) @ Matrix((u.cross(n), u, n)).transposed().to_4x4()).to(t, PAINT)
    q, n = skin(180, 1.930)
    u = (V((0, 0, 1)) - n * n.z).normalized()
    k = extrude([(-.065, 0), (.050, 0), (.050, .030), (.075, .060), (.060, .085), (.020, .060), (-.02, .075), (-.065, .050)], 'x', -.016, .016)
    k.bevel(.006, 1).turn(Matrix.Translation(q - n * .006) @ Matrix((u.cross(n), u, n)).transposed().to_4x4()).to(t, PAINT)
    # the gunner's telescope port left, the coaxial gun's oval port right, both in a raised boss
    q, n = CAST.ray((-.415, 3, 1.740), (0, -1, 0))
    n = (n + V((0, 1.2, 0))).normalized()
    t.lathe([(.100, -.10), (.085, .004), (.074, .012), (.056, .012), (.052, -.020)], q, n, PAINT, 22, cap=False)
    t.lathe([(.053, -.016), (0, -.012)], q, n, GLASS, 18, cap=False)
    t.bolts([q + frame(q, n).to_3x3() @ V((math.cos(k * math.tau / 4 + .8) * .070, math.sin(k * math.tau / 4 + .8) * .070, .010)) for k in range(4)], n, .009, .008, STEEL)
    q, n = CAST.ray((.385, 3, 1.755), (0, -1, 0))
    n = (n + V((0, 1.2, 0))).normalized()
    craft.lid(t, q - n * .02, n, (0, 0, 1), .125, .215, .060, .036, seg=5)
    craft.lid(t, q + n * .010, n, (0, 0, 1), .078, .155, .038, .014, DARK, seg=5)
    t.cyl(q - n * .02, q + n * .045, .017, GUN, 10)
    # L-2 infra-red searchlight right of the gun on its bracket, the rod that lays it with the gun
    c = V((.480, 1.345, 2.258))
    q, n = CAST.ray((.480, 3, 1.98), (0, -1, 0))
    span((.315, 1.265, 2.062), (.650, 1.480, 2.084)).bevel(.006, 1).to(t, PAINT)
    for x in (.345, .620):
        b_ = top(x, 1.10) - .03
        extrude([(1.06, b_), (1.30, 1.90), (1.44, 2.062), (1.285, 2.062)], 'x', x - .008, x + .008).to(t, PAINT)
    t.lathe([(0, -.105), (.060, -.095), (.120, -.058), (.158, .0), (.172, .060), (.172, .150), (.182, .152), (.182, .180), (.160, .184), (.159, .165)], c, (0, 1, 0), PAINT, 30, cap=False)
    t.lathe([(.161, .176), (0, .188)], c, (0, 1, 0), DARK, 30, cap=False)
    t.cyl((.480, 1.36, 2.06), (.480, 1.36, 2.12), .050, PAINT, 12)
    for x in (.33, .63):
        t.box((x, 1.50, 2.258), (.022, .030, .040), STEEL, .004)
    t.pipe(round_path([V((.345, 1.33, 2.050)), V((.270, 1.33, 2.030)), V((.265, 1.50, 2.005)), V((.262, 1.70, 1.985))], .05, 3), .013, STEEL, 7)
    # small white lamp on the right cheek, its guard and cable
    q, n = skin(30, 1.870)
    l = q + n * .115 + V((0, .02, .03))
    t.lathe([(0, -.075), (.045, -.070), (.066, -.030), (.072, .015), (.077, .018), (.077, .034), (.066, .036), (.065, .020)], l, (0, 1, 0), PAINT, 16, cap=False)
    t.lathe([(.067, .030), (0, .042)], l, (0, 1, 0), GLASS, 16, cap=False)
    t.cyl(q - n * .01, l - V((0, .03, .0)), .016, PAINT, 7)
    t.pipe(round_path([l + V((0, -.07, 0)), q + n * .03 + V((-.03, 0, -.05)), skin(27, 1.80)[0]], .03, 3), .007, RUBBER, 5)
    # tarpaulin rolled on the left flank's stern, strapped to small staples
    for a, z in ((150, 1.655), (171, 1.655), (-128, 1.655), (-156, 1.655)):
        q, n = skin(a, z)
        u = V((n.y, -n.x, 0)).normalized()
        t.pipe([q - u * .03 - n * .01, q - u * .028 + n * .035, q + u * .028 + n * .035, q + u * .03 - n * .01], .007, PAINT, 5)


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # U-5TS: collar that clamps the canvas, the long smooth taper, the fume extractor, the plain muzzle band
    g.lathe([(.120, 1.30), (.146, 1.765), (.153, 1.768), (.153, 1.788), (.146, 1.790), (.146, 1.915), (.153, 1.918), (.153, 1.936), (.118, 1.940)], (0, 0, z), (0, 1, 0), PAINT, 26, cap=False)
    g.bolts([(math.cos(k * math.tau / 8) * .149, 1.926, z + math.sin(k * math.tau / 8) * .149) for k in range(8)], (0, 1, 0), .009, .020, STEEL)
    prof = [(.122, 1.93), (.108, 3.00), (.092, 4.105), (.112, 4.115), (.124, 4.130), (.124, 4.155), (.1275, 4.165), (.1275, 4.985), (.124, 4.995), (.124, 5.030), (.112, 5.048), (.089, 5.055), (.087, 5.985), (.104, 5.990), (.104, 6.222), (.100, 6.23)]
    barrel(g, prof, 0, z, PAINT, 26, .0575)
    g.bolts([(math.cos(a) * .124, 4.142, z + math.sin(a) * .124) for a in (.5, 2.64, 3.64, 5.78)], (0, 1, 0), .011, .012, STEEL)
    for y in (4.45, 4.70):
        g.lathe([(.012, 0), (.012, .010), (0, .012)], (0, y, z - .127), (0, 0, -1), STEEL, 6, cap=False)
    # the arm that carries the searchlight's rod
    g.pipe([(.110, 1.925, z + .095), (.235, 1.925, z + .145), (.262, 1.925, z + .195)], .013, STEEL, 6)
    g.cyl((.262, 1.945, z + .200), (.262, 1.640, z + .201), .0175, STEEL, 8)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, V((0, 0, 1)), .262, (-90, 172, .03), "levers", .030, .014, grip=None, reach=-.945)
    return [(shut, None), (open_, None)]


def road_wheel():
    """The stamped five-armed disc: ten sunk sectors with a tear-shaped hole each, five of them pressed up, a big hub cap."""
    face = [(.965, -.002), (.93, -.014), (.90, -.050), (.86, -.060), (.40, -.030), (.375, .018), (.34, .030), (.28, .034), (.26, .046), (0, .050)]
    w, gap = .185, .15
    p = twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, w, gap, face, .052, 28, 0)
    c = V((TRACK_X + gap / 2 + w, WHEEL_Y[2], WHEEL_Z))
    rim = WHEEL_R - .052
    for k in range(10):
        a = math.tau * k / 10 + math.pi / 2
        d, e = V((0, math.cos(a), math.sin(a))), V((0, -math.sin(a), math.cos(a)))
        deep = lambda r: -.060 + (.86 - r) / .46 * .030
        # ribs between the sectors
        b0 = a + math.tau / 20
        f, h = V((0, math.cos(b0), math.sin(b0))), V((0, -math.sin(b0), math.cos(b0)))
        i, o = rim * .39, rim * .875
        q = [c + f * i - h * .016 + V((-.032, 0, 0)), c + f * o - h * .024 + V((-.064, 0, 0)), c + f * o + h * .024 + V((-.064, 0, 0)), c + f * i + h * .016 + V((-.032, 0, 0)), c + f * i * 1.02 + V((.008, 0, 0)), c + f * o * .99 + V((-.030, 0, 0))]
        p.add(q, [(0, 1, 5, 4), (4, 5, 2, 3), (0, 4, 3), (1, 2, 5)] if (q[1] - q[0]).cross(q[5] - q[0]).dot(h) < 0 else [(4, 5, 1, 0), (3, 2, 5, 4), (3, 4, 0), (5, 2, 1)], PAINT)
        # hole
        r = rim * (.66 if k % 2 else .60)
        pts = [(-.040, 0), (-.022, -.020), (.016, -.025), (.030, 0), (.016, .025), (-.022, .020)]
        v = [c + d * (r + u) + e * x + V((deep((r + u) / rim) + .004, 0, 0)) for u, x in pts]
        fc = tuple(range(6))
        p.add(v, [fc if (v[1] - v[0]).cross(v[2] - v[0]).x > 0 else fc[::-1]], DARK)
    p.bolts([c + V((.032, math.cos(k * math.tau / 5 + .3) * rim * .31, math.sin(k * math.tau / 5 + .3) * rim * .31)) for k in range(5)], (1, 0, 0), .013, .012, STEEL)
    return p


def idler():
    """Cast, spoked, two rims."""
    r = IDLER[2]
    p = twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], r, .135, .15, [(.96, -.004), (.90, -.050), (.52, -.035), (.50, -.002), (.44, .006), (0, .010)], .022, 24, 8)
    c = V((TRACK_X + .075 + .135, IDLER[0], IDLER[1]))
    rim = r - .022
    for k in range(10):
        a = math.tau * k / 10
        f, h = V((0, math.cos(a), math.sin(a))), V((0, -math.sin(a), math.cos(a)))
        i, o = rim * .50, rim * .92
        q = [c + f * i - h * .014 + V((-.036, 0, 0)), c + f * o - h * .014 + V((-.050, 0, 0)), c + f * o + h * .014 + V((-.050, 0, 0)), c + f * i + h * .014 + V((-.036, 0, 0)), c + f * i + V((-.004, 0, 0)), c + f * o + V((-.006, 0, 0))]
        p.add(q, [(0, 1, 5, 4), (4, 5, 2, 3), (0, 4, 3), (1, 2, 5)] if (q[1] - q[0]).cross(q[5] - q[0]).dot(h) < 0 else [(4, 5, 1, 0), (3, 2, 5, 4), (3, 4, 0), (5, 2, 1)], PAINT)
    return p


def parts():
    return [(body(), None), (road_wheel(), None), (idler(), None), (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .225, 14, .68, .036, .060), None),
            (shoe(.140, TRACK_W, True, False, .105), None), (turret(), None), (gun(), "Turret")] + openings()

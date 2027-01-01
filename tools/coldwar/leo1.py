"""Leopard 1A2 as the Bundeswehr drove it in 1979: the cast turret, side skirts and the gun's heat sleeve. Set to a four-view of
the Leopard 1 and a side view of the 1A4 (skirts, sleeve) from drawingdatabase.com, only looked at: hull 7.09 m, 9.54 m with
the gun, 3.37 m over the skirts, 2.40 m to the turret roof; seven 640 mm wheels, 84 shoes 550 mm wide with a pitch of 160 mm;
105 mm L7A3.
"""
import craft
import de
import mg
from cast import Casting
from craft import Part, cube, span, tube, extrude, bridge, rounded
from kit import *
from de import CAMO, LOOK, SIGN

NAME, SIZE = "leo1", 2048
RING = V((0, .30, 1.60))
TRUNNION = V((0, 1.25, 1.895))
MUZZLE = V((0, 6.00, 1.895))
WHEEL_R, WHEEL_Z = .320, .410
WHEEL_Y = [2.225, 1.515, .820, .125, -.575, -1.265, -1.985]
IDLER, SPROCKET = (2.95, .80, .270), (-2.700, .79, .275)
ROLLERS = [1.87, 1.17, -.20, -1.62]
TRACK_X, TRACK_W = 1.350, .55
TEXTS = {"leo1_number.png": "214"}
SIGNS = {"leo1_cross.png": de.cross}
DECALS = [("leo1_cross.png", -.60, 1.99, .24, .24, .9), ("leo1_number.png", .62, 2.05, .40, .19, .9)]
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=84, pitch=.160, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), IDLER] + [(y, .985, .085) for y in ROLLERS] + [SPROCKET], half=.045, sag=.010))
VIEW, VIEW_Z = 1.06, 1.25
GA, GB, GC = V((0, 3.37, 1.00)), V((0, 2.49, 1.49)), V((0, 1.80, 1.567))       # nose, crest of the glacis, where the roof goes level
GD = (GB - GA).normalized()
GN = V((0, -GD.z, GD.y))
GN = GN if GN.z > 0 else -GN
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))
HD = (GC - GB).normalized()
HN = V((0, HD.z, -HD.y))                                               # the flat plate the driver's hatch lies in
HATCH = GC + (GB - GC) * .40 + V((.735, 0, 0))
VIEWS = dict(red1=((1.6, -3.2, 2.0), (.3, -.6, 1.6), 30), red2=((2.6, -2.6, 2.7), (.75, -.66, 2.35), 20), red3=((-2.6, -6.4, 2.6), (-1.5, -3.2, 1.2), 14), red4=((-4, 3, 2.0), (-1.5, -1.0, 1.35), 14), red5=((-2.3, 6, 1.2), (.9, 3.0, .6), 12), eye=((.735, 2.07, 1.92), (.735, 3.2, 1.62), 80), eyed=((.735, 2.07, 1.92), (.735, 2.5, 1.30), 80), turret=((-2.7, 3.6, 3.3), (-.05, .3, 1.95), 44), turret_r=((2.8, 3.3, 3.2), (.05, .2, 1.95), 46),
             turret_b=((2.5, -4.3, 3.5), (0, -.5, 1.95), 42), gear=((4.6, 1.2, 1.0), (1.4, .4, .7), 50), nose=((2.2, 6.0, 2.3), (.2, 2.9, 1.2), 40), stern=((-2.4, -6.4, 2.6), (0, -3.0, 1.1), 42),
             mant=((-1.6, 4.4, 2.6), (0, 1.8, 1.95), 40), cheek=((3.6, 2.4, 1.9), (.5, .9, 1.95), 40))


def on_line(a, d, n, x, t, h=0.0):
    return a + V((x, 0, 0)) + d * t + n * h


def glacis(x, t, h=0.0):
    return on_line(GA, GD, GN, x, t, h)


def deck(y):
    """Height of the hull's roof at y."""
    for (y0, z0), (y1, z1) in zip(ROOF, ROOF[1:]):
        if y1 <= y <= y0:
            return z0 + (z1 - z0) * (y0 - y) / (y0 - y1)
    return ROOF[-1][1]


ROOF = [(1.80, 1.567), (-.78, 1.567), (-1.42, 1.715), (-1.95, 1.755), (-3.31, 1.755)]


def back(z, h=0.0):
    """The stern plate at height z."""
    return -3.335 + (1.70 - z) * .205 - h


def body():
    b = Part("Body")
    tub = extrude([(3.37, 1.00), (2.49, 1.49)] + ROOF + [(back(1.70), 1.70), (back(.69), .69), (-2.88, .48), (-2.70, .435), (2.45, .435), (2.66, .50)], 'x', -1.05, 1.05)
    tub.bevel(.014).to(b, PAINT)
    b.both(lambda s: flank(b, s))
    b.both(lambda s: skirt(b, s))
    b.both(lambda s: suspension(b, s))
    nose(b)
    roof(b)
    engine(b)
    stern(b)
    b.lathe([(1.075, 0), (1.075, .030), (1.0, .034)], (0, RING.y, 1.560), (0, 0, 1), DARK, 32, cap=False)
    cut(b, HATCH, HN, .262, .05, .05)
    return b


def flank(b, s):
    # the superstructure over the track: its front corner cut off slantwise as on the drawing
    w = extrude([(2.80, 1.255), (2.80, 1.49), (2.49, 1.49), (1.80, 1.565), (-.78, 1.565), (-.78, 1.255)], 'x', 1.03, 1.40)
    a, c, d = V((1.05, 2.49, 1.490)), V((1.385, 1.80, 1.565)), V((1.06, 2.74, 1.355))
    n = (c - a).cross(d - a).normalized()
    w.slice(a, n if n.y > 0 else -n)
    w.bevel(.012).to(b, PAINT)
    rings = [[(1.03, y, 1.255), (x0, y, 1.255), (x0, y, 1.255 + k), (x1, y, z - .006), (1.03, y, z)] for y, x0, k, x1, z in
             ((-.77, 1.40, .18, 1.385, 1.565), (-1.40, 1.425, .05, 1.30, 1.712), (-1.43, 1.625, .035, 1.29, 1.715), (-1.95, 1.625, .035, 1.235, 1.755), (-3.20, 1.625, .035, 1.235, 1.755), (-3.31, 1.56, .035, 1.20, 1.755))]
    bridge(rings).bevel(.010, 1).to(b, PAINT)
    # fender sheet, its rolled edge
    b.span((1.04, 3.12, 1.245), (1.648, -3.27, 1.262), PAINT)
    b.pipe([(1.645, 3.05, 1.258), (1.645, -3.27, 1.258)], .014, PAINT, 6)
    # the slanting engine flank: lid with its pressed cross, four rows of cooling slots
    u = V((1.235 - 1.625, 0, 1.749 - 1.290)).normalized()
    n = V((u.z, 0, -u.x))
    o = V((1.625, 0, 1.290))
    R = Matrix((V((0, 1, 0)), u, n)).transposed()

    def at(y, t, h=0.0):
        return o + V((0, y, 0)) + u * t + n * h
    craft.lid(b, at(-1.69, .265, -.006), n, u, .49, .40, .03, .020)
    for d in (1, -1):
        for k in ((0,) if d > 0 else (-1, 1)):
            b.box(at(-1.69, .265, .016) + R @ V((k * .115, k * -.085, 0)), (.50 if d > 0 else .20, .030, .018), PAINT, .006, R @ rot('Z', 36 * d))
    for y in (-1.49, -1.89):
        b.box(at(y, .478, .014), (.05, .07, .030), STEEL, .006, R)
    for c in range(4):
        y = -2.215 - c * .296
        b.box(at(y, .305, .001), (.262, .500, .004), DARK, 0, R)
        for k in range(9):
            b.box(at(y, .060 + k * .0613, .006), (.272, .036, .016), PAINT, 0, R @ rot('X', 20))
    # raised box of the cooling air outlet along the edge of the engine roof
    bridge([[(1.13, y, 1.745), (1.335, y, 1.60), (1.33, y, z - .035), (1.285, y, z), (1.13, y, z)] for y, z in ((-2.64, 1.765), (-2.70, 1.825), (-3.26, 1.825), (-3.29, 1.80))]).bevel(.008, 1).to(b, PAINT)
    # long stowage box on the fender: lid, hinges, straps
    if s < 0:
        tools(b)
    else:
        locker(b, 1.70, -1.245)
    tip(b, s)


def tools(b):
    """Left fender, after photographs: shovel, sledge hammer, the gun's cleaning rods in two clamps, a jack block."""
    b.cyl((1.47, 1.36, 1.345), (1.47, .44, 1.345), .018, WOOD, 8)
    sec = lambda y, w, h: [V((1.47 + w * t, y, 1.345 + h * (1 - t * t))) for t in (-1, -.5, 0, .5, 1)] + [V((1.47 + w * t, y, 1.339 + h * (1 - t * t))) for t in (1, .5, 0, -.5, -1)]
    bridge([sec(1.30, .025, .024), sec(1.36, .100, .026), sec(1.55, .100, .014), sec(1.645, .050, .004)]).to(b, STEEL)
    b.cyl((1.575, 1.50, 1.330), (1.575, .56, 1.330), .017, WOOD, 8)
    span((1.515, 1.455, 1.298), (1.635, 1.525, 1.362)).bevel(.010, 1).to(b, STEEL)
    for y in (1.18, .66):
        b.box((1.52, y, 1.312), (.20, .045, .100), PAINT, .010)
    for k in range(7):                                                   # the rods: two layers
        x, z = (1.455 + .046 * k, 1.312) if k < 4 else (1.478 + .046 * (k - 4), 1.354)
        b.lathe([(0, 0), (.021, 0), (.021, .92), (0, .92)], (x, .345, z), (0, -1, 0), PAINT, 8, cap=False)
    for y in (.24, -.47):
        span((1.425, y - .028, 1.262), (1.622, y + .028, 1.400)).bevel(.012, 1).to(b, PAINT)
        b.lathe([(.014, 0), (.014, .030), (0, .034)], (1.52, y, 1.398), (0, 0, 1), STEEL, 8, cap=False)
    span((1.42, -.66, 1.262), (1.635, -.92, 1.420)).bevel(.014).to(b, WOOD)
    b.box((1.528, -.79, 1.426), (.235, .045, .016), STEEL, .004)
    for x, r in ((1.46, .050), (1.575, .042)):
        b.lathe([(0, 0), (r, 0), (r, .018), (r * .7, .024), (r * .7, .27), (0, .28)], (x, -1.02, 1.325), (0, -1, 0), PAINT, 12, cap=False)
    b.box((1.515, -1.16, 1.320), (.22, .045, .115), PAINT, .010)
    # ribs on the flank behind them
    for y in (.95, -.10):
        b.box((1.404, y, 1.41), (.016, .05, .26), PAINT, .004)


def locker(b, y0, y1):
    box = span((1.395, y0, 1.262), (1.648, y1, 1.545))
    box.bevel(.014).to(b, PAINT)
    span((1.390, y0 + .006, 1.545), (1.656, y1 - .006, 1.583)).bevel(.012).to(b, PAINT)
    L = y0 - y1
    for k in range(4):
        y = y0 - L * (k + .5) / 4
        b.box((1.655, y, 1.500), (.016, .045, .130), STEEL, .005)
        b.lathe([(.016, 0), (.016, .012), (0, .014)], (1.663, y, 1.462), (1, 0, 0), STEEL, 8, cap=False)
        b.cyl((1.400, y - .10, 1.590), (1.400, y + .10, 1.590), .013, PAINT, 6)
    b.span((1.648, y0 - .02, 1.300), (1.654, y1 + .02, 1.312), PAINT)


def tip(b, s):
    # fender tip: flat box with three grip mats, then the flap that falls round the idler
    bridge([[(1.04, y, 1.258), (1.645, y, 1.258), (1.645, y, 1.275), (1.565, y, z), (1.04, y, z)] for y, z in ((1.90, 1.352), (3.06, 1.352), (3.19, 1.325))]).bevel(.010, 1).to(b, PAINT)
    for y, x1 in ((2.97, 1.54), (2.79, 1.54), (2.61, 1.54)):
        craft.lid(b, ((1.11 + x1) / 2, y, 1.351), (0, 0, 1), (0, 1, 0), x1 - 1.11, .155, .012, .006, RUBBER, 0, 1)
    f = [(3.17, 1.335), (3.25, 1.285), (3.44, 1.075), (3.525, .965)]
    extrude(f + [(y - .008, z - .022) for y, z in f[::-1]], 'x', 1.02, 1.648).to(b, PAINT)
    extrude([(3.17, 1.325), (3.25, 1.275), (3.44, 1.065), (3.518, .965), (3.44, .975), (3.22, 1.14), (3.05, 1.255)], 'x', 1.632, 1.648).to(b, PAINT)
    b.cyl((1.03, 3.205, 1.318), (1.64, 3.205, 1.312), .014, PAINT, 6)
    # mirror, side lamp, lifting eye in the corner
    de.mirror(b, (1.47, 2.36, 1.352), .345, 1)
    b.lathe([(.052, 0), (.052, .020), (.036, .030), (.036, .065), (.026, .085), (0, .088)], (1.36, 2.32, 1.350), (0, 0, 1), LAMP if s > 0 else PAINT, 12, cap=False)
    k = extrude([(2.07, 1.352), (1.84, 1.352), (1.86, 1.52), (1.93, 1.575), (2.00, 1.54)], 'x', -.016, .016)
    k.cut(tube((-.1, 1.94, 1.515), (.1, 1.94, 1.515), .030, 10)).bevel(.006, 1).turn(Matrix.Translation((1.455, 0, 0))).to(b, PAINT)


def skirt(b, s):
    """Steel-laced rubber sheets hung under the fender, their wavy edge as on the 1A4's drawing."""
    edge = [(3.42, .975), (2.78, .825), (2.10, .740), (1.90, .740), (1.245, .825), (.61, .740), (.355, .740), (-.305, .825), (-.94, .740), (-1.19, .740), (-1.84, .825), (-2.28, .775), (-2.281, .960), (-3.27, .960)]

    def low(y):
        for (a, p), (c, q) in zip(edge, edge[1:]):
            if c <= y <= a:
                return p + (q - p) * (a - y) / (a - c)
    x = 1.660
    cuts = (3.42, 2.78, 1.245, -.305, -1.84, -3.27)
    for k, (y0, y1) in enumerate(zip(cuts, cuts[1:])):
        y1 += .012 if y1 > -3 else 0
        pts = [(y0, low(y0))] + [e for e in edge if y1 < e[0] < y0] + [(y1, low(y1))]
        top = [(y1, 1.272), (y0, 1.272)] if k else [(y1, 1.272), (3.16, 1.262)]
        extrude(pts + top, 'x', x, x + .020).to(b, PAINT)
    for y in cuts[1:-1]:
        b.pipe(round_path([V((x + .016, y + .115, .935)), V((x + .032, y + .075, .880)), V((x + .032, y - .075, .880)), V((x + .016, y - .115, .935))], .04, 3), .012, PAINT, 6)
        b.box((x + .024, y, .925), (.012, .17, .032), PAINT, .003)
    for y in (2.00, .48, -1.06):
        b.box((x + .021, y, .795), (.004, .15, .036), DARK, 0)
    for k in range(8):                                                   # clamps on the fender's edge, stiffening strips under them
        y = 2.42 - k * .745
        b.box((x + .010, y, 1.268), (.050, .100, .034), PAINT, .008)
        b.bolts([(x + .035, y + d, 1.268) for d in (-.028, .028)], (1, 0, 0), .010, .008, STEEL)
        span((x + .016, y - .08, 1.180), (x + .030, y - .66, 1.232)).bevel(.005, 1).to(b, PAINT)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        ya, za = y + .345, .575
        arm(b, y, WHEEL_Z, ya, za, 1.02, 1.135, .090)
        b.lathe([(0, 0), (.115, 0), (.115, .030), (.055, .050), (0, .050)], (1.045, ya, za), (1, 0, 0), PAINT, 12, cap=False)
        b.cyl((1.075, y - .24 if k > 4 else y + .30, .70), (1.075, y - .31 if k > 4 else y + .24, .90), .050, PAINT, 9)           # bump stop
        if k in (0, 1, 2, 5, 6):                                        # hydraulic dampers, slanting up to the hull
            b.cyl((1.125, y - .02, .52), (1.125, y - .19, .84), .058, PAINT, 10)
            b.cyl((1.125, y - .19, .84), (1.125, y - .24, .935), .030, STEEL, 8)
    for y in ROLLERS:
        b.cyl((1.04, y, .985), (1.20, y, .985), .035, PAINT, 8)
        b.lathe([(.035, 0), (.083, 0), (.083, .09), (.040, .09), (.036, .105), (0, .108)], (1.17, y, .985), (1, 0, 0), RUBBER, 12, cap=False)
    tube((1.04, SPROCKET[0], SPROCKET[1]), (1.22, SPROCKET[0], SPROCKET[1]), .215, 18).bevel(.012, 1).to(b, PAINT)
    extrude([(IDLER[0] - .52, .66), (IDLER[0] - .05, .72), (IDLER[0] + .08, .80), (IDLER[0], .90), (IDLER[0] - .48, .83)], 'x', 1.04, 1.15).bevel(.010, 1).to(b, PAINT)


def nose(b):
    def half(s):
        # head lamp cluster on its bracket between nose and fender
        b.box((.865, 3.075, 1.235), (.30, .20, .070), PAINT, .014, rot('X', 0))
        b.box((.99, 3.13, 1.17), (.08, .15, .14), PAINT, .012)
        de.lamp(b, (.845, 3.250, 1.185), .092, .13)
        b.box((.845, 3.20, 1.300), (.13, .09, .050), PAINT, .012)
        b.box((.845, 3.247, 1.302), (.10, .010, .028), GLASS, 0)
        # towing hook on the nose edge with its spring catch
        c = V((.525, 3.33, 1.06))
        cube(c + V((0, .01, -.005)), (.15, .13, .15)).bevel(.020, 2).to(b, PAINT)
        b.pipe(round_path([c + V((0, .06, -.04)), c + V((0, .145, -.05)), c + V((0, .150, .075)), c + V((0, .03, .095))], .05, 4), .026, STEEL, 8)
        b.box(c + V((0, -.09, .085)), (.030, .22, .020), PAINT, .004, GR)
        # ice cleats racked on the glacis
        for i in range(4):
            for j in range(3):
                de.grouser(b, glacis(.095 + i * .158, .33 + j * .165), GN, GD, .125)
        b.box(glacis(.330, .225, .012), (.64, .020, .034), PAINT, .004, GR)
        b.box(glacis(.330, .765, .012), (.64, .020, .034), PAINT, .004, GR)
        craft.lid(b, V((.55, 2.90, .695)), V((0, .66, -.75)), (1, 0, 0), .15, .15, .07, .014)
    b.both(half)
    b.pipe([glacis(-1.04, .055, .012), glacis(1.04, .055, .012)], .012, PAINT, 6)


def roof(b):
    # driver, right: three periscopes before his hatch
    for x, t, d in ((.655, .100, 0), (.915, .165, 33), (.405, .175, -33)):
        b.mx = Matrix.Translation(GB + V((x, 0, 0)) + HD * t) @ rot('X', -math.degrees(math.atan2(HN.y, HN.z))).to_4x4()
        periscope(b, (0, 0, -.004), .18, .085, .080, d)
        b.mx = Matrix.Identity(4)
    for x in (.02, -.20):
        b.lathe([(.055, 0), (.050, .020), (0, .024)], GB + V((x, 0, 0)) + HD * .30, HN, PAINT, 14, cap=False)
    # the splash strips that keep water and bullets off the ring
    for s in (-1, 1):
        for a0, a1 in ((38, 52), (54, 68)):
            pts = [V((s * math.sin(math.radians(a0 + (a1 - a0) * k / 5)) * 1.545, .15 + math.cos(math.radians(a0 + (a1 - a0) * k / 5)) * 1.545, 1.578)) for k in range(6)]
            b.pipe(pts, .018, PAINT, 5)
    # the left corner's raised stowage lid
    craft.lid(b, (-1.24, 1.60, 1.564), (0, 0, 1), (0, 1, 0), .25, .42, .05, .040)


def engine(b):
    def on(x, y, h=0.0):
        return V((x, y, deck(y) + h))
    z = 1.755
    # the lift-off engine roof: one plate with the cooling grille let in, screws round it
    p = extrude([(-1.10, -1.90), (1.10, -1.90), (1.10, -3.20), (1.02, -3.29), (-1.02, -3.29), (-1.10, -3.20)][::-1], 'z', z - .03, z + .020)
    p.cut(span((-.585, -2.215, z - .05), (.585, -3.135, z + .05)), mat=DARK).bevel(.008, 1).to(b, PAINT)
    b.span((-.585, -2.215, z - .024), (.585, -3.135, z - .018), DARK)
    for k in range(20):                                                   # the grille: slats on edge, two cross bars, its rim
        b.box((0, -2.240 - k * .0458, z + .002), (1.16, .009, .034), PAINT, 0, rot('X', 28))
    for x in (-.29, 0, .29):
        b.span((x - .010, -2.215, z - .012), (x + .010, -3.135, z + .024), PAINT)
    b.pipe([(-.595, -2.205, z + .024), (.595, -2.205, z + .024), (.595, -3.145, z + .024), (-.595, -3.145, z + .024), (-.595, -2.205, z + .024)], .013, PAINT, 5)
    b.bolts([(s * x, y, z + .020) for s in (-1, 1) for x, y in ((1.03, -2.18), (1.03, -2.64), (1.03, -3.10), (.68, -3.20), (.25, -3.20), (.88, -1.98))], (0, 0, 1), .020, .014, STEEL)
    for x, y, r in ((.61, -2.02, .095), (.24, -2.10, .060), (-.73, -3.18, .075)):
        b.lathe([(r, 0), (r, .016), (r * .84, .026), (0, .028)], (x, y, z + .018), (0, 0, 1), PAINT, 18, cap=False)
        b.box((x, y, z + .052), (r * 1.2, .020, .016), STEEL, 0)
    craft.lid(b, (-.45, -2.04, z + .018), (0, 0, 1), (1, 0, 0), .11, .50, .05, .012)

    def half(s):
        # round filler covers beside the bustle, hinge plates
        b.lathe([(.118, 0), (.118, .018), (.100, .028), (0, .030)], on(.86, -1.67), (0, .07, 1), PAINT, 22, cap=False)
        b.box(on(.86, -1.67, .040), (.020, .17, .020), STEEL, 0)
        craft.lid(b, on(.84, -1.90, .012), (0, 0, 1), (1, 0, 0), .17, .11, .025, .014)
        # tow cable: eye over the fender by the turret, along the edge, over the stern
        y0 = .66
        pts = [V((1.46, y0, 1.610)), V((1.46, .10, 1.612)), V((1.335, -.35, 1.605)), V((1.33, -.80, 1.620)), on(1.265, -1.35, .035), on(1.25, -1.95, .030), V((1.26, -2.55, 1.780)), V((1.245, -2.72, 1.850)), V((1.225, -3.15, 1.850)),
               V((1.16, -3.40, 1.800)), V((1.10, -3.475, 1.62)), V((1.03, -3.43, 1.30)), V((1.00, -3.35, 1.00)), V((.99, -3.285, .82))]
        b.pipe(round_path(pts, .12, 2), .019, STEEL, 6)
        b.lathe([(.034, -.016), (.066, -.016), (.066, .016), (.034, .016), (.034, -.016)], (1.46, y0 + .05, 1.606), (0, 0, 1), STEEL, 16, cap=False)
        for q in (on(1.265, -1.38, .035), on(1.25, -1.95, .030), V((1.235, -2.98, 1.845))):
            b.box(q, (.085, .035, .055), PAINT, .010)
        b.box((1.395, -.35, 1.60), (.10, .04, .05), PAINT, .010)
    b.both(half)


def stern(b):
    n = V((0, -1, .205)).normalized()
    u = V((0, .205, 1)).normalized()
    u = V((0, -.205 * -1, 1)).normalized()
    u = (V((0, back(1.5) - back(.9), .6))).normalized()
    n = V((0, -u.z, u.y))
    R = Matrix((V((1, 0, 0)), -n, u)).transposed()

    def at(x, z, h=0.0):
        return V((x, back(z), z)) + n * h
    # left: the big stowage box with two strap catches; right: the round cover of the fording cap
    cube(at(-.595, 1.440, .085), (.85, .19, .43), R).bevel(.018).to(b, PAINT)
    cube(at(-.595, 1.625, .088), (.87, .205, .060), R).bevel(.012).to(b, PAINT)
    for x in (-.83, -.34):
        b.box(at(x, 1.560, .192), (.030, .014, .17), STEEL, .004, R)
        b.box(at(x, 1.185, .060), (.10, .10, .085), PAINT, .012, R)
    b.lathe([(.170, 0), (.170, .050), (.160, .064), (0, .068)], at(.615, 1.395), n, PAINT, 24, cap=False)
    b.box(at(.615, 1.45, .074), (.022, .018, .15), STEEL, .004, R)
    for x in (.55, .68):
        b.box(at(x, 1.225, .035), (.055, .07, .060), PAINT, .010, R)
    # middle: the gun's travelling clamp folded down, trailer coupling
    for s in (-1, 1):
        b.pipe([at(s * .12, 1.655, .05), at(s * .105, 1.42, .09), at(s * .12, 1.18, .05)], .026, PAINT, 8)
    b.lathe([(.064, -.03), (.092, -.03), (.092, .03), (.064, .03), (.064, -.03)], at(0, 1.33, .09), n, PAINT, 22, cap=False)
    b.pipe(round_path([at(-.125, 1.24, .03), at(-.125, 1.02, .05), at(.125, 1.02, .05), at(.125, 1.24, .03)], .10, 4), .018, PAINT, 7)
    cube(at(0, .735, .035), (.27, .09, .19), R).bevel(.030, 3).to(b, PAINT)
    b.bolts([at(x, z, .080) for x in (-.095, .095) for z in (.675, .795)], n, .017, .014, STEEL)
    for dz in (-.045, .045):
        b.box(at(0, .735 + dz, .125), (.095, .13, .024), STEEL, .008, R)
    b.cyl(at(0, .655, .150), at(0, .850, .150), .018, STEEL, 8)
    # convoy lights, sockets, drain plugs
    for x, z, w, h in ((.935, 1.505, .10, .12), (.935, 1.30, .10, .075), (.34, 1.20, .07, .13), (.20, 1.49, .07, .09), (.22, .93, .07, .09), (-.205, .86, .09, .13), (-.52, .83, .10, .14), (.68, .92, .17, .07)):
        b.box(at(x, z, .020), (w, .045, h), PAINT, .010, R)
    for x, z in ((.43, 1.065), (.92, 1.065)):
        b.lathe([(.030, 0), (.030, .030), (.020, .034), (0, .034)], at(x, z), n, LAMP, 12, cap=False)

    def half(s):
        # slanting guard from the roof to the fender, lamps behind it, towing hook, mud flap
        p0, p1 = V((1.20, -3.33, 1.735)), V((1.60, -3.30, 1.285))
        d = (p1 - p0).normalized()
        k = V((d.z, 0, -d.x)) * -1
        bridge([[p + k * .030 + V((0, .05, 0)), p - k * .030 + V((0, .05, 0)), p - k * .030 - V((0, .075, 0)), p + k * .030 - V((0, .075, 0))] for p in (p0, p1)]).bevel(.008, 1).to(b, PAINT)
        b.hexa([(1.05, -3.30, 1.262), (1.60, -3.30, 1.262), (1.60, -3.26, 1.262), (1.05, -3.26, 1.262), (1.05, -3.30, 1.70), (1.235, -3.30, 1.70), (1.235, -3.26, 1.70), (1.05, -3.26, 1.70)], PAINT)
        for x, z, r, m in ((1.245, 1.375, .078, LAMP), (1.405, 1.290, .052, GLASS)):
            b.lathe([(r * .9, -.03), (r, .0), (r, .040), (r * .88, .046), (r * .86, .034)], (x, -3.30, z), (0, -1, 0), PAINT, 16, cap=False)
            b.lathe([(r * .87, .036), (0, .044)], (x, -3.30, z), (0, -1, 0), m, 14, cap=False)
        bridge([[(1.035, y, z), (1.640, y, z), (1.640, y + .014, z), (1.035, y + .014, z)] for y, z in ((-3.262, 1.258), (-3.300, 1.17), (-3.300, .47))]).to(b, RUBBER)
        for z in (1.165, .735, .665):
            b.box((1.337, -3.302, z), (.60, .012, .026), PAINT, 0)
        c = at(.985, .78, .0)
        cube(c + n * .05, (.095, .14, .22), R).bevel(.018, 2).to(b, PAINT)
        b.pipe(round_path([c + n * .10 + u * .07, c + n * .185 + u * .05, c + n * .185 - u * .12, c + n * .06 - u * .17], .06, 4), .027, STEEL, 8)
    b.both(half)


# --- turret ----------------------------------------------------------------------------------------------------
# Half the outline of the casting in plan at its lower crease, from the nose round to the stern; under it the foot on the ring.
CREASE = [(0, 1.690), (.42, 1.690), (.80, 1.600), (1.085, 1.300), (1.275, .920), (1.375, .470), (1.380, -.020), (1.275, -.470), (1.010, -.900), (.600, -1.190), (0, -1.310)]
CREASE_Z = [1.690, 1.690, 1.690, 1.690, 1.690, 1.690, 1.700, 1.735, 1.800, 1.850, 1.865]
FOOT = CREASE[:6] + [(1.345, -.020), (1.145, -.400), (.840, -.680), (.440, -.800), (0, -.830)]


def face(z):
    """Where the turret's flat front lies at height z."""
    return 1.690 - (z - 1.69) * .50


def oval(w, z0, z1, n=32, p=4.5):
    """A rectangle with round corners, seen from ahead: [(x, z)]."""
    o = []
    for i in range(n):
        a = math.tau * (i + .5) / n
        k = (abs(math.cos(a)) ** p + abs(math.sin(a)) ** p) ** (-1 / p)
        o.append((w * math.cos(a) * k, (z0 + z1) / 2 + (z1 - z0) / 2 * math.sin(a) * k))
    return o


class Turret(Casting):
    def __init__(self):
        super().__init__(RING, (), (), 0, 2.0, None, None)

    def shell(self):
        def ring(half, z):
            r = [V((x, y, h)) for (x, y), h in zip(half, z)]
            return r + [V((-p.x, p.y, p.z)) for p in r[-2:0:-1]]
        out = []                                                          # the way out of the crease, square to it
        full = CREASE[1::-1][:1] + CREASE
        for i in range(len(CREASE)):
            a = V((*(CREASE[i - 1] if i else (-CREASE[1][0], CREASE[1][1])), 0))
            c = V((*(CREASE[i + 1] if i + 1 < len(CREASE) else (-CREASE[-2][0], CREASE[-2][1])), 0))
            d = (c - a).normalized()
            out.append(V((-d.y, d.x, 0)))

        def inset(z, extra=0.0):
            r = []
            for i, ((x, y), n) in enumerate(zip(CREASE, out)):
                k = (z - CREASE_Z[i]) * (.50 if i < 8 else .50 + (i - 7) * .05) + extra
                r.append((x - n.x * k, y - n.y * k))
            return r
        low = [1.598] * len(FOOT)
        rings = [ring(FOOT, low), ring(CREASE, CREASE_Z), ring(inset(1.98), [1.98] * 11), ring(inset(2.235), [2.235] * 11), ring(inset(2.345, .018), [2.345] * 11), ring(inset(2.390, .10), [2.390] * 11)]
        top = inset(2.39, .10)
        for k, z in ((.72, 2.402), (.30, 2.404)):
            rings.append(ring([(x * k, .12 + (y - .12) * k) for x, y in top], [z] * 11))
        rings = [[V((p.x * 1.008, .2 + (p.y - .2) * 1.008, p.z)) for p in r] for r in rings]
        s = bridge(rings[::-1]).subsurf(2)
        s.apply()
        return s


CAST = Turret()
skin = CAST.skin


def top(x, y):
    return CAST.top(x, y)[0].z


def side_at(y, z, h=0.0):
    """The casting's right flank at y and z, h out of it; and the way out."""
    p, n = CAST.ray((3, y, z), (-1, 0, 0))
    return p + n * h, n


def turret():
    t = Part("Turret", RING)
    shell = CAST.shell()
    shell.cut(extrude([(x, z) for x, z in oval(.725, 1.640, 2.290)], 'y', .95, 2.2), mat=DARK)
    shell.to(t, PAINT)
    t.lathe([(1.02, -.035), (1.02, .140)], (0, RING.y, 1.600), (0, 0, 1), DARK, 30, cap=False)
    joint(t)
    finder(t)
    t.both(lambda s: sides(t, s))
    roof_gear(t)
    basket(t)
    return t


def joint(t):
    """The bolted frame round the gun's opening and the canvas from it to the mantlet."""
    a, c = oval(.752, 1.612, 2.322, 40), oval(.726, 1.632, 2.296, 40)
    fr = lambda o, h: [V((x, face(z) + h, z)) for x, z in o]
    bridge([fr(a, -.20), fr(a, .020), fr(c, .024), fr(c, -.20)]).to(t, PAINT)
    t.bolts([V((x, face(z) + .022, z)) for x, z in oval(.739, 1.622, 2.309, 26)], V((0, 1, .5)).normalized(), .011, .010, STEEL)
    g = oval(.712, 1.628, 2.222, 40, 4.0)
    rings = []
    for f, puff in ((0, -.004), (.12, .020), (.28, .004), (.42, .022), (.58, .002), (.74, .018), (.90, .004), (1, 0)):
        r = []
        for i, ((x0, z0), (x1, z1)) in enumerate(zip(oval(.745, 1.620, 2.314, 40), g)):
            y1 = max(1.60 + max(0, z1 - 1.86) * .50, face(z1) + .012)
            y0 = face(z0) + .002
            m = V((x0, 0, z0 - 1.96)).normalized()
            long = min(1, (y1 - y0) / .3)
            r.append(V((x0 + (x1 - x0) * f, y0 + (y1 - y0) * f, z0 + (z1 - z0) * f)) + m * (puff * long + .004 * math.sin(i * 2.3 + f * 8) * long))
        rings.append(r)
    b = bridge(rings).subsurf(1)
    b.apply()
    b.crumple(.014, .10, 2).decimate(.4).to(t, CANVAS)


def finder(t):
    """The two armoured ears of the optical range finder, each with its window ahead and a bolted round cover outside."""
    def ear(s):
        c = V((.985, 1.120, 2.238))
        o = extrude([(c.y + math.cos(math.radians(a)) * .142, c.z + math.sin(math.radians(a)) * .142) for a in range(0, 360, 15)], 'x', .55, c.x)
        o.taper(lambda q: q.x < .7, (1, .55, .55), (.55, 1.05, c.z))
        o.bevel(.014, 2, 50).to(t, PAINT)
        t.lathe([(.125, 0), (.125, .010), (.118, .016), (0, .018)], c, (1, 0, 0), PAINT, 24, cap=False)
        t.bolts([c + V((.016, math.cos(k * math.tau / 10) * .104, math.sin(k * math.tau / 10) * .104)) for k in range(10)], (1, 0, 0), .011, .010, STEEL)
        # the window in its hood, looking ahead
        h = cube((.860, 1.245, 2.235), (.120, .10, .200))
        h.cut(cube((.860, 1.295, 2.235), (.088, .06, .165)), mat=DARK).bevel(.010, 2).to(t, PAINT)
        t.box((.860, 1.268, 2.235), (.086, .006, .163), GLASS, 0)
        q, n = side_at(.915, 2.21)
        for z in (2.165, 2.285):                                          # clips for its cover
            q, n = side_at(.915, z)
            t.box(q + n * .018, (.05, .095, .05), PAINT, .010, rot('Y', 27))
    t.both(ear)


def sides(t, s):
    for y0, y1, z in ((1.20, .79, 1.855), (.69, .17, 1.855), (.02, -.44, 1.825)):        # grab rails for the infantry
        a, n = side_at(y0, z)
        c, m = side_at(y1, z)
        mid, k = side_at((y0 + y1) / 2, z)
        t.pipe(round_path([a - n * .01, a + n * .058 + V((0, 0, .025)), mid + k * .058 + V((0, 0, .025)), c + m * .058 + V((0, 0, .025)), c - m * .01], .05, 3), .0135, PAINT, 6)
    # lifting eye beside the gun
    p, n = skin(s * 0 + 33, 2.05)
    t.lathe([(.018, -.02), (.046, -.02), (.046, .02), (.018, .02), (.018, -.02)], p + n * .035, V((n.y, -n.x, 0)), PAINT, 14, cap=False)
    t.box(p + n * .0, (.05, .05, .05), PAINT, .010)
    # four smoke dischargers on their rail, fanned
    ys = (.00, -.195, -.390, -.575)
    for k, y in enumerate(ys):
        q, n = side_at(y, 2.225)
        d = V((.30 + .13 * k, .72 - .13 * k, .62)).normalized()
        p = q + n * .062 + V((0, 0, .035))
        de.discharger(t, p, d, .041, .27)
        t.cyl(q - n * .01 - V((0, 0, .04)), p - d * .10, .024, PAINT, 8)
    rail_ = [side_at(y, 2.145, .036)[0] for y in (.06, -.19, -.39, -.64)]
    for a, c in zip(rail_, rail_[1:]):
        m, d = (a + c) / 2, c - a
        t.box(m, (.075, d.length + .01, .022), PAINT, 0, rot('Z', math.degrees(math.atan2(-d.x, d.y))))
    for y in (-.02, -.54):
        q, n = side_at(y, 2.115)
        t.box(q + n * .022, (.06, .05, .07), PAINT, .010, rot('Y', 27))
    if s < 0:                                                              # the port for empty cases
        q, n = side_at(-.19, 1.955)
        craft.lid(t, q, n, (0, 1, 0), .195, .29, .095, .020, seg=6)
        for y in (-.045, .0):
            p, n = side_at(y, 1.955)
            t.box(p + n * .012, (.030, .035, .11), PAINT, .006, rot('Y', 27))
    # aerial on the shoulder, its guard
    x, y = .755, -.665
    z = top(x, y)
    t.lathe([(.085, -.08), (.085, .016), (.066, .026), (.042, .032), (.042, .075), (.026, .09), (.030, .125), (.018, .18), (.007, .24)], (x, y, z), (0, 0, 1), DARK, 12, cap=False)
    t.cyl((x, y, z + .22), (x, y - .05, 4.35), .006, DARK, 4)


def star(t, c, r):
    """A lid with its pressed six-armed star."""
    c = V(c)
    t.lathe([(r, 0), (r, .020), (r - .014, .032), (0, .036)], c, (0, 0, 1), PAINT, 24, cap=False)
    for k in range(6):
        a = math.tau * k / 6 + .3
        d, e = V((math.cos(a), math.sin(a), 0)), V((-math.sin(a), math.cos(a), 0))
        h = V((0, 0, .036))
        for q in (-1, 1):
            t.pipe([c + h + d * r * .24 + e * r * .15 * q, c + h + d * r * .72 + e * r * .10 * q, c + h + d * r * .83], .010, PAINT, 4)
    t.lathe([(.030, 0), (.024, .016), (0, .018)], c + V((0, 0, .034)), (0, 0, 1), PAINT, 10, cap=False)


def cupola(t, c, r, blocks):
    """Low collar with glass blocks under a broad ring, the lid in it."""
    c = V(c)
    t.lathe([(r - .035, -.05), (r - .035, .012), (r - .060, .016), (r - .060, .085)], c, (0, 0, 1), PAINT, 26, cap=False)
    for k in range(blocks):
        a = 360 * k / blocks
        q = c + rot('Z', -a) @ V((0, r - .068, .050))
        t.box(q, (.165, .070, .072), PAINT, .008, rot('Z', -a))
        t.box(q + rot('Z', -a) @ V((0, .037, .002)), (.130, .006, .046), GLASS, 0, rot('Z', -a))
    t.lathe([(r - .070, .085), (r - .008, .085), (r, .092), (r, .108), (r - .010, .116), (r - .115, .120), (r - .125, .100)], c, (0, 0, 1), PAINT, 24, cap=False)
    star(t, c + V((0, 0, .098)), r - .122)


def roof_gear(t):
    z = 2.400
    # the raised roof plate round both hatches
    craft.lid(t, (.02, .070, z - .006), (0, 0, 1), (0, 1, 0), 1.93, 1.12, .26, .020, seg=6)
    z += .014
    c = V((.510, -.065, z))                                               # commander, right
    cupola(t, c, .415, 8)
    t.cyl(c + V((.16, -.33, .125)), c + V((-.02, -.37, .125)), .022, PAINT, 10)
    t.box(c + V((.07, -.27, .128)), (.10, .17, .024), PAINT, .006, rot('Z', 12))
    l = V((-.590, -.010, z))                                              # loader, left, the MG3 on its ring
    cupola(t, l, .385, 5)
    t.cyl(l + V((-.10, -.325, .125)), l + V((.10, -.325, .125)), .022, PAINT, 10)
    t.box(l + V((0, -.25, .128)), (.10, .17, .024), PAINT, .006)
    mg.mg3(t, l + V((.03, .335, .112)))
    for x, y, d in ((-.60, .475, 0), (-.83, .375, -38)):                  # his two periscopes, the gunner's far ahead
        periscope(t, (x, y, z - .002), .175, .080, .085, d)
    periscope(t, (.600, .910, top(.60, .91) - .004), .18, .085, .100)
    # TRP 2A: the commander's panoramic sight, a tilted head on a round foot
    x, y = .675, .470
    t.lathe([(.145, -.01), (.145, .012), (.120, .022), (.095, .060), (.080, .066)], (x, y, z), (0, 0, 1), PAINT, 26, cap=False)
    h = extrude([(y - .075, z + .055), (y + .070, z + .055), (y + .078, z + .195), (y + .040, z + .240), (y - .030, z + .240), (y - .070, z + .180)], 'x', x - .070, x + .070)
    h.cut(cube((x, y + .075, z + .140), (.100, .060, .090)), mat=DARK).bevel(.016, 3).to(t, PAINT)
    t.box((x, y + .052, z + .140), (.098, .006, .088), GLASS, 0)
    # the front sight post, plugs in the roof, two flat lids behind the hatches
    for x, y in ((0, .905), (.01, -.60), (-.19, -.62), (.51, -.80)):
        h = top(x, y)
        t.lathe([(.030, -.01), (.030, .012), (.020, .018), (0, .018)], (x, y, h), (0, 0, 1), STEEL, 10, cap=False)
    t.box((.0, 1.02, top(0, 1.02) + .030), (.030, .050, .070), PAINT, .008)


def basket(t):
    """Two wire baskets round the bustle with a bin between them."""
    z0, z1 = 2.005, 2.385
    # the back edge in plan: straight along the flank, round the corner, bowed across the stern
    def rim(s, z):
        k = (z - z0) / (z1 - z0)
        y = -.965 + .135 * k                                              # its front frame leans with the casting
        b = .085 * k                                                      # and its back leans in
        p = [(.945, y), (.945, -1.38 + b * .4), (.895, -1.515 + b), (.780, -1.620 + b), (.600, -1.700 + b), (.420, -1.750 + b), (.200, -1.790 + b)]
        return [V((s * x, q, z)) for x, q in p]

    for s in (-1, 1):
        levels = [rim(s, z0 + (z1 - z0) * k / 3) for k in range(4)]
        for k, r in enumerate(levels):
            t.pipe(round_path(r, .08, 2), .0135 if k in (0, 3) else .0095, PAINT, 6)
        for i in range(len(levels[0])):
            if i != 2:
                t.pipe([levels[0][i], levels[3][i]], .011, PAINT, 5)
        # the front frame: bars along the casting, tied to it
        for r in (levels[0], levels[3]):
            t.pipe([r[0], V((s * .20, r[0].y - .01, r[0].z))], .012, PAINT, 6)
        for x in (.90, .30):
            a, n = CAST.ray((s * x * .9, -3, 2.05), (0, 1, 0))
            t.cyl(a - n * .01, V((s * x, levels[0][0].y - .01, 2.01)), .015, PAINT, 6)
        for r, h in ((levels[0], 2.02), (levels[3], 2.34)):
            a, n = CAST.ray((s * 3, -.80, h), (-s, 0, 0))
            t.pipe([a - n * .01, r[0]], .015, PAINT, 6)
        # floor: bars from the casting to the rim, mesh of thin wires across
        fl = levels[0]
        for x in (.28, .36, .44, .52, .60, .68, .76, .84, .915):
            yb = [a.lerp(c, (x - abs(a.x)) / (abs(c.x) - abs(a.x))) for a, c in zip(fl[1:], fl[2:]) if abs(c.x) <= x <= abs(a.x)]
            e = yb[0].y if yb else -1.45
            t.pipe([V((s * x, -.97, z0 - .006)), V((s * x, e, z0 - .006))], .007, PAINT, 3)
        for y in (-1.10, -1.24, -1.38, -1.52, -1.64):
            e = .94 if y > -1.40 else .89 if y > -1.5 else .74 if y < -1.6 else .86
            t.pipe([V((s * .20, y, z0 - .012)), V((s * e, y, z0 - .012))], .007, PAINT, 3)
    # what the crew carries in them: tarpaulin right, camouflage net left
    craft.cloth(t, (.555, -1.31, 2.115), (.58, .42, .21), .045, .16, 5, CANVAS, .26)
    craft.cloth(t, (-.56, -1.30, 2.125), (.60, .42, .24), .060, .09, 2, CANVAS, .26)
    # the bin in the middle
    k = extrude([(-1.00, 1.900), (-1.765, 1.965), (-1.795, 2.000), (-1.705, 2.440), (-1.18, 2.440), (-.94, 2.395)], 'x', -.185, .185)
    k.bevel(.014).to(t, PAINT)
    extrude([(-1.19, 2.438), (-1.72, 2.438), (-1.735, 2.405), (-1.745, 2.410), (-1.735, 2.460), (-1.18, 2.462)], 'x', -.198, .198).bevel(.005, 1).to(t, PAINT)
    for x in (-.11, .11):
        t.box((x, -1.755, 2.360), (.030, .020, .120), STEEL, .004, rot('X', 11))
        t.cyl((x - .05, -1.18, 2.466), (x + .05, -1.18, 2.466), .013, PAINT, 7)


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # the mantlet: a broad casting whose front is hipped like a roof, its ridge at the gun's height
    def r(y, w, z0, z1, p=4.5, back_=0.0):
        return [V((x, y - abs(zz - z) * back_, zz)) for x, zz in oval(w, z0, z1, 32, p)]
    m = bridge([r(2.145, .400, z - .030, z + .030, 6), r(1.985, .640, 1.662, 2.142, 7), r(1.935, .672, 1.638, 2.180, 6), r(1.860, .695, 1.622, 2.208), r(1.760, .708, 1.622, 2.218), r(1.42, .700, 1.650, 2.200), r(1.20, .62, 1.72, 2.12)])
    m.to(g, PAINT)
    g.lathe([(.200, 2.03), (.200, 2.125), (.186, 2.142), (.150, 2.146)], (0, 0, z), (0, 1, 0), PAINT, 24, cap=False)
    for a in (40, 140, 220, 320):
        q = V((math.cos(math.radians(a)) * .178, 2.145, z + math.sin(math.radians(a)) * .178))
        g.lathe([(.032, -.03), (.032, .020), (.022, .026), (0, .026)], q, (0, 1, 0), STEEL, 10, cap=False)
    # coaxial MG3 left of the gun, the gunner's telescope right
    for x, zz, k in ((-.425, z + .075, .030), (.370, z, .024)):
        g.lathe([(.056, -.10), (.056, .010), (.048, .020), (k, .020), (k * .9, -.03), (0, -.03)], (x, 2.115, zz), (0, 1, 0), PAINT, 18, cap=False)
        g.lathe([(k * .9, -.026), (0, -.024)], (x, 2.115, zz), (0, 1, 0), GLASS if x > 0 else DARK, 12, cap=False)
    for x, zz in ((-.455, 1.790), (.440, 1.765)):
        g.box((x, 2.045, zz), (.045, .05, .11), PAINT, .010, rot('Y', 20))
    # lugs of the searchlight's bracket, lifting eye
    for x in (-.155, -.455):
        for y, zz in ((2.005, 2.140), (1.845, 2.222)):
            g.box((x, y, zz), (.060, .075, .055), PAINT, .012, rot('X', -32))
            g.cyl((x - .042, y, zz + .022), (x + .042, y, zz + .022), .013, STEEL, 7)
    g.pipe(round_path([V((0, 2.02, 2.10)), V((0, 2.00, 2.235)), V((0, 1.89, 2.275)), V((0, 1.87, 2.19))], .05, 3), .019, PAINT, 7)
    # L7A3: heat sleeve in clamped lengths, the fume extractor off the middle, bare muzzle
    prof = [(.150, 2.12), (.150, 2.22), (.137, 2.235), (.134, 2.79), (.142, 2.80), (.142, 2.84), (.112, 2.855), (.110, 3.22), (.120, 3.225), (.120, 3.255), (.126, 3.262), (.138, 3.285), (.138, 3.80), (.126, 3.822), (.118, 3.83),
            (.118, 3.845), (.123, 3.85), (.123, 4.00), (.101, 4.012), (.099, 4.47), (.078, 4.53), (.076, 4.66), (.099, 4.72), (.097, 5.63), (.074, 5.74), (.073, 5.80), (.079, 5.805), (.079, 6.00)]
    barrel(g, prof, 0, z, PAINT, 20, .0525)
    for y, k in ((2.42, .136), (2.60, .135), (3.35, .138), (3.74, .138), (4.10, .100), (4.38, .099), (4.80, .099), (5.18, .098), (5.55, .098)):
        g.lathe([(k - .001, y - .016), (k + .007, y - .010), (k + .007, y + .010), (k - .001, y + .016)], (0, 0, z), (0, 1, 0), STEEL if y > 3.9 else PAINT, 18, cap=False)
        if y > 3.9:
            g.box((0, y, z - k - .010), (.030, .040, .020), STEEL, .003)
    for y in (3.885, 3.965):
        g.bolts([(math.cos(a) * .123, y, z + math.sin(a) * .123) for a in (.35, -.35, math.pi - .35, math.pi + .35)], (0, 1, 0), .012, .014, STEEL)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, HN, .262, (100, 170, .03), "wheel", .030, .018, grip=None, reach=1.02)
    return [(shut, None), (open_, None)]


def parts():
    face_ = [(.95, -.004), (.90, -.026), (.66, -.050), (.60, -.046), (.56, -.016), (.40, -.010), (.36, .030), (.24, .042), (.20, .020), (0, .022)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[3], WHEEL_Z, WHEEL_R, .170, .11, face_, .050, 20, 6), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .155, .11, [(.94, -.01), (.66, -.045), (.60, -.02), (.34, -.02), (.3, .025), (0, .035)], .030, 22, 8), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .195, 11, .66, .04), None), (shoe(.160, TRACK_W, True, True, .080), None), (turret(), None), (gun(), "Turret")] + openings()

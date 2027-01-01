"""Flakpanzer Gepard of the Bundeswehr's army air defence, 1988: a lengthened Leopard 1 hull under a tall turret with a
35 mm gun in a pod on either side, the tracking radar in its round housing in front and the search radar on the back.
Shape from a model maker's side drawing straightened by hand, and from photographs of parade and museum vehicles, only
looked at; published sizes: 7.68 m over the guns, 6.85 m hull, 3.27 m wide, 3.0 m to the turret roof, 660 mm wheels.
"""
import craft
import de
from craft import Part, cube, span, tube, ball, extrude, bridge, rounded
from kit import *
from de import CAMO, LOOK, SIGN

NAME, SIZE = "gepard", 2048
RING = V((0, .05, 1.56))
TRUNNION = V((0, -.20, 2.40))
MUZZLE = V((.93, 3.70, 2.40))
RADAR = V((0, -1.97, 3.13))
DISH = V((0, -1.97, 3.66))
WHEEL_R, WHEEL_Z = .330, .380
WHEEL_Y = [1.93, 1.21, .50, -.25, -.97, -1.66, -2.35]
IDLER, SPROCKET = (2.83, .72, .285), (-2.95, .73, .262)
ROLLERS = [2.05, .82, -.62, -2.02]
TRACK_X, TRACK_W = 1.355, .54
HALF = 1.625
TEXTS = {"gepard_number.png": "52"}
SIGNS = {"gepard_cross.png": de.cross}
DECALS = [("gepard_cross.png", .86, 2.72, .32, .32, .9)]
SPOTS = {"Muzzle": ("Gun", MUZZLE), "MuzzleL": ("Gun", V((-.93, 3.70, 2.40)))}
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=84, pitch=.160, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), IDLER] + [(y, .945, .075) for y in ROLLERS] + [SPROCKET], half=.046, sag=.012))
VIEW, VIEW_Z = 1.05, 1.70
GA, GB = V((0, 3.46, .97)), V((0, 2.26, 1.530))                     # the glacis
GD = (GB - GA).normalized()
GN = V((0, GD.z, -GD.y))
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))
HATCH = V((.77, 1.90, 1.530))
VIEWS = dict(dishf=((1.9, 1.6, 4.3), (0, -1.9, 3.6), 38), dishb=((-1.5, -5.6, 4.0), (0, -1.9, 3.4), 38), eye=((.77, 1.84, 1.90), (.77, 3.0, 1.60), 80), eyed=((.77, 1.84, 1.90), (.77, 2.28, 1.28), 80), over=((2.6, 3.9, 3.2), (.7, 1.9, 1.5), 50), turret=((-3.0, 4.0, 3.9), (0, .2, 2.3), 48), turret_r=((3.4, 3.0, 2.6), (.2, .3, 2.3), 48),
             turret_b=((2.6, -4.6, 4.3), (0, -.6, 2.6), 50), top=((-1.6, 1.9, 5.6), (0, -.4, 2.7), 46), stern=((-2.6, -6.0, 2.6), (0, -3.0, 1.2), 44), nose=((2.4, 6.2, 2.4), (.2, 2.9, 1.1), 42), gear=((4.4, 1.2, 1.0), (1.4, .4, .8), 50))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


def deck(y):
    """The hull's roof: level round the turret, climbing behind it to the engine's deck."""
    return 1.53 if y > -.9 else 1.53 + (-.9 - y) / 1.05 * .235 if y > -1.95 else 1.765


def body():
    b = Part("Body")
    prof = [(3.46, .97), (2.26, 1.53), (-.9, 1.53), (-1.95, 1.765), (-3.36, 1.765), (-3.50, 1.58), (-3.50, 1.10), (-3.22, .58), (-2.95, .47), (2.90, .44), (3.28, .70)]
    hull = extrude(prof, 'x', -HALF, HALF)
    for s in (-1, 1):
        hull.cut(extrude([(4.4, .2), (4.4, 1.02), (3.0, 1.15), (-4.4, 1.15), (-4.4, .2)], 'x', *sorted((s * 1.055, s * 2.4))))
        hull.slice((s * HALF, 0, 1.30), (.27 * s, 0, .215))                 # the sides lean in above the fender's edge
    hull.bevel(.016).to(b, PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    nose(b)
    roof(b)
    tail(b)
    b.lathe([(1.36, -.02), (1.36, .030), (1.10, .034)], (RING.x, RING.y, 1.53), (0, 0, 1), PAINT, 40, cap=False)
    cut(b, HATCH, V((0, 0, 1)), .275, .05, .05)
    return b


def lean(z):
    return HALF - (z - 1.30) * .796


def side(b, s):
    # sill with its bolts, and the long boxes of the fender: air filters' grille lids in front, stowage behind
    span((1.58, 2.55, 1.135), (1.640, -3.46, 1.178)).bevel(.010, 1).to(b, PAINT)
    for k in range(9):
        b.bolts([(1.627, 2.3 - k * .62, 1.24)], (1, 0, 0), .013, .009, STEEL)
    n = V((.27, 0, .215)).normalized()
    u = V((-.215, 0, .27)).normalized()
    R = Matrix((V((0, 1, 0)), u, n)).transposed()
    at = lambda y, t, h=0.0: V((HALF, y, 1.30)) + u * t + n * h
    xs = [2.00, 1.28, .56, -.16, -.88]
    for k, (y0, y1) in enumerate(zip(xs, xs[1:])):
        m = (y0 + y1) / 2
        L = y0 - y1 - .02
        extrude(rounded(L, .245, .03), 'z', -.01, .022).turn(Matrix.Translation(at(m, .148)) @ R.to_4x4()).bevel(.008, 1).to(b, PAINT)
        if k in (0, 3) or s < 0 and k == 2:                                # perforated lids over the air filters
            b.box(at(m, .148, .0235), (L - .09, .165, .004), DARK, 0, R)
            for j in range(9):
                b.box(at(m, .148 - .072 + j * .018, .026), (L - .09, .0075, .008), PAINT, 0, R)
            for j in range(7):
                b.box(at(m - (L - .09) / 2 + (L - .09) * j / 6, .148, .027), (.014, .165, .010), PAINT, 0, R)
        else:
            craft.lid(b, at(m, .148, .021), n, u, L - .12, .17, .03, .010)
        for d in (-.24, .24):
            b.box(at(m + d, .268, .020), (.07, .035, .028), PAINT, 0, R)
            b.box(at(m + d, .040, .026), (.045, .05, .022), STEEL, 0, R)
    # the cooling air outlet: a box beside the engine with its deep slats
    y0, y1 = -1.98, -3.34
    o = extrude([(1.20, 1.30), (1.622, 1.30), (1.622, 1.60), (1.53, 1.745), (1.20, 1.768)], 'y', -1.88, -3.44)
    o.slice((1.622, -3.28, 1.5), (.55, -.83, .0)).slice((1.622, -1.98, 1.45), (.45, .89, .0))
    o.bevel(.014).to(b, PAINT)
    b.box((1.6225, (y0 + y1) / 2, 1.455), (.005, 1.22, .265), DARK, 0)
    for k in range(8):
        b.box((1.636, (y0 + y1) / 2, 1.345 + k * .0325), (.040, 1.24, .010), PAINT, 0, rot('Y', 32))
    for y in (-2.045, -2.66, -3.275):
        b.box((1.638, y, 1.455), (.036, .022, .285), PAINT, 0)
    for z in (1.312, 1.598):
        b.box((1.638, (y0 + y1) / 2, z), (.036, 1.25, .016), PAINT, 0)
    # stowed on the slope between: crowbar, shovel handle, tow cable with its clamps
    b.cyl((1.44, -1.02, 1.60), (1.50, -1.84, 1.60), .014, STEEL, 6)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .36, .58, 1.03, 1.13, .088)
        b.lathe([(.14, 0), (.14, .03), (.05, .05), (0, .05)], (1.055, y + .36, .58), (1, 0, 0), PAINT, 10, cap=False)
        if k in (0, 1, 2, 5, 6):
            b.cyl((1.10, y + .08, .52), (1.10, y + .30, 1.02), .036, STEEL, 8)
            b.cyl((1.10, y + .17, .72), (1.10, y + .31, 1.05), .052, PAINT, 8)
        else:
            extrude([(y + .10, .78), (y + .28, .78), (y + .24, .96), (y + .14, .96)], 'x', 1.05, 1.17).bevel(.012, 1).to(b, PAINT)
    for y in ROLLERS:
        b.cyl((1.05, y, .945), (1.19, y, .945), .034, PAINT, 8)
        for x in (1.19, 1.43):
            b.lathe([(.030, 0), (.073, 0), (.073, .075), (.045, .080), (.04, .068), (0, .068)], (x, y, .945), (1, 0, 0), RUBBER, 12, cap=False)
        b.cyl((1.18, y, .945), (1.46, y, .945), .030, PAINT, 8)
    tube((1.04, SPROCKET[0], SPROCKET[1]), (1.20, SPROCKET[0], SPROCKET[1]), .22, 16).to(b, PAINT)
    extrude([(IDLER[0] - .50, .62), (IDLER[0] + .10, .63), (IDLER[0] + .10, .80), (IDLER[0] - .46, .84)], 'x', 1.04, 1.15).to(b, PAINT)


def nose(b):
    def half(s):
        # the front mudguard, one pressed shell: top, rounded brow, cheek that hangs over the idler
        rows = []
        for y, z, low in ((2.30, 1.335, 1.14), (2.62, 1.335, 1.10), (2.92, 1.300, .93), (3.16, 1.205, .83), (3.34, 1.070, .80), (3.46, .900, .82)):
            o = V((0, 0, 1))
            ring = [(1.05, max(z - .26, low)), (1.05, z), (1.30, z + .004), (1.50, z), (1.595, z - .020), (1.640, z - .070), (1.655, (z + low) / 2 - .03), (1.662, low)]
            rows.append([V((x, y, q)) for x, q in ring])
        outer = rows
        t = .020
        inner = [[V((x0 + (t if k < 2 else -t if k > 3 else 0), y - (t if j == len(rows) - 1 else 0), z0 - (t if 0 < k < 6 else 0))) for k, (x0, y, z0) in enumerate(r)] for j, r in enumerate(rows)]
        bridge([r + [V(q) for q in i[::-1]] for r, i in zip(outer, inner)]).bevel(.006, 1, 50).to(b, PAINT)
        b.pipe([V((1.10, 3.462, .905)), V((1.48, 3.462, .905)), V((1.60, 3.460, .885)), V((1.645, 3.455, .83))], .014, RUBBER, 5)
        b.bolts([(1.655, 2.45 + k * .22, 1.06 - k * .045) for k in range(4)], (1, 0, 0), .014, .010, STEEL)
        # head lamp cluster in the corner between guard and glacis
        c = V((.90, 3.20, 1.235))
        de.lamp(b, c, .085, .11)
        b.box(c + V((0, -.08, -.085)), (.06, .09, .12), PAINT, .010)
        c = V((.72, 3.245, 1.165))
        b.lathe([(0, -.07), (.045, -.06), (.050, 0), (.055, .02), (.042, .022), (.040, .008)], c, (0, 1, 0), PAINT, 12, cap=False)
        b.lathe([(.041, .010), (0, .016)], c, (0, 1, 0), GLASS, 12, cap=False)
        b.box(c + V((0, -.03, -.055)), (.04, .06, .08), PAINT, 0)
        b.box((1.16, 3.06, 1.29), (.11, .09, .075), PAINT, .012)
        b.box((1.16, 3.108, 1.295), (.085, .008, .045), LAMP, 0)
        de.mirror(b, (1.34, 2.72, 1.33), .46, 1)
        # towing eye and shackle under it
        cube((.80, 3.395, .90), (.13, .13, .15)).bevel(.016, 1).to(b, PAINT)
        b.pipe(round_path([V((.735, 3.43, .91)), V((.735, 3.49, .79)), V((.865, 3.49, .79)), V((.865, 3.43, .91))], .05, 4), .021, STEEL, 7)
        # ice cleats on the glacis
        for x, y in ((.20, .40), (.20, .62), (.42, .40), (.42, .62)):
            de.grouser(b, glacis(x, y, .006), GN, GD, .125)
    b.both(half)
    craft.lid(b, glacis(0, .98), GN, GD, 1.30, .38, .05, .014)
    b.bolts([glacis(x, t, .014) for x in (-.60, -.30, 0, .30, .60) for t in (.83, 1.13)], GN, .012, .009, STEEL)
    b.pipe(round_path([glacis(-.66, .30), glacis(-.66, .30, .05), glacis(.66, .30, .05), glacis(.66, .30)], .04, 2), .016, PAINT, 6)
    cube((0, 3.395, .855), (.50, .012, .11), rot('X', -33)).to(b, CANVAS)


def roof(b):
    for x, t, d in ((.77, 1.24, 0), (.46, 1.235, -36), (1.08, 1.235, 36)):
        b.mx = Matrix.Translation(glacis(x, t)) @ GR.to_4x4()
        periscope(b, (0, 0, -.004), .21, .11, .10, d)
        b.mx = Matrix.Identity(4)
    # the auxiliary engine's air hood on the left: a smooth blister
    h = ball((-.82, 2.02, 1.53), 1.0, 20, 12).turn(Matrix.Translation((-.82, 2.02, 1.53)) @ Matrix.Diagonal((.34, .36, .15, 1)) @ Matrix.Translation((.82, -2.02, -1.53)))
    h.slice((0, 0, 1.50), (0, 0, -1)).to(b, PAINT)
    b.lathe([(.37, -.02), (.37, .012), (.33, .016)], (-.82, 2.02, 1.528), (0, 0, 1), PAINT, 26, cap=False)
    for k in range(4):
        b.box((-.82, 1.78 + k * .034, 1.606 + k * .012), (.26 + k * .02, .014, .026), DARK, 0, rot('X', 30))
    # engine deck: bolted plates, filler caps, grilles over the fans, tow cables
    n = V((0, 0, 1))
    u = V((0, 1, 0))
    z = 1.763
    craft.lid(b, (0, -2.68, z), n, u, 1.50, 1.14, .06, .016)
    b.bolts([V((x, -2.68 + y, z + .016)) for x in (-.68, -.34, 0, .34, .68) for y in (-.51, .51)] + [V((x, -2.68 + y, z + .016)) for x in (-.70, .70) for y in (-.25, 0, .25)], n, .013, .010, STEEL)
    b.box((0, -2.55, z + .018), (.94, .54, .004), DARK, 0)
    for k in range(14):
        b.box((0, -2.55 - .25 + k * .0385, z + .024), (.94, .012, .014), STEEL, 0)
    for x in (-.47, -.235, 0, .235, .47):
        b.box((x, -2.55, z + .025), (.016, .55, .016), PAINT, 0)
    def half(s):
        for y in (-2.20, -2.95):
            b.lathe([(.10, 0), (.10, .016), (.085, .028), (0, .030)], (1.02, y, z), n, PAINT, 16, cap=False)
            b.box((1.02, y, z + .034), (.11, .026, .016), PAINT, 0)
        b.pipe(round_path([V((.86, -3.14, z)), V((.86, -3.14, z + .075)), V((.86, -3.28, z + .075)), V((.86, -3.28, z))], .03, 3), .016, PAINT, 6)
        p = [V((1.28, -.98, 1.58)), V((1.27, -1.4, 1.675)), V((1.17, -1.92, 1.795)), V((1.17, -2.7, 1.795)), V((1.15, -3.28, 1.795)), V((1.13, -3.47, 1.74)), V((1.10, -3.56, 1.56)), V((1.02, -3.56, 1.36))]
        b.pipe(round_path(p, .14, 2), .019, STEEL, 6)
        b.lathe([(.035, -.015), (.060, -.015), (.060, .015), (.035, .015), (.035, -.015)], (1.28, -.92, 1.565), n, STEEL, 14, cap=False)
        for y in (-2.05, -3.15):
            b.box((1.17, y, 1.790), (.09, .035, .055), PAINT, .010)
        for y in (.55, 1.45):
            b.pipe(round_path([V((1.46 if y < 1 else 1.40, y - .07, 1.50)), V((1.46 if y < 1 else 1.40, y - .07, 1.60)), V((1.46 if y < 1 else 1.40, y + .07, 1.60)), V((1.46 if y < 1 else 1.40, y + .07, 1.50))], .03, 3), .012, PAINT, 5)
    b.both(half)


def tail(b):
    n = V((0, -1, 0))
    craft.lid(b, (-.58, -3.50, 1.33), n, (0, 0, 1), .72, .34, .10, .016)
    craft.lid(b, (.58, -3.50, 1.33), n, (0, 0, 1), .72, .34, .10, .016)
    for x in (-.58, .58):
        handle(b, (x - .07, -3.515, 1.35), (x + .07, -3.515, 1.35), (0, -.05, 0), .011)
        b.bolts([(x + dx, -3.516, 1.33 + dz) for dx in (-.30, .30) for dz in (-.12, .12)], n, .014, .010, STEEL)
    for k in range(7):                                                      # lashing loops along the upper edge
        x = -.90 + k * .30
        b.pipe([V((x - .05, -3.44, 1.665)), V((x - .04, -3.475, 1.675)), V((x + .04, -3.475, 1.675)), V((x + .05, -3.44, 1.665))], .008, PAINT, 5)
    cube((0, -3.48, .97), (.30, .20, .28)).bevel(.022).to(b, PAINT)
    tube((0, -3.55, .96), (0, -3.70, .96), .058, 14).bevel(.010, 1).to(b, STEEL)
    b.lathe([(.026, -.07), (.026, .06), (.045, .07), (.045, .085), (0, .086)], (0, -3.66, .96), (0, 0, 1), STEEL, 10)
    cube((-.52, -3.475, 1.09), (.50, .012, .11), rot('X', 14)).to(b, CANVAS)
    def half(s):
        # lamp cluster on the chamfered corner, reflector, hook, mud flap
        cube((1.36, -3.47, 1.44), (.34, .14, .22)).bevel(.018).to(b, PAINT)
        for x, z, r, m in ((1.28, 1.49, .042, LAMP), (1.28, 1.39, .034, LAMP), (1.43, 1.44, .050, LAMP)):
            b.lathe([(r * 1.15, 0), (r * 1.15, .020), (r, .022), (r, .010)], (x, -3.540, z), n, DARK, 12, cap=False)
            b.lathe([(r, .012), (0, .018)], (x, -3.540, z), n, m, 12, cap=False)
        b.box((.74, -3.425, .87), (.13, .14, .16), PAINT, .016)
        b.pipe(round_path([V((.68, -3.48, .90)), V((.68, -3.60, .88)), V((.80, -3.60, .88)), V((.80, -3.48, .90))], .05, 4), .022, STEEL, 7)
        b.lathe([(.062, 0), (.062, .016), (.054, .018), (.054, .006)], (.78, -3.497, 1.115), n, DARK, 14, cap=False)
        b.lathe([(.056, .012), (0, .020)], (.78, -3.497, 1.115), n, LAMP, 14, cap=False)
        bridge([[(1.075, y, z), (1.64, y, z), (1.64, y + .016, z), (1.075, y + .016, z)] for y, z in ((-3.47, 1.17), (-3.50, .95), (-3.46, .58))]).to(b, RUBBER)
        b.box((1.36, -3.482, 1.135), (.56, .030, .075), PAINT, .008)
    b.both(half)


# the turret's tall body in plan: (half width, y), and its silhouette from the side
def turret():
    t = Part("Turret", RING)
    z = 1.575
    # lower armour: a low round bowl over the ring, carried out to the sides under the guns
    o = [(math.cos(a) * 1.30, math.sin(a) * 1.30 + .05) for a in [math.tau * k / 32 for k in range(32)]]
    low = extrude(o, 'z', z, 2.13).taper(lambda q: q.z > 2, (.74, .84, 1), V((0, -.05, 2.1)))
    low.bevel(.035, 3, 40).to(t, PAINT)
    # the body: side silhouette pulled across, its flanks leaned in, all edges rounded with Bevel
    prof = [(1.36, 1.60), (1.50, 1.96), (1.40, 2.62), (1.18, 2.865), (.85, 2.955), (-2.02, 2.955), (-2.13, 2.86), (-2.13, 1.90), (-1.95, 1.80), (-1.2, 1.60)]
    s = extrude(prof, 'x', -.72, .72)
    for k in (-1, 1):
        s.slice((k * .72, 0, 2.2), (k, 0, .085))
        s.slice((k * .66, 1.30, 2.2), (k * .62, .78, .12))
    s.bevel(.045, 3).to(t, PAINT)
    t.lathe([(1.20, 0), (1.20, .03), (1.0, .032)], (0, RING.y, z - .018), (0, 0, 1), DARK, 36, cap=False)
    tracker(t)
    top(t)
    t.both(lambda s: flank(t, s))
    back(t)
    return t


def tracker(t):
    """The tracking radar: a round pedestal, a fork either side, the drum between them with its big domed dish."""
    c = V((0, 1.52, 0))
    t.lathe([(0, 1.64), (.50, 1.64), (.56, 1.72), (.58, 1.90), (.60, 1.96), (.60, 2.02), (.52, 2.06), (.40, 2.10), (.0, 2.12)], c, (0, 0, 1), PAINT, 30, cap=False)
    for s in (-1, 1):
        extrude([(1.30, 2.00), (2.02, 2.00), (2.14, 2.16), (2.16, 2.36), (2.06, 2.56), (1.90, 2.64), (1.30, 2.66)], 'x', *sorted((s * .44, s * .53))).bevel(.020).to(t, PAINT)
        t.lathe([(.20, 0), (.20, .022), (.17, .034), (0, .036)], (s * .53, 1.80, 2.36), (s, 0, 0), PAINT, 20, cap=False)
        t.bolts([(s * .562, 1.80 + math.cos(a) * .135, 2.36 + math.sin(a) * .135) for a in [math.tau * k / 8 for k in range(8)]], (s, 0, 0), .014, .010, STEEL)
    tube((-.435, 1.80, 2.36), (.435, 1.80, 2.36), .335, 26).bevel(.016, 1, 40).to(t, PAINT)
    cube((0, 1.72, 2.66), (.50, .40, .16)).taper(lambda q: q.y > 1.8, (.86, 1, .7), V((0, 1.7, 2.6))).bevel(.025).to(t, PAINT)
    t.lathe([(.30, .16), (.43, .24), (.450, .265), (.455, .30), (.440, .335), (.395, .415), (.31, .490), (.20, .545), (.09, .572), (0, .578)], (0, 1.80, 2.36), (0, 1, 0), PAINT, 32, cap=False)
    t.lathe([(.430, .290), (.468, .292), (.468, .312), (.430, .316)], (0, 1.80, 2.36), (0, 1, 0), DARK, 32, cap=False)


def top(t):
    z = 2.953
    n = (0, 0, 1)
    # the crew's one round hatch, forward of the middle; periscopes looking past it
    h = V((0, .05, z))
    t.lathe([(.40, 0), (.40, .055), (.385, .066), (.33, .070), (.325, .055), (.0, .075)], h, n, PAINT, 30, cap=False)
    t.cyl(h + V((-.18, -.41, .05)), h + V((.18, -.41, .05)), .026, PAINT, 8)
    for x in (-.12, .12):
        t.box(h + V((x, -.33, .078)), (.06, .20, .03), PAINT, 0)
    handle(t, h + V((-.07, .14, .065)), h + V((.07, .14, .065)), (0, 0, .045), .011)
    for a in (-78, -46, 46, 78):
        periscope(t, h + rot('Z', -a) @ V((0, .46, 0)), .17, .09, .085, a)
    # the two stabilised sights: turning heads with a window, under a hood
    for s in (-1, 1):
        c = V((s * .30, .72, z))
        t.lathe([(.155, -.02), (.155, .035), (.125, .050), (.125, .085), (0, .086)], c, n, PAINT, 20, cap=False)
        k = cube(c + V((0, 0, .185)), (.20, .22, .21)).taper(lambda q: q.z > c.z + .2, (.86, .84, 1), c)
        k.cut(cube(c + V((0, .10, .185)), (.135, .08, .125)), mat=DARK).bevel(.014, 1).to(t, PAINT)
        t.box(c + V((0, .072, .185)), (.13, .008, .12), GLASS, 0)
        t.box(c + V((0, .135, .262)), (.19, .09, .014), PAINT, 0, rot('X', -12))
    # roof plates with their bolts, lifting eyes, warning lamp foot, aerials
    for y, l in ((-.72, .52), (-1.33, .56)):
        craft.lid(t, (0, y, z), n, (0, 1, 0), 1.06, l, .04, .012)
        t.bolts([(x, y + d, z + .012) for x in (-.48, -.16, .16, .48) for d in (-l / 2 + .05, l / 2 - .05)], n, .012, .009, STEEL)
    def half(s):
        for y in (-.35, -1.72, 1.02):
            x = .60 if y < 1 else .50
            zz = z if y < .9 else 2.90
            extrude([(y - .09, zz - .03), (y + .09, zz - .03), (y + .045, zz + .11), (y - .045, zz + .11)], 'x', x - .018, x + .018).cut(tube((x - .1, y, zz + .055), (x + .1, y, zz + .055), .030, 8)).bevel(.008, 1).to(t, PAINT)
        t.lathe([(.05, 0), (.05, .03), (.032, .04), (.032, .09), (.022, .11), (.016, .19), (.007, .23)], (.52, -1.52, z), n, DARK, 7)
        t.cyl((.52, -1.52, z + .22), (.56, -1.62, z + 2.0), .006, DARK, 4)
    t.both(half)


def flank(t, s):
    # four smoke dischargers on their shelf
    extrude([(1.00, .52), (1.24, .46), (1.25, 1.22), (.96, 1.28)][::-1], 'z', 1.955, 1.978).to(t, PAINT)
    for y in (.56, 1.16):
        extrude([(.90, 1.80), (1.04, 1.78), (1.22, 1.955), (.90, 1.955)], 'y', y - .012, y + .012).to(t, PAINT)
    for k in range(4):
        de.discharger(t, (1.13, .58 + k * .185, 2.095), V((.42, .52, .72)), .040, .28)
        t.box((1.10, .55 + k * .185, 2.00), (.09, .07, .06), PAINT, 0)
    # junction box behind them
    cube((1.14, .36, 1.95), (.14, .13, .24)).bevel(.012, 1).to(t, PAINT)
    # the gun's bearing: a broad collar the pod turns on, a canvas bellow under it
    t.lathe([(.25, 0), (.25, .10)], (.64, TRUNNION.y, TRUNNION.z), (1, 0, 0), PAINT, 26, cap=False)
    craft.cloth(t, (.92, -.30, 2.02), (.46, 1.10, .30), .05, .13, 4, CANVAS, .35)
    # ventilator drum, electric box, hose and grab irons at the back of the flank
    t.lathe([(.225, -.02), (.225, .09), (.205, .110), (.150, .112), (.145, .085), (0, .085)], (.675, -1.74, 2.62), (1, 0, .085), PAINT, 26, cap=False)
    t.lathe([(.143, .088), (0, .089)], (.675, -1.74, 2.62), (1, 0, .085), DARK, 20, cap=False)
    for k in range(5):
        t.box((.768, -1.74, 2.53 + k * .042), (.014, .26 - abs(k - 2) * .035, .012), PAINT, 0)
    craft.lid(t, (.708, -1.74, 2.18), (1, 0, .085), (0, 0, 1), .34, .44, .04, .050)
    b_ = V((.79, -1.38, 2.16))
    cube(b_, (.15, .20, .30)).bevel(.014, 1).to(t, PAINT)
    t.pipe(round_path([b_ + V((0, 0, .15)), b_ + V((0, 0, .42)), b_ + V((-.11, -.02, .52))], .08, 3), .018, DARK, 6)
    for z in (2.05, 2.32, 2.59):
        handle(t, (.56, -2.125, z), (.38, -2.125, z), (0, -.055, 0), .012)


def back(t):
    # stowage bins hung on the back plate, perforated panel in the right one
    for s in (-1, 1):
        x0, x1 = sorted((s * .36, s * 1.16))
        o = span((x0, -2.62, 1.86), (x1, -2.11, 2.34))
        o.slice((s * 1.16, -2.11, 2.1), (s * .62, .78, 0))
        o.bevel(.016).to(t, PAINT)
        c = V(((x0 + x1) / 2, -2.622, 2.10))
        b = t
        span((x0 - .012, -2.632, 2.325), (x1 + .012, -2.13, 2.350)).slice((s * 1.172, -2.11, 2.1), (s * .62, .78, 0)).bevel(.006, 1).to(t, PAINT)
        for dx in (-.25, .25):
            b.box(c + V((dx, -.008, .195)), (.05, .022, .075), STEEL, 0)
        if s > 0:
            b.box(c + V((0, .0, -.02)), (.40, .006, .24), DARK, 0)
            for k in range(8):
                b.box(c + V((0, -.006, -.125 + k * .030)), (.41, .012, .011), PAINT, 0)
            for k in range(6):
                b.box(c + V((-.20 + k * .08, -.007, -.02)), (.013, .014, .25), PAINT, 0)
        else:
            craft.lid(t, c + V((0, .002, -.03)), (0, -1, 0), (0, 0, 1), .56, .26, .03, .010)
    # the search radar's pedestal through the roof at the back
    t.lathe([(.30, -.16), (.30, .05), (.33, .06), (.33, .105), (.24, .125), (.24, .175)], (0, RADAR.y, 2.94), (0, 0, 1), PAINT, 28, cap=False)
    t.bolts([(math.cos(a) * .285, RADAR.y + math.sin(a) * .285, 3.050) for a in [math.tau * k / 10 for k in range(10)]], (0, 0, 1), .014, .010, STEEL)
    t.lathe([(.20, 1.98), (.255, 2.06), (.255, 2.90)], (0, -2.06, 0), (0, 0, 1), PAINT, 24)


def gun():
    g = Part("Gun", TRUNNION)
    def half(s):
        # the pod: long box drawn from the side, faceted with the knife where the real armour is
        x0, x1, x = .725, 1.245, MUZZLE.x
        prof = [(-1.17, 2.16), (-1.17, 2.50), (-.86, 2.64), (-.10, 2.66), (.42, 2.56), (.82, 2.475), (.82, 2.325), (.38, 2.18), (-.22, 2.09), (-.80, 2.07)]
        o = extrude(prof, 'x', x0, x1)
        o.slice((x1, 0, 2.50), (.62, 0, .78)).slice((x1, 0, 2.24), (.70, 0, -.71))
        o.slice((x1, .02, 2.36), (.88, .47, 0)).slice((x1, -.90, 2.36), (.88, -.47, 0))
        o.slice((x0, .44, 2.4), (-.85, .52, 0))
        o.bevel(.014).to(g, PAINT)
        # its lids, hinges, the ejector's open mouth underneath
        craft.lid(g, (x1 + .000, -.44, 2.37), (1, 0, 0), (0, 0, 1), .62, .20, .03, .014)
        for y in (-.68, -.20):
            g.box((x1 + .016, y, 2.478), (.03, .07, .04), PAINT, 0)
        craft.lid(g, (.90, -.48, 2.650), (0, -.026, 1), (0, 1, 0), .24, .60, .03, .016)
        g.bolts([(x1 + .014, -.44 + dy, 2.37 + dz) for dy in (-.27, .27) for dz in (-.07, .07)], (1, 0, 0), .012, .009, STEEL)
        g.bolts([(x0 + .07 + k * .085, -1.171, zz) for k in range(4) for zz in (2.20, 2.44)], (0, -1, 0), .013, .010, STEEL)
        craft.lid(g, (.96, -1.169, 2.32), (0, -1, 0), (0, 0, 1), .30, .18, .02, .012)
        g.box((.93, -.34, 2.083), (.22, .34, .008), DARK, 0, rot('X', -2))
        g.pipe(round_path([V((.86, .05, 2.645)), V((.86, .05, 2.72)), V((.86, .22, 2.69)), V((.86, .22, 2.61))], .03, 2), .012, PAINT, 5)
        # 35 mm KDA: sleeve, barrel, the two guide rods with their clamps, the cage of the velocity coils
        z = MUZZLE.z
        g.lathe([(0, .70), (.095, .70), (.100, .86), (.085, .90), (.070, 1.02), (.066, 1.10), (.04, 1.102)], (x, 0, z), (0, 1, 0), PAINT, 18, cap=False)
        barrel(g, [(.050, 1.05), (.046, 1.7), (.040, 2.6), (.037, 3.10), (.052, 3.11), (.052, 3.17), (.036, 3.18), (.036, 3.62), (.050, 3.625), (.050, 3.70)], x, z, GUN, 14, .0195)
        for dx in (-.046, .046):
            g.cyl((x + dx, 1.095, z + .040), (x + dx, 3.12, z + .034), .0105, GUN, 6)
        for y in (1.35, 1.95, 2.52, 2.96):
            g.lathe([(.036, y - .022), (.062, y - .018), (.062, y + .018), (.036, y + .022)], (x, 0, z + .006), (0, 1, 0), GUN, 12, cap=False)
            g.box((x, y, z + .064), (.10, .034, .022), GUN, 0)
        for y in (3.145, 3.40, 3.660):
            g.lathe([(.040, y - .020), (.076, y - .020), (.080, y - .012), (.080, y + .012), (.076, y + .020), (.040, y + .020)], (x, 0, z), (0, 1, 0), GUN, 14, cap=False)
        for k in range(4):
            a = math.tau * (k + .5) / 4
            g.cyl((x + math.cos(a) * .066, 3.12, z + math.sin(a) * .066), (x + math.cos(a) * .066, 3.68, z + math.sin(a) * .066), .010, GUN, 5)
    g.both(half)
    return g


def radar():
    r = Part("Radar", RADAR)
    c = V((0, RADAR.y, 0))
    r.lathe([(0, 3.108), (.245, 3.108), (.245, 3.16), (.20, 3.19), (.15, 3.20), (.15, 3.27), (.0, 3.28)], c, (0, 0, 1), PAINT, 24, cap=False)
    # the swan neck that carries the feed out in front of the reflector, and the reflector's own post
    r.pipe(round_path([V((0, -1.95, 3.22)), V((0, -1.70, 3.24)), V((0, -1.48, 3.34)), V((0, -1.40, 3.52)), V((0, -1.44, 3.66))], .14, 5), .055, PAINT, 10)
    cube((0, -2.02, 3.34), (.24, .26, .22)).taper(lambda q: q.z > 3.3, (.7, .8, 1), V((0, -2.02, 3.4))).bevel(.02).to(r, PAINT)
    for s in (-1, 1):
        r.box((s * .10, -2.05, 3.52), (.03, .12, .32), PAINT, .010)
    return r


def dish():
    d = Part("Dish", DISH)
    # the reflector: a sheet bent in both directions, thickened with Solidify, rolled rim, ribs on its back
    W, H = 1.78, .84
    y0 = -2.16

    def bend(u, v):
        u, v = u * math.sqrt(1 - .30 * v * v), v * math.sqrt(1 - .30 * u * u)
        return V((u * W / 2, y0 + .30 * u * u + .17 * v * v, 3.72 + v * H / 2))
    o = craft.sheet((0, 0, 0), (2, 2), (16, 8))
    import bmesh
    bm = bmesh.new(); bm.from_mesh(o.ob.data)
    for q in bm.verts:
        u, v = q.co.x, q.co.y
        q.co = bend(u, v)
    bm.to_mesh(o.ob.data); bm.free()
    o.solidify(.022, 0).to(d, PAINT)
    edge = [(u, v) for u, v in [(-1 + k / 8, 1) for k in range(17)] + [(1, 1 - k / 4) for k in range(1, 9)] + [(1 - k / 8, -1) for k in range(1, 17)] + [(-1, -1 + k / 4) for k in range(1, 9)]]
    pts = [bend(u, v) for u, v in edge]
    d.pipe(pts, .016, PAINT, 6)
    for u in (-.62, -.22, .22, .62):
        d.pipe([bend(u, v) + V((0, -.022, 0)) for v in (-.86, -.43, 0, .43, .86)], .016, PAINT, 5)
    for v in (-.35, .35):
        d.pipe([bend(u, v) + V((0, -.034, 0)) for u in (-.80, -.4, 0, .4, .80)], .018, PAINT, 5)
    cube((0, -2.20, 3.66), (.34, .10, .30)).bevel(.018).to(d, PAINT)
    for s in (-1, 1):
        d.cyl((s * .128, -1.97, 3.66), (s * .172, -1.97, 3.66), .05, STEEL, 12)
        d.box((s * .15, -2.08, 3.66), (.03, .24, .07), PAINT, .008)
    # the feed horns looking back into it, on the swan neck's end
    cube((0, -1.47, 3.72), (.30, .12, .20)).bevel(.014).to(d, PAINT)
    o = cube((0, -1.58, 3.72), (.38, .12, .26)).taper(lambda q: q.y > -1.58, (.72, 1, .72), V((0, -1.58, 3.72)))
    o.cut(cube((0, -1.635, 3.72), (.32, .06, .20)), mat=DARK).bevel(.008, 1).to(d, PAINT)
    return d


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, V((0, 0, 1)), .275, (95, 172, .03), "wheel", .045, .03, grip=.06, rise=.0, reach=1.048)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.95, -.004), (.88, -.040), (.62, -.070), (.52, -.066), (.46, -.030), (.34, -.025), (.30, .030), (.17, .050), (0, .056)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[3], WHEEL_Z, WHEEL_R, .17, .10, face, .050, 22, 8), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .15, .10, [(.92, -.01), (.60, -.05), (.44, -.03), (.34, .02), (0, .035)], .030, 20, 8), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .19, 11, .66, .04), None), (shoe(.160, TRACK_W, True, True, .080), None),
            (turret(), None), (gun(), "Turret"), (radar(), "Turret"), (dish(), "Radar")] + openings()

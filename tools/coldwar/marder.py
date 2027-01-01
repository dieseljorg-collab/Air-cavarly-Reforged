"""Marder 1A3 infantry fighting vehicle of the Bundeswehr's Panzergrenadiere, the form that arrived from 1988 on:
add-on armour along the sides, the low one-man-high turret with the 20 mm Rh 202 in its pod on top, MILAN beside it.
From photographs (side, front and rear) and a model kit's five painting views, only looked at, set to the published
sizes: 6.88 m long, 3.38 m wide, 3.02 m to the top of the sight, 0.45 m under the hull; six wheels, 450 mm tracks.
"""
import craft
import de
from craft import Part, cube, span, tube, ball, extrude, bridge, rounded
from kit import *
from de import CAMO, LOOK, SIGN

NAME, SIZE = "marder", 2048
RING = V((0, .02, 1.95))
TRUNNION = V((0, -.10, 2.60))
MUZZLE = V((.23, 2.02, 2.60))
WHEEL_R, WHEEL_Z = .320, .375
WHEEL_Y = [2.295, 1.514, .705, -.086, -.914, -1.752]
SPROCKET, IDLER = (2.93, .74, .235), (-2.62, .70, .245)
ROLLERS = [1.55, -.05, -1.60]
TRACK_X, TRACK_W = 1.345, .44
HALF = 1.69
TEXTS = {"marder_number.png": "42"}
SIGNS = {"marder_cross.png": de.cross}
DECALS = [("marder_cross.png", .62, 1.56, .40, .40, .9)]
SPOTS = {"Muzzle": MUZZLE, "Launcher": ("Turret", V((.62, 1.02, 2.66)))}
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=91, pitch=.136, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), SPROCKET] + [(y, .84, .075) for y in ROLLERS] + [IDLER], half=.038))
VIEW, VIEW_Z = .95, 1.35
GA, GB = V((0, 3.30, 1.315)), V((0, .98, 1.930))                     # the long glacis
GD = (GB - GA).normalized()
GN = V((0, GD.z, -GD.y))
GR = rot('X', -math.degrees(math.atan2(GN.y, GN.z)))
HATCH = GA + GD * 1.42 + V((-.66, 0, 0))
VIEWS = dict(eye=((-.66, 1.92, 2.13), (-.66, 3.0, 1.82), 80), eyed=((-.66, 1.92, 2.13), (-.66, 2.34, 1.55), 80), over=((-2.5, 3.4, 3.1), (-.5, 1.8, 1.7), 50), turret=((-2.3, 2.6, 3.6), (0, -.1, 2.35), 44), turret_r=((2.5, 2.2, 3.3), (.1, 0, 2.4), 44),
             turret_b=((1.7, -3.0, 3.4), (0, -.1, 2.35), 44), stern=((-2.6, -6.0, 2.7), (0, -3.0, 1.2), 42), nose=((2.4, 6.0, 2.5), (0, 2.8, 1.3), 42), gear=((4.2, 1.2, .9), (1.4, .4, .7), 50))


def glacis(x, t, h=0.0):
    return GA + V((x, 0, 0)) + GD * t + GN * h


def roof(y):
    return 1.935 + (.98 - y) * .0075


def knife(o, off=0.0):
    """Nose and glacis planes, `off` proud of the hull's."""
    return o.slice(GA + GN * off, GN)


def body():
    b = Part("Body")
    # the hull as its cross-section drawn in the front view, pulled along its length and cut to shape
    sec = [(1.10, .455), (1.10, 1.06), (1.60, 1.06), (1.60, 1.30), (1.50, 1.84), (1.30, 1.985)]
    hull = extrude(sec + [(-x, z) for x, z in reversed(sec)], 'y', 3.44, -3.36)
    hull.slice((0, .98, 1.935), (0, .0075, 1))
    knife(hull)
    hull.slice((0, 3.44, 1.09), (0, .225, .14))                         # the nose's short upper face
    hull.slice((0, 3.44, 1.09), (0, .66, -.62))                          # and the plate under it
    hull.slice((0, -3.36, 1.93), (0, -1, -.34))                            # the back leans in downwards
    hull.cut(span((1.13, 4, 0), (3, 2.55, 1.06)), span((-3, 4, 0), (-1.13, 2.55, 1.06)))
    hull.bevel(.014).to(b, PAINT)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    nose(b)
    deck(b)
    tail(b)
    cut(b, HATCH, GN, .285, .05, .05)
    return b


def side(b, s):
    # skirt: one long sheet whose lower edge dips between the wheels
    top = 1.27
    edge = []
    ys = [2.78] + [(a + c) / 2 for a, c in zip(WHEEL_Y, WHEEL_Y[1:])] + [-2.25]
    for k, y in enumerate(ys):
        edge += [(y + .14, .775), (y - .14, .775)]
        if k < len(WHEEL_Y):
            edge += [(WHEEL_Y[k] + .17, .845), (WHEEL_Y[k] - .17, .845)]
    skirt = extrude([(3.28, top), (3.36, 1.10), (3.10, .90)] + edge + [(-2.95, .80), (-3.17, .98), (-3.25, top)], 'x', 1.640, HALF)
    skirt.bevel(.012, 1).to(b, PAINT)
    for y in (1.66, -.05, -1.78):                                          # joints, grab slots, the pressed bead along it
        b.box((HALF, y, 1.02), (.006, .012, .46), DARK, 0)
    for y in (2.72, .70, -1.33, -2.45):
        b.box((HALF + .001, y, .835), (.006, .15, .055), DARK, 0)
    span((1.60, 3.27, 1.262), (HALF + .012, -3.25, 1.300)).bevel(.010, 1).to(b, PAINT)
    b.pipe([(HALF + .004, 3.10, 1.165), (HALF + .004, -3.18, 1.165)], .016, PAINT, 5)
    b.bolts([(HALF, 2.9 - k * .55, 1.235) for k in range(11)], (1, 0, 0), .014, .010, STEEL)
    # the 1A3's upper armour boxes: three in a row, ribbed, the first one cut off along the glacis
    sec = [(1.52, 1.300), (1.672, 1.300), (1.668, 1.50), (1.600, 1.870), (1.545, 1.900), (1.40, 1.900)]
    for y0, y1 in ((2.60, .30), (.285, -1.55), (-1.565, -3.28)):
        o = extrude(sec, 'y', y0, y1)
        if y0 > 1:
            o.slice(GA + GN * .035, GN)
        else:
            o.slice((0, -3.335, 1.93), (0, -1, -.10))
        o.bevel(.012).to(b, PAINT)
    for z, y0 in ((1.42, 2.55), (1.575, 1.95), (1.73, 1.38)):                    # long ribs pressed into them
        x = 1.670 if z < 1.5 else 1.668 - (z - 1.50) * .184
        for a, c in ((y0, .34), (.25, -1.51), (-1.60, -3.20)):
            b.pipe([(x - .004, a, z), (x - .004, c, z)], .017, PAINT, 5)
    for a, c in ((1.00, .36), (.22, -1.48), (-1.63, -3.20)):                     # the rail with its strap eyes on top
        b.pipe([(1.50, a, 1.935), (1.50, c, 1.935)], .012, PAINT, 5)
        n = int((a - c) / .30)
        for k in range(n + 1):
            b.box((1.50, a - (a - c) * k / n, 1.912), (.035, .030, .045), PAINT, 0)
    de.rail(b, [glacis(1.42, .75, .0), glacis(1.42, .78, .11), glacis(1.42, 1.95, .11), glacis(1.42, 2.02, .0)], .012)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .34, .56, 1.06, 1.17, .08)
        if k in (0, 1, 4, 5):
            b.cyl((1.14, y + .10, .50), (1.14, y + .30, .96), .034, STEEL, 8)
    for y in ROLLERS:
        b.cyl((1.06, y, .84), (1.22, y, .84), .030, PAINT, 6)
        b.lathe([(.03, 0), (.072, 0), (.072, .09), (0, .10)], (1.19, y, .84), (1, 0, 0), RUBBER, 10, cap=False)
    tube((1.06, SPROCKET[0], SPROCKET[1]), (1.22, SPROCKET[0], SPROCKET[1]), .20, 16).to(b, PAINT)
    extrude([(IDLER[0] - .10, .62), (IDLER[0] + .42, .60), (IDLER[0] + .42, .76), (IDLER[0] - .10, .78)], 'x', 1.06, 1.19).to(b, PAINT)


def nose(b):
    def half(s):
        # fender tip over the sprocket with its rubber lip
        t = extrude([(3.20, 1.325), (3.37, 1.285), (3.47, 1.165), (3.485, 1.02), (3.43, .955), (3.31, .965), (3.255, 1.10), (3.10, 1.19), (2.60, 1.215), (2.60, 1.325)], 'x', 1.105, 1.706)
        t.slice((1.60, 3.47, 1.1), (.55, .84, 0)).slice((1.66, 3.2, 1.30), (.7, .1, .7)).bevel(.030, 3).to(b, PAINT)
        bridge([[(1.13, y, z), (1.675, y, z), (1.675, y - .014, z - .004), (1.13, y - .014, z - .004)] for y, z in ((3.440, 1.0), (3.445, .90), (3.415, .78))]).to(b, RUBBER)
        # lamp cluster on the glacis' lower corner: pot in its hoop guard, black-out lamp, blinker, mirror
        c = V((1.02, 3.27, 1.435))
        de.lamp(b, c, .078, .10)
        b.cyl(c + V((0, -.05, -.06)), c + V((0, -.05, -.14)), .022, PAINT, 8)
        for dx in (-.11, .11):
            b.pipe(round_path([c + V((dx, -.10, -.14)), c + V((dx, .07, -.10)), c + V((dx, .07, .10)), c + V((dx * .4, .02, .15)), c + V((0, .02, .15))], .05, 2), .010, PAINT, 5)
        c = V((1.27, 3.24, 1.36))
        cube(c, (.13, .11, .10)).bevel(.014, 1).to(b, PAINT)
        b.box(c + V((0, .056, .004)), (.10, .008, .064), LAMP, 0)
        de.mirror(b, (1.50, 2.95, 1.31), .46, 1)
        # towing shackles, grab irons
        cube((.86, 3.36, .93), (.10, .12, .15)).bevel(.014, 1).to(b, PAINT)
        b.pipe(round_path([V((.80, 3.42, .95)), V((.80, 3.45, .82)), V((.92, 3.45, .82)), V((.92, 3.42, .95))], .04, 3), .019, STEEL, 6)
        for t_ in (.55,):
            b.pipe(round_path([glacis(1.18, t_ - .07), glacis(1.18, t_ - .07, .06), glacis(1.18, t_ + .07, .06), glacis(1.18, t_ + .07)], .03, 2), .011, PAINT, 5)
    b.both(half)
    # engine cover on the right of the glacis with its hinges and its rubber grip strips; the bolted nose panel
    craft.lid(b, glacis(.42, 1.10), GN, GD, 1.20, 1.55, .06, .016)
    for t_ in (.60, 1.60):
        b.cyl(glacis(1.03, t_ - .07, .02), glacis(1.03, t_ + .07, .02), .018, PAINT, 8)
    for j in range(3):
        for k in range(6):
            b.box(glacis(.07 + j * .35, .50 + k * .24, .019), (.26, .085, .005), DARK, 0, GR)
    for k in range(3):
        b.box(glacis(-.60, .20 + k * .16, .002), (.34, .075, .006), DARK, 0, GR)
    b.bolts([glacis(x, t_, .016) for x in (-.13, .97) for t_ in (.40, .85, 1.35, 1.80)], GN, .013, .010, STEEL)
    cube((0, 3.385, 1.20), (1.86, .02, .17), rot('X', 32)).bevel(.006, 1).to(b, PAINT)
    b.bolts([V((x, 3.398, 1.20)) for x in (-.88, -.44, .44, .88)], (0, .85, .53), .014, .010, STEEL)
    cube((0, 3.397, 1.207), (.50, .012, .105), rot('X', 32)).to(b, CANVAS)


def deck(b):
    # driver: his hatch's splinter collar, three periscopes ahead of it
    for x, t, d in ((-.66, 1.00, 0), (-.96, 1.10, -38), (-.36, 1.10, 38)):
        b.mx = Matrix.Translation(glacis(x, t)) @ GR.to_4x4()
        periscope(b, (0, 0, -.004), .21, .10, .095, d)
        b.mx = Matrix.Identity(4)
    z = roof(-.9)
    # turret race; the commander's rear hatch left of the middle, the troop roof with its two round hatches
    b.lathe([(1.02, -.06), (1.02, .030), (.90, .034)], (RING.x, RING.y, roof(0)), (0, 0, 1), PAINT, 36, cap=False)
    def lids(s):
        c = V((.66, -1.62, roof(-1.62) - .004))
        b.lathe([(.44, 0), (.44, .028), (.425, .036), (.385, .037), (.380, .020), (0, .022)], c, (0, 0, 1), PAINT, 30, cap=False)
        b.cyl(c + V((-.44, -.34, .04)), c + V((-.44, .34, .04)), .026, PAINT, 8)
        for y in (-.20, .20):
            b.box(c + V((-.34, y, .035)), (.22, .05, .035), PAINT, 0)
        handle(b, c + V((.10, -.09, .02)), c + V((.10, .09, .02)), (0, 0, .045), .010)
        for y in (-.95, -1.45, -2.0, -2.45):                                         # the troops' periscopes along the edge
            periscope(b, (1.27, y, roof(y) - .03), .19, .11, .085, 90)
        for y, d in ((.95, 0), (-2.75, 0)):
            b.pipe(round_path([V((1.22, y - .06, roof(y) - .01)), V((1.22, y - .06, roof(y) + .07)), V((1.22, y + .06, roof(y) + .07)), V((1.22, y + .06, roof(y) - .01))], .04, 3), .016, PAINT, 6)
    b.both(lids)
    b.both(lambda s: craft.lid(b, (1.00, -2.72, roof(-2.72)), (0, 0, 1), (0, 1, 0), .56, .78, .05, .018))
    # air-intake mushroom between the hatches, the aerials' feet
    b.lathe([(.10, 0), (.10, .10), (.155, .11), (.155, .19), (.14, .21), (0, .215)], (0, -2.10, z), (0, 0, 1), PAINT, 18, cap=False)
    for s in (-1, 1):
        c = V((s * 1.30, -3.15, roof(-3.1)))
        b.lathe([(.055, 0), (.055, .04), (.035, .05), (.035, .10), (.022, .12), (.016, .20), (.007, .24)], c, (0, 0, 1), DARK, 7)
        b.cyl(c + V((0, 0, .23)), c + V((0, -.10, 2.1)), .006, DARK, 4)
    # pioneer tools and a tow cable along the left and right roof edges
    b.pipe([V((1.36, .7, 1.955)), V((1.37, 0, 1.965)), V((1.36, -1.2, 1.975)), V((1.37, -2.2, 1.985)), V((1.33, -2.85, 1.99))], .017, STEEL, 6)
    for y in (.74, -2.90):
        b.lathe([(.032, -.014), (.055, -.014), (.055, .014), (.032, .014), (.032, -.014)], (1.355, y, 1.965 if y > 0 else 1.995), (0, 0, 1), STEEL, 12, cap=False)
    b.cyl((-1.36, .55, 1.965), (-1.36, -.65, 1.978), .016, WOOD, 6)
    b.box((-1.36, .68, 1.965), (.16, .24, .014), STEEL, 0)


def rear_y(z):
    return -3.36 + (1.93 - z) * .34


def tail(b):
    n = V((0, -1, -.34)).normalized()
    u = V((0, -.34, 1)).normalized()
    R = Matrix((V((1, 0, 0)), -n, u)).transposed()

    def at(x, z, h=0.0):
        return V((x, rear_y(z), z)) + n * h
    # the ramp: a deep dished door with bevelled flanks, its number plate, chain shoes racked on it
    o = [(-.50, .58), (.50, .58), (.56, 1.62), (.46, 1.74), (-.46, 1.74), (-.56, 1.62)]
    bridge([[at(x, z, -.02) for x, z in o], [at(x, z, .10) for x, z in o], [at(x * .88, 1.16 + (z - 1.16) * .90, .18) for x, z in o]]).bevel(.014).to(b, PAINT)
    b.box(at(0, 1.42, .185), (.46, .012, .10), CANVAS, 0, R)
    for k in range(5):
        de.grouser(b, at(-.32 + k * .16, .80, .175), n, u, .11)
    b.box(at(0, .86, .19), (.84, .025, .03), PAINT, 0, R)
    for x in (-.40, .40):
        b.cyl(at(x - .09, .56, .07), at(x + .09, .56, .07), .045, PAINT, 10)
    # cooling air grilles either side, real slats in a dark well
    def half(s):
        q = [(.62, .62), (.98, .62), (1.04, 1.66), (.68, 1.66)]
        bridge([[at(x, z, -.01) for x, z in q], [at(x, z, .004) for x, z in q]]).to(b, DARK)
        for k in range(19):
            z = .645 + k * .0535
            f = (z - .62) / 1.04
            b.box(at(.80 + .06 * f, z, .024), (.35, .050, .010), PAINT, 0, R @ rot('X', -32))
        for x0, x1 in ((.605, .665), (.985, 1.045)):
            b.pipe([at(x0, .60, .03), at(x1, 1.68, .03)], .016, PAINT, 5)
        # overhanging corner with the tail lamps; outlet box; round reflector; flap and track guard
        cube((1.24, -3.37, 1.80), (.50, .20, .24)).taper(lambda q: q.z < 1.75, (1, .45, 1), (1.24, -3.30, 1.7)).bevel(.016).to(b, PAINT)
        extrude(rounded(.33, .145, .04), 'y', -.02, .02).turn(Matrix.Translation((1.25, -3.480, 1.81))).bevel(.008, 1).to(b, RUBBER)
        b.box((1.19, -3.502, 1.81), (.16, .008, .085), LAMP, 0)
        b.box((1.335, -3.502, 1.81), (.085, .008, .085), GLASS, 0)
        craft.cube(at(1.28, 1.34, .12), (.34, .22, .40), R).bevel(.025).to(b, PAINT)
        b.box(at(1.28, 1.50, .235), (.36, .03, .022), PAINT, 0, R)
        b.lathe([(.060, 0), (.060, .020), (.050, .022), (0, .020)], (1.56, -3.245, 1.52), (0, -1, 0), RUBBER, 14, cap=False)
        b.lathe([(.050, .021), (0, .030)], (1.56, -3.245, 1.52), (0, -1, 0), LAMP, 14, cap=False)
        bridge([[(1.08, y, z), (1.69, y, z), (1.69, y + .016, z), (1.08, y + .016, z)] for y, z in ((-3.25, 1.26), (-3.30, 1.00), (-3.24, .62))]).to(b, RUBBER)
        b.box((1.385, -3.262, 1.235), (.62, .05, .06), PAINT, 0)
        cube(at(.86, .56, .05), (.11, .16, .14), R).bevel(.014, 1).to(b, PAINT)
        b.pipe(round_path([at(.80, .57, .10), at(.80, .52, .23), at(.92, .52, .23), at(.92, .57, .10)], .05, 3), .020, STEEL, 6)
    b.both(half)
    tube(at(0, .47, -.05), at(0, .47, .16), .045, 10).to(b, STEEL)


def turret():
    t = Part("Turret", RING)
    z = 1.985
    c = V((RING.x, RING.y, 0))
    # the low armoured body: an eight-cornered frustum rounded with Bevel, flat on top
    o = [(c.x + math.sin(math.radians(a)) * r, c.y + math.cos(math.radians(a)) * r) for a, r in ((k * 15, .935) for k in range(24))]
    body_ = extrude(o[::-1], 'z', z, 2.20).taper(lambda q: q.z > 2.1, (.84, .84, 1), c)
    body_.bevel(.035, 3, 30).to(t, PAINT)
    t.lathe([(.90, .0), (.95, .0), (.95, .022), (.80, .024)], (c.x, c.y, z - .012), (0, 0, 1), PAINT, 36, cap=False)
    top = 2.20
    for a in range(0, 360, 30):                                                    # bolts of the applique plates
        d = V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
        t.bolts([c + d * .845 + V((0, 0, 2.09))], (d + V((0, 0, .55))), .022, .010, PAINT)
    # commander right, gunner left: hatch rings, lids, periscopes looking all round
    for s, y in ((1, -.02), (-1, -.06)):
        h = V((s * .41, y, top - .006))
        t.lathe([(.315, 0), (.315, .050), (.300, .060), (.250, .062), (.245, .045), (0, .060)], h, (0, 0, 1), PAINT, 26, cap=False)
        t.cyl(h + V((-.15, -.32, .055)), h + V((.15, -.32, .055)), .022, PAINT, 8)
        for d in ((-60, -20, 20, 62, 105) if s > 0 else (-105, -62, -20, 20)):
            periscope(t, h + rot('Z', -d) @ V((0, .345, .0)), .17, .085, .100, d)
    # the two PERI-Z sights before them, each in its armoured box with a wire guard
    for x, y, w in ((.40, .58, .30), (-.14, .56, .30)):
        h = cube((x, y, top + .10), (w, .20, .24)).taper(lambda q: q.z > top + .1, (.92, .80, 1), (x, y - .03, top))
        h.cut(cube((x, y + .11, top + .115), (w - .09, .08, .145)), mat=DARK)
        h.bevel(.012, 1).to(t, PAINT)
        t.box((x, y + .072, top + .115), (w - .10, .008, .13), GLASS, 0)
        for dx in (-w * .40, w * .40):
            t.pipe(round_path([V((x + dx, y + .11, top)), V((x + dx, y + .16, top + .03)), V((x + dx, y + .15, top + .23)), V((x + dx, y + .05, top + .25))], .03, 2), .009, PAINT, 5)
        t.cyl((x - w * .40, y + .155, top + .12), (x + w * .40, y + .155, top + .12), .008, PAINT, 5)
    # the pod's two cheeks: the stand the gun cradle turns in
    for x in (-.27, .10):
        extrude([(.16, 2.19), (-.46, 2.19), (-.30, 2.68), (-.20, 2.73), (.0, 2.73), (.08, 2.66)], 'x', x - .03, x + .03).bevel(.014, 1).to(t, PAINT)
        t.lathe([(.11, 0), (.11, .02), (.085, .032), (0, .034)], (x + (.03 if x > 0 else -.03), TRUNNION.y, TRUNNION.z), (1 if x > 0 else -1, 0, 0), PAINT, 16, cap=False)
    de.rail(t, [(-.62, -.50, 2.19), (-.62, -.56, 2.27), (-.10, -.72, 2.27), (.42, -.60, 2.27), (.44, -.52, 2.19)], .012)
    t.lathe([(.045, 0), (.045, .04), (.03, .05), (.022, .16), (.007, .20)], (.62, -.48, 2.19), (0, 0, 1), DARK, 7)
    t.cyl((.62, -.48, 2.38), (.62, -.56, 3.9), .005, DARK, 4)
    milan(t, V((.62, .36, top + .03)))
    return t


def milan(t, c):
    """The MILAN firing post on its swivel before the commander's hatch, a launch tube on top."""
    t.pipe([c + V((-.10, .05, -.03)), c + V((0, .20, .14)), c + V((0, .24, .22))], .022, PAINT, 6)
    t.pipe([c + V((.14, .0, -.03)), c + V((.02, .18, .14)), c + V((0, .24, .22))], .022, PAINT, 6)
    t.lathe([(.055, 0), (.065, .02), (.065, .07), (.045, .08), (.045, .12)], c + V((0, .24, .18)), (0, 0, 1), PAINT, 12)
    p = c + V((0, .24, .40))
    cube(p + V((.02, .02, -.02)), (.20, .30, .20)).bevel(.025).to(t, PAINT)                             # the sight and guidance box
    cube(p + V((.13, .04, .10)), (.12, .24, .26)).bevel(.03).to(t, PAINT)
    t.lathe([(.055, 0), (.055, .03), (.044, .032), (.042, .012), (0, .012)], p + V((.13, .16, .15)), (0, 1, 0), DARK, 14, cap=False)
    t.lathe([(.040, .014), (0, .020)], p + V((.13, .16, .15)), (0, 1, 0), GLASS, 14, cap=False)
    q = p + V((-.03, 0, .165))                                                                          # the tube with its flared ends
    t.lathe([(0, -.52), (.072, -.52), (.085, -.50), (.085, -.40), (.064, -.37), (.064, .60), (.080, .62), (.080, .70), (.066, .705), (.060, .66), (0, .66)], q, (0, 1, 0), CANVAS, 16, cap=False)
    for y in (-.20, .28):
        t.lathe([(.066, y - .02), (.070, y - .015), (.070, y + .015), (.066, y + .02)], q, (0, 1, 0), DARK, 16, cap=False)
    t.cyl(p + V((.02, -.13, -.06)), p + V((.02, -.26, -.10)), .016, DARK, 6)
    cube(p + V((.02, -.28, -.13)), (.035, .05, .11)).to(t, DARK)


def gun():
    g = Part("Gun", TRUNNION)
    c = TRUNNION
    # the pod: a drum across the turret that runs back into an armoured box, its corners softened with Subdivision
    drum_ = tube((-.235, c.y, c.z), (.065, c.y, c.z), .30, 32)
    back = extrude([(c.y + .05, c.z + .295), (c.y - .46, c.z + .255), (c.y - .70, c.z + .18), (c.y - .74, c.z - .08), (c.y - .50, c.z - .235), (c.y, c.z - .28)], 'x', -.215, .045)
    drum_.join(back).bevel(.018, 2, 32).to(g, PAINT)
    for x in (-.16, -.01):                                                          # raised bands over the drum
        g.pipe([(x, c.y + math.cos(a) * .300, c.z + math.sin(a) * .300) for a in [math.radians(-50 + k * 20) for k in range(9)]], .016, PAINT, 5)
    craft.lid(g, (-.085, c.y - .34, c.z + .266), (0, -.078, 1), (0, 1, 0), .18, .24, .03, .014)
    for s in (-1, 1):
        for dy in (-.25, -.60):
            g.bolts([(-.085 + s * .131, c.y + dy, c.z + .08)], (s, 0, 0), .024, .014, PAINT)
    # 20 mm Rh 202 on the pod's right: armoured cradle, ammunition feed, the long thin barrel
    x, z = MUZZLE.x, MUZZLE.z
    cube((x - .01, c.y - .12, z), (.22, .78, .24)).taper(lambda q: q.y > c.y, (.80, 1, .78), (x, c.y, z)).bevel(.022).to(g, PAINT)
    g.lathe([(.085, .13), (.085, .32), (.070, .36), (.062, .52), (.042, .56), (.030, .562)], (x, 0, z), (0, 1, 0), PAINT, 16, cap=False)
    barrel(g, [(.036, .50), (.030, .95), (.024, 1.62), (.036, 1.64), (.036, 1.70), (.026, 1.72), (.026, 1.84), (.038, 1.86), (.040, 2.02)], x, z, GUN, 12, .012)
    for k in range(3):
        g.lathe([(.0405, 1.885 + k * .04), (.0415, 1.905 + k * .04)], (x, 0, z), (0, 1, 0), DARK, 12, cap=False)
    # the day and night sight's round head above the barrel
    s = V((x + .0, c.y + .22, z + .235))
    g.lathe([(0, -.42), (.085, -.42), (.110, -.36), (.110, .08), (.120, .09), (.120, .17), (.100, .175), (.092, .10), (0, .10)], s, (0, 1, 0), PAINT, 20, cap=False)
    g.lathe([(.092, .105), (0, .115)], s, (0, 1, 0), GLASS, 18, cap=False)
    cube(s + V((-.06, -.18, -.10)), (.14, .24, .14)).bevel(.02, 1).to(g, PAINT)
    # six smoke dischargers on the drum's front
    for j in range(3):
        for k in range(2):
            a = math.radians(38 - j * 30)
            d = V((-.18 + k * .30, math.cos(a), math.sin(a) + .18))
            de.discharger(g, V((-.155 + k * .145, c.y + math.cos(a) * .36, c.z + math.sin(a) * .36)), d, .037, .24)
    # MG3 on the left in its box, the belt bin outboard and the case bag under it
    m = V((-.52, c.y + .10, c.z - .02))
    cube(m + V((0, -.16, .03)), (.20, .66, .20)).taper(lambda q: q.y > m.y, (.75, 1, .85), m).bevel(.018).to(g, PAINT)
    g.box(m + V((.16, -.12, .0)), (.16, .14, .10), PAINT, .012)
    cube(m + V((-.23, -.22, .02)), (.25, .46, .30)).taper(lambda q: q.z < m.z, (.80, .9, 1), m + V((-.20, -.2, 0))).bevel(.02).to(g, PAINT)
    g.box(m + V((-.23, -.22, .175)), (.27, .48, .018), PAINT, 0)
    g.lathe([(0, .10), (.034, .10), (.034, .52), (.024, .53), (.020, .57), (.031, .61), (.034, .66), (.021, .66), (.017, .60), (0, .60)], m, (0, 1, 0), GUN, 10, cap=False)
    for k in range(4):
        for a in (.6, math.pi - .6):
            d = V((math.cos(a), 0, math.sin(a)))
            g.box(m + V((0, .24 + k * .075, 0)) + d * .0335, (.006, .040, .018), DARK, 0, rot('Y', -math.degrees(a)))
    craft.cloth(g, m + V((0, -.18, -.16)), (.17, .30, .22), .05, .10, 3, CANVAS, .35)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, GN, .285, (-135, 168, .03), "wheel", .045, .03, grip=.06, rise=.0)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.95, -.004), (.90, -.026), (.58, -.050), (.48, -.046), (.42, -.018), (.30, -.012), (.26, .050), (.16, .060), (0, .064)]
    return [(body(), None), (twin_wheel("Road", TRACK_X, WHEEL_Y[3], WHEEL_Z, WHEEL_R, .135, .09, face, .046, 22, 6), None),
            (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .11, .09, [(.9, -.01), (.5, -.045), (.34, -.03), (.3, .03), (0, .04)], .028, 18, 6), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .15, 11, .62, .035), None), (shoe(.136, TRACK_W, True, True, .070), None), (turret(), None), (gun(), "Turret")] + openings()

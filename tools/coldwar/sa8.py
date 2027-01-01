"""9A33BM3 of the 9K33M3 Osa-AKM air defence system ("SA-8b Gecko") on the floating BAZ-5937, as the Soviet divisions
had it in 1988. From photographs (one almost square to the side), a kit's parts seen from above and in front, and a
built model, only looked at; set to the published sizes: 9.14 m long, 2.85 m wide, 4.2 m high with the search antenna
folded, six 14.00-20 tyres.
"""
import craft
import de
from craft import Part, cube, span, tube, ball, extrude, bridge, rounded
from kit import *

NAME, SIZE = "sa8", 2048
GREEN = (.072, .086, .042)
LOOK = dict(Paint=("paint", GREEN, .74, 0), Gun=("dusty", (.035, .036, .033), .5, .5), Lamp=("clean", (.42, .41, .36), .35, .05), Red=("clean", (.30, .020, .012), .35, .05), Canvas=("dusty", (.150, .135, .075), .85, 0))
DECALS = [("sa8_number.png", -2.05, 1.755, .60, .20, .9)]
TEXTS = {"sa8_number.png": "217"}
SIGNS = {}
RING = V((0, 0, 2.06))
TRUNNION = V((0, -1.25, 2.82))
PITCH = 28.0
BOX = V((.83, -1.27, 3.19))                                           # the middle of a three-missile container
LM = Matrix.Translation(BOX) @ Matrix.Rotation(math.radians(PITCH), 4, 'X')
MUZZLE = LM @ V((0, 1.62, 0))
RADAR = V((0, -.86, 3.72))
DISH = V((0, -.86, 4.12))
SPOTS = {"Muzzle": ("Gun", MUZZLE), "MuzzleL": ("Gun", V((-MUZZLE.x, MUZZLE.y, MUZZLE.z)))}
AXLES, WZ, R, TX, TW = [2.55, -.24, -2.94], .605, .63, 1.165, .375
GEAR = dict(wheels=dict(Tyre=[(y, WZ) for y in AXLES]))
VIEW, VIEW_Z = 1.32, 2.2
SA, SB = V((0, 3.25, 2.06)), V((0, 3.74, 1.50))                      # the windscreen's plane
SD = (SA - SB).normalized()
SN = V((0, SD.z, -SD.y))
CP, CN = V((1.05, 3.76, 1.5)), V((.883, .469, 0)).normalized()       # the cab's slanting corners
CD = V((CN.y, -CN.x, 0))
VIEWS = dict(eye=((-.50, 2.66, 1.78), (-.50, 4.0, 1.66), 80), eyed=((-.50, 2.66, 1.78), (-.45, 3.3, 1.30), 80), eyer=((-.50, 2.66, 1.78), (.7, 3.2, 1.5), 85), cab=((3.2, 6.4, 2.9), (.1, 3.5, 1.5), 40), turret=((-3.6, 4.2, 4.6), (0, .2, 3.0), 46), turret_r=((4.2, 2.2, 3.9), (0, -.2, 3.0), 50),
             turret_b=((3.0, -5.6, 5.0), (0, -.8, 3.0), 50), stern=((-3.0, -7.6, 3.2), (0, -4.0, 1.4), 44), gear=((5.0, 1.0, 1.1), (1.3, .6, .9), 50), top=((-2.0, 4.6, 5.6), (0, 2.0, 2.0), 50))
ARCH = [[(1.90, .30), (1.90, .58), (2.16, 1.26), (2.95, 1.26), (3.22, .72), (3.22, .30)], [(-.90, .30), (-.90, .56), (-.64, 1.26), (.16, 1.26), (.42, .56), (.42, .30)], [(-3.66, .30), (-3.66, .62), (-3.36, 1.26), (-2.52, 1.26), (-2.24, .56), (-2.24, .30)]]


def body():
    b = Part("Body")
    prof = [(3.25, 2.06), (3.74, 1.50), (4.50, 1.285), (4.565, 1.21), (4.52, 1.13), (3.92, .74), (3.25, .50), (3.0, .43), (-3.70, .43), (-3.98, .55), (-4.46, 1.12), (-4.50, 1.92), (-4.44, 2.06)]
    h = extrude(prof, 'x', -1.42, 1.42)
    for s in (-1, 1):
        h.slice((s * 1.42, 0, 1.28), (s * .78, 0, .055)).slice((s * 1.42, 0, 1.28), (s * .78, 0, -.085))
        h.slice((s * 1.25, 4.50, 1.2), (s * .55, .75, 0))
    cutters = [extrude(a, 'x', *sorted((s * .84, s * 2.0))) for a in ARCH for s in (-1, 1)]
    for s in (-1, 1):                                                    # the slanting corners beside the windscreen
        p = [(s * CP.x, CP.y), (s * (CP.x + CD.x * .9), CP.y + CD.y * .9), (s * 1.9, 2.96), (s * 1.9, 3.9), (s * 1.0, 3.9)]
        cutters.append(extrude(p if s > 0 else p[::-1], 'z', 1.505, 2.005))
    h.cut(*cutters)
    h.bevel(.016)
    # the cab hollowed out, then the windows cut through to it
    a, c = SA - SN * .045, SB - SN * .045
    up = extrude([(a.y, a.z), (c.y, c.z), (c.y, 1.34), (1.75, 1.34), (1.75, 2.02)], 'x', -1.30, 1.30)
    up.slice((0, 0, 2.005), (0, 0, 1))
    for s in (-1, 1):
        up.slice((s * (CP.x - CN.x * .045), CP.y - CN.y * .045, 0), (s * CN.x, CN.y, 0))
    low = span((-.80, 1.75, .60), (.80, 3.60, 1.36))
    h.cut(up, low, mat=INSIDE)
    h.cut(*[wind(s, .09) for s in (-1, 1)], *[quarter(s, .09) for s in (-1, 1)], mat=PAINT)
    h.to(b, PAINT)
    b.both(lambda s: side(b, s))
    bow(b)
    roof(b)
    tail(b)
    under(b)
    return b


def wind(s, d, grow=0.0, off=0.0):
    """One half of the windscreen as a slab d thick each way round its plane."""
    m = Matrix((V((-1, 0, 0)), SD, SN)).transposed()
    return extrude(rounded(.86 + grow, .46 + grow, .07), 'z', -d, d).turn(Matrix.Translation(V((s * .495, 0, 0)) + (SA + SB) / 2 + SN * off) @ m.to_4x4())


def quarter(s, d, grow=0.0, off=0.0):
    q = [(.14 - grow, 1.575 - grow), (.66 + grow, 1.575 - grow), (.66 + grow, 1.93 + grow), (.49 - grow * .4, 1.93 + grow)]
    a = [CP + CD * t + CN * (off - d) for t, _ in q]
    c = [CP + CD * t + CN * (off + d) for t, _ in q]
    r = [[V((s * p.x, p.y, z)) for p, (_, z) in zip(k, q)] for k in (a, c)]
    return bridge(r)


def sx(z):
    """Half the hull's width at height z."""
    return 1.42 - (z - 1.28) * .0705 if z > 1.28 else 1.42 - (1.28 - z) * .109


def side(b, s):
    # the long pressed ribs; the ones at wheel height stop at the arches
    def rib(z, y0, y1, r=.017):
        b.pipe([(sx(z) - .003, y0, z), (sx(z) - .003, y1, z)], r, PAINT, 6)
    rib(2.02, 3.02, -4.42, .020)
    for z in (1.87, 1.645, 1.45):
        rib(z, 2.97, -4.44)
    span((1.38, 4.30, 1.262), (1.436, -4.44, 1.298)).bevel(.012, 1).to(b, PAINT)
    for z, e in ((1.07, .32), (.86, .21), (.64, .10)):
        for y0, y1 in ((3.98 - (1.07 - z) * 1.2, 3.03 + e * .36), (1.94 + e * .30, .38 - e * .30), (-.86 - e * .30, -2.28 - e * .30), (-3.62 + e * .30 - .02 - (.22 - e * .6), -4.34 + (1.07 - z) * .9)):
            if y0 - y1 > .25:
                rib(z, y0 - .02, y1 + .02, .015)
    # rolled lips of the wheel arches
    for a in ARCH:
        b.pipe([(sx(z) + .002, y, z) for y, z in a[1:-1]], .015, PAINT, 5)
    # sunk steps with their dark hollows, a flush locker lid, tow cable of the left-hand side only
    for y, z, w, h in ((-1.14, 1.76, .22, .20), (.52, 1.545, .15, .13)):
        b.box((sx(z) + .0005, y, z), (.006, w, h), DARK, 0, rot('Y', -4))
        b.pipe(round_path([V((sx(z) + .004, y - w / 2, z + h / 2)), V((sx(z) + .004, y + w / 2, z + h / 2)), V((sx(z) + .004, y + w / 2, z - h / 2)), V((sx(z) + .004, y - w / 2, z - h / 2)), V((sx(z) + .004, y - w / 2, z + h / 2))], .02, 1), .008, PAINT, 4)
    for y in (-3.86, -4.10):
        b.lathe([(.048, 0), (.048, .016), (.034, .020), (.030, .008), (0, .008)], (sx(1.17), y, 1.17), (1, 0, 0), PAINT, 14, cap=False)
    for y in (3.44, 3.60, 3.76):
        b.lathe([(.046, 0), (.046, .014), (.034, .018), (.030, .006), (0, .006)], (sx(1.16), y, 1.13), (1, 0, 0), PAINT, 14, cap=False)
    # grab irons up the side behind the cab, mirror, marker lamp
    for z in (1.35, 1.55, 1.75):
        b.pipe(round_path([V((sx(z) - .01, 1.62, z)), V((sx(z) + .055, 1.62, z)), V((sx(z) + .055, 1.36, z)), V((sx(z) - .01, 1.36, z))], .03, 3), .011, PAINT, 5)
    b.pipe([V((1.20, 3.66, 1.50)), V((1.34, 3.82, 1.66)), V((1.42, 3.84, 1.80))], .013, DARK, 6)
    extrude(rounded(.17, .30, .035), 'y', -.020, .020).turn(Matrix.Translation((1.43, 3.845, 1.92))).bevel(.008, 1).to(b, DARK)
    b.plate((1.43, 3.823, 1.92), .145, .27, .004, .03, GLASS, (0, -1, 0))
    # window frames: a raised rubber and steel edge
    o = [(SA + SB) / 2 + V((.495 + x, 0, 0)) + SD * y + SN * .004 for x, y in rounded(.89, .49, .08)]
    b.pipe(o + [o[0]], .013, RUBBER, 5)
    q = [CP + CD * t + V((0, 0, z - CP.z)) + CN * .004 for t, z in ((.125, 1.562), (.672, 1.562), (.672, 1.942), (.482, 1.942), (.125, 1.562))]
    b.pipe(q, .012, RUBBER, 5)
    # wiper on each pane
    c = SB + SD * .06 + SN * .03 + V((.40, 0, 0))
    b.pipe([c, c + SD * .16 + V((.16, 0, 0)), c + SD * .20 + V((.24, 0, 0))], .006, DARK, 4)
    b.pipe([c + SD * .08 + V((.27, 0, 0)), c + SD * .36 + V((.17, 0, 0))], .008, DARK, 4)


def bow(b):
    d = (V((0, 4.50, 1.285)) - V((0, 3.74, 1.50))).normalized()
    n = V((0, -d.z, d.y))
    R_ = Matrix((V((1, 0, 0)), d, n)).transposed()
    at = lambda x, t, h=0.0: V((x, 3.74, 1.50)) + d * t + n * h
    # the trim vane lying folded on the foredeck: a ribbed sheet with its hinges and push rods
    o = extrude([(-1.20, .10), (1.20, .10), (1.20, .74), (1.12, .80), (-1.12, .80), (-1.20, .74)], 'z', .014, .034).turn(Matrix.Translation((0, 3.74, 1.50)) @ R_.to_4x4())
    o.bevel(.006, 1).to(b, PAINT)
    for t in (.17, .71):
        b.box(at(0, t, .040), (2.24, .030, .020), PAINT, 0, R_)
    for k in range(7):
        b.box(at(-.96 + k * .32, .44, .039), (.028, .50, .018), PAINT, 0, R_)
    def half(s):
        for x in (.30, 1.02):
            b.cyl(at(x - .07, .79, .030), at(x + .07, .79, .030), .022, PAINT, 8)
        # head lamps in hoops on the bow's corners, tow hooks, hand rail
        c = V((1.13, 4.43, 1.40))
        de.lamp(b, c, .082, .11)
        b.cyl(c + V((0, -.06, -.06)), c + V((0, -.06, -.16)), .022, PAINT, 8)
        b.pipe(round_path([c + V((-.11, -.05, -.13)), c + V((-.11, .08, -.11)), c + V((-.11, .08, .10)), c + V((.11, .08, .10)), c + V((.11, .08, -.11)), c + V((.11, -.05, -.13))], .04, 2), .011, PAINT, 5)
        b.pipe(round_path([V((.62, 4.48, 1.12)), V((.62, 4.68, 1.14)), V((.84, 4.68, 1.14)), V((.84, 4.48, 1.12))], .05, 3), .020, PAINT, 6)
        b.box((.96, 4.50, 1.20), (.10, .09, .07), PAINT, .010)
        b.box((.96, 4.547, 1.20), (.075, .008, .045), LAMP, 0)
        # pressed ribs on the slanting bow plate
        nn = V((0, .39, -.60)).normalized()
        u = V((0, .60, .39)).normalized()
        R2 = Matrix((V((1, 0, 0)), nn, u)).transposed()
        for x in (.18, .50, .82, 1.10):
            b.box(V((x, 4.22, .935)) + nn * .004, (.040, .022, .46), PAINT, .008, R2)
        # whip aerial foot beside the screen
    b.both(half)
    b.lathe([(.05, 0), (.05, .04), (.032, .05), (.032, .10), (.018, .13), (.006, .22)], (1.02, 3.92, 1.45), (0, 0, 1), DARK, 8)
    b.cyl((1.02, 3.92, 1.66), (1.03, 3.88, 3.9), .006, DARK, 4)


def roof(b):
    z = 2.06
    n, u = V((0, 0, 1)), V((0, 1, 0))
    # the screen's visor edge and the strip with its bolts
    span((-1.34, 3.21, 2.045), (1.34, 3.275, 2.085)).bevel(.010, 1).to(b, PAINT)
    def half(s):
        # the cab's air hoods: low wedges open to the rear
        h = bridge([[V((x, y, q)) for x, q in ((.80, z - .02), (1.33, z - .02), (1.33, z + a), (1.26, z + c), (.84, z + c), (.80, z + a))] for y, a, c in ((3.14, .012, .020), (2.72, .13, .17), (2.30, .15, .19))])
        h.cut(span((.845, 2.20, z + .012), (1.285, 2.42, z + .145)), mat=DARK).bevel(.010, 1).to(b, PAINT)
        for k in range(5):
            y = 2.86 - k * .10
            q = z + (.17 if y < 2.72 else .17 - (y - 2.72) * .36) + .001
            b.box((1.05, y, q), (.34, .030, .012), PAINT, 0, rot('X', -19 if y > 2.72 else -3))
        # long ribs and hatch rails on the roof's edges
        for y0, y1 in ((2.1, .9), (.7, -.9), (-1.2, -2.7)):
            for x in (1.08, 1.20):
                b.box((x, (y0 + y1) / 2, z + .003), (.030, y0 - y1, .014), PAINT, 0)
        # engine bay lids at the back with their frames
        craft.lid(b, (.98, -3.62, z), n, u, .62, 1.14, .05, .030)
        for y in (-3.20, -4.04):
            b.cyl((.66, y - .06, z + .03), (.66, y + .06, z + .03), .018, PAINT, 8)
            b.box((1.25, y, z + .035), (.06, .05, .03), STEEL, 0)
        b.pipe(round_path([V((1.10, -3.70, z + .02)), V((1.10, -3.70, z + .08)), V((1.10, -3.52, z + .08)), V((1.10, -3.52, z + .02))], .03, 2), .010, PAINT, 5)
    b.both(half)
    # crew's hatch over the cab, its hinges, search lamp; the plates before and behind the turret
    craft.lid(b, (0, 2.42, z), n, u, .64, .56, .10, .040)
    craft.lid(b, (0, 2.42, z + .038), n, u, .50, .42, .08, .012)
    for x in (-.20, .20):
        b.cyl((x - .06, 2.125, z + .03), (x + .06, 2.125, z + .03), .020, PAINT, 8)
    handle(b, (-.08, 2.56, z + .05), (.08, 2.56, z + .05), (0, 0, .045), .011)
    c = V((-.62, 3.02, z + .16))
    b.cyl(c + V((0, -.03, -.06)), c + V((0, -.03, -.17)), .020, PAINT, 8)
    de.lamp(b, c, .078, .10)
    craft.lid(b, (0, 1.34, z), n, u, 1.50, .82, .03, .012)
    b.bolts([V((x, 1.34 + d, z + .012)) for x in (-.70, -.35, 0, .35, .70) for d in (-.36, .36)], n, .012, .009, STEEL)
    craft.lid(b, (0, -1.98, z), n, u, 1.50, 1.20, .03, .012)
    b.bolts([V((x, -1.98 + d, z + .012)) for x in (-.70, -.35, 0, .35, .70) for d in (-.55, .55)], n, .012, .009, STEEL)
    craft.lid(b, (.30, -2.16, z + .010), n, u, .56, .56, .07, .022)
    for k in range(4):
        b.box(V((.30, -2.16, z + .036)) + rot('Z', 45 + k * 90) @ V((.15, 0, 0)), (.22, .030, .010), PAINT, 0, rot('Z', 45 + k * 90))
    # radiator grilles between the lids
    b.box((0, -3.28, z + .004), (1.18, .58, .012), DARK, 0)
    for k in range(13):
        b.box((0, -3.52 + k * .040, z + .018), (1.18, .010, .024), PAINT, 0, rot('X', 35))
    for x in (-.60, -.20, .20, .60):
        b.box((x, -3.28, z + .018), (.026, .60, .034), PAINT, 0)
    for y in (-2.975, -3.585):
        b.box((0, y, z + .018), (1.226, .026, .034), PAINT, 0)
    craft.lid(b, (0, -3.98, z), n, u, 1.16, .68, .04, .020)
    for x in (-.29, 0, .29):
        b.box((x, -3.98, z + .024), (.026, .60, .012), PAINT, 0)
    b.lathe([(1.02, -.02), (1.02, .030), (.80, .034)], RING, n, PAINT, 36, cap=False)
    # folded poles and tools along the left edge
    b.cyl((-1.12, 1.9, z + .045), (-1.12, .2, z + .045), .020, WOOD, 6)
    for y in (1.7, .45):
        b.box((-1.12, y, z + .03), (.07, .035, .07), PAINT, 0)


def tail(b):
    n = V((0, -1, 0))
    yb = lambda z: -4.50 + (z - 1.92) * .0 + max(0, 1.92 - z) * .05
    # big pressed panel in the middle, three rows of ribs
    craft.lid(b, (0, yb(1.45) - .002, 1.44), (0, -1, -.05), (0, 0, 1), 1.20, .46, .14, .022)
    for z in (1.34, 1.44, 1.54):
        b.box((0, yb(z) - .026, z), (.92, .020, .030), PAINT, .008)
    for z in (1.20, 1.69):
        b.pipe([(-1.28, yb(z) + .002, z), (1.28, yb(z) + .002, z)], .016, PAINT, 6)
    # three exhaust air openings under the roof's edge on the right
    for x in (.18, .50, .82):
        b.box((x, -4.502, 1.88), (.27, .008, .20), DARK, 0)
        o = [V((x + a, -4.508, 1.88 + c)) for a, c in rounded(.29, .22, .05)]
        b.pipe(o + [o[0]], .012, PAINT, 5)
    def half(s):
        # water jet outlets: round doors with their arms; lamps; towing eyes; grab irons
        b.lathe([(.24, -.02), (.24, .05), (.22, .065), (.20, .065), (.195, .030), (.06, .045), (0, .046)], (.98, yb(1.35), 1.36), n, PAINT, 28, cap=False)
        b.box((.98, yb(1.35) - .060, 1.36), (.36, .030, .045), PAINT, .008, rot('Y', 35))
        b.lathe([(.05, 0), (.05, .03), (0, .034)], (.98, yb(1.35) - .05, 1.36), n, STEEL, 12, cap=False)
        cube((1.27, -4.53, 1.80), (.13, .07, .20)).bevel(.012, 1).to(b, PAINT)
        b.box((1.27, -4.567, 1.845), (.095, .008, .070), "Red", 0)
        b.box((1.27, -4.567, 1.755), (.095, .008, .070), "Lamp", 0)
        b.box((.66, -4.28, .92), (.14, .14, .14), PAINT, .014)
        b.pipe(round_path([V((.60, -4.33, .94)), V((.60, -4.48, .90)), V((.72, -4.48, .90)), V((.72, -4.33, .94))], .05, 3), .021, STEEL, 7)
        b.pipe(round_path([V((1.16, -4.49, 1.62)), V((1.16, -4.55, 1.62)), V((.90, -4.55, 1.62)), V((.90, -4.49, 1.62))], .03, 3), .011, PAINT, 5)
    b.both(half)
    # the silencer drum that stands out at the left
    b.lathe([(0, .0), (.155, .0), (.155, .24), (.135, .26), (.115, .262), (.110, .14), (0, .14)], (-.62, -4.46, 1.84), n, PAINT, 22, cap=False)
    b.lathe([(.112, .142), (0, .144)], (-.62, -4.46, 1.84), n, DARK, 18, cap=False)


def under(b):
    for y in AXLES:
        b.cyl((-1.02, y, WZ), (1.02, y, WZ), .070, DARK, 10)
        b.lathe([(0, -.17), (.13, -.15), (.20, -.05), (.20, .05), (.13, .15), (0, .17)], (0, y, .52), (1, 0, 0), DARK, 14)
        for s in (-1, 1):
            b.lathe([(.24, -.02), (.24, .05), (.12, .08), (0, .08)], (s * .88, y, WZ), (s, 0, 0), DARK, 14)
            for d in (-.24, .24):                                       # torsion bar arms, dampers
                b.pipe([(s * .82, y + d * 1.9, .74), (s * .98, y + d * .4, WZ + .06)], .036, DARK, 6)
            b.cyl((s * .93, y + .16, WZ + .05), (s * .90, y + .26, 1.18), .036, DARK, 8)


def turret():
    t = Part("Turret", RING)
    z = RING.z
    n = V((0, 0, 1))
    t.lathe([(0, .035), (.94, .036), (.94, .09), (.90, .10), (.90, .16), (0, .162)], RING, n, PAINT, 36, cap=False)
    span((-.56, -1.28, z + .10), (.56, 1.16, z + .30)).bevel(.020).to(t, PAINT)
    # equipment boxes down both sides, leaning outer faces, held by bands
    def sidebox(s):
        sec = [(.50, z + .05), (1.10, z + .05), (1.16, z + .12), (1.16, z + .24), (.98, z + .42), (.62, z + .44), (.50, z + .40)]
        extrude(sec, 'y', 1.16, -1.22).bevel(.014).to(t, PAINT)
        for y in (.92, .48, .04, -.40, -.84):
            bridge([[V((x + (.012 if x > .9 else 0), y + d, q + (.012 if q > z + .3 else 0))) for x, q in sec] for d in (.022, -.022)]).to(t, PAINT)
        for y in (.70, .26, -.18, -.62):
            t.box((1.168, y, z + .18), (.018, .06, .05), STEEL, 0)
            t.box((1.075, y, z + .338), (.02, .26, .10), PAINT, .004, rot('Y', -45))
        # cable runs and small motors on top of them
        b_ = V((.80, .18, z + .50))
        cube(b_, (.24, .30, .15)).bevel(.016, 1).to(t, PAINT)
        t.cyl(b_ + V((0, -.15, .02)), b_ + V((0, -.36, .02)), .060, PAINT, 12)
        t.lathe([(0, -.01), (.075, -.01), (.075, .05), (0, .055)], b_ + V((0, .14, .02)), (0, 1, 0), STEEL, 12, cap=False)
        t.pipe(round_path([b_ + V((.05, .15, .05)), b_ + V((.05, .34, .06)), b_ + V((-.05, .46, .02)), b_ + V((-.12, .62, .12))], .08, 2), .016, DARK, 5)
    t.both(sidebox)
    tracker(t)
    tower(t)
    return t


def tracker(t):
    """The target tracking radar in front: a tall housing on a round foot, its flat-faced antenna ahead of it, a small
    missile tracking and command antenna at either side, the TV sight on top."""
    z = RING.z
    t.lathe([(0, .27), (.50, .27), (.50, .36), (.43, .40), (.43, .50), (0, .51)], (0, .86, z), (0, 0, 1), PAINT, 28, cap=False)
    o = extrude([(1.28, 2.56), (1.34, 2.72), (1.34, 3.36), (1.22, 3.60), (.62, 3.60), (.42, 3.40), (.42, 2.74), (.56, 2.54)], 'x', -.36, .36)
    o.bevel(.030).to(t, PAINT)
    for s in (-1, 1):
        craft.lid(t, (s * .36, .88, 3.06), (s, 0, 0), (0, 0, 1), .56, .66, .05, .016)
        for y in (.66, 1.10):
            t.box((s * .378, y, 3.415), (.03, .07, .03), STEEL, 0)
    craft.lid(t, (0, .419, 3.06), (0, -1, 0), (0, 0, 1), .48, .44, .05, .016)
    # the antenna: shoulders on its upper corners, round foot; a shallow pan behind the cover, ribs to the housing
    half = [(.0, 2.30), (.17, 2.33), (.31, 2.41), (.42, 2.53), (.475, 2.70), (.475, 3.34), (.455, 3.42), (.34, 3.50), (.325, 3.64), (.24, 3.73), (0, 3.75)]
    ring = half + [(-x, q) for x, q in half[-2:0:-1]]
    c = V((0, 0, 3.04))
    def at(k, y):
        return [V((x * k, y, c.z + (q - c.z) * k)) for x, q in ring]
    bridge([at(.50, 1.30), at(.80, 1.44), at(.975, 1.52), at(1.0, 1.535), at(1.0, 1.60), at(.985, 1.612)]).to(t, PAINT)
    face = at(.965, 1.611)
    front = at(.955, 1.630)
    bridge([face, front]).bevel(.006, 1, 40).to(t, CANVAS)
    t.bolts([V((x * .90, 1.631, c.z + (q - c.z) * .93)) for x, q in ring[1::2]] + [V((0, 1.631, 3.04))], (0, 1, 0), .016, .012, STEEL)
    for s in (-1, 1):
        for q in (2.72, 3.04, 3.36):
            t.hexa([(s * .30 - .010, 1.20, q - .05), (s * .30 + .010, 1.20, q - .05), (s * .43 + .010, 1.53, q - .02), (s * .43 - .010, 1.53, q - .02), (s * .30 - .010, 1.20, q + .05), (s * .30 + .010, 1.20, q + .05), (s * .43 + .010, 1.53, q + .02), (s * .43 - .010, 1.53, q + .02)], PAINT)
    def command(s):
        x = .68
        cube((x, .84, 2.96), (.40, .42, .62)).bevel(.022).to(t, PAINT)
        t.cyl((.34, .86, 2.94), (.50, .86, 2.94), .12, PAINT, 14)
        cube((x - .02, .88, 2.58), (.22, .26, .20)).bevel(.014, 1).to(t, PAINT)
        craft.lid(t, (x + .20, .84, 2.98), (1, 0, 0), (0, 0, 1), .28, .42, .03, .014)
        t.bolts([(x + .214, .84 + a, 2.98 + c_) for a in (-.11, .11) for c_ in (-.18, 0, .18)], (1, 0, 0), .012, .010, STEEL)
        for dz in (-.20, -.10, 0, .10):                                     # cooling ribs on its back
            t.box((x, .622, 2.96 + dz), (.32, .03, .022), PAINT, 0)
        t.lathe([(.14, 0), (.215, .10), (.225, .12), (.225, .17), (.215, .18)], (x, 1.04, 3.08), (0, 1, 0), PAINT, 26, cap=False)
        t.lathe([(.216, .178), (.205, .190), (0, .196)], (x, 1.04, 3.08), (0, 1, 0), CANVAS, 26, cap=False)
        t.bolts([(x + math.cos(a) * .185, 1.228, 3.08 + math.sin(a) * .185) for a in [math.tau * k / 8 for k in range(8)]], (0, 1, 0), .011, .009, STEEL)
        for dx, q, r in ((.07, 2.775, .062), (-.09, 2.79, .045)):
            t.cyl((x + dx, 1.02, q), (x + dx, 1.13, q), r, PAINT, 14)
            t.lathe([(r * .96, 0), (r * .7, r * .5), (0, r * .75)], (x + dx, 1.128, q), (0, 1, 0), LAMP, 14, cap=False)
        t.pipe(round_path([V((x + .06, .70, 2.66)), V((x + .06, .62, 2.48)), V((.72, .46, 2.50))], .08, 3), .018, DARK, 6)
    t.both(command)
    # the "Karat" television sight on its pivot
    t.lathe([(.10, 0), (.10, .07), (.07, .09)], (0, .96, 3.59), (0, 0, 1), PAINT, 16)
    cube((0, .92, 3.76), (.30, .62, .17)).bevel(.020).to(t, PAINT)
    t.lathe([(.075, .0), (.082, .02), (.082, .20), (.070, .205), (.066, .10), (0, .10)], (.05, 1.22, 3.76), (0, 1, 0), PAINT, 18, cap=False)
    t.lathe([(.067, .105), (0, .108)], (.05, 1.22, 3.76), (0, 1, 0), GLASS, 16, cap=False)
    t.box((.05, 1.34, 3.852), (.20, .20, .014), PAINT, 0)
    t.cyl((-.09, .58, 3.78), (-.09, .46, 3.78), .04, DARK, 10)


def tower(t):
    """The column behind: it carries the launchers' pivots and the search radar."""
    z = RING.z
    o = extrude([(-.40, z + .28), (-.50, 3.05), (-.58, 3.42), (-1.14, 3.42), (-1.24, 3.05), (-1.26, z + .28)], 'x', -.235, .235)
    o.bevel(.022).to(t, PAINT)
    craft.lid(t, (0, -.455, 2.78), (0, 1, .14), (0, 0, 1), .34, .48, .04, .016)
    craft.lid(t, (0, -1.250, 2.78), (0, -1, 0), (0, 0, 1), .34, .48, .04, .016)
    for k in range(4):
        t.box((0, -1.19, 3.14 + k * .055), (.30, .03, .020), PAINT, 0)
    t.lathe([(.27, 0), (.27, .06), (.23, .08), (.23, .24), (.26, .26), (.26, .30)], (0, RADAR.y, 3.41), (0, 0, 1), PAINT, 26)
    for s in (-1, 1):
        cube((s * .33, RADAR.y, 3.50), (.16, .26, .24)).bevel(.018, 1).to(t, PAINT)
    t.pipe(round_path([V((.0, -1.10, 3.52)), V((0, -1.36, 3.56)), V((0, -1.44, 3.36)), V((0, -1.27, 3.02))], .12, 4), .024, DARK, 6)
    # stands for the launchers' pivots, and braces to the tracking radar's housing
    def half(s):
        extrude([(-1.50, z + .28), (-.98, z + .28), (-1.14, 2.90), (-1.36, 2.90)], 'x', .27, .33).bevel(.012, 1).to(t, PAINT)
        t.cyl((.24, TRUNNION.y, TRUNNION.z), (.37, TRUNNION.y, TRUNNION.z), .075, STEEL, 14)
        t.cyl((.20, -.52, 2.98), (.20, .44, 2.98), .018, PAINT, 6)
    t.both(half)


def gun():
    """Both three-missile containers on their lifting frame, as they ride: pointing up at 28 degrees."""
    g = Part("Gun", TRUNNION)
    W, H, L = 1.02, .43, 3.14
    R3 = LM.to_3x3()
    at = lambda x, y, q: LM @ V((x, y, q))
    def half(s):
        m = LM
        core = cube((0, 0, 0), (W - .03, L - .04, H - .03)).bevel(.012, 1).turn(m)
        core.to(g, PAINT)
        # the pressed ribs that go round it, closer than a hand
        for k in range(33):
            y = -L / 2 + .09 + k * (L - .18) / 32
            g.box(at(0, y, 0), (W, .034, H), PAINT, 0, R3)
        for y in (-L / 2 + .012, L / 2 - .012):
            g.box(at(0, y, 0), (W + .012, .036, H + .012), PAINT, .006, R3)
        for x in (-W / 6, W / 6):                                        # the joints between the three tubes
            g.box(at(x, 0, 0), (.016, L - .05, H + .016), DARK, 0, R3)
        f = R3 @ V((0, 1, 0))
        for x in (-W / 3, 0, W / 3):
            for e, d in ((L / 2 + .006, 1), (-L / 2 - .006, -1)):
                o = extrude(rounded(.29, .37, .04), 'y', -.010, .010).turn(LM @ Matrix.Translation((x, e, 0)))
                o.to(g, PAINT)
            g.lathe([(.062, 0), (.062, .016), (.050, .022), (.050, .008)], at(x, L / 2 + .014, 0), f, PAINT, 16, cap=False)
            g.lathe([(.051, .016), (0, .020)], at(x, L / 2 + .014, 0), f, LAMP, 16, cap=False)
            g.lathe([(.11, 0), (.10, .014), (0, .020)], at(x, -L / 2 - .014, 0), -f, PAINT, 16, cap=False)
        for x in (-.40, .40):                                            # lifting eyes, strap buckles on top
            for y in (-1.15, 1.10):
                g.pipe(round_path([at(x, y - .06, H / 2), at(x, y - .06, H / 2 + .06), at(x, y + .06, H / 2 + .06), at(x, y + .06, H / 2)], .025, 2), .010, STEEL, 5)
        # the frame under it: two rails, cross pieces, pivot arm, the lifting jack
        for x in (-.34, .34):
            g.box(at(x, -.16, -H / 2 - .055), (.060, 2.30, .085), PAINT, .010, R3)
        for y in (-1.20, -.50, .20, .86):
            g.box(at(0, y, -H / 2 - .075), (.84, .070, .050), PAINT, .008, R3)
        p = V((.42, TRUNNION.y, TRUNNION.z))
        g.hexa([tuple(q) for q in (p + V((-.045, -.13, -.09)), p + V((.045, -.13, -.09)), p + V((.045, .13, -.09)), p + V((-.045, .13, -.09)), at(-.455, -.42, -.24), at(-.365, -.42, -.24), at(-.365, .24, -.24), at(-.455, .24, -.24))], PAINT)
        g.cyl(p + V((-.05, 0, 0)), p + V((.07, 0, 0)), .105, PAINT, 16)
        g.cyl(p + V((-.06, 0, 0)), (1.18, p.y, p.z), .035, PAINT, 8)
        a, c = V((.96, -.66, 2.52)), at(.14, .30, -H / 2 - .09)
        g.cyl(a, a.lerp(c, .58), .050, PAINT, 10)
        g.cyl(a.lerp(c, .55), c, .030, STEEL, 8)
    g.both(half)
    return g


def radar():
    r = Part("Radar", RADAR)
    r.lathe([(0, -.012), (.245, -.010), (.245, .05), (.18, .08), (.13, .09), (.13, .20), (0, .21)], RADAR, (0, 0, 1), PAINT, 24, cap=False)
    c = RADAR + V((0, 0, .27))
    cube(c, (.34, .30, .22)).bevel(.022).to(r, PAINT)
    for s in (-1, 1):
        r.box(c + V((s * .19, 0, .10)), (.035, .16, .26), PAINT, .010)
        r.cyl(c + V((s * .16, 0, .13)), c + V((s * .22, 0, .13)), .060, STEEL, 12)
    cube(c + V((0, -.21, .0)), (.20, .14, .16)).bevel(.014, 1).to(r, PAINT)
    return r


def dish():
    """The search antenna: two open lattice reflectors over each other, the feed on its boom in front."""
    d = Part("Dish", DISH)
    o = DISH
    def sheet(w, h, z0, deep, lean, us, vs, r):
        p = lambda u, v: o + V((u * w / 2, -.12 + deep * u * u + lean * v * v, z0 + v * h / 2))
        for v in (-1, 1):
            d.pipe([p(u / 6, v) for u in range(-6, 7)], r, PAINT, 5)
        for u in us:
            d.pipe([p(u, v) for v in (-1, -.5, 0, .5, 1)], r * (1 if abs(u) == 1 else .85), PAINT, 4)
        for v in vs:
            d.pipe([p(u / 5, v) for u in range(-5, 6)], r * .42, PAINT, 3)
        return p
    low = sheet(2.04, .62, .36, .30, .10, (-1, -.72, -.46, -.20, .20, .46, .72, 1), (-.72, -.48, -.24, 0, .24, .48, .72), .017)
    for a, c in ((-1, -.72), (-.72, -.46), (.72, .46), (1, .72)):           # diagonals of the outer fields
        d.pipe([low(a, 0) + V((0, -.02, 0)), low(c, 1) + V((0, -.02, 0))], .012, PAINT, 4)
        d.pipe([low(a, 0) + V((0, -.02, 0)), low(c, -1) + V((0, -.02, 0))], .012, PAINT, 4)
    d.pipe([low(u / 6, 0) + V((0, -.03, 0)) for u in range(-6, 7)], .018, PAINT, 5)
    top = sheet(1.02, .46, .96, .08, .06, (-1, -.6, -.2, .2, .6, 1), (), .014)
    for k in range(-9, 10):
        if k % 2:
            d.pipe([top(k / 10, v) for v in (-1, 0, 1)], .005, PAINT, 3)
    # back frame that joins both, pivots, feed boom with its two horns
    for s in (-1, 1):
        d.pipe([o + V((s * .20, .0, .0)), low(s * .2, -1) + V((0, -.03, 0)), low(s * .2, 1) + V((0, -.05, 0)), top(s * .4, -1), top(s * .4, .9) + V((0, -.02, 0))], .018, PAINT, 6)
        d.cyl(o + V((s * .215, 0, 0)), o + V((s * .255, 0, 0)), .075, PAINT, 12)
        d.pipe([o + V((s * .16, .02, .0)), o + V((s * .12, .40, .02)), o + V((s * .05, .74, .22))], .016, PAINT, 5)
    d.cyl(o + V((-.25, 0, 0)), o + V((.25, 0, 0)), .035, PAINT, 8)
    cube(o + V((0, .74, .27)), (.30, .12, .12)).bevel(.012, 1).to(d, PAINT)
    d.box(o + V((0, .672, .27)), (.24, .018, .08), DARK, 0)
    d.pipe([o + V((0, .74, .32)), o + V((0, .66, .66)), o + V((0, .58, .86))], .014, PAINT, 5)
    cube(o + V((0, .55, .90)), (.20, .09, .09)).bevel(.010, 1).to(d, PAINT)
    cube(o + V((0, .02, 1.22)), (.26, .13, .09)).bevel(.010, 1).to(d, PAINT)
    return d


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    for s in (-1, 1):
        wind(s, .004, .012, -.018).to(shut, GLASS)
        quarter(s, .004, .008, -.018).to(shut, GLASS)
    cabin(open_, .79, 1.80, 3.575, .625, 1.445, 2.0, None, (.34, .26), (.20, .05, 42), (.50,), .40, None, INSIDE, INSIDE, ((-.13, .055), (.01, .045), (.13, .045)))
    return [(shut, None), (open_, None)]


def parts():
    return [(body(), None), (tyre("Tyre", TX, AXLES[1], WZ, R, TW, .52, 30, 20, -.050, .12, 12), None), (turret(), None), (gun(), "Turret"), (radar(), "Turret"), (dish(), "Radar")] + openings()

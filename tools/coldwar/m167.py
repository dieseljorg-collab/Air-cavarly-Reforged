"""Towed Vulcan Air Defense System M167 in its firing position: a two-wheeled carriage standing on
three jacks, an open turret with the gunner's seat, the six-barrelled 20 mm M168 and its ranging
radar on the right. From the US Army's published figures: 1.98 m wide, 2.0 m high, 4.9 m with drawbar.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m167", 1024
RING = V((0, 0, .72))
TRUNNION = V((0, .46, 1.28))
MUZZLE = V((0, 2.16, 1.28))
SPOTS = {"Muzzle": MUZZLE}
TEXTS = {}
DECALS = []
GEAR = {}
VIEW, VIEW_Z = .55, 1.0
VIEWS = dict(eye=((0, -.30, 1.868), (0, 2, 1.868), 70), red=((1.0, 1.6, 1.6), (.1, .75, 1.25), 30), near=((-2.2, 1.9, 2.3), (0, 0, 1.1), 46), near_r=((2.2, -1.9, 2.3), (0, 0, 1.1), 46))


def body():
    b = Part("Body")
    # low box chassis with the turret race on top, drawbar to the front with its lunette
    b.loft([[(-.52 * k, -.72 * k, z), (.52 * k, -.72 * k, z), (.52 * k, .72 * k, z), (-.52 * k, .72 * k, z)] for z, k in ((.40, .94), (.43, 1.0), (.62, 1.0), (.65, .96))], PAINT)
    b.lathe([(.50, .64), (.50, .70), (.44, .72), (0, .72)], (0, 0, 0), (0, 0, 1), PAINT, 32, cap=False)
    for s in (-1, 1):
        b.pipe([(s * .40, .66, .52), (s * .30, 1.10, .50), (0, 1.90, .48)], .045, PAINT, 8)
    b.cyl((0, 1.80, .48), (0, 2.42, .47), .050, PAINT, 10)
    b.lathe([(.080, -.022), (.080, .022), (.045, .022), (.045, -.022), (.080, -.022)], (0, 2.49, .47), (0, 0, 1), STEEL, 14, cap=False)
    b.cyl((-.29, 1.12, .50), (.29, 1.12, .50), .035, PAINT, 8)
    # jacks: one under the drawbar, two on outriggers behind
    for x, y in ((0, 2.02), (-.80, -.92), (.80, -.92)):
        if y < 0:
            b.pipe([(math.copysign(.44, x), -.62, .52), (x, y, .50)], .050, PAINT, 8)
        b.cyl((x, y, .06), (x, y, .74), .042, PAINT, 10)
        b.lathe([(0, 0), (.17, 0), (.17, .02), (.06, .07), (.045, .10)], (x, y, 0), (0, 0, 1), PAINT, 16, cap=False)
        b.pipe([(x - .09, y, .76), (x + .09, y, .76), (x + .09, y, .80)], .011, STEEL, 5)
    # wheels on trailing arms, just off the ground
    for s in (-1, 1):
        b.cyl((s * .48, .10, .52), (s * .70, .10, .52), .06, PAINT, 10)
        lo, hi = sorted((s * .66, s * .73))
        b.hexa([(lo, -.22, .40), (hi, -.22, .40), (hi, .16, .46), (lo, .16, .46), (lo, -.22, .50), (hi, -.22, .50), (hi, .16, .58), (lo, .16, .58)], PAINT)
        b.cyl((s * .70, -.16, .45), (s * .80, -.16, .45), .05, PAINT, 8)
        us.wheel(b, s, .885, -.16, .46, .375, .20, .52)
        # flat mudguard
        b.loft([[(s * .885 - .13, -.16 + math.cos(a) * r, .46 + math.sin(a) * r) if k % 2 == 0 else (s * .885 + .13, -.16 + math.cos(a) * r, .46 + math.sin(a) * r) for k, r in ((0, .425), (1, .425))] +
                [(s * .885 + .13, -.16 + math.cos(a) * .435, .46 + math.sin(a) * .435), (s * .885 - .13, -.16 + math.cos(a) * .435, .46 + math.sin(a) * .435)] for a in [math.radians(40 + k * 20) for k in range(6)]], PAINT)
        b.box((s * .64, -.16, .80), (.26, .05, .03), PAINT)
    # battery box and generator at the back, tail lamps
    b.span((-.40, -1.02, .44), (.40, -.70, .74), PAINT, .02)
    b.span((-.41, -1.03, .69), (.41, -.70, .705), PAINT)
    for s in (-1, 1):
        b.lathe([(.042, 0), (.038, .010), (0, .014)], (s * .30, -1.02, .54), (0, -1, 0), LAMP, 10, cap=False)
        b.box((s * .16, -1.03, .62), (.04, .02, .08), STEEL)
    return b


def turret():
    t = Part("Turret", RING)
    # turntable with an open tub: floor, side walls stepping up to the trunnions
    t.lathe([(.46, .725), (.58, .73), (.60, .75), (.60, .79), (0, .79)], (0, 0, 0), (0, 0, 1), PAINT, 32, cap=False)
    for s in (-1, 1):
        t.prism([(.50, .78), (-.50, .78), (-.56, 1.02), (-.20, 1.05), (.20, 1.36), (.54, 1.42), (.64, 1.28)], 'x', s * .43 - .035, s * .43 + .035, PAINT, .010)
        t.lathe([(.095, -.02), (.095, .05), (.06, .065), (0, .065)], (s * .45, TRUNNION.y, TRUNNION.z), (s, 0, 0), PAINT, 16, cap=False)
        t.bolts([(s * .467, y, z) for y, z in ((-.42, .86), (-.10, .86), (.25, .86), (-.10, 1.10), (.30, 1.18))], (s, 0, 0), .014, .012, STEEL)
    t.span((-.40, .44, .78), (.40, .50, .92), PAINT, .010)
    # the gunner sits behind the gun: seat, back rest, foot rests, his control handles
    t.box((0, -.40, 1.00), (.42, .38, .07), CANVAS, .02)
    t.box((0, -.625, 1.26), (.42, .07, .44), CANVAS, .02, rot('X', 10))
    t.span((-.20, -.60, .78), (.20, -.24, .965), PAINT, .012)
    for s in (-1, 1):
        t.pipe([(s * .21, -.60, 1.00), (s * .23, -.68, 1.30), (s * .20, -.70, 1.46)], .016, PAINT, 5)
        t.pipe([(s * .06, -.06, 1.02), (s * .13, -.10, 1.10), (s * .13, -.12, 1.19)], .014, DARK, 6)
    t.pipe([(0, .02, .79), (0, -.04, 1.02), (.0, -.06, 1.04)], .024, PAINT, 6)
    # ammunition: a big drum-shaped box on the left, its feed chute to the gun
    t.lathe([(0, -.28), (.27, -.28), (.29, -.26), (.29, .26), (.27, .28), (0, .28)], (-.76, .16, 1.10), (0, 1, 0), PAINT, 20, cap=False)
    for y in (.0, .30):
        t.lathe([(.280, -.018), (.300, -.014), (.300, .014), (.280, .018)], (-.76, y, 1.10), (0, 1, 0), STEEL, 20, cap=False)
    t.span((-.80, -.06, .76), (-.44, .38, .86), PAINT, .012)
    t.pipe([(-.62, .36, 1.34), (-.48, .46, 1.46), (-.30, .50, 1.44), (-.15, .50, 1.36)], .058, STEEL, 4)
    # radar on the right: electronics box, its dish on a mount that follows the gun
    t.span((.47, -.34, .84), (.86, .14, 1.16), PAINT, .02)
    for k in range(5):
        t.box((.864, -.26 + k * .08, 1.0), (.012, .03, .20), DARK)
    t.span((.50, -.30, .76), (.80, .10, .85), DARK)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    g.mx = Matrix.Translation((0, .30, 0))          # drawn about y .16, the gun sits .30 further forward
    # rotor housing, clamps, six barrels, muzzle clamp
    g.lathe([(0, -.46), (.10, -.46), (.125, -.44), (.125, -.10), (.150, -.08), (.150, .20), (.120, .24), (.100, .36), (.085, .38), (0, .38)], (0, 0, z), (0, 1, 0), GUN, 18, cap=False)
    for k in range(6):
        a = math.tau * (k + .5) / 6
        x, zz = math.cos(a) * .058, z + math.sin(a) * .058
        g.lathe([(.024, .34), (.022, .90), (.019, 1.00), (.018, 1.86), (.0105, 1.86), (.010, 1.76), (0, 1.75)], (x, 0, zz), (0, 1, 0), GUN, 8, cap=False)
    for y, r in ((.86, .092), (1.40, .086), (1.74, .084)):
        g.lathe([(.03, y - .022), (r, y - .020), (r, y + .020), (.03, y + .022)], (0, 0, z), (0, 1, 0), STEEL, 16, cap=False)
    # drive motor under it, cradle, trunnion tube
    g.lathe([(0, -.40), (.055, -.40), (.055, -.12), (0, -.12)], (.09, 0, z - .16), (0, 1, 0), DARK, 12, cap=False)
    for s in (-1, 1):
        g.span((s * .150, -.24, z - .06), (s * .185, .34, z + .04), PAINT)
    g.cyl((-.43, .16, z), (.43, .16, z), .045, STEEL, 10)
    g.span((-.180, .02, z - .20), (.180, .10, z - .03), PAINT, .010)
    g.span((-.180, .22, z - .19), (.180, .30, z - .03), PAINT, .010)
    g.mx = Matrix.Identity(4)
    # M61 lead-computing sight on a bridge over the gun, going up and down with it
    g.pipe([(-.40, .34, 1.36), (-.33, .24, 1.62), (-.14, .14, 1.68), (.14, .14, 1.68), (.33, .24, 1.62), (.40, .34, 1.36)], .020, PAINT, 6)
    g.box((0, .13, 1.74), (.22, .22, .13), GUN, .015)
    g.box((0, .08, 1.961), (.184, .10, .012), GUN)
    ring = [(math.cos(q) * .030, .08, 1.868 + math.sin(q) * .030) for q in [math.tau * k / 20 for k in range(21)]]
    g.pipe(ring, .0016, GUN, 4)                                    # its lead ring and cross hairs
    for a, c in (((-.078, 1.868), (-.030, 1.868)), ((.030, 1.868), (.078, 1.868)), ((0, 1.80), (0, 1.838)), ((0, 1.898), (0, 1.95))):
        g.pipe([(a[0], .08, a[1]), (c[0], .08, c[1])], .0016, GUN, 4)
    for x in (-.085, .085):
        g.box((x, .08, 1.87), (.014, .10, .17), GUN)
    g.mx = Matrix.Translation((0, .30, 0))
    # radar dish turning with the gun in height
    c = V((.66, .36, 1.40))
    g.cyl((.40, .16, z), (.62, .16, z + .02), .040, PAINT, 10)
    g.box((.66, .18, 1.36), (.16, .22, .20), PAINT, .018)
    n = V((0, 1, 0))
    g.lathe([(0, -.045), (.10, -.040), (.20, -.005), (.245, .045), (.252, .050), (.245, .060)], c, n, PAINT, 22, cap=False)
    g.lathe([(.245, .060), (.19, .010), (.10, -.022), (0, -.030)], c, n, PAINT, 22, cap=False)
    g.cyl(c + V((0, -.03, 0)), c + V((0, .15, 0)), .013, STEEL, 6)
    g.lathe([(0, .13), (.032, .14), (.032, .175), (0, .185)], c, n, DARK, 10, cap=False)
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 2
        g.pipe([c + V((math.cos(a) * .23, .05, math.sin(a) * .23)), c + V((0, .16, 0))], .007, STEEL, 4)
    return g


def parts():
    return [(body(), None), (turret(), None), (gun(), "Turret")]

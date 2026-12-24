"""TOW anti-tank missile launcher M220 on its tripod, set up on the ground: launch tube, day sight
with the AN/TAS-4 night sight above it, traversing unit, guidance set and a spare round alongside.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "tow", 512
RING = V((0, 0, .62))
TRUNNION = V((0, 0, .98))
MUZZLE = V((0, 1.22, .98))
SPOTS = {"Muzzle": MUZZLE, "Launcher": MUZZLE}
TEXTS = {}
DECALS = []
GEAR = {}
VIEW, VIEW_Z = .33, .65
VIEWS = dict(near=((-1.5, -1.6, 1.7), (0, 0, .7), 50))


def body():
    b = Part("Body")
    # tripod: hub and three legs with feet, one of them to the front
    b.lathe([(.075, .44), (.10, .46), (.10, .58), (.12, .60), (.12, .62), (0, .62)], (0, 0, 0), (0, 0, 1), PAINT, 18, cap=False)
    b.lathe([(0, .44), (.075, .44)], (0, 0, 0), (0, 0, 1), PAINT, 18, cap=False)
    for k in range(3):
        d = rot('Z', k * 120) @ V((0, 1, 0))
        u = rot('Z', k * 120) @ V((1, 0, 0))
        a, c = d * .07 + V((0, 0, .53)), d * .74 + V((0, 0, .05))
        b.pipe([a, a.lerp(c, .55)], .034, PAINT, 8)
        b.pipe([a.lerp(c, .50), c], .024, PAINT, 8)
        b.lathe([(.022, -.03), (.046, -.02), (.046, .02), (.022, .03)], a.lerp(c, .55), c - a, STEEL, 10, cap=False)
        b.lathe([(0, 0), (.075, 0), (.075, .012), (.03, .04), (0, .045)], d * .75, (0, 0, 1), PAINT, 12, cap=False)
        b.box(a, (.09, .10, .10), PAINT, .012, rot('Z', k * 120))
    # missile guidance set on the ground to the left with its cable
    b.span((-.86, -.16, .0), (-.44, .26, .30), PAINT, .02)
    b.span((-.87, -.17, .24), (-.43, .27, .255), PAINT)
    b.box((-.65, .265, .12), (.26, .012, .13), DARK)
    for x in (-.74, -.65, -.56):
        b.lathe([(.022, 0), (.018, .014), (0, .016)], (x, .27, .13), (0, 1, 0), STEEL, 8, cap=False)
    handle(b, (-.75, .05, .30), (-.55, .05, .30), (0, 0, .05))
    b.pipe([(-.56, .28, .10), (-.50, .38, .03), (-.28, .32, .02), (-.12, .10, .20), (-.08, .02, .50)], .016, DARK, 6)
    # a spare missile in its container on two sleepers, right of the gun
    for y in (-.55, .35):
        b.box((.95, y, .035), (.36, .09, .07), WOOD)
    container(b, V((.95, -.10, .18)))
    return b


def container(b, c, L=1.28):
    """An encased TOW round: a tube with end rings and its forward handling ring."""
    h = L / 2
    b.lathe([(0, -h), (.108, -h), (.108, -h + .05), (.089, -h + .06), (.089, h - .10), (.110, h - .09), (.110, h - .01), (.100, h), (0, h)], c, (0, 1, 0), PAINT, 16, cap=False)
    for y in (-.25, .15):
        b.lathe([(.091, -.012), (.096, -.008), (.096, .008), (.091, .012)], c + V((0, y, 0)), (0, 1, 0), DARK, 16, cap=False)


def turret():
    """Traversing unit: a drum with the yoke arms and the gunner's control knobs."""
    t = Part("Turret", RING)
    t.lathe([(.09, .60), (.118, .622), (.125, .66), (.125, .76), (.10, .79), (0, .79)], (0, 0, 0), (0, 0, 1), PAINT, 20, cap=False)
    for s in (-1, 1):
        t.prism([(.085, .74), (-.085, .74), (-.06, 1.00), (-.03, 1.04), (.03, 1.04), (.06, 1.00)], 'x', s * .135 - .018, s * .135 + .018, PAINT, .006)
        t.span((min(s * .08, s * .15), -.08, .72), (max(s * .08, s * .15), .08, .76), PAINT)
        t.cyl((s * .15, 0, .98), (s * .175, 0, .98), .045, PAINT, 12)
        t.pipe([(s * .08, -.10, .70), (s * .12, -.20, .70)], .016, PAINT, 6)
        t.lathe([(0, 0), (.036, .005), (.040, .03), (.036, .06), (0, .065)], (s * .12, -.20, .70), (0, -1, 0), DARK, 12, cap=False)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # launch tube open to the front, bridge clamp, the encased round locked in behind
    g.lathe([(.086, -.42), (.100, -.40), (.100, -.10), (.092, -.08), (.092, 1.10), (.102, 1.12), (.102, 1.22), (.088, 1.22), (.084, .90), (0, .88)], (0, 0, z), (0, 1, 0), PAINT, 20, cap=False)
    for y in (.30, .75):
        g.lathe([(.093, -.014), (.099, -.010), (.099, .010), (.093, .014)], (0, y, z), (0, 1, 0), DARK, 18, cap=False)
    container(g, V((0, -.72, z)), .84)
    g.lathe([(.086, -.03), (.120, -.02), (.120, .02), (.086, .03)], (0, -.40, z), (0, 1, 0), STEEL, 18, cap=False)
    g.cyl((-.15, 0, z), (.15, 0, z), .035, STEEL, 10)
    g.box((0, 0, z - .11), (.20, .22, .07), PAINT, .012)
    # optical sight on the left of the tube, night sight on top of it
    g.hexa([(-.30, -.30, z - .06), (-.11, -.30, z - .06), (-.11, .26, z - .06), (-.30, .26, z - .06), (-.30, -.30, z + .10), (-.11, -.30, z + .10), (-.11, .26, z + .12), (-.30, .26, z + .12)], PAINT, .015)
    g.lathe([(.055, 0), (.055, .025), (.047, .028), (.044, .008), (0, .008)], (-.205, .255, z + .03), (0, 1, 0), GLASS, 14, cap=False)
    g.lathe([(0, 0), (.030, 0), (.030, .05), (.042, .07), (.042, .11), (.030, .11), (.026, .09), (0, .09)], (-.205, -.30, z + .02), (0, -1, 0), DARK, 12, cap=False)
    g.span((-.31, -.22, z + .125), (-.08, .22, z + .29), PAINT, .018)
    g.box((-.195, 0, z + .115), (.10, .16, .04), STEEL)
    g.lathe([(.065, 0), (.065, .05), (.056, .055), (.052, .020), (0, .020)], (-.195, .215, z + .21), (0, 1, 0), GLASS, 14, cap=False)
    g.cyl((-.195, -.22, z + .21), (-.195, -.30, z + .21), .026, DARK, 10)
    for k in range(4):
        g.box((-.312, -.12 + k * .06, z + .21), (.008, .022, .10), DARK)
    return g


def parts():
    return [(body(), None), (turret(), None), (gun(), "Turret")]

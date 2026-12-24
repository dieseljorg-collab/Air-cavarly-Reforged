"""122 mm howitzer D-30 (2A18) in its firing position: down on the middle jack and three trails spread
at 120 degrees, wheels lifted, so it can turn all the way round. From US Army photographs and the
manual's figures: 4.88 m barrel with its brake, axis 0.90 m high, 1.95 m wide on its wheels.
"""
from kit import *

NAME, SIZE = "d30", 1024
RING = V((0, 0, .46))
TRUNNION = V((0, -.10, .98))
MUZZLE = V((0, 3.72, .98))
SPOTS = {"Muzzle": MUZZLE}
GREEN = (.080, .092, .043)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.045, .048, .042), .5, .5), Lamp=("clean", (.3, .3, .3), .3, .1), Canvas=("dusty", (.10, .10, .06), .95, 0))
DECALS = []
GEAR = {}
VIEW, VIEW_Z = .62, .9


def body():
    b = Part("Body")
    # base plate on the ground, jack, the turning race
    b.lathe([(.44, 0), (.44, .035), (.30, .055), (.16, .08), (.13, .30), (.30, .32), (.40, .36), (.40, .45), (.33, .47), (0, .47)], (0, 0, 0), (0, 0, 1), PAINT, 24, cap=False)
    for k in range(3):
        a = 180 + k * 120
        r = rot('Z', a)
        m = r.to_4x4()
        b.mx = m
        # a box trail tapering to its spade; two of them hinge on the third's head
        b.loft([[(-w, y, z0), (w, y, z0), (w, y, z1), (-w, y, z1)] for y, w, z0, z1 in ((.24, .13, .20, .42), (.60, .115, .19, .41), (1.90, .085, .13, .30), (2.62, .07, .09, .22))], PAINT)
        b.lathe([(.10, .16), (.10, .46), (.06, .48), (0, .48)], (0, .36, 0), (0, 0, 1), PAINT, 14)
        b.box((0, 2.72, .10), (.46, .035, .20), PAINT, .008, rot('X', -18))
        b.box((0, 2.66, .02), (.40, .24, .03), PAINT, .006)
        b.cyl((0, 2.56, .02), (0, 2.56, .34), .024, STEEL, 8)                    # stake through its eye
        b.lathe([(.045, 0), (.045, .03), (0, .03)], (0, 2.56, .34), (0, 0, 1), STEEL, 8)
        for y in (.95, 1.75):
            handle(b, (.112 if y < 1 else .092, y - .12, .30 if y < 1 else .25), (.112 if y < 1 else .092, y + .12, .30 if y < 1 else .25), (.05, 0, .01), .010)
        b.box((0, 1.35, .355), (.07, .5, .03), STEEL, .006)
        b.mx = Matrix.Identity(4)
    return b


def turret():
    """Upper carriage: cheeks, shield, the lifted wheels, sight and hand wheels."""
    t = Part("Turret", RING)
    t.lathe([(.30, .474), (.42, .475), (.42, .56), (.36, .60), (0, .60)], (0, 0, 0), (0, 0, 1), PAINT, 24, cap=False)
    for s in (-1, 1):
        t.prism([(.36, .54), (-.42, .54), (-.40, .84), (-.24, 1.10), (.02, 1.12), (.20, .86)], 'x', s * .27 - .03, s * .27 + .03, PAINT, .008)
        t.lathe([(.095, -.05), (.095, .05)], (s * .29, TRUNNION.y, TRUNNION.z), (1, 0, 0), PAINT, 14)
        # shield: two plates either side of the barrel, leaning back
        n = V((0, .94, .34)).normalized()
        u = V((0, -.34, .94))
        c = V((0, .40, .92))
        o = [(.17, -.42), (.74, -.42), (.90, -.12), (.90, .24), (.70, .52), (.30, .58), (.17, .46)]
        t.loft([[c + V((s * x, 0, 0)) + u * z - n * .006 for x, z in o], [c + V((s * x, 0, 0)) + u * z + n * .006 for x, z in o]], PAINT)
        t.pipe([(s * .30, .10, .62), (s * .55, .40, .84)], .022, PAINT, 6)
        t.bolts([c + V((s * x, 0, 0)) + u * z + n * .006 for x, z in ((.24, -.3), (.24, .1), (.24, .4), (.66, -.3), (.80, .1))], n, .014, .012, STEEL)
        # wheel arm and wheel, swung up beside the carriage
        t.cyl((s * .30, .02, .66), (s * .62, .02, .66), .065, PAINT, 10)
        t.hexa([(s * .60 - .04, -.05, .60), (s * .60 + .04, -.05, .60), (s * .60 + .04, .09, .60), (s * .60 - .04, .09, .60), (s * .60 - .04, -.42, .80), (s * .60 + .04, -.42, .80), (s * .60 + .04, -.28, .86), (s * .60 - .04, -.28, .86)], PAINT)
        w = tyre("w", .79, -.36, .82, .47, .24, .54, 20, 16, -.035, .16, 6)
        bm = w.bm
        if s < 0:
            bm.transform(Matrix.Translation((0, -.72, 0)) @ Matrix.Rotation(math.pi, 4, 'Z'))
        me = bpy.data.meshes.new("tmp")
        bm.to_mesh(me)
        for p in me.polygons:
            t.add([me.vertices[i].co for i in p.vertices], [tuple(range(len(p.vertices)))], w.mats[p.material_index], False)
        bpy.data.meshes.remove(me)
        t.cyl((s * .56, -.36, .82), (s * .70, -.36, .82), .06, PAINT, 8)
    # laying gear on the left: hand wheels and the panoramic sight
    for c, r in ((V((-.46, -.34, .78)), .12), (V((-.42, -.16, .72)), .10)):
        t.lathe([(r - .012, -.011), (r + .010, -.011), (r + .010, .011), (r - .012, .011), (r - .012, -.011)], c, (1, 0, 0), STEEL, 14, cap=False)
        t.pipe([c + V((0, -r, 0)), c + V((0, r, 0))], .009, STEEL, 4)
        t.cyl(c, c + V((.16, 0, 0)), .016, STEEL, 6)
    t.cyl((-.36, .02, 1.02), (-.36, .02, 1.26), .024, GUN, 8)
    t.box((-.36, .02, 1.31), (.08, .12, .12), GUN, .012)
    t.cyl((-.36, .02, 1.36), (-.36, .02, 1.46), .028, GUN, 10)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # breech ring and block, the tube, its long two-baffle brake
    g.box((0, -.86, z), (.34, .44, .34), GUN, .025)
    g.box((0, -.86, z - .20), (.22, .22, .14), GUN, .015)
    g.lathe([(0, -1.083), (.066, -1.082), (.10, -1.084)], (0, 0, z), (0, 1, 0), DARK, 14, cap=False)
    barrel(g, [(.145, -.66), (.140, -.40), (.128, -.20), (.120, .60), (.112, .62), (.090, 2.90), (.086, 3.02), (.098, 3.04), (.098, 3.10)], 0, z, PAINT, 18, .061)
    for y0, y1 in ((3.10, 3.17), (3.30, 3.42), (3.56, 3.72)):
        g.lathe([(.061, y0), (.118, y0), (.128, y0 + .02), (.128, y1 - .02), (.118, y1), (.061, y1), (.061, y0)], (0, 0, z), (0, 1, 0), PAINT, 16, cap=False)
    for a in (0, 180):
        d = V((0, 0, 1 if a == 0 else -1))
        g.span((-.045, 3.10, z + d.z * .064), (.045, 3.70, z + d.z * .112), PAINT, .006)
    # the recoil gear's housing on top of the tube, clamped at both ends: the D-30's face
    g.hexa([(-.125, -.42, z + .10), (.125, -.42, z + .10), (.105, 1.42, z + .09), (-.105, 1.42, z + .09), (-.105, -.38, z + .34), (.105, -.38, z + .34), (.085, 1.36, z + .30), (-.085, 1.36, z + .30)], PAINT, .02)
    for x in (-.045, .045):
        g.cyl((x, 1.36, z + .205), (x, 1.62, z + .200), .034, STEEL, 10)
    for y in (.0, .72, 1.40):
        g.span((-.135 + y * .012, y - .03, z - .13), (.135 - y * .012, y + .03, z + .12), PAINT, .012)
    # cradle beneath, elevating arc
    g.hexa([(-.10, -.55, z - .20), (.10, -.55, z - .20), (.08, .75, z - .17), (-.08, .75, z - .17), (-.12, -.55, z - .10), (.12, -.55, z - .10), (.10, .75, z - .09), (-.10, .75, z - .09)], PAINT, .012)
    g.cyl((-.27, TRUNNION.y, z), (.27, TRUNNION.y, z), .06, STEEL, 10)
    g.box((.21, -.86, z + .02), (.07, .16, .05), STEEL, .008)
    g.pipe([(.20, -.92, z + .02), (.30, -.98, z - .02), (.30, -1.06, z - .10)], .014, STEEL, 5)
    # towing eye clamped under the muzzle
    g.box((0, 3.02, z - .13), (.10, .16, .08), PAINT, .012)
    g.lathe([(.05, -.018), (.05, .018)], (0, 3.12, z - .16), (1, 0, 0), STEEL, 10)
    return g


def parts():
    return [(body(), None), (turret(), None), (gun(), "Turret")]

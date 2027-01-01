"""BM-21 Grad: forty 122 mm rocket tubes on the Ural chassis (ural.py). 7.35 m long, 2.40 m wide,
3.09 m high with the tubes down; tubes 3.0 m long in four rows of ten, over the cab when they fire.
"""
import ural
from kit import *

NAME, SIZE = "bm21", 2048
LOOK, GEAR, VIEW, TX, WZ = ural.LOOK, ural.GEAR, ural.VIEW, ural.TX, ural.WZ
DECALS = [("bm21_number.png", .97, 1.30, .62, .13, .85)]
NUMBER = "31-52 CB"
RING = V((0, -2.34, 1.40))
TRUNNION = V((0, -2.62, 1.92))
ROWS, COLS = 4, 10
DX, DZ = .1465, .150
Y0, Y1 = -3.42, -.42                    # breech and muzzle ends of the tubes
Z0 = 2.10                               # lowest row
MUZZLE = V((0, Y1, Z0 + 1.5 * DZ))
SPOTS = {"Muzzle": MUZZLE, "Breech": V((0, Y0, Z0 + 1.5 * DZ))}


def body():
    b = Part("Body")
    ural.chassis(b)
    ural.nose(b)
    ural.cab(b)
    ural.under(b)
    # flat deck with side lockers and rear mudguards
    b.span((-1.18, .10, 1.20), (1.18, -3.62, 1.255), PAINT, .006)
    ural.spare(b, -.04, 1.72, -.55)
    b.span((-.62, .02, 1.25), (-.48, -.10, 1.45), DARK)

    def side(s):
        b.span((.72, -.42, 1.255), (1.17, -1.42, 1.50), PAINT, .012)
        b.span((.71, -.41, 1.48), (1.18, -1.43, 1.505), PAINT)
        for y in (-.65, -1.18):
            b.box((1.178, y, 1.44), (.02, .06, .10), STEEL)
        for y in ural.REAR:
            b.loft([[(.80, y + dy, z), (1.21, y + dy, z), (1.21, y + dy, z + .022), (.80, y + dy, z + .022)] for dy, z in ((.74, 1.02), (.62, 1.24), (.30, 1.29), (-.30, 1.29), (-.62, 1.24), (-.70, 1.10))], PAINT)
        b.span((.82, -3.40, .60), (1.18, -3.415, 1.10), RUBBER)
        b.pipe([(1.12, -2.98, 1.27), (1.12, -2.98, 1.62), (1.12, -3.55, 1.62), (1.12, -3.55, 1.27)], .014, PAINT, 5)
        b.span((.55, -3.62, 1.05), (1.18, -3.66, 1.25), PAINT)
    b.both(side)
    b.pipe([(-.3, -3.64, 1.12), (-.3, -3.74, .78), (.3, -3.74, .78), (.3, -3.64, 1.12)], .016, PAINT, 5)
    b.lathe([(.66, 0), (.66, .06), (.58, .09)], (0, RING.y, 1.25), (0, 0, 1), DARK, 28)
    return b


def turret():
    """The turning base with its two arms, the elevating gear and the layer's place on the left."""
    t = Part("Turret", RING)
    y = RING.y
    t.lathe([(.60, 1.33), (.60, 1.44), (.50, 1.47), (0, 1.47)], (0, y, 0), (0, 0, 1), PAINT, 28, cap=False)
    t.bolts([(math.cos(a) * .55, y + math.sin(a) * .55, 1.45) for a in [k * math.tau / 16 for k in range(16)]], (0, 0, 1), .018, .02, STEEL)
    for s in (-1, 1):
        x = s * .47
        t.prism([(y + .42, 1.44), (y - .52, 1.44), (TRUNNION.y - .13, 1.86), (TRUNNION.y - .10, 2.00), (TRUNNION.y + .10, 2.02), (y + .10, 1.72), (y + .42, 1.56)], 'x', x - .035, x + .035, PAINT, .006)
        t.lathe([(.11, -.055), (.11, .055)], (x, TRUNNION.y, TRUNNION.z), (1, 0, 0), PAINT, 14)
        # balancing springs
        t.cyl((s * .30, y + .40, 1.53), (s * .30, TRUNNION.y + .20, 1.82), .055, PAINT, 10)
    t.span((-.45, y + .34, 1.46), (.45, y + .42, 1.66), PAINT, .012)
    # gear box, hand wheels, sight
    t.box((-.66, y - .06, 1.66), (.26, .36, .34), PAINT, .02)
    for dz, r in ((.08, .13), (-.12, .11)):
        c = V((-.86, y - .06, 1.68 + dz))
        t.lathe([(r - .012, -.012), (r + .012, -.012), (r + .012, .012), (r - .012, .012), (r - .012, -.012)], c, (1, 0, 0), STEEL, 14, cap=False)
        t.pipe([c + V((0, -r, 0)), c + V((0, r, 0))], .010, STEEL, 4)
        t.cyl(c, c + V((.10, 0, 0)), .018, STEEL, 6)
    t.cyl((-.74, y + .18, 1.70), (-.74, y + .18, 2.02), .028, PAINT, 8)
    t.box((-.74, y + .18, 2.08), (.10, .16, .16), GUN, .015)
    return t


def gun():
    """The pack of tubes: open at both ends, each with its rib, on a cradle and in four clamps."""
    g = Part("Gun", TRUNNION)
    r, seg = .068, 14
    dirs = [(math.cos(math.tau * (k + .5) / seg), math.sin(math.tau * (k + .5) / seg)) for k in range(seg)]
    for row in range(ROWS):
        for col in range(COLS):
            x, z = (col - (COLS - 1) / 2) * DX, Z0 + row * DZ
            outer = row in (0, ROWS - 1) or col in (0, COLS - 1)
            v = []
            for rr, y in ((r, Y0), (r, Y1), (.061, Y1), (.060, Y1 - .16)):
                v += [(x + c * rr, y, z + s * rr) for c, s in dirs]
            f = []
            for k in range(seg):
                j = (k + 1) % seg
                if outer:                                         # hidden inside the pack otherwise
                    f.append((k, k + seg, j + seg, j))
                f.append((k + seg, k + 2 * seg, j + 2 * seg, j + seg))
                f.append((k + 2 * seg, k + 3 * seg, j + 3 * seg, j + 2 * seg))
            g.add(v, f, PAINT, True)
            # the rocket's nose a hand's width inside, its nozzles at the back
            g.lathe([(.060, Y1 - .16), (.050, Y1 - .13), (.022, Y1 - .055), (0, Y1 - .045)], (x, 0, z), (0, 1, 0), DARK, 8, cap=False)
            g.lathe([(0, Y0 + .015), (.060, Y0 + .02)], (x, 0, z), (0, 1, 0), DARK, 8, cap=False)
            g.lathe([(.060, Y0), (.068, Y0)], (x, 0, z), (0, 1, 0), PAINT, seg, cap=False)
    w = COLS * DX / 2
    zb, zt = Z0 - DZ / 2, Z0 + (ROWS - .5) * DZ
    for y in (Y0 + .18, -2.35, -1.42, Y1 - .30):
        for z in [zb - .012] + [zb + DZ * k for k in range(1, ROWS)] + [zt + .012]:
            g.span((-w - .02, y - .035, z - .012), (w + .02, y + .035, z + .012), PAINT)
        for s in (-1, 1):
            g.span((s * w, y - .035, zb - .02), (s * (w + .025), y + .035, zt + .024), PAINT)
        g.bolts([(s * (w - .08), y, zt + .024) for s in (-1, 1)], (0, 0, 1), .018, .025, STEEL)
    # the cradle under them
    for s in (-1, 1):
        g.span((s * .36, Y0 + .10, 1.90), (s * .44, -1.30, zb - .02), PAINT, .008)
    for y in (-3.1, -2.62, -1.5):
        g.span((-.44, y - .05, 1.90), (.44, y + .05, 1.99), PAINT)
    g.cyl((-.52, TRUNNION.y, TRUNNION.z), (.52, TRUNNION.y, TRUNNION.z), .05, STEEL, 10)
    # firing cables down the back
    for s in (-1, 1):
        g.pipe([(s * .5, Y0 - .02, zt - .05), (s * .5, Y0 - .05, zb), (s * .3, Y0 + .2, 1.92)], .016, DARK, 5)
    return g


def parts():
    return [(body(), None), (ural.wheel(), None), (turret(), None), (gun(), "Turret")] + ural.openings()

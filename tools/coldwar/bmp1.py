"""BMP-1P infantry fighting vehicle, the older half of the Soviet motor rifle regiments of 1988. It shares the hull with
the BMP-2 (bmp2.py); its own are the small one-man turret set further back, the short fat 73 mm gun with the coaxial gun
beside it, one big hatch that opens forward, the Fagot launcher on a post on the roof and six smoke tubes behind.
6.74 m long, 2.94 m wide, 1.92 m to the turret roof.
"""
import bmp2
import craft
import mg
from craft import tube, cube, span, bridge, rounded
from kit import *

NAME, SIZE = "bmp1", 2048
RING = V((0, -.42, 1.62))
TRUNNION = V((0, .12, 1.815))
MUZZLE = V((0, 2.02, 1.815))
HATCH = bmp2.HATCH
GEAR = bmp2.GEAR
LOOK = dict(bmp2.LOOK, Paint=("paint", (.084, .096, .048), .74, 0))
DECALS = [("bmp1_number.png", -.20, 1.215, .46, .19, .9)]
NUMBER = "317"
SPOTS = {"Muzzle": MUZZLE, "Launcher": ("Turret", V((.12, .45, 2.42)))}
VIEW, VIEW_Z = .92, 1.15
VIEWS = dict(bmp2.VIEWS, turret=((-2.1, 2.4, 3.1), (0, -.3, 1.8), 42), turret_r=((2.3, 2.0, 3.0), (0, -.4, 1.85), 42), turret_b=((1.6, -3.1, 3.0), (0, -.5, 1.85), 40))
BASE, TOP, R0, R1 = 1.655, 2.035, .82, .635


def wall(a, z, h=0.0):
    """A point on the cone at angle a from ahead and height z, h out of it, and the way out there."""
    k = R0 + (R1 - R0) * (z - 1.70) / (TOP - 1.70)
    d = V((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
    n = V((d.x, d.y, (R0 - R1) / (TOP - 1.70))).normalized()
    return V((0, RING.y, z)) + d * k + n * h, n


def turret():
    t = Part("Turret", RING)
    N = 64

    def ring(z, r):
        return [(-r * math.sin(math.tau * i / N), RING.y + r * math.cos(math.tau * i / N), z) for i in range(N)]
    shell = bridge([ring(BASE, .80), ring(1.690, .835), ring(1.700, R0), ring(TOP, R1)])                      # flat walls, flat roof, a hard edge between them
    shell.cut(span((-.132, 1, 1.727), (.132, RING.y + .30, 1.905)).bevel(.05, 2), mat=DARK)
    shell.to(t, PAINT)
    # the one hatch: a big round lid over the left half, hinged at its front edge, its collar and grip
    c = V((-.14, -.56, TOP))
    t.lathe([(.330, -.05), (.330, .020), (.300, .034), (.296, .052), (.25, .072), (0, .084)], c, (0, 0, 1), PAINT, 30, cap=False)
    handle(t, c + V((-.09, -.14, .070)), c + V((.09, -.14, .070)), (0, 0, .040), .011)
    for x in (-.12, .12):
        t.cyl(c + V((x - .045, .315, .040)), c + V((x + .045, .315, .040)), .024, PAINT, 8)
        t.box(c + V((x, .235, .060)), (.055, .15, .022), PAINT, .005)
    # 1PN22 sight to the left of the gun under its hood, four glass blocks round the hatch
    s = cube((-.33, -.10, 1.985), (.25, .24, .24)).taper(lambda q: q.z > 2.0, (.90, .86, 1), (-.33, -.14, 1.9))
    s.cut(cube((-.33, .02, 2.035), (.16, .10, .09)), mat=DARK).bevel(.012, 1).to(t, PAINT)
    t.box((-.33, -.018, 2.035), (.155, .008, .085), GLASS, 0)
    for a, r in ((-68, .375), (-118, .375), (150, .375), (42, .385)):
        q = c + rot('Z', -a) @ V((0, r, -.055))
        periscope(t, q, .15, .08, .105, a)
    # infra-red searchlight on its arm on the right of the gun
    l = V((.40, .16, 1.985))
    t.lathe([(0, -.15), (.05, -.15), (.105, -.08), (.118, 0), (.118, .030), (.108, .034), (.104, .024)], l, (0, 1, 0), PAINT, 20, cap=False)
    t.lathe([(.108, .024), (.06, .030), (0, .032)], l, (0, 1, 0), LAMP, 20, cap=False)
    t.pipe([l + V((0, -.06, -.09)), l + V((0, -.10, -.14)), wall(34, 1.84, -.02)[0]], .022, PAINT, 7)
    t.pipe([l + V((0, -.14, .0)), l + V((.0, -.26, -.03)), wall(42, 1.94, -.01)[0]], .009, DARK, 5)
    # Fagot launcher: post, cradle, sight box, tube with its bell-shaped back end
    p = V((.27, -.50, TOP))
    t.lathe([(.085, -.03), (.085, .022), (.05, .034), (.042, .05), (.042, .20), (.06, .21), (.06, .25), (0, .25)], p, (0, 0, 1), PAINT, 16, cap=False)
    t.box(p + V((0, .03, .275)), (.11, .40, .06), PAINT, .012)
    for y in (-.13, .19):
        t.box(p + V((0, y, .315)), (.10, .05, .05), DARK, .008)
    o = p + V((0, 0, .385))
    t.lathe([(0, -.50), (.072, -.50), (.078, -.48), (.078, -.40), (.060, -.33), (.055, -.30), (.055, .48), (.064, .49), (.064, .55), (.052, .555), (0, .56)], o, (0, 1, 0), CANVAS, 18, cap=False)
    for y in (-.13, .19):
        t.lathe([(.056, -.016), (.063, -.012), (.063, .012), (.056, .016)], o + V((0, y, 0)), (0, 1, 0), STEEL, 18, cap=False)
    cube(p + V((-.135, .07, .315)), (.15, .26, .17)).bevel(.014, 1).to(t, PAINT)
    t.box(p + V((-.135, .203, .335)), (.095, .008, .075), GLASS, 0)
    t.lathe([(.026, 0), (.026, .035), (0, .036)], p + V((-.135, -.06, .34)), (0, -1, 0), DARK, 10, cap=False)
    t.cyl(p + V((.05, -.05, .27)), p + V((.12, -.10, .24)), .009, DARK, 5)
    # six smoke tubes in a fan across the back, on one plate
    for k in range(6):
        a = 180 + (k - 2.5) * 19
        q, n = wall(a, 1.875)
        d = V((n.x * .75, n.y * .75, .72)).normalized()
        e = q + n * .070
        t.lathe([(0, -.11), (.040, -.11), (.046, -.09), (.046, .12), (.038, .125), (.036, .05), (0, .05)], e, d, PAINT, 12, cap=False)
        t.cyl(q - n * .02, e - d * .03, .026, PAINT, 6)
    # lifting hooks, ventilator
    for a in (-38, 62, -128, 118):
        q, n = wall(a, 1.80)
        u = V((-math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        t.pipe([q - u * .05 - n * .01, q - u * .045 + n * .055, q + u * .045 + n * .055, q + u * .05 - n * .01], .012, PAINT, 6)
    t.lathe([(.07, -.03), (.07, .035), (.05, .05), (0, .052)], (.17, -.20, TOP), (0, 0, 1), PAINT, 16, cap=False)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # 2A28: a rounded mantlet, the thick housing, then the smooth tube with its thin reinforcing band
    def oval(y, w, h, dz=0.0, p=3.0, dx=0.0):
        out = []
        for i in range(12):
            a = math.tau * (i + .5) / 12
            k = (abs(math.cos(a)) ** p + abs(math.sin(a)) ** p) ** (-1 / p)
            out.append(V((dx + w * math.cos(a) * k, y, z + dz + h * math.sin(a) * k)))
        return out
    # the cast housing swells out of the slot, pulls in to the collar; a boss on its right for the coaxial gun
    cast = bridge([oval(-.10, .125, .085), oval(.20, .135, .095), oval(.325, .200, .142, -.002), oval(.395, .200, .140, -.002), oval(.470, .150, .112, 0, 2.5), oval(.525, .102, .094, 0, 2)])
    cast.subsurf(1).to(g, PAINT)
    g.lathe([(.040, .30), (.040, .500), (.032, .510), (.018, .510)], (.125, 0, z + .018), (0, 1, 0), PAINT, 14, cap=False)
    g.lathe([(.080, .518), (.097, .520), (.097, .546), (.080, .550)], (0, 0, z), (0, 1, 0), PAINT, 22, cap=False)
    barrel(g, [(.082, .50), (.080, .62), (.066, .64), (.066, .78), (.058, .80), (.054, 1.92), (.062, 1.93), (.062, 1.985), (.055, 1.99), (.055, 2.02)], 0, z, PAINT, 18, .0365)
    for y in (.60, .74):
        g.lathe([(.066, y - .014), (.073, y - .010), (.073, y + .010), (.066, y + .014)], (0, 0, z), (0, 1, 0), STEEL, 18, cap=False)
    with mg.at(g, (.125, -.235, z + .018)):                                              # the PKT's muzzle in it
        g.lathe([(.0150, .70), (.0195, .775), (.0195, .800), (.0070, .800), (.0070, .72), (0, .72)], (0, 0, 0), (0, 1, 0), GUN, 12, cap=False)
    return g


def body():
    old = bmp2.RING
    bmp2.RING = RING
    try:
        b = bmp2.body(.86)
        # the older flotation skirt is pressed into pads: a short upright rib every third of a metre
        for s in (-1, 1):
            for k in range(15):
                y = 2.18 - k * .345
                x = s * (bmp2.HALF + .004)
                tube((x, y, .895), (x, y - .055, .990), .013, 8).bevel(.005, 1).to(b, PAINT)
        return b
    finally:
        bmp2.RING = old


def parts():
    hull = bmp2.parts()
    return [(body(), None)] + hull[1:5] + [(turret(), None), (gun(), "Turret")] + hull[7:]

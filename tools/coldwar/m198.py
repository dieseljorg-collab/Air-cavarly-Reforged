"""155 mm howitzer M198 in its firing position: front resting on a round platform, wheels lifted,
split trails spread 45 degrees with their spades dug in. From the US Army's published figures:
11 m long like this, 6.1 m barrel with a double-baffle brake, 2.79 m over the wheels.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m198", 1024
RING = V((0, .30, .82))
TRUNNION = V((0, -.42, 1.50))
MUZZLE = V((0, 6.02, 1.50))
SPOTS = {"Muzzle": MUZZLE}
TEXTS = {}
DECALS = []
GEAR = {}
VIEW, VIEW_Z = 1.02, 1.2
VIEWS = dict(near=((-3.6, -3.6, 2.9), (0, -.3, 1.1), 44), near_r=((3.4, 3.4, 2.4), (0, .1, 1.1), 48))


def body():
    b = Part("Body")
    # firing platform on the ground, its ball post
    b.lathe([(.60, 0), (.64, .025), (.62, .055), (.40, .075), (.20, .13), (.13, .16), (.13, .46), (0, .46)], (0, RING.y, 0), (0, 0, 1), PAINT, 28, cap=False)
    for k in range(8):
        a = math.tau * (k + .5) / 8
        b.box(V((math.cos(a) * .40, RING.y + math.sin(a) * .40, .08)), (.36, .028, .055), PAINT, 0, rot('Z', math.degrees(a)))
    # bottom carriage: a wide welded box, ears for the trails
    b.loft([[(-w, y, z0), (w, y, z0), (w, y, z1), (-w, y, z1)] for y, w, z0, z1 in ((.78, .34, .50, .775), (.60, .48, .42, .78), (-.22, .58, .42, .78), (-.36, .54, .46, .74))][::1], PAINT)
    b.lathe([(.44, .77), (.44, .82), (.38, .83), (0, .83)], (0, RING.y, 0), (0, 0, 1), PAINT, 28, cap=False)

    def half(s):
        # wheel arm: out and back from the carriage's side, wheel well clear of the ground
        b.cyl((.42, .10, .62), (.98, .10, .62), .085, PAINT, 12)
        b.hexa([(.90, .02, .54), (.99, .02, .54), (.99, .20, .54), (.90, .20, .54), (.90, .14, .80), (.99, .14, .80), (.99, .34, .76), (.90, .34, .76)], PAINT)
        b.cyl((.95, .22, .70), (1.10, .22, .70), .085, PAINT, 12)
        b.cyl((.62, -.10, .80), (.92, .20, .76), .034, STEEL, 8)               # suspension's lift jack
        # trail hinge
        b.lathe([(.12, 0), (.12, .44), (.09, .46), (0, .46)], (.56, -.34, .38), (0, 0, 1), PAINT, 16)
    b.both(half)
    for s in (-1, 1):
        us.wheel(b, s, 1.245, .22, .70, .53, .29, .50, 18, -.06, 8)
        m = Matrix.Translation(V((s * .56, -.34, 0))) @ Matrix.Rotation(math.radians(s * 22.5), 4, 'Z')
        trail(b, m, s)
    b.mx = Matrix.Identity(4)
    return b


def trail(b, m, s):
    """One trail along its own -Y from the hinge: a tapering box girder with spade and hand spike."""
    b.mx = m
    b.loft([[(-w, y, z0), (w, y, z0), (w, y, z1), (-w, y, z1)] for y, w, z0, z1 in ((-.05, .085, .44, .78), (-.55, .10, .42, .80), (-2.4, .09, .26, .56), (-4.02, .075, .10, .30), (-4.20, .07, .09, .26))][::-1], PAINT)
    for y, w, k, z in ((-1.0, .108, .37, .755), (-2.0, .102, .285, .63), (-3.0, .094, .19, .48)):      # stiffening bands
        b.span((-w, y - .02, k), (w, y + .02, z), PAINT)
    # spade: a broad plate dug in, its braces, the float plate over the soil
    b.box((0, -4.26, .06), (.78, .035, .44), PAINT, .010, rot('X', -14))
    for x in (-.26, .26):
        b.hexa([(x - .012, -4.24, .02), (x + .012, -4.24, .02), (x + .012, -3.92, .05), (x - .012, -3.92, .05), (x - .012, -4.28, .24), (x + .012, -4.28, .24), (x + .012, -3.96, .09), (x - .012, -3.96, .09)], PAINT)
    b.box((0, -4.02, .045), (.62, .30, .03), PAINT, 0)
    b.cyl((0, -4.05, .24), (0, -4.62, .42), .020, STEEL, 6)                   # hand spike in its socket
    b.box((0, -4.05, .25), (.09, .16, .10), PAINT, .012)
    if s > 0:                                                                   # the drawbar's eye on one trail
        b.lathe([(.095, -.025), (.095, .025), (.055, .025), (.055, -.025), (.095, -.025)], (0, -4.40, .20), (0, 0, 1), STEEL, 14, cap=False)
    out = s
    handle(b, (out * .098, -1.35, .52), (out * .096, -1.60, .50), (out * .05, 0, 0), .012)
    handle(b, (out * .086, -2.90, .34), (out * .084, -3.15, .32), (out * .05, 0, 0), .012)
    # rammer staff on the left trail, aiming stakes on the right one
    c, r = (WOOD, .022) if s < 0 else (PAINT, .030)
    b.cyl((0, -.75, .815), (0, -2.95, .49), r, c, 8)
    if s < 0:
        b.lathe([(0, 0), (.055, .01), (.055, .14), (.02, .16)], (0, -.75, .815), (0, 2.2, .325), DARK, 12, cap=False)
    for y in (-1.0, -2.0, -2.8):
        b.box((0, y, .775 - (-y - 1.0) * .148), (.10, .035, .07), STEEL)


def turret():
    """Top carriage: a fork with the trunnions at its tips, equilibrators, laying gear."""
    t = Part("Turret", RING)
    t.lathe([(.36, .835), (.42, .84), (.42, .90), (.36, .93), (0, .93)], (0, RING.y, 0), (0, 0, 1), PAINT, 28, cap=False)

    def cheek(s):
        t.prism([(.62, .88), (.10, .88), (-.42, 1.00), (-.62, 1.40), (-.56, 1.60), (-.28, 1.60), (-.18, 1.40), (.20, 1.16), (.60, 1.08)], 'x', .285, .37, PAINT, .012)
        t.lathe([(.125, -.055), (.125, .05), (.09, .065), (0, .065)], (.345, TRUNNION.y, TRUNNION.z), (1, 0, 0), PAINT, 18)
        t.bolts([(.41, TRUNNION.y + math.cos(k * math.tau / 6) * .095, TRUNNION.z + math.sin(k * math.tau / 6) * .095) for k in range(6)], (1, 0, 0), .015, .012, STEEL)
        # equilibrator cylinder standing forward of the cheek, its rod to the cradle
        t.cyl((.33, .52, .98), (.30, .40, 1.62), .078, PAINT, 14)
        t.lathe([(.074, -.03), (.090, -.02), (.090, .02), (.074, .03)], (.315, .46, 1.30), V((-.03, -.12, .64)), STEEL, 14, cap=False)
        t.cyl((.30, .40, 1.62), (.285, .355, 1.80), .036, STEEL, 8)
        t.box((.27, .35, 1.80), (.10, .10, .09), PAINT, .012)
        # elevating screw between carriage and cradle
        t.cyl((.18, .10, .90), (.15, -.05, 1.20), .045, PAINT, 10)
    t.both(cheek)
    t.span((-.30, .06, .90), (.30, .58, 1.04), PAINT, .02)
    # gunner's side (left): traverse wheel, panoramic telescope, elbow; right: elevation
    t.box((-.45, -.40, 1.12), (.16, .24, .22), PAINT, .018)
    us.hand_wheel(t, (-.66, -.44, 1.14), .14)
    us.panoramic(t, (-.47, -.42, 1.56))
    t.box((-.43, -.42, 1.52), (.12, .16, .08), PAINT, .012)
    t.cyl((-.47, -.20, 1.62), (-.47, -.44, 1.62), .026, GUN, 8)
    t.box((.45, -.40, 1.10), (.16, .24, .20), PAINT, .018)
    us.hand_wheel(t, (.66, -.44, 1.12), .15, (-1, 0, 0))
    t.box((.47, -.42, 1.60), (.10, .18, .12), GUN, .012)
    t.cyl((.47, -.48, 1.63), (.47, -.64, 1.65), .022, GUN, 8)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # breech ring with the interrupted-screw block and its carrier, operating lever, loading tray
    g.lathe([(.0, -1.42), (.19, -1.42), (.215, -1.39), (.215, -1.00), (.19, -.97), (.150, -.95)], (0, 0, z), (0, 1, 0), GUN, 20, cap=False)
    g.box((0, -1.20, z), (.34, .36, .46), GUN, .03)
    g.lathe([(.15, 0), (.145, .05), (.06, .07), (0, .07)], (0, -1.42, z), (0, -1, 0), STEEL, 18, cap=False)
    g.box((.17, -1.44, z), (.10, .06, .20), GUN, .012)
    g.pipe([(.20, -1.44, z + .06), (.32, -1.48, z + .10), (.36, -1.48, z + .26)], .018, STEEL, 6)
    g.box((-.12, -1.485, z - .02), (.05, .04, .10), STEEL, .008)
    # tube: thick at the chamber, long taper, collars; the double-baffle brake with its open sides
    barrel(g, [(.170, -.96), (.165, -.40), (.150, -.10), (.140, 1.10), (.128, 1.14), (.104, 4.80), (.102, 5.36), (.122, 5.38), (.122, 5.46)], 0, z, PAINT, 20, .0775)
    for y0, y1, r in ((5.46, 5.54, .150), (5.70, 5.78, .185), (5.94, 6.02, .175)):
        g.lathe([(.0775, y0), (r - .02, y0), (r, y0 + .02), (r, y1 - .02), (r - .02, y1), (.0775, y1), (.0775, y0)], (0, 0, z), (0, 1, 0), PAINT, 18, cap=False)
    for s in (-1, 1):
        g.hexa([(-.085, 5.50, z + s * .10 - .02), (.085, 5.50, z + s * .10 - .02), (.085, 5.98, z + s * .115 - .02), (-.085, 5.98, z + s * .115 - .02),
                (-.085, 5.50, z + s * .10 + .02), (.085, 5.50, z + s * .10 + .02), (.085, 5.98, z + s * .115 + .02), (-.085, 5.98, z + s * .115 + .02)], PAINT)
    # cradle: ladder of rails and collars round the tube, recoil cylinders above and below
    for y, w in ((-.72, .06), (-.10, .05), (.72, .05), (1.52, .05), (2.20, .06)):
        g.lathe([(.14, -w), (.205, -w), (.215, -w + .015), (.215, w - .015), (.205, w), (.14, w)], (0, y, z), (0, 1, 0), PAINT, 20, cap=False)
        g.span((-.15, y - w * .9, z - .30), (.15, y + w * .9, z + .29), PAINT, .012)
    for x in (-.085, .085):
        g.lathe([(0, -.84), (.060, -.84), (.066, -.82), (.066, 2.30), (.050, 2.34), (0, 2.34)], (x, 0, z - .24), (0, 1, 0), PAINT, 14, cap=False)
    g.lathe([(0, -.84), (.072, -.84), (.080, -.82), (.080, 2.30), (.060, 2.34), (0, 2.34)], (0, 0, z + .235), (0, 1, 0), PAINT, 14, cap=False)
    g.cyl((0, 2.32, z + .235), (0, 2.42, z + .235), .036, STEEL, 8)
    for x in (-.19, .19):
        g.span((x - .022, -.76, z - .06), (x + .022, 2.24, z + .02), PAINT)
    g.cyl((-.32, TRUNNION.y, z), (.32, TRUNNION.y, z), .075, STEEL, 12)
    for s in (-1, 1):                                                          # where the equilibrators push
        g.box((s * .23, .35, z + .24), (.10, .16, .10), PAINT, .012)
    # travelling lock's lug and lifting eye near the muzzle
    g.box((0, 4.70, z - .13), (.10, .18, .10), PAINT, .012)
    g.lathe([(.112, -.05), (.125, -.045), (.125, .045), (.112, .05)], (0, 4.70, z), (0, 1, 0), PAINT, 18, cap=False)
    us.eye(g, (0, 1.95, z + .30), 90)
    return g


def parts():
    return [(body(), None), (turret(), None), (gun(), "Turret")]

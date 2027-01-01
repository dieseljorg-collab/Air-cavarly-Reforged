"""BMP-2 infantry fighting vehicle, from the US Army three-view (1981, public domain) and museum
photographs. 6.735 m long, 3.15 m wide, 2.45 m over the sight, 1.93 m to the hull roof at the back;
six 600 mm wheels, 85 shoes 300 mm wide, 3.6 m of track on the ground; 30 mm 2A42 and a Konkurs launcher.
"""
from kit import *

NAME, SIZE = "bmp2", 2048
RING = V((0, -.22, 1.62))
TRUNNION = V((0, .38, 1.86))
MUZZLE = V((0, 3.05, 1.86))
WHEEL_R, WHEEL_Z = .30, .355
WHEEL_Y = [1.77, 1.03, .29, -.45, -1.18, -1.83]
SPROCKET, IDLER = (2.62, .79, .26), (-2.56, .70, .235)
ROLLERS = [1.55, .05, -1.45]
TRACK_X, TRACK_W = 1.375, .30
IN, HALF = 1.10, 1.575
GREEN = (.078, .092, .044)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.035, .036, .033), .5, .5), Lamp=("clean", (.10, .11, .10), .35, .2), Canvas=("dusty", (.085, .085, .050), .95, 0))
DECALS = [("bmp2_number.png", -.62, 1.80, .46, .19, .9)]
NUMBER = "524"
SPOTS = {"Muzzle": MUZZLE, "Launcher": ("Turret", V((0, .30, 2.365)))}
GEAR = dict(wheels=dict(Road=[(y, WHEEL_Z) for y in WHEEL_Y], Idler=[IDLER[:2]], Sprocket=[SPROCKET[:2]]),
            track=dict(x=TRACK_X, links=85, pitch=.139, circles=[(WHEEL_Y[-1], WHEEL_Z, WHEEL_R), (WHEEL_Y[0], WHEEL_Z, WHEEL_R), SPROCKET] + [(y, .885, .07) for y in ROLLERS] + [IDLER], half=.020))
VIEW = .92
HATCH = V((-.62, .98, 1.625))
VIEWS = dict(eye=((-0.62, 0.92, 1.88), (-0.62, 1.98, 1.62), 80), eyed=((-0.62, 0.92, 1.88), (-0.62, 1.33, 1.27), 80), over=((-2.22, 2.58, 2.92), (-0.52, 0.88, 1.62), 50), gear=((-3.2, -.2, .9), (-1.2, .4, .5), 40), gap=((-.9, 5.6, .5), (-1.3, 2.0, .5), 24))
# outline of the hull's middle: sharp nose, long glacis, flat roof, sloping tail
NOSE = V((0, 3.36, 1.10))
TOP = V((0, 1.28, 1.60))
GD = (NOSE - TOP).normalized()
GN = V((0, -GD.z, GD.y))
GDEG = -math.degrees(math.atan2(-GD.z, GD.y))


def glacis(x, t, h=0.0):
    return TOP + V((x, 0, 0)) + GD * t + GN * h


def body(ring=.98):
    b = Part("Body")
    b.prism([(3.36, 1.10), (1.28, 1.60), (-2.95, 1.60), (-3.32, .86), (-3.20, .55), (-2.90, .40), (2.45, .40)], 'x', -IN, IN, PAINT, .010)
    b.both(lambda s: side(b, s))
    b.both(lambda s: suspension(b, s))
    front(b)
    roof(b)
    tail(b)
    b.lathe([(ring, 0), (ring, .05), (ring - .08, .06)], (0, RING.y, 1.60), (0, 0, 1), PAINT, 36)
    return b


def side(b, s):
    # the wall leans in above the track; the glacis' edge runs down to the nose
    def ring(y, z0, z1, x1, x0=HALF - .02):
        return [(IN - .02, y, z0), (x0, y, z0), (x0, y, z0 + .06), (x1, y, z1), (IN - .02, y, z1)]
    b.loft([ring(3.28, 1.02, 1.12, 1.42, 1.46), ring(3.10, 1.00, 1.163, 1.42), ring(1.28, 1.00, 1.598, 1.30), ring(-2.94, 1.00, 1.598, 1.30), ring(-3.20, .99, 1.12, 1.44, 1.55)], PAINT)
    # flotation skirt over the return run: long flat panels with two creases, and the big front
    # panel that comes down over the sprocket
    x = HALF
    b.hexa([(x - .05, -2.96, .80), (x, -2.96, .80), (x, 2.36, .80), (x - .05, 2.36, .80), (x - .05, -3.12, 1.10), (x, -3.12, 1.10), (x, 2.72, 1.10), (x - .05, 2.72, 1.10)], PAINT)
    b.prism([(2.30, .80), (2.30, 1.10), (2.98, 1.10), (3.14, 1.04), (3.24, .92), (3.22, .73)], 'x', x - .03, x + .004, PAINT, .004)
    for y in (2.30, .55, -1.20, -2.75):
        b.box((x + .006, y, .85), (.02, .05, .05), STEEL)
    for k in range(2):
        z = .885 + k * .115
        e = (z - .80) / .30
        b.hexa([(x - .002, -2.90 - .16 * e, z - .012), (x + .013, -2.90 - .16 * e, z - .006), (x + .013, 2.30 + .34 * e, z - .006), (x - .002, 2.30 + .34 * e, z - .012),
                (x - .002, -2.90 - .16 * e, z + .012), (x + .013, -2.90 - .16 * e, z + .006), (x + .013, 2.30 + .34 * e, z + .006), (x - .002, 2.30 + .34 * e, z + .012)], PAINT)
    b.span((x - .10, -3.12, 1.09), (x + .008, 2.72, 1.115), PAINT)
    # fender ahead of the skirt with the wave-guide and the front mudguard
    b.loft([[(IN, y, z), (HALF, y, z), (HALF, y, z + .02), (IN, y, z + .02)] for y, z in ((2.70, 1.09), (3.05, 1.06), (3.24, .98), (3.33, .86))], PAINT, True)
    # firing ports and periscopes of the troop compartment
    lean = V((1, 0, -.42)).normalized()
    n = V((.90, 0, .44)).normalized()
    for y in (-.98, -1.62, -2.26):
        c = V((1.435, y, 1.37))
        b.lathe([(.075, 0), (.070, .03), (.045, .045), (0, .045)], c, n, PAINT, 14)
        b.box(c + V((-.12, 0, .245)), (.10, .20, .06), PAINT, .012)
        b.box(c + V((-.066, 0, .250)), (.008, .15, .036), GLASS)
    # tow cable and tools
    if s < 0:
        b.pipe([(1.475, 1.55, 1.33), (1.445, 1.0, 1.42), (1.435, .4, 1.44), (1.445, -.2, 1.42), (1.45, -.55, 1.40)], .015, STEEL, 6)
    else:
        b.pipe([(1.46, 1.35, 1.40), (1.46, .20, 1.40)], .015, WOOD, 6)
        b.box((1.465, 1.50, 1.395), (.012, .26, .18), STEEL, 0, rot('Y', -25))
        b.lathe([(.09, 0), (.09, .02), (.06, .03), (0, .03)], (1.42, .0, 1.44), n, PAINT, 12)
    for y in (.75, -.55, -2.62):
        b.lathe([(.04, 0), (.04, .02), (0, .025)], (1.43, y, 1.385), n, PAINT, 8)
    # road lamp and marker
    b.box((1.36, 2.62, 1.30), (.05, .10, .10), PAINT, .012)
    b.lathe([(.035, 0), (.035, .02), (0, .03)], (1.36, 2.67, 1.31), (0, 1, 0), GLASS, 8)


def suspension(b, s):
    for k, y in enumerate(WHEEL_Y):
        arm(b, y, WHEEL_Z, y + .28, .52, IN - .04, IN + .08, .07)
        if k in (0, 1, 5):
            b.cyl((1.16, y + .06, .46), (1.16, y + .20, .82), .035, STEEL, 8)
    for y in ROLLERS:
        b.cyl((IN - .02, y, .885), (1.25, y, .885), .028, PAINT, 6)
        b.lathe([(.03, 0), (.067, 0), (.067, .07), (.03, .075), (0, .075)], (1.25, y, .885), (1, 0, 0), RUBBER, 10)
    b.cyl((IN - .02, SPROCKET[0], SPROCKET[1]), (1.24, SPROCKET[0], SPROCKET[1]), .17, PAINT, 14)
    b.box((1.13, IDLER[0] + .14, IDLER[1] - .03), (.08, .36, .12), PAINT, .015)


def front(b):
    # the ribbed engine hatch that fills the right of the glacis, trim vane folded on the nose
    a = [(-.18, .10), (.98, .10), (.98, 1.18), (-.18, 1.18)]
    b.loft([[glacis(x, t, -.01) for x, t in a], [glacis(x, t, .022) for x, t in a]], PAINT)
    for k in range(9):
        t = .20 + k * .112
        b.box(glacis(.40, t, .030), (1.06, .030, .022), PAINT, 0, rot('X', GDEG))
    v = [(-1.02, 1.30), (1.02, 1.30), (1.02, 2.02), (-1.02, 2.02)]
    b.loft([[glacis(x, t, -.005) for x, t in v], [glacis(x * .99, 1.66 + (t - 1.66) * .97, .030) for x, t in v]], PAINT)
    for x in (-.78, 0, .78):
        b.box(glacis(x, 1.66, .038), (.05, .64, .025), PAINT, 0, rot('X', GDEG))
        b.box(glacis(x, 1.28, .03), (.12, .06, .05), STEEL, .008, rot('X', GDEG))
    for s in (-1, 1):
        head_lamp(b, glacis(s * 1.00, 1.16, .13), .075, .11, True, DARK if s > 0 else PAINT)
        b.cyl(glacis(s * 1.00, 1.10), glacis(s * 1.00, 1.10, .10), .018, PAINT, 6)
        # towing hooks
        c = V((s * .82, 3.18, .90))
        b.pipe([c + V((-.06, 0, 0)), c + V((-.06, .13, -.01)), c + V((.06, .13, -.01)), c + V((.06, 0, 0))], .022, PAINT, 6)
    # driver's hatch on the left, three periscopes round its front; the man behind him has his own
    c = V((-.62, .98, 1.60))
    b.lathe([(.33, 0), (.33, .020), (.28, .024)], c, (0, 0, 1), PAINT, 28, cap=False)
    cut(b, HATCH, (0, 0, 1), .28, .06)
    for cc, r in ((V((-.62, .26, 1.60)), .25),):
        b.lathe([(r + .04, 0), (r + .04, .025), (r, .035), (r, .055), (r * .8, .07), (0, .075)], cc, (0, 0, 1), PAINT, 22)
        handle(b, cc + V((-.08, -.05, .07)), cc + V((.08, -.05, .07)), (0, 0, .035))
    for x, y, d in ((-.22, .30, -30), (0, .37, 0), (.22, .30, 30)):
        periscope(b, c + V((x, y, -.03)), .17, .10, .10, d)
    head_lamp(b, V((-.98, .42, 1.76)), .075, .10, False)            # commander's infra-red lamp
    b.cyl((-.98, .38, 1.60), (-.98, .38, 1.70), .02, PAINT, 6)


def roof(b):
    z = 1.60
    # engine's air intake and the exhaust grille on the right, beside the turret
    b.span((.40, 1.18, z - .01), (1.10, .72, z + .03), PAINT, .008)
    for k in range(6):
        b.box((.75, 1.12 - k * .068, z + .035), (.58, .032, .022), DARK if k % 2 else PAINT)
    b.span((.92, .60, z - .01), (1.24, -.10, z + .045), PAINT, .010)
    b.span((.96, .55, z + .04), (1.20, -.05, z + .048), DARK)
    for k in range(7):
        b.box((1.08, .50 - k * .083, z + .055), (.26, .022, .02), PAINT, 0, rot('X', 30))
    b.lathe([(.075, 0), (.075, .10), (.10, .11), (.10, .14), (0, .15)], (.98, .88, z), (0, 0, 1), PAINT, 12)     # snorkel head
    # four long troop hatches in two pairs, hinged at the outside
    for s in (-1, 1):
        for y0, y1 in ((-1.42, -2.06), (-2.10, -2.74)):
            b.span((s * .10, y0, z - .005), (s * .92, y1, z + .030), PAINT, .010)
            b.span((s * .20, y0 - .10, z + .028), (s * .82, y1 + .10, z + .042), PAINT, .006)
            b.box((s * .94, (y0 + y1) / 2, z + .025), (.06, .34, .05), PAINT, .012)
            handle(b, (s * .22, y0 - .26, z + .04), (s * .22, y1 + .26, z + .04), (0, 0, .03))
    b.box((0, -2.10, z + .02), (.10, 1.40, .04), PAINT, .01)
    b.lathe([(.10, 0), (.10, .06), (.07, .08), (0, .08)], (-1.08, -1.24, z), (0, 0, 1), PAINT, 12)
    b.lathe([(.045, 0), (.045, .06), (.025, .09), (.018, .18), (.008, .22)], (-1.12, -2.75, z - .02), (0, 0, 1), DARK, 8)
    b.cyl((-1.12, -2.75, z + .19), (-1.12, -2.80, z + 1.75), .006, DARK, 4)


def tail(b):
    # two bulged doors that are fuel tanks, with firing port, periscope and handles
    n = V((0, -.894, .447))
    u = V((0, .447, .894))
    c0 = V((0, -3.135, 1.23))
    for s in (-1, 1):
        o = [(.03, -.33), (.92, -.33), (.92, .22), (.84, .31), (.03, .31)]
        lo = [c0 + V((s * x, 0, 0)) + u * t for x, t in o]
        mid = [c0 + V((s * (.475 + (x - .475) * .97), 0, 0)) + u * (t * .97) + n * .12 for x, t in o]
        hi = [c0 + V((s * (.475 + (x - .475) * .80), 0, 0)) + u * (t * .78) + n * .185 for x, t in o]
        b.loft([lo, mid, hi], PAINT)
        c = c0 + V((s * .47, 0, 0))
        b.box(c + u * .37 + n * .03, (.24, .08, .06), PAINT, .012)
        b.lathe([(.06, 0), (.055, .025), (0, .03)], c + V((s * .20, 0, 0)) + u * .05 + n * .18, n, PAINT, 12)
        a = c + V((-s * .26, 0, 0)) + n * .165
        handle(b, a - u * .08, a + u * .08, n * .05)
        for t in (-.22, .16):
            b.cyl(c + V((s * .46, 0, 0)) + u * (t - .05) + n * .07, c + V((s * .46, 0, 0)) + u * (t + .05) + n * .07, .022, STEEL, 8)
        b.lathe([(.05, 0), (.05, .03), (.04, .04), (0, .04)], (s * 1.38, -3.16, 1.22), (0, -1, 0), GLASS, 10)
        c = V((s * .80, -3.26, .80))
        b.pipe([c + V((-.06, 0, 0)), c + V((-.06, -.11, 0)), c + V((.06, -.11, 0)), c + V((.06, 0, 0))], .020, PAINT, 6)
        # mud flap and the water deflector behind the track
        b.span((s * IN, -3.22, 1.00), (s * HALF, -2.95, 1.02), PAINT)
        b.hexa([(s * 1.34 - .22, -3.24, .72), (s * 1.34 + .22, -3.24, .72), (s * 1.34 + .22, -3.225, .72), (s * 1.34 - .22, -3.225, .72),
                (s * 1.34 - .22, -3.23, 1.008), (s * 1.34 + .22, -3.23, 1.008), (s * 1.34 + .22, -3.21, 1.008), (s * 1.34 - .22, -3.21, 1.008)], RUBBER)
    b.box((0, -3.30, .72), (.22, .16, .14), PAINT, .015)
    b.lathe([(.05, -.03), (.05, .03)], (0, -3.40, .72), (1, 0, 0), STEEL, 10)


def turret():
    """A low two-man cone, wider than long, with the gun in a slot between the two hatches."""
    t = Part("Turret", RING)
    y0 = RING.y
    N = 32

    def ring(z, k, fx=0.0):
        out = []
        for i in range(N):
            a = math.tau * i / N
            x, y = math.sin(a) * 1.02 * k, math.cos(a) * .98 * k
            y = max(y, -.86 * k)                     # flat back
            out.append((x, y0 + y + fx, z))
        return out
    t.loft([ring(1.655, .95), ring(1.69, .985), ring(1.74, .975), ring(1.98, .80), ring(2.02, .755), ring(2.035, .60)], PAINT, True)
    # gun slot: a raised box round the mantlet
    t.hexa([(-.17, .62, 1.70), (.17, .62, 1.70), (.17, -.35, 1.70), (-.17, -.35, 1.70)][::-1] + [(-.17, .42, 2.05), (.17, .42, 2.05), (.17, -.35, 2.06), (-.17, -.35, 2.06)][::-1], PAINT, .012)
    # commander (right) and gunner (left): hatch rings, lids, sights
    for s, r in ((1, .29), (-1, .27)):
        c = V((s * .46, -.40, 2.02))
        t.lathe([(r + .05, -.04), (r + .05, .035), (r, .05), (r, .07), (r * .85, .09), (0, .095)], c, (0, 0, 1), PAINT, 22)
        handle(t, c + V((-.07, -.08, .09)), c + V((.07, -.08, .09)), (0, 0, .035))
        for d in (-65, 65):
            q = c + rot('Z', -d) @ V((0, r + .02, 0))
            periscope(t, q, .15, .08, .10, d)
    # gunner's BPK-2 sight and the high AA sight; the commander's TKN-3B with its lamp
    t.span((-.60, .20, 1.96), (-.32, -.02, 2.17), PAINT, .014)
    t.box((-.46, .203, 2.09), (.19, .010, .09), GLASS)
    t.span((.34, .14, 1.98), (.58, -.04, 2.14), PAINT, .014)
    t.box((.46, .143, 2.075), (.17, .010, .07), GLASS)
    head_lamp(t, V((.72, .06, 2.14)), .075, .11, False)
    t.cyl((.72, .0, 1.96), (.72, .0, 2.08), .018, PAINT, 6)
    head_lamp(t, V((-.36, .56, 2.00)), .080, .12, False)                # gunner's infra-red lamp
    t.pipe([(-.36, .50, 1.93), (-.36, .40, 1.86)], .02, PAINT, 6)
    # Konkurs launcher on its post between the hatches: tube, sight head, cradle
    c = V((.0, -.42, 2.05))
    t.cyl(c, c + V((0, 0, .18)), .045, PAINT, 10)
    t.box(c + V((0, .02, .20)), (.14, .40, .08), PAINT, .015)
    L = [(.072, -.62), (.072, -.55), (.062, -.54), (.062, .55), (.078, .56), (.078, .66), (.068, .66), (.066, .60), (0, .60)]
    t.lathe([(0, -.62)] + L, c + V((0, .06, .315)), (0, 1, 0), PAINT, 14, cap=False)
    for y in (-.25, .30):
        t.lathe([(.064, -.02), (.074, -.015), (.074, .015), (.064, .02)], c + V((0, .06 + y, .315)), (0, 1, 0), STEEL, 14, cap=False)
    t.box(c + V((-.14, .16, .26)), (.12, .22, .16), PAINT, .015)
    t.box(c + V((-.14, .273, .27)), (.08, .008, .08), GLASS)
    # Tucha smoke launchers: three a side
    for s in (-1, 1):
        for k in range(3):
            a = math.radians(58 + k * 15)
            p = V((s * math.sin(a) * .93, y0 + math.cos(a) * .90, 1.90))
            d = V((s * (.45 + .12 * k), .72 - .12 * k, .50)).normalized()
            t.lathe([(0, -.10), (.046, -.10), (.046, .15), (.038, .15), (.036, .07), (0, .07)], p + d * .05, d, PAINT, 10, cap=False)
        t.pipe([(s * .72, y0 + .42, 1.84), (s * .86, y0 + .16, 1.84), (s * .88, y0 - .08, 1.84)], .02, PAINT, 5)
        handle(t, (s * .80, -.92, 1.84), (s * .62, -1.0, 1.84), (s * .03, -.05, 0))
    t.lathe([(.09, 0), (.09, .05), (.06, .07), (0, .07)], (0, -.86, 2.02), (0, 0, 1), PAINT, 12)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # mantlet, then the 2A42 with its long thin barrel and muzzle brake
    g.lathe([(.0, .28), (.155, .28), (.150, .52), (.120, .62), (.085, .66), (.060, .68)], (0, 0, z), (0, 1, 0), PAINT, 16, cap=False)
    barrel(g, [(.058, .64), (.055, .98), (.043, 1.00), (.043, 1.18), (.036, 1.20), (.030, 2.72), (.029, 2.80), (.050, 2.82), (.050, 2.90), (.038, 2.91), (.038, 2.94), (.050, 2.95), (.050, 3.05)], 0, z, GUN, 12, .017)
    g.span((-.062, .60, z - .055), (.062, 1.34, z + .060), PAINT, .012)      # the recoil housing
    g.cyl((.10, .50, z + .02), (.10, .76, z + .02), .018, GUN, 8)            # PKT beside it
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH, (0, 0, 1), .28, (90, 172, .02), "bar", .035, .02, grip=.05, rise=.025)
    return [(shut, None), (open_, None)]


def parts():
    face = [(.93, -.004), (.89, -.016), (.40, -.036), (.33, -.020), (.27, .030), (.17, .045), (0, .05)]
    w = twin_wheel("Road", TRACK_X, WHEEL_Y[2], WHEEL_Z, WHEEL_R, .105, .07, face, .045, 20, 8)
    spokes(w, WHEEL_Y[2])
    return [(body(), None), (w, None), (twin_wheel("Idler", TRACK_X, IDLER[0], IDLER[1], IDLER[2], .08, .08, [(.9, -.01), (.5, -.045), (.34, -.03), (.3, .02), (0, .03)], .02, 18, 6), None),
            (sprocket("Sprocket", TRACK_X, SPROCKET[0], SPROCKET[1], SPROCKET[2], .09, 12, .58, .025), None), (shoe(.139, TRACK_W, horn=.065), None), (turret(), None), (gun(), "Turret")] + openings()


def spokes(w, y):
    """The BMP's road wheel: a smooth dished cover with a dozen thin pressed ribs."""
    rim = WHEEL_R - .045
    x = TRACK_X + .035 + .105
    for k in range(12):
        a = math.tau * k / 12
        d, t = V((0, math.cos(a), math.sin(a))), V((0, -math.sin(a), math.cos(a)))
        lo, hi = V((x - .038, y, WHEEL_Z)) + d * rim * .40, V((x - .018, y, WHEEL_Z)) + d * rim * .90
        up = V((.010, 0, 0))
        w.add([lo - t * .010, hi - t * .008, hi + t * .008, lo + t * .010, lo + up, hi + up], [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5)], PAINT)

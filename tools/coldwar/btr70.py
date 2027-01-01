"""BTR-70 armoured personnel carrier, from V. Brovkin's five-view drawing (drawingdatabase.com; only looked at).
7.535 m long, 2.80 m wide, 2.32 m high; eight 13.00-18 tyres, axles 1.35, 1.70 and 1.35 m apart, track
2.38 m, 475 mm under the hull; the BPU-1 turret with a 14.5 mm KPVT and a PKT beside it.
On the drawing's side view (1610 px wide): y = (821 - px) / 170.9, z = (491 - py) / 170.9.
"""
from kit import *

NAME, SIZE = "btr70", 2048
GREEN = (.078, .092, .044)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.035, .036, .033), .5, .5), Lamp=("clean", (.35, .33, .28), .25, .1), Canvas=("dusty", (.085, .085, .050), .95, 0), Mark=("clean", (.45, .10, .03), .35, 0))
DECALS = [("btr70_number.png", -1.72, 1.63, .52, .21, .9)]
NUMBER = "148"
WZ, R, TX, TW = .555, .555, 1.19, .335
AXLES = [2.12, .77, -.93, -2.28]
RING = V((0, .96, 1.905))
TRUNNION = V((0, 1.42, 2.045))
MUZZLE = V((0, 2.70, 2.045))
GEAR = dict(wheels=dict(Tyre=[(y, WZ) for y in AXLES]))
VIEW, VIEW_Z = 1.04, 1.2
VIEWS = dict(jet=((-.5, -5.0, 1.7), (.05, -3.7, 1.1), 25), lug=((2.6, 2.9, 1.1), (1.2, 2.2, .6), 30), under=((-.40, 2.2, 1.75), (-.40, 2.40, 1.35), 60), lamp=((2.2,4.6,2.0),(1.1,2.85,1.5),25),eye=((-.40, 1.98, 2.13), (-.40, 2.98, 1.80), 80), eyed=((-.40, 1.98, 2.13), (-.40, 2.40, 1.45), 80), over=((-1.3, 1.1, 3.0), (-.40, 2.06, 1.7), 50), hatch=((-1.5, .6, 3.6), (-.35, 2.0, 1.8), 50), face=((-1.6, 5.6, 2.6), (0, 2.6, 1.6), 44), stern=((-2.4, -5.8, 2.7), (0, -2.8, 1.5), 44))
RN = V((0, .1294, .9916))                      # the front of the roof leans 7.4 degrees
HATCH = [V((s * .40, 2.06, 0)) for s in (-1, 1)]


def roof_z(y):
    return 1.90 if y < 1.78 else 1.90 - (y - 1.78) * .1305


def body():
    b = Part("Body")
    hull(b)
    b.both(lambda s: side(b, s))
    face(b)
    roof(b)
    stern(b)
    under(b)
    b.lathe([(.775, 0), (.775, .035), (.70, .045)], (0, RING.y, 1.895), (0, 0, 1), PAINT, 40)
    cut(b, HATCH[0] + V((0, 0, roof_z(HATCH[0].y))), RN, .275)
    cut(b, V((HATCH[0].x, HATCH[0].y, 1.34)), (0, 0, 1), .42)
    return b


def hull(b):
    # the tub between the wheels, up to the fenders
    b.prism([(2.80, .475), (-3.21, .475), (-3.68, .74), (-3.68, 1.34), (2.50, 1.34), (2.50, 1.10), (2.80, .60)], 'x', -.99, .99, PAINT, .010)

    # everything over the fenders in one shell: side walls leaning in, the windscreen plate, the engine deck
    def ring(y, x2, z2, x3, z3, x4, z4, x5, z5, x6, z6):
        h = [(x2, z2), (x3, z3), (x4, z4), (x5, z5), (x6, z6)]
        return [(x, y, z) for x, z in h] + [(-x, y, z) for x, z in reversed(h)]
    b.loft([ring(3.77, .82, 1.355, .835, 1.385, .82, 1.40, .62, 1.405, .30, 1.405),
            ring(2.99, 1.12, 1.29, 1.13, 1.395, 1.06, 1.42, .94, 1.475, .50, 1.475),
            ring(2.47, 1.39, 1.30, 1.40, 1.38, 1.27, 1.405, .815, 1.81, .50, 1.812),
            ring(1.78, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, .94, 1.895, .57, 1.90),
            ring(.90, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, .94, 1.895, .57, 1.90),
            ring(.42, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, 1.005, 1.80, .57, 1.90),
            ring(-.96, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, 1.005, 1.80, .57, 1.90),
            ring(-1.31, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, .94, 1.895, .57, 1.90),
            ring(-2.42, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, .93, 1.885, .57, 1.89),
            ring(-2.66, 1.40, 1.31, 1.40, 1.38, 1.29, 1.39, .93, 1.82, .57, 1.825),
            ring(-3.70, 1.27, 1.25, 1.285, 1.38, 1.26, 1.39, 1.07, 1.505, .50, 1.51)], PAINT)

    # the bow under the nose: it widens downwards, its back edge follows the wheel arch
    def low(y0, x0, z0, y1, x1, z1, y2, x2, z2):
        return [(x0, y0, z0), (x1, y1, z1), (x2, y2, z2), (-x2, y2, z2), (-x1, y1, z1), (-x0, y0, z0)]
    b.loft([low(3.755, .80, 1.352, 3.76, .815, 1.355, 3.765, .82, 1.365),
            low(3.10, .97, .77, 3.12, 1.06, .84, 2.99, 1.125, 1.33),
            low(2.82, 1.00, .51, 2.76, 1.18, .66, 2.40, 1.385, 1.33)], PAINT)
    # and the stern box behind the last wheels
    b.loft([low(-2.96, 1.00, .50, -2.93, 1.17, .68, -2.74, 1.39, 1.33), low(-3.22, 1.00, .50, -3.24, 1.17, .68, -3.10, 1.35, 1.33), low(-3.69, 1.00, .76, -3.695, 1.16, .80, -3.70, 1.275, 1.33)], PAINT)


def flank(y, k, h=0.0, y1=0):
    """On the right upper wall: k 0 at the fender, 1 at the roof; h off the plate."""
    n = V((.822, 0, .570))
    return V((1.29, y, 1.39)).lerp(V((.94, y, 1.895)), k) + n * h


WALL = V((.822, 0, .570))
ALONG = V((-.570, 0, .822))


def side(b, s):
    b.span((1.29, 2.30, 1.372), (1.408, -2.62, 1.386), PAINT)                      # the fender's lip
    b.span((1.392, 2.30, 1.318), (1.408, -2.62, 1.372), PAINT)
    # firing ports, periscopes over them, grab rails
    for y in (.77, -.02, -.70):
        b.lathe([(.082, -.01), (.082, .014), (.066, .026), (.030, .030), (.028, .045), (0, .05)], flank(y, .48), WALL, PAINT, 18, cap=False)
        b.bolts([flank(y, .48) + ALONG * math.sin(a) * .070 + V((0, math.cos(a) * .070, 0)) + WALL * .015 for a in (.8, 2.4, 3.9, 5.5)], WALL, .009, .008, STEEL)
    for y in (.24, -.62):
        periscope(b, (1.02, y, 1.785), .16, .09, .085, 90)
    for y0, y1, k in ((1.66, 1.20, .80), (1.88, 1.62, .42), (-1.77, -2.20, .74)):
        handle(b, flank(y0, k, -.005), flank(y1, k, -.005), WALL * .05, .012)
    if s > 0:            # the engine's filler hatch and the round intake on the right
        b.lathe([(.115, -.01), (.115, .020), (.098, .034), (0, .036)], flank(-1.50, .72), WALL, PAINT, 22, cap=False)
    c = flank(-1.77, .30)
    b.plate(c, .56, .26, .016, .035, PAINT, WALL, ALONG)
    for z in (-.07, .07):
        b.cyl(c + ALONG * (z - .025) + V((0, .29, 0)) + WALL * .014, c + ALONG * (z + .025) + V((0, .29, 0)) + WALL * .014, .014, STEEL, 8)
    b.box(c + V((0, -.24, 0)) + WALL * .022, (.02, .05, .02), STEEL, 0)
    # between the wheels: the side door in the middle, two V-ribbed panels, all sloping out to the fender
    for y0, y1, t, z in ((.36, -.52, .15, .64), (1.70, 1.19, .13, .82), (-1.35, -1.86, .13, .82)):
        b.loft([[(.98, y0 - t, z), (.98, y1 + t, z), (.98, y1, 1.325), (.98, y0, 1.325)], [(1.05, y0 - t - .01, z + .01), (1.05, y1 + t + .01, z + .01), (1.355, y1 + .01, 1.325), (1.355, y0 - .01, 1.325)]], PAINT)
    n = V((.92, 0, -.39)).normalized()

    def door(y, z, h=0.0):
        return V((1.05 + (z - .65) * .452, y, z)) + n * h
    o = [(.30, 1.28), (-.46, 1.28), (-.36, .70), (.20, .70)]
    b.loft([[door(y, z, .002) for y, z in o], [door(y * .985, z, .022) for y, z in o]], PAINT)
    b.pipe([door(y, z, .022) for y, z in ((.27, 1.255), (-.43, 1.255), (-.34, .725), (.18, .725), (.27, 1.255))], .010, PAINT, 6)
    for z in (1.18, .82):
        b.box(door(.285 - (1.28 - z) * .17, z, .026), (.03, .07, .06), STEEL, 0)
    handle(b, door(-.30, 1.04, .02), door(-.30, .90, .02), n * .04, .010, STEEL)
    b.span((.96, .10, .515), (1.07, -.20, .545), PAINT)                                # the step
    for y in (1.445, -1.605):
        b.pipe([(1.375, y + .17, 1.30), (1.13, y + .045, .86), (1.10, y, .83), (1.13, y - .045, .86), (1.375, y - .17, 1.30)], .020, PAINT, 8)
    # shock absorbers in pairs over the first and last wheels, singles in the middle
    for y in (AXLES[0] + .14, AXLES[0] - .14, AXLES[1] - .14, AXLES[2] - .16, AXLES[3] + .14, AXLES[3] - .14):
        b.cyl((1.02, y, .70), (1.10, y, 1.30), .040, DARK, 10)
        b.cyl((1.05, y, 1.27), (1.16, y, 1.27), .050, STEEL, 10)
    # head lamps under their guards, side marker, the tow cable's end
    b.box((1.10, 2.86, 1.47), (.05, .05, .12), PAINT, 0)
    head_lamp(b, (1.08, 2.90, 1.56), .095, .15, False)
    for dx in (-.10, .10):
        b.pipe([(1.08 + dx, 2.72, 1.425), (1.08 + dx, 3.01, 1.44), (1.08 + dx, 3.01, 1.67), (1.08 + dx, 2.70, 1.63)], .010, PAINT, 6)
    b.pipe([(.98, 3.01, 1.67), (1.18, 3.01, 1.67)], .010, PAINT, 6)
    b.lathe([(0, -.03), (.040, -.03), (.040, .035), (.028, .05), (0, .052)], (1.20, 2.50, 1.54), (.5, .87, .1), LAMP, 12, cap=False)
    # exhaust: a wide pierced shroud from the deck round its corner and down along the rear deck
    pts = [V((.0, -2.545, 1.945)), V((.62, -2.545, 1.945)), V((.80, -2.56, 1.930)), V((.93, -2.62, 1.88)), V((1.02, -2.75, 1.80)), V((1.09, -2.95, 1.735)), V((1.16, -3.30, 1.62)), V((1.20, -3.64, 1.51))]
    b.pipe(pts, .075, PAINT, 14)
    b.lathe([(.075, 0), (.066, .004), (.063, -.10), (0, -.10)], pts[-1], (pts[-1] - pts[-2]), DARK, 14, cap=False)
    for i, t in ((0, .05), (0, .33), (0, .61), (0, .89), (3, .5), (4, .6), (5, .2), (5, .7), (6, .2), (6, .75)):
        a, c = pts[i], pts[i + 1]
        b.lathe([(.076, -.030), (.084, -.024), (.084, .024), (.076, .030)], a.lerp(c, t), c - a, STEEL, 14, cap=False)
    # tow hook, rear lamp
    c = V((.66, 3.36, 1.02))
    b.box(c, (.13, .06, .16), PAINT, .012)
    b.pipe([c + V((-.03, .03, .05)), c + V((-.03, .12, .02)), c + V((.03, .12, .02)), c + V((.03, .03, .05))], .016, STEEL, 8)
    b.lathe([(.05, -.05), (.05, .015), (.035, .03), (0, .032)], (1.16, -3.70, 1.44), (0, -1, 0), MARK, 14, cap=False)


MARK = "Mark"


def face(b):
    # wave board folded flat on the nose, with its ribs and stays
    n = V((0, .088, .996))

    def at(x, y, h=0.0):
        return V((x, y, 1.405 + (3.77 - y) * .0897)) + n * h
    for lo, hi, w in ((-.004, .018, 0), (.018, .026, .012)):
        o = [(-.79 + w, 3.68 - w), (.79 - w, 3.68 - w), (.79 - w, 3.24 + w), (-.79 + w, 3.24 + w)]
        b.loft([[at(x, y, lo) for x, y in o], [at(x, y, hi) for x, y in o]], PAINT)
    for k in range(15):
        x = -.70 + k * .10
        b.pipe([at(x, 3.61, .028), at(x, 3.31, .028)], .014, PAINT, 6)
    for s in (-1, 1):
        b.pipe([at(s * .82, 3.68, .03), at(s * .86, 3.40, .05), at(s * .90, 3.06, .05)], .014, PAINT, 6)
        b.box(at(s * .83, 3.64, .02), (.07, .08, .05), STEEL, .008)
    b.plate(at(.24, 3.13, 0), .24, .15, .012, .03, PAINT, n, (0, 1, 0))                 # winch hatch
    # the two windscreens in their frames, armoured covers swung up level over them
    a, c = V((0, 2.99, 1.475)), V((0, 2.47, 1.811))
    up = (c - a).normalized()
    m = V((0, up.z, -up.y))
    for s in (-1, 1):
        def w(x, t, h=0.0):
            return a + V((s * x, 0, 0)) + up * t + m * h
        b.plate(w(.41, .30, .0), .64, .47, .024, .05, PAINT, m, up)
        b.plate(w(.41, .30, .021), .54, .37, .008, .04, DARK, m, up)
        b.plate(w(.41, .30, .026), .50, .33, .008, .035, GLASS, m, up)
        for x in (.18, .64):
            b.cyl(w(x - .04, .575, .035), w(x + .04, .575, .035), .020, STEEL, 10)
        q = V((s * .41, 2.72, 1.845))                    # the cover, level, seen edge-on by the driver
        b.plate(q + V((0, 0, .0)), .58, .42, .020, .05, PAINT, (0, .035, 1), (0, 1, 0))
        b.pipe([q + V((s * .24, .16, 0)), w(.65, .16, .02)], .008, STEEL, 6)
    b.pipe([w(.40, .06, .034), w(.52, .33, .034)], .006, DARK, 4)


def roof(b):
    # seven periscopes along the front edge of the roof
    for x, y, d in ((-.78, 2.33, -42), (-.60, 2.43, -28), (-.36, 2.47, 0), (-.12, 2.45, 14), (.12, 2.45, -14), (.36, 2.47, 0), (.60, 2.43, 28), (.78, 2.33, 42)):
        periscope(b, (x, y, roof_z(y) - .012), .17, .10, .085, d)
    # commander's hatch, a lamp on a stalk before it
    m = frame(HATCH[1] + V((0, 0, roof_z(HATCH[1].y))), RN)
    b.mx = m
    b.lathe([(.315, -.006), (.315, .014), (.292, .018), (.287, .018)], (0, 0, 0), (0, 0, 1), PAINT, 28, cap=False)
    lid(b, .287, .035, .02, 28, False)
    b.mx = Matrix.Identity(4)
    b.cyl((.47, 2.40, 1.82), (.47, 2.40, 1.95), .020, PAINT, 8)
    head_lamp(b, (.47, 2.45, 2.02), .085, .13, False)
    # two hatches for the men, hinged forward and aft
    for x0, x1, y0, y1, h in ((-.27, .39, .03, -.45, 1), (-.45, .22, -.72, -1.20, -1)):
        b.span((x0 - .025, y0 + .025, 1.892), (x1 + .025, y1 - .025, 1.908), PAINT, .004)
        c = V(((x0 + x1) / 2, (y0 + y1) / 2, 1.905))
        b.plate(c, x1 - x0, y0 - y1, .032, .05, PAINT, (0, 0, 1), (0, 1, 0), .014)
        for x in (x0 + .14, x1 - .14):
            b.box((x, y0 + .015 if h > 0 else y1 - .015, 1.922), (.07, .08, .05), STEEL, .008)
        handle(b, (c.x - .07, c.y - h * .14, 1.935), (c.x + .07, c.y - h * .14, 1.935), (0, 0, .035))
    # engine deck: two hatches with six long intakes under covers
    b.span((-.915, -1.33, 1.888), (.915, -2.42, 1.905), PAINT, .004)
    b.span((-.004, -1.33, 1.90), (.004, -2.42, 1.909), DARK)
    for k in range(6):
        x = -.755 + k * .302
        o = [(x + math.cos(t) * .105, (-1.53 if math.sin(t) > 0 else -2.25) + math.sin(t) * .105) for t in [math.tau * (i + .5) / 20 for i in range(20)]]
        b.loft([[(u, y, 1.900) for u, y in o], [(u, y, 1.930) for u, y in o], [(x + (u - x) * .86, y + (.015 if y < -1.9 else -.015), 1.944) for u, y in o]], PAINT)
        b.box((x, -1.38, 1.915), (.06, .07, .035), STEEL, .006)
    b.bolts([(x, y, 1.904) for x in (-.88, -.45, .45, .88) for y in (-1.40, -1.88, -2.36)], (0, 0, 1), .012, .008, STEEL)
    # antenna by the left rear corner of the roof, vents
    b.lathe([(.05, 0), (.05, .05), (.028, .08), (.020, .19), (.009, .23)], (.90, -1.20, 1.88), (0, 0, 1), DARK, 10)
    b.cyl((.90, -1.20, 2.10), (.90, -1.24, 3.55), .007, DARK, 5, r2=.004)
    for x in (.42, -.44):
        b.lathe([(.055, 0), (.055, .03), (.038, .045), (0, .047)], (x, -2.78, 1.785), (0, -.29, .957), PAINT, 14, cap=False)


def stern(b):
    # the sloping rear deck: two radiator outlets with mesh and flaps
    a, c = V((0, -2.66, 1.8235)), V((0, -3.70, 1.51))
    d = (c - a).normalized()
    n = V((0, -d.z * -1, 0))
    n = V((0, d.z, -d.y))
    n = n if n.z > 0 else -n
    for s in (-1, 1):
        def at(x, t, h=0.0):
            return a + V((s * x, 0, 0)) + d * t + n * h
        b.plate(at(.42, .52, 0), .62, .62, .020, .05, PAINT, n, -d)
        b.plate(at(.42, .54, .017), .54, .44, .008, .03, DARK, n, -d)
        for k in range(9):
            b.box(at(.42, .35 + k * .047, .030), (.53, .010, .016), PAINT, 0, rot('X', 17))
        for k in range(7):
            b.box(at(.20 + k * .073, .54, .028), (.008, .42, .012), PAINT, 0, rot('X', 17))
        handle(b, at(.14, .30, .02), at(.14, .74, .02), n * .06, .011)
        for x in (.22, .62):
            b.box(at(x, .81, .012), (.08, .06, .04), STEEL, .006, rot('X', 17))
        b.lathe([(.055, 0), (.055, .025), (.035, .04), (0, .042)], at(.60, .97, 0), n, PAINT, 16, cap=False)
        # lifting eyes
        b.pipe([at(.98, .94, 0), at(.98, .94, .06), at(.98, 1.03, .06), at(.98, 1.03, 0)], .014, STEEL, 6)
    b.bolts([a + V((x, 0, 0)) + d * t + n * .001 for x in (-.95, -.5, 0, .5, .95) for t in (.10, .90)], n, .012, .008, STEEL)
    # rear plate: the access panel, the water jet's cover, hinged corner doors
    y = -3.70
    b.span((-.315, y - .010, .80), (.315, y + .01, 1.48), PAINT, .004)
    b.lathe([(.235, 0), (.235, .020), (.215, .028), (.20, .028), (.19, .010), (0, .010)], (.05, y - .008, 1.05), (0, -1, 0), PAINT, 28, cap=False)
    drop = [(math.cos(t) * .175, math.sin(t) * .175) for t in [math.radians(200 + k * 17.5) for k in range(13)]]
    o = [(.05 + x, 1.05 + z) for x, z in drop] + [(.05 - .075, 1.37), (.05 - .13, 1.38), (.05 - .175, 1.34)]
    b.prism(o, 'y', y - .046, y - .010, PAINT, .006)
    b.lathe([(.030, 0), (.030, .02), (0, .025)], (-.055, y - .044, 1.33), (0, -1, 0), STEEL, 12, cap=False)
    b.bolts([(.05 + math.cos(t) * .222, y - .034, 1.05 + math.sin(t) * .222) for t in [math.tau * k / 10 for k in range(10)]], (0, -1, 0), .011, .008, STEEL)
    b.bolts([(s * x, y - .002, z) for s in (-1, 1) for x, z in ((.40, .84), (.70, .84), (1.00, .88), (.40, 1.44), (.70, 1.44), (1.02, 1.44))], (0, -1, 0), .012, .008, STEEL)
    for s in (-1, 1):
        for z, x in ((1.30, 1.215), (.92, 1.13)):
            b.box((s * x, y - .012, z), (.07, .03, .09), STEEL, .008)
        c = V((s * .82, -3.56, .74))                                                                 # tow hooks under the stern
        b.box(c, (.12, .10, .12), PAINT, .012)
        b.pipe([c + V((-.03, -.05, .04)), c + V((-.03, -.15, .0)), c + V((.03, -.15, .0)), c + V((.03, -.05, .04))], .017, STEEL, 8)
    # number plate lamp and marker lamps on the right
    b.box((.62, y - .02, 1.40), (.10, .05, .05), DARK, .008)


def under(b):
    for y in AXLES:
        b.cyl((-1.04, y, WZ), (1.04, y, WZ), .075, DARK, 12)
        for s in (-1, 1):
            b.lathe([(.23, -.03), (.23, .04), (.13, .07), (0, .07)], (s * .98, y, WZ), (s, 0, 0), DARK, 18)
            # wishbones
            b.pipe([(s * .92, y + .24, .50), (s * 1.04, y, .44), (s * .92, y - .24, .50)], .026, DARK, 6)
    # torsion bars along the hull's lower edge
    for s in (-1, 1):
        b.cyl((s * .94, 1.52, .49), (s * .94, 1.36, .49), .03, DARK, 8)


def turret(RING=RING):
    """The BPU-1 turret on a ring at RING; the BRDM-2 has it too."""
    t = Part("Turret", RING)
    n, Z = 40, RING.z

    def ring(z, r, flat=0):
        return [(math.sin(a) * r, RING.y + min(math.cos(a) * r, flat or 9), z) for a in [math.tau * (i + .5) / n for i in range(n)]]
    t.loft([ring(Z + 0.01, .700), ring(Z + 0.02, .722), ring(Z + 0.04, .718), ring(Z + 0.33, .440), ring(Z + 0.357, .405), ring(Z + 0.363, .36)], PAINT, True)
    # the gun's upright front plate, proud of the cone, with slots for gun, machine gun and sight
    y0 = RING.y
    t.loft([[(-.245, y0 + .44, Z + 0.04), (.245, y0 + .44, Z + 0.04), (.245, y0 + .20, Z + 0.365), (-.245, y0 + .20, Z + 0.365)],
            [(-.245, y0 + .575, Z + 0.045), (.245, y0 + .575, Z + 0.045), (.245, y0 + .475, Z + 0.357), (-.245, y0 + .475, Z + 0.357)]], PAINT)
    f = V((0, .952, .305))
    c = V((0, y0 + .525, Z + 0.2))
    up = V((0, -.305, .952))
    for x, w, h in ((-.165, .085, .16), (.160, .085, .20)):
        t.plate(c + V((x, 0, 0)), w, h, .006, .035, DARK, f, up)
        t.plate(c + V((x, 0, 0)) + f * .002, w * .62, h * .55, .008, .02, GLASS if x < 0 else DARK, f, up)
    t.bolts([c + V((x, 0, 0)) + up * z for x in (-.225, .225) for z in (-.12, 0, .12)], f, .011, .009, STEEL)
    # sight's hood on the roof, a periscope, lifting eyes on the cone
    t.span((-.27, y0 + .10, Z + 0.35), (-.11, y0 - .06, Z + 0.41), PAINT, .012)
    t.box((-.19, y0 + .103, Z + 0.387), (.12, .008, .034), GLASS)
    t.lathe([(.075, 0), (.075, .02), (.05, .035), (0, .037)], (.17, y0 - .12, Z + 0.357), (0, 0, 1), PAINT, 16, cap=False)
    for a in (55, 180, 305):
        q = rot('Z', -a)
        p, o = q @ V((-.035, .60, 0)), q @ V((.035, .60, 0))
        h = q @ V((0, .035, .035))
        z = V((0, y0, Z + 0.16))
        t.pipe([p + z, p + z + h, o + z + h, o + z], .010, STEEL, 6)
    # a seam where the cone is welded
    return t


def gun(TRUNNION=TRUNNION):
    g = Part("Gun", TRUNNION)
    x, y, z = TRUNNION
    # ball in the slot, ribbed jacket, barrel, flash cone
    g.lathe([(.0, -.02), (.105, -.02), (.100, .06), (.085, .12), (.062, .15)], (0, y, z), (0, 1, 0), PAINT, 20, cap=False)
    prof = [(.056, y + .13), (.056, y + .34), (.044, y + .36)]
    for k in range(5):
        a = y + .40 + k * .11
        prof += [(.044, a), (.050, a + .008), (.050, a + .032), (.044, a + .040)]
    prof += [(.044, y + .96), (.024, y + .985), (.022, y + 1.12), (.030, y + 1.14), (.040, y + 1.28)]
    barrel(g, prof, 0, z, GUN, 16, .015)
    barrel(g, [(.030, y + .02), (.030, y + .26), (.016, y + .28), (.014, y + .52), (.019, y + .53), (.019, y + .60)], .16, z + .005, GUN, 10, .008)
    # the turret's searchlight rides with the gun
    g.pipe([(.075, y + .12, z + .02), (.22, y + .16, z + .10), (.30, y + .16, z + .10)], .016, PAINT, 8)
    head_lamp(g, (.33, y + .24, z + .115), .092, .15, False)
    return g


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    hatch(shut, open_, HATCH[0] + V((0, 0, roof_z(HATCH[0].y))), RN, .275, (90, 172, .01), "wheel", grip=.10)
    return [(shut, None), (open_, None)]


def wheel(y=AXLES[1]):
    return tyre("Tyre", TX, y, WZ, R, TW, .50, 30, 20, -.045, .11, 10)


def parts():
    return [(body(), None), (wheel(), None), (turret(), None), (gun(), "Turret")] + openings()

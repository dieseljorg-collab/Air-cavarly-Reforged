"""ZU-23-2 twin 23 mm gun in its firing position: jacks down, the wheels swung up and out beside the
carriage. From the published figures: 4.57 m long with its drawbar, 1.83 m wide on the road, 1.87 m high, barrels 2.01 m, wheels .72 m.
"""
from kit import *

NAME, SIZE = "zu23", 1024
GREEN = (.078, .092, .044)
LOOK = dict(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.032, .033, .031), .5, .5), Lamp=("clean", (.35, .33, .28), .25, .1), Canvas=("dusty", (.085, .075, .045), .95, 0), Brass=("dusty", (.36, .25, .09), .4, .8))
DECALS = []
BRASS = "Brass"
RING = V((0, 0, .50))
TRUNNION = V((0, .10, 1.00))
MUZZLE = V((0, 2.42, 1.00))
SPOTS = {"Muzzle": MUZZLE}
GEAR = {}
SPREAD = .155                      # each gun's distance from the middle
VIEW, VIEW_Z = .62, .75
VIEWS = dict(near=((-2.4, 2.2, 2.0), (0, .1, .8), 44), near_r=((2.3, -2.2, 2.1), (0, 0, .8), 44), back=((-1.0, -2.5, 1.9), (0, 0, .9), 44), feed=((-1.0, 1.0, 1.6), (.3, 0, 1.1), 30), eye=((-.33, -.40, 1.445), (-.2, 2.0, 1.25), 70), low=((1.8, 2.6, .5), (0, 0, .5), 44))


def body():
    b = Part("Body")
    # triangular carriage of tubes round a cast race, a jack at each corner
    b.lathe([(.30, .30), (.36, .32), (.36, .44), (.33, .47), (.30, .49), (0, .49)], (0, 0, 0), (0, 0, 1), PAINT, 36, cap=False)
    b.lathe([(0, .29), (.26, .29), (.30, .30)][::1], (0, 0, 0), (0, 0, 1), PAINT, 36, cap=False)
    b.bolts([(math.cos(t) * .345, math.sin(t) * .345, .445) for t in [math.tau * k / 12 for k in range(12)]], (0, 0, 1), .014, .014, STEEL)
    feet = [V((0, 1.18, 0)), V((-.72, -.78, 0)), V((.72, -.78, 0))]
    for i, f in enumerate(feet):
        d = V((f.x, f.y, 0)).normalized()
        n = V((-d.y, d.x, 0))
        for k in (-1, 1):
            b.pipe([d * .30 + n * k * .17 + V((0, 0, .38)), f * .93 + n * k * .045 + V((0, 0, .36))], .034, PAINT, 10)
        b.lathe([(.058, .26), (.066, .27), (.066, .46), (.050, .48)], f, (0, 0, 1), PAINT, 16)
        b.cyl(f + V((0, 0, .05)), f + V((0, 0, .54)), .032, STEEL, 12)
        b.lathe([(.17, .0), (.17, .018), (.13, .030), (.055, .055), (.045, .09), (0, .09)], f, (0, 0, 1), PAINT, 22, cap=False)
        b.pipe([f + V((-.10, 0, .545)), f + V((.10, 0, .545))], .012, STEEL, 8)
        b.cyl(f + V((.10, 0, .54)), f + V((.10, 0, .62)), .013, WOOD, 8)
    # drawbar forward with its towing eye, folded lock pin
    b.pipe([(0, 1.20, .40), (0, 2.02, .36)], .042, PAINT, 12)
    b.pipe([(-.15, 1.22, .38), (0, 1.62, .37), (.15, 1.22, .38)], .022, PAINT, 8)
    b.lathe([(.085, -.024), (.085, .024), (.048, .024), (.048, -.024), (.085, -.024)], (0, 2.09, .355), (0, 0, 1), STEEL, 18, cap=False)
    b.pipe([(-.10, 1.86, .37), (.10, 1.86, .37)], .014, STEEL, 8)
    # wheels on their swing arms: turned out flat, clear of the ground
    for s in (-1, 1):
        a = V((s * .30, -.22, .36))
        hub = V((s * .78, -.12, .43))
        b.lathe([(.055, -.09), (.062, -.08), (.062, .08), (.055, .09)], a + V((s * .06, 0, 0)), (0, 1, 0), PAINT, 14)
        b.pipe(round_path([a + V((s * .06, 0, 0)), a + V((s * .22, .02, .02)), hub + V((0, 0, -.02))], .08, 4), .036, PAINT, 12)
        ax = V((s * .42, 0, .907)).normalized()
        t = Part("w", (0, 0, 0))
        us_wheel(t, .36, .165)
        q = V((1, 0, 0)).rotation_difference(ax).to_matrix().to_4x4()
        put(b, t, Matrix.Translation(hub + ax * .085) @ q)
        b.pipe([a + V((s * .02, -.10, .02)), V((s * .46, -.40, .40)), V((s * .60, -.62, .37))], .018, STEEL, 8)
    # spirit level
    b.box((.22, .34, .50), (.07, .05, .05), STEEL, .008)
    return b


def us_wheel(t, r, w):
    p = tyre("w", 0, 0, 0, r, w, .56, 26, 18, -.03, .055, 5)
    put(t, p, Matrix.Identity(4))


def put(t, other, mx):
    import us
    us.merge(t, other, mx)


def turret():
    t = Part("Turret", RING)
    # turntable, two cheeks carrying the trunnions, floor plate with foot rests
    t.lathe([(0, .480), (.33, .480), (.345, .50), (.345, .535), (.30, .55), (0, .55)], (0, 0, 0), (0, 0, 1), PAINT, 36, cap=False)
    for s in (-1, 1):
        t.prism([(.26, .54), (-.32, .54), (-.34, .66), (-.10, .98), (-.02, 1.065), (.22, 1.065), (.25, .98)], 'x', s * .285, s * .325, PAINT, .010)
        t.lathe([(0, -.01), (.075, -.01), (.075, .030), (.055, .045), (0, .045)], (s * .325, TRUNNION.y, TRUNNION.z), (s, 0, 0), PAINT, 20, cap=False)
        t.bolts([(s * .326, y, z) for y, z in ((.18, .60), (-.24, .60), (.17, .82), (-.10, .82))], (s, 0, 0), .013, .011, STEEL)
        t.box((s * .30, -.02, .548), (.10, .54, .030), PAINT, .006)
    t.span((-.29, .15, .54), (.29, .19, .72), PAINT, .008)
    t.span((-.29, -.33, .54), (.29, -.29, .66), PAINT, .008)
    # seats: gunner left, second man right; frames run back from the turntable
    for x in (-.33, .33):
        t.pipe(round_path([V((x * .8, -.20, .56)), V((x, -.52, .56)), V((x, -.62, .74))], .08, 4), .024, PAINT, 10)
        t.lathe([(.05, 0), (.06, .02), (.06, .03)], (x, -.63, .735), (0, 0, 1), STEEL, 14)
        n = 24
        ring = lambda z, k: [(x + math.cos(q) * .19 * k, -.64 + math.sin(q) * (.17 if math.sin(q) > 0 else .15) * k, z) for q in [math.tau * i / n for i in range(n)]]
        t.loft([ring(.765, .92), ring(.775, 1.0), ring(.800, 1.0), ring(.815, .93), ring(.815, .5)], CANVAS, True)
        t.pipe(round_path([V((x - .13, -.76, .775)), V((x - .15, -.86, 1.02)), V((x + .15, -.86, 1.02)), V((x + .13, -.76, .775))], .08, 5), .014, PAINT, 8)
        t.box((x, -.852, .985), (.27, .045, .12), CANVAS, .018, rot('X', 8))
        # foot rests: gunner's fires the guns
        t.pipe([(x * .8, .05, .56), (x * 1.05, .10, .50), (x * 1.05, .26, .46)], .016, PAINT, 8)
        t.box((x * 1.05, .28, .475), (.13, .20, .016), STEEL, .004, rot('X', 24))
        for k in range(3):
            t.box(V((x * 1.05, .28, .485)) + rot('X', 24) @ V((0, -.06 + k * .06, .005)), (.11, .014, .010), DARK, 0)
    # laying wheels: height in front of the gunner's right hand, side by his left
    hand(t, V((-.415, -.16, .97)), V((-1, 0, 0)), .115)
    hand(t, V((-.485, -.05, .80)), V((0, -.5, .86)), .125)
    t.box((-.35, -.16, .955), (.08, .15, .15), PAINT, .014)
    t.box((-.40, -.03, .74), (.18, .15, .11), PAINT, .014)
    return t


def hand(t, c, a, r):
    """A hand wheel with a crank knob, its axis `a` out of the gearbox."""
    a = a.normalized()
    u = a.orthogonal().normalized()
    w = a.cross(u)
    n = 24
    t.pipe([c + a * .05 + (u * math.cos(q) + w * math.sin(q)) * r for q in [math.tau * i / n for i in range(n + 1)]], .010, STEEL, 8)
    for k in range(3):
        q = math.tau * k / 3
        t.pipe([c + a * .035, c + a * .05 + (u * math.cos(q) + w * math.sin(q)) * r], .007, STEEL, 6)
    t.cyl(c - a * .04, c + a * .045, .016, STEEL, 10)
    p = c + a * .05 + u * r
    t.lathe([(.008, 0), (.015, .01), (.017, .05), (.010, .068), (0, .07)], p, a, WOOD, 12, cap=False)


def gun():
    g = Part("Gun", TRUNNION)
    y0, z = TRUNNION.y, TRUNNION.z
    # cradle between the cheeks: trunnion tube, tray under both guns, equilibrator
    g.cyl((-.29, y0, z), (.29, y0, z), .042, STEEL, 14)
    g.span((-.245, y0 - .36, z - .115), (.245, y0 + .38, z - .085), PAINT, .008)
    for y in (y0 - .32, y0, y0 + .34):
        g.span((-.255, y - .025, z - .12), (.255, y + .025, z - .055), PAINT, .008)
    g.cyl((0, y0 + .30, z - .15), (0, y0 - .30, z - .20), .040, DARK, 14)
    for s in (-1, 1):
        x = s * SPREAD
        # receiver with its cover, ribs, recoil sleeve
        g.span((x - .070, y0 - .52, z - .080), (x + .070, y0 + .33, z + .070), GUN, .012)
        g.span((x - .058, y0 - .46, z + .060), (x + .058, y0 + .10, z + .098), GUN, .012)
        g.box((x, y0 - .30, z + .102), (.045, .10, .016), STEEL, .005)
        g.box((x, y0 + .02, z + .100), (.075, .045, .018), STEEL, .005)
        g.lathe([(.052, -.02), (.052, .02), (.035, .035), (0, .036)], (x, y0 - .52, z - .005), (0, -1, 0), GUN, 18, cap=False)
        g.cyl((x + s * .045, y0 - .55, z - .03), (x + s * .045, y0 - .48, z - .03), .012, STEEL, 8)
        # barrel: collar, taper, carrying handle, gas tube beneath, slotted flash cone
        yb = y0 + .32
        prof = [(.056, yb), (.056, yb + .07), (.044, yb + .08), (.044, yb + .20), (.036, yb + .22), (.034, yb + .52), (.030, yb + .56), (.0255, MUZZLE.y - .34), (.0255, MUZZLE.y - .30), (.034, MUZZLE.y - .295), (.034, MUZZLE.y - .255), (.028, MUZZLE.y - .245), (.052, MUZZLE.y - .02), (.054, MUZZLE.y)]
        g.lathe(prof + [(.047, MUZZLE.y), (.018, MUZZLE.y - .20), (.0125, MUZZLE.y - .20), (.012, MUZZLE.y - .30), (0, MUZZLE.y - .30)], (x, 0, z), (0, 1, 0), GUN, 20, cap=False)
        g.lathe([(0, 0), (.017, 0), (.017, .50), (.024, .505), (.024, .55), (0, .56)], (x, yb - .02, z - .060), (0, 1, 0), GUN, 12, cap=False)
        g.box((x, yb + .505, z - .034), (.040, .050, .060), GUN, .008)
        for k in range(4):
            t = math.tau * (k + .5) / 4
            d = V((math.cos(t), 0, math.sin(t)))
            g.box(V((x, MUZZLE.y - .12, z)) + d * .0425, (.010, .10, .010), DARK, 0, rot('Y', -math.degrees(t)))
        p = V((x, yb + .26, z + .030))
        g.pipe(round_path([p, p + V((0, 0, .075)), p + V((0, .16, .075)), p + V((0, .16, 0))], .03, 4), .010, STEEL, 8)
        # ammunition box outside each gun, lid, strap, the belt running over into the feed
        c = V((s * .515, y0 - .04, z - .055))
        g.box(c, (.205, .46, .30), PAINT, .014)
        g.box(c + V((0, 0, .155)), (.215, .47, .022), PAINT, .006)
        for y in (-.15, .15):
            g.box(c + V((s * .104, y, 0)), (.010, .030, .29), PAINT, .003)
        g.box(c + V((s * .110, 0, .09)), (.014, .07, .05), STEEL, .004)
        handle(g, c + V((s * .105, -.05, .02)), c + V((s * .105, .05, .02)), (s * .030, 0, 0), .008, STEEL)
        g.span((s * .325, c.y - .20, c.z - .165), (s * .62, c.y + .20, c.z - .145), PAINT, .005)
        for y in (-.16, .16):
            g.pipe([(s * .25, c.y + y, z - .10), (s * .34, c.y + y, c.z - .155)], .016, PAINT, 8)
        path = [V((s * .44, 0, z + .085)), V((s * .40, 0, z + .135)), V((s * .33, 0, z + .135)), V((s * .27, 0, z + .085)), V((s * .235, 0, z + .030))]
        n = 7
        pts = round_path(path, .05, 3)
        L = [0]
        for a, e in zip(pts, pts[1:]):
            L.append(L[-1] + (e - a).length)
        for k in range(n):
            q = L[-1] * k / (n - 1)
            i = max(j for j in range(len(L) - 1) if L[j] <= q + 1e-9)
            o = pts[i].lerp(pts[i + 1], (q - L[i]) / (L[i + 1] - L[i])) + V((0, y0 - .02, 0))
            g.lathe([(0, -.10), (.0165, -.10), (.0165, .035), (.0125, .05), (.0125, .09), (.004, .145), (0, .145)], o, (0, 1, 0), BRASS, 10, cap=False)
            g.box(o + V((0, -.03, 0)), (.034, .020, .034), STEEL, .003)
        # empties fall out of a chute below
        g.loft([[(x - .045, y0 - .12, z - .075), (x + .045, y0 - .12, z - .075), (x + .045, y0 + .06, z - .075), (x - .045, y0 + .06, z - .075)], [(x - .040, y0 - .14, z - .19), (x + .040, y0 - .14, z - .19), (x + .040, y0 + .03, z - .19), (x - .040, y0 + .03, z - .19)]], DARK)
    # the sight's bracket on the cradle's left end: it follows the guns up and down
    g.pipe(round_path([V((-.235, y0 - .16, z - .09)), V((-.262, y0 - .16, z + .02)), V((-.33, -.05, 1.17)), V((-.33, -.05, 1.27))], .05, 3), .020, PAINT, 8)
    g.box((-.33, -.05, 1.305), (.135, .22, .105), PAINT, .016)
    g.box((-.33, -.05, 1.365), (.10, .17, .020), DARK, .005)
    for k in range(3):
        g.lathe([(.020, -.02), (.020, .016), (0, .018)], (-.402, -.11 + k * .06, 1.31), (-1, 0, 0), STEEL, 12, cap=False)
    # its collimator glass in a frame, and the straight telescope for ground targets beside it
    c = V((-.33, .02, 1.445))
    r = rot('X', 0)
    for dx in (-.062, .062):
        g.box(c + V((dx, 0, 0)), (.010, .018, .118), GUN, 0)
    for dz in (-.064, .064):
        g.box(c + V((0, 0, dz)), (.134, .018, .010), GUN, 0)
    g.pipe([c + V((0, 0, -.06)), c + V((0, 0, -.012))], .0025, GUN, 6)
    g.pipe([c + V((0, 0, .012)), c + V((0, 0, .06))], .0025, GUN, 6)
    for a, e in (((-.06, 0), (-.012, 0)), ((.012, 0), (.06, 0))):
        g.pipe([c + V((a[0], 0, a[1])), c + V((e[0], 0, e[1]))], .0025, GUN, 6)
    g.lathe([(0, -.17), (.020, -.17), (.027, -.13), (.027, .10), (.034, .13), (.034, .20), (.028, .20), (.027, .17), (0, .17)], (-.215, -.02, 1.315), (0, 1, 0), GUN, 16, cap=False)
    # tie bar between the barrels
    g.span((-SPREAD, y0 + .84, z - .014), (SPREAD, y0 + .875, z + .014), STEEL, .004)
    for s in (-1, 1):
        g.lathe([(.028, -.022), (.046, -.018), (.046, .018), (.028, .022)], (s * SPREAD, y0 + .857, z), (0, 1, 0), STEEL, 18, cap=False)
    return g


def parts():
    return [(body(), None), (turret(), None), (gun(), "Turret")]

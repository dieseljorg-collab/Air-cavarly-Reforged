"""M998 cargo and troop carrier (HMMWV) of 1988, from AM General's own dimensioned drawing (drawingdatabase.com; only
looked at): two-man canvas cab, open bed with troop seats. 4.72 m long, 2.18 m wide, wheelbase 3.30 m, track 1.82 m.
On the drawing's side view (1381 px wide): y = (645 - px) / 226.6, z = (551 - py) / 226.6.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "humvee", 2048
R, WZ, TX = .470, .462, .91
AXLES = [1.65, -1.65]
MUZZLE = V((0, 0, 1.4))
TEXTS = {"humvee_number.png": "A 36"}
SIGNS = {"humvee_star.png": us.star}
DECALS = [("humvee_star.png", .28, .93, .20, .20, .85)]
GEAR = dict(wheels=dict(Tyre=[(y, WZ) for y in AXLES]))
VIEW, VIEW_Z = .72, .95
W, SILL, DECK = 1.075, 1.20, 1.185                  # half width, the doors' sill, the bed's side
YF, YB, ZT = .72, -.16, 1.80                      # windscreen, cab's back, top of the windscreen
VIEWS = dict(eye=((-.52, .02, 1.50), (-.52, 1.0, 1.36), 80), eyed=((-.52, .02, 1.50), (-.30, .60, 1.05), 80), eyer=((-.52, .02, 1.50), (.6, .35, 1.25), 80), bed=((-1.7, -4.6, 2.7), (0, -1.4, 1.0), 40), face=((-1.7, 4.3, 1.9), (0, 1.5, .9), 38), cab_r=((3.4, 1.9, 2.1), (.6, .2, 1.1), 40), belly=((-3.4, .9, .55), (0, .2, .5), 40))


def body():
    b = Part("Body")
    tub(b)
    bonnet(b)
    b.both(lambda s: side(b, s))
    front(b)
    cab(b)
    bed(b)
    rear(b)
    under(b)
    return b


# the wheel arches as they are drawn: flat-topped, their corners cut
FRONT_ARCH = [(2.10, .80), (1.98, .93), (1.84, .995), (1.50, .995), (1.32, .93), (1.16, .70), (1.03, .415)]
REAR_ARCH = [(-1.02, .415), (-1.12, .55), (-1.24, .86), (-1.36, .985), (-1.92, .985), (-2.06, .90), (-2.16, .74)]


def tub(b):
    b.span((-.62, -2.30, .52), (.62, 2.02, .60), DARK)                                  # the frame's level
    # body sides below the sill, bent in a little at the top; arches cut in one piece with them
    for s in (-1, 1):
        b.prism([(.90, .415), (-.27, .415), (-.27, DECK), (.90, DECK)], 'x', s * 1.035, s * W, PAINT, .010)
        o = [(-.265, .415), (-1.00, .415)] + REAR_ARCH[1:] + [(-2.36, .74), (-2.36, DECK), (-.265, DECK)]
        b.prism(o, 'x', s * .72, s * W, PAINT, .014)
    # between them: floors under cab and bed
    b.span((-.73, -2.35, .72), (.73, -.10, .84), PAINT)
    b.span((-1.04, -.27, .420), (1.04, .90, .52), PAINT)
    b.span((-.73, 1.16, .50), (.73, 1.22, 1.20), PAINT)                                  # fire wall


def rows(x0, x1, n):
    return [x0 + (x1 - x0) * i / (n - 1) for i in range(n)]


def bonnet(b):
    """One big hinged moulding: a flat middle, wings falling away to the corners, the arches' flares."""
    def ring(y, z, wing, edge, low):
        """z: the middle's height; wing: height at the shoulder; edge: at the side; low: bottom of its side."""
        h = [(.60, z), (.655, z - .012), (.70, wing), (.99, edge + .02), (1.055, edge - .02), (W, edge - .07), (W, low)]
        return [(-x, y, q) for x, q in reversed(h)] + [(-.30, y, z + .008), (.30, y, z + .008)] + [(x, y, q) for x, q in h]
    r = [ring(2.13, 1.050, .985, .945, .80), ring(2.10, 1.080, 1.015, .985, .80), ring(1.98, 1.125, 1.050, 1.030, .925), ring(1.84, 1.160, 1.085, 1.065, .990), ring(1.50, 1.215, 1.150, 1.110, .990),
         ring(1.32, 1.232, 1.185, 1.130, .925), ring(1.16, 1.242, 1.208, 1.145, .70), ring(1.03, 1.247, 1.220, 1.155, .43), ring(.899, 1.253, 1.232, 1.180, .418)]
    b.loft(r, PAINT, cap=True)
    # its face: grille plate between the lamps, corners set back
    b.loft([[(-.655, 2.12, .765), (.655, 2.12, .765), (.655, 2.12, 1.04), (-.655, 2.12, 1.04)], [(-.655, 2.165, .775), (.655, 2.165, .775), (.655, 2.160, 1.030), (-.655, 2.160, 1.030)]], PAINT)
    b.span((-.33, 2.155, .795), (.33, 2.168, 1.010), DARK)
    for k in range(8):                                          # the bars between its seven slots
        b.box((-.336 + k * .096, 2.172, .902), (.034, .022, .235), PAINT, .006)
    for z in (.788, 1.016):
        b.box((0, 2.170, z), (.71, .024, .020), PAINT, .005)
    # air screen let into the top of the bonnet
    def top(x, y, h=0.0):
        pts = [(2.10, 1.088), (1.98, 1.133), (1.84, 1.168), (1.50, 1.223), (1.32, 1.240), (1.10, 1.253)]
        for (a, p), (c, q) in zip(pts, pts[1:]):
            if a >= y >= c:
                return V((x, y, p + (q - p) * (a - y) / (a - c) + h))
    for a, c in ((1.97, 1.85), (1.83, 1.51)):
        b.loft([[top(-.345, a, h), top(-.345, c, h), top(.345, c, h), top(.345, a, h)] for h in (-.006, .004)], DARK)
    ys = rows(1.985, 1.495, 12)
    for y in ys:
        b.pipe([top(-.35, y, .010), top(.35, y, .010)], .0075, PAINT, 6)
    for x in (-.36, .36):
        b.pipe([top(x, y, .008) for y in (1.995, 1.84, 1.49)], .016, PAINT, 8)
    for y in (1.995, 1.485):
        b.pipe([top(-.36, y, .008), top(.36, y, .008)], .016, PAINT, 8)
    for s in (-1, 1):                                           # lifting loops through the bonnet
        c = top(s * .47, 1.62)
        b.pipe(round_path([c + V((0, .07, -.02)), c + V((0, .07, .075)), c + V((0, -.07, .085)), c + V((0, -.07, -.02))], .05, 4), .016, STEEL, 8)
        b.plate(c + V((0, 0, .001)), .07, .20, .006, .03, DARK, (0, -.16, .98), (0, 1, 0))


def side(b, s):
    # head lamp in its ring, turn signal and marker on the corner, blackout lamp on the left
    b.lathe([(.118, -.01), (.118, .020), (.106, .028), (.098, .024), (.094, .004)], (.475, 2.163, .905), (0, 1, 0), PAINT, 22, cap=False)
    b.lathe([(.096, .004), (.07, .022), (0, .030)], (.475, 2.163, .905), (0, 1, 0), GLASS, 22, cap=False)
    b.lathe([(.075, -.03), (.075, .014), (.064, .020), (.058, .004)], (.87, 2.128, .895), (0, 1, 0), DARK, 18, cap=False)
    b.lathe([(.060, .004), (.045, .024), (0, .032)], (.87, 2.128, .895), (0, 1, 0), LAMP, 18, cap=False)
    if s < 0:
        b.box((.735, 2.135, .885), (.090, .06, .085), DARK, .012)
        b.box((.735, 2.168, .892), (.060, .006, .028), GLASS)
        b.box((.735, 2.172, .915), (.080, .035, .010), DARK, .003)
    b.box((W + .006, 1.97, .965), (.014, .09, .04), LAMP, .004)
    # bonnet latch on the wing, the seam behind it
    b.box((W + .008, 1.02, 1.04), (.028, .045, .15), RUBBER, .008, rot('X', -16))
    b.box((W + .006, 1.045, 1.12), (.020, .07, .03), STEEL, .005)
    # step under the door with its cut-outs, hinge pins
    b.span((W - .02, .70, .418), (W + .012, -.98, .600), PAINT, .008)
    for y in (.56, .34, .14, -.62, -.78, -.92):
        b.plate((W + .0125, y, .512), .055, .115, .004, .024, DARK, (1, 0, 0), (0, 0, 1))
    # canvas door on its tube frame: X-pressed lower half, soft window over it
    y0, y1 = YF - .025, YB + .035
    ym = (y0 + y1) / 2
    b.plate((W + .001, ym, .905), y0 - y1, .575, .026, .055, PAINT, (1, 0, 0), (0, 0, 1))
    for a, c in (((y0 - .07, .68), (y1 + .07, 1.13)), ((y1 + .07, .68), (y0 - .07, 1.13))):
        b.pipe([(W + .026, a[0], a[1]), (W + .026, c[0], c[1])], .013, PAINT, 6)
    b.box((W + .032, ym, .905), (.014, .14, .12), PAINT, .005)
    b.box((W + .036, y1 + .10, 1.02), (.022, .085, .14), DARK, .008)
    b.box((W + .050, y1 + .10, 1.00), (.016, .030, .09), STEEL, .005)
    for z in (.76, 1.08):
        b.box((W + .018, y0 + .025, z), (.045, .075, .070), PAINT, .008)
        b.cyl((W + .040, y0 + .012, z - .045), (W + .040, y0 + .012, z + .045), .014, STEEL, 8)
    # mirror on its arm
    c = V((W + .245, YF + .02, 1.42))
    b.pipe(round_path([V((W - .06, YF + .05, 1.24)), V((W + .11, YF + .03, 1.27)), c + V((-.02, .01, -.10))], .05, 3), .011, DARK, 8)
    b.pipe([V((W - .08, YF + .035, 1.60)), c + V((-.02, .01, .10))], .008, DARK, 6)
    b.box(c, (.175, .035, .25), DARK, .012)
    b.box(c + V((0, -.0185, 0)), (.150, .004, .222), GLASS, 0)
    # body side aft: filler, corner lamp plate, tie-down slots, panel seam of the closed rear doorway
    b.plate((W + .001, -.60, .905), .70, .44, .012, .06, PAINT, (1, 0, 0), (0, 0, 1))
    if s < 0:
        b.lathe([(.075, -.01), (.075, .008), (.062, .016), (.030, .018), (.028, .030), (0, .032)], (W, -1.16, 1.06), (1, 0, 0), PAINT, 20, cap=False)
    b.plate((W + .001, -2.13, 1.05), .24, .15, .008, .03, PAINT, (1, 0, 0), (0, 0, 1))
    b.box((W + .005, -2.28, .86), (.012, .09, .04), LAMP, .004)
    # lip of the rear arch, mud flap
    pts = [V((W + .004, y, z)) for y, z in REAR_ARCH[1:]]
    b.pipe(pts, .012, PAINT, 6)
    b.span((.74, -2.22, .38), (1.06, -2.232, .75), RUBBER)


def front(b):
    # bumper: a plain channel with its two tow shackles and four holes
    b.span((-.62, 2.16, .555), (.62, 2.26, .725), PAINT, .012)
    for x in (-.40, -.14, .14, .40):
        b.plate((x, 2.261, .640), .055, .055, .004, .024, DARK, (0, 1, 0), (0, 0, 1))
    for s in (-1, 1):
        b.span((s * .30, 2.00, .57), (s * .46, 2.18, .71), DARK)
        us.shackle(b, (s * .52, 2.255, .66))
    # radiator's under tray
    b.loft([[(-.55, 2.05, .56), (.55, 2.05, .56), (.55, 2.10, .78), (-.55, 2.10, .78)], [(-.45, 1.2, .43), (.45, 1.2, .43), (.45, 1.2, .55), (-.45, 1.2, .55)]], DARK)


def cab(b):
    # scuttle, windscreen frame with a post in the middle, glass is in "Shut"
    b.span((-W + .02, YF - .02, SILL - .02), (W - .02, .90, 1.250), PAINT, .010)
    bot, top_ = W - .015, .945
    zb = 1.245

    def post(x0, x1, w=.045):
        b.loft([[(x0 - w / 2, YF, zb), (x0 + w / 2, YF, zb), (x0 + w / 2, YF + .045, zb), (x0 - w / 2, YF + .045, zb)], [(x1 - w / 2, YF - .03, ZT), (x1 + w / 2, YF - .03, ZT), (x1 + w / 2, YF + .015, ZT), (x1 - w / 2, YF + .015, ZT)]], PAINT)
    for s in (-1, 1):
        post(s * (bot - .022), s * (top_ - .022))
        # weather strip between the pillar and the door's frame
        b.loft([[(s * x, y, z) for x, y in ((x0, y0), (x1, y0 - .006), (x1, y0 + .016), (x0, y0 + .022))] for x0, x1, y0, z in ((bot - .02, W + .004, YF - .006, zb - .03), (top_ - .02, top_ + .012, YF - .040, ZT - .018))], CANVAS)
        b.span((s * (top_ - .055), YF - .03, ZT - .048), (s * (top_ + .016), YB + .03, ZT - .020), CANVAS)     # and along the roof
    post(0, 0, .055)
    b.box((0, YF - .008, ZT - .012), (2 * top_ - .02, .045, .060), PAINT, .008)
    b.box((0, YF + .022, zb + .020), (2 * bot - .05, .045, .050), PAINT, .008)
    for x in (-.52, .52):                                     # wipers hang from the top
        b.pipe([(x + .10, YF + .022, ZT - .01), (x + .07, YF + .038, ZT - .06), (x - .10, YF + .052, 1.50)], .006, DARK, 6)
        b.box((x - .10, YF + .050, 1.50), (.014, .010, .34), RUBBER, 0, rot('Y', -28))
        b.box((x + .10, YF + .012, ZT + .002), (.09, .05, .05), DARK, .010)
    # canvas roof: a shell with an inside of its own in "Open"
    b.loft([[(-top_ - .035, y, z - .085), (-top_ - .020, y, z - .030), (-top_ + .06, y, z), (0, y, z + .012), (top_ - .06, y, z), (top_ + .020, y, z - .030), (top_ + .035, y, z - .085), (top_ - .02, y, z - .055), (-top_ + .02, y, z - .055)] for y, z in ((YF + .035, ZT + .030), (YF - .12, ZT + .050), (.30, ZT + .055), (YB + .06, ZT + .050), (YB - .10, ZT + .035))], CANVAS)
    # rear curtain down to the bed, with its window; roll bar behind it
    b.loft([[(-x, y, z), (x, y, z), (x, y + .018, z), (-x, y + .018, z)] for x, y, z in ((W - .035, YB - .075, DECK - .02), (top_ + .012, YB - .095, ZT + .01))], CANVAS)
    b.plate((0, YB - .087, 1.52), .80, .30, .008, .04, GLASS, (0, -1, .03), (0, 0, 1))
    b.pipe([(-.42, YB - .092, 1.355), (.42, YB - .092, 1.355)], .010, CANVAS, 6)
    for s in (-1, 1):                                        # door frames: tube round the window opening
        def e(y, z):
            k = (z - SILL) / (ZT - SILL)
            return V((s * (W + .006 + (top_ + .012 - W) * k), y, z))
        o = [e(YF - .010, SILL + .01), e(YF - .040, ZT - .042), e(YB + .055, ZT - .042), e(YB + .055, SILL + .01)]
        b.pipe(round_path(o, .07, 4), .017, CANVAS, 8)
        b.pipe([o[0], o[-1]], .017, CANVAS, 8)
        # canvas between that frame and the curtain
        q = [e(YB + .06, SILL - .01), e(YB - .085, SILL - .01), e(YB - .09, ZT - .03), e(YB + .06, ZT - .03)]
        n = V((s, 0, .23)).normalized()
        b.loft([[p - n * .010 for p in q], [p + n * .006 for p in q]], CANVAS)
        b.bolts([e(YB - .02, z) + n * .006 for z in (1.28, 1.45, 1.62)], n, .012, .006, STEEL)
    # raised air intake of the heater and the deep-water snorkel's cap by the right corner of the screen
    b.lathe([(.105, -.02), (.105, .060), (.125, .066), (.125, .095), (.10, .108), (0, .112)], (.80, .86, 1.225), (0, 0, 1), DARK, 22, cap=False)


def bed(b):
    zf = .845
    # inside of the bed: lining, wheel boxes, ribbed floor
    y0, y1 = YB - .10, -2.31
    b.span((-.72, y0 + .025, .84), (.72, y0 - .015, DECK), PAINT)
    for s in (-1, 1):
        b.span((s * .715, y0, .84), (s * .722, y1, DECK), PAINT)
        b.span((s * .70, y0, DECK - .006), (s * (W - .002), y1, DECK + .010), PAINT, .004)
    for k in range(9):
        b.pipe([(-.60 + k * .15, y0 - .06, zf), (-.60 + k * .15, y1 + .06, zf)], .014, PAINT, 6)
    # troop seats: slatted benches along the sides on folding legs, slatted backs
    for s in (-1, 1):
        for k in range(4):
            b.span((s * (.55 + k * .098), y0 - .10, 1.245), (s * (.63 + k * .098), y1 + .10, 1.270), WOOD, .004)
        for y in (y0 - .24, -1.25, y1 + .24):
            b.box((s * .735, y, 1.225), (.40, .045, .035), STEEL, .005)
            b.pipe([(s * .575, y, 1.215), (s * .60, y, .855)], .013, STEEL, 8)
            b.pipe([(s * .92, y, 1.195), (s * .92, y, 1.235)], .016, STEEL, 8)
            b.pipe([(s * 1.005, y, DECK - .02), (s * 1.045, y, 1.69)], .017, STEEL, 8)
            b.box((s * 1.005, y, DECK + .02), (.05, .06, .04), PAINT, .006)
        for z, x in ((1.42, 1.006), (1.54, 1.016), (1.66, 1.026)):
            b.box((s * x, (y0 + y1) / 2, z), (.022, y0 - y1 - .20, .075), WOOD, .004, rot('Y', s * 5))


def rear(b):
    y = -2.36
    # tail gate between the corner posts, its latches and hinges, lamps, bumper with shackles and pintle
    b.span((-.725, y + .045, .82), (.725, y, 1.165), PAINT, .010)
    b.plate((0, y, 1.0), 1.02, .22, .012, .045, PAINT, (0, -1, 0))
    for s in (-1, 1):
        b.box((s * .40, y - .010, .815), (.12, .03, .07), PAINT, .008)
        b.cyl((s * .40 - .055, y - .024, .80), (s * .40 + .055, y - .024, .80), .014, STEEL, 8)
        b.box((s * .70, y - .012, 1.12), (.09, .025, .055), STEEL, .006)
        b.pipe([(s * .69, y - .022, 1.10), (s * .73, y - .045, .96), (s * .77, y - .012, 1.06)], .007, STEEL, 6)
        b.lathe([(.088, -.005), (.088, .012), (.075, .018), (.070, .006)], (s * .90, y, .975), (0, -1, 0), DARK, 20, cap=False)
        b.lathe([(.072, .006), (0, .008)], (s * .90, y, .975), (0, -1, 0), DARK, 20, cap=False)
        b.lathe([(.036, .006), (.030, .020), (0, .026)], (s * .90, y, 1.005), (0, -1, 0), LAMP, 14, cap=False)
        b.box((s * .90, y - .014, .945), (.075, .014, .024), LAMP, .003)
        us.shackle_back = None
        c = V((s * .47, y - .085, .655))
        b.box(c, (.05, .08, .11), PAINT, .010)
        b.pipe(round_path([c + V((-.05, -.03, .02)), c + V((-.06, -.045, -.13)), c + V((.06, -.045, -.13)), c + V((.05, -.03, .02))], .05, 4), .016, STEEL, 8)
        b.cyl(c + V((-.07, -.03, .02)), c + V((.07, -.03, .02)), .014, STEEL, 8)
        b.span((s * .32, -2.12, .56), (s * .42, y - .02, .70), DARK)
        for x in (.80, .99):
            b.plate((s * x, y - .066, .655), .12, .05, .004, .015, DARK, (0, -1, 0))
    b.span((-1.06, y + .02, .575), (1.06, y - .065, .735), PAINT, .012)
    b.span((-1.02, y + .10, .70), (1.02, y - .02, .76), PAINT)
    b.box((0, y - .085, .655), (.20, .05, .13), PAINT, .010)
    b.pipe(round_path([V((0, y - .10, .64)), V((0, y - .19, .63)), V((0, y - .21, .70)), V((0, y - .13, .73))], .04, 4), .020, STEEL, 8)
    b.pipe([(-.98, -2.06, .56), (-.98, -2.06, .56 + .02)], .02, DARK, 6)
    # aerial on the left rear corner
    b.box((-.98, y - .035, 1.13), (.11, .09, .012), PAINT, .003)
    us.antenna(b, (-.98, y - .035, 1.136), 1.55)


def under(b):
    # chassis rails, engine and gearbox, half shafts and wishbones with their springs, exhaust
    for s in (-1, 1):
        b.span((s * .36, 2.05, .46), (s * .46, -2.25, .58), DARK)
    b.box((0, 1.45, .55), (.48, .95, .34), DARK, .04)
    b.box((0, .40, .50), (.36, 1.0, .24), DARK, .04)
    b.pipe([(0, -.05, .50), (0, -1.45, .52)], .035, DARK, 8)
    for y in AXLES:
        b.lathe([(0, -.17), (.09, -.15), (.13, -.05), (.13, .05), (.09, .15), (0, .17)], (0, y, .56), (0, 1, 0), DARK, 14)
        for s in (-1, 1):
            hub = V((s * .74, y, WZ))
            b.pipe([(s * .10, y, .57), (s * .72, y, WZ + .10)], .026, STEEL, 8)
            for d in (-.20, .20):
                b.pipe([(s * .40, y + d, .46), (s * .74, y + d * .15, WZ - .12)], .030, DARK, 8)
                b.pipe([(s * .44, y + d * .9, .70), (s * .74, y + d * .10, WZ + .19)], .022, DARK, 8)
            b.lathe([(.17, -.06), (.17, .02), (.10, .05), (0, .05)], hub, (s, 0, 0), DARK, 16)
            c0, c1 = V((s * .60, y, .43)), V((s * .54, y, .80))
            b.cyl(c0, c1, .030, STEEL, 10)
            n = 5
            for k in range(n):
                p = c0.lerp(c1, .30 + .14 * k)
                b.lathe([(.055, -.013), (.072, 0), (.055, .013)], p, c1 - c0, DARK, 14, cap=False)
    b.pipe(round_path([V((.40, .85, .48)), V((.52, .60, .42)), V((.52, -.95, .42)), V((.62, -1.12, .45)), V((.82, -1.18, .45))], .10, 4), .032, STEEL, 10)
    b.lathe([(.032, 0), (.09, .02), (.09, .50), (.032, .52)], (.52, .10, .42), (0, -1, 0), STEEL, 16)


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    # painted panes and the dark inside behind them; the player's own cab in their place
    z0, z1 = 1.262, ZT - .035
    for s in (-1, 1):
        def x(z):
            return 1.045 + (.920 - 1.045) * (z - 1.245) / (ZT - 1.245)
        shut.loft([[(s * .022, YF + .018 - dy - (z - 1.245) * .055, z) for z in (z0, z1)] + [(s * x(z), YF + .018 - dy - (z - 1.245) * .055, z) for z in (z1, z0)] for dy in ((.006, 0) if s > 0 else (0, .006))], GLASS)
        a = [(YF - .010, SILL), (YF - .038, ZT - .05), (YB + .055, ZT - .05), (YB + .055, SILL)]
        shut.loft([[(s * (W - .006 - d + (.945 + .012 - W) * (z - SILL) / (ZT - SILL)), y, z) for y, z in a] for d in ((.006, 0) if s > 0 else (0, .006))], GLASS)
    shut.loft([[(-w, YB - .05, z), (w, YB - .05, z), (w, YF - .10, z), (-w, YF - .10, z)] for w, z in ((.98, SILL - .03), (.86, ZT - .03))], DARK)
    cabin(open_, 1.034, YB - .065, YF + .035, .53, SILL, ZT - .028, .905, (.20, .24), (.185, .10, 48), (.52,), .33, CANVAS, CANVAS, CANVAS)
    # the hump of the engine and gearbox between the seats, as wide as a table
    open_.loft([[(-x, y0, z) for x, z in ((.27, .53), (.25, .90), (.20, .94))][::1] + [(x, y0, z) for x, z in ((.20, .94), (.25, .90), (.27, .53))] for y0 in (YB - .06, .56)], CANVAS)
    open_.box((.0, .22, .955), (.30, .34, .05), DARK, .012)                                           # radio
    for k in range(3):
        open_.cyl((-.08 + k * .08, .08, .975), (-.08 + k * .08, .08, .995), .016, STEEL, 10)
    return [(shut, None), (open_, None)]


def wheel(y=AXLES[0]):
    return tyre("Tyre", TX, y, WZ, R, .315, .56, 30, 26, -.045, .10, 8, False)


def parts():
    b = body()
    # the cab's hole through the body's top
    return [(b, None), (wheel(), None)] + openings()

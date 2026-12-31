"""The Ural-4320 6x6 army truck: the chassis and cab every Ural here shares, and the cargo truck.
From the US Army drawing of the Ural-375 family (public domain) and photographs. 7.37 m long,
2.50 m wide, 2.68 m to the cab roof, wheels at 3.525 m and 1.4 m apart, track 2.0 m, tyres
14.00-20 (1.26 m across).
"""
from kit import *

GREEN = (.082, .092, .042)
LOOK = dict(Paint=("paint", GREEN, .68, 0), Gun=("dusty", (.030, .031, .030), .6, .3), Lamp=("clean", (.35, .33, .28), .25, .1), Canvas=("dusty", (.105, .100, .062), .95, 0))
NAME, SIZE = "ural", 2048
DECALS = [("ural_number.png", .97, 1.30, .62, .13, .85)]
NUMBER = "48-17 CA"
R, WZ, TX, TW = .625, .605, 1.0, .37
FRONT_Y, REAR = 2.24, (-1.285, -2.685)
MUZZLE = V((0, 0, 2.0))
GEAR = dict(wheels=dict(Tyre=[(FRONT_Y, WZ), (REAR[0], WZ), (REAR[1], WZ)]))
VIEW = 1.02
VIEWS = dict(eye=((-.56, .72, 2.26), (-.56, 1.7, 2.12), 80), eyed=((-.56, .72, 2.26), (-.30, 1.35, 1.72), 80), eyer=((-.56, .72, 2.26), (.7, 1.0, 2.0), 80), bench=((-.90, -1.6, 2.45), (.6, -3.6, 2.0), 85), benchf=((.90, -3.0, 2.45), (-.4, -.4, 2.1), 85), cab_l=((-3.6, 4.2, 2.8), (-.3, 1.2, 1.9), 40), tail=((-2.6, -6.4, 2.4), (0, -3.6, 1.6), 40))


def chassis(b, tail=-3.62):
    # two long frame rails with cross members, axles, springs, drive shafts
    for s in (-1, 1):
        b.span((s * .36, 3.42, .92), (s * .46, tail + .10, 1.12), DARK)
    for y in (3.0, 1.2, -.4, -1.98, tail + .2):
        b.span((-.38, y - .05, .95), (.38, y + .05, 1.09), DARK)
    for y in (FRONT_Y, *REAR):
        b.cyl((-.86, y, WZ), (.86, y, WZ), .085, DARK, 10)
        b.lathe([(.0, -.17), (.14, -.15), (.215, -.05), (.215, .05), (.14, .15), (0, .17)], (.0 if y < 0 else .10, y, WZ + .02), (1, 0, 0), DARK, 14)
        for s in (-1, 1):
            b.lathe([(.24, -.02), (.24, .05), (.12, .08), (0, .08)], (s * .74, y, WZ), (s, 0, 0), DARK, 14)
    b.pipe([(0, 1.0, .82), (.08, FRONT_Y - .18, .66)], .035, DARK, 6)
    b.pipe([(0, .6, .82), (0, REAR[0] + .18, .68)], .04, DARK, 6)
    b.pipe([(0, REAR[0] - .18, .68), (0, REAR[1] + .18, .68)], .035, DARK, 6)
    b.box((0, .80, .84), (.46, .40, .34), DARK, .04)
    for s in (-1, 1):
        # leaf springs: long ones in front, a rocking pair between the rear axles
        b.pipe([(s * .50, FRONT_Y + .72, .92), (s * .50, FRONT_Y + .30, .76), (s * .50, FRONT_Y, .72), (s * .50, FRONT_Y - .30, .76), (s * .50, FRONT_Y - .72, .92)], .042, DARK, 4)
        m = (REAR[0] + REAR[1]) / 2
        b.pipe([(s * .54, REAR[0] + .02, .70), (s * .54, m + .3, .86), (s * .54, m, .90), (s * .54, m - .3, .86), (s * .54, REAR[1] - .02, .70)], .055, DARK, 4)
        b.box((s * .54, m, .86), (.16, .22, .26), DARK, .02)
        # tail lamps, tow hooks, mud flaps
        b.box((s * .82, tail - .005, 1.13), (.05, .03, .26), DARK, 0)
        b.box((s * .82, tail - .02, .98), (.22, .07, .11), DARK, .01)
        b.box((s * .82, tail - .058, .98), (.17, .010, .07), GLASS)
    # bumper with hooks, winch rope guides
    b.hexa([(-1.10, 3.42, .80), (1.10, 3.42, .80), (1.06, 3.62, .80), (-1.06, 3.62, .80), (-1.10, 3.42, 1.03), (1.10, 3.42, 1.03), (1.06, 3.62, 1.03), (-1.06, 3.62, 1.03)], PAINT, .015)
    for s in (-1, 1):
        c = V((s * .46, 3.60, .92))
        b.pipe([c, c + V((0, .13, .01)), c + V((0, .16, .09)), c + V((0, .06, .11))], .024, STEEL, 6)
    b.box((0, tail - .06, .98), (.30, .16, .20), DARK, .02)
    b.pipe([(0, tail - .12, .98), (0, tail - .24, .98), (0, tail - .27, 1.04), (0, tail - .18, 1.08)], .028, STEEL, 6)


def nose(b):
    """Bonnet, flat front wings, radiator shell and lamps."""
    z0, z1 = 1.10, 1.80
    # bonnet: tapers forward, domed, its sides with a pressed louvre field
    def ring(y, w, z):
        return [(-w, y, z0), (-w, y, z - .14), (-w * .82, y, z - .02), (0, y, z + .025), (w * .82, y, z - .02), (w, y, z - .14), (w, y, z0)]
    b.loft([ring(3.22, .52, 1.70), ring(2.6, .56, 1.76), ring(1.72, .66, 1.82)], PAINT)
    b.box((0, 2.45, 1.80), (.05, 1.36, .02), PAINT)
    # radiator: frame and slats, the badge plate over them
    b.span((-.50, 3.20, 1.12), (.50, 3.262, 1.66), PAINT, .012)
    b.span((-.44, 3.255, 1.16), (.44, 3.266, 1.54), DARK)
    for k in range(9):
        x = -.40 + k * .10
        b.box((x, 3.272, 1.35), (.030, .018, .40), PAINT)
    b.box((0, 3.268, 1.60), (.34, .012, .05), STEEL)

    def wing(s):
        # flat wing with a wide lip, the wheel arch behind and in front
        b.loft([[(.50, y, z - .03), (1.24, y, z - .06), (1.24, y, z - .005), (1.20, y, z + .02), (.50, y, z + .02)] for y, z in ((3.36, 1.26), (3.14, 1.375), (2.90, 1.42), (1.72, 1.42), (1.50, 1.36), (1.34, 1.10), (1.30, .98))], PAINT)
        b.hexa([(.50, 3.20, 1.05), (1.10, 3.20, 1.05), (1.10, 3.34, 1.05), (.50, 3.34, 1.05), (.50, 3.16, 1.34), (1.16, 3.16, 1.34), (1.16, 3.35, 1.26), (.50, 3.35, 1.26)], PAINT, .01)
        head_lamp(b, (.80, 3.44, 1.27), .115, .14, False)
        for dx in (-.07, 0, .07):
            b.pipe([(.80 + dx, 3.33, 1.10), (.80 + dx, 3.50, 1.12), (.80 + dx, 3.50, 1.42), (.80 + dx, 3.36, 1.44)], .008, PAINT, 4)
        b.box((1.12, 3.33, 1.36), (.12, .08, .08), PAINT, .012)
        b.box((1.12, 3.373, 1.36), (.09, .008, .05), LAMP)
        b.span((.57, 2.45, 1.45), (.615, 1.86, 1.62), DARK)
        for k in range(5):
            b.box((.618 + k * .003, 2.36 - k * .10, 1.535), (.012, .05, .15), PAINT, 0, rot('Z', -28))
        b.span((.60, 1.74, .90), (.62, 2.9, 1.40), DARK)                # inner arch
    b.both(wing)
    # air filter stack on the right, exhaust below the left step
    b.cyl((.92, 1.58, 1.42), (.92, 1.58, 1.98), .075, PAINT, 12)
    b.lathe([(.075, 0), (.125, .02), (.125, .15), (.08, .19), (0, .20)], (.92, 1.58, 1.97), (0, 0, 1), PAINT, 14)
    b.pipe([(-.45, 1.6, .80), (-.62, 1.0, .72), (-.62, .2, .70), (-1.16, .0, .70)], .05, STEEL, 8)


CAB = dict(z0=1.12, z1=1.84, zr=2.62, yf=1.62, yb=.22, ys=1.46, W=1.17, T=1.10)     # yf, yb: fire and back wall; ys: top of the windscreen


def panes(shut):
    """The painted windows and the dark behind them, as seen from outside."""
    z1, zt, yf, yb, ys, W = CAB["z1"], CAB["zr"] - .15, CAB["yf"], CAB["yb"], CAB["ys"], CAB["W"]
    shut.span((-CAB["T"] + .06, yb + .10, z1 - .02), (CAB["T"] - .06, ys - .12, zt), DARK)

    def half(s):
        shut.hexa([(W - .034, yb + .12, z1), (W - .026, yb + .12, z1), (W - .026, yf - .05, z1), (W - .034, yf - .05, z1), (W - .034, yb + .12, zt), (W - .026, yb + .12, zt), (W - .026, ys - .03, zt), (W - .034, ys - .03, zt)], GLASS)
        shut.hexa([(.03, yf - .022, z1 + .03), (W - .07, yf - .022, z1 + .03), (W - .07, yf - .014, z1 + .03), (.03, yf - .014, z1 + .03), (.03, ys - .012, zt), (W - .07, ys - .012, zt), (W - .07, ys - .004, zt), (.03, ys - .004, zt)], GLASS)
    shut.both(half)


def openings(cargo=False):
    shut, open_ = Part("Shut"), Part("Open")
    panes(shut)
    c = CAB
    cabin(open_, c["W"] - .055, c["yb"] + .066, c["yf"] - .055, c["z0"] + .02, c["z1"] + .002, c["zr"] - .162, None, (.24, .26), (.22, .07, 42), (.56,), .40, None, INSIDE, INSIDE,
          ((-.13, .055), (.01, .045), (.13, .045)), 1.10, panes=((-.55, 2.14, .47, .25), (.55, 2.14, .47, .25)))
    return [(shut, None), (open_, None)]


def cab(b):
    """Three-man steel cab: split windscreen, doors, a round-cornered roof."""
    z0, z1, zr = CAB["z0"], CAB["z1"], CAB["zr"]
    yf, yb = CAB["yf"], CAB["yb"]
    ys = CAB["ys"]
    W, T = CAB["W"], CAB["T"]
    # tub up to the window sills, floor to sill, in one closed shell
    b.loft([[(-W, y0, z0), (W, y0, z0), (W, yb, z0), (-W, yb, z0)] if k == 0 else [(-W, y0, z), (W, y0, z), (W, yb, z), (-W, yb, z)] for k, (y0, z) in enumerate(((1.52, z0), (yf, 1.40), (yf + .02, z1)))], PAINT, cap=True)
    x, q = W - .055, (yb + yf) / 2
    cut(b, (0, q, z1), (0, 0, 1), 0, outline=[(-x, yb + .055 - q), (x, yb + .055 - q), (x, yf - .055 - q), (-x, yf - .055 - q)])
    # roof: rounded edges
    r = [(0, .0, W * .985, 0), (.05, .02, W, 0), (.12, .05, W * .985, 0), (.18, .12, W * .90, 0), (.20, .24, W * .72, 0)]
    b.loft([[(-w, ys + .10 - i, zr - .16 + h), (w, ys + .10 - i, zr - .16 + h), (w, yb - .03 + i, zr - .16 + h), (-w, yb - .03 + i, zr - .16 + h)] for h, i, w, _ in r], PAINT)
    b.lathe([(.13, 0), (.13, .03), (.09, .05), (0, .05)], (.45, .85, zr + .035), (0, 0, 1), PAINT, 14)
    zt = zr - .15

    def pil(x0, x1, y0, y1, yt0, yt1, xt=0.0):
        b.hexa([(x0, y1, z1), (x1, y1, z1), (x1, y0, z1), (x0, y0, z1), (x0 - xt, yt1, zt), (x1 - xt, yt1, zt), (x1 - xt, yt0, zt), (x0 - xt, yt0, zt)], PAINT)

    def half(s):
        b.span((W - .06, yb, z1), (W, yb + .12, zt), PAINT)                    # rear corner
        pil(W - .07, W - .003, yf + .015, yf - .06, ys + .035, ys - .04)                # windscreen pillar
        pil(W - .05, W, 1.16, 1.12, 1.16, 1.12)                                # quarter light's post
        # side glass and door lines
        for a, c in (((1.48, z0 + .06), (1.48, z1)), ((.42, z0 + .06), (.42, z1)), ((.42, z0 + .06), (1.48, z0 + .06))):
            b.pipe([(W + .001, a[0], a[1]), (W + .001, c[0], c[1])], .009, DARK, 4)
        b.plate((W, .95, 1.42), .74, .36, .012, .05, PAINT)
        b.box((W + .028, .56, 1.70), (.03, .15, .03), STEEL, .006)
        for z in (1.32, 1.68):
            b.cyl((W + .012, 1.50, z - .05), (W + .012, 1.50, z + .05), .018, PAINT, 6)
        # mirror on its arm, step below the door
        b.pipe([(W, 1.56, 1.86), (W + .22, 1.70, 1.96), (W + .22, 1.70, 2.34), (W, 1.52, 2.44)], .011, DARK, 5)
        b.box((W + .22, 1.69, 2.15), (.17, .035, .29), DARK, .012)
        b.span((W - .30, 1.24, .72), (W - .02, .62, .75), PAINT)
        for y in (1.20, .66):
            b.pipe([(W - .28, y, 1.12), (W - .06, y, .74)], .014, PAINT, 4)
        # windscreen half with its wiper
        b.pipe([(.55, yf + .02, z1 + .02), (.30, yf - .035, z1 + .32)], .007, DARK, 4)
    b.both(half)
    pil(-.03, .03, yf + .02, yf - .05, ys + .03, ys - .04)
    b.hexa([(-W, yf - .06, z1 - .01), (W, yf - .06, z1 - .01), (W, yf + .03, z1 - .01), (-W, yf + .03, z1 - .01), (-W, yf - .06, z1 + .035), (W, yf - .06, z1 + .035), (W, yf + .02, z1 + .035), (-W, yf + .02, z1 + .035)], PAINT)
    # back wall with its two small windows
    b.span((-W + .004, yb - .005, z1 - .02), (W - .004, yb + .06, zt), PAINT)
    for x in (-.55, .55):
        b.plate((x, yb - .004, 2.14), .52, .30, .010, .05, GLASS, (0, -1, 0))
    # marker lamps on the roof
    for x in (-.16, 0, .16):
        b.box((x, ys + .02, zr + .035), (.09, .06, .045), LAMP, .010)


def under(b):
    """Fuel tank, battery box and spare wheel between the cab and the rear axles."""
    b.lathe([(0, 0), (.27, 0), (.285, .015), (.285, .985), (.27, 1.0), (0, 1.0)], (.86, -.62, .84), (0, 1, 0), PAINT, 18, cap=False)
    for y in (-.42, .18):
        b.lathe([(.288, -.02), (.296, -.015), (.296, .015), (.288, .02)], (.86, y, .84), (0, 1, 0), STEEL, 18, cap=False)
    b.span((-.56, .16, .66), (-1.08, -.44, 1.02), PAINT, .015)
    b.lathe([(.12, 0), (.12, .60), (0, .60)], (-.80, -1.0, .80), (0, 1, 0), DARK, 12)


def spare(b, y, z=1.50, x=0.0):
    """The spare wheel standing across the frame behind the cab."""
    b.lathe([(R * .50, -.14), (R * .80, -.185), (R * .96, -.15), (R * .97, .15), (R * .80, .185), (R * .50, .14)], (x, y, z), (0, 1, 0), RUBBER, 24, cap=False)
    b.lathe([(R * .52, .13), (R * .44, .10), (R * .30, .16), (0, .17)], (x, y, z), (0, 1, 0), PAINT, 24, cap=False)
    b.lathe([(0, -.05), (R * .52, -.13)], (x, y, z), (0, 1, 0), PAINT, 24, cap=False)
    for k in range(24):
        a = math.tau * k / 24
        b.box((x + math.cos(a) * R * .965, y, z + math.sin(a) * R * .965), (.030, .28, .07), RUBBER, 0, rot('Y', -math.degrees(a)))


def cargo(b, shut, open_):
    """Wooden drop-side bed under a canvas tilt on hoops."""
    y0, y1, z, w = -.12, -4.02, 1.32, 1.235
    y1 = -3.72
    for s in (-1, 1):
        b.span((s * .42, y0, 1.12), (s * .50, y1, 1.24), WOOD)
    for k in range(6):
        y = y0 - .15 - k * (y0 - y1 - .3) / 5
        b.span((-w, y - .04, 1.22), (w, y + .04, 1.28), DARK)
    b.span((-w, y0, 1.28), (w, y1, z), WOOD)
    # sides of three planks in steel frames, up to the tilt
    zt = 1.98
    for s in (-1, 1):
        for k in range(3):
            b.span((s * (w - .035), y0, z + .015 + k * .215), (s * w, y1, z + .205 + k * .215), PAINT, .004)
        for k in range(6):
            y = y0 - .03 - k * (y0 - y1 - .06) / 5
            b.span((s * (w - .01), y - .035, 1.24), (s * (w + .022), y + .035, zt), PAINT)
        for k in range(3):
            b.box((s * (w + .025), -.9 - k * 1.05, 1.33), (.03, .16, .05), STEEL)
    b.span((-w, y0 - .0, z), (w, y0 + .035, zt), PAINT, .004)
    b.span((-w, y1 - .035, z), (w, y1, zt), PAINT, .004)
    for x in (-.8, 0, .8):
        b.span((x - .035, y1 - .05, 1.26), (x + .035, y1 - .03, zt), PAINT)
    # the tilt: taut over five hoops, a little slack between them
    rings = []
    n = 4
    for h in range(n * 3 + 1):
        y = y0 + .02 - (y0 - y1 + .04) * h / (n * 3)
        sag = 0 if h % 3 == 0 else .022
        prof = [(-w - .012, 1.90), (-w - .012 + sag * .8, 2.35), (-w + .02 + sag, 2.60), (-w + .16, 2.80 - sag), (-w * .45, 2.90 - sag * 1.4), (0, 2.93 - sag * 1.6)]
        prof += [(-x, zz) for x, zz in reversed(prof[:-1])]
        rings.append([(x, y, zz) for x, zz in prof])
    tilt(b, shut, open_, rings, 2.80, w, (.78, 1.18, 1.80, z))
    # its rear flap, lashed down, and the ropes along the side
    shut.plate((0, y1 - .032, 2.36), 1.30, .86, .012, .06, CANVAS, (0, -1, 0))
    for s in (-1, 1):
        for k in range(9):
            y = y0 - .2 - k * .40
            b.pipe([(s * (w + .008), y, 1.96), (s * (w + .026), y - .04, 1.80)], .006, DARK, 4)


def body(shut, open_):
    b = Part("Body")
    chassis(b)
    nose(b)
    cab(b)
    under(b)
    cargo(b, shut, open_)
    # mud flaps
    for s in (-1, 1):
        for y in (REAR[0] + .74, REAR[1] - .74):
            b.span((s * .82, y - .008, .62), (s * 1.18, y + .008, 1.24), RUBBER)
    return b


def wheel(y=REAR[0]):
    return tyre("Tyre", TX, y, WZ, R, TW, .50, 26, 20, -.055, .11, 10)


def parts():
    more = openings()
    return [(body(more[0][0], more[1][0]), None), (wheel(), None)] + more

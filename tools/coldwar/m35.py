"""M35A2 2 1/2-ton 6x6 cargo truck ("deuce and a half"), from a dimensioned drawing: 7.0 m long with
its winch, 2.44 m wide, front wheel 3.34 m ahead of the first rear axle, 1.22 m between the rear
ones, single tyres in front and pairs behind. The fuel truck (m49.py) shares the chassis and cab.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m35", 2048
R, WZ = .505, .495
FRONT_Y, REAR = 2.25, (-1.09, -2.28)
MUZZLE = V((0, 0, 2.0))
TEXTS = {}
SIGNS = {"m35_star.png": us.star}
DECALS = [("m35_star.png", .78, 1.50, .26, .26, .85)]
GEAR = dict(wheels=dict(Front=[(FRONT_Y, WZ)], Rear=[(y, WZ) for y in REAR]))
VIEW, VIEW_Z = .98, 1.25
VIEWS = dict(eye=((-.42, .84, 2.14), (-.42, 1.8, 2.0), 80), eyed=((-.42, .84, 2.14), (-.20, 1.35, 1.65), 80), eyer=((-.42, .84, 2.14), (.7, 1.0, 1.9), 80), bench=((-.90, -1.4, 2.35), (.6, -3.4, 1.9), 85), benchf=((.90, -2.8, 2.35), (-.4, -.2, 2.0), 85), tail=((-2.6, -6.2, 2.4), (0, -3.4, 1.6), 40), cab=((-3.2, 5.6, 2.9), (-.2, 1.8, 1.5), 44), under=((-3.0, 1.6, 1.5), (-.8, -.4, .7), 44), cab_r=((3.6, 3.4, 2.6), (.4, 1.3, 1.4), 46))


def chassis(b, tail=-3.62):
    for s in (-1, 1):
        b.span((s * .36, 3.50, .84), (s * .44, tail, 1.04), DARK)
    for y in (1.2, -.4, -1.68, tail + .15):
        b.span((-.38, y - .05, .87), (.38, y + .05, 1.01), DARK)
    for y in (FRONT_Y, *REAR):
        b.cyl((-.66, y, WZ), (.66, y, WZ), .070, DARK, 10)
        b.lathe([(0, -.16), (.12, -.14), (.175, -.05), (.175, .05), (.12, .14), (0, .16)], (-.16, y, WZ + .01), (0, 1, 0), DARK, 14)
        b.lathe([(.09, -.10), (.13, -.08), (.13, .06), (0, .08)], (-.16, y, WZ + .19), (0, 0, 1), DARK, 10)
    b.pipe([(0, .95, .78), (-.16, FRONT_Y - .16, .70)], .032, DARK, 6)
    b.pipe([(0, .45, .78), (-.16, REAR[0] + .16, .70)], .036, DARK, 6)
    b.pipe([(-.16, REAR[0] - .14, .70), (-.16, REAR[1] + .14, .70)], .032, DARK, 6)
    b.box((0, .70, .80), (.40, .46, .30), DARK, .03)                                  # transfer case
    b.box((0, 1.60, .86), (.40, .90, .34), DARK, .04)                                 # gearbox, sump
    m = sum(REAR) / 2
    for s in (-1, 1):
        b.pipe([(s * .48, FRONT_Y + .56, .82), (s * .48, FRONT_Y + .26, .66), (s * .48, FRONT_Y, .61), (s * .48, FRONT_Y - .28, .66), (s * .48, FRONT_Y - .58, .80)], .040, DARK, 4)
        b.box((s * .46, FRONT_Y + .58, .84), (.09, .12, .14), DARK)
        b.box((s * .46, FRONT_Y - .60, .82), (.09, .12, .14), DARK)
        b.pipe([(s * .50, REAR[0] + .02, .58), (s * .50, m + .26, .72), (s * .50, m, .76), (s * .50, m - .26, .72), (s * .50, REAR[1] - .02, .58)], .050, DARK, 4)
        b.box((s * .48, m, .74), (.15, .20, .24), DARK, .02)
        # rear flaps on brackets, tail lamps, shackles, bumperettes
        b.span((s * .66, tail + .52, .42), (s * 1.20, tail + .535, 1.10), RUBBER)
        b.span((s * .60, tail + .05, 1.00), (s * 1.06, tail + .09, 1.13), PAINT)
        b.lathe([(.050, 0), (.045, .012), (0, .018)], (s * .92, tail + .05, 1.065), (0, -1, 0), LAMP, 12, cap=False)
        b.box((s * .72, tail + .045, 1.065), (.10, .012, .05), GLASS)
        b.pipe([(s * .40, tail + .06, .90), (s * .40, tail - .12, .90), (s * .68, tail - .12, .90), (s * .68, tail + .07, .90), (s * .68, tail + .07, 1.03)], .030, PAINT, 6)
    b.box((0, tail - .06, .92), (.20, .16, .18), DARK, .02)
    b.pipe([(0, tail - .12, .92), (0, tail - .24, .92), (0, tail - .27, .98), (0, tail - .18, 1.02)], .026, STEEL, 6)
    # front bumper bent back at its ends, brush guard's shackles, winch between the frame horns
    b.loft([[(x, y, .86), (x, y + .05, .86), (x, y + .05, 1.11), (x, y, 1.11)] for x, y in ((-1.10, 3.42), (-.62, 3.60), (.62, 3.60), (1.10, 3.42))], PAINT)
    for s in (-1, 1):
        us.shackle(b, (s * .42, 3.62, 1.04))
        b.span((s * .36, 3.62, .88), (s * .48, 3.30, 1.10), PAINT)
        b.lathe([(.17, -.014), (.17, .014)], (s * .27, 3.36, 1.12), (1, 0, 0), PAINT, 16)
    b.cyl((-.27, 3.36, 1.12), (.27, 3.36, 1.12), .115, STEEL, 14)
    for k in range(9):
        b.lathe([(.113, -.024), (.124, -.010), (.124, .010), (.113, .024)], (-.22 + k * .055, 3.36, 1.12), (1, 0, 0), DARK, 12, cap=False)
    b.span((-.36, 3.24, .98), (.36, 3.48, 1.02), PAINT)


def nose(b):
    """Tapered bonnet, slatted grille with the lamps beside it, flat angular wings."""
    z0 = 1.10

    def ring(y, w, z):
        return [(-w, y, z0), (-w, y, z - .13), (-w * .93, y, z - .045), (-w * .70, y, z - .005), (0, y, z + .035), (w * .70, y, z - .005), (w * .93, y, z - .045), (w, y, z - .13), (w, y, z0)]
    b.loft([ring(3.10, .60, 1.66), ring(3.02, .64, 1.72), ring(1.80, .76, 1.82), ring(1.50, .80, 1.86)], PAINT)
    b.box((0, 2.42, 1.80), (.04, 1.2, .02), PAINT, 0, rot('X', -4.3))
    b.cyl((-.10, 2.40, 1.835), (.10, 2.40, 1.835), .02, STEEL, 6)
    # grille: a dark field behind upright bars
    b.span((-.60, 3.06, 1.02), (.60, 3.125, 1.66), PAINT, .010)
    b.span((-.33, 3.12, 1.24), (.33, 3.130, 1.60), DARK)
    for k in range(9):
        b.box((-.30 + k * .075, 3.140, 1.42), (.030, .028, .40), PAINT)
    b.span((-.36, 3.12, 1.21), (.36, 3.155, 1.24), PAINT)
    b.span((-.36, 3.12, 1.60), (.36, 3.155, 1.63), PAINT)

    def wing(s):
        b.lathe([(.105, 0), (.105, .035), (.095, .045), (.088, .018), (0, .030)], (.47, 3.12, 1.47), (0, 1, 0), GLASS, 16, cap=False)
        b.lathe([(.118, -.01), (.118, .040), (.100, .046), (.090, .015)], (.47, 3.12, 1.47), (0, 1, 0), PAINT, 16, cap=False)
        b.lathe([(.045, 0), (.045, .03), (0, .035)], (.47, 3.12, 1.27), (0, 1, 0), GLASS, 10, cap=False)
        # wing: level on top, sloping down fore and aft, with a rolled lip and a louvred skirt
        prof = [(3.02, 1.00), (3.00, 1.06), (2.74, 1.352), (1.80, 1.352), (1.56, 1.09), (1.50, .58)]
        b.loft([[(.56, y, z), (1.09, y, z - .05), (1.105, y, z - .02), (1.09, y, z + .012), (.56, y, z + .012)] for y, z in prof], PAINT)
        b.loft([[(.60, 3.0, 1.0), (.66, 3.0, 1.0), (.66, 1.5, 1.0), (.60, 1.5, 1.0)], [(.60, 2.7, 1.36), (.66, 2.7, 1.36), (.72, 1.8, 1.36), (.60, 1.8, 1.36)]], PAINT)
        for k in range(8):
            b.box((.71 + .006 * k, 2.62 - k * .085, 1.52), (.012, .018, .13), DARK)
        # blackout marker lamp on the wing with its guard, turn signal
        b.box((.88, 2.70, 1.40), (.13, .10, .09), PAINT, .012)
        b.lathe([(.034, 0), (.030, .010), (0, .014)], (.88, 2.75, 1.40), (0, 1, 0), LAMP, 10, cap=False)
        b.pipe([(.79, 2.72, 1.36), (.79, 2.78, 1.48), (.97, 2.78, 1.48), (.97, 2.72, 1.36)], .010, PAINT, 4)
        # running board, steps
        b.span((.80, 1.52, .575), (1.09, .46, .61), PAINT, .006)
        b.span((.78, 1.50, .60), (.82, .48, 1.08), DARK)
    b.both(wing)
    b.span((.83, 1.36, .61), (1.07, .72, .98), PAINT, .012)                       # battery box, right
    b.lathe([(0, 0), (.16, .015), (.18, .04), (.18, .72), (.16, .745), (0, .76)], (-.93, .56, .82), (0, 1, 0), PAINT, 16, cap=False)
    # air cleaner's mushroom right of the bonnet; the A2's exhaust stack behind it
    b.cyl((.86, 1.98, 1.36), (.86, 1.98, 1.74), .055, PAINT, 12)
    b.lathe([(.055, 0), (.13, .02), (.13, .13), (.09, .17), (0, .18)], (.86, 1.98, 1.72), (0, 0, 1), PAINT, 16)
    b.pipe([(.78, 1.70, 1.20), (.99, 1.64, 1.22), (.99, 1.62, 1.50)], .040, STEEL, 8)
    b.cyl((.99, 1.62, 1.44), (.99, 1.62, 2.28), .062, STEEL, 12)
    b.pipe([(.99, 1.62, 2.26), (.99, 1.62, 2.46), (1.02, 1.54, 2.52)], .036, STEEL, 8)


CAB = dict(W=.86, z0=1.04, zs=1.86, zt=2.38, yw=1.46, yb=.46)


def panes(shut):
    W, zs, zt, yw, yb = (CAB[k] for k in ("W", "zs", "zt", "yw", "yb"))
    shut.span((-W + .07, yb + .06, zs - .03), (W - .07, yw - .16, zt - .02), DARK)

    def half(s):
        shut.span((W - .03, .59, zs), (W - .022, 1.43, zt - .03), GLASS)
        shut.span((.02, yw + .010, zs + .06), (W - .05, yw + .020, zt - .03), GLASS)
    shut.both(half)


def openings():
    shut, open_ = Part("Shut"), Part("Open")
    panes(shut)
    cabin(open_, CAB["W"] - .05, .564, CAB["yw"] + .03, CAB["z0"] + .02, CAB["zs"] - .018, CAB["zt"] - .005, None, (.20, .26), (.20, .05, 40), (.42,), .40, CANVAS, CANVAS, INSIDE, depth=.36, panes=((0, 2.14, .58, .26),))
    return [(shut, None), (open_, None)]


def cab(b, top=True):
    """Open cab with metal doors, a flat split windscreen and a canvas top."""
    W, z0, zs, zt = (CAB[k] for k in ("W", "z0", "zs", "zt"))
    yw, yb = CAB["yw"], CAB["yb"]
    b.loft([[(-W, yb, z), (W, yb, z), (W, 1.52, z), (-W, 1.52, z)] for z in (z0, zs - .02)], PAINT)
    x, q = W - .05, (.55 + yw) / 2
    cut(b, (0, q, zs - .02), (0, 0, 1), 0, low=.03, high=.03, outline=[(-x, .55 - q), (x, .55 - q), (x, yw + .03 - q), (-x, yw + .03 - q)])

    def half(s):
        # door: panel, window frame, glass, handle, hinges
        b.plate((W, 1.00, 1.455), .86, .74, .014, .05, PAINT)
        for y in (.565, 1.445):
            b.span((W - .043, y - .018, zs - .02), (W + .002, y + .018, zt - .004), PAINT)
        b.span((W - .045, .55, zt - .045), (W + .004, 1.46, zt), PAINT)
        b.span((W - .045, .55, zs - .03), (W + .004, 1.46, zs + .015), PAINT)
        b.span((W - .041, 1.17, zs - .01), (W - .002, 1.19, zt - .02), PAINT)
        b.box((W + .028, .66, 1.74), (.028, .13, .028), STEEL, .006)
        for z in (1.24, 1.70):
            b.cyl((W + .012, 1.44, z - .045), (W + .012, 1.44, z + .045), .016, PAINT, 6)
        # windscreen half, hinged frame, wiper
        b.span((.0, yw + .005, zs + .02), (W - .02, yw + .035, zs + .065), PAINT)
        b.span((.0, yw + .005, zt - .035), (W - .02, yw + .035, zt + .005), PAINT)
        b.span((W - .06, yw + .007, zs + .03), (W - .017, yw + .033, zt - .005), PAINT)
        b.span((.0, yw + .007, zs + .03), (.022, yw + .033, zt - .005), PAINT)
        b.pipe([(.40, yw + .045, zt - .02), (.26, yw + .030, zt - .30)], .007, DARK, 4)
        b.box((W - .02, yw + .03, zs + .05), (.05, .06, .10), PAINT, .010)
        # mirror
        b.pipe([(W - .02, yw + .03, zs + .12), (W + .30, yw + .10, zs + .30), (W + .28, yw + .10, zs + .06), (W, yw, zs - .12)], .010, DARK, 5)
        b.lathe([(.085, 0), (.080, .02), (0, .03)], (W + .29, yw + .10, zs + .20), (0, 1, 0), DARK, 14)
    b.both(half)
    b.span((-W + .02, yw - .02, zs - .03), (W - .02, yw + .045, zs + .025), PAINT)
    # canvas: rises to a bow over the seats, falls to the back, sides hang behind the doors
    if top:
        prof = [(yw + .05, zt + .0, zt + .06), (yw - .10, zt, zt + .085), (.78, zt, zt + .20), (.62, zt, zt + .215), (yb + .02, zt, zt + .13), (yb - .06, zt - .02, zt + .05)]
        b.loft([[(-W - .012, y, a), (-W - .005, y, z - .05), (-W * .86, y, z - .005), (0, y, z + .02), (W * .86, y, z - .005), (W + .005, y, z - .05), (W + .012, y, a)] for y, a, z in prof], CANVAS, True)
    b.loft([[(-W - .008, yb - .054, z), (W + .008, yb - .054, z), (W + .008, .56, z), (-W - .008, .56, z)] for z in (zs - .06, zt + .02)], CANVAS)
    b.plate((0, yb - .062, 2.14), .62, .30, .010, .05, GLASS, (0, -1, 0))


def under(b):
    """Fuel tank right behind the cab, spare wheel opposite, air bottles."""
    b.lathe([(0, 0), (.23, 0), (.25, .015), (.25, .785), (.23, .80), (0, .80)], (.80, -.42, .80), (0, 1, 0), PAINT, 18, cap=False)
    for y in (-.22, .18):
        b.lathe([(.253, -.02), (.260, -.015), (.260, .015), (.253, .02)], (.80, y, .80), (0, 1, 0), STEEL, 18, cap=False)
    b.span((.36, -.35, .98), (.80, .30, 1.04), DARK)
    c = (-.84, -.10, .66)                                                    # the spare lies under the bed
    b.lathe([(.27, .10), (.40, .125), (.49, .10), (.50, 0), (.49, -.10), (.40, -.125), (.27, -.10)][::-1] + [(.285, .04)], c, (0, 0, 1), RUBBER, 22, cap=False)
    b.lathe([(.28, .09), (.22, .04), (.08, .05), (0, .05)], c, (0, 0, 1), PAINT, 18, cap=False)
    b.lathe([(.28, .09), (.22, .04), (.08, .05), (0, .05)], c, (0, 0, -1), PAINT, 18, cap=False)
    for y in (-.35, .20):
        b.span((-1.10, y - .03, .78), (-.36, y + .03, .84), DARK)
        b.span((-.86, y - .02, .70), (-.82, y + .02, .84), DARK)
    b.lathe([(.10, 0), (.10, .56), (0, .56)], (-.52, -.78, .80), (0, 1, 0), DARK, 12)


def bed(b, shut, open_):
    y0, y1, zf, w = .30, -3.55, 1.33, 1.215
    for s in (-1, 1):
        b.span((s * .36, y0 - .02, 1.04), (s * .45, y1 + .05, 1.20), PAINT)
        # tapering outriggers, the bed's side rail, lamps at its corners
        for y in (y0 - .10, -.42, -1.09, -1.68, -2.28, -2.90, y1 + .08):
            b.hexa([(s * .81 - .39, y - .025, 1.12), (s * .81 + .39, y - .025, 1.22), (s * .81 + .39, y + .025, 1.22), (s * .81 - .39, y + .025, 1.12),
                    (s * .81 - .39, y - .025, 1.27), (s * .81 + .39, y - .025, 1.27), (s * .81 + .39, y + .025, 1.27), (s * .81 - .39, y + .025, 1.27)] if s > 0 else
                   [(s * .81 - .39, y - .025, 1.22), (s * .81 + .39, y - .025, 1.12), (s * .81 + .39, y + .025, 1.12), (s * .81 - .39, y + .025, 1.22),
                    (s * .81 - .39, y - .025, 1.27), (s * .81 + .39, y - .025, 1.27), (s * .81 + .39, y + .025, 1.27), (s * .81 - .39, y + .025, 1.27)], DARK)
        # pressed steel side with its upper rail and stake pockets
        b.span((s * (w - .03), y0, zf - .06), (s * w, y1, zf + .37), PAINT)
        b.span((s * (w - .035), y0 + .02, zf + .34), (s * (w + .03), y1 - .02, zf + .40), PAINT, .008)
        b.span((s * (w - .035), y0 + .02, zf - .07), (s * (w + .025), y1 - .02, zf - .01), PAINT, .008)
        n = 5
        for k in range(n):
            y = y0 - .07 - k * (y0 - y1 - .14) / (n - 1)
            b.span((s * (w - .005), y - .05, zf - .04), (s * (w + .024), y + .05, zf + .36), PAINT)
            b.span((s * (w - .025), y - .035, zf + .36), (s * (w + .012), y + .035, 2.28), WOOD)
            if k < n - 1:
                b.pipe([(s * (w - .004), y - .20, zf + .07), (s * (w + .034), y - .20, zf + .05), (s * (w + .034), y - .20, zf + .02), (s * (w - .004), y - .20, zf + .0)], .008, STEEL, 4)
        for k in range(5):                                                    # troop-seat slats
            z = zf + .47 + k * .092
            b.span((s * (w - .045), y0 - .03, z), (s * (w - .022), y1 + .03, z + .068), WOOD)
        b.box((s * (w + .034), y0 - .30, zf - .04), (.012, .09, .05), LAMP)
    b.span((-w + .02, y0 + .01, zf - .05), (w - .02, y1 - .01, zf), PAINT)
    b.span((-w, y0 + .03, zf - .06), (w, y0, 2.28), PAINT, .004)
    for x in (-.8, -.27, .27, .8):
        b.span((x - .03, y0 + .055, zf - .04), (x + .03, y0 + .028, 2.27), PAINT)
    # tailgate with ribs, chains and hooks
    b.span((-w + .01, y1 - .03, zf + .0), (w - .01, y1, zf + .37), PAINT, .004)
    for x in (-.95, -.48, 0, .48, .95):
        b.span((x - .035, y1 - .055, zf - .03), (x + .035, y1 - .028, zf + .36), PAINT)
    for s in (-1, 1):
        b.pipe([(s * 1.05, y1 - .04, zf + .36), (s * 1.15, y1 - .055, zf + .12), (s * 1.19, y1 - .03, zf + .30)], .010, STEEL, 4)
        b.pipe([(s * .82, y1 - .02, zf + .30), (s * .82, y1 - .16, zf + .30), (s * .58, y1 - .16, zf + .30), (s * .58, y1 - .02, zf + .30)], .012, STEEL, 5)       # step loops
    # tarpaulin over the bows
    rings = []
    n = 4
    for h in range(n * 3 + 1):
        y = y0 + .045 - (y0 - y1 + .09) * h / (n * 3)
        sag = 0 if h % 3 == 0 else .020
        prof = [(-w - .024, 2.14), (-w - .020 + sag * .8, 2.45), (-w + .015 + sag, 2.60), (-w + .11, 2.70 - sag), (-w * .5, 2.75 - sag * 1.4), (0, 2.77 - sag * 1.6)]
        prof += [(-x, z) for x, z in reversed(prof[:-1])]
        rings.append([(x, y, z) for x, z in prof])
    tilt(b, shut, open_, rings, 2.63, w, (.74, 1.14, 1.70, zf))
    shut.span((-w + .03, y1 - .012, zf + .38), (w - .03, y1 + .01, 2.20), CANVAS)           # rear curtain
    shut.plate((0, y1 - .046, 2.40), 1.1, .46, .012, .05, CANVAS, (0, -1, 0))
    for s in (-1, 1):
        for k in range(8):
            y = y0 - .25 - k * .46
            b.pipe([(s * (w + .022), y, 2.18), (s * (w + .030), y - .04, 1.76)], .006, DARK, 4)


def body(shut, open_):
    b = Part("Body")
    chassis(b)
    nose(b)
    cab(b)
    under(b)
    bed(b, shut, open_)
    return b


def front_wheel():
    return tyre("Front", .945, FRONT_Y, WZ, R, .24, .54, 26, 20, -.02, .13, 8)


def rear_wheel(y=REAR[0]):
    """A pair: the outer wheel is dished in, so the inner one is only a tyre behind it."""
    p = tyre("Rear", 1.060, y, WZ, R, .235, .54, 24, 18, -.11, .11, 8)
    x, h, r = .755, .1175, R
    p.lathe([(r * .54, -h * .8), (r * .80, -h), (r * .97, -h * .86), (r * .985, 0), (r * .97, h * .86), (r * .80, h), (r * .54, h * .8)], (x, y, WZ), (1, 0, 0), RUBBER, 24, cap=False)
    p.lathe([(0, -h * .4), (r * .54, -h * .8)], (x, y, WZ), (1, 0, 0), DARK, 16, cap=False)
    for k in range(18):
        a = math.tau * k / 18
        p.box((x, y + math.cos(a) * r * .975, WZ + math.sin(a) * r * .975), (.21, .05, .030), RUBBER, 0, rot('X', math.degrees(a) - 90))
    return p


def parts():
    more = openings()
    return [(body(more[0][0], more[1][0]), None), (front_wheel(), None), (rear_wheel(), None)] + more

"""M49A2C fuel truck: the M35A2 (m35.py) with a 4500 litre tank in three compartments, manholes along
the walkway on top, hose tubes on the running boards and the pump cupboard at the back.
"""
import m35
import us
from kit import *

NAME, SIZE = "m49", 2048
CAMO, SIGN, LOOK, GEAR, VIEW, VIEW_Z, MUZZLE = us.CAMO, (.42, .40, .30), us.LOOK, m35.GEAR, m35.VIEW, 1.15, m35.MUZZLE
TEXTS = {"m49_sign.png": "FLAMMABLE"}
SIGNS = {"m49_star.png": us.star}
DECALS = [("m49_sign.png", -1.35, 1.92, 1.30, .17, .9), ("m49_star.png", .78, 1.50, .26, .26, .85)]
Y0, Y1, ZC, A, B = .26, -2.72, 1.80, 1.02, .50


def oval(y, k=1.0, n=28, da=0.0):
    r = []
    for i in range(n):
        t = math.tau * i / n
        c, s = math.cos(t), math.sin(t)
        r.append((math.copysign(abs(c) ** .72, c) * (A * k + da), y, ZC + math.copysign(abs(s) ** .72, s) * (B * k + da)))
    return r


def tank(b):
    b.loft([oval(Y0 + .07, .60), oval(Y0 + .05, .86), oval(Y0, 1.0), oval(Y1, 1.0), oval(Y1 - .05, .86), oval(Y1 - .06, .6)], PAINT, True)
    for y in (Y0 - .05, Y0 - 1.03, Y1 + .99, Y1 + .05):
        b.loft([oval(y + .03, 1, da=.002), oval(y + .024, 1, da=.013), oval(y - .024, 1, da=.013), oval(y - .03, 1, da=.002)], PAINT, True)
    for y in (-.05, -.90, -1.70, -2.50):
        b.prism([(-.86, 1.48), (-.46, 1.00), (.46, 1.00), (.86, 1.48)], 'y', y - .05, y + .05, DARK)
    # walkway on top with raised edges, three manholes, breathers
    z = ZC + B
    b.span((-.44, Y0 - .06, z - .02), (.44, Y1 + .06, z + .022), STEEL)
    for s in (-1, 1):
        b.span((s * .43, Y0 - .05, z - .03), (s * .46, Y1 + .05, z + .10), PAINT)
    for y in (-.24, -1.23, -2.22):
        b.lathe([(.25, 0), (.25, .09), (.275, .10), (.275, .13), (.23, .15), (0, .16)], (0, y, z + .015), (0, 0, 1), PAINT, 18, cap=False)
        b.lathe([(.085, 0), (.085, .05), (.06, .065), (0, .065)], (.05, y + .04, z + .165), (0, 0, 1), PAINT, 12, cap=False)
        handle(b, (-.14, y - .10, z + .165), (.02, y - .13, z + .165), (0, 0, .045))
        for k in range(4):
            a = math.tau * (k + .5) / 4
            b.box((math.cos(a) * .275, y + math.sin(a) * .275, z + .11), (.05, .05, .07), STEEL)


def body():
    b = Part("Body")
    m35.chassis(b)
    m35.nose(b)
    m35.cab(b)
    m35.under(b)
    tank(b)
    for s in (-1, 1):
        b.span((s * .36, Y0 - .02, 1.04), (s * .45, -3.50, 1.14), PAINT)

    def side(s):
        # running board above the wheels with the long hose tube, brackets, splash guards
        b.span((.62, .24, 1.16), (1.20, -2.74, 1.19), PAINT, .004)
        b.span((1.175, .24, 1.10), (1.20, -2.74, 1.165), PAINT)
        b.cyl((1.055, .12, 1.285), (1.055, -2.66, 1.285), .090, PAINT, 12)
        b.lathe([(.089, -.03), (.098, -.028), (.098, .03), (0, .035)], (1.055, .12, 1.285), (0, 1, 0), PAINT, 12, cap=False)
        for y in (-.30, -1.25, -2.20):
            b.lathe([(.093, -.018), (.100, -.014), (.100, .014), (.093, .018)], (1.055, y, 1.285), (0, 1, 0), STEEL, 12, cap=False)
        for y in (.05, -.45, -1.68, -2.65):
            b.hexa([(.45, y - .025, 1.06), (1.16, y - .025, 1.13), (1.16, y + .025, 1.13), (.45, y + .025, 1.06), (.45, y - .025, 1.165), (1.16, y - .025, 1.165), (1.16, y + .025, 1.165), (.45, y + .025, 1.165)], DARK)
    b.both(side)
    # pump cupboard: roof lip, two doors, their latches, ladder to the walkway
    b.span((-1.10, Y1 - .02, 1.08), (1.10, -3.52, 2.24), PAINT, .020)
    b.span((-1.12, Y1 - .01, 2.225), (1.12, -3.55, 2.255), PAINT)
    for s in (-1, 1):
        b.plate((s * .54, -3.52, 1.66), 1.00, 1.00, .014, .04, PAINT, (0, -1, 0))
        handle(b, (s * .11, -3.534, 1.60), (s * .11, -3.534, 1.76), (0, -.04, 0), .010, STEEL)
        for z in (1.32, 1.98):
            b.box((s * 1.045, -3.530, z), (.05, .03, .11), STEEL)
        b.plate((s * 1.10, -3.12, 1.62), .62, .72, .012, .04, PAINT, (s, 0, 0))
        b.box((s * 1.118, -3.36, 1.62), (.02, .05, .10), STEEL)
        b.lathe([(0, 0), (.055, .01), (.055, .32), (.02, .38), (0, .39)], (s * 1.17, -2.86, 1.42), (0, 0, 1), DARK, 10, cap=False)      # extinguisher
        b.box((s * 1.13, -2.86, 1.58), (.08, .12, .04), STEEL)
    for x in (-.88, -.56):
        b.pipe([(x, -3.575, .72), (x, -3.575, 2.36), (x, -3.30, 2.40), (x, -3.24, 2.25)], .014, PAINT, 5)
    for k in range(6):
        b.pipe([(-.88, -3.575, .84 + k * .28), (-.56, -3.575, .84 + k * .28)], .011, PAINT, 5)
    # earthing cable reel and its chain
    b.lathe([(.10, -.09), (.10, .03), (0, .035)], (.30, -3.60, 1.20), (0, -1, 0), STEEL, 14, cap=False)
    b.pipe([(.45, -3.50, 1.0), (.46, -3.56, .45), (.46, -3.60, .02)], .009, STEEL, 4)
    return b


def parts():
    return [(body(), None), (m35.front_wheel(), None), (m35.rear_wheel(), None)] + m35.openings()

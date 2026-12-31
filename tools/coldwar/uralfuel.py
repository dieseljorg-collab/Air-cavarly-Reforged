"""Fuel truck on the Ural-375D (ural.py), after the ATZ-5-375: an oval 5000 litre tank with a pump
cupboard at the back and hose troughs along the sides. ОГНЕОПАСНО: "flammable".
"""
import ural
from kit import *

NAME, SIZE = "uralfuel", 2048
LOOK, GEAR, VIEW, MUZZLE = ural.LOOK, ural.GEAR, ural.VIEW, ural.MUZZLE
TEXTS = {"uralfuel_number.png": "61-08 CA", "uralfuel_sign.png": "ОГНЕОПАСНО"}
DECALS = [("uralfuel_number.png", .97, 1.30, .62, .13, .85), ("uralfuel_sign.png", -1.62, 2.10, 1.75, .21, .9)]
Y0, Y1, ZC, A, B = -.32, -3.02, 2.02, 1.12, .64          # the tank's ends, middle height, half axes


def oval(y, k=1.0, n=28, da=0.0):
    """A flattened oval ring, fuller in the corners than an ellipse."""
    r = []
    for i in range(n):
        t = math.tau * i / n
        c, s = math.cos(t), math.sin(t)
        r.append((math.copysign(abs(c) ** .8, c) * (A * k + da), y, ZC + math.copysign(abs(s) ** .8, s) * (B * k + da)))
    return r


def tank(b):
    # dished ends, then the barrel with its strengthening bands
    b.loft([oval(Y0 + .10, .55), oval(Y0 + .07, .82), oval(Y0, 1.0), oval(Y1, 1.0), oval(Y1 - .06, .84), oval(Y1 - .08, .6)], PAINT, True)
    for y in (Y0 - .06, Y0 - .98, Y1 + .98, Y1 + .06):
        b.loft([oval(y + .03, 1, da=.002), oval(y + .026, 1, da=.014), oval(y - .026, 1, da=.014), oval(y - .03, 1, da=.002)], PAINT, True)
    # saddles on the frame, walkway with a rail, filler neck, breather
    for y in (-.62, -1.67, -2.72):
        b.prism([(-.95, 1.60), (-.52, 1.10), (.52, 1.10), (.95, 1.60)], 'y', y - .05, y + .05, DARK)
    b.span((-.30, Y0 - .10, ZC + B + .004), (.30, Y1 + .10, ZC + B + .034), STEEL, .004)
    b.lathe([(.29, 0), (.29, .16), (.31, .17), (.31, .20), (.26, .23), (0, .24)], (0, -1.45, ZC + B + .02), (0, 0, 1), PAINT, 20, cap=False)
    b.bolts([(math.cos(k * math.tau / 8) * .285, -1.45 + math.sin(k * math.tau / 8) * .285, ZC + B + .22) for k in range(8)], (0, 0, 1), .02, .03, STEEL)
    handle(b, (-.10, -1.45, ZC + B + .255), (.10, -1.45, ZC + B + .255), (0, 0, .05))
    b.lathe([(.05, 0), (.05, .12), (.08, .13), (.08, .17), (0, .19)], (0, -2.25, ZC + B + .03), (0, 0, 1), PAINT, 12, cap=False)
    for s in (-1, 1):
        b.pipe([(s * .32, Y0 - .15, ZC + B), (s * .32, Y0 - .15, ZC + B + .14), (s * .32, Y1 + .15, ZC + B + .14), (s * .32, Y1 + .15, ZC + B)], .013, PAINT, 5)


def body():
    b = Part("Body")
    ural.chassis(b)
    ural.nose(b)
    ural.cab(b)
    ural.under(b)
    tank(b)

    def side(s):
        # hose trough with its lid and catches, on brackets below the tank
        b.span((.93, -.50, 1.20), (1.20, -2.95, 1.46), PAINT, .015)
        b.span((.925, -.49, 1.44), (1.205, -2.96, 1.465), PAINT)
        for y in (-.85, -1.70, -2.55):
            b.box((1.206, y, 1.42), (.02, .05, .09), STEEL)
            b.span((.48, y - .03, 1.12), (1.15, y + .03, 1.20), DARK)
        for y in (ural.REAR[0] + .74, ural.REAR[1] - .74):
            b.span((.82, y - .008, .62), (1.18, y + .008, 1.20), RUBBER)
        # extinguisher, red in life, in its clip on the cupboard
        b.lathe([(0, 0), (.055, .01), (.055, .34), (.02, .40), (0, .41)], (1.13, -3.42, 1.52), (0, 0, 1), DARK, 10, cap=False)
    b.both(side)
    # pump cupboard: two doors, louvres, ladder to the walkway
    b.span((-1.06, Y1 - .02, 1.14), (1.06, -3.70, 2.36), PAINT, .025)
    b.span((-1.08, Y1 - .01, 2.35), (1.08, -3.73, 2.385), PAINT, .008)
    for s in (-1, 1):
        b.plate((s * .52, -3.70, 1.76), .96, 1.04, .014, .04, PAINT, (0, -1, 0))
        handle(b, (s * .11, -3.714, 1.70), (s * .11, -3.714, 1.86), (0, -.04, 0), .010, STEEL)
        for z in (1.40, 2.12):
            b.box((s * .99, -3.712, z), (.05, .03, .10), STEEL)
        for k in range(4):
            b.box((s * .55, -3.716, 1.98 + k * .055), (.46, .018, .022), DARK, 0, rot('X', 25))
    for x in (.62, .92):
        b.pipe([(x, -3.76, 1.02), (x, -3.76, 2.42), (x, -3.45, 2.50)], .014, PAINT, 5)
    for k in range(5):
        b.pipe([(.62, -3.76, 1.16 + k * .27), (.92, -3.76, 1.16 + k * .27)], .011, PAINT, 5)
    # earthing chain
    b.pipe([(-.35, -3.60, 1.0), (-.36, -3.66, .45), (-.36, -3.70, .02)], .010, STEEL, 4)
    return b


def parts():
    return [(body(), None), (ural.wheel(), None)] + ural.openings()

"""Field stores that a helicopter brings: a pallet of ammunition boxes under a net of straps."""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "stores", 512
MUZZLE = V((0, 0, 1))
TEXTS = {}
DECALS = []
GEAR = {}
VIEW, VIEW_Z = .30, .6


def body():
    b = Part("Body")
    # pallet: three bearers, deck boards above and below
    for y in (-.55, 0, .55):
        b.box((0, y, .075), (1.10, .09, .09), WOOD)
    for k in range(6):
        b.box((-.46 + k * .184, 0, .132), (.13, 1.24, .022), WOOD)
    for x in (-.46, 0, .46):
        b.box((x, 0, .018), (.12, 1.24, .022), WOOD)
    # wooden ammunition boxes with their battens and rope handles, three layers
    z = .145
    for layer, n in ((0, 4), (1, 4), (2, 3)):
        for k in range(n):
            x = -.42 + k * .28 + (.14 if n == 3 else 0)
            c = V((x, 0, z + .115 + layer * .235))
            b.box(c, (.26, 1.10, .215), WOOD, .010)
            for y in (-.40, .40):
                b.box(c + V((0, y, 0)), (.272, .07, .228), WOOD)
            for s in (-1, 1):
                b.pipe([c + V((-.05, s * .55, .03)), c + V((-.04, s * .59, -.02)), c + V((.04, s * .59, -.02)), c + V((.05, s * .55, .03))], .010, CANVAS, 5)
                b.box(c + V((0, s * .553, .065)), (.10, .012, .035), DARK)
    # two steel cans on the free place of the top layer, lashed down with webbing
    top = z + .47
    for y in (-.36, -.12, .12):
        b.box((-.49, y, top + .09), (.14, .19, .18), PAINT, .012)
        handle(b, (-.49, y - .05, top + .18), (-.49, y + .05, top + .18), (0, 0, .025), .008)
    for y in (-.20, .20):
        h = [(-.572, .12), (-.578, .60), (-.44, .866), (.42, .866), (.575, .60), (.572, .12)]
        b.loft([[(x, y - .022, q), (x, y + .022, q), (x * .985, y + .022, q - .012), (x * .985, y - .022, q - .012)][::-1] for x, q in h], CANVAS)
    return b


def parts():
    return [(body(), None)]

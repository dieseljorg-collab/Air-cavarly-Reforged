"""A 500-gallon collapsible fuel drum ("blivet"): a black rubber barrel with steel ends that rolls,
hangs under a helicopter and feeds a filling point. 1.35 m across, 1.60 m long.
"""
import us
from kit import *
from us import CAMO, SIGN

LOOK = dict(us.LOOK)
NAME, SIZE = "bladder", 512
MUZZLE = V((0, 0, 1))
TEXTS = {}
DECALS = []
GEAR = {}
VIEW, VIEW_Z = .27, .7


def body():
    b = Part("Body")
    z, r = .635, .66
    # full of fuel, so it bulges and lies flat on the ground
    n = 28

    def ring(x, k, flat=1.0):
        out = []
        for i in range(n):
            a = math.tau * i / n
            y, h = math.cos(a) * r * k * 1.03, math.sin(a) * r * k
            out.append((x, y, max(.004 if k > .8 else .02, z + h * (.985 if h > 0 else 1))))
        return out
    prof = [(-.70, .42), (-.735, .60), (-.70, .80), (-.60, .93), (-.42, .99), (-.20, 1.0), (.20, 1.0), (.42, .99), (.60, .93), (.70, .80), (.735, .60), (.70, .42)]
    b.loft([ring(x, k) for x, k in prof], RUBBER, True)
    for x in (-.30, 0, .30):                                       # moulded bands
        b.loft([ring(x - .035, 1.0), ring(x - .025, 1.018), ring(x + .025, 1.018), ring(x + .035, 1.0)], RUBBER, True)
    for s in (-1, 1):
        # end plate, swivel, shackles for the sling, the filling valve on the right
        c = (s * .69, 0, z)
        b.lathe([(.31, -.02), (.31, .03), (.28, .05), (.13, .055), (.12, .10), (0, .10)], c, (s, 0, 0), PAINT, 22, cap=False)
        b.bolts([(s * .735, math.cos(k * math.tau / 10) * .245, z + math.sin(k * math.tau / 10) * .245) for k in range(10)], (s, 0, 0), .020, .020, STEEL)
        for d in (-1, 1):
            q = V((s * .76, d * .20, z))
            b.pipe([q + V((0, 0, -.05)), q + V((s * .07, 0, -.03)), q + V((s * .07, 0, .03)), q + V((0, 0, .05))], .016, STEEL, 6)
    b.lathe([(.05, 0), (.05, .06), (.07, .07), (.07, .13), (.04, .14), (0, .14)], (.78, 0, z), (1, 0, 0), STEEL, 14, cap=False)
    b.pipe([(.86, 0, z + .05), (.86, 0, z + .16), (.90, 0, z + .18)], .014, STEEL, 5)
    # two hoses coiled beside it
    pts = [(1.12 + math.cos(k * .5) * (.22 - k * .001), .05 + math.sin(k * .5) * (.22 - k * .001), .035 + k * .0022) for k in range(38)]
    b.pipe(pts, .030, DARK, 6)
    b.cyl(pts[-1], V(pts[-1]) + V((-.02, .16, .0)), .036, STEEL, 8)
    return b


def parts():
    return [(body(), None)]

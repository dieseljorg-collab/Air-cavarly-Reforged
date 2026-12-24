"""105 mm light howitzer M102 in its firing position. The whole gun turns on a round platform staked
to the ground under its front; the bow-shaped aluminium box trail runs on a roller at the back.
From the US Army's published figures: 5.18 m long, 1.96 m wide, 3.38 m barrel without a brake.
The "turret" is therefore everything but the platform.
"""
import us
from kit import *
from us import CAMO, LOOK, SIGN

NAME, SIZE = "m102", 1024
RING = V((0, .46, .10))
TRUNNION = V((0, -.42, .98))
MUZZLE = V((0, 2.42, .98))
SPOTS = {"Muzzle": MUZZLE}
TEXTS = {}
DECALS = []
GEAR = {}
VIEW, VIEW_Z = .56, .8
VIEWS = dict(near=((-2.0, -2.4, 1.9), (0, -.4, .8), 44))


def body():
    b = Part("Body")
    c = (0, RING.y, 0)
    b.lathe([(.52, 0), (.56, .02), (.55, .045), (.34, .06), (.22, .10), (.12, .13), (0, .13)], c, (0, 0, 1), PAINT, 28, cap=False)
    for k in range(8):                                          # stakes round its rim, ribs between
        a = math.tau * (k + .5) / 8
        d = V((math.cos(a), math.sin(a), 0))
        b.box(V(c) + d * .53 + V((0, 0, .055)), (.11, .09, .05), PAINT, .010, rot('Z', math.degrees(a)))
        b.cyl(V(c) + d * .55, V(c) + d * .60 + V((0, 0, .20)), .017, STEEL, 6)
        b.lathe([(.032, 0), (.032, .025), (0, .025)], V(c) + d * .60 + V((0, 0, .19)), (0, 0, 1), STEEL, 8, cap=False)
        b.box(V(c) + d * .36 + V((0, 0, .065)), (.26, .025, .035), PAINT, 0, rot('Z', math.degrees(a)))
    return b


def turret():
    t = Part("Turret", RING)
    # race over the platform and the front yoke it carries
    t.lathe([(.16, .105), (.24, .11), (.26, .18), (.20, .24), (0, .25)], (0, RING.y, 0), (0, 0, 1), PAINT, 22, cap=False)
    # the bow trail: two box arms from the yoke, out round the breech and together at the back
    half = [(.0, .60, .27, .20), (.24, .54, .30, .19), (.44, .24, .36, .18), (.50, -.42, .44, .18), (.47, -1.10, .46, .17), (.33, -1.82, .42, .16), (.13, -2.32, .36, .15), (0, -2.42, .35, .15)]

    def arm_(s):
        ring = []
        for i, (x, y, z, h) in enumerate(half):
            a = V(half[max(0, i - 1)][:2])
            c = V(half[min(len(half) - 1, i + 1)][:2])
            d = (c - a).normalized()
            n = V((d.y, -d.x)) * -1                            # outwards
            w = .062
            if i in (0, len(half) - 1):
                n = V((0, 1 if i == 0 else -1))
            o, q = V((x, y)) + n * w, V((x, y)) - n * w
            ring.append([(o.x, o.y, z - h / 2), (o.x, o.y, z + h / 2), (q.x, q.y, z + h / 2), (q.x, q.y, z - h / 2)])
        t.loft(ring, PAINT)
        # brackets that carry the trunnions, on top of the arms
        t.prism([(-.16, .50), (-.72, .52), (-.60, .84), (-.50, 1.05), (-.34, 1.05), (-.25, .84)], 'x', .40, .465, PAINT, .008)
        t.lathe([(.10, -.055), (.10, .06), (.07, .075), (0, .075)], (.425, TRUNNION.y, TRUNNION.z), (1, 0, 0), PAINT, 16)
        t.bolts([(.50, TRUNNION.y + math.cos(k * math.tau / 6) * .07, TRUNNION.z + math.sin(k * math.tau / 6) * .07) for k in range(6)], (1, 0, 0), .012, .012, STEEL)
        # equilibrator: a slanting spring tube from the yoke up to the cradle
        t.cyl((.25, .44, .34), (.215, .20, .74), .058, PAINT, 12)
        t.cyl((.215, .20, .74), (.20, .11, .88), .030, STEEL, 8)
        # suspension arm swung up, wheel off the ground
        t.cyl((.38, .16, .40), (.72, .16, .40), .050, PAINT, 10)
        t.hexa([(.66, .10, .35), (.73, .10, .35), (.73, .22, .35), (.66, .22, .35), (.66, -.16, .56), (.73, -.16, .56), (.73, -.02, .62), (.66, -.02, .62)], PAINT)
        t.cyl((.70, -.10, .585), (.80, -.10, .585), .05, PAINT, 8)
        handle(t, (.565, -.60, .50), (.565, -.90, .51), (.05, 0, .01), .011)
        handle(t, (.44, -1.62, .47), (.36, -1.90, .45), (.05, -.01, .01), .011)
    t.both(arm_)
    for s in (-1, 1):
        us.wheel(t, s, .875, -.10, .585, .36, .19)
    # the cross tube, the roller at the trail's end with its yoke, drawbar eye
    t.cyl((-.46, -1.02, .45), (.46, -1.02, .45), .045, PAINT, 10)
    t.cyl((-.44, .14, .37), (.44, .14, .37), .050, PAINT, 10)
    t.lathe([(0, -.24), (.17, -.235), (.20, -.21), (.20, .21), (.17, .235), (0, .24)], (0, -2.66, .20), (1, 0, 0), RUBBER, 18, cap=False)
    for s in (-1, 1):
        t.pipe([(s * .12, -2.40, .36), (s * .28, -2.50, .34), (s * .28, -2.66, .20)], .026, PAINT, 6)
        t.lathe([(.05, 0), (.05, .03), (0, .035)], (s * .262, -2.66, .20), (s, 0, 0), STEEL, 10, cap=False)
    t.box((0, -2.48, .47), (.10, .18, .10), PAINT, .015)
    t.lathe([(.075, -.022), (.075, .022), (.045, .022), (.045, -.022), (.075, -.022)], (0, -2.62, .50), (0, 0, 1), STEEL, 14, cap=False)
    # laying gear: gunner on the left with sight and traverse, assistant on the right with elevation
    t.box((-.50, -.60, .72), (.10, .20, .20), PAINT, .015)
    us.hand_wheel(t, (-.66, -.62, .76), .12)
    us.panoramic(t, (-.52, -.44, 1.05))
    t.box((.50, -.62, .70), (.10, .20, .18), PAINT, .015)
    us.hand_wheel(t, (.66, -.64, .74), .12, (-1, 0, 0))
    t.box((.54, -.40, 1.10), (.09, .16, .10), GUN, .012)
    t.cyl((.54, -.44, 1.13), (.54, -.58, 1.14), .020, GUN, 8)
    return t


def gun():
    g = Part("Gun", TRUNNION)
    z = TRUNNION.z
    # breech ring with its vertically sliding block, tube, no brake
    g.box((0, -1.02, z), (.27, .34, .29), GUN, .022)
    g.box((0, -1.02, z + .17), (.17, .15, .10), GUN, .012)
    g.lathe([(.080, -.01), (.078, .004), (0, .003)], (0, -1.19, z), (0, -1, 0), DARK, 14, cap=False)
    g.pipe([(.13, -1.04, z + .05), (.22, -1.08, z + .02), (.24, -1.16, z - .08)], .015, STEEL, 5)
    barrel(g, [(.110, -.86), (.105, -.55), (.096, -.30), (.092, .60), (.080, .64), (.070, 2.20), (.069, 2.34), (.078, 2.36), (.078, 2.42)], 0, z, PAINT, 18, .0525)
    # cradle: a long trough under the tube with the recoil cylinders in it, sleigh and yokes
    g.loft([[(-w, y, z - .10), (-w, y, z0), (-w * .7, y, z0 - .05), (w * .7, y, z0 - .05), (w, y, z0), (w, y, z - .10)][::-1] for y, w, z0 in ((-.98, .13, z - .24), (-.30, .15, z - .25), (.90, .13, z - .22), (1.42, .10, z - .19))], PAINT)
    for x in (-.055, .055):
        g.cyl((x, 1.40, z - .17), (x, 1.52, z - .17), .035, STEEL, 10)
    for y, r in ((-.20, .090), (.48, .090), (1.30, .072)):
        g.lathe([(r, -.035), (.125, -.03), (.125, .03), (r, .035)], (0, y, z), (0, 1, 0), PAINT, 18, cap=False)
        g.span((-.12, y - .03, z - .16), (.12, y + .03, z - .06), PAINT)
    g.cyl((-.40, TRUNNION.y, z - .0), (.40, TRUNNION.y, z), .052, STEEL, 10)
    g.box((0, TRUNNION.y, z - .10), (.36, .20, .18), PAINT, .015)
    # elevating arc under the cradle's left
    g.prism([(TRUNNION.y - .30, z - .22), (TRUNNION.y - .22, z - .40), (TRUNNION.y - .05, z - .47), (TRUNNION.y + .10, z - .42), (TRUNNION.y + .06, z - .22)], 'x', -.115, -.085, STEEL)
    return g


def parts():
    return [(body(), None), (turret(), None), (gun(), "Turret")]

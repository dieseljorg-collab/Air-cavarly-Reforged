"""Parts the MiG-21's full cockpit has and the MiG-23's can take over: turquoise paint, wire loops beside the switches, the
throttle with its thick cylinder of a grip, the gear lever with the red ring, the radar scope's hood, the KM-1M seat with its
two orange handles, the stick, the canopy's levers, the grey canopy jettison arm. use(D) comes first, with the layout's own
drawing frame (x aft, y up, s to starboard).
"""
import math

import kit
from geo import move, turn
from jet_parts import curve, flat, slab, stuffed  # noqa: F401
from kit import KINDS, LOOKS, MATS, SHELL, record
from soviet_parts import on_face

np = kit.np
MATS["Teal"] = ("body", (42, 92, 98), .6, 0, SHELL)
MATS["TealDark"] = ("body", (30, 64, 70), .66, 0, SHELL)
MATS["TealSide"] = ("body", (42, 92, 98), .97, 0, SHELL)
MATS["TealCap"] = ("body", (58, 118, 124), .45, 0, 0)
MATS["KM_Orange"] = ("body", (204, 104, 36), .5, 0, SHELL)
MATS["Canvas"] = ("body", (112, 112, 88), .92, 0, SHELL)
MATS["SeatGrey"] = ("body", (78, 92, 92), .95, 0, SHELL)
MATS["Wrap"] = ("body", (136, 132, 120), .8, 0, 0)
MATS["Brown"] = ("body", (92, 52, 38), .5, 0, 0)
MATS["Gun"] = ("body", (58, 60, 58), .45, .35, 0)
MATS["CapRed"] = ("body", (176, 26, 22), .42, 0, 0)

D = None


def use(frame):
    global D
    D = frame


# --- levers and handles -------------------------------------------------------------------------------------------------
def rod(r, a, b, n=10):
    """A ring of points round a line from a to b's start; for lofts along it."""
    return [(a + r * math.cos(k * math.tau / n), b + r * math.sin(k * math.tau / n)) for k in range(n)]


def throttle_mig(g, p, i, m):
    """The throttle: a wrapped cylinder that points at the pilot, on a crank out of a curved quadrant. x is forward."""
    w0, w1 = 8, 40                                            # the quadrant's sides, away from the pilot
    arc = [(-62 + 226 * k / 14, 14 + 34 * math.sin(math.pi * k / 14)) for k in range(15)]
    g.loft([[(x, w0, 0), (x, w1, 0), (x, w1, z - 2), (x, w1 - 2, z), (x, w0 + 2, z), (x, w0, z - 2)] for x, z in arc], "Teal", 30)
    g.loft([[(x, 22, z + .5), (x, 27, z + .5)] for x, z in arc[1:-1]], "Void", 0, (False, False), False)
    g.item = record(dict(i, kind="throttle"), p, m, (0, 0, 0), 30, travel=i["travel"], grab=[0, -22, 92])
    g.tube([(0, 24.5, 20), (0, 24.5, 62), (0, 22, 84), (0, 14, 92)], [5, 6, 9, 12], "Gun", 10)
    ring = lambda y, r, dz=0.0: [(r * math.cos(q * math.tau / 20), y, 92 + dz + r * math.sin(q * math.tau / 20)) for q in range(20)]       # noqa: E731
    g.loft([ring(24, 14), ring(21, 20), ring(4, 22), ring(0, 20)], "KnobBlack", 50)
    g.loft([ring(2, 19), ring(0, 20.4), ring(-58, 20.4), ring(-60, 19.4)], "Wrap", 50)
    g.loft([ring(-59, 20), ring(-60, 21.6), ring(-70, 21.6), ring(-72, 20), ring(-72, 17.5), ring(-66, 16.5)], "Gun", 40)
    g.lathe([(5, -75), (5, -66)], "Brown", (0, 0, 92), 14, axis="y", cap=(True, True))                      # the radio button in its end
    g.box((18, -46, 102), (9, 14, 7), "KnobBlack", 2)                                                        # the speed brakes' switch
    g.loft([[(x, y, 80 + z) for x, z in ((-22, -5), (-18, -9), (-16, -3), (-20, 2))] for y in (-10, -50)], "Gun", 20)


def gear_mig(g, p, i, m):
    """The gear lever: a flat arm out of its box, a red ring to take hold of."""
    for s in (-1, 1):
        g.prism([(s * 9 - 1.5, -30), (s * 9 + 1.5, -30), (s * 9 + 1.5, 30), (s * 9 - 1.5, 30)], 0, 16, "TealDark", bevel=.6)
    g.box((0, 0, .5), (15, 60, 1), "Void")
    g.item = record(i, p, m, (0, 0, -10), 26, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 54])
    g.box((0, 0, 14), (6, 13, 52), "Gun", 1.5)
    g.tube([(0, 15 * math.cos(q * math.tau / 20), 55 + 15 * math.sin(q * math.tau / 20)) for q in range(20)], 4.2, "RedPaint", 8, close=True)
    g.lathe([(11.5, -1.6), (11.5, 1.6)], "CapRed", (0, 0, 55), 18, axis="x", cap=(True, True)); g.lathe([(4, -3.2), (4, 3.2)], "Steel", (0, 0, 55), 10, axis="x", cap=(True, True))


def canopy_arm(g, p, i, m):
    """A lever of the canopy: a tapered arm with a thick round end, red brown."""
    g.lathe([(11, 0), (11, 5), (8, 8)], "TealDark", seg=18)
    g.item = record(i, p, m, (0, 0, 4), 24, deg=[-a for a in i["swing"]], ax="z", grab=[0, -32, 16])
    g.lathe([(7, 7), (7, 12), (5, 13)], "Steel", seg=12)
    sec = lambda y, w, z, h: [(-w, y, z), (w, y, z), (w, y, z + h * .7), (w * .6, y, z + h), (-w * .6, y, z + h), (-w, y, z + h * .7)]       # noqa: E731
    g.loft([sec(3, 4, 8, 6), sec(-18, 5, 9, 7), sec(-26, 7, 8, 11), sec(-40, 8, 8, 13), sec(-46, 5, 10, 8)], i.get("col", "Brown"), 50, flip=True)


def jettison_arm(g, p, i, m):
    """The grey arm along the starboard sill that throws the canopy off, a cylinder over it, its red name plate."""
    g.box((-4, 16, 6), (34, 20, 12), "SeatGrey", 2)
    g.item = record(i, p, m, (60, 6, 6), 40, slide_out=i["travel"], grab=[-50, 0, 14])
    g.loft([[(x, y - w, z), (x, y + w, z), (x, y + w * .7, z + 8), (x, y - w * .7, z + 8)] for x, y, w, z in ((70, 8, 9, 4), (20, 4, 8, 8), (-60, -4, 9, 12), (-120, -9, 8, 14), (-130, -10, 5, 15))], "SeatGrey", 30, flip=True)
    g.item = 0
    g.tube([(-10, 22, 14), (30, 22, 16), (128, 22, 16)], [13, 15, 15], "SeatGrey", 16); g.tube([(128, 22, 16), (134, 22, 16)], [16, 16], "RedPaint", 16); g.tube([(56, 22, 16), (61, 22, 16)], [16, 16], "Gun", 16)


def pull_knob(g, p, i, m):
    """A flat round red handle on a rod (АВАР ТОРМОЗ)."""
    g.lathe([(7, 0), (7, 5), (5, 7)], "Gun", seg=14)
    g.item = record(i, p, m, (0, 0, 0), 15, slide_out=i["travel"], grab=[0, 0, 14])
    g.tube([(0, 0, -20), (0, 0, 12)], 3, "Steel", 8); g.lathe([(8, 11), (12.5, 13), (13, 17), (11, 20), (.1, 21)], "RedPaint", seg=22)


def tag_handle(g, p, i, m):
    """A red plate on a rod, lying across (АВАР ШАССИ)."""
    g.item = record(i, p, m, (0, 0, 0), 20, slide_out=i["travel"], grab=[0, 0, 16])
    g.tube([(0, 0, -30), (0, 0, 10)], 3, "Steel", 8)
    g.prism([(-28, -9), (24, -9), (30, -3), (30, 5), (24, 9), (-28, 9), (-32, 5), (-32, -5)], 9, 17, "RedPaint", bevel=1.5); g.box((-2, 0, 17.1), (44, 8, .3), "White")


def steel_lever(g, p, i, m):
    """A short bright lever with a broad end, swung in the plane of the panel."""
    g.lathe([(8, 0), (8, 4), (6, 6)], "DarkSteel", seg=16)
    g.item = record(i, p, m, (0, 0, 4), 16, deg=[-a for a in i["swing"]], ax="z", grab=[0, -18, 10])
    g.loft([[(-w, y, z), (w, y, z), (w, y, z + 4), (-w, y, z + 4)] for y, w, z in ((6, 4, 5), (-8, 4, 6), (-20, 8, 7), (-30, 7, 7), (-33, 4, 7))], "Steel", 40, flip=True)


def flapper(g, p, i, m):
    """One of the three coloured levers of the oxygen: it lies flat and flips over."""
    w = 11
    g.box((0, 0, .6), (w * 2 + 3, 46, 1.2), "Void")
    g.item = record(i, p, m, (0, 0, 2), 15, deg=[-a for a in i["swing"]], ax="x", grab=[0, 16, 10])
    g.loft([[(-w, y, z), (w, y, z), (w, y, z + h), (-w, y, z + h)] for y, z, h in ((-6, 2, 6), (4, 3, 8), (20, 5, 8), (24, 6, 4))], i.get("col", "Ivory"), 40, flip=True)
    g.box((0, 12, 12.4), (w * 1.5, 2, .5), "White")


def plug(g, p, i, m):
    """A capped bolt of the emergency jettison: a red mushroom under a wire."""
    r = i["r"]
    g.lathe([(r + 2, 0), (r + 2, 4), (r, 6)], "Gun", seg=18)
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), r + 3, press=.004)
    g.lathe([(r * .8, 5), (r, 7), (r, 11), (r * .8, 14), (.1, 15)], "CapRed", seg=20)


KINDS.update(throttle_mig=throttle_mig, plug=plug)
LOOKS.update(gear_mig=gear_mig, canopy_arm=canopy_arm, jettison_arm=jettison_arm, pull_knob=pull_knob, tag_handle=tag_handle, steel_lever=steel_lever, flapper=flapper)


# --- what stands on the panels without moving ------------------------------------------------------------------------------
def dress(g, panels):
    """Wire loops, little lights, lamp collars, rivets and the screws in the boards' corners."""
    for p in panels:
        g.mx = kit.frame(p)
        for u, v in p.get("hoops", ()):
            g.tube([(u, -v - 9, 0), (u, -v - 10, 9), (u, -v - 5.5, 16), (u, -v, 18), (u, -v + 5.5, 16), (u, -v + 10, 9), (u, -v + 9, 0)], 1.25, "TealCap", 5, cap=False)
        for u, v in p.get("lights", ()):
            g.lathe([(4.6, 0), (4.6, 6), (5.4, 6.8), (5.4, 12), (4.2, 13.4)], "TealCap", (u, -v, 0), 10)
        for u, v, r in p.get("collars", ()):
            g.lathe([(r + 3.4, 0), (r + 3.4, 2.4), (r + 2.4, 3.2), (r + 1.4, 3.2)], "Gun", (u, -v, 0), 12, cap=(False, False))
        for u, v, r in p.get("rivets", ()):
            g.lathe([(r, 0), (r * .85, r * .4), (r * .4, r * .62)], "TealCap", (u, -v, 0), 7, smooth=70)
        if p.get("screwed"):
            for u in (4.5, p["w"] - 4.5):
                for v in (4.5, p["h"] - 4.5):
                    g.lathe([(2.6, 0), (2.6, .9), (1.9, 1.5)], "DarkSteel", (u, -v, 0), 7)
    flat()


def scope_hood(g, f, u, v, r, mat="Gun"):
    """The radar scope's housing on plane f: a drum out of the panel behind it, a grey rim with a deep lip round the glass."""
    g.mx = on_face(f) @ move(u, -v, 0)
    g.lathe([(r * .80, -95), (r + 3, -60), (r + 5, 2), (r + 9, 8), (r + 11, 18), (r + 9.5, 22), (r + 6, 22.5), (r + 3.5, 18), (r + 1, 4)], mat, seg=52, cap=(False, False), smooth=35)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        g.lathe([(2.6, 20), (2.6, 23.4), (1.8, 24)], "DarkSteel", ((r + 8) * math.cos(a), (r + 8) * math.sin(a), 0), 8)
    flat()


def stick(g, x, floor, top, name="Control stick"):
    """The stick: a rubber boot, a column wrapped in black rubber, the grey head with the trim's ribbed thumb switch, the red
    autopilot button and the trigger's flap, the long wheel brake lever in front. It follows the pilot's hand. floor, top:
    heights in the drawing."""
    g.lathe([(.074, .0), (.070, .012), (.050, .030), (.053, .038), (.036, .056)], "Rubber", D(x, floor, 0), 22)
    h = (top - floor - .01) * 1000                                # of the whole thing, millimetres
    m = move(*D(x, floor + .01, 0)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name=name), None, m, (0, 0, 0), 30, deg=[8, 9])
    b = h - 240
    g.lathe([(25, 30), (25, b - 20), (29, b - 16), (31, b), (31, b + 34), (27, b + 40), (23, b + 42), (23, b + 52), (19, b + 56)], "Gun", seg=20)
    ribs = []
    for k in range(13):
        z = b + 52 + k * 8.4
        ribs += [(18.6, z), (19.6, z + 2.1), (19.6, z + 6.3)]
    g.lathe(ribs, "Rubber", seg=18, smooth=50)
    top_ = b + 52 + 13 * 8.4
    sec = lambda z, dx, dy, a, c: [(dx + a * q * (abs(q) ** -.3 if abs(q) > .01 else 1), dy + c * s * (abs(s) ** -.3 if abs(s) > .01 else 1), z) for q, s in ((math.cos(k * math.tau / 20), math.sin(k * math.tau / 20)) for k in range(20))]      # noqa: E731
    g.loft([sec(top_ - 2, 0, 0, 19, 20), sec(top_ + 6, 2, 2, 27, 23), sec(top_ + 26, 3, 4, 30, 25), sec(top_ + 34, 2, 4, 28, 24)], "KnobBlack", 55)
    # the head: a barrel that points forward and up, with a smaller one beside it
    tilt = lambda dx, dz: m @ move(dx, 0, top_ + dz) @ turn((1, 0, 0), 68)                         # noqa: E731, its z looks at the pilot
    g.mx = tilt(-2, 52)
    g.lathe([(18, -58), (24, -50), (25, -10), (24, 14), (21, 19)], "Gun", seg=24, cap=(True, True), smooth=50)
    g.box((0, 0, 21), (11, 34, 5), "KnobGrey", 2)
    for k in range(7):
        g.box((0, -14 + 4.6 * k, 23.8), (11, 1.8, 1.6), "Steel", .4)
    g.mx = tilt(31, 42); g.lathe([(12, -30), (14, -24), (14, 10), (12.5, 14), (10.5, 14), (10, 9)], "Gun", seg=20, cap=(True, False)); g.lathe([(9.4, 6), (9.4, 13), (7, 15)], "KnobGrey", seg=18)
    g.mx = tilt(-30, 40); g.lathe([(9, -22), (12, -16), (12, 2)], "Gun", seg=18, cap=(True, True)); g.lathe([(10.4, 2), (11, 14), (9.6, 18), (5, 19)], "RedPaint", seg=18); g.lathe([(4, 18.8), (3.6, 20)], "KnobGrey", seg=12)
    g.mx = tilt(2, 16); g.lathe([(8, 2), (8, 7), (6, 7), (6, 4)], "Steel", seg=16, cap=(False, True)); g.lathe([(5, 4), (5, 9.4)], "KnobBlack", seg=14)
    g.mx = m                                                        # the trigger's flap, folded to port; the brake lever
    g.loft([[(x_, y, top_ + z) for x_, y in q] for z, q in ((12, ((-26, -6), (-52, -10), (-62, 0), (-60, 3), (-50, -6), (-26, -1))), (30, ((-26, -6), (-52, -10), (-62, 0), (-60, 3), (-50, -6), (-26, -1))))], "RedPaint", 30)
    g.tube([(-30, 16, top_ + 44), (-38, 22, top_ + 10), (-40, 24, b + 90), (-38, 20, b + 40), (-30, 14, b + 14)], [5, 6, 6, 5, 4], "KnobBlack", 8, flat=.5)
    flat()


def seat(g, pan, back, top, half=.190):
    """The KM-1M. pan: (x, y) of the cushion's front edge, back: x of the back rest's face at the cushion, top: height of the
    head rest's upper edge. It leans back a little. Two orange handles stand up between the knees."""
    x0, y0 = pan
    lean = math.tan(math.radians(9))
    X = lambda y: back + (y - y0) * lean                               # noqa: E731, the back rest's face at a height
    b = lambda x, y, s, sz, mt, r=.008, tilt=0: (setattr(g, "mx", move(*D(x, y, s)) @ turn((1, 0, 0), tilt)), g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r), flat())      # noqa: E731
    L = back - x0
    stuffed(D(x0 + L / 2, y0 - .022, 0), (L, .050, half * 2 - .03), "Canvas", 5)
    b(x0 + L / 2, y0 - .085, 0, (L, .10, half * 2), "SeatGrey", .01, 3)
    b(x0 + .004, y0 - .035, 0, (.016, .05, half * 2 - .02), "SeatGrey", .006, 3)
    for s in (-1, 1):                                                  # its sides, high at the back
        slab([(x0 + .02, y0 - .13), (x0 + .03, y0 + .03), (x0 + .13, y0 + .075), (X(y0 + .20) - .03, y0 + .16), (X(y0 + .42) + .01, y0 + .42), (X(y0 + .42) + .05, y0 + .42), (X(y0) + .05, y0 - .13)], s * half, s * (half + .010), "SeatGrey")
        flat()
        g.tube([D(x0 + .122, y0 + .080, s * (half + .005)), D((x0 + .13 + X(y0 + .20) - .03) / 2, y0 + .1265, s * (half + .005)), D(X(y0 + .20) - .036, y0 + .166, s * (half + .005))], .0105, "KM_Orange" if s > 0 else "Black", 10)        # arm rest edges; the red one releases the belts
    # quilted back, three soft rows, and the parachute's box behind the shoulders
    n = 3
    for k in range(n):
        y = y0 + .085 + k * .132
        stuffed(D(X(y) + .018, y, 0), (.050, .128, half * 2 - .07), "Canvas", -9)
    y = y0 + .285
    b(X(y) + .050, y, 0, (.040, .60, half * 2 - .01), "SeatGrey", .008, -9)
    hy = top - .085
    for s in (-1, 1):                                                  # the head box's cheeks
        slab([(X(hy) - .045, hy - .075), (X(hy) - .030, hy + .070), (X(hy) + .02, hy + .085), (X(hy) + .06, hy + .07), (X(hy) + .06, hy - .09)], s * .118, s * .134, "SeatGrey")
        g.tube([D(X(y0 + .47) - .004, y0 + .47, s * .070), D(X(y0 + .40) - .022, y0 + .40, s * .085), D(X(y0 + .22) - .038, y0 + .22, s * .100), D(X(y0 + .06) - .050, y0 + .06, s * .125), D(X(y0) - .085, y0 + .030, s * .135)], .019, "Cloth", 6, flat=.25)
        g.lathe([(.022, 0), (.022, .008), (.016, .011)], "Steel", D(X(y0) - .085, y0 + .034, s * .135), 12)
    stuffed(D(X(hy) + .012, hy, 0), (.045, .130, .205), "Leather", -9); b(X(hy) + .045, hy, 0, (.035, .17, .25), "SeatGrey", .008, -9)
    # the two handles: flat orange loops that lean forward and apart, a red strip along the inside of each
    b(x0 - .012, y0 - .030, 0, (.030, .060, .090), "Gun", .006, 0)
    for s in (-1, 1):
        q = lambda f, u, e: D(x0 - .022 - .085 * f, y0 + .005 + .135 * f, s * (.016 + .062 * f + e * u))                       # noqa: E731, B023
        out = [(0, .0), (.5, .0), (.94, .0), (1.0, .010), (1.0, .026), (.94, .034), (.5, .030), (0, .022)]
        loop = [q(f, 1, e) for f, e in out]
        g.tube([tuple(p) for p in curve([np.array(c) for c in loop] + [np.array(loop[0])], 3)[:-1]], .0068, "KM_Orange", 7, close=True, flat=1.0)
        g.tube([q(.12, 1, .011), q(.55, 1, .015), q(.93, 1, .018)], .0050, "RedPaint", 6)
    flat()


def fuelcap(g, p, i, m):
    """The fuel gauge's yellow middle."""
    r = i["r"]
    record(dict(i, kind="lamp"), None, m, (0, 0, 0), 5); kit.RECORDS.pop()
    g.lathe([(r, -.6), (r, .4), (r * .8, .9), (0.01, 1.0)], "Yellow", seg=22)


KINDS.setdefault("fuelcap", fuelcap)

"""Build the A-10A cockpit: model, artwork and control table, all from layout.py.

    python build_cockpit.py            (needs bpy for its geometry library, numpy, pillow)

Writes models/a10/a10_cockpit.glb, models/a10/a10_cockpit.png and data/cockpits/a10.json.
In the game one shader moves every switch, needle and drum, so the whole cockpit draws in a
handful of calls: each moving part has a number, and its place is looked up from a small table.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "pits"))
import numpy as np
import art
import kit
import layout
from jet_parts import curve, rounded
from geo import circle, move, turn
from kit import KINDS, RECORDS, UV, frame, picture, record

kit.start(layout.LIGHTS)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card()); picture("band", art.compass_band())
    picture("eject", art.tag(86, 14, ["PULL TO EJECT"], (24, 24, 24), (240, 236, 220), size=6.5))
    picture("bar_tag", art.hazard_tag(96, 14, "EMER BRAKE")); picture("jett_tag", art.hazard_tag(96, 14, "CANOPY JETT"))
    picture("canopy_tag", art.tag(30, 10, ["CANOPY"], (20, 20, 20), (230, 228, 210), size=6)); picture("arm_tag", art.tag(26, 60, ["EJECTION", "CONTROLS"], (24, 24, 24), (240, 236, 220), size=4))
    picture("gear_tag", art.tag(16, 16, ["LG"], (190, 196, 190), (80, 20, 20), size=8))


THR = 165.0                                              # depth of the throttle hinge under the panel, mm


def throttle(g, p, i, m):
    s = -1 if i["id"] == "thr_l" else 1
    g.item = record(i, p, m, (0, 0, -THR), 34, throw=dict(depth=THR, off=-52, idle=-34, full=34), grab=[s * 18, 0, 92])
    g.box((0, 0, -20), (6, 26, 150), "DarkSteel", 1.5); g.box((0, 0, 58), (6.5, 22, 60), "Black", 2)
    # split grip: two large rounded halves side by side
    def ring(x, k):
        o = [(-30, 66), (-34, 80), (-31, 104), (-20, 115), (6, 117), (24, 110), (33, 94), (33, 78), (24, 66)]
        cy, cz = 0, 92
        return [(x, cy + (a - cy) * k, cz + (b - cz) * k) for a, b in o]
    w = 40
    rs = [ring(s * .8, .95), ring(s * 2.4, 1.0), ring(s * (w - 7), 1.0), ring(s * (w - 2), .93), ring(s * w, .8)]
    g.loft(rs, "Black", 45, flip=s > 0)
    face = lambda y, z: (s * (w * .55), y, z)
    if s > 0:                                            # right grip, front of it: three switches
        g.box((s * 24, -34.2, 92), (28, 3.2, 40), "Skin", 1)
        g.box((s * 24, -37, 101), (10, 6, 8), "White", 1.5); g.box((s * 24, -37, 84), (10, 6, 8), "White", 1.5)
        g.lathe([(5, 0), (5, 5), (3, 6.5)], "KnobGrey", (s * 10, -34, 108), seg=12, axis="z")
    else:
        g.box((s * 24, -34, 100), (12, 5, 9), "KnobGrey", 1.5); g.lathe([(6, 0), (6, 4), (4, 6)], "Red", (s * 24, 4, 116.5), seg=14)


KINDS["throttle"] = throttle


# --- the airframe round the pilot ------------------------------------------------------------------------
def ribbed(g, pts, r):
    """A breathing hose: rings along a smooth curve."""
    P = [np.array(q) for q in pts]; fine = []
    for k in range(len(P) - 1):
        a, b, c, d = P[max(0, k - 1)], P[k], P[k + 1], P[min(len(P) - 1, k + 2)]
        for q in range(8):
            t = q / 8
            fine.append(tuple(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    fine.append(tuple(P[-1]))
    g.tube(fine, [r if k % 2 else r * .84 for k in range(len(fine))], "Rubber", 10)


def blank(g, at, w, h, tilt=0.0):
    """A plain black plate with its four screws; it costs no room in the artwork."""
    keep = g.mx
    g.mx = move(*at) @ turn((1, 0, 0), tilt)
    g.box((w / 2, -h / 2, -.002), (w - .001, h - .001, .004), "Plate", .0006)
    for x in (.007, w - .007):
        for y in (.007, h - .007):
            g.lathe([(.0034, 0), (.0028, .0010)], "DarkSteel", (x, -y, 0), 8)
    g.mx = keep


def shell(g):
    g.mx, g.item = np.eye(4), 0
    # main board behind the instruments
    x0, y0 = 80, 190
    z = 1.38 - y0 / 1600 - .40
    g.mx = move(x0 / 1600 - .52, (z - .4445) * .071 + .0042, z) @ turn((1, 0, 0), 86) @ np.diag([.001, .001, .001, 1])
    out = [(85, 805), (140, 530), (225, 425), (365, 238), (556, 226), (570, 190), (1058, 190), (1075, 262), (1312, 266), (1350, 478), (1506, 478), (1512, 810), (1310, 810), (1296, 752), (1240, 735), (950, 735), (938, 775), (706, 775), (700, 738), (478, 738), (474, 806)]
    f = lambda x, y: layout.F(x, y)
    pts = [(f(*q)[0], -f(*q)[1]) for q in out]; pts.reverse()
    if sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1] for k in range(len(pts))) < 0:
        pts.reverse()
    hs = [circle(f(810, 383)[0], -f(810, 383)[1], 44, 32), circle(f(520, 318)[0], -f(520, 318)[1], 24, 28)]
    g.prism(pts, -3, 0, "Skin", hs, bevel=.8)
    g.mx = np.eye(4)
    B = lambda a, b, mat, bv=0.0: g.box([(a[k] + b[k]) / 2 for k in range(3)], [abs(a[k] - b[k]) for k in range(3)], mat, bv)
    # floor and footwells
    B((-.29, -1.25, -.02), (.29, .34, 0), "Floor"); B((-.62, .012, -.02), (.62, .34, 0), "Floor"); g.add([(-.51, .34, 0), (.51, .34, 0), (.51, .34, .71), (.21, .34, .93), (-.21, .34, .93), (-.51, .34, .71)], [(0, 1, 2, 3, 4, 5)], "Void", 0)
    for s in (-1, 1):
        for k in range(9):                               # floor rivets
            g.lathe([(.004, 0), (.0025, .0015)], "DarkSteel", (s * .245, -.30 + k * .06, 0), 6)
        B((s * .13, .02, .0005), (s * .235, .30, .004), "SkinDark", .001)
    # consoles: the skin just under the panels, and their inner walls
    slope = [(.012, .4625), (-.3485, .3100), (-1.25, .3100)]
    slopeR = [(.004, .4600), (-.2590, .3160), (-.2600, .3100), (-1.25, .3100)]
    for s, prof, xi in ((-1, slope, .2795), (1, slopeR, .2745)):
        for a, b, pr in ((xi, .437, prof), (.437, .600, slope)):
            top = [(y, zz) for y, zz in pr]
            v = [(s * a, y, zz - .0032) for y, zz in top] + [(s * b, y, zz - .0032) for y, zz in top]
            n = len(top)
            g.add(v, [((k, k + 1, n + k + 1, n + k) if s > 0 else (k, n + k, n + k + 1, k + 1)) for k in range(n - 1)], "Skin", 0)
        if s > 0:                                          # the two halves slope differently: close the step between them
            h = lambda pr, y: float(np.interp(-y, [-q[0] for q in pr], [q[1] for q in pr])) - .0032
            ys = np.linspace(.004, -.352, 20)
            v = [(.437, y, h(prof, y)) for y in ys] + [(.437, y, h(slope, y)) for y in ys]
            n = len(ys)
            for flip in (False, True):
                g.add(v, [((k, k + 1, n + k + 1, n + k) if flip else (k, n + k, n + k + 1, k + 1)) for k in range(n - 1)], "Skin", 0)
        poly = [(y, zz - .0032) for y, zz in prof] + [(-1.25, 0), (.012, 0)]
        g.mx = move(s * xi, 0, 0) @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])
        g.prism(poly[::-1], -.004 if s < 0 else 0, 0 if s < 0 else .004, "Skin", bottom=True)
        g.mx = np.eye(4)
        g.tube([(s * xi, y, zz - .002) for y, zz in prof], .0045, "Bezel2", 6)
        for y in (-.06, -.20, -.36, -.56, -.78, -1.0):     # wall stiffeners and their screws
            top = np.interp(-y, [-q[0] for q in prof], [q[1] for q in prof])
            B((s * (xi - .006), y - .012, .02), (s * (xi - .0005), y + .012, top - .03), "Skin", .002)
            for q in (.05, .14, .23):
                g.lathe([(.004, 0), (.0025, .0018)], "DarkSteel", (s * (xi - .006), y, q), 6, axis="x" if s < 0 else "x")
        B((s * .437, .01, .25), (s * .60, .03, .4585), "SkinDark")
    # side walls, insulation blankets, canopy rails
    for s in (-1, 1):
        ys = np.linspace(.02, -1.25, 14); zs = np.linspace(.29, .69, 6)
        v, fc = [], []
        for a, y in enumerate(ys):
            for b, zz in enumerate(zs):
                puff = .012 * abs(math.sin(a * math.pi / 2)) * abs(math.sin(b * math.pi / 2)) + .008 * (a % 2) * (b % 2)
                puff = puff if b else -.004
                v.append((s * (.598 + .02 * b / 5 - puff), y, zz))
        nb = len(zs)
        for a in range(len(ys) - 1):
            for b in range(nb - 1):
                q = (a * nb + b, (a + 1) * nb + b, (a + 1) * nb + b + 1, a * nb + b + 1)
                fc.append(q if s > 0 else q[::-1])
        g.add(v, fc, "Quilt", 70)
        for y in (-.05, -.33, -.62, -.92, -1.2):
            B((s * .578, y - .011, .33), (s * .598, y + .011, .685), "SkinDark", .003)
        g.loft([[(s * (.590 + a), y, .690 + b) for a, b in ((-.032, 0), (-.026, .022), (-.004, .030), (.034, .030), (.034, -.012), (0, -.012))] for y in (.0, -.65, -1.28)], "Skin", 30, flip=s > 0)
        g.tube([(s * .565, -.02, .655), (s * .560, -.35, .660), (s * .565, -.70, .655)], .007, "Rubber", 8)      # oxygen hose and cable runs
        g.tube([(s * .575, .0, .60), (s * .570, -.5, .605), (s * .575, -1.1, .60)], .0045, "DarkSteel", 6)
        for y in (-.18, -.58, -.98):                       # canopy hooks
            B((s * .552, y - .018, .690), (s * .575, y + .018, .728), "DarkSteel", .008)
    # the nose ahead of the panel: dark walls, and the deck under the side windows
    for s in (-1, 1):
        g.add([(s * .604, .03, 0), (s * .50, .34, 0), (s * .50, .34, .71), (s * .604, .03, .70), (s * .604, -.02, .70), (s * .604, -.02, 0)], [(0, 1, 2, 3), (5, 0, 3, 4)] if s < 0 else [(3, 2, 1, 0), (4, 3, 0, 5)], "SkinDark", 0)
        g.add([(s * .604, -.13, .703), (s * .40, .12, .808), (s * .205, .30, .94), (s * .15, .28, .93), (s * .36, .02, .80), (s * .56, -.10, .690)], [(0, 1, 4, 5), (1, 2, 3, 4)] if s > 0 else [(5, 4, 1, 0), (4, 3, 2, 1)], "Coaming", 50)
        g.add([(s * .47, .024, .45), (s * .604, .024, .45), (s * .604, .024, .70), (s * .43, .024, .80), (s * .36, .024, .80)], [(0, 1, 2, 3, 4)] if s < 0 else [(4, 3, 2, 1, 0)], "SkinDark", 0)
    # knee guard ahead of the left ejection handle, and the stowage box at the end of the right console
    g.mx = move(-.2755, 0, 0) @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])
    g.prism([(-.435, .24), (-.325, .24), (-.325, .355), (-.335, .378), (-.355, .388), (-.385, .385), (-.435, .345)], 0, .004, "SkinDark", bottom=True)
    g.mx = np.eye(4)
    LI, LO, RI, RO = (layout.LX, .146), (layout.LOX, .130), (layout.RX, .146), (layout.ROX, .130)
    for (x0, w), y1, h in ((LI, -.757, .088), (LI, -.846, .087), (LO, -.906, .015), (RI, -.2625, .0365), (RI, -.723, .040), (RI, -.805, .046), (RI, -.852, .046), (RO, -.8215, .037), (RO, -.8595, .0375)):
        blank(g, (x0, y1, layout.ZC), w, h)              # blank plates where nothing is fitted
    ribbed(g, [(-.310, -.967, .312), (-.310, -.968, .345), (-.300, -.965, .368), (-.280, -.950, .372), (-.262, -.925, .345), (-.255, -.90, .30)], .013)      # to the anti-G suit
    g.lathe([(.020, 0), (.020, .004), (.016, .006)], "DarkSteel", (-.310, -.967, layout.ZC), 18)
    ribbed(g, [(.322, -.784, .312), (.322, -.785, .345), (.312, -.790, .370), (.290, -.800, .376), (.268, -.820, .350), (.256, -.85, .30)], .013)              # oxygen
    g.lathe([(.020, 0), (.020, .004), (.016, .006)], "DarkSteel", (.322, -.784, layout.ZC), 18)
    g.lathe([(.013, 0), (.013, .003), (.008, .005), (.008, .009), (.005, .009), (.005, .003)], "DarkSteel", (.372, -.784, layout.ZC), 16)                      # intercom plug
    # utility light on its clip, with a coiled lead
    at = (-.532, -.952, .3475)
    g.lathe([(.004, -.030), (.013, -.029), (.0145, -.026), (.0145, .016), (.017, .018), (.017, .034), (.0145, .036)], "KnobBlack", at, 20, axis="x"); g.lathe([(.0145, .0345), (.004, .0350)], "Glass", at, 20, axis="x")
    g.lathe([(.015, 0), (.015, .005), (.006, .008), (.006, .022)], "DarkSteel", (at[0], at[1], layout.ZC), 14); B((at[0] - .008, at[1] - .016, .332), (at[0] + .008, at[1] + .016, .337), "Steel", .001)
    turns = 11
    g.tube([(-.560 - .0015 * q / 8 + .006 * math.cos(q * math.tau / 8), -.958 - .034 * q / (turns * 8), .328 + .006 * math.sin(q * math.tau / 8)) for q in range(turns * 8 + 1)], .0016, "Rubber", 5)
    # the lidded box at the end of the left console
    B((-.572, -1.103, .305), (-.284, -1.006, .322), "Frame", .004); B((-.576, -1.106, .322), (-.281, -1.003, .336), "Frame", .005); B((-.47, -1.006, .328), (-.38, -1.000, .342), "Steel", .002)
    B((.290, -1.20, .305), (.574, -.905, .352), "Frame", .004); B((.286, -1.204, .354), (.578, -.901, .368), "Frame", .005)
    for x in (.35, .51):
        B((x - .012, -.905, .335), (x + .012, -.897, .365), "Steel", .002)
    g.tube([(.40, -.98, .368), (.40, -.98, .385), (.40, -1.10, .385), (.40, -1.10, .368)], .004, "DarkSteel", 6)
    # pilot's side of the pedestal
    front = [(-.0135, .481), (-.0505, .3665), (-.053, .3625), (-.1375, .104), (-.138, 0), (.10, 0), (.10, .481)]
    for s in (-1, 1):
        g.mx = move(s * .087, 0, 0) @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])
        g.prism([(y, zz) for y, zz in front], -.004, .004, "Skin", bottom=True, bevel=0)
        g.mx = np.eye(4)
    fr = [(y + .0035, zz) for y, zz in front[:5]]
    g.add([(-.089, *q) for q in fr] + [(.089, *q) for q in fr], [(k, k + 1, 5 + k + 1, 5 + k) for k in range(4)], "Skin", 0)
    B((-.089, -.012, .474), (.089, .06, .479), "Skin")
    g.tube([(-.087, *q) for q in front[:5]], .004, "Skin", 6); g.tube([(.087, *q) for q in front[:5]], .004, "Skin", 6)
    # rudder pedals: ribbed treads on their arms, sliding together
    for s, nm in ((-1, "pedal_l"), (1, "pedal_r")):
        m = move(s * .182, .115, .235) @ turn((1, 0, 0), 62) @ np.diag([.001, .001, .001, 1])
        i = dict(id=nm, kind="pedal", name=("Left" if s < 0 else "Right") + " rudder pedal and wheel brake (hold)", start=0)
        g.item = record(i, None, m, (0, 0, 0), 50, ahead=[0, .04, 0])
        g.mx = m
        g.box((0, 0, 0), (118, 76, 8), "DarkSteel", 3)
        for k in range(6):
            g.box((0, -30 + k * 12, 5.5), (112, 5.5, 4), "Steel", 1.2)
        g.box((0, 42, 6), (124, 8, 16), "DarkSteel", 2); g.box((-s * 52, -70, -10), (9, 110, 14), "SkinDark", 2)
        g.mx = np.eye(4)
    g.item = 0
    glareshield(g); windscreen(g); hud(g); seat(g); stick(g); canopy(g)
    # bulkhead behind the seat
    B((-.60, -1.27, 0), (.60, -1.25, .72), "SkinDark"); B((-.30, -1.25, .3), (.30, -1.21, .72), "Skin", .01)


def lip(x):
    f = lambda q: float(np.interp(abs(q), [0, .285, .32, .36, .42, .48, .53, .565, .7], [.957, .957, .935, .895, .80, .725, .688, .682, .680]))          # noqa: E731
    return sum(f(x + .035 * j / 6) * (7 - abs(j)) for j in range(-6, 7)) / 49          # its corners are rounded


def glareshield(g):
    xs = [-.565 + 1.13 * i / 56 for i in range(57)]
    rings = []
    for x in xs:
        z = lip(x); a = abs(x)
        back = sum(float(np.interp(abs(x + .06 * j / 6), [0, .20, .45, .565, .7], [.31, .30, .10, .0, -.1])) * (7 - abs(j)) for j in range(-6, 7)) / 49
        y0 = -.062 + max(0, a - .30) * .08
        rings.append([(x, y0 + .004, z - .042), (x, y0, z - .038), (x, y0, z - .006), (x, y0 + .008, z), (x, y0 + .06, z + .008), (x, max(back, y0 + .09), z + .004), (x, max(back, y0 + .09), z - .02), (x, y0 + .075, z - .026), (x, y0 + .06, z - .042)])
    g.loft(rings, "Coaming", 50, flip=True)
    pts = [(x, -.063 + max(0, abs(x) - .30) * .08, lip(x) - .003) for x in xs]
    g.tube(pts, .0042, "Rubber", 6)
    for s in (-1, 1):                                    # side curtain from the hood down to the consoles
        B = [(s * .43, .0, .79), (s * .50, .0, .70), (s * .565, .0, .67), (s * .585, .015, .46), (s * .43, .015, .46)]
        g.add(B, [(0, 1, 2, 3, 4) if s < 0 else (4, 3, 2, 1, 0)], "Coaming", 0)


POST = [((.205, .30, .945), (.165, -.06, 1.415))]
BOW = [(.602, -.150, .70), (.600, -.140, .80), (.578, -.122, .93), (.530, -.102, 1.07), (.455, -.085, 1.20), (.345, -.070, 1.315), (.185, -.060, 1.400), (0, -.056, 1.428)]


def arch(half):
    return half + [(-x, y, z) for x, y, z in half[-2::-1]]


def bar(g, pts, w, d, mat, up=None):
    """A flat frame member along a line: w across the glass, d deep."""
    g.tube(pts, [w / 2] * len(pts), mat, 8, flat=d / w)


def windscreen(g):
    g.item = 0
    a = [tuple(p) for p in curve(arch(BOW), 4)]
    prof = lambda p, o, i, y: (p[0] * o / 1.0 if False else p[0], p[1] + y, p[2])
    rings = []
    n = len(a)
    for k, p in enumerate(a):
        q0, q1 = np.array(a[max(0, k - 1)]), np.array(a[min(n - 1, k + 1)])
        t = (q1 - q0) / np.linalg.norm(q1 - q0); inn = np.cross(t, (0, 1, 0)); inn /= np.linalg.norm(inn)
        P = np.array(p)
        rings.append([tuple(P + inn * u + np.array((0, v, 0))) for u, v in rounded([(-.012, -.030), (.024, -.030), (.024, .026), (-.012, .026)], .010)])
    c = np.array((0, -.1, 1.0))
    fl = np.dot(np.cross(np.subtract(rings[0][1], rings[0][0]), np.subtract(rings[1][0], rings[0][0])), c - np.array(rings[0][0])) > 0
    g.loft(rings, "Skin", 30, flip=not fl)
    for s in (-1, 1):
        A, Bq = [np.array((s * q[0], q[1], q[2])) for q in POST[0]]
        g.tube([tuple(A), tuple((A + Bq) / 2 + np.array((0, .012, .012))), tuple(Bq)], [.017, .015, .017], "Skin", 16, flat=1.3)
        g.tube([tuple(A), (s * .40, .12, .815), (s * .60, -.13, .705)], [.014, .014, .016], "Skin", 14)
        v = [tuple(A), tuple((A + Bq) / 2 + np.array((0, .012, .012))), tuple(Bq)]
        side = [(s * p[0], p[1], p[2]) for p in BOW[:7]]
        g.add([v[0], v[1], v[2]] + side[::-1] + [(s * .40, .12, .815)], [(9, 0, 1, 7), (1, 6, 7), (1, 5, 6), (1, 4, 5), (1, 2, 3, 4), (7, 8, 9)] if False else [(0, 1, 10), (1, 7, 10), (7, 8, 10), (8, 9, 10), (1, 6, 7), (1, 5, 6), (1, 4, 5), (1, 3, 4), (1, 2, 3)], "Glass", 80)
        # stand-offs that carry the G meter, indexer, compass and refuel lights
        for zz, x, yy in ((1.12, .176, .160), (1.05, .174, .172)):
            t = (zz - .945) / .47; g.tube([(s * x, yy, zz), (s * (.205 - .04 * t), .30 - .36 * t + .012, zz + .004)], .006, "DarkSteel", 6)
        g.box((s * .174, .155, 1.119), (.058, .056, .056), "KnobBlack", .005); g.box((s * .173, .168, 1.047), (.036 if s < 0 else .05, .03, .058), "KnobBlack", .004)
    A, Bq = np.array(POST[0][0]), np.array(POST[0][1]); mm = (A + Bq) / 2 + np.array((0, .012, .012))
    g.add([(-A[0], A[1], A[2]), (A[0], A[1], A[2]), tuple(mm), (-mm[0], mm[1], mm[2]), tuple(Bq), (-Bq[0], Bq[1], Bq[2])], [(0, 1, 2, 3), (3, 2, 4, 5)], "Glass", 60)
    g.tube([(-A[0], A[1], A[2]), (A[0], A[1], A[2])], .014, "Skin", 8)


HUD_C, HUD_W, HUD_H, HUD_T = (0, .095, 1.085), .150, .180, 62.0


def hud(g):
    g.item, g.mx = 0, np.eye(4)
    g.box((0, .10, .978), (.150, .22, .040), "KnobBlack", .008); g.box((0, .11, 1.004), (.120, .15, .016), "KnobBlack", .004)
    g.lathe([(.046, 1.010), (.046, 1.016), (.040, 1.0175)], "Bezel", (0, .12, 0), 28, cap=(False, False)); g.lathe([(.040, 1.0125), (.02, 1.0145)], "Glass", (0, .12, 0), 28)
    for s in (-1, 1):                                    # arms that hold the combiner glass, right along its edges
        secs = [curve([np.array(q, float) for q in ((.950, .050, .074), (.990, .050, .068), (1.03, .066, .046), (1.09, .098, .026), (1.14, .125, .015), (1.172, .1415, .007))], 4)][0]
        g.loft([[(s * (.0785 + u), y + v, z) for u, v in rounded([(-.004, -h), (.004, -h), (.004, h), (-.004, h)], .003, 2)] for z, y, h in secs], "KnobBlack", 40, flip=s < 0)
    g.mx = move(*HUD_C) @ turn((1, 0, 0), HUD_T)
    g.quad((0, 0, 0), HUD_W, HUD_H, "Combiner", (0, 0, 1, 1))
    g.mx = np.eye(4)
    g.tube([(-.0795, .1385, 1.1655), (.0795, .1385, 1.1655)], .0032, "KnobBlack", 10)
    g.tube([(-.0795, .053, 1.0025), (.0795, .053, 1.0025)], .0062, "KnobBlack", 12)              # the rail the glass stands in


def seat(g):
    """ACES II: pan, back, headrest, side boxes, straps, and the two yellow handles."""
    g.item, g.mx = 0, np.eye(4)
    B = lambda a, b, mat, bv=0.0: g.box([(a[k] + b[k]) / 2 for k in range(3)], [abs(a[k] - b[k]) for k in range(3)], mat, bv)
    B((-.232, -1.0, .03), (.232, -.43, .20), "Skin", .012)
    for s in (-1, 1):
        B((s * .205, -1.02, .17), (s * .245, -.45, .305), "Skin", .014); B((s * .20, -1.16, .20), (s * .245, -.98, .98), "Skin", .012)
    pan = []
    for y, z, w in ((-.455, .205, .17), (-.45, .245, .185), (-.47, .272, .188), (-.60, .262, .192), (-.80, .262, .192), (-.93, .285, .19)):
        pan.append([(-w, y, z - .05), (-w, y, z - .008), (-w + .03, y, z), (0, y, z - .006), (w - .03, y, z), (w, y, z - .008), (w, y, z - .05)])
    g.loft(pan, "Cloth", 50, flip=False)
    back = []
    for z, y in ((.27, -.955), (.45, -.985), (.66, -1.02), (.86, -1.055), (.93, -1.075)):
        w = .175
        back.append([(-w, y - .06, z), (-w, y - .012, z), (-w + .035, y + .004, z), (0, y - .004, z), (w - .035, y + .004, z), (w, y - .012, z), (w, y - .06, z)])
    g.loft(back, "Cloth", 50, flip=True)
    B((-.20, -1.19, .20), (.20, -1.06, 1.10), "SkinDark", .01)
    g.loft([[(-w, y, z) for w, y in ((.13, -1.18), (.13, -1.10), (.08, -1.065))] + [(w, y, z) for w, y in ((.08, -1.065), (.13, -1.10), (.13, -1.18))] for z in (.95, 1.0, 1.17, 1.20)], "Cloth", 40, flip=True)
    for s in (-1, 1):                                    # pitot tubes that spread when the seat fires
        B((s * .150, -1.17, .92), (s * .195, -1.11, 1.17), "Skin", .008); B((s * .158, -1.16, 1.17), (s * .187, -1.12, 1.25), "DarkSteel", .006); g.lathe([(.009, 1.25), (.006, 1.29)], "Steel", (s * .1725, -1.14, 0), 10)
        B((s * .055, -1.069, 1.03), (s * .062, -1.063, 1.13), "Red", .001)
    for s in (-1, 1):                                    # shoulder and lap straps
        g.tube([(s * .07, -1.045, .95), (s * .09, -1.00, .80), (s * .11, -.965, .55), (s * .15, -.90, .33)], .020, "Quilt", 8, flat=.16)
        g.tube([(s * .19, -.90, .29), (s * .10, -.80, .285), (s * .03, -.74, .285)], .019, "Quilt", 8, flat=.16); g.box((s * .03, -.735, .29), (.045, .05, .014), "Steel", .004)
    for s, nm in ((-1, "eject_l"), (1, "eject_r")):      # ejection handles
        m = move(s * .222, -.440, .295) @ turn((1, 0, 0), 30) @ np.diag([.001, .001, .001, 1])
        i = dict(id=nm, kind="pull", name="EJECTION HANDLE: pull twice to eject", start=0, pos=["IN", "PULLED"], look="eject")
        g.item = record(i, None, m, (0, 0, 0), 48, slide_out=.05, grab=[0, 0, 85])
        g.mx = m @ np.array([[0, 0, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])     # flat loop, standing fore and aft
        loop = lambda w, lo, hi, rt, rb: [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for cx, cy, r, a0 in ((w - rt, hi - rt, rt, 0), (-w + rt, hi - rt, rt, 90), (-w + rb, lo + rb, rb, 180), (w - rb, lo + rb, rb, 270)) for a in range(a0, a0 + 91, 15)]
        g.prism(loop(43, 0, 168, 40, 20), -6.5, 6.5, "Yellow", [loop(24, 24, 146, 22, 10)], bevel=2.5, bottom=True)
        g.mx = m
        g.quad((-s * 6.6, -33.5, 84), 62, 11, "Picture", UV["eject"], up=(0, s, 0), right=(0, 0, 1))
        g.mx, g.item = np.eye(4), 0


STICK = (0, -.375, .055)


def stick(g):
    g.item, g.mx = 0, np.eye(4)
    g.lathe([(.075, 0), (.072, .012), (.052, .030), (.050, .040), (.036, .055), (.034, .066)], "Rubber", (STICK[0], STICK[1], 0), 20)
    m = move(*STICK) @ np.diag([.001, .001, .001, 1])
    i = dict(id="stick", kind="stick", name="Control stick: tilt the phone, or drag it", start=0)
    g.item = record(i, None, m, (0, 0, 0), 38, grab=[0, 40, 420])
    g.mx = m
    g.tube([(0, 0, -20), (0, 0, 60)], 17, "DarkSteel", 14)
    g.lathe([(27, 40), (28, 46), (28, 60), (25, 66)], "White", seg=20); g.lathe([(25, 66), (26, 72), (26, 84), (22, 90)], "Steel", seg=20)
    path = [(0, 0, 80), (0, -8, 140), (-1, 0, 205), (-2, 22, 262), (-2, 38, 300)]
    g.tube(path, [19, 19, 18, 17.5, 18], "Black", 14)
    g.lathe([(20, 0), (21, 5), (21, 14), (18, 18)], "Brass", (-2, 36, 292), 16)
    # grip
    grip = []
    for z, cy, rx, ry in ((308, 40, 17, 20), (322, 41, 18, 22), (345, 42, 16.5, 20), (372, 43, 16, 19), (398, 44, 17.5, 21), (420, 46, 21, 26), (438, 48, 24, 29), (452, 48, 23, 28), (459, 48, 18, 23)):
        grip.append([(-2 + rx * math.cos(a), cy + ry * math.sin(a), z) for a in [q * math.tau / 18 for q in range(18)]])
    g.loft(grip, "Black", 60)
    g.lathe([(13, 0), (13, 3), (11, 7), (6, 10), (2, 10.8)], "Bezel", (-2, 46, 457), 18, smooth=60)       # trim hat
    g.mx = m @ move(-24, 38, 446) @ turn((0, 1, 0), -38); g.lathe([(10, -6), (10, 6), (8.5, 7)], "White", seg=16); g.lathe([(7.4, 7), (7.4, 11), (5.5, 12.4)], "Red", seg=16)
    g.mx = m; g.box((-2, 67, 408), (9, 9, 26), "Red", 3)                                                   # trigger
    g.box((-2, 62, 330), (13, 16, 40), "DarkSteel", 4)                                                     # nosewheel steering paddle
    g.box((-2, 23, 404), (12, 5, 12), "KnobGrey", 2)
    R = RECORDS[-1]
    spots = (("pickle", "WEAPON RELEASE button", (-32, 38, 455), 13), ("trim_hat", "TRIM switch: tap its side", (-2, 46, 468), 13), ("trigger", "GUN TRIGGER", (-2, 70, 408), 14), ("nws", "NOSEWHEEL STEERING button", (-2, 66, 330), 14))
    for nm, lab, at_, rr in spots:
        record(dict(id=nm, kind="spot", name=lab, start=0, pos=["OFF", "ON"]), None, m, at_, rr, on="stick")
    thr = next(r for r in RECORDS if r["id"] == "thr_r"); pn = next(p for p in layout.PANELS if p["id"] == "throttle"); ti = next(i for i in pn["items"] if i["id"] == "thr_r")
    fm = frame(pn) @ move(ti["u"], -ti["v"], 0)
    for nm, lab, at_, pos in (("speedbrake", "SPEED BRAKES: IN / HOLD / OUT", (24, -38, 101), ["IN", "HOLD", "OUT"]), ("mic", "MIC switch: transmit", (24, -38, 84), ["OFF", "ON"]), ("master_ext", "MASTER EXTERIOR LIGHTS", (10, -34, 112), ["ON", "OFF"])):
        record(dict(id=nm, kind="spot", name=lab, start={"speedbrake": 0, "mic": 0, "master_ext": 1}[nm], pos=pos), None, fm, at_, 11, on="thr_r")
    pn_l = next(i for i in pn["items"] if i["id"] == "thr_l")
    record(dict(id="dispense", kind="spot", name="CHAFF and FLARE button: throws them out", start=0, pos=["OFF", "ON"]), None, frame(pn) @ move(pn_l["u"], -pn_l["v"], 0), (-24, 4, 121), 11, on="thr_l")
    g.mx = np.eye(4)


def canopy(g):
    m = move(0, -1.36, .72)
    i = dict(id="canopy_shell", kind="canopy", name="Canopy", start=0)
    g.item = record(i, None, m @ np.diag([.001, .001, .001, 1]), (0, 0, 0), 1, ax="x", deg=[0, 48])
    g.mx = np.eye(4)
    front = [(x * 1.0, y - .062, z + .004) for x, y, z in BOW]
    secs = []
    for t in (0, .2, .42, .65, .85, 1.0):
        y = -.19 - t * 1.09
        k = 1 + .045 * math.sin(math.pi * min(1, t * 1.2)) - .20 * max(0, t - .5) ** 1.5
        secs.append([(x * (1 - .06 * t), y + (yy - front[0][1]) * (1 - t), .70 + (z - .704) * k) for x, yy, z in arch(front)])
    g.loft(secs, "Glass", 80, (False, False), close=False)
    for idx, w in ((0, .040), (len(secs) - 1, .05)):
        g.tube(secs[idx], w / 2, "Skin", 8, flat=.7)
    for s in (0, -1):
        g.tube([(q[s][0] * .985, q[s][1], .728) for q in secs], .019, "Skin", 8, flat=1.2)
    for s in (-1, 1):                                    # grab handles at the front frame
        g.tube([(s * .50, -.205, 1.05), (s * .475, -.225, 1.045), (s * .40, -.215, 1.155), (s * .415, -.195, 1.175)], .008, "Skin", 8)
    # rear view mirrors: one at the top of the frame, one on each side
    for c, a in (((0, -.150, 1.386), 0), ((.468, -.166, 1.148), -56), ((-.468, -.166, 1.148), 56)):
        g.mx = move(*c) @ turn((0, 1, 0), -a) @ turn((1, 0, 0), 84)
        g.box((0, 0, 0), (.176, .056, .012), "KnobBlack", .006); g.quad((0, 0, .0062), .164, .046, "Mirror")
        g.box((0, .024, -.014), (.05, .014, .030), "DarkSteel", .002)
        g.mx = np.eye(4)
    g.item = 0


def main():
    os.makedirs(f"{ROOT}/models/a10", exist_ok=True)
    print("artwork"); kit.artwork(pictures)
    g = kit.geo()
    print("controls"); kit.controls(g)
    n0 = g.tris; print("airframe"); shell(g); print(kit.COUNT, n0 - sum(kit.COUNT.values()), g.tris - n0)
    kit.write(g, f"{ROOT}/models/a10/a10_cockpit", f"{ROOT}/data/cockpits/a10.json", eye=[0, 1.10, .66],
              hud=dict(c=[HUD_C[0], HUD_C[2], -HUD_C[1]], w=HUD_W, h=HUD_H, tilt=HUD_T))


if __name__ == "__main__":
    main()

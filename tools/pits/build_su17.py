"""Build the Su-17M4R's full cockpit from su17_layout.py.

    python build_su17.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/su17.glb, models/pits/su17.png and data/cockpits/full/su17.json. It takes the place of the node
Su17_Pit of models/su17.glb (the plain cockpit that everyone but the player keeps), so coaming, consoles, the K-36 seat,
stick and throttle are here too; the walls and the sight's glass stay that model's.
"""
import math
import types
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import jet_parts as P
import kit
import su17_layout as L
import soviet_parts as R
from geo import move, turn
from jet_parts import curve, rounded, soft, flat, slab
from kit import KINDS, LOOKS, MATS, SHELL, UV, picture, record
from soviet_parts import band, disc, on_face, seat
from su17_layout import D

np = kit.np
kit.start(L.LIGHTS, 4096)
art.RES = 3.4
kit.SOFTEN = .3
P.use(D)
R.use(types.SimpleNamespace(PANELS=L.PANELS, K=1.0))                   # the little pointers' scales are drawn in millimetres here
MATS["PitBlue"] = ("body", (166, 182, 176), .62, 0, SHELL)           # the cockpit's pale grey green
MATS["PitDark"] = ("body", (112, 126, 122), .65, 0, SHELL)
MATS["Coaming"] = ("body", (62, 63, 64), .94, 0, SHELL)
MATS["Ice"] = ("body", (70, 170, 214), .45, 0, 0)
MATS["Hose"] = ("body", (66, 66, 66), .9, 0, SHELL)
MATS["Tan"] = ("body", (190, 176, 140), .55, 0, SHELL)
MATS["PitGrip"] = ("body", (150, 160, 158), .5, 0, 0)


def pictures():
    picture("ball", band()); picture("card", art.compass_card(420, True)); picture("band", art.compass_band())
    for p in L.PANELS:
        for i in p["items"]:
            if i["kind"] == "dot":
                picture("sprite:" + i["id"], disc(i))


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def lampbut(g, p, i, m):
    """A round button that lights, in a ribbed black collar."""
    r = i["r"]
    g.lathe([(r + 2.8, 0), (r + 2.8, 4.2), (r + 2.0, 5.2), (r + .3, 5.2), (r + .3, 1)], "KnobBlack", seg=20, cap=(False, False))
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), r + 4, press=.003)
    g.lathe([(r, 1), (r, 6.4), (r * .8, 7.2)], "KnobBlack", seg=16, cap=(False, False))
    dome_quad(g, r * .86, 6.9, 8.6, i["glow"])


def dome_quad(g, r, z0, z1, glow):
    """A low coloured dome that lights up as a whole: a fan that takes one bright spot of the picture."""
    n = 16; u = UV["white"]; c = ((u[0] + u[2]) / 2, (u[1] + u[3]) / 2)
    ring = lambda k, z: [(r * k * math.cos(q * math.tau / n), r * k * math.sin(q * math.tau / n), z) for q in range(n)]       # noqa: E731
    v = ring(1, z0) + ring(.66, z0 + (z1 - z0) * .7) + [(0, 0, z1)]
    f = [(q, (q + 1) % n, n + (q + 1) % n, n + q) for q in range(n)] + [(n + q, n + (q + 1) % n, 2 * n) for q in range(n)]
    g.add(v, f, "Lit", 60, [c] * len(v), col=tuple(int(255 * x) for x in glow))


def domelamp(g, p, i, m):
    """A big signal lamp under a coloured glass dome."""
    r = i["r"]
    g.lathe([(r + 1.6, 0), (r + 1.6, 2.6), (r + .6, 3.4), (r - .2, 3.4), (r - .2, 1)], "DarkSteel", seg=18, cap=(False, False))
    g.item = record(dict(i, kind="lamp"), p, m, (0, 0, 0), max(5, r))
    dome_quad(g, r, 2.6, 5.4, i["glow"])


def azs(g, p, i, m):
    """An automatic switch: a slim steel lever with a white grip and a blue end."""
    g.lathe([(4.2, 0), (4.2, 1.6), (3.0, 2.2), (2.7, 3.8)], "DarkSteel", seg=6, smooth=20)
    g.item = record(dict(i, kind="toggle"), p, m, (0, 0, 2.5), 11, deg=[-24, 24], ax="x")
    g.lathe([(1.3, 2), (1.5, 6.5), (2.3, 8.5), (2.5, 15)], "Ivory", seg=8, smooth=60, cap=(False, False)); g.lathe([(2.5, 15), (2.5, 18.4), (1.4, 19.6)], "Ice", seg=8, smooth=60, cap=(False, True))


def fuelcap(g, p, i, m):
    """The fuel gauge's yellow middle."""
    r = i["r"]
    record(dict(i, kind="lamp"), None, m, (0, 0, 0), 5); kit.RECORDS.pop()
    g.lathe([(r, -.6), (r, .4), (r * .8, .9), (0.01, 1.0)], "Yellow", seg=22)


def throttle17(g, p, i, m):
    """The throttle: a grey lever out of a curved quadrant on the wall, a thick grip lying across it."""
    arc = [(-66 + 212 * k / 16, 26 - 20 * math.sin(math.pi * k / 16), 0) for k in range(17)]
    g.loft([[(x, y - 24, 0), (x, y - 24, 16), (x, y - 20, 20), (x, y - 2, 20), (x, y + 2, 16), (x, y + 2, 0)] for x, y, _ in arc], "PitBlue", 30, flip=True)
    g.loft([[(x, y - 13, 20.4), (x, y - 9, 20.4)] for x, y, _ in arc[1:-1]], "Void", 0, (False, False), False, flip=True)
    g.item = record(dict(i, kind="throttle"), p, m, (0, 0, 0), 30, travel=i["travel"], grab=[0, 18, 78])
    g.tube([(0, 8, 14), (0, 10, 34), (0, 16, 50)], [7, 7, 8], "DarkSteel", 10)
    sec = lambda z, a, b: [(a * math.cos(q * math.tau / 18), 18 + b * math.sin(q * math.tau / 18), z) for q in range(18)]       # noqa: E731
    g.loft([sec(46, 13, 15), sec(49, 17, 20), sec(56, 19, 22), sec(104, 19, 23), sec(112, 18, 21), sec(116, 12, 15)], "PitGrip", 60)
    for z in (64, 72, 80, 88):
        g.loft([sec(z - 1.2, 19.5, 23.2), sec(z + 1.2, 19.5, 23.2)], "Black", 60, (False, False))
    for x, y, r, mt, h in ((0, 28, 5, "KnobBlack", 6), (-8, 14, 4.4, "Red", 5), (8, 14, 4.4, "Ivory", 5)):           # radio, speed brakes, sight
        g.lathe([(r, 115), (r, 115 + h), (r * .7, 116 + h)], mt, (x, y, 0), 12)
    g.box((20, 18, 96), (6, 12, 14), "KnobBlack", 1.5)


def redarm(g, p, i, m):
    """The canopy's emergency handle: a long red arm along the sill, hinged behind."""
    g.lathe([(17, 0), (17, 20), (15, 23)], "PitBlue", (42, 0, 0), 22); g.lathe([(6, 23), (6, 25)], "DarkSteel", (42, 0, 0), 12)
    g.item = record(i, p, m, (0, 0, 0), 26, slide_out=i["travel"], grab=[-90, 0, 14])
    g.loft([[(x, y0 - w, z), (x, y0 + w, z), (x, y0 + w, z + 7), (x, y0 - w, z + 7)] for x, y0, w, z in ((36, 0, 10, 8), (0, 0, 9, 10), (-90, 0, 8, 15), (-168, 0, 8.6, 20), (-182, 0, 6, 21))], "RedPaint", 30, flip=True)


def beigelev(g, p, i, m):
    """The lever that lets the cockpit's pressure out: a beige block on an arm."""
    g.lathe([(9, 0), (9, 8), (7, 10)], "DarkSteel", seg=16)
    g.item = record(i, p, m, (0, 0, 8), 20, deg=[-a for a in i["swing"]], ax="z", grab=[0, -16, 14])
    g.box((0, -8, 14), (12, 24, 7), "Tan", 2); g.box((0, -22, 17), (24, 14, 15), "Tan", 4)


def canhandle(g, p, i, m):
    """The canopy's handle: a big black grip on a cranked arm."""
    g.lathe([(13, 0), (13, 7), (10, 10)], "DarkSteel", seg=20)
    g.item = record(i, p, m, (0, 0, 6), 28, deg=[-a for a in i["swing"]], ax="z", grab=[0, -6, 34])
    g.tube([(0, 0, 4), (0, -2, 20), (0, -4, 28)], [6, 5, 5], "Steel", 10)
    g.lathe([(6, -26), (9.5, -22), (11, -8), (11, 10), (9, 24), (4, 28)], "KnobBlack", (0, -4, 32), 16, axis="x", smooth=70)


def tagpull(g, p, i, m):
    """The emergency gear handle: a pale plate on a red grip."""
    g.item = record(i, p, m, (0, 0, 0), 20, slide_out=i["travel"], grab=[0, 4, 12])
    g.tube([(0, 0, -30), (0, 0, 8)], 3, "Steel", 8); g.box((0, 2, 12), (22, 34, 9), "RedPaint", 3); g.box((0, 2, 17), (16, 28, 1), "Ivory", .4)


def redtag(g, p, i, m):
    """The emergency pitot handle: a red plate that hangs from a steel rod."""
    g.lathe([(6, 0), (6, 4)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 0), 18, slide_out=i["travel"], grab=[0, -14, 10])
    g.tube([(0, 0, -30), (0, 0, 9)], 2.6, "Steel", 8)
    g.prism([(-8, 8), (8, 8), (9, -8), (9, -27), (6, -30), (-6, -30), (-9, -27), (-9, -8)][::-1], 6, 11, "RedPaint", bevel=1)


KINDS.update(lampbut=lampbut, domelamp=domelamp, azs=azs, fuelcap=fuelcap, throttle17=throttle17)
LOOKS.update(redarm=redarm, beigelev=beigelev, canhandle=canhandle, tagpull=tagpull, redtag=redtag)


# --- what everything stands on ----------------------------------------------------------------------------------------------
def back(g, f, pts, mat="PitBlue", deep=16, top=-1.0):
    g.mx = on_face(f); g.prism([(u, -v) for u, v in pts][::-1], -deep, top, mat, bevel=1); flat()


def extrude(sec, x0, x1, mat):
    """A section across the aircraft (points s, y) drawn out from x0 to x1."""
    a = sum(sec[k][0] * sec[(k + 1) % len(sec)][1] - sec[(k + 1) % len(sec)][0] * sec[k][1] for k in range(len(sec)))
    P.ring_loft([(x0, sec[::1 if a > 0 else -1]), (x1, sec[::1 if a > 0 else -1])], mat, 0)


def main_panel(g):
    U, V = L.U, L.V
    f = lambda q: [(U(x), -V(y)) for x, y in q]                            # noqa: E731
    back(g, L.MAIN, f([(251, 208), (270, 170), (302, 148), (340, 143), (432, 143), (432, 120), (816, 120), (940, 150), (950, 190), (950, 655), (251, 655)]), "PitDark", 14, -.5)
    # a dark board closes the gap between the sight and the starboard side, as the sheet behind the real one's screen
    back(g, L.MAIN, f([(716, 126), (806, 126), (930, 156), (938, 192), (938, 326), (716, 326)]), "PitDark", 6, 3.0)
    back(g, L.LP, [(161, 60), (150, 26), (124, 21), (76, 51), (35, 156), (-3, 220), (-3, 381), (161, 381)], "PitDark", 16)
    back(g, L.RP_, [(-3, -3), (85, -3), (110, 14), (125, 39), (125, 229), (-3, 229)], "PitBlue", 16)
    back(g, L.TLP, [(-2, -3), (103, -3), (103, 170), (-2, 170)], "PitBlue", 24, 6)
    back(g, L.PED, [(-58, -4), (58, -4), (58, 70), (-58, 70)], "PitBlue", 20, 4)
    # the sight's box with the padded grip over its window, and the two arms that carry it
    g.mx = on_face(L.HUDB)
    g.box((-22, -73, -35), (212, 146, 74), "Black", 4); g.box((103, -93, -30), (34, 106, 92), "Black", 3)
    g.tube([(-52, -50, 10), (-52, -20, 20), (-44, -11, 23), (0, -10, 24), (44, -11, 23), (52, -20, 20), (52, -50, 10)], 8, "Rubber", 12)
    for s in (-1, 1):
        g.box((s * 76 - 8, -154, -44), (26, 20, 40), "PitDark", 3)
    flat()
    # the television screen's housing
    g.mx = on_face(L.TV)
    sh = [(6, 3), (152, -7), (161, -17), (161, -127), (152, -137), (6, -137), (-3, -128), (-3, -6)]
    big = lambda e, z: [(79 + (x - 79) * e, -67 + (y + 67) * e, z) for x, y in sh]                # noqa: E731
    g.loft([big(.90, -74), big(.97, -60), big(1.0, -20), big(1.0, 18), big(.985, 20), big(.955, 19), big(.93, 12.4)], "Black", 35, flip=False)
    flat()


def lip():
    """The edge of the glare shield, a smooth line from the port sill over all the instruments to the starboard one."""
    U, V, M = L.U, L.V, L.MAIN
    q = lambda px, py: M.at(U(px), -V(py), .002)                             # noqa: E731
    LP = L.LP
    return soft([np.array(D(4.115, .876, -.353)), LP.at(27, 150), LP.at(58, 46), LP.at(108, 8), LP.at(150, 2), q(282, 158), q(312, 138), q(350, 128), q(400, 108), q(450, 82), q(500, 64), q(560, 55), q(613, 53), q(666, 55), q(730, 66), q(790, 86), q(850, 108), q(910, 122), q(965, 140), np.array(D(4.000, .985, .326)), np.array(D(4.050, .915, .345)), np.array(D(4.115, .876, .353))], 96, .034)


def coaming(g):
    """The glare shield: from that edge forward and down to the foot of the windscreen."""
    Q = lip(); n = len(Q)
    mid = np.array((0, 0, .88 + L.GROUND))
    out = []
    for p in Q:
        d = np.array((p[0], 0, max(p[2] - mid[2], .02))); out.append(p + d / np.linalg.norm(d) * .008)
    aft = [.004 if k in (0, n - 1) else .020 for k in range(n)]
    # a dark curtain behind the instruments, so that no daylight comes in under the shield
    g.loft([[tuple(p + np.array((0, .030, -.002))) for p in Q], [(p[0], p[1] + .045, min(p[2], .80 + L.GROUND)) for p in Q]], "Coaming", 0, (False, False), False, flip=True)
    A = lambda pts, f: [tuple(p - np.array((0, f(k), 0))) for k, p in enumerate(pts)]                 # noqa: E731
    rows = [A(Q, lambda k: -.03), A(Q, lambda k: -.02), A(Q, lambda k: aft[k]), A(out, lambda k: aft[k]), A(out, lambda k: -.03)]
    for x, wide, high, base in ((3.80, .90, .82, .875), (3.70, .845, .62, .875), (3.57, .765, .42, .875), (3.44, .69, .24, .870), (3.36, .62, .10, .862), (3.33, .58, .04, .855)):
        rows.append([D(x, base + max(p[2] - L.GROUND - .875, 0) * high, p[0] * wide) for p in out])
    v = [p for r in rows for p in r]
    f = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)]
    g.add(v, f, "Coaming", 50)
    # the sight: the lens in its ring, the frame of the glass (the glass itself is the aircraft's)
    c = D(3.92, 1.118, 0)
    g.lathe([(.072, -.05), (.072, .004), (.068, .012), (.060, .012), (.055, .002)], "DarkSteel", c, 52, cap=(False, False)); g.lathe([(.056, .003), (.0, .008)], "Void", c, 52)
    g.box(D(3.935, 1.100, 0), (.21, .17, .036), "Black", .008)


def hud(g):
    (xt, yt), (xb, yb), hw = (4.07, 1.375), (3.92, 1.125), .115               # tools/jets/office.py hud()
    at = lambda u, q, f=0.0: D(xb + (xt - xb) * q + f, yb + (yt - yb) * q, u)       # noqa: E731
    m = 10
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q) for u, q in rim], .0036, "Black", 10)
    # the glass stands in two black cheeks that rise from the box; rubber boots where they go into the shield
    for s in (-1, 1):
        e = s * (hw + .007)
        thin = lambda q: max(min(1, (.90 - q) / .42), .06)                       # noqa: E731, it runs out in the rim
        sec = lambda q, a, b: [at(s * hw + (s * .007 + t) * thin(q), q, f) for t, f in rounded([(-.005, a), (.005, a), (.005, b), (-.005, b)], .003 * thin(q))]        # noqa: E731, B023
        g.loft([sec(q, (-.004 - .026 * (1 - k) ** 1.3) * z, (.005 + .055 * (1 - k) ** 1.5) * z) for q, k, z in ((-.20, 0, 1), (-.05, 0, 1), (.08, .06, 1), (.2, .2, 1), (.32, .38, 1), (.44, .57, 1), (.56, .75, .9), (.68, .88, .75), (.80, .97, .5), (.88, 1, .2))], "Black", 50, flip=False)
        boot = lambda q, k: [at(e + a * (.006 + k), q, f) for a, f in rounded([(-1, -.034 - k), (1, -.034 - k), (1, .066 + k), (-1, .066 + k)], .006)]       # noqa: E731, B023
        g.loft([boot(-.17, .011), boot(-.08, .010), boot(-.045, .006), boot(-.03, .001)], "Coaming", 50, flip=False)
        g.lathe([(.007, -.006), (.007, .006)], "DarkSteel", at(e + s * .004, .12, .012), 12, axis="x", cap=(True, True))
        g.tube([at(e, .05, .02), D(3.955, 1.168, s * .162)], .005, "DarkSteel", 8)                 # carries the two lamps
    # the gun camera, a grey can on a bracket at starboard, its cable into the shield
    x, y, z = 3.990, 1.245, .152
    g.tube([D(x, y, z), D(x - .090, y, z)], .020, "PitGrip", 24)
    for q, r, mt in ((.004, .0212, "DarkSteel"), (-.020, .0208, "DarkSteel"), (-.066, .0208, "DarkSteel")):
        g.tube([D(x + q, y, z), D(x + q - .006, y, z)], r, mt, 24)
    g.tube([D(x + .009, y, z), D(x + .003, y, z)], .012, "Black", 16); g.tube([D(x - .089, y, z), D(x - .100, y, z)], .014, "Black", 16)
    g.box(D(x - .040, y - .026, z), (.018, .040, .014), "DarkSteel", .002)
    g.tube([D(x - .040, y - .030, z), D(x - .036, y - .055, z - .008), D(x - .030, y - .085, z - .026)], .006, "DarkSteel", 8)
    g.tube([tuple(q) for q in curve([D(x + .008, y - .010, z + .008), D(x + .022, y - .045, z + .020), D(x - .010, y - .110, z + .030), D(x - .050, y - .160, z + .030)], 6)], .0035, "Rubber", 8)


def consoles(g):
    f = .33
    for s in (-1, 1):
        q = lambda *p: [(s * a, b) for a, b in p]                                   # noqa: E731, B023
        up, low = L.TOP, L.TOP - L.DEEP / 1000 * math.cos(math.radians(L.SLOPE)); i = L.OUTER - L.DEEP / 1000 * math.sin(math.radians(L.SLOPE))
        extrude(q((i, low), (L.OUTER, up), (.460, up), (.460, f), (i, f)), L.CA - .004, L.CB + .004, "PitBlue")
        extrude(q((i, .47), (.436, .50), (.4365, .62), (.460, .62), (.460, f), (i, f)), L.CB + .004, 5.09, "PitBlue")
        extrude(q((L.OUTER - .004, up - .01), (L.WS + .001, L.WY), (L.WS + .016, L.WY), (L.OUTER + .012, up - .01)), 4.105, 5.09, "PitBlue")            # the wall above, leaning in towards the sill
        # shoulders: from the panel's lower corner to the console, and the foot wells' sides
        a, b = (L.LP.at(158, 380), L.LP.at(0, 380)) if s < 0 else (L.RP_.at(0, 228), L.RP_.at(122, 228))
        e, h = np.array(D(L.CA, low, s * i)), np.array(D(L.CA, up, s * L.OUTER))
        k = [tuple(a), tuple(b), tuple(h), tuple(e)]
        up_ = np.cross(np.array(k[1]) - np.array(k[0]), np.array(k[2]) - np.array(k[0]))[2] > 0
        g.add(k, [(0, 1, 2), (0, 2, 3)] if up_ else [(2, 1, 0), (3, 2, 0)], "PitBlue", 0)
        g.loft([[D(x, y, s * u) for u, y in ((.226, .325), (.236, .402), (.45, .402))] for x in (3.56, L.CA + .03)], "Floor", 0, (False, False), False, flip=s > 0)       # over the belly's round corner
        side = [D(3.66, .80, s * .30), (L.LP.at(158, 200) if s < 0 else L.RP_.at(0, 60)), k[0], k[3]]            # the foot wells' outer walls, down from those corners
        side = [np.array(p, float) for p in side]; side.append(np.array(D(L.CA + .02, low, s * (i + .004))))          # it ends inside the console: two sheets in one plane flicker
        g.loft([[tuple(p) for p in side], [(p[0], p[1], f + L.GROUND) for p in side]], "PitDark", 0, (False, False), False, flip=s > 0)
        for x in (4.30, 4.55, 4.78):
            g.lathe([(.0045, 0), (.0045, .002), (.003, .003)], "DarkSteel", D(x, .47, s * (i - .0005)), 8, axis="x", cap=(True, True))
        g.mx = move(*D(3.64, .47, s * .135)) @ turn((1, 0, 0), 62)                # rudder pedals: a pierced plate
        g.box((0, 0, 0), (.105, .170, .010), "DarkSteel", .003); g.box((0, .09, .012), (.110, .02, .02), "Steel", .004)
        for a_ in (-1, 0, 1):
            for b_ in (-1, 0, 1):
                g.box((a_ * .030, b_ * .046, .0055), (.012, .030, .002), "Void", .0008)
        flat(); g.tube([D(3.66, .42, s * .135), D(3.63, .34, s * .135)], .010, "DarkSteel", 8)
    g.box(D(4.42, .325, 0), (.92, 1.5, .012), "Floor"); g.box(D(3.56, .58, 0), (.62, .02, .52), "PitDark")
    for s in (-1, 1):                                                                # slotted plates in the foot wells
        for x in (3.84, 4.02, 4.20):
            for k in range(3):
                g.box(D(x, .3325, s * (.105 + .035 * k)), (.015, .12, .003), "Void", .001)
    # the pedestal under the panel and the lead of the oxygen hose
    slab([(4.066, .65), (4.075, .55), (4.03, .33), (3.70, .33), (3.70, .72), (4.02, .73)], -.060, .060, "PitDark")
    g.tube([tuple(q) for q in curve([D(5.02, .50, -.36), D(4.93, .60, -.33), D(4.84, .645, -.30), D(4.79, .60, -.25), D(4.83, .52, -.225)], 5)], .016, "Hose", 10); g.tube([D(4.70, .605, -.33), D(4.705, .66, -.31)], .020, "Steel", 12)
    c = D(3.955, 1.262, -.226)                          # its arm comes from the sight's port cheek
    g.tube([(c[0] + .040, c[1] + .010, c[2] - .023), (c[0] + .068, c[1] + .010, c[2] - .023), D(3.965, 1.205, -.121)], .0055, "DarkSteel", 12)
    g.box((c[0] + .047, c[1] + .010, c[2] - .023), (.005, .016, .024), "DarkSteel", .002)
    # the walls between the ledge and the wide lower part
    for s in (-1, 1):
        w = [(4.02, .328, .860), (4.1, .334, .868), (4.2, .341, .878), (4.4, .349, .899), (4.6, .353, .921), (4.8, .356, .942), (5.0, .358, .956), (5.09, .359, .960)]
        g.loft([[D(x, L.WY - .002, s * (L.WS + .002)) for x, k, _ in w], [D(x, L.WY + .010, s * k) for x, k, _ in w], [D(x, max(y - .004, L.WY + .014), s * k) for x, k, y in w]], "PitBlue", 40, (False, False), False, flip=s < 0)


def behind(g):
    """The wall behind the seat."""
    slab([(5.082, .94), (5.10, .95), (5.10, .34), (5.082, .34)], -.40, .40, "PitDark")


def stick(g):
    """The control stick: a tall grey post with a gaiter, black at the grip, a wide grey head with its buttons, the brake
    lever in front of it. It follows the pilot's hand."""
    x = 4.27
    g.lathe([(.078, .0), (.074, .012), (.052, .030), (.056, .038), (.034, .056)], "Rubber", D(x, .33, 0), 24)
    m = move(*D(x, .34, 0)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[8, 9])
    g.lathe([(27, 30), (27, 120), (25, 200), (23, 214)], "PitGrip", seg=22); g.tube([(0, 0, 210), (0, -4, 236), (0, -2, 256)], [16, 15, 17], "DarkSteel", 14)
    sec = lambda z, dx, dy, a, b: [(dx + a * c * (abs(c) ** -.25 if abs(c) > .01 else 1), dy + b * k * (abs(k) ** -.25 if abs(k) > .01 else 1), z) for c, k in ((math.cos(q * math.tau / 20), math.sin(q * math.tau / 20)) for q in range(20))]      # noqa: E731
    g.loft([sec(250, 0, -4, 16, 18), sec(258, 0, -6, 24, 26), sec(266, 0, -4, 22, 24), sec(276, 0, 0, 17, 20), sec(318, 0, 5, 17, 21), sec(352, 0, 8, 17, 21)], "KnobBlack", 55)
    g.loft([sec(350, 0, 8, 16, 20), sec(356, 0, 8, 19, 22), sec(396, 0, 8, 20, 22), sec(410, 0, 8, 26, 23), sec(420, 0, 9, 40, 23), sec(446, 0, 10, 43, 23), sec(455, 0, 10, 39, 20), sec(460, 0, 10, 28, 13)], "PitGrip", 55)
    face = 8 - 24.5
    for dx, z, r, mt, h in ((-26, 434, 9, "Red", 6), (26, 434, 8, "Ivory", 6), (-24, 412, 8, "KnobBlack", 8)):                  # autopilot off, bring her level, the mark's little stick
        g.lathe([(r + 2, face - 2), (r + 2, face + 6)], "KnobBlack", (dx, 0, z), 18, axis="y", cap=(True, True)); g.lathe([(r * .8, face - h), (r, face - h + 2), (r, face)], mt, (dx, 0, z), 16, axis="y", cap=(True, True))
    for k, (r, d) in enumerate(((14, 3), (11.4, 6), (8.6, 8.4), (5.4, 10))):                                                    # the trim's ribbed hat
        g.lathe([(r, face - d), (r, face + 4)], "KnobBlack" if k % 2 == 0 else "KnobGrey", (0, 0, 434), 22, axis="y", cap=(True, True))
    g.box((4, face + 1.6, 386), (12, 4, 40), "Ivory", 2); g.box((4, face - .8, 384), (6, 2, 20), "Void", .5)
    for k in range(5):
        g.box((4, face - 1.8, 377 + 3.6 * k), (5.4, 1.6, 1.6), "KnobGrey", .3)
    g.tube([(-2, 34, 436), (-2, 46, 424), (-2, 44, 396), (-2, 32, 362)], [4, 5, 5, 3.4], "DarkSteel", 8)                        # trigger under its guard
    g.tube([(-20, 12, 366), (-34, 20, 340), (-37, 22, 304), (-26, 14, 268)], [3.4, 5, 5, 4], "Steel", 8, flat=.6)                # wheel brake lever
    flat()


def fixings(g):
    """Screws, turn-lock heads and the black louvres of the lamps."""
    for p in L.PANELS:
        g.mx = kit.frame(p)
        for u, v, w, h in p.get("louvres", ()):
            g.box((u, -v, .4), (w + 3, h + 3, .8), "Bezel", .3)
            n = max(3, round(h / 9))
            for k in range(n):
                y = -v + h / 2 - (k + .5) * h / n
                g.box((u, y, 1.2), (w, h / n * .62, 1.6), "Void", .2); g.box((u, y + h / n * .36, 2.0), (w, h / n * .22, 2.4), "KnobBlack", .3)
        for u, v in p.get("bolts", ()):
            g.lathe([(6, 0), (6, 3), (5.2, 3.8), (3, 3.8), (3, 3.2)], "PitDark", (u, -v, 0), 18)
        if p["id"] in ("m_left", "m_mid", "m_col3", "m_right", "korr", "light", "pin", "navw", "chk", "elec", "azsw", "kkr", "vpu", "ccd", "oxy", "cabin", "flapsp"):
            for u in (5, p["w"] - 5):
                for v in (5, p["h"] - 5):
                    if not p["shape"]:
                        g.lathe([(3.2, 0), (3.2, 1.2), (2.4, 1.9)], "DarkSteel", (u, -v, 0), 8)
    flat()


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .6; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, coaming, hud, consoles, behind, stick, lambda g: seat(g, D, 1.02, .18), fixings):
        flat()
        part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/su17", f"{ROOT}/data/cockpits/full/su17.json", cell=.16)


if __name__ == "__main__":
    main()

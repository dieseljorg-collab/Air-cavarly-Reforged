"""Build the Tornado GR.1's full front cockpit from tornado_layout.py.

    python build_tornado.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/tornado.glb, models/pits/tornado.png and data/cockpits/full/tornado.json. It takes the place of the
node Tornado_Pit of models/tornado.glb (the plain cockpit that everyone but the player keeps); the glass of the head-up
display and the canopy stay that model's.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import tornado_layout as L
import jet_parts as P
import kit
from tornado_layout import D
from geo import inset, move, turn
from jet_parts import flat
from kit import KINDS, LOOKS, MATS, SHELL, picture, record
np = kit.np

kit.start(L.LIGHTS, 4096)
art.RES = 3.0
kit.SOFTEN = .3
P.use(D)
MATS["PitGrey"] = ("body", (166, 176, 183), .66, 0, SHELL)           # the painted metal everything is screwed to
MATS["PitDark"] = ("body", (120, 128, 134), .7, 0, SHELL)
MATS["Coaming"] = ("body", (66, 67, 68), .93, 0, SHELL)
MATS["ShieldBlk"] = ("body", (72, 73, 75), .62, 0, SHELL)
MATS["Bow"] = ("body", (92, 95, 98), .7, 0, SHELL)
MATS["Olive"] = ("body", (104, 106, 84), .95, 0, SHELL)
MATS["RedPaint"] = ("body", (206, 60, 40), .45, 0, SHELL)
MATS["Hose"] = ("body", (92, 94, 88), .9, 0, SHELL)
MATS["Strap"] = ("body", (92, 108, 138), .95, 0, SHELL)


def slab(prof, s0, s1, mat, smooth=0):
    """A side view (drawing points x, y) drawn out from s0 to s1, its faces outward."""
    a = sum(prof[k][0] * prof[(k + 1) % len(prof)][1] - prof[(k + 1) % len(prof)][0] * prof[k][1] for k in range(len(prof)))
    if (a > 0) == (s1 > s0):
        prof = prof[::-1]
    r = [[D(x, y, s) for x, y in prof] for s in (s0, s1)]
    P.g.loft(r, mat, smooth, (False, False)); P.cap(r[0], mat, True); P.cap(r[1], mat, False)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def rounded(z, dx, dy, a, b, n=16, k=.25):
    """A soft-cornered ring of points."""
    out = []
    for q in range(n):
        c, s = math.cos(q * math.tau / n), math.sin(q * math.tau / n)
        out.append((dx + a * c * (abs(c) ** -k if abs(c) > .01 else 1), dy + b * s * (abs(s) ** -k if abs(s) > .01 else 1), z))
    return out


def throttles(g, p, i, m):
    """One of the two throttles: broad ribbed grips side by side. They slide forward through a long slot."""
    out = -1 if i["e"] == 1 else 1
    g.box((0, 58, .3), (7, 190, .8), "Void")
    for s in (-1, 1):
        g.box((s * 9, 58, .8), (9, 196, 1.6), "DarkSteel", .6)
    g.item = record(dict(i, kind="throttle"), p, m @ turn((0, 0, 1), 90), (0, 0, 0), 24, travel=i["travel"], grab=[0, 0, 78])
    g.box((0, 0, 30), (6, 26, 74), "DarkSteel", 1.5)
    x = out * 4
    g.loft([rounded(62, x, 0, 17, 18), rounded(66, x, 0, 20, 25), rounded(78, x, 0, 20.5, 28), rounded(90, x, -2, 19.5, 26), rounded(97, x, -4, 16, 20), rounded(99, x, -4, 11, 14)], "KnobBlack", 55)
    for q in range(5):
        g.box((x, 14 - 9 * q, 98.6 - abs(q - 2) * .7), (26, 2.4, 2.2), "KnobGrey", .6)
    if out < 0:                                          # air brake and manoeuvre switches at the thumb of the left hand
        g.lathe([(4.6, 0), (4.6, 5), (3.4, 6.5)], "KnobGrey", (x + 4, -29, 82), 12); g.box((x - 8, -26, 84), (9, 9, 8), "KnobGrey", 2)
    else:
        g.lathe([(7, -5), (7.6, -4), (7.6, 4), (7, 5)], "KnobGrey", (x + 21, 4, 80), 16, axis="y", cap=(True, True)); g.lathe([(4.2, 0), (4.2, 4), (3, 5.5)], "Red", (x + 6, -27, 84), 12)


def slider(g, p, i, m):
    """The lever for the wings: a bent black handle on a rail; it runs forward and aft."""
    g.box((0, 50, .3), (6, 150, .8), "Void")
    for s in (-1, 1):
        g.box((s * 7.5, 50, .8), (7, 154, 1.6), "DarkSteel", .6)
    g.item = record(dict(i, kind="throttle"), p, m @ turn((0, 0, 1), 90), (0, 0, 0), 20, travel=i["travel"], grab=[0, 0, 40])
    g.box((0, 0, 16), (5, 20, 36), "Steel", 1)
    g.loft([rounded(30, 0, -4, 8, 24, 14), rounded(36, 0, 0, 10, 30, 14), rounded(48, 1, 8, 10, 25, 14), rounded(56, 2, 14, 8, 16, 14), rounded(58, 2, 14, 5, 11, 14)], "KnobBlack", 55)
    g.box((0, -18, 37), (14, 2, 3), "White", .5)


def taxi(g, p, i, m):
    """The taxi nozzle lever: a flat paddle at the front of the throttle box."""
    g.box((0, 0, 2), (40, 34, 4), "DarkSteel", 1)
    g.item = record(i, p, m, (-12, 8, 5), 22, deg=[-a for a in i["swing"]], ax="z", grab=[18, -16, 10])
    g.lathe([(8, 0), (8, 6), (6, 8)], "Steel", (-12, 8, 4), 16)
    g.loft([[(x, y, 6), (x, y + w, 6), (x, y + w, 13), (x, y, 13)] for x, y, w in ((-14, 2, 13), (6, 0, 14), (16, -12, 16), (26, -34, 18), (31, -36, 14))], "KnobGrey", 30, flip=True)


def flapbar(g, p, i, m):
    """The flap lever: a cross bar on an arm out of its slot."""
    g.box((0, 0, .4), (7, 84, .8), "Void")
    for s in (-1, 1):
        g.box((s * 9, 0, .9), (9, 92, 1.8), "DarkSteel", .6)
    g.item = record(i, p, m, (0, 0, -34), 24, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 62])
    g.box((0, 0, 0), (5, 14, 60), "Steel", 1)
    g.loft([[(x, y * k, 32 + z * k) for y, z in [(9 * math.cos(q * math.tau / 14), 7 * math.sin(q * math.tau / 14)) for q in range(14)]] for x, k in ((-23, .6), (-21, .95), (-14, 1), (14, 1), (21, .95), (23, .6))], "KnobBlack", 55)


def cover(g, p, i, m):
    """A guard hinged at its upper edge, and the switch it keeps from being touched."""
    for s in (-1, 1):
        g.box((s * 7, 12, 3), (2, 6, 6), "DarkSteel", .5)
    g.lathe([(4, 0), (4, 2), (2.4, 3.4), (1.6, 9), (2.0, 10), (.4, 10.6)], "Steel", (0, -4, 0), seg=12)
    g.item = record(i, p, m, (0, 13, 4), 13, deg=list(i["swing"]), ax="x", grab=[0, -11, 12])
    sec = lambda y, w, h: [(x, y + 13, z + 4) for x, z in ((-w, 0), (w, 0), (w, h - 2), (w - 2, h), (-w + 2, h), (-w, h - 2))]          # noqa: E731
    col = i.get("col", "RedPaint")
    if col == "Orange":                                  # yellow and black
        ys = [1, -4, -9, -14, -19, -24, -28]
        for k in range(6):
            g.loft([sec(ys[k], 6.4, 10), sec(ys[k + 1], 6.4, 10.4)], "Black" if k % 2 else "Orange", 25)
    else:
        g.loft([sec(1, 6, 4), sec(-5, 6.4, 10), sec(-21, 6.4, 11), sec(-28, 6, 7)], col, 25)


def gear_t(g, p, i, m):
    """The undercarriage lever: a flat arm with a ribbed black wheel."""
    g.box((0, 0, .5), (10, 62, 1), "Void")
    for s in (-1, 1):
        g.box((s * 6.2, 0, 1), (1.6, 64, 2), "Steel")
    g.item = record(i, p, m, (0, 0, -14), 24, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 52])
    g.box((0, 0, 14), (5, 13, 58), "Steel", 1.5)
    g.lathe([(12, -8), (14, -6), (14, 6), (12, 8)], "KnobBlack", (0, 0, 52), 28, axis="x", cap=(True, True))
    for x in (-4, 0, 4):
        g.lathe([(14.6, x - .9), (14.6, x + .9)], "White", (0, 0, 52), 28, axis="x", cap=(True, True))


def bands(g, a, b, r, n, turnup=0.0):
    """A round handle in yellow and black from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    for k in range(n):
        g.tube([tuple(a + (b - a) * k / n), tuple(a + (b - a) * (k + 1) / n)], r, "Black" if k % 2 else "Orange", 12, cap=k in (0, n - 1))


def hub(g, p, i, m):
    """The emergency gear handle: a striped arm out of a round boss. Pull."""
    g.lathe([(20, 0), (20, 5), (18, 8), (15, 8)], "ShieldBlk", seg=32, cap=(False, True))
    g.item = record(i, p, m, (0, 0, 0), 28, slide_out=i["travel"], grab=[-20, -24, 18])
    g.lathe([(14, -30), (14, 12), (12, 16), (4, 17)], "KnobBlack", seg=28)
    q = math.radians(i["ang"]); bands(g, (-8 * math.sin(q), -8 * math.cos(q), 13), (-66 * math.sin(q), -66 * math.cos(q), 16), 6, 8)


def brakeh(g, p, i, m):
    """The brake handle: a striped arm that turns on a round boss from NORMAL over EMERGENCY to PARK."""
    g.lathe([(27, 0), (27, 5), (24, 8), (17, 8)], "ShieldBlk", seg=32, cap=(False, True))
    g.item = record(i, p, m, (0, 0, 0), 30, deg=list(i["swing"]), ax="z", grab=[0, 40, 16])
    g.lathe([(14, 6), (14, 14), (12, 18), (4, 19)], "KnobBlack", seg=28); bands(g, (0, 8, 14), (0, 68, 17), 6, 8)


def gang(g, p, i, m):
    """The bar under the nine switches of the rapid take-off panel, on two arms from its upper edge."""
    w, h = i["w"] / 2, i["h"]
    for s in (-1, 1):
        g.lathe([(5, -4), (5, 4)], "Steel", (s * (w + 4), 0, 8), 14, axis="x", cap=(True, True)); g.lathe([(3.4, 4), (3.4, 9)], "DarkSteel", (s * (w + 4), 0, 8), 6, axis="x", cap=(True, True)) if s > 0 else None
    g.item = record(i, p, m, (0, 0, 8), 20, deg=[-i["swing"][0], -i["swing"][1]], ax="x", grab=[0, -h, 6])
    for s in (-1, 1):
        g.box((s * (w + 2), -h / 2, 8), (3, h, 8), "Steel", .8)
    g.lathe([(4.4, -w - 3), (4.4, w + 3)], "KnobGrey", (0, -h, 8), 14, axis="x", cap=(True, True))


def jett(g, p, i, m):
    """The two handles at the port wall, lying along it: striped for the canopy's rockets, black for its jack."""
    g.box((-12, -8, 7), (28, 60, 14), "DarkSteel", 3)
    for y in (6, -22):
        g.lathe([(4, 14), (4, 16), (3, 17)], "Steel", (-16, y, 0), 6)
    g.item = record(i, p, m, (0, 0, 0), 30, slide_out=i["travel"], grab=[8, 14, 20])
    if i["col"]:
        pts = [(4, -46, 14), (12, -48, 22), (15, -36, 27), (15, 30, 29), (12, 44, 24), (4, 46, 16)]
        for k in range(len(pts) - 1):
            a, b = pts[k], pts[k + 1]; n = 5 if k == 2 else 1
            for q in range(n):
                f = lambda t: tuple(a[c] + (b[c] - a[c]) * t for c in range(3))           # noqa: E731, B023
                g.tube([f(q / n), f((q + 1) / n)], 6.5, "Black" if (k + q) % 2 else "Orange", 12)
    else:
        g.loft([[(x + dx, y, z + dz) for dx, dz in ((-7, 0), (7, 0), (8, 6), (5, 11), (-5, 11), (-8, 6))] for y, x, z in ((-46, 6, 12), (-30, 10, 16), (20, 12, 19), (50, 12, 22), (56, 12, 24))], "KnobBlack", 40, flip=True)


def canh(g, p, i, m):
    """The canopy's handle: a crank with a roller that swings along the sill."""
    g.lathe([(13, 0), (13, 5), (10, 8)], "Steel", seg=24); g.box((0, 0, 1), (52, 13, 2), "Steel", 1)
    g.item = record(i, p, m, (0, 0, 5), 26, deg=[-a for a in i["swing"]], ax="z", grab=[0, 44, 18])
    g.loft([[(-w, y, z0), (w, y, z0), (w, y, z0 + 6), (-w, y, z0 + 6)] for x, y, w, z0 in ((1, -6, 7, 5), (1, 14, 5.5, 6), (1, 34, 5.5, 9), (1, 48, 7, 10))], "Steel", 30, flip=False)
    g.lathe([(9, 0), (10.5, 2), (10.5, 20), (9, 23), (4, 24)], "KnobBlack", (0, 42, 12), 24)


KINDS.update(throttles=throttles, slider=slider)
LOOKS.update(taxi=taxi, flapbar=flapbar, cover=cover, gear_t=gear_t, hub=hub, brakeh=brakeh, gang=gang, jett=jett, canh=canh)


# --- what everything stands on ----------------------------------------------------------------------------------------------
def on_face(f):
    """A plane of the layout as a drawing frame in millimetres: x right, y up, z out of it."""
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = f.r / 1000, f.u / 1000, f.n / 1000, f.o
    return m


def back(g, f, pts, mat="PitGrey", deep=14, top=-.4, bevel=1.5):
    """A plate behind a group of panels; pts in the points of the picture."""
    q = [f.mm(x, y) for x, y in pts]; q = [(u, -v) for u, v in q]
    if sum(q[k][0] * q[(k + 1) % len(q)][1] - q[(k + 1) % len(q)][0] * q[k][1] for k in range(len(q))) < 0:
        q.reverse()
    g.mx = on_face(f); g.prism(q, -deep, top, mat, bevel=bevel); flat()


def curve(pts, n):
    """More points on a smooth line through the given ones."""
    p = [np.array(q, float) for q in pts]; p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]; out = []
    for k in range(1, len(p) - 2):
        a, b, c, d = p[k - 1:k + 3]
        out += [.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3) for t in (j / n for j in range(n))]
    return out + [p[-2]]


def even(pts, n):
    """n points at equal steps along a line."""
    p = np.array(pts); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    return [np.array([np.interp(t, d, p[:, c]) for c in range(3)]) for t in np.linspace(0, d[-1], n)]


def screw(g, f, u, v, z=0.0, r=3.0):
    g.mx = on_face(f); g.lathe([(r, z), (r, z + 1.2), (r * .7, z + 1.9)], "DarkSteel", (u, -v, 0), 10); flat()


def main_panel(g):
    C1, C2 = L.C1, L.C2
    back(g, C1, [(52, 730), (374, 580), (655, 440), (1060, 440), (1250, 520), (1668, 742), (1668, 1118), (1562, 1118), (1540, 1160), (1540, 1312), (1120, 1312), (1120, 1440), (592, 1440), (592, 1312), (250, 1312), (250, 1366), (182, 1366), (176, 1150), (160, 1112), (52, 1112)])
    back(g, C2, [(806, 168), (1166, 168), (1166, 640), (1130, 676), (842, 676), (806, 640)], deep=20, top=-1)
    # the handle that moves the pedals
    g.mx = on_face(C1); u, v = C1.mm(215, 1338); g.lathe([(6, -1), (6, 3)], "DarkSteel", (u, -v, 0), 14); g.box((u, -v, 8), (21, 11, 8), "KnobBlack", 3); flat()
    for x, y in ((150, 700), (640, 500), (1080, 520), (1130, 890), (1650, 1100), (1050, 1322), (662, 1322)):
        screw(g, C1, *C1.mm(x, y))
    for x, y in ((820, 262), (820, 380), (820, 560), (1152, 262), (1152, 380), (1152, 560)):
        screw(g, C2, *C2.mm(x, y))
    # the head-up display's body behind its controls, and the cover over the map, folded up
    g.mx = on_face(C1); a, b = C1.mm(668, 474), C1.mm(1054, 684)
    g.box(((a[0] + b[0]) / 2, -(a[1] + b[1]) / 2, 11), (b[0] - a[0] + 3, b[1] - a[1] + 3, 76), "ShieldBlk", 3)
    c, d = C1.mm(674, 690), C1.mm(1046, 916)
    q = kit.circle(0, 0, 1, 4)
    w, h, x, y = d[0] - c[0], d[1] - c[1], (c[0] + d[0]) / 2, -(c[1] + d[1]) / 2
    r = 11; out = [(x + sx * (w / 2 - r) + r * math.cos(t), y + sy * (h / 2 - r) + r * math.sin(t)) for sx, sy, k in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)) for t in [(k + j / 5) * math.pi / 2 for j in range(6)]]
    g.prism(out, 0, 20, "ShieldBlk", bevel=3); g.prism(inset(out, 7), 19, 20.6, "Black", bevel=1)
    for s in (-1, 1):
        g.lathe([(5, -14), (5, 14)], "DarkSteel", (x + s * 48, y - h / 2 - 1, 14), 16, axis="x", cap=(True, True)); g.box((x + s * 48, y - h / 2 - 8, 9), (20, 14, 7), "DarkSteel", 1.5)
    g.box((x, y - h / 2 + 22, 21), (54, 13, 3), "DarkSteel", 1.2)
    flat()
    # under the panels: the wells for the legs, the pedestal's sides
    for s in (-1, 1):
        slab([(3.80, .30), (3.945, .236), (3.98, .13), (3.45, .13), (3.45, .62), (3.835, .64)], s * .114, s * .108, "PitDark")
        slab([(3.42, .125), (4.00, .125), (4.00, .41), (3.835, .640), (3.78, .80), (3.42, .80)], s * .306, s * .312, "PitDark")
    slab([(3.958, .24), (3.990, .125), (3.60, .125), (3.70, .24)], -.114, .114, "PitDark")
    g.box(D(3.44, .40, 0), (.80, .012, .60), "PitDark")


LIP = 104
# the rim of the hole in the hull, as tools/jets/spec_jet.py cuts it: half width and height along x
_X, _HW, _SY = (2.46, 2.7, 3.0, 3.2, 3.4, 3.52, 3.62, 3.8, 4.0, 4.5, 5.0, 5.5), (.239, .283, .325, .350, .371, .382, .391, .405, .415, .425, .425, .424), (.676, .705, .746, .772, .794, .804, .812, .825, .841, .883, .923, .963)
rim = lambda x: float(np.interp(x, _X, _HW))                                      # noqa: E731
sill = lambda x: float(np.interp(x, _X, _SY))                                     # noqa: E731
_G = ((2.4, .705, .27), (3.0, 1.05, .37), (3.55, 1.31, .43), (4.0, 1.43, .46), (4.6, 1.485, .47))


def glass(x, t, deep=0.0):
    """The canopy's inner skin: t 0 at the crown to 1 at the sill, -1 at the port one."""
    yt, w = (float(np.interp(x, [q[0] for q in _G], [q[k] for q in _G])) for k in (1, 2))
    a = abs(t) * math.pi / 2; ys = sill(x)
    return D(x, ys + (yt - ys) * max(math.cos(a), 0) ** .88 - deep * math.cos(a), math.copysign((w - deep) * math.sin(a) ** .93, t))


def lip():
    """The edge of the shields, from the port sill over all the instruments to the starboard one: a soft line."""
    f, s = L.LL, L.LS
    left = [f.at(30, 178), f.at(12, 176), f.at(-4, 160), f.at(-9, 140), f.at(-9, 100), f.at(-9, 60), f.at(-2, 34), f.at(36, 10), f.at(76, -8), s.at(-2, -3), s.at(60, -3), s.at(130, -3), s.at(210, -3), s.at(284, -3)]
    hud = [np.array(D(3.800, .966, -.074)), np.array(D(3.798, .968, 0))]
    half = curve(left + hud, 6)
    half = even(half, LIP // 2 + 1)
    return half + [q * (-1, 1, 1) for q in half[:-1][::-1]]


def coaming(g):
    """The anti-glare shield: a padded roll round the panel's upper edge, and the skin from there to the windscreen."""
    Q = lip(); n = len(Q); mid = np.array((0, 0, .62 + L.GROUND))
    xs = (3.62, 3.46, 3.30, 3.10, 2.90, 2.70, 2.56, 2.485)
    rows = [[] for _ in range(6 + len(xs))]
    # a dark curtain behind the instruments, so that no daylight comes in under the shield
    g.loft([[tuple(p + np.array((0, .016, .006))) for p in Q], [(p[0], p[1] + .050, min(p[2], .76 + L.GROUND)) for p in Q]], "Coaming", 0, (False, False), False, flip=True)
    for k, p in enumerate(Q):
        d = np.array((p[0], 0, max(p[2] - mid[2], .04))); d /= np.linalg.norm(d)
        fwd = np.array((0, 1.0, 0)); R = .0085
        for j, a in enumerate((-150, -105, -60, -15, 30, 75)):              # the roll: from under the edge round to its top
            t = math.radians(a)
            rows[j].append(tuple(p + d * R * (1 + math.sin(t)) - fwd * R * math.cos(t) * 1.15))
        top = p + d * R * 2
        for j, x in enumerate(xs):                       # and forward: vaulted between the two rims, falling to the foot of the windscreen
            w, y0 = rim(x) + .004 + float(np.interp(x, (2.5, 2.75), (.022, 0))), sill(x) + float(np.interp(x, (2.5, 2.75), (.006, -.004)))
            yc = np.interp(x, (2.485, 2.7, 3.0, 3.3, 3.62, 3.80), (.696, .722, .800, .885, .955, .985))
            u = math.copysign(min(abs(top[0]) / .385, 1.0), top[0])
            rows[6 + j].append(D(x, y0 + (yc - y0) * max(1 - abs(u) ** 2.4, 0), u * w))
    v = [q for r in rows for q in r]
    g.add(v, [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)], "Coaming", 60)
    # behind the two boards of the shield
    for f in (L.LS, L.RS):
        g.mx = on_face(f); g.box((L.STRIP / 2, -19, -11), (L.STRIP + 4, 40, 20), "ShieldBlk", 3); flat()
    back(g, L.LL, [(6, 32), (76, -2), (114, -2), (114, 46), (98, 94), (74, 152), (57, 170), (13, 170), (-2, 148), (-2, 50)], "ShieldBlk", 12)
    back(g, L.RL, [(-2, -2), (36, -2), (106, 32), (114, 50), (114, 162), (101, 178), (50, 178), (26, 120), (-2, 62)], "ShieldBlk", 12)


def hud(g):
    """The head-up display: lens, the two tall arms and the frame round its glass (the glass is the aircraft's), and the
    instruments that stand beside it, each on a foot."""
    g.mx = move(*D(3.735, .984, 0)) @ turn((1, 0, 0), 9)                          # lies along the coaming, proud of it all round
    g.lathe([(.080, -.030), (.080, -.002), (.076, .002), (.070, .003), (.066, -.001)], "ShieldBlk", (0, 0, 0), 40, axis="z"); g.lathe([(.066, -.001), (.05, .003), (.0, .006)], "Void", (0, 0, 0), 40, axis="z"); flat()
    g.box(D(3.790, .950, 0), (.232, .10, .034), "ShieldBlk", .010)
    (xt, yt), (xb, yb), hw = (3.90, 1.255), (3.75, 1.005), .115                 # tools/jets/office.py hud()
    at = lambda u, q, f=0.0: D(xb + (xt - xb) * q + f, yb + (yt - yb) * q, u)       # noqa: E731
    m = 14
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q) for u, q in rim], .0042, "ShieldBlk", 10)
    for s in (-1, 1):                                    # the arms: broad at the foot, inside the box below; they thin out into the frame itself
        prof = [(-.20, .020, .062), (-.05, .020, .058), (.15, .016, .046), (.40, .012, .034), (.65, .009, .022), (.80, .004, .009), (.855, -.0005, .003)]
        ring = lambda q, a, b: [at(s * (hw + .0095 * min(1, (.875 - q) / .45) + .0065 * cx), q, .5 * (b - a) + .5 * (a + b) * cy) for cx, cy in ((min(1, (.875 - q) / .20) * math.cos(t * math.tau / 12), math.sin(t * math.tau / 12)) for t in range(12))]        # noqa: E731, B023
        g.loft([ring(*r) for r in prof], "ShieldBlk", 60, flip=s > 0)
        g.box(D(3.775, .972, s * .121), (.020, .070, .050), "ShieldBlk", .006)
        g.lathe([(.007, -.003), (.007, .003)], "Steel", D(3.80, 1.000, s * .1285), 14, axis="x", cap=(True, True))
    # feet
    for x, s, w, d, y0, y1 in ((3.812, -.1635, .020, .022, .940, 1.022), (3.818, -.190, .014, .016, .930, 1.064), (3.812, .178, .030, .022, .935, 1.034)):
        g.box(D(x, (y0 + y1) / 2, s), (w, d, y1 - y0), "ShieldBlk", .004)


def consoles(g):
    f, cy = .125, L.CY
    for s in (-1, 1):
        a, b = s * L.INNER, s * (L.OUTER + .002)
        slab([(3.988, cy), (L.CEND, cy), (L.CEND, f), (3.988, f)], a, b, "PitGrey")
        g.tube([D(4.05, cy - .001, a), D(L.CEND, cy - .001, a)], .0035, "PitGrey", 8)
        for k in range(9):
            g.lathe([(.0036, 0), (.0036, .0014), (.0024, .0022)], "DarkSteel", D(4.10 + k * .11, cy - .022, a + (-s) * .0002), 8, axis="x", cap=(True, True))
        # the sloping strip, the wall above it and the sill, one smooth sheet; its upper edge follows the canopy's
        F = L.RW
        lo, hi = np.array(F.at(-3, 0)), np.array(F.at(83, 0))
        sec = [(lo[0], lo[2] - L.GROUND - .001), (hi[0], hi[2] - L.GROUND - .001), (.572, .520), (.577, .560), (.566, .600), (.536, .630), (.490, .646), (.446, .652)]
        xs = [3.46, 3.6, 3.75, 3.9, 4.05, 4.2, 4.4, 4.6, 4.8, 5.03]
        rows = [[D(x, y, s * w) for w, y in sec] + [D(x, y0 + (sill(x) - y0) * q, s * (rim(x) - d)) for y0 in (.655,) for q, d in ((0, .014), (.10, .009), (.6, .008), (.97, .008), (1.0, .002))] for x in xs]
        g.loft(rows, "PitGrey", 50, (False, False), False, flip=s > 0)
        # ribs, a rail and two cables on the bare wall, all lying on its curve
        def wall(x, q, out=0.0, s=s):
            return D(x, .655 + (sill(x) - .655) * q, s * (rim(x) - float(np.interp(q, (0, .10, .6, .97), (.014, .009, .008, .008))) - out))
        for x in (4.10, 4.34, 4.58, 4.82) if s < 0 else (4.34, 4.58, 4.82):
            g.loft([[wall(x + dx, q, o) for dx, o in ((-.014, -.002), (-.010, .009), (.010, .009), (.014, -.002))] for q in (.02, .30, .62, .90)], "PitGrey", 20, flip=s < 0)
            for q in (.12, .46, .80):
                h = np.array(wall(x, q, .0088)); g.lathe([(.0032, -.001), (.0032, .0012), (.002, .002)], "DarkSteel", tuple(h * (1, 1, 1)), 6, axis="x", cap=(True, True))
        long = [x for x in xs if x >= (3.75 if s < 0 else 4.3)]
        for q, r, mt in ((.40, .0052, "Black"), (.48, .0040, "Hose")):
            g.tube([wall(long[0] - .05, q, -.012), wall(long[0] - .02, q, .006)] + [wall(x, q, .010) for x in long], r, mt, 7)
        if s > 0:                                        # the box they come out of
            g.box(wall(long[0] - .035, .44, .002), (.034, .075, .062), "PitGrey", .006); g.box(wall(long[0] - .035, .44, .0195), (.004, .052, .040), "DarkSteel", .001)
        ys = [3.66 + 1.37 * k / 9 for k in range(10)]
        g.tube([D(x, sill(x) + .001, s * (rim(x) + .006)) for x in ys], .0125, "ShieldBlk", 8)          # the seal along the rim
        # the skirt under the quarter panel, down to the console
        q = L.LQ if s < 0 else L.RQ
        pts = [(523, 454), (268, 388), (12, 322), (4, 296)] if s < 0 else [(1452, 454), (1708, 388), (1963, 322), (1971, 296)]
        e = [np.array(q.at(*q.mm(x, y), -.002)) for x, y in pts]
        g.loft([[tuple(p) for p in e], [(p[0], p[1] - .004, cy + L.GROUND) for p in e]], "PitGrey", 0, (False, False), False, flip=s > 0)
        back(g, q, [(236, 84), (342, 38), (528, 32), (528, 460), (6, 326), (74, 208), (150, 222), (234, 186)] if s < 0 else [(1447, 32), (1637, 38), (1742, 84), (1742, 186), (1827, 222), (1901, 208), (1969, 326), (1447, 460)], deep=12)
    g.box(D(4.25, f - .006, 0), (1.16, 1.7, .012), "Floor")
    for s in (-1, 1):                                                                # rudder pedals: a broad plate with ribs at its foot
        g.mx = move(*D(3.62, .40, s * .208)) @ turn((1, 0, 0), 64)
        g.box((0, 0, 0), (.120, .205, .012), "DarkSteel", .006); g.box((0, .012, .008), (.092, .140, .006), "PitDark", .003)
        for k in range(6):
            g.box((0, -.094 + k * .009, .0085), (.108, .0042, .005), "Steel", .001)
        flat(); g.tube([D(3.60, .33, s * .208), D(3.56, .20, s * .208), D(3.52, .13, s * .208)], .011, "DarkSteel", 10); g.tube([D(3.60, .30, s * .208), D(3.62, .30, s * .110)], .009, "DarkSteel", 10)
    # hand controller on its panel: a pistol grip lying aft, its ball on top
    g.mx = on_face(L.LC); u, v = L.LC.mm(815, 1140)
    g.box((u, -v, 5), (54, 146, 3), "KnobGrey", 1.2)
    g.loft([[(u + a * math.cos(t), y, 18 + zc + b * math.sin(t)) for t in (q * math.tau / 16 for q in range(16))] for y, a, b, zc in ((-v - 66, 8, 6, 0), (-v - 63, 13, 11, 0), (-v - 30, 14, 13, 4), (-v + 4, 15, 14, 10), (-v + 24, 24, 16, 14), (-v + 46, 27, 16, 16), (-v + 60, 22, 13, 15), (-v + 68, 12, 8, 14))], "KnobBlack", 60, flip=True)
    g.lathe([(11, 44), (11, 49), (8.5, 51), (8.5, 50)], "KnobGrey", (u, -v + 40, 0), 24, cap=(False, False)); g.lathe([(8, 48), (7, 53), (4, 56), (.5, 57)], "Steel", (u, -v + 40, 0), 20, smooth=80)
    g.box((u - 20, -v + 34, 46), (9, 12, 8), "KnobGrey", 2)
    # the wander lamp in its clip, with a curled cord
    u, v = L.LC.mm(800, 2180)
    g.box((u - 26, -v + 14, 8), (22, 30, 15), "DarkSteel", 2); g.lathe([(15, -62), (17, -58), (17, -30), (14, -26), (14, 24), (17, 28), (17, 44), (15, 47)], "KnobBlack", (u, -v + 6, 20), 24, axis="y", cap=(True, True)); g.lathe([(12, 47.2), (.1, 47.6)], "Ivory", (u, -v + 6, 20), 20, axis="y")
    g.tube([(u + 12 + 7 * math.cos(q * 1.05), -v - 58 - q * 1.05, 12 + 7 * math.sin(q * 1.05)) for q in range(34)], 1.7, "KnobBlack", 6)
    # hoses of oxygen and cooling air
    flat(); LCat = lambda x, y, z: tuple(L.LC.at(*L.LC.mm(x, y), z))                  # noqa: E731
    for x in (400, 530):
        u, v = L.LC.mm(x, 2290); g.mx = on_face(L.LC); g.lathe([(13, 4), (13, 12), (10, 16)], "Steel", (u, -v, 0), 20); flat()
    g.tube([tuple(q) for q in curve([LCat(400, 2290, .012), LCat(405, 2270, .07), LCat(520, 2200, .11), LCat(700, 2200, .09), LCat(860, 2280, .03), (-.225, L.X0 - 4.90, .36 + L.GROUND)], 6)], .013, "Hose", 10)


def behind(g):
    """The bulkhead behind the pilot, the rails of the seat, the back of the navigator's instruments."""
    slab([(5.02, .125), (5.03, .74), (5.07, .74), (5.07, .125)], -.56, .56, "PitDark")
    slab([(5.03, .73), (5.03, .98), (5.10, 1.05), (5.34, 1.06), (5.36, .73)], -.33, .33, "ShieldBlk")
    for s in (-1, 1):
        slab([(4.90, .16), (4.99, .16), (5.05, 1.30), (4.99, 1.30)], s * .10, s * .125, "PitDark")
    # the navigator's seat
    for x, y, z, mt, tl in ((5.86, .30, (.38, .44, .22), "Black", 6), (5.86, .435, (.36, .40, .07), "Olive", 6), (6.03, .76, (.35, .06, .56), "Olive", -12), (6.075, .78, (.37, .06, .72), "Black", -12), (6.06, 1.13, (.29, .10, .22), "ShieldBlk", -8)):
        g.mx = move(*D(x, y, 0)) @ turn((1, 0, 0), tl); g.box((0, 0, 0), z, mt, .02)
    flat()
    g.tube([D(5.02, .99, -.27), D(5.00, 1.10, -.27), D(5.00, 1.115, -.24), D(5.00, 1.115, .24), D(5.00, 1.10, .27), D(5.02, .99, .27)], .009, "Black", 10)


def arch(g):
    """The windscreen's arch from inside: one smooth bow of dark metal with its bolts, the two posts that run forward beside
    the flat pane, and three mirrors."""
    prof = [(3.534, .010), (3.534, .046), (3.546, .054), (3.646, .048), (3.654, .040), (3.650, .029), (3.600, .029), (3.594, .010)]
    N = 56; ts = [-1 + 2 * k / N for k in range(N + 1)]
    g.loft([[glass(x, t, d) for x, d in prof] for t in ts], "Bow", 38, (False, False), flip=True)
    for x, d in ((3.565, .0525), (3.630, .0488)):
        for k in range(-9, 10):
            t = k * .098; a, b = np.array(glass(x, t, d - .001)), np.array(glass(x, t, d + .02)); n = (b - a) / np.linalg.norm(b - a)
            u = np.array((0, 1.0, 0)); v = np.cross(n, u); m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = u, v, n, a
            g.mx = m; g.lathe([(.0062, 0), (.0062, .002), (.0038, .0045)], "Bow", seg=10)
    flat()
    for s in (-1, 1):
        # the corner of the windscreen's flat pane, seen from inside
        c = lambda x: (float(np.interp(x, [q[0] for q in _G], [q[1] for q in _G])), float(np.interp(x, (2.46, 2.7, 3.55), (.170, .170, .170))))          # noqa: E731
        ring = lambda x: [D(x, c(x)[0] + dy, s * (c(x)[1] + ds)) for ds, dy in ((-.024, -.008), (-.024, -.020), (-.014, -.032), (.012, -.038), (.026, -.030), (.022, -.014), (.004, -.007))]                 # noqa: E731, B023
        g.loft([ring(2.56 + .99 * k / 8) for k in range(9)], "Bow", 50, (True, False), flip=s < 0)
    for s, t, w, h in ((0, 0, .118, .056), (-1, -.52, .100, .056), (1, .52, .100, .056)):
        a, b = np.array(glass(3.665, t, .012)), np.array(glass(3.665, t, .05)); n = (a - b) / np.linalg.norm(b - a)     # n: outward
        r = np.array((n[2], 0, -n[0])); fwd = np.array((0, 1.0, 0)); tl = math.radians(8)
        z = -fwd * math.cos(tl) - n * math.sin(tl); up = np.cross(z, r); m = np.eye(4)
        m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = r, up, z, a - n * (h / 2 + .030) - fwd * .006
        g.mx = m; q = .024
        out = [(sx * (w - q) + q * math.cos(v), sy * (h / 2 - q) + q * math.sin(v)) for sx, sy, k in ((1, 1, 0), (-1, 1, 1), (-1, -1, 2), (1, -1, 3)) for v in [(k + j / 6) * math.pi / 2 for j in range(7)]]
        g.prism(out, -.016, .003, "ShieldBlk", bevel=.004); g.prism(inset(out, .006), .002, .0042, "Mirror")
        g.box((0, h / 2 + .006, -.008), (.05, .024, .012), "Bow", .003); flat()


def stick(g):
    """The control stick: a stippled black grip on a slanted neck, the trimmer and the red buttons on its head. It follows
    the pilot's hand."""
    x = 4.13
    g.lathe([(.080, .0), (.076, .012), (.054, .035), (.058, .043), (.038, .062), (.042, .069), (.024, .085)], "Rubber", D(x, .125, 0), 28)
    m = move(*D(x, .135, 0)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[9, 11])
    g.tube([(0, 0, 40), (0, 0, 200), (0, -6, 246), (0, -16, 286)], [15, 14, 14, 16], "DarkSteel", 14)
    g.box((0, -14, 268), (34, 44, 52), "ShieldBlk", 5); g.box((0, 12, 276), (16, 14, 50), "KnobGrey", 3)               # the block with the autopilot's cut-out bar
    g.lathe([(26, 296), (29, 299), (29, 308), (25, 312)], "KnobBlack", (0, -10, 0), 24)
    R = lambda z, dx, dy, a, b: rounded(z, dx, dy, a, b, 18, .2)                        # noqa: E731
    g.loft([R(308, 0, -10, 17, 20), R(330, 0, -9, 16.5, 20), R(372, 0, -6, 17, 21), R(402, 0, -2, 18, 22), R(416, 0, 4, 21, 25), R(432, 2, 10, 27, 27), R(452, 2, 11, 29, 27), R(464, 2, 8, 25, 21), R(469, 2, 7, 17, 13)], "KnobBlack", 60)
    g.mx = m @ move(-6, -6, 466) @ turn((1, 0, 0), 24); g.lathe([(11, -4), (11, 3), (9, 4)], "KnobGrey", seg=20); g.lathe([(8, 3), (9.5, 8), (8, 11), (3, 12)], "KnobGrey", seg=16)              # trimmer
    g.mx = m @ move(17, -8, 462) @ turn((1, 0, 0), 30); g.box((0, 0, 2), (15, 20, 9), "KnobGrey", 2.5); g.lathe([(5.5, 6), (5.5, 10), (4, 11.5)], "Red", seg=16)                                 # weapon release under its flap
    g.mx = m; g.lathe([(5, -6), (5, 3)], "Red", (-18, -16, 440), 14, axis="y", cap=(True, True)); g.lathe([(5.5, 0), (5.5, 6), (4, 7)], "KnobGrey", (-20, 8, 464), 14)
    g.tube([(2, 34, 440), (2, 47, 428), (2, 46, 402), (2, 30, 384)], [4, 5, 5, 3.6], "Steel", 10)                                                                               # the trigger
    flat()


def seat(g):
    """The Martin-Baker Mk 10A: a box of a head rest with the parachute behind it, two beams, olive cushions, blue leg and
    shoulder straps, one striped firing handle between the knees."""
    ox, oy = .85, .06
    E = lambda x, y, s: D(x + ox, y + oy, s)                                      # noqa: E731
    b = lambda x, y, s, sz, mt, r=.008, tilt=0: (setattr(g, "mx", move(*E(x, y, s)) @ turn((1, 0, 0), tilt)), g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r), flat())      # noqa: E731
    sl = lambda prof, *k: slab([(x + ox, y + oy) for x, y in prof], *k)               # noqa: E731
    b(3.60, .24, 0, (.46, .16, .38), "Black", .012, 6); P.stuffed(E(3.61, .345, 0), (.42, .07, .37), "Olive", 6)
    for s in (-1, 1):
        sl([(3.38, .16), (3.38, .39), (3.46, .445), (3.86, .475), (3.99, 1.00), (4.04, 1.00), (3.90, .16)], s * .190, s * .203, "Black")
        g.tube([E(3.93, .20, s * .150), E(4.055, 1.26, s * .150)], .024, "PitDark", 12)
        for q in (0, 1):
            g.tube([E(3.955 + .012 * q, 1.03, s * .07), E(3.900 + .010 * q, .86, s * .085), E(3.836 + .01 * q, .60, s * .10), E(3.796, .43, s * .125), E(3.745, .400, s * .13)], .021 - .006 * q, "Strap" if q == 0 else "Cloth", 8, flat=.22)
        g.lathe([(.020, 0), (.020, .007), (.016, .009), (.015, .007)], "Steel", E(3.745, .404, s * .13), 24)
        g.tube([E(3.42, .30, s * .205), E(3.36, .22, s * .19), E(3.33, .12, s * .17)], .012, "Strap", 8, flat=.3)       # leg restraint
        b(3.62, .40, s * .212, (.13, .05, .018), "ShieldBlk", .005)
    b(3.89, .68, 0, (.055, .60, .35), "Olive", .026, -14); b(3.955, .68, 0, (.07, .76, .36), "Black", .01, -14)
    b(4.055, 1.16, 0, (.15, .26, .30), "ShieldBlk", .022, -8); b(3.970, 1.13, 0, (.045, .19, .20), "Black", .020, -8)
    for s in (-1, 1):
        b(3.975, 1.15, s * .128, (.030, .13, .012), "Orange", .002, -8)
    b(4.06, 1.30, 0, (.12, .03, .20), "Olive", .012, -8)
    # the firing handle
    pts = curve([E(3.385, .345, -.030), E(3.355, .390, -.034), E(3.335, .440, -.040), E(3.327, .470, -.028), E(3.325, .478, 0), E(3.327, .470, .028), E(3.335, .440, .040), E(3.355, .390, .034), E(3.385, .345, .030)], 3)
    for k in range(0, len(pts) - 2, 2):
        g.tube([tuple(q) for q in pts[k:k + 3]], .0085, "Black" if (k // 2) % 2 else "Orange", 10, cap=k in (0, len(pts) - 3))
    b(3.395, .335, 0, (.09, .05, .09), "ShieldBlk", .010, 10)


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    for p in L.PANELS:                                   # the many small switches beside the seat are plain levers
        for i in p["items"]:
            if i["kind"] == "toggle" and p["light"] == "CONSOLE" and i["tip"] == "steel":
                i["thin"] = True
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .45; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris; g.coarse = .7
    for part in (main_panel, coaming, hud, consoles, behind, arch, stick, seat):
        flat(); k = g.tris; part(g); print(part.__name__, g.tris - k)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/tornado", f"{ROOT}/data/cockpits/full/tornado.json", cell=.3)


if __name__ == "__main__":
    main()

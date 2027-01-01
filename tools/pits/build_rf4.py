"""Build the RF-4C's full front cockpit from rf4_layout.py.

    python build_rf4.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/rf4.glb, models/pits/rf4.png and data/cockpits/full/rf4.json. It takes the place of the node RF4_Pit of
models/rf4.glb (the plain cockpit that everyone but the player keeps), so hood, consoles, walls, seat, stick and
throttles are here too; the glass and its frames stay that model's, tools/jets/rf4.py.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import jet_parts as P
import kit
import rf4_layout as L
from geo import inset, move, turn
from jet_parts import flat, slab
from kit import KINDS, LOOKS, MATS, SHELL, picture, record
from rf4_layout import D
np = kit.np

kit.start(L.LIGHTS, 4096)
art.RES = 3.0
kit.SOFTEN = .3
P.use(D)
MATS["PitLight"] = ("body", (168, 176, 180), .7, 0, SHELL)           # the grey metal of panel and walls
MATS["PitDark"] = ("body", (112, 118, 122), .7, 0, SHELL)
MATS["Coaming"] = ("body", (46, 47, 48), .95, 0, SHELL)
MATS["RedClear"] = ("body", (178, 40, 48), .30, 0, 0)
MATS["KnobRed"] = ("body", (206, 58, 62), .5, 0, 0)
MATS["KnobYellow"] = ("body", (226, 186, 40), .5, 0, 0)
MATS["Hose"] = ("body", (92, 94, 88), .9, 0, SHELL)
MATS["Olive"] = ("body", (104, 110, 84), .95, 0, SHELL)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def pane(g, p, i, m):
    """The terrain radar's eight-cornered glass. `area`: the part of it, x0 y0 x1 y1, where the picture stands."""
    a, R, pts = i["area"], i["region"], i["shape"][::-1]
    spot = lambda x, y: (R[0] + (R[2] - R[0]) * min(max((x - a[0]) / (a[2] - a[0]), .002), .998), R[1] + (R[3] - R[1]) * min(max((a[3] - y) / (a[3] - a[1]), .002), .998))      # noqa: E731
    big = inset(pts, -4)
    g.loft([[(*q, 0) for q in big], [(*q, 5) for q in big], [(*q, 5) for q in pts], [(*q, .4) for q in pts]], "Bezel", 30, (False, False))
    g.prism(pts, 0, .5, "Bezel", uvf=spot, top="Screen")
    record(dict(i, kind="screen"), p, m, (0, 0, 0), 40)


def throttles(g, p, i, m):
    """One of the two throttles: a waisted black drum lying across, on an arm out of its slot. It slides forward."""
    out = -1 if i["e"] == 1 else 1
    g.box((0, 58, .3), (7, 186, .8), "Void")
    for s in (-1, 1):
        g.box((s * 7.5, 58, .8), (8, 190, 1.6), "DarkSteel", .6)
    g.item = record(dict(i, kind="throttle"), p, m @ turn((0, 0, 1), 90), (0, 0, 0), 24, travel=i["travel"], grab=[0, 0, 74])
    g.tube([(0, 0, -8), (0, 0, 34), (out * 3, 0, 66)], [5, 5, 6], "DarkSteel", 10)
    x0 = -20 if out < 0 else -12                         # the outer grip reaches outboard, the inner one inboard
    prof = [(15, 0), (18, 1.5), (18.5, 6), (16.6, 12), (15.6, 17), (17.2, 22), (18.8, 27), (17.4, 31), (13, 32.5)]
    g.lathe([(r, x0 - 6 + (x if out > 0 else 32.5 - x) * 1.17) for r, x in (prof if out > 0 else prof[::-1])], "KnobBlack", (0, 0, 76), 26, axis="x", cap=(True, True), smooth=70)
    x1 = x0 - 6 + (38 if out > 0 else 0)                 # the inner end: microphone and speed brake switches, a radio button
    q = 1 if out > 0 else -1
    g.lathe([(11, 0), (11, 1.6), (9, 2.4)] if q > 0 else [(9, -2.4), (11, -1.6), (11, 0)], "KnobGrey", (x1, 0, 76), 20, axis="x", cap=(True, True))
    if out > 0:
        g.box((x1 + 4, 5, 80), (5, 6, 8), "DarkSteel", 1); g.lathe([(3.2, 0), (3.2, 4), (2.2, 5)], "Red", (x1 + 1, -5, 72), 10, axis="x", cap=(False, True))
    g.box((0, 19, 58), (11, 5, 26), "DarkSteel", 1.5)        # the lift that takes it over the stop


def gear4(g, p, i, m):
    """The undercarriage handle: an arm with a ribbed wheel of red glass at its end, which glows."""
    g.box((0, 0, .5), (9, 74, 1), "Void")
    for s in (-1, 1):
        g.box((s * 6, 0, 1), (2, 76, 2), "DarkSteel", .5)
    g.item = record(i, p, m, (0, 0, -18), 30, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 70])
    g.box((0, 0, 16), (5, 14, 66), "Steel", 1.5)
    g.mats["GearLit"] = ("body", (196, 44, 52), .3, 0, kit.LAMP)
    ring = lambda x, r: [(x, (r - (1.4 if q % 2 else 0)) * math.cos(q * math.tau / 40), 60 + (r - (1.4 if q % 2 else 0)) * math.sin(q * math.tau / 40)) for q in range(40)]      # noqa: E731
    g.loft([ring(-11, 17), ring(-9.5, 20), ring(9.5, 20), ring(11, 17)], "RedClear", 24)
    g.lathe([(8, -11.8), (8, 11.8)], "GearLit", (0, 0, 60), 18, axis="x", cap=(True, True))
    kit.RECORDS[-1]["lamp"] = "GEAR_HANDLE"


def bands(g, a, b, r, n, seg=12):
    """A round handle in yellow and black from a to b."""
    a, b = np.array(a, float), np.array(b, float)
    for k in range(n):
        g.tube([tuple(a + (b - a) * k / n), tuple(a + (b - a) * (k + 1) / n)], r, "Black" if k % 2 else "Orange", seg, cap=k in (0, n - 1))


def striped(g, p, i, m):
    """A flat bar in yellow and black that stands on two legs."""
    g.item = record(i, p, m, (0, 0, 0), 20, slide_out=i["travel"], grab=[0, 0, 14])
    for s in (-1, 1):
        g.tube([(s * 10, 0, -40), (s * 10, 0, 10)], 2.6, "Steel", 8)
    for k in range(7):
        g.box((-19.5 + 6.5 * k, 0, 13), (6.5, 11, 9), "Black" if k % 2 else "Orange", 0)


def pin(g, p, i, m):
    g.lathe([(9, 0), (9, 1.5)], "DarkSteel", seg=16)
    g.item = record(i, p, m, (0, 0, 0), 12, slide_out=i["travel"])
    g.tube([(0, 0, -20), (0, 0, 6)], 2.5, "DarkSteel", 8); g.lathe([(7, 4), (9, 7), (9, 12), (7, 14)], "KnobGrey", seg=18)


def ventk(g, p, i, m):
    """The emergency vent's broad round knob."""
    g.lathe([(22, 0), (22, 2), (17, 4)], "DarkSteel", seg=28)
    g.item = record(i, p, m, (0, 0, 0), 22, slide_out=i["travel"])
    g.lathe([(6, -24), (6, 8), (16, 10), (18, 13), (18, 18), (15, 20.5), (6, 21)], "KnobGrey", seg=28)


def rath(g, p, i, m):
    """The ram air turbine's yellow block of a handle."""
    g.lathe([(9, 0), (9, 3)], "DarkSteel", seg=16)
    g.item = record(i, p, m, (0, 0, 0), 22, slide_out=i["travel"], grab=[0, 0, 24])
    g.tube([(0, 0, -45), (0, 0, 20)], 4, "Steel", 10)
    for k in range(5):
        g.box((-16 + 8 * k, 0, 24), (8, 15, 17), "Black" if k in (0, 4) else "Orange", 0)


def chuteh(g, p, i, m):
    """The drag chute's handle: a long grip lying along the console. It is pulled back and up."""
    g.box((0, 0, 2), (22, 96, 4), "DarkSteel", 1.5)
    g.item = record(i, p, m, (0, 40, 8), 34, deg=[-a for a in i["swing"]], ax="x", grab=[0, -70, 12])
    g.lathe([(7, -8), (7, 8)], "Steel", (0, 40, 9), 16, axis="x", cap=(True, True))
    g.box((0, 12, 10), (9, 56, 9), "KnobBlack", 2)
    ring = lambda y, a, b, z: [(a * math.cos(t), y, z + b * math.sin(t)) for t in (q * math.tau / 14 for q in range(14))]       # noqa: E731
    g.loft([ring(-18, 5, 5, 10), ring(-22, 9, 8, 11), ring(-38, 9.5, 8.5, 12), ring(-46, 7, 7, 12), ring(-49, 4, 4, 12)], "KnobBlack", 50, flip=False)


def defogh(g, p, i, m):
    """A thin lever with a black ball that swings to and fro."""
    g.box((0, 0, .4), (58, 6, .8), "Void")
    g.item = record(i, p, m, (0, 0, -20), 14, deg=list(i["swing"]), ax="y", grab=[0, 0, 40])
    g.tube([(0, 0, -20), (0, 0, 36)], [2.6, 2.0], "DarkSteel", 8); g.lathe([(1, 30), (6.5, 33), (8.6, 39), (6.5, 45), (1, 48)], "KnobBlack", seg=16, smooth=70)


def canh(g, p, i, m):
    """The canopy's lever: it runs in a slot along the wall."""
    g.box((0, 0, .5), (86, 9, 1), "Void")
    g.item = record(i, p, m, (0, 0, -34), 24, deg=list(i["swing"]), ax="y", grab=[0, 0, 56])
    g.box((0, 0, 8), (9, 5, 70), "Steel", 1.5); g.lathe([(8, 38), (10.5, 41), (10.5, 52), (8, 56)], "Orange", seg=20)


def jetth(g, p, i, m):
    """The canopy's jettison handle: a yellow arm up from the wall to a striped grip. Hands off, except in an emergency."""
    g.box((0, 0, 4), (30, 34, 8), "DarkSteel", 2)
    g.item = record(i, p, m, (0, 0, 6), 26, slide_out=i["travel"], grab=[14, 66, 30])
    g.loft([[(x - w, y, z - 3.5), (x + w, y, z - 3.5), (x + w, y, z + 3.5), (x - w, y, z + 3.5)] for x, y, z, w in ((0, -14, 12, 7), (0, 8, 13, 7), (6, 34, 20, 5.5), (12, 58, 27, 6))], "Orange", 30, flip=True)
    bands(g, (-8, 64, 24), (32, 70, 33), 9.5, 7, 14)


def hookh(g, p, i, m):
    """The arresting hook's handle: a long grey arm down the wall with a broad paddle at its upper end."""
    g.box((0, 0, 3), (22, 40, 6), "DarkSteel", 2); g.lathe([(9, 6), (9, 10)], "Steel", (0, 10, 0), 18)
    g.item = record(i, p, m, (0, 10, 10), 30, deg=[a for a in i["swing"]], ax="x", grab=[0, -78, 16])
    ring = lambda y, a, b, z: [(a * math.cos(t), y, z + b * math.sin(t)) for t in (q * math.tau / 14 for q in range(14))]       # noqa: E731
    g.loft([ring(18, 5, 3, 13), ring(12, 9, 4, 13), ring(0, 7, 4, 14), ring(-40, 5.5, 4, 16), ring(-58, 6, 5, 17), ring(-66, 11, 7, 18), ring(-84, 12, 8, 19), ring(-92, 9, 6, 19), ring(-95, 5, 3, 19)], "KnobGrey", 55, flip=False)


def utl(g, p, i, m):
    """The utility light in its clip: a black barrel with a red-ringed lens; its end cap is the dimmer."""
    g.box((0, 0, 5), (26, 26, 10), "DarkSteel", 2)
    g.lathe([(11, -26), (13, -23), (13, 20), (15, 24), (15, 36), (13, 38)], "KnobBlack", (0, 0, 20), 22, axis="y", cap=(True, False)); g.lathe([(13, 38), (11.5, 36.5), (.1, 36.5)], "Ivory", (0, 0, 20), 22, axis="y", cap=(False, False))
    g.item = record(dict(i, kind="knob"), p, m, (0, -27, 20), 15, deg=[-135, 135], ax="y", grab=[0, -8, 0])
    g.lathe([(9, -36), (11, -33), (11, -27)], "KnobGrey", (0, 0, 20), 16, axis="y", cap=(True, True)); g.box((0, -34, 31), (1.4, 5, 1), "White")
    g.item = 0
    g.tube([(18 + 6 * math.cos(q * 1.05), 12 + q * .55, 10 + 6 * math.sin(q * 1.05)) for q in range(40)], 1.5, "KnobBlack", 5)


KINDS.update(pane=pane, throttles=throttles, utl=utl)
LOOKS.update(gear4=gear4, striped=striped, pin=pin, ventk=ventk, rath=rath, chuteh=chuteh, defogh=defogh, canh=canh, jetth=jetth, hookh=hookh)
_one = kit.one


def one(g, p, i, m, pic, ink, k, sp):
    """The terrain radar's red and yellow knobs, over the kit's plain ones."""
    _one(g, p, i, m, pic, ink, k, sp)
    if i.get("look") in ("red", "yellow"):
        r, mt = i["r"], "KnobRed" if i["look"] == "red" else "KnobYellow"
        g.lathe([(r * .78, 10), (r * .78, 15), (r * .68, 16.4)], mt, seg=22, smooth=35); g.box((0, r * .36, 16.5), (1.1, r * .6, .3), "KnobBlack")


kit.one = one


# --- what everything stands on ----------------------------------------------------------------------------------------------
def pt(u, v, lift=0.0):
    k = L.on(u, v, lift)
    return L.X0 - k[1], k[2] - L.GROUND


# the hood's inner edge over the panel, u and v: a low shelf to port, the tall part over both scopes
_BELL = [(-364, 18), (-363, 42), (-352, 60), (-318, 70), (-262, 80), (-208, 88), (-184, 98), (-175, 118), (-168, 146), (-148, 178), (-112, 199), (-60, 208), (40, 211), (150, 211), (232, 209), (284, 202), (314, 182), (327, 152), (331, 116), (329, 80), (327, 52)]


def bell():
    """The same edge, its corners soft, at even steps."""
    return [(p[0], p[1]) for p in P.soft([(u, v, 0) for u, v in P.curve(_BELL, 4)], 100, 10)]


def rim(x):
    """The hole in the hull, half width and height of the sill along x, as tools/jets/spec_jet.py cuts it."""
    X = (3.84, 4.0, 4.2, 4.4, 4.6, 4.8, 5.0, 5.3, 5.62, 5.8)
    return float(np.interp(x, X, (.271, .295, .323, .347, .365, .377, .387, .399, .408, .410))), float(np.interp(x, X, (.907, .928, .952, .976, .998, 1.022, 1.047, 1.083, 1.119, 1.135)))


def plate(g, pts, h0, h1, mat, bevel=1.0):
    g.mx = move(*L.on(0, 0)) @ turn((1, 0, 0), 90 - math.degrees(L.LEAN)) @ np.diag([.001, .001, .001, 1])
    if sum(pts[k][0] * pts[(k + 1) % len(pts)][1] - pts[(k + 1) % len(pts)][0] * pts[k][1] for k in range(len(pts))) < 0:
        pts = pts[::-1]
    g.prism(pts, h0, h1, mat, bevel=bevel)


def main_panel(g):
    UV = lambda *q: [(L.U(x), L.V(y)) for x, y in q]            # noqa: E731
    low = P.rounded(UV((128, 414), (1484, 414), (1484, 480), (1428, 800), (1360, 1012), (1100, 1016), (560, 1016), (520, 992), (128, 968)), 9, 4)
    plate(g, low, -14, 0, "PitLight")
    top = [p for p in bell() if p[1] > 74 and p[0] > -200]                    # the black plate behind the two scopes: the hood's own curve
    plate(g, top + [(top[-1][0], 60), (top[0][0], 60)], -22, -2, "Black", 0)
    for x, y in ((146, 960), (420, 640), (632, 420), (430, 408), (1200, 500), (1484 - 14, 620), (1404, 860), (1352, 992), (1100, 1000), (560, 1002), (1250, 710), (1400, 712), (1226, 812), (1192, 912), (1330, 914), (930, 450), (900, 1002)):
        g.lathe([(3.4, 0), (3.4, 1.2), (2.4, 2)], "DarkSteel", (L.U(x), L.V(y), 0), 8)
    # the clock's bracket on the panel's edge
    g.prism(P.rounded([(-372 + 14, -80), (-284, -80), (-284, -14), (-372 + 14, -14)], 6, 3), -8, .5, "DarkSteel", bevel=.8)
    flat()
    # the pedestal, the panel's lip above it, the wells for the legs
    a, b = L.ped(-4, -.004), L.ped(152, -.004)
    slab([a, b, (b[0] + .006, .30), (4.18, .30), (4.18, .74)], -.081, .081, "PitLight")
    g.box(D(4.632, .455, 0), (.126, .007, .196), "PitLight", .0025); g.box(D(4.6275, .455, 0), (.131, .006, .201), "Black", .001)      # the door to what is inside it, its fasteners and vents
    for s in (-1, 1):
        for y in (.367, .455, .543):
            g.lathe([(.0028, -.0022), (.0042, -.0014), (.0042, .001)], "DarkSteel", D(4.6354, y, s * .054), 10, axis="y", cap=(True, True))
    for k in range(5):
        g.box(D(4.6355, .400 + .014 * k, 0), (.066, .0012, .0045), "Void", .0004); g.box(D(4.6366, .4040 + .014 * k, 0), (.068, .0036, .0030), "PitLight", .0008)
    for s in (-1, 1):
        slab([(4.55, .735), (4.612, .660), (4.632, .30), (4.16, .30), (4.16, .735)], s * .212, s * .219, "PitDark")
    g.box(D(4.17, .52, 0), (.44, .012, .50), "PitDark")
    # from the panel's foot to the sub-panels: a plate each side, so that nothing gapes
    for s in (-1, 1):
        slab([(4.500, .790), (4.545, .735), (4.545, .60), (4.44, .60), (4.44, .790)], s * .290, s * .296, "PitDark")


def coaming(g):
    """The hood: it follows the edge above, with a rolled lip, and falls forward to the foot of the windscreen."""
    B = bell(); n = len(B)
    d = np.gradient(np.array(B), axis=0); d /= np.linalg.norm(d, axis=1)[:, None]
    N = np.stack([-d[:, 1], d[:, 0]], 1)                      # outward: up, and to the side at the ends
    deep = [.050 + .035 * min(1, max(0, (v - 80) / 90)) for _, v in B]
    row = lambda off, lift: [L.on(B[k][0] + N[k][0] * off, B[k][1] + N[k][1] * off, lift(k)) for k in range(n)]          # noqa: E731
    rows = [row(0, lambda k: -.05), row(0, lambda k: -.004), row(0, lambda k: deep[k] * .6), row(0, lambda k: deep[k]), row(1.5, lambda k: deep[k] + .0035), row(4, lambda k: deep[k] + .0045), row(6.5, lambda k: deep[k] + .0035), row(8, lambda k: deep[k]), row(8, lambda k: deep[k] * .4), row(8, lambda k: -.02)]
    back = row(8, lambda k: -.02)
    for x, wide, high in ((4.42, .99, .95), (4.32, .955, .66), (4.20, .90, .34), (4.08, .84, .12), (3.95, .77, .03), (3.82, .70, .0), (3.68, .62, .0)):
        hw, sy = rim(x)
        r = []
        for p in back:
            y = p[2] - L.GROUND
            u = p[0] * wide
            u = math.copysign(min(abs(u), hw - .004), u)
            floor = min(y, sy - .012) if x > 4.05 else sy - .040 - .12 * (u / hw) ** 4 * .12
            r.append(D(x, floor + max(y - floor, 0) * high, u))
        rows.append(r)
    v = [tuple(p) for r in rows for p in r]
    g.add(v, [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)], "Coaming", 55)
    # its fasteners along the lip, and the feet of what stands on it
    g.mx = move(*L.on(0, 0)) @ turn((1, 0, 0), 90 - math.degrees(L.LEAN)) @ np.diag([.001, .001, .001, 1])
    g.box((-212, 100, 6), (14, 40, 9), "Black", 2); g.box((-271, 86, -6), (34, 24, 10), "Black", 2)
    flat()


def glass(x, t, deep=0.0):
    """The canopy's inner skin: t 0 at the crown to 1 at the starboard sill, -1 at the port one."""
    X = (4.0, 4.2, 4.4, 4.6, 4.8)
    yt, w = float(np.interp(x, X, (1.18, 1.275, 1.368, 1.45, 1.519))), float(np.interp(x, X, (.34, .368, .392, .41, .422)))
    a = abs(t) * math.pi / 2; ys = rim(x)[1]
    return D(x, ys + (yt - ys) * max(math.cos(a), 0) ** .88 - deep * math.cos(a), math.copysign((w - deep) * math.sin(a) ** .93, t))


def arch(g):
    """The compass's arm from the windscreen's bow."""
    a = glass(4.55, .58, .024)
    c = L.D(4.516, 1.240, .262)
    g.tube([a, tuple((np.array(a) + np.array(c)) / 2 + (0, .004, 0)), c], [.009, .008, .010], "Black", 10)


def walls(g):
    """Port and starboard wall, one smooth sheet each from the console over a shelf up to the canopy's sill."""
    xs = [4.24, 4.32, 4.419, 4.421, 4.54, 4.66, 4.80, 5.0, 5.2, 5.45, 5.72]
    for s in (-1, 1):
        rows = []
        for x in xs:
            w, y = rim(x)
            low = zip((.503, .497, .474, .4285, .4245, .4225, .4200), (.650, .690, .722, .742, .80, .860, .876)) if x > 4.42 else zip((.480, .480, .470, *[w - .010] * 4), (.650, .680, .692, .698, .80, .860, .876))
            rows.append([D(x, h, s * q) for q, h in [*low, (w + .006 if x > 4.42 else w - .010, .888), (w - .007, .8955), (w - .010, .906), (w - .010, .93), (w - .010, y - .006), (w + .004, y + .001)]])
        g.loft(rows, "PitLight", 50, (False, False), False, flip=s > 0)
        wall = lambda x, y, out, s=s: D(x, y, s * (float(np.interp(y, (.742, .80, .872), (.4285, .4245, .4225))) - out))                       # noqa: E731
        lo, hi = (5.12, 5.70) if s < 0 else (4.80, 5.70)
        for x in np.arange(lo, hi, .14):                 # ribs with their rivets
            g.loft([[wall(x + dx, y, o) for dx, o in ((-.012, -.002), (-.009, .006), (.009, .006), (.012, -.002))] for y in (.744, .80, .870)], "PitLight", 20, (False, False), False, flip=s < 0)
            for y in (.76, .81, .858):
                g.lathe([(.0032, -.001), (.0032, .0012), (.002, .002)] if s < 0 else [(.002, -.002), (.0032, -.0012), (.0032, .001)], "DarkSteel", wall(x, y, .0062), 6, axis="x", cap=(True, True))
        g.box(wall(lo - .034, .785, .004), (.026, .046, .038), "PitDark", .004)          # the box the cables come out of
        for y, r, mt in ((.778, .0050, "Black"), (.792, .0038, "Hose")):
            g.tube([wall(lo - .06, y, -.010), wall(lo - .03, y, .006)] + [wall(x, y, .0095) for x in np.linspace(lo, 5.72, 7)], r, mt, 7)
        ys = [4.62 + 1.08 * k / 9 for k in range(10)]        # the canopy's seal along the sill, and its hooks
        g.tube([D(x, rim(x)[1] + .001, s * (rim(x)[0] - .002)) for x in ys], .0095, "Black", 8)
        up = lambda x, y, out, s=s: D(x, y, s * (rim(x)[0] - .010 - out))           # noqa: E731, B023
        for x in (4.86, 5.16, 5.46):
            y = rim(x)[1] - .030
            g.box(up(x, y, .003), (.010, .054, .024), "PitDark", .003); g.lathe([(.0075, -.007), (.0075, .007)], "DarkSteel", up(x, y, .008), 12, axis="x", cap=(True, True))
        # the canopy's push rod in its brackets, and a line of rivets over it
        q = [4.70 + .16 * k for k in range(7)]
        g.tube([up(x, rim(x)[1] - .072, .014) for x in q], .0095 if s < 0 else .006, "PitDark", 10)
        for x in (4.78, 5.10, 5.42, 5.62):
            g.box(up(x, rim(x)[1] - .072, .008), (.018, .022, .034), "DarkSteel", .003)
        for k in range(11):
            x = 4.66 + .10 * k; g.lathe([(.0030, -.001), (.0030, .0012), (.0018, .002)] if s < 0 else [(.0018, -.002), (.0030, -.0012), (.0030, .001)], "DarkSteel", up(x, rim(x)[1] - .050, 0), 6, axis="x", cap=(True, True))


def consoles(g):
    f, cy = .30, L.CY
    for s in (-1, 1):
        a, b = s * L.INNER, s * (L.EDGE + .002)
        slab([(4.622, cy - .002), (4.628, cy), (L.CEND + .02, cy), (L.CEND + .02, f), (4.622, f)], a, b, "PitLight")
        g.tube([D(4.632, cy - .001, a), D(L.CEND, cy - .001, a)], .0035, "PitLight", 8)
        for k in range(10):
            g.lathe([(.0036, 0), (.0036, .0014), (.0024, .0022)] if s < 0 else [(.0024, -.0022), (.0036, -.0014), (.0036, 0)], "DarkSteel", D(4.68 + k * .11, cy - .024, a), 8, axis="x", cap=(True, True))
        # under the sub-panel: a skirt down to the console and the floor
        low = lambda p: (p[0] - .0022, p[1] - .0020)     # noqa: E731, just under the sub-panel's face: in one plane with it, it flickers
        slab([low(L._top), low(L._bot), (4.626, f), (4.50, f), (4.50, .77)], s * .213, s * .219, "PitLight")
        slab([(4.6195, .668), (4.627, .660), (4.627, .600), (4.6195, .600)], a, b, "PitLight")
    g.box(D(4.95, f - .006, 0), (1.10, 1.70, .012), "Floor")
    for s in (-1, 1):                                    # rudder pedals: a broad ribbed plate each
        g.mx = move(*D(4.34, .50, s * .150)) @ turn((1, 0, 0), 66)
        g.box((0, 0, 0), (.108, .180, .012), "DarkSteel", .005); g.box((0, .010, .008), (.082, .124, .006), "PitDark", .003)
        for k in range(6):
            g.box((0, -.082 + k * .009, .0085), (.096, .0042, .005), "DarkSteel", .001)
        flat(); g.tube([D(4.32, .43, s * .150), D(4.27, .34, s * .150), D(4.24, .305, s * .150)], .011, "DarkSteel", 10)
    # hoses of the oxygen and the g-suit, out of the port cover plate to the seat
    for x, dy, z in ((5.52, -.27, .013), (5.60, -.30, .010)):
        g.lathe([(.017, 0), (.017, .010), (.013, .014)], "DarkSteel", D(x, cy + .004, dy), 18)
        g.tube([tuple(q) for q in P.curve([np.array(D(x, cy + .010, dy)), np.array(D(x - .01, cy + .07, dy + .004)), np.array(D(x + .02, cy + .10, dy + .03)), np.array(D(x + .07, cy + .02, -.228)), np.array(D(x + .10, cy - .12, -.215))], 6)], z, "Hose", 10)
    # the shelf behind the consoles
    slab([(5.72, .30), (5.72, 1.10), (5.76, 1.10), (5.76, .30)], -.43, .43, "PitDark")


def behind(g):
    """The deck behind the seat under the fixed middle of the canopy, the seat's rails, the navigator's hood and seat."""
    slab([(5.74, 1.10), (5.76, 1.115), (6.06, 1.135), (6.08, 1.10), (6.08, .74), (5.74, .74)], -.40, .40, "PitDark")
    for x, s, w, d, h in ((5.86, -.27, .16, .20, .07), (5.88, .26, .18, .22, .06)):
        g.box(D(x, 1.12 + h / 2, s), (w, d, h), "Black", .010)
    for s in (-1, 1):
        slab([(5.60, .34), (5.72, .34), (5.80, 1.50), (5.73, 1.50)], s * .085, s * .110, "PitDark")
    for x, y, z, mt, tl in ((7.02, .62, (.38, .44, .22), "Black", 6), (7.02, .75, (.36, .40, .06), "Olive", 6), (7.19, 1.06, (.33, .06, .52), "Olive", -12), (7.235, 1.08, (.35, .06, .66), "Black", -12), (7.21, 1.40, (.25, .10, .18), "Black", -10)):
        g.mx = move(*D(x, y, 0)) @ turn((1, 0, 0), tl); g.box((0, 0, 0), z, mt, .02)
    flat()


def stick(g):
    """The control stick: the usual American pistol grip on a bent tube out of a rubber boot. It follows the pilot's hand."""
    x = 4.905
    g.lathe([(.080, .0), (.076, .012), (.054, .035), (.058, .043), (.038, .062), (.042, .069), (.024, .085)], "Rubber", D(x, .30, 0), 26)
    m = move(*D(x, .31, 0)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[9, 11])
    g.tube([(0, 0, 40), (0, 0, 210), (0, -8, 262), (0, -6, 300)], [15, 13, 13, 14], "DarkSteel", 12)
    g.lathe([(19, 296), (21, 299), (21, 314), (18, 318)], "DarkSteel", (0, -6, 0), 18)
    sec = lambda z, dx, dy, a, b: [(dx + a * c * (abs(c) ** -.25 if abs(c) > .01 else 1), dy + b * k * (abs(k) ** -.25 if abs(k) > .01 else 1), z) for c, k in ((math.cos(q * math.tau / 14), math.sin(q * math.tau / 14)) for q in range(14))]      # noqa: E731
    g.loft([sec(316, 0, -6, 15, 17), sec(322, 0, -6, 20, 27), sec(332, 0, -5, 19, 25), sec(352, 0, 0, 15, 20), sec(384, 0, 4, 15, 20), sec(412, -1, 8, 17, 22), sec(428, -4, 10, 24, 25), sec(446, -5, 10, 29, 25), sec(456, -5, 10, 28, 23), sec(462, -5, 10, 22, 17)], "KnobBlack", 55)
    g.lathe([(13, 458), (15, 462), (15, 468), (11, 474), (5, 477)], "KnobGrey", (4, 6, 0), 20, smooth=60)      # trim
    g.lathe([(8, 456), (8, 466), (6, 468)], "Red", (-20, 2, 0), 14)                                          # bombs, and pictures here
    g.lathe([(9, 0), (9, 7), (7, 9)], "KnobGrey", (-24, 6, 398), 14, axis="x", cap=(True, True)); g.lathe([(5.5, -4), (5.5, 1)], "Red", (-24, 6, 398), 12, axis="x", cap=(True, True))
    g.tube([(-2, 28, 424), (-2, 39, 412), (-2, 38, 396), (-2, 28, 386)], [4, 5, 5, 4], "DarkSteel", 8)
    g.tube([(0, -8, 330), (0, -26, 326), (0, -30, 340)], 3.2, "DarkSteel", 8)
    flat()


def seat(g):
    """The Martin-Baker Mk 7: bucket and back pad, the lower handle, the tall head box with the parachute's pack and the two
    striped loops of the face curtain over it, and the two guns' tubes beside it."""
    def b(x, y, s, sz, mt, r=.008, tilt=0):
        g.mx = move(*D(x, y, s)) @ turn((1, 0, 0), tilt); g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r); flat()
    b(5.26, .50, 0, (.44, .16, .40), "PitDark", .012, 6); P.stuffed(D(5.25, .592, 0), (.42, .055, .36), "Olive", 6)
    for s in (-1, 1):                                    # the bucket's sides
        slab([(5.02, .42), (5.02, .610), (5.08, .665), (5.32, .690), (5.50, .725), (5.62, 1.06), (5.68, 1.06), (5.60, .42)], s * .190, s * .203, "PitDark")
        g.tube([D(5.03, .612, s * .1965), D(5.085, .668, s * .1965), D(5.32, .693, s * .1965), D(5.50, .728, s * .1965)], .0085, "Black", 8)
    b(5.545, .90, 0, (.055, .56, .34), "Olive", .022, -14); b(5.605, .92, 0, (.07, .72, .38), "PitDark", .012, -14)
    for y in (.76, .88, 1.00):                           # the pad's quilting
        b(5.520 + (y - .90) * .25 - .003, y, 0, (.006, .006, .30), "Black", .001, -14)
    b(5.690, 1.27, 0, (.12, .22, .28), "Black", .025, -8); b(5.622, 1.26, 0, (.035, .15, .19), "Olive", .015, -8)
    for s in (-1, 1):                                    # face curtain handles
        q = lambda x, y, d, s=s: D(x, y, s * d)          # noqa: E731
        pts = [q(5.662, 1.372, .012), q(5.640, 1.398, .016), q(5.628, 1.412, .035), q(5.626, 1.413, .066), q(5.636, 1.402, .086), q(5.660, 1.374, .090)]
        g.tube(pts, .0068, "Orange", 10)
        for k in (.38, .62):
            a, c = np.array(pts[2]), np.array(pts[3]); g.tube([tuple(a + (c - a) * (k - .09)), tuple(a + (c - a) * (k + .09))], .0074, "Black", 10)
        # guns and their rods, belts, buckles
        g.lathe([(.020, 0), (.022, .006), (.022, .30), (.018, .315)], "DarkSteel", D(5.690, 1.02, s * .165), 16); g.lathe([(.007, 0), (.007, .36)], "DarkSteel", D(5.690, .68, s * .165), 8)
        g.tube([D(5.598, 1.14, s * .06), D(5.545, 1.05, s * .08), D(5.482, .80, s * .10), D(5.440, .66, s * .12), D(5.400, .632, s * .125)], .018, "Cloth", 6, flat=.25)
        g.lathe([(.020, 0), (.020, .007), (.014, .010)], "DarkSteel", D(5.400, .636, s * .125), 12)
    # the lower handle between the legs
    loop = [D(5.040, .600, -.030), D(5.018, .650, -.038), D(5.008, .684, -.026), D(5.005, .692, 0), D(5.008, .684, .026), D(5.018, .650, .038), D(5.040, .600, .030)]
    g.tube([tuple(q) for q in P.curve([np.array(q) for q in loop], 3)], .0080, "Orange", 10); g.box(D(5.050, .590, 0), (.10, .03, .035), "PitDark", .004)
    for s in (-1, 1):
        g.tube([D(5.0165, .655, s * .0372), D(5.0125, .671, s * .0325)], .0088, "Black", 8)


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .6; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, coaming, arch, walls, consoles, behind, stick, seat, lambda g: P.fasteners(L.PANELS, ("canp", "jettp", "hookp", "seat_p", "lsub"))):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/rf4", f"{ROOT}/data/cockpits/full/rf4.json", cell=.16)


if __name__ == "__main__":
    main()

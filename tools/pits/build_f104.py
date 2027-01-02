"""Build the F-104G's full cockpit from f104_layout.py.

    python build_f104.py              (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/f104.glb, models/pits/f104.png and data/cockpits/full/f104.json. It takes the place of the node F104_Pit
of models/f104.glb (the plain cockpit that everyone but the player keeps), so hood, sight, consoles, walls, seat, stick and
throttle are here too; the glass and its frames stay that model's, tools/jets/f104.py.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import jet_parts as P
import kit
import f104_layout as L
from geo import move, turn
from jet_parts import flat, slab
from kit import KINDS, LOOKS, MATS, SHELL, UV, picture, record
from f104_layout import D
np = kit.np

kit.start(L.LIGHTS, 4096)
art.RES = 3.2
kit.SOFTEN = .3
P.use(D)
MATS["PitLight"] = ("body", (176, 183, 188), .62, 0, SHELL)           # the grey metal of panel, sills and walls
MATS["PitDark"] = ("body", (104, 110, 114), .7, 0, SHELL)
MATS["Quilted"] = ("body", (146, 152, 156), .95, 0, SHELL)            # the cloth on the walls
MATS["Coaming"] = ("body", (44, 45, 46), .95, 0, SHELL)
MATS["HoodLight"] = ("body", (138, 142, 142), .8, 0, SHELL)           # the hood's own metal underneath
MATS["Grip"] = ("body", (224, 222, 210), .45, 0, 0)
MATS["RedPaint"] = ("body", (196, 40, 34), .5, 0, SHELL)
MATS["KnobGreen"] = ("body", (116, 176, 46), .5, 0, 0)
MATS["Canister"] = ("body", (206, 196, 160), .32, .4, 0)
MATS["Hose"] = ("body", (70, 72, 72), .9, 0, SHELL)
MATS["Cushion"] = ("body", (70, 74, 70), .95, 0, SHELL)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())
    picture("mlg_tag", art.hazard_tag(46, 11, "MAN LDG GEAR")); picture("rat_tag", art.hazard_tag(50, 11, "RAM AIR TURBINE"))
    picture("noz_tag", art.tag(58, 16, ["EMERGENCY", "NOZZLE CLOSURE"], (206, 40, 34), (244, 240, 232)))
    picture("chute_tag", art.tag(13, 46, ["C", "H", "U", "T", "E"], (186, 190, 190), (20, 20, 22)))
    picture("can_tag", art.tag(40, 24, ["PUSH FWD TO", "UNLOCK", "CANOPY"], (26, 27, 28), (236, 236, 228)))
    picture("jett_tag", art.tag(13, 40, ["C", "A", "N", "O", "P", "Y"], (232, 178, 34), (20, 20, 22)))
    picture("bottle_tag", art.tag(40, 44, ["WARNING", "AIR OR GAS PRESSURE", "MUST NOT BE APPLIED", "TO THIS DEVICE", "WHILE IT IS LIVE"], (204, 36, 32), (244, 240, 232)))


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def throttle1(g, p, i, m):
    """The one throttle: a white grip lying fore and aft, a switch for the speed brakes on top, on an arm out of a tall black
    housing with a rounded back. It slides forward."""
    prof = lambda x: [(x, y, z) for y, z in ((-62, 0), (-62, 16), (-50, 34), (-20, 47), (60, 52), (110, 47), (128, 30), (132, 0))]         # noqa: E731
    for a, b in ((-24, -5), (5, 24)):                    # two halves with the slot between them
        r = [prof(a), prof(b)]
        g.loft(r, "Black", 35, (False, False), flip=True)
        for q, x in enumerate((a, b)):
            f = prof(x); g.add(f, [tuple(range(8)) if q else tuple(range(7, -1, -1))], "Black", 0)
    g.box((0, 35, 18), (10, 184, 36), "Void")
    for y in (-52, 120):
        g.lathe([(4, 0), (4, 1.4), (2.6, 2.4)], "DarkSteel", (15, y - 1, 26 if y > 0 else 22), 8)
    g.item = record(dict(i, kind="throttle"), p, m @ turn((0, 0, 1), 90), (0, 0, 0), 32, travel=i["travel"], grab=[0, 0, 118])
    g.box((0, 0, 46), (6, 16, 92), "DarkSteel", 1.5)
    sec = lambda y, a, b, z: [(a * (abs(c) ** .75) * math.copysign(1, c), y, z + b * (abs(s) ** .75) * math.copysign(1, s)) for c, s in ((math.cos(q * math.tau / 16), math.sin(q * math.tau / 16)) for q in range(16))]      # noqa: E731
    g.loft([sec(44, 7, 8, 94), sec(41, 13, 13, 96), sec(30, 19, 17, 101), sec(8, 22, 20, 107), sec(-16, 23, 21, 110), sec(-36, 21, 19, 110), sec(-46, 15, 14, 109), sec(-49, 8, 8, 108)], "Grip", 60, flip=True)
    g.box((0, -6, 130), (17, 24, 3), "DarkSteel", 1); g.box((0, -6, 133), (12, 15, 5), "KnobGrey", 1.5)
    for y in (-10, -6, -2): g.box((0, y, 135.8), (11, 1.4, 1), "DarkSteel")
    g.lathe([(8, 0), (8, 3), (6, 4), (6, 7), (4.5, 8)], "KnobBlack", (21, 8, 106), 14, axis="x", cap=(False, True))         # microphone


def flap104(g, p, i, m):
    """The flap lever beside the throttle: a flat arm in a gate of its own."""
    g.box((0, 0, 12), (24, 86, 24), "Black", 5); g.box((0, 0, 24.3), (6, 66, .6), "Void")
    g.item = record(i, p, m, (0, 0, 0), 24, deg=[a for a in i["swing"]], ax="x", grab=[0, 0, 74])
    g.box((0, 0, 32), (4, 9, 64), "DarkSteel", 1)
    sec = lambda z, a, b: [(a * c, b * s, z) for c, s in ((math.cos(q * math.tau / 14), math.sin(q * math.tau / 14)) for q in range(14))]       # noqa: E731
    g.loft([sec(58, 5, 8), sec(62, 8, 15), sec(74, 9, 18), sec(84, 8, 16), sec(88, 5, 10)], "KnobBlack", 60)


def gear104(g, p, i, m):
    """The undercarriage lever: a bright arm out of a slot with a round black knob like a wheel. It glows red inside."""
    g.box((0, 0, .5), (9, 72, 1), "Void")
    for s in (-1, 1): g.box((s * 6, 0, 1), (2.4, 76, 2), "DarkSteel", .5)
    g.item = record(i, p, m, (0, 0, -16), 30, deg=[a for a in i["swing"]], ax="x", grab=[0, 0, 72])
    g.tube([(0, 0, -14), (0, 0, 46)], 4.2, "Steel", 10)
    g.mats["GearLit"] = ("body", (200, 40, 34), .3, 0, kit.LAMP)
    g.lathe([(13, -8), (19.5, -5.5), (21.5, 0), (19.5, 5.5), (13, 8)], "KnobBlack", (0, 0, 62), 24, axis="x", cap=(True, True), smooth=70)
    for s in (-1, 1): g.lathe([(7, s * 7.7), (7, s * 8.8)][::s], "GearLit", (0, 0, 62), 14, axis="x", cap=(True, True))
    kit.RECORDS[-1]["lamp"] = "GEAR_HANDLE"


def tagged(tag, w, h, back):
    """A flat named handle that stands across, on one stalk."""
    def build(g, p, i, m):
        g.lathe([(7, 0), (7, 3)], "DarkSteel", seg=14)
        g.item = record(i, p, m, (0, 0, 0), w / 2, slide_out=i["travel"], grab=list(i.get("grab") or (0, 0, 14)))
        g.tube([(0, 0, -30), (0, 0, 10)], 4, back, 10)
        g.box((0, 0, 12), (w, h, 7), back, 1.6); g.quad((0, 0, 15.6), w - 2, h - 1.6, "Picture", UV[tag])
    return build


def stripedw(g, p, i, m):
    tagged("mlg_tag" if i["id"] == "gear_em" else "rat_tag", 48 if i["id"] == "gear_em" else 52, 13, "Orange")(g, p, i, m)


def chute104(g, p, i, m):
    """The drag chute's handle: a grey plate with its name, upright, on a stalk."""
    g.lathe([(9, 0), (9, 4)], "DarkSteel", seg=16)
    g.item = record(i, p, m, (0, 0, 0), 26, slide_out=i["travel"], grab=[0, 0, 26])
    kit.RECORDS[-1]["turns"] = 90.0                     # past the first stop: a quarter turn clockwise
    g.tube([(0, 0, -106), (0, 0, 22)], 5, "Steel", 10)
    g.box((0, -6, 26), (16, 52, 10), "KnobGrey", 3); g.quad((0, -6, 31.05), 12, 44, "Picture", UV["chute_tag"])


def strap(g, p, i, m):
    """The canopy's jettison handle: a yellow strap bent to a loop."""
    g.box((0, 0, 1.5), (26, 20, 3), "DarkSteel", 1)
    g.item = record(i, p, m, (0, 0, 0), 24, slide_out=i["travel"], grab=[0, 6, 22])
    path = [(0, -3, -6), (0, -5, 16), (0, 2, 30), (0, 12, 33), (0, 18, 26), (0, 14, 10), (0, 6, 0)]
    g.loft([[(-7, y - 1.2, z), (7, y - 1.2, z), (7, y + 1.2, z + .1), (-7, y + 1.2, z + .1)] for _, y, z in (tuple(q) for q in P.curve(path, 3))], "Orange", 40, flip=False)


def fuelso(g, p, i, m):
    """The fuel shut-off: a red guard that lies over its lever."""
    g.box((0, 0, 2), (26, 84, 4), "DarkSteel", 1)
    g.item = record(i, p, m, (0, 30, 6), 36, deg=[-a for a in i["swing"]], ax="x", grab=[0, -24, 24])
    g.loft([[(-w, y, z0), (w, y, z0), (w, y, z1 - 3), (w - 3, y, z1), (-w + 3, y, z1), (-w, y, z1 - 3)] for y, w, z0, z1 in ((34, 8, 4, 14), (20, 10, 6, 24), (-16, 11, 10, 30), (-36, 10, 14, 30), (-42, 7, 17, 27))], "RedPaint", 40, flip=True)


def can104(g, p, i, m):
    """The canopy's lever: a yellow paddle with two holes, its name on a black plate and a red button at the end."""
    g.box((0, 0, 3), (30, 34, 6), "PitDark", 2); g.lathe([(9, 6), (9, 12)], "Steel", (0, 0, 0), 18)
    g.item = record(i, p, m, (0, 0, 8), 34, deg=[-a for a in i["swing"]], ax="z", grab=[0, 60, 20])
    out = P.rounded([(-13, -12), (13, -12), (15, 20), (9, 92), (-9, 92), (-15, 20)], 9, 3)
    hole = lambda y, r: [(r * math.cos(q * math.tau / 14), y + r * math.sin(q * math.tau / 14)) for q in range(14)]      # noqa: E731
    g.prism(out, 12, 19, "Orange", [hole(58, 5.5), hole(74, 5)], bevel=1.2, bottom=True)
    g.box((0, 24, 19.6), (23, 40, 1.4), "Black", .5); g.quad((0, 24, 20.35), 38, 21, "Picture", UV["can_tag"], up=(1, 0, 0), right=(0, -1, 0))
    g.lathe([(9, 92), (10, 95), (10, 103), (7, 107)], "RedPaint", (0, 0, 15.5), 16, axis="y", cap=(True, True))


def pinl(g, p, i, m):
    g.lathe([(9, 0), (9, 1.5)], "DarkSteel", seg=16)
    g.item = record(i, p, m, (0, 0, 0), 12, slide_out=i["travel"])
    g.tube([(0, 0, -20), (0, 0, 6)], 2.5, "DarkSteel", 8); g.lathe([(7, 4), (9, 7), (9, 12), (7, 14)], "KnobGrey", seg=18)


KINDS.update(throttle1=throttle1)
LOOKS.update(flap104=flap104, gear104=gear104, stripedw=stripedw, nozh=tagged("noz_tag", 60, 18, "RedPaint"), chute104=chute104, strap=strap, fuelso=fuelso, can104=can104, pinl=pinl)
_one = kit.one


def one(g, p, i, m, pic, ink, k, sp):
    """The radar's knobs: white rings round a black bar, and a green one."""
    look = i.get("look")
    if look not in ("ringw", "knobg"):
        return _one(g, p, i, m, pic, ink, k, sp)
    _one(g, p, dict(i, look="grey" if look == "knobg" else "pointer" if k == "rotary" else "bar"), m, pic, ink, k, sp)
    r = i["r"]
    if look == "ringw":
        g.lathe([(r * 1.1, 1), (r * 1.1, 6.4), (r * .98, 7.4), (r * .62, 7.4)], "Ivory", seg=26, cap=(False, False), smooth=30)
    else:
        g.lathe([(r * 1.06, 1), (r * 1.06, 9), (r * .9, 12.6), (0.1, 13)], "KnobGreen", seg=20, smooth=35); g.box((0, r * .45, 13.1), (1, r * .7, .3), "White")


kit.one = one


# --- what everything stands on ----------------------------------------------------------------------------------------------
def pt(u, v, lift=0.0):
    k = L.on(u, v, lift)
    return L.X0 - k[1], k[2] - L.GROUND


def panel_space(g):
    g.mx = move(*L.on(0, 0)) @ turn((1, 0, 0), 90 - math.degrees(L.LEAN)) @ np.diag([.001, .001, .001, 1])


def low_space(g):
    g.mx = move(*L.low(0, 0)) @ turn((1, 0, 0), 90 - math.degrees(L.LOW)) @ np.diag([.001, .001, .001, 1])


def ccw(p):
    return p if sum(p[k][0] * p[(k + 1) % len(p)][1] - p[(k + 1) % len(p)][0] * p[k][1] for k in range(len(p))) > 0 else p[::-1]


_HALF = [(0, 138), (60, 136), (120, 127), (175, 112), (225, 91), (270, 66), (304, 40), (311, 32)]           # the panel's top, seen from the pilot


def main_panel(g):
    top = P.curve([(u, v, 0) for u, v in [(-u, v) for u, v in _HALF[::-1]] + _HALF[1:]], 3)
    out = [(p[0], p[1]) for p in top] + [(276, -58), (268, -66), (-268, -66), (-276, -58)]
    panel_space(g); g.prism(ccw(out), -7, 0, "PitLight", bevel=1.2, bottom=True)
    for x, y in ((820, 975), (425, 745), (540, 1000), (910, 965), (1228, 1032 - 40), (1688, 715), (2000, 1000), (2146, 595), (2145, 800), (2146, 988), (2322, 985), (2330, 630), (2345, 800), (2420, 820), (2400, 940), (1440, 400), (700, 745), (1290, 548), (1850, 385)):
        g.lathe([(3.4, 0), (3.4, 1.2), (2.4, 2)], "DarkSteel", (L.U(x), L.V(y), 0), 8)
    # small knurled caps of the instruments' own lamps, in pairs at their corners
    for x, y in ((955, 425), (1215, 420), (955, 690), (1356, 358), (1425, 548), (870, 535), (870, 716), (650, 595), (655, 655), (505, 655), (820, 755), (870, 985), (1475, 355), (1648, 355), (1708, 440), (1980, 440), (1708, 690), (1708, 795), (1970, 795), (1708, 1030 - 15), (2000, 508), (2170, 490), (2145, 655), (2330, 660), (2415, 620), (2375, 768), (2205, 815), (2140, 850), (2325, 850), (1985, 890), (2195, 1000), (2010, 690)):
        g.lathe([(4.4, 0), (4.4, 13), (3.6, 15)], "KnobBlack", (L.U(x), L.V(y), 0), 10)
    flat()
    # the dark space and its cables between the upper and the lower panels
    slab([(3.120, .540), (3.126, .540), (3.126, .400), (3.120, .400)], -.325, .325, "Void")
    for k, (y, mt, r) in enumerate(((.486, "Hose", .0055), (.478, "Black", .0048), (.492, "Steel", .0030), (.470, "Hose", .0042))):
        g.tube([tuple(q) for q in P.curve([np.array(D(3.150 + .004 * k, y + .004 * math.sin(k + j * 1.7), s)) for j, s in enumerate((-.30, -.20, -.10, 0, .11, .20, .30))], 3)], r, mt, 7)


def lower(g):
    low_space(g)
    for s in (-1, 1):                                    # the grey plates that carry the lower panels
        pts = [(s * 74, 10), (s * 236, 10), (s * 236, -156), (s * 202, -156), (s * 188, -143), (s * 104, -143), (s * 90, -154), (s * 74, -154)]
        g.prism(ccw(pts), -5, -.5, "PitLight", bevel=1, bottom=True)
    for s in (-1, 1):
        for x, y in ((228, -4), (228, -150), (82, -148)):
            g.lathe([(3.2, -.5), (3.2, 1), (2.2, 1.8)], "DarkSteel", (s * x, y, 0), 8)
    flat()
    a, b = [(q[1], q[2]) for q in (L.low(0, 0, .000), L.low(0, 262, .000))]
    a, b = (L.X0 - a[0], a[1] - L.GROUND), (L.X0 - b[0], b[1] - L.GROUND)
    slab([a, b, (b[0] - .02, b[1] - .03), (3.06, b[1] - .03), (3.06, a[1])], -.074, .074, "PitLight")
    slab([(3.10, .24), (3.235, .22), (3.20, -.165), (3.04, -.165)], -.060, .060, "PitDark")              # its foot


def coaming(g):
    """The glare shield: a thin arched sheet over the panel, grey below, with a rolled edge; it falls forward to the windscreen's foot."""
    half = [(0, 143), (60, 141), (120, 133), (175, 117), (225, 97), (270, 74), (303, 50), (322, 30)]
    B = [(p[0], p[1]) for p in P.curve([(u, v, 0) for u, v in [(-u, v) for u, v in half[::-1]] + half[1:]], 5)]; n = len(B)
    d = np.gradient(np.array(B), axis=0); d /= np.linalg.norm(d, axis=1)[:, None]
    N = np.stack([-d[:, 1], d[:, 0]], 1)
    edge = [.062 + .016 * min(1, abs(u) / 260) for u, _ in B]
    row = lambda off, lift: [L.on(B[k][0] + N[k][0] * off, B[k][1] + N[k][1] * off, lift(k)) for k in range(n)]          # noqa: E731
    strip = lambda rows, mt: g.add([tuple(p) for r in rows for p in r], [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)], mt, 55)      # noqa: E731
    strip([row(0, lambda k: -.030), row(0, lambda k: edge[k] * .5), row(0, lambda k: edge[k] - .010)], "HoodLight")
    strip([row(0, lambda k: edge[k] - .010), row(0, lambda k: edge[k]), row(.8, lambda k: edge[k] + .0022), row(2.5, lambda k: edge[k] + .003), row(4.2, lambda k: edge[k] + .0022), row(5, lambda k: edge[k]), row(5, lambda k: edge[k] * .3), row(5, lambda k: -.030)], "Black")
    back = row(5, lambda k: -.030)
    rows = [back]
    HX, HW, SILL = (2.62, 2.7, 2.8, 2.9, 3.0, 3.1, 3.2), (.150, .164, .204, .245, .285, .310, .328), .535
    for x, high in ((3.10, .97), (3.02, .88), (2.93, .70), (2.84, .46), (2.74, .22), (2.64, .05)):
        hw = float(np.interp(x, HX, HW)); r = []
        for p in back:
            u, y = p[0] / .327 * hw, p[2] - L.GROUND
            r.append(D(x, SILL - .004 + max(y - SILL, 0) * high, u))
        rows.append(r)
    strip(rows, "Coaming")
    # the folded side flaps, padded, that keep the sun off the outer instruments
    for s in (-1, 1):
        sec = lambda lift, k, dv=0: [L.on(s * (286 + (u - 286) * k), 78 + (v - 78) * k + dv, lift) for u, v in P.rounded([(321, 46), (322, 74), (300, 98), (268, 104), (250, 92), (262, 76)], 7, 2)]      # noqa: E731, B023
        g.loft([sec(.074, .90), sec(.071, 1.0), sec(.03, 1.0), sec(-.03, .93, -2), sec(-.085, .72, -8)], "Coaming", 40, flip=s > 0)
    # brackets the two boxes hang on
    panel_space(g)
    for s in (-1, 1):
        g.mx = g.mx @ np.eye(4); g.tube([(s * 250, 74, 24), (s * 262, 80, 10), (s * 268, 86, -12)], 5, "DarkSteel", 8)
    flat()


def sight(g):
    """The optical sight: its body sunk in the hood, the slanting glass with two black side posts, the lens below."""
    ex, ey = 3.80, .765
    hw = .072
    X = lambda x: ex - 3.60 + x                          # noqa: E731, places as in tools/jets/office.py
    Y = lambda y: ey - 1.14 + y                          # noqa: E731
    xt, yt, xb, yb = X(3.05), Y(1.172), X(2.90), Y(.945)
    at = lambda u, t, f=0.0: D(xb + (xt - xb) * t + f * .85, yb + (yt - yb) * t - f * .52, u)      # noqa: E731
    n = 10
    top = [(hw - .035 + .035 * math.sin(i / (n - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(i / (n - 1) * math.pi / 2))) for i in range(n)]
    g.tube([at(hw, .40)] + [at(u, t) for u, t in top[::-1]] + [at(-u, t) for u, t in top] + [at(-hw, .40)], .0022, "DarkSteel", 8)
    for s in (-1, 1):                                    # the posts, higher in front
        r = []
        for t, w in ((.40, .034), (.60, .032), (.78, .026), (.82, .022)):
            c = [(-.0045, -w * .35), (.0045, -w * .35), (.0045, w * .65), (-.0045, w * .65)]
            r.append([at(s * (hw + .0055) + a, t, b) for a, b in c])
        g.loft(r, "Black", 20)
    g.box(D(3.185, .700, 0), (.150, .090, .020), "Black", .006)
    g.lathe([(.040, 0), (.040, .004), (.034, .006), (.033, .002), (.001, .002)], "KnobBlack", D(3.165, .710, 0), 28)
    g.box(D(3.226, .715, 0), (.034, .012, .010), "DarkSteel", .002)
    for s in (-1, 1):                                    # the posts the radar's lamps and the compass stand on
        g.box(D(3.155, .715, s * .102), (.016, .030, .060), "PitDark", .004)
    g.box(D(3.150, .700, -.151), (.030, .030, .030), "Black", .004); g.box(D(3.150, .695, .161), (.040, .026, .016), "Black", .003)


def frame_r(a):
    """Inner radius of the windscreen's rear frame round (y .55), a degrees from the top."""
    return float(np.interp(abs(a), (0, 9, 18, 27, 36, 45, 54, 63, 72, 81, 86), (.296, .297, .301, .307, .313, .319, .325, .330, .334, .338, .338)))


def arch(g):
    """The windscreen's frame from inside: a grey band with its big round fasteners."""
    ring = lambda a, x, d: D(x, .55 + (frame_r(a) - d) * math.cos(math.radians(a)), (frame_r(a) - d) * math.sin(math.radians(a)))      # noqa: E731
    A = np.linspace(-86, 86, 45)
    g.loft([[ring(a, x, d) for x, d in ((3.136, -.004), (3.140, .006), (3.226, .006), (3.232, -.004))] for a in A], "PitLight", 30, (False, False), False, flip=True)
    for a in np.arange(-82, 83, 8.2):
        rad = math.radians(a); c = np.array(ring(a, 3.182, .006))
        m = move(*c) @ turn((0, 1, 0), 180 + a)
        g.mx = m
        g.lathe([(.0105, 0), (.0105, .0016), (.0086, .0026), (.0070, .0012), (.0050, .0012), (.0044, .0030), (.0001, .0034)], "DarkSteel", seg=16); g.box((0, 0, .0036), (.0016, .0084, .0008), "Black")
        if round((a + 82) / 8.2) % 2:
            g.lathe([(.0042, 0), (.0042, .008), (.0028, .010)], "Steel", (.018 * math.cos(rad) * 0, .030, 0), 6)
        flat()


T_X, T_S = (3.20, 3.32, 3.34, 3.40, 3.50, 3.60, 3.70, 3.80, 4.13), (.3285, .3355, .3380, .3435, .3435, .3435, .3435, .3435, .3435)


def walls(g):
    """Port and starboard: grey metal under the sill, cloth below it down to the console; the sill's rail with its bolts, the
    canopy's thruster, its pipe."""
    xs = [3.205, 3.27, 3.318, 3.338, 3.40, 3.50, 3.62, 3.75, 3.90, 4.02, 4.128]
    for s in (-1, 1):
        def sheet(pts, mt, x0=0):
            g.loft([[D(x, y, s * q) for q, y in pts(x)] for x in xs if x >= x0], mt, 50, (False, False), False, flip=s > 0)
        w = lambda x: float(np.interp(x, T_X, T_S))      # noqa: E731
        sheet(lambda x: [(w(x), .415), (w(x), .520), (w(x) + .003, .532), (w(x) + .010, .541)], "PitLight")
        sheet(lambda x: [(w(x), .145), (w(x), .255), (w(x), .290), (w(x), .345), (w(x), .372), (w(x), .415)] if x < 3.33 else [(.433, .145), (.433, .255), (.424, .290), (.366, .345), (.348, .372), (w(x), .415)], "Quilted")
        for k in range(7):                               # bolts along the sill
            g.lathe([(.0052, -.001), (.0052, .0016), (.0034, .0026)] if s < 0 else [(.0034, -.0026), (.0052, -.0016), (.0052, .001)], "DarkSteel", D(3.46 + .105 * k, .428 if k > 3 else .535, s * (.3435 if k > 3 else .3435)), 10, axis="x", cap=(True, True))
        # canopy thruster: a brass bottle on a foot, its red label, the pipe
        c = lambda h: D(3.440 + h * .10, .552 + h, s * (.322 - h * .06))      # noqa: E731, B023
        g.box(D(3.440, .549, s * .324), (.036, .060, .010), "PitLight", .003)
        a = np.array(c(0)); b = np.array(c(.105)); ax = (b - a) / np.linalg.norm(b - a)
        R = np.eye(4); u = np.cross(ax, (0, 1, 0)); u /= np.linalg.norm(u); R[:3, 0] = u; R[:3, 1] = np.cross(ax, u); R[:3, 2] = ax
        if np.linalg.det(R[:3, :3]) < 0: R[:3, 0] *= -1
        g.mx = move(*a) @ R @ np.diag([.001, .001, .001, 1])
        g.lathe([(13, 0), (13, 14), (16, 18), (17, 24)], "PitLight", seg=20, cap=(False, False), smooth=30)
        g.lathe([(16, 24), (16.5, 26), (16.5, 92), (14.5, 97), (8, 104), (5, 106)], "Canister", seg=22, smooth=40)
        q = UV["bottle_tag"]                             # the label's words, four times round
        for k in range(20):
            t = (k + .5) * math.tau / 20; n_ = (math.cos(t), math.sin(t)); f = (k % 5) / 5
            c_ = 17.0 * math.cos(math.pi / 20)
            g.quad((c_ * n_[0], c_ * n_[1], 58), 2 * 17.0 * math.sin(math.pi / 20), 48, "Picture", (q[0] + (q[2] - q[0]) * f, q[1], q[0] + (q[2] - q[0]) * (f + .2), q[3]), up=(0, 0, 1), right=(-n_[1], n_[0], 0))
        flat()
        g.tube([tuple(k) for k in P.curve([np.array(D(x, y, s * z)) for x, y, z in ((3.425, .560, .318), (3.405, .566, .312), (3.385, .552, .318), (3.345, .545, .322), (3.322, .552, .318))], 4)], .0048, "Steel", 8)
        g.tube([D(3.40, .5645, s * .3125), D(3.385, .553, s * .3175)], .0066, "RedPaint", 8)
    # a grab handle on the starboard sill, the cards' holder on the port wall
    g.tube([tuple(k) for k in P.curve([np.array(D(x, y, z)) for x, y, z in ((3.56, .535, .335), (3.56, .585, .330), (3.575, .605, .328), (3.66, .608, .328), (3.675, .590, .330), (3.675, .535, .335))], 4)], .0075, "PitLight", 10)
    g.box(D(3.80, .455, -.3395), (.010, .120, .080), "PitDark", .003); g.box(D(3.80, .462, -.3345), (.004, .104, .062), "Ivory", .001)


def consoles(g):
    f, cy = -.165, L.CY
    for s in (-1, 1):
        a, b = s * L.INNER, s * (L.EDGE + .002)
        slab([(3.196, cy - .004), (3.200, cy), (L.CEND + .005, cy), (L.CEND + .005, f), (3.196, f)], a, b, "PitLight")
        g.tube([D(3.22, cy - .001, a), D(L.CEND, cy - .001, a)], .003, "PitLight", 8)
        for k in range(9):
            g.lathe([(.0036, 0), (.0036, .0014), (.0024, .0022)] if s < 0 else [(.0024, -.0022), (.0036, -.0014), (.0036, 0)], "DarkSteel", D(3.30 + k * .095, cy - .022, a), 8, axis="x", cap=(True, True))
        slab([(3.196, .478), (3.206, .478), (3.206, cy), (3.196, cy)], s * .2335, s * .2375, "PitLight")
        g.mx = move(*L.sub(s, 131, 160, -.004)) @ turn((0, 0, 1), -s * L.SIDE) @ turn((1, 0, 0), 90)       # Dzus fasteners of the sub-panel
        for u, v in ((-123, 150), (-123, 20), (-123, -110), (122, -152), (122, -20), (30, 14), (14, 140)):
            g.lathe([(.0052, .006), (.0052, .0088), (.0040, .0098)], "DarkSteel", (s * u / 1000, v / 1000, 0), 12); g.box((s * u / 1000, v / 1000, .0099), (.0078, .0013, .0006), "Black")
        flat()
    g.box(D(3.55, f - .004, 0), (.44, 1.24, .008), "Floor")
    for s in (-1, 1):                                    # the two heel channels and the rudder pedals
        slab([(3.00, f), (3.62, f), (3.62, f + .012), (3.00, f + .012)], s * .150, s * .158, "PitLight")
        g.mx = move(*D(3.045, .000, s * .130)) @ turn((1, 0, 0), 66)
        g.box((0, 0, 0), (.100, .170, .012), "DarkSteel", .005); g.box((0, .010, .008), (.076, .116, .006), "PitDark", .003)
        for k in range(6): g.box((0, -.078 + k * .009, .0085), (.090, .0042, .005), "DarkSteel", .001)
        flat(); g.tube([D(3.03, -.06, s * .130), D(2.98, -.13, s * .130)], .010, "DarkSteel", 10)
        # the brace from the lower panel to the floor, with its spring
        g.tube([D(3.19, .330, s * .200), D(3.12, -.160, s * .190)], .008, "PitDark", 8)
        g.tube([D(3.17, .320, s * .096), D(3.10, -.160, s * .100)], .006, "DarkSteel", 8)
    slab([(2.92, .47), (2.925, .47), (2.925, f), (2.92, f)], -.335, .335, "PitDark")
    # hose of the oxygen and the radio from the port console's cover to the seat
    g.lathe([(.016, 0), (.016, .010), (.012, .014)], "DarkSteel", D(4.095, cy + .004, -.30), 18)
    g.tube([tuple(q) for q in P.curve([np.array(D(x, y, s)) for x, y, s in ((4.095, cy + .010, -.30), (4.085, cy + .075, -.292), (4.03, cy + .115, -.262), (3.95, cy + .09, -.222), (3.90, cy + .02, -.196))], 6)], .012, "Hose", 10)
    slab([(4.130, -.165), (4.130, .530), (4.150, .530), (4.150, -.165)], -.43, .43, "PitDark")


def behind(g):
    """Behind the seat: the rails on the bulkhead, and the black boxes under the fixed rear glass."""
    slab([(4.150, .530), (4.150, .575), (4.180, .590), (4.86, .600), (4.86, .30), (4.150, .30)], -.335, .335, "PitDark")
    for x, s, w, d, h in ((4.36, -.15, .26, .24, .10), (4.38, .16, .22, .26, .07), (4.66, 0, .22, .36, .09)):
        g.box(D(x, .592 + h / 2, s), (d, w, h), "Black", .010); g.box(D(x, .594 + h, s), (d * .8, w * .8, .006), "PitDark", .002)
    for s in (-1, 1):
        slab([(3.99, -.16), (4.05, -.16), (4.19, .93), (4.14, .93)], s * .075, s * .098, "PitDark")


def stick(g):
    """The control stick: the usual American pistol grip on a knurled collar, out of a grey fairing on the floor."""
    x, y0 = 3.375, -.165
    ring = lambda y, a, b, dx=0: [D(x + dx + b * s * (abs(s) ** -.4 if abs(s) > .01 else 1), y, a * c * (abs(c) ** -.4 if abs(c) > .01 else 1)) for c, s in ((math.cos(q * math.tau / 20), math.sin(q * math.tau / 20)) for q in range(20))]      # noqa: E731
    g.loft([ring(y0, .056, .100, .01), ring(y0 + .02, .052, .094, .01), ring(.02, .042, .060), ring(.075, .038, .046), ring(.082, .030, .036)], "PitLight", 50, flip=False)
    m = move(*D(x, .03, 0)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[12, 14])
    g.lathe([(27, 42), (27, 54), (24, 58)], "DarkSteel", (0, 0, 0), 26); g.lathe([(25, 58), (26, 60), (26, 90), (24, 93)], "Steel", (0, 0, 0), 26)
    sec = lambda z, dx, dy, a, b: [(dx + a * c * (abs(c) ** -.25 if abs(c) > .01 else 1), dy + b * k * (abs(k) ** -.25 if abs(k) > .01 else 1), z) for c, k in ((math.cos(q * math.tau / 14), math.sin(q * math.tau / 14)) for q in range(14))]      # noqa: E731
    z0 = 92 - 316
    g.loft([sec(z + z0, dx, dy + 6, a, b) for z, dx, dy, a, b in ((314, 0, -6, 18, 19), (324, 0, -6, 20, 24), (336, 0, -5, 18, 22), (352, 0, 0, 15, 20), (384, 0, 4, 15, 20), (412, -1, 8, 17, 22), (428, -4, 10, 24, 25), (446, -5, 10, 29, 25), (456, -5, 10, 28, 23), (462, -5, 10, 22, 17))], "KnobBlack", 55)
    g.lathe([(13, 458 + z0), (16, 462 + z0), (16, 466 + z0), (11, 473 + z0), (5, 477 + z0)], "KnobGrey", (4, 12, 0), 20, smooth=60)      # trim
    g.lathe([(7, 456 + z0), (7, 468 + z0), (5.5, 470 + z0)], "Red", (-21, 8, 0), 14)                                          # bombs and missiles
    g.lathe([(9, 0), (9, 7), (7, 9)], "KnobBlack", (-24, 12, 398 + z0), 14, axis="x", cap=(True, True)); g.lathe([(5.5, -4), (5.5, 1)], "Red", (-24, 12, 398 + z0), 12, axis="x", cap=(True, True))
    g.tube([(-2, 34, 424 + z0), (-2, 45, 412 + z0), (-2, 44, 396 + z0), (-2, 34, 386 + z0)], [4, 5, 5, 4], "DarkSteel", 8)
    g.prism([(8, -20), (40, -16), (40, -4), (8, 4)], 340 + z0, 345 + z0, "KnobBlack", bevel=1, bottom=True)      # the hand's rest
    flat()


def seat(g):
    """The Martin-Baker GQ-7A: a black bucket with dark cushions, a yellow kit whose striped handle stands between the knees, a hard
    grey parachute box behind the head."""
    M = move(*D(3.85, .005, 0)) @ turn((1, 0, 0), 13)

    def b(c, sz, mt, r=.008):
        g.mx = M; g.box(c, sz, mt, r); flat()
    at = lambda q: tuple((M @ np.array([*q, 1.0]))[:3])          # noqa: E731
    b((0, .13, -.14), (.380, .50, .12), "Black", .012); b((0, .15, -.07), (.370, .44, .05), "Orange", .010)
    for s in (-1, 1):
        g.mx = M
        g.loft([[(s * w, y, z) for y, z in ((-.10, -.18), (.30, -.18), (.385, -.10), (.36, .005), (.22, .035), (0, .095), (-.10, .095))] for w in (.186, .198)], "Black", 0, flip=s < 0)
        flat()
        g.tube([at((s * .192, y, z)) for y, z in ((-.10, .096), (0, .096), (.22, .036), (.36, .006), (.385, -.09))], .0075, "DarkSteel", 8)
    P.stuffed(at((0, .155, -.022)), (.40, .040, .35), "Cushion", 13)
    for s in (-1, 1):                                    # the cushion's two halves
        b((s * .002, .155, -.002), (.003, .38, .012), "Black", .001)
    b((0, -.125, .23), (.33, .07, .98), "Black", .008)
    b((0, -.066, .15), (.33, .075, .28), "Cushion", .022); b((0, -.070, .46), (.30, .07, .32), "Cushion", .020)
    for s in (-1, 1):
        b((s * .150, -.110, .812), (.096, .160, .340), "KnobGrey", .018)
        b((s * .150, -.0285, .82), (.060, .004, .060), "RedPaint", .001)
        g.tube([at(q) for q in ((s * .055, -.05, .66), (s * .075, -.012, .58), (s * .095, -.014, .30), (s * .115, .02, .06), (s * .125, .07, .012))], .017, "Cloth", 6, flat=.25)
        g.lathe([(.018, 0), (.018, .007), (.012, .010)], "DarkSteel", at((s * .125, .075, .010)), 12)
        g.lathe([(.019, 0), (.019, .40), (.014, .41)], "DarkSteel", at((s * .182, -.150, .30)), 14)
    b((0, -.140, .82), (.33, .09, .22), "Black", .010); b((0, -.075, .815), (.20, .055, .16), "Cushion", .020)
    # the kit's yellow front with the striped handle
    b((0, .372, -.040), (.098, .050, .115), "Orange", .010); b((0, .372, .019), (.072, .032, .006), "Black", .002)
    loop = [(-.034, .374, .010), (-.044, .380, .050), (-.032, .388, .088), (0, .392, .102), (.032, .388, .088), (.044, .380, .050), (.034, .374, .010)]
    q = P.curve([np.array(at(k)) for k in loop], 3)
    for k in range(len(q) - 1):
        g.tube([tuple(q[k]), tuple(q[k + 1])], .0088, "Black" if k % 3 == 1 else "Orange", 10, cap=k in (0, len(q) - 2))
    b((.192, .06, .118), (.014, .070, .030), "PitDark", .003)         # under the safety lever


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .6; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, lower, coaming, sight, arch, walls, consoles, behind, stick, seat, lambda g: P.fasteners(L.PANELS, ("canp", "seat_p", "lsub", "rsub", "lfwd", "defp", "hookp"))):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/f104", f"{ROOT}/data/cockpits/full/f104.json", cell=.16)


if __name__ == "__main__":
    main()

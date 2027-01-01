"""Build the MiG-29's full cockpit from mig29_layout.py.

    python build_mig29.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/mig29.glb, models/pits/mig29.png and data/cockpits/full/mig29.json. It takes the place of the
node MiG29_Pit of models/mig29.glb (the plain cockpit that everyone but the player keeps), so coaming, consoles,
the K-36 seat, stick and throttles are here too; the walls and the head-up display's glass stay that model's.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import jet_parts as P
import kit
import mig29_layout as L
from geo import move, turn
from jet_parts import curve, rounded, soft, cap, flat, slab
from kit import KINDS, LOOKS, MATS, SHELL, UV, picture, record
from mig29_layout import D
from soviet_parts import rounded as cushion

np = kit.np
kit.start(L.LIGHTS, 4096)
art.RES = 3.5
kit.SOFTEN = .3
P.use(D)
MATS["PitBlue"] = ("body", (172, 188, 194), .62, 0, SHELL)           # the cockpit's grey blue
MATS["PitDark"] = ("body", (118, 132, 138), .65, 0, SHELL)
MATS["Coaming"] = ("body", (70, 72, 74), .92, 0, SHELL)
MATS["Ice"] = ("body", (70, 190, 220), .45, 0, 0); MATS["Pink"] = ("body", (214, 160, 140), .5, 0, 0)
MATS["Amber"] = ("body", (240, 150, 40), .5, 0, 0)
MATS["Leather"] = ("body", (132, 100, 90), .75, 0, SHELL)
MATS["RedPaint"] = ("body", (206, 44, 34), .45, 0, SHELL)
MATS["Hose"] = ("body", (140, 122, 96), .9, 0, SHELL)


def pictures():
    picture("ball", band()); picture("card", art.compass_card(420, True)); picture("band", art.compass_band())
    for p in L.PANELS:
        for i in p["items"]:
            if i["kind"] == "dot":
                picture("sprite:" + i["id"], disc(i))
            elif i["kind"] == "nkey":
                picture("sprite:" + i["id"], art.legend(i["w"] - 2, i["h"] - 2, i["legend"], 5 if len(i["legend"]) < 2 else None, (20, 20, 20), (255, 255, 255)))
            elif i["kind"] == "redcap":
                picture("sprite:" + i["id"], art.legend(10, 10, "::", 7, (190, 190, 190), (60, 60, 60)))


def disc(i):
    r = i["r"] * 2
    if r > 5:
        return art.legend(r, r, i["legend"] or "", r * .48 if len(i["legend"]) < 3 else r * .40, (200, 200, 200), (10, 10, 10))
    return art.small(art.sprite(6, 6, 4, (255, 255, 255)))


def band():
    """The pitch band: pale above the horizon, black below it, numbers every ten degrees."""
    from PIL import Image, ImageDraw
    w, h, s = 768, 384, art.SS
    im = Image.new("RGB", (w * s, h * s), (168, 176, 178)); d = ImageDraw.Draw(im)
    Y = lambda q: (90 - q) / 180 * h * s                 # noqa: E731
    d.rectangle((0, Y(0), w * s, h * s), fill=(20, 21, 22))
    x0 = w * s * .25                                     # the slice jet cockpits see lies a quarter in
    for x in (x0,):
        for q in range(-85, 90, 5):
            if q:
                n = (17 if q % 10 == 0 else 9) * s; col = (16, 16, 17) if q > 0 else (238, 238, 230)
                d.line((x - n, Y(q), x + n, Y(q)), fill=col, width=int(1.6 * s))
                if q % 10 == 0:
                    b = (168, 176, 178) if q > 0 else (20, 21, 22)
                    d.rectangle((x - 8 * s, Y(q) - 6 * s, x + 8 * s, Y(q) + 6 * s), fill=b); d.text((x, Y(q)), str(abs(q)), font=art.font(11 * s), fill=col, anchor="mm")
    d.line((0, Y(0), w * s, Y(0)), fill=(236, 150, 50), width=int(2.6 * s))
    return art.small(im)


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def dot(g, p, i, m):
    """A round lamp."""
    r = i["r"]; q = UV["sprite:" + i["id"]]; under = i.get("bg") == "under"
    if r > 3 and not under:
        g.lathe([(r + .8, 0), (r + .8, .9), (r + .1, 1.1)], "Bezel", seg=16, cap=(False, False))
    g.item = record(dict(i, kind="lamp"), p, m, (0, 0, 0), max(4, r))
    n = 20 if r > 3 else 10
    pts = [(0, 0)] + [(r * math.cos(k * math.tau / n), r * math.sin(k * math.tau / n)) for k in range(n)]
    g.add([(x, y, .25 if under else .7) for x, y in pts], [(0, k + 1, (k + 1) % n + 1) for k in range(n)], "Lit", 0, [(q[0] + (q[2] - q[0]) * (.5 + x / r / 2), q[1] + (q[3] - q[1]) * (.5 - y / r / 2)) for x, y in pts], col=tuple(int(255 * c) for c in i["glow"]))


def bird(g, p, i, m):
    """The horizon's little aeroplane: it banks in front of the pitch band; the scale of its bank stays still."""
    r = i["r"]; R = r * 1.7; top = R - math.sqrt(R * R - r * r) - 5.6
    ink = "Ink_" + p["light"]
    # black at both sides: the band is only as wide as its window
    for s in (-1, 1):
        pts = [(s * r * .44, -r * .90), (s * r * .44, r * .90)] + [(s * r * math.sin(math.radians(q)), r * math.cos(math.radians(q))) for q in range(26, 155, 8)]
        pts = pts if s < 0 else pts[::-1]
        z = lambda x, y: -5.2 + max(0.0, math.sqrt(max(R * R - x * x - y * y, 0)) - math.sqrt(R * R - r * r)) + .9       # noqa: E731, B023
        v = [(x, y, z(x, y)) for x, y in pts]
        c = (s * r * .72, 0, z(s * r * .72, 0) + .4)
        n = len(v)
        tri = []
        for k in range(n):
            a, b = v[k], v[(k + 1) % n]
            up = (a[0] - c[0]) * (b[1] - c[1]) - (a[1] - c[1]) * (b[0] - c[0]) > 0
            tri.append((k, (k + 1) % n, n) if up else ((k + 1) % n, k, n))
        g.add(v + [c], tri, "Void", 0)
    for s in (-1, 1):
        for a, w, k0 in ((0, .7, .84), (5, .3, .90), (10, .3, .90), (15, .6, .84), (20, .3, .90), (25, .3, .90), (30, .6, .84), (45, .6, .84), (60, .6, .84)):
            q = math.radians(a); c, d = s * math.cos(q), -math.sin(q)
            pts = [(c * r * k - d * t, d * r * k + c * t, top + .4) for k, t in ((k0, -w), (.97, -w), (.97, w), (k0, w))]
            g.add(pts, [(0, 1, 2, 3) if (pts[1][0] - pts[0][0]) * (pts[2][1] - pts[0][1]) - (pts[1][1] - pts[0][1]) * (pts[2][0] - pts[0][0]) > 0 else (3, 2, 1, 0)], ink, 0)
    g.item = record(dict(i, kind="needle"), p, m, (0, 0, 0), r * .6)
    for s in (-1, 1):
        g.box((s * r * .30, 0, top + 1.2), (r * .34, r * .035, .6), "White"); g.add([(s * r * .47, r * .018, top + 1.5), (s * r * .47, -r * .018, top + 1.5), (s * r * .74, -r * .14, top + 1.5), (s * r * .74, -r * .105, top + 1.5)], [(0, 1, 2, 3) if s > 0 else (3, 2, 1, 0)], "White", 0)
    g.box((0, r * .16, top + 1.2), (r * .03, r * .16, .6), "White"); g.lathe([(r * .06, top + .9), (r * .06, top + 1.9), (r * .03, top + 2.2)], "White", seg=12)
    g.item = 0


def mark(g, p, i, m):
    """A small pointer beside a scale; it slides from `reach` below the middle to `reach` above."""
    a, b = i["cal"][0], i["cal"][-1]
    d = dict(i, kind="needle", slide=(0, 1)); d.pop("cal")
    g.item = record(d, p, m, (0, 0, 0), 5, slide_mm=[0, round(i["reach"] * L.K / 1000, 5)], cal=[list(a), list(b)])
    s, z = i["side"], i["size"]
    pts = [(-s * z * .35, z * .42, 1.6), (-s * z * .35, -z * .42, 1.6), (s * z * .5, 0, 1.6)]
    g.add(pts, [(0, 1, 2) if s > 0 else (2, 1, 0)], "Ink_" + p["light"], 0)


def ringbut(g, p, i, m):
    """A push button deep in an orange cup, so that nobody leans on it."""
    r = i["r"]
    g.lathe([(r * .92, 0), (r, 5), (r * 1.08, 9.5), (r * .98, 10.2), (r * .80, 8.5), (r * .70, 1.0)], "Orange", seg=26, cap=(False, False)); g.lathe([(r * .70, .6), (0.01, .8)], "Void", seg=20)
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), r + 3, press=.003)
    g.lathe([(r * .42, .8), (r * .42, 5.4), (r * .32, 6.2)], "Amber", seg=18); g.lathe([(r * .22, 6.3), (.01, 6.5)], "White", seg=12)


def redcap(g, p, i, m):
    """The master warning: a round red lamp that is pressed."""
    g.lathe([(10, 0), (10, 5), (8.6, 7), (8, 7)], "Steel", seg=24, cap=(False, False))
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), 12, press=.003)
    g.mats["RedCap"] = ("body", (255, 40, 24), .3, 0, kit.LAMP)
    g.lathe([(7.6, 2), (7.6, 12), (6.6, 14.4), (4, 15.2)], "RedCap", seg=24)


def nkey(g, p, i, m):
    """A square key in an orange frame; its figure lights when it is chosen."""
    w, h = i["w"], i["h"]
    g.box((0, 0, .6), (w + 2, h + 2, 1.2), "Bezel")
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), max(w, h) / 2 + 2, press=.0025)
    g.box((0, 0, 3.2), (w, h, 6.4), "Amber", 1.2); g.quad((0, 0, 6.45), w - 3.2, h - 3.2, "Lit", UV["sprite:" + i["id"]], col=tuple(int(255 * c) for c in i["glow"]))


def bigbut(g, p, i, m):
    """A pale button in a big hexagonal nut."""
    r = i["w"] / 2
    g.lathe([(r + 5, 0), (r + 5, 2.6), (r + 3.6, 3.6)], "DarkSteel", seg=6, smooth=10); g.lathe([(r + 3.4, 3.4), (r + 3.4, 5), (r + .4, 5), (r + .4, 1)], "Steel", seg=20, cap=(False, False))
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), r + 5, press=.004)
    g.lathe([(r, 1), (r, 8.5), (r - 1, 9.6)], "Ivory", seg=20)


def plug(g, p, i, m):
    """A round socket with its cap on a chain."""
    record(dict(i, kind="lamp"), None, m, (0, 0, 0), 8); kit.RECORDS.pop()
    g.lathe([(17, 0), (17, 6), (15.6, 8), (14.5, 8.6), (3, 9)], "Brass", seg=28)
    g.box((0, 0, 11), (22, 4, 4), "Steel", 1.5); g.tube([(0, -4, 11), (-4, -14, 9), (-9, -16, 3)], 1.2, "Steel", 6)


def throttles(g, p, i, m):
    """The two halves of the throttle: thick grips on one line out of the wall, on rails. They slide forward."""
    e = i["e"]; z0, z1 = (44, 96) if e == 1 else (98, 150)
    if e == 1:
        for v in (18, -20):
            g.tube([(-88, v, 0), (-88, v, 22), (246, v, 22), (246, v, 0)], 6.5 if v > 0 else 4.5, "Steel", 10)
        g.box((70, 0, .4), (230, 9, .8), "Void")
    g.item = record(dict(i, kind="throttle"), p, m, (0, 0, 0), 26, travel=i["travel"], grab=[0, 14, (z0 + z1) / 2])
    if e == 1:
        g.box((0, -1, 24), (44, 58, 20), "DarkSteel", 4)
    g.tube([(0 if e == 1 else 3, 2, 14), (0 if e == 1 else 3, 2, z0 + 2)], 9 if e == 1 else 5, "DarkSteel", 12)
    r = 25 if e == 1 else 26
    prof = [(r - 5, z0), (r - 1, z0 + 2), (r, z0 + 6), (r, z1 - 6), (r - 1.5, z1 - 1), (r - 5, z1)]
    g.lathe(prof, "PitGrip", (0, 6, 0), 26)
    for q in (z0 + 14, z0 + 24, z0 + 34):
        g.lathe([(r + .5, q - 1.2), (r + .5, q + 1.2)], "Black", (0, 6, 0), 26, cap=(False, False))
    if e == 2:                                           # on the inner end: radio, speed brake, target box, zoom
        for x, y, rr, mt, h in ((0, 20, 5, "KnobGrey", 7), (-12, 8, 5, "KnobGrey", 8), (12, 8, 5, "Ivory", 6), (0, -8, 7, "KnobGrey", 5), (0, 6, 4, "Red", 5)):
            g.lathe([(rr, z1 - 1), (rr, z1 + h), (rr * .7, z1 + h + 1)], mt, (x, y, 0), 12)
        g.lathe([(9, -10), (9, 10)], "KnobGrey", (22, 18, 118), 14, axis="x", cap=(True, True))
    else:
        g.box((22, 14, 70), (12, 8, 24), "DarkSteel", 2)


def crossknob(g, p, i, m):
    """The radio's channel knob: a cross to turn with a glove on."""
    r = i["r"]
    g.lathe([(r * .7, 0), (r * .7, 2)], "DarkSteel", seg=20)
    g.item = record(dict(i, kind="rotary"), p, m, (0, 0, 0), r + 2, deg=list(i["degs"]), ax="z")
    for a in (0, 90):
        g.mx = m @ turn((0, 0, 1), a); g.box((0, 0, 9), (r * .52, r * 2, 14), "Pink", 3.4)
    g.mx = m; g.lathe([(r * .30, 16), (r * .22, 16.6)], "Pink", seg=12); g.box((0, r * .78, 16.05), (1.4, r * .35, .3), "White")


def rotvalve(g, p, i, m):
    """The oxygen's main valve: a ribbed blue-black hand wheel with a bar across it."""
    r = i["r"]
    g.lathe([(r * 1.1, 0), (r * 1.1, 4), (r * .9, 7)], "PitBlue", seg=28)
    g.item = record(dict(i, kind="rotary"), p, m, (0, 0, 0), r, deg=list(i["degs"]), ax="z")
    cog = lambda k, z: [((k - (1.8 if q % 3 == 0 else 0)) * math.cos(q * math.tau / 36), (k - (1.8 if q % 3 == 0 else 0)) * math.sin(q * math.tau / 36), z) for q in range(36)]         # noqa: E731
    g.loft([cog(r, 7), cog(r, 20), cog(r * .9, 23)], "KnobBlack", 30); g.box((0, 0, 26), (r * .42, r * 1.7, 9), "KnobBlack", 3); g.box((0, r * .62, 30.6), (2, r * .34, .4), "White")


# levers and handles
def gear29(g, p, i, m):
    """The gear lever: a flat arm with a clear ribbed wheel at its end, in a slot."""
    g.box((0, 0, .5), (11, 60, 1), "Void")
    for s in (-1, 1):
        g.box((s * 6.4, 0, 1), (1.4, 62, 2), "White")
    g.item = record(i, p, m, (0, 0, -14), 24, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 56])
    g.box((0, 0, 16), (6, 14, 60), "KnobBlack", 2)
    g.lathe([(14, -7), (15.5, -5), (15.5, 5), (14, 7)], "Clear", (0, 0, 56), 26, axis="x", cap=(True, True))
    for x in (-3.6, 0, 3.6):
        g.lathe([(16.1, x - .8), (16.1, x + .8)], "KnobGrey", (0, 0, 56), 26, axis="x", cap=(True, True))


def pitot(g, p, i, m):
    """The pitot lever: steel, with a red end."""
    g.lathe([(7, 0), (7, 3), (5, 4)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 2), 13, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 26])
    g.tube([(0, 0, 0), (0, 0, 20)], 3, "Steel", 8); g.lathe([(4, 18), (5.6, 21), (5.6, 28), (3.5, 31)], "RedPaint", seg=14)


def redloop(g, p, i, m):
    """The emergency gear handle: a red loop to pull."""
    g.lathe([(7, 0), (7, 4)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 0), 22, slide_out=i["travel"], grab=[0, -22, 14])
    g.tube([(0, 6, -40), (0, 6, 8)], 2.6, "Steel", 8)
    g.tube([(-7, 8, 9), (-10, -10, 13), (-9, -38, 17), (0, -45, 18), (9, -38, 17), (10, -10, 13), (7, 8, 9)], 4.4, "RedPaint", 8, close=True)


def cover(g, p, i, m):
    """A cover hinged at its upper edge, and the switch it keeps from being touched."""
    for s in (-1, 1):
        g.box((s * 7, 12, 3), (2, 6, 6), "DarkSteel")
    g.lathe([(4, 0), (4, 2), (2.4, 3.4), (1.6, 9), (2.0, 10), (.4, 10.6)], "Steel", (0, -4, 0), seg=10)
    g.item = record(i, p, m, (0, 13, 4), 13, deg=list(i["swing"]), ax="x", grab=[0, -11, 12])
    g.loft([[(x, y + 13, z + 4) for x, y, z in ((-w, y0, 0), (w, y0, 0), (w, y0, h), (-w, y0, h))] for y0, w, h in ((1, 6, 4), (-5, 6.4, 10), (-21, 6.4, 11), (-28, 6, 7))], i.get("col", "Red"), 30)


def frame(g, p, i, m):
    """The wire frame over a block of switches: pulled down, its bars push them all to ON at once."""
    w, h = i["w"] / 2, i["h"]
    for s in (-1, 1):
        g.lathe([(4, -4), (4, 4)], "Steel", (s * (w + 4), 2, 7), 12, axis="x", cap=(True, True)); g.box((s * (w + 4), 0, 3), (7, 12, 6), "PitBlue", 1)
    g.item = record(i, p, m, (0, 2, 7), 16, deg=[i["swing"][1], i["swing"][0]], ax="x", grab=[0, h, 18])
    g.tube([(-w, 2, 7), (-w, 10, 21), (-w, h - 6, 24), (-w + 6, h, 24), (w - 6, h, 24), (w, h - 6, 24), (w, 10, 21), (w, 2, 7)], 2.2, "PitBlue", 8)
    for x in (-w / 3, w / 3):
        g.tube([(x, h, 24), (x, 6, 24)], 1.7, "PitBlue", 6)
    for y in (14, h * .52):
        g.tube([(-w, y, 23), (w, y, 23)], 1.7, "PitBlue", 6)


def fork(g, p, i, m):
    """One of the three oxygen levers: a steel fork with a coloured tongue."""
    g.item = record(i, p, m, (0, 0, 2), 15, deg=list(i["swing"]), ax="y", grab=[-18, 0, 10])
    g.lathe([(7, -5), (7, 5)], "Steel", (0, 0, 4), 16, axis="y", cap=(True, True)); g.box((-15, 0, 7), (26, 9, 7), i["col"], 1.5)


def airlev(g, p, i, m):
    """The cockpit air's lever: a black ball on a cranked arm, over a yellow quadrant."""
    g.box((0, -16, 1), (74, 7, 2), "Yellow", .8); g.box((0, -16, 2.1), (66, 2.4, .6), "Void")
    g.item = record(i, p, m, (0, -22, 0), 20, deg=[-a for a in i["swing"]], ax="z", grab=[0, 28, 22])
    g.lathe([(8, 0), (8, 5), (6, 7)], "DarkSteel", (0, -22, 0), 16); g.tube([(0, -22, 5), (0, 4, 8), (0, 22, 16)], 3, "Steel", 8); g.lathe([(4, 12), (9, 16), (10.5, 22), (8, 29), (3, 32)], "KnobBlack", (0, 27, -2), 16, smooth=70)


def pinflag(g, p, i, m):
    """The seat's pin: a steel pin with a round red flag."""
    g.lathe([(8, 0), (8, 5), (5, 7)], "PitBlue", seg=16)
    g.item = record(i, p, m, (0, 0, 0), 16, slide_out=i["travel"], grab=[0, -12, 14])
    g.tube([(0, 0, -20), (0, 0, 14)], 2, "Steel", 8); g.lathe([(3.5, -1), (3.5, 1)], "Steel", (0, 0, 14), 12, axis="x", cap=(True, True))
    g.lathe([(13, 0), (13, 1.6)], "RedPaint", (0, -16, 11), 24, cap=(True, True))


def redtab(g, p, i, m):
    """A small red lever flat against the wall."""
    g.lathe([(7, 0), (7, 4)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 3), 15, deg=list(i["swing"]), ax="z", grab=[0, -22, 8])
    g.box((0, -11, 6), (8, 24, 4), "RedPaint", 1.5); g.box((0, -24, 8), (12, 10, 9), "RedPaint", 3)


def canlev(g, p, i, m):
    """The canopy's lever: a grey crank with a knob, in the brown quadrant."""
    g.box((0, 6, .5), (54, 7, 1), "Void")
    g.item = record(i, p, m, (0, -14, 4), 24, deg=[-a for a in i["swing"]], ax="z", grab=[0, 40, 26])
    g.lathe([(9, 0), (9, 8), (7, 10)], "Steel", (0, -14, 0), 18); g.tube([(0, -14, 9), (0, 10, 13), (0, 26, 22)], [5, 4.4, 4], "Steel", 10)
    g.lathe([(3, -15), (8, -12), (9.5, 0), (8, 12), (3, 15)], "Steel", (0, 34, 25), 16, axis="x", smooth=70)


def striped(g, p, i, m):
    """The canopy jettison: a red handle with yellow and black bands along the sill."""
    g.box((58, 0, 5), (26, 24, 10), "Orange", 3)
    g.item = record(i, p, m, (0, 0, 0), 30, slide_out=i["travel"])
    for k in range(9):
        g.box((-56 + 12 * k, 4, 13), (12, 13, 12), "Black" if k % 3 == 2 else "Orange", 0)
    g.box((-8, -7, 14), (96, 11, 11), "RedPaint", 3)


KINDS.update(dot=dot, bird=bird, mark=mark, ringbut=ringbut, redcap=redcap, nkey=nkey, bigbut=bigbut, plug=plug, throttles=throttles, crossknob=crossknob, rotvalve=rotvalve)
LOOKS.update(gear29=gear29, pitot=pitot, redloop=redloop, cover=cover, frame=frame, fork=fork, airlev=airlev, pinflag=pinflag, redtab=redtab, canlev=canlev, striped=striped)
MATS["PitGrip"] = ("body", (96, 104, 108), .55, 0, 0)


# --- what everything stands on ----------------------------------------------------------------------------------------------
def on_face(f):
    """A plane of the layout as a drawing frame in millimetres: x right, y up, z out of it."""
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = f.r / 1000, f.u / 1000, f.n / 1000, f.o
    return m


def back(g, f, pts, mat="PitBlue", deep=16, top=-1.0):
    g.mx = on_face(f); g.prism([(u, -v) for u, v in pts][::-1], -deep, top, mat, bevel=1); flat()


def extrude(sec, x0, x1, mat):
    """A section across the aircraft (points s, y) drawn out from x0 to x1."""
    a = sum(sec[k][0] * sec[(k + 1) % len(sec)][1] - sec[(k + 1) % len(sec)][0] * sec[k][1] for k in range(len(sec)))
    P.ring_loft([(x0, sec[::1 if a > 0 else -1]), (x1, sec[::1 if a > 0 else -1])], mat, 0)


def main_panel(g):
    U, V = L.U, L.V
    f = lambda q: [(U(x), -V(y)) for x, y in q]                            # noqa: E731
    back(g, L.MAIN, f([(176, 240), (216, 238), (216, 166), (254, 126), (340, 122), (500, 126), (562, 123), (614, 107), (690, 102), (750, 107), (750, 270), (726, 274), (726, 486), (524, 486), (520, 610), (386, 610), (384, 486), (176, 486)]), "PitBlue", 14, -.5)
    back(g, L.PSR, [(-4, 46), (146, -2), (166, -2), (182, 24), (182, 122), (-4, 122)], "PitBlue", 14, 7)
    back(g, L.SLIM, [(66, -4), (164, -4), (164, 334), (150, 384), (-4, 384), (-4, 134), (28, 106), (64, 62)], "PitBlue", 14)
    back(g, L.TLP, [(-4, 8), (10, -5), (82, -5), (102, 22), (102, 306), (-4, 306)], "PitBlue", 30, 1)        # its upper corners stay under the shield
    back(g, L.A323, [(-6, -6), (122, -6), (122, 190), (-6, 190)], "PitBlue", 24, 2)
    # the recorder boxes with their little windows, either side of the head-up display's box
    for x0, x1 in ((286, 338), (562, 612)):
        g.mx = on_face(L.MAIN); u0, u1, v0, v1 = U(x0), U(x1), V(222), V(126)
        g.box(((u0 + u1) / 2, (v0 + v1) / 2, 18), (u1 - u0, v1 - v0, 36), "Black", 4)
        g.box(((u0 + u1) / 2, v1 - 34, 36.4), (26, 40, 1.6), "Bezel", .5); g.box(((u0 + u1) / 2, v1 - 34, 37.4), (19, 32, .4), "Void")
        for q in (-20, 20):
            g.lathe([(3.4, 36), (3.4, 37.4), (2.4, 38)], "DarkSteel", ((u0 + u1) / 2 + q, v0 + 8, 0), 8)
        flat()
    # the box of the head-up display behind its panel, and the padded roll the pilot's head would meet
    g.mx = on_face(L.MAIN); g.box((U(450), (V(146) + V(222)) / 2, 22), (226, 82, 46), "PitDark", 3); flat()
    roll = [(4.060 + .026 * math.cos(a) * (1 if math.cos(a) > 0 else 2.6), 1.126 + .022 * math.sin(a)) for a in (k * math.tau / 14 for k in range(14))]
    slab(roll, -.104, .104, "Coaming", 50)
    # shade round the head-down display
    g.mx = on_face(L.MAIN); a, b, c, d = U(618), U(742), V(238), V(126)
    g.box(((a + b) / 2, d + 1.5, 44), (b - a + 8, 3, 34), "Black", 1); g.box((b + 2.5, (c + d) / 2, 44), (3, d - c, 34), "Black", 1); g.box((U(682), (V(108) + V(262)) / 2, 10), (148, V(108) - V(262), 34), "Black", 3); flat()
    hood = [(49 - 54 * math.cos(math.pi * k / 16), 42 * (1 - abs(math.cos(math.pi * k / 16)) ** 5) ** .2) for k in range(17)]      # a visor over the warning lamps
    g.mx = on_face(L.TLP); g.loft([[(x, y, z) for x, z in hood] for y in (6.5, 9.5)], "Coaming", 40); g.box((102, -90, 16), (2, 196, 30), "Coaming", .8); flat()


def lip():
    """The edge of the glare shield, a smooth line from the port sill over all the instruments to the starboard one."""
    U, V, M = L.U, L.V, L.MAIN
    q = lambda px, py: M.at(U(px), -V(py), .002)                             # noqa: E731
    return soft([np.array(D(4.20, .905, -.392)), L.PSR.at(-6, 96), L.PSR.at(-6, 42), L.PSR.at(70, 18), L.PSR.at(146, -8), q(214, 158), q(250, 120), q(288, 116), q(336, 118), q(400, 122), q(500, 122), q(562, 118), q(612, 102), q(690, 98), q(752, 104), L.TLP.at(-2, -10), L.TLP.at(50, -12), L.TLP.at(100, -8), L.TLP.at(106, 60), np.array(D(4.15, .905, .392))], 96, .034)


def coaming(g):
    """The glare shield: from that edge forward and down to the foot of the windscreen."""
    Q = lip(); n = len(Q)
    mid = np.array((0, 0, .90 + L.GROUND))
    out = []
    for p in Q:
        d = np.array((p[0], 0, max(p[2] - mid[2], .02))); out.append(p + d / np.linalg.norm(d) * .010)
    aft = [.004 if k in (0, n - 1) else .020 for k in range(n)]
    # a dark curtain behind the instruments, so that no daylight comes in under the shield
    g.loft([[tuple(p + np.array((0, .030, -.002))) for p in Q], [(p[0], p[1] + .045, min(p[2], .84 + L.GROUND)) for p in Q]], "PitDark", 0, (False, False), False, flip=True)
    A = lambda pts, f: [tuple(p - np.array((0, f(k), 0))) for k, p in enumerate(pts)]                 # noqa: E731
    rows = [A(Q, lambda k: -.03), A(Q, lambda k: -.02), A(Q, lambda k: aft[k]), A(out, lambda k: aft[k]), A(out, lambda k: -.03)]
    for x, wide, high in ((3.80, .955, .82), (3.70, .92, .62), (3.57, .85, .42), (3.44, .78, .26), (3.32, .69, .13), (3.20, .60, .04), (3.12, .54, .03)):
        rows.append([D(x, .895 + max(p[2] - L.GROUND - .895, 0) * high, p[0] * wide) for p in out])
    v = [p for r in rows for p in r]
    f = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)]
    g.add(v, f, "Coaming", 50)
    # the head-up display: the lens in the shield, the frame of the glass (the glass itself is the aircraft's)
    c = D(3.92, 1.118, 0)
    g.lathe([(.064, -.03), (.064, 0), (.058, .003), (.055, .001)], "DarkSteel", c, 52); g.lathe([(.055, .0015), (.0, .006)], "Void", c, 52)
    g.box(D(3.935, 1.108, 0), (.20, .20, .03), "Black", .008)


def hud(g):
    (xt, yt), (xb, yb), hw = (4.07, 1.375), (3.92, 1.125), .115               # tools/jets/office.py hud()
    at = lambda u, q, f=0.0: D(xb + (xt - xb) * q + f, yb + (yt - yb) * q, u)       # noqa: E731
    m = 10
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q) for u, q in rim], .0032, "Black", 10)
    # one broad band round the glass, as in the photographs: two tall posts, and the pale shade that bends over from one to the other
    tall = math.hypot(xt - xb, yt - yb)
    line = [(hw, -.20), (hw, -.08), (hw, .05), (hw, .25), (hw, .45), (hw, .62), (hw, .74)] + [(u, q) for u, q in top[::-1]] + [(.04, 1.0)]
    line = line + [(-u, q) for u, q in line[::-1]]
    wide = lambda q: float(np.interp(q, (-.2, .1, .6, .86, 1.0), (.046, .040, .031, .040, .052)))        # noqa: E731

    def band(pts, lo, hi, mat, over=0.0):
        rings = []
        for k in range(lo, hi):
            a, b = np.array(pts[max(k - 1, 0)]) * (1, tall), np.array(pts[min(k + 1, len(pts) - 1)]) * (1, tall)
            more = over * min(1, (k - lo) / 2, (hi - 1 - k) / 2) + (.0001 if over else 0)       # its ends lie flush
            t = (b - a) / np.linalg.norm(b - a); n = np.array((t[1], -t[0])); u, q = pts[k]; w = wide(q) + more
            sec = [(.0035 - more, -.012 - more), (.0115 + more, -.012 - more), (.0125 + more, -.010), (.0125 + more, w - .002), (.0115 + more, w), (.0035 - more, w)]
            rings.append([at(u + n[0] * o, q + n[1] * o / tall, f) for o, f in sec])
        g.loft(rings, mat, 40, flip=True)
    band(line, 0, len(line), "PitGrip")
    band(line, 6, len(line) - 6, "PitBlue", .0011)
    for s in (-1, 1):                                                            # rubber boots where the posts go into the shield
        boot = lambda q, e: [at(s * (hw + .008) + a * (.005 + e), q, f) for a, f in rounded([(-1, -.013 - e), (1, -.013 - e), (1, .047 + e), (-1, .047 + e)], .006)]       # noqa: E731, B023
        g.loft([boot(-.16, .011), boot(-.07, .010), boot(-.035, .006), boot(-.02, .0015)], "Coaming", 50, flip=False)


def consoles(g):
    f = .33
    for s in (-1, 1):
        q = lambda *p: [(s * a, b) for a, b in p]                                   # noqa: E731, B023
        up, low = L.TOP, L.TOP - L.DEEP / 1000 * math.cos(math.radians(L.SLOPE)); i = L.OUTER - L.DEEP / 1000 * math.sin(math.radians(L.SLOPE))
        extrude(q((i, low), (L.OUTER, up), (.460, up), (.460, f), (i, f)), L.CA - .004, L.CB + .004, "PitBlue")
        extrude(q((i, .47), (.436, .50), (.4365, .62), (.460, .62), (.460, f), (i, f)), L.CB + .004, 5.31, "PitBlue")
        extrude(q((L.OUTER - .002, up - .01), (L.WT - .0005, .798), (L.WT + .014, .798), (L.OUTER + .012, up - .01)), 4.06, 5.31, "PitBlue")            # the wall above
        # shoulders: from the panel's lower corner to the console, and the foot wells' sides
        a, b = (L.SLIM.at(150, 384), L.SLIM.at(-4, 384)) if s < 0 else (L.A323.at(-6, 190), L.A323.at(122, 190))
        e, h = np.array(D(L.CA, low, s * i)), np.array(D(L.CA, up, s * L.OUTER))
        k = [tuple(a), tuple(b), tuple(h), tuple(e)]
        up_ = np.cross(np.array(k[1]) - np.array(k[0]), np.array(k[2]) - np.array(k[0]))[2] > 0
        g.add(k, [(0, 1, 2), (0, 2, 3)] if up_ else [(2, 1, 0), (3, 2, 0)], "PitBlue", 0)
        g.loft([[D(x, y, s * u) for u, y in ((.226, .325), (.236, .402), (.45, .402))] for x in (3.5, L.CA + .03)], "Floor", 0, (False, False), False, flip=s > 0)       # over the belly's round corner
        side = [D(3.62, .82, s * .30), (L.SLIM.at(156, 170) if s < 0 else L.A323.at(-6, -6)), k[0], k[3]]            # the foot wells' outer walls, down from those corners
        side = [np.array(p, float) for p in side]; side.append(np.array(D(L.CA + .02, low, s * (i + .004))))          # it ends inside the console: two sheets in one plane flicker
        g.loft([[tuple(p) for p in side], [(p[0], p[1], f + L.GROUND) for p in side]], "PitDark", 0, (False, False), False, flip=s > 0)
        g.tube([D(x, .801, s * .392) for x in (4.10, 4.4, 4.7, 5.0, 5.3)], .005, "PitDark", 8)
        for x in (4.30, 4.55, 4.78):
            g.lathe([(.0045, 0), (.0045, .002), (.003, .003)], "DarkSteel", D(x, .47, s * (i - .0005)), 8, axis="x", cap=(True, True))
        g.mx = move(*D(3.56, .47, s * .135)) @ turn((1, 0, 0), 62)                # rudder pedals: a pierced plate
        g.box((0, 0, 0), (.105, .190, .010), "DarkSteel", .003); g.box((0, .10, .012), (.110, .02, .02), "Steel", .004)
        for a_ in (-1, 0, 1):
            for b_ in (-1, 0, 1):
                g.box((a_ * .030, b_ * .052, .0055), (.012, .036, .002), "Void", .0008)
        flat(); g.tube([D(3.58, .42, s * .135), D(3.55, .34, s * .135)], .010, "DarkSteel", 8)
    g.box(D(4.40, .325, 0), (.92, 1.9, .012), "Floor"); g.box(D(3.46, .60, 0), (.62, .02, .56), "PitDark")
    for s in (-1, 1):                                                                # slotted plates in the foot wells
        for x in (3.84, 4.02, 4.20):
            for k in range(3):
                g.box(D(x, .3325, s * (.105 + .035 * k)), (.015, .12, .003), "Void", .001)
    # the pedestal under the panel and the lead of the oxygen hose
    slab([(4.075, .62), (4.075, .33), (3.66, .33), (3.66, .72), (4.02, .73)], -.062, .062, "PitDark")
    g.tube([tuple(q) for q in curve([D(5.02, .50, -.36), D(4.93, .60, -.33), D(4.84, .645, -.30), D(4.79, .60, -.25), D(4.83, .52, -.225)], 5)], .016, "Hose", 10); g.tube([D(4.70, .605, -.33), D(4.705, .66, -.31)], .020, "Steel", 12)
    g.tube([D(3.780, 1.325, .185), D(3.762, 1.400, .185)], .006, "DarkSteel", 8)       # the magnetic compass hangs from the windscreen's arch
    # the walls between the rails and the sills
    for s in (-1, 1):
        w = [(4.00, .378), (4.2, .386), (4.4, .389), (4.6, .390), (4.8, .387), (5.0, .385), (5.2, .382), (5.30, .381)]
        g.loft([[D(x, y, s * k) for x, k in w] for y in (.797, .903)], "PitBlue", 40, (False, False), False, flip=s < 0)


def behind(g):
    """The deck behind the seat with the canopy's jack."""
    slab([(5.30, .90), (5.36, .92), (5.36, .34), (5.30, .34)], -.388, .388, "PitDark")
    for s in (-1, 1):
        slab([(5.12, .36), (5.22, .38), (5.30, 1.40), (5.24, 1.40)], s * .11, s * .13, "PitDark")                 # the seat's rails


def stick(g):
    """The control stick: a tall black post with a gaiter, the grip's row of buttons on its head, the brake lever in
    front of it. It follows the pilot's hand."""
    x = 4.27
    g.lathe([(.078, .0), (.074, .012), (.052, .030), (.056, .038), (.034, .056)], "Rubber", D(x, .33, 0), 24)
    m = move(*D(x, .34, 0)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[8, 9])
    g.lathe([(27, 30), (27, 150), (24, 236), (21, 246)], "KnobBlack", seg=22); g.tube([(0, 0, 240), (0, -4, 268), (0, -2, 292)], [15, 14, 16], "DarkSteel", 14)
    sec = lambda z, dx, dy, a, b: [(dx + a * c * (abs(c) ** -.25 if abs(c) > .01 else 1), dy + b * k * (abs(k) ** -.25 if abs(k) > .01 else 1), z) for c, k in ((math.cos(q * math.tau / 16), math.sin(q * math.tau / 16)) for q in range(16))]      # noqa: E731
    g.loft([sec(286, 0, -4, 15, 17), sec(294, 0, -6, 24, 26), sec(302, 0, -4, 22, 24), sec(312, 0, 0, 17, 20), sec(350, 0, 5, 17, 21), sec(384, -1, 10, 17, 22), sec(404, -3, 14, 21, 25), sec(424, -5, 17, 32, 26), sec(448, -5, 18, 36, 25), sec(460, -5, 19, 31, 21), sec(465, -5, 19, 20, 14)], "KnobGrey", 55)
    for dx, z, r, mt in ((-27, 442, 9, "Red"), (-5, 446, 10, "KnobGrey"), (17, 442, 8, "Ice"), (-21, 420, 10, "KnobGrey")):                  # gun and rockets, trimmer, autopilot off, sight
        g.lathe([(r + 1.6, -3), (r + 1.6, 3), (r, 4)], "KnobBlack", (dx, -8, z), 18, axis="y", cap=(True, True)); g.lathe([(r * .75, -7), (r * .75, 0)], mt, (dx, -8, z), 14, axis="y", cap=(True, True))
    g.box((6, -10, 418), (11, 5, 12), "White", 1.5)
    g.tube([(-2, 44, 436), (-2, 54, 420), (-2, 50, 392), (-2, 38, 360)], [4, 5, 5, 3.4], "DarkSteel", 8)                                    # trigger under its guard
    g.tube([(-20, 14, 400), (-34, 22, 370), (-36, 24, 330), (-26, 16, 296)], [3.4, 5, 5, 4], "KnobBlack", 8, flat=.6)                         # wheel brake lever
    flat()


def seat(g):
    """The K-36: a box of a head rest between two tubes for its booms, brown leather, and the two red handles between the knees."""
    ox, oy = 1.02, .18
    E = lambda x, y, s: D(x + ox, y + oy, s)                                      # noqa: E731
    b = lambda x, y, s, sz, mt, r=.008, tilt=0: (setattr(g, "mx", move(*E(x, y, s)) @ turn((1, 0, 0), tilt)), g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r), flat())      # noqa: E731
    sl = lambda prof, *k: slab([(x + ox, y + oy) for x, y in prof], *k)               # noqa: E731
    b(3.60, .29, 0, (.46, .12, .38), "PitDark", .01, 6); 
    g.mx = move(*E(3.61, .375, 0)) @ turn((1, 0, 0), 6)                                 # the cushion, full in the middle
    g.loft([cushion(z, 0, 0, .185 - i, .21 - i, 36, .28) for z, i in ((-.03, .004), (-.012, 0), (.006, .001), (.020, .008), (.029, .022), (.034, .045), (.037, .085))], "Leather", 60); flat()
    for s in (-1, 1):
        sl([(3.34, .22), (3.34, .40), (3.44, .455), (3.86, .49), (3.99, 1.02), (4.04, 1.02), (3.90, .22)], s * .190, s * .204, "PitDark")
        b(3.45, .475, s * .197, (.11, .055, .024), "Black", .010, 0)                      # the knee paddles that swing in
        b(3.50, .455, s * .197, (.05, .06, .012), "Steel", .002)
        g.tube([E(3.985, .94, s * .165), E(4.035, 1.30, s * .165)], .032, "PitDark", 14); g.lathe([(.034, 0), (.034, .02), (.020, .035)], "Black", E(4.035, 1.298, s * .165), 14)
    b(3.89, .70, 0, (.055, .62, .36), "Leather", .024, -14); b(3.955, .70, 0, (.07, .78, .37), "PitDark", .01, -14)
    b(4.02, 1.135, 0, (.12, .25, .25), "Black", .03, -10); b(3.952, 1.13, 0, (.04, .18, .20), "Leather", .02, -10)
    for s in (-1, 1):
        b(3.945, 1.13, s * .115, (.09, .20, .03), "Black", .012, -10)
        g.tube([E(3.955, 1.03, s * .07), E(3.900, .86, s * .085), E(3.836, .60, s * .10), E(3.796, .43, s * .125), E(3.745, .408, s * .13)], .019, "Cloth", 6, flat=.25)
        g.lathe([(.022, 0), (.022, .008), (.016, .011)], "Steel", E(3.745, .412, s * .13), 12)
    # the two handles: red loops leaning apart on one bracket
    b(3.37, .37, 0, (.07, .10, .06), "Black", .008, 20); b(3.330, .392, 0, (.008, .055, .05), "Orange", .002, 20)
    for s in (-1, 1):
        q = lambda x, y, z: E(x, y, s * z)                                         # noqa: E731, B023
        loop = [q(3.355, .420, .010), q(3.335, .465, .012), q(3.316, .507, .026), q(3.311, .520, .055), q(3.316, .508, .084), q(3.334, .470, .094), q(3.350, .435, .076), q(3.357, .417, .036)]
        g.tube([tuple(p) for p in curve(loop + loop[:1], 3)[:-1]], .0080, "RedPaint", 8, close=True)


def fixings(g):
    """Turn-lock heads and screws of the boxes."""
    for p in L.PANELS:
        g.mx = kit.frame(p)
        for u, v in p.get("bolts", ()):
            g.lathe([(6, 0), (6, 3), (5.2, 3.8), (3, 3.8), (3, 3.2)], "PitDark", (u, -v, 0), 18)
        if p["id"] in ("m_right", "m_col3", "m_mid", "m_left", "slim", "sysp", "syst", "r_fore", "opener", "suit", "emer", "aru", "aoap", "flapsp"):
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
    for part in (main_panel, coaming, hud, consoles, behind, stick, seat, fixings):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/mig29", f"{ROOT}/data/cockpits/full/mig29.json", cell=.16)


if __name__ == "__main__":
    main()

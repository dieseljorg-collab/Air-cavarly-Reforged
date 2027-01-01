"""Parts that Soviet jets' full cockpits share: round signal lamps, the horizon whose little aeroplane banks, small pointers
beside a scale, levers, the K-36 seat. A build script calls use(module) with its layout first, then register().
"""
import math

import art
import kit
from geo import move, turn
from jet_parts import curve, flat, slab
from kit import KINDS, LOOKS, MATS, SHELL, UV, picture, record

L = None                      # the layout in hand (PANELS, K)

MATS["PitBlue"] = ("body", (172, 188, 194), .62, 0, SHELL)
MATS["PitDark"] = ("body", (118, 132, 138), .65, 0, SHELL)
MATS["Ice"] = ("body", (70, 190, 220), .45, 0, 0); MATS["Pink"] = ("body", (214, 160, 140), .5, 0, 0)
MATS["Amber"] = ("body", (240, 150, 40), .5, 0, 0)
MATS["Leather"] = ("body", (132, 100, 90), .75, 0, SHELL)
MATS["RedPaint"] = ("body", (206, 44, 34), .45, 0, SHELL)
MATS["Hose"] = ("body", (140, 122, 96), .9, 0, SHELL)


def use(layout):
    global L
    L = layout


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


def dot(g, p, i, m):
    """A round lamp."""
    r = i["r"]; q = UV["sprite:" + i["id"]]; under = i.get("bg") == "under"
    if r > 3 and not under:
        g.lathe([(r + .8, 0), (r + .8, .9), (r + .1, 1.1)], "Bezel", seg=16, cap=(False, False))
    g.item = record(dict(i, kind="lamp"), p, m, (0, 0, 0), max(4, r))
    n = 20 if r > 3 else 10
    pts = [(0, 0)] + [(r * math.cos(k * math.tau / n), r * math.sin(k * math.tau / n)) for k in range(n)]
    g.add([(x, y, .25 if under else .7) for x, y in pts], [(0, k + 1, (k + 1) % n + 1) for k in range(n)], "Lit", 0, [(q[0] + (q[2] - q[0]) * (.5 + x / r / 2), q[1] + (q[3] - q[1]) * (.5 - y / r / 2)) for x, y in pts], col=tuple(int(255 * c) for c in i["glow"]))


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


def crossknob(g, p, i, m):
    """The radio's channel knob: a cross to turn with a glove on."""
    r = i["r"]
    g.lathe([(r * .7, 0), (r * .7, 2)], "DarkSteel", seg=20)
    g.item = record(dict(i, kind="rotary"), p, m, (0, 0, 0), r + 2, deg=list(i["degs"]), ax="z")
    for a in (0, 90):
        g.mx = m @ turn((0, 0, 1), a); g.box((0, 0, 9), (r * .52, r * 2, 14), i.get("col", "Pink"), 3.4)
    g.mx = m; g.lathe([(r * .30, 16), (r * .22, 16.6)], i.get("col", "Pink"), seg=12); g.box((0, r * .78, 16.05), (1.4, r * .35, .3), "White")


def rotvalve(g, p, i, m):
    """The oxygen's main valve: a ribbed blue-black hand wheel with a bar across it."""
    r = i["r"]
    g.lathe([(r * 1.1, 0), (r * 1.1, 4), (r * .9, 7)], "PitBlue", seg=28)
    g.item = record(dict(i, kind="rotary"), p, m, (0, 0, 0), r, deg=list(i["degs"]), ax="z")
    cog = lambda k, z: [((k - (1.8 if q % 3 == 0 else 0)) * math.cos(q * math.tau / 36), (k - (1.8 if q % 3 == 0 else 0)) * math.sin(q * math.tau / 36), z) for q in range(36)]         # noqa: E731
    g.loft([cog(r, 7), cog(r, 20), cog(r * .9, 23)], "KnobBlack", 30); g.box((0, 0, 26), (r * .42, r * 1.7, 9), "KnobBlack", 3); g.box((0, r * .62, 30.6), (2, r * .34, .4), "White")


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


def canlev(g, p, i, m):
    """The canopy's lever: a grey crank with a knob, in the brown quadrant."""
    g.box((0, 6, .5), (54, 7, 1), "Void")
    g.item = record(i, p, m, (0, -14, 4), 24, deg=[-a for a in i["swing"]], ax="z", grab=[0, 40, 26])
    g.lathe([(9, 0), (9, 8), (7, 10)], "Steel", (0, -14, 0), 18); g.tube([(0, -14, 9), (0, 10, 13), (0, 26, 22)], [5, 4.4, 4], "Steel", 10)
    g.lathe([(3, -15), (8, -12), (9.5, 0), (8, 12), (3, 15)], "Steel", (0, 34, 25), 16, axis="x", smooth=70)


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


def seat(g, D, ox, oy, s0=0.0, low=0.0):
    """The K-36: a box of a head rest between two tubes for its booms, brown leather, and the two red handles between the knees."""
    E = lambda x, y, s: D(x + ox, y + oy, s + s0)                                      # noqa: E731
    b = lambda x, y, s, sz, mt, r=.008, tilt=0: (setattr(g, "mx", move(*E(x, y, s)) @ turn((1, 0, 0), tilt)), g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r), flat())      # noqa: E731
    sl = lambda prof, a, b_, mt: slab([(x + ox, y + oy) for x, y in prof], a + s0, b_ + s0, mt)               # noqa: E731
    b(3.60, .29, 0, (.46, .12, .38), "PitDark", .01, 6); 
    g.mx = move(*E(3.61, .375, 0)) @ turn((1, 0, 0), 6)                                 # the cushion, full in the middle
    g.loft([rounded(z, 0, 0, .185 - i, .21 - i, 36, .28) for z, i in ((-.03, .004), (-.012, 0), (.006, .001), (.020, .008), (.029, .022), (.034, .045), (.037, .085))], "Leather", 60); flat()
    for s in (-1, 1):
        sl([(3.34, .22), (3.34, .40), (3.44, .455), (3.86, .49), (3.99, 1.02), (4.04, 1.02), (3.90, .22)], s * .190, s * .204, "PitDark")
        b(3.45, .475, s * .197, (.11, .055, .024), "Black", .010, 0)                      # the knee paddles that swing in
        b(3.50, .455, s * .197, (.05, .06, .012), "Steel", .002)
        g.tube([E(3.985, .94, s * .165), E(4.035, 1.30 - low, s * .165)], .032, "PitDark", 14); g.lathe([(.034, 0), (.034, .02), (.020, .035)], "Black", E(4.035, 1.298 - low, s * .165), 14)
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


def airlev(g, p, i, m):
    """The cockpit air's lever: a black ball on a cranked arm, over a yellow quadrant."""
    g.box((0, -16, 1), (74, 7, 2), "Yellow", .8); g.box((0, -16, 2.1), (66, 2.4, .6), "Void")
    g.item = record(i, p, m, (0, -22, 0), 20, deg=[-a for a in i["swing"]], ax="z", grab=[0, 28, 22])
    g.lathe([(8, 0), (8, 5), (6, 7)], "DarkSteel", (0, -22, 0), 16); g.tube([(0, -22, 5), (0, 4, 8), (0, 22, 16)], 3, "Steel", 8); g.lathe([(4, 12), (9, 16), (10.5, 22), (8, 29), (3, 32)], "KnobBlack", (0, 27, -2), 16, smooth=70)


def on_face(f):
    """A plane of the layout as a drawing frame in millimetres: x right, y up, z out of it."""
    np = kit.np
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = f.r / 1000, f.u / 1000, f.n / 1000, f.o
    return m


KINDS.update(domelamp=domelamp, dot=dot, bird=bird, mark=mark, ringbut=ringbut, redcap=redcap, nkey=nkey, bigbut=bigbut, crossknob=crossknob, rotvalve=rotvalve, throttles=throttles, slider=slider)
LOOKS.update(gear29=gear29, frame=frame, airlev=airlev, redloop=redloop, cover=cover, canlev=canlev, pinflag=pinflag, redtab=redtab)

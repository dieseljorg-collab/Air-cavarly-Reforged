"""The C-130H's paint: the U.S. Air Force's 1980s wrap-round camouflage of two dark greens and dark grey, panel
lines and rivets, soot behind the engines, small black lettering, star and bar, and the instrument panels."""
import math

import numpy as np
from PIL import Image, ImageDraw

import c130h_hull as H
import mil_lib as K
import own_lib as O
import paint as P
from uh1h_paint import gauge, horizon
from uh60_paint import Flat, Pan, font

PPM = 68.0
INK, AMB, GRN, RED = (222, 222, 212), (214, 160, 40), (64, 170, 130), (196, 44, 34)
GREEN, FOREST, GREY = (76, 88, 66), (88, 104, 66), (82, 86, 88)
BLK = (26, 27, 27)
PANEL = (1.90, .62)
PIT_PPM = 640


class Wrap:
    """Three colours in big soft-edged patches, one field over the whole aeroplane."""
    P = 24

    def __init__(self):
        w, h = 44 * self.P, 24 * self.P
        a, c = P.field(w, h, 3.4 * self.P, 130, 2), P.field(w, h, 3.0 * self.P, 1754, 2)
        self.a, self.c = a, c
        self.ta, self.tc = np.quantile(a, .40), np.quantile(c, .60)

    def paint(self, X, Y):
        i = np.clip((X * self.P).astype(int), 0, self.a.shape[1] - 1)
        j = np.clip((Y * self.P).astype(int), 0, self.a.shape[0] - 1)
        sa = np.clip((self.a[j, i] - self.ta) * 40 + .5, 0, 1)[..., None]
        sc = np.clip((self.c[j, i] - self.tc) * 40 + .5, 0, 1)[..., None]
        out = np.array(GREY, np.float32) * (1 - sa) + np.array(GREEN, np.float32) * sa
        return out * (1 - sc) + np.array(FOREST, np.float32) * sc


WRAP = Wrap()


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 2046, 450, -.03, 0)
    a.region("wing", 0, 452, 980, 240, 0, 11.0, 48)
    a.region("fin", 982, 452, 574, 350, 17.5, 3.95, 48)
    a.region("stab", 1558, 452, 394, 232, 0, 23.45, 48)
    a.region("pod", 0, 694, 558, 236, 8.62, 0)
    a.region("nac", 560, 694, 398, 132, 9.15, 0, 75)
    for i, sd in enumerate("LR"):
        a.region("star" + sd, 1558 + 190 * i, 686, 188, 96, 0, 0)
        a.region("usaf" + sd, 1558 + 244 * i, 784, 242, 34, 0, 0)
        a.region("ser" + sd, 1558 + 142 * i, 820, 140, 50, 0, 0)
        a.region("resc" + sd, 1844 + 72 * i, 820, 70, 50, 0, 0)
    a.region("flag", 560, 828, 74, 42, 0, 0)
    a.region("mac", 636, 828, 170, 42, 0, 0)
    a.region("wstar", 1000, 804, 230, 120, 0, 0)
    a.region("wusaf", 1232, 804, 300, 84, 0, 0)
    a.region("nnum", 808, 828, 90, 42, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live, a.live_sub = {}, {}


def panels(a):
    y0 = 934
    p = Pan(a, "pMain", *PANEL, 0, y0, PIT_PPM, (38, 39, 40))
    g = lambda u, v, r, labels, **k: gauge(p, u, v, r, labels, **{"col": INK, "size": .18, **k})          # noqa: E731
    for cx, d in ((.335, 1), (1.565, -1)):          # either pilot
        p.square(cx, .455, .070); horizon(p, cx, .455, .062)
        p.square(cx, .290, .070); g(cx, .290, .062, ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"], zero=0, span=360, minor=6, kind="heading", full=360)
        g(cx - .140, .470, .045, ["0", "50", "100", "150", "200", "250", "300", "350"], zero=0, span=330, minor=5, kind="airspeed", full=350, unit="KNOTS")
        g(cx - .140, .370, .036, [str(i) for i in range(10)], zero=0, span=360, minor=5, needle=.3)
        g(cx + .140, .470, .045, [str(i) for i in range(10)], zero=0, span=360, minor=5, title="ALT", unit="100 FT", kind="altitude", full=1000)
        g(cx + .140, .360, .042, ["6", "4", "2", "0", "2", "4", "6"], zero=100, span=340, minor=5, kind="vsi", full=6000, unit="1000 FPM")
        g(cx + .140, .260, .036, ["0", "1", "2", "5", "10", "15"], zero=0, span=320, minor=4, kind="radalt", full=1500, title="RAD ALT", size=.16)
        g(cx - .140, .275, .030, ["12", "3", "6", "9"], zero=0, span=360, minor=5, needle=.30, needles=2, kind="clock", full=60, size=.26)
        g(cx - .235, .470, .032, ["0", "", "2", "", "4"], zero=215, span=290, minor=3, needle=.3)
        p.plate(cx - .140, .175, .10, .080); p.tog(cx - .175, cx - .105, .175, 3)
        p.plate(cx + .010, .160, .15, .090); p.screen(cx + .010, .175, .10, .024, (24, 46, 34), 1); p.kn(cx - .03, .140, .008, .012); p.kn(cx + .05, .140, .008, .012)
        g(cx + .140, .165, .034, ["0", "", "", "", "3"], zero=215, span=290, minor=3, needle=.5)
        p.text(cx + .235, .55, "WARNING", .006)
    # four engines, seven rows
    for i, (t, n, arcs) in enumerate((("TORQUE", .30, ((.25, .85, GRN),)), ("% RPM", .76, ((.70, .78, GRN),)), ("TURB INLET TEMP", .45, ((.40, .70, GRN), (.70, .80, AMB))), ("FUEL FLOW", .35, ()), ("OIL TEMP", .55, ((.40, .70, GRN),)), ("OIL PRESS", .55, ((.45, .65, GRN),)), ("OIL QTY", .70, ()))):
        v = .560 - .076 * i
        for j in range(4):
            g(.785 + .072 * j, v, .0305, ["0", "", "4", "", "8", "", "12"], zero=215, span=290, minor=2, needle=n + .012 * ((j * 7 + i * 3) % 4), size=.2, arcs=arcs)
        p.text(.893, v + .0375, t, .0056)
    # right of the engines: hydraulics, gear lever's panel, flaps, radios
    for j in range(2):
        for i in range(3):
            g(1.110 + .068 * j, .560 - .075 * i, .028, ["0", "", "2", "", "4"], zero=215, span=290, minor=3, needle=.7, arcs=((.65, .78, GRN),))
    p.text(1.144, .600, "HYDRAULIC PRESSURE", .0056)
    p.plate(1.144, .250, .150, .170, (28, 28, 30)); p.text(1.144, .322, "LANDING GEAR", .0058); p.lamps(1.110, .275, .050, .050, 1, 3)
    g(1.144, .110, .034, ["UP", "", "50", "", "DN"], zero=215, span=250, minor=1, needle=.0, title="FLAPS")
    p.plate(.612, .400, .110, .330, (28, 28, 30))
    for k, t in enumerate(("DOOR OPEN", "GEAR", "BLEED", "PROP LOW OIL", "HYD", "GEN OUT", "AUTOPILOT", "FUEL")):
        u, v = .612, .540 - .036 * k
        p.d.rectangle(p._box(u, v, .098, .030), fill=(22, 21, 22), outline=(84, 80, 78), width=1); p.text(u, v, t, .0058, (140, 132, 122))
    p.plate(.950, .055, 1.10, .085, (30, 31, 32)); p.tog(.480, .860, .058, 9); p.kn(.920, .058, .011, .016); p.kn(.990, .058, .011, .016); p.keys(1.200, .056, .20, .050, 6, 2)
    p.finish()

    blk = (32, 33, 34)
    p = Pan(a, "pOver", 1.10, .62, 1218, y0, 540, (32, 33, 35))
    for i in range(4):          # four fire handles along the front, the fuel mimic, electrics, bleed air
        u = .235 + .21 * i
        p.plate(u, .060, .16, .070, (150, 126, 30)); p.d.rectangle(p._box(u, .060, .13, .036), fill=(150, 30, 24), outline=(20, 20, 20), width=2); p.text(u, .060, "FIRE PULL  %d" % (i + 1), .010)
        g2 = (u, .210)
        p.dial(*g2, .038, needle=60 + 20 * i, big=10); p.kn(u, .140, .013, .018)
        p.d.line((*p.p(u, .125), *p.p(u, .100)), fill=(190, 190, 180), width=3)
        p.dial(u, .400, .032, needle=120, big=8); p.tog(u - .04, u + .04, .345, 2)
        p.dial(u, .500, .032, needle=150, big=8); p.tog(u - .04, u + .04, .560, 2)
    p.d.line((*p.p(.10, .125), *p.p(1.0, .125)), fill=(190, 190, 180), width=3)
    p.text(.55, .270, "FUEL MANAGEMENT", .012); p.text(.55, .448, "ELECTRICAL", .012); p.text(.55, .605, "AIR CONDITIONING AND PRESSURIZATION", .010)
    for u in (.06, 1.04):
        p.plate(u, .36, .09, .46, (28, 29, 31)); p.lamps(u, .45, .06, .16, 2, 6); p.kn(u, .25, .013, .018); p.kn(u, .19, .013, .018)
    p.finish()
    p = Pan(a, "pPed", .52, .62, 1814, y0, 440, blk)
    for i in range(4):
        for j in range(3):
            u, v = .095 + .165 * j, .540 - .155 * i
            p.plate(u, v, .150, .140, (27, 28, 29)); p.text(u, v + .055, (("UHF", "VHF", "HF"), ("TACAN", "ILS", "ADF"), ("TRIM", "AUTOPILOT", "RADAR"), ("ICS", "LIGHTS", "IFF"))[i][j], .009)
            if i < 2:
                p.screen(u, v + .020, .090, .022, (54, 24, 14), 0); p.kn(u - .045, v - .030, .011, .016); p.kn(u, v - .030, .011, .016); p.kn(u + .045, v - .030, .011, .016)
            else:
                p.tog(u - .05, u + .05, v + .015, 4); p.kn(u, v - .035, .013, .018)
    p.finish()

    # quilt, floor, flight deck floor, relay rack
    y1 = 1390
    p = P.Panel(a, "quilt", .8, .8, 0, y1, 240, (118, 124, 112))
    k = p.k
    rng = np.random.default_rng(4)
    for i in range(2):
        for j in range(2):
            x, y, w = i * .4 * k, j * .4 * k, .4 * k
            t = int(6 * rng.random())
            p.d.rectangle((x, y, x + w, y + w), fill=(108 + t, 114 + t, 104 + t))
            p.d.rounded_rectangle((x + w * .04, y + w * .04, x + w * .96, y + w * .94), w * .08, fill=(118 + t, 124 + t, 113 + t))
            for q in (.35, .67):
                p.d.line((x + w * .05, y + w * q, x + w * .95, y + w * q), fill=(98, 104, 94), width=2)
            p.d.line((x, y, x + w, y), fill=(84, 90, 80), width=3); p.d.line((x, y, x, y + w), fill=(84, 90, 80), width=3)
            for dx, dy in ((0, 0), (w / 2, 0), (0, w / 2)):
                p.d.ellipse((x + dx - 4, y + dy - 4, x + dx + 4, y + dy + 4), fill=(60, 62, 58))
    p.finish()
    p = P.Panel(a, "floor", 1.0, 1.0, 194, y1, 300, (92, 95, 95))
    k = p.k
    for _ in range(260):
        x, y, t = rng.random() * k, rng.random() * k, rng.random() * .5 - .25
        ln, c0 = (.02 + .16 * rng.random()) * k, int(74 + 50 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c0, c0 + 2, c0), width=2)
    for i in range(2):
        for j in range(2):          # tie-down rings in their dishes
            x, y = p.p(.25 + .5 * i, .25 + .5 * j)
            p.d.ellipse((x - 13, y - 13, x + 13, y + 13), fill=(48, 50, 50)); p.d.arc((x - 8, y - 8, x + 8, y + 8), 0, 360, fill=(140, 142, 138), width=3)
    p.d.line((0, 1, k, 1), fill=(52, 54, 54), width=4); p.d.line((1, 0, 1, k), fill=(52, 54, 54), width=4)
    p.finish()
    p = P.Panel(a, "pfloor", .6, .6, 496, y1, 240, (42, 43, 45))
    k = p.k
    for _ in range(90):
        x, y, t = rng.random() * .6 * k, rng.random() * .6 * k, rng.random() * 6.3
        ln, c0 = (.01 + .04 * rng.random()) * k, int(52 + 34 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c0, c0, c0), width=2)
    p.finish()
    p = Pan(a, "rack", .80, 1.40, 642, y1, 210, (96, 102, 92))
    for j in range(7):
        for i in range(2):
            u, v = .21 + .38 * i, .11 + .195 * j
            p.plate(u, v, .35, .175, ((44, 45, 46), (90, 96, 86), (30, 31, 32))[(i + j) % 3], (70, 74, 68))
            p.label(u, v + .055, .16); p.lamps(u + .08, v, .10, .05, 3, 2)
    a.knobs["rack"] = []
    p.finish()


def base(c, X=None, Y=None):
    c.rgb = WRAP.paint(c.X if X is None else X, c.Y if Y is None else Y)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .025), **k)


def dusty(c, y0, h, amount):
    d = np.clip((y0 - c.Y) / h, 0, 1)[..., None] * amount
    c.rgb = c.rgb * (1 - d) + np.array([104, 95, 74], np.float32) * d


def vgrid(c):
    return np.repeat((c.r["v0"] + (c.h - np.arange(c.h) - .5) / c.ppm).astype(np.float32)[:, None], c.w, 1)


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c, c.X, vgrid(c) + 2)
    # the radome's black rubber coat, its rim leaning aft below the glass; black round the crew's windows
    t = np.clip((1.20 + .30 * np.clip(1.6 - c.Y, -.5, 1.2) - c.X) * 40, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - t) + np.array((40, 41, 42), np.float32) * t
    for x in (1.54, 2.13, 2.75, 3.39, 4.23, 5.30, 6.55, 7.80, 8.85, 11.35, 12.95, 14.65, 16.20, 17.65, 18.55, 19.35, 20.30, 21.10, 22.0, 22.9, 23.9, 25.2, 26.4, 27.6, 28.3):
        c.ring(x, 150, .08)
    for i in range(40):
        x = 5.9 + .52 * i
        c.ring(x, 34, .10)
    for y in (3.30, 2.60, 1.92, .42):
        c.line((3.4, y), (17.6, y), k=100, rivets=.08)
    c.line((5.3, 1.05), (16.2, 1.05), k=80, rivets=.08)
    c.line((17.7, 3.30), (24.4, 3.75), k=100, rivets=.08)
    c.poly(H.CDOOR, r=.05, rivets=.07); c.poly(H.PDOOR, r=.06, rivets=.07)
    c.line(H.HINGE, H.R_LOW, H.D_END, k=170, rivets=.08)
    for x0, x1, y0, y1 in ((2.75, 3.10, .72, 1.20), (1.70, 2.10, 1.05, 1.45), (5.6, 6.1, 1.75, 2.25), (7.9, 8.4, 2.2, 2.6), (13.2, 13.5, 2.10, 2.35), (18.0, 18.5, 1.6, 2.1), (19.6, 20.1, 2.2, 2.7), (10.8, 11.2, 2.4, 2.8)):
        rect(c, x0, x1, y0, y1, rivets=.06)
    for x, y in ((3.62, 2.30), (6.9, 2.2), (9.2, 2.5), (12.2, 2.4), (18.9, 3.1), (21.4, 3.3)):
        c.disc(x, y, .05, k=170)
    c.smoke(14.3, 3.0, 9.0, .55, .22)
    top = (c.Y > 3.95) & (c.X > 5.2) & (c.X < 9.6)          # walkway on the back
    c.rgb[top] = c.rgb[top] * .82
    dusty(c, .55, .7, .22)
    c.finish(1, .09)

    c = P.Canvas(a, "pod", H.SponSkin())
    base(c, c.X, vgrid(c) + 2.2)
    for x in (9.2, 10.6, 11.42, 13.0, 14.58, 15.5):
        c.ring(x, 150, .08)
    c.line((9.0, 1.60), (16.3, 1.70), k=110, rivets=.08); c.line((11.42, .90), (14.58, .90), k=170, rivets=.06)
    rect(c, 10.55, 11.05, .22, .80, rivets=.06); rect(c, 10.5, 10.9, 1.12, 1.45, rivets=.06); rect(c, 14.7, 15.1, .62, .80, rivets=.06); rect(c, 14.7, 15.1, .32, .50, rivets=.06)
    dusty(c, .70, .7, .30)
    c.finish(2, .10)

    c = P.Canvas(a, "wing", Flat(0, 20.5, 11.0, 16.0))
    base(c, c.Y + 14, c.X + 2)
    sp = lambda f, s: H.wing_at(s)[0] + (H.wing_at(s)[1] - H.wing_at(s)[0]) * f          # noqa: E731
    for f in (.14, .33, .55, .62):
        c.line((0, sp(f, 0)), (5.67, sp(f, 5.67)), (20.0, sp(f, 20.0)), k=120, rivets=.10)
    for s in [1.2, 2.4, 4.0, 5.67, 7.0, 8.4, 9.8, 11.2, 12.6, 14.0, 15.4, 16.8, 18.2, 19.5]:
        c.line((s, sp(.02, s)), (s, sp(.62, s)), k=130 if s != 5.67 else 200, rivets=.10)
    for s in (6.4, 7.8, 9.2, 13.4, 14.7, 16.1, 17.5, 18.8):          # tank inspection covers
        q = sp(.44, s)
        c.poly([(s - .38, q - .13), (s + .38, q - .13), (s + .38, q + .13), (s - .38, q + .13)], r=.10, k=110)
    for s, k in ((5.10, .5), (10.27, .5)):          # soot behind the engines
        m = np.exp(-((c.X - s) / .42) ** 2) * np.clip((c.Y - 13.2) / 2, 0, 1) * k
        c.rgb = c.rgb * (1 - m[..., None]) + np.array([26, 24, 22], np.float32) * m[..., None]
    for s0, s1 in ((2.6, 4.4), (6.2, 13.0)):
        c.line((s0, sp(.70, s0)), (s1, sp(.70, s1)), k=90, rivets=.10)
    c.finish(3, .08)

    c = P.Canvas(a, "stab", Flat(0, 8.2, 23.45, 28.28))
    base(c, c.Y, c.X + 6)
    for f in (.12, .36, .58):
        c.line((0, 23.60 + 4.5 * f), (8.0, 25.15 + 1.95 * f), k=120, rivets=.10)
    for s in (1.3, 2.6, 3.9, 5.2, 6.5, 7.7):
        c.line((s, 23.65 + .19 * s), (s, 26.4), k=130, rivets=.10)
    c.finish(4, .08)

    c = P.Canvas(a, "fin", Flat(17.5, 29.45, 3.95, 11.24))
    base(c, c.X, c.Y + 6)
    for y in (5.35, 6.6, 7.9, 8.95, 10.2, 10.75):
        c.line((22.9 + (y - 5.3) * .50, y), (28.8 - (y - 5.3) * .17, y), k=130, rivets=.10)
    c.line((24.5, 4.3), (26.55, 10.6), k=110, rivets=.10); c.line((26.2, 4.3), (27.0, 10.6), k=110, rivets=.10); c.line((23.3, 5.3), (25.9, 10.6), k=110, rivets=.10)
    for x in (19.0, 20.4, 21.8):
        c.line((x, 4.2), (x, 5.0), k=130, rivets=.10)
    c.finish(5, .08)

    c = P.Canvas(a, "nac", Flat(9.15, 14.45, 0, 1.76))
    base(c, c.X + 5, c.Y * 1.2 + 4)
    for x in (9.42, 10.4, 11.0, 12.1, 13.2):
        c.line((x, .02), (x, 1.74), k=140, rivets=.07)
    for y in (.45, .88, 1.31):
        c.line((9.3, y), (12.2, y), k=120, rivets=.07)
    m = np.clip((c.X - 12.9) / 1.3, 0, 1)[..., None] * .75
    c.rgb = c.rgb * (1 - m) + np.array([30, 27, 24], np.float32) * m
    c.finish(6, .09)
    markings(a)


# name: atlas canvas, x span, y span
MARKS = {"star": ("hull", (18.55, 20.55), (2.28, 3.30)), "usaf": ("hull", (6.35, 9.55), (2.83, 3.28)), "ser": ("fin", (25.75, 27.35), (6.72, 7.28)), "resc": ("hull", (3.55, 4.15), (1.95, 2.38))}


def star(im, k=1.0):
    """The low-visibility star and bar: outline and star in black."""
    w, h = im.size
    q = Image.new("L", (w * 4, h * 4), 0)
    d = ImageDraw.Draw(q)
    r = min(h * 4 * .46, w * 4 * .24)
    cx, cy = w * 2, h * 2
    d.rectangle((cx - r * 2.0, cy - r * .30, cx + r * 2.0, cy + r * .22), outline=255, width=int(r * .09))
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    pts = []
    for i in range(10):
        a, rr = -math.pi / 2 + math.pi * i / 5, r * (.95 if i % 2 == 0 else .363)
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    d.polygon(pts, fill=0)
    q = q.resize((w, h), Image.LANCZOS).point(lambda v: int(v * .86 * k))
    im.paste(BLK, (0, 0), q)
    return im


def markings(a):
    src = a.img.copy()
    skins = {"hull": H.POD, "fin": Flat(17.5, 29.45, 3.95, 11.24)}
    tabs = {k: K.girth_table(v) for k, v in skins.items()}
    TXT = {"star": "", "usaf": "U.S. AIR FORCE", "ser": "41667", "resc": ""}
    for nm, (rg, xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, rg=rg, xs=xs, ys=ys):
                x, y = xs[0] + (xs[1] - xs[0]) * t, ys[e]
                return a.px(rg, x, y if rg == "fin" else K.girth(tabs[rg], x, y, skins[rg].half(x, y)))
            O.lettering(a, nm + sd, TXT[nm], BLK, corner, src=src, side=sd, fit=(.97, .80))
            r = a.regions[nm + sd]
            bx = (r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])
            if nm == "star":
                a.img.paste(star(a.img.crop(bx)), bx[:2])
            if nm == "resc":          # RESCUE arrow
                im = a.img.crop(bx).resize((560, 400), Image.BICUBIC)
                d = ImageDraw.Draw(im)
                q = [(60, 230), (330, 230), (330, 160), (500, 260), (330, 360), (330, 290), (60, 290)]
                d.polygon([(560 - x, y) for x, y in q] if sd == "R" else q, fill=(190, 150, 40))
                d.text((280, 90), "RESCUE", fill=(190, 150, 40), font=font(96), anchor="mm")
                a.img.paste(im.resize((r["w"], r["h"]), Image.LANCZOS), bx[:2])
    # upper wing: star to port, letters to starboard, as laid on the camouflage
    for nm, s0, s1, x0, x1 in (("wstar", 13.2, 17.2, 11.75, 13.85), ("wusaf", 12.6, 17.6, 12.0, 13.4)):
        r = a.regions[nm]
        p0, p1 = a.px("wing", s0, x1), a.px("wing", s1, x0)
        im = src.crop((int(p0[0]), int(p0[1]), int(p1[0]), int(p1[1]))).resize((r["w"], r["h"]), Image.BICUBIC)
        if nm == "wstar":
            im = star(im)
        else:
            f = font(200)
            t = Image.new("L", (900, 260), 0)
            ImageDraw.Draw(t).text((450, 130), "USAF", fill=215, font=f, anchor="mm")
            t = t.crop(t.getbbox()).resize((int(r["w"] * .94), int(r["h"] * .80)), Image.LANCZOS)
            im.paste(BLK, (int(r["w"] * .03), int(r["h"] * .10)), t)
        a.img.paste(im, (r["x"], r["y"]))
    d = ImageDraw.Draw(a.img)
    r = a.regions["flag"]
    x, y, w, h = r["x"], r["y"], r["w"], r["h"]
    for i in range(13):
        d.rectangle((x, y + h * i / 13, x + w, y + h * (i + 1) / 13), fill=(150, 34, 36) if i % 2 == 0 else (206, 204, 196))
    d.rectangle((x, y, x + w * .4, y + h * 7 / 13), fill=(34, 42, 78))
    for i in range(5):
        for j in range(4):
            d.point((x + 3 + i * 6, y + 3 + j * 5), fill=(220, 220, 214))
    r = a.regions["mac"]
    im = Image.new("RGB", (r["w"] * 4, r["h"] * 4), GREY)
    ImageDraw.Draw(im).text((r["w"] * 2, r["h"] * 2), "MAC", fill=BLK, font=font(140), anchor="mm")
    a.img.paste(im.resize((r["w"], r["h"]), Image.LANCZOS), (r["x"], r["y"]))
    r = a.regions["nnum"]
    im = Image.new("RGB", (r["w"] * 4, r["h"] * 4), GREEN)
    ImageDraw.Draw(im).text((r["w"] * 2, r["h"] * 2), "1667", fill=BLK, font=font(130), anchor="mm")
    a.img.paste(im.resize((r["w"], r["h"]), Image.LANCZOS), (r["x"], r["y"]))


def unwrap_all(a, b):
    ht, st = K.girth_table(H.POD), K.girth_table(H.SponSkin())

    def hull(v):
        x, y, s = H.F.inv(v)
        return a.uv("hull", x, K.girth(ht, x, y, s))

    def spon(v):
        x, y, s = H.F.inv(v)
        return a.uv("pod", x, K.girth(st, x, y, abs(s)))

    def nac(v):
        x, y, s = H.F.inv(v)
        i = 0 if abs(s) < 7.6 else 1
        return a.uv("nac", x, .88 * (1 + math.atan2(y - H.ENG_Y[i] + .3, abs(s) - H.ENG_S[i]) / math.pi))

    def tank(v):
        x, y, s = H.F.inv(v)
        return a.uv("hull", x - 4, 4.4 + 1.2 * math.atan2(y - 2.42, abs(s) - 7.62) / math.pi)
    fns = (("C130_Wing", lambda v: a.uv("wing", abs(v.x), H.F.inv(v)[0])), ("C130_Stab", lambda v: a.uv("stab", abs(v.x), H.F.inv(v)[0])), ("C130_Fin", lambda v: a.uv("fin", *H.F.inv(v)[:2])),
           ("C130_Spon", spon), ("C130_Nac", nac), ("C130_Tank", tank), ("C130_TPy", tank), ("C130_", hull))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

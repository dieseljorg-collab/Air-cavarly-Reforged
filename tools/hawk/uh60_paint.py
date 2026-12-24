"""The Black Hawk's paint: army olive drab with the sheet's panel lines and rivets, soot behind the
exhausts, markings, and the UH-60L's instrument panels measured off the Paris 2015 photo."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import mil_lib as K
import uh60_hull as H
import paint as P

PPM = 145.0
FIN_Y0, STAB_X0 = .88, 13.47           # corners of the flat projections
OD = (74, 74, 60)


def layout(a):
    a.sw_box, a.sw_at = (1600, 2032), [1600, 2020]
    a.region("hull", 0, 0, 2030, 536, 0, 0)
    a.region("fair", 0, 538, 1560, 212, 1.87, 0)
    a.region("nac", 1562, 538, 300, 200, 4.26, 0)
    a.region("fin", 0, 755, 400, 352, 12.55, 0)
    a.region("stab", 405, 755, 325, 155, 0, 0)
    for i, sd in enumerate("LR"):
        a.region("army" + sd, 405, 912 + 42 * i, 325, 40, 0, 0)
        a.region("serial" + sd, 405 + 135 * i, 998, 130, 42, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []


class Pan(P.Panel):
    """Panel drawing with what the Black Hawk needs: tapes, key grids, square instruments. Knobs,
    guards and toggles are remembered, so the model can stand real ones on them."""

    def __init__(self, a, name, *r, **k):
        super().__init__(a, name, *r, **k)
        for t in (a.knobs, a.guards, a.toggles):
            t.setdefault(name, [])

    def kn(self, u, v, r=.009, h=.014):
        self.knob(u, v, r)
        self.a.knobs[self.name].append((u, v, r, h))

    def tog(self, u0, u1, v, n, lab=True):
        self.switches(u0, u1, v, n, lab)
        for i in range(n):
            self.a.toggles[self.name].append((u0 + (u1 - u0) * i / max(n - 1, 1), v))

    def guard(self, u, v):
        self.plate(u, v, .03, .05, (190, 150, 30), screws=False)
        for i in range(5):
            x, y = self.p(u - .015, v - .025 + i * .01)
            x2, y2 = self.p(u + .015, v - .018 + i * .01)
            self.d.line((x, y, x2, y2), fill=(20, 20, 20), width=max(1, int(.002 * self.k)))
        self.a.guards[self.name].append((u, v))

    def tape(self, u, v, w, h, n=2):
        """Vertical tape instrument: scales and lit columns."""
        self.plate(u, v, w, h, (16, 17, 18))
        for i in range(n):
            cu = u - w / 2 + (i + .5) * w / n
            for j in range(26):
                y = v - h * .38 + h * .76 * j / 25
                x0, y0 = self.p(cu - .010, y)
                x1, _ = self.p(cu - (.004 if j % 5 else -.001), y)
                self.d.line((x0, y0, x1, y0), fill=(200, 200, 194), width=max(1, int(.0009 * self.k)))
            b = self._box(cu + .005, v, .005, h * .78)
            self.d.rectangle(b, fill=(34, 38, 36))
            top = v - h * .39 + h * .78 * (.55 + .25 * ((i * 37 % 10) / 10))
            x0, y0 = self.p(cu + .0025, v - h * .39)
            x1, y1 = self.p(cu + .0075, top)
            self.d.rectangle((x0, y1, x1, y0), fill=(70, 150, 80))
        self.label(u, v + h * .455, w * .6)

    def keys(self, u, v, w, h, nx, ny, col=(48, 49, 50), lab=(150, 150, 145)):
        for i in range(nx):
            for j in range(ny):
                b = self._box(u - w / 2 + (i + .5) * w / nx, v - h / 2 + (j + .5) * h / ny, w / nx * .78, h / ny * .72)
                self.d.rounded_rectangle(b, .0012 * self.k, fill=col, outline=(14, 14, 14))
                c = ((b[0] + b[2]) / 2, (b[1] + b[3]) / 2)
                q = (b[2] - b[0]) * .22
                self.d.line((c[0] - q, c[1], c[0] + q, c[1]), fill=lab, width=max(1, int(.001 * self.k)))

    def text(self, u, v, s, size=.006, col=(205, 205, 198)):
        x, y = self.p(u, v)
        self.d.text((x, y), s, fill=col, font=font(size * self.k * 1.4), anchor="mm")

    def screen(self, u, v, w, h, col=(20, 46, 34), lines=3):
        self.d.rectangle(self._box(u, v, w, h), fill=col, outline=(8, 8, 8), width=max(1, int(.0015 * self.k)))
        for i in range(lines):
            x, y = self.p(u - w * .4, v + h * (.3 - .6 * i / max(lines - 1, 1)))
            self.d.line((x, y, x + w * self.k * (.45 + .3 * (i % 2)), y), fill=(90, 200, 130), width=max(1, int(.0018 * self.k)))

    def square(self, u, v, s):
        self.plate(u, v, 2 * s, 2 * s, (18, 19, 20))
        self.a.dials_sq.append((u, v, s))


def font(px):
    import bpy
    import os
    for p in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", os.path.join(os.path.dirname(bpy.__file__), "datafiles", "fonts", "DejaVuSans-Bold.woff2")):
        if os.path.exists(p):
            return ImageFont.truetype(p, max(6, int(px)))
    return ImageFont.load_default(max(6, int(px)))


def panels(a):
    # --- the main panel: photo pixels (1190 a metre), origin at the panel's lower left corner ---
    p = Pan(a, "pMain", 1.42, .37, 735, 755, 880, (38, 39, 41))
    q = 1 / 1190.0
    X, Y = (lambda px: (px - 98) * q), (lambda py: (606 - py) * q)      # noqa: E731
    d = lambda px, py, r, **k: p.dial(X(px), Y(py), r * q, **k)           # noqa: E731
    # pilots' sides: airspeed, attitude, altimeter, radar altitude, heading card, vertical speed
    d(180, 272, 46, needle=210, big=10)
    p.square(X(318), Y(297), 82 * q)
    d(318, 297, 70, kind="att")
    d(456, 275, 42, needle=30, big=10)
    p.plate(X(158), Y(362), .066, .042, (22, 23, 24)); p.screen(X(152), Y(362), .032, .022, (12, 12, 13), 2)
    p.keys(X(165), Y(450), .080, .070, 3, 3)
    p.square(X(303), Y(452), 78 * q)
    d(303, 450, 64, needle=20, big=12)
    d(446, 362, 48, needle=150, big=10, needles=2)
    d(441, 463, 46, needle=270, big=12)
    p.tape(X(556), Y(312), .086, .138, 3)
    d(562, 438, 26, needle=0, big=6)
    # caution / advisory panel and its test row
    p.plate(X(720), Y(330), .122, .205, (24, 25, 26))
    p.lamps(X(720), Y(330), .108, .19, 6, 17, ((120, 96, 30), (120, 96, 30), (36, 90, 44)))
    p.plate(X(715), Y(480), .134, .034); p.keys(X(700), Y(480), .085, .022, 5, 1); p.kn(X(780), Y(480), .008, .012)
    # centre: fuel, transmission and engine tapes, radar warning scope, flare counter
    p.tape(X(955), Y(265), .212, .122, 9)
    p.plate(X(880), Y(390), .090, .085, (22, 23, 24)); d(880, 392, 40, needle=0, big=4)
    p.plate(X(880), Y(498), .090, .085, (22, 23, 24)); d(880, 498, 41, needle=45, big=8, face=(14, 60, 26))
    p.plate(X(1010), Y(402), .110, .080); p.keys(X(1010), Y(382), .09, .018, 4, 1); p.kn(X(965), Y(428)); p.kn(X(1000), Y(428)); p.kn(X(1035), Y(428)); p.kn(X(1068), Y(428))
    p.kn(X(1018), Y(505), .015, .018); p.dial(X(1072), Y(505), .013, big=4)
    # blade de-ice, anti-ice, ground speed, radio select
    p.plate(X(1190), Y(224), .124, .046); p.tog(X(1140), X(1160), Y(224), 2); p.kn(X(1200), Y(218)); p.kn(X(1235), Y(218))
    p.plate(X(1190), Y(288), .124, .052); p.tog(X(1150), X(1150), Y(292), 1); p.kn(X(1185), Y(292), .010); p.kn(X(1222), Y(292), .013, .018)
    p.plate(X(1190), Y(362), .124, .056); d(1190, 362, 27, needle=300, big=6, arc=(-120, 120), face=(20, 30, 70))
    p.plate(X(1190), Y(412), .124, .028); p.tog(X(1150), X(1230), Y(412), 3)
    p.plate(X(1190), Y(448), .124, .030); p.keys(X(1190), Y(448), .10, .018, 4, 1)
    p.plate(X(1197), Y(518), .138, .070, (196, 188, 158), screws=False)
    for i in range(6):
        p.label(X(1197), Y(492) - i * .0095, .12 - .012 * (i % 3))
    # starboard side
    p.tape(X(1348), Y(312), .086, .138, 3)
    d(1346, 436, 26, needle=0, big=6)
    d(1450, 252, 42, needle=205, big=10)
    p.plate(X(1440), Y(330), .066, .044); p.screen(X(1436), Y(330), .036, .024, (24, 30, 66), 2)
    p.plate(X(1460), Y(390), .086, .032); p.keys(X(1460), Y(390), .07, .018, 4, 1)
    p.keys(X(1462), Y(462), .080, .066, 4, 2)
    p.square(X(1590), Y(290), 82 * q)
    d(1590, 290, 70, kind="att")
    p.square(X(1606), Y(440), 78 * q)
    d(1606, 440, 64, needle=350, big=12)
    d(1718, 274, 40, needle=40, big=10)
    d(1735, 356, 46, needle=160, big=10, needles=2)
    d(1735, 446, 36, needle=270, big=12)
    p.text(X(556), Y(228), "%RPM  %TRQ", .0055); p.text(X(1348), Y(228), "%RPM  %TRQ", .0055)
    p.text(X(740), Y(533), "NON-SECURE RADIOS WILL NOT BE KEYED", .0032, (205, 120, 90))
    p.rim(); p.finish()
    # --- lower console: sloping head (last .30 m) and the flat run ---
    p = Pan(a, "pCon", .47, .96, 0, 1112, 700, (34, 35, 37))
    c = (.080, .235, .390)
    # head: map display, flight computer, radio
    p.plate(c[0], .885, .150, .125); p.screen(c[0], .895, .10, .062, (26, 30, 32), 0); p.keys(c[0], .838, .11, .014, 6, 1); p.kn(.018, .895, .006)
    p.plate(c[1], .885, .150, .135); p.screen(c[1], .920, .105, .040, (22, 60, 62), 4); p.keys(c[1], .860, .125, .060, 8, 5)
    p.plate(c[2], .890, .150, .120); p.screen(c[2], .932, .07, .018, (190, 194, 190), 0)
    for i in range(3):
        for j in range(2):
            p.kn(.345 + i * .045, .870 + j * .035, .010, .018)
    # stabilator / flight control panel, brakes, map control
    p.plate(c[0], .755, .150, .115); p.guard(.035, .765); p.guard(.125, .765); p.kn(c[0], .775, .012, .02); p.guard(c[0], .728)
    p.plate(c[1], .745, .150, .125); p.keys(c[1], .715, .12, .045, 3, 2, (58, 59, 60)); p.tog(.19, .28, .785, 3)
    p.plate(c[2], .760, .150, .100, (44, 45, 46)); p.screen(c[2], .790, .11, .025, (24, 34, 28), 1); p.keys(.41, .745, .085, .05, 6, 4, (92, 93, 90)); p.kn(.337, .762, .011, .018); p.kn(.337, .735, .011, .018)
    # flat run
    p.plate(c[0], .625, .150, .115); p.lamps(c[0], .650, .12, .03, 4, 2); p.tog(.03, .13, .60, 5)
    p.plate(c[1], .640, .150, .075); p.dial(.195, .64, .022); p.keys(.265, .64, .06, .045, 2, 3)
    p.plate(c[2], .635, .150, .120); p.tog(.335, .445, .675, 7, False)
    for i in range(4):
        p.kn(.340 + i * .034, .635, .009, .020)
        p.kn(.340 + i * .034, .600, .007, .016)
    p.plate(c[0], .50, .150, .115); p.screen(c[0], .530, .11, .025, (30, 20, 12), 1); p.keys(c[0], .485, .12, .055, 6, 3, (80, 81, 78))
    p.plate(c[1], .51, .150, .165); p.keys(c[1], .54, .12, .08, 5, 5); p.kn(.19, .465, .010, .016); p.kn(.28, .465, .010, .016)
    p.plate(c[2], .50, .150, .13); p.kn(.345, .525, .012, .02); p.kn(.435, .525, .012, .02); p.tog(.34, .44, .475, 5); p.lamps(c[2], .525, .04, .04, 2, 3)
    p.plate(c[0], .37, .150, .12); p.tog(.03, .13, .40, 4); p.kn(.05, .35, .011, .018); p.kn(.11, .35, .011, .018)
    p.plate(c[2], .37, .150, .10); p.screen(c[2], .39, .10, .022, (30, 20, 12), 1); p.keys(c[2], .352, .11, .035, 6, 2)
    p.plate(c[0], .225, .150, .14, (28, 29, 31)); p.keys(c[0], .235, .11, .07, 4, 4, (86, 87, 84)); p.tog(.03, .13, .175, 4)
    p.plate(c[1], .235, .150, .16, (60, 61, 56)); p.label(c[1], .28, .10); p.label(c[1], .265, .08); p.label(c[1], .25, .10); p.label(c[1], .20, .09)
    p.plate(c[2], .225, .150, .14); p.lamps(c[2], .25, .12, .04, 5, 2); p.tog(.335, .445, .19, 6)
    p.plate(.235, .08, .44, .12, (22, 23, 24)); p.keys(.12, .08, .16, .08, 5, 3, (52, 53, 54)); p.keys(.35, .08, .16, .08, 5, 3, (52, 53, 54))
    p.rim(); p.finish()
    # --- overhead: top of the picture is the front edge ---
    p = Pan(a, "pOver", .56, .56, 355, 1112, 640, (34, 35, 37))
    for i, cu in enumerate((.095, .28, .465)):
        for j, cv in enumerate((.455, .335, .215)):
            p.plate(cu, cv, .172, .108)
            if (i + j) % 3 == 0:
                p.tog(cu - .06, cu + .06, cv + .02, 5); p.kn(cu - .045, cv - .028, .011, .016); p.kn(cu + .045, cv - .028, .011, .016)
            elif (i + j) % 3 == 1:
                p.tog(cu - .06, cu + .06, cv + .028, 4); p.tog(cu - .06, cu + .06, cv - .025, 5)
            else:
                p.kn(cu - .05, cv + .02, .012, .018); p.kn(cu, cv + .02, .012, .018); p.kn(cu + .05, cv + .02, .012, .018); p.tog(cu - .05, cu + .05, cv - .03, 4)
            p.label(cu, cv + .047, .10)
    p.plate(.28, .53, .53, .035); p.lamps(.28, .53, .20, .018, 8, 1)
    for r in range(3):                                     # breakers along the back
        p.switches(.03, .53, .135 - r * .045, 22, False)
        p.label(.28, .115 - r * .045, .48)
    p.rim(); p.finish()
    # --- quilt and floor tiles ---
    p = P.Panel(a, "quilt", .6, .6, 740, 1112, 230, (82, 85, 84))
    k = p.k
    for i in range(5):
        for j in range(5):
            b = p._box(.06 + i * .12, .06 + j * .12, .117, .117)
            p.d.rounded_rectangle(b, .02 * k, fill=(88, 92, 91), outline=(66, 69, 68), width=3)
            p.d.ellipse((b[0] - 4, b[1] - 4, b[0] + 4, b[1] + 4), fill=(52, 54, 54))
    p.finish()
    p = P.Panel(a, "floor", .6, .6, 882, 1112, 230, (70, 74, 72))
    k = p.k
    rng = np.random.default_rng(4)
    for _ in range(140):                                   # scuffs on the non-slip
        x, y = rng.random(2) * .6 * k
        t = rng.random() * 6.3
        ln = (.01 + .05 * rng.random()) * k
        g = int(78 + 30 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(g, g + 3, g), width=2)
    p.d.line((0, 0, .6 * k, 0), fill=(44, 46, 45), width=4)
    p.d.line((0, 0, 0, .6 * k), fill=(44, 46, 45), width=4)
    for i in range(6):
        for u, v in ((.05 + .1 * i, .012), (.012, .05 + .1 * i)):
            x, y = p.p(u, v)
            p.d.ellipse((x - 3, y - 3, x + 3, y + 3), fill=(120, 122, 118))
    p.finish()


class Flat:
    """A 'loft' whose girth is a straight run of v, for surfaces painted as flat projections."""

    def __init__(self, x0, x1, y0, y1):
        self.x0, self.x1, self.y0, self.y1 = x0, x1, y0, y1

    def side(self, x, n):
        return [(self.y0 + (self.y1 - self.y0) * i / n, .5) for i in range(n + 1)]

    def half(self, x, y):
        return .5


def base(c, seed, k=1.0):
    n = P.field(c.w, c.h, 160, seed, 3)[..., None] - .5
    c.rgb = np.array(OD, np.float32) * k * (1 + n * .16)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .025), **k)


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c, 3)
    for x in (1.13, 2.17, 3.70, 5.50, 6.0, 8.23, 9.25, 10.81, 12.40):
        c.ring(x)
    for x in (2.44, 2.68, 3.42, 6.5, 7.0, 7.6, 8.7, 9.8, 10.3, 11.35, 11.9):
        c.ring(x, 50, .06)
    c.line((2.17, 1.69), (6.0, 1.63), k=150, rivets=.05)
    c.line((1.13, .43), (3.70, .43), k=110, rivets=.05)
    c.line((6.0, .28), (8.23, .30), (11.2, .36), k=130, rivets=.05)
    c.line((8.23, 1.38), (12.4, .98), k=150, rivets=.05)
    c.line((8.23, 1.20), (12.4, .88), k=70, rivets=.06)
    # nose: avionics door round the front, its latches, the vent grille on top
    c.line((.30, .47), (1.13, .43), k=150, rivets=.04)
    c.line((.12, .53), (.60, .53), k=90)
    c.ring(.36, 60, .05)
    vent = (np.abs(c.X - .67) < .05) & (c.S < .17) & (c.Y > .8)
    c.rgb[vent] = (30, 31, 28)
    c.rgb[vent & (np.abs((c.X - .67) % .02 - .01) < .004)] = (62, 62, 52)
    # hatches off the port view
    for x0, x1, y0, y1 in ((3.44, 3.64, 1.20, 1.48), (6.05, 6.42, 1.18, 1.32), (6.49, 6.67, .90, 1.06), (6.68, 7.07, .53, .86), (7.16, 7.30, .60, .84), (6.01, 6.22, .65, .77), (7.69, 7.89, .71, .86), (6.27, 6.47, .21, .305), (3.09, 3.24, .31, .39), (12.10, 12.30, .59, .79), (2.42, 2.62, .28, .40)):
        rect(c, x0, x1, y0, y1, rivets=.045)
    for x, y in ((6.78, .80), (6.97, .80), (6.70, .56), (7.05, .56)):
        c.disc(x, y, .012, k=220)
    c.disc(7.99, 1.61, .10, k=170, fill=(26, 27, 25))
    c.disc(1.30, .30, .045); c.disc(2.30, .56, .03, k=190, fill=(120, 116, 90))
    c.disc(8.235, .52, .06)
    # belly seams, hook well, aerials' plates
    c.seam_v(.26, 1.2, 8.2); c.seam_v(.80, 1.2, 6.4); c.seam_v(.02, .5, 13.6, k=150)
    # grime: exhaust soot along the tail, scuffed door sill, hydraulic weeps, dust below
    c.smoke(7.0, 1.72, 5.6, .42, .55)
    c.smoke(4.0, 1.70, 2.2, .10, .35)
    dust = np.clip((.36 - c.Y) / .36, 0, 1)[..., None] * .24
    c.rgb = c.rgb * (1 - dust) + np.array([112, 100, 78], np.float32) * dust
    worn = np.exp(-((c.Y - .20) / .06) ** 2)[..., None] * np.clip((c.X - 3.6) * 8, 0, 1)[..., None] * np.clip((5.6 - c.X) * 8, 0, 1)[..., None] * .35
    c.rgb = c.rgb * (1 - worn) + np.array([104, 100, 86], np.float32) * worn
    c.finish(1, .09)
    # gearbox fairing and drive shaft cover
    c = P.Canvas(a, "fair", H.FAIR)
    base(c, 5)
    for x in (3.87, 5.30, 6.02, 6.50, 7.55, 8.23, 9.25, 10.81):
        c.ring(x)
    c.line((3.0, 2.02), (7.4, 2.02), k=120, rivets=.05)
    rect(c, 4.0, 4.38, 1.86, 2.16, rivets=.05); rect(c, 5.40, 5.92, 1.86, 2.16, rivets=.05); rect(c, 6.60, 7.2, 1.80, 2.08, rivets=.05)
    c.smoke(6.9, 2.05, 4.5, .40, .75, power=.8)
    c.finish(2, .09)
    # nacelles: girth is the way round from the inboard side
    c = P.Canvas(a, "nac", Flat(4.26, 6.33, 0, 1.36))
    base(c, 7)
    for x in (4.44, 4.88, 6.0):
        c.ring(x)
    for y in (.30, .68, 1.05):
        c.line((4.9, y), (6.0, y), k=130, rivets=.045)
    rect(c, 5.0, 5.35, .38, .60, rivets=.04); rect(c, 5.5, 5.9, .40, .62, rivets=.04); rect(c, 5.1, 5.7, .76, .98, rivets=.05)
    c.smoke(5.6, .7, .7, .8, .35)
    c.finish(3, .09)
    c = P.Canvas(a, "fin", Flat(12.55, 15.31, FIN_Y0, 3.30))
    base(c, 9)
    # spars, the drive shaft cover's hinge line, hand holds, formation lamps
    c.line((13.17, 1.16), (14.55, 2.93), k=150, rivets=.05)
    c.line((13.60, 1.10), (15.02, 2.95), k=90, rivets=.05)
    c.line((12.80, 1.30), (13.20, 1.02), k=150, rivets=.05)
    for t in np.arange(.12, .95, .12):
        x, y = 13.17 + 1.38 * t, 1.16 + 1.77 * t
        c.line((x - .30, y + .22), (x + .38, y - .28), k=70, rivets=.07)
    c.disc(14.35, 2.42, .045); c.disc(13.95, 1.85, .045)
    rect(c, 13.42, 13.56, 1.46, 1.60, rivets=.03)
    c.smoke(12.6, 1.5, 3.0, .5, .25)
    c.finish(4, .09)
    c = P.Canvas(a, "stab", Flat(0, 2.23, 13.47, 14.54))
    base(c, 11)
    c.line((0, 13.72), (2.2, 13.72), k=130, rivets=.05); c.line((0, 14.12), (2.2, 14.10), k=120, rivets=.05)
    for x in np.arange(.15, 2.15, .19):
        c.line((x, 13.72), (x, 14.12), k=70, rivets=.06)
        c.line((x, 14.16), (x, 14.42), k=60)
    c.finish(5, .09)
    markings(a)


MARKS = {"army": ("UNITED STATES ARMY", (9.75, 11.75), (.60, .84)), "serial": ("26604", (13.72, 14.26), (2.02, 2.19))}


def markings(a):
    """Black lettering, one picture a side, over a copy of the paint that lies under the decal."""
    tab = K.girth_table(H.POD)
    src = a.img.copy()
    for nm, (txt, xs, ys) in MARKS.items():
        for sd in "LR":
            r = a.regions[nm + sd]
            w, h = r["w"], r["h"]
            im = Image.new("RGB", (w, h))
            col = []
            for i in range(9):                                 # corners of the strip in the skin's picture
                x = xs[0] + (xs[1] - xs[0]) * (i / 8 if sd == "L" else 1 - i / 8)
                if nm == "army":
                    col.append([a.px("hull", x, K.girth(tab, x, y, H.POD.half(x, y))) for y in ys])
                else:
                    col.append([a.px("fin", x, y - FIN_Y0) for y in ys])
            for i in range(w):
                f = (i + .5) / w * 8
                k = min(int(f), 7)
                f -= k
                lo, hi = ([col[k][e][c] * (1 - f) + col[k + 1][e][c] * f for c in (0, 1)] for e in (0, 1))
                for j in range(h):
                    t = 1 - (j + .5) / h
                    im.putpixel((i, j), src.getpixel((int(lo[0] + (hi[0] - lo[0]) * t), int(lo[1] + (hi[1] - lo[1]) * t))))
            f = font(200)
            bb = f.getbbox(txt)
            t = Image.new("L", (bb[2] - bb[0], bb[3] - bb[1]), 0)
            ImageDraw.Draw(t).text((-bb[0], -bb[1]), txt, fill=225, font=f)
            t = t.resize((int(w * .96), int(h * .74)), Image.LANCZOS)
            im.paste((22, 22, 20), (int(w * .02), int(h * .13)), t)
            a.img.paste(im, (r["x"], r["y"]))


def unwrap_all(a, b):
    tabs = {"hull": K.girth_table(H.POD), "fair": K.girth_table(H.FAIR)}

    def on(region):
        def fn(v):
            x, y, s = H.F.inv(v)
            return a.uv(region, x, K.girth(tabs[region], x, y, s))
        return fn

    def nac(v):
        x, y, s = H.F.inv(v)
        g = math.atan2(y - 2.10, abs(s) - .85) / math.pi              # -1 (inboard, below) .. 0 outboard .. 1
        return a.uv("nac", x, .68 + g * .66)
    side = lambda v: a.uv("fin", H.F.inv(v)[0], H.F.inv(v)[1] - FIN_Y0)                        # noqa: E731
    fns = {"UH60_Hull": on("hull"), "UH60_Door_": on("hull"), "UH60_Fair": on("fair"), "UH60_Nac": nac, "UH60_FinTab": side, "UH60_Fin": side,
           "UH60_Stab": lambda v: a.uv("stab", abs(v[0]), H.F.inv(v)[0] - STAB_X0)}
    for obs in b.nodes.values():
        for o in obs:
            for k, f in fns.items():
                if o.name.startswith(k):
                    K.unwrap(o, f)
                    break

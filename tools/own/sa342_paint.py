"""The SA 342M's paint: the French army's brown, green and black with panel lines off the drawing, markings, and
the instrument panel measured off a straight-on photo of the real one (1 px = 0.57 mm)."""
import math

import numpy as np

import mil_lib as K
import own_lib as O
import paint as P
import sa342_hull as H
import uh60_paint as UP
from uh1h_paint import gauge, horizon
from uh60_paint import Flat, Pan

PPM = 232.0
Q = .00057                                     # metres a photo pixel
PANEL, SUB, SIDE, CON = (.553, .433), (.265, .234), (.152, .260), (.222, .470)
BROWN, GREEN, BLACK = (92, 74, 54), (62, 73, 46), (38, 38, 35)
CAMO = P.Camo(BROWN, GREEN, GREEN, 23, 1.15, .52)
DARK = P.Camo(BLACK, BLACK, BLACK, 41, .95, .5)


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 1912, 600, -.02, 0)
    a.region("fair", 0, 604, 270, 272, 2.31, 0)
    a.region("eng", 274, 604, 164, 272, 3.862, 0)
    a.region("fin", 442, 604, 384, 508, 7.868, .945)
    a.region("elev", 830, 604, 122, 222, 7.38, 0)
    a.region("plate", 956, 604, 124, 170, 7.345, 1.045)
    a.region("keel", 1084, 604, 96, 124, 6.21, .620)
    a.region("spine", 1184, 604, 282, 64, 6.965, 1.555)
    a.region("lid", 1184, 672, 200, 102, 1.20, 0)
    for i, sd in enumerate("LR"):
        a.region("army" + sd, 1470, 604 + 44 * i, 400, 42, 0, 0)
        a.region("code" + sd, 1470 + 140 * i, 694, 136, 60, 0, 0)
        a.region("serial" + sd, 1470 + 140 * i, 758, 136, 36, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live, a.live_sub = {}, {}


LG = (196, 214, 84)                            # the yellow-green night-vision markings


def ring(p, u, v, r, t="", low=""):
    """A toggle in its yellow-green ring, name above."""
    x, y = p.p(u, v)
    R = r * p.k
    p.d.ellipse((x - R, y - R, x + R, y + R), fill=(18, 18, 19), outline=LG, width=max(1, int(R * .13)))
    p.tog(u, u, v, 1, False)
    if t:
        p.text(u, v + r * 1.5, t, .0040, LG)
    if low:
        p.text(u + r * 1.35, v - r * .5, low, .0032, LG)


def dimmer(p, u, v, r, t=""):
    x, y = p.p(u, v)
    R = r * 1.55 * p.k
    p.d.arc((x - R, y - R, x + R, y + R), 150, 340, fill=LG, width=max(2, int(R * .16)))
    p.kn(u, v, r, .016)
    if t:
        p.text(u, v + r * 2.0, t, .0040, LG)


def panels(a):
    X, Y = (lambda px: (px - 290) * Q), (lambda py: (870 - py) * Q)          # noqa: E731
    face = (38, 39, 42)
    p = Pan(a, "pMain", *PANEL, 0, 1116, 1200, face)
    g = lambda px, py, r, labels, **k: gauge(p, X(px), Y(py), r * Q, labels, **{"col": LG, **k})          # noqa: E731
    scr = lambda *pts: [p.d.ellipse((p.p(X(x), Y(y))[0] - 7, p.p(X(x), Y(y))[1] - 7, p.p(X(x), Y(y))[0] + 7, p.p(X(x), Y(y))[1] + 7), fill=(74, 74, 72), outline=(12, 12, 12), width=2) for x, y in pts]          # noqa: E731
    # warning panel
    p.plate(X(440), Y(262), 222 * Q, 232 * Q, (30, 31, 33))
    LAMP = [["", "PITOT", ""], ["H.MOT", "H.BTP", "H.RAL"], ["GENE", "ALTER", "BAT"], ["P.A", "NAV", "COMB"], ["BPHY", "LIM", "FILT"]]
    for j, row in enumerate(LAMP):
        for i, t in enumerate(row):
            if t:
                b = p._box(X(378 + 62 * i), Y(178 + 34 * j), 52 * Q, 29 * Q)
                p.d.rectangle(b, fill=(22, 23, 24), outline=(66, 68, 70), width=2)
                p.text(X(378 + 62 * i), Y(178 + 34 * j), t, .0050, (120, 122, 118))
    p.kn(X(414), Y(352), .007, .008); p.tog(X(464), X(464), Y(352), 1, False); p.text(X(388), Y(368), "TEST", .0036)
    # two press-to-test lamps with the frequency card, main warning lamp
    p.kn(X(609), Y(161), .008, .006); p.plate(X(655), Y(160), 50 * Q, 48 * Q, (206, 206, 200), screws=False); p.kn(X(696), Y(163), .007, .006)
    p.kn(X(1106), Y(166), .010, .010); p.text(X(1150), Y(170), "ALARME", .0050, (214, 214, 206))
    # vertical speed, artificial horizon, airspeed (km/h)
    g(649, 288, 68, ["15", "10", "5", "0", "5", "10", "15"], zero=100, span=340, minor=5, unit="m/s", title="VARIO", kind="vsi", full=2953)
    p.plate(X(890), Y(296), 262 * Q, 262 * Q, (26, 27, 29), screws=False)
    horizon(p, X(888), Y(288), 92 * Q)
    x, y = p.p(X(886), Y(414)); R = 60 * Q * p.k
    p.d.rounded_rectangle((x - R, y - R * .26, x + R, y + R * .26), R * .2, fill=(206, 208, 190), outline=(14, 14, 14), width=5); p.d.ellipse((x - R * .20, y - R * .2, x + R * .20, y + R * .2), fill=(16, 16, 16))
    p.kn(X(999), Y(402), .014, .018)
    g(1127, 278, 66, ["0", "50", "100", "150", "200", "250", "300", "350"], zero=180, span=315, minor=5, size=.18, unit="km/h", kind="airspeed", full=189, arcs=((.85, .92, UP_RED),))
    # standby horizon, altimeter (metres), torque
    horizon(p, X(415), Y(478), 58 * Q); p.kn(X(468), Y(548), .009, .016)
    g(648, 472, 68, [str(i) for i in range(10)], zero=180, span=360, minor=5, title="ALT", unit="x100 m", kind="altitude", full=3281, col=INKW)
    p.kn(X(582), Y(545), .010, .012)
    g(1112, 455, 66, ["0", "", "20", "", "40", "", "60", "", "80", "", "100", "", "120"], zero=215, span=290, minor=2, title="COUPLE", unit="%", kind="torque", full=1.2, size=.20, arcs=((.83, .92, UP_RED),))
    p.kn(X(1050), Y(526), .008, .010)
    p.plate(X(660), Y(386), 226 * Q, 26 * Q, (206, 208, 204), (120, 120, 116), screws=False); p.text(X(660), Y(386), "ABW   3458", .0085, (70, 70, 74))
    # gyro compass and its corner-cut plate, radio altimeter
    p.plate(X(880), Y(562), 226 * Q, 216 * Q, (32, 33, 35))
    g(862, 575, 84, ["N", "3", "6", "9", "12", "15", "18", "21", "24", "27", "30", "33"], zero=0, span=360, minor=6, kind="heading", full=360, size=.20)
    p.plate(X(948), Y(490), 56 * Q, 30 * Q, (18, 18, 18), screws=False); p.text(X(948), Y(490), "045", .009, (206, 60, 44))
    p.plate(X(641), Y(684), 214 * Q, 212 * Q, (32, 33, 35), screws=False)
    g(641, 680, 90, ["0", "100", "200", "300", "400", "500"], zero=180, span=290, minor=5, title="m", unit="ALTITUDE RADIO", kind="radalt", full=1640.4, size=.17)
    p.kn(X(724), Y(614), .009, .012); p.kn(X(560), Y(756), .009, .012)
    # lighting and warning controls on the left, transponder box on the right
    p.plate(X(420), Y(700), 226 * Q, 268 * Q, (32, 33, 35), screws=False)
    p.tog(X(354), X(354), Y(600), 1, False); p.text(X(352), Y(574), "F.POS", .0042, LG); p.text(X(384), Y(600), "FIXE", .0034, LG)
    dimmer(p, X(420), Y(606), .010, "A.COLL"); p.tog(X(488), X(488), Y(602), 1, False); p.text(X(518), Y(604), "NOR", .0036, LG)
    dimmer(p, X(356), Y(720), .013, "PUP"); dimmer(p, X(488), Y(720), .013, "P.BO"); ring(p, X(424), Y(706), .012, "ECL"); p.text(X(424), Y(756), "S.G.A", .0040, LG)
    p.kn(X(424), Y(804), .012, .006)
    p.plate(X(1098), Y(622), 216 * Q, 96 * Q, (32, 33, 35)); ring(p, X(1028), Y(616), .010, "E.G"); dimmer(p, X(1132), Y(624), .010, "ART")
    # oil temperature, fuel, volts
    p.plate(X(962), Y(740), 412 * Q, 128 * Q, (32, 33, 35), screws=False)
    sm = dict(minor=5, size=.25, col=INKW)
    g(853, 740, 43, ["-30", "0", "30", "60", "90", "120"], needle=.62, unit="C", title="T.H.M", arcs=((.2, .8, GRN),), **sm)
    g(973, 740, 43, ["0", "10", "20", "30", "40", "50"], kind="fuel", full=1.1, title="Q.COMB", arcs=((0, .10, UP_RED),), **sm)
    g(1092, 740, 43, ["15", "20", "25", "30", "35"], needle=.64, unit="V", title="VOLT", **sm)
    # the switch row along the foot
    for px, t, lo in ((517, "E.G", "AR"), (569, "PITOT", "A"), (620, "HYD", "A"), (671, "ARMT", "A"), (1038, "BATT", "A"), (1087, "ALT", "A"), (1139, "GENE", "A")):
        ring(p, X(px), Y(828), .0115, t, lo)
    p.guard(X(714), Y(828)); p.text(X(716), Y(798), "R.S", .0040, LG); p.kn(X(751), Y(826), .007, .010); dimmer(p, X(792), Y(828), .008, "TRIM"); p.kn(X(838), Y(828), .009, .008); p.text(X(838), Y(802), "TEST", .0040, LG)
    for px, t in ((880, "IFF"), (918, "DEM"), (957, "RLT"), (995, "BLOC")):
        p.kn(X(px), Y(832), .0065, .010); p.text(X(px), Y(806), t, .0036, LG)
    scr((344, 162), (536, 162), (584, 228), (711, 228), (584, 356), (711, 356), (790, 186), (1008, 188), (780, 406), (1062, 210), (1200, 214), (1066, 344), (1186, 346), (336, 400), (486, 398), (344, 542), (708, 540), (1048, 398), (1186, 398), (774, 656), (968, 658), (348, 830), (774, 776), (1186, 784), (584, 416), (712, 416))
    p.finish()

    # the box hung under the panel's right half: gas temperature, clock, turbine and rotor speed, autopilot
    X2, Y2 = (lambda px: (px - 725) * Q), (lambda py: (1280 - py) * Q)          # noqa: E731
    p = Pan(a, "pSub", *SUB, 915, 1116, 1100, face)
    keep, a.live = a.live, a.live_sub
    g = lambda px, py, r, labels, **k: gauge(p, X2(px), Y2(py), r * Q, labels, **{"col": INKW, **k})          # noqa: E731
    p.plate(X2(948), Y2(924), 446 * Q, 104 * Q, (32, 33, 35), screws=False)
    g(786, 925, 43, ["0", "2", "4", "6", "8", "10"], needle=.58, unit="C x100", title="T4", minor=5, size=.25, arcs=((.3, .8, GRN), (.86, .90, UP_RED)))
    for i, t in enumerate(("R.SUPP", "R.CONV", "FILT.AS")):
        p.kn(X2(884 + 50 * i), Y2(898), .007, .008); p.text(X2(884 + 50 * i), Y2(876), t, .0034, LG)
    for i, t in enumerate(("", "", "", "P.MAG", "ALTER", "GENE")):
        ring(p, X2(886 + 50.5 * i), Y2(942), .0110, t)
    p.plate(X2(790), Y2(1062), 124 * Q, 164 * Q, (32, 33, 35), screws=False); p.plate(X2(752), Y2(1058), 34 * Q, 64 * Q, (14, 14, 15)); p.tog(X2(752), X2(752), Y2(1056), 1, False); p.kn(X2(784), Y2(1008), .006, .008); ring(p, X2(822), Y2(1058), .012, "POMPE"); p.kn(X2(822), Y2(1116), .014, .004); p.text(X2(752), Y2(992), "DEM", .0040, LG)
    p.plate(X2(1016), Y2(1056), 316 * Q, 160 * Q, (32, 33, 35))
    g(937, 1055, 68, ["12", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11"], zero=0, span=360, minor=5, needle=.82, needles=2, kind="clock", full=60, size=.20)
    g(1095, 1062, 68, ["0", "10", "20", "30", "40", "50"], zero=215, span=290, minor=10, kind="rpm", full=50 / 43.5, title="ROTOR", unit="TURB.   RPM", col=LG, arcs=((.78, .90, INKW), (.92, .94, UP_RED)))
    p.plate(X2(932), Y2(1220), 306 * Q, 108 * Q, (76, 77, 78)); p.plate(X2(1138), Y2(1218), 96 * Q, 112 * Q, (32, 33, 35)); dimmer(p, X2(1136), Y2(1222), .014)
    p.guard(X2(826), Y2(1234)); p.tog(X2(894), X2(1064), Y2(1244), 4, False); p.text(X2(926), Y2(1230), "P.A.", .0045); p.text(X2(926), Y2(1268), "AMORT", .0042)
    for px, t in ((888, "T"), (958, "R"), (1026, "L")):
        b = p._box(X2(px), Y2(1194), 42 * Q, 26 * Q); p.d.rectangle(b, fill=(196, 198, 190), outline=(16, 16, 16), width=3); p.d.line(((b[0] + b[2]) / 2, b[1], (b[0] + b[2]) / 2, b[3]), fill=(24, 24, 24), width=3); p.text(X2(px), Y2(1172), t, .0045)
    p.finish()
    a.live = keep

    # port side: gyromagnetic compass box, the empty clip for the hand-held display
    X3, Y3 = (lambda px: (px - 35) * Q), (lambda py: (745 - py) * Q)          # noqa: E731
    p = Pan(a, "pSide", *SIDE, 1212, 1116, 1000, face)
    p.plate(X3(180), Y3(386), 226 * Q, 180 * Q, (30, 31, 33))
    for px, t in ((144, "GYRO"), (203, "AMPLI")):
        b = p._box(X3(px), Y3(350), 30 * Q, 18 * Q); p.d.rectangle(b, fill=(150, 48, 44), outline=(16, 16, 16), width=2); p.text(X3(px), Y3(326), t, .0052)
    p.kn(X3(134), Y3(392), .010, .005); p.kn(X3(232), Y3(394), .009, .014); p.kn(X3(180), Y3(434), .012, .018); p.text(X3(120), Y3(414), "SYNC", .0046); p.text(X3(215), Y3(430), "DG", .0046)
    p.plate(X3(168), Y3(612), 262 * Q, 262 * Q, (36, 37, 40)); x, y = p.p(X3(168), Y3(620)); R = 100 * Q * p.k
    p.d.ellipse((x - R, y - R, x + R, y + R), fill=(9, 9, 10), outline=(20, 20, 21), width=4)
    p.finish()

    # pedestal: two intercom boxes, the navigation computer with its keys
    X4, Y4 = (lambda px: (px - 310) * Q), (lambda py: (1706 - py) * Q)          # noqa: E731
    p = Pan(a, "pCon", *CON, 668, 1116, 1100, (30, 31, 33))
    for y0, c in ((982, (34, 35, 37)), (1128, (62, 63, 66))):
        p.plate(X4(502), Y4(y0), 374 * Q, 138 * Q, c)
        for i, t in enumerate(("VHF", "UHF", "FM1", "FM2", "")):
            p.kn(X4(374 + 64 * i), Y4(y0 - 26), .0105, .016); p.text(X4(374 + 64 * i), Y4(y0 - 56), t, .0048)
        p.kn(X4(374), Y4(y0 + 36), .010, .016); p.kn(X4(578), Y4(y0 + 36), .008, .010); p.kn(X4(638), Y4(y0 + 36), .008, .010); p.tog(X4(434), X4(538), Y4(y0 + 32), 3, False); p.text(X4(400), Y4(y0 + 62), "TB", .0044); p.text(X4(486), Y4(y0 + 62), "N S", .0044); p.text(X4(640), Y4(y0 + 62), "RC", .0044)
    p.plate(X4(502), Y4(1424), 374 * Q, 440 * Q, (36, 37, 39))
    p.screen(X4(500), Y4(1290), 300 * Q, 130 * Q, (22, 25, 30), 0)
    for i in range(4):
        x, y = p.p(X4(476 + 50 * i), Y4(1357)); p.d.ellipse((x - 9, y - 9, x + 9, y + 9), fill=(190, 40, 34), outline=(20, 20, 20), width=2)
    KEYS = [["ENT", "DES", "AUX", "IC"], ["I", "1", "2", "3"], ["POL", "4", "5", "6"], ["GEO", "7", "8", "9"], ["POS", "DEL", "0", "EFF"]]
    for j, row in enumerate(KEYS):
        for i, t in enumerate(row):
            b = p._box(X4(474 + 51 * i), Y4(1396 + 52 * j), 41 * Q, 41 * Q)
            (p.d.rounded_rectangle(b, 6, fill=(20, 21, 22), outline=(128, 130, 124), width=2) if j == 0 or i == 0 or j == 4 and i != 2 else p.d.ellipse(b, fill=(20, 21, 22), outline=(128, 130, 124), width=2))
            p.text(X4(474 + 51 * i), Y4(1396 + 52 * j), t, .0056 if len(t) > 1 else .0095, LG)
    for py, r in ((1450, .017), (1532, .016), (1604, .011)):
        dimmer(p, X4(376), Y4(py), r)
    p.plate(X4(502), Y4(1676), 374 * Q, 50 * Q, (34, 35, 37)); p.text(X4(404), Y4(1698), "VHF", .0044); p.text(X4(560), Y4(1698), "UHF/MA", .0044)
    p.finish()

    rng = np.random.default_rng(4)
    # cabin lining: grey padded cloth in broad panels
    p = P.Panel(a, "quilt", .6, .6, 1370, 1116, 350, (104, 106, 102))
    k = p.k
    for i in range(3):
        for j in range(3):
            x, y, s = i * .2 * k, j * .2 * k, .2 * k
            t = int(5 * rng.random())
            p.d.rectangle((x, y, x + s, y + s), fill=(98 + t, 100 + t, 96 + t))
            p.d.rounded_rectangle((x + s * .07, y + s * .07, x + s * .90, y + s * .88), s * .12, fill=(108 + t, 110 + t, 105 + t))
            p.d.line((x, y, x + s, y), fill=(64, 66, 62), width=4); p.d.line((x, y, x, y + s), fill=(64, 66, 62), width=4)
            p.d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(150, 150, 144), outline=(50, 50, 48))
    p.finish()
    # floor: ribbed rubber mat, rows of rivets
    p = P.Panel(a, "floor", .6, .6, 1586, 1116, 350, (52, 54, 54))
    k = p.k
    for i in range(40):
        y = (.0075 + .015 * i) * k
        p.d.line((0, y, .6 * k, y), fill=(66, 68, 68), width=4); p.d.line((0, y + 4, .6 * k, y + 4), fill=(38, 40, 40), width=3)
    for _ in range(90):
        x, y = rng.random() * .6 * k, rng.random() * .6 * k
        t, ln, c = rng.random() * 6.3, (.01 + .05 * rng.random()) * k, int(62 + 34 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c, c, c - 4), width=2)
    p.finish()


INKW, GRN, UP_RED = (222, 222, 208), (70, 165, 84), (190, 46, 34)


def base(c, X=None, Y=None):
    X = c.X if X is None else X
    Y = c.Y if Y is None else Y
    c.rgb = CAMO.paint(X, Y, None)
    t = np.clip((DARK._s(DARK.f, X, Y) - .655) * 45 + .5, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - t) + np.array(BLACK, np.float32) * t


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .02), **k)


ROUNDEL = (5.27, 1.235, .115)


def roundel(c, x, y, r):
    for q, col in ((1.10, (196, 170, 60)), (1.0, (150, 36, 32)), (.68, (196, 196, 186)), (.36, (34, 52, 104))):
        c.disc(x, y, r * q, k=0, fill=col)


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c)
    for x in (1.040, 2.425, 4.25, 5.95, 7.10, 8.00):
        c.ring(x)
    for x in (2.90, 3.35, 3.80, 4.75, 5.35, 6.55):
        c.ring(x, 55, .05)
    c.poly(H.DOOR, r=.03, k=170, rivets=.040)
    c.poly(H.RDOOR, r=.03, k=170, rivets=.040)
    # side hatches off the drawing: the battery's, the cargo bay's big door behind the bench, the tank's round cover
    c.line((1.04, .70), (3.70, .66), k=140, rivets=.04)
    c.line((2.42, 1.70), (4.20, 1.42), k=130, rivets=.04)
    c.poly([(2.47, .72), (2.47, 1.16), (3.32, 1.16), (3.32, .72)], r=.05, k=180, rivets=.035)
    c.poly([(3.40, .74), (3.40, 1.05), (3.72, 1.05), (3.72, .78)], r=.04, k=170, rivets=.035)
    rect(c, 2.52, 2.70, 1.34, 1.56, rivets=.03)
    c.disc(2.91, 1.335, .195, k=90)
    rect(c, 4.45, 4.72, 1.02, 1.24, rivets=.03)
    rect(c, 6.72, 6.96, 1.34, 1.46, rivets=.03)
    for y0, y1 in ((1.08, 1.44), (1.33, 1.53)):
        c.line((4.30, y0), (7.95, y1), k=110, rivets=.05)
    c.seam_v(.30, 1.1, 4.0)
    for x, y in ((2.62, 1.03), (3.10, .90), (1.98, .72)):
        c.disc(x, y, .022, k=170)
    # grey anti-slip walkway on the roof beside the cowl, soot on the boom under the jet pipe
    top = (c.S < .60) & (c.Y > 1.55) & (c.X > 2.42) & (c.X < 3.45) & (c.S > .34)
    c.rgb[top] = c.rgb[top] * .35 + np.array([44, 45, 44], np.float32) * .65
    c.smoke(4.9, 1.62, 3.0, .30, .42, up=-.02)
    dust = np.clip((.82 - c.Y) / .42, 0, 1)[..., None] * .30 * np.clip((4.6 - c.X) / .8, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - dust) + np.array([118, 104, 80], np.float32) * dust
    worn = (np.exp(-((c.X - 1.42) / .42) ** 4) * np.exp(-((c.Y - .75) / .035) ** 2))[..., None] * .22
    worn += (np.exp(-((c.X - 2.12) / .24) ** 4) * np.exp(-((c.Y - .74) / .035) ** 2))[..., None] * .18
    c.rgb = c.rgb * (1 - worn) + np.array([122, 118, 104], np.float32) * worn
    roundel(c, *ROUNDEL)
    c.poly([(1.62, 1.215), (1.70, 1.215), (1.70, 1.200), (1.62, 1.200)], fill=(196, 170, 60), k=60)
    c.finish(1, .09)
    c = P.Canvas(a, "fair", H.FAIR)
    base(c)
    for x in (2.46, 3.02):
        c.ring(x, 150, .045)
    c.line((2.36, 1.80), (3.44, 1.78), k=130, rivets=.04)
    rect(c, 2.55, 2.90, 1.86, 2.03, rivets=.03)
    c.finish(2, .09)
    c = P.Canvas(a, "eng", H.ENG)
    base(c)
    c.ring(3.99, 170, .04); c.ring(4.24, 150, .04)
    c.line((3.88, 1.84), (4.40, 1.90), k=170, rivets=.04)
    c.smoke(4.30, 2.0, .4, .3, .65)
    c.finish(3, .09)
    c = P.Canvas(a, "fin", Flat(7.868, 9.523, .945, .945 + 508 / PPM))
    base(c)
    c.line((8.20, 2.18), (9.21, 2.18), k=170, rivets=.04)
    c.line((8.40, 2.48), (9.24, 2.48), k=120, rivets=.04)
    c.line((8.60, 2.79), (9.28, 2.79), k=120, rivets=.04)
    c.line((8.56, 2.20), (9.02, 3.06), k=110, rivets=.04)
    c.line((9.02, 2.18), (9.16, 3.06), k=150, rivets=.03)
    c.line((8.98, 1.36), (9.30, 1.72), k=130, rivets=.04)
    c.line((9.06, 1.95), (9.24, 1.72), k=130, rivets=.04)
    c.finish(4, .09)
    for nm, fl, seams in (("elev", Flat(7.38, 7.906, 0, .957), (((7.44, .35), (7.84, .35)), ((7.44, .68), (7.84, .68)), ((7.70, .08), (7.70, .9)))), ("plate", Flat(7.345, 7.88, 1.045, 1.78), (((7.46, 1.52), (7.84, 1.52)), ((7.40, 1.30), (7.80, 1.30)))), ("keel", Flat(6.21, 6.624, .62, 1.155), (((6.28, .90), (6.56, .90)),)), ("spine", Flat(6.965, 8.18, 1.555, 1.83), (((7.30, 1.57), (7.30, 1.74)), ((7.72, 1.57), (7.72, 1.78))))):
        c = P.Canvas(a, nm, fl)
        base(c, c.X + (.7 if nm == "plate" else 0))
        for p0, p1 in seams:
            c.line(p0, p1, k=130, rivets=.035)
        c.finish(5, .09)
    c = P.Canvas(a, "lid", Flat(1.20, 2.062, 0, .44))
    base(c)
    c.line((1.25, .33), (1.98, .33), k=130, rivets=.04)
    c.finish(6, .09)
    markings(a)


MARKS = {"army": ("ARMEE DE TERRE", (5.62, 6.98), (0, .118)), "code": ("GMA", (4.52, 4.96), (0, .185)), "serial": ("3458", (8.62, 8.98), (2.26, 2.37))}


def mark_y(nm, x):
    return {"army": 1.225 + (x - 5.62) * .125, "code": 1.115 + (x - 4.52) * .115}.get(nm, 0)


def markings(a):
    tab = K.girth_table(H.POD)
    src = a.img.copy()
    for nm, (txt, xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, nm=nm, xs=xs, ys=ys):
                x = xs[0] + (xs[1] - xs[0]) * t
                if nm != "serial":
                    y = mark_y(nm, x) + ys[e]
                    return a.px("hull", x, K.girth(tab, x, y, H.POD.half(x, y)))
                return a.px("fin", x, ys[e])
            O.lettering(a, nm + sd, txt, (26, 26, 24) if nm != "serial" else (188, 186, 172), corner, src=src, side=sd)


def unwrap_all(a, b):
    tabs = {n: K.girth_table(l) for n, l in (("hull", H.POD), ("fair", H.FAIR), ("eng", H.ENG))}

    def lofted(n):
        def f(v):
            x, y, s = H.F.inv(v)
            return a.uv(n, x, K.girth(tabs[n], x, y, s))
        return f
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    plan = lambda rg: (lambda v: a.uv(rg, H.F.inv(v)[0], abs(v.x)))          # noqa: E731
    fns = (("SA342_Fair", lofted("fair")), ("SA342_Fin", flat("fin")), ("SA342_Skeg", flat("fin")), ("SA342_Elev", plan("elev")), ("SA342_Plate", flat("plate")), ("SA342_Keel", flat("keel")),
           ("SA342_Spine", flat("spine")), ("SA342_Lid", plan("lid")), ("SA342_Eng", lofted("eng")), ("SA342_Hull", lofted("hull")), ("SA342_Door", lofted("hull")))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

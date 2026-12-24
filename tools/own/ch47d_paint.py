"""The CH-47D's paint: army olive with panel lines and rivets off the general arrangement drawing, soot
behind the engines, markings, and the instrument panels measured off photos of an analogue cockpit."""
import math

import numpy as np

import ch47d_hull as H
import mil_lib as K
import own_lib as O
import paint as P
from uh60_paint import Flat, Pan

PPM = 131.0
AFT_Y0, FWD_Y0 = .72, 1.02
OD = (70, 71, 57)
HAZ, HAZ2 = (206, 146, 28), (22, 22, 22)


def layout(a):
    a.sw_box, a.sw_at = (1200, 2032), [1200, 2020]
    a.region("hull", 0, 0, 2030, 606, -.02, 0)
    a.region("pod", 0, 608, 1297, 262, 3.52, 0)
    a.region("aft", 1300, 608, 600, 414, 10.88, AFT_Y0)
    a.region("fwd", 0, 872, 338, 190, .98, FWD_Y0)
    a.region("nac", 340, 872, 200, 174, 11.55, 0)
    for i, sd in enumerate("LR"):
        a.region("army" + sd, 542, 872 + 36 * i, 380, 34, 0, 0)
        a.region("serial" + sd, 542 + 130 * i, 946, 126, 34, 0, 0)
    a.region("tailno", 804, 946, 34, 90, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.screens = []


def hazard(p, u, v, w, h, step=.012):
    b = p._box(u, v, w, h)
    p.d.rectangle(b, fill=HAZ)
    k = step * p.k
    x = b[0] - (b[3] - b[1])
    while x < b[2]:
        q = [(x, b[3]), (x + k * .5, b[3]), (x + k * .5 + (b[3] - b[1]), b[1]), (x + (b[3] - b[1]), b[1])]
        q = [(min(max(X, b[0]), b[2]), Y) for X, Y in q]
        p.d.polygon(q, fill=HAZ2)
        x += k


def panels(a):
    q = 1 / 750.0
    X, Y = (lambda px: (px - 50) * q), (lambda py: (353 - py) * q)          # noqa: E731
    p = Pan(a, "pMain", 1.55, .40, 0, 1066, 760, (36, 36, 38))
    d = lambda px, py, r, **k: p.dial(X(px), Y(py), r * q, **k)          # noqa: E731
    GRN = (60, 170, 80)
    # either pilot: radar altimeter, airspeed, horizon, altimeter, clock, torque, rotor speed, a screen, vertical speed, turn
    for x0 in (0, 750):
        s = 1 if x0 == 0 else 0
        if s:
            d(97, 162, 24, needle=0, big=10); d(155, 160, 26, needle=0, big=10)
        else:
            d(854, 158, 27, needle=0, big=10); d(925, 158, 30, needle=0, big=10)
        cx = 235 if s else 1010
        p.square(X(cx), Y(146), 46 * q); d(cx, 146, 40, kind="att")
        d(333 if s else 1120, 137 if s else 152, 28, needle=30, big=10, needles=2)
        d(390 if s else 1174, 145 if s else 163, 20, needle=50, big=12)
        d(107 if s else 847, 236 if s else 230, 28, needle=180, big=12, arc=(-140, 160))
        d(118 if s else 843, 300 if s else 297, 28, needle=90, big=12, arc=(-150, 150))
        # the big screen (the game draws its page live), soft keys under and beside it
        cx = 228 if s else 977
        p.plate(X(cx), Y(268), 158 * q, 136 * q, (24, 25, 26))
        a.screens.append((X(cx), Y(263), 126 * q, 102 * q, "flt" if s else "tsd"))
        p.d.rectangle(p._box(X(cx), Y(263), 130 * q, 106 * q), fill=(6, 7, 12))
        p.keys(X(cx), Y(326), 124 * q, 9 * q, 10, 1, (44, 46, 48))
        for sg in (-1, 1):
            p.keys(X(cx + sg * 72), Y(263), 8 * q, 90 * q, 1, 6, (44, 46, 48))
        d(338 if s else 1107, 207 if s else 221, 27, needle=270, big=12)
        d(394 if s else 1166, 211 if s else 232, 21, needle=0, big=6, arc=(-60, 60))
        if s:
            p.plate(X(352), Y(306), .046, .072); p.plate(X(392), Y(306), .046, .072)
            p.plate(X(351), Y(82), .056, .020, (14, 14, 15)); p.text(X(351), Y(82), "144", .006)
        else:
            d(1107, 303, 28, needle=0, big=8)
            p.plate(X(879), Y(84), .056, .020, (14, 14, 15)); p.text(X(879), Y(84), "144", .006)
    # middle: fire handles in their striped plate, cruise guide, mode switches, caution panel
    hazard(p, X(614), Y(86), .196, .062)
    p.plate(X(614), Y(66), .112, .018, (18, 18, 18), screws=False); p.label(X(614), Y(64), .09); p.label(X(614), Y(69), .07)
    p.tog(X(614), X(614), Y(108), 1, False); p.kn(X(590), Y(88), .006, .008); p.kn(X(640), Y(88), .006, .008)
    p.plate(X(725), Y(98), .066, .066); d(725, 98, 20, needle=150, big=6, arc=(-120, 120), face=(20, 22, 21))
    p.kn(X(493), Y(112), .009, .014); p.text(X(493), Y(97), "MODE SEL", .0035)
    p.plate(X(526), Y(159), .154, .074, (30, 30, 32)); p.keys(X(526), Y(146), .10, .018, 5, 1); p.keys(X(526), Y(162), .06, .016, 3, 1); p.keys(X(526), Y(180), .052, .010, 3, 1)
    p.text(X(526), Y(133), "MODE SELECT", .0042)
    p.plate(X(532), Y(257), .148, .166, (24, 24, 25))
    p.lamps(X(532), Y(257), .118, .148, 3, 15, ((78, 72, 56), (110, 88, 30), (70, 70, 66)))
    for j, y in enumerate((152, 195, 235, 275)):
        for i, x in enumerate((619, 661, 703, 746)):
            face = (14, 14, 15)
            d(x, y, 17.5, needle=(j * 70 + i * 25) % 300, big=8, arc=(0, 360) if j != 3 else (-140, 140), face=face)
            if (i, j) in ((2, 0), (0, 1), (1, 1), (0, 3), (1, 3), (3, 2), (3, 3)):          # green ranges round the edge
                cx, cy = p.p(X(x), Y(y))
                R = 17.5 * q * p.k
                p.d.arc((cx - R, cy - R, cx + R, cy + R), 150, 290, fill=GRN, width=max(2, int(R * .10)))
    p.text(X(619), Y(298), "No.1 ENG", .0034); p.text(X(661), Y(298), "No.2 ENG", .0034)
    p.plate(X(613), Y(320), .034, .044); p.tog(X(613), X(613), Y(320), 1, False)
    p.plate(X(674), Y(320), .110, .044); p.tog(X(642), X(706), Y(320), 3, False); p.text(X(658), Y(306), "CAUTION LIGHTS", .0032)
    p.kn(X(760), Y(112), .005, .010)
    p.finish()

    # head: interphone panels over the checklist, flight computer, flight control panel
    p = Pan(a, "pHead", .450, .272, 0, 1372, 760, (35, 36, 38))
    c = (.075, .225, .375)
    for u in (c[0], c[2]):
        p.plate(u, .232, .146, .066); p.tog(u - .055, u + .055, .254, 8, False); p.kn(u - .045, .224, .008, .012); p.kn(u - .015, .220, .011, .016); p.kn(u + .018, .224, .008, .012); p.kn(u + .052, .222, .007, .012)
    p.plate(c[0], .095, .146, .19, (50, 50, 50))
    p.plate(c[1], .138, .146, .266, (58, 60, 63)); p.screen(c[1], .208, .092, .066, (40, 22, 12), 3)
    p.keys(c[1], .149, .118, .012, 5, 1, (44, 46, 48)); p.keys(c[1], .078, .124, .108, 6, 6, (34, 35, 37))
    for sg in (-1, 1):
        for i in range(4):
            p.keys(c[1] + sg * .060, .184 + i * .016, .014, .010, 1, 1)
    p.plate(c[2], .110, .146, .168)
    p.keys(.325, .164, .024, .024, 1, 1, (22, 22, 23)); p.keys(.402, .164, .052, .024, 2, 1, (22, 22, 23))
    p.tog(.325, .325, .118, 1); p.tog(.325, .325, .075, 1); p.tog(.360, .360, .100, 1); p.kn(.412, .090, .017, .016)
    p.text(.345, .136, "CYCLIC TRIM", .0036); p.text(.415, .128, "SYSTEM SEL", .0036)
    p.finish()

    # the low run between the seats, two radios wide
    p = Pan(a, "pLow", .310, .82, 0, 1580, 560, (33, 34, 36))
    L, R = .078, .232
    p.plate(L, .755, .148, .110); p.screen(L, .798, .11, .012, (60, 12, 12), 0); p.keys(.098, .748, .075, .068, 4, 4, (196, 196, 186), (40, 40, 40)); p.kn(.025, .770, .010, .018); p.kn(.025, .728, .010, .018)
    p.plate(L, .635, .148, .122); p.screen(L, .672, .06, .016, (120, 128, 112), 0)
    for i in range(4):
        p.kn(.030 + i * .032, .650, .007, .014)
    p.kn(.028, .602, .009, .016); p.kn(.080, .602, .014, .018); p.kn(.128, .602, .009, .016)
    p.plate(L, .515, .148, .108); p.screen(.055, .538, .03, .012, (20, 20, 20), 0); p.screen(.105, .538, .05, .012, (20, 20, 20), 0); p.kn(.025, .500, .008, .014); p.kn(.060, .500, .010, .016); p.kn(.095, .500, .010, .016); p.kn(.132, .500, .008, .014)
    p.plate(L, .355, .148, .200); p.text(L, .435, "STEERING CONTROL", .0042); p.tog(.030, .030, .418, 1); p.kn(.020, .365, .006, .010)
    p.plate(R, .785, .148, .058); p.kn(.180, .795, .007, .016); p.kn(.284, .795, .007, .016); p.kn(.216, .782, .010, .014); p.kn(.246, .782, .010, .014)
    p.plate(R, .715, .148, .072); p.screen(.255, .735, .04, .014, (110, 116, 100), 0); p.kn(.192, .715, .011, .016); p.keys(.250, .698, .066, .016, 3, 1)
    p.plate(R, .638, .148, .072); p.screen(R, .655, .05, .014, (18, 18, 18), 1); p.kn(.180, .640, .009, .018); p.kn(.248, .640, .010, .018); p.kn(.288, .636, .010, .016)
    p.plate(R, .558, .148, .076); p.tog(.212, .258, .555, 2); p.text(R, .585, "INS POWER", .004)
    p.plate(R, .478, .148, .076); p.dial(.196, .478, .024, needle=60, big=8); p.kn(.270, .478, .010, .016)
    p.plate(R, .392, .148, .086); hazard(p, R, .385, .072, .058); p.plate(R, .385, .056, .042, screws=False); p.tog(.216, .248, .384, 2, False); p.guard(.180, .392); p.guard(.284, .392)
    p.plate(R, .300, .148, .088); p.tog(.175, .290, .330, 8, False); p.kn(.178, .300, .008, .014); p.kn(.212, .290, .014, .018); p.kn(.246, .286, .008, .014); p.kn(.284, .300, .008, .014)
    p.plate(L, .120, .148, .22, (44, 45, 47)); p.plate(R, .120, .148, .22, (44, 45, 47)); p.plate(.062, .15, .022, .055, (200, 200, 196), screws=False)
    p.finish()

    # overhead: the picture's top is its front edge
    p = Pan(a, "pOver", .47, .555, 180, 1645, 660, (34, 35, 37))
    c = (.079, .235, .391)
    # port column, front to back
    p.plate(c[0], .515, .148, .070); p.tog(.030, .128, .520, 3); p.tog(.040, .118, .540, 2, False)
    p.plate(c[0], .425, .148, .100); p.lamps(.030, .455, .016, .012, 1, 1, ((160, 30, 24),)); p.tog(.075, .098, .455, 2); hazard(p, .128, .455, .026, .024); p.kn(.038, .400, .014, .016); p.kn(.112, .400, .012, .018)
    p.plate(c[0], .305, .148, .130); p.kn(.038, .340, .014, .016); p.kn(.112, .340, .014, .016); p.tog(.074, .074, .312, 1); p.kn(.118, .270, .014, .016); p.tog(.036, .058, .272, 2)
    p.plate(c[0], .195, .148, .080); p.kn(.034, .195, .014, .016); p.kn(.124, .195, .014, .016); p.tog(.067, .092, .195, 2)
    p.plate(.100, .110, .100, .076); p.kn(.105, .108, .014, .020)
    # middle: emergency power, engine condition levers, starters, fuel, jettison, hoist
    p.plate(c[1], .530, .148, .036); p.tog(.215, .255, .528, 2); p.lamps(c[1], .545, .12, .008, 4, 1)
    p.plate(c[1], .435, .148, .145); p.text(.200, .500, "STOP", .004); p.text(.272, .500, "STOP", .004); p.text(c[1], .372, "ENG COND", .0045)
    for sd in (-1, 1):
        p.d.rectangle(p._box(c[1] + sd * .021, .440, .008, .090), fill=(8, 8, 8))
    for i, t in enumerate(("GROUND", "FLIGHT")):
        p.text(.290, .455 - i * .022, t, .0034)
    p.plate(c[1], .325, .148, .064); p.tog(.188, .282, .315, 2); p.lamps(.215, .330, .012, .012, 1, 1, ((190, 100, 40),)); p.lamps(.255, .330, .012, .012, 1, 1, ((190, 100, 40),))
    p.plate(c[1], .232, .148, .112); p.tog(.185, .285, .255, 3); p.tog(.185, .285, .212, 3); p.text(c[1], .282, "FUEL", .0045)
    x0, y0 = p.p(.185, .255); x1, y1 = p.p(.285, .255)
    p.d.line((x0, y0, x1, y1), fill=(205, 205, 198), width=2)
    p.plate(c[1], .125, .148, .092); hazard(p, .195, .118, .034, .054); hazard(p, .275, .118, .034, .054); p.guard(.195, .118); p.guard(.275, .118); p.text(c[1], .160, "FUEL JETT", .0042)
    p.plate(c[1], .040, .148, .066); p.tog(c[1], c[1], .038, 1); p.text(c[1], .062, "HOIST SYSTEM SELECT", .0036)
    # starboard: hydraulics, cargo hooks, hoist, anti-ice, wipers, lighting
    p.plate(c[2], .510, .148, .078); p.tog(.340, .365, .525, 2); p.tog(.440, .440, .520, 1); p.guard(.342, .490); p.tog(.375, .400, .492, 2)
    p.plate(c[2], .425, .148, .084); p.tog(.336, .336, .430, 1); p.kn(.390, .425, .016, .016); hazard(p, .440, .428, .032, .046); p.guard(.440, .428)
    p.plate(c[2], .340, .148, .078); hazard(p, .338, .345, .030, .046); p.guard(.338, .345); p.kn(.385, .340, .015, .020); p.tog(.438, .438, .340, 1)
    p.plate(c[2], .262, .148, .070); p.tog(.340, .385, .262, 3); p.tog(.418, .444, .262, 2); p.text(.365, .290, "WINDSHIELD", .0036)
    p.plate(c[2], .188, .148, .068); p.kn(.355, .188, .014, .018); p.kn(.432, .186, .013, .020)
    p.plate(c[2], .078, .148, .142); p.kn(.348, .112, .015, .018); p.kn(.436, .112, .015, .018); p.tog(.383, .403, .114, 2); p.tog(.338, .400, .048, 4); p.kn(.438, .050, .015, .018)
    p.d.line((*p.p(.325, .082), *p.p(.458, .082)), fill=(205, 205, 198), width=2)
    p.finish()

    # quilt, floors, radio rack
    p = P.Panel(a, "quilt", .6, .6, 495, 1645, 240, (92, 96, 97))
    k = p.k
    p.d.rectangle((0, 0, p.im.width, p.im.height), fill=(100, 104, 105))
    for i in range(-7, 8):                    # diamond stitching with a soft light on each lozenge
        for j in range(14):
            cx, cy = (i + j) * .0428 * k + .3 * k * 0, (j - i) * .0428 * k
            r = .0428 * k
            p.d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=(101, 105, 106), outline=(74, 78, 79))
            p.d.polygon([(cx, cy - r * .75), (cx + r * .55, cy - r * .1), (cx, cy + r * .1), (cx - r * .55, cy - r * .1)], fill=(112, 116, 117))
    p.finish()
    rng = np.random.default_rng(4)
    # half the hold's width by one bay: grey treadway, roller strips with tie-downs, black walkway
    p = P.Panel(a, "floor", 1.24, .936, 495, 1792, 190, (76, 79, 80))
    k = p.k
    for u0, u1 in ((.02, .34), (.90, 1.22)):
        pass
    p.d.rectangle((*p.p(.44, .936), *p.p(.80, 0)), fill=(28, 29, 30))
    for u in (.05, .42, .82, 1.19):
        p.d.rectangle((*p.p(u - .035, .936), *p.p(u + .035, 0)), fill=(104, 108, 109), outline=(52, 54, 55), width=3)
        for i in range(12):
            x, y = p.p(u, .04 + i * .078)
            p.d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(50, 52, 52))
        for v in (.23, .70):
            b = p._box(u, v, .056, .09)
            p.d.rounded_rectangle(b, 8, fill=(40, 42, 43), outline=(130, 134, 134), width=3)
            p.d.ellipse((b[0] + 6, (b[1] + b[3]) / 2 - 10, b[2] - 6, (b[1] + b[3]) / 2 + 10), outline=(150, 152, 150), width=4)
    for _ in range(170):
        x, y = rng.random() * 1.24 * k, rng.random() * .936 * k
        t = rng.random() * 6.3
        ln = (.01 + .06 * rng.random()) * k
        g = int(70 + 45 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(g, g + 2, g), width=2)
    p.d.line((0, 1, 1.24 * k, 1), fill=(40, 42, 42), width=5)
    p.finish()
    p = P.Panel(a, "pfloor", .5, .45, 640, 1645, 240, (40, 41, 43))
    k = p.k
    for i in range(9):
        for u, v in ((.03 + .055 * i, .015), (.015, .03 + .05 * i)):
            x, y = p.p(u, v)
            p.d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(92, 94, 94))
    p.d.line((0, 1, .5 * k, 1), fill=(18, 18, 19), width=5)
    p.d.line((1, 0, 1, .45 * k), fill=(18, 18, 19), width=5)
    for _ in range(60):
        x, y = rng.random() * .5 * k, rng.random() * .45 * k
        t, ln, g = rng.random() * 6.3, (.01 + .04 * rng.random()) * k, int(52 + 34 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(g, g, g), width=2)
    p.finish()
    p = Pan(a, "rack", .77, 1.53, 765, 1645, 150, (30, 31, 32))
    for j in range(7):
        for i in range(2):
            u, v = .20 + .37 * i, .12 + .215 * j
            p.plate(u, v, .34, .19, ((40, 41, 42), (56, 58, 58), (24, 25, 26))[(i + j) % 3], (90, 92, 90))
            p.label(u, v + .06, .16); p.lamps(u + .08, v, .10, .05, 3, 2); p.dial(u - .09, v - .02, .035)
    a.knobs["rack"] = []
    p.finish()


def base(c, seed, k=1.0):
    n = P.field(c.w, c.h, 150, seed, 3)[..., None] - .5
    c.rgb = np.array(OD, np.float32) * k * (1 + n * .18)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .025), **k)


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c, 3)
    for x in (1.83, 2.36, 3.53, 5.8, 8.10, 10.62, 11.76, 13.20):
        c.ring(x)
    for i in range(24):                          # frames every 50 cm
        x = 2.43 + .508 * i
        if all(abs(x - q) > .10 for q in (2.36, 3.53, 5.8, 8.10, 10.62, 11.76, 13.20)):
            c.ring(x, 50, .06)
    for y in (.985, .72, .11):
        c.line((1.9, y), (12.6, y), k=90, rivets=.05)
    c.line((3.5, 1.30), (11.8, 1.30), k=130, rivets=.05)
    c.line((12.6, .72), (15.0, .84), k=100, rivets=.05)
    c.line((12.6, .11), (14.2, .52), k=90, rivets=.05)
    c.line((.02, -.02), (1.75, .24), k=150, rivets=.045)
    c.line((.02, -.20), (.70, -.30), k=90, rivets=.05)
    rect(c, *H.DOORX, H.DOORY[0], H.SPLIT, r=.02, k=230, rivets=.05)
    c.poly(H.CDOOR, r=.05, rivets=.05)
    for x0, x1, y0, y1 in ((1.95, 2.20, .42, .78), (2.02, 2.28, -.30, -.05), (4.0, 4.3, .74, .92), (4.05, 4.6, .17, .33), (6.0, 6.35, .55, .75), (8.2, 8.6, .55, .78), (10.0, 10.4, .55, .8), (11.95, 12.35, .18, .42), (12.55, 12.95, .85, 1.1), (13.2, 13.6, .84, 1.08), (.30, .62, .02, .18)):
        rect(c, x0, x1, y0, y1, rivets=.045)
    for x, y in ((2.42, .88), (3.7, .45), (12.2, .75), (1.95, .15)):
        c.disc(x, y, .035, k=170)
    c.disc(2.10, .60, .11, k=190)
    for v in (.35, .75, 1.10):
        c.seam_v(v, 2.0, 11.9)
    # walkway in black non-slip along the roof, scuffed by boots
    top = (c.Y > 1.18) & (c.S > .30) & (c.S < .85) & (c.X > 3.6) & (c.X < 12.6)
    c.rgb[top] = c.rgb[top] * .62
    c.smoke(13.1, .95, 2.4, .55, .55)
    c.smoke(13.3, 1.3, 2.2, .50, .50)
    c.smoke(5.2, .15, 5.0, .10, .20)
    dust = np.clip((-.25 - c.Y) / .8, 0, 1)[..., None] * .30
    c.rgb = c.rgb * (1 - dust) + np.array([108, 97, 75], np.float32) * dust
    worn = (np.exp(-((c.X - 2.95) / .5) ** 4) * np.exp(-((c.Y + .55) / .18) ** 2))[..., None] * .28
    c.rgb = c.rgb * (1 - worn) + np.array([100, 97, 84], np.float32) * worn
    c.finish(1, .09)
    c = P.Canvas(a, "pod", H.PodSkin())
    base(c, 5)
    for x in (3.80, 4.23, 5.52, 6.10, 9.08, 9.52, 10.80, 11.35, 11.88, 12.85):
        c.ring(x)
    for x in (4.8, 6.8, 7.5, 8.3, 10.2, 12.4):
        c.ring(x, 60, .06)
    c.line((3.6, -.02), (12.9, -.02), k=130, rivets=.05)
    c.line((3.6, -.90), (12.0, -.90), k=130, rivets=.05)
    for x0, x1, y0, y1 in ((3.86, 4.16, -.72, -.18), (11.95, 12.6, -.50, -.10), (6.3, 6.7, -.75, -.35)):
        rect(c, x0, x1, y0, y1, rivets=.045)
    for x in (9.30, 11.07):                    # the tall oval covers off the drawing
        rect(c, x - .15, x + .15, -.85, -.40, r=.14, rivets=.05)
    rect(c, 11.55, 11.75, -.38, -.26)
    c.poly([(x, y) for x, y in ((3.56, -.62), (3.66, -.62), (3.66, -.38), (3.56, -.38))], r=.03)
    dust = np.clip((-.45 - c.Y) / .6, 0, 1)[..., None] * .34
    c.rgb = c.rgb * (1 - dust) + np.array([108, 97, 75], np.float32) * dust
    c.smoke(5.2, -.08, 1.6, .10, .28, up=-.05)
    c.finish(2, .10)
    c = P.Canvas(a, "aft", Flat(10.88, 15.46, AFT_Y0, 3.88))
    base(c, 9)
    for x, y0, y1 in ((11.80, 1.2, 3.30), (12.35, 1.2, 3.42), (13.35, 1.2, 3.52), (14.15, 1.1, 3.70), (14.80, 1.0, 3.60)):
        c.line((x, y0), (x + .02, y1), k=140, rivets=.05)
    for y in (1.75, 2.35, 2.95):
        c.line((11.2, y), (15.25, y + .02), k=110, rivets=.05)
    c.line((11.30, 3.03), (15.2, 3.36), k=140, rivets=.05)
    c.poly([(13.05, 2.44), (13.98, 2.44), (13.98, 3.42), (13.0, 3.32), (13.02, 3.18), (12.98, 3.15)], r=.03, rivets=.05)          # work platform
    for x0, x1, y0, y1 in ((12.42, 12.95, 2.50, 2.88), (12.45, 13.25, 1.85, 2.28), (14.22, 14.72, 1.9, 2.30), (14.25, 14.7, 2.55, 2.85), (11.9, 12.28, 2.45, 2.85)):
        rect(c, x0, x1, y0, y1, rivets=.05)
    c.smoke(13.2, 1.7, 2.6, .55, .70)
    c.smoke(13.0, 1.4, 2.6, .5, .35)
    c.finish(4, .09)
    c = P.Canvas(a, "fwd", Flat(.98, 3.56, FWD_Y0, 2.46))
    base(c, 11)
    for x in (1.30, 2.36, 2.92):
        c.line((x, 1.2), (x, 2.4), k=140, rivets=.05)
    c.line((1.1, 1.52), (3.5, 1.52), k=130, rivets=.05)
    rect(c, 1.45, 2.25, 1.62, 2.02, rivets=.05); rect(c, 2.45, 2.85, 1.65, 2.0, rivets=.05)
    c.finish(5, .09)
    c = P.Canvas(a, "nac", Flat(11.55, 13.07, 0, 1.32))
    base(c, 7)
    c.line((11.6, .66), (13.0, .66), k=140, rivets=.05)
    rect(c, 11.7, 11.95, .30, .55, rivets=.04); rect(c, 12.1, 12.6, .78, 1.05, rivets=.05)
    c.smoke(12.7, .66, .5, 1.0, .5)
    c.finish(3, .09)
    markings(a)


MARKS = {"army": ("UNITED STATES ARMY", (6.75, 9.0), (-.42, -.22)), "serial": ("0-90144", (14.24, 14.98), (3.12, 3.30))}


def markings(a):
    tab = K.girth_table(H.PodSkin())
    src = a.img.copy()
    pk = H.PodSkin()
    for nm, (txt, xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, nm=nm, xs=xs, ys=ys):
                x, y = xs[0] + (xs[1] - xs[0]) * t, ys[e]
                return a.px("pod", x, K.girth(tab, x, y, pk.half(x, y))) if nm == "army" else a.px("aft", x, y)
            O.lettering(a, nm + sd, txt, (20, 20, 18), corner, src=src, side=sd)


def unwrap_all(a, b):
    ht, pt = K.girth_table(H.POD), K.girth_table(H.PodSkin())

    def hull(v):
        x, y, s = H.F.inv(v)
        return a.uv("hull", x, K.girth(ht, x, y, s))

    def pod(v):
        x, y, s = H.F.inv(v)
        return a.uv("pod", x, K.girth(pt, x, y, s))

    def nac(v):
        x, y, s = H.F.inv(v)
        g = math.atan2(y - H.ENG_Y, abs(s) - H.ENG_S) / math.pi
        return a.uv("nac", x, .66 * (1 + g))
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    fns = (("CH47_PylonA", flat("aft")), ("CH47_PylonF", flat("fwd")), ("CH47_Pod", pod), ("CH47_Nac", nac), ("CH47_Hull", hull), ("CH47_Door", hull), ("CH47_Ramp", hull), ("CH47_Cargo", hull), ("CH47_Tunnel", hull))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

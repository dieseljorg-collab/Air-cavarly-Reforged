"""The CH-53G's paint: the Bundeswehr's bronze green and tar black, panel lines and rivets, soot from the engines,
codes, iron cross, flag, the orange rescue arrows, and the instrument panels."""
import math

import numpy as np
from PIL import Image, ImageDraw

import ch53g_hull as H
import mil_lib as K
import own_lib as O
import paint as P
from uh1h_paint import gauge, horizon
from uh60_paint import Flat, Pan, font

PPM = 109.0
INK, AMB, GRN, RED = (222, 222, 212), (214, 160, 40), (64, 170, 130), (196, 44, 34)
GREEN, BLACK = (84, 94, 68), (44, 46, 45)
CAMO = P.Camo(GREEN, BLACK, GREEN, 53, 1.7, .45)
CODE = ("84", "40")
PANEL = (1.52, .44)


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 2044, 560, -.03, 0)
    a.region("spon", 0, 562, 652, 372, 4.47, 0)
    a.region("dog", 654, 562, 1100, 210, 1.90, 2.42, 128)
    a.region("nac", 654, 774, 352, 208, 3.84, 0, 128)
    a.region("fin", 1756, 562, 290, 280, 17.36, 2.16)
    a.region("stab", 1008, 774, 150, 284, 18.76, 0, 94)
    a.region("head", 1160, 774, 186, 82, 18.66, 4.38)
    for i, sd in enumerate("LR"):
        a.region("cross" + sd, 1348 + 82 * i, 774, 80, 80, 0, 0)
        a.region("fore" + sd, 1512 + 80 * i, 774, 78, 56, 0, 0)
        a.region("aft" + sd, 1672 + 18 * i, 774 + 132 * i, 78, 56, 0, 0)
        a.region("heer" + sd, 1348 + 170 * i, 858, 168, 38, 0, 0)
        a.region("arrow" + sd, 1690 + 60 * i, 846, 58, 58, 0, 0)
    a.region("flag", 1160, 860, 66, 44, 0, 0)
    a.region("warn", 1230, 860, 66, 44, 0, 0)
    a.region("board", 1160, 908, 88, 50, 0, 0)
    a.region("tnum", 1256, 908, 88, 30, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live, a.live_sub = {}, {}


def panels(a):
    PC = ["0", "20", "40", "60", "80", "100", "120"]
    p = Pan(a, "pMain", *PANEL, 0, 1064, 800, (36, 36, 38))
    g = lambda u, v, r, labels, **k: gauge(p, u, v, r, labels, **{"col": INK, "size": .18, **k})          # noqa: E731
    for cx in (.245, 1.275):          # either pilot: speed, horizon, height over compass, radar height, climb
        d = 1 if cx < .7 else -1
        g(cx - .150, .335, .040, ["0", "20", "40", "60", "80", "100", "120", "140", "160", "180"], zero=0, span=330, minor=2, kind="airspeed", full=180, unit="KNOTS")
        p.square(cx, .325, .062); horizon(p, cx, .325, .056)
        g(cx + .150, .335, .041, [str(i) for i in range(10)], zero=0, span=360, minor=5, title="ALT", unit="100 FT", kind="altitude", full=1000)
        g(cx - .150, .225, .036, PC, zero=180, span=300, minor=4, kind="torque", full=1.2, title="TORQUE", unit="%", arcs=((0, .75, GRN), (.75, .9, AMB)))
        p.square(cx, .180, .060); g(cx, .180, .054, ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"], zero=0, span=360, minor=6, kind="heading", full=360)
        g(cx + .150, .225, .036, ["3", "2", "1", "0", "1", "2", "3"], zero=100, span=340, minor=5, kind="vsi", full=3000, unit="1000 FPM")
        g(cx - .150, .120, .036, PC, zero=180, span=315, minor=5, kind="rpm", full=1.2, title="RPM", unit="%", arcs=((.76, .88, GRN),))
        g(cx + .150, .120, .033, ["0", "1", "2", "5", "10", "15"], zero=0, span=320, minor=4, kind="radalt", full=1500, title="RAD ALT", size=.16)
        p.plate(cx, .070, .150, .062); p.tog(cx - .055, cx + .055, .080, 4); p.kn(cx - .045, .052, .008, .012); p.kn(cx + .045, .052, .008, .012)
        p.plate(cx + d * -.210 * 0 - .150, .055, .066, .040, (24, 24, 25)); p.lamps(cx - .150, .055, .056, .030, 2, 2)
        g(cx + .150, .052, .024, ["12", "3", "6", "9"], zero=0, span=360, minor=5, needle=.30, needles=2, kind="clock", full=60, size=.26)
    p.text(.245, .415, "84 + 40", .008); p.text(1.275, .415, "84 + 40", .008)
    # the engines between them: two columns each, then transmission, fuel, the caution panel
    for i, t in enumerate(("NG", "T5", "TORQUE", "NF")):
        for j in range(2):
            g(.535 + .068 * j, .360 - .075 * i, .029, ["0", "", "4", "", "8", "", "12"], zero=215, span=280, minor=2, needle=.42 + .06 * i + .02 * j, size=.22, arcs=((.25, .75, GRN), (.75, .88, AMB)))
        p.text(.569, .396 - .075 * i, t, .0052)
    for i, t in enumerate(("OIL", "HYD", "FUEL", "MGB")):
        for j in range(2):
            fuel = t == "FUEL" and j == 0
            g(.690 + .062 * j, .360 - .075 * i, .026, ["0", "", "5", "", "10"], zero=215, span=290, minor=3, needle=None if fuel else .55, size=.24, arcs=((.25, .75, GRN),), **({"kind": "fuel", "full": 1.0} if fuel else {}))
        p.text(.721, .393 - .075 * i, t, .0052)
    p.plate(.905, .270, .180, .240, (28, 28, 30))
    CAU = ["ENG 1 OIL", "MGB OIL", "ENG 2 OIL", "ENG 1 CHIP", "MGB CHIP", "ENG 2 CHIP", "GEN 1", "AFCS", "GEN 2", "HYD 1", "UTIL HYD", "HYD 2", "FUEL 1", "RAMP", "FUEL 2", "RECT 1", "HOOK", "RECT 2", "ICE 1", "TGB OIL", "ICE 2", "FILTER 1", "IGB OIL", "FILTER 2", "DOOR", "BLADE", "BAT"]
    for k, t in enumerate(CAU):
        u, v = .848 + .057 * (k % 3), .375 - .0262 * (k // 3)
        p.d.rectangle(p._box(u, v, .053, .022), fill=(22, 21, 22), outline=(84, 80, 78), width=1); p.text(u, v, t, .0046, (140, 132, 122))
    p.d.rectangle(p._box(.850, .412, .060, .018), fill=(140, 90, 20), outline=(10, 10, 10), width=2); p.text(.850, .412, "CAUTION", .006, (20, 20, 20))
    p.d.rectangle(p._box(.960, .412, .060, .018), fill=(130, 26, 22), outline=(10, 10, 10), width=2); p.text(.960, .412, "FIRE", .006)
    p.plate(.760, .055, .460, .075, (28, 28, 30)); p.tog(.560, .700, .062, 6); p.kn(.745, .058, .011, .016); p.kn(.785, .058, .011, .016); p.keys(.900, .056, .150, .046, 5, 2)
    p.finish()

    blk = (32, 32, 34)
    p = Pan(a, "pHead", .44, .244, 0, 1420, 800, blk)
    c = (.076, .220, .364)
    p.plate(c[0], .122, .140, .226); p.screen(c[0], .190, .100, .040, (24, 46, 34), 2); p.keys(c[0], .100, .110, .085, 4, 4); p.kn(.025, .038, .009, .014); p.kn(.125, .038, .009, .014)
    p.plate(c[1], .122, .140, .226); p.text(c[1], .222, "AFCS", .006)
    for i in range(3):
        p.keys(c[1], .190 - .042 * i, .110, .026, 3, 1, (50, 52, 54))
    p.kn(.185, .045, .011, .016); p.kn(.255, .045, .011, .016)
    p.plate(c[2], .122, .140, .226); p.tog(.320, .410, .185, 4); p.tog(.320, .410, .135, 4); p.guard(.335, .060); p.guard(.395, .060); p.text(c[2], .100, "HAKEN / HOOK", .005)
    p.finish()
    p = Pan(a, "pLow", .44, .840, 354, 1420, 700, blk)
    for i, (t0, t1, t2) in enumerate((("UHF", "VHF", "FM 1"), ("FM 2", "HF", "IFF"), ("ADF", "TACAN", "DOPPLER"), ("ICS", "ICS", "ICS"), ("HEAT", "LIGHTS", "WIPER"))):
        v = .770 - .150 * i
        for j, t in enumerate((t0, t1, t2)):
            p.plate(c[j], v, .140, .136, (28, 28, 30)); p.text(c[j], v + .056, t, .0056)
            if i == 4:
                p.tog(c[j] - .045, c[j] + .045, v + .015, 4); p.kn(c[j], v - .035, .012, .016)
            elif i == 3:
                p.tog(c[j] - .050, c[j] + .050, v + .025, 6, False); p.kn(c[j] - .035, v - .025, .010, .016); p.kn(c[j] + .035, v - .025, .010, .016)
            else:
                p.screen(c[j], v + .030, .070, .018, (54, 24, 14), 0)
                for k in range(4):
                    p.kn(c[j] - .050 + .033 * k, v - .004, .008, .014)
                p.kn(c[j] - .040, v - .042, .010, .016); p.kn(c[j] + .040, v - .042, .010, .016)
    p.plate(.220, .050, .420, .080, (44, 45, 47))
    p.finish()
    p = Pan(a, "pOver", .44, .530, 664, 1420, 700, (32, 33, 35))
    for i, row in enumerate((("NO. 1 ENG", "SPEED CONTROL", "NO. 2 ENG"), ("FUEL 1", "START", "FUEL 2"), ("GEN 1", "APP", "GEN 2"), ("ANTI ICE", "ROTOR BRAKE", "LIGHTS"))):
        v = .460 - .130 * i
        for j, t in enumerate(row):
            p.plate(c[j], v, .140, .120, (28, 29, 31)); p.text(c[j], v + .048, t, .0058)
            if i == 0 and j == 1:
                for sd in (-1, 1):
                    p.d.rectangle(p._box(c[1] + sd * .045, v - .010, .010, .085), fill=(8, 8, 8))
            elif i == 0:
                p.lamps(c[j], v - .025, .09, .030, 3, 2)
            elif i == 1:
                p.tog(c[j] - .045, c[j] + .045, v + .010, 3); p.guard(c[j], v - .032)
            elif i == 2:
                p.tog(c[j] - .040, c[j] + .040, v + .015, 2); p.dial(c[j], v - .030, .018, needle=150, big=6)
            else:
                p.tog(c[j] - .045, c[j] + .045, v + .012, 4); p.kn(c[j], v - .032, .012, .018)
    p.finish()

    # pale quilt with its press studs, floors, relay rack
    p = P.Panel(a, "quilt", .6, .6, 974, 1420, 240, (118, 124, 112))
    k = p.k
    rng = np.random.default_rng(4)
    for i in range(2):
        for j in range(3):
            x, y, w, h = i * .3 * k, j * .2 * k, .3 * k, .2 * k
            t = int(6 * rng.random())
            p.d.rectangle((x, y, x + w, y + h), fill=(112 + t, 119 + t, 107 + t))
            p.d.rounded_rectangle((x + w * .05, y + h * .07, x + w * .95, y + h * .90), h * .12, fill=(121 + t, 128 + t, 115 + t))
            p.d.line((x, y, x + w, y), fill=(84, 90, 80), width=3); p.d.line((x, y, x, y + h), fill=(84, 90, 80), width=3)
            p.d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=(60, 62, 58))
            p.d.ellipse((x + w / 2 - 4, y + h / 2 - 4, x + w / 2 + 4, y + h / 2 + 4), fill=(66, 68, 63))
    p.finish()
    p = P.Panel(a, "floor", 1.24, .936, 974, 1568, 190, (84, 88, 88))
    k = p.k
    for u in (.10, .52, .72, 1.14):
        p.d.rectangle((*p.p(u - .040, .936), *p.p(u + .040, 0)), fill=(110, 114, 113), outline=(56, 58, 58), width=3)
        for i in range(12):
            x, y = p.p(u, .04 + i * .078)
            p.d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=(48, 50, 50))
    for _ in range(190):
        x, y, t = rng.random() * 1.24 * k, rng.random() * .936 * k, rng.random() * 6.3
        ln, c0 = (.01 + .06 * rng.random()) * k, int(66 + 48 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c0, c0 + 2, c0), width=2)
    p.d.line((0, 1, 1.24 * k, 1), fill=(44, 46, 46), width=5)
    p.finish()
    p = P.Panel(a, "pfloor", .5, .45, 1122, 1420, 240, (40, 41, 43))
    k = p.k
    for i in range(9):
        for u, v in ((.03 + .055 * i, .015), (.015, .03 + .05 * i)):
            x, y = p.p(u, v)
            p.d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(92, 94, 94))
    for _ in range(60):
        x, y, t = rng.random() * .5 * k, rng.random() * .45 * k, rng.random() * 6.3
        ln, c0 = (.01 + .04 * rng.random()) * k, int(52 + 34 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c0, c0, c0), width=2)
    p.finish()
    p = Pan(a, "rack", .73, 1.53, 1246, 1420, 150, (112, 118, 106))
    for j in range(7):
        for i in range(2):
            u, v = .19 + .35 * i, .12 + .215 * j
            p.plate(u, v, .32, .19, ((44, 45, 46), (96, 102, 92), (30, 31, 32))[(i + j) % 3], (70, 74, 68))
            p.label(u, v + .06, .16); p.lamps(u + .08, v, .10, .05, 3, 2)
    a.knobs["rack"] = []
    p.finish()


def base(c, X=None, Y=None):
    c.rgb = CAMO.paint(c.X if X is None else X, c.Y if Y is None else Y, None)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .025), **k)


def dusty(c, y0, h, amount):
    d = np.clip((y0 - c.Y) / h, 0, 1)[..., None] * amount
    c.rgb = c.rgb * (1 - d) + np.array([104, 95, 74], np.float32) * d


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c)
    # black round the crew's glass
    t = (np.clip((1.24 - c.X) * 40, 0, 1) * np.clip((c.Y - 1.74) * 30, 0, 1) * np.clip((c.X - .50) * 30, 0, 1))[..., None]
    c.rgb = c.rgb * (1 - t) + np.array(BLACK, np.float32) * t
    for x in (.50, 2.05, 3.62, 5.05, 7.50, 9.35, 11.22, 13.48, 15.72, 17.42):
        c.ring(x)
    for i in range(25):
        x = 2.56 + .508 * i
        if all(abs(x - q) > .12 for q in (3.62, 5.05, 7.5, 9.35, 11.22, 13.48, 15.72)):
            c.ring(x, 45, .06)
    for y in (2.16, 1.30):
        c.line((2.1, y), (13.4, y), k=90, rivets=.05)
    c.line((2.1, .30), (11.2, .30), k=120, rivets=.05)
    c.line((13.5, 2.20), (17.3, 2.40), k=100, rivets=.05)
    rect(c, .60, 1.95, .12, .22, k=90, rivets=.04)
    c.poly(H.rect(H.DOORX, H.DOORY), r=.04, rivets=.05)
    c.poly(H.HATCH, r=.04, rivets=.05)
    c.poly([(.10, 1.32), (.28, 1.55), (.42, 1.40), (.42, 1.05), (.12, 1.05)], r=.04)          # the nose's equipment door
    for x0, x1, y0, y1 in ((2.12, 2.52, 1.62, 2.05), (2.15, 2.50, .55, .95), (3.70, 4.15, 1.45, 1.95), (3.75, 4.25, .55, .95), (6.6, 7.2, 1.45, 1.80), (7.0, 7.4, 2.20, 2.45), (9.0, 9.4, 1.40, 1.75), (11.4, 11.9, 1.50, 1.95), (12.3, 12.8, 1.75, 2.05), (14.4, 14.9, 2.1, 2.4), (16.0, 16.6, 2.2, 2.5)):
        rect(c, x0, x1, y0, y1, rivets=.045)
    for x, y in ((2.32, 1.30), (3.55, 1.05), (5.0, 1.75), (10.9, 1.2), (12.05, 1.35)):
        c.disc(x, y, .040, k=170)
    for v in (.45, .95):
        c.seam_v(v, 2.0, 11.2)
    top = (c.Y > 2.55) & (c.S > .62) & (c.S < 1.0) & (c.X > 2.4) & (c.X < 12.5)          # non-slip walkway
    c.rgb[top] = c.rgb[top] * .70
    c.smoke(6.55, 2.5, 5.2, .42, .62)
    c.smoke(6.7, 2.2, 3.6, .30, .30)
    dusty(c, .55, .7, .28)
    worn = (np.exp(-((c.X - 3.06) / .5) ** 4) * np.exp(-((c.Y - .52) / .18) ** 2))[..., None] * .26
    c.rgb = c.rgb * (1 - worn) + np.array([112, 110, 98], np.float32) * worn
    c.finish(1, .09)
    c = P.Canvas(a, "spon", H.SponSkin())
    base(c)
    for x in (4.95, 6.15, 7.35, 8.40, 9.45, 10.0):
        c.ring(x)
    for x in (5.55, 6.75, 7.9, 8.9):
        c.ring(x, 60, .06)
    c.line((4.7, .95), (10.0, .90), k=120, rivets=.05)
    c.line((4.8, .42), (9.6, .62), k=120, rivets=.05)
    rect(c, 6.35, 6.65, .55, .80, rivets=.045); rect(c, 7.45, 7.75, .55, .80, rivets=.045); rect(c, 9.1, 9.35, .68, .88, rivets=.04)
    dusty(c, .60, .5, .30)
    c.finish(2, .10)
    c = P.Canvas(a, "dog", Flat(1.90, 10.49, 2.42, 4.06))
    base(c)
    for x in (2.75, 3.55, 4.62, 5.80, 6.75, 7.75, 8.75, 9.55):
        c.line((x, 2.5), (x, 4.0), k=140, rivets=.05)
    c.line((2.3, 2.92), (10.1, 2.92), k=110, rivets=.05); c.line((5.8, 3.45), (9.7, 3.45), k=110, rivets=.05)
    rect(c, 5.95, 6.6, 3.02, 3.38, rivets=.05); rect(c, 6.9, 7.6, 3.02, 3.38, rivets=.05); rect(c, 7.9, 8.6, 3.05, 3.36, rivets=.05); rect(c, 2.9, 3.4, 2.72, 3.12, rivets=.05)
    c.smoke(6.7, 2.95, 3.4, .45, .55)
    c.finish(3, .09)
    c = P.Canvas(a, "nac", Flat(3.84, 6.59, 0, 1.625))
    base(c, c.X, c.Y + 1.6)
    for x in (4.42, 5.30, 6.02):
        c.line((x, .02), (x, 1.6), k=140, rivets=.05)
    c.line((3.9, .8125), (6.5, .8125), k=130, rivets=.05)
    rect(c, 4.55, 5.1, .95, 1.20, rivets=.05); rect(c, 5.45, 5.85, .45, .68, rivets=.05)
    c.smoke(6.05, .81, .6, 1.2, .55)
    c.finish(4, .09)
    c = P.Canvas(a, "fin", Flat(17.36, 20.02, 2.16, 4.73))
    base(c)
    for (x0, x1), y in (((17.6, 18.9), 2.95), ((17.95, 19.2), 3.45), ((18.3, 19.5), 3.95), ((18.65, 19.8), 4.4)):
        c.line((x0, y), (x1, y), k=140, rivets=.045)
    c.line((17.75, 2.7), (19.05, 4.5), k=120, rivets=.05); c.line((18.45, 2.7), (19.6, 4.5), k=120, rivets=.05)
    c.finish(5, .09)
    c = P.Canvas(a, "stab", Flat(18.76, 20.35, 0, 3.02))
    base(c, c.X, c.Y - 1)
    for y in (.6, 1.2, 1.8, 2.4, 2.9):
        c.line((18.95, y), (20.1, y), k=130, rivets=.05)
    c.line((19.6, .1), (19.65, 2.95), k=110, rivets=.05)
    c.finish(6, .09)
    c = P.Canvas(a, "head", Flat(18.66, 20.36, 4.38, 5.13))
    base(c)
    c.line((19.1, 4.45), (19.1, 5.05), k=140, rivets=.04); c.line((19.75, 4.45), (19.75, 5.05), k=140, rivets=.04)
    c.finish(7, .09)
    markings(a)


# name: atlas canvas, x span, y span
MARKS = {"cross": ("hull", (11.95, 12.63), (1.20, 1.88)), "fore": ("hull", (11.15, 11.85), (1.29, 1.79)), "aft": ("hull", (12.73, 13.43), (1.29, 1.79)), "heer": ("spon", (7.00, 8.50), (.56, .90)), "arrow": ("hull", (2.12, 2.54), (1.08, 1.50))}


def cross(im):
    """The iron cross in outline: white flanks, black arms."""
    d = 480
    im = im.resize((d, d), Image.BICUBIC)
    arm = lambda w0, w1, l0, l1: [(240 - w0, 240 - l0), (240 - w1, 240 - l1), (240 + w1, 240 - l1), (240 + w0, 240 - l0)]          # noqa: E731
    for arms, col in ((arm(40, 108, 40, 226), (198, 198, 190)), (arm(18, 76, 0, 228), (22, 23, 23))):
        for k in range(4):
            q = Image.new("L", im.size, 0)
            ImageDraw.Draw(q).polygon(arms, fill=255)
            im.paste(col, (0, 0), q.rotate(90 * k))
    return im


def markings(a):
    src = a.img.copy()
    skins = {"hull": H.POD, "spon": H.SponSkin()}
    tabs = {k: K.girth_table(v) for k, v in skins.items()}
    for nm, (rg, xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, rg=rg, xs=xs, ys=ys):
                x, y = xs[0] + (xs[1] - xs[0]) * t, ys[e]
                return a.px(rg, x, K.girth(tabs[rg], x, y, skins[rg].half(x, y)))
            txt = {"cross": "", "arrow": "", "heer": "HEER", "fore": CODE[0 if sd == "L" else 1], "aft": CODE[1 if sd == "L" else 0]}[nm]
            O.lettering(a, nm + sd, txt, (20, 21, 20) if nm != "heer" else (24, 25, 24), corner, src=src, side=sd, fit=(.96, .84))
            r = a.regions[nm + sd]
            bx = (r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])
            if nm == "cross":
                a.img.paste(cross(a.img.crop(bx)).resize((r["w"], r["h"]), Image.LANCZOS), bx[:2])
            elif nm == "arrow":
                im = a.img.crop(bx).resize((464, 464), Image.BICUBIC)
                d = ImageDraw.Draw(im)
                q = [(60, 400), (120, 440), (330, 190), (385, 240), (420, 50), (240, 105), (285, 148)]
                if sd == "L":          # towards the crew's window, whichever way round the side is
                    q = [(464 - x, y) for x, y in q]
                d.polygon(q, fill=(204, 92, 34))
                a.img.paste(im.resize((r["w"], r["h"]), Image.LANCZOS), bx[:2])
    d = ImageDraw.Draw(a.img)
    r = a.regions["flag"]
    h = r["h"] / 3
    for i, col in enumerate(((22, 22, 22), (168, 30, 26), (206, 158, 34))):
        d.rectangle((r["x"], r["y"] + h * i, r["x"] + r["w"], r["y"] + h * (i + 1)), fill=col)
    big = Image.new("RGB", (528, 352), (176, 34, 30))
    q = ImageDraw.Draw(big)
    q.rectangle((10, 10, 517, 341), outline=(222, 214, 206), width=8)
    for i, t in enumerate(("ACHTUNG", "NOTAUSSTIEG", "HIER ÖFFNEN")):
        q.text((264, 80 + 96 * i), t, fill=(226, 220, 212), font=font(62), anchor="mm")
    r = a.regions["warn"]
    a.img.paste(big.resize((r["w"], r["h"]), Image.LANCZOS), (r["x"], r["y"]))
    big = Image.new("RGB", (704, 400), (76, 80, 58))
    q = ImageDraw.Draw(big)
    q.rectangle((6, 6, 697, 393), outline=(40, 42, 34), width=10)
    q.text((185, 215), CODE[1][0], fill=(214, 212, 200), font=font(290), anchor="mm"); q.text((519, 215), CODE[1][1], fill=(214, 212, 200), font=font(290), anchor="mm"); q.text((352, 215), "x", fill=(196, 150, 60), font=font(120), anchor="mm")
    r = a.regions["board"]
    a.img.paste(big.resize((r["w"], r["h"]), Image.LANCZOS), (r["x"], r["y"]))


def unwrap_all(a, b):
    ht, st = K.girth_table(H.POD), K.girth_table(H.SponSkin())

    def hull(v):
        x, y, s = H.F.inv(v)
        return a.uv("hull", x, K.girth(ht, x, y, s))

    def spon(v):
        x, y, s = H.F.inv(v)
        return a.uv("spon", x, K.girth(st, x, y, abs(s)))
    lt = O.lerp_table(H.ENG)

    def nac(v):
        x, y, s = H.F.inv(v)
        cy, cs, _, _ = lt(min(max(x, H.ENG[0][0]), H.ENG[-1][0]))
        return a.uv("nac", x, .8125 * (1 + math.atan2(y - cy, abs(s) - cs) / math.pi))
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    fns = (("CH53_Dog", flat("dog")), ("CH53_Spon", spon), ("CH53_Nac", nac), ("CH53_Fin", flat("fin")), ("CH53_Head", flat("head")), ("CH53_Stab", lambda v: a.uv("stab", H.F.inv(v)[0], abs(v.x))), ("CH53_Hull", hull), ("CH53_Door", hull), ("CH53_Ramp", hull), ("CH53_Rear", hull), ("CH53_Spine", hull))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

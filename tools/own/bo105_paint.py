"""The Bo 105 PAH-1's paint: the Bundeswehr's bronze green and tar black, panel lines, iron cross, code and flag, and
the instrument panel after photos of a real PAH-1 cockpit."""
import math

import numpy as np
from PIL import Image, ImageDraw

import bo105_hull as H
import mil_lib as K
import own_lib as O
import paint as P
from uh1h_paint import gauge, horizon
from uh60_paint import Flat, Pan

PPM = 280.0
PANEL, DECK1, DECK2 = (.575, .650), (.330, .282), (.330, .480)
# the panel's outline from its lower port corner: a narrow column, the pilot's wing to starboard
OUTLINE = [(0, 0), (.360, 0), (.360, .225), (.575, .240), (.575, .620), (.540, .650), (.012, .650), (0, .638)]
INK, AMB, GRN, RED = (222, 222, 212), (214, 160, 40), (64, 170, 130), (196, 44, 34)
GREEN, BLACK = (84, 94, 68), (44, 46, 45)
CAMO = P.Camo(GREEN, BLACK, GREEN, 31, .85, .47)


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 1194, 690, 0, 0)
    a.region("boom", 0, 694, 1390, 330, 3.04, 0)
    a.region("cowl", 1198, 0, 296, 260, 2.265, 0)
    a.region("fin", 1198, 264, 386, 370, 7.27, 1.78)
    a.region("elev", 1498, 0, 100, 340, 6.955, .08, 240)
    a.region("plate", 1602, 0, 122, 190, 6.91, 1.56)
    a.region("spine", 1394, 694, 520, 40, 3.98, 1.88, 140)
    a.region("box", 1728, 0, 320, 170, 1.15, 0)
    a.region("sighth", 1728, 174, 210, 110, 1.29, 2.09)
    for i, sd in enumerate("LR"):
        a.region("cross" + sd, 1602 + 64 * i, 194, 60, 60, 0, 0)
        a.region("fore" + sd, 1602 + 124 * i, 288, 58, 40, 0, 0)
        a.region("aft" + sd, 1664 + 124 * i, 288, 58, 40, 0, 0)
    a.region("flag", 1852, 288, 60, 40, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live, a.live_sub = {}, {}


def base(c, X=None, Y=None):
    c.rgb = CAMO.paint(c.X if X is None else X, c.Y if Y is None else Y, None)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .02), **k)


def panels(a):
    """After photo PAH_Cockpit (Wikimedia Commons): sizes from the three-inch instruments."""
    face = (43, 38, 40)
    p = Pan(a, "pMain", *PANEL, 0, 1030, 1150, face)
    g = lambda u, v, r, labels, **k: gauge(p, u, v, r, labels, **{"col": INK, "size": .165, **k})          # noqa: E731
    # port strip: fire lamps, test buttons
    for u, t in ((.098, ""), (.250, "")):
        b = p._box(u, .622, .040, .020); p.d.rectangle(b, fill=(150, 34, 28), outline=(12, 12, 12), width=3)
    p.kn(.178, .620, .009, .008); p.text(.178, .640, "TEST IND LIGHTS", .0045); p.kn(.315, .620, .009, .008); p.text(.315, .640, "TEST FIRE WARN 2", .0045); p.kn(.040, .620, .009, .008)
    # mast moment, rotor and turbine speed, airspeed
    p.plate(.062, .520, .110, .150, (36, 33, 35)); g(.062, .540, .036, ["0", "20", "40", "60", "80", "100"], zero=180, span=270, minor=5, needle=.12, title="", unit="%", arcs=((0, .6, GRN), (.6, .8, AMB)))
    p.tog(.048, .048, .468, 1, False); p.kn(.092, .470, .008, .006); p.text(.028, .480, "CAL", .0045); p.text(.092, .486, "LIMIT", .0045); p.text(.070, .468, "MM", .008)
    g(.178, .530, .046, ["0", "20", "40", "60", "80", "100", "120"], zero=180, span=315, minor=5, kind="rpm", full=1.2, title="RPM", unit="%", arcs=((.79, .87, GRN),))
    g(.300, .530, .046, ["0", "20", "40", "60", "80", "100", "120", "140"], zero=0, span=330, minor=4, kind="airspeed", full=140, unit="KNOTS", arcs=((.14, .93, GRN), (.93, .95, RED)))
    # fuel quantity, horizon, torque
    p.plate(.062, .388, .092, .092, (24, 24, 25)); g(.062, .388, .038, ["0", "1", "2", "3", "4", "5"], zero=215, span=290, minor=5, kind="fuel", full=1.1, title="FUEL", unit="KG x100", arcs=((0, .10, RED),))
    horizon(p, .185, .400, .050)
    g(.300, .405, .044, ["0", "20", "40", "60", "80", "100", "110"], zero=180, span=300, minor=5, kind="torque", full=1.1, title="TORQUE", unit="%", arcs=((0, .78, GRN), (.78, .91, AMB)))
    # gas generators, turbine temperature
    PC = [str(i * 10) for i in range(11)]
    for u, t in ((.120, "ENG 1"), (.205, "ENG 2")):
        p.text(u, .325, t, .0055)
        g(u, .285, .033, PC, zero=0, span=300, minor=2, needle=.62, size=.155, unit="N1 %", arcs=((.62, .97, GRN), (.97, 1, AMB)))
        g(u, .198, .033, ["1", "2", "3", "4", "5", "6", "7", "8", "9"], zero=215, span=270, minor=2, needle=.55, size=.18, unit="TOT C x100", arcs=((.3, .78, GRN), (.78, .9, AMB)))
    p.plate(.165, .150, .080, .014, (24, 24, 25), screws=False); p.text(.165, .150, "TOT DIFF C", .006)
    for u, v, t in ((.044, .195, "XMSN OIL"), (.044, .115, "OIL PRESS 1"), (.122, .112, "OIL TEMP 1"), (.200, .112, "FUEL PRESS 1"), (.060, .042, "OIL PRESS 2"), (.138, .040, "OIL TEMP 2"), (.215, .040, "FUEL PRESS 2")):
        g(u, v, .025, ["0", "", "5", "", "10"], zero=215, span=290, minor=3, needle=.55, size=.26, arcs=((.25, .75, GRN), (.75, .88, AMB))); p.text(u, v + .034, t, .0042)
    # the caution panel
    p.plate(.304, .235, .100, .215, (30, 27, 29))
    CAU = [["OIL 1", "XMSN OIL", "OIL 2"], ["CHIP 1", "XMSN CHIP", "CHIP 2"], ["FUEL P 1", "HYD 1", "FUEL P 2"], ["GEN 1", "HYD 2", "GEN 2"], ["FF 1", "BAT TEMP", "FF 2"], ["INV 1", "FUEL LOW", "INV 2"], ["DOOR", "DOPPLER", "SAS"], ["HOT", "ARMED", "SIGHT"], ["VHF-FM 1", "PITOT HTR", "HEAT ON"], ["LDG LT", "VHF-FM 2", ""]]
    for j, row in enumerate(CAU):
        for i, t in enumerate(row):
            b = p._box(.273 + .031 * i, .330 - .0208 * j, .029, .017); p.d.rectangle(b, fill=(24, 22, 23), outline=(84, 78, 80), width=1); p.text(.273 + .031 * i, .330 - .0208 * j, t, .0036, (128, 122, 122))
    p.plate(.306, .072, .088, .088, (24, 24, 25)); g(.306, .072, .035, ["12", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11"], zero=0, span=360, minor=5, needle=.82, needles=2, kind="clock", full=60)
    p.kn(.318, .018, .008, .014)
    # the pilot's wing
    p.plate(.470, .628, .062, .018, (26, 24, 25), screws=False); p.text(.470, .628, "86 + 87", .0085)
    p.plate(.418, .530, .096, .098, (34, 31, 33)); horizon(p, .418, .532, .036)
    p.plate(.520, .530, .098, .098, (24, 23, 24)); g(.520, .530, .040, ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"], zero=0, span=360, minor=6, kind="heading", full=360); p.kn(.478, .488, .010, .018)
    p.plate(.418, .405, .096, .108, (26, 25, 26)); p.d.rectangle(p._box(.418, .412, .066, .070), fill=(16, 17, 17), outline=(70, 70, 68), width=3)
    x, y = p.p(.418, .412)
    p.d.line((x - 34, y, x + 34, y), fill=INK, width=2); p.d.line((x, y - 36, x, y + 36), fill=INK, width=2); p.text(.418, .438, "DRIFT", .0045); p.kn(.392, .362, .010, .016); p.kn(.448, .362, .008, .014)
    p.plate(.520, .405, .098, .100, (24, 23, 24)); g(.520, .405, .041, [str(i) for i in range(10)], zero=0, span=360, minor=5, title="ALT", unit="100 FT", kind="altitude", full=1000)
    p.plate(.418, .288, .092, .092, (58, 52, 52), screws=False)
    for j in range(13):
        p.d.line((*p.p(.380, .325 - .006 * j), *p.p(.396 + .010 * (j % 3), .325 - .006 * j)), fill=(176, 170, 166), width=2); p.d.line((*p.p(.424, .325 - .006 * j), *p.p(.452, .325 - .006 * j)), fill=(176, 170, 166), width=2)
    p.plate(.520, .290, .098, .094, (36, 33, 35)); g(.520, .290, .038, ["3", "2", "1", "0", "1", "2", "3"], zero=100, span=340, minor=5, kind="vsi", full=3000, unit="1000 FPM")
    p.finish()

    blk = (30, 29, 31)
    p = Pan(a, "pDeck1", *DECK1, 670, 1030, 1000, blk)
    p.plate(.080, .110, .150, .200, (27, 26, 28)); p.plate(.246, .140, .164, .262, (27, 26, 28))
    p.tog(.110, .110, .255, 1, False); p.text(.140, .244, "WEAPON OFF", .0045)
    for i, (u, v) in enumerate(((.030, .165), (.070, .180), (.110, .165), (.035, .120), (.065, .125), (.095, .130), (.125, .125), (.030, .080))):
        p.tog(u, u, v, 1, False); p.text(u, v - .013, ("SAS 1", "SAS 2", "TEST", "AUTO", "HOLD", "MODE", "ALT", "ILLUM")[i], .0042)
    for u in (.045, .088, .130):
        p.kn(u, .040, .017, .018)
    for i in range(5):
        u, v = .188 + .027 * i, .226 - .012 * (i % 2)
        p.plate(u, v, .019, .032, (196, 156, 30), screws=False)
        for j in range(3):
            p.d.line((*p.p(u - .009, v - .013 + j * .010), *p.p(u + .009, v - .005 + j * .010)), fill=(20, 20, 20), width=5)
    for u, v, t in ((.200, .170, "BATTERY"), (.235, .170, "EXT PWR"), (.180, .095, "PUMP"), (.205, .095, "PUMP"), (.230, .095, "XFER"), (.255, .095, "ANTI ICE"), (.285, .100, "INV"), (.200, .045, "NAV"), (.240, .045, "STROBE"), (.285, .045, "HOT")):
        p.tog(u, u, v, 1, False); p.text(u, v - .014, t, .0042)
    p.finish()
    p = Pan(a, "pDeck2", *DECK2, 1004, 1030, 800, blk)
    p.plate(.165, .375, .310, .190, (24, 24, 26)); p.d.rectangle(p._box(.165, .450, .230, .022), fill=(44, 20, 16), outline=(10, 10, 10), width=2)
    p.keys(.228, .358, .150, .100, 4, 4, (18, 18, 20), INK)
    p.kn(.070, .395, .016, .020); p.kn(.070, .330, .016, .020); p.kn(.040, .435, .009, .014); p.text(.070, .420, "DISPLAY", .005); p.text(.070, .355, "MODE", .005)
    for y0, t in ((.232, "COMM 1"), (.150, "COMM 2"), (.062, "ICS")):
        p.plate(.165, y0, .310, .076, (26, 26, 28)); p.text(.165, y0 + .028, t, .0055)
        for i in range(4):
            p.kn(.055 + .073 * i, y0 - .004, .011, .018)
    p.finish()

    rng = np.random.default_rng(4)
    p = P.Panel(a, "quilt", .6, .6, 1272, 1030, 350, (96, 98, 96))
    k = p.k
    for i in range(3):
        for j in range(3):
            x, y, s = i * .2 * k, j * .2 * k, .2 * k
            t = int(5 * rng.random())
            p.d.rectangle((x, y, x + s, y + s), fill=(90 + t, 92 + t, 90 + t))
            p.d.rounded_rectangle((x + s * .07, y + s * .07, x + s * .90, y + s * .88), s * .12, fill=(100 + t, 102 + t, 99 + t))
            p.d.line((x, y, x + s, y), fill=(60, 62, 60), width=4); p.d.line((x, y, x, y + s), fill=(60, 62, 60), width=4)
            p.d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(140, 140, 136), outline=(46, 46, 44))
    p.finish()
    # floor: grey anti-slip sheet with scuffs and rivets
    p = P.Panel(a, "floor", .6, .6, 1272, 1244, 350, (112, 116, 118))
    k = p.k
    for i in range(34):
        for j in range(34):
            x, y = (i + .5 * (j % 2)) * .6 * k / 34, (j + .5) * .6 * k / 34
            p.d.line((x - 4, y - 3, x + 4, y + 3), fill=(130, 134, 136), width=2)
    for _ in range(90):
        x, y = rng.random() * .6 * k, rng.random() * .6 * k
        t, ln, c = rng.random() * 6.3, (.01 + .05 * rng.random()) * k, int(76 + 40 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c, c, c), width=2)
    p.finish()


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c)
    # the nose round the glass is black, against reflections
    nose = np.clip((.90 - c.X + (c.Y - 1.1) * .25) * 30, 0, 1) * np.clip((c.Y - .56) * 14, 0, 1)
    top = np.clip((1.16 - c.X) * 40, 0, 1) * np.clip((c.Y - 1.75) * 30, 0, 1)
    t = np.maximum(nose, top)[..., None]
    c.rgb = c.rgb * (1 - t) + np.array(BLACK, np.float32) * t
    for x in (.895, 2.170, 3.665):
        c.ring(x)
    for x in (2.60, 3.06):
        c.ring(x, 60, .05)
    c.poly(H.DOOR, r=.03, k=170, rivets=.040)
    c.poly(H.SDOOR, r=.03, k=170, rivets=.040)
    c.line((.90, .56), (3.66, .56), k=130, rivets=.04)
    c.line((2.17, 1.955), (3.66, 1.93), k=130, rivets=.04)
    rect(c, 2.24, 2.58, .84, 1.42, rivets=.035)
    rect(c, 3.09, 3.40, 1.02, 1.50, rivets=.035)
    rect(c, 2.66, 3.02, 1.60, 1.90, rivets=.035)
    rect(c, 2.24, 2.60, 1.60, 1.90, rivets=.035)
    rect(c, 1.60, 2.10, .60, .72, rivets=.03)
    c.disc(2.75, .905, .085, k=90)
    c.seam_v(.34, .7, 3.6)
    for x in (.30, .60):
        c.ring(x, 40, 0)
    rect(c, .28, .62, .60, .73, rivets=.03)
    c.smoke(3.25, 1.9, .9, .35, .20)
    dust = np.clip((.74 - c.Y) / .36, 0, 1)[..., None] * .22
    c.rgb = c.rgb * (1 - dust) + np.array([96, 88, 70], np.float32) * dust
    worn = (np.exp(-((c.X - 1.24) / .26) ** 4) * np.exp(-((c.Y - .765) / .030) ** 2))[..., None] * .22
    worn += (np.exp(-((c.X - 1.83) / .28) ** 4) * np.exp(-((c.Y - .765) / .030) ** 2))[..., None] * .22
    c.rgb = c.rgb * (1 - worn) + np.array([112, 112, 104], np.float32) * worn
    c.finish(1, .09)

    c = P.Canvas(a, "boom", H.BOOM)
    base(c)
    for x in (4.585, 6.90, 7.32):
        c.ring(x, 170, .045)
    for x in (3.665, 5.35, 6.15):
        c.ring(x, 70, .05)
    for y0, y1 in ((1.90, 1.93), (1.66, 1.78)):
        c.line((4.60, y0), (7.30, y1), k=90, rivets=.05)
    rect(c, 3.70, 4.05, 1.66, 1.88, rivets=.035)
    rect(c, 4.72, 4.98, 1.68, 1.83, rivets=.03)
    c.smoke(3.55, 2.02, 2.8, .30, .50, up=-.02)
    c.finish(2, .09)

    c = P.Canvas(a, "cowl", H.COWL)
    base(c)
    for x in (2.68, 3.02):
        c.ring(x, 160, .045)
    c.line((2.30, 2.12), (3.28, 2.12), k=140, rivets=.04)
    m = (c.X > 2.36) & (c.X < 2.64) & (c.Y > 2.19) & (c.Y < 2.36)
    grid = ((c.X * 90) % 1 < .3) | ((c.Y * 90) % 1 < .3)
    c.rgb[m] = np.where(grid[m][:, None], np.array([52, 56, 50], np.float32), np.array([14, 14, 13], np.float32))
    rect(c, 2.35, 2.65, 2.18, 2.37, k=170)
    c.smoke(3.08, 2.16, .5, .20, .55)
    c.finish(3, .09)

    c = P.Canvas(a, "fin", Flat(7.27, 8.65, 1.78, 1.78 + 370 / PPM))
    base(c)
    for (x0, x1), y in (((7.44, 8.20), 2.24), ((7.72, 8.33), 2.50), ((7.98, 8.47), 2.74), ((8.15, 8.55), 2.90)):
        c.line((x0, y), (x1, y), k=130, rivets=.04)
    c.line((7.96, 2.24), (8.44, 2.90), k=130, rivets=.04)
    c.line((7.60, 2.24), (8.24, 2.90), k=90, rivets=.04)
    c.finish(4, .09)
    for nm, fl, seams in (("elev", Flat(6.955, 7.36, .08, 1.48), (((6.98, .45), (7.28, .45)), ((6.98, .85), (7.28, .85)), ((7.19, .1), (7.19, 1.25)))), ("plate", Flat(6.91, 7.34, 1.56, 2.235), (((6.95, 1.905), (7.31, 1.905)),)),
                          ("spine", Flat(3.98, 7.69, 1.88, 2.16), tuple(((x, 1.9), (x, 2.15)) for x in (4.6, 5.35, 6.15, 6.9))), ("sighth", Flat(1.29, 2.03, 2.09, 2.47), ())):
        c = P.Canvas(a, nm, fl)
        base(c, c.X + (.9 if nm == "plate" else 0))
        for p0, p1 in seams:
            c.line(p0, p1, k=130, rivets=.035)
        c.finish(5, .09)
    c = P.Canvas(a, "box", Flat(1.15, 2.29, 0, .607))
    base(c, c.X, c.Y + 1.9)
    c.line((1.60, 0), (1.60, .55), k=130, rivets=.04)
    c.line((1.18, .30), (2.28, .30), k=90, rivets=.04)
    c.finish(6, .09)
    markings(a)


MARKS = {"cross": ((5.485, 5.700), (0, .214)), "fore": ((5.235, 5.440), (0, .14)), "aft": ((5.745, 5.950), (0, .14))}


def mark_y(nm, x):
    return (1.692 if nm == "cross" else 1.728) + (x - 5.59) * .040


def markings(a):
    tab = K.girth_table(H.BOOM)
    src = a.img.copy()
    for sd in "LR":
        for nm in MARKS:
            (x0, x1), ys = MARKS[nm]

            def corner(t, e, nm=nm, ys=ys, x0=x0, x1=x1):
                x = x0 + (x1 - x0) * t
                y = mark_y(nm, x) + ys[e]
                return a.px("boom", x, K.girth(tab, x, y, H.BOOM.half(x, y)))
            O.lettering(a, nm + sd, "" if nm == "cross" else "86" if (nm == "fore") == (sd == "L") else "87", (20, 21, 20), corner, src=src, side=sd)
        r = a.regions["cross" + sd]
        im = a.img.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])).resize((480, 480), Image.BICUBIC)
        d = ImageDraw.Draw(im)
        for k in range(4):          # the iron cross's flared arms: white edges down the flanks, black inside
            arm = lambda w0, w1, l0, l1: [(240 - w0, 240 - l0), (240 - w1, 240 - l1), (240 + w1, 240 - l1), (240 + w0, 240 - l0)]          # noqa: E731
            q = Image.new("L", im.size, 0)
            ImageDraw.Draw(q).polygon(arm(40, 108, 40, 226), fill=255)
            im.paste((198, 198, 190), (0, 0), q.rotate(90 * k))
        for k in range(4):
            q = Image.new("L", im.size, 0)
            ImageDraw.Draw(q).polygon(arm(18, 76, 0, 228), fill=255)
            im.paste((22, 23, 23), (0, 0), q.rotate(90 * k))
        del d
        a.img.paste(im.resize((r["w"], r["h"]), Image.LANCZOS), (r["x"], r["y"]))
    r = a.regions["flag"]
    d = ImageDraw.Draw(a.img)
    h = r["h"] / 3
    for i, col in enumerate(((22, 22, 22), (168, 30, 26), (206, 158, 34))):
        d.rectangle((r["x"], r["y"] + h * i, r["x"] + r["w"], r["y"] + h * (i + 1)), fill=col)


def unwrap_all(a, b):
    tabs = {n: K.girth_table(l) for n, l in (("hull", H.POD), ("boom", H.BOOM), ("cowl", H.COWL))}

    def lofted(n):
        def f(v):
            x, y, s = H.F.inv(v)
            return a.uv(n, x, K.girth(tabs[n], x, y, s))
        return f
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    plan = lambda rg: (lambda v: a.uv(rg, H.F.inv(v)[0], abs(v.x)))          # noqa: E731
    fns = (("BO105_Hull", lofted("hull")), ("BO105_Door", lofted("hull")), ("BO105_Boom", lofted("boom")), ("BO105_Cowl", lofted("cowl")), ("BO105_Fin", flat("fin")), ("BO105_Elev", plan("elev")), ("BO105_Plate", flat("plate")), ("BO105_Spine", flat("spine")), ("BO105_AirBox", plan("box")), ("BO105_Sight", flat("sighth")))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

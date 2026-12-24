"""The Little Bird's paint: the 160th's black, worn and dusty, low-visibility grey lettering, panel lines off
the drawing and photos; and the instrument panel laid out like an MD 500E's, with the gunship's sensor screen."""
import numpy as np

import ah6j_hull as H
import mil_lib as K
import own_lib as O
import paint as P
import uh60_paint as UP
from uh1h_paint import gauge, horizon
from uh60_paint import Flat, Pan

PPM = 232.0
PANEL, CON = (.560, .350), (.270, .470)
BLACK = (43, 44, 45)
INK = (212, 214, 206)
GRN, RED, YEL = (64, 170, 84), (196, 44, 32), (206, 176, 52)


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 916, 640, -.02, 0)
    a.region("boom", 920, 0, 1100, 300, 2.29, 0)
    a.region("dog", 920, 304, 422, 200, 1.79, 0)
    a.region("fin", 1346, 304, 222, 400, 6.58, .90)
    a.region("stab", 1572, 304, 100, 204, 7.17, 0)
    a.region("plate", 1676, 304, 100, 86, 7.20, 2.38)
    a.region("ear", 1780, 304, 60, 82, 2.08, 1.98)
    for i, sd in enumerate("LR"):
        a.region("army" + sd, 920, 508 + 32 * i, 320, 30, 0, 0)
        a.region("num" + sd, 920, 574 + 44 * i, 200, 42, 0, 0)
        a.region("code" + sd, 1130 + 70 * i, 574, 66, 28, 0, 0)
    a.region("nose", 1270, 574, 66, 32, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live, a.live_con = {}, {}
    a.screens = []


def panels(a):
    p = Pan(a, "pMain", *PANEL, 0, 1116, 1200, (33, 34, 36))
    g = lambda u, v, r, labels, **k: gauge(p, u, v, r, labels, **{"col": INK, **k})          # noqa: E731
    # flight instruments: two rows of three on the left
    c, y1, y2, R = (.056, .140, .224), .252, .164, .0345
    g(c[0], y1, R, ["0", "", "40", "", "80", "", "120", "", "160"], zero=20, span=300, minor=2, kind="airspeed", full=160, title="KNOTS", unit="AIRSPEED", size=.19, arcs=((0, .94, GRN), (.945, .96, RED)))
    horizon(p, c[1], y1, .0375)
    g(c[2], y1, R, [str(i) for i in range(10)], zero=0, span=360, minor=5, kind="altitude", full=1000, title="ALT", unit="100 FT")
    g(c[0], y2, R, ["0", "", "40", "", "80", "", "120"], zero=215, span=290, minor=4, kind="torque", full=1.2, title="TORQUE", unit="PSI", size=.20, arcs=((0, .70, GRN), (.70, .83, YEL), (.835, .85, RED)))
    g(c[1], y2, R, ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"], zero=0, span=360, minor=3, kind="heading", full=360, size=.20)
    g(c[2], y2, R, ["2", "1", ".5", "0", ".5", "1", "2"], zero=100, span=340, minor=5, kind="vsi", full=2000, title="VERT SPEED", unit="1000 FT/MIN", size=.20)
    # engine: a column of small ones, the double tachometer
    s = dict(minor=4, size=.24)
    g(.292, .282, .0205, ["0", "50", "100", "150"], needle=.52, title="OIL", unit="C", arcs=((.1, .72, GRN), (.72, .74, RED)), **s)
    g(.292, .231, .0205, ["0", "50", "100", "150"], needle=.66, title="OIL", unit="PSI", arcs=((.6, .87, GRN),), **s)
    g(.292, .180, .0205, ["0", "2", "4", "6", "8", "10"], needle=.60, title="TOT", unit="C X100", arcs=((.2, .72, GRN), (.72, .8, YEL), (.81, .83, RED)), **s)
    g(.292, .129, .0205, ["0", "1", "2", "3", "4"], kind="fuel", full=1.0, title="FUEL", unit="LB X100", arcs=((0, .10, RED),), **s)
    g(.224, .076, R, ["0", "", "40", "", "80", "", "120"], zero=215, span=290, minor=4, kind="rpm", full=1.2, title="NR  N2", unit="% RPM", size=.20, arcs=((.80, .87, GRN), (.875, .89, RED)))
    g(.140, .076, R, ["0", "1", "2", "3", "4", "5", "10", "15"], zero=0, span=315, minor=4, needle=None, kind="radalt", full=1500, title="RADAR", unit="ALT X100", size=.19)
    g(.056, .076, .0290, ["12", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11"], zero=0, span=360, minor=5, kind="clock", full=60, size=.18)
    g(.292, .078, .0205, ["0", "50", "100"], needle=.88, title="N1", minor=5, size=.26)
    # the sensor screen with its keys
    p.plate(.440, .200, .222, .196, (24, 25, 27))
    p.d.rectangle(p._box(.440, .204, .158, .130), fill=(6, 9, 8))
    a.screens.append((.440, .204, .152, .124, "tsd"))
    p.keys(.440, .127, .150, .013, 7, 1, (54, 56, 58))
    for sg in (-1, 1):
        p.keys(.440 + sg * .092, .204, .013, .118, 1, 6, (54, 56, 58))
    p.kn(.348, .112, .006, .009); p.kn(.532, .112, .006, .009)
    p.text(.440, .290, "FLIR", .0060)
    # radio, transponder and stores counter under it
    p.plate(.408, .072, .104, .062, (30, 31, 33)); p.screen(.392, .086, .056, .018, (14, 40, 26), 1); p.kn(.442, .086, .007, .012); p.keys(.400, .058, .080, .020, 5, 2, (58, 60, 61))
    p.plate(.504, .072, .080, .062, (30, 31, 33)); p.screen(.494, .086, .040, .016, (46, 18, 10), 0); p.text(.494, .086, "3000", .010, (232, 96, 40)); p.kn(.530, .086, .006, .010); p.tog(.482, .526, .058, 3, False); p.text(.504, .044, "GUN  RKT  ARM", .0040)
    # caution lights in a strip under the hood
    names = ("ENG OUT", "ROTOR", "XMSN", "XMSN P", "ENG CHIP", "M/R CHIP", "T/R CHIP", "FUEL LOW", "FUEL FLT", "GEN OUT", "BATT", "PITOT")
    for i, t in enumerate(names):
        u = .040 + .0263 * i
        b = p._box(u, .319, .0235, .0155)
        p.d.rectangle(b, fill=(64, 20, 14) if i < 3 else (70, 56, 18), outline=(120, 122, 118), width=2)
        p.text(u, .319, t, .0030, (196, 180, 150))
    p.kn(.376, .319, .007, .009); p.tog(.404, .448, .319, 3, False); p.kn(.480, .319, .006, .010); p.kn(.512, .319, .006, .010); p.text(.420, .334, "PITOT HT  CAUT  TEST", .0036)
    # foot: circuit switches
    p.tog(.030, .118, .026, 6, False)
    for i, t in enumerate(("BAT", "GEN", "INV", "BLR", "POS", "ACL")):
        p.text(.030 + .0176 * i, .010, t, .0038)
    p.kn(.150, .024, .007, .012); p.kn(.176, .024, .007, .012); p.kn(.292, .036, .006, .010); p.kn(.322, .036, .006, .010)
    for u, v in ((.012, .012), (.012, .175), (.012, .300), (.548, .012), (.548, .30), (.262, .012), (.262, .300), (.330, .300), (.330, .012)):
        x, y = p.p(u, v)
        p.d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(80, 80, 78), outline=(12, 12, 12), width=2)
    p.finish()

    # the console below: arming panel, two radios, navigation, intercom
    p = Pan(a, "pCon", *CON, 676, 1116, 1100, (30, 31, 33))
    m = CON[0] / 2
    p.plate(m, .428, .250, .070, (36, 37, 39)); p.guard(.040, .428); p.tog(.082, .196, .432, 5, False); p.kn(.236, .430, .009, .014)
    for i, t in enumerate(("L GUN", "R GUN", "L POD", "R POD", "JETT")):
        p.text(.082 + .0285 * i, .453, t, .0044)
    p.text(.040, .458, "MASTER ARM", .0042, YEL)
    for y, t, f in ((.350, "UHF", "251.850"), (.268, "VHF FM", "38.500")):
        p.plate(m, y, .250, .072, (34, 35, 37)); p.screen(.110, y + .012, .100, .024, (16, 34, 20), 0); p.text(.110, y + .012, f, .014, (120, 220, 120))
        p.kn(.030, y + .012, .010, .016); p.kn(.200, y + .012, .009, .016); p.kn(.240, y + .012, .009, .016); p.keys(.110, y - .020, .120, .018, 7, 1, (60, 62, 62)); p.kn(.030, y - .020, .006, .010); p.text(.215, y - .020, t, .0056)
    p.plate(m, .160, .250, .124, (34, 35, 37)); p.screen(.090, .188, .120, .050, (20, 40, 26), 4); p.keys(.205, .172, .078, .084, 4, 5, (66, 68, 66)); p.keys(.090, .134, .120, .026, 5, 1, (60, 62, 62)); p.text(.090, .112, "GPS NAV", .0054)
    p.plate(m, .050, .250, .076, (34, 35, 37))
    for i, t in enumerate(("1", "2", "3", "4", "ICS", "VOL")):
        p.kn(.034 + .040 * i, .064, .0095, .015); p.text(.034 + .040 * i, .084, t, .0046)
    p.tog(.034, .194, .030, 5, False); p.kn(.234, .030, .010, .016)
    p.finish()

    rng = np.random.default_rng(6)
    # cabin lining: black quilted blanket, snaps at its corners
    p = P.Panel(a, "quilt", .6, .6, 980, 1116, 350, (50, 51, 52))
    k = p.k
    for i in range(4):
        for j in range(4):
            x, y, s = i * .15 * k, j * .15 * k, .15 * k
            t = int(4 * rng.random())
            p.d.rounded_rectangle((x + s * .05, y + s * .05, x + s * .94, y + s * .93), s * .14, fill=(55 + t, 56 + t, 57 + t))
            p.d.line((x, y, x + s, y), fill=(34, 35, 36), width=3); p.d.line((x, y, x, y + s), fill=(34, 35, 36), width=3)
            p.d.ellipse((x - 5, y - 5, x + 5, y + 5), fill=(112, 112, 108), outline=(26, 26, 26))
    p.finish()
    # floor: black grit over honeycomb board, worn to the metal along the walkways
    p = P.Panel(a, "floor", .6, .6, 1196, 1116, 350, (44, 45, 45))
    k = p.k
    for _ in range(1500):
        x, y, c = rng.random() * .6 * k, rng.random() * .6 * k, int(32 + 34 * rng.random())
        p.d.rectangle((x, y, x + 2, y + 2), fill=(c, c, c))
    for i in range(4):
        for j in range(4):
            x, y = (.075 + .15 * i) * k, (.075 + .15 * j) * k
            p.d.ellipse((x - 6, y - 6, x + 6, y + 6), fill=(84, 84, 80), outline=(22, 22, 22))
    for _ in range(60):
        x, y = rng.random() * .6 * k, rng.random() * .6 * k
        t, ln, c = rng.random() * 6.3, (.01 + .05 * rng.random()) * k, int(60 + 40 * rng.random())
        p.d.line((x, y, x + np.cos(t) * ln, y + np.sin(t) * ln), fill=(c, c, c - 4), width=2)
    p.finish()


def base(c, seed=0):
    rng = np.random.default_rng(31 + seed)
    h, w = c.X.shape
    low = rng.normal(0, 1, (h // 40 + 2, w // 40 + 2))
    yy, xx = np.meshgrid(np.linspace(0, low.shape[0] - 1.001, h), np.linspace(0, low.shape[1] - 1.001, w), indexing="ij")
    i, j, fy, fx = yy.astype(int), xx.astype(int), yy % 1, xx % 1
    n = low[i, j] * (1 - fy) * (1 - fx) + low[i + 1, j] * fy * (1 - fx) + low[i, j + 1] * (1 - fy) * fx + low[i + 1, j + 1] * fy * fx
    c.rgb = np.array(BLACK, np.float32) + np.clip(n, -2, 2)[..., None].astype(np.float32) * 2.2


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .02), **k)


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c)
    for x in (.475, 1.045):
        c.ring(x, 190, .030)
    c.ring(2.430, 170, .034)
    c.ring(2.840, 150, .040)
    c.poly(H.FDOOR, r=.05, k=190, rivets=.035)
    c.poly(H.RDOOR, r=.07, k=190, rivets=.035)
    # the slanted frame between the doors, sills, floor line, the engine doors' edges
    c.line((1.185, .800), (1.455, 1.280), (1.580, 1.640), (1.745, 2.120), k=150, rivets=.035)
    c.line((.480, .720), (2.420, .690), k=160, rivets=.034)
    c.line((2.430, .775), (2.840, .790), k=170, rivets=.03)
    c.line((2.840, .505), (2.840, 1.76), k=190, rivets=.034)
    c.line((2.86, .770), (3.86, .960), k=130, rivets=.05)
    c.line((2.44, 1.300), (2.83, 1.290), k=130, rivets=.04)
    rect(c, 2.49, 2.64, .90, 1.05, rivets=.03)
    rect(c, 2.96, 3.24, 1.12, 1.40, rivets=.04, r=.04)
    rect(c, 1.24, 1.44, .52, .68, rivets=.03)
    rect(c, 1.95, 2.25, .50, .66, rivets=.035)
    c.disc(2.565, 1.560, .070, k=130)
    c.seam_v(.05, 1.75, 3.8)
    dust = np.clip((.86 - c.Y) / .42, 0, 1)[..., None] * .20
    c.rgb = c.rgb * (1 - dust) + np.array([104, 96, 80], np.float32) * dust
    # sills worn by boots, soot round the pipe, anti-glare matt black where the glass starts
    worn = (np.exp(-((c.X - 1.86) / .40) ** 4) * np.exp(-((c.Y - .745) / .030) ** 2))[..., None] * .30
    worn += (np.exp(-((c.X - .86) / .24) ** 4) * np.exp(-((c.Y - .850) / .040) ** 2))[..., None] * .24
    c.rgb = c.rgb * (1 - worn) + np.array([112, 112, 108], np.float32) * worn
    soot = np.clip((c.X - 3.45) / .45, 0, 1)[..., None] ** 2 * .5
    c.rgb = c.rgb * (1 - soot) + np.array([26, 25, 24], np.float32) * soot
    c.finish(1, .10)
    c = P.Canvas(a, "boom", H.BOOM)
    base(c, 1)
    for x in (4.05, 4.62):
        c.ring(x, 180, .030)
    for x in (5.55, 6.55):
        c.ring(x, 110, .05)
    c.line((3.0, 1.66), (4.04, 1.66), k=130, rivets=.035)
    rect(c, 3.62, 3.86, 1.72, 1.88, rivets=.03)
    rect(c, 4.16, 4.44, 1.62, 1.78, rivets=.035)
    c.line((4.10, 1.33), (4.58, 1.60), k=120, rivets=.035)
    c.smoke(4.0, 1.2, 1.3, .30, .35, up=.25)
    c.finish(2, .09)
    c = P.Canvas(a, "dog", H.DOG)
    base(c, 2)
    c.ring(2.66, 180, .032); c.ring(3.22, 170, .032)
    rect(c, 2.80, 3.06, 2.08, 2.28, rivets=0, r=.03)
    rect(c, 2.30, 2.58, 2.00, 2.14, rivets=.03)
    c.line((1.86, 2.04), (3.55, 2.00), k=150, rivets=.034)
    c.finish(3, .09)
    c = P.Canvas(a, "fin", Flat(6.58, 6.58 + 222 / PPM, .90, .90 + 400 / PPM))
    base(c, 3)
    c.line((7.00, 1.66), (7.42, 2.50), k=170, rivets=.035)
    c.line((6.93, 2.03), (7.25, 2.03), k=110, rivets=.035)
    c.line((7.09, 2.30), (7.38, 2.30), k=110, rivets=.035)
    c.line((6.84, 1.20), (7.08, 1.20), k=120, rivets=.035)
    c.finish(4, .09)
    for nm, fl, seams in (("stab", Flat(7.17, 7.17 + 100 / PPM, 0, 204 / PPM), (((7.24, .28), (7.54, .28)), ((7.24, .56), (7.54, .56)), ((7.46, .05), (7.46, .80)))), ("plate", Flat(7.20, 7.20 + 100 / PPM, 2.38, 2.38 + 86 / PPM), (((7.25, 2.56), (7.53, 2.56)),)), ("ear", Flat(2.08, 2.08 + 60 / PPM, 1.98, 1.98 + 82 / PPM), ())):
        c = P.Canvas(a, nm, fl)
        base(c, 4)
        for p0, p1 in seams:
            c.line(p0, p1, k=130, rivets=.035)
        c.finish(5, .09)
    markings(a)


GREY = (118, 121, 122)
MARKS = {"army": ("U.S. ARMY", (4.86, 6.10), (0, .108)), "num": ("25364", (2.02, 2.68), (2.095, 2.235)), "code": ("364", (7.02, 7.24), (2.10, 2.19)), "nose": ("364", (-.095, .095), (1.180, 1.262))}


def mark_y(nm, x):
    return 1.641 - (x - 4.86) * .071 if nm == "army" else 0


def markings(a):
    tabs = {"army": ("boom", H.BOOM, K.girth_table(H.BOOM)), "num": ("dog", H.DOG, K.girth_table(H.DOG))}
    src = a.img.copy()
    for nm, (txt, xs, ys) in MARKS.items():
        for sd in ("LR" if nm != "nose" else ("",)):
            def corner(t, e, nm=nm, xs=xs, ys=ys):
                x = xs[0] + (xs[1] - xs[0]) * t
                if nm in tabs:
                    rg, lf, tab = tabs[nm]
                    y = mark_y(nm, x) + ys[e]
                    return a.px(rg, x, K.girth(tab, x, y, lf.half(x, y)))
                if nm == "nose":
                    return a.px("hull", .06, .50 + .10 * e)
                return a.px("fin", x, ys[e])
            O.lettering(a, nm + sd, txt, GREY, corner, src=src, side=sd or "L")


def unwrap_all(a, b):
    tabs = {n: K.girth_table(lf) for n, lf in (("hull", H.POD), ("boom", H.BOOM), ("dog", H.DOG))}

    def lofted(n):
        def f(v):
            x, y, s = H.F.inv(v)
            return a.uv(n, x, K.girth(tabs[n], x, y, s))
        return f
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    plan = lambda rg: (lambda v: a.uv(rg, H.F.inv(v)[0], abs(v.x)))          # noqa: E731
    fns = (("AH6J_Hull", lofted("hull")), ("AH6J_Boom", lofted("boom")), ("AH6J_Dog", lofted("dog")), ("AH6J_Fin", flat("fin")), ("AH6J_Stab", plan("stab")), ("AH6J_Plate", flat("plate")), ("AH6J_Ear", flat("ear")))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

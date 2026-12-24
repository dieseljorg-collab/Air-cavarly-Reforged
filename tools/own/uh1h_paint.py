"""The UH-1H's paint: army olive drab with panel lines and rivets off the three-view, soot behind the jet
pipe, markings, and the instrument panels measured off photos of UH-1 cockpits."""
import math

import numpy as np

import mil_lib as K
import own_lib as O
import paint as P
import uh1h_hull as H
import uh60_paint as UP
from uh60_paint import Flat, Pan

PPM = 174.0
OD = (70, 70, 51)
FIN_Y0, DOG_V0 = 1.70, .30


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 2030, 596, -.02, 0)
    a.region("dog", 0, 600, 546, 250, 2.80, DOG_V0)
    a.region("fin", 550, 600, 362, 300, 10.70, FIN_Y0)
    a.region("shaft", 916, 600, 890, 66, 5.86, 1.70)
    a.region("elev", 1810, 600, 142, 246, 9.12, 0)
    for i, sd in enumerate("LR"):
        a.region("army" + sd, 916, 670 + 46 * i, 420, 44, 0, 0)
        a.region("serial" + sd, 1340 + 130 * i, 670, 126, 40, 0, 0)
    a.region("data", 1340, 714, 120, 60, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.breakers = []
    a.live = {}                               # painted dial -> (kind, zero, sweep, full scale) for the game's needles


INK, YEL, GRN, RED = (222, 220, 206), (222, 196, 110), (70, 165, 84), (190, 46, 34)


def gauge(p, u, v, r, labels, zero=215, span=290, minor=5, title="", unit="", needle=None, kind=None, full=1.0, arcs=(), col=INK, size=.24, square=False, needles=1):
    """A round instrument with its real scale. labels run along the scale, evenly spaced from `zero`
    degrees clockwise of twelve o'clock over `span`; needle 0..1 along it, or None where the game's own turns."""
    a = p.a
    i = len(a.dials.setdefault(p.name, []))
    a.dials[p.name].append((u, v, r, "att" if kind == "attitude" else ""))
    if kind:
        a.live[i] = (kind, zero, span, full)
    if square:
        p.square(u, v, r * 1.20)
    x, y = p.p(u, v)
    R, d = r * p.k, p.d
    d.ellipse((x - R * 1.12, y - R * 1.12, x + R * 1.12, y + R * 1.12), fill=(17, 18, 19), outline=(62, 64, 64), width=max(1, int(R * .05)))
    d.ellipse((x - R, y - R, x + R, y + R), fill=(13, 13, 14))

    def pt(t, q):
        g = math.radians(zero + span * t - 90)
        return x + math.cos(g) * R * q, y + math.sin(g) * R * q
    for t0, t1, c in arcs:
        g0, g1 = zero + span * t0 - 90, zero + span * t1 - 90
        d.arc((x - R * .95, y - R * .95, x + R * .95, y + R * .95), min(g0, g1), max(g0, g1), fill=c, width=max(2, int(R * .09)))
    n = len(labels)
    seg = n if abs(span) >= 360 else n - 1
    for k in range(seg * minor + (0 if abs(span) >= 360 else 1)):
        t = k / (seg * minor)
        big = k % minor == 0
        d.line((*pt(t, .76 if big else .85), *pt(t, .94)), fill=col, width=max(1, int(R * (.05 if big else .025))))
    f = UP.font(R * size * 1.4)
    for k, s in enumerate(labels):
        if s:
            d.text(pt(k / seg, .58), s, fill=col, font=f, anchor="mm")
    if title:
        d.text((x, y - R * .26), title, fill=col, font=UP.font(R * .15 * 1.4), anchor="mm")
    if unit:
        d.text((x, y + R * .28), unit, fill=col, font=UP.font(R * .13 * 1.4), anchor="mm")
    if needle is not None:
        for j in range(needles):
            q = needle + .31 * j
            (x1, y1), (x0, y0) = pt(q, .78 - .22 * j), pt(q, -.16)
            d.line((x0, y0, x1, y1), fill=(240, 238, 226), width=max(1, int(R * .07)))
        c = R * .10
        d.ellipse((x - c, y - c, x + c, y + c), fill=(52, 52, 52))
    d.arc((x - R * .9, y - R * .9, x + R * .9, y + R * .9), 200, 245, fill=(66, 70, 74), width=max(1, int(R * .04)))


def horizon(p, u, v, r):
    p.a.live[len(p.a.dials.setdefault(p.name, []))] = "attitude"
    p.square(u, v, r * 1.10)
    p.dial(u, v, r, kind="att")
    for sg in ((1, 1), (1, -1)):
        p.kn(u + sg[0] * r * .92, v + sg[1] * r * .92, .008, .016)


def panels(a):
    q = 1 / 1010.0
    X, Y = (lambda px: (px - 178) * q), (lambda py: (618 - py) * q)          # noqa: E731
    p = Pan(a, "pMain", 1.10, .426, 0, 905, 1000, (25, 25, 26))
    g = lambda px, py, r, labels, **k: gauge(p, X(px), Y(py), r * q, labels, **k)          # noqa: E731
    KT = ["0", "20", "40", "60", "80", "100", "120", "140"]
    ALT = [str(i) for i in range(10)]
    HDG = ["N", "3", "6", "E", "12", "15", "S", "21", "24", "W", "30", "33"]
    kts = dict(zero=0, span=360, minor=4, title="", unit="KNOTS", kind="airspeed", full=160, col=YEL)
    alt = dict(zero=0, span=360, minor=5, title="ALT", unit="100 FT", kind="altitude", full=1000)
    vsi = dict(zero=100, span=340, minor=5, unit="1000 FPM", title="VERT SPEED", kind="vsi", full=3000)
    hdg = dict(zero=0, span=360, minor=6, kind="heading", full=360)
    VS = ["3", "2", "1", "0", "1", "2", "3"]
    # port pilot
    p.plate(X(239), Y(308), 96 * q, 96 * q, (22, 22, 23)); g(239, 308, 41, KT, **kts)
    horizon(p, X(350), Y(314), 44 * q)
    p.plate(X(462), Y(312), 96 * q, 96 * q, (22, 22, 23)); g(462, 312, 41, ALT, **alt)
    g(351, 426, 42, HDG, col=(150, 200, 150), **hdg)
    g(459, 427, 42, VS, col=YEL, **vsi)
    p.plate(X(425), Y(527), 158 * q, 72 * q, (150, 122, 52), (90, 72, 30), screws=False)          # operating limits, brass
    for j in range(8):
        for i in range(9):
            p.label(X(362 + i * 16), Y(502 + j * 7), .008)
    p.text(X(425), Y(496), "OPERATING LIMITS - UH-1H", .0042, (40, 32, 16))
    # engine instruments in two columns
    sm = dict(minor=5, size=.27)
    g(634, 297, 25, ["0", "10", "20", "30", "40", "50"], title="FUEL", unit="PSI", needle=.36, arcs=((.1, .7, GRN),), **sm)
    g(703, 299, 25, ["0", "4", "8", "12", "16"], title="FUEL", unit="LB x100", kind="fuel", full=1.14, **sm)
    g(633, 364, 25, ["0", "20", "40", "60", "80", "100"], title="OIL", unit="PSI", needle=.82, arcs=((.8, .97, GRN),), col=YEL, **sm)
    g(702, 364, 25, ["-50", "0", "50", "100", "150"], title="OIL", unit="C", needle=.62, arcs=((.25, .72, GRN),), **sm)
    g(632, 428, 25, ["-50", "0", "50", "100", "150"], title="XMSN", unit="C", needle=.66, arcs=((.4, .8, GRN),), col=YEL, **sm)
    g(701, 431, 25, ["0", "20", "40", "60", "80", "100"], title="XMSN", unit="PSI", needle=.52, arcs=((.4, .7, GRN),), **sm)
    for py, t in ((497, "MAIN"), (554, "STBY")):
        g(621, py, 18, ["0", "", "1"], zero=-60, span=120, needle=.45, unit="LOAD", square=True, minor=5)
    g(706, 503, 27, ["0", "10", "20", "30"], zero=-75, span=150, needle=.93, unit="VOLT DC", square=True, minor=5)
    g(705, 571, 27, ["0", "50", "100", "150"], zero=-75, span=150, needle=.77, unit="VOLTS AC", square=True, minor=5)
    p.plate(X(560), Y(312), 58 * q, 86 * q, (16, 16, 17)); p.kn(X(556), Y(400), .006, .008); p.kn(X(556), Y(437), .006, .008)
    # check list card between the engine columns
    p.plate(X(789), Y(457), 84 * q, 158 * q, (18, 18, 19), (120, 118, 108), screws=False)
    for j, t in enumerate(("PILOT'S CHECK LIST", "", "UH-1H", "TAKE OFF", "", "1. INSTRUMENTS", "2. CONTROLS", "3. GOVERNOR RPM", "", "LANDING", "", "1. COLL FRICTION", "2. HARNESS", "3. GOVERNOR RPM")):
        p.text(X(789), Y(388 + j * 9.4), t, .0048)
    p.plate(X(789), Y(525), 80 * q, 14 * q, (170, 150, 90), (90, 80, 50), screws=False); p.text(X(789), Y(525), "CAUTION", .0055, (20, 20, 18))
    # starboard pilot: tachometer, airspeed, the big horizon, torque, turbine speed, gas temperature
    g(873, 327, 42, ["0", "10", "20", "30", "40", "50", "60", "70"], title="RPM", unit="ENGINE  ROTOR", kind="rpm", full=70 / 66, arcs=((6.0 / 7, 6.6 / 7, GRN), (6.6 / 7, 6.7 / 7, RED)))
    p.plate(X(984), Y(330), 96 * q, 96 * q, (22, 22, 23)); g(984, 330, 41, KT, **kts)
    horizon(p, X(1107), Y(334), 60 * q)
    p.plate(X(1232), Y(332), 92 * q, 94 * q, (22, 22, 23)); g(1232, 332, 40, ALT, **alt)
    g(870, 419, 26, ["0", "10", "20", "30", "40", "50", "60"], title="TORQUE", unit="PSI", kind="torque", full=1.2, col=YEL, arcs=((.80, .84, RED),), **sm)
    g(866, 492, 26, ["0", "20", "40", "60", "80", "100"], title="GAS PROD", unit="% RPM", needle=.90, arcs=((.85, .97, GRN),), **sm)
    g(865, 565, 26, ["0", "2", "4", "6", "8", "10"], title="EXH TEMP", unit="C x100", needle=.52, col=YEL, arcs=((.4, .61, GRN), (.61, .64, RED)), **sm)
    p.square(X(1102), Y(460), 46 * q); g(1102, 460, 37, HDG, col=YEL, **hdg)
    g(1229, 436, 40, ["6", "4", "2", "0", "2", "4", "6"], **{**vsi, "full": 6000})
    p.square(X(1100), Y(557), 45 * q); g(1100, 557, 39, ["0", "3", "6", "9", "12", "15", "18", "21", "24", "27", "30", "33"], zero=0, span=360, minor=6, needle=.03, unit="TO  FROM")
    p.kn(X(1175), Y(577), .012, .020); p.tog(X(1175), X(1175), Y(538), 1)
    p.plate(X(980), Y(410), 86 * q, 24 * q, (24, 24, 24), (150, 148, 140), screws=False)
    for j in range(3):
        p.label(X(980), Y(403 + j * 7), .066)
    p.plate(X(971), Y(541), 104 * q, 104 * q, (22, 22, 23))          # turn and slip
    x, y = p.p(X(971), Y(541)); R = 42 * q * p.k
    p.d.ellipse((x - R * 1.1, y - R * 1.1, x + R * 1.1, y + R * 1.1), fill=(17, 18, 19), outline=(62, 64, 64), width=4)
    p.d.ellipse((x - R, y - R, x + R, y + R), fill=(13, 13, 14))
    for w in (-.42, 0, .42):
        p.d.rectangle((x + R * (w - .07), y - R * .80, x + R * (w + .07), y - R * .62), fill=INK)
    p.d.rectangle((x - R * .035, y - R * .60, x + R * .035, y + R * .10), fill=(240, 238, 226))
    p.d.rounded_rectangle((x - R * .62, y + R * .30, x + R * .62, y + R * .56), R * .13, fill=(196, 200, 180)); p.d.ellipse((x - R * .12, y + R * .31, x + R * .12, y + R * .55), fill=(14, 14, 14))
    a.dials["pMain"].append((X(971), Y(541), 42 * q, ""))
    p.plate(X(1240), Y(538), 90 * q, 72 * q, (28, 28, 29)); p.kn(X(1236), Y(590), .006, .010)
    # along the top: master caution, fire warning, rpm warning; test switches
    p.plate(X(686), Y(228), 34 * q, 16 * q, (12, 12, 12)); p.text(X(686), Y(228), "FIRE", .0045, (150, 40, 30))
    p.plate(X(836), Y(230), 40 * q, 22 * q, (12, 12, 12)); p.text(X(836), Y(226), "MASTER", .0040, (170, 130, 40)); p.text(X(836), Y(234), "CAUTION", .0040, (170, 130, 40))
    p.plate(X(975), Y(234), 26 * q, 20 * q, (12, 12, 12)); p.text(X(975), Y(234), "RPM", .0045, (150, 40, 30))
    p.kn(X(904), Y(233), .010, .008); p.kn(X(741), Y(268), .010, .008); p.text(X(775), Y(271), "FUEL TEST", .0036)
    p.kn(X(783), Y(303), .006, .010); p.plate(X(782), Y(320), 24 * q, 9 * q, (24, 24, 24), (150, 148, 140), screws=False)
    p.tog(X(800), X(800), Y(556), 1); p.tog(X(765), X(765), Y(573), 1); p.text(X(806), Y(572), "COMPASS SLAVING", .0032)
    for px, py in ((237, 407), (265, 407), (184, 540), (200, 585), (300, 590), (410, 603), (445, 603), (600, 600), (926, 600), (1022, 607), (190, 400), (1272, 480), (570, 236), (484, 228), (521, 228), (716, 232), (778, 235)):
        x, y = p.p(X(px), Y(py)); R = .0032 * p.k
        p.d.ellipse((x - R, y - R, x + R, y + R), fill=(58, 58, 56), outline=(8, 8, 8))
    p.text(X(1232), Y(606), "CARGO RELEASE ARMED", .0030)
    p.finish()

    # pedestal: the picture's top is under the main panel
    p = Pan(a, "pCon", .40, .72, 1105, 905, 700, (22, 22, 23))
    L, R, W = .1035, .2965, .187
    p.plate(L, .694, W, .046, (24, 24, 25)); p.plate(R, .694, W, .046, (24, 24, 25)); p.tog(.232, .262, .694, 2); p.guard(.295, .694); p.tog(.332, .366, .694, 2)
    p.plate(L, .598, W, .138); p.kn(.040, .640, .013, .016); p.kn(.163, .640, .013, .016)
    for u in (.082, .108):
        x, y = p.p(u, .645); r = .008 * p.k; p.d.ellipse((x - r, y - r, x + r, y + r), fill=(196, 198, 186)); p.d.ellipse((x - r * .4, y - r * .4, x + r * .4, y + r * .4), fill=(40, 110, 60))
    p.tog(.030, .176, .606, 7); p.tog(.030, .176, .576, 7, False); p.keys(L, .546, .135, .014, 9, 1, (150, 150, 146), (20, 20, 20)); p.text(L, .624, "SYSTEMS   FUEL   GOV", .0042)
    p.plate(R, .598, W, .138); p.tog(.220, .220, .645, 1); p.tog(.220, .220, .612, 1); p.kn(.222, .575, .009, .012)
    p.lamps(.315, .612, .120, .090, 2, 14, ((70, 66, 44), (76, 72, 50), (120, 88, 28))); p.text(.315, .663, "CAUTION", .0045); p.tog(.250, .375, .546, 5)
    p.plate(L, .502, W, .044, (30, 31, 32)); p.kn(.045, .500, .009, .012); p.kn(L, .502, .013, .020); p.tog(.170, .170, .500, 1); p.text(.075, .516, "DE-ICE", .004)
    p.plate(R, .502, W, .044); p.tog(.230, .368, .502, 4)
    p.plate(L, .432, W, .084); p.kn(.035, .428, .012, .018); p.kn(.080, .432, .013, .020); p.kn(.128, .432, .013, .020); p.kn(.172, .428, .012, .018); p.screen(L, .460, .06, .012, (196, 190, 160), 0); p.text(L, .400, "VHF COMM", .0042)
    p.plate(R, .432, W, .084); p.kn(.225, .448, .014, .012); p.kn(.297, .455, .012, .022); p.kn(.368, .448, .014, .012); p.kn(.225, .412, .010, .016); p.kn(.368, .412, .010, .016); p.screen(R, .420, .045, .014, (24, 24, 22), 0); p.text(R, .398, "TRANSPONDER", .0042)
    p.plate(L, .325, W, .118); p.screen(L, .358, .10, .018, (200, 194, 164), 0)
    for i in range(5):
        p.text(L - .040 + i * .020, .358, "25160"[i], .010, (24, 22, 18))
    for i in range(4):
        p.kn(.040 + i * .042, .325, .012, .020)
    p.kn(.045, .288, .010, .016); p.kn(.105, .288, .010, .016); p.tog(.165, .165, .288, 1); p.text(L, .374, "UHF COMMAND SET", .0042)
    p.plate(R, .325, W, .118); p.dial(.250, .330, .026, needle=300, big=8); p.kn(.322, .355, .011, .018); p.kn(.368, .355, .008, .014); p.kn(.322, .312, .014, .020); p.tog(.225, .260, .288, 2); p.tog(.368, .368, .300, 1); p.text(.330, .374, "ADF", .0042)
    for u0, t in ((L, "SIGNAL DIST"), (R, "SIGNAL DIST")):
        p.plate(u0, .222, W, .080)
        if u0 == R:
            p.plate(u0, .246, .165, .020, (206, 194, 140), (150, 140, 96), screws=False)
        p.tog(u0 - .070, u0 + .070, .246, 7, False); p.kn(u0 - .045, .207, .010, .016); p.kn(u0 + .010, .212, .019, .022); p.kn(u0 + .060, .212, .010, .016); p.text(u0 + .055, .190, t, .0036)
    p.plate(L, .142, W, .074, (26, 26, 27)); p.plate(R, .142, W, .074, (26, 26, 27)); p.guard(.350, .144); p.kn(.250, .150, .008, .012); p.text(.262, .124, "EMER JETT", .0042)
    p.plate(L, .052, W, .096, (26, 26, 27)); p.tog(.078, .078, .050, 1); p.plate(R, .052, W, .096, (26, 26, 27))
    p.finish()

    # overhead, as seen looking up from the seats: the bottom of the picture is its front edge
    p = Pan(a, "pOver", .56, .58, 1390, 905, 700, (34, 34, 33))
    WARM = (52, 52, 49)
    A, B, W = .138, .422, .262
    p.plate(A, .272, W, .050, WARM); p.tog(.060, .060, .272, 1); p.tog(.200, .200, .272, 1); p.text(.075, .290, "DOME LT", .0048); p.text(.200, .290, "PITOT HTR", .0048)
    p.plate(A, .216, W, .050, WARM); p.tog(.050, .215, .214, 4); p.text(A, .234, "EXT LTS   POSITION   ANTI COLL", .0045)
    p.plate(A, .160, W, .050, WARM); p.kn(.070, .158, .017, .018); p.tog(.200, .200, .158, 1); p.text(.120, .176, "WIPER", .0045); p.text(.205, .176, "CARGO REL", .0045)
    p.plate(A, .075, W, .108, WARM); p.tog(.050, .050, .100, 1); p.tog(.210, .210, .100, 1); p.kn(.130, .085, .016, .018); p.kn(.060, .045, .016, .018); p.kn(.200, .045, .016, .018); p.text(A, .120, "CABIN HEATING", .0048)
    p.plate(B, .220, W, .154, WARM); p.text(B, .290, "INST LTG", .0048)
    for j in range(3):
        for u in (.365, .475):
            p.kn(u, .262 - j * .045, .014, .018)
    p.plate(B, .115, W, .044, WARM); p.kn(.360, .115, .016, .018); p.tog(.480, .480, .115, 1); p.text(.425, .130, "DC VOLT", .0045)
    p.plate(B, .050, W, .072, WARM); p.guard(.350, .055); p.kn(.440, .062, .016, .018); p.tog(.360, .500, .026, 5); p.text(.440, .080, "MAIN GEN", .0045)
    for c in (A, B):                          # the breaker panels
        p.plate(c, .440, W, .264, (30, 30, 29))
        for j in range(5):
            for i in range(8):
                u, v = c - .113 + i * .0323, .340 + j * .050
                p.d.rectangle(p._box(u, v, .029, .043), fill=(56, 52, 44), outline=(22, 22, 20), width=2)
                p.label(u, v + .016, .020); p.label(u, v - .015, .022)
                x, y = p.p(u, v); r = .0078 * p.k
                p.d.ellipse((x - r, y - r, x + r, y + r), fill=(104, 98, 84), outline=(20, 20, 18), width=2)
                a.breakers.append((u, v))
    p.finish()

    rng = np.random.default_rng(4)
    # sound-proofing blanket: grey-green cloth, stitched in squares with snaps
    p = P.Panel(a, "quilt", .6, .6, 1785, 905, 400, (92, 96, 78))
    k = p.k
    for i in range(6):
        for j in range(6):
            x, y = i * .1 * k, j * .1 * k
            s = .1 * k
            t = int(4 * rng.random())
            p.d.rectangle((x, y, x + s, y + s), fill=(88 + t, 92 + t, 74 + t))
            p.d.rounded_rectangle((x + s * .10, y + s * .08, x + s * .84, y + s * .74), s * .22, fill=(97 + t, 101 + t, 82 + t))
            p.d.rounded_rectangle((x + s * .20, y + s * .16, x + s * .68, y + s * .52), s * .16, fill=(104 + t, 108 + t, 88 + t))
            p.d.line((x, y, x + s, y), fill=(60, 63, 50), width=4); p.d.line((x, y, x, y + s), fill=(60, 63, 50), width=4)
    for i in (0, 3):
        for j in (0, 3):
            x, y = (i * .1 + .05) * k, (j * .1 + .005) * k
            p.d.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(150, 152, 140), outline=(50, 52, 44))
    p.finish()
    # cabin floor: painted sheet with rows of tie-down studs, scratched
    p = P.Panel(a, "floor", 1.2, .8, 1785, 1150, 215, (66, 69, 62))
    k = p.k
    for _ in range(170):
        x, y = rng.random() * 1.2 * k, rng.random() * .8 * k
        t, ln, c = rng.random() * 6.3, (.01 + .07 * rng.random()) * k, int(58 + 42 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c, c + 2, c - 4), width=2)
    for i in range(4):
        for j in range(3):
            x, y = p.p(.15 + .3 * i, .13 + .267 * j)
            p.d.ellipse((x - 11, y - 11, x + 11, y + 11), fill=(38, 40, 36), outline=(108, 110, 102), width=3)
            p.d.line((x - 6, y, x + 6, y), fill=(140, 142, 134), width=3)
    for i in range(24):
        for yy in (.006, .794):
            x, y = p.p(.025 + .05 * i, yy)
            p.d.ellipse((x - 2, y - 2, x + 2, y + 2), fill=(100, 102, 94))
    p.d.line((0, 1, 1.2 * k, 1), fill=(36, 38, 34), width=5)
    p.finish()
    # cockpit floor: blue-grey tread plate
    p = P.Panel(a, "pfloor", .5, .45, 1785, 1330, 480, (84, 94, 98))
    k = p.k
    for i in range(50):
        for j in range(45):
            x, y = p.p(.005 + i * .01, .005 + j * .01)
            d_ = 4 if (i + j) % 2 else -4
            p.d.line((x - 4, y - d_, x + 4, y + d_), fill=(112, 122, 126), width=3)
    for i in range(10):
        for u, v in ((.025 + .05 * i, .008), (.008, .022 + .045 * i)):
            x, y = p.p(u, v)
            p.d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(52, 58, 60))
    p.finish()
    # stencils
    p = P.Panel(a, "exit", .40, .045, 0, 1340, 700, (24, 24, 25))
    x, y = p.p(.20, .0225)
    p.d.text((x, y), "EMERGENCY EXIT", fill=(200, 200, 190), font=UP.font(.030 * p.k * 1.4), anchor="mm")
    p.finish()


def base(c, seed, k=1.0):
    n = P.field(c.w, c.h, 170, seed, 3)[..., None] - .5
    c.rgb = np.array(OD, np.float32) * k * (1 + n * .20)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .025), **k)


def sl(poly, dy=0.0):
    return [(x, y + dy) for x, y in poly]


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c, 3)
    for x in (2.03, 4.52, 5.50, 6.28, 11.38):
        c.ring(x)
    for x in (.80, 3.10, 3.60, 4.05, 5.0, 5.9, 6.9, 7.5, 8.1, 8.7, 9.3, 9.9, 10.5, 11.0):
        c.ring(x, 55, .05)
    # nose: the battery hatch between the chin windows, the riveted seam over them
    c.line((.03, 1.21), (.86, 1.21), k=190, rivets=.030)
    c.line((.80, 1.16), (.88, .70), k=150, rivets=.035)
    c.line((.88, .70), (.90, 1.38), k=120, rivets=.035)
    # doors: drawn seams round what is cut, the drip rail, the narrow hinged panel
    c.poly(H.PDOOR, r=.03, k=170, rivets=.040)
    c.poly(H.SDOOR, r=.03, k=170, rivets=.045)
    c.poly([(2.085, .795), (2.525, .775), (2.560, 2.112), (2.125, 2.132)], r=.02, k=210, rivets=.035)
    c.line((1.80, 2.16), (4.50, 2.06), k=150, rivets=.04)
    c.line((2.03, .735), (4.52, .625), k=140, rivets=.04)
    for x0, x1, y0, y1 in ((1.90, 2.02, 1.02, 1.16), (2.62, 2.70, .92, 1.0)):
        rect(c, x0, x1, y0, y1, rivets=.035)
    # aft: engine room hatches as on the drawing
    c.poly([(4.545, 2.05), (5.50, 1.975), (5.50, 1.545), (4.525, 1.590)], r=.03, k=170, rivets=.04)
    c.poly([(4.73, 1.530), (5.49, 1.495), (5.49, 1.085), (4.72, 1.120)], r=.03, k=190, rivets=.035)
    c.poly([(4.71, 1.065), (5.48, 1.030), (5.46, .725), (4.70, .765)], r=.03, k=190, rivets=.035)
    c.line((5.50, 1.47), (6.24, 1.43), k=140, rivets=.04)
    c.line((5.50, 1.075), (6.27, 1.03), k=140, rivets=.04)
    c.line((5.05, 1.53), (5.05, 1.10), k=90)
    # boom: longerons, doors
    for f0, f1 in ((1.62, 1.86), (1.32, 1.74)):
        c.line((6.30, f0), (11.3, f1), k=110, rivets=.05)
    for x0, y0 in ((6.55, 1.42), (10.0, 1.70)):
        rect(c, x0, x0 + .30, y0, y0 + .15, rivets=.03)
    for x, y in ((1.96, 1.30), (4.62, 1.90), (6.05, 1.62)):
        c.disc(x, y, .030, k=170)
    for v in (.32, .72):
        c.seam_v(v, 1.0, 6.2)
    # black walkway on the cabin roof, boots' scuffs on it
    top = (c.S < .86) & (c.Y > 2.0) & (c.X > 1.95) & (c.X < 4.5)
    c.rgb[top] *= .60
    c.smoke(5.9, 1.95, 4.6, .34, .60, up=-.01)
    c.smoke(6.1, 1.8, 2.4, .20, .40)
    dust = np.clip((.95 - c.Y) / .55, 0, 1)[..., None] * .34 * np.clip((6.6 - c.X) / .8, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - dust) + np.array([112, 98, 74], np.float32) * dust
    worn = (np.exp(-((c.X - 3.5) / .95) ** 4) * np.exp(-((c.Y - .735) / .07) ** 2))[..., None] * .16
    worn += (np.exp(-((c.X - 1.35) / .40) ** 4) * np.exp(-((c.Y - .90) / .05) ** 2))[..., None] * .12
    c.rgb = c.rgb * (1 - worn) + np.array([112, 108, 92], np.float32) * worn
    c.poly([(1.62, 1.31), (1.74, 1.305), (1.74, 1.275), (1.62, 1.28)], fill=(150, 34, 26), k=60)          # 'rescue' flash by the handle
    c.finish(1, .10)
    c = P.Canvas(a, "dog", H.DOG)
    base(c, 5)
    for x in (3.98, 4.98, 5.50):
        c.ring(x)
    for x in (3.42, 4.52):
        c.ring(x, 80, .05)
    c.line((2.95, 2.33), (5.8, 2.27), k=130, rivets=.045)
    rect(c, 3.05, 3.38, 2.30, 2.44, rivets=.035)
    rect(c, 3.52, 3.90, 2.30, 2.50, rivets=.035)
    c.smoke(5.55, 2.35, .5, .5, .55)
    c.finish(2, .10)
    c = P.Canvas(a, "fin", Flat(10.70, 12.78, FIN_Y0, FIN_Y0 + 300 / PPM))
    base(c, 9)
    c.line((11.02, 1.92), (12.27, 3.22), k=150, rivets=.04)
    c.line((11.60, 1.78), (12.50, 3.10), k=130, rivets=.04)
    for y in (2.15, 2.50, 2.85):
        c.line((10.9 + (y - 2.05) * 1.1, y), (11.95 + (y - 2.1) * .72, y + .06), k=120, rivets=.04)
    for i in range(5):                            # cooling louvres over the angled gearbox
        q = .055 * i
        c.line((11.08 + q, 2.02 + q * .9), (11.24 + q, 1.90 + q * .9), k=255, w=3)
    c.smoke(10.7, 2.0, 2.2, .7, .25)
    c.finish(4, .10)
    c = P.Canvas(a, "shaft", Flat(5.86, 10.97, 1.70, 1.70 + 66 / PPM))
    base(c, 11)
    for x in (6.88, 7.76, 8.64, 9.52, 10.34):
        c.line((x, 1.72), (x, 2.06), k=120, rivets=.03)
    c.smoke(5.9, 1.9, 4.5, .4, .60)
    c.finish(5, .10)
    c = P.Canvas(a, "elev", Flat(9.12, 9.93, 0, 1.41))
    base(c, 7)
    for y in (.35, .70, 1.05):
        c.line((9.15, y), (9.9, y), k=120, rivets=.04)
    c.line((9.34, .1), (9.34, 1.38), k=120, rivets=.04)
    c.finish(3, .10)
    markings(a)


MARKS = {"army": ("UNITED STATES ARMY", (6.86, 9.02), (0, .215)), "serial": ("0-21509", (11.55, 12.17), (2.50, 2.66))}


def army_y(x):
    return 1.34 + (x - 6.86) * .085


def markings(a):
    tab = K.girth_table(H.POD)
    src = a.img.copy()
    for nm, (txt, xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, nm=nm, xs=xs, ys=ys):
                x = xs[0] + (xs[1] - xs[0]) * t
                if nm == "army":
                    y = army_y(x) + ys[e] * (1 - .12 * t)
                    return a.px("hull", x, K.girth(tab, x, y, H.POD.half(x, y)))
                return a.px("fin", x, ys[e])
            O.lettering(a, nm + sd, txt, (22, 22, 19) if nm == "army" else (176, 150, 58), corner, src=src, side=sd)


def unwrap_all(a, b):
    ht, dt = K.girth_table(H.POD), K.girth_table(H.DOG)

    def hull(v):
        x, y, s = H.F.inv(v)
        return a.uv("hull", x, K.girth(ht, x, y, s))

    def dog(v):
        x, y, s = H.F.inv(v)
        return a.uv("dog", x, K.girth(dt, x, y, s))
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    fns = (("UH1_Dog", dog), ("UH1_Fin", flat("fin")), ("UH1_Shaft", flat("shaft")), ("UH1_Elev", lambda v: a.uv("elev", H.F.inv(v)[0], abs(v.x))), ("UH1_Hull", hull), ("UH1_Door", hull))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

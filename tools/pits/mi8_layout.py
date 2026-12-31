"""Every panel, switch, knob, lamp and dial of the Mi-8MT's cockpit (game id mi8), as data (see sheet.py).

The places were measured off the pictures of each panel in a flight manual of the Mi-8MTV-2 (figures 5.2 to
5.15: looked at for places, names and use only), so every panel here is written in its picture's own pixels.
The labels are Russian as in the aircraft; the names you read when you touch something are English.
Two things differ from the MTV-2: there is no UV-26, a flare dispenser of the 1990s, but the box of the
ASO-2V flares an Mi-8MT of the 1980s carried (its face is our guess); and the bomb release box is left out.
"""
import math
import numpy as np
import sheet
from sheet import *  # noqa: F401,F403
from sheet import cur, dial, item, lamp, line, panel, text
from levers import Collective

sheet.SCALE[0] = 1.13
LIGHTS = ["", "LEFT", "RIGHT", "CENTRE", "ROOF", "SIDES"]
TEAL, BLK, GREY = (50, 122, 114), (30, 31, 33), (74, 82, 90)
YEL, G_ARC, R_ARC, BLUE = (222, 190, 60), (70, 165, 84), (204, 46, 34), (60, 130, 200)
AMB, GRN, RED_ = (1, .66, .08), (.25, 1, .35), (1, .16, .08)
ON = ["ON", "OFF"]
_C, _S = math.cos(math.radians(4.4155)), math.sin(math.radians(4.4155))


# --- the drawing frame of tools/mil (mi17_hull.D): x aft from the nose, y up, s to starboard --------------------
def V3(x, y, s=0.0):
    return np.array((s, -.99703 * x - .07699 * y, -.07699 * x + .99703 * y))


def D(x, y, s=0.0):
    return V3(x, y, s) + np.array((0, 5.6162, 2.2424))


def unit(v):
    return v / np.linalg.norm(v)


def pose(at, r, u):
    """at / tilt / turn / spin of a panel whose top left corner is `at`, with r to its right and u up it."""
    n = np.cross(r, u)
    tilt = math.acos(max(-1, min(1, n[2])))
    if math.sin(tilt) < 1e-5:
        return dict(at=tuple(at), tilt=math.degrees(tilt), turn=math.degrees(math.atan2(r[1], r[0])), spin=0.0)
    return dict(at=tuple(at), tilt=math.degrees(tilt), turn=math.degrees(math.atan2(n[0], -n[1])), spin=math.degrees(math.atan2(r[2], u[2])))


def toggle(*a, **kw):
    sheet.toggle(*a, **kw)
    cur()["items"][-1]["thin"] = True


BOARDS = []


class Board:
    """A turquoise plate with black boxes and instruments on it, all given in the pixels of its picture.
    o: its upper left corner, r and u: right and up along it. x0, y0: the picture's corner. k: mm per pixel."""

    def __init__(self, id, name, o, r, u, x0, y0, w, h, k, light, shape=None, base=TEAL, deep=.07, res=1.2):
        self.o, self.r, self.u = np.array(o, float), unit(np.array(r, float)), unit(np.array(u, float))
        self.n, self.k, self.x0, self.y0, self.light, self.id, self.deep = np.cross(self.r, self.u), k, x0, y0, light, id, deep
        self.w, self.h = w * k, h * k
        self.out = [((a - x0) * k, (b - y0) * k) for a, b in shape] if shape else [(0, 0), (self.w, 0), (self.w, self.h), (0, self.h)]
        self.plate = panel(id, self.w, self.h, tilt=0, at=(0, 0, 0), shape=self.out, name=name, thick=3, base=base, light=light, res=res)
        self.plate.update(pose(self.o, self.r, self.u))
        self.bolts, self.dx = [], 0                              # dx: moves the next boxes, where our corner cuts in deeper
        BOARDS.append(self)

    def mm(self, x, y):
        return (x - self.x0) * self.k, (y - self.y0) * self.k

    def at(self, u, v, lift=0.0):
        """Millimetres on the plate, metres in the aircraft."""
        return self.o + self.r * u / 1000 - self.u * v / 1000 + self.n * lift

    def back(self):
        sheet._p = self.plate
        return self.mm

    def sub(self, id, u, v, w, h, lift=.004, base=BLK, **kw):
        p = panel(id, w, h, at=(0, 0, 0), thick=lift * 1000, base=base, light=self.light, **kw)
        p.update(pose(self.at(u, v, lift), self.r, self.u))
        return p

    def box(self, id, x0, y0, x1, y1, shape=None, **kw):
        """A black panel between two corners in the picture; returns the picture -> millimetres on it."""
        (u, v), k = self.mm(x0 + self.dx, y0), self.k
        if shape:
            kw["shape"] = [((a - x0) * k, (b - y0) * k) for a, b in shape]
        p = self.sub(id, u, v, (x1 - x0) * k, (y1 - y0) * k, **kw)
        p["screws"] = True
        return lambda x, y: ((x - x0) * k, (y - y0) * k)

    def ring(self, id, x, y, r, rim=2.4, lift=.004, **kw):
        """The round flange of an instrument with its middle at x, y; millimetres run from there."""
        (u, v), s = self.mm(x, y), r + rim
        self.sub("i_" + id, u - s, v - s, 2 * s, 2 * s, lift, shape=[(s + s * math.cos(k * math.tau / 20), s + s * math.sin(k * math.tau / 20)) for k in range(20)], **kw)
        self.bolts.append((u, v, r))
        return lambda a, b: (s + a, s + b)

    def lamps(self, id, x0, y0, x1, y1, cols, rows, words, size=2.3):
        """A block of signal lamps. words: (id, legend, colour, English) or None, row by row."""
        self.box(id, x0, y0, x1, y1)
        w, h = cur()["w"], cur()["h"]
        cw, ch = w / cols, h / rows
        for q, e in enumerate(words):
            if e:
                lamp(e[0], (q % cols + .5) * cw, (q // cols + .5) * ch, cw - 4.2, ch - 3.6, e[1], e[2], e[3], size)
                cur()["items"][-1].update(bare=True, bg=(70, 72, 70))


def oval(u, v, w=9, h=17):
    r, pts = w / 2, []
    for k in range(17):
        a = math.pi * k / 8
        pts.append((u + r * math.cos(a), v + r * math.sin(a) + (h / 2 - r) * (1 if 0 < k < 8 else -1 if 8 < k < 16 else 0)))
    pts = [(u + r, v - h / 2 + r), (u + r, v + h / 2 - r)] + [(u + r * math.cos(math.pi * k / 6), v + h / 2 - r + r * math.sin(math.pi * k / 6)) for k in range(1, 6)] + [(u - r, v + h / 2 - r), (u - r, v - h / 2 + r)] + [(u - r * math.cos(math.pi * k / 6), v - h / 2 + r - r * math.sin(math.pi * k / 6)) for k in range(1, 7)]
    line(*pts, w=.5)


def sw(id, at, name, pos=ON, start=None, up=None, dn=None, size=2.3, **kw):
    """A switch in its white outline, with what the Russian label says above and below it."""
    u, v = at
    toggle(id, u, v, name, pos, start, hide=True, **kw)
    if kw.get("side"):
        r = 4.5; line(*[(u + (4 if q < 7 else -4) + r * math.sin(math.pi * q / 6 if q < 7 else math.pi * (q - 1) / 6), v - r * math.cos(math.pi * q / 6 if q < 7 else math.pi * (q - 1) / 6)) for q in range(14)], (u + 4, v - r), w=.5)
    else:
        oval(u, v)
    if up:
        text(u, v - 11.4 - 1.35 * up.count("\n"), up, size)
    if dn:
        text(u, v + 11.4 + 1.35 * dn.count("\n"), dn, size)


def key(id, at, name, words=None, d=15, col=(26, 27, 29), size=2.3, ring=True, **kw):
    """A round push button, a white circle round it."""
    u, v = at
    button(id, u, v, name, d, d, None, None, "round", col, **kw)
    if ring:
        line(*[(u + (d / 2 + 4) * math.cos(k * math.tau / 28), v + (d / 2 + 4) * math.sin(k * math.tau / 28)) for k in range(29)], w=.5)
    if words:
        text(u, v + d / 2 + 6.6 + 1.35 * words.count("\n"), words, size)


def T(at, s, size=2.5, **kw):
    text(*at, s, size, **kw)


def cover(id, at, name, pos, start=0, col="Red"):
    """A switch under a hinged cover: its first setting is the cover shut."""
    item("lever", id, *at, name, look="cover", pos=pos, start=start, swing=(0, 78), col=col)


def mini(B, id, x, y, r, name, cal, labels, minor, major, title, drive=None, **kw):
    G = B.ring(id, x, y, r)
    dial(id, *G(0, 0), r, name, cal, labels, minor, major, title, drive=drive or id, **kw)
    return G


# --- THE PILOTS' INSTRUMENT PANELS ---------------------------------------------------------------------------------
RPM = ((0, 45), (110, 380.5))
IAS = ((0, 0), (50, 15), (100, 57), (150, 95), (200, 133), (250, 175), (300, 212), (350, 262), (400, 297), (450, 330))
VSI = ((-30, -270), (-20, -235), (-10, -180), (-5, -135), (0, -90), (5, -45), (10, 0), (20, 55), (30, 90))
LEAN = math.radians(9)
UP, OUT = V3(-math.sin(LEAN), math.cos(LEAN)), V3(math.cos(LEAN), math.sin(LEAN))
EAST = np.array((1.0, 0, 0))


def face_at(sd):
    """The upper left corner of the panel on side sd, .525 x .409, its middle where the plain one has it."""
    return D(.79, -.285, sd * .625) - EAST * .2627 + UP * .2045 + OUT * .003


def flight(B, X, sd):
    who = "Pilot's" if sd == "p" else "Copilot's"
    n = lambda s: f"{sd}_{s}"                                   # noqa: E731
    G = B.ring(n("ias"), *X["ias"], 36)
    dial(n("ias"), *G(0, 0), 36, who + " airspeed (US-450K), km/h", IAS, {k * 10: str(k) for k in range(5, 50, 5)}, 10, 50, (), drive="ias"); text(*G(0, -10), "СКОРОСТЬ", 2.4); text(*G(0, 11), "КМ/ЧАС x10", 2.2)
    G = B.ring(n("alt"), *X["alt"], 36)
    dial(n("alt"), *G(0, 0), 36, who + " altimeter (VD-10), metres: long needle hundreds, short one thousands", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt"); text(*G(0, -9), "ВЫСОТА", 2.4)
    item("needle", n("alt_km"), *G(0, 0), who + " altimeter: thousands of metres", r=36, length=.52, look="white", cal=((0, 0), (10000, 360)), drive="alt_km", up=-1.3)
    B.sub(n("i_baro"), G.__call__(0, 0)[0] * 0 + B.mm(*X["alt"])[0] - 9, B.mm(*X["alt"])[1] + 37, 18, 14, .003); knob(n("baro_set"), 9, 7.5, who + " altimeter setting", .5, 5.5, "black", ends=None)
    G = B.ring(n("hdg"), *X["hdg"], 36)
    item("hsi_card", n("hdg"), *G(0, 0), who + " compass (UGR-4UK): the card turns with the aircraft", r=35, plain=True, drive="hsi_card")
    item("needle", n("adf"), *G(0, 0), who + " radio compass needle: points to the beacon the ADF is tuned to", r=34, length=.90, look="double", cal=((0, 0), (360, 360)), drive="adf", up=1.0)
    item("needle", n("bug"), *G(0, 0), "Course you set: the arrow of the autopilot's heading", r=34, length=.9, look="bug", cal=((0, 0), (360, 360)), drive="hdg_bug", up=1.6)
    # the attitude indicator: here the little aeroplane banks and the ball behind it shows only the pitch
    x, y = X["adi"]; k = B.k
    s = 114 * k
    c = [(-.96, -.80), (-.86, -.94), (-.4, -1), (.4, -1), (.86, -.94), (.96, -.80), (1, -.3), (1, .3), (.96, .80), (.84, .94), (.4, 1), (-.4, 1), (-.84, .94), (-.96, .80), (-1, .3), (-1, -.3)]
    u, v = B.mm(x, y)
    B.sub(n("i_adi"), u - s, v - s, 2 * s, 2 * s, .012, TEAL, shape=[(s + a * s, s + b * s) for a, b in c], res=2.2)
    G = lambda a, b: (s + a, s + b)                             # noqa: E731
    item("adi_ball", n("adi"), *G(0, 0), who + " horizon (AGB-3K): the ball shows pitch, the little aeroplane banks", r=52, ratio=1.7, bare=True, drive="" if sd == "p" else "c_", up_lift=0)
    item("bird", n("bank"), *G(0, 0), who + " horizon: the little aeroplane banks as you do", r=52, cal=((-180, -180), (180, 180)), drive=n("bird"))
    item("flag", n("att_flag"), *G(-28, 30), "Horizon: no power, or its gyro still runs up", w=16, h=8, legend="АГБ", drive=n("att_flag"))
    knob(n("adi_set"), *G(-58, 56), who + " horizon: moves the ball up or down", .5, 5.5, "grey", ends=None)
    button(n("adi_cage"), *G(58, -46), who + " horizon: press to cage the gyro, it settles at once", 11, 11, None, None, "round", (30, 30, 32))
    G = B.ring(n("vsi"), *X["vsi"], 36)
    dial(n("vsi"), *G(0, 0), 36, who + " vertical speed (VR-30), metres a second", VSI, {-20: "20", -10: "10", -5: "5", 0: "0", 5: "5", 10: "10", 20: "20", 30: "30"}, 1, 5, (), drive="vsi"); text(*G(-4, -8), "ПОДЪЕМ", 2.2); text(*G(-4, 8), "СПУСК", 2.2)
    G = B.ring(n("nr"), *X["nr"], 36)
    dial(n("nr"), *G(0, 0), 36, who + " rotor speed, per cent", RPM, {20 * q: str(20 * q) + ("%" if q == 5 else "") for q in range(6)}, 2, 10, (), arcs=((92, 98, G_ARC),), drive="nr"); text(*G(0, -10), "ОБОРОТЫ", 2.4); text(*G(0, 14), "НЕСУЩИЙ ВИНТ", 2.2)
    G = B.ring(n("n1"), *X["n1"], 36)
    dial(n("n1a"), *G(0, 0), 36, who + " engine speed, needle 1: left engine, per cent", RPM, {20 * q: str(20 * q) + ("%" if q == 5 else "") for q in range(6)}, 2, 10, (), drive="n1_1"); text(*G(0, -10), "ОБОРОТЫ", 2.4); text(*G(0, 14), "ДВИГАТЕЛИ", 2.2)
    item("needle", n("n1b"), *G(0, 0), who + " engine speed, needle 2: right engine", r=36, length=.76, look="double_s", cal=RPM, drive="n1_2", up=-1.2)


# left: the pilot's
_o = face_at(-1)
LP = Board("panel_l", "Left instrument panel", _o, EAST, UP, 355, 385, 790, 615, .665, "LEFT",
           [(540, 385), (1118, 385), (1138, 393), (1145, 412), (1145, 975), (1136, 993), (1118, 1000), (380, 1000), (362, 992), (355, 975), (355, 705), (368, 668), (497, 418), (514, 394)], deep=.06)
flight(LP, dict(ias=(664, 688), alt=(723, 522), hdg=(876, 478), adi=(875, 700), vsi=(1072, 690), nr=(535, 652), n1=(536, 808)), "p")
G = LP.ring("ralt", 578, 497, 37)
dial("ralt", *G(0, 0), 37, "Radar altimeter (RV-5), metres", ((0, 0), (20, 38), (40, 68), (60, 95), (80, 120), (100, 146), (300, 200), (500, 248), (700, 300), (750, 318)), {20: "20", 40: "40", 60: "60", 80: "80", 100: "100", 300: "300", 500: "500", 700: "700"}, 0, 0, ()); text(*G(0, -10), "МЕТРЫ", 2.4)
lamp("DH", *G(25, 27), 8, 8, None, AMB, "LOW: you are below the height set on the radar altimeter"); knob("dh_set", *G(-25, 28), "Radar altimeter: the low height it warns you at, 0 to 100 m", .15, 4.5, "black", ends=None)
G = LP.box("ra_sw", 470, 492, 514, 572, res=3.2); sw("ra_on", G(495, 531), "Radar altimeter (RV-5) on the panel: ON", up="ВКЛ", dn="ВЫК"); T(G(476, 531), "Р\nА\nД\nВ", 2.0)
G = LP.box("opb", 672, 396, 778, 442, res=3.2); T(G(725, 436), "ЛЕВО          ПРАВО", 2.2)
for _i, _x, _c in (("OPB_L", 700, GRN), ("OPB_R", 746, RED_)):
    lamp(_i, *G(_x, 414), 11, 11, None, _c, "Steering lamps of the bomb sight: " + ("turn left" if _i[-1] == "L" else "turn right"))
G = LP.box("ark_sel", 828, 542, 924, 565, res=3.2); sw("ark_sel", G(876, 553), "Radio compass needle: medium wave (ARK-9 beacon) or VHF (ARK-UD)", ["MW", "VHF"], 0, side=True); T(G(842, 553), "АРК\nСВ", 2.2); T(G(910, 553), "АРК\nУКВ", 2.2)
# hover and low speed: three needles in one dial
G = LP.ring("hover", 1058, 500, 47)
cur()["dials"].append(dict(id="hover_face", u=G(0, 0)[0], v=G(0, 0)[1], r=47, cal=((0, 0), (1, 1)), labels={}, minor=0, major=0, title=(), arcs=(), ring=None))
for _d, _t in ((-32, "40"), (-16, "20"), (16, "20")):
    text(*G(7, _d + 1), _t, 3); line(G(-3, _d), G(3, _d), w=.6)
for _d in (-24, -8, 8, 24):
    line(G(-2, _d), G(2, _d), w=.4)
for _d in (-32, -16, 16, 32):
    line(G(_d, -3), G(_d, 3), w=.6); text(*G(_d, -7), str(abs(_d) // 16 * 10), 2.6)
line(G(0, -38), G(0, 26), w=.3); line(G(-34, 0), G(34, 0), w=.3)
text(*G(0, -42), "ВПЕРЕД", 2.3); text(*G(0, 36), "НАЗАД", 2.3); text(*G(-20, 7), "ВЛЕВО", 2.0); text(*G(20, 7), "ВПРАВО", 2.0); text(*G(-31, -22), "ВВЕРХ", 2.0); text(*G(-31, 24), "ВНИЗ", 2.0)
item("needle", "hov_fwd", *G(0, 0), "Hover indicator (DISS-15): forward or backward speed, km/h", r=40, length=.36, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="hov_fwd", up=-2.2)
item("needle", "hov_side", *G(0, 0), "Hover indicator: sideways speed, km/h", r=40, length=.36, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="hov_side", up=-1.6)
dial("hov_vs", *G(-41, 0), 22, "Hover indicator: climb and descent, up to 10 metres a second", ((-10, 150), (10, 30)), {}, 0, 0, (), drive="hov_vs"); cur()["dials"].pop()
lamp("HOV_OFF", *G(24, -28), 9, 7, "ВЫК", AMB, "Hover indicator off: faster than 50 km/h, or the Doppler has no signal", 2.6)
G = mini(LP, "pitch_c", 430, 713, 28, "Rotor blade pitch (IP-21), degrees", ((1, -130), (15, 105)), {k: str(k) for k in range(3, 16, 2)}, 1, 2, ("ШАГ ВИНТА", "В ГРАДУСАХ"))
G = LP.box("epr", 379, 781, 463, 861, res=3.2)                                    # the power gauge: outer marks = engines, middle ones = what the air allows
for _k in range(6):
    _y = 852 - _k * 12.6; T(G(391, _y), str(5 + _k), 2.6); line(G(401, _y), G(408, _y), w=.4); line(G(437, _y), G(444, _y), w=.4)
for _x in (410, 435):
    line(G(_x, 787), G(_x, 857), w=.4)
for _s, _q in (("O", 806), ("H", 818), ("K", 828)):
    T(G(422, _q), _s, 2.5, col=(230, 60, 40))
for _i, _x in (("epr1", 405), ("epr2", 440)):
    item("needle", _i, *G(_x, 820.5), "Engine power (UR-117M), " + ("left" if _i[-1] == "1" else "right") + " engine: against O take-off, H climb, K cruise", r=26.2, length=.13, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), up=.4)
G = LP.ring("egt", 666, 848, 37)
cur()["dials"].append(dict(id="egt_face", u=G(0, 0)[0], v=G(0, 0)[1], r=37, cal=((0, 0), (1, 1)), labels={}, minor=0, major=0, title=(), arcs=(), ring=None))
for _e, _x in ((1, -16.5), (2, 16.5)):
    cur()["dials"].append(dict(id=f"egt_f{_e}", u=G(_x, 0)[0], v=G(_x, 2)[1], r=15.5, cal=((0, -110), (12, 115)), labels={0: "0", 3: "3", 6: "6", 9: "9", 12: "12"}, minor=1, major=3, title=(), arcs=((9.2, 9.6, R_ARC),), ring=None, bare=True))
    item("needle", f"egt{_e}", *G(_x, 2), f"Exhaust temperature (2UT-6K), {'left' if _e == 1 else 'right'} engine, hundreds of degrees C", r=15.5, length=.85, look="white", cal=((0, -110), (12, 115)))
text(*G(0, -22), "x100°C", 3.2)
G = LP.ring("turn", 871, 905, 37)
cur()["dials"].append(dict(id="turn_face", u=G(0, 0)[0], v=G(0, 0)[1], r=37, cal=((-1, -45), (1, 45)), labels={}, minor=.33, major=1, title=(), arcs=(), ring=None))
text(*G(-20, -9), "45", 3); text(*G(20, -9), "45", 3); text(*G(-13, -2), "500", 2.6); text(*G(14, -2), "КМ/ЧАС", 2.2)
item("needle", "turn", *G(0, 14), "Rate of turn (EUP-53): 45 is a 45 degree bank at 500 km/h", r=37, length=.95, look="white", cal=((-1, -30), (1, 30)))
cur()["tubes"] = [(*G(0, 11), 42, 9)]
item("needle", "slip", *G(0, 11), "Slip ball: keep it in the middle", r=24, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.80, 0))
G = LP.back(); key("flare", G(1065, 858), "FLARES: press for one salvo", None, 13, (206, 200, 182), ring=False); T(G(1065, 826), "АСО-2В", 3.4); T(G(1065, 891), "ПУСК", 3.4)
LP.lamps("lb_batt", 765, 834, 811, 884, 1, 2, (("L_BATT", "СЕТЬ ПИТ\nОТ АКК", RED_, "ONLY THE BATTERIES feed the aircraft"), ("L_6201", "ОТКАЗ\n6201", RED_, "IFF 6201 failed")))
LP.lamps("lb_eng", 612, 920, 790, 970, 4, 2, (
    ("L_OVS1", "ПРЕВ ПС.Т\nЛЕВ ДВИГ", AMB, "LEFT ENGINE: its free turbine spins too fast"), ("L_OVS2", "ПРЕВ ПС.Т\nПРАВ ДВИГ", AMB, "RIGHT ENGINE: its free turbine spins too fast"),
    ("L_OIL1", "МАЛО РМ\nЛЕВ ДВ", AMB, "LEFT ENGINE: low oil pressure"), ("L_OIL2", "МАЛО РМ\nПРАВ ДВ", AMB, "RIGHT ENGINE: low oil pressure"),
    ("L_EMP1", "ЧР\nЛЕВ ДВ", AMB, "LEFT ENGINE at emergency power"), ("L_EMP2", "ЧР\nПРАВ ДВ", AMB, "RIGHT ENGINE at emergency power"),
    ("L_ERD1", "ОТКЛ ЭРД\nЛЕВ ДВ", AMB, "LEFT ENGINE: electronic governor off"), ("L_ERD2", "ОТКЛ ЭРД\nПРАВ ДВ", AMB, "RIGHT ENGINE: electronic governor off")))
LP.lamps("lb_flt", 468, 898, 560, 922, 2, 1, (("L_FLT1", "ЗАСОР Т.Ф.\nЛЕВ ДВИГ", AMB, "LEFT ENGINE: fuel filter clogged"), ("L_FLT2", "ЗАСОР Т.Ф.\nПРАВ ДВИГ", AMB, "RIGHT ENGINE: fuel filter clogged")))
LP.lamps("lb_warn", 380, 922, 560, 970, 4, 2, (
    ("L_CHIP1", "СТРУЖКА\nЛЕВ ДВИГ", AMB, "LEFT ENGINE: metal chips in the oil"), ("L_CHIP2", "СТРУЖКА\nПР ДВИГ", AMB, "RIGHT ENGINE: metal chips in the oil"),
    ("L_VIB1", "ЛЕВ ДВ\nВИБР ПОВ", AMB, "LEFT ENGINE vibrates"), ("L_VIB2", "ПРАВ ДВ\nВИБР ПОВ", AMB, "RIGHT ENGINE vibrates"),
    ("L_FIRE", "ПОЖАР", RED_, "FIRE: look at the roof for where"), None,
    ("L_STOP1", "ВЫКЛЮЧИ\nЛЕВ ДВ", RED_, "SHUT DOWN the left engine"), ("L_STOP2", "ВЫКЛЮЧИ\nПРАВ ДВ", RED_, "SHUT DOWN the right engine")))
LP.lamps("lb_chip", 943, 892, 984, 962, 1, 3, (("L_XCHIP", "СТРУЖКА\nГЛ РЕДУК", AMB, "MAIN GEARBOX: metal chips"), ("L_ICHIP", "СТРУЖКА\nПРОМ РЕД", AMB, "MIDDLE GEARBOX: metal chips"), ("L_TCHIP", "СТРУЖКА\nХВ РЕДУК", AMB, "TAIL GEARBOX: metal chips")))
# the pilot's lights and the pitot selector, on their bracket beside the panel
PB = Board("p_lights", "Pilot's lights", LP.at((193 - 355) * .665, (862 - 385) * .665, .020), EAST, UP, 193, 862, 160, 273, .665, "LEFT",
           [(193, 895), (255, 862), (318, 890), (318, 990), (350, 1003), (350, 1062), (338, 1098), (310, 1125), (272, 1135), (232, 1125), (205, 1098), (193, 1062)], base=(44, 47, 56), deep=.03, res=3)
G = PB.back(); T(G(255, 908), "ФАРЫ", 3.4)
sw("taxi", G(228, 962), "TAXI LIGHT", up="ВКЛ", dn="ВЫК"); T(G(206, 962), "Р\nУ\nЛ\nЕ\nЖ", 2.2)
sw("land_p", G(275, 957), "LANDING LIGHT, pilot's: light, off, or folded away", ["LIGHT", "OFF", "FOLDED"], 2, up="СВЕТ", dn="УБРАНА"); T(G(300, 957), "ВЫК", 2.2)
rotary("pitot_sel", *G(278, 1070), "PITOT TUBES: which side feeds the instruments", ["LEFT", "BOTH", "RIGHT"], 1, -55, 55, 12, "pointer", hide=True)
T(G(272, 1022), "СТАТИЧЕСКАЯ СИСТЕМА", 2.0); T(G(217, 1052), "ЛЕВ", 2.3); T(G(272, 1036), "ОБЪЕД", 2.3); T(G(331, 1052), "ПРАВ", 2.3)

# right: the copilot's
RP = Board("panel_r", "Right instrument panel", face_at(1), EAST, UP, 262, 372, 790, 615, .665, "RIGHT",
           [(289, 372), (870, 372), (893, 381), (910, 405), (1040, 655), (1052, 692), (1052, 962), (1045, 980), (1027, 987), (289, 987), (270, 980), (262, 962), (262, 399), (270, 380)], deep=.06)
flight(RP, dict(ias=(340, 648), alt=(340, 484), hdg=(544, 467), adi=(551, 688), vsi=(770, 680), nr=(905, 607), n1=(984, 762)), "c")
G = RP.ring("clock", 344, 797, 37)
dial("clk_m", *G(0, 0), 37, "Clock (AChS-1): your phone's time", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84); text(*G(0, 12), "АЧС-1", 2.4)
item("needle", "clk_h", *G(0, 0), "Clock", r=37, length=.55, look="white", cal=((0, 0), (12, 360)), up=-1.3)
item("needle", "clk_s", *G(0, 0), "Clock", r=37, length=.88, look="small", cal=((0, 0), (60, 360)))
G = RP.ring("fuel_sel", 354, 921, 29, 0)
rotary("fuel_sel", *G(0, 2), "FUEL GAUGE shows: off, all, left, right, service or extra tank", ["OFF", "ALL", "LEFT", "RIGHT", "SERVICE", "EXTRA"], 0, degs=[-105, -65, -25, 15, 50, 90], r=11, look="black", hide=True)
for _a, _s in ((-105, "ВЫКЛ"), (-65, "СУММА"), (-25, "ЛЕВ"), (15, "ПР"), (50, "РАСХ"), (90, "Д")):
    text(*G(21 * math.sin(math.radians(_a)), 2 - 21 * math.cos(math.radians(_a))), _s, 2.4)
text(*G(0, 22), "ТОПЛИВОМЕР", 2.2)
G = RP.ring("fuel", 481, 899, 37)
dial("fuel_l", *G(0, 0), 37, "Fuel (BE-09K), litres", ((0, -95), (400, -60), (800, -22), (1200, 10), (1600, 36), (2000, 60), (2400, 80), (2800, 98)), {0: "0", 400: "4", 800: "8", 1200: "12", 1600: "16", 2000: "20", 2400: "24", 2800: "28"}, 100, 400, ("ЛИТРЫ", "x100"), arcs=((0, 280, R_ARC),))
RP.lamps("lb_low", 415, 785, 457, 807, 1, 1, (("L_FUEL", "ОСТАЛОСЬ\n270 Л", RED_, "FUEL LOW: 270 litres left in the service tank"),))
RP.lamps("lb_diss", 859, 702, 900, 724, 1, 1, (("L_DISS", "ДИСС\nОТКАЗАЛ", AMB, "DOPPLER has no signal"),))
G = RP.ring("drift", 634, 892, 42)
dial("drift", *G(0, 0), 42, "Drift (DISS-15), degrees to the left or right", ((-45, -112), (45, 112)), {-40: "40", -30: "30", -20: "20", -10: "10", 0: "0", 10: "10", 20: "20", 30: "30", 40: "40"}, 2, 10, ()); text(*G(0, -13), "УГОЛ СНОСА", 2.3); text(*G(-21, 6), "ВЛЕВО", 2.1); text(*G(21, 6), "ВПРАВО", 2.1); text(*G(0, 29), "КМ/ЧАС", 2.4)
window("gs_dr", *G(0, 20), (2, 1, 0), "gs_kmh", 5.2, 7.4); lamp("DISS_P", *G(18, -5), 7, 7, "П", GRN, "Doppler: no signal, it goes by memory", 4)
G = mini(RP, "cab_t", 1000, 915, 27, "Cabin temperature (TV-1), degrees C", ((-60, -135), (0, 0), (60, 135)), {-60: "6", -30: "3", 0: "0", 30: "3", 60: "6"}, 10, 30, ("x10 °C",)); text(*G(0, 19), "КАБИНА", 2)
G = RP.box("diss", 724, 776, 914, 967, [(745, 776), (893, 776), (914, 797), (914, 946), (893, 967), (745, 967), (724, 946), (724, 797)], res=3.2)
for _y, _s in ((786, "БОКОВОЕ УКЛОНЕНИЕ КМ"), (833, "ПУТЬ КМ"), (878, "УГОЛ КАРТЫ")):
    T(G(819, _y), _s, 2.6)
window("dv_lat", *G(766, 803), (2, 1, 0), "dr_side", 4.6, 7); window("dv_way", *G(766, 850), (2, 1, 0), "dr_way", 4.6, 7); window("dv_crs", *G(766, 895), (2, 1, 0), "dr_course", 4.6, 7)
for _i, _x, _y, _l, _e in (("LAT_L", 803, 803, "ВЛЕВО", "You are left of the course line"), ("WAY_B", 803, 850, "НАЗАД", "You are behind the starting point")):
    lamp(_i, *G(_x, _y), 15, 7, _l, AMB, "Doppler: " + _e, 2.6)
for _i, _x, _y, _l, _e in (("dr_l", 850, 803, "ВЛ", "sideways distance: more to the left"), ("dr_r", 883, 803, "ВПР", "sideways distance: more to the right"), ("dr_b", 850, 850, "Н", "distance flown: less"), ("dr_f", 883, 850, "В", "distance flown: more"),
                           ("dr_m", 850, 895, "—", "course: less. Hold it"), ("dr_p", 883, 895, "+", "course: more. Hold it"), ("dr_off", 850, 940, "ОТКЛ", "stops counting"), ("dr_on", 883, 940, "ВКЛ", "starts counting from here, along the course set")):
    button(_i, *G(_x, _y), "DOPPLER COMPUTER, " + _e, 14, 7, None, None, col=(96, 40, 40)); T(G(_x, _y + 16), _l, 2.5)
lamp("DR_ON", *G(794, 942), 26, 7, "ВКЛЮЧЕНО", AMB, "Doppler computer is counting", 3)
CB = Board("c_lights", "Copilot's light", RP.at((1055 - 262) * .665, (868 - 372) * .665, .020), EAST, UP, 1105, 868, 132, 138, .665, "RIGHT", [(1105, 868), (1165, 868), (1237, 910), (1237, 1006), (1105, 1006)], base=(44, 47, 56), deep=.03, res=3)
G = CB.back(); sw("land_c", G(1172, 961), "LANDING LIGHT, copilot's: light, off, or folded away", ["LIGHT", "OFF", "FOLDED"], 2, up="СВЕТ", dn="УБРАНА"); T(G(1203, 961), "ВЫК", 2.2); T(G(1160, 890), "ФАРЫ", 3)

# --- CENTRE CONSOLE -------------------------------------------------------------------------------------------------
K = .52
_t0, _a1, _a2 = D(.80, -.512), math.radians(62), math.radians(28)
_u1 = V3(-math.cos(_a1), math.sin(_a1)); _u2 = V3(-math.cos(_a2), math.sin(_a2))
CT = Board("cons_top", "Centre console, gauges", _t0 - EAST * .2, EAST, _u1, 334, 402, 770, 253, K, "CENTRE", [(334, 420), (344, 402), (1093, 402), (1103, 420), (1103, 440), (1072, 655), (366, 655), (334, 440)], deep=.05)
CL = Board("cons", "Centre console", CT.at(0, 253 * K), EAST, _u2, 334, 655, 770, 640, K, "CENTRE", [(366, 655), (1072, 655), (1103, 1270), (1086, 1290), (360, 1295), (343, 1278)], deep=.05)


def quarter(id, G, x, y, r, name, lo, hi, step, right, drive):
    """One of the small scales a three needle gauge has: its arc opens to the inside."""
    a0, a1 = (150, 20) if not right else (-150, -20)
    cal = ((lo, a0), (hi, a1))
    cur()["dials"].append(dict(id=id + "_f", u=G(x, y)[0], v=G(x, y)[1], r=r, cal=cal, labels={}, minor=step / 2, major=step, title=(), arcs=(), ring=None, bare=True))
    for k in range(round((hi - lo) / step) + 1):
        if k % 2 == (0 if hi < 100 else 0):
            q = lo + k * step; a = math.radians(a0 + (a1 - a0) * (q - lo) / (hi - lo)); text(*G(x + math.sin(a) * r * 1.22, y - math.cos(a) * r * 1.22), f"{q:g}", 2.2)
    item("needle", id, *G(x, y), name, r=r, length=.85, look="white", cal=cal, drive=drive)


G = CT.ring("xm3", 451, 527, 34); _r = 34
cur()["dials"].append(dict(id="xm3_f", u=G(0, 0)[0], v=G(0, 0)[1], r=34, cal=((0, 0), (1, 1)), labels={}, minor=0, major=0, title=(), arcs=(), ring=None))
cur()["dials"].append(dict(id="xm3_p", u=G(0, 0)[0], v=G(0, -3)[1], r=29, cal=((0, -65), (8, 65)), labels={0: "0", 2: "2", 4: "4", 6: "6", 8: "8"}, minor=.5, major=2, title=(), arcs=((3, 4, G_ARC), (0, 2, R_ARC)), ring=None, bare=True))
item("needle", "xm_p", *G(0, -3), "Main gearbox: oil pressure, kg/cm2 (UIZ-6)", r=29, length=.80, look="white", cal=((0, -65), (8, 65)))
quarter("mid_t", G, -20, 14, 12, "Middle gearbox: oil temperature, degrees C", -50, 150, 50, False, "mid_t"); quarter("tail_t", G, 20, 14, 12, "Tail gearbox: oil temperature, degrees C", -50, 150, 50, True, "tail_t")
G = mini(CT, "xm_t", 631, 543, 27, "Main gearbox: oil temperature, tens of degrees C (TUE-48)", ((-5, -75), (15, 75)), {-5: "-5", 0: "0", 5: "5", 10: "10", 15: "15"}, 1, 5, (), arcs=((5, 8, G_ARC), (9, 10, R_ARC)))
for _e, _x in ((1, 812), (2, 983)):
    G = CT.ring(f"eng{_e}", _x, 531, 34)
    cur()["dials"].append(dict(id=f"eng{_e}_f", u=G(0, 0)[0], v=G(0, 0)[1], r=34, cal=((0, 0), (1, 1)), labels={}, minor=0, major=0, title=(), arcs=(), ring=None))
    _n = "Left" if _e == 1 else "Right"
    quarter(f"op{_e}", G, -21, 8, 14, _n + " engine: oil pressure, kg/cm2 (UIZ-3)", 0, 8, 1, False, f"op{_e}"); quarter(f"ot{_e}", G, 21, 8, 14, _n + " engine: oil temperature, degrees C (UIZ-3)", -50, 150, 50, True, f"ot{_e}")
    text(*G(-17, -20), "КГ/СМ2", 2.2); text(*G(17, -20), "°C", 2.6)
G = CT.back()
for _x, _y, _s in ((451, 622, "ПРОМЕЖУТ.   ХВОСТ."), (451, 442, "Р МАСЛА ГЛ.РЕДУКТ"), (631, 614, "ГЛАВН.РЕДУКТ"), (812, 620, "ЛЕВЫЙ ДВИГАТЕЛЬ"), (983, 620, "ПРАВЫЙ ДВИГАТЕЛЬ")):
    T(G(_x, _y), _s, 2.6)
oct_ = lambda x0, y0, x1, y1, c: [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]      # noqa: E731
G = CL.box("in4", 485, 664, 761, 776, oct_(485, 664, 761, 776, 28), res=3)
for _k, (_i, _s, _x, _e) in enumerate((("tr_yaw", "Н", 538, "pedals"), ("tr_roll", "К", 594, "roll"), ("tr_pitch", "Т", 652, "pitch"), ("tr_coll", "В", 711, "height"))):
    cur()["boxes"].append((*G(_x, 730), 24, 25)); T(G(_x, 757), _s, 3)
    item("needle", _i, *G(_x, 727), f"Autopilot's own movements (IN-4): {_e}", r=16, length=.55, look="bar_v" if _k == 0 else "bar_h", cal=((0, 0), (1, 0)), slide=(1, 0) if _k == 0 else (0, 1), up=.5)
    line(G(_x - 20, 727), G(_x - 15, 727), w=.8) if _k else line(G(_x, 712), G(_x, 716), w=.8)
G = CL.box("spuu", 796, 661, 893, 929, oct_(796, 661, 893, 929, 22), res=3)
cur()["boxes"].append((*G(844, 704), 24, 24)); line(G(819, 704), G(869, 704), w=.4)
item("needle", "spuu", *G(844, 704), "Tail rotor's pitch limit (SPUU-52): further right in thin or hot air", r=13, length=.8, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), up=.5)
T(G(844, 741), "ОТКЛ.", 2.6); T(G(812, 806), "К\nО\nН\nТ\nР\nО\nЛ\nЬ", 2.6); T(G(844, 884), "p ← o → t", 3)
item("lkey", "spuu_off", *G(844, 766), "TAIL ROTOR LIMITER: lit red while it is off; press to switch it off", d=11, col=(200, 30, 24), lamp="SPUU_OFF")
knob("spuu_test", *G(844, 811), "Tail rotor limiter test", .5, 7, "black", ends=None)
G = CL.box("ap", 374, 797, 781, 1044, oct_(374, 797, 781, 1044, 44), res=3)
for _i, _x, _y, _c, _l, _e in (("ap_yaw", 435, 830, 1, "AP_YAW", "HEADING channel (НАПРАВЛЕНИЕ): press ON"), ("ap_yaw_off", 435, 866, 0, "AP_YAW_OFF", "HEADING channel: press OFF"), ("ap_rp", 577, 829, 1, "AP_RP", "ROLL AND PITCH channels (КРЕН-ТАНГАЖ): press ON"),
                               ("ap_alt", 724, 827, 1, "AP_ALT", "HEIGHT channel (ВЫСОТА): press ON to hold a hover"), ("ap_alt_off", 724, 864, 0, "AP_ALT_OFF", "HEIGHT channel: press OFF")):
    item("lkey", _i, *G(_x, _y), "AUTOPILOT AP-34, " + _e, d=11, col=(40, 150, 60) if _c else (200, 30, 24), lamp=_l)
    T(G(_x + (34 if _x < 700 else -34), _y) if _x != 577 else G(577, 855), "ВКЛ." if _c else "ОТКЛ.", 2.4)
line(G(374, 931), G(781, 931), w=.5); line(G(476, 938), G(476, 1024), w=1.2); line(G(675, 938), G(675, 1022), w=1.2)
for _x, _s in ((430, "НАПРАВЛЕНИЕ"), (524, "КРЕН"), (628, "ТАНГАЖ"), (724, "ВЫСОТА")):
    T(G(_x, 918), _s, 2.9)
for _i, _x, _e in (("ap_k_yaw", 428, "heading: turn it to steer the held course"), ("ap_k_roll", 524, "bank trim"), ("ap_k_pitch", 628, "pitch trim")):
    knob(_i, *G(_x, 984), "AUTOPILOT, " + _e, .5, 11.5, "bar", ends=None); line(*[G(_x + 32 * math.sin(math.radians(a)), 978 - 32 * math.cos(math.radians(a))) for a in range(-50, 51, 10)], w=.6)
toggle("ap_test", *G(724, 984), "AUTOPILOT, height channel test", ["UP", "0", "DOWN"], 1, spring=(0, 2), hide=True); T(G(688, 980), "К\nО\nН\nТ\nР", 2.2); T(G(574, 1027), "АВТОПИЛОТ", 4.4)
G = CL.box("erd", 374, 1135, 789, 1244, res=3); T(G(585, 1146), "КОНТРОЛЬ", 3.6); T(G(585, 1233), "КОНТРОЛЬ", 3.6)
for _e, _x, _y in ((1, 413, 474), (2, 751, 691)):
    _n = "LEFT" if _e == 1 else "RIGHT"
    toggle(f"erd{_e}", *G(_x, 1190), f"GOVERNOR (ЭРД), {_n} ENGINE: ON lets the electronics hold the rotor speed", ON, 0, hide=True); T(G(_x, 1222), "ЭРД", 2.6)
    toggle(f"chr{_e}", *G(_y, 1190), f"EMERGENCY POWER (ЧР), {_n} ENGINE: lets it give more if the other one fails", ON, 1, hide=True); T(G(_y, 1163), "ЧР", 2.6)
    toggle(f"st{_e}t", *G(528 if _e == 1 else 638, 1190), f"Free turbine protection test, {_n} engine", ["CT1", "WORK", "CT2"], 1, spring=(0, 2), hide=True)
T(G(385, 1190), "В\nК\nЛ\n↕\nО\nТ\nК\nЛ", 1.9); T(G(778, 1190), "В\nК\nЛ\n↕\nО\nТ\nК\nЛ", 1.9)
for _x, _a, _b in ((528, "СТ1", "СТ2"), (582, "ТК ПРАВ", "ТК ЛЕВ"), (638, "СТ1", "СТ2")):
    T(G(_x, 1163), _a, 2.4); T(G(_x, 1217), _b, 2.4)
toggle("tkt", *G(582, 1190), "Compressor speed test", ["RIGHT", "WORK", "LEFT"], 1, spring=(0, 2), hide=True); T(G(555, 1190), "РАБ", 2.4); T(G(611, 1190), "ОТА", 2.4)
G = CL.box("aux", 788, 940, 917, 1230, [(788, 940), (907, 940), (917, 1230), (850, 1230), (848, 1098), (839, 1087), (788, 1087)], res=3)
T(G(817, 972), "СЕТЬ\nНА ВУ", 2.4); cover("net_vu", G(820, 1030), "EMERGENCY NET (СЕТЬ НА ВУ): all consumers to the rectifiers", ["OFF", "ON"]); T(G(797, 1020), "В\nК\nЛ\n↕\nВ\nЫ\nК", 1.9)
toggle("trafo", *G(880, 1025), "INSTRUMENT TRANSFORMER: main or spare", ["MAIN", "SPARE"], 0, hide=True); T(G(878, 976), "ОСНОВ", 2.4); T(G(880, 1070), "ЗАПАСН", 2.4); T(G(902, 1020), "Т\nР\nА\nН\nС\nФ", 1.9)
toggle("lamp_test", *G(884, 1158), "LAMP TEST: hold it up and every signal lamp lights", ["LAMPS", "0", "FLASHER"], 1, spring=(0, 2), hide=True); T(G(881, 1111), "СИГНАЛ\nЛАМП", 2.4); T(G(885, 1205), "МИГАЛКИ", 2.4); T(G(859, 1158), "П\nР\nО\nВ", 2)
G = CL.box("r863m", 936, 745, 1041, 844, res=3)
toggle("r863_src", *G(969, 797), "RADIO R-863: frequency by hand (NU) or by the channel knob in the roof (DU)", ["CHANNEL", "HAND"], 1, hide=True); T(G(967, 756), "ЗУ", 2.6); T(G(970, 834), "НУ", 2.6); T(G(949, 797), "К\nО\nМ\nА\nН\nД", 1.9)
toggle("r863_sq2", *G(1012, 797), "RADIO R-863: noise blanker", ON, 1, hide=True); T(G(1010, 756), "ПШ", 2.6); T(G(1032, 797), "В\nК\nЛ\n↕\nО\nТ\nК\nЛ", 1.8)
G = CL.box("r863", 911, 860, 1068, 1018, res=3)
lamp("R863", *G(952, 894), 7, 7, None, GRN, "Radio R-863 is on"); T(G(951, 921), "АП", 3); T(G(989, 899), "РК", 3); T(G(1028, 921), "ПШ", 3)
toggle("r863_ap", *G(953, 946), "RADIO R-863: guard receiver", ON, 1, hide=True); toggle("r863_rk", *G(989, 924), "RADIO R-863: homing with the radio compass", ON, 1, hide=True); toggle("r863_sq", *G(1029, 946), "RADIO R-863: squelch", ON, 0, hide=True)
knob("r863_vol", *G(993, 988), "RADIO R-863: volume", .6, 9, "black", ends=None)
G = CL.box("r863f", 918, 1018, 1072, 1256, [(918, 1018), (1068, 1018), (1072, 1256), (922, 1256)], res=3); T(G(995, 1080), "Р-863  МГЦ", 2.8); line(G(918, 1140), G(1070, 1140), w=.4); line(G(918, 1168), G(1070, 1168), w=.4)
window("r863_a", *G(960, 1110), (5, 4, 3), "r863_khz", 6.0, 9); window("r863_b", *G(1026, 1110), (2, 1, 0), "r863_khz", 6.0, 9)
for _k, (_x, _e) in enumerate(((954, "ten megahertz"), (982, "megahertz"), (1024, "tenths"), (1051, "hundredths"))):
    item("wheel", f"r863_w{_k}", *G(_x, 1212), "RADIO R-863, frequency: " + _e, w=9, h=13, drive=f"r863_w{_k}", place=0, start=[2, 7, 5, 0][_k], chars="0123456789")

# --- THE ROOF ------------------------------------------------------------------------------------------------------
FORE = unit(V3(.27, .11))                                     # from the windscreen back, up the picture
_fo = D(1.13, .515)
KC = .385                                                     # the enlarged picture of the middle one
OC = Board("over_c", "Centre overhead console", _fo + FORE * .324 - EAST * .26, EAST, FORE, 15, 15, 1350, 842, KC, "ROOF", [(38, 15), (1342, 15), (1350, 62), (1365, 70), (1365, 842), (1350, 857), (30, 857), (15, 842), (15, 70), (30, 62)])
_up = np.cross(EAST, FORE)                                   # out of its face: down
_DR = math.radians(17)
_wl = EAST * math.cos(_DR) - _up * math.sin(_DR); _wr = EAST * math.cos(_DR) + _up * math.sin(_DR)
KL, KR = .753, .62
OL = Board("over_l", "Left overhead console", OC.at(-3, 0) - _wl * .418, _wl, FORE, 193, 208, 555, 430, KL, "ROOF", [(205, 208), (741, 208), (748, 240), (748, 625), (740, 638), (201, 638), (193, 625), (193, 240)])
OR = Board("over_r", "Right overhead console", OC.at(523, 0), _wr, FORE, 193, 198, 682, 523, KR, "ROOF", [(200, 198), (868, 198), (875, 240), (875, 700), (860, 721), (208, 721), (193, 700), (193, 240)])

LAMP_W = (150, 150, 140)
OC.lamps("lb_fire", 120, 86, 446, 214, 4, 3, (
    ("F_ENG1", "ПОЖАР\nЛЕВ ДВИГ", RED_, "FIRE in the left engine bay"), ("F_ENG2", "ПОЖАР\nПРАВ ДВИГ", RED_, "FIRE in the right engine bay"), ("F_KO50", "ПОЖАР\nКО-50", RED_, "FIRE in the heater bay"), ("F_XMSN", "ПОЖАР\nРЕД ВСУ", RED_, "FIRE in the gearbox and APU bay"),
    ("B1_1", "1 ОЧЕРЕДЬ\nЛЕВ ДВИГ", AMB, "First bottle ready for the left engine"), ("B1_2", "1 ОЧЕРЕДЬ\nПР ДВИГ", AMB, "First bottle ready for the right engine"), ("B1_3", "1 ОЧЕРЕДЬ\nКО-50", AMB, "First bottle ready for the heater"), ("B1_4", "1 ОЧЕРЕДЬ\nРЕД ВСУ", AMB, "First bottle ready for gearbox and APU"),
    ("B2_1", "2 ОЧЕРЕДЬ\nЛЕВ ДВИГ", AMB, "Second bottle ready for the left engine"), ("B2_2", "2 ОЧЕРЕДЬ\nПР ДВИГ", AMB, "Second bottle ready for the right engine"), ("B2_3", "2 ОЧЕРЕДЬ\nКО-50", AMB, "Second bottle ready for the heater"), ("B2_4", "2 ОЧЕРЕДЬ\nРЕД ВСУ", AMB, "Second bottle ready for gearbox and APU")), 2.4)
G = OC.box("fire", 27, 220, 563, 490, res=2.8); T(G(285, 241), "ПРОТИВОПОЖАРНАЯ СИСТЕМА", 4); T(G(286, 262), "РУЧНОЕ ВКЛЮЧЕНИЕ", 3.2)
for _r, _y in ((1, 312), (2, 410)):
    T(G(62, _y), "ОЧЕРЕДЬ\n" + "I" * _r, 2.7)
    for _k, (_x, _e) in enumerate(((139, "the left engine"), (234, "the right engine"), (330, "the KO-50 heater"), (427, "the gearbox and APU"))):
        key(f"fb{_r}_{_k + 1}", G(_x, _y), f"FIRE BOTTLE, {'first' if _r == 1 else 'second'} shot into the bay of {_e}")
key("fb_reset", G(512, 361), "FIRE SIGNAL OFF: press when the fire is out")
G = OC.box("ftest", 576, 84, 987, 327, res=2.8); T(G(760, 98), "КОНТРОЛЬ ДАТЧИКОВ", 3.2); lamp("F_TEST", *G(756, 134), 26, 11, "НЕИСПРАВН", RED_, "Fire sensors: test or fault", 3)
sw("fire_pwr", G(645, 222), "FIRE SYSTEM: up arms the extinguishers, down only tests the sensors", ["EXTINGUISH", "TEST"], 1); T(G(643, 167), "ОГНЕТУ\nШЕНИЕ", 2.8); T(G(648, 298), "ДАТЧИ\nКОВ", 2.8)
sw("squib", G(727, 222), "Fire bottle cartridges test", ["II", "I"], 1); T(G(727, 175), "II", 2.8); T(G(730, 298), "ПИРО\nПАТРОНОВ", 2.8); T(G(688, 272), "КОНТРОЛЬ", 2.8)
rotary("fire_ch", *G(886, 216), "Fire sensors test: which channel", ["OFF", "CHECK", "1", "2", "3", "4", "5", "6"], 0, degs=[-105, -78, -45, -18, 12, 42, 72, 100], r=13, look="black", hide=True)
for _a, _s in ((-105, "ВЫК"), (-76, "КОНТР"), (-45, "1"), (-18, "2"), (12, "3"), (42, "4"), (72, "5"), (100, "6")):
    text(G(886, 216)[0] + 25 * math.sin(math.radians(_a)), G(886, 216)[1] - 25 * math.cos(math.radians(_a)), _s, 2.8)
G = mini(OC, "apu_egt", 1116, 188, 28.5, "APU exhaust temperature, hundreds of degrees C", ((0, -122), (9, 122)), {0: "0", 3: "3", 6: "6", 9: "9"}, .5, 1, ("x100°C",), arcs=((8.8, 9, R_ARC),)); G = mini(OC, "apu_air", 1269, 202, 19, "APU air pressure for the starters, kg/cm2", ((0, -90), (3, 90)), {0: "0", 1: "1", 2: "2", 3: "3"}, .2, 1, ("КГ/СМ2",))
# the start boxes: one plate for the APU and the engines
G = OC.box("start", 437, 362, 999, 793, [(572, 362), (999, 362), (999, 793), (437, 793), (437, 577), (572, 577)], res=2.8)
T(G(790, 379), "ЗАПУСК ТУРБОАГРЕГАТА", 3.8); T(G(676, 413), "ЗАПУСК", 3); line(G(572, 576), G(676, 576), w=.5); line(G(925, 576), G(999, 576), w=.5)
sw("apu_mode", G(642, 463), "APU: START, CRANK without fuel, or a dry start", ["START", "CRANK", "DRY"], 0); T(G(605, 465), "ПРО\nКРУТ", 2.7); T(G(641, 514), "ЛОЖНЫЙ\nЗАПУСК", 2.7)
key("apu_start", G(712, 463), "APU START (ЗАПУСК): press it 2 to 3 seconds"); key("apu_stop", G(946, 463), "APU STOP (ВЫКЛ АИ-9В)"); T(G(946, 404), "ВЫКЛ\nАИ-9В", 2.7)
lamp("A_AUTO", *G(812, 463), 28, 13, "АВТОМАТ\nВКЛЮЧЕН", GRN, "APU: its automatic start runs", 3)
for _i, _x, _l, _c, _e in (("A_OIL", 716, "Р МАСЛА\nНОРМА", GRN, "APU: oil pressure is right"), ("A_RPM", 797, "ОБОРОТЫ\nНОРМА", GRN, "APU: speed is right, it gives air to the starters"), ("A_OVER", 878, "ОБОРОТЫ\nПРЕВЫШ", RED_, "APU: overspeed")):
    lamp(_i, *G(_x, 554), 27, 12, _l, _c, _e, 3)
T(G(728, 597), "ЗАПУСК ДВИГАТЕЛЕЙ", 3.8); key("eng_start", G(538, 632), "ENGINE START (ЗАПУСК): turns the engine picked below with the APU's air"); T(G(538, 688), "З А П У С К", 3); key("eng_abort", G(896, 632), "STOP THE START (ПРЕКРАЩ ЗАПУСКА)"); T(G(907, 686), "ПРЕКРАЩ ЗАПУСКА", 2.6)
lamp("E_AUTO", *G(718, 632), 28, 13, "АВТОМАТ\nВКЛЮЧЕН", GRN, "ENGINE START: the automatic start runs, do not start the other engine", 3)
T(G(725, 694), "ВНИМАНИЕ\nНЕ ПРОИЗВОДИ ЗАПУСКА\nДРУГОГО ДВИГАТЕЛЯ ДО\nОТКЛЮЧЕНИЯ АВТОМАТА", 2.3)
sw("eng_sel", G(492, 741), "ENGINE TO START: left or right", ["LEFT", "RIGHT"], 0, side=True); T(G(496, 704), "ЛЕВ ↔ ПРАВ", 2.7)
sw("eng_mode", G(586, 741), "ENGINES: START, or CRANK without fuel", ["START", "CRANK"], 0); T(G(586, 783), "ПРОКРУТ", 2.5)
lamp("E_STARTER", *G(735, 771), 28, 12, "СТАРТЕР\nРАБОТАЕТ", GRN, "ENGINE START: the starter turns the engine", 3)
sw("ign_test", G(896, 755), "Ignition test: left or right engine", ["LEFT", "0", "RIGHT"], 1, side=True, spring=(0, 2)); T(G(907, 722), "ПРОВЕРКА ЗАЖИГАН\nЛЕВ ↔ ПРАВ", 2.5)
# hydraulics
mini(OC, "hyd_m", 162, 590, 19, "Main hydraulic system, tens of kg/cm2", ((0, -90), (10, 90)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("x10 КГ/СМ2",)); mini(OC, "hyd_s", 295, 590, 19, "Standby hydraulic system, tens of kg/cm2", ((0, -90), (10, 90)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("x10 КГ/СМ2",))
G = OC.box("hyd", 30, 648, 429, 793, res=2.8); T(G(235, 676), "ГИДРОСИСТЕМА", 3.8)
sw("hyd_main", G(102, 733), "MAIN HYDRAULICS (ОСНОВН): ON", start=0, up="ОСНОВН"); T(G(50, 735), "ВКЛ\n↕\nВЫК", 2.5)
lamp("H_MAIN", *G(185, 726), 29, 13, "ОСНОВН\nВКЛЮЧЕНА", GRN, "Main hydraulic system has pressure", 3); lamp("H_STBY", *G(268, 726), 29, 13, "ДУБЛИР\nВКЛЮЧЕНА", RED_, "Standby hydraulic system works: the main one has failed", 3)
cover("hyd_stby", G(347, 730), "STANDBY HYDRAULICS (ДУБЛИР): cover down = ready to take over", ["READY", "OFF"], 0, "Amber"); T(G(405, 735), "ВКЛ\n↕\nВЫК", 2.5); T(G(384, 662), "ДУБЛИР", 2.5)
G = OC.back(); key("hyd_off", G(395, 551), "Hold: standby hydraulics off, to test the main system", None, 9, (180, 70, 30), ring=False); T(G(395, 594), "ОТКЛ\nДУБЛИР", 2.8)
# fuel
G = OC.box("fuelp", 1006, 270, 1356, 752, res=2.8); T(G(1106, 298), "ТЕМПЕР ГАЗОВ\nАГРЕГАТ", 3); T(G(1275, 298), "ДАВЛ ВОЗДУХА\nАИ-9В", 3); line(G(1006, 322), G(1356, 322), w=.5); T(G(1180, 340), "ТОПЛИВНАЯ СИСТЕМА", 3.6)
T(G(1090, 372), "ПЕРЕКРЫВ КРАНЫ\nЛЕВ     ПРАВ", 2.6); T(G(1260, 372), "КОЛЬЦЕВ\nБАКОВ", 2.5); T(G(1323, 372), "ПЕРЕ\nПУСК", 2.5); T(G(1018, 445), "О\nТ\nК\nР\n↕\nЗ\nА\nК\nР", 2.0)
cover("fire_t1", G(1062, 445), "FUEL SHUT-OFF VALVE, LEFT ENGINE: cover down = open. Shut it on a fire", ["OPEN", "SHUT"]); cover("fire_t2", G(1122, 445), "FUEL SHUT-OFF VALVE, RIGHT ENGINE: cover down = open. Shut it on a fire", ["OPEN", "SHUT"])
cover("ring_v", G(1262, 445), "RING VALVE of the tanks (КОЛЬЦЕВ): cover down = automatic", ["AUTO", "SHUT"], 0, "Amber"); cover("bypass", G(1323, 445), "BYPASS VALVE (ПЕРЕПУСК): lets one main tank run over into the other", ["OFF", "ON"], 0, "Smoke")
for _i, _x, _l, _e in (("V_1", 1064, "ЛЕВЫЙ\nЗАКРЫТ", "Left shut-off valve is SHUT"), ("V_2", 1144, "ПРАВЫЙ\nЗАКРЫТ", "Right shut-off valve is SHUT"), ("V_R", 1222, "КОЛЬЦЕВ\nЗАКРЫТ", "Ring valve is shut"), ("V_B", 1301, "ПЕРЕПУСК\nВКЛЮЧЕН", "Bypass valve is open")):
    lamp(_i, *G(_x, 566), 27, 13, _l, AMB, _e, 3)
sw("fuel_chk", G(1055, 650), "FUEL GAUGE: refuelling, or check", ["REFUEL", "0", "CHECK"], 1); T(G(1055, 611), "ЗАПРАВ", 2.6); T(G(1053, 690), "КОНТР", 2.6)
sw("fp_s", G(1117, 650), "SERVICE TANK PUMP (РАСХОД): feeds both engines", dn="РАСХОД", size=2.6); sw("fp_l", G(1206, 650), "LEFT TANK PUMP (ЛЕВЫЙ): keeps the service tank full", dn="ЛЕВЫЙ", size=2.6); sw("fp_r", G(1295, 650), "RIGHT TANK PUMP (ПРАВЫЙ): keeps the service tank full", dn="ПРАВЫЙ", size=2.6)
T(G(1204, 724), "НАСОСЫ БАКОВ", 3.6)
OC.lamps("lb_pump", 1078, 752, 1323, 793, 3, 1, (("P_S", "РАСХОД\nРАБОТАЕТ", GRN, "Service tank pump works"), ("P_L", "ЛЕВЫЙ\nРАБОТАЕТ", GRN, "Left tank pump works"), ("P_R", "ПРАВЫЙ\nРАБОТАЕТ", GRN, "Right tank pump works")), 3)

# left overhead: weapons, anti-ice, the radio's channels
G = OL.box("arm_p", 197, 243, 361, 597, res=2.8); T(G(278, 253), "УПРАВЛЕНИЕ СТРЕЛЬБОЙ РС", 2.7)
sw("rkt_n", G(247, 286), "ROCKETS for one press: 8, 16 or 4 (the game fires half of that)", ["8", "16", "4"], 2, up="ПО 8", dn="ПО 4"); T(G(270, 285), "ПО 16", 2.3); T(G(228, 286), "О\nЧ\nЕ\nР", 2)
sw("rkt_p", G(302, 292), "ROCKET PODS: 1-2-5-6, automatic, or 3-4", ["1-2-5-6", "AUTO", "3-4"], 1, up="1-2-5-6", dn="3-4"); T(G(322, 293), "АВТ", 2.3)
line(G(233, 320), G(361, 320), w=.5); line(G(233, 320), G(233, 398), w=.5); line(G(197, 398), G(233, 398), w=.5); T(G(300, 331), "УПРАВЛЕНИЕ СТРЕЛЬБОЙ", 2.3)
sw("gun_sel", G(222, 370), "GUN SELECTOR: UPK gun pods, PKT machine guns (none fitted) or rockets", ["UPK", "PKT", "RS"], 0, up="УПК", dn="РС"); T(G(205, 369), "ПКТ", 2.0)
sw("burst_sw", G(262, 370), "GUN PODS: burst limited by the knob, or free", ["LIMITED", "FREE"], 1, up="С ОГРАН", dn="БЕЗ ОГР"); knob("burst", *G(309, 368), "Length of a burst: only the free setting is used in the game", .5, 15, "black", ends=None); T(G(320, 408), "УСТАНОВКА\nДЛИНЫ ОЧЕРЕДИ", 2.3)
rotary("gun_var", *G(222, 456), "Which outer and inner guns fire: pods of other fits", ["800 IN", "ALL", "622"], 1, -60, 60, 9, "black", hide=True); T(G(235, 429), "ВАРИАНТЫ", 2.5); T(G(210, 490), "800\nИЛИ\n624", 2.1)
cover("gun_800", G(262, 458), "Gun fit 624 + 800: not on this aircraft", ["OFF", "ON"], 0, "Smoke")
for _i, _x, _e in (("rel_l", 285, "left"), ("rel_r", 331, "right")):
    rotary(_i, *G(_x, 513), f"RELOAD, {_e} guns: cartridges I, II, III", ["II", "I", "III"], 1, -55, 55, 9, "black", hide=True); T(G(_x, 494), "I", 2.3); T(G(_x - 19, 534), "II", 2.3); T(G(_x + 19, 534), "III", 2.3)
T(G(313, 484), "ПЕРЕЗАРЯДКА 624", 2.4); T(G(310, 547), "ПИРОПАТРОНЫ\nЛЕВ       ПРАВ", 2.3); sw("gun_cam", G(237, 565), "GUN CAMERA (ФКП)", up="ФКП")
G = OL.box("ice", 369, 244, 626, 370, res=2.8); T(G(490, 252), "ПРОТИВООБЛЕДЕНИТЕЛЬНАЯ СИСТЕМА", 2.8)
sw("ice_mode", G(385, 305), "ANTI-ICE, all: by hand, or automatic", ["HAND", "AUTO"], 1, up="РУЧН", dn="АВТОМ"); key("ice_off", G(422, 305), "ANTI-ICE OFF", "ВЫК", 15); T(G(404, 275), "ОБЩЕЕ", 2.5)
for _i, _x, _u, _d, _e in (("ice_e1", 458, "ВКЛ", "ДВИГ ПЗУ\nЛЕВ", "LEFT ENGINE and its dust filter"), ("ice_e2", 506, None, "ДВИГ ПЗУ\nПРАВ", "RIGHT ENGINE and its dust filter"), ("ice_w", 540, None, "СТЕКОЛ", "WINDSCREENS"), ("ice_r", 573, None, "РИО-3", "ICE WARNING SENSOR (RIO-3)")):
    sw(_i, G(_x, 305), f"ANTI-ICE, {_e}: by hand", up=_u, dn=_d, size=2.1)
T(G(515, 275), "О Б О Г Р Е В    Р У Ч Н О Е", 2.4); key("ice_chk", G(607, 307), "Ice warning sensor: test", "КОНТР\nРИО-3", 8, (190, 188, 180), ring=False)
OL.lamps("lb_ice1", 365, 370, 408, 412, 1, 2, (("I_ICE", "ОБЛЕДЕН", AMB, "ICE on the aircraft"), ("I_ON", "ПОС\nВКЛЮЧЕНА", GRN, "Anti-ice system is on")))
OL.lamps("lb_ice2", 440, 370, 524, 437, 2, 3, (("I_E1", "ОБОГР ЛЕВ\nДВИГ", GRN, "Left engine is heated"), ("I_E2", "ОБОГР ПР\nДВИГ", GRN, "Right engine is heated"), ("I_P1L", "ЛЕВ ПЗУ\nПЕРЕД", GRN, "Left dust filter, front, is heated"), ("I_P1R", "ПР ПЗУ\nПЕРЕД", GRN, "Right dust filter, front, is heated"), ("I_P2L", "ЛЕВ ПЗУ\nЗАДН", GRN, "Left dust filter, rear, is heated"), ("I_P2R", "ПР ПЗУ\nЗАДН", GRN, "Right dust filter, rear, is heated")))
OL.lamps("lb_rio", 585, 370, 627, 392, 1, 1, (("I_RIO", "ОБОГРЕВ\nИСПРАВЕН", GRN, "Ice warning sensor: its heater works"),))
G = OL.box("load", 387, 469, 540, 581, res=2.8)
rotary("ice_amp", *G(462, 528), "AMMETER shows the current of: rotor blade sections, tail rotor, windscreens, dust filters", ["OFF", "1", "2", "3", "4", "TAIL", "GLASS", "DUST L", "DUST R"], 0, degs=[-120, -90, -60, -35, -10, 20, 50, 80, 110], r=13, look="black", hide=True)
for _a, _s in ((-120, "ВЫК"), (-90, "1"), (-60, "2"), (-35, "3"), (-10, "4"), (22, "ХВ"), (50, "СТ"), (78, "ЛЕВ"), (108, "ПР")):
    text(G(462, 528)[0] + 25 * math.sin(math.radians(_a)), G(462, 528)[1] - 25 * math.cos(math.radians(_a)), _s, 2.8)
T(G(462, 476), "ТОК ПОТРЕБИТЕЛЕЙ", 2.7)
mini(OL, "ice_a", 589, 480, 20, "Current of the anti-ice system, tens of amperes", ((0, -100), (15, 100)), {0: "0", 5: "5", 10: "10", 15: "15"}, 1, 5, ("A x10",))
OL.lamps("lb_sec", 545, 535, 632, 580, 2, 2, tuple((f"I_S{k}", f"{k} СЕКЦИЯ", GRN, f"Rotor blades, section {k}, is heated") for k in (1, 2, 3, 4)))
G = OL.box("r863am", 650, 250, 733, 320, [(660, 250), (733, 250), (733, 320), (668, 320), (650, 300), (650, 262)], res=2.8); T(G(694, 256), "КОМАНД РС", 2.6); sw("r863_am", G(694, 285), "RADIO R-863: FM or AM", ["FM", "AM"], 1); T(G(715, 268), "ЧМ", 2.4); T(G(715, 302), "АМ", 2.4)
G = OL.box("r863ch", 645, 322, 738, 474, res=2.8); T(G(693, 392), "К А Н А Л", 3.4); drum("r863_chn", *G(693, 338), 2, "RADIO R-863: channel", "r863_ch", 5, 8)
item("cross", "r863_ch", *G(701, 428), "RADIO R-863, CHANNEL 1 to 20: used with the switch on the console at CHANNEL", r=20, pos=[str(k) for k in range(1, 21)], start=0, degs=[18 * k for k in range(20)])

# right overhead: radio compasses, compass, heater
G = OR.box("ark9", 251, 240, 605, 459, oct_(251, 240, 605, 459, 18), res=2.8)
rotary("ark9_mode", *G(459, 293), "RADIO COMPASS ARK-9: off, compass, antenna or loop", ["OFF", "COMPASS", "ANTENNA", "LOOP"], 0, degs=[-75, -32, 32, 75], r=11, look="black", hide=True)
for _x, _y, _s in ((406, 292, "ВЫКЛ"), (440, 262, "КОМП"), (484, 262, "АНТ"), (512, 292, "РАМКА")):
    T(G(_x, _y), _s, 2.5)
dial("ark9_sig", *G(376, 266), 13, "ARK-9: strength of the beacon", ((0, -60), (1, 60)), {}, .2, 1, (), drive="ark9_sig"); knob("ark9_vol", *G(315, 266), "ARK-9: volume", .5, 8, "black", ends=None); knob("ark9_tone", *G(568, 302), "ARK-9: turns the loop", .5, 9, "black", ends=None)
sw("ark9_tlf", G(270, 322), "ARK-9: speech or code", ["VOICE", "CODE"], 0); T(G(288, 312), "ТЛФ", 2.3); T(G(288, 334), "ТЛГ", 2.3)
for _i, _x, _s, _e, _st in (("b", 374, "РЕЗЕРВНЫЙ\nБ", "spare", 4), ("d", 549, "ОСНОВНОЙ\nД", "main", 6)):
    cur()["boxes"].append((*G(_x - 25, 396), 21, 10))
    rotary(f"ark9_{_i}", *G(_x + 22, 393), f"ARK-9, {_e} beacon: hundreds of kHz", [str(k) for k in range(1, 13)], _st - 1, degs=[30 * k for k in range(12)], r=17, look="black", hide=True)
    for _k in range(4):
        item("drum", f"ark9_{_i}f_{3 - _k}", *G(_x - 38 + _k * 9, 396), f"ARK-9, {_e} beacon, kHz", w=4.6, h=7, drive=f"ark9_{_i}_khz", place=3 - _k, start=0, chars="0123456789")
    knob(f"ark9_{_i}t", *G(_x - 82, 403), f"ARK-9, {_e} beacon: fine tuning, 0 to 90 kHz", 0, 8.5, "black", ends=None)
    T(G(_x, 432), _s, 2.5); T(G(_x, 368), "150-1290 КГЦ", 2.2)
G = OR.box("arkud", 615, 239, 875, 474, res=2.8); T(G(682, 251), "АРК-УД", 3)
for _k, (_i, _x) in enumerate((("UD_1", 749), ("UD_2", 784), ("UD_3", 820))):
    lamp(_i, *G(_x, 259), 9, 9, None, GRN, "ARK-UD: " + ("narrow band", "wide band", "pulses")[_k])
rotary("ud_mode", *G(781, 319), "RESCUE RADIO COMPASS ARK-UD: finds crews that bailed out. Off, narrow, wide, pulse or with the radio", ["OFF", "NARROW", "WIDE", "PULSE", "RADIO"], 0, degs=[-85, -45, -10, 32, 78], r=13, look="black", hide=True)
for _x, _y, _s in ((732, 302, "ВЫКЛ"), (742, 288, "УП"), (773, 286, "ШП"), (808, 289, "И"), (828, 303, "РПК")):
    T(G(_x, _y), _s, 2.4)
rotary("ud_ch", *G(781, 401), "ARK-UD: channel", [str(k) for k in range(1, 7)], 0, degs=[-85, -52, -20, 20, 52, 85], r=13, look="black", hide=True); T(G(773, 356), "КАНАЛЫ", 2.8)
for _k, _a in enumerate((-85, -52, -20, 20, 52, 85)):
    text(G(781, 401)[0] + 21 * math.sin(math.radians(_a)), G(781, 401)[1] - 21 * math.cos(math.radians(_a)), str(_k + 1), 2.6)
sw("ud_sens", G(665, 323), "ARK-UD: sensitivity", ["HIGH", "LOW"], 0, up="ЧУВСТВ"); sw("ud_band", G(665, 377), "ARK-UD: VHF or UHF", ["VHF", "UHF"], 0, up=None); T(G(645, 358), "УКВ", 2.5); T(G(645, 392), "ДЦВ", 2.5)
knob("ud_vol", *G(679, 428), "ARK-UD: volume", .5, 9, "black", ends=None); key("ud_test", G(725, 432), "ARK-UD: test", None, 8, (110, 70, 40), ring=False); T(G(727, 412), "КОНТР.", 2.5)
key("ud_l", G(808, 432), "ARK-UD: turns its antenna left", None, 8, (110, 70, 40), ring=False); key("ud_r", G(843, 432), "ARK-UD: turns its antenna right", None, 8, (110, 70, 40), ring=False); T(G(826, 451), "Л  АНТ.  П", 2.6)
G = OR.box("gmk", 642, 502, 875, 627, res=2.8)
rotary("gmk_ns", *G(690, 522), "COMPASS SYSTEM GMK-1: northern or southern half of the world", ["N", "S"], 0, -40, 80, 7, "black", hide=True); T(G(692, 545), "СЕВ ЮЖН", 2.3)
rotary("gmk_mode", *G(830, 522), "COMPASS SYSTEM GMK-1: magnetic, or free gyro", ["MAGNETIC", "GYRO"], 0, -40, 80, 7, "black", hide=True); T(G(830, 545), "МК    ГПК", 2.3)
knob("gmk_lat", *G(766, 583), "COMPASS SYSTEM GMK-1: latitude", .55, 12, "bar", ends=None); T(G(762, 614), "ШИРОТА", 2.6); sw("gmk_set", G(830, 594), "COMPASS SYSTEM GMK-1: turns the card left or right", ["LEFT", "0", "RIGHT"], 1, side=True, spring=(0, 2)); T(G(834, 575), "ЗК", 2.6)
sw("gmk_tst", G(690, 594), "COMPASS SYSTEM GMK-1: test at 0 or 300 degrees", ["0", "OFF", "300"], 1, side=True, spring=(0, 2)); T(G(690, 575), "КОНТР.", 2.4); lamp("GMK", *G(762, 526), 9, 9, None, AMB, "Compass system: lining itself up")
G = OR.box("ark9bd", 509, 485, 605, 571, oct_(509, 485, 605, 571, 22), res=2.8); sw("ark9_bd", G(558, 541), "ARK-9: spare (B) or main (D) beacon", ["SPARE", "MAIN"], 1, side=True); T(G(526, 543), "Б", 3.4); T(G(588, 543), "Д", 3.4); T(G(557, 502), "АРК-9", 2.8)
OR.lamps("lb_ko", 232, 527, 388, 555, 3, 1, (("K_IGN", "ПОДОГРЕВ", AMB, "Heater KO-50: glow plug warms up"), ("K_FAN", "КО-50\nРАБОТАЕТ", GRN, "Heater KO-50 burns"), ("K_ERR", "НЕИСПР", RED_, "Heater KO-50 failed")))
G = OR.box("ko50", 197, 555, 426, 689, res=2.8); T(G(314, 565), "СИСТЕМА КО-50", 3); key("ko_start", G(228, 625), "HEATER KO-50: START", "ЗАПУСК", 15)
sw("ko_mode", G(290, 627), "HEATER KO-50: by hand or automatic", ["HAND", "AUTO"], 1, up="РУЧН", dn="АВТОМ"); sw("ko_pow", G(351, 627), "HEATER KO-50: priming, full or medium heat", ["PRIME", "FULL", "MEDIUM"], 2, up="ЗАЛИВКА", dn="СРЕДН\nРЕЖИМ"); T(G(327, 627), "ПОЛН", 2.2); sw("ko_fan", G(394, 627), "HEATER KO-50: fan", dn="ВЕНТИЛ")
G = OR.ring("ko_t", 468, 636, 22, 0); knob("ko_temp", *G(0, 0), "HEATER KO-50: temperature wanted, 0 to 30 degrees", .5, 10, "black", ends=None)
for _k in range(7):
    _a = math.radians(-135 + 45 * _k); text(*G(17.5 * math.sin(_a), -17.5 * math.cos(_a)), str(5 * _k), 2.7)

# --- CIRCUIT BREAKERS behind them, on the roof ---------------------------------------------------------------------
_bk = unit(V3(.30, .085)); _bo = D(1.462, .652)
GANGS = {}                                                    # bar -> the switches it pushes up


def gang(B, id, G, x0, x1, y, name, ids, on):
    GANGS[id] = ids
    item("lever", id, *G((x0 + x1) / 2, y), name + ": the bar pushes the whole row ON", look="gang", pos=["UP", "DOWN"], start=0 if on else 1, swing=(-62, 0), wide=(x1 - x0) * B.k)


def az(B, G, x, y, id, name, on):
    toggle(id, *G(x, y), name + " breaker", ON, 0 if on else 1, hide=True)


KB = .3578
BR = Board("brk_r", "Right circuit breakers", _bo + _bk * .311 + EAST * .002, EAST, _bk, 143, 97, 1350, 869, KB, "ROOF", [(150, 97), (1400, 97), (1450, 112), (1484, 150), (1493, 195), (1493, 955), (1480, 966), (143, 966), (143, 160)])
_rows = (
    (260, 330, "cb1", "Breakers, front of row 1 (engine start)", "cb2", "Breakers, row 1 right (autopilot, hydraulics, radio)",
     (("cb_apu", "APU start"), ("cb_apu_ign", "APU ignition"), ("cb_start", "Engine start"), ("cb_ign", "Engine ignition"), ("cb_rpm", "Engine speed control"), ("cb_x1", "Spare 1"), ("cb_lock", "Cargo lock, main"), ("cb_lock2", "Cargo lock, spare"), ("cb_turn", "Turn indicator"),
      ("cb_ap", "Autopilot, main"), ("cb_apfr", "Autopilot friction"), ("cb_apmu", "Electric clutches of the stick"), ("cb_hydm", "Main hydraulics"), ("cb_hyds", "Standby hydraulics"), ("cb_spu", "Intercom SPU-7"), ("cb_rv", "Radar altimeter"), ("cb_r863", "Command radio R-863"), ("cb_6201", "IFF 6201")),
     "|ЗАПУСК\nТУРБ|ТУРБ\nЗАЖИГ|ЗАПУСК\nДВИГ|ДВИГ\nЗАЖИГ|УПРАВЛ\nОБОРОТЫ||ЗАМОК\nОСНОВН|ЗАМОК\nДУБЛИР|УКАЗАТ\nПОВОРОТ|АП\nОСНОВН|АП\nФРИКЦ|ЭЛЕКТРО\nМУФТЫ|ГИДРО\nОСНОВН|ГИДРО\nДУБЛИР|СПУ|ВЫСОТО\nМЕР|КОМАНД\nРС|6201"),
    (502, 571, "cb3", "Breakers, row 2 left (fuel system)", "cb4", "Breakers, row 2 right (fire system, radio compass, Doppler)",
     (("cb_byp", "Bypass valve"), ("cb_sov1", "Left shut-off valve"), ("cb_sov2", "Right shut-off valve"), ("cb_fgauge", "Fuel gauge"), ("cb_fps", "Service tank pump"), ("cb_fpl", "Left tank pump"), ("cb_fpr", "Right tank pump"), ("cb_x2", "Spare 2"), ("cb_spuu", "Tail rotor limiter SPUU-52"),
      ("cb_fwarn", "Fire warning"), ("cb_f1a", "Fire bottles, first shot, main"), ("cb_f1b", "Fire bottles, first shot, spare"), ("cb_f2a", "Fire bottles, second shot, main"), ("cb_f2b", "Fire bottles, second shot, spare"), ("cb_ark", "Radio compass, medium wave"), ("cb_arku", "Radio compass, VHF"), ("cb_diss", "Doppler DISS-15"), ("cb_x3", "Spare 3")),
     "|КРАН\nПЕРЕПУС|КРАН\nЛЕВЫЙ|КРАН\nПРАВЫЙ|ТОПЛИ\nВОМЕР|НАСОС\nРАСХОД|НАСОС\nЛЕВОГО|НАСОС\nПРАВОГО||СПУУ-52|СИГНА\nЛИЗАЦ|1 ОЧЕРЕДЬ\nОСНОВН|1 ОЧЕРЕДЬ\nДУБЛИР|2 ОЧЕРЕДЬ\nОСНОВН|2 ОЧЕРЕДЬ\nДУБЛИР|КОМПАС\nСВ|КОМПАС\nУКВ|ДИСС|"),
    (742, 816, "cb5", "Breakers, row 3 left (lights)", "cb6", "Breakers, row 3 right (anti-ice, wipers, heater)",
     (("cb_ll1", "Left landing light, movement"), ("cb_ll2", "Left landing light"), ("cb_lr1", "Right landing light, movement"), ("cb_lr2", "Right landing light"), ("cb_ano", "Navigation lights"), ("cb_form", "Formation lights"), ("cb_sig", "Signal lamps and flasher"), ("cb_prf1", "Light PRF-4, left"), ("cb_prf2", "Light PRF-4, right"),
      ("cb_ice", "Anti-ice control"), ("cb_ice1", "Anti-ice, left engine"), ("cb_ice2", "Anti-ice, right engine"), ("cb_rio", "Ice warning"), ("cb_icew", "Windscreen heat"), ("cb_wip1", "Left wiper"), ("cb_wip2", "Right wiper"), ("cb_x4", "Spare 4"), ("cb_ko", "Heater KO-50")),
     "|ФАРА ЛЕВ\nУПРАВЛ|ФАРА ЛЕВ\nСВЕТ|ФАРА ПР\nУПРАВЛ|ФАРА ПР\nСВЕТ|АНО|СТРОЕВ\nОГНИ|ПРОВЕРК\nЛАМП|ПРФ-4\nЛЕВ|ПРФ-4\nПРАВ|УПРАВ\nЛЕНИЕ|ПЗУ ДВ\nЛЕВОГО|ПЗУ ДВ\nПРАВОГО|РИО-3|СТЕКОЛ|СТЕКЛ\nЛЕВЫЙ|СТЕКЛ\nПРАВЫЙ||КО-50"))
_X = [203 + 63.3 * k for k in range(9)] + [825 + 63.3 * k for k in range(9)]
for _y, _ly, _g1, _e1, _g2, _e2, _list, _ru in _rows:
    G = BR.back()
    for _x, (_i, _n) in zip(_X, _list):
        az(BR, G, _x, _y, _i, _n, False)
    gang(BR, _g1, G, 165, 748, _y + 8, _e1, [i for i, _ in _list[:9]], False); gang(BR, _g2, G, 787, 1370, _y + 8, _e2, [i for i, _ in _list[9:]], False)
    G = BR.box("t_" + _g1, 160, _ly + 2, 1380, _ly + 80, lift=.002, res=2.8)
    for _x, _s in zip(_X, _ru.split("|")[1:]):
        T(G(_x, _ly + 41), _s, 2.8)
    T(G(768, _ly + 41), "ВКЛ\n↕\nВЫК", 2.6)
KD = .3933
BL = Board("brk_l", "Left circuit breakers", _bo + _bk * .311 - EAST * .485, EAST, _bk, 97, 22, 1228, 791, KD, "ROOF", [(170, 22), (1310, 22), (1325, 50), (1325, 800), (1312, 813), (108, 813), (97, 800), (97, 95), (120, 48)])
_wl_, _w2 = [932 + 58.5 * k for k in range(7)], None
for _y, _ly, _g, _e, _list, _ru in (
    (165, 236, "cb7", "Breakers, weapons row 1", (("cb_esbr", "Bomb release box"), ("cb_bomb", "Bomb fuzes"), ("cb_bctl", "Bomb control"), ("cb_eng", "Engineer's equipment"), ("cb_rs", "Rockets and guns, firing"), ("cb_rsig", "Rockets and guns, signals"), ("cb_cam", "Gun camera and heating")), "ЭСБР|ВЗРЫВ|УПРАВ\nЛЕНИЕ|ИНЖЕНЕР\nОБОРУД|СТРЕЛЬБА|СИГНА\nЛИЗАЦ|ОБОГРЕВ\nФКП"),
    (387, 453, "cb8", "Breakers, weapons row 2", (("cb_311", "Fuse panel 311"), ("cb_go1", "Outer gun pod, left"), ("cb_go2", "Outer gun pod, right"), ("cb_gi1", "Inner gun pod, left"), ("cb_gi2", "Inner gun pod, left, second gun"), ("cb_gi3", "Inner gun pod, right"), ("cb_gi4", "Inner gun pod, right, second gun")), "311|ГУВ\nЛЕВ|ГУВ\nПРАВ|622\nЛЕВ|622\nПРАВ|622\nЛЕВ|622\nПРАВ"),
    (603, 668, "cb9", "Breakers, weapons row 3", (("cb_el1", "Electric trigger, left"), ("cb_el2", "Electric trigger, right"), ("cb_pkt", "PKT machine guns"), ("cb_jet1", "Emergency drop, bombs"), ("cb_jet2", "Emergency drop, power"), ("cb_jet3", "Emergency drop, live"), ("cb_flare", "Signal flares and horn")), "СПУСК\nЛЕВ|СПУСК\nПРАВ|ПКТ|СБРОС\nБОМБ|СБРОС\nСИЛОВОЙ|СБРОС\nВЗРЫВ|РАКЕТЫ\nСИРЕНА")):
    G = BL.back()
    for _x, (_i, _n) in zip(_wl_, _list):
        az(BL, G, _x, _y, _i, _n, True)
    gang(BL, _g, G, 896, 1310, _y + 8, _e, [i for i, _ in _list], True)
    G = BL.box("t_" + _g, 858, _ly - 2, 1308, _ly + 70, lift=.002, res=2.8); T(G(884, _ly + 34), "ВКЛ\n↕\nВЫК", 2.4)
    for _x, _s in zip(_wl_, _ru.split("|")):
        T(G(_x, _ly + 34), _s, 2.8)
BL.lamps("lb_arm1", 620, 118, 698, 158, 1, 1, (("W_MASTER", "РС ГУВ\nВКЛЮЧЕНЫ", RED_, "WEAPONS ARE LIVE"),), 3)
BL.lamps("lb_arm2", 241, 164, 852, 247, 8, 2, tuple(
    [(f"W_B{k}", f"{k}\nБОМБА", AMB, f"Bomb rack {k}: empty, bombs are not used in the game") for k in (1, 2, 3, 4)] + [(f"W_R{k}", f"БЛОК {k}\nПУСТ" , AMB, f"Rocket pod {k} is empty") for k in (1, 2, 5, 6)]
    + [("W_UPK1", "УПК ЛЕВ\nГОТОВ", GRN, "Left gun pod is ready"), ("W_UPK2", "УПК ПР\nГОТОВ", GRN, "Right gun pod is ready"), ("W_RS", "РС\nГОТОВЫ", GRN, "Rockets are ready"), ("W_PUS", "ПУС\nВЗВЕДЕН", GRN, "Rocket firing gear stands at its first pair"),
       ("W_VZ", "ВЗРЫВ", RED_, "Bombs would be dropped live"), ("W_ESBR", "ЭСБР\nВКЛЮЧ", AMB, "Bomb release box is on"), ("W_KMG", "КМГУ", AMB, "Bomblet pods: none fitted"), ("W_FKP", "ФКП", GRN, "Gun camera is on")]), 2.8)
G = BL.box("arm", 364, 250, 852, 630, [(364, 250), (852, 250), (852, 630), (764, 630), (760, 565), (364, 560)], res=2.8); T(G(536, 268), "АВАРИЙНЫЙ РЕЖИМ", 3.4); line(G(640, 252), G(640, 300), G(568, 300), G(568, 505), G(364, 505), w=.5); T(G(788, 276), "ГЛАВНЫЙ\nВЫКЛЮЧ", 3)
cover("em_live", G(434, 362), "EMERGENCY DROP, live bombs: none hang on this aircraft", ["SAFE", "LIVE"]); T(G(434, 446), "ВЗРЫВ", 2.8); cover("em_drop", G(527, 362), "EMERGENCY DROP: nothing hangs on the racks that could fall", ["SAFE", "DROP"]); T(G(536, 466), "СБРОС\nБОМБ БЛ ГУВ", 2.8)
sw("arm_mv", G(626, 362), "MASTER SWITCH, mines", dn=None); T(G(622, 440), "ГЛАВНЫЙ\nВЫКЛЮЧ МВ", 2.7); key("pus", G(720, 350), "ROCKET FIRING GEAR (ВЗВЕДЕНИЕ ПУС): back to the first pair", None, 17); T(G(716, 410), "ВЗВЕДЕНИЕ\nПУС", 2.7)
sw("arm", G(812, 362), "MASTER SWITCH OF ROCKETS AND GUNS (РС ГУВ)", tip="red"); T(G(806, 402), "РС ГУВ", 2.7); T(G(838, 350), "В\nК\nЛ\n↕\nВ\nЫ\nК", 2.0); key("arm_test", G(809, 472), "WEAPON LAMPS TEST", None, 17); T(G(806, 528), "ПРОВЕРКА\nЛАМП", 2.7); T(G(806, 610), "ПОДСВЕТ\nПРИЦЕЛА", 2.7)
BL.sub("i_sight", *[a - b for a, b in zip(BL.mm(812, 692), (17, 17))], 34, 34, .003); knob("sight", 17, 17, "GUNSIGHT PKV: brightness of its ring", .8, 13, "black", ends=None)
G = BL.box("ammo", 335, 568, 760, 798, base=TEAL, lift=.007, res=2.8, shape=[(350, 568), (745, 568), (760, 583), (760, 783), (745, 798), (350, 798), (335, 783), (335, 583)])
for _k, (_x, _n, _dr) in enumerate(((405, "left gun pod", "ammo_l"), (548, "machine guns, none fitted", "ammo_0"), (690, "right gun pod", "ammo_r"))):
    cur()["boxes"].append((*G(_x, 690), 28, 60)); drum(f"am{_k}", *G(_x, 712), 3, "ROUNDS LEFT, " + _n, _dr, 6, 10); lamp(f"AM_{_k}", *G(_x, 626), 11, 11, None, RED_, "Rounds are running out: " + _n); T(G(_x, 755), "ОСТАТОК\nПАТРОНОВ", 2.4)

# --- THE CORNERS AND THE SIDES -------------------------------------------------------------------------------------
P1 = (1.325, .408, .838)                                     # where the corner panel meets the side console over the window


def solve(a, b, c):
    """Right and up of the plane through a and b (its lower edge, left to right) and c above them."""
    r = unit(b - a); q = c - a; u = unit(q - r * np.dot(q, r))
    return r, u


def corner(id, name, WB, sd):
    f = WB.at(WB.w + 2, WB.h) if sd > 0 else WB.at(-2, WB.h)
    a = WB.at(WB.w + 2, WB.h - 245) if sd > 0 else WB.at(-2, WB.h - 245)
    p = D(P1[0], P1[1], sd * P1[2])
    lo, hi = (f, p) if sd > 0 else (p, f)
    r, u = solve(lo, hi, a)
    w, h, ax = np.linalg.norm(hi - lo) * 1000, np.dot(a - lo, u) * 1000, np.dot(a - lo, r) * 1000
    return lo + u * h / 1000, r, u, w, h, ax, a, p


for sd, id_, W_, n_ in ((-1, "tri_l", OL, "Left corner panel"), (1, "tri_r", OR, "Right corner panel")):
    o, r, u, w, h, ax, A_, P_ = corner(id_, n_, W_, sd)
    x0, x1, y0, y1 = (199, 738, 158, 624) if sd < 0 else (204, 742, 131, 597)
    k = w / (x1 - x0)
    X, Y = (lambda q, x0=x0, k=k: x0 + q / k), (lambda q, y1=y1, k=k, h=h: y1 - h / k + q / k)
    B = Board(id_, n_, o, r, u, x0, y1 - h / k, x1 - x0, h / k, k, "ROOF", [(X(max(ax - 12, 0)), Y(0)), (X(min(ax + 12, w)), Y(0)), (x1, Y(h - 16)), (x1, y1), (x0, y1), (x0, Y(h - 16))], deep=.04)
    if sd < 0:
        TL, CORN_L = B, (A_, P_)
        B.dx = -20
        G = B.box("corn_l", 288, 324, 648, 549, [(362, 324), (524, 324), (548, 345), (643, 452), (648, 549), (288, 549), (288, 452), (342, 345)], res=3)
        rotary("wip_l", *G(420, 383), "WIPER, left: off, start, reset, first and second speed", ["OFF", "START", "RESET", "SLOW", "FAST"], 0, degs=[-90, -45, 45, 135, 215], r=9, look="black", hide=True); T(G(420, 347), "ПУСК СБРОС", 2.2); T(G(383, 383), "ВЫК", 2.2); T(G(424, 422), "2СКОР 1СКОР\nСТЕКЛООЧИСТИТЕЛЬ", 2.2)
        sw("spuu_pwr", G(538, 390), "TAIL ROTOR LIMITER SPUU-52: ON", dn="СПУУ-52", size=2.2); T(G(506, 390), "В\nК\nЛ\n↕\nВ\nЫ\nК", 1.8)
        sw("dome_l", G(318, 473), "CEILING LIGHT, left: red, off, white", ["RED", "OFF", "WHITE"], 1, up="КРАСН", dn="БЕЛЫЙ", size=2.0)
        for _i, _x, _l, _e in (("fan_l", 360, "ВЕНТИ\nЛЯТОР", "FAN, left"), ("agb_l", 404, "АВИА\nГОРИЗ", "PILOT'S HORIZON (AGB-3K): ON"), ("vk53", 454, "ВК-53", "GYRO CORRECTION SWITCH VK-53: ON"), ("rv_pwr", 506, "РВ", "RADAR ALTIMETER POWER (РВ): ON"), ("ri65", 565, "РИ-65", "VOICE WARNING RI-65: ON")):
            sw(_i, G(_x, 473), _e, dn=_l, size=2.0)
        key("pvd_t1", G(626, 473), "PITOT HEAT TEST, left: the lamp says it works", "КОНТР\nПВД", 9, (190, 188, 180), 2.0, ring=False)
        B.dx = 0
        B.lamps("lb_tl", 532, 550, 640, 580, 2, 1, (("RI65", "ВКЛЮЧИ\nРИ-65", AMB, "Switch the voice warning RI-65 ON"), ("PVD1", "ОБОГРЕВ\nИСПРАВЕН", GRN, "Left pitot tube is heated")), 2.4)
    else:
        TR, CORN_R = B, (A_, P_)
        B.dx = 20
        G = B.box("corn_r", 293, 297, 651, 521, [(414, 297), (580, 297), (603, 318), (651, 425), (651, 521), (293, 521), (299, 425), (394, 318)], res=3)
        rotary("wip_r", *G(412, 358), "WIPER, right: off, start, reset, first and second speed", ["OFF", "START", "RESET", "SLOW", "FAST"], 0, degs=[-90, -45, 45, 135, 215], r=9, look="black", hide=True); T(G(432, 322), "ПУСК СБРОС", 2.0); T(G(379, 362), "ВЫК", 2.0); T(G(416, 397), "2СКОР 1СКОР\nСТЕКЛООЧИСТИТЕЛЬ", 2.2)
        for _i, _x, _y, _l, _e in (("lt_55", 491, 355, "ПОДСВЕТ\n5,5В", "PANEL LIGHT of the Doppler and the long range radio"), ("laring", 541, 355, "ЛАРИНГ", "THROAT MICROPHONES"), ("ud_lock", 580, 355, "АРК-УД", "Radio and ARK-UD: one at a time"), ("diss_pwr", 365, 446, "ДИСС", "DOPPLER DISS-15: ON"), ("yadro_pwr", 414, 446, "СВЯЗН\nРС", "LONG RANGE RADIO Yadro: ON"),
                                       ("gmk_pwr", 455, 446, "ГМК-1", "COMPASS SYSTEM GMK-1: ON"), ("astro", 497, 446, "АСТРО\nКОМПАС", "Star compass: none fitted"), ("agb_r", 539, 446, "АВИА\nГОРИЗ", "COPILOT'S HORIZON (AGB-3K): ON"), ("fan_r", 581, 446, "ВЕНТИ\nЛЯТОР", "FAN, right")):
            sw(_i, G(_x, _y), _e, dn=_l, size=2.0)
        sw("dome_r", G(623, 446), "CEILING LIGHT, right: red, off, white", ["RED", "OFF", "WHITE"], 1, up="КРАСН", dn="БЕЛЫЙ", size=2.0)
        key("pvd_t2", G(315, 484), "PITOT HEAT TEST, right: the lamp says it works", None, 9, (190, 188, 180), ring=False); T(G(317, 452), "КОНТР\nПВД", 2.0)
        B.dx = 0
        B.lamps("lb_tr", 299, 522, 352, 551, 1, 1, (("PVD2", "ОБОГРЕВ\nИСПРАВЕН", GRN, "Right pitot tube is heated"),), 2.4)


def side_board(id, name, front, apex, back, sd, w, h, kw):
    """A console along the roof's side: its lower edge over the window from `front` to `back`, leaning in to `apex`."""
    lo, hi = (back, front) if sd < 0 else (front, back)
    r, u = solve(lo, hi, apex)
    o = lo + u * h * kw["k"] / 1000 if sd > 0 else hi - r * w * kw["k"] / 1000 + u * h * kw["k"] / 1000
    return Board(id, name, o, r, u, w=w, h=h, light="SIDES", **kw)


# left side: read facing port, so its picture runs from aft to the front
SL = side_board("side_l", "Left side console", CORN_L[1], CORN_L[0], D(1.95, .440, -1.000), -1, 983, 373, dict(x0=22, y0=207, k=.655, shape=[(78, 207), (928, 207), (940, 225), (949, 266), (1005, 565), (990, 580), (35, 580), (22, 560), (60, 230)]))
G = SL.box("red_l", 71, 238, 277, 355, res=2.8); T(G(174, 249), "КРАСНЫЙ ПОДСВЕТ", 3)
for _k, (_x, _e) in enumerate(((121, "left instrument panel"), (224, "roof panels"))):
    knob(f"lt_l{_k + 1}", *G(_x, 304), f"RED LIGHT, group {_k + 1}: {_e}", 0, 14, "tall", ends=("ВЫК", "ЯРК")); T(G(_x, 349), f"ГРУППА {_k + 1}", 2.4)
SL.lamps("lb_rt", 262, 363, 344, 385, 2, 1, (("RT1", "РТ ЛЕВ\nРАБОТАЕТ", AMB, "LEFT ENGINE: its temperature limiter holds it back"), ("RT2", "РТ ПРАВ\nРАБОТАЕТ", AMB, "RIGHT ENGINE: its temperature limiter holds it back"))); SL.lamps("lb_sarpp", 357, 363, 399, 385, 1, 1, (("SARPP", "САРПП\nРАБОТАЕТ", GRN, "Flight recorder runs"),))
G = SL.box("ctl", 52, 387, 432, 498, res=2.8); T(G(240, 488), "К О Н Т Р О Л Ь", 3)
for _i, _x, _l, _e in (("t_iv", 98, "ИВ-500Е", "Test of the vibration meter"), ("t_egt0", 157, "ЗЕМЛЯ", "Test of the exhaust gauges, engines off: the needles rise"), ("t_egt1", 208, "ВОЗДУХ", "Test of the exhaust gauges, engines on: the needles drop"), ("t_rt1", 276, "ЛЕВОГО РТ", "Test of the temperature limiter, left engine"), ("t_rt2", 327, "ПРАВОГО РТ", "Test of the temperature limiter, right engine")):
    key(_i, G(_x, 433), _e, _l, 15, size=2.1)
sw("sarpp", G(382, 436), "FLIGHT RECORDER SARPP: by hand, or automatic after lift-off", ["HAND", "AUTO"], 1, up="РУЧН", dn="АВТОМ\nСАРПП-12")
for _r, _y in ((1, 263), (2, 319)):
    G = SL.box(f"ep{_r}", 319, _y - 24, 501, _y + 23, res=2.8); toggle(f"sig{_r}", *G(334, _y - 2), f"SIGNAL FLARES, set {_r}: power", ON, 1, hide=True, tip="white"); T(G(336, _y - 18), "ВКЛ", 2.1); T(G(336, _y + 17), "ВЫКЛ", 2.1)
    for _k, _c in enumerate(((190, 30, 24), (30, 140, 50), (214, 176, 30), (220, 220, 214))):
        button(f"sig{_r}_{_k + 1}", *G(364 + 36 * _k, _y), f"SIGNAL FLARE, set {_r}: {('red', 'green', 'yellow', 'white')[_k]}", 13, 13, None, None, "round", _c)
G = mini(SL, "air_p", 503, 412, 25, "Compressed air for the brakes, kg/cm2", ((0, -125), (100, 125)), {0: "0", 25: "25", 50: "50", 75: "75", 100: "100"}, 5, 25, ("КГ/СМ2",)); text(*G(0, 19), "ВОЗДУХ", 2); G = mini(SL, "brk_p", 597, 412, 25, "Wheel brakes, kg/cm2", ((0, -125), (60, 125)), {0: "0", 20: "20", 40: "40", 60: "60"}, 5, 20, ("КГС",)); text(*G(0, 19), "ТОРМОЗ", 2)
G = SL.ring("ri65", 566, 292, 34, 0)
for _i, _a, _b, _l, _lv, _e in (("ri_rep", 0, -23, "ПОВТОР", -15, "say it again"), ("ri_off", -24, 1, "ОТКЛ", -7, "silence this message"), ("ri_test", 0, 24, "ПРОВЕРКА", 15, "test")):
    button(_i, *G(_a, _b), "VOICE WARNING RI-65: " + _e, 7, 7, None, None, "round", (150, 90, 50)); text(*G(_a, _lv), _l, 2.4)
toggle("ri_amp", *G(22, 0), "VOICE WARNING RI-65: loud", ON, 0, hide=True); text(*G(20, -14), "УСИЛ", 2.3); text(*G(20, 14), "ВЫКЛ", 2.3)
SL.dx = -12
G = SL.box("iff_e", 633, 270, 702, 361, res=2.8); T(G(667, 303), "СТИРАН БЕДСТВ", 2.2); cover("iff_erase", G(653, 328), "IFF: ERASE the codes", ["SAFE", "ERASE"]); cover("iff_sos", G(685, 328), "IFF: DISTRESS signal", ["OFF", "ON"])
SL.dx = -40
G = SL.box("iff", 740, 303, 859, 414, oct_(740, 303, 859, 414, 14), res=2.8)
rotary("iff_code", *G(800, 385), "IFF 6201: codes", ["AUTO", "CODE", "CHANNEL"], 0, -45, 45, 8, "black", hide=True); T(G(800, 362), "АВТ КД КП", 2.4); sw("iff_dev", G(759, 367), "IFF 6201: set 1 or 2", ["2", "1"], 1); sw("iff_main", G(840, 367), "IFF 6201: working or spare", ["SPARE", "WORK"], 1); T(G(822, 342), "ЗАПАСНОЙ", 2.0); T(G(840, 400), "РАБ", 2.2)
for _i, _x in (("iff_b1", 778), ("iff_b2", 821)):
    lamp(_i.upper(), *G(_x, 325), 8, 8, None, GRN, "IFF 6201 " + ("answers" if _i[-1] == "1" else "is asked"))
SL.lamps("lb_iff", 791, 427, 835, 451, 1, 1, (("IFF_SP", "ВКЛЮЧИ\nЗАПАСНОЙ", AMB, "IFF: switch to the spare set"),))
SL.dx = -52
G = SL.box("cvr", 874, 243, 997, 346, res=2.8); T(G(936, 337), "НЕПРЕРЫВНАЯ РАБОТА", 2.1); knob("cvr_dim", *G(973, 264), "VOICE RECORDER P-503: its light", .5, 9, "black", ends=None); sw("cvr_on", G(910, 302), "VOICE RECORDER P-503", dn=None); lamp("CVR", *G(908, 262), 9, 9, None, RED_, "Voice recorder runs"); T(G(888, 283), "ЗАПИСЬ", 2.1)
sw("cvr_auto", G(940, 312), "VOICE RECORDER: runs always, or starts with your voice", ["ALWAYS", "VOICE"], 0); T(G(940, 286), "АВТОПУСК", 2.0); sw("cvr_spu", G(970, 305), "VOICE RECORDER: intercom or throat microphone", ["SPU", "LAR"], 0); T(G(986, 288), "СПУ", 2.0)
SL.dx = 0
G = SL.box("horn", 435, 459, 663, 543, res=2.8); line(G(503, 459), G(503, 543), w=.4); line(G(572, 459), G(572, 543), w=.4); T(G(468, 468), "ВОЗДУХ", 2.3); T(G(600, 468), "ТОРМОЗ", 2.3)
key("ano_code", G(472, 505), "NAVIGATION LIGHTS flash while you hold it", "КОД-АНО", 15, size=2.2); key("horn", G(539, 505), "HORN (СИРЕНА): warns people on the ground", "СИРЕНА", 15, size=2.2)
sw("ext_auto", G(619, 505), "EXTERNAL LOAD: drops by itself when it touches the ground", ["AUTO DROP", "OFF"], 1, up="АВТОМ СБРОС", dn="ВНЕШН\nПОДВЕСКА", size=2.1)
SL.lamps("lb_horn", 527, 543, 569, 564, 1, 1, (("HORN", "СИРЕНА\nВКЛЮЧЕНА", GRN, "The horn sounds"),)); SL.lamps("lb_door", 581, 543, 664, 564, 2, 1, (("HOOK", "ЗАМОК\nОТКРЫТ", AMB, "Load hook is open"), ("DOORS", "СТВОРКИ\nОТКРЫТЫ", AMB, "A door is open")))

# right side: read facing starboard, front first
SR = side_board("side_r", "Right side console", CORN_R[1], CORN_R[0], D(1.80, .428, 1.005), 1, 650, 348, dict(x0=223, y0=250, k=.76, shape=[(272, 250), (838, 250), (846, 280), (873, 588), (860, 598), (236, 598), (223, 585), (251, 331), (262, 262)]))
SR.dx = 30
G = SR.box("red_r", 232, 292, 412, 392, res=2.8); T(G(322, 300), "КРАСНЫЙ ПОДСВЕТ", 3)
for _k, (_x, _e) in enumerate(((275, "right instrument panel"), (374, "centre and side consoles"))):
    knob(f"lt_r{_k + 1}", *G(_x, 345), f"RED LIGHT, group {_k + 1}: {_e}", 0, 14, "tall", ends=("ВЫК", "ЯРК")); T(G(_x, 386), f"ГРУППА {_k + 1}", 2.4)
SR.dx = 0
G = mini(SR, "apu_amp", 556, 356, 20, "Current of the APU's generator, hundreds of amperes", ((-1, -115), (4, 115)), {0: "0", 1: "1", 2: "2", 3: "3", 4: "4"}, .2, 1, ("A x100",))
G = SR.box("dc", 582, 291, 838, 442, res=2.8); T(G(712, 300), "ПОСТОЯННЫЙ ТОК", 3.2)
rotary("dc_sel", *G(631, 352), "DC VOLTMETER shows: off, battery I, II, APU generator, bus, rectifiers, ground power", ["OFF", "BATT 1", "BATT 2", "APU GEN", "BATT BUS", "RECT BUS", "GROUND"], 0, degs=[-120, -85, -50, -15, 20, 55, 90], r=13, look="black", hide=True)
for _a, _s in ((-120, "ВЫК"), (-85, "АК I"), (-50, "АК II"), (-14, "РЕЗ Г"), (22, "Ш АК"), (56, "Ш ВЫП"), (92, "АЭР")):
    text(G(631, 352)[0] + 25 * math.sin(math.radians(_a)), G(631, 352)[1] - 24 * math.cos(math.radians(_a)), _s, 2.3)
sw("batt1", G(708, 340), "BATTERY I (АККУМУЛ I): ON"); sw("batt2", G(736, 340), "BATTERY II (АККУМУЛ II): ON"); T(G(722, 315), "АККУМУЛ\nI        II", 2.4); sw("gen_apu", G(763, 340), "APU GENERATOR (РЕЗЕРВН ГЕНЕРАТ): ON"); T(G(766, 315), "РЕЗЕРВН\nГЕНЕРАТ", 2.2); T(G(692, 340), "В\nК\nЛ\n↕\nВ\nЫ\nК", 1.7)
knob("dc_reg", *G(804, 340), "APU GENERATOR: voltage", .5, 13, "bar", ends=None); T(G(804, 377), "РЕГУЛИР\nНАПРЯЖ", 2.2); T(G(804, 312), "М ↔ Б", 2.4)
for _k, _x in enumerate((631, 672, 714)):
    sw(f"rect{_k + 1}", G(_x, 415), f"RECTIFIER {'I' * (_k + 1)} (ВЫПРЯМИТЕЛЬ): ON"); T(G(_x, 397), "I" * (_k + 1), 2.4)
T(G(672, 387), "ВЫПРЯМИТЕЛИ", 2.6); sw("gpu_dc", G(754, 415), "GROUND POWER, direct current: none is plugged in"); T(G(754, 393), "АЭРОД\nПИТАН", 2.3); sw("eq_test", G(796, 415), "EQUIPMENT TEST (ПРОВЕРКА ОБОРУД): feeds everything from the APU's generator"); T(G(796, 393), "ПРОВЕРКА\nОБОРУД", 2.3)
SR.lamps("lb_pzu", 495, 445, 567, 464, 2, 1, (("PZU1", "ЛЕВ ПЗУ\nВКЛЮЧЕН", GRN, "Left engine's dust filter works"), ("PZU2", "ПР ПЗУ\nВКЛЮЧЕН", GRN, "Right engine's dust filter works")))
SR.lamps("lb_dc", 624, 445, 803, 464, 5, 1, (("R1_OFF", "ВУ-1\nНЕ РАБ", AMB, "Rectifier I does not work"), ("R2_OFF", "ВУ-2\nНЕ РАБ", AMB, "Rectifier II does not work"), ("R3_OFF", "ВУ-3\nНЕ РАБ", AMB, "Rectifier III does not work"), ("GPU_DC", "АЭРОД\nВКЛЮЧЕН", GRN, "Ground power is plugged in"), ("EQ_T", "ПРОВЕРК\nОБОРУД", AMB, "Equipment test is on")))
G = SR.box("lts", 317, 466, 838, 566, res=2.8); T(G(326, 511), "В\nК\nЛ\n↕\nВ\nЫ\nК", 1.7)
for _i, _x, _p, _s, _l, _e in (
        ("cab_stby", 342, ON, 1, "ДЕЖУРН", "CABIN LIGHTS, dim: ON"), ("cab_lt", 370, ON, 1, "ОБЩЕЕ", "CABIN LIGHTS: ON"), ("ano", 398, ["BRIGHT", "OFF", "DIM"], 1, "АНО", "NAVIGATION LIGHTS: bright, off, dim"), ("form", 426, ["BRIGHT", "OFF", "DIM"], 1, "СТРОЕВ", "FORMATION LIGHTS: bright, off, dim"),
        ("tip_lt", 453, ON, 1, "КОНТУР", "ROTOR TIP LIGHTS: ON"), ("beacon", 481, ON, 1, "МАЯК", "FLASHING BEACON (МАЯК): ON"), ("pzu1", 510, ON, 1, "ПЗУ ЛЕВ", "DUST FILTER, LEFT ENGINE (ПЗУ): ON"), ("pzu2", 550, ON, 1, "ПЗУ ПР", "DUST FILTER, RIGHT ENGINE (ПЗУ): ON"),
        ("pvd1", 580, ON, 1, "ПВД ЛЕВ", "PITOT HEAT, LEFT (ПВД): ON"), ("pvd2", 608, ON, 1, "ПВД ПР", "PITOT HEAT, RIGHT (ПВД): ON"), ("clk_heat", 636, ON, 1, "ЧАСОВ", "CLOCK HEAT: ON"), ("bat_heat", 665, ON, 1, "АККУМ", "BATTERY HEAT: ON"), ("flasher", 729, ON, 1, "МИГАЛКА", "WARNING FLASHER (МИГАЛКА): red lamps flash"), ("lamp_dim", 806, ["NIGHT", "DAY"], 1, "ДЕНЬ", "SIGNAL LAMPS: dimmed at night, or full")):
    sw(_i, G(_x, 512), _e, _p, _s, dn=_l, size=1.95)
T(G(398, 485), "ЯРКО", 2.2); T(G(426, 485), "ЯРКО", 2.2); T(G(806, 485), "НОЧЬ", 2.2); T(G(356, 548), "ОСВЕЩЕНИЕ", 2.4); T(G(426, 548), "О Г Н И", 2.4); T(G(530, 548), "ДВИГАТ", 2.4); T(G(622, 548), "О Б О Г Р Е В", 2.4)

# right rear: generators and gauges, on the wall behind the copilot
_tl, _tr = D(1.865, .600, .888), D(2.115, .600, .960); _bl = D(1.865, .065, 1.090)
_r, _u = solve(_bl, _bl + (_tr - _tl), _tl)
KQ = .75
RR = Board("rear_r", "Right rear console", _tl, _r, _u, 326, 196, 332, 719, KQ, "SIDES", deep=.05)
G = RR.back(); T(G(468, 209), "ПОСТОЯННЫЙ ТОК", 4.2); T(G(462, 432), "ПЕРЕМЕННЫЙ ТОК", 4.2); T(G(505, 316), "I — ТОК АККУМУЛ — II", 2.8); T(G(465, 417), "I — ТОК ВЫПРЯМИТЕЛЕЙ — III", 2.8); T(G(505, 537), "I — ТОК ГЕНЕРАТ — II", 2.8)
for _i, _x, _y, _n, _c, _l, _t in (
        ("dc_v", 391, 278, "Direct current, volts", ((0, -120), (30, 120)), {0: "0", 10: "1", 20: "2", 30: "3"}, "V x10"), ("bat_a1", 468, 278, "Battery I, amperes", ((-100, -120), (400, 120)), {0: "0", 100: "1", 200: "2", 300: "3", 400: "4"}, "A x100"), ("bat_a2", 545, 278, "Battery II, amperes", ((-100, -120), (400, 120)), {0: "0", 100: "1", 200: "2", 300: "3", 400: "4"}, "A x100"),
        ("rect_a1", 391, 378, "Rectifier I, amperes", ((-100, -120), (400, 120)), {0: "0", 100: "1", 200: "2", 300: "3", 400: "4"}, "A x100"), ("rect_a2", 468, 378, "Rectifier II, amperes", ((-100, -120), (400, 120)), {0: "0", 100: "1", 200: "2", 300: "3", 400: "4"}, "A x100"), ("rect_a3", 545, 378, "Rectifier III, amperes", ((-100, -120), (400, 120)), {0: "0", 100: "1", 200: "2", 300: "3", 400: "4"}, "A x100"),
        ("ac_v", 391, 499, "Alternating current, volts", ((0, -120), (250, 120)), {0: "0", 100: "1", 200: "2", 250: "2,5"}, "V x100"), ("gen_a1", 468, 499, "Generator I, amperes", ((0, -120), (150, 120)), {0: "0", 50: "5", 100: "10", 150: "15"}, "A x10"), ("gen_a2", 545, 499, "Generator II, amperes", ((0, -120), (150, 120)), {0: "0", 50: "5", 100: "10", 150: "15"}, "A x10")):
    mini(RR, _i, _x, _y, 20.5, _n, _c, _l, (_c[1][0] - _c[0][0]) / 25, (_c[1][0] - _c[0][0]) / 5, (_t,))
G = RR.box("ac", 348, 549, 630, 799, res=2.8); T(G(490, 561), "ПЕРЕМЕННЫЙ ТОК", 3.4)
rotary("ac_sel", *G(408, 632), "AC VOLTMETER shows: off, generator I, generator II, ground power, 115 volts", ["OFF", "GEN 1", "GEN 2", "GROUND", "115"], 0, degs=[-110, -45, 45, 120, 180], r=13, look="black", hide=True)
for _a, _s in ((-110, "ВЫК"), (-42, "ГЕН I"), (42, "ГЕН II"), (118, "АЭР"), (180, "~115")):
    text(G(408, 632)[0] + 26 * math.sin(math.radians(_a)), G(408, 632)[1] - 26 * math.cos(math.radians(_a)), _s, 2.6)
knob("ac_reg1", *G(506, 632), "GENERATOR I: voltage", .5, 14, "bar", ends=None); knob("ac_reg2", *G(585, 632), "GENERATOR II: voltage", .5, 14, "bar", ends=None); T(G(546, 677), "I-РЕГУЛИРОВАНИЕ-II\nНАПРЯЖЕНИЯ", 2.8)
sw("gen1", G(382, 750), "GENERATOR I: ON", up="I", size=2.6); sw("gen2", G(432, 750), "GENERATOR II: ON", up="II", size=2.6); T(G(407, 712), "ГЕНЕРАТОРЫ", 2.8); sw("gpu_ac", G(484, 750), "GROUND POWER, alternating current: none is plugged in", up="АЭРОДР\nПИТАН", size=2.6); T(G(364, 750), "В\nК\nЛ\n↕\nВ\nЫ\nК", 1.8)
sw("inv115", G(535, 747), "INVERTER 115 VOLTS (ПО): by hand, off, or automatic", ["HAND", "OFF", "AUTO"], 1); sw("inv36", G(571, 747), "INVERTER 36 VOLTS (ПТ): by hand, off, or automatic", ["HAND", "OFF", "AUTO"], 1); T(G(553, 715), "~115   ~36\nРУЧНОЕ", 2.8); T(G(553, 779), "АВТОМАТ\nПО       ПТ", 2.8); T(G(516, 747), "В\nЫ\nК", 2.2)
RR.lamps("lb_ac", 368, 800, 550, 823, 4, 1, (("G1_OFF", "ГЕН I\nНЕ РАБ", AMB, "Generator I does not work"), ("G2_OFF", "ГЕН II\nНЕ РАБ", AMB, "Generator II does not work"), ("GPU_AC", "АЭРОДР\nВКЛЮЧ", GRN, "Ground power is plugged in"), ("INV", "ПО\nВКЛЮЧЕН", GRN, "Inverters feed the instruments")), 2.4)

# --- beside the copilot's seat: radios and flares, on a low bracket at the wall ----------------------------------------
KA = .55
_fa, _in = V3(-1, .10), V3(0, .42, .9)                       # its picture's right is forward... read facing starboard: right is aft
_r = unit(V3(1, -.06, .02)); _u = unit(np.array(V3(.05, .62, .78))); _u = unit(_u - _r * np.dot(_u, _r))
AX = Board("aux_r", "Right auxiliary panel", D(.98, -.500, 1.045), _r, _u, 158, 222, 636, 502, KA, "RIGHT", [(163, 332), (740, 222), (794, 285), (794, 700), (775, 724), (185, 724), (158, 700)], base=GREY, deep=.05, res=1.6)
G = AX.back(); sw("r828_pwr", G(258, 364), "RADIO R-828 (ground troops): ON", side=True, pos=["ON", "OFF"], start=1); T(G(192, 364), "Р-828", 2.6); T(G(254, 388), "ВКЛ ↔ ВЫК", 2.6); sw("r828_ant", G(365, 364), "RADIO R-828: talk, or home on it", ["COMPASS", "TALK"], 1, side=True); T(G(362, 388), "КОМПАС ↔ СВЯЗЬ", 2.6)
G = AX.box("r828", 178, 415, 478, 683, res=2.8); T(G(278, 535), "К А Н А Л", 3.4); drum("r828_chn", *G(278, 452), 2, "RADIO R-828: channel", "r828_ch", 5, 8)
item("cross", "r828_ch", *G(275, 590), "RADIO R-828, CHANNEL 1 to 10", r=20, pos=[str(k) for k in range(1, 11)], start=0, degs=[36 * k for k in range(10)])
knob("r828_vol", *G(393, 482), "RADIO R-828: volume", .6, 12, "black", ends=None); T(G(410, 518), "ГРОМК   АСУ", 2.8); key("r828_tune", G(441, 484), "RADIO R-828: tunes its antenna", None, 8, (190, 188, 180), ring=False); T(G(400, 592), "ПШ   НАСТР", 2.8); toggle("r828_sq", *G(373, 627), "RADIO R-828: squelch", ON, 0, hide=True); lamp("R828", *G(424, 623), 9, 9, None, GRN, "Radio R-828 is on")
G = AX.box("aso", 490, 309, 775, 444, res=2.8); T(G(632, 322), "АСО-2В    ЛОЖНЫЕ ЦЕЛИ", 3.2)
sw("aso_pwr", G(530, 385), "FLARES ASO-2V: power", up="ВКЛ", dn="ВЫК"); rotary("aso_ser", *G(622, 388), "FLARES ASO-2V: by hand, or automatic on a missile warning", ["HAND", "AUTO"], 0, -35, 70, 11, "black", hide=True); T(G(588, 358), "РУЧН", 2.6); T(G(660, 358), "АВТОМ", 2.6)
drum("aso_n", *G(722, 385), 3, "FLARES LEFT", "flares_left", 6, 9); T(G(722, 420), "ОСТАТОК", 2.6)
G = AX.box("yadro", 485, 500, 778, 708, res=2.8); T(G(586, 514), "НАСТ", 2.8); T(G(673, 514), "АВАР", 2.8); T(G(630, 572), "КГЦ", 3); key("ya_test", G(630, 539), "LONG RANGE RADIO Yadro: test", None, 8, (190, 188, 180), ring=False)
drum("ya_f", *G(630, 590), 5, "LONG RANGE RADIO Yadro: kHz", "yadro_khz", 5, 8)
knob("ya_sq", *G(535, 531), "LONG RANGE RADIO Yadro: squelch", .5, 7, "black", ends=None); knob("ya_vol", *G(732, 531), "LONG RANGE RADIO Yadro: volume", .6, 7, "black", ends=None); T(G(728, 562), "ГРОМК", 2.6); T(G(534, 569), "ПШ", 2.6)
rotary("ya_mode", *G(534, 674), "LONG RANGE RADIO Yadro: off, single sideband, AM", ["OFF", "SSB", "AM"], 0, -50, 40, 9, "black", hide=True); T(G(510, 644), "ВЫКЛ", 2.4); T(G(536, 636), "ОМ", 2.4); T(G(560, 646), "АМ", 2.4)
for _i, _x, _y, _e, _s in (("ya_f1", 534, 607, "thousands", 7), ("ya_f2", 610, 674, "hundreds", 5), ("ya_f3", 685, 674, "tens", 0), ("ya_f4", 732, 607, "units", 0)):
    rotary(_i, *G(_x, _y), "LONG RANGE RADIO Yadro, kHz: " + _e, [str(k) for k in range(10)], _s, degs=[36 * k for k in range(10)], r=8, look="black", hide=True)

# --- intercom boxes on the roof, compass on the middle post ----------------------------------------------------------
for sd, _q in ((-1, "p"), (1, "c")):
    _r = unit(np.array((math.cos(.5), 0, -sd * math.sin(.5)))); _u = _bk - _r * np.dot(_bk, _r); _u = unit(_u)
    B = Board(f"spu_{_q}", "Intercom", D(1.585, .632, sd * .578) - _r * .045, _r, _u, 0, 0, 90, 100, 1.0, "ROOF", base=(28, 29, 31), deep=.035, res=3)
    n = f"spu_{_q}_"; G = B.back(); T(G(45, 8), "СПУ-7", 3.4)
    rotary(n + "sel", *G(45, 48), "INTERCOM SPU-7: which radio you talk on", ["R-863", "YADRO", "R-828", "SPARE", "ARK"], 0, -90, 45, 11, "pointer", hide=True)
    for _a, _s in ((-90, "УКР"), (-45, "СР"), (0, "КР"), (45, "ДР"), (90, "РК1")):
        text(45 + 25 * math.sin(math.radians(_a)), 48 - 24 * math.cos(math.radians(_a)), _s, 2.8)
    knob(n + "vol", *G(19, 78), "INTERCOM SPU-7: volume", .7, 7, "black", ends=None); knob(n + "rad", *G(71, 78), "INTERCOM SPU-7: radio volume", .7, 7, "black", ends=None); T(G(19, 93), "ОБЩАЯ", 2.5); T(G(71, 93), "ПРОСЛУШ", 2.5)
    toggle(n + "net", *G(45, 82), "INTERCOM SPU-7: net 1 or 2", ["1", "2"], 0, hide=True)
_u = V3(-.10, 1); _u = unit(_u)
KI = Board("ki13", "Compass", D(.615, .335, 0) - EAST * .028, EAST, _u, 0, 0, 56, 60, 1.0, "CENTRE", [(10, 0), (46, 0), (56, 10), (56, 46), (46, 60), (10, 60), (0, 46), (0, 10)], base=(26, 26, 27), deep=.05, res=3)
item("compass", "mag", 28, 27, "Magnetic compass KI-13", r=20.5); text(28, 56.4, "КИ-13", 2.8)

# --- levers -------------------------------------------------------------------------------------------------------
# the engines' fuel levers (стоп-краны) hang from the roof behind the breakers
SC = Board("stopcock", "Engine fuel levers", D(1.822, .756, -.300), EAST, unit(V3(.30, .05)), 0, 0, 150, 66, 1.0, "ROOF", base=(34, 35, 37), deep=.03, res=2)
text(75, 8, "СТОП-КРАНЫ ДВИГАТЕЛЕЙ", 3.4); text(22, 58, "ЛЕВЫЙ", 3.2); text(128, 58, "ПРАВЫЙ", 3.2); text(75, 58, "ОТКР ↕ ЗАКР", 2.8)
item("lever", "cut1", 45, 32, "FUEL LEVER, LEFT ENGINE (стоп-кран): OPEN gives it fuel, SHUT stops it", look="stopcock", pos=["OPEN", "SHUT"], start=1, swing=(38, -38), side=-1)
item("lever", "cut2", 105, 32, "FUEL LEVER, RIGHT ENGINE (стоп-кран): OPEN gives it fuel, SHUT stops it", look="stopcock", pos=["OPEN", "SHUT"], start=1, swing=(38, -38), side=1)
# rotor brake on the floor, right of the pilot's seat
RB = Board("rbrk", "Rotor brake", D(1.30, -.800, -.300), EAST, V3(-1, 0), 0, 0, 56, 120, 1.0, "CENTRE", base=(34, 35, 37), deep=.15, res=2)
text(28, 112, "ТОРМОЗ ВИНТА", 3); item("lever", "rbrake", 28, 70, "ROTOR BRAKE: up holds the rotor, down lets it turn", look="rbrake", pos=["OFF", "ON"], start=1, swing=(62, 10))
# the collective: twist grip, head with its buttons; the two engine levers stand beside it on the floor
LEVER = Collective((-.875, 3.95, 1.50), (-.875, 4.27, 1.60))
HW, HH = 92, 58
panel("coll", HW, HH, LEVER.on(-.046, .150, .034), LEVER.tilt, light="LEFT", thick=4, base=(30, 30, 32), rides="collective", res=3)
AXIS = (46, -38)
item("lever", "throttle", 0, 0, "THROTTLE, the collective's twist grip: left idle, right full (the governor then holds 95 %)", look="sleeve", pos=["LEFT", "RIGHT"], start=0, swing=(-45, 45), span=(-215, -80), axis=AXIS, r=20)
toggle("n2_trim", 26, 40, "ROTOR SPEED TRIM: more or less, hold it", ["MORE", "0", "LESS"], 1, spring=(0, 2), hide=True); text(26, 53, "ОБОРОТЫ", 2.3)
button("hook_em", 14, 14, "EXTERNAL LOAD, emergency drop: nothing hangs on the hook", 11, 11, None, None, "round", (190, 34, 26)); button("hook_rel", 78, 14, "EXTERNAL LOAD, drop: nothing hangs on the hook", 11, 11, None, None, "round", (190, 34, 26))
button("slt_key", 66, 40, "LANDING LIGHT: on and off", 9, 9, None, None, "round", (60, 60, 64)); text(66, 53, "ФАРА", 2.3)
button("fric", 46, 22, "COLLECTIVE CLUTCH: hold it to move the lever freely", 10, 10, None, None, "round", (36, 36, 40))
EB = Board("ecl", "Engine levers", D(1.52, -.655, -.985) - EAST * .03, EAST, V3(-1, .05), 0, 0, 62, 190, 1.0, "LEFT", base=(34, 35, 37), deep=.25, res=2)
text(31, 183, "РРУД", 3)
for _e, _u_ in ((1, 18), (2, 44)):
    item("lever", f"ecl{_e}", _u_, 120, f"ENGINE LEVER, {'LEFT' if _e == 1 else 'RIGHT'} (РРУД): middle for flight, forward for more power on one engine, back for idle", look="ecl", pos=["FORWARD", "MIDDLE", "BACK"], start=1, swing=(26, 52, 74))


def board(id):
    return next(b for b in BOARDS if b.id == id)


for _p in PANELS:
    for _i in _p["items"]:
        if _i["kind"] in ("needle", "bird"):
            _i.setdefault("drive", _i["id"])

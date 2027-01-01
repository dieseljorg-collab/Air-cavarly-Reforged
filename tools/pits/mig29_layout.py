"""Every panel, switch, knob, lamp and dial of the MiG-29's cockpit (9-12, game id mig29), as data (see sheet.py).

The aircraft of the Soviet regiments in East Germany in 1988: Russian lettering, metric instruments, no jammer inside.
Places were measured off straight views of the cockpit and checked against photographs of real ones; what the switches
do follows the published manual of the DCS MiG-29A (looked at only). The names you read when you touch something are
English. Guesses: exact millimetres between panels, the small print of the guidance and radio sets.
"""
import math
import numpy as np
import sheet
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text

sheet.SCALE[0] = 1.12
LIGHTS = ["", "INST", "PANEL", "CONSOLE"]
YEL, G_ARC, R_ARC, ICE = (226, 184, 44), (60, 160, 84), (206, 44, 34), (60, 170, 214)
BLUE, BLK, GRAPH, HUDG = (132, 148, 154), (33, 34, 35), (76, 80, 84), (88, 94, 104)
IVORY, WHT = (222, 220, 206), (1, .95, .80)
ON = ["ON", "OFF"]
SHEET = (640, 480)                       # the displays: head-down picture, AEKRAN's window
X0, GROUND = 9.2, 1.70


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/mig29.py: x aft from the nose, y up from its axis, s to starboard."""
    return (s, X0 - x, y + GROUND)


def reg(x, y, w, h):
    return (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])


def pose(r, u):
    """tilt / turn / spin of a panel with r to its right and u up it."""
    n = np.cross(r, u)
    tilt = math.acos(max(-1, min(1, n[2])))
    return dict(tilt=math.degrees(tilt), turn=math.degrees(math.atan2(n[0], -n[1])), spin=math.degrees(math.atan2(r[2], u[2])))


class Face:
    """A plane in the cockpit. o: its upper left corner; turn: degrees its right edge swings forward (a panel on the
    left that looks at the pilot turns by plus something, one on the right by minus); lean: degrees it leans back."""

    def __init__(self, o, turn, lean):
        t, q = math.radians(turn), math.radians(lean)
        self.o = np.array(o, float)
        self.r = np.array((math.cos(t), math.sin(t), 0)); n0 = np.array((math.sin(t), -math.cos(t), 0)); z = np.array((0, 0, 1.0))
        self.u, self.n = math.cos(q) * z - math.sin(q) * n0, math.cos(q) * n0 + math.sin(q) * z

    def at(self, u, v, lift=0.0):
        """Millimetres along it, metres out of it, to a place in the aircraft."""
        return self.o + self.r * u / 1000 - self.u * v / 1000 + self.n * lift

    def board(self, id, u, v, w, h, name="", lift=.003, base=BLUE, light="CONSOLE", shape=None, thick=None, **kw):
        """A panel with its corner at u, v on this plane; what follows is given in its own millimetres."""
        p = panel(id, w, h, at=tuple(self.at(u, v, lift)), name=name, base=base, light=light, shape=shape, thick=thick or min(lift * 1000, 20), **kw)
        p.update(pose(self.r, self.u))
        if base in (BLUE, IVORY):
            p["ink"] = (26, 27, 30)
        return p


def TG(u, v, s, size=2.3, **kw):
    """A word on its black name plate."""
    text(u, v, s, size, "plate", **kw)


def fill(u, v, w, h, col):
    cur().setdefault("fills", []).append((u, v, w, h, col))


def frame_line(*pts, w=.7):
    """The white line round a group of switches."""
    line(*pts, w=w)


def dot(id, u, v, r, glow, name, legend="", bg=None):
    """A round signal lamp."""
    item("dot", id, u, v, name, r=r, glow=glow, legend=legend, bg=bg)


def mark(id, u, v, reach, name, cal, side=1, size=4.0, drive=None, look="mark"):
    """A small pointer that slides up and down beside a scale. cal: reading at the bottom and at the top of it."""
    item("mark", id, u, v, name, reach=reach, cal=cal, side=side, size=size, drive=drive or id)


def nut(id, u, v, name, d=8, col=IVORY, **kw):
    """The usual push button here: a pale round one in a steel nut."""
    button(id, u, v, name, d, d, None, None, "round", col, **kw)


def bolts(*pts):
    """The big grey turn-lock heads that hold the boxes down."""
    cur().setdefault("bolts", []).extend(pts)


# --- FRONT PANEL. Measured off a straight view of it: U, V turn the picture's points into millimetres ------------------
LEAN = 14
MAIN = Face(D(4.02, .80), 0, LEAN)


def on(u, v, lift=0.0):
    """u to the right and v UP from the panel's middle, millimetres; lift: out of its face, metres."""
    return tuple(MAIN.at(u, -v, lift))


K = 1.1


def U(px):
    return (px - 452) * K


def V(py):
    return 317 - (py - 133) * K


_o = (0, 0)


def at(px, py):
    """A point of the picture on the panel being filled."""
    return (px - _o[0]) * K, (py - _o[1]) * K


def front(id, x0, y0, x1, y1, name="", lift=.004, base=BLUE, light="INST", shape=None, **kw):
    """A panel between two corners of the picture."""
    global _o
    _o = (x0, y0)
    return MAIN.board(id, U(x0), -V(y0), (x1 - x0) * K, (y1 - y0) * K, name, lift, base, light, [((x - x0) * K, (y - y0) * K) for x, y in shape] if shape else None, **kw)


# speed, height, gear and flaps
front("m_left", 180, 292, 248, 482, "Speed, height, gear", shape=[(180, 292), (248, 292), (248, 482), (186, 482), (180, 470)])
frame_line(at(184, 428), at(184, 296), at(244, 296), w=.9); frame_line(at(184, 430), at(244, 430), w=.9)
dial("ias", *at(214, 331), 33, "AIRSPEED (USM-2), km/h x100", ((0, 0), (100, 20), (200, 58), (400, 126), (600, 188), (800, 236), (1000, 272), (1200, 302), (1600, 345)),
     {100: "1", 200: "2", 300: "3", 400: "4", 500: "5", 600: "6", 700: "7", 800: "8", 1000: "10", 1200: "12", 1600: "16"}, 50, 100, (), drive="ias_km"); text(*at(214, 342), "СКОРОСТЬ", 2.4)
dial("alt", *at(214, 396), 32, "ALTIMETER (UV-30), metres: the needle hundreds, the window thousands", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt_m")
window("alt_km", *at(214, 386), (1, 0), "alt_km", 4.8, 7.2); window("baro", *at(214, 408), (2, 1, 0), "baro", 3.4, 5.2); text(*at(222, 386), "КМ", 1.9)
knob("baro_set", *at(238, 422), "Altimeter: pressure on the ground, millimetres of mercury", .5, 4.6, "black", None, None)
front("i_gear", 184, 434, 246, 480, "Gear, flaps and brakes", lift=.012, base=(16, 17, 18), light="", shape=[(196, 434), (234, 434), (246, 444), (246, 470), (234, 480), (196, 480), (184, 470), (184, 444)])
frame_line(at(192, 455), at(202, 452), at(209, 448), at(212, 440), at(218, 440), at(221, 448), at(228, 452), at(238, 455), w=.6)
for _i, _x, _y, _w, _h, _c, _n in (("G_NOSE", 215, 466, 5, 8, GRN, "NOSE wheel is down and locked"), ("G_LEFT", 206, 468, 5, 8, GRN, "LEFT wheel is down and locked"), ("G_RIGHT", 224, 468, 5, 8, GRN, "RIGHT wheel is down and locked"),
                               ("FLAP_TO", 198, 460, 13, 2.6, GRN, "FLAPS for take-off"), ("FLAP_TO2", 232, 460, 13, 2.6, GRN, "FLAPS for take-off"), ("FLAP_LD", 198, 464, 13, 2.6, GRN, "FLAPS for landing"), ("FLAP_LD2", 232, 464, 13, 2.6, GRN, "FLAPS for landing"),
                               ("SLAT_L", 197, 448, 11, 2.6, GRN, "SLATS out, left"), ("SLAT_R", 233, 448, 11, 2.6, GRN, "SLATS out, right"), ("BRK_UP", 215, 437.6, 10, 3, AMB, "SPEED BRAKE, upper half: out"), ("BRK_DN", 215, 475.5, 10, 3, AMB, "SPEED BRAKE, lower half: out"), ("GEAR_RED", 215, 456, 6, 6, RED_, "PUT THE GEAR DOWN")):
    lamp(_i, *at(_x, _y), _w, _h, None, _c, _n); cur()["items"][-1]["bare"] = True

# attitude and course
front("m_mid", 250, 270, 362, 482, "Attitude and course")
frame_line(at(254, 368), at(254, 456), at(358, 456), at(358, 368), w=.9)
front("i_adi", 258, 274, 354, 366, "Attitude", lift=.012, base=(24, 25, 26), shape=[(270, 274), (342, 274), (354, 290), (354, 348), (346, 358), (330, 366), (282, 366), (266, 358), (258, 348), (258, 290)])
item("adi_ball", "adi", *at(306, 316), "ATTITUDE (KPP): the band behind shows how far the nose is up or down", r=38, ratio=1.7, bare=True, drive="c_")
item("bird", "bank", *at(306, 316), "ATTITUDE: the little aeroplane banks as you do", r=38, cal=((-180, -180), (180, 180)), drive="bank")
item("needle", "ils_v", *at(306, 316), "Steering bar: fly towards it", r=30, length=.62, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.6, col="Amber"); item("needle", "ils_h", *at(306, 316), "Glide slope bar: fly towards it", r=30, length=.62, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.2, col="Amber")
item("flag", "att_t", *at(286, 292), "T: no power, or the gyro still runs up", w=7, h=8, legend="Т", drive="att_flag"); item("flag", "att_k", *at(326, 292), "K: no power, or the gyro still runs up", w=7, h=8, legend="К", drive="att_flag")
cur()["tubes"] = [(*at(306, 361.5), 30, 6)]; item("needle", "slip", *at(306, 361.5), "Slip ball: keep it in the middle", r=15, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=.6)
button("adi_cage", *at(268, 354), "АРРЕТ: cages the gyro, the horizon settles quickly", 6, 6, None, "ADI_CAGE", "round", (150, 40, 36)); text(*at(268, 347), "АРР", 1.8)
knob("adi_trim", *at(344, 354), "Attitude: moves the pitch band up or down", .5, 5.2, "black", None, None)
front("i_hsi", 256, 370, 356, 454, "Course", lift=.012, base=(18, 19, 20), shape=[(268, 370), (344, 370), (356, 382), (356, 440), (344, 454), (268, 454), (256, 440), (256, 382)])
item("hsi_card", "hsi", *at(306, 413), "COURSE (PNP-72): the card turns with the aircraft", r=37, plain=True)
item("needle", "hsi_crs", *at(306, 413), "Course set (ЗПУ)", r=33, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs"); item("needle", "hsi_brg", *at(306, 413), "Bearing to the waypoint or the beacon", r=34, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", *at(278, 391), "КС: compass without power, or still aligning", w=11, h=6, legend="КС", drive="hsi_flag")
window("dme", *at(270, 376.5), (2, 1, 0), "way_km", 4.0, 6.2); text(*at(284, 376.5), "КМ", 2.0); window("crsw", *at(342, 376.5), (2, 1, 0), "course", 4.0, 6.2); text(*at(328, 376.5), "ЗПУ", 2.0)
for _y in (400, 426):
    fill(*at(262, _y), 3, 12, (222, 120, 30)); fill(*at(350, _y), 3, 12, (222, 120, 30))
knob("hsi_crsk", *at(344, 446), "COURSE (ЗПУ): sets the course arrow", 0, 5, "black", None, None)
front("crsp", 256, 458, 356, 481, "Course setting", lift=.006)
nut("mag_sync", *at(270, 470), "СОГЛАС МКУРСА: brings the compass in line with the magnetic one. Hold it", 7.5); TG(*at(291, 463), "СОГЛАС\nМКУРСА", 1.7)
toggle("crs_auto", *at(338, 470), "КУРС ЗАДАН: by the navigation computer, or by hand with the knob above", ["АВТОМ", "РУЧН"], 0, side=True, hide=True); TG(*at(316, 463), "КУРС ЗАДАН", 1.7); TG(*at(322, 470), "АВТ", 1.8); TG(*at(351, 470), "РУЧ", 1.8)

# climb, speed, clock
front("nbrk", 364, 262, 440, 283, "Nose wheel brake", base=BLK, lift=.008); text(*at(382, 272.5), "ТОРМОЗ\nПЕРЕДН\nКОЛЕСА", 2.1)
toggle("pbrake", *at(414, 272.5), "NOSE WHEEL BRAKE: ON holds the aircraft while the engines start. OFF before you taxi", ["ВКЛ", "ОТКЛ"], 0, side=True, size=2.1, gap=7.5)
front("m_col3", 364, 285, 440, 482, "Climb, speed, clock")
frame_line(at(368, 356), at(438, 356), w=.9)
DA = ((-200, -250), (-100, -202), (-50, -170), (-20, -138), (-10, -118), (0, -90), (10, -62), (20, -42), (50, -10), (100, 22), (200, 70))
dial("vsi", *at(402, 320), 33, "CLIMB AND TURN (DA-200): climb in metres a second", DA, {k: str(abs(k)) for k in (-200, -100, -50, -20, 0, 20, 50, 100, 200)}, 10, 50, ())
item("needle", "turn", *at(402, 320), "Rate of turn", r=33, length=.72, look="turn", cal=((-1, -28), (1, 28)), drive="turn", up=-1.2)
cur()["tubes"] = [(*at(402, 335), 26, 5.6)]; item("needle", "slip2", *at(402, 335), "Slip ball: keep it in the middle", r=13, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=-2.6)
dial("tas", *at(402, 394), 32, "TRUE SPEED, km/h x100 (broad needle), and MACH number x10 (thin needle)", ((0, 0), (30, 345)), {k: str(k) for k in range(2, 29, 2)}, 1, 2, ("M", "Vист"), length=.72); item("needle", "mach", *at(402, 394), "MACH number x10", r=32, length=.86, look="small", cal=((0, 0), (30, 345)), drive="mach10", up=-1.2)
dial("clk_m", *at(402, 459), 30, "CLOCK (AChS-1): your phone's time", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(1, 12) if k not in (6,)}, 1, 5, (), length=.82); item("needle", "clk_h", *at(402, 459), "Clock", r=30, length=.54, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
item("needle", "clk_s", *at(402, 459), "Clock", r=30, length=.86, look="small", cal=((0, 0), (60, 360)), drive="clk_s", up=-1.0)
nut("clk_l", *at(373, 477), "Clock: starts and stops the flight time", 5.5, (170, 40, 34)); nut("clk_r", *at(433, 477), "Clock: starts and stops the stopwatch", 5.5, (170, 40, 34))

# the white strip of the flare dispenser
front("strip", 443, 268, 467, 390, "Flare dispenser", lift=.010, base=IVORY)
text(*at(455, 299), "АВАР\nОТСТРЕЛ", 1.9, "plate"); item("ringbut", "flare", *at(455, 325), "FLARES: throws one at once", w=9, h=9, r=8.5)
toggle("cm_prog", *at(455, 368), "FLARE PROGRAM: AUTO throws them by itself when a missile comes from ahead or behind (ЗРК), ППС and ЗПС only when you press", ["ЗРК", "ППС", "ЗПС"], 2, size=2.0, gap=11); bolts(at(455, 280), at(455, 345))

# radar height, engines
front("m_right", 469, 268, 650, 482, "Height over ground and engines", light="PANEL")
toggle("ils_far", *at(482, 288), "BEACONS: outer (ДАЛЬН) or inner one (БЛИЖН)", ["ДАЛЬН", "БЛИЖН"], 0, side=True, hide=True); TG(*at(484, 277), "ДАЛЬН  БЛИЖН", 1.8)
cur()["boxes"].append((*at(506, 288), 22, 11)); lamp("MARKER", *at(506, 288), 18, 7, "МАРКЕР", (1, 1, .9), "MARKER BEACON: you pass over it", 3.4)
RA = ((0, 0), (20, 28), (60, 78), (100, 122), (200, 170), (300, 200), (500, 245), (700, 285), (1000, 330))
dial("ralt", *at(507, 334), 33, "RADAR ALTIMETER, metres above the ground", RA, {0: "0", 20: "20", 40: "40", 60: "60", 80: "80", 100: "100", 200: "200", 300: "300", 500: "500", 700: "700", 1000: "1000"}, 0, 0, ()); text(*at(507, 326), "МЕТРЫ", 2.3)
item("needle", "ra_bug", *at(507, 334), "The height it warns you at", r=33, look="tick", length=1, cal=RA, drive="ra_bug", up=-2.4); lamp("RA_LOW", *at(524, 312), 5, 5, None, (1, .3, .1), "LOW: you are below the height set on the radar altimeter"); cur()["items"][-1]["bare"] = True
nut("ra_test", *at(479, 363), "КОНТР: hold it, the radar altimeter shows 15 m", 5.5, (40, 40, 42)); knob("ra_set", *at(535, 364), "RADAR ALTIMETER: the low height it warns you at", .06, 6, "grey", None, None)
RP = ((0, 90), (20, 162), (40, 234), (60, 306), (80, 378), (110, 486))
dial("rpm1", *at(585, 330), 34, "ENGINE SPEED, per cent of full: needle 1, the left engine", RP, {20: "2", 40: "4", 60: "6", 80: "8", 100: "10"}, 2, 10, ("ОБОРОТЫ", "% x10")); item("needle", "rpm2", *at(585, 330), "ENGINE SPEED: needle 2, the right engine", r=34, length=.76, look="double_s", cal=RP, drive="rpm2", up=-1.2)
cur()["boxes"].append((*at(489, 396), 40, 22)); window("fl_left", *at(494, 394), (1, 0), "fl_left", 6, 9); text(*at(489, 412), "ОСТАТОК ЛТЦ", 2.0, "plate")
EG = ((200, -120), (1200, 90))
for _e, _x in ((1, 545), (2, 604)):
    dial("egt%d" % _e, *at(_x, 392), 23.5, f"{'LEFT' if _e == 1 else 'RIGHT'} ENGINE, temperature of its gas, C x100", EG, {200: "2", 400: "4", 600: "6", 800: "8", 1000: "10"}, 50, 100, ("x100°C",), arcs=((850, 900, YEL), (900, 1200, R_ARC)))
bolts(at(530, 372), at(620, 372), at(476, 372), at(638, 480), at(478, 470))

# fuel
def istr():
    """Fuel gauge: a white column against its scale, kilometres it lasts above, tanks still feeding on the left."""
    front("istr", 636, 276, 678, 402, "Fuel", lift=.013, base=(26, 27, 28), light="PANEL", shape=[(646, 276), (668, 276), (678, 286), (678, 392), (668, 402), (646, 402), (636, 392), (636, 286)])
    window("rng", *at(659, 290), (3, 2, 1), "range_km", 4.0, 6.2); text(*at(671, 290), "0", 4.6)
    frame_line(at(648, 297), at(676, 297), w=.5)
    y = lambda t: 384 - t * 20                                # noqa: E731
    for k in range(41):
        frame_line(at(660, y(k / 10)), at(664 if k % 5 else 666, y(k / 10)), w=.35)
    for k in range(5):
        text(*at(670, y(k)), str(k), 3.4)
    frame_line(at(650, y(.55)), at(675, y(.55)), w=.8); fill(*at(654, y(3.3)), 4, 4, YEL); fill(*at(654, y(2.45)), 4, 4, YEL); fill(*at(654, y(.55)), 5, 1.4, R_ARC)
    tape("fuel", *at(658, y(2)), 2.8, 4 * 20 * K, ((0, 0), (4, 1)), ((0, 4, (1, 1, .94)),), "FUEL inside, tonnes: a white column", n=60)
    toggle("fu_opt", *at(642, 294), "RANGE for this speed (ТЕК) or for the best one (ОПТ)", ["ТЕК", "ОПТ"], 0, size=1.6, gap=9)
    for k, (i, s, n) in enumerate((("TK_P", "П", "Outside tank (none carried)"), ("TK_KR", "КР", "Wing tanks still feed"), ("TK_3", "3", "Tank 3 still feeds"), ("TK_1", "1", "Tank 1 still feeds"))):
        lamp(i, *at(642, 323 + 17 * k), 7, 12, s, (1, 1, .9), n, 3.6)
    toggle("fu_tp", *at(657, 397), "FUEL: what the column shows, fuel (Т) or by flow (Р)", ["Т", "Р"], 0, side=True, hide=True); text(*at(647, 397), "Т", 2.2); text(*at(667, 397), "Р", 2.2)


# three square ones: oxygen and cabin, pressures, ramps
def square(id, x0, x1, top, low, name):
    front(id, x0, 410, x1, 468, name, lift=.010, base=(22, 23, 24), light="PANEL", shape=[(x0 + 7, 410), (x1 - 7, 410), (x1, 418), (x1, 460), (x1 - 7, 468), (x0 + 7, 468), (x0, 460), (x0, 418)])
    text(*at((x0 + x1) / 2, 414), top, 2.0); text(*at((x0 + x1) / 2, 464), low, 2.0)


square("i_o2", 480, 534, "Нкаб   О2   ΔP", "ЗАПАС  %  ПОДАЧА", "Cabin and oxygen")
fill(*at(499, 437), 9, 42, ICE); fill(*at(515, 437), 9, 42, ICE); fill(*at(499, 453), 9, 7, R_ARC)
for _t in (25, 50, 75, 100):
    text(*at(499, 456 - _t * .34), str(_t), 2.2)
for _y0, _y1, _c in ((420, 428, R_ARC), (428, 442, YEL), (442, 455, G_ARC)):
    fill(*at(489.5, (_y0 + _y1) / 2), 2, (_y1 - _y0) * K, _c)
for _t, _s in ((0, "0"), (5, "5"), (10, "10")):
    text(*at(485, 455 - _t * 2.4), _s, 2.2)
for _y0, _y1, _c in ((420, 428, R_ARC), (428, 450, (236, 236, 226)), (450, 456, YEL)):
    fill(*at(525, (_y0 + _y1) / 2), 2, (_y1 - _y0) * K, _c)
for _t, _s in ((0, "0"), (.2, ".2"), (.4, ".4")):
    text(*at(530, 452 - _t * 58), _s, 1.9)
mark("cab_h", *at(492, 437), 19, "CABIN height, kilometres", ((0, 455 - 437), (14, 455 - 14 * 2.4 - 437)), -1); mark("o2_q", *at(505, 437), 19, "OXYGEN left, per cent", ((0, 19), (110, 456 - 110 * .34 - 437)), -1)
mark("o2_flow", *at(511, 437), 19, "OXYGEN flow: moves as you breathe", ((0, 17), (1, -17)), 1); mark("cab_p", *at(522, 437), 19, "CABIN pressure over the outside, kg/cm²", ((0, 15), (.4, 452 - .4 * 58 - 437)), 1)
square("i_prs", 536, 590, "ГИДРОСИСТ  ГАЗ.СИСТ", "ОБЩ  БУСТЕР  ОСН  АВАР", "Pressures")
for _x in (546, 555.5, 571, 580.5):
    for _y0, _y1, _c in ((421, 427, R_ARC), (427, 429, YEL), (429, 438, (120, 92, 84)), (438, 443, YEL), (443, 454, R_ARC)):
        fill(*at(_x, (_y0 + _y1) / 2), 3, (_y1 - _y0) * K, _c)
for _y, _s in ((431, "Q0"), (438, "Qм"), (448, "Рак")):
    text(*at(540.5, _y), _s, 1.8)
for _i, _x, _s, _n in (("hyd_g", 549.5, -1, "HYDRAULIC PRESSURE, general system: gear, flaps, brakes, half of the controls"), ("hyd_b", 552, 1, "HYDRAULIC PRESSURE, booster system: only the controls"), ("air_m", 574.5, -1, "COMPRESSED AIR, main bottles: wheel brakes, canopy"), ("air_e", 577, 1, "COMPRESSED AIR, emergency bottles: gear and brakes")):
    mark(_i, *at(_x, 437), 19, _n, ((0, 17), (300, -16)), _s, 3.4)
square("i_ramp", 600, 646, "КЛИН", "0%", "Intake ramps")
for _t in range(0, 101, 20):
    text(*at(623, 456 - _t * .34), str(_t), 2.3)
for _x in (612, 634):
    fill(*at(_x, 439), 6, 40, (226, 226, 216))
mark("ramp1", *at(616, 439), 19, "LEFT INTAKE RAMP: 100 % is shut, as on the ground", ((0, 17), (100, -17)), -1); mark("ramp2", *at(630, 439), 19, "RIGHT INTAKE RAMP: 100 % is shut, as on the ground", ((0, 17), (100, -17)), 1)
for _e, _x in ((1, 605), (2, 641)):
    toggle("ramp_m%d" % _e, *at(_x, 459), f"{'LEFT' if _e == 1 else 'RIGHT'} RAMP: by itself, or held shut", ["АВТ", "РУЧ"], 0, hide=True)

# AEKRAN and the threat warner
front("m_far", 652, 268, 722, 482, "AEKRAN and threat warning", light="PANEL", shape=[(652, 268), (716, 268), (722, 276), (722, 482), (652, 482)])
istr()
front("aek", 682, 280, 720, 384, "AEKRAN", lift=.012, base=(30, 31, 32), light="PANEL"); screen("aek_scr", *at(701, 338), 34, 26, "AEKRAN: checks the systems and writes down what is wrong", reg(480, 0, 160, 120)); cur()["items"][-1]["r"] = 1.5
text(*at(701, 288), "ЭКРАН", 2.4); fill(*at(701, 306), 30, 8, (52, 54, 56)); fill(*at(701, 368), 34, 16, (42, 43, 45))


def spo():
    """The SPO-15's face: the aircraft in the middle, a yellow lamp for the bearing, a ring for how strongly it is heard."""
    front("spo", 650, 406, 722, 482, "SPO-15 threat warning", lift=.014, base=(24, 22, 20), light="")
    G = lambda x, y: (2 + x * .1265, .8 + y * .1085)                     # noqa: E731  the picture of its face, 595 x 750
    body = [(303, 90), (313, 60), (323, 90), (328, 180), (372, 270), (372, 294), (332, 296), (345, 340), (338, 382), (322, 352), (304, 352), (288, 382), (281, 340), (294, 296), (254, 294), (254, 270), (298, 180), (303, 90)]
    line(*[G(x - 9, y) for x, y in body], w=.7)
    lights = [(10, 243, 62, 258, 107), (30, 172, 95, 201, 132), (50, 114, 148, 156, 174), (90, 80, 215, 128, 229)]
    for q, (deg, x, y, gx, gy) in enumerate(lights):
        for sd, w in ((-1, "left"), (1, "right")):
            f = lambda a: a if sd < 0 else 598 - a                      # noqa: E731
            dot(f"SPO_{'LR'[sd > 0]}{deg}", *G(f(x), y), 3.6, (1, .62, .10), f"Main threat: {deg} degrees off the nose to the {w}", str(deg)); dot(f"SPG_{'LR'[sd > 0]}{deg}", *G(f(gx), gy), 1.6, GRN, f"Another radar {deg} degrees to the {w}")
    for sd, w in ((-1, "left"), (1, "right")):
        f = lambda a: a if sd < 0 else 598 - a                          # noqa: E731
        dot(f"SPO_{'LR'[sd > 0]}180", *G(f(174), 450), 3.6, (1, .62, .10), f"Main threat: behind you, to the {w}", "◄" if sd < 0 else "►"); dot(f"SPG_{'LR'[sd > 0]}180", *G(f(200), 409), 1.6, GRN, f"Another radar behind you, to the {w}")
    dot("SPO_LOCK", *G(299, 268), 9.2, (1, .10, .06), "LOCK: a radar follows you. Blinking: a missile is guided at you", bg="under"); dot("SPO_UP", *G(299, 232), 3.0, (1, .62, .10), "It is above you", "В"); dot("SPO_DN", *G(299, 278), 3.0, (1, .62, .10), "It is below you", "Н")
    for q in range(15):                                                   # the ring: more of it, the stronger
        a = math.radians(-142 + 284 * q / 14); lamp(f"SPP_{q + 1}", *(G(299 + math.sin(a) * 136, 276 - math.cos(a) * 136)), 3.2, 2.2, None, (1, .55, .08), "How strongly the main threat is heard"); cur()["items"][-1]["bare"] = True
    for q, (c, n) in enumerate((("П", "an airborne radar (a fighter)"), ("З", "a long range missile battery"), ("Х", "a medium range one (Hawk)"), ("Н", "a low level one (Roland)"), ("F", "an anti-aircraft gun (Gepard)"), ("С", "a search radar"))):
        u, v = G(128 + 70 * q, 530); lamp("SPT_" + "ABCDEF"[q], u, v, 6.4, 3.4, None, (1, .62, .10), "Kind of the main threat: " + n); cur()["items"][-1]["bare"] = True; text(u, v + 5, c, 2.6, (70, 170, 110))
    dot("SPO_ON", *G(300, 32), 1.4, (1, .62, .10), "The warner is ready")
    toggle("spo_test", *G(310, 668), "SPO-15: hold КОНТР, every lamp must light", ["КОНТР", "РАБ"], 1, spring=(0,), hide=True); text(*G(310, 602), "КОНТР", 2.1); knob("spo_brt", *G(455, 672), "SPO-15: brightness by night", .8, 4.6, "grey", None, None); text(*G(455, 602), "ЯРК", 2.1)
    button("spo_mute", *G(150, 660), "SPO-15: tone on or off", 6, 6, None, "SPO_MUTE", "round", (60, 44, 24), latch=True); text(*G(150, 602), "ЗВУК", 2.1)


spo()
MAIN.board("aek_b", U(684), -V(389), 40, 13, "AEKRAN call", .010, light="PANEL"); nut("aek_call", 8, 6.5, "ЭКРАН ВЫЗОВ: shows what is written down, one line after the other", 6.5); TG(26, 6.5, "ЭКРАН ВЫЗОВ", 1.6)

# head-up display's box, the head-down display
front("hudset", 342, 146, 558, 222, "Head-up display", lift=.046, base=HUDG, light="PANEL", shape=[(342, 146), (558, 146), (558, 208), (546, 222), (354, 222), (342, 208)])
knob("hud_brt", *at(392, 190), "ЯРК: brightness of the head-up display", 0, 11, "black", None, None); TG(*at(392, 166), "ЯРК", 2.8)
button("hud_test", *at(450, 188), "ТЕСТ: hold it, the head-up display shows its test picture", 7, 7, None, None, "round", (196, 96, 60)); TG(*at(450, 166), "ТЕСТ", 2.6)
rotary("hud_mode", *at(508, 190), "HEAD-UP DISPLAY: day, night, or the fixed grid to aim with when the computer is out", ["ДЕНЬ", "НОЧЬ", "СЕТКА"], 0, degs=[-90, -35, 50], r=11, look="pointer", size=2.5, rl=17)
front("hdd", 616, 122, 748, 262, "Head-down display", lift=.030, base=(38, 40, 44), light="PANEL")
screen("hdd_scr", *at(678, 186), 124, 104, "HEAD-DOWN DISPLAY (ИПВ): the head-up display's picture, or the radar's from above", reg(0, 0, 480, 400)); knob("hdd_brt", *at(704, 250), "HEAD-DOWN DISPLAY: brightness", .8, 7.5, "black", None, None); TG(*at(688, 250), "ЯРК", 2.4)
toggle("tv_src", *at(628, 251), "ЦЕЛЬ / ТРЕК: what the head-down display follows", ["ЦЕЛЬ", "ТРЕК"], 0, hide=True); text(*at(641, 247.5), "ЦЕЛЬ", 2.0); text(*at(641, 254.5), "ТРЕК", 2.0)
toggle("hdd_src", *at(658, 251), "ТАКТ / ДУБЛ: the situation from above, or a copy of the head-up display", ["ТАКТ", "ДУБЛ"], 1, hide=True); text(*at(671, 247.5), "ТАКТ", 2.0); text(*at(671, 254.5), "ДУБЛ", 2.0)

# angle of attack and load, master warning
front("aoap", 220, 122, 294, 234, "Angle of attack and load", lift=.006, shape=[(220, 160), (252, 128), (294, 122), (294, 234), (220, 234)])
dial("aoa", *at(256, 193), 29, "ANGLE OF ATTACK (left side), degrees", ((-5, -150), (0, -130), (15, -80), (30, -25)), {0: "0", 5: "5", 15: "15", 25: "25"}, 1, 5, ("αпу",), arcs=((24, 30, R_ARC),), length=.86); cur()["dials"].append(dict(id="g_face", u=at(256, 193)[0], v=at(256, 193)[1], r=29, cal=((-1, 158), (0, 140), (9, 20)), labels={0: "0", 3: "3", 6: "6", 9: "9"}, minor=.5, major=1, title=(), arcs=((8, 9, R_ARC),), ring=None, bare=True))
item("needle", "gmeter", *at(256, 193), "LOAD (right side), g", r=29, length=.80, look="white", cal=((-1, 158), (0, 140), (9, 20)), drive="gmeter", up=-1.2); nut("g_reset", *at(231, 219), "Puts the pointers of the largest load back", 6)
item("redcap", "mc", *at(268, 146), "MASTER WARNING: press to reset", w=15, h=15, lamp="MASTER_CAUTION", glow=RED_)

# --- UPPER LEFT: weapon panel (PSR-31) ------------------------------------------------------------------------------------
PSR = Face(np.array(D(3.965, 1.062, -.262)) - np.array((math.cos(math.radians(40)), math.sin(math.radians(40)), 0)) * .176, 40, 12)
_q = lambda x, y: ((x - 8) * .232, (y - 6) * .232)                     # noqa: E731
PSR.board("psr", 1, 2, 172, 116, "Weapon control (ПСР-31)", .008, BLK, "PANEL", [_q(*p) for p in ((10, 208), (640, 10), (745, 78), (745, 388), (655, 502), (10, 502))])
line(*[_q(*p) for p in ((22, 216), (638, 24), (733, 86), (733, 382), (650, 490), (22, 490), (22, 216))], w=.8)
fill(*_q(86, 296), 30, 24, (232, 150, 30)); fill(*_q(88, 270), 19, 6.4, (30, 30, 32)); text(*_q(88, 270), "ГЛАВН", 2.7); text(*_q(120, 408), "ОТКЛ", 2.3); toggle("master_arm", *_q(82, 345), "MASTER ARM (ГЛАВН): gun and missiles leave the aircraft only at ON", ["ГЛАВН", "ОТКЛ"], 1, hide=True, tip="wide")
text(*_q(245, 192), "УСИЛ ТП\nЯРК ШЛ", 2.2); knob("ir_gain", *_q(238, 288), "INFRA-RED SENSOR: gain, and brightness of the helmet's sight", .5, 8.5, "black", None, None)
text(*_q(400, 128), "КОМПЛ", 2.3); toggle("salvo", *_q(398, 185), "HOW MANY: all, or one (half a set)", ["КОМПЛ", "ОДИН"], 1, hide=True); text(*_q(402, 262), "ОДИН\n0,5 КОМПЛ", 2.0)
text(*_q(198, 392), "ЗОНА", 2.3); text(*_q(138, 442), "←", 3.4); text(*_q(262, 442), "→", 3.4); toggle("zone", *_q(200, 442), "ЗОНА: turns the radar's search to the left, ahead or to the right", ["LEFT", "MIDDLE", "RIGHT"], 1, hide=True, side=True)
text(*_q(366, 352), "ПОДГОТ\nРУЧН", 2.1); toggle("prep", *_q(364, 416), "MISSILES get ready: by hand, or by themselves", ["РУЧН", "АВТ"], 1, hide=True); text(*_q(364, 476), "АВТ", 2.1)
text(*_q(640, 88), "С   БАЗА", 2.4); text(*_q(530, 238), "М", 2.3); text(*_q(656, 238), "Б", 2.3); knob("base_t", *_q(603, 178), "ЦЕЛЬ БАЗА: how wide the target's wings are (small, middle, large), for the gun sight", .5, 9.5, "black", None, None)
rotary("wcs", *_q(596, 398), "WEAPON SIGHT: navigation, radar, infra-red, close combat, helmet, optical, or the missile's own eye (Ф0)", ["КБР", "НВГ", "РЛ", "ТП", "ББ", "ШЛЕМ", "ОПТ", "Ф0"], 1, degs=[-105, -78, -50, -22, 12, 48, 76, 102], r=10, look="pointer", hide=True)
for _x, _y, _s in ((458, 402, "КБР"), (458, 352, "НВГ"), (494, 306, "РЛ"), (550, 282, "ТП"), (600, 282, "ББ"), (678, 306, "ШЛЕМ"), (688, 352, "ОПТ"), (696, 398, "Ф0")):
    text(*_q(_x, _y), _s, 2.1)
text(*_q(560, 468), "РЕЖИМЫ", 2.3)

# --- LEFT OF THE PANEL: gear, radar, autopilot ------------------------------------------------------------------------------
_r = np.array((math.cos(math.radians(45)), math.sin(math.radians(45)), 0))
SLIM = Face(np.array(D(4.012, .924, -.318)) - _r * .160, 45, 8)
SLIM.board("slim", 0, 0, 160, 330, "Left panel", .003, light="CONSOLE", shape=[(66, 0), (160, 0), (160, 330), (0, 330), (0, 132), (30, 104), (66, 60)])
item("ringbut", "em_launch", 116, 30, "АВАР ПУСК: fires the missiles without the computer's leave (guarded by habit)", w=10, h=10, r=11); TG(86, 40, "АВАР\nПУСК", 2.0); bolts((116, 52))
toggle("ldg_lts", 124, 82, "ФАРЫ: landing light, off, taxi light", ["ПОСАД", "ОТКЛ", "РУЛЕЖ"], 1, hide=True, tip="white"); TG(120, 65, "ФАРЫ ПОСАД", 2.0); TG(140, 82, "ОТКЛ", 1.8); TG(124, 97, "РУЛЕЖ", 2.0)
for _d in (-1, 1):
    fill(124 + 10 * _d, 82, 1.2, 20, (96, 104, 110))
_G = SLIM.board("gearp", 104, 104, 53, 92, "Landing gear", .007, BLK, "CONSOLE", res=3.2); frame_line((3, 14), (3, 2), (50, 2), (50, 90), (3, 90), (3, 78), w=.7)
text(26, 7, "УБРАНЫ", 2.5); text(26, 85, "ВЫПУЩЕНЫ", 2.5); text(43, 46, "Ш\nА\nС\nС\nИ", 2.6)
item("lever", "gear", 22, 46, "LANDING GEAR lever: up or down. It stays down with weight on the wheels", look="gear29", pos=["UP", "DN"], start=1, swing=(26, -26))
SLIM.board("radar", 3, 136, 98, 106, "Radar control (ПУР-31)", .007, BLK, "CONSOLE", shape=[(14, 0), (86, 0), (98, 12), (98, 96), (88, 106), (12, 106), (0, 94), (0, 14)])
line((15, 2), (85, 2), (96, 13), (96, 95), (87, 104), (13, 104), (2, 93), (2, 15), (15, 2), w=.7); line((2, 45), (96, 45), w=.7)
rotary("rdr_dh", 38, 24, "ΔH: how much higher (+) or lower (-) than you the radar looks, kilometres", ["-6", "-4", "-2", "-1", "0", "1", "2", "4", "6", "8", "10"], 4, degs=[-205, -180, -155, -122, -90, -60, -32, 0, 32, 62, 90], r=9.5, look="pointer", size=2.1, rl=14.5); text(84, 38, "ΔH КМ", 2.4)
rotary("rdr_mode", 38, 66, "RADAR MODE: close combat, by itself, meeting (В), or chasing a target (Д)", ["ББ", "АВТ", "В", "Д"], 1, degs=[-90, -48, 0, 45], r=9.5, look="pointer", size=2.2, rl=14.5); text(80, 58, "РЕЖИМЫ\nРЛС", 2.2)
toggle("rdr_pwr", 16, 90, "RADAR: ИЗЛ sends, ЭКВ is ready but silent, ОТКЛ off", ["ИЗЛ", "ЭКВ", "ОТКЛ"], 2, size=1.9, gap=10.5); toggle("rdr_comp", 44, 90, "КОМП: radar compensation (not used)", ["КОМП", "ОТКЛ"], 1, size=1.9, gap=10.5, tip="wide")
toggle("rdr_snp", 64, 90, "СНП: follows several targets, from ahead (ППС) or from behind (ЗПС)", ["ППС", "ЗПС"], 0, size=1.9, gap=10.5); toggle("rdr_ap", 84, 90, "JAMMING: how the head-up display shows a jammer", ["АП", "ОТК", "АПК"], 1, size=1.9, gap=10.5)
SLIM.board("afcs", 12, 246, 126, 54, "Automatic flight control", .008, (26, 27, 28), "CONSOLE")
frame_line((2, 2), (124, 2), (124, 27), (84, 27), (84, 52), (2, 52), (2, 2), w=.9)
for _k, (_i, _s, _n) in enumerate((("damp", "ДЕМП", "DAMPER: steadies the aircraft. On for the whole flight"), ("uvod", "УВОД", "PULL UP: levels the wings and climbs away from the ground"), ("stab_h", "СТАБ\nВЫС", "ALTITUDE HOLD"), ("ap", "АП", "AUTOPILOT: holds the attitude"), ("traj", "ТРАЕК\nУПР", "APPROACH: follows the landing beam"), ("again", "ПОВТ\nЗАХОД", "MISSED APPROACH"))):
    _u, _v = 22 + 41 * (_k % 3), 15 + 24.5 * (_k // 3)
    button("af_" + _i, _u, _v, _n, 34, 19, _s, None, "square", (44, 46, 47)); dot("AF_" + _i.upper(), _u + 13.5, _v - 6, 2.0, GRN, _s.replace("\n", " ") + " is on"); cur()["items"][-1]["z"] = 3.9          # in the key's corner, on top of it
SLIM.board("volp", 12, 303, 134, 25, "Seeker tone, rudder trim", .005, light="CONSOLE", shape=[(8, 0), (126, 0), (134, 8), (134, 17), (126, 25), (8, 25), (0, 17), (0, 8)])
knob("ir_vol", 26, 12.5, "ЗАХВАТ ГРОМЧЕ: loudness of the missile's growl", .7, 6, "black", None, None); TG(58, 12.5, "ЗАХВАТ\nГРОМЧЕ", 1.9)
toggle("rud_trim", 106, 14, "ТРИММ РП: rudder trim to the left or right", ["LEFT", "MIDDLE", "RIGHT"], 1, spring=(0, 2), side=True, hide=True); TG(106, 4.5, "ТРИММ РП", 1.8); TG(90, 14, "ЛЕВ", 1.8); TG(122, 14, "ПРАВ", 1.8)
SLIM.board("emgr", 150, 338, 44, 44, "Emergency gear", .002, (58, 62, 66), "CONSOLE"); TG(22, 6, "АВАР ШАССИ", 2.0)
item("pull", "alt_gear", 22, 26, "АВАР ШАССИ: red handle, lets the gear down with compressed air when the pressure is gone", look="redloop", pos=["IN", "OUT"], start=0, travel=.05)

# --- PEDESTAL ----------------------------------------------------------------------------------------------------------------
front("ped", 388, 486, 518, 566, "Pedestal", lift=.006, light="PANEL")
dial("volt", *at(415, 505), 15, "VOLTMETER, volts x10", ((0, -120), (30, 120)), {0: "0", 10: "1", 20: "2", 30: "3"}, 1, 10, ("Vx10",)); TG(*at(424, 489), "АККУМ. ГЕНЕР", 1.8)
item("lever", "pvd", *at(451, 512), "ПВД: the working pitot tube, or the emergency one", look="pitot", pos=["РАБОЧ", "АВАР"], start=0, swing=(24, -24)); TG(*at(451, 494), "РАБОЧ", 1.8); TG(*at(451, 530), "АВАР", 1.8)
dial("brk_l", *at(490, 506), 21, "WHEEL BRAKES, pressure left, kg/cm²", ((0, -172), (16, -8)), {0: "0", 4: "4", 8: "8", 12: "12", 16: "16"}, 1, 4, (), arcs=((0, 2, R_ARC),), length=.7)
cur()["dials"].append(dict(id="brk_rf", u=at(490, 506)[0], v=at(490, 506)[1], r=21, cal=((0, 172), (16, 8)), labels={4: "4", 8: "8", 12: "12"}, minor=1, major=4, title=(), arcs=(), ring=None, bare=True)); item("needle", "brk_r", *at(490, 506), "WHEEL BRAKES, pressure right, kg/cm²", r=21, length=.7, look="white", cal=((0, 172), (16, 8)), drive="brk_r", up=-1.4)
knob("cab_temp", *at(456, 549), "ЗАДАТЧИК ТЕМПЕР: warmth of the cockpit", .5, 13, "bar", None, None); TG(*at(478, 537), "ЗАДАТЧИК\nТЕМПЕР", 1.7)
cur()["boxes"].append((*at(410, 532), 24, 11)); lamp("SUVP", *at(410, 532), 20, 7, "СУВ-П", GRN, "Computer for ground attack is ready", 3.4); nut("t_suvp", *at(410, 549), "КОНТРОЛЬ СУВ-П: tests the computer for ground attack", 6.5); TG(*at(410, 541), "КОНТРОЛЬ", 1.6)
item("plug", "suit_plug", *at(499, 549), "Socket for the flight recorder's plug")
front("pc31", 400, 570, 506, 606, "Weapon settings (ПК-31)", lift=.010, base=BLK, light="PANEL")
toggle("vsk", *at(412, 582), "ВСК: the weapon system's own test", ["ВСК", "РАБ"], 1, size=1.9, gap=9.5)
for _i, _x, _s, _c, _n in (("vsk_rst", 434, "ВСК\nСБРОС", (206, 206, 196), "ВСК СБРОС: ends the test"), ("vsk_go", 459, "ОТКАЗ\nПРОД", (206, 206, 196), "ПРОДОЛЖ ВСК: goes on after a fault"), ("vsk_ok", 484, "ГОТОВ", (40, 120, 70), "ГОТОВ: the weapon system is ready")):
    button(_i, *at(_x, 579), _n, 20, 13, _s, "VSK_OK" if _i == "vsk_ok" else None, "square", _c, glow=GRN)
rotary("wl_far", *at(446, 597), "Weapon settings, left knob", ["1", "2", "3", "4", "5"], 0, -100, 50, 5.4, "pointer", size=1.7); rotary("wl_near", *at(484, 597), "Weapon settings, right knob", ["1", "2", "3", "4", "5"], 0, -100, 50, 5.4, "pointer", size=1.7)

# --- RIGHT OF THE PANEL: signal lamps, navigation ------------------------------------------------------------------------------
TLP = Face(D(4.018, 1.052, .322), -45, 4)
TLP.board("tlp", 0, 0, 96, 300, "Signal lamps (ТЛП)", .010, (30, 31, 32), "", res=1.5)
RD, AM, GR, WH = (1, .13, .06), (1, .62, .10), (.30, 1, .40), (1, 1, .92)
LAMPS = [("GBX_FIRE", "ПОЖАР\nКСА", RD, "FIRE at the gearbox between the engines"), None,
         ("FIRE_1", "ПОЖАР\nЛЕВ ДВ", RD, "LEFT ENGINE burns"), ("FIRE_2", "ПОЖАР\nПРАВ ДВ", RD, "RIGHT ENGINE burns"),
         ("LOW_1", "СНИЗЬ ОБ\nЛЕВ ДВ", RD, "LEFT ENGINE: too hot or too fast, take power off"), ("LOW_2", "СНИЗЬ ОБ\nПРАВ ДВ", RD, "RIGHT ENGINE: too hot or too fast, take power off"),
         ("OIL_1", "МАСЛО\nЛЕВ ДВ", RD, "LEFT ENGINE: low oil pressure"), ("OIL_2", "МАСЛО\nПРАВ ДВ", RD, "RIGHT ENGINE: low oil pressure"),
         ("OIL_G", "МАСЛО\nКСА", RD, "GEARBOX: low oil pressure"), ("FUEL_550", "ОСТАЛОСЬ\n550 КГ", RD, "FUEL LOW: 550 kg left"),
         ("HYD", "ДВЕ\nГИДРО", RD, "HYDRAULIC PRESSURE lost"), ("SOS", "ОТКАЗ\nСОС", RD, "Stall protection (СОС) has failed"),
         ("ARMED", "ОРУЖИЕ\nГЛАВН", AM, "MASTER ARM is on"), ("DAMP_OFF", "ДЕМПФЕР\nВЫКЛ", AM, "DAMPER is off: press ДЕМП"),
         ("ST_1", "ЗАПУСК\nЛЕВ ДВ", GR, "LEFT ENGINE is being started"), ("ST_2", "ЗАПУСК\nПРАВ ДВ", GR, "RIGHT ENGINE is being started"),
         ("AB_1", "ФОРСАЖ\nЛЕВ ДВ", GR, "LEFT AFTERBURNER burns"), ("AB_2", "ФОРСАЖ\nПРАВ ДВ", GR, "RIGHT AFTERBURNER burns"),
         ("TR_R", "ТРИММЕР\nРП", GR, "Rudder trim stands in the middle"), ("TR_S", "ТРИММЕР\nСТАБИЛ", GR, "Tail trim stands in the middle")]
_low = [("TR_A", "ТРИММЕР\nЭЛЕРОН", GR, "Aileron trim stands in the middle"), ("ARU", "АРУ\nВЗЛ-ПОС", GR, "Feel unit is set for take-off and landing"), ("MODE1", "РЕЖИМ 1", GR, "The missile battery's first mode"),
        ("MRK", "МАРКЕР", GR, "MARKER BEACON"), ("HYD_EM", "АВАР\nНАСОС", GR, "EMERGENCY HYDRAULIC PUMP runs"), ("RDR_RDY", "РЛС\nГОТОВ", GR, "RADAR is ready"), None, None, None]
for _k, _e in enumerate(LAMPS):
    _u, _v = 25 + 46 * (_k % 2), 12.5 + 21.2 * (_k // 2)
    if _e:
        lamp("T_" + _e[0], _u, _v, 41, 16.5, _e[1], _e[2], _e[3], 5.4); cur()["items"][-1]["bg"] = (44, 46, 46)
    else:
        fill(_u, _v, 41, 16.5, (52, 54, 54))
for _k, _e in enumerate(_low):
    _u, _v = 17.5 + 30.5 * (_k % 3), 225 + 21.2 * (_k // 3)
    if _e:
        lamp("T_" + _e[0], _u, _v, 28, 16.5, _e[1], _e[2], _e[3], 4.4); cur()["items"][-1]["bg"] = (44, 46, 46)
    else:
        fill(_u, _v, 28, 16.5, (52, 54, 54))
A323 = Face(D(4.032, .744, .302), -45, 30)
A323.board("a323", 0, 0, 116, 160, "Navigation (А-323)", .010, (28, 29, 29), "PANEL", shape=[(0, 0), (116, 0), (116, 146), (102, 160), (14, 160), (0, 146)])
_a = lambda x, y: ((x - 1040) * .2378 + 1, (y - 60) * .2275)           # noqa: E731  the picture of its face
toggle("gyro_sel", *_a(1146, 102), "GYRO that feeds the instruments: main or standby one", ["ОСН", "ЗАП"], 0, side=True, hide=True); text(*_a(1086, 102), "ОСН", 2.1); text(*_a(1204, 102), "ЗАП", 2.1); text(*_a(1146, 72), "КВ", 2.2)
lamp("N_NEAR", *_a(1270, 82), 13, 5, "Д<21", AM, "Closer than 21 km to the beacon", 3.2); lamp("N_CORR", *_a(1270, 115), 13, 5, "КОРР", AM, "The beacon corrects the platform", 3.2)
toggle("chan_m", *_a(1396, 102), "CHANNELS: by themselves or by hand", ["АВТ", "РУЧ"], 0, side=True, hide=True); text(*_a(1340, 102), "АВТ", 2.1); text(*_a(1450, 102), "РУЧ", 2.1); text(*_a(1396, 72), "КАНАЛЫ", 2.0)
toggle("wp_af", *_a(1086, 192), "ППМ / АЭР: the keys pick waypoints or airfields", ["ППМ", "АЭР"], 0, size=2.0, gap=10)
line(_a(1150, 152), _a(1156, 142), _a(1390, 142), _a(1396, 152), w=.5); text(*_a(1270, 139), "ППМ - АЭР", 2.0, "box")
ORA = (1, .60, .08)
for _k in range(3):
    item("nkey", "wp_%d" % (_k + 1), *_a(1190 + 80 * _k, 192), f"WAYPOINT {_k + 1}, or airfield {_k + 1}", w=16, h=15, legend=str(_k + 1), lamp="WP_%d" % (_k + 1), glow=ORA)
toggle("brg_src", *_a(1457, 188), "BEARING on the course dial: РСБН beacon or АРК radio compass", ["РСБН", "АРК"], 0, size=2.0, gap=10)
line(_a(1084, 278), _a(1090, 268), _a(1300, 268), _a(1306, 278), w=.5); text(*_a(1196, 265), "МАЯКИ", 2.0, "box"); text(*_a(1346, 264), "СБРОС", 2.0); text(*_a(1428, 264), "ВК/ОБНУЛ", 1.9)
for _k in range(3):
    item("nkey", "bc_%d" % (_k + 1), *_a(1116 + 78 * _k, 316), f"BEACON {_k + 1}", w=16, h=15, legend=str(_k + 1), lamp="BC_%d" % (_k + 1), glow=ORA)
item("nkey", "nav_rst", *_a(1350, 316), "СБРОС: back to the first waypoint", w=16, h=15, legend="", lamp="NAV_RST", glow=ORA); item("nkey", "nav_zero", *_a(1426, 316), "ВК/ОБНУЛ: sets the distance flown to nought. Press it once while the platform gets ready", w=16, h=15, legend="", lamp="NAV_ZERO", glow=ORA)
item("nkey", "nav_ret", *_a(1124, 436), "ВОЗВРАТ: leads you back to the base", w=16, h=15, legend="ВОЗВР", lamp="NAV_RET", glow=ORA)
toggle("crs_half", *_a(1272, 434), "LANDING COURSE: 180 to 359 or 0 to 179 degrees", ["180-359", "0-179"], 0, size=1.9, gap=10); toggle("circle", *_a(1390, 428), "LANDING CIRCLE: left or right", ["ЛЕВ", "ПРАВ"], 0, side=True, hide=True); text(*_a(1390, 384), "КРУГ", 2.1); text(*_a(1340, 408), "ЛЕВ", 2.0); text(*_a(1450, 408), "ПРАВ", 2.0)
toggle("landing", *_a(1078, 545), "ПОСАДКА: steers you onto the runway", ["ПОСАДКА", "ОТКЛ"], 1, size=1.9, gap=11)
text(*_a(1216, 507), "НАВИГ", 2.2); window("nav_ch", *_a(1216, 550), (3, 2, 1, 0), "nav_ch", 4.4, 6.6); text(*_a(1390, 507), "ПОСАДКА", 2.1); window("ldg_ch", *_a(1390, 550), (1, 0), "ldg_ch", 4.4, 6.6)
nut("ident", *_a(1082, 656), "ОПОЗН: identifies you on the controllers' radar", 6.5); text(*_a(1086, 692), "ОПОЗН", 2.0)
rotary("nav_chk", *_a(1216, 664), "НАВИГ: channel of the navigation beacon", [str(k + 1) for k in range(16)], 2, -150, 20, 10, "round", hide=True); rotary("ldg_chk", *_a(1390, 664), "ПОСАДКА: channel of the landing beacon", [str(k + 1) for k in range(16)], 0, -150, 20, 8, "black", hide=True)

# --- CONSOLES: they slope towards the pilot; boards run from fore to aft on the right, from aft to fore on the left --------------
CA, CB = 4.165, 4.84                                        # their fore and after ends
TOP, OUTER, SLOPE, DEEP = .612, .432, 65, 226
RC, LC = Face(D(CA, TOP, OUTER), -90, SLOPE), Face(D(CB, TOP, -OUTER), 90, SLOPE)
WT, WL = .398, -10                                         # the walls lean in over the consoles; upright, their upper switches (the battery) lay hidden under the sill
RW, LW = Face(D(CA, .792, WT), -90, WL), Face(D(CB, .792, -WT), 90, WL)
LONG = (CB - CA) * 1000


def L_(u, w):
    """On the left: the board's corner for its fore edge u millimetres aft of the console's fore end."""
    return LONG - u - w


# right console, fore: threat warner's switches, radio compass
RC.board("r_fore", 2, 2, 178, 108, "Warner and voice", .004, shape=[(0, 0), (178, 0), (178, 108), (60, 108), (0, 60)])
nut("ri_rep", 18, 14, "РИ ПОВТОР: the voice says its last warning again", 7); TG(18, 27, "РИ ПОВТ", 1.9); nut("ri_test", 44, 14, "РИ ПРОВЕР: tests the warning voice", 7); TG(44, 27, "РИ ПРОВ", 1.9)
toggle("spo_on", 76, 18, "СПО: power of the threat warner", ["СПО", "ОТКЛ"], 1, hide=True, tip="white"); TG(76, 5, "СПО", 2.3); TG(76, 31, "ОТКЛ", 2.0)
cur()["boxes"].append((108, 16, 22, 12)); text(108, 16, "СО-69", 2.6); toggle("tacho", 142, 18, "САРПП: the flight recorder's own switch", ["САРПП", "ОТКЛ"], 1, hide=True, tip="white"); TG(142, 5, "САРПП", 2.0); TG(142, 31, "ОТКЛ", 1.8)
nut("ark_upr", 164, 18, "УПРАВЛ АРК: takes the radio compass over", 7); TG(162, 31, "УПР АРК", 1.7)
rotary("voice_m", 32, 52, "СПУ: what you hear, radio, beacons or both", ["РАД", "ОБА", "МАЯК"], 1, -60, 60, 8.5, "pointer", size=2.0); TG(96, 47, "ОПОЗНАВАНИЕ", 2.1)
frame_line((62, 42), (174, 42), (174, 104), (62, 104), (62, 42), w=.8)
toggle("iff_code", 76, 66, "IFF: which code", ["КП", "КО"], 0, size=2.0, gap=11, tip="white"); toggle("iff_res", 98, 66, "IFF: spare set (guarded)", ["ЗАП", "РАБ"], 1, size=2.0, gap=13, tip="guard"); toggle("iff_sos", 124, 66, "БЕДСТВИЕ: tells every radar you are in trouble (guarded)", ["БЕДСТ", "ОТКЛ"], 1, size=2.0, gap=13, tip="guard")
item("lever", "iff_erase", 150, 66, "СТИР: wipes the secret code (under its red cover)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78)); TG(150, 88, "СТИР", 2.0); rotary("iff_m", 112, 92, "IFF: mode", ["АВТ", "КД", "±15"], 0, -50, 50, 7, "black", size=1.8)
RC.board("ark", 56, 114, 122, 108, "Radio compass (АРК)", .008, GRAPH, "CONSOLE", shape=[(10, 0), (112, 0), (122, 12), (122, 98), (112, 108), (22, 108), (0, 84), (0, 12)])
rotary("adf_ch", 34, 38, "АРК: channel of the radio compass", ["1", "2", "3", "4", "П"], 0, -64, 32, 10, "bat", size=2.8, rl=17); sheet._p["items"][-1]["look"] = "pointer"; text(36, 8, "КАНАЛЫ АРК", 2.6)
toggle("adf_tlf", 74, 34, "АРК: voice or morse", ["ТЛФ", "ТЛГ"], 0, size=2.3, gap=11); toggle("adf_ant", 100, 34, "АРК: finds the beacon (КОМП) or only listens (АНТ)", ["КОМП", "АНТ"], 0, size=2.3, gap=11)
knob("adf_vol", 44, 82, "АРК: loudness", .5, 8, "black", None, None); text(44, 68, "ГРОМК", 2.3); nut("adf_loop", 92, 82, "РАМКА: turns its aerial, the needle must swing away and come back", 7, (170, 60, 54)); text(92, 68, "РАМКА", 2.3)

# right console, middle: guidance, start of the engines
RC.board("gd_top", 188, 2, 86, 44, "Guidance radio", .008, (30, 31, 32), "CONSOLE", shape=[(12, 0), (74, 0), (86, 12), (86, 32), (74, 44), (12, 44), (0, 32), (0, 12)])
rotary("gd_kd", 24, 22, "Guidance: where the course comes from", ["АВТ", "КД", "КП"], 0, -90, 45, 7, "pointer", size=1.9); toggle("gd_set", 54, 22, "Guidance: working or spare set", ["РАБ", "ЗАП"], 0, size=1.9, gap=11); lamp("GD_KP", 74, 12, 9, 7, "КП", GRN, "Guidance comes from the command post", 3.4); lamp("GD_KD", 74, 32, 9, 7, "КД", GRN, "Course from the computer", 3.4)
RC.board("guide", 188, 50, 196, 98, "Guidance (БИРЮЗА)", .007, GRAPH, "CONSOLE", shape=[(10, 0), (186, 0), (196, 10), (196, 88), (186, 98), (10, 98), (0, 88), (0, 10)])
frame_line((3, 11), (11, 3), (185, 3), (193, 11), (193, 87), (185, 95), (11, 95), (3, 87), (3, 11), w=.6)
for _k, (_i, _u, _s, _n) in enumerate((("gd_wave", 34, "ВОЛНА", "wave"), ("gd_code", 88, "ШИФР", "code"), ("gd_ch", 142, "КАНАЛ", "channel"))):
    rotary(_i, _u, 34, "GUIDANCE from the command post: " + _n, [str(k) for k in range(1, 21 if _k == 0 else 11)], 2, -150, 16 if _k == 0 else 30, 9.5, "pointer", size=1.8, rl=14.5); text(_u, 62, _s, 2.6); fill(_u, 78, 20, 13, (120, 150, 190))
for _k, _n in enumerate(("test", "reset", "call")):
    nut("gd_b%d" % (_k + 1), 180, 24 + 24 * _k, "GUIDANCE: " + _n, 6, (170, 60, 54))
RC.board("start", 282, 2, 102, 44, "Starting the engines", .008)
toggle("apu_mode", 18, 23, "ВСУ: what the little turbine does. ЗАПУСК starts, ПРОКР only turns", ["ЗАПУСК", "ПРОКР"], 0, hide=True, tip="white"); TG(20, 6, "ЗАПУСК", 2.0); TG(20, 39, "ПРОКРУТКА", 1.7)
toggle("start_sel", 56, 23, "WHICH ENGINE: left, both one after the other, or right", ["ЛЕВ", "ОБА", "ПРАВ"], 1, side=True, hide=True, tip="white"); TG(56, 8, "ЗАПУСК ОБОИХ", 1.9); TG(42, 23, "ЛЕВ", 1.9); TG(72, 23, "ПРАВ", 1.9)
item("bigbut", "gnd_start", 90, 20, "ЗАПУСК НА ЗЕМЛЕ: press it, the start runs by itself, the right engine first", w=11, h=11); TG(82, 38, "ЗАПУСК НА ЗЕМЛЕ", 1.7)
RC.board("opener", 188, 152, 196, 72, "Air, seat", .004); item("lever", "air_lev", 60, 36, "ПИТАНИЕ КАБИНЫ: air for the cockpit, open or shut", look="airlev", pos=["OPEN", "SHUT"], start=0, swing=(-34, 34)); TG(60, 8, "ПИТАНИЕ КАБИНЫ", 2.2); TG(22, 30, "ОТКР", 2.0); TG(98, 30, "ЗАКР", 2.0)
item("pull", "seat_arm", 150, 38, "ЧЕКА КРЕСЛА: the ejection seat's pin. IN on the ground, OUT before take-off", look="pinflag", pos=["IN", "OUT"], start=0, travel=.022); TG(150, 8, "ЧЕКА КРЕСЛА", 2.2)

# right console, aft: power for the systems
RC.board("sysp", 392, 2, 250, 120, "Power for the systems", .005)
SYS = [("pw_radio", "РАДИО", "RADIO"), ("pw_sys", "СИСТ\nСАМ", "AIRCRAFT SYSTEMS"), ("pw_gyro", "ГИРО\nОСН", "MAIN GYRO: the inertial platform"), ("pw_gyro2", "ГИРО\nЗАП", "STANDBY GYRO"), ("pw_nav", "НАВИГ", "NAVIGATION computer"),
       ("pw_afcs", "САУ", "AUTOMATIC FLIGHT CONTROL"), ("pw_iff", "СРО", "IFF: tells friends who you are"), ("pw_rec", "РЕГИСТР", "FLIGHT RECORDER"), ("pw_weap", "ОРУЖ", "WEAPONS: gun and pylons"), ("pw_suv", "СУВ", "WEAPON CONTROL: radar, infra-red eye, computer")]
for _k, (_i, _s, _n) in enumerate(SYS):
    _u, _v = 26 + 48 * (_k % 5), 34 + 58 * (_k // 5)
    toggle(_i, _u, _v, _n + ": power", ON, 1, hide=True, tip="white"); TG(_u, _v - 18, _s, 2.2)
item("lever", "sys_frame", 122, 112, "FRAME over the switches: down moves all ten to ON at once", look="frame", pos=["UP", "DOWN"], start=0, swing=(0, 46), w=148, h=104)
RC.board("syst", 392, 126, 250, 98, "Tests, platform", .005)
toggle("hot_mic", 24, 26, "СПУ: the microphone is always open, or only when you press", ["ПОСТ", "НАЖ"], 1, size=1.9, gap=12, tip="white"); nut("t_spu", 52, 26, "СПУ: talks to the ground crew", 7.5); TG(52, 13, "СПУ", 2.0); nut("t_sws", 80, 26, "РИ: tests the warning voice", 7.5); TG(80, 13, "КОНТР РИ", 1.8)
toggle("ins_op", 110, 26, "PLATFORM: ПОДГОТ gets it ready, РАБОТА lets it work", ["РАБОТА", "ПОДГОТ"], 1, size=2.0, gap=12, tip="white")
frame_line((10, 47), (134, 47), w=.6); TG(72, 47, "КОНТРОЛЬ", 2.1)
for _k, (_i, _s, _n) in enumerate((("t_ark", "АРК", "the radio compass"), ("t_sos", "СОС", "the stall protection"), ("t_mrk", "МРП", "the marker beacon receiver"), ("t_aru", "АРУ", "the feel unit"), ("t_aek", "ЭКРАН", "AEKRAN"))):
    nut(_i, 18 + 27 * _k, 64, "КОНТРОЛЬ: tests " + _n, 7.5); TG(18 + 27 * _k, 53.5, _s, 1.9)
nut("t_sim1", 60, 86, "ИМИТ ВЫП ШАССИ: for the mechanics", 6.5); nut("t_sim2", 88, 86, "ИМИТ ОРУЖ: for the mechanics", 6.5); TG(74, 77, "ИМИТ ШАССИ   СИСТ  ОРУЖ", 1.6); lamp("S_ARU", 24, 85, 20, 11, "АРУ\nИСПР", RD, "Feel unit has failed its test", 3.4)
for _k, (_i, _s, _c, _n) in enumerate((("S_RAMP1", "КЛИН\nЛЕВ", GR, "Left intake ramp checked"), ("S_NAV", "НАВИГ\nГОТОВ", GR, "PLATFORM is ready"), ("S_RAMP2", "КЛИН\nПРАВ", GR, "Right intake ramp checked"), ("S_FAST", "УСКОР\nПОДГОТ", GR, "PLATFORM: ready after the quick way"), ("S_SOS", "НЕТ РЕЗ\nСОС", RD, "Stall protection has no spare channel"), ("S_PTO", "ОТКАЗ\nПТО", RD, "The converter has failed or is off"))):
    lamp(_i, 164 + 42 * (_k % 2), 20 + 27 * (_k // 2), 36, 18, _s, _c, _n, 5)

# right wall: heating, lighting, electrical power
RW.board("heat", 14, 10, 92, 148, "Heating", .006, shape=[(16, 0), (92, 0), (92, 148), (0, 148), (0, 70), (6, 20)])
TG(52, 12, "ОБОГРЕВ КАБИНЫ\nАВТ", 2.0); toggle("cab_heat", 52, 40, "COCKPIT HEATING: hot, by itself, or cold", ["ГОР", "АВТ", "ХОЛ"], 1, side=True, hide=True, tip="white"); fill(34, 46, 4, 12, (232, 150, 40)); fill(70, 46, 4, 12, (70, 180, 226)); TG(34, 60, "ГОР", 2.0); TG(70, 60, "ХОЛ", 2.0)
TG(50, 82, "ОБОГРЕВ СТЕКЛА\nПВД", 2.0); toggle("pitot", 50, 112, "HEATING of the windscreen and the pitot tubes", ON, 1, hide=True, tip="white"); TG(50, 134, "ОТКЛ", 2.0); bolts((16, 88))
RW.board("lamps", 112, 10, 132, 148, "Lamps", .006, shape=[(14, 0), (132, 0), (132, 148), (0, 148), (0, 60), (10, 50)])
TG(40, 12, "СИГНАЛИЗАТОРЫ ЯРЧЕ", 1.9); knob("lt_warn", 40, 36, "SIGNAL LAMPS: brightness", 1, 10, "bar", None, None); nut("lamp_test", 104, 34, "КОНТР ЛАМП: hold it, every lamp must light", 9); TG(104, 14, "КОНТР\nЛАМП", 2.0)
TG(30, 72, "АНО ПРОБЛ", 1.9); toggle("nav_l", 28, 100, "NAVIGATION LIGHTS (АНО): 100 %, off, 10 %", ["100%", "ОТКЛ", "10%"], 1, side=True, hide=True, tip="white"); TG(12, 114, "100%", 1.8); TG(46, 114, "10%", 1.8); TG(28, 128, "ОТКЛ", 1.9)
TG(94, 72, "ЗАЛИВАЮЩИЙ СВЕТ", 1.9); knob("lt_flood", 94, 104, "FLOOD LIGHT in the whole cockpit", 0, 17, "black", None, None)
RW.board("light", 292, 10, 150, 148, "Lighting", .006, shape=[(10, 0), (140, 0), (150, 10), (150, 148), (0, 148), (0, 10)])
TG(74, 10, "ОСВЕЩЕНИЕ", 2.8); TG(44, 28, "ПАНЕЛЬ", 1.9); knob("lt_panel", 44, 52, "LIGHTING of the upper panels and displays", 0, 13, "grey", None, None); TG(112, 28, "КАРТА", 1.9); knob("lt_map", 112, 52, "MAP LIGHT", 0, 9, "grey", None, None)
TG(34, 84, "ПУЛЬТЫ", 1.9); knob("lt_con", 34, 112, "LIGHTING of the consoles", 0, 10, "bar", None, None); TG(112, 84, "ПРИБОРЫ", 1.9); knob("lt_inst", 112, 112, "LIGHTING of the instruments", 0, 10, "bar", None, None); bolts((74, 72))
RW.board("elec", 462, 6, 150, 158, "Electrical power", .006, shape=[(46, 0), (104, 0), (126, 40), (150, 110), (150, 158), (0, 158), (0, 110), (24, 40)])
TG(75, 9, "АККУМ БОРТ-АЭР", 2.1); toggle("bat", 75, 30, "BATTERY / GROUND SUPPLY: the first switch of every start", ON, 1, hide=True, tip="white")
ELEC = [("gen_dc", "ГЕН\n=", "DIRECT CURRENT GENERATOR"), ("gen_ac", "ГЕН\n~", "ALTERNATING CURRENT GENERATOR"), ("pto", "ПТО", "CONVERTER: alternating current from the battery"), ("eng_sys", "СИСТ\nДВИГ", "ENGINE SYSTEMS"), ("fuel_pump", "НАСОС\nТОПЛ", "FUEL PUMP"), ("app", "ППК", "ANTI-SURGE: keeps the engines from choking")]
for _k, (_i, _s, _n) in enumerate(ELEC):
    _u, _v = 36 + 39 * (_k % 3), 80 + 52 * (_k // 3)
    toggle(_i, _u, _v, _n, ON, 1, hide=True, tip="white"); TG(_u, _v - 19, _s, 2.0)
item("lever", "el_frame", 75, 154, "FRAME over the switches: down moves all six to ON at once", look="frame", pos=["UP", "DOWN"], start=0, swing=(0, 46), w=118, h=106)
# right sill: throwing the canopy off, the canopy's pin
RS = Face(D(4.36, .894, .388), -90, 0)
RS.board("sill_r", 60, 8, 150, 36, "Canopy jettison", .002, (62, 56, 54), "", res=1.6); item("pull", "can_jett", 74, 18, "АВТОНОМНЫЙ СБРОС ФОНАРЯ: blows the canopy off (kept from working here)", look="striped", pos=["IN", "OUT"], start=0, travel=.012)
RS.board("sill_pin", 236, 6, 62, 38, "Canopy pin", .003, (70, 66, 64), ""); text(18, 8, "ШТЫРЬ", 2.4); text(46, 8, "УТОПЛЕН", 2.2); text(18, 31, "ФОНАРЬ", 2.4); text(46, 31, "ЗАКРЫТ", 2.4); item("flag", "can_pin", 31, 19.5, "CANOPY PIN: red stands out while the canopy is not locked", w=9, h=9, legend="!", drive="can_open")

# left console, fore: weapon settings, emergency switches
LC.board("pus31", L_(6, 104), 4, 104, 128, "Weapon settings (ПУ-С31)", .008, GRAPH, shape=[(12, 0), (84, 0), (104, 20), (104, 116), (92, 128), (12, 128), (0, 116), (0, 12)])
line((52, 3), (52, 46), w=.5); line((2, 46), (102, 46), w=.5)
toggle("lock_dir", 28, 24, "НАВЕДЕНИЕ: who points the radar", ["НАВЕД", "АВТ"], 1, size=2.0, gap=11); toggle("lock_iff", 78, 26, "ЗАХВАТ: locks on foes only, or on friends too", ["ЧУЖОЙ", "СВОЙ"], 0, size=2.0, gap=11)
toggle("em_arm", 24, 74, "АВАР СБРОС: arms the bombs that are thrown off", ["ВЗР", "НЕ ВЗР"], 1, size=1.9, gap=12, tip="wide"); toggle("coop", 52, 74, "Missiles against ground targets: alone or together", ["СОВМ", "БЕЗ Т"], 1, size=1.9, gap=12); toggle("air_gnd", 80, 74, "ВОЗДУХ / ЗЕМЛЯ: what the weapons are for", ["ВОЗД", "ЗЕМЛЯ"], 0, size=1.9, gap=12)
item("lever", "em_rel", 60, 108, "АВАР СБРОС: throws everything off the wings (under the orange cover; nothing hangs there that falls)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="Orange"); TG(24, 108, "АВАР\nСБРОС", 2.1)
LC.board("emer", L_(116, 176), 4, 176, 130, "Emergency switches", .006)
for _k in range(22):                                          # the red and white line round the fuel cocks
    fill(76 + 0, 4 + 5.7 * _k, 2, 3, R_ARC if _k % 2 else (236, 232, 224)); fill(134, 4 + 5.7 * _k, 2, 3, R_ARC if _k % 2 else (236, 232, 224))
for _e, _v in ((1, 28), (2, 102)):
    toggle("fsov%d" % _e, 105, _v, f"КРАН: fuel cock of the {'LEFT' if _e == 1 else 'RIGHT'} engine, shut only in a fire (under its yellow guard)", ["ОТКР", "ЗАКР"], 0, hide=True, tip="white"); TG(118, _v - 14, "КРАН " + ("ЛЕВ" if _e == 1 else "ПРАВ"), 1.9); TG(88, _v, "ЗАКР", 1.8, rot=0); fill(105, _v, 12, 18, (222, 180, 40))
toggle("fire_ext", 105, 65, "ПОЖАР: fire extinguisher into the left engine, or the right one. Hold it", ["ЛЕВ", "КСА", "ПРАВ"], 1, spring=(0, 2), tip="guard", side=True, hide=True); TG(105, 51, "ПОЖАР", 2.1); TG(87, 65, "ЛЕВ", 1.8); TG(124, 65, "ПРАВ", 1.8)
for _i, _u, _v, _s, _n, _p, _st in (("ab_off", 22, 26, "ФОРСАЖ", "AFTERBURNER: on, or cut off in an emergency (guarded)", ["ВКЛ", "ОТКЛ"], 0), ("relight1", 22, 66, "ЗАП ВОЗД\nЛЕВ", "LIGHTS THE LEFT ENGINE again in flight (guarded)", ["ЗАП", "ОТКЛ"], 1), ("relight2", 52, 66, "ЗАП ВОЗД\nПРАВ", "LIGHTS THE RIGHT ENGINE again in flight (guarded)", ["ЗАП", "ОТКЛ"], 1), ("drive_off", 22, 104, "ПРИВОД\nГЕН", "GENERATOR DRIVE: off in an emergency (guarded)", ["ОТКЛ", "РАБ"], 1),
                               ("ramp_e1", 155, 40, "КЛИН УБР\nЛЕВ", "LEFT INTAKE RAMP: folds it away in an emergency (guarded)", ["УБР", "АВТ"], 1), ("ramp_e2", 155, 92, "КЛИН УБР\nПРАВ", "RIGHT INTAKE RAMP: folds it away in an emergency (guarded)", ["УБР", "АВТ"], 1)):
    toggle(_i, _u, _v, _n, _p, _st, hide=True, tip="guard"); TG(_u, _v - 17, _s, 1.8)
# flaps, radio, feel unit
LC.board("flapsp", L_(300, 112), 4, 112, 62, "Flaps", .007); TG(56, 8, "ЗАКРЫЛКИ", 2.8)
for _i, _u, _s, _c, _n in (("fl_dn", 18, "ВЫП", (226, 204, 120), "FLAPS DOWN: for take-off and landing"), ("fl_em", 52, "АВАР ВЫП", (214, 150, 140), "FLAPS DOWN in an emergency, with the general system's reserve"), ("fl_up", 92, "ЗАКР", (170, 206, 160), "FLAPS UP")):
    nut(_i, _u, 44, _n, 10.5, _c); TG(_u, 30, _s, 2.2)
toggle("fl_off", 73, 44, "Flaps' automatic: on or off", ["ВКЛ", "ОТКЛ"], 0, hide=True); TG(73, 24, "ОТКЛ", 1.8)
LC.board("r862", L_(300, 112), 70, 112, 60, "Radio, switches", .006, GRAPH); lamp("R862", 14, 14, 9, 9, None, GRN, "The radio works"); toggle("r_ark", 44, 26, "RADIO: АРК needle on its station", ["АРК", "ОТКЛ"], 1, size=2.0, gap=12); toggle("r_guard", 18, 40, "АВАР ПРИЕМ: listens on the emergency channel too", ["АП", "ОТКЛ"], 0, size=2.0, gap=11); toggle("r_sq", 96, 26, "ПШ: squelch", ["ПШ", "ОТКЛ"], 0, size=2.0, gap=12); knob("r_vol", 70, 36, "RADIO: loudness", .6, 9, "black", None, None)
LC.board("r862b", L_(300, 112), 134, 112, 88, "Radio R-862", .008, GRAPH); window("r_chw", 56, 14, (1, 0), "r_ch", 7, 10); text(56, 32, "КАНАЛ", 3.2); rotary("r_ch", 56, 60, "RADIO R-862: channel", [str(k) for k in range(20)], 3, -150, 16, 20, "cross", hide=True); cur()["items"][-1]["kind"] = "crossknob"
LC.board("aru", L_(6, 104), 138, 104, 86, "Feel unit, brake chute", .006); TG(22, 10, "АВАР\nНАСОС", 2.0); toggle("em_pump", 22, 34, "EMERGENCY HYDRAULIC PUMP (guarded): keeps the controls alive when both engines are out", ON, 1, hide=True, tip="guard")
for _k in range(6):
    fill(58 + 8 * _k, 22, 3.4, 40, (206, 208, 204))
item("bigbut", "chute_off", 78, 22, "СБРОС ПАРАШЮТА: lets the brake parachute go", w=12, h=12); TG(78, 42, "СБРОС ПАРАШ", 2.0)
toggle("aru_m", 72, 66, "АРУ: how heavy the stick feels, by itself or off", ["АРУ АВТ", "ОТКЛ"], 0, hide=True, tip="white"); TG(72, 51, "АРУ АВТ", 2.0); TG(72, 81, "ОТКЛ", 1.8); toggle("mrk_off", 22, 66, "МРК: stall protection off in an emergency (guarded)", ["РАБ", "ОТКЛ"], 0, hide=True, tip="guard"); TG(22, 81, "МРК АВАР", 1.7)
LC.board("oxy", L_(116, 176), 138, 176, 86, "Oxygen", .005); cur()["boxes"].append((88, 43, 92, 76))
for _k, (_i, _s0, _s1, _c, _n, _st) in enumerate((("o2_mix", "СМЕСЬ", "100% О2", "Ice", "OXYGEN: mixed with air, or pure", 0), ("o2_em", "ОТКЛ", "АВАР ВКЛ", "Ivory", "OXYGEN in an emergency: flows all the time", 0), ("o2_vent", "ОТКЛ", "ВЕНТ ШЛ", "Pink", "HELMET: blows air over the visor", 0))):
    item("lever", _i, 88, 18 + 25 * _k, _n, look="fork", pos=[_s0, _s1], start=_st, swing=(-26, 26), col=_c); TG(22, 18 + 25 * _k, _s0, 2.1); TG(154, 18 + 25 * _k, _s1, 2.1)
LC.board("suit", L_(420, 110), 4, 110, 220, "Oxygen valve, suit", .004); item("rotvalve", "o2_valve", 55, 48, "ВЕНТИЛЬ О2: main valve of the oxygen, open it before the flight", r=24, pos=["ЗАКР", "ОТКР"], start=0, degs=[-50, 50]); TG(55, 84, "ВЕНТИЛЬ О2", 2.3); TG(16, 20, "ЗАКР", 2.0); TG(94, 20, "ОТКР", 2.0)
knob("suit_v", 55, 128, "ВЕНТ КОСТЮМА: air for the flying suit", .3, 14, "bar", None, None); TG(55, 104, "ВЕНТ КОСТЮМА", 2.1); nut("t_g", 55, 178, "ППК: tests the anti-g suit, it squeezes your legs", 10); TG(55, 162, "КОНТР ППК", 2.1)
# left wall: throttles, the pod above them, canopy
THR = Face(D(5.02, .770, -WT - .022 * math.tan(math.radians(-WL))), 90, WL)
THR.board("thrq", 0, 0, 760, 118, "Throttles", .004, res=1.0)
item("throttles", "thr1", 420, 62, "LEFT THROTTLE (the outer half): tap it over the stop at СТОП, drag it from idle to full and on to the afterburner", travel=.140, e=1)
item("throttles", "thr2", 420, 62, "RIGHT THROTTLE (the inner half): tap it over the stop at СТОП, drag it from idle to full and on to the afterburner", travel=.140, e=2)
for _u, _s in ((376, "СТОП"), (420, "МГ"), (524, "МАКС"), (572, "ФОРСАЖ")):
    TG(_u, 106, _s, 2.6)
item("lever", "decomp", 34, 66, "РАЗГЕРМЕТИЗАЦИЯ: lets the cockpit's pressure out", look="redtab", pos=["SEALED", "OPEN"], start=0, swing=(0, 60)); TG(34, 40, "РАЗГЕРМ", 2.1)
knob("friction", 104, 64, "ТУГО: how stiff the throttles move", .4, 21, "bar", None, None); TG(104, 32, "ТУГО", 2.6)
rotary("wpn", 190, 66, "ВЫБОР ОРУЖИЯ (the switch on the stick): R-27R, R-60M or the gun", ["Р-27", "Р-60", "ВПУ"], 2, -55, 55, 11, "pointer", size=2.6); TG(190, 38, "ОРУЖИЕ", 2.2)
toggle("spd_brk", 262, 66, "ТОРМОЗ ЩИТКИ (the switch on the throttle): speed brakes in or out", ["УБР", "ВЫП"], 0, tip="wide", hide=True); TG(262, 48, "УБР", 2.2); TG(262, 86, "ВЫП", 2.2); TG(262, 34, "ТОРМ ЩИТКИ", 2.0)
POD = Face(D(4.62, .900, -.395), 90, 10)
POD.board("pod", 40, 0, 200, 74, "Brake chute, canopy lamp", .034, (120, 134, 140), "CONSOLE", thick=45, shape=[(16, 0), (176, 0), (200, 20), (200, 60), (180, 74), (20, 74), (0, 58), (0, 16)])
item("bigbut", "chute", 32, 30, "ВЫПУСК ПАРАШЮТА: brake parachute, after touchdown and below 320 km/h", w=13, h=13); TG(32, 56, "ВЫПУСК\nПАРАШЮТА", 2.0)
toggle("pylons", 84, 36, "ПОДВЕСКИ: inner pylons first, or the outer ones", ["ВНУТР", "ВНЕШН"], 0, size=2.0, gap=12); TG(84, 12, "ПОДВЕСКИ", 2.0); lamp("CLOSE_CAN", 142, 34, 50, 22, "ЗАКРОЙ\nФОНАРЬ", RED_, "CLOSE THE CANOPY", 6.5)
CAN = Face(D(4.375, .902, -.390), 90, 0)
CAN.board("canp", 0, 6, 72, 60, "Canopy", .036, (92, 62, 44), "CONSOLE", thick=45); text(36, 52, "ФОНАРЬ", 4.2); item("lever", "canopy", 36, 26, "ФОНАРЬ: forward opens the canopy, back shuts it, and to the wall locks it", look="canlev", pos=["ОТКР", "СТОП", "ЗАКР", "ГЕРМ"], start=0, swing=(36, 12, -12, -36))
for _u, _s in ((10, "ГЕРМ"), (28, "ЗАКР"), (46, "СТОП"), (63, "ОТКР")):
    text(_u, 6, _s, 1.7)
# mirrors, on the canopy's bow; the magnetic compass above the panel
panel("kipr", 50, 50, D(3.79, 1.335, .185), 90, 0, name="Magnetic compass", light="INST", base=(24, 24, 25), thick=20); item("compass", "mag", 25, 25, "Magnetic compass (КИ-13): works without power", r=18)

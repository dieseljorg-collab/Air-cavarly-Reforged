"""Every panel, switch, knob, lamp and dial of the Su-17M4R's cockpit (game id su17), as data (see sheet.py).

The reconnaissance Fitter of the Soviet regiments in East Germany: Russian lettering, metric instruments, one AL-21F-3
engine, the ASP-17 sight, the IT-23 television screen and the KKR-1 pod's panel. Places were measured off straight views
of the cockpit and checked against photographs of real Su-17M4 and Su-22M4 ones (looked at only). The names you read when
you touch something are English. Guesses: exact millimetres between panels, small print of the radio sets, the wire frame
over the front block of switches, and that the television screen shows what the cameras are pointed at.

The drawing frame is shifted so that the pilot's eye stands where the MiG-29's does (4.62, 1.32): both sit on a K-36.
"""
import math
import numpy as np
import sheet
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur
from sheet import text as _text

sheet.SCALE[0] = 1.10
LIGHTS = ["", "INST", "PANEL", "CONSOLE"]
YEL, G_ARC, R_ARC, ICE = (226, 184, 44), (60, 160, 84), (206, 44, 34), (60, 170, 214)
GRY, BLK, IVORY, WHT = (116, 133, 127), (33, 34, 35), (222, 220, 206), (1, .95, .80)
ON = ["ON", "OFF"]
SHEET = (640, 480)                       # the one picture: the television screen
X0, GROUND = 10.6 - .80, 2.18 - .40


def D(x, y, s=0.0):
    """x aft, y up, s to starboard; add .80 to x and take .40 off y for the frame of tools/jets/su17.py."""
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

    def board(self, id, u, v, w, h, name="", lift=.003, base=GRY, light="CONSOLE", shape=None, thick=None, **kw):
        """A panel with its corner at u, v on this plane; what follows is given in its own millimetres."""
        p = panel(id, w, h, at=tuple(self.at(u, v, lift)), name=name, base=base, light=light, shape=shape, thick=thick or min(lift * 1000, 20), **kw)
        p.update(pose(self.r, self.u))
        if base in (GRY, IVORY):
            p["ink"] = (24, 26, 27)
        return p


def text(u, v, s, size=2.7, col=None, rot=0, anchor="mm"):
    """Words on two lines get air between them."""
    rows = s.split("\n")
    for k, t in enumerate(rows):
        _text(u, v + (k - (len(rows) - 1) / 2) * size * 1.62, t, size, col, rot, anchor)


def TG(u, v, s, size=2.2, **kw):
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


_toggle = toggle


def toggle(*a, **kw):                                      # noqa: F811
    """There are very many of them: slim levers, but for the guarded and the winged ones."""
    _toggle(*a, **kw)
    cur()["items"][-1]["thin"] = kw.get("tip") not in ("guard", "wide")


def lampbut(id, u, v, glow, name, r=6.5, lamp=None):
    """A round button with a lamp in it, in a ribbed black ring."""
    item("lampbut", id, u, v, name, r=r, w=r * 2, h=r * 2, glow=glow, lamp=lamp or id.upper())


def glass(id, u, v, glow, name, r=5.0):
    """A big round signal lamp under a coloured dome."""
    item("domelamp", id, u, v, name, r=r, glow=glow)


def azs(id, u, v, name, pos=None, start=1):
    """One of the many automatic switches (АЗС): a white grip with a blue end."""
    item("azs", id, u, v, name, pos=pos or ON, start=start, side=False, spring=None, guard=None, tip="blue", lift=False)


def bolts(*pts):
    """The big grey turn-lock heads that hold the boxes down."""
    cur().setdefault("bolts", []).extend(pts)


def louvre(u, v, w, h):
    cur().setdefault("louvres", []).append((u, v, w, h))


# --- FRONT PANEL. Measured off a straight view of it: U, V turn the picture's points into millimetres ------------------
LEAN = 14
MAIN = Face(D(4.02, .80), 0, LEAN)
K = .80


def U(px):
    return (px - 613) * K


def V(py):
    return (452 - py) * K


_o = (0, 0)


def at(px, py):
    """A point of the picture on the panel being filled."""
    return (px - _o[0]) * K, (py - _o[1]) * K


def front(id, x0, y0, x1, y1, name="", lift=.004, base=GRY, light="INST", shape=None, **kw):
    """A panel between two corners of the picture."""
    global _o
    _o = (x0, y0)
    return MAIN.board(id, U(x0), -V(y0), (x1 - x0) * K, (y1 - y0) * K, name, lift, base, light, [((x - x0) * K, (y - y0) * K) for x, y in shape] if shape else None, **kw)


# angle of attack and load, wing sweep, above on the left
front("m_up", 256, 148, 432, 328, "Angle of attack, wings", shape=[(256, 212), (274, 176), (306, 154), (340, 148), (432, 148), (432, 180), (402, 196), (402, 328), (256, 328)])
nut("uuap", *at(279, 200), "КОНТР УУАП: hold it, the angle of attack gauge tests itself", 7); TG(*at(283, 184), "КОНТР\nУУАП", 1.7)
dial("wing_i", *at(349, 180), 23, "КРЫЛО: how far the wings are swept back, degrees", ((30, -120), (63, 60)), {30: "30", 40: "40", 50: "50", 60: "60"}, 5, 10, ("КРЫЛО",), length=.72)
dial("aoa", *at(328, 264), 44, "ANGLE OF ATTACK (left side), degrees", ((0, -162), (30, -22)), {0: "0", 10: "10", 20: "20", 30: "30"}, 1, 10, ("α       Пу",), arcs=((24, 30, R_ARC),), length=.84)
cur()["dials"].append(dict(id="g_face", u=at(328, 264)[0], v=at(328, 264)[1], r=44, cal=((0, 162), (10, 22)), labels={0: "0", 2: "2", 4: "4", 6: "6", 8: "8", 10: "10"}, minor=.5, major=2, title=(), arcs=((8, 10, R_ARC),), ring=None, bare=True))
item("needle", "gmeter", *at(328, 264), "LOAD (right side), g", r=44, length=.78, look="white", cal=((0, 162), (10, 22)), drive="gmeter", up=-1.2)

# speed, height, height by radar
front("m_left", 256, 330, 420, 650, "Speed and height")
IAS = ((0, 0), (200, 40), (400, 100), (600, 160), (800, 212), (1000, 258), (1200, 300), (1400, 336))
dial("ias", *at(320, 392), 40, "AIRSPEED (УС), km/h x100", IAS, {k * 100: str(k) for k in (0, 2, 4, 6, 8, 10, 12)}, 50, 100, (), drive="ias_km"); text(*at(320, 405), "СКОРОСТЬ", 2.4)
dial("alt", *at(337, 486), 38, "ALTIMETER, metres: the needle hundreds, the window kilometres", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt_m")
window("alt_km", *at(326, 478), (1, 0), "alt_km", 5.0, 7.4); window("baro", *at(337, 507), (2, 1, 0), "baro", 3.6, 5.4); text(*at(350, 478), "КМ", 2.0); text(*at(337, 494), "Н", 3)
knob("baro_set", *at(379, 523), "Altimeter: pressure on the ground, millimetres of mercury", .5, 6, "black", None, None)
RA = ((0, -90), (50, -62), (100, -36), (200, 10), (400, 78), (600, 126), (1000, 190), (1500, 250))
dial("ralt", *at(368, 575), 38, "RADAR ALTIMETER, metres above the ground", RA, {0: "0", 50: "50", 100: "100", 200: "200", 400: "400", 600: "600", 1000: "1000", 1500: "1500"}, 0, 0, ()); text(*at(368, 592), "МЕТРЫ", 2.4)
item("needle", "ra_bug", *at(368, 575), "The height it warns you at", r=38, look="tick", length=1, cal=RA, drive="ra_bug", up=-2.4)
nut("ra_test", *at(328, 624), "КОНТР: hold it, the radar altimeter shows 15 m", 6, (170, 40, 34)); knob("ra_set", *at(404, 618), "RADAR ALTIMETER: the low height it warns you at", .06, 6, "black", None, None)
lamp("RA_LOW", *at(368, 556), 6, 4, None, (1, .2, .1), "LOW: you are below the height set on the radar altimeter"); cur()["items"][-1]["bare"] = True

# attitude and course
front("m_mid", 422, 330, 572, 650, "Attitude and course")
front("i_adi", 424, 340, 548, 470, "Attitude", lift=.012, base=(24, 25, 26), shape=[(440, 340), (532, 340), (548, 358), (548, 452), (532, 470), (440, 470), (424, 452), (424, 358)])
item("adi_ball", "adi", *at(486, 404), "ATTITUDE (КПП): the band behind shows how far the nose is up or down", r=43, ratio=1.7, bare=True, drive="c_")
item("bird", "bank", *at(486, 404), "ATTITUDE: the little aeroplane banks as you do", r=43, cal=((-180, -180), (180, 180)), drive="bank")
item("needle", "ils_v", *at(486, 404), "Steering bar: fly towards it", r=34, length=.62, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.6, col="Amber"); item("needle", "ils_h", *at(486, 404), "Glide slope bar: fly towards it", r=34, length=.62, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.2, col="Amber")
item("flag", "att_t", *at(464, 376), "T: no power, or the gyro still runs up", w=7, h=8, legend="Т", drive="att_flag"); item("flag", "att_k", *at(508, 376), "K: no power, or the gyro still runs up", w=7, h=8, legend="К", drive="att_flag")
cur()["tubes"] = [(*at(486, 463), 34, 6)]; item("needle", "slip", *at(486, 463), "Slip ball: keep it in the middle", r=17, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=.6)
button("adi_cage", *at(437, 456), "АРРЕТ: cages the gyro, the horizon settles quickly", 6, 6, None, "ADI_CAGE", "round", (150, 40, 36)); text(*at(437, 445), "АРР", 1.7)
knob("adi_trim", *at(537, 456), "Attitude: moves the pitch band up or down", .5, 5.2, "black", None, None)
front("i_hsi", 424, 478, 566, 604, "Course", lift=.012, base=(18, 19, 20), shape=[(438, 478), (552, 478), (566, 492), (566, 590), (552, 604), (438, 604), (424, 590), (424, 492)])
item("hsi_card", "hsi", *at(495, 542), "COURSE (ПНП): the card turns with the aircraft", r=42, plain=True)
item("needle", "hsi_crs", *at(495, 542), "Course set (ЗПУ)", r=38, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs"); item("needle", "hsi_brg", *at(495, 542), "Bearing to the waypoint or the beacon", r=39, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", *at(434, 512), "КС: compass without power, or still aligning", w=9, h=6, legend="КС", drive="hsi_flag")
window("dme", *at(446, 486), (2, 1, 0), "way_km", 4.4, 6.6); text(*at(466, 486), "КМ", 2.0); window("crsw", *at(545, 486), (2, 1, 0), "course", 4.4, 6.6); text(*at(523, 486), "ЗПУ", 2.0)
for _x in (430.5, 560):
    fill(*at(_x, 542), 3, 16, (206, 44, 34))
knob("hsi_crsk", *at(556, 596), "COURSE (ЗПУ): sets the course arrow", 0, 5, "black", None, None)
front("crsp", 424, 608, 570, 649, "Marker, clock", lift=.006)
lamp("MARKER", *at(458, 617), 14, 6, "МАРКЕР", (1, 1, .9), "MARKER BEACON: you pass over it", 2.6); nut("mag_sync", *at(436, 636), "СОГЛАСОВ КУРСА: brings the compass in line with the magnetic one. Hold it", 7); TG(*at(466, 636), "СОГЛАСОВ\nКУРСА", 1.7)
dial("clk_m", *at(530, 630), 18, "CLOCK (АЧС-1): your phone's time", ((0, 0), (60, 360)), {15: "3", 30: "6", 45: "9", 60: "12"}, 5, 15, (), length=.82); item("needle", "clk_h", *at(530, 630), "Clock", r=18, length=.54, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
item("needle", "clk_s", *at(530, 630), "Clock", r=18, length=.86, look="small", cal=((0, 0), (60, 360)), drive="clk_s", up=-1.0)
nut("clk_l", *at(503, 643), "Clock: starts and stops the flight time", 5, (170, 40, 34)); nut("clk_r", *at(561, 643), "Clock: starts and stops the stopwatch", 5, (170, 40, 34))

# climb and turn, lighting of the sight, flares
front("m_col3", 574, 330, 716, 650, "Climb, lighting, flares")
item("redcap", "mc", *at(590, 378), "СМ ТАБЛО, the master warning: look at the red lamps on the right. Press to reset", w=12, h=12, lamp="MASTER_CAUTION", glow=RED_); TG(*at(590, 357), "СМ ТАБЛО", 1.6)
DA = ((-200, -250), (-100, -202), (-50, -170), (-20, -138), (-10, -118), (0, -90), (10, -62), (20, -42), (50, -10), (100, 22), (200, 70))
dial("vsi", *at(660, 398), 39, "CLIMB AND TURN (ДА-200): climb in metres a second", DA, {k: str(abs(k)) for k in (-200, -100, -50, -20, 0, 20, 50, 100, 200)}, 10, 50, ())
item("needle", "turn", *at(660, 398), "Rate of turn", r=39, length=.72, look="turn", cal=((-1, -28), (1, 28)), drive="turn", up=-1.2, )
cur()["tubes"] = [(*at(660, 420), 30, 6)]; item("needle", "slip2", *at(660, 420), "Slip ball: keep it in the middle", r=15, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=-2.6)
frame_line(at(588, 520), at(582, 514), at(582, 472), at(588, 466), at(628, 466), w=.6); frame_line(at(656, 466), at(700, 466), at(706, 472), at(706, 514), at(700, 520), at(588, 520), w=.6); text(*at(642, 466), "АСП", 2.6)
knob("lt_asp", *at(614, 503), "ЯРКОСТЬ ЛАМП: brightness of the sight's lamps", .8, 8, "black", None, None); TG(*at(612, 481), "ЯРКОСТЬ\nЛАМП", 1.7)
knob("asp_scale", *at(676, 503), "ПОДСВЕТ ШКАЛ: light on the sight's scales", .5, 8, "black", None, None); TG(*at(676, 481), "ПОДСВЕТ\nШКАЛ", 1.7)
knob("lt_pnp", *at(604, 551), "ПОДСВЕТ ПНП: light in the course dial", .5, 7, "black", None, None); TG(*at(604, 533), "ПОДСВЕТ ПНП", 1.6)
rotary("kds", *at(668, 566), "ЗАДАТЧИК КДС: how many flares leave with one press", ["0", "1", "2", "4", "ЗАЛП"], 1, degs=[-100, -55, 0, 50, 100], r=9, look="pointer", size=1.9, rl=14.5); TG(*at(668, 537), "ЗАДАТЧИК КДС", 1.7)
item("ringbut", "flare", *at(604, 612), "FLARES (АСО): throws them now", w=9, h=9, r=8.5); TG(*at(604, 588), "АСО ОТСТРЕЛ", 1.7)
toggle("cm_prog", *at(668, 616), "FLARES by themselves (АВТ) when a missile comes, or only when you press (РУЧН)", ["АВТ", "РУЧН"], 1, side=True, hide=True); TG(*at(643, 616), "АВТ", 1.7); TG(*at(694, 616), "РУЧН", 1.7)

# true speed, cabin, voltmeter; engine speed, gas temperature, fuel
front("m_right", 718, 330, 946, 650, "Engine and fuel", light="INST")
dial("tas", *at(779, 400), 38, "TRUE SPEED, km/h x100 (broad needle), and MACH number x10 (thin needle)", ((0, 0), (30, 345)), {k: str(k) for k in range(2, 29, 2)}, 1, 2, ("M", "Vист"), length=.72); item("needle", "mach", *at(779, 400), "MACH number x10", r=38, length=.86, look="small", cal=((0, 0), (30, 345)), drive="mach10", up=-1.2)
RP = ((0, 0), (20, 66), (40, 132), (60, 198), (80, 264), (110, 358))
dial("rpm1", *at(888, 400), 38, "ОБОРОТЫ: engine speed, per cent of full", RP, {20: "20", 40: "40", 60: "60", 80: "80", 100: "100"}, 2, 10, ("ОБОРОТЫ", "%"), arcs=((103, 109, R_ARC),))
dial("cab_h", *at(757, 497), 38, "УВПД: height of the cockpit's air in kilometres, and in the small window its pressure over the outside", ((0, 0), (20, 340)), {k: str(k) for k in range(0, 20, 2)}, .5, 2, ("Нкаб КМ",), length=.8)
item("needle", "cab_p", *at(757, 514), "CABIN pressure over the outside, kg/cm²", r=12, length=.9, look="white", cal=((0, -110), (.6, 110)), drive="cab_p", up=-1.2)
EG = ((200, -135), (1000, 118))
text(*at(886, 451), "T4=775 МАКС", 2.0, "plate")
dial("egt1", *at(886, 486), 29, "T4: temperature of the engine's gas, C x100. 775 at most, 400 at idle", EG, {200: "2", 400: "4", 600: "6", 800: "8", 1000: "10"}, 50, 100, ("x100°C",), arcs=((775, 1000, R_ARC),))
FU = ((0, -135), (7, 135))
dial("fuel", *at(852, 570), 35, "FUEL inside, tonnes", FU, {k: str(k) for k in range(8)}, .2, 1, ("ТОПЛ", "x1000 КГ"), arcs=((0, .8, R_ARC),))
item("fuelcap", "fuel_cap", *at(852, 570), "Fuel gauge", r=8.5)
rotary("fu_sel", *at(905, 610), "FUEL GAUGE: all tanks (М), or one after the other", ["М", "Н", "КР", "МТ"], 0, degs=[-60, -20, 20, 60], r=7, look="black", hide=True); text(*at(905, 594), "М Н КР МТ", 1.8)
nut("fu_test", *at(808, 612), "FUEL GAUGE: hold it, the needle goes to 0", 6, (40, 40, 42))
dial("volt", *at(735, 573), 17, "VOLTMETER, volts x10", ((0, -120), (30, 120)), {0: "0", 10: "1", 20: "2", 30: "3"}, 1, 10, ("Vx10",), arcs=((24, 29, G_ARC),))
for _x, _y in ((784, 577), (735, 618)):
    louvre(*at(_x, _y), 26, 32)
lamp("BC_NOTE", *at(784, 634), 24, 6, "Д=0", (1, 1, .9), "You are over the waypoint", 2.6)
nut("fu_reset", *at(935, 640), "ЗАПРАВКА: for the ground crew, sets the gauge after refuelling", 5, (40, 40, 42))

# the head-up display's box and the television screen stand out of the panel
HUDB = Face(MAIN.at(0, -290, .070), 0, LEAN)
HUDB.board("hudset", -128, 0, 212, 146, "Sight (АСП-17)", .004, BLK, "PANEL", res=3.4)
fill(28, 26, 40, 44, (20, 21, 22)); line((13, 9), (13, 50), (43, 50), (43, 9), (13, 9), w=.5)
for _k in range(6):
    text(20, 13 + 5 * _k, str((-25, -26, -27, -28, -29, -30)[_k]), 1.7); text(36, 13 + 5 * _k, "%.1f" % (1.4 + .1 * _k), 1.7)
line((28, 10), (28, 41), w=.4); text(20, 46, "Б М", 1.9); text(36, 46, "Д КМ", 1.9)
mark("asp_b", 25, 26, 14, "Б: how wide the target's wings are, metres", ((0, 12), (1, -12)), -1, 3.4); mark("asp_d", 31, 26, 14, "Д НАЧ: the distance to open fire at", ((0, 12), (1, -12)), 1, 3.4)
fill(130, 30, 122, 40, (6, 6, 7))
line((5, 58), (207, 58), w=.4)
text(24, 64, "НИЗ   ВЕРХ", 2.2); knob("asp_vert", 24, 90, "ВЕРТ: moves the sight's cross up or down", .5, 13, "black", None, None); text(43, 88, "В\nЕ\nР\nТ", 2.0)
text(66, 64, "ГОДЕН", 2.2); item("bigbut", "asp_test", 66, 88, "КОНТРОЛЬ: hold it, the sight shows its test picture. ГОДЕН lights when it is good", w=11, h=11); text(66, 108, "КОНТРОЛЬ", 2.2); dot("ASP_OK", 82, 66, 2.6, GRN, "ГОДЕН: the sight is good")
text(116, 63, "ПОД НАПРЯЖЕНИЕМ", 2.0); text(116, 68, "НЕ ОТКРЫВАТЬ", 2.0); louvre(116, 100, 50, 54)
text(158, 64, "ЛАМПА", 2.2); toggle("asp_lamp", 156, 84, "ЛАМПА / РЕЗЕРВ: the sight's lamp, or its spare one", ["ЛАМПА", "РЕЗЕРВ"], 0, hide=True); text(156, 101, "РЕЗЕРВ", 2.2)
text(188, 64, "ЛЕВО  ПРАВО", 2.2); knob("asp_hor", 190, 90, "ГОРИЗ: moves the sight's cross to the side", .5, 13, "black", None, None); text(172, 90, "Г\nО\nР\nИ\nЗ", 1.9)
rotary("hud_mode", 34, 128, "SIGHT: with the computer (АВТ), with the gyro alone (ГИРО), or the fixed cross (НЕПОДВ)", ["АВТ", "ГИРО", "НЕПОДВ"], 0, degs=[-60, 0, 60], r=8, look="pointer", hide=True); text(14, 122, "АВТ", 1.8); text(34, 114, "ГИРО", 1.8); text(58, 122, "НЕПОДВ", 1.8)
rotary("hud_base", 176, 130, "БАЗА: the wings of the target, small, middle or large", ["М", "С", "Б"], 1, degs=[-50, 0, 50], r=7, look="pointer", size=1.9, rl=11.5)
HUDB.board("hudchk", 86, 40, 34, 106, "Sight, brightness", .016, (28, 29, 30), "PANEL")
text(17, 9, "ЯРК", 2.6); knob("hud_brt", 17, 30, "ЯРК: brightness of the sight", 0, 11.5, "black", None, None); toggle("hud_lamp", 17, 74, "ЛАМПА / РЕЗЕРВ: the fixed cross's lamp, or its spare one", ["ЛАМПА", "РЕЗЕРВ"], 0, hide=True); text(17, 56, "ЛАМПА", 2.1); text(17, 92, "РЕЗЕРВ", 2.1)
TV = Face(D(4.055, 1.052, .170), -16, 12)
TV.board("tv", 0, 0, 158, 134, "Television screen (ИТ-23)", .012, (24, 25, 26), "PANEL", res=2.0, shape=[(8, 0), (150, 10), (158, 18), (158, 126), (150, 134), (8, 134), (0, 126), (0, 8)])
screen("tv_scr", 73, 70, 116, 94, "TELEVISION SCREEN (ИТ-23): what the cameras are pointed at", reg(0, 0, 480, 390)); cur()["items"][-1]["r"] = 6
knob("tv_brt", 145, 100, "ЯРК: brightness of the television screen", .8, 5.5, "black", None, None); text(145, 90, "ЯРК", 2.0); knob("tv_con", 145, 72, "КОНТР: contrast of the television screen", .6, 5.5, "black", None, None); text(145, 62, "КОНТР", 1.8)
toggle("tv_pwr", 145, 34, "ИТ-23: the television screen on or off", ["ВКЛ", "ОТКЛ"], 1, hide=True); text(145, 21, "ВКЛ", 1.9)

# --- LEFT OF THE PANEL -----------------------------------------------------------------------------------------------------
LP = Face(MAIN.at(-290, -V(180)), 68, 8)
# its right edge lies along the main panel's left one from top to bottom; merely turned and leant it ran in behind it, and
# took the undercarriage lever and its lamps along
LP.u = MAIN.u; LP.r = LP.r - LP.u * (LP.r @ LP.u); LP.r /= np.linalg.norm(LP.r); LP.n = np.cross(LP.r, LP.u)
LP.o = MAIN.at(-291, -V(180) + 14) - LP.r * .160
LP.board("lp", 0, 0, 158, 378, "Left panel", .003, light="PANEL", shape=[(158, 28), (124, 24), (104, 31), (85, 58), (74, 98), (69, 157), (38, 157), (0, 222), (0, 378), (158, 378)])
toggle("wings", 118, 62, "КРЫЛО: wings forward (30°) or swept back (63°). The aircraft's automatics move them, slow forward and fast back", ["30°", "ОТКЛ", "63°"], 1, hide=True, tip="wide"); TG(118, 33, "КРЫЛО", 2.4); TG(99, 48, "30°", 2.0); TG(138, 62, "ОТКЛ", 1.8); TG(96, 76, "63°", 2.0)
toggle("sau_mode", 82, 122, "САУ: the whole autopilot, or without its roll or pitch part", ["ОТКЛ КРЕНА", "САУ", "ОТКЛ ТАНГАЖА"], 1, hide=True); TG(84, 104, "ОТКЛ\nКРЕНА", 1.7); TG(103, 122, "САУ", 2.0); TG(84, 141, "ОТКЛ\nТАНГАЖА", 1.6)
glass("SAU_ON", 134, 122, GRN, "ВКЛЮЧ САУ: the autopilot is on"); TG(134, 106, "ВКЛЮЧ САУ", 1.8)
LP.board("sau", 26, 158, 128, 78, "Automatic flight control (САУ-22)", .008, light="PANEL", shape=[(16, 0), (128, 0), (128, 78), (0, 78), (0, 24)])
SAUS = [("af_kv", 24, 32, "КВ", "HEIGHT HOLD (КВ)"), ("af_route", 62, 14, "МАРШРУТ", "ROUTE: flies along the waypoints"), ("af_rv", 102, 14, "РВ", "LOW FLYING by the radar altimeter"), ("af_man", 106, 46, "МАНЕВР", "MANOEUVRE"), ("af_damp", 24, 60, "ДЕМПФ", "DAMPER: steadies the aircraft. On for the whole flight"), ("af_land", 66, 62, "ПОСАДКА", "APPROACH: follows the landing beam")]
for _i, _u, _v, _s, _n in SAUS:
    lampbut(_i, _u, _v, GRN, _n, 5.6); TG(_u, _v + 9.5, _s, 1.7)
nut("af_off", 45, 38, "СБР: switches the autopilot's modes off", 6.5, (40, 40, 42)); TG(45, 29, "СБР", 1.6); nut("af_level", 64, 38, "РЕЖ: ПРИВЕДЕНИЕ, brings the aircraft level", 6.5); TG(64, 29, "РЕЖ", 1.6); knob("af_set", 84, 38, "САУ: the height it holds, a little more or less", .5, 5.5, "black", None, None)
LP.board("keys", 6, 240, 94, 88, "Navigation modes", .008, light="PANEL", shape=[(14, 0), (80, 0), (94, 12), (94, 76), (80, 88), (14, 88), (0, 76), (0, 12)])
frame_line((15, 2), (79, 2), (92, 13), (92, 75), (79, 86), (15, 86), (2, 75), (2, 13), (15, 2), w=.6)
for _i, _u, _v, _s, _n in (("nv_nav", 40, 13, "НАВИГ", "НАВИГ: the computer leads along the waypoints"), ("nv_at", 68, 13, "АТ", "АТ: attack from a dive"), ("nv_l", 18, 33, "ЗАХОД\nЛЕВ", "ЗАХОД ЛЕВ: comes round to the left for another run"), ("nv_c", 46, 33, "КООРД\nЦ", "КООРД Ц: takes the target's place down"), ("nv_r", 74, 33, "ЗАХОД\nПРАВ", "ЗАХОД ПРАВ: comes round to the right for another run")):
    button(_i, _u, _v, _n, 22, 14, _s, _i.upper(), "square", (30, 84, 62), glow=GRN)
rotary("pre_mode", 24, 64, "БРР / φ0 / ЦВМ / РУЧН: who works the drop out", ["БРР", "φ0", "ЦВМ", "РУЧН"], 2, degs=[-90, -35, 25, 80], r=8, look="pointer", hide=True)
for _u, _v, _s in ((8, 64, "БРР"), (15, 50, "φ0"), (31, 50, "ЦВМ"), (40, 62, "РУЧ")):
    text(_u, _v, _s, 1.6, "plate")
rotary("nav_mode", 68, 64, "MODE: navigation, bombs, guns and rockets, or a target in the air", ["НАВ", "КБР-Ц", "КБР-ВТ", "Г-ВТ", "П.ПД.Ц", "ГИПВ", "ВОЗД.Ц"], 0, degs=[-120, -85, -50, -15, 25, 60, 100], r=8, look="pointer", hide=True)
for _u, _v, _s in ((52, 72, "НАВ"), (50, 64, "КБР-Ц"), (52, 56, "КБР-ВТ"), (64, 49, "Г-ВТ"), (78, 49, "П.ПД.Ц"), (84, 57, "ГИПВ"), (84, 66, "ВОЗД.Ц")):
    text(_u, _v, _s, 1.4, "plate")
LP.board("gearp", 104, 240, 52, 90, "Landing gear, landing lights", .007, light="PANEL")
toggle("ldg_lts", 13, 26, "ФАРЫ: landing light, taxi light, or in", ["ПОСАД", "РУЛЕЖ", "УБРАНЫ"], 2, hide=True, tip="wide"); TG(14, 6, "ФАРЫ ПОСАД", 1.6); TG(13, 47, "УБРАНЫ", 1.6); TG(5.5, 26, "РУЛ", 1.3)
item("lever", "gear", 36, 46, "LANDING GEAR lever: up or down. It stays down with weight on the wheels", look="gear29", pos=["UP", "DN"], start=1, swing=(26, -26)); TG(38, 10, "УБРАНО", 1.8); TG(38, 82, "ВЫПУЩЕНО", 1.8); text(47, 46, "Ш\nА\nС\nС\nИ", 2.0)
LP.board("wheel", 6, 332, 76, 42, "Nose wheel", .006, light="PANEL", shape=[(8, 0), (68, 0), (76, 8), (76, 42), (0, 42), (0, 8)])
toggle("nws", 56, 24, "УПР КОЛЕСОМ: the nose wheel turns with your steering", ["ВКЛ", "ОТКЛ"], 0, hide=True, tip="white"); TG(26, 12, "УПР КОЛЕСОМ", 2.0); toggle("pbrake", 22, 28, "СТОЯНОЧНЫЙ ТОРМОЗ: holds the aircraft while the engine starts. ОТКЛ before you taxi", ["ВКЛ", "ОТКЛ"], 0, side=True, hide=True, tip="red"); TG(8, 36, "ВКЛ", 1.5); TG(37, 36, "ОТКЛ", 1.5)
LP.board("i_gear", 88, 332, 66, 44, "Gear, flaps and brakes", .012, (16, 17, 18), "", shape=[(12, 0), (54, 0), (66, 10), (66, 34), (54, 44), (12, 44), (0, 34), (0, 10)])
_pl = [(6, 24), (18, 20), (26, 16), (29, 7), (37, 7), (40, 16), (48, 20), (60, 24)]
frame_line(*_pl, w=.7); frame_line((22, 24), (22, 28), (44, 28), (44, 24), w=.6)
for _i, _x, _y, _w, _h, _c, _n in (("G_NOSE", 33, 32.5, 4.5, 7, GRN, "NOSE wheel is down and locked"), ("G_LEFT", 23, 36, 4.5, 7, GRN, "LEFT wheel is down and locked"), ("G_RIGHT", 43, 36, 4.5, 7, GRN, "RIGHT wheel is down and locked"),
                               ("FLAP_TO", 10, 28.5, 11, 2.6, GRN, "FLAPS for take-off"), ("FLAP_TO2", 56, 28.5, 11, 2.6, GRN, "FLAPS for take-off"), ("FLAP_LD", 11, 32.5, 11, 2.6, GRN, "FLAPS for landing"), ("FLAP_LD2", 55, 32.5, 11, 2.6, GRN, "FLAPS for landing"),
                               ("SLAT_L", 12, 16.5, 10, 2.4, GRN, "SLATS out, left"), ("SLAT_R", 54, 16.5, 10, 2.4, GRN, "SLATS out, right"), ("BRK_UP", 20, 40.5, 8, 2.6, AMB, "SPEED BRAKES are out"), ("BRK_DN", 46, 40.5, 8, 2.6, AMB, "SPEED BRAKES are out"), ("GEAR_RED", 33, 18, 6, 6, RED_, "PUT THE GEAR DOWN")):
    lamp(_i, _x, _y, _w, _h, None, _c, _n); cur()["items"][-1]["bare"] = True

# --- RIGHT OF THE PANEL: threats, pressures, signal lamps ---------------------------------------------------------------------
RP_ = Face(MAIN.at(267, -V(362)), -42, 10)
RP_.board("rp", 0, 0, 122, 226, "Threats and pressures", .003, light="PANEL", shape=[(0, 0), (84, 0), (108, 16), (122, 40), (122, 226), (0, 226)])
_nine = [("L_MAX", "МАКС\nПЕРЕГР", RED_, "LOAD: too many g"), ("L_FORS", "ФОРСАЖ", GRN, "AFTERBURNER burns"), ("L_ST", "СТАРТЕР", GRN, "The turbine starter turns the engine"), ("L_NAV", "НАВИГ\nГОТОВ", GRN, "PLATFORM is ready"), ("L_RV", "РВ", GRN, "RADAR ALTIMETER works"), ("L_KUN", "СКОР\nШАССИ", GRN, "Below 550 km/h: gear and flaps may go down"),
         ("L_FLT", "ТРИМ\nНЕЙТР", GRN, "The trims stand in the middle"), ("L_KKR", "ККР\nГОТОВ", GRN, "CAMERA POD is ready"), ("L_FIL", "ПЛЕНКА", GRN, "There is film left")]
for _k, (_i, _s, _c, _n) in enumerate(_nine):
    lamp(_i, 20 + 29 * (_k % 3), 11 + 12.5 * (_k // 3), 25, 9, _s, _c, _n, 3.0); cur()["items"][-1]["bg"] = (44, 46, 46)


def spo():
    """The SPO-15's face: the aircraft in the middle, a yellow lamp for the bearing, a ring for how strongly it is heard."""
    RP_.board("spo", 18, 46, 84, 90, "SPO-15 threat warning", .014, base=(24, 22, 20), light="")
    G = lambda x, y: (2 + x * .134, 2 + y * .1165)                     # noqa: E731  the picture of its face, 595 x 750
    body = [(303, 90), (313, 60), (323, 90), (328, 180), (372, 270), (372, 294), (332, 296), (345, 340), (338, 382), (322, 352), (304, 352), (288, 382), (281, 340), (294, 296), (254, 294), (254, 270), (298, 180), (303, 90)]
    line(*[G(x - 9, y) for x, y in body], w=.7)
    lights = [(10, 243, 62, 258, 107), (30, 172, 95, 201, 132), (50, 114, 148, 156, 174), (90, 80, 215, 128, 229)]
    for deg, x, y, gx, gy in lights:
        for sd, w in ((-1, "left"), (1, "right")):
            f = lambda a: a if sd < 0 else 598 - a                      # noqa: E731
            dot(f"SPO_{'LR'[sd > 0]}{deg}", *G(f(x), y), 3.8, (1, .62, .10), f"Main threat: {deg} degrees off the nose to the {w}", str(deg)); dot(f"SPG_{'LR'[sd > 0]}{deg}", *G(f(gx), gy), 1.7, GRN, f"Another radar {deg} degrees to the {w}")
    for sd, w in ((-1, "left"), (1, "right")):
        f = lambda a: a if sd < 0 else 598 - a                          # noqa: E731
        dot(f"SPO_{'LR'[sd > 0]}180", *G(f(174), 450), 3.8, (1, .62, .10), f"Main threat: behind you, to the {w}", "◄" if sd < 0 else "►"); dot(f"SPG_{'LR'[sd > 0]}180", *G(f(200), 409), 1.7, GRN, f"Another radar behind you, to the {w}")
    dot("SPO_LOCK", *G(299, 268), 9.8, (1, .10, .06), "LOCK: a radar follows you. Blinking: a missile is guided at you", bg="under"); dot("SPO_UP", *G(299, 232), 3.1, (1, .62, .10), "It is above you", "В"); dot("SPO_DN", *G(299, 278), 3.1, (1, .62, .10), "It is below you", "Н")
    for q in range(15):                                                   # the ring: more of it, the stronger
        a = math.radians(-142 + 284 * q / 14); lamp(f"SPP_{q + 1}", *(G(299 + math.sin(a) * 136, 276 - math.cos(a) * 136)), 3.2, 2.2, None, (1, .55, .08), "How strongly the main threat is heard"); cur()["items"][-1]["bare"] = True
    for q, (c, n) in enumerate((("П", "an airborne radar (a fighter)"), ("З", "a long range missile battery"), ("Х", "a medium range one (Hawk)"), ("Н", "a low level one (Roland)"), ("F", "an anti-aircraft gun (Gepard)"), ("С", "a search radar"))):
        u, v = G(128 + 70 * q, 530); lamp("SPT_" + "ABCDEF"[q], u, v, 6.6, 3.4, None, (1, .62, .10), "Kind of the main threat: " + n); cur()["items"][-1]["bare"] = True; text(u, v + 5, c, 2.6, (70, 170, 110))
    dot("SPO_ON", *G(300, 26), 1.4, (1, .62, .10), "The warner is ready")
    toggle("spo_test", *G(310, 674), "SPO-15: hold КОНТР, every lamp must light", ["КОНТР", "РАБ"], 1, spring=(0,), hide=True); text(*G(310, 604), "КОНТР", 2.1); knob("spo_brt", *G(455, 676), "SPO-15: brightness by night", .8, 4.8, "grey", None, None); text(*G(455, 604), "НОЧЬ", 2.1)
    button("spo_mute", *G(150, 664), "SPO-15: tone on or off", 6, 6, None, "SPO_MUTE", "round", (60, 44, 24), latch=True); text(*G(150, 604), "ЗВУК", 2.1)


spo()
RP_.board("press", 4, 144, 86, 80, "Pressures", .008, light="PANEL")
text(43, 5, "ДАВЛЕНИЕ", 2.0, "plate"); TG(22, 12, "ГИДРО", 1.8); TG(62, 12, "ТОРМОЗ", 1.8); text(12, 18, "1", 2.4); text(31, 18, "2", 2.4); text(52, 18, "ЛЕВ", 1.7); text(72, 18, "ПРАВ", 1.7)
for _x in (12, 31, 52, 72):
    fill(_x, 45, 14, 48, (20, 21, 22)); fill(_x - 5, 45, 1.6, 42, (180, 60, 50)); fill(_x - 5, 38, 1.6, 20, G_ARC)
    for _t in range(5):
        text(_x + 3.6, 64 - _t * 9.6, str((0, 60, 120, 180, 240)[_t] if _x < 40 else (0, 4, 8, 12, 16)[_t]), 1.7, (232, 232, 224))
for _i, _x, _n, _m in (("hyd_g", 12, "HYDRAULIC PRESSURE 1, power system: wings, gear, flaps, brakes, half of the controls", 240), ("hyd_b", 31, "HYDRAULIC PRESSURE 2, booster system: only the controls", 240), ("brk_l", 52, "WHEEL BRAKES, pressure left, kg/cm²", 16), ("brk_r", 72, "WHEEL BRAKES, pressure right, kg/cm²", 16)):
    mark(_i, _x - 2.4, 45, 19, _n, ((0, 19), (_m, -19.4)), 1, 4)
text(22, 75, "ОСН  АВАР", 1.7)
RP_.board("rbut", 92, 144, 28, 62, "Tests of the bottles", .006, light="PANEL")
nut("t_ball", 14, 18, "КОНТР БАЛЛОНА: shows the pressure in the compressed air bottles", 7); TG(14, 7, "КОНТР\nБАЛЛОНА", 1.6); nut("t_akk", 14, 49, "КОНТР ГИДРО АКК: shows the pressure in the hydraulic accumulators", 7); TG(14, 38, "КОНТР\nГИДРО АКК", 1.4)
TLP = Face(RP_.at(126, 74), -76, 8)
TLP.board("tlp", 0, 0, 100, 158, "Signal lamps", .008, (30, 31, 32), "", res=2.0)
RD, AM, WH = (1, .13, .06), (1, .70, .12), (1, .95, .72)
LAMPS = [[("FIRE_1", "ПОЖАР", "FIRE in the engine"), ("T4", "T4\nПРЕДЕЛ", "ENGINE TOO HOT: take power off"), ("OIL_1", "МАСЛО", "ENGINE: low oil pressure"), ("FUEL_LOW", "ОСТАЛ\n800 КГ", "FUEL LOW: 800 kg left"), ("PUMP", "НАСОС\nРАСХОД", "FUEL PUMPS are off"), ("HYD1", "ГИДРО 1", "HYDRAULIC PRESSURE 1 lost"), ("HYD2", "ГИДРО 2", "HYDRAULIC PRESSURE 2 lost"), ("GEN_DC", "ГЕНЕР =", "DIRECT CURRENT GENERATOR is not on line"), ("GEN_AC", "ГЕНЕР ~", "ALTERNATING CURRENT GENERATOR is not on line"), ("CAN", "ФОНАРЬ", "CANOPY is not locked")],
         [("AOA", "α КРИТ", "ANGLE OF ATTACK too high: ease off"), ("SPEED", "СКОР\nМАЛА", "SPEED too low"), ("HIGH_Q", "Vпр\nМАКС", "SPEED too high"), ("GEARW", "ШАССИ", "PUT THE GEAR DOWN"), ("ALT_LOW", "ОПАСН\nВЫСОТА", "BELOW the height set on the radar altimeter"), ("SAU", "ОТКАЗ\nСАУ", "AUTOPILOT has no power"), ("DAMP", "ДЕМПФ\nОТКЛ", "DAMPER is off: press ДЕМПФ"), ("OXY", "КИСЛО-\nРОД", "OXYGEN valve is shut"), ("CABIN", "РАЗГЕРМ\nКАБ", "COCKPIT has lost its pressure"), ("ICE", "ЛЕД", "ICE: switch the pitot heat on")],
         [("ARMED", "ГЛАВН\nВКЛ", "MASTER ARM is on"), ("R60", "Р-60", "MISSILE hears its target"), ("GUN", "ВПУ", "GUNS are ready"), ("WING30", "КРЫЛО\n30°", "WINGS are forward"), ("WING63", "КРЫЛО\n63°", "WINGS are right back"), ("PVD", "ОБОГР\nПВД", "PITOT HEAT is on"), ("RSBN", "РСБН", "The beacon is heard"), ("DISS", "ДИСС", "DOPPLER RADAR measures the speed over ground")]]
for _c, _col in enumerate(LAMPS):
    for _k, (_i, _s, _n) in enumerate(_col):
        lamp("T_" + _i, 19 + 31 * _c, 9.5 + 15.4 * (_k + (2 if _c == 2 else 0)), 27.5, 12, _s, WH if _c == 2 else RD, _n, 3.5); cur()["items"][-1]["bg"] = (70, 66, 52) if _c == 2 else (62, 26, 24)
TG(81, 9, "ТАБЛО", 2.4); nut("lamp_test", 81, 24, "КОНТР ЛАМП: hold it, every lamp must light", 7)

# --- PEDESTAL ----------------------------------------------------------------------------------------------------------------
PED = Face(D(4.062, .632), 0, 10)
PED.board("ped", -54, 0, 108, 66, "Brake pressure", .006, light="PANEL")
dial("brk_a", 30, 33, 24, "COMPRESSED AIR for the brakes and emergencies, kg/cm²", ((0, -130), (150, 130)), {0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, (), arcs=((110, 150, G_ARC),)); TG(82, 12, "ВОЗДУХ\nТОРМОЗОВ", 2.0)
knob("cab_temp", 82, 42, "ТЕМПЕРАТУРА КАБИНЫ: warmth of the cockpit", .5, 11, "bar", None, None)

# --- CONSOLES: they slope towards the pilot; boards run from fore to aft on the right, from aft to fore on the left --------------
CA, CB = 4.165, 4.84                                        # their fore and after ends
TOP, OUTER, SLOPE, DEEP = .612, .432, 65, 226
RC, LC = Face(D(CA, TOP, OUTER), -90, SLOPE), Face(D(CB, TOP, -OUTER), 90, SLOPE)
WY, WS, WL = .828, .3675, -16                               # the walls: their upper edge, and how they lean out below it
RW, LW = Face(D(CA, WY, WS), -90, WL), Face(D(CB, WY, -WS), 90, WL)
LONG = (CB - CA) * 1000


def L_(u, w):
    """On the left: the board's corner for its fore edge u millimetres aft of the console's fore end."""
    return LONG - u - w


# right console, fore: the jammer's panel, the anti-radar missiles' one
RC.board("pomp", 4, 4, 140, 100, "Jammer (ПОМЕХА)", .006, shape=[(10, 0), (130, 0), (140, 10), (140, 90), (130, 100), (10, 100), (0, 90), (0, 10)])
TG(34, 7, "ПОМЕХА", 2.6); toggle("pm_dir", 24, 30, "ПОМЕХА: ahead or behind", ["ВПЕРЕД", "НАЗАД"], 0, hide=True, tip="white"); TG(24, 16, "ВПЕРЕД", 1.6); TG(24, 45, "НАЗАД", 1.6)
toggle("pm_tx", 52, 30, "ПОМЕХА: sends or listens. The jammer pod is not carried, the camera pod hangs in its place", ["ПЕРЕДАЧА", "ПРИЕМ"], 1, hide=True, tip="white"); TG(52, 16, "ПЕРЕДАЧА", 1.6); TG(52, 45, "ПРИЕМ", 1.6)
glass("PM_HEARD", 112, 14, RED_, "ОБЛУЧЕН: a radar follows you"); TG(88, 14, "ОБЛУЧЕН", 1.8); nut("pm_test", 82, 34, "КОНТР: tests the jammer's lamps", 7); TG(82, 45, "КОНТР", 1.6)
rotary("pm_prog", 34, 72, "ПРОГРАММА: the jammer's programme", ["1", "2", "3", "4"], 0, -60, 40, 9, "pointer", size=2.2); TG(34, 93, "ПРОГРАММА", 1.7)
for _k, (_i, _s) in enumerate((("PM_HI", "ВЫСОК"), ("PM_1", "ПРОГР 1"), ("PM_2", "ПРОГР 2"))):
    glass(_i, 76 + 25 * _k, 68, GRN, "ПОМЕХА: " + _s, 4.6); TG(76 + 25 * _k, 81, _s, 1.5)
RC.board("stn", 4, 108, 140, 114, "Missile guidance station (СТАНЦИЯ)", .009, BLK, shape=[(10, 0), (130, 0), (140, 10), (140, 104), (130, 114), (10, 114), (0, 104), (0, 10)])
toggle("st_pwr", 22, 30, "СТАНЦИЯ: guidance for missiles against radars (none carried)", ["ВКЛ", "ОТКЛ"], 1, hide=True); text(22, 14, "СТАНЦИЯ", 1.9); toggle("st_auto", 52, 30, "АВТОНОМ: the missile alone", ["АВТ", "ОТКЛ"], 1, hide=True); text(52, 14, "АВТОНОМ", 1.9); toggle("st_obz", 80, 30, "ОБЗОР: search", ["ВКЛ", "ОТКЛ"], 1, hide=True); text(80, 14, "ОБЗОР", 1.9)
rotary("st_band", 112, 34, "ДИАПАЗОН: which band it listens to", ["I", "II", "III"], 0, -45, 45, 9.5, "black", size=2.4); text(112, 11, "ДИАПАЗОН", 1.9)
rotary("st_rng", 42, 82, "ВЫСОТА: how high above the target", ["П", "30", "16", "8", "1.5"], 2, -110, 45, 12, "pointer", size=2.3, rl=18); text(42, 107, "ВЫСОТА", 2.0)
knob("st_snd", 90, 84, "ЗВУК: loudness of the station", .4, 8, "black", None, None); text(90, 70, "ЗВУК", 1.9); glass("ST_FAIL", 118, 78, RED_, "ОТКАЗ БЛОКА: the station has a fault, or no power", 4.2); text(118, 90, "ОТКАЗ\nБЛОКА", 1.7)
# navigation: corrections, keys, channels, radio compass
RC.board("korr", 150, 4, 138, 72, "Corrections", .005); TG(34, 9, "КОРРЕКЦ", 2.2); TG(20, 20, "РСБН", 1.7); TG(48, 20, "РСДН", 1.7); glass("K_RSBN", 20, 34, GRN, "КОРРЕКЦИЯ РСБН: the beacon corrects the platform"); glass("K_RSDN", 48, 34, GRN, "КОРРЕКЦИЯ РСДН: the long range beacons correct it")
toggle("mpp", 78, 34, "МПП: marker beacon receiver, on the route or near the field", ["МАРШР", "ПОСАД"], 0, hide=True, tip="white"); TG(78, 18, "МПП", 2.0); toggle("ins_op", 112, 34, "ИКВ, the platform: ПОДГОТ gets it ready, РАБОТА lets it work", ["РАБОТА", "ПОДГОТ"], 1, hide=True, tip="white"); TG(112, 18, "РАБОТА", 1.8); TG(112, 50, "ПОДГОТ", 1.8); TG(112, 9, "ИКВ", 2.0)
TG(40, 62, "НАВИГАЦИОННАЯ СИСТЕМА ПрНК-54", 1.6)
RC.board("nkeys", 150, 80, 138, 142, "Navigation keys", .009, light="CONSOLE", shape=[(14, 0), (124, 0), (138, 14), (138, 128), (124, 142), (14, 142), (0, 128), (0, 14)])
frame_line((15, 3), (123, 3), (135, 15), (135, 127), (123, 139), (15, 139), (3, 127), (3, 15), (15, 3), w=.7)
toggle("nk_prog", 26, 24, "ПРОГР / ОПЕР: waypoints written before the flight, or set now", ["ПРОГР", "ОПЕР"], 0, hide=True); TG(26, 9.5, "ПРОГР", 1.7); TG(26, 38, "ОПЕР", 1.7); toggle("nk_dir", 62, 24, "КУРС: straight in, or the other way", ["ПРЯМ", "ОБР"], 0, hide=True); TG(62, 9.5, "ПРЯМ", 1.7); TG(62, 38, "ОБР", 1.7)
toggle("nk_corr", 100, 24, "КУРС: who corrects it", ["РСБН", "ВИЗ"], 0, hide=True); TG(100, 9.5, "РСБН", 1.7); TG(100, 38, "ВИЗ", 1.7)
for _k in range(6):
    button("wp_%d" % (_k + 1), 22 + 23.5 * (_k % 4), 57 + 24 * (_k // 4), f"ППМ {_k + 1}: waypoint {_k + 1}", 18, 18, f"{_k + 1}\nППМ", "WP_%d" % (_k + 1), "square", (52, 58, 56), glow=GRN)
for _k in range(4):
    button("ar_%d" % (_k + 1), 69 + 23.5 * (_k % 2) if _k < 2 else 22 + 23.5 * (_k - 2), 81 if _k < 2 else 105, f"АЭР {_k + 1}: airfield {_k + 1}", 18, 18, f"{_k + 1}\nАЭР", "AR_%d" % (_k + 1), "square", (52, 58, 56), glow=GRN)
button("nav_zero", 69, 105, "СБРОС: sets the distance flown to nought and wakes the computer up", 18, 18, "СБР", "NAV_ZERO", "square", (52, 58, 56), glow=AMB); button("viz", 92.5, 105, "ВИЗ КОРР: corrects the place by eye, over a known point", 18, 18, "ВИЗ\nКОРР", "NAV_VIZ", "square", (52, 58, 56), glow=GRN)
button("nav_ret", 116, 69, "ВОЗВРАТ: leads you back to the base", 18, 18, "ВОЗВР", "NAV_RET", "square", (52, 58, 56), glow=AMB); TG(69, 129, "ППМ   АЭРОДРОМЫ", 1.9)
RC.board("ark", 294, 4, 150, 94, "Radio compass (АРК)", .009, BLK, shape=[(10, 0), (140, 0), (150, 10), (150, 84), (140, 94), (10, 94), (0, 84), (0, 10)])
rotary("adf_ch", 104, 46, "КАНАЛЫ АРК: channel of the radio compass", [str(k) for k in range(1, 9)], 0, -120, 34, 12, "pointer", size=2.3, rl=18); text(104, 13, "КАНАЛЫ АРК", 2.1); knob("adf_vol", 24, 28, "ГРОМК: loudness of the radio compass", .5, 7.5, "black", None, None); text(24, 14, "ГРОМК", 1.9)
toggle("adf_tlf", 58, 28, "АРК: voice or morse", ["ТЛФ", "ТЛГ"], 0, size=1.9, gap=11); toggle("adf_ant", 58, 66, "АРК: finds the beacon (КОМП) or only listens (АНТ)", ["КОМП", "АНТ"], 0, size=1.9, gap=11); nut("adf_loop", 24, 66, "КОНТР: turns its aerial, the needle must swing away and come back", 7, (170, 60, 54)); text(24, 78, "КОНТР", 1.9)
RC.board("rsbn", 294, 102, 150, 120, "Beacon and landing channels", .009, BLK, shape=[(12, 0), (138, 0), (150, 12), (150, 108), (138, 120), (12, 120), (0, 108), (0, 12)])
text(46, 9, "НАВИГАЦИЯ", 2.2); text(112, 9, "ПОСАДКА", 2.2); window("nav_ch", 46, 26, (3, 2, 1, 0), "nav_ch", 5, 7.4); window("ldg_ch", 112, 26, (1, 0), "ldg_ch", 5, 7.4)
rotary("nav_chk", 46, 58, "НАВИГАЦИЯ: channel of the navigation beacon", [str(k + 1) for k in range(16)], 2, -150, 20, 12, "round", hide=True); rotary("ldg_chk", 112, 58, "ПОСАДКА: channel of the landing beacon", [str(k + 1) for k in range(16)], 0, -150, 20, 10, "black", hide=True)
toggle("rs_mode", 22, 94, "ЦВМ / РУЧ: channels by the computer or by hand", ["ЦВМ", "РУЧ"], 0, size=1.9, gap=11); nut("ident", 60, 94, "ОПОЗН: identifies you on the controllers' radar", 7); text(60, 108, "ОПОЗН", 1.9); toggle("landing", 92, 94, "ПОСАДКА: steers you onto the runway", ["ПОСАД", "ОТКЛ"], 1, size=1.9, gap=11); toggle("kkm", 124, 94, "ККМ: landing course 0 to 179, or 180 to 359 degrees", ["0-179", "180-359"], 0, size=1.8, gap=11)
# right console, aft: the two blocks of switches under wire frames, lighting, seat pin
ELEC = [("pw_start", "ЗАПУСК", "ENGINE START: its automatics"), ("pw_pump", "НАСОСЫ\nТОПЛ", "FUEL PUMPS"), ("pw_eng", "ПРИБ\nДВИГ", "ENGINE GAUGES"), ("pw_inv", "ПРЕОБР", "CONVERTER: alternating current from the battery"), ("pw_gear", "ШАССИ", "GEAR and its lamps"), ("pw_flap", "ЗАКРЫЛ", "FLAPS"), ("pw_brk", "ТОРМОЗ\nЩИТКИ", "SPEED BRAKES"), ("pw_trim", "ТРИММ", "TRIMS")]
SYS2 = [("pw_warn", "ТАБЛО", "SIGNAL LAMPS"), ("pw_fire", "ПОЖ\nОБОР", "FIRE warning and extinguisher"), ("pw_aoa", "КАНАЛ\nα", "ANGLE OF ATTACK gauge"), ("pw_pit", "КАНАЛ\nТАНГ", "AUTOPILOT, pitch channel"), ("pw_rol", "КАНАЛ\nКРЕНА", "AUTOPILOT, roll channel"), ("pw_aso", "АСО", "FLARES"), ("pw_rec", "ТЕСТЕР", "FLIGHT RECORDER"), ("pw_lt", "СВЕТ", "LIGHTING")]
for _b, _name, _u0, _list, _fr in (("azs1", "Switches: engine, gear, flaps", 450, ELEC, "el_frame"), ("azs2", "Switches: warnings, autopilot", 562, SYS2, "sys_frame")):
    RC.board(_b, _u0, 4, 106, 124, _name, .005)
    for _k, (_i, _s, _n) in enumerate(_list):
        _u, _v = 15 + 25.4 * (_k % 4), 32 + 50 * (_k // 4)
        azs(_i, _u, _v, _n + ": power"); TG(_u, _v - 19, _s, 1.5)
    item("lever", _fr, 53, 112, "FRAME over the switches: down moves all eight to ON at once", look="frame", pos=["UP", "DOWN"], start=0, swing=(0, 46), w=98, h=100)
RC.board("light", 450, 134, 128, 88, "Lighting", .006)
TG(64, 7, "ПОДСВЕТ", 2.2)
for _i, _u, _v, _s, _n in (("lt_inst", 24, 32, "ПРИБОРЫ", "LIGHTING of the instruments"), ("lt_panel", 64, 32, "ПАНЕЛИ", "LIGHTING of the panels beside the instruments"), ("lt_con", 104, 32, "ПУЛЬТЫ", "LIGHTING of the consoles")):
    knob(_i, _u, _v, _n, 0, 9, "black", None, None); TG(_u, _v - 15, _s, 1.8)
knob("lt_warn", 24, 68, "ЯРКОСТЬ ЛАМП: brightness of the signal lamps", 1, 9, "bar", None, None); TG(24, 53, "ЯРК ЛАМП", 1.8); knob("lt_flood", 64, 68, "БЕЛЫЙ СВЕТ: flood light in the whole cockpit", 0, 9, "grey", None, None); TG(64, 53, "БЕЛЫЙ СВЕТ", 1.8)
toggle("nav_l", 104, 68, "АНО, the navigation lights: bright, off, or dim", ["100%", "ОТКЛ", "10%"], 1, hide=True, tip="white"); TG(104, 53, "АНО 100%", 1.7); TG(104, 83, "10%", 1.6)
RC.board("pin", 584, 134, 84, 88, "Seat", .005); item("pull", "seat_arm", 42, 46, "ЧЕКА КРЕСЛА: the ejection seat's pin. IN on the ground, OUT before take-off", look="pinflag", pos=["IN", "OUT"], start=0, travel=.022); TG(42, 14, "ЧЕКА КРЕСЛА", 2.2)

# right wall: the block of АЗС, navigation, checks, current
WALL = [("pw_seat1", "КРЕСЛО I", "SEAT cartridge I"), ("pw_seat2", "КРЕСЛО II", "SEAT cartridge II"), ("pw_kpp", "КПП", "ATTITUDE gyro"), ("pw_pnp", "ПНП", "COURSE dial"), ("pw_svs", "СВС", "AIR DATA computer"),
        ("pw_rsdn", "РСДН", "LONG RANGE BEACONS"), ("pw_rsbn", "РСБН", "NAVIGATION BEACON receiver"), ("pw_ark", "АРК", "RADIO COMPASS"), ("pw_ikv", "ИКВ", "PLATFORM"), ("pw_cvm", "ЦВМ", "COMPUTER"),
        ("pw_rs", "РАКЕТЫ", "MISSILES"), ("pw_kkr", "ККР", "CAMERA POD"), ("pw_uuap", "УУАП", "ANGLE OF ATTACK limiter"), ("pw_pom", "ПОМЕХА", "JAMMER"), ("pw_asp", "АСП", "SIGHT"),
        ("pw_sau", "САУ", "AUTOPILOT"), ("pw_so", "СО-69", "TRANSPONDER"), ("pw_sro", "СРО", "IFF: tells friends who you are"), ("pw_rv", "РВ", "RADAR ALTIMETER"), ("pw_rad", "Р-862", "RADIO")]
RW.board("azsw", 60, 6, 196, 158, "Switches of the systems", .005, res=3.0)
for _k, (_i, _s, _n) in enumerate(WALL):
    _u, _v = 20 + 39 * (_k % 5), 24 + 37 * (_k // 5)
    azs(_i, _u, _v, _n + ": power"); TG(_u, _v - 15.5, _s, 1.7)
item("lever", "wall_frame", 98, 151, "FRAME over the switches: down moves all twenty to ON at once", look="frame", pos=["UP", "DOWN"], start=0, swing=(0, 46), w=180, h=136)
RW.board("navw", 262, 6, 112, 158, "Navigation", .005); TG(56, 7, "Н А В И Г А Ц И Я", 2.4)
toggle("mk_em", 20, 40, "МК АВАР: magnetic compass alone, in an emergency (guarded)", ["МК", "РАБ"], 1, hide=True, tip="guard"); TG(20, 22, "МК АВАР", 1.8)
toggle("pnp_auto", 56, 40, "ПНП: course arrow by the computer, or by hand with the knob on the dial", ["АВТ", "РУЧ"], 0, hide=True, tip="white"); TG(56, 22, "ПНП АВТ", 1.8); TG(56, 57, "РУЧ", 1.7); toggle("gyro_src", 92, 40, "ГИРО: attitude from the computer or straight from the platform", ["ЦВМ", "ИКВ"], 0, hide=True, tip="white"); TG(92, 22, "ЦВМ", 1.8); TG(92, 57, "ИКВ", 1.7)
toggle("brg_src", 20, 90, "BEARING on the course dial: РСБН beacon or АРК radio compass", ["РСБН", "АРК"], 0, hide=True, tip="white"); TG(20, 73, "РСБН", 1.8); TG(20, 107, "АРК", 1.7); toggle("mk_gpk", 56, 90, "COURSE: magnetic (МК) or by the gyro (ГПК)", ["МК", "ГПК"], 0, hide=True, tip="white"); TG(56, 73, "МК", 1.8); TG(56, 107, "ГПК", 1.7)
toggle("rad_corr", 92, 90, "РАДИАЛЬН КОРРЕКЦ: the platform rights itself", ["ВКЛ", "ОТКЛ"], 0, hide=True, tip="white"); TG(92, 73, "РАДИАЛЬН\nКОРР", 1.6)
rotary("voice_m", 34, 134, "СПУ: what you hear, radio, beacons or both", ["РАД", "ОБА", "МАЯК"], 1, -60, 60, 8.5, "pointer", size=1.8); knob("spu_vol", 84, 136, "СПУ: loudness in your helmet", .6, 8, "black", None, None); TG(84, 122, "ГРОМК", 1.7)
RW.board("chk", 380, 6, 98, 158, "Checks", .005); TG(49, 7, "К О Н Т Р О Л Ь", 2.4)
toggle("diss", 26, 46, "ДИСС: the Doppler radar sends (guarded)", ["ИЗЛ", "ЭКВ"], 1, hide=True, tip="guard"); TG(26, 26, "ДИСС", 2.0); nut("t_svs", 72, 46, "СВС: hold it, the air data computer shows 1000 km/h", 8); TG(72, 26, "СВС", 2.0)
toggle("spo_on", 26, 96, "СПО: power of the threat warner", ["СПО", "ОТКЛ"], 1, hide=True, tip="white"); TG(26, 78, "СПО", 2.0); toggle("tacho", 72, 96, "ТЕСТЕР: the flight recorder's own switch", ["ВКЛ", "ОТКЛ"], 1, hide=True, tip="white"); TG(72, 78, "ТЕСТЕР", 1.9)
toggle("pitot", 26, 136, "ОБОГРЕВ ПВД И СТЕКЛА: heating of the pitot tubes and the windscreen", ON, 1, hide=True, tip="white"); TG(26, 119, "ОБОГРЕВ ПВД", 1.7); nut("t_kkr", 72, 136, "КОНТРОЛЬ ККР: tests the camera pod's lamps", 8); TG(72, 119, "ККР", 1.9)
RW.board("elec", 484, 6, 160, 158, "Electrical power", .006)
TG(80, 8, "Э Л Е К Т Р О П И Т А Н И Е", 2.0)
toggle("bat", 30, 48, "АККУМ / АЭРОДР: battery or ground supply, the first switch of every start", ON, 1, hide=True, tip="red"); TG(30, 28, "АККУМ\nАЭРОДР", 2.0)
toggle("gen_dc", 80, 48, "ГЕНЕРАТОР =: direct current", ON, 1, hide=True, tip="white"); TG(80, 28, "ГЕНЕР\nПОСТ", 2.0); toggle("gen_ac", 130, 48, "ГЕНЕРАТОР ~: alternating current", ON, 1, hide=True, tip="white"); TG(130, 28, "ГЕНЕР\nПЕРЕМ", 2.0)
cur()["dials"].append(dict(id="tempf", u=50, v=112, r=30, cal=((-20, -120), (60, 120)), labels={-20: "-20", 0: "0", 20: "20", 40: "40", 60: "60"}, minor=5, major=20, title=("°C",), arcs=(), ring=None)); item("needle", "cab_t", 50, 112, "WARMTH in the cockpit, C", r=30, length=.8, look="white", cal=((-20, -120), (60, 120)), drive="cab_t")
toggle("cab_heat", 122, 116, "ОБОГРЕВ КАБИНЫ: hot, by itself, or cold", ["ГОР", "АВТ", "ХОЛ"], 1, hide=True, tip="white"); TG(122, 98, "ГОРЯЧ", 1.8); TG(122, 136, "ХОЛОД", 1.8)
# under the right sill: throwing the canopy off, letting the pressure out, the card of radio stations
RS = Face(D(4.20, .886, .3385), -87.6, 0)
RS.board("sill_r", 0, 0, 250, 38, "Canopy jettison", .003, light="", res=1.6); item("pull", "can_jett", 200, 20, "СБРОС ФОНАРЯ: blows the canopy off (kept from working here)", look="redarm", pos=["IN", "OUT"], start=0, travel=.012)
RS2 = Face(D(4.47, .912, .3490), -89, 0)
RS2.board("sill_d", 0, 0, 96, 62, "Cockpit pressure", .003, light="", res=1.8); item("lever", "decomp", 22, 40, "РАЗГЕРМЕТИЗАЦИЯ ФОНАРЯ: lets the cockpit's pressure out", look="beigelev", pos=["SEALED", "OPEN"], start=0, swing=(0, 50)); text(48, 10, "РАЗГЕРМЕТИЗАЦИЯ\nФОНАРЯ", 2.2, "plate")
RS2.board("card", 106, 4, 190, 46, "Radio compass channels", .003, IVORY, "", res=2.4); text(16, 23, "КАНАЛЫ\nАРК", 2.4)
for _k in range(9):
    line((32 + 19 * _k, 3), (32 + 19 * _k, 43), w=.35)
    if _k < 8:
        text(41.5 + 19 * _k, 10, str(_k + 1), 2.6); text(41.5 + 19 * _k, 23, str((320, 410, 455, 512, 640, 725, 830, 905)[_k]), 2.2); text(41.5 + 19 * _k, 36, ("ДПРМ", "БПРМ", "Т", "К", "М", "П", "В", "Х")[_k], 1.8)
line((32, 16), (184, 16), w=.35); line((32, 30), (184, 30), w=.35)

# left console, fore: armament, stores, programme
LC.board("arm", L_(4, 158), 4, 158, 96, "Armament", .009, BLK, shape=[(8, 0), (150, 0), (158, 8), (158, 88), (150, 96), (8, 96), (0, 88), (0, 8)])
text(20, 8, "СБРОС", 2.2); nut("rel_b", 20, 24, "СБРОС БЛОКОВ: throws the rocket pods off (none carried)", 8, (196, 96, 80)); text(20, 36, "БЛОКОВ", 1.9); nut("rel_t", 20, 58, "СБРОС БАКОВ: throws the outside tanks off (blocked here, they are part of the aircraft)", 8, (196, 96, 80)); text(20, 71, "БАКОВ", 1.9)
line((37, 4), (37, 92), w=.5); toggle("fuse", 56, 26, "ВЗРЫВ / НЕВЗРЫВ: whether what is thrown off explodes (guarded)", ["ВЗРЫВ", "НЕВЗРЫВ"], 1, hide=True, tip="guard"); text(56, 9, "ВЗРЫВ", 1.9); text(56, 41, "НЕВЗРЫВ", 1.9)
toggle("att2", 90, 26, "АТАКА 2 ВИДА: gun and missiles in one run", ["ВКЛ", "ОТКЛ"], 1, hide=True); text(90, 9, "АТАКА\n2 ВИДА", 1.7)
for _k in range(9):
    _a = 108 + 5.2 * _k
    fill(_a, 24, 2.6, 34, (226, 226, 216))
fill(130, 7, 34, 6, (33, 34, 35)); text(130, 7, "ГЛАВ ВКЛ", 2.4); toggle("master_arm", 130, 26, "ГЛАВ ВКЛ, MASTER ARM: guns, missiles and cameras work only at ON", ["ГЛАВ", "ОТКЛ"], 1, hide=True, tip="wide")
toggle("em_rel", 56, 68, "АВАР СБРОС: throws everything off (guarded; nothing hangs there that falls)", ["СБРОС", "ОТКЛ"], 1, hide=True, tip="guard"); text(56, 52, "АВАР СБРОС", 1.8); toggle("em_fire", 92, 68, "АВАР ПУСК УР: fires the missiles without the computer's leave (guarded)", ["ПУСК", "ОТКЛ"], 1, hide=True, tip="guard"); text(92, 52, "АВАР ПУСК", 1.8); toggle("unguid", 130, 68, "НЕУПР: missiles leave without guidance (guarded)", ["НЕУПР", "ОТКЛ"], 1, hide=True, tip="guard"); text(130, 52, "НЕУПР", 1.8)
LC.board("vpu", L_(4, 158), 104, 158, 46, "Guns, stick stiffness", .005); TG(38, 9, "ПЕРЕЗАРЯДКА ВПУ", 2.1); nut("vpu_re", 38, 26, "ПЕРЕЗАРЯДКА ВПУ: loads the guns again after a jam", 9); toggle("vpu_sel", 84, 26, "ВПУ: both guns, or one", ["2", "1"], 0, size=2.4, gap=10); toggle("vpu_cut", 122, 26, "ОТСЕЧКА: short bursts, or as long as you press", ["ОТСЕЧКА", "ОТКЛ"], 1, size=1.8, gap=11)
LC.board("ccd", L_(4, 158), 154, 158, 68, "Outside loads: jettison lamps", .005); TG(48, 9, "РЕЗЕРВ ПИТАНИЯ", 1.8); toggle("em_pump", 26, 38, "АВАР НАСОС: emergency hydraulic pump, keeps the controls alive when the engine is out (guarded)", ON, 1, hide=True, tip="guard"); TG(26, 20, "АВАР НАСОС", 1.7)
toggle("em_gen", 70, 38, "РЕЗЕРВ: the converter runs off the battery (guarded)", ["ВКЛ", "АВТ"], 1, hide=True, tip="guard"); TG(70, 20, "ПРЕОБР РЕЗ", 1.7); item("lever", "alt_flap", 122, 38, "АВАР ЗАКРЫЛКИ: flaps down with compressed air (under the red cover)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78)); TG(122, 14, "АВАР ЗАКРЫЛ", 1.7)
LC.board("stores", L_(168, 146), 4, 146, 124, "What hangs where", .009, BLK, res=3.0)
_w = [(8, 40), (52, 22), (66, 20), (68, 10), (73, 5), (78, 10), (80, 20), (94, 22), (138, 40)]
line(*_w, w=.8); line((8, 40), (60, 34), w=.6); line((138, 40), (86, 34), w=.6); line((60, 34), (86, 34), w=.6)
for _k in range(8):
    _u = 14 + 16.8 * _k
    lamp("ST_%d" % (_k + 1), _u, 54, 11, 6, None, GRN if _k in (2, 5) else AMB, "PYLON %d: %s" % (_k + 1, {2: "R-60 missile, left", 5: "R-60 missile, right", 3: "camera pod KKR-1", 4: "camera pod KKR-1"}.get(_k, "nothing, or a fuel tank")))
    lamp("SU_%d" % (_k + 1), _u, 66, 11, 6, None, RED_, "PYLON %d: hung on, but not usable" % (_k + 1)); text(_u, 74, str(_k + 1), 2.2)
line((6, 80), (140, 80), w=.5)
for _k, (_i, _s, _g, _n) in enumerate((("ST_OUT", "ВНЕШН", GRN, "OUTER pylons chosen"), ("ST_PPU", "ППУ", GRN, "GUN PODS (none carried)"), ("ST_LEFT", "ОСТАТОК", AMB, "Something is left on the pylons"), ("ST_IN", "ВНУТР", GRN, "INNER pylons chosen"))):
    lamp(_i, 20 + 35 * _k, 90, 28, 8, _s, _g, _n, 3.2)
for _k, (_i, _s, _g, _n) in enumerate((("ST_WORK", "РАБОТА", GRN, "The weapon system works"), ("ST_RES", "РЕЗЕРВ", AMB, "The weapon system runs on its spare channel"), ("ST_VPU", "ВПУ", GRN, "GUNS: shells left"))):
    lamp(_i, 30 + 43 * _k, 106, 34, 9, _s, _g, _n, 3.8)
LC.board("prog", L_(168, 146), 132, 146, 90, "Weapon programme", .009, BLK)
rotary("wpn", 28, 34, "ОРУЖИЕ: R-60 missiles, the guns (ВПУ), or the cameras (АФА)", ["УР", "ВПУ", "АФА"], 1, -55, 55, 12, "pointer", size=2.4, rl=19); text(28, 7, "ОРУЖИЕ", 2.1)
toggle("in_out", 62, 26, "ВНЕШН / ВНУТР: which pylons", ["ВНЕШН", "ВНУТР"], 1, size=1.8, gap=11); toggle("air_gnd", 62, 66, "ВОЗДУХ / ЗЕМЛЯ: what the weapons are for", ["ВОЗД", "ЗЕМЛЯ"], 0, size=1.8, gap=11); toggle("ppu_brk", 88, 26, "ТОРМОЗ / ПРЕДОХР: bombs with a brake parachute", ["ТОРМОЗ", "ПРЕДОХР"], 1, size=1.6, gap=11)
rotary("wprog", 118, 44, "ПРОГРАММА: one, a salvo, or a string", ["0", "ФИКС", "ЗАЛП", "01", "02", "03", "04", "СЕР"], 0, degs=[-140, -100, -60, -20, 20, 60, 100, 140], r=11, look="pointer", size=1.7, rl=17.5); text(118, 15, "ПРОГР", 2.0)
toggle("lr", 24, 72, "ЛЕВ / ПРАВ: which missile first", ["ЛЕВ", "ПРАВ"], 0, side=True, size=1.8, gap=8); toggle("ser", 90, 66, "СЕРИЯ: short or long gaps", ["КОР", "ДЛИН"], 0, size=1.7, gap=11)
# flaps, radio, oxygen
LC.board("flapsp", L_(320, 112), 4, 112, 62, "Flaps", .007); TG(56, 8, "ЗАКРЫЛКИ", 2.8)
for _i, _u, _s, _c, _n in (("fl_dn", 20, "ПОСАДКА", (226, 204, 120), "FLAPS DOWN: for landing"), ("fl_to", 56, "ВЗЛЕТ", (170, 206, 160), "FLAPS for take-off"), ("fl_up", 92, "УБРАНЫ", (206, 206, 196), "FLAPS UP")):
    nut(_i, _u, 42, _n, 11, _c); TG(_u, 25, _s, 1.9)
LC.board("r862b", L_(320, 112), 70, 112, 152, "Radio R-862", .008, BLK); window("r_chw", 56, 16, (1, 0), "r_ch", 7, 10); text(56, 32, "КАНАЛ", 2.8); item("crossknob", "r_ch", 56, 60, "RADIO R-862: channel", pos=[str(k) for k in range(20)], start=3, degs=[-150 + 16 * k for k in range(20)], r=20, look="cross", z=0, grab=None)
lamp("R862", 14, 14, 9, 9, None, GRN, "The radio works"); toggle("r_guard", 22, 108, "АВАР ПРИЕМ: listens on the emergency channel too", ["АП", "ОТКЛ"], 0, size=2.0, gap=11); toggle("r_sq", 54, 108, "ПШ: squelch", ["ПШ", "ОТКЛ"], 0, size=2.0, gap=11); knob("r_vol", 88, 108, "RADIO: loudness", .6, 9, "black", None, None); text(88, 93, "ГРОМК", 1.9); text(56, 138, "Р-862", 3)
LC.board("oxy", L_(438, 110), 4, 110, 218, "Oxygen, suit", .004); item("rotvalve", "o2_valve", 55, 46, "ВЕНТИЛЬ О2: main valve of the oxygen, open it before the flight", r=22, pos=["ЗАКР", "ОТКР"], start=0, degs=[-50, 50]); TG(55, 80, "ВЕНТИЛЬ О2", 2.3); TG(15, 18, "ЗАКР", 1.9); TG(94, 18, "ОТКР", 1.9)
toggle("o2_mix", 26, 112, "СМЕСЬ / 100%: oxygen mixed with air, or pure", ["СМЕСЬ", "100%"], 0, size=1.8, gap=11); toggle("o2_vent", 82, 112, "ВЕНТ ШЛЕМА: blows air over the visor", ["ВКЛ", "ОТКЛ"], 1, size=1.8, gap=11); knob("suit_v", 55, 160, "ВЕНТ КОСТЮМА: air for the flying suit", .3, 13, "bar", None, None); TG(55, 138, "ВЕНТ КОСТЮМА", 2.0); nut("t_g", 55, 198, "ППК: tests the anti-g suit, it squeezes your legs", 9); TG(55, 184, "КОНТР ППК", 2.0)
LC.board("cabin", L_(554, 118), 4, 118, 124, "Cockpit air", .005); item("lever", "air_lev", 59, 60, "ПИТАНИЕ КАБИНЫ: air for the cockpit, open or shut", look="airlev", pos=["OPEN", "SHUT"], start=0, swing=(-34, 34)); TG(59, 14, "ПИТАНИЕ КАБИНЫ", 2.1); TG(18, 96, "ОТКР", 1.9); TG(100, 96, "ЗАКР", 1.9)

# left wall, fore: the camera pod's panel; behind it the throttle and the emergency switches
KKR = Face(D(4.256, WY, -WS), 90, WL)
KKR.board("kkr", 2, 0, 144, 166, "Camera pod (ККР-1)", .008, light="CONSOLE")
nut("kk_test", 28, 28, "РТР-ИК КОНТР: tests the radio and infra-red parts of the pod", 8); TG(28, 13, "РТР-ИК", 1.9); TG(28, 41, "КОНТР", 1.7); toggle("kk_pwr", 70, 28, "ККР: power of the camera pod", ["ВКЛ", "ОТКЛ"], 1, hide=True, tip="white"); TG(70, 12, "ККР ВКЛ", 1.9); TG(70, 45, "ОТКЛ", 1.7)
for _k, (_i, _s, _g, _n) in enumerate((("KK_FLOW", "РАСХОД", GRN, "Blinks with every picture"), ("KK_ARP", "АРП", GRN, "The exposure is set by itself"), ("KK_RDY", "ГОТОВ", GRN, "CAMERAS are warm and ready"))):
    glass(_i, 24 + 36 * _k, 68, _g, "ККР: " + _n, 5.0); TG(24 + 36 * _k, 56, _s, 1.7)
fill(124, 24, 26, 20, (22, 23, 24)); window("film", 124, 26, (1, 0), "film", 6, 9); TG(124, 9, "ПЛЕНКА", 1.8)
for _i, _u, _s, _n in (("kk_night", 22, "НОЧЬ", "НОЧЬ: night camera with flash"), ("kk_plan", 58, "ПЛАН", "ПЛАН: camera that looks straight down"), ("kk_rec", 94, "ЗАПИСЬ", "ЗАПИСЬ: writes down which radars it hears")):
    toggle(_i, _u, 100, _n, ["ВКЛ", "ОТКЛ"], 1, hide=True, tip="white"); TG(_u, 84, _s, 1.8)
toggle("kk_persp", 126, 100, "ПЕРСП: cameras that look ahead and to the sides", ["ВКЛ", "ОТКЛ"], 1, hide=True, tip="white"); TG(126, 84, "ПЕРСП", 1.8)
frame_line((8, 120), (8, 116), (76, 116), (76, 120), w=.6); toggle("kk_ir", 26, 142, "ПА-ИК: film speed of the infra-red camera", ["1100", "700"], 0, hide=True); TG(26, 124, "ПА-ИК 1100", 1.7); TG(26, 159, "700", 1.7); toggle("kk_sea", 60, 142, "МОРЕ / СУША: over the sea or over land", ["МОРЕ", "СУША"], 1, hide=True); TG(60, 124, "МОРЕ", 1.7); TG(60, 159, "СУША", 1.7)
rotary("kk_sect", 110, 142, "СЕКТОР: which side the pod looks to", ["ЛЕВ", "ОБА", "ПРАВ"], 1, -50, 50, 9, "pointer", size=1.8, rl=14.5); TG(110, 160, "СЕКТОР", 1.7)
THR = Face(D(5.02, WY, -WS), 90, WL)
THR.board("thrq", 0, 0, 762, 142, "Throttle, emergency switches", .004, res=1.6)
item("throttle17", "thr1", 330, 70, "THROTTLE: tap it over the stop at СТОП, drag it from idle to full and on to the afterburner", travel=.120)
for _u, _s in ((292, "СТОП"), (330, "МГ"), (420, "МАКС"), (456, "ФОРСАЖ")):
    TG(_u, 116, _s, 2.6)
item("bigbut", "gnd_start", 520, 34, "ЗАПУСК НА ЗЕМЛЕ: press it, the turbine starter turns the engine and lights it", w=12, h=12); TG(520, 12, "ЗАПУСК", 2.4)
item("bigbut", "chute", 520, 92, "ТОРМОЗНОЙ ПАРАШЮТ: brake parachute, after touchdown", w=12, h=12); TG(520, 70, "ПАРАШЮТ", 2.2)
GUARDS = [("fire_ext", 566, 34, "ПОЖАР\nБАЛЛОН", "ПОЖАР: fire extinguisher into the engine. First shut the fuel beside it", ["ТУШИТЬ", "ОТКЛ"], 1, (1,)), ("fsov1", 606, 34, "ПЕРЕКР\nКРАН", "ПЕРЕКРЫВНОЙ КРАН: fuel cock of the engine, shut only in a fire (guarded)", ["ОТКР", "ЗАКР"], 0, None), ("relight", 646, 34, "ЗАПУСК\nВ ВОЗД", "ЗАПУСК В ВОЗДУХЕ: lights the engine again in flight (guarded)", ["ЗАП", "ОТКЛ"], 1, None), ("ab_off", 686, 34, "ФОРСАЖ", "ФОРСАЖ: the afterburner may light, or is cut off (guarded)", ["ВКЛ", "ОТКЛ"], 0, None), ("abs", 726, 34, "АВТ\nТОРМОЗ", "АВТОМАТ ТОРМОЖЕНИЯ: keeps the wheels from locking (guarded)", ["ВКЛ", "ОТКЛ"], 0, None),
          ("spp", 566, 98, "СПП", "СПП: air bleed that keeps the engine from choking (guarded)", ["АВТ", "ОТКЛ"], 0, None), ("cone", 606, 98, "КОНУС", "КОНУС: the cone in the air intake, by itself or drawn in (guarded)", ["АВТ", "УБР"], 0, None)]
for _i, _u, _v, _s, _n, _p, _st, _sp in GUARDS:
    toggle(_i, _u, _v, _n, _p, _st, hide=True, tip="guard"); TG(_u, _v - 20, _s, 1.8)
glass("L_ZAP", 648, 98, GRN, "ЗАПУСК: the starter works"); TG(648, 84, "ЗАПУСК", 1.8)
toggle("spd_brk", 696, 100, "ТОРМОЗНЫЕ ЩИТКИ (the switch on the throttle): speed brakes in or out", ["УБР", "ВЫП"], 0, tip="wide", hide=True); TG(696, 80, "ТОРМ ЩИТКИ", 1.9); TG(676, 100, "УБР", 1.7); TG(717, 110, "ВЫП", 1.7)
knob("friction", 210, 72, "ТУГО: how stiff the throttle moves", .4, 19, "bar", None, None); TG(210, 40, "ТУГО", 2.6)
toggle("rud_trim", 140, 52, "ТРИММ РП: rudder trim to the left or right", ["LEFT", "MIDDLE", "RIGHT"], 1, side=True, hide=True); TG(140, 34, "ТРИММ РП", 2.0); toggle("hot_mic", 140, 104, "СПУ: the microphone is always open, or only when you press", ["ПОСТ", "НАЖ"], 1, size=2.0, gap=12)
knob("lt_wall", 60, 48, "ЗАЛИВАЮЩИЙ СВЕТ of the left wall", 0, 12, "black", None, None); TG(60, 26, "СВЕТ", 2.0); toggle("pk_spare", 60, 104, "РЕЗЕРВ ОБОГРЕВ: spare heating (guarded)", ["ВКЛ", "ОТКЛ"], 1, hide=True, tip="guard"); TG(60, 84, "РЕЗ ОБОГРЕВ", 1.8)
# left sill: the canopy's handle; the emergency gear handle at the panel's corner
CAN = Face(D(4.42, .892, -.3485), 87.6, 0)
CAN.board("canp", 0, 0, 160, 44, "Canopy", .003, BLK, "CONSOLE"); text(124, 37, "ФОНАРЬ", 3.2); text(24, 8, "ОТКРЫТИЕ", 2.4); text(134, 8, "ЗАКРЫТИЕ", 2.4)
item("lever", "canopy", 78, 22, "ФОНАРЬ, the canopy handle: back opens it, forward shuts it, and right forward locks and seals it", look="canhandle", pos=["ОТКР", "СТОП", "ЗАКР", "ГЕРМ"], start=0, swing=(40, 14, -14, -40))
LP.board("emg", 0, 226, 26, 12, "Emergency gear", .010, (58, 62, 60), "PANEL")
item("pull", "alt_gear", 13, 5, "АВАР ШАССИ, ЗАКРЫЛ: pull it, the gear comes down with compressed air when the pressure is gone", look="tagpull", pos=["IN", "OUT"], start=0, travel=.045)
# the lamps either side of the sight's glass
for _s, _x, _two in ((-1, -.176, (("CUE_G", GRN, "Green: the weapon is ready"), ("CUE_R", RED_, "Red: PULL OUT, the ground is close"))), (1, .156, (("CUE_Y", AMB, "Yellow: the missile hears its target"), ("CUE_B", (.35, .6, 1), "Blue: over the waypoint")))):
    panel("cue_l" if _s < 0 else "cue_r", 20, 38, D(3.965, 1.185, _x), 84, 0, name="Lamps beside the sight", light="PANEL", base=(24, 24, 25), thick=26)
    for _k, (_i, _g, _n) in enumerate(_two):
        glass(_i, 10, 10 + 18 * _k, _g, _n, 5.2)
# the magnetic compass on the windscreen's bow; the emergency pitot handle under the sight
panel("kipr", 46, 46, D(3.955, 1.262, -.226), 90, 0, name="Magnetic compass", light="INST", base=(24, 24, 25), thick=20); item("compass", "mag", 23, 23, "Magnetic compass (КИ-13): works without power", r=16.5)
front("pvdp", 406, 318, 428, 334, "Emergency pitot", lift=.012, base=(58, 62, 60)); item("pull", "pvd", *at(417, 326), "АВАР ПВД: pull it, the instruments take their air from the emergency pitot tube", look="redtag", pos=["РАБОЧ", "АВАР"], start=0, travel=.035)

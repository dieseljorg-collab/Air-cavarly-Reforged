"""Every panel, switch, knob, lamp and dial of the Su-24M's cockpit (game id su24), as data (see sheet.py).

The bomber of the Soviet regiments that flew against West Germany in 1988, with the television tube of its Kaira camera and
the yellow radar screen of that time. The crew sits side by side: the pilot at the left, the navigator at the right, and
one panel runs across in front of both. Places were measured off straight views of that panel and checked against
photographs of real ones. The names you read when you touch something are English.
Guesses: exact millimetres between panels, small print, what stands where on the consoles beside the seats.
"""
import math

import numpy as np
import sheet
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text
from soviet_words import Face, TG, bolts, dot, fill, fits, frame_line, mark, nut  # noqa: F401

sheet.SCALE[0] = 1.12
LIGHTS = ["", "INST", "PANEL", "CONSOLE"]
YEL, G_ARC, R_ARC = (226, 184, 44), (60, 160, 84), (206, 44, 34)
BASE, BLK, DARK, OLIVE, PALE = (82, 106, 101), (33, 34, 35), (52, 54, 56), (112, 112, 82), (114, 126, 129)
WHT = (222, 220, 206)
ON = ["ON", "OFF"]
SHEET = (640, 480)                       # the displays: television, radar
X0, GROUND = 13.6, 2.30
EYE = (6.02, 1.12, -.36)


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/su24.py: x aft from the nose, y up from its axis, s to starboard."""
    return (s, X0 - x, y + GROUND)


def reg(x, y, w, h):
    return (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])


# --- FRONT PANEL. Measured off a straight view of it, 1280 points wide; U, V turn its points into millimetres ------------
LEAN, K = 14, 1.2
MAIN = Face(D(5.42, .60), 0, LEAN)
PILOT, NAV = -32.4, 32.0                 # the pilot's part lies a little further out than in that view (the sight stands
#                                          straight before the eyes), and so does the navigator's


def on(u, v, lift=0.0):
    """u to the right and v UP from the panel's middle, millimetres; lift: out of its face, metres."""
    return tuple(MAIN.at(u, -v, lift))


def U(px, dx=0.0):
    return (px - 645) * K + dx


def V(py):
    return 235 - (py - 325) * K


_o = (0, 0)
CORNER = {}


def at(px, py):
    """A point of the view on the panel being filled."""
    return (px - _o[0]) * K, (py - _o[1]) * K


def front(id, x0, y0, x1, y1, name="", dx=0.0, lift=.004, base=BASE, light="INST", shape=None, **kw):
    """A panel between two corners of the view."""
    global _o
    _o = CORNER[id] = (x0, y0)
    return MAIN.board(id, U(x0, dx), -V(y0), (x1 - x0) * K, (y1 - y0) * K, name, lift, base, light, [((x - x0) * K, (y - y0) * K) for x, y in shape] if shape else None, **kw)


def over(id):
    """Back to a panel of the view that others already stand on."""
    global _o
    sheet._p = next(p for p in sheet.PANELS if p["id"] == id)
    _o = CORNER[id]


def eight(x0, y0, x1, y1, c=6):
    """A box with its corners cut."""
    return [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]


SPEED = ((0, 0), (100, 24), (200, 62), (400, 124), (600, 180), (800, 226), (1000, 264), (1200, 296), (1500, 338))
SPEED_L = {100: "1", 200: "2", 400: "4", 600: "6", 800: "8", 1000: "10", 1200: "12", 1500: "15"}
RA = ((0, 0), (20, 30), (40, 62), (60, 90), (80, 112), (100, 134), (200, 172), (400, 232), (600, 268), (1000, 316), (1500, 340))
RA_L = {20: "20", 40: "40", 60: "60", 80: "80", 100: "100", 200: "200", 400: "400", 600: "600", 1000: "1000"}


def speed(id, px, py, who):
    dial(id, *at(px, py), 35, f"AIRSPEED{who}, km/h x100", SPEED, SPEED_L, 50, 100, (), drive="ias_km"); text(*at(px, py + 10), "СКОРОСТЬ", 2.3)


def height(id, px, py, who):
    dial(id, *at(px, py), 35, f"ALTIMETER{who}, metres: the needle hundreds, the window thousands", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt_m")
    window(id + "_km", *at(px, py - 8), (1, 0), "alt_km", 4.6, 6.8); window(id + "_mb", *at(px, py + 9), (2, 1, 0), "baro", 3.4, 5.2); text(*at(px + 9, py - 8), "КМ", 1.9)


def radio_height(id, px, py, who):
    dial(id, *at(px, py), 35, f"RADAR ALTIMETER{who}, metres above the ground", RA, RA_L, 0, 0, (), drive="ralt"); text(*at(px, py - 9), "МЕТРЫ", 2.2)
    item("needle", id + "_bug", *at(px, py), "The height it warns you at", r=35, look="tick", length=1, cal=RA, drive="ra_bug", up=-2.4)


def horizon(n, px, py, who, frame=None):
    """КПП: the band behind shows how far the nose is up, the little aeroplane banks. Its box is an eight-cornered one."""
    c = cur()
    cur().setdefault("fills", [])
    item("adi_ball", "adi" + n, *at(px, py), f"ATTITUDE{who} (КПП): the band behind shows how far the nose is up or down", r=36, ratio=1.7, bare=True, drive="c_")
    item("bird", "bank" + n, *at(px, py), f"ATTITUDE{who}: the little aeroplane banks as you do", r=36, cal=((-180, -180), (180, 180)), drive="bank")
    item("needle", "ils_v" + n, *at(px, py), "Steering bar: fly towards it", r=28, length=.62, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.6, col="Yellow")
    item("needle", "ils_h" + n, *at(px, py), "Glide slope bar: fly towards it", r=28, length=.62, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.2, col="Yellow")
    item("flag", "att_f" + n, *at(px + 21, py - 23), "АГ: no power, or the gyro still runs up", w=9, h=7, legend="АГ", drive="att_flag")
    c["tubes"] = c.get("tubes", []) + [(*at(px, py + 39), 30, 6)]
    item("needle", "slip" + n, *at(px, py + 39), "Slip ball: keep it in the middle", r=15, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=.6)


def course(n, px, py, who):
    """ПНП: the turning card and its needles."""
    item("hsi_card", "hsi" + n, *at(px, py), f"COURSE{who} (ПНП): the card turns with the aircraft", r=42, plain=True, drive="hsi_card")
    item("needle", "hsi_crs" + n, *at(px, py), "Course set (ЗПУ)", r=37, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs")
    item("needle", "hsi_brg" + n, *at(px, py), "Bearing to the waypoint or the beacon", r=39, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
    item("flag", "hsi_flag" + n, *at(px - 14, py - 12), "КС: compass without power, or still aligning", w=11, h=6, legend="КС", drive="hsi_flag")


# the pilot's left part: speed, heights, attitude, course
front("p_main", 108, 338, 283, 712, "Pilot's instruments", PILOT, shape=[(108, 412), (164, 386), (230, 361), (283, 344), (283, 712), (108, 712)])
fits(at(148, 440), at(184, 426), at(242, 399), at(143, 468), at(121, 461), at(177, 461))
toggle("ldg_dir", *at(187, 409), "ПОСАДКА: circle to the left or to the right", ["ЛЕВ", "ПРАВ"], 0, side=True, hide=True); TG(*at(174, 409), "ЛЕВ", 1.8); TG(*at(200, 409), "ПРАВ", 1.8)
dot("L_IKV", *at(133, 444), 4.6, GRN, "ИКВ: the platform that feeds the horizon works"); TG(*at(133, 433), "ИКВ", 1.8); dot("L_LEFT", *at(171, 427), 4.6, GRN, "The steering bars lead you"); TG(*at(156, 427), "УПР", 1.8)
nut("again", *at(229, 399), "ПОВТОРНЫЙ ЗАХОД: go round, levels the wings and climbs", 6); TG(*at(212, 399), "ПОВТОРНЫЙ\nЗАХОД", 1.6); dot("AF_AGAIN", *at(215, 412), 4.6, GRN, "ПОВТОРНЫЙ ЗАХОД is on"); TG(*at(236, 412), "ПРЯМОЙ", 1.7)
toggle("gun_rate", *at(263, 399), "МОЩНОСТЬ: how strong the radar sends, БОЛЬШАЯ or МАЛАЯ", ["БОЛЬШАЯ", "МАЛАЯ"], 0, hide=True, tip="wide"); TG(*at(262, 384), "МОЩНОСТЬ БОЛЬШ", 1.6); TG(*at(263, 414), "МАЛАЯ", 1.6)
speed("ias", 149, 489, "")
height("alt", 149, 556, ""); knob("baro_set", *at(174, 583), "Altimeters: pressure on the ground, millimetres of mercury", .5, 5, "black", None, None)
radio_height("ralt", 149, 623, ""); knob("ra_set", *at(175, 648), "RADAR ALTIMETER: the low height it warns you at", .06, 5.4, "grey", None, None); dot("RA_LOW", *at(121, 649), 2.8, (1, .25, .12), "LOW: you are below the height set on the radar altimeter")
front("i_adi", 190, 432, 276, 530, "Attitude", PILOT, lift=.013, base=(28, 29, 30), shape=[(206, 432), (262, 432), (274, 448), (274, 498), (266, 512), (262, 530), (204, 530), (198, 512), (190, 498), (190, 448)])
horizon("", 233, 482, "")
button("adi_cage", *at(201, 517), "АРРЕТ: cages the gyro, the horizon settles quickly", 6, 6, None, "ADI_CAGE", "round", (150, 40, 36)); knob("adi_trim", *at(266, 518), "Attitude: moves the pitch band up or down", .5, 5, "black", None, None)
front("i_hsi", 187, 534, 281, 626, "Course", PILOT, lift=.012, base=(24, 25, 26), shape=eight(187, 534, 281, 626, 20))
course("", 232, 579, ""); knob("hsi_crsk", *at(268, 615), "ЗК: turns the course arrow when КУРС ЗАДАН stands at РУЧН", 0, 5.2, "black", None, None)
fits(at(200, 547), at(273, 588))
# beside the gear lever: refuelling probe, trims, lights
front("p_low", 186, 630, 282, 708, "Refuelling, trims, lights", PILOT, lift=.008, base=(93, 116, 111), shape=eight(186, 630, 282, 708, 5))
fits(at(197, 640), at(239, 637), at(241, 673), at(246, 697))
dot("L_ILS", *at(223, 641), 4.4, GRN, "КПП: the landing beam is heard"); TG(*at(213, 632.5), "КПП РЕЗ КАНАЛ", 1.6)
toggle("ikv_sel", *at(212, 652), "ИКВ: which platform feeds the horizon, main or spare", ["ОСН", "РЕЗ"], 0, side=True, hide=True); TG(*at(196, 654), "ИКВ ОСН", 1.6); TG(*at(229, 654), "ИКВ РЕЗ", 1.6)
TG(*at(259, 635), "ТРИММЕР НЕЙТР", 1.6)
for _i, _x, _y, _n in (("TR_P", 259, 645, "nose"), ("TR_R", 248, 655, "bank"), ("TR_Y", 271, 655, "rudder"), ("TR_S", 259, 665, "tail")):
    dot(_i, *at(_x, _y), 4.4, GRN, f"TRIM of the {_n} stands in the middle")
dot("L_FULL", *at(224, 676), 4.4, GRN, "БАКИ ПОЛНЫ: the tanks are full"); TG(*at(223, 665), "БАКИ ПОЛНЫ", 1.6)
toggle("fuel_stop", *at(220, 694), "ЗАПРАВКА: ends refuelling in the air", ["ИДЕТ", "ПРЕКРАЩ"], 0, hide=True); TG(*at(204, 687), "ПРЕКРАЩ", 1.6)
toggle("ldg_lts", *at(266, 690), "ФАРЫ: landing lights in, taxi light, landing light", ["УБРАНЫ", "РУЛЕЖ", "ПОСАДКА"], 0, hide=True, tip="white"); TG(*at(266, 676), "ФАРЫ УБРАНЫ", 1.6); TG(*at(254, 690), "РУЛЕЖ", 1.6); TG(*at(266, 703), "ПОСАДКА", 1.6)
front("p_probe", 118, 660, 202, 712, "Refuelling probe", PILOT, lift=.005, base=BASE)
dot("PR_OUT", *at(127, 668), 4.4, GRN, "ШТАНГА: the refuelling probe is out"); TG(*at(127, 678), "ВЫПУЩ", 1.6); dot("PR_IN", *at(127, 702), 4.4, GRN, "ШТАНГА: the refuelling probe is in"); TG(*at(127, 692), "УБРАНА", 1.6); TG(*at(156, 666), "ШТАНГА ВЫПУСК\nОСНОВН   АВАР", 1.8)
item("lever", "probe", *at(146, 692), "ШТАНГА: refuelling probe out, main way. No tanker flies here, so it stays in", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78))
item("lever", "probe_em", *at(166, 692), "ШТАНГА: refuelling probe out in an emergency. No tanker flies here, so it stays in", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78))
item("lever", "fu_prep", *at(188, 692), "ПОДГОТ: gets the tanks ready for refuelling in the air", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="Yellow"); TG(*at(188, 668), "ЗАПРАВКА\nПОДГОТ", 1.6)

# the box under the sight
front("sight", 278, 370, 463, 415, "Sight (ППВ)", PILOT, lift=.052, base=(96, 97, 98), light="PANEL")
knob("hud_tf", *at(314, 391), "РПО: brightness of the hills in the glass", .7, 10, "black", None, None); TG(*at(298, 406), "РПО", 2.6); knob("hud_brt", *at(353, 391), "ЯРК: brightness of the sight", 0, 10, "black", None, None); TG(*at(366, 377.5), "ЯРК", 2.6); TG(*at(337, 406), "ЭК", 2.6)
toggle("hud_grid", *at(391, 392), "ЭЛТ or СЕТКА: the lit picture, or the plain ring to aim with when the computer is out", ["ЭЛТ", "СЕТКА"], 0, hide=True, tip="white"); TG(*at(391, 377.5), "ЭЛТ", 2.4); TG(*at(391, 406), "СЕТКА", 2.4)
toggle("hud_mode", *at(428, 392), "SIGHT: test picture (ПТПС), flying and aiming (ИЛС), or with the hills ahead (РПО)", ["ПТПС", "ИЛС", "РПО"], 1, hide=True, tip="white"); TG(*at(428, 377.5), "ПТПС", 2.4); TG(*at(449, 392), "ИЛС", 2.4); TG(*at(428, 406), "РПО", 2.4)
# low flying
front("p_rv", 276, 420, 463, 462, "Low flying", PILOT, lift=.026, base=(102, 123, 119), light="PANEL", shape=eight(276, 420, 463, 462, 6))
rotary("rpo_tilt", *at(305, 440), "РПО: the beam that looks at the hills, up, straight or down", ["ВВЕРХ", "0", "ВНИЗ"], 1, degs=[40, 90, 140], r=9, look="pointer", hide=True); TG(*at(319, 426), "ВВЕРХ", 1.9); TG(*at(319, 456), "ВНИЗ", 1.9)
nut("rpo_test", *at(335, 434), "Tests the terrain radar", 8, (52, 54, 56)); nut("ra_test", *at(349, 449), "КОНТР РВ: hold it, both radar altimeters show 15 m", 8); TG(*at(353, 431), "КОНТР", 1.9)
toggle("rv_mode", *at(370, 442), "РЕЖ РВ: radar altimeter, for low flying (МВ) or for all heights", ["РВ", "МВ"], 0, hide=True, tip="white"); TG(*at(376, 425), "РЕЖ РВ", 1.9); TG(*at(359, 441), "МВ", 1.8)
dot("L_MV", *at(388, 430), 3.6, GRN, "МВ: the sight leads you over the hills"); button("mv_on", *at(392, 448), "МВ: LOW FLYING on or off, the sight leads you over the hills at the height on the right", 10, 10, None, "L_MV", "round", (46, 46, 48), latch=True); TG(*at(405, 450), "МВ", 1.9)
nut("rpo_rst", *at(406, 434), "Clears the terrain radar's fault", 8, (52, 54, 56))
rotary("echelon", *at(433, 443), "ЭШЕЛОНЫ: how high over the ground the sight leads you, metres", ["100", "200", "300", "400", ">600"], 1, degs=[-78, -42, 0, 40, 78], r=9.5, look="pointer", size=2.2, rl=13.5); TG(*at(433, 457), "ЭШЕЛОНЫ", 1.9)
# aiming
front("p_aim", 289, 465, 458, 532, "Aiming", PILOT, lift=.010, base=(94, 116, 114), light="PANEL", shape=eight(289, 465, 458, 532, 6))
for _i, _x, _n in (("A_ZALV", 314, "ЗАЛВ: a salvo is chosen"), ("A_VC", 329, "ВЦ: an air target"), ("A_VO", 345, "ВО: a visible target")):
    dot(_i, *at(_x, 473), 4.6, GRN, _n)
TG(*at(330, 483), "ЗАЛВ   ВЦ   ВО", 1.7); fits(at(396, 479), at(303, 488), at(441, 491), at(363, 523))
for _i, _x, _y, _n in (("A_LOCK1", 361, 479, "ЗАХВАТ: the camera holds the target"), ("A_LOCK2", 379, 479, "ЗАХВАТ: the laser holds the target"), ("A_LOCK3", 413, 479, "ЗАХВАТ: the radar holds the target"), ("A_LOCK4", 431, 479, "ЗАХВАТ: the bomb computer has an answer"), ("A_TIME", 395, 495, "The bombs fall in less than ten seconds")):
    dot(_i, *at(_x, _y), 4.6, AMB, _n)
TG(*at(396, 468), "ЗАХВАТ", 1.7)
toggle("bcvs_ch", *at(359, 498), "БЦВС: which half of the computer aims", ["I", "II"], 0, side=True, hide=True); TG(*at(359, 489), "БЦВС", 1.7); TG(*at(347, 499), "РЕЗ I", 1.6); TG(*at(371, 499), "РЕЗ II", 1.6)
rotary("aim_mode", *at(320, 511), "WHAT THE SIGHT DOES: flying to a waypoint, turning onto an attack, or landing", ["НАВ", "А ПРИВ", "ВК", "НАВИГАЦ", "ГОРИЗ", "ПОС"], 3, degs=[-60, 0, 40, 82, 118, -118], r=8.5, look="pointer", size=1.7, rl=11.5)
toggle("a_mute", *at(421, 494), "Quiets the voice of the computer", ON, 1, hide=True, tip="white"); lamp("A_RED", *at(398, 519), 26, 10, "ОПАСНО", (1, .12, .06), "ОПАСНО: pull up, the ground comes close", 4)
nut("tgt_rst", *at(427, 517), "СБРОС ЦЕЛИ: lets go of the target", 7); TG(*at(425, 506), "СБРОС ЦЕЛИ", 1.7); dot("A_OP", *at(443, 520), 4.6, GRN, "ОП: the sight has its data")
# climb, true speed
front("p_da", 289, 535, 437, 626, "Climb, true speed", PILOT, lift=.006, base=(93, 111, 114))
fill(*at(365, 580.5), 13, 109, (226, 214, 212)); fits(at(303, 543), at(420, 542))
dial("vsi", *at(329, 583), 35, "CLIMB AND TURN (ДА-200): climb in metres a second", ((-200, -250), (-100, -205), (-50, -170), (-20, -132), (0, -90), (20, -48), (50, -10), (100, 25), (200, 70)), {k: str(abs(k)) for k in (-200, -100, -50, -20, 0, 20, 50, 100, 200)}, 10, 50, ())
item("needle", "turn", *at(329, 583), "Rate of turn", r=35, length=.72, look="turn", cal=((-1, -28), (1, 28)), drive="turn", up=-1.2)
cur()["tubes"] = [(*at(329, 596), 26, 5.6)]; item("needle", "slip_da", *at(329, 596), "Slip ball: keep it in the middle", r=13, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=-2.6)
dial("mach", *at(401, 582), 35, "MACH NUMBER: how fast against sound. The red marks are limits", ((.5, -12), (1.0, 72), (1.6, 156), (2.2, 236), (2.8, 330)), {.6: "0,6", .8: "0,8", 1.2: "1,2", 1.4: "1,4", 1.6: "1,6", 1.8: "1,8", 2.0: "2", 2.2: "2,2", 2.4: "2,4", 2.6: "2,6"}, .1, .2, ("М",), arcs=((2.34, 2.42, R_ARC),))
# weapons
front("p_wpn", 296, 629, 436, 718, "Weapons", PILOT, lift=.008, base=(88, 111, 105), light="PANEL", shape=eight(296, 629, 436, 718, 6))
for _i, _x, _c, _n in (("W_AIR", 315, GRN, "ВОЗДУХ: the weapons are set for a target in the air"), ("W_ARM", 332, AMB, "ГЛАВНЫЙ: the weapons are armed"), ("W_GND", 349, GRN, "ЗЕМЛЯ: set for a target on the ground"), ("W_RDY", 367, GRN, "What you have chosen is ready")):
    dot(_i, *at(_x, 638), 4.6, _c, _n)
toggle("w_ag", *at(316, 662), "ВОЗДУХ / ЗЕМЛЯ: a target in the air or on the ground", ["ВОЗДУХ", "ЗЕМЛЯ"], 1, hide=True, tip="white"); TG(*at(330, 656), "ВОЗДУХ", 1.7); TG(*at(330, 668), "ЗЕМЛЯ", 1.7); TG(*at(323, 648), "ВОЗДУХ  ЗЕМЛЯ", 1.6)
toggle("w_brake", *at(351, 663), "ТОРМОЗ: bombs fall with their brake parachute", ["ТОРМ", "ОТКЛ"], 1, hide=True, tip="white"); TG(*at(351, 650), "ТОРМОЗ", 1.7)
toggle("w_burst", *at(380, 663), "ОТСЕЧКИ: the cannon stops by itself after a short burst", ["ОТСЕЧ", "ДЛИН"], 1, hide=True, tip="white"); TG(*at(380, 650), "ОТСЕЧКИ", 1.7)
STEP = ["20", "40", "60", "80", "100", "130"]
rotary("w_step", *at(413, 652), "ИНТЕРВАЛ: metres between two bombs on the ground", STEP, 1, degs=[-150, -110, -70, -30, 20, 70], r=8, look="pointer", size=1.9, rl=10.8); TG(*at(414, 634), "ИНТЕРВАЛ М", 1.7)
rotary("w_kind", *at(326, 697), "WEAPON: off, rockets, bombs, cannon, missile", ["ОТКЛ", "НРС", "АВБ", "ПУШКА", "УР"], 2, degs=[-90, -45, 0, 45, 90], r=9.5, look="pointer", size=2.1, rl=13)
toggle("w_fuse", *at(366, 698), "ВЗРЫВ: bombs go off when they strike, or fall dead (НЕ ВЗРЫВ)", ["ВЗРЫВ", "НЕ ВЗР"], 0, size=1.7, gap=10, tip="white")
rotary("w_salvo", *at(402, 698), "СБРОС: how many bombs fall at one press, one, a pair, four, or all", ["ОДИН", "ПАРА", "СЕРИЯ", "ВСЕ"], 1, degs=[-100, -40, 20, 80], r=9.5, look="pointer", size=2.0, rl=12.5)
# between the pilot's knees
front("p_ped", 292, 722, 440, 798, "Main arm, oxygen, hydraulics", PILOT, lift=.004, base=BASE)
toggle("master_arm", *at(308, 752), "ГЛАВНЫЙ: MASTER ARM (guarded). The weapons leave the aircraft only at ON", ["ГЛАВН", "ОТКЛ"], 1, hide=True, tip="guard"); TG(*at(308, 734), "ГЛАВНЫЙ", 2.0); TG(*at(308, 769), "ОТКЛ", 1.8)
toggle("w_jett", *at(338, 752), "АВАР СБРОС: throws every bomb off, dead (guarded)", ["СБРОС", "ОТКЛ"], 1, hide=True, tip="guard", spring=(0,)); TG(*at(338, 734), "АВАР СБРОС", 1.9); TG(*at(338, 769), "НЕ ВЗРЫВ", 1.7)
nut("flare", *at(323, 785), "FLARES (АСО): throws one at once", 9, (170, 60, 50)); TG(*at(343, 785), "АСО ОТСТРЕЛ", 1.8)
for _x, _t in ((374, "КИСЛОРОД"), (413, "ГИДРО 1   2")):
    cur()["boxes"].append((*at(_x, 761), 40, 78)); TG(*at(_x, 727), _t, 1.8)
for _t in (25, 50, 75, 100):
    text(*at(374, 789 - _t * .52), str(_t), 2.2, (230, 230, 220))
for _y0, _y1, _c in ((735, 742, R_ARC), (742, 770, G_ARC), (770, 790, YEL)):
    fill(*at(413, (_y0 + _y1) / 2), 3, (_y1 - _y0) * K, _c)
for _t in (100, 200):
    text(*at(424, 789 - _t * .17), str(_t), 1.9, (230, 230, 220))
mark("o2_q", *at(362, 763), 36, "OXYGEN left, per cent", ((0, 789 - 763), (110, 789 - 57 - 763)), 1, 5); mark("o2_flow", *at(387, 763), 36, "OXYGEN flow: moves as you breathe", ((0, 22), (1, -22)), -1, 5)
mark("hyd_1", *at(406, 763), 36, "HYDRAULIC PRESSURE 1: wings, flaps, gear and half the controls, kg/cm²", ((0, 26), (280, 789 - 47.6 - 763)), 1, 5); mark("hyd_2", *at(419, 763), 36, "HYDRAULIC PRESSURE 2: the other half of the controls, kg/cm²", ((0, 26), (280, 789 - 47.6 - 763)), -1, 5)

# --- THE MIDDLE: warning lamps, stores, engines, threat warner, navigation computer ---------------------------------------------
front("c_main", 439, 330, 791, 712, "Middle panel", shape=[(467, 330), (791, 330), (791, 712), (439, 712), (439, 536), (467, 536)])
button("mc", *at(481, 391), "MASTER WARNING: something is wrong, look at the red lamps. Press to reset", 16, 25, "!", "MASTER", "square", (70, 20, 18), glow=(1, .15, .08)); lamp("AP_OFF", *at(477, 424), 15, 24, "САУ\nОТКЛ", AMB, "САУ ОТКЛ: nothing steadies the aircraft, press ДЕМП at the left console", 3.4)
dial("aoa", *at(524, 369), 37, "ANGLE OF ATTACK (left side), degrees", ((-5, -152), (0, -138), (10, -92), (20, -46), (30, -8)), {0: "0", 10: "10", 20: "20", 30: "30"}, 1, 5, ("α      n",), arcs=((22, 30, R_ARC),), length=.86)
_g = ((-2, 160), (0, 132), (2, 104), (4, 76), (6, 48), (8, 20)); cur()["dials"].append(dict(id="g_face", u=at(524, 369)[0], v=at(524, 369)[1], r=37, cal=_g, labels={0: "0", 2: "2", 4: "4", 6: "6"}, minor=.5, major=1, title=(), arcs=((6.5, 8, R_ARC),), ring=None, bare=True))
item("needle", "gmeter", *at(524, 369), "LOAD (right side), g", r=37, length=.80, look="white", cal=_g, drive="gmeter", up=-1.2)
RD, AM, GR = (1, .13, .06), (1, .62, .10), (.30, 1, .40)
BLOCKS = [("blk1", 568, 612, 0, [("FIRE_1", "ПОЖАР\nЛЕВ", RD, "LEFT ENGINE burns: its red ПОЖАР button"), ("FIRE_2", "ПОЖАР\nПРАВ", RD, "RIGHT ENGINE burns: its red ПОЖАР button"), ("OIL_1", "МАСЛО\nЛЕВ", RD, "LEFT ENGINE: low oil pressure"), ("OIL_2", "МАСЛО\nПРАВ", RD, "RIGHT ENGINE: low oil pressure"),
                                    ("HOT_1", "ПЕРЕГР\nЛЕВ", RD, "LEFT ENGINE is damaged or too hot: take power off"), ("HOT_2", "ПЕРЕГР\nПРАВ", RD, "RIGHT ENGINE is damaged or too hot: take power off"), ("HYD_1", "ГИДРО\n1", RD, "HYDRAULIC PRESSURE 1 lost"), ("HYD_2", "ГИДРО\n2", RD, "HYDRAULIC PRESSURE 2 lost"),
                                    ("FUEL", "ТОПЛИВО\n1500", RD, "FUEL LOW: 1500 kg left, go home"), ("SERV", "РАСХОД\nБАК", RD, "The tank that feeds the engines runs dry")]),
          ("blk2", 614, 659, 0, [("GEN_1", "ГЕНЕР\nЛЕВ", RD, "LEFT GENERATOR is off line"), ("GEN_2", "ГЕНЕР\nПРАВ", RD, "RIGHT GENERATOR is off line"), ("PTS", "ПТС", RD, "No alternating current for the gyros"), ("BAT", "АККУМ", RD, "The BATTERY is off"),
                                    ("CANOPY", "ФОНАРЬ", RD, "CANOPY is not locked"), ("O2", "КИСЛОР", RD, "OXYGEN valve is shut"), ("DAMP", "ДЕМПФ", RD, "The DAMPER is off"), ("BRAKE", "ТОРМОЗ", RD, "PARKING BRAKE is on"),
                                    ("WING", "КРЫЛО", RD, "The wings are swept back too far for this speed"), ("CHECK", "ПРОВЕРЬ\nШАССИ", RD, "Low and slow, and the gear is up")]),
          ("blk3", 662, 704, 28, [("ALPHA", "α\nКРИТ", RD, "Too much ANGLE OF ATTACK: push"), ("LOAD", "n\nКРИТ", RD, "Too much LOAD for the wings: ease off"), ("ROLL", "КРЕН", AM, "Banked too far"), ("DIVE", "УВОД", AM, "Pull up"), ("LOW", "ВЫСОТА", RD, "Below the height set on the radar altimeter"), ("FAST", "СКОРОСТЬ", AM, "Faster than the gear or the flaps allow")]),
          ("blk4", 707, 752, 0, [("PLAT", "ИКВ\nНЕ ГОТ", AM, "PLATFORM is not ready"), ("BCVS", "БЦВС", AM, "COMPUTER is off"), ("RADAR", "РЛС", AM, "RADAR is off"), ("RPO", "РПО", AM, "TERRAIN RADAR is off"), ("WARNER", "СПО", AM, "THREAT WARNER is off"), ("PITOT", "ПВД", AM, "PITOT HEAT is off"),
                                    ("PUMP_1", "НАСОС\nЛЕВ", AM, "LEFT FUEL PUMP is off"), ("PUMP_2", "НАСОС\nПРАВ", AM, "RIGHT FUEL PUMP is off"), ("TV", "КАЙРА", AM, "CAMERA is off"), ("RADIO", "СВЯЗЬ", AM, "RADIO is off")]),
          ("blk5", 754, 799, 0, [("G_READY", "ГОТОВ", GR, "Ready to fly"), ("G_CHAN", "АСО", GR, "FLARES are thrown by themselves"), ("G_ARM", "ГЛАВН", GR, "MASTER ARM is on"), ("G_BOMB", "БОМБЫ", GR, "BOMBS are ready"), ("G_JAM", "СПС", GR, "The JAMMER works"), ("G_STAB", "СТАБ", GR, "The autopilot holds the aircraft"),
                                    ("G_BEAC", "РСБН", GR, "The base's beacon is heard"), ("G_MARK", "МАРКЕР", GR, "MARKER BEACON: you pass over it"), ("G_TAKE", "ВЗЛЕТ", GR, "Flaps and wings stand right for take-off"), ("G_SWEEP", "КРЫЛО\nАВТ", GR, "The computer moves the wings")])]


def block(id, x0, x1, dy, words, dx=0.0, y0=337, prefix="C_", name="Warning lamps"):
    """A dark frame with two rows of small windows, a knob for night below."""
    n = (len(words) + 1) // 2
    if id == "blk3":
        front("blk3w", x0 - 1, y0 + dy - 4, x1 + 1, 406, "", dx, lift=.006, base=(222, 222, 216), light="")
    front(id, x0, y0 + dy, x1, y0 + dy + 11 * n + 13, name, dx, lift=.009, base=(48, 48, 50), light="")
    for k, (i, s, c, nm) in enumerate(words):
        lamp(prefix + i, *at(x0 + 11.6 + (x1 - x0 - 23.2) * (k % 2), y0 + dy + 7.8 + 11 * (k // 2)), 22.5, 10.2, s, c, nm, 3.5)
        cur()["items"][-1]["bg"] = (64, 22, 18) if c is RD else (62, 42, 16) if c is AM else (18, 48, 28)
    knob("dim_" + id, *at((x0 + x1) / 2, y0 + dy + 11 * n + 7), "These lamps: bright by day, dim by night", 1, 3.6, "black", None, None)


for _b in BLOCKS:
    block(*_b)
# stores
front("c_store", 490, 409, 600, 454, "Stores", lift=.006, base=(91, 114, 116), light="PANEL")
text(*at(508, 414.5), "ПОДВЕСКИ", 2.4)
for _k, (_i, _t) in enumerate((("st_type", "ТИП"), ("st_left", "КОЛ"), ("st_res", "ТИП"))):
    window(_i, *at(508, 422.5 + 12 * _k), (0,), _i, 6, 8.4); text(*at(520, 422.5 + 12 * _k), _t, 1.9)
text(*at(496.5, 428), "РАБОТА", 1.6); text(*at(496.5, 446.5), "РЕЗЕРВ", 1.6)
for _i, _x, _y in (("BM_1", 565, 417), ("BM_2", 549, 432), ("BM_3", 565, 432), ("BM_4", 581, 432), ("BM_5", 541, 446.5), ("BM_6", 557, 446.5), ("BM_7", 573, 446.5), ("BM_8", 589, 446.5)):
    dot(_i, *at(_x, _y), 5.2, GRN, "A bomb hangs at this place under the aircraft" if _i[-1] in "234567" else "Place under the outer wing: empty")
frame_line(at(536, 451), at(536, 440), at(558, 410), at(572, 410), at(594, 440), at(594, 451), w=.5)
front("c_rest", 603, 409, 645, 454, "Gun rounds, bombs left", lift=.006, base=(103, 122, 120), light="PANEL"); text(*at(624, 414.5), "ОСТАТОК", 2.2)
window("rest_gun", *at(624, 423.5), (2, 1, 0), "gun_left", 4.2, 6.4); text(*at(609, 423.5), "НПУ", 1.6); window("rest_bomb", *at(624, 435.5), (0,), "bombs_left", 4.6, 6.4); text(*at(637, 435.5), "ФЮЗ", 1.6); window("rest_cm", *at(624, 447.5), (1, 0), "cm_left", 4.2, 6.4); text(*at(608.5, 447.5), "АСО", 1.6)
# waypoints
front("c_ppm", 653, 407, 790, 455, "Waypoints (ППМ)", lift=.006, base=(88, 116, 112), light="PANEL")
dot("N_WORK", *at(664, 424), 4.6, GRN, "Б РАБОТА: the computer navigates"); TG(*at(665, 412), "Б РАБОТА", 1.6); dot("N_BARO", *at(667, 447), 4.6, GRN, "БАРО: height by air pressure"); TG(*at(666, 436), "БАРО", 1.6)
toggle("nav_ground", *at(684, 424), "ЗЕМЛЯ ПОДВ: the target stands still, or moves", ["СТОИТ", "ИСХОДН"], 0, hide=True, tip="white"); TG(*at(684, 411), "ЗЕМЛЯ\nПОДВ", 1.4); TG(*at(684, 435.5), "ИСХОДН", 1.4)
for _i, _x, _s, _n in (("nav_off", 713, "ВЫНЕС\nТОЧКА", "ВЫНЕСЕННАЯ ТОЧКА: the way leads over a point beside the target"), ("nav_opc", 729, "ОПЦ", "ОПЦ: takes the target under the camera as a waypoint"), ("nav_opm", 746, "ОПМ", "ОПМ: takes this place as a landmark")):
    nut(_i, *at(_x, 424), _n, 7.5, (40, 40, 42)); TG(*at(_x, 412), _s, 1.5)
fits(at(699, 415), at(761, 415)); TG(*at(723, 434), "П  П  М", 1.9)
for _k in range(6):
    nut("wp_%d" % (_k + 1), *at(683 + 16.2 * _k, 447), f"ППМ {_k + 1}: the way leads to waypoint {_k + 1}" if _k < 5 else "ППМ 6: the way leads home", 7.5, (40, 40, 42)); text(*at(683 + 16.2 * _k, 439), str(_k + 1), 2.0)
rotary("nav_ur", *at(780, 437), "УР: which missile's seeker the computer turns", ["ЛЕВ", "ФЮЗ", "ПРАВ"], 1, degs=[-60, 0, 60], r=7.5, look="pointer", size=1.5, rl=10)
# small ones
front("c_small", 468, 458, 579, 487, "Speed brake, reheat, intake", lift=.004, base=(90, 112, 111), light="PANEL")
nut("horn_off", *at(484, 474), "Quiets the gear's warning tone", 6.5, (226, 184, 60)); TG(*at(487, 484), "В-МЕРН  Б-МЕРН", 1.4); lamp("BRK_OUT", *at(500, 467), 9, 11, "ЩИТ", AMB, "SPEED BRAKES are out", 3); fits(at(512, 465))
dot("AB_1", *at(520, 478), 4.6, GRN, "ФОРСАЖ: LEFT AFTERBURNER burns"); dot("AB_2", *at(535, 478), 4.6, GRN, "ФОРСАЖ: RIGHT AFTERBURNER burns"); TG(*at(529, 466), "ФОРСАЖ", 1.7)
for _k, (_i, _s, _n) in enumerate((("IN_1", "ЛЕВ", "LEFT INTAKE stands open"), ("IN_A", "АВТ", "INTAKES move by themselves"), ("IN_2", "ПРАВ", "RIGHT INTAKE stands open"), ("ICE_1", "ЛЕД", "Ice warning, left"), ("ICE_H", "ПОС", "The intakes are heated"), ("ICE_2", "ЛЕД", "Ice warning, right"))):
    lamp(_i, *at(550.5 + 11 * (_k % 3), 470.5 + 8.5 * (_k // 3)), 11.6, 8.4, _s, AM, _n, 3)
# columns
WHITE = (1, 1, .94)


def column(id, x0, x1, name, frame, title):
    front(id + "_c", x0, 489, x1, 596, name, lift=.012, base=frame, light="")
    front(id, x0 + 2.4, 491.4, x1 - 2.4, 593.6, name, lift=.0125, base=(20, 20, 21), light="PANEL"); text(*at((x0 + x1) / 2, 496), title, 2.3)


FU = lambda t: (t / 12)                                        # noqa: E731
column("fuel_b", 468, 507, "Fuel", (188, 158, 40), "ТОПЛИВО")
for _t in range(0, 13):
    _y = 588 - 84 * _t / 12
    text(*at(478, _y), str(_t), 2.3); frame_line(at(483, _y), at(486, _y), w=.4)
for _t in (0, 1, 2, 3):
    _y = 588 - 84 * _t / 3
    text(*at(501.5, _y), str(_t), 2.3); frame_line(at(496, _y), at(498.5, _y), w=.4)
tape("fuel", *at(488, 546), 3.0, 84 * K, ((0, 0), (12, 1)), ((0, 12, WHITE),), "FUEL in all tanks, tonnes", n=48); tape("serv", *at(494, 546), 3.0, 84 * K, ((0, 0), (3, 1)), ((0, 3, WHITE),), "FUEL in the tank that feeds the engines, tonnes", n=36)
RP = ((0, 0), (20, .09), (40, .19), (60, .30), (80, .41), (90, .61), (100, .80), (110, 1))
column("rpm_b", 511, 542, "Engine speed", (36, 116, 170), "ОБОРОТЫ")
for _t, _f in RP:
    text(*at(534.5, 588 - 84 * _f), str(_t), 2.3); frame_line(at(527.5, 588 - 84 * _f), at(530, 588 - 84 * _f), w=.4)
tape("rpm1", *at(519, 546), 3.2, 84 * K, RP, ((0, 110, WHITE),), "ENGINE SPEED, left engine, per cent", n=50); tape("rpm2", *at(525, 546), 3.2, 84 * K, RP, ((0, 110, WHITE),), "ENGINE SPEED, right engine, per cent", n=50)
EG = ((100, 0), (300, .115), (500, .23), (600, .36), (700, .50), (800, .625), (900, .75), (1000, .875), (1100, 1))
column("egt_b", 546, 579, "Gas temperature", (206, 96, 40), "ТВГ °С")
for _t, _f in EG:
    text(*at(571, 588 - 84 * _f), str(_t), 2.2); frame_line(at(563, 588 - 84 * _f), at(565.5, 588 - 84 * _f), w=.4)
fill(*at(565.5, 588 - 84 * .84), 1.4, 84 * .32 * K, R_ARC); fill(*at(552, 588 - 84 * .84), 1.4, 84 * .32 * K, R_ARC)
for _e, _x in ((1, 555), (2, 561)):
    tape("egt%d" % _e, *at(_x, 546), 3.2, 84 * K, EG, ((100, 1100, WHITE),), f"GAS TEMPERATURE, {'left' if _e == 1 else 'right'} engine, C", n=50)


def spo():
    """The threat warner: our aeroplane drawn in the middle, rays to the lamps around it."""
    front("spo", 581, 460, 646, 544, "Threat warner", lift=.012, base=(18, 18, 18), light="", shape=eight(581, 460, 646, 544, 9))
    P = lambda x, y: (39 + x, 40 - y)                          # noqa: E731
    plane = [(0, 26), (1.6, 18), (2.2, 6), (6, -3), (13, -13), (13, -16), (3, -15), (7, -21), (0, -19)]
    line(*[P(x, y) for x, y in plane], w=.6); line(*[P(-x, y) for x, y in plane], w=.6)
    for deg in (10, 30, 50, 90, 135, 180):
        for sd, w in ((-1, "left"), (1, "right")):
            a = math.radians(deg if deg < 180 else 168); r1 = 31 if deg not in (10, 180) else 32
            c, s_ = math.sin(a) * sd, math.cos(a)
            line(P(c * 12, s_ * 12), P(c * (r1 - 3.4), s_ * (r1 - 3.4)), w=.45)
            if deg == 135:
                continue
            dot(f"SPO_{'LR'[sd > 0]}{deg}", *P(c * r1, s_ * r1), 2.7, (1, .62, .10), f"Main threat: {deg} degrees off the nose to the {w}" if deg < 180 else f"Main threat: behind you, to the {w}")
            a2 = a - .13 if deg in (90,) else a + .13; dot(f"SPG_{'LR'[sd > 0]}{deg}", *P(math.sin(a2) * sd * 24, math.cos(a2) * 24), 1.5, GRN, f"Another radar {deg} degrees to the {w}" if deg < 180 else f"Another radar behind you, to the {w}")
    dot("SPO_LOCK", *P(0, -4), 3.6, (1, .10, .06), "LOCK: a radar follows you. Blinking: a missile is guided at you")
    for q in range(10):
        lamp(f"SPP_{q + 1}", 10.5 + 6.3 * q, 80, 4.6, 2.2, None, (1, .55, .08), "How strongly the main threat is heard"); cur()["items"][-1]["bare"] = True
    for q, (c, n) in enumerate((("П", "an airborne radar (a fighter)"), ("З", "a long range missile battery"), ("Х", "a medium range one (Hawk)"), ("Н", "a low level one (Roland)"), ("F", "an anti-aircraft gun (Gepard)"), ("С", "a search radar"))):
        lamp("SPT_" + "ABCDEF"[q], 11 + 11.2 * q, 86, 6.4, 3.2, None, (1, .62, .10), "Kind of the main threat: " + n); cur()["items"][-1]["bare"] = True; text(11 + 11.2 * q, 91.5, c, 2.4)


spo()
front("c_slip", 649, 464, 661, 524, "Slip", lift=.008, base=(24, 24, 25)); fill(*at(655, 492), 5, 54, (52, 54, 52)); mark("slip_v", *at(655, 492), 24, "SLIP, once more on its side: keep the mark in the middle", ((-1, -20), (1, 20)), 1, 5)
# navigation computer's display
front("pns", 664, 462, 789, 529, "Navigation computer (ПНС-24)", lift=.016, base=(42, 43, 44), light="PANEL", shape=[(672, 462), (782, 462), (789, 474), (789, 529), (667, 529), (664, 520), (664, 474)])
fill(*at(706, 484), 66, 32, (70, 12, 14)); fill(*at(761, 484), 46, 32, (70, 12, 14)); RDG = (1, .22, .12)
digits("pns_a", *at(706, 487), (4, 3, 2, 1, 0), "nav_a", 9.6, 15, RDG, "ПНС: distance to go, km and tenths; speed over the ground, km/h; or north, as the knob says"); digits("pns_b", *at(761, 487), (3, 2, 1, 0), "nav_b", 9.2, 15, RDG, "ПНС: course to steer, degrees; time to go, minutes and seconds; or east, as the knob says")
text(*at(706, 473.5), "ДАЛЬН    W    ШИР", 1.9, (230, 200, 190)); text(*at(761, 473.5), "ЗПУ   ВРЕМЯ", 1.9, (230, 200, 190))
rotary("pns_show", *at(749, 514), "ПНС: what the red numbers say. Distance and course, ground speed and time to go, or our place", ["Д/ЗПУ", "W/ВР", "МЕСТО"], 0, degs=[-60, 0, 60], r=7.5, look="pointer", size=1.7, rl=10); rotary("pns_corr", *at(683, 514), "КОРР: what corrects the platform, radar, camera or beacon", ["РЛС", "ТВ", "РСБН"], 2, degs=[-60, 0, 60], r=7.5, look="pointer", size=1.6, rl=10)
nut("pns_corr_go", *at(713, 508), "Corrects the platform with what the left knob says", 7); toggle("pns_sys", *at(703, 518), "СИСТЕМЫ: the computer's own test", ["РАБ", "ТЕСТ"], 0, hide=True, tip="white"); TG(*at(716, 521), "СИСТЕМЫ", 1.5); nut("pns_in", *at(771, 519), "ВВОД: takes the numbers in", 7); nut("pns_rst", *at(782, 519), "СБРОС: clears the numbers", 7)
# below
over("c_main")
nut("lamp_test", *at(661, 534), "КОНТР ЛАМП: hold it, every lamp must light", 6); TG(*at(676, 534), "КОНТР ЛАМП", 1.6); fits(at(690, 534), at(646, 551), at(605, 551), at(668, 607), at(453, 555))
dot("FU_RUN", *at(454, 578), 4.6, GRN, "ЗАПРАВКА: fuel flows in"); TG(*at(452, 566), "ЗАПРАВКА", 1.5)
dial("sweep_i", *at(603, 575), 19, "WING SWEEP, degrees: 16 for take-off and landing, 69 when fast", ((16, 60), (35, 98), (45, 118), (69, 166)), {16: "16", 35: "35", 45: "45", 69: "69"}, 0, 0, ("χ",), length=.86)
speed("ias2", 661, 580, " (navigator's)")
fits(at(577, 609), at(551, 616)); TG(*at(607, 596), "ВЫПУСК КРЫЛЬЕВ", 1.6)
item("lever", "wing_em", *at(626, 613), "КРЫЛО: spreads the wings with the spare pressure (red plate). They move by themselves here", look="redtab", pos=["IN", "OUT"], start=0, swing=(90, 60)); text(*at(610, 608), "КРЫЛО", 2.4, "plate")
lamp("STR_BOX", *at(475, 609), 26, 11, "ЗАПУСК", GRN, "An engine is being started", 4); cur()["boxes"].append((*at(475, 609), 32, 17))
dot("ST_1", *at(510, 607), 4.6, GRN, "ЗАПУСК: the LEFT ENGINE is being started"); dot("ST_2", *at(544, 607), 4.6, GRN, "ЗАПУСК: the RIGHT ENGINE is being started"); TG(*at(527, 598), "ЗАПУСК", 1.8); fits(at(527, 608))
for _e, _x, _s in ((1, 457, "ЛЕВ"), (2, 487, "ПРАВ")):
    item("firebut", "fire_%d" % _e, *at(_x, 634), f"ПОЖАР: {'LEFT' if _e == 1 else 'RIGHT'} ENGINE burns: press, it cuts the fuel and fires the bottle", w=33, h=33, cap=["ПОЖАР", _s + " ДВИГ", "ОТКЛЮЧИ"], lamp="FB_%d" % _e, glow=(1, .15, .06), legend=None, latch=False)
cur()["dials"].append(dict(id="km_face", u=at(532, 642)[0], v=at(532, 642)[1], r=28, cal=((0, 0), (1000, 360)), labels={}, minor=0, major=0, title=(), arcs=(), ring=None)); window("way_km", *at(532, 636), (2, 1, 0), "way_km", 6.4, 9.2); text(*at(532, 651), "КМ", 3.2, (226, 226, 214))
radio_height("ralt2", 593, 650, " (navigator's)"); height("alt2", 661, 650, " (navigator's)")
front("i_adi2", 701, 532, 787, 628, "Navigator's attitude", lift=.013, base=(28, 29, 30), shape=[(716, 532), (772, 532), (785, 548), (785, 596), (777, 610), (773, 628), (715, 628), (709, 610), (701, 596), (701, 548)])
horizon("2", 744, 580, " (navigator's)")
front("i_hsi2", 697, 629, 790, 717, "Navigator's course", lift=.011, base=(24, 25, 26), shape=eight(697, 629, 790, 717, 20)); course("2", 743.5, 673, " (navigator's)")
front("c_low", 440, 666, 580, 716, "Go round, spare pitot, compass", lift=.007, base=(91, 114, 114), light="PANEL", shape=eight(440, 666, 580, 716, 5))
dot("L_ROUND", *at(509, 682), 4.4, GRN, "ВТОРОЙ КРУГ: go round"); nut("round2", *at(535, 682), "ВТОРОЙ КРУГ: go round, levels the wings and climbs", 7); TG(*at(522, 671), "ВТОРОЙ КРУГ", 1.7); fits(at(521, 690), at(572, 690))
frame_line(at(446, 692), at(560, 692), w=.6)
for _i, _x, _s, _n in (("pvd_em", 474, "ПВД\nРЕЗ", "ПРИЕМНИК: spare pitot tube"), ("intake_l", 490, "ВЗ\nЛЕВ", "LEFT INTAKE: moves by itself or stays open"), ("intake_r", 505, "ВЗ\nПРАВ", "RIGHT INTAKE: moves by itself or stays open"), ("ice", 524, "ПОС\nВЗ", "ПОС: heats the intakes against ice")):
    toggle(_i, *at(_x, 709), _n, ["АВТ", "РУЧН"] if _i.startswith("intake") else ON, 0 if _i.startswith("intake") else 1, hide=True); TG(*at(_x, 697.5), _s, 1.4)
toggle("brg_src", *at(566, 709), "BEARING on the course dial: РСБН beacon or АРК radio compass", ["АРК", "РСБН"], 1, side=True, hide=True); TG(*at(552, 700), "АРК", 1.7); TG(*at(573, 700), "РСБН", 1.7)
front("c_low2", 640, 690, 696, 716, "Course", lift=.008, base=(90, 112, 111), light="PANEL"); toggle("crs_auto", *at(682, 706), "КУРС ЗАДАН: by the computer, or by hand with the knob ЗК on the course dial", ["БЦВС", "РУЧН"], 0, side=True, hide=True); TG(*at(676, 695), "ЗАДАТЧИК КУРСА", 1.5); TG(*at(669, 706), "БЦВС", 1.4); TG(*at(692, 706), "Р", 1.4); nut("mag_sync", *at(651, 707), "СОГЛАС: brings the compass in line with the magnetic one", 6.5); TG(*at(651, 696), "СОГЛАС", 1.4)

# --- THE NAVIGATOR'S PART -----------------------------------------------------------------------------------------------------
front("n_main", 788, 340, 1168, 712, "Navigator's panel", NAV, shape=[(788, 340), (1010, 345), (1090, 372), (1168, 408), (1168, 712), (788, 712)])
for _i, _y, _s, _n in (("tv_cont", 566, "КОНТР", "TELEVISION: contrast"), ("n_big", 586, "БОЛЬШ", "ФОРС БОЛЬШЕ: makes the picture bigger"), ("n_ask", 647, "ЗАПРОС", "ЗАПРОС: asks the beacon"), ("n_auto", 685, "АВТ УПР", "АВТ УПР: the computer turns the camera")):
    toggle(_i, *at(806, _y), _n, ON, 0 if _i == "n_auto" else 1, hide=True, tip="white"); TG(*at(806, _y - 9), _s, 1.5)
# the radar's screen, yellow, and its controls
front("orion", 832, 523, 996, 712, "Radar (ОРИОН-А)", NAV, lift=.014, base=(30, 31, 32), light="PANEL", shape=[(832, 523), (996, 523), (996, 692), (984, 712), (844, 712), (832, 692)])
screen("radar_scr", *at(914, 590), 162, 126, "RADAR (ОРИОН-А): the ground ahead as the radar sees it. Towns are bright, the cross is where the way leads", reg(0, 240, 308, 240)); cur()["items"][-1]["r"] = 14
text(*at(914, 528), "ОРИОН-А", 2.0)
toggle("rdr_pwr", *at(847, 662), "RADAR: ИЗЛ sends, НАКАЛ warms up, ОТКЛ off", ["ИЗЛ", "НАКАЛ", "ОТКЛ"], 2, hide=True, tip="white"); text(*at(847, 649), "ИЗЛ", 2.2); text(*at(859, 662), "НАКАЛ", 1.8); text(*at(847, 676), "ОТКЛ", 2.0)
knob("rdr_cont", *at(880, 664), "RADAR: contrast", .6, 5.5, "black", None, None); text(*at(880, 652), "КОНТРАСТ", 1.8); knob("rdr_brt", *at(906, 664), "RADAR: brightness", .8, 5.5, "black", None, None); text(*at(906, 652), "ЯРКОСТЬ", 1.8)
nut("rdr_tgt", *at(930, 664), "ЦЕЛЬ: puts the cross on the nearest target", 7.5, (226, 184, 60)); text(*at(930, 652), "ЦЕЛЬ", 1.8)
rotary("rdr_km", *at(969, 668), "RADAR: how far it shows, kilometres", ["10", "25", "75", "150"], 1, degs=[-70, -25, 25, 70], r=9, look="pointer", size=2.2, rl=13)
toggle("rdr_filt", *at(866, 700), "ФИЛЬТРЫ: takes the clutter away", ["ФИЛЬТР", "ОТКЛ"], 1, side=True, hide=True); text(*at(866, 689), "ФИЛЬТРЫ", 1.8); knob("rdr_gain", *at(954, 698), "ФОН: gain of the radar", .5, 5.5, "black", None, None); text(*at(938, 698), "ФОН", 1.8); dot("R_RDY", *at(900, 698), 2.6, AMB, "The radar is warm"); dot("R_TX", *at(916, 698), 2.6, (1, .3, .1), "The radar sends")
# the camera's television tube under its hood
front("tv", 815, 350, 1015, 512, "Television (КАЙРА-24)", NAV, lift=.060, base=(50, 51, 53), light="PANEL", shape=[(822, 350), (1008, 350), (1015, 358), (1015, 492), (1005, 498), (1002, 512), (828, 512), (825, 498), (815, 492), (815, 358)])
screen("tv_scr", *at(915, 424), 206, 134, "TELEVISION (КАЙРА-24): what the camera under the nose sees. The cross lies on the target", reg(0, 0, 368, 240)); cur()["items"][-1]["r"] = 22
text(*at(838, 505), "ПС", 2.4)
for _x, _i, _s, _n in ((899, "kaira_on", "КАЙРА", "CAMERA on or off"), (950, "tv_zoom", "УВЕЛ", "ZOOM: a narrow look, or a wide one")):
    button(_i, *at(_x, 505), _n, 13, 8, _s, None, "square", (206, 110, 70), latch=True)
knob("tv_brt", *at(866, 505), "TELEVISION: brightness", .8, 4.4, "black", None, None); knob("tv_con", *at(981, 505), "TELEVISION: contrast", .6, 4.4, "black", None, None)
block("blk6", 1043, 1088, 0, [("PLAT_OK", "ИКВ\nГОТОВ", GR, "PLATFORM is ready"), ("BCVS_OK", "БЦВС\nГОТОВ", GR, "COMPUTER is ready"), ("RDR_OK", "РЛС\nГОТОВ", GR, "RADAR is warm"), ("TV_OK", "КАЙРА\nГОТОВ", GR, "CAMERA is ready"), ("NAV_B", "РСБН", GR, "The base's beacon is heard"), ("NAV_N", "НАВИГ", GR, "The computer leads to a waypoint"),
    ("WPN_B", "БОМБЫ", AM, "Bombs are chosen"), ("WPN_G", "ПУШКА", AM, "The cannon is chosen"), ("SER", "СЕРИЯ", AM, "More than two bombs fall at one press"), ("DUD", "НЕ\nВЗРЫВ", RD, "Bombs would fall dead")], NAV, 430, "N_", "Navigator's lamps")
block("blk7", 1091, 1136, 0, [("FIRE", "ПОЖАР", RD, "An engine burns"), ("MISS", "РАКЕТА", RD, "A missile comes"), ("LOCK", "ЗАХВАТ", RD, "A radar follows us"), ("LOWF", "ТОПЛ", RD, "Fuel low"), ("JAM", "СПС", GR, "The jammer works"), ("FLARE", "АСО", GR, "Flares are thrown by themselves"), ("ALT", "ВЫСОТА", AM, "Below the height set on the radar altimeter"), ("TIME", "СБРОС", AM, "The bombs fall in less than ten seconds")], NAV, 441, "M_", "Navigator's lamps")
over("n_main")
toggle("n_radio", *at(1150, 486), "РАДИО / ВИДЕО: what the recorder writes down", ["РАДИО", "ВИДЕО"], 0, size=1.8, gap=9.5); fits(at(1155, 464), at(1077, 408)); TG(*at(1077, 420), "РСДН", 1.7)
nut("rsdn", *at(1060, 420), "РСДН: long range radio navigation, corrects our place", 7, (226, 184, 60)); dot("L_RKL", *at(1102, 420), 4.6, GRN, "The computer reckons our place by itself")
front("n_s8", 1014, 555, 1062, 612, "Laser", NAV, lift=.008, base=(48, 48, 50), light="", shape=None); TG(*at(1038, 560), "ЛТЦ     ДО", 1.8)
for _k, (_i, _s, _c, _n) in enumerate((("LZ_ON", "ЛАЗЕР", AM, "LASER is on"), ("LZ_KM", "ДАЛЬН", AM, "LASER measures the distance"), ("LZ_RDY", "ГОТОВ", GR, "LASER is ready"), ("LZ_TGT", "ЦЕЛЬ", GR, "The camera has a target"), ("LZ_L", "БОРТ Л", GR, "Flares left, port"), ("LZ_R", "БОРТ П", GR, "Flares left, starboard"))):
    lamp("Z_" + _i, *at(1026 + 24 * (_k % 2), 571 + 12 * (_k // 2)), 23, 11, _s, _c, _n, 3.8); cur()["items"][-1]["bg"] = (62, 42, 16) if _c is AM else (18, 48, 28)
knob("dim_s8", *at(1038, 606), "These lamps: bright by day, dim by night", 1, 3.4, "black", None, None)
over("n_main")
TG(*at(1036, 618), "ИЗЛУЧЕНИЕ", 1.7); toggle("lz_pwr", *at(1022, 632), "ЛАЗЕР: measures how far the target is", ON, 1, hide=True, tip="red"); toggle("spo_on", *at(1040, 632), "СПО: power of the threat warner", ON, 1, hide=True, tip="white"); toggle("rdrcm", *at(1057, 632), "СПС ГЕРАНЬ: radar jammer, by itself, by hand or off", ["АВТ", "РУЧН", "ОТКЛ"], 2, hide=True, tip="white")
TG(*at(1022, 643), "ЛАЗЕР", 1.4); TG(*at(1040, 643), "СПО", 1.5); TG(*at(1057, 643), "СПС", 1.5)
# РСБН
front("rsbn", 1067, 496, 1165, 640, "Beacons and airfields (РСБН)", NAV, lift=.014, base=(30, 31, 32), light="PANEL", shape=eight(1067, 496, 1165, 640, 10))
text(*at(1093, 503), "КОНТРОЛЬ", 1.9); dot("R_KA", *at(1079, 514), 2.8, (1, .3, .1), "Azimuth channel is tested"); dot("R_KD", *at(1090, 510), 2.8, (1, .3, .1), "Distance channel is tested"); nut("rs_test", *at(1102, 511), "КОНТРОЛЬ: tests the beacon receiver", 7, (52, 54, 56)); dot("R_CORR", *at(1116, 511), 4.2, GRN, "КОРР: the beacon corrects our place"); text(*at(1116, 502.5), "КОРР", 1.9)
nut("rs_ident", *at(1131, 511), "ОПОЗН: identifies us on the controllers' radar", 7, (52, 54, 56)); toggle("rs_id", *at(1147, 512), "ОПОЗНАВАНИЕ: answers the controllers", ["ОПОЗН", "ОТКЛ"], 0, hide=True, tip="white"); text(*at(1143, 502.5), "ОПОЗН", 1.9)
ORA = (1, .60, .08)
for _k, (_i, _s, _n) in enumerate((("aer_1", "1АЭР", "airfield 1, our base"), ("aer_2", "2АЭР", "airfield 2"), ("aer_3", "3АЭР", "airfield 3"), ("aer_4", "4АЭР", "airfield 4"), ("rs_rst", "СБРОС", "back to the first waypoint"))):
    item("nkey", _i, *at(1084 + 14.8 * _k, 534), f"{_s}: " + _n, w=12, h=12, legend=_s[0], lamp="K_" + _i.upper(), glow=ORA); text(*at(1084 + 14.8 * _k, 524.5), _s, 1.9)
for _k, (_i, _s, _n) in enumerate((("ppm_1", "ППМ1", "waypoint 1"), ("ppm_2", "ППМ2", "waypoint 2"), ("ppm_3", "ППМ3", "waypoint 3"), ("ppm_ro", "РО", "the target for the bombs, the last waypoint"), ("nav_ret", "ВОЗВР", "leads you back to the base"))):
    item("nkey", _i, *at(1084 + 14.8 * _k, 552), f"{_s}: " + _n, w=12, h=12, legend=_s[-1] if _k < 3 else _s[0], lamp="K_" + _i.upper(), glow=ORA); text(*at(1084 + 14.8 * _k, 562.5), _s, 1.8)
toggle("rs_tl", *at(1080, 581), "РСБН: listens to the beacon's voice", ["ТЕЛ", "ТЛГ"], 0, hide=True, tip="white"); text(*at(1080, 570.5), "ТЕЛ", 1.9); toggle("rs_tr", *at(1151, 581), "ПРМГ: listens to the landing beam's voice", ["ТЕЛ", "ТЛГ"], 0, hide=True, tip="white"); text(*at(1151, 570.5), "ТЕЛ", 1.9)
toggle("landing", *at(1116, 580), "ПОСАДКА: the bars lead you onto the runway", ["ПОСАДКА", "ОТКЛ"], 1, hide=True, tip="white"); text(*at(1116, 570.5), "ПОСАДКА", 1.9); text(*at(1116, 590), "ОТКЛ", 1.7)
text(*at(1096, 594), "НАВИГАЦИЯ", 1.8); window("nav_mhz", *at(1096, 603), (4, 3, 2, 1, 0), "nav_ch", 3.8, 6); text(*at(1138, 594), "ПОСАДКА", 1.8); window("ldg_mhz", *at(1138, 603), (4, 3, 2, 1, 0), "ldg_ch", 3.8, 6)
rotary("nav_chk", *at(1088, 626), "НАВИГАЦИЯ: channel of the beacon", [str(k + 1) for k in range(16)], 2, -150, 20, 9, "round", hide=True); rotary("ldg_chk", *at(1144, 626), "ПОСАДКА: channel of the landing beam", [str(k + 1) for k in range(16)], 0, -150, 20, 9, "round", hide=True)
text(*at(1116, 614), "Д МЕНЬШЕ 40 КМ", 1.7); dot("R_NEAR", *at(1116, 625), 3.0, (1, .3, .1), "The base is nearer than 40 km")
# radar tuning, an olive box
front("tune", 1012, 647, 1163, 717, "Radar tuning", NAV, lift=.014, base=OLIVE, light="PANEL", shape=eight(1012, 647, 1163, 717, 8))
rotary("tn_freq", *at(1092, 680), "ЧАСТОТА: the radar's frequency, change it against jamming", ["1", "2", "3", "4", "5", "6"], 2, degs=[-75, -45, -15, 15, 45, 75], r=11, look="pointer", size=2.2, rl=15); TG(*at(1092, 653), "ЧАСТОТА А", 1.9)
fits(at(1036, 656), at(1140, 656), at(1036, 708), at(1140, 708), at(1068, 698), at(1116, 698))
for _i, _x, _y, _s, _n in (("tn_ant", 1054, 668, "СТАБ", "СТАБ: the antenna stays level"), ("tn_work", 1054, 700, "РАБОТА", "РАБОТА: main or spare transmitter"), ("tn_apc", 1124, 668, "АПЧ-А", "АПЧ: tunes itself"), ("tn_apb", 1124, 700, "АПЧ-Б", "АПЧ-Б: the second receiver tunes itself")):
    toggle(_i, *at(_x, _y), _n, ON, 0, hide=True); TG(*at(_x + (0 if _x < 1090 else 0), _y - 9), _s, 1.6)
for _x, _i, _n in ((1024, "tn_tilt", "НАКЛОН: tilts the antenna"), (1152, "tn_b", "Fine tuning")):
    knob(_i, *at(_x, 682), _n, .5, 12, "thumb", None, None)

# --- SIDE PANELS, turned towards the crew: they start at the front panel's slanting edge ------------------------------------
class Side:
    """The plane through one edge of the front panel, turned so that it faces the man beside it."""

    def __init__(self, px, dx, s):
        t = math.radians(55)
        self.px, self.dx, self.s = px, dx, s
        self.r = np.array((math.cos(t), -s * math.sin(t), 0)); e = np.array(MAIN.u)
        self.u = e - self.r * (e @ self.r); self.u /= np.linalg.norm(self.u); self.n = np.cross(self.r, self.u)

    def place(self, px, py, lift=0.0):
        return MAIN.at(U(self.px, self.dx), -V(py)) + self.r * (px - self.px) * K / 1000 + self.n * lift

    def at(self, u, v, lift=0.0):
        return self.o + self.r * u / 1000 - self.u * v / 1000 + self.n * lift

    def board(self, id, pts, name, lift=.003, base=BASE, light="INST", **kw):
        """A panel round these points of the view; at() then gives places on it."""
        global at
        q = np.array([[(self.place(*p) - MAIN.o) @ self.r, (self.place(*p) - MAIN.o) @ self.u] for p in pts]) * 1000
        a, b = q[:, 0].min(), q[:, 1].max()
        self.o = MAIN.o + self.r * a / 1000 + self.u * b / 1000 + self.n * ((self.place(self.px, 325) - MAIN.o) @ self.n)
        sh = [(x - a, b - y) for x, y in q]
        c = Face.board(self, id, 0, 0, max(x for x, _ in sh), max(y for _, y in sh), name, lift, base, light, sh, **kw)

        def spot(px, py, a=a, b=b):
            d = self.place(px, py) - MAIN.o
            return float(d @ self.r) * 1000 - a, b - float(d @ self.u) * 1000
        at = spot
        return c


LS, RS = Side(108, PILOT, -1), Side(1168, NAV, 1)
LS_EDGE, RS_EDGE = [(108, 412), (108, 712), (6, 712), (6, 536), (40, 502), (80, 438)], [(1168, 410), (1198, 436), (1238, 500), (1270, 536), (1270, 712), (1168, 712)]
LS.board("l_side", LS_EDGE, "Left panel", .008)
dial("cab_p", *at(72, 556), 30, "CABIN: needle, height in the cockpit, km", ((0, -150), (5, -60), (10, 30), (15, 120)), {0: "0", 5: "5", 10: "10", 15: "15"}, 1, 5, ("КМ",), arcs=((8, 15, R_ARC),))
dial("brk_l", *at(35, 616), 30, "WHEEL BRAKES, pressure left, kg/cm²", ((0, -172), (150, -8)), {50: "50", 100: "100", 150: "150"}, 10, 50, (), arcs=((0, 20, R_ARC),), length=.7, ring=None)
cur()["dials"].append(dict(id="brk_rf", u=at(35, 616)[0], v=at(35, 616)[1], r=30, cal=((0, 172), (150, 8)), labels={50: "50", 100: "100", 150: "150"}, minor=10, major=50, title=(), arcs=(), ring=None, bare=True)); item("needle", "brk_r", *at(35, 616), "WHEEL BRAKES, pressure right, kg/cm²", r=30, length=.7, look="white", cal=((0, 172), (150, 8)), drive="brk_r", up=-1.4)
fits(at(95, 520), at(92, 580), at(28, 575), at(20, 648))
button("shut_go", *at(52, 703), "ПРЕДКРЫЛКИ: draws the slats in", 8, 8, None, None, "round", (60, 120, 70)); dot("SLATS_IN", *at(84, 703), 4.6, GRN, "ПРЕДКР УБРАНЫ: the slats are in"); TG(*at(67, 691), "ЗАКРЫЛ   ПРЕДКР УБР", 1.7)
LS.board("l_gear", [(103, 590), (103, 648), (60, 648), (60, 590)], "Landing gear", .012, (81, 105, 102), "INST")
item("lever", "gear", *at(90, 618), "LANDING GEAR lever (white grip): up or down. It stays down with weight on the wheels", look="gear24", pos=["UP", "DN"], start=1, swing=(24, -24)); TG(*at(76, 597), "УБРАНО", 1.8); TG(*at(76, 642), "ВЫПУЩЕНО", 1.6)
dot("GEAR_RED", *at(70, 620), 4.4, (1, .2, .1), "ШАССИ: the gear moves, or it is time to put it down")
LS.board("l_ind", [(103, 652), (103, 692), (12, 692), (12, 652)], "Gear and flap lamps", .015, (22, 23, 24), "INST")
frame_line(at(22, 666), at(48, 666), at(56, 658), at(64, 666), at(94, 666), w=.8)
for _i, _x, _y, _n in (("G_LEFT", 32, 673, "LEFT WHEELS are down and locked"), ("G_NOSE", 57, 668, "NOSE WHEEL is down and locked"), ("G_RIGHT", 82, 673, "RIGHT WHEELS are down and locked")):
    lamp(_i, *at(_x, _y), 9, 5, None, (.3, 1, .4), _n)
for _i, _x, _n in (("FLAP_TO", 22, "FLAPS stand for take-off"), ("FLAP_LD", 92, "FLAPS are right down")):
    lamp(_i, *at(_x, 684), 12, 4, None, (1, .75, .2), _n)
lamp("SLAT_OUT", *at(57, 684), 14, 4, None, (1, .75, .2), "SLATS are out")

RS.board("r_side", RS_EDGE, "Right panel", .008)
dial("cab_h2", *at(1204, 544), 31, "CABIN: height in the cockpit, km", ((0, -150), (5, -60), (10, 30), (15, 120)), {0: "0", 5: "5", 10: "10", 15: "15"}, 1, 5, ("КМ",), arcs=((8, 15, R_ARC),), drive="cab_p")
dial("air_i", *at(1198, 616), 21, "COMPRESSED AIR for brakes and emergencies, kg/cm²", ((0, -140), (100, 0), (200, 140)), {0: "0", 100: "100", 200: "200"}, 20, 100, ())
dial("volt", *at(1198, 673), 21, "VOLTMETER, volts", ((0, -120), (30, 120)), {0: "0", 10: "10", 20: "20", 30: "30"}, 2, 10, ("V",))
dial("brk2", *at(1243, 660), 27, "WHEEL BRAKES, pressure, kg/cm²", ((0, -140), (150, 140)), {0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, (), drive="brk_l")
rotary("em_bus", *at(1246, 608), "АВАР ШИНА: what feeds the emergency bus, battery or left generator", ["АККУМ", "ГЕН ЛЕВ"], 0, degs=[-50, 50], r=8, look="pointer", size=1.8, rl=12); TG(*at(1243, 586), "АВАР ШИНА", 1.8)
fits(at(1182, 470), at(1182, 700), at(1222, 700), at(1248, 556)); toggle("n_light", *at(1206, 484), "ПОДСВЕТ: red light on the navigator's part", ON, 0, hide=True, tip="white"); TG(*at(1206, 470), "ПОДСВЕТ", 1.7)

# --- CONSOLES beside the seats, u to starboard, v aft. Their exact order is partly a guess --------------------------------------
LC, RC, CC = Face(D(5.565, .346, -.750), 0, 86), Face(D(5.565, .346, .570), 0, 86), Face(D(5.50, .362, -.105), 0, 80)
CON = dict(base=BASE, light="CONSOLE")
LC.board("l_eng", 4, 4, 172, 150, "Engines and fuel", .005, **CON)
frame_line((4, 5), (168, 5), (168, 62), (4, 62), (4, 5), w=.6); TG(86, 5, "ТОПЛИВО", 2.0)
for _e, _x, _s in ((1, 20, "ЛЕВ"), (2, 48, "ПРАВ")):
    toggle("fsov%d" % _e, _x, 34, f"ПОЖАРНЫЙ КРАН: {'LEFT' if _e == 1 else 'RIGHT'} ENGINE's fuel cock (red guard). ОТКР lets the fuel through", ["ОТКР", "ПЕРЕКР"], 1, hide=True, tip="guard"); TG(_x, 17, "ОТКР " + _s, 1.8); TG(_x, 51, "ПЕРЕКР", 1.8)
for _e, _x, _s in ((1, 84, "ЛЕВ"), (2, 108, "ПРАВ")):
    toggle("pump%d" % _e, _x, 34, f"НАСОС: {'LEFT' if _e == 1 else 'RIGHT'} fuel pump", ON, 1, hide=True, tip="white"); TG(_x, 19, "НАСОС\n" + _s, 1.7)
toggle("fu_auto", 144, 34, "РАСХОД: the tanks empty in the right order by themselves, or by hand", ["АВТ", "РУЧН"], 0, hide=True, tip="white"); TG(144, 19, "РАСХОД\nАВТ", 1.7); TG(144, 49, "РУЧН", 1.7)
frame_line((4, 72), (168, 72), (168, 145), (4, 145), (4, 72), w=.6); TG(86, 72, "ЗАПУСК ДВИГАТЕЛЕЙ", 2.0)
toggle("start_main", 18, 95, "АГРЕГАТЫ ЗАПУСКА: main switch of the starting system", ON, 1, hide=True, tip="white"); TG(18, 81, "АГР ЗАПУСК", 1.6)
toggle("start_mode", 46, 95, "ЗАПУСК starts an engine; ПРОКР only turns it, without fuel", ["ЗАПУСК", "ПРОКР"], 0, hide=True, tip="white"); TG(47, 81, "ЗАПУСК", 1.6); TG(46, 109, "ПРОКР", 1.6)
for _e, _x, _s in ((1, 84, "ЛЕВ"), (2, 122, "ПРАВ")):
    item("bigbut", "start_%d" % _e, _x, 97, f"ЗАПУСК {_s}: starts the {'LEFT' if _e == 1 else 'RIGHT'} ENGINE with its own small turbine", w=15, h=15); TG(_x, 80, "ЗАПУСК " + _s, 1.7); dot("SS_%d" % _e, _x + 17, 87, 3.4, GRN, "The starting turbine runs")
toggle("em_stop", 154, 97, "СТОП ЗАПУСК: ends the start at once (guarded)", ["СТОП", "РАБ"], 1, hide=True, tip="guard", spring=(0,)); TG(154, 80, "СТОП", 1.8)
toggle("ab_off", 22, 130, "ФОРСАЖ: the afterburners may light, or not", ["ВКЛ", "ОТКЛ"], 0, side=True, hide=True); TG(22, 119, "ФОРСАЖ", 1.7)
toggle("ice_eng", 60, 130, "ПОС ДВ: heats the engines' inlets against ice", ["АВТ", "РУЧН"], 0, side=True, hide=True); TG(60, 119, "ПОС ДВИГ", 1.7)
toggle("em_pump", 98, 130, "АВАР НАСОС: emergency hydraulic pump, for the controls alone", ON, 1, side=True, hide=True, tip="white"); TG(98, 119, "АВАР НАСОС", 1.7)
toggle("spd_brk", 142, 130, "ВОЗД ТОРМОЗ (on the throttle in the real one): speed brakes in or out", ["УБР", "ВЫП"], 0, side=True, hide=True, tip="wide"); TG(142, 118, "ВОЗД ТОРМОЗ", 1.7)
LC.board("l_thr", 4, 158, 172, 236, "Throttles, wing sweep, flaps", .003, (70, 90, 88), "CONSOLE")
item("slider", "sweep", 24, 150, "КРЫЛО: wing sweep lever, forward 16 degrees, right back 69. The computer moves it by speed", travel=.100); TG(24, 212, "КРЫЛО", 2.4)
for _t, _y in ((16, 50), (35, 78), (45, 98), (69, 150)):
    text(7, _y, str(_t), 2.6)
for _e, _x in ((1, 74), (2, 116)):
    item("throttles", "thr%d" % _e, _x, 172, f"{'LEFT' if _e == 1 else 'RIGHT'} THROTTLE: tap to bring it from СТОП to МГ (idle), drag it on to full power and through the afterburner", travel=.140, e=_e)
for _s, _y in (("СТОП", 206), ("МГ", 178), ("МАКС", 70), ("ФОРС", 38)):
    text(95, _y, _s, 2.6)
item("lever", "flaps", 153, 60, "ЗАКРЫЛКИ: flaps in, for take-off (ВЗЛ), for landing (ПОС)", look="flap", pos=["УБР", "ВЗЛ", "ПОС"], start=0, swing=(26, 0, -26)); TG(153, 32, "УБР", 2.0); TG(165, 60, "ВЗЛ", 1.8); TG(153, 88, "ПОС", 2.0); TG(153, 20, "ЗАКРЫЛКИ", 1.9)
toggle("pbrake", 153, 126, "СТОЯНОЧНЫЙ ТОРМОЗ: parking brake", ["ОТКЛ", "ВКЛ"], 1, hide=True, tip="red"); TG(153, 108, "СТОЯН\nТОРМОЗ", 1.8); TG(153, 141, "ВКЛ", 1.8)
toggle("steer_n", 153, 172, "МРК: nose wheel steering", ["ВКЛ", "ОТКЛ"], 0, hide=True, tip="white"); TG(153, 157, "РАЗВОРОТ", 1.7); toggle("abs_", 153, 208, "АВТ ТОРМОЗ: keeps the wheels from locking", ["ВКЛ", "ОТКЛ"], 0, hide=True, tip="white"); TG(153, 193, "АВТ ТОРМ", 1.7)
LC.board("l_sau", 4, 398, 172, 104, "Autopilot (САУ-6)", .012, (70, 74, 76), "CONSOLE")
frame_line((3, 3), (169, 3), (169, 101), (3, 101), (3, 3), w=.7); text(86, 9, "С А У", 3.0)
for _k, (_i, _s, _n) in enumerate((("damp", "ДЕМПФ", "ДЕМПФЕР: steadies the aircraft. On for the whole flight"), ("hor", "ПРИВ К\nГОРИЗ", "ПРИВЕДЕНИЕ К ГОРИЗОНТУ: levels the wings"), ("stab_h", "СТАБ\nВЫС", "СТАБ ВЫСОТЫ: holds the height"), ("stab", "СТАБ", "СТАБИЛИЗАЦИЯ: holds the attitude"), ("mv", "МВ", "МАЛАЯ ВЫСОТА: low flying, the same as the button under the sight"), ("off", "ОТКЛ", "ОТКЛ САУ: the damper stays on alone"))):
    _u, _v = 30 + 48 * (_k % 3), 33 + 36 * (_k // 3)
    button("af_" + _i, _u, _v, _n, 38, 20, _s, None, "square", (40, 42, 44)); dot("AF_" + _i.upper(), _u + 14, _v - 15, 2.4, GRN, _s.replace("\n", " ") + " is on")
knob("dim_sau", 160, 90, "САУ: brightness of these lamps", 1, 4, "black", None, None)
LC.board("l_o2", 4, 506, 172, 150, "Oxygen, radio", .005, **CON)
item("rotvalve", "o2_valve", 40, 44, "КИСЛОРОД: main valve of the oxygen, open it before the flight", r=24, pos=["ЗАКР", "ОТКР"], start=0, degs=[-50, 50]); TG(40, 80, "КИСЛОРОД", 2.4); TG(12, 12, "ЗАКР", 2.0); TG(68, 12, "ОТКР", 2.0)
toggle("o2_mix", 92, 30, "СМЕСЬ: oxygen mixed with air, or pure", ["СМЕСЬ", "100%"], 0, size=1.9, gap=10, tip="white"); toggle("suit", 122, 30, "ВЕНТ КОСТЮМА: air through the flying suit", ON, 1, hide=True, tip="white"); TG(122, 15, "ВЕНТ\nКОСТЮМ", 1.7)
item("lever", "decomp", 152, 30, "РАЗГЕРМЕТИЗАЦИЯ: lets the cabin's pressure out (red cover)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78)); TG(152, 60, "РАЗГЕРМ", 1.8)
fill(126, 108, 84, 72, (44, 46, 48)); window("r_chw", 104, 82, (1, 0), "r_ch", 7, 10); text(137, 82, "КАНАЛ Р-862", 2.4, (230, 230, 222)); rotary("r_ch", 126, 116, "RADIO R-862: channel", [str(k) for k in range(20)], 3, -150, 16, 17, "cross", hide=True); cur()["items"][-1]["kind"] = "crossknob"
knob("r_vol", 24, 112, "ГРОМК: loudness of the radio", .7, 7, "black", None, None); TG(24, 98, "ГРОМК", 1.9); rotary("voice_m", 62, 114, "СПУ: what you hear, radio, beacons or both", ["РАД", "ОБА", "МАЯК"], 1, -60, 60, 8.5, "pointer", size=2.0)
LC.board("l_em", 4, 660, 172, 86, "Emergency", .005, **CON)
for _k, (_i, _s, _n) in enumerate((("em_wing", "КРЫЛО\nАВАР", "КРЫЛО АВАР: spreads the wings with the spare pressure. They move by themselves here"), ("em_flap", "ЗАКРЫЛ\nАВАР", "ЗАКРЫЛКИ АВАР: lets the flaps down with compressed air"), ("chute", "ПАРАШЮТ\nВЫПУСК", "ТОРМОЗНОЙ ПАРАШЮТ: the brake parachutes behind the fin"))):
    item("lever", _i, 28 + 46 * _k, 36, _n, look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="Yellow" if _i == "chute" else "Red"); TG(28 + 46 * _k, 66, _s, 1.8)
nut("chute_off", 158, 40, "СБРОС ПАРАШЮТА: lets go of the brake parachutes", 9, (170, 60, 50)); TG(154, 62, "СБРОС", 1.8)
# on the wall over the left console: the canopy, and the red handle for the spare way to get the gear down
LW = Face(D(6.10, .545, -.7485), 90, 0)
LW.board("l_wall", 0, 0, 560, 150, "Canopy, emergency gear", .003, (91, 114, 111), "CONSOLE", res=2.0)
fill(330, 40, 124, 9, (18, 18, 19)); TG(330, 24, "ФОНАРЬ", 3.4)
item("lever", "canopy", 330, 66, "ФОНАРЬ: canopy lever. Forward opens it, back shuts it, right back locks and seals it", look="canlev", pos=["ОТКР", "СТОП", "ЗАКР", "ГЕРМ"], start=0, swing=(36, 12, -12, -36))
for _s, _x in (("ОТКР", 384), ("СТОП", 352), ("ЗАКР", 308), ("ГЕРМ", 276)):
    TG(_x, 104 if abs(_x - 330) > 40 else 112, _s, 2.4)
item("pull", "alt_gear", 470, 58, "АВАР ШАССИ: red handle, lets the gear down with compressed air when the pressure is gone", look="redloop", pos=["IN", "OUT"], start=0, travel=.05); TG(470, 28, "АВАР ШАССИ", 2.6)
cur()["boxes"].append((150, 60, 46, 46)); fits((150, 60)); TG(150, 92, "СВЕТИЛЬНИК", 2.2); knob("lt_flood", 210, 60, "ЗАЛИВ: red light over the whole cockpit", 0, 8, "black", None, None); TG(210, 44, "ЗАЛИВ", 2.4)
toggle("cab_air", 250, 104, "КРАН НАДДУВА: air for the cabin, or shut", ["ВКЛ", "ОТКЛ"], 0, hide=True, tip="white"); TG(250, 88, "НАДДУВ", 1.8); knob("cab_temp", 90, 60, "ТЕМПЕРАТУРА: warmth of the cockpit", .5, 11, "bar", None, None); TG(90, 40, "ТЕМПЕРАТУРА", 2.2)

# --- between the seats
CC.board("c_cross", 5, 6, 98, 150, "Cross valve", .008, (56, 58, 60), "CONSOLE")
item("crossknob", "x_valve", 49, 92, "КОЛЬЦЕВАНИЕ: the red cross. Lets both engines drink from all tanks. Leave it shut", r=26, pos=["ЗАКР", "ОТКР"], start=0, degs=[45, 0], col="RedPaint"); TG(49, 134, "КОЛЬЦЕВАНИЕ", 2.4); dot("X_OPEN", 49, 44, 4.4, AMB, "КОЛЬЦЕВАНИЕ is open"); toggle("x_test", 26, 24, "Tests the lamps of this box", ["КОНТР", "РАБ"], 1, spring=(0,), hide=True); TG(60, 24, "КОНТРОЛЬ", 1.9)
CC.board("c_rad", 107, 6, 98, 150, "Radio, long range", .008, (56, 58, 60), "CONSOLE")
rotary("r2_ch", 30, 40, "RADIO Р-847: hundreds", [str(k) for k in range(10)], 2, -150, 33, 11, "round", hide=True); rotary("r2_ch2", 68, 40, "RADIO Р-847: tens", [str(k) for k in range(10)], 5, -150, 33, 11, "round", hide=True); window("r2_w", 49, 72, (2, 1, 0), "r2", 6, 9); text(49, 14, "Р-847", 3.2)
rotary("r2_ch3", 30, 108, "RADIO Р-847: ones", [str(k) for k in range(10)], 0, -150, 33, 11, "round", hide=True); knob("r2_vol", 68, 108, "RADIO Р-847: loudness", .6, 8, "black", None, None); toggle("r2_on", 49, 136, "RADIO Р-847: on or off", ON, 0, side=True, hide=True); nut("r2_tune", 82, 136, "Tunes the aerial", 7, (170, 60, 50))
CC.board("c_cm", 5, 160, 200, 130, "Flares, trims, seats", .006, **CON)
rotary("cm_prog", 40, 44, "АСО: flares by themselves when a missile comes (АВТ), or by hand, one or a pair", ["ОТКЛ", "ПО 1", "ПО 2", "АВТ"], 1, degs=[-70, -25, 25, 70], r=10, look="pointer", size=2.3, rl=14); TG(40, 18, "АСО-2В", 2.4)
toggle("rud_trim", 88, 44, "ТРИММ РН: rudder trim to the left or right", ["ЛЕВ", "MIDDLE", "ПРАВ"], 1, spring=(0, 2), side=True, hide=True); TG(88, 28, "ТРИММ РН", 1.9)
for _k, (_i, _s) in enumerate((("seat_arm", "ЛЕВОЕ"), ("seat_arm2", "ПРАВОЕ"))):
    item("pull", _i, 128 + 44 * _k, 44, f"ЧЕКА КРЕСЛА: the {'pilot' if _k == 0 else 'navigator'}'s ejection seat pin. IN on the ground, OUT before take-off", look="pinflag", pos=["IN", "OUT"], start=0, travel=.022); TG(128 + 44 * _k, 16, _s, 2.0)
TG(150, 26, "ЧЕКИ КРЕСЕЛ", 1.9)
toggle("eject_sel", 40, 100, "КАТАПУЛЬТ: one handle throws out both men, or each his own", ["ОБА", "СВОЙ"], 0, hide=True, tip="white"); TG(40, 85, "КАТАП ОБА", 1.8); TG(40, 114, "СВОЙ", 1.8)
item("lever", "can_em", 88, 96, "СБРОС ФОНАРЯ: throws both halves of the canopy off (kept from working here)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="Yellow"); TG(88, 124, "СБРОС ФОН", 1.7)
nut("sig", 128, 100, "СИГНАЛ: calls the other man", 10, (170, 60, 50)); TG(128, 84, "ВЫЗОВ", 1.8); toggle("rec", 168, 100, "ТЕСТЕР: the flight recorder's own switch", ON, 1, hide=True, tip="white"); TG(168, 84, "ТЕСТЕР", 1.8)

CC.board("c_aid", 5, 294, 200, 150, "First aid box", .010, (90, 114, 109), "", res=1.4); fill(100, 60, 52, 52, (224, 222, 210)); fill(100, 60, 12, 40, (190, 34, 30)); fill(100, 60, 40, 12, (190, 34, 30)); text(100, 104, "АПТЕЧКА", 6, (30, 32, 34)); bolts((16, 16), (184, 16), (16, 134), (184, 134))
CC.board("c_case", 5, 448, 200, 200, "Maps", .008, (74, 92, 88), "", res=1.4); text(100, 100, "КАРТЫ", 7, (214, 214, 204)); bolts((16, 100), (184, 100))

# --- right console: electricity, systems, heating, the camera's hand control
RC.board("r_elec", 4, 4, 172, 168, "Electricity and systems", .005, **CON)
frame_line((4, 5), (168, 5), (168, 52), (4, 52), (4, 5), w=.6); TG(86, 5, "ЭЛЕКТРОПИТАНИЕ", 2.0)
for _k, (_i, _s, _n) in enumerate((("bat", "АККУМ", "АККУМУЛЯТОР: the battery"), ("gen1", "ГЕН ЛЕВ", "ГЕНЕРАТОР: left generator"), ("gen2", "ГЕН ПРАВ", "ГЕНЕРАТОР: right generator"), ("pts", "ПТС", "ПТС: makes alternating current for the gyros from the battery"), ("apa", "АЭР ПИТ", "АЭРОДРОМНОЕ ПИТАНИЕ: current from a truck. None stands here"))):
    toggle(_i, 20 + 33 * _k, 33, _n, ON, 1, hide=True, tip="red" if _i == "bat" else "white"); TG(20 + 33 * _k, 17, _s, 1.8)
SYS = (("pw_ikv", "ИКВ", "ИКВ: the platform that tells up, down and north"), ("pw_bcvs", "БЦВС", "БЦВС: the bombing and navigation computer"), ("pw_sau", "САУ", "САУ: the automatic flight control"), ("pw_rls", "РЛС", "РЛС: both radars, Орион and the terrain radar Рельеф"), ("pw_kaira", "КАЙРА", "КАЙРА: the television camera and laser"),
       ("pw_rv", "РВ", "РВ: both radar altimeters"), ("pw_nav", "РСБН", "РСБН: the beacon receiver"), ("pw_radio", "РАДИО", "РАДИО: the radios and the intercom"), ("pw_iff", "ОТВЕТ", "ОТВЕТЧИК: answers friendly radars"), ("pw_wpn", "СУВ", "СУВ: the weapons' release system"))
frame_line((4, 62), (168, 62), (168, 164), (4, 164), (4, 62), w=.6); TG(86, 62, "ПОТРЕБИТЕЛИ", 2.0)
for _k, (_i, _s, _n) in enumerate(SYS):
    toggle(_i, 20 + 33 * (_k % 5), 90 + 48 * (_k // 5), _n, ON, 1, hide=True, tip="white"); TG(20 + 33 * (_k % 5), 74 + 48 * (_k // 5), _s, 1.9)
RC.board("r_heat", 4, 176, 172, 112, "Heating and lights", .005, **CON)
frame_line((4, 5), (88, 5), (88, 107), (4, 107), (4, 5), w=.6); TG(46, 5, "ОБОГРЕВ", 2.0)
for _k, (_i, _s, _n) in enumerate((("pitot", "ПВД", "ПВД: heats the pitot tube"), ("glass", "СТЕКЛО", "СТЕКЛО: heats the windscreen"), ("spirit", "СПИРТ", "СПИРТ: sprays spirit on the windscreen"), ("demist", "ОБДУВ", "ОБДУВ: warm air on the glass"))):
    toggle(_i, 26 + 40 * (_k % 2), 36 + 46 * (_k // 2), _n, ON, 1, hide=True, tip="white"); TG(26 + 40 * (_k % 2), 20 + 46 * (_k // 2), _s, 1.9)
frame_line((94, 5), (168, 5), (168, 107), (94, 107), (94, 5), w=.6); TG(131, 5, "СВЕТ", 2.0)
toggle("nav_l", 112, 36, "АНО: navigation lights, bright, off, or dim", ["100%", "ОТКЛ", "10%"], 1, hide=True, tip="white"); TG(112, 20, "АНО 100%", 1.7); TG(112, 51, "10%", 1.7); toggle("flash", 148, 36, "МИГ: the lights blink", ON, 1, hide=True, tip="white"); TG(148, 20, "МИГ", 1.8)
knob("lt_map", 112, 84, "КАРТА: lamp over the navigator's map", 0, 7, "black", None, None); TG(112, 68, "КАРТА", 1.8); knob("lt_nav", 148, 84, "Brightness of the navigator's lamps", .8, 7, "black", None, None); TG(148, 68, "ЛАМПЫ", 1.8)
RC.board("r_cam", 4, 292, 172, 150, "Camera control", .008, (62, 64, 66), "CONSOLE")
item("hat", "tv_slew", 120, 60, "КНЮППЕЛЬ: moves the camera's cross. The computer turns it here"); text(120, 34, "КНЮППЕЛЬ", 2.4)
toggle("tv_track", 24, 36, "СЛЕЖЕНИЕ: the camera holds the target by itself", ["АВТ", "РУЧН"], 0, size=2.0, gap=11, tip="white"); toggle("tv_neg", 54, 36, "ПОЛЯРНОСТЬ: light targets dark and dark ones light", ["ПОЗ", "НЕГ"], 0, size=2.0, gap=11, tip="white")
nut("tv_reset", 86, 36, "АРРЕТИР: the camera looks straight ahead again", 9); text(86, 22, "АРРЕТ", 2.0)
rotary("tv_code", 38, 104, "КОД ЛАЗЕРА: the laser's code", [str(k) for k in range(1, 7)], 0, -100, 40, 10, "pointer", size=2.2); text(38, 134, "КОД ЛАЗЕРА", 2.2); nut("lz_test", 86, 104, "КОНТРОЛЬ ЛАЗЕРА: tests the laser", 9); text(86, 90, "КОНТР", 2.0)
RC.board("r_card", 4, 446, 172, 122, "Card: channels", .004, (222, 220, 208), "", res=2.4)
text(86, 9, "КАНАЛЫ РСБН / ПРМГ", 3.4); line((6, 16), (166, 16)); line((86, 16), (86, 116))
for _k, (_a, _b) in enumerate((("1 ТЕМПЛИН", "37 / 12"), ("2 БРАНД", "14 / 08"), ("3 ВЕЛЬЦОВ", "22 / 05"), ("4 ДЕБИН", "31 / 16"), ("5 ГРОССЕНХ", "09 / 03"), ("6 АЛЬТЕНБ", "18 / 11"), ("7 НОБИТЦ", "26 / 07"))):
    text(46, 25 + 14 * _k, _a, 3.2); text(126, 25 + 14 * _k, _b, 3.2)
RC.board("r_azs", 4, 572, 172, 170, "Circuit breakers (АЗС)", .004, (76, 99, 96), "CONSOLE")
for _k, _s in enumerate(("НАСОС 1", "НАСОС 2", "ШАССИ", "КРЫЛО", "САУ", "БЦВС", "ИКВ", "ОРИОН", "РПО", "КАЙРА", "СПО", "ГЕРАНЬ", "АСО", "ПОЖАР", "СВЕТ", "РАДИО")):
    breaker("cb_%d" % _k, 26 + 40 * (_k % 4), 22 + 40 * (_k // 4), _s, size=2.0)
RW = Face(D(5.60, .545, .7485), -90, 0)
RW.board("r_wall", 0, 0, 480, 130, "Navigator's wall", .003, (91, 114, 111), "CONSOLE", res=1.6)
cur()["boxes"].append((90, 60, 46, 46)); fits((90, 60)); TG(90, 92, "СВЕТИЛЬНИК", 2.2); fill(300, 64, 170, 86, (206, 202, 186))
for _k, _s in enumerate(("ВЗЛЕТ   16°  ЗАКР 34", "М<0,8   35°", "М<1,2   45°", "МАКС    69°")):
    text(300, 32 + 17 * _k, _s, 4.0, (30, 30, 32))
item("pull", "can_jett2", 200, 60, "СБРОС ФОНАРЯ, the navigator's handle (kept from working here)", look="pinflag", pos=["IN", "OUT"], start=0, travel=.012)

BOX = Face(D(5.628, .702, -.655), 72, 8)
BOX.board("l_box", 0, 0, 92, 58, "Night lights, pilot", .016, (92, 60, 58), "CONSOLE", shape=[(6, 0), (86, 0), (92, 6), (92, 52), (86, 58), (6, 58), (0, 52), (0, 6)])
knob("lt_panel", 27, 18, "ПУЛЬТЫ: red light on the panels", 0, 7.5, "black", None, None); knob("lt_inst", 65, 18, "ПРИБОРЫ: red light on the instruments", 0, 7.5, "black", None, None); text(27, 5.5, "ПУЛЬТЫ", 2.0, (230, 226, 214)); text(65, 5.5, "ПРИБОРЫ", 2.0, (230, 226, 214))
for _k, (_i, _n) in enumerate((("lt_con", "ПУЛЬТЫ БОРТ: red light on the consoles"), ("spo_brt", "СПО: brightness of the threat warner"), ("lt_warn", "ЛАМПЫ: brightness of the warning lamps"))):
    knob(_i, 18 + 28 * _k, 43, _n, .8 if _k else 0, 6, "grey", None, None)

# --- hung from the top of the post between the windscreens: clock and compass
TOP = Face(D(5.500, 1.268, -.036), 0, -12)
TOP.board("clock", 0, 0, 72, 72, "Clock (АЧС-1)", .010, (30, 31, 32), "INST", shape=eight(0, 0, 72, 72, 14), thick=26)
dial("clk_m", 36, 36, 29, "CLOCK (АЧС-1): your phone's time", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.82); item("needle", "clk_h", 36, 36, "Clock", r=29, length=.54, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
item("needle", "clk_s", 36, 36, "Clock", r=29, length=.86, look="small", cal=((0, 0), (60, 360)), drive="clk_s", up=-1.0); nut("clk_l", 7.5, 64.5, "Clock: sets the stopwatch back", 6, (170, 40, 34)); nut("clk_r", 64.5, 64.5, "Clock: starts and stops the stopwatch", 6, (222, 220, 206))
TOP.board("kip", 78, 8, 44, 52, "Magnetic compass", .010, (30, 31, 32), "INST", thick=26); item("compass", "mag", 22, 27, "Magnetic compass (КИ-13): works without power", r=17)

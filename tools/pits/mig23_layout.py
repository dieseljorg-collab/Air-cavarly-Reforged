"""Every panel, switch, knob, lamp and dial of the MiG-23M's cockpit (game id mig23), as data (see sheet.py).

Turquoise panels, Russian lettering, metric instruments, one R-29-300, the lever that stands for the wings, and the
ASP-23D sight, whose glass also shows the radar's picture: there is no separate scope. Places were read off photographs of
museum aircraft (looked at only). The names you read when you touch something are English. Guesses: exact millimetres, the
small print, what stands on the rear of both walls, and a few places moved so that a phone can show them.
"""
import math

import sheet
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur
from soviet_words import TG, Face, dot, fill, frame_line, nut
from mig_words import (B_ARC, BLK, G_ARC, IVORY, ON, R_ARC, YEL, capbut, hoop, jewel, lampset, lights, ring, rivets, toggle)

sheet.SCALE[0] = 1.10
LIGHTS = ["", "INST", "PANEL", "CONSOLE"]
SHEET = (64, 64)
X0, GROUND = 8.7, 1.78
TEAL = (26, 104, 100)                     # greener and brighter than the MiG-21's
WIDTH = .320                              # half the cockpit's width between the walls


def D(x, y, s=0.0):
    """x aft from the foot of the nose probe, y up, s to starboard: the frame of tools/jets/mig23.py."""
    return (s, X0 - x, y + GROUND)


def board(f, id, u, v, w, h, name="", lift=.003, base=TEAL, light="CONSOLE", shape=None, screwed=True, **kw):
    p = f.board(id, u, v, w, h, name, lift, base, light, shape, **kw)
    p["ink"] = None                       # light letters on turquoise too
    p["screwed"] = screwed and not shape
    return p


def cap(id, u, v, name, r=6, col=(40, 118, 114), **kw):
    capbut(id, u, v, name, r, col, **kw)


def near(u, v, r, *deg):
    """The little turquoise lights round a dial: degrees clockwise from the top."""
    lights(*[(u + (r + 7) * math.sin(math.radians(a)), v - (r + 7) * math.cos(math.radians(a))) for a in deg])


def extra(id, u, v, name, r, cal, **kw):
    """One more needle on a dial."""
    item("needle", id, u, v, name, r=r, cal=cal, **{"up": -1.1, **kw})


# --- FRONT. u runs from the middle of the aircraft, millimetres --------------------------------------------------------------
SHELF, MAIN, PED = Face(D(3.580, .792), 0, 7), Face(D(3.580, .650), 0, 8), Face(D(3.626, .378), 0, 5)
RED1, AMB1 = (1, .13, .06), (1, .62, .10)

# the shelf, left: angle of attack, load, the radar's own panel
board(SHELF, "s_left", -290, 0, 186, 142, "Angle of attack, load", .004, light="INST", shape=[(0, 78), (160, 2), (186, 0), (186, 142), (0, 142)])
dial("aoa", 144, 40, 25, "УГОЛ АТАКИ: angle of attack, degrees. Stay out of the red", ((-5, 190), (0, 212), (10, 265), (20, 318), (30, 368), (40, 420)), {-5: "-5", 0: "0", 10: "10", 20: "20", 30: "30", 40: "40"}, 1, 10, ("УГОЛ", "АТАКИ"), arcs=((22, 27, YEL), (27, 40, R_ARC)))
dial("gmeter", 146, 105, 25, "УСКОРЕНИЕ: load in g", ((-2, -62), (0, 0), (10, 268)), {k: str(k) for k in range(-2, 11, 2)}, .5, 2, ("УСКОР",), arcs=((7.5, 10, R_ARC),))
item("redcap", "mc", 178, 10, "СОРЦ, the master warning: look at the red lamps on the right. Press to reset", w=11, h=11, lamp="MASTER_CAUTION", glow=RED_)
TG(108, 62, "ПОВТ\nЗАХОД", 1.5); cap("go_round", 108, 77, "ПОВТ ЗАХОД: the autopilot climbs away for another approach", 6)
TG(108, 92, "ДЕМП-\nФЕР", 1.5); cap("damp_b", 108, 107, "ДЕМПФЕР: switches the dampers on again after they were cut", 6); jewel("DAMP_L", 108, 128, GRN, "ДЕМПФЕР: the dampers work", 4)
lights((118, 33), (176, 72), (178, 133))
board(SHELF, "rdr", -286, 36, 92, 102, "Radar (РП-23), what it looks at", .010, BLK, "PANEL", shape=[(0, 46), (86, 4), (92, 8), (92, 102), (0, 102)])
rotary("rdr_dh", 64, 34, "ΔH: is the target above or below you? Turns the radar's beam up or down, kilometres", ["-4", "-2", "0", "2", "4", "6"], 2, degs=[-110, -66, -22, 22, 66, 110], r=9, look="pointer", size=1.9, rl=14.5); text(34, 38, "ΔH", 2.6)
knob("rdr_gain", 30, 56, "УС Т: how sensitive the heat seeker's eye is", .5, 6, "black", None, None); text(30, 46, "УС Т", 1.8)
toggle("rdr_zone", 66, 76, "ЗОНА: turns the beam to the left, straight ahead or to the right", ["ЛЕВ", "ПРЯМО", "ПРАВ"], 1, side=True, tip="white"); text(66, 59, "ЗОНА  Р·СТР  Т", 1.8); text(54, 71, "Л", 2.0); text(78, 71, "П", 2.0)
toggle("rdr_strobe", 13, 68, "СТРОБ: the gate picks the nearest target by itself, or stays shut", ["СТРОБ", "ВЫК"], 0, tip="white"); text(14, 55, "СТРОБ", 1.7); text(13, 80, "ВЫК", 1.7)
rotary("rdr_noise", 40, 86, "АПП / ПП: against jammers (АПП), against chaff (ПП), or plain", ["АПП", "0", "ПП"], 1, degs=[-50, 0, 50], r=6, look="pointer", size=1.7, rl=10.5)
nut("rdr_drop", 14, 92, "СБР: lets the target go", 6, (120, 50, 42)); text(25, 97, "СБР", 1.7)

# the shelf, right: the air intakes, the wings, the weapons' panel
board(SHELF, "s_right", 104, 0, 186, 142, "Wings, intakes, weapons", .004, light="INST", shape=[(0, 0), (26, 2), (186, 78), (186, 142), (0, 142)])
dial("cone_i", 36, 58, 18, "КЛИН: how far the ramps in the intakes are out, per cent x10. They move above 1.2 times the speed of sound", ((0, 210), (100, 510)), {0: "0", 20: "2", 40: "4", 60: "6", 80: "8", 100: "10"}, 5, 20, ("x10%",))
TG(72, 38, "СРО", 1.7); jewel("SRZO_2", 72, 48, GRN, "СРО: a friend's question was answered", 4); cap("ident", 72, 64, "СРО ОПОЗН: asks the target whether it is a friend. Hold it", 5.5)
SWEEP = ((16, 62), (30, 92), (45, 122), (60, 152), (72, 182))
board(SHELF, "wing_g", 114, 80, 72, 60, "Sweep of the wings and the limits that go with it", .009, (24, 25, 26), "INST", shape=[(10, 0), (62, 0), (72, 10), (72, 50), (62, 60), (10, 60), (0, 50), (0, 10)])
text(21, 9, "2.35", 3.0); text(52, 8, "1400", 3.0); text(21, 16, "М", 2.6); text(64, 15, "V", 2.6)
dial("wing_i", 34, 34, 25, "СТРЕЛОВИДНОСТЬ: how far the wings are swept, 16 to 72 degrees (broad needle). The small ones: fastest Mach number and speed allowed", SWEEP, {16: "16", 30: "30", 45: "45", 60: "60", 72: "72"}, 0, 0, (), length=.80)
cur()["dials"][-1]["bare"] = True; cur()["items"][-1]["up"] = 1.4
extra("lim_m", 16, 32, "М: the fastest Mach number for this sweep, 0.8 to 2.35", 12, ((.8, 160), (2.35, 30)), look="small", length=.9, up=.8, bare=True); extra("lim_v", 52, 21, "V: the fastest speed for this sweep, 900 to 1400 km/h", 9.5, ((900, 200), (1400, 330)), look="small", length=.9, up=.8, bare=True)
board(SHELF, "wpn", 188, 32, 98, 106, "Weapons", .010, BLK, "PANEL", shape=[(0, 10), (8, 8), (98, 50), (98, 106), (0, 106)])
rotary("chan", 32, 42, "РЕЖИМ: which eye leads the sight. Т: the heat seeker (ТП-23), nobody notices it. Р: the radar", ["Т", "Р·Т", "Р", "ТV"], 2, degs=[-60, -20, 20, 60], r=9, look="pointer", size=2.0, rl=14)
toggle("close", 64, 58, "БСВ-СЦ / БСМВ: far targets, or close combat straight ahead", ["БСВ-СЦ", "БСМВ"], 0, tip="white"); text(64, 46, "БСВ-СЦ", 1.7); text(64, 70, "БСМВ", 1.7)
rotary("rdr_pwr", 17, 78, "РАДИОЛОК: the radar sends (ИЗЛ), gets warm (ЭКВ), or is off", ["ИЗЛУЧ", "ПОДГОТ", "ВЫКЛ"], 2, degs=[-40, 20, 140], r=7, look="pointer", hide=True); text(7, 66, "ИЗЛ", 1.8); text(28, 68, "ЭКВ", 1.8); text(22, 92, "ВЫК", 1.8)
toggle("asp_auto", 47, 86, "АВТ / РУЧН: the distance comes from the radar, or from the grip", ["АВТ", "РУЧ"], 0, tip="white"); text(47, 74, "АВТ", 1.7); text(47, 99, "РУЧН", 1.7)
toggle("pps_zps", 80, 82, "ППС / ЗПС: the target comes towards you, or you are behind it", ["ППС", "ЗПС"], 0, tip="white"); text(80, 70, "ППС", 1.7); text(80, 94, "ЗПС", 1.7)

# the threat warner stands by itself beside the shelf, on a bracket of the windscreen's bow
BOW = Face(D(3.700, .766, -.300), 12, 4)
board(BOW, "spo", 0, 0, 50, 52, "Threat warner (СПО-10)", .003, light="INST", thick=4)
dial("spo_d", 25, 26, 20, "СПО-10 threat warner: the lamp on the side from which a radar looks at you. It blinks while it searches and stays lit when it follows you", ((0, 0), (1, 1)), {}, 0, 0, ())
cur()["items"].pop()                                      # its face only
cur()["over"] = [([(25 + x, 26 + y) for x, y in ((0, -9), (1.4, -5), (1.6, -2), (8, 3), (8, 4.6), (1.6, 3.2), (1.3, 7), (4, 9), (-4, 9), (-1.3, 7), (-1.6, 3.2), (-8, 4.6), (-8, 3), (-1.6, -2), (-1.4, -5), (0, -9))], .8)]
for _i, _x, _y, _n in (("SPO_FL", -11, -10, "front left"), ("SPO_FR", 11, -10, "front right"), ("SPO_RL", -11, 10.5, "rear left"), ("SPO_RR", 11, 10.5, "rear right")):
    dot(_i, 25 + _x, 26 + _y, 3.4, AMB1, "СПО-10: a radar looks at you from the " + _n)

# --- the sight (АСП-23Д) stands out of the shelf; what carries it is in build_mig23.py ------------------------------------------
ASP = Face(SHELF.at(-100, 4, .062), 0, 6)
board(ASP, "asp_s", 34, 36, 132, 26, "Distance to the target", .002, (40, 34, 32), "PANEL", shape=[(14, 0), (118, 0), (132, 22), (128, 26), (4, 26), (0, 22)], thick=10)
for _k in range(11):
    _x = 21 + 9 * _k
    line((_x, 9), (_x, 13), w=.5); line((_x + 4.5, 10.5), (_x + 4.5, 13), w=.35)
    if _k % 2 == 0: text(_x, 5.5, str(_k), 2.4)                          # noqa: E701
line((17, 13), (115, 13), w=.5); text(12, 20, "КМ", 2.0)
item("needle", "asp_d", 66, 19, "ДАЛЬНОСТЬ: distance to the target in kilometres", r=45, length=.10, look="bar_v", cal=((0, -1), (10, 1)), slide=(1, 0), drive="asp_d", up=1.2, col="RedPaint")
board(ASP, "asp_l", 0, 62, 32, 76, "Sight, left", .012, BLK, "PANEL", shape=[(3, 0), (32, 0), (32, 76), (3, 76), (0, 72), (0, 4)], thick=40)
lamp("CUE_L", 16, 12, 14, 13, None, (1, .34, .08), "ПУСК: steady, the missile may leave; blinking, the ground or the target is too near")
text(16, 22, "БАЗА  R", 1.9); rotary("hud_base", 16, 37, "БАЗА: the wings of the target, 8, 12 or 20 metres", ["8", "12", "20"], 1, degs=[-50, 0, 50], r=7, look="pointer", size=1.9, rl=11)
toggle("asp_gyro", 16, 62, "ГИРО / НЕПОДВ: the moving mark swims with the target, or only the fixed cross is there", ["ГИРО", "НЕПОДВ"], 0, tip="white"); text(16, 50, "ГИРО", 1.8); text(16, 73, "НЕПОДВ", 1.8)
board(ASP, "asp_r", 168, 62, 32, 76, "Sight, right", .012, BLK, "PANEL", shape=[(0, 0), (29, 0), (32, 4), (32, 72), (29, 76), (0, 76)], thick=40)
lamp("CUE_R", 16, 12, 14, 13, None, (1, .34, .08), "ПУСК: steady, the missile may leave; blinking, the ground or the target is too near")
text(16, 22, "УГЛЫ", 2.0); knob("asp_vert", 16, 34, "УГЛЫ: moves the sight's cross up or down", .5, 8, "round", None, None); knob("net_brt", 16, 59, "СЕТКА: brightness of the fixed cross", .6, 8, "round", None, None); text(16, 72.5, "СЕТКА", 2.0)
POD = Face(ASP.at(200, -4, .004), 0, 0)
board(POD, "asp_p", 0, 0, 32, 32, "Sight, brightness", .004, BLK, "PANEL", shape=ring(20, 16, 16, 16), thick=44)
knob("hud_brt", 16, 16, "ВКЛЮЧ / ВЫКЛ: lights the sight's glass, further round is brighter", 0, 11, "round", None, None)

# --- main panel ---------------------------------------------------------------------------------------------------------------
P0 = -291
board(MAIN, "m_air", -291, 2, 98, 240, "Speed and height", .004, light="INST", screwed=False)
IAS = tuple((k * 100, k * 36) for k in range(0, 11)) + ((1500, 540),)
dial("ias", 46, 42, 33, "AIRSPEED (УС-1600), km/h x100: once round is 1000, the window counts them", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(0, 10)}, 20, 100, ("СКОРОСТЬ",), drive="ias_r"); window("ias_k", 46, 32, (0,), "ias_k", 4.2, 6.0)
dial("alt", 48, 118, 32, "ALTIMETER (ВДИ-30), metres x100: the small dial counts the kilometres", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt_m")
cur()["dials"].append(dict(id="alt_s", u=48, v=118, r=15, cal=((0, 0), (30, 360)), labels={0: "0", 5: "5", 10: "10", 15: "15", 20: "20", 25: "25"}, minor=1, major=5, title=(), arcs=(), ring=None, bare=True))
extra("alt_kmn", 48, 118, "Height, kilometres", 15, ((0, 0), (30, 360)), length=.82, look="white", drive="alt_kmf", up=-2.8)
knob("baro_set", 14, 152, "Altimeter: pressure on the ground", .5, 5, "black", None, None); window("baro", 48, 102.5, (2, 1, 0), "baro", 2.6, 4.0)
dial("mach", 50, 192, 32, "TRUE SPEED, thousands of km/h (broad needle), and MACH number (thin needle)", ((.6, 0), (3.0, 330)), {.6: ".6", 1.0: "1", 1.4: "1.4", 1.8: "1.8", 2.2: "2.2", 2.6: "2.6", 3.0: "3"}, .1, .4, ("V.С.т", "М"), drive="tas_k", length=.7); extra("mach_n", 50, 192, "MACH number", 32, ((.6, 0), (3.0, 330)), length=.86, look="small", drive="mach", up=-1.2)
fill(50, 233, 40, 9, IVORY); text(50, 233, "ПОПРАВКИ  0  -5  +5", 1.5, (30, 32, 36))
near(46, 42, 33, 48); near(48, 118, 32, 52, -130); near(50, 192, 32, 50)
# attitude and course
board(MAIN, "m_gyro", -190, 2, 102, 240, "Attitude and course", .004, light="INST", screwed=False)
TG(50, 5.5, "ТОРМ ПЕРЕДНЕГО КОЛЕСА", 1.4)
item("lever", "pbrake", 86, 12, "ТОРМОЗ ПЕРЕДНЕГО КОЛЕСА: the nose wheel's brake, holds the aircraft while the engine starts. ВЫКЛ before you taxi", look="brake_arm", pos=["ВКЛ", "ВЫКЛ"], start=0, swing=(-20, 25))
board(MAIN, "i_adi", -187, 17, 96, 96, "Attitude", .012, (24, 25, 26), "INST", shape=[(12, 0), (84, 0), (96, 14), (96, 84), (84, 96), (12, 96), (0, 84), (0, 14)])
item("adi_ball", "adi", 48, 47, "ATTITUDE (КПП): the band behind shows how far the nose is up or down", r=41, ratio=1.7, bare=True, drive="c_"); item("bird", "bank", 48, 47, "ATTITUDE: the little aeroplane banks as you do", r=41, cal=((-180, -180), (180, 180)), drive="bank")
item("needle", "ils_v", 48, 47, "Steering bar: fly towards it", r=32, length=.62, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.6, col="Yellow"); item("needle", "ils_h", 48, 47, "Glide slope bar: fly towards it", r=32, length=.62, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.2, col="Yellow")
item("flag", "att_flag", 25, 22, "АГ: the gyro has no power, or still runs up", w=9, h=7, legend="АГ", drive="att_flag")
cap("adi_cage", 9, 88, "АРРЕТИР: cages the gyro, the horizon settles quickly. Hold it", 3.8, (150, 40, 36)); knob("adi_trim", 87, 88, "Attitude: moves the pitch band up or down", .5, 4, "black", None, None)
board(MAIN, "i_hsi", -187, 116, 96, 96, "Course", .010, (18, 19, 20), "INST", shape=[(14, 0), (82, 0), (96, 14), (96, 82), (82, 96), (14, 96), (0, 82), (0, 14)])
item("hsi_card", "hsi", 48, 48, "COURSE (НПП): the card turns with the aircraft", r=42, plain=True)
item("needle", "hsi_crs", 48, 48, "Course set (ЗК)", r=38, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs"); item("needle", "hsi_brg", 48, 48, "Bearing to the beacon or the radio station", r=39, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", 48, 25, "К: compass without power, or the gyro still runs up", w=8, h=6, legend="К", drive="hsi_flag"); knob("hsi_crsk", 88, 88, "ЗК: sets the course arrow", 0, 5.5, "black", None, None); text(80, 92, "ЗК", 1.8)
board(MAIN, "trimp", -188, 215, 98, 28, "Trim", .008, light="INST")
toggle("rud_trim", 26, 17, "ТРИММ ЭФФ: pitch trim forward, back, or by itself", ["ПИКИР", "НЕЙТР", "КАБРИР"], 1, side=True); TG(26, 5.5, "ТРИММ. ЭФФ", 1.4); toggle("yaw_trim", 62, 17, "ТРИММ РН: rudder trim left, right, or by itself", ["ЛЕВ", "НЕЙТР", "ПРАВ"], 1, side=True); TG(62, 5.5, "ТРИММ. РН", 1.4)
jewel("T4_TRIM", 88, 17, GRN, "ТРИММЕР: the trim stands in the middle", 3.6)
# the middle: the white stripe that the stick is held to when she spins
board(MAIN, "m_mid", -85, 2, 196, 240, "Middle of the panel", .004, light="INST", screwed=False)
fill(85, 66, 13, 128, (158, 158, 150))
fill(19, 54, 30, 50, BLK); cap("ksi_sync", 19, 43, "СОГЛАС М КУРСА: brings the compass in line with the magnetic one. Hold it", 6.5); text(19, 56, "СОГЛАСОВ\nМ КУРСА", 1.5); jewel("ARR", 19, 70, RED_, "АРРЕТИР: the gyros of attitude and course still run up", 4)
window("dme", 54, 50, (2, 1, 0), "way_km", 6.0, 8.4); TG(54, 39, "ДАЛЬН  КМ", 1.6)
jewel("MARKER", 66, 72, GRN, "МАРКЕР: you pass over a beacon", 4); TG(50, 72, "МАРКЕР", 1.4)
DA = ((-200, -250), (-100, -202), (-50, -170), (-20, -138), (-10, -118), (0, -90), (10, -62), (20, -42), (50, -10), (100, 22), (200, 70))
dial("vsi", 44, 124, 33, "CLIMB AND TURN (ДА-200): climb in metres a second", DA, {k: str(abs(k)) for k in (-200, -100, -20, 0, 20, 100, 200)}, 10, 50, ())
extra("turn", 44, 124, "Rate of turn", 33, ((-1, -28), (1, 28)), length=.70, look="turn", drive="turn", up=-1.2, col="Yellow"); cur()["tubes"] = [(44, 147, 26, 6)]
item("needle", "slip", 44, 147, "Slip ball: keep it in the middle", r=13, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=-2.6); near(44, 124, 33, -48, 48)
RALT = ((0, -126), (20, -96), (40, -62), (60, -24), (100, 14), (200, 52), (300, 78), (400, 100), (600, 132))
dial("ralt", 44, 200, 30, "RADAR ALTIMETER (РВ-4), metres above the ground", RALT, {k: str(k) for k in (0, 20, 40, 60, 100, 200, 300, 400, 600)}, 0, 0, ("МЕТРЫ", "ВЫСОТА"))
extra("ra_bugn", 44, 200, "The height it warns you at", 30, RALT, look="tick", length=1, drive="ra_bug", up=-2.4); jewel("RA_LOW", 10, 224, RED_, "ОПАСН ВЫСОТА: you are below the height set on the radar altimeter", 4.2); TG(21, 234, "ОПАСН ВЫС", 1.4)
toggle("crs_auto", 164, 49, "АВТОМ / РУЧН: the course arrow turns to the beacon by itself, or stands where ЗК puts it", ["АВТОМ", "РУЧН"], 0, side=True, tip="white"); cur()["fills"].append((164, 54, 48, 28, BLK)); text(149, 59, "АВТОМ", 1.5); text(179, 59, "РУЧН", 1.5); text(164, 65, "КУРС ЗАДАН", 1.6)
fill(114, 62, 46, 50, (160, 158, 148)); _q = (40, 34, 26)
for _k, _a in enumerate(("ОТРЫВ   300 КМ/Ч", "ПОСАДКА 260 КМ/Ч", "ЗАКР  16°  ДО 600", "45°  ДО 1200", "72°  СВЫШЕ М 1")):
    cur()["text"].append((93, 43 + 9.5 * _k, _a, 2.2, _q, 0, "lm"))
# the lamps of what hangs where
fill(143, 112, 94, 42, BLK)
lampset([("L_RDY", "ГОТ", GRN, "ГОТОВ: the chosen weapon is ready"), ("W_R1", "К-23 Л", GRN, "An R-23 hangs under the left wing"), ("W_R2", "К-23 П", GRN, "An R-23 hangs under the right wing"), ("W_TANK", "БАК ПУСТ", AMB, "ПОДВЕСНОЙ БАК: the tank under the belly is empty"),
         ("W_GUN", "ПУШКА", GRN, "GUN: loaded and ready"), ("W_M1", "К-60 Л", GRN, "An R-60 hangs under the belly, left"), ("W_M2", "К-60 П", GRN, "An R-60 hangs under the belly, right"), ("P_SS", "ЗАХВАТ", GRN, "ЗАХВАТ: the missile has its target")], 110, 104, 20, 13, 4, 22.2, 16.5, 2.4)
dial("hyd_g", 100, 160, 20, "ГИДРО: pressure of the main system (broad) and the boosters' one (thin), kg/cm² x100. 210 is right", ((0, -120), (300, 120)), {0: "0", 100: "1", 200: "2", 300: "3"}, 20, 100, ("x100",), arcs=((180, 215, G_ARC),)); extra("hyd_b", 100, 160, "ГИДРО, boosters", 20, ((0, -120), (300, 120)), look="small", length=.86)
dial("brk_p", 144, 160, 17, "ТОРМОЗА: pressure in the wheel brakes, kg/cm²", ((0, -130), (16, 130)), {0: "0", 4: "4", 8: "8", 12: "12", 16: "16"}, 1, 4, ("ТОРМОЗ",), arcs=((7, 11, B_ARC), (11, 16, R_ARC)))
dial("air_p", 178, 176, 15, "ВОЗДУХ: compressed air for brakes, canopy and gun (broad), and for emergencies (thin), kg/cm² x10", ((0, -130), (20, 130)), {0: "0", 5: "5", 10: "10", 15: "15", 20: "20"}, 1, 5, ("ВОЗДУХ",), arcs=((11, 15, G_ARC),)); extra("air_e", 178, 176, "ВОЗДУХ АВАР: the spare bottle, kg/cm² x10", 15, ((0, -130), (20, 130)), look="small", length=.86)
TG(96, 192, "АВАР СБРОС\nПОДВЕСОК", 1.5); toggle("jett", 96, 212, "АВАР СБРОС ПОДВЕСОК: throws off what hangs under the wings and the belly (guarded)", ["СБРОС", "ОТКЛ"], 1, tip="guard")
lights((130, 196), (130, 226), (164, 212))
# engine: speed, gas, fuel
board(MAIN, "m_eng", 114, 2, 180, 240, "Engine and fuel", .004, light="INST", screwed=False)
RPM = ((0, 65), (20, 115), (40, 170), (60, 232), (80, 290), (100, 365), (110, 400))
dial("rpm1", 46, 46, 37, "ОБОРОТЫ: the engine's two spools, per cent. Needle 2 is the high pressure one, needle 1 the low pressure one", RPM, {0: "0", 20: "20", 40: "40", 60: "60", 80: "80", 100: "100%"}, 2, 10, ("ОБОРОТЫ",), arcs=((94, 101, B_ARC), (101, 104, YEL), (104, 109, R_ARC)), drive="rpm_hp"); extra("rpm2", 46, 46, "ОБОРОТЫ: the low pressure spool, per cent", 37, RPM, length=.62, look="white", drive="rpm_lp", up=-1.0)
fill(50, 126, 92, 62, BLK)
TAB = [("T_FIRE", "ПОЖАР", RED1, "FIRE in the engine"), ("T_OIL", "МАСЛО", RED1, "МАСЛО: the engine's oil pressure is low"), ("T_RES", "РАСХ БАК", RED1, "РАСХОДНЫЙ БАК: the last tank runs empty"), ("F_450", "600 Л", RED1, "ОСТАТОК 600 Л: 600 litres left, land"),
       ("T_HYO", "ГИДРО\nОСН", RED1, "ГИДРО ОСН: the main hydraulic pressure is lost"), ("T_HYB", "ГИДРО\nБУСТ", RED1, "ГИДРО БУСТ: the boosters lose their hydraulic pressure"), ("T_GENP", "ГЕНЕР\n=", RED1, "ГЕНЕРАТОР =: no direct current"), ("T_GENX", "ГЕНЕР\n~", RED1, "ГЕНЕРАТОР ~: no alternating current"),
       ("T_CAN", "ФОНАРЬ", RED1, "ФОНАРЬ: the canopy is not locked"), ("T_WING", "СТРЕЛ\n16°", RED1, "Too slow for swept wings: they must come forward to 16 degrees"), ("T_IGN", "ЗАПУСК", AMB1, "ЗАПУСК: the turbine starter works"), ("T_AB", "ФОРСАЖ", AMB1, "ФОРСАЖ: the afterburner burns")]
lampset(TAB, 17, 107, 20, 15, 4, 22, 18.5, 2.5, (44, 34, 30))
dial("egt", 34, 196, 30, "ТЕМПЕРАТУРА: the engine's gas, C x100. About 400 at idle, 800 at full power", ((200, -130), (400, -70), (600, -6), (800, 62), (1000, 130)), {k * 100: str(k) for k in range(2, 11, 2)}, 20, 100, ("x100°C",), arcs=((800, 860, YEL), (860, 1000, R_ARC)))
dial("fuel_l", 110, 196, 34, "ТОПЛИВО: fuel inside, litres x1000", ((0, 205), (2, 268), (4, 360), (6, 450), (8, 515)), {k: str(k) for k in range(9)}, .2, 1, ("x1000 Л",), arcs=((0, .8, R_ARC),)); item("fuelcap", "fuel_cap", 110, 196, "Fuel gauge", r=7.5)
fill(133, 66, 60, 84, BLK)
TAB2 = [("T_NOZ", "СОПЛО", AMB1, "СОПЛО: the nozzle is open"), ("F_TANK", "ПОДВ БАК", GRN, "The tank under the belly is empty"), ("T_WFWD", "КРЫЛО 16", GRN, "КРЫЛО 16°: the wings are forward"), ("F_1", "1 БАК", GRN, "The first tank is empty"),
        ("T_WAFT", "КРЫЛО 72", GRN, "КРЫЛО 72°: the wings are right back"), ("F_3", "3 БАК", GRN, "The third tank is empty"), ("T4_CONE", "КЛИН", GRN, "КЛИН: the ramps in the intakes are out"), ("T4_ARU", "АРУ ПОС", GRN, "АРУ: the tailplane has its full travel, for landing"),
        ("T_G", "ПЕРЕГР", AMB1, "ПЕРЕГРУЗКА: too many g, ease off"), ("T4_MRK", "ПРИВОД", (1, 1, .9), "ПРИВОД: you pass over a beacon")]
lampset(TAB2, 119, 34, 25, 12, 2, 28, 15.5, 2.5)
toggle("lt_day", 104, 126, "ДЕНЬ / НОЧЬ: signal lamps bright or dim", ["ДЕНЬ", "НОЧЬ"], 0, side=True, tip="white"); TG(104, 115, "ДЕНЬ - НОЧЬ", 1.5); cap("lamp_test", 142, 126, "КОНТРОЛЬ: hold it, every lamp must light", 7, (40, 40, 42)); TG(142, 114, "КОНТР ЛАМП", 1.5)
dial("oil_p", 156, 154, 15, "МАСЛО: oil pressure, kg/cm². 3 to 4 is right, at least 1 at idle", ((0, -130), (8, 130)), {0: "0", 2: "2", 4: "4", 6: "6", 8: "8"}, .5, 2, ("МАСЛО",), arcs=((1, 4.5, G_ARC), (0, 1, R_ARC)))
dial("volt", 158, 196, 13, "VOLTMETER, volts x10", ((0, -120), (30, 120)), {0: "0", 10: "1", 20: "2", 30: "3"}, 2, 10, ("V",), arcs=((24, 29, G_ARC),))
near(46, 46, 37, -42, 128); near(34, 196, 30, 50); near(110, 196, 34, -44); lights((90, 10), (172, 10), (158, 222))

# --- pedestal -----------------------------------------------------------------------------------------------------------------
board(PED, "ped1", -70, 2, 140, 108, "Weapons", .005, light="PANEL")
rotary("wsel", 62, 54, "ВАРИАНТ: what the trigger fires. ГШ: the gun, К-23: the big missiles, К-60: the small ones. Nothing hangs for the other two", ["ГШ-23", "К-23", "К-60", "НРС", "АБ"], 0, degs=[-120, -60, 0, 60, 120], r=17, look="pointer", size=2.9, rl=27); line(*[(62 + 42 * math.cos(a * math.tau / 40), 54 + 42 * math.sin(a * math.tau / 40)) for a in range(41)], w=.5)
toggle("fuse", 122, 26, "ВЗРЫВ / НЕВЗРЫВ: whether what is thrown off explodes (guarded)", ["ВЗРЫВ", "НЕВЗРЫВ"], 1, tip="guard"); TG(120, 7, "ВЗРЫВ", 1.5)
toggle("pvd_main", 114, 72, "ОБОГРЕВ ПВД ОСН: heat for the main pitot tube and the windscreen", ON, 1); TG(112, 52, "ПВД\nОСН", 1.5); toggle("pvd_side", 130, 72, "ОБОГРЕВ ПВД РЕЗ: heat for the spare pitot tube", ON, 1); TG(130, 52, "ПВД\nРЕЗ", 1.5); lights((10, 96), (130, 98))
board(PED, "ped2", -70, 114, 140, 76, "Cabin pressure, danger height", .005, light="PANEL")
dial("cab_h", 34, 38, 25, "КАБИНА: height of the cockpit's air in kilometres, and its pressure over the outside (small needle)", ((0, -135), (18, 135)), {k: str(k) for k in range(0, 19, 3)}, 1, 3, ("КМ",)); extra("cab_p", 34, 38, "КАБИНА: its pressure over the outside, kg/cm²", 25, ((0, 200), (.4, 160)), length=.5, look="small")
rotary("ra_set", 100, 40, "ОПАСНАЯ ВЫСОТА: the height the radar altimeter warns you at, metres", ["ВЫКЛ", "50", "100", "150", "200", "250", "300", "400"], 2, degs=[-130, -95, -60, -25, 10, 45, 80, 115], r=11, look="pointer", size=2.2, rl=17); TG(100, 66, "ОПАСН ВЫСОТА, М", 1.6)

# --- THE WALLS: u from aft to fore on the left, from fore to aft on the right; the sill's strip above them ------------------------
WY, WS, LONG = .680, WIDTH, 880
XF, XA = 3.640, 4.520
LW, RW = Face(D(XA, WY, -WS), 90, 1.8), Face(D(XF, WY, WS), -90, 1.8)
board(LW, "sill_l", 420, 6, 300, 66, "Notices, wheel brakes", .002, light="", res=1.8, screwed=False)
item("rotvalve", "em_brk", 222, 34, "АВАР ТОРМОЖ: wheel brakes with the spare compressed air", r=17, pos=["ЗАКР", "ОТКР"], start=0, degs=[-50, 50]); TG(222, 8, "АВАР ТОРМОЖ КОЛЕС", 1.8)
fill(84, 34, 110, 50, (24, 74, 72))
for _k, _s in enumerate(("ПРИ СТОЯНКЕ НА ЗЕМЛЕ", "КРЫЛО - 16°. ПЕРЕД ПОСАДКОЙ", "СТРЕЛОВИДНОСТЬ 16°", "ТАБЛО КРЫЛО 16 ДОЛЖНО ГОРЕТЬ")):
    text(84, 16 + 12 * _k, _s, 2.3)
rivets((8, 10), (8, 58), (160, 10), (160, 58), (290, 10), (290, 58))
# autopilot, lights, fire bottle, gear: the small panel in front on the left
board(LW, "sau", 700, 78, 170, 56, "Autopilot (САУ)", .008, BLK, shape=[(0, 50), (62, 0), (164, 0), (170, 6), (170, 50), (164, 56), (4, 56)])
text(26, 47, "САУ", 3.4)
for _i, _u, _v, _s, _n in (("af_dir", 52, 42, "ДИР", "ДИР: the bars show the way to the runway, you fly"), ("af_land", 80, 42, "АВТ", "АВТ: the autopilot follows the landing beam"), ("af_stab", 108, 42, "СТАБ", "СТАБ: the autopilot holds course and height")):
    button(_i, _u, _v, _n, 15, 10, _s, _i.upper(), "square", (34, 74, 56), glow=GRN)
cap("af_off", 80, 15, "ОТКЛ: switches the autopilot's modes off", 5.5, (112, 62, 44)); text(80, 26, "ОТКЛ", 1.8); jewel("SAU_ON", 108, 15, GRN, "САУ: the autopilot is ready", 4); text(108, 26, "ГОТОВ", 1.6)
toggle("af_low", 144, 28, "УВОД: brings her up again when you come too low", ["ВКЛ", "ОТКЛ"], 1, tip="white"); text(144, 12, "УВОД", 1.8); text(144, 44, "ОТКЛ", 1.6)
board(LW, "lf2", 700, 138, 90, 98, "Lights, fuel cock, fire bottle", .005)
toggle("spd_brk", 20, 30, "ТОРМОЗНЫЕ ЩИТКИ: speed brakes in or out", ["УБР", "ВЫП"], 0, tip="wide"); TG(20, 9, "ТОРМ ЩИТКИ", 1.5)
toggle("ldg_lts", 64, 32, "ФАРЫ: landing light, taxi light, or in", ["ПОСАД", "РУЛЕН", "УБРАНЫ"], 2, loop=2); TG(64, 10, "ФАРЫ\nПОСАД", 1.5); TG(64, 50, "УБРАНЫ", 1.4)
toggle("fuel_cock", 22, 78, "ПЕРЕКР КРАН: the fuel cock before the engine. Shut it when it burns (guarded)", ["ЗАКР", "ОТКР"], 1, tip="guard"); TG(22, 58, "ПЕРЕКР КРАН", 1.5)
toggle("fire_ext", 64, 82, "ОГНЕТУШ, the fire bottle into the engine (guarded). First ПЕРЕКР КРАН to ЗАКР, or the throttle to СТОП", ["ТУШИТЬ", "ОТКЛ"], 1, tip="guard"); TG(64, 62, "ОГНЕТУШ", 1.6)
board(LW, "gearp", 794, 138, 76, 90, "Landing gear", .006)
item("lever", "gear", 40, 46, "LANDING GEAR lever: up or down. It stays down with weight on the wheels", look="gear_23", pos=["UP", "DN"], start=1, swing=(26, -26)); TG(40, 7, "УБРАНО", 1.9); TG(40, 84, "ВЫПУЩЕНО", 1.9); text(11, 46, "Ш\nА\nС\nС\nИ", 2.4, "plate")
toggle("gear_lock", 64, 28, "ЗАЩЕЛКА: the lock that keeps the lever from being moved", ["ОТКР", "ЗАКР"], 0, tip="red")
board(LW, "pps", 700, 240, 112, 48, "Gear, flaps and brakes (ППС)", .007, BLK, shape=[(4, 0), (108, 0), (112, 4), (108, 48), (4, 48), (0, 44)])
frame_line((8, 12), (30, 10), (43, 7), (49, 4), (63, 4), (69, 7), (83, 10), (104, 12), (83, 15), (30, 15), (8, 12), w=.6)
for _i, _x, _y, _w, _h, _c, _n, _s in (("G_LEFT", 30, 21.5, 8, 7, GRN, "LEFT wheel is down and locked", None), ("G_NOSE", 56, 21.5, 8, 7, GRN, "NOSE wheel is down and locked", None), ("G_RIGHT", 82, 21.5, 8, 7, GRN, "RIGHT wheel is down and locked", None),
                                   ("GR_LEFT", 19, 21.5, 8, 7, RED_, "LEFT wheel is up", None), ("GR_NOSE", 45, 21.5, 8, 7, RED_, "NOSE wheel is up", None), ("GR_RIGHT", 93, 21.5, 8, 7, RED_, "RIGHT wheel is up", None),
                                   ("GEAR_RED", 26, 35, 34, 9, RED_, "PUT THE GEAR DOWN", "ВЫПУСТИ ШАССИ"), ("FLAP_LD", 64, 35, 28, 9, GRN, "FLAPS are out", "ЗАКР ВЫП"), ("BRK_UP", 93, 35, 24, 9, AMB, "SPEED BRAKES are out", "ЩИТКИ")):
    lamp(_i, _x, _y, _w, _h, _s, _c, _n, 2.4)
board(LW, "o2g", 816, 232, 56, 56, "Oxygen", .006); dial("o2_q", 28, 28, 23, "КИСЛОРОД (ИК-52): oxygen for you, kg/cm². The window blinks as you breathe", ((0, -135), (150, 135)), {0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("КГ/СМ²",)); lamp("O2_BR", 28, 41, 9, 5, None, (.8, .95, 1), "You breathe oxygen"); cur()["items"][-1]["bare"] = True
# the long panel over the throttle
board(LW, "lwall", 316, 80, 376, 104, "Brake chute, engine, intakes, tailplane", .005, screwed=False)
item("lever", "chute", 350, 46, "ВЫПУСК ПАРАШЮТА: the red handle of the brake chute, after touchdown", look="chute_arm", pos=["IN", "OUT"], start=0, swing=(0, 70)); TG(336, 15, "ВЫПУСК\nПАРАШЮТА", 1.8)
for _k, (_i, _s, _n, _p, _st, _t) in enumerate((("relight", "ЗАПУСК В\nВОЗДУХЕ", "ЗАПУСК В ВОЗДУХЕ: lights the engine again in flight", ["ЗАП", "ОТКЛ"], 1, "red"), ("abs", "АВТОМ\nТОРМОЖ\nКОЛЕС", "АВТОМАТ ТОРМОЖЕНИЯ КОЛЕС: keeps the wheels from locking", ["ВКЛ", "ОТКЛ"], 0, "ivory"),
                                          ("pw_nas", "АВАР\nГИДРО-\nПРИВОД", "АВАР ГИДРОПРИВОД: the spare hydraulic pump, keeps the controls alive when the engine is out", ON, 1, "red"), ("ab_off", "УПР\nФОРСАЖ", "ФОРСАЖ: the afterburner may light, or is cut off (guarded)", ["ВКЛ", "ОТКЛ"], 0, "guard"),
                                          ("noz_em", "АВАР\nЗАКР\nСОПЛА", "АВАР ЗАКР СОПЛА: shuts a nozzle that stays open (guarded)", ["ЗАКР", "ОТКЛ"], 1, "guard"), ("cone", "ВОЗДУХО-\nЗАБОРН\nАВТОМ", "ВОЗДУХОЗАБОРНИК: the ramps in the intakes, by themselves or by hand", ["АВТ", "РУЧН"], 0, "ivory"))):
    _u = 298 - 34 * _k
    toggle(_i, _u, 54, _n, _p, _st, tip=_t, loop=2 if _t != "guard" else False); TG(_u, 20, _s, 1.6)
TG(128, 74, "РУЧН", 1.5); knob("cone_k", 156, 88, "ВОЗДУХОЗАБОРНИК by hand: how far the ramps are out", 0, 7, "black", None, None); TG(128, 88, "КЛИН", 1.6)
knob("cab_heat", 96, 54, "ТЕРМОРЕГУЛ: how warm the cockpit is", .5, 9, "round", None, None); TG(96, 24, "ТЕРМОРЕГУЛ", 1.6)
rotary("aru_m", 54, 62, "АРУ, the tailplane's gearing: by itself, for small speed (ЛЕГКО) or for great speed (ТЯЖЕЛО)", ["АВТОМ", "ЛЕГКО", "ТЯЖЕЛО"], 0, degs=[-70, 0, 70], r=9, look="pointer", hide=True); TG(28, 56, "АВТОМ", 1.5); TG(54, 42, "ЛЕГКО", 1.5); TG(80, 76, "ТЯЖЕЛО", 1.5)
item("lever", "em_tank", 20, 86, "СБРОС КР ПОДВЕСН БАКОВ: throws the tanks under the wings off (none are carried)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="RedPaint"); TG(50, 92, "СБРОС КР\nПОДВЕСН\nБАКОВ", 1.5)
rivets((6, 8), (370, 8), (6, 98), (370, 98), (190, 98), (250, 98), (320, 92))
# engine start, pumps
board(LW, "start", 316, 188, 376, 100, "Engine start, fuel pumps", .004)
cap("gnd_start", 344, 54, "ЗАПУСК НА ЗЕМЛЕ: press it, the turbine starter turns the engine and lights it", 11); TG(344, 32, "ЗАПУСК\nНА ЗЕМЛЕ", 1.9)
for _k, (_i, _s, _n, _p, _st) in enumerate((("apu_pw", "ТУРБО-\nСТАРТЕР", "ТУРБОСТАРТЕР: power for the little turbine that turns the engine. Off again once it runs", ON, 1), ("start_sel", "ЗАПУСК\nПРОКР", "ЗАПУСК / ПРОКРУТКА: a real start, or only turn the engine without fuel", ["ЗАПУСК", "ПРОКР"], 1),
                                            ("pump3", "НАСОС\n3 БАК", "НАСОС 3 БАКА: fuel pump of the third tank", ON, 1), ("pump1", "НАСОС\n1 БАК", "НАСОС 1 БАКА: fuel pump of the first tank", ON, 1), ("pumpr", "НАСОС\nРАСХ", "НАСОС РАСХОДНОГО БАКА: pump of the tank that feeds the engine", ON, 1),
                                            ("pw_fire", "ПОЖАР\nОБОРУД", "ПОЖАР ОБОРУД: fire warning and extinguisher", ON, 1), ("pw_cone", "КЛИН", "КЛИН: power for the ramps in the intakes", ON, 1), ("nws", "ПОВОРОТ\nКОЛЕСА", "ПОВОРОТ ПЕРЕДНЕГО КОЛЕСА: the nose wheel turns with your steering", ["ВКЛ", "ОТКЛ"], 0), ("seat_h", "СИДЕНИЕ", "СИДЕНИЕ: the seat up or down", ["ВВЕРХ", "0", "ВНИЗ"], 1))):
    _u = 306 - 33.5 * _k
    toggle(_i, _u, 56, _n, _p, _st, loop=True, tip="red" if _i in ("apu_pw",) else "ivory"); TG(_u, 31, _s, 1.6)
TG(300, 84, "ЗАПУСК ДВИГАТЕЛЯ", 1.8); TG(190, 84, "ТОПЛИВНЫЕ НАСОСЫ", 1.8); lights((84, 84), (240, 84), (20, 84), (362, 18))
# behind the elbow: oxygen, helmet
board(LW, "o2lev", 176, 80, 134, 104, "Oxygen, helmet", .005)
for _k, (_i, _s, _c, _n, _p) in enumerate((("o2_vent", "ВУШ\nВКЛ", "Ivory", "ВУШ, ВЕНТИЛЯЦИЯ ШЛЕМА: blows air over the visor", ["ВЫКЛ", "ВКЛ"]), ("o2_em", "АВАР\nВКЛ", "KnobGrey", "АВАРИЙНАЯ ПОДАЧА О2: more oxygen, in an emergency", ["ВЫКЛ", "ВКЛ"]), ("o2_mix", "100%\nО2", "Ice", "КИСЛОРОД 100%: oxygen mixed with air, or pure", ["СМЕСЬ", "100%"]))):
    item("lever", _i, 104 - 36 * _k, 60, _n, look="flapper", pos=_p, start=0, swing=(0, 62), col=_c); TG(104 - 36 * _k, 20, _s, 1.8)
lights((12, 14), (122, 14), (12, 92), (122, 92))
board(LW, "helm", 176, 188, 134, 100, "Helmet, brake chute release", .004)
toggle("gsh_heat", 100, 54, "АВТОМ ОБОГРЕВ ГШ: heats the visor of your helmet", ["АВТ", "ВЫКЛ"], 0); TG(100, 30, "АВТОМ\nОБОГР ГШ", 1.8); nut("gsh_fast", 66, 54, "БЫСТР ОБОГРЕВ: heats the visor quickly, hold it", 8, (88, 62, 46)); TG(66, 30, "БЫСТР\nОБОГР", 1.7)
cap("chute_off", 28, 54, "СБРОС ПАРАШЮТА: lets the brake chute go", 9, (88, 52, 44)); TG(28, 30, "СБРОС\nПАРАШЮТА", 1.7); lights((12, 88), (122, 88), (84, 86))

# --- right wall ------------------------------------------------------------------------------------------------------------------------
board(RW, "sill_r", 250, 6, 250, 66, "Canopy", .002, light="", res=1.8, screwed=False)
item("lever", "canopy", 196, 28, "ФОНАРЬ, the red lever: up opens the canopy, along the sill shuts and locks it", look="canopy_bar", pos=["ОТКР", "ЗАКР"], start=0, swing=(42, 0), col="RedPaint"); item("lever", "seal", 196, 50, "ГЕРМЕТИЗАЦИЯ, the brown lever: along the sill blows the canopy's seal up, so that the cockpit holds its pressure", look="canopy_bar", pos=["ОТКР", "ГЕРМ"], start=0, swing=(-42, 0), col="Brown")
text(222, 28, "ФОНАРЬ", 2.0, "plate"); text(224, 52, "ГЕРМЕТ", 1.9, "plate"); rivets((8, 10), (8, 58), (242, 10), (242, 60))
board(RW, "sill_v", 60, 6, 180, 66, "Cockpit air, oxygen", .002, light="", res=1.8, screwed=False)
item("rotvalve", "o2_valve", 46, 38, "ВЕНТИЛЬ О2: main valve of the oxygen, open it before the flight", r=18, pos=["ЗАКР", "ОТКР"], start=0, degs=[-50, 50]); TG(46, 9, "ВЕНТИЛЬ О2", 1.9); item("rotvalve", "cabin_air", 126, 38, "ПИТАНИЕ КАБИНЫ: air for the cockpit", r=18, pos=["ЗАКР", "ОТКР"], start=1, degs=[-50, 50]); TG(126, 9, "ПИТАНИЕ КАБИНЫ", 1.9); rivets((8, 10), (8, 58), (172, 10), (172, 58), (86, 58))
board(RW, "rf1", 8, 80, 128, 62, "Warner's loudness, beacons", .005)
knob("spo_vol", 18, 34, "СИРЕНА ЗВУК: loudness and brightness of the threat warner", .7, 9, "black", None, None); TG(20, 10, "СИРЕНА ЗВУК", 1.5)
toggle("spo_on", 44, 38, "СПО-10: power of the threat warner", ["СПО", "ОТКЛ"], 1, loop=True); TG(44, 17, "СПО", 1.6); toggle("spo_test", 70, 38, "СПО-10 КОНТРОЛЬ: hold it, its lamps light one after the other", ["КОНТР", "ДЕНЬ"], 1, spring=(0,)); TG(70, 17, "СПО\nКОНТР", 1.5)
toggle("brg_src", 96, 38, "АРК / РСБН: what the thin needle of the course dial points at", ["АРК", "РСБН"], 1, tip="wide"); TG(96, 15, "АРК", 1.7); TG(96, 56, "РСБН", 1.5)
toggle("x30", 118, 38, "Х<30° / Х>30°: the gear's warning counts for swept wings too", ["Х<30°", "Х>30°"], 0); TG(117, 15, "Х<30°", 1.4)
board(RW, "rsbn", 8, 146, 128, 142, "Beacons (РСБН-6С)", .009, BLK, shape=[(0, 14), (14, 0), (128, 0), (128, 130), (116, 142), (0, 142)])
jewel("K_AZ", 24, 20, GRN, "КОРР: the beacon's bearing is heard", 4); jewel("K_DME", 48, 20, GRN, "КОРР: the beacon's distance is heard", 4); text(36, 9, "КОРРЕКЦИЯ", 1.9); knob("rs_vol", 104, 20, "ГРОМК: loudness of the beacon's call sign", .5, 8, "black", None, None); text(78, 20, "ГРОМК", 1.9)
for _k in range(4):
    button("aer_%d" % (_k + 1), 20 + 29 * _k, 46, "АЭР %d: airfield %d, %s" % (_k + 1, _k + 1, "the base" if _k == 0 else "its beacon leads you there"), 13, 13, None, "AER_%d" % (_k + 1), "round", (150, 146, 134)); text(20 + 29 * _k, 34.5, "%dАЭР" % (_k + 1), 1.9)
for _k in range(3):
    button("ppm_%d" % (_k + 1), 20 + 29 * _k, 72, "ППМ %d: turning point %d of the way" % (_k + 1, _k + 1), 13, 13, None, "PPM_%d" % (_k + 1), "round", (150, 146, 134)); text(20 + 29 * _k, 60.5, "ППМ%d" % (_k + 1), 1.9)
toggle("rs_mode", 106, 74, "РСБН: ВОЗВР comes down through clouds to the field, НАВИГ leads along the way, ПОСАД steers you onto the runway", ["ВОЗВР", "НАВИГ", "ПОСАД"], 1, tip="white"); text(106, 60.5, "ВОЗВР", 1.8); text(106, 88, "ПОСАД", 1.8)
text(30, 95, "НАВИГАЦИЯ", 1.9); window("nav_ch", 54, 106, (1, 0), "nav_ch", 5, 7.4); text(100, 95, "ПОСАДКА", 1.9); window("ldg_ch", 78, 106, (1, 0), "ldg_ch", 5, 7.4)
rotary("nav_chk", 22, 118, "НАВИГАЦИЯ: channel of the navigation beacon", [str(k + 1) for k in range(16)], 2, -150, 20, 12, "black", hide=True); rotary("ldg_chk", 108, 116, "ПОСАДКА: channel of the landing beacon", [str(k + 1) for k in range(16)], 0, -150, 20, 9, "black", hide=True)
jewel("NEAR_40", 66, 128, GRN, "Д МЕНЬШЕ 40 КМ: less than 40 km to the beacon", 4); text(66, 119, "Д МЕНЬШЕ 40КМ", 1.5)
# lighting
board(RW, "lightp", 140, 80, 142, 100, "Lighting", .005)
for _u, _v, _i, _s, _n in ((24, 32, "lt_inst", "ПРИБОРЫ", "ПРИБОРНАЯ ДОСКА: lighting of the instruments"), (62, 32, "lt_panel", "ПАНЕЛИ", "ПАНЕЛИ: lighting of the sight and the pedestal"), (100, 32, "lt_con", "ПУЛЬТЫ", "ПУЛЬТЫ: lighting of the side panels"), (24, 78, "lt_flood", "БЕЛЫЙ СВЕТ", "БЕЛЫЙ СВЕТ: flood light in the whole cockpit"), (62, 78, "lt_warn", "ЯРК ТАБЛО", "ЯРКОСТЬ ТАБЛО: brightness of the signal lamps")):
    knob(_i, _u, _v, _n, 1 if _i == "lt_warn" else 0, 10, "bar" if _v < 50 else "round", None, None); TG(_u, _v - 20, _s, 1.6)
rotary("nav_l", 110, 80, "АНО, the navigation lights: off, dim, half or full", ["ВЫКЛ", "МАЛ", "СРЕДН", "ПОЛН"], 0, degs=[-75, -25, 25, 75], r=8, look="pointer", size=1.7, rl=12.5); TG(110, 58, "АНО", 1.7); lights((132, 12), (82, 54))
# throwing off, radio
board(RW, "jettb", 140, 184, 92, 104, "Emergency jettison, missiles' heat", .005)
TG(30, 9, "АВАР СБРОС ПУСК", 1.5)
toggle("jett_out", 18, 36, "АВАР СБРОС ВНЕШН: throws off the missiles under the wings", ["СБРОС", "ОТКЛ"], 1, loop=True); TG(18, 18, "ВНЕШН", 1.5); toggle("jett_in", 46, 36, "АВАР СБРОС ВНУТР: throws off the missiles under the belly", ["СБРОС", "ОТКЛ"], 1, loop=True); TG(46, 18, "ВНУТР", 1.5)
toggle("tact", 74, 36, "СБРОС АБ: bombs leave without their fuses (none are carried)", ["ВКЛ", "ОТКЛ"], 1); TG(74, 16, "СБРОС\nАБ", 1.5)
toggle("pw_ss", 18, 82, "ОБОГРЕВ СС: warms the missiles' seekers", ON, 1, loop=True); TG(18, 62, "ОБОГР\nСС", 1.5); toggle("spec_ab", 46, 82, "СПЕЦ АБ: for the special bomb (none is carried)", ["ВКЛ", "ОТКЛ"], 1, loop=True); TG(46, 62, "СПЕЦ\nАБ", 1.5)
cap("reload", 76, 80, "ПЕРЕЗАРЯДКА: a cartridge that loads the gun again after a jam", 7, (150, 156, 152)); TG(74, 62, "ПЕРЕЗАР", 1.4)
board(RW, "radio", 236, 184, 104, 104, "Radio (Р-832)", .010, BLK, thick=14); knob("r_vol", 82, 22, "РГ: loudness of the radio", .6, 10, "black", None, None); text(60, 10, "РГ", 2.2)
toggle("r_src", 18, 70, "РАДИО / КОМП: you hear the radio, or the radio compass", ["РАДИО", "КОМП"], 0, tip="white"); text(18, 57, "РАДИО", 1.9); text(18, 84, "КОМП", 1.9); toggle("r_sq", 18, 30, "ПШ: squelch", ["ПШ", "ОТКЛ"], 0, tip="white"); text(18, 16, "ПШ", 1.9)
window("r_chw", 46, 26, (1, 0), "r_ch", 6, 9); text(46, 40, "К А Н А Л", 2.0); item("crossknob", "r_ch", 66, 74, "RADIO Р-832: channel", pos=[str(k) for k in range(20)], start=3, degs=[-150 + 16 * k for k in range(20)], r=19, look="cross", z=0, grab=None, col="KM_Orange"); text(10, 99, "Р-832", 1.9)
# friend or foe
board(RW, "kd", 286, 80, 54, 100, "Identification code", .008, BLK, shape=[(12, 0), (42, 0), (54, 16), (54, 84), (42, 100), (12, 100), (0, 84), (0, 16)]); window("iff_c", 27, 34, (1, 0), "iff_c", 6, 9); text(27, 20, "КОД СРЗО", 1.9); rotary("iff_code", 27, 66, "СРЗО: the code of the day", [str(k + 1) for k in range(12)], 3, -165, 30, 13, "round", hide=True); text(27, 90, "КД АВТ", 1.8)
# the big board of switches
board(RW, "main", 344, 80, 226, 208, "Power of the systems", .006)
ROWS = [[("pw_radio", "РАЦИЯ", "РАЦИЯ: the radio"), ("pw_ark", "АРК", "АРК: the radio compass"), ("pw_rv", "РВ\nМРП", "РВ, МРП: radar altimeter and marker receiver"), ("pw_rsbn", "РСБН", "РСБН: the beacon set"), ("pw_kpp", "КПП", "КПП: the attitude gyro's dial"), ("pw_ksi", "СКВ", "СКВ: the course system"), ("pw_rec", "САРПП", "САРПП: the flight recorder"), ("pw_trim", "ТРИММ\nЭФФ", "ТРИММЕРНЫЙ ЭФФЕКТ: power for the trim")],
        [("pw_sau", "САУ", "САУ: the autopilot and its dampers"), ("pw_saut", "САУ\nТАНГ", "САУ ТАНГАЖ: the dampers' pitch channel"), ("pw_sod", "СОД", "СОД: power of the transponder, the controllers see you"), ("pw_srzo", "СРЗО", "СРЗО: tells friends who you are"), ("pw_wing", "УПР\nКРЫЛОМ", "УПРАВЛЕНИЕ КРЫЛОМ: power for the lever that sweeps the wings"), ("gyro1", "ГИРО\nОСН", "ГИРОДАТЧИК ОСН: the main gyro"), ("gyro2", "ГИРО\nЗАПАС", "ГИРОДАТЧИК ЗАПАСН: the second gyro"), ("pw_tp", "ТП-23", "ТП-23: the heat seeker under the nose")],
        [("pw_gun", "ПУШКА", "ПУШКА: power for the gun"), ("pw_12", "К-23", "К-23: power for the big missiles"), ("pw_34", "К-60", "К-60: power for the small missiles"), ("pw_launch", "ПУСК\nРС", "ПУСК РС: the missiles may leave"), ("pw_asp", "ПРИЦЕЛ", "ПРИЦЕЛ: the sight"), ("pw_fkp", "ФКП", "ФКП: the gun camera")]]
for _r, _row in enumerate(ROWS):
    for _k, (_i, _s, _n) in enumerate(_row):
        _u, _v = 17 + 27.4 * _k, 46 + 64 * _r
        toggle(_i, _u, _v, _n, loop=_k < 7, tip="red" if _i in ("pw_gun", "pw_launch", "pw_wing") else "ivory"); TG(_u, _v - 21, _s, 1.6)
TG(113, 7, "ПОСЛЕ ПОЛЕТА ВЫКЛЮЧИ ВСЕ", 1.8); frame_line((4, 142), (4, 202), (165, 202), (165, 142), (4, 142)); text(30, 142, " В О О Р У Ж Е Н И Е ", 2.0, "box", anchor="lm")
jewel("SRZO_1", 184, 176, GRN, "СРЗО: its code is set", 4.4); jewel("SRZO_3", 208, 176, GRN, "СРЗО: it works", 4.4); TG(196, 160, "КОД   СРЗО", 1.5); lights((216, 198))
AZS = [("az_brk", "ТОРМ\nЩИТКИ", "speed brakes"), ("az_gear", "ШАССИ\nЗАКР", "gear and flaps"), ("az_sig", "СИГНАЛ\nШАССИ", "gear lamps, navigation lights"), ("az_cone", "ВОЗДУХО-\nЗАБ", "ramps of the intakes"), ("az_jett", "АВАР\nСБРОС", "emergency jettison"), ("az_heat", "ОБОГРЕВ", "heating"), ("az_lamp", "ТАБЛО\nСОРЦ", "signal lamps, master warning"), ("az_sus", "ПОДВЕС\nСИГН", "lamps of the weapons"), ("az_spo", "СПО", "threat warner"), ("az_eng", "ПРИБ\nДВИГ", "engine gauges"), ("az_cab", "ПИТАН\nКАБИНЫ", "cockpit air"), ("az_chute", "ТОРМ\nПАРАШ", "brake chute")]
board(RW, "azs", 574, 80, 210, 122, "Breakers (АЗС)", .005); TG(105, 7, "АЗС: ВСЕ ВКЛЮЧЕНЫ", 1.8)
for _k, (_i, _s, _n) in enumerate(AZS):
    toggle(_i, 20 + 34 * (_k % 6), 45 + 54 * (_k // 6), "АЗС, breaker: " + _n, ON, 0, tip="white"); TG(20 + 34 * (_k % 6), 25 + 54 * (_k // 6), _s, 1.7)
board(RW, "inv", 574, 206, 118, 82, "Converters, battery heat", .005)
for _k, (_i, _s, _n) in enumerate((("inv1", "ПТО\n№ 1", "ПТО № 1: converter, alternating current for radio and warnings"), ("inv2", "ПТО\n№ 2", "ПТО № 2: converter, alternating current for radar and sight"), ("bat_heat", "ОБОГР\nАККУМ", "ОБОГРЕВ АККУМУЛЯТОРА: keeps the battery warm"))):
    toggle(_i, 22 + 36 * _k, 50, _n, loop=True); TG(22 + 36 * _k, 28, _s, 1.9)
board(RW, "destr", 696, 206, 88, 82, "Self-destruction, distress", .005); toggle("destruct", 24, 48, "ВЗРЫВ: destroys the identification set after a landing among enemies (guarded, kept from working here)", ["ВЗРЫВ", "ОТКЛ"], 1, tip="guard"); TG(24, 22, "ВЗРЫВ", 2.0)
toggle("sro_em", 64, 48, "БЕДСТВИЕ: emergency signal of the identification set (guarded)", ["ВКЛ", "ОТКЛ"], 1, tip="guard"); TG(64, 22, "БЕДСТВ", 2.0)

# --- THE LEDGES under the walls: they slope a little towards the pilot ------------------------------------------------------------------
LY, LS, SLOPE, DEEP = .388, WIDTH - .0095, 74, 92
LL, RL = Face(D(XA, LY, -LS), 90, SLOPE), Face(D(XF, LY, LS), -90, SLOPE)
board(LL, "flapsp", 214, 3, 104, 44, "Flaps", .010, BLK); text(52, 7, "З А К Р Ы Л К И", 2.2)
for _i, _u, _s, _n in (("fl_dn", 86, "ПОСАДКА", "FLAPS DOWN for landing (ПОСАДКА)"), ("fl_to", 52, "ВЗЛЕТ", "FLAPS for take-off (ВЗЛЕТ)"), ("fl_up", 18, "УБРАНЫ", "FLAPS UP (УБРАНЫ)")):
    nut(_i, _u, 31, _n, 11, (226, 224, 212)); text(_u, 18, _s, 1.9)
board(LL, "wingp", 196, 50, 140, 40, "Sweep of the wings", .004, BLK, screwed=False)
item("sweep_mig", "sweep", 26, 15, "КРЫЛО, the wings' lever: forward 16 degrees for take-off and landing, 45 for fighting, right back 72. They move by themselves, the lever goes along", travel=.088)
fill(70, 33, 126, 9, (222, 222, 214)); _q = (30, 32, 36)
for _u, _s in ((114, "16°"), (70, "45°"), (26, "72°")):
    text(_u, 33, _s, 3.6, _q)
board(LL, "thrq", 340, 2, 262, 88, "Throttle", .003, res=2.2, screwed=False)
item("throttle_mig", "thr1", 74, 46, "THROTTLE: tap it over the stop at СТОП, drag it from МАЛЫЙ ГАЗ to full and on to the afterburner", travel=.112)
for _u, _s in ((32, "СТОП"), (76, "МАЛ Г"), (146, "МАКСИМАЛ"), (200, "ФОРСАЖ")):
    TG(_u, 66, _s, 2.4)
knob("friction", 242, 60, "ТУГО: how stiff the throttle moves", .4, 9, "round", None, None); TG(242, 44, "ТУГО", 1.9)
# the radio compass's long black panel
board(LL, "ark", 606, 4, 262, 84, "Radio compass (АРК-15)", .009, BLK); text(40, 9, "А Р К - 1 5", 2.3); text(150, 9, "К А Н А Л Ы", 2.2)
for _k in range(9):
    _u, _v = 90 + 24 * (_k % 5) + 12 * (_k // 5), 29 + 28 * (_k // 5)
    button("ark_%d" % (_k + 1), _u, _v, "АРК: channel %d of the radio compass" % (_k + 1), 12, 12, None, "ARK_%d" % (_k + 1), "round", (150, 146, 134)); text(_u, _v - 10, str(_k + 1), 2.4)
rotary("adf_band", 38, 48, "ПОДДИАПАЗОНЫ АРК: band of the radio compass", ["I", "II", "III", "IV", "V", "VI"], 1, -100, 40, 13, "black", size=2.6, rl=19)
knob("spu_vol", 232, 28, "ГРОМКОСТЬ: loudness in your helmet", .6, 9, "round", None, None); text(232, 13, "ГРОМК", 1.9); toggle("mpp", 232, 62, "ДАЛЬН / БЛИЖН: marker beacons on the way, or near the field", ["ДАЛЬН", "БЛИЖН"], 1, tip="white"); text(232, 49, "ДАЛЬН", 1.7); text(232, 76, "БЛИЖН", 1.7)
# right ledge
board(RL, "elec", 200, 2, 186, 88, "Electrical power", .005)
for _k, (_i, _s, _n) in enumerate((("bat", "АККУМ\nБОРТ", "АККУМ БОРТ АЭРОД: the battery, the first switch of every start"), ("gen_dc", "ГЕНЕР\n=", "ГЕНЕРАТОР =: direct current"), ("gen_ac", "ГЕНЕР\n~", "ГЕНЕРАТОР ~: alternating current"), ("em_gen", "АВАР\nПРЕОБР", "АВАРИЙНЫЙ ПРЕОБРАЗОВАТЕЛЬ: the spare converter"))):
    toggle(_i, 24 + 44 * _k, 54, _n, loop=_i != "em_gen", tip="red" if _i == "bat" else "ivory"); TG(24 + 44 * _k, 28, _s, 1.9)
board(RL, "altg", 20, 4, 176, 84, "Emergency gear, transponder", .004)
item("pull", "alt_gear", 46, 50, "АВАР ШАССИ: pull it, the gear comes down with compressed air when the pressure is gone", look="tag_red", pos=["IN", "OUT"], start=0, travel=.045); TG(46, 26, "АВАР ШАССИ", 2.2)
toggle("sod_mode", 104, 54, "СОД: answers the air controllers or the landing radar", ["УВД", "РСП"], 0, loop=True); TG(104, 30, "УВД\nРСП", 1.7); cap("sod_id", 142, 54, "ОПОЗН СОД: the controllers' radar marks you, hold it", 7, (88, 62, 46)); TG(142, 32, "ОПОЗН\nСОД", 1.6); lights((80, 76), (164, 14))
board(RL, "pin", 390, 4, 84, 84, "Seat", .004); item("pull", "seat_arm", 42, 46, "ЧЕКА КРЕСЛА: the ejection seat's pin. IN on the ground, OUT before take-off", look="pinflag", pos=["IN", "OUT"], start=0, travel=.022); TG(42, 16, "ЧЕКА КРЕСЛА", 2.0)
board(RL, "notice", 480, 4, 250, 84, "Notice", .002, (140, 30, 26), "", res=2.0); cur()["ink"] = (236, 232, 222)
for _k, _s in enumerate(("В Н И М А Н И Е !", "ПОСЛЕ ВЫКЛЮЧЕНИЯ ДВИГАТЕЛЯ ВЫКЛЮЧИ", "АККУМ БОРТ АЭРОД, ЗАПУСК, ПТО, СКВ, ДА-200")):
    text(125, 20 + 22 * _k, _s, 4.4 if _k == 0 else 3.0)

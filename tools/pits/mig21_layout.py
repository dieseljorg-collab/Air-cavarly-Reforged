"""Every panel, switch, knob, lamp and dial of the MiG-21SM's cockpit (game id mig21), as data (see sheet.py).

Turquoise panels, Russian lettering, metric instruments, one R-13-300, the ASP sight, the RP-22's round scope, the SPO-10
warner with its four lamps. Places were measured off straight views of the DCS manual's MiG-21bis (looked at only), whose
cockpit is nearly the SM's. The names you read when you touch something are English. Guesses: exact millimetres, small
print, what differs between the bis and the SM, and a few places moved so that a phone can show them.
"""
import sheet
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur
from soviet_words import TG, Face, fill, frame_line, nut
from mig_words import (B_ARC, BLK, ON, G_ARC, IVORY, R_ARC, TEAL, YEL, capbut, hoop, jewel, lampset, lights, ring, rivets, toggle)
import soviet_words

sheet.SCALE[0] = 1.10
LIGHTS = ["", "INST", "PANEL", "CONSOLE"]
SHEET = (480, 480)                       # the one picture: the radar's scope
X0, GROUND = 6.4, 1.535
DARK = (36, 62, 66)


def D(x, y, s=0.0):
    """x aft from the intake's lip, y up, s to starboard: the frame of tools/jets/mig21.py."""
    return (s, X0 - x, y + GROUND)


def white(p):
    """Light letters on turquoise too."""
    p["ink"] = None
    return p


def board(f, id, u, v, w, h, name="", lift=.003, base=TEAL, light="CONSOLE", shape=None, screwed=True, **kw):
    p = white(f.board(id, u, v, w, h, name, lift, base, light, shape, **kw))
    p["screwed"] = screwed and not shape
    return p


# --- FRONT: the upper shelf and the main panel, measured off a straight view: K millimetres for one of the picture's points
CX = 860
SHELF, MAIN = Face(D(2.660, .842), 0, 7), Face(D(2.660, .700), 0, 8)
K = .43
_o, _k = (0, 0), .43


def at(px, py):
    """A point of the picture on the panel being filled."""
    return (px - _o[0]) * _k, (py - _o[1]) * _k


def front(f, id, x0, y0, x1, y1, name="", lift=.004, base=TEAL, light="INST", shape=None, **kw):
    """A panel between two corners of the picture, on the shelf or on the main panel."""
    global _o, _k
    _o, _k = (x0, y0), .40 if f is SHELF else .43
    top = 610 if f is SHELF else 970
    return board(f, id, (x0 - CX) * _k, (y0 - top) * _k, (x1 - x0) * _k, (y1 - y0) * _k, name, lift, base, light, [((x - x0) * _k, (y - y0) * _k) for x, y in shape] if shape else None, **kw)


def near(px, py, r, *deg):
    """The little turquoise lights round a dial: degrees clockwise from the top."""
    import math
    lights(*[(at(px, py)[0] + (r + 7) * math.sin(math.radians(a)), at(px, py)[1] - (r + 7) * math.cos(math.radians(a))) for a in deg])


# the shelf, left: weapons, intake cone, tailplane gearing, windscreen washer
front(SHELF, "s_left", 160, 612, 596, 970, "Weapons, intake cone", shape=[(160, 796), (545, 614), (596, 612), (596, 970), (160, 970)])
rotary("wsel", *at(338, 822), "ВАРИАНТ: which bombs or missiles leave with one press. 1-2: both, 1 or 2: one of them", ["Б 1-2", "1", "2", "С-24", "СС", "ССЗ"], 0, degs=[-70, -30, 10, 50, 90, 130], r=12, look="pointer", size=2.0, rl=17.5)
jewel("L_RDY", *at(192, 848), GRN, "ГОТОВН: the chosen weapon is ready"); TG(*at(222, 812), "ГОТОВН", 1.7)
toggle("air_gnd", *at(192, 905), "ВОЗДУХ / ЗЕМЛЯ: weapons against aircraft, or against the ground. Turns along with the weapon you pick", ["ВОЗДУХ", "ЗЕМЛЯ"], 0); TG(*at(192, 875), "ВОЗДУХ", 1.5); TG(*at(192, 938), "ЗЕМЛЯ", 1.5)
toggle("ss_rns", *at(240, 905), "СС / РНС: guided missiles, or rockets and gun", ["СС", "НЕЙТР", "РНС"], 1); TG(*at(240, 875), "СС", 1.5); TG(*at(240, 938), "РНС", 1.5); hoop(*at(216, 905))
for _n, _x in enumerate((294, 348, 402)):
    capbut("reload_%d" % (_n + 1), *at(_x, 930), "ПЕРЕЗАРЯДКА %d: a cartridge that loads the gun again after a jam" % (_n + 1), 5.5, (150, 156, 152))
TG(*at(348, 898), "ПЕРЕЗАРЯДКА   1      2      3", 1.6)
dial("cone_i", *at(495, 722), 20, "КОНУС: how far the intake's cone is out, per cent x10. It moves out above 1.5 times the speed of sound", ((0, -165), (100, 165)), {k: str(k // 10) for k in range(0, 101, 20)}, 5, 20, ("%x10", "КОНУС"))
dial("aru", *at(500, 872), 19, "АРУ: how stiff the tailplane is, by speed. Small speed left, high speed right", ((400, -120), (1100, 120)), {400: "4", 600: "6", 800: "8", 1000: "10"}, 50, 100, ("СКОРОСТЬ", "ВЫСОТА"))
near(495, 722, 20, 42, 222); near(500, 872, 19, -48, 132)
capbut("anti_ice", *at(567, 812), "АНТИОБЛ: alcohol on the windscreen against ice", 9.5, (88, 52, 46)); text(*at(567, 845), "АНТИОБЛ", 1.7, "plate")
toggle("rs_mode", *at(575, 920), "РСБН: ПРОБИВ comes down through clouds, НАВИГ leads along the way, ПОСАД steers you onto the runway", ["ПРОБИВ", "НАВИГ", "ПОСАД"], 1); TG(*at(568, 882), "ПРОБИВ", 1.4); TG(*at(560, 955), "ПОСАД", 1.4)
lights(at(430, 705), at(216, 965 - 180))

# the shelf, right: threat warner, load, angle of attack
front(SHELF, "s_right", 1066, 612, 1558, 970, "Threats, load, angle of attack", shape=[(1066, 612), (1290, 624), (1558, 760), (1558, 970), (1066, 970)])
_c = at(1150, 722)
dial("spo_d", *_c, 21, "СПО-10 threat warner: the lamp on the side from which a radar looks at you. It blinks when it follows you", ((0, 0), (1, 1)), {}, 0, 0, ())
cur()["items"].pop()                                      # its face only, no needle
line(*[(_c[0] + x, _c[1] + y) for x, y in ((0, -11), (1.6, -6), (1.8, -3), (10, 3), (10, 5), (1.8, 3.5), (1.5, 8), (5, 11), (5, 12), (0, 11), (-5, 12), (-5, 11), (-1.5, 8), (-1.8, 3.5), (-10, 5), (-10, 3), (-1.8, -3), (-1.6, -6), (0, -11))], w=.7)
for _i, _x, _y, _n in (("SPO_FL", -12, -11, "front left"), ("SPO_FR", 12, -11, "front right"), ("SPO_RL", -12, 11.5, "rear left"), ("SPO_RR", 12, 11.5, "rear right")):
    soviet_words.dot(_i, _c[0] + _x, _c[1] + _y, 3.6, (1, .62, .10), "СПО-10: a radar looks at you from the " + _n)
knob("spo_vol", *at(1262, 758), "ЗВУК СПО: loudness and brightness of the threat warner", .7, 8, "round", None, None); TG(*at(1262, 722), "ЗВУК СПО", 1.6)
jewel("T_G", *at(1345, 760), AMB, "ПЕРЕГРУЗКА: too many g, ease off", 5.5); TG(*at(1340, 725), "ОТВЕТ СОД", 1.5)
dial("gmeter", *at(1222, 870), 24, "LOAD (АМ-10), g", ((-4, -112), (10, 165)), {k: str(k) for k in range(-4, 11, 2)}, 1, 2, ("ПЕРЕГРУЗКА",), arcs=((8, 10, R_ARC),))
dial("aoa", *at(1380, 870), 24, "ANGLE OF ATTACK (УУА-1), degrees", ((-10, 140), (0, 215), (10, 290), (20, 345), (35, 405)), {-10: "-10", 0: "0", 10: "10", 20: "20", 30: "30"}, 2, 10, ("УГОЛ", "АТАКИ"), arcs=((21, 28, YEL), (28, 35, R_ARC)))
near(1222, 870, 24, -52, 130); near(1380, 870, 24, 45, 232)
fill(*at(1094, 905), 9, 56, BLK)
for _i, _y, _s, _n in (("P_1", 852, "1", "PYLON 1, left: its R-60 or bomb hangs there"), ("P_2", 905, "2", "PYLON 2, right: its R-60 or bomb hangs there"), ("P_SS", 956, "СС", "The R-60's seeker hears its target")):
    text(*at(1094, _y), _s, 2.2); jewel(_i, *at(1126, _y), GRN, _n, 4.2)
item("lever", "pvd", *at(1500, 905), "ПВД: the speed and height instruments take their air from the main tube (РАБОЧ) or the spare one (АВАР)", look="steel_lever", pos=["РАБОЧ", "АВАР"], start=0, swing=(-24, 24)); TG(*at(1502, 865), "ПВД", 1.8); TG(*at(1468, 955), "АВАР", 1.4); TG(*at(1534, 955), "РАБОЧ", 1.4)

# --- the sight (АСП) stands out of the shelf ------------------------------------------------------------------------------
ASP = Face(SHELF.at(-92, 8, .050), 0, 6)
board(ASP, "asp_l", 0, 0, 27, 104, "Sight, left", .004, BLK, "PANEL", shape=[(3, 0), (24, 0), (27, 3), (27, 101), (24, 104), (3, 104), (0, 101), (0, 3)], thick=34)
jewel("ASP_RDY", 13.5, 10, RED_, "ПУСК: the missile may leave, the target is heard and near enough", 4)
for _i, _v, _a, _b, _n in (("asp_gun", 32, "ПУШ", "РС", "ПУШ / РС: the sight works for the gun, or for missiles. Picks the weapon"), ("asp_bomb", 60, "С", "Б", "С / Б: shooting (СТРЕЛ), or bombs (БОМБ). Picks the weapon"), ("asp_auto", 88, "АВТ", "РУЧ", "АВТ / РУЧ: the distance comes from the radar, or from the grip")):
    toggle(_i, 11, _v, _n, [_a, _b], 0, tip="white"); text(20.5, _v - 7, _a, 1.8); text(20.5, _v + 7, _b, 1.8)
board(ASP, "asp_m", 29, 30, 128, 106, "Sight (АСП)", .012, BLK, "PANEL", shape=[(4, 0), (124, 0), (128, 4), (128, 92), (114, 106), (14, 106), (0, 92), (0, 4)], thick=40)
lamp("BREAK_L", 13, 14, 15, 17, None, (1, .10, .05), "ВЫВОД: break away, you come too near"); lamp("BREAK_R", 115, 14, 15, 17, None, (1, .10, .05), "ВЫВОД: break away, you come too near")
fill(64, 42, 52, 66, (150, 140, 112))
for _k, (_a, _b) in enumerate((("ГШ-23", "200-800 М"), ("Р-60", "0.3-2.5 КМ"), ("Р-60 ВЫС", "ДО 8 КМ"), ("ФАБ-500", "ОТ 400 М"))):
    _q = (40, 34, 26)
    cur()["text"] += [(41, 16 + 9 * _k, _a, 2.9, _q, 0, "lm"), (41, 20 + 9 * _k, "  " + _b, 2.9, _q, 0, "lm")]
for _y in (54, 58, 62, 66, 70):
    line((42, _y), (86, _y), w=.25)
text(13, 28, "БАЗА", 1.9); text(115, 28, "УГЛЫ", 1.9)
rotary("hud_base", 15, 44, "БАЗА: the wings of the target, 8, 12 or 20 metres", ["8", "12", "20"], 1, degs=[-50, 0, 50], r=7, look="pointer", size=1.9, rl=11)
knob("asp_vert", 113, 44, "УГЛЫ: moves the sight's cross up or down", .5, 8, "round", None, None)
text(14, 62, "СС", 1.9); toggle("asp_gyro", 14, 74, "ГИРО / НЕПОДВ: the moving mark swims with the target, or only the fixed cross is there", ["ГИРО", "НЕПОДВ"], 0, tip="white"); text(14, 87, "ГИРО", 1.9)
knob("hud_brt", 38, 90, "ЯРКО: brightness of the moving mark", 0, 8, "round", None, None); text(38, 102, "ЯРКО", 2.0); knob("net_brt", 92, 90, "СЕТКА: brightness of the fixed cross", .7, 8, "round", None, None); text(92, 102, "СЕТКА", 2.0)
text(113, 66, "ЯРКО", 1.9); toggle("hud_lamp", 113, 77, "ЛАМПА: the sight's lamp, or its spare one", ["ОСН", "ЗАП"], 0, tip="white"); text(113, 90, "ЗАП", 1.9)
# the distance scale over it, seen through the two windows
board(ASP, "asp_s", 33, 2, 120, 25, "Distance to the target", .006, (22, 23, 24), "PANEL", shape=[(8, 0), (112, 0), (120, 12), (120, 25), (0, 25), (0, 12)], thick=30)
for _k in range(9):
    _x = 24 + 9 * _k
    line((_x, 8), (_x, 12), w=.5); text(_x, 5, str(_k), 2.1); line((_x + 4.5, 9.5), (_x + 4.5, 12), w=.35)
line((20, 12), (100, 12), w=.5); text(10, 18, "КМ", 2.0)
item("needle", "asp_d", 60, 18.5, "ДАЛЬНОСТЬ: distance to the target in kilometres", r=45, length=.10, look="bar_v", cal=((0, -1), (8, 1)), slide=(1, 0), drive="asp_d", up=1.2, col="RedPaint")
text(110, 18, "Д", 2.4)

# --- main panel, left ------------------------------------------------------------------------------------------------------
L_ = [(184, 976), (872, 976), (872, 1590), (325, 1590)]
front(MAIN, "m_left", 184, 976, 872, 1590, "Flight instruments", shape=L_)
jewel("RA_LOW", *at(243, 1036), RED_, "ОПАСН ВЫСОТА: you are below the height set on the radar altimeter"); TG(*at(243, 1001), "ОПАСН ВЫСОТА", 1.5)
item("pull", "em_brk", *at(338, 1020), "АВАР ТОРМОЖ: wheel brakes with the spare compressed air", look="pull_knob", pos=["IN", "OUT"], start=0, travel=.020); text(*at(338, 1062), "АВАР ТОРМОЖ", 1.6, "plate")
toggle("mpp", *at(440, 1028), "ДАЛЬН / БЛИЖН: marker beacons on the way, or near the field", ["ДАЛЬН", "БЛИЖН"], 1, side=True); TG(*at(410, 1000), "ДАЛЬН", 1.5); TG(*at(474, 1000), "БЛИЖН", 1.5)
item("lever", "pbrake", *at(520, 1012), "ТОРМОЗ П.К.: the nose wheel's brake, holds the aircraft while the engine starts. ВЫКЛ before you taxi", look="steel_lever", pos=["ВКЛ", "ВЫКЛ"], start=0, swing=(-30, 30)); TG(*at(520, 991), "ТОРМОЗ П.К.", 1.4)
jewel("MARKER", *at(580, 1036), GRN, "МАРКЕР: you pass over a beacon"); item("redcap", "mc", *at(640, 1030), "СОРЦ, the master warning: look at the red lamps on the right. Press to reset", w=12, h=12, lamp="MASTER_CAUTION", glow=RED_); TG(*at(640, 991), "СОРЦ", 1.6)
item("lever", "em_tank", *at(708, 1036), "СБРОС КР БАКОВ: throws the tanks under the wings off (none are carried)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="Yellow"); TG(*at(770, 995), "СБРОС\nКР БАКОВ", 1.5)
capbut("ksi_sync", *at(780, 1085), "СОГЛАС КСИ: brings the compass in line with the magnetic one. Hold it", 6, (40, 40, 42)); TG(*at(780, 1056), "КСИ", 1.7)
IAS = tuple((k * 100, k * 36) for k in range(0, 11)) + ((1500, 540),)
dial("ias", *at(343, 1182), 33, "AIRSPEED (УС-1600), km/h x100: once round is 1000, the window counts them", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(1, 10)}, 20, 100, ("СКОРОСТЬ",), drive="ias_r"); window("ias_k", *at(343, 1222), (0,), "ias_k", 4.2, 6.0)
dial("alt", *at(384, 1338), 29, "ALTIMETER (ВДИ-30), metres x100: the small dial counts the kilometres", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt_m")
cur()["dials"].append(dict(id="alt_s", u=at(384, 1338)[0], v=at(384, 1338)[1], r=13, cal=((0, 0), (30, 360)), labels={0: "0", 5: "5", 10: "10", 15: "15", 20: "20", 25: "25"}, minor=1, major=5, title=(), arcs=(), ring=None, bare=True))
item("needle", "alt_kmn", *at(384, 1338), "Height, kilometres", r=13, length=.82, look="white", cal=((0, 0), (30, 360)), drive="alt_kmf", up=-2.8)
knob("baro_set", *at(322, 1398), "Altimeter: pressure on the ground", .5, 5, "black", None, None); window("baro", *at(384, 1388), (2, 1, 0), "baro", 2.6, 4.0)
dial("ralt", *at(412, 1485), 27.5, "RADAR ALTIMETER (РВ-УМ), metres above the ground", ((0, -126), (20, -96), (40, -62), (60, -24), (100, 14), (200, 52), (300, 78), (400, 100), (600, 132)), {k: str(k) for k in (0, 20, 40, 60, 100, 200, 300, 400, 600)}, 0, 0, ("МЕТРЫ", "ВЫСОТА"))
item("needle", "ra_bug", *at(412, 1485), "The height it warns you at", r=27.5, look="tick", length=1, cal=((0, -126), (20, -96), (40, -62), (60, -24), (100, 14), (200, 52), (300, 78), (400, 100), (600, 132)), drive="ra_bug", up=-2.4)
near(343, 1182, 33, 48); near(384, 1338, 29, -42); near(412, 1485, 27.5, 40)
# attitude: pale above, black below, the little aeroplane banks
_a = at(588, 1192)
board(MAIN, "i_adi", (588 - CX) * K - 47, (1192 - 970) * K - 47, 94, 96, "Attitude", .011, (24, 25, 26), "INST", shape=[(12, 0), (82, 0), (94, 14), (94, 84), (82, 96), (12, 96), (0, 84), (0, 14)])
item("adi_ball", "adi", 47, 47, "ATTITUDE (КПП): the band behind shows how far the nose is up or down", r=41, ratio=1.7, bare=True, drive="c_"); item("bird", "bank", 47, 47, "ATTITUDE: the little aeroplane banks as you do", r=41, cal=((-180, -180), (180, 180)), drive="bank")
item("needle", "ils_v", 47, 47, "Steering bar: fly towards it", r=32, length=.62, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.6, col="Yellow"); item("needle", "ils_h", 47, 47, "Glide slope bar: fly towards it", r=32, length=.62, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.2, col="Yellow")
item("flag", "att_flag", 24, 22, "АГ: the gyro has no power, or still runs up", w=9, h=7, legend="АГ", drive="att_flag")
capbut("adi_cage", 8, 88, "АРРЕТИР: cages the gyro, the horizon settles quickly. Hold it", 3.6, (150, 40, 36)); knob("adi_trim", 86, 88, "Attitude: moves the pitch band up or down", .5, 4, "black", None, None)
board(MAIN, "i_hsi", (604 - CX) * K - 46, (1410 - 970) * K - 46, 92, 92, "Course", .009, (18, 19, 20), "INST", shape=[(14, 0), (78, 0), (92, 14), (92, 78), (78, 92), (14, 92), (0, 78), (0, 14)])
item("hsi_card", "hsi", 46, 46, "COURSE (НПП): the card turns with the aircraft", r=41, plain=True)
item("needle", "hsi_crs", 46, 46, "Course set (ЗК)", r=37, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs"); item("needle", "hsi_brg", 46, 46, "Bearing to the beacon or the radio station", r=38, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", 46, 24, "К: compass without power, or the gyro still runs up", w=8, h=6, legend="К", drive="hsi_flag"); knob("hsi_crsk", 85, 85, "ЗК: sets the course arrow", 0, 5, "black", None, None)
DA = ((-200, -250), (-100, -202), (-50, -170), (-20, -138), (-10, -118), (0, -90), (10, -62), (20, -42), (50, -10), (100, 22), (200, 70))
front(MAIN, "m_da", 712, 1120, 868, 1296, "Climb and turn", .0088, base=TEAL, shape=[(712, 1120), (868, 1120), (868, 1296), (712, 1296)])
dial("vsi", *at(793, 1208), 31, "CLIMB AND TURN (ДА-200): climb in metres a second", DA, {k: str(abs(k)) for k in (-200, -100, -50, -20, 0, 20, 50, 100, 200)}, 10, 50, ())
item("needle", "turn", *at(793, 1208), "Rate of turn", r=31, length=.70, look="turn", cal=((-1, -28), (1, 28)), drive="turn", up=-1.2, col="Yellow"); cur()["tubes"] = [(*at(793, 1250), 26, 6)]
item("needle", "slip", *at(793, 1250), "Slip ball: keep it in the middle", r=13, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="slip", up=-2.6)
front(MAIN, "m_left2", 700, 1300, 872, 1590, "Mach number, clock", .0088, base=TEAL, shape=[(712, 1300), (868, 1300), (868, 1586), (724, 1586), (712, 1574)])
dial("mach", *at(793, 1380), 27, "TRUE SPEED, thousands of km/h (broad needle), and MACH number (thin needle)", ((.6, 0), (3.0, 330)), {.6: ".6", 1.0: "1", 1.4: "1.4", 1.8: "1.8", 2.2: "2.2", 2.6: "2.6", 3.0: "3"}, .1, .4, ("V.С.т", "М"), drive="tas_k", length=.7); item("needle", "mach_n", *at(793, 1380), "MACH number", r=27, length=.86, look="small", cal=((.6, 0), (3.0, 330)), drive="mach", up=-1.2)
dial("clk_m", *at(793, 1516), 27, "CLOCK (АЧС-1): your phone's time", ((0, 0), (60, 360)), {k * 5: str(k) for k in range(1, 13)}, 1, 5, ("АЧС-1",), length=.82); item("needle", "clk_h", *at(793, 1516), "Clock", r=27, length=.54, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3); item("needle", "clk_s", *at(793, 1516), "Clock, seconds", r=27, length=.86, look="small", cal=((0, 0), (60, 360)), drive="clk_s", up=-1.0)
nut("clk_l", *at(730, 1572), "Clock: sets the stopwatch to nought", 4.5, (222, 220, 206)); nut("clk_r", *at(856, 1572), "Clock: starts and stops the stopwatch", 4.5, (222, 220, 206))
near(793, 1380, 27, -42, 42)

# --- main panel, right -------------------------------------------------------------------------------------------------------
front(MAIN, "m_right", 878, 976, 1536, 1590, "Radar, engine, fuel", shape=[(878, 976), (1536, 976), (1400, 1590), (878, 1590)])
window("dme", *at(1405, 1046), (2, 1, 0), "way_km", 6.0, 8.4); TG(*at(1405, 1015), "ДАЛЬНОСТЬ   КМ", 1.7)
jewel("T_OIL", *at(1262, 1178), RED_, "МАСЛО: the engine's oil pressure is low"); TG(*at(1262, 1146), "МАСЛО", 1.7)
RPM = ((0, 65), (20, 115), (40, 170), (60, 232), (80, 290), (100, 365), (110, 400))
dial("rpm1", *at(1376, 1182), 33, "ОБОРОТЫ: the engine's two spools, per cent. Needle 2 is the high pressure one, needle 1 the low pressure one", RPM, {0: "0", 20: "20", 40: "40", 60: "60", 80: "80", 100: "100%"}, 2, 10, ("ОБОРОТЫ",), arcs=((94, 101, B_ARC), (101, 104, YEL), (104, 109, R_ARC)), drive="rpm_hp"); item("needle", "rpm2", *at(1376, 1182), "ОБОРОТЫ: the low pressure spool, per cent", r=33, length=.62, look="white", cal=RPM, drive="rpm_lp", up=-1.0)
dial("egt", *at(1348, 1352), 28, "ТЕМПЕРАТУРА: the engine's gas, C x100. About 400 at idle, 700 at full power", ((300, -100), (400, -72), (500, -44), (600, -8), (700, 30), (800, 74), (900, 118)), {k * 100: str(k) for k in range(3, 10)}, 20, 100, ("x100°C",), arcs=((300, 460, B_ARC), (700, 760, YEL), (760, 800, R_ARC)))
dial("fuel_l", *at(1314, 1496), 27, "ТОПЛИВО: fuel inside, litres x1000", ((0, 205), (1, 255), (2, 320), (3, 360), (4, 400), (5, 455), (6, 525)), {k: str(k) for k in range(7)}, .2, 1, ("x1000 ЛИТРЫ",), arcs=((0, .6, R_ARC),)); item("fuelcap", "fuel_cap", *at(1314, 1496), "Fuel gauge", r=6.5)
near(1376, 1182, 33, -40, 138); near(1348, 1352, 28, -38, 46); near(1314, 1496, 27, -46, 46)
HY = ((0, -120), (300, 120))
dial("hyd_g", *at(1180, 1522), 20, "ГИДРОСИСТЕМЫ: pressure of the main system (broad) and the boosters' one (thin), kg/cm² x100. 210 is right", HY, {0: "0", 100: "1", 200: "2", 300: "3"}, 20, 100, ("x100",), arcs=((180, 215, G_ARC),)); item("needle", "hyd_b", *at(1180, 1522), "ГИДРОСИСТЕМА, boosters", r=20, length=.86, look="small", cal=HY, drive="hyd_b", up=-1.1)
jewel("ARR", *at(1172, 1442), RED_, "АРРЕТИР: the gyros of attitude and course still run up"); TG(*at(1170, 1412), "АРРЕТИР", 1.5)
dial("volt", *at(918, 1556), 12, "VOLTMETER, volts x10", ((0, -120), (30, 120)), {0: "0", 10: "1", 20: "2", 30: "3"}, 2, 10, ("V",), arcs=((24, 29, G_ARC),))
for _i, _x, _n in (("jett_out", 982, "АВАР СБРОС, outer pylons: throws off what hangs there"), ("jett_in", 1082, "АВАР СБРОС, inner pylons: throws off what hangs there")):
    item("plug", _i, *at(_x, 1560), _n, r=10)
TG(*at(1032, 1522), "АВАР СБРОС ПОДВЕСОК", 1.5)
lights(at(1288, 1048), at(1032, 1562)); _s = at(1236, 1368)
fill(*_s, 27, 64, BLK)
lampset([("T4_MRK", "МАРКЕР", (1, 1, .9), "МАРКЕР: you pass over a beacon"), ("T4_CONE", "КОНУС\nВЫПУЩЕН", GRN, "КОНУС: the intake's cone is out"), ("T4_ARU", "СТАБ НА\nПОСАДКУ", GRN, "СТАБИЛИЗ НА ПОСАДКУ: the tailplane has its full travel"), ("T4_TRIM", "ТРИММ\nЭФ СТ", GRN, "ТРИММЕР: the trim stands in the middle")], _s[0], _s[1] - 24, 24, 13, 1, 0, 15.5, 2.5)
# radar: jamming filters, the scope
front(MAIN, "pmx", 924, 992, 1232, 1098, "Radar: against jamming (ПОМЕХИ)", .008, BLK, screwed=False); text(*at(1078, 1004), "П   О   М   Е   Х   И", 2.3)
for _k, (_i, _s, _n) in enumerate((("pm_cont", "НЕПР", "against continuous jamming"), ("pm_imp", "ПРЕР", "against pulsed jamming"), ("pm_pas", "ПАСС", "against chaff"), ("pm_met", "МЕТЕО", "against rain clouds"), ("pm_iff", "ЗАПРОС", "ЗАПРОС: asks the target whether it is a friend"), ("pm_low", "НИЗ", "for low flying targets"), ("pm_test", "КОНТР", "КОНТРОЛЬ: the radar tests itself, hold it"), ("pm_rst", "СБРОС", "СБРОС: lets the target go"))):
    _u, _v = 17 + 33 * (_k % 4), 17 + 19.5 * (_k // 4)
    button(_i, _u, _v, "RADAR: " + _n, 13, 9, _s, _i.upper(), "square", (52, 54, 54), glow=GRN)
SCOPE = Face(MAIN.at((1045 - CX) * K - 60, (1268 - 970) * K - 62, .034), 0, 20)
board(SCOPE, "scope", 0, 0, 120, 120, "Radar scope (РП-22)", .002, (16, 17, 17), "PANEL", shape=ring(28, 58, 60, 60), thick=6)
screen("scr", 60, 60, 102, 102, "RADAR SCOPE (РП-22): up is away from you, sideways the angle off the nose, 30 km. The marks are aircraft", (0, 0, 1, 1), round=True)

# --- pedestal ------------------------------------------------------------------------------------------------------------------
PED = Face(D(2.706, .428), 0, 5)
board(PED, "ped1", -62, 0, 124, 40, "Emergency launch, pitot heat", .004, light="PANEL")
item("plug", "em_fire", 16, 17, "АВАР ПУСК: fires the missiles without the sight's leave (kept from working here)", r=8.5); text(16, 33, "АВАР ПУСК", 1.6, "plate")
toggle("fuse", 48, 22, "ВЗРЫВ / НЕВЗРЫВ: whether what is thrown off explodes (guarded)", ["ВЗРЫВ", "НЕВЗРЫВ"], 1, tip="guard"); TG(48, 6, "ВЗРЫВ", 1.5)
toggle("tact", 72, 22, "ТАКТИЧ СБРОС: bombs leave without their fuses", ["ВКЛ", "ОТКЛ"], 1); TG(72, 6, "ТАКТИЧ", 1.5)
toggle("pvd_main", 94, 22, "ОБОГРЕВ ПВД: heat for the main pitot tube and the windscreen", ON, 1); TG(93, 6, "ПВД ОСН", 1.4); toggle("pvd_side", 114, 22, "ОБОГРЕВ ПВД БОРТ: heat for the spare pitot tube", ON, 1); TG(112.5, 36, "ПВД БОРТ", 1.4)
board(PED, "ped2", -62, 42, 124, 150, "Oil, cabin and brake pressure", .004, light="PANEL")
dial("oil_p", 28, 22, 15, "МАСЛО: oil pressure, kg/cm². 3 to 4 is right, at least 1 at idle", ((0, -130), (8, 130)), {0: "0", 2: "2", 4: "4", 6: "6", 8: "8"}, .5, 2, ("КГ",), arcs=((1, 4.5, G_ARC), (0, 1, R_ARC)))
rotary("ra_set", 28, 66, "ОПАСНАЯ ВЫСОТА: the height the radar altimeter warns you at, metres", ["ВЫКЛ", "50", "100", "150", "200", "250", "300", "400"], 2, degs=[-130, -95, -60, -25, 10, 45, 80, 115], r=10, look="pointer", size=2.0, rl=15.5); text(28, 84, "МЕТРЫ", 1.7)
dial("cab_h", 28, 120, 21, "КАБИНА: height of the cockpit's air in kilometres, and its pressure over the outside (small needle)", ((0, -135), (18, 135)), {k: str(k) for k in range(0, 19, 3)}, 1, 3, ("КМ",)); item("needle", "cab_p", 28, 120, "КАБИНА: its pressure over the outside, kg/cm²", r=21, length=.5, look="small", cal=((0, 200), (.4, 160)), drive="cab_p", up=-1.1)
fill(91, 31, 58, 54, BLK); text(91, 7, "П О Д В Е С К И", 1.8)
lampset([("W_B1", "ПОДВЕС 1", GRN, "PYLON 1: a bomb hangs there"), ("W_B2", "ПОДВЕС 2", GRN, "PYLON 2: a bomb hangs there"), ("W_M1", "СС 1", GRN, "PYLON 3: an R-60 hangs there"), ("W_M2", "СС 2", GRN, "PYLON 4: an R-60 hangs there"), ("W_GUN", "ПУШКА", GRN, "GUN: loaded and ready"), ("W_TANK", "БАК\nПУСТ", AMB, "TANK under the belly is empty")], 77, 17, 26, 12, 2, 28, 14.5, 2.5)
dial("amp", 92, 82, 17, "АМПЕР-ЧАСЫ: what the batteries still hold, ampere hours x10", ((0, -130), (10, 130)), {k: str(k) for k in range(0, 11, 2)}, 1, 2, ("АМПЕР ЧАСЫ",))
dial("brk_p", 92, 124, 17, "ТОРМОЗА: pressure in the wheel brakes, kg/cm²", ((0, -130), (16, 130)), {0: "0", 4: "4", 8: "8", 12: "12", 16: "16"}, 1, 4, ("ТОРМОЗ",), arcs=((7, 11, B_ARC), (11, 16, R_ARC)))
lights((50, 9), (51, 41), (52, 99), (52, 143), (71, 67), (113, 103))

# --- THE WALLS: u from aft to fore on the left, from fore to aft on the right; the sill's strip above them (v 0 to 78) -------------
WY, WS = .775, .2995
LW, RW = Face(D(3.60, WY, -WS), 90, 1.8), Face(D(2.72, WY, WS), -90, 1.8)
LONG = 880
# the left sill: canopy lock, pressure, warm air for the suit
board(LW, "sill_l", 560, 2, 270, 74, "Canopy", .002, light="", res=1.8, screwed=False)
item("lever", "canopy", 205, 46, "ФОНАРЬ, the canopy's lever: back opens it, forward shuts and locks it", look="canopy_arm", pos=["ОТКР", "ЗАКР"], start=0, swing=(-52, 30), col="RedPaint"); TG(205, 8, "ФОНАРЬ   ОТКР - ЗАКР", 2.0)
item("lever", "seal", 120, 46, "ГЕРМЕТИЗАЦИЯ: forward blows the canopy's seal up, so that the cockpit holds its pressure", look="canopy_arm", pos=["ОТКР", "ГЕРМ"], start=0, swing=(-52, 30), col="Brown"); TG(120, 8, "ОТКР - ГЕРМ", 2.0)
fill(38, 40, 62, 40, (150, 34, 28)); text(38, 30, "ФОНАРЬ", 3.0); text(38, 38, "ЗАКРОЙ, ПОТОМ ГЕРМЕТ", 1.7); text(38, 46, "НЕ ОТКРЫВАТЬ В ПОЛЕТЕ", 1.7)
rivets((8, 10), (8, 66), (76, 10), (76, 66), (160, 66), (262, 10), (262, 66), (240, 30))
board(LW, "suit", 420, 26, 118, 44, "Suit ventilation", .002, light="", res=1.8, screwed=False); knob("suit_v", 24, 22, "ВЕНТИЛЯЦИЯ КОСТЮМА: air for the flying suit", .3, 10, "round", None, None); TG(76, 22, "ВЕНТИЛЯЦИЯ\nКОСТЮМА", 2.0)
# engine start
board(LW, "start", 128, 96, 160, 150, "Engine start", .005)
capbut("gnd_start", 32, 62, "ЗАПУСК НА ЗЕМЛЕ: press it, the starter turns the engine and lights it", 10, (62, 128, 134)); TG(32, 40, "ЗАПУСК\nНА ЗЕМЛЕ", 2.0)
toggle("start_sel", 76, 62, "ЗАПУСК ДВИГАТЕЛЯ / ХОЛОДНАЯ ПРОКРУТКА: a real start, or only turn the engine without fuel", ["ЗАПУСК", "ПРОКР"], 1, loop=2); TG(76, 38, "ЗАПУСК ДВИГ", 1.8); TG(76, 84, "ХОЛ ПРОКР", 1.7)
toggle("bus1", 124, 54, "ШИНА № 1: joins the two halves of the electrical net (guarded)", ON, 0, tip="guard"); TG(124, 30, "ШИНА № 1", 2.0)
dial("o2_eng", 124, 112, 19, "КИСЛОРОД: oxygen for lighting the engine again in flight, kg/cm²", ((0, -130), (40, 130)), {0: "0", 10: "10", 20: "20", 30: "30", 40: "40"}, 2, 10, ("КГ/СМ²",)); TG(124, 140, "ПОДПИТКА ДВИГАТЕЛЯ", 1.6)
toggle("cabin_air", 50, 118, "ПИТАНИЕ КАБИНЫ: air for the cockpit", ["ОТКР", "ЗАКР"], 0, tip="red"); TG(50, 98, "ПИТАНИЕ КАБИНЫ", 1.7); TG(50, 136, "ЗАКР", 1.6); lights((82, 110), (12, 18), (12, 136), (98, 96))
# intake: doors and cone; which beacon the needle shows
board(LW, "doors", 292, 150, 54, 158, "Intake, beacon", .005)
toggle("spp", 16, 26, "СТВОРКИ: the doors against surging, by themselves or shut", ["АВТ", "ЗАКР"], 0); toggle("cone", 40, 26, "КОНУС: the cone in the intake, by itself or by hand (it stays in)", ["АВТ", "РУЧН"], 0); TG(16, 9, "СТВОРКИ", 1.4); TG(40, 9, "КОНУС", 1.5); TG(40, 43, "РУЧН", 1.4)
knob("cone_k", 27, 64, "КОНУС by hand: how far it is out", 0, 7, "black", None, None); TG(27, 79, "РУЧНОЕ", 1.5)
toggle("gsh_heat", 16, 104, "ОБОГРЕВ ГШ: heats the visor of your helmet", ["АВТ", "ВЫКЛ"], 0); TG(16, 88, "ОБОГР ГШ", 1.4); nut("gsh_fast", 40, 104, "БЫСТР ОБОГРЕВ: heats the visor quickly, hold it", 7, (88, 62, 46))
toggle("brg_src", 27, 138, "РСБН / АРК: which station the course dial's pointer shows", ["РСБН", "АРК"], 0); TG(27, 121, "РСБН", 1.6); TG(27, 153, "АРК", 1.5)
# the row of looped switches above
board(LW, "row", 292, 84, 212, 62, "Seat, nozzle, warmth", .004)
toggle("seat_h", 20, 38, "СИДЕНЬЕ: up or down", ["ВВЕРХ", "НЕЙТР", "ВНИЗ"], 1, "СИДЕНЬЕ", loop=True)
toggle("noz_em", 54, 38, "АВАР СОПЛО: opens the nozzle when its automatics fail", ["ВКЛ", "ОТКЛ"], 1, "АВАР СОПЛО", loop=True, tip="red")
rotary("cab_heat", 94, 40, "КАБИНА: cold, by itself, or hot", ["ХОЛ", "АВТ", "ГОР"], 1, degs=[-50, 0, 50], r=7, look="pointer", size=1.8, rl=12); hoop(74, 40, 116, 40)
toggle("ident_m", 138, 38, "СОД: which answer the transponder gives", ["I", "II"], 0, "СОД", loop=True); capbut("ident", 172, 40, "ОПОЗН: identifies you on the controllers' radar", 5.5, (186, 176, 152)); TG(172, 21, "ОПОЗН", 1.7); lights((198, 20), (198, 46))
# the beacon set
board(LW, "rsbn", 352, 150, 142, 128, "Beacon and landing channels (РСБН)", .009, BLK, shape=[(16, 0), (126, 0), (142, 14), (142, 92), (112, 92), (92, 128), (12, 128), (0, 116), (0, 16)])
text(44, 42, "НАВИГАЦИЯ", 2.0); window("nav_ch", 44, 54, (1, 0), "nav_ch", 5, 7.4); text(112, 42, "ПОСАДКА", 2.0); window("ldg_ch", 112, 54, (1, 0), "ldg_ch", 5, 7.4)
rotary("nav_chk", 44, 84, "НАВИГАЦИЯ: channel of the navigation beacon", [str(k + 1) for k in range(16)], 2, -150, 20, 12, "black", hide=True); rotary("ldg_chk", 112, 76, "ПОСАДКА: channel of the landing beacon", [str(k + 1) for k in range(16)], 0, -150, 20, 8, "black", hide=True)
jewel("K_AZ", 52, 20, GRN, "КОРРЕКЦИЯ: the beacon's bearing is heard", 4); jewel("K_DME", 76, 20, GRN, "КОРРЕКЦИЯ: the beacon's distance is heard", 4); text(64, 31, "АВТ КОРРЕКЦИЯ", 1.7)
knob("rs_vol", 20, 22, "ГРОМК: loudness of the beacon's call sign", .5, 7.5, "black", None, None); text(20, 35, "ГРОМК", 1.7); toggle("az_set", 102, 18, "АЗИМУТ: sets the bearing by hand", ["+", "0", "-"], 1, tip="white"); toggle("dme_set", 124, 18, "ДАЛЬНОСТЬ: sets the distance by hand", ["+", "0", "-"], 1, tip="white"); text(113, 33, "НАЧАЛЬН УСТ", 1.6)
nut("az_zero", 22, 110, "УСТ 0 АЗИМУТА: sets the bearing to nought", 6, (112, 62, 44)); text(44, 112, "УСТ \"0\"", 1.8)
# tailplane gearing and brake chute
board(LW, "aru_b", 508, 84, 92, 62, "Tailplane gearing, brake chute", .004)
toggle("aru_m", 18, 38, "АРУ: the tailplane's gearing by itself, or by hand", ["АВТ", "РУЧ"], 0, "АРУ АВТ", loop=True, tip="red"); toggle("aru_h", 46, 38, "АРУ by hand: small or great speed", ["БОЛЬШ", "НЕЙТР", "МАЛ"], 1, "РУЧН", loop=True, tip="red")
capbut("chute", 76, 40, "ТОРМ ПАРАШЮТ: brake parachute, after touchdown", 9, (110, 62, 48)); TG(74, 21, "ТОРМ ПАРАШ", 1.5)
# the block: afterburner, air start, fire, starter
board(LW, "block", 502, 150, 98, 128, "Engine switches", .005)
for _k, (_i, _s, _n, _p, _st, _t) in enumerate((("rsbn_t", "КОНТР\nРСБН", "КОНТРОЛЬ РСБН: tests the beacon set", ["ВКЛ", "ОТКЛ"], 1, "ivory"), ("abs", "АВТ\nТОРМОЗ", "АВТОМАТ ТОРМОЖЕНИЯ: keeps the wheels from locking", ["ВКЛ", "ОТКЛ"], 0, "red"), ("ab_off", "ФОРСАЖ", "ФОРСАЖ МАКСИМАЛ: the afterburner may light, or is cut off", ["ВКЛ", "ОТКЛ"], 0, "ivory"),
                                          ("apu_pw", "АГРЕГАТ\nЗАПУСКА", "АГРЕГАТ ЗАПУСКА: power for the starter. Off again once the engine runs", ON, 1, "ivory"), ("relight", "ЗАПУСК\nВ ВОЗД", "ЗАПУСК В ВОЗДУХЕ: lights the engine again in flight", ["ЗАП", "ОТКЛ"], 1, "red"), ("pw_fire", "ПОЖАР\nОБОРУД", "ПОЖАР ОБОРУД: fire warning and extinguisher", ON, 1, "ivory"))):
    toggle(_i, 18 + 31 * (_k % 3), 42 + 58 * (_k // 3), _n, _p, _st, tip=_t); TG(18 + 31 * (_k % 3), 21 + 58 * (_k // 3), _s, 1.6)
# oxygen, lights, fire bottle
board(LW, "o2g", 604, 84, 72, 72, "Oxygen", .006); dial("o2_q", 36, 36, 27, "КИСЛОРОД (ИК-52): oxygen for you, kg/cm². The window blinks as you breathe", ((0, -135), (150, 135)), {0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("КГ/СМ²",)); lamp("O2_BR", 36, 50, 9, 5, None, (.8, .95, 1), "You breathe oxygen"); cur()["items"][-1]["bare"] = True; lights((62, 8))
board(LW, "ldg", 680, 84, 42, 72, "Landing lights", .004); toggle("ldg_lts", 20, 42, "ФАРЫ: landing light, taxi light, or in", ["ПОСАД", "РУЛЕН", "УБРАНЫ"], 2, loop=True); TG(20, 21, "ФАРЫ\nПОСАД", 1.6); TG(20, 62, "УБРАНЫ", 1.5); lights((35, 9))
board(LW, "fire", 604, 160, 82, 54, "Fire bottle", .005); toggle("fire_ext", 22, 32, "ПОЖАР, the fire bottle into the engine (guarded). First the throttle to СТОП", ["ТУШИТЬ", "ОТКЛ"], 1, tip="guard"); TG(22, 11, "ПОЖАР", 2.0)
toggle("spd_brk", 60, 32, "ТОРМОЗНЫЕ ЩИТКИ (the switch on the throttle): speed brakes in or out", ["УБР", "ВЫП"], 0, tip="wide"); TG(60, 11, "ТОРМ ЩИТКИ", 1.6); TG(60, 49, "ВЫП", 1.5)
board(LW, "o2c", 604, 218, 82, 60, "Cockpit oxygen", .004); dial("o2_cab", 30, 31, 21, "КИСЛОРОД: pressure behind the reducer, kg/cm²", ((0, -130), (20, 130)), {k: str(k) for k in range(0, 21, 4)}, 1, 4, ("КГ/СМ²",)); lights((60, 14), (66, 44))
# gear, flaps and brakes
board(LW, "gearp", 728, 84, 78, 84, "Landing gear", .006); item("lever", "gear", 44, 44, "LANDING GEAR lever: up or down. It stays down with weight on the wheels", look="gear_mig", pos=["UP", "DN"], start=1, swing=(26, -26)); TG(44, 7, "УБРАНО", 1.9); TG(44, 78, "ВЫПУЩЕНО", 1.9); text(12, 44, "Ш\nА\nС\nС\nИ", 2.4, "plate")
toggle("gear_lock", 66, 26, "ЗАЩЕЛКА: the lock that keeps the lever from being moved", ["ОТКР", "ЗАКР"], 0, tip="red")
board(LW, "pps", 692, 174, 114, 48, "Gear, flaps and brakes (ППС)", .007, BLK, shape=[(4, 0), (110, 0), (114, 4), (110, 48), (4, 48), (0, 44)])
frame_line((8, 12), (30, 10), (44, 7), (50, 4), (64, 4), (70, 7), (84, 10), (106, 12), (84, 15), (30, 15), (8, 12), w=.6)
for _i, _x, _y, _w, _h, _c, _n, _s in (("G_LEFT", 30, 21.5, 8, 7, GRN, "LEFT wheel is down and locked", None), ("G_NOSE", 57, 21.5, 8, 7, GRN, "NOSE wheel is down and locked", None), ("G_RIGHT", 84, 21.5, 8, 7, GRN, "RIGHT wheel is down and locked", None),
                                   ("GR_LEFT", 19, 21.5, 8, 7, RED_, "LEFT wheel is up", None), ("GR_NOSE", 46, 21.5, 8, 7, RED_, "NOSE wheel is up", None), ("GR_RIGHT", 95, 21.5, 8, 7, RED_, "RIGHT wheel is up", None),
                                   ("GEAR_RED", 26, 35, 34, 9, RED_, "PUT THE GEAR DOWN", "ВЫПУСТИ ШАССИ"), ("FLAP_LD", 65, 35, 28, 9, GRN, "FLAPS are out", "ЗАКР ВЫП"), ("BRK_UP", 95, 35, 24, 9, AMB, "SPEED BRAKES are out", "ЩИТКИ")):
    lamp(_i, _x, _y, _w, _h, _s, _c, _n, 2.4)
board(LW, "sau", 692, 226, 114, 54, "Autopilot (САУ)", .006, BLK, shape=[(0, 14), (18, 0), (106, 0), (114, 10), (100, 54), (0, 54)])
for _i, _u, _s, _n in (("af_dir", 15, "ДИРЕКТ", "ПОСАДКА ДИРЕКТ: the bars show the way to the runway"), ("af_land", 42, "АВТОМ", "ПОСАДКА АВТОМ: the autopilot follows the landing beam"), ("af_stab", 69, "СТАБИЛ", "СТАБИЛИЗАЦИЯ: holds course and height")):
    button(_i, _u, 40, _n, 20, 11, _s, _i.upper(), "square", (34, 74, 56), glow=GRN)
text(28, 27, "ПОСАДКА", 1.9); capbut("af_off", 54, 16, "ОТКЛ САУ: switches the autopilot's modes off", 5, (112, 62, 44)); text(38, 13, "ОТКЛ", 1.7)
jewel("SAU_ON", 84, 17, GRN, "САУ: the autopilot is ready", 4); toggle("af_low", 97, 34, "ОПАС ВЫС: brings her up again when you come too low", ["ВКЛ", "ОТКЛ"], 1, tip="white")

# --- right wall --------------------------------------------------------------------------------------------------------------------
board(RW, "sill_r", 4, 2, 200, 74, "Emergency gear, flood light", .002, light="", res=1.8, screwed=False)
item("pull", "alt_gear", 48, 44, "АВАР ШАССИ: pull it, the gear comes down with compressed air when the pressure is gone", look="tag_handle", pos=["IN", "OUT"], start=0, travel=.045); TG(48, 22, "АВАР ШАССИ", 2.3)
knob("lt_flood", 128, 40, "БЕЛЫЙ СВЕТ: flood light in the whole cockpit", 0, 11, "round", None, None); TG(168, 40, "БЕЛЫЙ СВЕТ\nЯРЧЕ", 2.0); rivets((8, 10), (8, 68), (94, 10), (94, 68), (192, 10), (192, 68))
board(RW, "jett", 440, 2, 250, 74, "Canopy jettison", .002, light="", res=1.8, screwed=False); item("pull", "can_jett", 150, 52, "СБРОС ФОНАРЯ: blows the canopy off (kept from working here)", look="jettison_arm", pos=["IN", "OUT"], start=0, travel=.012); text(96, 18, "СБРОС ФОНАРЯ", 3.4, "plate"); text(96, 27, "ТЯНИ НАЗАД", 2.2); rivets((8, 10), (8, 66), (242, 10), (242, 66))
board(RW, "t10", 6, 84, 72, 112, "Warning lamps (Т-10)", .008, BLK)
RD, AM = (1, .13, .06), (1, .62, .10)
lampset([("T_GENP", "ГЕНЕР\nПОСТ", RD, "ГЕНЕРАТОР =: no direct current"), ("T_GENX", "ГЕНЕР\nПЕРЕМ", RD, "ГЕНЕРАТОР ~: no alternating current"), ("T_FIRE", "ПОЖАР", RD, "FIRE in the engine"), ("T_HYB", "ДАВЛ\nБУСТ", RD, "СЛЕДИ ДАВЛ БУСТ: the boosters lose their hydraulic pressure"), ("T_HYO", "ДАВЛ\nОСН", RD, "СЛЕДИ ДАВЛ ОСН: the main hydraulic pressure is lost"), ("T_RES", "РАСХОДН\nБАК", RD, "РАСХОДНЫЙ БАК: the last tank runs empty"),
         ("T_IGN", "ЗАЖИГАНИЕ", AM, "ЗАЖИГАНИЕ: the starter works and lights the engine"), ("T_AB", "ФОРСАЖ", AM, "ФОРСАЖ: the afterburner burns"), ("T_NOZ", "СОПЛО\nОТКРЫТО", AM, "СОПЛО: the nozzle is open"), ("T_CAN", "ФОНАРЬ", RD, "ФОНАРЬ: the canopy is not locked")], 19, 12, 31, 17, 2, 34, 20.5, 3.0, (44, 34, 30))
board(RW, "t4f", 6, 200, 72, 94, "Fuel lamps (Т-4)", .007, BLK)
lampset([("F_TANK", "ПОДВ БАК", GRN, "The tank under the belly is empty"), ("F_1", "1 ГРУППА", GRN, "1 ГР: the first group of tanks is empty"), ("F_3", "3 ГРУППА", GRN, "3 ГР: the third group of tanks is empty"), ("F_450", "ОСТАТОК 450 Л", RD, "ОСТАТОК: 450 litres left, land")], 36, 11, 60, 13, 1, 0, 15.5, 3.2)
capbut("lamp_test", 22, 78, "КОНТРОЛЬ: hold it, every lamp must light", 7, (40, 40, 42)); text(22, 66.5, "КОНТР", 1.8); toggle("lt_day", 54, 79, "ДЕНЬ / НОЧЬ: signal lamps bright or dim", ["ДЕНЬ", "НОЧЬ"], 0, side=True, tip="white"); text(41, 89, "ДЕНЬ", 1.7); text(66, 89, "НОЧЬ", 1.7)
board(RW, "so", 82, 84, 206, 48, "Identification, threat warner", .004)
for _k, (_i, _s, _n, _p, _st) in enumerate((("sod_wave", "СОД", "СОД: wave of the transponder", ["1", "2", "3"], 0), ("sod_mode", "УВД\nРСП", "СОД: answers the air controllers or the landing radar", ["УВД", "РСП"], 0), ("pw_sod", "СОД\nВКЛ", "СОД: power of the transponder, the controllers see you", ON, 1), ("sro_em", "БЕДСТВ", "СРЗО: emergency signal", ["ВКЛ", "ОТКЛ"], 1), ("spo_on", "СПО", "СПО-10: power of the threat warner", ["СПО", "ОТКЛ"], 1), ("spo_test", "СПО\nКОНТР", "СПО-10: hold it, its lamps light one after the other", ["КОНТР", "ДЕНЬ"], 1))):
    toggle(_i, 20 + 34 * _k, 31, _n, _p, _st, loop=_k < 5, spring=(0,) if _i == "spo_test" else None); TG(20 + 34 * _k, 11, _s, 1.6)
board(RW, "adf", 82, 136, 82, 72, "Radio compass", .005); knob("spu_vol", 20, 24, "ГРОМКОСТЬ: loudness in your helmet", .6, 9, "round", None, None); TG(20, 8, "ГРОМК", 1.7); capbut("sod_id", 60, 24, "ОПОЗН СОД: the controllers' radar marks you, hold it", 6.5, (88, 62, 46)); TG(60, 8, "ОПОЗН СОД", 1.5)
rotary("sro_code", 40, 52, "СРЗО: how the identification set answers", ["ВЫКЛ", "ГРУБО", "ТОЧНО", "ГРУППА"], 1, degs=[-75, -25, 25, 75], r=8, look="pointer", size=1.6, rl=12.5)
board(RW, "rdr", 82, 212, 82, 82, "Radar (РП-22)", .008, BLK, shape=[(8, 0), (74, 0), (82, 8), (82, 74), (74, 82), (8, 82), (0, 74), (0, 8)])
for _u, _i, _l, _g, _s, _n, _p, _st in ((15, "rdr_pwr", "RD_RDY", GRN, "РЛС", "РАДИОЛОК: the radar off, getting warm (ПОДГОТ), or sending (ИЗЛУЧ)", ["ИЗЛУЧ", "ПОДГОТ", "ВЫКЛ"], 2), (41, "rdr_low", "RD_LOW", GRN, "М.ВЫС", "МАЛАЯ ВЫСОТА: the beam looks up a little, so that the ground does not blind it", ["ВКЛ", "КОМП", "ВЫКЛ"], 2), (67, "rdr_beam", "RD_BEAM", GRN, "ЛУЧ", "ЗАХВАТ: the beam stays fixed straight ahead", ["ЗАХВ", "ВЫКЛ"], 1)):
    jewel(_l, _u, 14, _g, {"RD_RDY": "РЛС: the radar is warm", "RD_LOW": "МАЛАЯ ВЫСОТА is on", "RD_BEAM": "ЛУЧ: the beam is fixed"}[_l], 4); toggle(_i, _u, 52, _n, _p, _st, tip="white"); text(_u, 27, _s, 1.9); text(_u, 37, _p[0], 1.6); text(_u, 67, "ВЫКЛ", 1.6)
text(22, 75, "ПОДГОТ В СРЕДНЕМ ПОЛОЖ", 1.3, anchor="lm")
board(RW, "keys", 168, 136, 48, 158, "Radio compass channels", .007, BLK); text(24, 9, "ПЕРЕКЛ\nПУЛЬТ", 1.9)
for _k in range(9):
    _u, _v = (15 if _k % 2 == 0 else 33), 27 + 14.6 * _k
    button("ark_%d" % (_k + 1), _u, _v, "АРК: channel %d of the radio compass" % (_k + 1), 11, 11, None, "ARK_%d" % (_k + 1), "round", (150, 146, 134)); text(_u + (11 if _k % 2 == 0 else -11), _v, str(_k + 1), 2.6)
board(RW, "radio", 220, 136, 82, 158, "Radio (Р-832)", .010, BLK, thick=14); knob("r_vol", 54, 24, "РГ: loudness of the radio", .6, 10, "black", None, None); text(28, 10, "РГ", 2.2)
toggle("r_src", 20, 48, "РАДИО / КОМП: you hear the radio, or the radio compass", ["РАДИО", "КОМП"], 0, tip="white"); text(20, 34, "РАДИО", 1.9); text(20, 62, "КОМП", 1.9); toggle("r_sq", 62, 52, "ПШ: squelch", ["ПШ", "ОТКЛ"], 0, tip="white"); text(62, 38.5, "ПШ", 1.9)
window("r_chw", 41, 78, (1, 0), "r_ch", 6, 9); text(41, 92, "К А Н А Л", 2.6); item("crossknob", "r_ch", 41, 124, "RADIO Р-832: channel", pos=[str(k) for k in range(20)], start=3, degs=[-150 + 16 * k for k in range(20)], r=20, look="cross", z=0, grab=None, col="KM_Orange"); text(10, 150, "Р-832", 1.9)
# the big board of switches
board(RW, "main", 306, 84, 196, 210, "Power of the systems", .006)
TG(98, 6, "ПОСЛЕ ПОЛЕТА ВЫКЛЮЧИ ВСЕ", 1.6)
RED_ROW = [("pw_cone", "КОНУС", "КОНУС: power for the intake's cone"), ("pw_nas", "НАСОСН\nСТАНЦ", "НАСОСНАЯ СТАНЦИЯ: the spare hydraulic pump, keeps the controls alive when the engine is out"), ("pw_trim", "ТРИММ\nЭФФЕКТ", "ТРИММЕРНЫЙ ЭФФЕКТ: power for the trim")]
ROW1 = [("pw_radio", "РАЦИЯ", "РАЦИЯ: the radio"), ("pw_ark", "АРК", "АРК: the radio compass"), ("pw_rv", "РВ\nМРП", "РВ, МРП: radar altimeter and marker receiver"), ("pw_rsbn", "РСБН", "РСБН: the beacon set"), ("pw_kpp", "КПП", "КПП: the attitude gyro's dial"), ("pw_ksi", "КСИ", "КСИ: the compass system"), ("pw_sau", "САУ", "САУ: the autopilot and its dampers"), ("pw_saut", "САУ\nТАНГ", "САУ ТАНГАЖ: the dampers' pitch channel")]
ROW2 = [("pw_ss", "ОБОГР\nСС", "ОБОГРЕВ СС: warms the missiles' seekers"), ("pw_12", "ПИТАН\n1-2", "ПИТАНИЕ 1-2: power for pylons 1 and 2"), ("pw_34", "ПИТАН\n3-4", "ПИТАНИЕ 3-4: power for pylons 3 and 4, the R-60s"), ("pw_launch", "ПУСК", "ПУСК РС: the missiles may leave"), ("pw_rec", "САМОПИС", "САМОПИСЕЦ: the flight recorder")]
ROW3 = [("pw_gun", "ПУШКА", "ПУШКА: power for the gun"), ("pw_asp", "ПРИЦЕЛ", "ПРИЦЕЛ: the sight"), ("pw_fkp", "ФКП", "ФКП: the gun camera"), ("pw_srzo", "СРЗО", "СРЗО: tells friends who you are")]
for _k, (_i, _s, _n) in enumerate(RED_ROW):
    toggle(_i, 30 + 62 * _k, 37, _n, tip="red"); TG(30 + 62 * _k, 18, _s, 1.7)
for _row, _v, _du in ((ROW1, 86, 23.6), (ROW2, 138, 23.6), (ROW3, 188, 23.6)):
    for _k, (_i, _s, _n) in enumerate(_row):
        _u = 15 + _du * _k if _i != "pw_rec" else 180
        toggle(_i, _u, _v, _n, loop=_k < 7, tip="red" if _i in ("pw_gun", "pw_launch", "pw_sau", "pw_saut") else "ivory"); TG(_u, _v - 20, _s, 1.45)
rotary("nav_l", 142, 140, "АНО, the navigation lights: off, dim, half or full", ["ВЫКЛ", "МАЛ", "СРЕДН", "ПОЛН"], 0, degs=[-75, -25, 25, 75], r=8, look="pointer", size=1.6, rl=12.5); TG(142, 119, "АНО", 1.7)
for _k, (_i, _g, _n) in enumerate((("SRZO_1", GRN, "СРЗО: its code is set"), ("SRZO_2", GRN, "СРЗО: it answers a friend's question"), ("SRZO_3", GRN, "СРЗО: it works"))):
    jewel(_i, 122 + 24 * _k, 188, _g, _n, 4.4)
TG(146, 172, "К О Д    С Р З О", 1.5); lights((60, 52), (128, 52), (190, 196), (190, 12))
board(RW, "disc", 506, 84, 74, 80, "Radio compass band", .005); rotary("adf_band", 37, 43, "ПОДДИАПАЗОНЫ АРК: band of the radio compass", ["I", "II", "III", "IV", "V", "VI", "VII", "VIII"], 1, -120, 34, 12, "black", size=2.6, rl=18); TG(37, 10, "ДИАП ВОЛН АРК", 1.7); lights((66, 70))
board(RW, "srzo", 506, 168, 74, 120, "Identification code", .008, BLK, shape=[(20, 0), (50, 6), (70, 40), (74, 90), (60, 112), (37, 120), (14, 112), (0, 90), (4, 30)]); window("iff_c", 37, 38, (1, 0), "iff_c", 6, 9); text(37, 22, "КОД СРЗО", 2.0); rotary("iff_code", 37, 84, "СРЗО: the code of the day", [str(k + 1) for k in range(12)], 3, -165, 30, 14, "round", hide=True)
board(RW, "destr", 584, 84, 58, 80, "Self-destruction of the secret parts", .005, (86, 92, 60)); toggle("destruct", 29, 42, "ВЗРЫВ: destroys the identification set after a landing among enemies (guarded, kept from working here)", ["ВЗРЫВ", "ОТКЛ"], 1, tip="guard"); TG(29, 18, "ВЗРЫВ", 2.4); text(29, 68, "ОПЛОМБИРОВАНО", 1.9, "plate")
board(RW, "card", 584, 168, 58, 120, "Radio compass stations", .002, IVORY, "", res=2.4); cur()["ink"] = (30, 32, 36); text(29, 8, "КАНАЛЫ АРК", 2.4)
for _k, (_f, _w) in enumerate(((320, "ДПРМ"), (410, "БПРМ"), (455, "ВИТТШТОК"), (512, "ПАРХИМ"), (640, "ТЕМПЛИН"), (725, "ЦЕРБСТ"), (830, "МЕРЗЕБУРГ"), (905, "ФАЛЬКЕНБЕРГ"), (975, "ЮТЕРБОГ"))):
    line((3, 14 + 11.4 * _k), (55, 14 + 11.4 * _k), w=.3); text(7, 20 + 11.4 * _k, str(_k + 1), 2.3); text(17, 20 + 11.4 * _k, str(_f), 2.2); text(26, 20 + 11.4 * _k, _w, 1.9, anchor="lm")
AZS = [("az_brk", "ТОРМ\nЩИТКИ", "speed brakes"), ("az_gear", "ШАССИ\nЗАКР", "gear and flaps"), ("az_sig", "СИГНАЛ\nШАССИ", "gear lamps, navigation lights"), ("az_cone", "УПР\nКОНУС", "intake cone and doors"), ("az_jett", "АВАР\nСБРОС", "emergency jettison"), ("az_heat", "ОБОГРЕВ", "heating"), ("az_lamp", "ТАБЛО\nСОРЦ", "signal lamps, master warning"), ("az_sus", "ПОДВЕС\nСИГН", "lamps of the pylons"), ("az_spo", "УПР\nСПО", "threat warner"), ("az_eng", "ПРИБ\nДВИГ", "engine gauges"), ("az_cab", "ПИТАН\nКАБИНЫ", "cockpit air"), ("az_chute", "ТОРМ\nПАРАШ", "brake chute")]
board(RW, "azs", 646, 84, 210, 126, "Breakers (АЗС)", .005); TG(105, 7, "АЗС: ВСЕ ВКЛЮЧЕНЫ", 1.8)
for _k, (_i, _s, _n) in enumerate(AZS):
    toggle(_i, 20 + 34 * (_k % 6), 46 + 56 * (_k // 6), "АЗС, breaker: " + _n, ON, 0, tip="white"); TG(20 + 34 * (_k % 6), 26 + 56 * (_k // 6), _s, 1.7)
board(RW, "inv", 646, 214, 120, 76, "Converters, battery heat", .005)
for _k, (_i, _s, _n) in enumerate((("inv1", "ПО-750\n№ 1", "ПО-750 № 1: converter, alternating current for radio and warnings"), ("inv2", "ПО-750\n№ 2", "ПО-750 № 2: converter, alternating current for radar and sight"), ("bat_heat", "ОБОГР\nАККУМ", "ОБОГРЕВ АККУМУЛЯТОРА: keeps the battery warm"))):
    toggle(_i, 22 + 36 * _k, 46, _n, loop=True); TG(22 + 36 * _k, 24, _s, 1.9)

# --- THE LEDGES under the walls: they slope a little towards the pilot ------------------------------------------------------------------
LY, LS, SLOPE, DEEP = .458, .2900, 74, 86
LL, RL = Face(D(3.60, LY, -LS), 90, SLOPE), Face(D(2.72, LY, LS), -90, SLOPE)
board(LL, "o2valve", 24, 4, 92, 78, "Oxygen", .004); item("rotvalve", "o2_valve", 46, 40, "ВЕНТИЛЬ О2: main valve of the oxygen, open it before the flight", r=20, pos=["ЗАКР", "ОТКР"], start=0, degs=[-50, 50]); TG(46, 72, "ВЕНТИЛЬ О2", 2.1); TG(14, 12, "ЗАКР", 1.8); TG(78, 12, "ОТКР", 1.8)
board(LL, "o2lev", 120, 4, 120, 78, "Oxygen, helmet", .005)
for _k, (_i, _s, _c, _n, _p) in enumerate((("o2_mix", "КИСЛОРОД\n100%", "Ice", "КИСЛОРОД 100%: oxygen mixed with air, or pure", ["СМЕСЬ", "100%"]), ("o2_em", "АВАР\nПОДАЧА", "RedPaint", "АВАРИЙНАЯ ПОДАЧА О2: more oxygen, in an emergency", ["ВЫКЛ", "ВКЛ"]), ("o2_vent", "ВЕНТ\nШЛЕМА", "KnobBlack", "ВЕНТИЛЯЦИЯ ШЛЕМА: blows air over the visor", ["ВЫКЛ", "ВКЛ"]))):
    item("lever", _i, 24 + 36 * _k, 42, _n, look="flapper", pos=_p, start=0, swing=(0, 62), col=_c); TG(24 + 36 * _k, 71, _s, 1.6)
board(LL, "chrel", 244, 4, 50, 78, "Brake chute release", .005); item("lever", "chute_off", 25, 40, "СБРОС ПАРАШЮТА: lets the brake parachute go (under the cover)", look="cover", pos=["COVER SHUT", "OPEN"], start=0, swing=(0, 78), col="Brown"); TG(25, 12, "СБРОС\nПАРАШЮТА", 1.6)
board(LL, "flapsp", 298, 10, 118, 58, "Flaps", .012, BLK); text(59, 9, "З А К Р Ы Л К И", 2.5)
for _i, _u, _s, _c, _n in (("fl_up", 20, "УБРАНЫ", (226, 214, 150), "FLAPS UP (УБРАНЫ)"), ("fl_to", 59, "ВЗЛЕТ", (214, 130, 110), "FLAPS for take-off (ВЗЛЕТ)"), ("fl_dn", 98, "ПОСАДКА", (150, 196, 130), "FLAPS DOWN for landing (ПОСАДКА)")):
    nut(_i, _u, 40, _n, 11, _c); text(_u, 24, _s, 2.0)
board(LL, "thrq", 420, 2, 262, 82, "Throttle", .003, res=2.2, screwed=False)
item("throttle_mig", "thr1", 84, 46, "THROTTLE: tap it over the stop at СТОП, drag it from МАЛЫЙ ГАЗ to full and on to the afterburner", travel=.112)
for _u, _s in ((44, "СТОП"), (88, "М.ГАЗ"), (158, "МАКСИМАЛ"), (212, "ФОРСАЖ")):
    TG(_u, 62, _s, 2.4)
knob("friction", 244, 56, "ТУГО: how stiff the throttle moves", .4, 9, "round", None, None); TG(244, 40, "ТУГО", 1.9)
board(LL, "nosew", 686, 4, 118, 76, "Nose wheel, trim", .004); toggle("nws", 24, 42, "УПР КОЛЕСОМ: the nose wheel turns with your steering", ["ВКЛ", "ОТКЛ"], 0, "УПР КОЛЕСОМ", loop=True); toggle("rud_trim", 74, 42, "ТРИММЕР: pitch trim forward, back, or by itself", ["ПИКИР", "НЕЙТР", "КАБРИР"], 1, "ТРИММЕР", loop=True); capbut("t_g", 102, 42, "ППК: tests the anti-g suit, it squeezes your legs", 6.5, (176, 40, 34)); TG(101, 24, "ППК", 1.7)
# right ledge
board(RL, "airp", 6, 4, 150, 78, "Compressed air", .004); knob("lt_warn", 20, 30, "ЯРКОСТЬ ТАБЛО: brightness of the signal lamps", 1, 9, "round", None, None); TG(20, 50, "ЯРК ТАБЛО", 1.6)
dial("air_p", 104, 39, 29, "ВОЗДУХ: compressed air for the brakes, canopy and gun (broad), and for emergencies (thin), kg/cm² x10", ((0, -130), (20, 130)), {0: "0", 5: "5", 10: "10", 15: "15", 20: "20"}, 1, 5, ("ВОЗДУХ", "КГ/СМ²"), arcs=((0, 5, R_ARC), (11, 15, B_ARC), (15, 20, YEL))); item("needle", "air_e", 104, 39, "ВОЗДУХ АВАР: the spare bottle, kg/cm² x10", r=29, length=.86, look="small", cal=((0, -130), (20, 130)), drive="air_e", up=-1.1); lights((60, 14), (60, 64))
board(RL, "elec", 160, 2, 262, 82, "Electrical power, pumps, gyros", .005)
EL = [("pump3", "НАСОС\n3 ГР", "НАСОС 3 ГР: fuel pump of the third group of tanks"), ("pump1", "НАСОС\n1 ГР", "НАСОС 1 ГР: fuel pump of the first group of tanks"), ("pumpr", "НАСОС\nРАСХОД", "НАСОС РАСХОДНОГО БАКА: pump of the tank that feeds the engine"), ("gyro1", "ГИРО\nОСН", "ГИРОДАТЧИК ОСН: the main gyro"), ("gyro2", "ГИРО\nЗАПАС", "ГИРОДАТЧИК ЗАПАСН: the second gyro")]
EL2 = [("em_gen", "АВАР\nПРЕОБР", "АВАРИЙНЫЙ ПРЕОБРАЗОВАТЕЛЬ: the spare converter"), ("bat", "АККУМ", "АККУМУЛЯТОР: the battery, the first switch of every start"), ("gen_dc", "ГЕНЕР\n=", "ГЕНЕРАТОР =: direct current"), ("gen_ac", "ГЕНЕР\n~", "ГЕНЕРАТОР ~: alternating current")]
for _k, (_i, _s, _n) in enumerate(EL + EL2):
    _u = 16 + 28.6 * _k
    if _i == "em_gen":
        fill(_u, 44, 24, 72, (150, 34, 28))
    toggle(_i, _u, 52, _n, loop=_i not in ("gen_ac", "em_gen"), tip="red" if _i == "bat" else "ivory"); TG(_u, 28, _s, 1.7)
board(RL, "lightp", 426, 4, 150, 78, "Lighting", .004)
for _u, _i, _s, _n in ((26, "lt_inst", "ПРИБОРЫ", "ПРИБОРНАЯ ДОСКА: lighting of the instruments"), (74, "lt_panel", "ПАНЕЛИ", "ПАНЕЛИ: lighting of the sight and the pedestal"), (122, "lt_con", "ПУЛЬТЫ", "ПУЛЬТЫ: lighting of the side panels")):
    knob(_i, _u, 38, _n, 0, 11, "bar", None, None); TG(_u, 16, _s, 1.9)
text(74, 66, "ЯРЧЕ ПО ЧАСОВОЙ", 1.8, "plate")
board(RL, "pin", 580, 4, 84, 78, "Seat", .004); item("pull", "seat_arm", 42, 40, "ЧЕКА КРЕСЛА: the ejection seat's pin. IN on the ground, OUT before take-off", look="pinflag", pos=["IN", "OUT"], start=0, travel=.022); TG(42, 14, "ЧЕКА КРЕСЛА", 2.0)

# the two red lamps either side of the sight's glass
for _s, _i in ((-1, "CUE_L"), (1, "CUE_R")):
    panel("cue_" + _i[-1].lower(), 24, 15, D(2.640, .912, _s * .143 - .012), 88, 0, name="Lamps beside the sight", light="PANEL", base=(30, 31, 31), thick=14)
    lamp(_i, 12, 7.5, 16, 8, None, (1, .14, .06), "ВЫВОД / ПУСК: steady, the missile may leave; blinking, the ground or the target is too near")

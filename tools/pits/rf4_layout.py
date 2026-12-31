"""Every panel, switch, knob, lamp and dial of the RF-4C's front cockpit (game id rf4), as data (see sheet.py).

The places of the front panel's instruments were measured off a photograph of a real RF-4C's cockpit: terrain radar
under the hood's left half, the optical viewfinder of the cameras under the right one, the threat scope beside the
horizontal situation indicator. What the switches do, the telelights and the start follow the Phantom's flight manual
(T.O. 1F-4C-1), the consoles photographs of F-4C, D and G. Guesses: exact millimetres, the small print of the camera and
radio panels, and where the radar's and the cameras' own control panels sit (on the left console here).
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text as _text

LIGHTS = ["", "INST", "ENG", "CONSOLE"]
YEL, G_ARC, R_ARC = (222, 176, 40), (70, 165, 84), (200, 46, 34)
BASE, CASE = (32, 33, 35), (24, 25, 26)
IVORY = (205, 203, 192)
SHEET = (640, 480)                       # the pictures: terrain radar, viewfinder, threat scope
DARK = dict(col=(44, 45, 47))
X0, GROUND = 10.8, 1.72


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/rf4.py: x aft from the nose, y up from its axis, s to starboard."""
    return (s, X0 - x, y + GROUND)


def reg(x, y, w, h):
    return (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])


# --- FRONT PANEL. px, py: points of the photograph -------------------------------------------------------------------
LEAN = math.radians(14)
KX, KY = 2.25, 2.15


def on(u, v, lift=0.0):
    """u to the right and v up from the panel's middle, millimetres; lift: out of its face, metres."""
    u, v = u / 1000, v / 1000
    return D(4.52 - v * math.sin(LEAN) + lift * math.cos(LEAN), .951 + v * math.cos(LEAN) + lift * math.sin(LEAN), u)


def U(px):
    return (px - 775) / KX


def V(py):
    return (560 - py) / KY


def at(px, py):
    """A point of the picture on the panel being filled."""
    return (px - _o[0]) / KX, (py - _o[1]) / KY


_o = (0, 0)


def front(id, x0, y0, x1, y1, name="", lift=.009, light="INST", base=CASE, shape=None, **kw):
    """A case between two corners of the picture."""
    global _o
    _o = (x0, y0)
    return panel(id, (x1 - x0) / KX, (y1 - y0) / KY, on(U(x0), V(y0), lift), 90 - math.degrees(LEAN), name=name, light=light, base=base, thick=min(lift * 1000, 24),
                 shape=[at(x, y) for x, y in shape] if shape else None, **kw)


def text(u, v, s, size=2.7, col=None, rot=0, anchor="mm"):
    """Words on two lines get air between them."""
    rows = s.split("\n")
    for k, t in enumerate(rows):
        _text(u, v + (k - (len(rows) - 1) / 2) * size * 1.62, t, size, col, rot, anchor)


SCALE[0] = 1.15
# terrain radar, left under the hood
front("tfrp", 412, 118, 845, 412, "Terrain radar", lift=.030, shape=[(412, 250), (430, 200), (478, 160), (560, 124), (620, 118), (845, 118), (845, 412), (412, 412)])
_oct = [(528, 138), (742, 138), (752, 148), (752, 206), (706, 252), (560, 252), (518, 206), (518, 148)]
item("pane", "tfr", *at(635, 195), "TERRAIN RADAR SCOPE (AN/APQ-99): the ground ahead, seen from the side or from above", shape=[((x - 635) / KX, (195 - y) / KY) for x, y in _oct], area=(-52, -26.5, 52, 26.5), region=reg(0, 0, 320, 164))
lamp("TA", *at(793, 148), 15, 12, "TA", AMB, "TA: terrain avoidance, the scope shows hills above your height", 6)
lamp("TF", *at(793, 196), 15, 12, "TF", GRN, "TF: terrain following, the steering bar leads you over the hills", 6)
lamp("E_G", *at(630, 292), 15, 13, "E-G", AMB, "E-G: the radar's test pattern stands on the scope", 6)
knob("tfr_ret", *at(452, 290), "CURSORS / RETICLE: brightness of the marks on the scope", .7, 13, "grey", None, None); text(*at(460, 340), "CURSORS\nRETICLE", 2.4)
knob("tfr_thr", *at(545, 338), "THRESHOLD: how strong an echo must be to show", .5, 12, "red", None, None); text(*at(545, 296), "THRESHOLD", 2.6)
rotary("tfr_clr", *at(712, 338), "SET CLEARANCE: the height over the hills, feet, that the radar leads you at", ["200", "300", "500", "750", "1000", "1500", "2000"], 2, -120, 40, 12, "yellow", hide=True); text(*at(712, 292), "SET CLR", 2.8); text(*at(664, 372), "200", 2.6); text(*at(764, 372), "2000", 2.6)
knob("tfr_brt", *at(798, 298), "CONTRAST / BRILLIANCE of the scope, dark at the left stop", .8, 13, "grey", None, None); text(*at(800, 350), "CONT\nBRIL", 2.4)

# the viewfinder of the cameras
front("vfp", 850, 118, 1300, 492, "Viewfinder", lift=.034, base=(27, 28, 29), shape=[(850, 330), (900, 300), (930, 118), (1262, 118), (1285, 300), (1300, 330), (1300, 492), (850, 492)])
screen("vf", *at(1096, 268), 130, 130, "OPTICAL VIEWFINDER (LA-313): the ground ahead and below, as the cameras will see it", reg(320, 0, 320, 320), round=True)
knob("vf_dim", *at(884, 352), "VIEWFINDER: brightness, off at the left stop", .75, 8, "black", None, None); text(*at(876, 384), "DIM", 2.4)
toggle("vf_pwr", *at(908, 428), "VIEWFINDER: ON or OFF", ["ON", "OFF"], 1, size=2.2, gap=11)
for _id, _x, _s, _n, _p, _st in (("vf_auto", 970, "V/H", "GROUND SPEED for the cameras and the viewfinder: worked out by itself, or off", ["AUTO", "OFF"], 0), ("vf_drift", 1040, "DRIFT", "DRIFT lines: turned by the wind and your track, or straight ahead", ["TRK", "HDG"], 0), ("vf_wide", 1112, "ANGLE", "VIEW: WIDE ANGLE, or TELEPHOTO for a close look", ["TEL", "WIDE"], 1), ("vf_down", 1184, "LOOK", "The viewfinder looks AHEAD, or DOWN past the nose", ["AHEAD", "DOWN"], 0)):
    toggle(_id, *at(_x, 452), _n, _p, _st, size=2.2, gap=10.5)
window("vf_h", *at(1254, 470), (3, 2, 1, 0), "vf_h", 3.8, 6); text(*at(1254, 448), "ALT FEET", 1.9)
window("vf_v", *at(1254, 418), (2, 1, 0), "vf_v", 3.8, 6); text(*at(1254, 397), "KNOTS", 1.9)

# fire warning and master caution, right of it under the hood
front("firep", 1308, 332, 1478, 470, "Fire warning", lift=.006, light="ENG", shape=[(1308, 332), (1478, 332), (1478, 470), (1308, 470)])
for _e, _x in ((1, 1346), (2, 1400)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    lamp("FIRE_%d" % _e, *at(_x, 352), 21, 12, "FIRE", RED_, f"{_w} ENGINE FIRE", 5); lamp("OVHT_%d" % _e, *at(_x, 382), 21, 11, "OVERHT", RED_, f"{_w} ENGINE OVERHEAT: hot gas leaks into its bay", 4.2)
button("fire_t", *at(1450, 366), "FIRE TEST: hold, the four red lights must come on", 9, 9, None, None, "round", (180, 40, 30)); text(*at(1450, 344), "TEST", 2.2)
button("mc", *at(1392, 436), "MASTER CAUTION: a telelight is on. Press it to put this light out", 62, 18, "MASTER CAUTION", "MASTER_CAUTION", glow=AMB, **DARK)

# left edge: callsign plate, warning lights, true airspeed, radio channel
front("callp", 318, 400, 418, 462, "Radio call", lift=.004); text(*at(368, 418), "RADIO CALL", 2.6); text(*at(368, 444), "80554", 5)
front("lwarn", 135, 402, 312, 462, "Warnings", lift=.004)
lamp("WHEELS", *at(180, 432), 32, 14, "WHEELS", RED_, "WHEELS: you are low and slow and they are not down", 6); lamp("REFUEL", *at(266, 432), 32, 14, "REFUEL\nREADY", GRN, "The air refuelling door is open", 5)
front("tasp", 135, 468, 206, 660, "True airspeed, radio channel", lift=.006)
window("tas", *at(170, 505), (3, 2, 1, 0), "tas", 4.6, 8); text(*at(170, 480), "TRUE AIRSPD", 2.0); text(*at(170, 530), "KNOTS", 2.2)
window("uhf_ch", *at(170, 588), (1, 0), "uhf_ch", 6.5, 11); text(*at(170, 560), "UHF CHAN", 2.4); lamp("INST_PWR", *at(170, 636), 24, 9, "INST PWR", AMB, "The flight instruments have no steady power", 3.6)

# height over ground, speed, angle of attack
front("ralt", 212, 468, 414, 660, "Radar altimeter")
dial("radalt", *at(312, 562), 34, "RADAR ALTIMETER: height over the ground, feet x100. The striped flag: it is off, or you are too high", ((0, 180), (100, 208), (200, 235), (300, 262), (400, 289), (500, 316), (1000, 365), (2000, 410), (3000, 440), (5000, 490)), {0: "0", 100: "1", 200: "2", 300: "3", 400: "4", 500: "5", 1000: "10", 3000: "30", 5000: "50"}, 50, 100, ()); text(*at(312, 540), "RADAR ALTITUDE\nFEET x100", 2.2)
item("needle", "ralt_bug", *at(312, 562), "Low altitude marker: its knob sets it", r=34, look="bug", length=1, cal=((0, 180), (100, 208), (200, 235), (300, 262), (400, 289), (500, 316), (1000, 365), (2000, 410), (3000, 440), (5000, 490)), drive="ralt_bug")
item("flag", "ralt_flag", *at(312, 598), "Radar altimeter: off or too high", w=16, h=7, legend="OFF", drive="ralt_flag")
knob("ralt_set", *at(394, 642), "RADAR ALTIMETER: OFF at the left stop, then on; it sets the marker at which LOW lights", 0, 5.5, "grey", None, None); lamp("RALT_LOW", *at(234, 488), 11, 8, "LOW", RED_, "You are below the radar altimeter's marker", 4)
front("iasp", 424, 415, 622, 612, "Airspeed and Mach")
dial("ias", *at(523, 512), 38, "AIRSPEED, knots x100, and Mach number", ((0, 0), (80, 20), (200, 95), (300, 150), (400, 192), (600, 255), (800, 318), (850, 330)), {100: "1", 150: "1.5", 200: "2", 250: "2.5", 300: "3", 400: "4", 500: "5", 600: "6", 700: "7", 800: "8"}, 10, 50, ())
window("mach", *at(523, 545), (2, 1, 0), "mach100", 4.4, 6.5); text(*at(523, 528), "MACH x100", 2.0); text(*at(523, 484), "KNOTS", 2.8)
front("aoap", 446, 620, 588, 752, "Angle of attack")
dial("aoa", *at(516, 686), 27.5, "ANGLE OF ATTACK, units: 19 for landing, 22 and more shakes", ((0, 240), (10, 330), (20, 430), (30, 530)), {k: str(k) for k in range(0, 31, 5)}, 1, 5, ("ANGLE OF", "ATTACK"), arcs=((18, 20, G_ARC), (22, 30, R_ARC)))

# the cameras: which ones run
front("camb", 132, 668, 412, 768, "Cameras", lift=.010)
for _k, (_s, _n) in enumerate((("FWD", "FORWARD camera, KS-87: ahead under the nose"), ("L OBL", "LEFT OBLIQUE camera"), ("VERT", "VERTICAL camera: straight down"), ("R OBL", "RIGHT OBLIQUE camera"), ("PAN LO", "LOW PANORAMIC camera, KA-56: from horizon to horizon at low level"),
                               ("PAN HI", "HIGH PANORAMIC camera, KA-91"), ("IR", "INFRARED SCANNER: warm engines show at night"), ("SLAR", "SIDE LOOKING RADAR"), ("FLASH", "PHOTOFLASH cartridges for pictures at night"), ("ALL", "ALL cameras on, or all off"))):
    button("cam_%d" % _k, *at(160 + 46 * (_k % 5), 694 + 46 * (_k // 5)), _n + ". Press: on or off", 18, 13, _s, "CAM_%d" % _k, glow=GRN, latch=_k < 9, **DARK)
knob("cam_dim", *at(390, 694), "Camera lights: brightness", .8, 6.5, "black", None, None); knob("cam_ovl", *at(390, 742), "OVERLAP between one picture and the next", .6, 6.5, "black", None, None); text(*at(390, 718), "DIM  O'LAP", 1.8)
front("accp", 134, 776, 268, 902, "Acceleration")
dial("gmeter", *at(201, 839), 25.5, "ACCELERATION, g", ((-4, -200), (0, -100), (10, 130)), {k: str(k) for k in range(-4, 11, 2)}, 1, 2, ("ACCEL", "G"), arcs=((8, 10, R_ARC),))
front("cntp", 160, 908, 262, 948, "Pictures", lift=.005); window("exp", *at(211, 922), (2, 1, 0), "exp", 5, 8); text(*at(211, 941), "EXPOSURES", 2.0)
front("recp", 274, 776, 412, 955, "Recon selector", lift=.008)
toggle("cam_op", *at(343, 826), "CAMERAS: OPERATE lets FIRE take pictures, STANDBY warms them, OFF", ["OPR", "STBY", "OFF"], 2, tip="wide", size=2.6, gap=13); text(*at(300, 826), "RECON\nSELECT", 2.2)
rotary("cam_f", *at(302, 878), "FAIL SELECT: which film counter speaks when a camera jams", ["FWD", "STA"], 0, -40, 80, 5, "black", hide=True); rotary("cam_ej", *at(384, 878), "CASSETTE EJECT: the film's box falls out (blocked)", ["SAFE", "EJECT"], 0, -40, 80, 5, "black", hide=True); text(*at(343, 878), "FAIL   EJECT", 2.0)
window("film_f", *at(311, 920), (1, 0), "film", 5, 8); window("film_s", *at(375, 920), (1, 0), "film", 5, 8); text(*at(343, 900), "FILM REMAIN", 2.4); text(*at(343, 944), "FWD         STA", 2.2)

# the threat scope
front("rwrp", 418, 760, 608, 938, "Threat warning", lift=.008, base=(96, 100, 100)); cur()["ink"] = (20, 21, 22)
screen("rwr", *at(513, 852), 68, 68, "THREAT SCOPE (ALR-46): the radars that look at you, your nose is up", reg(0, 320, 160, 160), round=True)
knob("rwr_int", *at(434, 776), "THREAT SCOPE: brightness", .8, 5, "black", None, None); text(*at(513, 767), "IP-1310/ALR", 2.4)

# attitude and course
front("adip", 638, 432, 936, 734, "Attitude", lift=.012)
item("adi_ball", "adi", *at(787, 570), "ATTITUDE DIRECTOR INDICATOR", r=46, ratio=1.7, drive="")
item("flag", "att_flag", *at(706, 636), "Attitude: no power, or the platform is not level yet", w=16, h=8, legend="OFF", drive="att_flag")
item("needle", "ils_v", *at(787, 570), "Bank steering bar: fly towards it", r=38, length=.72, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.5)
item("needle", "ils_h", *at(787, 570), "Pitch steering bar: with the radar at TF it leads you over the hills", r=38, length=.72, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.0)
item("needle", "turn", *at(787, 708), "Rate of turn", r=18, length=.16, look="bar_v", cal=((-1, 0), (1, 0)), slide=(1, 0), drive="turn", up=1); line(at(745, 716), at(765, 716)); line(at(777, 716), at(797, 716)); line(at(809, 716), at(829, 716))
knob("adi_trim", *at(912, 712), "Attitude: pitch trim", .5, 8, "grey", None, None)
front("hsip", 628, 740, 908, 992, "Horizontal situation", lift=.012)
item("hsi_card", "hsi", *at(768, 852), "HORIZONTAL SITUATION INDICATOR: the card turns with the aircraft", r=43, plain=True)
item("needle", "hsi_bug", *at(768, 852), "Heading marker", r=43, look="bug", length=1, cal=((0, 0), (360, 360)), drive="hsi_bug")
item("needle", "hsi_crs", *at(768, 852), "Course arrow", r=40, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs")
item("needle", "hsi_brg", *at(768, 852), "Bearing to the beacon or the target", r=41, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", *at(768, 806), "Compass: no power, or still aligning", w=16, h=7, legend="OFF", drive="hsi_flag")
window("dme", *at(666, 766), (3, 2, 1, 0), "dme", 4.4, 7); text(*at(664, 784), "MILES x10", 2.0); window("crsw", *at(874, 766), (2, 1, 0), "course", 4.4, 7); text(*at(874, 784), "COURSE", 2.0)
knob("hsi_hdg", *at(650, 968), "HEADING marker", 0, 9.5, "bar", None, None); knob("hsi_crsk", *at(886, 968), "COURSE", 0, 9.5, "bar", None, None); text(*at(692, 978), "HDG SET", 2.2); text(*at(842, 978), "CRS SET", 2.2)

# height, vertical speed, standby horizon, what the needles follow
front("altp", 944, 498, 1168, 656, "Altimeter")
dial("alt", *at(1058, 577), 34, "ALTIMETER, feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, ())
window("altn", *at(1044, 577), (4, 3, 2), "alt", 6, 9); text(*at(1082, 579), "00", 6); text(*at(1058, 552), "ALT", 3.2); window("baro", *at(1058, 610), (3, 2, 1, 0), "baro", 3.6, 5.4)
knob("baro_set", *at(962, 640), "Altimeter setting", .5, 5, "grey", None, None)
front("vvip", 976, 668, 1112, 792, "Vertical velocity", lift=.012)
dial("vvi", *at(1044, 730), 25.5, "VERTICAL VELOCITY, feet a minute x1000", ((-6, -260), (-2, -170), (0, -90), (2, -10), (6, 80)), {-6: "6", -4: "4", -2: "2", 0: "0", 2: "2", 4: "4", 6: "6"}, 1, 2, ("1000 FPM",))
front("saip", 936, 798, 1090, 914, "Standby horizon", lift=.014)
item("sai_ball", "sai", *at(1016, 854), "STANDBY HORIZON", r=21.5, drive="", mesh=(16, 28)); item("flag", "sai_flag", *at(1016, 832), "Standby horizon: caged, or its gyro is slow", w=11, h=5, legend="OFF", drive="sai_flag")
rotary("sai_cage", *at(1074, 900), "STANDBY HORIZON: CAGE holds it still, RUN lets it work", ["CAGE", "RUN"], 0, -40, 80, 5, "black", hide=True)
front("navf", 914, 920, 1088, 1008, "Navigation function selector", lift=.010)
rotary("nav_fn", *at(958, 968), "BEARING AND DISTANCE from: TACAN, the base's beacon; NAV COMP, your target; ADF, the radio", ["TAC", "NAV", "ADF"], 1, -55, 55, 9, "pointer", size=2.2); rotary("nav_md", *at(1044, 968), "MODE of the steering bars: ATTITUDE only, HEADING marker, or NAV", ["ATT", "HDG", "NAV"], 2, -55, 55, 9, "pointer", size=2.2)

# radio frequency, right
front("uhfr", 1226, 482, 1470, 602, "UHF frequency", lift=.016)
digits("uhf_f", *at(1348, 530), (5, 4, 3, 2, 1, 0), "uhf_khz", 9, 14, AMB, "UHF radio: the frequency"); text(*at(1348, 584), "UHF  MC x1000", 2.6); text(*at(1348, 494), "FREQUENCY", 2.2)


# engines: two columns of small round gauges
def small(id, px, py, r, *a, **kw):
    front(id + "_c", px - (r + 4) * KX, py - (r + 4) * KY, px + (r + 4) * KX, py + (r + 4) * KY, "", lift=.004, light="ENG", shape=[(px + (r + 4) * KX * math.cos(t), py + (r + 4) * KY * math.sin(t)) for t in (q * math.tau / 28 for q in range(28))])
    dial(id, *at(px, py), r, *a, **kw)


small("noz1", 1222, 652, 23, "EXHAUST NOZZLES, left one: a quarter open at idle, shut at MIL, open in the afterburner", ((0, -160), (100, -20)), {0: "0", 50: "1/2", 100: "1"}, 12.5, 25, ()); text(27, 17, "NOZZLE", 2.6); text(27, 36, "L       R", 2.6)
_pn = cur()
item("needle", "noz2", 27, 27, "EXHAUST NOZZLES, right one", r=23, length=.8, look="white", cal=((0, 160), (100, 20)), drive="noz2")
small("fuel", 1366, 660, 23, "FUEL inside the aircraft, pounds x1000", ((0, -140), (13, 140)), {k: str(k) for k in range(0, 13, 2)}, 1, 2, (), arcs=((0, 1.8, R_ARC),)); text(27, 19, "FUEL", 2.6); window("fuel_n", 27, 38, (4, 3, 2, 1, 0), "fuel_lb", 3.0, 4.6)
for _e, _x in ((1, 1190), (2, 1328)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    small("ff%d" % _e, _x, 762, 22.5, f"{_w} FUEL FLOW, pounds an hour x1000", ((0, -140), (12, 140)), {k: str(k) for k in range(0, 13, 2)}, .5, 1, ("FUEL", "FLOW"))
for _e, _x in ((1, 1160), (2, 1296)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    small("rpm%d" % _e, _x, 864, 22, f"{_w} TACHOMETER, per cent: start fuel at 10, idle 65, full power 100", ((0, -140), (110, 150)), {k: str(k) for k in range(0, 111, 20)}, 2, 10, ("RPM",), arcs=((102, 110, R_ARC),))
for _e, _x in ((1, 1134), (2, 1266)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    small("egt%d" % _e, _x, 962, 21.5, f"{_w} EXHAUST GAS TEMPERATURE, C x100: 625 at full power", ((0, -140), (12, 140)), {k: str(k) for k in range(0, 13, 2)}, .5, 1, ("EXH", "x100"), arcs=((6.8, 12, R_ARC),))

# the clock, left of the panel
panel("clockp", 62, 64, on(-361, -14, .012), 90 - math.degrees(LEAN), name="Clock", light="INST", base=CASE, thick=18)
dial("clk_m", 31, 32, 26, "EIGHT DAY CLOCK (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84); item("needle", "clk_h", 31, 32, "Hour hand", r=26, length=.52, look="white", cal=((0, 0), (12, 360)), drive="clk_h")

# --- pedestal between the knees ------------------------------------------------------------------------------------------
PED = math.radians(16)
_pt = (4.590, .728)


def ped(v, lift=0.0):
    return _pt[0] + v / 1000 * math.sin(PED) + lift * math.cos(PED), _pt[1] - v / 1000 * math.cos(PED) + lift * math.sin(PED)


panel("pedp", 160, 150, D(*ped(0), -.080), 90 - math.degrees(PED), name="Pedestal", light="INST", base=(118, 123, 125), thick=4)
cur()["ink"] = (24, 25, 26)
panel("bombm", 42, 142, D(*ped(4, .004), -.077), 90 - math.degrees(PED), name="Bomb mode select", light="INST", base=BASE, thick=4)
text(21, 8, "BOMB MODE\nSELECT", 2.4)
rotary("bomb_m", 21, 40, "BOMB MODE: for the special weapon that this aircraft could carry (none here)", ["OFF", "LADD", "LABS"], 0, -50, 50, 7, "pointer", size=1.8)
toggle("consent", 21, 82, "CONSENT to release (guarded; nothing hangs there)", ["CONSENT", "SAFE"], 1, tip="guard", size=2.0, gap=13)
toggle("cdrill", 21, 122, "READY or DRILL", ["READY", "DRILL"], 1, size=2.0, gap=11)
panel("timerp", 56, 48, D(*ped(5, .006), -.030), 90 - math.degrees(PED), name="Timers", light="INST", base=CASE, thick=6)
drum("tmr_a", 15, 24, 3, "PULL-UP timer, tenths of a second", "tmr_a", 6.4, 10, True, "349"); drum("tmr_b", 41, 24, 3, "RELEASE timer, tenths of a second", "tmr_b", 6.4, 10, True, "163"); text(15, 10, "PULL UP", 2.4); text(41, 10, "RELEASE", 2.4); text(28, 41, "SECONDS", 2.4)
panel("pneup", 48, 48, D(*ped(5, .006), .029), 90 - math.degrees(PED), name="Pneumatic pressure", light="INST", base=CASE, thick=6)
dial("pneu", 24, 24, 20, "PNEUMATIC PRESSURE, psi x1000: canopies and emergency gear work on it", ((0, -140), (4, 140)), {k: str(k) for k in range(5)}, .5, 1, ("PNEU", "PSI"), arcs=((2.6, 3.4, G_ARC),))
for _k, (_id, _u, _t, _n) in enumerate((("pc1", -.034, ("PC-1 PC-2", "HYD"), "FLIGHT CONTROL HYDRAULICS, 1 and 2, psi x1000"), ("utl", .006, ("UTILITY", "HYD"), "UTILITY HYDRAULICS, psi x1000: gear, flaps, speed brakes"), ("oil1", .046, ("OIL", "PSI x10"), "ENGINE OIL PRESSURE, left and right, psi x10"))):
    panel(_id + "_p", 36, 38, D(*ped(62, .005), _u), 90 - math.degrees(PED), name=_n.split(",")[0].capitalize(), light="INST", base=CASE, thick=5)
    _c = ((0, -140), (5, 140)) if _k < 2 else ((0, -140), (10, 140))
    dial(_id, 18, 19, 15.5, _n, _c, {0: "0", 1: "1", 2: "2", 3: "3", 4: "4", 5: "5"} if _k < 2 else {0: "0", 5: "5", 10: "10"}, .5 if _k < 2 else 1, 1 if _k < 2 else 5, _t, arcs=((2.75, 3.25, G_ARC),) if _k < 2 else ((1.2, 6, G_ARC),))
    if _k != 1:
        item("needle", "pc2" if _k == 0 else "oil2", 18, 19, _n, r=15.5, length=.8, look="white", cal=_c, drive="pc2" if _k == 0 else "oil2")
panel("pedl", 36, 30, D(*ped(108, .005), .046), 90 - math.degrees(PED), name="Rudder pedals", light="", base=BASE, thick=5)
item("pull", "ped_adj", 18, 18, "RUDDER PEDALS: pull to set them nearer or further", look="pin", pos=["IN", "OUT"], start=0, travel=.02); text(18, 5, "RUDDER PED", 2.0)
panel("pedr", 76, 30, D(*ped(108, .005), -.034), 90 - math.degrees(PED), name="Feed tank", light="INST", base=BASE, thick=5)
toggle("feed_chk", 16, 15, "FEED TANK CHECK: hold, the fuel gauge shows the tank that feeds the engines", ["CHECK", "OFF"], 1, spring=(0,), size=2.0, gap=11); lamp("LOW_ALT", 52, 15, 38, 14, "PULL UP", RED_, "PULL UP: the terrain radar sees a hill higher than you", 6)

# --- LEFT SUB-PANEL: slopes from the main panel's foot to the console ------------------------------------------------------------
CX, CY, CEND = 4.628, .660, 5.700                    # the consoles' forward end, height and after end
INNER, EDGE = .212, .502
_top, _bot = (4.515, .786), (4.622, .666)
SLOPE = math.atan2(_top[1] - _bot[1], _bot[0] - _top[0])
SUBH = math.hypot(_top[1] - _bot[1], _bot[0] - _top[0]) * 1000
SCALE[0] = 1.2
panel("lsub", 283, SUBH, D(*_top, -.497), math.degrees(SLOPE), name="Left sub-panel", light="CONSOLE", base=BASE, thick=5, shape=[(84, 0), (203, 0), (203, 62), (283, 62), (283, SUBH), (0, SUBH), (0, 66)])
item("lever", "gear", 158, 56, "LANDING GEAR handle: UP or DN. Its wheel glows red while they move", look="gear4", pos=["UP", "DN"], start=1, swing=(-24, 24)); text(134, 18, "UP", 3.2); text(134, 96, "DN", 3.2)
item("pull", "gear_em", 106, 32, "EMERGENCY LANDING GEAR: pull, compressed air blows the wheels down. Then put the handle DN", look="tee_s", pos=["IN", "OUT"], start=0, travel=.03); text(106, 9, "LDG GEAR", 2.4); text(106, 55, "EMER PULL", 2.2)
for _k, (_id, _s) in enumerate((("g_l", "L"), ("g_n", "NOSE"), ("g_r", "R"))):
    item("drum", _id, 212 + 17 * _k, 82, "LANDING GEAR: U up, # moving, D down and locked", w=11, h=11, drive=_id, place=0, start=0, chars="U#D"); cur()["boxes"].append((212 + 17 * _k, 82, 13.5, 13.5)); text(212 + 17 * _k, 71.5, _s, 2.2)
item("drum", "flap_i", 268, 82, "WING FLAPS: U up, H half, D down", w=11, h=11, drive="flap_i", place=0, start=0, chars="UHD"); cur()["boxes"].append((268, 82, 13.5, 13.5)); text(268, 71.5, "FLAPS", 2.2); text(229, 92.5, "LDG GEAR", 2.2)
for _e, _u in ((1, 27), (2, 68)):
    dial("boost%d" % _e, _u, 90, 16, "FUEL BOOST PUMP pressure, " + ("left" if _e == 1 else "right"), ((0, -140), (50, 140)), {0: "0", 20: "2", 40: "4"}, 5, 10, ("BOOST", "LR"[_e - 1])); 
text(48, 70, "BOOST PUMP PRESSURE", 2.0)
toggle("spd_em", 22, 134, "EMERGENCY SPEED BRAKE: RETRACT lets the air push them in", ["RETR", "NORM"], 1, tip="guard", size=2.0, gap=13)
item("button", "tanks_rel", 66, 135, "EXTERNAL TANKS EMERGENCY RELEASE: both wing tanks fall. Hold it (blocked here)", w=17, h=17, legend=None, lamp=None, look="round", col=(214, 168, 30), latch=False, glow=(1, 1, 1)); cur()["stripes"].append((66, 135, 27, 27)); text(66, 117, "EXT TANKS EMER REL", 1.9)
dial("lox", 112, 126, 19, "LIQUID OXYGEN, litres", ((0, -140), (10, 140)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("LIQUID", "OXYGEN"), arcs=((0, 1, R_ARC),)); button("oxy_t", 143, 138, "OXYGEN TEST: hold, the needle falls and OXYGEN LOW lights", 9, 9, None, None, "round", IVORY); text(143, 127, "OXY TEST", 2.0)
item("pull", "pbrake", 178, 130, "EMERGENCY BRAKE handle: OUT holds the wheels with compressed air. It stands in for the chocks here: push it in before you roll", look="striped", pos=["IN", "OUT"], start=1, travel=.035); text(178, 110, "EMER BRAKE", 2.2)
toggle("antiskid", 222, 130, "ANTI-SKID: keeps the wheels from locking", ["ON", "OFF"], 1, size=2.2, gap=12); text(222, 111, "ANTI-SKID", 2.2)
toggle("ldg_lts", 258, 130, "LANDING and TAXI light", ["LDG", "OFF", "TAXI"], 1, size=2.2, gap=12, tip="white"); text(258, 111, "LIGHTS", 2.2)

# --- RIGHT SUB-PANEL: the telelights and the pilot's check list ---------------------------------------------------------------------
panel("rsub", 283, SUBH, D(*_top, .214), math.degrees(SLOPE), name="Right sub-panel", light="ENG", base=BASE, thick=5, shape=[(0, 62), (80, 62), (80, 0), (199, 0), (283, 66), (283, SUBH), (0, SUBH)])
_C = (("L GEN|OUT", "R GEN|OUT", "BUS TIE|OPEN", "L EXT|FUEL", "CTR EXT|FUEL", "R EXT|FUEL", "FUEL LEVEL|LOW", "FUEL|FILTERS", "L AUX|AIR DOOR", "R AUX|AIR DOOR", "ALT ENCODER|OUT"),
      ("CHECK|HYD GAGES", "BLC|MALFUNCTION", "CABIN TURB|OVERSPEED", "WINDSHLD|TEMP HI", "DUCT|TEMP HI", "OXYGEN|LOW", "CANOPY|UNLOCKED", "SPEED|BRAKE OUT", "HOOK|DOWN", "ANTI-SKID|INOP", "WING PIN|UNLOCKED"),
      ("PITCH|AUG OFF", "AUTOPILOT|DISENGAGED", "AUTOPILOT|PITCH TRIM", "STATIC|CORR OFF", "INS|OUT", "CNI|COOL OFF", "RADAR|ALT OFF"), ("CAMERA|DOOR", "FILM|LOW", "ECM POD", "IFF", "TACAN|OFF"))
for _c, _col in enumerate(_C):
    for _r, _w in enumerate(_col):
        lamp("T_" + _w.replace("|", " ").replace(" ", "_").replace("-", "_"), 104 + _c * 44, SUBH - 9 - (len(_col) - 1 - _r) * 13.9, 40, 10.8, _w.replace("|", "\n"), AMB, "TELELIGHT: " + _w.replace("|", " "), 4.6)
text(40, 72, "PHANTOM II", 4); line((8, 78), (74, 78))
for _k, _s in enumerate(("TAKEOFF", "CANOPY  CLOSED", "FLAPS  1/2", "STAB AUG  ON", "ANTI-SKID  ON", "PITOT HEAT  ON", "BRAKE  IN")):
    text(8, 87 + 9 * _k, _s, 2.9, None, 0, "lm")

# --- SIDE CONSOLES ----------------------------------------------------------------------------------------------------------
ROWS = {-1: {"in": (.215, 119), "thr": (.337, 86), "strip": (.426, 74), "out": (.337, 163)}, 1: {"in": (.215, 146), "out": (.364, 136)}}


def side(sd, row, id, x, h, name="", **kw):
    """x: the panel's forward edge, millimetres aft of the console's."""
    e, w = ROWS[sd][row]
    return panel(id, w, h, D(CX + x / 1000, CY + .004, -(e + w / 1000) if sd < 0 else e), 0, name=name, light="CONSOLE", base=kw.pop("base", BASE), thick=4, **kw)


SCALE[0] = 1.3
# port, inner row
side(-1, "in", "oxy", 4, 112, "Oxygen", base=(28, 30, 32))
text(60, 6, "OXYGEN REGULATOR", 2.7); dial("oxy_p", 86, 34, 19, "OXYGEN pressure, psi x100", ((0, -140), (5, 140)), {k: str(k) for k in range(6)}, .5, 1, ("PSI", "x100"), arcs=((.5, 1.2, G_ARC),))
item("flag", "oxy_flow", 32, 32, "FLOW: blinks white as you breathe", w=24, h=11, legend="FLOW", drive="oxy_flow"); cur()["boxes"].append((32, 32, 28, 15)); text(32, 19, "FLOW", 2.4)
toggle("oxy_emer", 22, 84, "OXYGEN: EMERGENCY, NORMAL, or TEST MASK", ["EMER", "NORM", "TEST"], 1, spring=(2,), tip="red", size=2.1, gap=13); toggle("oxy_100", 60, 84, "OXYGEN: 100 % or mixed", ["100%", "NORM"], 1, tip="white", size=2.1, gap=13); toggle("oxy_sup", 97, 84, "OXYGEN SUPPLY", ["ON", "OFF"], 1, tip="green", size=2.1, gap=13); text(97, 105, "SUPPLY", 2.2)

side(-1, "in", "engi", 120, 126, "Engine control")
text(60, 6, "ENGINE", 3.2)
for _e, _u in ((1, 20), (2, 50)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    toggle("mst%d" % _e, _u, 40, f"{_w} ENGINE MASTER: opens the fuel valve; the first one also joins the battery", ["ON", "OFF"], 1, tip="wide", size=2.2, gap=13); text(_u, 20, "LR"[_e - 1], 2.8)
text(35, 13, "MASTER", 2.6)
toggle("start", 92, 40, "ENGINE START: hold L or R, a powder cartridge blows that engine round", ["L", "OFF", "R"], 1, spring=(0, 2), side=True, size=2.8, gap=11); text(92, 18, "ENGINE START", 2.3); text(92, 27, "CARTRIDGE", 2.0)
toggle("spc", 26, 92, "STATIC PRESSURE CORRECTION: RESET it once after the start, then the altimeter is exact", ["RESET", "NORM", "OFF"], 1, spring=(0,), size=2.0, gap=12); text(26, 74, "CADC / SPC", 2.0)
knob("rud_trim", 84, 92, "RUDDER TRIM", .5, 10, "bar", "RUD TRIM", ("L", "R"))

side(-1, "in", "afcs", 250, 122, "Automatic flight control")
text(60, 6, "STAB AUG", 3)
for _k, (_id, _s) in enumerate((("pitch", "PITCH"), ("roll", "ROLL"), ("yaw", "YAW"))):
    toggle("aug_" + _id, 22 + 38 * _k, 34, f"STABILITY AUGMENTATION, {_s}: steadies the aircraft", ["ENGAGE", "OFF"], 1, size=2.0, gap=12); text(22 + 38 * _k, 15.5, _s, 2.2)
toggle("ap_att", 36, 90, "AUTOPILOT (AFCS): holds the attitude", ["ENGAGE", "OFF"], 1, size=2.0, gap=12); text(36, 71, "AFCS", 2.6); toggle("ap_alt", 84, 90, "AUTOPILOT: ALTITUDE HOLD", ["ENGAGE", "OFF"], 1, size=2.0, gap=12); text(84, 71, "ALT HOLD", 2.2)

side(-1, "in", "radc", 376, 158, "Terrain radar control")
text(60, 6, "RADAR SET", 3.2)
rotary("tfr_mode", 60, 50, "TERRAIN RADAR: OFF, STANDBY warms it up, TEST pattern, MAP from above, TERRAIN AVOIDANCE, TERRAIN FOLLOWING", ["OFF", "STBY", "TEST", "MAP", "TA", "TF"], 0, -110, 44, 13, "pointer", size=2.5); text(60, 22, "MODE", 2.4)
rotary("tfr_rng", 34, 106, "RANGE of the scope, nautical miles", ["3", "5", "10", "25"], 1, -75, 50, 9, "pointer", size=2.5); text(34, 85, "RANGE NM", 2.2); toggle("tfr_ride", 90, 106, "RIDE over the hills: SOFT begins to climb early, HARD late", ["SOFT", "MED", "HARD"], 1, size=2.2, gap=12); text(90, 88, "RIDE", 2.4)
knob("tfr_tilt", 60, 140, "ANTENNA TILT", .5, 7, "black", None, None); text(34, 140, "TILT", 2.4)

side(-1, "in", "camc", 538, 160, "Camera control")
text(60, 6, "CAMERA CONTROL", 3)
rotary("cam_vh", 34, 42, "V/H: ground speed over height for the moving film: by itself, or by hand", ["AUTO", "LOW", "MED", "HIGH"], 0, -75, 50, 10, "pointer", size=2.2); text(34, 19, "V/H", 2.6); rotary("cam_exp", 90, 42, "EXPOSURE: by itself, or for SUN, CLOUD, DUSK", ["AUTO", "SUN", "CLD", "DUSK"], 0, -75, 50, 10, "pointer", size=2.2); text(90, 19, "EXPOSURE", 2.4)
toggle("cam_door", 24, 94, "CAMERA DOORS: the windows of the cameras are open or covered", ["OPEN", "CLOSED"], 1, size=2.0, gap=12); text(24, 76, "DOORS", 2.4); toggle("cam_heat", 60, 94, "CAMERA HEAT: keeps the glass clear and the film supple", ["ON", "OFF"], 1, size=2.2, gap=12); text(60, 76, "HEAT", 2.4); toggle("cam_ann", 96, 94, "DATA BLOCK: place, height and time are printed on the film's edge", ["ON", "OFF"], 1, size=2.2, gap=12); text(96, 76, "DATA", 2.4)
toggle("cam_mod", 36, 138, "PICTURES: one for each press, or a STRIP while you hold FIRE", ["STRIP", "SINGLE"], 0, side=True, size=2.2, gap=10); knob("cam_rate", 98, 138, "STRIP: pictures a second", .5, 7, "black", None, None); text(98, 126, "RATE", 2.2)

side(-1, "in", "icsp", 702, 88, "Intercom")
text(60, 6, "INTERCOM", 3); knob("ics_vol", 24, 34, "INTERCOM: volume", .6, 8, "black", "VOL", None); toggle("ics_mode", 62, 34, "INTERCOM: HOT MIC always sends, RADIO OVERRIDE is louder than all", ["R OVRD", "HOT", "COLD"], 1, size=2.0, gap=12); toggle("ics_amp", 100, 34, "INTERCOM AMPLIFIER", ["B/U", "NORM"], 1, size=2.0, gap=12)
knob("stall_vol", 24, 70, "STALL WARNING TONE: volume", .6, 7, "black", None, None); text(58, 70, "STALL TONE", 2.2)
side(-1, "in", "gsuit", 794, 58, "Anti-g"); button("t_g", 30, 30, "ANTI-G TEST: blows up the g-suit", 13, 13, None, None, "round", IVORY); text(30, 12, "ANTI-G", 2.4); toggle("steps_sw", 84, 30, "BOARDING STEPS: UP before you taxi", ["UP", "DN"], 1, size=2.2, gap=12); text(84, 9, "STEPS", 2.4)
side(-1, "in", "blankl", 856, 210, "Cover plate", base=(40, 41, 43))

# port: the throttles in the middle, the engine's outboard strip beside them
side(-1, "thr", "thrq", 4, 300, "Throttles", base=(38, 39, 41))
for _e, _u in ((1, 26), (2, 60)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    item("throttles", "thr%d" % _e, _u, 212, f"{_w} THROTTLE: tap to bring it over the stop at OFF, drag it from IDLE to MIL and on to full afterburner", travel=.140, e=_e)
    button("ign%d" % _e, _u, 270, f"{_w} IGNITION button (on the throttle): press at 10 % rpm, the plugs spark for a while", 12, 12, None, "IGN%d" % _e, "round", (190, 60, 40)); text(_u, 283, "LR"[_e - 1], 3)
text(43, 292, "IGNITION", 2.6)
for _v, _s in ((240, "OFF"), (212, "IDLE"), (107, "MIL"), (72, "MAX")):
    text(43, _v, _s, 2.6)
side(-1, "strip", "engo", 4, 146, "Engine control, outboard")
toggle("anti_ice", 24, 34, "ENGINE ANTI-ICING", ["DE-ICE", "NORM"], 1, size=2.0, gap=12); text(24, 14, "ANTI-ICE", 2.0); toggle("ant_sel", 54, 34, "COMM ANTENNA: UPPER, AUTO, LOWER", ["UPR", "AUTO", "LWR"], 1, size=1.9, gap=12); text(54, 14, "COMM ANT", 2.0)
toggle("spd_brk", 38, 92, "SPEED BRAKES (the switch on the right throttle): out or in", ["IN", "OUT"], 0, tip="wide", size=2.4, gap=13); text(38, 70, "SPD BRAKE", 2.4); knob("friction", 38, 130, "THROTTLE FRICTION", .4, 7, "black", None, None)
side(-1, "strip", "flapp", 154, 150, "Flaps, ram air turbine")
toggle("flaps", 38, 40, "WING FLAPS: UP, HALF for take-off, DOWN for landing", ["UP", "1/2", "DN"], 0, tip="wide", size=2.6, gap=15); text(38, 14, "WING FLAPS", 2.6)
item("pull", "rat", 38, 106, "RAM AIR TURBINE: pull, a propeller swings out into the wind and makes current when both generators are gone", look="rath", pos=["IN", "OUT"], start=0, travel=.04); text(38, 78, "RAM AIR TURBINE", 2.0); text(38, 137, "PULL: EXTEND", 2.0)

side(-1, "out", "fuelc", 308, 148, "Fuel control")
text(81, 6, "FUEL", 3.2)
toggle("dump", 24, 40, "WING FUEL DUMP: lets fuel out behind the wings (guarded, kept from working here)", ["DUMP", "NORM"], 1, tip="guard", size=2.2, gap=13); text(24, 18, "INT WING", 2.2)
toggle("xf_wing", 64, 40, "INTERNAL WING TRANSFER", ["STOP", "NORM"], 1, size=2.2, gap=12); text(64, 20, "WING TRANS", 2.0); toggle("rf_sel", 102, 40, "REFUEL SELECTION: ALL TANKS or those INSIDE only", ["INT", "ALL"], 1, size=2.2, gap=12); text(102, 20, "REFUEL", 2.2); toggle("slipway", 140, 40, "AIR REFUELING DOOR behind the cockpit: EXTEND or RETRACT", ["EXTEND", "RETRACT"], 1, size=2.0, gap=12); text(140, 20, "AIR REFUEL", 2.0)
rotary("xf_ext", 46, 106, "EXTERNAL TRANSFER: which tanks outside empty first (they are empty here)", ["CENTER", "OFF", "OUTBD"], 1, -60, 60, 13, "round", size=2.2); text(46, 78, "EXT TRANS", 2.4)
toggle("tank_pr", 100, 104, "TANK PRESSURE: AUTOMATIC with the wheels up", ["DEPRESS", "NORM"], 1, size=2.2, gap=12); toggle("feed_iso", 140, 104, "BOOST PUMP CHECK: hold L or R", ["L", "NORM ", "R"], 1, spring=(0, 2), size=2.4, gap=12); text(140, 84, "BOOST CHK", 2.0)
side(-1, "out", "cmdp", 460, 128, "Countermeasures dispenser")
text(81, 6, "AN/ALE-40", 3)
rotary("cm_mode", 34, 48, "DISPENSER: OFF, STANDBY, by hand, or AUTOMATIC (flares go by themselves when a missile comes)", ["OFF", "STBY", "MAN", "AUTO"], 0, -90, 50, 11, "pointer", size=2.2); text(34, 23, "MODE", 2.4)
button("disp_ch", 82, 44, "CHAFF: throws a bundle", 15, 15, None, None, "round", IVORY); text(82, 28, "CHAFF", 2.6); button("disp_fl", 122, 44, "FLARE: throws one", 15, 15, None, None, "round", (180, 40, 30)); text(122, 28, "FLARE", 2.6)
digits("ch_n", 82, 66, (1, 0), "ch_n", 6, 9, AMB, "Chaff left"); digits("fl_n", 122, 66, (1, 0), "fl_n", 6, 9, AMB, "Flares left")
rotary("cm_burst", 34, 100, "CHAFF BURST: bundles for one press", ["1", "2", "3", "4"], 0, -75, 50, 8, "black", size=2.4); text(34, 83, "BURST", 2.2); toggle("cm_jett", 82, 104, "FLARE JETTISON (guarded): throws every flare", ["JETT", "NORM"], 1, tip="guard", size=2.2, gap=13); lamp("CM_READY", 128, 102, 32, 14, "READY", GRN, "The dispenser is ready", 6)
side(-1, "out", "ecmp", 592, 110, "Jamming pod")
text(81, 6, "ECM POD", 3.2); rotary("ecm", 44, 58, "JAMMING POD: OFF, STANDBY, AUTOMATIC when a radar aims at you, or XMIT all the time", ["OFF", "STBY", "AUTO", "XMIT"], 0, -80, 52, 12, "pointer", size=2.5)
for _k, _s in enumerate(("STBY", "XMIT 1", "XMIT 2")): lamp("ECM_%d" % _k, 122, 34 + 24 * _k, 40, 15, _s, AMB if _k == 0 else GRN, "Jamming pod: " + ("warm, silent" if _k == 0 else "it sends"), 6)
side(-1, "out", "chutep", 706, 118, "Drag chute")
item("lever", "chute", 44, 62, "DRAG CHUTE handle: back and up opens the parachute after touchdown", look="chuteh", pos=["STOW", "DEPLOY"], start=0, swing=(0, 34)); text(44, 8, "DRAG CHUTE", 3)
toggle("eject_l", 126, 36, "EJECT LIGHT: tells the back seat to leave (guarded)", ["EJECT", "OFF"], 1, tip="guard", size=2.2, gap=13); lamp("EJECT", 126, 82, 30, 16, "EJECT", RED_, "EJECT: the sign for the navigator", 7)
side(-1, "out", "blankl2", 828, 238, "Cover plate", base=(40, 41, 43))

# starboard, inner row
side(1, "in", "genp", 4, 86, "Generators")
button("mc_rst", 20, 46, "MASTER CAUTION RESET", 12, 12, None, None, "round", IVORY); text(20, 20, "MASTER\nCAUTION", 2.0); text(20, 62, "RESET", 2.0)
for _e, _u in ((1, 58), (2, 94)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    toggle("gen%d" % _e, _u, 46, f"{_w} GENERATOR: ON, OFF, or power from a cart outside", ["ON", "OFF", "EXT ON"], 1, tip="red", size=2.2, gap=13); text(_u, 16, "%s GEN" % "LR"[_e - 1], 2.8)
button("cool", 127, 46, "CNI COOLING RESET: air for the radios again", 11, 11, None, None, "round", IVORY); text(127, 20, "CNI COOL\nRESET", 2.0)
side(1, "in", "tacp", 94, 76, "TACAN")
text(73, 6, "TACAN", 3); drum("tcn", 36, 38, 3, "TACAN channel", "tcn", 9, 13, True, "031"); text(36, 20, "CHANNEL", 2.4); text(60, 38, "X", 4)
rotary("tcn_m", 100, 42, "TACAN: OFF, RECEIVE, TRANSMIT-RECEIVE, AIR-TO-AIR", ["OFF", "REC", "T/R", "A/A"], 0, -75, 50, 10, "pointer", size=2.3); knob("tcn_vol", 26, 63, "TACAN: volume", .4, 6, "black", None, None); text(48, 63, "VOL", 2.4)
side(1, "in", "comm", 174, 172, "UHF radio")
text(73, 6, "COMM", 3.6)
rotary("uhf_chan", 32, 50, "COMM CHANNEL", [str(k + 1) for k in range(18)], 6, 20, -170, 12, "pointer", hide=True); text(32, 26, "CHAN", 2.6)
rotary("uhf_mode", 104, 50, "COMM: OFF, TRANSMIT-RECEIVE, the same with GUARD, or DIRECTION FINDER", ["OFF", "T/R", "T/R+G", "ADF"], 0, -85, 52, 13, "pointer", size=2.4)
drum("uhf_m", 58, 98, 5, "COMM FREQUENCY, megahertz and hundredths", "uhf_m", 10, 14, True, "25175"); text(58, 82, "MANUAL  MC", 2.6); toggle("uhf_pre", 120, 98, "COMM: the PRESET channel, or the frequency set by hand", ["PRESET", "MANUAL"], 0, size=2.2, gap=12)
knob("uhf_vol", 26, 142, "COMM: volume", .6, 9, "black", "VOL", None); button("uhf_tone", 62, 142, "TONE: sends a tone so that others can find you", 11, 11, None, None, "round", IVORY); text(62, 127, "TONE", 2.4); knob("uhf_aux", 104, 142, "AUX radio: volume", .3, 9, "black", "AUX VOL", None)
side(1, "in", "iffp", 350, 116, "IFF")
text(73, 6, "IFF / SIF", 3.2)
rotary("iff_m", 32, 44, "IFF MASTER: tells friends' radars who you are", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -100, 45, 11, "pointer", size=2.1); text(32, 20, "MASTER", 2.4)
for _k, _s in enumerate(("M 1", "M 2", "M 3/A", "M C")):
    toggle("iff_" + str(_k), 70 + 21 * _k, 38, f"IFF {_s}: on or out", ["ON", "OUT"], 0, size=2.0, gap=11); text(70 + 21 * _k, 19, _s, 2.0)
drum("iff_c", 44, 90, 4, "MODE 3/A code", "iff_c", 8, 12, True, "1200", "01234567"); text(44, 76, "MODE 3/A", 2.4); button("ident", 90, 90, "I/P: identifies you on the controllers' radar", 11, 11, None, None, "round", IVORY); text(90, 76, "I/P", 2.6); toggle("iff_m4", 122, 88, "IFF MODE 4, the secret code", ["ON", "OUT"], 1, size=2.0, gap=11); text(122, 70, "MODE 4", 2.0)
side(1, "in", "cmpp", 470, 112, "Compass, reference system")
text(73, 6, "COMPASS", 3.2)
toggle("ref", 26, 42, "REFERENCE SYSTEM: PRIMARY takes the attitude from the inertial platform, STANDBY from a gyro", ["PRIM", "STBY"], 1, size=2.4, gap=12); text(26, 22, "REF SYS", 2.4)
rotary("cmp_m", 78, 48, "COMPASS: SYNC turns the card to the north quickly, SLAVED keeps it there, DG runs free", ["DG", "SLAVED", "SYNC"], 0, -50, 50, 11, "pointer", size=2.3); knob("cmp_lat", 122, 46, "LATITUDE", .7, 8, "black", "LAT", ("0", "90"))
lamp("SYNC", 78, 84, 32, 13, "IN SYNC", GRN, "The compass card stands right", 5); toggle("cmp_hem", 122, 88, "HEMISPHERE", ["N", "S"], 0, side=True, size=2.6, gap=9)
side(1, "in", "alrp", 586, 106, "Threat warning control")
text(73, 6, "AN/ALR-46", 3.2)
toggle("rwr_p", 24, 46, "THREAT WARNING: power", ["ON", "OFF"], 1, tip="wide", size=2.5, gap=13); text(24, 24, "POWER", 2.4)
toggle("rwr_mode", 62, 46, "THREAT WARNING: PRIORITY shows only the radars that aim at you, OPEN all of them", ["PRIOR", "OPEN"], 1, size=2.2, gap=12); button("rwr_t", 98, 46, "SYSTEM TEST", 12, 12, None, None, "round", IVORY); text(98, 30, "TEST", 2.4); knob("rwr_vol", 126, 46, "THREAT WARNING: volume", .6, 7, "black", "VOL", None)
for _k, (_id, _s) in enumerate((("RW_SRCH", "SEARCH"), ("RW_AI", "TRACK"), ("RW_ML", "LAUNCH"))): lamp(_id, 28 + 45 * _k, 88, 38, 14, _s, (AMB, AMB, RED_)[_k], ("A radar searches", "A radar follows you", "MISSILE LAUNCH")[_k], 6)
side(1, "in", "navp", 696, 128, "Navigation computer")
text(73, 6, "NAV COMPUTER", 3)
rotary("ins", 34, 48, "INERTIAL NAVIGATION: ALIGN while you stand still, NAV when ALN has gone out, OFF", ["OFF", "STBY", "ALIGN", "NAV"], 0, -75, 50, 12, "pointer", size=2.3); text(34, 22, "INS", 2.6)
rotary("stpt", 104, 48, "TARGET: where NAV leads you. 0 is the base", [str(k) for k in range(8)], 1, -120, 34, 12, "pointer", size=2.4); text(104, 22, "TARGET", 2.6)
lamp("ALN", 34, 90, 32, 14, "ALIGN", AMB, "The platform still aligns: stand still", 6); window("tgt_d", 88, 92, (3, 2, 1, 0), "tgt_nm10", 5, 8); text(88, 105, "NM x10", 2.2); window("tgt_b", 124, 92, (2, 1, 0), "tgt_brg", 5, 8); text(124, 105, "BRG", 2.2)
side(1, "in", "blankr", 828, 238, "Cover plate", base=(40, 41, 43))

# starboard, outer row
side(1, "out", "ventp", 4, 62, "Emergency vent")
item("pull", "vent", 34, 31, "EMERGENCY VENT: pull, smoke and pressure leave the cockpit", look="ventk", pos=["IN", "OUT"], start=0, travel=.02); text(66, 22, "EMER VENT", 2.6, None, 0, "lm"); text(66, 34, "PULL TO OPEN", 2.2, None, 0, "lm")
side(1, "out", "utlp", 70, 104, "Utility panel")
dial("cabin", 34, 38, 23, "CABIN ALTITUDE, feet x1000", ((0, -140), (50, 140)), {k: str(k) for k in range(0, 51, 10)}, 2, 10, ("CABIN", "ALT")); toggle("pitot", 82, 36, "PITOT HEAT: warms the speed probe", ["ON", "OFF"], 1, size=2.2, gap=12); text(82, 16, "PITOT HEAT", 2.1); toggle("rain", 114, 36, "RAIN REMOVAL: hot air over the windscreen", ["ON", "OFF"], 1, size=2.2, gap=12); text(114, 16, "RAIN RMVL", 2.0)
item("lever", "defog", 90, 80, "DEFOG / FOOT HEAT lever", look="defogh", pos=["DEFOG", "MID", "FOOT"], start=1, swing=(-34, 0, 34)); text(26, 84, "DEFOG", 2.4)
side(1, "out", "cbp", 178, 88, "Circuit breakers")
for _k, (_id, _s) in enumerate((("cb_stab", "STAB/FEEL"), ("cb_ail", "AIL/FEEL"), ("cb_rud", "RUD/TRIM"), ("cb_trim", "TRIM/CONT"), ("cb_flap", "FLAPS"), ("cb_spd_bk", "SPEED/BRAKE"), ("cb_ldg_gear", "LDG/GEAR"), ("cb_cam", "CAMERA"))):
    breaker(_id, 19 + 33 * (_k % 4), 18 + 38 * (_k // 4), _s, "5", 2.2)
side(1, "out", "tempc", 270, 88, "Air conditioning")
text(68, 6, "TEMP CONTROL", 2.8); toggle("temp_m", 36, 46, "TEMPERATURE: AUTO, OFF, or by hand", ["AUTO", "OFF", "MAN"], 0, size=2.3, gap=13); knob("temp", 92, 46, "TEMPERATURE of the cockpit", .5, 12, "bar", None, ("COLD", "HOT"))
side(1, "out", "ckpt", 362, 146, "Cockpit lights")
text(68, 6, "COCKPIT LIGHTS", 2.8)
for _k, (_id, _s, _n) in enumerate((("lt_flt", "INSTR", "FLIGHT INSTRUMENTS"), ("lt_eng", "ENGINE", "ENGINE INSTRUMENTS"), ("lt_con", "CONSOLE", "CONSOLES"))):
    knob(_id, 24 + 44 * _k, 38, _n + ": lighting", 0, 11, "bar", None, None); text(24 + 44 * _k, 20, _s, 2.3)
toggle("lt_flood", 24, 90, "CONSOLE FLOODS: red", ["BRT", "OFF", "DIM"], 1, size=2.2, gap=12); text(24, 71, "FLOODS", 2.3); toggle("lt_white", 58, 90, "WHITE FLOOD: against the flash of lightning", ["WHITE", "OFF"], 1, size=2.2, gap=12); toggle("lt_test", 92, 90, "WARNING LIGHTS: hold TEST, every lamp lights", ["TEST", "NORM"], 1, spring=(0,), size=2.2, gap=12); toggle("lt_stby", 120, 90, "STANDBY COMPASS light", ["ON", "OFF"], 1, size=2.0, gap=12); text(120, 71, "COMP", 2.2)
knob("lt_warn", 34, 126, "WARNING LIGHTS: brightness", 1, 8, "grey", None, None); text(60, 126, "WARN", 2.2); knob("lt_index", 88, 126, "INDEXER: brightness", 1, 8, "grey", None, None); text(116, 126, "INDEXER", 2.2)
side(1, "out", "extl", 512, 118, "Exterior lights")
text(68, 6, "EXTERIOR LIGHTS", 2.8)
for _k, (_id, _s) in enumerate((("pos_f", "FUS"), ("pos_l", "WING"), ("pos_t", "TAIL"))):
    toggle(_id, 20 + 28 * _k, 36, f"LIGHTS, {_s}: BRIGHT, OFF, DIM", ["BRT", "OFF", "DIM"], 1, size=2.2, gap=12); text(20 + 28 * _k, 17, _s, 2.3)
toggle("anti", 108, 36, "ANTI-COLLISION lights: they FLASH", ["FLASH", "OFF"], 1, size=2.2, gap=12); text(108, 17, "ANTI COL", 2.2)
rotary("form_l", 44, 88, "FORMATION strips, glowing green", ["OFF", "1", "3", "BRT"], 0, -75, 50, 9, "pointer", size=2.2); text(16, 78, "FORM", 2.4); rotary("lt_code", 100, 90, "The flash code of the light under the belly", ["A", "B", "C"], 0, -50, 50, 7, "black", size=2.2)
side(1, "out", "recpt", 634, 96, "Utility light, receptacle")
item("utl", "lt_utl", 36, 50, "UTILITY LIGHT: its dimmer", start=0, r=9); text(100, 18, "UTILITY\nRECEPTACLE", 2.2); text(100, 74, "115 V AC", 2.4)
side(1, "out", "blankr2", 734, 332, "Cover plate", base=(40, 41, 43))

# --- on the walls: canopy, its jettison handle, the hook ----------------------------------------------------------------------------
panel("canp", 150, 36, D(5.075, .868, -.4215), 90, 90, name="Canopy", light="CONSOLE", base=BASE, thick=4)
item("lever", "canopy", 75, 21, "CANOPY lever: aft opens it, forward closes and locks it", look="canh", pos=["OPEN", "CLOSED"], start=0, swing=(-34, 34)); text(20, 18, "OPEN", 3.4); text(130, 18, "CLOSE", 3.4); text(75, 5, "CANOPY", 3)
panel("jettp", 62, 58, D(4.735, .872, -.4215), 90, 90, name="Canopy jettison", light="CONSOLE", base=BASE, thick=4)
item("pull", "can_jett", 31, 26, "EMERGENCY CANOPY JETTISON: blows it off (blocked here)", look="jetth", pos=["IN", "OUT"], start=0, travel=.03, grab=(0, 60, 40)); text(31, 52, "CANOPY JETT", 2.6)
panel("hookp", 60, 62, D(4.680, .872, .4215), 90, -90, name="Arresting hook", light="CONSOLE", base=BASE, thick=4)
item("lever", "hook", 30, 28, "ARRESTING HOOK: DN lets it fall. It catches a cable at the end of a runway", look="hookh", pos=["UP", "DN"], start=0, swing=(0, 38)); text(30, 57, "ARREST HOOK", 2.6)

# --- on the hood and the windscreen's arch ----------------------------------------------------------------------------------------
panel("indl", 20, 52, on(-222, 160, .012), 90 - math.degrees(LEAN), name="Angle of attack indexer", light="", base=(22, 22, 23), thick=16)
for _k, (_id, _s, _c, _n) in enumerate((("AOA_HI", "V", GRN, "Too slow: lower the nose"), ("AOA_OK", "O", AMB, "Right for landing"), ("AOA_LO", "^", RED_, "Too fast: raise the nose"))): lamp(_id, 10, 10 + 16 * _k, 13, 12, _s, _c, "INDEXER: " + _n, 9)
panel("alrb", 50, 56, on(-296, 150, .000), 90 - math.degrees(LEAN), 0, name="Threat warning keys", light="INST", base=BASE, thick=14)
for _k, (_id, _s, _n) in enumerate((("rk_srch", "SRCH", "SEARCH radars too on the threat scope"), ("rk_hand", "H/OFF", "HANDOFF: the most dangerous one is ringed"), ("rk_launch", "ML", "MISSILE LAUNCH: lights when one is in the air"), ("rk_alt", "ALT", "LOW ALTITUDE: guns come first"), ("rk_test", "T", "TEST the threat scope"), ("rk_pwr", "PWR", "Lit: the threat warning works"))):
    button(_id, 14 + 22 * (_k % 2), 11 + 17 * (_k // 2), "THREAT WARNING. " + _n, 16, 12, _s, _id.upper(), glow=AMB if _k != 2 else RED_, latch=_k in (0, 1, 3), **DARK)
panel("compp", 52, 52, D(4.545, 1.262, .236), 90, 0, name="Magnetic compass", light="INST", base=(24, 24, 25), thick=22); item("compass", "mag", 26, 26, "Magnetic compass: works without power", r=19)

# on the seat's port side
panel("seat_p", 70, 30, D(5.235, .700, -.2045), 0, 90, name="Ejection seat", light="CONSOLE", base=(74, 78, 80), thick=4)
item("lever", "seat_arm", 35, 18, "EJECTION SEAT safety lever: ARMED before take-off", look="safety", pos=["SAFE", "ARMED"], start=0, swing=(-40, 40)); text(13, 6, "SAFE", 3); text(56, 6, "ARMED", 3)

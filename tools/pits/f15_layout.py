"""Every panel, switch, knob, lamp and dial of the F-15C's cockpit (game id f15), as data (see sheet.py).

An F-15C with the 1984 improvements (serials from 84-0001: a square display for the weapons in place of the old
armament panel) as flown from Bitburg in 1988. What the switches do, the lamps and the start follow the flight manual
(T.O. 1F-15A-1); the places of the instruments follow photographs of real cockpits, the places of the console panels the
manual's numbered foldout. Guesses: the exact millimetres, and the small print of the radio, IFF and TEWS panels.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text

LIGHTS = ["", "INST", "ENG", "CONSOLE"]
YEL, G_ARC, R_ARC = (222, 176, 40), (70, 165, 84), (200, 46, 34)
BASE, GREY = (32, 33, 35), (132, 137, 138)
SHEET = (640, 480)                       # the displays: radar and armament over the threat scope and the navigation data
KEY = dict(col=(150, 152, 148))
DARK = dict(col=(44, 45, 47))
X0, GROUND = 11.2, 1.95


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/f15.py: x aft from the radome's tip, y up from its axis, s to starboard."""
    return (s, X0 - x, y + GROUND)


def reg(x, y, w, h):
    return (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])


# --- FRONT PANEL. Measured off a straight view of it: U, V turn the picture's points into millimetres ------------------
LEAN = math.radians(14)


def on(u, v, lift=0.0):
    """u to the right and v up from the panel's middle, millimetres; lift: out of its face, metres."""
    u, v = u / 1000, v / 1000
    return D(4.52 - v * math.sin(LEAN) + lift * math.cos(LEAN), .98 + v * math.cos(LEAN) + lift * math.sin(LEAN), u)


def U(px):
    return (px - 925) / 1.9


def V(py):
    return 268 - (py - 55) / 1.9


def at(px, py):
    """A point of the picture on the panel being filled."""
    return (px - _o[0]) / 1.9, (py - _o[1]) / 1.9


_o = (0, 0)


def front(id, x0, y0, x1, y1, name="", lift=.004, light="INST", base=BASE, shape=None, **kw):
    """A panel between two corners of the picture."""
    global _o
    _o = (x0, y0)
    p = panel(id, (x1 - x0) / 1.9, (y1 - y0) / 1.9, on(U(x0), V(y0), lift), 90 - math.degrees(LEAN), name=name, light=light, base=base, thick=min(lift * 1000, 24),
                 shape=[((x - x0) / 1.9, (y - y0) / 1.9) for x, y in shape] if shape else None, **kw)
    if base == GREY:
        p["ink"] = (26, 27, 28)
    return p


SCALE[0] = 1.15
# identification codes, master caution
front("iff3", 683, 58, 1178, 172, "Mode 3/A", lift=.020)
button("mc", *at(752, 118), "MASTER CAUTION: press to reset", 44, 38, "MASTER\nCAUTION", "MASTER_CAUTION", glow=AMB, **DARK)
button("ident", *at(828, 126), "I/P: identifies you on the controllers' radar", 9, 9, None, None, "round", (205, 203, 192)); text(*at(828, 84), "I/P", 3)
drum("iff_c", *at(955, 128), 4, "MODE 3/A code", "iff_c", 9, 14, True, "1200", "01234567"); text(*at(955, 74), "MODE 3/A", 3.2)
button("ar_btn", *at(1115, 118), "AIR REFUELING, READY / DISCONNECT", 32, 32, "READY\nDISC", "AR_READY", glow=GRN, **DARK)

# the radio
front("uhf", 690, 180, 1165, 336, "UHF radio", lift=.020)
window("uhf_ch", *at(768, 237), (1, 0), "uhf_ch", 8, 12); text(*at(768, 208), "CHAN", 3)
window("uhf_f", *at(937, 222), (5, 4, 3, 2, 1, 0), "uhf_khz", 8, 12); text(*at(937, 192), "MAIN FREQ", 3); text(*at(966, 229), ".", 6)
for _id, _x, _n, _a, _s, _st in (("uhf_chan", 745, "RADIO channel", [str(k + 1) for k in range(20)], 17, 5), ("uhf_100", 836, "RADIO, hundreds and tens of megahertz", [str(220 + 10 * k) for k in range(18)], 18, 5), ("uhf_1", 931, "RADIO, megahertz", [str(k) for k in range(10)], 32, 6), ("uhf_dec", 1018, "RADIO, decimals", [f".{25 * k:03d}" for k in range(40)], 8, 15)):
    rotary(_id, *at(_x, 298), _n, _a, _st, -150, _s, 10, "pointer", hide=True)
line(at(768, 256), at(745, 276)); line(at(890, 244), at(850, 274)); line(at(931, 244), at(931, 274)); line(at(975, 244), at(1010, 274)); text(*at(931, 328), "UHF 1", 2.6)
knob("uhf_vol", *at(1104, 238), "RADIO: volume", .6, 10, "round", None, None); text(*at(1108, 196), "VOL", 3); text(*at(1062, 240), "OFF", 2.6)
rotary("uhf_mode", *at(1096, 312), "RADIO: OFF, the frequency set by HAND, the CHANNEL, or GUARD", ["OFF", "MAN", "CHAN", "GUARD"], 0, -70, 45, 9, "pointer", size=2.3, rl=12)

# head-up display's controls
front("hudset", 700, 345, 1145, 550, "HUD set", lift=.030)
text(*at(921, 357), "HUD      SET", 3.4)
for _id, _x, _s, _p, _n, _st in (("hud_auto", 775, "BRT", ["AUTO", "MAN"], "BRIGHTNESS of the head-up display: by itself, or as the SYMBOL knob stands", 0), ("hud_rej", 848, "SYM", ["NORM", "REJ"], "SYMBOLS: all of them, or REJECT leaves out scales and height over ground", 0), ("hud_rtcl", 920, "RTCL", ["DSTB", "AUTO", "CAGED"], "GUN SIGHT: DISTURBED or AUTO works out the shot, CAGED stands still", 1), ("hud_cam", 992, "CAMERA", ["TRIG", "OFF", "RUN"], "HUD CAMERA: with the trigger, off, or all the time", 1)):
    toggle(_id, *at(_x, 415), _n, _p, _st, size=2.3, gap=11); text(*at(_x, 382), _s, 2.6)
window("film", *at(1060, 409), (2, 1, 0), "film", 5.4, 9)
line(at(760, 470), at(795, 463)); line(at(895, 463), at(950, 470)); text(*at(845, 464), "BRIGHTNESS", 2.6)
knob("hud_sym", *at(771, 512), "SYMBOL: brightness of the head-up display, OFF at the left stop", 0, 11.5, "bar", None, None); text(*at(771, 476), "SYMBOL", 2.6); text(*at(734, 512), "OFF", 2.3)
toggle("hud_day", *at(845, 506), "Head-up display: DAY or NIGHT brightness", ["DAY", "NIGHT"], 0, size=2.3, gap=10)
knob("hud_stby", *at(922, 512), "STANDBY RETICLE: a fixed ring to aim with when the computer is out", 0, 10.5, "bar", None, None); text(*at(922, 476), "STBY RTCL", 2.6); text(*at(884, 512), "OFF", 2.3)
knob("hud_dep", *at(1028, 514), "RETICLE DEPRESSION: lowers the standby reticle", 0, 17, "round", None, None); text(*at(1028, 470), "RTCL DEPR", 2.6)

# video recorder
front("vtr", 1165, 100, 1246, 552, "Video recorder", lift=.012, shape=[(1165, 100), (1180, 100), (1246, 118), (1246, 552), (1165, 552)])
text(*at(1207, 150), "VIDEO\nRECORD", 2.8); text(*at(1207, 212), "MINUTES\nREMAIN", 2.4); window("vtr_min", *at(1205, 248), (1, 0), "vtr_min", 6, 9)
toggle("vtr_rec", *at(1192, 408), "VIDEO RECORDER: ON, STANDBY, OFF", ["ON", "STBY", "OFF"], 2, size=2.3, gap=11); text(*at(1200, 372), "RECORD", 2.6)
toggle("vtr_cam", *at(1184, 492), "VIDEO RECORDER films the HUD, both, or the radar picture", ["HUD", "BOTH", "VSD"], 0, size=2.3, gap=11); text(*at(1200, 460), "CAMERA", 2.6)

# radar picture: a five-cornered pane beside the tall middle column
front("vsdp", 345, 130, 690, 560, "Radar display", lift=.012, shape=[(345, 335), (400, 262), (672, 130), (690, 130), (690, 560), (345, 560)])
_glass = [(420, 285), (672, 158), (686, 535), (500, 535)]
item("pane", "vsd", *at(560, 420), "VERTICAL SITUATION DISPLAY: the radar's picture. Up is far away, sideways is the angle off the nose", shape=[((x - 560) / 1.9, (420 - y) / 1.9) for x, y in _glass],
     area=((466 - 560) / 1.9, (420 - 526) / 1.9, (686 - 560) / 1.9, (420 - 306) / 1.9), region=reg(0, 0, 320, 320))
toggle("vsd_auto", *at(398, 352), "Radar display's contrast: by hand or by itself", ["MAN", "AUTO"], 1, hide=True); text(*at(398, 318), "CONT", 2.3)
knob("vsd_sym", *at(400, 435), "Radar display: SYMBOL brightness", .8, 11, "bar", None, None); text(*at(368, 404), "SYM\nBRT", 2.2); text(*at(428, 404), "RDR", 2.3)
knob("vsd_brt", *at(400, 522), "Radar display: BRIGHTNESS", .8, 11, "bar", None, None); text(*at(368, 492), "BRT", 2.3); text(*at(428, 490), "CONT", 2.3)

# fire lights
front("firep", 175, 395, 345, 562, "Fire warning", shape=[(175, 440), (262, 440), (278, 395), (345, 395), (345, 562), (175, 562)])
for _e, _x in ((1, 206), (2, 314)):
    button("fire_e%d" % _e, *at(_x, 522), f"{'LEFT' if _e == 1 else 'RIGHT'} ENGINE FIRE: lights when it burns. Press it: fuel off, the bottle is aimed at that engine", 27, 27, "FIRE\nPUSH", "FIRE_%d" % _e, "square", glow=RED_, latch=True, **DARK)
button("fire_amad", *at(238, 470), "AMAD FIRE: a fire at the gearboxes between the engines", 23, 23, "AMAD\nFIRE", "FIRE_AMAD", "square", glow=RED_, latch=True, **DARK)
cur()["stripes"].append((*at(313, 452), 30, 48)); toggle("fire_sw", *at(313, 450), "FIRE EXTINGUISHER: DISCHARGE empties the bottle into the engine whose light is pressed; TEST lights the fire lamps. Hold", ["DISCH", "OFF", "TEST"], 1, spring=(0, 2), size=2.2, gap=11)

# threat warning
front("tewsp", 1246, 268, 1500, 562, "Threat warning", lift=.010, shape=[(1246, 285), (1290, 268), (1395, 268), (1500, 390), (1500, 562), (1246, 562)])
screen("tews_scr", *at(1345, 436), 112, 112, "THREAT WARNING SCOPE: where the radars are, your nose is up. A diamond: it aims at you", reg(0, 320, 160, 160), round=True)
knob("tews_int", *at(1465, 536), "THREAT WARNING SCOPE: brightness", .8, 7, "grey", None, None); text(*at(1465, 510), "INT", 2.4)

# canopy light, countermeasure lights
front("cmdl", 1505, 440, 1645, 576, "Canopy and countermeasures", base=GREY, light="ENG", shape=[(1505, 440), (1600, 440), (1645, 500), (1645, 576), (1505, 576)])
lamp("CANOPY_UNLOCKED", *at(1545, 466), 30, 12, "CANOPY\nUNLOCKED", RED_, "CANOPY UNLOCKED", 4.4)
for _k, (_w, _n) in enumerate((("CHAFF", "Chaff is being thrown"), ("FLARE", "Flares are being thrown"), ("MIN\nCHAFF", "Little chaff is left"), ("MIN\nFLARE", "Few flares are left"), ("PROG", "The dispensers are ready"), ("ICS", "The jammer sends"))):
    lamp("CM_" + _w.replace("\n", "_"), *at(1545 + 56 * (_k % 2), 505 + 24 * (_k // 2)), 28, 11.5, _w, GRN if _k in (0, 1, 4, 5) else AMB, _n, 4.4)

# the armament display with twenty keys
front("mpcdp", 225, 565, 610, 960, "Multipurpose display", lift=.014)
screen("mpcd_scr", *at(415, 722), 132, 122, "MULTIPURPOSE DISPLAY: weapons, engines and test pages", reg(320, 0, 320, 320))
_mw = {5: "steps through the pages", 6: "MRM: picks the Sparrows", 7: "SRM: picks the Sidewinders", 8: "GUN: picks the gun", 15: "armament page", 14: "engine page", 13: "test page"}
_spots = [(331 + 42 * k, 585) for k in range(5)] + [(562, 640 + 41 * k) for k in range(5)] + [(499 - 42 * k, 861) for k in range(5)] + [(267, 804 - 41 * k) for k in range(5)]
for _k, (_x, _y) in enumerate(_spots):
    button("mpcd_%d" % (_k + 1), *at(_x, _y), "Multipurpose display, key %d" % (_k + 1) + (": " + _mw[_k + 1] if _k + 1 in _mw else ""), 11, 11, **KEY)
rotary("sel_jett", *at(330, 922), "SELECTIVE JETTISON: which stores its middle button lets go (nothing hangs there now)", ["OFF", "COMBAT", "A/A", "A/G", "ALTN"], 0, -60, 40, 14, "round", size=1.9, rl=16)
rotary("mpcd_pwr", *at(443, 918), "MULTIPURPOSE DISPLAY: OFF, NIGHT or DAY brightness", ["OFF", "NIGHT", "DAY"], 0, -20, 45, 7, "pointer", size=2.0)
for _id, _x, _s, _n in (("mpcd_brt", 502, "BRT", "brightness"), ("mpcd_con", 543, "CTRS", "contrast")):
    toggle(_id, *at(_x, 916), f"Multipurpose display: {_n}, up or down", ["+", "OFF ", "-"], 1, spring=(0, 2), hide=True, tip="wide"); text(*at(_x, 890), _s, 2.2)
toggle("master_arm", *at(584, 912), "MASTER ARM: gun and missiles leave the aircraft only at ARM", ["ARM", "SAFE"], 1, tip="wide", size=2.3, gap=12); text(*at(576, 876), "MASTER\nARM", 2.2)
lamp("MPCD_BIT", *at(520, 946), 14, 6, "BIT", RED_, "Multipurpose display has failed its test", 3)


def gauge(id, x0, y0, x1, y1, name="", **kw):
    """A dark case of its own, standing on the grey panel."""
    return front(id + "_c", x0, y0, x1, y1, name, lift=kw.pop("lift", .009), base=(24, 25, 26), **kw)


gauge("ias", 616, 585, 750, 726)
dial("ias", *at(683, 656), 31.5, "AIRSPEED, knots x100, and Mach number", ((0, 0), (80, 20), (200, 95), (300, 150), (400, 192), (600, 255), (800, 305), (1000, 340)), {100: "1", 200: "2", 300: "3", 400: "4", 500: "5", 600: "6", 800: "8", 1000: "10"}, 50, 100, (), arcs=((795, 805, R_ARC),))
window("mach", *at(683, 688), (2, 1, 0), "mach100", 4, 6); text(*at(683, 632), "KNOTS\nx100", 2.2); text(*at(683, 676), "MACH x100", 1.7)
gauge("aoa", 628, 738, 750, 846)
dial("aoa", *at(689, 792), 25.5, "ANGLE OF ATTACK, units: 20 to 22 for landing", ((0, -90), (45, 180)), {k: str(k) for k in range(0, 46, 10)}, 1, 5, ("ANGLE OF", "ATTACK"), arcs=((20, 22, G_ARC),))
gauge("acc", 628, 852, 750, 958)
dial("gmeter", *at(689, 905), 25, "ACCELERATION, g", ((-4, -200), (0, -100), (10, 130)), {k: str(k) for k in range(-4, 11, 2)}, 1, 2, ("ACCEL", "G"), arcs=((8.8, 10, R_ARC),))

# striped strip with the emergency handles
front("strip", 756, 585, 820, 958, "Emergency jettison, steering", lift=.007, base=GREY)
cur()["stripes"].append((*at(788, 655), 32, 60)); button("emer_jett", *at(788, 645), "EMERGENCY JETTISON: tanks and pylons fall (you carry none). Hold it", 20, 20, None, None, "round", (214, 168, 30)); text(*at(788, 690), "EMERG JETT", 2.2, "box")
text(*at(788, 730), "STEER MODE", 2.1); rotary("steer_mode", *at(784, 786), "STEER MODE: what the needles lead to. NAV: the steerpoint; TCN: the base's beacon; ILS: the runway", ["NAV", "TCN", "ILS/T", "ILS/N"], 0, -50, 45, 8.5, "pointer", size=1.8, rl=11)
cur()["stripes"].append((*at(788, 896), 32, 52)); text(*at(788, 842), "EMERG BK/STEER", 2.0); item("pull", "emer_brake", *at(788, 898), "EMERGENCY BRAKE AND STEERING handle: brakes and nose wheel from the JFS accumulator", look="striped", pos=["IN", "OUT"], start=0, travel=.04)

# attitude and course
gauge("adi", 826, 590, 1034, 790, lift=.012)
item("adi_ball", "adi", *at(930, 684), "ATTITUDE DIRECTOR INDICATOR", r=37, ratio=1.7, drive="")
item("flag", "att_flag", *at(882, 742), "Attitude: no power, or still aligning", w=14, h=7, legend="OFF", drive="att_flag")
item("needle", "ils_v", *at(930, 684), "Bank steering bar: fly towards it", r=30, length=.70, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.5)
item("needle", "ils_h", *at(930, 684), "Pitch steering bar: fly towards it", r=30, length=.70, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.0)
item("needle", "turn", *at(930, 775), "Rate of turn", r=14, length=.18, look="bar_v", cal=((-1, 0), (1, 0)), slide=(1, 0), drive="turn", up=1)
knob("adi_trim", *at(848, 768), "ADI pitch trim", .5, 7, "grey", None, None); knob("adi_gs", *at(1012, 768), "Glide slope angle", .3, 7, "grey", None, None)
gauge("hsi", 826, 796, 1034, 1000, lift=.012)
item("hsi_card", "hsi", *at(930, 894), "HORIZONTAL SITUATION INDICATOR: the card turns with the aircraft", r=40, plain=True)
item("needle", "hsi_bug", *at(930, 894), "Heading marker", r=40, look="bug", length=1, cal=((0, 0), (360, 360)), drive="hsi_bug")
item("needle", "hsi_crs", *at(930, 894), "Course arrow", r=37, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs")
item("needle", "hsi_brg", *at(930, 894), "Bearing to the beacon or the steerpoint", r=38, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", *at(930, 846), "Compass: no power, or still aligning", w=16, h=7, legend="OFF", drive="hsi_flag")
window("dme", *at(858, 812), (3, 2, 1, 0), "dme", 4.6, 7); text(*at(858, 830), "MILES x10", 2.0); window("crsw", *at(1006, 812), (2, 1, 0), "course", 4.6, 7); text(*at(1006, 830), "COURSE", 2.0)
knob("hsi_hdg", *at(850, 980), "HEADING marker", 0, 8, "grey", None, None); knob("hsi_crsk", *at(1010, 980), "COURSE", 0, 8, "grey", None, None); text(*at(886, 988), "HDG", 2.2); text(*at(974, 988), "CRS", 2.2)

# master modes
front("modes", 1040, 590, 1112, 958, "Master modes", lift=.007, base=GREY)
for _k, (_id, _s, _n) in enumerate((("ag", "A/G", "AIR-TO-GROUND master mode: picks the gun and lowers the sight"), ("adi", "ADI", "ADI master mode: the plain flying picture in the glass"), ("vi", "VI", "VISUAL IDENTIFICATION: the radar leads you close to the aircraft it follows"))):
    button("mm_" + _id, *at(1076, 630 + 54 * _k), _n, 20, 20, _s, "MM_" + _id.upper(), glow=GRN, **DARK)
lamp("BEACON", *at(1076, 800), 16, 16, "BCN", (1, 1, .9), "MARKER BEACON", 5); text(*at(1076, 774), "BEACON", 2.2)
text(*at(1076, 858), "RUD PED\nADJ", 2.2); item("pull", "ped_adj", *at(1076, 906), "RUDDER PEDALS: pull to set them nearer or further", look="pin", pos=["IN", "OUT"], start=0, travel=.02, across=True)

# height
gauge("alt", 1118, 588, 1272, 738)
dial("alt", *at(1195, 660), 34, "ALTIMETER, feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, ())
window("altn", *at(1183, 660), (4, 3, 2), "alt", 6, 9); text(*at(1219, 662), "00", 6); text(*at(1195, 636), "ALT", 3.2); window("baro", *at(1195, 690), (3, 2, 1, 0), "baro", 3.6, 5.4)
knob("baro_set", *at(1133, 724), "Altimeter setting", .5, 5, "grey", None, None)
gauge("vvi", 1118, 745, 1236, 852)
dial("vvi", *at(1177, 798), 25.5, "VERTICAL VELOCITY, feet a minute x1000", ((-6, -260), (-2, -170), (0, -90), (2, -10), (6, 80)), {-6: "6", -4: "4", -2: "2", 0: "0", 2: "2", 4: "4", 6: "6"}, 1, 2, ("1000 FPM",))
gauge("clk", 1118, 858, 1236, 962)
dial("clk_m", *at(1177, 910), 25, "EIGHT DAY CLOCK (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84); item("needle", "clk_h", *at(1177, 910), "Clock", r=25, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)

# engines: left column, right column
front("engp", 1276, 580, 1645, 962, "Engine instruments", base=GREY, light="ENG", lift=.004)
for _e, _x in ((1, 1334), (2, 1434)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    dial("rpm%d" % _e, *at(_x, 634), 22.5, f"{_w} ENGINE, per cent RPM", ((0, 20), (60, 180), (110, 340)), {k: str(k) for k in range(0, 111, 20)}, 5, 10, (), arcs=((100, 110, R_ARC),)); window("rpmw%d" % _e, *at(_x, 620), (1, 0), "rpm%d" % _e, 4, 6); text(*at(_x, 652), "RPM", 2.2)
    dial("ftit%d" % _e, *at(_x, 733), 22.5, f"{_w} FAN TURBINE INLET TEMPERATURE, C x100", ((0, 20), (14, 340)), {k: str(k) for k in range(0, 15, 2)}, 1, 2, (), arcs=((3.5, 9.6, G_ARC), (10, 14, R_ARC))); window("ftitw%d" % _e, *at(_x, 719), (2, 1, 0), "ftitc%d" % _e, 4, 6); text(*at(_x, 752), "TEMP", 2.4)
    dial("ff%d" % _e, *at(_x, 830), 20.5, f"{_w} FUEL FLOW, pounds an hour x1000", ((0, 20), (20, 180), (100, 340)), {0: "0", 10: "10", 20: "20", 60: "60", 100: "100"}, 5, 10, (), drive="ff%d" % _e); text(*at(_x, 846), "FUEL FLOW", 1.9)
    dial("noz%d" % _e, *at(_x, 921), 18.5, f"{_w} EXHAUST NOZZLE, per cent open", ((0, 20), (100, 340)), {0: "0", 20: "20", 50: "50", 80: "80", 100: "100"}, 10, 50, (), drive="noz%d" % _e); text(*at(_x, 936), "NOZ POS", 1.9)
for _id, _x, _y, _n, _s in (("pc1", 1522, 606, "PC 1 HYDRAULIC PRESSURE (left engine): flight controls", "PC1"), ("pc2", 1602, 606, "PC 2 HYDRAULIC PRESSURE (right engine): flight controls", "PC2"), ("utl", 1562, 662, "UTILITY HYDRAULIC PRESSURE: gear, flaps, brakes, gun", "UTIL")):
    dial(_id, *at(_x, _y), 13.5, _n + ", psi x1000", ((0, 20), (5, 340)), {0: "0", 3: "3", 5: "5"}, .5, 1, (_s,), arcs=((2.8, 3.3, G_ARC),))
for _e, _x in ((1, 1522), (2, 1602)):
    dial("oil%d" % _e, *at(_x, 722), 13.5, f"{'LEFT' if _e == 1 else 'RIGHT'} OIL PRESSURE, psi", ((0, 20), (100, 340)), {0: "0", 50: "50", 100: "100"}, 10, 50, ("%s OIL" % "LR"[_e - 1],), arcs=((30, 80, G_ARC),))
gauge("fuelq", 1492, 758, 1640, 958, "Fuel quantity", light="ENG", lift=.010)
dial("fuel", *at(1566, 818), 25, "FUEL inside, pounds x1000", ((0, -120), (14, 120)), {k: str(k) for k in range(0, 15, 2)}, 1, 2, ("INTERNAL",), length=.86); item("needle", "bingo", *at(1566, 818), "BINGO marker: at this fuel you must turn home", r=25, length=1, look="tick", cal=((0, -120), (14, 120)), drive="bingo", up=-1.5)
window("fuel_t", *at(1566, 872), (4, 3, 2, 1, 0), "fuel_tot", 4.2, 6.2); text(*at(1566, 886), "TOTAL LBS", 1.8); window("fuel_l", *at(1528, 898), (3, 2, 1, 0), "fuel_l", 3.8, 5.6); window("fuel_r", *at(1604, 898), (3, 2, 1, 0), "fuel_r", 3.8, 5.6); text(*at(1566, 899), "L   R", 2.0)
rotary("fuel_sel", *at(1560, 934), "FUEL QUANTITY: what LEFT and RIGHT show", ["BIT", "FEED", "WING", "TK 1", "EXT W", "EXT C"], 1, -90, 36, 6.5, "pointer", size=1.6, rl=9.5); knob("bingo_set", *at(1626, 774), "BINGO: sets the marker", .11, 5, "grey", None, None); text(*at(1600, 770), "BINGO", 1.8)

# --- PEDESTAL: standby instruments, breakers ----------------------------------------------------------------------------
front("sby", 742, 1004, 1108, 1150, "Standby instruments", base=GREY, lift=.006)
dial("sias", *at(805, 1076), 27, "STANDBY AIRSPEED, knots x100: works without power", ((0, 0), (100, 30), (300, 130), (500, 230), (800, 330)), {k: str(k // 100) for k in range(100, 801, 100)}, 50, 100, ("KNOTS",), drive="ias")
item("sai_ball", "sai", *at(925, 1076), "STANDBY ATTITUDE INDICATOR: works for minutes without power", r=24, drive="sai_", mesh=(14, 28)); item("flag", "sai_flag", *at(900, 1052), "Standby horizon: caged or no power", w=13, h=6, legend="OFF", drive="sai_flag")
toggle("sai_cage", *at(980, 1136), "STANDBY HORIZON: CAGE, or let it run free", ["RUN", "CAGE"], 1, side=True, hide=True)
dial("salt", *at(1045, 1076), 27, "STANDBY ALTIMETER, feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 50, 100, ("ALT",), drive="alt"); window("saltn", *at(1045, 1060), (4, 3), "alt", 4.6, 7)
front("brk", 762, 1156, 1088, 1330, "Circuit breakers", base=BASE, lift=.006, light="CONSOLE")
for _k, _s in enumerate(("AFCS", "BST PUMP", "EMER PUMP", "FLAP", "LDG GEAR", "NOSE STR", "PITCH RATIO", "ROLL RATIO", "SPD BK", "STBY ATT")):
    breaker("cb_" + _s.lower().replace(" ", "_"), *at(796 + 64 * (_k % 5), 1190 + 84 * (_k // 5)), _s, size=1.8)

# --- LOWER CORNERS -------------------------------------------------------------------------------------------------------------
SCALE[0] = 1.25


def corner(id, u0, v0, w, h, name, **kw):
    global _o
    lift = kw.pop("lift", .004)
    return panel(id, w, h, on(u0, v0, lift), 90 - math.degrees(LEAN), name=name, base=kw.pop("base", BASE), light=kw.pop("light", "CONSOLE"), thick=min(lift * 1000, 14), **kw)


corner("gearp", -462, -216, 222, 100, "Landing gear")
item("lever", "gear", 196, 48, "LANDING GEAR handle: up or down. It stays down with weight on the wheels", look="gear", pos=["UP", "DN"], start=1, swing=(26, -26)); text(196, 8, "UP", 3); text(196, 92, "DN", 3)
for _k, _u, _v in (("NOSE", 156, 16), ("LEFT", 142, 36), ("RIGHT", 170, 36)):
    lamp("G_" + _k, _u, _v, 20, 12, _k, GRN, f"{_k} wheel is down and locked", 4.6)
button("horn", 156, 54, "WARNING TONE SILENCE: the gear and stall tones", 9, 9, None, None, "round", (210, 208, 196)); text(156, 65, "TONE SIL", 2.0)
toggle("hook", 156, 82, "ARRESTING HOOK: down for the wire", ["UP", "DN"], 0, tip="wide", side=True, size=2.4, gap=10); text(156, 73, "HOOK", 2.2)
dial("pitch_r", 112, 26, 16, "PITCH RATIO: how far the tail answers the stick", ((0, -130), (1.2, 130)), {0: "0", .4: ".4", .8: ".8", 1.2: "1.2"}, .1, .4, ("PITCH", "RATIO"))
toggle("pitch_sw", 112, 70, "PITCH RATIO: AUTO, or EMERGENCY holds it at 0.4", ["AUTO", "EMERG"], 0, size=2.2, gap=11); text(112, 54, "PITCH RATIO", 2.0)
dial("flap_i", 78, 26, 14, "FLAPS: up, or down 30 degrees", ((0, 40), (1, 140)), {0: "UP", 1: "DN"}, .25, .5, ("FLAPS",))
cur()["stripes"].append((68, 74, 34, 38)); item("pull", "alt_gear", 68, 74, "EMERGENCY LANDING GEAR handle: lets the wheels down without hydraulic pressure", look="striped", pos=["IN", "OUT"], start=0, travel=.05, across=True); text(68, 48, "EMERG LG", 2.4)
cur()["stripes"].append((26, 40, 40, 40)); item("pull", "can_jett", 26, 40, "CANOPY JETTISON: blows the canopy off (kept from working here)", look="striped", pos=["IN", "OUT"], start=0, travel=.03, across=True); text(26, 12, "CANOPY\nJETTISON", 2.4)
text(26, 78, "RADIO CALL\n40019", 3.0); cur()["boxes"].append((26, 78, 40, 16))

corner("jfsp", 240, -216, 116, 100, "Jet fuel starter")
item("pull", "jfs", 26, 34, "JET FUEL STARTER handle: pull, and the small turbine starts from its accumulator", look="jfsh", pos=["IN", "PULLED"], start=0, travel=.05); text(26, 66, "JFS\nPULL", 3.0)
dial("cabin", 82, 30, 24, "CABIN PRESSURE altitude, feet x1000", ((0, -150), (50, 150)), {k: str(k) for k in range(0, 51, 10)}, 5, 10, ("CABIN", "ALT"))
cur()["stripes"].append((82, 78, 50, 26)); item("pull", "vent", 82, 78, "EMERGENCY VENT: lets outside air in", look="striped", pos=["IN", "OUT"], start=0, travel=.03, across=True); text(82, 95, "EMERG VENT", 2.2)

CAP = """
L GEN|R GEN|EMER BST ON
BST SYS MAL|FUEL LOW|BINGO FUEL
L BLEED AIR|R BLEED AIR|ECS
INLET ICE|WNDSHLD HOT|OXY LOW
HYDRAULIC|L OIL PRESS|R OIL PRESS
L ENG CONTR|R ENG CONTR|ANTI SKID
L INLET|R INLET|HOOK
ROLL RATIO|PITCH RATIO|RUDR LMTR
CAS YAW|CAS ROLL|CAS PITCH
AUTO PLT|SPD BK OUT|JFS LOW
AV BIT|TOT TEMP HI|DSPL FLO LO
"""
corner("caution", 378, -104, 92, 152, "Caution lights", base=(24, 24, 25), light="", lift=.008)
for _r, _row in enumerate(CAP.strip().split("\n")):
    for _c, _w in enumerate(_row.split("|")):
        _a = _w.split(" ")
        lamp("C_" + _w.replace(" ", "_"), 16.4 + _c * 29.6, 8.6 + _r * 13.45, 27.8, 11.8, _a[0] + "\n" + " ".join(_a[1:]) if len(_a) > 1 else _w, AMB, "CAUTION: " + _w, 4.8)

# --- SIDE CONSOLES: two rows of panels on each side, read as you look forward ----------------------------------------------------
CX, CY, CEND = 4.640, .715, 5.700                    # their forward end, height and after end
ROWS = {"in": (.212, 142), "out": (.360, 110)}       # the inner edge (metres), the width (mm)
INNER, EDGE = .206, .472


def side(sd, row, id, x, h, name="", **kw):
    """x: the panel's forward edge, millimetres aft of the console's."""
    e, w = ROWS[row]
    return panel(id, w, h, D(CX + x / 1000, CY + .004, -(e + w / 1000) if sd < 0 else e), 0, name=name, light="CONSOLE", base=kw.pop("base", BASE), thick=4, **kw)


SCALE[0] = 1.3
# port, inner row
side(-1, "in", "misc", 4, 100, "Miscellaneous")
text(71, 6, "MISC", 3)
toggle("antiskid", 18, 32, "ANTI-SKID: NORMAL, PULSER or OFF", ["NORM", "PULSER", "OFF"], 0, size=2.2, gap=12); text(18, 15, "ANTI SKID", 2.0)
for _e, _u in ((1, 50), (2, 74)):
    toggle("ramp%d" % _e, _u, 32, f"{'LEFT' if _e == 1 else 'RIGHT'} INLET RAMP: AUTO, or EMERGENCY locks it", ["AUTO", "EMERG"], 0, size=2.0, gap=12)
text(62, 15, "L  INLET RAMP  R", 2.0)
toggle("roll_sw", 98, 32, "ROLL RATIO: AUTO or EMERGENCY", ["AUTO", "EMERG"], 0, size=2.0, gap=12); text(98, 15, "ROLL RATIO", 1.9)
toggle("ldg_lts", 124, 32, "LIGHTS: LANDING, OFF or TAXI", ["LDG LT", "OFF", "TAXI LT"], 1, size=2.0, gap=12, tip="white")
toggle("pbrake", 24, 78, "HOLDING BRAKE: ON holds the wheels while the engines start. It lets go when the throttles move forward", ["ON", "OFF"], 0, size=2.3, gap=12); text(24, 61, "HOLD BRAKE", 2.2)
toggle("spd_brk", 71, 78, "SPEED BRAKE (the switch on the right throttle): out or in", ["IN", "OUT"], 0, size=2.3, gap=12); text(71, 61, "SPEED BRAKE", 2.2)
toggle("vmax", 116, 78, "Vmax (guarded): more power from hotter engines, for a fight you would lose", ["Vmax", "OFF"], 1, tip="guard", size=2.2, gap=13)

side(-1, "in", "fuelc", 108, 122, "Fuel control")
text(71, 6, "FUEL", 3.2)
toggle("dump", 18, 36, "FUEL DUMP: lets fuel out behind the wings (guarded, kept from working here)", ["DUMP", "NORM"], 1, tip="guard", size=2.2, gap=13)
for _id, _u, _s, _n in (("xf_wing", 48, "WING", "WING TANKS"), ("xf_ctr", 78, "CTR", "CENTRE TANK (none carried)"), ("xf_conf", 108, "CONF", "CONFORMAL TANKS (none fitted)")):
    toggle(_id, _u, 36, _n + ": NORMAL, STOP TRANSFER, STOP REFUEL", ["NORM", "STOP XFR", "STOP RFL"], 0, size=1.8, gap=12); text(_u, 17, _s, 2.4)
toggle("ext_xfr", 24, 92, "EXTERNAL TRANSFER: wing tanks or centre tank first", ["WING", "CTR"], 1, size=2.2, gap=12); text(24, 74, "EXT XFR", 2.2)
toggle("slipway", 71, 92, "AIR REFUELING DOOR in the left wing root: CLOSE, OPEN, ORIDE", ["CLOSE", "OPEN", "ORIDE"], 0, size=2.2, gap=12); text(71, 74, "SLIPWAY", 2.2)
toggle("conf_em", 118, 92, "CONFORMAL TANK EMERGENCY TRANSFER", ["L", "NORM ", "R"], 1, size=2.2, gap=12); text(118, 74, "CONF EMERG", 2.0)

side(-1, "in", "radar", 234, 172, "Radar control")
text(71, 6, "RADAR", 3.4)
rotary("rdr_pwr", 34, 46, "RADAR: OFF, STANDBY warms it up, OPERATE, or EMERGENCY", ["OFF", "STBY", "OPR", "EMERG"], 0, -70, 45, 12, "pointer", size=2.3); text(34, 20, "POWER", 2.6)
rotary("rdr_rng", 104, 46, "RANGE of the radar picture, nautical miles", ["10", "20", "40", "80", "160"], 1, -90, 45, 12, "pointer", size=2.6); text(104, 20, "RANGE", 2.6)
rotary("rdr_mode", 34, 104, "RADAR MODE: LONG RANGE SEARCH, SHORT RANGE SEARCH, PULSE, or MAP", ["LRS", "SRS", "PULSE", "MAP"], 0, -70, 45, 11, "pointer", size=2.2); text(34, 80, "MODE SEL", 2.4)
rotary("rdr_spl", 104, 104, "SPECIAL MODE: SNIFF listens without sending, FLOOD lights up everything ahead", ["OFF", "SNIFF", "FLOOD"], 0, -60, 60, 11, "pointer", size=2.2); text(104, 80, "SPL MODE", 2.4)
rotary("rdr_az", 28, 150, "AZIMUTH SCAN: how far it looks to each side, degrees", ["20", "60", "120"], 2, -50, 50, 8, "black", size=2.2); text(28, 133, "AZ SCAN", 2.0); rotary("rdr_el", 71, 150, "ELEVATION SCAN: bars", ["1", "2", "4", "6"], 2, -75, 50, 8, "black", size=2.2); text(71, 133, "EL SCAN", 2.0)
knob("rdr_gain", 114, 150, "Radar GAIN", .5, 7, "black", "GAIN", None)

side(-1, "in", "iffp", 410, 118, "IFF")
text(71, 6, "IFF", 3.2)
rotary("iff_m", 28, 42, "IFF MASTER: tells friends' radars who you are", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -100, 45, 11, "pointer", size=2.0); text(28, 18, "MASTER", 2.4)
for _k, _s in enumerate(("M 1", "M 2", "M 3/A", "M C")):
    toggle("iff_" + str(_k), 66 + 21 * _k, 36, f"IFF {_s}: on or out", ["ON", "OUT"], 0, size=2.0, gap=11); text(66 + 21 * _k, 18, _s, 2.0)
toggle("iff_m4", 28, 92, "IFF MODE 4, the secret code", ["A", "OUT", "B"], 1, size=2.2, gap=12); text(28, 74, "MODE 4", 2.2); toggle("iff_ant", 66, 92, "IFF ANTENNA: UPPER, BOTH, LOWER", ["UPPER", "BOTH", "LOWER"], 1, size=2.0, gap=12); text(66, 74, "ANT SEL", 2.0)
rotary("aai", 112, 92, "AAI: asks aircraft ahead of you who they are", ["OFF", "NORM", "AUTO"], 0, -50, 50, 9, "pointer", size=2.0); text(112, 74, "AAI", 2.4)

side(-1, "in", "bit", 532, 112, "Built-in test")
text(71, 6, "BIT CONTROL", 3)
rotary("bit_sel", 34, 40, "BUILT-IN TEST: which system", ["RDR", "IFF", "INS", "CAS", "HUD", "TEWS"], 0, -110, 44, 11, "pointer", size=2.0); button("bit_go", 78, 40, "BIT INITIATE: starts the test", 13, 13, None, None, "round", (205, 203, 192)); text(78, 25, "INITIATE", 2.2)
toggle("warn_t", 116, 40, "MASTER TEST LIGHT: hold, every lamp lights", ["TEST", "OFF"], 1, spring=(0,), size=2.2, gap=12)
for _k, _s in enumerate(("RDR", "INS", "HUD", "IFF", "TEWS", "CAS", "ADC", "AHRS")):
    lamp("BIT_" + _s, 20 + 34 * (_k % 4), 72 + 20 * (_k // 4), 30, 14, _s, AMB, _s + ": has failed, has no power, or has not been tested", 6)

side(-1, "in", "tewsc", 648, 96, "Threat warning, jammer")
text(71, 6, "TEWS", 3.2)
toggle("ics_op", 20, 34, "ICS, the jammer inside the aircraft: STANDBY, AUTOMATIC or by hand (manual jams all the time and shows you)", ["MAN", "AUTO", "STBY"], 2, size=2.2, gap=12); text(20, 16, "ICS", 2.4)
toggle("rwr_mode", 58, 34, "RADAR WARNING: COMBAT shows only the radars that aim at you, TRAINING all of them", ["COMBAT", "TRNG"], 1, size=2.2, gap=12); text(58, 16, "RWR", 2.4)
toggle("ewws", 98, 34, "EWWS ENABLE: the missile warning tone (guarded)", ["ENABLE", "OFF"], 1, tip="guard", size=2.2, gap=13)
for _k in range(4): lamp("SET_%d" % (_k + 1), 22 + 33 * _k, 74, 28, 15, "SET %d" % (_k + 1), GRN, f"Jammer set {_k + 1}: ready, or sending", 6)

side(-1, "in", "seatp", 748, 58, "Seat")
toggle("seat_adj", 36, 30, "SEAT: up or down", ["UP", "OFF ", "DN"], 1, spring=(0, 2), size=2.3, gap=12); text(36, 12, "SEAT ADJ", 2.4)
toggle("ar_emer", 102, 30, "EMERGENCY AIR REFUELING: opens the door without pressure (guarded)", ["OPEN", "NORM"], 1, tip="guard", size=2.2, gap=13); text(102, 9, "EMERG AIR REFUEL", 2.0)

# port, outer row
side(-1, "out", "ilsp", 4, 96, "ILS and TACAN")
text(55, 6, "ILS / TACAN", 3); window("ils_f", 30, 24, (4, 3, 2, 1, 0), "ils_khz", 6, 9); text(30, 35, "ILS FREQ", 2.0); drum("tcn", 82, 24, 3, "TACAN channel", "tcn", 7, 10, True, "026"); text(82, 38, "TACAN CHAN", 2.0)
rotary("tcn_m", 30, 68, "TACAN: OFF, RECEIVE, TRANSMIT-RECEIVE, AIR-TO-AIR", ["OFF", "REC", "T/R", "A/A"], 0, -70, 45, 10, "pointer", size=2.0); knob("tcn_vol", 82, 68, "TACAN: volume", .4, 8, "black", "VOL", None)
side(-1, "out", "casp", 104, 126, "CAS and autopilot")
text(55, 6, "CAS", 3.2)
for _k, (_id, _s) in enumerate((("yaw", "YAW"), ("roll", "ROLL"), ("pitch", "PITCH"))):
    toggle("cas_" + _id, 20 + 35 * _k, 34, f"CAS {_s}: the control augmentation that steadies the aircraft. RESET it once after the start", ["RESET", "ON", "OFF"], 2, spring=(0,), size=2.1, gap=12); text(20 + 35 * _k, 16, _s, 2.3)
button("to_trim", 24, 74, "T/O TRIM: hold until its light comes on, the trims then stand right for take-off", 12, 12, None, None, "round", (205, 203, 192)); lamp("TO_TRIM", 62, 74, 30, 13, "T/O TRIM", GRN, "Trims stand right for take-off", 4.6)
toggle("ap_att", 28, 106, "AUTOPILOT: ATTITUDE HOLD", ["ATT HOLD", "OFF"], 1, size=2.1, gap=12); toggle("ap_alt", 78, 106, "AUTOPILOT: ALTITUDE HOLD", ["ALT HOLD", "OFF"], 1, size=2.1, gap=12)

side(-1, "out", "thrq", 234, 300, "Throttles", base=(38, 39, 41))
for _e, _u in ((1, 42), (2, 72)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    item("throttles", "thr%d" % _e, _u, 208, f"{_w} THROTTLE: tap to bring it over the stop at OFF, drag it from IDLE to MIL and on to full afterburner", travel=.140, e=_e)
    button("lift%d" % _e, _u, 266, f"{_w} FINGERLIFT: the starter takes hold of the {_w.lower()} engine and turns it", 14, 14, None, "LIFT%d" % _e, "round", (190, 160, 60)); text(_u, 280, "LR"[_e - 1], 3)
text(57, 291, "FINGERLIFTS", 2.6)
for _v, _s in ((236, "OFF"), (208, "IDLE"), (103, "MIL"), (68, "MAX")):
    text(12, _v, _s, 2.8); line((21, _v), (27, _v))
toggle("flaps", 96, 60, "FLAPS: up or down", ["UP", "DN"], 0, tip="wide", size=2.5, gap=13); text(96, 38, "FLAP", 2.6)
toggle("wpn", 96, 120, "WEAPON SELECT (the switch on the right throttle): medium range Sparrow, short range Sidewinder, gun", ["MRM", "SRM", "GUN"], 2, size=2.5, gap=12); text(96, 100, "WPN", 2.6)
knob("rud_trim", 96, 178, "RUDDER TRIM", .5, 10, "bar", "RUD TRIM", ("L", "R")); knob("friction", 96, 240, "THROTTLE FRICTION", .4, 8, "black", "FRICTION", None)
button("disp_fl", 28, 24, "FLARES: throws one", 13, 13, None, None, "round", (180, 40, 30)); text(28, 38, "FLARE", 2.4); button("disp_ch", 62, 24, "CHAFF: throws a bundle", 13, 13, None, None, "round", (205, 203, 192)); text(62, 38, "CHAFF", 2.4)

side(-1, "out", "extl", 538, 100, "Exterior lights")
text(55, 6, "EXTERIOR LIGHTS", 2.8)
rotary("pos_l", 30, 40, "POSITION lights on wing tips and tail", ["OFF", "1", "3", "5", "BRT", "FLASH"], 0, -110, 44, 10, "pointer", size=2.0); text(30, 17, "POSITION", 2.2); toggle("anti", 84, 40, "ANTI-COLLISION lights", ["ANTI COL", "OFF"], 1, size=2.1, gap=12)
rotary("form_l", 55, 80, "FORMATION strips, glowing green", ["OFF", "1", "3", "BRT"], 0, -75, 50, 8, "pointer", size=2.0); text(24, 80, "FORM", 2.4)
side(-1, "out", "iccp", 642, 150, "Radio control")
text(55, 6, "INTEGR COMM CONTROL", 2.5)
for _k, (_id, _s) in enumerate((("tewsv", "TEWS"), ("wpnv", "WPN"), ("ilsv", "ILS"), ("tcnv", "TCN"), ("cautv", "CAUT"), ("launch", "LAUNCH"))):
    knob("vol_" + _id, 20 + 35 * (_k % 3), 28 + 32 * (_k // 3), f"{_s} volume", .6, 7, "black", _s, None)
toggle("ant_uhf", 24, 100, "UHF ANTENNA: UPPER, AUTO, LOWER", ["UPPER", "AUTO", "LOWER"], 1, size=2.1, gap=12); toggle("cipher", 80, 100, "PLAIN or CIPHER radio", ["CIPHER", "PLAIN"], 1, size=2.1, gap=12)
rotary("ky_mode", 55, 134, "KY-58 voice scrambler: mode", ["P", "C", "LD", "RV"], 0, -75, 50, 7, "pointer", size=2.2)
side(-1, "out", "gndp", 796, 70, "Ground power")
text(55, 6, "GND PWR", 2.8)
for _k, _s in enumerate(("CC", "PACS", "1", "2")):
    toggle("gnd_" + _s.lower(), 16 + 26 * _k, 38, "GROUND POWER " + _s + ": for the mechanics", ["A ON", "AUTO", "B ON"], 1, size=1.9, gap=12); text(16 + 26 * _k, 21, _s, 2.2)
side(-1, "out", "gsuit", 870, 60, "Anti-g"); button("t_g", 30, 30, "ANTI-G TEST: blows up the g-suit", 13, 13, None, None, "round", (205, 203, 192)); text(30, 12, "ANTI-G", 2.4); toggle("arm_safe", 80, 32, "ARMAMENT SAFETY OVERRIDE: lets weapons go with the gear down (guarded)", ["ORIDE", "SAFE"], 1, tip="guard", size=2.2, gap=13)

# starboard, inner row
side(1, "in", "engc", 4, 176, "Engine control")
text(71, 6, "ENG CONTROL", 3.4)
for _e, _u in ((1, 24), (2, 118)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    toggle("gen%d" % _e, _u, 36, f"{_w} MAIN GENERATOR", ["ON", "OFF"], 1, size=2.4, gap=12); text(_u, 17, "%s GEN" % "LR"[_e - 1], 2.5)
    toggle("eec%d" % _e, _u, 88, f"{_w} ENGINE CONTROL (EEC): the computer that trims the engine; it needs the afterburner's fuel", ["ON", "OFF"], 1, size=2.4, gap=12); text(_u, 69, "%s ENG\nCONTR" % "LR"[_e - 1], 2.2)
    toggle("mst%d" % _e, _u, 144, f"{_w} ENGINE MASTER: opens the fuel valve (guarded)", ["ON", "OFF"], 1, tip="guard", size=2.4, gap=13); text(_u, 122, "%s ENG\nMASTER" % "LR"[_e - 1], 2.2)
toggle("emer_gen", 71, 36, "EMERGENCY GENERATOR: AUTO starts it when a main generator is lost; MANUAL; ISOLATE for a smoking cockpit", ["AUTO", "MAN", "ISOL"], 2, size=2.2, gap=12); text(71, 17, "EMER GEN", 2.5)
toggle("jfs_sw", 71, 96, "JET FUEL STARTER switch: ON before you pull its handle", ["ON", "OFF"], 1, size=2.4, gap=12); text(71, 75, "STARTER\nJFS", 2.4)
lamp("JFS_READY", 71, 134, 34, 14, "READY", GRN, "The jet fuel starter is up to speed", 6); toggle("ext_pwr", 71, 160, "EXTERNAL POWER: NORMAL, or RESET", ["RESET", "NORM"], 1, side=True, size=2.0, gap=10)

side(1, "in", "navc", 184, 216, "Navigation control")
text(71, 6, "NAV CONTROL", 3.2)
screen("nav_scr", 71, 30, 120, 34, "NAVIGATION DATA: steerpoint, distance, position", reg(160, 320, 320, 90))
rotary("ins", 38, 84, "INERTIAL NAVIGATION: STOR aligns quickly, GC fully; turn it to INS when ALN lights. Stand still meanwhile", ["OFF", "STOR", "GC", "INS"], 0, -75, 50, 13, "pointer", size=2.5); text(38, 58, "MODE", 2.4)
rotary("nav_sel", 104, 84, "DATA SELECT: what the window shows", ["DEST", "PP", "WIND", "TCN", "TIME"], 0, -100, 45, 11, "pointer", size=2.0); text(104, 58, "DATA SEL", 2.4)
for _k in range(12):
    _s = "1 2/N 3 4/W 5 6/E 7 8/S 9 CLR 0 ENT".split()[_k]
    button("nk_" + _s.split("/")[0].lower(), 22 + 26 * (_k % 3), 126 + 22 * (_k // 3), {"CLR": "CLEAR", "ENT": "ENTER: the next steerpoint"}.get(_s, f"Key {_s[0]}: steerpoint {_s[0]} (0: the base)"), 21, 17, _s.replace("/", "\n"), **DARK)
lamp("ALN", 118, 124, 32, 15, "ALN", GRN, "Aligned: turn the knob to INS", 7); toggle("cc", 118, 164, "CENTRAL COMPUTER: works out steering and aiming", ["AUTO", "OFF"], 1, size=2.4, gap=12); text(118, 145, "CC", 2.6)

side(1, "in", "tewsw", 404, 84, "TEWS power")
text(71, 6, "TEWS PWR", 3)
for _k, (_id, _s, _n) in enumerate((("ics_p", "ICS", "ICS, the jammer inside the aircraft: power"), ("rwr_p", "RWR", "RADAR WARNING RECEIVER: power"), ("ewws_p", "EWWS", "EWWS, the electronic warfare warning set: power"))):
    toggle(_id, 24 + 47 * _k, 48, _n, ["ON", "OFF"], 1, size=2.5, gap=12); text(24 + 47 * _k, 28, _s, 2.6)
side(1, "in", "compc", 492, 104, "Compass")
text(71, 6, "COMPASS", 3)
rotary("cmp_m", 30, 44, "COMPASS: SLAVED to the magnetic field, DIRECTIONAL GYRO, or bare COMPASS", ["SLVD", "DG", "COMP"], 0, -50, 50, 10, "pointer", size=2.2); knob("cmp_lat", 86, 44, "LATITUDE", .7, 9, "black", "LAT", ("0", "90")); button("cmp_sync", 122, 44, "PUSH TO SYNCHRONISE", 11, 11, None, None, "round", (205, 203, 192)); text(122, 30, "SYNC", 2.2)
button("cmp_fast", 30, 86, "FAST ERECT: rights the gyro quickly", 11, 11, None, None, "round", (205, 203, 192)); text(56, 86, "FAST ERECT", 2.2); toggle("cmp_hem", 108, 82, "HEMISPHERE", ["N", "S"], 0, side=True, size=2.6, gap=9)
side(1, "in", "ewp", 600, 70, "Engine start fuel", base=BASE)
text(71, 8, "ENG START FUEL", 2.8)
for _e, _u in ((1, 36), (2, 106)): toggle("sfuel%d" % _e, _u, 42, "START FUEL: AUTO trims it by the outside temperature", ["RICH", "AUTO", "LEAN"], 1, size=2.3, gap=12)

# starboard, outer row
side(1, "out", "oxy", 4, 150, "Oxygen", base=(28, 30, 32))
text(55, 7, "OXYGEN REGULATOR", 2.8); dial("oxy_p", 74, 38, 22, "OXYGEN pressure, psi x100", ((0, -140), (5, 140)), {k: str(k) for k in range(6)}, .5, 1, ("PSI", "x100"), arcs=((.5, 1.2, G_ARC),))
item("flag", "oxy_flow", 26, 38, "FLOW: blinks white as you breathe", w=24, h=11, legend="FLOW", drive="oxy_flow"); cur()["boxes"].append((26, 38, 28, 15)); text(26, 24, "FLOW", 2.4)
toggle("oxy_emer", 20, 108, "OXYGEN: EMERGENCY, NORMAL, or TEST MASK", ["EMER", "NORM", "TEST"], 1, spring=(2,), tip="red", size=2.2, gap=13); toggle("oxy_100", 55, 108, "OXYGEN: 100 % or mixed", ["100%", "NORM"], 1, tip="white", size=2.2, gap=13); toggle("oxy_sup", 90, 108, "OXYGEN SUPPLY", ["ON", "OFF"], 1, tip="green", size=2.2, gap=13); text(90, 132, "SUPPLY", 2.4)
side(1, "out", "ecsp", 158, 108, "Environmental control")
dial("oxy_q", 28, 36, 20, "OXYGEN QUANTITY, litres", ((0, -140), (10, 140)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("LITERS",), arcs=((0, 2, R_ARC),)); button("oxy_t", 28, 76, "OXYGEN GAGE TEST: hold, the needle falls and OXY LOW lights", 10, 10, None, None, "round", (205, 203, 192)); text(28, 90, "OXY TEST", 2.0)
for _id, _u, _v, _s, _n, _p, _st in (("ice_eng", 66, 32, "ENG ICE", "ENGINE ANTI-ICE", ["ON", "OFF"], 1), ("ice_ws", 94, 32, "WSHLD", "WINDSHIELD ANTI-ICE", ["ON", "OFF"], 1), ("pitot", 80, 80, "PITOT HEAT", "PITOT HEAT: warms the speed probes", ["ON", "OFF"], 1)):
    toggle(_id, _u, _v, _n, _p, _st, size=2.2, gap=12); text(_u, _v - 18, _s, 2.1)
side(1, "out", "tempc", 270, 104, "Air conditioning")
text(55, 6, "TEMP CONTROL", 2.8); rotary("air_src", 32, 44, "AIR SOURCE: which engine's air cools and pressurises the cockpit", ["OFF", "L ENG", "BOTH", "R ENG"], 2, -80, 50, 11, "pointer", size=2.0); text(32, 20, "AIR SOURCE", 2.0)
knob("temp", 84, 40, "TEMPERATURE of the cockpit", .5, 11, "bar", "TEMP", ("C", "H")); toggle("temp_m", 84, 82, "TEMPERATURE: AUTO, by hand, or OFF", ["AUTO", "MAN", "OFF"], 0, size=2.0, gap=12)
side(1, "out", "canp", 378, 118, "Canopy")
text(24, 12, "CANOPY", 3); item("lever", "canopy", 55, 62, "CANOPY handle: UP opens it, DN closes it, and LOCKED before you taxi", look="canh", pos=["UP", "HOLD", "DN", "LOCKED"], start=0, swing=(-40, -14, 14, 40))
for _v, _s in ((26, "UP"), (48, "HOLD"), (76, "DN"), (100, "LOCKED")): text(92, _v, _s, 2.8)
side(1, "out", "intl", 500, 176, "Interior lights")
text(55, 6, "INTERIOR LIGHTS", 2.8)
for _k, (_id, _s, _n) in enumerate((("lt_flt", "FLT INST", "FLIGHT INSTRUMENTS"), ("lt_eng", "ENG INST", "ENGINE INSTRUMENTS"), ("lt_aux", "AUX INST", "OTHER INSTRUMENTS"), ("lt_lcon", "L CONSOLE", "LEFT CONSOLE"), ("lt_rcon", "R CONSOLE", "RIGHT CONSOLE"), ("lt_flood", "STORM FLOOD", "FLOOD LIGHTS"))):
    knob(_id, 20 + 35 * (_k % 3), 32 + 40 * (_k // 3), _n + ": lighting", 0, 9, "grey", None, None); text(20 + 35 * (_k % 3), 18 + 40 * (_k // 3), _s, 1.9)
knob("lt_warn", 22, 116, "WARNING AND CAUTION LIGHTS: brightness", 1, 9, "grey", None, None); text(22, 101, "WARN CAUT", 1.9); toggle("lt_stby", 55, 116, "STANDBY INSTRUMENTS: lighting", ["STBY INST", "OFF"], 1, size=2.0, gap=12); toggle("lt_test", 90, 116, "LIGHT TEST: hold, every lamp lights", ["LT TEST", "OFF"], 1, spring=(0,), size=2.0, gap=12); knob("lt_chart", 55, 156, "CHART LIGHT", 0, 7, "black", "CHART LT", None)
side(1, "out", "cmdp", 680, 130, "Countermeasures dispenser")
text(55, 6, "CMD", 3.2)
rotary("cm_mode", 32, 46, "DISPENSER: OFF, STANDBY, by hand only, half automatic, or AUTOMATIC (flares go by themselves when a missile comes)", ["OFF", "STBY", "MAN", "SEMI", "AUTO"], 0, -100, 45, 11, "pointer", size=2.1); text(32, 22, "MODE", 2.4)
toggle("cm_sel", 84, 46, "What it throws: CHAFF, BOTH, FLARES", ["CHAFF", "BOTH", "FLARE"], 1, size=2.1, gap=12); toggle("cm_jett", 84, 98, "FLARE JETTISON (guarded): throws every flare", ["JETT", "NORM"], 1, tip="guard", size=2.2, gap=13)
digits("ch_n", 30, 90, (1, 0), "ch_n", 5, 8, GRN, "Chaff left"); digits("fl_n", 30, 110, (1, 0), "fl_n", 5, 8, GRN, "Flares left"); text(12, 90, "CH", 2.5); text(12, 110, "FL", 2.5)
side(1, "out", "podp", 814, 70, "TEWS pod"); text(55, 7, "TEWS POD", 2.8); rotary("pod", 34, 42, "JAMMING POD (none carried)", ["OFF", "STBY", "XMIT"], 0, -50, 50, 9, "pointer", size=2.0); toggle("pod_x", 84, 40, "JAMMING POD (none carried)", ["XMIT 1", "OFF", "XMIT 2"], 1, size=2.0, gap=12)

# --- on the windscreen's arch: compass, refuelling and shoot lights ----------------------------------------------------------------
panel("compp", 52, 52, D(4.375, 1.545, .225), 90, 0, lean=0, name="Magnetic compass", light="INST", base=(24, 24, 25), thick=22, spin=-24); item("compass", "mag", 26, 26, "Magnetic compass: works without power", r=19)
panel("arl", 44, 20, D(4.375, 1.548, -.282), 90, 0, name="Refuelling light", light="", base=(20, 20, 21), thick=16, spin=46); lamp("AR_RDY", 22, 10, 38, 14, "AR READY", GRN, "Ready to refuel in the air", 6)
panel("lsl", 44, 20, D(4.375, 1.618, -.185), 90, 0, name="Lock and shoot lights", light="", base=(20, 20, 21), thick=16, spin=30); lamp("LOCK_SHOOT", 22, 10, 38, 14, "LOCK/SHOOT", GRN, "LOCK or SHOOT: steady, the radar or the seeker holds a target; flashing, it is in range", 6)

# on the seat's port side
panel("seat_p", 70, 30, D(5.085, .838, -.2245), 0, 90, name="Ejection seat", light="CONSOLE", base=(74, 78, 80), thick=4)
item("lever", "seat_arm", 35, 18, "EJECTION SEAT lever: ARMED before take-off", look="safety", pos=["SAFE", "ARMED"], start=0, swing=(-40, 40)); text(13, 6, "SAFE", 3); text(56, 6, "ARMED", 3)

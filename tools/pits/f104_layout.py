"""Every panel, switch, knob, lamp and dial of the F-104G's cockpit (game id f104), as data (see sheet.py).

The instruments' places were measured off pictures of the cockpit taken from the pilot's eye (a Luftwaffe F-104G and
Aerges' one for DCS, looked at only): a black-faced panel of 3 1/8 inch instruments under an arched glare shield, the
radar scope between two lower panels, two sub-panels that turn aft to the side consoles. What the switches do and the
start follow the CF-104's and F-104G's flight manuals as far as they can be read on the web. Guesses: exact millimetres,
the small print, half of the warning lights' legends, the outer rows of both consoles, and the external power switch.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text as _text

LIGHTS = ["", "INST", "ENG", "CONSOLE"]
YEL, G_ARC, R_ARC = (222, 176, 40), (60, 175, 90), (214, 50, 34)
BASE, CASE, GREYP = (34, 35, 37), (25, 26, 27), (128, 134, 138)
IVORY, BRASS = (205, 203, 192), (176, 160, 118)
SHEET = (320, 320)                       # the picture of the radar scope
DARK = dict(col=(40, 41, 43))
X0, GROUND = 9.3, 1.50


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/f104.py: x aft from the nose, y up from its axis, s to starboard."""
    return (s, X0 - x, y + GROUND)


def text(u, v, s, size=2.7, col=None, rot=0, anchor="mm"):
    """Words on several lines get air between them."""
    rows = s.split("\n")
    for k, t in enumerate(rows):
        _text(u, v + (k - (len(rows) - 1) / 2) * size * 1.62, t, size, col, rot, anchor)


# --- MAIN PANEL. px, py: points of the picture, its middle the homing indicator's ------------------------------------------
LEAN = math.radians(9)
K, MX, MY = 3.6, 1460, 773
PX, PY = 3.190, .562                     # the panel's middle


def on(u, v, lift=0.0):
    """u to the right and v up from the panel's middle, millimetres; lift: out of its face, metres."""
    u, v = u / 1000, v / 1000
    return D(PX - v * math.sin(LEAN) + lift * math.cos(LEAN), PY + v * math.cos(LEAN) + lift * math.sin(LEAN), u)


def U(px):
    return (px - MX) / K


def V(py):
    return (MY - py) / K


_o = (0, 0)
B = 1318                                 # the right half was measured in a second picture


def at(px, py):
    """A point of the picture on the panel being filled."""
    return (px - _o[0]) / K, (py - _o[1]) / K


def front(id, x0, y0, x1, y1, name="", lift=.008, light="INST", base=CASE, shape=None, **kw):
    """A case between two corners of the picture."""
    global _o
    _o = (x0, y0)
    return panel(id, (x1 - x0) / K, (y1 - y0) / K, on(U(x0), V(y0), lift), 90 - math.degrees(LEAN), name=name, light=light, base=base, thick=min(lift * 1000, 24),
                 shape=[at(x, y) for x, y in shape] if shape else None, **kw)


def small(id, px, py, r, name, *a, light="ENG", **kw):
    """A small round gauge in its own case."""
    q = (r + 3.4) * K
    front(id + "_c", px - q, py - q, px + q, py + q, "", lift=.004, light=light, shape=[(px + q * math.cos(t), py + q * math.sin(t)) for t in (j * math.tau / 28 for j in range(28))])
    dial(id, r + 3.4, r + 3.4, r, name, *a, **kw)


SCALE[0] = 1.12
# speed and height
front("iasp", 945, 394, 1257, 708, "Airspeed and Mach", lift=.012)
dial("ias", *at(1102, 542), 34.5, "AIRSPEED, knots x100, and Mach number", ((0, 0), (50, 14), (100, 42), (150, 88), (200, 128), (300, 184), (400, 226), (500, 264), (600, 296), (700, 322), (800, 344)),
     {100: "1", 150: "1.5", 200: "2", 300: "3", 400: "4", 500: "5", 600: "6", 700: "7", 800: "8"}, 10, 50, (), arcs=((745, 755, R_ARC),))
text(*at(1102, 484), "KNOTS x100", 1.9); window("mach", *at(1102, 600), (2, 1, 0), "mach100", 4.6, 6.6); text(*at(1102, 573), "MACH x100", 1.6)
item("needle", "ias_bug", *at(1102, 542), "Speed marker: SET INDEX moves it", r=34.5, look="bug", length=1, cal=((0, 0), (50, 14), (100, 42), (150, 88), (200, 128), (300, 184), (400, 226), (500, 264), (600, 296), (700, 322), (800, 344)), drive="ias_bug")
knob("ias_set", *at(1215, 667), "SET INDEX: the speed marker", .22, 5, "grey", None, None)
front("altp", 945, 716, 1257, 1008, "Altimeter", lift=.012)
dial("alt", *at(1102, 866), 33.5, "ALTIMETER, feet: the pointer shows hundreds", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, ())
window("altn", *at(1055, 862), (4, 3, 2), "alt", 5.4, 8.4); text(*at(1138, 818), "ALT", 3.2); window("baro", *at(1155, 898), (3, 2, 1, 0), "mb", 3.3, 5.2); text(*at(1054, 893), "1000 FT", 1.6)
item("flag", "alt_flag", *at(1050, 820), "PNEU: the altimeter has no current and works on air pressure alone", w=11, h=4.4, legend="PNEU", drive="alt_flag")
knob("baro_set", *at(975, 985), "Altimeter setting", .5, 5, "grey", None, None); toggle("alt_rst", *at(1224, 985), "ALTIMETER: ELECT brings the corrected height back after a break in the current, STBY is air pressure alone", ["ELECT", "STBY"], 0, hide=True, size=1.8); text(*at(1172, 994), "ELECT/STBY", 1.7)

# left: trim, turn and slip, acceleration, radio channel, radio altimeter
front("trimg", 403, 640, 487, 728, "Trim", lift=.005, shape=[(445 + 42 * math.cos(q * math.tau / 24), 684 + 42 * math.sin(q * math.tau / 24)) for q in range(24)])
dial("trim_i", *at(445, 684), 9.6, "AUTO TRIM: how far the autopilot has trimmed the stabilizer", ((-1, -150), (1, -30)), {}, .5, 1, (), length=.85); text(*at(458, 684), "AUTO\nTRIM", 1.7)
front("turnp", 490, 560, 690, 772, "Turn and slip", lift=.009)
dial("turn", *at(590, 662), 22.5, "TURN AND SLIP: one mark is a full turn in four minutes", ((-1.5, -38), (1.5, 38)), {}, 1, 1, (), length=.86)
item("needle", "slip", *at(590, 720), "Slip ball: keep it in the middle with the pedals", r=16, length=.2, look="ball", cal=((-1, 0), (1, 0)), slide=(1, 0), drive="slip"); text(*at(590, 758), "4 MIN TURN", 1.9)
for _x in (572, 608): line(at(_x, 708), at(_x, 732))
front("accp", 722, 505, 937, 722, "Acceleration", lift=.008)
dial("gmeter", *at(815, 616), 23.5, "ACCELERATION, g", ((-4, -230), (0, -95), (4, 0), (10, 130)), {k: str(k) for k in range(-2, 11, 2)}, .5, 1, ("ACCEL", ""), arcs=((7, 7.6, R_ARC), (-3.2, -2.8, R_ARC)))
button("g_reset", *at(910, 700), "ACCELEROMETER: PUSH TO SET brings the marks back", 7, 7, None, None, "round", (56, 56, 58))
front("uhfcp", 556, 780, 756, 976, "UHF channel", lift=.010)
rotary("uhf_chan", *at(650, 892), "UHF RADIO: the preset channel", [str(k + 1) for k in range(20)], 6, -160, 16.8, 14, "pointer", hide=True); text(*at(632, 800), "UHF", 3.4)
for _k in range(20):
    _a = math.radians(-160 + 16.8 * _k); text(*at(650 + 76 * math.sin(_a), 892 - 76 * math.cos(_a)), str(_k + 1), 2.0)
small("radalt", 870, 852, 20.5, "RADIO ALTIMETER: height over the ground, feet x100", ((0, 10), (100, 45), (200, 80), (300, 112), (400, 142), (500, 170), (1000, 225), (5000, 320)), {100: "1", 200: "2", 300: "3", 400: "4", 500: "5", 1000: "10", 5000: "50"}, 50, 100, (), light="INST")
text(23.9, 17, "RADIO ALT", 1.9); text(23.9, 31, "FT x100", 1.9)
item("flag", "ralt_flag", 23.9, 35.5, "Radio altimeter: off, or too high", w=11, h=4, legend="OFF", drive="ralt_flag")
front("raltl", 905, 742, 938, 772, "", lift=.004); lamp("RALT_LOW", *at(921, 757), 6, 5, "LOW", RED_, "You are lower than the radio altimeter's marker", 2.4)
front("ralts", 752, 915, 812, 970, "", lift=.005); knob("ralt_set", *at(782, 942), "RADIO ALTIMETER: off at the left stop, then on; it sets the height at which its red lamp lights", 0, 6, "black", None, None)

# top row
front("inlp", 1066, 334, 1180, 378, "", lift=.005, light="ENG"); lamp("INLET_TEMP", *at(1123, 356), 29, 10, "ENGINE AIR\nINLET TEMP", AMB, "ENGINE AIR INLET TEMPERATURE: too fast for the engine, slow down", 3.2)
front("slowp", 1203, 322, 1327, 378, "", lift=.005, light="ENG"); lamp("SLOW", *at(1265, 350), 31, 12.5, "SLOW", RED_, "SLOW: too hot in the air intakes, pull the throttle back", 8)
front("radc", 1670, 320, 1808, 380, "", lift=.005); text(*at(1739, 335), "RADIO CALL", 2.0); text(*at(1739, 361), "DA 255", 4.2)
small("aoa", 1362, 465, 18, "EQUIVALENT ANGLE OF ATTACK, 0 to 5: at 5 the stick shakes, and just after it the kicker pushes", ((0, -75), (5, 75)), {k: str(k) for k in range(6)}, .5, 1, (), arcs=((4.6, 5.0, R_ARC),), light="INST")
text(21.4, 27, "EQUIVALENT\nANGLE OF ATTACK", 1.7)
front("vvip", 1455, 332, 1668, 556, "Vertical velocity", lift=.010)
dial("vvi", *at(1553, 456), 25.5, "CLIMB: vertical velocity, feet a minute x1000", ((-6, -270), (-4, -228), (-2, -176), (-1, -138), (0, -90), (1, -42), (2, -4), (4, 48), (6, 90)), {-4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, .5, 1, ("CLIMB", ""))

# position and homing indicator
front("phip", 1272, 579, 1655, 956, "Position and homing", lift=.011)
item("hsi_card", "phi", *at(1460, 768), "POSITION AND HOMING INDICATOR: the card turns with the aircraft, the long pointer leads to the chosen place", r=38.5, plain=True)
item("needle", "phi_brg", *at(1460, 768), "Bearing to the chosen place", r=38, look="course", length=1, cal=((0, 0), (360, 360)), drive="phi_brg")
item("needle", "phi_trk", *at(1460, 768), "Your track over the ground", r=39, look="tick", length=1, cal=((0, 0), (360, 360)), drive="phi_trk")
window("phi_dist", *at(1460, 930), (2, 1, 0), "phi_dist", 4.4, 6.2); text(*at(1538, 938), "NM", 1.9); text(*at(1385, 940), "P.H.I.", 1.9)
rotary("phi_sel", *at(1310, 625), "HOMING INDICATOR: N, the inertial navigator; TAC, the base's TACAN beacon", ["N", "TAC"], 0, 0, 60, 7, "pointer", hide=True); text(*at(1310, 590), "N", 2.4); text(*at(1357, 604), "TAC", 2.0)
knob("phi_griv", *at(1612, 625), "GRIV: the map grid's variation", .5, 8.5, "grey", None, None); text(*at(1570, 598), "GRIV", 2.3)
knob("phi_dst", *at(1312, 912), "DIST: sets a distance by hand", .5, 8.5, "grey", None, None); text(*at(1325, 868), "DIST", 2.3)
knob("phi_brk", *at(1612, 912), "BRG: sets a bearing by hand", .5, 8.5, "grey", None, None); text(*at(1600, 868), "BRG", 2.3)
item("flag", "phi_flag", *at(1460, 700), "Homing indicator: no current, or the platform is not level yet", w=14, h=6, legend="OFF", drive="phi_flag")

# attitude, and the approach cross below it
front("adip", 1675, 400, 1985, 706, "Attitude", lift=.014)
item("adi_ball", "adi", *at(1818, 550), "ATTITUDE INDICATOR", r=34.5, ratio=1.6, drive="")
item("flag", "att_flag", *at(1818, 632), "Attitude: no current, or the platform is not level yet", w=14, h=6, legend="OFF", drive="att_flag")
knob("adi_trim", *at(1962, 682), "Attitude: pitch trim", .5, 7, "black", None, None)
front("xptp", 1675, 738, 1985, 1006, "Approach and steering", lift=.014)
dial("turn2", *at(1812, 873), 32.5, "STEERING INDICATOR: small pointer, the rate of turn", ((-1, 150), (1, 210)), {}, .5, 1, (), length=.95, drive="turn2")
for _s in (-1, 1): line(at(1812 + _s * 70, 873), at(1812 + _s * 26, 873), w=1.2)
for _k in (-2, -1, 1, 2): line(at(1812 + 22 * _k, 795), at(1812 + 22 * _k, 803)); line(at(1735, 873 + 22 * _k), at(1743, 873 + 22 * _k))
item("needle", "ils_v", *at(1812, 873), "Steering bar: fly towards it, to the chosen place or along the landing beam", r=27, length=.80, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=1.0)
item("needle", "ils_h", *at(1812, 873), "Glide bar: on the landing beam it shows the way down; with the radar at TA it leads you over the hills", r=27, length=.80, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=.5)
item("flag", "ils_flag", *at(1862, 822), "Steering: nothing to follow", w=10, h=5, legend="OFF", drive="ils_flag")

# engine instruments
small("rpm1", B + 742, 542, 21, "PERCENT RPM: push START, throttle to IDLE at 10, idle 67, full power 100", ((0, -5), (10, 22), (100, 268), (110, 295)), {k: str(k) for k in range(0, 101, 10)}, 2, 10, ("PERCENT", "RPM"), arcs=((67, 100, G_ARC), (102, 104, R_ARC)))
small("egt1", B + 745, 729, 21, "EXHAUST TEMPERATURE, C x100: 588 at full power", ((0, 75), (2, 110), (4, 150), (6, 206), (8, 262), (10, 300), (12, 335)), {k: str(k) for k in range(0, 13, 2)}, .5, 1, ("TEMP", "C x100"), arcs=((3.2, 5.9, G_ARC), (5.9, 6.2, R_ARC), (6.2, 9.5, YEL), (9.5, 9.9, R_ARC)))
small("oil1", B + 925, 729, 21, "OIL PRESSURE, psi: 12 or more at idle", ((0, 180), (20, 235), (40, 285), (80, 430), (100, 480)), {k: str(k) for k in (0, 20, 40, 60, 80, 100)}, 5, 20, ("OIL", "PSI"), arcs=((12, 45, G_ARC), (45, 50, YEL), (50, 54, R_ARC)))
small("inlet", B + 1117, 700, 21, "ENGINE AIR INLET TEMPERATURE, C: 100 is the limit", ((-50, 215), (0, 260), (50, 300), (100, 340), (150, 380)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, (), arcs=((-40, 100, G_ARC), (100, 104, R_ARC)))
text(32, 24.4, "ENGINE\nAIR\nINLET\nTEMP", 1.9)
small("noz1", B + 742, 920, 21, "NOZZLE POSITION, 0 shut to 10 open: 8 at idle, 1 to 3 at military, open in the afterburner", ((0, 30), (10, 330)), {k: str(k) for k in range(0, 11)}, .5, 1, ("NOZZLE", "POSITION"))
small("ff1", B + 925, 925, 21, "FUEL FLOW, pounds an hour x1000", ((0, 0), (1, 40), (2, 80), (3, 120), (4, 158), (6, 230), (8, 268), (10, 300), (12, 330)), {k: str(k) for k in (0, 1, 2, 3, 4, 6, 8, 10, 12)}, .5, 1, ("FUEL FLOW", "PPH x1000"), arcs=((.4, 11.6, G_ARC),))
front("firep", B + 860, 552, B + 998, 612, "Fire warning", lift=.006, light="ENG"); lamp("FIRE", *at(B + 929, 582), 34, 13, "FIRE", RED_, "FIRE in the engine bay: throttle OFF, fuel shut-off OFF", 9)

# the foot of the panel
front("limp", 1262, 960, 1462, 1006, "", lift=.004, base=(44, 46, 48)); text(*at(1362, 983), "SPEED LIMIT 500 KNOTS WITH\nPYLON FUEL AND EMPTY TIPS", 1.75)
front("mcp", 1466, 962, 1650, 1006, "Master caution", lift=.005, light="ENG"); button("mc", *at(1558, 984), "MASTER CAUTION: a warning light is on. Push to put this one out", 47, 9, "PUSH TO RESET  CAUTION", "MASTER_CAUTION", glow=AMB, **DARK)
front("whtp", 1716, 1010, 1778, 1062, "", lift=.004, light="ENG"); button("lt_test", *at(1747, 1036), "WARNING LIGHTS TEST: hold, every lamp must light", 9, 9, None, None, "round", (226, 226, 220))
front("evtp", 1188, 1012, 1322, 1078, "Event button, flaps", lift=.013, base=(168, 174, 178)); cur()["ink"] = (20, 21, 22)
text(*at(1220, 1022), "EVENT", 1.7); button("event", *at(1220, 1052), "EVENT: marks this moment on the flight recorder", 7, 7, None, None, "round", (60, 60, 62)); text(*at(1284, 1022), "FLAP", 1.7)
lamp("FLAP_ASYM", *at(1284, 1052), 7, 7, "ASY", RED_, "FLAP ASYMMETRY: the flaps do not run alike, they stop", 2.6)

# under the hood's two ends: the radio's frequency, the canopy's light
panel("freqp", 66, 24, on(U(345) + 5, V(560) - 5, .034), 90 - math.degrees(LEAN), name="UHF frequency", light="INST", base=CASE, thick=14, spin=19)
digits("uhf_f", 30, 10, (4, 3, 2, 1, 0), "uhf_khz", 6.6, 9.5, RED_, "UHF radio: the frequency set by hand, megahertz and hundredths"); text(28, 20.5, "UHF MAN. FREQ.", 2.0); button("freq_t", 59, 10, "UHF FREQUENCY: PUSH TO TEST, every digit shows 8", 7.5, 7.5, None, None, "round", (60, 60, 62))
panel("canl", 62, 22, on(U(B + 945), V(443) + 4, .034), 90 - math.degrees(LEAN), name="Canopy light", light="ENG", base=CASE, thick=14, spin=-20)
lamp("CANOPY", 31, 11, 42, 12, "CANOPY\nUNSAFE", RED_, "CANOPY UNSAFE: it is not shut and locked", 5)

# --- LOWER PANELS: weapons to port, the radar scope, hydraulics and fuel to starboard ----------------------------------------------
LOW, LX, LY = math.radians(17), 3.168, .480


def low(u, v, lift=0.0):
    """u from the middle, v down from the lower panels' upper edge, millimetres."""
    u, v = u / 1000, v / 1000
    return D(LX + v * math.sin(LOW) + lift * math.cos(LOW), LY - v * math.cos(LOW) + lift * math.sin(LOW), u)


SCALE[0] = 1.2
panel("armp", 156, 152, low(-233, 0, .006), 90 - math.degrees(LOW), name="Weapons and sight", light="INST", base=BASE, thick=6, shape=[(4, 20), (20, 20), (20, 0), (74, 0), (74, 20), (150, 20), (156, 26), (156, 146), (150, 152), (122, 152), (108, 138), (24, 138), (18, 148), (0, 148), (0, 60)])
toggle("rnd_rst", 46, 11, "ROUNDS COUNTER RESET: SLOW or FAST winds the counter", ["SLOW", "OFF", "FAST"], 1, spring=(0, 2), side=True, size=1.9, gap=9)
for _k, (_id, _s) in enumerate((("g_l", "L"), ("g_n", "N"), ("g_r", "R"))): lamp(_id, 30 + 15 * _k, 29, 9, 9, _s, GRN, "LANDING GEAR: green, this leg is down and locked", 4.5)
text(45, 38, "LG INDICATORS", 1.8)
for _k, (_id, _s, _n) in enumerate((("flap_le", "LE", "LEADING"), ("flap_te", "TE", "TRAILING"))):
    item("drum", _id, 82 + 15 * _k, 29, f"{_n} EDGE FLAPS: U up, T take-off, L land, # moving", w=8, h=8, drive=_id, place=0, start=0, chars="UTL#"); cur()["boxes"].append((82 + 15 * _k, 29, 10.5, 10.5)); text(82 + 15 * _k, 37.5, _s, 1.8)
text(89.5, 42, "FLAP POSITION", 1.7)
window("rounds", 17, 48, (2, 1, 0), "rounds", 4.6, 7); text(17, 57.5, "ROUNDS\nCOUNTER", 1.7)
toggle("wpn_sel", 62, 58, "WEAPON SELECTOR: MISSILE, GUN or ROCKET. Bombs fall when a station button is pushed in", ["MISSILE", "GUN", "ROCKET"], 1, side=True, size=2.0, gap=10); text(62, 68, "GUN", 2.0)
line((62, 44), (62, 50)); line((28, 64), (40, 60)); line((84, 60), (96, 64)); line((28, 66), (28, 71)); line((96, 66), (96, 71))
for _k, (_u, _v, _n) in enumerate(((14, 80, "left wing tip"), (30, 76, "left pylon"), (46, 80, "left fuselage"), (62, 80, "right fuselage"), (80, 76, "right pylon"), (97, 80, "right wing tip"))):
    button("sta_%d" % (_k + 1), _u, _v, f"STATION, {_n}: push in to choose what hangs there" + ("" if _k in (1, 4) else (" (a Sidewinder)" if _k in (2, 3) else " (a fuel tank)")), 9, 9, "LR"[_k > 2], "STA_%d" % (_k + 1), glow=GRN, latch=True, col=(30, 62, 42))
line((4, 90), (106, 90)); text(28, 94, "BOMBS", 2.5); line((52, 90), (52, 134)); line((82, 90), (82, 134)); text(67, 94, "MISSILE", 2.2)
toggle("bomb_arm", 16, 114, "BOMBS: NOSE & TAIL fuzes live, or SAFE. Safe bombs do not go off", ["NOSE&TAIL", "SAFE"], 1, size=1.8, gap=11.5)
toggle("bomb_rel", 39, 114, "BOMB RELEASE: AUTO drops one after the other while you hold the button, MANUAL one for each press", ["AUTO", "MAN"], 1, size=1.9, gap=11.5)
knob("msl_vol", 67, 112, "MISSILE: volume of the Sidewinder's growl", .6, 8, "bar", None, None); text(58, 126, "SIG", 2); text(76, 126, "VOL", 2)
toggle("arm", 95, 114, "ARMAMENT & CAMERA (guarded): up, the trigger and the bomb button work", ["ARMT&CAM", "SAFE"], 1, tip="guard", size=1.9, gap=14)
line((109, 22), (109, 134)); text(137, 79.5, "OPTICAL SIGHT", 1.7)
toggle("sgt_mode", 119, 38, "SIGHT: NORMAL, the radar sets its distance; OFF; or MANUAL, it stands still at the depression set by hand", ["NORM", "OFF", "MAN"], 1, size=1.9, gap=11.5); drum("depr", 142, 32, 3, "SIGHT DEPRESSION, mils below the nose, for bombs", "depr", 4.6, 6.6, True, "000"); text(142, 42, "DEPRESSION", 1.6)
toggle("sgt_cage", 119, 68, "SIGHT: CAGE holds the ring still, UNCAGE lets it lead the target", ["CAGE", "UNCAGE"], 1, size=1.7, gap=11)
knob("ret_lt", 139, 62, "RETICLE LIGHT: brightness of the sight's ring", .8, 7.5, "bar", None, None); text(139, 49.5, "RETICLE LT", 1.6); text(131, 73, "DIM", 1.6); text(147, 73, "BRT", 1.6)
rotary("span", 137, 96, "TARGET SPAN, feet: the ring is as wide as such a target 1,000 feet away", ["20", "30", "40", "50", "60"], 1, -100, 50, 8, "pointer", size=1.9); text(116, 89, "SPAN", 1.7)
toggle("sgt_pwr", 124, 130, "OPTICAL SIGHT: power", ["ON", "OFF"], 1, size=2.0, gap=11)
toggle("boresight", 10, 136, "TEST OPTICAL BORESIGHT: hold, the ring must stand on the fixed cross", ["TEST", "OFF"], 1, spring=(0,), hide=True); text(24, 133, "BORESIGHT", 1.5)
item("button", "gear_horn", 149, 142, "HORN SILENCE: the landing gear's warning horn stops", w=6, h=6, legend=None, lamp=None, look="round", col=(70, 70, 72), latch=False, glow=(1, 1, 1))

panel("manp", 50, 15, low(-158, -6, .010), 90 - math.degrees(LOW), name="Manual landing gear", light="", base=GREYP, thick=4)
item("pull", "gear_em", 24, 8, "MANUAL LANDING GEAR: pull, the wheels fall out by their own weight. Then put the gear lever DOWN", look="stripedw", pos=["IN", "OUT"], start=0, travel=.03, grab=(0, 0, 14))

panel("radp", 146, 190, low(-73, 2, .020), 90 - math.degrees(LOW), name="Radar scope", light="INST", base=CASE, thick=20, shape=[(8, 0), (138, 0), (146, 8), (146, 182), (138, 190), (8, 190), (0, 182), (0, 8)])
screen("radar", 73, 62, 106, 106, "RADAR SCOPE (NASARR): aircraft ahead, the ground from above, or the hills in your way", (0, 0, 1, 1), round=True)
text(73, 5, "ATTACK", 2.2); text(8, 62, "<", 4); text(138, 62, ">", 4)
toggle("xmtr", 16, 132, "RADAR TRANSMITTER: ON, or OFF, when it only listens", ["XMTR", "OFF"], 0, size=2.0, gap=11)
knob("rad_int", 42, 142, "INTENSITY: brightness of the scope", .8, 11, "ringw", None, None); text(42, 124, "INTENSITY", 1.9); text(42, 159, "ERASE", 1.8)
rotary("rad_rng", 76, 142, "RANGE of the radar, nautical miles", ["10", "20", "40", "80"], 1, -75, 50, 8, "pointer", size=2.3); text(76, 160, "RANGE", 2.1)
knob("rad_mem", 110, 142, "MEMORY: how long the echoes glow", .5, 11, "ringw", None, None); text(110, 124, "MEMORY", 1.9); toggle("ttg", 134, 138, "TIME TO GO: the circle closes in the last 20 seconds, or 2 minutes", ["20 S", "2 MIN"], 0, size=1.8, gap=11); 
toggle("cltr", 20, 174, "CLUTTER ELIMINATOR: weak echoes of the ground go", ["CLTR", "ELIM"], 0, side=True, size=1.9, gap=9); button("rad_hor", 60, 174, "HORIZON LINE centred", 8, 8, None, None, "round", (60, 60, 62)); text(74, 174, "HOR LINE CTR", 1.7, None, 0, "lm"); button("rad_tun", 128, 174, "TRANSMITTER TUNED: hold, the scope's edge lights when the radar is in tune", 8, 8, None, None, "round", (60, 60, 62)); text(128, 184, "XMTR TUN", 1.7)

panel("spwp", 132, 62, low(-66, 194, .014), 90 - math.degrees(LOW), name="Special weapon", light="INST", base=BASE, thick=12)
text(66, 6, "SPECIAL WEAPON", 2.7)
toggle("spw_rdy", 24, 32, "SPECIAL WEAPON: READY, SAFE or EMERGENCY JETTISON (guarded; this aircraft carries none)", ["READY", "SAFE", "EMER JETT"], 1, tip="guard", size=1.8, gap=13); toggle("spw_lock", 62, 32, "SPECIAL WEAPON: DROP, or LOCKED to its rack", ["DROP", "LOCK"], 1, tip="red", size=2.0, gap=12); text(62, 54, "RELEASE", 1.9)
rotary("labs", 102, 34, "BOMBING COMPUTER (LABS): LOW TOSS or HIGH TOSS", ["LO TOSS", "OFF", "HI TOSS"], 1, -50, 50, 8, "pointer", size=1.8); text(102, 54, "FUZING", 1.9)

panel("hydp", 156, 152, low(77, 0, .003), 90 - math.degrees(LOW), name="Hydraulics, fuel", light="ENG", base=GREYP, thick=6, shape=[(0, 6), (6, 0), (152, 0), (156, 4), (156, 146), (152, 152), (122, 152), (106, 136), (30, 136), (14, 148), (0, 148)])
cur()["ink"] = (24, 25, 26)
panel("ratp", 64, 15, low(90, -6, .008), 90 - math.degrees(LOW), name="Ram air turbine", light="", base=GREYP, thick=4)
item("pull", "rat", 30, 8, "RAM AIR TURBINE: pull, a propeller swings out into the wind and gives current and hydraulic pressure when the engine is out", look="stripedw", pos=["IN", "OUT"], start=0, travel=.035, grab=(0, 0, 14))
panel("nozp", 66, 15, low(152, -6, .008), 90 - math.degrees(LOW), name="Emergency nozzle closure", light="", base=GREYP, thick=4)
item("pull", "noz_em", 34, 8, "EMERGENCY NOZZLE CLOSURE: pull when the nozzle stands open and will not shut: full thrust without the afterburner", look="nozh", pos=["IN", "OUT"], start=0, travel=.035, grab=(0, 0, 14))


def lowbox(id, u, v, w, h, name, base=CASE, lift=.010, **kw):
    """A case of its own on the starboard lower panel."""
    return panel(id, w, h, low(77 + u, v, lift), 90 - math.degrees(LOW), name=name, light="ENG", base=base, thick=6, **kw)


def lowdial(id, u, v, r, *a, **kw):
    c = r + 3
    lowbox(id + "_c", u - c, v - c, 2 * c, 2 * c, "", lift=.010, shape=[(c + c * math.cos(t), c + c * math.sin(t)) for t in (j * math.tau / 28 for j in range(28))])
    dial(id, c, c, r, *a, **kw)


lowbox("clrp", 6, 24, 78, 44, "Terrain clearance, antenna tilt")
window("clr", 22, 22, (3, 2, 1, 0), "clr", 4.4, 6.6); text(22, 9, "CLEARANCE", 2.0); text(22, 35, "FEET", 2.0)
dial("tilt_i", 58, 20, 14, "ANTENNA TILT, degrees up or down", ((-10, -160), (10, -20)), {-10: "-10", 0: "0", 10: "10"}, 2.5, 5, (), length=.9); text(58, 39, "ANTENNA TILT", 1.8)
lowdial("cabin", 116, 46, 20, "CABIN PRESSURE ALTITUDE, feet x1000", ((0, -150), (50, 150)), {k: str(k) for k in range(0, 51, 10)}, 2, 10, ("CABIN", "ALTITUDE"))
lowbox("gsp", 6, 76, 40, 42, "Ground speed"); dial("gs_i", 20, 19, 15, "GROUND SPEED, knots x100, from the inertial navigator", ((0, -140), (10, 140)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("KTS",)); text(20, 38.5, "GROUND SPEED", 1.8)
for _k in (1, 2):
    lowdial("hyd%d" % _k, 60, 62 + 24 * _k, 8.4, f"HYDRAULICS {_k}, psi x1000: 3 is right. " + ("It moves the flight controls" if _k == 1 else "Flight controls, gear, brakes, speed brakes"), ((0, -140), (4, 140)), {0: "0", 2: "2", 4: "4"}, 1, 2, (), arcs=((2.8, 3.2, G_ARC),))
lowdial("fuel", 90, 98, 18, "FUEL inside the aircraft, pounds x1000", ((0, -160), (7, 150)), {k: str(k) for k in range(8)}, .5, 1, ("FUEL", "x1000"), arcs=((0, 1.2, R_ARC),))
lowdial("fuel_x", 132, 98, 18, "FUEL in the tanks outside, pounds x100: the switch below says which", ((0, -160), (14, 150)), {k: str(k) for k in range(0, 15, 2)}, 1, 2, ("FUEL", "EXT"))
lowbox("extqp", 112, 122, 42, 26, "External fuel quantity", base=BASE, lift=.006)
toggle("ext_q", 21, 16, "EXTERNAL FUEL QUANTITY: TIP or PYLON tanks on the gauge above (no pylon tanks are carried)", ["TIP", "PYL"], 0, side=True, size=2.0, gap=8); text(21, 5, "EXT FUEL QTY", 1.8)
panel("bclp", 30, 26, low(95, 128, -.004), 90 - math.degrees(LOW), name="Canopy jettison", light="", base=GREYP, thick=4)
item("pull", "can_jett", 15, 14, "CANOPY JETTISON: blows the canopy off (blocked here)", look="strap", pos=["IN", "OUT"], start=0, travel=.03, grab=(0, 10, 14))

# --- SUB-PANELS, upright, turned towards the pilot -----------------------------------------------------------------------------------
SIDE, SX, SS, SY, SW, SH = 50, 3.203, .235, .470, 262, 320
_c, _s = math.cos(math.radians(SIDE)), math.sin(math.radians(SIDE))


def sub(sd, along, v, lift=0.0):
    """along: millimetres from the inner edge outboard; v down."""
    a = along / 1000
    return D(SX + a * _s + lift * _c, SY - v / 1000, sd * (SS + a * _c - lift * _s))


_edge = [(0, 0), (150, 0), (158, 126), (176, 140), (262, 166), (262, 320), (0, 320)]                # along, v: the sill cuts its upper corner off
SCALE[0] = 1.25
panel("lsub", SW, SH, sub(-1, SW, 0, .003), 90, SIDE, name="Left sub-panel", light="CONSOLE", base=GREYP, thick=3, shape=[(SW - a, v) for a, v in _edge][::-1])
panel("lfwd", 168, 250, sub(-1, 172, 6, .007), 90, SIDE, name="Landing gear, starting", light="CONSOLE", base=BASE, thick=4, shape=[(58, 0), (164, 0), (168, 6), (168, 240), (160, 250), (8, 250), (0, 240), (0, 150), (22, 126), (40, 110)])
item("button", "jett", 92, 26, "EXTERNAL STORES JETTISON: tip tanks, bombs and missiles all fall. Hold it", w=19, h=19, legend=None, lamp=None, look="round", col=(196, 36, 30), latch=False, glow=(1, 1, 1)); text(92, 43, "EXT STORES\nJETTISON", 1.9)
for _e, _u in ((1, 86), (2, 116)):
    toggle("start%d" % _e, _u, 76, f"START {_e}: push it up once, the starter turns the engine and the plugs spark. STOP-START ends it. Two systems, one is enough", ["START", "", "STOP"], 1, spring=(0, 2), size=2.1, gap=12); text(_u, 58, str(_e), 2.8)
text(142, 76, "STOP\nSTART", 2.0)
for _k, _s2 in enumerate(("STABILIZER", "AILERON", "RUDDER")): lamp("TRIM_" + _s2[:3], 70, 104 + 11 * _k, 34, 8, _s2, GRN, f"TAKE-OFF TRIM: the {_s2.lower()} trim stands right for take-off", 4)
text(108, 115, "TAKE-OFF\nTRIM LTS", 2.0); button("to_trim", 140, 115, "TAKE-OFF TRIM: push, every trim runs to its take-off place", 10, 10, None, None, "round", IVORY); text(140, 104, "TRIM", 2.0)
toggle("antiskid", 128, 160, "ANTI-SKID: keeps the wheels from locking", ["ON", "OFF"], 1, tip="wide", size=2.1, gap=13); text(128, 142, "ANTI-SKID", 2.0)
item("lever", "gear", 44, 176, "LANDING GEAR lever: UP or DOWN. Not above 260 knots", look="gear104", pos=["UP", "DN"], start=1, swing=(-24, 13)); text(66, 146, "UP", 2.6); text(66, 206, "DOWN", 2.6); text(66, 176, "LDG\nGEAR", 2.1)
button("gear_lk", 20, 150, "LANDING GEAR LOCK OVERRIDE: frees the lever on the ground (kept from working here)", 7, 7, None, None, "round", (196, 36, 30))
toggle("ldg_lts", 96, 176, "LANDING LIGHT, OFF, TAXI LIGHT", ["LDG LT", "OFF", "TAXI"], 1, tip="wide", size=2.0, gap=13)
toggle("anti_ice", 128, 210, "ENGINE and DUCT ANTI-ICE: hot air keeps ice off the intakes", ["ON", "OFF"], 1, size=2.1, gap=12); text(128, 192, "ANTI-ICE", 1.9)
toggle("pitot", 96, 218, "PITOT HEAT: warms the speed probe on the nose", ["ON", "OFF"], 1, size=2.1, gap=12); text(96, 238, "PITOT HEAT", 1.9)
panel("chutp", 26, 90, sub(-1, 37, 30, .006), 90, SIDE, name="Drag chute", light="", base=GREYP, thick=3)
item("pull", "chute", 13, 24, "DRAG CHUTE handle: pull after touchdown, below 205 knots. Pull again (it turns a quarter and comes further out) to let the parachute go", look="chute104", pos=["IN", "OUT", "TURNED, RELEASE"], start=0, travel=.05, grab=(0, 0, 24))
panel("brkp", 60, 40, sub(-1, 78, 266, .006), 90, SIDE, name="Wheel brake", light="CONSOLE", base=BASE, thick=3)
item("pull", "pbrake", 30, 24, "EMERGENCY BRAKE handle: OUT holds the wheels. It stands in for the chocks here: push it in before you roll", look="tee_s", across=True, pos=["IN", "OUT"], start=1, travel=.028); text(30, 6, "EMER BRAKE", 2.1)

panel("rsub", SW, SH, sub(1, 0, 0, .003), 90, -SIDE, name="Right sub-panel", light="CONSOLE", base=GREYP, thick=3, shape=_edge)
panel("warnp", 124, 168, sub(1, 14, 8, .007), 90, -SIDE, name="Warning lights", light="ENG", base=BASE, thick=4)
toggle("storm", 62, 19, "STORM LIGHTS: white floods against the flash of lightning", ["ON", "OFF"], 1, size=2.1, gap=10.5); text(40, 19, "STORM\nLIGHTS", 2.0)
lamp("OIL_LEVEL", 20, 44, 9, 9, "OIL", RED_, "ENGINE OIL LEVEL: the tank runs low, shut the nozzle by hand in time", 3.4); text(20, 34, "OIL LEVEL", 1.7); button("oil_t", 98, 26, "OIL WARNING TEST: hold, the red lamp beside it must light", 9, 9, None, None, "round", (226, 226, 220)); text(98, 15, "OIL TEST", 1.9)
WARN = ("CANOPY|UNSAFE", "ENGINE OIL|LOW", "AUTO PITCH|CONTROL OUT", "NO 1|GEN OUT", "NO 2|GEN OUT", "DC MONITORED|BUS OUT", "FIXED FREQ|OUT", "HYD SYS|OUT", "FUEL BOOST|PUMP FAIL", "FUEL LOW|LEVEL", "INST ON|EMER PWR", "INERTIAL|NAV OUT", "STAB DAMPER|OUT", "ANTI-SKID|OUT")
for _k, _w in enumerate(WARN):
    lamp("W_" + _w.replace("|", " ").replace(" ", "_").replace("-", "_"), 35 + 54 * (_k % 2), 61 + 15 * (_k // 2), 51, 11.6, _w.replace("|", " "), AMB, "WARNING LIGHT: " + _w.replace("|", " "), 3.9)
panel("loxp", 52, 54, sub(1, 14, 182, .007), 90, -SIDE, name="Liquid oxygen", light="ENG", base=CASE, thick=4)
dial("lox", 26, 27, 20, "LIQUID OXYGEN, litres", ((0, -140), (5, 140)), {k: str(k) for k in range(6)}, .5, 1, ("LITERS", "OXYGEN"), arcs=((0, .6, R_ARC), (.6, 5, G_ARC)))
panel("genp", 104, 62, sub(1, 14, 244, .007), 90, -SIDE, name="Generators", light="CONSOLE", base=BASE, thick=4)
for _e, _u in ((1, 26), (2, 62)): toggle("gen%d" % _e, _u, 34, f"GENERATOR {_e} (guarded): RESET for a moment, then ON", ["RESET", "ON", "OFF"], 2, spring=(0,), tip="guard", size=2.1, gap=14); text(_u, 7, "GEN %d" % _e, 2.5)
toggle("fuel_t", 91, 34, "FUEL QUANTITY TEST: hold, both needles fall to 0", ["TEST", "OFF"], 1, spring=(0,), size=1.9, gap=12); text(91, 10, "FUEL QTY", 1.8)
panel("defp", 84, 84, sub(1, 124, 182, .007), 90, -SIDE, name="Canopy defogger", light="CONSOLE", base=BASE, thick=4, shape=[(0, 0), (78, 0), (84, 8), (84, 84), (0, 84)])
knob("defog", 42, 34, "CANOPY DEFOGGER: hot air over the glass", .3, 15, "bar", None, None); text(20, 56, "OFF", 2.3); text(64, 56, "FULL", 2.3); text(42, 66, "CANOPY\nDEFOGGER", 2.3)

panel("extp", 84, 44, sub(1, 124, 270, .007), 90, -SIDE, name="External power", light="CONSOLE", base=BASE, thick=4)
toggle("ext_pwr", 26, 23, "EXTERNAL POWER: current from the ground cart. ON before the start, OFF when the generators run", ["ON", "OFF"], 1, tip="wide", size=2.1, gap=13); text(60, 23, "EXTERNAL\nPOWER", 2.3)

# --- SIDE CONSOLES ----------------------------------------------------------------------------------------------------------------------
CX, CY, CEND = 3.440, .150, 4.125
INNER, EDGE = .205, .432
ROWS = {-1: {"strip": (.207, 27), "in": (.236, 128), "out": (.366, 65)}, 1: {"in": (.207, 139), "out": (.348, 83)}}


def side(sd, row, id, x, h, name="", **kw):
    """x: the panel's forward edge, millimetres aft of the console's."""
    e, w = ROWS[sd][row]
    return panel(id, w, h, D(CX + x / 1000, CY + .004, -(e + w / 1000) if sd < 0 else e), 0, name=name, light="CONSOLE", base=kw.pop("base", BASE), thick=4, **kw)


SCALE[0] = 1.22
# port: the throttle's housing with the flap lever, then radar, autopilot, radio
side(-1, "in", "thrq", 2, 226, "Throttle", base=(40, 41, 43))
item("throttle1", "thr1", 74, 152, "THROTTLE: tap to bring it over the stop at OFF, drag it from IDLE to military power and on to full afterburner", travel=.104, grab=(0, 0, 150))
item("lever", "flaps", 24, 112, "FLAP lever: UP, TAKE OFF, LAND", look="flap104", pos=["UP", "TAKE OFF", "LAND"], start=0, swing=(-26, 0, 26)); text(24, 60, "FLAPS UP", 2.1); text(24, 164, "LAND", 2.1)
text(74, 216, "OFF      IDLE", 2.2); knob("friction", 112, 210, "THROTTLE FRICTION", .4, 6.5, "black", None, None)
toggle("spd_brk", 108, 24, "SPEED BRAKES (the switch on the throttle's grip): out or in", ["IN", "OUT"], 0, tip="wide", size=2.3, gap=12); text(80, 24, "SPEED\nBRAKES", 2.1)
side(-1, "in", "rdrc", 230, 116, "Radar control")
text(64, 6, "RADAR CONTROL", 2.6)
rotary("rad_mode", 42, 46, "RADAR: OFF; STANDBY warms it up; AIR TO AIR; GROUND MAP; CONTOUR MAP, only hills as high as you; TERRAIN AVOIDANCE", ["OFF", "STBY", "AA", "GM", "CM", "TA"], 0, -120, 44, 12, "pointer", size=2.3); text(42, 21, "MODE", 2.1)
knob("rad_tilt", 98, 34, "ANTENNA TILT", .5, 10, "grey", None, None); text(98, 18, "ANT TILT", 2.1)
knob("rad_gain", 20, 92, "GAIN of the radar", .6, 8, "knobg", None, None); text(20, 78, "GAIN", 2.1)
rotary("rad_clr", 62, 94, "CLEARANCE: the height over the hills, feet, that TERRAIN AVOIDANCE leads you at", ["200", "400", "600", "800", "1000"], 1, -100, 50, 10, "ringw", hide=True); text(62, 76, "CLEARANCE", 2.1)
knob("rad_off", 102, 94, "OFFSET CURSOR: moves the scope's cross to a mark beside the target", .5, 10, "ringw", None, None); text(102, 76, "OFFSET CURSOR", 1.9)
side(-1, "in", "apil", 348, 92, "Autopilot")
text(64, 6, "AUTOPILOT", 2.7)
rotary("ap_pit", 32, 34, "AUTOPILOT, up and down: PITCH holds the nose, ALT the height, MACH the speed", ["PITCH", "ALT", "MACH"], 1, -55, 55, 10, "pointer", size=2.1); rotary("ap_lat", 32, 74, "AUTOPILOT, to the sides: ROLL holds the bank, HDG the heading, NAV steers for the chosen place", ["ROLL", "HDG", "NAV"], 1, -55, 55, 10, "pointer", size=2.1)
toggle("ap_on", 92, 30, "AUTOPILOT: engage. The stick's small lever lets go of it", ["ENGAGE", "OFF"], 1, tip="wide", size=2.1, gap=12); toggle("ap_trim", 92, 70, "AUTOMATIC TRIM", ["AUTO", "MAN"], 0, size=2.1, gap=12); text(112, 70, "TRIM", 2.0)
side(-1, "in", "uhfp", 442, 116, "UHF radio")
text(64, 6, "UHF COMM", 2.7)
rotary("uhf_mode", 26, 34, "UHF: OFF, MAIN, BOTH with the guard channel, or direction finder", ["OFF", "MAIN", "BOTH", "ADF"], 0, -85, 56, 9, "pointer", size=2.0); toggle("uhf_pre", 70, 34, "UHF: the PRESET channel, or the frequency set by hand (MANUAL)", ["PRESET", "MANUAL"], 0, size=2.0, gap=12); knob("uhf_vol", 108, 32, "UHF: volume", .6, 7.5, "black", "VOL", None)
drum("uhf_m", 64, 76, 5, "UHF FREQUENCY by hand, megahertz and hundredths", "uhf_m", 11, 14, True, "24360"); text(64, 60, "FREQUENCY  MC", 2.2); button("uhf_tone", 20, 102, "TONE: sends a tone so that others can find you", 9, 9, None, None, "round", IVORY); text(40, 102, "TONE", 2.1); toggle("uhf_sq", 98, 102, "SQUELCH", ["SQ", "OFF"], 0, side=True, size=2.1, gap=8)
side(-1, "in", "selp", 560, 74, "Intercom")
knob("ics_vol", 30, 38, "INTERCOM: volume", .6, 17, "grey", None, None); text(30, 9, "INTERCOM", 2.3); toggle("ics_mic", 76, 38, "INTERCOM: HOT MIC always sends", ["HOT", "COLD"], 1, tip="red", size=2.1, gap=12); button("ics_call", 108, 38, "CALL: louder than every radio", 11, 11, None, None, "round", (196, 36, 30)); text(108, 24, "CALL", 2.1)
side(-1, "in", "blankl", 636, 48, "Cover plate", base=(44, 45, 47))

side(-1, "strip", "damp", 230, 250, "Dampers")
for _k, (_id, _s2, _n, _p) in enumerate((("ant_sel", "ANT", "UHF ANTENNA: upper, or lower", ["UPR", "LWR"]), ("damp_p", "PITCH", "PITCH DAMPER: steadies the nose", ["ON", "OFF"]), ("damp_r", "ROLL", "ROLL DAMPER: steadies the wings", ["ON", "OFF"]), ("damp_y", "YAW", "YAW DAMPER: steadies the tail", ["ON", "OFF"]), ("apc", "APC", "AUTO PITCH CONTROL: shakes the stick, then pushes it, before the aircraft pitches up", ["ON", "OFF"]))):
    toggle(_id, 13.5, 32 + 48 * _k, _n, _p, 0 if _k == 0 else 1, size=2.1, gap=11.5); text(13.5, 13.5 + 48 * _k, _s2, 2.1)

side(-1, "out", "fsop", 2, 112, "Fuel shut-off")
item("lever", "fuel_so", 30, 66, "FUEL SHUT-OFF (red guard): ON opens the valve to the engine", look="fuelso", pos=["ON", "OFF"], start=1, swing=(-22, 22)); text(32, 8, "FUEL\nSHUT-OFF", 2.3); text(54, 46, "ON", 2.3); text(54, 88, "OFF", 2.3)
side(-1, "out", "fselp", 116, 112, "Fuel selection")
toggle("tip_sel", 18, 38, "TIP TANKS: their fuel goes first", ["TIP", "OFF"], 1, size=2.1, gap=12); toggle("pyl_sel", 46, 38, "PYLON TANKS (none are carried)", ["PYLON", "OFF"], 1, size=2.1, gap=12); text(32, 10, "FUEL SEL", 2.4); toggle("boost", 18, 88, "FUEL BOOST PUMPS", ["ON", "OFF"], 1, size=2.1, gap=12); text(18, 69, "BOOST", 2.0); toggle("refuel", 46, 88, "AIR REFUELLING probe (not fitted)", ["ON", "OFF"], 1, size=2.1, gap=12); text(46, 69, "REFUEL", 2.0)
side(-1, "out", "seqp", 230, 190, "Release sequence")
text(32, 7, "RELEASE SEQ", 2.3)
rotary("seq_sel", 32, 42, "RELEASE: bombs SINGLE, in PAIRS, or in a TRAIN", ["SGL", "PAIR", "TRAIN"], 0, -50, 50, 10, "pointer", size=2.0); rotary("seq_time", 32, 98, "TIME between two bombs of a train, hundredths of a second", ["6", "10", "14", "20"], 1, -75, 50, 10, "pointer", size=2.2); text(32, 76, "TIME", 2.2); rotary("seq_fuze", 32, 152, "FUZE: which of the fuzes is live", ["NOSE", "BOTH", "TAIL"], 1, -50, 50, 10, "pointer", size=2.0); text(32, 130, "FUZE", 2.2)
side(-1, "out", "cbl", 422, 130, "Circuit breakers")
for _k, (_id, _s2) in enumerate((("cb_gun", "GUN"), ("cb_bomb", "BOMBS"), ("cb_flap", "FLAPS"), ("cb_gear", "GEAR"), ("cb_apc", "APC"), ("cb_nozz", "NOZZLE"))): breaker(_id, 18 + 29 * (_k % 2), 20 + 42 * (_k // 2), _s2, "5", 2.0)
side(-1, "out", "blankl2", 554, 130, "Cover plate", base=(44, 45, 47))

# starboard, inner row
side(1, "in", "oxyp", 2, 104, "Oxygen", base=(28, 30, 32))
text(70, 6, "OXYGEN REGULATOR", 2.5); dial("oxy_p", 104, 34, 18, "OXYGEN pressure, psi x100", ((0, -140), (5, 140)), {k: str(k) for k in range(6)}, .5, 1, ("PSI", "x100"), arcs=((.6, 1.2, G_ARC),))
item("flag", "oxy_flow", 36, 30, "FLOW: blinks white as you breathe", w=24, h=10, legend="FLOW", drive="oxy_flow"); cur()["boxes"].append((36, 30, 28, 14)); text(36, 18, "FLOW", 2.2)
toggle("oxy_emer", 24, 76, "OXYGEN: EMERGENCY, NORMAL, or TEST MASK", ["EMER", "NORM", "TEST"], 1, spring=(2,), tip="red", size=1.9, gap=12); toggle("oxy_100", 68, 76, "OXYGEN: 100 % or mixed", ["100%", "NORM"], 1, tip="white", size=2.0, gap=12); toggle("oxy_sup", 112, 76, "OXYGEN SUPPLY", ["ON", "OFF"], 1, tip="green", size=2.0, gap=12); text(112, 96, "SUPPLY", 2.0)
side(1, "in", "tacp", 108, 86, "TACAN")
text(70, 6, "TACAN", 2.8); drum("tcn", 38, 40, 3, "TACAN channel", "tcn", 9, 13, True, "048"); text(38, 24, "CHANNEL", 2.2)
rotary("tcn_m", 100, 42, "TACAN: OFF, RECEIVE, TRANSMIT-RECEIVE (distance too)", ["OFF", "REC", "T/R"], 0, -55, 55, 11, "pointer", size=2.2); knob("tcn_vol", 30, 70, "TACAN: volume", .4, 7, "black", None, None); text(50, 70, "VOL", 2.2)
side(1, "in", "iffp", 196, 146, "IFF")
text(70, 6, "IFF / SIF", 2.8)
rotary("iff_m", 32, 42, "IFF MASTER: tells friends' radars who you are", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -100, 45, 10, "pointer", size=2.0); text(32, 21, "MASTER", 2.1); toggle("ident", 98, 38, "I/P: hold, you show up on the controllers' radar", ["I/P", "OFF"], 1, spring=(0,), size=2.0, gap=13)
for _k, _s2 in enumerate(("M 1", "M 2", "M 3/A", "AUDIO", "M 4")): toggle("iff_" + str(_k), 17 + 26 * _k, 86, f"IFF {_s2}: on or out", ["ON", "OUT"], 0 if _k < 3 else 1, size=1.9, gap=11); text(17 + 26 * _k, 68.5, _s2, 2.0)
for _k, _s2 in enumerate(("1", "3/A", "2")): knob("iff_c%d" % _k, 26 + 43 * _k, 124, f"IFF: code of MODE {_s2}", .2 + .25 * _k, 9, "knobg", None, None); text(26 + 43 * _k, 138, "MODE " + _s2, 1.9)
side(1, "in", "dcup", 344, 96, "Bombing control")
text(70, 6, "DCU-9/A", 2.8)
rotary("dcu", 46, 48, "DCU-9/A, control of the special weapon: OFF, SAFE, GROUND or AIR burst (none is carried)", ["OFF", "SAFE", "GND", "AIR"], 0, -75, 50, 14, "pointer", size=2.3); lamp("DCU_W", 106, 34, 30, 11, "WARNING", RED_, "DCU-9/A: the weapon is armed", 4.5); button("dcu_t", 106, 66, "DCU-9/A: lamp test", 10, 10, None, None, "round", IVORY); text(106, 80, "TEST", 2.0)
side(1, "in", "stap", 442, 118, "Navigation stations")
text(70, 6, "PHI STATION", 2.7)
rotary("stpt", 44, 54, "STATION of the homing indicator: where its pointer leads you. 0 is the base", [str(k) for k in range(8)], 1, -120, 34, 15, "pointer", size=2.4)
window("tgt_d", 104, 34, (3, 2, 1, 0), "tgt_nm10", 5, 8); text(104, 22, "NM x10", 2.1); window("tgt_b", 104, 62, (2, 1, 0), "tgt_brg", 5, 8); text(104, 50, "BEARING", 2.1); toggle("phi_hold", 104, 96, "STATION: FLY TO it, or HOLD the course", ["FLY TO", "HOLD"], 0, side=True, size=1.9, gap=9)
side(1, "in", "blankr", 562, 122, "Cover plate", base=(44, 45, 47))

# starboard, outer row
side(1, "out", "extl", 2, 126, "Exterior lights")
text(42, 6, "EXT LIGHTS", 2.5)
toggle("pos_l", 20, 34, "NAVIGATION LIGHTS: BRIGHT, OFF, DIM", ["BRT", "OFF", "DIM"], 1, size=2.1, gap=12); text(20, 16, "NAV", 2.0); toggle("pos_f", 60, 34, "NAVIGATION LIGHTS: FLASH or STEADY", ["FLASH", "STEADY"], 1, size=2.0, gap=12)
toggle("form_l", 20, 86, "FORMATION LIGHTS", ["ON", "OFF"], 1, size=2.1, gap=12); text(20, 68, "FORM", 2.0); knob("form_d", 60, 84, "FORMATION LIGHTS: brightness", .6, 8, "black", "DIM", None)
side(1, "out", "elp", 130, 90, "Jamming pod")
text(42, 6, "EL-70     EL-73", 2.2)
for _k, (_id, _s2) in enumerate((("el70_s", "STBY"), ("el73_s", "STBY"), ("el70_x", "XMIT"), ("el73_x", "XMIT"), ("el70_t", "TEST"), ("el73_t", "TEST"))): button(_id, 22 + 40 * (_k % 2), 22 + 23 * (_k // 2), "JAMMING POD EL-7" + "03"[_k % 2] + ": " + _s2 + " (no pod is carried)", 26, 15, _s2, None, latch=_k < 4, **DARK)
side(1, "out", "insp", 222, 142, "Compass, inertial navigator")
rotary("cmp_m", 42, 32, "COMPASS: SLAVED turns the card to the north and keeps it there, FREE runs on the gyro", ["FREE", "SLAVED"], 0, -40, 80, 9, "pointer", size=2.0); text(42, 9, "COMPASS MODE", 2.1); line((6, 54), (77, 54)); text(42, 62, "INERTIAL\nNAVIGATOR", 2.3)
rotary("ins", 42, 100, "INERTIAL NAVIGATOR: ALIGN while you stand still, NAV when INERTIAL NAV OUT has gone out", ["OFF", "STBY", "ALIGN", "NAV"], 0, -75, 50, 12, "pointer", size=2.2)
side(1, "out", "airp", 366, 110, "Cockpit air")
toggle("press", 20, 32, "COCKPIT PRESSURE: NORMAL, or RAM AIR from outside", ["NORM", "RAM"], 0, size=2.0, gap=12); text(20, 13, "PRESS", 2.0); knob("temp", 60, 32, "TEMPERATURE of the cockpit", .5, 9, "bar", None, None); text(60, 13, "TEMP", 2.0); text(60, 50, "COLD  HOT", 1.9)
toggle("rain", 20, 84, "RAIN REMOVAL: hot air over the windscreen, not above 296 knots", ["ON", "OFF"], 1, size=2.1, gap=12); text(20, 66, "RAIN", 2.0); item("pull", "scoop", 60, 82, "PILOT'S FRESH AIR SCOOP: pull to open", look="pinl", pos=["IN", "OUT"], start=0, travel=.02); text(60, 102, "AIR SCOOP", 1.9)
side(1, "out", "ckpt", 478, 110, "Cockpit lights")
text(42, 6, "INTERIOR LIGHTS", 2.2)
for _k, (_id, _s2, _n) in enumerate((("lt_inst", "INSTR", "INSTRUMENTS"), ("lt_eng", "ENGINE", "ENGINE INSTRUMENTS"), ("lt_con", "CONSOLE", "CONSOLES"), ("lt_flood", "FLOOD", "RED FLOODS"))): knob(_id, 22 + 40 * (_k % 2), 32 + 44 * (_k // 2), _n + ": lighting", 0, 9, "bar", None, None); text(22 + 40 * (_k % 2), 17 + 44 * (_k // 2), _s2, 2.0)
toggle("lt_warn", 42, 100, "WARNING LIGHTS: BRIGHT or DIM", ["DIM", "BRT"], 1, side=True, size=2.0, gap=9)
side(1, "out", "blankr2", 590, 94, "Cover plate", base=(44, 45, 47))

# --- on the sills and walls -----------------------------------------------------------------------------------------------------------------
WALL = .340
SCALE[0] = 1.15
panel("hookp", 74, 80, D(3.318, .604, -.334), 90, 24, name="Hook, anti-collision light", light="CONSOLE", base=CASE, thick=34)
button("hook", 22, 22, "ARRESTING HOOK: RELEASE lets it fall. It catches a cable at the end of a runway", 17, 17, None, None, "round", (196, 196, 190), latch=True); text(24, 42, "HOOK DOWN", 2.3); lamp("HOOK", 22, 60, 11, 11, "HOOK", RED_, "The hook is down", 3.6)
toggle("anti", 56, 20, "ANTI-COLLISION LIGHT: the red beacons on the back and the belly", ["ON", "OFF"], 1, size=2.1, gap=11); text(56, 39, "ANTI/COL LT", 1.9); button("xmtr_rst", 56, 60, "TRANSMITTER RESET: wakes the radar again after a fault", 10, 10, None, None, "round", (52, 58, 96)); text(56, 48, "XMTR RESET", 1.8)
_r = 36
panel("clockp", 2 * _r, 2 * _r, D(3.285, .600, .2665), 90, -24, name="Clock", light="INST", base=CASE, thick=16, shape=[(_r + _r * math.cos(t), _r + _r * math.sin(t)) for t in (j * math.tau / 32 for j in range(32))])
dial("clk_m", _r, _r, 31, "CLOCK (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84); item("needle", "clk_h", _r, _r, "Hour hand", r=31, length=.56, look="white", cal=((0, 0), (12, 360)), drive="clk_h")
panel("lim205", 78, 22, D(3.405, .520, -WALL), 90, 90, light="", base=BRASS, thick=1.2); cur()["ink"] = (26, 24, 20); text(39, 11, "205 KNOTS MAX SPEED\nFOR DRAG CHUTE", 2.7)
panel("speedp", 250, 30, D(3.740, .526, -WALL), 90, 90, light="", base=(34, 30, 34), thick=1.2)
for _k, _t in enumerate(("GEAR OPERATION 260", "T.O. FLAP 450 OR MACH 0.85", "LAND FLAP 240", "RAIN REMOVAL 296", "CANOPY OPEN 50", "DRAG CHUTE 205")): text(6 + 82 * (_k % 3), 14 + 10 * (_k // 3), _t, 2.3, None, 0, "lm")
text(125, 5, "MAX SPEED  KNOTS", 2.6)
panel("oilpl", 82, 30, D(3.345, .516, WALL), 90, -90, light="", base=BRASS, thick=1.2); cur()["ink"] = (26, 24, 20); text(41, 15, "OIL PRESSURE AT MILITARY POWER\nPRIOR TO BRAKE RELEASE:\n36 PSI", 2.3)
panel("canp", 92, 46, D(3.560, .470, WALL - .002), 90, -90, name="Canopy", light="CONSOLE", base=GREYP, thick=3)
item("lever", "canopy", 46, 24, "CANOPY lever: push it forward to unlock and open the canopy, pull it aft to shut and lock it", look="can104", pos=["OPEN", "CLOSED"], start=0, swing=(-32, 32), grab=(0, 74, 30))

# --- on the hood and beside the sight --------------------------------------------------------------------------------------------------------
panel("compp", 54, 40, on(-178, 175, -.010), 90 - math.degrees(LEAN), 8, name="Magnetic compass", light="INST", base=(24, 24, 25), thick=26); item("compass", "mag", 27, 20, "Magnetic compass: works without current", r=16)
panel("ellp", 58, 17, on(132, 156, -.006), 90 - math.degrees(LEAN), -8, name="Jamming pod lamps", light="", base=(24, 24, 25), thick=16)
for _k, (_id, _s2, _c2) in enumerate((("EL70", "EL70", RED_), ("ELFAIL", "FAIL", AMB), ("EL73", "EL73", AMB))): lamp(_id, 11 + 18 * _k, 8.5, 13, 11, _s2, _c2, "Jamming pod: " + _s2 + " (no pod is carried)", 3.4)
for _sd, _u in ((-1, -112), (1, 92)):
    panel("lmp%s" % "lr"[_sd > 0], 20, 40, on(_u, 190, .014), 90 - math.degrees(LEAN), 0, name="Radar lamps", light="", base=(30, 31, 32), thick=12)
    lamp("LOCK_%s" % "LR"[_sd > 0], 10, 11, 12, 12, "LOCK", RED_, "RADAR LOCKED ON: it follows a target", 3.4); lamp("RANGE_%s" % "LR"[_sd > 0], 10, 28, 12, 12, "IN RNG", AMB, "IN RANGE: near enough for the chosen weapon", 2.8)

# --- on the seat's starboard side ------------------------------------------------------------------------------------------------------------------
panel("seat_p", 66, 26, D(3.630, .162, .2000), 0, -90, name="Ejection seat", light="CONSOLE", base=(74, 78, 80), thick=4)
item("lever", "seat_arm", 33, 14, "EJECTION SEAT safety lever: ARMED before take-off", look="safety", pos=["SAFE", "ARMED"], start=0, swing=(-40, 40)); text(12, 6, "SAFE", 2.4); text(54, 6, "ARMED", 2.4)

# at night only the lettering glows; grey plates are not lit from within
for _p in PANELS:
    if sum(_p["base"]) > 270: _p["light"] = ""

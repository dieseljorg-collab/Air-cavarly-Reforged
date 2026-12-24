"""Every panel, switch, knob, lamp and dial of the UH-60L's cockpit, as data (see sheet.py).

The instrument panel and the lower console were measured off the 2015 Paris Air Show photograph
(project files uh60own/ref/pit): M(x, y) turns a point of that straightened picture, 1190 to the
metre, into the panel's millimetres, the same numbers tools/hawk/uh60_paint.py used. What the
switches are called and do follows the operator's manual, TM 1-1520-237-10. The overhead panel's
three columns and their order were read off video stills; the manual's own drawing of it could not be
had, so the spacing there is by eye, as are the radios at the back of the lower console.
"""
import math
import re
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text

LIGHTS = ["", "PILOT FLT", "NON FLT", "UPPER", "LOWER", "CPLT FLT"]

# --- the drawing frame of tools/hawk (uh60_hull.F): x aft from the nose, y up, s to starboard ------------
_P = math.radians(.65)


def D(x, y, s=0.0):
    a, b = 4.60 - x, y + .530
    return (s, a * math.cos(_P) - b * math.sin(_P), a * math.sin(_P) + b * math.cos(_P))


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------
PC, LEAN = D(1.03, .765), math.radians(9)
PW, PH = 1.42, .37
M = lambda px, py: ((px - 98) / 1.19, (py - 166) / 1.19)      # noqa: E731


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel (mm from its upper left corner), standing `lift` metres proud."""
    a, b = u / 1000 - PW / 2, PH / 2 - v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, px, py, w, h, name="", light="NON FLT", lift=.005, base=(43, 44, 46), **kw):
    """An instrument's own plate, its middle at the picture's (px, py). Millimetres inside run from the plate's middle."""
    u, v = M(px, py)
    panel(id, w, h, on_panel(u - w / 2, v - h / 2, lift), 81, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


def flight(sd, X, light):
    """One pilot's instruments. sd: "p" (right) or "c" (left). X: their places in the picture."""
    who = "Pilot's" if sd == "p" else "Copilot's"
    n = lambda s: f"{sd}_{s}"                                   # noqa: E731
    G = inst(n("asi"), *X["asi"], 80, 80, light=light)
    dial(n("asi"), *G(0, 0), 35, who + " airspeed", ((0, 0), (20, 15), (50, 75), (100, 145), (150, 215), (200, 282), (250, 340)), {50: "50", 100: "100", 150: "150", 200: "200", 250: "250"}, 10, 50, (),
         arcs=((193, 196, (200, 30, 24)),), drive="ias"); text(*G(0, -13), "KNOTS", 3.2)
    G = inst(n("vsi"), *X["vsi"], 136, 136, light=light)
    item("adi_ball", n("vsi"), *G(0, -4), who + " vertical situation indicator", r=46, ratio=1.9)
    for i, (s, w, col) in enumerate((("GA", 11, GRN), ("DH", 11, AMB), ("MB", 11, (1, 1, 1)))):
        lamp(n(s), *G(-54, -34 + i * 12), w, 7, s, col, {"GA": "GO-AROUND", "DH": "DECISION HEIGHT", "MB": "MARKER BEACON"}[s], 4)
    item("flag", n("att_flag"), *G(33, -47), "Attitude: no power, or the gyro still running up", w=17, h=8, legend="ATT", drive="att_flag")
    item("needle", n("cmd_roll"), *G(0, -4), "Roll command bar", r=44, length=.62, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="cmd_roll", up=9.6)
    item("needle", n("cmd_pitch"), *G(0, -4), "Pitch command bar", r=44, length=.62, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="cmd_pitch", up=9.0)
    knob(n("vsi_roll"), *G(-55, 55), "ROLL trim of the attitude indicator", .5, 6.5, "grey", ends=None); text(*G(-55, 44.5), "ROLL", 2.6)
    knob(n("vsi_pitch"), *G(55, 55), "PITCH trim of the attitude indicator", .5, 6.5, "grey", ends=None); text(*G(55, 44.5), "PITCH", 2.6)
    item("needle", n("slip"), *G(0, 57), "Slip", r=26, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.72, 0), drive="slip")
    cur()["boxes"].append((*G(0, 57), 48, 9))
    G = inst(n("stab"), *X["stab"], 60, 42, light=light)
    cur()["boxes"].append((*G(0, 0), 52, 35)); text(*G(-13, -9), "STAB\nPOS", 3.6); text(*G(-13, 11), "DEG", 3.2)
    cur()["dials"].append(dict(id=n("stab"), u=G(3, 6)[0], v=G(3, 6)[1], r=20, cal=((-10, 35), (0, 60), (40, 150)), labels={0: "0", 20: "20", 40: "40"}, minor=5, major=10, title=(), arcs=(), ring=None, bare=True))
    item("needle", n("stab"), *G(3, 6), who + " stabilator position (degrees down)", r=20, length=.78, look="small", cal=((-10, 35), (0, 60), (40, 150)), drive="stab")
    G = inst(n("mode"), *X["mode"], 78, 62, light=light)
    text(*G(0, -26.5), "MODE SEL", 2.8)
    for i, (k, s, w) in enumerate((("dplr", "DPLR", "Doppler navigation on the indicators"), ("vor", "VOR\nILS", "VOR / ILS on the indicators"), ("bcrs", "BACK\nCRS", "Back course"), ("fmh", "FM\nHOME", "FM homing"),
                                   ("turn", "TURN\nALTR", "Turn rate from the other gyro"), ("crshdg", "CRS HDG\nCPLT", "Course and heading from the other seat"), ("vgyro", "V GYRO\nALTR", "Attitude from the other gyro"), ("brg2", "BRG 2\nVOR", "Needle 2: ADF or VOR"))):
        button(n("m_" + k), *G(-27 + (i % 4) * 18, -11 + (i // 4) * 21), w, 15, 14, s, n("M_" + k), latch=True, col=(40, 41, 42), glow=(.75, 1, .8))
    G = inst(n("hsi"), *X["hsi"], 128, 128, light=light)
    item("hsi_card", n("hsi"), *G(0, -3), who + " horizontal situation indicator", r=45)
    item("needle", n("hdg_bug"), *G(0, -3), "Heading bug", r=45, length=1, look="bug", cal=((0, 0), (360, 360)), drive=n("hdg_bug"))
    item("needle", n("course"), *G(0, -3), "Course pointer", r=45, length=1, look="course", cal=((0, 0), (360, 360)), drive=n("course"))
    item("needle", n("brg1"), *G(0, -3), "Needle 1: bearing to the base", r=44, length=.98, look="tick", cal=((0, 0), (360, 360)), drive="brg1")
    digits(n("dme"), *G(-46, -55), (2, 1, 0), "dme10", 4.2, 6.4, (1, .45, .12), "Distance to the base (tenths of a km)"); text(*G(-46, -47.5), "KM", 2.4)
    item("flag", n("hsi_flag"), *G(30, -50), "Compass: no power, or still aligning", w=17, h=8, legend="HDG", drive="hsi_flag")
    knob(n("hdg_set"), *G(-51, 51), "HDG: turns the heading bug", 0, 7, "grey", ends=None); text(*G(-51, 40.5), "HDG", 2.6)
    knob(n("crs_set"), *G(51, 51), "CRS: turns the course pointer", 0, 7, "grey", ends=None); text(*G(51, 40.5), "CRS", 2.6)
    G = inst(n("ralt"), *X["ralt"], 84, 84, light=light)
    dial(n("ralt"), *G(0, 0), 36, who + " radar altimeter", ((0, 0), (200, 180), (1500, 310)), {0: "0", 50: "5", 100: "10", 150: "15", 200: "2", 500: "5", 1000: "10", 1500: "15"}, 0, 0, ("ABS ALT", "FT"), drive="ralt")
    digits(n("raltd"), *G(0, -12), (3, 2, 1, 0), "ralt_dig", 4.4, 6.6, (.45, .9, 1), who + " radar altitude, feet")
    lamp(n("LO"), *G(-35, -35), 9, 7, "LO", (1, .6, .1), "BELOW THE LOW ALTITUDE SET", 4); lamp(n("HI"), *G(35, -35), 9, 7, "HI", (1, .6, .1), "ABOVE THE HIGH ALTITUDE SET", 4)
    rotary(n("lo_set"), *G(-34, 34), "LO SET: warns below this height. OFF switches the radar altimeter off", ["OFF", "50", "100", "200"], 2, -120, 45, 5.5, "black", hide=True); text(*G(-34, 25), "LO SET", 2.1)
    rotary(n("hi_set"), *G(34, 34), "HI SET: warns above this height", ["500", "1000", "1500"], 2, -60, 45, 5.5, "black", hide=True); text(*G(34, 25), "HI SET", 2.1)
    G = inst(n("alt"), *X["alt"], 82, 82, light=light)
    dial(n("alt"), *G(0, 0), 37, who + " altimeter", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
    window(n("altn"), *G(-7, -11), (4, 3, 2), "alt", 5, 7); text(*G(11, -11), "00", 5); text(*G(0, -21), "ALT", 3)
    window(n("baro"), *G(0, 19), (3, 2, 1, 0), "baro", 3.4, 5)
    knob(n("baro_set"), *G(-33, 33), "Altimeter setting", .5, 5.5, "black", ends=None)
    G = inst(n("vvi"), *X["vvi"], 78, 78, light=light)
    dial(n("vvi"), *G(0, 0), 35, who + " vertical speed", ((-6, 92), (-4, 135), (-2, 190), (-1, 228), (0, 270), (1, 312), (2, 350), (4, 405), (6, 448)), {-4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, 0, 0, ("VERTICAL SPEED", "1000 FPM"), drive="vvi")
    G = inst(n("pdu"), *X["pdu"], 74, 118, light=light, lift=.009)
    rpm = ((0, 0), (30, .06), (70, .17), (90, .28), (110, .84), (130, 1)); rb = ((0, 90, RED_), (90, 95, AMB), (95, 101.9, GRN), (102, 107, AMB), (107, 200, RED_))
    text(*G(-15, -53), "% RPM", 3.2); text(*G(21, -53), "% TRQ", 3.2); line(G(5, -56), G(5, 52))
    for i, (k, s) in enumerate((("np1", "1"), ("nr", "R"), ("np2", "2"))):
        tape(n(k), *G(-25 + i * 10, -4), 6, 78, rpm, rb, {"1": "Engine 1 power turbine speed", "R": "Rotor speed", "2": "Engine 2 power turbine speed"}[s] + ", per cent", k, 34, 95); text(*G(-25 + i * 10, 39.5), s, 3)
    for x, f in ((130, 1), (120, .92), (110, .84), (105, .70), (100, .56), (95, .42), (90, .28), (70, .17), (30, .06), (0, 0)):
        text(*G(-33, -4 + 39 - 78 * f), str(x), 2.0)
    tq = ((0, 0), (150, 1)); tb = ((0, 100, GRN), (100, 110, AMB), (110, 200, RED_))
    for i in (0, 1):
        tape(n(f"tq{i + 1}"), *G(15 + i * 11, -4), 6, 78, tq, tb, f"Engine {i + 1} torque, per cent", f"tq{i + 1}", 30); text(*G(15 + i * 11, 39.5), str(i + 1), 3)
    for x in range(0, 151, 25):
        text(*G(33.5, -4 + 39 - 78 * x / 150), str(x), 1.9)
    button(n("pdu_test"), *G(-15, 49), "TEST: lights every segment of this display", 7, 7, None, None, "round", (70, 72, 74)); text(*G(-3, 49), "TEST", 2.4)
    knob(n("pdu_dim"), *G(22, 50), "Brightness of this display", .8, 4.5, "black", ends=None)
    G = inst(n("clock"), *X["clock"], 52, 52, light=light)
    digits(n("hh"), *G(-9.5, -7), (1, 0), "clock_h", 5.6, 9, (.8, .85, .8), who + " clock: hours"); digits(n("mm"), *G(9.5, -7), (1, 0), "clock_m", 5.6, 9, (.8, .85, .8), who + " clock: minutes"); text(*G(0, -7), ":", 5)
    for i, s in enumerate(("SEL", "CTL")):
        button(n("ck_" + s.lower()), *G(-11 + 22 * i, 12), f"Clock {s}", 6, 6, None, None, "round", (120, 34, 30)); text(*G(-11 + 22 * i, 19.5), s, 2.2)
    text(*G(0, -20), "CLOCK", 2.4)
    # master warning panel, tucked up under the hood
    u, v = M(*X["warn"])
    panel(n("warn"), 132, 24, on_panel(u - 66, v - 12, .085), 74, light="", base=(22, 22, 23), thick=22)
    lamp(n("ENG1_OUT"), 14, 12, 23, 15, "#1 ENG\nOUT", (1, .10, .06), "#1 ENGINE OUT", 4.4)
    lamp(n("ENG2_OUT"), 40, 12, 23, 15, "#2 ENG\nOUT", (1, .10, .06), "#2 ENGINE OUT", 4.4)
    lamp(n("FIRE"), 66, 12, 23, 15, "FIRE", (1, .10, .06), "FIRE", 6)
    button(n("mc"), 92, 12, "MASTER CAUTION: press to reset", 23, 15, "MASTER\nCAUTION\nPRESS TO RESET", n("MC"), col=(20, 20, 20), glow=(1, .62, .08))
    lamp(n("LOW_RPM"), 118, 12, 23, 15, "LOW\nROTOR\nRPM", (1, .10, .06), "LOW ROTOR RPM", 3.8)


flight("c", dict(asi=(180, 272), vsi=(318, 297), stab=(158, 362), mode=(158, 450), hsi=(303, 465), ralt=(456, 265), alt=(446, 366), vvi=(441, 467), pdu=(556, 306), clock=(562, 440), warn=(286, 178)), "CPLT FLT")
flight("p", dict(asi=(1450, 252), vsi=(1590, 290), stab=(1444, 326), mode=(1462, 462), hsi=(1597, 456), ralt=(1722, 262), alt=(1724, 363), vvi=(1720, 463), pdu=(1348, 306), clock=(1346, 440), warn=(1600, 178)), "PILOT FLT")

G = inst("cis", 1462, 392, 78, 34, light="PILOT FLT")
text(*G(0, -13), "CIS MODE SEL", 2.6)
for _i, (_k, _w) in enumerate((("HDG", "Command bars hold the heading bug"), ("NAV", "Command bars lead to the base"), ("ALT", "Command bars hold this altitude"))):
    button("cis_" + _k.lower(), *G(-22 + _i * 22, 3), _w, 18, 15, _k + "\nON", "CIS_" + _k, latch=True, col=(40, 41, 42), glow=(.75, 1, .8))

# caution / advisory panel: four columns of capsules, amber above and green below, as the manual lists them
CAPSULES = """
#1 FUEL/LOW|#1 GEN|#2 GEN|#2 FUEL/LOW
#1 FUEL/PRESS|#1 GEN/BRG|#2 GEN/BRG|#2 FUEL/PRESS
#1 ENGINE/OIL PRESS|#1 CONV|#2 CONV|#2 ENGINE/OIL PRESS
#1 ENGINE/OIL TEMP|AC ESS/BUS OFF|DC ESS/BUS OFF|#2 ENGINE/OIL TEMP
CHIP/#1 ENGINE|BATT LOW/CHARGE|BATTERY/FAULT|CHIP/#2 ENGINE
#1 FUEL FLTR/BYPASS|GUST/LOCK|PITCH/BIAS FAIL|#2 FUEL FLTR/BYPASS
#1 ENGINE/STARTER|#1 OIL FLTR/BYPASS|#2 OIL FLTR/BYPASS|#2 ENGINE/STARTER
#1 PRI SERVO/PRESS|#1 HYD/PUMP|#2 HYD/PUMP|#2 PRI SERVO/PRESS
TAIL ROTOR/QUADRANT|IRCM/INOP|AUX/FUEL|#1 TAIL RTR/SERVO
MAIN XMSN/OIL TEMP|INT XMSN/OIL TEMP|TAIL XMSN/OIL TEMP|APU OIL/TEMP HI
BOOST/SERVO OFF|STABILATOR|SAS OFF|TRIM/FAIL
LFT PITOT/HEAT|FLT PATH/STAB|IFF|RT PITOT/HEAT
CHIP INPUT/MDL LH|CHIP INT/XMSN|CHIP TAIL/XMSN|CHIP INPUT/MDL RH
CHIP ACCESS/MDL LH|CHIP MAIN/MDL SUMP|APU/FAIL|CHIP ACCESS/MDL RH
MR DE-ICE/FAIL|MR DE-ICE/FAULT|TR DE-ICE/FAIL|ICE/DETECTED
MAIN XMSN/OIL PRESS|#1 RSVR/LOW|#2 RSVR/LOW|BACK-UP/RSVR LOW
#1 ENG/ANTI-ICE ON|#1 ENG INLET/ANTI-ICE ON|#2 ENG INLET/ANTI-ICE ON|#2 ENG/ANTI-ICE ON
APU ON|APU GEN/ON|PRIME BOOST/PUMP ON|BACK-UP/PUMP ON
APU ACCUM/LOW|SEARCH LT/ON|LDG LT/ON|#2 TAIL RTR/SERVO ON
CARGO/HOOK OPEN|HOOK/ARMED|PARKING/BRAKE ON|EXT PWR/CONNECTED
"""
G = inst("caution", 720, 330, 128, 212, "Caution / advisory panel", base=(34, 35, 36))
for _r, _row in enumerate(CAPSULES.strip().split("\n")):
    for _c, _s in enumerate(_row.split("|")):
        lamp("C_" + re.sub(r"\W+", "_", _s.replace("#", "")), *G(-45.6 + _c * 30.4, -100 + _r * 9.7), 28.8, 8.4, _s.replace("/", "\n"), GRN if _r >= 16 else AMB, None, 3.7)
toggle("ca_test", *G(-45, 98), "Caution panel: hold left for TEST, right for BRT / DIM", ["TEST", "", "BRT/DIM"], 1, spring=(0, 2), side=True, size=2.4, gap=9)

G = inst("ircm", 715, 482, 128, 34)
text(*G(0, -13), "AUX CAUTION  /  IRCM", 2.4)
toggle("ircm", *G(0, 2), "Infrared jammer (ALQ-144): makes heat seekers miss more often", ["ON", "OFF"], 1, size=2.4)
lamp("ircm_on", *G(-40, 2), 24, 11, "IRCM\nON", GRN, "IRCM ON", 4); lamp("ircm_warm", *G(40, 2), 24, 11, "IRCM\nWARM UP", AMB, "IRCM WARMING UP", 4)

# central display unit: fuel, transmission, engine oil, turbine temperature, gas generator speed
G = inst("cdu", 955, 262, 208, 118, "Central display unit", lift=.009)
for _s, _x, _w in (("FUEL", -87, 30), ("XMSN", -53, 34), ("ENG OIL", -4, 60), ("TGT", 46, 30), ("Ng", 81, 30)):
    text(*G(_x, -55), _s, 3.4)
for _x in (-71, -35, 28, 64):
    line(G(_x, -58), G(_x, 24))
for _id, _x, _cal, _b, _nm, _lab in (
        ("fuel1", -93, ((0, 0), (1500, 1)), ((0, 172, AMB), (172, 1500, GRN)), "No. 1 fuel tank, pounds", "1"), ("fuel2", -81, ((0, 0), (1500, 1)), ((0, 172, AMB), (172, 1500, GRN)), "No. 2 fuel tank, pounds", "2"),
        ("xm_t", -59, ((-50, 0), (170, 1)), ((-50, 105, GRN), (105, 120, AMB), (120, 200, RED_)), "Transmission oil temperature, C", "T"), ("xm_p", -46, ((0, 0), (190, 1)), ((0, 20, RED_), (20, 30, AMB), (30, 65, GRN), (65, 130, AMB), (130, 200, RED_)), "Transmission oil pressure, psi", "P"),
        ("ot1", -27, ((-50, 0), (170, 1)), ((-50, 135, GRN), (135, 150, AMB), (150, 200, RED_)), "Engine 1 oil temperature, C", "1T"), ("ot2", -16, ((-50, 0), (170, 1)), ((-50, 135, GRN), (135, 150, AMB), (150, 200, RED_)), "Engine 2 oil temperature, C", "2T"),
        ("op1", 6, ((0, 0), (150, 1)), ((0, 22, RED_), (22, 100, GRN), (100, 120, AMB), (120, 200, RED_)), "Engine 1 oil pressure, psi", "1P"), ("op2", 17, ((0, 0), (150, 1)), ((0, 22, RED_), (22, 100, GRN), (100, 120, AMB), (120, 200, RED_)), "Engine 2 oil pressure, psi", "2P"),
        ("tgt1", 40, ((0, 0), (600, .30), (950, 1)), ((0, 775, GRN), (775, 850, AMB), (850, 2000, RED_)), "Engine 1 turbine gas temperature, C", "1"), ("tgt2", 52, ((0, 0), (600, .30), (950, 1)), ((0, 775, GRN), (775, 850, AMB), (850, 2000, RED_)), "Engine 2 turbine gas temperature, C", "2"),
        ("ng1", 75, ((0, 0), (60, .30), (110, 1)), ((0, 99, GRN), (99, 102, AMB), (102, 200, RED_)), "Engine 1 gas generator speed, per cent", "1"), ("ng2", 87, ((0, 0), (60, .30), (110, 1)), ((0, 99, GRN), (99, 102, AMB), (102, 200, RED_)), "Engine 2 gas generator speed, per cent", "2")):
    tape(_id, *G(_x, -15), 5.4, 66, _cal, _b, _nm, None, 26, {"xm_p": 30, "op1": 22, "op2": 22, "fuel1": 172, "fuel2": 172}.get(_id)); text(*G(_x, 21.8), _lab, 2.4)
for _x, _lo, _hi in ((-87, 0, 15), (46, 0, 9), (81, 0, 11)):
    text(*G(_x, -50), {15: "LB x100", 9: "C x100", 11: "% x10"}[_hi], 1.9)
digits("fuelq", *G(-82, 38), (3, 2, 1, 0), "fuel_total", 5.6, 8.6, GRN, "Total fuel, pounds"); text(*G(-82, 48.5), "TOTAL FUEL", 2.4)
digits("tgtd1", *G(35, 38), (2, 1, 0), "tgt1_dig", 4.6, 7.4, GRN, "Engine 1 TGT"); digits("tgtd2", *G(56, 38), (2, 1, 0), "tgt2_dig", 4.6, 7.4, GRN, "Engine 2 TGT"); text(*G(45, 48.5), "1  TGT  2", 2.4)
digits("ngd1", *G(75, 38), (2, 1, 0), "ng1_dig", 3.9, 7.4, GRN, "Engine 1 Ng"); digits("ngd2", *G(92, 38), (2, 1, 0), "ng2_dig", 3.9, 7.4, GRN, "Engine 2 Ng"); text(*G(83, 48.5), "1  Ng  2", 2.4)
line(G(-60, 27), G(24, 27), G(24, 54), G(-60, 54), G(-60, 27))
button("cdu_test", *G(-49, 38), "LAMP TEST: lights every segment", 8, 8, None, None, "round", (190, 190, 180)); text(*G(-49, 49), "LAMP TEST", 2.2)
knob("cdu_dim", *G(-26, 38), "Brightness of the centre display", .85, 5, "black", ends=None); text(*G(-26, 49), "DIM", 2.2)
toggle("cdu_dig", *G(-5, 38), "DIGITS: the numbers under the columns", ["ON", "OFF"], 0, size=2.0, gap=8); text(*G(-5, 50.5), "DIGITS", 1.8)
rotary("cdu_chan", *G(14, 38), "Which signal computer drives the display", ["1", "2"], 0, -45, 90, 5, "black", size=2.2); text(*G(14, 49), "CHAN", 2.2)

G = inst("scope", 880, 391, 88, 88)
screen("storm", *G(0, 0), 66, 66, "Weather and heading scope", (.5, 0, 1, .5), True)
button("storm_btn", *G(36, -36), "Scope range", 5, 5, None, None, "round", (190, 190, 180)); text(*G(-34, -38), "WX", 3)
G = inst("rwr", 880, 499, 88, 88)
screen("rwr", *G(0, 0), 68, 68, "Radar warning scope (APR-39)", (0, 0, .5, .5), True)
knob("rwr_int", *G(-36, 36), "Radar warning brightness", .8, 4.5, "black", ends=None); toggle("rwr_pwr", *G(36, 34), "Radar warning receiver", ["ON", ""], 1, size=2.2, gap=8)

G = inst("auxfuel", 1011, 404, 112, 80)
text(*G(0, -35), "AUX FUEL MANAGEMENT      QTY LBS", 2.4)
for _i, _s in enumerate(("OUTBD L", "INBD L", "INBD R", "OUTBD R")):
    digits(f"aux{_i}", *G(-40 + _i * 26.6, -21), (2, 1, 0), "aux_zero", 4.4, 7, GRN, "External tank: none fitted"); text(*G(-40 + _i * 26.6, -12), _s, 2.0)
line(G(-52, -6), G(52, -6))
for _id, _x, _nm, _p in (("aux_xfer", -40, "External tanks: transfer mode", ["AUTO", "OFF", "MAN"]), ("aux_man", -13, "Manual transfer", ["LEFT", "BOTH", "RIGHT"]), ("aux_from", 14, "Transfer from", ["INBD", "OUTBD"]), ("aux_press", 40, "Tank pressure", ["ALL", "OFF"])):
    toggle(_id, *G(_x, 15), _nm, _p, 1, size=2.1, gap=9)
text(*G(0, 34), "XFER MODE     MAN XFER     XFER FROM     PRESS", 2.1)

G = inst("ign", 1040, 505, 84, 44)
item("rotary", "ign_key", *G(-20, -2), "ENGINE IGNITION key", pos=["OFF", "ON"], start=0, degs=[0, 60], r=11, look="black", z=0)
text(*G(-20, 17), "ENGINE IGNITION", 2.6); text(*G(-20, -17), "OFF", 2.4); text(*G(-3, -10), "ON", 2.4)
rotary("compass_sl", *G(24, -2), "Compass: SLAVED or FREE", ["SLAVED", "FREE"], 0, -35, 70, 6, "black", size=2.0)

G = inst("dice_test", 1190, 224, 122, 50)
text(*G(0, -21), "BLADE DE-ICE TEST", 2.5)
rotary("dice_test", *G(-28, 3), "BLADE DE-ICE TEST", ["NORM", "SYNC 1", "SYNC 2", "OAT", "EOT"], 0, -120, 45, 7, "pointer", size=2.1)
lamp("DI_MAIN", *G(24, -3), 20, 12, "PWR\nMAIN RTR", AMB, "DE-ICE POWER TO THE MAIN ROTOR", 3.4); lamp("DI_TAIL", *G(48, -3), 20, 12, "PWR\nTAIL RTR", AMB, "DE-ICE POWER TO THE TAIL ROTOR", 3.4); text(*G(36, 14), "PRESS TO TEST", 2.1)
G = inst("dice", 1190, 288, 122, 52)
text(*G(0, -22), "BLADE DE-ICE", 2.5)
toggle("dice_pwr", *G(-44, 3), "Blade de-ice POWER", ["TEST", "OFF", "ON"], 1, size=2.2)
lamp("DI_TEST", *G(-14, 0), 18, 12, "TEST IN\nPROGRESS", GRN, "BLADE DE-ICE TEST IN PROGRESS", 3)
rotary("dice_mode", *G(29, 5), "Blade de-ice MODE", ["AUTO", "T", "L", "M"], 0, -60, 40, 8, "pointer", size=2.3)
G = inst("ice", 1190, 357, 122, 58)
dial("ice_rate", *G(0, 1), 24, "Ice rate (liquid water, g/m3)", ((0, -110), (2, 110)), {0: "0", .5: ".5", 1: "1", 1.5: "1.5", 2: "2"}, .25, .5, ("LWC",), arcs=((0, .25, (60, 160, 60)), (.25, 1, (210, 180, 50)), (1, 2, (190, 50, 40))), drive="ice")
button("ice_test", *G(-45, 0), "Ice rate meter: PRESS TO TEST", 12, 12, "PRESS\nTO TEST", None, col=(190, 188, 178)); text(*G(43, 0), "ICE\nRATE", 2.6)
G = inst("misc_t", 1190, 409, 122, 26)
toggle("nvg_lt", *G(-20, 0), "NVG lighting: cockpit lights turn dim green", ["ON", "OFF"], 1, side=True, size=2.2, gap=8); text(*G(-47, 0), "NVG LT", 2.4); toggle("chip_t", *G(40, 0), "Chip detector", ["ON", "OFF"], 0, side=True, size=2.2, gap=8); text(*G(14, 0), "CHIP", 2.4)
G = inst("navsel", 1190, 448, 122, 34)
text(*G(0, 13), "NAV SELECT", 2.4)
for _i, (_s, _w) in enumerate((("DPLR", "Needle 1 follows the Doppler: the base"), ("LZ", "Needle 1 points at the landing zone"), ("VOR", "Needle 1 follows a radio beacon"))):
    button(f"nav_{_i}", *G(-26 + _i * 27, -2), _w, 18, 15, _s, f"NAV_{_i}", latch=True, col=(40, 41, 42), glow=(.75, 1, .8))
panel("card", 124, 62, on_panel(*[a - b for a, b in zip(M(1198, 521), (62, 31))], .002), 81, light="", base=(198, 190, 160), thick=2)
text(62, 7, "TORQUE AVAILABLE / HOVER", 3.4, "dark")
for _r in range(6):
    line((8, 13 + _r * 8), (116, 13 + _r * 8), w=.25)
    text(20, 17.4 + _r * 8, f"{_r * 2000:d} FT", 2.6, "dark"); text(50, 17.4 + _r * 8, f"{128 - _r * 9} %", 2.6, "dark"); text(78, 17.4 + _r * 8, f"{118 - _r * 8} %", 2.6, "dark"); text(104, 17.4 + _r * 8, f"{109 - _r * 8} %", 2.6, "dark")

# --- LOWER CONSOLE ---------------------------------------------------------------------------------------
P0, P1, P2 = (1.055, .600), (1.33, .475), (1.988, .445)
HEAD = math.hypot(P1[0] - P0[0], P1[1] - P0[1]) * 1000
CX = {"l": -.235, "m": -.0765, "r": .082}
CW = 153


def con(id, col, v0, h, name="", light="LOWER", w=CW, base=(43, 44, 46), lift=.003, u=0.0, **kw):
    """A box in the lower console: col l, m, r; v0 = millimetres back from the panel along the top."""
    a, b, v = (P0, P1, v0) if v0 < HEAD - 1 else (P1, P2, v0 - HEAD)
    run = math.hypot(b[0] - a[0], b[1] - a[1]) * 1000
    q = lambda d: D(a[0] + (b[0] - a[0]) * d / run, a[1] + (b[1] - a[1]) * d / run)      # noqa: E731
    pl = plane(q(v), q(v + h))
    t = math.radians(pl["tilt"])
    at = (CX[col] + u / 1000, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t))
    return panel(id, w, h, at, pl["tilt"], name=name, light=light, base=base, thick=lift * 1000, **kw)


con("map", "l", 6, 138)
screen("map", 76, 58, 112, 78, "Moving map display", (0, .5, .5, .875))
for _i, _s in enumerate(("MAP", "FPLN", "ZOOM-", "ZOOM+", "BRT")):
    button(f"map_{_i}", 24 + _i * 26, 119, f"Map display: {_s}", 20, 13, _s, None, col=(44, 45, 46))
con("fms", "m", 6, 146)
screen("fms", 76, 38, 104, 46, "Navigation computer display", (.5, .5, 1, .75))
for _i in range(5):
    for _s in (0, 1):
        button(f"lsk_{'lr'[_s]}{_i}", 12 + _s * 129, 18 + _i * 10, "Line key", 10, 6.5, None, col=(52, 53, 54))
for _r, _row in enumerate(("FLY,POS,WPT,NAV,TST,ENT", "1,2,3,A,B,C", "4,5,6,D,E,F", "7,8,9,G,H,CLR")):
    for _c, _s in enumerate(_row.split(",")):
        button(f"fk_{_s.lower()}", 19 + _c * 23, 78 + _r * 16, f"Navigation computer key {_s}", 18, 12, _s, None, col=(44, 45, 46))
con("vhf", "r", 6, 120)
screen("vhf", 52, 20, 78, 18, "VHF radio frequency", (.5, .75, 1, .8125)); text(76, 40, "VHF AM/FM", 2.6)
for _i, (_id, _nm) in enumerate((("vhf_1", "VHF: tens of MHz"), ("vhf_2", "VHF: MHz"), ("vhf_3", "VHF: 100 kHz"), ("vhf_4", "VHF: 25 kHz"))):
    rotary(_id, 22 + _i * 36, 62, _nm, [str(q) for q in range(10 if _i < 3 else 4)], (2, 6, 5, 0)[_i], -150, 33, 9, "black", hide=True)
rotary("vhf_mode", 40, 98, "VHF radio", ["OFF", "TR", "DF"], 0, -45, 45, 9, "pointer", size=2.6); knob("vhf_vol", 112, 98, "VHF volume", .7, 8, "grey", "VOL", None)
con("jett", "l", 152, 142)
cur()["stripes"].extend(((28, 26, 34, 40), (124, 26, 34, 40)))
text(76, 8, "STORES JETTISON", 2.8)
toggle("jett_sel", 28, 28, "JETT: drops what the selector shows", ["JETT", "OFF"], 1, spring=(0,), tip="guard", hide=True); text(28, 49, "JETT", 2.8)
toggle("jett_all", 124, 28, "EMER JETT ALL: drops every external store", ["JETT", "OFF"], 1, spring=(0,), tip="guard", hide=True); text(124, 49, "EMER ALL", 2.8)
rotary("jett_rot", 76, 32, "What JETT drops", ["OFF", "INBD", "OUTBD", "ALL"], 0, -90, 60, 9, "pointer", size=2.4)
line((8, 56), (144, 56), w=.6)
text(76, 63, "MISC SW", 2.8)
button("twheel", 26, 82, "TAIL WHEEL lock", 26, 16, "TAIL\nWHEEL\nLOCK", "TWHEEL", latch=True, col=(40, 41, 42), glow=(.4, 1, .5))
button("fuel_ind", 62, 82, "FUEL IND TEST: hold", 13, 13, None, None, "round", (60, 60, 60)); text(62, 95, "FUEL IND TEST", 2.2)
button("gyro_er", 94, 82, "GYRO ERECT: hold, stands the attitude gyros up at once", 13, 13, None, None, "round", (60, 60, 60)); text(94, 95, "GYRO ERECT", 2.2)
toggle("tail_servo", 129, 82, "TAIL SERVO: normal or backup", ["NORMAL", "BACKUP"], 0, size=2.4)
toggle("trim_beeper", 30, 122, "Cockpit voice alert", ["ON", "OFF"], 0, side=True, size=2.2); text(30, 111, "VOICE", 2.2)
knob("cv_vol", 76, 122, "Warning tone volume", .6, 7, "black", ends=None); text(76, 135, "TONE", 2.4); knob("mk_vol", 122, 122, "Marker beacon volume", .4, 7, "black", ends=None); text(122, 135, "MKR", 2.4)
con("afcs", "m", 158, 136, light="NON FLT")
text(76, 6, "STABILATOR CONTROL", 2.8)
toggle("stab_slew", 30, 26, "STABILATOR MAN SLEW: hold UP or DN", ["UP", "OFF", "DN"], 1, spring=(0, 2), size=2.4); text(30, 12, "MAN SLEW", 2.2)
button("stab_test", 74, 26, "STABILATOR TEST: hold", 9, 9, None, None, "round", (170, 30, 24)); text(74, 37, "TEST", 2.4)
button("stab_auto", 118, 26, "STABILATOR AUTO CONTROL: press to reset", 34, 17, "AUTO\nCONTROL\nON", "STAB_AUTO", col=(40, 41, 42), glow=(.4, 1, .5)); text(118, 13, "RESET", 2.2)
line((8, 45), (144, 45), w=.6); text(76, 51, "AUTO FLIGHT CONTROL", 2.8)
for _i, (_id, _s, _w) in enumerate((("sas1", "SAS 1\nON", "Stability augmentation 1"), ("sas2", "SAS 2\nON", "Stability augmentation 2"), ("trim", "TRIM\nON", "Stick and pedal trim"), ("fps", "FPS\nON", "Flight path stabilisation: holds attitude and heading"))):
    button(_id, 22 + _i * 36, 69, _w, 28, 17, _s, _id.upper(), latch=True, col=(40, 41, 42), glow=(.4, 1, .5))
button("boost", 22, 104, "BOOST: hydraulic help on the collective and pedals", 28, 17, "BOOST\nON", "BOOST", latch=True, col=(40, 41, 42), glow=(.4, 1, .5))
button("por1", 76, 104, "POWER ON RESET 1: clears a false failure", 24, 17, "POWER\nON\nRESET", None, col=(40, 41, 42)); button("por2", 112, 104, "POWER ON RESET 2: clears a false failure", 24, 17, "POWER\nON\nRESET", None, col=(40, 41, 42))
text(94, 120, "SAS / FPS COMPUTER", 2.2)
con("fm1", "r", 132, 162)
screen("fm1", 76, 20, 100, 20, "FM radio frequency", (.5, .8125, 1, .875)); text(76, 37, "FM 1  SINCGARS", 2.6)
rotary("fm1_mode", 30, 62, "FM radio function", ["OFF", "TEST", "SQ ON", "SQ OFF", "RXMT"], 0, -100, 40, 9, "pointer", size=2.1)
rotary("fm1_pre", 30, 104, "FM radio channel", ["MAN", "1", "2", "3", "4", "5", "6", "CUE"], 1, -150, 42, 9, "pointer", size=2.3); knob("fm1_vol", 30, 142, "FM volume", .7, 7, "grey", ends=None); text(30, 153, "VOL", 2.4)
for _r, _row in enumerate(("1,2,3", "4,5,6", "7,8,9", "CLR,0,STO")):
    for _c, _s in enumerate(_row.split(",")):
        button(f"fm_{_s.lower()}", 82 + _c * 24, 58 + _r * 21, f"FM radio key {_s}", 18, 14, _s, None, col=(150, 150, 140))
# the flat run
con("fboost", "l", 312, 116, base=(56, 60, 46), lift=.034)
text(76, 9, "FUEL BOOST PUMP CONTROL", 3)
for _i, _x in enumerate((44, 108)):
    toggle(f"fboost{_i + 1}", _x, 46, f"FUEL BOOST PUMP NO. {_i + 1}", ["ON", "OFF"], 1, size=2.8); text(_x, 27, f"NO. {_i + 1}", 3)
    lamp(f"FB{_i + 1}", _x, 84, 26, 13, "PUMP\nON", GRN, f"FUEL BOOST PUMP {_i + 1} ON", 4)
con("pbrake", "m", 312, 96)
cur()["boxes"].append((62, 48, 100, 80)); text(62, 22, "PARKING BRAKE\nTOE BRAKES, THEN PULL", 3.2); text(62, 60, "NON-SECURE RADIOS WILL NOT\nBE KEYED WHEN USING ANY\nSECURE RADIO OR INTERCOM", 2.6)
item("pull", "pbrake", 130, 50, "PARKING BRAKE: pull to set", look="tee", across=True, travel=.035, start=1, pos=["OFF", "SET"])
con("ics_p", "r", 312, 116)
text(76, 8, "COMM CONT  (PILOT)", 2.6)
for _i, _s in enumerate(("1", "2", "3", "4", "5", "AUX", "NAV")):
    toggle(f"ics_{_s.lower()}", 14 + _i * 20.6, 30, f"Listen to receiver {_s}", ["ON", "OFF"], 0 if _i < 3 else 1, size=2.1, gap=9)
    text(14 + _i * 20.6, 17, _s, 2.4)
rotary("ics_sel", 38, 80, "Transmitter selector", ["ICS", "1", "2", "3", "4", "5"], 1, -110, 40, 11, "pointer", size=2.6); knob("ics_vol", 98, 80, "Intercom volume", .7, 8, "grey", ends=None); text(98, 95, "VOL", 2.4); toggle("hotmike", 132, 78, "HOT MIKE", ["ON", "OFF"], 1, size=2.2)
con("cm", "m", 412, 132)
text(76, 8, "DISPENSER CONTROL  M-130", 2.8)
digits("flare_n", 34, 30, (1, 0), "flares_left", 6, 9, (1, .55, .12), "Flares left"); text(34, 42, "FLARE", 2.4)
digits("chaff_n", 74, 30, (1, 0), "chaff_left", 6, 9, (1, .55, .12), "Chaff left"); text(74, 42, "CHAFF", 2.4)
lamp("cm_arm", 122, 30, 26, 14, "ARM", AMB, "DISPENSER ARMED", 5)
toggle("cm_arm_sw", 34, 74, "Dispenser ARM: SAFE stops flares by hand and on their own", ["ARM", "SAFE"], 1, size=2.6)
rotary("cm_prog", 78, 76, "Flares by hand, or on their own when the warner sees a missile", ["MAN", "PGRM"], 1, -40, 80, 9, "pointer", size=2.5)
button("cm_fire", 122, 76, "FLARE: throws out flares", 15, 15, None, None, "round", (170, 30, 24)); text(122, 90, "FLARE", 2.4)
toggle("cm_rip", 34, 112, "RIPPLE FIRE", ["OFF", "ON"], 0, side=True, size=2.2); text(34, 101, "RIPPLE", 2.2)
con("ics_c", "l", 434, 116)
text(76, 8, "COMM CONT  (COPILOT)", 2.6)
for _i, _s in enumerate(("1", "2", "3", "4", "5", "AUX", "NAV")):
    toggle(f"icc_{_s.lower()}", 14 + _i * 20.6, 30, f"Copilot listens to receiver {_s}", ["ON", "OFF"], 0 if _i < 3 else 1, size=2.1, gap=9)
    text(14 + _i * 20.6, 17, _s, 2.4)
rotary("icc_sel", 38, 80, "Copilot's transmitter selector", ["ICS", "1", "2", "3", "4", "5"], 1, -110, 40, 11, "pointer", size=2.6); knob("icc_vol", 98, 80, "Copilot's intercom volume", .7, 8, "grey", ends=None); text(98, 95, "VOL", 2.4)
con("xpdr", "r", 434, 150)
text(76, 8, "TRANSPONDER  APX-100", 2.8)
rotary("iff_master", 34, 40, "Transponder MASTER", ["OFF", "STBY", "NORM", "EMER"], 0, -90, 50, 10, "pointer", size=2.4)
for _i, _s in enumerate(("M-1", "M-2", "M-3/A", "M-C")):
    toggle(f"iff_m{_i}", 72 + _i * 21, 40, f"Transponder mode {_s}", ["TEST", "ON", "OUT"], 1, size=2.0, gap=9); text(72 + _i * 21, 24, _s, 2.2)
drum("iff_1", 34, 92, 2, "Mode 1 code", None, 7, 10, True, "00", "01234567"); drum("iff_3", 100, 92, 4, "Mode 3/A code", None, 7, 10, True, "1200", "01234567"); text(34, 107, "MODE 1", 2.4); text(100, 107, "MODE 3/A", 2.4)
toggle("iff_4", 34, 130, "MODE 4", ["ON", "OUT"], 1, side=True, size=2.2); button("iff_ident", 110, 130, "IDENT", 13, 13, None, None, "round", (60, 60, 60)); text(110, 142, "IDENT", 2.4)
con("batbus", "m", 552, 150, light="LOWER")
text(76, 8, "BATT BUS", 2.8)
for _i, (_id, _nm) in enumerate((("cb_apucontr", "APU/CONTR"), ("cb_firedet", "APU FIRE/DET"), ("cb_battcontr", "BATT BUS/CONTR"), ("cb_utillts", "UTIL LTS/CKPT"))):
    breaker(_id, 24 + _i * 35, 28, _nm)
line((8, 48), (144, 48)); text(76, 54, "BATT UTIL BUS", 2.8)
for _i, (_id, _nm) in enumerate((("cb_fireext", "FIRE/EXTGH"), ("cb_apustart", "APU/START"), ("cb_prime", "FUEL PRIME/BOOST"), ("cb_ckptlts", "CKPT/LTS"))):
    breaker(_id, 24 + _i * 35, 74, _nm)
con("adf", "l", 558, 128)
text(76, 8, "ADF  ARN-89", 2.8)
rotary("adf_mode", 32, 44, "ADF function", ["OFF", "COMP", "ANT", "LOOP"], 0, -90, 50, 9, "pointer", size=2.4); drum("adf_f", 98, 40, 4, "ADF frequency, kHz", None, 7, 10, True, "0345")
knob("adf_vol", 32, 98, "ADF volume", .5, 7, "black", ends=None); text(32, 110, "AUDIO", 2.4); toggle("adf_cw", 98, 96, "ADF tone", ["CW", "VOICE"], 1, size=2.3)

con("vor", "r", 588, 98)
text(76, 8, "VOR / ILS  ARN-123", 2.8)
rotary("vor_mhz", 34, 46, "VOR / ILS frequency, MHz", [str(q) for q in range(108, 118)], 4, -150, 33, 10, "pointer", hide=True); rotary("vor_khz", 88, 46, "VOR / ILS frequency, 50 kHz steps", [f".{q * 5:02d}" for q in range(20)], 6, -171, 18, 10, "pointer", hide=True)
text(34, 64, "MHz", 2.4); text(88, 64, "kHz", 2.4); knob("vor_vol", 130, 46, "VOR volume. Off fully left", .5, 7, "black", ends=None); text(130, 64, "NAV VOL", 2.2); toggle("vor_mb", 76, 82, "Marker beacon sensitivity", ["HI", "LO"], 1, side=True, size=2.2)

# --- OVERHEAD ----------------------------------------------------------------------------------------------
# Its top edge as drawn is the aft end; the front edge is nearest the windscreen.
OW, OL = 560, 552
SCALE[0] = 1.3
FRONT, AFT = D(1.47, 1.600), D(2.022, 1.66)


def over(id, u, v, w, h, name="", light="UPPER", lift=.003, **kw):
    f = v / OL
    at = (u / 1000 - OW / 2000, AFT[1] + (FRONT[1] - AFT[1]) * f, AFT[2] + (FRONT[2] - AFT[2]) * f - lift)
    dy, dz = AFT[1] - FRONT[1], AFT[2] - FRONT[2]
    return panel(id, w, h, at, math.degrees(math.atan2(dz, dy)), name=name, light=light, thick=lift * 1000, res=2.3, base=(43, 44, 46), **kw)


over("ov_cb", 0, 2, 560, 108)
for _bx, _title, _rows in ((94, "NO. 1 DC ESNTL", (("cb_batesn", "ESNTL BUS/SPLY"), ("cb_uhf", "UHF AM"), ("cb_ics", "ICS/PILOT"), ("cb_icsc", "ICS/COPILOT"), ("cb_fm1", "VHF FM"), ("cb_chipd", "CHIP/DET"), ("cb_apuf", "FIRE DET/NO. 1"), ("cb_fd2", "FIRE DET/NO. 2"))),
                           (280, "DC ESNTL BUS", (("cb_hoist", "HOIST/CABLE"), ("cb_cargo", "CARGO HOOK/CONTR"), ("cb_stabp", "STAB/CONTR"), ("cb_sasb", "SAS/BOOST"), ("cb_seclt", "LIGHTS/SEC PNL"), ("cb_ejett", "ESSS/JTSN"), ("cb_hydp", "BACKUP/HYD CONTR"), ("cb_pdisp", "PILOT/TURN"))),
                           (466, "NO. 2 DC ESNTL", (("cb_start1", "NO. 1 ENG/START"), ("cb_start2", "NO. 2 ENG/START"), ("cb_ov1", "NO. 1 ENG/OVSP"), ("cb_ov2", "NO. 2 ENG/OVSP"), ("cb_gen1", "GEN 1/WARN"), ("cb_gen2", "GEN 2/WARN"), ("cb_tw", "TAIL WHEEL/LOCK"), ("cb_vent", "VENT/BLOWER")))):
    text(_bx, 8, _title, 2.8); line((_bx - 82, 13), (_bx + 82, 13))
    for _i, (_id, _nm) in enumerate(_rows):
        breaker(_id, _bx - 63 + (_i % 4) * 42, 27 + (_i // 4) * 42, _nm)

over("ov_l", 2, 114, 184, 430, "Left overhead panel")
text(92, 8, "GLARESHIELD LIGHTS", 2.8)
knob("lt_glare", 46, 32, "GLARESHIELD lights", 0, 9, "black", None); knob("lt_cplt", 138, 32, "CPLT FLT INST lights", 0, 9, "black", None); text(138, 8 + 9, "CPLT FLT INST LTS", 2.2)
line((8, 58), (176, 58)); text(92, 64, "LIGHTED SWITCHES     FORMATION LT", 2.6)
knob("lt_sw", 46, 90, "LIGHTED SWITCHES brightness", .8, 9, "black", None); rotary("lt_form", 138, 90, "FORMATION LT", ["OFF", "1", "2", "3", "4", "5"], 0, -125, 50, 9, "pointer", size=2.6)
line((8, 116), (176, 116)); text(92, 123, "POSITION LIGHTS", 2.8)
toggle("lt_pos", 40, 146, "POSITION LIGHTS", ["DIM", "OFF", "BRT"], 1, size=2.8); toggle("lt_flash", 92, 146, "POSITION LIGHTS: steady or flashing", ["STEADY", "FLASH"], 0, size=2.6); toggle("lt_nav", 146, 146, "NAV LTS: normal or infrared", ["NORM", "IR"], 0, size=2.6); text(146, 128, "NAV LTS", 2.4)
line((8, 172), (176, 172)); text(92, 179, "ANTICOLLISION LIGHTS", 2.8)
toggle("lt_anti", 40, 204, "ANTICOLLISION LIGHTS", ["UPPER", "BOTH", "LOWER"], 1, size=2.6); toggle("lt_anti2", 92, 204, "ANTICOLLISION LIGHTS: day, off or night", ["DAY", "OFF", "NIGHT"], 1, size=2.6); toggle("lt_srch", 146, 204, "SEARCH / LANDING LIGHT", ["ON", "OFF"], 1, size=2.6); text(146, 187, "LDG LT", 2.4)
line((8, 232), (176, 232)); text(60, 240, "CPLT COCKPIT", 2.4); toggle("lt_dome", 60, 264, "Cockpit flood lights", ["BLUE", "OFF", "WHITE"], 1, size=2.6); toggle("lt_cargo", 126, 264, "Cabin dome lights", ["BLUE", "OFF", "WHITE"], 1, size=2.6); text(126, 240, "CARGO CMPT", 2.4)
line((8, 292), (176, 292)); text(92, 299, "HYDRAULICS", 2.8)
toggle("hyd_leak", 40, 326, "HYD LEAK TEST", ["RESET", "NORM", "TEST"], 1, spring=(0,), size=2.6); text(40, 308.5, "LEAK TEST", 2.4)
toggle("backup_hyd", 126, 326, "BACKUP HYD PUMP: AUTO runs it when a pump fails", ["OFF", "AUTO", "ON"], 1, size=2.8, tip="wide"); text(126, 308.5, "BACKUP HYD PUMP", 2.6)
line((8, 356), (176, 356)); text(92, 364, "NO. 1 ENG", 2.6)
text(92, 400, "NO STEP", 3.4)

over("ov_m", 188, 114, 184, 362, "Centre overhead panel")
text(92, 8, "CARGO HOOK", 2.8)
toggle("hook_em", 34, 32, "CARGO HOOK EMERG REL", ["TEST", "NORM"], 1, spring=(0,), size=2.4); toggle("hook_ct", 92, 32, "CARGO HOOK CONTR: cockpit or everyone", ["CKPT", "ALL"], 0, size=2.4); toggle("hook_arm", 150, 32, "CARGO HOOK ARMING", ["SAFE", "ARMED"], 0, size=2.4)
text(34, 16.5, "EMERG REL", 2.2); text(92, 16.5, "CONTR", 2.2); text(150, 16.5, "ARMING", 2.2)
line((8, 54), (176, 54)); text(92, 61, "APU", 3)
item("pull", "apu_t", 58, 88, "APU FIRE T-handle: pull, shuts the APU's fuel and points the bottles at it", look="tee_s", across=True, lamp="APU_T", travel=.028, start=0, pos=["IN", "PULLED"]); text(58, 72, "FIRE EXTGH", 2.4)
toggle("apu_contr", 134, 90, "APU CONTR", ["OFF", "ON"], 0, size=2.8); text(134, 72, "CONTR", 2.4)
line((8, 114), (176, 114)); text(128, 120, "GENERATORS", 2.8); line((78, 124), (178, 124))
for _i, (_id, _nm, _lab, _p, _s) in enumerate((("ext_pwr", "EXT PWR: the ground cart, when there is one", "EXT PWR", ["RESET", "OFF", "ON"], 1), ("batt", "BATT: battery", "BATT", ["OFF", "ON"], 0), ("gen_apu", "GENERATOR APU", "APU", ["TEST", "OFF", "ON"], 1), ("gen1", "GENERATOR NO. 1", "NO. 1", ["TEST", "OFF", "ON"], 1), ("gen2", "GENERATOR NO. 2", "NO. 2", ["TEST", "OFF", "ON"], 1))):
    toggle(_id, 20 + _i * 36, 150, _nm, _p, _s, size=2.4); text(20 + _i * 36, 130, _lab, 2.6)
line((8, 172), (176, 172)); text(34, 178, "NO. 1 ENG OVSP", 2.2); text(92, 178, "FIRE DETR TEST", 2.2); text(150, 178, "NO. 2 ENG OVSP", 2.2)
for _i, _x in enumerate((34, 150)):
    for _j, _s in enumerate("AB"):
        button(f"ovsp{_i + 1}{_s.lower()}", _x - 13 + _j * 26, 197, f"NO. {_i + 1} ENG OVSP TEST {_s}: both together cut the engine back for a moment", 11, 11, None, None, "round", (40, 40, 40)); text(_x - 13 + _j * 26, 209, "TEST " + _s, 2.2)
rotary("fire_test", 92, 200, "FIRE DETR TEST: hold 1 or 2, the fire lights come on", ["1", "OPER", "2"], 1, -45, 45, 8, "pointer", size=2.4)
line((8, 222), (176, 222))
cur()["stripes"].append((92, 262, 52, 62))
text(34, 230, "AIR SOURCE\nHEAT / START", 2.4)
toggle("air_src", 34, 262, "AIR SOURCE HEAT / START: where the starters' air comes from", ["ENGINE", "OFF", "APU"], 1, size=2.6)
text(92, 238, "FIRE EXTGH", 2.4, "tag"); toggle("fire_ext", 92, 262, "FIRE EXTGH: fires a bottle at whatever T-handle is pulled", ["RESERVE", "OFF", "MAIN"], 1, hide=True, tip="red"); text(92, 251, "RESERVE", 2.3, "tag"); text(92, 275, "MAIN", 2.3, "tag"); text(103, 262, "OFF", 2.3, "tag")
text(150, 230, "FUEL PUMP", 2.4); toggle("fuel_pump", 150, 262, "FUEL PUMP: feeds the APU, or primes the engines", ["FUEL PRIME", "OFF", "APU BOOST"], 1, size=2.6)
text(92, 312, "ENG FUEL SYS     ENG POWER CONT     ENG FUEL SYS", 2.6)

over("ov_r", 374, 114, 184, 430, "Right overhead panel")
text(36, 8, "WINDSHIELD\nWIPER", 2.3); rotary("wiper", 36, 42, "WINDSHIELD WIPER", ["PARK", "OFF", "LOW", "HI"], 1, -100, 55, 9, "black", size=2.4)
text(92, 8, "VENT\nBLOWER", 2.6); toggle("vent", 92, 34, "VENT BLOWER", ["LOW", "OFF", "HI"], 1, size=2.4)
text(148, 8, "HEATER", 2.6); toggle("heater", 128, 34, "HEATER", ["OFF", "ON"], 0, size=2.4); knob("heat_t", 158, 34, "HEATER temperature", 0, 8, "black", None, ("OFF", "HI"), 2.4); text(158, 20, "MED", 2.4)
line((8, 66), (176, 66)); text(92, 73, "CONSOLE LT", 2.8)
knob("lt_upper", 48, 100, "CONSOLE LT UPPER: overhead panel lighting", 0, 10, "black", "UPPER"); knob("lt_lower", 136, 100, "CONSOLE LT LOWER: lower console lighting", 0, 10, "black", "LOWER")
line((8, 130), (176, 130)); text(92, 137, "INST LT", 2.8)
knob("lt_nonflt", 48, 164, "INST LT NON FLT: centre instruments lighting", 0, 10, "black", "NON FLT"); knob("lt_pilot", 136, 164, "INST LT PILOT FLT: pilot's instruments lighting", 0, 10, "black", "PILOT FLT")
line((8, 194), (176, 194)); text(60, 201, "ENG ANTI-ICE", 2.8); text(146, 201, "PITOT\nHEAT", 2.6)
toggle("aice1", 38, 228, "ENG ANTI-ICE NO. 1", ["OFF", "ON"], 0, size=2.6); text(38, 211, "NO. 1", 2.4); toggle("aice2", 82, 228, "ENG ANTI-ICE NO. 2", ["OFF", "ON"], 0, size=2.6); text(82, 211, "NO. 2", 2.4); toggle("pitot", 146, 230, "PITOT HEAT", ["OFF", "ON"], 0, size=2.6)
line((8, 252), (176, 252)); text(92, 259, "WINDSHIELD ANTI-ICE", 2.8)
for _i, (_id, _s) in enumerate((("wai_c", "COPILOT"), ("wai_m", "CTR"), ("wai_p", "PILOT"))):
    toggle(_id, 36 + _i * 56, 286, f"WINDSHIELD ANTI-ICE {_s}", ["OFF", "ON"], 0, size=2.6); text(36 + _i * 56, 268, _s, 2.4)
line((8, 312), (176, 312)); text(92, 364, "NO. 2 ENG", 2.6); text(92, 400, "NO STEP", 3.4)

# the engine quadrant: its levers hang from the front of the middle column and turn about one shaft
SCALE[0] = 1.0
QUAD = over("quad", 190, 478, 180, 66, "Engine control quadrant", lift=.004)
for _i, _x in enumerate((66, 114)):
    item("lever", f"pcl{_i + 1}", _x, 34, f"NO. {_i + 1} ENG POWER CONT lever", look="pcl", pos=["OFF", "IDLE", "FLY"], start=0, swing=(-46, -20, 38))
for _i, _x in enumerate((18, 162)):
    item("lever", f"fsel{_i + 1}", _x, 34, f"NO. {_i + 1} ENG FUEL SYS selector", look="fsel", pos=["OFF", "DIR", "XFD"], start=0, swing=(-42, 0, 38))
for _i, _s in enumerate((-1, 1)):
    panel(f"fire{_i + 1}", 66, 40, (_s * .222 - .033, FRONT[1] - .006, FRONT[2] - .004), 118, light="UPPER", thick=5, base=(43, 44, 46))
    text(33, 6, f"NO. {_i + 1} ENG EMER OFF", 3.2)
    item("pull", f"fire_t{_i + 1}", 33, 24, f"NO. {_i + 1} ENG FIRE T-handle: pull, shuts that engine's fuel and points the bottles at it", look="tee_s", across=True, lamp=f"T{_i + 1}", travel=.028, start=0, pos=["IN", "PULLED"])

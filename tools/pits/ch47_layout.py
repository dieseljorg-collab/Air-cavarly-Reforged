"""Every panel, switch, knob, lamp and display of the CH-47D's cockpit (game id ch47), as data (see sheet.py).

The places were measured off close photographs of a CH-47J, the D built in Japan (project files
ch47own/ref/pit), with the same picture coordinates tools/own/ch47d_paint.py uses, 750 to the metre.
What the switches are called and do, the caution capsules and the start follow the operator's manual,
TM 55-1520-240-10. A few radios wear the photograph's faces with simpler insides.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text
from levers import Collective

LIGHTS = ["", "PILOT", "COPILOT", "CENTRE", "CONSOLE", "OVERHEAD"]
YEL, G_ARC, R_ARC = (222, 196, 110), (70, 165, 84), (200, 46, 34)
BASE = (58, 59, 61)
KEY = (62, 63, 65)
_C, _S = math.cos(math.radians(1.85)), math.sin(math.radians(1.85))


# --- the drawing frame of tools/own (ch47d_hull.F): x aft from the nose, y up, s to starboard ----------------
def D(x, y, s=0.0):
    a, b = 7.5825 - x, y + 1.728
    return (s, a * _C - b * _S, a * _S + b * _C)


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------------
PC, LEAN = D(.835, .130), math.radians(8)
PW, PH = 1.55, .400
M = lambda px, py: ((px - 50) / .75, 400 - (353 - py) / .75)      # noqa: E731


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel (mm from its upper left corner), standing `lift` metres proud."""
    a, b = u / 1000 - PW / 2, PH / 2 - v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, px, py, w, h, name="", light="CENTRE", lift=.004, base=BASE, **kw):
    """An instrument's own plate, its middle at the picture's (px, py). Millimetres inside run from the plate's middle."""
    u, v = M(px, py)
    panel(id, w, h, on_panel(u - w / 2, v - h / 2, lift), 82, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


def flange(id, px, py, r, light, edge=8, **kw):
    """The square flange of a round instrument, its corners cut off."""
    s, c = r * 2 + edge, r * .30
    return inst("i_" + id, px, py, s, s, light=light, shape=[(c, 0), (s - c, 0), (s, c), (s, s - c), (s - c, s), (c, s), (0, s - c), (0, c)], **kw)


def small(id, px, py, name, cal, labels, minor, major, title, arcs=(), r=22.5, light="CENTRE", **kw):
    G = flange(id, px, py, r, light, 7.5)
    dial(id, *G(0, 0), r, name, cal, labels, minor, major, title, arcs=arcs, **kw)
    return G


# the pictures on the two big displays, the navigation computer and the radios' little windows, all on one sheet
SHEET = (640, 448)
REG = lambda x, y, w, h: (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])      # noqa: E731


def flight(sd, X, light):
    """One pilot's flight instruments. sd: "p" (right) or "c" (left)."""
    who = "Pilot's" if sd == "p" else "Copilot's"
    n = lambda s: f"{sd}_{s}"                                   # noqa: E731
    G = flange(n("asi"), *X["asi"], 35, light)
    dial(n("asi"), *G(0, 0), 35, who + " airspeed, knots", ((0, 0), (20, 18), (60, 90), (160, 320)), {0: "0", 20: "20", 40: "40", 60: "60", 80: "80", 100: "100", 120: "120", 140: "140", 160: "160"}, 5, 10, ("KNOTS",), arcs=((169, 171, R_ARC),), drive="ias")
    G = flange(n("alt"), *X["alt"], 35, light)
    dial(n("alt"), *G(0, 0), 35, who + " altimeter", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
    window(n("altn"), *G(-6, -11), (4, 3, 2), "alt", 5.2, 7.4); text(*G(11.5, -11), "00", 5); text(*G(0, -20), "ALT", 3)
    window(n("baro"), *G(0, 18), (3, 2, 1, 0), "baro", 3.4, 5.0)
    knob(n("baro_set"), *G(-33, 33), "Altimeter setting", .5, 5, "black", ends=None)
    G = inst(n("i_adi"), *X["adi"], 124, 124, light=light, lift=.006)
    item("adi_ball", n("adi"), *G(0, 0), who + " attitude indicator", r=52, ratio=1.7, drive="")
    item("flag", n("att_flag"), *G(30, 38), "Attitude: no power, or the gyro still running up", w=17, h=8, legend="OFF", drive="att_flag")
    item("needle", n("cmd_roll"), *G(0, 0), "Steering bar: bank towards it", r=44, length=.70, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="cmd_roll", up=8.4)
    if sd == "p":
        knob("adi_roll", *G(-53, 53), "ROLL trim of the attitude indicators", .5, 6, "grey", ends=None); knob("adi_pitch", *G(53, 53), "PITCH trim of the attitude indicators", .5, 6, "grey", ends=None)
    G = flange(n("vsi"), *X["vsi"], 35, light)
    dial(n("vsi"), *G(0, 0), 35, who + " vertical speed", ((-3, 108), (-2, 162), (-1, 216), (0, 270), (1, 324), (2, 378), (3, 432)), {-3: "3", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 3: "3"}, .2, 1, ("VERTICAL SPEED", "1000 FPM"), drive="vvi")
    G = flange(n("ralt"), *X["ralt"], 34 if sd == "p" else 28, light)
    k = 1 if sd == "p" else .82
    dial(n("ralt"), *G(0, 0), 34 * k, who + " radar altimeter, feet", ((0, -165), (200, 0), (500, 50), (1500, 120)), {0: "0", 50: "50", 100: "1", 150: "150", 200: "2", 500: "5", 1000: "10", 1500: "15"}, 0, 0, (), drive="ralt" if sd == "p" else "c_ralt"); text(*G(0, -11 * k), "FT x100", 2.4); text(*G(0, 11 * k), "ABS ALT", 2.6)
    lamp(n("LO"), *G(-30 * k, -31 * k), 8, 6, "LO", (1, .6, .1), "BELOW THE LOW ALTITUDE SET", 3.6); lamp(n("HI"), *G(30 * k, -31 * k), 8, 6, "HI", (1, .6, .1), "ABOVE THE HIGH ALTITUDE SET", 3.6)
    rotary(n("ra_lo"), *G(-31 * k, 31 * k), "RADAR ALTIMETER, LO SET: warns below this height; OFF switches it off", ["OFF", "50", "100", "200"], 0, -120, 45, 5, "black", hide=True)
    rotary(n("ra_hi"), *G(31 * k, 31 * k), "RADAR ALTIMETER, HI SET: warns above this height", ["500", "1000", "1500"], 2, -60, 45, 5, "black", hide=True)
    G = flange(n("torque"), *X["torque"], 35, light)
    cal = ((0, -180), (60, 0), (100, 115), (150, 160))
    dial(n("tq1"), *G(0, 0), 35, who + " torque: engine 1", cal, {k * 10: str(k * 10) for k in (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15)}, 2, 10, ("ENGINE", "TORQUE"), arcs=((100, 102, R_ARC), (123, 126, R_ARC)), drive="tq1")
    item("needle", n("tq2"), *G(0, 0), who + " torque: engine 2", r=35, length=.80, look="double_s", cal=cal, drive="tq2", up=-1.2); text(*G(0, 14), "PERCENT", 2.6)
    G = flange(n("rotor"), *X["rotor"], 35, light)
    dial(n("nr"), *G(0, 0), 35, who + " rotor speed, per cent", ((0, 144), (70, 144), (130, 414)), {k * 10: str(k) for k in range(7, 14)}, 2, 10, (), arcs=((96, 104, G_ARC), (91, 92, R_ARC), (106, 107.5, R_ARC)), length=.88, drive="nr")
    cur()["dials"].append(dict(id=n("nr_low"), u=G(0, 0)[0], v=G(0, 0)[1], r=17, cal=((0, -130), (70, 130)), labels={k * 10: str(k) for k in range(0, 8, 2)}, minor=5, major=10, title=(), arcs=(), ring=None, bare=True))
    item("needle", n("nrl"), *G(0, 0), who + " rotor speed below 70 %", r=17, length=.85, look="small", cal=((0, -130), (70, 130)), drive="nr"); text(*G(0, 24), "ROTOR", 2.8); text(*G(0, 28), "% RPM x10", 2.0)
    G = flange(n("clk"), *X["clock"], 26, light)
    dial(n("clk_m"), *G(0, 0), 26, "Clock (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84, drive="clk_m")
    item("needle", n("clk_h"), *G(0, 0), "Clock", r=26, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
    G = inst(n("i_turn"), *X["turn"], 62, 66, light=light)
    cur()["dials"].append(dict(id=n("turn_face"), u=G(0, 0)[0], v=G(0, 0)[1], r=26, cal=((-1, -30), (1, 30)), labels={}, minor=1, major=1, title=(), arcs=(), ring=None))
    item("needle", n("turn"), *G(0, 6), "Turn rate: one mark is a four minute circle", r=26, length=.86, look="white", cal=((-2, -44), (2, 44)), drive="turn")
    cur()["tubes"] = [(*G(0, 13), 34, 7.5)]
    item("needle", n("slip"), *G(0, 13), "Slip: keep the ball in the middle", r=20, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.80, 0), drive="slip"); text(*G(0, 21.5), "4 MIN TURN", 2.0)
    # the big display, its page keys underneath
    G = inst(n("mfd"), *X["mfd"], 210, 181, who + " display", light=light, lift=.006, base=(40, 41, 42))
    screen(n("scr"), *G(0, -8), 166, 134, who + " display", REG(320 if sd == "p" else 0, 0, 320, 258))
    for k, (s, w) in enumerate((("HSI", "compass, course and bearings"), ("NAV", "steering and landing zones"), ("MAP", "moving map"), ("SYS", "fuel, engines and systems"), ("<", "map shows less"), (">", "map shows more"), ("DIM", "darker"), ("BRT", "brighter"))):
        button(n("m_" + {"<": "in", ">": "out"}.get(s, s.lower())), *G(-73.5 + k * 21, 74), f"{who} display: {w}", 16, 9, s, None, col=KEY)
    cur()["dead"] = [G(a * 95.5, -58 + k * 21) for a in (-1, 1) for k in range(6)]


flight("c", dict(ralt=(97, 162), asi=(155.5, 160), adi=(235, 146), alt=(333, 137), clock=(388, 145), torque=(107, 233), rotor=(114, 299), mfd=(228, 268), vsi=(339.5, 207), turn=(394, 213)), "COPILOT")
flight("p", dict(ralt=(850, 158), asi=(925, 158), adi=(1010, 146), alt=(1110, 151), clock=(1166, 163), torque=(847, 230), rotor=(843, 297), mfd=(977, 268), vsi=(1108, 221), turn=(1166, 232)), "PILOT")

for _sd, _x, _px, _py, _rx, _ry in (("c", 86, 319, 96, 361, 84), ("p", 813.5, 925, 114, 868, 92)):
    _l = "PILOT" if _sd == "p" else "COPILOT"
    G = inst(_sd + "_i_mc", _px, _py, 40, 17, light=_l, base=(24, 24, 25), lift=.003)
    button(_sd + "_mc", *G(0, 0), "MASTER CAUTION: press to answer it", 30, 11, "MASTER CAUTION", "MC", col=(40, 40, 42), glow=AMB)
    G = inst(_sd + "_i_call", _rx, _ry, 42, 15, light=_l, base=(24, 24, 25), lift=.002); text(*G(0, -4), "RADIO CALL", 2.4); text(*G(0, 2.6), "24472", 5)
G = inst("c_i_emp", 74, 268, 17, 14, light="COPILOT", lift=.002); lamp("EMP_C", *G(0, 2), 8, 6, None, AMB, "EMERGENCY POWER is being used"); text(*G(0, -4.6), "EMERG PWR", 2.0)
G = inst("p_i_emp", 815.5, 262.5, 15, 14, light="PILOT", lift=.002); lamp("EMP_P", *G(0, 2), 8, 6, None, AMB, "EMERGENCY POWER is being used"); text(*G(0, -4.6), "EMERG PWR", 1.8)
G = inst("i_iff", 408, 260, 24, 20, light="COPILOT", lift=.002); lamp("IFF", *G(0, 2.5), 9, 7, None, AMB, "IFF: the transponder does not answer"); text(*G(0, -6.5), "IFF FAIL", 2.4)

# the pilot's little radio compass, under the vertical speed
G = flange("bdhi", 1107, 296, 34, "PILOT")
item("hsi_card", "bdhi", *G(0, 0), "Radio compass: the card turns with the aircraft", r=33, plain=True)
item("needle", "brg2", *G(0, 0), "Needle 2: bearing to the point you steer to", r=32, length=.95, look="double", cal=((0, 0), (360, 360)), drive="brg2", up=1.0)
item("needle", "brg1", *G(0, 0), "Needle 1: bearing to the base (TACAN)", r=32, length=.95, look="single", cal=((0, 0), (360, 360)), drive="brg1", up=1.8)
item("flag", "bdhi_flag", *G(0, -20), "Compass: no power, or still aligning", w=14, h=7, legend="OFF", drive="hsi_flag")

# --- the middle: fire handles, cruise guide, HSI modes, caution panel, engine gauges -----------------------------------
FW = 197
_u, _v = M(616, 63)
panel("fire", FW, 86, on_panel(_u - FW / 2, _v, .004), 82, name="Fire emergency", light="", base=(24, 24, 25), thick=4, shape=[(0, 0), (FW, 0), (FW, 48), (149, 48), (134, 86), (63, 86), (48, 48), (0, 48)])
cur()["stripes"].extend(((26, 24, 50, 46), (171, 24, 50, 46), (98.5, 66, 60, 36)))
cur()["boxes"].extend(((98.5, 9, 104, 17), (98.5, 33, 88, 24)))
text(98.5, 3.8, "FIRE EMERGENCY INSTRUCTIONS", 3.4)
for _k, _s in enumerate(("1. PULL FIRE EMERGENCY CONTROL", "2. DISCHARGE AGENT", "3. DO NOT RESTART ENGINE")):
    text(50, 8.2 + _k * 3.5, _s, 2.6, None, 0, "lm")
toggle("fire_ext", 98.5, 33, "FIRE EXTINGUISHER AGENT: bottle 1 or 2, into the engine whose handle is out", ["BOTTLE 1", "", "BOTTLE 2"], 1, side=False, spring=(0, 2), hide=True)
text(110, 27, "BOTTLE NO.1", 2.4, None, 0, "lm"); text(110, 39, "BOTTLE NO.2", 2.4, None, 0, "lm"); text(76, 33, "FIRE EXT\nAGENT", 2.4)
cur()["boxes"].append((98.5, 52, 16, 5)); text(98.5, 52, "TEST", 3); toggle("fire_test", 98.5, 65, "FIRE DETECTOR TEST: hold it, both FIRE handles must light", ["TEST", "", "OFF "], 1, spring=(0, 2), hide=True); cur()["boxes"].append((98.5, 82, 44, 6)); text(98.5, 82, "FIRE DETECTOR", 2.8)
for _e, _px in (("1", 552.5), ("2", 679.5)):
    G = inst("fire_h" + _e, _px, 114, 72, 21, "Fire handle", light="", base=(28, 28, 29), lift=.003)
    item("pull", "fire_t" + _e, *G(0, 1), f"ENGINE {_e} FIRE PULL: shuts its fuel off and arms the bottles", look="firebar", pos=["IN", "OUT"], start=0, travel=.022, lamp="T" + _e)
G = inst("i_cruise", 726, 97, 62, 62)
dial("cruise", *G(0, 0), 25, "CRUISE GUIDE: how hard the rotor blades are working. Stay out of the stripes", ((0, -120), (150, 120)), {}, 0, 0, ("CRUISE", "GUIDE"), arcs=((0, 100, G_ARC), (100, 118, (222, 176, 40)), (118, 150, R_ARC)))
G = inst("i_cgi", 767, 109, 26, 40); toggle("cgi_test", *G(0, 1), "CRUISE GUIDE TEST: forward and aft pick-ups", ["FWD", "", "AFT"], 1, spring=(0, 2), size=2.2, gap=11); text(*G(0, -16.5), "CGI TEST", 2.2)
G = inst("i_mode", 486, 104, 40, 38); knob("disp_dim", *G(0, 3), "Brightness of the lit push buttons", .8, 7.5, "black", None, ("DIM", "BRT")); text(*G(0, -14.5), "MODE SEL", 2.8)

G = inst("hsi_sel", 526, 158, 152, 74, "HSI mode select", base=(36, 37, 38))
text(*G(0, -31), "HSI MODE SELECT", 3.2)
for _k, (_id, _s, _n) in enumerate((("vor", "VOR", "the base's VOR"), ("ins", "INS", "the point in the navigation computer"), ("tcn", "TCN", "the base's TACAN"), ("cmd", "CMD", "the heading bug of the AFCS"), ("sel", "1\n2", "which of the two INS sets"))):
    button("crs_" + _id, *G(-43 + _k * 24.5, -16), f"HSI course from {_n}" if _id != "sel" else "INS 1 or 2", 19, 15, _s, "CRS_" + _id.upper(), col=(44, 45, 47), glow=GRN)
for _k, (_id, _s, _n) in enumerate((("vor", "VOR", "the base's VOR"), ("adf", "ADF", "the base's radio beacon"), ("tcn", "TCN", "the base's TACAN"))):
    button("brg_" + _id, *G(-18.5 + _k * 24.5, 5), f"HSI bearing needle to {_n}", 19, 15, _s, "BRG_" + _id.upper(), col=(44, 45, 47), glow=GRN)
for _k, _s in enumerate("OMI"):
    lamp("MB_" + _s, *G(-18.5 + _k * 17, 25), 13, 8, _s, ((.3, .6, 1), AMB, (1, 1, 1))[_k], "MARKER BEACON", 4)
text(*G(-65, -16), "CRS", 2.8); text(*G(-40, 5), "BRG", 2.8); text(*G(-44, 25), "MKR BCN", 2.8)

CAP = (("NO.1 ENG CHIP DET", "NO.1 ENG OIL LOW", "L FUEL LOW", "L FUEL PRESS", "NO.1 ENG N1 CONT", "NO.1 ENG XMSN HOT", "NO.1 RECT OFF", "NO.1 GEN OFF", "NO.1 HYD FLT CONTR", "NO.1 AFCS OFF", "FWD HOOK OPEN", "PARK BRAKE ON", "UTIL HYD SYS"),
       ("XMSN CHIP DET", "XMSN OIL HOT", "XMSN OIL PRESS", "XMSN AUX OIL PRESS", "BATT SYS MAL", "HEATER HOT", "PWR STEER", "MID HOOK OPEN", "DUAL HOOK FAULT", "APU ON", "EXT PWR", "", " "),
       ("NO.2 ENG CHIP DET", "NO.2 ENG OIL LOW", "R FUEL LOW", "R FUEL PRESS", "NO.2 ENG N1 CONT", "NO.2 ENG XMSN HOT", "NO.2 RECT OFF", "NO.2 GEN OFF", "NO.2 HYD FLT CONTR", "NO.2 AFCS OFF", "AFT HOOK OPEN", "CM INOP", "CM JAM"))
G = inst("caution", 531, 258, 140, 164, "Master caution panel", light="", base=(30, 30, 31), lift=.006)
for _c, _col in enumerate(CAP):
    for _r, _s in enumerate(_col):
        lamp("C_" + (_s.replace(" ", "_").replace(".", "") if _s.strip() else f"SPARE{len(_s)}"), *G(-41 + _c * 41, -66 + _r * 11), 38.5, 9.2, _s.strip() or None, AMB, _s.strip() or "Spare capsule", 3.5)

_n1 = ((0, 0), (110, 330)); _tens = {k * 10: str(k * 10) for k in range(0, 11)}
_x = (619, 661.5, 704, 746.5)
_y = (152, 195, 238, 281)
for _e in (0, 1):
    _k = str(_e + 1)
    small("n1_" + _k, _x[_e], _y[0], f"Engine {_k} gas producer (N1), per cent", _n1, _tens, 2, 10, ("PERCENT", "RPM"), ((105, 107, R_ARC),), length=.86)
    small("ptit" + _k, _x[_e], _y[1], f"Engine {_k} power turbine inlet temperature, C x100", ((0, 90), (12, 360)), {k: str(k) for k in range(0, 13, 2)}, .5, 1, ("TEMP", "C x100"), ((4, 8.15, G_ARC), (8.15, 8.9, (222, 176, 40)), (9.3, 9.5, R_ARC)))
    small("ot" + _k, _x[_e], _y[2], f"Engine {_k} oil temperature, C", ((-70, 130), (150, 340)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("", "OIL C"), ((148, 151, R_ARC),))
    small("op" + _k, _x[_e], _y[3], f"Engine {_k} oil pressure, psi", ((0, -160), (200, 100)), {k: str(k) for k in range(0, 201, 50)}, 10, 50, ("OIL", "PRESS PSI"), ((19, 21, R_ARC), (35, 90, G_ARC), (109, 111, R_ARC)))
small("xm_psi", _x[2], _y[0], "Transmission oil pressure, psi, of the part picked below", ((0, 90), (120, 450)), {k: str(k) for k in range(20, 101, 20)}, 5, 20, ("XMSN OIL", "PRESS PSI"), ((19, 21, R_ARC), (20, 90, G_ARC)))
small("xm_c", _x[3], _y[0], "Transmission oil temperature, C, of the part picked below", ((-70, 35), (140, 350)), {k: str(k) for k in range(-60, 141, 40)}, 10, 20, ("XMSN OIL", "TEMP C"), ((139, 141, R_ARC),))
for _k, _s in enumerate(("press", "temp")):
    G = flange("xs_" + _s, _x[2 + _k], _y[1], 22.5, "CENTRE", 7.5)
    rotary("xsel_" + _s, *G(0, 0), "TRANSMISSION OIL " + {"press": "PRESSURE", "temp": "TEMPERATURE"}[_s] + ": which gearbox the gauge above reads. SCAN: the worst of them", ["TEST", "SCAN", "FWD", "AFT", "MIX", "LEFT", "RT"], 1, r=9, look="pointer", size=2.2, degs=[-100, -65, -32, 0, 32, 65, 100], rl=15.5); text(*G(0, 19), "XMSN OIL\n" + _s.upper(), 2.2)
small("fflow", _x[2], _y[2], "Fuel flow, both engines, pounds an hour x100", ((0, 185), (56, 475)), {k: str(k) for k in range(0, 57, 8)}, 2, 8, ("FUEL FLOW", "PPH x100"))
G = small("fuel_lb", _x[2], _y[3], "Fuel quantity of the tanks picked below, pounds x1000", ((0, 200), (8, 515)), {k: str(k) for k in range(0, 9)}, .5, 1, ("", "LBS x1000"))
window("fuel_tot", *G(0, -8), (4, 3, 2, 1, 0), "fuel_tot", 3.0, 4.6)
for _k, _s in enumerate(("fwd", "aft")):
    small("lct_" + _s, _x[3], _y[2 + _k], ("Forward" if _s == "fwd" else "Aft") + " rotor's longitudinal cyclic trim: ground, then with airspeed", ((0, -60), (60, -36), (150, 60)), {0: "GND", 60: "60", 150: "150"}, 30, 30, (_s.upper() + " CYC", "TRIM KNOTS"), ((60, 150, G_ARC),))
text_p = inst("i_elab", 640, 304.5, 98, 7, lift=.002); text(*text_p(-28, 0), "NO.1 ENGINE", 2.8); text(*text_p(28, 0), "NO.2 ENGINE", 2.8)
G = inst("i_uhfant", 611, 326, 34, 47); toggle("uhf_ant", *G(0, 5), "UHF AERIAL: top or bottom", ["TOP", "BOTTOM"], 0, size=2.4, gap=11); text(*G(0, -18), "UHF ANT SEL", 2.4)
G = inst("i_clt", 685, 326, 158, 47, "Caution lights and fuel quantity")
bracket(8, 104, 6, 4, "CAUTION LIGHTS", 2.6)
toggle("ca_dim", *G(-54, 5), "CAUTION LIGHTS: bright or dim", ["BRIGHT", "DIM"], 0, size=2.4, gap=11); toggle("ca_test", *G(6, 5), "CAUTION LIGHTS TEST: hold it, every capsule lights", ["TEST", "", "OFF "], 1, spring=(0, 2), hide=True); text(*G(6, -6), "TEST", 2.4); text(*G(6, 16), "OFF", 2.4)
line(G(34, -22), G(34, 22)); text(*G(56, -17), "FUEL QTY\nTANK SEL", 2.4); toggle("fuel_sel", *G(56, 5), "FUEL QUANTITY: left tanks, all, or right tanks", ["L", "", "R"], 1, side=True, size=2.6, gap=9); text(*G(56, 17), "TOTAL", 2.4)

# the standby compass on the hood
_c = D(.7845, .412)
panel("mag_p", 62, 52, (-.031, _c[1] - .002, _c[2] + .026), 90, light="CENTRE", base=(24, 24, 25), thick=3)
item("compass", "mag", 31, 26, "Standby magnetic compass", r=22)

# --- HEAD: the leaning panel under the middle ------------------------------------------------------------------------------
H0, H1 = (.850, -.076), (.945, -.330)
L0, L1 = (.985, -.300), (1.800, -.400)


def run(p0, p1):
    """A console face from p0 (upper, forward) to p1: how to lay a box on it (u from its left edge, v back from its front, mm)."""
    ln = math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * 1000
    q = lambda d: D(p0[0] + (p1[0] - p0[0]) * d / ln, p0[1] + (p1[1] - p0[1]) * d / ln)      # noqa: E731

    def lay(id, u, v, w, h, name="", light="CONSOLE", base=BASE, lift=.004, width=450, **kw):
        pl = plane(q(v), q(v + h))
        t = math.radians(pl["tilt"])
        return panel(id, w, h, ((u - width / 2) / 1000, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t)), pl["tilt"], name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lay, ln


HW_, LW_ = 450, 310
hd, HLEN = run(H0, H1)
lo, LLEN = run(L0, L1)


def tog(id, u, v, name, pos, start, lab, size=2.6, gap=11, **kw):
    """A toggle with its title well clear of the settings' names."""
    gap += 2.5
    toggle(id, u, v, name, pos, start, size=size, gap=gap, **kw)
    if lab:
        text(u, v - gap - size * SCALE[0] * 1.75 - (lab.count("\n") * size * SCALE[0] * .5), lab, size * 1.05)


def ics(id, who, lay, u, v, **kw):
    """An intercom box: what you listen to, and what you talk on."""
    lay(id, u, v, 146, 66 if lay is hd else 88, who + " intercom", **kw)
    y = 0 if lay is hd else 12
    for k, s in enumerate(("ICS", "VHF", "UHF", "HF", "ADF", "VOR", "TCN", "PA")):
        toggle(f"{id}_r{k}", 22 + k * 15.5, 16 + y * .5, f"{who} intercom: listen to {s}", ["ON", "OFF"], 0 if k < 3 else 1, hide=True); text(22 + k * 15.5, 5 + y * .4, s, 2.5)
    text(8, 40 + y, "I\nC\nS", 3)
    knob(id + "_vol", 28, 45 + y, who + " intercom volume", .7, 6.5, "black", "VOL", None)
    rotary(id + "_mic", 62, 46 + y, who + " microphone goes to", ["ICS", "1", "2", "3", "PA"], 0, -80, 40, 9, "pointer", size=2.3); text(62, 28 + y, "MIC SEL", 2.4)
    knob(id + "_vox", 96, 45 + y, who + " VOX level", .5, 6.5, "black", "VOX", None)
    toggle(id + "_hot", 126, 46 + y, who + " HOT MIC", ["HOT", "OFF"], 1, size=2.4, gap=10)


SCALE[0] = 1.1
ics("ics_c", "Copilot's", hd, 2, 4)
hd("fm", 2, 72, 146, 100, "FM radio")
cur()["boxes"].append((60, 13, 72, 13)); screen("fm_scr", 60, 13, 66, 10, "FM radio: the frequency, or what you type", REG(268, 268, 132, 22))
for _k, _s in enumerate(("1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "ENT")):
    button("fm_" + _s.lower(), 44 + (_k % 3) * 18, 31 + (_k // 3) * 17, f"FM radio {_s}", 14, 13, _s, None, col=(196, 196, 186))
rotary("fm_mode", 122, 66, "FM RADIO", ["OFF", "T/R", "RET"], 0, -50, 50, 9, "black", size=2.4); knob("fm_vol", 122, 28, "FM volume", .6, 6.5, "black", "VOL", None); rotary("fm_pre", 16, 60, "FM PRESET", ["1", "2", "3", "4"], 0, -60, 40, 7, "black", size=2.3); text(16, 44, "PRESET", 2.3); text(16, 84, "FM", 3)
hd("cards", 2, 176, 146, 90, "Checklist", base=(196, 160, 30), light="")
text(73, 14, "CH-47D", 6, "dark"); text(73, 26, "OPERATOR'S CHECKLIST", 4.6, "dark")
for _k, _s in enumerate(("BEFORE STARTING    APU    ENGINES", "HOVER CHECK    BEFORE LANDING", "SHUTDOWN    EMERGENCIES")):
    text(73, 42 + _k * 11, _s, 3, "dark")

hd("cdu", 152, 2, 146, 264, "Navigation computer", base=(74, 76, 79))
screen("cdu_scr", 73, 48, 92, 66, "Navigation computer", REG(0, 260, 256, 184))
for _i in range(4):
    for _s, _t in ((-1, "l"), (1, "r")):
        button(f"cdu_{_t}{_i + 1}", 73 + _s * 61, 24 + _i * 16, "Navigation computer: " + ("steer to this line" if _t == "l" else "steer to this line"), 12, 8, "-", None, col=(44, 45, 47))
for _k, _s in enumerate(("IPI", "NAV", "LST", "GPS", "1-2")):
    button("cdu_" + _s.lower().replace("-", ""), 21 + _k * 26, 97, "Navigation computer: " + ("where you are", "bearing, distance and time", "landing zones to steer to", "how good the position is", "next page")[_k], 20, 11, _s, None, col=(44, 45, 47))
KEYS = "A B C D1 E2 F3 G H I J4 K5 L6 M N O P7 Q8 R9 S T U V W X0 Y Z SPC < ^ > NUM DEL CLR INS v ENT".split()
for _k, _s in enumerate(KEYS):
    _q = _s[1:] if len(_s) == 2 and _s[1].isdigit() else {"<": "left", ">": "right", "^": "up", "v": "down"}.get(_s, _s.lower())
    _w = {"clr": "wipes the entry", "del": "takes one figure back", "ent": "steers to the 6 figure grid you typed; with nothing typed, to the base"}.get(_q, "types " + _q if _q.isdigit() else "no use in this game" if len(_q) > 1 else "letters are not used, only the figures")
    button("cdu_" + _q, 21 + (_k % 6) * 20.8, 121 + (_k // 6) * 23, f"Navigation computer {_s}: {_w}", 17, 17, _s if len(_s) != 2 or not _s[1].isdigit() else _s[0] + " " + _s[1], None, col=(44, 45, 47))

ics("ics_p", "Pilot's", hd, 302, 4)
hd("afcs", 302, 72, 146, 194, "Advanced flight control system", base=BASE)
for _id, _u, _s, _n in (("hdg", 26, "HDG", "HEADING: the steering bar holds this heading"), ("baro", 92, "BARO\nALT", "BAROMETRIC ALTITUDE cue on the HSI page"), ("rad", 122, "RAD\nALT", "RADAR ALTITUDE cue on the HSI page")):
    button("af_" + _id, _u, 32, _n, 24, 22, "ENGAGED", "AF_" + _id.upper(), latch=True, col=(40, 40, 42), glow=GRN); text(_u, 13, _s, 2.6)
line((10, 54), (62, 54)); line((76, 54), (138, 54)); line((70, 50), (70, 186))
text(36, 54, " CYCLIC TRIM ", 2.7, "box"); text(107, 54, " SYSTEM SEL ", 2.7, "box")
tog("lct_f", 18, 84, "FORWARD CYCLIC TRIM by hand (with the switch at MANUAL)", ["EXT", "", "RET"], 1, "FWD", size=2.5, spring=(0, 2)); tog("lct_a", 18, 138, "AFT CYCLIC TRIM by hand (with the switch at MANUAL)", ["EXT", "", "RET"], 1, "AFT", size=2.5, spring=(0, 2))
toggle("lct_auto", 48, 110, "CYCLIC TRIM: by itself, or by hand", ["AUTO", "MANUAL"], 0, size=2.5, gap=12)
rotary("afcs", 107, 118, "AFCS SYSTEM SELECT: the stability system, 1, 2 or both", ["OFF", "1", "BOTH", "2", "OFF "], 0, -90, 45, 16, "pointer", size=3)
text(107, 168, "A F C S", 3.4)

# beside it: parking brake and the two air knobs, on their own bracket
_x0, _y0 = .868, -.072
_p = plane(D(_x0, _y0), D(_x0 + .030, _y0 - .200))
panel("air", 46, 208, (.229, _p["at"][1] - .004, _p["at"][2]), _p["tilt"], name="Parking brake and air", light="CENTRE", base=(34, 35, 36), thick=4)
item("pull", "pbrake", 23, 30, "PARKING BRAKE: pull it out to set it", look="tee_s", pos=["OFF", "SET"], start=1, travel=.030, across=True); text(23, 9, "PARKING\nBRAKE", 2.6); text(23, 52, "PUSH PEDALS\nTO RELEASE", 2.3)
line((4, 62), (42, 62)); text(23, 71, "AIR\nCONTROL", 3)
item("pull", "air_defog", 23, 104, "DEFOG OR DEFROST: pull for air on the windscreen", look="tee_s", pos=["OFF", "ON"], start=0, travel=.030, across=True); text(23, 129, "DEFOG OR\nDEFROST", 2.4)
item("pull", "air_cabin", 23, 168, "CABIN AIR: pull for air at your feet", look="tee_s", pos=["OFF", "ON"], start=0, travel=.030, across=True); text(23, 192, "CABIN AIR", 2.4)

# --- LOW CONSOLE between the seats ------------------------------------------------------------------------------------------
LA, RA = 4, 158
BW = 148


def low(id, side, v, h, name="", **kw):
    return lo(id, side, v, BW, h, name, width=LW_, **kw)


def lowbox(id, u, v, w, h, name, **kw):
    return low(id, u, v, h, name, **kw)


low("vor", RA, 6, 60, "VOR radio")
cur()["boxes"].append((74, 18, 40, 13)); screen("vor_scr", 74, 18, 36, 10, "VOR frequency; the base's is 112.30", REG(268, 292, 80, 22))
knob("vor_vol", 14, 18, "VOR volume", .5, 6, "black", None, None); knob("mb_vol", 134, 18, "MARKER BEACON volume", .5, 6, "black", None, None); text(14, 8, "VOL", 2.2); text(134, 8, "MB VOL", 2.2)
rotary("vor_mhz", 48, 42, "VOR whole megahertz", [str(k) for k in range(108, 118)], 4, -135, 30, 8, "black", hide=True); rotary("vor_dec", 100, 42, "VOR decimals", [f".{k * 10:02d}" for k in range(10)], 3, -135, 30, 8, "black", hide=True)
toggle("vor_pwr", 16, 42, "VOR RECEIVER", ["ON", "OFF"], 1, size=2.4, gap=9); toggle("mb_sens", 132, 42, "MARKER BEACON sensing", ["HI", "LO"], 1, size=2.4, gap=9); text(74, 53, "VOR", 2.6)
low("adf", RA, 70, 72, "ADF radio")
cur()["boxes"].append((84, 16, 46, 13)); screen("adf_scr", 84, 16, 42, 10, "ADF frequency; the base's beacon is 602", REG(352, 292, 84, 22))
rotary("adf_mode", 30, 40, "ADF RECEIVER", ["OFF", "ADF", "ANT", "TEST"], 0, -110, 50, 10, "pointer", size=2.4); text(8, 60, "ADF", 2.6)
for _k in range(3):
    for _s, _t in ((-1, "UP"), (1, "DN")):
        button(f"adf_{'ud'[_s > 0]}{_k}", 66 + _k * 20, 48 + _s * 8, "ADF: " + ("hundreds", "tens", "units")[_k] + (" up" if _s < 0 else " down"), 14, 12, _t, None, col=KEY)
knob("adf_vol", 132, 46, "ADF volume", .5, 6.5, "black", "VOL", None)
low("tacan", RA, 146, 74, "TACAN")
cur()["boxes"].append((66, 22, 40, 15)); screen("tcn_scr", 66, 22, 36, 12, "TACAN channel; the base's is 26X", REG(440, 292, 72, 24)); text(66, 8, "CHANNEL", 2.4)
rotary("tcn_10", 26, 40, "TACAN channel, tens", [str(k) for k in range(13)], 2, -150, 25, 9, "pointer", hide=True); rotary("tcn_1", 84, 52, "TACAN channel, units", [str(k) for k in range(10)], 6, -135, 30, 9, "pointer", hide=True)
rotary("tcn_mode", 122, 46, "TACAN: bearing and distance to the base", ["OFF", "REC", "T/R", "A/A"], 0, -90, 45, 9, "black", size=2.3); lamp("TCN_T", 54, 52, 9, 7, "TST", RED_, "TACAN test", 2.6); text(26, 62, "TACAN", 2.8)
low("ins", RA, 224, 76, "INS power")
text(74, 11, "INS POWER", 3); tog("ins1", 46, 44, "INERTIAL NAVIGATION 1: feeds the navigation computer", ["ON", "OFF"], 1, "NO.1", size=2.7, gap=12); tog("ins2", 102, 44, "INERTIAL NAVIGATION 2", ["ON", "OFF"], 1, "NO.2", size=2.7, gap=12)
low("fstva", RA, 304, 77, "FSTVA")
dial("fstva", 40, 40, 22, "FSTVA meter: strength of the set you talk on", ((0, -90), (10, 90)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("", "FSTVA"))
rotary("fstva_sel", 110, 42, "FSTVA: copilot's or pilot's set", ["COPILOT", "PILOT"], 1, -40, 80, 10, "pointer", size=2.4); text(110, 12, "FSTVA", 2.8)
low("trim", RA, 385, 86, "Emergency engine trim")
cur()["stripes"].append((74, 47, 84, 54)); cur()["boxes"].append((74, 47, 66, 44)); text(74, 10, "EMERG ENG TRIM", 3)
for _k, _u in (("1", 15), ("2", 133)):
    item("lever", "etrim_m" + _k, _u, 40, f"ENGINE {_k} TRIM: AUTO with the cover down, MANUAL with it up", look="cover", pos=["AUTO", "MANUAL"], start=0, swing=(0, -100)); text(_u, 74, "MANUAL", 2.4)
for _k, _u in (("1", 57), ("2", 91)):
    tog("etrim" + _k, _u, 50, f"ENGINE {_k} by hand: more or less (its cover up)", ["INC", "", "DECR"], 1, _k, size=2.4, gap=10, spring=(0, 2))
ics("ics_e", "Flight engineer's", lowbox, RA, 476)

low("vhf", LA, 6, 108, "VHF radio")
cur()["boxes"].append((52, 14, 78, 13)); screen("vhf_scr", 52, 14, 72, 10, "VHF radio: the frequency, or what you type", REG(404, 268, 144, 22))
for _k, _s in enumerate(("1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "ENT")):
    button("vhf_" + _s.lower(), 66 + (_k % 3) * 20, 34 + (_k // 3) * 18, f"VHF radio {_s}", 15, 13, _s, None, col=(196, 196, 186))
rotary("vhf_mode", 26, 82, "VHF RADIO", ["OFF", "T/R", "D/F"], 0, -50, 50, 9, "pointer", size=2.4); rotary("vhf_pre", 26, 46, "VHF: what you type, or a stored one", ["MAN", "PRE"], 0, -40, 80, 8, "pointer", size=2.4); knob("vhf_vol", 130, 14, "VHF volume", .6, 6, "black", None, None); text(134, 26, "VOL", 2.3); text(26, 102, "VHF", 2.8)
low("uhf", LA, 118, 128, "UHF radio")
cur()["boxes"].append((78, 20, 52, 14)); screen("uhf_scr", 78, 20, 48, 11, "UHF frequency", REG(268, 316, 96, 22)); text(78, 8, "FREQ (MHz)", 2.4)
knob("uhf_vol", 26, 20, "UHF volume", .6, 7, "black", "VOL", None); tog("uhf_sq", 132, 26, "UHF SQUELCH", ["ON", "OFF"], 0, "SQ", size=2.3, gap=9)
for _k, (_n, _p, _s) in enumerate((("tens", ["22", "23", "24", "25", "26", "27", "28", "29", "30", "31", "32", "33", "34", "35", "36", "37", "38", "39"], 3), ("units", [str(k) for k in range(10)], 1), ("tenths", [str(k) for k in range(10)], 4), ("hundredths", ["00", "25", "50", "75"], 0))):
    rotary(f"uhf_{_k}", 34 + _k * 27, 52, "UHF " + _n, _p, _s, -153, 306 / max(1, len(_p) - 1) if len(_p) > 4 else 60, 8, "black", hide=True)
rotary("uhf_mode", 124, 98, "UHF RADIO", ["OFF", "MAIN", "BOTH", "ADF"], 0, -75, 45, 9, "pointer", size=2.3); rotary("uhf_sel", 24, 98, "UHF: dialled, preset or guard", ["MNL", "PRE", "GRD"], 0, -50, 50, 9, "pointer", size=2.3)
rotary("uhf_pre", 74, 97, "UHF PRESET CHANNEL", [str(k) for k in range(1, 21)], 0, -171, 18, 13, "black", hide=True); text(74, 118, "CHAN", 2.3); text(10, 118, "UHF", 2.8)
low("hf", LA, 250, 110, "HF radio")
cur()["boxes"].append((84, 19, 74, 14)); screen("hf_scr", 84, 19, 70, 11, "HF frequency", REG(368, 316, 140, 22)); text(84, 8, "FREQ (MHz)", 2.4)
knob("hf_vol", 20, 22, "HF volume", .5, 7, "black", "VOL", None); rotary("hf_mode", 34, 72, "HF RADIO", ["OFF", "USB", "AME", "TEST"], 0, -110, 45, 10, "pointer", size=2.4)
rotary("hf_chan", 84, 72, "HF CHANNEL", ["1", "2", "3", "4", "5", "6"], 0, -100, 40, 10, "pointer", size=2.4); knob("hf_sq", 126, 72, "HF squelch", .4, 7, "black", "SQ", None); text(84, 50, "CHAN", 2.3); text(126, 100, "HF", 3)
low("steer", LA, 364, 200, "Steering control")
text(84, 12, "STEERING CONTROL", 3.6); tog("swivel", 24, 52, "SWIVEL: aft wheels steered, free, or locked straight", ["STEER", "UNLOCK", "LOCK"], 2, "SWIVEL", size=2.5, gap=13)
knob("steer", 76, 122, "STEERING: turns the right aft wheel (SWIVEL at STEER)", .5, 36, "bar", None, None); text(26, 88, "LEFT", 3.4); text(126, 88, "RIGHT", 3.4)
lamp("PWRST", 124, 48, 14, 9, "ON", GRN, "Power steering works", 3.4); text(124, 36, "POWER", 2.4)
low("blank_l", LA, 568, 220, "", base=(66, 66, 67)); low("blank_r", RA, 568, 220, "", base=(66, 66, 67))

# the ignition lock, in the low console's side towards the pilot
_k = D(1.060, -.345)
panel("key_p", 44, 48, (.1552, _k[1], _k[2]), 90, 90, light="CONSOLE", base=BASE, thick=3)
text(22, 5, "ENGINE IGNITION", 2.2); item("rotary", "ign_key", 22, 26, "ENGINE IGNITION lock: the key", pos=["OFF", "ON"], start=0, degs=[0, 60], r=9, look="black", z=0); text(8, 38, "OFF", 2.6); text(37, 18, "ON", 2.6)

# --- OVERHEAD: v runs forward, from its aft edge ------------------------------------------------------------------------------
OW, OL = 470, 555
SCALE[0] = 1.2
FRONT, AFT = (1.265, .985), (1.790, 1.165)


def over(id, col, v, h, name="", lift=.004, light="OVERHEAD", w=148, u0=None, **kw):
    a, b = D(*AFT), D(*FRONT)
    f = v / OL
    t = math.atan2(a[2] - b[2], a[1] - b[1])
    n = (-math.sin(t), math.cos(t))                        # out of the panel, down into the cockpit
    u = 5 + col * 156 if u0 is None else u0
    at = ((u - OW / 2) / 1000, a[1] + (b[1] - a[1]) * f + n[0] * lift, a[2] + (b[2] - a[2]) * f + n[1] * lift)
    return panel(id, w, h, at, math.degrees(math.atan2(a[2] - b[2], a[1] - b[1])), name=name, light=light, thick=lift * 1000, base=BASE, res=2.6, **kw)


WIPE = ["PARK", "OFF", "SLOW", "MED", "FAST"]
over("ov_ralt", 0, 74, 74, "Radar altimeter light", w=98, u0=52)
text(50, 10, "RAD ALT", 2.8); knob("ra_dim_c", 50, 40, "Copilot's radar altimeter lamps: brightness", .8, 11, "grey", None, ("DIM", "BRT"))
over("ov_ltg", 0, 154, 82, "Overhead and dome lights")
knob("lt_over", 28, 42, "OVERHEAD PANEL LIGHTS", 0, 11, "grey", None, ("OFF", "BRT")); text(30, 70, "OVERHEAD PANEL\nLIGHTS", 2.2); knob("lt_dome", 122, 42, "DOME LIGHTS", .6, 11, "grey", None, ("OFF", "BRT")); text(122, 70, "DOME LIGHTS", 2.2)
tog("lt_pos", 60, 40, "POSITION LIGHTS", ["DIM", "OFF", "BRT"], 1, "POSITION\nLIGHTS", size=2.1, gap=10); tog("dome", 90, 40, "DOME SELECT: off is the knob beside it", ["WHITE", "", "RED"], 2, "DOME\nSELECT", size=2.1, gap=10)
over("ov_cl", 0, 240, 130, "Copilot's lighting")
knob("lt_cplt", 32, 32, "COPILOT FLIGHT INSTRUMENT LIGHTS", 0, 11, "grey", None, ("OFF", "BRT")); text(34, 58, "COPILOT FLT\nINST LTS", 2.2); knob("lt_cons", 116, 32, "CONSOLE LIGHTS", 0, 11, "grey", None, ("OFF", "BRT")); text(116, 57, "CONSOLE LTS", 2.2)
tog("slt_c", 74, 44, "COPILOT'S SEARCHLIGHT CONTROL: retracted, or his hand switch", ["RETR", "ON"], 0, "CO-PLT\nSLT CONT", size=2.1, gap=10); line((4, 72), (144, 72))
tog("lt_exit", 34, 104, "EMERGENCY EXIT LIGHTS", ["DISARM", "TEST", "ARM"], 0, "EMER EXIT LTS", size=2.2, gap=11); knob("lt_form", 112, 96, "FORMATION LIGHTS", 0, 11, "grey", None, ("OFF", "BRT")); text(112, 121, "FORMATION LTS", 2.2)
over("ov_heat", 0, 374, 102, "Heater, troop signals, copilot's wiper")
line((62, 4), (62, 98)); line((62, 44), (144, 44))
button("heat_start", 22, 18, "HEATER START: hold it a moment", 9, 9, None, None, "round", (170, 34, 28)); text(22, 6, "HEATER START", 2.0); tog("vent", 22, 46, "VENT BLOWER, and the HEATER", ["OFF", "BLOWER", "HEATER"], 0, None, size=2.0, gap=10); knob("heat_t", 26, 80, "CABIN TEMPERATURE", .4, 10, "grey", None, ("COOL", "WARM"))
lamp("JUMP_G", 76, 16, 10, 9, None, GRN, "TROOP LIGHT green: go"); lamp("JUMP_R", 76, 32, 10, 9, None, RED_, "TROOP LIGHT red: wait"); tog("jump", 98, 24, "TROOP SIGNAL LIGHTS in the cabin", ["GREEN", "OFF ", "RED"], 1, None, size=2.0, gap=11)
cur()["stripes"].append((130, 24, 28, 38)); tog("alarm", 130, 26, "TROOP ALARM bell", ["OFF", "ON"], 0, None, size=2.0, gap=11); text(130, 7, "TROOP ALARM", 2.2, "box")
rotary("wiper_c", 104, 80, "COPILOT'S WINDSCREEN WIPER", WIPE, 0, -80, 40, 10, "pointer", size=2.1); text(104, 50, "WINDSHIELD WIPER", 2.1)
over("ov_elec", 0, 480, 72, "Electrical power")
text(8, 36, "E\nL\nE\nC\nT", 2.6)
toggle("batt", 38, 20, "BATTERY", ["OFF", "ON"], 0, tip="red", size=2.2, gap=10); text(38, 5, "BATT", 2.6); toggle("apu", 112, 20, "APU: START for two seconds, then it falls back to RUN", ["OFF", "RUN", "START"], 0, spring=(2,), tip="red", size=2.2, gap=10); text(112, 5, "APU", 2.6)
for _k, (_id, _s) in enumerate((("gen1", "GEN 1"), ("gen2", "GEN 2"), ("gen_apu", "GEN APU"))):
    toggle(_id, 38 + _k * 37, 54, _s.replace("GEN APU", "APU GENERATOR").replace("GEN ", "GENERATOR "), ["TEST", "OFF ", "ON"], 1, size=2.1, gap=10); text(38 + _k * 37, 38.5, _s, 2.4)

over("ov_hsel", 1, 5, 68, "Hoist system select")
text(74, 10, "HOIST SYSTEM SELECT", 2.7); toggle("hoist_sel", 74, 40, "HOIST: the one inside, or an outside one", ["INTERNAL", "EXTERNAL"], 0, size=2.4, gap=12)
over("ov_jett", 1, 77, 96, "Fuel jettison")
text(74, 8, "FUEL JETT", 2.8); text(24, 8, "L", 3); text(124, 8, "R", 3)
for _s, _u in (("l", 26), ("r", 122)):
    cur()["stripes"].append((_u, 60, 34, 62)); item("lever", "jett_" + _s, _u, 62, "FUEL JETTISON, " + {"l": "left", "r": "right"}[_s] + " main tank: its red cover keeps it shut", look="cover", pos=["NORM", "OPEN"], start=0, swing=(0, -100)); lamp("JETT_" + _s.upper(), _u, 20, 9, 7, None, AMB, "FUEL JETTISON valve open")
for _k, _s in enumerate(("VALVE OPEN", "NORM", "EXTEND", "OPEN")):
    text(74, 22 + _k * 18, _s, 2.3)
over("ov_fuel", 1, 177, 112, "Fuel control")
text(74, 7, "FUEL", 2.9); text(28, 9, "ENG 1", 2.4); text(120, 9, "ENG 2", 2.4)
for _s, _u, _e in (("l", 28, "left"), ("r", 120, "right")):
    line((_u + 14, 18), (_u - 22, 18), (_u - 22, 98), (_u + 14, 98), (_u + 14, 18), w=.35)
    for _q, _v in (("aft", 36), ("fwd", 78)):
        tog(f"fp_{_s}_{_q}", _u, _v, f"FUEL PUMP, {_e} main tank, {'aft' if _q == 'aft' else 'forward'}", ["OFF", "ON"], 0, _q.upper(), size=2.1, gap=9)
line((44, 36), (106, 36)); text(28, 105, "L TANK", 2.4); text(120, 105, "R TANK", 2.4)
tog("xfeed", 74, 38, "CROSSFEED: either tank feeds both engines when it is open", ["CLOSE", "OPEN"], 0, "X FEED", size=2.3, gap=10); tog("refuel", 74, 82, "REFUEL STATION", ["OFF", "ON"], 0, "REFUEL STA", size=2.2, gap=9)
over("ov_start", 1, 293, 66, "Engine start")
text(8, 33, "S\nT\nA\nR\nT", 2.5); text(74, 8, "STARTER ON", 2.3)
for _k, _u, _l in (("1", 34, 60), ("2", 116, 90)):
    toggle("st" + _k, _u, 34, f"ENGINE {_k} START: MTR turns it, START lights it (spring back to MTR)", ["OFF", "MOTOR", "START"], 0, spring=(2,), size=2.2, gap=13, tip="white"); text(_u, 10, "ENGINE " + _k, 2.4); lamp("ST" + _k, _l, 24, 12, 12, None, (1, .55, .15), f"STARTER {_k} turns")
over("ov_cond", 1, 363, 144, "Engine condition")
text(74, 9, "ENG COND", 3.2); text(36, 20, "ENG 1", 2.8); text(112, 20, "ENG 2", 2.8)
for _k, _u in (("1", 65), ("2", 83)):
    item("lever", "ecl" + _k, _u, 78, f"ENGINE CONDITION LEVER {_k}: STOP, GROUND idle, FLIGHT", look="cond", pos=["STOP", "GROUND", "FLIGHT"], start=0, swing=(-20, 0, 20), side=-1 if _k == "1" else 1)
for _u, _an in ((14, "mm"), (134, "mm")):
    text(_u, 44, "STOP", 2.6, None, 0, _an); text(_u, 78, "GROUND", 2.6, None, 0, _an); text(_u, 112, "FLIGHT", 2.6, None, 0, _an)
text(74, 134, "ROTOR SPEED IS GOVERNED IN FLIGHT", 2.0)
over("ov_epwr", 1, 511, 40, "Emergency power")
text(74, 6, "EMERGENCY POWER", 2.5)
for _k, _u, _l in (("1", 54, 20), ("2", 94, 128)):
    toggle("epwr" + _k, _u, 24, f"EMERGENCY POWER, engine {_k}: lets it run hotter", ["OFF", "ON"], 0, tip="wide", hide=True); lamp("EPWR" + _k, _l, 20, 16, 8, "EMER", AMB, f"Engine {_k} on emergency power", 3.2); text(_l, 32, f"NO.{_k} ENG", 2.2)

over("ov_pl", 2, 5, 145, "Pilot's lighting")
text(6, 74, "L\nI\nG\nH\nT\nI\nN\nG", 2.7); knob("lt_centre", 36, 32, "CENTRE SECTION INSTRUMENT LIGHTS", 0, 11.5, "grey", None, ("OFF", "BRT")); text(40, 60, "CTR SECT INST LTS", 2.1); knob("lt_pilot", 122, 32, "PILOT FLIGHT INSTRUMENT LIGHTS", 0, 11.5, "grey", None, ("OFF", "BRT")); text(114, 60, "PILOT FLT INST LTS", 2.1)
text(79, 7, "ANTI-COLL LTS", 2.3); toggle("anti_top", 68, 32, "ANTI-COLLISION light, top", ["OFF", "ON"], 0, size=2.0, gap=10); toggle("anti_bot", 90, 32, "ANTI-COLLISION light, bottom", ["OFF", "ON"], 0, size=2.0, gap=10); text(68, 13, "TOP", 2.1); text(90, 13, "BOT", 2.1)
line((12, 68), (144, 68)); tog("slt_p", 22, 108, "PILOT'S SEARCHLIGHT CONTROL: retracted, or the switches on the thrust lever", ["RETR", "ON"], 0, "PLT SLT\nCONT", size=2.1, gap=11); bracket(38, 102, 77, 4, "FLOOD LTS", 2.2)
for _k, (_id, _s, _n) in enumerate((("fl_cons", "CONSOLE", "console"), ("fl_inst", "INST\nPNL", "instrument panel"), ("fl_over", "OVHD\nPNL", "overhead panel"))):
    tog(_id, 48 + _k * 22, 108, f"FLOOD LIGHTS on the {_n}", ["OFF", "ON"], 0, _s, size=1.95, gap=11)
knob("lt_flood", 126, 106, "FLOOD LIGHTS brightness", .6, 10.5, "grey", None, ("OFF", "BRT")); text(126, 131, "FLOOD LTS", 2.2)
over("ov_wipe", 2, 154, 70, "Pilot's wiper")
text(50, 6, "WINDSHIELD WIPER", 2.3); rotary("wiper_p", 48, 42, "PILOT'S WINDSCREEN WIPER", WIPE, 0, -80, 40, 12, "pointer", size=2.2); text(114, 10, "RAD ALT", 2.5); knob("ra_dim_p", 114, 38, "Pilot's radar altimeter lamps: brightness", .8, 10, "grey", None, ("DIM", "BRT"))
over("ov_ice", 2, 228, 70, "Anti-ice")
text(6, 35, "A\nN\nT\nI\n \nI\nC\nE", 2.2); bracket(18, 82, 8, 4, "WINDSHIELD", 2.3)
for _k, (_id, _s, _n) in enumerate((("ws_c", "CPLT", "copilot's side"), ("ws_m", "CTR", "centre"), ("ws_p", "PLT", "pilot's side"))):
    tog(_id, 26 + _k * 24, 42, f"WINDSCREEN HEAT, {_n}", ["OFF", "ON"], 0, _s, size=2.1, gap=11)
tog("pitot", 104, 42, "PITOT HEAT", ["OFF", "ON"], 0, "PITOT", size=2.1, gap=11); tog("eng_ice", 130, 42, "ENGINE ANTI-ICE: costs some power", ["OFF", "ON"], 0, "ENG", size=2.1, gap=11)
over("ov_hoist", 2, 302, 80, "Hoist")
text(6, 40, "H\nO\nI\nS\nT", 2.6); cur()["stripes"].append((28, 44, 30, 58)); text(28, 8, "CABLE\nCUTTER", 2.1); item("lever", "cable_cut", 28, 46, "HOIST CABLE CUTTER", look="cover", pos=["DOWN", "FIRED"], start=0, swing=(0, -100))
rotary("hoist", 78, 46, "HOIST: cable out or in", ["OUT", "OFF", "IN"], 1, -75, 75, 12, "pointer", size=2.3); text(78, 14, "HOIST", 2.6); tog("hoist_m", 126, 46, "HOIST MASTER", ["REMOTE", "OFF ", "PILOT"], 1, "HOIST\nMASTER", size=2.0, gap=12)
over("ov_hook", 2, 386, 84, "Cargo hooks")
text(6, 42, "H\nO\nO\nK", 2.6); tog("hook_m", 24, 46, "CARGO HOOK MASTER", ["RESET", "OFF ", "ARM"], 1, "MASTER", size=2.1, gap=12); text(48, 9, "HOOK\nLOADED", 2.0); lamp("HOOK_F", 48, 28, 11, 9, "FWD", GRN, "FORWARD HOOK LOADED", 2.8); lamp("HOOK_A", 48, 48, 11, 9, "AFT", GRN, "AFT HOOK LOADED", 2.8)
rotary("hook_sel", 88, 48, "CARGO HOOK SELECT: which hooks open", ["FWD", "MID", "AFT", "TANDEM", "ALL"], 1, -120, 48, 11, "pointer", size=2.1); cur()["stripes"].append((130, 46, 30, 62)); text(130, 8, "EMERG REL", 2.2); item("lever", "hook_emer", 130, 48, "EMERGENCY RELEASE of every hook", look="cover", pos=["OFF", "RELEASE"], start=0, swing=(0, -100))
over("ov_hyd", 2, 474, 78, "Hydraulics")
text(5, 39, "H\nY\nD", 2.6); toggle("pxfr1", 28, 24, "POWER TRANSFER 1: the APU's pressure into flight control system 1", ["OFF", "ON"], 0, size=2.1, gap=9.5); toggle("pxfr2", 62, 24, "POWER TRANSFER 2: the APU's pressure into flight control system 2", ["OFF", "ON"], 0, size=2.1, gap=9.5); text(28, 6, "PWR XFR 1", 2.2); text(62, 6, "PWR XFR 2", 2.2)
toggle("fltc", 126, 26, "FLIGHT CONTROL HYDRAULICS: both systems, or one alone", ["2 ON", "BOTH", "1 ON"], 1, size=2.1, gap=11); text(124, 6, "FLT CONTR", 2.2)
line((28, 40), (102, 40)); text(66, 40, " UTIL ", 2.2, "box"); item("lever", "brk_steer", 28, 58, "BRAKE AND STEERING pressure: its cover down is ON", look="cover", pos=["ON", "OFF"], start=0, swing=(0, -100)); tog("u_ramp", 64, 60, "RAMP pressure", ["OFF", "ON"], 1, None, size=2.0, gap=9.5); tog("u_level", 96, 60, "FLOOR LEVEL pressure", ["OFF", "ON"], 0, None, size=2.0, gap=9.5); text(80, 60, "RAMP    LEVEL", 1.9)
lamp("HYD_L1", 118, 62, 9, 8, None, GRN, "Flight control system 1 has pressure"); lamp("HYD_L2", 136, 62, 9, 8, None, GRN, "Flight control system 2 has pressure"); text(127, 53, "FLT PRESS", 2.0)
SCALE[0] = 1.0

# --- the pilot's thrust lever ----------------------------------------------------------------------------------------------------
_pan = D(1.55, -.170, .55)
LEVER = Collective((.245, _pan[1] - .12, _pan[2]), (.245, _pan[1] + .22, _pan[2] + .12))
HW, HH = 132, 62
SCALE[0] = 1.1
panel("thrust", HW, HH, LEVER.on(-.054, .118, .036), LEVER.tilt, light="CONSOLE", thick=4, base=(44, 44, 46), rides="collective", shape=[(6, 0), (84, 0), (128, 16), (132, 24), (122, 52), (70, 62), (4, 50), (0, 44)])
for _k, _u in (("1", 16), ("2", 36)):
    toggle("beep" + _k, _u, 27, f"ENGINE BEEP TRIM {_k}: rotor speed up or down a little", ["INC", "", "DEC"], 1, spring=(0, 2), tip="red", hide=True)
text(26, 6, "RPM INCREASE", 2.2); text(14, 12, "NO.1 2", 2.2); text(26, 45, "RPM DECREASE", 2.2); line((47, 4), (47, 54)); text(66, 7, "SEARCH LIGHT", 2.2); text(64, 53, "RETRACT", 2.0); line((86, 4), (86, 56))
toggle("slt_fil", 98, 30, "SEARCHLIGHT lamp", ["ON", "OFF"], 1, tip="red", size=2.0, gap=10); toggle("hoist_h", 116, 33, "HOIST: cable out or in", ["OUT", "", "IN"], 1, spring=(0, 2), size=2.0, gap=9)
SCALE[0] = 1.0

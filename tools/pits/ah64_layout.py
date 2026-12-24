"""Every panel, switch, knob, lamp and gauge of the AH-64A's rear (pilot's) cockpit, as data (see sheet.py).

Laid out off the drawings in the Army's own operator's manual of 1984, TM 55-1520-238-10: the instrument
panel is its figure 2-9, where P(x, y) turns a point of the page (150 dots to the inch) into the
panel's millimetres; the consoles are figure 2-11, and every box has its own figure. The page is flat and
the real cockpit is not, so the right end of the panel stands a little further out than drawn.
"""
import math
import re
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text
from levers import Collective

LIGHTS = ["", "INST", "LCSL", "RCSL", "ENGINE", "GRIP"]
BASE = (40, 41, 43)
KEY = (30, 31, 33)

# --- INSTRUMENT PANEL: 30 mm behind the plain one of tools/ah64/ah64_cockpit.py ------------------------------------
PC, LEAN = (0.0, 1.81, 1.93), math.radians(18)
TILT = 72
S = 1.04                                                   # millimetres to a dot of the page
P = lambda x, y: ((x - 562) * S + (34 if x > 815 else 0), (y - 496) * S)      # noqa: E731


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel: millimetres from its middle, v down, standing `lift` metres proud."""
    a, b = u / 1000, -v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, at, w, h, name="", light="INST", lift=.006, base=BASE, **kw):
    """A unit's own plate, its middle at the page's `at`. Millimetres inside run from the plate's middle."""
    u, v = P(*at)
    panel(id, w, h, on_panel(u - w / 2, v - h / 2, lift), TILT, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


SHEET = (768, 576)
REG = lambda x, y, w, h: (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])      # noqa: E731
SCALE[0] = 1.15

# the master caution and warning panel, up in the shade's rear edge
G = inst("master", (562, 299), 164, 24, "Master caution and warning", light="", base=(22, 22, 23), lift=.05)
button("p_mc", *G(-72, 0), "MASTER CAUTION: press to answer it", 15.5, 17, "MASTER\nCAUTION", "MC", col=(20, 20, 20), glow=AMB)
for _i, (_id, _s) in enumerate((("LOW_RPM", "LOW\nRPM\nROTOR"), ("FIRE_APU", "FIRE\nAPU"), ("ENG1_OUT", "ENGINE\n1\nOUT"), ("CHOP", "ENGINE\nCHOP"), ("ENG2_OUT", "ENGINE\n2\nOUT"), ("HIGH_RPM", "HIGH\nRPM\nROTOR"), ("BUCS", "BUCS\nFAIL"))):
    lamp(_id, *G(-54 + _i * 18, 0), 15.5, 17, _s, RED_, _s.replace("\n", " "), 3.4)
button("press_test", *G(72, 0), "PRESS TO TEST: every warning light must come on", 15.5, 17, "PRESS\nTO\nTEST", None, col=(20, 20, 20))
# the standby compass on the shade
panel("compass", 62, 56, on_panel(-120 - 31, -256, .035), 78, light="INST", base=(26, 26, 27), thick=26)
item("compass", "mag", 31, 25, "Standby magnetic compass", r=20); text(31, 52, "N 01  E 91  S 180  W 270", 1.8)

# fire handles and the bottle switch
for _i, _x in ((1, 391), (2, 456)):
    G = inst(f"fire{_i}", (_x, 345), 52, 20)
    item("pull", f"fire_t{_i}", *G(0, 0), f"ENG {_i} FIRE PULL: cuts that engine's fuel and points the bottles at it", look="fhandle", pos=["IN", "OUT"], start=0, travel=.022, lamp=f"T{_i}", face=f"fh{_i}")
G = inst("firebtl", (366, 368), 62, 26, "Fire bottles")
cur()["stripes"].append((*G(0, 0), 58, 23)); cur()["boxes"] += [(*G(0, -8.6), 20, 5), (*G(-17, 2), 10, 6), (*G(17, 2), 10, 6)]
toggle("fire_btl", *G(0, 2), "FIRE BTL: PRI or RES bottle into the engine whose FIRE handle is out", ["PRI", "", "RES"], 1, side=True, spring=(0, 2), hide=True); text(*G(0, -8.6), "FIRE BTL", 2.6); text(*G(-17, 2), "PRI", 2.6); text(*G(17, 2), "RES", 2.6)

# engine gauges: columns of small lamps with numbers under them
EW, EH = 47, 100
_f = lambda cal, x: next(a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]) for a, b in zip(cal, cal[1:]) if x <= b[0])      # noqa: E731


def columns(G, title, unit, h, top, cal, marks, tapes, size=2.3, mid=0.0, digits_at=None):
    """A gauge with its name, its scale down the middle and a lit column for each reading."""
    text(*G(0, top - h / 2 - 8.5), title, 3.4); text(*G(0, top - h / 2 - 4.6), unit, 2.1)
    for _x, _s in marks:
        text(*G(mid, top + h / 2 - h * _f(cal, _x)), _s, size)
    for _id, _x, _nm, _bands, _low in tapes:
        tape(_id, *G(_x, top), 6, h, cal, _bands, _nm, None, 30, _low)


TGT = ((0, 0), (400, .13), (1000, 1)); TQ = ((0, .03), (30, .11), (50, .256), (70, .39), (90, .537), (100, .713), (110, .817), (120, .89), (130, 1))
NG = ((0, 0), (60, .13), (70, .28), (80, .43), (90, .58), (100, .725), (105, .905), (110, .95), (120, 1))
NP = ((0, 0), (20, .06), (40, .125), (70, .25), (80, .40), (90, .565), (94, .63), (100, .715), (104, .78), (110, .875), (120, 1))
OIL = ((0, 0), (20, .09), (30, .33), (60, .53), (100, .72), (140, .855), (180, 1)); LBS = ((0, 0), (200, .158), (400, .316), (600, .467), (800, .62), (1000, .77), (1050, .83), (1150, .89), (1450, 1))
TB = ((0, 805, GRN), (805, 867, AMB), (867, 2000, RED_))
G = inst("tgt", (348, 428), EW, EH, "Turbine gas temperature", light="ENGINE")
columns(G, "TGT", "\u00b0C x 100", 68, 2, TGT, [(_x * 100, str(_x)) for _x in (0, 4, 5, 6, 7, 8, 9, 10)], [(f"tgt{_i}", (-13, 13)[_i - 1], f"Engine {_i} turbine gas temperature, C", TB, None) for _i in (1, 2)])
for _i, _x in ((1, -11.5), (2, 11.5)):
    digits(f"tgtd{_i}", *G(_x, 42), (2, 1, 0), f"tgt{_i}_dig", 4.4, 6.6, GRN, f"Engine {_i} TGT")
G = inst("torque", (396, 428), EW, EH, "Torque", light="ENGINE")
columns(G, "TORQUE", "%", 68, 2, TQ, [(_x, str(_x)) for _x in (0, 30, 50, 70, 90, 100, 110, 120, 130)], [(f"tq{_i}", (-13, 13)[_i - 1], f"Engine {_i} torque, per cent", ((0, 100, GRN), (100, 200, RED_)), None) for _i in (1, 2)])
for _s, _v in (("C", 122), ("S", 110)):
    for _x in (-20, 20):
        text(*G(_x, 36 - 68 * _f(TQ, _v)), _s, 2.8)
for _i, _x in ((1, -11.5), (2, 11.5)):
    digits(f"tqd{_i}", *G(_x, 42), (2, 1, 0), f"tq{_i}_dig", 4.4, 6.6, GRN, f"Engine {_i} torque")
G = inst("fuelq", (299, 533), EW, EH, "Fuel quantity", light="ENGINE")
columns(G, "FUEL", "LB x 10", 68, 1, LBS, [(_x * 10, str(_x)) for _x in (0, 20, 40, 60, 80, 100, 115, 145)], [("fuel1", -13, "Forward fuel cell, pounds", ((0, 100, RED_), (100, 200, AMB), (200, 1500, GRN)), None), ("fuel2", 13, "Aft fuel cell, pounds", ((0, 100, RED_), (100, 200, AMB), (200, 1500, GRN)), None)])
text(*G(-13, 38), "FWD", 2.2); text(*G(13, 38), "AFT", 2.2); text(*G(-13, 44.5), "TOTAL", 2.2); digits("fuelt", *G(8, 44.5), (2, 1, 0), "fuel_ten", 4.4, 6.4, GRN, "Total fuel, tens of pounds")
G = inst("ngs", (347, 533), EW, EH, "Gas generator speed", light="ENGINE")
columns(G, "Ng", "RPM %", 68, 2, NG, [(_x, str(_x)) for _x in (0, 60, 70, 80, 90, 100, 105, 120)], [(f"ng{_i}", (-13, 13)[_i - 1], f"Engine {_i} gas generator speed, per cent", ((0, 63, RED_), (63, 99, GRN), (99, 102, AMB), (102, 200, RED_)), 63) for _i in (1, 2)])
for _i, _x in ((1, -11.5), (2, 11.5)):
    digits(f"ngd{_i}", *G(_x, 42), (2, 1, 0), f"ng{_i}_dig", 4.4, 6.6, GRN, f"Engine {_i} Ng")
G = inst("rpm", (395, 533), EW, EH, "Engine and rotor speed", light="ENGINE")
_nb = ((0, 94, RED_), (94, 98, AMB), (98, 100.9, GRN), (100.9, 104, AMB), (104, 200, RED_))
columns(G, "ENG-RTR", "RPM %", 74, 4, NP, [(_x, str(_x)) for _x in (0, 20, 40, 70, 80, 90, 94, 100, 104, 110, 120)], [("np1", -16, "Engine 1 power turbine speed, per cent", _nb, 94), ("nr", -6.5, "Rotor speed, per cent", ((0, 94, RED_), (94, 104, GRN), (104, 200, RED_)), 94), ("np2", 3, "Engine 2 power turbine speed, per cent", _nb, 94)], 2.2, 15.5)
for _x, _s in ((-16, "Np1"), (-6.5, "Nr"), (3, "Np2")):
    text(*G(_x, 44.5), _s, 2.1)
G = inst("oilp", (437, 553), 36, 62, "Engine oil pressure", light="ENGINE")
columns(G, "ENG OIL", "PSI x 10", 38, 5, OIL, [(0, "0"), (20, "2"), (30, "3"), (60, "6"), (100, "10"), (140, "14"), (180, "18")], [(f"op{_i}", (-10.5, 10.5)[_i - 1], f"Engine {_i} oil pressure, psi", ((0, 22, RED_), (22, 28, AMB), (28, 100, GRN), (100, 120, AMB), (120, 200, RED_)), 22) for _i in (1, 2)], 2.0)
text(*G(-10.5, 27.4), "1", 2.2); text(*G(10.5, 27.4), "2", 2.2)
G = inst("insttest", (313, 449), 19, 60, "Engine instrument test", light="ENGINE")
toggle("inst_test", *G(0, -6), "Engine gauges: TST lights every segment, DGT OFF puts the numbers out", ["DGT OFF", "NORM", "TST"], 1, side=True, spring=(2,), hide=True)
text(*G(-5.8, -14), "DGT\nOFF", 1.7); text(*G(6, -14), "TST", 1.7); text(*G(0, 3.5), "NORM", 1.8); text(*G(0, -22), "AUX PWR", 1.8)
knob("inst_dim", *G(0, 14), "DIM: brightness of the engine gauges", .9, 5, "black", ends=None); text(*G(0, 23.5), "DIM", 2)
G = inst("xfer_l", (277, 470), 19, 19); lamp("FUEL_XFER", *G(0, 0), 14, 13, "FUEL\nXFER", GRN, "FUEL TRANSFER", 3.6)

# flight instruments
G = inst("asi", (455, 400), 74, 74, "Airspeed")
dial("asi", *G(0, 0), 32, "AIRSPEED", ((0, 0), (20, 14), (50, 72), (100, 150), (150, 218), (200, 286), (250, 345)), {50: "50", 100: "100", 150: "150", 200: "200", 250: "250"}, 10, 50, ("KNOTS",), arcs=((196, 200, (200, 30, 24)),), drive="ias")
G = inst("sai", (455, 477), 76, 76, "Standby attitude")
item("adi_ball", "sai", *G(0, -3), "STANDBY ATTITUDE", r=28, mesh=(18, 36), drive="sai_")
item("knob_pull", "sai_cage", *G(28, 28), "STANDBY ATTITUDE cage knob: pull and turn holds the ball still", r=6, start=1)
G = inst("vdu", (563, 411), 154, 176, "Video display unit", lift=.012, base=(33, 34, 35))
screen("vdu_scr", *G(0, -17), 104, 101, "VIDEO DISPLAY UNIT: the picture and flight symbols of the pilot or the gunner", REG(0, 0, 500, 486))
text(*G(-65, 45), "BRT", 2.2); knob("vdu_brt", *G(-65, 54), "VDU brightness", .85, 5.5, "grey", ends=None)
text(*G(65, 45), "CTRS", 2.2); knob("vdu_ctrs", *G(65, 54), "VDU contrast", .7, 5.5, "grey", ends=None)
text(*G(-24, 45), "ROLL", 2.2); knob("vdu_roll", *G(-24, 54), "ROLL trim of the horizon on the VDU", .5, 5.5, "grey", ends=None); text(*G(24, 45), "PITCH", 2.2); knob("vdu_pitch", *G(24, 54), "PITCH trim of the horizon on the VDU", .5, 5.5, "grey", ends=None)
rotary("vdu", *G(-46, 74), "VDU: off, a test picture, the pilot's picture or the gunner's", ["OFF", "TEST", "PLT", "CPG"], 0, -90, 45, 7, "pointer", size=2.2)
item("needle", "slip", *G(6, 72), "Slip", r=26, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.72, 0), drive="slip"); cur()["boxes"].append((*G(6, 72), 52, 11))
line(G(1.5, 66.8), G(1.5, 77.2)); line(G(10.5, 66.8), G(10.5, 77.2))
G = inst("hsi", (562, 548), 116, 98, "Horizontal situation")
item("hsi_card", "hsi", *G(0, 0), "HORIZONTAL SITUATION: compass, course and bearings", r=38)
item("needle", "hdg_bug", *G(0, 0), "Heading marker", r=38, length=1, look="bug", cal=((0, 0), (360, 360)), drive="hdg_bug")
item("needle", "course", *G(0, 0), "Course pointer", r=38, length=1, look="course", cal=((0, 0), (360, 360)), drive="course")
item("needle", "brg1", *G(0, 0), "No. 1 needle: the way to the base, from the Doppler", r=37, length=.98, look="tick", cal=((0, 0), (360, 360)), drive="brg1")
item("needle", "brg2", *G(0, 0), "No. 2 needle: the beacon the ADF is tuned to", r=37, length=.9, look="double_s", cal=((0, 0), (360, 360)), drive="brg2")
digits("dme", *G(-47, -38), (2, 1, 0), "dme10", 3.8, 6, (.9, .92, .85), "Distance to the base, tenths of a km"); text(*G(-47, -31), "KM", 2.1)
digits("crsd", *G(47, -38), (2, 1, 0), "course_dig", 3.8, 6, (.9, .92, .85), "Course set"); text(*G(47, -31), "COURSE", 2.1)
item("flag", "hsi_flag", *G(22, -43), "Compass: no power, or still aligning", w=13, h=7, legend="HDG", drive="hsi_flag")
knob("hdg_set", *G(-49, 39), "HDG: turns the heading marker", 0, 7, "grey", ends=None); text(*G(-49, 28), "HDG", 2.4); knob("crs_set", *G(49, 39), "CRS: turns the course pointer", 0, 7, "grey", ends=None); text(*G(49, 28), "CRS", 2.4)
G = inst("ralt", (679, 392), 74, 74, "Radar altimeter")
dial("ralt", *G(0, 0), 32, "RADAR ALTIMETER", ((0, 180), (200, 360), (1500, 490)), {0: "0", 50: "5", 100: "1", 200: "2", 500: "5", 1000: "10", 1500: "15"}, 0, 0, ("", "FT x 100"), drive="ralt")
digits("raltd", *G(11, 9), (3, 2, 1, 0), "ralt_dig", 4.0, 6.0, (1, .55, .15), "Radar altitude, feet")
lamp("LO", *G(-17, 1), 8, 5, "LO", AMB, "BELOW THE LOW SETTING", 3.6); lamp("HI", *G(-4, -16), 8, 5, "HI", AMB, "ABOVE THE HIGH SETTING", 3.6)
rotary("lo_set", *G(-29, 29), "LO SET: switches the radar altimeter on; its light comes on below this height", ["OFF", "30", "80", "200"], 0, -120, 45, 5.5, "black", hide=True); text(*G(-29, 20), "LO", 2.2)
rotary("hi_set", *G(29, 29), "HI SET: its light comes on above this height", ["500", "800", "1400"], 1, -60, 45, 5.5, "black", hide=True); text(*G(29, 20), "HI", 2.2)
G = inst("alt", (676, 472), 74, 74, "Barometric altimeter")
dial("alt", *G(0, 0), 32, "ALTIMETER, hundreds of feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt_100", length=.86)
window("alt_kft", *G(-8, 0), (2, 1, 0), "alt_drum", 4.4, 6.4); text(*G(8, 0), "00", 4.4); window("baro_w", *G(13, 9), (3, 2, 1, 0), "baro", 2.9, 4.2)
knob("baro", *G(-29, 29), "Altimeter setting", .5, 5, "black", ends=None)
G = inst("vsi", (675, 552), 74, 74, "Vertical speed")
dial("vsi", *G(0, 0), 32, "VERTICAL SPEED", ((-6, 92), (-4, 135), (-2, 190), (-1, 228), (0, 270), (1, 312), (2, 350), (4, 405), (6, 448)), {-4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, 0, 0, ("1000 FT/MIN",), drive="vvi")
G = inst("clock", (742, 553), 56, 56, "Clock")
dial("clock", *G(0, 0), 23, "Clock: minutes", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(0, 12, 3)}, 5, 15, (), drive="clock_m", length=.86); item("needle", "clock_hr", *G(0, 0), "Clock: hours", r=23, length=.55, look="small", cal=((0, 0), (12, 360)), drive="clock_h12")
G = inst("accel", (726, 620), 56, 56, "Accelerometer")
dial("accel", *G(0, 0), 23, "ACCELEROMETER", ((-1.5, -140), (1, 0), (3.5, 140)), {-1: "-1", 0: "0", 1: "1", 2: "2", 3: "3"}, .5, 1, ("G",), arcs=((3.4, 3.5, (200, 30, 24)),), drive="g")
G = inst("hars", (667, 621), 58, 54, "Heading and attitude reference")
text(*G(0, -21.5), "HARS", 3.2); bracket(*[G(q, 0)[0] for q in (-17, 17)], G(0, -15.6)[1], 2.6, "ALIGN", 2.2)
rotary("hars", *G(0, 6), "HARS: aligns the compass and attitude platform. OPR before you move", ["OFF", "FAST", "NORM", "OPR"], 0, -62, 40, 9, "pointer", size=2.3)
for _k, _w, _h in (("callsign", 54, 23), ):
    G = inst(_k, (748, 367), _w, _h, base=(34, 34, 36)); text(*G(0, -6), "RADIO CALL", 2.6); text(*G(0, 3.5), "88-0217", 4.4)
G = inst("stab", (748, 404), 56, 42, "Stabilator")
cur()["boxes"].append((*G(0, 0), 49, 35)); text(*G(-13, -9), "STAB\nPOS", 3.2); text(*G(-13, 11), "DEG", 2.8)
cur()["dials"].append(dict(id="stab", u=G(3, 6)[0], v=G(3, 6)[1], r=19, cal=((-10, 35), (0, 60), (40, 150)), labels={0: "0", 20: "20", 40: "40"}, minor=5, major=10, title=(), arcs=(), ring=None, bare=True))
item("needle", "stab", *G(3, 6), "STABILATOR POSITION (degrees down)", r=19, length=.78, look="small", cal=((-10, 35), (0, 60), (40, 150)), drive="stab")
G = inst("stabcard", (791, 402), 26, 58, base=(28, 28, 29)); text(*G(0, -19), "STAB NOM\nDEG   SPD", 2)
for _i, _s in enumerate(("35 - 90", "30 - 100", "20 - 115", "10 - 140", " 0 - Vne", "-8 - Vne")):
    text(*G(0, -10 + _i * 5.6), _s, 2.4)
G = inst("jam_l", (799, 444), 19, 19); lamp("RDR_JAM", *G(0, 0), 14, 13, "RDR\nJAM", AMB, "RADAR JAMMER", 3.6)
G = inst("rwr", (747, 472), 74, 74, "Radar warning")
screen("rwr", *G(0, 0), 54, 54, "RADAR WARNING: what points a radar at you, and from where", REG(500, 0, 268, 268), True)
G = inst("icem", (826, 470), 50, 50, "Icing severity")
dial("ice", *G(0, 0), 20.5, "ICING SEVERITY", ((0, -120), (1, 0), (2, 120)), {0: "T", .5: ".5", 1: "1.0", 1.5: "1.5", 2: "2.0"}, .1, .5, ("LWC", "g/m\u00b3"), arcs=((0, .25, (60, 160, 60)), (.25, .5, (210, 180, 50)), (.5, 1, (220, 120, 40)), (1, 2, (190, 50, 40))), drive="ice")
G = inst("icet", (865, 478), 24, 34); button("ice_test", *G(0, -4), "Icing meter: PRESS TO TEST, it goes to 1.5", 9, 9, None, None, "round", (60, 62, 64)); text(*G(0, 9.5), "LWC PRESS\nTO TEST", 1.7)

G = inst("ase_cm", (865, 558), 136, 118, "Countermeasures")
R = lambda x, y: G((x - 528) * .425, (y - 665) * .43)      # noqa: E731
line(R(372, 595), R(684, 595)); line(R(372, 757), R(684, 757)); line(R(525, 532), R(525, 592))
text(*R(403, 562), "R\nD\nR\nC\nM", 2.1); toggle("rdrcm", *R(476, 562), "RADAR JAMMER", ["ON", "STBY", "OFF"], 2, hide=True, side=False); text(*R(476, 540), "ON", 2.1); text(*R(449, 562), "STBY", 2.1); text(*R(476, 584), "OFF", 2.1)
text(*R(541, 562), "I\nR\nC\nM", 2.1); toggle("ircm", *R(608, 562), "IRCM: the infrared jammer behind the rotor", ["ON", "OFF"], 1, hide=True); text(*R(608, 540), "ON", 2.1); text(*R(608, 584), "OFF", 2.1)
cur()["boxes"].append((*R(455, 676), 58, 58)); text(*R(455, 640), "DISPENSER", 2.8); digits("flares_n", *R(455, 676), (1, 0), "flares_left", 5.5, 8.5, AMB, "Flares left"); text(*R(455, 706), "FLARES", 2.6)
lamp("CM_ARM", *R(562, 634), 13, 9, "ARM", AMB, "DISPENSER ARMED", 4); toggle("cm_arm", *R(562, 699), "DISPENSER: ARM lets flares and chaff out", ["ARM", "SAFE"], 1, size=2.2, tip="red")
digits("chaff_n", *R(628, 621), (1, 0), "chaff_left", 4.4, 6.4, AMB, "Chaff left"); text(*R(628, 604), "CHAFF", 2.1)
button("cm_fire", *R(626, 659), "DISPENSE: throws out flares", 9, 9, None, None, "round", (170, 30, 24))
rotary("cm_prog", *R(634, 716), "Dispenser: by hand (MAN), or by itself when the warner sees a missile (PGRM)", ["MAN", "PGRM"], 1, -40, 80, 7, "pointer", size=2.1)
toggle("rwr_pwr", *R(432, 781), "RADAR WARNING RECEIVER", ["ON", "OFF"], 1, side=True, hide=True); text(*R(432, 763), "PWR", 1.9); text(*R(456, 781), "ON", 1.9)
button("rwr_test", *R(492, 781), "Radar warning SELF TEST: hold", 6, 6, None, None, "round", (190, 188, 176)); text(*R(492, 764), "SELF TEST", 1.9)
toggle("rwr_dscrm", *R(567, 781), "Radar warning DISCRIMINATOR: ON shows only what can shoot at you", ["ON", "OFF"], 1, side=True, hide=True); text(*R(567, 763), "DSCRM", 1.9); knob("rwr_vol", *R(626, 781), "Radar warning AUDIO", .6, 5, "black", ends=None); text(*R(596, 790), "AUDIO", 1.9)

# left end: tail wheel, arm / safe, canopy, fire control
G = inst("tailw", (143, 502), 46, 62, "Tail wheel")
text(*G(0, -22), "TAIL\nWHEEL", 3.2); lamp("TWHEEL", *G(0, -11), 7, 5, "", GRN, "TAIL WHEEL UNLOCKED"); toggle("tailwheel", *G(0, 10), "TAIL WHEEL: UNLOCK lets it swivel for taxiing", ["UNLOCK", "LOCK"], 1, size=2.8, gap=10.5)
G = inst("armsafe", (177, 499), 19, 19); lamp("SAFE", *G(0, -3.6), 14, 6, "SAFE", GRN, "WEAPONS SAFE", 3.6); lamp("ARM", *G(0, 3.6), 14, 6, "ARM", AMB, "WEAPONS ARMED", 3.6)
G = inst("canjet", (226, 487), 66, 38, "Canopy jettison")
cur()["stripes"] += [(*G(0, -15), 62, 6), (*G(0, 15), 62, 6)]
item("lever", "canjet", *G(0, 0), "CANOPY JETTISON: turn it 90 degrees and push, on the ground with the rotor stopped", look="tbar", pos=["SAFE", "TURNED"], start=0, swing=(90, 0)); text(*G(-23, 0), "CPY\nJETT", 2.6)
_a, _b = P(166, 510), P(487, 651)
panel("firectl", _b[0] - _a[0], _b[1] - _a[1], on_panel(_a[0], _a[1], .006), TILT, name="Fire control", light="INST", base=BASE, thick=6,
      shape=[(0, 0), (114, 0), (114, 77), (_b[0] - _a[0], 77), (_b[0] - _a[0], _b[1] - _a[1]), (0, _b[1] - _a[1])])
F = lambda x, y: ((x - 82) * .528, (y - 632) * .516)      # noqa: E731
text(*F(194, 642), "FIRE CONTROL", 2.9)
toggle("master_arm", *F(131, 692), "MASTER: weapons ARM, SAFE or OFF", ["ARM", "SAFE", "OFF"], 2, hide=True, tip="white"); text(*F(131, 666), "ARM", 2.3); text(*F(106, 692), "SAFE", 2.3); text(*F(131, 720), "OFF", 2.3); text(*F(158, 692), "M\nA\nS\nT\nE\nR", 1.9)
toggle("rkt", *F(187, 692), "RKT: rockets on, or the pylons level on the ground (GND STOW)", ["NORM", "OFF", "GND STOW"], 1, hide=True); text(*F(187, 669), "RKT\nNORM", 2.1); text(*F(187, 716), "GND\nSTOW", 2.1); text(*F(209, 692), "OFF", 2.1)
toggle("gun", *F(231, 692), "GUN: follows the helmet or the sight (NORM), or stands straight ahead (FXD)", ["NORM", "OFF", "FXD"], 1, hide=True); text(*F(231, 669), "GUN\nNORM", 2.1); text(*F(231, 714), "FXD", 2.1)
toggle("msl", *F(274, 692), "MSL: Hellfire missiles", ["ON", "OFF"], 1, hide=True); text(*F(274, 669), "MSL\nON", 2.1); text(*F(274, 714), "OFF", 2.1)
rotary("sight_sel", *F(136, 804), "SIGHT SEL: the helmet display (HMD), or the night vision sensor (NVS)", ["HMD", "STBY", "NVS"], 1, -65, 65, 10, "pointer", size=2.3); text(*F(136, 763), "SIGHT SEL", 2.3)
toggle("acq_sel", *F(212, 792), "ACQ SEL: what cues the pilot's eye", ["CPG", "OFF", "NVS FXD"], 1, hide=True); text(*F(212, 768), "ACQ SEL\nCPG", 2.1); text(*F(236, 792), "OFF", 2.0); text(*F(212, 814), "NVS FXD", 2.0)
toggle("vid_sel", *F(267, 792), "VID SEL: whose picture the helmet shows", ["CPG", "PLT", "GRAY SC"], 1, hide=True); text(*F(267, 768), "VID SEL\nCPG", 2.1); text(*F(290, 792), "PLT", 2.0); text(*F(267, 814), "GRAY SC", 2.0)
toggle("acm", *F(188, 880), "ACM: sets the FLIR picture by itself", ["ON", "OFF"], 0, hide=True); text(*F(188, 857), "ACM", 2.3); toggle("pnvs", *F(230, 880), "PNVS: the pilot's night vision sensor on the nose. It needs a moment to cool", ["PNVS", "OFF"], 1, hide=True, tip="white"); text(*F(230, 857), "PNVS", 2.3); text(*F(230, 905), "OFF", 2.3)
bracket(F(310, 0)[0], F(432, 0)[0], F(0, 808)[1], 2.4, "FLIR VID", 2.2); bracket(F(447, 0)[0], F(637, 0)[0], F(0, 808)[1], 2.4, "IHADSS VID", 2.2)
for _i, (_id, _s, _n, _q) in enumerate((("flir_gain", "GAIN", "FLIR GAIN: contrast of the heat picture", .6), ("flir_lvl", "LEVEL", "FLIR LEVEL: brightness of the heat picture", .5), ("sym_brt", "SYM BRT", "Brightness of the flight symbols", .9), ("ihadss_brt", "BRT", "Helmet display brightness", .7), ("ihadss_con", "CONTRAST", "Helmet display contrast", .6))):
    knob(_id, *F(338 + _i * 68, 858), _n, _q, 9, "bar", ends=None); text(*F(338 + _i * 68, 823), _s, 2.1)
toggle("brsit", *F(672, 856), "IHADSS BRSIT: lights the boresight reticle over the panel", ["ON", "OFF"], 1, hide=True); text(*F(672, 826), "IHADSS\nBRSIT", 2.0); text(*F(672, 879), "OFF", 2.0)

# bottom row: hydraulics
G = inst("accum", (542, 623), 46, 50, "Utility accumulator")
dial("accum", *G(0, -2), 18.5, "UTILITY ACCUMULATOR PRESSURE: it starts the APU", ((0, -130), (4000, 130)), {0: "0", 1000: "1", 2000: "2", 3000: "3", 4000: "4"}, 500, 1000, ("PSI", "x 1000"), arcs=((2600, 3300, (60, 160, 60)),), drive="accum_psi")
G = inst("emhyd", (509, 627), 20, 58, "Emergency hydraulics"); text(*G(0, -21), "EMER\nHYD", 2.4); text(*G(0, -12), "ON", 2.3); toggle("em_hyd", *G(0, 1), "EMER HYD: the stored pressure moves the controls for a little while", ["ON", "OFF"], 1, tip="guard", hide=True); text(*G(0, 14), "OFF", 2.3)
G = inst("dualhyd", (593, 625), 56, 56, "Dual hydraulic pressure")
dial("hyd1", *G(0, 0), 23, "PRIMARY HYDRAULIC PRESSURE", ((0, -160), (3000, -90), (6000, -20)), {0: "0", 2000: "2", 3000: "3", 4000: "4", 6000: "6"}, 1000, 1000, (), drive="hyd1", length=.72)
cur()["dials"].append(dict(id="hyd2", u=G(0, 0)[0], v=G(0, 0)[1], r=23, cal=((0, 160), (3000, 90), (6000, 20)), labels={0: "0", 2000: "2", 3000: "3", 4000: "4", 6000: "6"}, minor=1000, major=1000, title=(), arcs=(), ring=None, bare=True))
item("needle", "hyd2", *G(0, 0), "UTILITY HYDRAULIC PRESSURE", r=23, length=.72, look="normal", cal=((0, 160), (3000, 90), (6000, 20)), drive="hyd2"); text(*G(0, -13), "HYD", 2.4); text(*G(-10, 2), "PRI", 1.9); text(*G(10, 2), "UTIL", 1.9); text(*G(0, 15), "PSI x 1000", 1.9)

# --- caution and warning panel, on the right end over the console ---------------------------------------------------
CAPSULES = """
FUEL/LOW/FWD|EXT EMP;FUEL XFR|PRI HYD/PSI|UTIL/HYD/PSI|MAN/STAB|BUCS ON;ADS
FUEL/LOW/AFT|BOOST/PMP/ON|OIL/LOW/PRI HYD|OIL LOW/UTIL/HYD|OIL PSI/ACC/PUMP|ASE;-
REFUEL/VALVE/OPEN|CHIPS/NOSE/GRBX 1|OIL BYP/PRI/HYD|OIL BYP/UTIL/HYD|CHIPS/NOSE/GRBX 2|-
CHIPS/ENG 1|OIL PSI/NOSE/GRBX 1|OIL PSI/MAIN/XMSN 1|OIL PSI/MAIN/XMSN 2|OIL PSI/NOSE/GRBX 2|CHIPS/ENG 2
OIL/PSI/ENG 1|OIL HOT/NOSE/GRBX 1|OIL HOT/MAIN/XMSN 1|OIL HOT/MAIN/XMSN 2|OIL HOT/NOSE/GRBX 2|OIL/PSI/ENG 2
OIL/BYP/ENG 1|GEN 1;RECT 1|-|-|GEN 2;RECT 2|OIL/BYP/ENG 2
FUEL/BYP/ENG 1|HOT/RECT 1|CHIPS/MAIN/XMSN|TEMP INT;TEMP TR|HOT/RECT 2|FUEL/BYP/ENG 2
FUEL/PSI/ENG 1|PRI MUX;RDR JAM|SHAFT/DRIVEN/COMP|VIB/GRBX|HOT BAT;CHARGER|FUEL/PSI/ENG 2
GUN;ROCKET|IR JAM;PNVS|BLADE/ANTI ICE/FAIL|ENG/ICE|RTR BK;-|CANOPY;EXT PWR
MISSILE;IFF|ECS;TADS|CANOPY/ANTI ICE/FAIL|ENG 1/ANTI/ICE|ENG 2/ANTI/ICE|APU ON;APU FAIL
"""
CPW, CPH = 146, 178
CAP = (267, 158)                                           # its upper left corner, panel millimetres
panel("caution", CPW, CPH, on_panel(*CAP, .034), TILT, name="Caution and warning panel", light="", base=(34, 35, 36), thick=6)
_warn = ("PRI HYD/PSI",)
for _r, _row in enumerate(CAPSULES.strip().split("\n")):
    for _c, _s in enumerate(_row.split("|")):
        _at = (15.5 + _c * 23, 14 + _r * 16.6); _two = _s.split(";")
        for _k, _t in enumerate(_two):
            if _t == "-":
                continue
            _col = GRN if _t in ("BOOST/PMP/ON", "APU ON", "ENG 1/ANTI/ICE", "ENG 2/ANTI/ICE", "EXT EMP", "FUEL XFR") else AMB
            lamp("C_" + re.sub(r"\W+", "_", _t), _at[0], _at[1] + (0 if len(_two) == 1 else (_k - .5) * 7.4), 20.5, 14.2 if len(_two) == 1 else 6.8, _t.replace("/", "\n"), _col, None, 3.5)

# --- the pedestal between the legs: figure 2-11's middle column ----------------------------------------------------------
PW = 134


def ped(id, v, h, name="", **kw):
    return panel(id, PW, h, on_panel(-PW / 2, v, .006), TILT, name=name, light="RCSL", base=BASE, thick=6, **kw)


ped("rts", 176, 46, "Remote transmitter selector")
text(PW / 2, 7, "1. VHF PLT   2. UHF   3. VHF CPG   4. SPARE", 2.2); text(PW / 2, 13, "5. RTSS   NAV A IFF/ADF   NAV B VID PLAY", 2.2)
for _i, (_s, _n) in enumerate((("VHF\nPLT", "the pilot's VHF"), ("UHF", "UHF"), ("VHF\nCPG", "the gunner's VHF"))):
    button(f"rts_{_i}", 24 + _i * 25, 31, f"Talk on {_n}", 17, 17, _s, f"RTS{_i}", col=KEY, glow=GRN)
ped("comm", 224, 66, "Communications")
knob("ics_vol", 17, 19, "Intercom VOL", .7, 8, "grey", ends=None); text(17, 32, "VOL", 2.3); text(5, 40, "C\nS\nC", 2.3)
bracket(33, 91, 6, 3, "RADIO MON", 2.2); bracket(97, 124, 6, 3, "NAV", 2.2)
for _i, _s in enumerate(("1", "2", "3", "4", "5", "A", "B")):
    button(f"mon_{_s.lower()}", 37 + _i * 13.3 + (4 if _i > 4 else 0), 20, f"Listen to receiver {_s}: pulled up is on", 8, 8, None, None, "round", (52, 53, 55), latch=True); text(37 + _i * 13.3 + (4 if _i > 4 else 0), 11.6, _s, 2.2)
toggle("hot_mic", 22, 52, "Intercom: always open (HOT MIC), by the switch, or off", ["HOT MIC", "NORM", "ICS OFF"], 1, size=2.1, gap=9.5, side=False)
rotary("ics_sel", 80, 48, "Transmitter selector", ["PVT", "ICS", "1", "2", "3", "4", "5"], 6, -112, 37, 9.5, "pointer", size=2.3); knob("mic", 118, 46, "Microphone type", .3, 7, "bar", ends=None); text(118, 34, "MIC", 2.3)
ped("blank1", 292, 92); text(PW / 2, 46, "SPARE", 2.2)
ped("pedadj", 386, 62, "Pedal adjustment"); item("lever", "ped_adj", PW / 2, 44, "PEDAL ADJUST lever", look="crank", pos=["LOCKED", "FREE"], start=0, swing=(24, -24)); text(PW / 2, 6, "PEDAL ADJUST", 2.4)
G = inst("pbrk", (661, 692), 34, 74, "Park brake", light="RCSL", lift=.012); item("pull", "pbrake", *G(0, 0), "PARK BRAKE: pull it out to set it, push it in to let go", look="oval", pos=["OFF", "SET"], start=1, travel=.026, face="pbrake")

# --- LEFT CONSOLE: figure 2-11's left column, front to back -----------------------------------------------------------------
CX, CW = -.500, 134
C0, C1 = (0, 1.790, 1.708), (0, .938, 1.800)
_run = math.hypot(C0[1] - C1[1], C0[2] - C1[2]) * 1000
CA = math.degrees(math.atan2(C0[2] - C1[2], C0[1] - C1[1]))


def on_left(u, v, lift=0.0):
    t = math.radians(CA); f = v / _run
    return (CX + u / 1000, C0[1] + (C1[1] - C0[1]) * f - lift * math.sin(t), C0[2] + (C1[2] - C0[2]) * f + lift * math.cos(t))


def con(id, v, h, name="", lift=.005, u=0.0, w=CW, **kw):
    """A box in the left console, v back from its front end, millimetres."""
    return panel(id, w, h, on_left(u, v, lift), CA, name=name, light="LCSL", base=BASE, thick=lift * 1000, **kw)


con("msl_p", 0, 50, "Missiles")
text(66, 6, "MSL", 2.8); rotary("loal", 34, 29, "LOAL: how a Hellfire flies when it leaves before it sees the laser", ["OFF", "DIR", "LO", "HI"], 0, -40, 40, 9, "pointer", lab=None, size=2.2); text(14, 9, "LOAL", 2.4)
toggle("lsr_code", 100, 30, "LSR CODE: which missiles go first", ["UPPER", "LOWER"], 0, size=2.3, gap=10); text(100, 13, "LSR CODE", 2.4)
con("arcs", 52, 118, "Rockets")
text(5, 58, "R\nO\nC\nK\nE\nT\nS", 2.6); bracket(16, 118, 9, 3, "ZONE INVENTORY", 2.4); text(38, 14, "OUTBD", 2.0); text(98, 14, "INBD", 2.0)
for _i, _s in enumerate(("PD4", "IL4", "SK4", "6SK", "6MP")):
    rotary(f"zone_{_i}", 24 + _i * 21, 26, f"ZONE INVENTORY {_i + 1}: which warheads are loaded there", ["PD4", "RC4", "DP4", "IL4", "6MP"], 0 if _i in (0, 4) else 3, -30, 15, 6, "black", hide=True); text(24 + _i * 21, 37, _s, 2.2)
    digits(f"zq{_i}", 24 + _i * 21, 48, (1, 0), f"zone{_i}", 5, 7.4, AMB, f"Rockets left in zone {_i + 1}")
text(127, 48, "QTY\nREM", 1.9)
for _i, _s in enumerate("ABCDE"):
    button(f"zsel_{_i}", 24 + _i * 21, 65, f"ZONE SEL {_s}", 14, 10, _s, f"Z{_i}", latch=True, col=KEY, glow=GRN)
text(127, 65, "ZONE\nSEL", 1.9)
item("rotary", "rkt_pen", 42, 92, "PEN-M: how deep a rocket goes before it bursts", pos=["10", "15", "20", "BNK", "SUPER"], start=4, degs=[-60, -30, 0, 30, 60], r=9, look="black", z=0); text(42, 106, "PEN-M", 2.3)
rotary("rkt_qty", 82, 92, "QTY: rockets for one press of the trigger", ["2", "4", "8"], 0, -45, 45, 9, "pointer", size=2.4); text(82, 109, "QTY", 2.3)
item("rotary", "rkt_rng", 115, 92, "RNG-KM: range for a rocket shot, A lets the computer work it out", pos=["A", "1", "2", "3", "4", "5", "6"], start=0, degs=[-90, -60, -30, 0, 30, 60, 90], r=8, look="black", z=0); text(115, 106, "RNG-KM", 2.3)
con("jett", 172, 66, "Stores jettison"); cur()["stripes"].append((CW / 2, 14, 118, 20)); cur()["boxes"].append((CW / 2, 14, 56, 9)); text(CW / 2, 14, "STORES JETT", 2.8)
for _i, (_id, _s) in enumerate((("j_lo", "L OUTBD"), ("j_li", "L INBD"), ("j_ri", "R INBD"), ("j_ro", "R OUTBD"))):
    toggle(_id, 24 + _i * 29, 46, f"STORES JETTISON {_s}", ["JETT", "OFF"], 1, tip="guard", hide=True); text(24 + _i * 29, 30, _s, 2.1); text(24 + _i * 29, 61, "OFF", 2.0)
con("elec", 240, 54, "Electrical power")
text(CW / 2, 6, "ELEC PWR", 2.8)
toggle("batt", 22, 30, "BATT: the battery, or ground power (EXT PWR)", ["BATT", "OFF", "EXT PWR"], 1, size=2.3, gap=11.5, tip="white"); button("ext_reset", 60, 30, "EXT PWR RESET: joins the ground power after a fault", 9, 9, None, None, "round", (60, 62, 64)); text(60, 17, "EXT PWR", 2.2); text(60, 41, "RESET", 2.2)
for _i in (1, 2):
    toggle(f"gen{_i}", 86 + (_i - 1) * 32, 30, f"Generator {_i}: on, off and reset, or test", [f"GEN {_i}", "OFF ", "TEST"], 1, size=2.3, gap=11.5)
text(102, 30, "OFF/\nRESET", 2.0)
con("ovsp", 296, 38, "Overspeed test")
text(22, 7, "EMER PWR", 2.2); lamp("EMER_PWR", 22, 20, 12, 8, "ON", AMB, "EMERGENCY POWER USED", 4); bracket(50, 126, 5, 2.4, "CHK OVSP TEST", 2.2)
for _k, _x in (("a", 66), ("b", 110)):
    toggle("ovsp_" + _k, _x, 21, f"OVERSPEED TEST, circuit {_k.upper()}: holds that engine's turbine down", ["ENG 1", "OFF", "ENG 2"], 1, spring=(0, 2), hide=True); text(_x, 34, f"CKT {_k.upper()}", 2.1)
text(88, 21, "ENG 1\nOFF\nENG 2", 2.2)
con("quad", 336, 178, "Power levers")
bracket(6, 58, 7, 3, "RTR BK", 2.5); toggle("rbrake", 32, 26, "ROTOR BRAKE: off, brake, or lock", ["OFF", "BRAKE", "LOCK"], 0, size=2.3, gap=10.5, tip="white")
bracket(6, 58, 46, 3, "MASTER IGN", 2.5); rotary("ign", 32, 66, "MASTER IGNITION key: no spark and no starters without it", ["OFF", "ON"], 0, -90, 180, 9, "black", size=2.5)
bracket(6, 58, 84, 3, "ENG START", 2.5)
for _i in (1, 2):
    lamp(f"START{_i}", 24 + (_i - 1) * 16, 100, 13, 17, f"ENG\n{_i}", AMB, f"ENGINE {_i} STARTER TURNS", 4); toggle(f"start{_i}", 17 + (_i - 1) * 30, 140, f"ENG {_i} START: up to start, it goes back by itself; IGN OVRD turns the engine without a spark", ["START", "OFF ", "OVRD"], 1, spring=(0,), size=2.1, gap=10.5); text(17 + (_i - 1) * 30, 164, f"NO {_i}", 2.3)
text(32, 140, "OFF", 2.1); text(32, 117, "START", 2.3)
QU, QV = (82, 100), 92                                            # the two levers' slots
bracket(74, 108, 7, 3, "PWR", 2.6)
for _i, _u in enumerate(QU):
    item("lever", f"pcl{_i + 1}", _u, QV, f"ENG {_i + 1} POWER LEVER", look="power", pos=["OFF", "IDLE", "FLY", "LOCKOUT"], start=0, swing=(34, 14, -22, -34), side=(-1, 1)[_i]); text(_u, 171, f"NO {_i + 1}", 2.3)
_yy = lambda a: QV + 104 * math.sin(math.radians(a))      # noqa: E731
for _a, _s in ((34, "OFF"), (14, "IDLE"), (-22, "FLY"), (-34, "LOCK\nOUT")):
    text(112, _yy(_a), _s, 2.2); line((104.4, _yy(_a)), (106.4, _yy(_a)), w=.6)
knob("pcl_fric", 125, 112, "FRICTION of the power levers", .4, 6, "tall", ends=None); text(125, 98, "INCR", 2); text(125, 125, "DECR", 2); text(125, 134, "FRICT", 2)
con("fuel", 516, 92, "Fuel")
text(CW / 2, 6, "FUEL", 3)
for _i, _x in ((1, 19), (2, 115)):
    toggle(f"fsel{_i}", _x, 32, f"ENG {_i} fuel: opens its valve", ["ON", "OFF"], 1, size=2.4, gap=10, tip="white"); cur()["boxes"].append((_x + (13 if _i == 1 else -13), 32, 6, 20)); text(_x + (13 if _i == 1 else -13), 32, f"E\nN\nG\n{_i}", 2.1)
text(CW / 2, 14, "CROSSFEED", 2.4); toggle("xfeed", CW / 2, 32, "CROSSFEED: each engine from its own cell (NORM), or both from one", ["FWD TK", "NORM", "AFT TK"], 1, size=2.3, gap=10)
toggle("ext_tk", 19, 71, "EXT TK: external tanks, none fitted", ["ON", "OFF"], 1, size=2.3, gap=9.5); text(19, 56, "EXT TK", 2.3)
toggle("trans", CW / 2, 71, "TRANS: moves fuel to the forward or the aft cell", ["TO FWD", "OFF", "TO AFT"], 1, size=2.2, gap=9.5); text(CW / 2, 56, "TRANS", 2.3)
toggle("boost", 115, 71, "BOOST pump: feeds both engines, only with CROSSFEED at AFT TK", ["ON", "OFF"], 1, size=2.3, gap=9.5); text(115, 56, "BOOST", 2.3)
con("lts", 610, 112, "Lights")
line((48, 4), (48, 108)); text(24, 6, "EXT LT", 2.6); text(91, 6, "INTR LT", 2.6)
knob("lt_form", 24, 28, "FORMATION LIGHTS", 0, 8, "bar", "FORM", ("OFF", "BRT"), size=2.1); toggle("lt_nav", 24, 62, "NAVIGATION LIGHTS", ["BRT", "OFF", "DIM"], 1, size=2.1, gap=8.6); text(8, 55, "NAV", 2.2)
toggle("lt_anti", 24, 93, "ANTI COL: white by day, red by night", ["WHT", "OFF", "RED"], 1, size=2.1, gap=8.6); text(9, 84, "ANTI\nCOL", 2.1)
knob("lt_inst", 112, 28, "INST: light in the instruments; off is full brightness for the warning lights", 0, 8, "bar", "INST", ("OFF", "BRT"), size=2.1); toggle("lt_flood", 112, 59, "FLOOD lights in the cockpit", ["BRT", "OFF", "DIM"], 1, size=2.1, gap=8.6); text(96, 53, "FLOOD", 2.2)
knob("lt_l", 68, 91, "L CSL: light in the left console", 0, 8, "bar", "L CSL", ("OFF", "BRT"), size=2.1); knob("lt_r", 112, 91, "R/CTR CSL: light in the right and centre console", 0, 8, "bar", "R/CTR CSL", ("OFF", "BRT"), size=2.1)
con("ice_p", 724, 122, "Anti-ice")
text(CW / 2, 6, "ANTI ICE", 2.8)
text(28, 14, "BLADE", 2.3); lamp("BLADE_ON", 28, 26, 15, 14, "ON", GRN, "BLADE DE-ICE ON", 4); text(60, 14, "ENG INLET", 2.3)
for _i in (1, 2):
    lamp(f"INLET{_i}", 55 + (_i - 1) * 10, 26, 8.6, 14, f"ENG\n{_i}", GRN, f"ENGINE {_i} INLET ANTI-ICE ON", 3.4)
rotary("wiper", 104, 34, "WSHLD WIPER", ["PARK", "OFF", "LOW", "HIGH"], 1, -45, 45, 10, "pointer", size=2.2); text(104, 14, "WSHLD WIPER", 2.3)
rotary("blade_mode", 28, 58, "BLADE de-ice: by itself, or for the ice you see", ["AUTO", "TRACE", "LT", "MOD"], 0, -70, 42, 8.5, "pointer", size=2.0); toggle("inlet", 62, 52, "ENG INLET anti-ice: hot air costs a little power", ["ON", "OFF"], 1, size=2.2, gap=9)
for _i, (_id, _s, _n, _p, _st) in enumerate((("blade", "", "BLADE de-ice", ["ON", "OFF", "TEST"], 1), ("tads_ice", "TADS/\nPNVS", "TADS / PNVS window heat", ["GND", "ON", "OFF"], 2), ("pitot", "PITOT\nAD SNSR", "PITOT, ICE DETECTOR and AIR DATA SENSOR heat", ["ON", "OFF"], 1), ("can_htr", "HTR", "CANOPY heater", ["ON", "OFF"], 1), ("defog", "DEFOG", "CANOPY DEFOG", ["ON", "OFF"], 1))):
    toggle(_id, 16 + _i * 25.5, 104, _n, _p, _st, size=2.0, gap=9); text(16 + _i * 25.5, 86, _s, 2.0)
line((88, 80), (88, 79), (124, 79), (124, 80)); text(106, 79, " CANOPY ", 2.0, "box")

# the inner column beside it: stabilisation and air
IU, IW = 142, 82
con("ase", 0, 142, "Automatic stabilisation", u=IU, w=IW, lift=.012)
text(IW / 2, 7, "ASE", 3.2)
for _id, _x, _y, _s, _n in (("ase_yaw", 60, 34, "YAW", "ASE YAW channel: steadies the nose"), ("ase_roll", 60, 76, "ROLL", "ASE ROLL channel"), ("ase_pitch", 60, 118, "PITCH", "ASE PITCH channel"), ("noe", 22, 76, "NOE/APRCH", "NOE/APRCH: holds the stabilator down for a better view, below 80 knots"), ("att_hold", 22, 118, "ATTD/HOVER\nHOLD", "ATTD/HOVER HOLD: the aircraft keeps its hover by itself")):
    toggle(_id, _x, _y, _n, ["ON", "OFF"], 1, hide=True, tip="white"); text(_x, _y - 15 if "\n" not in _s else _y - 16, _s, 2.3); text(_x, _y + 11.5, "OFF", 2.3)
toggle("bucs", 22, 34, "BUCS/ST: self test of the back-up controls, pilot's or gunner's", ["PLT", "", "CPG"], 1, side=True, spring=(0, 2), size=2.2, gap=7.5); text(22, 19, "BUCS/ST", 2.3)
con("ecs", 146, 110, "Air conditioning", u=IU, w=IW, lift=.012, shape=[(0, 0), (IW, 0), (IW, 24), (0, 110)])
text(24, 7, "ECS", 3); toggle("encu", 18, 36, "ENCU: air conditioning", ["ON", "OFF"], 0, size=2.3, gap=9.5); text(18, 18, "ENCU", 2.3); knob("ecs_temp", 56, 24, "Cockpit temperature", .4, 8, "bar", "TEMP", ("COLD", "WARM"), size=2.0); toggle("ecs_fan", 18, 72, "Fan: normal, or STBY FAN when the air conditioning has failed", ["NORM", "STBY FAN"], 0, size=2.0, gap=9.5)
# outside air temperature, on the wall by the levers
panel("oat", 58, 58, (-.500, 1.352, 1.930), 90, 90, name="Outside air temperature", light="LCSL", base=(24, 24, 25), thick=6, shape=[(29 + 28.5 * math.cos(a * math.tau / 24), 29 + 28.5 * math.sin(a * math.tau / 24)) for a in range(24)])
dial("oat", 29, 29, 24, "OUTSIDE AIR TEMPERATURE", ((-70, -140), (50, 140)), {-60: "-60", -40: "-40", -20: "-20", 0: "0", 20: "20", 40: "40"}, 5, 10, ("\u00b0C",))

# --- RIGHT CONSOLE: figure 2-11's right column --------------------------------------------------------------------------------
RX, RW = .419, 138
R0, R1 = (0, 1.700, 1.648), (0, .926, 1.716)
_rrun = math.hypot(R0[1] - R1[1], R0[2] - R1[2]) * 1000
RA = math.degrees(math.atan2(R0[2] - R1[2], R0[1] - R1[1]))


def rcon(id, v, h, name="", lift=.005, **kw):
    t = math.radians(RA); f = v / _rrun
    return panel(id, RW, h, (RX, R0[1] + (R1[1] - R0[1]) * f - lift * math.sin(t), R0[2] + (R1[2] - R0[2]) * f + lift * math.cos(t)), RA, name=name, light="RCSL", base=BASE, thick=lift * 1000, **kw)


rcon("blank2", 0, 130); text(RW / 2, 65, "TSEC/KY-58  NOT FITTED", 2.2)
rcon("uhf", 132, 124, "UHF radio, ARC-164")
cur()["boxes"].append((38, 21, 62, 34)); text(38, 9, "CHAN    FREQ", 2.1)
for _r in range(4):
    text(38, 15 + _r * 5.4, f"{_r + 1}   " + ("251.000", "243.000", "278.400", "305.000")[_r], 2.0)
drum("uhf_ch", 84, 17, 2, "UHF preset channel", "uhf_chan", 4.4, 6.4); text(84, 9, "CHAN", 2.2); rotary("uhf_pre", 116, 21, "UHF PRESET CHANNEL selector", ["1", "2", "3", "4"], 0, -60, 40, 9, "pointer", hide=True)
for _i, (_d, _st, _r) in enumerate(((("2", "3"), 0, 6), ([str(q) for q in range(10)], 5, 9), ([str(q) for q in range(10)], 1, 6), ([str(q) for q in range(10)], 0, 9), (("00", "25", "50", "75"), 0, 6))):
    _x = (14, 40, 68, 96, 124)[_i]; rotary(f"uhf_{_i + 1}", _x, 62, f"UHF frequency, dial {_i + 1}", list(_d), _st, -150, 33, _r, "black", hide=True)
    drum(f"uhf_d{_i + 1}", _x, 46, 1 if _i < 4 else 2, "UHF frequency", f"uhf_dig{_i + 1}", 4.4, 6)
text(8, 100, "U\nH\nF", 2.6); rotary("uhf_mode", 34, 100, "UHF radio", ["OFF", "MAIN", "BOTH", "ADF"], 0, -90, 50, 9, "pointer", size=2.0); knob("uhf_vol", 72, 92, "UHF volume", .7, 6, "grey", ends=None); text(72, 82, "VOL", 2.1); toggle("uhf_sq", 72, 111, "UHF SQUELCH", ["OFF", "ON"], 1, side=True, size=1.9, gap=6.5)
rotary("uhf_sel", 112, 100, "UHF: the dials (MANUAL), a preset, or the emergency frequency (GUARD)", ["MANUAL", "PRESET", "GUARD"], 1, -50, 50, 9, "pointer", size=2.0)
rcon("vhf", 258, 124, "VHF radio, ARC-186")
for _i, (_n, _d) in enumerate((("tens of MHz", 13), ("MHz", 10), ("100 kHz", 10), ("25 kHz", 4))):
    _x = 24 + _i * 30
    drum(f"vhf_d{_i + 1}", _x, 14, 2 if _i in (0, 3) else 1, "VHF frequency", f"vhf_dig{_i + 1}", 4.4, 6.4); rotary(f"vhf_{_i + 1}", _x, 32, f"VHF: {_n}", [str(q) for q in range(_d)], (1, 6, 5, 0)[_i], -160, 26, 7.5, "black", hide=True)
line((58, 48), (132, 48), (132, 92), (58, 92), (58, 48)); drum("vhf_ch", 78, 66, 2, "VHF preset channel", "vhf_chan", 4.4, 6.4); text(78, 76, "CHAN", 2.2); rotary("vhf_pre", 110, 68, "VHF PRESET CHANNEL selector", ["1", "2", "3", "4"], 0, -60, 40, 10, "black", hide=True)
text(6, 78, "V\nH\nF", 2.6); rotary("vhf_sel", 30, 62, "VHF: emergency FM or AM, the dials (MAN), or a preset (PRE)", ["EMER FM", "AM", "MAN", "PRE"], 3, -70, 45, 8, "pointer", size=1.9); rotary("vhf_mode", 30, 100, "VHF radio", ["OFF", "TR", "D/F"], 0, -90, 50, 8, "pointer", size=2.1); knob("vhf_vol", 70, 106, "VHF volume", .7, 6, "grey", ends=None); text(70, 97, "VOL", 2.1)
cur()["boxes"].append((108, 107, 50, 24))
for _r in range(4):
    text(108, 99 + _r * 5.4, f"{_r + 1}   " + ("36.050", "41.275", "124.000", "46.900")[_r], 2.0)
rcon("blank3", 384, 62); text(RW / 2, 31, "TSEC/KY-28  NOT FITTED", 2.2)
rcon("xpdr", 448, 132, "Transponder, APX-100")
rotary("iff_master", 116, 26, "TRANSPONDER MASTER", ["OFF", "STBY", "NORM", "EMER"], 0, -45, -52, 11, "pointer", size=2.0); text(116, 7, "MASTER", 2.2)
for _i, (_id, _s) in enumerate((("iff_go", "GO"), ("iff_nogo", "NO GO"))):
    lamp(_id, 20 + _i * 26, 14, 14, 9, _s, GRN if _i == 0 else AMB, f"TRANSPONDER TEST: {_s}", 3.6)
toggle("iff_ant", 78, 18, "Transponder antenna", ["TOP", "DIV", "BOT"], 1, size=2.0, gap=8)
for _i, _s in enumerate(("M-1", "M-2", "M-3/A", "M-C", "RAD")):
    toggle(f"iff_m{_i}", 14 + _i * 19, 48, f"Transponder mode {_s}", ["TEST", "ON", "OUT"], 1, hide=True, spring=(0,)); text(14 + _i * 19, 34, _s, 2.0); text(14 + _i * 19, 60, "OUT", 1.8)
rotary("iff_code", 24, 84, "MODE 4 CODE: B, A, HOLD or ZEROIZE", ["ZERO", "B", "A", "HOLD"], 2, -80, 45, 9, "pointer", size=1.9); toggle("iff_mode4", 60, 82, "MODE 4", ["ON", "OUT"], 1, size=2.0, gap=8); lamp("iff_reply", 86, 80, 14, 9, "REPLY", GRN, "MODE 4 REPLY", 3.6); button("iff_ident", 116, 80, "IDENT: answers the controller's call", 9, 9, None, None, "round", (60, 62, 64)); text(116, 71, "IDENT", 2.1)
drum("iff_1", 36, 114, 2, "MODE 1 code", None, 7, 9, True, "00", "01234567"); drum("iff_3", 92, 114, 4, "MODE 3/A code", None, 7, 9, True, "1200", "01234567"); text(36, 104, "MODE 1", 2.1); text(92, 104, "MODE 3/A", 2.1); text(116, 60, "STATUS", 1.9); cur()["boxes"].append((116, 54, 30, 6))
rcon("adf", 582, 94, "Direction finder, ARN-89")
text(6, 46, "A\nD\nF", 2.6); text(69, 7, "KILOCYCLES", 2.3); drum("adf_f", 69, 20, 4, "ADF frequency, kilocycles", "adf_kc", 5, 7.4)
rotary("adf_c", 32, 28, "ADF coarse tuning, hundreds of kilocycles", ["100", "200", "300", "400", "500"], 1, -80, 40, 10, "black", hide=True); rotary("adf_f1", 106, 28, "ADF fine tuning, tens of kilocycles: every beacon has its own", [str(q) for q in range(10)], 0, -150, 33, 10, "black", hide=True); text(32, 11, "100", 2.0); text(106, 11, "10", 2.0)
knob("adf_vol", 22, 76, "ADF AUDIO", .4, 6, "grey", ends=None); text(22, 64, "AUDIO", 2.1); rotary("adf_mode", 62, 70, "ADF: COMP points the No. 2 needle at the beacon", ["OFF", "COMP", "ANT", "LOOP"], 0, -75, 48, 10, "pointer", size=2.1); toggle("adf_loop", 108, 70, "ADF LOOP: turns the aerial left or right", ["L", "", "R"], 1, side=True, spring=(0, 2), size=2.2); text(108, 58, "LOOP", 2.1)
rcon("apu_p", 678, 98, "APU and fire test")
line((66, 26), (66, 92)); bracket(8, 58, 6, 2.4, "BTL DISCHARGE", 2.1); lamp("BD_PRI", 21, 20, 19, 13, "PRI\nDISCH", AMB, "PRIMARY FIRE BOTTLE EMPTY", 3.8); lamp("BD_RES", 45, 20, 19, 13, "RES\nDISCH", AMB, "RESERVE FIRE BOTTLE EMPTY", 3.8)
text(33, 35, "FIRE TEST", 2.3); rotary("fire_test", 33, 64, "FIRE TEST DET: circuit 1 or 2, every fire handle must light up", ["OFF", "1", "2"], 0, -160, 50, 11, "pointer", size=2.4)
text(102, 5, "APU", 2.8); item("pull", "apu_t", 102, 19, "APU FIRE PULL: cuts the APU's fuel", look="fhandle", pos=["IN", "OUT"], start=0, travel=.022, lamp="APU_T", face="fha")
cur()["stripes"].append((102, 44, 60, 20)); cur()["boxes"] += [(102, 37, 20, 4.6), (84, 47, 9, 6), (120, 47, 9, 6)]; toggle("apu_btl", 102, 47, "FIRE BTL: PRI or RES bottle into the APU", ["PRI", "", "RES"], 1, side=True, spring=(0, 2), hide=True); text(102, 37, "FIRE BTL", 2.1); text(84, 47, "PRI", 2.3); text(120, 47, "RES", 2.3)
toggle("apu_sw", 86, 78, "APU: up to START, it falls back to RUN", ["START", "RUN", "OFF"], 2, spring=(0,), size=2.2, gap=11, tip="white"); toggle("apu_95", 118, 78, "APU speed at which it joins the gearbox: NORM", ["95%", "NORM"], 1, size=2.2, gap=11)

# --- circuit breakers under the canopy rail, left: figure 2-32, rows from the top -----------------------------------------------
FWD = (("JETT", "EL DC", "EL AC", "PNVS DC", "", "PNVS AC", "", "SYM GEN", "", "HARS AC", "HARS DC", "DPLR"), ("RKT ELEX", "ARM CONTR", "PEN AIDS", "RDR JAM DC", "", "IHADSS", "", "", "", "HSI", "VDU", ""), ("FC AC", "FC DC", "IR JAM PWR", "IR XMTR", "", "RDR JAM AC", "", "", "", "AIR AC", "AIR DC", ""))
MID = (("ASE AC", "ASE DC", "BUCS", "VIB MON", "ENG INST", "FIRE 1", "FIRE 2", "FIRE APU", "EXT PLT", "EXT CPG", "EXT APU", "VLV ACTR", "FILL", "APU FUEL", "ENG WARN", "", "JETT 2"), ("ANTI COL", "PRI LT", "NAV LT", "FORM", "SRCH LT", "SRCH CTR", "CAUT", "UTIL LT", "EM HYD", "TRIM", "RDR ALT", "STBY ATT", "THROT", "ENG CUT", "ENG LVR", "ENG START", ""),
       ("XFEED", "TRANS", "BST", "TWHL LOCK", "ADF", "IFF", "", "KY 58", "UHF AM", "KY 28", "VHF FM", "ICS", "PITOT HTR", "RDR WARN", "RTR BRK", "APU HOLD", "CHAFF"))
AFT = (("WSHLD WPR", "ICE DET", "ICE HTR", "", "AFT FAN", "", "FAB FANS", "", "STAB AC", "STAB DC", "MAN DC", "MAN AC"), ("CPY ICE", "", "ICE CTR", "BLADE ICE", "BLD CTR", "CAB", "XFMR 1", "", "ENG 1", "", "ENG 2", ""), ("L NOSE", "", "ENG ICE", "", "R NOSE", "", "XFMR 2", "", "BATT CHG", "", "CHG DC", "CBR"))
CBT = 128                                                  # leaning over towards the pilot's head
_y = 1.752
for _id, _rows, _nm in (("cb_fwd", FWD, "Forward circuit breakers"), ("cb_mid", MID, "Centre circuit breakers"), ("cb_aft", AFT, "Aft circuit breakers")):
    _n = len(_rows[0]); _w = _n * 19 + 14; _y -= _w / 1000 + .006
    panel(_id, _w, 88, (-.306, _y, 2.800), CBT, 90, name=_nm, light="LCSL", base=(36, 37, 38), thick=5)
    for _r, _row in enumerate(_rows):
        for _c, _s in enumerate(_row):
            if _s:
                breaker("cb_" + re.sub(r"\W+", "", _s).lower(), 16.5 + _c * 19, 15 + _r * 27, _s, size=1.75)
CBY = (_y, 1.746)
SCALE[0] = 1.0

# --- the pilot's collective: figure 2-22 ------------------------------------------------------------------------------------------
LEVER = Collective((-.30, .84, 1.69), (-.30, 1.16, 1.78))
HW, HH = 82, 84
SCALE[0] = 1.05
panel("coll", HW, HH, LEVER.on(-.041, .178, .034), LEVER.tilt, light="GRIP", thick=4, base=(48, 48, 50), rides="collective", shape=[(12, 0), (70, 0), (82, 12), (82, 60), (62, 84), (20, 84), (0, 60), (0, 12)])
text(20, 5, "SRCH LT", 2.1); toggle("srch", 20, 20, "SEARCHLIGHT", ["ON", "OFF", "STOW"], 1, size=2.0, gap=8.5); text(46, 5, "RF OVRD", 2.0); button("rf_ovrd", 46, 15, "RF OVRD", 10, 10, None, None, "round", (60, 62, 64))
cur()["stripes"].append((15, 50, 22, 22)); cur()["boxes"].append((15, 41, 17, 4)); text(15, 41, "ST JTSN", 1.9); button("jett_coll", 15, 53, "STORES JETTISON of everything", 10, 10, None, None, "round", (180, 30, 24))
item("hat", "srch_hat", 45, 46, "SEARCHLIGHT: EXT, RET, left and right"); text(45, 32, "EXT", 1.9); text(45, 61, "RET", 1.9)
toggle("nvs", 70, 22, "NVS: which night sensor the pilot flies with", ["TADS", "PNVS"], 1, size=1.9, gap=9.5); toggle("plrt", 66, 56, "PLRT turns black hot into white hot; BRSIT HMD lines the helmet up", ["PLRT", "", "BRSIT"], 1, spring=(0, 2), size=1.9, gap=9.5)
item("lever", "chop", HW / 2, 0, "ENGINE CHOP collar: turn it and both engines go to idle at once", look="sleeve", pos=["NORM", "CHOP"], start=0, swing=(0, 50), span=(-HH - 28, -HH - 4), axis=(0, -34), r=22)
SCALE[0] = 1.0
panel("stabman", 26, 74, (-.268, 1.085, 1.640), 12, light="GRIP", base=BASE, thick=8, name="Stabilator, by hand")
text(13, 8, "ND", 2.4); toggle("stab_man", 13, 24, "STABILATOR by hand: nose down or nose up", ["ND", "", "NU"], 1, spring=(0, 2), hide=True); text(13, 40, "NU", 2.4); button("stab_reset", 13, 58, "RESET: the stabilator goes back to automatic", 8, 8, None, None, "round", (60, 62, 64)); text(13, 49, "RESET", 2.1)

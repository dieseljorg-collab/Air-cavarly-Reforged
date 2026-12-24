"""Every panel, switch, knob, lamp and dial of the Bo 105 PAH-1's cockpit (game id bo105), as data (see sheet.py).

The places were read off photographs of a real PAH-1's cockpit (project files bo105own/ref): the narrow panel with
the pilot's wing to starboard, the switch deck behind it, the Doppler navigation set and the radios between the
seats, with the same coordinates tools/own/bo105_paint.py uses. Gauges and names that can be read in the pictures
are where they are there. What could not be read is our guess: which of the small gauges shows what, the names of
most switches on the deck, the whole ceiling panel and the breakers.
"""
import math
from levers import Collective
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, SCALE, cur, plane, text

LIGHTS = ["", "INST", "CONS", "OVHD", "GRIP"]
G_ARC, R_ARC, Y_ARC = (70, 165, 84), (200, 46, 34), (222, 176, 40)
FACE, DECK = (50, 45, 47), (36, 35, 37)          # the panel's dark brown, the console's black


# --- the drawing frame of tools/own (bo105_hull.F): x aft from the nose, y up, s to starboard ---------------
def D(x, y, s=0.0):
    return (s, 2.52 - x, y)


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------------
PW, PH, LEAN = .575, .650, math.radians(6)
PC = D(.660 - math.sin(LEAN) * PH / 2, .985 + PH / 2 * math.cos(LEAN), -.185 + PW / 2)
OUTLINE = [(0, 0), (.360, 0), (.360, .225), (.575, .240), (.575, .620), (.540, .650), (.012, .650), (0, .638)]


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel (metres from its lower port corner, as drawn), standing `lift` proud."""
    a, b = u - PW / 2, v - PH / 2
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, u, v, w, h, light="INST", lift=.004, base=FACE, **kw):
    """An instrument's own plate, its middle at (u, v) of the panel. Millimetres inside run from the plate's middle."""
    panel(id, w, h, on_panel(u - w / 2000, v + h / 2000, lift), 84, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


def cut(w, h, c=9):
    return [(c, 0), (w - c, 0), (w, c), (w, h - c), (w - c, h), (c, h), (0, h - c), (0, c)]


def small(id, u, v, name, cal, labels, minor, major, title, arcs=(), over="", r=24, drive=None):
    """One of the little round gauges on its cut-off flange, its name on the panel above it."""
    s = r * 2 + 9
    w = 72 if over and len(over) > 9 else s
    G = inst("i_" + id, u, v + .004 if over else v, s, s + (8 if over else 0), shape=cut(s, s + (8 if over else 0)))
    dial(id, *G(0, 4 if over else 0), r, name, cal, labels, minor, major, title, arcs=arcs, drive=drive)
    if over:
        text(*G(0, -r - 4), over, 3.0)
    del w
    return G


TEN = {k: str(k) for k in range(0, 101, 20)}
# the strip along the top: fire lamps and test buttons
G = inst("i_top", .178, .6285, 330, 25)
for _i, _u in ((1, -80), (2, 72)):
    lamp(f"FIRE{_i}", *G(_u, 2), 38, 15, f"FIRE {_i}", (1, .10, .06), f"FIRE IN ENGINE {_i}", 6)
button("t_ind", *G(0, 4), "TEST IND LIGHTS: hold, every light comes on", 9, 9, None, None, "round", (60, 60, 60)); text(*G(0, -7), "TEST\nIND LIGHTS", 2.6)
button("t_fire1", *G(-138, 4), "TEST FIRE WARN 1: hold, the FIRE 1 light comes on", 9, 9, None, None, "round", (60, 60, 60)); text(*G(-138, -7), "TEST\nFIRE WARN 1", 2.6)
button("t_fire2", *G(137, 4), "TEST FIRE WARN 2: hold, the FIRE 2 light comes on", 9, 9, None, None, "round", (60, 60, 60)); text(*G(137, -7), "TEST\nFIRE WARN 2", 2.6)

# mast moment, rotor and turbines, airspeed
G = inst("i_mm", .058, .529, 96, 146)
dial("mm", *G(0, -28), 36, "MAST MOMENT, per cent: how hard the stiff rotor head bends the mast. Stay out of the red", ((0, 180), (100, 450)), TEN, 5, 20, ("MAST", "MOMENT"), arcs=((0, 65, G_ARC), (65, 80, Y_ARC), (80, 100, R_ARC)))
toggle("mm_test", *G(-20, 42), "MAST MOMENT: CAL and TEST of the gauge", ["CAL", "", "TEST"], 1, side=True, spring=(0, 2), hide=True); text(*G(-34, 29), "CAL", 3); text(*G(-8, 29), "TEST", 3); text(*G(8, 58), "MM", 6)
lamp("MM_LIMIT", *G(30, 42), 12, 12, "", (1, .10, .06), "MAST MOMENT LIMIT", 3); text(*G(30, 29), "LIMIT", 3)
G = inst("i_rpm", .178, .5355, 100, 104)
_RPM = ((0, 180), (120, 495))
dial("nr", *G(0, 0), 46, "ROTOR SPEED (short needle R) and both turbines (1 and 2), per cent", _RPM, {k: str(k) for k in range(0, 121, 10)}, 2, 10, ("% RPM",), arcs=((95, 104, G_ARC), (104, 106, R_ARC)), needle="double_s", length=.66)
item("needle", "np1", *G(0, 0), "Power turbine of engine 1, per cent", r=46, length=.86, look="white", cal=_RPM, drive="np1", up=-.9)
item("needle", "np2", *G(0, 0), "Power turbine of engine 2, per cent", r=46, length=.86, look="small", cal=_RPM, drive="np2", up=.2)
G = inst("i_asi", .300, .5355, 100, 104)
dial("asi", *G(0, 0), 46, "AIRSPEED, knots. Never above 145", ((0, 0), (20, 18), (150, 330)), {k: str(k) for k in range(20, 151, 20)}, 5, 10, ("KNOTS",), arcs=((40, 125, G_ARC), (125, 145, Y_ARC), (145, 147, R_ARC)), drive="ias")

# fuel, horizon, torque
G = inst("i_fuel", .058, .388, 86, 86)
dial("fuel", *G(0, 0), 38, "FUEL QUANTITY, kilograms x100", ((0, -145), (5, 145)), {k: str(k) for k in range(6)}, .25, 1, ("FUEL", "KG x100"), arcs=((0, .7, R_ARC),))
G = inst("i_adi", .180, .4035, 128, 128, lift=.006, base=(26, 26, 27))
item("adi_ball", "p_adi", *G(0, 0), "Attitude indicator", r=50, ratio=1.7, drive="")
item("flag", "p_att_flag", *G(28, 37), "Attitude: no power, or the gyro still running up", w=17, h=8, legend="OFF", drive="att_flag")
knob("adi_pitch", *G(52, 52), "PITCH trim of the attitude indicator", .5, 6, "grey", ends=None)
G = inst("i_tq", .298, .410, 96, 96)
_TQ = ((0, 180), (120, 480))
dial("tq1", *G(0, 0), 43, "TORQUE of both engines, per cent. 86 together, 95 on one", _TQ, {k: str(k) for k in range(0, 121, 20)}, 5, 10, ("TORQUE", "%"), arcs=((0, 71, G_ARC), (71, 86, Y_ARC), (86, 88, R_ARC)), needle="white")
item("needle", "tq2", *G(0, 0), "TORQUE of engine 2, per cent", r=43, length=.8, look="small", cal=_TQ, drive="tq2", up=-.6)

# gas generators, turbine temperatures
_N1 = ((0, 0), (110, 330)); _TOT = ((0, -145), (10, 145))
for _e, _u in ((1, .122), (2, .206)):
    small(f"ng{_e}", _u, .287, f"ENGINE {_e} gas generator (N1), per cent", _N1, {k: str(k) for k in range(0, 101, 10)}, 2, 10, ("% N1",), ((60, 104, G_ARC), (104, 106, R_ARC)), f"ENG {_e}", 33)
    small(f"tot{_e}", _u, .203, f"ENGINE {_e} turbine outlet temperature, C x100", _TOT, {k: str(k) for k in range(0, 11, 2)}, .5, 1, ("TOT", "C x100"), ((3, 7.38, G_ARC), (7.38, 8.1, Y_ARC), (8.1, 8.2, R_ARC)), "", 32)
_P, _T = ((0, -140), (10, 140)), ((-50, -140), (150, 140))
_pl, _tl = {k: str(k) for k in range(0, 11, 2)}, {-50: "-50", 0: "0", 50: "50", 100: "100"}
small("oilp1", .040, .203, "ENGINE 1 oil pressure, bar", _P, _pl, .5, 1, ("BAR",), ((3.4, 6.2, Y_ARC), (6.2, 9, G_ARC), (9, 9.2, R_ARC)), "OIL PRESS 1", 25)
small("oilp2", .040, .118, "ENGINE 2 oil pressure, bar", _P, _pl, .5, 1, ("BAR",), ((3.4, 6.2, Y_ARC), (6.2, 9, G_ARC), (9, 9.2, R_ARC)), "OIL PRESS 2", 25)
small("totd", .122, .118, "TOT DIFF: how much hotter engine 1 runs than engine 2, C", ((-100, -140), (100, 140)), {-100: "2", -50: "1", 0: "0", 50: "1", 100: "2"}, 10, 50, ("C x50",), ((-30, 30, G_ARC),), "TOT DIFF", 25)
small("xmp", .204, .118, "TRANSMISSION oil pressure, bar", ((0, -140), (6, 140)), {k: str(k) for k in range(7)}, .5, 1, ("BAR",), ((.5, 1, R_ARC), (1, 4, G_ARC)), "XMSN PRESS", 25)
small("oilt1", .040, .038, "ENGINE 1 oil temperature, C", _T, _tl, 10, 50, ("C",), ((0, 107, G_ARC), (107, 111, R_ARC)), "OIL TEMP 1", 25)
small("oilt2", .122, .038, "ENGINE 2 oil temperature, C", _T, _tl, 10, 50, ("C",), ((0, 107, G_ARC), (107, 111, R_ARC)), "OIL TEMP 2", 25)
small("xmt", .204, .038, "TRANSMISSION oil temperature, C", _T, _tl, 10, 50, ("C",), ((0, 105, G_ARC), (105, 109, R_ARC)), "XMSN TEMP", 25)

CAPSULES = """
OIL P 1|XMSN OIL P|OIL P 2
CHIP 1|XMSN OIL T|CHIP 2
FUEL P 1|HYD 1|FUEL P 2
FUEL V 1|HYD 2|FUEL V 2
GEN 1|BAT DISCH|GEN 2
INV 1|FUEL LOW|INV 2
ENG 1 OUT|ROTOR RPM|ENG 2 OUT
SAS|DOORS|DOPPLER
VHF-FM 1|PITOT HTR|HEAT ON
LDG LT|VHF-FM 2|EXT PWR
"""
G = inst("caution", .301, .243, 112, 186, base=(38, 34, 36))
for _r, _row in enumerate(CAPSULES.strip().split("\n")):
    for _c, _s in enumerate(_row.split("|")):
        lamp("C_" + _s.replace(" ", "_").replace("-", "_"), *G((_c - 1) * 35.5, -76 + _r * 16.6), 32.5, 14, _s, GRN if _r > 7 else (1, .10, .06) if _s in ("ENG 1 OUT", "ENG 2 OUT", "ROTOR RPM") else AMB, None, 4.4)
G = inst("i_clock", .312, .083, 80, 80)
dial("clk_m", *G(0, 0), 35, "Clock (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84)
item("needle", "clk_h", *G(0, 0), "Clock", r=35, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
item("needle", "clk_s", *G(0, 0), "Clock", r=35, length=.88, look="small", cal=((0, 0), (60, 360)), drive="clk_s")
G = inst("i_vm", .310, .021, 86, 34)
text(*G(0, -10), "ROTOR LOW / HIGH", 3); lamp("RPM_LO", *G(-19, 4), 30, 12, "RPM LOW", (1, .10, .06), "ROTOR TOO SLOW", 4.4); lamp("RPM_HI", *G(19, 4), 30, 12, "RPM HIGH", (1, .6, .06), "ROTOR TOO FAST", 4.4)

# the pilot's wing
G = inst("i_name", .468, .628, 66, 16, light="", lift=.002, base=(26, 24, 25)); text(*G(0, 0), "86 + 87", 7)
G = inst("i_sby", .416, .535, 96, 96)
item("adi_ball", "s_adi", *G(0, 0), "Standby horizon, runs off the battery", r=38, ratio=1.7, drive="s_")
item("flag", "s_att_flag", *G(20, 28), "Standby horizon: no power, or still running up", w=14, h=7, legend="OFF", drive="s_flag")
G = inst("i_rmi", .518, .535, 98, 98)
item("hsi_card", "p_rmi", *G(0, 0), "Compass: the card turns with the aircraft", r=41, plain=True)
item("needle", "p_brg1", *G(0, 0), "Bearing to the destination in the Doppler set", r=40, length=.98, look="single", cal=((0, 0), (360, 360)), drive="brg1", up=1.4)
item("flag", "p_rmi_flag", *G(0, -24), "Compass: no power, or still aligning", w=15, h=7, legend="OFF", drive="hsi_flag")
rotary("slave", *G(-41, 41), "Compass: slaved to magnetic north (SL), or a free gyro (DG)", ["SL", "DG"], 0, -40, 80, 6, "black", hide=True); text(*G(-41, 30.5), "SL DG", 2.6)
G = inst("i_dop", .416, .425, 96, 108)
cur()["boxes"].append((*G(0, -7), 70, 70))
for _a in range(-3, 4):
    line(G(_a * 9, -9.4), G(_a * 9, -4.6), w=.5); line(G(-2.4, -7 + _a * 9), G(2.4, -7 + _a * 9), w=.5)
item("needle", "dop_v", *G(0, -7), "DOPPLER: which way to steer for the destination; at HOVER the drift to the side", r=34, length=.92, look="bar_v", cal=((0, 0), (1, 0)), slide=(.9, 0), drive="dop_v", up=1.0)
item("needle", "dop_h", *G(0, -7), "DOPPLER: at HOVER the drift forward or back", r=34, length=.92, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, .9), drive="dop_h", up=1.6)
item("flag", "dop_flag", *G(22, 18), "Doppler set off, or no power", w=17, h=8, legend="OFF", drive="dop_flag")
rotary("dop_ind", *G(0, 42), "The Doppler indicator shows the course to steer (NAV) or the drift in the hover (HOV)", ["NAV", "HOV"], 0, -60, 120, 7, "pointer", size=3)
G = inst("i_alt", .518, .4245, 98, 98)
dial("alt", *G(0, 0), 42, "ALTIMETER, feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
window("altn", *G(-7, -13), (4, 3, 2), "alt", 5.8, 8.2); text(*G(13, -13), "00", 5.4); text(*G(0, 10), "ALT", 3.0)
window("baro", *G(0, 21), (3, 2, 1, 0), "baro", 4.2, 6.0)
knob("p_baro_set", *G(-41, 41), "Altimeter setting", .5, 6, "black", ends=None)
G = inst("i_data", .416, .309, 96, 112, light="", lift=.002, base=(70, 62, 62))
for _k, _s in enumerate("Bo 105 P  PAH-1||MAX WEIGHT  2400 KG|VNE  145 KT  SEA LEVEL|   135 KT  5000 FT|   125 KT  6 HOT ON|ROTOR  95 - 104 %|TORQUE  2 x 86 %|N1  105 %   TOT  810 C|START  927 C  1 SEC|NO SAS: MAX 100 KT".split("|")):
    if _s:
        text(*G(-42, -46 + _k * 9), _s, 3.2 if _k else 4.0, None, 0, "lm")
G = inst("i_vsi", .518, .313, 98, 98)
dial("vsi", *G(0, 0), 41, "Vertical speed, feet a minute x1000", ((-3, 105), (-2, 156), (-1, 219), (0, 270), (1, 321), (2, 384), (3, 435)), {-3: "3", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 3: "3"}, .5, 1, ("VERT SPEED", "1000 FPM"), drive="vvi")
# the standby compass hangs on the windscreen post
MAG = D(.533, 1.702, 0)
panel("mag_p", 60, 54, (-.030, MAG[1], MAG[2] + .027), 90, light="INST", base=(24, 24, 25), thick=3)
item("compass", "mag", 30, 27, "Standby magnetic compass", r=23)

# --- THE CONSOLE'S SWITCH DECK, right behind the instruments ---------------------------------------------------------------
SCALE[0] = 1.12
CWID = .165
DK1, DK2 = ((.668, .985), (.948, .950)), ((.960, .925), (1.440, .900))


def con(id, deck, u0, v0, w, h, light="CONS", base=DECK, lift=.004, **kw):
    """A box on one of the console's two decks: u0 from its port edge, v0 back from its front edge, millimetres."""
    (x0, y0), (x1, y1) = deck
    run = math.hypot(x1 - x0, y1 - y0) * 1000
    q = lambda d: D(x0 + (x1 - x0) * d / run, y0 + (y1 - y0) * d / run)      # noqa: E731
    pl = plane(q(v0), q(v0 + h))
    t = math.radians(pl["tilt"])
    return panel(id, w, h, (-CWID + u0 / 1000, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t)), pl["tilt"], light=light, base=base, thick=lift * 1000, **kw)


con("c_sas", DK1, 3, 3, 158, 234)
text(30, 7, "WEAPON", 3); toggle("arm", 30, 26, "WEAPON: the HOT missiles leave only at ON", ["ON", "OFF"], 1, tip="red", size=3)
lamp("ARMED", 66, 26, 22, 14, "ARMED", (1, .12, .08), "WEAPONS ARMED", 4.6); lamp("HOTRDY", 66, 44, 22, 11, "HOT", GRN, "A HOT MISSILE IS READY", 4.6)
dial("volt", 122, 34, 21, "VOLTS of the main bus", ((0, -120), (30, 120)), {0: "0", 10: "10", 20: "20", 30: "30"}, 2, 10, ("VOLTS",), arcs=((26, 29, G_ARC),))
bracket(10, 148, 66, 3, "SAS", 3.0)
for _i, (_id, _s, _n) in enumerate((("sas_p", "PITCH", "SAS PITCH: steadies the nose up and down"), ("sas_r", "ROLL", "SAS ROLL: steadies the bank"), ("sas_y", "YAW", "SAS YAW: steadies the nose to the sides"), ("ftrim", "TRIM", "FORCE TRIM: springs that hold the stick where you leave it"))):
    toggle(_id, 20 + _i * 39, 92, _n, ["ON", "OFF"], 1, size=2.7, gap=9.5); text(20 + _i * 39, 77, _s, 2.8)
line((8, 109), (150, 109))
for _i, (_id, _s, _n, _p, _st, _sp) in enumerate((("sas_test", "SAS TEST", "SAS TEST: hold, the SAS light comes on", ["TEST", "OFF"], 1, (0,)), ("hyd_test", "HYD TEST", "HYD TEST: holds one of the two hydraulic systems down", ["1", "", "2"], 1, (0, 2)), ("horn", "HORN", "HORN: the rotor speed warning tone", ["ON", "OFF"], 0, None), ("warn_dim", "WARN LT", "WARNING LIGHTS: bright, or dimmed for the night", ["BRT", "DIM"], 0, None))):
    toggle(_id, 20 + _i * 39, 136, _n, _p, _st, spring=_sp, size=2.7, gap=9.5); text(20 + _i * 39, 120, _s, 2.5)
line((8, 153), (150, 153))
for _i, (_id, _s, _n) in enumerate((("lt_inst", "INSTR", "INSTRUMENT LIGHTS"), ("lt_cons", "CONSOLE", "CONSOLE LIGHTS"), ("lt_flood", "FLOOD", "FLOOD LIGHT in the cockpit, green"))):
    knob(_id, 28 + _i * 51, 196, _n, 0, 17, "black", ends=("OFF", "BRT"), size=2.8); text(28 + _i * 51, 170, _s, 3)

con("c_sys", DK1, 165, 3, 162, 234)
cur()["stripes"].extend(((52, 32, 92, 40), (136, 32, 30, 40)))
for _i, (_id, _s, _n, _p, _st, _sp) in enumerate((("jett_l", "HOT L", "JETTISON of the port HOT tubes", ["JETT", "OFF"], 1, (0,)), ("jett_r", "HOT R", "JETTISON of the starboard HOT tubes", ["JETT", "OFF"], 1, (0,)), ("hyd1", "HYD 1", "HYDRAULIC SYSTEM 1", ["ON", "OFF"], 0, None), ("elt", "ELT", "EMERGENCY LOCATOR: calls for help on the guard frequency", ["ON", "ARM"], 1, None))):
    _u = 20 + _i * 32 if _i < 3 else 136
    cur()["boxes"].append((_u, 32, 21, 33)); toggle(_id, _u, 33, _n, _p, _st, spring=_sp, tip="guard", hide=True); text(_u, 19, _s, 2.3); text(_u, 46, _p[1], 2.2)
ROW = lambda v, rows: [(toggle(_id, 18 + k * 31.5, v, n, p, st, size=2.6, gap=9.5, tip=tip), text(18 + k * 31.5, v - 15, s, 2.5)) for k, (_id, s, n, p, st, tip) in enumerate(rows)]      # noqa: E731
line((8, 58), (154, 58))
ROW(82, (("batt", "BATTERY", "BATTERY", ["ON", "OFF"], 1, "red"), ("ext_pwr", "EXT PWR", "EXTERNAL POWER: only at the base", ["ON", "OFF"], 1, "steel"), ("gen1", "GEN 1", "GENERATOR 1: the starter of engine 1 makes current once it runs", ["ON", "OFF"], 1, "steel"), ("gen2", "GEN 2", "GENERATOR 2: the starter of engine 2 makes current once it runs", ["ON", "OFF"], 1, "steel"), ("bus", "BUS TIE", "BUS TIE: lets one generator feed everything", ["NORM", "OFF"], 0, "steel")))
line((8, 101), (154, 101))
ROW(128, (("pump1", "PUMP 1", "FUEL PUMP 1: feeds engine 1 from the supply tank", ["ON", "OFF"], 1, "steel"), ("pump2", "PUMP 2", "FUEL PUMP 2: feeds engine 2 from the supply tank", ["ON", "OFF"], 1, "steel"), ("xfer", "XFER", "TRANSFER PUMPS: keep the supply tank full from the main tank", ["ON", "OFF"], 1, "steel"), ("inv1", "INV 1", "INVERTER 1: alternating current for the gyros and the SAS", ["ON", "OFF"], 1, "steel"), ("inv2", "INV 2", "INVERTER 2: the spare one, also feeds the missile sight", ["ON", "OFF"], 1, "steel")))
line((8, 147), (154, 147))
ROW(174, (("aice1", "A-ICE 1", "ANTI-ICE, ENGINE 1: hot air to its intake, costs a little power", ["ON", "OFF"], 1, "steel"), ("aice2", "A-ICE 2", "ANTI-ICE, ENGINE 2: hot air to its intake, costs a little power", ["ON", "OFF"], 1, "steel"), ("pitot", "PITOT", "PITOT HEAT: keeps ice out of the airspeed tube", ["ON", "OFF"], 1, "steel"), ("heat", "HEATER", "CABIN HEATER", ["ON", "OFF"], 1, "steel"), ("vent", "VENT", "WINDSCREEN BLOWER, through the two black hoses", ["ON", "OFF"], 1, "steel")))
text(81, 212, "ELECTRIC AND FUEL SYSTEMS", 3); line((8, 200), (154, 200))

con("c_cb", DK1, 3, 241, 324, 38)
for _i, (_id, _s) in enumerate((("cb_start1", "START/1"), ("cb_start2", "START/2"), ("cb_fuel1", "FUEL/1"), ("cb_fuel2", "FUEL/2"), ("cb_fire1", "FIRE/1"), ("cb_fire2", "FIRE/2"), ("cb_sas", "SAS"), ("cb_hot", "HOT"), ("cb_dopp", "DOPP"), ("cb_warn", "WARN/LTS"), ("cb_rpm", "RPM/WARN"), ("cb_horizon", "STBY/HOR"), ("cb_ldg", "LDG/LT"))):
    breaker(_id, 18 + _i * 24, 15, _s, size=2.4)

# --- THE SECOND DECK: Doppler navigation set and radios. The gunner's arm rest stands over its port edge. -----------------------
con("c_map", DK2, 3, 4, 52, 470, base=(44, 43, 45))
text(26, 40, "MAPS", 4); line((8, 52), (44, 52)); line((8, 58), (44, 58))

con("c_dop", DK2, 60, 4, 267, 194)
text(133, 8, "DOPPLER NAVIGATION SET", 3.2)
digits("dopl", 92, 28, (4, 3, 2, 1, 0), "dop_l", 9, 14, (1, .24, .12), "Doppler set, left display")
digits("dopr", 160, 28, (3, 2, 1, 0), "dop_r", 9, 14, (1, .24, .12), "Doppler set, right display")
lamp("DOP_MEM", 214, 22, 26, 10, "MEM", (1, .6, .1), "DOPPLER: flying on its memory", 4.4); lamp("DOP_MAL", 214, 35, 26, 10, "MAL", (1, .15, .08), "DOPPLER: faulty, or no power", 4.4); lamp("DOP_KBD", 244, 28, 22, 10, "KYBD", GRN, "DOPPLER: keys wait for a grid", 4.2)
rotary("dop_disp", 46, 78, "DISPLAY: what the two number windows show", ["WIND", "TKE", "GS", "PP", "DIST", "DEST"], 4, -100, 40, 12, "pointer", size=2.6); text(46, 104, "DISPLAY", 3)
rotary("dop_mode", 46, 146, "MODE of the Doppler set", ["OFF", "LAMP", "TEST", "UTM", "BKUP"], 0, -100, 50, 12, "pointer", size=2.6); text(46, 173, "MODE", 3)
for _i, _k in enumerate(("1", "2", "3", "CLR", "4", "5", "6", "KYBD", "7", "8", "9", "BASE", "-", "0", "-", "ENT")):
    if _k != "-":
        _c, _r = _i % 4, _i // 4
        button("k_" + _k.lower(), 116 + _c * 30, 72 + _r * 28, {"CLR": "CLR: wipes what was typed", "KYBD": "KYBD: then type a grid of six figures", "BASE": "BASE: steer home again", "ENT": "ENT: steer to the grid that was typed"}.get(_k, "Key " + _k), 21, 19, _k, None, "square", (34, 34, 36))
for _id, _v, _s, _w in (("fm1", 202, "VHF-FM 1", "FM 1"), ("fm2", 268, "VHF-FM 2", "FM 2"), ("uhf", 334, "UHF", "UHF")):
    con("c_" + _id, DK2, 60, _v, 267, 62)
    text(236, 9, _s, 3.4)
    rotary(_id + "_mode", 28, 34, f"{_w} radio", ["OFF", "T/R", "GUARD"], 0, -60, 60, 10, "pointer", size=2.6)
    window(_id, 122, 14, (4, 3, 2) if _id != "uhf" else (4, 3, 2), _id + "_khz", 7, 10); text(136.5, 17.5, ".", 9); window(_id + "d", 150, 14, (1, 0), _id + "_khz", 7, 10)
    rotary(_id + "_mhz", 92, 42, f"{_w}: megahertz", [str(k) for k in (range(26, 77) if _id != "uhf" else range(225, 276))], (_i := {"fm1": 10, "fm2": 21, "uhf": 26}[_id]), -165, 6.6, 9, "black", hide=True); text(92, 58, "MHZ", 2.6)
    rotary(_id + "_dec", 152, 42, f"{_w}: decimals", [f".{k * 5:02d}" for k in range(20)], {"fm1": 1, "fm2": 10, "uhf": 8}[_id], -171, 18, 9, "black", hide=True); text(152, 58, "DEC", 2.6)
    knob(_id + "_vol", 204, 36, f"{_w} volume", .6, 9, "grey", "VOL", None); toggle(_id + "_sq", 244, 36, f"{_w} squelch", ["SQ", "OFF"], 0, size=2.6)
con("c_ics", DK2, 60, 400, 267, 74)
text(236, 9, "INTERCOM", 3.2)
for _i, (_id, _s) in enumerate((("ics_1", "FM 1"), ("ics_2", "FM 2"), ("ics_3", "UHF"), ("ics_nav", "NAV"), ("ics_hot", "HOT"))):
    toggle(_id, 20 + _i * 25, 38, f"The pilot listens to {_s}", ["ON", "OFF"], 0 if _i < 3 else 1, size=2.5); text(20 + _i * 25, 22, _s, 2.6)
rotary("ics_sel", 170, 40, "What the pilot's transmit button speaks on", ["ICS", "FM 1", "FM 2", "UHF"], 1, -75, 50, 11, "pointer", size=2.6); knob("ics_vol", 236, 42, "Headset volume", .7, 11, "grey", "VOL", None)

# --- THE CEILING: emergency fuel levers, rotor brake, lights, breakers --------------------------------------------------------------
SCALE[0] = 1.25
OW, OL = 236, 420
FRONT, AFT = D(1.150, 1.848), D(1.570, 1.842)


def over(id, v, h, light="OVHD", lift=.004, **kw):
    f = v / OL
    at = (-OW / 2000, AFT[1] + (FRONT[1] - AFT[1]) * f, AFT[2] + (FRONT[2] - AFT[2]) * f - lift)
    return panel(id, OW, h, at, math.degrees(math.atan2(AFT[2] - FRONT[2], AFT[1] - FRONT[1])), light=light, thick=lift * 1000, base=DECK, **kw)


over("ov_cb", 4, 158)
BRK = "BAT|EXT/PWR|GEN 1|GEN 2|BUS TIE|INV 1|INV 2|PUMP 1|PUMP 2|XFER|A-ICE 1|A-ICE 2|PITOT|HEATER|TQ|N1|TOT|OIL|FUEL/QTY|XMSN|HYD|FM 1|FM 2|UHF|ICS|NAV LT|A-COLL".split("|")
for _i, _s in enumerate(BRK):
    breaker("cb_o" + _s.lower().replace("/", "").replace(" ", "").replace("-", ""), 18 + (_i % 9) * 25, 20 + (_i // 9) * 49, _s, size=2.0)
over("ov_lt", 166, 92)
text(118, 8, "LIGHTS", 3)
for _i, (_id, _s, _n, _p, _st) in enumerate((("lt_anti", "ANTI-COLL", "ANTI-COLLISION LIGHT", ["ON", "OFF"], 1), ("lt_nav", "NAV", "NAVIGATION LIGHTS", ["BRT", "OFF", "DIM"], 1), ("lt_form", "FORM", "FORMATION LIGHTS on the back", ["ON", "OFF"], 1), ("dome", "CABIN", "CABIN LIGHT", ["WHITE", "OFF", "GREEN"], 1), ("wiper", "WIPER", "WINDSCREEN WIPERS", ["FAST", "SLOW", "OFF"], 2))):
    toggle(_id, 26 + _i * 46, 54, _n, _p, _st, size=2.4, gap=11); text(26 + _i * 46, 29, _s, 2.5)
over("ov_lev", 262, 154)
text(40, 12, "EMER FUEL 1", 2.8); text(196, 12, "EMER FUEL 2", 2.8); text(118, 12, "ROTOR BRAKE", 2.8)
for _i, _u in ((1, 40), (2, 196)):
    item("lever", f"fire_t{_i}", _u, 84, f"EMERGENCY FUEL SHUT-OFF, ENGINE {_i}: aft cuts its fuel, against a fire", look="shutoff", pos=["OPEN", "SHUT"], start=0, swing=(-30, 38)); text(_u, 142, "OPEN", 2.6); text(_u, 26, "SHUT", 2.6)
item("lever", "rbrake", 118, 84, "ROTOR BRAKE: aft holds the rotor. Only below 40 % rotor speed", look="brakelever", pos=["OFF", "ON"], start=1, swing=(-34, 36)); text(118, 142, "OFF", 2.6); text(118, 26, "ON", 2.6)
SCALE[0] = 1.0

# --- the pilot's collective: twist grips and their switch box -------------------------------------------------------------------------
LEVER = Collective((.183, .970, .790), (.183, 1.290, .970))
HW, HH = 84, 92
SCALE[0] = 1.15
panel("coll", HW, HH, LEVER.on(-.038, .186, .034), LEVER.tilt, light="GRIP", thick=4, base=(48, 48, 50), rides="collective")
text(24, 6, "STARTER", 2.6); toggle("starter", 24, 22, "STARTER of engine 1 or 2. Let it go (middle) at 58 % N1", ["ENG 1", "", "ENG 2"], 1, tip="red", hide=True, side=True); text(8, 22, "1", 3); text(40, 22, "2", 3)
text(65, 6, "IDLE STOP", 2.3); button("idle_rel", 65, 22, "IDLE STOP: press it to turn a throttle back past idle", 11, 11, None, None, "round", (180, 30, 24))
line((4, 38), (80, 38))
text(22, 43, "LDG LT", 2.3); toggle("ldg_sw", 22, 58, "LANDING LIGHT", ["ON", "OFF"], 1, size=2.3, gap=9); text(62, 43, "N2 TRIM", 2.3); toggle("n2_trim", 62, 58, "N2 TRIM: beeps the rotor speed up or down", ["+", "", "-"], 1, spring=(0, 2), size=3.0, gap=9)
text(42, 78, "1 NEAR   2 FAR", 2.6)
AXIS = (38, -34)
item("lever", "thr2", 0, 0, "THROTTLE 2: the front twist grip", look="sleeve", pos=["OFF", "IDLE", "FLY"], start=0, swing=(-70, 0, 75), span=(-182, -106), axis=AXIS, r=19)
item("lever", "thr1", 0, 0, "THROTTLE 1: the rear twist grip", look="sleeve", pos=["OFF", "IDLE", "FLY"], start=0, swing=(-70, 0, 75), span=(-264, -186), axis=AXIS, r=21)
SCALE[0] = 1.0

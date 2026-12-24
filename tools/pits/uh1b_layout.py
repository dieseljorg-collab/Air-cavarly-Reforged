"""Every panel, switch, knob, lamp and dial of the UH-1H's cockpit (game id uh1b), as data (see sheet.py).

The places were measured off photographs of UH-1 cockpits (project files uh1own/ref/pit): the
instrument panel with the same picture coordinates tools/own/uh1h_paint.py uses, 1010 to the metre;
pedestal and overhead off the museum pictures of a UH-1B's, whose boxes the H kept. What the switches
are called and do follows the operator's manual, TM 55-1520-210-10. The breakers that could not be
read in the pictures were named from the circuits that manual mentions; their order is a guess.
"""
import math
import re
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text

LIGHTS = ["", "PILOT", "COPILOT", "ENGINE", "CONSOLE", "PED"]
YEL, G_ARC, R_ARC = (222, 196, 110), (70, 165, 84), (200, 46, 34)
BASE = (43, 44, 46)


# --- the drawing frame of tools/own (uh1h_hull.F): x aft from the nose, y up, s to starboard ----------------
def D(x, y, s=0.0):
    return (s, 3.66 - x, y)


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------------
PC, LEAN = D(.835, 1.478), math.radians(5)
PW, PH = 1.10, .426
M = lambda px, py: ((px - 178) / 1.010, (py - 187.8) / 1.010)      # noqa: E731


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel (mm from its upper left corner), standing `lift` metres proud."""
    a, b = u / 1000 - PW / 2, PH / 2 - v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, px, py, w, h, name="", light="ENGINE", lift=.004, base=BASE, **kw):
    """An instrument's own plate, its middle at the picture's (px, py). Millimetres inside run from the plate's middle."""
    u, v = M(px, py)
    panel(id, w, h, on_panel(u - w / 2, v - h / 2, lift), 85, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


def small(id, px, py, name, cal, labels, minor, major, title, arcs=(), r=24, light="ENGINE", **kw):
    """One of the little round gauges, on a flange with its corners cut off."""
    s, c = r * 2 + 9, 9
    G = inst("i_" + id, px, py, s, s, light=light, shape=[(c, 0), (s - c, 0), (s, c), (s, s - c), (s - c, s), (c, s), (0, s - c), (0, c)])
    dial(id, *G(0, 0), r, name, cal, labels, minor, major, title, arcs=arcs, **kw)
    return G


def flight(sd, X, light, big):
    """One pilot's flight instruments. sd: "p" (right) or "c" (left)."""
    who = "Pilot's" if sd == "p" else "Copilot's"
    n = lambda s: f"{sd}_{s}"                                   # noqa: E731
    G = inst(n("i_asi"), *X["asi"], 92, 92, light=light)
    dial(n("asi"), *G(0, 0), 40, who + " airspeed, knots", ((0, 0), (20, 22), (40, 62), (150, 344)), {k: str(k) for k in range(0, 141, 20)}, 5, 10, ("KNOTS",), arcs=((123.5, 124.5, R_ARC),), drive="ias")
    G = inst(n("i_alt"), *X["alt"], 92, 92, light=light)
    dial(n("alt"), *G(0, 0), 40, who + " altimeter", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
    window(n("altn"), *G(-7, -12), (4, 3, 2), "alt", 5.4, 7.6); text(*G(12, -12), "00", 5); text(*G(0, -22), "ALT", 3)
    window(n("baro"), *G(0, 20), (3, 2, 1, 0), "baro", 3.6, 5.4)
    knob(n("baro_set"), *G(-38, 38), "Altimeter setting", .5, 5.5, "black", ends=None)
    r = big
    G = inst(n("i_adi"), *X["adi"], r * 2 + 16, r * 2 + 16, light=light, lift=.006)
    item("adi_ball", n("adi"), *G(0, 0), who + " attitude indicator", r=r, ratio=1.7, drive="" if sd == "p" else "c_")
    item("flag", n("att_flag"), *G(r * .55, r * .72), "Attitude: no power, or the gyro still running up", w=17, h=8, legend="OFF", drive="att_flag")
    q = r + 1.5
    if sd == "p":
        knob("adi_roll", *G(-q, q), "ROLL trim of the attitude indicator", .5, 6, "grey", ends=None); knob("adi_pitch", *G(q, q), "PITCH trim of the attitude indicator", .5, 6, "grey", ends=None)
    else:
        item("pull", "adi_cage", *G(q - 1, q - 1), "CAGE: pull and hold, stands the copilot's horizon up", look="cage", travel=.010, start=0, pos=["FREE", "CAGED"])
    G = inst(n("i_rmi"), *X["rmi"], 90, 90, light=light)
    item("hsi_card", n("rmi"), *G(0, 0), who + " radio compass: the card turns with the aircraft", r=39, plain=True)
    item("needle", n("brg2"), *G(0, 0), "Needle 2: bearing to the VOR at the base", r=38, length=.98, look="double", cal=((0, 0), (360, 360)), drive="brg2", up=1.0)
    item("needle", n("brg1"), *G(0, 0), "Needle 1: bearing to the radio beacon at the base (ADF)", r=38, length=.98, look="single", cal=((0, 0), (360, 360)), drive="brg1", up=1.8)
    item("flag", n("rmi_flag"), *G(0, -24), "Compass: no power, or still aligning", w=15, h=7, legend="OFF", drive="hsi_flag")
    G = inst(n("i_vsi"), *X["vsi"], 90, 90, light=light)
    dial(n("vsi"), *G(0, 0), 39.5, who + " vertical speed", ((-6, 96), (-4, 135), (-2, 190), (-1, 228), (0, 270), (1, 312), (2, 350), (4, 405), (6, 444)), {-4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, 0, 0, ("VERTICAL SPEED", "1000 FPM"), drive="vvi")


flight("c", dict(asi=(239, 308), adi=(350, 312), alt=(462, 312), rmi=(351, 424), vsi=(459, 427)), "COPILOT", 42)
flight("p", dict(asi=(984, 330), adi=(1107, 330), alt=(1232, 332), rmi=(1102, 458), vsi=(1229, 434)), "PILOT", 54)

# the dual tachometer: outer scale the engine, inner scale the rotor; at 6600 and 324 the needles lie on each other
G = inst("i_tach", 873, 327, 94, 94, light="PILOT")
_cal = ((0, -150), (72, 150)); _rot = ((0, -150), (353.45, 150))
dial("n2", *G(0, 0), 41, "Engine speed (long needle) and rotor speed (short needle)", _cal, {k: str(k) for k in range(0, 71, 10)}, 2, 10, (), arcs=((64, 66, G_ARC), (66.2, 67, R_ARC)), length=.88)
cur()["dials"].append(dict(id="nr_scale", u=G(0, 0)[0], v=G(0, 0)[1], r=24, cal=_rot, labels={0: "0", 100: "10", 200: "20", 300: "30"}, minor=20, major=100, title=(), arcs=((294, 324, G_ARC), (339, 343, R_ARC)), ring=None, bare=True))
item("needle", "nr", *G(0, 0), "Rotor speed (inner scale, x10)", r=24, length=.95, look="double_s", cal=_rot, drive="nr", up=-1.2)
text(*G(0, 31), "RPM x100", 2.8); text(*G(0, 13), "ROTOR", 2.4); text(*G(0, -34 + 71), "ENGINE", 2.4)

# transmission, engine and fuel, in two columns
small("fuel_psi", 634, 297, "Fuel pressure, psi", ((0, -140), (50, 140)), {k: str(k) for k in range(0, 51, 10)}, 2, 10, ("FUEL", "PSI"), ((5, 35, G_ARC),))
small("fuel_lb", 703, 297, "Fuel quantity, pounds x100", ((0, -140), (16, 140)), {0: "0", 4: "4", 8: "8", 12: "12", 16: "16"}, 1, 4, ("FUEL", "LBS x100"), ((0, 1.7, R_ARC),))
small("eng_psi", 634, 362, "Engine oil pressure, psi", ((0, -140), (100, 140)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, ("ENG OIL", "PSI"), ((24, 26, R_ARC), (80, 100, G_ARC)))
small("eng_c", 703, 362, "Engine oil temperature, C", ((-70, -140), (150, 140)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("ENG OIL", "C"), ((92, 96, R_ARC),))
small("xm_psi", 634, 428, "Transmission oil pressure, psi", ((0, -140), (100, 140)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, ("XMSN OIL", "PSI"), ((29, 31, R_ARC), (40, 60, G_ARC), (69, 71, R_ARC)))
small("xm_c", 703, 428, "Transmission oil temperature, C", ((-70, -140), (150, 140)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("XMSN OIL", "C"), ((109, 113, R_ARC),))
for _id, _px, _py, _r, _nm, _hi, _step, _ttl in (("load_m", 624, 497, 18, "MAIN GEN load", 1.25, .25, "MAIN GEN"), ("load_s", 624, 554, 18, "STBY GEN load", 1.25, .25, "STBY GEN"), ("volt_dc", 704, 501, 26, "DC volts, of the bus the VM knob picks", 30, 5, "VOLTS DC"), ("volt_ac", 704, 570, 26, "AC volts, of the phase the AC knob picks", 150, 25, "VOLTS AC")):
    G = inst("i_" + _id, _px, _py, _r * 2 + 11, _r * 2 + (11 if _r > 20 else 14))
    _lab = {0: "0", .5: ".5", 1.0: "1.0"} if _r < 20 else {k: str(k) for k in ((0, 10, 20, 30) if _hi == 30 else (0, 50, 100, 150))}
    dial(_id, *G(0, -1.5 if _r < 20 else 0), _r, _nm, ((0, -95), (_hi, 95)), _lab, _step / 5 if _r > 20 else .125, _step * 2 if _r > 20 else .5, (), arcs=((26, 28.5, G_ARC),) if _hi == 30 else ((112, 118, G_ARC),) if _hi == 150 else ())
    text(*(G(0, 13) if _r > 20 else G(0, 9)), _ttl, 2.8 if _r > 20 else 2.0)

small("torque", 870, 419, "Torque, psi. Red line 50", ((0, -140), (60, 140)), {k: str(k) for k in range(0, 61, 10)}, 2, 10, ("TORQUE", "PSI"), ((0, 50, G_ARC), (50, 51.5, R_ARC)), light="PILOT")
small("n1", 868, 492, "Gas producer (N1), per cent", ((0, -140), (105, 140)), {k: str(k) for k in range(0, 101, 20)}, 2, 10, ("GAS PROD", "% RPM"), ((101, 103, R_ARC),), light="PILOT", r=25)
small("egt", 866, 565, "Exhaust gas temperature, C x100", ((0, -140), (10, 140)), {k: str(k) for k in range(0, 11, 2)}, .5, 1, ("EXH TEMP", "C x100"), ((4, 6.1, G_ARC), (6.1, 6.25, (222, 176, 40)), (7.6, 7.7, R_ARC)), light="PILOT", r=25)

# radar altimeter
G = inst("i_ralt", 979, 432, 84, 84, light="PILOT")
dial("ralt", *G(0, 0), 36, "Radar altimeter, feet", ((0, 0), (200, 180), (1500, 310)), {0: "0", 50: "5", 100: "10", 150: "15", 200: "2", 500: "5", 1000: "10", 1500: "15"}, 0, 0, (), drive="ralt"); text(*G(0, 9), "ABS ALT  FT", 2.4)
digits("raltd", *G(0, -12), (3, 2, 1, 0), "ralt_dig", 4.4, 6.6, (.45, .9, 1), "Radar altitude, feet")
lamp("RA_LO", *G(-35, -35), 9, 7, "LO", (1, .6, .1), "BELOW THE LOW ALTITUDE SET", 4); lamp("RA_HI", *G(35, -35), 9, 7, "HI", (1, .6, .1), "ABOVE THE HIGH ALTITUDE SET", 4)
rotary("ra_lo", *G(-34, 34), "LO SET: warns below this height. OFF switches the radar altimeter off", ["OFF", "50", "100", "200"], 0, -120, 45, 5.5, "black", hide=True); text(*G(-34, 25), "LO SET", 2.1)
rotary("ra_hi", *G(34, 34), "HI SET: warns above this height", ["500", "1000", "1500"], 2, -60, 45, 5.5, "black", hide=True); text(*G(34, 25), "HI SET", 2.1)

# turn and slip
G = inst("i_turn", 977, 543, 92, 92, light="PILOT")
cur()["dials"].append(dict(id="turn", u=G(0, 0)[0], v=G(0, 0)[1], r=40, cal=((-1, -30), (1, 30)), labels={}, minor=1, major=1, title=(), arcs=(), ring=None))
item("needle", "turn", *G(0, 6), "Turn rate: one mark is a two minute circle", r=40, length=.86, look="white", cal=((-2, -44), (2, 44)), drive="turn")
cur()["tubes"] = [(*G(0, 20), 54, 10)]
item("needle", "slip", *G(0, 20), "Slip: keep the ball in the middle", r=30, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.88, 0), drive="slip")
text(*G(0, 32), "4 MIN TURN", 2.4); text(*G(-27, -20), "L", 3.4); text(*G(27, -20), "R", 3.4)

# course deviation
G = inst("i_cdi", 1100, 560, 88, 88, light="PILOT")
item("hsi_card", "cdi", *G(0, 0), "Course deviation: the ring shows the course picked with OBS", r=39, plain=True, drive="obs")
item("needle", "cdi_v", *G(0, 0), "Left or right of the course to the VOR at the base", r=30, length=.84, look="bar_v", cal=((0, 0), (1, 0)), slide=(.8, 0), drive="cdi", up=1.4)
item("needle", "cdi_h", *G(0, 0), "Glide path to the base, 5 degrees", r=30, length=.84, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, .8), drive="gs", up=2.0)
item("flag", "cdi_to", *G(16, -13), "Flying TO the base on this course", w=12, h=7, legend="TO", drive="cdi_to"); item("flag", "cdi_from", *G(16, 13), "Flying away FROM the base on this course", w=12, h=7, legend="FR", drive="cdi_from")
item("flag", "cdi_off", *G(-16, -13), "No signal: NAV-COMM radio off, or no power", w=14, h=7, legend="OFF", drive="cdi_off")
knob("obs_set", *G(-37, 37), "OBS: the course to fly", 0, 6.5, "grey", ends=None); text(*G(-37, 27.5), "OBS", 2.4)

# marker beacon, clock
G = inst("i_mb", 1170, 556, 34, 84, light="PILOT")
lamp("MB", *G(0, -32), 14, 9, "MB", (1, 1, 1), "MARKER BEACON", 4)
toggle("mb_sens", *G(0, -4), "Marker beacon SENSING", ["HIGH", "LOW"], 1, size=2.4); text(*G(0, -20), "SENSING", 2.2)
knob("mb_vol", *G(0, 28), "Marker beacon volume. Off fully left", 0, 6, "black", ends=None); text(*G(0, 18.5), "VOLUME OFF", 2.0)
G = inst("i_clock", 1237, 545, 76, 76, light="PILOT")
dial("clk_m", *G(0, 0), 32, "Clock (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84)
item("needle", "clk_h", *G(0, 0), "Clock", r=32, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
item("needle", "clk_s", *G(0, 0), "Clock", r=32, length=.88, look="small", cal=((0, 0), (60, 360)), drive="clk_s")
G = inst("i_cargo", 1237, 598, 64, 13, light="PILOT", lift=.003)
lamp("CARGO_ARM", *G(-24, 0), 12, 8, "ARM", AMB, "CARGO RELEASE ARMED", 3.6); text(*G(8, 0), "CARGO RELEASE\nARMED", 2.2)

# along the top under the hood
G = inst("i_fire", 696, 230, 44, 21, light="", base=(24, 24, 25))
lamp("FIRE", *G(0, 0), 32, 13, "FIRE", (1, .10, .06), "FIRE WARNING", 8)
G = inst("i_fuelt", 742, 262, 30, 24)
button("fuel_test", *G(0, -4), "FUEL GAUGE TEST: hold, the quantity needle runs down", 8, 8, None, None, "round", (60, 60, 60)); text(*G(0, 6.5), "FUEL GAUGE\nTEST", 2.0)
G = inst("i_mc", 838, 230, 48, 24, light="", base=(24, 24, 25))
lamp("MC", *G(0, 0), 36, 16, "MASTER\nCAUTION", (1, .62, .08), "MASTER CAUTION (reset it at the CAUTION panel)", 6)
G = inst("i_firet", 908, 232, 46, 24, light="PILOT")
toggle("fire_test", *G(6, 0), "FIRE DETECTOR TEST: hold, the FIRE light comes on", ["PRESS", "TEST"], 1, spring=(0,), hide=True, side=True); text(*G(-12, 0), "FIRE\nDETECTOR\nTEST", 2.2)
G = inst("i_rpm", 976, 236, 42, 21, light="", base=(24, 24, 25))
lamp("RPM", *G(0, 0), 30, 13, "RPM", (1, .10, .06), "RPM WARNING: rotor or engine too slow or too fast", 8)

# code hold, compass slaving, cards
G = inst("i_code", 556, 418, 36, 58, light="COPILOT")
text(*G(0, -23), "IFF CODE", 2.4); toggle("iff_hold", *G(0, -4), "IFF CODE HOLD", ["HOLD", "OFF"], 1, size=2.2, gap=8.5); lamp("IFF_HOLD", *G(0, 20), 14, 9, "HOLD", GRN, "IFF CODE HOLD", 3.6)
G = inst("i_slave", 788, 562, 64, 46, light="PILOT")
text(*G(0, -17), "COMPASS SLAVING", 2.6); toggle("slave", *G(0, 2), "COMPASS: slaved to magnetic north, or a free gyro", ["MAG", "DG"], 0, side=True, size=2.8)
G = inst("i_check", 782, 440, 78, 174, light="", lift=.002, base=(40, 40, 40))
_u, _v = G(0, -78)
for _k, _s in enumerate("PILOT'S CHECK LIST||BEFORE TAKE-OFF|1. RPM - 6600|2. SYSTEMS - CHECK|3. AVIONICS - SET|4. CREW - CHECK||BEFORE LANDING|1. RPM - 6600|2. SYSTEMS - CHECK|3. CREW - ALERT||ENGINE SHUTDOWN|1. THROTTLE - IDLE 2 MIN|2. FORCE TRIM - ON|3. THROTTLE - OFF|4. SWITCHES - OFF".split("|")):
    if _s:
        text(_u, _v + _k * 9, _s, 3.0 if _k in (0, 2, 8, 13) else 2.7, (222, 196, 110) if _k in (0, 2, 8, 13) else None)
G = inst("i_limits", 425, 540, 158, 78, light="", lift=.002, base=(150, 122, 52))
text(*G(0, -33), "AIRSPEED LIMITS  VNE  KNOTS  IAS", 3.2, (30, 24, 12)); text(*G(-40, -26), "GROSS WEIGHT  LB", 2.4, (30, 24, 12))
for _r, _row in enumerate(("PRESS ALT  6600  7500  8500  9500", "S.L.   124   120   112   104", "2000   124   116   108   100", "4000   118   112   104    94", "6000   112   106    98    86", "8000   106   100    90    76", "10000  100    94    82    64")):
    for _c, _s in enumerate(re.split(r"\s{2,}", _row)):
        text(*G(-58 + _c * 29, -17 + _r * 8.2), _s, 2.9, (30, 24, 12))
G = inst("i_card", 560, 312, 54, 84, light="", lift=.002, base=(198, 190, 160))
text(*G(0, -36), "COMPASS CORRECTION", 2.2, "dark")
for _r in range(7):
    text(*G(-12, -27 + _r * 10.5), f"FOR {_r * 30:03d}", 2.3, "dark"); text(*G(13, -27 + _r * 10.5), f"STEER {(_r * 30 + (_r * 7) % 4 - 1) % 360:03d}", 2.3, "dark")

# the standby compass on the hood
panel("mag_p", 68, 62, D(.903, 1.803 + .031, .30 - .034), 90, light="PILOT", base=(24, 24, 25), thick=3)
item("compass", "mag", 34, 31, "Standby magnetic compass", r=25)

# --- PEDESTAL -----------------------------------------------------------------------------------------------------
P0, P1 = (.880, 1.258), (1.565, 1.098)
RUN = math.hypot(P1[0] - P0[0], P1[1] - P0[1]) * 1000
CW = 188


def freq(id, u, v, low, drive, w, h):
    """A radio's frequency on its drums: three for the megahertz, a point, `low` for the rest."""
    a = (w + .4) * low / 2 + 1.6
    b = (w + .4) * 3 / 2 + 1.6
    window(id, u - a, v, (low + 2, low + 1, low), drive, w, h); window(id, u + b, v, tuple(range(low - 1, -1, -1)), drive, w, h)
    text(u - a + b, v + h * .3, ".", h)


def con(id, col, v0, h, name="", light="PED", base=BASE, lift=.004, **kw):
    """A box in the pedestal: col l or r; v0 = millimetres back from the instrument panel."""
    q = lambda d: D(P0[0] + (P1[0] - P0[0]) * d / RUN, P0[1] + (P1[1] - P0[1]) * d / RUN)      # noqa: E731
    pl = plane(q(v0), q(v0 + h))
    t = math.radians(pl["tilt"])
    at = ({"l": -.1905, "r": .0025}[col], pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t))
    return panel(id, CW, h, at, pl["tilt"], name=name, light=light, base=base, thick=lift * 1000, **kw)


con("p_blank1", "l", 2, 40)
con("p_iff", "l", 44, 134)
rotary("iff_code", 30, 22, "Transponder CODE", ["ZERO", "B", "A", "HOLD"], 2, -100, 50, 9, "pointer", size=2.2)
rotary("iff_master", 158, 22, "Transponder MASTER", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -120, 48, 9, "pointer", size=2.2)
lamp("IFF_REPLY", 76, 20, 13, 13, "REPLY", GRN, "TRANSPONDER REPLY", 3); lamp("IFF_TEST", 112, 20, 13, 13, "TEST", GRN, "TRANSPONDER TEST", 3)
for _i, _s in enumerate(("AUDIO", "M-1", "M-2", "M-3/A", "M-C", "RAD")):
    toggle(f"iff_t{_i}", 20 + _i * 29.6, 63, f"Transponder {_s}", ["TEST", "ON", "OUT"], 1 if 0 < _i < 5 else 2, size=2.0, gap=9.5); text(20 + _i * 29.6, 46, _s, 2.6)
line((8, 82), (180, 82))
toggle("iff_4", 20, 106, "MODE 4", ["ON", "OUT"], 1, size=2.2); text(20, 89, "MODE 4", 2.4)
drum("iff_1", 64, 106, 2, "Mode 1 code", None, 8, 11, True, "00", "01234567"); drum("iff_3", 118, 106, 4, "Mode 3/A code", None, 8, 11, True, "1200", "01234567"); text(64, 92, "MODE 1", 2.4); text(118, 92, "MODE 3/A", 2.4)
toggle("iff_ident", 168, 106, "IDENT: hold", ["IDENT", "OUT", "MIC"], 1, spring=(0,), size=2.2); text(94, 126, "TRANSPONDER  APX-72", 2.6)

con("p_vhf", "l", 180, 72)
text(94, 8, "VHF COMM  ARC-134", 2.8)
freq("vhf", 94, 24, 3, "vhf_khz", 6, 9)
rotary("vhf_mhz", 60, 50, "VHF whole megahertz", [str(k) for k in range(116, 150)], 9, -165, 10, 10, "pointer", hide=True); rotary("vhf_dec", 128, 50, "VHF decimals", [f".{k * 25:03d}" for k in range(40)], 27, -175.5, 9, 10, "pointer", hide=True)
rotary("vhf_pwr", 24, 44, "VHF radio", ["OFF", "PWR"], 0, -45, 90, 8, "black", size=2.4); knob("vhf_vol", 164, 44, "VHF volume", .6, 8, "grey", "VOL", None); button("vhf_test", 164, 18, "COMM TEST: opens the squelch", 7, 7, None, None, "round", (60, 60, 60)); text(148, 18, "TEST", 2.2)

con("p_nav", "l", 254, 66)
text(94, 8, "NAV - COMM  ARN-82", 2.8)
freq("nav", 94, 22, 2, "nav_khz", 6, 9)
rotary("nav_mhz", 60, 46, "VOR whole megahertz", [str(k) for k in range(108, 127)], 4, -162, 18, 10, "pointer", hide=True); rotary("nav_dec", 128, 46, "VOR decimals", [f".{k * 5:02d}" for k in range(20)], 6, -171, 18, 10, "pointer", hide=True)
rotary("nav_pwr", 24, 38, "NAV-COMM radio: drives needle 2 and the course indicator", ["OFF", "PWR", "TEST"], 0, -50, 50, 8, "black", size=2.4); knob("nav_vol", 164, 38, "NAV volume", .6, 8, "grey", "VOL", None)

con("p_uhf", "l", 322, 146)
cur()["boxes"].append((116, 26, 128, 42)); text(94, 140, "UHF COMMAND SET  ARC-51BX", 2.6)
for _r in range(6):
    line((56, 12 + _r * 5.6), (176, 12 + _r * 5.6), w=.25)
for _c in range(4):
    for _r in range(5):
        text(62 + _c * 30, 15 + _r * 5.6, f"{_c * 5 + _r + 1:2d}   {226 + (_c * 5 + _r) * 7.35:.1f}", 2.0)
window("uhf_ch", 24, 14, (1, 0), "uhf_ch", 6, 9); rotary("uhf_pre", 24, 38, "UHF PRESET CHANNEL", [str(k) for k in range(1, 21)], 0, -171, 18, 9, "black", hide=True); text(24, 53, "PRESET CHAN", 2.2)
rotary("uhf_mode", 26, 80, "UHF: preset, manual or guard frequency", ["PRESET", "MAN", "GD XMIT"], 0, -40, 50, 9, "pointer", size=2.2)
rotary("uhf_pwr", 162, 80, "UHF radio", ["OFF", "T/R", "T/R+G", "ADF"], 0, -90, 50, 9, "pointer", size=2.2)
toggle("uhf_sq", 94, 60, "UHF SQUELCH DISABLE", ["OFF", "ON"], 0, side=True, size=2.2); text(94, 52, "SQ DISABLE", 2.2); knob("uhf_vol", 138, 60, "UHF volume", .6, 6, "grey", ends=None); text(138, 51, "VOL", 2.2)
freq("uhf", 94, 88, 2, "uhf_khz", 7, 10)
for _i, (_id, _nm, _n, _s, _st) in enumerate((("uhf_k10", "UHF: tens of megahertz", [str(k) for k in range(22, 40)], 0, 18), ("uhf_k1", "UHF: megahertz", [str(k) for k in range(10)], 5, 33), ("uhf_k05", "UHF: 50 kHz steps", [f".{k * 5:02d}" for k in range(20)], 0, 18))):
    rotary(_id, 48 + _i * 46, 116, _nm, _n, _s, -165, _st, 9, "black", hide=True)

con("p_fm", "l", 470, 90)
text(94, 84, "FM COMM  ARC-131", 2.6)
for _i, (_id, _nm, _n, _s) in enumerate((("fm_10", "FM: tens of megahertz", ["3", "4", "5", "6", "7"], 0), ("fm_1", "FM: megahertz", [str(k) for k in range(10)], 6), ("fm_01", "FM: tenths", [str(k) for k in range(10)], 0), ("fm_005", "FM: hundredths", ["0", "5"], 1))):
    rotary(_id, 28 + _i * 44, 32, _nm, _n, _s, -150, 33, 9, "black", hide=True); window(f"fmw{_i}", 28 + _i * 44, 12, (0,), f"fm_d{_i}", 6, 9)
rotary("fm_sq", 34, 66, "FM squelch", ["DIS", "CARR", "TONE"], 1, -45, 45, 9, "pointer", size=2.2); knob("fm_vol", 94, 66, "FM volume", .6, 7, "grey", ends=None); text(94, 53, "VOL", 2.2); rotary("fm_mode", 150, 66, "FM radio", ["OFF", "T/R", "RETRAN", "HOME"], 0, -80, 50, 9, "pointer", size=2.2)

con("p_blank2", "l", 562, 42)
text(94, 21, "NO SMOKING WITHIN 50 FT\nOF AIRCRAFT", 3)
for _id, _col, _v, _who in (("icc", "l", 606, "Copilot"), ("ics", "r", 606, "Pilot")):
    con("p_" + _id, _col, _v, 94)
    text(94, 88, "SIGNAL DIST  C-1611", 2.6); text(94, 6, "RECEIVERS", 2.4)
    for _i, _s in enumerate(("1", "2", "3", "4", "INT", "NAV")):
        toggle(f"{_id}_{_s.lower()}", 22 + _i * 28.8, 24, f"{_who} listens to {dict([('1', 'FM'), ('2', 'UHF'), ('3', 'VHF'), ('4', 'FM 2'), ('INT', 'the intercom'), ('NAV', 'the navigation radio')])[_s]}", ["ON", "OFF"], 0 if _i in (0, 1, 2, 4) else 1, size=2.0, gap=9); text(35 + _i * 28.8, 24, _s, 2.6)
    knob(_id + "_vol", 36, 64, f"{_who}'s volume", .7, 9, "grey", "VOL", None); rotary(_id + "_sel", 116, 64, f"{_who}'s transmitter selector", ["PVT", "INT", "1", "2", "3", "4"], 2, -100, 40, 13, "bar", size=2.8)

con("p_misc", "r", 2, 52)
text(16, 26, "M\nI\nS\nC", 3)
toggle("hyd", 42, 26, "HYD CONT: hydraulic help on all controls", ["ON", "OFF"], 0, size=2.4); text(42, 9.5, "HYD CONT", 2.6)
toggle("ftrim", 82, 26, "FORCE TRIM: springs that hold the stick where you leave it", ["ON", "OFF"], 0, size=2.4); text(82, 9.5, "FORCE TRIM", 2.6)
toggle("cable_cut", 124, 26, "CABLE CUT: cuts the rescue hoist's cable", ["CUT", "OFF"], 1, spring=(0,), tip="guard", size=2.4, hide=True); text(124, 9, "CABLE CUT", 2.6)
toggle("chip", 164, 26, "CHIP DET: which gearbox lit the CHIP DETECTOR light", ["XMSN", "BOTH", "TAIL RTR"], 1, spring=(0, 2), size=2.2)

CAPSULES = """
ENGINE OIL PRESS|AUX FUEL LOW
ENGINE ICING|XMSN OIL PRESS
ENGINE ICE DET|XMSN OIL HOT
ENGINE CHIP DET|HYD PRESSURE
LEFT FUEL BOOST|ENGINE INLET AIR
RIGHT FUEL BOOST|INST INVERTER
ENG FUEL PUMP|DC GENERATOR
20 MINUTE FUEL|EXTERNAL POWER
FUEL FILTER|CHIP DETECTOR
GOV EMER|IFF
"""
con("caution", "r", 56, 126, "Caution panel", light="PED")
for _r, _row in enumerate(CAPSULES.strip().split("\n")):
    for _c, _s in enumerate(_row.split("|")):
        lamp("C_" + _s.replace(" ", "_"), 81 + _c * 66, 10.5 + _r * 11.6, 58, 9.6, _s, AMB, None, 5.2)
text(9, 63, "C\nA\nU\nT\nI\nO\nN", 3.2)
toggle("ca_test", 28, 32, "CAUTION panel: RESET puts out the master caution, TEST lights everything", ["RESET", "", "TEST"], 1, spring=(0, 2), size=2.8, gap=10)
toggle("ca_dim", 28, 90, "CAUTION panel brightness", ["BRIGHT", "DIM"], 0, size=2.8, gap=10)

con("p_eng", "r", 184, 96)
text(11, 48, "E\nN\nG\nI\nN\nE", 3)
toggle("low_audio", 34, 26, "LOW RPM warning tone", ["AUDIO", "OFF"], 0, size=2.4); text(34, 9, "LOW RPM", 2.6)
toggle("main_fuel", 92, 28, "MAIN FUEL: opens the fuel valve and starts both boost pumps", ["ON", "OFF"], 1, tip="red", size=2.8, gap=11); text(92, 9, "MAIN FUEL", 3)
toggle("start_fuel", 146, 28, "START FUEL: feeds the igniters' nozzles while starting", ["ON", "OFF"], 1, size=2.6); text(146, 11, "START FUEL", 2.6)
for _i, _s in enumerate(("LEFT", "RIGHT")):
    toggle("aux_" + _s.lower(), 34 + _i * 30, 72, f"INT AUX FUEL {_s}: no cabin tank is fitted", ["ON", "OFF"], 1, size=2.2, gap=9); text(34 + _i * 30, 56, _s, 2.2)
text(49, 90, "INT AUX FUEL", 2.4)
toggle("gov", 106, 72, "GOV: AUTO holds the rotor's speed; EMER leaves it to your throttle", ["AUTO", "EMER"], 0, tip="red", size=2.8, gap=10.5); text(106, 55, "GOV", 3)
toggle("deice", 156, 72, "ENGINE DE-ICE: hot air round the intake, costs a little power", ["ON", "OFF"], 1, size=2.6); text(156, 55, "DE-ICE", 2.6)

con("p_adf", "r", 282, 96)
text(9, 48, "A\nD\nF", 3); text(94, 90, "ADF  ARN-83", 2.6)
rotary("adf_mode", 40, 66, "ADF: drives needle 1", ["OFF", "ADF", "ANT", "LOOP"], 0, -90, 50, 9, "pointer", size=2.2)
toggle("adf_bfo", 72, 24, "ADF tone (BFO)", ["ON", "OFF"], 1, size=2.2); toggle("adf_loop", 36, 24, "LOOP: turns the aerial by hand", ["L", "", "R"], 1, spring=(0, 2), side=True, size=2.6); text(36, 11, "LOOP", 2.4); text(72, 9.5, "BFO", 2.4)
window("adf", 98, 48, (3, 2, 1, 0), "adf_khz", 7, 10); text(98, 37, "FREQUENCY  KC", 2.2)
G = lambda a, b: (152 + a, 24 + b)      # noqa: E731
dial("adf_tune", *G(0, 0), 16, "ADF signal strength", ((0, -60), (1, 60)), {}, .2, .5, (), length=.85); text(152, 34, "TUNING", 2.2)
rotary("adf_band", 100, 72, "ADF band, kHz", ["190", "400", "850"], 1, -50, 50, 7, "black", size=2.2); knob("adf_f", 156, 66, "ADF TUNE", .45, 12, "grey", ends=None); text(156, 84, "TUNE", 2.2); knob("adf_gain", 70, 66, "ADF volume", .6, 6, "black", ends=None); text(70, 78, "GAIN", 2.2)

con("p_rkt", "r", 380, 74)
rotary("wpn_sel", 34, 36, "Weapon that the sight and the trigger on the stick are set for", ["7.62", "2.75", "40"], 1, -60, 60, 9, "pointer", size=2.8); text(34, 60, "ARMAMENT SEL", 2.4)
rotary("rkt_pair", 86, 36, "RKT PAIR: pairs of rockets for one press", [str(k) for k in range(8)], 1, -140, 40, 9, "pointer", size=3); text(86, 10, "RKT PAIR", 2.6); text(86, 60, "SELECTOR", 2.4)
button("rkt_reset", 128, 34, "RKT RESET: the next salvo starts from the first tubes", 13, 13, None, None, "round", (40, 40, 40)); text(128, 20, "RKT", 2.6); text(128, 50, "RESET", 2.6)
toggle("rkt_jett", 164, 38, "JETTISON of the rocket launchers", ["JETT", "OFF"], 1, spring=(0,), tip="guard", hide=True); text(164, 14, "JETTISON", 2.6)
con("p_arm", "r", 456, 86)
text(10, 43, "A\nR\nM\nA\nM\nE\nN\nT", 2.7)
toggle("gun_sel", 44, 44, "GUN SELECTOR: which minigun fires", ["RIGHT", "ALL", "LEFT"], 1, size=2.8); text(44, 68, "GUN SELECTOR", 2.4)
lamp("ARMED", 98, 26, 16, 16, "ARMED", (1, .12, .08), "WEAPONS ARMED", 3.6); lamp("SAFE", 98, 58, 16, 16, "SAFE", GRN, "WEAPONS SAFE", 3.6)
toggle("arm", 150, 43, "ARMAMENT: the guns and rockets fire only at ARMED", ["ARMED", "SAFE", "OFF"], 2, tip="wide", size=3, gap=13)
con("p_blank3", "r", 544, 60)
text(94, 12, "HEATED BLANKET", 2.4)
for _i in range(2):
    toggle(f"blanket{_i + 1}", 62 + _i * 64, 34, f"HEATED BLANKET {_i + 1} for patients", ["ON", "OFF"], 1, size=2.4)

# --- OVERHEAD ---------------------------------------------------------------------------------------------------------
# Its top edge as drawn is the aft end; the front edge is nearest the windscreen.
OW, OL = 560, 578
SCALE[0] = 1.25
FRONT, AFT = D(1.235, 2.155), D(1.810, 2.215)


def over(id, col, v, h, name="", light="CONSOLE", lift=.004, w=266, **kw):
    f = v / OL
    at = ({"l": -.274, "r": .008}[col], AFT[1] + (FRONT[1] - AFT[1]) * f, AFT[2] + (FRONT[2] - AFT[2]) * f - lift)
    dy, dz = AFT[1] - FRONT[1], AFT[2] - FRONT[2]
    return panel(id, w, h, at, math.degrees(math.atan2(dz, dy)), name=name, light=light, thick=lift * 1000, res=2.3, base=BASE, **kw)


BREAKERS = dict(l="""
ROCKET/JTSN|-|-|ROCKET/CONTR|GUN/CONTR|GUN/POWER|KY-28/|XM-60/SIGHT
IFF/APX 1|IFF/APX 2|-|PROX/WARN|MARKER/BEACON|VHF NAV/ARN-82|LF NAV/ARN-83|INTERCOM/CPLT
HF/ARC-102|-|WIND/WIPER|-|SEARCH LT/PWR|LDG LT/PWR|LDG+SRCH/CONT|ANTI/COLL LT
HEATED/BLKT 1|HEATED/BLKT 2|-|VM NON/ESS BUS|PITOT/TUBE|BLEED/AIR|CABIN HTR/OUTLET|CABIN HTR/AIR
RPM/WARN|ENG/ANTI-ICE|FIRE/DET|J-2/COMPASS|TURN +/SLIP IND|TEMP/IND|HYD/CONT|FORCE/TRIM
""", r="""
-|EXT STORES/JTSN|HOIST/PWR|HOIST/CONTR|HOIST/CUTTER|HOIST/CUTTER 2|-|AUX/PWR
INTERCOM/PILOT|FM 2/ARC-54|CODER/|FM/ARC-131|UHF/ARC-51|VHF/ARC-134|-|-
-|NAV/LIGHTS|DOME/LIGHTS|COCKPIT/LIGHTS|CAUTION/LIGHTS|CONSOLE/PED LTS|INST PNL/LIGHTS|INST SEC/LIGHTS
CARGO/HOOK|CARGO/REL|SPARE/INVTR|INVTR/CONT|MAIN/INVTR|GEN+BUS/RESET|STBY GEN/FIELD|STARTER/RELAY
GOV/CONT|IDLE STOP/REL|LH FUEL/BOOST|RH FUEL/BOOST|FUEL/TRANS|FUEL/VALVES|-|IGNITION/SYS
""")
for _col, _t in BREAKERS.items():
    over("ov_cb_" + _col, _col, 6, 268)
    for _r, _row in enumerate(_t.strip().split("\n")):
        line((3, 3 + _r * 52.4), (263, 3 + _r * 52.4), w=.3)
        for _c, _s in enumerate(_row.split("|")):
            _u, _w = 17 + _c * 33.1, 27 + _r * 52.4
            line((_u + 16.5, _w - 23), (_u + 16.5, _w + 27), w=.3)
            if _s != "-":
                _a, _b = _s.split("/") if "/" in _s else (_s, "")
                item("breaker", "cb_" + re.sub(r"\W+", "_", _s.lower()).strip("_"), _u, _w, f"{_a} {_b}".strip() + " circuit breaker", start=1, pos=["OUT", "IN"], amps="5")
                text(_u, _w - 13.5, _a, 2.1); text(_u, _w + 14, _b, 2.1)

over("ov_dome", "l", 280, 56)
text(12, 28, "D\nO\nM\nE\n \nL\nT", 2.4); toggle("dome", 60, 28, "DOME LT: cabin and cockpit flood light", ["WHITE", "OFF", "GREEN"], 1, size=2.6)
text(150, 28, "P\nI\nT\nO\nT", 2.4); toggle("pitot", 196, 28, "PITOT HTR", ["OFF", "ON"], 0, size=2.6); text(196, 8, "HTR", 2.4)
over("ov_ext", "l", 339, 56)
text(12, 28, "E\nX\nT\n \nL\nT\nS", 2.1); text(94, 6.5, "POSITION", 2.6)
toggle("lt_pos", 58, 31, "POSITION LIGHTS: steady, off or flashing", ["STEADY", "OFF", "FLASH"], 1, size=2.4, gap=9.5); toggle("lt_bri", 138, 31, "POSITION LIGHTS brightness", ["DIM", "BRIGHT"], 1, size=2.4, gap=9.5); toggle("lt_anti", 214, 31, "ANTI COLL: the red beacons", ["OFF", "ON"], 0, size=2.4, gap=9.5); text(214, 6.5, "ANTI COLL", 2.6)
over("ov_misc", "l", 398, 60)
text(12, 30, "M\nI\nS\nC", 2.6); toggle("wiper_sel", 48, 34, "WIPER SEL", ["PILOT", "BOTH", "COPILOT"], 1, size=2.3, gap=9.5); text(48, 7, "WIPER SEL", 2.3)
rotary("wiper", 142, 36, "WIPERS", ["HIGH", "MED", "LOW", "OFF", "PARK"], 3, -140, 50, 9, "pointer", size=2.4); text(142, 6, "WIPERS", 2.4)
toggle("cargo_rel", 224, 34, "CARGO REL: arms the hook's release", ["OFF", "ARM"], 0, size=2.4, gap=9.5); text(224, 7, "CARGO REL", 2.4)
over("ov_heat", "l", 461, 58)
text(12, 29, "C\nA\nB\nI\nN", 2.2); text(21, 29, "H\nT\nG", 2.2)
rotary("bleed", 90, 36, "CABIN HEATING, BLEED AIR", ["OFF", "1", "2", "3", "4"], 0, -90, 45, 10, "pointer", size=2.5); text(90, 7, "BLEED AIR", 2.5)
rotary("aft_out", 194, 36, "CABIN HEATING, AFT OUTLET", ["OFF", "1", "2", "3"], 0, -90, 45, 10, "pointer", size=2.5); text(194, 7, "AFT OUTLET", 2.5)
over("ov_blank", "l", 522, 50)

over("ov_inst", "r", 280, 154)
text(12, 40, "I\nN\nS\nT", 2.8); text(12, 110, "L\nT\nG", 2.8)
for _i, (_id, _s, _w) in enumerate((("lt_console", "CONSOLE", "overhead panel lighting"), ("lt_ped", "PED", "pedestal lighting"), ("lt_sec", "SEC", "flood light on the instrument panel"), ("lt_engine", "ENGINE", "engine instruments lighting"), ("lt_cplt", "COPILOT", "copilot's instruments lighting"), ("lt_pilot", "PILOT", "pilot's instruments lighting"))):
    _u, _w0 = 82 + (_i % 2) * 110, 30 + (_i // 2) * 49
    knob(_id, _u, _w0, f"INST LTG {_s}: {_w}", 0, 11, "bar", None, ("OFF", "BRT"), 2.3); text(_u, _w0 - 19, _s, 2.5)
over("ov_ac", "r", 437, 58)
text(12, 29, "A\nC\n \nP\nW\nR", 2.1)
rotary("ac_phase", 90, 36, "PHASE shown on the AC voltmeter", ["AB", "AC", "BC"], 1, -45, 45, 10, "pointer", size=2.4); text(90, 7, "PHASE  VM", 2.4)
toggle("invtr", 204, 34, "INVTR: makes the 115 volts AC for gyros and gauges", ["SPARE ON", "OFF", "MAIN ON"], 1, size=2.4, gap=10); text(204, 7, "INVTR", 2.5)
over("ov_dc", "r", 498, 74)
text(12, 37, "D\nC\n \nP\nW\nR", 2.3)
toggle("main_gen", 40, 40, "MAIN GEN: driven by the transmission", ["RESET", "OFF", "ON"], 2, spring=(0,), tip="guard", size=2.1, gap=12.5); text(40, 7, "MAIN GEN", 2.4)
rotary("vm", 100, 30, "VM: which bus the DC voltmeter shows", ["BAT", "MAIN\nGEN", "STBY\nGEN", "ESS\nBUS", "NON\nESS"], 3, -100, 50, 9, "pointer", size=2.0)
toggle("ness", 152, 40, "NON-ESS BUS: on by itself, or by hand", ["NORMAL", "MANUAL"], 0, size=2.1); text(152, 7, "NON-ESS BUS", 2.1)
toggle("st_gen", 200, 40, "STARTER GEN: one machine that starts the engine, then makes current", ["START", "STBY GEN"], 0, size=2.1); text(200, 7, "STARTER GEN", 2.1)
toggle("batt", 242, 40, "BAT: battery", ["OFF", "ON"], 0, size=2.4); text(242, 7, "BAT", 2.6)
SCALE[0] = 1.0

# --- the pilot's collective: its head and twist grip ride on the lever --------------------------------------------------
PIVOT, HAND = (.25, 1.96, 1.15), (.25, 2.30, 1.27)
_l = math.hypot(HAND[1] - PIVOT[1], HAND[2] - PIVOT[2])
CD = ((HAND[1] - PIVOT[1]) / _l, (HAND[2] - PIVOT[2]) / _l)                     # along the lever, y and z
CTILT = math.degrees(math.atan2(CD[1], CD[0]))


def on_lever(x, along, up):
    """x to the right, along from the hand towards the head, up off the lever's middle; metres."""
    return (HAND[0] + x, HAND[1] + CD[0] * along - CD[1] * up, HAND[2] + CD[1] * along + CD[0] * up)


HW, HH = 88, 116
panel("coll", HW, HH, on_lever(-.040, .206, .034), CTILT, light="PED", thick=4, base=(34, 34, 35), rides="collective")
text(16, 6, "SL", 2.6); toggle("srch_sw", 20, 22, "SEARCHLIGHT: off, on, or swung away", ["ON", "OFF", "STOW"], 1, size=2.4)
text(66, 6, "LDG LT", 2.6); toggle("ldg_sw", 66, 22, "LANDING LIGHT", ["ON", "OFF"], 1, size=2.4)
line((4, 38), (84, 38))
toggle("ldg_ext", 70, 58, "LANDING LIGHT: swings it out or back", ["EXT", "OFF", "RETR"], 0, size=2.2); text(43, 43, "SRCH CONT", 2.2)
item("button", "srch_cont", 43, 60, "SEARCHLIGHT CONTROL: the light follows your view", w=15, h=15, legend=None, lamp=None, look="round", col=(240, 190, 30), latch=False, glow=(1, 1, 1))
toggle("gov_rpm", 16, 62, "GOV RPM: beeps the governor's speed up or down", ["INCR", "", "DECR"], 1, spring=(0, 2), tip="red", size=2.2)
line((4, 82), (84, 82))
button("idle_rel", 66, 99, "IDLE RELEASE: press it to turn the throttle back past idle", 11, 11, None, None, "round", (180, 30, 24)); text(66, 88, "ENG IDLE REL", 2.2)
item("lever", "throttle", 30, 98, "THROTTLE: the twist grip on the collective", look="grip", pos=["OFF", "START", "IDLE", "FULL"], start=0, swing=(-70, -30, 0, 75)); text(24, 88, "THROTTLE", 2.2)

item("lever", "starter", 84, 62, "START TRIGGER, under the collective's switch box: a tap pulls it, another lets it go", look="trigger", pos=["OFF", "START"], start=0, swing=(0, -20))

# the ignition key, on the pedestal's side below the instrument panel
panel("key_p", 40, 44, D(.878, 1.236, .212), 85, light="ENGINE", base=BASE, thick=4)
text(20, 5, "ENGINE IGNITION", 2.0); item("rotary", "ign_key", 20, 24, "ENGINE IGNITION key", pos=["OFF", "ON"], start=0, degs=[0, 60], r=9, look="black", z=0); text(20, 37.5, "OFF       ON", 2.4)

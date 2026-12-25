"""Every panel, switch, knob, lamp and dial of the C-130H's cockpit (game id c130), as data (see sheet.py).

The panel follows photographs of analogue C-130E/H cockpits: either pilot's instruments round a block of
four engine gauges in seven rows, the radar scope on the hood, throttles and condition levers on the
quadrant between the seats, radios behind it, and the fuel, electrical and starting panels overhead.
No flight manual was to be had. What the switches do follows what is generally known of the type; the order
within the boxes, the radios' faces and the limits marked on the small gauges are guesses. The caution
panel is gathered in one place, on real ones many of its lamps stand beside their gauges.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text

LIGHTS = ["", "PILOT", "COPILOT", "CENTRE", "CONSOLE", "OVERHEAD"]
YEL, G_ARC, R_ARC = (222, 176, 40), (70, 165, 84), (200, 46, 34)
BASE = (46, 47, 49)
SHEET = (256, 256)                                                    # the radar's picture


# --- the drawing frame of tools/own (c130h_hull.F): x aft from the nose, y up, s to starboard ----------------
def D(x, y, s=0.0):
    return (s, 12.60 - x, y + .70)


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------------
PC, LEAN = D(2.13, 2.385), math.radians(7)
PW, PH = 1.90, .620


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel (mm from its upper left corner), standing `lift` metres proud."""
    a, b = u / 1000 - PW / 2, PH / 2 - v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, x, y, w, h, name="", light="CENTRE", lift=.004, base=BASE, **kw):
    """An instrument's own plate, its middle at x, y: millimetres from the panel's lower left corner, as in
    tools/own/c130h_paint.py. Millimetres inside run from the plate's middle."""
    panel(id, w, h, on_panel(x - w / 2, PH * 1000 - y - h / 2, lift), 83, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


def flange(id, x, y, r, light, edge=8, **kw):
    """The square flange of a round instrument, its corners cut off."""
    s, c = r * 2 + edge, r * .30
    return inst("i_" + id, x, y, s, s, light=light, shape=[(c, 0), (s - c, 0), (s, c), (s, s - c), (s - c, s), (c, s), (0, s - c), (0, c)], **kw)


def small(id, x, y, name, cal, labels, minor, major, title, arcs=(), r=28, light="CENTRE", **kw):
    G = flange(id, x, y, r, light, 8)
    dial(id, *G(0, 0), r, name, cal, labels, minor, major, title, arcs=arcs, **kw)
    return G


def flight(sd, cx, light):
    """One pilot's instruments round x = cx. sd: "p" (left) or "c" (right)."""
    who = "Pilot's" if sd == "p" else "Copilot's"
    n = lambda s: f"{sd}_{s}"                                   # noqa: E731
    G = flange(n("asi"), cx - 150, 482, 42, light)
    dial(n("asi"), *G(0, 0), 42, who + " airspeed, knots", ((0, 0), (40, 16), (100, 90), (200, 205), (350, 340)), {0: "", 50: "50", 100: "100", 150: "150", 200: "200", 250: "250", 300: "300", 350: "350"}, 10, 50, ("KNOTS",), arcs=((318, 321, R_ARC),), drive="ias")
    G = flange(n("alt"), cx + 150, 482, 42, light)
    dial(n("alt"), *G(0, 0), 42, who + " altimeter", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
    window(n("altn"), *G(-6, -14), (4, 3, 2), "alt", 5.6, 8.0); text(*G(13, -14), "00", 5.4); text(*G(0, -25), "ALT", 3)
    window(n("baro"), *G(0, 20), (3, 2, 1, 0), "baro", 3.8, 5.6)
    knob(n("baro_set"), *G(-38, 38), "Altimeter setting", .5, 5, "black", ends=None)
    G = inst(n("i_adi"), cx, 480, 136, 136, light=light, lift=.006)
    item("adi_ball", n("adi"), *G(0, 0), who + " attitude indicator", r=57, ratio=1.7, drive="")
    item("flag", n("att_flag"), *G(33, 41), "Attitude: no power, or the gyro still running up", w=18, h=8, legend="OFF", drive="att_flag")
    item("needle", n("cmd_roll"), *G(0, 0), "Steering bar: bank towards it", r=48, length=.70, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive=n("cmd"), up=9.0)
    if sd == "p":
        knob("adi_roll", *G(-59, 59), "ROLL trim of the attitude indicators", .5, 6, "grey", ends=None); knob("adi_pitch", *G(59, 59), "PITCH trim of the attitude indicators", .5, 6, "grey", ends=None)
    G = flange(n("clk"), cx - 150, 384, 32, light)
    dial(n("clk_m"), *G(0, 0), 32, "Clock (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84, drive="clk_m")
    item("needle", n("clk_h"), *G(0, 0), "Clock", r=32, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
    G = inst(n("i_dme"), cx - 150, 300, 84, 56, light=light)
    text(*G(0, -21), "TACAN DISTANCE", 3); digits(n("dme"), *G(0, 1), (2, 1, 0), "tcn_km", 11, 17, AMB, "TACAN: distance to the base, kilometres"); text(*G(5.8, 7), ".", 14); text(*G(0, 20), "KM", 3)
    G = inst(n("i_hsi"), cx, 334, 136, 136, light=light, lift=.005)
    item("hsi_card", n("hsi"), *G(0, 0), who + " compass: the card turns with the aircraft", r=57, plain=True)
    item("needle", n("brg2"), *G(0, 0), "Double needle: bearing to the place picked on the navigation computer", r=55, length=.95, look="double", cal=((0, 0), (360, 360)), drive="brg2", up=1.0)
    item("needle", n("brg1"), *G(0, 0), "Single needle: bearing to the base (TACAN, or the radio beacon)", r=55, length=.95, look="single", cal=((0, 0), (360, 360)), drive=n("brg1"), up=1.8)
    item("flag", n("hsi_flag"), *G(0, -34), "Compass: no power, or still aligning", w=18, h=8, legend="OFF", drive="hsi_flag")
    G = flange(n("vsi"), cx + 150, 384, 38, light)
    dial(n("vsi"), *G(0, 0), 38, who + " vertical speed", ((-6, 100), (-4, 140), (-2, 190), (-1, 228), (0, 270), (1, 312), (2, 350), (4, 400), (6, 440)), {-6: "6", -4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, .5, 1, ("VERTICAL SPEED", "1000 FPM"), drive="vvi")
    G = flange(n("ralt"), cx + 150, 293, 36, light)
    dial(n("ralt"), *G(0, 0), 36, who + " radar altimeter, feet", ((0, -165), (200, 0), (500, 50), (1500, 120)), {0: "0", 50: "50", 100: "1", 150: "150", 200: "2", 500: "5", 1000: "10", 1500: "15"}, 0, 0, (), drive="ralt" if sd == "p" else "c_ralt"); text(*G(0, 12), "FEET", 2.8)
    lamp(n("LO"), *G(-33, -33), 10, 8, "LO", (1, .6, .1), "BELOW THE LOW ALTITUDE SET", 4)
    rotary(n("ra_lo"), *G(33, 33), "RADAR ALTIMETER, LOW SET: warns below this height; OFF switches it off", ["OFF", "100", "300", "600"], 0, -120, 45, 5, "black", hide=True)
    if sd == "p":
        G = flange("oat", cx - 246, 482, 30, light)
        dial("oat", *G(0, 0), 30, "Outside air temperature, C", ((-50, -140), (50, 140)), {-50: "-50", -25: "-25", 0: "0", 25: "25", 50: "50"}, 5, 25, ("AIR", "C"), drive="oat")
    # below: turn and slip, the selectors
    G = inst(n("i_turn"), cx, 220, 104, 74, light=light)
    cur()["dials"].append(dict(id=n("turn_face"), u=G(0, 0)[0], v=G(0, 0)[1], r=32, cal=((-1, -30), (1, 30)), labels={}, minor=1, major=1, title=(), arcs=(), ring=None))
    item("needle", n("turn"), *G(0, 8), "Turn rate: one mark is a four minute circle", r=32, length=.86, look="white", cal=((-2, -44), (2, 44)), drive="turn")
    cur()["tubes"] = [(*G(0, 17), 42, 8.5)]
    item("needle", n("slip"), *G(0, 17), "Slip: keep the ball in the middle", r=25, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.80, 0), drive="slip")
    G = inst(n("i_sel"), cx, 124, 210, 96, light=light)
    rotary(n("n1sel"), *G(-66, 6), "NEEDLE 1: points to the base's TACAN, or to its radio beacon", ["TCN", "ADF"], 0, -45, 90, 11, "pointer", size=3.2); text(*G(-66, -26), "NEEDLE 1", 3.2)
    rotary(n("bar"), *G(4, 6), "STEERING BAR: held heading, TACAN to the base, or the navigation computer's place", ["HDG", "TCN", "NAV"], 2, -60, 60, 11, "pointer", size=3.2); text(*G(4, -26), "STEER BAR", 3.2)
    toggle(n("hdgset"), *G(72, 6), "HEADING SET: a flick makes the present heading the one to steer", ["SET", "OFF "], 1, spring=(0,), size=3.2, gap=11); text(*G(72, -26), "HEADING", 3.2)
    text(*G(0, 41), "FLIGHT DIRECTOR", 3)
    # under the hood
    G = inst(n("i_fire"), cx, 578, 74, 26, light="", base=(24, 24, 25), lift=.003)
    lamp(n("FIRE"), *G(0, 0), 64, 18, "ENGINE FIRE", (1, .10, .06), "FIRE: an engine burns, see the lit handle overhead", 7)


flight("p", 335, "PILOT")
flight("c", 1565, "COPILOT")

G = inst("i_brake", 98, 366, 118, 62, "Parking brake", light="PILOT"); text(*G(0, -22), "PARKING BRAKE", 3.6)
item("pull", "pbrake", *G(-20, 6), "PARKING BRAKE: pull it out to set it", look="tee_s", pos=["OFF", "SET"], start=1, travel=.030, across=True); text(*G(34, 0), "PULL SET", 3); text(*G(34, 11), "PUSH OFF", 3)
G = inst("i_mb", 98, 296, 118, 52, "Marker beacon", light="PILOT"); knob("mb_vol", *G(-28, 4), "MARKER BEACON volume", .4, 9, "black", "MARKER", None); lamp("MB", *G(28, 2), 26, 16, "MB", (1, 1, 1), "MARKER BEACON", 6)

# --- the four engines: No. 1 at the left --------------------------------------------------------------------------------
ROWS = (("tq", "torque, inch pounds x1000", ((0, -145), (20, 145)), {k: str(k) for k in range(0, 21, 5)}, 1, 5, ("TORQUE", "X1000"), ((0, 18, G_ARC), (19.4, 19.8, R_ARC))),
        ("rpm", "speed of turbine and propeller, per cent", ((0, -145), (120, 145)), {k: str(k) for k in range(0, 121, 20)}, 5, 20, ("RPM", "PERCENT"), ((69, 76, YEL), (98, 102, G_ARC), (105.5, 107, R_ARC))),
        ("tit", "turbine inlet temperature (TIT), C x100", ((0, -145), (12, 145)), {k: str(k) for k in range(0, 13, 2)}, .5, 2, ("TIT", "C x100"), ((2, 10.1, G_ARC), (10.1, 10.8, YEL), (10.8, 11.0, R_ARC))),
        ("ff", "fuel flow, pounds an hour x100", ((0, -145), (30, 145)), {k: str(k) for k in range(0, 31, 10)}, 2, 10, ("FUEL", "PPH x100"), ()),
        ("oilt", "oil temperature, C", ((-50, -145), (150, 145)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("OIL", "C"), ((40, 85, G_ARC), (99, 102, R_ARC))),
        ("oilp", "oil pressure, psi", ((0, -145), (100, 145)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, ("OIL", "PSI"), ((35, 60, G_ARC), (60, 62, R_ARC))),
        ("oilq", "oil quantity, gallons", ((0, -145), (14, 145)), {k: str(k) for k in range(0, 15, 4)}, 1, 4, ("OIL", "GAL"), ((0, 4, R_ARC),)))
for _i, (_k, _n, _cal, _lab, _mi, _ma, _t, _arcs) in enumerate(ROWS):
    for _e in range(4):
        small(f"{_k}{_e + 1}", 785 + 70 * _e, 570 - 70 * _i, f"Engine {_e + 1} {_n}", _cal, _lab, _mi, _ma, _t, _arcs, r=29.5 if _i < 4 else 28)

CAP = """
FIRE HANDLE|DOOR OPEN|RAMP OPEN
ENG 1 OIL|ENG 2 OIL|ENG 3 OIL
ENG 4 OIL|PROP LOW OIL|START VALVE
FUEL 1 PRESS|FUEL 2 PRESS|FUEL LOW
FUEL 3 PRESS|FUEL 4 PRESS|XFEED OPEN
GEN 1|GEN 2|APU GEN
GEN 3|GEN 4|BATTERY LOW
UTILITY HYD|BOOSTER HYD|AUX HYD
AUTOPILOT|PITOT HEAT|PARK BRAKE
"""
G = inst("caution", 643, 454, 196, 244, "Caution panel", light="", base=(28, 28, 30), lift=.006)
for _r, _row in enumerate(CAP.strip().split("\n")):
    for _c, _s in enumerate(_row.split("|")):
        lamp("C_" + _s.replace(" ", "_"), *G(-62 + _c * 62, -106 + _r * 26.5), 58, 22, _s, AMB, _s, 6)
SCALE[0] = 1.25
G = inst("i_ca", 643, 268, 196, 104, "Tests", light="CENTRE")
for _id, _x, _n, _a, _w in (("ca_test", -66, "CAUTION PANEL TEST: hold it, every capsule lights", "TEST", "CAUTION"), ("fire_test", 66, "FIRE DETECTOR TEST: hold it, all four fire handles must light", "TEST", "FIRE\nDETECT")):
    toggle(_id, *G(_x, 12), _n, [_a, "OFF "], 1, spring=(0,), size=3.6, gap=13); text(*G(_x, -28), _w, 3.6)
toggle("ca_dim", *G(0, 12), "CAUTION PANEL: bright or dim", ["BRT", "DIM"], 0, size=3.6, gap=13); text(*G(0, -28), "LAMPS", 3.6)
G = inst("i_lsgi", 643, 160, 196, 88, "Low speed ground idle", light="CENTRE"); text(*G(0, -34), "LOW SPEED GROUND IDLE", 3.8)
for _e in range(4):
    button(f"low{_e + 1}", *G(-69 + 46 * _e, 6), f"LOW SPEED GROUND IDLE, engine {_e + 1}: 72 % instead of 100 %, quieter on the ground", 34, 26, f"ENG {_e + 1}", f"LOW{_e + 1}", latch=True, col=(40, 40, 42), glow=GRN)

# --- right of the engines: pressures, landing gear, flaps, trim -----------------------------------------------------------
_p = dict(cal=((0, -145), (4, 145)), labels={k: str(k) for k in range(5)}, minor=.5, major=1, arcs=((2.9, 3.2, G_ARC), (3.45, 3.55, R_ARC)))
for _k, _x, _y, _t, _n in (("util", 1090, 566, "UTILITY", "UTILITY pressure (engines 1 and 2): gear, flaps, brakes, half of the control boost"), ("boos", 1160, 566, "BOOSTER", "BOOSTER pressure (engines 3 and 4): the other half of the control boost"), ("aux", 1230, 566, "AUXILIARY", "AUXILIARY pressure (electric pump): the cargo ramp"), ("brakep", 1300, 566, "BRAKE", "Wheel brake pressure")):
    small(_k, _x, _y, _n + ", psi x1000", title=(_t, "PSI x1000"), **_p)
G = inst("gearp", 1110, 408, 132, 226, "Landing gear", light="CENTRE", lift=.005)
text(*G(0, -102), "LANDING GEAR", 4); item("lever", "gear", *G(-34, 20), "LANDING GEAR: up or down. It stays down with weight on the wheels", look="gear", pos=["UP", "DOWN"], start=1, swing=(28, -28)); text(*G(-34, -72), "UP", 5); text(*G(-34, 100), "DOWN", 5)
for _k, _x, _y in (("NOSE", 34, -46), ("LEFT", 18, 2), ("RIGHT", 50, 2)):
    lamp("G_" + _k, *G(_x, _y), 28, 24, _k, GRN, f"{_k} gear is down and locked", 5)
text(*G(34, 46), "HANDLE LIT:\nMOVING", 3)
small("flapg", 1228, 460, "Flaps, per cent", ((0, -120), (100, 120)), {0: "UP", 25: "25", 50: "50", 75: "75", 100: "DN"}, 5, 25, ("FLAPS", "%"), r=38, drive="flap")
small("trim_e", 1320, 460, "Elevator trim, degrees", ((-6, -120), (6, 120)), {-6: "DN", 0: "0", 6: "UP"}, 1, 2, ("ELEV", "TRIM"), r=30, drive="trim_e")
small("hook", 1228, 360, "Load in the hold, pounds x1000", ((0, -145), (50, 145)), {k: str(k) for k in range(0, 51, 10)}, 2, 10, ("CARGO", "LBS x1000"), ((42, 43, R_ARC),), r=38, drive="cargo")
small("cabin", 1320, 360, "Cabin altitude, feet x1000", ((0, -145), (50, 145)), {k: str(k) for k in range(0, 51, 10)}, 2, 10, ("CABIN", "ALT x1000"), r=30, drive="cabin")
G = inst("adsp", 1238, 216, 252, 130, "Aerial delivery", light="CENTRE")
text(*G(0, -54), "AERIAL DELIVERY SYSTEM", 4); line(G(-40, -44), G(-40, 60)); line(G(50, -44), G(50, 60))
toggle("ramp", *G(-84, 16), "RAMP AND DOOR: needs AUXILIARY pressure. Below 150 knots", ["OPEN", "CLOSED"], 1, tip="wide", size=3.8, gap=17); text(*G(-84, -32), "RAMP AND DOOR", 3.4)
toggle("jump", *G(4, 16), "JUMP LIGHT: GREEN starts the drop of what is in the hold, off GREEN stops it", ["GREEN", "OFF ", "RED"], 1, tip="red", size=3.8, gap=17); text(*G(4, -32), "JUMP LIGHT", 3.4)
lamp("JGREEN", *G(88, -20), 44, 22, "GREEN", GRN, "The jumpmaster has a green light", 6); lamp("JRED", *G(88, 8), 44, 22, "RED", RED_, "The jumpmaster has a red light", 6); lamp("JLOAD", *G(88, 36), 44, 22, "LOADED", (1, 1, 1), "There is a load in the hold", 6)

# --- along the lower edge: hydraulics, propellers -----------------------------------------------------------------------------
G = inst("strip", 960, 52, 960, 82, "Hydraulics and propellers", light="CENTRE")
text(*G(-370, -32), "ENGINE PUMPS", 4)
for _e in range(4):
    toggle(f"hpump{_e + 1}", *G(-440 + 47 * _e, 8), f"HYDRAULIC PUMP on engine {_e + 1}: {'UTILITY' if _e < 2 else 'BOOSTER'} system", ["ON", "OFF"], 0, size=3.6, gap=13); text(*G(-440 + 47 * _e, -20), str(_e + 1), 3.6)
line(G(-262, -36), G(-262, 36)); text(*G(-165, -32), "SUCTION BOOST PUMPS", 4)
toggle("sb_util", *G(-212, 8), "SUCTION BOOST PUMP, UTILITY: feeds the pumps on engines 1 and 2", ["ON", "OFF"], 1, size=3.6, gap=13); text(*G(-212, -20), "UTILITY", 3.4); toggle("sb_boos", *G(-116, 8), "SUCTION BOOST PUMP, BOOSTER: feeds the pumps on engines 3 and 4", ["ON", "OFF"], 1, size=3.6, gap=13); text(*G(-116, -20), "BOOSTER", 3.4)
line(G(-66, -36), G(-66, 36)); text(*G(-20, -32), "AUX PUMP", 4); toggle("sb_aux", *G(-20, 8), "AUXILIARY PUMP: electric, for the cargo ramp", ["ON", "OFF"], 1, size=3.6, gap=13)
line(G(26, -36), G(26, 36)); text(*G(86, -32), "SYNCHROPHASER", 4); rotary("sync", *G(86, 8), "SYNCHROPHASER: keeps the four propellers in step, takes the beat out of the noise", ["OFF", "ENG 2", "ENG 3"], 1, -70, 70, 13, "pointer", size=3.4)
line(G(150, -36), G(150, 36)); text(*G(205, -32), "ANTI-SKID", 4); toggle("askid", *G(205, 8), "ANTI-SKID: keeps the wheels from locking", ["ON", "OFF"], 0, size=3.6, gap=13)
line(G(258, -36), G(258, 36)); text(*G(316, -32), "COMPASS", 4); toggle("slave", *G(316, 8), "COMPASS: slaved to magnetic north, or a free gyro", ["SLAVED", "FREE"], 0, size=3.4, gap=13)
line(G(372, -36), G(372, 36)); text(*G(424, -32), "TAXI LIGHT", 4); toggle("taxi", *G(424, 8), "TAXI LIGHT", ["ON", "OFF"], 1, size=3.6, gap=13)

SCALE[0] = 1.0
# the radar scope on the hood, and the standby compass on the centre post
_c = D(2.191, 2.385 + .31 + .175)
panel("radar", 206, 206, (-.103, _c[1] - .008, _c[2] + .103), 90, name="Radar", light="CENTRE", base=(26, 26, 27), thick=6)
screen("radar_scr", 103, 98, 158, 158, "Radar: the ground ahead, base and landing zones, your nose is up", (0, 0, 1, 1), round=True)
rotary("rad_mode", 18, 188, "RADAR: OFF, or MAP", ["OFF", "MAP"], 0, -40, 80, 8, "pointer", hide=True); text(18, 172, "RADAR", 4); rotary("rad_range", 188, 188, "RADAR RANGE: 5, 10 or 20 km", ["5", "10", "20"], 1, -50, 50, 8, "pointer", hide=True); text(188, 172, "RANGE", 4)
_c = D(2.060, 3.13)
panel("mag_p", 56, 50, (-.028, _c[1], _c[2] + .025), 90, light="CENTRE", base=(24, 24, 25), thick=3)
item("compass", "mag", 28, 25, "Standby magnetic compass", r=20)

# --- QUADRANT: the drum between the seats, its flats 10 degrees each -------------------------------------------------------------
QX, QY, QR, QW = 2.71, 2.000, .275, .46
FLATS = range(-45, 50, 10)                                          # the middle of each, degrees forward of straight up


def drum_at(a, d=0.0):
    t = math.radians(a)
    return QX - (QR + d) * math.sin(t), QY + (QR + d) * math.cos(t)


THR = [65 + 50 * k for k in range(4)]                               # mm from the port edge
CND = [275 + 40 * k for k in range(4)]
FLP = 438
SLOTS = [(u, -35, 35) for u in THR] + [(u, -35, 35) for u in CND] + [(FLP, -25, 35)]
WORDS = {-25: ((31, "FLIGHT\nIDLE"), (245, "FEATHER")), -15: ((416, "DN"),), 5: ((416, "50"),), -5: ((245, "GRD\nSTOP"),), 15: ((245, "RUN"),), 25: ((31, "TAKE\nOFF"), (245, "AIR\nSTART"), (416, "UP")), -45: ((140, "THROTTLES"), (335, "CONDITION"), (428, "FLAPS"))}
SCALE[0] = 1.0
for _a in FLATS:
    _h = 2 * QR * math.sin(math.radians(5)) * 1000
    panel(f"q{_a}", QW * 1000, _h, light="CONSOLE", base=(40, 41, 43), thick=1.5, name="Quadrant", **plane(D(*drum_at(_a + 5, .0015), -QW / 2), D(*drum_at(_a - 5, .0015), -QW / 2)))
    for _u, _s in WORDS.get(_a, ()):
        text(_u, _h * (.5 if _a > -45 else .68), _s, 6.0 if _a > -45 else 6.4)
    if _a == -45:
        for _us in (THR, CND):
            for _e, _u in enumerate(_us):
                text(_u, _h * .24, str(_e + 1), 7)
    _deep = QR * math.cos(math.radians(5)) * 1000
    if _a == 5:
        for _e, _u in enumerate(CND):
            item("lever", f"cond{_e + 1}", _u, _h / 2, f"CONDITION LEVER {_e + 1}: FEATHER turns the blades edge on and stops the engine, GROUND STOP stops it on the ground, RUN, AIR START", look="cond", pos=["FEATHER", "GRD STOP", "RUN", "AIR START"], start=1, swing=(35, 13, -9, -23), deep=_deep)
        item("lever", "flaps", FLP, _h / 2, "FLAPS: up, 50 for take-off, 100 for landing. They need UTILITY pressure", look="flaplever", pos=["UP", "50", "100"], start=0, swing=(-19, 9, 25), deep=_deep)

# --- PEDESTAL behind it --------------------------------------------------------------------------------------------------------------
P0, P1 = (2.965, 2.105), (3.585, 2.060)
BW, COL = 150, (3, 155, 307)
_ln = math.hypot(P1[0] - P0[0], P1[1] - P0[1]) * 1000


def ped(id, col, v, h, name="", light="CONSOLE", base=BASE, lift=.004, w=BW, **kw):
    q = lambda d: D(P0[0] + (P1[0] - P0[0]) * d / _ln, P0[1] + (P1[1] - P0[1]) * d / _ln)      # noqa: E731
    pl = plane(q(v), q(v + h)); t = math.radians(pl["tilt"])
    return panel(id, w, h, ((COL[col] - QW * 500) / 1000, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t)), pl["tilt"], name=name, light=light, base=base, thick=lift * 1000, **kw)


SCALE[0] = 1.15
ped("nav", 0, 4, 206, "Navigation computer")
text(75, 11, "NAVIGATION COMPUTER", 3.6)
digits("d_brg", 40, 32, (2, 1, 0), "dop_brg", 9, 14, GRN, "Navigation: bearing to the place picked, degrees"); text(40, 47, "BEARING", 3)
digits("d_km", 108, 32, (2, 1, 0), "dop_km", 9, 14, GRN, "Navigation: distance to the place picked, kilometres"); text(112.8, 37, ".", 12); text(108, 47, "KM", 3)
digits("d_kt", 40, 66, (2, 1, 0), "dop_kt", 9, 14, GRN, "Navigation: speed over the ground, knots"); text(40, 81, "GND SPEED", 3)
digits("d_trk", 108, 66, (2, 1, 0), "dop_trk", 9, 14, GRN, "Navigation: track over the ground, degrees"); text(108, 81, "TRACK", 3)
rotary("dop_dest", 75, 124, "DESTINATION: 0 is the base, 1 to 8 the landing zones, DZ the drop zone from the MENU", [str(k) for k in range(9)] + ["DZ"], 0, -135, 30, 15, "pointer", size=4); text(75, 96, "DESTINATION", 3.2)
rotary("dop_mode", 44, 178, "NAVIGATION COMPUTER", ["OFF", "TEST", "ON"], 0, -50, 50, 11, "pointer", size=3); knob("dop_dim", 116, 178, "Navigation computer: brightness of the figures", .8, 9, "black", "DIM", None)

ped("apilot", 1, 4, 206, "Autopilot")
text(75, 11, "AUTOPILOT", 4.2)
toggle("ap", 40, 50, "AUTOPILOT: steadies the aeroplane as ASSIST does. OFF is the bare yoke", ["ON", "OFF"], 1, tip="red", size=3.6, gap=14); text(40, 26, "ENGAGE", 3.2); lamp("AP_ON", 108, 38, 40, 15, "ENGAGED", GRN, "The autopilot steadies the aeroplane", 5); lamp("AP_OFF", 108, 60, 40, 15, "OFF", AMB, "Nothing steadies the aeroplane", 5)
line((8, 84), (142, 84)); text(75, 84, " HOLD ", 3, "box")
button("af_hdg", 42, 108, "HEADING HOLD: the steering bar holds this heading", 40, 26, "HDG", "AF_HDG", latch=True, col=(40, 40, 42), glow=GRN); button("af_alt", 108, 108, "ALTITUDE: remembers this height, warns 100 feet off it", 40, 26, "ALT", "AF_ALT", latch=True, col=(40, 40, 42), glow=GRN)
line((8, 134), (142, 134)); knob("yaw_trim", 42, 172, "RUDDER TRIM", .5, 12, "bar", "RUDDER TRIM", ("L", "R")); knob("roll_trim", 108, 172, "AILERON TRIM", .5, 12, "bar", "AILERON TRIM", ("L", "R"))

ped("lights", 2, 4, 206, "Lights")
text(75, 11, "INSIDE LIGHTS", 4)
for _k, (_id, _s, _n) in enumerate((("lt_pilot", "PILOT", "Pilot's instruments"), ("lt_cplt", "COPILOT", "Copilot's instruments"), ("lt_centre", "ENGINE", "Engine instruments"), ("lt_cons", "PEDESTAL", "Pedestal"), ("lt_over", "OVERHEAD", "Overhead panel"), ("lt_flood", "FLOOD", "Flood"))):
    _u, _v = 40 + 70 * (_k % 2), 42 + 56 * (_k // 2)
    knob(_id, _u, _v, _n + " lights", 0, 11, "grey", None, None); text(_u, _v - 18, _s, 3.2); text(_u - 14, _v + 15, "OFF", 2.6); text(_u + 14, _v + 15, "BRT", 2.6)

# radios: whole megahertz and decimals on two knobs, the frequency on drums
def radio(id, col, v, title, first, last, start, dec, dec0, who):
    ped(id, col, v, 134, title)
    text(75, 10, title, 3.8)
    a, b = 45, 104
    window(id + "a", a, 31, (5, 4, 3), id + "_khz", 11, 16); window(id + "b", b, 31, (2, 1, 0), id + "_khz", 11, 16); text((a + b) / 2, 37, ".", 10)
    n = last - first + 1
    rotary(id + "_mhz", 42, 67, title + ", whole megahertz", [str(first + k) for k in range(n)], start - first, -165, 330 / (n - 1), 11, "black", hide=True)
    rotary(id + "_dec", 108, 67, title + ", decimals", [f".{k:03d}" for k in dec], dec.index(dec0), -165, 330 / (len(dec) - 1), 11, "black", hide=True)
    text(42, 84, "MHz", 3); text(108, 84, "kHz", 3)
    rotary(id + "_mode", 42, 112, who, ["OFF", "T/R", "GUARD"] if id != "hf" else ["OFF", "USB", "AM"], 0, -50, 50, 9, "pointer", size=2.8); knob(id + "_vol", 110, 112, title + " volume", .6, 9, "black", "VOL", None)


Q = lambda s: [k * s for k in range(1000 // s)]      # noqa: E731
radio("uhf", 0, 214, "UHF RADIO", 225, 260, 243, Q(25), 0, "UHF RADIO")
radio("vhf", 1, 214, "VHF RADIO", 116, 151, 127, Q(25), 850, "VHF RADIO")
radio("fm", 2, 214, "FM RADIO", 26, 69, 41, Q(50), 50, "FM RADIO, to the troops on the ground")

ped("tacan", 0, 352, 134, "TACAN")
text(75, 10, "TACAN", 3.8); window("tcnw", 75, 31, (2, 1, 0), "tcn_ch", 11, 16); text(110, 33, "X", 4)
rotary("tcn_10", 42, 67, "TACAN channel, tens; the base's is 26X", [str(k) for k in range(13)], 2, -150, 25, 11, "black", hide=True); rotary("tcn_1", 108, 67, "TACAN channel, units", [str(k) for k in range(10)], 6, -135, 30, 11, "black", hide=True)
rotary("tcn_mode", 75, 110, "TACAN: bearing and distance to the base", ["OFF", "REC", "T/R"], 0, -50, 50, 9, "pointer", size=2.8)
ped("adf", 1, 352, 134, "ADF radio")
text(75, 10, "ADF", 3.8); window("adfw", 75, 31, (3, 2, 1, 0), "adf_khz", 11, 16); text(118, 33, "kHz", 3)
rotary("adf_100", 30, 67, "ADF, hundreds of kHz; the base's beacon is 602", [str(k) for k in range(2, 18)], 4, -150, 20, 11, "black", hide=True); rotary("adf_10", 75, 67, "ADF, tens of kHz", [str(k) for k in range(10)], 0, -135, 30, 11, "black", hide=True); rotary("adf_1", 120, 67, "ADF, units of kHz", [str(k) for k in range(10)], 2, -135, 30, 11, "black", hide=True)
rotary("adf_mode", 42, 112, "ADF RECEIVER: needle 1 to the base's radio beacon", ["OFF", "ADF", "ANT"], 0, -50, 50, 9, "pointer", size=2.8); knob("adf_vol", 110, 112, "ADF volume", .5, 9, "black", "VOL", None)
radio("hf", 2, 352, "HF RADIO", 2, 29, 5, Q(50), 700, "HF RADIO, for long distances")

for _i, (_id, _w) in enumerate((("p", "Pilot's"), ("c", "Copilot's"))):
    ped("ics_" + _id, _i * 2, 490, 126, _w + " intercom")
    text(75, 10, ("PILOT" if _id == "p" else "COPILOT") + " INTERCOM", 3.6)
    for _k, _s in enumerate(("ICS", "UHF", "VHF", "FM", "HF", "NAV")):
        toggle(f"ics_{_id}{_k}", 18 + _k * 22.8, 40, f"{_w} intercom: listen to {_s}", ["ON", "OFF"], 0 if _k < 4 else 1, hide=True); text(18 + _k * 22.8, 25, _s, 3)
    rotary(f"ics_{_id}_mic", 48, 92, _w + " microphone goes to", ["ICS", "UHF", "VHF", "FM", "HF"], 0, -90, 45, 12, "pointer", size=2.8); knob(f"ics_{_id}_vol", 114, 92, _w + " intercom volume", .7, 10, "black", "VOL", None)
ped("iff", 1, 490, 126, "Transponder")
text(75, 10, "IFF", 3.8); drum("iff_1", 34, 32, 2, "Mode 1 code", None, 9, 13, True, "00", "01234567"); drum("iff_3", 100, 32, 4, "Mode 3/A code", None, 9, 13, True, "1200", "01234567"); text(34, 48, "MODE 1", 2.8); text(100, 48, "MODE 3/A", 2.8)
rotary("iff_master", 48, 92, "TRANSPONDER MASTER", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -110, 50, 11, "pointer", size=2.8); toggle("iff_ident", 120, 78, "IDENT: hold", ["IDENT", "OUT"], 1, spring=(0,), size=2.8, gap=11); lamp("IFF_REPLY", 120, 110, 22, 11, "REPLY", GRN, "Transponder answers", 3.8)

# --- OVERHEAD: v runs forward, from its aft edge ------------------------------------------------------------------------------------
FRONT, AFT = (2.300, 3.270), (2.880, 3.485)
OW, OL = 1100, math.hypot(FRONT[0] - AFT[0], FRONT[1] - AFT[1]) * 1000


def over(id, u0, v, w, h, name="", lift=.004, **kw):
    a, b = D(*AFT), D(*FRONT)
    f = v / OL
    t = math.atan2(a[2] - b[2], a[1] - b[1])
    n = (-math.sin(t), math.cos(t))                        # out of the panel, down into the cockpit
    at = ((u0 - OW / 2) / 1000, a[1] + (b[1] - a[1]) * f + n[0] * lift, a[2] + (b[2] - a[2]) * f + n[1] * lift)
    return panel(id, w, h, at, math.degrees(t), name=name, light="OVERHEAD", thick=lift * 1000, base=BASE, res=1.75, **kw)


SCALE[0] = 2.05
# aft row: anti-icing, starting, outside lights
over("ov_ice", 6, 6, 262, 148, "Anti-icing")
text(131, 10, "ANTI-ICING", 4)
for _k, (_id, _s, _n) in enumerate((("pitot", "PITOT", "PITOT HEAT"), ("nesa", "WINDSHIELD", "WINDSHIELD HEAT"), ("pice", "PROPS", "PROPELLER DE-ICING"), ("wice", "WING", "WING AND TAIL ANTI-ICING: hot engine air, costs some power"), ("eice", "ENGINES", "ENGINE INLET ANTI-ICING: costs some power"))):
    toggle(_id, 32 + 49.5 * _k, 86, _n, ["OFF", "ON"], 0, size=3.6, gap=16); text(32 + 49.5 * _k, 52, _s, 3)
over("ov_start", 274, 6, 552, 148, "Engine start")
text(276, 10, "ENGINE START", 4.6)
for _e in range(4):
    _u = 78 + 132 * _e
    toggle(f"st{_e + 1}", _u, 84, f"START {_e + 1}: hold START a moment, the starter then turns engine {_e + 1} with APU air and lets go by itself. RUN keeps it ready, STOP cuts its fuel", ["STOP", "RUN", "START"], 0, spring=(2,), tip="red", size=3.8, gap=20); text(_u, 28, f"ENGINE {_e + 1}", 3.8)
    lamp(f"ST{_e + 1}", _u, 132, 62, 16, "STARTER", GRN, f"Starter {_e + 1} turns", 5)
    if _e: line((_u - 66, 24), (_u - 66, 140))
over("ov_ext", 832, 6, 262, 148, "Outside lights")
text(131, 10, "OUTSIDE LIGHTS", 4)
for _k, (_id, _s, _n, _p3) in enumerate((("anti", "ANTI-COLL", "ANTI-COLLISION LIGHTS: red, above and below", ["OFF", "ON"]), ("lt_pos", "NAVIGATION", "NAVIGATION LIGHTS", ["OFF", "DIM", "BRT"]), ("lt_form", "FORMATION", "FORMATION LIGHTS on the back and the wings", ["OFF", "ON"]), ("ldg", "LANDING", "LANDING LIGHTS under the wings", ["OFF", "ON"]))):
    toggle(_id, 36 + 63 * _k, 86, _n, _p3, 0, size=3.6, gap=17); text(36 + 63 * _k, 50, _s, 3)
# middle row: APU, electrical power, bleed air
over("ov_apu", 6, 160, 262, 164, "Auxiliary power unit")
text(131, 10, "AUXILIARY POWER UNIT", 4)
toggle("app", 60, 92, "APU: hold START until it lights, it then stays at RUN", ["STOP", "RUN", "START"], 0, spring=(2,), tip="red", size=3.8, gap=20); text(60, 52, "CONTROL", 3.4)
dial("app_rpm", 142, 90, 32, "APU speed, per cent", ((0, -130), (120, 130)), {0: "0", 50: "50", 100: "100"}, 10, 50, ("APU", "PERCENT"), arcs=((95, 105, G_ARC),))
toggle("apu_door", 218, 92, "APU AIR DOOR", ["CLOSE", "OPEN"], 1, size=3.6, gap=17); text(218, 52, "AIR DOOR", 3.2)
over("ov_elec", 274, 160, 552, 164, "Electrical power")
text(276, 10, "ELECTRICAL POWER", 4.6)
toggle("batt", 36, 100, "BATTERY", ["OFF", "ON"], 0, tip="red", size=3.8, gap=17); text(36, 62, "BATTERY", 3.4); toggle("ext", 96, 100, "EXTERNAL POWER: a cart at the airfield", ["OFF", "ON"], 0, size=3.8, gap=17); text(96, 62, "EXT PWR", 3.4)
_g = dict(cal=((0, -140), (120, 140)), labels={0: "0", 60: "60", 120: "120"}, minor=10, major=30, title=("LOAD", "%"), arcs=((0, 100, G_ARC), (105, 108, R_ARC)))
for _k in range(5):
    _u = 162 + 82 * _k; _n = "APU" if _k == 0 else str(_k)
    toggle(f"gen{_k}", _u, 100, ("APU GENERATOR" if _k == 0 else f"GENERATOR {_k}: turned by engine {_k}"), ["OFF", "ON"], 0, size=3.8, gap=17); text(_u, 130, "GEN " + _n, 3.6)
    dial(f"amps{_k}", _u, 46, 22, f"Load on the {'APU' if _k == 0 else 'No. ' + _n} generator, per cent", **_g)
text(100, 150, "FLIGHT INSTRUMENTS NEED A GENERATOR", 2.5)
over("ov_bleed", 832, 160, 262, 164, "Bleed air")
text(131, 10, "BLEED AIR", 4)
toggle("bleed0", 34, 96, "APU BLEED AIR: feeds the engine starters", ["CLOSE", "OPEN"], 0, tip="red", size=3.6, gap=17); text(34, 58, "APU", 3.6)
for _e in range(4):
    toggle(f"bleed{_e + 1}", 86 + 48 * _e, 96, f"ENGINE {_e + 1} BLEED AIR: a running engine's air can start the others", ["CLOSE", "OPEN"], 1, size=3.6, gap=17); text(86 + 48 * _e, 58, f"ENG {_e + 1}", 3.2)
lamp("AIR", 131, 146, 120, 18, "AIR FOR STARTING", GRN, "There is enough air pressure to turn a starter", 5)
# front rows: fuel, then the fire handles along the front edge
over("ov_cond", 6, 330, 262, 172, "Air conditioning")
text(131, 10, "AIR CONDITIONING", 4)
rotary("acon", 78, 88, "AIR CONDITIONING", ["OFF", "NO PRESS", "AUTO", "MAN"], 2, -90, 60, 17, "pointer", size=3.2); knob("heat_t", 196, 88, "FLIGHT DECK TEMPERATURE", .4, 14, "grey", "TEMP", ("COOL", "WARM")); rotary("wipers", 78, 148, "WINDSHIELD WIPERS", ["PARK", "OFF", "SLOW", "FAST"], 1, -75, 50, 10, "pointer", size=2.8); text(168, 150, "WIPERS", 3.4)
over("ov_fuel", 274, 330, 552, 172, "Fuel")
text(276, 10, "FUEL", 4.6)
line((30, 146), (522, 146), w=1.6)
for _e in range(4):
    _u = 78 + 132 * _e
    dial(f"fuel{_e + 1}", _u, 48, 30, f"Fuel in tank {_e + 1}, pounds x1000", ((0, -140), (8, 140)), {k: str(k) for k in range(0, 9, 2)}, .5, 2, (f"TANK {_e + 1}", "LBS x1000"), arcs=((0, .8, R_ARC),))
    toggle(f"pump{_e + 1}", _u - 32, 112, f"BOOST PUMP in tank {_e + 1}", ["OFF", "ON"], 0, size=3.4, gap=15); text(_u - 32, 88, "PUMP", 2.8)
    rotary(f"xf{_e + 1}", _u + 30, 112, f"CROSSFEED VALVE {_e + 1}: joins tank and engine {_e + 1} to the crossfeed line", ["CLOSED", "OPEN"], 0, 90, -90, 12, "pointer", hide=True); text(_u + 30, 89, "XFEED", 2.8)
    line((_u + 30, 128), (_u + 30, 146), w=1.6); lamp(f"PUMP{_e + 1}", _u - 32, 142, 40, 12, "PRESS", GRN, f"Fuel pressure at engine {_e + 1}", 4.4)
text(276, 164, "CROSSFEED LINE", 3)
over("ov_tot", 832, 330, 262, 172, "Fuel quantity")
text(131, 10, "FUEL QUANTITY", 4)
window("fuel_tot", 131, 52, (4, 3, 2, 1, 0), "fuel_tot", 13, 20); text(131, 74, "TOTAL LBS", 3.4)
toggle("fuel_test", 60, 124, "FUEL GAUGE TEST: hold, the needles run down", ["TEST", "OFF "], 1, spring=(0,), size=3.6, gap=16); text(60, 94, "GAUGES", 3.2); rotary("dome", 180, 124, "DOME LIGHTS in the cockpit", ["RED", "OFF", "WHITE"], 1, -60, 60, 13, "pointer", size=3.2); text(180, 94, "DOME LIGHT", 3.2)
over("ov_bot", 6, 508, 262, 104, "Fire bottles")
text(131, 10, "AGENT DISCHARGE", 4)
toggle("fire_ext", 60, 58, "AGENT DISCHARGE: No. 1 or No. 2 bottle, into the engine whose handle is out", ["NO. 2", "OFF ", "NO. 1"], 1, spring=(0, 2), tip="red", size=3.8, gap=20)
for _k, _s in enumerate(("1. CONDITION: FEATHER", "2. PULL THE LIT HANDLE", "3. NO. 1 BOTTLE", "4. STILL FIRE: NO. 2")):
    text(174, 34 + _k * 16, _s, 3)
for _e in range(4):
    over(f"ov_fire{_e + 1}", 274 + 138 * _e, 508, 136, 104, f"Fire handle, engine {_e + 1}")
    text(68, 10, f"ENGINE {_e + 1}", 4); cur()["stripes"].append((68, 54, 118, 54)); cur()["boxes"].append((68, 54, 92, 34))
    item("pull", f"fire_t{_e + 1}", 68, 54, f"ENGINE {_e + 1} FIRE HANDLE: feathers it, shuts its fuel off and arms the bottles", look="fire", pos=["IN", "OUT"], start=0, travel=.024, lamp=f"T{_e + 1}"); text(68, 94, "PULL TO SHUT OFF", 3)
over("ov_plate", 832, 508, 262, 104, "")
text(131, 44, "C-130H", 9); text(131, 72, "HERCULES", 6)
SCALE[0] = 1.0

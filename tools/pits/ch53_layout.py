"""Every panel, switch, knob, lamp and dial of the CH-53G's cockpit (game id ch53), as data (see sheet.py).

The panel follows photographs of CH-53A/D and German CH-53G cockpits: either pilot's instruments round a
block of paired engine gauges, the caution panel and a strip of small switches between them, three boxes
abreast on the console, and the speed control levers on the overhead panel between the fire handles.
No flight manual of the type was to be had. What the switches are called and do follows what is generally
known of the CH-53A/D; the order within the boxes, the radios' faces and the limits marked on the small
gauges are guesses.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text
from levers import Collective

LIGHTS = ["", "PILOT", "COPILOT", "CENTRE", "CONSOLE", "OVERHEAD"]
YEL, G_ARC, R_ARC = (222, 176, 40), (70, 165, 84), (200, 46, 34)
BASE = (46, 47, 49)


# --- the drawing frame of tools/own (ch53g_hull.F): x aft from the nose, y up, s to starboard ----------------
def D(x, y, s=0.0):
    return (s, 6.43 - x, y + .525)


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------------
PC, LEAN = D(.790, 1.470), math.radians(8)
PW, PH = 1.52, .440


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel (mm from its upper left corner), standing `lift` metres proud."""
    a, b = u / 1000 - PW / 2, PH / 2 - v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, x, y, w, h, name="", light="CENTRE", lift=.004, base=BASE, **kw):
    """An instrument's own plate, its middle at x, y: millimetres from the panel's lower left corner, as in
    tools/own/ch53g_paint.py. Millimetres inside run from the plate's middle."""
    panel(id, w, h, on_panel(x - w / 2, PH * 1000 - y - h / 2, lift), 82, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


def flange(id, x, y, r, light, edge=8, **kw):
    """The square flange of a round instrument, its corners cut off."""
    s, c = r * 2 + edge, r * .30
    return inst("i_" + id, x, y, s, s, light=light, shape=[(c, 0), (s - c, 0), (s, c), (s, s - c), (s - c, s), (c, s), (0, s - c), (0, c)], **kw)


def small(id, x, y, name, cal, labels, minor, major, title, arcs=(), r=25, light="CENTRE", **kw):
    G = flange(id, x, y, r, light, 8)
    dial(id, *G(0, 0), r, name, cal, labels, minor, major, title, arcs=arcs, **kw)
    return G


def flight(sd, cx, light):
    """One pilot's instruments round x = cx. sd: "p" (right) or "c" (left)."""
    who = "Pilot's" if sd == "p" else "Copilot's"
    n = lambda s: f"{sd}_{s}"                                   # noqa: E731
    G = flange(n("asi"), cx - 150, 338, 37, light)
    dial(n("asi"), *G(0, 0), 37, who + " airspeed, knots", ((0, 0), (20, 14), (40, 45), (200, 335)), {k: str(k) for k in range(0, 201, 20)}, 5, 10, ("KNOTS",), arcs=((169, 171, R_ARC),), drive="ias")
    G = flange(n("alt"), cx + 150, 338, 37, light)
    dial(n("alt"), *G(0, 0), 37, who + " altimeter", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
    window(n("altn"), *G(-6, -12), (4, 3, 2), "alt", 5.2, 7.4); text(*G(12, -12), "00", 5); text(*G(0, -21), "ALT", 3)
    window(n("baro"), *G(0, 18), (3, 2, 1, 0), "baro", 3.4, 5.0)
    knob(n("baro_set"), *G(-34, 34), "Altimeter setting", .5, 5, "black", ends=None)
    G = inst(n("i_adi"), cx, 330, 122, 122, light=light, lift=.006)
    item("adi_ball", n("adi"), *G(0, 0), who + " attitude indicator", r=51, ratio=1.7, drive="")
    item("flag", n("att_flag"), *G(30, 37), "Attitude: no power, or the gyro still running up", w=17, h=8, legend="OFF", drive="att_flag")
    item("needle", n("cmd_roll"), *G(0, 0), "Steering bar: bank towards it", r=43, length=.70, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive=n("cmd"), up=8.4)
    if sd == "p":
        knob("adi_roll", *G(-52, 52), "ROLL trim of the attitude indicators", .5, 6, "grey", ends=None); knob("adi_pitch", *G(52, 52), "PITCH trim of the attitude indicators", .5, 6, "grey", ends=None)
    G = flange(n("torque"), cx - 150, 236, 37, light)
    cal = ((0, -170), (120, 140))
    dial(n("tq1"), *G(0, 0), 37, who + " torque: engine 1, per cent", cal, {k: str(k) for k in range(0, 121, 20)}, 5, 10, ("TORQUE", "PERCENT"), arcs=((0, 90, G_ARC), (90, 100, YEL), (100, 102, R_ARC)), drive="tq1")
    item("needle", n("tq2"), *G(0, 0), who + " torque: engine 2, per cent", r=37, length=.80, look="double_s", cal=cal, drive="tq2", up=-1.2)
    G = inst(n("i_hsi"), cx, 197, 122, 122, light=light, lift=.005)
    item("hsi_card", n("hsi"), *G(0, 0), who + " compass: the card turns with the aircraft", r=51, plain=True)
    item("needle", n("brg2"), *G(0, 0), "Double needle: bearing to the place picked on the Doppler", r=49, length=.95, look="double", cal=((0, 0), (360, 360)), drive="brg2", up=1.0)
    item("needle", n("brg1"), *G(0, 0), "Single needle: bearing to the base (TACAN, or the radio beacon)", r=49, length=.95, look="single", cal=((0, 0), (360, 360)), drive=n("brg1"), up=1.8)
    item("flag", n("hsi_flag"), *G(0, -30), "Compass: no power, or still aligning", w=17, h=8, legend="OFF", drive="hsi_flag")
    G = flange(n("vsi"), cx + 150, 236, 37, light)
    dial(n("vsi"), *G(0, 0), 37, who + " vertical speed", ((-3, 108), (-2, 162), (-1, 216), (0, 270), (1, 324), (2, 378), (3, 432)), {-3: "3", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 3: "3"}, .2, 1, ("VERTICAL SPEED", "1000 FPM"), drive="vvi")
    G = flange(n("rotor"), cx - 150, 134, 37, light)
    cal = ((0, -170), (130, 160))
    dial(n("nr"), *G(0, 0), 37, who + " rotor speed (long needle) and the engines' power turbines, per cent", cal, {k: str(k) for k in range(0, 131, 20)}, 5, 10, ("RPM", "PERCENT"), arcs=((91, 92, R_ARC), (95, 105, G_ARC), (110, 112, R_ARC)), length=.90, drive="nr")
    item("needle", n("np1"), *G(0, 0), "Engine 1 power turbine, per cent", r=37, length=.68, look="small", cal=cal, drive="np1", up=-1.2); item("needle", n("np2"), *G(0, 0), "Engine 2 power turbine, per cent", r=37, length=.60, look="double_s", cal=cal, drive="np2", up=-2.0)
    G = flange(n("ralt"), cx + 150, 138, 33, light)
    dial(n("ralt"), *G(0, 0), 33, who + " radar altimeter, feet", ((0, -165), (200, 0), (500, 50), (1500, 120)), {0: "0", 50: "50", 100: "1", 150: "150", 200: "2", 500: "5", 1000: "10", 1500: "15"}, 0, 0, (), drive="ralt" if sd == "p" else "c_ralt"); text(*G(0, 11), "FEET", 2.6)
    lamp(n("LO"), *G(-30, -30), 9, 7, "LO", (1, .6, .1), "BELOW THE LOW ALTITUDE SET", 3.6)
    rotary(n("ra_lo"), *G(30, 30), "RADAR ALTIMETER, LOW SET: warns below this height; OFF switches it off", ["OFF", "50", "100", "200"], 0, -120, 45, 5, "black", hide=True)
    # below: turn and slip, his small switches, the clock
    G = inst(n("i_turn"), cx - 150, 52, 74, 58, light=light)
    cur()["dials"].append(dict(id=n("turn_face"), u=G(0, 0)[0], v=G(0, 0)[1], r=26, cal=((-1, -30), (1, 30)), labels={}, minor=1, major=1, title=(), arcs=(), ring=None))
    item("needle", n("turn"), *G(0, 6), "Turn rate: one mark is a four minute circle", r=26, length=.86, look="white", cal=((-2, -44), (2, 44)), drive="turn")
    cur()["tubes"] = [(*G(0, 13), 34, 7.5)]
    item("needle", n("slip"), *G(0, 13), "Slip: keep the ball in the middle", r=20, length=.8, look="ball", cal=((0, 0), (1, 0)), slide=(.80, 0), drive="slip")
    G = inst(n("i_sel"), cx, 88, 150, 80, light=light)
    rotary(n("n1sel"), *G(-48, 4), "NEEDLE 1: points to the base's TACAN, or to its radio beacon", ["TCN", "ADF"], 0, -45, 90, 9, "pointer", size=2.6); text(*G(-48, -24), "NEEDLE 1", 2.6)
    rotary(n("bar"), *G(4, 4), "STEERING BAR: held heading, TACAN to the base, or the Doppler's place", ["HDG", "TCN", "DPLR"], 2, -60, 60, 9, "pointer", size=2.6); text(*G(4, -24), "STEER BAR", 2.6)
    toggle(n("hdgset"), *G(52, 4), "HEADING SET: a flick makes the present heading the one to steer", ["SET", "OFF "], 1, spring=(0,), size=2.6); text(*G(52, -24), "HEADING", 2.6)
    text(*G(0, 32), "FLIGHT DIRECTOR", 2.6)
    G = flange(n("clk"), cx + 150, 60, 27, light)
    dial(n("clk_m"), *G(0, 0), 27, "Clock (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84, drive="clk_m")
    item("needle", n("clk_h"), *G(0, 0), "Clock", r=27, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
    # under the hood
    G = inst(n("i_mc"), cx, 412, 58, 20, light=light, base=(24, 24, 25), lift=.003)
    button(n("mc"), *G(0, 0), "MASTER CAUTION: press to answer it", 46, 13, "MASTER CAUTION", "MC", col=(40, 40, 42), glow=AMB)
    G = inst(n("i_fire"), cx + 64, 412, 42, 20, light="", base=(24, 24, 25), lift=.003)
    lamp(n("FIRE"), *G(0, 0), 32, 13, "FIRE", (1, .10, .06), "FIRE: an engine burns, see the lit handle overhead", 7)
    G = inst(n("i_code"), cx - 64, 412, 42, 16, light=light, base=(30, 30, 31), lift=.002); text(*G(0, 0), "84 + 40", 6)


flight("c", 245, "COPILOT")
flight("p", 1275, "PILOT")

# --- the engines between them: No. 1 left, No. 2 right -----------------------------------------------------------------
_pc = {k: str(k) for k in range(0, 121, 20)}
for _e in (0, 1):
    _k, _x, _n = str(_e + 1), 535 + 68 * _e, f"Engine {_e + 1} "
    small("ng" + _k, _x, 362, _n + "gas generator (NG), per cent", ((0, -145), (110, 145)), _pc, 5, 20, ("NG", "PERCENT"), ((60, 100, G_ARC), (102, 104, R_ARC)), r=28)
    small("t5" + _k, _x, 290, _n + "turbine inlet temperature (T5), C x100", ((0, -145), (10, 145)), {k: str(k) for k in range(0, 11, 2)}, .5, 2, ("T5", "C x100"), ((3, 6.4, G_ARC), (6.4, 7.0, YEL), (7.6, 7.8, R_ARC)), r=28)
    small("oilp" + _k, _x, 218, _n + "oil pressure, psi", ((0, -145), (100, 145)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, ("ENG OIL", "PSI"), ((19, 21, R_ARC), (30, 80, G_ARC), (95, 97, R_ARC)), r=28)
    small("oilt" + _k, _x, 146, _n + "oil temperature, C", ((-50, -145), (150, 145)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("ENG OIL", "C"), ((20, 115, G_ARC), (121, 124, R_ARC)), r=28)
    small("fuel" + _k, 690 + 62 * _e, 218, f"Fuel in tank {_k}, pounds x1000", ((0, -145), (8, 145)), {k: str(k) for k in range(0, 9, 2)}, .5, 1, ("FUEL " + _k, "LBS x1000"), ((0, .8, R_ARC),))
for _k, _w in (("1", "FIRST"), ("2", "SECOND")):
    small("hyd" + _k, 628 + 62 * int(_k), 362, f"{_w} STAGE servo pressure, psi x1000", ((0, -145), (4, 145)), {k: str(k) for k in range(0, 5)}, .5, 1, (["", "1ST", "2ND"][int(_k)] + " STG", "PSI x1000"), ((2.7, 3.3, G_ARC),))
small("hydu", 690, 290, "UTILITY hydraulic pressure, psi x1000", ((0, -145), (4, 145)), {k: str(k) for k in range(0, 5)}, .5, 1, ("UTILITY", "PSI x1000"), ((2.7, 3.3, G_ARC),))
small("hook", 752, 290, "Load on the cargo hook, pounds x1000", ((0, -145), (20, 145)), {k: str(k) for k in range(0, 21, 5)}, 1, 5, ("HOOK", "LBS x1000"), ((16, 16.4, R_ARC),))
small("xm_psi", 690, 146, "Main gearbox oil pressure, psi", ((0, -145), (100, 145)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, ("MGB OIL", "PSI"), ((19, 21, R_ARC), (35, 75, G_ARC)))
small("xm_c", 752, 146, "Main gearbox oil temperature, C", ((-50, -145), (150, 145)), {-50: "-50", 0: "0", 50: "50", 100: "100", 150: "150"}, 10, 50, ("MGB OIL", "C"), ((20, 110, G_ARC), (120, 123, R_ARC)))

CAP = """
ENG 1 OIL|MGB OIL PRESS|ENG 2 OIL
ENG 1 CHIP|MGB OIL HOT|ENG 2 CHIP
FUEL 1 LOW|MGB CHIP|FUEL 2 LOW
FUEL 1 PRESS|TGB CHIP|FUEL 2 PRESS
GEN 1|BATTERY LOW|GEN 2
RECT 1|APP ON|RECT 2
1ST STG SERVO|UTILITY HYD|2ND STG SERVO
AFCS 1|ROTOR BRAKE|AFCS 2
NO 1 ANTI-ICE|RAMP OPEN|NO 2 ANTI-ICE
PITOT HEAT|PARK BRAKE|HOOK OPEN
"""
G = inst("caution", 905, 262, 190, 246, "Caution panel", light="", base=(28, 28, 30), lift=.006)
for _r, _row in enumerate(CAP.strip().split("\n")):
    for _c, _s in enumerate(_row.split("|")):
        lamp("C_" + _s.replace(" ", "_").replace("-", "_"), *G(-60 + _c * 60, -101 + _r * 22.4), 56, 19, _s, AMB, _s, 5.4)
G = inst("i_ca", 860, 410, 62, 36, light="CENTRE"); toggle("ca_test", *G(-14, 3), "CAUTION PANEL TEST: hold it, every capsule lights", ["TEST", "OFF "], 1, spring=(0,), size=2.6); toggle("ca_dim", *G(14, 3), "CAUTION PANEL: bright or dim", ["BRT", "DIM"], 0, size=2.6)
G = inst("i_ft", 945, 410, 62, 36, light="CENTRE"); toggle("fire_test", *G(-12, 3), "FIRE DETECTOR TEST: hold it, both fire handles must light", ["TEST", "OFF "], 1, spring=(0,), size=2.6); text(*G(14, 0), "FIRE\nDETECT", 3)

G = inst("strip", 760, 58, 440, 84, "Fuel and engine tests", light="CENTRE")
text(*G(-178, -34), "FUEL QTY", 3); toggle("fuel_test", *G(-196, 2), "FUEL GAUGE TEST: hold, the needles run down", ["TEST", "OFF "], 1, spring=(0,), size=2.8)
window("fuel_tot", *G(-150, 2), (4, 3, 2, 1, 0), "fuel_tot", 6, 9); text(*G(-150, 16), "TOTAL LBS", 2.6)
line(G(-112, -38), G(-112, 38)); text(*G(-62, -34), "ENGINE ANTI-ICE", 3)
for _k, _x in (("1", -84), ("2", -40)):
    toggle("ice" + _k, *G(_x, 2), f"ENGINE {_k} ANTI-ICE: hot air round the intake, costs some power", ["ON", "OFF"], 1, size=2.8); text(*G(_x, 22), "NO." + _k, 2.8)
line(G(-12, -38), G(-12, 38)); text(*G(38, -34), "COMPASS", 3)
toggle("slave", *G(14, 2), "COMPASS: slaved to magnetic north, or a free gyro", ["SLAVED", "FREE"], 0, size=2.6); knob("mb_vol", *G(62, 2), "MARKER BEACON volume", .4, 9, "black", "MARKER", None); lamp("MB", *G(62, 28), 14, 9, "MB", (1, 1, 1), "MARKER BEACON", 4)
line(G(90, -38), G(90, 38)); text(*G(155, -34), "PARKING BRAKE", 3)
item("pull", "pbrake", *G(128, 4), "PARKING BRAKE: pull it out to set it", look="tee_s", pos=["OFF", "SET"], start=1, travel=.030, across=True); text(*G(186, 0), "PULL  SET", 2.8); text(*G(186, 9), "PUSH  OFF", 2.8)

# the standby compass on the hood
_c = D(.815, 1.79)
panel("mag_p", 62, 52, (-.031, _c[1], _c[2] + .026), 90, light="CENTRE", base=(24, 24, 25), thick=3)
item("compass", "mag", 31, 26, "Standby magnetic compass", r=22)

# --- CONSOLE: the head under the panel and the long run between the seats ------------------------------------------------
H0, H1, L1 = (.830, 1.255), (1.000, 1.080), (1.840, 1.035)
CON_W, BW = 440, 140
COL = (6, 150, 294)


def run(p0, p1):
    """A console face from p0 (upper, forward) to p1: how to lay a box on it (u from its left edge, v back from its front, mm)."""
    ln = math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * 1000
    q = lambda d: D(p0[0] + (p1[0] - p0[0]) * d / ln, p0[1] + (p1[1] - p0[1]) * d / ln)      # noqa: E731

    def lay(id, col, v, h, name="", light="CONSOLE", base=BASE, lift=.004, w=BW, **kw):
        pl = plane(q(v), q(v + h))
        t = math.radians(pl["tilt"])
        return panel(id, w, h, ((COL[col] - CON_W / 2) / 1000, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t)), pl["tilt"], name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lay, ln


hd, HLEN = run(H0, H1)
lo, LLEN = run(H1, L1)
SCALE[0] = 1.15

hd("dplr", 0, 6, 232, "Doppler navigator")
text(70, 11, "DOPPLER NAVIGATOR", 3.4)
digits("d_brg", 36, 34, (2, 1, 0), "dop_brg", 9, 14, GRN, "Doppler: bearing to the place picked, degrees"); text(36, 49, "BEARING", 2.8)
digits("d_km", 100, 34, (2, 1, 0), "dop_km", 9, 14, GRN, "Doppler: distance to the place picked, kilometres"); text(104.8, 39, ".", 12); text(100, 49, "KM", 2.8)
digits("d_kt", 36, 72, (2, 1, 0), "dop_kt", 9, 14, GRN, "Doppler: speed over the ground, knots"); text(36, 87, "GND SPEED", 2.8)
digits("d_trk", 100, 72, (2, 1, 0), "dop_trk", 9, 14, GRN, "Doppler: track over the ground, degrees"); text(100, 87, "TRACK", 2.8)
rotary("dop_dest", 70, 138, "DOPPLER DESTINATION: 0 is the base, 1 to 8 the landing zones", [str(k) for k in range(9)], 0, -120, 30, 16, "pointer", size=4); text(70, 106, "DESTINATION", 3)
rotary("dop_mode", 40, 196, "DOPPLER NAVIGATOR", ["OFF", "TEST", "ON"], 0, -50, 50, 11, "pointer", size=2.8); knob("dop_dim", 108, 196, "Doppler: brightness of the figures", .8, 9, "black", "DIM", None)

hd("afcs", 1, 6, 232, "Automatic flight control system")
text(70, 11, "A F C S", 4)
for _k, _u in (("1", 40), ("2", 100)):
    button("afcs" + _k, _u, 36, f"AFCS {_k}: steadies the aircraft. Press again to switch it off", 38, 26, "AFCS " + _k, "AF_" + _k, latch=True, col=(40, 40, 42), glow=GRN)
line((8, 60), (132, 60)); text(70, 60, " COUPLER ", 2.8, "box")
button("af_hdg", 28, 84, "HEADING HOLD: the steering bar holds this heading", 34, 24, "HDG", "AF_HDG", latch=True, col=(40, 40, 42), glow=GRN)
button("af_hov", 70, 84, "HOVER: AUTO HOVER on or off", 34, 24, "HOVER", "AF_HOV", col=(40, 40, 42), glow=GRN)
button("af_alt", 112, 84, "ALTITUDE: remembers this height, the ALT needle's lamp warns 100 ft off it", 34, 24, "ALT", "AF_ALT", latch=True, col=(40, 40, 42), glow=GRN)
line((8, 108), (132, 108)); text(70, 108, " SERVO ", 2.8, "box")
toggle("servo", 70, 134, "SERVO: both stages move the controls, or one is shut off", ["1ST OFF", "BOTH ", "2ND OFF"], 1, size=3, gap=12, tip="red"); text(28, 134, "SERVO\nSTAGES", 3); lamp("SERVO1", 104, 128, 16, 9, "1ST", GRN, "First stage servo has pressure", 3.6); lamp("SERVO2", 124, 128, 16, 9, "2ND", GRN, "Second stage servo has pressure", 3.6)
line((8, 160), (132, 160)); knob("yaw_trim", 40, 196, "YAW TRIM", .5, 11, "bar", "YAW TRIM", ("L", "R")); knob("pitch_trim", 100, 196, "PITCH TRIM", .5, 11, "bar", "PITCH TRIM", ("DN", "UP"))

hd("hookp", 2, 6, 232, "Cargo hook and ramp")
text(70, 11, "CARGO HOOK", 4)
toggle("hook_m", 34, 46, "CARGO HOOK MASTER: ARM lets the release buttons work", ["ARM", "SAFE"], 1, size=3, gap=11); text(34, 24, "MASTER", 2.8); lamp("HOOK_ARM", 72, 34, 22, 11, "ARMED", AMB, "Cargo hook release is armed", 3.8); lamp("HOOK_LOAD", 72, 54, 22, 11, "LOAD", GRN, "Something hangs on the cargo hook", 3.8)
button("hook_rel", 112, 44, "CARGO RELEASE: opens the hook (MASTER at ARM)", 17, 17, None, None, "round", (190, 34, 26)); text(112, 66, "RELEASE", 3); line((8, 78), (132, 78))
cur()["stripes"].append((36, 116, 36, 60)); text(36, 88, "EMERG RELEASE", 2.6); item("lever", "hook_emer", 36, 118, "EMERGENCY RELEASE of the cargo hook: under its red cover, needs no power", look="cover", pos=["OFF", "RELEASE"], start=0, swing=(0, -100))
text(102, 88, "TROOP LIGHTS", 2.8); toggle("jump", 102, 114, "TROOP LIGHTS in the hold", ["GREEN", "OFF ", "RED"], 1, size=2.8, gap=11)
line((8, 152), (132, 152)); text(70, 152, " SEARCH LIGHT / BELL ", 2.6, "box")
toggle("ldg", 34, 188, "LANDING LIGHT", ["ON", "OFF"], 1, size=3, gap=11); text(34, 166, "LDG LT", 2.8); toggle("bell", 102, 188, "ALARM BELL in the hold", ["ON", "OFF"], 1, size=3, gap=11, tip="red"); text(102, 166, "BELL", 2.8)

# radios: whole megahertz and decimals on two knobs, the frequency on drums
RADIOS = {}                                                          # id -> (first MHz, step of the whole knob, decimals in kHz)


def radio(id, col, v, title, first, last, start, dec, dec0, who):
    lo(id, col, v, 146, title)
    text(70, 11, title, 3.6)
    a, b = 41, 98
    window(id + "a", a, 34, (5, 4, 3), id + "_khz", 11, 16); window(id + "b", b, 34, (2, 1, 0), id + "_khz", 11, 16); text((a + b) / 2, 40, ".", 10)
    n = last - first + 1
    rotary(id + "_mhz", 38, 72, title + ", whole megahertz", [str(first + k) for k in range(n)], start - first, -165, 330 / (n - 1), 11, "black", hide=True)
    rotary(id + "_dec", 102, 72, title + ", decimals", [f".{k:03d}" for k in dec], dec.index(dec0), -165, 330 / (len(dec) - 1), 11, "black", hide=True)
    text(38, 90, "MHz", 2.8); text(102, 90, "kHz", 2.8)
    rotary(id + "_mode", 38, 118, who, ["OFF", "T/R", "GUARD"] if id != "hf" else ["OFF", "USB", "AM"], 0, -50, 50, 9, "pointer", size=2.8); knob(id + "_vol", 104, 118, title + " volume", .6, 9, "black", "VOL", None)


Q = lambda s: [k * s for k in range(1000 // s)]      # noqa: E731
radio("uhf", 0, 4, "UHF RADIO", 225, 260, 243, Q(25), 0, "UHF RADIO")
radio("vhf", 1, 4, "VHF RADIO", 116, 151, 127, Q(25), 850, "VHF RADIO")
radio("fm", 2, 4, "FM RADIO 1", 26, 69, 41, Q(50), 50, "FM RADIO, to the troops on the ground")
radio("fm2", 0, 154, "FM RADIO 2", 26, 69, 47, Q(50), 500, "SECOND FM RADIO")
radio("hf", 1, 154, "HF RADIO", 2, 29, 5, Q(50), 700, "HF RADIO, for long distances")

lo("iff", 2, 154, 146, "Transponder")
text(70, 11, "IFF", 3.8); drum("iff_1", 32, 36, 2, "Mode 1 code", None, 9, 13, True, "00", "01234567"); drum("iff_3", 94, 36, 4, "Mode 3/A code", None, 9, 13, True, "1200", "01234567"); text(32, 53, "MODE 1", 2.8); text(94, 53, "MODE 3/A", 2.8)
rotary("iff_master", 46, 98, "TRANSPONDER MASTER", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -110, 50, 12, "pointer", size=2.8); toggle("iff_ident", 112, 88, "IDENT: hold", ["IDENT", "OUT"], 1, spring=(0,), size=2.8, gap=11); lamp("IFF_REPLY", 112, 122, 20, 11, "REPLY", GRN, "Transponder answers", 3.8)

lo("adf", 0, 304, 146, "ADF radio")
text(70, 11, "ADF", 3.8); window("adfw", 70, 34, (3, 2, 1, 0), "adf_khz", 11, 16); text(112, 36, "kHz", 3)
rotary("adf_100", 28, 72, "ADF, hundreds of kHz; the base's beacon is 602", [str(k) for k in range(2, 18)], 4, -150, 20, 11, "black", hide=True); rotary("adf_10", 70, 72, "ADF, tens of kHz", [str(k) for k in range(10)], 0, -135, 30, 11, "black", hide=True); rotary("adf_1", 112, 72, "ADF, units of kHz", [str(k) for k in range(10)], 2, -135, 30, 11, "black", hide=True)
rotary("adf_mode", 38, 118, "ADF RECEIVER: needle 1 to the base's radio beacon", ["OFF", "ADF", "ANT"], 0, -50, 50, 9, "pointer", size=2.8); knob("adf_vol", 104, 118, "ADF volume", .5, 9, "black", "VOL", None)
lo("tacan", 1, 304, 146, "TACAN")
text(70, 11, "TACAN", 3.8); window("tcnw", 70, 34, (2, 1, 0), "tcn_ch", 11, 16); text(104, 36, "X", 4)
rotary("tcn_10", 38, 72, "TACAN channel, tens; the base's is 26X", [str(k) for k in range(13)], 2, -150, 25, 11, "black", hide=True); rotary("tcn_1", 102, 72, "TACAN channel, units", [str(k) for k in range(10)], 6, -135, 30, 11, "black", hide=True)
rotary("tcn_mode", 38, 118, "TACAN: bearing and distance to the base", ["OFF", "REC", "T/R"], 0, -50, 50, 9, "pointer", size=2.8); digits("tcn_d", 102, 118, (2, 1, 0), "tcn_km", 9, 14, AMB, "TACAN: distance to the base, kilometres"); text(106.8, 123, ".", 12); text(102, 134, "KM", 2.8)
lo("lights", 2, 304, 146, "Lights")
text(70, 11, "LIGHTS", 3.8)
for _k, (_id, _s, _n) in enumerate((("lt_pilot", "PILOT", "Pilot's instruments"), ("lt_cplt", "COPILOT", "Copilot's instruments"), ("lt_centre", "CENTRE", "Engine instruments"), ("lt_cons", "CONSOLE", "Console"), ("lt_over", "OVERHEAD", "Overhead panel"), ("lt_flood", "FLOOD", "Flood"))):
    _u, _v = 26 + 44 * (_k % 3), 44 + 54 * (_k // 3)
    knob(_id, _u, _v, _n + " lights", 0, 10, "grey", None, None); text(_u, _v - 17, _s, 2.8); text(_u - 12, _v + 13, "OFF", 2.3); text(_u + 12, _v + 13, "BRT", 2.3)

for _i, (_id, _w) in enumerate((("c", "Copilot's"), ("e", "Crew chief's"), ("p", "Pilot's"))):
    lo("ics_" + _id, _i, 454, 146, _w + " intercom")
    text(70, 11, "INTERCOM", 3.6)
    for _k, _s in enumerate(("ICS", "UHF", "VHF", "FM", "HF", "NAV")):
        toggle(f"ics_{_id}{_k}", 17 + _k * 21.2, 42, f"{_w} intercom: listen to {_s}", ["ON", "OFF"], 0 if _k < 4 else 1, hide=True); text(17 + _k * 21.2, 27, _s, 2.8)
    rotary(f"ics_{_id}_mic", 44, 98, _w + " microphone goes to", ["ICS", "UHF", "VHF", "FM", "HF"], 0, -90, 45, 12, "pointer", size=2.8); knob(f"ics_{_id}_vol", 108, 98, _w + " intercom volume", .7, 10, "black", "VOL", None)
lo("heat", 0, 604, 118, "Heater")
text(70, 11, "HEATER AND VENT", 3.4); toggle("heater", 34, 56, "CABIN HEATER, or only its fan", ["HEAT", "OFF", "VENT"], 1, size=3, gap=12); knob("heat_t", 100, 54, "CABIN TEMPERATURE", .4, 11, "grey", "TEMP", ("COOL", "WARM"))
lo("wiper", 1, 604, 118, "Windscreen")
text(70, 11, "WINDSCREEN", 3.4); rotary("wipers", 40, 62, "WINDSCREEN WIPERS", ["PARK", "OFF", "SLOW", "FAST"], 1, -75, 50, 11, "pointer", size=2.8); toggle("ws_heat", 106, 58, "WINDSCREEN HEAT", ["ON", "OFF"], 1, size=3, gap=12); text(106, 36, "HEAT", 3)
lo("extl", 2, 604, 118, "Outside lights")
text(70, 11, "OUTSIDE LIGHTS", 3.4); toggle("anti", 30, 58, "ANTI-COLLISION LIGHTS: red, above and below", ["ON", "OFF"], 1, size=3, gap=12); text(30, 34, "ANTI-COLL", 2.6); toggle("lt_pos", 72, 58, "POSITION LIGHTS", ["BRT", "OFF", "DIM"], 1, size=3, gap=12); text(72, 34, "POSITION", 2.6); toggle("lt_form", 114, 58, "FORMATION LIGHTS on the rotor tips and the back", ["ON", "OFF"], 1, size=3, gap=12); text(114, 34, "FORM", 2.6)
lo("plate", 0, 726, 110, "", w=428, base=(52, 53, 55))
text(214, 55, "CH-53G   84 + 40", 7)

# --- OVERHEAD: v runs forward, from its aft edge ------------------------------------------------------------------------------
FRONT, AFT = (1.200, 2.385), (1.720, 2.470)
OW, OL = 440, math.hypot(FRONT[0] - AFT[0], FRONT[1] - AFT[1]) * 1000


def over(id, col, v, h, name="", lift=.004, w=BW, u0=None, **kw):
    a, b = D(*AFT), D(*FRONT)
    f = v / OL
    t = math.atan2(a[2] - b[2], a[1] - b[1])
    n = (-math.sin(t), math.cos(t))                        # out of the panel, down into the cockpit
    at = (((COL[col] if u0 is None else u0) - OW / 2) / 1000, a[1] + (b[1] - a[1]) * f + n[0] * lift, a[2] + (b[2] - a[2]) * f + n[1] * lift)
    return panel(id, w, h, at, math.degrees(t), name=name, light="OVERHEAD", thick=lift * 1000, base=BASE, **kw)


SCALE[0] = 1.4
over("ov_ice", 0, 4, 110, "Heating of glass and probes")
text(70, 9, "ANTI-ICE", 3.4); toggle("pitot", 40, 54, "PITOT HEAT", ["OFF", "ON"], 0, size=3, gap=12); text(40, 30, "PITOT", 3); toggle("blade_ice", 100, 54, "ICE DETECTOR", ["OFF", "ON"], 0, size=3, gap=12); text(100, 30, "ICE DET", 3); text(70, 94, "ENGINES: LOWER PANEL", 2.5)
over("ov_brake", 1, 4, 110, "Ramp")
text(70, 9, "RAMP", 3.8); toggle("ramp", 40, 56, "RAMP and upper door", ["OPEN", "CLOSED"], 1, tip="wide", size=3, gap=14); lamp("OV_RAMP", 100, 42, 34, 14, "RAMP\nOPEN", AMB, "The ramp is not shut", 4); lamp("OV_BRAKE", 100, 72, 34, 14, "ROTOR\nBRAKE", AMB, "The rotor brake holds", 4)
over("ov_dome", 2, 4, 110, "Dome lights")
text(70, 9, "DOME LIGHTS", 3.4); toggle("dome", 40, 54, "DOME LIGHTS in the cockpit", ["RED", "OFF", "WHITE"], 1, size=3, gap=12); knob("lt_dome", 102, 52, "DOME LIGHTS brightness", .6, 11, "grey", None, ("DIM", "BRT"))

over("ov_gen1", 0, 118, 126, "Electrical power")
text(70, 9, "ELECTRICAL", 3.4); toggle("batt", 40, 50, "BATTERY", ["OFF", "ON"], 0, tip="red", size=3, gap=12); text(40, 26, "BATT", 3); toggle("ext", 100, 50, "EXTERNAL POWER: a cart at the airfield", ["OFF", "ON"], 0, size=3, gap=12); text(100, 26, "EXT PWR", 3)
for _k, _u in (("1", 40), ("2", 100)):
    toggle("gen" + _k, _u, 100, f"GENERATOR {_k}: turned by the accessory gearbox, so the APP can drive it too", ["OFF", "ON"], 0, size=3, gap=12); text(_u, 78, "GEN " + _k, 3)
over("ov_app", 1, 118, 126, "Auxiliary power plant")
text(70, 9, "A P P", 4); toggle("app", 44, 52, "APP: hold START until it lights, it then stays at RUN", ["OFF", "RUN", "START"], 0, spring=(2,), tip="red", size=3, gap=13)
dial("app_rpm", 100, 48, 22, "APP speed, per cent", ((0, -130), (120, 130)), {0: "0", 50: "50", 100: "100"}, 10, 50, ("", "PERCENT"), arcs=((95, 105, G_ARC),)); text(70, 86, "DRIVES THE GEARBOX OF", 2.4); text(70, 96, "GENERATORS AND PUMPS", 2.4)
lamp("ACCU", 70, 111, 44, 11, "START PRESSURE", GRN, "There is pressure to start the APP with", 4)
over("ov_fire", 2, 118, 126, "Fire extinguisher")
text(70, 9, "FIRE EXTINGUISHER", 3.4); toggle("fire_ext", 70, 48, "FIRE EXTINGUISHER: MAIN or RESERVE bottle, into the engine whose handle is out", ["RESERVE", "OFF ", "MAIN"], 1, spring=(0, 2), tip="red", size=3, gap=13)
for _k, _s in enumerate(("1. PULL THE LIT FIRE HANDLE", "2. MAIN BOTTLE", "3. STILL ON FIRE: RESERVE")):
    text(70, 82 + _k * 11, _s, 2.8)

for _k, _c in (("1", 0), ("2", 2)):
    over("ov_fuel" + _k, _c, 248, 134, f"Fuel, engine {_k}")
    text(70, 9, f"FUEL  NO. {_k} ENGINE", 3.4); rotary("fsel" + _k, 46, 56, f"FUEL SELECTOR, engine {_k}: its own tank, the other one's, or shut", ["OFF", "DIRECT", "XFEED"], 0, -90, 90, 14, "pointer", size=3)
    toggle("pump" + _k, 112, 56, f"BOOST PUMP in tank {_k}", ["OFF", "ON"], 0, size=3, gap=12); text(112, 32, "BOOST", 3); lamp("PUMP" + _k, 112, 90, 26, 12, "PRESS", GRN, f"Fuel pressure at engine {_k}", 4); text(46, 94, f"TANK {_k}", 3)
    text(70, 118, "L" if _k == "1" else "R", 5)
over("ov_start", 1, 248, 134, "Engine start")
text(70, 9, "ENGINE START", 3.6); toggle("ign", 70, 40, "IGNITION: NORMAL sparks while the starter turns", ["OFF", "NORM"], 0, size=3, gap=12); text(40, 40, "IGN", 3.4)
for _k, _u in (("1", 36), ("2", 104)):
    button("st" + _k, _u, 78, f"START {_k}: the hydraulic starter turns engine {_k}; it lets go by itself", 15, 15, None, None, "round", (40, 120, 60)); text(_u, 62, "NO. " + _k, 3); lamp("ST" + _k, _u, 104, 34, 13, "STARTER", GRN, f"Starter {_k} turns", 4.4)
    button("abort" + _k, _u, 124, f"STARTER {_k} STOP: lets the starter go", 22, 9, "STOP", None, col=(150, 40, 34))

for _k, _c in (("1", 0), ("2", 2)):
    over("ov_eng" + _k, _c, 386, 134, f"Fire handle, engine {_k}")
    text(70, 9, f"NO. {_k} ENGINE", 3.6); cur()["stripes"].append((70, 62, 104, 50)); cur()["boxes"].append((70, 62, 84, 32))
    item("pull", "fire_t" + _k, 70, 62, f"ENGINE {_k} FIRE HANDLE: shuts its fuel off and arms the bottles", look="fire", pos=["IN", "OUT"], start=0, travel=.024, lamp="T" + _k); text(70, 98, "PULL TO SHUT OFF", 3.4)
over("ov_scl", 1, 386, 134, "Speed control")
text(70, 9, "SPEED CONTROL", 3.6)
for _k, _u in (("1", 50), ("2", 90)):
    item("lever", "scl" + _k, _u, 70, f"SPEED CONTROL LEVER {_k}: SHUT OFF, GROUND IDLE, MIN and MAX of the governed range", look="cond", pos=["SHUT OFF", "GRD IDLE", "MIN GOV", "MAX GOV"], start=0, swing=(-26, -8, 10, 24), side=-1 if _k == "1" else 1)
    text(_u, 18, "NO. " + _k, 2.8)
for _s, _v in (("SHUT\nOFF", 30), ("GRD\nIDLE", 60), ("MIN\nGOV", 88), ("MAX\nGOV", 112)):
    for _i, _w in enumerate(_s.split("\n")):
        text(15, _v - 2.8 + _i * 5.6, _w, 2.8); text(125, _v - 2.8 + _i * 5.6, _w, 2.8)
over("rbk_p", 0, 150, 130, "Rotor brake", w=58, u0=452)
item("lever", "rbrake", 29, 58, "ROTOR BRAKE: pulled down it holds the rotor still. It cannot catch a turning one", look="brake", pos=["OFF", "ON"], start=1, swing=(-60, 20)); text(29, 122, "ROTOR BRAKE", 2.9)
SCALE[0] = 1.0

# --- the pilot's collective -------------------------------------------------------------------------------------------------------
_pan = D(1.500, 1.200, .560)
LEVER = Collective((_pan[0] - .300, _pan[1] - .12, _pan[2]), (_pan[0] - .300, _pan[1] + .22, _pan[2] + .12))
HW, HH = 88, 74
panel("coll", HW, HH, LEVER.on(-.044, .118, .034), LEVER.tilt, light="CONSOLE", thick=4, base=(34, 34, 35), rides="collective")
for _k, _u in (("1", 16), ("2", 36)):
    toggle("beep" + _k, _u, 32, f"ENGINE {_k} SPEED TRIM: rotor speed up or down a little", ["INC", "", "DEC"], 1, spring=(0, 2), tip="red", size=2.6)
text(26, 9, "SPEED TRIM", 2.8); line((50, 5), (50, 69)); text(69, 9, "LDG LT", 2.8); toggle("ldg_sw", 69, 32, "LANDING LIGHT, second switch", ["ON", "OFF"], 1, size=2.6)
text(26, 60, "NO.1  NO.2", 2.6)

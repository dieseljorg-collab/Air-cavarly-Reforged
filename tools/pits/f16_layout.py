"""Every panel, switch, knob, lamp and dial of the F-16C's cockpit (game id f16), as data (see sheet.py).

An early F-16C as flown from Germany in the 1980s. What the switches do and the start follow the flight manual
(T.O. 1F-16C-1 family); the places of the panels follow photographs of real cockpits and the panel drawings in
public guides. Later equipment (colour displays, helmet sight, data link, satellite navigation) is left out.
Guesses: the exact millimetres, the radio panels' small print, and the chaff and flare panel, which is the later
CMDS that most pictures show.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text

LIGHTS = ["", "INST", "CONSOLE"]
YEL, G_ARC, R_ARC = (222, 176, 40), (70, 165, 84), (200, 46, 34)
BASE = (32, 33, 35)
SHEET = (640, 480)                       # the displays: two MFDs over the threat scope, the DED and the fault list
KEY = dict(col=(44, 45, 47))


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/f16.py: x aft from the radome's tip, y up from its axis, s to starboard."""
    return (s, 7.9 - x, y + 1.62)


def reg(x, y, w, h):
    return (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])


# --- FRONT PANEL: millimetres from its middle, u to the right and v up (on_panel of tools/jets/f16.py) -----------------
LEAN = math.radians(14)
SLOPE = math.degrees(math.atan2(114, 150))           # the coaming falls away like this either side
IN, OUT_ = (200, 198), (350, 84)                     # from here to there


def on(u, v, lift=0.0):
    u, v = u / 1000, v / 1000
    return D(3.0 - v * math.sin(LEAN) + lift * math.cos(LEAN), .62 + v * math.cos(LEAN) + lift * math.sin(LEAN), u)


def front(id, u0, vt, w, h, name="", lift=.004, light="INST", base=BASE, spin=0.0, **kw):
    return panel(id, w, h, on(u0, vt, lift), 90 - math.degrees(LEAN), name=name, light=light, base=base, thick=min(lift * 1000, 14), spin=spin, **kw)


SCALE[0] = 1.15
# integrated control panel, under the head-up display
front("icp", -82, 198, 164, 130, "Integrated control panel", lift=.030)
for _k, (_id, _s, _n) in enumerate((("com1", "COM 1", "COM 1: the UHF radio on the data display"), ("com2", "COM 2", "COM 2: the VHF radio on the data display"), ("iff_b", "IFF", "IFF: the transponder on the data display"), ("list", "LIST", "LIST: fuel, bingo and other pages on the data display"), ("aa", "A-A", "AIR-TO-AIR master mode: picks the Sidewinders. Again: back to navigation"), ("ag", "A-G", "AIR-TO-GROUND master mode: picks the bombs. Again: back to navigation"))):
    button("icp_" + _id, 24 + 23.2 * _k, 15, _n, 20, 15, _s, "ICP_" + _id.upper() if _k > 3 else None, glow=GRN, **KEY)
for _k, _s in enumerate(("1\nT-ILS", "2/N\nALOW", "3", "4/W\nSTPT", "5\nCRUS", "6/E\nTIME", "7\nMARK", "8/S\nFIX", "9\nA-CAL")):
    button(f"key_{_k + 1}", 42 + 20 * (_k % 3), 40 + 19 * (_k // 3), f"Key {_k + 1}: " + ("TACAN page", "low altitude warning height", "digit 3", "STEERPOINT: the next place to steer to", "cruise page", "time page", "mark this place", "position page", "altimeter calibration")[_k], 17, 16, _s)
for _id, _y, _s, _n in (("key_rcl", 40, "RCL", "RECALL: back to the first page"), ("key_ent", 59, "ENTR", "ENTER"), ("key_0", 78, "0\nM-SEL", "MODE SELECT")):
    button(_id, 103, _y, _n, 17, 16, _s)
button("wx", 126, 40, "WX: weather mode (not in this aircraft)", 17, 16, "WX", **KEY)
for _id, _x, _y, _s, _n, _v in (("hud_sym", 14, 56, "SYM", "SYM wheel: brightness of the head-up display, OFF at the bottom", 0), ("hud_brt", 14, 103, "BRT", "BRT wheel: the FLIR picture's brightness (no pod fitted)", 0), ("hud_dep", 150, 56, "RET", "RETICLE DEPRESSION wheel: lowers the standby reticle", 0), ("hud_con", 150, 103, "CONT", "CONTRAST wheel: the FLIR picture's contrast (no pod fitted)", .5)):
    knob(_id, _x, _y, _n, _v, 14, "thumb", None, None); text(_x, _y - 26, _s, 2.4)
item("hat", "dcs", 44, 110, "DATA CONTROL SWITCH: up and down change the steerpoint, left returns, right goes on", pos=["UP", "DN", "RTN", "SEQ"], start=0, spring=[1, 2, 3]); text(44, 94, "RTN   SEQ", 2.2)
toggle("drift", 80, 109, "DRIFT CUTOUT: keeps the pitch ladder in the middle. WARN RESET takes the warning off the head-up display", ["DRIFT C/O", "NORM ", "WARN RST"], 1, spring=(2,), size=2.4, gap=11)
toggle("flir_gain", 118, 109, "FLIR: gain, level or automatic (no pod fitted)", ["GAIN", "LVL", "AUTO"], 2, size=2.4, gap=11)

# threat warning scope and its lamps
front("threat", -240, 186, 150, 84, "Threat warning", shape=[(26, 0), (150, 0), (150, 84), (0, 84), (0, 20)])
screen("rwr_scr", 114, 42, 68, 68, "Radar warning scope: where the radars are, your nose is up. A diamond: it aims at you", reg(0, 320, 160, 160), round=True)
for _k, (_id, _s, _g, _n) in enumerate((("tw_hand", "HAND\nOFF", GRN, "HANDOFF: lets you hear the radar picked on the scope"), ("LAUNCH", "MISSILE\nLAUNCH", RED_, "MISSILE LAUNCH: a radar guides a missile to you"), ("tw_mode", "PRIO\nMODE", GRN, "MODE: PRIORITY shows only the radars that aim at you"), ("tw_sep", "TGT\nSEP", GRN, "TARGET SEPARATE: spreads symbols that lie on each other"), ("tw_ship", "UNKN\nSHIP", GRN, "UNKNOWN radars"), ("tw_test", "SYS\nTEST", GRN, "SYSTEM TEST: the lamps light"))):
    _u, _v = 24 + 30 * (_k % 2), 25 + 23 * (_k // 2)
    if _id == "LAUNCH": lamp(_id, _u, _v, 26, 19, _s, _g, _n, 5)
    else: button(_id, _u, _v, _n, 25, 18, _s, "L_" + _id, glow=_g, latch=_id != "tw_test", **KEY)

# data entry display, standby horizon, fuel flow
front("dedp", 88, 191, 140, 45, "Data entry display", shape=[(0, 0), (121, 0), (140, 14), (140, 45), (0, 45)])
screen("ded_scr", 66, 23, 114, 36, "DATA ENTRY DISPLAY: radios, steerpoint and what the keypad is asked for", reg(160, 320, 320, 100))
front("saip", 90, 143, 62, 58, "Standby attitude indicator")
item("sai_ball", "sai", 30, 28, "STANDBY ATTITUDE INDICATOR: works for minutes without power", r=22, drive="sai_", mesh=(14, 28)); item("flag", "sai_flag", 18, 16, "Standby horizon: caged or no power", w=13, h=6, legend="OFF", drive="sai_flag")

front("ffp", 158, 141, 80, 45, "Fuel flow")
text(40, 9, "FUEL     FLOW", 3.4); window("ff", 27, 22, (4, 3, 2), "fuel_flow", 9, 13); text(56, 23, "00", 9); text(40, 38, "PPH", 3.4)


# the multifunction displays: 20 keys round each, numbered clockwise from the upper left
def mfd(id, u0, region, who):
    front(id + "_p", u0, 83, 150, 150, who + " display", lift=.012, base=(26, 27, 28))
    screen(id + "_scr", 75, 75, 104, 104, who + " multifunction display", region)
    spots = [(75 + 19 * (k - 2), 11) for k in range(5)] + [(139, 75 + 19 * (k - 2)) for k in range(5)] + [(75 - 19 * (k - 2), 139) for k in range(5)] + [(11, 75 - 19 * (k - 2)) for k in range(5)]
    words = {0: "the first page's mode", 11: "the page on the right of the three", 12: "the page in the middle", 13: "the page on the left", 14: "swaps the two displays", 17: "closer map scale", 18: "wider map scale"}
    for k, (u, v) in enumerate(spots):
        button(f"{id}_{k + 1}", u, v, f"{who} display, key {k + 1}" + (": " + words[k] if k in words else ""), 13, 12, **KEY)
    for s, u, v, n in (("gain", 13, 14, "GAIN"), ("sym", 137, 14, "SYM"), ("con", 13, 136, "CON"), ("brt", 137, 136, "BRT")):
        toggle(f"{id}_{s}", u, v, f"{who} display: {dict(GAIN='radar gain', SYM='brightness of the symbols', CON='contrast', BRT='brightness')[n]}, up or down", ["+", "OFF ", "-"], 1, spring=(0, 2), hide=True); cur()["items"][-1]["thin"] = True; text(u, v + (-10 if v < 75 else 10), n, 2.2)


mfd("mfdl", -240, reg(0, 0, 320, 320), "Left")
mfd("mfdr", 90, reg(320, 0, 320, 320), "Right")

# MISC panel, far left
front("misc", -350, 157, 104, 239, "MISC", shape=[(0, 79), (104, 0), (104, 239), (0, 239)])
toggle("rf", 78, 42, "RF switch: SILENT stops everything that sends", ["NORM", "QUIET", "SILENT"], 0, size=2.6, gap=11); text(78, 25, "RF", 2.6)
lamp("ECM_ON", 80, 78, 20, 14, "ECM", GRN, "ECM: the jamming pod sends", 5)
toggle("laser", 28, 107, "LASER ARM (no pod fitted)", ["LASER\nARM", "OFF"], 1, size=2.6, gap=12)
button("alt_rel", 80, 107, "ALTERNATE RELEASE: drops as the pickle button does", 14, 14, None, None, "round", (190, 30, 26)); text(80, 94, "ALT REL", 2.6)
line((6, 126), (98, 126)); text(52, 132, "MASTER ARM", 2.9)
toggle("master_arm", 52, 150, "MASTER ARM: nothing leaves the aircraft unless it stands at MASTER ARM. SIMULATE shows the aiming marks only", ["ARM ", "OFF", "SIMULATE"], 1, size=2.7, gap=12, tip="red"); line((6, 171), (98, 171))
button("adv", 52, 182, "ADVANCED MODE: terrain following (no pod fitted)", 34, 13, "ADV MODE", "L_ADV", glow=GRN, **KEY)
toggle("ap_roll", 27, 213, "AUTOPILOT, ROLL: HEADING SELECT, ATTITUDE HOLD or STEERING SELECT", ["HDG SEL", "ATT", "STRG SEL"], 1, size=2.3, gap=11); text(27, 197, "ROLL", 2.4)
toggle("ap_pitch", 77, 213, "AUTOPILOT, PITCH: ALTITUDE HOLD, OFF, ATTITUDE HOLD", ["ALT HOLD", "A/P OFF", "ATT HOLD"], 1, size=2.3, gap=11); text(77, 197, "PITCH", 2.4)

# engine instruments, far right
front("engp", 246, 157, 104, 251, "Engine instruments", base=(74, 78, 80), shape=[(0, 0), (104, 79), (104, 251), (0, 251)])
dial("oil", 48, 65, 23, "Engine OIL pressure, psi", ((0, -150), (100, 150)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, (), arcs=((15, 65, G_ARC), (0, 12, R_ARC)))
dial("noz", 48, 118, 23, "Exhaust NOZZLE POSITION, per cent open", ((0, -150), (100, 150)), {k: str(k) for k in range(0, 101, 20)}, 5, 20, ())
dial("rpm", 48, 171, 23, "Engine speed, per cent RPM", ((0, -150), (60, -30), (110, 150)), {0: "0", 20: "20", 40: "40", 60: "60", 70: "7", 80: "8", 90: "9", 100: "100"}, 2, 10, (), arcs=((62, 80, G_ARC), (108, 110, R_ARC)))
dial("ftit", 48, 224, 23, "FAN TURBINE INLET TEMPERATURE, C x100", ((2, -150), (7, -40), (12, 150)), {k: str(k) for k in range(2, 13, 2)}, 1, 2, (), arcs=((4, 9.6, G_ARC), (10, 12, R_ARC)))

for _y, _s in ((65, "OIL\nPSI"), (118, "NOZ\nPOS\n%"), (171, "RPM\n%"), (224, "FTIT\nC\nx100")):
    text(89, _y, _s, 3.0)

# eyebrow lamps on the slopes of the coaming
_c, _s = math.cos(math.radians(SLOPE)), math.sin(math.radians(SLOPE))
front("brow_l", -OUT_[0] - 32 * _s, OUT_[1] + 32 * _c, 188, 32, "Left warning lamps", lift=.018, spin=SLOPE, base=(24, 24, 25))
button("iff_id", 20, 16, "IFF IDENTIFY: hold", 30, 25, "IFF\nIDENT", "L_ID", glow=GRN, **KEY)
button("f_ack", 58, 16, "FAULT ACKNOWLEDGE: the fault list shows what is wrong, one after the other", 30, 25, "F-ACK", "L_FACK", glow=GRN, **KEY)
lamp("TF_FAIL", 94, 16, 30, 25, "TF-FAIL", RED_, "Terrain following has failed (no pod fitted)", 6)
button("mc", 148, 16, "MASTER CAUTION: press to reset", 66, 26, "MASTER\nCAUTION", "MASTER_CAUTION", glow=AMB, **KEY)
front("brow_r", IN[0] + 32 * _s, IN[1] + 32 * _c, 188, 32, "Right warning lamps", lift=.018, spin=-SLOPE, base=(24, 24, 25))
for _k, _q in enumerate((("ENG FIRE", "ENGINE"), ("HYD/OIL\nPRESS",), ("FLCS", "DBU ON"), ("TO/LDG\nCONFIG",), ("CANOPY", "OXY LOW"))):
    for _j, _w in enumerate(_q):
        lamp("W_" + _w.replace("\n", "_").replace(" ", "_").replace("/", "_"), 20 + 37 * _k, 16 if len(_q) == 1 else 9 + 14 * _j, 34, 26 if len(_q) == 1 else 12, _w, RED_, "WARNING: " + _w.replace("\n", " "), 5.6)

# on the coaming either side of the display's glass: angle of attack, refuelling and nose wheel steering
for _id, _sd, _l in (("aoa_ix", -1, (("AOA_HI", "\\ /", RED_, "TOO SLOW: angle of attack over 14, lower the nose"), ("AOA_OK", "O", GRN, "ON SPEED for landing: angle of attack 11 to 14"), ("AOA_LO", "/ \\", AMB, "FAST: angle of attack under 11"))),
                     ("ar_ix", 1, (("RDY", "RDY", GRN, "Ready to refuel in the air"), ("NWS", "AR\nNWS", GRN, "NOSE WHEEL STEERING works"), ("DISC", "DISC", AMB, "Refuelling boom has let go")))):
    panel(_id, 24, 62, D(2.975, .955, _sd * .152 - .012), 80, name="Indexer", light="", base=(18, 18, 19), thick=22)
    for _k, (_a, _w, _g, _n) in enumerate(_l):
        lamp(_a, 12, 12 + 19 * _k, 19, 16, _w, _g, _n, 9 if _sd < 0 else 6)

# --- PEDESTAL: the flight instruments ------------------------------------------------------------------------------------
PROUD = .024
front("ped", -88, 62, 176, 164, "Flight instruments", lift=PROUD, base=(74, 78, 80))
dial("ias", 45, 41, 36, "AIRSPEED, knots x100", ((0, 15), (80, 20), (100, 40), (150, 90), (200, 135), (300, 188), (400, 225), (500, 262), (600, 290), (700, 313), (800, 336), (850, 346)), {150: "1.5", 200: "2", 300: "3", 400: "4", 500: "5", 600: "6", 700: "7", 800: "8"}, 50, 100, (), arcs=((794, 800, R_ARC),))
window("mach", 45, 51.5, (2, 1, 0), "mach100", 4.4, 6.4); text(45, 45.4, "MACH x100", 1.8); text(45, 28, "KNOTS x100", 2.4)
dial("alt", 131, 41, 36, "ALTIMETER, feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, (), drive="alt")
window("altn", 124, 38, (4, 3, 2), "alt", 6, 9); text(142, 39, "00", 6); text(131, 26, "ALT", 3.2); window("baro", 131, 53.5, (3, 2, 1, 0), "baro", 3.8, 5.6)
knob("baro_set", 99, 75, "Altimeter setting", .5, 5, "black", ends=None); toggle("alt_mode", 165, 76, "ALTIMETER: ELECTRIC or PNEUMATIC", ["PNEU", "ELEC"], 1, hide=True); text(148, 80, "ELEC", 2.4)
item("adi_ball", "adi", 88, 121, "ATTITUDE DIRECTOR INDICATOR", r=33, ratio=1.7, drive="")
item("flag", "att_flag", 70, 138, "Attitude: no power, or still aligning", w=14, h=7, legend="OFF", drive="att_flag")
item("needle", "ils_v", 88, 121, "Steering bar: fly towards it", r=27, length=.70, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.0)
item("vtape", "aoa_t", 22, 121, "ANGLE OF ATTACK, degrees: 13 for landing", w=24, h=64, drive="aoa_tape"); text(22, 84, "AOA", 2.8)
item("vtape", "vvi_t", 154, 121, "VERTICAL VELOCITY, feet a minute x1000", w=24, h=64, drive="vvi_tape"); text(154, 84, "VVI", 2.8)

_top = on(-88, -104, PROUD)
panel("pedl", 176, 146, _top, 46, name="Horizontal situation", light="INST", base=(74, 78, 80), thick=8)
item("hsi_card", "hsi", 88, 64, "HORIZONTAL SITUATION INDICATOR: the card turns with the aircraft", r=42, plain=True)
item("needle", "hsi_bug", 88, 64, "Heading marker", r=42, look="bug", length=1, cal=((0, 0), (360, 360)), drive="hsi_bug")
item("needle", "hsi_crs", 88, 64, "Course arrow", r=39, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs")
item("needle", "hsi_brg", 88, 64, "Bearing to the TACAN or the steerpoint", r=40, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", 88, 40, "Compass: no power, or still aligning", w=16, h=7, legend="OFF", drive="hsi_flag")
window("dme", 27, 14, (2, 1, 0), "dme", 6, 9); text(27, 25, "MILES x10", 2.3); window("crsw", 149, 14, (2, 1, 0), "course", 6, 9); text(149, 25, "COURSE", 2.3)
knob("hsi_hdg", 47, 124, "HEADING marker", 0, 8, "black", "HDG", None); knob("hsi_crsk", 129, 124, "COURSE", 0, 8, "black", "CRS", None)
rotary("inst_mode", 22, 70, "INSTRUMENT MODE: what the bearing and miles lead to", ["TCN", "NAV"], 1, -40, 80, 10, "pointer", size=2.6); text(22, 90, "MODE", 2.6)
rotary("fuel_sel", 154, 66, "FUEL QUANTITY SELECT: what the fuel gauge's needles show", ["TEST", "NORM", "RSVR", "INT", "WING", "CTR"], 1, -100, 40, 7, "pointer", size=1.8, rl=11); text(154, 46, "FUEL QTY SEL", 2.4)
toggle("ext_trans", 163, 118, "EXTERNAL FUEL TRANSFER: NORM, or the wing tanks first", ["NORM", "WING"], 0, size=2.4, gap=11)

# --- AUXILIARY CONSOLES: they fall from the panel to the side consoles ------------------------------------------------------
EDGE, INNER, CY = .420, .225, .420                   # the consoles' outer and inner edge, their height
AX0, AX1 = (3.040, .524), (3.352, CY)
ALEN = math.hypot(AX1[0] - AX0[0], AX1[1] - AX0[1]) * 1000


def aux(sd, id, u, v, w, h, name="", lift=.004, light="CONSOLE", **kw):
    """u from the port edge of either auxiliary console, v from its upper end."""
    q = lambda d: (AX0[0] + (AX1[0] - AX0[0]) * d / ALEN, AX0[1] + (AX1[1] - AX0[1]) * d / ALEN)      # noqa: E731
    pl = plane(D(*q(v)), D(*q(v + h))); t = math.radians(pl["tilt"])
    s = (-EDGE if sd < 0 else INNER) + u / 1000
    return panel(id, w, h, (s, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t)), pl["tilt"], name=name, light=light, thick=lift * 1000, base=kw.pop("base", BASE), **kw)


SCALE[0] = 1.25
aux(-1, "gearp", 2, 2, 191, 172, "Landing gear")
cur()["stripes"].append((36, 36, 34, 34)); text(36, 12, "EMER STORES\nJETTISON", 2.4)
button("emer_jett", 36, 36, "EMERGENCY STORES JETTISON: every bomb falls, unarmed. Hold it", 21, 21, None, None, "round", (120, 122, 124))
for _k, _u, _v in (("NOSE", 92, 18), ("LEFT", 76, 42), ("RIGHT", 108, 42)):
    lamp("G_" + _k, _u, _v, 14, 12, "", GRN, f"{_k} wheel is down and locked")
line((92, 26), (88, 34), (88, 50), (68, 56), (68, 60), (88, 58), (88, 66), (82, 71), (102, 71), (96, 66), (96, 58), (116, 60), (116, 56), (96, 50), (96, 34), (92, 26)); text(92, 47, "W\nH\nE\nE\nL\nS", 1.6)
cur()["stripes"].append((142, 17, 30, 12)); toggle("hook", 142, 32, "HOOK: down for the arresting wire", ["UP", "DN"], 0, tip="wide", size=2.6, gap=13)
item("lever", "gear", 168, 92, "LANDING GEAR handle: up or down. It stays down with weight on the wheels", look="gearh", pos=["UP", "DN"], start=1, swing=(26, -26)); text(168, 48, "UP", 3.4); text(168, 137, "DN", 3.4)
toggle("gnd_jett", 24, 88, "GROUND JETTISON: ENABLE lets the stores go on the wheels too", ["ENABLE", "OFF"], 1, size=2.4, gap=12); text(24, 69, "GND JETT", 2.4)
toggle("brk_ch", 62, 92, "BRAKES: channel 1 or 2", ["CHAN 1", "CHAN 2"], 0, size=2.4, gap=12)
toggle("pbrake", 116, 92, "PARKING BRAKE, ANTI-SKID, or OFF. It lets go when the throttle moves forward", ["PARKING BRAKE", "ANTI-SKID", "OFF"], 0, size=2.4, gap=12)
toggle("cat", 24, 142, "STORES CONFIGURATION: CAT III holds the turns back for heavy loads", ["CAT I", "CAT III"], 0, size=2.4, gap=12); text(24, 122, "STORES CONFIG", 2.4)
button("horn", 66, 142, "HORN SILENCER: the gear warning horn", 11, 11, None, None, "round", (210, 208, 196)); text(66, 126, "HORN\nSILENCER", 2.4)
toggle("ldg_lts", 106, 142, "LIGHTS: LANDING, OFF or TAXI", ["LANDING", "OFF", "TAXI"], 1, tip="wide", size=2.4, gap=13)
cur()["stripes"].append((140, 152, 22, 22)); button("dn_lock", 140, 152, "DOWN LOCK RELEASE: frees the gear handle should its lock fail", 12, 12, None, None, "round", (214, 168, 30)); text(140, 134, "DN LOCK REL", 2.2)

aux(-1, "taux", 2, 177, 52, 86, "Threat warning, auxiliary")
text(26, 9, "THREAT\nWARNING AUX", 2.2)
for _k, (_id, _s, _n) in enumerate((("ta_search", "SEARCH", "SEARCH: also shows radars that only search"), ("ta_act", "ACT\nPWR", "ACTIVITY and POWER"), ("ta_alt", "LOW\nALT", "ALTITUDE: puts the short range weapons first"), ("ta_pwr", "POWER", "RADAR WARNING RECEIVER: power"))):
    button(_id, 14 + 24 * (_k % 2), 27 + 21 * (_k // 2), _n, 20, 16, _s, "L_" + _id, glow=GRN, latch=_k != 1, **KEY)
knob("ta_dim", 26, 71, "Threat warning lamps: brightness", .8, 8, "black", None, None); text(43, 80, "DIM", 2.2)
aux(-1, "altg", 2, 266, 52, 50, "Alternate gear")
text(26, 8, "ALT GEAR", 2.6); item("pull", "alt_gear", 26, 28, "ALTERNATE GEAR handle: lets the wheels down with stored air when there is no hydraulic pressure", look="tee_s", pos=["IN", "OUT"], start=0, travel=.05, across=True)

aux(-1, "cmds", 57, 177, 136, 139, "Chaff and flares")
text(128, 70, "C\nM\nD\nS", 3.0); cur()["boxes"].append((62, 11, 108, 10))
for _u, _s, _g, _n in ((26, "NO GO", AMB, "The dispensers have no power or are empty"), (58, "GO", GRN, "The dispensers are ready"), (94, "DISPENSE RDY", GRN, "It waits for your word to throw")):
    lamp("CM_" + _s.replace(" ", "_"), _u, 11, 26 if _u < 90 else 38, 8, _s, _g, _n, 4)
digits("ch_n", 74, 27, (1, 0), "ch_n", 5, 8, GRN, "Chaff left"); digits("fl_n", 102, 27, (1, 0), "fl_n", 5, 8, GRN, "Flares left"); text(74, 38, "CH", 2.6); text(102, 38, "FL", 2.6); text(46, 38, "O1", 2.6)
for _id, _u, _v, _s, _n, _st in (("cm_rwr", 18, 38, "RWR", "RADAR WARNING RECEIVER feeds the dispensers", 1), ("cm_jmr", 18, 77, "JMR", "JAMMER works with the dispensers", 1), ("cm_mws", 18, 115, "MWS", "Missile warning (not fitted)", 1), ("cm_o1", 46, 57, "", "Other dispenser 1 (empty)", 1), ("cm_ch", 74, 57, "", "CHAFF", 1), ("cm_fl", 102, 57, "", "FLARES", 1)):
    toggle(_id, _u, _v, _n + ": ON or OFF", ["ON", "OFF"], _st, size=2.2, gap=11)
    if _s: text(_u, _v - 17, _s, 2.6)
toggle("cm_jett", 46, 108, "CMDS JETTISON: throws every flare away", ["JETT", "OFF"], 1, tip="guard", size=2.4, gap=13)
rotary("cm_prgm", 71, 108, "PROGRAM: how many go for one press", ["BIT", "1", "2", "3", "4"], 1, -90, 45, 9, "pointer", size=2.2); text(71, 88, "PRGM", 2.4)
rotary("cm_mode", 110, 108, "MODE: OFF, STANDBY, by hand, semi-automatic, AUTOMATIC (flares go by themselves when a missile comes), or BYPASS", ["OFF", "STBY", "MAN", "SEMI", "AUTO", "BYP"], 0, -100, 40, 9, "pointer", size=2.0); text(110, 88, "MODE", 2.4)

aux(1, "compp", 2, 2, 60, 58, "Magnetic compass", light="INST", lift=.010, base=(26, 26, 27)); item("compass", "mag", 30, 29, "Magnetic compass: works without power", r=21)
aux(1, "fuelp", 65, 2, 66, 66, "Fuel quantity", light="INST")
dial("fuel_al", 33, 33, 29, "FUEL, pounds x1000: AFT and LEFT tanks", ((0, -150), (4.2, 130)), {0: "0", 1: "10", 2: "20", 3: "30", 4: "40"}, .2, 1, ("FUEL",), needle="white", length=.82)
item("needle", "fuel_fr", 33, 33, "FUEL, pounds x1000: FORWARD and RIGHT tanks", r=29, length=.62, look="white", cal=((0, -150), (4.2, 130)), drive="fuel_fr", up=-1.2)
window("fuel_t", 28, 47, (4, 3, 2), "fuel_tot", 4.6, 7); text(42, 47.5, "00", 5)
aux(1, "hydp", 134, 2, 58, 96, "Hydraulic pressure", light="INST")
for _k in range(2):
    dial("hyd_" + "ab"[_k], 29, 26 + 45 * _k, 20, f"HYDRAULIC PRESSURE, system {'AB'[_k]}, psi x1000", ((0, -140), (4, 140)), {k: str(k) for k in range(5)}, .5, 1, ("HYD " + "AB"[_k],), arcs=((2.85, 3.25, G_ARC),))
aux(1, "pfldp", 2, 71, 129, 40, "Fault list", light="INST"); screen("pfl_scr", 64, 20, 116, 30, "PILOT FAULT LIST DISPLAY: what has failed; F-ACK shows the next", reg(160, 420, 320, 60))
CAP = """
FLCS FAULT|ENGINE FAULT|AVIONICS FAULT|SEAT NOT ARMED
ELEC SYS|SEC|EQUIP HOT|NWS FAIL
PROBE HEAT|FUEL/OIL HOT|RADAR ALT|ANTI SKID
CADC|INLET ICING|IFF|HOOK
STORES CONFIG|OVERHEAT|NUCLEAR|OXY LOW
LE FLAPS|EEC|SPARE|CABIN PRESS
FWD FUEL LOW|BUC|SPARE 2|SPARE 3
AFT FUEL LOW|SPARE 4|SPARE 5|SPARE 6
"""
aux(1, "caution", 2, 114, 129, 126, "Caution panel", base=(24, 24, 25), light="")
for _r, _row in enumerate(CAP.strip().split("\n")):
    for _c, _w in enumerate(_row.split("|")):
        _a = _w.split(" ")
        lamp("C_" + _w.replace(" ", "_").replace("/", "_"), 17.6 + _c * 31.3, 10.5 + _r * 15, 29.5, 13.2, "—" if _w.startswith("SPARE") else (_w if len(_a) < 2 else (_a[0] + "\n" + " ".join(_a[1:]))), AMB, "Caution lamp, not used" if _w.startswith("SPARE") else "CAUTION: " + _w, 4.8)
aux(1, "smallp", 134, 101, 58, 139, "Emergency power, cabin, clock", light="INST")
dial("epu_f", 29, 24, 19, "EPU FUEL (hydrazine), per cent", ((0, -140), (100, 140)), {0: "0", 50: "50", 100: "100"}, 10, 50, ("EPU", "FUEL %"))
dial("cabin", 29, 67, 19, "CABIN PRESSURE altitude, feet x1000", ((0, -140), (50, 140)), {0: "0", 10: "10", 20: "20", 30: "30", 50: "50"}, 5, 10, ("CABIN", "ALT"))
dial("clk_m", 29, 112, 21, "Clock (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(0, 12, 3)}, 5, 15, (), length=.84); item("needle", "clk_h", 29, 112, "Clock", r=21, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)

# --- SIDE CONSOLES: read with the head turned, so "up" is outboard ------------------------------------------------------------
LIFT = .004


def side(sd, id, x, across, w, h, name="", light="CONSOLE", base=BASE, **kw):
    """x: the panel's forward end, millimetres aft of the console's; across: from the outer edge inwards."""
    a = 3.360 + x / 1000
    at = D(a + w / 1000, CY + LIFT, -(EDGE - across / 1000)) if sd < 0 else D(a, CY + LIFT, EDGE - across / 1000)
    return panel(id, w, h, at, 0, 90 if sd < 0 else -90, name=name, light=light, base=base, thick=4, **kw)


def down(s, u=4, h=60, size=2.6):
    """A panel's name down its left edge."""
    for k, c in enumerate(s):
        text(u, h / 2 + (k - (len(s) - 1) / 2) * size * 1.5, c, size)


SCALE[0] = 1.3
# port: throttle, radios
side(-1, "thrq", 4, 3, 236, 42, "Throttle")
item("throttle", "thr", 62, 17, "THROTTLE: tap to bring it over the stop at OFF, drag it from IDLE to MIL and on to full afterburner", travel=.132)
for _u, _s in ((35, "OFF"), (62, "IDLE"), (161, "MIL"), (194, "MAX AB")):
    text(_u, 37, _s, 3); line((_u, 29), (_u, 33))
side(-1, "mpitch", 4, 47, 110, 44, "Manual pitch")
toggle("man_pitch", 55, 25, "MANUAL PITCH OVERRIDE: full tail in a deep stall. Hold", ["OVRD", "NORM"], 1, side=True, spring=(0,), size=2.6, gap=11); text(55, 9, "MANUAL PITCH", 2.8)
side(-1, "uhf", 4, 93, 110, 110, "UHF radio")
text(55, 7, "UHF", 3.2)
window("uhf_f", 47, 24, (5, 4, 3, 2, 1, 0), "uhf_khz", 8, 12)
rotary("uhf_mhz", 26, 54, "UHF radio, megahertz", [str(225 + 5 * k) for k in range(16)], 5, -150, 20, 10, "black", hide=True); text(26, 39, "MHz", 2.3); rotary("uhf_dec", 60, 54, "UHF radio, decimals", [f".{25 * k:03d}" for k in range(16)], 0, -150, 20, 10, "black", hide=True); text(60, 39, "kHz", 2.3)
rotary("uhf_mode", 26, 89, "UHF RADIO: OFF, main, main and guard", ["OFF", "MAIN", "BOTH"], 0, -50, 50, 8, "pointer", size=2.2); knob("uhf_vol", 92, 54, "UHF volume", .6, 7, "black", "VOL", None); button("uhf_tone", 92, 89, "TONE", 11, 11, None, None, "round", (200, 198, 186)); text(92, 77, "TONE", 2.3); toggle("uhf_sq", 62, 89, "SQUELCH", ["ON", "OFF"], 0, size=2.2, gap=10); text(76, 89, "SQ", 2.2)

side(-1, "engst", 117, 47, 146, 76, "Engine and jet fuel starter")
text(73, 7, "ENG & JET START", 3.2)
toggle("jfs", 78, 40, "JET FUEL STARTER: START 2 turns the engine from both bottles, START 1 from one. It goes back to OFF by itself at 55 % rpm", ["START 1", "OFF", "START 2"], 1, tip="white", size=2.6, gap=13); text(96, 22, "JFS", 2.8)
lamp("JFS_RUN", 46, 28, 22, 11, "RUN", GRN, "The jet fuel starter runs", 5)
toggle("eng_cont", 124, 42, "ENGINE CONTROL: PRIMARY, or SECONDARY without afterburner", ["PRI", "SEC"], 0, tip="guard", size=2.6, gap=14); text(124, 20, "ENG CONT", 2.5)
toggle("ab_reset", 22, 44, "AFTERBURNER RESET, ENGINE DATA", ["AB RESET", "NORM", "ENG DATA"], 1, spring=(0, 2), size=2.2, gap=12); toggle("max_pwr", 50, 57, "MAX POWER", ["MAX", "OFF"], 1, size=2.2, gap=9)
side(-1, "audio", 117, 125, 146, 78, "Audio")
text(73, 7, "AUDIO", 3.2)
for _k, (_id, _s, _v) in enumerate((("comm1", "COMM 1", .7), ("comm2", "COMM 2", .7), ("msl", "MSL", .7), ("thrt", "THREAT", .7), ("icm", "INTERCOM", .6), ("tcnv", "TACAN", .4), ("ilsv", "ILS", 0), ("tfv", "TF", 0))):
    knob("au_" + _id, 21 + 35 * (_k % 4), 28 + 33 * (_k // 4), _s + " volume" + (": the Sidewinder's growl" if _id == "msl" else ": the threat warning tones" if _id == "thrt" else ""), _v, 7, "grey", None, None); text(21 + 35 * (_k % 4), 17 + 33 * (_k // 4), _s, 2.3)

# emergency power, electrics, recorder, jammer
side(-1, "epu", 266, 3, 146, 52, "Emergency power unit")
down("EPU", 5, 52)
toggle("epu", 34, 27, "EMERGENCY POWER UNIT: NORM, it starts by itself when the generators or the hydraulics fail", ["ON", "NORM", "OFF"], 2, tip="guard", size=2.6, gap=14)
lamp("EPU_RUN", 76, 26, 22, 13, "RUN", GRN, "The emergency power unit runs", 5); lamp("EPU_AIR", 104, 19, 26, 11, "AIR", AMB, "It runs on engine air", 4.6); lamp("EPU_HYD", 104, 33, 26, 11, "HYDRAZN", AMB, "It runs on hydrazine", 4.6)
side(-1, "elec", 266, 57, 146, 80, "Electrical power")
down("ELEC", 5, 80)
toggle("main_pwr", 34, 42, "MAIN POWER: BATT gives the battery only, MAIN PWR joins the generators too", ["MAIN PWR", "BATT", "OFF"], 2, tip="wide", size=2.8, gap=15)
button("caut_rst", 78, 34, "CAUTION RESET: electrical faults", 12, 12, None, None, "round", (200, 198, 186)); text(78, 20, "CAUTION\nRESET", 2.2)
for _k, (_s, _n) in enumerate((("FLCS PMG", "The flight controls have no generator of their own yet"), ("MAIN GEN", "The main generator is off"), ("STBY GEN", "The standby generator is off"), ("EPU GEN", "The emergency generator has failed"), ("EPU PMG", "The emergency unit's own generator has failed"))):
    lamp("E_" + _s.replace(" ", "_"), 122, 12 + 13.5 * _k, 36, 11.5, _s, AMB, _n, 4.8)
text(80, 52, "ACFT BATT", 2.4)
for _k, (_s, _n) in enumerate((("TO FLCS", "The battery feeds the flight controls"), ("FLCS RLY", "The flight controls are not on the battery"), ("FAIL", "The battery has failed"))):
    lamp("E_" + _s.replace(" ", "_"), 66 if _k < 2 else 92, 61 + 11 * (_k % 2) if _k < 2 else 66, 28 if _k < 2 else 20, 10, _s, AMB, _n, 4.4)
side(-1, "avtr", 266, 139, 50, 64, "Video recorder")
text(25, 7, "AVTR", 2.8); toggle("avtr", 25, 36, "VIDEO RECORDER: films the head-up display (no use here)", ["ON", "AUTO", "OFF"], 2, size=2.4, gap=13)
side(-1, "ecm", 318, 139, 94, 64, "Jamming pod")
text(47, 7, "ECM", 2.8); toggle("ecm", 18, 34, "ECM POD: OPERATE, STANDBY or OFF", ["OPR", "STBY", "OFF"], 2, tip="white", size=2.4, gap=13); toggle("ecm_x", 46, 34, "ECM TRANSMIT: 3 jams all the time, 1 only when a radar aims at you", ["3", "2", "1"], 2, size=2.4, gap=13)
for _k in range(4):
    button(f"ecm_{_k + 1}", 68 + 17 * (_k % 2), 23 + 19 * (_k // 2), f"ECM band {_k + 1}", 14, 15, str(_k + 1), f"L_ecm_{_k + 1}", glow=GRN, latch=True, **KEY)

# fuel, transponder, outside lights
side(-1, "fuel", 415, 3, 146, 52, "Fuel")
down("FUEL", 5, 52)
toggle("fuel_mst", 30, 27, "FUEL MASTER: OFF shuts the engine's fuel", ["MASTER", "OFF"], 0, tip="guard", size=2.4, gap=14); toggle("inert", 58, 27, "TANK INERTING: halon in the tanks, before a fight", ["TANK\nINERT", "OFF"], 1, size=2.2, gap=12)
rotary("eng_feed", 91, 30, "ENGINE FEED: NORM keeps the tanks level by itself", ["OFF", "NORM", "AFT", "FWD"], 1, -90, 60, 10, "pointer", size=2.3); text(91, 8, "ENG FEED", 2.4); toggle("ar_door", 128, 29, "AIR REFUEL door", ["OPEN", "CLOSE"], 1, size=2.3, gap=12); text(128, 8, "AIR REFUEL", 2.2)
side(-1, "iff", 415, 57, 146, 70, "Transponder")
down("IFF", 5, 70)
rotary("iff_m", 34, 32, "TRANSPONDER MASTER", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -110, 50, 11, "pointer", size=2.2)
drum("iff_c", 90, 50, 4, "Mode 1 and 3 code", None, 8, 12, True, "1200", "01234567"); text(90, 38, "MODE 1    MODE 3", 2.2); toggle("iff_m4", 72, 18, "MODE 4 code", ["ZERO", "A/B", "HOLD"], 1, size=2.0, gap=10, side=True); toggle("iff_rep", 130, 24, "MODE 4 reply", ["B", "A", "OUT"], 2, size=2.2, gap=11); lamp("IFF_REPLY", 130, 56, 22, 10, "REPLY", GRN, "Transponder answers", 4)
side(-1, "extl", 415, 129, 146, 74, "Outside lights")
down("EXTLTG", 5, 74, 2.3)
rotary("anti", 28, 24, "ANTI-COLLISION strobe", ["OFF", "1", "2", "3"], 0, -90, 45, 8, "pointer", size=2.2); text(28, 7, "ANTI-COLL", 2.2)
toggle("pos_fl", 62, 24, "POSITION LIGHTS: flashing or steady", ["FLASH", "STEADY"], 1, size=2.1, gap=11); toggle("pos_wt", 92, 24, "WING AND TAIL LIGHTS", ["BRT", "OFF", "DIM"], 1, size=2.1, gap=11); toggle("pos_fu", 122, 24, "FUSELAGE LIGHTS", ["BRT", "OFF", "DIM"], 1, size=2.1, gap=11); text(92, 7, "WG/TAIL", 2.1); text(122, 7, "FUSELAGE", 2.1); text(62, 7, "POSITION", 2.1)
knob("form", 28, 56, "FORMATION LIGHTS", 0, 8, "grey", None, None); text(28, 43, "FORM", 2.2); rotary("ext_mst", 76, 55, "OUTSIDE LIGHTS, MASTER", ["OFF", "NORM"], 1, -50, 100, 10, "pointer", size=2.3); text(76, 70, "MASTER", 2.2); knob("arl", 122, 56, "AIR REFUELLING LIGHT", 0, 8, "grey", None, None); text(122, 43, "AERIAL REF", 2.1)

# flight controls, trim, test
side(-1, "fltc", 564, 3, 124, 98, "Flight controls")
text(62, 7, "FLT CONTROL", 3)
toggle("dbu", 24, 28, "DIGITAL BACKUP of the flight control computer", ["BACKUP", "OFF"], 1, tip="guard", size=2.2, gap=12); toggle("altf", 62, 28, "ALTERNATE FLAPS: EXTEND, or NORM with the gear", ["EXTEND", "NORM"], 1, size=2.2, gap=12)
lamp("F_RUN", 102, 22, 26, 11, "RUN", GRN, "The flight control test runs", 4.8); lamp("F_FAIL", 102, 35, 26, 11, "FAIL", RED_, "The flight controls failed their test", 4.8)
toggle("lef", 24, 72, "LEADING EDGE FLAPS: AUTO, or locked", ["LOCK", "AUTO"], 1, size=2.2, gap=12); toggle("flcs_rst", 62, 72, "FLCS RESET: clears faults of the flight controls. Hold", ["RESET", "OFF "], 1, spring=(0,), size=2.2, gap=12); toggle("flcs_bit", 100, 72, "FLCS BIT: a test of the flight controls, on the ground. It goes back by itself", ["BIT", "OFF"], 1, tip="white", size=2.2, gap=12)
for _u, _s in ((24, "LE FLAPS"), (62, "FLCS"), (100, "FLCS")): text(_u, 52, _s, 2.2)
side(-1, "trim", 564, 103, 124, 100, "Manual trim")
text(62, 7, "MANUAL TRIM", 3)
knob("trim_r", 26, 38, "ROLL TRIM", .5, 13, "thumb", None, None); text(26, 14, "ROLL", 2.3); toggle("trim_ap", 92, 30, "TRIM / AUTOPILOT: DISC cuts the stick's trim button and the autopilot off", ["NORM", "DISC"], 0, size=2.2, gap=12)
knob("trim_y", 26, 81, "YAW TRIM", .5, 10, "bar", "YAW", ("L", "R")); knob("trim_p", 92, 76, "PITCH TRIM", .5, 11, "bar", "PITCH", ("DN", "UP"))
side(-1, "testp", 691, 3, 70, 150, "Test")
text(35, 7, "TEST", 3)
button("t_fire", 20, 24, "FIRE AND OVERHEAT DETECT: hold, ENG FIRE and OVERHEAT must light", 11, 11, None, None, "round", (200, 198, 186)); text(20, 35, "FIRE & OHEAT", 2.0); button("t_lts", 52, 24, "MAL AND IND LIGHTS: hold, every lamp lights", 11, 11, None, None, "round", (200, 198, 186)); text(52, 35, "MAL & IND", 2.0)
toggle("probe", 20, 60, "PROBE HEAT", ["PROBE HT", "OFF", "TEST"], 1, spring=(2,), size=2.0, gap=11); toggle("t_epu", 52, 60, "EPU / GEN TEST: hold with the engine over 80 %, the unit must run on air", ["EPU/GEN", "OFF"], 1, spring=(0,), size=2.0, gap=11)
toggle("t_flcs", 20, 104, "FLCS POWER TEST: hold TEST on battery power, lamps A to D light", ["TEST", "NORM", "MAINT"], 1, spring=(0,), size=2.0, gap=11); text(20, 86, "FLCS PWR", 2.0)
for _k in range(4):
    lamp("FP_" + "ABCD"[_k], 46 + 15 * (_k % 2), 98 + 13 * (_k // 2), 13, 11, "ABCD"[_k], GRN, f"Flight control branch {'ABCD'[_k]} has power", 6)
text(53, 88, "FLCS PWR", 2.0)
side(-1, "antig", 691, 155, 70, 48, "Anti-g"); button("t_g", 35, 30, "ANTI-G TEST: blows up the g-suit", 13, 13, None, None, "round", (200, 198, 186)); text(35, 12, "ANTI-G TEST", 2.4)

# port wall: canopy and defog
panel("wall_l", 300, 78, D(3.990, .588, -.4215), 90, 90, name="Canopy", light="CONSOLE", base=(94, 98, 100), thick=3)
cur()["stripes"].append((172, 38, 58, 30)); item("pull", "can_jett", 172, 38, "CANOPY JETTISON: blows the canopy off (kept from working here)", look="tee_s", pos=["IN", "OUT"], start=0, travel=.03, across=True); text(172, 62, "CANOPY JETTISON", 3.2)
toggle("canopy", 232, 40, "CANOPY switch: OPEN, or CLOSE. Its handle must be unlocked to open", ["OPEN", "OFF ", "CLOSE"], 1, size=2.8, gap=14); text(232, 12, "CANOPY", 2.8)
item("lever", "can_lock", 272, 46, "CANOPY HANDLE: LOCK it before you taxi", look="spider", pos=["UNLOCK", "LOCK"], start=0, swing=(0, 58)); text(272, 8, "HANDLE", 2.6); text(262, 72, "LOCK", 2.4)
knob("defog", 60, 40, "DEFOG lever: warm air to the canopy", .2, 10, "bar", "DEFOG", ("MIN", "MAX"))

# starboard: behind the stick
side(1, "snsr", 142, 3, 48, 200, "Sensor power")
text(24, 7, "SNSR PWR", 2.6)
for _k, (_id, _s, _n, _p) in enumerate((("hdptl", "LEFT HDPT", "LEFT HARDPOINT: power for a pod on the intake (none fitted)", ["ON", "OFF"]), ("hdptr", "RIGHT HDPT", "RIGHT HARDPOINT: power for a pod on the intake (none fitted)", ["ON", "OFF"]), ("fcr", "FCR", "FIRE CONTROL RADAR: power", ["ON", "OFF"]), ("ralt", "RDR ALT", "RADAR ALTIMETER: power", ["ON", "STBY", "OFF"]))):
    toggle(_id, 24, 38 + 46 * _k, _n, _p, len(_p) - 1, size=2.3, gap=11, tip="white" if _k > 1 else "steel"); text(24, 21 + 46 * _k, _s, 2.3)
side(1, "nuc", 193, 3, 108, 50, "Consent and cipher")
toggle("nuclear", 32, 27, "NUCLEAR CONSENT (guarded, not used)", ["ARM", "OFF"], 1, tip="guard", size=2.3, gap=13); text(32, 8, "NUCLEAR CONSENT", 2.0); toggle("cipher", 80, 27, "PLAIN or CIPHER radio", ["PLAIN", "CIPHER"], 0, size=2.3, gap=12)
side(1, "hudp", 193, 55, 108, 148, "Head-up display")
text(54, 7, "HUD", 3.2)
for _k, (_id, _p, _n, _st) in enumerate((("h_vv", ["VV/VAH", "VAH", "OFF"], "SCALES on the head-up display: with vertical speed, speed and height, or none", 1), ("h_fpm", ["ATT/FPM", "FPM", "OFF"], "PITCH LADDER AND FLIGHT PATH MARKER: both, the marker alone, or none", 0), ("h_ded", ["DED DATA", "PFL", "OFF"], "Data display's lines on the head-up display", 2), ("h_ret", ["STBY", "PRI", "OFF"], "DEPRESSIBLE RETICLE: the standby reticle, for aiming when nothing else works", 2), ("h_spd", ["CAS", "TAS", "GND SPD"], "SPEED on the head-up display: calibrated, true, or over the ground", 0), ("h_alt", ["RADAR", "BARO", "AUTO"], "ALTITUDE on the head-up display: radar altimeter, barometric, or radar when low", 2), ("h_brt", ["DAY", "AUTO", "NIGHT"], "BRIGHTNESS of the head-up display", 1), ("h_test", ["STEP", "ON", "OFF"], "HUD TEST picture", 2))):
    toggle(_id, 28 + 52 * (_k % 2), 27 + 33.5 * (_k // 2), _n, _p, _st, size=2.0, gap=11)
side(1, "intl", 304, 3, 92, 150, "Inside lights")
text(46, 7, "LIGHTING", 3.2); text(46, 14, "PRIMARY", 2.2); text(46, 82, "FLOOD", 2.2)
for _id, _u, _v, _s, _n in (("lt_cons", 24, 34, "CONSOLES", "Console panels: lighting"), ("lt_inst", 68, 34, "INST PNL", "Instrument panel: lighting"), ("lt_ded", 46, 62, "DATA DISPLAY", "Data entry display: brightness"), ("fl_cons", 24, 104, "CONSOLES", "FLOOD LIGHTS over the consoles"), ("fl_inst", 68, 104, "INST PNL", "FLOOD LIGHTS over the instruments")):
    knob(_id, _u, _v, _n, .8 if _id == "lt_ded" else 0, 9, "grey", None, None); text(_u, _v - 13, _s, 2.2)
toggle("mal_ind", 46, 134, "WARNING AND CAUTION LAMPS: bright or dim", ["BRT", "DIM"], 0, side=True, size=2.4, gap=10); text(46, 122, "MAL & IND LTS", 2.2)
side(1, "aircon", 399, 3, 62, 150, "Air conditioning")
text(31, 7, "AIR COND", 3); rotary("air_src", 31, 46, "AIR SOURCE: NORM cools and pressurises the cockpit and cools the radar", ["OFF", "NORM", "DUMP", "RAM"], 1, -90, 60, 12, "pointer", size=2.4); text(31, 24, "AIR SOURCE", 2.2); knob("temp", 31, 110, "TEMPERATURE of the cockpit", .5, 12, "bar", "TEMP", ("COOL", "WARM"))
side(1, "zero", 304, 155, 157, 48, "Zeroize and voice message")
toggle("zeroize", 40, 26, "ZEROIZE: wipes the secret codes (guarded)", ["OFP", "OFF", "DATA"], 1, tip="guard", size=2.2, gap=13); text(74, 26, "ZEROIZE", 2.6); toggle("voice_m", 118, 26, "VOICE MESSAGE: the spoken warnings", ["VOICE MSG", "INHIBIT"], 0, size=2.2, gap=12)
side(1, "ky58", 464, 3, 140, 66, "Voice scrambler")
text(70, 7, "KY-58", 3); rotary("ky_mode", 28, 38, "KY-58 voice scrambler: mode", ["P", "C", "LD", "RV"], 0, -75, 50, 9, "pointer", size=2.4); rotary("ky_fill", 104, 38, "KY-58: code", ["1", "2", "3", "4", "5", "6"], 0, -125, 50, 9, "pointer", size=2.4); knob("ky_vol", 66, 40, "KY-58: volume", .5, 7, "black", "VOLUME", None)
side(1, "oxy", 464, 71, 140, 132, "Oxygen", base=(28, 30, 32))
text(70, 8, "OXYGEN REGULATOR", 3); dial("oxy_p", 98, 44, 25, "OXYGEN pressure, psi x100", ((0, -140), (5, 140)), {k: str(k) for k in range(6)}, .5, 1, ("PSI", "x100"), arcs=((.5, 1.2, G_ARC),))
item("flag", "oxy_flow", 34, 40, "FLOW: blinks white as you breathe", w=26, h=11, legend="FLOW", drive="oxy_flow"); cur()["boxes"].append((34, 40, 30, 15)); text(34, 26, "FLOW", 2.6)
toggle("oxy_emer", 30, 92, "OXYGEN: EMERGENCY, NORMAL, or TEST MASK", ["EMER", "NORM", "TEST"], 1, spring=(2,), tip="red", size=2.4, gap=13); toggle("oxy_100", 70, 92, "OXYGEN: 100 % or mixed", ["100%", "NORM"], 1, tip="white", size=2.4, gap=13); toggle("oxy_sup", 110, 92, "OXYGEN SUPPLY", ["PBG", "ON", "OFF"], 2, tip="green", size=2.4, gap=13); text(110, 116, "SUPPLY", 2.4)
side(1, "antiice", 607, 3, 146, 50, "Engine anti-ice, antennas")
toggle("eng_ice", 30, 28, "ENGINE ANTI-ICE: AUTO warms the intake when ice is found", ["ON", "AUTO", "OFF"], 1, size=2.3, gap=12); text(30, 8, "ANTI ICE ENG", 2.2); toggle("ant_iff", 84, 28, "IFF antenna", ["UPPER", "NORM", "LOWER"], 1, size=2.2, gap=12); toggle("ant_uhf", 124, 28, "UHF antenna", ["UPPER", "NORM", "LOWER"], 1, size=2.2, gap=12); text(84, 8, "IFF  ANT SEL", 2.1); text(124, 8, "UHF", 2.1)
side(1, "avpwr", 607, 55, 146, 148, "Avionics power")
text(73, 8, "AVIONICS POWER", 3.2)
for _k, (_id, _s, _n) in enumerate((("fcc", "FCC", "FIRE CONTROL COMPUTER: works out the aiming marks"), ("sms", "SMS", "STORES MANAGEMENT SET: bombs, missiles and gun"), ("mfd", "MFD", "MULTIFUNCTION DISPLAYS"), ("ufc", "UFC", "UP-FRONT CONTROLS: keypad and data display"), ("map", "MAP", "Moving map: the left display's HSD page"))):
    toggle("av_" + _id, 20 + 26.5 * _k, 44, _n, [_s, "OFF"], 1, size=2.5, gap=13, tip="white")
rotary("ins", 58, 104, "INERTIAL NAVIGATION: turn to NORM, wait until it has aligned (standing still), then NAV", ["OFF", "STOR HDG", "NORM", "NAV"], 0, -75, 50, 14, "pointer", size=2.7); text(58, 132, "INS", 3)
lamp("INS_RDY", 118, 104, 36, 14, "INS RDY", GRN, "Aligned: turn INS to NAV", 5)

# on the seat's port side
panel("seat_p", 70, 30, D(3.565, .478, -.2245), 0, 90, name="Ejection seat", light="CONSOLE", base=(74, 78, 80), thick=4)
item("lever", "seat_arm", 35, 18, "EJECTION SEAT lever: ARMED before take-off", look="safety", pos=["SAFE", "ARMED"], start=0, swing=(-40, 40)); text(13, 6, "SAFE", 3); text(56, 6, "ARMED", 3)

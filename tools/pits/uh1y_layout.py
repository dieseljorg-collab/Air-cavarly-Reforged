"""Every panel, switch, knob, lamp and display of the UH-1Y's cockpit (game id uh1y), as data (see sheet.py).

The panel, the two keyboards and the console were laid out off a 360 degree film of a Venom's cockpit in
flight and stills of another one. The lettering cannot be read in them: what stands where is the real
aircraft's, most of the names are this game's, chosen from what is written about the aircraft (an APU
that is started from the battery and gives start air and electricity, throttles on the collective, two
mission computers, four displays, a countermeasures suite). The overhead panel was not in any picture and
is a guess throughout.
"""
import math
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, plane, text
from levers import Collective

LIGHTS = ["", "PANEL", "CONSOLE", "OVERHEAD", "KEYS", "GRIP"]
BASE = (58, 59, 61)
KEY = (64, 65, 67)
PITCH = math.radians(4.15)


# --- the drawing frame of tools/uh1y (uh1y_lib.D): x aft, y up, s to starboard, nose up on its skids -------------
def D(x, y, s=0.0):
    a = 4.45 - x
    return (s, a * math.cos(PITCH) - y * math.sin(PITCH) + .31118, a * math.sin(PITCH) + y * math.cos(PITCH) - .31785)


# --- INSTRUMENT PANEL ------------------------------------------------------------------------------------------
PC, TILT = D(1.20, 1.40), 90 - 16 + 4.15
LEAN = math.radians(90 - TILT)
PW, PH = 1.46, .44


def on_panel(u, v, lift=0.0):
    """A place on the instrument panel: millimetres from its middle, v down, standing `lift` metres proud."""
    a, b = u / 1000, -v / 1000
    return (PC[0] + a, PC[1] + b * math.sin(LEAN) - lift * math.cos(LEAN), PC[2] + b * math.cos(LEAN) + lift * math.sin(LEAN))


def inst(id, u, v, w, h, name="", light="PANEL", lift=.005, base=BASE, **kw):
    """A unit's own plate with its middle at (u, v). Millimetres inside run from the plate's middle."""
    panel(id, w, h, on_panel(u - w / 2, v - h / 2, lift), TILT, name=name, light=light, base=base, thick=lift * 1000, **kw)
    return lambda a, b: (w / 2 + a, h / 2 + b)


# the four displays; every one shows any page, chosen with the keys over it
SHEET = (1024, 512)
MFDS = (("m1", -.5655, "Copilot's outer display"), ("m2", -.3155, "Copilot's inner display"), ("m3", .3155, "Pilot's inner display"), ("m4", .5655, "Pilot's outer display"))
PAGES = ("FLT", "SYS", "MAP", "EW", "WPN", "COM")
for _k, (_id, _x, _n) in enumerate(MFDS):
    G = inst(_id, _x * 1000, -52, 246, 206, _n)
    _a, _b = (_k % 2) * 340, (_k // 2) * 256
    screen(_id + "_scr", *G(0, 0), 203, 152, _n, (_a / SHEET[0], _b / SHEET[1], (_a + 336) / SHEET[0], (_b + 252) / SHEET[1]))
    for _i, _s in enumerate(PAGES):
        button(f"{_id}_{_s.lower()}", *G(-82.5 + _i * 33, -91), f"{_n}: {_s} page", 15, 10, "|", None, col=KEY)
        button(f"{_id}_b{_i}", *G(-82.5 + _i * 33, 91), f"{_n}: " + ("day or night colours" if _i == 0 else "dimmer" if _i == 4 else "brighter" if _i == 5 else "next page" if _i == 3 else "swap with the display beside it" if _i == 2 else "the flight page"), 15, 10, "|", None, col=KEY)
    for _i in range(5):
        for _s in (-1, 1):
            _w = "map shows more" if (_s, _i) == (1, 0) else "map shows less" if (_s, _i) == (1, 1) else "steer to the next landing zone" if (_s, _i) == (1, 2) else "steer to the base" if (_s, _i) == (1, 3) else "" 
            if _w:
                button(f"{_id}_r{_i}", *G(111.5, -58 + _i * 29), f"{_n}: {_w}", 10, 15, "-", None, col=KEY)
            else:
                cur().setdefault("dead", []).append(G(_s * 111.5, -58 + _i * 29))

# between them: a dark panel whose legends show only when they are lit
G = inst("dead", 0, -92, 372, 122, "Warnings", base=(46, 46, 48))
line(G(-62, -56), G(-62, 56), w=.3); line(G(62, -56), G(62, 56), w=.3)
for _i, (_id, _s, _n) in enumerate((("fire_t1", "ENG 1\nFIRE", "ENGINE 1 FIRE: press it to cut that engine's fuel and arm the bottles"), ("fire_apu", "APU\nFIRE", "APU FIRE: press it to shut the APU down"), ("fire_t2", "ENG 2\nFIRE", "ENGINE 2 FIRE: press it to cut that engine's fuel and arm the bottles"))):
    button(_id, *G(-38 + _i * 38, -38), _n, 32, 20, _s, ("T1", "TA", "T2")[_i], latch=True, col=(40, 40, 42), glow=RED_)
for _i, (_id, _s, _n) in enumerate((("bot_main", "MAIN\nBTL", "MAIN fire bottle into the engine whose FIRE button is in"), ("bot_res", "RESERVE\nBTL", "RESERVE fire bottle"))):
    button(_id, *G(-24 + _i * 48, -6), _n, 32, 18, _s, ("BM", "BR")[_i], col=(40, 40, 42), glow=AMB)
button("fire_test", *G(0, 24), "FIRE TEST: hold it, all three FIRE lights must come on", 40, 14, "FIRE TEST", None, col=KEY)
for _i, (_id, _s, _g) in enumerate((("ENG1_OUT", "ENG 1\nOUT", RED_), ("ENG2_OUT", "ENG 2\nOUT", RED_), ("ROTOR", "ROTOR\nRPM", RED_), ("XMSN", "XMSN", RED_),
                                    ("HYD1", "HYD 1", AMB), ("HYD2", "HYD 2", AMB), ("GEN1", "GEN 1", AMB), ("GEN2", "GEN 2", AMB))):
    lamp(_id, *G(-156 + (_i % 3) * 32, -38 + (_i // 3) * 25), 28, 18, _s, _g, _s.replace("\n", " "), 4)
for _i, (_id, _s, _g) in enumerate((("FUELLOW", "FUEL\nLOW", RED_), ("SCAS", "SCAS\nOFF", AMB), ("BRAKE", "ROTOR\nBRAKE", AMB), ("APUON", "APU\nON", GRN), ("MCFAIL", "MC\nFAIL", AMB), ("DOORS", "DOORS", AMB),
                                    ("ARMED", "ARMED", AMB), ("MISSILE", "MISSILE", RED_))):
    lamp(_id, *G(92 + (_i % 3) * 32, -38 + (_i // 3) * 25), 28, 18, _s, _g, _s.replace("\n", " "), 4)
button("c_mc", *G(-92, 12), "MASTER CAUTION: press to answer it", 28, 18, "MASTER\nCAUTION", "MC", col=(40, 40, 42), glow=AMB)
button("p_mc", *G(156, 12), "MASTER CAUTION: press to answer it", 28, 18, "MASTER\nCAUTION", "MC2", col=(40, 40, 42), glow=AMB)
text(*G(-124, 48), "WARNINGS", 3); text(*G(124, 48), "STATUS", 3); text(*G(0, 48), "FIRE DETECT / EXTINGUISH", 3)

# the two small displays under it: engines, fuel and the standby flight readings
for _k, (_id, _x) in enumerate((("d1", -68), ("d2", 68))):
    G = inst(_id, _x, 34, 130, 122, ("Copilot's", "Pilot's")[_k] + " small display")
    _a, _b = 684, _k * 256
    screen(_id + "_scr", *G(0, -4), 96, 96, ("Copilot's", "Pilot's")[_k] + " small display: engines and fuel, or standby flight readings", (_a / SHEET[0], _b / SHEET[1], (_a + 252) / SHEET[0], (_b + 252) / SHEET[1]))
    button(_id + "_page", *G(-22, 53), "Small display: ENGINES or STANDBY flight readings", 14, 8, "|", None, col=KEY)
    button(_id + "_dim", *G(22, 53), "Small display: brightness", 14, 8, "|", None, col=KEY)
    cur()["dead"] = [G(_s * 57, -34 + _i * 20) for _s in (-1, 1) for _i in range(4)]

G = inst("strip", 0, 126, 330, 46, "Armament")
toggle("arm", *G(-92, 2), "MASTER ARM: guns and rockets", ["ARM", "SAFE"], 1, tip="white", size=3.2, gap=15); text(*G(-126, 2), "MASTER\nARM", 3.4)
toggle("cm", *G(-22, 2), "COUNTERMEASURES: off, by hand, or by themselves when a missile comes", ["AUTO", "MAN", "OFF"], 2, tip="white", size=3.0, gap=15); text(*G(-48, 2), "ALE-47", 3.2)
button("flare", *G(26, 1), "FLARES: puts out a pair by hand", 24, 16, "FLARE", None, col=(120, 34, 28)); 
rotary("salvo", *G(84, 3), "ROCKETS: how many pairs for one press", ["1", "2", "4"], 0, -45, 45, 9, "black", size=3); text(*G(84, -18), "ROCKET PAIRS", 2.8)
toggle("lt_ldg", *G(140, 2), "LANDING LIGHT", ["ON", "OFF"], 1, size=3, gap=15); text(*G(118, 2), "LDG\nLT", 3)

# round air outlets at both ends
cur_vents = [on_panel(s * 712, -60) for s in (-1, 1)]

# --- the slope from the panel down to the console: two keyboards -------------------------------------------------------
S0, S1 = on_panel(0, 156), D(1.402, 1.118)
SW = 340
SLOPE = math.hypot(S0[1] - S1[1], S0[2] - S1[2]) * 1000
_t = math.atan2(S0[2] - S1[2], S0[1] - S1[1])


def slope(id, u, v, w, h, name, light="KEYS", lift=.005, **kw):
    f = v / SLOPE
    at = (u / 1000, S0[1] + (S1[1] - S0[1]) * f - lift * math.sin(_t), S0[2] + (S1[2] - S0[2]) * f + lift * math.cos(_t))
    return panel(id, w, h, at, math.degrees(_t), name=name, light=light, thick=lift * 1000, base=BASE, **kw)


NUM = ("1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "ENT", "BASE", "<", ">")
ABC = tuple("ABCDEFGHIJKLMNOPQRSTUVWXYZ") + ("-", "/", "SP", "DEL")
KW = 163
for _sd, _u, _who in (("j", -166, "Copilot's"), ("k", 3, "Pilot's")):
    slope("keys_" + _sd, _u, 52, KW, 112, _who + " keyboard")
    for _i, _s in enumerate(NUM):
        _q = {"<": "prev", ">": "next"}.get(_s, _s.lower())
        button(f"{_sd}_{_q}", 12 + (_i % 3) * 16.6, 14 + (_i // 3) * 21, f"Keyboard {_s}: " + {"CLR": "wipes the entry", "ENT": "steers to what you typed (a 6 figure grid or a name)", "BASE": "steers to the base", "<": "the landing zone before", ">": "the next landing zone"}.get(_s, "types it"), 13.5, 15, _s, None, col=KEY)
    for _i, _s in enumerate(ABC):
        _q = {"-": "minus", "/": "slash"}.get(_s, _s.lower())
        button(f"{_sd}_{_q}", 65.5 + (_i % 6) * 17, 14 + (_i // 6) * 21, f"Keyboard {_s}", 13.5, 15, _s, None, col=KEY)

# --- CONSOLE ---------------------------------------------------------------------------------------------------------
C0, C1 = D(1.410, 1.116), D(2.110, 1.080)
RUN = math.hypot(C0[1] - C1[1], C0[2] - C1[2]) * 1000
CW = 330


def con(id, u, v, w, h, name="", light="CONSOLE", lift=.004, base=BASE, **kw):
    """A box in the console: u from its left edge, v back from its front end, millimetres."""
    q = lambda d: tuple(a + (b - a) * d / RUN for a, b in zip(C0, C1))      # noqa: E731
    pl = plane(q(v), q(v + h))
    t = math.radians(pl["tilt"])
    return panel(id, w, h, ((u - CW / 2) / 1000, pl["at"][1] - lift * math.sin(t), pl["at"][2] + lift * math.cos(t)), pl["tilt"], name=name, light=light, base=base, thick=lift * 1000, **kw)


def paddle(id, u, v, name, pos, col):
    """A big flat switch between the walls of its guard; pos: away from you when it stands at the second."""
    item("lever", id, u, v, name, look="paddle", pos=pos, start=0, swing=(24, -24), col=col)


def tog(id, u, v, name, pos, start, lab, size=2.6, gap=11, **kw):
    """A toggle with its title well clear of the settings' names."""
    toggle(id, u, v, name, pos, start, size=size, gap=gap, **kw)
    text(u, v - gap - size * SCALE[0] * 1.5, lab, size * 1.1)


SCALE[0] = 1.25
con("c_elec", 0, 2, 330, 72, "Electrical power")
bracket(12, 206, 9, 3, "ELECTRICAL", 2.8)
for _i, (_id, _s, _n) in enumerate((("batt", "BATT", "BATTERY"), ("gen_apu", "APU GEN", "APU GENERATOR"), ("gen1", "GEN 1", "GENERATOR 1"), ("gen2", "GEN 2", "GENERATOR 2"), ("ext_pwr", "EXT", "EXTERNAL POWER, at the base only"))):
    tog(_id, 22 + _i * 43, 46, _n, ["ON", "OFF"], 1, _s, size=2.6)
bracket(218, 324, 9, 3, "LIGHTS", 2.8)
for _i, (_id, _s, _n) in enumerate((("lt_panel", "PNL", "Instrument panel lights"), ("lt_cons", "CNSL", "Console, keyboard and overhead lights"), ("lt_disp", "DISP", "Brightness of all displays"))):
    knob(_id, 235 + _i * 37, 41, _n, .9 if _id == "lt_disp" else 0, 8, "black", _s, None)

con("c_left", 0, 76, 158, 196, "Mission computers, jettison, air")
text(38, 14, "MISSION\nCOMPUTER", 2.8)
tog("mc1", 86, 24, "MISSION COMPUTER 1", ["ON", "OFF"], 1, "MC 1", size=2.5); tog("mc2", 128, 24, "MISSION COMPUTER 2", ["ON", "OFF"], 1, "MC 2", size=2.5)
line((3, 46), (155, 46), w=.35)
bracket(10, 148, 53, 3, "STORES JETTISON", 2.6)
paddle("jett", 79, 86, "EMERGENCY JETTISON: drops the rocket pods. Lift the guard first", ["OFF", "JETT"], "Yellow")
tog("jett_sel", 24, 84, "JETTISON: which pods", ["L", "BOTH", "R"], 1, "SELECT", size=2.6)
button("jett_test", 134, 74, "JETTISON test", 13, 13, "TST", "JTEST", latch=False, col=KEY, glow=GRN); toggle("pitot", 134, 104, "PITOT HEAT", ["ON", "OFF"], 1, size=2.4, gap=8); text(118, 104, "PITOT", 2.4)
line((3, 124), (155, 124), w=.35)
bracket(10, 148, 130, 3, "CABIN AIR", 2.6)
rotary("ecs", 55, 163, "AIR CONDITIONING", ["OFF", "FAN", "AUTO", "COOL"], 0, -90, 50, 12, "black", size=2.4); rotary("ecs_t", 110, 163, "CABIN TEMPERATURE", ["COLD", "", "", "HOT"], 1, -90, 50, 12, "black", size=2.4)
tog("defog", 16, 163, "WINDSCREEN DEFOG", ["ON", "OFF"], 1, "DEFOG", size=2.3); tog("bleed", 145, 163, "BLEED AIR for the cabin", ["ON", "OFF"], 1, "BLEED", size=2.3)
text(55, 187, "MODE", 2.4); text(110, 187, "TEMP", 2.4)

con("c_mid", 160, 76, 62, 196, "APU, starter and fuel")
rotary("apu", 31, 26, "APU: START, then it runs by itself", ["OFF", "RUN", "START"], 0, -50, 50, 8, "pointer", size=2.5); text(31, 6, "APU", 3)
toggle("eng_start", 31, 66, "ENGINE START: starter 1 or starter 2; it lets go by itself", ["1", "", "2"], 1, side=True, spring=(0, 2), size=3.4); text(31, 53, "ENG START", 2.7)
line((3, 80), (59, 80), w=.35)
paddle("fuel1", 31, 108, "ENGINE 1 FUEL valve, under its guard", ["OFF", "ON"], "KnobGrey"); text(31, 85, "FUEL 1", 2.8); text(9, 108, "O\nN", 2.4)
paddle("fuel2", 31, 164, "ENGINE 2 FUEL valve, under its guard", ["OFF", "ON"], "KnobGrey"); text(31, 141, "FUEL 2", 2.8); text(9, 164, "O\nN", 2.4)

con("c_right", 224, 76, 106, 196, "Flight controls and systems")
GRID = (("PITCH", "scas_p", "SCAS PITCH: steadies the nose up and down", GRN), ("ROLL", "scas_r", "SCAS ROLL: steadies the banking", GRN), ("YAW", "scas_y", "SCAS YAW: steadies the nose left and right", GRN),
        ("FORCE\nTRIM", "trim", "FORCE TRIM: holds the stick where you leave it", GRN), ("ALT\nHOLD", "alt_hold", "ALTITUDE cue on the flight page", GRN), ("HDG\nHOLD", "hdg_hold", "HEADING cue on the flight page", GRN),
        ("ENG 1\nA-ICE", "aice1", "ENGINE 1 ANTI-ICE", GRN), ("ENG 2\nA-ICE", "aice2", "ENGINE 2 ANTI-ICE", GRN), ("HYD\nTEST", "hyd_test", "HYDRAULICS test: both HYD lights must come on", AMB),
        ("ANTI\nCOLL", "lt_anti", "ANTI-COLLISION light", GRN), ("POS\nLT", "lt_pos", "POSITION lights", GRN), ("FORM\nLT", "lt_form", "FORMATION lights", GRN),
        ("RWR", "rwr", "APR-39 RADAR WARNING receiver", GRN), ("MWS", "mws", "AAR-47 MISSILE WARNING", GRN), ("HORN\nOFF", "horn", "Silences the LOW ROTOR horn", AMB))
text(53, 8, "SCAS / SYSTEMS", 2.8)
for _i, (_s, _id, _n, _g) in enumerate(GRID):
    button(_id, 20 + (_i % 3) * 33, 28 + (_i // 3) * 34, _n, 27, 22, _s, "L_" + _id, latch=_id != "hyd_test", col=(44, 45, 47), glow=_g)

con("c_vol", 0, 274, 330, 54, "Intercom and warning tone")
knob("vol_ics", 108, 28, "INTERCOM volume", .6, 11, "black", "ICS", None); knob("vol_rwr", 160, 28, "THREAT TONE volume", .7, 11, "black", "THREAT", None)
toggle("vox", 34, 30, "INTERCOM: always open, or by voice", ["HOT", "VOX"], 1, size=2.5, gap=8.5); text(62, 30, "MIC", 2.8)
rotary("com_sel", 262, 32, "RADIO you talk on", ["1", "2", "3", "ICS"], 0, -68, 45, 9, "pointer", size=2.6); text(216, 30, "TRANSMIT", 2.8)

con("c_aft", 0, 330, 330, 92, "Identification, locator, data")
paddle("zero", 58, 46, "ZEROIZE: wipes the steering points and codes", ["OFF", "ZERO"], "Red"); text(58, 10, "ZEROIZE", 3)
paddle("elt", 148, 46, "EMERGENCY LOCATOR: by itself in a crash, or switched on", ["AUTO", "ON"], "KnobGrey"); text(148, 10, "ELT", 3); text(122, 32, "ON", 2.6); text(122, 60, "AUTO", 2.6)
text(256, 9, "MISSION DATA", 2.8); item("pull", "card", 256, 50, "DATA CARTRIDGE: holds the landing zones the computers steer to", look="cartridge", pos=["IN", "OUT"], start=0, travel=.022); lamp("CARD", 312, 24, 10, 10, "RDY", GRN, "Data cartridge ready", 2.6)

BRK = "MC 1|MC 2|MFD 1|MFD 2|MFD 3|MFD 4|START 1|START 2/FIRE 1|FIRE 2|APU CONT|FUEL 1|FUEL 2|SCAS|HYD 1|HYD 2/GUN|ROCKET|JETT|ALE-47|APR-39|AAR-47|COMM 1|COMM 2/ICS|ELT|PITOT|ANTI ICE|WIPER|LTS|ECS|XPDR"
con("c_cb", 0, 424, 330, 112, "Circuit breakers")
for _r, _row in enumerate(BRK.split("/")):
    line((6, 4 + _r * 28), (324, 4 + _r * 28), w=.3)
    for _c, _s in enumerate(_row.split("|")):
        item("breaker", "cb_" + _s.lower().replace(" ", "").replace("-", ""), 24 + _c * 40, 15 + _r * 28, _s + " circuit breaker", start=1, pos=["OUT", "IN"], amps="5"); text(24 + _c * 40, 26 + _r * 28, _s, 2.4)

# --- OVERHEAD: not seen in any picture ------------------------------------------------------------------------------------
OW, OL = 380, 400
SCALE[0] = 1.7
FRONT, AFT = D(1.62, 2.235), D(2.02, 2.235)


def over(id, u, v, w, h, name="", light="OVERHEAD", lift=.004, **kw):
    f = v / OL
    at = ((u - OW / 2) / 1000, AFT[1] + (FRONT[1] - AFT[1]) * f, AFT[2] + (FRONT[2] - AFT[2]) * f - lift)
    return panel(id, w, h, at, math.degrees(math.atan2(AFT[2] - FRONT[2], AFT[1] - FRONT[1])), name=name, light=light, thick=lift * 1000, res=2.3, base=BASE, **kw)


over("ov_brake", 4, 4, 372, 118, "Rotor brake")
item("lever", "rbrake", 60, 60, "ROTOR BRAKE", look="brake", pos=["OFF", "ON"], start=1, swing=(-52, 30)); text(150, 34, "ROTOR BRAKE", 4); text(150, 58, "PULLED DOWN: ON", 2.6)
lamp("OV_BRAKE", 240, 34, 20, 12, "ON", AMB, "Rotor brake is on", 4)
tog("dome", 316, 64, "DOME LIGHT: white, off or green", ["WHITE", "OFF", "GREEN"], 1, "DOME", size=2.6, gap=15)
over("ov_lt", 4, 126, 372, 130, "Outside lights")
bracket(14, 358, 14, 4, "EXTERIOR LIGHTS", 3)
tog("lt_land_ir", 60, 70, "LANDING LIGHT: white or infrared", ["WHITE", "IR"], 0, "LDG", size=2.6, gap=15); tog("lt_pos_br", 140, 70, "POSITION LIGHTS: bright, dim or infrared", ["BRT", "DIM", "IR"], 0, "POS", size=2.6, gap=15)
tog("lt_anti_m", 220, 70, "ANTI-COLLISION: day (white), night (red) or infrared", ["DAY", "NGT", "IR"], 1, "A-COLL", size=2.6, gap=15); knob("lt_form_br", 310, 66, "FORMATION LIGHTS brightness", .5, 10, "black", "FORM", None)
over("ov_misc", 4, 260, 372, 136, "Wipers and map lights")
rotary("wiper", 80, 78, "WINDSCREEN WIPERS", ["PARK", "OFF", "LOW", "HIGH"], 1, -100, 55, 13, "black", size=2.6, rl=22); text(80, 36, "WIPER", 2.9)
knob("lt_flood", 180, 70, "FLOOD LIGHT over panel and console", 0, 10, "black", "FLOOD"); tog("det", 250, 70, "CHIP DETECTOR burn-off", ["BURN", "OFF"], 1, "CHIP", size=2.6, gap=15, spring=(0,)); tog("horn_vol", 316, 70, "WARNING VOICE", ["ON", "OFF"], 0, "VOICE", size=2.6, gap=15)
SCALE[0] = 1.0

# --- the pilot's collective -----------------------------------------------------------------------------------------------------
LEVER = Collective((.20, 2.5606, 1.1775), (.20, 2.8806, 1.2675))
HW, HH = 84, 92
SCALE[0] = 1.15
panel("coll", HW, HH, LEVER.on(-.038, .186, .034), LEVER.tilt, light="GRIP", thick=4, base=(48, 48, 50), rides="collective")
text(20, 6, "SRCH LT", 2.4); toggle("srch_sw", 20, 24, "SEARCHLIGHT", ["ON", "OFF"], 1, size=2.4)
text(62, 6, "IDLE STOP", 2.4); button("idle_rel", 62, 22, "IDLE STOP: press it to turn a throttle back past idle", 12, 12, None, None, "round", (180, 30, 24))
line((4, 42), (80, 42)); text(42, 47, "THROTTLES", 2.4); text(19, 60, "ENG 1\n(NEAR)", 2.2); text(64, 60, "ENG 2\n(FAR)", 2.2)
AXIS = (38, -34)
item("lever", "thr2", 0, 0, "THROTTLE 2: the front twist grip", look="sleeve", pos=["OFF", "IDLE", "FULL"], start=0, swing=(-70, 0, 75), span=(-182, -106), axis=AXIS, r=19)
item("lever", "thr1", 0, 0, "THROTTLE 1: the rear twist grip", look="sleeve", pos=["OFF", "IDLE", "FULL"], start=0, swing=(-70, 0, 75), span=(-264, -186), axis=AXIS, r=21)

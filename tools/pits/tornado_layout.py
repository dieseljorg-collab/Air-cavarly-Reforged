"""Every panel, switch, knob, lamp and dial of the Tornado GR.1's front cockpit (game id tornado), as data (see sheet.py).

A strike aircraft of RAF Germany in 1988: moving map and E-scope, no later screens. The arrangement was measured off the
foldout "Front cockpit (strike and trainer)" of the aircraft's own handbook, one point of it 1.3 mm; what the switches do
follows that handbook. Colours follow photographs of real cockpits. Guesses: how the side panels are angled, the small
print of the IFF and radio sets, the British lettering where the foldout shows the Italian aircraft.
"""
import math
import numpy as np
import sheet
from sheet import *  # noqa: F401,F403
from sheet import AMB, GRN, RED_, cur, text

sheet.SCALE[0] = 1.12
LIGHTS = ["", "INST", "PANEL", "CONSOLE"]
YEL, G_ARC, R_ARC = (226, 184, 44), (70, 165, 84), (206, 44, 34)
GREY, BLK, CONS, CASE = (113, 122, 129), (28, 29, 30), (99, 107, 113), (20, 21, 22)
WHT = (1, .95, .80)
ON = ["ON", "OFF"]
SHEET = (640, 480)                       # the displays: the moving map, the E-scope, the threat scope, the radio's window
KEY = dict(col=(44, 45, 47))
X0, GROUND = 9.4, 1.98


def D(x, y, s=0.0):
    """The drawing frame of tools/jets/tornado.py: x aft from the nose, y up from its axis, s to starboard."""
    return (s, X0 - x, y + GROUND)


def reg(x, y, w, h):
    return (x / SHEET[0], y / SHEET[1], (x + w) / SHEET[0], (y + h) / SHEET[1])


class Face:
    """A plane in the cockpit. o: its upper left corner, r to its right, u up it. k: millimetres in one point of the picture
    it was measured in, x0 y0: the point that lies at o."""

    def __init__(self, o, r, u, k=1.0, x0=0.0, y0=0.0):
        self.o, self.r, self.u = (np.array(q, float) for q in (o, r, u))
        self.n = np.cross(self.r, self.u); self.k, self.x0, self.y0 = k, x0, y0

    def at(self, u, v, lift=0.0):
        """Millimetres along it, metres out of it, to a place in the aircraft."""
        return self.o + self.r * u / 1000 - self.u * v / 1000 + self.n * lift

    def mm(self, x, y):
        return (x - self.x0) * self.k, (y - self.y0) * self.k

    def pose(self):
        n = self.n
        tilt = math.acos(max(-1, min(1, n[2])))
        a = math.atan2(n[0], -n[1]) if tilt > 1e-4 else 0.0
        r = np.array((math.cos(a), math.sin(a), 0))                      # where its right would point without the spin
        return dict(tilt=math.degrees(tilt), turn=math.degrees(a), spin=math.degrees(math.atan2(np.dot(self.r, np.cross(n, r)), np.dot(self.r, r))))


def leaning(o, turn, lean, k, x0=0.0, y0=0.0, roll=0.0):
    """turn: degrees its right edge swings forward; lean: it leans back; roll: its right edge is lifted."""
    t, q, a = (math.radians(v) for v in (turn, lean, roll))
    r, n0, z = np.array((math.cos(t), math.sin(t), 0)), np.array((math.sin(t), -math.cos(t), 0)), np.array((0, 0, 1.0))
    u = math.cos(q) * z - math.sin(q) * n0
    return Face(o, r * math.cos(a) + u * math.sin(a), u * math.cos(a) - r * math.sin(a), k, x0, y0)


# crops of the foldout: C1 and C2 lie on the main panel, C3 and C4 are the consoles
LEAN = 14
_o = np.array(D(3.7907, .9177, 0))
C1 = leaning(_o, 0, LEAN, .4299, 855.8, 452.9)
C2 = leaning(_o, 0, LEAN, .64484, 986.6, -402.1)
LQ = leaning(np.array(D(3.875, .660, -.302)) - np.array((math.cos(math.radians(32)), math.sin(math.radians(32)), 0)) * .3321, 32, 26, .64484, 8, 35)
RQ = leaning(D(3.875, .660, .302), -32, 26, .64484, 1452, 35)
LL = leaning(np.array(D(3.850, .842, -.336)) - np.array((math.cos(math.radians(50)), math.sin(math.radians(50)), 0)) * .112, 50, 8, 1.0)
RL = leaning(D(3.850, .842, .336), -50, 8, 1.0)
STRIP, SLOPE = 288, 24
LS = leaning(D(3.892, .848, -.342), 14, 10, 1.0, 0, 0, SLOPE)
RS = Face(np.array(LS.at(STRIP, 0)) * (-1, 1, 1), LS.r * (1, -1, -1), LS.u * (-1, 1, 1))
CX, CY, INNER, OUTER, CEND = 4.075, .420, .210, .502, 5.02
LC = Face(D(CX, CY, -OUTER), (1, 0, 0), (0, 1, 0), .3968, 285, 62)
RC = Face(D(CX, CY, INNER), (1, 0, 0), (0, 1, 0), .4250, 28, 60)
W = math.radians(50)
RW = Face(D(CX, CY + .004, OUTER + .004), (math.cos(W), 0, math.sin(W)), (0, 1, 0), .4250, 738, 60)
LW = Face(np.array(D(CX, CY + .004, -OUTER - .004)) - np.array((math.cos(W), 0, -math.sin(W))) * .080, (math.cos(W), 0, -math.sin(W)), (0, 1, 0), .3968, 180, 62)

_f, _c = None, (0, 0)


def bd(face, id, x0, y0, x1, y1, name="", lift=.004, base=GREY, light="INST", shape=None, thick=None, **kw):
    """A panel between two points of the picture its plane was measured in."""
    global _f, _c
    _f, _c = face, (x0, y0)
    u, v = face.mm(x0, y0)
    k = face.k
    p = panel(id, (x1 - x0) * k, (y1 - y0) * k, tuple(face.at(u, v, lift)), name=name, base=base, light=light, thick=thick or min(lift * 1000, 26),
              shape=[((x - x0) * k, (y - y0) * k) for x, y in shape] if shape else None, **kw)
    p.update(face.pose())
    return p


def at(x, y):
    return (x - _c[0]) * _f.k, (y - _c[1]) * _f.k


def fill(x0, y0, x1, y1, col=CASE):
    """A painted field between two points of the picture: the black case of an instrument in the grey panel."""
    (a, b), (c, d) = at(x0, y0), at(x1, y1)
    cur().setdefault("fills", []).append(((a + c) / 2, (b + d) / 2, c - a, d - b, col))


def T(x, y, s, size=2.3, **kw):
    text(*at(x, y), s, size, **kw)


def hatch(x0, y0, x1, y1):
    (a, b), (c, d) = at(x0, y0), at(x1, y1)
    cur()["stripes"].append(((a + c) / 2, (b + d) / 2, c - a, d - b))


# --- MAIN PANEL, port half ----------------------------------------------------------------------------------------------
bd(C1, "p_left", 62, 742, 656, 1306, "Flight instruments", lift=.005)
for a in ((72, 786, 206, 928), (214, 760, 368, 914), (72, 946, 206, 1086), (218, 918, 402, 1102), (218, 1114, 402, 1300), (408, 796, 652, 1042), (408, 1048, 652, 1300)):
    fill(*a)
_x, _y = 139, 857
for _k, (_a, _n) in enumerate(((180, "NOSE"), (-120, "LEFT"), (120, "RIGHT"))):
    _q = math.radians(_a)
    lamp("G_" + _n, *at(_x + 42 * math.sin(_q), _y - 42 * math.cos(_q)), 6.4, 6.4, "", GRN, f"{_n} wheel: green, down and locked", 3)
for _k, (_a, _n) in enumerate(((0, "NOSE"), (-60, "LEFT"), (60, "RIGHT"))):
    _q = math.radians(_a)
    lamp("GR_" + _n, *at(_x + 42 * math.sin(_q), _y - 42 * math.cos(_q)), 6.4, 6.4, "", RED_, f"{_n} wheel: red, between up and down", 3)
line(at(118, 864), at(160, 850), w=1.1); line(at(139, 838), at(139, 876), w=.9); T(139, 908, "UNDERCARRIAGE", 1.6)
dial("radalt", *at(291, 838), 29, "RADAR ALTIMETER, feet: height over the ground up to 5,000", ((0, 0), (100, 60), (500, 140), (1000, 190), (5000, 320)), {0: "0", 100: "1", 500: "5", 1000: "10", 2000: "20", 5000: "50"}, 0, 0, ("RAD ALT", "FT x100"))
item("needle", "ra_bug", *at(291, 838), "Low height marker: under this height the warning light comes on", r=29, length=1, look="tick", cal=((0, 0), (100, 60), (500, 140), (1000, 190), (5000, 320)), drive="ra_bug", up=-1.2)
knob("ra_set", *at(237, 896), "RADAR ALTIMETER: sets the low height marker", .25, 5, "grey", None, None); button("ra_test", *at(346, 896), "RADAR ALTIMETER: press to test, 100 feet", 7, 7, None, None, "round", (190, 188, 178)); lamp("LHW", *at(350, 780), 8, 5, "LOW", RED_, "Lower than the marker on the radar altimeter", 2.4)
rotary("ra_pwr", *at(240, 782), "RADAR ALTIMETER: OFF or ON", ON[::-1], 0, -60, 100, 4.6, "black", hide=True); T(262, 772, "ON", 1.7)
dial("vsi", *at(139, 1016), 26, "VERTICAL SPEED, feet a minute x1000", ((-6, -270), (-4, -235), (-2, -170), (-1, -130), (0, -90), (1, -50), (2, -10), (4, 55), (6, 90)), {-6: "", -4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, .5, 1, ("FT/MIN", "x1000"))
dial("ias", *at(310, 1010), 36, "COMBINED SPEED INDICATOR, knots x100: works without power", ((80, 215), (100, 235), (200, 310), (300, 340), (400, 375), (500, 405), (600, 435), (700, 463), (800, 490), (850, 505)), {100: "1", 200: "2", 300: "3", 400: "4", 500: "5", 600: "6", 700: "7", 800: "8"}, 20, 100, ("KTS x100",), arcs=((800, 850, R_ARC),))
window("mach", *at(310, 1048), (2, 1, 0), "mach100", 4.2, 6.2); T(310, 1066, "MACH x100", 1.7); knob("ias_bug", *at(376, 1076), "SPEED marker", .3, 5, "grey", None, None)
item("needle", "ias_mark", *at(310, 1010), "Speed marker", r=36, length=1, look="tick", cal=((0, 180), (1, 510)), drive="ias_mark", up=-1.2)
dial("alt", *at(310, 1206), 35, "ALTIMETER, hundreds of feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, ("ALT",))
window("altn", *at(286, 1206), (4, 3, 2), "alt", 5.4, 8.4); T(338, 1208, "00", 5.4); window("baro", *at(322, 1246), (3, 2, 1, 0), "baro", 3.4, 5); T(362, 1246, "MB", 1.7)
item("flag", "alt_stby", *at(286, 1174), "STBY: the altimeter works on bare air pressure", w=13, h=5, legend="STBY", drive="alt_stby"); knob("baro_set", *at(241, 1278), "Altimeter setting, millibars", .5, 5.5, "grey", None, None)
toggle("alt_mode", *at(382, 1276), "ALTIMETER: turn to RESET for the corrected height, STBY for bare air pressure", ["RESET", "STBY"], 1, hide=True); T(352, 1290, "RESET", 1.7)
item("adi_ball", "adi", *at(530, 912), "ATTITUDE DIRECTOR INDICATOR", r=37, ratio=1.7, drive="")
item("flag", "att_flag", *at(596, 962), "Attitude: no power, or still aligning", w=15, h=6, legend="OFF", drive="att_flag")
item("needle", "adi_az", *at(530, 912), "Azimuth demand: fly towards it", r=30, length=.72, look="bar_v", cal=((0, 0), (1, 0)), slide=(1, 0), drive="steer", up=9.5, col="Yellow")
item("needle", "adi_pt", *at(530, 912), "Pitch demand: fly towards it", r=30, length=.72, look="bar_h", cal=((0, 0), (1, 0)), slide=(0, 1), drive="gs", up=9.0, col="Yellow")
item("needle", "turn", *at(530, 1022), "Rate of turn", r=14, length=.18, look="bar_v", cal=((-1, 0), (1, 0)), slide=(1, 0), drive="turn", up=1); item("needle", "slip", *at(530, 1016), "Slip ball", r=9, look="ball", cal=((0, 0), (1, 0)), slide=(1, 0), length=1, drive="slip")
knob("adi_set", *at(436, 1012), "ADI: moves the little aeroplane; pull to erect the gyro", .5, 6.5, "grey", None, None)
for _k, _x in enumerate((446, 476, 584, 614)): lamp("ADI_%d" % _k, *at(_x, 812), 10, 4, ("OM", "MM", "IM", "TF")[_k], (AMB, AMB, WHT, GRN)[_k], "Marker beacons; TF: terrain following leads" if _k < 3 else "Terrain following leads", 2.6)
item("hsi_card", "hsi", *at(530, 1178), "HORIZONTAL SITUATION INDICATOR: the card turns with the aircraft", r=37, plain=True)
item("needle", "hsi_bug", *at(530, 1178), "Heading marker", r=37, look="bug", length=1, cal=((0, 0), (360, 360)), drive="hsi_bug")
item("needle", "hsi_crs", *at(530, 1178), "Track pointer", r=34, look="course", length=1, cal=((0, 0), (360, 360)), drive="hsi_crs")
item("needle", "hsi_brg", *at(530, 1178), "Bearing to the steerpoint or the beacon", r=35, look="tick", length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("flag", "hsi_flag", *at(612, 1108), "Heading: no power, or still aligning", w=11, h=6, legend="AZ", drive="hsi_flag")
digits("hsi_nm", *at(476, 1074), (3, 2, 1, 0), "dme", 5, 7.4, RED_, "Distance to go, nautical miles x10"); T(476, 1096, "N MILES", 1.8); window("hsi_trk", *at(600, 1074), (2, 1, 0), "course", 4.6, 7)
knob("hsi_hdg", *at(438, 1276), "HEADING marker", 0, 7, "grey", None, None); knob("hsi_crsk", *at(622, 1276), "TRACK select", 0, 7, "grey", None, None); T(470, 1290, "HDG", 1.9); T(590, 1290, "TRK", 1.9)
lamp("NWS", *at(191, 768), 10.5, 11, "NWS\nLOW", GRN, "Nose wheel steering is on", 3); lamp("B_RISK", *at(386, 812), 10.5, 11, "B\nRISK", AMB, "B RISK: danger of ballooning over the hill in terrain following", 3); lamp("AP", *at(386, 884), 10.5, 11, "AP", GRN, "The autopilot flies", 4.4)

bd(C1, "dimmers", 156, 672, 366, 742, "Instrument lights", lift=.005, shape=[(156, 742), (156, 724), (300, 672), (366, 672), (366, 742)])
knob("lt_inst", *at(230, 716), "INSTRUMENT LIGHTS", 0, 6, "black", None, None); knob("lt_wams", *at(324, 712), "Lamps of the weapon panels: brightness", 1, 6, "black", None, None); T(278, 734, "INST   WAMS", 1.7)

# --- E-scope and radar repeater -----------------------------------------------------------------------------------------
bd(C1, "esrrd", 384, 516, 648, 786, "E-scope", lift=.016, base=BLK, shape=[(384, 610), (398, 596), (536, 518), (648, 516), (648, 786), (384, 786)])
screen("es_scr", *at(526, 662), 69, 69, "E-SCOPE: the ground ahead as the terrain following radar sees it, or a copy of the navigator's radar picture", reg(0, 320, 160, 160), round=True)
rotary("es_mode", *at(612, 746), "E-SCOPE: OFF, TEST, RPTR (the navigator's radar), ES (terrain), CR (cross country)", ["OFF", "TEST", "RPTR", "ES", "CR"], 0, -150, 40, 5.4, "black", size=1.5, rl=8.4)
rotary("es_tfr", *at(434, 746), "E-SCOPE: which half of the terrain radar it shows", ["NCTR", "A", "B"], 1, -60, 50, 4.8, "black", size=1.5, rl=8)
knob("es_brt", *at(410, 654), "E-SCOPE: brightness", .8, 4.8, "black", None, None); knob("es_gain", *at(416, 706), "E-SCOPE: VIDEO GAIN", .5, 4.8, "black", None, None); knob("es_per", *at(568, 553), "E-SCOPE: PERSISTENCE of the picture", .5, 4.8, "black", None, None)
T(526, 566, "PERSIST", 1.8); T(440, 654, "BRT", 1.6); T(412, 680, "VIDEO GAIN", 1.6)

# --- head-up display's controls: a black box that stands well out of the panel ------------------------------------------
bd(C1, "hudp", 668, 478, 1054, 682, "Head-up display controls", lift=.050, base=BLK)
rotary("hud_mode", *at(720, 532), "HUD: OFF, DIR (straight from the sensors), AUTO (what the weapon needs), NAV, two tests", ["OFF", "DIR", "AUTO", "NAV", "T2", "T1"], 0, -135, 54, 9.5, "bar", size=2.0, rl=13.5); T(716, 496, "MODE", 2.0)
for _id, _x, _a, _b, _n, _s in (("hud_vv", 782, "V-V", "LOCKED", "HUD: the aircraft symbol shows the flight path, or stays LOCKED in the middle", 0), ("hud_mach", 822, "KCAS", "MACH", "HUD: speed in knots or as Mach number", 0), ("hud_radio", 862, "RADIO", "BARO", "HUD: height from the radar altimeter (RADIO) or the altimeter (BARO)", 1), ("hud_true", 902, "MAG", "TRUE", "HUD: heading, magnetic or true", 1)):
    toggle(_id, *at(_x, 528), _n, [_a, _b], _s, size=1.8, gap=11.5)
knob("hud_brt", *at(962, 528), "HUD: brightness, OFF at the left stop", .8, 10, "bar", None, None); T(962, 494, "BRT", 2.0); T(932, 516, "OFF", 1.8)
window("hud_mb", *at(727, 575), (3, 2, 1, 0), "baro", 3.4, 5); T(700, 576, "MB", 1.8); knob("hud_set", *at(727, 611), "HUD: altimeter setting", .5, 5, "grey", None, None); T(727, 640, "SET", 1.9)
knob("hud_datum", *at(806, 577), "VERTICAL DATUM: lowers the picture while V-V is LOCKED", 0, 6, "black", None, None); T(806, 604, "VERT\nDATUM", 1.7); knob("hud_cont", *at(848, 577), "Raster contrast (not in this aircraft)", .5, 6, "black", None, None); T(850, 604, "DISPLAY\nCONT", 1.7)
rotary("hud_span", *at(900, 606), "WINGSPAN of the target, feet: sets the gun sight's ring", ["20", "40", "60", "80", "100"], 1, -110, 55, 7.5, "bar", size=1.8, rl=11); T(900, 645, "WINGSPAN", 1.9)
window("hud_mr", *at(980, 572), (2, 1, 0), "hud_mrad", 3.4, 5); T(952, 573, "MRAD", 1.6); knob("hud_dep", *at(980, 610), "DEPRESSION of the standby sight, milliradians", 0, 6.5, "grey", None, None); T(980, 638, "DEP", 1.9)
toggle("hud_sbs", *at(1026, 548), "STANDBY SIGHT: a fixed ring that needs no computer", ON, 1, size=1.8, gap=11); T(1026, 512, "SBS", 1.8)

# --- the moving map -------------------------------------------------------------------------------------------------------
bd(C1, "rpmdp", 668, 936, 1052, 1328, "Moving map", lift=.010, base=(52, 56, 59))
screen("rpmd", *at(859, 1132), 144, 144, "MOVING MAP: a film of the country under you, projected from behind; you are the ring in the middle", reg(0, 0, 320, 320), round=True)
for _a in range(0, 360, 5):
    _q = math.radians(_a); _r = lambda k: at(859 + k * math.sin(_q), 1132 - k * math.cos(_q))      # noqa: E731
    if abs(math.sin(_q)) * 188 < 190 and abs(math.cos(_q)) * 190 < 192: line(_r(177), _r(189 if _a % 10 == 0 else 183), w=.5)
for _a, _x, _y in ((30, 964, 960), (60, 1030, 1032), (120, 1030, 1232), (150, 958, 1310), (210, 762, 1306), (240, 686, 1236), (300, 684, 1062), (330, 752, 962)):
    T(_x, _y, str(_a), 2.5)
for _k, (_s, _n) in enumerate((("STB", "steady"), ("NTH", "north is up"), ("PL1", "first lamp is good"), ("PL2", "second lamp is good"))):
    lamp("MAP_" + _s, *at(685 + 25 * (_k % 2), 966 + 17 * (_k // 2)), 9.4, 5.6, _s, WHT, "Moving map: " + _n, 3)
toggle("map_pl", *at(692, 1024), "MOVING MAP: tests its lamps while you hold it", ["PL TEST", "OFF "], 1, spring=(0,), hide=True); T(700, 1046, "PL TEST", 1.5)
lamp("MAP_FAIL", *at(1022, 994), 11, 6, "FAIL", AMB, "Moving map: the film does not follow", 3.2)
knob("map_brt", *at(697, 1292), "MOVING MAP: brightness", .8, 7, "black", None, None); T(697, 1266, "ORT", 1.7)
rotary("map_mode", *at(757, 1306), "MOVING MAP: OFF, TEST, REPEAT, PRESENT POSITION, SLEW", ["OFF", "T", "R", "PP", "SL"], 0, -100, 40, 5.0, "black", size=1.5, rl=7.6)
rotary("map_scale", *at(1015, 1292), "MOVING MAP: SCALE, small, middle, large", ["S", "M", "L"], 1, -50, 50, 7, "black", size=1.8, rl=10); T(966, 1296, "SCALE", 1.7)

# --- under the map: course mode, weapon aiming lights, weapon panel, rapid take-off panel -------------------------------
bd(C1, "hsim", 598, 1336, 1112, 1428, "HSI mode, weapon aiming lights", lift=.006)
rotary("hsi_mode", *at(712, 1384), "HSI MODE: what its pointer leads to. NAV the steerpoint, TAC the base's beacon, DF a radio, APP the runway", ["NAV", "TAC", "DF", "APP1", "APP2"], 0, -90, 45, 7, "round", size=1.9, rl=11); T(640, 1410, "HSI\nMODE", 2.1)
button("hsi_test", *at(803, 1384), "HSI and ALTIMETER: test", 15, 15, "TEST", "HSI_TEST", glow=WHT, **KEY); T(803, 1352, "HSI+ALT", 1.8)
for _k, (_id, _s, _n) in enumerate((("RPR", "RPR", "the picture is repeated"), ("LOW", "LOW\nLOFT", "bombs are thrown from low level"), ("HIGH", "HIGH\nLOFT", "bombs are thrown high"), ("MSL", "MSL\nRDY", "a missile is ready"))):
    lamp("W_" + _id, *at(876 + 47 * _k, 1384), 15, 13, _s, GRN, "WAMS: " + _n, 3.6)
T(946, 1352, "WAMS", 2.2)

bd(C2, "wcp2", 884, 256, 1102, 372, "Weapon control panel 2", lift=.012, base=BLK, light="PANEL")
for _k, (_s, _x) in enumerate((("L", 924), ("R", 1060))):
    button("msl_" + _s.lower(), *at(_x, 291), "MISSILE ARM: SEL chosen, READY armed (this aircraft carries none today)", 15, 14, "SEL\nREADY", "MSL_" + _s, glow=GRN, **KEY)
    lamp("GUN_" + _s, *at(_x, 345), 15, 14, "READY\nFAIL", GRN, "GUN ARM: " + ("left" if _s == "L" else "right") + " cannon is ready", 3.6)
    T(_x, 270, "MSL ARM", 1.8); T(_x, 325, "GUN ARM", 1.8)
    _u = 958 if _s == "L" else 1026
    digits("ttg_" + _s.lower(), *at(_u, 290), (1, 0), "ttg_" + _s.lower(), 5, 7.6, GRN, "TTG: seconds until the bombs fall"); T(_u, 270, "TTG", 1.8)
    digits("rds_" + _s.lower(), *at(_u, 346), (2, 1, 0), "rds_" + _s.lower(), 4.2, 7.6, GRN, "ROUNDS left in this cannon"); T(_u, 366, "ROUNDS", 1.7)
button("w_cancel", *at(992, 288), "CANCEL: puts the bombs back to safe", 9, 9, None, None, "round", (190, 188, 178)); T(992, 268, "CANCEL", 1.8)
button("w_ag", *at(992, 317), "BOMB: chooses the bombs; the lamp shows that they are ready", 17, 11, "BOMB\nREADY", "BOMB_RDY", glow=GRN, **KEY)
button("gun_rate", *at(992, 347), "GUN RATE: slow, 1,000 shots a minute, or fast, 1,700", 14, 11, "SLOW", "GUN_SLOW", latch=True, glow=AMB, **KEY)

bd(C2, "rto", 894, 400, 1080, 606, "Rapid take-off panel", lift=.022, base=BLK, light="PANEL")
for _k, (_id, _w, _n, _p) in enumerate((("bat", "BATT\nMSTR", "BATTERY MASTER", ON), ("pump_f", "FUEL BOOST\nFRONT", "FUEL BOOST PUMP, front tanks", ON), ("pump_r", "PUMPS\nREAR", "FUEL BOOST PUMP, rear tanks", ON), ("pitot", "PITOT\nHEATERS", "PITOT HEATERS: keep ice out of the speed probe", ON), ("ws_heat", "W/SCREEN\nHEATERS", "WINDSCREEN HEATERS", ON), ("apu_bleed", "APU BLEED\nCLOSED", "APU BLEED: OPEN while the APU cools the fuel, CLOSED for flight", ["CLOSED", "OPEN"]),
                                     ("ign", "IGNITION", "IGNITION: spark for both engines", ON), ("t1", "T1 PROBES", "T1 PROBES: heat for the engines' temperature probes", ON), ("flt_inst", "FLT\nINST", "FLIGHT INSTRUMENTS: power", ON))):
    _px, _py = 930 + 54 * (_k % 3), 440 + 63 * (_k // 3)
    toggle(_id, *at(_px, _py), _n + ". FLIGHT is up", _p, 1, hide=True); T(_px, _py - 25, _w, 1.75)
T(902, 505, "R\nA\nP\nI\nD\n\nT\nA\nK\nE\n\nO\nF\nF", 1.9); T(1073, 505, "F\nL\nI\nG\nH\nT\n\n\nO\nF\nF", 1.8); T(1038, 524, "OPEN", 1.5)
bd(C2, "gangp", 884, 376, 1090, 396, "Gang bar", lift=.022, base=BLK, light="PANEL")
item("lever", "gang", *at(987, 386), "GANG BAR: push it, and all nine switches go up to FLIGHT at once", look="gang", pos=["DOWN", "UP"], start=1, swing=(70, 0), w=124, h=136)

# --- MAIN PANEL, starboard half ------------------------------------------------------------------------------------------
bd(C1, "p_right", 1060, 566, 1660, 1306, "Threats and engines", lift=.005, shape=[(1060, 566), (1240, 566), (1320, 598), (1660, 764), (1660, 1110), (1560, 1110), (1534, 1150), (1534, 1306), (1060, 1306)])
for a in ((1074, 902, 1204, 1030), (1212, 902, 1340, 1030), (1346, 902, 1478, 1030), (1074, 1038, 1204, 1160), (1212, 1038, 1340, 1160), (1346, 1038, 1478, 1296), (1074, 1168, 1204, 1296), (1212, 1168, 1340, 1296)):
    fill(*a)
for _e, _x in ((1, 1194), (2, 1276)):
    button("fire_e%d" % _e, *at(_x, 630), f"FIRE, {'left' if _e == 1 else 'right'} engine: lights when it burns. LP COCK shut first, then press it: the bottle empties into that engine", 11, 11, "F", "FIRE_%d" % _e, "square", glow=RED_, latch=True, **KEY)
T(1235, 602, "L  FIRE  R", 1.9)
for _e, _x, _q in ((1, 1139, 1), (2, 1276, 2)):
    _w = "LEFT" if _e == 1 else "RIGHT"
    dial("rpm%d" % _e, *at(_x, 966), 24, f"{_w} ENGINE, per cent of full speed (the switch right of here picks NH or NL)", ((0, -125), (110, 125)), {k: str(k // 10) for k in range(0, 101, 20)}, 5, 10, (), arcs=((103, 110, R_ARC),)); window("rpmw%d" % _e, *at(_x, 1000), (2, 1, 0), "rpm%d" % _e, 4.2, 6.2); T(_x, 940, "RPM %", 1.9)
    dial("ftit%d" % _e, *at(_x, 1098), 24, f"{_w} TURBINE BLADE TEMPERATURE, C x100", ((0, -125), (10, 125)), {k: str(k) for k in range(0, 11, 2)}, .5, 1, (), arcs=((9.4, 10, R_ARC),)); window("ftitw%d" % _e, *at(_x, 1132), (2, 1, 0), "ftitc%d" % _e, 4.2, 6.2); T(_x, 1072, "TBT", 2.0)
    dial("noz%d" % _e, *at(_x, 1230), 24, f"{_w} EXHAUST NOZZLE, how far open", ((0, -125), (100, 125)), {k: str(k // 10) for k in range(0, 101, 20)}, 5, 10, ("Aj", "x10"))
dial("ff", *at(1412, 966), 24, "FUEL FLOW of both engines, kilograms a minute", ((0, -150), (10, -110), (30, -30), (50, 50), (70, 130)), {k: str(k) for k in range(0, 71, 10)}, 2, 10, ("FUEL FLOW", "KG/MIN"), drive="ff1"); item("needle", "ff2", *at(1412, 966), "Fuel flow, right engine", r=24, length=.62, look="small", cal=((0, -150), (10, -110), (30, -30), (50, 50), (70, 130)), drive="ff2")
dial("fuel", *at(1412, 1100), 22, "FUEL of each tank group, kilograms x100", ((0, -120), (25, 120)), {k: str(k) for k in range(0, 26, 5)}, 1, 5, ("FUEL",), drive="fuel_f"); item("needle", "fuel_r", *at(1412, 1100), "Fuel, rear tanks", r=22, length=.62, look="small", cal=((0, -120), (25, 120)), drive="fuel_r")
window("fuel_t", *at(1412, 1138), (3, 2, 1, 0), "fuel_tot", 4.0, 5.8); T(1412, 1158, "TOTAL KG", 1.7)
for _k, (_id, _s) in enumerate((("cf", "C\nFUSE"), ("uf", "U\nFUSE"), ("wg", "WING"), ("uw", "U\nWING"))):
    button("fq_" + _id, *at(1392 + 45 * (_k % 2), 1210 + 42 * (_k // 2)), "FUEL QUANTITY: hold, the needles show the " + ("fuselage tanks" if _k == 0 else "tank under the fuselage" if _k == 1 else "wing tanks" if _k == 2 else "tanks under the wings"), 10.5, 10.5, _s, None, col=(196, 194, 184))
button("fq_test", *at(1462, 1172), "FUEL QUANTITY: TEST", 6, 6, None, None, "round", (190, 188, 178)); T(1430, 1174, "TEST", 1.6)
fill(1488, 892, 1650, 1032, (70, 76, 81))
toggle("nl_nh", *at(1514, 938), "RPM shows the low pressure spool (NL) or the high pressure spool (NH)", ["NL", "NH"], 1, size=2.0, gap=11)
for _k, _s in enumerate(("FRONT", "REAR")):
    item("flag", "oxy_" + _s.lower(), *at(1566 + 50 * _k, 936), f"OXYGEN flows to the {_s.lower()} seat: blinks as you breathe", w=11, h=11, legend="/ /", drive="oxy_flow"); cur()["boxes"].append((*at(1566 + 50 * _k, 936), 14, 14)); T(1566 + 50 * _k, 964, _s, 1.7)
T(1590, 906, "OXY", 2.0); T(1526, 1006, "L HYD", 2.0); T(1606, 1006, "R HYD", 2.0)
for _k, _x in enumerate((1524, 1604)):
    dial("hyd%d" % (_k + 1), *at(_x, 1056), 14.5, f"{'LEFT' if _k == 0 else 'RIGHT'} HYDRAULIC PRESSURE, bar x10: 280 is right", ((0, -140), (35, 140)), {0: "0", 10: "10", 20: "20", 35: "35"}, 2.5, 10, ("BAR",), arcs=((26, 30, G_ARC),))

bd(C1, "rwrp", 1176, 674, 1376, 878, "Radar warning", lift=.014, base=BLK)
screen("rwr_scr", *at(1276, 778), 58, 58, "RADAR WARNING: where the radars are, your nose is up", reg(160, 320, 160, 160), round=True)
for _id, _x, _y, _s, _n in (("rw_hdf", 1200, 722, "HDF", "marks only the strongest radar"), ("rw_day", 1350, 722, "DAY", "bright or dim picture"), ("rw_int", 1200, 834, "SCH", "looks for one kind of radar"), ("rw_test", 1350, 834, "TEST", "test picture")):
    button(_id, *at(_x, _y), "RADAR WARNING: " + _n, 7, 7, None, None, "round", (190, 188, 178), latch=_id != "rw_test"); T(_x, _y - 22, _s, 1.8)
bd(C1, "remote", 1392, 668, 1566, 768, "Radio's distant window", lift=.009, base=BLK, shape=[(1392, 668), (1412, 668), (1566, 746), (1566, 768), (1392, 768)])
digits("rf", *at(1456, 742), (5, 4, 3, 2, 1, 0), "uhf_khz", 3.6, 6.2, GRN, "V/UHF: the frequency in use"); knob("rf_brt", *at(1426, 706), "Radio window: brightness", .8, 5, "grey", None, None); lamp("TX", *at(1458, 716), 8, 5, "T/R", AMB, "The radio sends", 2.6)
bd(C1, "thrind", 1384, 776, 1612, 884, "Threat lights", lift=.009, base=BLK)
for _k in range(8):
    _s = ("SA-6", "SA-8", "SA-9", "SA-13", "ZSU", "AAA", "AI", "MSL")[_k]
    lamp("TH_%d" % (_k + 1), *at(1435 + 42 * (_k % 4), 806 + 44 * (_k // 4)), 16, 15, "%d\n%s" % (_k + 1, _s), RED_ if _k == 7 else AMB, "THREAT %d: " % (_k + 1) + ("a missile is on its way" if _k == 7 else "a fighter's radar" if _k == 6 else "radar guided guns" if _k in (4, 5) else _s + " missile's radar"), 4)

# --- ANTI-GLARE SHIELDS: the black edges over the panel, and the lobes at their ends ------------------------------------
bd(LS, "lshield", 0, 0, STRIP, 38, "Left shield", lift=.003, base=BLK, light="PANEL")
rotary("mass", 24, 20, "MASTER ARMAMENT SAFETY SWITCH: SAFE locks every weapon, STBY for the computers, LIVE lets them go", ["SAFE", "STBY", "LIVE"], 0, -60, 60, 10, "bar", size=2.2, rl=14); text(47, 33, "MASS", 2.2)
for _id, _u, _s, _n in (("w_too", 78, "TOO\nSEL", "TARGET OF OPPORTUNITY: chooses the bombs, their fall is worked out all the time"), ("w_gun", 104, "A/G GUN\nSEL", "GUNS: chooses the two cannons"), ("w_otf", 130, "OTF\nSEL", "ON TOP FIX: tells the computer that you fly over the steerpoint, it goes on to the next")):
    button(_id, _u, 19, _n, 21, 20, _s, _id.upper(), glow=GRN, **KEY)
button("mc", 200, 19, "ALARM: something on the warning panel. Press it, the horn stops", 30, 16, "ALARM", "ALARM", glow=RED_, **KEY)
toggle("late_arm", 246, 21, "LATE ARM (red cover): SAFE or LIVE. Last lock before a weapon goes", ["LIVE", "SAFE"], 1, tip="guard", size=1.9, gap=13)
bd(RS, "rshield", 0, 0, STRIP, 38, "Right shield", lift=.003, base=BLK, light="PANEL")
button("mc2", 62, 19, "ALARM: something on the warning panel. Press it, the horn stops", 30, 16, "ALARM", "ALARM2", glow=RED_, **KEY)
for _id, _u, _s, _c_, _n in (("MAN", 142, "M", RED_, "MANOEUVRE: too tight a turn for the terrain radar"), ("IFF4", 174, "IFF 4", AMB, "IFF MODE 4: nobody answers"), ("AZ", 205, "ILS", GRN, "APPROACH: on the beam of the runway"), ("RHT_1", 240, "REHEAT\nL", GRN, "REHEAT, left engine: it burns"), ("RHT_2", 268, "REHEAT\nR", GRN, "REHEAT, right engine: it burns")):
    lamp(_id, _u, 19, 17 if _id[0] != "M" else 11, 12, _s, _c_, _n, 4)

bd(LL, "llobe", 0, 0, 112, 168, "Hook, reverse thrust, fuel cocks", lift=.004, base=BLK, light="PANEL", shape=[(8, 34), (76, 0), (112, 0), (112, 44), (96, 92), (72, 150), (56, 168), (14, 168), (0, 146), (0, 50)])
hatch(58, 14, 98, 54)
button("hook", *at(78, 34), "ARRESTER HOOK: press, it falls for the wire; press again, it comes up", 19, 19, None, "HOOK", "round", (60, 110, 120), latch=True); T(44, 34, "HOOK", 2.3)
T(52, 62, "REVERSE THRUST", 2.0); lamp("REV_1", *at(20, 80), 13, 10, "REV", GRN, "The left engine's reverser is out", 3.6); lamp("REV_2", *at(84, 80), 13, 10, "REV", GRN, "The right engine's reverser is out", 3.6)
toggle("rev_or", *at(52, 82), "REVERSE THRUST: NORMAL, or OVERRIDE keeps the reversers in", ["O'RIDE", "NORM"], 1, size=1.9, gap=11.5)
lamp("LIFT_DUMP", *at(72, 108), 14, 10, "LIFT\nDUMP", GRN, "Lift dumpers: the spoilers stand up on the wing after landing", 3.6)
T(30, 104, "LP COCKS", 2.0)
for _e, _x in ((1, 18), (2, 42)):
    item("lever", "lp%d" % _e, *at(_x, 136), f"{'LEFT' if _e == 1 else 'RIGHT'} LP COCK (red cover): OPEN lets fuel to the engine, SHUT in a fire", look="cover", pos=["OPEN", "SHUT"], start=0, swing=(0, -118)); T(_x, 160, "LEFT" if _e == 1 else "RIGHT", 1.8)
T(30, 111, "OPEN", 1.7)
bd(RL, "rlobe", 0, 0, 112, 176, "Clock and standby compass", lift=.004, base=BLK, light="PANEL", shape=[(0, 0), (36, 0), (104, 34), (112, 50), (112, 160), (100, 176), (52, 176), (28, 118), (0, 60)])
dial("clk_m", *at(43, 50), 27, "CLOCK (your phone's time)", ((0, 0), (60, 360)), {5 * k: str(k or 12) for k in range(12)}, 1, 5, (), length=.84); item("needle", "clk_h", *at(43, 50), "Clock", r=27, length=.55, look="white", cal=((0, 0), (12, 360)), drive="clk_h", up=-1.3)
T(91, 48, "FLT\nREFUEL", 1.9); lamp("FR_RDY", *at(91, 66), 13, 10, "RDY", GRN, "Refuelling in the air: ready", 3.6); lamp("FR_FULL", *at(91, 86), 13, 10, "FULL", AMB, "Refuelling in the air: full", 3.6)
item("compass", "mag", *at(78, 136), "STANDBY COMPASS: works without power", r=21)

# beside the glass of the head-up display
_up = lambda x, y, s: leaning(D(x, y, s), 0, 6, 1.0)                     # noqa: E731
bd(_up(3.835, 1.112, -.178), "aoap", 0, 0, 29, 94, "Angle of attack", lift=.002, base=BLK, thick=34)
tape("aoa", 17, 47, 5, 78, ((0, 0), (30, 1)), ((0, 30, (1, .97, .86)),), "ANGLE OF ATTACK, units: about 14 to land", n=30)
for _k in range(0, 31, 5): line((10, 86 - 2.6 * _k), (13.5, 86 - 2.6 * _k)); text(6.4, 86 - 2.6 * _k, str(_k), 2.4)
line((21, 56), (27, 42), w=1.4)
bd(_up(3.835, 1.100, -.200), "lhwp", 0, 0, 20, 40, "Low height light", lift=.002, base=BLK, thick=22); lamp("LHW2", 10, 20, 12, 26, "LOW", RED_, "LOW HEIGHT: lower than the marker on the radar altimeter", 4)
bd(_up(3.835, 1.090, .148), "gmp", 0, 0, 60, 60, "Accelerometer", lift=.002, base=BLK, thick=34, shape=[(0, 0), (48, 0), (60, 12), (60, 60), (0, 60)])
dial("gmeter", 28, 31, 23, "ACCELERATION, g: 7.5 is the most", ((-4, -200), (0, -110), (8, 100)), {k: str(abs(k)) for k in range(-4, 9, 2)}, 1, 2, ("g",), arcs=((7.5, 8, R_ARC),)); button("g_reset", 52, 53, "ACCELEROMETER: resets its needles", 6, 6, None, None, "round", (190, 188, 178))

# --- LEFT QUARTER PANEL: gear, jettison, trims ---------------------------------------------------------------------------
bd(LQ, "lquart", 10, 36, 523, 454, "Landing gear", lift=.004, light="PANEL", shape=[(238, 88), (340, 44), (523, 38), (523, 454), (12, 322), (78, 212), (150, 226), (238, 190)])
fill(292, 78, 446, 184)
for _id, _x, _y, _r, _n, _c0, _l in (("flap_i", 338, 106, 13, "FLAPS: UP, manoeuvre, MID, DOWN", ((0, 90), (1, 180)), {0: "UP", .5: "MID", 1: "DN"}), ("slat_i", 400, 106, 13, "SLATS: in, or out with the flaps", ((0, -90), (1, -180)), {0: "IN", 1: "OUT"}), ("brk_i", 338, 156, 13, "AIR BRAKES on both sides of the fin", ((0, 180), (1, 100)), {0: "IN", 1: "OUT"}), ("wing_i", 400, 156, 13.5, "WING SWEEP, degrees: 25 forward to 67 right back", ((25, 95), (67, 185)), {25: "25", 45: "45", 67: "67"})):
    dial(_id, *at(_x, _y), _r, _n, _c0, _l, 0, 0, ())
T(369, 88, "FLAP   SLAT", 1.8); T(369, 178, "AIR/BR   WING", 1.8)
toggle("ldg_lts", *at(476, 84), "LIGHTS: LANDING, OFF or TAXI", ["LAND", "OFF", "TAXI"], 1, size=1.9, gap=11.5); T(446, 64, "LIGHTS", 1.9)
hatch(246, 208, 396, 280); T(320, 199, "SELECTIVE     JETTISON     EMERGENCY", 1.65)
button("sel_jett", *at(283, 244), "SELECTIVE JETTISON: lets the chosen store go (guarded)", 16, 17, "SEL", None, col=(30, 30, 31)); button("emer_jett", *at(356, 244), "EMERGENCY JETTISON: throws off tanks and bombs together. Hold it", 16, 17, "PULL", None, col=(200, 196, 180)); knob("jett_g", *at(320, 244), "JETTISON: pin", 0, 5, "grey", None, None)
item("flag", "krueger", *at(422, 230), "KRUEGER FLAPS: stripes while they move", w=12, h=11, legend="/ /", drive="krueger"); cur()["boxes"].append((*at(422, 230), 15, 14)); T(422, 206, "KRUEGER\nFLAPS", 1.7)
fill(464, 180, 516, 330, (46, 49, 52)); T(488, 158, "UNDERCARRIAGE", 1.7); T(512, 172, "UP", 2.3); T(510, 340, "DOWN", 2.3)
item("lever", "gear", *at(484, 256), "UNDERCARRIAGE lever: up or down. It stays down with weight on the wheels", look="gear_t", pos=["UP", "DN"], start=1, swing=(26, -26)); button("gear_or", *at(494, 188), "UNDERCARRIAGE: frees the lever's lock on the ground (kept from working here)", 6, 6, None, None, "round", (200, 60, 40))
button("brk_test", *at(482, 398), "BRAKES TEST: hold, the needles of the brake gauge must rise", 12, 12, None, None, "round", (70, 74, 78)); T(482, 370, "BRAKES\nTEST", 1.9)
rotary("apu_pwr", *at(284, 342), "APU POWER: where the APU gets its first current from", ["INT", "EXT DC", "EXT AC"], 0, 30, 45, 6.5, "bar", size=1.7, rl=10); T(276, 318, "APU POWER", 1.7)
fill(338, 290, 446, 398); _x, _y = 392, 344
for _id, _dx, _dy, _n, _r, _c0, _l in (("tr_roll", 0, -22, "ROLL TRIM", 12, ((-1, -60), (1, 60)), {-1: "L", 1: "R"}), ("tr_yaw", -26, 18, "YAW TRIM", 12, ((-1, -60), (1, 60)), {-1: "L", 1: "R"}), ("tr_pitch", 26, 18, "PITCH TRIM", 12, ((-1, 210), (1, 330)), {-1: "DN", 1: "UP"})):
    dial(_id, *at(_x + _dx, _y + _dy), _r, _n + ": stands right for take-off in the middle", _c0, _l, .25, 1, ())
T(392, 392, "TRIMS", 1.9)
item("pull", "emer_gear", *at(196, 222), "EMERGENCY UNDERCARRIAGE handle: pull, nitrogen blows the wheels down without hydraulics", look="hub", pos=["IN", "OUT"], start=0, travel=.045, ang=40)

# --- RIGHT QUARTER PANEL: hydraulics, emergency power, warnings, brakes ---------------------------------------------------
bd(RQ, "rquart", 1452, 36, 1965, 454, "Hydraulics and warnings", lift=.004, light="PANEL", shape=[(1452, 38), (1635, 44), (1737, 88), (1737, 190), (1825, 226), (1897, 212), (1963, 322), (1452, 454)])
hatch(1466, 44, 1540, 160); fill(1482, 58, 1526, 158, (24, 25, 26))
lamp("EPS_ON", *at(1510, 80), 11, 9, "ON", GRN, "EMERGENCY POWER SYSTEM: its battery drives a pump for the flying controls", 4); T(1488, 78, "E\nP\nS", 2.0)
toggle("eps", *at(1508, 128), "EMERGENCY POWER SYSTEM: AUTO starts it when both engines stop; ON; OFF on the ground", ["ON", "AUTO", "OFF"], 2, tip="white", size=1.9, gap=11.5, hide=True); T(1490, 110, "ON", 1.7); T(1492, 128, "AUTO", 1.6); T(1490, 148, "OFF", 1.7)
for _e, _x in ((1, 1577), (2, 1637)):
    toggle("hydsw%d" % _e, *at(_x, 128), f"{'LEFT' if _e == 1 else 'RIGHT'} HYDRAULICS: ON, AUTO or OFF. AUTO: the pump works while the engine turns", ["ON", "AUTO", "OFF"], 2, size=1.9, gap=11.5, hide=True)
T(1607, 82, "HYDRAULICS", 2.0); T(1577, 98, "LEFT", 1.8); T(1637, 98, "RIGHT", 1.8); T(1607, 113, "ON", 1.8); T(1607, 128, "AUTO", 1.8); T(1607, 143, "OFF", 1.8)
toggle("util_t", *at(1710, 142), "TEST UTILITIES: hold LEFT, then RIGHT; the warning for that side must come and go", ["L", "OFF ", "R"], 1, side=True, spring=(0, 2), size=2.0, gap=8); T(1706, 116, "TEST\nUTILITIES", 1.7)
fill(1754, 252, 1858, 354); dial("brk_l", *at(1806, 296), 20, "BRAKES, left and right wheel, bar x10", ((0, -110), (15, -20)), {0: "0", 5: "5", 15: "15"}, 1, 5, ("BRAKES",), length=.7); item("needle", "brk_r", *at(1806, 296), "Brake pressure, right wheel", r=20, length=.7, look="white", cal=((0, 110), (15, 20)), drive="brk_l", up=-1.4)
item("needle", "brk_acc", *at(1806, 296), "BRAKE ACCUMULATOR pressure", r=20, length=.6, look="small", cal=((0, 235), (30, 125)), drive="brk_acc"); T(1806, 346, "ACC", 1.8)
item("lever", "pbrake", *at(1778, 222), "BRAKE handle: NORMAL, EMERGENCY uses the accumulator, PARK holds the wheels", look="brakeh", pos=["NORMAL", "EMERG", "PARK"], start=2, swing=(-138, -210, -270))
bd(RQ, "cwp", 1466, 170, 1746, 398, "Central warning panel", lift=.010, base=(46, 49, 52), light="", shape=[(1466, 170), (1702, 170), (1746, 204), (1746, 398), (1466, 398)])
CWP = """|AC|APU|OXY|DC|
L FIRE|L CONTR|CSAS|AUTO P|R CONTR|R FIRE
L OIL P|L TBT|CABIN|TFR|R TBT|R OIL P
L REV|SPILS|U/C|FUEL||R REV
|REHEAT|R ALT|AP MON|A SKID|
L VIB|AP TRIM|CSAS_|PFCS|CONFIG|R VIB
ECS|GEN|TF MON|PITOT|TRU|A THROT
L OIL T|L UTIL|RAMP|ICE|R UTIL|R OIL T
L FUEL T|L HYD T|FUEL_|VENT|R HYD T|R FUEL T
L THROT|F PUMP|SLAT|X FEED|R PUMP|R THROT"""
for _r, _row in enumerate(CWP.split("\n")):
    for _k, _w in enumerate(_row.split("|")):
        if _w:
            lamp("C_" + _w.replace(" ", "_").replace("/", ""), *at((1497, 1537, 1577, 1624, 1664, 1704)[_k], 196 + 16.4 * _r), 24.2, 9.0, _w.strip("_"), RED_ if _r < 4 else AMB, ("WARNING: " if _r < 4 else "CAUTION: ") + _w.strip("_"), 5.4)
toggle("cwp_dn", *at(1550, 378), "WARNING PANEL: DAY or NIGHT brightness", ["DAY", "NIGHT"], 0, side=True, size=1.8, gap=7); button("gnd_act", *at(1606, 378), "GROUND ACTUATE: hold, the panel shows what is still off on the ground", 7, 7, None, None, "round", (190, 188, 178)); T(1606, 364, "GND ACT", 1.6)
toggle("cwp_test", *at(1660, 378), "WARNING PANEL TEST: 1 lights every caption, 2 tests the fire warning. Hold", ["1", "OFF ", "2"], 1, side=True, spring=(0, 2), size=2.2, gap=7); T(1660, 364, "TEST", 1.7)

# --- LEFT CONSOLE: engine start panel, throttle box, two rows of panels --------------------------------------------------
sheet.SCALE[0] = 1.22
bd(LC, "startp", 368, 64, 1008, 182, "Engine start", base=BLK, light="CONSOLE")
bracket(*[at(q, 0)[0] for q in (420, 570)], at(0, 82)[1], 2, "APU", 2.0); bracket(*[at(q, 0)[0] for q in (600, 770)], at(0, 82)[1], 2, "ENGINE START", 2.0); bracket(*[at(q, 0)[0] for q in (800, 990)], at(0, 82)[1], 2, "X DRIVE CLUTCH", 2.0)
lamp("APU_RUN", *at(440, 134), 15, 11, "RUN", GRN, "APU: blinks while it runs up, steady when it is ready", 4.6)
toggle("apu", *at(538, 134), "APU: START runs up the small turbine that turns the engines; OFF stops it", ["START", "OFF"], 1, size=2.1, gap=11)
button("st_cancel", *at(626, 134), "START / CANCEL: lights while an engine is turned; press it to stop the start", 14, 14, "START", "START", glow=AMB, **KEY); T(626, 168, "CANCEL", 1.9)
toggle("eng_start", *at(718, 134), "ENGINE START: LEFT or RIGHT, one at a time. At 21 % NH bring that throttle to IDLE", ["L", "OFF ", "R"], 1, side=True, spring=(0, 2), size=2.4, gap=8)
button("xd_open", *at(836, 134), "CROSS DRIVE: SHUT lights when the clutch couples both gearboxes; press it to open", 15, 13, "SHUT", "XD_SHUT", glow=GRN, **KEY); T(836, 168, "PUSH OPEN", 1.8)
toggle("xdrive", *at(944, 134), "CROSS DRIVE CLUTCH: AUTO couples the gearboxes, so one engine or the APU drives both", ["AUTO", "OPEN"], 1, size=2.1, gap=11)

bd(LC, "quad", 285, 190, 1008, 876, "Throttle box", base=BLK, light="CONSOLE")
item("lever", "taxi", *at(400, 262), "TAXI NOZZLE: opens the jet pipes wide, less thrust while you roll", look="taxi", pos=["NORM", "TAXI"], start=0, swing=(0, 34)); T(400, 330, "TAXI\nNOZZLE", 2.2)
item("lever", "flaps", *at(470, 640), "FLAPS: UP, MID for take-off, DOWN to land", look="flapbar", pos=["UP", "MID", "DWN"], start=0, swing=(30, -6, -34)); T(528, 570, "UP", 2.6); T(530, 664, "MID", 2.6); T(530, 736, "DWN", 2.6); T(440, 800, "FLAPS", 2.6)
for _e, _x in ((1, 640), (2, 742)):
    item("throttles", "thr%d" % _e, *at(_x, 660), f"{'LEFT' if _e == 1 else 'RIGHT'} THROTTLE: tap to bring it from HP SHUT to IDLE, drag it on to MAX DRY, through reheat to COMBAT", travel=.140, e=_e)
    button("relit%d" % _e, *at(_x, 838), f"RELIGHT, {'left' if _e == 1 else 'right'} engine: sparks to light it again in flight", 9, 9, None, None, "round", (190, 188, 178))
T(691, 862, "RELIGHT", 2.2)
for _y, _s in ((320, "COMBAT"), (366, "MAX\nREHEAT"), (430, "MAX DRY"), (690, "IDLE"), (760, "HP SHUT")): T(826, _y, _s, 2.3)
item("slider", "sweep", *at(930, 640), "WING SWEEP lever: forward 25 degrees, right back 67. The computer moves it by speed", travel=.100)
for _k in range(9): line(at(972, 390 + 31.5 * _k), at(984, 390 + 31.5 * _k)); T(998, 390 + 31.5 * _k, str(25 + 5 * _k), 2.0) if _k % 2 == 0 else None
T(930, 850, "WING SWEEP", 2.0)
toggle("air_brake", *at(340, 470), "AIR BRAKES (the switch on the throttle): OUT or IN", ["IN", "OUT"], 0, size=2.2, gap=11); T(340, 424, "AIR BRAKE", 2.0)
toggle("mvr", *at(340, 610), "MANOEUVRE FLAPS and slats (the switch on the throttle): more lift in a turn", ["MVR", "OFF"], 1, size=2.2, gap=11); T(340, 566, "MANOEUVRE", 1.8)
toggle("rev_arm", *at(340, 744), "LIFT DUMP and REVERSE THRUST (rock the throttles outboard): after touchdown the jet blows forward", ["ARMED", "OFF"], 0, size=2.2, gap=11); T(340, 700, "REVERSE", 2.0)

bd(LC, "afds", 285, 958, 644, 1336, "Autopilot and flight director", base=CONS, light="CONSOLE")
line(at(396, 966), at(396, 1330)); line(at(396, 1040), at(636, 1040)); line(at(396, 1110), at(636, 1110)); line(at(396, 1180), at(636, 1180))
button("a_fd", *at(340, 1002), "FLIGHT DIRECTOR: marks in the HUD that lead you", 15, 12, "FD", "A_FD", glow=GRN, latch=True, **KEY)
lamp("A_CPT", *at(340, 1052), 17, 9, "CPTR", AMB, "Autopilot computer has failed its test", 4); lamp("A_ATT", *at(340, 1094), 17, 10, "ATTD\nFAIL", RED_, "Attitude has failed", 4)
lamp("A_APGO", *at(340, 1160), 17, 9, "AP GO", GRN, "The autopilot is ready", 4); button("a_test", *at(340, 1200), "AUTOPILOT: tests itself", 15, 10, "PUSH", None, col=(44, 45, 47)); lamp("A_FDGO", *at(340, 1240), 17, 9, "FD GO", GRN, "The flight director is ready", 4)
toggle("a_inc", *at(430, 1010), "AUTOTHROTTLE: speed up or down", ["INC", "OFF ", "DEC"], 1, spring=(0, 2), size=1.8, gap=11, hide=True); T(430, 980, "INC", 1.8)
button("a_throt", *at(508, 1006), "AUTOTHROTTLE: holds your speed (your POWER lever does that)", 16, 12, "THROT", "A_THROT", glow=GRN, latch=True, **KEY); digits("a_kcas", *at(590, 1010), (2, 1, 0), "a_kcas", 5, 8, GRN, "Speed the autothrottle holds, knots"); T(590, 982, "KCAS", 2.0)
for _k, (_id, _s, _n) in enumerate((("aprch", "APRCH", "APPROACH: leads you down to the runway"), ("track", "TRACK", "TRACK: leads you along the way to the steerpoint"), ("hdg", "HDG", "HEADING: leads you to the marker on the HSI"), ("mach", "MACH", "MACH: holds the Mach number"), ("alt", "ALT", "ALTITUDE: holds the height above the sea"), ("rh", "RH", "RADAR HEIGHT: holds the height over the ground"))):
    button("a_" + _id, *at(438 + 74 * (_k % 3), 1080 + 72 * (_k // 3)), _n, 16, 13, _s, "A_" + _id.upper(), glow=GRN, latch=True, **KEY)
rotary("a_clr", *at(470, 1244), "TERRAIN FOLLOWING: height over the ground, feet", ["200", "300", "400", "500", "750", "1000", "1500"], 2, -90, 36, 9, "bar", size=1.9, rl=13)
button("a_tf", *at(596, 1222), "TERRAIN FOLLOWING: the HUD leads you over the hills at the height set beside it", 16, 17, "TF", "A_TF", glow=GRN, latch=True, **KEY)
toggle("a_line", *at(330, 1300), "AUTOPILOT TEST: PREFLIGHT or for the mechanics", ["PRE\nFLT", "1ST\nLINE"], 0, side=True, hide=True); T(372, 1300, "PRE FLT\n1ST LINE", 1.5)
toggle("a_ride", *at(486, 1306), "RIDE: how hard it follows the ground, SOFT, MEDIUM or HARD", ["SOFT", "MED", "HARD"], 1, side=True, size=1.9, gap=8); lamp("A_READY", *at(596, 1306), 14, 8, "READY", GRN, "Terrain following radar is ready", 3.6)

bd(LC, "phcp", 652, 958, 1008, 1336, "Hand controller, voice recorder", base=CONS, light="CONSOLE")
T(940, 988, "VOICE\nRECORDER", 2.1); lamp("REC", *at(938, 1024), 12, 8, "RUN", GRN, "The voice recorder runs", 3.6); toggle("vrec", *at(938, 1108), "VOICE RECORDER: START or STOP", ["START", "STOP"], 1, size=2.1, gap=11)
knob("lt_hud", *at(932, 1246), "HEAD UP INSTRUMENTS: lighting of the clock, compass, g and angle of attack", 0, 8, "bar", None, None); T(936, 1204, "HEAD UP\nINST", 2.1)
button("phc_sel", *at(690, 1090), "HAND CONTROLLER: takes the map from the navigator", 14, 13, "MAP\nSEL", "PHC", glow=GRN, latch=True, **KEY)

bd(LC, "csas", 285, 1346, 644, 1612, "Fly by wire (CSAS)", base=CONS, light="CONSOLE")
toggle("cs_pre", *at(340, 1390), "CSAS TEST: PREFLIGHT or for the mechanics", ["PRE FLT", "1ST LINE"], 0, size=1.6, gap=10.5); button("cs_test", *at(412, 1386), "CSAS TEST: runs through every channel", 21, 18, "TEST", "CS_TEST", glow=AMB, **KEY); toggle("cs_norm", *at(484, 1390), "CSAS: NORMAL or TRAINING", ["NORM", "TRAIN"], 0, size=1.6, gap=10.5)
hatch(512, 1358, 634, 1426)
for _id, _x, _n in (("et_pitch", 546, "PITCH"), ("et_roll", 598, "ROLL")): toggle(_id, *at(_x, 1392), f"EMERGENCY {_n} TRIM", ["+", "OFF ", "-"], 1, spring=(0, 2), hide=True)
knob("yaw_trim", *at(526, 1454), "YAW TRIM wheel", .5, 6.5, "bar", None, None); T(462, 1454, "YAW TRIM", 2.1)
for _k, (_id, _s, _n) in enumerate((("air", "AIR\nDATA", "speed and height for the computers"), ("roll", "ROLL\nMD", "steadies the roll"), ("pitch", "PITCH\nMD", "steadies the pitch"), ("yaw", "YAW\nDAMP", "steadies the nose"), ("eng", "NOT\nREADY", "ENGAGE: press, and all channels take over when the lamps go out"), ("spoil", "IN BD\nOUT BD", "spoilers on the wings"), ("link", "P/R\nLINK", "mechanical link to the tail, lit while it alone moves it"), ("rud", "RUDDER\nLOCKED", "rudder is locked"))):
    button("cs_" + _id, *at(340 + 81 * (_k % 4), 1506 + 66 * (_k // 4)), "CSAS " + (_n if _id == "eng" else _s.replace("\n", " ") + ": " + _n), 25, 16, _s, "CS_" + _id.upper(), glow=AMB, **KEY)
T(340, 1476, "AIR DATA", 1.7); T(421, 1476, "ROLL MD", 1.7); T(502, 1476, "PITCH MD", 1.7); T(583, 1476, "YAW DAMP", 1.7); T(340, 1543, "ENGAGE", 1.7); T(421, 1543, "SPOILERS", 1.7); T(502, 1543, "P/R LINK", 1.7); T(583, 1543, "RUDDER", 1.7)

bd(LC, "ccs", 652, 1346, 1008, 1564, "Intercom and radio volumes", base=CONS, light="CONSOLE")
for _k, (_id, _s) in enumerate((("ic", "I/C"), ("msl", "MSL"), ("cvr", "CVR"), ("emg", "EMERG"), ("hf", "HF"), ("vuhf", "V/UHF"), ("amp", "AMP"), ("rwr", "RADAR\nWARN"), ("tac", "TACAN"), ("ils", "ILS"))):
    if _k < 6: knob("vol_" + _id, *at(690 + 56 * _k, 1398), _s.replace("\n", " ") + " volume", .6, 5.5, "black", None, None); T(690 + 56 * _k, 1370, _s, 1.8)
    else: knob("vol_" + _id, *at(690 + 56 * (_k - 6), 1526), _s.replace("\n", " ") + " volume", .6, 5.5, "black", None, None); T(690 + 56 * (_k - 6), 1498, _s, 1.7)
toggle("ccs_mute", *at(690, 1456), "INTERCOM: MUTE, NORMAL, CALL", ["MUTE", "NORM ", "CALL"], 1, hide=True); toggle("ccs_grd", *at(858, 1456), "UHF: GUARD channel or the four set ones", ["GUARD", "1-4"], 1, size=1.7, gap=9); button("telebrief", *at(914, 1526), "TELEBRIEF: the telephone line on the ground", 10, 10, None, None, "round", (190, 188, 178)); T(914, 1500, "TELE\nBRIEF", 1.6)
button("vuhf_to", *at(970, 1458), "V/UHF: PUSH TO CONTROL, front or rear seat", 10, 10, None, None, "round", (190, 188, 178)); toggle("ant", *at(970, 1522), "UHF ANTENNA: UPPER or LOWER", ["UPPER", "LOWER"], 0, size=1.7, gap=10)
bd(LC, "spilsp", 652, 1574, 1008, 1674, "Spin limiter (SPILS)", base=CONS, light="CONSOLE")
toggle("spils", *at(752, 1624), "SPILS: keeps you from pulling the aircraft into a spin", ON, 1, side=True, size=2.2, gap=8); button("spils_r", *at(842, 1624), "SPILS: test and reset", 14, 14, "BITE\nFAIL", "SPILS_F", glow=RED_, **KEY); T(928, 1624, "SPILS", 3.0)
bd(LC, "vuhfp", 285, 1622, 644, 1852, "V/UHF radio", base=CONS, light="CONSOLE")
digits("vu", *at(466, 1662), (5, 4, 3, 2, 1, 0), "uhf_khz", 5, 7.6, RED_, "V/UHF: frequency")
for _id, _x, _y, _p, _n, _s in (("uhf_100", 366, 1668, [str(220 + 10 * k) for k in range(18)], "tens of megahertz", 3), ("uhf_1", 438, 1722, [str(k) for k in range(10)], "megahertz", 1), ("uhf_dec", 566, 1668, [f".{25 * k:03d}" for k in range(40)], "decimals", 0)):
    rotary(_id, *at(_x, _y), "V/UHF: " + _n, _p, _s, -150, 300 // len(_p), 6.5, "black", hide=True)
rotary("uhf_chan", *at(378, 1790), "V/UHF: CHANNEL", [str(k + 1) for k in range(17)] + ["M", "G"], 0, -170, 18, 11, "bar", hide=True); T(378, 1752, "CHANNEL", 1.8)
rotary("uhf_mode", *at(504, 1792), "V/UHF: OFF, TRANSMIT-RECEIVE, T/R with GUARD, DIRECTION FINDER, TEST", ["OFF", "T/R", "T/R+G", "DF", "TEST"], 0, -100, 45, 8, "bar", size=1.8, rl=12); toggle("uhf_sql", *at(610, 1800), "V/UHF: SQUELCH", ON, 0, size=1.8, gap=10); T(610, 1762, "SQL", 1.8)
bd(LC, "brslp", 652, 1684, 1008, 1960, "Bomb release safety lock", base=CONS, light="CONSOLE")
T(830, 1702, "B R S L", 2.8); line(at(664, 1874), at(1000, 1874), w=.8)
for _s, _x in (("l", 712), ("r", 870)):
    item("lever", "brsl_" + _s, *at(_x, 1776), f"BOMB RELEASE SAFETY LOCK, {'left' if _s == 'l' else 'right'} (cover): UNLOCK frees the pylon under the belly", look="cover", pos=["UNLOCK", "LOCK"], start=1, swing=(-118, 0), col="KnobGrey"); T(_x, 1722, "UNLOCK", 1.8); T(_x, 1838, "LOCK", 1.8)
    lamp("BRSL_" + _s.upper(), *at(_x + 84, 1792), 17, 13, "UNLKD", AMB, "This bomb lock is open", 3.6)
toggle("brsl_t", *at(716, 1914), "BRSL: lamp test", ["TEST", "LAMPS"], 1, spring=(0,), size=1.9, gap=11); toggle("consent", *at(936, 1914), "CONSENT: lets the navigator's switch work too", ["CONSENT", "OFF"], 0, size=1.9, gap=11)
bd(LC, "crash", 285, 1862, 644, 2042, "Crash panel", base=BLK, light="CONSOLE")
hatch(330, 1866, 600, 1894); hatch(330, 2010, 600, 2038); T(630, 1950, "C\nR\nA\nS\nH", 2.6)
for _k, (_id, _s, _n) in enumerate((("cr_fire", "F EXT", "empties both fire bottles"), ("cr_bat", "BATT", "cuts the battery off"), ("cr_g1", "L GEN", "cuts the left generator off"), ("cr_g2", "R GEN", "cuts the right generator off"))):
    toggle(_id, *at(378 + 58 * _k, 1954), "CRASH: " + _n + ". Leave it aft (NORMAL)", ["CRASH", "NORM"], 1, hide=True, tip="red"); T(378 + 58 * _k, 1910, _s, 1.9)
T(462, 1996, "NORMAL", 2.0)
bd(LC, "oxyp", 285, 2052, 644, 2160, "Oxygen supply", base=CONS, light="CONSOLE")
toggle("oxy", *at(360, 2106), "OXYGEN: main supply", ON, 1, tip="white", size=2.2, gap=11); T(470, 2090, "OXYGEN\nSUPPLY", 2.6); toggle("oxy_mix", *at(580, 2106), "OXYGEN: 100 % or mixed with air", ["100%", "AIR"], 1, size=2.2, gap=11)
bd(LC, "wander", 652, 1970, 1008, 2376, "Wander lamp", base=CONS, light="CONSOLE"); knob("lt_wander", *at(960, 2016), "WANDER LAMP: a lamp on a curled cord", 0, 7, "black", None, None); T(890, 2016, "WANDER\nLAMP", 2.4)
bd(LC, "oxcon", 285, 2170, 644, 2376, "Oxygen hoses", base=CONS, light="CONSOLE"); T(464, 2190, "DANGER", 3.4); T(464, 2214, "DO NOT REMOVE FIXED OXYGEN CONNECTIONS", 1.7)

# the sloping strip at the wall
bd(LW, "lwall", 186, 200, 372, 800, "Emergency flaps and air brakes", base=CONS, light="CONSOLE")
toggle("antidaz", *at(280, 300), "ANTI-DAZZLE LIGHTS: bright light in the cockpit against flashes outside", ["BRT", "OFF", "DIM"], 1, size=2.2, gap=11); T(280, 248, "ANTI DAZZLE", 2.0)
for _id, _x, _s, _n in (("ebrk", 234, "AIR\nBRAKE", "AIR BRAKE: brings them in without the computer"), ("eflap", 322, "FLAP", "FLAP: moves the flaps without the computer")):
    item("lever", _id, *at(_x, 560), "EMERGENCY " + _n + " (striped cover)", look="cover", pos=["EMERG", "NORM"], start=1, swing=(-118, 0), col="Orange"); T(_x, 648, _s, 2.2)
T(280, 700, "EMERGENCY", 2.4)
bd(LW, "ljett", 186, 830, 372, 1160, "Canopy jettison", base=CONS, light="CONSOLE"); item("pull", "can_jett", *at(300, 1000), "CANOPY JETTISON: rockets throw the canopy off (kept from working here)", look="jett", pos=["IN", "PULLED"], start=0, travel=.03, col=1)
bd(LW, "ljack", 186, 1230, 372, 1560, "Canopy jack release", base=CONS, light="CONSOLE"); item("pull", "jack", *at(300, 1400), "JACK RELEASE: frees a stuck canopy from its jack so that it can be lifted by hand", look="jett", pos=["IN", "PULLED"], start=0, travel=.03, col=0)

# --- RIGHT CONSOLE: two rows of panels ------------------------------------------------------------------------------------
bd(RC, "pins", 28, 62, 368, 106, "Stowage for the safety pins", base=(62, 67, 71), light=""); bd(RC, "pins2", 383, 62, 723, 106, "Stowage for the safety pins", base=(62, 67, 71), light="")
bd(RC, "tacan", 28, 112, 368, 250, "TACAN", base=CONS, light="CONSOLE")
T(44, 180, "T\nA\nC\nA\nN", 2.2); rotary("tcn_m", *at(300, 196), "TACAN: OFF, RECEIVE, TRANSMIT-RECEIVE, AIR-TO-AIR", ["OFF", "REC", "T/R", "A/A"], 0, -80, 50, 8.5, "bar", size=2.0)
drum("tcn", *at(156, 150), 3, "TACAN channel", "tcn", 6, 9, True, "059"); T(156, 214, "CHANNEL  X", 2.2); knob("vol_tcn", *at(76, 160), "TACAN: volume", .4, 5, "black", None, None); button("tcn_t", *at(76, 214), "TACAN: test", 8, 8, None, None, "round", (190, 188, 178)); lamp("TCN_ST", *at(232, 224), 14, 7, "STATUS", AMB, "TACAN has failed its test", 3)
bd(RC, "hudcam", 28, 262, 368, 374, "Head-up display camera", base=CONS, light="CONSOLE")
toggle("hud_cam", *at(106, 326), "HUD CAMERA: films the glass", ON, 1, size=2.0, gap=11); T(106, 278, "HUD CAMERA", 2.0); rotary("cam_over", *at(240, 320), "HUD CAMERA: runs on after the trigger, seconds", ["0", "3", "6", "10", "20"], 1, -90, 45, 8, "bar", size=1.9); T(240, 366, "OVERRUN (SEC)", 1.8)
bd(RC, "engc", 28, 386, 368, 682, "Engine control", base=CONS, light="CONSOLE")
line(at(212, 396), at(212, 676)); T(42, 530, "E\nN\nG\n\nC\nO\nN\nT\nR\nO\nL", 2.0)
toggle("ign_c", *at(100, 448), "IGNITION: NORMAL, or OFF to turn an engine without lighting it", ["OFF", "NORM"], 0, size=2.0, gap=11); T(100, 402, "IGNITION", 1.9); toggle("tbt", *at(174, 448), "TURBINE TEMPERATURE DATUM: LOW saves the engine, HIGH gives a little more thrust", ["HIGH", "LOW"], 1, size=2.0, gap=11); T(174, 402, "TBT DATUM", 1.9)
for _e, _x in ((1, 100), (2, 174)):
    toggle("lane%d" % _e, *at(_x, 560), f"{'LEFT' if _e == 1 else 'RIGHT'} ENGINE CONTROL: which of its two computers governs it", ["LANE 1", "LANE 2"], 0, size=1.8, gap=11); T(_x, 514, "LEFT" if _e == 1 else "RIGHT", 1.9)
    button("lane_t%d" % _e, *at(_x, 638), "LANE TEST: hold, L or R THROT lights while the computers change over", 13, 13, None, None, "round", (70, 74, 78))
T(137, 612, "LANE TEST", 1.9); T(290, 402, "GENERATORS", 2.0)
for _e, _x in ((1, 248), (2, 308)):
    lamp("GENF_%d" % _e, *at(_x, 440), 14, 11, "FAIL", RED_, f"{'Left' if _e == 1 else 'Right'} generator gives no current", 4.6); toggle("gen%d" % _e, *at(_x, 524), f"{'LEFT' if _e == 1 else 'RIGHT'} GENERATOR", ON, 1, size=2.0, gap=11)
bd(RC, "intake", 28, 692, 368, 898, "Air intakes", base=CONS, light="CONSOLE")
T(42, 800, "I\nN\nT\nA\nK\nE", 2.0)
for _e, _x, _g in ((1, 88, 144), (2, 312, 256)):
    lamp("RAMP_%d" % _e, *at(_x, 748), 16, 13, "OPEN", GRN, f"{'Left' if _e == 1 else 'Right'} intake ramp stands wide open", 4.6); lamp("RAMPF_%d" % _e, *at(_x, 808), 15, 12, "FAIL", AMB, f"{'Left' if _e == 1 else 'Right'} intake ramp does not follow", 4.6)
    item("lever", "ramp%d" % _e, *at(_g, 818), f"{'LEFT' if _e == 1 else 'RIGHT'} INTAKE RAMP (striped cover): NORMAL, or OVERRIDE opens it", look="cover", pos=["O'RIDE", "NORM"], start=1, swing=(-118, 0), col="Orange")
    T(_x, 852, "PUSH TO\nRESET", 1.7)
button("ramp_t", *at(200, 738), "INTAKE RAMPS: test", 20, 15, "TEST\nGO", "RAMP_T", glow=GRN, **KEY); T(200, 774, "O'RIDE", 1.9); T(200, 880, "NORM", 2.0); T(200, 706, "L   RAMP POS   R", 1.9)
bd(RC, "tfrp", 28, 908, 368, 1030, "Terrain following radar", base=CONS, light="CONSOLE")
toggle("tf_freq", *at(106, 968), "TERRAIN RADAR: AGILE changes its frequency, FIXED", ["AGILE", "FIXED"], 0, size=1.9, gap=11); button("tf_test", *at(176, 966), "TERRAIN RADAR: test", 19, 16, "TEST\nNO GO", "TF_TEST", glow=AMB, **KEY); toggle("tfr", *at(240, 968), "TERRAIN FOLLOWING RADAR: ON, STANDBY warms it up, OFF", ["ON", "STBY", "OFF"], 2, size=1.9, gap=11)
lamp("TF_HT", *at(322, 944), 14, 9, "HT", RED_, "Height has failed", 4); lamp("TF_TURN", *at(322, 994), 14, 9, "TURN", RED_, "Turn has failed", 4); T(200, 1020, "T F   R A D A R", 2.0); T(322, 918, "FAIL", 1.8)
bd(RC, "intl", 28, 1040, 368, 1386, "Internal lights", base=CONS, light="CONSOLE")
T(46, 1210, "I\nN\nT\nE\nR\nN\nA\nL\n\nL\nI\nG\nH\nT\nS", 2.0)
for _id, _x, _y, _s, _n in (("lt_fpan", 138, 1112, "FLOOD\nPANEL", "FLOOD LIGHTS on the front panel"), ("lt_fcon", 138, 1214, "FLOOD\nCONSOLES", "FLOOD LIGHTS on the consoles"), ("lt_com", 138, 1318, "COMMS", "RADIO PANELS"), ("lt_panel", 278, 1144, "INTEGRAL\nPANELS", "PANELS under and beside the instruments"), ("lt_cons", 278, 1288, "INTEGRAL\nCONSOLES", "CONSOLES")):
    knob(_id, *at(_x, _y), _n + ": lighting", 0, 9.5, "grey", None, None); T(_x + 52, _y, _s, 1.9)
bd(RC, "engt", 28, 1396, 368, 1542, "Engine test", base=CONS, light="CONSOLE")
toggle("apu_test", *at(108, 1468), "APU AUTO TEST: hold, the APU caption must light", ["TEST", "NORM"], 1, spring=(0,), size=2.0, gap=11); T(108, 1418, "APU AUTO", 1.9); toggle("gvnr", *at(200, 1468), "GOVERNOR TEST: NH, OFF, NL", ["NH", "OFF", "NL"], 1, spring=(0, 2), size=2.0, gap=11); T(200, 1418, "GVNR TEST", 1.9)
for _e, _x in ((1, 292), (2, 336)): lamp("ROCK_%d" % _e, *at(_x, 1474), 15, 11, "LEFT" if _e == 1 else "RIGHT", GRN, "THROTTLE ROCK TEST: the reverser's switch in this throttle works", 4)
T(314, 1428, "THROTTLE\nROCK TEST", 1.8)
bd(RC, "blank1", 28, 1552, 368, 1912, "Map case", base=CONS, light="CONSOLE"); bd(RC, "blank2", 28, 1922, 368, 2200, "Blank panel", base=CONS, light=""); bd(RC, "blank3", 383, 1922, 723, 2200, "Blank panel", base=CONS, light="")

bd(RC, "fuelp", 383, 112, 723, 578, "Fuel control", base=CONS, light="CONSOLE")
for _k, (_id, _x, _s) in enumerate((("L_U", 440, "U FUS\nU WING"), ("L_C", 490, "C FUS\nWING"), ("R_C", 610, "C FUS\nWING"), ("R_U", 662, "U FUS\nU WING"))): lamp("F_" + _id, *at(_x, 156), 18, 15, _s, GRN, "Fuel flows over from these tanks", 3.4)
lamp("F_INT", *at(550, 152), 14, 10, "OPEN", AMB, "Front and rear tanks are joined", 3.6); toggle("inter", *at(550, 234), "TANK INTERCONNECT: joins the front and rear tanks", ["OPEN", "CLOSE"], 1, size=1.9, gap=11); T(550, 184, "TANK INTER", 1.8)
lamp("F_XF", *at(550, 306), 14, 10, "OPEN", AMB, "Both engines feed from every tank", 3.6); toggle("xfeed", *at(550, 386), "CROSS FEED: AUTO opens it when one side runs dry", ["OPEN", "AUTO", "CLOSE"], 1, size=1.8, gap=11); T(550, 334, "CROSS FEED", 1.8)
line(at(514, 124), at(514, 424)); line(at(592, 180), at(592, 480)); line(at(390, 424), at(716, 424)); T(398, 290, "F\nL\nT\n\nR\nE\nF\nU\nE\nL", 1.8)
lamp("F_PROBE", *at(434, 232), 13, 10, "OUT", GRN, "The refuelling probe is out", 3.6); toggle("probe", *at(470, 306), "REFUELLING PROBE: OUT, or IN (none is fitted today)", ["OUT", "IN"], 1, size=1.9, gap=11); toggle("rf_tank", *at(470, 382), "REFUEL: ALL tanks, OFF, INTERNAL only", ["ALL", "OFF", "INT"], 1, size=1.7, gap=10)
T(650, 200, "DUMP", 2.4)
for _id, _x, _s in (("dump_f", 624, "FRONT"), ("dump_r", 676, "REAR")): lamp("F_" + _id.upper(), *at(_x, 228), 13, 9, "OPEN", AMB, "Fuel runs out into the air", 3.6); toggle(_id, *at(_x, 306), f"FUEL DUMP, {_s.lower()} tanks", ["OPEN", "CLOSE"], 1, size=1.6, gap=10); T(_x, 262, _s, 1.8)
lamp("F_DUMPM", *at(650, 362), 13, 9, "OPEN", AMB, "The dump valve in the fin is open", 3.6); toggle("dump_m", *at(650, 446), "FUEL DUMP MASTER (kept from working here)", ["OPEN", "CLOSE"], 1, tip="guard", size=1.7, gap=10); T(650, 392, "MASTER", 1.9)
rotary("f_seq", *at(456, 494), "FUEL SEQUENCE: which tanks empty first", ["U/FUS", "U/WG", "NORM"], 2, -90, 45, 8.5, "bar", size=1.8); T(450, 558, "SEQUENCE", 2.2)
item("lever", "f_emt", *at(562, 500), "EMERGENCY TRANSFER (striped cover): pushes fuel forward or aft", look="cover", pos=["EMERG", "NORM"], start=1, swing=(-118, 0), col="Orange"); T(562, 566, "EMERG TRANS", 1.7); toggle("f_alt", *at(676, 530), "TRANSFER: ALTERNATE or NORMAL", ["ALT", "NORM"], 1, size=1.8, gap=10); T(630, 530, "TRANS", 1.8)
bd(RC, "iffp", 383, 588, 723, 918, "IFF", base=CONS, light="CONSOLE")
T(402, 700, "I\nF\nF", 2.6); rotary("iff_m", *at(648, 648), "IFF MASTER: tells friends' radars who you are", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, -100, 45, 8, "bar", size=1.8)
for _k, _s in enumerate(("M1", "M2", "M3/A", "MC", "M4")): toggle("iff_%d" % _k, *at(436 + 36 * _k, 700), f"IFF {_s}: on or out", ["ON", "OUT"], 0, size=1.5, gap=10); T(436 + 36 * _k, 650, _s, 1.7)
button("iff_id", *at(470, 620), "IFF IDENT: marks you on the controllers' radar", 9, 9, None, None, "round", (190, 188, 178)); T(512, 620, "IDENT", 1.8); rotary("iff_code", *at(462, 768), "IFF MODE 4 code: ZERO, B, A, HOLD", ["ZERO", "B", "A", "HOLD"], 2, -80, 45, 7.5, "bar", size=1.8); toggle("iff_rad", *at(660, 768), "IFF: RADIATION TEST", ["TEST", "OUT"], 1, size=1.8, gap=10); lamp("IFF_R", *at(566, 768), 15, 10, "REPLY", GRN, "IFF: it answers a radar", 4)
drum("iff_1", *at(464, 866), 2, "MODE 1 code", "iff_1", 7, 10, True, "33"); drum("iff_3", *at(600, 866), 4, "MODE 3/A code", "iff_3", 7, 10, True, "4321"); T(464, 832, "MODE 1", 1.9); T(600, 832, "MODE 3/A", 1.9)
bd(RC, "ecs", 383, 928, 723, 1398, "Environment control", base=CONS, light="CONSOLE")
button("wash", *at(464, 992), "WINDSCREEN WASH", 11, 11, None, None, "round", (190, 188, 178)); T(464, 960, "W/S WASH", 1.8)
toggle("rain", *at(516, 994), "RAIN DISPERSAL: hot air over the windscreen", ON, 1, size=1.8, gap=10); T(516, 948, "RAIN DISP", 1.7); toggle("demist", *at(574, 994), "WINDSCREEN DE-MIST, standby", ON, 1, size=1.8, gap=10); T(574, 948, "DE-MIST", 1.7)
dial("oxy_q", *at(660, 988), 15.5, "OXYGEN, litres", ((0, -140), (10, 140)), {0: "0", 5: "5", 10: "10"}, 1, 5, ("OXY",), arcs=((0, 2, R_ARC),)); button("oxy_t", *at(662, 1076), "OXYGEN TEST: hold, the needle falls", 11, 11, None, None, "round", (190, 188, 178)); T(662, 1106, "OXY TEST", 1.8)
rotary("temp", *at(488, 1124), "CABIN HEAT: OFF, AUTOMATIC from cold to hot, or by hand", ["OFF", "COLD", "AUTO", "WARM", "HOT", "MAN"], 0, -100, 45, 12, "bar", size=2.0, rl=17); T(490, 1052, "CABIN HEAT CONTROL", 1.9)
toggle("airsys", *at(462, 1262), "AIR SYSTEM MASTER: ON cools and pressurises the cabin; RESET; EMERGENCY RAM AIR", ["ON", "OFF", "RAM AIR"], 1, size=1.8, gap=11); T(462, 1210, "AIR SYS\nMASTER", 1.7); toggle("can_dem", *at(526, 1262), "CANOPY DE-MIST", ["ON", "AUTO", "OFF"], 1, size=1.8, gap=11); T(530, 1210, "CANOPY\nDE-MIST", 1.7)
dial("cabin", *at(630, 1236), 24, "CABIN PRESSURE ALTITUDE, feet x1000", ((0, 0), (50, 320)), {k: str(k) for k in range(0, 51, 10)}, 2, 10, ("CABIN", "ALT x1000"))
lamp("ICE_L", *at(450, 1358), 13, 10, "FAIL", AMB, "Left intake is not heated", 3.8); toggle("aice", *at(538, 1350), "INTAKES ANTI-ICE", ["ON", "AUTO", "OFF"], 1, size=1.8, gap=9); lamp("ICE_R", *at(612, 1358), 13, 10, "FAIL", AMB, "Right intake is not heated", 3.8); button("aice_t", *at(670, 1356), "INTAKES ANTI-ICE: test", 11, 11, None, None, "round", (190, 188, 178)); T(470, 1322, "INTAKES ANTI-ICE", 1.8)
bd(RC, "euhf", 383, 1408, 723, 1586, "Emergency UHF", base=CONS, light="CONSOLE")
rotary("e_uhf", *at(526, 1520), "EMERGENCY UHF: a second radio with its own battery feed", ["ON", "OFF"], 1, 90, 45, 9, "round", size=2.2); rotary("e_ch", *at(642, 1520), "EMERGENCY UHF: channel", ["GUARD", "4", "3", "2", "1"], 0, -20, 45, 9, "round", size=2.0); T(420, 1500, "EMERG\nUHF", 2.6)
bd(RC, "ftemp", 383, 1596, 723, 1776, "Fuel temperature", base=CONS, light="CONSOLE")
for _e, _x in ((1, 490), (2, 616)): dial("ft%d" % _e, *at(_x, 1690), 20, f"FUEL TEMPERATURE at the {'left' if _e == 1 else 'right'} engine, C x10", ((-5, -140), (15, 140)), {-5: "-5", 0: "0", 5: "5", 10: "10", 15: "15"}, 1, 5, ("FUEL T",), arcs=((10, 15, R_ARC),))
bd(RC, "lampsp", 383, 1786, 723, 1912, "Lamps test", base=CONS, light="CONSOLE")
toggle("lt_test", *at(566, 1850), "LAMPS: hold TEST, every lamp in the cockpit must light", ["TEST", "OFF "], 1, spring=(0,), size=2.4, gap=12); T(650, 1850, "LAMPS", 2.8); toggle("lt_dim", *at(470, 1850), "LAMPS: BRIGHT or DIM", ["BRT", "DIM"], 0, size=2.0, gap=11)
bd(RW, "seatsw", 744, 860, 920, 1024, "Seat height", base=CONS, light="CONSOLE")
toggle("seat", *at(830, 956), "SEAT: LOWER or RAISE", ["LOWER", "OFF ", "RAISE"], 1, spring=(0, 2), size=2.4, gap=12); T(830, 890, "SEAT", 2.6)
bd(RW, "extl", 744, 1104, 920, 1876, "External lights", base=CONS, light="CONSOLE")
T(832, 1210, "EXTERNAL\nLIGHTS", 2.8)
for _k, (_id, _p, _s, _n) in enumerate((("nav", ON, 1, "NAVIGATION LIGHTS"), ("nav_d", ["NORM", "DIM"], 0, "NAVIGATION LIGHTS: brightness"), ("nav_f", ["STEADY", "FLASH"], 0, "NAVIGATION LIGHTS: steady or flashing"), ("obst", ON, 1, "OBSTRUCTION LIGHTS on the wing tips"), ("form", ON, 1, "FORMATION LIGHTS"), ("acoll", ON, 1, "ANTI-COLLISION LIGHTS"))):
    toggle(_id, *at(850, 1326 + 88 * _k), _n, _p, _s, size=2.0, gap=11.5); T(780, 1326 + 88 * _k, ("NAV", "NAV", "NAV", "OBST", "FORM", "A/COLL")[_k], 2.2)

# --- on the starboard sill: the canopy's handle ----------------------------------------------------------------------------
sheet.SCALE[0] = 1.12
SILL = Face(D(4.030, .742, .4095), (.0205, -.99979, 0), (0, 0, 1))                     # it follows the wall, which widens aft
bd(SILL, "canp", 0, 0, 190, 58, "Canopy", lift=.004, base=CONS, light="CONSOLE", thick=5, shape=[(0, 0), (190, 0), (178, 58), (12, 58)])
item("lever", "canopy", 95, 48, "CANOPY handle: RAISE opens it, LOWER closes it, right forward is LOCKED", look="canh", pos=["LOCKED", "LOWER", "RAISE"], start=2, swing=(-46, 14, 44)); text(26, 10, "LOCKED", 3); text(122, 8, "LOWER", 2.6); text(166, 12, "RAISE", 3); text(80, 10, "CANOPY", 3)
# on the seat's port side
panel("seat_p", 70, 34, D(4.42, .528, -.2070), 0, 90, name="Ejection seat", light="CONSOLE", base=(48, 52, 50), thick=4)
item("lever", "seat_arm", 35, 20, "EJECTION SEAT: SAFE or ARMED. Arm it before take-off", look="safety", pos=["SAFE", "ARMED"], start=0, swing=(-40, 40)); text(13, 6, "SAFE", 3); text(56, 6, "ARMED", 3)

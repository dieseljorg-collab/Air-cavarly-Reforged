"""Every panel, switch, knob, lamp and dial of the A-10A cockpit, as data.

This one list drives everything: build_cockpit.py makes the metal, the artwork and
data/cockpits/a10.json from it, and the game reads that file to know what can be touched.

Millimetres. In a panel `u` runs to the pilot's right and `v` down (or aft on the consoles), from
its top left corner. The front panel was measured off the US Air Force museum photograph of an A-10A
(public domain, project files a10/ref/), straightened into a flat plan: F(px, py) turns a pixel of
that plan (rect.png, 1600 px per metre) into the panel's millimetres.

What is certain: front panel, centre pedestal, throttle and fuel panels, the caution lights' place,
auxiliary lights - SAS - IFF and TV monitor - UHF behind the throttles (all in the photograph).
The order of the side console panels follows the console pictures in the DCS A-10C flight manual
where the museum photograph agrees with them (looked at only: nothing is copied). Less certain: the
ECM, TV monitor, INS and ALE-40 panels, which later aircraft lost and our photograph hides.
"""
PANELS = []
_p = None
PX = .625                       # mm per pixel of rect.png


def panel(id, w, h, at, tilt=0.0, turn=0.0, shape=None, name="", thick=4.0, base=(27, 28, 30), light="CONSOLE", lean=0.0):
    """at = the panel's top left corner in the aircraft: x right, y forward, z up, metres.
    tilt: degrees the face leans back from flat (0 = console top, 90 = upright)."""
    global _p
    _p = dict(id=id, w=w, h=h, at=at, tilt=tilt, turn=turn, lean=lean, shape=shape, name=name, thick=thick, base=base,
              light=light, text=[], lines=[], items=[], dials=[], boxes=[], stripes=[], screws=None)
    PANELS.append(_p)
    return _p


def text(u, v, s, size=2.7, col=None, rot=0, anchor="mm"):
    _p["text"].append((u, v, s, size, col, rot, anchor))


def line(*pts, w=.45):
    _p["lines"].append((pts, w))


def bracket(u0, u1, v, drop=3.0, s=None, size=2.6):
    line((u0, v + drop), (u0, v), (u1, v), (u1, v + drop))
    if s:
        text((u0 + u1) / 2, v, " " + s + " ", size, "box")


def item(kind, id, u, v, name, **kw):
    d = dict(kind=kind, id=id, u=u, v=v, name=name, **kw)
    _p["items"].append(d)
    return d


def toggle(id, u, v, name, pos, start=None, lab=None, side=False, spring=None, guard=None, hide=False, tip="steel", lift=False, size=2.5, gap=9.0):
    """pos: names from top to bottom (left to right when `side`)."""
    n = len(pos)
    start = n - 1 if start is None else start
    item("toggle", id, u, v, name, pos=pos, start=start, side=side, spring=spring, guard=guard, tip=tip, lift=lift)
    if not hide:
        if side:
            text(u - gap - 2, v, pos[0], size); text(u + gap + 2, v, pos[-1], size)
        else:
            text(u, v - gap, pos[0], size); text(u, v + gap, pos[-1], size)
            if n == 3 and pos[1] not in ("", "OFF ", "NORM "):
                text(u + 6, v, pos[1], size, anchor="lm")
    if lab:
        for k, s in enumerate(reversed(lab.split("\n"))):
            text(u, v - gap - 3.4 - k * 3.2, s, size)


def rotary(id, u, v, name, pos, start=0, a0=-90, step=45, r=9, look="pointer", lab=None, rl=None, hide=False, size=2.5):
    item("rotary", id, u, v, name, pos=pos, start=start, a0=a0, step=step, r=r, look=look)
    import math
    for k, s in enumerate(pos):
        if hide:
            break
        a = math.radians(a0 + step * k)
        ca, sa = math.sin(a), -math.cos(a)
        line((u + ca * (r + 1.5), v + sa * (r + 1.5)), (u + ca * (r + 3.6), v + sa * (r + 3.6)))
        q = (rl or r + 5.0)
        an = "lm" if ca > .35 else "rm" if ca < -.35 else "mm"
        for j, t in enumerate(s.split("\n")):
            text(u + ca * q, v + sa * (q + 1.2) + (j - (s.count("\n")) / 2) * 2.8, t, size, None, 0, an)
    if lab:
        text(u, v - r - 9, lab, size)


def knob(id, u, v, name, start=0.0, r=6, look="round", lab=None, ends=("OFF", "BRT"), size=2.4):
    """A smooth knob, 0 to 1 over 270 degrees."""
    item("knob", id, u, v, name, start=start, r=r, look=look)
    if ends:
        text(u - r - 1, v + r + 2.2, ends[0], size); text(u + r + 1, v + r + 2.2, ends[1], size)
    if lab:
        text(u, v - r - 3.4, lab, 2.5)


def button(id, u, v, name, w=11, h=11, legend=None, lamp=None, look="square", col=(225, 222, 205), latch=False, lab=None, glow=(1, .95, .75)):
    item("button", id, u, v, name, w=w, h=h, legend=legend, lamp=lamp, look=look, col=col, latch=latch, glow=glow)
    if lab:
        text(u, v + h / 2 + 2.6, lab, 2.4)


def lamp(id, u, v, w, h, legend, glow=(1, .55, .08), name=None, size=2.6):
    item("lamp", id, u, v, name or legend.replace("\n", " "), w=w, h=h, legend=legend, glow=glow, size=size)


def drum(id, u, v, n, name, drive, w=5.0, h=7.0, wheel=False, start="", chars="0123456789"):
    """A row of number drums. wheel: thumbwheels the pilot turns, one control per digit."""
    for k in range(n):
        item("wheel" if wheel else "drum", f"{id}_{k}", u + (k - (n - 1) / 2) * (w + .8), v, name, w=w, h=h, drive=drive, place=n - 1 - k,
             start=int(start[k]) if start else 0, chars=chars)
    _p["boxes"].append((u, v, n * (w + .8) + 3, h + 3))


def dial(id, u, v, r, name, cal, labels, minor=0, major=0, title=(), arcs=(), needle="white", length=.8, drive=None, sub=None, ring=None):
    """cal: (value, degrees clockwise from the top) pairs. labels: {value: text}."""
    _p["dials"].append(dict(id=id, u=u, v=v, r=r, cal=cal, labels=labels, minor=minor, major=major, title=title, arcs=arcs, ring=ring))
    item("needle", id, u, v, name, r=r, length=length, look=needle, cal=cal, drive=drive or id)
    if sub:                      # small dial for the units
        su, sv, sr, per = sub
        _p["dials"].append(dict(id=id + "_sub", u=u + su, v=v + sv, r=sr, cal=((0, 0), (per, 360)), labels={}, minor=per / 10, major=per / 2, title=(), arcs=(), ring=None, bare=True))
        item("needle", id + "_units", u + su, v + sv, name, r=sr, length=.8, look="small", cal=((0, 0), (per, 360)), drive=(drive or id), wrap=per)


def F(px, py):
    return ((px - 80) * PX, (py - 190) * PX)


# --- FRONT PANEL -----------------------------------------------------------------------------------
# One frame for the whole upright panel: rect.png pixel (80, 190) is its top left corner.
def front(id, x0, y0, x1, y1, name="", shape=None, light="AUX INST", base=(27, 28, 30), lift=0.0):
    z = 1.38 - y0 / 1600 - .40
    p = panel(id, (x1 - x0) * PX, (y1 - y0) * PX, (x0 / 1600 - .52, (z - .4445) * .071 - lift, z), 86, shape=shape, name=name, light=light, base=base)
    if shape:
        p["shape"] = [(a * PX, b * PX) for a, b in shape]
    return lambda px, py: ((px - x0) * PX, (py - y0) * PX)


G = front("hud", 276, 245, 473, 363, "HUD", shape=[(80, 0), (197, 0), (197, 118), (0, 118)])
rotary("hud_mode", *G(420, 278), "HUD mode", ["OFF", "TEST", "NAV", "CCIP", "CCRP", "EXP", "STBY"], 0, -135, 45, 8.5, size=2.2)
knob("hud_test", *G(372, 285), "HUD symbols brightness (standby reticle)", .5, 4.5, "black", ends=None)
knob("hud_inten", *G(326, 335), "HUD intensity", .8, 5.5, "grey", "INTEN", None)
rotary("hud_disp", *G(385, 334), "HUD display: day / night, scales", ["NAV", "A/S", "NITE", "DAY", "Km", "TAPE", "OPT", "RDR\nALT"], 3, -135, 45, 8.5, size=2.0)
knob("hud_depr", *G(440, 325), "HUD reticle depression", 0, 4.8, "grey", "DEPR", None)
text(*G(306, 355), "HUD", 4)

G = front("master_caution", 492, 246, 558, 272, "", base=(20, 20, 21), lift=.004)
button("master_caution", *G(525, 259), "MASTER CAUTION: press to reset", 34, 11, "MASTER CAUTION\nPRESS TO RESET", "MASTER_CAUTION", col=(60, 38, 30), glow=(1, .35, .05))

G = front("sai", 474, 275, 566, 364, "Standby attitude", light="FLT INST")
item("sai_ball", "sai", *G(520, 318), "Standby attitude indicator", r=23)
item("knob_pull", "sai_cage", *G(552, 353), "Standby attitude: PULL TO CAGE (drag up)", r=4, start=1)

G = front("rwr", 560, 216, 694, 346, "Radar warning", lift=.010)
text(*G(627, 224), "IP-1310/ALR", 2.4)
item("screen", "rwr", *G(625, 284), "Radar warning scope", r=38.5, w=77, h=77, round=True)
knob("rwr_int", *G(682, 232), "Radar warning scope brightness", .7, 3, "black", ends=None)

G = front("adv_left", 575, 194, 694, 215, "", base=(120, 132, 144))
lamp("GUN_READY", *G(608, 204), 28, 8.5, "GUN READY", (.2, 1, .35), size=2.3)
lamp("STEERING_ENGAGED", *G(657, 204), 28, 8.5, "STEERING\nENGAGED", (.2, 1, .35), size=2.1)
G = front("adv_right", 934, 204, 1052, 225, "", base=(120, 132, 144))
lamp("MARKER_BEACON", *G(964, 214), 28, 8.5, "MARKER\nBEACON", (.2, 1, .35), size=2.1)
lamp("CANOPY_UNLOCKED", *G(1017, 214), 28, 8.5, "CANOPY\nUNLOCKED", (1, .15, .08), size=2.1)

G = front("rwr_ctl", 698, 204, 912, 271, "Radar warning control")
for k, (i, s, l, g) in enumerate((("mode", "MODE", "RWR_MODE", 0), ("search", "SEARCH", "RWR_SEARCH", 0), ("handoff", "HANDOFF", "RWR_HANDOFF", 0), ("launch", "LAUNCH", "RWR_LAUNCH", 1), ("alt", "ALTITUDE", "RWR_ALT", 0))):
    button("rwr_" + i, *G(733 + k * 28.5, 221), "Radar warning: " + s, 15.5, 11, s, l, glow=(1, .12, .08) if g else (.2, 1, .35), col=(34, 36, 36))
for k, (i, s, l) in enumerate((("sep", "T", "RWR_SEP"), ("test", "SYS\nTEST", "RWR_TEST"), ("unknown", "UNK", "RWR_UNK"), ("act", "ACT/PWR", "RWR_ACT"), ("power", "POWER", "RWR_POWER"))):
    button("rwr_" + i, *G(733 + k * 28.5, 253), "Radar warning: " + s.replace("\n", " "), 15.5, 11, s, l, glow=(.2, 1, .35), col=(34, 36, 36))
knob("rwr_audio", *G(885, 221), "Radar warning audio", .6, 5.5, "black", ends=None); text(*G(885, 209), "AUDIO", 2.2)
knob("rwr_dim", *G(885, 253), "Radar warning lamp brightness", .8, 5.5, "black", ends=None); text(*G(885, 267), "DIM", 2.2)

G = front("vvi", 930, 230, 1062, 352, "Vertical speed", light="FLT INST")
dial("vvi", *G(996, 291), 36, "Vertical speed, 1000 ft/min", ((-6, 90), (-4, 143), (-2, 188), (-1, 222), (-.5, 246), (0, 270), (.5, 294), (1, 318), (2, 352), (4, 397), (6, 450)),
     {-4: "4", -2: "2", -1: "1", 0: "0", 1: "1", 2: "2", 4: "4", 6: "6"}, 0, 0, ("CLIMB", "THOUSAND FPM"))

G = front("alt", 934, 358, 1078, 480, "Altimeter", light="FLT INST")
dial("alt", *G(1008, 414), 38, "Altitude, feet", ((0, 0), (1000, 360)), {k * 100: str(k) for k in range(10)}, 20, 100, ("ALT",), length=.86)
drum("alt_d", *G(996, 412), 3, "Altitude, feet", "alt_hundreds", 5.2, 7.5)
drum("baro", *G(1014, 434), 4, "Pressure setting, in Hg", "baro", 3.2, 4.6)
knob("alt_baro", *G(949, 466), "Altimeter pressure setting", .5, 5.5, "black", ends=None)
toggle("alt_mode", *G(1062, 468), "Altimeter: ELECT / PNEU", ["ELECT", "PNEU"], 1, side=True, spring=None, hide=True); text(*G(1058, 456), "ELECT PNEU", 2)

G = front("adi", 703, 279, 916, 487, "Attitude director", light="FLT INST")
item("adi_ball", "adi", *G(810, 383), "Attitude director indicator", r=43)
item("needle", "adi_pitch_bar", *G(810, 383), "ILS glide path bar", look="bar_h", r=43, length=.55, drive="adi_gs", slide=(0, -1))
item("needle", "adi_bank_bar", *G(810, 383), "ILS course bar", look="bar_v", r=43, length=.55, drive="adi_loc", slide=(1, 0))
item("needle", "adi_slip", *G(808, 474), "Slip ball", look="ball", r=30, length=.3, drive="slip", slide=(1, 0))
item("needle", "adi_bank", *G(810, 383), "Bank pointer", look="tick", r=47, length=1, cal=((-180, 180), (180, -180)), drive="roll")
item("flag", "adi_off", *G(766, 345), "ADI OFF flag", legend="OFF", w=11, h=6, drive="adi_off")
item("flag", "adi_crs", *G(853, 345), "ADI COURSE flag", legend="CRS", w=11, h=6, drive="adi_crs_off")
knob("adi_trim", *G(890, 465), "ADI pitch trim", .5, 7, "grey", ends=None)

G = front("hsi", 700, 489, 928, 678, "Horizontal situation", light="FLT INST")
item("hsi_card", "hsi", *G(816, 578), "Compass card", r=46, drive="hdg")
item("needle", "hsi_course", *G(816, 578), "Course arrow", look="course", r=40, length=1, cal=((0, 0), (360, 360)), drive="hsi_course")
item("needle", "hsi_brg", *G(816, 578), "TACAN bearing pointer", look="tick", r=47, length=1, cal=((0, 0), (360, 360)), drive="hsi_brg")
item("needle", "hsi_hdg", *G(816, 578), "Heading marker", look="bug", r=47, length=1, cal=((0, 0), (360, 360)), drive="hsi_bug")
text(*G(735, 527), "MILES", 2.3); drum("hsi_dme", *G(736, 513), 4, "Distance, nautical miles", "dme", 4, 6)
text(*G(890, 527), "COURSE", 2.3); drum("hsi_crs", *G(890, 513), 3, "Course", "course", 4, 6)
knob("hsi_hdg_set", *G(723, 654), "HSI heading set (drag)", 0, 8, "grey", ends=None); text(*G(752, 667), "HDG", 2.6)
knob("hsi_crs_set", *G(890, 654), "HSI course set (drag)", 0, 8, "grey", ends=None); text(*G(862, 667), "CRS", 2.6)
item("flag", "hsi_off", *G(770, 545), "HSI OFF flag", legend="OFF", w=10, h=5.5, drive="hsi_off")

G = front("tvm", 1076, 270, 1306, 481, "TV monitor", base=(40, 42, 44))
item("screen", "tvm", *G(1190, 375), "TV monitor (Maverick picture)", r=6, w=114, h=104, round=False)

G = front("uhf_rpt", 264, 366, 371, 458, "UHF repeater", light="AUX INST")
_p["dials"].append(dict(id="uhf_rpt", u=G(317, 411)[0], v=G(317, 411)[1], r=26, cal=((0, 0), (1, 1)), labels={}, minor=0, major=0, title=(), arcs=(), ring=None))
drum("uhf_rpt", *G(317, 402), 6, "UHF frequency", "uhf_khz", 5, 7); text(*G(317, 424), "UHF", 3)
G = front("clock", 373, 366, 480, 462, "Clock", light="AUX INST")
dial("clock_h", *G(427, 412), 26, "Clock", ((0, 0), (12, 360)), {k: str(k or 12) for k in range(12)}, .2, 1, (), length=.5)
item("needle", "clock_m", *G(427, 412), "Clock", r=26, length=.8, look="white", cal=((0, 0), (60, 360)), drive="clock_m")
G = front("aoa", 481, 368, 574, 467, "Angle of attack", light="FLT INST")
dial("aoa", *G(527, 418), 25.5, "Angle of attack, units", ((0, 210), (30, 510)), {0: "0", 5: "5", 10: "10", 15: "15", 20: "20", 25: "25", 30: "30"}, 1, 5, ("AOA",), ((19, 21, (235, 120, 30)),))
G = front("asi", 576, 349, 698, 472, "Airspeed", light="FLT INST")
dial("asi", *G(638, 410), 36, "Airspeed, knots", ((0, 0), (50, 20), (100, 52), (150, 85), (200, 116), (300, 178), (400, 238), (500, 305), (550, 335)),
     {100: "1", 200: "2", 300: "3", 400: "4", 500: "5"}, 10, 50, ("KNOTS X100",), ((440, 450, (220, 40, 30)),))
G = front("callsign", 224, 422, 263, 460, "", base=(24, 24, 25))
text(*G(243, 432), "RADIO", 2); text(*G(243, 439), "CALL", 2); text(*G(243, 451), "81-0964", 3)

# landing gear and flaps
G = front("gear", 140, 466, 320, 802, "Landing gear", shape=[(28, 0), (180, 0), (180, 336), (0, 336), (0, 40)])
toggle("anti_skid", *G(212, 506), "ANTI-SKID", ["ANTI-SKID", "OFF"], 1, hide=True); text(*G(205, 482), "ANTI", 2.5); text(*G(205, 488), "SKID", 2.5)
toggle("ldg_lights", *G(265, 506), "Landing and taxi lights", ["LAND", "OFF", "TAXI"], 1, hide=True, tip="wide"); text(*G(265, 480), "LIGHTS", 2.5); text(*G(265, 487), "LAND", 2.4); text(*G(265, 526), "TAXI", 2.4); text(*G(292, 506), "O\nF\nF", 2.2)
_p["boxes"].append((*G(207, 562), 45, 52))
lamp("GEAR_N", *G(207, 546), 11, 12, "N", (.15, 1, .3)); lamp("GEAR_L", *G(191, 574), 11, 12, "L", (.15, 1, .3)); lamp("GEAR_R", *G(223, 574), 11, 12, "R", (.15, 1, .3))
_p["stripes"].append((*G(284, 562), 40, 36)); text(*G(284, 548), "DOWNLOCK", 2.5, "tag"); text(*G(284, 555), "OVERRIDE", 2.5, "tag")
button("downlock", *G(276, 575), "Landing gear DOWNLOCK OVERRIDE", 8, 8, None, None, "round", (150, 60, 40))
dial("flaps", *G(206, 640), 25, "Flap position, degrees", ((0, 60), (10, 85), (20, 110), (30, 135)), {0: "0", 10: "10", 20: "20", 30: "30"}, 5, 10, ("FLAPS", "DEGREES"))
item("lever", "gear", *G(285, 668), "Landing gear handle", pos=["UP", "DOWN"], start=1, look="gear", swing=(24, -24)); text(*G(307, 640), "UP", 2.4)
text(*G(304, 700), "L GEAR", 2.4); text(*G(304, 706), "DOWN", 2.4)
text(*G(190, 720), "TEMS", 2.4); text(*G(190, 727), "DATA", 2.4); button("tems", *G(190, 755), "TEMS DATA: record engine data", 9, 9, None, None, "round", (60, 60, 60))

# armament control panel
G = front("armament", 322, 471, 701, 736, "Armament control", light="ARMT")
toggle("master_arm", *G(355, 521), "MASTER ARM", ["ARM", "SAFE", "CAMERA"], 1, lab="MASTER", size=2.3)
toggle("eo_pwr", *G(410, 521), "EO POWER (Maverick)", ["RESET", "ON", "OFF"], 2, lab="EO PWR", spring=(0, 1), size=2.3)
knob("arm_lts", *G(440, 551), "Armament panel lights", .8, 5, "grey", ends=None); text(*G(440, 566), "PNL LTS", 2)
line(G(455, 565), G(455, 484), G(610, 484), G(610, 560)); text(*G(532, 484), " WEAPON STATIONS ", 2.4, "box")


def station(n, x, y):
    lamp(f"STA_{n}", *G(x, y), 23, 12, "", (.25, 1, .3), f"Station {n} status")
    text(*G(x, y + 14), str(n), 2.6)
    button(f"sta_{n}", *G(x, y + 34), f"Weapon station {n}", 17, 17, "+", f"STA_{n}_SEL", glow=(.35, 1, .4), col=(150, 160, 150))


for _k, _n in enumerate((5, 6, 7)):
    station(_n, 488 + 43 * _k, 502)
for _k, _n in enumerate((1, 2, 3, 4, 8, 9, 10, 11)):
    station(_n, 372 + 43.5 * _k, 586)
drum("rds", *G(642, 512), 4, "30 mm rounds remaining", "rounds"); text(*G(642, 497), "RDS REM", 2.3)
button("rds_reset", *G(630, 540), "Rounds counter RESET", 8, 8, None, None, "round", (190, 188, 176), lab="RESET")
toggle("gun_rate", *G(677, 531), "GUN RATE", ["HI", "SAFE", "LO"], 1, lab="GUN RATE", size=2.1, hide=False)
drum("rip_qty", *G(352, 666), 2, "RIPPLE QUANTITY", "rip_qty", 6, 9, True, "01"); text(*G(352, 652), "RIP QTY", 2.3)
lamp("AIM9_READY", *G(345, 703), 9, 9, "", (.1, .9, .7), "AIM-9 cooled"); text(*G(345, 717), "AIM-9", 2.2)
rotary("aim9_mode", *G(420, 703), "AIM-9 MODE", ["OFF", "COOL", "SEL"], 0, -90, 45, 8, lab="AIM-9 MODE", size=2.2)
rotary("release", *G(512, 696), "RELEASE MODE / SELECTIVE JETTISON", ["RACK", "MSL", "SGL", "PRS", "OFF", "RIP\nPRS", "RIP\nSGL", "STORE"], 4, -180, 45, 9, "release", size=2.2)
text(*G(512, 652), "RELEASE MODE", 2.3); text(*G(512, 731), "SELECTIVE JETTISON", 2.2)
button("jett_sel", *G(512, 696), "PUSH TO JETT (selective jettison)", 10, 10, None, None, "round_top", (190, 25, 25))
rotary("fuzing", *G(599, 700), "MECH FUZING", ["NOSE", "SAFE", "TAIL", "N/T"], 1, -135, 45, 8, lab="MECH FUZING", size=2.2)
drum("rip_int", *G(666, 666), 2, "RIPPLE INTERVAL, msec x10", "rip_int", 6, 9, True, "10"); text(*G(666, 652), "RIP INTVL MSECx10", 2)
button("arm_test", *G(670, 703), "Armament LAMP TEST", 8, 8, None, None, "round", (60, 60, 60), lab="LAMP TEST")

G = front("hars_fast", 322, 738, 396, 802, "HARS fast erect")
text(*G(359, 750), "HARS FAST ERECT", 2.3); button("hars_erect", *G(352, 776), "HARS FAST ERECT", 9, 9, None, None, "round", (60, 60, 60))
G = front("aux_gear", 398, 738, 470, 802, "", base=(120, 132, 144), lift=.002)
text(*G(434, 794), "AUX LG EXT", 2.6, "dark")
item("pull", "aux_gear", *G(434, 768), "AUX LANDING GEAR EXTENSION: pull", look="loop", travel=.05, start=0, pos=["IN", "PULLED"])

G = front("nav_mode", 712, 681, 937, 770, "Navigation mode select")
for i, s, x, y in (("hars", "HARS", 748, 703), ("fm", "FM", 832, 703), ("tisl", "TISL", 865, 703), ("crs", "NAV\nCRS", 763, 746), ("man", "MAN", 798, 746), ("ils", "ILS", 832, 746), ("tcn", "TCN", 866, 746)):
    button("nav_" + i, *G(x, y), "Navigation mode: " + s.replace("\n", " "), 18, 15, s, "NAV_" + i.upper(), col=(34, 36, 36), glow=(.25, 1, .35))
toggle("nav_ptr", *G(790, 703), "Steering pointer: ABLE / STOW", ["ABLE", "STOW"], 1, side=True, hide=True); text(*G(790, 688), "PTR", 2.3); text(*G(768, 703), "A\nB\nL\nE", 1.8); text(*G(812, 703), "S\nT\nO\nW", 1.8)
text(*G(888, 726), "H\nO\nM\nI\nN\nG", 2.2)
lamp("HOME_UHF", *G(914, 711), 12, 12, "UHF", (1, .7, .1), "Homing: UHF"); lamp("HOME_FM", *G(914, 745), 12, 12, "FM", (1, .7, .1), "Homing: FM")

# engine instruments
G = front("engine", 975, 484, 1346, 728, "Engine instruments", light="ENG INST")
_x, _y, _r = (1019, 1101, 1187, 1270), (525, 607, 688), 23.5
for _k, _s in enumerate("LR"):
    dial("itt_" + _s, *G(_x[_k], _y[0]), _r, f"{'Left' if _s == 'L' else 'Right'} engine: turbine temperature (ITT), C x100", ((0, 140), (12, 410)), {k: str(k) for k in range(1, 13)}, .5, 1, ("ITT",), ((0.3, 8.65, (70, 170, 165)), (8.65, 9, (210, 40, 30))), sub=(9.5, .5, 6.5, 1.0))
    dial("core_" + _s, *G(_x[_k], _y[1]), _r, f"{'Left' if _s == 'L' else 'Right'} engine: core speed, percent", ((0, 25), (110, 322)), {k * 10: str(k * 10) for k in range(1, 11)}, 2, 10, ("PERCENT", "RPM"), ((56, 98, (70, 170, 165)), (101, 103, (210, 40, 30))), sub=(-7, -8.5, 6.5, 10.0))
    dial("oil_" + _s, *G(_x[_k], _y[2]), _r, f"{'Left' if _s == 'L' else 'Right'} engine: oil pressure, psi", ((0, 150), (100, 405)), {k * 20: str(k * 20) for k in range(6)}, 5, 20, ("OIL", "PSI"), ((55, 95, (70, 170, 165)), (28, 31, (210, 40, 30)), (99, 102, (210, 40, 30))))
    dial("fan_" + _s, *G(_x[_k + 2], _y[0]), _r, f"{'Left' if _s == 'L' else 'Right'} engine: fan speed, percent", ((0, 45), (100, 360)), {25: "25", 50: "50", 75: "75", 100: "100"}, 5, 25, ("FAN", "PERCENT"), ((25, 98, (70, 170, 165)),))
    dial("ff_" + _s, *G(_x[_k + 2], _y[1]), _r, f"{'Left' if _s == 'L' else 'Right'} engine: fuel flow, lb/hr x100", ((0, 135), (50, 450)), {k * 5: str(k * 5) for k in range(0, 11)}, 1, 5, ("FUEL FLOW", "PPH X100"), ((3, 40, (70, 170, 165)),))
dial("apu_rpm", *G(_x[2], _y[2]), _r, "APU speed, percent", ((0, 80), (120, 370)), {k * 20: str(k * 20) for k in range(7)}, 4, 20, ("APU", "% RPM"))
dial("apu_egt", *G(_x[3], _y[2]), _r, "APU exhaust temperature, C x100", ((0, 80), (10, 350)), {k: str(k) for k in range(11)}, .5, 1, ("APU", "EGT"), ((1, 7.2, (70, 170, 165)),))
line(G(982, 490), G(1144, 490), G(1144, 722), G(982, 722), G(982, 490)); line(G(1144, 648), G(1312, 648)); line(G(1144, 490), G(1312, 490), G(1312, 722), G(1144, 722))
for _c, _s in zip((1019, 1101, 1187, 1270), "LRLR"):
    text(*G(_c - 40, 497), _s, 2.6)

G = front("fuel_qty", 1348, 484, 1502, 806, "Fuel quantity", light="ENG INST")
text(*G(1424, 495), "HYD SYS", 2.4)
dial("hyd_L", *G(1386, 520), 14, "Left hydraulic pressure, psi x1000", ((0, 225), (4, 495)), {1: "1", 2: "2", 3: "3", 4: "4"}, .5, 1, (), ((2.8, 3.35, (70, 170, 165)),))
dial("hyd_R", *G(1461, 520), 14, "Right hydraulic pressure, psi x1000", ((0, 225), (4, 495)), {1: "1", 2: "2", 3: "3", 4: "4"}, .5, 1, (), ((2.8, 3.35, (70, 170, 165)),))
text(*G(1357, 538), "L", 2.6); text(*G(1492, 538), "R", 2.6)
_c = ((0, 188), (6, 356)); _d = ((0, 172), (6, 4))
dial("fuel_l", *G(1424, 610), 38, "Fuel, left side, lb x1000", _c, {k: str(k) for k in range(7)}, .2, 1, ("FUEL", "LBS X1000"), needle="white", length=.78)
_p["dials"].append(dict(id="fuel_r", u=G(1424, 610)[0], v=G(1424, 610)[1], r=38, cal=_d, labels={k: str(k) for k in range(1, 6)}, minor=.2, major=1, title=(), arcs=(), ring=None, bare=True))
item("needle", "fuel_r", *G(1424, 610), "Fuel, right side, lb x1000", r=38, length=.78, look="white", cal=_d, drive="fuel_r")
text(*G(1385, 603), "L", 3.4); text(*G(1463, 603), "R", 3.4)
drum("fuel_tot", *G(1424, 583), 5, "Total fuel, lb", "fuel_total", 3.8, 5.6)
rotary("fuel_sel", *G(1424, 742), "FUEL DISPLAY SELECTOR", ["INT", "MAIN", "WING", "EXT\nWING", "EXT\nCTR"], 0, -45, 45, 10, size=2.4)
bracket(8, 88, G(0, 690)[1], 4, "FUEL DISPLAY SEL")
button("fuel_test", *G(1366, 772), "Fuel gauge TEST IND", 8, 8, None, None, "round", (60, 60, 60), lab="TEST IND")

# glareshield: warning handles
def shield(id, x, w, h, z=.918, y=-.066, **kw):
    return panel(id, w, h, (x - w / 2000, y, z + h / 1000), 80, light="AUX INST", **kw)


for _i, _x, _s in (("fire_l", -.13, "LEFT ENGINE"), ("fire_apu", 0, "APU"), ("fire_r", .13, "RIGHT ENGINE")):
    shield(_i + "_pl", _x, 78, 26, base=(18, 18, 19))
    item("pull", _i, 39, 13, f"FIRE PULL handle: {_s} (cuts fuel, arms the bottles)", look="fire", travel=.032, start=0, pos=["IN", "PULLED"], lamp=_i.upper(), glow=(1, .1, .05))
shield("jett_pl", -.235, 92, 34, z=.905, y=-.060); _p["stripes"].append((46, 17, 88, 30)); _p["boxes"].append((46, 17, 78, 22))
text(26, 13, "EXT", 2.8); text(26, 17, "STORES", 2.8); text(26, 21, "JETT", 2.8)
button("jett_ext", 64, 17, "EXTERNAL STORES JETTISON (all stores)", 13, 13, None, None, "round", (190, 25, 25))
shield("disch_pl", .235, 92, 34, z=.905, y=-.060); _p["stripes"].append((46, 17, 88, 30)); _p["boxes"].append((46, 17, 78, 22))
text(66, 13, "FIRE", 2.8); text(66, 17, "EXTING", 2.8); text(66, 21, "DISCH", 2.8); text(16, 17, "L", 2.6); text(42, 17, "R", 2.6)
toggle("fire_disch", 29, 17, "FIRE EXTINGUISHER DISCHARGE: left / right bottle", ["LEFT", "OFF", "RIGHT"], 1, side=True, hide=True, spring=(0, 1, 2), tip="red")

# --- PEDESTAL ----------------------------------------------------------------------------------------
panel("tisl", 172, 118, (-.086, -.018, .477), 72, name="Pave Penny (TISL)")
rotary("tisl_mode", 26, 30, "TISL MODE", ["OFF", "CAGE", "DIVE", "LVL\nNAR", "LVL\nWIDE"], 0, 0, 36, 10, lab="MODE", size=2.2)
bracket(56, 88, 9, 3, "SLANT RNG", 2.3); toggle("tisl_rng", 72, 30, "SLANT RANGE, miles", ["OVER 10", "5-10", "UNDER 5"], 1, size=2.1, hide=True); text(72, 19, "OVER 10", 2.1); text(72, 41, "UNDER 5", 2.1); text(79, 30, "5-10", 2.1, anchor="lm")
bracket(100, 148, 9, 3, "ALT ABV TGT", 2.3); drum("tisl_alt", 118, 27, 2, "ALTITUDE ABOVE TARGET, ft x1000", "tisl_alt", 7, 11, True, "10"); text(140, 27, "FTx\n1000", 2.2)
for _k, (_i, _s) in enumerate((("enter", "ENTER"), ("temp", "OVER\nTEMP"), ("bite", "BITE"), ("track", "TRACK"))):
    button("tisl_" + _i, 30 + _k * 28, 59, "TISL " + _s.replace("\n", " "), 17, 16, _s, "TISL_" + _i.upper(), glow=(.3, 1, .4) if _i == "track" else (1, .7, .2), col=(190, 190, 176))
text(56, 78, "CODE SELECT", 2.6); drum("tisl_code", 56, 91, 4, "LASER CODE", "tisl_code", 9, 13, True, "1688")
toggle("tisl_src", 116, 90, "TISL source", ["TISL", "BOTH", "AUX"], 1, size=2.3)
item("pull", "pedal_adj", 158, 52, "RUDDER PEDAL ADJUST: pull, the pedals come closer", look="tee", travel=.03, start=0, pos=["IN", "PULLED"])
text(158, 88, "PEDAL", 2.4); text(158, 92, "ADJ", 2.4)

panel("cb", 150, 268, (-.075, -.0555, .3630), 72, name="Circuit breakers")
CB = [("AILERON DISC L", "AILERON DISC R", "SPS & RUDDER\nAUTH LIMIT", "ELEVATOR DISC L", "ELEVATOR DISC R"), ("AILERON TAB L", "AILERON TAB R", "EMER\nFLAP", "EMER\nTRIM", "LAND\nGEAR"),
      ("ENG START L", "ENG START R", "APU\nCONT", "IGNITOR L/R-1", "IGNITOR L/R-2"), ("FUEL SHUTOFF L", "FUEL SHUTOFF R", "DC FUEL\nPUMP", "BLEED AIR L", "BLEED AIR R"),
      ("STORES JETT 1", "STORES JETT 2", "STBY\nATT IND", "MASTER\nCAUT", "PITOT\nHEAT AC"), ("IFF", "UHF\nCOMM", "INTER\nCOMM", "GEN CONT L", "GEN CONT R"),
      ("CONVERTER L", "CONVERTER R", "AUX ESS\nBUS 0A", "AUX ESS\nBUS 0B", "AUX ESS\nBUS TIE"), ("INVERTER PWR", "INVERTER CONT", "", "BATT BUS\nTRANS", "")]
for _r_, _row in enumerate(CB):
    for _c_, _s in enumerate(_row):
        if _s:
            _u, _v = 16 + _c_ * 29.5, 20 + _r_ * 32
            item("breaker", "cb_" + _s.lower().replace("\n", " ").replace("&", "and").replace("/", "_").replace("-", "_").replace(" ", "_"), _u, _v, "Circuit breaker: " + _s.replace("\n", " "), start=1, pos=["OUT", "IN"])
            for _j, _t in enumerate(_s.split("\n") if "\n" in _s else [" ".join(_s.split(" ")[:-1]) or _s, _s.split(" ")[-1]] if " " in _s else [_s]):
                text(_u, _v - 12.2 + _j * 3, _t, 2.15)

# --- LEFT CONSOLE ------------------------------------------------------------------------------------
LX, LOX, RX, ROX = -.4285, -.574, .2845, .4505      # left edges of the four columns
SL = 22.9
panel("fuel", 146, 168, (LX, -.005, .456), SL, name="Fuel system")
_q = lambda x, y: (x * .292, y * .338)
text(*_q(118, 27), "EXT TKS", 2.5); toggle("ext_wing", *_q(75, 80), "External WING tanks", ["WING", "OFF"], hide=True); text(*_q(75, 50), "WING", 2.5); toggle("ext_fus", *_q(190, 80), "External FUSELAGE tank", ["FUS", "OFF"], hide=True); text(*_q(190, 50), "FUS", 2.5); text(*_q(132, 112), "OFF", 2.5)
toggle("sig_ampl", *_q(300, 80), "Refuel SIGNAL AMPLIFIER", ["NORM", "OVERRIDE"], 0, lab="SIG AMPL", size=2.3)
button("line_check", *_q(425, 78), "Refuel LINE CHECK", 9, 9, None, None, "round", (24, 24, 24)); text(*_q(425, 40), "LINE CHECK", 2.3)
toggle("tk_gate", *_q(75, 200), "TANK GATE: joins the two main tanks", ["OPEN", "CLOSE"], lab="TK GATE", size=2.3); toggle("crossfeed", *_q(190, 200), "CROSSFEED", ["ON", "OFF"], lab="CROSSFEED", size=2.3)
knob("rcvr_lt", *_q(300, 190), "Refuel receiver lights", 0, 6, "grey", "RCVR LT", ("OFF", "BRT"))
for _i, _s, _y_ in (("wing", "WING", 317), ("main", "MAIN", 433)):
    text(*_q(132, _y_ - 44), "BOOST PUMPS", 2.3); text(*_q(132, _y_ - 33), f"L - {_s} - R", 2.3); text(*_q(132, _y_ + 30), "OFF", 2.3)
    toggle(f"boost_{_i}_l", *_q(75, _y_), f"Left {_s} boost pump", ["ON", "OFF"], hide=True); toggle(f"boost_{_i}_r", *_q(190, _y_), f"Right {_s} boost pump", ["ON", "OFF"], hide=True)
    text(*_q(305, _y_ - 38), "FILL DISABLE", 2.3); text(*_q(305, _y_ - 27), f"L - {_s} - R", 2.3)
    for _s2, _x_ in (("l", 272), ("r", 338)):
        item("breaker", f"fill_{_i}_{_s2}", *_q(_x_, _y_), f"{'Left' if _s2 == 'l' else 'Right'} {_s} tank FILL DISABLE: pull", start=1, pos=["PULLED", "IN"], look="grey")
item("lever", "rcvr_door", *_q(430, 265), "Air refuelling door", pos=["OPEN", "CLOSE"], start=1, look="spade", swing=(-32, 32), flat=True); text(*_q(470, 350), "OPEN", 2.3); text(*_q(470, 175), "CLOSE", 2.3); text(*_q(484, 265), "R\nC\nV\nR", 2.2)

panel("throttle", 146, 204, (LX, -.1605, .392), SL, name="Throttles")
_q = lambda x, y: (x * .361, y * .40)
_p["boxes"].append((55.5, 112, 34, 166))
bracket(86, 130, 9, 3, "ENG FUEL FLOW", 2.3); toggle("eff_l", 95, 26, "LEFT engine fuel flow control", ["NORM", "OVERRIDE"], 0, hide=True); toggle("eff_r", 121, 26, "RIGHT engine fuel flow control", ["NORM", "OVERRIDE"], 0, hide=True); text(95, 15, "L", 2.4); text(121, 15, "R", 2.4); text(108, 15, "NORM", 2.4); text(108, 38, "OVERRIDE", 2.4)
bracket(86, 130, 48, 3, "ENG OPER", 2.3); toggle("eng_l", 95, 67, "LEFT engine: IGNITION / NORM / MOTOR", ["IGN", "NORM", "MOTOR"], 1, hide=True, spring=(0, 1)); toggle("eng_r", 121, 67, "RIGHT engine: IGNITION / NORM / MOTOR", ["IGN", "NORM", "MOTOR"], 1, hide=True, spring=(0, 1)); text(95, 55, "L", 2.4); text(121, 55, "R", 2.4); text(108, 56, "IGN", 2.4); text(108, 67, "N\nO\nR\nM", 2); text(108, 79, "MOTOR", 2.4)
toggle("apu", 108, 118, "APU", ["START", "OFF"], lab="APU", size=2.4)
button("lg_silence", 108, 158, "L/G WARNING SILENCE", 9, 9, None, None, "round", (24, 24, 24)); text(108, 168, "L/G WRN", 2.4); text(108, 171.5, "SILENCE", 2.4)
item("knob", "friction", 134, 140, "Throttle FRICTION", start=.4, r=6, look="black"); text(134, 124, "INCR", 2.2); text(134, 156, "DECR", 2.2)
text(82, 98, "MAX", 2.4); text(82, 158, "IDLE", 2.4); text(82, 176, "OFF", 2.4); line((74, 103), (74, 152)); line((74, 170), (74, 158), (76, 158))
item("lever", "flap_lever", 20, 140, "FLAPS lever", pos=["UP", "MVR", "DN"], start=0, look="flap", swing=(16, 0, -16), flat=True); text(8, 124, "UP", 2.4); text(8, 140, "MVR", 2.4); text(8, 156, "DN", 2.4); text(20, 172, "FLAPS", 2.4)
item("throttle", "thr_l", 47.5, 118, "LEFT throttle (slide). OFF: hold back at idle", start=-.2)
item("throttle", "thr_r", 63.5, 118, "RIGHT throttle (slide). OFF: hold back at idle", start=-.2)

ZC, YC = .3135, -.352
def hazard(p, *cuts):
    """Yellow and black border, plus dividers given as (u, v, w, h)."""
    w, h = p["w"], p["h"]
    p["stripes"] += [(w / 2, 2.5, w - 2, 3), (w / 2, h - 2.5, w - 2, 3), (2.5, h / 2, 3, h - 2), (w - 2.5, h / 2, 3, h - 2), *cuts]


def console(id, x, w, h, y, name, z=ZC, **kw):
    return panel(id, w, h, (x, y, z), 0, name=name, **kw)


y = YC


def arc186(id, s, khz, y):
    console(id, LX, 146, 98, y, s)
    drum(id, 73, 17, 6, s + " frequency, MHz", id + "_khz", 6, 9); text(14, 17, s, 2.8)
    for k in range(4):
        rotary(f"{id}_f{k}", 28 + k * 30, 38, f"{s} frequency: digit {k + 1}", [str(d) for d in ((3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15) if k == 0 else range(10) if k < 3 else (0, 25, 50, 75))], 0, 0, 27 if k < 3 else 90, 5.5, "grey", hide=True)
    drum(id + "_ch", 128, 17, 2, s + " preset channel", id + "_chan", 5, 8); rotary(id + "_preset", 128, 74, s + " preset channel", [str(k + 1) for k in range(20)], 0, 0, 18, 7, "grey", hide=True); text(128, 86, "CHAN", 2.4)
    rotary(id + "_mode", 22, 72, s + " mode", ["OFF", "TR", "DF"], 0, -45, 45, 7, size=2.3)
    rotary(id + "_sel", 60, 72, s + " frequency select", ["EMER", "MAN", "PRE"], 1, -45, 45, 7, size=2.3)
    knob(id + "_vol", 96, 72, s + " volume", .6, 6, "grey", ends=None); text(96, 83, "VOL", 2.4)


console("tv", LX, 146, 50, y, "TV monitor"); y -= .051
knob("tv_brt", 22, 24, "TV monitor brightness", .7, 7, "grey", "BRT", ends=None); knob("tv_con", 134, 26, "TV monitor contrast", .5, 7, "grey", "CONT", ends=None)
toggle("tv_pwr", 93, 29, "TV MONITOR power", ["NIGHT", "DAY", "OFF"], 1, size=2.3); toggle("tv_test", 113, 29, "TV MONITOR video", ["VIDEO", "TEST"], 0, size=2.3); text(30, 44, "TV MONITOR", 2.4)
arc186("vhf", "VHF/AM", 124000, y); y -= .099
console("uhf", LX, 146, 128, y, "UHF"); y -= .129
drum("uhf", 60, 16, 6, "UHF frequency, MHz", "uhf_khz", 6.5, 10); text(12, 16, "UHF", 3)
for _k in range(5):
    rotary(f"uhf_f{_k}", 17 + _k * 23, 40, f"UHF frequency: digit {_k + 1}", ["2", "3"] if _k == 0 else [str(d) for d in range(10)] if _k < 4 else ["00", "25", "50", "75"], 0, -30 if _k == 0 else 0, 60 if _k == 0 else 36 if _k < 4 else 90, 6.5, "grey", hide=True)
drum("uhf_ch", 128, 16, 2, "UHF preset channel", "uhf_chan", 6, 9); rotary("uhf_preset", 126, 72, "UHF preset channel", [str(k + 1) for k in range(20)], 0, 0, 18, 9, "grey", hide=True); text(126, 86, "PRESET", 2.4)
rotary("uhf_mode", 24, 98, "UHF function", ["OFF", "MAIN", "BOTH", "ADF"], 0, -60, 40, 8, size=2.4); rotary("uhf_sel", 66, 98, "UHF mode", ["MNL", "PRESET", "GRD"], 0, -45, 45, 8, size=2.4)
knob("uhf_vol", 100, 100, "UHF volume", .6, 6, "grey", ends=None); text(100, 111, "VOL", 2.4)
toggle("uhf_sq", 126, 110, "UHF SQUELCH", ["ON", "OFF"], 0, lab="SQUELCH", size=2.2); button("uhf_tone", 88, 70, "UHF TONE", 8, 8, None, None, "round", (24, 24, 24), lab="TONE")
arc186("fm", "VHF/FM", 36000, y); y -= .099
console("ky58", LX, 146, 78, y, "Secure voice"); y -= .079
rotary("ky_mode", 104, 26, "Secure voice mode", ["P", "C", "LD", "RV"], 0, -60, 40, 8, "black", size=2.3); rotary("ky_fill", 78, 54, "Secure voice key", ["Z", "1", "2", "3", "4", "5", "6"], 1, -120, 40, 8, "black", size=2.3)
toggle("ky_pwr", 122, 58, "Secure voice power", ["ON", "OFF"], lab="POWER", size=2.3); text(40, 20, "TSEC/KY-58", 2.6)

# outer column (order from the DCS A-10C manual and the museum photograph)
panel("emer_brake_pl", 130, 118, (LOX, -.005, .456), SL, name="Emergency brake")
text(94, 66, "EMER\nBRAKE", 3)
item("pull", "emer_brake", 66, 66, "EMERGENCY BRAKE handle: pull", look="bar", travel=.05, start=0, pos=["IN", "PULLED"])
panel("aux_light", 130, 124, (LOX, -.2297, .3611), SL, name="Auxiliary lights and tests")
knob("refuel_lt", 24, 34, "Refuel status and indexer lights", .8, 8.5, "grey", None, ("DIM", "BRT")); text(24, 14, "REFUEL STATUS", 2.2); text(24, 17.5, "& INDEXER LTS", 2.2)
toggle("nvis_lts", 62, 34, "Formation lights NVG", ["TOP", "ALL", "OFF"], 2, hide=True); text(62, 14, "NVIS", 2.3); text(62, 18, "LTS", 2.3); text(70, 28, "TOP", 2.2, anchor="lm"); text(70, 34, "ALL", 2.2, anchor="lm"); text(70, 40, "OFF", 2.2, anchor="lm")
knob("wpn_lt", 102, 34, "WEAPON STATION status lights", .8, 8.5, "grey", None, ("OFF", "BRT")); text(102, 14, "WPN STA", 2.2); text(102, 17.5, "STATUS LTS", 2.2)
line((6, 60), (42, 60), (42, 112), (6, 112), (6, 60)); toggle("hars_ovrd", 24, 86, "HARS / SAS override: SAS without the HARS", ["NORM", "OVERRIDE"], 0, hide=True); text(24, 66, "HARS / SAS", 2.3); text(24, 74, "OVERRIDE", 2.3); text(24, 99, "NORM", 2.3)
button("lamp_test", 62, 86, "SIGNAL LIGHTS LAMP TEST: hold", 11, 11, None, None, "round", (60, 60, 60)); text(62, 69, "SIGNAL\nLIGHTS\nLAMP TEST", 2.3)
button("fire_test", 102, 86, "FIRE DETECT / BLEED AIR LEAK TEST: hold", 11, 11, None, None, "round", (60, 60, 60)); text(102, 69, "FIRE DETECT\nBLEED AIR\nLEAK TEST", 2.3)
text(123, 62, "A\nU\nX\n \nL\nT\nG", 2.4)
y = YC
console("sas", LOX, 130, 88, y, name="Stability augmentation"); y -= .089
bracket(8, 56, 8, 3, "YAW SAS"); toggle("sas_yaw_l", 18, 24, "Left YAW SAS", ["ENGAGE", "OFF"], hide=True); toggle("sas_yaw_r", 46, 24, "Right YAW SAS", ["ENGAGE", "OFF"], hide=True); text(32, 15, "L-ENGAGE-R", 2.2); text(32, 34, "OFF", 2.3)
bracket(72, 122, 8, 3, "PITCH SAS"); toggle("sas_pit_l", 82, 24, "Left PITCH SAS", ["ENGAGE", "OFF"], hide=True); toggle("sas_pit_r", 112, 24, "Right PITCH SAS", ["ENGAGE", "OFF"], hide=True); text(97, 15, "L-ENGAGE-R", 2.2); text(97, 34, "OFF", 2.3)
knob("yaw_trim", 28, 62, "YAW TRIM", .5, 8, "grey", "YAW TRIM", ("L", "R"))
toggle("sas_test", 66, 64, "SAS MONITOR TEST", ["L", "OFF", "R"], 1, side=True, spring=(0, 1, 2), size=2.4); text(66, 48, "MONITOR", 2.3); text(66, 51.5, "TEST", 2.3)
lamp("TO_TRIM", 105, 50, 22, 8, "TAKEOFF TRIM", (.2, 1, .35), "Takeoff trim set", 2.2); button("to_trim", 105, 67, "T/O TRIM: hold to centre the trims", 9, 9, None, None, "round", (60, 60, 60), lab="T/O TRIM")
console("iff", LOX, 130, 140, y, "IFF transponder"); y -= .141
rotary("iff_code", 28, 26, "IFF MODE 4 CODE", ["ZERO", "B", "A", "HOLD"], 1, 0, 40, 10, "black", size=2.3); text(28, 6, "CODE", 2.4)
lamp("IFF_REPLY", 57, 24, 12, 9, "REPLY", (.2, 1, .35)); lamp("IFF_TEST", 77, 24, 12, 9, "TEST", (.2, 1, .35), "IFF test"); text(57, 14, "REPLY", 2.3); text(77, 14, "TEST", 2.3); line((67, 6), (67, 40), (24, 40), (24, 122))
rotary("iff_master", 105, 26, "IFF MASTER", ["OFF", "STBY", "LOW", "NORM", "EMER"], 0, 0, -45, 10, "black", size=2.2); text(105, 6, "MASTER", 2.4)
toggle("iff_audio", 13, 60, "IFF MODE 4 reply: AUDIO / OUT / LIGHT", ["AUDIO", "OUT", "LIGHT"], 0, size=2.1)
for _k, _s in enumerate(("M-1", "M-2", "M-3/A", "M-C")):
    toggle(f"iff_m{_k}", 34 + _k * 20, 60, f"IFF mode {_s}", ["TEST", "ON", "OUT"], 1, hide=True); text(34 + _k * 20, 50, _s, 2.2); text(34 + _k * 20, 70, "OUT", 2.2)
bracket(32, 96, 45, 2, "TEST", 2.2); text(44, 60, "ON", 2.1); text(84, 60, "ON", 2.1)
toggle("iff_rad", 116, 60, "IFF RADIATION TEST / OUT / MONITOR", ["RAD TEST", "OUT", "MON"], 1, spring=(0, 1), size=2.1)
toggle("iff_m4", 13, 104, "IFF MODE 4", ["ON", "OUT"], lab="MODE 4", size=2.2)
drum("iff_1", 38, 112, 2, "IFF MODE 1 code", "iff1", 6, 9, True, "33", "01234567"); drum("iff_3", 74, 112, 4, "IFF MODE 3/A code", "iff3", 6, 9, True, "1200", "01234567"); bracket(30, 46, 98, 3, "MODE 1", 2.1); bracket(56, 92, 98, 3, "MODE 3/A", 2.2)
toggle("iff_ident", 112, 100, "IFF IDENT", ["IDENT", "OUT", "MIC"], 1, spring=(0, 1), size=2.2); text(123, 34, "I\nF\nF", 2.6)
console("efcp", LOX, 130, 132, y, "Emergency flight control"); y -= .133
hazard(_p, (65, 46, 124, 3), (43, 24, 3, 42), (65, 91, 124, 3), (65, 68, 3, 43), (57, 111, 3, 40))
toggle("sb_emer", 23, 28, "SPEED BRAKE emergency retract", ["RETR", "NORM"], hide=True); text(23, 11, "SPD BK", 2.3); text(23, 15, "EMER RETR", 2.3); line((35, 35), (35, 19), (33.6, 22)); line((35, 19), (36.4, 22))
toggle("trim_ovrd", 62, 28, "PITCH/ROLL TRIM override", ["NORM", "EMER"], 0, hide=True, tip="red"); text(62, 8.5, "PITCH/ROLL TRIM", 2.1); text(62, 17, "NORM", 2.2); text(62, 40, "EMER OVERRIDE", 2.1)
item("hat", "trim_emer", 102, 26, "Emergency TRIM: tap the side to trim", pos=["C", "NOSE DN", "R WING", "NOSE UP", "L WING"], start=0); text(102, 9.5, "NOSE DN", 2.1); text(102, 41, "NOSE UP", 2.1); text(86, 26, "L\nWING\nDN", 2); text(118, 26, "R\nWING\nDN", 2)
toggle("ail_jam", 35, 73, "AILERON emergency disengage", ["LEFT", "OFF", "RIGHT"], 1, side=True, hide=True); text(35, 55, "AILERON\nEMER\nDISENGAGE", 2.2); text(26, 67, "L", 2.4); text(44, 67, "R", 2.4); lamp("AIL_JAM_L", 14, 72, 11, 16, "L\nAIL", (1, .55, .08), "Left aileron jam"); lamp("AIL_JAM_R", 56, 72, 11, 16, "R\nAIL", (1, .55, .08), "Right aileron jam")
toggle("elev_jam", 95, 73, "ELEVATOR emergency disengage", ["LEFT", "OFF", "RIGHT"], 1, side=True, hide=True); text(95, 55, "ELEVATOR\nEMER\nDISENGAGE", 2.2); text(86, 67, "L", 2.4); text(104, 67, "R", 2.4); lamp("ELEV_JAM_L", 75, 72, 11, 16, "L\nELEV", (1, .55, .08), "Left elevator jam"); lamp("ELEV_JAM_R", 116, 72, 11, 16, "R\nELEV", (1, .55, .08), "Right elevator jam")
toggle("flap_emer", 30, 114, "FLAP emergency retract", ["EMER RETR", "NORM"], hide=True); text(30, 97, "FLAP", 2.3); text(30, 101, "EMER RETR", 2.3); line((44, 121), (44, 105), (42.6, 108)); line((44, 105), (45.4, 108))
toggle("mrfcs", 92, 112, "FLIGHT CONTROL mode: manual reversion", ["NORM", "MAN REVERSION"], 0, hide=True); text(92, 97, "FLT CONT", 2.3); text(92, 101, "NORM", 2.3); text(92, 124, "MAN REVERSION", 2.2)
console("intercom", LOX, 130, 96, y, "Intercom"); y -= .097
for _k, (_i, _s) in enumerate((("int", "INT"), ("fm", "FM"), ("uhf", "UHF"), ("vhf", "VHF"), ("aim", "AIM"), ("iff", "IFF"), ("ils", "ILS"), ("tcn", "TCN"))):
    _u, _v = (20 if _k < 4 else 31) + (_k % 4) * 23.5, 13 if _k < 4 else 37
    knob("ic_" + _i, _u, _v, f"Intercom volume: {_s}", .7, 5.2, "black", ends=None); text(_u, _v + (10.5 if _k < 4 else -9), _s, 2.4)
toggle("ic_hm", 12, 50, "HOT MIC", ["HM", "OFF"], size=2.3)
knob("ic_vol", 24, 78, "Intercom master volume", .8, 8.5, "black", ends=None); text(24, 66, "VOL", 2.5)
rotary("ic_sel", 62, 70, "Intercom: transmit on", ["INT", "FM", "VHF", "HF", ""], 2, 0, 32, 14, "black", size=2.7)
toggle("ic_call", 103, 70, "Intercom CALL", ["CALL", ""], 1, side=True, hide=True, spring=(0, 1)); text(103, 60, "CALL", 2.6); text(123, 48, "I\nN\nT\nE\nR", 2.6)
console("stall", LOX, 130, 44, y, "Stall warning"); y -= .045
knob("stall_vol", 42, 24, "Stall warning volume", .8, 7, "grey", None, None); knob("peak_vol", 86, 24, "Peak performance tone volume", .8, 7, "grey", None, None); text(40, 9, "STALL", 2.4); text(64, 9, "- VOL -", 2.4); text(90, 9, "PEAK PRFM", 2.4)
console("antenna", LOX, 130, 60, y, name="Antenna select"); y -= .061
text(65, 7, "ANTENNA SELECT", 2.6)
toggle("ant_iff", 22, 33, "IFF antenna", ["UPPER", "BOTH", "LOWER"], 1, lab="IFF", size=2.2); toggle("ant_uhf", 65, 33, "UHF antenna", ["UPPER", "AUTO", "LOWER"], 1, lab="UHF", size=2.2); toggle("ant_egi", 106, 33, "TACAN antenna", ["UPPER", "BOTH", "LOWER"], 1, lab="TACAN", size=2.2)
console("anti_g", LOX, 130, 60, y, "Ground safety and anti-G suit"); y -= .061
toggle("gnd_safety", 96, 32, "ARMAMENT GROUND SAFETY OVERRIDE", ["O/RIDE", "SAFE"], lab="ARM GND SAFETY", size=2.2, tip="guard")
button("g_suit", 34, 30, "ANTI-G SUIT TEST: hold to inflate the suit", 13, 13, None, None, "round", (60, 60, 60)); text(34, 16, "TEST", 2.3); text(34, 45, "ANTI-G SUIT", 2.4)

# --- RIGHT CONSOLE -----------------------------------------------------------------------------------
CAUTION = [("ENG START\nCYCLE", "L-HYD\nPRESS", "R-HYD\nPRESS", "GUN\nUNSAFE"), ("ANTI-\nSKID", "L-HYD\nRES", "R-HYD\nRES", "OXY\nLOW"), ("ELEV\nDISENG", "", "SEAT NOT\nARMED", "BLEED AIR\nLEAK"),
           ("AIL\nDISENG", "L-AIL\nTAB", "R-AIL\nTAB", "SERVICE\nAIR HOT"), ("PITCH\nSAS", "L-ENG\nHOT", "R-ENG\nHOT", "WINDSHIELD\nHOT"), ("YAW\nSAS", "L-ENG\nOIL PRESS", "R-ENG\nOIL PRESS", ""),
           ("", "L-MAIN\nPUMP", "R-MAIN\nPUMP", "INU AIR\nHOT"), ("", "L-WING\nPUMP", "R-WING\nPUMP", "HARS"), ("IFF\nMODE-4", "L-MAIN\nFUEL LOW", "R-MAIN\nFUEL LOW", "L-R TKS\nUNEQUAL"),
           ("", "L-FUEL\nPRESS", "R-FUEL\nPRESS", "INERTIAL\nNAV"), ("STALL\nSYS", "L-CONV", "R-CONV", "CADC"), ("APU\nGEN", "L-GEN", "R-GEN", "INST\nINV")]
panel("caution", 158, 212, (.2765, -.012, .454), 28.6, name="Caution lights", base=(33, 34, 36))
for _r_, _row in enumerate(CAUTION):
    for _c_, _s in enumerate(_row):
        lamp("C_" + (_s.replace("-\n", "_").replace("\n", "_").replace("-", "_").replace(" ", "_") or f"SPARE_{_r_}_{_c_}"), 33.5 + _c_ * 30.4, 22 + _r_ * 15.2, 29, 13.8, _s, (1, .5, .04), size=2.9)
panel("blank_r", 158, 64, (.2765, -.2, .3515), 28.6)
y = -.262
console("ecm", RX, 146, 56, y, "ECM pod"); y -= .057
rotary("ecm_mode", 26, 30, "ECM pod mode", ["OFF", "STBY", "OPR"], 0, -60, 60, 9, "black", size=2.4); text(12, 50, "ECM", 2.6)
lamp("ECM_STBY", 66, 18, 19, 9, "STBY", (1, .6, .1)); lamp("ECM_XMIT", 92, 18, 19, 9, "XMIT", (.2, 1, .35)); lamp("ECM_FAIL", 118, 18, 19, 9, "FAIL", (1, .15, .08))
button("ecm_bit", 79, 38, "ECM pod self test", 10, 8, "BIT", None); knob("ecm_dim", 118, 38, "ECM lamp brightness", .8, 5, "grey", ends=None); text(118, 49, "DIM", 2.2)
console("ins", RX, 146, 152, y, "Inertial navigation"); y -= .153
item("screen", "ins", 73, 20, "INS display", r=2, w=112, h=24, round=False)
rotary("ins_mode", 28, 62, "INS mode", ["OFF", "FAST", "NORM", "NAV", "ATT"], 0, -90, 45, 9, lab="MODE", size=2.3)
rotary("ins_disp", 28, 112, "INS display", ["WIND", "POS", "DEST", "STEER", "TEST"], 1, -90, 45, 9, lab="DISPLAY", size=2.3)
for _k, _s in enumerate(("1", "2", "3", "4", "5", "6", "7", "8", "9", "CLR", "0", "ENT")):
    button("ins_k" + _s.lower(), 72 + (_k % 3) * 18, 54 + (_k // 3) * 19, "INS key " + _s, 14, 14, _s, None, col=(44, 46, 48))
drum("ins_dest", 73, 137, 1, "INS destination", "ins_dest_sel", 7, 10, True, "1"); text(88, 137, "DEST", 2.4)
lamp("INS_READY", 130, 54, 16, 9, "READY", (.2, 1, .35)); lamp("INS_WARN", 130, 70, 16, 9, "WARN", (1, .15, .08))
console("ale40", RX, 146, 62, y, "Chaff and flares (ALE-40)"); y -= .063
drum("chaff", 24, 18, 2, "Chaff left", "chaff", 5.5, 8); text(24, 9, "CHAFF", 2.4); drum("flare", 58, 18, 2, "Flares left", "flare", 5.5, 8); text(58, 9, "FLARE", 2.4)
rotary("ale_mode", 102, 32, "Dispenser mode", ["OFF", "STBY", "MAN", "SEMI", "AUTO"], 0, -90, 45, 8, "black", size=2.3)
toggle("ale_chaff", 24, 42, "Chaff select", ["ON", "OFF"], size=2.2); toggle("ale_flare", 58, 42, "Flare select", ["ON", "OFF"], size=2.2)
console("ils", RX, 146, 50, y, "ILS"); y -= .051
drum("ils_f", 73, 25, 5, "ILS frequency, MHz x100", "ils_f", 6, 9); text(73, 11, "ILS", 3)
rotary("ils_pwr", 20, 26, "ILS power", ["PWR", "OFF"], 1, 0, -50, 7, "black", size=2.3); rotary("ils_mhz", 44, 26, "ILS frequency: MHz", [str(108 + k) for k in range(4)], 0, -60, 40, 7, "grey", hide=True)
rotary("ils_khz", 102, 26, "ILS frequency: kHz", ["10", "15", "30", "35", "50", "55", "70", "75", "90", "95"], 0, 0, 36, 7, "grey", hide=True); knob("ils_vol", 126, 26, "ILS volume", .6, 7, "black", ends=None); text(126, 13, "VOL", 2.3)
console("tacan", RX, 146, 70, y, "TACAN"); y -= .071
drum("tcn", 50, 19, 3, "TACAN channel", "tcn_ch", 7, 11); text(7, 34, "T\nA\nC\nA\nN", 2.4); text(50, 7.5, "CHANNEL", 2.4); toggle("tcn_xy", 74, 19, "TACAN X / Y", ["X", "Y"], 0, size=2.4, gap=8); line((40, 28), (27, 38)); line((57, 28), (69, 38))
rotary("tcn_tens", 25, 49, "TACAN channel: tens", [str(k) for k in range(13)], 2, 0, 27, 8, "black", hide=True); rotary("tcn_ones", 73, 49, "TACAN channel: ones", [str(k) for k in range(10)], 5, 0, 36, 8, "black", hide=True)
button("tcn_test", 49, 43, "TACAN TEST: hold", 7, 7, None, None, "round", (24, 24, 24)); text(49, 51, "TEST", 2.3); lamp("TCN_TEST", 49, 59, 7, 7, "", (1, .15, .08), "TACAN test")
rotary("tcn_mode", 112, 46, "TACAN mode", ["OFF", "REC", "T/R", "AA REC", "AA TR"], 0, -72, 36, 9, "black", size=2.1); knob("tcn_vol", 100, 17, "TACAN volume", .6, 5.5, "black", ends=None); text(100, 7.5, "VOL", 2.3)
console("hars", RX, 146, 74, y, "Heading and attitude (HARS)"); y -= .075
text(7, 34, "C\nO\nM\nP", 2.4)
knob("hars_hdg", 32, 50, "HARS heading: turn to set, in free gyro", .5, 8, "black", None, ("-", "+")); text(32, 36, "HDG", 2.4)
dial("hars_syn", 56, 18, 11, "HARS compass match: middle is good", ((-15, -50), (15, 50)), {-15: "SYN", 15: "IND"}, 0, 15, ())
toggle("hars_var", 66, 52, "Magnetic variation", ["+15", "0", "-15"], 1, lab="MAG VAR", size=2.1)
toggle("hars_mode", 94, 21, "HARS mode", ["SLAVE", "DG"], 0, size=2.3); toggle("hars_hem", 94, 54, "HARS hemisphere", ["N", "S"], 0, size=2.3)
rotary("hars_lat", 122, 34, "HARS latitude", ["0", "15", "30", "45", "60", "75", "90"], 2, -108, 36, 8, "black", size=2.1); text(122, 15, "LAT", 2.4)

# outer column
panel("canopy", 130, 250, (ROX, -.005, .456), SL, name="Canopy")
line((14, 14), (72, 14), (72, 88), (14, 88), (14, 14))
item("lever", "canopy", 36, 54, "CANOPY switch: OPEN / HOLD / CLOSE", pos=["OPEN", "HOLD", "CLOSE"], start=0, look="canopy", swing=(24, 0, -24), flat=True)
text(43, 21, "CANOPY", 2.8); text(62, 35, "OPEN", 2.5); text(62, 54, "HOLD", 2.5); text(62, 73, "CLOSE", 2.5)
button("ladder", 28, 128, "BOARDING LADDER: let it down", 13, 13, None, None, "round", (190, 25, 25)); text(28, 113, "EXTEND BOARDING", 2.2); text(28, 116.5, "LADDER", 2.2)
item("pull", "canopy_jett", 96, 128, "CANOPY JETTISON handle: pull twice", look="bar", travel=.03, start=0, pos=["IN", "PULLED"]); text(96, 182, "PULL TO JETTISON", 2.4)
item("pull", "canopy_diseng", 65, 204, "CANOPY ACTUATOR DISENGAGE: pull", look="tee_s", travel=.03, start=0, pos=["ENGAGED", "DISENG"]); text(65, 226, "CANOPY ACTR DISENGAGE", 2.3)
panel("elec", 130, 118, (ROX, -.2371, .3579), SL, name="Electrical power")
text(7, 50, "E\nL\nE\nC\n \nP\nW\nR", 2.6)
toggle("apu_gen", 30, 34, "APU GENERATOR", ["PWR", "OFF/RESET"], lab="APU GEN", size=2.3); toggle("inverter", 66, 34, "INVERTER", ["STBY", "OFF", "TEST"], 1, lab="INVERTER", size=2.3); toggle("emer_flood", 104, 34, "EMERGENCY FLOOD light", ["ON", "OFF"], lab="EMER FLOOD", size=2.3)
bracket(22, 74, 62, 3, "AC GEN PWR"); toggle("gen_l", 30, 82, "LEFT AC GENERATOR", ["L", "OFF/RESET"], 0, hide=True); toggle("gen_r", 66, 82, "RIGHT AC GENERATOR", ["R", "OFF/RESET"], 0, hide=True); text(30, 71, "L", 2.5); text(66, 71, "R", 2.5); text(48, 94, "OFF/RESET", 2.4)
toggle("battery", 104, 82, "BATTERY", ["PWR", "OFF"], lab="BATTERY", size=2.3)
y = YC - .003
console("oxygen", ROX, 130, 78, y, "Oxygen regulator"); y -= .079
text(48, 7, "OXYGEN REGULATOR", 2.7); text(48, 11, "PRESSURE DEMAND", 2.1)
lamp("OXY_FLOW", 28, 23, 15, 8, "", (.95, .95, .9), "Oxygen flow blinker"); text(28, 31, "FLOW", 2.3); dial("oxy_psi", 104, 21, 15, "Oxygen pressure, psi x100", ((0, 225), (5, 495)), {k: str(k) for k in range(6)}, .5, 1, ("PSI",))
toggle("oxy_emer", 24, 55, "Oxygen EMERGENCY", ["EMERGENCY", "NORMAL", "TEST"], 1, size=2.2, tip="red", hide=True); text(31, 48, "EMERGENCY", 2, anchor="lm"); text(31, 55, "NORMAL", 2, anchor="lm"); text(31, 62, "TEST MASK", 2, anchor="lm")
toggle("oxy_dil", 66, 55, "Oxygen DILUTER", ["100%", "NORM"], 1, tip="wide", hide=True); text(73, 48, "100%", 2, anchor="lm"); text(73, 62, "NORMAL", 2, anchor="lm")
toggle("oxy_sup", 108, 55, "Oxygen SUPPLY", ["ON", "OFF"], 1, tip="green", size=2.3); text(94, 55, "SUPPLY", 2.1)
console("env", ROX, 130, 202, y, "Environment control"); y -= .203
text(6, 90, "E\nN\nV\nI\nR\nO\nN\nM\nE\nN\nT", 2.3)
dial("oxy_qty", 36, 24, 18, "Liquid oxygen, litres", ((0, 270), (5, 480)), {k: str(k) for k in range(6)}, .5, 1, ("LIQUID", "OXYGEN"))
button("oxy_test", 76, 30, "Oxygen indicator TEST", 8, 8, None, None, "round", (24, 24, 24)); text(76, 18, "OXY IND", 2.3); text(76, 21.5, "TEST", 2.3)
line((12, 86), (12, 48), (120, 48), (120, 86), (92, 86)); line((12, 86), (40, 86)); text(66, 48, " CLEAR VISION ", 2.4, "box")
toggle("defog", 25, 69, "WINDSHIELD DEFOG/DEICE", ["ON", "OFF"], hide=True); text(25, 53, "WINDSHIELD", 2.1); text(25, 56.5, "DEFOG/DEICE", 2.1); text(25, 80, "OFF", 2.2)
knob("air_flow", 66, 72, "CANOPY DEFOG flow", .4, 12, "grey", None, None); text(66, 53, "CANOPY DEFOG", 2.2); text(48, 62, "OFF", 2.2); text(84, 62, "MAX", 2.2)
toggle("rain", 106, 69, "WINDSHIELD RAIN REMOVAL / WASH", ["RAIN", "OFF", "WASH"], 1, hide=True); text(106, 53, "WINDSHIELD", 2.1); text(106, 56.5, "RAIN REMOVE", 2.1); text(106, 80, "WASH", 2.2)
toggle("pitot", 25, 105, "PITOT HEAT", ["PITOT\nHEAT", "OFF"], size=2.2, gap=10); toggle("bleed", 106, 105, "BLEED AIR", ["BLEED\nAIR", "OFF"], 0, size=2.2, gap=10)
dial("cabin_alt", 66, 114, 20, "Cabin pressure altitude, ft x1000", ((0, 200), (50, 520)), {0: "0", 10: "10", 20: "20", 30: "30", 40: "40", 50: "50"}, 2, 10, ("CABIN",))
line((12, 196), (12, 124), (42, 124)); line((90, 124), (122, 124), (122, 196)); text(66, 142, " CABIN AIR COND ", 2.3, "box")
toggle("temp_press", 25, 144, "TEMP / PRESS", ["NORM", "DUMP", "RAM"], 0, size=2.2); text(25, 130, "TEMP/PRESS", 2.2)
toggle("main_air", 106, 144, "MAIN AIR SUPPLY", ["SUPPLY", "OFF"], 0, size=2.2); text(106, 130, "MAIN AIR", 2.2)
knob("flow_lvl", 30, 179, "Cabin air FLOW LEVEL", .5, 8.5, "grey", None, ("LO", "MAX")); text(30, 165, "FLOW LEVEL", 2.2)
rotary("ac_mode", 66, 178, "AIR CONDITIONER", ["MAN", "AUTO", "COLD", "HOT"], 1, -60, 40, 6, lab="OPER", size=2.1)
knob("cabin_temp", 102, 179, "Cabin TEMPERATURE LEVEL", .4, 8.5, "grey", None, ("C", "H")); text(102, 165, "TEMP LEVEL", 2.2)
console("lighting", ROX, 130, 184, y, "Lighting"); y -= .185
text(7, 22, "E\nX\nT", 2.4); text(7, 100, "I\nN\nT\nR", 2.4); line((12, 50), (124, 50))
toggle("lt_pos", 26, 28, "POSITION lights", ["FLASH", "OFF", "STEADY"], 1, lab="POSITION", size=2.2); knob("lt_form", 65, 28, "FORMATION lights", 0, 7, "grey", "FORMATION"); toggle("lt_anti", 106, 28, "ANTI-COLLISION lights", ["ON", "OFF"], lab="ANTI-COLL", size=2.2)
knob("lt_eng", 28, 72, "ENGINE INSTRUMENT lights", 0, 7, "grey", "ENG INST"); toggle("lt_nose", 65, 72, "NOSE ILLUMINATION light", ["NOSE", "OFF"], size=2.2); knob("lt_aux", 102, 72, "AUXILIARY INSTRUMENT lights", 0, 7, "grey", "AUX INST")
toggle("lt_sig", 26, 114, "SIGNAL LIGHTS", ["BRT", "DIM"], 0, lab="SIG LTS", size=2.2); knob("lt_flt", 65, 112, "FLIGHT INSTRUMENT lights", 0, 7, "grey", "FLT INST"); toggle("lt_accel", 104, 114, "ACCELEROMETER and COMPASS lights", ["ON", "OFF"], lab="ACCEL/COMP", size=2.2)
knob("lt_flood", 34, 152, "FLOOD lights", 0, 7, "grey", "FLOOD"); knob("lt_con", 94, 152, "CONSOLE lights", 0, 7, "grey", "CONSOLE"); text(65, 176, "LIGHTS", 2.8)

# --- SEAT AND SIDEWALL ---------------------------------------------------------------------------------
panel("seat_sw", 62, 58, (-.572, .012, .548), 80, name="Seat"); text(31, 10, "SEAT", 2.7)
toggle("seat_adj", 31, 30, "SEAT height", ["UP", "OFF", "DOWN"], 1, spring=(0, 1, 2), size=2.5, tip="wide")

panel("seat_l", 38, 170, (-.2715, -.455, .322), 0, base=(120, 132, 144), name="Seat")
item("lever", "seat_arm", 19, 48, "EJECTION SEAT safety lever: ARMED / SAFE", pos=["ARMED", "SAFE"], start=1, look="seat_arm", swing=(0, 38), flat=True)
item("lever", "harness", 19, 140, "SHOULDER HARNESS lever: LOCKED / AUTO", pos=["LOCKED", "AUTO"], start=1, look="ball", swing=(20, -20), flat=True); text(19, 112, "HARNESS", 2.4, "dark"); text(19, 164, "LOCK FWD", 2.2, "dark")

# --- WINDSHIELD BOW -------------------------------------------------------------------------------------
panel("accel_pl", 62, 62, (-.205, .125, 1.150), 84, name="G meter", light="ACCEL")
dial("gmeter", 31, 31, 25, "Accelerometer, G", ((-5, 105), (0, 240), (1, 267), (10, 465)), {-4: "4", -2: "2", 0: "0", 2: "2", 4: "4", 6: "6", 8: "8"}, 1, 2, ("G UNITS",))
item("needle", "g_max", 31, 31, "Highest G", r=25, length=.7, look="small", cal=((-5, 105), (0, 240), (1, 267), (10, 465)), drive="g_max")
button("g_reset", 8, 56, "Accelerometer PUSH TO SET", 6, 6, None, None, "round", (60, 60, 60))
panel("indexer", 34, 62, (-.190, .150, 1.078), 84, name="AoA indexer", base=(18, 18, 19))
lamp("AOA_HIGH", 17, 13, 22, 14, "V", (1, .15, .08), "Angle of attack: too slow", 11); lamp("AOA_OK", 17, 31, 22, 14, "O", (.2, 1, .35), "Angle of attack: on speed", 11); lamp("AOA_LOW", 17, 49, 22, 14, "^", (1, .75, .1), "Angle of attack: too fast", 14)
panel("compass_pl", 62, 58, (.143, .125, 1.150), 84, name="Standby compass", light="ACCEL")
item("compass", "compass", 31, 27, "Standby compass", r=22, drive="hdg"); text(31, 53, "STBY COMPASS", 2.3)
panel("aar", 50, 52, (.149, .150, 1.078), 84, name="Refuel status", base=(18, 18, 19))
lamp("AAR_READY", 25, 11, 42, 12, "READY", (.2, 1, .35), size=4); lamp("AAR_LATCHED", 25, 26, 42, 12, "LATCHED", (1, .75, .1), size=4); lamp("AAR_DISC", 25, 41, 42, 12, "DISCONNECT", (1, .3, .08), size=4)

LIGHTS = ["", "ENG INST", "FLT INST", "AUX INST", "CONSOLE", "ARMT", "ACCEL"]

if __name__ == "__main__":
    kinds = {}
    ids = set()
    for p in PANELS:
        for i in p["items"]:
            kinds[i["kind"]] = kinds.get(i["kind"], 0) + 1
            assert i["id"] not in ids, i["id"]
            ids.add(i["id"])
    print(len(PANELS), "panels", kinds, sum(kinds.values()))

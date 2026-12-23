"""The labels, gauges and switch panels inside the M1A1, drawn into one texture (panels.png).

NAMES[name] is the part of the picture that belongs to that panel, as (u0, v0, u1, v1).
Wording follows the photographs in the project's reference folder and the crew procedure guides.
"""
import math
from PIL import Image, ImageDraw, ImageFont

SIZE = 1024
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
WHITE, INK, BLACK, GREY = (222, 221, 210), (32, 32, 32), (26, 27, 28), (90, 92, 92)
RECTS = {  # x, y, w, h in pixels
    "driver_alert": (0, 0, 640, 104), "gauge_psi": (648, 0, 180, 180), "danger": (836, 0, 120, 160),
    "gps_right": (0, 112, 300, 420), "ccp": (308, 112, 332, 300), "tcp": (648, 190, 370, 260),
    "driver_gauges": (0, 540, 420, 300), "driver_master": (430, 460, 560, 260), "loader": (430, 730, 330, 210),
    "laser_guard": (770, 730, 90, 120), "helmet": (870, 730, 140, 44), "caution": (870, 784, 140, 60),
    "manual": (770, 860, 240, 40), "min_level": (0, 850, 300, 90), "round_a": (310, 850, 110, 110),
    "InLamp": (964, 4, 26, 26), "InLampBlue": (964, 36, 26, 26), "InAmber": (964, 68, 26, 26),
    "radio": (0, 944, 300, 80), "ammo": (430, 946, 330, 70), "plate": (770, 910, 240, 100),
}
NAMES = {k: (x / SIZE, 1 - (y + h) / SIZE, (x + w) / SIZE, 1 - y / SIZE) for k, (x, y, w, h) in RECTS.items()}


def draw(path):
    im = Image.new("RGB", (SIZE, SIZE), (60, 60, 60))
    d = ImageDraw.Draw(im)
    f = lambda s: ImageFont.truetype(FONT, s)

    def base(n, col, edge=GREY):
        x, y, w, h = RECTS[n]
        d.rectangle((x, y, x + w - 1, y + h - 1), fill=col, outline=edge, width=3)
        for a in (x + 9, x + w - 10):
            for b in (y + 9, y + h - 10):
                d.ellipse((a - 4, b - 4, a + 4, b + 4), fill=(120, 120, 116), outline=(60, 60, 60))
        return x, y, w, h

    def txt(x, y, s, size=11, col=INK, anchor="mm"):
        d.text((x, y), s, font=f(size), fill=col, anchor=anchor)

    def lamp(x, y, r, col, lit=False):
        d.ellipse((x - r - 3, y - r - 3, x + r + 3, y + r + 3), fill=(70, 70, 70))
        d.ellipse((x - r, y - r, x + r, y + r), fill=col if lit else tuple(c // 3 + 10 for c in col))
        d.ellipse((x - r // 2, y - r // 2, x, y), fill=tuple(min(255, c + 60) for c in (col if lit else tuple(c // 2 for c in col))))

    def toggle(x, y, up=True):
        d.ellipse((x - 9, y - 9, x + 9, y + 9), fill=(110, 110, 108), outline=(40, 40, 40))
        d.line((x, y, x, y - 15 if up else y + 15), fill=(205, 205, 200), width=7)

    def knob(x, y, r, a=0):
        d.ellipse((x - r, y - r, x + r, y + r), fill=(20, 20, 20), outline=(80, 80, 80), width=2)
        d.line((x, y, x + r * math.sin(a), y - r * math.cos(a)), fill=(230, 230, 230), width=3)

    def key(x, y, w, h, s, col=(196, 196, 186)):
        d.rounded_rectangle((x, y, x + w, y + h), 4, fill=col, outline=(20, 20, 20), width=2)
        txt(x + w / 2, y + h / 2, s, 10 if len(s) > 2 else 15)

    def dial(cx, cy, r, lo, hi, n, val, label, face=BLACK, ink=(235, 235, 230)):
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(120, 120, 116))
        d.ellipse((cx - r + 6, cy - r + 6, cx + r - 6, cy + r - 6), fill=face)
        for k in range(n * 5 + 1):
            a = math.radians(-135 + 270 * k / (n * 5))
            r1 = r - (22 if k % 5 == 0 else 15)
            d.line((cx + math.sin(a) * r1, cy - math.cos(a) * r1, cx + math.sin(a) * (r - 9), cy - math.cos(a) * (r - 9)), fill=ink, width=3 if k % 5 == 0 else 1)
            if k % 5 == 0:
                txt(cx + math.sin(a) * (r - 33), cy - math.cos(a) * (r - 33), str(int(lo + (hi - lo) * k / (n * 5))), max(9, r // 8), ink)
        txt(cx, cy + r * .45, label, max(9, r // 8), ink)
        a = math.radians(-135 + 270 * val)
        d.line((cx - math.sin(a) * r * .15, cy + math.cos(a) * r * .15, cx + math.sin(a) * r * .72, cy - math.cos(a) * r * .72), fill=(255, 250, 235), width=4)
        d.ellipse((cx - 6, cy - 6, cx + 6, cy + 6), fill=(60, 60, 60))

    for n, c in (("InLamp", (255, 246, 220)), ("InLampBlue", (110, 170, 255)), ("InAmber", (255, 180, 40))):
        x, y, w, h = RECTS[n]
        d.rectangle((x - 4, y - 4, x + w + 4, y + h + 4), fill=c)
    # driver's alert panel, above the steering bar
    x, y, w, h = base("driver_alert", WHITE)
    for k, (a, b, c) in enumerate((("G/T DRIVE ACTIVE", "HATCH OPEN", (255, 90, 20)), ("MASTER", "CAUTION", (255, 190, 30)), ("PANEL DIM", "", None), ("RESET", "", None), ("MASTER", "WARNING", (190, 20, 25)))):
        cx = x + (78, 212, 330, 440, 556)[k]
        txt(cx, y + 20, a, 13)
        txt(cx, y + 86, b, 13)
        if c:
            lamp(cx, y + 52, 15, c, k == 1)
        else:
            d.regular_polygon((cx, y + 52, 23), 6, fill=(60, 60, 58))
            d.ellipse((cx - 11, y + 41, cx + 11, y + 63), fill=(20, 20, 20))
    for sx in (150, 274, 385, 496):
        d.line((x + sx, y + 8, x + sx, y + h - 8), fill=(120, 120, 120), width=1)
    # hydraulic pressure gauge
    x, y, w, h = RECTS["gauge_psi"]
    d.rectangle((x, y, x + w, y + h), fill=WHITE)
    dial(x + 90, y + 90, 86, 0, 3000, 6, .54, "PSI")
    # laser warning
    x, y, w, h = base("danger", (240, 240, 236))
    d.rounded_rectangle((x + 8, y + 8, x + w - 8, y + 42), 12, fill=(200, 20, 30))
    txt(x + w / 2, y + 25, "DANGER", 20, (255, 255, 255))
    for k in range(12):
        a = k * math.tau / 12
        d.line((x + 60, y + 88, x + 60 + math.cos(a) * 32, y + 88 + math.sin(a) * 32), fill=(200, 20, 30), width=4)
    txt(x + 60, y + 132, "LASER RADIATION", 10)
    txt(x + 60, y + 146, "AVOID EXPOSURE", 9)
    # gunner's primary sight, right-hand control panel
    x, y, w, h = base("gps_right", BLACK)
    L = (215, 215, 205)
    txt(x + 75, y + 26, "PANEL LIGHTS", 12, L); knob(x + 75, y + 62, 20, .8)
    txt(x + 215, y + 26, "FIRE CONTROL MODE", 11, L); toggle(x + 215, y + 66)
    txt(x + 215, y + 92, "NORMAL  EMERG  MAN", 9, L)
    txt(x + 75, y + 112, "DEFROSTER", 11, L); toggle(x + 75, y + 142, False)
    txt(x + 215, y + 112, "GUN SELECT", 11, L); knob(x + 215, y + 150, 22, 0); txt(x + 215, y + 184, "MAIN  TRIGGER SAFE  COAX", 9, L)
    txt(x + 75, y + 184, "RETICLE", 11, L); knob(x + 75, y + 214, 17, -.5)
    txt(x + 215, y + 214, "AMMO SELECT", 11, L); knob(x + 215, y + 254, 25, -.8); txt(x + 215, y + 292, "SABOT HEAT MPAT STAFF", 9, L)
    for k, (s, c) in enumerate((("READY", (40, 230, 80)), ("FAULT", (255, 160, 20)), ("RANGE", (40, 230, 80)))):
        lamp(x + 40 + k * 40, y + 272, 9, c, k != 1); txt(x + 40 + k * 40, y + 292, s, 8, L)
    txt(x + 75, y + 326, "THERMAL MODE", 11, L); knob(x + 75, y + 364, 24, .6); txt(x + 75, y + 400, "OFF  STBY  ON", 9, L)
    txt(x + 215, y + 326, "THERMAL MAGNIFICATION", 9, L); toggle(x + 215, y + 364); txt(x + 215, y + 400, "10X      3X", 10, L)
    # computer control panel
    x, y, w, h = base("ccp", (70, 74, 70))
    d.rectangle((x + 20, y + 20, x + w - 20, y + 66), fill=(12, 14, 12), outline=(0, 0, 0), width=2)
    d.text((x + 34, y + 25), "0000.0", font=f(32), fill=(255, 60, 35))
    rows = [("AMMO TEMP", "BARO PRESS", "AIR TEMP", "TUBE WEAR"), ("BATTLE SIGHT", "BORE SIGHT", "ZERO", "MRS"), ("7", "8", "9", "LEAD"), ("4", "5", "6", "CANT"),
            ("1", "2", "3", "WIND"), ("+/-", "0", ".", "ENTER"), ("CLEAR", "RANGE", "TEST", "LOCK")]
    for r, row in enumerate(rows):
        for c, s in enumerate(row):
            key(x + 18 + c * 75, y + 76 + r * 31, 69, 27, s if len(s) < 8 else s.split()[0], (196, 196, 186) if len(s) > 1 else (225, 225, 218))
    # commander's control panel
    x, y, w, h = base("tcp", (66, 70, 67))
    for k, (s, c) in enumerate((("VEHICLE MASTER", (40, 230, 80)), ("TURRET POWER", (40, 230, 80)), ("AUX HYDR", (255, 170, 20)), ("NBC", (255, 170, 20)))):
        cx = x + 54 + k * 88
        d.rounded_rectangle((cx - 34, y + 34, cx + 34, y + 76), 5, fill=(24, 24, 24), outline=(130, 130, 130), width=2)
        lamp(cx, y + 50, 8, c, k < 2); txt(cx, y + 90, s, 8, L); txt(cx, y + 68, "ON" if k < 2 else "OFF", 8, L)
    txt(x + 90, y + 116, "MANUAL RANGE", 10, L)
    d.rectangle((x + 30, y + 126, x + 150, y + 160), fill=(12, 14, 12)); d.text((x + 48, y + 129), "1200", font=f(24), fill=(255, 60, 35))
    toggle(x + 180, y + 144)
    txt(x + 275, y + 116, "GRENADES", 10, L)
    for k, s in enumerate(("SALVO 1", "SALVO 2")):
        d.ellipse((x + 222 + k * 60, y + 128, x + 254 + k * 60, y + 160), fill=(170, 26, 24), outline=(20, 20, 20), width=2); txt(x + 238 + k * 60, y + 172, s, 8, L)
    toggle(x + 345, y + 144); txt(x + 345, y + 172, "SAFE", 8, L)
    for k, s in enumerate(("ENGINE", "FIRE", "LOW AMMO", "LOW FUEL", "FILTER", "CKT BKR")):
        lamp(x + 40 + k * 58, y + 212, 10, (200, 30, 26) if k < 2 else (255, 170, 20)); txt(x + 40 + k * 58, y + 236, s, 8, L)
    # driver's instruments
    x, y, w, h = base("driver_gauges", (58, 61, 58))
    dial(x + 285, y + 120, 100, 0, 60, 6, .0, "MPH")
    dial(x + 95, y + 82, 66, 0, 40, 4, .22, "RPM x100")
    for k, (s, v) in enumerate((("FUEL", .8), ("VOLTS", .6), ("OIL", .5))):
        cx = x + 60 + k * 95 if k < 2 else x + 350
        dial(cx, y + (218 if k < 2 else 256), 44 if k < 2 else 36, 0, 4, 2, v, s)
    txt(x + 285, y + 236, "000417 MI", 13, L)
    # driver's master panel
    x, y, w, h = base("driver_master", (66, 70, 67))
    for k, s in enumerate(("HEATER", "PERISCOPE", "NBC FILTER", "BILGE PUMP", "SMOKE GEN", "LIGHTS")):
        toggle(x + 54 + k * 90, y + 62, k % 2 == 0); txt(x + 54 + k * 90, y + 30, s, 10, L)
    lamp(x + 60, y + 130, 14, (40, 230, 80), True); txt(x + 60, y + 160, "MASTER POWER", 9, L)
    for k, s in enumerate(("START", "TAC IDLE", "SHUTOFF", "STARTER ONLY")):
        cx = x + 170 + k * 95
        d.rounded_rectangle((cx - 28, y + 110, cx + 28, y + 150), 5, fill=((30, 120, 50), (180, 130, 20), (170, 26, 24), (24, 24, 24))[k], outline=(20, 20, 20), width=2)
        txt(cx, y + 164, s, 10, L)
    for k in range(10):
        lamp(x + 40 + k * 44, y + 200, 8, (255, 170, 20) if k % 3 else (200, 30, 26)); txt(x + 40 + k * 44, y + 222, ("ENG", "XMSN", "AIR", "FUEL", "OIL", "BRK", "GEN", "BLWR", "HYD", "NBC")[k], 8, L)
    knob(x + 510, y + 205, 17, .4); txt(x + 510, y + 234, "TEST", 9, L)
    # loader's panel
    x, y, w, h = base("loader", (66, 70, 67))
    txt(x + 85, y + 24, "MAIN GUN STATUS", 11, L)
    lamp(x + 50, y + 60, 14, (230, 40, 30)); txt(x + 50, y + 86, "ARMED", 9, L)
    lamp(x + 120, y + 60, 14, (40, 230, 80), True); txt(x + 120, y + 86, "SAFE", 9, L)
    txt(x + 240, y + 24, "GUN/TURRET DRIVE", 11, L); knob(x + 240, y + 62, 22, -.8); txt(x + 240, y + 98, "POWERED  EL UNCPL  MANUAL", 8, L)
    toggle(x + 60, y + 150); txt(x + 60, y + 180, "TURRET BLOWER", 9, L)
    dial(x + 240, y + 152, 40, 0, 3, 3, .55, "PSI")
    # red laser safety guard
    x, y, w, h = base("laser_guard", (176, 24, 30))
    for k, s in enumerate(("LASER", "SAFETY", "GUARD")):
        txt(x + w / 2, y + 64 + k * 18, s, 12, (250, 240, 235))
    d.ellipse((x + 28, y + 12, x + 62, y + 46), fill=(130, 130, 126), outline=(50, 50, 50), width=3)
    x, y, w, h = RECTS["helmet"]
    d.rectangle((x, y, x + w, y + h), fill=(236, 236, 230), outline=(30, 30, 30), width=3); txt(x + w / 2, y + h / 2, "HELMET", 24)
    x, y, w, h = RECTS["caution"]
    d.rectangle((x, y, x + w, y + h), fill=(236, 150, 20)); d.rectangle((x, y, x + w, y + 22), fill=(20, 20, 20))
    txt(x + w / 2, y + 11, "CAUTION", 15, (236, 150, 20)); txt(x + w / 2, y + 34, "HEARING PROTECTION", 10); txt(x + w / 2, y + 48, "(HELMET) REQUIRED", 10)
    x, y, w, h = RECTS["manual"]
    d.rectangle((x, y, x + w, y + h), fill=(178, 26, 30)); txt(x + w / 2, y + h / 2, "MANUAL FIRING", 22, (250, 240, 235))
    x, y, w, h = RECTS["min_level"]
    d.rectangle((x, y, x + w, y + h), fill=(196, 182, 142)); txt(x + w / 2, y + 28, "MIN LEVEL", 24); d.line((x + 20, y + 60, x + 110, y + 60, x + 130, y + 46, x + 190, y + 60, x + 280, y + 60), fill=INK, width=3)
    # base of a 120 mm round (stub case), as seen in the ready rack
    x, y, w, h = RECTS["round_a"]
    d.rectangle((x, y, x + w, y + h), fill=(24, 24, 24)); d.ellipse((x + 3, y + 3, x + w - 3, y + h - 3), fill=(74, 76, 74), outline=(140, 140, 136), width=4)
    d.ellipse((x + 42, y + 42, x + w - 42, y + h - 42), fill=(150, 140, 100)); txt(x + w / 2, y + 26, "APFSDS-T", 10, (230, 225, 200)); txt(x + w / 2, y + h - 24, "M829A1", 11, (230, 225, 200))
    x, y, w, h = base("radio", (70, 78, 62))
    for k in range(4):
        knob(x + 40 + k * 44, y + 42, 14, k * .9)
    d.rectangle((x + 214, y + 24, x + 284, y + 54), fill=(20, 24, 18)); txt(x + 249, y + 39, "47.500", 14, (120, 220, 120))
    x, y, w, h = base("ammo", (226, 224, 212))
    txt(x + w / 2, y + 26, "7.62 MM COAX AMMO", 20); txt(x + w / 2, y + 50, "CAUTION: LAY BELT FLAT", 12)
    x, y, w, h = base("plate", (30, 30, 30))
    for k, s in enumerate(("SIGHT, GUNNER'S PRIMARY", "TANK, COMBAT, FULL-TRACKED", "120-MM GUN, M1A1")):
        txt(x + w / 2, y + 28 + k * 22, s, 12, L)
    im.save(path)


if __name__ == "__main__":
    import sys
    draw(sys.argv[1])

"""Draws the UH-1B instrument dial atlas (4x4 cells) used by the Blender model.

All artwork is generated here from scratch (CC0). Run: python3 make_uh1_dials.py out.png
Cells (row-major from the top-left):
 0 airspeed  1 attitude ball  2 altimeter  3 vertical speed
 4 heading card  5 turn and slip  6 dual tach  7 torque
 8 exhaust temp  9 gas producer  10 fuel  11 trans oil
 12 engine oil  13 clock  14 volt/amp  15 caution/radio panel
"""
import math
import sys
from PIL import Image, ImageDraw, ImageFont

CELL = 256
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONT_R = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
WHITE = (235, 235, 230)
BLACK = (14, 14, 14)


def f(size, bold=True):
    return ImageFont.truetype(FONT if bold else FONT_R, size)


def ctext(d, xy, s, size, fill=WHITE, bold=True):
    fo = f(size, bold)
    b = d.textbbox((0, 0), s, font=fo)
    d.text((xy[0] - (b[2] - b[0]) / 2 - b[0], xy[1] - (b[3] - b[1]) / 2 - b[1]), s, font=fo, fill=fill)


def face(d, cx, cy, r=118):
    d.ellipse((cx - r - 6, cy - r - 6, cx + r + 6, cy + r + 6), fill=(40, 40, 40))
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=BLACK)


def ang_pt(cx, cy, a_deg, r):
    a = math.radians(a_deg - 90)
    return cx + r * math.cos(a), cy + r * math.sin(a)


def scale(d, cx, cy, a0, a1, n_major, minor_per, labels, r=112, lsize=22, lr=80, color=WHITE):
    total = n_major * minor_per
    for i in range(total + 1):
        a = a0 + (a1 - a0) * i / total
        major = i % minor_per == 0
        p1 = ang_pt(cx, cy, a, r)
        p2 = ang_pt(cx, cy, a, r - (20 if major else 10))
        d.line((p1, p2), fill=color, width=4 if major else 2)
    for k, s in enumerate(labels):
        if s is None:
            continue
        a = a0 + (a1 - a0) * k / (len(labels) - 1)
        ctext(d, ang_pt(cx, cy, a, lr), s, lsize)


def arc_band(d, cx, cy, a0, a1, color, r=112, w=8):
    d.arc((cx - r, cy - r, cx + r, cy + r), a0 - 90, a1 - 90, fill=color, width=w)


def cell(ix):
    img = Image.new("RGB", (CELL, CELL), (30, 30, 30))
    return img, ImageDraw.Draw(img)


def draw_all():
    atlas = Image.new("RGB", (CELL * 4, CELL * 4), (20, 20, 20))
    c = CELL // 2
    cells = []
    # 0 airspeed knots 0..150 over 0..320 deg
    im, d = cell(0); face(d, c, c)
    arc_band(d, c, c, 40 / 150 * 320, 120 / 150 * 320, (40, 170, 60))
    arc_band(d, c, c, 120 / 150 * 320, 124 / 150 * 320, (200, 30, 30), w=14)
    scale(d, c, c, 0, 320, 15, 2, ["0", "", "20", "", "40", "", "60", "", "80", "", "100", "", "120", "", "140", ""], lsize=20)
    ctext(d, (c, c - 30), "AIRSPEED", 14, bold=False); ctext(d, (c, c + 34), "KNOTS", 14, bold=False)
    cells.append(im)
    # 1 attitude ball (rotating face)
    im, d = cell(1)
    d.pieslice((c - 118, c - 118, c + 118, c + 118), 180, 360, fill=(60, 120, 200))
    d.pieslice((c - 118, c - 118, c + 118, c + 118), 0, 180, fill=(110, 70, 35))
    d.line((c - 118, c, c + 118, c), fill=WHITE, width=4)
    for k, deg in enumerate((10, 20, 30)):
        y = c - deg * 2.6
        w = 40 if deg % 20 else 60
        d.line((c - w / 2, y, c + w / 2, y), fill=WHITE, width=3); ctext(d, (c + w / 2 + 16, y), str(deg), 14)
        y = c + deg * 2.6
        d.line((c - w / 2, y, c + w / 2, y), fill=WHITE, width=3); ctext(d, (c + w / 2 + 16, y), str(deg), 14)
    for a in (-60, -30, -20, -10, 0, 10, 20, 30, 60):
        d.line((ang_pt(c, c, a, 118), ang_pt(c, c, a, 100)), fill=WHITE, width=3)
    cells.append(im)
    # 2 altimeter 0..9
    im, d = cell(2); face(d, c, c)
    scale(d, c, c, 0, 360, 10, 5, [str(i) for i in range(10)] + [None], lsize=26)
    ctext(d, (c, c - 36), "ALT", 16); ctext(d, (c, c + 38), "100 FEET", 12, bold=False)
    d.rectangle((c + 14, c - 12, c + 70, c + 12), fill=(10, 10, 10), outline=(120, 120, 120))
    d.text((c + 18, c - 11), "2992", font=f(16, False), fill=WHITE)
    cells.append(im)
    # 3 vertical speed -20..+20 (x100 ft/min), zero at 9 o'clock
    im, d = cell(3); face(d, c, c)
    scale(d, c, c, -90, 90, 4, 5, ["0", "5", "10", "15", "20"], lsize=20)
    scale(d, c, c, -90, -270, 4, 5, [None, "5", "10", "15", "20"], lsize=20)
    ctext(d, (c + 20, c - 26), "UP", 14); ctext(d, (c + 20, c + 26), "DOWN", 14)
    ctext(d, (c - 10, c + 62), "x100 FT/MIN", 11, bold=False)
    cells.append(im)
    # 4 heading card (rotating)
    im, d = cell(4); face(d, c, c)
    for i in range(72):
        a = i * 5
        L = 20 if i % 6 == 0 else 10
        d.line((ang_pt(c, c, a, 116), ang_pt(c, c, a, 116 - L)), fill=WHITE, width=3 if i % 6 == 0 else 2)
    for a, s in ((0, "N"), (90, "E"), (180, "S"), (270, "W"), (30, "3"), (60, "6"), (120, "12"), (150, "15"), (210, "21"), (240, "24"), (300, "30"), (330, "33")):
        ctext(d, ang_pt(c, c, a, 80), s, 24 if len(s) == 1 and s.isalpha() else 18)
    cells.append(im)
    # 5 turn and slip
    im, d = cell(5); face(d, c, c)
    for a in (-20, 0, 20):
        d.rectangle((c - 6 + a * 2, c - 100, c + 6 + a * 2, c - 72), fill=WHITE)
    d.arc((c - 90, c + 10, c + 90, c + 110), 200, 340, fill=WHITE, width=4)
    d.ellipse((c - 12, c + 52, c + 12, c + 76), fill=WHITE)
    d.line((c - 18, c + 40, c - 18, c + 80), fill=WHITE, width=3); d.line((c + 18, c + 40, c + 18, c + 80), fill=WHITE, width=3)
    ctext(d, (c, c - 20), "TURN", 18); ctext(d, (c, c + 8), "2 MIN", 12, bold=False)
    cells.append(im)
    # 6 dual tach (rotor / engine %), 0..110
    im, d = cell(6); face(d, c, c)
    arc_band(d, c, c, 95 / 110 * 300, 101 / 110 * 300, (40, 170, 60), w=12)
    scale(d, c, c, 0, 300, 11, 2, ["0", "10", "20", "30", "40", "50", "60", "70", "80", "90", "100", "110"], lsize=16, lr=84)
    ctext(d, (c, c - 30), "R", 22); ctext(d, (c - 22, c + 30), "E", 22)
    ctext(d, (c + 20, c + 30), "% RPM", 12, bold=False)
    cells.append(im)
    # 7 torque psi 0..60
    im, d = cell(7); face(d, c, c)
    arc_band(d, c, c, 0, 50 / 60 * 300, (40, 170, 60)); arc_band(d, c, c, 50 / 60 * 300, 51 / 60 * 300, (200, 30, 30), w=14)
    scale(d, c, c, 0, 300, 6, 5, ["0", "10", "20", "30", "40", "50", "60"], lsize=22)
    ctext(d, (c, c - 30), "TORQUE", 16); ctext(d, (c, c + 34), "PSI", 14, bold=False)
    cells.append(im)
    # 8 exhaust gas temp x100 C 0..10
    im, d = cell(8); face(d, c, c)
    arc_band(d, c, c, 3 / 10 * 280, 6.1 / 10 * 280, (40, 170, 60)); arc_band(d, c, c, 6.1 / 10 * 280, 6.3 / 10 * 280, (200, 30, 30), w=14)
    scale(d, c, c, 0, 280, 10, 2, [str(i) for i in range(11)], lsize=20)
    ctext(d, (c, c - 30), "EXH TEMP", 14); ctext(d, (c, c + 34), "°C x100", 13, bold=False)
    cells.append(im)
    # 9 gas producer %
    im, d = cell(9); face(d, c, c)
    arc_band(d, c, c, 70 / 110 * 300, 101 / 110 * 300, (40, 170, 60))
    scale(d, c, c, 0, 300, 11, 2, ["0", "", "20", "", "40", "", "60", "", "80", "", "100", ""], lsize=20)
    ctext(d, (c, c - 30), "GAS PROD", 14); ctext(d, (c, c + 34), "% RPM", 13, bold=False)
    cells.append(im)
    # 10 fuel quantity lbs x100 0..12
    im, d = cell(10); face(d, c, c)
    scale(d, c, c, -120, 120, 6, 2, ["0", "2", "4", "6", "8", "10", "12"], lsize=22)
    ctext(d, (c, c + 30), "FUEL", 18); ctext(d, (c, c + 56), "LBS x100", 12, bold=False)
    cells.append(im)
    # 11 trans oil: two half scales
    im, d = cell(11); face(d, c, c)
    scale(d, c, c, -150, -30, 4, 2, ["0", "", "100", "", "200"], lsize=14, lr=84)
    scale(d, c, c, 30, 150, 4, 2, ["0", "", "50", "", "100"], lsize=14, lr=84)
    ctext(d, (c, c - 40), "XMSN OIL", 14); ctext(d, (c - 50, c + 20), "°C", 14, bold=False); ctext(d, (c + 50, c + 20), "PSI", 14, bold=False)
    cells.append(im)
    # 12 engine oil
    im, d = cell(12); face(d, c, c)
    scale(d, c, c, -150, -30, 4, 2, ["0", "", "100", "", "200"], lsize=14, lr=84)
    scale(d, c, c, 30, 150, 4, 2, ["0", "", "50", "", "100"], lsize=14, lr=84)
    ctext(d, (c, c - 40), "ENG OIL", 14); ctext(d, (c - 50, c + 20), "°C", 14, bold=False); ctext(d, (c + 50, c + 20), "PSI", 14, bold=False)
    cells.append(im)
    # 13 clock
    im, d = cell(13); face(d, c, c)
    scale(d, c, c, 0, 360, 12, 5, ["12"] + [str(i) for i in range(1, 12)] + [None], lsize=22, lr=84)
    cells.append(im)
    # 14 volt / amp
    im, d = cell(14); face(d, c, c)
    scale(d, c, c, -150, -30, 3, 2, ["0", "", "", "30"], lsize=14, lr=84)
    scale(d, c, c, 30, 150, 3, 2, ["0", "", "", "300"], lsize=14, lr=84)
    ctext(d, (c, c - 40), "DC", 16); ctext(d, (c - 50, c + 20), "VOLTS", 12, bold=False); ctext(d, (c + 50, c + 20), "AMPS", 12, bold=False)
    cells.append(im)
    # 15 caution / radio panel
    im, d = cell(15)
    d.rectangle((0, 0, CELL, CELL), fill=(18, 18, 18))
    labels = ["ENG OIL", "XMSN OIL", "FUEL LOW", "CHIP DET", "GEN", "INVTR", "FUEL FILT", "RPM", "HYD", "ENG ICE", "FIRE", "MASTER"]
    for i, s in enumerate(labels):
        x = 8 + (i % 3) * 82; y = 8 + (i // 3) * 40
        col = (150, 30, 20) if s in ("FIRE", "MASTER", "RPM") else (130, 100, 20)
        d.rectangle((x, y, x + 76, y + 32), fill=col, outline=(60, 60, 60))
        ctext(d, (x + 38, y + 16), s, 11)
    for i in range(4):
        x = 12 + i * 60
        d.rectangle((x, 180, x + 50, 230), fill=(30, 30, 30), outline=(90, 90, 90))
        d.ellipse((x + 14, 196, x + 36, 218), fill=(60, 60, 60))
        ctext(d, (x + 25, 172), ("UHF", "VHF", "FM", "IFF")[i], 11)
    cells.append(im)
    for i, im in enumerate(cells):
        atlas.paste(im, ((i % 4) * CELL, (i // 4) * CELL))
    return atlas


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "uh1_dials.png"
    draw_all().save(out)
    print("wrote", out)

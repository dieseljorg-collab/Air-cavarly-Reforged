import math
from PIL import Image, ImageDraw, ImageFont
C = 1024; N = 4
atlas = Image.new("RGBA", (C * N, C * N), (0, 0, 0, 0))
F = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"; FR = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
def font(sz, bold=True): return ImageFont.truetype(F if bold else FR, sz)
W = (235, 235, 225, 255)
def face(d, bg=(14, 14, 14, 255)):
    d.ellipse((8, 8, C - 8, C - 8), fill=bg)
def pt(a, r, cx=C/2, cy=C/2):
    a = math.radians(a); return (cx + r * math.sin(a), cy - r * math.cos(a))
def tick(d, a, r0, r1, w, col=W):
    d.line([pt(a, r0), pt(a, r1)], fill=col, width=w)
def text(d, xy, s, sz, col=W, bold=True):
    f = font(sz, bold); b = d.textbbox((0, 0), s, font=f)
    d.text((xy[0] - (b[2] - b[0]) / 2 - b[0], xy[1] - (b[3] - b[1]) / 2 - b[1]), s, font=f, fill=col)
def arc(d, a0, a1, r, w, col):
    d.arc((C/2 - r, C/2 - r, C/2 + r, C/2 + r), a0 - 90, a1 - 90, fill=col, width=w)
def scale(d, vmin, vmax, a0, sweep, minor, major, labels, fmt=str, lr=330, lsz=70):
    v = vmin
    while v <= vmax + 1e-6:
        a = a0 + (v - vmin) / (vmax - vmin) * sweep
        ismaj = abs((v - vmin) / major - round((v - vmin) / major)) < 1e-6
        tick(d, a, 470 if not ismaj else 420, 500, 12 if ismaj else 6)
        v += minor
    for v in labels:
        a = a0 + (v - vmin) / (vmax - vmin) * sweep
        text(d, pt(a, lr), fmt(v), lsz)
def cell(i):
    im = Image.new("RGBA", (C, C), (0, 0, 0, 0)); return im, ImageDraw.Draw(im)
def put(i, im): atlas.paste(im, ((i % N) * C, (i // N) * C))
# 0 ASI 0-400 km/h, 300 deg
im, d = cell(0); face(d)
scale(d, 0, 400, 0, 300, 10, 50, range(0, 401, 50), lambda v: str(v // 10) if v else "0")
arc(d, 0 + 300 * 300 / 400, 300 * 330 / 400 if False else 300, 455, 22, (200, 40, 30, 255))
text(d, (512, 640), "КМ/Ч", 60); text(d, (512, 720), "x10", 50, bold=False); text(d, (512, 390), "УС-450", 46, bold=False)
put(0, im)
# 1 ALT 0-1000 m per rev
im, d = cell(1); face(d)
scale(d, 0, 1000, 0, 360, 20, 100, range(0, 1000, 100), lambda v: str(v // 100))
text(d, (512, 380), "ВД-10", 50, bold=False); text(d, (512, 650), "М x100", 56)
d.rectangle((600, 470, 760, 555), fill=(40, 40, 40, 255), outline=W, width=4); text(d, (680, 512), "760", 46, bold=False)
put(1, im)
# 2 VSI -30..+30 m/s, 0 at 9 o'clock, +30 at 12
im, d = cell(2); face(d)
scale(d, -30, 30, -180, 180, 1, 5, [-30, -20, -10, -5, 0, 5, 10, 20, 30], lambda v: str(abs(v)))
text(d, (640, 380), "ПОДЪЕМ", 44); text(d, (640, 650), "СПУСК", 44); text(d, (700, 520), "М/С", 50); text(d, (690, 760), "ВАР-30", 40, bold=False)
put(2, im)
# 3 clock
im, d = cell(3); face(d)
scale(d, 0, 60, 0, 360, 1, 5, [], lr=0)
for h in range(1, 13): text(d, pt(h * 30, 340), str(h), 80)
text(d, (512, 660), "АЧС-1", 46, bold=False)
put(3, im)
# 4 ADI roll disc: sky/ground, bank scale
im, d = cell(4)
d.pieslice((8, 8, C - 8, C - 8), 180, 360, fill=(70, 140, 205, 255)); d.pieslice((8, 8, C - 8, C - 8), 0, 180, fill=(120, 75, 40, 255))
d.rectangle((8, 505, C - 8, 519), fill=W)
for a in (-60, -30, -20, -10, 10, 20, 30, 60):
    tick(d, a, 430 if abs(a) in (30, 60) else 455, 505, 10)
d.polygon([pt(0, 500), pt(-4, 440), pt(4, 440)], fill=W)
text(d, (512, 330), "АГБ-3К", 44, bold=False)
put(4, im)
# 5 ADI pitch ladder (transparent), 45 px per 10 deg in a 512 cell = 90 px here
im, d = cell(5)
for k, deg in ((1, 10), (2, 20), (-1, 10), (-2, 20)):
    y = 512 - k * 90 * 1.0; half = 120 if abs(k) == 1 else 170
    d.rectangle((512 - half, y - 5, 512 + half, y + 5), fill=W)
    text(d, (512 - half - 55, y), str(deg), 46); text(d, (512 + half + 55, y), str(deg), 46)
for k in (0.5, -0.5, 1.5, -1.5):
    y = 512 - k * 90; d.rectangle((452, y - 3, 572, y + 3), fill=W)
put(5, im)
# 6 HSI compass card
im, d = cell(6); face(d, (25, 25, 25, 255))
for a in range(0, 360, 5): tick(d, a, 470 if a % 10 else 430, 505, 10 if a % 10 == 0 else 5)
lab = {0: "С", 90: "В", 180: "Ю", 270: "З"}
for a in range(0, 360, 30):
    s = lab.get(a, str(a // 10)); im2 = Image.new("RGBA", (220, 220), (0, 0, 0, 0)); d2 = ImageDraw.Draw(im2)
    f = font(90 if a in lab else 70); b = d2.textbbox((0, 0), s, font=f)
    d2.text((110 - (b[2] - b[0]) / 2 - b[0], 110 - (b[3] - b[1]) / 2 - b[1]), s, font=f, fill=W)
    im2 = im2.rotate(-a, resample=Image.BICUBIC); x, y = pt(a, 350); im.alpha_composite(im2, (int(x - 110), int(y - 110)))
d.polygon([(512, 300), (470, 560), (512, 520), (554, 560)], outline=(230, 180, 40, 255), width=8)
put(6, im)
# 7 turn & slip
im, d = cell(7); face(d)
d.chord((200, 560, 824, 860), 200, 340, outline=W, width=8)
d.ellipse((470, 790, 554, 874), fill=(30, 30, 30, 255), outline=W, width=6)
d.rectangle((430, 760, 438, 880), fill=W); d.rectangle((586, 760, 594, 880), fill=W)
for a in (-45, -20, 0, 20, 45): tick(d, a, 400, 480, 10)
text(d, (512, 360), "ЭУП-53", 50, bold=False); text(d, (340, 520), "Л", 70); text(d, (684, 520), "П", 70)
put(7, im)
def gauge(i, vmin, vmax, minor, major, labels, title, unit, arcs=(), fmt=str, a0=-135, sweep=270):
    im, d = cell(i); face(d)
    for (v0, v1, col) in arcs:
        arc(d, a0 + (v0 - vmin) / (vmax - vmin) * sweep, a0 + (v1 - vmin) / (vmax - vmin) * sweep, 455, 26, col)
    scale(d, vmin, vmax, a0, sweep, minor, major, labels, fmt)
    text(d, (512, 640), unit, 56); text(d, (512, 760), title, 44, bold=False)
    put(i, im)
G, Y, R = (40, 170, 60, 255), (220, 190, 40, 255), (210, 40, 30, 255)
gauge(8, 0, 110, 2, 10, range(0, 111, 20), "ИО-15", "НВ %", [(88, 100, G), (100, 104, Y), (104, 110, R)])
gauge(9, 60, 110, 1, 10, range(60, 111, 10), "ИТЭ-2", "ДВИГ %", [(70, 100, G), (100, 110, R)])
gauge(10, 0, 1000, 20, 100, range(0, 1001, 200), "ТЕМП. ГАЗОВ", "°C", [(300, 880, G), (880, 1000, R)], fmt=lambda v: str(v // 100))
gauge(11, 0, 8, 0.2, 1, range(0, 9, 2), "МАСЛО", "КГС/СМ²", [(3, 5, G), (5, 6, Y)])
gauge(12, 0, 2000, 50, 250, range(0, 2001, 500), "ТОПЛИВО", "Л", [(0, 200, R)], fmt=lambda v: str(v // 100))
gauge(13, 0, 100, 2, 10, range(0, 101, 20), "ГИДРО", "КГС/СМ²", [(45, 65, G)])
gauge(14, 0, 30, 1, 5, range(0, 31, 10), "ВОЛЬТМЕТР", "В", [(24, 29, G)])
gauge(15, 1, 15, 0.5, 1, [1, 3, 6, 9, 12, 15], "УП-21", "ШАГ НВ °", [])
atlas = atlas.resize((2048, 2048), Image.LANCZOS)
atlas.save("models/textures/mi8_dials.png", optimize=True)

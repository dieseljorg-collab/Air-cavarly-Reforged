"""The papers of the dugout, drawn: the map on the wall with the Soviet plan, a dossier, crate lettering, the flag."""
import json
import os
import random
import struct

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SANS = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
MONO = "/usr/share/fonts/truetype/liberation/LiberationMono-Regular.ttf"
_x, _z, LAND = struct.unpack("<3f", open(os.path.join(ROOT, "data", "germany", "fulda.bin"), "rb").read(20)[8:])
ORIGIN = (_x, _z)


def paper(size, tone=(226, 214, 186), seed=1):
    r = random.Random(seed)
    im = Image.new("RGB", size, tone)
    n = Image.effect_noise((size[0] // 4, size[1] // 4), 30).resize(size, Image.BICUBIC)
    im = Image.blend(im, Image.merge("RGB", (n, n, n)), 0.06)
    d = ImageDraw.Draw(im, "RGBA")
    for _ in range(14):
        x, y, w = r.uniform(0, size[0]), r.uniform(0, size[1]), r.uniform(0.02, 0.12) * size[0]
        d.ellipse((x - w, y - w, x + w, y + w), fill=(120, 90, 50, 9))
    return im


def land_map(box, size):
    """The game's own land from above, turned into a printed map. box: west, north, side in metres."""
    px = 6144 / LAND
    x, y, s = (box[0] - ORIGIN[0]) * px, (box[1] - ORIGIN[1]) * px, box[2] * px
    g = Image.open(os.path.join(ROOT, "textures", "germany", "ground.webp")).convert("RGB").crop((int(x), int(y), int(x + s), int(y + s))).resize((size, size), Image.LANCZOS)
    dark = g.convert("L").point(lambda v: 255 if v < 62 else 0).filter(ImageFilter.GaussianBlur(1.2))
    base = paper((size, size), (236, 228, 202))
    base.paste(Image.new("RGB", (size, size), (172, 196, 148)), mask=dark)
    return Image.blend(base, g, 0.16)


def roads(d, box, size, colour, w):
    data = json.load(open(os.path.join(ROOT, "data", "germany", "defense.json")))

    def at(p):
        return ((p[0] - box[0]) / box[2] * size, (p[1] - box[1]) / box[2] * size)
    for way in data["roads"].values():
        d.line([at(p) for p in way], fill=(90, 60, 40), width=w + 2, joint="curve")
        d.line([at(p) for p in way], fill=colour, width=w, joint="curve")
    return data, at


def folds(im, n):
    d = ImageDraw.Draw(im, "RGBA")
    w, h = im.size
    for k in range(1, n):
        x = w * k // n
        d.line((x, 0, x, h), fill=(70, 55, 35, 60), width=2)
        d.line((x + 2, 0, x + 2, h), fill=(255, 250, 230, 70), width=2)
        d.line((0, x, w, x), fill=(70, 55, 35, 60), width=2)
        d.line((0, x + 2, w, x + 2), fill=(255, 250, 230, 70), width=2)


def grid(d, size, n):
    for k in range(1, n):
        d.line((size * k / n, 0, size * k / n, size), fill=(60, 90, 130), width=1)
        d.line((0, size * k / n, size, size * k / n), fill=(60, 90, 130), width=1)


def arrow(d, pts, w, c):
    d.line(pts, fill=c, width=w, joint="curve")
    (x0, y0), (x1, y1) = pts[-2], pts[-1]
    l = ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
    ux, uy = (x1 - x0) / l, (y1 - y0) / l
    d.polygon([(x1 + ux * w * 2.6, y1 + uy * w * 2.6), (x1 - uy * w * 1.7, y1 + ux * w * 1.7), (x1 + uy * w * 1.7, y1 - ux * w * 1.7)], fill=c)


def make(out):
    os.makedirs(out, exist_ok=True)
    box = (-1500, -21700, 24000)
    # the plan on the wall
    s = 1024
    im = land_map(box, s)
    d = ImageDraw.Draw(im)
    grid(d, s, 12)
    data, at = roads(d, box, s, (222, 170, 90), 4)
    for way in data["roads"].values():
        m = [at(p) for p in way]
        m = [p for p in m if p[0] < s - 20]
        arrow(d, m[:max(3, len(m) // 3)][::3] + [m[max(3, len(m) // 3)]], 11, (196, 30, 26))
    f = ImageFont.truetype(SANS, 30)
    d.text((at((2850, -1000))[0] - 40, at((2850, -1000))[1] - 52), "ФУЛЬДА", font=f, fill=(25, 25, 30))
    d.rectangle((24, 24, 440, 74), fill=(240, 232, 208), outline=(40, 40, 40), width=3)
    d.text((38, 30), "СЕКРЕТНО   1:50 000", font=ImageFont.truetype(SANS, 30), fill=(180, 25, 22))
    folds(im, 4)
    im.save(out + "/plan.png")
    # the map they took from you: no marks yet, the game draws the positions on it
    im = land_map(box, s)
    d = ImageDraw.Draw(im)
    grid(d, s, 24)
    roads(d, box, s, (214, 120, 70), 3)
    d.text((at((2850, -1000))[0] - 40, at((2850, -1000))[1] - 46), "FULDA", font=ImageFont.truetype(SANS, 26), fill=(25, 25, 30))
    d.text((24, s - 42), "1:50 000   SERIES M745   FULDA - HUNFELD", font=ImageFont.truetype(SANS, 22), fill=(40, 40, 45))
    folds(im, 4)
    im.save(out + "/table_map.jpg", quality=90)
    # a dossier, typed sheets
    im = paper((420, 594), (176, 132, 84), 3)
    d = ImageDraw.Draw(im)
    d.rectangle((60, 150, 360, 330), outline=(40, 25, 15), width=4)
    d.text((128, 172), "ДЕЛО", font=ImageFont.truetype(SANS, 54), fill=(40, 25, 15))
    d.text((92, 258), "№ 1147 / 88", font=ImageFont.truetype(MONO, 36), fill=(40, 25, 15))
    d.text((70, 420), "СЕКРЕТНО", font=ImageFont.truetype(SANS, 44), fill=(170, 24, 20))
    im.save(out + "/dossier.png")
    im = paper((420, 594), (232, 224, 204), 4)
    d = ImageDraw.Draw(im)
    d.text((110, 34), "ПРОТОКОЛ ДОПРОСА", font=ImageFont.truetype(MONO, 22), fill=(40, 40, 50))
    r = random.Random(9)
    for k in range(20):
        x = 36
        while x < 372:
            w = r.uniform(14, 62)
            if k % 6 != 5:
                d.line((x, 92 + k * 22, min(x + w, 384), 92 + k * 22), fill=(70, 70, 85), width=5)
            x += w + 9
    im.save(out + "/sheet.png")
    for name, lines in (("crate1", ["7,62 мм", "ПС гс  1988"]), ("crate2", ["ОФ-462  Ж", "2 шт.  122"])):
        im = Image.new("RGB", (512, 160), (78, 88, 56))
        n = Image.effect_noise((128, 40), 40).resize((512, 160), Image.BICUBIC)
        im = Image.blend(im, Image.merge("RGB", (n, n, n)), 0.07)
        d = ImageDraw.Draw(im)
        for k, t in enumerate(lines):
            d.text((34, 14 + k * 68), t, font=ImageFont.truetype(SANS, 54), fill=(18, 20, 16))
        im.save(out + "/%s.png" % name)
    im = paper((620, 240), (222, 216, 196), 6)
    d = ImageDraw.Draw(im)
    d.rectangle((10, 10, 609, 229), outline=(30, 30, 30), width=8)
    d.text((44, 26), "ШТАБ", font=ImageFont.truetype(SANS, 92), fill=(25, 25, 28))
    d.text((44, 134), "СТОЙ! ПРОПУСК", font=ImageFont.truetype(SANS, 56), fill=(170, 24, 20))
    im.save(out + "/sign.png")
    # the red flag
    im = Image.new("RGB", (768, 384), (170, 20, 18))
    d = ImageDraw.Draw(im)
    gold = (226, 176, 50)
    import math
    c, rr = (150, 62), 26
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5
        q = rr if k % 2 == 0 else rr * 0.40
        pts.append((c[0] + q * math.cos(a), c[1] + q * math.sin(a)))
    d.polygon(pts, fill=gold)
    d.arc((96, 92, 204, 200), -75, 130, fill=gold, width=13)               # the sickle
    d.line((112, 200, 128, 182), fill=gold, width=14)
    d.line((110, 110, 196, 200), fill=gold, width=12)                      # the hammer
    d.polygon([(92, 122), (122, 92), (138, 108), (108, 138)], fill=gold)
    im.save(out + "/flag.png")

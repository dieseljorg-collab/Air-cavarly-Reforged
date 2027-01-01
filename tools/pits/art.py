"""The cockpit's artwork: panel faces, dial faces, legends and number drums in one picture."""
import math
import random
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageOps

SIZE = 4096
RES = 3.7                       # pixels per mm on panels
SS = 2                          # drawn this much larger, then reduced
FONT = "/usr/share/fonts/truetype/freefont/FreeSansBold.ttf"
INK = (226, 226, 214)
_fonts = {}


def font(px):
    px = max(4, int(round(px)))
    if px not in _fonts:
        _fonts[px] = ImageFont.truetype(FONT, px)
    return _fonts[px]


class Atlas:
    """Shelf packer; hands out (u0, v0, u1, v1) with v down, as glTF has it."""
    def __init__(self, height=SIZE):
        self.im = Image.new("RGB", (SIZE, height), (12, 12, 12))
        self.x = self.y = self.h = 0
        self.jobs = []

    def later(self, im, done, pad=4):
        self.jobs.append((im, done, pad))

    def tight(self):
        """The same as pack(), for sheets of many different shapes: every picture goes to the lowest gap it fits."""
        line = [[0, 0, SIZE]]                         # x, height so far, width: the upper outline of what lies there
        H = self.im.size[1]
        for im, done, pad in sorted(self.jobs, key=lambda j: (-j[0].size[1], -j[0].size[0])):
            w, h = im.size[0] + pad * 2, im.size[1] + pad * 2
            best = None
            for k in range(len(line)):
                x, j, y, left = line[k][0], k, 0, w
                if x + w > SIZE:
                    break
                while left > 0:
                    y = max(y, line[j][1]); left -= line[j][2]; j += 1
                if best is None or (y, x) < best[:2]:
                    best = (y, x)
            y, x = best
            assert y + h <= H, "atlas full"
            new = []
            for a, b, c in line:                      # cut what it covers out of the outline
                if a < x:
                    new.append([a, b, min(c, x - a)])
                if a + c > x + w:
                    q = max(a, x + w); new.append([q, b, a + c - q])
            line = sorted(new + [[x, y + h, w]])
            edge = Image.new("RGB", (w, h)); edge.paste(im.resize((w, h)), (0, 0)); edge.paste(im, (pad, pad))
            self.im.paste(edge, (x, y)); x += pad; y += pad
            done((x / SIZE, y / H, (x + im.size[0]) / SIZE, (y + im.size[1]) / H))
        print(f"  atlas filled to {max(q[1] for q in line)} of {H}")

    def pack(self):
        self.jobs.sort(key=lambda j: -j[0].size[1])
        shelves = []                                  # y, height, x used
        top = 0
        for im, done, pad in self.jobs:
            w, h = im.size[0] + pad * 2, im.size[1] + pad * 2
            for s in shelves:
                if s[1] >= h and s[2] + w <= SIZE and s[1] < h * 1.6 + 40:
                    break
            else:
                s = [top, h, 0]; top += h; shelves.append(s)
                assert top <= self.im.size[1], "atlas full"
            x, y = s[2] + pad, s[0] + pad
            s[2] += w
            edge = Image.new("RGB", (w, h)); edge.paste(im.resize((w, h)), (0, 0)); edge.paste(im, (pad, pad))
            for q in getattr(self, "used", []):
                assert x - pad + w <= q[0] or q[2] <= x - pad or y - pad + h <= q[1] or q[3] <= y - pad, ("overlap", s, q)
            self.used = getattr(self, "used", []) + [(x - pad, y - pad, x - pad + w, y - pad + h)]
            self.im.paste(edge, (x - pad, y - pad))
            H = self.im.size[1]
            done((x / SIZE, y / H, (x + im.size[0]) / SIZE, (y + im.size[1]) / H))
        print(f"  atlas filled to {top} of {self.im.size[1]}")


def screws_for(p):
    if p["shape"] or p["w"] < 40 or p["h"] < 40:
        return []
    w, h, m = p["w"], p["h"], 5
    s = [(m, m), (w - m, m), (m, h - m), (w - m, h - m)]
    if h > 130:
        s += [(m, h / 2), (w - m, h / 2)]
    return s


def draw_panel(p):
    res = p.get("res") or RES     # a panel can ask for finer or coarser artwork
    K = res * SS
    rnd = random.Random(p["id"])
    im = Image.new("RGB", (max(8, int(p["w"] * res)) * SS, max(8, int(p["h"] * res)) * SS), p["base"])
    d = ImageDraw.Draw(im)
    px = lambda *a: tuple(q * K for q in a)
    W, H = im.size

    def put(u, v, s, size, col=None, rot=0, anchor="mm", dialface=False):
        bg = None
        if col == "box":
            bg, col = p["base"], None
        elif col == "tag":
            bg, col = (20, 20, 20), (240, 190, 40)
        elif col == "dark":
            col = (30, 30, 30)
        elif col == "plate":                                # a small black name plate, white letters
            bg, col = (46, 45, 48), (238, 238, 230)
        f = font(size * K * (1.12 if dialface else 1.36))
        for k, t in enumerate(s.split("\n")):
            vv = v + (k - s.count("\n") / 2) * size * (1.12 if len(s) > 2 * s.count("\n") + 1 else 1.45)     # words set letter under letter need air
            if bg:
                b = d.textbbox(px(u, vv), t, font=f, anchor=anchor)
                g = .5 * K
                d.rectangle((b[0] - g, b[1] - g, b[2] + g, b[3] + g), fill=bg)
            d.text(px(u, vv), t, font=f, fill=col or (None if dialface else p.get("ink")) or INK, anchor=anchor)

    # worn paint: fine scratches, lighter toward the edges
    for _ in range(int(p["w"] * p["h"] / 260)):
        x, y, a, n = rnd.random() * W, rnd.random() * H, rnd.random() * 6.3, rnd.uniform(1, 7) * K
        g = tuple(c + rnd.randint(4, 12) for c in p["base"])
        d.line((x, y, x + math.cos(a) * n, y + math.sin(a) * n), fill=g, width=1)
    for (u, v, w, h) in p["stripes"]:
        s = Image.new("RGB", (int(w * K), int(h * K)), (232, 176, 24)); q = ImageDraw.Draw(s); t = 5 * K
        for k in range(-40, 60, 2):
            q.polygon([(k * t, s.size[1]), ((k + 1) * t, s.size[1]), ((k + 1) * t + s.size[1], 0), (k * t + s.size[1], 0)], fill=(20, 20, 20))
        im.paste(s, (int((u - w / 2) * K), int((v - h / 2) * K)))
    for (u, v, w, h, col) in p.get("fills", ()):              # painted fields
        d.rectangle(px(u - w / 2, v - h / 2, u + w / 2, v + h / 2), fill=col)
    for (u, v, w, h) in p["boxes"]:
        d.rectangle(px(u - w / 2, v - h / 2, u + w / 2, v + h / 2), fill=(12, 12, 13) if not p["stripes"] else (24, 24, 25), outline=(70, 72, 74), width=max(1, int(.3 * K)))
    for u, v in screws_for(p):
        d.ellipse(px(u - 2.6, v - 2.6, u + 2.6, v + 2.6), fill=(58, 58, 57), outline=(14, 14, 14), width=int(.3 * K))
        a = rnd.random() * 3.14
        for b in (a, a + math.pi / 2):
            d.line(px(u - math.cos(b) * 1.5, v - math.sin(b) * 1.5, u + math.cos(b) * 1.5, v + math.sin(b) * 1.5), fill=(20, 20, 20), width=int(.6 * K))
    for pts, w in p["lines"]:
        d.line([px(*q) for q in pts], fill=p.get("ink") or INK, width=int(w * K), joint="curve")
    for q in p["dials"]:
        face(d, q, K, lambda u, v, s, size: put(u, v, s, size, dialface=True))
    for (u, v, w, h) in p.get("tubes", ()):                   # a level's glass tube across a dial, its two centre lines
        d.rounded_rectangle(px(u - w / 2, v - h / 2, u + w / 2, v + h / 2), h / 2 * K, fill=(196, 200, 188), outline=(90, 92, 90), width=max(1, int(.4 * K)))
        for k in (-1, 1):
            d.line(px(u + k * h * .56, v - h / 2, u + k * h * .56, v + h / 2), fill=(20, 20, 20), width=int(.7 * K))
    for pts, w in p.get("over", ()):                         # lines over a dial's face
        d.line([px(*q) for q in pts], fill=p.get("ink") or INK, width=int(w * K), joint="curve")
    for t in p["text"]:
        put(*t)
    return im.resize((W // SS, H // SS), Image.LANCZOS)


def at(cal, x):
    lo = cal[0]
    for hi in cal[1:]:
        if x <= hi[0] or hi is cal[-1]:
            return lo[1] + (hi[1] - lo[1]) * (x - lo[0]) / (hi[0] - lo[0])
        lo = hi


def face(d, q, K, put):
    u, v, r = q["u"], q["v"], q["r"]
    if not q.get("bare"):
        d.ellipse([c * K for c in (u - r, v - r, u + r, v + r)], fill=(13, 13, 14))
    P = lambda deg, rad: ((u + math.sin(math.radians(deg)) * rad) * K, (v - math.cos(math.radians(deg)) * rad) * K)
    lo, hi = q["cal"][0][0], q["cal"][-1][0]
    for a, b, col in q["arcs"]:
        a0, a1 = at(q["cal"], a), at(q["cal"], b)
        d.arc([c * K for c in (u - r * .985, v - r * .985, u + r * .985, v + r * .985)], a0 - 90, a1 - 90, fill=col, width=int(max(.9, r * .055) * K))
    for step, l0, w in ((q["minor"], .86, .022), (q["major"], .80, .04)):
        if step:
            k = math.ceil(lo / step - 1e-6)
            while k * step <= hi + 1e-6:
                a = at(q["cal"], k * step)
                d.line([P(a, r * l0), P(a, r * .94)], fill=INK, width=max(1, int(r * w * K)))
                k += 1
    if q["minor"] == 0 and q["major"] == 0:
        for k in q["labels"]:
            a = at(q["cal"], k); d.line([P(a, r * .80), P(a, r * .94)], fill=INK, width=max(1, int(r * .05 * K)))
        for k in range(13 if len(q["labels"]) else 0):      # vertical speed: fine marks near zero
            for s in (-1, 1):
                a = at(q["cal"], s * k * .1); d.line([P(a, r * .87), P(a, r * .94)], fill=INK, width=max(1, int(r * .02 * K)))
    size = r * (.22 if len(q["labels"]) < 10 else .17)
    for k, s in q["labels"].items():
        a = math.radians(at(q["cal"], k)); rr = r * (.63 if len(s) < 3 else .60)
        put(u + math.sin(a) * rr, v - math.cos(a) * rr, s, size)
    for k, s in enumerate(q["title"]):
        put(u, v + r * (.24 + .19 * k), s, max(1.7, r * .115))


def sprite(w, h, res=4.0, bg=(16, 16, 16)):
    return Image.new("RGB", (max(4, int(w * res * SS)), max(4, int(h * res * SS))), bg)


def small(im):
    return im.resize((max(2, im.size[0] // SS), max(2, im.size[1] // SS)), Image.LANCZOS)


def legend(w, h, s, size=None, bg=(16, 16, 16), ink=(255, 255, 255), res=4.0):
    im = sprite(w, h, res, bg); d = ImageDraw.Draw(im); K = res * SS
    rows = s.split("\n")
    size = size or min(h * .8 / len(rows) * .8, 6)
    while size > 1 and max(d.textlength(t, font=font(size * K * 1.2)) for t in rows) > w * K * .94:
        size *= .95
    if s == "+":                                       # station keys: four small windows
        d.rectangle((K, K, im.size[0] - K, im.size[1] - K), fill=ink)
        d.line((im.size[0] / 2, 0, im.size[0] / 2, im.size[1]), fill=bg, width=int(K)); d.line((0, im.size[1] / 2, im.size[0], im.size[1] / 2), fill=bg, width=int(K))
        return small(im)
    for k, t in enumerate(rows):
        d.text((im.size[0] / 2, im.size[1] / 2 + (k - (len(rows) - 1) / 2) * size * 1.2 * K), t, font=font(size * K * 1.2), fill=ink, anchor="mm")
    return small(im)


def strip(w, h, chars, res=5.0):
    """A drum's skin unrolled: the characters down the picture, the first repeated at both ends."""
    c = chars[-1] + chars + chars[0]
    im = sprite(w, h * len(c), res, (14, 14, 14)); d = ImageDraw.Draw(im); K = res * SS
    for k, t in enumerate(c):
        d.text((im.size[0] / 2, (k + .5) * h * K), t, font=font(min(h * 1.05, w * 1.45) * K), fill=(240, 240, 232), anchor="mm")
    return small(im)


def ball(w=768, h=384):
    """Attitude ball, unrolled: pitch down the picture (+90 at the top), heading along it."""
    s = SS; im = Image.new("RGB", (w * s, h * s), (112, 120, 126)); d = ImageDraw.Draw(im)
    Y = lambda deg: (90 - deg) / 180 * h * s
    d.rectangle((0, Y(0), w * s, h * s), fill=(17, 17, 18))
    for lon in range(0, 360, 90):
        cx = (lon / 360) * w * s
        for off in (0, w * s):
            for deg in range(-80, 85, 5):
                if deg:
                    L = (9 if deg % 10 == 0 else 5) / 360 * w * s / max(.25, math.cos(math.radians(deg)))
                    col = (15, 15, 15) if deg > 0 else (235, 235, 228)
                    d.line((cx + off - L, Y(deg), cx + off + L, Y(deg)), fill=col, width=2 * s)
                    if deg % 10 == 0:
                        for q in (-1, 1):
                            d.text((cx + off + q * (L + 9 * s), Y(deg)), str(abs(deg)), font=font(10 * s), fill=col, anchor="mm")
    d.line((0, Y(0), w * s, Y(0)), fill=(245, 245, 240), width=3 * s)
    for lon in range(0, 360, 10):
        x = lon / 360 * w * s; d.line((x, Y(0), x, Y(-3)), fill=(245, 245, 240), width=2 * s)
        if lon % 30 == 0:
            d.text((x + 1, Y(-6)), str(lon // 10), font=font(8 * s), fill=(245, 245, 240), anchor="mm")
    return small(im)


def compass_card(n=640, figures=False):
    s = SS; N = n * s; im = Image.new("RGB", (N, N), (13, 13, 14)); d = ImageDraw.Draw(im); c = N / 2
    P = lambda a, r: (c + math.sin(math.radians(a)) * r * c, c - math.cos(math.radians(a)) * r * c)
    for a in range(0, 360, 5):
        d.line([P(a, .985), P(a, .90 if a % 10 == 0 else .94)], fill=INK, width=3 * s)
    for a in range(0, 360, 30):
        t = str(a // 10) if figures else {0: "N", 90: "E", 180: "S", 270: "W"}.get(a, str(a // 10)); f = font(.17 * c)
        q = Image.new("L", (int(.4 * c), int(.4 * c)), 0); ImageDraw.Draw(q).text((q.size[0] / 2, q.size[1] / 2), t, font=f, fill=255, anchor="mm")
        q = q.rotate(-a, Image.BICUBIC); x, y = P(a, .76)
        im.paste(INK, (int(x - q.size[0] / 2), int(y - q.size[1] / 2)), q)
    return small(im)


def compass_band(w=720, h=60):
    s = SS; im = Image.new("RGB", (w * s, h * s), (12, 12, 12)); d = ImageDraw.Draw(im)
    for a in range(0, 365, 5):                                  # north stands on the seam: half of it at each end
        x = a / 360 * w * s
        d.line((x, h * s * .98, x, h * s * (.62 if a % 10 == 0 else .78)), fill=INK, width=2 * s)
        if a % 30 == 0:
            t = Image.new("RGB", (48 * s, 34 * s), (12, 12, 12))        # the band goes on back to front (its numbers rise to port), so the figures are turned round here
            ImageDraw.Draw(t).text((24 * s, 17 * s), {0: "N", 90: "E", 180: "S", 270: "W"}.get(a % 360, str(a // 10)), font=font(26 * s), fill=INK, anchor="mm")
            im.paste(ImageOps.mirror(t), (int(x) - 24 * s, int(h * s * .3) - 17 * s))
    return small(im)


def fire_handle(w, h):
    im = sprite(w, h, 4.0, (232, 176, 24)); d = ImageDraw.Draw(im); K = 4.0 * SS; H = im.size[1]; t = 4.5 * K
    for k in range(-20, 60, 2):
        d.polygon([(k * t, H), ((k + 1) * t, H), ((k + 1) * t + H, 0), (k * t + H, 0)], fill=(20, 20, 20))
    d.rectangle((3 * K, 3.5 * K, im.size[0] - 3 * K, H - 3.5 * K), fill=(212, 210, 196))
    f = font(8.5 * K)
    d.text((im.size[0] * .26, H / 2), "FIRE", font=f, fill=(24, 24, 24), anchor="mm"); d.text((im.size[0] * .76, H / 2), "PULL", font=f, fill=(24, 24, 24), anchor="mm")
    return small(im)


def hazard_tag(w, h, s, res=4.0):
    """Yellow and black slanted stripes with a word on a black patch."""
    im = Image.new("RGB", (int(w * res), int(h * res)), (232, 176, 24)); d = ImageDraw.Draw(im)
    H, t = im.size[1], 5 * res
    for k in range(-8, int(w / 5) + 2, 2):
        d.polygon([(k * t, H), ((k + 1) * t, H), ((k + 1) * t + H, 0), (k * t + H, 0)], fill=(20, 20, 20))
    if s:
        f = font(h * .5 * res); c = (im.size[0] / 2, H / 2); b = d.textbbox(c, s, font=f, anchor="mm")
        d.rectangle((b[0] - 6, b[1] - 4, b[2] + 6, b[3] + 4), fill=(20, 20, 20)); d.text(c, s, font=f, fill=(240, 236, 220), anchor="mm")
    return im


def tag(w, h, rows, bg, ink, res=4.0, size=None):
    return legend(w, h, "\n".join(rows), size, bg, ink, res)

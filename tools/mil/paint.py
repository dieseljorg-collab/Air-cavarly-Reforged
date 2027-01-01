"""Paint for the Mil helicopters: camouflage fields, panel lines, rivets, grime and instrument
panels, drawn into the Atlas (mil_lib) from drawing coordinates."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import mil_lib as K


def field(w, h, cell, seed, octaves=2):
    """Smooth noise 0..1, features about `cell` pixels across."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    tot = 0
    for o in range(octaves):
        c = max(cell / 2 ** o, 2)
        g = r.random((int(h / c) + 4, int(w / c) + 4)).astype(np.float32)
        im = Image.fromarray(g).resize((int(g.shape[1] * c), int(g.shape[0] * c)), Image.BICUBIC)
        out += amp * np.asarray(im)[:h, :w]
        tot += amp
        amp *= .5
    return out / tot


class Canvas:
    """One atlas region being painted, addressed in drawing coordinates."""

    def __init__(self, atlas, name, loft):
        self.a, self.name, self.loft = atlas, name, loft
        r = self.r = atlas.regions[name]
        self.w, self.h, self.ppm = r["w"], r["h"], r["ppm"]
        self.tab = K.girth_table(loft)
        x0, st, rows = self.tab
        # drawing x, y and s of every texel
        X = r["u0"] + (np.arange(self.w) + .5) / self.ppm
        V = r["v0"] + (self.h - np.arange(self.h) - .5) / self.ppm
        self.X = np.repeat(X[None], self.h, 0).astype(np.float32)
        self.Y = np.empty((self.h, self.w), np.float32)
        self.S = np.empty((self.h, self.w), np.float32)
        for i, x in enumerate(X):
            f = min(max((x - x0) / st, 0), len(rows) - 1)
            k = min(int(f), len(rows) - 2)
            f -= k
            (sd, arc), (sd1, arc1) = rows[k], rows[k + 1]
            self.Y[:, i] = np.interp(V, arc, sd[:, 0]) * (1 - f) + np.interp(V, arc1, sd1[:, 0]) * f
            self.S[:, i] = np.interp(V, arc, sd[:, 1]) * (1 - f) + np.interp(V, arc1, sd1[:, 1]) * f
        self.rgb = np.zeros((self.h, self.w, 3), np.float32)
        self.dark = Image.new("L", (self.w, self.h), 0)       # ink for lines
        self.light = Image.new("L", (self.w, self.h), 0)
        self.d, self.l = ImageDraw.Draw(self.dark), ImageDraw.Draw(self.light)
        self.extra = []

    def at(self, x, y, s=None):
        if s is None:
            s = self.loft.half(x, y) if hasattr(self.loft, "half") else self._s(x, y)
        v = K.girth(self.tab, x, y, s)
        return (x - self.r["u0"]) * self.ppm, self.h - (v - self.r["v0"]) * self.ppm

    def _s(self, x, y):
        sd = self.loft.side(min(max(x, self.loft.x0), self.loft.x1), 40)
        ys = [p[0] for p in sd]
        return float(np.interp(y, ys, [p[1] for p in sd]))

    def path(self, pts, n=12):
        out = []
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            for i in range(n + 1):
                t = i / n
                out.append(self.at(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t))
        return out

    def line(self, *pts, k=150, hi=60, w=1, rivets=0.0):
        """A panel seam: a dark line with a light edge under it, rivets along both sides."""
        p = self.path(pts)
        self.d.line(p, fill=k, width=w)
        self.l.line([(x + 1, y + 1) for x, y in p], fill=hi, width=1)
        if rivets:
            self.rivets(*pts, step=rivets)

    def rivets(self, *pts, step=.05, off=.022, k=105):
        p = self.path(pts, 40)
        a = np.array(p)
        seg = np.hypot(*np.diff(a, axis=0).T)
        arc = np.concatenate([[0], np.cumsum(seg)])
        for t in np.arange(step * self.ppm / 2, arc[-1], step * self.ppm):
            i = min(int(np.searchsorted(arc, t)) - 1, len(seg) - 1)
            i = max(i, 0)
            if seg[i] < 1e-6:
                continue
            q = a[i] + (a[i + 1] - a[i]) * (t - arc[i]) / seg[i]
            nrm = np.array([-(a[i + 1] - a[i])[1], (a[i + 1] - a[i])[0]]) / seg[i] * off * self.ppm
            for sg in (1, -1):
                x, y = q + nrm * sg
                self.d.point((x, y), fill=k)
                self.l.point((x, y + 1), fill=70)

    def ring(self, x, k=150, rivets=.05, v0=None):
        """A frame seam all the way round at station x."""
        u = (x - self.r["u0"]) * self.ppm
        self.d.line([(u, 0), (u, self.h)], fill=k, width=1)
        self.l.line([(u + 1, 0), (u + 1, self.h)], fill=55, width=1)
        if rivets:
            for v in np.arange(4, self.h, rivets * self.ppm):
                for o in (-4, 4):
                    self.d.point((u + o, v), fill=100)

    def poly(self, pts, k=150, r=0.0, fill=None, rivets=0.0):
        """A closed hatch in side coordinates."""
        if r:
            pts = K.round_poly(pts, r)
        pts = list(pts) + [pts[0]]
        if fill is not None:
            self.extra.append(([self.at(*p) for p in self._dense(pts)], fill))
        self.line(*pts, k=k, rivets=rivets)

    def _dense(self, pts):
        out = []
        for a, b in zip(pts, pts[1:]):
            out += [(a[0] + (b[0] - a[0]) * i / 6, a[1] + (b[1] - a[1]) * i / 6) for i in range(6)]
        return out

    def disc(self, x, y, r, k=150, fill=None):
        self.poly(K.disc_poly(x, y, r, 20), k=k, fill=fill)

    def seam_v(self, v, x0, x1, k=120, rivets=.06):
        """A lengthwise seam at a fixed distance from the keel."""
        y = self.h - (v - self.r["v0"]) * self.ppm
        a, b = [(x - self.r["u0"]) * self.ppm for x in (x0, x1)]
        self.d.line([(a, y), (b, y)], fill=k)
        self.l.line([(a, y + 1), (b, y + 1)], fill=50)
        for u in np.arange(a, b, rivets * self.ppm):
            self.d.point((u, y - 4), fill=95)
            self.d.point((u, y + 4), fill=95)

    def smoke(self, x, y, length, height, amount, up=0.0, power=1.0):
        """Exhaust soot streaming aft of (x, y)."""
        dx = self.X - x
        t = np.clip(dx / length, 0, 1)
        prof = np.exp(-((self.Y - y - up * dx) / (height * (0.45 + .9 * t))) ** 2)
        m = prof * (1 - t) ** power * np.clip((dx + .05) / .35, 0, 1) * amount
        self.rgb *= (1 - np.clip(m, 0, 1))[..., None]
        self.rgb += np.array([24, 21, 18], np.float32) * np.clip(m, 0, 1)[..., None] * .55

    def blunt(self):
        """0..1, how far the paint is pulled out along x: on a flat nose a texel covers many centimetres, and grain, dirt and
        seams there only show as rings and hairs."""
        st = np.hypot(np.gradient(self.Y, axis=1), np.gradient(self.S, axis=1)) * self.ppm
        st[(self.X < self.loft.x0) | (self.X > self.loft.x0 + .25 * (self.loft.x1 - self.loft.x0))] = 0
        w = np.clip((st - 1.6) / 1.6, 0, 1)
        return np.asarray(Image.fromarray((w * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4)), np.float32) / 255

    def finish(self, seed=0, wear=.10):
        for pts, col in self.extra:
            im = Image.new("L", (self.w, self.h), 0)
            ImageDraw.Draw(im).polygon(pts, fill=255)
            m = np.asarray(im, np.float32)[..., None] / 255
            self.rgb = self.rgb * (1 - m) + np.array(col, np.float32) * m
        n = field(self.w, self.h, 70, seed + 11, 4) - .5
        fine = np.random.default_rng(seed).random((self.h, self.w), np.float32) - .5
        keep = self.keep = 1 - self.blunt()
        self.rgb *= (1 + (n * 2 * wear + fine * .035) * keep)[..., None]
        # rain and oil streaks running down from the seams
        ink = np.asarray(self.dark, np.float32) / 255 * keep
        self.dark = Image.fromarray((ink * 255).astype(np.uint8))
        st = np.asarray(Image.fromarray((ink * 255).astype(np.uint8)).resize((self.w, max(self.h // 14, 1)), Image.BOX).resize((self.w, self.h), Image.BILINEAR), np.float32) / 255
        self.rgb *= (1 - .35 * np.clip(st, 0, 1))[..., None]
        halo = np.asarray(self.dark.filter(ImageFilter.GaussianBlur(2.2)), np.float32) / 255
        lines = 1.0 if self.a.relief is None else .62            # a pressed seam needs less ink
        self.rgb *= (1 - .45 * lines * halo)[..., None]
        self.rgb *= (1 - .62 * lines * ink)[..., None]
        li = np.asarray(self.light, np.float32)[..., None] / 255 * keep[..., None]
        self.rgb += (np.array([190, 188, 170]) - self.rgb) * li * .45 * lines
        im = Image.fromarray(np.clip(self.rgb, 0, 255).astype(np.uint8))
        self.a.img.paste(im, (self.r["x"], self.r["y"]))
        if self.a.relief is not None:
            self.press(ink, seed)

    def press(self, ink, seed):
        """Seams and screws lie a little under the skin, the sheets between the frames are never quite flat, and the
        sheen changes from sheet to sheet, less where dirt and streaks lie."""
        x, y, w, h = (self.r[k] for k in "xywh")
        soft = np.asarray(Image.fromarray((ink * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(.7)), np.float32) / 255
        wave = field(w, h, .30 * self.ppm, seed + 71, 1) - .5
        self.a.relief[y:y + h, x:x + w] = -soft * 1.5 + wave * .30 * self.ppm * .055 * self.keep
        k = self.a.SIZE // self.a.orm.size[0]
        sw, sh = max(w // k, 1), max(h // k, 1)
        patch = field(sw, sh, .55 * self.ppm / k, seed + 5, 3)
        dirt = np.asarray(Image.fromarray((ink * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)).resize((sw, sh), Image.BOX), np.float32) / 255
        rough = np.clip(.47 + (patch - .5) * .30 + dirt * .5, .3, .9)
        o = np.stack([np.full_like(rough, 255), rough * 255, np.zeros_like(rough)], -1).astype(np.uint8)
        self.a.orm.paste(Image.fromarray(o), (x // k, y // k))


class Camo:
    """Two greens-and-browns over a light belly, one field for the whole aircraft."""

    def __init__(self, a, b, belly, seed, cell=1.5, bias=.5, ppm=40):
        self.a, self.b, self.belly, self.ppm = (np.array(c, np.float32) for c in (a, b, belly, ppm))
        self.ppm = ppm
        self.f = field(22 * ppm, 8 * ppm, cell * ppm, seed, 3)
        self.g = field(22 * ppm, 8 * ppm, .8 * ppm, seed + 5, 2)
        self.bias = bias

    def _s(self, f, X, Y):
        u = np.clip((X + 1.5) * self.ppm, 0, f.shape[1] - 1.001)
        v = np.clip((Y + 3) * self.ppm, 0, f.shape[0] - 1.001)
        i, j = u.astype(int), v.astype(int)
        u, v = u - i, v - j
        return (f[j, i] * (1 - u) + f[j, i + 1] * u) * (1 - v) + (f[j + 1, i] * (1 - u) + f[j + 1, i + 1] * u) * v

    def paint(self, X, Y, belly):
        """belly: how far the texel is above the belly colour's edge (m), or None."""
        t = np.clip((self._s(self.f, X, Y) - self.bias) * 45 + .5, 0, 1)[..., None]
        c = self.a * t + self.b * (1 - t)
        if belly is not None:
            w = np.clip((belly + (self._s(self.g, X, Y) - .5) * .22) * 14 + .5, 0, 1)[..., None]
            c = c * w + self.belly * (1 - w)
        return c.astype(np.float32)


# --- instruments ---------------------------------------------------------------------------------------
class Panel:
    """An instrument panel drawn at `ss` times its atlas size and scaled down. Coordinates are
    metres from the panel's lower left corner."""
    SS = 3

    def __init__(self, atlas, name, w, h, x, y, ppm, col=(74, 128, 128)):
        atlas.region(name, x, y, int(w * ppm), int(h * ppm), 0, 0, ppm)
        self.a, self.name, self.wm, self.hm, self.k = atlas, name, w, h, ppm * self.SS
        self.im = Image.new("RGB", (int(w * self.k), int(h * self.k)), col)
        self.d = ImageDraw.Draw(self.im)
        self.col = col

    def p(self, u, v):
        return u * self.k, self.im.height - v * self.k

    def _box(self, u, v, w, h):
        x, y = self.p(u, v)
        return (x - w * self.k / 2, y - h * self.k / 2, x + w * self.k / 2, y + h * self.k / 2)

    def plate(self, u, v, w, h, col=(24, 25, 26), edge=(12, 12, 12), screws=True):
        b = self._box(u, v, w, h)
        self.d.rounded_rectangle(b, .006 * self.k, fill=col, outline=edge, width=max(1, int(.0012 * self.k)))
        if screws:
            r = .0028 * self.k
            for x in (b[0] + 2.4 * r, b[2] - 2.4 * r):
                for y in (b[1] + 2.4 * r, b[3] - 2.4 * r):
                    self.d.ellipse((x - r, y - r, x + r, y + r), fill=(120, 120, 116))

    def dial(self, u, v, r, needle=40, big=12, arc=(0, 360), kind="", face=(14, 14, 15), needles=1):
        self.a.dials.setdefault(self.name, []).append((u, v, r, kind))
        x, y = self.p(u, v)
        k = self.k
        R = r * k
        self.d.ellipse((x - R * 1.16, y - R * 1.16, x + R * 1.16, y + R * 1.16), fill=(20, 21, 22), outline=(70, 72, 72), width=max(1, int(R * .05)))
        self.d.ellipse((x - R, y - R, x + R, y + R), fill=face)
        if kind == "att":
            c = R * .80
            self.d.pieslice((x - c, y - c, x + c, y + c), 180, 360, fill=(96, 142, 170))
            self.d.pieslice((x - c, y - c, x + c, y + c), 0, 180, fill=(58, 44, 32))
            self.d.line((x - c, y, x + c, y), fill=(230, 230, 225), width=max(1, int(R * .04)))
            for i in range(-3, 4):
                if i:
                    self.d.line((x - R * .16, y + i * R * .19, x + R * .16, y + i * R * .19), fill=(225, 225, 220), width=max(1, int(R * .025)))
            self.d.line((x - R * .55, y, x - R * .2, y, x - R * .1, y + R * .1), fill=(240, 150, 40), width=max(1, int(R * .06)))
            self.d.line((x + R * .55, y, x + R * .2, y, x + R * .1, y + R * .1), fill=(240, 150, 40), width=max(1, int(R * .06)))
        n = big * 5
        for i in range(n + (1 if arc[1] - arc[0] < 360 else 0)):
            a = math.radians(arc[0] + (arc[1] - arc[0]) * i / n - 90)
            q = .84 if kind == "att" else (.74 if i % 5 == 0 else .84)
            w = .045 if i % 5 == 0 else .02
            self.d.line((x + math.cos(a) * R * q, y + math.sin(a) * R * q, x + math.cos(a) * R * .94, y + math.sin(a) * R * .94), fill=(228, 228, 218), width=max(1, int(R * w)))
            if i % 5 == 0 and kind != "att":
                qx, qy, t = x + math.cos(a) * R * .60, y + math.sin(a) * R * .60, R * .055
                self.d.rectangle((qx - t, qy - t * 1.3, qx + t, qy + t * 1.3), fill=(200, 200, 190))
        if kind != "att":
            for j in range(needles):
                a = math.radians(needle + j * 118 - 90)
                self.d.line((x - math.cos(a) * R * .16, y - math.sin(a) * R * .16, x + math.cos(a) * R * (.76 - .2 * j), y + math.sin(a) * R * (.76 - .2 * j)), fill=(245, 245, 235), width=max(1, int(R * .06)))
            c = R * .10
            self.d.ellipse((x - c, y - c, x + c, y + c), fill=(60, 60, 60))
        # a sheen of glass
        self.d.arc((x - R * .9, y - R * .9, x + R * .9, y + R * .9), 200, 250, fill=(70, 74, 78), width=max(1, int(R * .05)))

    def switches(self, u0, u1, v, n, lab=True, cap=False):
        k = self.k
        for i in range(n):
            u = u0 + (u1 - u0) * i / max(n - 1, 1)
            x, y = self.p(u, v)
            r = .0052 * k
            self.d.ellipse((x - r, y - r, x + r, y + r), fill=(150, 150, 146), outline=(30, 30, 30))
            self.d.line((x, y, x, y - r * 2.1), fill=(214, 214, 208), width=max(1, int(r * .7)))
            if cap:
                self.d.rectangle((x - r * 1.3, y - r * 3.2, x + r * 1.3, y - r * .4), fill=(150, 34, 26))
            if lab:
                self.d.rectangle((x - r * 1.5, y + r * 1.8, x + r * 1.5, y + r * 2.5), fill=(190, 190, 184))

    def lamps(self, u, v, w, h, nx, ny, cols=((150, 120, 30), (120, 30, 24), (36, 90, 44))):
        for i in range(nx):
            for j in range(ny):
                b = self._box(u - w / 2 + (i + .5) * w / nx, v - h / 2 + (j + .5) * h / ny, w / nx * .84, h / ny * .74)
                self.d.rectangle(b, fill=cols[(i * 7 + j * 3) % len(cols)] if (i * 5 + j) % 4 == 0 else (38, 40, 36), outline=(10, 10, 10))

    def knob(self, u, v, r):
        x, y = self.p(u, v)
        R = r * self.k
        self.d.ellipse((x - R * 1.3, y - R * 1.3, x + R * 1.3, y + R * 1.3), fill=(44, 46, 46))
        self.d.ellipse((x - R, y - R, x + R, y + R), fill=(16, 16, 16), outline=(92, 92, 90))
        self.d.line((x, y, x, y - R * .9), fill=(230, 230, 224), width=max(1, int(R * .18)))

    def label(self, u, v, w):
        x, y = self.p(u, v)
        self.d.rectangle((x - w * self.k / 2, y - .0016 * self.k, x + w * self.k / 2, y + .0016 * self.k), fill=(206, 206, 198))

    def rim(self):
        w = max(2, int(.0035 * self.k))
        self.d.rectangle((0, 0, self.im.width - 1, self.im.height - 1), outline=tuple(int(c * .55) for c in self.col), width=w)

    def finish(self):
        r = self.a.regions[self.name]
        self.a.img.paste(self.im.resize((r["w"], r["h"]), Image.LANCZOS), (r["x"], r["y"]))

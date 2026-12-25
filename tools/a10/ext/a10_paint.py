"""The A-10A's paint: the 1991 "European I" scheme (two greens and charcoal, wrapped round), panel lines from the
drawing, rivets, stencils, soot, and the markings."""
import math

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import a10_hull as H
import heli_lib as S
import mil_lib as K
import paint as P

GREEN, GREEN2, GREY = (58, 72, 58), (84, 91, 64), (66, 68, 70)          # FS 34092, 34102, 36081
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
NAC_R = .75


class Flat:
    """A 'loft' whose girth is a straight run of v."""
    def __init__(self, x0, x1, y0, y1):
        self.x0, self.x1, self.y0, self.y1 = x0, x1, y0, y1

    def side(self, x, n):
        return [(self.y0 + (self.y1 - self.y0) * i / n, .5) for i in range(n + 1)]

    def half(self, x, y):
        return .5


def flat_canvas(a, name, loft):
    """A canvas on a Flat: its girth starts at 0 whatever the loft's first y is, and so must the region while it is painted."""
    whole = a.regions[name]
    a.regions[name] = dict(whole, v0=whole["v0"] - loft.y0)
    c = P.Canvas(a, name, loft)
    a.regions[name] = whole
    return c


class Lizard:
    """Three colours in broad soft-edged bands over the whole aircraft, the same field from above and from the side."""
    def __init__(self, seed=8, ppm=24):
        self.k = ppm
        self.f = P.field(26 * ppm, 26 * ppm, 2.3 * ppm, seed, 2)
        self.g = P.field(26 * ppm, 26 * ppm, 2.1 * ppm, seed + 40, 2)
        self.q = [np.quantile(self.f, .37), np.quantile(self.g, .46)]

    def _s(self, f, U, V):
        u = np.clip((U + 4) * self.k, 0, f.shape[1] - 1.01)
        v = np.clip((V + 12) * self.k, 0, f.shape[0] - 1.01)
        i, j = u.astype(int), v.astype(int)
        u, v = u - i, v - j
        return (f[j, i] * (1 - u) + f[j, i + 1] * u) * (1 - v) + (f[j + 1, i] * (1 - u) + f[j + 1, i + 1] * u) * v

    def paint(self, X, Sd, Y):
        """X aft, Sd outboard, Y up (metres): bands lean across the airframe."""
        U, V = X + .35 * Y, Sd * 1.0 + 1.15 * Y
        a = np.clip((self._s(self.f, U, V) - self.q[0]) * 55 + .5, 0, 1)[..., None]
        c = np.clip((self._s(self.g, U, V) - self.q[1]) * 55 + .5, 0, 1)[..., None]
        rgb = np.array(GREY, np.float32) * (1 - a) + a * (np.array(GREEN, np.float32) * c + np.array(GREEN2, np.float32) * (1 - c))
        return rgb.astype(np.float32)


# regions: wings lie span along u, distance back from x = 6.8 along v (downward)
WX, WS = 6.80, .55
def layout(a):
    a.sw_box, a.sw_at = (1660, 2046), [1660, 2020]
    a.region("hull", 0, 0, 1640, 545, 0.0, 0, 200)
    a.region("tail", 0, 548, 1660, 545, 8.0, 0, 200)
    a.region("wingt", 0, 1096, 1330, 474, WS, -(WX + 3.24), 146)
    a.region("wingb", 0, 1572, 1330, 474, WS, -(WX + 3.24), 146)
    a.region("nac", 1664, 0, 384, 300, 9.70, 0, 118)
    a.region("fin", 1664, 304, 330, 440, 13.75, 1.45, 142)
    a.region("stab", 1664, 748, 380, 270, .35, -(14.0 + 1.92), 140)
    a.region("pod", 1336, 1096, 540, 250, 5.88, 0, 138)
    a.region("canopy", 1336, 1350, 470, 170, 2.70, 2.80, 180)
    a.region("decal", 1336, 1524, 320, 500, 0, 0, 100)


def rect(c, x, y, w, h, r=.02, **k):
    c.poly([(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)], r=r, **k)


def stencils(c, items, col=(24, 25, 24)):
    rng = np.random.default_rng(4)
    for x, y, n, rows in items:
        for j in range(rows):
            u = x
            for _ in range(n):
                w = float(rng.uniform(.006, .016))
                rect(c, u + w / 2, y - j * .026, w, .009, 0, k=0, fill=col)
                u += w + .007


def skin_paint(a):
    z = Lizard()
    BODY = H.BODY
    # --- fuselage in two halves ---
    for nm, x0, x1 in (("hull", 0, 8.2), ("tail", 8.0, 16.3)):
        c = P.Canvas(a, nm, BODY)
        c.rgb = z.paint(c.X, c.S, c.Y)
        for x in (.56, 1.10, 1.58, 2.15, 3.98, 5.85, 6.40, 7.40, 9.0, 10.0, 12.2, 13.5, 15.2, 15.45):
            if x0 <= x <= x1:
                c.ring(x)
        for x in np.arange(2.6, 15, .46):
            if x0 < x < x1:
                c.ring(x, 38, .07)
        L = lambda *p, **k: c.line(*p, **k) if min(q[0] for q in p) < x1 and max(q[0] for q in p) > x0 else None      # noqa: E731
        R = lambda x, y, w, h, *q, **k: rect(c, x, y, w, h, *q, **k) if x0 < x < x1 else None                         # noqa: E731
        L((.56, 2.02), (2.15, 2.02), k=170, rivets=.05); L((.56, 2.28), (1.58, 2.66), k=150, rivets=.05)
        L((1.58, 2.55), (2.15, 2.55), k=150, rivets=.05); L((2.15, 1.68), (7.9, 1.68), k=120, rivets=.05)
        L((3.98, 2.71), (5.85, 2.70), k=160, rivets=.05); L((3.98, 3.10), (8.0, 2.98), k=140, rivets=.05); L((8.0, 2.98), (13.5, 2.66), k=130, rivets=.05)
        L((6.4, 2.34), (7.4, 2.33), k=130, rivets=.05); L((8.2, 1.95), (13.6, 2.10), k=90, rivets=.06)
        L((2.72, 2.87), (2.86, 2.55), (3.95, 2.55), k=170, rivets=.05)
        # gun bay louvre door, ammunition doors, avionics doors, ladder bay, the steps
        R(2.68, 2.10, .62, .50, .08, k=200, rivets=.045)
        if x0 < 2.68 < x1:
            for i in range(5):
                for y in (1.98, 2.20):
                    rect(c, 2.45 + i * .115, y, .012, .11, 0, k=235, fill=(20, 21, 20))
            c.disc(2.24, 2.21, .055, fill=(24, 24, 22))
        for x, y, w, h, f in ((3.09, 2.17, .12, .22, 1), (3.40, 2.16, .36, .78, 0), (3.66, 2.30, .10, .20, 1), (3.84, 2.18, .13, .15, 1), (3.84, 1.84, .12, .07, 1), (4.10, 2.81, .10, .10, 1), (4.26, 2.90, .54, .37, 0), (4.85, 2.90, .60, .37, 0), (5.50, 2.90, .62, .37, 0),
                              (5.31, 2.80, .10, .09, 1), (4.21, 1.90, .28, .18, 0), (5.49, 1.98, .66, .43, 0), (6.25, 2.46, .11, .11, 1), (4.77, 2.45, .07, .05, 1), (1.77, 1.90, .16, .12, 0), (1.32, 2.18, .5, .28, 0), (1.86, 2.28, .54, .5, 0), (7.0, 2.7, .7, .3, 0),
                              (8.4, 2.75, .5, .3, 0), (9.5, 2.75, .6, .3, 0), (10.6, 1.98, .5, .22, 0), (11.55, 2.05, .5, .22, 0), (12.6, 2.2, .7, .3, 0), (13.0, 1.98, .4, .12, 0), (14.4, 2.45, .5, .25, 0), (14.4, 2.05, .6, .2, 0)):
            R(x, y, w, h, .02, k=190 if f else 160, rivets=0 if f else .05, **({"fill": (30, 32, 29)} if f == 1 and h < .13 else {}))
        # refuelling slipway markings and the anti-glare panel ahead of the windscreen
        if nm == "hull":
            m = np.clip(np.minimum((.175 - c.S) * 90, np.minimum((c.X - .60) * 90, (1.52 - c.X) * 90)) + .5, 0, 1) * (c.Y > 2.3)
            c.rgb = c.rgb * (1 - m[..., None]) + np.array((44, 46, 46), np.float32) * m[..., None]
            q = np.clip((.006 - np.abs(c.S - .180)) * 260 + .5, 0, 1) * (c.X > .62) * (c.X < 1.5) * (c.Y > 2.3) * .7
            c.rgb = c.rgb * (1 - q[..., None]) + np.array((150, 150, 140), np.float32) * q[..., None]
            # the false canopy painted under the nose
            top = (c.Y < 1.72) & (c.S < .42 - .20 * np.clip((c.X - 3.4) / 1.2, 0, 1) - .22 * np.clip((2.2 - c.X) / .6, 0, 1)) & (c.X > 1.75) & (c.X < 4.6)
            c.rgb[top] = (46, 47, 48)
            c.smoke(.30, 1.72, 2.6, .16, .55)
        stencils(c, [q for q in [(1.05, 2.12, 7, 2), (2.36, 2.44, 12, 1), (2.36, 1.80, 9, 2), (3.28, 2.62, 10, 2), (4.1, 2.62, 9, 1), (4.05, 2.03, 7, 1), (5.2, 2.24, 9, 1), (6.05, 2.60, 7, 2), (4.95, 2.62, 6, 1), (8.6, 2.5, 8, 2), (10.2, 2.55, 8, 1), (12.2, 2.05, 9, 2), (13.7, 2.5, 6, 1)] if x0 < q[0] < x1])
        if nm == "tail":
            c.smoke(11.5, 2.04, 3.2, .10, .8, .02)
            c.smoke(12.9, 2.75, 3.4, .20, .35)
            for i in range(6):
                R(10.75 + i * .22, 2.93 - i * .012, .20, .05, .004, k=150)
        else:
            d = np.clip((1.72 - c.Y) / .3, 0, 1)[..., None] * .14
            c.rgb = c.rgb * (1 - d) + np.array([128, 116, 92], np.float32) * d
        c.finish(21 if nm == "hull" else 22, .12)
    # --- wings: y in the canvas is minus x ---
    for nm in ("wingt", "wingb"):
        c = flat_canvas(a, nm, Flat(WS, WS + 9.2, -(WX + 3.24), -WX))
        up = nm == "wingt"
        X = -c.Y
        c.rgb = z.paint(X, c.X, np.full_like(X, 1.9 if up else 1.2))
        V = lambda s: H.wsec(s)[0]                # noqa: E731
        for xx in (7.47, 8.66, 8.90):
            c.line((.68, -xx), (8.3, -xx - (0 if xx > 8 else .25)), k=150, rivets=.055)
        for s in (.98, 2.23, 2.9, 3.22, 4.62, 5.09, 6.36, 7.98, 8.38):
            c.line((s, -V(s) - .01), (s, -9.9), k=165, rivets=.055)
        for s in np.arange(1.3, 8.3, .39):
            c.line((s, -7.5), (s, -8.95), k=60, rivets=.08)
        for s0, s1, xx in ((.98, 2.8, 9.56), (2.99, 5.04, 9.50), (.98, 2.8, 9.74), (2.99, 5.04, 9.62)):
            c.line((s0, -xx), (s1, -xx + (.0 if s0 < 2 else .06)), k=130)
        for s, x, r in ((2.3, 7.72, .10), (4.2, 7.9, .07), (6.9, 8.1, .06)):
            c.disc(s, -x, r)
        for s, x, w, h in ((1.5, 8.1, .5, .4), (3.7, 8.2, .5, .35), (4.9, 8.1, .4, .35), (6.0, 8.2, .5, .3), (7.3, 8.3, .4, .25)):
            rect(c, s, -x, w, h, .03, k=130, rivets=.055)
        c.line((5.2, -9.02), (7.95, -8.98), k=110)
        if up:
            m = np.clip(np.minimum(1.42 - c.X, X - 7.2) * 80 + .5, 0, 1) * (c.X > .72)       # walkway by the root
            c.rgb *= (1 - .22 * m)[..., None]
            c.line((1.42, -7.2), (1.42, -8.9), k=120)
        stencils(c, [(1.7, -8.75, 8, 1), (3.4, -8.75, 8, 1), (5.4, -8.60, 8, 1), (6.6, -8.60, 8, 1), (3.3, -7.62, 7, 2), (6.5, -7.8, 7, 2)])
        c.finish(27 if up else 28, .12)
    # --- engine cowls: v runs round from the bottom to the top ---
    c = P.Canvas(a, "nac", Flat(9.7, 13.0, 0, math.pi * NAC_R))
    c.rgb = z.paint(c.X, 1.45 + NAC_R * np.sin(c.Y / NAC_R), 3.0 - NAC_R * np.cos(c.Y / NAC_R))
    for x in (9.98, 10.17, 10.92, 12.24):
        c.ring(x)
    for x in (10.5, 11.3, 11.7, 12.6):
        c.ring(x, 60, .08)
    for v in (.06, .92, 2.1):
        c.seam_v(v, 10.17, 12.24, 150)
    rect(c, 12.32, 1.55, .20, .34, .02, k=170); rect(c, 11.6, 1.5, .3, .2, .02, rivets=.05); rect(c, 10.6, 1.4, .25, .16, .02)
    lip = np.clip((9.88 - c.X) * 60 + .5, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - lip) + np.array((70, 72, 72), np.float32) * lip
    stencils(c, [(10.3, 1.2, 8, 2), (11.0, 1.0, 9, 2), (12.0, 1.9, 6, 1)])
    c.finish(23, .12)
    # --- fin, stabiliser, pods, canopy frame ---
    c = flat_canvas(a, "fin", Flat(13.75, 16.1, 1.45, 4.56))
    c.rgb = z.paint(c.X, np.full_like(c.X, 1.5), c.Y)
    c.line((13.9, 2.20), (14.34, 2.20), (14.34, 1.98), (15.3, 2.03), k=140, rivets=.05); c.line((14.34, 2.2), (14.68, 4.35), k=130, rivets=.05); c.line((14.3, 4.35), (15.72, 4.35), k=160, rivets=.05)
    for y in (2.75, 3.3, 3.85):
        c.line((14.5, y), (15.25, y), k=80, rivets=.06)
    rect(c, 15.34, 3.27, .10, .06, 0, k=170)
    c.finish(29, .12)
    c = flat_canvas(a, "stab", Flat(.35, 3.05, -15.92, -14.0))
    c.rgb = z.paint(-c.Y, c.X, np.full_like(c.X, 2.2))
    c.line((.4, -14.36), (2.84, -14.36), k=150, rivets=.05); c.line((.4, -15.10), (2.84, -15.10), k=130, rivets=.05)
    for s in (.7, 1.38, 2.0, 2.62):
        c.line((s, -14.1), (s, -15.1), k=100, rivets=.06)
    c.line((1.62, -15.88), (1.62, -15.70), (2.67, -15.70), (2.67, -15.88), k=150)
    c.finish(30, .12)
    c = P.Canvas(a, "pod", H.POD)
    c.rgb = z.paint(c.X, 2.6 + c.S, c.Y)
    for x in (6.28, 7.05, 8.0, 8.9):
        c.ring(x)
    c.line((6.0, 1.55), (9.5, 1.70), k=130, rivets=.05); rect(c, 7.5, 1.78, .5, .16, .02, rivets=.05); rect(c, 8.4, 1.6, .5, .16, .02, rivets=.05)
    stencils(c, [(6.5, 1.72, 8, 2), (8.2, 1.80, 7, 1)])
    c.finish(31, .12)
    c = flat_canvas(a, "canopy", Flat(2.7, 5.3, 2.80, 3.74))
    c.rgb = z.paint(c.X, np.full_like(c.X, .4), c.Y)
    c.line((3.0, 2.955), (5.15, 3.33), k=150, rivets=.05)
    c.finish(32, .10)


def unwrap_faces(ob, fn):
    """UVs decided per face: fn(face) gives the function for its corners."""
    me = ob.data
    uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    idx = {i for i, m in enumerate(me.materials) if m and m.name == K.SKIN}
    for p in me.polygons:
        if p.material_index in idx:
            f = fn(p)
            for li in p.loop_indices:
                uvl.data[li].uv = f(me.vertices[me.loops[li].vertex_index].co)


def unwrap_all(a, b):
    tab, pod = K.girth_table(H.BODY), K.girth_table(H.POD)
    inv = H.F.inv

    def hull(p):
        r = "hull" if inv(p.center)[0] < H.SPLIT else "tail"

        def fn(v):
            x, y, s = inv(v)
            return a.uv(r, x, K.girth(tab, x, y, s))
        return fn

    def wing(p):
        r = "wingt" if p.normal.z > 0 else "wingb"
        return lambda v: a.uv(r, abs(v[0]), -inv(v)[0])

    def nac(v):
        sd = 1 if v[0] > 0 else -1
        c, ax = b.eng_c["R" if sd > 0 else "L"]
        d = v - c
        d = d - ax * d.dot(ax)
        return a.uv("nac", inv(v)[0], math.atan2(abs(d.x), -d.z) * NAC_R)

    def podf(v):
        x, y, s = inv(v)
        return a.uv("pod", x, K.girth(pod, x, y, abs(s) - H.POD_S))
    side = lambda v: a.uv("fin", *inv(v)[:2])                       # noqa: E731
    for obs in b.nodes.values():
        for o in obs:
            n = o.name
            if n.startswith("A10_Hull"):
                unwrap_faces(o, hull)
            elif n.startswith(("A10_Wing", "A10_Flap", "A10_Aileron")):
                unwrap_faces(o, wing)
            elif n.startswith("A10_Nacelle"):
                K.unwrap(o, nac)
            elif n.startswith("A10_Pod"):
                K.unwrap(o, podf)
            elif n.startswith(("A10_Fin", "A10_Rudder")):
                K.unwrap(o, side)
            elif n.startswith(("A10_Stab", "A10_Elevator")):
                K.unwrap(o, lambda v: a.uv("stab", abs(v[0]), -inv(v)[0]))
            elif n.startswith("A10_CanopyFrame"):
                K.unwrap(o, lambda v: a.uv("canopy", *inv(v)[:2]))


# --- markings -------------------------------------------------------------------------------------------------
def decals(a, b):
    """Tail code, serial, stars and bars, crew name block, warning triangles: thin plates just off the skin, one set
    for each side so that they read correctly and carry the camouflage that lies under them."""
    z = Lizard()
    r = a.regions["decal"]
    INK, RED = (20, 21, 21), (120, 30, 24)
    fin = lambda x, y: (x, 1.5, y)                       # noqa: E731
    hull = lambda x, y: (x, H.BODY.half(x, y), y)        # noqa: E731
    font = lambda px: ImageFont.truetype(FONT, px)       # noqa: E731

    def word(s, px):
        w = int(font(px).getlength(s)) + 6
        return w, int(px * .80) + 4, lambda d, w, h: d.text((3, h - 3), s, font=font(px), fill=255, anchor="ls")

    def star(d, w, h):
        cx, cy, R = w / 2, h / 2, h * .43
        d.rectangle((4, cy - 10, w - 5, cy + 10), outline=255, width=3)
        d.ellipse((cx - R, cy - R, cx + R, cy + R), fill=255)
        d.polygon([(cx + math.sin(math.pi * k / 5) * R * (.95 if k % 2 == 0 else .37), cy - math.cos(math.pi * k / 5) * R * (.95 if k % 2 == 0 else .37)) for k in range(10)], fill=0)

    def eject(d, w, h):
        d.polygon([(3, 4), (w - 4, 4), (w / 2, h - 4)], outline=255, width=4)
        d.text((w / 2, 15), "EJECT", font=font(11), fill=255, anchor="mm"); d.text((w / 2, 27), "SEAT", font=font(11), fill=255, anchor="mm")
    items = [(*word("AR", 118), 14.93, 3.22, .74, fin, INK), (*word("81964", 46), 15.00, 2.60, .52, fin, INK), (*word("AF", 26), 14.58, 2.585, .17, fin, INK),
             (*word("U.S. AIR FORCE", 17), 6.60, 2.62, 1.05, hull, INK), (150, 80, star, 9.05, 2.50, .60, hull, INK), (60, 56, eject, 3.62, 2.78, .15, hull, RED)]
    for sd in (-1, 1):
        x0, y0 = r["x"] + (160 if sd > 0 else 0), r["y"]
        for w, h, draw, x, yy, wide, where, ink in items:
            high = wide * h / w
            if where is fin and sd > 0 and yy < 3:   # the starboard side reads back to front: AF still comes first
                x = 14.78 if wide > .3 else 15.20
            dx = 1 if sd < 0 else -1                 # the port side reads front to back
            half = H.fin_half if where is fin else H.BODY.half
            mask = Image.new("L", (w, h), 0)
            draw(ImageDraw.Draw(mask), w, h)
            U, V = np.meshgrid((np.arange(w) + .5) / w - .5, .5 - (np.arange(h) + .5) / h)
            X, Y = x + dx * wide * U, yy + high * V
            out = np.full_like(X, 1.5) if where is fin else np.vectorize(H.BODY.half)(X, Y)
            m = np.asarray(mask, np.float32)[..., None] / 255
            rgb = z.paint(X, out, Y) * (1 - m) + np.array(ink, np.float32) * m
            a.img.paste(Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)), (x0, y0))
            nu, nv = 8, 4
            pts = [(x + dx * wide * (i / nu - .5), yy + high * (j / nv - .5)) for j in range(nv + 1) for i in range(nu + 1)]
            fc = [(j * (nu + 1) + i, j * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i + 1, (j + 1) * (nu + 1) + i) for j in range(nv) for i in range(nu)]
            ob = S.mesh_object("decal", [H.D(px, py, sd * (half(px, py) + .006)) for px, py in pts], fc, b.m["skin"], True)
            uvl = ob.data.uv_layers.new(name="UVMap")
            for lp in ob.data.loops:
                j, i = divmod(lp.vertex_index, nu + 1)
                uvl.data[lp.index].uv = ((x0 + 2.5 + (w - 5) * i / nu) / a.SIZE, 1 - (y0 + h - 2.5 - (h - 5) * j / nv) / a.SIZE)
            b.add("frontdecal" if x < H.CUT else "decal", ob)
            y0 += h + 3

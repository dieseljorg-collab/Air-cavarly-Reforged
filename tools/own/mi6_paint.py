"""The Mi-6's paint: green and earth brown over a pale blue belly, panel lines and rivets from the drawing, soot
behind the exhausts, red stars, yellow 16, and the simple instrument panels."""
import math

import numpy as np
from PIL import Image, ImageDraw

import mi6_hull as H
import mil_lib as K
import own_lib as O
import paint as P
from uh1h_paint import gauge
from uh60_paint import Flat, Pan

PPM = 119.0
INK = (222, 222, 212)
GREEN, EARTH, BELLY = (82, 96, 66), (124, 108, 78), (128, 150, 160)
CAMO = P.Camo(GREEN, EARTH, BELLY, 31, 1.5, .47)
Q = .64                                        # the pattern is stretched to the long hull
NUM = "16"
TURQ = (62, 122, 120)


def layout(a):
    a.sw_box, a.sw_at = (1660, 2036), [1660, 2020]
    a.region("hullF", 0, 0, 2028, 640, -.03, 0)          # x -.03 .. 17.0
    a.region("hullA", 0, 642, 1400, 500, H.SPLIT - .02, 0, 100)          # x 17 .. 31
    a.region("cowl", 1402, 642, 420, 210, 3.40, 0, 84)
    a.region("cap", 1402, 854, 472, 230, 7.90, 0, 84)
    a.region("fin", 0, 1144, 470, 330, 27.5, 3.38, 84)
    a.region("tgb", 1824, 642, 100, 72, 31.10, 6.60, 84)
    a.region("wing", 472, 1144, 300, 580, 10.60, 1.0, 86)
    a.region("stab", 774, 1144, 150, 170, 25.55, .50, 82)
    a.region("tank", 926, 1144, 362, 118, 8.62, 0, 84)
    for i, sd in enumerate("LR"):
        a.region("star" + sd, 1290 + 112 * i, 1144, 110, 110, 0, 0)
        a.region("num" + sd, 1514 + 112 * i, 1144, 110, 84, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live, a.live_sub = {}, {}


def panels(a):
    p = Pan(a, "pMain", 1.44, .42, 926, 1264, 360, TURQ)
    g = lambda u, v, r, n=1: gauge(p, u, v, r, ["", "", "", "", "", "", "", ""], zero=200, span=310, minor=2, needle=.2 + (u * 7 + v * 3) % .6, needles=n, col=INK)          # noqa: E731
    for cx in (.30, 1.14):
        for du, v, r in ((-.17, .30, .042), (-.06, .30, .050), (.06, .30, .042), (.17, .30, .038), (-.17, .185, .038), (-.06, .175, .050), (.06, .185, .040), (.17, .19, .036), (-.12, .075, .034), (0, .065, .034), (.12, .075, .034)):
            g(cx + du, v, r)
    for i in range(4):
        for j in range(3):
            g(.60 + .08 * i, .34 - .085 * j, .032, 2)
    p.plate(.72, .070, .30, .075, (40, 70, 70)); p.tog(.60, .84, .070, 7)
    p.finish()
    p = Pan(a, "pCon", .28, .86, 1452, 1264, 240, (46, 84, 84))
    for i in range(6):
        p.plate(.14, .075 + .142 * i, .25, .126, (30, 34, 35)); p.tog(.05, .23, .095 + .142 * i, 4); p.kn(.08, .045 + .142 * i, .012, .016); p.kn(.20, .045 + .142 * i, .012, .016)
    p.finish()
    p = Pan(a, "pOver", .52, .48, 1524, 1264, 240, (46, 84, 84))
    for i in range(3):
        for j in range(3):
            p.plate(.09 + .17 * i, .08 + .16 * j, .155, .145, (32, 36, 37)); p.tog(.04 + .17 * i, .14 + .17 * i, .10 + .16 * j, 3); p.tog(.04 + .17 * i, .14 + .17 * i, .06 + .16 * j, 3)
    p.finish()
    a.knobs, a.guards, a.toggles = {}, {}, {}
    rng = np.random.default_rng(6)
    for nm, w, h, x, y, ppm, col, lo in (("floor", 1.30, .98, 926, 1420, 190, (92, 96, 92), 62), ("pfloor", .5, .565, 1176, 1420, 190, (58, 62, 60), 44), ("quilt", 1.2, .9, 1274, 1420, 190, (134, 142, 124), 0)):
        p = P.Panel(a, nm, w, h, x, y, ppm, col)
        k = p.k
        if nm == "quilt":          # bare painted skin between stringers, rivet rows
            for i in range(4):
                yy = p.p(0, .1125 + .225 * i)[1]
                p.d.rectangle((0, yy - 7, w * k, yy + 7), fill=(150, 158, 138)); p.d.line((0, yy + 8, w * k, yy + 8), fill=(84, 90, 78), width=3)
                for j in range(24):
                    xx = (j + .5) * w * k / 24
                    p.d.ellipse((xx - 2, yy - 2, xx + 2, yy + 2), fill=(100, 106, 92))
            p.d.rectangle((0, 0, 12, h * k), fill=(150, 158, 138)); p.d.line((14, 0, 14, h * k), fill=(84, 90, 78), width=3)
        else:
            for _ in range(200):
                x0, y0, t = rng.random() * w * k, rng.random() * h * k, rng.random() * 6.3
                ln, c0 = (.01 + .05 * rng.random()) * k, int(lo + 50 * rng.random())
                p.d.line((x0, y0, x0 + math.cos(t) * ln, y0 + math.sin(t) * ln), fill=(c0, c0 + 2, c0), width=2)
            p.d.line((0, 1, w * k, 1), fill=(40, 42, 40), width=5); p.d.line((1, 0, 1, h * k), fill=(40, 42, 40), width=5)
        p.finish()


def base(c, edge=None, X=None, Y=None):
    X, Y = c.X if X is None else X, c.Y if Y is None else Y
    c.rgb = CAMO.paint(X * Q, Y * Q, None if edge is None else c.Y - edge)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .025), **k)


def slots(c, xs, y0, y1, slope=0.0, w=.035):
    for x in xs:
        d = slope * (x - xs[0])
        c.poly([(x, y0 + d), (x + w, y0 + d), (x + w, y1 + d), (x, y1 + d)], r=.012, fill=(16, 17, 16), k=170)


def belly_edge(x):
    """Where the pale belly ends: low on the hold, up along the tail boom."""
    return np.interp(x, [0, 1.2, 4, 15, 18, 20, 21, 30], [1.62, 1.32, 1.22, 1.22, 1.55, 2.45, 3.05, 3.12])


def hull(a, name, lo, hi):
    c = P.Canvas(a, name, H.POD)
    base(c, belly_edge(c.X))
    if name == "hullF":          # black round the crew's glass
        t = (np.clip((1.88 - c.X) * 30, 0, 1) * np.clip((c.Y - 2.72) * 30, 0, 1) * np.clip((c.X - 1.16) * 30, 0, 1) * np.clip((3.24 - c.Y) * 30, 0, 1))[..., None] * .75
        c.rgb = c.rgb * (1 - t) + np.array((44, 46, 44), np.float32) * t
    for x in (.13, 1.10, 2.56, 3.58, 6.62, 8.31, 9.68, 11.68, 13.50, 15.44, 16.90, 17.53, 19.27, 21.14, 23.2, 25.27, 27.40, 28.42):
        if lo < x < hi:
            c.ring(x)
    x = 4.35
    while x < 27:
        if lo < x < hi:
            c.ring(x, 48, .07)
        x += .76
    seg = lambda x0, y0, x1, y1, **k: c.line((max(x0, lo), y0 + (y1 - y0) * max(lo - x0, 0) / (x1 - x0)), (min(x1, hi), y0 + (y1 - y0) * (min(x1, hi) - x0) / (x1 - x0)), **{"k": 115, "rivets": .07, **k}) if x0 < hi and x1 > lo else None          # noqa: E731
    for q in ((3.58, 2.32, 15.44, 2.03), (3.58, 1.21, 15.44, 1.0), (3.58, .99, 15.44, .80), (3.6, 3.36, 11.7, 3.50), (15.47, 4.55, 21.14, 4.21), (13.5, 3.99, 16.4, 3.92), (16.4, 3.92, 17.53, 3.53), (17.53, 3.63, 20.58, 3.60), (15.47, 2.40, 17.0, 2.36), (21.36, 3.66, 27.2, 3.52), (24.88, 2.99, 27.4, 3.02), (13.5, 4.62, 15.44, 4.70)):
        seg(*q)
    if name == "hullF":
        for y in (1.95, 1.62):
            c.line((1.2, y), (3.5, y - .04), k=70, rivets=.06)
        c.poly([(1.40, 2.05), (1.50, 1.96), (2.38, 1.95), (2.38, 3.10), (2.32, 3.13), (1.92, 3.13)], r=.05, rivets=.06)
        rect(c, 2.76, 3.49, 1.90, 3.11, rivets=.06, r=.06)
        c.poly(H.DOOR_F, r=.08, rivets=.06); c.poly(H.DOOR_A, r=.08, rivets=.06)
        rect(c, 1.90, 2.18, 1.58, 1.79, rivets=.05); rect(c, 3.20, 3.52, 1.52, 1.75, rivets=.05); slots(c, [3.26, 3.36, 3.46], 1.56, 1.71, 0, .03)
        for x, y in ((3.28, 1.40), (3.25, 1.21), (14.67, 1.22), (5.05, 1.72), (6.9, 1.75)):
            c.disc(x, y, .045, k=170)
        c.poly([(.44, 1.52), (1.00, 1.46), (1.03, 2.28), (.98, 2.36), (.46, 2.18)], r=.05, rivets=.06)          # the navigator's door
        rect(c, 13.7, 15.2, 4.72, 4.86, rivets=.06)
        rub = np.exp(-((c.X - 14.05) / .55) ** 4 - ((c.Y - 1.16) / .16) ** 2)[..., None] * .3
        c.rgb = c.rgb * (1 - rub) + np.array([120, 116, 104], np.float32) * rub
        c.smoke(9.3, 4.35, 6.5, .55, .55); c.smoke(9.6, 3.9, 4.6, .32, .25)
    else:
        for x0, x1, y0, y1 in ((17.02, 17.24, 1.72, 1.99), (17.9, 18.19, 1.77, 2.16), (18.56, 18.70, 2.25, 2.33), (18.56, 18.70, 2.10, 2.16)):
            rect(c, x0, x1, y0, y1, rivets=.05)
        c.line((17.0, 1.20), (18.46, 1.48), (20.0, 2.05), k=110, rivets=.07); c.line((17.0, .76), (18.46, 1.09), (19.98, 1.84), k=110, rivets=.07)
        c.smoke(16.6, 4.3, 5.0, .55, .22); c.smoke(19.2, 2.05, 1.2, .16, .6)
    d = np.clip((1.05 - c.Y) / .5, 0, 1)[..., None] * .22
    c.rgb = c.rgb * (1 - d) + np.array([104, 95, 74], np.float32) * d
    c.finish(1 if name == "hullF" else 2, .09)


def skin_paint(a):
    hull(a, "hullF", -.02, H.SPLIT)
    hull(a, "hullA", H.SPLIT, 30.78)
    c = P.Canvas(a, "cowl", H.COWL)
    base(c)
    for x in (3.95, 5.74, 7.70):
        c.ring(x, 150, .06)
    for (x0, y0), (x1, y1) in (((3.95, 4.06), (7.7, 4.22)), ((3.95, 4.53), (7.7, 4.76))):
        c.line((x0, y0), (x1, y1), k=140, rivets=.06)
    slots(c, [4.90, 5.00, 5.10, 5.22, 5.42, 5.54, 5.64, 5.88, 5.98, 6.08, 6.33, 6.50, 6.66, 6.84, 6.96, 7.08, 7.20, 7.30, 7.40, 7.52], 3.78, 4.00, .035)
    slots(c, [5.32, 5.44, 5.56], 4.24, 4.48, .04); slots(c, [4.75, 4.85, 4.95, 5.3, 5.42, 5.95, 6.05, 6.3, 6.42, 6.54, 6.85, 6.97, 7.09, 7.3, 7.42], 4.835, 4.862, .05)
    c.disc(5.95, 4.38, .09, fill=(18, 18, 18)); rect(c, 6.55, 6.88, 4.25, 4.60, rivets=.06); c.disc(6.72, 4.36, .08, fill=(18, 18, 18)); rect(c, 7.02, 7.26, 4.31, 4.42); rect(c, 7.34, 7.58, 4.54, 4.66)
    c.finish(3, .09)
    c = P.Canvas(a, "cap", H.CAP)
    base(c)
    for x in (8.90, 9.72, 10.64, 11.82, 12.72):
        c.ring(x, 150, .06)
    c.line((9.6, 5.13), (12.7, 5.28), k=140, rivets=.06); c.line((9.5, 5.42), (11.8, 5.62), k=130, rivets=.06)
    slots(c, [9.62, 9.74, 9.86, 10.12, 10.24, 10.36], 5.28, 5.48, .03); slots(c, [8.0, 8.24, 8.36, 8.46, 8.62, 8.74, 8.84, 8.92, 9.08, 9.16, 9.24], 3.98, 4.22, .03)
    rect(c, 9.80, 10.55, 4.62, 5.02, rivets=.06); rect(c, 10.75, 11.7, 4.80, 5.10, rivets=.06)
    c.smoke(9.2, 4.75, 3.6, .55, .75); c.smoke(8.9, 5.2, 2.4, .3, .35)
    c.finish(4, .09)
    c = P.Canvas(a, "fin", Flat(27.5, 33.09, 3.38, 7.31))
    base(c)
    c.line((28.95, 3.55), (32.3, 7.2), k=140, rivets=.06)
    for q in (((29.15, 5.05), (29.95, 4.35)), ((30.4, 6.15), (31.0, 5.6)), ((28.2, 4.1), (28.85, 3.4)), ((32.0, 6.85), (32.7, 6.65)), ((29.6, 3.87), (30.7, 3.68))):
        c.line(*q, k=130, rivets=.06)
    c.poly([(31.38, 5.86), (32.02, 5.68), (32.38, 6.20), (31.78, 6.38)], r=.04, rivets=.06)
    c.finish(5, .09)
    c = P.Canvas(a, "tgb", Flat(31.10, 32.29, 6.60, 7.45))
    base(c)
    c.finish(6, .09)
    c = P.Canvas(a, "wing", Flat(10.60, 14.08, 1.0, 7.74))
    base(c, None, c.X, c.Y - 1)
    for q in (((10.9, 1.78), (13.5, 1.78)), ((10.9, 2.28), (13.5, 2.28)), ((11.62, 3.46), (11.62, 7.2)), ((11.95, 3.46), (11.95, 7.2)), ((12.50, 2.3), (12.27, 7.2)), ((12.95, 2.3), (12.60, 7.2)), ((11.2, 7.2), (12.9, 7.2)), ((10.9, 3.45), (12.1, 3.45)), ((12.1, 2.3), (12.1, 3.45)), ((11.1, 4.9), (11.62, 4.9)), ((11.62, 4.94), (11.95, 4.94)), ((11.95, 4.36), (12.4, 4.36)), ((12.8, 4.85), (13.1, 4.85))):
        c.line(*q, k=130, rivets=.07)
    c.finish(7, .09)
    c = P.Canvas(a, "stab", Flat(25.55, 27.38, .50, 2.57))
    base(c, None, c.X, c.Y)
    c.line((26.35, .6), (26.35, 2.14), k=140, rivets=.06); c.line((25.7, 2.15), (26.9, 2.15), k=130, rivets=.06)
    c.finish(8, .09)
    c = P.Canvas(a, "tank", Flat(8.62, 12.93, 0, 1.40))
    base(c, None, c.X, c.Y + 1)
    for x in (8.85, 9.18, 9.98, 11.18, 11.87, 12.75):
        c.line((x, .02), (x, 1.38), k=140, rivets=.06)
    c.line((8.9, .7), (12.7, .7), k=130, rivets=.06)
    c.finish(9, .10)
    markings(a)


# name: x span, y span on the hull
MARKS = {"star": ((16.30, 17.22 - .24), (2.95, 3.63)), "num": ((3.98, 4.86), (1.55, 2.22))}


def star(im):
    """The Soviet star: red, white and red edges."""
    d = 440
    im = im.resize((d, d), Image.BICUBIC)
    q = ImageDraw.Draw(im)
    for r, col in ((212, (170, 34, 28)), (196, (214, 210, 200)), (174, (170, 34, 28))):
        pts = []
        for k in range(10):
            a, rr = math.radians(-90 + 36 * k), r if k % 2 == 0 else r * .382
            pts.append((220 + rr * math.cos(a), 232 + rr * math.sin(a)))
        q.polygon(pts, fill=col)
    return im


def markings(a):
    src = a.img.copy()
    tab = K.girth_table(H.POD)
    for nm, (xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, xs=xs, ys=ys):
                x, y = xs[0] + (xs[1] - xs[0]) * t, ys[e]
                return a.px("hullF", x, K.girth(tab, x, y, H.POD.half(x, y)))
            O.lettering(a, nm + sd, NUM if nm == "num" else "", (206, 172, 52), corner, src=src, side=sd, fit=(.86, .92))
            if nm == "star":
                r = a.regions[nm + sd]
                bx = (r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])
                a.img.paste(star(a.img.crop(bx)).resize((r["w"], r["h"]), Image.LANCZOS), bx[:2])


def hull_uv(a, ob, tab):
    """The hull's paint lies in two rows: which one a face takes goes by its middle."""
    me = ob.data
    uvl = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    idx = {i for i, m in enumerate(me.materials) if m and m.name == K.SKIN}
    g = {}
    for p in me.polygons:
        if p.material_index not in idx:
            continue
        rg = "hullF" if H.F.inv(ob.matrix_world @ p.center)[0] < H.SPLIT else "hullA"
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            if vi not in g:
                x, y, s = H.F.inv(ob.matrix_world @ me.vertices[vi].co)
                g[vi] = (x, K.girth(tab, x, y, s))
            uvl.data[li].uv = a.uv(rg, *g[vi])


def unwrap_all(a, b):
    ht, ct, pt = K.girth_table(H.POD), K.girth_table(H.COWL), K.girth_table(H.CAP)
    by = lambda rg, t: (lambda v: a.uv(rg, H.F.inv(v)[0], K.girth(t, *H.F.inv(v))))          # noqa: E731
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    plan = lambda rg: (lambda v: a.uv(rg, H.F.inv(v)[0], abs(v.x)))          # noqa: E731

    def tank(v):
        x, y, s = H.F.inv(v)
        return a.uv("tank", x, .70 * (1 + math.atan2(y - H.TK[0], abs(s) - H.TK[1]) / math.pi))
    fns = (("MI6_Cowl", by("cowl", ct)), ("MI6_Cap", by("cap", pt)), ("MI6_Fin", flat("fin")), ("MI6_TGB", flat("tgb")), ("MI6_Wing", plan("wing")), ("MI6_WRoot", plan("wing")), ("MI6_Stab", plan("stab")), ("MI6_Tank", tank))
    for obs in b.nodes.values():
        for ob in obs:
            if ob.name.startswith(("MI6_Hull", "MI6_Clam")):
                hull_uv(a, ob, ht)
                continue
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

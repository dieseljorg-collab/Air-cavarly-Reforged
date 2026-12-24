"""The Viper's paint: the Marines' flat greys with seams, rivets and low-contrast markings, and the instrument panel
both cockpits share, drawn from a photo taken in the front seat of the real one."""
import math

import numpy as np
from PIL import Image, ImageDraw

import mil_lib as K
import own_lib as O
import paint as P
import ah1z_hull as H
import uh60_paint as UP
from uh60_paint import Flat, Pan

PPM = 165.0
GREY, TOP = (113, 120, 121), (91, 98, 100)          # the sides' grey, the darker upper one
PANEL, CON, PED = (.76, .285), (.62, .215), (.150, .235)          # instrument panel, side console, centre pedestal
px, py = H.px, H.py
X_FAIR, X_CHK, X_FIN, X_WING, X_STAB, X_TIP = px(322), px(201), px(699), 4.62, px(713), px(332)


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 1346, 454, px(163), 0)
    a.region("nac", 1350, 0, 660, 454, px(366), 0)
    a.region("tail", 0, 458, 912, 250, px(522), 0)
    a.region("fair", 1652, 458, 347, 166, X_FAIR, py(722))
    a.region("house", 1652, 628, 342, 200, px(387.6), 0)
    a.region("cheek", 0, 712, 594, 258, X_CHK, .50)
    a.region("fin", 598, 712, 330, 306, X_FIN, 1.40)
    a.region("wing", 932, 842, 284, 330, X_WING, .36)
    a.region("stab", 1220, 842, 212, 272, X_STAB, 0)
    a.region("tip", 1436, 842, 330, 78, X_TIP, 1.48)
    a.region("hood", 1770, 842, 160, 90, px(139), 0)
    a.region("spine", 0, 1168, 800, 44, px(504.5), 1.72)
    for i, sd in enumerate("LR"):
        a.region("army" + sd, 0, 1216 + 58 * i, 380, 56, 0, 0)
        a.region("num" + sd, 384 + 164 * i, 1216, 160, 92, 0, 0)
        a.region("serial" + sd, 384 + 164 * i, 1312, 160, 34, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq, a.live = {}, {}, {}, [], {}


INK, GRN, AMB, RED = (206, 208, 202), (76, 190, 96), (214, 160, 40), (196, 44, 34)


def panels(a):
    w, h = PANEL
    p = Pan(a, "pMain", w, h, 932, 458, 940, (27, 28, 30))
    # glareshield row: engine and lighting switches left, the round master lamp, warning legends right
    p.plate(.205, h - .027, .255, .040, (20, 21, 22))
    p.tog(.095, .122, h - .030, 2)
    for i in range(3):
        for j in range(2):
            b = p._box(.160 + .032 * i, h - .019 - .017 * j, .026, .012)
            p.d.rectangle(b, fill=(34, 35, 36), outline=(84, 86, 84), width=2)
            p.text(.160 + .032 * i, h - .019 - .017 * j, ("FIRE 1", "APU", "FIRE 2", "ARM", "TEST", "FUEL")[i * 2 + j], .0036, INK)
    p.plate(.283, h - .027, .040, .024, (15, 16, 16), (120, 122, 118), screws=False)
    p.dial(w / 2, h - .036, .0155, kind="att")
    a.live[0] = "attitude"
    p.plate(.555, h - .027, .255, .040, (20, 21, 22))
    for i, (t, c) in enumerate((("CAUT", AMB), ("WARN", RED), ("FIRE", RED), ("RTR", AMB), ("MSL", (40, 42, 42)))):
        b = p._box(.452 + .032 * i, h - .027, .026, .016)
        p.d.rectangle(b, fill=tuple(int(v * .62) for v in c), outline=(10, 10, 10), width=2)
        p.text(.452 + .032 * i, h - .027, t, .0040, (240, 236, 220))
    p.plate(.640, h - .027, .056, .022, (8, 10, 9), screws=False)
    p.text(.640, h - .022, "RADIO CALL", .0036, INK); p.text(.640, h - .032, "168401", .0050, GRN)
    # the cheeks: a round air vent high, keys and lamps low
    for sd, u in ((-1, .058), (1, w - .058)):
        x, y = p.p(u, .160)
        R = .031 * p.k
        p.d.ellipse((x - R * 1.2, y - R * 1.2, x + R * 1.2, y + R * 1.2), fill=(36, 37, 38))
        p.d.ellipse((x - R, y - R, x + R, y + R), fill=(6, 6, 7), outline=(58, 59, 60), width=5)
        for i in range(3):
            for j in range(3):
                b = p._box(u - .026 + .026 * i, .030 + .019 * j, .021, .012)
                if sd < 0:
                    p.d.rectangle(b, fill=(18, 19, 20), outline=(92, 94, 92), width=2)
                    p.text(u - .026 + .026 * i, .030 + .019 * j, ("AFT", "FWD", "BOTH", "UP", "DN", "AUTO", "NVG", "DAY", "OFF")[i + 3 * j], .0036, INK)
                else:
                    x, y = p.p(u - .026 + .026 * i, .030 + .019 * j)
                    p.d.ellipse((x - 7, y - 7, x + 7, y + 7), fill=(GRN, AMB, GRN, (40, 60, 44))[(i * 2 + j) % 4], outline=(8, 8, 8), width=2)
        p.label(u, .096, .05)
    for x in (.012, w - .012):
        for y in (.014, .14, h - .06):
            q = p.p(x, y)
            p.d.ellipse((q[0] - 7, q[1] - 7, q[0] + 7, q[1] + 7), fill=(92, 93, 92), outline=(8, 8, 8), width=2)
    p.finish()

    # a side console, front end to the right of the picture: rows of dzus panels
    w, h = CON
    p = Pan(a, "pCon", w, h, 1220, 1176, 800, (30, 31, 33))
    x = .004
    for i, (ln, t) in enumerate(((.115, "COMM"), (.090, "ICS"), (.130, "FLT CONTR"), (.090, "ENGINE"), (.105, "ASE"), (.066, "LTG"))):
        u = x + ln / 2
        p.plate(u, h / 2, ln - .004, h - .010, (36, 37, 39))
        p.text(u, h - .018, t, .0066, INK)
        if i == 0:
            p.screen(u, .150, .090, .030, (10, 26, 16), 2)
            p.keys(u, .072, .084, .080, 4, 4)
        elif i == 1:
            for r in range(3):
                for c in range(2):
                    p.kn(u - .020 + .040 * c, .045 + .045 * r, .010, .014)
        elif i == 2:
            for r in range(3):
                p.tog(u - .045, u + .045, .040 + .052 * r, 4)
        elif i == 3:
            p.guard(u - .020, .150); p.guard(u + .022, .150); p.tog(u - .024, u + .024, .085, 2); p.kn(u, .042, .015, .018)
        elif i == 4:
            for r in range(4):
                for c in range(3):
                    b = p._box(u - .030 + .030 * c, .040 + .036 * r, .024, .022)
                    p.d.rectangle(b, fill=(20, 21, 22), outline=(96, 98, 95), width=2)
                    if (r + c) % 3 == 0:
                        p.d.rectangle((b[0] + 6, b[1] + 6, b[2] - 6, b[1] + 14), fill=GRN)
        else:
            for r in range(4):
                p.kn(u, .040 + .040 * r, .009, .012)
        x += ln
    p.finish()

    # the pedestal under the small display: the alphabetic keypad, knobs beneath
    w, h = PED
    p = Pan(a, "pPed", w, h, 1720, 1176, 800, (33, 34, 36))
    p.plate(w / 2, .150, .132, .150, (22, 23, 24))
    p.screen(w / 2, .208, .110, .022, (9, 26, 15), 1)
    for j in range(6):
        for i in range(5):
            t = "ABCDEFGHIJKLMNOPQRSTUVWXYZ.-/+"[j * 5 + i]
            b = p._box(w / 2 - .046 + .023 * i, .182 - .0185 * j, .018, .0145)
            p.d.rounded_rectangle(b, 5, fill=(44, 45, 47), outline=(12, 12, 12), width=2)
            p.text(w / 2 - .046 + .023 * i, .182 - .0185 * j, t, .0080, INK)
    p.kn(.034, .040, .013, .016); p.kn(.075, .040, .009, .014); p.kn(.116, .040, .013, .016)
    p.finish()

    rng = np.random.default_rng(4)
    p = P.Panel(a, "floor", .6, .6, 1770, 936, 260, (50, 52, 53))          # rubber mat, scuffed
    k = p.k
    for i in range(40):
        y = (.0075 + .015 * i) * k
        p.d.line((0, y, .6 * k, y), fill=(64, 66, 67), width=4); p.d.line((0, y + 4, .6 * k, y + 4), fill=(38, 40, 40), width=3)
    for _ in range(80):
        x, y = rng.random() * .6 * k, rng.random() * .6 * k
        t, ln, c = rng.random() * 6.3, (.01 + .05 * rng.random()) * k, int(62 + 34 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c, c, c), width=2)
    p.finish()


def base(c, top=None, seed=3):
    """The sides' grey going over to the darker one on what faces up; `top` the height where it starts."""
    n = P.field(c.w, c.h, 150, seed, 3)[..., None] - .5
    c.rgb = np.array(GREY, np.float32) * (1 + n * .10)
    if top is not None:
        t = np.clip((c.Y - top) / .10 + (n[..., 0] * .8), 0, 1)[..., None]
        c.rgb = c.rgb * (1 - t) + np.array(TOP, np.float32) * (1 + n * .10) * t


def rect(c, p0, p1, y0, y1, **k):
    """A hatch between sheet pixels."""
    c.poly([(px(p0), py(y0)), (px(p1), py(y0)), (px(p1), py(y1)), (px(p0), py(y1))], r=k.pop("r", .02), **k)


L_ = lambda *q: [(px(a), py(b)) for a, b in q]          # noqa: E731


def skin_paint(a):
    c = P.Canvas(a, "hull", H.HULL)
    base(c, py(728))
    for q in (187.5, 240.5, 297, 327.5, 412, 470, 490):
        c.ring(px(q), 130, .05)
    c.line(*L_((165, 782), (224, 781.6)), k=135, rivets=.04)
    c.line(*L_((234, 781), (300, 781)), k=135, rivets=.04)
    c.line(*L_((300, 781), (520, 782)), k=135, rivets=.04)
    c.line(*L_((240, 773), (297, 768)), k=110, rivets=.04)
    c.line(*L_((300, 759), (490, 760)), k=110, rivets=.05)
    c.line(*L_((345, 806), (520, 797)), k=120, rivets=.05)
    rect(c, 312, 327, 733, 720, rivets=.03)
    rect(c, 346, 372, 781, 764, rivets=.03); rect(c, 376, 408, 802, 784, rivets=.03); rect(c, 414, 430, 800, 770, rivets=.03)
    rect(c, 420, 452, 757, 736, rivets=.03)
    rect(c, 172, 186, 781, 772, rivets=.03)
    rect(c, 477, 487, 788, 772, rivets=.03)
    c.disc(px(330), py(742.6), .055, k=160)
    # keep-clear chevron ahead of the engine's intake, the pilots' names under their windows
    for g in (0, 2.4):
        c.line(*L_((352 - g, 725), (334 - g, 735), (352 - g, 745)), k=0, hi=0)
        c.extra.append(([c.at(*q) for q in c._dense(L_((351, 725.4), (332.5, 735), (351, 744.6), (351, 742.6), (336.5, 735), (351, 727.4), (351, 725.4)))], (92, 98, 99)))
    star(c, px(319), py(751.5), .125)
    # walkways on the deck, soot under the exhausts, dust on the belly
    top = (c.S < .33) & (c.Y > py(724)) & (c.X > px(330))
    c.rgb[top] = c.rgb[top] * .5 + np.array([62, 64, 65], np.float32) * .5
    c.smoke(px(500), py(752), 1.2, .22, .40, up=-.03)
    dirt(c, .62)
    c.finish(1, .07)

    c = P.Canvas(a, "tail", H.HULL)
    base(c, None)
    for q in (524, 614, 711):
        c.ring(px(q), 135, .05)
    c.line(*L_((524, 799), (735, 777)), k=110, rivets=.05)
    c.line(*L_((524, 768.6), (752, 769.4)), k=110, rivets=.05)
    rect(c, 570, 584, 799, 791, rivets=.03); rect(c, 640, 654, 786, 775, rivets=.03)
    c.poly([(px(524), py(803)), (px(533), py(802.4)), (px(533), py(799.6)), (px(524), py(800.2))], fill=(186, 160, 52), k=60)
    c.smoke(px(516), py(757), 4.5, .26, .46, up=-.012)
    dirt(c, .95)
    c.finish(2, .07)

    c = P.Canvas(a, "nac", Flat(px(366), px(366) + 4, 0, 2.75))
    c.rgb = np.array(GREY, np.float32) * (1 + (P.field(c.w, c.h, 150, 8, 3)[..., None] - .5) * .10)
    t = np.clip((c.Y - 1.62) * 6, 0, 1) * np.clip((2.5 - c.Y) * 6, 0, 1)
    c.rgb = c.rgb * (1 - t[..., None]) + np.array(TOP, np.float32) * t[..., None]
    for q in (384.5, 412, 474, 499):
        c.ring(px(q), 150, .04)
    for v in (.72, 1.22, 1.75):
        c.seam_v(v, px(384.5), px(499), 120, .05)
    for q0, q1, v0, v1 in ((390, 404, .85, 1.12), (420, 438, .80, 1.14), (446, 466, .84, 1.12), (455, 463, 1.32, 1.62), (420, 440, 1.30, 1.65)):
        c.poly([(px(q0), v0), (px(q1), v0), (px(q1), v1), (px(q0), v1)], r=.03, k=140, rivets=.035)
    c.poly([(px(394), .93), (px(399.6), .93), (px(399.6), 1.05), (px(394), 1.05)], fill=(176, 178, 170), k=80)
    k = np.clip((c.X - px(512)) / .5, 0, 1)[..., None] * .55
    c.rgb = c.rgb * (1 - k) + np.array([46, 44, 42], np.float32) * k
    c.finish(3, .07)

    c = P.Canvas(a, "fair", Flat(X_FAIR, X_FAIR + 347 / PPM, py(722), py(722) + 166 / PPM))
    base(c, None, 9)
    c.rgb *= np.array(TOP, np.float32) / np.array(GREY, np.float32) * .5 + .5
    c.line(*L_((379.5, 720), (379.5, 683)), k=150, rivets=.035)
    c.line(*L_((345, 703), (411, 703)), k=100, rivets=.04)
    rect(c, 362, 377, 717, 700, rivets=.03); rect(c, 383, 404, 716, 707, rivets=.03); rect(c, 384, 400, 701, 694, rivets=.03)
    c.finish(4, .07)
    c = P.Canvas(a, "house", H.HOUSE)
    base(c, None, 10)
    c.rgb *= np.array(TOP, np.float32) / np.array(GREY, np.float32) * .5 + .5
    c.ring(px(432), 140, .04); c.ring(px(449), 150, .04)
    c.line(*L_((412, 706), (470, 710)), k=90, rivets=.04)
    rect(c, 452, 464, 719, 710, rivets=.03)
    c.finish(5, .07)

    c = P.Canvas(a, "cheek", Flat(X_CHK, X_CHK + 594 / PPM, .50, .50 + 258 / PPM))
    base(c, None, 11)
    c.line(*L_((203, 789.6), (288, 789.6)), k=140, rivets=.035)
    rect(c, 231, 285, 813, 791.6, rivets=.035); rect(c, 233, 256, 811, 793, k=80); rect(c, 259, 283, 811, 793, k=80)
    c.line(*L_((290.5, 807), (290.5, 772)), k=140, rivets=.035); c.line(*L_((326, 807), (326, 768)), k=140, rivets=.035)
    rect(c, 312, 323, 805, 788, rivets=.03)
    rect(c, 243, 257, 788.4, 785.6, fill=(150, 154, 146), k=80)
    c.finish(6, .07)

    c = P.Canvas(a, "fin", Flat(X_FIN, X_FIN + 2, 1.40, 1.40 + 306 / PPM))
    base(c, None, 12)
    c.line(*L_((718, 758), (775, 709)), k=140, rivets=.035); c.line(*L_((760, 771), (781, 727)), k=140, rivets=.035)
    c.line(*L_((735, 748), (776, 752)), k=130, rivets=.04); c.line(*L_((752, 729), (782, 732)), k=120, rivets=.04)
    c.poly(L_((738, 757), (757, 757), (763, 747), (745, 745)), r=.03, k=130, rivets=.035)
    c.finish(7, .07)
    for nm, fl, col, seams in (("wing", Flat(X_WING, X_WING + 284 / PPM, .36, 2.36), TOP, (((4.95, .55), (5.02, 2.2)), ((5.90, .55), (5.90, 2.2)), ((4.8, .98), (6.2, .98)), ((4.8, 1.55), (6.2, 1.55)))), ("stab", Flat(X_STAB, X_STAB + 212 / PPM, 0, 272 / PPM), TOP, (((13.95, .1), (13.95, 1.55)), ((13.1, .55), (14.2, .55)), ((13.2, 1.1), (14.2, 1.1)))), ("tip", Flat(X_TIP, X_TIP + 2, 1.48, 1.48 + 78 / PPM), GREY, (((4.62, 1.5), (4.62, 1.92)), ((5.85, 1.5), (5.85, 1.92)), ((4.5, 1.62), (6.2, 1.62)))), ("hood", Flat(px(139), px(139) + 160 / PPM, 0, 90 / PPM), TOP, (((.62, .02), (.62, .34)), ((.12, .27), (.9, .30)))), ("spine", Flat(px(504.5), px(504.5) + 800 / PPM, 1.72, 1.72 + 44 / PPM), GREY, (((9.6, 1.76), (9.6, 1.99)), ((10.8, 1.76), (10.8, 1.99)), ((12.0, 1.76), (12.0, 1.99))))):
        c = P.Canvas(a, nm, fl)
        base(c, None, len(nm) + 13)
        c.rgb *= np.array(col, np.float32) / np.array(GREY, np.float32)
        for p0, p1 in seams:
            c.line(p0, p1, k=130, rivets=.035)
        c.finish(8, .07)
    markings(a)


def dirt(c, y):
    d = np.clip((y - c.Y) / .30, 0, 1)[..., None] * .28
    c.rgb = c.rgb * (1 - d) + np.array([92, 88, 78], np.float32) * d


def star(c, x, y, r):
    """The national star and bars, in the low-contrast dark grey."""
    ink = (88, 94, 95)
    c.extra.append(([c.at(*q) for q in c._dense(O.rect((x - r * 2, x + r * 2), (y - r * .5, y + r * .36)) + [(x - r * 2, y - r * .5)])], ink))
    c.extra.append(([c.at(*q) for q in c._dense(O.rect((x - r * 1.8, x + r * 1.8), (y - r * .34, y + r * .20)) + [(x - r * 1.8, y - r * .34)])], GREY))
    c.extra.append(([c.at(*q) for q in K.disc_poly(x, y, r, 28)], ink))
    pts = []
    for i in range(10):
        t = math.pi / 2 + math.pi * i / 5
        q = r * (.97 if i % 2 == 0 else .38)
        pts.append((x + q * math.cos(t), y + q * math.sin(t)))
    c.extra.append(([c.at(*q) for q in c._dense(pts + pts[:1])], GREY))


MARKS = {"army": ("MARINES", (px(537), px(583)), (py(786.6), py(777.6))), "num": ("27", (px(308.5), px(328)), (py(768.4), py(759))), "serial": ("168401", (px(752), px(772)), (py(748.6), py(744.6)))}


def markings(a):
    tabs = K.girth_table(H.HULL)
    src = a.img.copy()
    for nm, (txt, xs, ys) in MARKS.items():
        rg = {"army": "tail", "num": "hull", "serial": "fin"}[nm]
        for sd in "LR":
            def corner(t, e, rg=rg, xs=xs, ys=ys):
                x = xs[0] + (xs[1] - xs[0]) * t
                if rg == "fin":
                    return a.px("fin", x, ys[e])
                return a.px(rg, x, K.girth(tabs, x, ys[e], H.HULL.half(x, ys[e])))
            O.lettering(a, nm + sd, txt, {"army": (92, 98, 99), "num": (34, 36, 37), "serial": (70, 75, 76)}[nm], corner, src=src, side=sd)


def decals(b):
    import bpy
    from mathutils import Vector
    fin = next(q for q in bpy.data.objects if q.name.startswith("AH1Z_Fin"))

    def fh(x, y):
        hit, p, _, _ = fin.ray_cast(H.D(x, y, 1.0), Vector((-1, 0, 0)))
        return p.x if hit else .05
    for sd, k in ((1, "R"), (-1, "L")):
        for nm, node, half in (("army", "tail", H.HULL.half), ("num", "body", H.HULL.half), ("serial", "fin", fh)):
            _, (x0, x1), (y0, y1) = MARKS[nm]
            b.add(node, H.o.strip(b, nm + k, lambda x, y, s, half=half: (x, y, s * (half(x, y) + .003)), x0, x1, y0, y1, sd, 6))


def unwrap_all(a, b):
    tabs = {"hull": K.girth_table(H.HULL), "house": K.girth_table(H.HOUSE)}

    def lofted(rg, t):
        def f(v):
            x, y, s = H.F.inv(v)
            return a.uv(rg, x, K.girth(tabs[t], x, y, s))
        return f
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    plan = lambda rg: (lambda v: a.uv(rg, H.F.inv(v)[0], abs(v.x)))          # noqa: E731

    def nacv(v):
        x, y, s = H.F.inv(v)
        cy, cs = H.NAC_C
        cs += max(x - px(476), 0) * .12
        t = math.atan2((y - cy) / .46, (abs(s) - cs) / .26) / math.pi          # 0 outboard, +-1 inboard
        return a.uv("nac", x, 1.375 + 1.36 * t)
    fns = (("AH1Z_Hull", lofted("hull", "hull")), ("AH1Z_Tail", lofted("tail", "hull")), ("AH1Z_House", lofted("house", "house")), ("AH1Z_Fair", flat("fair")), ("AH1Z_Cheek", flat("cheek")), ("AH1Z_Fin", flat("fin")),
           ("AH1Z_Wing", plan("wing")), ("AH1Z_Stab", plan("stab")), ("AH1Z_Tip", flat("tip")), ("AH1Z_Hood", plan("hood")), ("AH1Z_Spine", flat("spine")), ("AH1Z_Nac", nacv))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

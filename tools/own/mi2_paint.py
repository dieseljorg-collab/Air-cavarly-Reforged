"""The Mi-2URN's paint: green, tan and pale grey-green over a blue belly as on the Polish machines, the sheet's panel
lines, plain numbers, and the turquoise instrument panel read off a photo of a real one."""
import math

import numpy as np

import mi2_hull as H
import mil_lib as K
import own_lib as O
import paint as P
from uh1h_paint import gauge, horizon
from uh60_paint import Flat, Pan

PPM = 200.0
PANEL = (.660, .600)
GREEN, TAN, PALE, BELLY = (56, 66, 43), (94, 83, 59), (84, 94, 75), (82, 103, 115)
CAMO = P.Camo(TAN, GREEN, BELLY, 31, 1.25, .56)
LIGHT = P.Camo(PALE, PALE, PALE, 57, 1.15, .5)
WHT = (226, 226, 216)
F_PYL, F_SPI, F_STAB = (9.90, 11.94, 1.68, 3.02), (4.60, 10.24, 2.05, 2.50), (9.32, 10.0, 0, .96)
sx, sy = H.sx, H.sy


def layout(a):
    a.sw_box, a.sw_at = (1500, 2036), [1500, 2020]
    a.region("hull", 0, 0, 2008, 500, -.02, 0)
    a.region("cowl", 0, 504, 770, 420, .90, 0)
    a.region("spine", 774, 504, 1130, 92, F_SPI[0], F_SPI[2])
    a.region("pylon", 774, 600, 410, 270, F_PYL[0], F_PYL[2])
    a.region("stab", 1188, 600, 138, 194, F_STAB[0], F_STAB[2])
    for i, sd in enumerate("LR"):
        a.region("num" + sd, 1330 + 150 * i, 600, 146, 96, 0, 0)
        a.region("ser" + sd, 1330 + 150 * i, 700, 146, 54, 0, 0)
    a.knobs, a.guards, a.toggles, a.dials_sq = {}, {}, {}, []
    a.live = {}


def panels(a):
    X, Y = (lambda u: u * PANEL[0]), (lambda v: v * PANEL[1])          # noqa: E731
    face = (44, 118, 112)
    p = Pan(a, "pMain", *PANEL, 0, 930, 900, face)
    g = lambda u, v, r, labels, **k: gauge(p, X(u), Y(v), r, labels, col=WHT, **k)          # noqa: E731
    p.plate(X(.10), Y(.90), .070, .070, (28, 29, 30)); p.kn(X(.10), Y(.90), .012, .012)
    g(.27, .885, .038, ["0", "2", "4", "6", "8", "10"], needle=.5, kind=None)
    g(.41, .885, .043, ["0", "50", "100", "150", "200", "250"], kind="airspeed", full=135, zero=0, span=330)
    g(.57, .885, .040, ["0", "5", "10", "15"], needle=.55)
    g(.76, .885, .040, ["-20", "-10", "0", "10", "20"], needle=.55)
    g(.905, .885, .034, ["0", "2", "4", "6"], needle=.4)
    g(.075, .66, .036, ["0", "3", "6", "9"], needle=.5)
    horizon(p, X(.215), Y(.645), .054)
    g(.38, .645, .045, [str(i) for i in range(10)], zero=0, span=360, kind="altitude", full=3281, needles=1)
    g(.535, .635, .046, ["N", "3", "6", "9", "12", "15", "18", "21", "24", "27", "30", "33"], zero=0, span=360, kind="heading", full=360, size=.20)
    g(.70, .645, .048, ["0", "20", "40", "60", "80", "100"], kind="rpm", full=1.1, zero=215, span=290)
    g(.885, .640, .056, ["0", "4", "8", "12"], needle=.3)
    for u, v, r, n in ((.115, .43, .033, .4), (.235, .43, .033, .6), (.36, .43, .036, .5), (.50, .43, .036, .35), (.645, .43, .033, .55), (.775, .43, .034, .6)):
        g(u, v, r, ["0", "", "4", "", "8", "", "12"], needle=n, minor=2)
    for k, u in enumerate((.17, .33, .47, .63, .80)):
        p.kn(X(u), Y(.765), .006, .008)
    p.plate(X(.90), Y(.44), .080, .050, (28, 29, 30)); p.kn(X(.87), Y(.44), .010, .010); p.kn(X(.94), Y(.44), .010, .010)
    # the lower switch plates
    for u, w in ((.19, .22), (.55, .19), (.84, .19)):
        p.plate(X(u), Y(.20), w, .125, (24, 25, 26))
    p.tog(X(.07), X(.31), Y(.25), 5, True); p.tog(X(.07), X(.31), Y(.15), 5, True)
    g(.55, .20, .046, ["0", "2", "4", "6", "8"], kind="fuel", full=1.1)
    p.kn(X(.74), Y(.24), .011, .012); p.kn(X(.84), Y(.24), .011, .012); p.guard(X(.93), Y(.23)); p.tog(X(.74), X(.94), Y(.13), 4, True)
    p.plate(X(.37), Y(.05), .40, .030, (60, 62, 60)); p.tog(X(.10), X(.66), Y(.05), 9, False)
    for u, col in ((.36, (150, 40, 34)), (.40, (160, 130, 40)), (.72, (40, 100, 54))):
        x, y = p.p(X(u), Y(.31))
        p.d.ellipse((x - 14, y - 14, x + 14, y + 14), fill=col, outline=(14, 14, 14), width=4)
    p.finish()
    # floor: ribbed alloy sheet
    rng = np.random.default_rng(8)
    p = P.Panel(a, "floor", .6, .6, 600, 930, 350, (92, 98, 96))
    k = p.k
    for i in range(24):
        y = (.0125 + .025 * i) * k
        p.d.line((0, y, .6 * k, y), fill=(116, 122, 118), width=5); p.d.line((0, y + 5, .6 * k, y + 5), fill=(66, 70, 68), width=4)
    for _ in range(80):
        x, y = rng.random() * .6 * k, rng.random() * .6 * k
        t, ln, c = rng.random() * 6.3, (.01 + .05 * rng.random()) * k, int(100 + 40 * rng.random())
        p.d.line((x, y, x + math.cos(t) * ln, y + math.sin(t) * ln), fill=(c, c, c - 4), width=2)
    p.finish()


def base(c, belly=True, X=None, Y=None):
    X = c.X if X is None else X
    Y = c.Y if Y is None else Y
    b = Y - (.70 + .16 * np.clip(X - 3.6, 0, 6)) if belly else None
    c.rgb = CAMO.paint(X, Y, None)
    t = np.clip((LIGHT._s(LIGHT.f, X, Y) - .60) * 45 + .5, 0, 1)[..., None]
    c.rgb = c.rgb * (1 - t) + np.array(PALE, np.float32) * t
    if belly:
        w = np.clip((b + (CAMO._s(CAMO.g, X, Y) - .5) * .14) * 14 + .5, 0, 1)[..., None]
        c.rgb = c.rgb * w + np.array(BELLY, np.float32) * (1 - w)


def rect(c, x0, x1, y0, y1, **k):
    c.poly([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], r=k.pop("r", .02), **k)


def skin_paint(a):
    c = P.Canvas(a, "hull", H.POD)
    base(c)
    for X in (516, 818, 1045, 1402, 1636):
        c.ring(sx(X), 140, .045)
    for x in (6.2, 7.0, 7.75, 8.5, 9.25):
        c.ring(x, 80, .05)
    c.ring(H.tx(630), 140, .04)
    c.poly(H.DOOR, r=.05, k=185, rivets=.040)
    c.poly(H.ADOOR, r=.16, k=185, rivets=.040)
    c.line((sx(520), sy(900)), (sx(1040), sy(895)), k=90, rivets=.04)
    c.line((sx(1405), sy(632)), (9.95, sy(632) + .02), k=110, rivets=.045)
    c.line((sx(200), sy(972)), (sx(1040), sy(970)), k=130, rivets=.045)
    c.line((sx(1405), sy(805)), (sx(1585), sy(805)), k=130, rivets=.04)
    for w, r in H.WINS:
        c.poly(O.shrink(w, -.035), r=r + .03, k=70, rivets=.045)
    # nose cap, hatches, the round fuel filler, steps in the skin
    rect(c, sx(395), sx(475), sy(890), sy(850), rivets=.03)
    c.disc(sx(352), sy(868), .055, k=130)
    c.disc(sx(850), sy(577), .035, k=170)
    c.disc(sx(1452), sy(853), .055, k=150)
    c.disc(sx(985), sy(921), .070, k=150)
    rect(c, sx(620), sx(740), sy(1010), sy(985), rivets=.03)
    # soot under the exhausts and along the boom, dirt low down, worn sills
    for x, y, ln, h, k in ((sx(640), sy(560), 2.4, .30, .40), (sx(900), sy(540), 3.4, .24, .30)):
        c.smoke(x, y, ln, h, k, up=-.01)
    dust = np.clip((.80 - c.Y) / .5, 0, 1)[..., None] * .28
    c.rgb = c.rgb * (1 - dust) + np.array([106, 98, 80], np.float32) * dust
    worn = (np.exp(-((c.X - sx(400)) / .30) ** 4) * np.exp(-((c.Y - sy(905)) / .035) ** 2))[..., None] * .25
    worn += (np.exp(-((c.X - sx(1230)) / .45) ** 4) * np.exp(-((c.Y - sy(955)) / .04) ** 2))[..., None] * .25
    c.rgb = c.rgb * (1 - worn) + np.array([124, 126, 120], np.float32) * worn
    c.finish(1, .10)

    c = P.Canvas(a, "cowl", H.COWL)
    base(c, False)
    c.ring(sx(578), 185, .04); c.ring(sx(772), 160, .045); c.ring(sx(1160), 150, .045); c.ring(sx(1270), 130, .045)
    for X in (840, 902, 962, 1022, 1090):
        c.ring(sx(X), 60, .05)
    c.line((sx(380), sy(424)), (sx(575), sy(414)), k=170, rivets=.04)
    c.line((sx(575), sy(302)), (sx(768), sy(322)), k=170, rivets=.04)
    c.line((sx(768), sy(322)), (sx(900), sy(258)), k=150, rivets=.04)
    c.line((sx(790), sy(405)), (sx(1155), sy(388)), k=80, rivets=.05)
    c.line((sx(790), sy(475)), (sx(1155), sy(458)), k=80, rivets=.05)
    c.smoke(sx(650), sy(385), 1.1, .26, .60, up=.02)
    c.smoke(sx(660), sy(508), 1.3, .26, .60, up=.02)
    c.finish(2, .10)

    for nm, fl, seams in (("spine", F_SPI, ()), ("pylon", F_PYL, (((10.42, 2.26), (10.62, 1.98)), ((11.0, 2.62), (11.16, 2.30)))), ("stab", F_STAB, (((9.46, .06), (9.52, .90)), ((9.76, .06), (9.74, .92)), ((9.40, .30), (9.95, .30)), ((9.42, .62), (9.93, .62))))):
        c = P.Canvas(a, nm, Flat(*fl))
        base(c, False, c.X, c.Y + (1.1 if nm == "stab" else 0))
        for q in seams:
            c.line(*q, k=130, rivets=.035)
        c.finish(4, .10)
    markings(a)


MARKS = {"num": ("31", (sx(820), sx(985)), (sy(520), sy(428))), "ser": ("7031", (6.28, 6.96), (1.78, 2.06))}


def markings(a):
    tab = {"num": K.girth_table(H.COWL), "ser": K.girth_table(H.POD)}
    lof = {"num": ("cowl", H.COWL), "ser": ("hull", H.POD)}
    src = a.img.copy()
    for nm, (txt, xs, ys) in MARKS.items():
        for sd in "LR":
            def corner(t, e, nm=nm, xs=xs, ys=ys):
                x, y = xs[0] + (xs[1] - xs[0]) * t, ys[e]
                rg, lo = lof[nm]
                return a.px(rg, x, K.girth(tab[nm], x, y, lo.half(x, y)))
            O.lettering(a, nm + sd, txt, (206, 204, 190) if nm == "ser" else (196, 170, 62), corner, src=src, side=sd)


def unwrap_all(a, b):
    tabs = {n: K.girth_table(l) for n, l in (("hull", H.POD), ("cowl", H.COWL))}

    def lofted(n):
        def f(v):
            x, y, s = H.F.inv(v)
            return a.uv(n, x, K.girth(tabs[n], x, y, s))
        return f
    flat = lambda rg: (lambda v: a.uv(rg, *H.F.inv(v)[:2]))          # noqa: E731
    fns = (("MI2_Cowl", lofted("cowl")), ("MI2_Blis", lofted("cowl")), ("MI2_Hull", lofted("hull")), ("MI2_Pylon", flat("pylon")), ("MI2_Spine", flat("spine")), ("MI2_Stab", lambda v: a.uv("stab", H.F.inv(v)[0], abs(v.x))))
    for obs in b.nodes.values():
        for ob in obs:
            for k, f in fns:
                if ob.name.startswith(k):
                    K.unwrap(ob, f)
                    break

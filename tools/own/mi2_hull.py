"""Mi-2URN (the armed Mi-2) outside, our own model, measured off the drawingdatabase.com sheet (58.8 px/m: track, rotor
and overall length agree) with the details from photos of Polish, Soviet and German machines.

Drawing frame: x aft of the nose tip, y above the ground line, s starboard, metres. The model's origin is on
the ground under the mast."""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O

PPM = 58.8
# the sheet was read from three enlarged crops: side front half (5x), side tail (4x), plan (5x)
sx = lambda X: (X / 5 - 6.8) / PPM          # noqa: E731
sy = lambda Y: (233 - Y / 5) / PPM          # noqa: E731
tx = lambda X: (X / 4 + 313.2) / PPM        # noqa: E731
ty = lambda Y: (203 - Y / 4) / PPM          # noqa: E731
qx = lambda X: (X / 5 - 8) / PPM            # noqa: E731
MAST = 3.005
F = K.Frame(MAST, 0.0, 0.0)
D = F.D
UP = F.dir(0, 1)
HUB = D(MAST, 3.665)
kit = K.Kit(F)
tube, box, shell, Build = kit.tube, kit.box, kit.shell, K.Build
FLOOR = .600
N = 24

# --- skins ---------------------------------------------------------------------------------------
_TOP = K.pchip([sx(v) for v in (30, 36, 50, 75, 100, 150, 200, 240, 280, 330, 420, 600, 800, 1160, 1420, 1650)] + [tx(v) for v in (400, 1095)],
               [sy(v) for v in (836, 818, 800, 786, 778, 755, 690, 628, 590, 562, 535, 512, 502, 492, 480, 482)] + [ty(v) for v in (284, 305)])
_BOT = K.pchip([sx(v) for v in (30, 36, 50, 75, 100, 150, 200, 260, 500, 900, 1050, 1200, 1300, 1410, 1500, 1590, 1640, 1680)] + [tx(v) for v in (400, 1095)],
               [sy(v) for v in (862, 885, 908, 940, 962, 992, 1012, 1028, 1031, 1030, 1020, 997, 976, 944, 890, 812, 752, 732)] + [ty(v) for v in (436, 400)])
_HW = K.pchip([qx(v) for v in (40, 44, 52, 65, 100, 150, 200, 270, 330, 420, 520, 900, 1200, 1300, 1400, 1480, 1560, 1640, 1700)] + [tx(1095)],
              [v / 5 / PPM for v in (6, 32, 58, 85, 128, 165, 190, 212, 229, 243, 246, 246, 244, 234, 212, 188, 160, 128, 117)] + [.190])
_MID = K.pchip([0, .5, 1.0, 4.0, 4.9, 5.5, 9.99], [sy(850), 1.12, 1.18, 1.20, 1.45, 1.86, 1.95])
XS = [.0, .012, .035, .07, .12, .18, .25, .33, .42, .51, .60, .69, .78, .88, .98, 1.1, 1.25, 1.42, 1.6, 1.8, 2.05, 2.3, 2.55, 2.8, 3.05, 3.3, 3.55, 3.75, 3.95, 4.15, 4.35, 4.52, 4.68, 4.84, 4.99, 5.13, 5.26, 5.38, 5.48, 5.60, 5.9, 6.4, 7.0, 7.6, 8.2, 8.8, 9.4, 9.99]


def _st(x):
    k = min(max((x - 4.6) / .9, 0), 1)
    n = min(1, .5 + x / .8)
    return (x, _BOT(x), _MID(x), _TOP(x), _HW(x), 2.0 + .75 * n * (1 - k) + .15 * k, 2.0 + .30 * n * (1 - k) + .15 * k)


POD = K.Loft([_st(x) for x in XS])


class Core(K.Loft):
    """The room inside: the skin drawn in by 3.5 cm, cut off flat at the floor."""

    def __init__(self):
        super().__init__([r for r in POD.st if .06 < r[0] < 5.0], .035)

    def low(self, x):
        return max(FLOOR, K.Loft.sec(self, x)[0])

    def sec(self, x):
        return (self.low(x),) + K.Loft.sec(self, x)[1:]

    def half(self, x, y):
        yb, yc, yt, w, nt, nb = K.Loft.sec(self, x)
        t, e = ((y - yc) / max(yt - yc, 1e-6), nt) if y >= yc else ((yc - y) / max(yc - yb, 1e-6), nb)
        return 0.0 if t >= 1 else w * (1 - t ** e) ** (1.0 / e)

    def side(self, x, n):
        yb, yc, yt, w, nt, nb = K.Loft.sec(self, x)
        y0 = self.low(x) + 1e-4
        e, k = self.half(x, y0), 4
        out = [(y0, e * i / k) for i in range(k)]
        t0 = min((yc - y0) / (yc - yb), .9999)
        a0 = -math.atan2(t0, max(1 - t0 ** nb, 1e-6) ** (1 / nb))
        for i in range(n - k + 1):
            a = a0 + (math.pi / 2 - a0) * i / (n - k)
            ca, sa = max(math.cos(a), 0.0), math.sin(a)
            q = nt if sa > 0 else nb
            r = (abs(ca) ** q + abs(sa) ** q) ** (-1.0 / q)
            out.append((yc + ((yt - yc) if sa > 0 else (yc - yb)) * r * sa, w * r * ca))
        out[-1] = (yt, 0.0)
        return out


CORE = Core()
BULK = 4.62                                    # the bulkhead at the back of the cabin
# the engine and gearbox cowling on the roof
_CT = K.pchip([sx(v) for v in (347, 352, 362, 378, 395, 412, 440, 575, 700, 860, 900, 1090, 1112, 1150, 1210, 1270, 1340, 1400, 1428)],
              [sy(v) for v in (520, 482, 440, 392, 352, 332, 320, 291, 262, 226, 218, 210, 222, 288, 312, 345, 402, 458, 484)])
_CW = K.pchip([sx(v) for v in (347, 352, 362, 378, 395, 440, 600, 800, 900, 1000, 1180, 1300, 1380, 1428)],
              [v / 5 / PPM for v in (100, 126, 144, 154, 160, 174, 186, 172, 163, 152, 122, 84, 44, 12)])
_CB = K.pchip([sx(v) for v in (347, 800, 1160, 1428)], [sy(v) for v in (590, 560, 545, 500)])
CX = [sx(v) for v in (347, 349.5, 353, 358, 365, 374, 384, 395, 405, 415, 440, 480, 530, 600, 680, 760, 830, 870, 900, 950, 1010, 1060, 1090, 1102, 1114, 1130, 1150, 1180, 1220, 1270, 1320, 1370, 1405, 1428)]


def _cst(x):
    k = min(max((x - sx(860)) / .5, 0), 1)
    b, t = _CB(x), _CT(x)
    return (x, b - .25, b, t, _CW(x), 2.35 - .30 * k, 2.0)


COWL = K.Loft([_cst(x) for x in CX])
o = O.Own(F, POD, "MI2", N)
on, side_cut, frame_line, belly = o.on, o.side_cut, o.frame_line, o.belly
P = lambda *q: [(sx(a), sy(c)) for a, c in q]          # noqa: E731

# --- openings ------------------------------------------------------------------------------------
WS = P((60, 700), (164, 772), (200, 782), (268, 803), (298, 716), (326, 641), (300, 633), (246, 628), (160, 560))
POST = .022
CHIN = P((66, 868), (92, 834), (232, 830), (252, 862), (250, 945), (222, 963), (150, 948), (96, 916))
CHIN_S = .250                                  # the chin window's inner edge
DOOR = P((345, 652), (515, 640), (515, 882), (472, 911), (290, 911), (290, 800))
W_DOOR = P((376, 664), (482, 664), (491, 690), (491, 815), (472, 826), (328, 822))
W1, W2, W3 = P((616, 636), (747, 636), (747, 793), (616, 793)), P((877, 637), (1009, 637), (1009, 793), (877, 793)), P((1080, 655), (1300, 655), (1300, 795), (1080, 795))
ADOOR = P((1046, 638), (1330, 636), (1404, 720), (1404, 948), (1330, 972), (1150, 970), (1060, 905))
WINS = ((W_DOOR, .07), (W1, .06), (W2, .06), (W3, .06))


def pane(b, solid, cut, inn=.008):
    """Glass in a window: the hull's own skin inside `cut`, drawn in a little."""
    g = K.copy(solid, "MI_Pane")
    g.data.materials[0] = b.m["glass"]
    K.boolean(g, cut, 'INTERSECT')
    K.drop_faces(g, lambda f, n: "Glass" not in n)
    b.add("glass", g)


def ws_cut(sd, mat):
    return K.prism_side("c", F, K.round_poly(WS, .045), sd * POST, sd * 1.4, mat)


def chin_cut(sd, mat):
    c = K.prism_side("c", F, K.round_poly(CHIN, .06), sd * CHIN_S, sd * 1.4, mat)
    K.boolean(c, K.prism_front("r", F, K.round_poly([(sd * CHIN_S, sy(832)), (sd * 1.4, sy(815)), (sd * 1.4, sy(985)), (sd * CHIN_S, sy(925))], .075), -.3, 1.4, mat), 'INTERSECT')
    return c


def build_pod(b):
    m = b.m
    sk, inn, rub = m["skin"], m["cabin"], m["rubber"]
    outer = K.skin("MI2_Hull", F, POD, XS, N, sk)
    glassy = b.solid = K.skin("solid", F, K.Loft(POD.st, .008), XS, N, sk)
    K.boolean(outer, K.skin("core", F, CORE, [x for x in XS if .06 < x < BULK] + [BULK], N, inn))
    for sd in (1, -1):
        for c in (ws_cut, chin_cut):
            pane(b, glassy, c(sd, rub))
            K.boolean(outer, c(sd, rub))
        for poly, r in WINS:
            pane(b, glassy, side_cut(poly, sd, rub, r, .3))
            K.boolean(outer, side_cut(poly, sd, rub, r, .3))
        # the cargo lamp's and landing lamp's holes are painted; the air scoops behind the cabin door are cut
    b.add("body", outer)
    trim(b)


def ws_foot(s, sd):
    """Where the windscreen's lower edge crosses the skin, s from the middle."""
    e = P((60, 700), (164, 772), (200, 782), (268, 803))
    lo, hi = .15, .85
    for _ in range(30):
        x = (lo + hi) / 2
        y = next(a[1] + (c[1] - a[1]) * (x - a[0]) / (c[0] - a[0]) for a, c in zip(e, e[1:]) if x <= c[0] or c is e[-1])
        w = POD.half(x, .001 + POD.sec(x)[1])
        lo, hi = (x, hi) if w <= s or o.roof(x, s) < y else (lo, x)
    return hi, o.roof(hi, s) + .001, sd * s


def nx(s, y):
    return o.nose_x(s, y, 1.4)


def trim(b):
    """Window frames, gutters, handles, hinges, wipers, the nose cap's seam, steps."""
    m = b.m
    fr, od = m["frame"], m["olive"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    for sd in (1, -1):
        for poly, r in WINS:
            B(frame_line("wf", poly, sd, .010, fr, r, .001, 5))
        # chin window: its frame follows the front view on the inboard side, the side view elsewhere
        e = [q for q in K.round_poly(CHIN, .06)]
        pts = []
        for x, y in e:
            s = POD.half(x, y)
            pts.append((x, y, sd * s) if s > CHIN_S else (nx(CHIN_S, y), y, sd * CHIN_S))
        B(tube("chf", pts + pts[:1], .010, fr, 5))
        # windscreen: sill, top, the side post, and the middle post between the panes
        w = K.round_poly(WS, .045)
        lo = [ws_foot(s, sd) for s in (POST, .10, .20, .30, .38)]
        side = [on(x, y, sd, .001) for x, y in w if x > sx(172) and y < sy(640) and y < sy(700) + 9]
        side = [q for q in side if q[0] < sx(330)]
        B(tube("wsf", lo + side, .011, fr, 5))
        ts = [(s, sy(628) + 0.0) for s in (POST, .12, .24, .36)]
        B(tube("wst", [(nx(s, y), y, sd * s) for s, y in ts] + [on(sx(300), sy(633), sd, .001), on(sx(326), sy(641), sd, .001)], .011, fr, 5))
        B(tube("wsp", [ws_foot(POST, sd)] + [(nx(POST, sy(Y)), sy(Y), sd * POST) for Y in (740, 710, 680, 650, 628) if sy(Y) > ws_foot(POST, sd)[1] + .01], .009, fr, 5))
        # rain gutter over the front door and the sill step below it
        B(tube("gut", [on(sx(346), sy(700), sd, .008), on(sx(352), sy(646), sd, .010), on(sx(372), sy(638), sd, .012), on(sx(565), sy(637), sd, .012)], .011, od, 6))
        stp = [(x, sy(922) + .02 * (x - 1.2), POD.half(x, sy(922))) for x in (sx(402), sx(440), sx(520), sx(582))]
        B(K.foil("step", [(D(x, y + .012, sd * (s - .02)), D(x, y - .004, sd * (s + .085 - .05 * (i == 0))), UP, .016) for i, (x, y, s) in enumerate(stp)], od, 4))
        # long ledge along the sill further aft
        led = [(x, sy(905), POD.half(x, sy(905))) for x in (sx(735), sx(880), sx(1030))]
        if sd > 0:
            B(K.foil("ledge", [(D(x, y, sd * (s - .02)), D(x, y - .010, sd * (s + .06)), UP, .014) for x, y, s in led], od, 4))
        # hinges and handles of the front doors
        for Y in (668, 860):
            B(tube("hg", [on(sx(500), sy(Y), sd, .006), on(sx(536), sy(Y), sd, .006)], .010, m["steel_d"], 6))
        h = [on(sx(304), sy(Y), sd, .004) for Y in (828, 832, 852, 856)]
        B(tube("hnd", [h[0], (h[1][0], h[1][1], h[1][2] + sd * .032), (h[2][0], h[2][1], h[2][2] + sd * .032), h[3]], .007, m["pmetal"], 5))
        # folding step under the front door
        y0 = sy(1015)
        s0 = POD.half(sx(345), y0) - .01
        B(tube("fst", [(sx(338), y0, sd * s0), (sx(350), y0 - .17, sd * (s0 + .10)), (sx(415), y0 - .17, sd * (s0 + .10)), (sx(388), y0, sd * s0)], .010, m["steel_d"], 5))
        # wiper
        q = (nx(.30, sy(790)) - .010, sy(790), sd * .30)
        B(K.lathe("wpv", [(.018, -.02), (.018, .012), (.010, .020), (0, .020)], D(*q), F.dir(-.8, .6), m["black"], 8, caps=False))
        B(tube("wip", [(q[0] - .010, q[1], q[2]), (nx(.23, sy(735)) - .014, sy(735), sd * .23)], .006, m["black"], 5), tube("wbl", [(nx(s, sy(Y)) - .008, sy(Y), sd * s) for s, Y in ((.30, 768), (.23, 735), (.17, 695))], .006, m["rubber"], 4))
        # mirror on the port side, scoops behind the aft door
        for Y in (690, 730):
            c = on(sx(1530), sy(Y), sd, 0)
            B(K.foil("scp", [(D(sx(1490), sy(Y) + dy, sd * (POD.half(sx(1500), sy(Y)) - .004)), D(sx(1578), sy(Y) + dy, sd * (POD.half(sx(1572), sy(Y)) + .035)), UP, .010) for dy in (.012, -.012)], od, 3))
            x = sx(1577)
            B(box("scb", (x, sy(Y), sd * (POD.half(x, sy(Y)) + .016)), (.006, .034, .030), m["black"]))
    # port aft door: rail, hinges and handle; mirror
    B(tube("rail", [on(sx(965), sy(612), -1, .012), on(sx(1110), sy(611), -1, .012), on(sx(1256), sy(611), -1, .012)], .012, od, 6))
    for Y in (742, 860):
        B(box("ahg", on(sx(1036), sy(Y), -1, .006), (.05, .035, .018), m["steel_d"], .004))
    B(tube("ahn", [on(sx(1348), sy(817), -1, .006), on(sx(1384), sy(817), -1, .006)], .010, m["pmetal"], 6))
    q = on(sx(356), sy(826), -1, .004)
    B(tube("mir", [q, (q[0] - .02, q[1] + .03, q[2] - .09)], .006, m["black"], 5), box("mrr", (q[0] - .02, q[1] + .065, q[2] - .10), (.02, .07, .10), m["black"], .008))
    # nose: lamp and the cap's little lamp housing low down
    for s, r in ((.0, .050), (-.175, .040)):
        y = sy(945)
        x = nx(s, y)
        B(K.lathe("nlh", [(r, .03), (r * 1.1, -.012), (r * .98, -.018), (r * .86, .0), (0, .004)], D(x, y, s), F.dir(1, .42), od, 16, caps=False))
        B(K.lathe("nll", [(r * .86, -.002), (r * .6, -.012), (0, -.016)], D(x, y, s), F.dir(1, .42), m["lamp"], 14, caps=False))


# --- the roof: engines, gearbox ------------------------------------------------------------------------
def cseat(x, y, e=0.0):
    return COWL.half(x, y) + e


def cfront(s, y):
    lo, hi = COWL.x0, sx(700)
    for _ in range(30):
        mid = (lo + hi) / 2
        sec = COWL.sec(mid)
        inside = sec[0] < y < sec[2] and COWL.half(mid, y) > abs(s)
        lo, hi = (lo, mid) if inside else (mid, hi)
    return hi


def pipe(name, p, ax, r, ln, m, out, inn, flat=1.0, wall=.006):
    """An open stub pipe from inside the cowl: outer skin, rolled lip, dark inside. flat squashes it upright."""
    ob = K.lathe(name, [(r, -ln * .75), (r, ln - .01), (r + .008, ln), (r - wall, ln + .002), (r - wall * 1.6, ln - .02)], p, ax, out, 20, caps=False)
    ib = K.lathe(name + "i", [(r - wall * 1.6, ln - .02), (r - wall * 2, -ln * .4), (r * .6, -ln * .72), (0, -ln * .74)], p, ax, inn, 20, caps=False)
    return [ob, ib]


EXH = ((640, 385, .16), (652, 508, -.06))         # the stubs: sheet place, upward turn
IN_S, IN_Y, IN_R = .366, 2.285, .164           # the engines' round intakes


def build_top(b):
    m = b.m
    B = lambda *q: b.add("top", *q)          # noqa: E731
    od = m["olive"]
    c = K.skin("MI2_Cowl", F, COWL, CX, 26, m["skin"])
    blk = m["black"]
    # the fan's tall oval mouth on the sloped front, the oil cooler's grille below, the two intakes' bores
    fan = [(.150 * math.cos(t), 2.660 + .185 * math.sin(t)) for t in [2 * math.pi * i / 24 for i in range(24)]]
    gr = K.round_poly(O.rect((-.155, .155), (2.170, 2.385)), .02)
    K.boolean(c, K.prism_front("c", F, fan, sx(330), sx(520), blk))
    K.boolean(c, K.prism_front("c", F, gr, sx(330), sx(430), blk))
    for sd in (1, -1):
        K.boolean(c, K.lathe("c", [(IN_R * .78, -.4), (IN_R * .78, .60)], D(sx(400), IN_Y, sd * IN_S), F.dir(1, 0), blk, 18))
    # three cooling grilles in front of the mast, side louvres
    for s0, sg in ((0, 1), (.27, 1), (-.27, 1)):
        pts = [(sx(800) + .105 * math.cos(t) - .05 * abs(s0), s0 + .085 * math.sin(t)) for t in [2 * math.pi * i / 16 for i in range(16)]]
        top = COWL.sec(sx(800))[2]
        K.boolean(c, K.prism_top("c", F, pts, o.roof(sx(800), s0, COWL) - .07, top + .3, blk))
    for sd in (1, -1):
        K.boolean(c, K.prism_side("c", F, K.round_poly(P((712, 430), (752, 430), (752, 510), (712, 510)), .012), sd * (COWL.half(sx(730), sy(470)) - .05), sd * 1.2, blk))
    for X, Y, up in EXH:
        x, y = sx(X), sy(Y)
        for sd in (1, -1):
            K.boolean(c, K.lathe("c", [(.126, -.10), (.126, .25)], D(x, y, sd * cseat(x, y, -.02)), F.dir(.50, up, .86 * sd), blk, 20))
    hid = K.copy(b.solid, "hid")                 # nothing of it hangs into the cabin
    hid.data.materials[0] = m["edge"]
    K.boolean(c, hid)
    K.drop_faces(c, lambda f, n: "Edge" in n)
    B(c)
    # slats and mesh in them
    for i in range(-6, 7):
        s = i * .0225
        h = .185 * math.sqrt(max(1 - (s / .150) ** 2, 0))
        y0, y1 = 2.660 - h + .004, 2.660 + h - .004
        B(K.foil("fsl", [(D(cfront(s, y) + .010, y, s), D(cfront(s, y) + .075, y, s), F.dir(0, 0, 1), .004) for y in (y0, (y0 + y1) / 2, y1)], od, 2))
    fr = [(cfront(s, y) - .002, y, s) for s, y in fan]
    B(tube("fnr", fr + fr[:1], .010, od, 6))
    for i in range(7):
        y = 2.185 + .031 * i
        B(tube("gh", [(cfront(s, y) + .014, y, s) for s in (-.150, 0, .150)], .0045, m["mesh"], 4))
    for i in range(-5, 6):
        B(tube("gv", [(cfront(.028 * i, y) + .014, y, .028 * i) for y in (2.175, 2.28, 2.38)], .0045, m["mesh"], 4))
    q = [(cfront(s, y) - .001, y, s) for s, y in gr]
    B(tube("grf", q + q[:1], .008, od, 5))
    for s0 in (0, .27, -.27):
        for i in range(-3, 4):
            x = sx(800) + .028 * i - .05 * abs(s0)
            h = .085 * math.sqrt(max(1 - (.028 * i / .105) ** 2, 0)) - .003
            B(tube("tgr", [(x, o.roof(x, s0 + t * h, COWL) - .008, s0 + t * h) for t in (-1, 0, 1)], .006, m["mesh"], 4))
    # the ring fairing round the mast
    B(K.lathe("ring", [(.300, -.10), (.262, .015), (.250, .030), (.225, .030), (.215, -.02), (.14, -.03), (.10, .02)], D(MAST, sy(214)), UP, od, 26, caps=False))
    parts = []
    A = parts.append
    # intakes: a blunt-lipped can standing off the cowl, its throat, the engine's nose bullet and struts
    c0 = D(sx(316), IN_Y, IN_S)
    ax = F.dir(1, 0)
    A(K.lathe("can", [(.112, .20), (.104, .10), (.108, .035), (.128, .003), (.146, .0), (.160, .018), (.164, .045), (.164, .118), (.158, .122), (.158, .132), (.164, .136), (.162, .20), (.140, .24), (.125, .46)], c0, ax, od, 26, caps=False))
    A(K.lathe("thr", [(0, .43), (.105, .42), (.115, .30), (.112, .19)], c0, ax, blk, 22, caps=False))
    A(K.lathe("bul", [(0, .115), (.026, .125), (.042, .16), (.050, .22), (.050, .42)], c0, ax, m["steel_d"], 14, caps=False))
    for k in range(4):
        t = math.pi / 4 + k * math.pi / 2
        u = F.dir(0, math.sin(t), math.cos(t))
        A(S.box("stv", c0 + ax * .23 + u * .08, (.008, .07, .07), m["steel_d"]))
        parts[-1].rotation_euler = (0, 0, 0)
    # the long blister over the engine
    bx = [(425, .02, .02), (440, .055, .085), (475, .095, .150), (540, .125, .185), (610, .125, .185), (665, .100, .150), (697, .055, .085), (710, .02, .02)]
    A(o.rings("MI2_Blis", [(sx(X), sy(476), cseat(sx(X), sy(476), -.045) + .0, a, c_) for X, a, c_ in bx], m["skin"], 18))
    x, y = sx(652), sy(508)
    K.boolean(parts[-1], K.lathe("c", [(.128, -.10), (.128, .30)], D(x, y, cseat(x, y, -.02)), F.dir(.50, -.06, .86), blk, 20))
    # exhausts: two open stubs a side, one above the other, turned out and aft
    for X, Y, up in EXH:
        x, y = sx(X), sy(Y)
        p, ax = D(x, y, cseat(x, y, -.02)), F.dir(.50, up, .86).normalized()
        for q in pipe("exh", p, ax, .128, .205, m, m["exhaust"], blk):
            A(q)
        # the hole it comes out of has a rim, seated where the pipe breaks the skin
        u = ax.orthogonal().normalized()
        w = ax.cross(u)
        rim = []
        for i in range(21):
            t = 2 * math.pi * i / 20
            v = p + (u * math.cos(t) + w * math.sin(t)) * .137
            lo, hi = -.25, .25
            for _ in range(24):
                mid = (lo + hi) / 2
                xx, yy, ss = F.inv(v + ax * mid)
                lo, hi = (mid, hi) if ss < cseat(xx, yy) else (lo, mid)
            rim.append(v + ax * lo)
        A(S.tube("exr", rim, .009, 5, od, False))
    for i in range(5):
        y = sy(440 + 15 * i)
        A(tube("lv", [(sx(X), y, cseat(sx(X), y, .000)) for X in (712, 732, 752)], .006, od, 4))
    # round hatches, latches
    for X, Y, r in ((1002, 340, .115), (1310, 450, .090)):
        x, y = sx(X), sy(Y)
        ring = [(x + r * math.cos(t), y + r * math.sin(t)) for t in [2 * math.pi * i / 18 for i in range(19)]]
        A(tube("hat", [(a, c_, cseat(a, c_, .001)) for a, c_ in ring], .006, od, 4))
    for X, Y in ((580, 548), (780, 540), (560, 330), (770, 330)):
        x, y = sx(X), sy(Y)
        A(box("lat", (x, y, cseat(x, y, .004)), (.045, .022, .014), m["steel_d"], .003))
    o.mirror_add(b, "top", parts)


# --- boom, tail ----------------------------------------------------------------------------------------
TH = (tx(1545), ty(100), .44)                  # the tail rotor's hub


def oval(name, secs, mat, seg=20, e=2.0):
    """A tube through ovals: (centre x, y, half chord, half thickness), square to the line through the centres."""
    vs, fs = [], []
    c = [Vector((q[0], q[1])) for q in secs]
    for i, (x, y, a, t) in enumerate(secs):
        d = (c[min(i + 1, len(c) - 1)] - c[max(i - 1, 0)]).normalized()
        n = Vector((-d.y, d.x))
        for k in range(seg):
            w = 2 * math.pi * k / seg
            vs.append(D(x + n.x * a * math.cos(w), y + n.y * a * math.cos(w), t * math.sin(w)))
    for i in range(len(secs) - 1):
        fs += [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for k in range(seg)]
    fs += [tuple(range(seg)), tuple(range((len(secs) - 1) * seg, len(secs) * seg))]
    ob = S.mesh_object(name, vs, fs, mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    return ob


def build_tail(b):
    m = b.m
    od = m["olive"]
    B = lambda *q: b.add("tail", *q)          # noqa: E731
    # the tail pylon: a tapered oval arm up to the gearbox
    B(oval("MI2_Pylon", [(tx(1060), ty(352), .205, .180), (tx(1110), ty(338), .205, .172), (tx(1180), ty(302), .190, .150), (tx(1300), ty(240), .165, .125), (tx(1420), ty(178), .140, .105), (tx(1500), ty(133), .120, .095), (tx(1535), ty(112), .095, .085)], m["skin"]))
    ang = [(tx(1180), ty(302)), (tx(1200), ty(292))]
    for (x, y) in ang:
        k = oval("clr", [(x - .012, y - .006, .200, .160), (x + .012, y + .006, .197, .157)], od)
        B(k)
    # the gearbox at its end, the shaft out to starboard
    g = D(tx(1545), ty(100), 0)
    B(K.lathe("tgb", [(0, -.17), (.055, -.165), (.085, -.12), (.095, -.04), (.095, .10), (.070, .15), (.062, .28), (.075, .285), (.075, .31), (.050, .315)], g, F.dir(0, 0, 1), m["steel_d"], 18, caps=False))
    B(K.lathe("tgc", [(0, .115), (.050, .11), (.066, .07), (.070, -.06)], g, F.dir(.35, .93), od, 14, caps=False), S.uv_sphere("bcn", D(tx(1552), ty(68), 0), .032, 10, 8, m["red_lamp"]))
    # spine over the drive shaft, stepped joints
    xs0 = [sx(1398), sx(1440), 5.6, 7.0, 8.5, tx(1095), tx(1150)]
    top = K.pchip([sx(1398), sx(1440), sx(1790), tx(1095), tx(1165)], [sy(445), sy(437), sy(452), ty(270), ty(276)])
    vs, fs = [], []
    for x in xs0:
        y1, y0 = top(x), min(_TOP(min(x, 9.98)), 9) - .06
        vs += [D(x, y0, -.062), D(x, y1 - .035, -.060), D(x, y1, -.034), D(x, y1, .034), D(x, y1 - .035, .060), D(x, y0, .062)]
    for i in range(len(xs0) - 1):
        fs += [(i * 6 + k, i * 6 + k + 1, i * 6 + 7 + k, i * 6 + 6 + k) for k in range(5)]
    fs += [tuple(range(6)), tuple(range(len(vs) - 6, len(vs)))]
    sp = S.mesh_object("MI2_Spine", vs, fs, m["skin"], False)
    S.fix_normals(sp)
    B(sp)
    for x in (5.35, 5.60, 6.35, 7.05, 7.75, 8.45, 9.15, 9.70):
        y1 = top(x) + .002
        B(tube("spj", [(x, y1 - .15, -.063), (x, y1 - .035, -.0615), (x, y1, -.035), (x, y1, .035), (x, y1 - .035, .0615), (x, y1 - .15, .063)], .005, od, 4))
    # fixed stabiliser with rounded tips
    parts = []
    A = parts.append
    y = ty(350)
    A(K.foil("MI2_Stab", [(D(9.34, y, .05), D(9.98, y, .05), UP, .060), (D(9.36, y, .20), D(9.98, y, .20), UP, .058), (D(9.42, y, .80), D(9.93, y, .80), UP, .042), (D(9.47, y, .90), D(9.88, y, .90), UP, .032), (D(9.57, y, .945), D(9.78, y, .945), UP, .012)], m["skin"], 7))
    # aerial wires from the cabin's shoulders to the stabiliser's tips, stubs at both ends
    s = POD.half(sx(1500), sy(792))
    a, c = (sx(1500), sy(792), s), (9.50, y + .01, .86)
    A(tube("wire", [a, (sx(1695), sy(765), .60), c], .0035, m["black"], 3))
    A(tube("wst", [(sx(1640), sy(735), POD.half(sx(1640), sy(735)) - .01), (sx(1695), sy(765), .60)], .008, od, 4))
    # tail skid: two side struts, the drag brace is added once below
    A(tube("tsk", [(tx(998), ty(382), .10), (tx(1080), ty(508), .012)], .014, od, 7))
    o.mirror_add(b, "tail", parts)
    B(tube("tsk2", [(tx(1060), ty(478), 0), (tx(1085), ty(515), 0), (tx(1108), ty(546), 0), (tx(1140), ty(566), 0), (tx(1176), ty(572), 0)], .019, od, 8), tube("tsk3", [(tx(1083), ty(395), 0), (tx(1083), ty(505), 0)], .017, od, 8))
    # tail lamp housing under the pylon's root, whip aerials
    B(shell("tlh", [(tx(1100), -.055, .055, ty(396), ty(360)), (tx(1172), -.050, .050, ty(396), ty(335))], od, .02), K.lathe("tll", [(.030, 0), (.028, .02), (0, .035)], D(tx(1172), ty(372), 0), F.dir(1, 0), m["lamp"], 12, caps=False))
    x = tx(160)
    B(K.foil("whip", [(D(x - .05, top(x) - .02, 0), D(x + .05, top(x) - .02, 0), F.dir(0, 0, 1), .012), (D(x - .015, ty(150), 0), D(x + .02, ty(150), 0), F.dir(0, 0, 1), .006)], od, 3))
    for X in (590, 900):
        B(box("bel", (tx(X), belly(tx(X)) - .010, 0), (.42, .07, .10), od, .02))


# --- undercarriage ---------------------------------------------------------------------------------------
WHEEL = (3.677, .313, 1.50)
NWHEEL = (sx(342), .163, .110)


def build_gear(b):
    m = b.m
    od = m["gear"]
    B = lambda *q: b.add("gear", *q)          # noqa: E731
    parts = []
    A = parts.append
    A(K.wheel("mw", D(*WHEEL), WHEEL[1], .185, m))
    A(K.wheel("nw", D(*NWHEEL), NWHEEL[1], .105, m))
    wx, wy, ws = WHEEL
    hub = (wx, wy, ws - .13)
    A(S.cylinder("axl", D(wx, wy, ws - .15), D(*WHEEL), .034, None, 10, m["steel"]))
    # lower arms: a V from two feet under the floor to the axle, tied across
    r1, r2 = (3.40, .485, .46), (4.02, .515, .46)
    r1, r2 = ((x, belly(x, s) + .02, s) for x, y, s in (r1, r2))
    A(tube("arm", [r1, hub], .030, od, 10)); A(tube("arm", [r2, hub], .030, od, 10))
    mid = lambda p, q, t: tuple(p[i] + (q[i] - p[i]) * t for i in range(3))          # noqa: E731
    A(tube("tie", [mid(r1, hub, .72), mid(r2, hub, .72)], .016, od, 7))
    for r in (r1, r2):
        A(box("foot", (r[0], r[1] - .005, r[2] - .02), (.10, .05, .12), od, .010))
    # shock strut up to the cabin's side
    t = on(sx(1050), .885, 1, .015)
    A(tube("stru", [t, mid(t, hub, .55)], .036, od, 12)); A(tube("strl", [mid(t, hub, .5), hub], .024, m["chrome"], 10))
    A(K.lathe("gai", [(.040, .0), (.043, .02), (.040, .05), (.030, .06)], D(*mid(t, hub, .52)), D(*hub) - D(*t), m["steel_d"], 12, caps=False))
    A(box("lug", on(sx(1050), .885, 1, .010), (.09, .11, .06), m["steel_d"], .012))
    A(tube("brk", [mid(t, hub, .3), mid(t, hub, .8), (wx + .02, wy + .06, ws - .10)], .006, m["black"], 4))
    o.mirror_add(b, "gear", parts)
    # nose leg: strut, fork, trailing arm to the twin wheels' axle
    x = sx(262)
    y0 = belly(x) + .05
    ax = NWHEEL[0]
    B(tube("nst", [(x, y0, 0), (x, .235, 0)], .042, od, 12), tube("nps", [(x, .27, 0), (x, .20, 0)], .030, m["chrome"], 10), K.lathe("ncl", [(.052, -.03), (.056, 0), (.052, .03)], D(x, .29, 0), UP, m["steel_d"], 12))
    B(tube("nta", [(x, .205, 0), (x + .06, .175, 0), (ax, NWHEEL[1], 0)], .028, od, 10), S.cylinder("nax", D(ax, NWHEEL[1], -.12), D(ax, NWHEEL[1], .12), .018, None, 8, m["steel"]))
    B(tube("nsh", [(x - .02, .40, 0), (x + .11, .33, 0), (ax - .02, .20, 0)], .018, m["steel_d"], 8), tube("nbr", [(x + .28, belly(x + .28) + .02, 0), (x + .02, .33, 0)], .018, od, 8))


# --- small things on the hull ---------------------------------------------------------------------------
def build_small(b):
    m = b.m
    od = m["olive"]
    B = lambda *q: b.add("body", *q)          # noqa: E731
    # pitot booms under the nose, reaching ahead
    for sd in (1, -1):
        x = sx(215)
        s = .20
        B(tube("pit", [(x, belly(x, s) + .01, sd * s), (x - .02, belly(x, s) - .075, sd * s), (x - .30, belly(x, s) - .085, sd * s)], .010, m["steel_d"], 6), tube("pit2", [(x - .30, belly(x, s) - .085, sd * s), (x - .50, belly(x, s) - .085, sd * s)], .006, m["pmetal"], 5))
    # drop-shaped fairing and plate aerials on the belly
    B(shell("blf", [(sx(445), -.05, .05, .435, .50), (sx(500), -.09, .09, .400, .50), (sx(590), -.09, .09, .400, .50), (sx(628), -.05, .05, .440, .50)], od, .03))
    for sd in (1, -1):
        x = sx(1260)
        B(K.foil("vee", [(D(x - .12, belly(x, .18) + .02, sd * .18), D(x + .12, belly(x, .18) + .02, sd * .18), F.dir(0, 0, 1), .012), (D(x - .04, belly(x, .18) - .20, sd * .26), D(x + .10, belly(x, .18) - .20, sd * .26), F.dir(0, 0, 1), .008)], od, 3))
        # position lamps on the sides
        c = on(sx(985), sy(921), sd, -.004)
        B(K.lathe("pos", [(.032, 0), (.030, .016), (.018, .030), (0, .034)], D(*c), F.dir(0, 0, sd), m["green_lamp"] if sd > 0 else m["red_lamp"], 12, caps=False))
        # belly rails the outside stores hang on
        for x in (sx(720), sx(1010)):
            s0 = .52
            B(tube("brl", [(x, belly(x, s0) - .004, sd * s0), (x, belly(x, .30) - .010, sd * .30), (x, belly(x) - .012, 0)], .012, od, 6))
    B(K.lathe("ral", [(0, -.03), (.10, -.028), (.12, -.01), (.12, .03)], D(sx(850), belly(sx(850)), 0), UP, m["radome"], 18, caps=False))
    B(S.uv_sphere("bcn", D(sx(1330), sy(383), 0), .035, 10, 8, m["red_lamp"]))


# --- armament ----------------------------------------------------------------------------------------
POD_X0, POD_L, POD_Y, POD_S, POD_R = 2.36, 1.66, .690, 1.165, .160
GUN_Y, GUN_S, GUN_X = .430, .800, 1.02


def build_weapons(b):
    m = b.m
    wp = m["store"]
    parts = []
    A = parts.append
    # MARS-2: sixteen S-5 tubes, eight long scoops round the nose cone and the rest on its face
    c = D(POD_X0, POD_Y, POD_S)
    ax, up, rt = F.dir(1, 0), F.dir(0, 1), F.dir(0, 0, 1)
    R = POD_R
    A(K.lathe("mars", [(.001, .012), (.092, .012), (.098, .02), (.150, .33), (R, .40), (R, 1.12), (.156, 1.125), (.156, 1.14), (.159, 1.15), (.140, 1.38), (.100, 1.60), (.080, 1.655), (.001, 1.62)], c, ax, wp, 24))
    A(K.lathe("spk", [(0, -.10), (.012, -.07), (.030, .012)], c, ax, wp, 10, caps=False))
    # sixteen bores cut along the axis: the ten outer ones break the cone in long bright scoops
    pod, cuts, plugs = parts.pop(-2), [], []
    for n, rr, r, ph, z in ((10, .1275, .0205, 0, .335), (6, .068, .0175, .3, .10)):
        for k in range(n):
            a = 2 * math.pi * k / n + ph
            q = c + (up * math.sin(a) + rt * math.cos(a)) * rr
            cuts.append(K.lathe("c", [(r, -.05), (r, z)], q, ax, m["alu"], 12))
            plugs.append(K.lathe("tub", [(0, -.055 if n == 6 else -.10), (.012, -.056 if n == 6 else -.101), (.0165, -.055 if n == 6 else -.10)], q + ax * z, ax, m["black"], 10, caps=False))
    for q in cuts:
        K.boolean(pod, q)
    A(pod)
    for q in plugs:
        A(q)
    # carrier: a plate on the cabin's side, an arm out to the lug beam, two hooks with sway braces
    ytop = POD_Y + R
    xa, xb = POD_X0 + .30, POD_X0 + 1.02
    s0 = POD.half((xa + xb) / 2, ytop + .12)
    A(shell("beam", [(xa, POD_S - .045, POD_S + .045, ytop + .035, ytop + .105), (xa + .06, POD_S - .05, POD_S + .05, ytop + .035, ytop + .150), (xb - .06, POD_S - .05, POD_S + .05, ytop + .035, ytop + .150), (xb, POD_S - .045, POD_S + .045, ytop + .035, ytop + .105)], wp, .015))
    A(K.prism_side("plt", F, K.round_poly([(xa - .06, ytop + .02), (xb + .06, ytop + .02), (xb + .02, ytop + .20), (xb - .12, ytop + .26), (xa + .12, ytop + .26), (xa + .02, ytop + .20)], .04), s0 - .03, s0 + .025, wp))
    for x in (xa + .10, xb - .10):
        A(box("arm", (x, ytop + .095, (s0 + POD_S) / 2), (.07, .07, POD_S - s0 + .02), wp, .010))
        A(tube("brc", [(x, ytop + .20, s0 + .02), (x, ytop + .13, POD_S - .02)], .014, wp, 6))
        A(tube("low", [(x, POD_Y - .02, POD.half(x, POD_Y - .02) - .01), (x, ytop + .06, POD_S - .05)], .016, wp, 6))
        A(box("hook", (x, ytop + .018, POD_S), (.05, .055, .030), m["steel_d"], .006))
        for t in (1, -1):
            A(tube("swy", [(x, ytop + .055, POD_S + t * .04), (x, ytop + .045, POD_S + t * .105), (x, POD_Y + R * .80, POD_S + t * R * .62)], .009, m["steel_d"], 6))
    A(K.lathe("bolt", [(.055, 0), (.055, .012), (.040, .018), (0, .018)], D((xa + xb) / 2, ytop + .15, s0 + .024), F.dir(0, 0, 1), m["steel_d"], 14, caps=False))
    o.mirror_add(b, "arms", parts)

    # NR-23 low on the port side: its fairing against the cabin wall, the ammunition box above, the long barrel ahead
    B = lambda *q: b.add("arms", *q)          # noqa: E731
    g = -GUN_S
    B(shell("nrf", [(1.66, g - .10, g + .20, .375, .520), (1.74, g - .125, g + .38, .350, .600), (2.02, g - .135, g + .38, .345, .640), (2.27, g - .125, g + .38, .360, .640), (2.33, g - .09, g + .20, .390, .580)], wp, .035))
    hx = lambda x, y: -POD.half(x, y)          # noqa: E731
    B(shell("nra", [(1.92, hx(1.92, .8) - .115, hx(1.92, .8) + .10, .60, 1.010), (1.96, hx(1.96, .8) - .135, hx(1.96, .8) + .10, .60, 1.035), (2.20, hx(2.2, .8) - .135, hx(2.2, .8) + .10, .60, 1.035), (2.25, hx(2.25, .8) - .115, hx(2.25, .8) + .10, .60, 1.010)], wp, .03))
    B(box("nrl", (2.08, 1.036, hx(2.08, .85) - .055), (.22, .014, .11), wp, .005), tube("nrh", [(2.0, .84, hx(2.0, .84) - .136), (2.16, .84, hx(2.16, .84) - .136)], .009, m["steel_d"], 5))
    c = D(1.70, GUN_Y, g)
    f = F.dir(-1, 0)
    B(K.lathe("nrb", [(.052, -.06), (.052, .03), (.040, .05), (.040, .17), (.030, .19), (.026, .36), (.022, .50), (.0205, .60), (.027, .605), (.029, .62), (.029, .66), (.027, .68), (.0135, .68), (.0125, .62), (0, .61)], c, f, m["gunm"], 14, caps=False))
    for x in (1.46, 1.60):
        B(K.lathe("nrc", [(.041, -.015), (.046, -.012), (.046, .012), (.041, .015)], D(x, GUN_Y, g), f, m["steel_d"], 12, caps=False))
    x = 1.46
    B(tube("nrs", [(x, GUN_Y + .03, g), (x, .60, -(POD.half(x, .60) - .02))], .014, wp, 6))
    b.gun_muzzle = D(GUN_X, GUN_Y, g)


# --- rotors --------------------------------------------------------------------------------------------
def build_rotors(b):
    """The Mil hub: three arms with drag and flap hinges, ribbed dampers, pitch links to the star, the oil tank on top."""
    m = b.m
    up = Vector((0, 0, 1))
    H = HUB
    A = lambda ob: b.add("rotor", ob)       # noqa: E731
    sd, st = m["steel_d"], m["steel"]
    A(K.lathe("hubb", [(.062, -.46), (.064, -.15), (.11, -.12), (.15, -.09), (.155, .06), (.13, .09), (.075, .10), (.075, .12)], H, up, sd, 18))
    A(K.lathe("oil", [(.07, .11), (.098, .125), (.10, .14), (.10, .235), (.088, .255), (.05, .262), (0, .264)], H, up, m["pmetal"], 18, caps=False))
    for k in range(6):
        t = k * math.pi / 3
        A(S.cylinder("nut", H + Vector((math.cos(t) * .116, math.sin(t) * .116, .085)), H + Vector((math.cos(t) * .116, math.sin(t) * .116, .115)), .012, None, 6, st))
    cone = .012
    for k in range(3):
        a = math.radians(90 + 120 * k)
        R = lambda r, t=0.0, z=0.0, a=a: H + Vector((math.cos(a) * r - math.sin(a) * t, math.sin(a) * r + math.cos(a) * t, z))    # noqa: E731
        dr, dt = R(1) - H, R(0, 1) - H
        # twin lugs, the drag hinge's pin, the flap hinge across, the sleeve with its bearing rings
        for z in (.055, -.055):
            A(S.tube("fork", [R(.10, 0, z), R(.235, 0, z)], .040, 8, sd, True))
        A(S.cylinder("lagp", R(.225, 0, -.115), R(.225, 0, .115), .042, None, 12, st))
        A(S.tube("link", [R(.225), R(.33)], .045, 8, sd, True))
        A(S.cylinder("flap", R(.345, -.095), R(.345, .095), .043, None, 12, st))
        A(K.lathe("slv", [(.05, .35), (.066, .38), (.068, .43), (.062, .45), (.062, .50), (.070, .51), (.070, .53), (.062, .54), (.062, .565), (.070, .575), (.070, .595), (.058, .62), (.055, .70), (.030, .73)], H, dr, sd, 14))
        # the ribbed drag damper between hub and arm
        p, q = R(.125, .125), R(.40, .135)
        A(K.lathe("damp", [(.020, 0), (.046, .015), (.05, .025), (.05, .06), (.040, .065), (.040, .09), (.05, .095), (.05, .13), (.040, .135), (.040, .16), (.018, .17), (.018, .27)], p, q - p, m["pmetal"], 12))
        A(S.tube("dlug", [R(.10, .06), p], .018, 6, st, True)); A(S.tube("dbrk", [R(.41, .05), R(.40, .145)], .020, 6, sd, True))
        # pitch horn, its link down to the turning star
        A(S.tube("horn", [R(.47, -.05), R(.44, -.13), R(.30, -.155, -.02)], .021, 7, sd, True))
        A(S.tube("plink", [R(.30, -.155, -.02), R(.265, -.13, -.33)], .013, 7, m["chrome"], True))
        for z, rr, tt in ((-.02, .30, -.155), (-.33, .265, -.13)):
            A(S.uv_sphere("pjt", R(rr, tt, z), .022, 8, 6, sd))
        A(S.tube("hose", [R(.06, -.02, .12), R(.20, -.04, .13), R(.34, -.05, .10), R(.50, -.05, .085), R(.68, -.045, .07), R(.86, -.05, .02)], .007, 5, m["black"], True))

        def sec(r, lead, trail, th, tw):
            z = (r - .7) * cone
            tr = math.radians(tw)
            return (R(r, -lead * math.cos(tr), z + lead * math.sin(tr)), R(r, trail * math.cos(tr), z - trail * math.sin(tr)), up, th)
        # root fork, bare spar, then pockets of 0.4 m chord to the tip cap
        A(K.foil("fit", [(R(r, -w, (r - .7) * cone), R(r, w, (r - .7) * cone), up, th) for r, w, th in ((.68, .045, .085), (.76, .062, .095), (.84, .075, .085), (.98, .075, .070), (1.06, .060, .055))], sd, 5))
        for rr in (.82, .90, .98):
            for tt in (-.036, .036):
                A(S.cylinder("bolt", R(rr, tt, (rr - .7) * cone - .050), R(rr, tt, (rr - .7) * cone + .050), .011, None, 6, st))
        bl = [sec(.86, .075, .075, .040, 7), sec(1.09, .085, .085, .038, 7), sec(1.13, .092, .305, .032, 7)]
        for i in range(1, 7):
            r = 1.13 + (7.05 - 1.13) * i / 6
            bl.append(sec(r, .092, .308, .032 - .010 * i / 6, 7 - 6 * i / 6))
        bl += [sec(7.18, .080, .28, .018, 1), sec(7.25, .03, .17, .009, 1)]
        A(K.foil("MI2_Blade%d" % (k + 1), bl, m["blade"], 6))
        tab = S.mesh_object("tab", [R(5.0, .300, 4.3 * cone - .012), R(5.0, .355, 4.3 * cone - .014), R(5.5, .355, 4.8 * cone - .012), R(5.5, .300, 4.8 * cone - .010)], [(0, 1, 2, 3)], m["blade"], False)
        S.solidify(tab, .005)
        A(tab)
        A(K.foil("tip", [sec(6.96, .096, .312, .024, 1), sec(7.06, .096, .312, .0235, 1)], m["pyel"], 6))
    A(K.lathe("swr", [(.07, -.36), (.15, -.365), (.165, -.35), (.165, -.32), (.15, -.305), (.10, -.30), (.07, -.27)], H, up, sd, 20))
    for k in range(3):
        a = math.radians(90 + 120 * k) - math.atan2(.13, .265)
        d = Vector((math.cos(a), math.sin(a), 0))
        A(S.tube("arm", [H + d * .13 + up * -.335, H + d * .22 + up * -.335, H + d * .298 + up * -.33], .028, 8, sd, True, [.032, .026, .022]))
    A(S.tube("scis", [H + Vector((0, -.07, -.17)), H + Vector((.02, -.19, -.23)), H + Vector((0, -.15, -.32))], .016, 6, sd, True))
    b.add("top", K.lathe("sws", [(.07, -.43), (.18, -.435), (.20, -.42), (.20, -.385), (.07, -.38)], H, up, st, 20), K.lathe("mast", [(.095, -.75), (.090, -.50), (.080, -.455), (.066, -.44)], H, up, sd, 16))
    for a in (90, 210, 330):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        b.add("top", S.tube("srv", [H + d * .175 + up * -.41, H + d * .17 + up * -.64], .015, 7, m["chrome"], True))
    # tail rotor: two paddle blades on a yoke to starboard of the pylon
    th = b.tail_hub = D(*TH)
    ax = Vector((1, 0, 0))
    T = lambda ob: b.add("tailrotor", ob)        # noqa: E731
    T(K.lathe("thub", [(.045, -.125), (.050, -.05), (.075, -.045), (.085, 0), (.075, .045), (.045, .055), (.045, .10), (.028, .11), (.028, .16), (0, .165)], th, ax, sd, 16))
    for k in range(2):
        a = math.radians(90 + 180 * k)
        rd = Vector((0, math.cos(a), math.sin(a)))
        tn = Vector((0, -math.sin(a), math.cos(a)))
        T(K.lathe("tslv", [(.035, .04), (.056, .07), (.058, .16), (.046, .18), (.046, .22), (.056, .23), (.056, .26), (.034, .28), (.030, .34)], th, rd, sd, 12))
        T(S.tube("thorn", [th + ax * .125, th + ax * .12 + rd * .10 + tn * .05, th + ax * .02 + rd * .15 + tn * .085, th + rd * .20 + tn * .045], .011, 6, st, True))

        def ts(r, le, te, th_, tw):
            tr = math.radians(tw)
            return (th + rd * r + tn * le * math.cos(tr) + ax * le * math.sin(tr), th + rd * r - tn * te * math.cos(tr) - ax * te * math.sin(tr), ax, th_)
        T(K.foil("tb", [ts(.30, .040, .040, .040, 8), ts(.40, .055, .055, .030, 8), ts(.60, .075, .150, .024, 8), ts(1.24, .075, .150, .016, 7), ts(1.32, .060, .135, .010, 7), ts(1.345, .03, .09, .005, 7)], m["blade"], 6))
        T(K.foil("tbr", [ts(1.02, .0775, .1525, .0205, 7.4), ts(1.12, .0775, .1525, .0195, 7.3)], m["red"], 6))
        T(K.foil("tbw", [ts(1.12, .0775, .1525, .0195, 7.3), ts(1.22, .0775, .1525, .0185, 7)], m["white"], 6))

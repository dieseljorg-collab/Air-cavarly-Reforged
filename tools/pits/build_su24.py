"""Build the Su-24M's full cockpit from su24_layout.py.

    python build_su24.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/su24.glb, models/pits/su24.png and data/cockpits/full/su24.json. It takes the place of the node Su24_Pit
of models/su24.glb (the plain cockpit that everyone but the player keeps); the glass of the sight and the canopy stay that
model's.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import jet_parts as P
import kit
import soviet_parts as SP
import su24_layout as L
from geo import move, turn
from jet_parts import curve, flat, slab, soft
from kit import KINDS, LAMP, LOOKS, MATS, SHELL, UV, picture, record
from su24_layout import MAIN, NAV, PILOT, U, V, D
np = kit.np

kit.start(L.LIGHTS, 4096)
kit.atlas.pack = kit.atlas.tight
art.RES = 3.1
kit.SOFTEN = .3
P.use(D); SP.use(L)
TEAL = L.BASE
MATS["Teal"] = ("body", (114, 139, 134), .62, 0, SHELL)              # the painted metal everything is screwed to
MATS["TealDark"] = ("body", (84, 102, 99), .7, 0, SHELL)
MATS["Coaming"] = ("body", (64, 66, 67), .93, 0, SHELL)
MATS["Black"] = ("body", (70, 71, 73), .6, 0, SHELL)
MATS["Dome"] = ("body", (206, 206, 192), .4, 0, 0)
MATS["Grip"] = ("body", (120, 123, 118), .5, 0, 0)
MATS["Smoke"] = ("body", (54, 56, 58), .4, 0, 0)
MATS["Gold"] = ("body", (226, 190, 104), .4, .1, 0)

# the rim of the hole in the hull, as tools/jets/spec_jet.py cuts it: half width and height along x
_X, _HW, _SY = (4.24, 4.44, 4.64, 4.84, 5.04, 5.24, 5.34, 5.54, 5.74, 6.04, 6.34, 6.64), (.355, .450, .515, .567, .610, .646, .659, .687, .713, .733, .745, .742), (.702, .706, .706, .711, .715, .719, .720, .718, .711, .704, .705, .722)
rim = lambda x: float(np.interp(x, _X, _HW))                                      # noqa: E731
sill = lambda x: float(np.interp(x, _X, _SY))                                     # noqa: E731
FLOOR = -.042


def pictures():
    SP.pictures()
    for p in L.PANELS:
        for i in p["items"]:
            if i["kind"] == "firebut":
                picture("sprite:" + i["id"], art.legend(29, 29, "\n".join(i["cap"]), 5.6, (196, 34, 28), (255, 236, 226)))
    picture("jettbar", art.legend(330, 20, "АВТОНОМНЫЙ СБРОС ФОНАРЯ", 13, (190, 36, 32), (240, 226, 214), 3.0))


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def firebut(g, p, i, m):
    """A red cap over a push button; it lights when its engine burns."""
    w, h = i["w"], i["h"]
    g.box((0, 0, 1.5), (w + 3, h + 3, 3), "DarkSteel", .8)
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), 18, press=.004)
    g.box((0, 0, 9), (w, h, 14), "RedPaint", 2.4)
    g.quad((0, 0, 16.1), w - 4.4, h - 4.4, "Pic_INST", UV["sprite:" + i["id"]])
    g.mats["FireLit"] = ("body", (255, 40, 24), .3, 0, LAMP)
    g.box((0, -h / 2 + 4, 16.3), (w - 8, 3, .8), "FireLit")


def gear24(g, p, i, m):
    """The undercarriage lever: a flat arm with a thick white grip."""
    g.box((0, 0, .5), (9, 58, 1), "Void")
    for s in (-1, 1):
        g.box((s * 5.6, 0, 1), (1.6, 60, 2), "DarkSteel", .4)
    g.item = record(i, p, m, (0, 0, -16), 26, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 56])
    g.box((0, 0, 14), (5, 12, 60), "DarkSteel", 1.5)
    g.loft([[(x * k, y, 52 + z * k) for x, z in ((10 * math.cos(q * math.tau / 16), 8.5 * math.sin(q * math.tau / 16)) for q in range(16))] for y, k in ((-23, .55), (-21, .85), (-15, 1), (15, 1), (21, .85), (23, .55))], "Grip", 55, flip=True)


KINDS["firebut"] = firebut
LOOKS["gear24"] = gear24


# --- what everything stands on ----------------------------------------------------------------------------------------------
def on_face(f):
    """A plane of the layout as a drawing frame in millimetres: x right, y up, z out of it."""
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = f.r / 1000, f.u / 1000, f.n / 1000, f.o
    return m


def back(g, f, pts, mat="Teal", deep=14, top=-.4, bevel=1.5):
    """A plate behind a group of panels; pts in millimetres on its plane, x right, y up."""
    q = list(pts)
    if sum(q[k][0] * q[(k + 1) % len(q)][1] - q[(k + 1) % len(q)][0] * q[k][1] for k in range(len(q))) < 0:
        q.reverse()
    g.mx = on_face(f); g.prism(q, -deep, top, mat, bevel=bevel); flat()


def housing(g, id, down, mat, grow=1.5, bevel=3.0):
    """The box behind a panel that stands out: its outline, going down to the front panel."""
    p = next(p for p in L.PANELS if p["id"] == id)
    o = p["shape"] or [(0, 0), (p["w"], 0), (p["w"], p["h"]), (0, p["h"])]
    cu, cv = p["w"] / 2, p["h"] / 2
    q = [(cu + (u - cu) * (1 + grow / cu), -(cv + (v - cv) * (1 + grow / cv))) for u, v in o]
    if sum(q[k][0] * q[(k + 1) % len(q)][1] - q[(k + 1) % len(q)][0] * q[k][1] for k in range(len(q))) < 0:
        q.reverse()
    g.mx = kit.frame(p); g.prism(q, -down, -12, mat, bevel=bevel); flat()


def main_panel(g):
    f = lambda q: [(U(x, d), V(y)) for x, y, d in q]                       # noqa: E731
    back(g, MAIN, f([(104, 418, PILOT), (230, 367, PILOT), (283, 348, PILOT), (463, 340, PILOT), (467, 334, 0), (791, 334, 0), (788, 343, NAV), (1010, 349, NAV), (1172, 414, NAV), (1172, 716, NAV), (788, 716, NAV), (788, 719, 0), (440, 719, 0), (440, 802, PILOT), (290, 802, PILOT), (290, 716, PILOT), (104, 716, PILOT)]), deep=16)
    for id, down, mat in (("sight", 64, "Smoke"), ("p_rv", 26, "Teal"), ("tv", 64, "Smoke")):      # the others are thick enough themselves
        housing(g, id, down, mat, .6, 1.2)
    # the hood round the television tube: one bent sheet with round corners
    a, b, c, d = U(815, NAV) - 3, U(1015, NAV) + 3, V(350) + 3, V(470)
    line = [(a, d - 30), (a, d), (a, c - 12), (a + 4, c - 4), (a + 12, c), (b - 12, c), (b - 4, c - 4), (b, c - 12), (b, d), (b, d - 30)]
    deepz = [62, 78, 92, 96, 98, 98, 96, 92, 78, 62]
    g.mx = on_face(MAIN)
    rows = [[(x, y, 40) for x, y in line], [(x, y, z) for (x, y), z in zip(line, deepz)]]
    n = 3.2
    inn = [(x + (n if k < 4 else -n if k > 5 else 0), y - (n if 2 < k < 7 else 0), z) for k, ((x, y), z) in enumerate(zip(line, deepz))]
    g.loft(rows + [inn, [(x, y, 40) for x, y, z in inn]], "Coaming", 32, (False, False), False, flip=True)
    flat()
    # the side panels' own plates
    for S, e in ((L.LS, L.LS_EDGE), (L.RS, L.RS_EDGE)):
        q = [S.place(*p, -.0012) for p in e]; n_ = np.array(S.n) * .010
        g.loft([[tuple(p - n_) for p in q], [tuple(p) for p in q]], "Teal", 0, flip=S is L.LS)
        # and the skirt from their lower edge down behind the console
    # down from the panel's lower edge: the sides of the leg wells
    slab([(5.30, .367), (5.478, .367), (5.500, .360), (5.500, FLOOR), (5.30, FLOOR)], -.105, .105, "Teal")
    slab([(5.32, .30), (5.505, .30), (5.485, .10), (5.32, .10)], -.452, -.276, "TealDark")


def lip():
    """The edge of the glare shield: a soft line from under the port sill over all the instruments to the starboard one."""
    q = lambda px, py, dx, up=0.0: MAIN.at(U(px, dx), -V(py) - up, .003)                             # noqa: E731
    return soft([L.LS.place(46, 486, .004), L.LS.place(76, 436, .004), q(104, 403, PILOT), q(166, 377, PILOT), q(230, 352, PILOT), q(280, 334, PILOT), q(340, 327, PILOT), q(463, 324, PILOT), q(560, 322, 0), q(700, 322, 0), q(790, 325, 0), q(815, 329, NAV), q(915, 330, NAV), q(1012, 334, NAV), q(1090, 364, NAV), q(1172, 398, NAV), L.RS.place(1200, 434, .004), L.RS.place(1232, 486, .004)], 121, .030)


def coaming(g):
    """The anti-glare shield: a padded roll round the panel's upper edge, and the skin from there to the windscreen's foot."""
    Q = lip(); n = len(Q); mid = np.array((0, 0, .30 + L.GROUND))
    xs = (5.26, 5.12, 4.98, 4.84, 4.70, 4.58, 4.48, 4.38, 4.37)
    def skin(x, s_):                                     # the hull in front of the hole in it (the body's sections in tools/jets/su24.py)
        c, t, w, e = (float(np.interp(x, (4.4, 6.0), q)) for q in ((.03, .10), (.77, .96), (.88, .88), (2.6, 3.2)))
        return c + (t - c) * (1 - min(abs(s_) / w, 1) ** e) ** (1 / e)
    rows = [[] for _ in range(6 + len(xs))]
    for k, p in enumerate(Q):
        e = np.array(Q[min(k + 1, n - 1)]) - np.array(Q[max(k - 1, 0)]); e[1] = 0; e /= np.linalg.norm(e)
        d = np.array((-e[2], 0, e[0]))
        fwd = np.array((0, 1.0, 0)); R = .0095 * min(1, .25 + .75 * min(k, n - 1 - k) / 7)      # it runs out thin at both ends
        for j, a in enumerate((-150, -105, -60, -15, 30, 75)):              # the roll: from under the edge round to its top
            t = math.radians(a)
            rows[j].append(tuple(p + d * (R * (1 + math.sin(t)) - .0055) - fwd * R * math.cos(t) * 1.3))
        top = p + d * (R * 2 - .0055)
        for j, x in enumerate(xs):                       # and forward: vaulted, falling to the foot of the windscreen
            w, y0 = rim(x) + .022, sill(x) - .034
            yc = float(np.interp(x, (4.27, 4.5, 4.82, 5.12, 5.30, 5.42), (.706, .728, .762, .806, .838, .85)))
            u = max(-1, min(1, top[0] / .70))
            y = y0 + (yc - y0) * max(1 - abs(u) ** 3.0, 0)
            over = float(np.interp(x, (4.70, 5.12), (1, 0)))       # it rides up over the hull's edge there and lies on the skin
            wide = float(np.interp(x, (4.24, 4.7), (.403, .58))) - .012
            ss = u * (w + (wide - w) * over)
            rows[6 + j].append(D(x, y + (skin(x, ss) + (.013 if x > 4.375 else -.004) - y) * over, ss))
    v = [q for r in rows for q in r]
    g.add(v, [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)], "Coaming", 60)
    # a dark curtain behind the panel's edge: no daylight comes in under the shield
    g.loft([[tuple(p + np.array((0, .012, .004))) for p in Q], [(p[0], p[1] + .05, .45 + L.GROUND) for p in Q]], "TealDark", 0, (False, False), False, flip=True)
    # the brass handle of the ventilation on the shield, beside the middle post
    c = D(5.33, .838, .050)
    g.lathe([(.013, -.01), (.013, .010), (.009, .016)], "DarkSteel", c, 16); g.lathe([(.006, .01), (.005, .032), (.008, .036), (.0115, .043), (.012, .050), (.009, .057), (.003, .061)], "Brass", c, 16, smooth=70)


HX = -.36


def hud(g):
    """The sight ППВ: its black body with the lens, two broad arms with a knob each, the thin frame round the glass and two
    smoked visors over it (the glass itself is the aircraft's)."""
    g.mx = move(HX, 0, 0)
    (xt, yt), (xb, yb), hw = (5.47, 1.150), (5.32, .925), .108                 # tools/jets/office.py hud()
    at = lambda u, q, f=0.0: D(xb + (xt - xb) * q + f, yb + (yt - yb) * q, u)       # noqa: E731
    slab([(5.27, .70), (5.27, .872), (5.285, .884), (5.405, .884), (5.418, .872), (5.418, .76), (5.38, .70)], -.112, .112, "Black")
    g.lathe([(.080, -.012), (.080, .004), (.076, .008), (.070, .008), (.067, .003)], "Smoke", D(5.340, .884, 0), 44); g.lathe([(.067, .003), (.05, .006), (.0, .010)], "Void", D(5.340, .884, 0), 40)
    m = 10
    top = [(hw - .022 + .022 * math.sin(a / (m - 1) * math.pi / 2), 1 - .09 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim_ = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q) for u, q in rim_], .0034, "Black", 10, close=True)
    for s in (-1, 1):
        # the arm: a plate, broad at the knob, thin at the top, and down inside the body
        prof = [(5.300, .800), (5.300, .930), (5.306, 1.010), (5.345, 1.060), (5.424, 1.120), (5.440, 1.142), (5.452, 1.146), (5.456, 1.134), (5.420, 1.060), (5.404, 1.005), (5.398, .930), (5.398, .800)]
        slab(prof, s * .1115, s * .1215, "Black")
        c = D(5.352, .985, s * .1345)
        g.lathe([(.034, -.016), (.036, -.013), (.036, .011), (.033, .014), (.020, .015)], "Smoke", c, 36, axis="x", cap=(True, True))
        b = D(5.386, .985, s * .1425)                            # its knob, towards the pilot
        g.lathe([(.017, -.03), (.017, .004), (.015, .006)], "DarkSteel", (b[0], b[1], b[2]), 30, axis="y", cap=(True, True))
        kn = np.eye(4); kn[:3, 0], kn[:3, 1], kn[:3, 2], kn[:3, 3] = (1, 0, 0), (0, 0, 1), (0, -1, 0), (b[0] + HX, b[1], b[2])
        g.mx = kn; g.lathe([(.0135, 0), (.0135, .018), (.0115, .021)], "Gold", seg=20); g.box((0, 0, .0215), (.019, .0045, .003), "DarkSteel", .001)
        g.mx = move(HX, 0, 0)
        g.lathe([(.0052, 0), (.0052, .003), (.0034, .0045)], "DarkSteel", D(5.330, .900, s * .1215), 14, axis="x", cap=(True, True))
    g.tube([D(5.352, .985, -.150), D(5.372, 1.000, -.178), D(5.404, 1.018, -.220)], [.0075, .0085, .0095], "Smoke", 14)      # the camera's stub at the port side
    g.lathe([(.0078, 0), (.0070, .003), (.0, .004)], "Grip", D(5.404, 1.018, -.220), 16, axis="x")
    # the visor: a bent strip from arm to arm, under the canopy's bow
    for y, x0, w, r in ((1.163, 5.440, .024, .030),):
        H = .1165
        half = [(H, 1.095), (H, y - r)] + [(H - r + r * math.cos(t), y - r + r * math.sin(t)) for t in [k * math.pi / 16 for k in range(1, 9)]] + [(H * .4, y + .003), (0, y + .004)]
        ln = half + [(-u, q) for u, q in half[:-1][::-1]]
        ring = lambda o: [np.array(o) for o in ln]                             # noqa: E731, B023
        out = [[], [], [], []]
        for k, (u, q) in enumerate(ln):
            a, b = np.array(ln[max(k - 1, 0)]), np.array(ln[min(k + 1, len(ln) - 1)]); t = (b - a) / np.linalg.norm(b - a); no = np.array((t[1], -t[0])) * .0028
            sl = (q - 1.15) * .6
            for j, (x, h) in enumerate(((x0 + sl, 1), (x0 + sl + w, 1), (x0 + sl + w, 0), (x0 + sl, 0))):
                out[j].append(D(x, q + no[1] * h, u + no[0] * h))
        g.loft(list(zip(*out)), "Black", 35, flip=True)
    flat()


def consoles(g):
    for s in (-1, 1):
        # box under the panels beside the seat, its edge rounded
        a, b = s * .568, s * .755
        slab([(5.545, .345), (6.545, .275), (6.545, FLOOR), (5.42, FLOOR), (5.42, .36), (5.50, .36)], a, b, "Teal")
        g.tube([D(5.56, .3425, a), D(6.545, .2735, a)], .0045, "Teal", 8)
        for k in range(8):
            x = 5.62 + k * .12; g.lathe([(.0036, 0), (.0036, .0014), (.0024, .0022)], "DarkSteel", D(x, .345 - (x - 5.545) * .07 - .024, a - s * .0002), 8, axis="x", cap=(True, True))
        # the wall: up from the console, in under the sill, up to the rim
        xs = [5.17, 5.26, 5.34, 5.44, 5.54, 5.74, 5.94, 6.14, 6.34, 6.60]
        sec = lambda x: [(.7530, FLOOR), (.7530, .560), (.7500, .580), (.7420, .592), (max(rim(x) - .004, .60), .604), (rim(x) - .012, .614), (rim(x) - .012, sill(x) - .010 if x > 5.3 else .620), (rim(x) - .004, sill(x) + .001 if x > 5.3 else .622)]     # noqa: E731
        g.loft([[D(x, y, s * w) for w, y in sec(x)] for x in xs], "Teal", 40, (False, False), False, flip=s > 0)
        q = lip()[::s]                                  # the seal along the rim, one piece with the end of the shield's roll
        k = max(k for k in range(len(q)) if abs(q[k][0]) < rim(13.6 - q[k][1]) - .012)
        ln = [tuple(q[j] + np.array((0, .002, .004))) for j in (k - 9, k - 5, k - 1)] + [D(x, sill(x) + .001, s * (rim(x) - .006)) for x in (5.435, 5.50, 5.6, 5.8, 6.0, 6.2, 6.4, 6.60)]
        ln = [tuple(p) for p in curve(ln, 4)]; g.tube(ln, [.007 + .0030 * min(1, k / 5) for k in range(len(ln))], "Coaming", 10)
        for x in (5.72, 5.96, 6.20, 6.44):               # ribs under the sill, and what runs along the wall
            g.box(D(x, .604, s * (rim(x) + .012)), (.030, .022, .020), "TealDark", .003)
        g.tube([D(x, .600, s * (rim(x) - .018)) for x in (5.60, 5.8, 6.0, 6.2, 6.4, 6.58)], .0070, "Black", 8); g.tube([D(x, .583, s * (rim(x) - .012)) for x in (5.60, 5.8, 6.0, 6.2, 6.4, 6.58)], .0050, "Hose", 7)
    # the middle: what the panels between the seats stand on
    slab([(5.495, .359), (6.205, .234), (6.205, FLOOR), (5.495, FLOOR)], -.106, .106, "Teal")
    slab([(6.20, .20), (6.585, .20), (6.585, FLOOR), (6.20, FLOOR)], -.106, .106, "TealDark")
    for s in (-1, 1):
        g.tube([D(5.50, .3565, s * .1055), D(6.205, .2325, s * .1055)], .0045, "Teal", 8)
    g.box(D(5.88, FLOOR - .006, 0), (1.51, 1.45, .012), "Floor")
    g.box(D(5.175, .26, 0), (1.52, .012, .60), "TealDark"); g.box(D(5.175, .59, 0), (1.22, .012, .11), "TealDark")
    # pedals for the pilot, foot rests for the navigator
    for c in (-.36, .36):
        for s in (-1, 1):
            g.mx = move(*D(5.24, .115, c + s * .105)) @ turn((1, 0, 0), 62)
            g.box((0, 0, 0), (.105, .200, .012), "DarkSteel", .005); g.box((0, .012, .008), (.080, .140, .005), "TealDark", .003)
            for k in range(6):
                g.box((0, -.090 + k * .010, .0085), (.092, .0044, .005), "Smoke", .001)
            flat(); g.tube([D(5.22, .07, c + s * .105), D(5.19, .0, c + s * .105), D(5.18, FLOOR, c + s * .105)], .011, "DarkSteel", 10)
    # hoses: oxygen and suit air from the left console to the seat, the same for the navigator
    for s in (-1, 1):
        for q, r in ((0, .014), (.05, .010)):
            g.tube([tuple(p) for p in curve([D(6.32 + q, .270, s * .660), D(6.30 + q, .350, s * .655), D(6.27 + q, .390, s * .610), D(6.24 + q, .350, s * .575), D(6.22 + q, .29, s * .555)], 5)], r, "Hose", 10)
        g.lathe([(.024, 0), (.024, .012), (.018, .020)], "Smoke", D(6.32, .278, s * .660), 18)
    # the red bar along the port sill that throws the canopy off
    p = next(p for p in L.PANELS if p["id"] == "l_wall"); m = kit.frame(p)
    g.mx = m; g.item = record(dict(id="can_jett", kind="pull", name="АВТОНОМНЫЙ СБРОС ФОНАРЯ: throws the canopy off (kept from working here)", pos=["IN", "PULLED"], start=0), p, m, (300, 102, 60), 40, slide_out=.02, grab=[0, 0, 12])
    line = [(150, 100, 26), (165, 101, 44), (200, 102, 54), (300, 103, 62), (400, 103, 72), (440, 102, 76), (462, 101, 70), (470, 100, 52)]
    sec = [(-5, -9), (3, -9), (5, -6), (5, 6), (3, 9), (-5, 9)]
    g.loft([[(x, y + b, z + a) for a, b in sec] for x, y, z in line], "RedPaint", 35, flip=True)
    u = UV["jettbar"]; a, b = np.array((206., 102, 60.4)), np.array((398., 103, 77.6)); w = 6.4
    g.add([(a[0], a[1] - w, a[2]), (b[0], b[1] - w, b[2]), (b[0], b[1] + w, b[2]), (a[0], a[1] + w, a[2])], [(0, 1, 2, 3)], "Picture", 0, [(u[0], u[3]), (u[2], u[3]), (u[2], u[1]), (u[0], u[1])])
    flat()
    # the bracket the clock and the compass hang from
    f = L.TOP; g.mx = on_face(f); g.box((61, 6, -10), (118, 16, 8), "TealDark", 2); g.box((36, -4, -14), (26, 26, 10), "TealDark", 2); g.box((100, -10, -14), (22, 26, 10), "TealDark", 2); flat()


def behind(g):
    """The bulkhead behind the seats, their rails."""
    slab([(6.575, FLOOR), (6.590, .735), (6.625, .735), (6.610, FLOOR)], -.735, .735, "TealDark")
    for c in (-.36, .36):
        for s in (-1, 1):
            slab([(6.44, FLOOR), (6.53, FLOOR), (6.585, 1.20), (6.545, 1.20)], c + s * .10, c + s * .125, "PitDark")


def stick(g):
    """The control stick: a dark post out of a gaiter, a black grip, and the pale block on its head with the red release
    button, the trimmer and two brass ones. It follows the pilot's hand."""
    x = 5.70
    g.lathe([(.085, .0), (.081, .012), (.058, .032), (.062, .040), (.040, .060), (.044, .067), (.026, .085)], "Rubber", D(x, FLOOR, HX), 26)
    m = move(*D(x, FLOOR + .01, HX)) @ np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[7, 9])
    g.tube([(0, 0, 40), (0, 0, 250), (0, -4, 300), (0, -8, 330)], [16, 15, 14, 15], "DarkSteel", 14)
    g.lathe([(22, 318), (25, 322), (25, 332), (21, 337)], "Smoke", (0, -6, 0), 22)
    R = lambda z, dx, dy, a, b: SP.rounded(z, dx, dy, a, b, 18, .2)                        # noqa: E731
    g.loft([R(332, 0, -8, 17, 20), R(350, 0, -7, 16.5, 20), R(392, 0, -3, 17, 21), R(420, 0, 2, 18, 22), R(432, 0, 6, 20, 24), R(436, 0, 7, 17, 20)], "KnobBlack", 60)
    g.loft([R(428, 0, 8, 22, 24), R(434, 0, 9, 30, 28), R(452, 0, 11, 33, 30), R(478, 0, 12, 32, 28), R(488, 0, 12, 27, 22), R(491, 0, 12, 18, 14)], "Grip", 55)
    # what sits on its face, towards the pilot
    tl = lambda x_, y, z, a=48: m @ move(x_, y, z) @ turn((1, 0, 0), a)                     # noqa: E731
    g.mx = tl(-19, -8, 486, 34); g.lathe([(9.5, -8), (9.5, 6), (8, 7.5)], "Grip", seg=18); g.lathe([(7.5, 6), (7.5, 11), (6, 13)], "RedPaint", seg=18)
    g.mx = tl(6, -10, 487, 40); g.lathe([(9, -8), (9, 5), (7.5, 6)], "KnobBlack", seg=18); g.lathe([(3, 5), (3, 9), (6.5, 10.5), (6, 14), (2, 15)], "KnobBlack", seg=14)
    for x_, z in ((-20, 462), (22, 470), (22, 454)):
        g.mx = tl(x_, -17, z, 84); g.lathe([(5.6, -6), (5.6, 2), (4.6, 3)], "Smoke", seg=14); g.lathe([(4.0, 2), (4.0, 5), (2.6, 6)], "Gold", seg=12)
    g.mx = m; g.tube([(0, 38, 452), (0, 50, 438), (0, 48, 410), (0, 32, 388)], [4, 5, 5, 3.6], "DarkSteel", 10)                                    # the trigger
    g.tube([(-18, 12, 424), (-31, 18, 396), (-33, 18, 362), (-24, 10, 338)], [3.4, 5, 5, 4], "KnobBlack", 8, flat=.6)                        # wheel brake lever
    flat()


def seats(g):
    for c in (-.36, .36):
        SP.seat(g, D, 2.42, -.02, c, .08)


def fixings(g):
    """The small round lights that shine on the panels, and screws at the corners of the boxes."""
    for p in L.PANELS:
        g.mx = kit.frame(p)
        for u, v in p.get("fits", ()):
            g.lathe([(5.2, 0), (5.2, 1.4), (4.2, 2.2)], "DarkSteel", (u, -v, 0), 10, cap=(False, False)); g.lathe([(4.2, 1.2), (4.2, 2.8), (2.6, 4.2), (.6, 4.7)], "Dome", (u, -v, 0), 10, smooth=70)
        for u, v in p.get("bolts", ()):
            g.lathe([(6, 0), (6, 3), (5.2, 3.8), (3, 3.8), (3, 3.2)], "TealDark", (u, -v, 0), 18)
        if not p["shape"] and min(p["w"], p["h"]) > 40 and p["light"] in ("CONSOLE", "PANEL") and not p["id"].endswith("_wall"):
            for u in (3.6, p["w"] - 3.6):
                for v in (3.6, p["h"] - 3.6):
                    g.lathe([(2.6, 0), (2.6, 1.0), (1.9, 1.6)], "DarkSteel", (u, -v, 0), 7)
    flat()


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    for p in L.PANELS:                                   # the many small switches are plain levers
        for i in p["items"]:
            if i["kind"] == "toggle" and i["tip"] in ("steel", "white"):
                i["thin"] = True
        if p["light"] == "CONSOLE" and not p["res"]:
            p["res"] = 1.4 if p["id"] == "l_thr" else 2.45
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .5; g.fine = 28; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris; g.coarse = .7
    for part in (main_panel, coaming, hud, consoles, behind, stick, seats, fixings):
        flat(); k = g.tris; part(g); print(part.__name__, g.tris - k)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/su24", f"{ROOT}/data/cockpits/full/su24.json", cell=.5)


if __name__ == "__main__":
    main()

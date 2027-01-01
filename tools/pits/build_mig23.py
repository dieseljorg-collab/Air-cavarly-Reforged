"""Build the MiG-23M's full cockpit from mig23_layout.py.

    python build_mig23.py              (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/mig23.glb, models/pits/mig23.png and data/cockpits/full/mig23.json. It takes the place of the node
MiG23_Pit of models/mig23.glb (the plain cockpit that everyone but the player keeps); the canopy and the sight's glass stay
that model's. Seat, stick, throttle and the small levers are shared with the MiG-21 (mig_parts.py).
"""
import math
import os
import sys
import types
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import jet_parts as P
import kit
import mig23_layout as L
import mig_parts as M
import soviet_parts as R
from jet_parts import curve, flat, slab, stuffed
from geo import move, turn
from kit import KINDS, LOOKS, MATS, SHELL, record
from mig23_layout import D
from soviet_parts import on_face

np = kit.np
kit.start(L.LIGHTS, 4096)
art.RES = 4.0
kit.SOFTEN = .3
P.use(D); M.use(D)
R.use(types.SimpleNamespace(PANELS=L.PANELS, K=1.0))
T = L.TEAL
MATS["Teal"] = ("body", T, .6, 0, SHELL); MATS["TealSide"] = ("body", T, .97, 0, SHELL)
MATS["TealDark"] = ("body", (18, 74, 72), .66, 0, SHELL); MATS["TealCap"] = ("body", (42, 134, 126), .45, 0, 0)
MATS["PitBlue"] = MATS["Teal"]; MATS["PitDark"] = MATS["TealDark"]        # the shared Soviet parts in this cockpit's paint
MATS["Lip"] = ("body", (24, 92, 88), .7, 0, SHELL)
MATS["Well"] = ("body", (18, 48, 47), .8, 0, SHELL)
MATS["Sight"] = ("body", (34, 35, 36), .55, 0, SHELL)
MATS["Cream23"] = ("body", (150, 148, 138), .8, 0, SHELL)
MATS["Worn"] = ("body", (88, 85, 80), .95, 0, SHELL)
MATS["Wrap"] = ("body", (40, 41, 42), .75, 0, 0)                     # the throttle's ribbed black cylinder


# --- levers only this aircraft has --------------------------------------------------------------------------------------
def sweep_mig(g, p, i, m):
    """The wings' lever: a black stalk with a round head that runs in a slot. x is forward."""
    w = i["travel"] * 1000
    g.box((w / 2, 0, .4), (w + 18, 7, .9), "Void")
    for s in (-1, 1):
        g.box((w / 2, s * 7.5, 1.4), (w + 24, 7, 2.8), "DarkSteel", .8)
    g.item = record(dict(i, kind="throttle"), p, m, (0, 0, 0), 18, travel=i["travel"], grab=[0, 0, 40])
    g.box((0, 0, 14), (9, 4.4, 30), "Steel", 1)
    g.tube([(0, 0, 26), (0, 0, 44)], 4.2, "Gun", 10)
    g.lathe([(5, 40), (10, 43), (12, 49), (11, 56), (6, 60), (.1, 61)], "KnobBlack", seg=20, smooth=70)


def bar(y0, y1, w, z, h):
    return [(-w, y0, z), (w, y0, z), (w, y0, z + h), (-w, y0, z + h)], y1


def canopy_bar(g, p, i, m):
    """One of the canopy's long flat levers along the sill: a pivot aft, a broad blade forward of it with a rounded end."""
    g.lathe([(11, 0), (11, 6), (8, 9)], "TealDark", seg=18)
    g.item = record(i, p, m, (0, 0, 5), 46, deg=[-a for a in i["swing"]], ax="z", grab=[-110, 0, 18])
    g.lathe([(7.5, 7), (7.5, 15), (5, 16)], "Steel", seg=14)
    sec = lambda x, w, z, h: [(x, -w, z), (x, w, z), (x, w, z + h * .6), (x, w * .7, z + h), (x, -w * .7, z + h), (x, -w, z + h * .6)]       # noqa: E731
    g.loft([sec(8, 5, 8, 5), sec(0, 8, 8, 6), sec(-20, 8, 9, 6), sec(-44, 8.5, 13, 7), sec(-120, 9.5, 14, 8), sec(-134, 8, 14, 7), sec(-140, 4, 15, 5)], i.get("col", "Brown"), 40)


def chute_arm(g, p, i, m):
    """The brake chute's red handle: a flat bar with an eye at its end."""
    for s in (-1, 1):
        g.box((s * 7, 0, 5), (3, 12, 10), "DarkSteel", .6)
    g.item = record(i, p, m, (0, 0, 7), 20, deg=[-a for a in i["swing"]], ax="x", grab=[0, -30, 14])
    g.loft([[(-w, y, z), (w, y, z), (w, y, z + h), (-w, y, z + h)] for y, w, z, h in ((5, 5, 4, 6), (-6, 6.5, 5, 7), (-26, 7, 6, 7), (-44, 7, 7, 6), (-50, 5, 8, 4))], "RedPaint", 40, flip=True)
    g.lathe([(3.6, 13.1), (3.6, 13.6)], "Void", (0, -41, 0), 12, cap=(False, True))


def brake_arm(g, p, i, m):
    """The nose wheel's brake: a white handle that stands out of the panel and swings across it."""
    g.lathe([(7, 0), (7, 12), (5, 14)], "Gun", seg=16)
    g.item = record(i, p, m, (0, 0, 14), 20, deg=[-a for a in i["swing"]], ax="z", grab=[-26, 0, 20])
    g.loft([[(x, y - w, z), (x, y + w, z), (x, y + w, z + 4), (x, y - w, z + 4)] for x, y, w, z in ((5, 0, 4, 14), (-8, 0, 4.5, 16), (-22, 0, 7, 18), (-38, 0, 7.5, 18), (-44, 0, 4, 18))], "Cream23", 40)


def gear_23(g, p, i, m):
    """The gear lever: a bright arm out of a black box, a long turquoise grip at its end."""
    for s in (-1, 1):
        g.prism([(s * 10 - 2, -32), (s * 10 + 2, -32), (s * 10 + 2, 32), (s * 10 - 2, 32)], 0, 18, "Gun", bevel=.8)
    g.box((0, 0, .5), (16, 62, 1), "Void")
    g.item = record(i, p, m, (0, 0, -10), 26, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 46])
    g.box((0, 0, 8), (6, 13, 40), "Steel", 1.5)
    sec = lambda z, a, b: [(a * math.cos(q * math.tau / 16), b * math.sin(q * math.tau / 16), z) for q in range(16)]         # noqa: E731
    g.loft([sec(24, 5, 7), sec(28, 8, 10), sec(40, 8.5, 11), sec(56, 9.5, 12), sec(65, 9, 11), sec(70, 6, 7)], "TealCap", 60)
    g.box((0, -12.0, 47), (5, 1.2, 20), "White", .4)


KINDS.update(sweep_mig=sweep_mig)
def tag_red(g, p, i, m):
    """The red grip of АВАР ШАССИ on its rod, lying across, with two cut lines for the fingers."""
    g.item = record(i, p, m, (0, 0, 0), 20, slide_out=i["travel"], grab=[0, 0, 16])
    g.tube([(0, 0, -30), (0, 0, 10)], 3, "Steel", 8)
    g.prism([(-28, -9), (24, -9), (30, -3), (30, 5), (24, 9), (-28, 9), (-32, 5), (-32, -5)], 9, 17, "RedPaint", bevel=1.5)
    for y in (-3, 3): g.box((-1, y, 17.1), (44, 1.2, .3), "Gun")


LOOKS.update(tag_red=tag_red, canopy_bar=canopy_bar, chute_arm=chute_arm, brake_arm=brake_arm, gear_23=gear_23)


# --- what carries it all ----------------------------------------------------------------------------------------------------
def back(g, f, pts, mat="Teal", deep=14, top=-1.0):
    g.mx = on_face(f); g.prism([(u, -v) for u, v in pts][::-1], -deep, top, mat, bevel=1); flat()


def sheet(g, rows, mat, flip=False, smooth=35):
    """A skin through rows of drawing points (x, y, s)."""
    g.loft([[D(*p) for p in r] for r in rows], mat, smooth, (False, False), False, flip=flip)


def main_panel(g):
    back(g, L.MAIN, [(-296, -3), (299, -3), (299, 246), (-296, 246)], "Teal", 10, .5)
    back(g, L.MAIN, [(-318, -3), (318, -3), (318, 292), (-318, 292)], "TealDark", 16, -12)               # closes the corners to the walls
    back(g, L.SHELF, [(-296, 146), (-296, 75), (-130, -3), (-98, -4), (-98, 146)], "Teal", 12, .5)
    back(g, L.SHELF, [(98, 146), (98, -4), (132, -3), (296, 75), (296, 146)], "Teal", 12, .5)
    back(g, L.SHELF, [(-110, 12), (110, 12), (110, 150), (-110, 150)], "TealDark", 20, -8)
    g.mx = on_face(L.SHELF); g.box((0, -147.5, -3), (592, 3, 20), "Teal", 1)                                # the shelf's lower edge stands out a little
    back(g, L.PED, [(-74, -4), (74, -4), (74, 250), (-74, 250)], "Teal", 130, 0)
    flat()


def sight(g):
    """The ASP-23D: a black block on the shelf with a louvred box over it, a worn leather pad to save the pilot's head, a
    drum at either side, a round housing for the brightness knob, the big lens under the glass."""
    g.mx = on_face(L.ASP)
    g.box((100, -54, -49), (186, 64, 94), "Sight", 4); g.box((100, -100, -45), (196, 78, 100), "Sight", 4)
    # the box of slots on top: shell, dark mouth, ten fins
    g.box((100, 1, -24), (204, 7, 102), "Sight", 2); g.box((100, -32, -24), (204, 5, 102), "Sight", 2)
    for s in (-1, 1):
        g.box((100 + s * 99, -15.5, -24), (6, 30, 102), "Sight", 2)
    g.box((100, -15.5, 2), (194, 29, 2), "Void")
    for k in range(13):
        if 2 <= k <= 10: g.box((100 + (k - 6) * 15.2, -15.5, 13), (2.2, 28, 24), "Sight", .5)      # noqa: E701
    for u in (12, 56, 100, 144, 188):
        g.lathe([(2.4, 27), (2.4, 28), (1.6, 28.4)], "DarkSteel", (u, 1, 0), 8)
    # the pad on its two hinges
    for s in (-1, 1):
        g.box((100 + s * 42, -63, 18), (14, 9, 14), "Sight", 2)
    g.box((100, -100, 11), (134, 74, 26), "Sight", 1.5)
    secs = []
    for z, e, r in ((24, 0, 7), (30, 1.5, 8), (34, 5, 9), (36, 11, 10)):
        w, h = 54 - e, 31 - e
        secs.append([(100 + x, -101 + y, z) for x, y in [(sx * (w - r) + r * math.cos(a), sy * (h - r) + r * math.sin(a)) for sx, sy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)) for a in [math.radians(a0 + 22.5 * q) for q in range(5)]]])
    g.loft(secs, "Worn", 60)
    for s in (-1, 1):                                              # the drums for the target's size and the angles
        u = 100 + s * 100
        g.lathe([(13, 0), (15, 2), (15, 7), (13, 9)], "Gun", (u - (9 if s < 0 else 0), -88, -8), 24, axis="x", cap=(True, True))
        for k in range(2):
            g.lathe([(15.5, 2.4 + 2.6 * k), (15.5, 3.6 + 2.6 * k)], "KnobBlack", (u - (9 if s < 0 else 0), -88, -8), 24, axis="x", cap=(True, True))
        g.lathe([(9, 0), (10, 2), (10, 6), (8, 8)], "KnobGrey" if s > 0 else "Gun", (u - (8 if s < 0 else 0), -122, -4), 20, axis="x", cap=(True, True))
    flat()
    c = D(3.560, .752, 0)
    g.lathe([(.068, -.07), (.068, .006), (.065, .012), (.058, .012), (.053, .004)], "Gun", c, 48, cap=(False, False)); g.lathe([(.054, .004), (.03, .0085), (.0, .010)], "Void", c, 48)
    hud(g)


def hud(g):
    (xt, yt), (xb, yb), hw = (3.67, .94), (3.52, .69), .115                   # tools/jets/office.py hud()
    at = lambda u, q, f=0.0: D(xb + (xt - xb) * q + f, yb + (yt - yb) * q, u)           # noqa: E731
    m = 10
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .30), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, .30)]
    g.tube([at(u, q) for u, q in rim], .0022, "Gun", 8)
    for s in (-1, 1):                                              # two black arms hold it, out of the block
        sec = lambda q, w, a, b: [at(s * (hw + t), q, f_) for t, f_ in ((-.005, a), (w, a), (w, b), (-.005, b))]          # noqa: E731, B023
        g.loft([sec(.20, .012, -.012, .028), sec(.44, .012, -.011, .026), sec(.70, .011, -.008, .016), sec(.80, .009, -.006, .010), sec(.84, .005, -.004, .005)], "Black", 20)
        for q in (.46, .56, .66):
            g.lathe([(.0042, 0), (.0042, .003), (.003, .0045)], "Gun", at(s * (hw + .003), q, .030 - .018 * (q - .40)), 10, axis="y", cap=(True, True))


def lips():
    """The upper edges of the shelf, as drawing points (x, y, s), port then starboard."""
    def p(u, v, out=.006):
        q = L.SHELF.at(u, v, out); return (L.X0 - q[1], q[2] - L.GROUND, q[0])
    return [p(-300, 76.5), p(-130, -4), p(-96, -5)], [p(96, -5), p(130, -4), p(300, 76.5)]


def deck(g):
    """From the shelf forward to the foot of the windscreen: two turquoise covers and a dark floor between them."""
    for s, e in zip((-1, 1), lips()):
        n = 14
        e = [np.array(q) for q in e]
        t = [0, np.linalg.norm(e[1] - e[0]), np.linalg.norm(e[1] - e[0]) + np.linalg.norm(e[2] - e[1])]
        edge = [np.array([np.interp(t[2] * k / (n - 1), t, [q[a] for q in e]) for a in range(3)]) for k in range(n)]
        row = [[q + (0, -.005, 0) for q in edge], [q + (.012, -.004, 0) for q in edge], [q + (.015, .0005, 0) for q in edge], [q + (.011, .0035, 0) for q in edge], [q + (-.006, .0035, 0) for q in edge]]
        for x, w, lift, cap in ((3.50, .95, .002, .792), (3.40, .84, .0, .775), (3.31, .70, -.004, .738), (3.24, .54, -.008, .700)):
            row.append([np.array((x, min(q[1] + lift, cap), q[2] * w)) for q in edge])
        sheet(g, row, "Lip")
    # between them, behind the sight: lower, black
    sheet(g, [[(x, y, s) for s in (-.125, -.06, 0, .06, .125)] for x, y in ((3.585, .748), (3.50, .750), (3.40, .742), (3.30, .722), (3.20, .690))], "Void")
    for s in (-1, 1):                                              # the covers' inner sides
        sheet(g, [[(x, y0, s * w), (x, y1, s * w)] for x, w, y0, y1 in ((3.584, .096, .73, .7995), (3.50, .091, .73, .794), (3.40, .081, .72, .775), (3.31, .067, .70, .738), (3.24, .052, .68, .700))], "Lip", flip=s < 0)
        # along the walls under the windscreen, down to the cut in the skin
        sheet(g, [[(x, y0, s * a), (x, y1, s * b)] for x, y0, a, y1, b in ((3.62, .60, .319, .682, .3195), (3.54, .60, .314, .680, .306), (3.44, .60, .290, .674, .280), (3.33, .60, .240, .676, .215))], "TealDark", flip=s > 0)
    g.box(D(3.39, .655, 0), (.56, .36, .010), "Void")


def walls(g):
    top, W = L.WY, L.WS
    for s, f, led in ((-1, L.LW, L.LL), (1, L.RW, L.RL)):
        far = lambda x: (L.XA - x) * 1000 if s < 0 else (x - L.XF) * 1000              # noqa: E731, B023
        q = lambda x, v: tuple(f.at(far(x), v, -.0005))                       # noqa: E731, B023
        xs = [3.548, 3.82, 4.07, 4.32, 4.532]
        g.loft([[q(x, 302), q(x, 76), q(x, 0)] for x in xs], "TealSide", 0, (False, False), False, flip=s > 0)
        # the sill: a rounded edge up to the canopy's rail, whose place the fuselage gives
        rail = [(3.548, .322), (3.610, .322), (3.70, .331), (3.915, .342), (4.14, .348), (4.365, .352), (4.532, .353)]
        g.loft([[D(x, top - .004, s * (W - .0003)), D(x, top + .004, s * (W + .001)), D(x, top + .009, s * (W + .004)), D(x, top + .011, s * max(k, W + .006))] for x, k in rail], "Teal", 60, (False, False), False, flip=s > 0)
        # the ledge, its edge and its inner side, the foot well behind it
        e = lambda x, v, lift=-.0005: tuple(led.at(far(x), v, lift))         # noqa: E731, B023
        inner = lambda x, y: (e(x, 96)[0], L.X0 - x, y + L.GROUND)                                                     # noqa: E731, B023
        g.loft([[e(x, -10), e(x, 90), e(x, 94, -.0015), e(x, 96, -.005), inner(x, .20), inner(x, -.08)] for x in (3.620, 3.82, 4.07, 4.32, 4.532)], "TealSide", 30, (False, False), False, flip=s < 0)
        y = e(3.62, 96)[2] - L.GROUND
        si = abs(e(3.62, 96)[0])
        g.loft([[D(x, yy, s * si) for yy in (-.08, .20, y)] + [D(x, y + .03, s * (W - .010))] for x in (3.620, 3.6195)], "Teal", 0, (False, False), False, flip=s < 0)             # its fore end
        g.loft([[D(3.62, yy, s * (W - .006)), D(3.31, yy, s * (W - .006))] for yy in (-.08, .40)], "Well", 0, (False, False), False, flip=s < 0)                                          # foot wells
        g.mx = move(*D(3.42, .065, s * .145)) @ turn((1, 0, 0), 62)               # pedals: a ribbed plate with a strap
        g.box((0, 0, 0), (.115, .180, .012), "DarkSteel", .003)
        for k in range(7):
            g.box((0, -.072 + .024 * k, .0075), (.100, .010, .005), "Brass", .0015)
        g.tube([(-.055, .03, .004), (-.050, .035, .055), (0, .037, .070), (.050, .035, .055), (.055, .03, .004)], .008, "Cloth", 6, flat=.4)
        flat(); g.tube([D(3.41, .065, s * .145), D(3.35, -.02, s * .145)], .012, "DarkSteel", 8)
    g.box(D(3.92, -.082, 0), (.64, 1.24, .010), "Well"); g.box(D(3.312, .17, 0), (.64, .012, .52), "Well")
    g.box(D(3.45, .402, 0), (.62, .28, .010), "Void")              # over the feet: the dark under the instruments
    for s in (-1, 1):                                                 # cockpit floor plates
        g.box(D(3.72, -.074, s * .12), (.14, .44, .006), "DarkSteel", .002)


def behind(g):
    """The wall behind the seat, the pipes along the port sill, the bracket of the threat warner."""
    slab([(4.520, .70), (4.532, .70), (4.532, -.08), (4.520, -.08)], -L.WS, L.WS, "TealDark")
    g.tube([tuple(q) for q in curve([D(4.48, .25, .25), D(4.42, .35, .245), D(4.36, .42, .20), D(4.30, .38, .185), D(4.28, .25, .18)], 5)], .013, "Hose", 10)        # the oxygen mask's hose
    # the steel pipes of the spare wheel brakes, out of their valve
    o = L.LW.at(662, 40, .012); q = np.array((o[0], L.X0 - o[1], o[2] - L.GROUND))
    for k in (0, 1):
        y = .645 - .016 * k
        g.tube([tuple(c) for c in curve([D(L.XA - .658 - .0, y, -.309), D(L.XA - .690, y, -.303), D(L.XA - .735, y - .004, -.304), D(L.XA - .80, y - .010, -.308), D(L.XA - .885, y - .012, -.314)], 4)], .0034, "DarkSteel", 8)
    for x in (.735, .83):
        g.box(D(L.XA - x, .632, -.311), (.016, .012, .034), "TealDark", .002)
    # bracket: a plate behind the warner, down to the sill
    g.mx = on_face(L.BOW)
    g.prism([(-3, -56), (53, -56), (53, 3), (-3, 3)], -4, -.6, "Teal", bevel=1); g.prism([(-26, -92), (-10, -92), (34, -54), (34, -48), (-2, -48)], -5.5, -2.5, "TealDark", bevel=.6)
    g.lathe([(22, -30), (22, -2)], "Gun", (25, -26, 0), 24, cap=(True, False))
    flat()


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(R.pictures)
    g = kit.geo(); g.coarse = .6; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, sight, deck, walls, behind, lambda g: M.stick(g, 3.855, -.076, .450), lambda g: M.seat(g, (4.020, .115), 4.365, .915), lambda g: M.dress(g, L.PANELS)):
        flat(); k = g.tris
        part(g); print("  part", g.tris - k)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/mig23", f"{ROOT}/data/cockpits/full/mig23.json", cell=.16)


if __name__ == "__main__":
    main()

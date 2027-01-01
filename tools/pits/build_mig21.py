"""Build the MiG-21SM's full cockpit from mig21_layout.py.

    python build_mig21.py              (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/mig21.glb, models/pits/mig21.png and data/cockpits/full/mig21.json. It takes the place of the node
MiG21_Pit of models/mig21.glb (the plain cockpit that everyone but the player keeps), so walls, glare shield, seat, stick
and throttle are here too; the canopy and the sight's glass stay that model's. What the MiG-23 can use is in mig_parts.py.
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
import mig21_layout as L
import mig_parts as M
import soviet_parts as R
from geo import move, turn
from jet_parts import curve, flat, slab, soft
from kit import MATS, SHELL
from mig21_layout import D
from soviet_parts import on_face

np = kit.np
kit.start(L.LIGHTS, 4096)
art.RES = 3.4
kit.SOFTEN = .3
P.use(D); M.use(D)
R.use(types.SimpleNamespace(PANELS=L.PANELS, K=1.0))
MATS["PitBlue"] = MATS["Teal"]; MATS["PitDark"] = MATS["TealDark"]        # the shared Soviet parts in this cockpit's paint
MATS["Lip"] = ("body", (40, 86, 92), .7, 0, SHELL)
MATS["Well"] = ("body", (26, 46, 48), .8, 0, SHELL)


def back(g, f, pts, mat="Teal", deep=14, top=-1.0):
    g.mx = on_face(f); g.prism([(u, -v) for u, v in pts][::-1], -deep, top, mat, bevel=1); flat()


def sheet(g, rows, mat, flip=False, smooth=35):
    """A skin through rows of drawing points (x, y, s)."""
    g.loft([[D(*p) for p in r] for r in rows], mat, smooth, (False, False), False, flip=flip)


def main_panel(g):
    k, c, K4 = L.K, L.CX, .40
    f = lambda q: [((x - c) * k, (y - 970) * k) for x, y in q]                   # noqa: E731
    s = lambda q: [((x - c) * K4, (y - 610) * K4) for x, y in q]                 # noqa: E731
    back(g, L.MAIN, f([(176, 966), (1544, 966), (1408, 1598), (317, 1598)]), "Teal", 10, .5)
    back(g, L.MAIN, f([(170, 966), (1550, 966), (1550, 1640), (170, 1640)]), "TealDark", 16, -12)      # closes the corners to the walls
    back(g, L.SHELF, s([(152, 980), (152, 790), (545, 604), (600, 602), (600, 980)]), "Teal", 12, .5)
    back(g, L.SHELF, s([(1060, 980), (1060, 602), (1295, 614), (1566, 752), (1566, 980)]), "Teal", 12, .5)
    back(g, L.SHELF, s([(590, 640), (1070, 640), (1070, 985), (590, 985)]), "TealDark", 20, -8)
    # the shelf stands a little out of the main panel: its lower edge
    g.mx = on_face(L.SHELF); g.box(((-280 + 278) / 2, -147.5, -3), (560, 3, 20), "Teal", 1)
    # the pedestal
    back(g, L.PED, [(-66, -6), (66, -6), (66, 250), (-66, 250)], "Teal", 130, 0)
    g.mx = on_face(L.MAIN)                                        # cables behind the radar's filters, as in the real one
    for x, n in ((790, 3), (830, 4)):
        u, v = (x - c) * k + 30, -(1040 - 970) * k
        g.lathe([(9, -26), (9, -4), (10, -4), (10, 6), (8.5, 9), (8.5, 20)], "TealCap", (u + 2, v, 16), 14, axis="y", cap=(True, True))
    flat()


def sight(g):
    """The sight: a black block on two arms, a drum at either side, the big lens under the glass, the frame that carries the glass."""
    g.mx = on_face(L.ASP)
    g.box((92, -84, -26), (122, 100, 60), "Black", 4); g.box((92, -16, -32), (112, 26, 50), "Black", 3)
    for s in (-1, 1):                                              # the drums for the target's size and the angles
        g.lathe([(14, 0), (16, 2), (16, 12), (14, 14)], "Gun", (92 + s * 64 - (14 if s < 0 else 0), -70, -20), 24, axis="x", cap=(True, True))
        for k in range(3):
            g.lathe([(16.4, 3 + 3.4 * k), (16.4, 4.6 + 3.4 * k)], "KnobBlack", (92 + s * 64 - (14 if s < 0 else 0), -70, -20), 24, axis="x", cap=(True, True))
    g.box((170, -70, -26), (16, 70, 40), "Black", 3)
    g.tube([(40, -141, 4), (40, -146, 16), (60, -149, 20), (124, -149, 20), (144, -146, 16), (144, -141, 4)], 5, "Rubber", 8)       # a pad along its lower edge
    flat()
    c = D(2.648, .806, 0)
    g.lathe([(.060, -.07), (.060, .004), (.057, .010), (.050, .010), (.046, .002)], "Gun", c, 44, cap=(False, False)); g.lathe([(.047, .003), (.0, .007)], "Void", c, 44)
    hud(g)


def hud(g):
    (xt, yt), (xb, yb), hw = (2.75, .99), (2.60, .74), .115                   # tools/jets/office.py hud()
    at = lambda u, q, f=0.0: D(xb + (xt - xb) * q + f, yb + (yt - yb) * q, u)           # noqa: E731
    m = 10
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .30), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, .30)]
    g.tube([at(u, q) for u, q in rim], .0022, "Gun", 8)
    for s in (-1, 1):                                              # two slim black clips hold it, out of the block
        sec = lambda q, w, a, b: [at(s * (hw + t), q, f_) for t, f_ in ((-.004, a), (w, a), (w, b), (-.004, b))]          # noqa: E731, B023
        g.loft([sec(.20, .010, -.012, .026), sec(.42, .010, -.010, .022), sec(.60, .008, -.007, .012), sec(.66, .005, -.004, .005)], "Black", 20)
        g.tube([at(s * (hw + .004), .44, .010), D(2.690, .838, s * .100)], .0055, "Gun", 8)
        g.tube([D(2.636, .905, s * .128), D(2.640, .860, s * .124)], .004, "Gun", 8)                                       # carries the red lamp


def lips():
    """The upper edges of the shelf, as drawing points (x, y, s), port then starboard."""
    def p(px, py, out=.006):
        q = L.SHELF.at((px - L.CX) * .40, (py - 610) * .40, out); return (L.X0 - q[1], q[2] - L.GROUND, q[0])
    return [p(146, 800), p(545, 603), p(604, 601)], [p(1056, 601), p(1297, 612), p(1572, 752)]


def deck(g):
    """From the shelf forward to the foot of the windscreen: two turquoise covers and a dark floor between them."""
    for s, e in zip((-1, 1), lips()):
        n = 14
        e = [np.array(q) for q in e]
        t = [0, np.linalg.norm(e[1] - e[0]), np.linalg.norm(e[1] - e[0]) + np.linalg.norm(e[2] - e[1])]
        edge = [np.array([np.interp(t[2] * k / (n - 1), t, [q[a] for q in e]) for a in range(3)]) for k in range(n)]
        row = [[q + (0, -.005, 0) for q in edge], [q + (.012, -.004, 0) for q in edge], [q + (.015, .0005, 0) for q in edge], [q + (.011, .0035, 0) for q in edge], edge]
        row[-1] = [q + (-.006, .0035, 0) for q in edge]
        for x, w, lift in ((2.56, .935, .004), (2.46, .84, .006), (2.38, .72, .004), (2.33, .60, 0)):
            row.append([np.array((x, min(q[1] + lift, .846), q[2] * w)) for q in edge])
        sheet(g, row, "Lip")
    # between them, behind the sight: lower, black
    sheet(g, [[(x, y, s) for s in (-.125, -.06, 0, .06, .125)] for x, y in ((2.665, .800), (2.56, .806), (2.46, .822), (2.36, .838), (2.30, .842))], "Void")
    for s in (-1, 1):                                              # the covers' inner sides
        sheet(g, [[(x, y0, s * w), (x, y1, s * w)] for x, w, y0, y1 in ((2.664, .104, .79, .8485), (2.56, .099, .79, .848), (2.46, .090, .79, .848), (2.33, .066, .79, .846))], "Lip", flip=s < 0)
        # along the walls under the windscreen, down to the cut in the skin
        sheet(g, [[(x, y0, s * a), (x, y1, s * b)] for x, y0, a, y1, b in ((2.70, .70, .2985, .775, .2990), (2.62, .70, .292, .772, .285), (2.52, .70, .270, .78, .262), (2.40, .70, .225, .79, .212))], "TealDark", flip=s > 0)
    g.box(D(2.47, .735, 0), (.52, .36, .010), "Void")


def walls(g):
    top, low = L.WY, L.LY
    for s, f, led in ((-1, L.LW, L.LL), (1, L.RW, L.RL)):
        w = lambda x, v, lift=0.0: f.at((3.60 - x) * 1000 if s < 0 else (x - 2.72) * 1000, v, lift)                  # noqa: E731, B023
        q = lambda x, v: tuple(w(x, v, -.0005))                       # noqa: E731, B023
        xs = [2.690, 2.9, 3.15, 3.4, 3.612]
        g.loft([[q(x, 330), q(x, 78), q(x, 0), ] for x in xs], "TealSide", 0, (False, False), False, flip=s > 0)
        # the sill: a rounded edge up to the canopy's rail, whose place the fuselage gives
        rail = [(2.690, .290), (2.8, .300), (3.0, .308), (3.2, .312), (3.4, .316), (3.612, .318)]
        g.loft([[D(x, top - .004, s * .2992), D(x, top + .004, s * (.3005)), D(x, top + .009, s * .3035), D(x, top + .012, s * k)] for x, k in rail], "Teal", 60, (False, False), False, flip=s > 0)
        # the ledge, its edge and its inner side with a row of rivets, the foot well behind it
        e = lambda x, v, lift=-.0005: tuple(led.at((3.60 - x) * 1000 if s < 0 else (x - 2.72) * 1000, v, lift))         # noqa: E731, B023
        inner = lambda x, y: (e(x, 90)[0], 6.4 - x, y + L.GROUND)                                                     # noqa: E731, B023
        g.loft([[e(x, -10), e(x, 84), e(x, 88, -.0015), e(x, 90, -.005), inner(x, .27), inner(x, -.03)] for x in (2.700, 2.9, 3.15, 3.4, 3.612)], "TealSide", 30, (False, False), False, flip=s < 0)
        y = e(2.7, 90)[2] - L.GROUND
        si = abs(e(2.7, 90)[0])
        g.loft([[D(x, yy, s * si) for yy in (-.03, .27, y)] + [D(x, y + .03, s * .29)] for x in (2.700, 2.6995)], "Teal", 0, (False, False), False, flip=s < 0)             # its fore end
        g.loft([[D(2.70, yy, s * .292), D(2.40, yy, s * .292)] for yy in (-.03, .46)], "Well", 0, (False, False), False, flip=s < 0)                                          # foot wells
        g.mx = move(*D(2.50, .115, s * .135)) @ turn((1, 0, 0), 62)               # pedals: a ribbed plate with a strap
        g.box((0, 0, 0), (.115, .180, .012), "DarkSteel", .003)
        for k in range(7):
            g.box((0, -.072 + .024 * k, .0075), (.100, .010, .005), "Brass", .0015)
        g.tube([(-.055, .03, .004), (-.050, .035, .055), (0, .037, .070), (.050, .035, .055), (.055, .03, .004)], .008, "Cloth", 6, flat=.4)
        flat(); g.tube([D(2.49, .115, s * .135), D(2.43, .03, s * .135)], .012, "DarkSteel", 8)
    g.box(D(3.0, -.032, 0), (.60, 1.24, .010), "Well"); g.box(D(2.392, .22, 0), (.60, .012, .52), "Well")
    g.box(D(2.53, .452, 0), (.58, .28, .010), "Void")              # over the feet: the dark under the instruments
    # cockpit floor plates
    for s in (-1, 1):
        g.box(D(2.80, -.024, s * .12), (.14, .44, .006), "DarkSteel", .002)


def behind(g):
    """The wall behind the seat, a stay along the port sill."""
    slab([(3.600, .79), (3.612, .79), (3.612, -.03), (3.600, -.03)], -.30, .30, "TealDark")
    g.tube([D(x, y, -s) for x, y, s in ((3.58, .742, .286), (3.30, .752, .286), (3.10, .757, .287), (3.02, .757, .296))], .0050, "Gun", 8)
    for x in (3.52, 3.20):
        g.box(D(x, .747, -.292), (.014, .018, .020), "TealDark", .003)
    g.tube([tuple(q) for q in curve([D(3.56, .30, .24), D(3.50, .40, .235), D(3.44, .47, .19), D(3.38, .43, .175), D(3.36, .30, .17)], 5)], .013, "Hose", 10)        # the oxygen mask's hose


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(R.pictures)
    g = kit.geo(); g.coarse = .6; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, sight, deck, walls, behind, lambda g: M.scope_hood(g, L.SCOPE, 60, 60, 52), lambda g: M.stick(g, 2.935, -.026, .500), lambda g: M.seat(g, (3.10, .165), 3.445, .965), lambda g: M.dress(g, L.PANELS)):
        flat(); k = g.tris
        part(g); print("  part", g.tris - k)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/mig21", f"{ROOT}/data/cockpits/full/mig21.json", cell=.16)


if __name__ == "__main__":
    main()

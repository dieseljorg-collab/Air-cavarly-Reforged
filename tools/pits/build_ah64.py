"""Build the AH-64A's full rear cockpit from ah64_layout.py.

    python build_ah64.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/ah64.glb, models/pits/ah64.png and data/cockpits/full/ah64.json. It stands in the
place of the nodes AH64_PitPanel and AH64_PitScreensR of models/ah64.glb (the pilot's plain panel,
pedestal and side consoles, which everyone but the player keeps) and of the pilot's collective.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import ah64_layout as L
import art
import kit
import levers  # noqa: F401  (the twist grip's look)
from geo import move, turn
from kit import LOOKS, MATS, SHELL, frame, picture, record

kit.start(L.LIGHTS, 2048)
art.RES = 2.9
kit.SOFTEN = .5
MATS["Pit"] = ("body", (104, 105, 107), .72, 0, SHELL)
MATS["PitDark"] = ("body", (84, 85, 87), .65, 0, SHELL)
MATS["Hood"] = ("body", (78, 78, 80), .92, 0, SHELL)
MATS["Steel"] = ("body", (196, 193, 184), .38, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (60, 60, 62), .42, 0, 0)
MATS["KnobGrey"] = ("body", (168, 170, 168), .45, .1, 0)
MATS["Black"] = ("body", (74, 74, 76), .55, 0, SHELL)
MATS["Bezel"] = ("body", (40, 40, 42), .4, 0, 0)
MATS["Cover"] = ("body", (170, 40, 28), .35, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(400)); picture("band", art.compass_band())
    for k, w in (("fh1", "ENG 1"), ("fh2", "ENG 2"), ("fha", "APU")):
        picture(k, art.legend(42, 13, f"{w}\nFIRE PULL", 4.6, (206, 200, 178), (22, 22, 22)))
    picture("pbrake", art.legend(14, 50, "P\nA\nR\nK\n \nB\nR\nA\nK\nE", 3.8, (30, 30, 31), (226, 226, 214)))


# --- parts of its own ---------------------------------------------------------------------------------------------
def power(g, p, i, m):
    """A power lever: an arm out of its slot with half of a wide grip, so that one hand takes both."""
    s = i["side"]
    g.box((0, -1, .3), (6, 128, .6), "Void")
    g.item = record(i, p, m, (0, 0, -90), 20, deg=list(i["swing"]), ax="x", grab=[s * 8, 0, 34])
    g.box((s * 1.5, 0, -14), (4, 13, 78), "DarkSteel", 1)
    a = [(s * x, y) for x, y in ((-7, -11), (12, -11), (17, -6), (19, 4), (15, 11), (-7, 11))]
    g.prism(a if s > 0 else a[::-1], 22, 44, "KnobBlack", bevel=3)
    for k in range(4):
        g.box((s * 5, -8 + k * 5.4, 44.2), (17, 1.6, 1.4), "KnobBlack")


def fhandle(g, p, i, m):
    """A fire handle: a lit bar between two round ends that comes straight out."""
    g.box((0, 0, .4), (46, 15, .8), "Void")
    g.item = record(i, p, m, (0, 0, 0), 15, slide_out=i["travel"], grab=[0, 0, 12])
    g.box((0, 0, 7), (43, 14, 11), "Ivory", 2); g.quad((0, 0, 12.6), 41, 12.6, "Picture", kit.UV[i["face"]])
    for q in (-1, 1):
        g.lathe([(6.5, q * 22 - 3), (7.8, q * 22 - 2), (7.8, q * 22 + 2), (6.5, q * 22 + 3)], "Black", (0, 0, 7), seg=14, axis="x", cap=(True, True)); g.box((q * 15, 0, -7), (4, 8, 16), "DarkSteel")
    g.mats["FireLit"] = ("body", (255, 26, 12), .3, 0, kit.LAMP)
    for q in (-1, 1):
        g.box((0, q * 7.1, 9), (40, .8, 5), "FireLit")


def tbar(g, p, i, m):
    """A handle that turns a quarter before it can be pushed."""
    g.lathe([(13, 0), (13, 3), (11, 4)], "DarkSteel", seg=18)
    g.item = record(i, p, m, (0, 0, 0), 20, deg=list(i["swing"]), ax="z", grab=[0, 0, 24])
    g.lathe([(5, 2), (5, 20)], "Steel", seg=10)
    g.loft([[(x * a, y * a, z) for x, y in ((-6, -14), (6, -14), (7, 0), (6, 14), (-6, 14), (-7, 0))] for z, a in ((18, .85), (20, 1), (29, 1), (31, .85))], "Yellow", 35)


def crank(g, p, i, m):
    """The bent lever at the foot of the pedestal that frees the pedals."""
    g.lathe([(13, 0), (13, 5), (10, 8)], "DarkSteel", seg=18)
    g.item = record(i, p, m, (0, 0, 0), 22, deg=list(i["swing"]), ax="z", grab=[0, 26, 14])
    g.lathe([(9, 6), (9, 12), (6, 14)], "Steel", seg=16); g.tube([(0, 0, 11), (-4, 14, 14), (2, 30, 18)], [4.5, 4, 5], "Steel", 8); g.lathe([(3, 0), (6, 3), (6, 9), (3, 12)], "KnobBlack", (2, 30, 14), seg=14, cap=(True, True))


def oval(g, p, i, m):
    """The parking brake: an upright oval plate on two rods."""
    ring = lambda a: [(12 * a * math.sin(k * math.tau / 24) * (1 if True else 0), (30 * a - 0) * math.cos(k * math.tau / 24), 0) for k in range(24)]      # noqa: E731
    g.item = record(i, p, m, (0, 0, 0), 24, slide_out=i["travel"], grab=[0, 0, 12])
    g.loft([[(x, y, z) for x, y, _ in ring(a)] for z, a in ((3, .92), (5, 1), (12, 1), (14, .9))], "KnobBlack", 40)
    g.quad((0, 0, 14.1), 12, 43, "Picture", kit.UV[i["face"]])
    for q in (-1, 1):
        g.tube([(0, q * 16, 4), (0, q * 16, -34)], 2.6, "Steel", 8)


LOOKS.update(power=power, tbar=tbar, fhandle=fhandle, crank=crank, oval=oval)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def panel_space(lift=0.0):
    return move(*L.on_panel(0, 0, lift)) @ turn((1, 0, 0), L.TILT) @ kit.np.diag([.001, .001, .001, 1])


# the panel's outline under its shade, left end to right end (millimetres, v up): figure 2-9
RIM = [(-496, -40), (-492, 14), (-474, 26), (-336, 28), (-306, 42), (-282, 74), (-264, 118), (-240, 152), (-208, 170), (-176, 176), (-98, 178), (-90, 222), (90, 222), (98, 178), (160, 176), (196, 166), (226, 142), (250, 108), (272, 66), (296, 40), (322, 30), (470, 28), (492, 16), (498, -40)]


def bolt(at, r=4.0):
    g.lathe([(r, 0), (r, 1.2), (r * .7, 2.2)], "DarkSteel", at, 8)


def main_panel(g):
    g.mx = panel_space()
    g.prism([(-500, -168)] + RIM + [(498, -168)], -14, 0, "Pit", bevel=1)
    for q in ((-484, 4), (-420, 18), (-300, 26), (-262, 84), (-222, 148), (-486, -100), (-486, -160), (-60, -160), (96, -160), (200, -160), (270, -20), (270, 30), (230, 126), (476, 18), (486, -60), (320, 18), (440, 18), (-110, 160)):
        bolt((q[0], q[1], 0), 3.4)
    for v in (185, 163):                                        # the shade over the VDU, where the night filter is kept
        g.box((1, v - 6, 12 if v > 170 else 18), (120 if v > 170 else 110, 6, 24 if v > 170 else 8), "Black", 2)


def hood(g):
    """The shade that follows the panel's shoulders, padded along its rear edge."""
    g.mx = panel_space()
    n = len(RIM); out = []
    for k in range(n):                                          # the same line, 12 mm further out
        a, b = RIM[max(0, k - 1)], RIM[min(n - 1, k + 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        out.append((RIM[k][0] - (b[1] - a[1]) / d * 12, RIM[k][1] + (b[0] - a[0]) / d * 12))
    deep = [80 if abs(q[0]) < 260 else 80 - (abs(q[0]) - 260) * .28 for q in RIM]
    g.loft([[(*RIM[k], -78) for k in range(n)] + [(*q, -78) for q in reversed(out)], [(*RIM[k], deep[k]) for k in range(n)] + [(*q, deep[n - 1 - k]) for k, q in enumerate(reversed(out))]], "Hood", 30, (False, False))
    g.tube([((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, d) for a, b, d in zip(RIM, out, deep)], 9, "Hood", 8)
    g.box((0, 192, 34), (184, 6, 40), "Black", 1)                  # the shelf the warning lights stand on
    g.box((-120, 226, 8), (34, 96, 14), "Black", 3)                 # the compass's foot


def boresight(g):
    """On the shade: the little reticle the pilot lines his helmet up with."""
    g.mx = panel_space()
    g.box((-34, 240, 20), (22, 20, 46), "Black", 3)
    g.lathe([(8, 0), (8, 14), (6, 16), (5.4, 10)], "Black", (-34, 250, 42), 16, cap=(True, False)); g.disc((-34, 250, 51), 5.4, "KnobBlack")


def pedestal(g):
    g.mx = panel_space()
    g.prism([(-68, -168), (68, -168), (68, -452), (-68, -452)], -92, 0, "Pit", bevel=2)
    for v in (-180, -218, -228, -286, -296, -380, -390, -444):
        for u in (-63, 63):
            bolt((u, v, 6), 2.6)
    g.box((103, -200, -8), (42, 84, 28), "Pit", 3)                 # the parking brake's bracket
    c = (-96, -204)                                               # conditioned air outlet
    g.box((*c, -8), (52, 56, 28), "Pit", 4)
    g.lathe([(22, 4), (22, 11), (20, 14), (15, 14), (13.5, 5)], "Black", (*c, 0), 22, cap=(True, False))
    g.lathe([(14, 5), (13, 10), (8, 12), (.5, 11)], "PitDark", (*c, 0), 20, smooth=50, cap=(False, False)); g.box((*c, 13), (16, 2, 4), "KnobBlack", .6)


def side_wall(pts, x, flip):
    """A flat wall across x with this outline (y, z)."""
    f = tuple(range(len(pts)))
    g.add([(x, *q) for q in pts], [f if not flip else tuple(reversed(f))], "Pit", 0)


def top(a, b, x0, x1, mat="PitDark"):
    g.add([(x0, *a), (x1, *a), (x1, *b), (x0, *b)], [(3, 2, 1, 0)], mat, 0)


def left_console(g):
    """The console beside the seat, the inner one that carries the ASE panel, and the case behind it."""
    g.mx = kit.np.eye(4)
    k = lambda v, d=0.0: L.on_left(0, v, d)[1:]      # noqa: E731
    x0, x1, xi, xo = -.507, L.CX + L.CW / 1000 + .003, L.CX + L.IU / 1000 - .004, L.CX + (L.IU + L.IW) / 1000 + .003
    fl = 1.405; a, b = k(-90), k(852)
    top(a, b, x0, x1); side_wall([(a[0], fl), a, b, (b[0], fl)], x1, False)
    g.add([(x0, b[0], fl), (x1, b[0], fl), (x1, *b), (x0, *b)], [(3, 2, 1, 0)], "Pit", 0)
    g.tube([(x1, *a), (x1, *b)], .004, "PitDark", 6)
    # the inner box: square in front, its rear cut away from the collective
    e, f, h = k(-6, .010), k(172, .010), k(264, .010)
    g.add([(x1, *e), (xo, *e), (xo, *f), (x1, *h)], [(0, 3, 2, 1)], "PitDark", 0)
    side_wall([(e[0], fl), e, f, (f[0], fl)], xo, False)
    g.add([(xo, f[0], fl), (x1, h[0], fl), (x1, *h), (xo, *f)], [(3, 2, 1, 0)], "Pit", 0)
    g.add([(x1, e[0], fl), (xo, e[0], fl), (xo, *e), (x1, *e)], [(0, 1, 2, 3)], "Pit", 0)
    g.tube([(xo, *e), (xo, *f), (x1, *h)], .004, "PitDark", 6)
    # the little bracket with the stabilator switch
    q = next(p for p in L.PANELS if p["id"] == "stabman"); g.mx = frame(q)
    g.box((13, -37, -60), (28, 76, 104), "Pit", 3)


def right_console(g):
    """The caution panel's box under the end of the instrument panel, and the long console behind it."""
    g.mx = panel_space()
    u, v = L.CAP; w, h = L.CPW, L.CPH
    g.prism([(u - 5, -v + 5), (u + w + 5, -v + 5), (u + w + 5, -v - h - 5), (u - 5, -v - h - 5)], -70, 28, "Pit", bevel=2)
    g.mx = kit.np.eye(4)
    r = lambda q: (L.R0[1] + (L.R1[1] - L.R0[1]) * q / L._rrun, L.R0[2] + (L.R1[2] - L.R0[2]) * q / L._rrun)      # noqa: E731
    x0, x1, fl = L.RX - .004, .562, 1.53; a, b = r(-190), r(780)
    top(a, b, x0, x1); side_wall([(a[0], fl), a, b, (b[0], fl)], x0, True); g.tube([(x0, *a), (x0, *b)], .004, "PitDark", 6)
    g.add([(x0, b[0], fl), (x1, b[0], fl), (x1, *b), (x0, *b)], [(3, 2, 1, 0)], "Pit", 0)
    q = [p for p in L.PANELS if p["light"] in ("RCSL", "LCSL") and p["thick"] in (5.0, 12.0)]
    for p in q:                                                # fasteners at the corners of every box
        g.mx = frame(p)
        for u in (4, p["w"] - 4):
            for v in (4, p["h"] - 4):
                if p["shape"] and u > 4 and v > 4:
                    continue
                g.lathe([(2.8, 0), (2.8, 1.4), (2.0, 2.0)], "DarkSteel", (u, -v, 0), 8)


def breakers(g):
    """The box of circuit breakers that hangs from the canopy rail."""
    for p in L.PANELS:
        if p["id"].startswith("cb_"):
            g.mx = frame(p); g.box((p["w"] / 2, -p["h"] / 2, -13), (p["w"] + 4, p["h"] + 5, 19), "Pit", 2)
            for u in (5, p["w"] - 5):
                for v in (5, p["h"] - 5):
                    g.lathe([(2.8, 0), (2.8, 1.4), (2.0, 2.0)], "DarkSteel", (u, -v, 0), 8)


def collective(g):
    """The lever itself; the switch box comes with its panel."""
    n = L.LEVER.carrier()
    g.mx, g.item, g.home = kit.np.eye(4), 0, n
    p = lambda a: L.LEVER.on(0, a, 0)      # noqa: E731
    g.tube([L.LEVER.pivot, p(-.09), p(.19)], .0125, "DarkSteel", 12)
    g.lathe([(.022, -.030), (.028, -.026), (.028, .026), (.022, .030)], "PitDark", L.LEVER.pivot, 16, axis="x")
    q = next(x for x in L.PANELS if x["id"] == "coll")
    g.mx = frame(q)
    g.prism([(a, -b) for a, b in q["shape"]][::-1], -30, -4, "PitDark", bevel=2)
    x, z, h = L.HW / 2, -34, L.HH                                 # the grip under the hand: ribbed rubber
    r = lambda y, q0: [(x + q0 * math.sin(k * math.tau / 20), y, z + q0 * math.cos(k * math.tau / 20)) for k in range(20)]      # noqa: E731
    rows = [r(-h - 146, 14), r(-h - 144, 18)]
    for k in range(9):
        y = -h - 142 + k * 13
        rows += [r(y, 18.5), r(y + 9, 18.5), r(y + 10, 17), r(y + 12, 17)]
    g.loft(rows + [r(-h - 4, 17), r(-h + 8, 17)], "KnobBlack", 30)
    g.mx, g.home = kit.np.eye(4), 0


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .62
    collective(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, hood, boresight, pedestal, left_console, right_console, breakers):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/ah64", f"{ROOT}/data/cockpits/full/ah64.json", cell=.16)


if __name__ == "__main__":
    main()

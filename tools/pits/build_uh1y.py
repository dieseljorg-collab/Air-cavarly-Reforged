"""Build the UH-1Y's full cockpit from uh1y_layout.py.

    python build_uh1y.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/uh1y.glb, models/pits/uh1y.png and data/cockpits/full/uh1y.json. It stands in the
place of the node UH1Y_PitPanel of models/uh1y.glb (panel, console and overhead of the plain cockpit
that everyone but the player keeps) and of its starboard collective.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import kit
import uh1y_layout as L
from geo import move, turn
from kit import LOOKS, MATS, SHELL, frame, picture, record

kit.start(L.LIGHTS, 3072)
art.RES = 2.8
kit.SOFTEN = .5
MATS["Pit"] = ("body", (98, 99, 101), .72, 0, SHELL)
MATS["PitDark"] = ("body", (80, 81, 83), .6, 0, SHELL)
MATS["Hood"] = ("body", (80, 80, 82), .92, 0, SHELL)
MATS["Steel"] = ("body", (196, 193, 184), .38, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (68, 68, 70), .42, 0, 0)
MATS["KnobGrey"] = ("body", (112, 115, 118), .5, 0, 0)
MATS["Black"] = ("body", (62, 62, 64), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)
MATS["Vent"] = ("body", (58, 58, 60), .35, 0, SHELL)


# --- parts of its own ---------------------------------------------------------------------------------------------
def paddle(g, p, i, m):
    for s in (-1, 1):
        g.box((s * 11, 0, 8), (2.4, 44, 16), i["col"] if i["col"] in ("Yellow", "Red") else "DarkSteel", .8)
    g.box((0, 0, .6), (20, 42, 1.2), "Black")
    g.item = record(i, p, m, (0, 0, 3), 24, deg=list(i["swing"]), ax="x", grab=[0, 0, 16])
    g.loft([[(x * a, y * b, z) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for z, a, b in ((1, 4, 4), (12, 5, 5.5), (26, 8, 7.5), (30, 7.4, 6.8))], i["col"], 30)
    g.box((0, 0, 30.2), (11, 1.2, .5), "White")


def cartridge(g, p, i, m):
    """The data cartridge: a grey box that slides into its slot, out a little when it is pulled."""
    g.box((0, 0, .8), (88, 52, 1.6), "Black")
    for s in (-1, 1):
        g.box((0, s * 28, 5), (94, 4, 10), "PitDark", 1)
    g.item = record(i, p, m, (0, 0, 0), 34, slide_out=i["travel"], grab=[0, 0, 24])
    g.box((0, 0, 14), (82, 46, 24), "KnobGrey", 2)
    g.box((0, 0, 28), (36, 12, 6), "Black", 2)


LOOKS.update(paddle=paddle, cartridge=cartridge)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def panel_space(lift=0.0):
    return move(*L.on_panel(0, 0, lift)) @ turn((1, 0, 0), L.TILT) @ kit.np.diag([.001, .001, .001, 1])


def main_panel(g):
    """The plate behind the displays, low in the middle where it runs down to the console."""
    g.mx = panel_space()
    out = [(-700, -64), (-690, -166), (-176, -166), (-170, -158), (170, -158), (176, -166), (690, -166), (700, -64), (700, 246), (-700, 246)]
    g.prism(out, -90, 0, "Pit", bevel=3)
    for u, v in ((-196, 170), (196, 170), (-436, 176), (436, 176), (-196, -60), (196, -60), (-685, 176), (685, 176), (-685, -150), (685, -150), (-436, -156), (436, -156)):
        g.lathe([(4.6, 0), (4.6, 1.4), (3.2, 2.6)], "DarkSteel", (u, v, 0), 10)
    for s in (-1, 1):                                        # round air outlets in their housings at both ends
        c = (s * 742, 80, -10)
        g.lathe([(52, -70), (52, 6), (47, 14), (40, 14), (38, 4)], "Pit", c, 24, cap=(True, False))
        g.lathe([(39, -10), (39, 2), (33, 14), (24, 22), (22, 20), (20, 4), (.5, 4)], "Vent", c, 24, smooth=50, cap=(False, False))
        g.box((c[0], c[1], c[2] + 13), (42, 3, 8), "KnobBlack", 1); g.box((c[0], c[1], c[2] + 13), (3, 42, 8), "KnobBlack", 1)


def dead_keys(g):
    """Bezel keys the game has no use for: part of the display, they do not move."""
    for p in L.PANELS:
        for u, v in p.get("dead", ()):
            g.mx = frame(p) @ move(u, -v, 0)
            w, h = (10, 15) if p["w"] > 200 else (7, 10)
            g.box((0, 0, 1.6), (w + 2.6, h + 2.6, 3.2), "Bezel", .6); g.box((0, 0, 3.2), (w, h, 2.4), "KnobBlack", .6)
        if p["id"] in ("m1", "m2", "m3", "m4"):              # rocker knobs in its lower corners
            for s in (-1, 1):
                g.mx = frame(p) @ move(p["w"] / 2 + s * 114, -p["h"] + 9, 0)
                g.lathe([(5, 0), (5, 8), (4, 9.5)], "DarkSteel", seg=12)


def hood(g):
    """The black shade over the panel: flat top, stepped down at both ends and raised round the centre post."""
    g.mx = kit.np.eye(4)
    top = [(-.80, 1.628), (-.795, 1.655), (-.70, 1.660), (-.685, 1.690), (-.16, 1.690), (-.11, 1.712), (.11, 1.712), (.16, 1.690), (.685, 1.690), (.70, 1.660), (.795, 1.655), (.80, 1.628)]
    low = [(-.775, 1.622), (-.77, 1.632), (-.695, 1.634), (-.665, 1.637), (-.16, 1.637), (-.11, 1.637), (.11, 1.637), (.16, 1.637), (.665, 1.637), (.695, 1.634), (.77, 1.632), (.775, 1.622)]
    front, back = 1.02, 1.286
    n = len(top)
    A = [L.D(front, y - .01, s) for s, y in top]; B = [L.D(back - .014, y, s) for s, y in top]; C = [L.D(back, y - .012, s) for s, y in top]
    E = [L.D(back, y, s) for s, y in low]; F = [L.D(1.10, y, s) for s, y in low]
    rows = [A, B, C, E, F]
    vs = [v for r in rows for v in r]
    fs = [(r * n + k, r * n + k + 1, (r + 1) * n + k + 1, (r + 1) * n + k) for r in range(4) for k in range(n - 1)]
    g.add(vs, [tuple(reversed(f)) for f in fs], "Hood", 30)
    for e, flip in ((0, False), (n - 1, True)):               # its two ends
        f = tuple(r * n + e for r in range(5)); g.add(vs, [f if not flip else tuple(reversed(f))], "Hood", 0)


def console(g):
    g.mx = kit.np.eye(4)
    w = L.SW / 2000
    S0, S1, C0, C1 = L.S0, L.S1, L.C0, L.C1
    z0 = L.D(1.6, .935)[2]
    side = [S0, S1, C0, C1, (0, C1[1], z0), (0, S0[1], z0)]
    for a, b in zip(side[:4], side[1:5]):
        up = [(-w, *a[1:]), (w, *a[1:]), (w, *b[1:]), (-w, *b[1:])]
        g.add(up, [(3, 2, 1, 0)], "PitDark", 0)
    for s in (-1, 1):
        f = [(s * w, y, z) for _, y, z in side]
        g.add(f, [tuple(range(6)) if s < 0 else tuple(reversed(range(6)))], "Pit", 0)
        g.tube([(s * w, *S0[1:]), (s * w, *S1[1:]), (s * w, *C1[1:])], .004, "Pit", 6)
    a, b = (-w, S0[1], S0[2]), (w, S0[1], z0)                    # its front, under the panel
    g.add([(-w, S0[1], S0[2]), (w, S0[1], S0[2]), (w, S0[1], z0), (-w, S0[1], z0)], [(0, 1, 2, 3)], "PitDark", 0)
    # the open tray behind the breakers: map case with a lid
    q = L.con("tmp", 0, L.RUN - 154, L.CW, 150, lift=0); L.sheet_drop()
    g.mx = frame(q)
    g.box((165, -75, 3), (322, 140, 10), "Pit", 3); g.box((165, -14, 10), (60, 10, 6), "KnobBlack", 2)
    for p in L.PANELS:                                         # quarter turn fasteners at the corners of every box
        if p["id"].startswith("c_"):
            g.mx = frame(p)
            for u in (4.2, p["w"] - 4.2):
                for v in (4.2, p["h"] - 4.2):
                    g.lathe([(2.8, 0), (2.8, 1.6), (2.0, 2.2)], "DarkSteel", (u, -v, 0), 8)


def overhead(g):
    g.mx = kit.np.eye(4)
    w = L.OW / 2000
    f, a, h = L.FRONT, L.AFT, .17
    v = [(-w, *f[1:]), (w, *f[1:]), (w, *a[1:]), (-w, *a[1:])]
    v += [(x, y, z + h) for x, y, z in v]
    g.add(v, [(0, 1, 2, 3), (4, 5, 1, 0), (5, 6, 2, 1), (6, 7, 3, 2), (7, 4, 0, 3)], "PitDark", 0)


def collective(g):
    """The lever itself; the switch box and the twist grips on it come with their panel."""
    n = L.LEVER.carrier()
    g.mx, g.item, g.home = kit.np.eye(4), 0, n
    p = lambda a: L.LEVER.on(0, a, 0)      # noqa: E731
    g.tube([L.LEVER.pivot, p(-.20), p(.10)], .0145, "DarkSteel", 12)
    g.lathe([(.022, -.036), (.028, -.032), (.028, .032), (.022, .036)], "PitDark", L.LEVER.pivot, 16, axis="x")
    q = next(x for x in L.PANELS if x["id"] == "coll")
    g.mx = frame(q)
    w, h = L.HW, L.HH
    g.prism([(3, -3), (w - 3, -3), (w - 3, -h + 20), (w - 14, -h + 3), (14, -h + 3), (3, -h + 20)], -54, -4, "PitDark", bevel=2)
    g.mx, g.home = kit.np.eye(4), 0


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork()
    g = kit.geo(); g.coarse = .62
    collective(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, dead_keys, hood, console, overhead):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/uh1y", f"{ROOT}/data/cockpits/full/uh1y.json", cell=.16)


if __name__ == "__main__":
    main()

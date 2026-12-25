"""Build the CH-53G's full cockpit from ch53_layout.py.

    python build_ch53.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/ch53.glb, models/pits/ch53.png and data/cockpits/full/ch53.json. It stands in the
place of the node CH53_PitPanel of models/ch53.glb (the plain faces of the panel, console and overhead that
everyone but the player keeps) and of its starboard collective; hood, housings, seats and the other
controls stay that model's own.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import ch53_layout as L
import kit
from geo import move, turn
from kit import LOOKS, MATS, SHELL, UV, frame, picture, record  # noqa: F401

kit.start(L.LIGHTS, 3072)
art.RES = 2.3
kit.SOFTEN = .5
MATS["Pit"] = ("body", (84, 85, 87), .72, 0, SHELL)
MATS["PitDark"] = ("body", (64, 65, 67), .6, 0, SHELL)
MATS["Steel"] = ("body", (200, 197, 188), .36, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (66, 66, 68), .42, 0, 0)
MATS["KnobGrey"] = ("body", (124, 126, 122), .5, 0, 0)
MATS["Black"] = ("body", (62, 62, 64), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)
MATS["Cover"] = ("body", (150, 34, 26), .35, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts of its own ---------------------------------------------------------------------------------------------
def cover(g, p, i, m):
    """A red cover hinged at its upper edge, and the switch it keeps from being touched."""
    for s in (-1, 1):
        g.box((s * 8.4, 12, 3), (2, 8, 6), "DarkSteel")
    g.lathe([(4, 0), (4, 2), (2.4, 3.4), (1.6, 9), (2.0, 10), (.4, 10.6)], "Steel", (0, -5, 0), seg=10)
    g.item = record(i, p, m, (0, 13, 4), 17, deg=list(i["swing"]), ax="x", grab=[0, -14, 14])
    g.loft([[(x, y + 13, z + 4) for x, y, z in ((-w, y0, 0), (w, y0, 0), (w, y0, h), (-w, y0, h))] for y0, w, h in ((1.5, 7, 5), (-6, 7.4, 13), (-24, 7.4, 14), (-33, 7, 9))], "Cover", 30)


def cond(g, p, i, m):
    """A speed control lever: a flat arm out of its slot with a round black grip, the start button's place on real ones."""
    s = i["side"]
    g.box((0, 0, .4), (9, 96, .8), "Black")
    g.item = record(i, p, m, (0, 0, -66), 24, deg=list(i["swing"]), ax="x", grab=[s * 6, 0, 100])
    g.box((0, 0, 8), (5, 12, 148), "Steel", 1)
    g.lathe([(6, -8), (13, -6), (15, 0), (15, 16), (13, 22), (6, 24)], "KnobBlack", (s * 8 - 8, 0, 96), seg=20, axis="x", smooth=40)


LOOKS.update(cover=cover, cond=cond)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def bolt(at, r=4.2):
    g.lathe([(r, 0), (r, 1.2), (r * .7, 2.4)], "DarkSteel", at, 10)


def main_panel(g):
    """The wide plate behind the instruments, its outline as tools/own/ch53g_in.py draws it."""
    w, h = L.PW * 1000, L.PH * 1000
    lo, hi = -h / 2, h / 2
    out = [(-w / 2, lo + 70), (-w / 2 + 50, lo), (w / 2 - 50, lo), (w / 2, lo + 70), (w / 2, hi - 100), (w / 2 - 80, hi - 20), (w / 2 - 180, hi), (-w / 2 + 180, hi), (-w / 2 + 80, hi - 20), (-w / 2, hi - 100)]
    g.mx = move(*L.PC) @ turn((1, 0, 0), 82) @ kit.np.diag([.001, .001, .001, 1])
    g.prism(out, -3, 0, "Pit", bevel=.8)
    for x in (488, 1032):
        for s in (-1, 1):                                        # either pilot's part of the panel is a plate of its own
            g.box((x - w / 2 + s * 1.5, 0, .9), (1, h - 20, 1.8), "Black")
        for y in (30, 160, 290, 410):
            for s in (-1, 1):
                bolt((x - w / 2 + s * 10, y - h / 2, 0), 3.4)
    for x in (30, 1490):
        for y in (110, 210, 310):
            bolt((x - w / 2, y - h / 2, 0))
    for x in (100, 390, 1130, 1420):
        bolt((x - w / 2, 14 - h / 2, 0))


def fasteners(g):
    """Quarter turn fasteners at the corners of every box in the console and the roof."""
    for p in L.PANELS:
        if p["w"] in (L.BW, 428):
            g.mx = frame(p)
            for u in (3.8, p["w"] - 3.8):
                for v in ((4, p["h"] - 4)):
                    g.lathe([(2.8, 0), (2.8, 1.4), (2.0, 2.0)], "DarkSteel", (u, -v, 0), 8)


def plates(g):
    """The bare metal between the boxes: console head, console, overhead."""
    w = L.CON_W / 2000
    for a, b in ((L.H0, L.H1), (L.H1, L.L1)):
        g.mx = kit.np.eye(4)
        g.add([L.D(*a, -w), L.D(*a, w), L.D(*b, w), L.D(*b, -w)], [(3, 2, 1, 0)], "PitDark", 0)
        for s in (-1, 1):
            g.tube([L.D(a[0], a[1], s * (w - .003)), L.D(b[0], b[1], s * (w - .003))], .004, "Pit", 6)
    a, f = L.D(*L.AFT), L.D(*L.FRONT)
    g.add([(-w, *f[1:]), (w, *f[1:]), (w, *a[1:]), (-w, *a[1:])], [(3, 2, 1, 0)], "PitDark", 0)


def brake_box(g):
    """The rotor brake's bracket, up to the roof beside the overhead panel."""
    q = next(x for x in L.PANELS if x["id"] == "rbk_p")
    g.mx = frame(q)
    g.box((q["w"] / 2, -q["h"] / 2, -52), (q["w"], q["h"], 96), "PitDark", 2)


def collective(g):
    """The lever itself; the switch box on its head comes with its panel."""
    n = L.LEVER.carrier()
    g.mx, g.item, g.home = kit.np.eye(4), 0, n
    p = lambda a, up=0.0: L.LEVER.on(0, a, up)      # noqa: E731
    g.tube([L.LEVER.pivot, p(-.18), p(-.09)], [.018, .018, .017], "DarkSteel", 14)
    g.tube([p(-.095), p(-.085), p(.035), p(.045)], [.017, .021, .021, .018], "KnobBlack", 18)
    g.lathe([(.024, -.034), (.031, -.030), (.031, .030), (.024, .034)], "PitDark", L.LEVER.pivot, 18, axis="x")
    q = next(x for x in L.PANELS if x["id"] == "coll")
    g.mx = frame(q)
    w, h = L.HW, L.HH
    g.prism([(2, -2), (w - 2, -2), (w - 2, -h + 14), (w - 14, -h + 2), (14, -h + 2), (2, -h + 14)], -46, -4, "PitDark", bevel=2)
    g.tube([(w / 2, -h + 4, -34), (w / 2, -h - 14, -34)], 17, "DarkSteel", 14)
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
    for part in (main_panel, plates, fasteners, brake_box):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/ch53", f"{ROOT}/data/cockpits/full/ch53.json", cell=.16)


if __name__ == "__main__":
    main()

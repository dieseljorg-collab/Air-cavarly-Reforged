"""Build the C-130H's full cockpit from c130_layout.py.

    python build_c130.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/c130.glb, models/pits/c130.png and data/cockpits/full/c130.json. It stands in the
place of the node C130_PitPanel of models/c130.glb (the plain faces of the panel, quadrant, pedestal and
overhead that everyone but the player keeps); hood, housings, seats, yokes and throttles stay that model's.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import c130_layout as L
import kit
from geo import move, turn
from kit import LOOKS, MATS, SHELL, frame, picture, record

kit.start(L.LIGHTS, 4096)
art.RES = 2.15
kit.SOFTEN = .5
MATS["Pit"] = ("body", (96, 97, 99), .72, 0, SHELL)
MATS["PitDark"] = ("body", (72, 73, 75), .6, 0, SHELL)
MATS["Steel"] = ("body", (200, 197, 188), .36, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (66, 66, 68), .42, 0, 0)
MATS["KnobGrey"] = ("body", (124, 126, 122), .5, 0, 0)
MATS["Black"] = ("body", (62, 62, 64), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- levers on the quadrant: they turn about the drum's own axis, `deep` mm under its face ------------------------
def cond(g, p, i, m):
    """A condition lever: a flat arm out of its slot with a white pointed grip."""
    d = i["deep"]
    g.item = record(i, p, m, (0, 0, -d), 22, deg=list(i["swing"]), ax="x", grab=[0, 0, d + 100])
    g.box((0, 0, 32), (5, 11, 100), "Steel", 1)
    g.loft([[(x * a, y * b, z) for x, y in ((-1, -.7), (-.6, -1), (.6, -1), (1, -.7), (1, .7), (.6, 1), (-.6, 1), (-1, .7))] for z, a, b in ((74, 6, 8), (78, 12, 14), (104, 14, 16), (114, 12, 13), (118, 5, 6))], "White", 40)


def flaplever(g, p, i, m):
    """The flap lever: a grip shaped like a flap lying across a thin arm."""
    d = i["deep"]
    g.item = record(i, p, m, (0, 0, -d), 24, deg=list(i["swing"]), ax="x", grab=[0, 0, d + 92])
    g.box((0, 0, 28), (5, 11, 100), "Steel", 1)
    g.loft([[(x, y, z) for y, z in ((-19, 84), (19, 80), (21, 86), (17, 95), (-4, 101), (-19, 97))] for x in (-13, 13)], "KnobGrey", 30)


LOOKS.update(cond=cond, flaplever=flaplever)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def bolt(at, r=4.2):
    g.lathe([(r, 0), (r, 1.2), (r * .7, 2.4)], "DarkSteel", at, 10)


def main_panel(g):
    """The wide plate behind the instruments, its outline as tools/own/c130h_in.py draws it."""
    w, h = L.PW * 1000, L.PH * 1000
    lo, hi = -h / 2, h / 2
    out = [(-w / 2, lo + 100), (-w / 2 + 100, lo), (w / 2 - 100, lo), (w / 2, lo + 100), (w / 2, hi - 100), (w / 2 - 100, hi - 15), (w / 2 - 300, hi), (-w / 2 + 300, hi), (-w / 2 + 100, hi - 15), (-w / 2, hi - 100)]
    g.mx = move(*L.PC) @ turn((1, 0, 0), 83) @ kit.np.diag([.001, .001, .001, 1])
    g.prism(out, -3, 0, "Pit", bevel=.8)
    for x in (540, 1364):
        g.box((x - w / 2, 14, .9), (2, h - 60, 1.8), "Black")         # either pilot's part is a plate of its own
        for y in (110, 300, 420, 590):
            for s in (-1, 1):
                bolt((x - w / 2 + s * 5.5, y - h / 2, 0), 2.6)
    for x in (24, 1876):
        for y in (120, 240, 420, 500):
            bolt((x - w / 2, y - h / 2, 0))
    for x in (130, 300, 440, 1470, 1600, 1770):
        bolt((x - w / 2, 16 - h / 2, 0))


def fasteners(g):
    """Quarter turn fasteners at the corners of every box in the pedestal and the roof."""
    for p in L.PANELS:
        if p["id"].startswith("ov_") or p["w"] == L.BW:
            g.mx = frame(p)
            for u in (4, p["w"] - 4):
                for v in (4, p["h"] - 4):
                    g.lathe([(2.8, 0), (2.8, 1.4), (2.0, 2.0)], "DarkSteel", (u, -v, 0), 8)


def quadrant(g):
    """The slots the levers run in, and the elevator trim wheel at the port side."""
    for p in L.PANELS:
        if p["id"][0] == "q" and p["id"][1:].lstrip("-").isdigit():
            a = int(p["id"][1:])
            g.mx = frame(p)
            for u, a0, a1 in L.SLOTS:
                if a0 <= a <= a1:
                    g.box((u, -p["h"] / 2, .15), (7, p["h"] + .6, .5), "Void")


def plates(g):
    """The bare metal between the boxes: pedestal and overhead."""
    g.mx = kit.np.eye(4)
    w = L.QW / 2
    a, b = L.P0, L.P1
    g.add([L.D(*a, -w), L.D(*a, w), L.D(*b, w), L.D(*b, -w)], [(3, 2, 1, 0)], "PitDark", 0)
    for s in (-1, 1):
        g.tube([L.D(a[0], a[1], s * (w - .002)), L.D(b[0], b[1], s * (w - .002))], .004, "Pit", 6)
    w = L.OW / 2000
    a, f = L.D(*L.AFT), L.D(*L.FRONT)
    g.add([(-w, *f[1:]), (w, *f[1:]), (w, *a[1:]), (-w, *a[1:])], [(3, 2, 1, 0)], "PitDark", 0)


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .55
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, plates, fasteners, quadrant):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/c130", f"{ROOT}/data/cockpits/full/c130.json", cell=.16)


if __name__ == "__main__":
    main()

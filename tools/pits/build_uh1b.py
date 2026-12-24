"""Build the UH-1H's full cockpit from uh1b_layout.py.

    python build_uh1b.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/uh1b.glb, models/pits/uh1b.png and data/cockpits/full/uh1b.json. It stands in the
place of the node UH1H_PitPanel of models/uh1b.glb (the plain faces of the instrument panel, pedestal and
overhead that everyone but the player keeps) and of its starboard collective; hood, housings, seats and
the other controls stay that model's own.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import kit
import uh1b_layout as L
from geo import move, turn
from kit import LOOKS, MATS, SHELL, frame, picture, record

kit.start(L.LIGHTS, 3072)
art.RES = 2.8
kit.SOFTEN = .5
MATS["Pit"] = ("body", (78, 79, 80), .72, 0, SHELL)
MATS["PitDark"] = ("body", (56, 57, 58), .6, 0, SHELL)
MATS["Steel"] = ("body", (196, 193, 184), .38, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (68, 68, 70), .42, 0, 0)
MATS["KnobGrey"] = ("body", (108, 111, 114), .5, 0, 0)
MATS["Black"] = ("body", (62, 62, 64), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts of its own ---------------------------------------------------------------------------------------------
def grip(g, p, i, m):
    """The throttle: a ribbed sleeve round the collective that turns under the hand."""
    x, z = 10, -34
    g.item = record(i, p, m, (x, -105, z), 30, deg=list(i["swing"]), ax="y", grab=[0, 0, 20], away=True)
    cog = lambda y, r: [(x + (r - (.9 if q % 2 else 0)) * math.sin(q * math.tau / 36), y, z + (r - (.9 if q % 2 else 0)) * math.cos(q * math.tau / 36)) for q in range(36)]      # noqa: E731
    g.loft([cog(-172, 17), cog(-169, 20), cog(-44, 20), cog(-41, 17)], "KnobBlack", 30)
    ring = lambda y, r: [(x + r * math.sin(q * math.tau / 24), y, z + r * math.cos(q * math.tau / 24)) for q in range(24)]      # noqa: E731
    g.loft([ring(-40, 22), ring(-39, 23.5), ring(-31, 23.5), ring(-30, 22)], "KnobGrey", 30)
    g.box((x, -35, z + 23.6), (2, 8, .8), "White")          # its pointer


def trigger(g, p, i, m):
    """The start trigger, under the switch box, on the pilot's side."""
    g.item = record(i, p, m, (9, 8, -18), 15, deg=[0, -20], ax="x", grab=[2, -8, -20])
    g.lathe([(4.5, -4), (4.5, 5)], "DarkSteel", (9, 8, -18), seg=12, axis="x")
    g.tube([(10, 8, -18), (10, 2, -28), (10, -10, -36), (10, -22, -36)], [4, 4.4, 4.4, 3], "Red", 8)


def cage(g, p, i, m):
    g.lathe([(7, 0), (7, 2)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 0), 9, slide_out=i["travel"], spring=[1])
    g.lathe([(2, -8), (2, 6), (7, 7), (7.4, 12), (6, 13.5)], "KnobGrey", seg=16, smooth=35)


LOOKS.update(grip=grip, trigger=trigger, cage=cage)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def main_panel(g):
    """The one arched plate behind the instruments, its outline as tools/own/uh1h_in.py draws it."""
    w, h = L.PW, L.PH
    lo = -h / 2
    arch = [(w / 2, .105), (w / 2 - .02, .128), (w / 2 - .13, .158), (w / 2 - .27, .184), (.14, .204), (0, h / 2)]
    out = [(-w / 2, lo + .03), (-w / 2 + .03, lo), (w / 2 - .03, lo), (w / 2, lo + .03)] + arch + [(-u, v) for u, v in reversed(arch[:-1])]
    g.mx = move(*L.PC) @ turn((1, 0, 0), 85)
    g.prism(out, -.003, 0, "Pit")
    for u, v in ((-.53, -.12), (-.53, .0), (.53, -.12), (.53, .02), (-.30, -.20), (-.12, -.20), (.10, -.20), (.30, -.20), (-.42, .125), (.42, .125), (-.20, .175), (.20, .172), (.045, -.16), (.045, .12), (-.33, -.045), (-.44, -.045)):
        g.lathe([(.0042, 0), (.0042, .0012), (.0030, .0024)], "DarkSteel", (u, v, 0), 10)


def pedestal(g):
    g.mx = kit.np.eye(4)
    x0, y0 = L.P0; x1, y1 = L.P1
    top = [L.D(x, y - .0005, s) for x, y, s in ((x0, y0, -.2), (x0, y0, .2), (x1, y1, .2), (x1, y1, -.2))]
    g.add(top, [(3, 2, 1, 0)], "PitDark", 0)
    for s in (-1, 1):
        g.tube([L.D(x0, y0 + .001, s * .1965), L.D(x1, y1 + .001, s * .1965)], .004, "Pit", 6)
    q = L.con("tmp", "l", 0, L.RUN, lift=0); L.sheet_drop()
    g.mx = frame(q)
    for c in (0, 192.5):                                     # quarter turn fasteners down the edges of every box
        for v0, h in RAILS["l" if not c else "r"]:
            for v in ((v0 + 8, v0 + h - 8) if h > 45 else (v0 + h / 2,)):
                for u in (4.6, 183.4):
                    g.lathe([(3.4, 3), (3.4, 5.6), (2.6, 6.2)], "DarkSteel", (c + u, -v, 0), 10); g.box((c + u, -v, 6.25), (4.4, .9, .3), "Black")
    # the yellow and red levers either side of its head
    for u, k, col in ((-5, -4, "Yellow"), (388, -2, "Yellow"), (394, 26, "Yellow")):
        g.box((u, -(8 + k), -8), (7, 16, 22), "PitDark", 1.5)
        g.tube([(u, -(8 + k), 0), (u, -(8 + k) + 4, 40)], 2.4, "Steel", 8)
        g.lathe([(2, 36), (6.5, 39), (8, 45), (7, 53), (3, 57), (.3, 58)], col, (u, -(8 + k) + 4, 0), seg=14, smooth=70)


RAILS = {}


def overhead(g):
    g.mx = kit.np.eye(4)
    w = L.OW / 2000
    a, f = L.AFT, L.FRONT
    g.add([(-w, *f[1:]), (w, *f[1:]), (w, *a[1:]), (-w, *a[1:])], [(3, 2, 1, 0)], "PitDark", 0)
    dy, dz = a[1] - f[1], a[2] - f[2]
    g.mx = move(-w, a[1], a[2]) @ turn((1, 0, 0), math.degrees(math.atan2(dz, dy))) @ kit.np.diag([.001, .001, .001, 1])
    for q in L.PANELS:
        if q["id"].startswith("ov_"):
            u0 = (q["at"][0] + w) * 1000; v0 = (q["at"][1] - a[1]) / (f[1] - a[1]) * L.OL
            for v in ((v0 + 7, v0 + q["h"] - 7) if q["h"] < 200 else [v0 + 8 + k * (q["h"] - 16) / 4 for k in range(5)]):
                for u in (-1.6, q["w"] + 1.6):
                    g.lathe([(2.6, 0), (2.6, 4.4), (1.8, 5)], "DarkSteel", (u0 + u, -v, 0), 8)


def collective(g):
    """The lever itself; the switch box and the twist grip on it come with their panel."""
    m = move(*L.PIVOT) @ kit.np.diag([.001, .001, .001, 1])
    n = kit.carrier("collective", "Collective", m, (0, math.degrees(.28)))
    g.mx, g.item, g.home = kit.np.eye(4), 0, n
    p = lambda a: L.on_lever(0, a, 0)      # noqa: E731
    g.tube([L.PIVOT, p(-.20), p(-.066)], .0155, "DarkSteel", 12)
    g.lathe([(.022, -.036), (.028, -.032), (.028, .032), (.022, .036)], "PitDark", L.PIVOT, 16, axis="x")
    g.tube([p(.060), p(.125)], .0165, "DarkSteel", 12)
    q = next(x for x in L.PANELS if x["id"] == "coll")
    g.mx = frame(q)
    w, h = L.HW, L.HH
    g.prism([(3, -3), (w - 3, -3), (w - 3, -h + 26), (w - 14, -h + 3), (3, -h + 3)], -56, -4, "PitDark", bevel=2)
    g.box((8, -h / 2 + 8, -30), (12, 60, 34), "PitDark", 3)
    g.mx, g.home = kit.np.eye(4), 0


def key(g):
    q = next(x for x in L.PANELS if x["id"] == "key_p")
    g.mx = frame(q)
    g.box((20, -22, -20), (40, 44, 32), "PitDark", 2)


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    for q in L.PANELS:
        if q["w"] == L.CW:
            v0 = math.hypot(q["at"][1] - L.D(*L.P0)[1], q["at"][2] - L.D(*L.P0)[2]) * 1000
            RAILS.setdefault("l" if q["at"][0] < -.1 else "r", []).append((v0, q["h"]))
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .62
    collective(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, pedestal, overhead, key):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/uh1b", f"{ROOT}/data/cockpits/full/uh1b.json", cell=.16)


if __name__ == "__main__":
    main()

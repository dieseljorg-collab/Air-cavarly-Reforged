"""Build the Bo 105 PAH-1's full cockpit from bo105_layout.py.

    python build_bo105.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/bo105.glb, models/pits/bo105.png and data/cockpits/full/bo105.json. It stands in the place of
the node Bo_PitPanel of models/bo105.glb (instrument panel, hood, console and ceiling panel that everyone but the
player keeps) and of its starboard collective; seats, sight, arm rest and the other controls stay that model's own.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import kit
import bo105_layout as L
from geo import move, turn
from kit import LOOKS, MATS, SHELL, frame, picture, record

kit.start(L.LIGHTS, 3072)
art.RES = 2.8
kit.SOFTEN = .5
MATS["Pit"] = ("body", (84, 77, 80), .72, 0, SHELL)               # the panel's dark brown
MATS["PitDark"] = ("body", (62, 61, 64), .6, 0, SHELL)
MATS["Hood"] = ("body", (56, 56, 58), .9, 0, SHELL)
MATS["Steel"] = ("body", (196, 193, 184), .38, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (62, 62, 64), .42, 0, 0)
MATS["KnobGrey"] = ("body", (112, 115, 118), .5, 0, 0)
MATS["Black"] = ("body", (58, 58, 60), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts of its own ---------------------------------------------------------------------------------------------
def hanging(g, p, i, m, col, long, knob):
    """A lever hanging from the ceiling in its slot, with a ball on its end."""
    g.box((0, 0, 1.5), (16, 74, 3), "PitDark", 1)
    g.box((0, 0, 3.1), (5, 62, .4), "Black")
    for s in (-1, 1):
        g.box((s * 5.4, 0, 9), (2.4, 20, 14), "DarkSteel", .8)
    g.item = record(i, p, m, (0, 0, 9), 26, deg=list(i["swing"]), ax="x", grab=[0, 0, long - 6])
    g.lathe([(5, -4), (5, 4)], "Steel", (0, 0, 9), seg=14, axis="x", cap=(True, True))
    g.tube([(0, 0, 9), (0, 0, long - 8)], 3.2, "Steel", 8)
    g.lathe([(3, -knob), (knob * .72, -knob * .72), (knob, 0), (knob * .72, knob * .72), (.3, knob)], col, (0, 0, long), seg=16, smooth=70)


LOOKS.update(shutoff=lambda g, p, i, m: hanging(g, p, i, m, "Red", 88, 12), brakelever=lambda g, p, i, m: hanging(g, p, i, m, "KnobBlack", 100, 11))


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def panel_space():
    return move(*L.PC) @ turn((1, 0, 0), 84)


def main_panel(g):
    """The narrow plate with its starboard wing, the instruments' cases behind it."""
    g.mx = panel_space()
    out = [(u - L.PW / 2, v - L.PH / 2) for u, v in L.OUTLINE]
    g.prism(out, -.115, 0, "Pit", bottom=True)
    for u, v in ((.016, .636), (.345, .600), (.356, .345), (.565, .600), (.565, .255), (.372, .600), (.372, .372), (.565, .480), (.368, .252), (.006, .480), (.006, .330), (.006, .012), (.352, .012), (.242, .160), (.242, .330)):
        g.lathe([(.0042, 0), (.0042, .0012), (.0030, .0024)], "DarkSteel", (u - L.PW / 2, v - L.PH / 2, 0), 10)
    w, h = L.PW, L.PH
    g.tube([(.190 - w / 2, .235 - h / 2, -.03), (.190 - w / 2, .02 - h / 2, -.02)], .010, "PitDark", 7)


def hood(g):
    """The leather hood: a lip along the top that gets deep over the starboard wing, with a rolled edge."""
    g.mx = panel_space()
    w, h = L.PW, L.PH
    lip = [(-w / 2 - .003, -.02, .02), (-w / 2 - .004, h / 2 - .06, .075), (-w / 2 - .003, h / 2 - .016, .105), (-w / 2 + .014, h / 2 + .002, .125), (.02, h / 2 + .003, .145), (w / 2 - .038, h / 2 + .002, .165), (w / 2 - .012, h / 2 - .014, .175),
           (w / 2 + .003, h / 2 - .036, .175), (w / 2 + .006, h / 2 - .080, .160), (w / 2 + .006, .060, .085), (w / 2 + .003, .010, .03)]
    n = len(lip)
    k = lambda u, v, e: (u + (e if u > 0 else -e), v + (e if v > .2 else 0))      # noqa: E731
    rows = [[(*k(u, v, e), -.115 if back else d) for u, v, d in lip] for e, back in ((0, True), (0, False), (.009, False), (.009, True))]
    vs = [q for r in rows for q in r]
    fs = [(r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i) for r in range(3) for i in range(n - 1)]
    g.add(vs, fs, "Hood", 40)
    g.tube([(*k(u, v, .0045), d) for u, v, d in lip], .0075, "Hood", 8)
    # the visor round the horizon
    u0, v0, r, t = .180 - w / 2, .4035 - h / 2, .0600, .004
    prof = [(-.036, .010), (.010, .056), (r, .068)]
    for s in (-1, 1):
        x = u0 + s * r
        poly = [(-.036, .006)] + prof + [(r, .006)]
        a = [(x, v0 + y, z) for y, z in poly]; b = [(x + s * t, v0 + y, z) for y, z in poly]
        g.add(a + b, [tuple(range(5)) if s > 0 else tuple(reversed(range(5))), tuple(reversed(range(5, 10))) if s > 0 else tuple(range(5, 10))] + [((i, i + 5, (i + 1) % 5 + 5, (i + 1) % 5) if s > 0 else ((i + 1) % 5, (i + 1) % 5 + 5, i + 5, i)) for i in range(5)], "Black", 0)
    g.box((u0, v0 + r + t / 2, .037), (r * 2 + t * 2, t, .062), "Black")


def compass_case(g):
    x, y, z = L.MAG
    g.mx = kit.np.eye(4)
    g.box((x, y + .026, z), (.066, .050, .062), "Black", .010)
    px, py, pz = L.D(.418, 1.716, 0)
    g.tube([(px, py, pz), (x, y + .045, z + .004)], .008, "Black", 8)


def console(g):
    g.mx = kit.np.eye(4)
    w, floor = L.CWID, .662
    for k, ((x0, y0), (x1, y1)) in enumerate((L.DK1, L.DK2)):
        fr = .10 if k == 0 else 0
        side = [(x0, y0 - .001), (x1, y1 - .001), (x1 + .006, floor), (x0 - fr, floor), (x0 - fr * .75, y0 - .02)]
        a = [L.D(x, y, -w) for x, y in side]; b = [L.D(x, y, w) for x, y in side]
        n = len(side)
        g.add(a + b, [tuple(reversed(range(n))), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n)], "PitDark", 0)
        for s in (-1, 1):
            g.tube([L.D(x0, y0, s * w), L.D(x1, y1, s * w)], .004, "PitDark", 6)
            for i in range(9 if k == 0 else 15):                     # the rows of screws down its sides
                f = (i + .5) / (9 if k == 0 else 15)
                g.lathe([(.0045, 0), (.0045, .0025), (.0004, .003)] if s > 0 else [(.0004, -.003), (.0045, -.0025), (.0045, 0)], "DarkSteel", L.D(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f - .018, s * w), 7, axis="x")
    for p in L.PANELS:                                             # quarter turn fasteners at the corners of every box
        if p["id"].startswith("c_") and p["id"] != "c_cb":
            g.mx = frame(p)
            for u in (4.2, p["w"] - 4.2):
                for v in (4.2, p["h"] - 4.2):
                    g.lathe([(2.8, 0), (2.8, 1.6), (2.0, 2.2)], "DarkSteel", (u, -v, 0), 8)
    q = next(p for p in L.PANELS if p["id"] == "c_map")              # the map pocket: a sprung lid over a slot
    g.mx = frame(q)
    g.box((26, -260, 2), (44, 380, 4), "Pit", 1.5); g.box((26, -76, 5), (24, 8, 6), "KnobBlack", 2)
    for v in (150, 370):
        g.lathe([(3.4, -20), (3.4, 20)], "DarkSteel", (50, -v, 3), 8, axis="y", cap=(True, True))


def overhead(g):
    g.mx = kit.np.eye(4)
    w = L.OW / 2000 + .002
    f, a, h = L.FRONT, L.AFT, .118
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
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .62
    collective(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, hood, compass_case, console, overhead):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/bo105", f"{ROOT}/data/cockpits/full/bo105.json", cell=.16)


if __name__ == "__main__":
    main()

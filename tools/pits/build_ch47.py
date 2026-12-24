"""Build the CH-47D's full cockpit from ch47_layout.py.

    python build_ch47.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/ch47.glb, models/pits/ch47.png and data/cockpits/full/ch47.json. It stands in the
place of the node CH47_PitPanel of models/ch47.glb (the plain faces of the panels, consoles and overhead
that everyone but the player keeps) and of its starboard thrust lever; hood, housings, seats and the
other controls stay that model's own.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import ch47_layout as L
import kit
from geo import move, turn
from kit import LAMP, LOOKS, MATS, SHELL, UV, frame, picture, record

kit.start(L.LIGHTS, 3072)
art.RES = 2.6
kit.SOFTEN = .5
MATS["Pit"] = ("body", (100, 101, 103), .72, 0, SHELL)
MATS["PitDark"] = ("body", (76, 77, 79), .6, 0, SHELL)
MATS["Steel"] = ("body", (200, 197, 188), .36, .3, 0)
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (66, 66, 68), .42, 0, 0)
MATS["KnobGrey"] = ("body", (124, 126, 122), .5, 0, 0)
MATS["Black"] = ("body", (62, 62, 64), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)
MATS["Cover"] = ("body", (150, 34, 26), .35, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())
    picture("firebar", art.legend(56, 13, "FIRE PULL\nFUEL SHUT-OFF", 4.6, (206, 200, 178), (22, 22, 22)))


# --- parts of its own ---------------------------------------------------------------------------------------------
def firebar(g, p, i, m):
    """A lit bar to pull: its ends glow red."""
    g.item = record(i, p, m, (0, 0, 0), 24, slide_out=i["travel"], grab=[0, 0, 12])
    g.box((0, 0, 9), (57, 14.5, 13), "KnobGrey", 1.5); g.quad((0, 0, 15.6), 56, 13, "Picture", UV["firebar"])
    g.mats["FireLit"] = ("body", (255, 26, 12), .3, 0, LAMP)
    for s in (-1, 1):
        g.box((s * 31, 0, 9), (5, 14, 12), "FireLit", 1.5); g.box((s * 16, 0, -9), (7, 9, 24), "DarkSteel")


def cover(g, p, i, m):
    """A red cover hinged at its upper edge, and the switch it keeps from being touched."""
    for s in (-1, 1):
        g.box((s * 8.4, 12, 3), (2, 8, 6), "DarkSteel")
    g.lathe([(4, 0), (4, 2), (2.4, 3.4), (1.6, 9), (2.0, 10), (.4, 10.6)], "Steel", (0, -5, 0), seg=10)
    g.item = record(i, p, m, (0, 13, 4), 17, deg=list(i["swing"]), ax="x", grab=[0, -14, 14])
    g.loft([[(x, y + 13, z + 4) for x, y, z in ((-w, y0, 0), (w, y0, 0), (w, y0, h), (-w, y0, h))] for y0, w, h in ((1.5, 7, 5), (-6, 7.4, 13), (-24, 7.4, 14), (-33, 7, 9))], "Cover", 30)


def cond(g, p, i, m):
    """An engine condition lever: a scalloped silver grip on an arm out of its slot, beside its twin's."""
    s = i["side"]
    g.box((0, 0, .4), (7, 92, .8), "Black")
    g.item = record(i, p, m, (0, 0, -70), 26, deg=list(i["swing"]), ax="x", grab=[s * 13, 0, 112])
    g.box((0, 0, 0), (4, 14, 150), "KnobBlack", 1)
    q = lambda x: [(x, y, 112 + z) for y, z in ((-27, -8), (-26, 4), (-18, 9), (-10, 6.5), (0, 9.5), (10, 6.5), (18, 9), (26, 4), (27, -8), (0, -11))]      # noqa: E731
    x0, x1 = (-31, 5) if s < 0 else (-5, 31)
    g.loft([q(x0), q(x1)], "Steel", 25)


LOOKS.update(firebar=firebar, cover=cover, cond=cond)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def bolt(at, r=4.2):
    g.lathe([(r, 0), (r, 1.2), (r * .7, 2.4)], "DarkSteel", at, 10)


def main_panel(g):
    """The wide plate behind the instruments, its outline as tools/own/ch47d_in.py draws it."""
    w, h = L.PW * 1000, L.PH * 1000
    lo = -h / 2
    out = [(-w / 2, lo + 55), (-w / 2 + 60, lo + 10), (-235, lo + 10), (-230, lo), (230, lo), (235, lo + 10), (w / 2 - 60, lo + 10), (w / 2, lo + 55), (w / 2, h / 2 - 135), (w / 2 - 70, h / 2 - 65), (w / 2 - 220, h / 2 - 20), (450, h / 2), (-450, h / 2), (-w / 2 + 220, h / 2 - 20), (-w / 2 + 70, h / 2 - 65), (-w / 2, h / 2 - 135)]
    g.mx = move(*L.PC) @ turn((1, 0, 0), 82) @ kit.np.diag([.001, .001, .001, 1])
    g.prism(out, -3, 0, "Pit", bevel=.8)
    for s in (-1, 1):
        g.box((s * 232, 0, 1.2), (3, h - 24, 2.4), "Black")
    at = lambda px, py: ((px - 50) / .75 - w / 2, h / 2 - (400 - (353 - py) / .75), 0)      # noqa: E731
    for q in ((470, 70), (470, 215), (470, 340), (560, 340), (640, 344), (790, 344), (790, 200), (790, 80), (446, 90), (446, 200), (446, 330), (300, 340), (150, 342), (64, 300), (64, 195), (816, 340), (816, 100), (910, 342), (1050, 342), (1190, 310), (1200, 200), (1060, 78), (980, 80), (200, 78), (280, 76)):
        bolt(at(*q))
    # two blank covers on the copilot's side
    for px in (344, 392):
        x, y, _ = at(px, 303)
        g.box((x, y, 2.5), (56, 92, 5), "PitDark", 2)
        for a in (-1, 1):
            bolt((x + a * 22, y + 40, 5), 3); bolt((x + a * 22, y - 40, 5), 3)


def dead_keys(g):
    """Bezel keys the game has no use for: part of the display, they do not move."""
    for p in L.PANELS:
        for u, v in p.get("dead", ()):
            g.mx = frame(p) @ move(u, -v, 0)
            g.box((0, 0, 1.2), (10.4, 16.4, 2.4), "Bezel", .6); g.box((0, 0, 2.6), (8, 14, 2.4), "KnobBlack", .6); g.box((0, 0, 3.9), (4.5, 1.2, .3), "White")


def fasteners(g):
    """Quarter turn fasteners at the corners of every box in the consoles and the roof."""
    for p in L.PANELS:
        if p["w"] in (146, 148) and p["id"] not in ("cards",):
            g.mx = frame(p)
            for u in (3.6, p["w"] - 3.6):
                for v in ((4, p["h"] - 4) if p["h"] > 75 else (p["h"] / 2,)):
                    g.lathe([(2.8, 0), (2.8, 1.4), (2.0, 2.0)], "DarkSteel", (u, -v, 0), 8)
    q = next(x for x in L.PANELS if x["id"] == "cards")          # the checklist's cover: a yellow board with black bands
    g.mx = frame(q)
    for u0, u1 in ((0, 26), (120, 146)):
        g.add([(u0, -q["h"], .4), (u1, -q["h"], .4), (u1, -q["h"] + 14, .4), (u0, -q["h"] + 14, .4)], [(0, 1, 2, 3)], "Black", 0)


def bracket(g):
    """The strip the parking brake and air knobs stand on, let into the head panel's edge."""
    q = next(x for x in L.PANELS if x["id"] == "air")
    g.mx = frame(q)
    g.box((23, -104, -13), (46, 208, 18), "PitDark", 1)


def lock(g):
    q = next(x for x in L.PANELS if x["id"] == "key_p")
    g.mx = frame(q)
    for u in (4, 40):
        for v in (4, 44):
            bolt((u, -v, 0), 2.6)


def thrust(g):
    """The thrust lever: arm, steel grip and the switch box on its head."""
    n = L.LEVER.carrier()
    g.mx, g.item, g.home = kit.np.eye(4), 0, n
    p = lambda a, up=0.0: L.LEVER.on(0, a, up)      # noqa: E731
    g.tube([L.LEVER.pivot, p(-.16), p(-.09)], [.020, .020, .018], "DarkSteel", 14)
    g.lathe([(.026, -.034), (.033, -.030), (.033, .030), (.026, .034)], "PitDark", L.LEVER.pivot, 18, axis="x")
    q = next(x for x in L.PANELS if x["id"] == "thrust")
    g.mx = frame(q)
    c = 54
    ring = lambda y, r: [(c + r * math.sin(k * math.tau / 24), y, -36 + r * math.cos(k * math.tau / 24)) for k in range(24)]      # noqa: E731
    g.loft([ring(-232, 24), ring(-228, 26), ring(-64, 26), ring(-60, 23)], "Steel", 40)
    out = [(6, 0), (84, 0), (128, -16), (132, -24), (122, -52), (70, -62), (4, -50), (0, -44)]
    g.prism([(x, y) for x, y in reversed(out)], -40, -4, "PitDark", bevel=2)
    g.mx = frame(q) @ move(66, -30, 0)                             # the searchlight's four-way switch
    g.lathe([(11, 0), (11, 2), (9.6, 3.4), (8, 5.6), (6, 9), (3.6, 12), (2.2, 14), (.3, 14.4)], "KnobBlack", seg=18, smooth=25)
    g.mx, g.home = kit.np.eye(4), 0


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .62
    thrust(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, dead_keys, fasteners, bracket, lock):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/ch47", f"{ROOT}/data/cockpits/full/ch47.json", cell=.16)


if __name__ == "__main__":
    main()

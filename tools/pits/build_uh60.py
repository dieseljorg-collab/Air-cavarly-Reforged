"""Build the UH-60L's full cockpit from uh60_layout.py.

    python build_uh60.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/uh60.glb, models/pits/uh60.png and data/cockpits/full/uh60.json. It stands in the
place of the node UH60_PitPanel of models/uh60.glb (the plain panel, console and overhead that
everyone but the player keeps); hood, seats, posts and controls stay that model's own.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import kit
import uh60_layout as L
from geo import move, turn
from kit import LOOKS, MATS, SHELL, UV, frame, picture, record

kit.start(L.LIGHTS, 3072)
art.RES = 2.8
kit.SOFTEN = .5
MATS["Pit"] = ("body", (78, 79, 80), .72, 0, SHELL)
MATS["PitDark"] = ("body", (56, 57, 58), .6, 0, SHELL)
MATS["Steel"] = ("body", (196, 193, 184), .38, .3, 0)       # little to mirror in here: bright paint reads better than metal
MATS["DarkSteel"] = ("body", (104, 103, 100), .45, .3, 0)
MATS["KnobBlack"] = ("body", (68, 68, 70), .42, 0, 0)
MATS["KnobGrey"] = ("body", (108, 111, 114), .5, 0, 0)
MATS["Black"] = ("body", (62, 62, 64), .55, 0, SHELL)
MATS["Bezel"] = ("body", (44, 44, 46), .4, 0, 0)
MATS["Ball"] = ("body", (226, 226, 220), .35, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420))
    picture("quadrant", quadrant_art())
    for k in (1, 2):
        picture(f"pcl{k}", art.legend(12, 60, f"N\nO\n{k}\n \nE\nN\nG", 5.0, (30, 30, 31), (226, 226, 214)))


# --- the engine quadrant --------------------------------------------------------------------------------------
R = 62.0                                                    # its drum's radius and shaft depth, mm
SHAFT = 0.0
SPAN = (-84, 84)                                            # degrees either side of straight down that show


def quadrant_art():
    """The drum's skin unrolled: slots for the two power levers, OFF / IDLE / FLY beside them."""
    w, h = 116, R * math.radians(SPAN[1] - SPAN[0])
    im = art.sprite(w, h, 3.0, (43, 44, 46)); d = art.ImageDraw.Draw(im); K = 3.0 * art.SS
    y = lambda deg: h / 2 + R * math.radians(deg)            # noqa: E731  forward is down the picture
    for x in (w / 2 - 24, w / 2 + 24):
        d.rectangle([q * K for q in (x - 4.5, y(-52), x + 4.5, y(46))], fill=(6, 6, 7), outline=(70, 72, 74), width=int(.5 * K))
        d.rectangle([q * K for q in (x - 11, y(-22), x - 4.5, y(-18))], fill=(60, 62, 64))
    for deg, s in ((-46, "OFF"), (-20, "IDLE"), (38, "FLY")):
        d.text((w / 2 * K, y(deg) * K), s, font=art.font(6.2 * K), fill=art.INK, anchor="mm")
        for q in (-1, 1):
            d.line([v * K for v in (w / 2 + q * 12, y(deg), w / 2 + q * 18, y(deg))], fill=art.INK, width=int(.6 * K))
    d.text((w / 2 * K, y(9) * K), "ENG POWER CONT", font=art.font(3.6 * K), fill=art.INK, anchor="mm")
    return art.small(im)


def drum(g, m):
    """A half round housing across the middle column; its shaft carries the levers."""
    g.mx, g.item = m, 0
    u = UV["quadrant"]; n = 18
    ang = [math.radians(SPAN[0] + (SPAN[1] - SPAN[0]) * k / n) for k in range(n + 1)]
    pt = lambda x, a, r=R: (x, -r * math.sin(a), SHAFT + r * math.cos(a))      # noqa: E731  +a = forward (down the panel)
    v = [pt(x, a) for a in ang for x in (-58, 58)]
    uv = [(u[0] if x < 0 else u[2], u[1] + (u[3] - u[1]) * k / n) for k in range(n + 1) for x in (-1, 1)]
    g.add(v, [(2 * k + 1, 2 * k, 2 * k + 2, 2 * k + 3) for k in range(n)], "Pic_UPPER", 40, uv)
    for s in (-1, 1):                                       # end cheeks, a little larger, then the selectors' plates
        for x0, x1, r in ((58, 62, R + 3), (62, 86, R - 14), (86, 89, R - 10)):
            ring = lambda x: [pt(s * x, math.radians(-90 + 180 * k / 14), r) for k in range(15)]      # noqa: E731
            g.loft([ring(x0), ring(x1)], "Pit", 30, (True, True), flip=s > 0)


def pcl(g, p, i, m):
    k = 1 if i["id"].endswith("1") else 2
    s = -1 if k == 1 else 1
    g.item = record(i, p, m, (0, 0, SHAFT), 26, deg=list(i["swing"]), ax="x", grab=[0, 0, 132])
    g.box((0, 0, SHAFT + 82), (5, 13, 52), "DarkSteel", 1)
    g.loft([[(x * a, y * b, z) for x, y in ((-1, -.7), (-.7, -1), (.7, -1), (1, -.7), (1, .7), (.7, 1), (-.7, 1), (-1, .7))] for z, a, b in ((104, 6, 9), (110, 9, 12), (128, 10, 13), (146, 9.5, 12), (152, 6, 8))], "KnobBlack", 40)
    g.quad((0, -13.05, 128), 11, 34, "Picture", UV[f"pcl{k}"], up=(0, 0, -1), right=(1, 0, 0))
    # the starter button on the grip's inboard side
    g.mx = m @ move(-s * 10, 0, 134) @ turn((0, 1, 0), -s * 90)
    g.lathe([(5.4, -1), (5.4, 1.4), (4.4, 2)], "DarkSteel", seg=12); g.lathe([(3.4, 1), (3.4, 3.4), (2.6, 4)], "Red", seg=10)
    g.mx = m
    record(dict(id=f"starter{k}", kind="spot", name=f"NO. {k} ENG STARTER button, on the lever: press", start=0, pos=["OFF", "START"]), None, m, (-s * 14, 0, 134), 9, on=i["id"])


def fsel(g, p, i, m):
    s = -1 if i["id"].endswith("1") else 1
    g.item = record(i, p, m, (0, 0, SHAFT), 20, deg=list(i["swing"]), ax="x", grab=[0, 0, 86])
    g.box((s * 5, 0, SHAFT + 40), (4, 10, 70), "DarkSteel", 1)
    g.lathe([(3, 72), (9.5, 76), (13, 85), (9.5, 94), (3, 98)], "Ball", (s * 5, 0, 0), seg=16, smooth=70)


LOOKS.update(pcl=pcl, fsel=fsel)


# --- what the panels stand on ------------------------------------------------------------------------------------
def main_panel(g):
    """The one big plate behind the instruments: its outline as tools/hawk drew it."""
    g.mx, g.item = kit.np.eye(4), 0
    w, h = L.PW, L.PH
    lo = -h / 2
    out = [(-w / 2, lo + .055), (-.50, lo + .055), (-.38, lo + .045), (-.27, lo + .012), (-.24, lo), (.24, lo), (.27, lo + .012), (.38, lo + .045), (.50, lo + .055), (w / 2, lo + .055), (w / 2, h / 2 - .06), (w / 2 - .05, h / 2), (-w / 2 + .05, h / 2), (-w / 2, h / 2 - .06)]
    g.mx = move(*L.PC) @ turn((1, 0, 0), 81)
    g.prism(out, -.10, 0, "Pit", bottom=True)
    g.tube([(u, v, .003) for u, v in out[:10]], .011, "PitDark", 8)


def console(g):
    g.mx, g.item = kit.np.eye(4), 0
    side = [L.P0, L.P1, L.P2, (L.P2[0], .24), (1.08, .24), (1.02, .45)]
    rings = [[L.D(x, y, s * .243) for x, y in side] for s in (-1, 1)]
    g.loft(rings, "Pit", 0)
    for s in (-1, 1):                                       # its rounded edges
        g.tube([L.D(x, y + .001, s * .240) for x, y in (L.P0, L.P1, L.P2)], .005, "PitDark", 6)
    for a, b in (((1.055 + .0, .6), (1.33, .475)), ((1.33, .475), (1.988, .445))):      # fasteners down the rails
        for k in range(7):
            t = (k + .5) / 7
            for s in (-1, -.336, .332, 1):
                x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
                c = L.D(x, y + .0005, s * .2365)
                g.lathe([(.0036, 0), (.0036, .002), (.0024, .0032)], "DarkSteel", c, 8)
    # the black cover over the unused end
    q = L.con("tail", "l", 700, 250, w=465, lift=.004)
    L.sheet_drop()
    g.mx = frame(q); g.box((232, -125, -2), (464, 248, 4), "PitDark", 1.5)
    g.mx = kit.np.eye(4)


def overhead(g):
    g.mx, g.item = kit.np.eye(4), 0
    w = L.OW / 2000
    lo = [(-w, *L.FRONT[1:]), (w, *L.FRONT[1:]), (w, *L.AFT[1:]), (-w, *L.AFT[1:])]
    a, b = L.D(1.53, 1.70), L.D(2.022, 1.775)
    up = [(-w, *a[1:]), (w, *a[1:]), (w, *b[1:]), (-w, *b[1:])]
    v = lo + up
    g.add(v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], "Pit", 0)
    drum(g, frame(L.QUAD) @ move(90, -34, 0))


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .62
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris; main_panel(g); console(g); overhead(g); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/uh60", f"{ROOT}/data/cockpits/full/uh60.json", cell=.16)


if __name__ == "__main__":
    main()

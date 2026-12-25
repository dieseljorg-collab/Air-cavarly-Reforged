"""Build the F-15C's full cockpit from f15_layout.py.

    python build_f15.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/f15.glb, models/pits/f15.png and data/cockpits/full/f15.json. It takes the place of the
node F15_Pit of models/f15.glb (the plain cockpit that everyone but the player keeps), so coaming, consoles,
seat, stick and throttles are here too; the walls and the head-up display's glass stay that model's.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import f15_layout as L
import jet_parts as P
import kit
from f15_layout import D
from geo import inset, move, turn
from jet_parts import cap, flat, slab
from kit import KINDS, LOOKS, MATS, SHELL, picture, record

kit.start(L.LIGHTS, 4096)
art.RES = 3.5
kit.SOFTEN = .3
P.use(D)
MATS["PitLight"] = ("body", (176, 180, 180), .7, 0, SHELL)           # the lower panel's light grey


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def pane(g, p, i, m):
    """The radar display's five-cornered glass. `area`: the part of it, x0 y0 x1 y1, where the picture stands."""
    a, R, pts = i["area"], i["region"], i["shape"][::-1]
    spot = lambda x, y: (R[0] + (R[2] - R[0]) * min(max((x - a[0]) / (a[2] - a[0]), .002), .998), R[1] + (R[3] - R[1]) * min(max((a[3] - y) / (a[3] - a[1]), .002), .998))      # noqa: E731
    big = inset(pts, -5)
    g.loft([[(*q, 0) for q in big], [(*q, 5) for q in big], [(*q, 5) for q in pts], [(*q, .3) for q in pts]], "Bezel", 30, (False, False))
    g.prism(pts, 0, .3, "Void")
    x0, y0, x1, y1 = a
    g.add([(x0, y0, .6), (x1, y0, .6), (x1, y1, .6), (x0, y1, .6)], [(0, 1, 2, 3)], "Screen", 0, [spot(x0, y0), spot(x1, y0), spot(x1, y1), spot(x0, y1)])
    record(dict(i, kind="screen"), p, m, (0, 0, 0), 50)


def throttles(g, p, i, m):
    """One of the two throttles: they stand side by side, the grips leaning towards each other. It slides forward."""
    m = m @ turn((0, 0, 1), 90)                        # its own x runs forward, y to port
    g.mx = m
    out = 1 if i["e"] == 1 else -1
    g.box((55, 0, .3), (186, 6, .8), "Void")
    g.item = record(dict(i, kind="throttle"), p, m, (0, 0, 0), 24, travel=i["travel"], grab=[0, 0, 82])
    g.tube([(0, 0, -10), (0, 0, 46), (2, 0, 72)], 6.5, "DarkSteel", 10)
    ring = lambda y, a, b, z, x=0: [(x + c * a, out * y, z + q * b) for c, q in ((-1, -.5), (-.55, -1), (.5, -1), (1, -.45), (1, .4), (.5, 1), (-.4, 1), (-1, .5))]        # noqa: E731
    w = 1 if out > 0 else 0
    rows = [ring(-9, 17, 11, 80), ring(-6.5, 24, 17, 81), ring(2, 27, 20, 83), ring(14 + 12 * w, 26, 19, 82, -2), ring(18 + 15 * w, 20, 14, 80, -3), ring(19 + 16 * w, 12, 8, 80, -3)]
    g.loft(rows, "PitDark", 50, flip=out < 0)
    g.box((13, 0, 52), (22, 7, 7), "DarkSteel", 1); g.box((25, 0, 54), (6, 15, 26), "Orange", 2)          # the fingerlift, under the front of the grip
    if w:                                                                             # antenna wheel, radio switch
        g.lathe([(8, -3), (9, -2), (9, 2), (8, 3)], "KnobGrey", (22, 20, 84), 16, axis="y", cap=(True, True))
        g.lathe([(4.5, 0), (4.5, 7), (3, 8)], "KnobGrey", (-6, 14, 100), 10); g.box((8, 0, 103), (12, 7, 7), "Steel", 1.5)
    else:                                                                             # weapon, speed brake, radar cursor
        g.lathe([(6, 0), (6, 4), (3, 9)], "KnobGrey", (10, -10, 101), 12); g.box((-8, -11, 104), (14, 7, 8), "KnobGrey", 1.5); g.lathe([(4.5, 0), (4.5, 6)], "Red", (22, 2, 98), 10)


def canh(g, p, i, m):
    """The canopy handle: a grey crank with a yellow knob that swings along the wall."""
    g.lathe([(13, 0), (13, 5), (10, 8)], "DarkSteel", seg=20)
    g.item = record(i, p, m, (0, 0, 6), 26, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 62])
    g.box((0, 0, 28), (6, 14, 44), "Steel", 1.5); g.box((0, 0, 58), (18, 24, 17), "Orange", 5)


def striped(g, p, i, m):
    """A pull handle in yellow and black: hands off, except in an emergency."""
    along = i.get("across")
    g.lathe([(5, 0), (5, 2.5)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 0), 18, slide_out=i["travel"])
    g.tube([(0, 0, -34), (0, 0, 12)], 2.2, "Steel", 8)
    if not along:
        g.mx = m @ turn((0, 0, 1), 90)
    for k in range(5):
        g.box((-14 + 7 * k, 0, 14), (7, 9, 9), "Black" if k % 2 else "Orange", 0)


def pin(g, p, i, m):
    """A round knob on a rod, to pull."""
    g.item = record(i, p, m, (0, 0, 0), 12, slide_out=i["travel"])
    g.tube([(0, 0, -20), (0, 0, 6)], 2.5, "Steel", 8); g.lathe([(7, 4), (9, 7), (9, 12), (7, 14)], "KnobGrey", seg=18)


def jfsh(g, p, i, m):
    """The starter's handle: a grey tee."""
    g.lathe([(6, 0), (6, 3)], "DarkSteel", seg=14)
    g.item = record(i, p, m, (0, 0, 0), 20, slide_out=i["travel"])
    g.tube([(0, 0, -45), (0, 0, 14)], 3, "Steel", 8); g.box((0, 0, 17), (40, 11, 11), "KnobGrey", 3)


KINDS.update(pane=pane, throttles=throttles)
LOOKS.update(canh=canh, striped=striped, pin=pin, jfsh=jfsh)


def pt(u, v, lift=0.0):
    k = L.on(u, v, lift)
    return L.X0 - k[1], k[2] - L.GROUND


# --- what everything stands on ----------------------------------------------------------------------------------------------
BELL = [(-404, -62), (-402, 30), (-398, 84), (-352, 104), (-300, 140), (-240, 192), (-168, 244), (-134, 276), (0, 279), (138, 276), (182, 246), (256, 186), (312, 132), (362, 92), (398, 58), (402, 30), (404, -62)]


def main_panel(g):
    plate = move(*L.on(0, 0)) @ turn((1, 0, 0), 90 - math.degrees(L.LEAN)) @ kit.np.diag([.001, .001, .001, 1])
    low = [(-466, -60), (-466, -320), (-238, -320), (-238, -216), (-99, -216), (-99, -414), (99, -414), (99, -216), (238, -216), (238, -320), (466, -320), (466, -60), (402, -56), (402, 8), (-402, 8), (-402, -56)]
    g.mx = plate
    g.prism(low, -16, 0, "PitLight", bevel=1)
    g.prism([(-402, 6)] + [(402, 6)] + BELL[1:-1][::-1], -18, -2, "PitDark")
    for u, v in ((-374, -4), (-374, -100), (-374, -196), (-170, 2), (-170, -206), (-95, -205), (95, -206), (108, 2), (186, 0), (374, -4), (374, -100), (374, -140), (250, -207), (-430, -90), (-430, -190), (430, -90), (430, -140)):
        g.lathe([(3.4, 0), (3.4, 1.2), (2.4, 2)], "DarkSteel", (u, v, 0), 8)
    flat()
    # the pedestal's sides and the wells for the legs
    slab([pt(0, -217, -.002), pt(0, -412, -.002), (4.60, .42), (4.10, .42), (4.12, .70)], -.099, .099, "PitLight")
    for s in (-1, 1):
        slab([pt(0, -40, -.02), pt(0, -320, -.004), (4.60, .42), (3.70, .42), (3.70, .90)], s * .238, s * .246, "PitDark")
    g.box(D(3.72, .70, 0), (.80, .012, .50), "PitDark")
    g.box(D(4.10, .89, 0), (.80, .80, .012), "PitDark")


def coaming(g):
    """The glare shield: a hood that follows the panel's bell shape, and falls forward to the foot of the windscreen."""
    n = len(BELL)
    out = inset(BELL[::-1], -11)[::-1]
    out[0], out[-1] = (-410, -62), (410, -62)
    deep = [.050 + .026 * min(1, max(0, (v + 62) / 200)) for u, v in BELL]
    row = lambda pts, lift: [L.on(u, v, f if (f := lift(k)) is not None else 0) for k, (u, v) in enumerate(pts)]       # noqa: E731
    mid = [((a + c) / 2, (b + d) / 2) for (a, b), (c, d) in zip(BELL, out)]
    rows = [row(BELL, lambda k: -.004), row(BELL, lambda k: deep[k]), row(mid, lambda k: deep[k] + .005), row(out, lambda k: deep[k]), row(out, lambda k: -.03)]
    for x, wide, high in ((4.18, .90, .60), (3.92, .72, .22), (3.66, .50, .03)):
        rows.append([D(x, 1.0 + max(p[2] - L.GROUND - 1.0, -.05) * high, p[0] * wide) for p in row(out, lambda k: 0)])
    v = [p for r in rows for p in r]
    f = [(k * n + i, k * n + i + 1, (k + 1) * n + i + 1, (k + 1) * n + i) for k in range(len(rows) - 1) for i in range(n - 1)]
    g.add(v, f, "Coaming", 35)
    # the head-up display: its box in the hood, the lens, the glass's frame (the glass itself is the aircraft's)
    bx = lambda x, y0, y1, w0, w1: (x, [(-w1, y1), (w1, y1), (w0, y0), (-w0, y0)])       # noqa: E731
    P.ring_loft([bx(4.16, 1.14, 1.19, .06, .055), bx(4.28, 1.20, 1.284, .092, .080), bx(4.44, 1.262, 1.286, .092, .084), bx(4.50, 1.268, 1.286, .092, .084), bx(4.52, 1.272, 1.282, .088, .080)], "Black", 20)
    c = D(4.42, 1.296, 0)
    g.lathe([(.062, -.02), (.062, 0), (.056, .003), (.054, .001)], "DarkSteel", c, 28); g.lathe([(.054, .0015), (.0, .006)], "Void", c, 28)
    (xt, yt), (xb, yb), hw = ((4.57, 1.555), (4.42, 1.305), .125)                 # tools/jets/office.py hud()
    at = lambda u, q: D(xb + (xt - xb) * q, yb + (yt - yb) * q, u)       # noqa: E731
    m = 7
    top = [(hw - .035 + .035 * math.sin(a / (m - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (m - 1) * math.pi / 2))) for a in range(m)]
    rim = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q) for u, q in rim], .0036, "Black", 8)
    for s in (-1, 1):                                                            # the two arms that carry the glass
        g.loft([[tuple(kit.np.array(at(s * (hw + .004 + d), q)) + kit.np.array((0, f, 0))) for d, f in ((-.004, .020 * w), (.004, .020 * w), (.004, -.010), (-.004, -.010))] for q, w in ((-.08, 1.5), (.05, 1.3), (.35, .8), (.62, .3))], "Black", 30)
        g.tube([D(4.46, 1.262, s * .078), D(4.43, 1.275, s * .110), at(s * (hw + .003), -.04)], .011, "Black", 8)


def arch(g):
    """Feet that hold the lamps and the compass to the windscreen's frame."""
    for p in L.PANELS:
        if p["id"] in ("compp", "arl", "lsl"):
            g.mx = kit.frame(p)
            g.box((p["w"] / 2, -3, -p["thick"] - 6), (p["w"] * .5, 12, 16), "Black", 2)
            flat()


def consoles(g):
    f, x1 = .42, L.CEND
    for s in (-1, 1):
        a, b = s * L.INNER, s * L.EDGE
        slab([(4.604, .672), (4.628, L.CY), (x1, L.CY), (x1, f), (4.604, f)], a, b, "PitDark")
        g.tube([D(4.604, .672, a), D(4.628, L.CY, a), D(x1, L.CY, a)], .004, "PitDark", 8)
        g.tube([D(4.42, 1.000, s * .408), D(4.9, 1.042, s * .421), D(5.4, 1.094, s * .423), D(5.9, 1.134, s * .419)], .014, "Black", 8)       # the canopy sill's pad
        for x in (4.75, 5.05, 5.35, 5.6):
            g.lathe([(.0045, 0), (.0045, .002), (.003, .003)], "DarkSteel", D(x, .62, a - s * .0005), 8, axis="x", cap=(True, True))
    g.box(D(4.70, .45, 0), (.80, 2.0, .02), "Floor")
    for s in (-1, 1):                                                            # rudder pedals: a plate in a frame
        g.mx = move(*D(4.06, .64, s * .168)) @ turn((1, 0, 0), 68)
        g.box((0, 0, 0), (.095, .150, .010), "DarkSteel", .003); g.box((0, 0, .008), (.070, .110, .006), "PitDark", .002)
        for q in range(5):
            g.box((0, -.044 + q * .022, .012), (.066, .005, .003), "Steel")
        flat()
        g.tube([D(4.07, .57, s * .168), D(4.03, .47, s * .168)], .010, "DarkSteel", 8)


def behind(g):
    """The deck behind the seat, under the after part of the canopy, with the canopy's strut and black boxes."""
    slab([(5.70, 1.02), (7.30, 1.14), (7.30, .50), (5.70, .46)], -.402, .402, "PitDark")
    for x, s, w, d, h in ((5.98, -.20, .26, .36, .10), (5.98, .18, .22, .30, .08), (6.45, 0, .46, .42, .07), (6.95, 0, .34, .30, .05)):
        g.box(D(x, 1.02 + (x - 5.70) * .075 + h / 2, s), (w, d, h), "Black", .012)
    for s in (-1, 1):
        slab([(5.52, .55), (5.68, .58), (5.78, 1.62), (5.72, 1.62)], s * .11, s * .13, "PitDark")                 # the seat's rails


def stick(g):
    """The control stick: a pistol grip on a bent tube out of a rubber boot. It follows the pilot's hand."""
    x = 4.80
    g.lathe([(.078, .0), (.074, .012), (.052, .035), (.056, .043), (.036, .062), (.040, .069), (.022, .085)], "Rubber", D(x, .46, 0), 24)
    m = move(*D(x, .47, 0)) @ kit.np.diag([.001, .001, .001, 1])
    g.mx = m
    g.item = record(dict(id="stick", kind="stick", name="Control stick"), None, m, (0, 0, 0), 30, deg=[9, 11])
    g.tube([(0, 0, 40), (0, 0, 210), (0, -8, 262), (0, -6, 300)], [15, 13, 13, 14], "DarkSteel", 12)
    g.lathe([(19, 296), (21, 299), (21, 314), (18, 318)], "Steel", (0, -6, 0), 18)
    sec = lambda z, dx, dy, a, b: [(dx + a * c * (abs(c) ** -.25 if abs(c) > .01 else 1), dy + b * k * (abs(k) ** -.25 if abs(k) > .01 else 1), z) for c, k in ((math.cos(q * math.tau / 14), math.sin(q * math.tau / 14)) for q in range(14))]      # noqa: E731
    g.loft([sec(316, 0, -6, 15, 17), sec(322, 0, -6, 20, 27), sec(332, 0, -5, 19, 25), sec(352, 0, 0, 15, 20), sec(384, 0, 4, 15, 20), sec(412, -2, 8, 17, 22), sec(428, -6, 10, 27, 25), sec(446, -8, 10, 34, 25), sec(456, -8, 10, 33, 23), sec(462, -8, 10, 27, 17)], "KnobGrey", 55)
    g.lathe([(9, 460), (9, 466), (12, 469), (12, 473), (8, 477)], "KnobBlack", (4, 14, 0), 16)              # trim
    g.lathe([(7, 459), (7, 467), (5, 469)], "Red", (-26, 12, 0), 14)                                        # the pickle button
    g.lathe([(6, 455), (6, 464), (4.5, 466)], "KnobBlack", (-9, -4, 0), 12)                                   # auto acquisition
    g.tube([(-2, 28, 424), (-2, 39, 412), (-2, 38, 396), (-2, 28, 386)], [4, 5, 5, 4], "Steel", 8)            # trigger
    g.tube([(0, -8, 330), (0, -26, 326), (0, -30, 340)], 3.2, "Steel", 8)                                     # paddle: nose wheel, autopilot off
    flat()


def seat(g):
    P.seat((1.52, .36), True)


def main():
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .6; P.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, coaming, arch, consoles, behind, stick, seat, lambda g: P.fasteners(L.PANELS)):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/f15", f"{ROOT}/data/cockpits/full/f15.json", cell=.16)


if __name__ == "__main__":
    main()

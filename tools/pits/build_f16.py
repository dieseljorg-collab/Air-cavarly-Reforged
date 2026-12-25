"""Build the F-16C's full cockpit from f16_layout.py.

    python build_f16.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/f16.glb, models/pits/f16.png and data/cockpits/full/f16.json. It takes the place of the
node F16_Pit of models/f16.glb (the plain cockpit that everyone but the player keeps), so coaming, consoles,
seat, stick and throttle are here too; the walls and the head-up display's glass stay that model's.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
from PIL import ImageDraw
import art
import f16_layout as L
import kit
from f16_layout import D
import jet_parts as jet
from geo import move, turn
from jet_parts import cap, flat, ring_loft, scale, slab
from kit import LOOKS, MATS, SHELL, UV, frame, picture, record

kit.start(L.LIGHTS, 4096)
art.RES = 3.0
kit.SOFTEN = .3
jet.use(D)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())
    picture("aoa_t", scale(24, 64, {k / 2: str(k * 5 // 2 - 10 if k % 2 == 0 else "") for k in range(0, 21, 2)}, ((4.2, 4.8, L.G_ARC), (4.8, 5.4, L.YEL), (5.4, 10, L.R_ARC))))
    picture("vvi_t", scale(24, 64, {k: str(abs(k - 5)) for k in range(11)}))
    picture("canopy_tag", art.hazard_tag(38, 12, "CANOPY JETTISON"))


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def gearh(g, p, i, m):
    """The gear handle: a wheel of a knob, black with white stripes, lit red from inside while the gear moves."""
    sw = i["swing"]
    g.box((0, 0, .5), (9, 62, 1), "Void")
    g.item = record(i, p, m, (0, 0, -16), 26, deg=[-a for a in sw], ax="x", grab=[0, 0, 62])
    g.tube([(0, 0, -16), (0, 0, 44)], 5, "Steel", 8)
    g.lathe([(16, -10), (18, -7), (18, 7), (16, 10)], "Black", (0, 0, 56), 22, axis="x", cap=(True, True))
    for x in (-4.5, 0, 4.5):
        g.lathe([(18.4, x - .8), (18.4, x + .8)], "White", (0, 0, 56), 22, axis="x", cap=(False, False))
    g.mats["GearLit"] = ("body", (255, 40, 30), .3, 0, kit.LAMP)
    g.lathe([(5, 72), (5, 75.5), (3.5, 76.5)], "GearLit", seg=12)
    kit.RECORDS[-1]["lamp"] = "GEAR_HANDLE"


def spider(g, p, i, m):
    """The canopy handle: a yellow arm that folds against the wall when locked."""
    g.lathe([(9, 0), (9, 5), (7, 7)], "DarkSteel", (0, 18, 0), 14)
    g.item = record(i, p, m, (0, 18, 6), 24, deg=list(i["swing"]), ax="z", grab=[0, -14, 14])
    g.box((0, 0, 9), (9, 44, 5), "Orange", 1.5); g.box((0, -22, 11), (17, 13, 9), "Orange", 3)


LOOKS.update(gearh=gearh, spider=spider)


# --- what everything stands on ----------------------------------------------------------------------------------------------
def pt(u, v, lift=0.0):
    k = L.on(u, v, lift)
    return 7.9 - k[1], k[2] - 1.62


def main_panel(g):
    out = [(-355, -84), (-246, -84), (-238, -70), (-94, -70), (-94, -106), (94, -106), (94, -70), (238, -70), (246, -96), (355, -96), (355, 112), (205, 230), (-205, 230), (-355, 112)]
    g.mx = move(*L.on(0, 0)) @ turn((1, 0, 0), 90 - math.degrees(L.LEAN)) @ kit.np.diag([.001, .001, .001, 1])
    g.prism(out, -14, 0, "Pit", bevel=1)
    for u, v in ((-243, 70), (243, 88), (-243, -78), (243, -88), (-92, 92), (92, 88), (-300, 112), (300, 112), (-340, -80), (340, -92)):
        g.lathe([(3.4, 0), (3.4, 1.2), (2.4, 2)], "DarkSteel", (u, v, 0), 8)
    flat()
    lo = L.PANELS[[p["id"] for p in L.PANELS].index("pedl")]
    t = math.radians(lo["tilt"]); e = .146
    top = L.on(0, -104, L.PROUD)
    end = (7.9 - top[1] + e * math.cos(t), top[2] - 1.62 - e * math.sin(t))
    k = .006
    slab([pt(0, 66, -.004), pt(0, 66, L.PROUD - k), pt(0, -104, L.PROUD - k), (end[0] - k * .7, end[1] - k * .7), (end[0] + .012, end[1] - .004), (end[0] + .012, end[1] - .02), (3.10, .19), (2.98, .19), pt(0, -106, -.01)], -.092, .092, "Pit")
    slab([(3.075, .34), (3.115, .33), (3.10, .19), (3.0, .19)], -.075, .075, "PitDark")


def bulkhead(g):
    """The dark end of the leg wells."""
    g.box(D(2.965, .36, 0), (.76, .012, .40), "PitDark")


def coaming(g):
    """The glare shield: level in the middle, falling away to the canopy rails, with the display unit on it."""
    def sec(x, a, b, y0, y1, th=.018):
        top = [(-b, y1), (-a, y0), (-a * .5, y0 + .003), (a * .5, y0 + .003), (a, y0), (b, y1)]
        return x, top + [(b - .004, y1 - th), (a, y0 - th), (-a, y0 - th), (-b + .004, y1 - th)]
    ring_loft([sec(2.56, .10, .15, .845, .805), sec(2.72, .16, .25, .862, .800), sec(2.86, .19, .335, .870, .765), sec(2.975, .206, .372, .866, .738), sec(2.986, .204, .369, .860, .734, .008)], "Coaming", 25)
    box = lambda x, s, y0, y1, w0, w1: (x, [(s - w1, y1), (s + w1, y1), (s + w0, y0), (s - w0, y0)])       # noqa: E731
    ring_loft([box(2.66, 0, .85, .888, .055, .05), box(2.78, 0, .85, .934, .086, .075), box(3.0, 0, .85, .926, .086, .078), box(3.03, 0, .858, .916, .082, .075)], "Black", 20)
    # the video camera and the lens under the glass
    g.lathe([(.058, -.02), (.058, 0), (.052, .003), (.050, .001)], "DarkSteel", D(2.90, .938, 0), 28); g.lathe([(.050, .0015), (.0, .006)], "Void", D(2.90, .938, 0), 28)
    (xt, yt), (xb, yb), hw = ((3.05, 1.195), (2.90, .945), .115)                 # tools/jets/f16.py HUD
    at = lambda u, q: D(xb + (xt - xb) * q, yb + (yt - yb) * q, u)       # noqa: E731
    n = 7
    top = [(hw - .035 + .035 * math.sin(a / (n - 1) * math.pi / 2), 1 - .14 * (1 - math.cos(a / (n - 1) * math.pi / 2))) for a in range(n)]
    rim = [(hw, .0), (hw, .45)] + top[::-1] + [(-u, q) for u, q in top] + [(-hw, .45), (-hw, 0)]
    g.tube([at(u, q) for u, q in rim], .0042, "Black", 8)
    for s in (-1, 1):                                                            # the two arms that carry the glass
        g.loft([[tuple(kit.np.array(at(s * (hw + .004 + d), q)) + kit.np.array((0, f, 0))) for d, f in ((-.004, .022 * w), (.004, .022 * w), (.004, -.012), (-.004, -.012))] for q, w in ((-.10, 1.5), (.05, 1.3), (.35, .8), (.62, .3))], "Black", 30, flip=False)
        g.tube([D(2.94, .872, s * .07), D(2.915, .90, s * .10), at(s * (hw + .003), -.05)], .012, "Black", 8)
        slab([(2.94, .86), (2.985, .86), (2.985, .90), (2.955, .92)], s * .152 - .010, s * .152 + .010, "Black")     # the indexers' feet


def consoles(g):
    f = .185
    for s in (-1, 1):
        a, b = s * L.INNER, s * (L.EDGE + .004)
        slab([L.AX0, L.AX1, (4.13, L.CY), (4.13, f), (3.0, f), (3.0, .53)], a, b, "Pit")
        # a rounded edge along the inner side, and the grey step the panels lie on
        g.tube([D(L.AX0[0], L.AX0[1], a), D(L.AX1[0], L.AX1[1], a), D(4.13, L.CY, a)], .005, "Pit", 8)
        g.tube([D(2.93, .800, s * .360), D(3.5, .828, s * .366), D(4.2, .912, s * .345)], .017, "Black", 8)              # the canopy rail's pad
        for x in (3.10, 3.45, 3.80, 4.05):
            g.lathe([(.0045, 0), (.0045, .002), (.003, .003)], "DarkSteel", D(x, .36, a - s * .0005), 8, axis="x", cap=(True, True))
    g.box(D(3.55, .175, 0), (.46, 1.2, .02), "Floor")
    for s in (-1, 1):                                                            # rudder pedals: a plate in a frame
        g.mx = move(*D(2.985, .34, s * .150)) @ turn((1, 0, 0), 66)
        g.box((0, 0, 0), (.085, .125, .010), "DarkSteel", .003); g.box((0, 0, .008), (.060, .090, .006), "PitDark", .002)
        for q in range(4):
            g.box((0, -.036 + q * .024, .012), (.056, .005, .003), "Steel")
        flat()
        g.tube([D(2.99, .28, s * .150), D(2.95, .20, s * .150)], .009, "DarkSteel", 8)


def walls(g):
    """The side walls from the consoles up to the canopy's rail: painted plates with ribs, bolts and the canopy's hook
    slots, and to starboard the utility light on its coiled cord."""
    half = lambda x: float(kit.np.interp(x, (2.9, 3.0, 3.8, 4.45), (.351, .374, .374, .336)))      # just inside tools/jets/f16.py's cut           # noqa: E731
    rail = lambda x: float(kit.np.interp(x, (2.93, 3.5, 4.2), (.800, .828, .912)))                                  # noqa: E731
    xs = [2.94, 3.0, 3.2, 3.4, 3.6, 3.8, 4.0, 4.13]
    for s in (-1, 1):
        def strip(rows, mat):
            pts = [D(*p) for r in rows for p in r]; n = len(rows[0])
            g.add(pts, [((i * n + k, i * n + k + 1, (i + 1) * n + k + 1, (i + 1) * n + k) if s < 0 else (i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1)) for i in range(len(rows) - 1) for k in range(n - 1)], mat, 0)
        strip([[(x, y, s * w) for y, w in ((.41, .4235), (.622, .4235), (.6225, half(x)), (rail(x) + .012, half(x)))] for x in xs[1:]], "Pit")
        for x0, x1, y0, y1, a in ((2.992, 2.998, .38, .624, .4235), (2.930, 2.936, .58, .735, .358)):                 # ahead, beside the panel
            g.box(D((x0 + x1) / 2, (y0 + y1) / 2, s * (a + .29) / 2), (a - .29, x1 - x0, y1 - y0), "Pit")
        for x in (3.10, 3.42, 3.74, 4.06):                                       # ribs with their bolts
            h, y0, y1 = half(x) - .003, .640, rail(x) - .012
            g.box(D(x, (y0 + y1) / 2, s * h), (.006, .030, y1 - y0), "PitDark", .002)
            for y in (y0 + .02, (y0 + y1) / 2, y1 - .02):
                g.lathe([(.0045, 0), (.0045, .002), (.003, .003)], "DarkSteel", D(x, y, s * (h - .003)), 8, axis="x", cap=(True, True)) if s < 0 else g.lathe([(.003, -.003), (.0045, -.002), (.0045, 0)], "DarkSteel", D(x, y, s * (h - .003)), 8, axis="x", cap=(True, True))
        for x in (3.26, 3.58, 3.90):                                             # where the canopy's hooks go in
            g.box(D(x, rail(x) - .040, s * (half(x) - .001)), (.004, .074, .030), "DarkSteel", .001); g.box(D(x, rail(x) - .040, s * (half(x) - .0025)), (.003, .052, .012), "Void")
        g.tube([D(x, .634, s * (half(x) - .008)) for x in xs[1:]], .005, "Black", 6)                                       # a wire bundle on the ledge
    # the utility light in its clip
    x, h = 3.66, half(3.66)
    g.box(D(x, .706, h - .006), (.012, .034, .030), "DarkSteel", .002)
    g.tube([D(x + .034, .706, h - .026), D(x - .030, .706, h - .026)], .0125, "Black", 12); g.tube([D(x - .030, .706, h - .026), D(x - .040, .706, h - .026)], .0145, "KnobGrey", 12)
    n = 46
    g.tube([D(x + .036 + .11 * k / n, .706 - .050 * math.sin(math.pi * .5 * k / n) + .006 * math.sin(k * 1.9), h - .020 + .006 * math.cos(k * 1.9)) for k in range(n + 1)], .0018, "Black", 5)


def stick(g):
    """The side stick on its housing: it only feels the hand's force and hardly moves."""
    x, s = 3.425, .318
    g.mx = move(*D(x, L.CY, s)) @ kit.np.diag([.001, .001, .001, 1])
    g.prism([(-68, -58), (-54, -70), (54, -70), (68, -58), (68, 58), (54, 70), (-54, 70), (-68, 58)], 0, 34, "Pit", bevel=3)
    g.lathe([(40, 34), (40, 40), (35, 44), (35, 58), (38, 60), (38, 66), (31, 72), (24, 76)], "KnobGrey", (0, 0, 0), 28, cap=(False, True))
    g.lathe([(27, 72), (23, 80), (25, 84), (20, 92), (21, 96), (17, 104)], "Rubber", (0, 0, 0), 20, cap=(False, True))
    for a in range(8):
        q = a * math.tau / 8; g.lathe([(3, 66), (3, 68.5)], "DarkSteel", (34 * math.cos(q), 34 * math.sin(q), 0), 6)
    # the grip, leaning a little forward and inboard, its flat palm rest at the foot
    sec = lambda z, dx, dy, a, b: [(dx + a * c * (abs(c) ** -.25 if abs(c) > .01 else 1), dy + b * k * (abs(k) ** -.25 if abs(k) > .01 else 1), z) for c, k in ((math.cos(q * math.tau / 14), math.sin(q * math.tau / 14)) for q in range(14))]      # noqa: E731
    g.loft([sec(98, 0, 0, 17, 20), sec(106, 0, -4, 24, 32), sec(113, 0, -6, 25, 34), sec(120, 0, 0, 19, 24), sec(150, -3, 6, 17, 22), sec(185, -7, 12, 18, 23), sec(214, -11, 17, 21, 25), sec(238, -13, 20, 25, 26), sec(256, -14, 21, 25, 25), sec(263, -14, 21, 19, 19)], "Black", 55)
    g.lathe([(9, 262), (9, 268), (12, 271), (12, 275), (8, 279)], "KnobGrey", (-6, 27, 0), 16)              # trim
    g.lathe([(7, 261), (7, 270), (5, 272)], "Red", (-29, 22, 0), 14)                                        # the pickle button
    for z, r, mt in ((246, 6.5, "KnobGrey"), (226, 6, "KnobGrey")):
        g.lathe([(r, -10), (r, -4), (r * .7, 0)], mt, (-14 + (z - 236) * .3, -2 - (2 if z > 240 else 4), z), 12, axis="y")
    g.tube([(-10, 40, 236), (-9, 50, 224), (-7, 49, 208), (-6, 40, 200)], [4, 5, 5, 4], "DarkSteel", 8)      # trigger
    flat()


def rest(g):
    """The arm rest on the starboard wall."""
    slab([(3.64, .545), (3.90, .555), (3.90, .583), (3.86, .592), (3.68, .582), (3.64, .570)], .372, .418, "Black", 30)


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .6
    jet.begin(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, bulkhead, coaming, consoles, walls, stick, rest):
        flat(); part(g)
    flat(); jet.seat(); flat(); jet.fasteners(L.PANELS, ("wall_l",))
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/f16", f"{ROOT}/data/cockpits/full/f16.json", cell=.16)


if __name__ == "__main__":
    main()

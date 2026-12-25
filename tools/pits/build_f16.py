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
from geo import move, turn
from kit import KINDS, LOOKS, MATS, SHELL, UV, frame, picture, record

kit.start(L.LIGHTS, 4096)
art.RES = 3.0
kit.SOFTEN = .3
MATS["Pit"] = ("body", (112, 118, 121), .72, 0, SHELL)               # dark gull grey
MATS["PitDark"] = ("body", (74, 78, 80), .65, 0, SHELL)
MATS["Coaming"] = ("body", (58, 59, 60), .95, 0, SHELL)
MATS["Steel"] = ("body", (200, 198, 190), .34, .3, 0)
MATS["DarkSteel"] = ("body", (100, 100, 98), .45, .3, 0)
MATS["KnobBlack"] = ("body", (58, 58, 60), .42, 0, 0)
MATS["KnobGrey"] = ("body", (116, 118, 118), .5, 0, 0)
MATS["Black"] = ("body", (78, 78, 80), .55, 0, SHELL)
MATS["Bezel"] = ("body", (40, 40, 42), .4, 0, 0)
MATS["Cushion"] = ("body", (112, 118, 100), .95, 0, SHELL)
MATS["Orange"] = ("body", (240, 176, 30), .5, 0, SHELL)

UNIT = 26.0                              # mm of scale for one step of a moving tape's reading


def scale(w, h, words, colours=()):
    """A moving tape's whole scale, ten steps long, its smallest value at the bottom. words: step -> number."""
    H = UNIT * 10 + h
    im = art.sprite(w, H, 5.0, (15, 15, 16)); d = ImageDraw.Draw(im); K = 5.0 * art.SS
    y = lambda q: (H - h / 2 - q * UNIT) * K        # noqa: E731
    for a, b, c in colours:
        d.rectangle((0, y(b), 4.5 * K, y(a)), fill=c)
    q = 0.0
    while q <= 10.001:
        big = abs(q * 2 - round(q * 2)) < 1e-6
        d.line((0, y(q), (8 if big else 5) * K, y(q)), fill=(240, 240, 232), width=int(.7 * K)); q += .1
    for q, s in words.items():
        d.text((15.5 * K, y(q)), s, font=art.font(7.4 * K), fill=(240, 240, 232), anchor="mm")
    return art.small(im)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())
    picture("aoa_t", scale(24, 64, {k / 2: str(k * 5 // 2 - 10 if k % 2 == 0 else "") for k in range(0, 21, 2)}, ((4.2, 4.8, L.G_ARC), (4.8, 5.4, L.YEL), (5.4, 10, L.R_ARC))))
    picture("vvi_t", scale(24, 64, {k: str(abs(k - 5)) for k in range(11)}))
    picture("canopy_tag", art.hazard_tag(38, 12, "CANOPY JETTISON"))


# --- parts only this cockpit has ----------------------------------------------------------------------------------------
def vtape(g, p, i, m):
    """An instrument whose scale runs past a line across its window."""
    w, h, u = i["w"], i["h"], UV[i["id"]]
    H = UNIT * 10 + h
    for s in (-1, 1):
        g.box((s * (w / 2 + 1.2), 0, 1.3), (2.4, h + 5, 2.6), "Bezel"); g.box((0, s * (h / 2 + 1.2), 1.3), (w, 2.4, 2.6), "Bezel")
    dv = (u[3] - u[1]) / H
    g.item = record(dict(i, kind="drum", place=0), p, m, (0, 0, 0), h / 2, dv=round(-UNIT * dv, 6))
    g.quad((0, 0, .4), w, h, "Pic_" + p["light"], (u[0], u[3] - h * dv, u[2], u[3]))
    g.item = 0
    g.box((0, 0, 1.6), (w, .9, .3), "White")


def throttle(g, p, i, m):
    """The F-16's throttle: a block of a grip, thumb switches on its inner end, on an arm out of a slot."""
    g.box((58, 0, .3), (178, 7, .8), "Void")
    g.item = record(i, p, m, (0, 0, 0), 42, travel=i["travel"], grab=[0, -34, 104])
    g.tube([(0, 0, -10), (0, 0, 60), (0, -10, 96)], 8, "DarkSteel", 10)
    ring = lambda y, a, b, z: [(x * a, y, z + q * b) for x, q in ((-1, -.45), (-.6, -1), (.55, -1), (1, -.5), (1, .45), (.6, 1), (-.45, 1), (-1, .55))]      # noqa: E731
    g.loft([ring(12, 14, 14, 100), ring(6, 21, 22, 102), ring(-30, 24, 25, 106), ring(-62, 24, 25, 108), ring(-76, 20, 20, 108), ring(-79, 12, 12, 108)], "Black", 50, flip=True)
    for x, z, r, mt in ((10, 116, 4.5, "KnobGrey"), (-8, 118, 4.5, "KnobGrey"), (0, 100, 6, "DarkSteel")):      # radar cursor, uncage, radio
        g.lathe([(r, -84), (r, -76)], mt, (x, 0, z), 10, axis="y", cap=(True, True))
    g.box((-22, -50, 122), (10, 16, 8), "KnobGrey", 2)                                                          # speed brake switch
    g.lathe([(7, -22), (7.6, -20), (7.6, 0), (7, 2)], "KnobGrey", (22, -34, 122), 14, axis="y", cap=(True, True))     # antenna wheel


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


def safety(g, p, i, m):
    """The lever that arms the ejection seat."""
    g.item = record(i, p, m, (0, -8, 0), 20, deg=[-a for a in i["swing"]], ax="z", grab=[0, 14, 10])
    g.lathe([(7, 0), (7, 5)], "DarkSteel", (0, 0, 0), 12); g.box((0, 11, 6), (8, 26, 5), "Orange", 1.5)


KINDS.update(vtape=vtape, throttle=throttle)
LOOKS.update(gearh=gearh, spider=spider, safety=safety)


# --- what everything stands on ----------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def cap(pts, mat, flip):
    """A flat outline that need not be convex, in the aircraft's own space."""
    from mathutils import Vector
    from mathutils.geometry import tessellate_polygon
    tri = tessellate_polygon([[Vector(p) for p in pts]])
    V = kit.np.array(pts); n = sum(kit.np.cross(V[k], V[(k + 1) % len(V)]) for k in range(len(V))) * (-1 if flip else 1)
    g.add(pts, [t if kit.np.dot(kit.np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]]), n) > 0 else (t[0], t[2], t[1]) for t in tri], mat, 0)


def slab(prof, s0, s1, mat, smooth=0):
    """A side view (drawing points x, y) drawn out from s0 to s1."""
    a = sum(prof[k][0] * prof[(k + 1) % len(prof)][1] - prof[(k + 1) % len(prof)][0] * prof[k][1] for k in range(len(prof)))
    if (a > 0) != (s1 > s0):
        prof = prof[::-1]
    r = [[D(x, y, s) for x, y in prof] for s in (s0, s1)]
    g.loft(r, mat, smooth, (False, False)); cap(r[0], mat, True); cap(r[1], mat, False)


def ring_loft(secs, mat, smooth=40):
    """Sections across the aircraft, each (x, [(s, y) ...]) with its points clockwise as the pilot sees them."""
    r = [[D(x, y, s) for s, y in pts] for x, pts in secs]
    g.loft(r, mat, smooth, (False, False)); cap(r[0], mat, True); cap(r[-1], mat, False)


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


def stick(g):
    """The side stick on its housing: it only feels the hand's force and hardly moves."""
    x, s = 3.425, .318
    g.mx = move(*D(x, L.CY, s)) @ kit.np.diag([.001, .001, .001, 1])
    g.prism([(-68, -58), (-54, -70), (54, -70), (68, -58), (68, 58), (54, 70), (-54, 70), (-68, 58)], 0, 34, "Pit", bevel=3)
    g.lathe([(40, 34), (40, 40), (35, 44), (35, 58), (38, 60), (38, 66), (31, 72), (24, 76)], "Steel", (0, 0, 0), 28, cap=(False, True))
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


def seat(g):
    """The ACES II: bucket, cushions, the ejection handle between the legs, belts and the head box."""
    b = lambda x, y, s, sz, mt, r=.008, tilt=0: (setattr(g, "mx", move(*D(x, y, s)) @ turn((1, 0, 0), tilt)), g.box((0, 0, 0), (sz[2], sz[0], sz[1]), mt, r), flat())      # noqa: E731
    b(3.60, .30, 0, (.46, .10, .40), "PitDark", .01, 8)
    b(3.60, .372, 0, (.42, .055, .36), "Cushion", .02, 8)
    for s in (-1, 1):
        slab([(3.36, .31), (3.36, .42), (3.44, .455), (3.87, .49), (4.00, 1.06), (4.05, 1.06), (3.90, .28)], s * .196, s * .212, "PitDark")
    b(3.89, .70, 0, (.05, .62, .36), "Cushion", .02, -14); b(3.955, .70, 0, (.07, .78, .39), "PitDark", .01, -14)
    b(4.03, 1.13, 0, (.13, .20, .27), "Black", .02, -10); b(3.965, 1.12, 0, (.035, .15, .18), "Cushion", .015, -10)
    for s in (-1, 1):
        g.tube([D(3.965, 1.02, s * .07), D(3.875, .86, s * .085), D(3.80, .60, s * .10), D(3.74, .44, s * .13)], .018, "Cloth", 6, flat=.25)
        g.lathe([(.022, 0), (.022, .008), (.016, .011)], "Steel", D(3.745, .43, s * .12), 12)
    slab([(3.49, .30), (3.49, .474), (3.57, .474), (3.57, .30)], -.223, -.197, "PitDark")                  # under the safety lever
    # the handle: a yellow loop with black bands
    loop = [D(3.375, .385, -.032), D(3.355, .435, -.040), D(3.345, .470, -.028), D(3.342, .480, 0), D(3.345, .470, .028), D(3.355, .435, .040), D(3.375, .385, .032)]
    g.tube(loop, .0085, "Orange", 8); g.box(D(3.385, .375, 0), (.10, .03, .035), "PitDark", .004)
    for s in (-1, 1):
        g.tube([D(3.353, .440, s * .0395), D(3.349, .455, s * .036)], .0090, "Black", 8)


def fasteners(g):
    """Quarter turn fasteners at the corners of every console box."""
    for p in L.PANELS:
        if p["light"] == "CONSOLE" and min(p["w"], p["h"]) > 41 and p["id"] != "wall_l":
            g.mx = frame(p)
            for u in (4, p["w"] - 4):
                for v in (4, p["h"] - 4):
                    g.lathe([(2.6, 0), (2.6, 1.1), (1.9, 1.7)], "DarkSteel", (u, -v, 0), 7)


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .6
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (main_panel, bulkhead, coaming, consoles, stick, rest, seat, fasteners):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/f16", f"{ROOT}/data/cockpits/full/f16.json", cell=.16)


if __name__ == "__main__":
    main()

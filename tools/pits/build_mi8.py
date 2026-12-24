"""Build the Mi-8MT's full cockpit from mi8_layout.py.

    python build_mi8.py               (needs bpy for its geometry library, numpy, pillow)

Writes models/pits/mi8.glb, models/pits/mi8.png and data/cockpits/full/mi8.json. It stands in the place of the
node Mi8_PitPanel of models/mi8.glb (the plain panels everyone but the player keeps) and of the pilot's
collective; coaming, seats, pedals, sticks and the gunsight stay that model's own.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import art
import kit
import mi8_layout as L
from geo import inset, move, turn
from kit import KINDS, LAMP, LOOKS, MATS, SHELL, UV, frame, picture, record

kit.start(L.LIGHTS, 4096)
art.RES = 2.8
kit.SOFTEN = .5
MATS["Teal"] = ("body", L.TEAL, .62, 0, SHELL)
MATS["Pit"] = ("body", L.GREY, .66, 0, SHELL)
MATS["PitDark"] = ("body", (44, 46, 50), .6, 0, SHELL)
MATS["Black"] = ("body", (34, 34, 36), .55, 0, SHELL)
MATS["Steel"] = ("body", (196, 194, 186), .36, .3, 0)
MATS["DarkSteel"] = ("body", (96, 98, 98), .45, .3, 0)
MATS["KnobBlack"] = ("body", (46, 46, 48), .42, 0, 0)
MATS["KnobGrey"] = ("body", (66, 67, 70), .45, 0, 0)
MATS["Bezel"] = ("body", (34, 34, 36), .4, 0, 0)
MATS["Amber"] = ("body", (226, 156, 24), .4, 0, 0)
MATS["Smoke"] = ("body", (74, 76, 80), .25, 0, 0)
MATS["Brown"] = ("body", (134, 66, 38), .4, 0, 0)


def pictures():
    picture("ball", art.ball()); picture("card", art.compass_card(420)); picture("band", art.compass_band())


# --- parts of its own ---------------------------------------------------------------------------------------------
def cover(g, p, i, m):
    """A cover hinged at its upper edge, and the switch it keeps from being touched."""
    for s in (-1, 1):
        g.box((s * 8, 15, 3), (2, 7, 6), "DarkSteel")
    g.lathe([(4, 0), (4, 2), (2.4, 3.4), (1.6, 9), (2.0, 10), (.4, 10.6)], "Steel", (0, -5, 0), seg=10)
    g.item = record(i, p, m, (0, 16, 4), 14, deg=list(i["swing"]), ax="x", grab=[0, -14, 14])
    g.loft([[(x, y + 16, z + 4) for x, y, z in ((-w, y0, 0), (w, y0, 0), (w, y0, h), (-w, y0, h))] for y0, w, h in ((1, 6.8, 4), (-6, 7.2, 12), (-26, 7.2, 13), (-35, 6.8, 8))], i["col"], 30)
    g.item = 0


def gang(g, p, i, m):
    """The bar under a row of breakers: two arms on hinges at its ends, a tab in the middle to push it up by."""
    w = i["wide"] / 2
    for s in (-1, 1):
        g.box((s * w, -1, 5), (4, 15, 10), "Black", .8)
    g.item = record(i, p, m, (0, 0, 7), 11, deg=list(i["swing"]), ax="x", grab=[0, -15, 6])
    for s in (-1, 1):
        g.box((s * (w - 3.4), -8, 7), (2, 20, 7), "KnobBlack", .4)
    g.box((0, -16, 7), (2 * w - 6, 3, 8), "KnobBlack", .6)
    g.box((0, -19, 9), (26, 6, 5), "KnobGrey", 1.2)
    g.item = 0


def stopcock(g, p, i, m):
    """A red fuel lever hanging from the roof, bent towards its own side."""
    s = i["side"]
    g.box((0, 0, 5), (16, 30, 10), "PitDark", 1.5)
    g.item = record(i, p, m, (0, 0, 9), 26, deg=list(i["swing"]), ax="x", grab=[s * 22, 0, 82])
    g.lathe([(8, -9), (8, 9)], "Steel", (0, 0, 9), seg=14, axis="x", cap=(True, True))
    g.tube([(0, 0, 9), (0, 0, 60), (s * 6, 0, 76), (s * 16, 0, 82)], 4, "Steel", 8)
    g.tube([(s * 10, 0, 80), (s * 16, 0, 82), (s * 58, 0, 84)], [6, 7.5, 7], "Red", 10)
    g.item = 0


def rbrake(g, p, i, m):
    """The rotor brake: a lever on the floor with a black grip and the catch on its end."""
    g.box((0, 0, 14), (30, 62, 28), "PitDark", 4)
    g.box((0, 0, 28.5), (8, 54, 1), "Black")
    g.item = record(i, p, m, (0, 0, 14), 34, deg=[-a for a in i["swing"]], ax="x", grab=[0, 0, 190])
    g.tube([(0, 0, 14), (0, 0, 130)], 7, "DarkSteel", 10)
    g.lathe([(10, 128), (13.5, 132), (13, 176), (14, 212), (11, 218), (.4, 219)], "KnobBlack", (0, 0, 0), seg=16, smooth=60)
    g.lathe([(5, 219), (5, 227), (3, 229)], "Steel", (0, 0, 0), seg=10)
    g.item = 0


def ecl(g, p, i, m):
    """An engine lever on the floor beside the collective, leaning forward the more it asks for."""
    g.box((0, 0, 8), (20, 96, 16), "PitDark", 2)
    g.box((0, 8, 16.4), (6, 80, .8), "Black")
    g.item = record(i, p, m, (0, 0, 2), 28, deg=[-(90 - a) for a in i["swing"]], ax="x", grab=[0, 0, 300])
    g.box((0, 0, 130), (5, 16, 250), "DarkSteel", 1)
    g.lathe([(7, -11), (11, -9), (11, 9), (7, 11)], "KnobBlack", (0, 0, 268), seg=16, axis="x", cap=(True, True))
    g.box((0, 0, 268), (13, 24, 40), "KnobBlack", 4)
    g.item = 0


def lkey(g, p, i, m):
    """A push button that is a lamp too: its coloured glass lights up."""
    r = i["d"] / 2
    g.lathe([(r + 3, 0), (r + 3, 2.4), (r + 2, 3.4), (r + .3, 3.4), (r + .3, 0)], "Steel", seg=18, cap=(False, False))
    g.item = record(dict(i, kind="button"), p, m, (0, 0, 0), r + 4, press=.003)
    nm = "Key%d_%d_%d" % i["col"]
    g.mats.setdefault(nm, ("body", i["col"], .3, 0, LAMP))
    g.lathe([(r, 0), (r, 4), (r * .8, 6), (r * .3, 7)], nm, seg=18, smooth=60)
    g.item = 0


def cross(g, p, i, m):
    """The brown four armed knob that picks a radio's channel."""
    r = i["r"]
    g.lathe([(r * .55, 0), (r * .55, 3)], "DarkSteel", seg=14)
    g.item = record(dict(i, kind="rotary"), p, m, (0, 0, 0), r + 3, deg=list(i["degs"]), ax="z")
    g.lathe([(r * .42, 3), (r * .46, 5), (r * .46, 13), (r * .34, 15.5)], "Brown", seg=18, smooth=50)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2; c, s = math.cos(a), math.sin(a)
        g.loft([[(c * d - s * w * e, s * d + c * w * e, 8 + z * t) for e, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for d, w, t in ((r * .3, r * .15, 3), (r * .8, r * .17, 3.6), (r * 1.05, r * .24, 4), (r * 1.16, r * .18, 3))], "Brown", 40)
    g.lathe([(r * .14, 15.5), (r * .14, 16.2)], "Black", seg=10)
    g.item = 0


def bird(g, p, i, m):
    """The horizon's little aeroplane: it banks in front of the ball; the scale of its bank stays still."""
    r = i["r"]; R = r * 1.7; top = R - math.sqrt(R * R - r * r) - 5.6
    ink = "Ink_" + p["light"]
    for s in (-1, 1):                                    # a mask over the lower half with the bank marks on it
        for a in (0, 15, 30, 45):
            q = math.radians(a); c, d = s * math.cos(q), -math.sin(q)
            pts = [(c * r * k - d * w, d * r * k + c * w, top + .4) for k, w in ((.84, -.6), (.97, -.6), (.97, .6), (.84, .6))]
            g.add(pts, [(0, 1, 2, 3) if (pts[1][0] - pts[0][0]) * (pts[2][1] - pts[0][1]) - (pts[1][1] - pts[0][1]) * (pts[2][0] - pts[0][0]) > 0 else (3, 2, 1, 0)], ink, 0)
    g.item = record(dict(i, kind="needle"), p, m, (0, 0, 0), r * .6)
    for s in (-1, 1):
        g.box((s * r * .46, 0, top + 1.4), (r * .62, r * .045, .7), "Amber"); g.box((s * r * .16, -r * .035, top + 1.4), (r * .04, r * .11, .7), "Amber")
    g.box((0, r * .10, top + 1.4), (r * .045, r * .20, .7), "Amber")
    g.lathe([(r * .07, top + 1), (r * .07, top + 2.2), (r * .04, top + 2.6)], "Amber", seg=12)
    g.item = 0


LOOKS.update(cover=cover, gang=gang, stopcock=stopcock, rbrake=rbrake, ecl=ecl)
KINDS.update(lkey=lkey, cross=cross, bird=bird)


# --- what the panels stand on ------------------------------------------------------------------------------------------
def flat():
    g.mx, g.item, g.home = kit.np.eye(4), 0, 0


def housings(g):
    """Behind every plate its box, a little smaller towards the back; the slotted fasteners on the roof's."""
    for b in L.BOARDS:
        g.mx = frame(b.plate)
        out = [(u, -v) for u, v in b.out]
        if sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(out, out[1:] + out[:1])) < 0:
            out.reverse()
        d = b.deep * 1000
        mat = "Pit" if b.plate["base"] == L.GREY else "Teal" if b.plate["base"] == L.TEAL else "PitDark"
        back = inset(out, 5)
        if b.id in ("panel_l", "panel_r"):
            continue
        g.loft([[(x, y, -d) for x, y in back], [(x, y, -d + 6) for x, y in out], [(x, y, -2.9) for x, y in out]], mat, 25, (True, False))
    for b in (L.OC, L.OL, L.OR, L.BR, L.BL, L.SL, L.SR):
        g.mx = frame(b.plate)
        for f in (.08, .5, .92):
            x = b.w * f; y = -9.5
            if b in (L.SR,) and f < .1: x += 10
            g.lathe([(7, 0), (7, 1.2), (5.6, 2.2), (.3, 2.3)], "DarkSteel", (x, y, 0), 14); g.box((x, y, 2.35), (9, 1.4, .5), "Black")
    g.mx = frame(L.RR.plate)
    for y in (26, 270, 510):
        g.lathe([(7, 0), (7, 1.2), (5.6, 2.2), (.3, 2.3)], "DarkSteel", (L.RR.w - 11, -y, 0), 14)


def shrouds(g):
    """The black box behind each instrument panel, standing proud of it all round like a leather hood."""
    for b in (L.LP, L.RP):
        g.mx = frame(b.plate)
        out = [(u, -v) for u, v in b.out]
        if sum(p[0] * q[1] - q[0] * p[1] for p, q in zip(out, out[1:] + out[:1])) < 0:
            out.reverse()
        big, mid = inset(out, -13), inset(out, -11)
        ring = lambda pts, z: [(x, y, z) for x, y in pts]      # noqa: E731
        g.loft([ring(inset(out, 8), -76), ring(big, -58), ring(big, 24), ring(mid, 27), ring(inset(out, -8), 24), ring(inset(out, -1), -1)], "Black", 35, (True, False))
        # the knurled lamp caps that light each instrument
        for u, v, r in b.bolts:
            if r > 34:
                for s in (-1, 1):
                    x, y = u + s * r * .74, -(v - r * 1.02)
                    if 14 < x < b.w - 14 and y < -14:
                        g.lathe([(4.6, 0), (4.6, 5), (3.6, 6), (3.6, 13), (2.4, 14.5)], "KnobBlack", (x, y, 0), 10)
    # the two brackets that carry them: arms down to the floor beside the centre console
    flat()
    for s in (-1, 1):
        g.tube([tuple(L.D(.835, -.40, s * .350)), tuple(L.D(.850, -.52, s * .300)), tuple(L.D(.90, -.72, s * .262)), tuple(L.D(.93, -.945, s * .255))], .0125, "Black", 10)


def pedestal(g):
    """The centre console's body under its two plates, down to the floor."""
    flat()
    k = .001
    a, b = L.CT, L.CL
    top = [a.at(16 * L.K, 4), a.at(754 * L.K, 4)]
    knee = [a.at(18 * L.K, a.h), a.at(750 * L.K, a.h)]
    end = [b.at(14 * L.K, b.h - 6), b.at(762 * L.K, b.h - 6)]
    floor = L.D(1.0, -.955)[2]
    lo = lambda q, dy=0.0: L.np.array((q[0] * .93, q[1] + dy, floor))      # noqa: E731
    d = L.np.array((0, 0, -.004))
    pts = [top[0] + d, knee[0] + d, end[0] + d, lo(end[0], .03), lo(top[0])]
    qts = [top[1] + d, knee[1] + d, end[1] + d, lo(end[1], .03), lo(top[1])]
    v = [tuple(p) for p in pts + qts]
    n = len(pts)
    g.add(v, [tuple(range(n)), tuple(reversed(range(n, 2 * n))), (2, 2 + n, 3 + n, 3), (4, 4 + n, n, 0)], "Teal", 0)
    del k


def hangers(g):
    """What holds things up: the roof brackets of the intercom boxes and fuel levers, the compass stalk."""
    flat()
    for b, y in ((L.SC, .80), (L.board("spu_p"), .735), (L.board("spu_c"), .735)):
        c = b.at(b.w / 2, b.h / 2, -b.deep + .004)
        g.tube([tuple(c), (c[0] * .97, c[1], float(L.D(1.6, y)[2]))], .014, "PitDark", 10)
    c = L.KI.at(28, 6, -.03)
    g.tube([tuple(c), tuple(L.D(.598, .425, 0))], .009, "PitDark", 8)


def collective(g):
    """The lever: arm and head; the twist grip on it comes with its panel."""
    n = L.LEVER.carrier()
    g.mx, g.item, g.home = kit.np.eye(4), 0, n
    p = lambda a, up=0.0: L.LEVER.on(0, a, up)      # noqa: E731
    g.tube([L.LEVER.pivot, p(-.14), p(-.02), p(.09)], [.021, .017, .015, .015], "DarkSteel", 14)
    g.lathe([(.026, -.036), (.036, -.032), (.036, .032), (.026, .036)], "PitDark", L.LEVER.pivot, 18, axis="x")
    g.lathe([(.040, .036), (.046, .038), (.046, .052), (.040, .054)], "KnobBlack", L.LEVER.pivot, 22, axis="x")       # friction wheel
    q = next(x for x in L.PANELS if x["id"] == "coll")
    g.mx = frame(q)
    w, h = L.HW, L.HH
    g.prism([(2, -8), (10, -1), (w - 10, -1), (w - 2, -8), (w - 2, -h + 14), (w - 22, -h), (22, -h), (2, -h + 14)], -44, -4, "KnobBlack", bevel=2.5)
    g.mx, g.home = kit.np.eye(4), 0


def main():
    global g
    os.makedirs(f"{ROOT}/models/pits", exist_ok=True); os.makedirs(f"{ROOT}/data/cockpits/full", exist_ok=True)
    L.finish()
    print("artwork"); kit.artwork(pictures)
    g = kit.geo(); g.coarse = .55
    collective(g)
    kit.controls(g); print({k: v for k, v in sorted(kit.COUNT.items(), key=lambda q: -q[1])})
    n = g.tris
    for part in (housings, shrouds, pedestal, hangers):
        flat(); part(g)
    flat(); print("housings", g.tris - n, "all", g.tris)
    kit.write(g, f"{ROOT}/models/pits/mi8", f"{ROOT}/data/cockpits/full/mi8.json", cell=.16, gangs=L.GANGS)


if __name__ == "__main__":
    main()

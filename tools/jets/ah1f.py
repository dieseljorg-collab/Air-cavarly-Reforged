"""Bell AH-1F Cobra, the US Army's 1988 attack helicopter, from the drawing at drawingdatabase.com (157.6 px/m).
Flown by the computer only, so the cockpit is a light stand-in. x metres aft of the nose, y metres up, s to starboard.
The rotors start from our Huey's (tools/own/uh1h_hull.py): no stabiliser bar, wider K747 blades, the tail rotor to starboard."""
import math
import os
import sys

from mathutils import Vector

import jet_lib as L
from jet_lib import K, P, S, W, bpy, np

sys.path[:0] = [os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", d) for d in ("own", "hawk")]
import uh1h_hull as U          # noqa: E402

J = L.Jet("AH1F", K.Frame(4.28, 0.0, 0.0))
D, F, tube, box, shell = J.D, J.F, J.tube, J.box, J.shell
HUB, TR = D(4.28, 3.74), D(12.29, 2.80, .42)
R_MAIN, R_TAIL = 6.705, 1.295

# --- fuselage and boom: (x, bottom, widest, top, half width, n top, n bottom) ---------------------------------------
HULL = K.Loft([
    (.015, 1.275, 1.315, 1.345, .10, 2.2, 2.4), (.06, 1.262, 1.31, 1.365, .165, 2.3, 2.6), (.16, 1.258, 1.31, 1.41, .22, 2.4, 3), (.36, 1.25, 1.31, 1.49, .272, 2.5, 3), (.43, .915, 1.22, 1.515, .29, 2.6, 2.8), (.60, .85, 1.20, 1.585, .325, 3.2, 2.8),
    (.78, .78, 1.18, 1.665, .368, 5, 2.9), (.95, .70, 1.13, 1.63, .39, 6, 3.2), (1.25, .625, 1.10, 1.55, .415, 6, 3.6), (1.60, .56, 1.05, 1.56, .442, 8, 4.2), (1.90, .47, 1.02, 1.60, .458, 8, 4.6), (2.40, .44, 1.0, 1.68, .47, 8, 5), (3.10, .44, 1.0, 1.75, .475, 8, 5.2),
    (3.80, .44, 1.0, 1.62, .475, 8, 5.2), (4.60, .44, 1.0, 1.56, .475, 7, 5), (5.50, .45, 1.0, 1.52, .455, 6, 4.6), (6.10, .49, 1.02, 1.49, .43, 5, 4), (6.75, .56, 1.04, 1.48, .395, 4, 3.4), (7.70, .69, 1.10, 1.48, .335, 3.4, 3), (8.75, .83, 1.17, 1.49, .275, 3, 2.7),
    (9.80, .965, 1.23, 1.50, .21, 2.8, 2.5), (10.80, 1.10, 1.31, 1.51, .15, 2.6, 2.4), (11.50, 1.195, 1.36, 1.51, .105, 2.4, 2.2), (11.95, 1.40, 1.47, 1.52, .05, 2, 2)])
HULL_X = [.015, .03, .06, .10, .16, .25, .36, .395, .43, .5, .60, .69, .78, .86, .95, 1.1, 1.25, 1.42, 1.60, 1.75, 1.90, 2.15, 2.40, 2.75, 3.10, 3.45, 3.80, 4.2, 4.60, 5.05, 5.50, 5.8, 6.10, 6.4, 6.75, 7.2, 7.70, 8.2, 8.75, 9.3, 9.80, 10.3, 10.80, 11.2, 11.50, 11.7, 11.85, 11.95]
SPLIT = 5.8
# --- the cowling over transmission and engine, and the pylon the mast comes out of ------------------------------------
COWL = K.Loft([
    (3.17, 1.42, 1.86, 2.43, .455, 4.5, 6), (3.56, 1.42, 1.86, 2.41, .435, 4, 6), (3.95, 1.42, 1.88, 2.31, .41, 3.6, 6), (4.35, 1.40, 1.92, 2.29, .41, 3, 5), (4.70, 1.38, 1.94, 2.345, .455, 2.6, 4), (5.05, 1.38, 1.94, 2.395, .492, 2.4, 3.2), (5.40, 1.38, 1.94, 2.405, .497, 2.4, 3),
    (5.80, 1.36, 1.93, 2.385, .455, 2.5, 3), (6.10, 1.34, 1.93, 2.36, .415, 2.6, 3), (6.45, 1.34, 1.92, 2.31, .37, 2.5, 3.2), (6.60, 1.34, 1.80, 2.20, .345, 2.4, 3.4), (6.72, 1.36, 1.60, 1.90, .32, 2.2, 3.4)])
COWL_X = [3.17, 3.35, 3.56, 3.75, 3.95, 4.15, 4.35, 4.52, 4.70, 4.88, 5.05, 5.22, 5.40, 5.6, 5.80, 5.95, 6.10, 6.28, 6.45, 6.53, 6.60, 6.66, 6.72]
PYLON = K.Loft([
    (3.52, 2.1, 2.3, 2.47, .30, 3.2, 2), (3.62, 2.1, 2.32, 2.66, .325, 3.4, 2), (3.72, 2.1, 2.34, 2.875, .335, 3.6, 2), (3.95, 2.1, 2.34, 2.90, .355, 3.8, 2), (4.40, 2.1, 2.34, 2.90, .36, 3.6, 2), (4.80, 2.1, 2.34, 2.875, .33, 3.2, 2), (5.20, 2.1, 2.34, 2.835, .26, 2.8, 2),
    (5.50, 2.1, 2.33, 2.775, .19, 2.5, 2), (5.75, 2.1, 2.32, 2.58, .13, 2.3, 2), (6.0, 2.1, 2.3, 2.36, .07, 2, 2)])
PYLON_X = [3.52, 3.57, 3.62, 3.67, 3.72, 3.8, 3.95, 4.15, 4.40, 4.6, 4.80, 5.0, 5.20, 5.35, 5.50, 5.62, 5.75, 5.87, 6.0]
FIN = [(1.20, 11.0, 11.62, 0, .07), (1.42, 10.70, 11.93, 0, .10), (1.62, 10.80, 12.06, 0, .15), (1.86, 11.02, 12.24, 0, .15), (2.75, 12.09, 12.89, 0, .115), (3.10, 12.51, 13.14, 0, .085), (3.165, 12.76, 13.02, 0, .03)]
STAB = [(.15, 8.90, 9.60, 1.20, .085), (.95, 9.13, 9.63, 1.20, .055), (1.02, 9.27, 9.52, 1.20, .02)]
WING = [(.42, 3.80, 4.63, 1.395, .20), (1.46, 4.05, 4.63, 1.42, .145)]
TOW_S, POD_S = 1.545, 1.015
GUN = (1.17, .455)


def hull(b):
    m = b.m
    o = K.skin("AH1_Hull", F, HULL, HULL_X, 12, m["skin"])
    K.boolean(o, K.prism_top("cut", F, [(1.0, -.30), (1.0, .30), (1.5, .355), (2.2, .395), (3.12, .405), (3.12, -.405), (2.2, -.395), (1.5, -.355)], 1.02, 2.6, m["pit"]))
    b.add("body", o)
    b.add("body", K.skin("AH1_Cowl", F, COWL, COWL_X, 12, m["skin"]), K.skin("AH1_Pylon", F, PYLON, PYLON_X, 10, m["skin"]))
    A = lambda *q: b.add("body", *q)          # noqa: E731
    g, dk, st = m["olive"], m["steel_d"], m["steel"]
    # the pylon's flat lid with its overhanging back edge, the cooler's round intake in front
    A(shell("lid", [(3.70, -.12, .12, 2.885, 2.92), (3.85, -.24, .24, 2.89, 2.935), (4.3, -.31, .31, 2.885, 2.945), (4.8, -.27, .27, 2.86, 2.925), (5.3, -.14, .14, 2.80, 2.885), (5.62, -.03, .03, 2.79, 2.85)], g, .02))
    A(K.lathe("mastring", [(.24, 0), (.24, .03), (.19, .045), (.10, .05), (.10, .02)], D(4.28, 2.925), F.dir(0, 1), g, 24, caps=False))
    A(K.lathe("cooler", [(.115, .10), (.115, -.03), (.10, -.085), (.088, -.09), (.088, .0), (0, .0)], D(3.62, 2.77), J.aft, g, 20, caps=False), K.lathe("coolerin", [(.088, -.02), (0, -.02)], D(3.62, 2.77), F.dir(-1, 0), m["black"], 16, caps=False))
    for t in (0, 60, 120):
        u = F.dir(0, math.cos(math.radians(t)), math.sin(math.radians(t)))
        A(S.cylinder("cgrille", D(3.545, 2.77) - u * .092, D(3.545, 2.77) + u * .092, .006, None, 5, dk))
    # intakes under the pylon: an oval mouth in each side with its screen, the engine cowl's step behind
    for sd in (1, -1):
        pts = K.round_poly([(4.17, 1.96), (4.24, 2.09), (4.38, 2.10), (4.70, 1.985), (4.70, 1.945), (4.36, 1.80), (4.22, 1.83)], .04)
        w = lambda x, y: COWL.half(x, y)          # noqa: E731
        c = D(4.42, 1.955, sd * (w(4.42, 1.955) + .006))
        v = [D(x, y, sd * (w(x, y) + .006)) for x, y in pts]
        o = S.mesh_object("intake", v + [c], [(i, (i + 1) % len(v), len(v)) for i in range(len(v))], m["black"], False)
        if o.data.polygons[0].normal.x * sd < 0:
            o.data.flip_normals()
        A(o, tube("intakelip", [(x, y, sd * (w(x, y) + .008)) for x, y in pts + pts[:1]], .013, g, 6))
        for i in range(1, 6):
            x = 4.2 + i * .078
            ys = [y for (x0, y0), (x1, y1) in zip(pts, pts[1:] + pts[:1]) if (x0 - x) * (x1 - x) <= 0 and x0 != x1 for y in [y0 + (y1 - y0) * (x - x0) / (x1 - x0)]]
            A(tube("screen", [(x, min(ys), sd * (w(x, min(ys)) + .010)), (x, max(ys), sd * (w(x, max(ys)) + .010))], .004, dk, 4))
        # louvres by the engine, the dark cooling slots at the back
        for i in range(3):
            x0, x1 = 6.02 + i * .165, 6.11 + i * .165 + (.03 if i == 1 else 0)
            rows = [[(x, y, w(x, y) + .004) for x in (x0, x1)] for y in (2.24, 2.18, 2.11, 2.04, 1.97)]
            q = J.grid("slot", rows, m["black"])
            q = q if sd > 0 else K.mirrored(q)
            if q.data.polygons[0].normal.x * sd < 0:
                q.data.flip_normals()
            A(q)
        x = 5.72
        A(shell("vent", [(x - .13, sd * .425, sd * (HULL.half(x, 1.05) + .03), .82, 1.27), (x + .13, sd * .425, sd * (HULL.half(x, 1.05) + .022), .82, 1.27)], g, .05), box("ventin", (x + .02, 1.045, sd * (HULL.half(x, 1.05) + .025)), (.11, .36, .02), m["black"]))
        A(shell("lampbox", [(.53, sd * .28, sd * .345, 1.0, 1.13), (.60, sd * .30, sd * .385, .985, 1.15), (.80, sd * .33, sd * .365, 1.02, 1.10)], g, .03))
        A(box("step", (1.6, .87, sd * .455), (.18, .04, .05), dk, .01), S.uv_sphere("nav", D(4.60, 1.56, sd * 1.545), .035, 8, 6, m["green_lamp" if sd > 0 else "red_lamp"]))
        for x, y in ((10.32, 1.16), (11.0, 1.20)):          # radar warning horns by the boom
            q = HULL.half(x, y)
            A(shell("rwr", [(x - .12, sd * (q - .03), sd * (q + .005), y - .03, y + .03), (x + .03, sd * (q - .03), sd * (q + .05), y - .06, y + .06), (x + .07, sd * (q - .03), sd * (q + .05), y - .06, y + .06)], g, .02), S.uv_sphere("rwrl", D(x + .07, y, sd * (q + .015)), .036, 8, 6, m["black"]))
    # driveshaft cover along the boom, running up into the fin
    A(shell("spine", [(6.60, -.115, .115, 1.44, 1.60), (8.7, -.115, .115, 1.44, 1.605), (10.55, -.105, .105, 1.45, 1.61), (10.80, -.085, .085, 1.45, 1.66), (10.98, -.05, .05, 1.45, 1.78)], g, .05))
    for x in (7.4, 8.05, 8.71, 9.4, 10.1):
        A(box("sband", (x, 1.525, 0), (.022, .165, .236), g, .003))
    # sight, exhaust, lamps, aerials
    A(shell("tsu", [(.10, -.21, .21, .985, 1.262), (.16, -.245, .245, .955, 1.27), (.44, -.26, .26, .945, 1.28)], g, .05))
    for s0, s1 in ((-.205, -.02), (.02, .205)):
        A(box("tsuf", (.115, 1.125, (s0 + s1) / 2), (.09, .25, s1 - s0), dk, .02, -20), box("tsug", (.069, 1.125, (s0 + s1) / 2), (.006, .20, s1 - s0 - .045), m["lens"], .001, -20))
    A(box("cutl", (.05, 1.13, 0), (.02, .40, .012), dk, .002, -20), tube("cutl2", [(-.01, 1.44, 0), (.0, 1.30, 0), (.10, 1.02, 0)], .009, dk, 5))
    up = F.dir(math.cos(math.radians(12)), math.sin(math.radians(12)))
    c = D(6.92, 2.045)
    A(K.lathe("exh", [(.35, -.44), (.355, -.36), (.338, -.35), (.342, -.24), (.322, -.23), (.326, -.12), (.306, -.11), (.306, .54), (.292, .54), (.29, -.30), (0, -.32)], c, up, m["exhaust"], 28, caps=False))
    A(K.lathe("exhcone", [(.13, -.30), (.12, -.10), (.03, .16), (0, .17)], c, up, m["soot"], 14, caps=False))
    c = D(6.22, 2.33)
    A(K.lathe("jambase", [(.20, 0), (.19, .06), (.125, .17), (.11, .19), (0, .19)], c, F.dir(0, 1), g, 18, caps=False), K.lathe("jam", [(.10, .19), (.108, .20), (.108, .385), (.09, .40), (0, .40)], c, F.dir(0, 1), m["steel"], 16, caps=False))
    for i in range(12):
        a = math.pi * i / 6
        A(S.box("jamw", c + Vector((math.cos(a) * .109, math.sin(a) * .109, .29)), (.012, .012, .19), m["black"]))
    for z in (.25, .31, .365):
        A(K.lathe("jamr", [(.106, 0), (.113, .003), (.106, .008)], c + Vector((0, 0, z)), F.dir(0, 1), m["black"], 16, caps=False))
    A(shell("beaconf", [(4.71, -.04, .04, 2.88, 3.04), (4.80, -.055, .055, 2.88, 3.045), (4.98, -.015, .015, 2.88, 2.90)], g, .02), S.uv_sphere("beacon", D(4.785, 3.06), .045, 10, 7, m["red_lamp"]))
    A(shell("blister", [(5.10, -.03, .03, 2.82, 2.86), (5.17, -.06, .06, 2.82, 2.915), (5.28, -.03, .03, 2.82, 2.86)], g, .02))
    for x, y, h in ((5.63, .46, .15), (7.35, .62, .16), (9.05, .86, .06)):
        A(J.blade("aer", 0, (x - .05, x + .05, y + .02), (x - .02 + h * .4, x + .06 + h * .4, y - h), .02, g))
    # the ammunition bay's door hangs a little below the belly, the lower wire cutter sits on it
    A(shell("ammo", [(1.58, -.32, .32, .42, .62), (1.66, -.375, .375, .325, .62), (2.4, -.39, .39, .335, .62), (2.86, -.385, .385, .36, .62), (3.02, -.33, .33, .43, .62)], g, .05))
    A(J.blade("wcl", 0, (2.18, 2.44, .345), (2.08, 2.15, .165), .018, dk), tube("wcl2", [(2.10, .20, 0), (2.42, .345, 0)], .012, dk, 5))
    # wire cutters above the canopy, the hoop aerial, the air data probe on its arm to starboard
    A(tube("wc", [(2.76, 2.75, 0), (3.12, 2.44, 0)], .02, dk, 6), J.blade("wcb", 0, (2.76, 2.79, 2.75), (2.96, 3.06, 2.45), .018, dk))
    for sd in (1, -1):
        A(tube("wcs", [(2.93, 2.60, 0), (3.12, 2.43, sd * .20)], .012, dk, 6), tube("hoopl", [(3.27, 2.42, sd * .28), (3.27, 2.57, sd * .28)], .014, dk, 6))
    A(tube("hoop", [(3.27, 2.575, -.28), (3.27, 2.575, .28)], .013, dk, 6))
    A(tube("pitot", [(1.98, 2.36, .335), (1.90, 2.37, .38), (1.55, 2.38, .76), (1.50, 2.38, .84), (1.51, 2.38, 1.0)], .022, g, 8, [.034, .028, .024, .024, .03]), tube("pitot2", [(1.51, 2.38, 1.0), (1.51, 2.38, 1.13)], .015, dk, 6),
      S.uv_sphere("pitotb", D(1.51, 2.38, 1.19), .062, 12, 8, dk), box("pitoth", (1.55, 2.38, 1.0), (.12, .05, .06), dk, .01))


def surfaces(b):
    m = b.m
    b.add("body", J.fin("AH1_Fin", FIN, m["skin"], 9))
    for sd in (1, -1):
        b.add("body", J.wing("wing", WING, m["olive"], 9, sd), J.wing("stab", STAB, m["olive"], 7, sd))
        for s0, s1 in ((.62, .84), (1.10, 1.30)):          # the slots in the leading edge
            le = 3.80 + (.5 * (s0 + s1) - .42) / 1.04 * .25
            b.add("body", box("wslot", (le + .012, 1.41, sd * .5 * (s0 + s1)), (.02, .035, s1 - s0), m["black"]))
    b.add("body", S.uv_sphere("gearbox", D(12.36, 2.77), 1.0, 14, 9, m["olive"], (.185, .36, .17)))
    b.add("body", tube("gbshaft", [(12.29, 2.80, .10), (12.29, 2.80, .33)], .055, m["steel_d"], 10, [.09, .05]))
    b.add("body", tube("tailskid", [(11.45, 1.20, 0), (11.85, 1.09, 0), (12.08, 1.065, 0), (12.26, 1.11, 0)], .020, m["steel_d"], 7, [.026, .02, .017, .012]), S.uv_sphere("taillamp", D(13.03, 2.93), .035, 8, 6, m["lamp"]))


# --- the flat-plate canopy ----------------------------------------------------------------------------------------------
ROOF = [(.775, 1.672, .345), (1.17, 2.07, .285), (2.05, 2.42, .345), (3.22, 2.437, .375)]
SILL = [(.90, 1.27, .398), (1.85, 1.455, .458), (3.22, 1.725, .478)]
WIN_F = [(.865, 1.615), (.935, 1.455), (1.735, 1.615), (1.795, 1.68), (1.925, 2.18), (1.845, 2.265), (1.215, 2.01)]
WIN_R = [(1.965, 1.80), (2.045, 1.675), (3.17, 1.915), (3.205, 2.12), (3.115, 2.365), (2.125, 2.365)]
TOPS = [[(.80, .315), (1.125, .262)], [(1.205, .258), (2.0, .312)], [(2.10, .320), (2.87, .337)]]


def shape(name, t, deep, mat):
    """The canopy as a solid of flat plates, drawn in by t."""
    r = [(x + (t if i < 2 else 0), y - t, s - t) for i, (x, y, s) in enumerate(ROOF)]
    q = [(x + (t if i == 0 else 0), y, s - t) for i, (x, y, s) in enumerate(SILL)]
    u = [(x + .02, y - deep, s - .015) for x, y, s in q]
    hp = r + q + u                                            # 0-3 roof edge, 4-6 sill, 7-9 below
    n = len(hp)
    v = [D(x, y, s) for x, y, s in hp] + [D(x, y, -s) for x, y, s in hp]
    half = [(0, 4, 1), (4, 5, 1), (1, 5, 2), (5, 6, 2), (2, 6, 3), (4, 7, 8, 5), (5, 8, 9, 6)]
    f = half + [tuple(n + i for i in reversed(q)) for q in half]
    f += [(0, 1, n + 1, n), (1, 2, n + 2, n + 1), (2, 3, n + 3, n + 2), (0, n, n + 4, 4), (4, n + 4, n + 7, 7), (7, n + 7, n + 8, 8), (8, n + 8, n + 9, 9), (3, 6, 9, n + 9, n + 6, n + 3)]
    o = S.mesh_object(name, v, f, mat, False)
    S.fix_normals(o)
    return o


def canopy(b):
    m = b.m
    def cuts():
        out = [K.prism_side("c", F, K.round_poly(w, .05), sd * .16, sd * .7, m["frame"]) for w in (WIN_F, WIN_R) for sd in (1, -1)]
        for i, ((x0, s0), (x1, s1)) in enumerate(TOPS):
            out.append(K.prism_top("c", F, [(x0, -s0), (x0, s0), (x1, s1), (x1, -s1)], (1.60, 1.95, 2.33)[i], 2.7, m["frame"]))
        return out
    o = shape("canopy", 0, .10, m["olive"])
    K.boolean(o, shape("inner", .026, .30, m["frame"]))
    for c in cuts():
        K.boolean(o, c)
    b.add("body", o)
    g0 = shape("AH1Glass", .010, .06, m["glass"])
    for c in cuts():
        g = K.copy(g0, "glasspane")
        K.boolean(g, c, 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        # of a side window only its own plates, not the inside of the solid's bottom
        b.add("glass", g)
    bpy.data.objects.remove(g0)
    # handles and the thin seals
    for sd in (1, -1):
        b.add("body", box("handle", (1.62, 1.50, sd * .452), (.12, .025, .02), m["steel_d"], .005))


def pit(b):
    m = b.m
    A = lambda *o: b.add("pit", *o)                    # noqa: E731
    # the gunner's sight and panel in front, the pilot's panel and glareshield behind and above him
    A(box("hood", (1.12, 1.50, 0), (.24, .10, .50), m["coam"], .03, -12), box("panel", (1.24, 1.36, 0), (.03, .30, .54), m["pgrey"], .004, -10), tube("tsueye", [(1.18, 1.42, 0), (1.27, 1.60, 0), (1.36, 1.64, 0)], .05, m["black"], 10, [.05, .05, .06]))
    A(box("hood2", (2.10, 1.80, 0), (.24, .06, .66), m["coam"], .02, -6), box("panel2", (2.20, 1.62, 0), (.03, .36, .68), m["pgrey"], .004, -8), box("hudb", (2.10, 1.86, 0), (.14, .08, .12), m["black"], .01), box("hud", (2.09, 1.97, 0), (.006, .15, .13), m["hudglass"], 0, 28))
    for y, s, r in ((1.70, 0, .05), (1.57, 0, .05), (1.70, -.13, .04), (1.70, .13, .04), (1.57, -.13, .04), (1.57, .13, .04), (1.70, .24, .035), (1.70, -.24, .035), (1.57, .24, .03), (1.57, -.24, .03)):
        A(K.lathe("dial", [(r * 1.1, 0), (r * 1.05, .010), (.001, .010)], D(2.217, y, s), F.dir(1, .14), m["dial"], 12, caps=False))
    for sd in (1, -1):
        A(box("con", (1.75, 1.33, sd * .33), (.55, .22, .10), m["pdark"], .01), box("con2", (2.72, 1.50, sd * .355), (.62, .22, .09), m["pdark"], .01))
    J.pilot(b, (1.64, 1.905))
    J.pilot(b, (2.66, 2.135))
    for o in [o for o in b.nodes["pilot"] if o.name.startswith("mask")]:          # no oxygen masks in a helicopter
        b.nodes["pilot"].remove(o)
        bpy.data.objects.remove(o)


def gun(b):
    m = b.m
    gm, st, dk = m["gunmetal"], m["steel"], m["steel_d"]
    c = b.gun_pivot = D(*GUN)
    b.gun_yaw_at = D(GUN[0], .60)
    up, ax = F.dir(0, 1), F.dir(-1, 0)
    b.add("body", K.lathe("tring", [(.28, .10), (.295, .10), (.30, .0), (.29, -.01), (0, -.01)], D(1.20, .625), up, m["olive"], 30, caps=False))
    Y = lambda *q: b.add("gun_yaw", *q)          # noqa: E731
    Y(K.lathe("tplate", [(0, .02), (.25, .02), (.255, .0), (.255, -.035), (.235, -.05), (0, -.05)], b.gun_yaw_at, up, dk, 26, caps=False))
    for sd in (1, -1):
        Y(box("cheek", (GUN[0] - .01, .47, sd * .145), (.22, .22, .025), m["olive"], .02), K.lathe("trun", [(.05, 0), (.05, .015), (.03, .02), (0, .02)], D(*GUN, sd * .158), F.dir(0, 0, sd), st, 12, caps=False))
    Y(box("feed", (GUN[0] + .14, .50, -.21), (.20, .22, .09), m["olive"], .02), tube("chute", [(GUN[0] + .14, .60, -.21), (GUN[0] + .10, .42, -.20), (GUN[0] + .02, .36, -.10)], .035, dk, 8), box("motor", (GUN[0] + .22, .48, .15), (.16, .13, .11), dk, .02))
    Q = lambda *q: b.add("gun_pitch", *q)          # noqa: E731
    Q(K.lathe("breech", [(0, -.31), (.07, -.31), (.085, -.29), (.09, -.10), (.105, -.08), (.105, .12), (.075, .16), (.075, .20), (0, .21)], c, ax, gm, 18, caps=False), box("rcv", (GUN[0] + .05, GUN[1] - .10, 0), (.13, .22, .13), dk, .01))
    for sd in (1, -1):
        Q(tube("rcl", [(GUN[0] + .10, GUN[1] + .08, sd * .07), (GUN[0] - .16, GUN[1] + .08, sd * .07)], .017, st, 8))
    B = lambda *q: b.add("gun_barrels", *q)          # noqa: E731
    B(K.lathe("bhb", [(.066, .20), (.068, .215), (.068, .26), (.05, .27), (0, .27)], c, ax, gm, 15, caps=False))
    GL = 1.45
    for k in range(3):
        t = 2 * math.pi * k / 3 + math.pi / 2
        r = F.dir(0, math.sin(t), math.cos(t)) * .046
        B(K.lathe("brl", [(.022, .24), (.022, .62), (.017, .66), (.0155, GL - .13), (.020, GL - .12), (.020, GL), (.010, GL), (.010, GL - .06), (0, GL - .06)], c + r, ax, gm, 10, caps=False))
    for t0, w in ((.70, .05), (GL - .07, .035)):
        B(K.lathe("clm", [(.02, t0 - w / 2), (.071, t0 - w / 2), (.074, t0), (.071, t0 + w / 2), (.02, t0 + w / 2)], c, ax, st, 18, caps=False))
    mz = b.muzzle = c + ax * GL
    b.add("gun_flash", K.lathe("fls", [(.034, 0), (.090, .09), (.065, .22), (0, .50)], mz, ax, m["flash"], 10, smooth=False, caps=False),
          *[K.lathe("flt", [(.030, 0), (.018, .08), (0, .18)], mz - ax * .05, F.dir(-.35, math.sin(k * math.pi / 3), math.cos(k * math.pi / 3)), m["flash"], 5, smooth=False, caps=False) for k in range(6)])


def m261(b, x, y, s):
    """The 19-tube pod for 70 mm rockets; x its front."""
    m = b.m
    c = D(x, y, s)
    G = lambda n, pr, mt, seg=22: K.lathe(n, pr, c, J.aft, m[mt], seg, caps=False)        # noqa: E731
    o = [G("pod", [(.180, .0), (.196, .004), (.203, .03), (.203, 1.52), (.19, 1.60), (.165, 1.615), (.16, 1.55), (0, 1.55)], "olive"), G("face", [(.0, .012), (.17, .012), (.180, .0)], "steel_d"), G("b1", [(.205, .48), (.205, .51)], "steel_d"), G("b2", [(.205, 1.05), (.205, 1.08)], "steel_d")]
    e1, e2 = Vector((1, 0, 0)), J.aft.cross(Vector((1, 0, 0)))
    for n, r in ((12, .150), (6, .078), (1, 0)):
        for i in range(n):
            a = 2 * math.pi * (i + .5) / n
            p = c + (e1 * math.cos(a) + e2 * math.sin(a)) * r + J.aft * .008
            o.append(K.lathe("tb", [(.0375, 0), (.0345, -.004), (.033, .10), (0, .10)], p, J.aft, m["black"], 8, caps=False))
            o.append(K.lathe("rk", [(0, .012), (.014, .03), (.027, .09)], p, J.aft, m["pod_c"], 6, caps=False))
    return o


def weapons(b):
    m = b.m
    A = lambda *q: b.add("body", *q)          # noqa: E731
    b.tubes = []
    for sd in (1, -1):
        s = sd * POD_S
        A(J.blade("pyl", s, (4.02, 4.60, 1.38), (4.05, 4.58, 1.13), .10, m["olive"]), box("rack", (4.36, 1.115, s), (.62, .05, .07), m["steel_d"], .01))
        for dx in (4.14, 4.56):
            for q in (-1, 1):
                A(tube("sway", [(dx, 1.12, s), (dx, 1.07, s + q * .13)], .014, m["steel_d"], 6))
        A(*m261(b, 3.56, .885, s))
        # the wing tip and the four TOW tubes in their frames under it
        s = sd * TOW_S
        A(shell("tip", [(3.95, s - .03, s + .03, 1.36, 1.44), (4.04, s - .08, s + .08, 1.27, 1.53), (4.45, s - .088, s + .088, 1.25, 1.55), (4.70, s - .07, s + .07, 1.26, 1.49), (4.88, s - .015, s + .015, 1.31, 1.36)], m["olive"], .06))
        A(box("towbeam", (4.32, 1.225, s), (.70, .06, .10), m["steel_d"], .01), box("towpost", (4.32, 1.04, s), (.62, .34, .035), m["olive"], .01))
        for x in (3.70, 4.80):
            A(box("towframe", (x, 1.025, s), (.045, .03, .27), m["steel_d"], .005), box("towframe2", (x, 1.025, s), (.045, .30, .03), m["steel_d"], .005))
        for y in (1.145, .905):
            for q in (-1, 1):
                p = (3.42, y, s + q * .128)
                b.tubes.append(D(*p))
                G = lambda n, pr, mt, seg=16: K.lathe(n, pr, D(*p), J.aft, m[mt], seg, caps=False)          # noqa: E731, B023
                A(G("tow", [(.080, .02), (.080, 0), (.092, 0), (.092, .15), (.083, .16), (.083, 1.18), (.090, 1.20), (.090, 1.34), (.078, 1.35), (.078, 1.70), (.071, 1.70), (.071, 1.55), (0, 1.55)], "olive"), G("towcap", [(0, .02), (.080, .02)], "white_g", 14))
                for x in (.30, .36, .95):
                    A(G("towb", [(.0855, x), (.0855, x + .022)], "steel_d"))


def gear(b):
    m = b.m
    for sd in (1, -1):
        s = sd * 1.03
        A = lambda *q: b.add("body", *q)          # noqa: E731, B023
        A(tube("skid", [(1.97, .155, s), (2.05, .112, s), (2.18, .068, s), (2.34, .050, s), (3.0, .050, s), (4.2, .052, s), (5.10, .058, s), (5.20, .075, s)], .044, m["olive"], 10, [.02, .036, .044, .046, .046, .046, .046, .03]))
        A(box("shoe", (3.7, .010, s), (2.6, .016, .05), m["steel_d"]))
        for x in (3.13, 4.77):
            leg = tube("leg", [(x, .54, sd * .30), (x, .535, sd * .48), (x, .50, sd * .66), (x, .40, sd * .85), (x, .25, sd * .975), (x, .09, s)], .036, m["olive"], 10, [.042, .042, .040, .038, .036, .034])
            for v in leg.data.vertices:
                q = F.inv(v.co)
                v.co = D(x + (q[0] - x) * 1.75 + (q[1] - .09) * .10, q[1], q[2])
            A(leg, shell("saddle", [(x - .17, s - .05, s + .05, .03, .10), (x - .09, s - .055, s + .055, .03, .135), (x + .11, s - .055, s + .055, .03, .135), (x + .17, s - .05, s + .05, .03, .10)], m["olive"], .02))


def rotors(b):
    m = b.m
    U.F, U.HUB, U.MAST = F, HUB, F.dir(0, 1)
    U.main_rotor(b)
    no = ("sbf", "sbt", "sbw", "sbx", "sbp", "sbc", "sbl", "mxl", "mxb", "mxr", "ptr", "ptu", "ptl", "sck", "scu", "scl")
    keep = []
    for o in b.nodes["rotor"]:
        if o.name.startswith(no):
            bpy.data.objects.remove(o)
            continue
        keep.append(o)
        if o.name.startswith(("UH1_Blade", "dbl", "tab")):          # 13.41 m across, broad K747 blades with narrowed tips
            M = o.matrix_world.copy()
            for v in o.data.vertices:
                p = M @ v.co - HUB
                r = abs(p.y)
                ch = np.interp(r, (1.3, 2.0, 6.6, 7.32), (1, 1.40, 1.40, .75))
                r2 = r if r < 1.42 else 1.42 + (r - 1.42) * (R_MAIN - 1.42) / (U.R_MAIN - 1.42)
                sg = 1 if p.y > 0 else -1
                p.y = sg * r2
                le = .133 * -sg                              # the leading edge stays where it is
                p.x = le + (p.x - le) * ch
                v.co = M.inverted() @ (p + HUB)
    b.nodes["rotor"][:] = keep
    up = Vector((0, 0, 1))
    for sg in (1, -1):                                       # pitch rods straight from the swashplate to the horns
        e1, e2 = Vector((0, sg, 0)), Vector((-sg, 0, 0))
        a, c = HUB + e1 * .34 + e2 * .265, HUB + e1 * .10 + e2 * .20 - up * .90
        b.add("rotor", S.tube("rod", [a, c], .017, 8, m["steel"], True), S.uv_sphere("rodu", a, .030, 8, 6, m["hub"]), S.uv_sphere("rodl", c, .030, 8, 6, m["hub"]))
    U.TR_HUB = Vector((-TR.x, TR.y, TR.z))
    U.tail_rotor(b)
    b.nodes["tailrotor"][:] = [K.mirrored(o) for o in b.nodes["tailrotor"]]


# --- paint --------------------------------------------------------------------------------------------------------------
GREEN = (66, 68, 52)
GREY = (24, 25, 22)


def layout(a):
    a.sw_box, a.sw_at = (1560, 1010), [1560, 990]
    a.region("hull", 0, 0, 1540, 540, 0, 0, 250)
    a.region("boom", 0, 544, 1540, 420, 5.75, 0, 245)
    a.region("cowl", 0, 968, 920, 490, 3.12, 0, 250)
    a.region("pylon", 924, 968, 640, 270, 3.48, 0, 250)
    a.region("fin", 1568, 1010, 470, 420, 10.75, 0, 195)
    a.region("decal", 0, 1462, 1540, 330)


def skin_paint(a):
    rng = np.random.default_rng(6)
    base = lambda c: np.broadcast_to(np.array(GREEN, np.float32), c.X.shape + (3,)).copy() * (1 + .05 * np.sin(c.X * 1.7 + 2 * c.Y)[..., None])          # noqa: E731
    ink = (128, 128, 108)
    for nm in ("hull", "boom"):
        c = P.Canvas(a, nm, HULL)
        c.rgb = base(c)
        lo, hi = (.3, 5.9) if nm == "hull" else (5.8, 12)
        for x in (.45, .97, 1.69, 2.84, 3.06, 3.96, 4.67, 5.48, 6.75, 7.23, 8.76, 10.43, 11.36):
            if lo < x < hi:
                c.ring(x)
        for x in np.arange(.7, 11.9, .43):
            if lo < x < hi:
                c.ring(x, 34, .06)
        R = lambda x, y, w, h, *q, **k: L.rect(c, x, y, w, h, *q, **k) if lo + .1 < x < hi - .1 else None          # noqa: E731
        if nm == "hull":
            c.line((.45, .92), (1.69, .94), (2.84, .96), k=170, rivets=.05); c.line((1.69, .44), (2.84, .44), k=150); c.line((2.84, .65), (3.96, .67), (5.48, .63), k=150, rivets=.05); c.line((.97, 1.23), (1.2, 1.28), (2.68, 1.34), (3.96, 1.40), k=150, rivets=.05)
            c.line((1.79, 1.31), (1.69, .94), k=150); c.line((2.68, 1.34), (2.84, .96), k=150)
            for x, y, w, h in ((3.38, 1.04, .46, .45), (4.3, .83, .70, .40), (4.95, 1.0, .5, .55), (2.27, .72, .9, .34)):
                R(x, y, w, h, .05, k=180, rivets=.05)
            for x, y in ((1.97, .89), (1.97, .83), (2.56, .90), (2.56, .84), (2.17, 1.33), (2.95, .50)):
                c.disc(x, y, .018)
            R(2.25, .86, .40, .02, 0, k=0, fill=ink)
            R(1.36, 1.215, .42, .02, 0, k=0, fill=ink); R(4.95, .55, .2, .02, 0, k=0, fill=ink)
            c.smoke(.7, .62, 1.6, .18, .5)
        else:
            c.line((5.8, 1.42), (6.75, 1.38), k=150, rivets=.05); c.line((5.8, .64), (6.75, .64), (8.76, .90), (10.43, 1.08), k=140, rivets=.05); c.line((6.75, 1.28), (10.4, 1.40), k=130, rivets=.05)
            for x in (7.47, 7.95, 8.45):
                R(x, 1.15, .40, .27, .06, k=180, rivets=.05)
            R(9.9, 1.27, .42, .05, .01, k=160); R(6.05, .92, .12, .15, .03)
            c.smoke(6.9, 1.50, 3.4, .22, .55)
        L.stencils(c, [(x, y, n, r) for x, y, n, r in ((1.55, 1.12, 6, 2), (3.2, 1.30, 7, 1), (3.55, .75, 6, 1), (4.4, 1.32, 7, 2), (6.4, 1.05, 6, 1), (8.0, .92, 8, 1), (9.4, 1.36, 7, 1)) if lo + .2 < x < hi - .3], ink)
        c.finish(51 if nm == "hull" else 52, .10)
    c = P.Canvas(a, "cowl", COWL)
    c.rgb = base(c)
    for x in (3.95, 4.98, 5.98):
        c.ring(x)
    for x in np.arange(3.4, 6.6, .4):
        c.ring(x, 34, .06)
    c.line((3.2, 1.74), (3.95, 1.75), k=140, rivets=.05); c.line((4.98, 1.55), (5.6, 1.60), (6.65, 1.62), k=160, rivets=.05)
    c.line((4.33, 1.66), (4.77, 1.67), (4.77, 2.20), (4.33, 2.20), k=170)
    for x, y, w, h in ((5.27, 2.10, .17, .21), (6.33, 1.78, .18, .13), (3.6, 1.9, .3, .3)):
        L.rect(c, x, y, w, h, .03, k=180, rivets=.05)
    for x in (4.94, 5.04):
        L.rect(c, x, 2.32, .03, .09, 0, k=120)
    for x, y in ((3.86, 2.13), (3.86, 1.87)):
        c.disc(x, y, .02)
    c.disc(3.64, 1.83, .06)
    c.rgb *= (1 - .40 * np.clip((c.X - 6.1) / .6, 0, 1) ** 1.5)[..., None]
    L.stencils(c, [(5.2, 1.95, 6, 1), (6.3, 1.66, 5, 1), (3.55, 1.98, 5, 2)], ink)
    c.finish(53, .10)
    c = P.Canvas(a, "pylon", PYLON)
    c.rgb = base(c)
    for x in (3.95, 4.98):
        c.ring(x)
    L.rect(c, 4.42, 2.61, .53, .40, .04, k=185, rivets=.05)
    for x, y in ((4.57, 2.72), (4.57, 2.51), (4.63, 2.72), (4.63, 2.51)):
        c.disc(x, y, .02)
    c.finish(54, .10)
    c = P.Canvas(a, "fin", L.Flat(10.75, 10.75 + 470 / 195, 1.12, 1.12 + 420 / 195))
    c.rgb = base(c)
    c.line((11.38, 1.52), (12.95, 2.90), k=0); c.line((11.10, 1.52), (12.40, 2.66), k=170, rivets=.05); c.line((11.40, 1.52), (12.98, 3.05), k=160, rivets=.05); c.line((10.85, 1.50), (11.95, 1.50), k=170, rivets=.05); c.line((12.5, 3.08), (13.1, 3.08), k=170)
    c.line((12.02, 1.62), (13.05, 3.02), k=170)
    c.finish(55, .10)


def unwrap(a, b):
    tb, tc, tp = K.girth_table(HULL), K.girth_table(COWL), K.girth_table(PYLON)
    inv = F.inv

    def by(tab, region):
        def rule(p):
            r = region or ("hull" if inv(p.center)[0] < SPLIT else "boom")
            def fn(v):
                x, y, s = inv(v)
                return a.uv(r, x, K.girth(tab, x, y, s))
            return fn
        return rule
    L.unwrap_all(J, a, b, [("AH1_Hull", by(tb, None)), ("AH1_Cowl", by(tc, "cowl")), ("AH1_Pylon", by(tp, "pylon")), ("AH1_Fin", lambda p: (lambda v: a.uv("fin", inv(v)[0], inv(v)[1] - 1.12)))])


def markings(a, b):
    base = lambda X, Sd, Y: np.broadcast_to(np.array(GREEN, np.float32), X.shape + (3,)) * .94          # noqa: E731
    ink = (16, 17, 15, 255)
    for t, at, wide, px in (("UNITED STATES", (7.98, 1.055), 1.60, 58), ("ARMY", (9.98, 1.235), .46, 54)):
        sz, dr = L.text(t, px, ink)
        L.decal(J, a, b, "body", sz, dr, at, wide, HULL.half, base, nu=10, nv=4)

    def fin_half(x, y):
        k = next((i for i in range(len(FIN) - 1) if FIN[i][0] <= y <= FIN[i + 1][0]), 0)
        p, q = FIN[k], FIN[k + 1]
        t = (y - p[0]) / (q[0] - p[0])
        xl, xt, th = (p[i] + (q[i] - p[i]) * t for i in (1, 2, 4))
        u = min(max((x - xl) / (xt - xl), 0), 1)
        return 5 * (.2969 * math.sqrt(u) - .1260 * u - .3516 * u * u + .2843 * u ** 3 - .1036 * u ** 4) * th
    sz, dr = L.text("15 985", 54, ink)
    L.decal(J, a, b, "body", sz, dr, (11.72, 1.95), .62, fin_half, base)
    sz, dr = L.text("U.S. ARMY  AH-1F", 26, (22, 23, 20, 255))
    L.decal(J, a, b, "body", sz, dr, (3.42, 1.36), .46, HULL.half, base)


def build():
    S.reset()
    m = L.mats("AH1F", (.10, .13, .13), .22)
    lin = lambda c: tuple((v / 255) ** 2.2 for v in c)          # noqa: E731
    M = lambda k, n, c, r=.7, mt=0.0: m.__setitem__(k, S.material("AH1F_" + n, c, r, mt))          # noqa: E731
    M("olive", "AircraftGreen", lin(GREEN), .74)
    M("frame", "Inside", (.018, .02, .018), .8)
    M("pod_c", "RocketGreen", lin((78, 82, 56)), .7)
    M("hub", "Hub", (.040, .042, .038), .5, .5)
    M("blade", "RotorBlade", (.030, .031, .027), .7)
    M("pred", "TipStripe", (.55, .36, .03), .6)
    M("helmet", "HelmetGreen", (.05, .055, .035), .6)
    m["flash"] = S.material("AH1F_Flash", (1.0, .75, .35), .5, emission=(1.0, .62, .22))
    b = K.Build(m)
    b.root = S.empty("AH1F", (0, 0, 0), size=1.0)
    hull(b); surfaces(b); canopy(b); pit(b); gun(b); weapons(b); gear(b); rotors(b)
    a = b.atlas = K.Atlas()
    layout(a)
    skin_paint(a)
    for o in b.nodes["body"]:
        for n, lf in (("AH1_Hull", HULL), ("AH1_Cowl", COWL), ("AH1_Pylon", PYLON)):
            if o.name.startswith(n):
                K.loft_normals(o, F, lf)
    unwrap(a, b)
    markings(a, b)
    assemble(b)
    return b


def assemble(b):
    root = b.root
    jn = lambda n, k, p=root: K.join(b, n, (k,), p)          # noqa: E731
    rot = S.axis_empty("AH1F_Rotor", HUB, Vector((0, 0, 1)), root, 1.0)
    spin = S.empty("AH1F_Rotor_Spin", HUB, rot, .8)
    jn("AH1F_MainRotor", "rotor", spin)
    hub = S.axis_empty("AH1F_TailRotor_Hub", TR, Vector((1, 0, 0)), root, .5)
    tspin = S.empty("AH1F_TailRotor_Spin", TR, hub, .4)
    jn("AH1F_TailRotor", "tailrotor", tspin)
    mount = S.empty("DoorGun_Mount_L", b.gun_yaw_at, root, .15)
    yaw = S.empty("DoorGun_Yaw_L", b.gun_yaw_at, mount, .12)
    pitch = S.empty("DoorGun_Pitch_L", b.gun_pivot, yaw, .10)
    jn("AH1F_Turret", "gun_yaw", yaw)
    jn("DoorGun_Gun_L", "gun_pitch", pitch)
    jn("DoorGun_Flash_L", "gun_flash", pitch)
    bpy.context.view_layer.update()
    pv = S.empty("pv", b.gun_pivot, pitch, .1)
    bpy.context.view_layer.update()
    q = jn("DoorGun_Barrels_L", "gun_barrels", pv)
    q.data.transform(pv.matrix_world.inverted() @ q.matrix_world)
    q.matrix_world = pv.matrix_world
    S.parent_keep(q, pitch)
    bpy.data.objects.remove(pv)
    L.finish(J, b, ("body", "top"))
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, 5 * 2 * math.pi)], index=2)
    sc.frame_set(1)


R = "/tmp/ref/ah1.png"                     # the drawing, for --sheet
SHEETS = {
    "side": (R, (60, 160, 2320, 800), (182, 742), 157.6, "side"),
    "plan": (R, (60, 1020, 2320, 1660), (182, 1343), 157.6, "plan"),
    "front": (R, (1600, 700, 2260, 1120), (1929, 1101), 157.6, "front"),
}
VIEWS = {
    "f34": lambda b: ((-7.5, 10, 3.2), (0, -1.2, 1.7), 42), "r34": lambda b: ((8, -14, 4.5), (0, -3, 1.8), 42), "side": lambda b: ((-24, -2.6, 1.9), (0, -2.6, 1.9), 50), "sider": lambda b: ((24, -2.6, 1.9), (0, -2.6, 1.9), 50), "front": lambda b: ((0, 20, 1.6), (0, 0, 1.6), 75),
    "top": lambda b: ((.1, -2.6, 24), (0, -2.6, 1.8), 50), "nose": lambda b: ((-2.6, 7.4, 1.9), (0, 3.0, 1.4), 45), "canopy": lambda b: ((-3.0, 4.0, 3.2), (0, 2.1, 1.9), 50), "canopyr": lambda b: ((3.4, 3.2, 2.6), (0, 1.6, 1.9), 50),
    "arms": lambda b: ((-3.6, 3.6, .9), (-1.1, 0, 1.0), 48), "exh": lambda b: ((-3.0, -5.6, 2.8), (0, -2.0, 1.9), 48), "head": lambda b: ((-2.6, 2.8, 4.4), (0, 0, 3.3), 45), "tail": lambda b: ((4.0, -11.5, 3.0), (0, -7.8, 2.3), 45), "taill": lambda b: ((-4.0, -11.0, 2.2), (0, -7.4, 1.9), 45),
}


def report(b):
    g = L.godot
    print("MUZZLE", g(b.muzzle), "PIVOT", g(b.gun_pivot), g(b.gun_yaw_at), "TUBES", [g(p) for p in b.tubes], "POD", g(D(3.56, .885, POD_S)), "HUB", g(HUB), "TR", g(TR), "EYE", g(D(2.66, 2.135)), "NOSE", g(D(0, 1.31)), "TAIL", g(D(11.95, 1.45)), "FIN", g(D(13.0, 3.16)), "SKID", g(D(2.2, 0, 1.03)), g(D(5.1, 0, 1.03)), "EXH", g(D(7.42, 2.15)))

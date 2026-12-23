"""Mi-35M Hind-E outside: hull, canopies, cowlings, wings, gear, sensors, weapons and rotors, from
drawing coordinates.

Measured off the Mi-24V sheet at drawingdatabase.com/mil-mi-24-hind (AiV 3'96, 1/72 views with
fuselage cross-sections, 167 px/m); what sets the Mi-35M apart (short wings, fixed gear, GSh-23V
turret, sensor ball and sight pod, Mi-28 style rotor head and X tail rotor, exhaust suppressors)
from photos of 2302 and 51 yellow. x metres aft of the nose tip, y metres above the skirt's joint
line, s metres to starboard.
"""
import math

from mathutils import Vector

import heli_lib as S
import mil_lib as K

PITCH = 4.42
X_MAST, HUB_Y = 5.65, 3.12
GROUND = lambda x: -1.373 + 0.0772 * x          # noqa: E731
_c, _s = math.cos(math.radians(PITCH)), math.sin(math.radians(PITCH))
_foot = X_MAST + (HUB_Y - GROUND(X_MAST)) * math.tan(math.radians(PITCH))
_len = (HUB_Y - GROUND(_foot)) / _c
F = K.Frame(X_MAST + _len * _s, HUB_Y - _len * _c, PITCH)
D = F.D
HUB = D(X_MAST, HUB_Y)
kit = K.Kit(F)
tube, box, shell, wheel, xs = kit.tube, kit.box, kit.shell, K.wheel, K.xs

# --- skins ---------------------------------------------------------------------------------------
_ST = [
    (0.00, -.10, -.06, -.02, .08, 2.0, 2.0), (0.03, -.24, -.07, .06, .25, 2.1, 2.0), (0.10, -.30, -.07, .11, .37, 2.1, 2.1),
    (0.25, -.345, -.06, .17, .46, 2.3, 2.2), (0.55, -.40, -.03, .29, .56, 2.7, 2.4), (0.91, -.42, 0, .40, .631, 2.95, 2.6),
    (1.50, -.44, 0, .67, .715, 2.4, 2.7), (2.17, -.446, 0, 1.0, .78, 2.0, 2.9), (2.79, -.46, .25, 1.20, .822, 2.6, 3.0),
    (3.29, -.465, .55, 1.31, .848, 5.5, 3.2), (4.32, -.47, .55, 1.30, .857, 7.0, 3.4), (6.43, -.47, .55, 1.30, .852, 7.0, 3.4),
    (7.00, -.44, .60, 1.70, .838, 4.5, 3.2), (7.66, -.30, .66, 2.02, .813, 3.4, 2.8), (8.06, -.20, .75, 2.0, .74, 3.3, 2.4), (8.62, 0, .85, 1.94, .623, 3.2, 2.2),
    (9.59, .324, 1.30, 1.94, .429, 2.2, 2.0), (14.05, 1.14, 1.60, 1.936, .269, 2.1, 2.0), (14.80, 1.26, 1.62, 1.93, .235, 2.0, 2.0),
    (15.50, 1.40, 1.64, 1.85, .15, 2.0, 2.0), (15.90, 1.47, 1.55, 1.62, .05, 2.0, 2.0),
]
BODY = K.Loft(_ST)
SPLIT = 8.62                   # hull and tail are separate skins meeting at this frame
# gunner's and pilot's canopies: they stand on the hull, which is cut away under them
GUN = K.Loft([
    (.15, -.10, .06, .11, .34, 2.4, 2.0), (.20, -.05, .10, .31, .40, 2.6, 2.0), (.25, .00, .12, .50, .43, 2.7, 2.0), (.31, .05, .145, .70, .455, 2.7, 2.0),
    (.45, .10, .20, .77, .48, 2.6, 2.0), (.70, .18, .30, .83, .515, 2.4, 2.0), (.91, .25, .387, .865, .54, 2.3, 2.0), (1.20, .35, .505, .90, .545, 2.3, 2.0),
    (1.415, .45, .59, .912, .53, 2.3, 2.0), (1.625, .50, .64, .70, .47, 2.2, 2.0)])
PIL = K.Loft([
    (1.44, .35, .62, .90, .40, 2.4, 2.0), (1.55, .40, .65, 1.05, .43, 2.5, 2.0), (1.70, .45, .70, 1.25, .46, 2.6, 2.0), (1.85, .50, .74, 1.43, .485, 2.6, 2.0),
    (2.00, .55, .79, 1.475, .495, 2.5, 2.0), (2.22, .60, .85, 1.496, .50, 2.3, 2.0), (2.50, .65, .92, 1.47, .505, 2.3, 2.0), (2.82, .75, 1.01, 1.40, .51, 2.3, 2.0),
    (3.05, .80, 1.08, 1.36, .52, 2.3, 2.0)])
HULL_X = [0, .012, .03, .06, .10, .16, .25, .38, .55, .72, .91, 1.1, 1.3, 1.5, 1.72, 1.95, 2.17, 2.4, 2.6, 2.79, 2.95, 3.12, 3.29, 3.8, 4.32, 5.0, 5.7, 6.43, 6.6, 6.8, 7.0, 7.22, 7.44, 7.66, 7.86, 8.06, 8.34, SPLIT]
TAIL_X = [SPLIT, 8.94, 9.27, 9.59, 10.4, 11.3, 12.2, 13.1, 14.05, 14.5, 14.8, 15.15, 15.5, 15.72, 15.9]
GUN_X = [.15, .17, .20, .225, .25, .28, .31, .37, .45, .57, .70, .80, .91, 1.05, 1.20, 1.31, 1.415, 1.50, 1.625]
PIL_X = [1.44, 1.49, 1.55, 1.62, 1.70, 1.78, 1.85, 1.92, 2.0, 2.1, 2.22, 2.36, 2.5, 2.66, 2.82, 2.94, 3.05]
N = 22


def roof_y(x, s):
    lo, hi = BODY.sec(x)[1], 2.1
    for _ in range(30):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if BODY.half(x, mid) > s else (lo, mid)
    return lo


def seated(prof):
    """The cowling's bottom edge follows the roof and sinks into it."""
    return K.Profile([(x, [(k[0][0], min(k[0][1], roof_y(x, k[0][0]) - .025))] + k[1:]) for x, k in prof])


ENGINE = seated([
    (2.98, [(.73, 1.22), (.69, 1.46), (.62, 1.70), (.51, 1.85), (.37, 1.97), (.22, 2.00), (0, 1.95)]),
    (3.29, [(.795, 1.23), (.74, 1.50), (.671, 1.76), (.559, 1.90), (.40, 2.03), (.24, 2.07), (0, 2.02)]),
    (4.20, [(.80, 1.23), (.757, 1.50), (.665, 1.76), (.575, 1.90), (.41, 2.035), (.25, 2.08), (0, 2.03)]),
    (4.225, [(.77, 1.23), (.72, 1.49), (.615, 1.735), (.53, 1.865), (.38, 1.99), (.23, 2.04), (0, 2.00)])])
HOUSING = seated([
    (4.155, [(.79, 1.23), (.745, 1.50), (.640, 1.76), (.57, 1.90), (.45, 2.06), (.35, 2.21), (.21, 2.41), (0, 2.53)]),
    (4.32, [(.796, 1.23), (.75, 1.50), (.643, 1.76), (.575, 1.90), (.45, 2.06), (.35, 2.21), (.21, 2.40), (0, 2.52)]),
    (6.43, [(.79, 1.23), (.74, 1.50), (.652, 1.76), (.56, 1.93), (.43, 2.10), (.35, 2.22), (.22, 2.38), (0, 2.53)]),
    (7.66, [(.79, 1.30), (.745, 1.50), (.62, 1.76), (.559, 1.90), (.47, 2.10), (.36, 2.26), (.20, 2.38), (0, 2.47)]),
    (8.33, [(.42, 1.80), (.40, 1.86), (.37, 1.92), (.33, 1.97), (.28, 2.02), (.21, 2.07), (.12, 2.115), (0, 2.14)]),
    (8.82, [(.10, 1.86), (.09, 1.88), (.08, 1.90), (.065, 1.91), (.05, 1.92), (.035, 1.93), (.02, 1.94), (0, 1.945)])])

# --- openings ------------------------------------------------------------------------------------
WIN = [4.23, 4.80, 5.48, 6.04]                # cabin windows' middles; the first two are in the door
WIN_Y, WIN_R = .74, .145
DOOR_X, DOOR_Y, DOOR_SPLIT = (3.88, 5.15), (.02, 1.13), .53
P_WIND = [(-.30, .155), (.30, .155), (.27, .665), (-.27, .665)]                                   # gunner's windscreen (s, y)
P_GSIDE = [(.43, .235), (.80, .385), (1.41, .635), (1.405, 1.2), (.86, 1.2), (.56, 1.2), (.42, .60)]    # his side panes, up to the spine (x, y)
P_PWIND = [(-.285, .93), (.285, .93), (.25, 1.385), (-.25, 1.385)]                                # pilot's windscreen
P_PQ = [(1.66, .80), (2.10, .93), (2.10, 1.39), (1.93, 1.36)]                                     # his quarter light
P_PDOOR = [(2.19, .955), (2.86, 1.13), (2.84, 1.27), (2.62, 1.36), (2.19, 1.395)]                 # the door's window (port)


def win_poly(x, g=0.0):
    r = WIN_R - g
    return K.round_poly([(x - r, WIN_Y - r), (x + r, WIN_Y - r), (x + r, WIN_Y + r), (x - r, WIN_Y + r)], .045)


def build_hull(b):
    m = b.m
    sk, inn = m["skin"], m["cabin"]
    hull = K.skin("Mi35_Hull", F, BODY, HULL_X, N, sk)
    tail = K.skin("Mi35_Tail", F, BODY, TAIL_X, 16, sk)
    b.solid = K.skin("solid", F, BODY, HULL_X, N, sk)
    ins = K.Loft(_ST, .045)
    core = K.skin("core", F, ins, [.34] + [x for x in HULL_X if .36 < x < 6.4] + [6.43], N, inn)
    K.boolean(hull, core)
    # the hull is open under the canopies
    for nm, loft, ax in (("g", GUN, GUN_X), ("p", PIL, PIL_X)):
        K.boolean(hull, K.skin("c", F, K.Loft(loft.st, .03), ax[2:-1], N, m["cabin"]))
    # cabin doors, two halves a side, cut from the same shell
    def door(y0, y1, g):
        return K.round_poly([(DOOR_X[0] + g, y0 + g), (DOOR_X[1] - g, y0 + g), (DOOR_X[1] - g, y1 - g), (DOOR_X[0] + g, y1 - g)], .05)
    for sd, nm in ((1, "R"), (-1, "L")):
        for half, y0, y1 in (("Up", DOOR_SPLIT, DOOR_Y[1]), ("Low", DOOR_Y[0], DOOR_SPLIT)):
            d = K.copy(hull, "Mi35_CabinDoor_%s_%s" % (half, nm))
            K.boolean(d, K.prism_side("c", F, door(y0, y1, .003), sd * .55, sd * 1.3, m["edge"]), 'INTERSECT')
            if half == "Up":
                for x in WIN[:2]:
                    K.boolean(d, K.prism_side("c", F, win_poly(x), sd * .55, sd * 1.3, m["rubber"]))
            b.add("door_%s_%s" % (half, nm), d)
        K.boolean(hull, K.prism_side("c", F, door(DOOR_Y[0], DOOR_Y[1], 0), sd * .55, sd * 1.3, m["edge"]))
        for x in WIN[2:]:
            K.boolean(hull, K.prism_side("c", F, win_poly(x), sd * .55, sd * 1.3, m["rubber"]))
        for i, x in enumerate(WIN):
            g = K.skin("w", F, K.Loft(_ST, .018), xs(3.8, 6.4, .52), N, m["glass"])
            g.data.materials.append(m["rubber"])
            K.boolean(g, K.prism_side("c", F, win_poly(x), sd * .55, sd * 1.3, m["rubber"]), 'INTERSECT')
            K.drop_faces(g, lambda f, n: "Glass" not in n)
            b.add("doorglass_" + nm if i < 2 else "glass", g)
            rim = win_poly(x, -.008)
            b.add("door_Up_" + nm if i < 2 else "body", tube("wrim", [(px, py, sd * (BODY.half(px, py) + .002)) for px, py in rim + rim[:1]], .012, m["frame"], 4))
    b.add("body", hull)
    b.add("tail", tail)
    canopies(b)


def canopies(b):
    m = b.m
    sk = m["skin"]
    cuts = {"g": [], "p": []}
    side = lambda poly, sd, s0, r=.05: K.prism_side("c", F, K.round_poly(poly, r), sd * s0, sd * 1.0, m["rubber"])       # noqa: E731
    cuts["g"].append(K.prism_front("c", F, K.round_poly(P_WIND, .05), -.1, .43, m["rubber"]))
    cuts["p"].append(K.prism_front("c", F, K.round_poly(P_PWIND, .06), 1.35, 2.02, m["rubber"]))
    for sd in (1, -1):
        cuts["g"].append(side(P_GSIDE, sd, .035))
        cuts["p"].append(side(P_PQ, sd, .10))
        cuts["p"].append(side(P_PDOOR, sd, .20, .06))
    # the side panes stop short of the windscreens' frames
    pillar = K.prism_front("c", F, [(-.325, -.2), (.325, -.2), (.30, .70), (-.30, .70)], -.1, .335, m["rubber"])
    for c in cuts["g"][1:]:
        K.boolean(c, pillar, keep=True)
    S.delete([pillar])
    pillar = K.prism_front("c", F, [(-.325, .5), (.325, .5), (.29, 1.42), (-.29, 1.42)], 1.3, 2.06, m["rubber"])
    for c in cuts["p"][1:]:
        if c is not None:
            K.boolean(c, pillar, keep=True)
    S.delete([pillar])
    for key, loft, ax, other in (("g", GUN, GUN_X, PIL), ("p", PIL, PIL_X, GUN)):
        nm = "Gunner" if key == "g" else "Pilot"
        o = K.skin("Mi35_Canopy" + nm, F, loft, ax, N, sk)
        ix = [ax[0] + .03] + [x for x in ax if ax[0] + .05 < x < ax[-1] - .06] + [ax[-1] + (.05 if key == "g" else -.05)]
        cin = K.skin("c", F, K.Loft(loft.st, .028), ix, N, m["cabin"])
        K.boolean(o, cin)
        # nothing of it below the hull's skin or inside the neighbour
        K.boolean(o, K.skin("c", F, K.Loft(_ST, .02), HULL_X, N, m["cabin"]))
        ox = GUN_X if key == "p" else PIL_X
        K.boolean(o, K.skin("c", F, K.Loft(other.st, .012), ox, N, m["cabin"]))
        gl = K.skin("Mi35_Glass", F, K.Loft(loft.st, .010), ax, N, m["glass"])
        gl.data.materials.append(m["rubber"])
        allc = K.cutters(cuts[key], "panes")
        K.boolean(o, allc, keep=True)
        K.boolean(gl, allc, 'INTERSECT')
        K.drop_faces(gl, lambda f, n: "Glass" not in n)
        b.add("glass", gl)
        b.add("canopy", o)


# --- cowlings, wings, tail --------------------------------------------------------------------------
def build_top(b):
    m = b.m
    sk = m["skin"]
    b.add("cowl", K.skin("Mi35_EngineCowl", F, ENGINE, [2.98, 3.03, 3.10, 3.2, 3.29, 3.7, 4.1, 4.2, 4.225], 18, sk))
    h = K.skin("Mi35_Housing", F, HOUSING, [4.155, 4.17, 4.32, 4.9, 5.6, 6.43, 7.0, 7.4, 7.66, 7.85, 8.0, 8.15, 8.33, 8.5, 8.66, 8.82], 20, sk)
    # the oil cooler fan's round intake in the housing's front face
    c, ax = D(4.155, 2.23), F.dir(1, 0)
    K.boolean(h, K.lathe("c", [(.145, -.1), (.145, .30)], c, ax, m["duct"], 20))
    b.add("cowl", h)
    b.add("cowl", K.lathe("lip", [(.145, .02), (.155, -.03), (.175, -.04), (.19, -.02), (.195, .03)], c, ax, m["olive"], 22, caps=False))
    b.add("cowl", K.lathe("hubc", [(.0, .02), (.05, .05), (.07, .12), (.07, .3)], c, ax, m["metal"], 12))
    for k in range(9):
        a = 2 * math.pi * k / 9
        d = F.dir(0, math.sin(a), math.cos(a))
        b.add("cowl", K.foil("fan", [(c + d * r + ax * .14 - d.cross(ax) * .03, c + d * r + ax * .19 + d.cross(ax) * .03, ax, .10) for r in (.06, .144)], m["metal"], 3))
    for sd in (1, -1):
        # dust filter domes ahead of the intakes, their waists and bell mouths, hot air pipes
        c = D(2.44, 1.725, sd * .30)
        b.add("cowl", K.lathe("dome", [(.0, .0), (.10, .012), (.18, .05), (.235, .115), (.253, .19), (.243, .245), (.20, .27), (.16, .30)], c, ax, m["dome"], 24))
        b.add("cowl", K.lathe("neck", [(.16, .28), (.15, .36), (.17, .46)], c, ax, m["duct"], 20, caps=False))
        b.add("cowl", K.lathe("mouth", [(.17, .46), (.225, .37), (.258, .295), (.275, .30), (.283, .335), (.285, .42), (.28, .60)], c, ax, m["olive"], 24, caps=False))
        b.add("cowl", tube("bleed", [(2.60, 1.86, sd * .555), (2.56, 1.70, sd * .60), (2.62, 1.45, sd * .63), (2.82, 1.24, sd * .66), (3.05, 1.12, sd * .74)], .042, m["olive"], 8))
        suppressor(b, sd)
    # APU exhaust on the port shoulder, its intake to starboard; mast fairing
    b.add("cowl", K.lathe("apu", [(.095, -.18), (.095, .08), (.083, .08), (.08, -.10)], D(7.86, 2.06, -.40), F.dir(.1, .2, -1), m["exhaust"], 16, caps=False), K.lathe("apub", [(.08, 0), (0, .01)], D(7.86, 2.06, -.40), F.dir(.1, .2, -1), m["black"], 14, caps=False))
    b.add("cowl", S.uv_sphere("apui", D(7.62, 2.08, .44), 1.0, 14, 8, m["olive"], (.10, .24, .12)))
    b.add("cowl", K.lathe("mastf", [(.46, -.10), (.42, .02), (.30, .09), (.22, .13)], D(5.70, 2.47), F.dir(-.077, 1), m["olive"], 24))
    for x in (4.75, 5.05, 6.7, 7.0):
        for sd in (1, -1):
            b.add("cowl", tube("grip", [(x, 2.30, sd * .30), (x + .02, 2.33, sd * .325), (x + .13, 2.33, sd * .325), (x + .15, 2.30, sd * .30)], .009, m["steel"], 5))
    # wings
    for sd in (1, -1):
        secs = []
        for s, le, te, th in ((.70, (6.10, 1.29), (7.67, .80), .20), (2.36, (6.24, .97), (7.44, .60), .145), (2.41, (6.30, .945), (7.38, .61), .11)):
            secs.append((D(*le, sd * s), D(*te, sd * s), F.dir(.30, .95), th))
        w = K.foil("Mi35_Wing", secs, sk, 8, .012)
        K.boolean(w, b.solid, keep=True)
        w.data.set_sharp_from_angle(angle=math.radians(40))
        b.add("wing", w)
        b.add("wing", tube("wlamp", [(6.50, .86, sd * 2.41), (6.62, .83, sd * 2.43)], .035, m["red_lamp" if sd < 0 else "green_lamp"], 10))
        # hangers and the fairing where the wing meets the hull
        for s in (1.72,):
            b.add("wing", shell("pyl", [(5.98, sd * (s - .05), sd * (s + .05), .74, .84), (6.12, sd * (s - .075), sd * (s + .075), .66, .98), (6.95, sd * (s - .075), sd * (s + .075), .66, .86), (7.25, sd * (s - .04), sd * (s + .04), .68, .76)], m["olive"], .03))
    # fin: swept, cambered; the tail rotor's gearbox near its top
    fin = []
    for le, te, y, th in ((14.30, 15.93, 1.50, .24), (14.50, 16.02, 1.90, .235), (15.02, 16.33, 2.35, .21), (15.60, 16.68, 2.86, .18), (16.12, 17.00, 3.32, .155), (16.36, 17.20, 3.55, .14), (16.46, 17.24, 3.60, .06)):
        fin.append((D(le, y), D(te, y - .04), F.dir(0, 0, 1), th))
    b.add("fin", K.foil("Mi35_Fin", fin, sk, 9))
    st = []
    for s, a, z, th in ((-1.59, 14.66, 15.14, .03), (-1.54, 14.60, 15.17, .045), (-.12, 14.50, 15.24, .08), (.12, 14.50, 15.24, .08), (1.54, 14.60, 15.17, .045), (1.59, 14.66, 15.14, .03)):
        st.append((D(a, 1.60, s), D(z, 1.63, s), F.dir(0, 1), th))
    b.add("stab", K.foil("Mi35_Stab", st, sk, 7))
    # the tail rotor's gearbox and shaft housing out to port
    b.add("fin", S.uv_sphere("gbx", D(16.30, 3.22, -.05), 1.0, 14, 8, m["olive"], (.17, .24, .20)))
    b.add("fin", K.lathe("gbs", [(.15, .06), (.12, .22), (.095, .36), (.085, .50)], D(16.30, 3.22, 0), (-1, 0, 0), m["olive"], 16))
    # tail skid
    for sd in (1, -1):
        b.add("body", tube("ts", [(14.55, 1.24, sd * .13), (15.20, .37, .015 * sd)], .022, m["olive"], 7))
    b.add("body", tube("ts", [(15.42, 1.42, 0), (15.24, .37, 0)], .032, m["olive"], 8), box("tsp", (15.24, .345, 0), (.20, .03, .09), m["steel"], .008))


def suppressor(b, sd):
    """EVU exhaust box: a boat-shaped, ribbed body on a short neck, grille ahead, open behind."""
    m = b.m
    parts = []
    A = parts.append
    A(kit.beside(HOUSING, "evu", [(4.66, 1.36, 1.37, 2.02), (4.69, 1.40, 1.34, 2.05), (5.02, 1.45, 1.31, 2.09), (5.40, 1.43, 1.30, 2.09), (5.78, 1.30, 1.31, 2.01), (6.08, 1.12, 1.33, 1.88), (6.25, 1.00, 1.36, 1.76)], .075, m["olive"], .10))
    A(kit.beside(HOUSING, "evud", [(4.82, 1.10, 1.45, 1.95), (5.70, 1.10, 1.45, 1.88)], -.03, m["steel_d"], .03))
    ring = [(4.76, 1.42), (4.76, 1.70), (4.76, 1.98), (5.26, 1.95), (5.76, 1.91), (5.76, 1.66), (5.76, 1.42), (5.26, 1.42), (4.76, 1.42)]
    A(tube("evuf", [(x, y, K.half_of(HOUSING, x, y) + .004) for x, y in ring], .018, m["steel"], 6))
    A(box("evug", (4.658, 1.70, 1.155), (.012, .46, .30), m["black"]))
    for k in range(6):
        A(box("evul", (4.650, 1.70, 1.03 + k * .05), (.02, .48, .014), m["olive"]))
    A(box("evus", (4.87, 1.70, 1.427), (.20, .46, .014), m["black"], 0))
    for k in range(6):
        A(box("evut", (4.87, 1.505 + k * .078, 1.436), (.21, .018, .024), m["olive"]))
    for y in (1.44, 1.57, 1.70, 1.83, 1.95):
        t = (y - 1.70) / .4
        A(tube("evur", [(5.02, y, 1.448), (5.40, y, 1.428), (5.78, 1.66 + t * .34, 1.298), (6.08, 1.60 + t * .26, 1.118)], .011, m["olive"], 5))
    for x in (5.32, 5.78):
        A(tube("evub", [(x, 1.33, .98), (x, 1.19, .80)], .018, m["steel"], 6))
    ob = S.join("evu", parts)
    b.add("cowl", ob if sd > 0 else K.mirrored(ob))


# --- landing gear, sensors, aerials ------------------------------------------------------------------
NOSE_W, MAIN_W = (2.407, -.947, .14), (6.72, -.504, 1.47)


def build_gear(b):
    m = b.m
    nx, ny, ns = NOSE_W
    b.add("body", box("nwell", (2.36, -.455, 0), (.86, .012, .42), m["black"]))
    for sd in (1, -1):
        b.add("body", wheel("nw", D(nx, ny, sd * ns), .24, .15, m))
        b.add("body", tube("nbr", [(2.72, -.44, sd * .13), (2.20, -.62, sd * .03)], .022, m["olive"], 7))
        b.add("body", box("nwd", (2.36, -.53, sd * .235), (.80, .17, .014), m["olive"], .004))
    b.add("body", tube("nstrut", [(2.12, -.42, 0), (2.14, -.72, 0)], .055, m["olive"], 12), tube("npist", [(2.14, -.70, 0), (2.15, -.84, 0)], .038, m["chrome"], 12),
          tube("narm", [(2.13, -.83, 0), (2.26, -.93, 0), (nx, ny, 0)], .042, m["olive"], 10), tube("naxle", [(nx, ny, -ns), (nx, ny, ns)], .028, m["steel"], 10),
          tube("ntie", [(2.05, -.55, 0), (2.00, -.70, 0), (2.10, -.83, 0)], .02, m["olive"], 6))
    mx, my, ms = MAIN_W
    for sd in (1, -1):
        b.add("body", wheel("mw", D(mx, my, sd * ms), .36, .24, m))
        ax = (mx, my, sd * (ms - .20))
        b.add("body", tube("axle", [ax, (mx, my, sd * ms)], .04, m["steel"], 10))
        # the lower arm out of the belly's flank, the shock strut above it
        root = (6.46, -.06, sd * (BODY.half(6.46, -.06) - .04))
        b.add("body", tube("arm", [root, (6.62, -.33, sd * 1.05), ax], .065, m["olive"], 10, [.075, .065, .05]))
        b.add("body", tube("drag", [(7.12, -.12, sd * (BODY.half(7.12, -.12) - .04)), (6.67, -.41, sd * 1.15)], .04, m["olive"], 9))
        top = (6.50, .48, sd * (BODY.half(6.50, .48) - .03))
        mid = (6.62, .03, sd * 1.04)
        b.add("body", tube("shock", [top, mid], .058, m["olive"], 12), tube("rod", [mid, (6.70, -.40, sd * 1.22)], .034, m["chrome"], 10))
        b.add("body", tube("lug", [(6.50, .48, sd * .80), (6.50, .48, sd * .92)], .055, m["steel"], 10))


def build_small(b):
    m = b.m
    # --- sensors under the nose: the stabilised ball on its box to starboard, the sight pod to port
    b.add("body", shell("ballbox", [(.74, .20, .56, -.47, -.28), (.82, .16, .60, -.52, -.22), (1.22, .16, .60, -.52, -.22), (1.34, .22, .54, -.46, -.28)], m["ball"], .05))
    c = D(1.02, -.70, .38)
    b.add("body", K.lathe("balln", [(.17, .06), (.19, .16), (.18, .22)], c, F.dir(0, 1), m["ball"], 20, caps=False), S.uv_sphere("ball", c, .235, 22, 14, m["ball"]))
    for u, v, r in ((-.07, .05, .075), (.085, .06, .05), (.01, -.085, .04)):
        n = (F.dir(-1, 0) * .2 + F.dir(0, 1) * v + F.dir(0, 0, 1) * u).normalized()
        b.add("body", K.lathe("balle", [(r * 1.18, -.012), (r * 1.12, .008), (r, .006), (0, .004)], c + n * (.235 ** 2 - r ** 2) ** .5, n, m["lens"], 14, caps=False))
    p0, ax = D(.44, -.60, -.33), F.dir(1, 0)
    b.add("body", K.lathe("pod", [(0, .012), (.105, .0), (.125, .01), (.15, .05), (.158, .16), (.158, .50), (.14, .72), (.10, .86), (0, .92)], p0, ax, m["olive"], 20))
    b.add("body", K.lathe("podl", [(0, -.016), (.09, -.012), (.105, -.004)], p0, ax, m["lens"], 18, caps=False))
    b.add("body", shell("podm", [(.62, -.42, -.24, -.50, -.30), (.70, -.45, -.21, -.52, -.28), (1.08, -.45, -.21, -.52, -.28), (1.18, -.42, -.24, -.50, -.30)], m["olive"], .04))
    b.sight = D(.42, -.60, -.33)
    # air data boom over the gunner's canopy (starboard), its vanes
    b.add("body", tube("boom", [(.42, .785, .15), (.05, .775, .15), (-1.15, .75, .15)], .022, m["olive"], 8, [.028, .024, .014]))
    b.add("body", tube("vane", [(-.98, .67, .15), (-.98, .83, .15)], .007, m["steel"], 5), tube("vane", [(-.90, .755, .06), (-.90, .755, .24)], .007, m["steel"], 5))
    b.add("body", box("boomb", (.41, .762, .15), (.08, .05, .05), m["olive"], .01))
    # wire cutter ahead of the pilot's windscreen, wipers, mirror
    b.add("body", tube("wip", [(.20, .16, .12), (.27, .55, .20)], .008, m["black"], 5), tube("wip", [(1.50, .93, .10), (1.72, 1.24, .17)], .008, m["black"], 5))
    # flare blocks: three a side on the rear flanks
    for sd in (1, -1):
        for i in range(3):
            x = 7.86 + i * .27
            sw = BODY.half(x, 1.12)
            b.add("body", box("uv", (x, 1.12, sd * (sw + .02)), (.25, .20, .13), m["olive"], .008), box("uvf", (x, 1.12, sd * (sw + .087)), (.21, .16, .006), m["black"]))
            for k in range(3):
                b.add("body", box("uvg", (x - .053 + k * .053, 1.12, sd * (sw + .09)), (.008, .16, .006), m["olive"]))
        # radar warning blisters, position lights, formation of small scoops along the skirt
        b.add("body", S.uv_sphere("rwr", D(3.16, .86, sd * .845), 1.0, 12, 8, m["olive"], (.05, .16, .08)))
        b.add("body", K.lathe("rwrt", [(.06, 0), (.055, .06), (.03, .10), (0, .11)], D(1.72, .30, sd * (BODY.half(1.72, .30) - .01)), F.dir(-.2, .1, sd), m["radome"], 12, caps=False))
        for x in (.70, 1.02):
            b.add("body", box("scp", (x, -.13, sd * (BODY.half(x, -.13) + .004)), (.13, .05, .02), m["black"], .004))
        for x, y in ((4.0, -.20), (4.55, -.20), (5.35, -.20), (5.75, -.20)):
            pts = K.round_poly([(x - .10, y - .045), (x + .10, y - .045), (x + .10, y + .045), (x - .10, y + .045)], .045)
            b.add("body", tube("port", [(px, py, sd * (BODY.half(px, py) + .001)) for px, py in pts + pts[:1]], .007, m["frame"], 4))
        # door hinges and the gutter over the cabin door
        b.add("body", tube("gut", [(3.80, 1.175, sd * (BODY.half(3.8, 1.175) + .006)), (5.23, 1.175, sd * (BODY.half(5.23, 1.175) + .006))], .013, m["frame"], 6))
        for x in (3.98, 5.05):
            b.add("body", box("dhg", (x, 1.145, sd * (BODY.half(x, 1.13) + .006)), (.09, .05, .03), m["steel"], .005))
        # crew steps
        for x in (1.95, 2.5):
            b.add("body", tube("step", [(x, .12, sd * BODY.half(x, .12)), (x, .10, sd * (BODY.half(x, .1) + .06)), (x + .16, .10, sd * (BODY.half(x + .16, .1) + .06)), (x + .16, .12, sd * BODY.half(x + .16, .12))], .010, m["steel"], 5))
    # Doppler radar fairing under the boom, blade aerials, beacon, strobe lights, wire aerials
    b.add("body", shell("dop", [(10.02, -.19, .19, .44, .60), (10.08, -.23, .23, .34, .62), (11.02, -.21, .21, .50, .78), (11.10, -.17, .17, .58, .78)], m["radome"], .06))
    for x0 in (10.35, 12.05):
        b.add("body", K.foil("ant", [(D(x0, 1.92), D(x0 + .26, 1.92), F.dir(0, 0, 1), .035), (D(x0 + .24, 2.25), D(x0 + .37, 2.25), F.dir(0, 0, 1), .02)], m["olive"], 4))
    b.add("body", K.lathe("bcn", [(.07, -.01), (.065, .05), (.045, .085), (0, .10)], D(9.35, 1.935), F.dir(0, 1), m["red_lamp"], 14, caps=False), K.lathe("bcn2", [(.07, 0), (.065, .05), (.05, .08), (0, .09)], D(5.2, -.465), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    for x in (11.2, 13.4):
        b.add("body", K.lathe("fl", [(.05, -.01), (.045, .025), (.02, .04), (0, .042)], D(x, 1.936), F.dir(0, 1), m["radome"], 10, caps=False))
    for sd in (1, -1):
        b.add("body", tube("wire", [(14.62, 1.63, sd * 1.55), (8.75, 1.86, sd * .42)], .006, m["steel"], 4), tube("wp", [(8.75, 1.76, sd * .40), (8.75, 1.88, sd * .43)], .012, m["steel"], 6))
    b.add("body", K.lathe("tl", [(.04, 0), (.038, .05), (0, .075)], D(17.22, 3.50), F.dir(1, 0), m["lamp"], 10, caps=False))
    b.add("body", K.lathe("ll", [(.095, -.03), (.10, .02), (.085, .025), (.08, .01), (0, 0)], D(1.70, -.435, -.24), F.dir(-.3, -1), m["lamp"], 14, caps=False))


# --- weapons ---------------------------------------------------------------------------------------------
GUN_AT = (.27, -.36)                          # the turret's pivot
POD_S, POD_Y, POD_X = 1.72, .38, (5.45, 7.55)
ATAKA_X = (5.90, 7.73)
ATAKA_AT = [(sd * (2.10 + .20 * c), y) for y in (.50, .29) for c in (0, 1) for sd in (-1, 1)]      # upper row first, port then starboard


def build_weapons(b):
    m = b.m
    # NPPU-23: a ball turret in the chin, the twin-barrelled GSh-23L
    gx, gy = GUN_AT
    piv = b.gun_pivot = D(gx, gy, 0)
    up = F.dir(0, 1)
    b.add("gun_mount", K.lathe("ring", [(.27, -.04), (.285, .0), (.27, .03), (.24, .035)], piv, -up, m["steel_d"], 24, caps=False))
    b.add("gun_yaw", K.lathe("tur", [(.25, -.02), (.245, .06), (.21, .14), (.13, .20), (0, .215)], piv, -up, m["olive"], 22, caps=False))
    for s in (1, -1):
        b.add("gun_yaw", box("cheek", (gx - .16, gy - .07, s * .125), (.26, .17, .035), m["olive"], .015))
    b.add("gun_pitch", box("brch", (gx - .13, gy - .075, 0), (.40, .13, .15), m["steel_d"], .02), box("feed", (gx - .02, gy - .02, 0), (.16, .10, .17), m["steel_d"], .02))
    ax = F.dir(-1, 0)
    for s in (1, -1):
        b.add("gun_pitch", K.lathe("brl", [(.034, .28), (.034, .50), (.024, .52), (.022, 1.28), (.030, 1.29), (.032, 1.44), (.026, 1.45), (.013, 1.45), (.012, 1.35)], D(gx, gy - .075, s * .034), ax, m["gunmetal"], 12, caps=False))
    for t in (.62, .88, 1.14):
        b.add("gun_pitch", box("clamp", (gx - t, gy - .075, 0), (.03, .062, .13), m["steel_d"], .006))
    b.muzzle = D(gx - 1.45, gy - .075, 0)
    b.add("gun_flash", S.cylinder("DoorGun_Flash_L", b.muzzle, b.muzzle + ax * .45, .10, .01, 10, m["flash"]))
    # B-8V20A pods: ribbed drums with twenty tubes
    fw = F.dir(-1, 0)
    b.pods = []
    for sd in (-1, 1):
        x0, x1 = POD_X
        c = D(x0, POD_Y, sd * POD_S)
        L = x1 - x0
        b.add("wing", K.lathe("b8", [(.235, .0), (.258, .012), (.262, .05), (.262, L * .30), (.268, L * .31), (.268, L * .33), (.262, L * .34), (.262, L * .66), (.268, L * .67), (.268, L * .69), (.262, L * .70), (.26, L * .84), (.235, L * .95), (.19, L)], c, -fw, m["pod"], 28, caps=False))
        b.add("wing", K.lathe("b8f", [(0, .004), (.236, .004)], c, -fw, m["pod_d"], 28, caps=False), K.lathe("b8r", [(.192, L - .01), (0, L - .02)], c, -fw, m["pod_d"], 24, caps=False))
        u, r = F.dir(0, 1), F.dir(0, 0, 1)
        for n, rad in ((1, 0), (7, .092), (12, .183)):
            for k in range(n):
                a = 2 * math.pi * k / n
                p = c + (u * math.sin(a) + r * math.cos(a)) * rad
                b.add("wing", K.lathe("t", [(.034, .004), (.036, -.013), (.0405, -.012), (.0405, .02)], p, -fw, m["steel_d"], 8, caps=False), K.lathe("th", [(0, -.004), (.036, -.004)], p, -fw, m["black"], 8, caps=False))
        for x in (6.25, 6.85):
            b.add("wing", box("lugb", (x, .655, sd * POD_S), (.10, .06, .06), m["steel"], .008))
        b.pods.append(c)
    # Ataka rack: a beam under the wing tip carrying the tubes two over two
    for sd in (-1, 1):
        b.add("wing", shell("rackb", [(6.10, sd * 2.12, sd * 2.28, .60, .70), (6.22, sd * 2.10, sd * 2.30, .58, .80), (7.10, sd * 2.10, sd * 2.30, .58, .72), (7.25, sd * 2.14, sd * 2.26, .60, .66)], m["olive"], .02))
        for x in (6.32, 7.12):
            b.add("wing", box("rackp", (x, .40, sd * 2.20), (.07, .42, .030), m["olive"], .006))
            for y in (.395, ):
                b.add("wing", box("rackh", (x, y, sd * 2.20), (.07, .035, .36), m["olive"], .006))
    b.ataka = []
    for i, (s, y) in enumerate(ATAKA_AT):
        x0, x1 = ATAKA_X
        c = D(x0, y, s)
        L = x1 - x0
        o = [K.lathe("tb", [(.080, .0), (.092, .008), (.092, .06), (.079, .07), (.079, .46), (.086, .47), (.086, .53), (.079, .54), (.079, 1.28), (.086, 1.29), (.086, 1.35), (.079, 1.36), (.079, L - .08), (.092, L - .07), (.092, L), (.07, L)], c, -fw, m["tube"], 14, caps=False),
             K.lathe("tf", [(0, -.018), (.05, -.012), (.081, .004)], c, -fw, m["tcap"], 14, caps=False), K.lathe("tr", [(.071, L - .003), (0, L - .003)], c, -fw, m["black"], 12, caps=False)]
        b.ataka.append((c, o))


# --- rotors ---------------------------------------------------------------------------------------------------
def build_rotors(b):
    """The Mi-28 head the Mi-35M carries: a flat titanium star with elastomeric bearings, five
    glass-fibre blades with swept tips; the swashplate; the four-blade X tail rotor."""
    m = b.m
    up = Vector((0, 0, 1))
    H = HUB
    A = lambda ob: b.add("rotor", ob)       # noqa: E731
    A(K.lathe("hubb", [(.10, -.44), (.10, -.16), (.17, -.13), (.27, -.10), (.29, -.07), (.29, .07), (.27, .10), (.16, .13), (.15, .20)], H, up, m["steel_d"], 20))
    # vibration damper: a small star of pendulum weights on top
    A(K.lathe("vib", [(.15, .20), (.10, .22), (.10, .26), (.13, .28), (.13, .33), (.10, .35), (0, .36)], H, up, m["steel"], 16, caps=False))
    for k in range(5):
        a = math.radians(90 + 72 * k)
        R = lambda r, t=0.0, z=0.0, a=a: H + Vector((math.cos(a) * r - math.sin(a) * t, math.sin(a) * r + math.cos(a) * t, z))    # noqa: E731
        dr = R(1) - H
        ap = a + math.radians(36)
        d2 = Vector((math.cos(ap), math.sin(ap), 0))
        A(S.tube("arm", [H + d2 * .08 + up * .27, H + d2 * .27 + up * .27], .022, 6, m["steel_d"], True))
        A(K.lathe("wt", [(0, -.045), (.07, -.04), (.085, -.02), (.085, .02), (.07, .04), (0, .045)], H + d2 * .32 + up * .27, up, m["black"], 14))
        # star arm: two cheeks round the elastomeric bearing
        for z in (.075, -.075):
            A(K.foil("chk", [(R(.18, -.13, z), R(.18, .13, z), up, .035), (R(.40, -.10, z), R(.40, .10, z), up, .035), (R(.52, -.07, z), R(.52, .07, z), up, .03)], m["steel"], 3))
        A(S.cylinder("elb", R(.44, 0, -.06), R(.44, 0, .06), .075, None, 14, m["rubber"]))
        A(K.lathe("slv", [(.05, .40), (.085, .50), (.10, .54), (.10, .60), (.082, .62), (.078, .80), (.09, .82), (.09, .88), (.05, .90)], H, dr, m["steel_d"], 14))
        # hydraulic damper beside the arm, pitch horn and link to the swashplate
        A(K.lathe("damp", [(.03, .0), (.05, .01), (.05, .24), (.022, .25), (.022, .40)], R(.27, .16, .02), R(.66, .115, .02) - R(.27, .16, .02), m["steel"], 10))
        A(S.tube("dbr", [R(.24, .06, .02), R(.27, .16, .02)], .024, 6, m["steel_d"], True))
        A(S.tube("dbr", [R(.60, .05, .02), R(.665, .115, .02)], .022, 6, m["steel_d"], True))
        A(S.tube("horn", [R(.66, -.06), R(.60, -.17), R(.42, -.20, -.01)], .026, 7, m["steel_d"], True))
        A(S.tube("plink", [R(.42, -.20, -.01), R(.36, -.17, -.40)], .017, 7, m["chrome"], True))
        # blade: forged cuff, swept-back paddle, 0.67 m chord with a swept tip
        cone = .030
        def sec(r, lead, trail, th, tw):
            z = (r - .90) * cone - .012 * max(r - 5.0, 0) ** 2 * .25
            tr = math.radians(tw)
            return (R(r, -lead * math.cos(tr), z + lead * math.sin(tr)), R(r, trail * math.cos(tr), z - trail * math.sin(tr)), up, th)
        bl = [sec(.86, .06, .06, .085, 8), sec(1.05, .075, .075, .075, 8), sec(1.35, .09, .10, .06, 8), sec(1.62, .13, .24, .045, 8), sec(1.92, .16, .49, .042, 8)]
        for i in range(1, 8):
            r = 1.92 + (7.95 - 1.92) * i / 7
            bl.append(sec(r, .16, .50, .042 - .016 * i / 7, 8 - 5.5 * i / 7))
        bl += [sec(8.35, .06, .50, .022, 2.2), sec(8.65, -.10, .46, .012, 2.0)]
        A(K.foil("Mi35_Blade%d" % (k + 1), bl, m["blade"], 6))
        for rr in (.95, 1.04):
            for tt in (-.03, .03):
                A(S.cylinder("bolt", R(rr, tt, -.05 + (rr - .9) * cone), R(rr, tt, .055 + (rr - .9) * cone), .015, None, 6, m["steel"]))
        for r0 in (6.35, 6.95):
            z = (r0 - .90) * cone - .012 * (r0 - 5) ** 2 * .25
            A(box_at("tab", R(r0, .54, z - .02), dr, (.42, .10, .006), m["blade"]))
    A(K.lathe("swr", [(.12, -.44), (.25, -.445), (.275, -.43), (.275, -.38), (.25, -.365), (.18, -.36), (.12, -.33)], H, up, m["steel_d"], 24))
    for k in range(5):
        a = math.radians(90 + 72 * k) - math.atan2(.17, .36)
        d = Vector((math.cos(a), math.sin(a), 0))
        A(S.tube("sarm", [H + d * .22 + up * -.40, H + d * .34 + up * -.402, H + d * .42 + up * -.40], .04, 8, m["steel_d"], True, [.05, .038, .032]))
    b.add("cowl", K.lathe("sws", [(.12, -.51), (.30, -.515), (.34, -.495), (.34, -.455), (.12, -.45)], H, up, m["steel"], 24))
    b.add("cowl", K.lathe("mast", [(.13, -.66), (.125, -.50), (.10, -.44)], H, up, m["steel_d"], 18))
    for a in (90, 210, 330):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        b.add("cowl", S.tube("srv", [H + d * .30 + up * -.50, H + d * .32 + up * -.68], .022, 7, m["chrome"], True))
    # tail rotor: two teetering pairs crossed at 35 degrees, one a hand's width outboard of the other
    th = D(16.30, 3.22, -.62)
    b.tail_hub = th
    ax = Vector((-1, 0, 0))
    T = lambda ob: b.add("tailrotor", ob)        # noqa: E731
    T(K.lathe("thub", [(.05, -.12), (.085, -.11), (.085, -.06), (.055, -.05), (.055, .05), (.075, .06), (.075, .20), (.04, .22), (.04, .27), (0, .28)], th, ax, m["steel_d"], 16))
    fy, uz = Vector((0, 1, 0)), Vector((0, 0, 1))
    for k in range(4):
        a = math.radians((55, 90, 235, 270)[k])
        off = ax * (.02 if k % 2 else .14)
        rd = uz * math.sin(a) + fy * math.cos(a)
        tn = uz * math.cos(a) - fy * math.sin(a)
        o = th + off
        T(S.tube("tarm", [o + rd * .03, o + rd * .30, o + rd * .46], .045, 8, m["steel_d"], True, [.06, .05, .045]))
        T(S.cylinder("tbr", o + rd * .22 - tn * .075, o + rd * .22 + tn * .075, .03, None, 8, m["steel"]))
        T(S.tube("tph", [o + rd * .36 + tn * .10 + ax * .02, th + ax * .24 + rd * .06 + tn * .03], .011, 5, m["chrome"], True))
        T(S.tube("tphb", [o + rd * .36, o + rd * .36 + tn * .10 + ax * .02], .018, 5, m["steel_d"], True))
        tw = math.radians(8)
        def ts(r, c, t):
            q = tn * math.cos(tw) + ax * math.sin(tw)
            return (o + rd * r + q * c * .35, o + rd * r - q * c * .65, ax * math.cos(tw) - tn * math.sin(tw), t)
        T(K.foil("tbl", [ts(.42, .10, .05), ts(.56, .16, .04), ts(.66, .30, .032), ts(1.75, .30, .024), ts(1.90, .27, .014)], m["blade_t"], 6))
        T(K.foil("tbt", [ts(1.62, .305, .0275), ts(1.72, .305, .0265)], m["tipred"], 6))


def box_at(name, c, along, size, mat):
    """A flat plate at c, its length along a blade."""
    d = along.normalized()
    t = Vector((-d.y, d.x, 0))
    u = Vector((0, 0, 1))
    L, W, h = (v / 2 for v in size)
    vs = [c + d * (L * i) + t * (W * j) + u * (h * k) for k in (-1, 1) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    ob = S.mesh_object(name, vs, [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)
    S.fix_normals(ob)
    return ob

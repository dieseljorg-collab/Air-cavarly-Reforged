"""Mi-17V-5 outside: the Mi-8MT airframe with the solid "dolphin" nose, the flat loading ramp,
exhaust suppressors, FLIR ball and cockpit armour (nose and suppressors from photos of 742 black,
the ramp tail from the Mi-171Sh sheet at drawingdatabase.com/mil-mi-17). The airframe is measured off the Mi-8MT sheet at drawingdatabase.com/mil-mi-8 (1/72 four
views with fuselage cross-sections 1-13, 163 px/m).

Drawing frame: x aft of the nose glass, y above the datum line through the cabin windows,
s starboard, metres. In brackets: where a number was read.
"""
import math
from functools import partial

import bpy
from mathutils import Vector

import heli_lib as S
import mil_ball
import mil_lib as K
from mil_lib import SKIN

PITCH = 4.43                   # the sheet's ground line: the fuselage sits nose-up, the mast upright
X_MAST = 5.43                  # hub in the side view
HUB_Y = 2.62
GROUND = lambda x: -2.249 + 0.0775 * x          # noqa: E731
_c, _s = math.cos(math.radians(PITCH)), math.sin(math.radians(PITCH))
# the mast leans forward by PITCH in the fuselage, so it stands upright over the origin
_foot = X_MAST + (HUB_Y - GROUND(X_MAST)) * math.tan(math.radians(PITCH))
_len = (HUB_Y - GROUND(_foot)) / _c
F = K.Frame(X_MAST + _len * _s, HUB_Y - _len * _c, PITCH)
D = F.D
HUB = D(X_MAST, HUB_Y)

# --- skins ---------------------------------------------------------------------------------------
# pod: x, y_bottom, y_widest, y_top, half width, n top, n bottom
POD = K.Loft([
    (0.000, -0.56, -0.53, -0.50, 0.05, 2.1, 2.1),
    (0.030, -0.72, -0.54, -0.31, 0.27, 2.2, 2.2),
    (0.090, -0.85, -0.55, -0.215, 0.45, 2.1, 2.3),
    (0.175, -0.92, -0.56, -0.10, 0.60, 1.95, 2.4),
    (0.330, -1.005, -0.56, 0.12, 0.79, 1.85, 2.5),
    (0.560, -1.075, -0.55, 0.42, 0.97, 1.95, 2.7),
    (0.840, -1.125, -0.53, 0.600, 1.095, 2.08, 2.9),
    (1.180, -1.160, -0.50, 0.745, 1.180, 2.2, 3.1),
    (1.700, -1.195, -0.52, 0.845, 1.240, 2.85, 3.4),
    (2.180, -1.210, -0.55, 0.890, 1.262, 3.6, 3.6),
    (2.600, -1.215, -0.55, 0.905, 1.278, 3.9, 3.6),
    (7.400, -1.215, -0.55, 0.900, 1.278, 3.9, 3.8),
    (7.620, -1.195, -0.52, 0.900, 1.276, 3.9, 4.4),
    (7.800, -1.105, -0.47, 0.898, 1.272, 3.9, 4.8),
    (8.270, -0.790, -0.30, 0.893, 1.255, 3.8, 5.0),
    (8.830, -0.410, 0.00, 0.880, 1.210, 3.5, 5.0),
    (9.400, -0.025, 0.28, 0.850, 1.140, 3.2, 5.0),
    (9.850, 0.280, 0.48, 0.800, 1.070, 3.0, 4.6),
    (10.080, 0.435, 0.57, 0.755, 1.010, 2.8, 4.0),
    (10.200, 0.520, 0.60, 0.710, 0.920, 2.6, 3.2),
    (10.270, 0.590, 0.63, 0.670, 0.760, 2.4, 2.6),
])
BOOM = K.Loft([
    (6.900, 0.55, 0.92, 1.50, 0.70, 2.0, 2.0),
    (8.050, 0.60, 0.92, 1.585, 0.790, 2.1, 2.0),
    (9.170, 0.56, 0.98, 1.560, 0.640, 2.05, 2.0),
    (9.860, 0.525, 1.03, 1.532, 0.535, 2.0, 2.0),
    (10.900, 0.566, 1.04, 1.507, 0.470, 2.0, 2.0),
    (16.360, 0.893, 1.15, 1.404, 0.265, 2.0, 2.0),
    (16.900, 0.905, 1.13, 1.385, 0.225, 2.0, 2.0),
    (17.300, 0.945, 1.12, 1.330, 0.170, 2.0, 2.0),
    (17.420, 1.000, 1.12, 1.240, 0.110, 2.0, 2.0),
])
MT = False                     # True: the round-nosed Mi-8MT with clamshell doors (see use_mt)


def use_mt():
    """Turn this into the Mi-8MT of the sheet: glass nose, round exhausts, rounded clamshell tail,
    weapon racks. Call it before mi17_in is imported, which takes the skin's shape from here."""
    global MT, POD
    MT = True
    POD = K.Loft([r for r in POD.st if r[0] < 7.0] + [
        (7.400, -1.215, -0.55, 0.900, 1.278, 3.9, 3.7), (7.800, -1.205, -0.53, 0.898, 1.268, 3.9, 3.4), (8.200, -1.170, -0.49, 0.893, 1.238, 3.8, 3.1),
        (8.600, -1.090, -0.42, 0.880, 1.175, 3.5, 2.8), (9.000, -0.935, -0.31, 0.862, 1.065, 3.2, 2.5), (9.300, -0.760, -0.20, 0.840, 0.945, 3.0, 2.35),
        (9.600, -0.505, -0.03, 0.800, 0.790, 2.8, 2.2), (9.850, -0.205, 0.15, 0.750, 0.615, 2.6, 2.1), (10.000, 0.035, 0.29, 0.700, 0.480, 2.4, 2.05),
        (10.110, 0.250, 0.41, 0.640, 0.340, 2.2, 2.0), (10.180, 0.420, 0.50, 0.590, 0.190, 2.1, 2.0), (10.210, 0.505, 0.525, 0.545, 0.05, 2.0, 2.0)])


# engine cowling: half sections from the deck to the top (s, y); section 4
ENGINE = K.Profile([
    (2.72, [(.70, .86), (.69, 1.04), (.67, 1.20), (.61, 1.36), (.52, 1.47), (.39, 1.515), (.20, 1.50), (0, 1.44)]),
    (2.95, [(.79, .86), (.755, 1.06), (.725, 1.25), (.665, 1.41), (.565, 1.53), (.43, 1.59), (.22, 1.585), (0, 1.545)]),
    (3.40, [(.85, .86), (.80, 1.07), (.765, 1.27), (.70, 1.46), (.60, 1.59), (.45, 1.655), (.23, 1.67), (0, 1.65)]),
    (4.10, [(.91, .86), (.84, 1.07), (.78, 1.28), (.71, 1.47), (.62, 1.60), (.47, 1.67), (.25, 1.69), (0, 1.68)]),
    # the edge rolls in onto the housing behind
    (4.125, [(.88, .86), (.79, 1.06), (.725, 1.265), (.655, 1.44), (.57, 1.56), (.44, 1.63), (.24, 1.65), (0, 1.64)]),
])
# gearbox and fan housing; sections 5, 6 and 7
HOUSING = K.Profile([
    (3.97, [(.915, .86), (.81, 1.12), (.752, 1.30), (.68, 1.46), (.587, 1.61), (.46, 1.70), (.345, 1.80), (.285, 1.93), (.165, 2.02), (0, 2.045)]),
    (4.30, [(.918, .86), (.82, 1.12), (.752, 1.30), (.68, 1.46), (.595, 1.61), (.485, 1.72), (.375, 1.84), (.305, 1.965), (.175, 2.06), (0, 2.09)]),
    (4.80, [(.920, .86), (.83, 1.11), (.752, 1.30), (.68, 1.46), (.605, 1.61), (.525, 1.75), (.440, 1.88), (.350, 2.00), (.200, 2.09), (0, 2.12)]),
    (5.50, [(.920, .86), (.84, 1.10), (.752, 1.30), (.68, 1.457), (.61, 1.61), (.548, 1.75), (.480, 1.887), (.390, 2.01), (.220, 2.075), (0, 2.09)]),
    (6.28, [(.910, .86), (.83, 1.09), (.745, 1.29), (.67, 1.45), (.60, 1.61), (.545, 1.76), (.485, 1.90), (.395, 2.02), (.220, 2.10), (0, 2.12)]),
    (7.20, [(.860, .86), (.76, 1.03), (.655, 1.20), (.575, 1.36), (.545, 1.50), (.530, 1.65), (.500, 1.81), (.415, 1.97), (.220, 2.09), (0, 2.12)]),
    (7.48, [(.800, .86), (.70, 1.03), (.590, 1.20), (.500, 1.36), (.465, 1.49), (.445, 1.60), (.410, 1.72), (.335, 1.85), (.175, 1.955), (0, 1.98)]),
    (7.70, [(.700, .86), (.60, 1.03), (.480, 1.19), (.380, 1.33), (.330, 1.43), (.300, 1.52), (.265, 1.60), (.205, 1.67), (.105, 1.72), (0, 1.735)]),
    (7.86, [(.550, .86), (.47, 1.00), (.360, 1.12), (.260, 1.22), (.210, 1.30), (.170, 1.38), (.140, 1.44), (.110, 1.49), (.060, 1.53), (0, 1.54)]),
])



def roof_y(x, s):
    """Height of the cabin roof's skin at half width s."""
    lo, hi = 0.0, 1.0
    for _ in range(30):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if POD.half(x, mid) > s else (lo, mid)
    return lo


def seated(prof):
    """The cowling's bottom edge follows the roof's curve and sinks 25 mm into it: no gap under it."""
    return K.Profile([(x, [(k[0][0], roof_y(x, k[0][0]) - .025)] + k[1:]) for x, k in prof.st])


ENGINE, HOUSING = seated(ENGINE), seated(HOUSING)

# --- openings -------------------------------------------------------------------------------------
FLOOR_Y = -1.03
WINDOWS_L = [3.436, 4.33, 5.25, 5.95, 6.92]
WINDOW_Y, WINDOW_R = -0.067, 0.185
DOOR_X = (2.335, 3.110)                  # sliding door, both sides (Mi-8MTV-5 / Mi-171Sh have two)
DOOR_YB, DOOR_YT = -1.075, 0.350
# front view panes (s, y), starboard half; the middle ones are symmetric
PANE_C = [(-.285, -.205), (.285, -.205), (.215, .47), (-.215, .47)]
PANE_2 = [(.335, -.205), (.715, -.265), (.625, .385), (.265, .465)]
PANE_LC1 = [(-.275, -.635), (.275, -.635), (.275, -.265), (-.275, -.265)]
# side view panes (x, y)
PANE_3 = [(.15, -.13), (.675, -.375), (.86, -.375), (1.117, .26), (.847, .375), (.40, .56)]
PANE_3F = [(.775, -.33), (1.5, -.60), (1.5, .60), (.655, .60)]     # its inner edge, front view
PANE_P = [(1.015, -.40), (1.68, -.40), (1.68, .305), (1.245, .305)]
# the loading ramp: a flat door in the sloping underside, hinged at the cabin sill
RAMP_X, RAMP_S = (7.66, 9.90), 0.96
RAMP_HINGE = (7.65, -1.185)
RAMP_OPEN = 43.0               # degrees down to the ground
# the Mi-8's clamshell doors: under this line, aft of the slanting frame; each turns on two hinges on that frame
CLAM = [(8.15, .36), (10.6, .478), (10.6, -2.2), (7.52, -2.2), (7.52, -1.06)]
CLAM_HINGE = ((7.66, -.80), (8.03, .12))
CLAM_OPEN = 105.0
# the solid nose: x, y_bottom, y_widest, y_top, half width, exponents (photo of 742 black)
CONE = K.Loft([
    (-0.620, -0.52, -0.50, -0.48, 0.03, 2.0, 2.0),
    (-0.590, -0.60, -0.505, -0.42, 0.125, 2.0, 2.0),
    (-0.500, -0.68, -0.515, -0.375, 0.245, 2.0, 2.0),
    (-0.350, -0.77, -0.53, -0.325, 0.39, 2.1, 2.1),
    (-0.150, -0.87, -0.545, -0.275, 0.55, 2.2, 2.2),
    (0.080, -0.955, -0.55, -0.232, 0.70, 2.3, 2.3),
    (0.250, -1.000, -0.555, -0.225, 0.785, 2.3, 2.4),
    (0.420, -1.040, -0.555, -0.225, 0.872, 2.3, 2.5),
    (0.560, -1.062, -0.555, -0.225, 0.930, 2.3, 2.6),
])
ARMOUR = [(.64, -.47), (.98, -.43), (1.74, -.455), (1.74, -.93), (.76, -.93), (.60, -.72)]
QUILT_X = 2.30                 # the soundproofing's 0.6 m squares start here
N = 22
kit = K.Kit(F)
tube, box, shell, wheel, xs, Build = kit.tube, kit.box, kit.shell, K.wheel, K.xs, K.Build
beside_cowl = partial(kit.beside, HOUSING)
cowl_half = partial(K.half_of, HOUSING)


def pod_xs():
    if MT:                     # finer where the chin panes' edges run round the nose
        return [0.0, .012, .03, .055] + xs(.09, .54, .025) + [.60, .69, .81, .95, 1.1, 1.28, 1.5, 1.75, 2.0, 2.3, 2.6] + \
            xs(3.4, 7.4, .8) + [7.54, 7.7, 7.9, 8.15, 8.4, 8.65, 8.9, 9.15, 9.4, 9.6, 9.75, 9.88, 9.98, 10.05, 10.11, 10.15, 10.18, 10.20, 10.21]
    return [0.0, .012, .03, .055, .09, .13, .18, .24, .31, .39, .48, .58, .69, .81, .95, 1.1, 1.28, 1.5, 1.75, 2.0, 2.3, 2.6] + \
        xs(3.4, 7.4, .8) + [7.54, 7.62, 7.70, 7.80, 7.95, 8.27, 8.55, 8.83, 9.12, 9.4, 9.63, 9.85, 9.98, 10.08, 10.15, 10.20, 10.24, 10.27]


# --- the pod: shell, openings, doors ------------------------------------------------------------------
def build_pod(b):
    m = b.m
    sk, inn, kill = m["skin"], m["cabin"], m["kill"]
    ax = pod_xs()
    outer = K.skin("Mi17_Hull", F, POD, ax, N, sk)
    solid = K.copy(outer, "solid")
    inset = K.Loft(POD.st, 0.045)
    cx = [max(x, 0.09) for x in ax if 0.05 < x <= 2.3] + [QUILT_X + .6 * i for i in range(1, 9)] + [x for x in ax if 7.3 < x < 10.17]
    core = K.skin("core", F, inset, cx, N, inn)
    K.boolean(outer, core)
    # doors are cut out of the same shell, so they fit their holes exactly
    def door_poly(g):
        return K.round_poly([(DOOR_X[0] + g, DOOR_YB + g), (DOOR_X[1] - g, DOOR_YB + g), (DOOR_X[1] - g, DOOR_YT - g), (DOOR_X[0] + g, DOOR_YT - g)], .07)
    for sd, nm in ((1, "R"), (-1, "L")):
        d = K.copy(outer, "Mi17_CabinDoor_" + nm)
        K.boolean(d, K.prism_side("c", F, door_poly(.006), sd * .8, sd * 1.6, m["edge"]), 'INTERSECT')
        K.boolean(d, K.prism_side("c", F, K.disc_poly(2.72, WINDOW_Y, WINDOW_R), sd * .8, sd * 1.6, m["rubber"]))
        b.add("door_" + nm, d)
        K.boolean(outer, K.prism_side("c", F, door_poly(0), sd * .8, sd * 1.6, m["edge"]))
    if MT:
        ln = lambda g: [(8.15 + g, .36 - g), (10.6, .478 - g), (10.6, -2.2), (7.52 + g, -2.2), (7.52 + g, -1.06)]      # noqa: E731
        for sd, nm in ((1, "R"), (-1, "L")):
            d = K.copy(outer, "Mi17_RearDoor_" + nm)
            K.boolean(d, K.prism_side("c", F, ln(.006), sd * .003, sd * 1.7, m["edge"]), 'INTERSECT')
            b.add("rear_" + nm, d)
        K.boolean(outer, K.prism_side("c", F, CLAM, -1.7, 1.7, m["edge"]))
        # rubber seals behind the doors' edges, on the fixed frame
        for sd in (1, -1):
            pts = [(7.525 + (8.155 - 7.525) * t, -1.05 + 1.415 * t) for t in (0, .25, .5, .75, 1)] + [(x, .365 + (x - 8.15) * .0482) for x in (8.5, 8.85, 9.2, 9.5, 9.75, 9.95, 10.08)]
            b.add("body", tube("seal", [(x, y, sd * (POD.half(x, y) - .034)) for x, y in pts], .022, m["rubber"], 6))
    # the ramp
    rp = [(RAMP_X[0], -RAMP_S), (RAMP_X[1], -RAMP_S), (RAMP_X[1], RAMP_S), (RAMP_X[0], RAMP_S)]
    if not MT:
        d = K.copy(outer, "Mi17_Ramp")
        K.boolean(d, K.prism_top("c", F, [(x + (.006 if x < 8 else -.006), s * .994) for x, s in rp], -2, .46, m["edge"]), 'INTERSECT')
        b.add("ramp", d)
        K.boolean(outer, K.prism_top("c", F, rp, -2, .46, m["edge"]))
    # windows and the nose glass
    cut = []
    for sd in (1, -1):
        for x in WINDOWS_L:
            cut.append(K.prism_side("c", F, K.disc_poly(x, WINDOW_Y, WINDOW_R), sd * .8, sd * 1.6, m["rubber"]))
        q = K.prism_side("c", F, K.round_poly(PANE_3, .05), sd * .3, sd * 1.6, m["rubber"])
        K.boolean(q, K.prism_front("c", F, [(sd * a, y) for a, y in K.round_poly(PANE_3F, .05)], -.3, 1.4, m["rubber"]), 'INTERSECT')
        cut.append(q)
        cut.append(K.prism_side("c", F, K.round_poly(PANE_P, .06), sd * .6, sd * 1.6, m["rubber"]))
        if MT:
            q = K.prism_front("c", F, [(sd * a, y) for a, y in K.round_poly([(.325, -1.4), (.66, -1.4), (.715, -.76), (.735, -.315), (.325, -.275)], .05)], -.3, 1.05, m["rubber"])
            K.boolean(q, K.prism_top("c", F, [(x, sd * a) for x, a in K.round_poly([(-1, .2), (.49, .2), (.425, .80), (-1, .80)], .16, 5)], -2, 1, m["rubber"]), 'INTERSECT')
            cut.append(q)
        for p in (PANE_2,):
            cut.append(K.prism_front("c", F, K.round_poly([(sd * s, y) for s, y in p], .05), -.3, 1.05, m["rubber"]))
    if MT:
        q = K.prism_front("c", F, K.round_poly([(-.275, -1.5), (.275, -1.5), (.275, -.685), (-.275, -.685)], .05), -.3, 1.05, m["rubber"])
        K.boolean(q, K.prism_top("c", F, K.round_poly([(-1, -.275), (.50, -.275), (.50, .275), (-1, .275)], .05), -2, 1, m["rubber"]), 'INTERSECT')
        cut.append(q)
    for p in (PANE_C, PANE_LC1) if MT else (PANE_C,):
        cut.append(K.prism_front("c", F, K.round_poly(p, .05), -.3, 1.05, m["rubber"]))
    pane = K.cutters(cut, "panes")
    glass = K.copy(pane, "panes2")
    K.boolean(outer, pane)
    # the panes themselves: the hull's own surface, 14 mm in, inside each opening
    gl = K.skin("Mi17_Glass", F, K.Loft(POD.st, 0.014), ax, N, m["glass"])
    gl.data.materials.append(m["rubber"])
    K.boolean(gl, glass, 'INTERSECT')
    K.drop_faces(gl, lambda f, n: "Glass" not in n)
    b.add("glass", gl)
    for sd, nm in ((1, "R"), (-1, "L")):
        w = K.copy(solid, "Mi17_DoorGlass_" + nm)
        w.data.materials[0] = m["glass"]
        K.boolean(w, K.prism_side("c", F, K.disc_poly(2.72, WINDOW_Y, WINDOW_R), sd * .8, sd * 1.6, m["rubber"]), 'INTERSECT')
        K.drop_faces(w, lambda f, n: "Glass" not in n)
        b.add("doorglass_" + nm, w)
    if not MT:
        solid_nose(b, solid, ax)
    b.solid = solid
    b.add("body", outer)
    # pressed frames round the pilots' sliding windows, the door rails, the rubbing strips
    for sd in (1, -1):
        o = lambda x, y, e=0.0: (x, y, sd * (POD.half(x, y) + e))      # noqa: E731
        pr = K.round_poly(PANE_P, .06)
        b.add("body", tube("pframe", [o(x, y, .006) for x, y in pr + pr[:1]], .022, m["frame"], 6))
        b.add("body", tube("rail_t", [o(x, .385, .02) for x in (2.30, 2.8, 3.4, 3.96)], .016, m["frame"], 6))
        b.add("body", tube("rail_b", [o(x, -1.10, .008) for x in (2.30, 2.8, 3.4, 3.96)], .014, m["frame"], 6))
        for x in WINDOWS_L:
            b.add("body", ring_on(x, WINDOW_Y, WINDOW_R, sd, m["frame"]))
        b.add("door_" + ("R" if sd > 0 else "L"), ring_on(2.72, WINDOW_Y, WINDOW_R, sd, m["frame"]))
        # door handle
        b.add("door_" + ("R" if sd > 0 else "L"), tube("dh", [o(2.40, -.30, .0), o(2.40, -.32, .035), o(2.40, -.46, .035), o(2.40, -.48, .0)], .012, m["steel"], 6))
    return outer


def solid_nose(b, solid, ax):
    """The "dolphin" nose over the front of the shell, and the armour plates on its cheeks."""
    m = b.m
    sk = m["skin"]
    cone = K.skin("Mi17_Nose", F, CONE, [-.62, -.605, -.59, -.55, -.50, -.43, -.35, -.25, -.15, -.03, .08, .18, .28, .42, .56], N, m["cone"])
    K.boolean(cone, solid, keep=True)
    K.drop_faces(cone, lambda f, n: F.inv(f.calc_center_median())[0] > .02 and CONE.value(*F.inv(f.calc_center_median())) < .985)
    b.add("body", cone)
    for sd in (1, -1):
        pl = K.skin("Mi17_HullPlate", F, K.Loft(POD.st, -.014), [x for x in ax if .3 < x < 2.4], N, sk)
        K.boolean(pl, solid, keep=True)
        K.boolean(pl, K.prism_side("c", F, K.round_poly(ARMOUR, .05), sd * .3, sd * 1.6, m["olive"]), 'INTERSECT')
        b.add("body", pl)


def ring_on(x, y, r, sd, mat, w=.016):
    pts = [(x + (r + .008) * math.cos(a), y + (r + .008) * math.sin(a)) for a in [2 * math.pi * k / 18 for k in range(19)]]
    return tube("ring", [(px, py, sd * (POD.half(px, py) + .003)) for px, py in pts], w, mat, 4)


# --- cowlings, boom, fin -------------------------------------------------------------------------------
def build_top(b):
    m = b.m
    sk = m["skin"]
    b.add("cowl", K.skin("Mi17_EngineCowl", F, ENGINE, xs(2.72, 4.1, .2), 18, sk))
    h = K.skin("Mi17_Housing", F, HOUSING, [3.97, 3.985] + xs(4.15, 7.2, .3) + [7.32, 7.44, 7.54, 7.63, 7.70, 7.76, 7.82, 7.86], 22, sk)
    # the oil cooler fan's intake in the housing's front face
    c, ax = D(3.97, 1.80), F.dir(1, 0)
    K.boolean(h, K.lathe("c", [(.165, -.1), (.165, .30)], c, ax, m["duct"], 20))
    b.add("cowl", h)
    b.add("cowl", K.lathe("lip", [(.165, .02), (.175, -.02), (.195, -.03), (.21, .0), (.215, .03)], c, ax, m["blue"], 20, caps=False))
    b.add("cowl", K.lathe("hubc", [(.0, .02), (.055, .05), (.075, .12), (.075, .3)], c, ax, m["metal"], 12))
    for k in range(9):
        a = 2 * math.pi * k / 9
        d = Vector((math.cos(a), 0, math.sin(a)))
        d = F.dir(0, d.z, d.x)
        t = F.dir(0, d.x, 0)
        b.add("cowl", K.foil("fan", [(c + d * r + ax * .14 - d.cross(ax) * .03, c + d * r + ax * .19 + d.cross(ax) * .03, ax, .10) for r in (.07, .165)], m["metal"], 3))
    boom_xs = [6.9, 7.4, 7.9, 8.3, 8.8, 9.3, 9.9, 10.4, 10.9, 12.0, 13.2, 14.4, 15.4, 16.36, 16.65, 16.9, 17.1, 17.25, 17.35, 17.42]
    bm = b.add("boom", K.skin("Mi17_Boom", F, BOOM, boom_xs, 14, sk))
    K.boolean(bm, b.solid, keep=True)              # nothing of it inside the cabin
    # fin: swept, thick teardrop sections (the sheet's 0.30 and 0.18 m half-ovals), up to the hub
    n = [(16.45, 17.36, 1.16, .175), (16.62, 17.42, 1.34, .165), (17.08, 17.66, 1.76, .135), (17.55, 17.90, 2.18, .11), (17.88, 18.06, 2.48, .095), (18.02, 18.12, 2.62, .085)]
    fin = []
    for le, te, y, th in n:
        fin.append((D(le, y), D(te, y - .0), F.dir(0, 0, 1), th / .5 * .5 / max(te - le, .1) * max(te - le, .1)))
    b.add("fin", K.foil("Mi17_Fin", fin, sk, 8))
    # tail gearbox housing at the top of the fin
    b.add("boom", K.lathe("gb", [(.05, -.20), (.125, -.13), (.145, 0), (.135, .10), (.09, .16)], D(18.10, 2.66), F.dir(.35, 1), m["olive"], 16))
    b.add("boom", K.lathe("gbs", [(.105, .05), (.10, .25), (.082, .42), (.075, .56)], D(18.17, 2.69), (-1, 0, 0), m["olive"], 16))
    # stabiliser
    st = []
    for s, a, z, th in ((-1.84, 15.24, 15.72, .035), (-1.78, 15.19, 15.745, .045), (-.2, 15.15, 15.93, .062), (.2, 15.15, 15.93, .062), (1.78, 15.19, 15.745, .045), (1.84, 15.24, 15.72, .035)):
        st.append((D(a, 1.185 - .02, s), D(z, 1.185 + .03, s), F.dir(0, 1), th))
    b.add("stab", K.foil("Mi17_Stab", st, sk, 7))
    # tail bumper
    for sd in (1, -1):
        b.add("body", tube("tb", [(15.56, .87, sd * .10), (16.27, -.02, .012 * sd)], .022, m["olive"], 7))
    b.add("body", tube("tb", [(16.34, .90, 0), (16.29, -.03, 0)], .032, m["olive"], 8), box("tbp", (16.28, -.045, 0), (.18, .03, .09), m["steel"], .008))


def build_engines(b):
    """Dust-filter mushrooms ahead of the intakes, exhausts, APU."""
    m = b.m
    ax = F.dir(1, 0)
    for sd in (1, -1):
        c = D(2.29, 1.235, sd * .297)
        # the dome (its front skin), its waist and the bell mouth round it
        b.add("cowl", K.lathe("dome", [(.0, .0), (.10, .012), (.18, .05), (.235, .115), (.253, .19), (.243, .245), (.20, .27), (.16, .30)], c, ax, m["blue"], 24))
        b.add("cowl", K.lathe("neck", [(.16, .28), (.15, .36), (.17, .46)], c, ax, m["duct"], 20, caps=False))
        b.add("cowl", K.lathe("mouth", [(.17, .46), (.225, .37), (.262, .295), (.285, .30), (.295, .335), (.30, .42), (.31, .48)], c, ax, m["blue"], 24, caps=False))
        b.add("cowl", tube("bleed", [(2.44, .985, sd * .52), (2.60, .965, sd * .55), (2.74, 1.0, sd * .56)], .036, m["metal"], 8))
        (pipe if MT else suppressor)(b, sd)
    # APU: exhaust pipe on the port side, louvred oval intake to starboard
    b.add("cowl", K.lathe("apu", [(.10, -.15), (.10, .10), (.088, .10), (.085, -.10)], D(7.14, 1.73, -.46), F.dir(.1, .15, -1), m["exhaust"], 16, caps=False),
          K.lathe("apub", [(.085, .0), (.0, .01)], D(7.14, 1.73, -.46), F.dir(.1, .15, -1), m["black"], 16, caps=False))
    b.add("cowl", S.uv_sphere("apui", D(7.10, 1.74, .47), 1.0, 14, 8, m["olive"], (.10, .23, .145)))
    for k in range(4):
        y = 1.65 + k * .06
        b.add("cowl", tube("lou", [(6.94, y, .545), (7.10, y, .575), (7.26, y, .545)], .011, m["black"], 5))
    # raised mast fairing and the cover rails on the housing roof
    b.add("cowl", K.lathe("mastf", [(.42, -.12), (.40, .02), (.30, .06), (.24, .07)], D(5.49, 2.06), F.dir(-.077, 1), m["olive"], 24))
    b.add("cowl", tube("gen", [(3.80, 1.88, 0), (3.95, 1.88, 0)], .02, m["metal"], 6))


def pipe(b, sd):
    """The plain exhaust of the Mi-8MT: a wide round pipe cut off just outside the cowling, in an oval
    collar that lies on the skin."""
    m = b.m
    parts = []
    x, y = 4.80, 1.355
    s0 = cowl_half(x, y)
    lean = (cowl_half(x, y - .15) - cowl_half(x, y + .15)) / .30
    c, ax = D(x, y, s0), F.dir(.10, lean, 1).normalized()
    # the hole goes right through the housing's skin and the pipe comes out through it
    K.boolean(b.nodes["cowl"][-1] if b.nodes["cowl"][-1].name.startswith("Mi17_Housing") else next(o for o in b.nodes["cowl"] if o.name.startswith("Mi17_Housing")),
              K.lathe("c", [(.285, -.22), (.285, .20)], D(x, y, sd * s0), Vector((ax.x * sd, ax.y, ax.z)), m["duct"], 28))
    A = parts.append
    A(K.lathe("exh", [(.288, -.05), (.290, .085), (.283, .092), (.274, .085), (.262, -.16), (.13, -.17)], c, ax, m["exhaust"], 28, caps=False))
    A(K.lathe("exc", [(.135, -.17), (.13, -.09), (.10, -.03), (.05, .0), (0, .008)], c, ax, m["steel_d"], 18, caps=False))
    for k in range(4):
        a = math.pi / 2 * k + .5
        u = ax.orthogonal().normalized()
        w = ax.cross(u)
        d = u * math.cos(a) + w * math.sin(a)
        A(K.foil("exv", [(c + d * r - ax * .15, c + d * r - ax * .05, d.cross(ax), .10) for r in (.10, .272)], m["steel_d"], 3))
    # collar: an oval plate following the skin, wider ahead of the pipe
    rows, tilt = [], 1 / math.hypot(1, lean)           # the pipe's round mouth seen square on
    for kx, ky, e in ((.995, .985, .034), (1.07, 1.06, .028), (1.22, 1.13, .012), (1.27, 1.16, -.006)):
        row = []
        for i in range(28):
            t = 2 * math.pi * i / 28
            px = x + .285 * math.cos(t) * (kx + ((kx - 1) * .55 if math.cos(t) < 0 else 0))
            py = y + .285 * math.sin(t) * ky * tilt
            row.append(D(px, py, cowl_half(px, py) + e))
        rows.append(row)
    vs = [v for r in rows for v in r]
    fs = [(r * 28 + i, r * 28 + (i + 1) % 28, (r + 1) * 28 + (i + 1) % 28, (r + 1) * 28 + i) for r in range(3) for i in range(28)]
    o = S.mesh_object("exf", vs, fs, m["steel"], True)
    if o.data.polygons[28].normal.x < 0:
        o.data.flip_normals()
    A(o)
    # fire bottle vent ahead of it
    A(K.lathe("vent", [(.075, -.02), (.072, .012), (.05, .014), (.046, .004), (0, .004)], D(4.30, 1.20, cowl_half(4.30, 1.20)), F.dir(0, .35, 1), m["steel_d"], 16, caps=False))
    ob = S.join("exhaust", parts)
    if sd < 0:
        K.mirrored(ob)
    b.add("cowl", ob)


def suppressor(b, sd):
    """EVU exhaust mixer beside each engine's pipe, as on 742 black: a louvred, ribbed, boat-shaped
    box standing a hand's width off the cowling, on a dark bolted duct with a flange on the skin."""
    m = b.m
    parts = []
    A = parts.append
    A(beside_cowl("evu", [(4.40, 1.33, 1.00, 1.71), (4.43, 1.36, .98, 1.73), (4.80, 1.40, .97, 1.75), (5.20, 1.38, .97, 1.74), (5.60, 1.27, .99, 1.66), (5.92, 1.11, 1.02, 1.52), (6.12, .99, 1.07, 1.38)], .075, m["olive"], .09))
    # the duct from the engine's pipe, smaller all round than the box, and its flange on the cowling
    A(beside_cowl("evud", [(4.56, 1.10, 1.09, 1.62), (5.50, 1.10, 1.09, 1.56)], -.03, m["steel_d"], .03))
    ring = [(4.50, 1.05), (4.50, 1.36), (4.50, 1.66), (5.03, 1.63), (5.56, 1.60), (5.56, 1.33), (5.56, 1.05), (5.03, 1.05), (4.50, 1.05)]
    A(tube("evuf", [(x, y, cowl_half(x, y) + .004) for x, y in ring], .018, m["steel"], 6))
    # intake grille in front, louvres on the forward cheek
    A(box("evug", (4.398, 1.36, 1.135), (.012, .54, .29), m["black"]))
    for k in range(6):
        A(box("evul", (4.390, 1.36, 1.01 + k * .05), (.02, .56, .014), m["olive"]))
    A(box("evus", (4.63, 1.36, 1.386), (.24, .52, .012), m["black"]))
    for k in range(7):
        A(box("evut", (4.63, 1.135 + k * .075, 1.395), (.25, .018, .022), m["olive"]))
    # stiffening ribs wrap over the top and round the side of the body
    for y in (1.13, 1.28, 1.43, 1.58):
        t = (y - 1.355) / .4
        A(tube("evur", [(4.80, y, 1.398), (5.20, y, 1.379), (5.60, 1.325 + t * .33, 1.268), (5.92, 1.27 + t * .25, 1.108)], .011, m["olive"], 5))
    # two struts down to the deck
    for x in (4.62, 5.30):
        A(tube("evub", [(x, .985, 1.12), (x, .83, 1.00)], .018, m["steel"], 6))
    ob = S.join("evu", parts)
    if sd < 0:
        K.mirrored(ob)
    b.add("cowl", ob)


def build_tanks(b):
    """External tanks: D-shaped drums against the cabin sides (section 5), rounded nose and tail."""
    m = b.m
    for sd in (1, -1):
        st = [(3.86, -.60), (3.88, -.5), (3.98, -.28), (4.16, -.12), (4.42, -.02), (4.7, 0), (6.35, 0), (6.62, -.02), (6.86, -.11), (7.00, -.24), (7.08, -.42), (7.10, -.60)]
        verts, faces = [], []
        n = 13
        for x, d in st:
            k = max(1 + d / .62, .03)
            for i in range(n):
                a = -math.pi / 2 + math.pi * i / (n - 1)
                y = -.815 + .355 * k * math.sin(a)
                s = 1.33 + .425 * k * math.cos(a) ** .9
                if i in (0, n - 1):
                    s = min(1.25, POD.half(x, y) - .02)
                verts.append(D(x, y, sd * s))
        for r in range(len(st) - 1):
            for i in range(n - 1):
                q = (r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i)
                faces.append(q if sd > 0 else q[::-1])
        t = S.mesh_object("Mi17_Tank", verts, faces, m["skin"], True)
        b.add("tank", t)
        for x in (4.96, 5.60, 6.23):
            pts = []
            for i in range(9):
                a = -math.pi / 2 + math.pi * i / 8
                pts.append((x, -.815 + .372 * math.sin(a), sd * (1.33 + .435 * math.cos(a) ** .9 if 0 < i < 8 else 1.25)))
            b.add("body", ribbon("strap", pts, .075, m["olive"]))
            b.add("body", box("buckle", (x, -.62, sd * 1.755), (.05, .20, .02), m["steel"], .004))
        b.add("body", tube("tpipe", [(5.45, -.46, sd * 1.34), (5.50, -.40, sd * 1.36), (5.85, -.40, sd * 1.36), (5.90, -.46, sd * 1.34)], .022, m["olive"], 6))


def ribbon(name, pts, w, mat):
    """A flat band of width w along x through points (x, y, s)."""
    verts, faces = [], []
    for x, y, s in pts:
        verts += [D(x - w / 2, y, s), D(x + w / 2, y, s)]
    for i in range(len(pts) - 1):
        faces.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
    ob = S.mesh_object(name, verts, faces, mat, True)
    S.solidify(ob, .012)
    S.fix_normals(ob)
    return ob


def build_gear(b):
    m = b.m
    # nose leg: twin 595 mm wheels on a trailing arm behind the strut
    ny = -1.80 + .02
    for sd in (1, -1):
        b.add("body", wheel("nw", D(2.437, ny, sd * .155), .2975, .185, m))
    b.add("body", tube("nstrut", [(2.18, -1.12, 0), (2.18, -1.62, 0)], .058, m["olive"], 12), tube("npist", [(2.18, -1.6, 0), (2.18, -1.74, 0)], .042, m["chrome"], 12),
          tube("narm", [(2.16, -1.74, 0), (2.30, -1.80, 0), (2.437, ny, 0)], .045, m["olive"], 10), tube("naxle", [(2.437, ny, -.17), (2.437, ny, .17)], .032, m["steel"], 10),
          tube("ntie", [(2.12, -1.35, 0), (2.10, -1.55, .0), (2.16, -1.74, 0)], .025, m["olive"], 6),
          tube("nbr1", [(2.66, -1.20, .13), (2.20, -1.37, .02)], .026, m["olive"], 7), tube("nbr2", [(2.66, -1.20, -.13), (2.20, -1.37, -.02)], .026, m["olive"], 7))
    # main legs: 865 mm wheel, shock strut up to the cabin side, lower arm to the belly
    for sd in (1, -1):
        w = (6.665, -1.383, sd * 2.25)
        b.add("body", wheel("mw", D(*w), .4325, .28, m))
        ax_in = (6.665, -1.383, sd * 2.05)
        b.add("body", tube("axle", [ax_in, w], .045, m["steel"], 10))
        top = (6.24, .385, sd * 1.275)
        mid = (6.50, -.62, sd * 1.72)
        b.add("body", tube("strut", [top, mid], .042, m["olive"], 12), tube("strut2", [(6.36, -.08, sd * 1.48), (6.47, -.5, sd * 1.665)], .062, m["olive"], 12),
              tube("rod", [mid, ax_in], .034, m["chrome"], 10), tube("lug", [(6.24, .385, sd * 1.24), (6.24, .385, sd * 1.34)], .06, m["steel"], 10),
              tube("sl", [(6.595, -1.10, sd * 1.93), ax_in], .055, m["olive"], 12))
        # the lower arm is a faired A: a spar straight out, a drag strut from further aft
        b.add("body", K.foil("arm", [(D(6.58, -1.20, sd * .74), D(7.44, -1.19, sd * .74), F.dir(0, 1), .055), (D(6.60, -1.37, sd * 2.03), D(6.84, -1.37, sd * 2.03), F.dir(0, 1), .05)], m["olive"], 5))
    # belly: cable and radio altimeter fairings, footsteps, flat radio plate, pitot tubes
    b.add("body", box("box", (3.60, -1.265, 0), (1.16, .13, .30), m["olive"], .02))
    for sd in (1, -1):
        b.add("body", tube("step", [(6.0, -1.21, sd * .6), (6.02, -1.31, sd * .6), (6.38, -1.31, sd * .6), (6.40, -1.21, sd * .6)], .014, m["olive"], 6))


def build_small(b):
    m = b.m
    # DISS-15 Doppler box under the boom
    dop = []
    for x0, x1, y, w in ((11.31, 12.39, .84, .275), (11.35, 12.35, .30, .24)):
        dop.append([(x, s, y) for x, s in K.round_poly([(x0, -w), (x1, -w), (x1, w), (x0, w)], .16, 4)])
    n = len(dop[0])
    vs = [D(x, y, s) for r in dop for x, s, y in r]
    fs = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))]
    d = S.mesh_object("dop", vs, fs, m["olive"], True)
    S.fix_normals(d)
    d.data.set_sharp_from_angle(angle=.6)
    b.add("body", d)
    # its mounting rim on the boom's skin and the joint of the antenna tray
    def under(x, sx):
        yb, yc, yt, w, nt, nb = BOOM.sec(x)
        return yc - (yc - yb) * max(1 - min(abs(sx) / w, .999) ** nb, 0) ** (1 / nb)
    rim = [(x, under(x, sx), sx) for x, sx in K.round_poly([(11.27, -.285), (12.43, -.285), (12.43, .285), (11.27, .285)], .26, 5)]
    b.add("body", tube("doprim", rim + rim[:1], .016, m["olive"], 6))
    tray = [(x, .365, sx) for x, sx in K.round_poly([(11.335, -.252), (12.365, -.252), (12.365, .252), (11.335, .252)], .16, 4)]
    b.add("body", tube("doptray", tray + tray[:1], .008, m["steel_d"], 5))
    for x in (11.62, 12.08):
        b.add("body", K.lathe("dopl", [(.17, 0), (.165, .02), (0, .035)], D(x, .30, 0), F.dir(0, -1), m["radome"], 18, caps=False))
    # blade aerials, anti-collision beacons, strobes on the boom
    for x0, y0 in ((9.24, 1.55), (11.20, 1.49)):
        b.add("body", K.foil("ant", [(D(x0, y0), D(x0 + .22, y0), F.dir(0, 0, 1), .035), (D(x0 + .19, y0 + .30), D(x0 + .33, y0 + .30), F.dir(0, 0, 1), .02)], m["olive"], 4))
    b.add("body", K.lathe("bcn", [(.075, 0), (.07, .05), (.05, .09), (0, .105)], D(12.75, 1.445), F.dir(0, 1), m["red_lamp"], 14, caps=False))
    b.add("body", K.lathe("bcn2", [(.07, 0), (.065, .05), (.05, .08), (0, .09)], D(4.55, -1.21), F.dir(0, -1), m["red_lamp"], 14, caps=False))
    for x in (11.0, 13.9, 15.0):
        b.add("body", K.lathe("fl", [(.055, -.01), (.05, .025), (.02, .04), (0, .042)], D(x, 1.507 - (x - 10.9) * .0189), F.dir(0, 1), m["radome"], 10, caps=False))
    # HF wire aerial: stabiliser tips to the boom shoulders
    for sd in (1, -1):
        b.add("body", tube("wire", [(15.22, 1.19, sd * 1.80), (8.62, 1.36, sd * .52)], .006, m["steel"], 4), tube("wp", [(8.60, 1.30, sd * .52), (8.60, 1.42, sd * .55)], .012, m["steel"], 6))
    # rescue hoist arm over the port door
    b.add("body", K.lathe("hoist", [(.0, -.30), (.07, -.29), (.10, -.22), (.105, .12), (.08, .20), (0, .22)], D(2.02, .80, -1.33), F.dir(1, 0), m["olive"], 14, caps=False))
    b.add("body", tube("hoa", [(2.25, .72, -1.32), (2.44, .56, -1.34), (2.46, .35, -1.31)], .036, m["olive"], 8), tube("hob", [(2.44, .56, -1.34), (2.75, .53, -1.30)], .03, m["olive"], 8),
          tube("hoc", [(2.46, .72, -1.18), (2.46, .30, -1.32)], .045, m["olive"], 8), tube("hod", [(2.02, .72, -1.33), (2.02, .58, -1.30)], .045, m["steel"], 8))
    # KO-50 cabin heater on the starboard shoulder over the door
    h = b.add("body", shell("heat", [(1.96, 1.16, 1.44, .52, .80), (2.02, 1.10, 1.50, .46, .86), (2.12, .98, 1.55, .42, .90), (3.95, .98, 1.55, .42, .90), (4.12, 1.00, 1.48, .46, .86), (4.22, 1.04, 1.32, .54, .78)], m["olive"], .2))
    K.boolean(h, b.solid, keep=True)
    b.add("body", K.lathe("heati", [(.115, -.03), (.10, -.045), (.085, -.02), (.08, .10), (0, .10)], D(1.97, .66, 1.30), F.dir(1, 0), m["duct"], 16, caps=False))
    for x in (2.55, 3.35):
        K.boolean(b.add("body", box("heats", (x, .66, 1.27), (.03, .50, .58), m["olive"], .008)), b.solid, keep=True)
    (mt_kit if MT else v5_kit)(b)
    # pitot masts under the nose, wipers, landing light, navigation lights
    for sd in (1, -1):
        b.add("body", tube("pit", [(.62, -.96, sd * .66), (.56, -1.21, sd * .74)], .018, m["olive"], 7), tube("pit2", [(.74, -1.225, sd * .745), (.33, -1.20, sd * .745)], .013, m["steel"], 7))
        b.add("body", tube("wip", [(.36, -.265, sd * .32), (.46, .0, sd * .45), (.60, .18, sd * .50)], .009, m["black"], 5))
        b.add("body", tube("nav", [(1.0, -.70, sd * (POD.half(1.0, -.70) + .01)), (1.0, -.70, sd * (POD.half(1.0, -.70) + .05))], .04, m["red_lamp" if sd < 0 else "green_lamp"], 10))
    for s in (.27, -.27):
        b.add("body", K.lathe("ll", [(.095, -.03), (.10, .025), (.085, .03), (.08, .01), (0, .0)], D(1.42, -1.165, s), F.dir(-.35, -1), m["lamp"], 14, caps=False))
    # roof hatch rims, cowl latches and hand grips
    for sd in (1, -1):
        for x in (3.14, 3.74, 6.26):
            b.add("body", box("lat", (x, .93, sd * (.93 if x > 4 else .87)), (.07, .06, .05), m["steel"], .008))
        for x in (4.95, 5.93):
            b.add("body", tube("grip", [(x, 1.86, sd * .50), (x + .02, 1.88, sd * .54), (x + .16, 1.88, sd * .54), (x + .18, 1.86, sd * .50)], .010, m["steel"], 5))
        b.add("body", K.foil("stp", [(D(1.98, -.50, sd * 1.262), D(2.24, -.50, sd * 1.27), F.dir(0, 1), .02), (D(1.98, -.50, sd * 1.30), D(2.24, -.50, sd * 1.30), F.dir(0, 1), .02)], m["olive"], 3))


def v5_kit(b):
    m = b.m
    # stabilised camera ball under the chin on its faired mount
    b.add("body", shell("ballbox", [(.66, -.19, .19, -1.13, -.95), (.74, -.27, .27, -1.19, -.92), (.86, -.29, .29, -1.215, -.92), (1.24, -.29, .29, -1.225, -.95), (1.42, -.22, .22, -1.19, -.98), (1.56, -.12, .12, -1.16, -1.0)], m["olive"], .07))
    b.add("body", *mil_ball.ball(F, m, D(1.04, -1.535, 0), .235))
    # UV-26 flare blocks on the flanks ahead of the boom
    for sd in (1, -1):
        for i in range(3):
            x = 7.45 + i * .30
            sw = POD.half(x, .42)
            b.add("body", box("uv", (x, .42, sd * (sw + .03)), (.27, .20, .12), m["olive"], .008), box("uvf", (x, .42, sd * (sw + .092)), (.23, .16, .006), m["black"]))
            for k in range(3):
                b.add("body", box("uvg", (x - .0575 + k * .0575, .42, sd * (sw + .095)), (.008, .16, .006), m["olive"]))


def flare_pack(b):
    """ASO-2V flare blocks as fitted in Afghanistan: two layers under the boom, on two straps round it."""
    m = b.m
    bot = lambda x: BOOM.sec(x)[0]      # noqa: E731
    for k, (w, h, x0, x1) in enumerate(((.225, .085, 13.12, 14.22), (.165, .080, 13.18, 14.12))):
        dy = -.028 - .085 * k
        # each layer is a flat tray whose ends slope up to the boom
        secs = []
        for x, t in ((x0, .35), (x0 + .09, 1), (x1 - .10, 1), (x1, .35)):
            y1 = bot(x) + dy + (.03 if k == 0 else .0)
            secs.append((x, -w * (.8 + .2 * t), w * (.8 + .2 * t), y1 - (h + (.03 if k == 0 else 0)) * t, y1))
        b.add("body", shell("aso", secs, m["olive"], .012))
        for sd in (1, -1):
            xa, xb = x0 + .13, x1 - .14
            ya, yb = bot(xa) + dy - h / 2 + .002, bot(xb) + dy - h / 2 + .002
            vs = [D(xa, ya - h * .36, sd * (w + .003)), D(xb, yb - h * .36, sd * (w + .003)), D(xb, yb + h * .36, sd * (w + .003)), D(xa, ya + h * .36, sd * (w + .003))]
            o = S.mesh_object("asof", vs, [(0, 1, 2, 3)], m["black"], False)
            if o.data.polygons[0].normal.x * sd < 0:
                o.data.flip_normals()
            b.add("body", o)
            for q in range(1, 12):
                xx = xa + (xb - xa) * q / 12
                b.add("body", box("asod", (xx, bot(xx) + dy - h / 2 + .002, sd * (w + .004)), (.014, h * .72, .008), m["olive"], 0))
    for x in (13.34, 14.02):
        yb, yc, yt, hw, nt, nb = BOOM.sec(x)
        pts = [(x, bot(x) - .085, sq) for sq in (0,)]
        ring = BOOM.side(x, 16)
        pts = [(x, y + (.012 if y > yc else -.004), s * 1.03 + .004) for y, s in ring] + [(x, y + (.012 if y > yc else -.004), -s * 1.03 - .004) for y, s in reversed(ring[1:-1])]
        pts = [p for p in pts if p[1] > bot(x) + .002]
        b.add("body", ribbon("asos", pts, .05, m["olive"]))
        for sd in (1, -1):
            b.add("body", box("asob", (x, yc - .12, sd * (BOOM.half(x, yc - .12) + .018)), (.07, .05, .03), m["steel"], .004))


PYLON_S, PYLON_X = (2.175, 2.83, 3.39), (4.52, 6.065)
POD_Y = -.985


def racks(b):
    """The weapon trusses: two beams out over each tank, braced from the cabin roof, three pylons, and
    UB-32 rocket pods on the inner two (the game hangs its gun pods on the outer ones)."""
    m = b.m
    for sd, nm in ((1, "R"), (-1, "L")):
        for x in (4.82, 5.44):
            b.add("body", tube("beam", [(x, -.425, sd * 1.24), (x, -.425, sd * 1.95), (x, -.425, sd * 3.60)], .036, m["olive"], 10), K.lathe("beamc", [(.05, 0), (.05, .03), (.03, .045), (0, .045)], D(x, -.425, sd * 3.60), (sd, 0, 0), m["steel"], 10, caps=False),
                  box("beamf", (x, -.425, sd * 1.285), (.16, .14, .05), m["steel_d"], .01))
        b.add("body", box("rootf", (4.95, .72, sd * (POD.half(4.95, .72) + .015)), (.22, .12, .10), m["steel_d"], .015))
        s0 = POD.half(4.95, .72) + .05
        for x, px in ((4.82, 4.92), (5.44, 4.99)):
            b.add("body", tube("br1", [(px, .73, sd * s0), (x, -.38, sd * PYLON_S[1])], .024, m["olive"], 8), tube("br2", [(px, .68, sd * s0), (x, -.40, sd * 1.92)], .022, m["olive"], 8))
        for s in PYLON_S:
            b.add("body", shell("pyl", [(4.52, sd * (s - .045), sd * (s + .045), -.70, -.43), (4.60, sd * (s - .06), sd * (s + .06), -.705, -.40), (4.85, sd * (s - .06), sd * (s + .06), -.705, -.365), (5.45, sd * (s - .06), sd * (s + .06), -.70, -.365), (6.00, sd * (s - .06), sd * (s + .06), -.67, -.42), (6.065, sd * (s - .045), sd * (s + .045), -.66, -.44)], m["olive"], .02))
        for s0_, s1_ in zip(PYLON_S, PYLON_S[1:]):
            for x in (4.75, 5.60):
                b.add("body", tube("tie", [(x, -.66, sd * s0_), (x, -.66, sd * s1_)], .016, m["steel"], 6))
        for s in PYLON_S[:2]:
            ub32(b, "pods_" + nm, s * sd)


def ub32(b, node, s):
    m = b.m
    ax = F.dir(1, 0)
    o = D(3.99, POD_Y, s)
    b.add(node, K.lathe("ub", [(.0, .012), (.075, .012), (.083, .0), (.083, .20), (.10, .225), (.238, .75), (.242, .78), (.242, 1.54), (.225, 1.62), (.19, 1.98), (.17, 2.0), (.165, 1.93), (.0, 1.90)], o, ax, m["olive"], 20, caps=False))
    up, rt = F.dir(0, 1), F.dir(0, 0, 1)
    for n, r, z in ((12, .200, .60), (10, .142, .38), (5, .046, -.004)):
        for k in range(n):
            a = 2 * math.pi * (k + .5) / n
            p = o + up * (r * math.sin(a)) + rt * (r * math.cos(a))
            b.add(node, K.lathe("ubt", [(0, z + .010), (.029, z), (.029, z + .11)], p, ax, m["black"], 7, caps=False))
    for x in (5.02, 5.27):
        b.add(node, box("lug", (x, POD_Y + .262, s), (.05, .06, .03), m["steel"], .004))
    for t in (-1, 1):
        for x in (4.92, 5.36):
            b.add(node, tube("sway", [(x, POD_Y + .29, s + t * .05), (x, POD_Y + .215, s + t * .125)], .012, m["steel"], 5))


def mt_kit(b):
    """What the armed Mi-8MT carries that the V-5 doesn't."""
    flare_pack(b)
    racks(b)


# --- rotors --------------------------------------------------------------------------------------------
def build_rotors(b, hub=None, R_=10.645, chord=(.13, .39), tail_at=None, tail='tail'):
    """Hub to the sheet's hub drawing: splined body, five blade sleeves with flap and drag hinges,
    hydraulic lag dampers, pitch horns and links, the swashplate below, the oil tank on top. The Mi-24 (mi24v.py)
    has the same head and tail rotor with shorter, broader blades."""
    m = b.m
    up = Vector((0, 0, 1))
    H = hub or HUB
    q, (cl, ct) = R_ / 10.645, chord
    A = lambda ob: b.add("rotor", ob)       # noqa: E731
    A(K.lathe("hubb", [(.10, -.42), (.105, -.17), (.16, -.14), (.24, -.115), (.26, -.05), (.26, .05), (.24, .10), (.13, .13), (.13, .16)], H, up, m["steel_d"], 20))
    A(K.lathe("oil", [(.12, .14), (.155, .17), (.165, .20), (.165, .33), (.15, .37), (.10, .40), (0, .405)], H, up, m["olive"], 20, caps=False))
    for k in range(5):
        a = math.radians(90 + 72 * k)
        R = lambda r, t=0.0, z=0.0, a=a: H + Vector((math.cos(a) * r - math.sin(a) * t, math.sin(a) * r + math.cos(a) * t, z))    # noqa: E731
        dr, dt = R(1) - H, R(0, 1) - H
        A(S.tube("fork", [R(.20), R(.42)], .06, 8, m["steel_d"], True))
        A(S.cylinder("flap", R(.28, -.125), R(.28, .125), .055, None, 12, m["steel"]))
        A(S.tube("link", [R(.28), R(.44), R(.52)], .07, 8, m["steel_d"], True, [.07, .058, .062]))
        A(S.cylinder("lagp", R(.52, 0, -.115), R(.52, 0, .115), .05, None, 12, m["steel"]))
        A(K.lathe("slv", [(.075, .56), (.098, .57), (.10, .60), (.088, .62), (.088, .72), (.075, .74), (.082, .80), (.085, .86), (.05, .90)], H, dr, m["steel_d"], 14))
        A(S.tube("shank", [R(.86), R(.95)], .035, 8, m["steel"], True))
        # damper: ribbed cylinder from the hub to the sleeve, ahead of the arm
        A(K.lathe("damp", [(.03, .0), (.062, .02), (.07, .03), (.07, .09), (.055, .10), (.055, .22), (.066, .23), (.066, .25), (.025, .26), (.025, .38)], R(.36, .17, .0), R(.62, .245) - R(.36, .17), m["olive"], 12))
        A(S.tube("dlug", [R(.28, .12), R(.36, .17)], .022, 6, m["steel"], True))
        A(S.tube("dbrk", [R(.52, .05), R(.50, .20)], .024, 6, m["steel_d"], True))
        # pitch horn and link down to the swashplate
        A(S.tube("horn", [R(.63, -.07), R(.60, -.15), R(.40, -.19, -.01)], .026, 7, m["steel_d"], True))
        A(S.tube("plink", [R(.40, -.19, -.01), R(.37, -.17, -.37)], .017, 7, m["chrome"], True))
        # brake hose
        A(S.tube("hose", [R(.10, -.03, .14), R(.24, -.05, .10), R(.40, -.06, .13), R(.58, -.05, .12), R(.78, -.10, .05), R(.98, -.12, .02)], .009, 5, m["black"], True))
        # blade: root cuff with its bolts, 0.52 m chord, trailing edge pockets, trim tab, swept tip cap
        # clockwise seen from above: the leading edge is on the -t side... (see spin direction)
        cone = 0.030
        def sec(r, lead, trail, th, tw):
            z = (r - .95) * cone
            u = Vector((0, 0, 1))
            tr = math.radians(tw)
            le = R(r, -lead * math.cos(tr), z + lead * math.sin(tr))
            te = R(r, trail * math.cos(tr), z - trail * math.sin(tr))
            return (le, te, u, th)
        bl = [sec(.95, .06, .06, .055, 9), sec(1.10, .085, .085, .05, 9), sec(1.42, .10, .11, .045, 9), sec(1.52, .125, .20, .036, 8.8), sec(1.66, cl, ct, .032, 8.6)]
        for i in range(1, 9):
            r = 1.66 + (R_ - .245 - 1.66) * i / 8
            bl.append(sec(r, cl, ct, .032 - .010 * i / 8, 8.6 - 5.0 * i / 8))
        bl += [sec(R_ - .085, cl - .015, ct - .03, .018, 3.5), sec(R_, cl - .08, ct - .19, .010, 3.5)]
        o = K.foil("Mi17_Blade%d" % (k + 1), bl, m["blade"], 6)
        A(o)
        t0, t1, z0 = 7.35 * q, 8.15 * q, lambda r, d: (r - .95) * cone - d          # noqa: E731
        A(S.mesh_object("tab", [R(t0, ct - .005, z0(t0, .03)), R(t0, ct + .065, z0(t0, .035)), R(t1, ct + .065, z0(t1, .033)), R(t1, ct - .005, z0(t1, .028))], [(0, 1, 2, 3)], m["blade"], False))
        S.solidify(b.nodes["rotor"][-1], .006)
        # the root fitting: a steel fork clamped over the spar with two rows of bolts
        A(K.foil("fit", [(R(r, -w, .012 + (r - .95) * cone), R(r, w, -.012 + (r - .95) * cone), up, th) for r, w, th in ((.93, .055, .11), (1.02, .075, .12), (1.10, .10, .105), (1.36, .105, .095), (1.50, .085, .075))], m["steel_d"], 5))
        for rr in (1.12, 1.19, 1.26, 1.33, 1.40):
            for tt in (-.045, .045):
                A(S.cylinder("bolt", R(rr, tt, (rr - .95) * cone - .058), R(rr, tt, (rr - .95) * cone + .058), .013, None, 6, m["steel"]))
    # swashplate: turning ring on the spin node, still ring and servos on the airframe
    A(K.lathe("swr", [(.12, -.40), (.25, -.405), (.275, -.39), (.275, -.35), (.25, -.335), (.18, -.33), (.12, -.30)], H, up, m["steel_d"], 24))
    for k in range(5):
        # the star's arms reach out under the pitch links
        a = math.radians(90 + 72 * k) - math.atan2(.17, .37)
        d = Vector((math.cos(a), math.sin(a), 0))
        A(S.tube("arm", [H + d * .22 + up * -.37, H + d * .34 + up * -.372, H + d * .43 + up * -.37], .04, 8, m["steel_d"], True, [.05, .038, .032]))
    b.add("cowl", K.lathe("sws", [(.12, -.47), (.30, -.475), (.34, -.455), (.34, -.415), (.12, -.41)], H, up, m["steel"], 24))
    b.add("cowl", K.lathe("mast", [(.13, -.62), (.125, -.46), (.10, -.40)], H, up, m["steel_d"], 18))
    for a in (90, 210, 330):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        b.add("cowl", S.tube("srv", [H + d * .30 + up * -.46, H + d * .32 + up * -.62], .022, 7, m["chrome"], True))
    # tail rotor: three blades to port of the fin
    th = tail_at or D(18.18, 2.69, -.70)
    b.tail_hub = th
    ax = Vector((-1, 0, 0))
    T = lambda ob: b.add(tail, ob)        # noqa: E731
    T(K.lathe("thub", [(.05, -.12), (.10, -.10), (.13, -.04), (.13, .06), (.10, .09), (.06, .10), (.06, .16), (.035, .17), (.035, .24), (0, .25)], th, ax, m["steel_d"], 16))
    fy, uz = Vector((0, 1, 0)), Vector((0, 0, 1))
    for k in range(3):
        a = math.radians(90 + 120 * k)
        rd = uz * math.sin(a) + fy * math.cos(a)
        tn = uz * math.cos(a) - fy * math.sin(a)
        T(K.lathe("tslv", [(.05, .08), (.085, .12), (.09, .20), (.07, .28), (.045, .30), (.04, .42)], th, rd, m["steel_d"], 12))
        T(S.tube("thorn", [th + ax * .13, th + ax * .13 + rd * .16 + tn * .05, th + ax * .02 + rd * .20 + tn * .10], .016, 6, m["steel"], True))
        T(S.tube("tcuff", [th + rd * .40, th + rd * .62], .045, 8, m["steel"], True, [.04, .05]))
        def ts(r, le, te, th_, tw):
            tr = math.radians(tw)
            return (th + rd * r + tn * le * math.cos(tr) + ax * le * math.sin(tr), th + rd * r - tn * te * math.cos(tr) - ax * te * math.sin(tr), ax, th_)
        T(K.foil("tb", [ts(.50, .05, .05, .03, 8), ts(.60, .075, .10, .028, 8), ts(.66, .08, .215, .024, 8), ts(1.2, .08, .225, .02, 7), ts(1.80, .08, .225, .014, 6), ts(1.92, .075, .215, .012, 6), ts(1.954, .04, .16, .006, 6)], m["blade_t"], 6))

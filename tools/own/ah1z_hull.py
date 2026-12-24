"""AH-1Z Viper outside: the narrow fuselage with its canopy, nose sensor, chin turret, engines with their turned-out
exhausts, wings, stores, tail, skids and the four-blade folding rotor, from drawing coordinates.

Measured off the Bell three-view (44.2 px/m from the side); widths and shapes from photos of US Marine and Czech
Vipers, since the sheet's front view is not to scale. x metres aft of the nose, y metres above the ground, s metres to
starboard. In the tables px() and py() turn the side view's pixels into metres."""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import mil_lib as K
import own_lib as O

PPM = 44.2
px = lambda p: (p - 137.5) / PPM          # noqa: E731
py = lambda p: (845 - p) / PPM            # noqa: E731
X_MAST, HUB_Y = px(379), 4.13
F = K.Frame(X_MAST, 0.0, 0.0)
D = F.D
HUB = D(X_MAST, HUB_Y)
kit = K.Kit(F)
tube, box, shell = kit.tube, kit.box, kit.shell


def table(rows):
    """[(px, [(s, py, r), ...])] in sheet pixels to metres."""
    return [(px(x), [(s, py(y), r) for s, y, r in ks]) for x, ks in rows]


# --- the fuselage: belly corner, flank, sill, shoulder of the glass, roof edge, ridge ---------------------------------
_HULL = [
    (163, [(.17, 795, .07), (.31, 786, .10), (.350, 769, .08), (.335, 762, .05), (.260, 757.6, .05), (0, 757, 0)]),
    (176, [(.20, 797, .08), (.38, 787, .10), (.420, 770, .10), (.395, 760, .06), (.285, 755.4, .05), (0, 754.8, 0)]),
    (182, [(.22, 798, .08), (.42, 788, .10), (.455, 769, .12), (.420, 757.5, .08), (.285, 752, .05), (0, 751.2, 0)]),
    (187, [(.24, 799, .08), (.44, 788, .10), (.472, 767, .14), (.430, 754, .11), (.280, 747.8, .06), (0, 746.6, 0)]),
    (200, [(.27, 800, .08), (.46, 788, .10), (.488, 764.5, .16), (.440, 747, .16), (.262, 738.8, .08), (0, 737, 0)]),
    (213, [(.29, 801, .08), (.475, 788, .10), (.498, 762, .16), (.440, 741, .20), (.250, 731, .09), (0, 729, 0)]),
    (226, [(.31, 801, .08), (.49, 788, .10), (.506, 760, .16), (.440, 737.5, .22), (.245, 727, .10), (0, 725, 0)]),
    (228.5, [(.32, 802, .08), (.50, 789, .10), (.507, 759.5, .16), (.440, 737.2, .22), (.245, 726.8, .10), (0, 724.8, 0)]),
    (232, [(.40, 824, .10), (.545, 813, .08), (.508, 759, .16), (.441, 737, .22), (.245, 726.4, .10), (0, 724.4, 0)]),
    (260, [(.42, 825.5, .10), (.550, 814, .08), (.512, 756, .16), (.446, 735.5, .22), (.245, 723.6, .10), (0, 721.5, 0)]),
    (278, [(.42, 825.5, .10), (.550, 814, .08), (.516, 754, .16), (.452, 734.5, .20), (.245, 722, .10), (0, 719.8, 0)]),
    (294, [(.42, 820.5, .10), (.550, 809, .08), (.520, 751, .16), (.462, 733.5, .18), (.248, 720.6, .09), (0, 718.7, 0)]),
    (311, [(.42, 820, .10), (.550, 808, .08), (.526, 748, .16), (.478, 731, .14), (.275, 719.7, .08), (0, 718.1, 0)]),
    (328, [(.42, 820, .10), (.550, 808, .08), (.535, 745, .14), (.505, 727, .10), (.380, 719.4, .06), (0, 718.6, 0)]),
    (366, [(.42, 820, .10), (.550, 808, .08), (.550, 745, .10), (.535, 725, .08), (.450, 719.4, .05), (0, 719, 0)]),
    (440, [(.42, 820, .10), (.550, 808, .08), (.550, 748, .10), (.535, 726, .08), (.450, 719.6, .05), (0, 719, 0)]),
    (470, [(.40, 815.5, .10), (.530, 803, .08), (.525, 750, .10), (.500, 727, .08), (.410, 720.6, .05), (0, 719.6, 0)]),
    (482, [(.375, 812.6, .10), (.500, 800, .08), (.490, 754, .10), (.450, 731, .08), (.340, 723.5, .05), (0, 721.5, 0)]),
    (495, [(.345, 810.6, .10), (.455, 798, .08), (.435, 760, .10), (.370, 741, .08), (.230, 733, .05), (0, 731, 0)]),
    (508, [(.310, 809.4, .10), (.410, 797, .08), (.385, 767, .08), (.290, 757, .06), (.150, 751.5, .04), (0, 750, 0)]),
    (522, [(.285, 808.3, .09), (.375, 796, .08), (.350, 770, .07), (.250, 764.6, .05), (.120, 763.4, .03), (0, 763, 0)]),
    (560, [(.255, 805.4, .09), (.340, 793, .08), (.318, 770.5, .07), (.225, 765, .05), (.110, 763.9, .03), (0, 763.6, 0)]),
    (635, [(.195, 800, .07), (.278, 787.5, .07), (.258, 771.5, .06), (.180, 765.6, .04), (.090, 764.8, .03), (0, 764.6, 0)]),
    (711, [(.130, 790, .05), (.205, 781, .05), (.195, 772.5, .05), (.140, 766.6, .03), (.070, 765.8, .02), (0, 765.6, 0)]),
    (753, [(.080, 783.5, .04), (.145, 777.6, .04), (.140, 772, .04), (.100, 767.4, .02), (.050, 766.8, .02), (0, 766.6, 0)]),
    (763, [(.045, 780, .02), (.095, 776, .03), (.095, 772, .03), (.070, 768.4, .02), (.035, 768, .01), (0, 767.8, 0)]),
]
HULL = O.Corners(table(_HULL))
o = O.Own(F, HULL, "AH1Z")
on = o.on
SPLIT = 522
HULL_X = [px(p) for p in (163, 169.5, 176, 179, 182, 184.5, 187, 193, 200, 206, 213, 219, 226, 228.5, 229.7, 230.9, 232, 246, 260, 269, 278, 286, 294, 302, 311, 319, 328, 347, 366, 403, 440, 455, 470, 476, 482, 488, 495, 501, 508, 515, SPLIT)]
TAIL_X = [px(p) for p in (SPLIT, 541, 560, 597, 635, 673, 711, 732, 753, 763)]

# --- openings (side view, sheet pixels). The panes reach in to the two roof beams at BEAM metres off the middle ---------
P_ = lambda pts: [(px(a), py(b)) for a, b in pts]          # noqa: E731
BEAM = .238
GUNNER = P_([(182.6, 753.5), (188.6, 767.2), (237.2, 757.2), (223.6, 716), (182.6, 716)])
PILOT = P_([(228.6, 716), (242.2, 756.2), (295.5, 747.8), (309, 733.6), (309, 716)])
# roof panes (x front, x back, half width front, back)
SCREEN = (px(182.5), px(223.8), .205, .205)
ROOF_P = (px(228.4), px(307.5), .205, .205)


def plan_poly(p, g=0.0):
    x0, x1, a, c = p
    return [(x0 + g, -a + g), (x1 - g, -c + g), (x1 - g, c - g), (x0 + g, a - g)]


def cut_side(poly, sd, m, r=.05):
    return K.prism_side("c", F, K.round_poly(poly, r) if r else poly, sd * BEAM, sd * .80, m)


def cut_top(p, m, r=.03):
    return K.prism_top("c", F, K.round_poly(plan_poly(p), r), py(775), 3.4, m)


def roof(x, s=0.0, loft=None):
    pts = (loft or HULL).side(x)
    s, mid = abs(s), (loft or HULL).sec(x)[1]
    for (y0, s0), (y1, s1) in reversed(list(zip(pts, pts[1:]))):
        if min(s0, s1) <= s <= max(s0, s1) and max(y0, y1) > mid:
            t = (s - s0) / (s1 - s0) if abs(s1 - s0) > 1e-9 else 0
            return y0 + (y1 - y0) * t
    return pts[-1][0]


def loop(name, secs, mat, seg=28, e=3.0, caps=(False, False), inside=False, sharp=.6):
    """A tube along x through rounded rings (x, cy, cs, rs, ry, skew): skew turns a ring's face outward."""
    vs, fs = [], []
    for x, cy, cs, rs, ry, sk in secs:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c, s = math.cos(a), math.sin(a)
            k = (abs(c) ** e + abs(s) ** e) ** (-1 / e)
            vs.append(D(x - sk * rs * k * c, cy + ry * k * s, cs + rs * k * c))
    n = len(secs)
    for k in range(n - 1):
        for i in range(seg):
            j = (i + 1) % seg
            fs.append((k * seg + i, (k + 1) * seg + i, (k + 1) * seg + j, k * seg + j))
    if caps[0]:
        fs.append(tuple(range(seg)))
    if caps[1]:
        fs.append(tuple(range((n - 1) * seg, n * seg))[::-1])
    ob = S.mesh_object(name, vs, fs, mat, True)
    p = ob.data.polygons[0]
    mid = sum((Vector(v) for v in vs[:2 * seg]), Vector()) / (2 * seg)
    if ((p.center - mid).dot(p.normal) < 0) != inside:
        ob.data.flip_normals()
    ob.data.set_sharp_from_angle(angle=sharp)
    return ob


def tower(name, secs, mat, seg=40, e=2.5):
    """A closed body standing up through plan outlines (y, x0, x1, half width)."""
    vs, fs = [], []
    for y, x0, x1, w in secs:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c, s = math.cos(a), math.sin(a)
            k = (abs(c) ** e + abs(s) ** e) ** (-1 / e)
            vs.append(D((x0 + x1) / 2 + (x1 - x0) / 2 * k * c, y, w * k * s))
    n = len(secs)
    for k in range(n - 1):
        for i in range(seg):
            j = (i + 1) % seg
            fs.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
    fs += [tuple(range(seg))[::-1], tuple(range((n - 1) * seg, n * seg))]
    ob = S.mesh_object(name, vs, fs, mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    return ob


def build_hull(b):
    m = b.m
    sk, inn = m["skin"], m["cabin"]
    hull = K.skin("AH1Z_Hull", F, HULL, HULL_X, 0, sk)
    b.add("tail", K.skin("AH1Z_Tail", F, HULL, TAIL_X, 0, sk))
    b.solid = K.skin("solid", F, HULL, HULL_X, 0, sk)
    ins = O.Corners(HULL.st, .028)
    core_x = [px(p) for p in (180.5, 182, 184.5, 187, 193, 200, 206, 213, 219, 226, 228.5, 229.7, 230.9, 232, 246, 260, 269, 278, 286, 294, 302, 310.5)]
    K.boolean(hull, K.skin("core", F, ins, core_x, 0, inn))
    glass = K.skin("AH1Z_GlassSkin", F, O.Corners(HULL.st, .009), [x for x in HULL_X if px(178) < x < px(320)], 0, m["glass"])
    glass.data.materials.append(m["rubber"])
    for mk in ([lambda sd=sd, w=w: cut_side(w, sd, m["rubber"]) for sd in (1, -1) for w in (GUNNER, PILOT)] + [lambda p=p: cut_top(p, m["rubber"]) for p in (SCREEN, ROOF_P)]):
        g = K.copy(glass, "AH1Z_Glass")
        K.boolean(g, mk(), 'INTERSECT')
        K.drop_faces(g, lambda f, n: "Glass" not in n)
        b.add("glass", g)
        K.boolean(hull, mk())
    S.delete([glass])
    b.add("body", hull)
    canopy_trim(b)
    cheeks(b)


def canopy_trim(b):
    """The frames standing proud of the glass, seals, screws, hinges and handles of the two side windows."""
    m = b.m
    # the slanted hoop between the cockpits, over the roof
    A, C = (px(225.9), py(724.9)), (px(239.8), py(757.5))
    pts = []
    for i in range(15):
        t = i / 14
        y = C[1] + (A[1] - C[1]) * t
        x = C[0] + (A[0] - C[0]) * t
        pts.append((x, y))
    hoop = [on(x, min(y, roof(x, .30)), 1, .004) for x, y in pts if HULL.half(x, y) > .30]
    top = [(px(226), roof(px(226), s) + .004, s) for s in (.24, .12, 0)]
    half = hoop + top
    full = half + [(x, y, -s) for x, y, s in reversed(half[:-1])]
    b.add("body", tube("hoop", full, .021, m["olive"], 8))
    # roof beams from the windscreen's foot to the back of the canopy
    for sd in (1, -1):
        xs = [px(p) for p in (180, 187, 193, 200, 206, 213, 219, 226, 246, 269, 290, 309)]
        b.add("body", tube("beam", [(x, roof(x, .222) + .002, sd * .222) for x in xs], .014, m["olive"], 6))
        for w in (GUNNER, PILOT):
            q = [p for p in K.round_poly(w, .05) if HULL.half(*p) > BEAM + .004]
            # the window's open edge ends at the beam: only its sides and foot carry a seal
            k = max(range(len(q)), key=lambda i: (Vector(q[i]) - Vector(q[i - 1])).length)
            q = q[k:] + q[:k]
            b.add("body", tube("seal", [on(x, y, sd, .001) for x, y in q], .006, m["black"], 4))
            f = [p for p in O.shrink(w, -.030) if HULL.half(*p) > .2]
            for a, c in zip(f, f[1:]):
                n = max(2, int(math.hypot(c[0] - a[0], c[1] - a[1]) / .075))
                for i in range(n):
                    x, y = a[0] + (c[0] - a[0]) * (i + .5) / n, a[1] + (c[1] - a[1]) * (i + .5) / n
                    if HULL.half(x, y) > BEAM + .03:
                        b.add("body", S.cylinder("scr", D(*on(x, y, sd, -.003)), D(*on(x, y, sd, .003)), .0055, None, 5, m["steel_d"]))
        # hinges along the beam, the handle under each window
        for x in (px(196), px(214), px(243), px(285)):
            b.add("body", K.lathe("hng", [(0, -.045), (.011, -.044), (.011, .044), (0, .045)], D(x, roof(x, .245) + .006, sd * .245), F.dir(1, 0), m["steel_d"], 8, caps=False))
    for sd, x, y in ((-1, px(205), 767.5), (1, px(268), 756.5)):
        b.add("body", box("dh", on(x, py(y), sd, .010), (.13, .026, .020), m["steel_d"], .006), tube("dhl", [on(x + .03, py(y), sd, .018), on(x + .08, py(y) - .02, sd, .030)], .007, m["steel"], 5))
    for p in (SCREEN, ROOF_P):
        q = K.round_poly(plan_poly(p), .03)
        b.add("body", tube("seal", [(x, roof(x, s) + .001, s) for x, s in q + q[:1]], .006, m["black"], 4))


def cheeks(b):
    """The bulges low on both sides: ammunition bay ahead, the cooling air intake where the wing's root begins."""
    m = b.m
    sk = m["skin"]
    out = []
    P = lambda rows: [(px(p), s0, s1, py(y0), py(y1)) for p, s0, s1, y0, y1 in rows]          # noqa: E731
    c = shell("AH1Z_CheekA", P([(200.6, .30, .470, 793, 787.6), (201.6, .30, .505, 796, 785.2), (203.6, .30, .540, 799, 783.4), (208, .30, .580, 801, 782.3), (216, .30, .605, 803, 782), (228, .30, .625, 806, 782), (231, .30, .632, 816, 782), (285, .30, .640, 816, 782), (287, .30, .628, 815, 782.6), (288, .30, .60, 814, 783.5)]), sk, .045)
    K.boolean(c, b.solid, keep=True)
    out.append(c)
    d = shell("AH1Z_CheekB", P([(286.5, .30, .60, 806, 773), (288, .30, .655, 808, 771.5), (292, .30, .675, 809, 770.5), (322, .30, .680, 809, 768), (333, .30, .66, 806, 764), (345, .30, .61, 800, 761), (358, .30, .54, 792, 760)]), sk, .045)
    K.boolean(d, b.solid, keep=True)
    x0, x1, y0, y1 = px(296), px(307), py(803), py(792)
    K.boolean(d, K.prism_side("c", F, K.round_poly(O.rect((x0, x1), (y0, y1)), .02), .60, .80, m["black"]))
    out.append(d)
    out.append(tube("igr", [(x, y, .682) for x, y in K.round_poly(O.rect((x0 - .012, x1 + .012), (y0 - .012, y1 + .012)), .025) + [K.round_poly(O.rect((x0 - .012, x1 + .012), (y0 - .012, y1 + .012)), .025)[0]]], .010, m["olive"], 6))
    for i in range(1, 6):
        x = x0 + (x1 - x0) * i / 6
        out.append(box("igv", (x, (y0 + y1) / 2, .655), (.008, y1 - y0, .012), m["steel_d"]))
        y = y0 + (y1 - y0) * i / 6
        out.append(box("igh", ((x0 + x1) / 2, y, .656), (x1 - x0, .008, .012), m["steel_d"]))
    # missile warning eye on the bay's front, round lamp behind the nose
    e = D(px(205), py(790.8), .542)
    out.append(K.lathe("aar", [(.062, -.030), (.075, .010), (.075, .035), (.066, .045), (.055, .046), (.050, .030), (0, .028)], e, F.dir(-.80, .02, .60), m["steel_d"], 18, caps=False))
    out.append(K.lathe("aal", [(.050, .034), (.030, .050), (0, .055)], e, F.dir(-.80, .02, .60), m["lens"], 16, caps=False))
    x, y = px(171), py(777)
    e = D(*on(x, y, 1, -.004))
    out.append(K.lathe("nl", [(.056, -.02), (.056, .030), (.046, .040), (.040, .026), (0, .024)], e, F.dir(-.55, 0, .83), m["steel_d"], 16, caps=False))
    out.append(K.lathe("nll", [(.040, .028), (.022, .042), (0, .046)], e, F.dir(-.55, 0, .83), m["lens"], 14, caps=False))
    # grab handle, footstep and the bay's latches
    out.append(tube("hold", [on(px(238), py(771), 1, 0), on(px(238), py(771), 1, .045), on(px(246), py(770), 1, .045), on(px(246), py(770), 1, 0)], .011, m["olive"], 7))
    for p in (240, 262, 280):
        out.append(box("lat", (px(p), py(784.5), .640), (.06, .025, .012), m["steel_d"], .003))
    out.append(box("stp", (px(262), py(803), .646), (.24, .016, .030), m["olive"], .004))
    o.mirror_add(b, "body", out)


# --- nose sensor ------------------------------------------------------------------------------------------------------
BALL = (px(152.3), py(782))


def build_nose(b):
    m = b.m
    P = lambda rows: [(px(p), -s, s, py(y0), py(y1)) for p, s, y0, y1 in rows]          # noqa: E731
    b.add("body", shell("AH1Z_Hood", P([(139.4, .20, 764.8, 762), (140.4, .27, 766.2, 760), (143, .315, 767, 758.6), (149, .335, 767.8, 757.6), (163, .350, 770, 756.8), (171, .345, 771, 755.8), (178, .30, 770, 754.6)]), m["skin"], .055))
    b.add("body", tube("hdl", [(px(139.6), py(764.4), -.19), (px(140.3), py(765.4), -.262), (px(143), py(766.6), -.312), (px(150), py(767.4), -.338), (px(163), py(769.4), -.352)], .009, m["steel_d"], 5), tube("hdl", [(px(139.6), py(764.4), .19), (px(140.3), py(765.4), .262), (px(143), py(766.6), .312), (px(150), py(767.4), .338), (px(163), py(769.4), .352)], .009, m["steel_d"], 5))
    # louvres in the hood's flanks
    for sd in (1, -1):
        for i in range(4):
            b.add("body", box("lou", (px(170), py(759.6 + 1.5 * i), sd * (HULL.half(px(170), py(759.6 + 1.5 * i)) + .002)), (.17, .010, .010), m["black"]))
    # the sensor: a drum with a round belly hanging in the hood on a dark bearing
    x, y = BALL
    c = D(x, y)
    up = F.dir(0, 1)
    h = lambda p: py(p) - y          # noqa: E731
    b.add("body", K.lathe("brg", [(.20, h(770)), (.235, h(768.5)), (.235, h(766)), (.10, h(765))], c, up, m["black"], 28, caps=False))
    b.add("sensor", K.lathe("ball", [(0, h(797.4)), (.06, h(797.2)), (.13, h(796)), (.19, h(793.6)), (.235, h(790)), (.262, h(785.6)), (.270, h(781)), (.270, h(771.6)), (.262, h(770)), (.20, h(769.4))], c, up, m["ball"], 32, caps=False))
    b.add("sensor", K.lathe("band", [(.2715, -.004), (.2735, 0), (.2735, .010), (.2715, .014)], c + up * h(778), up, m["steel_d"], 32, caps=False))
    # flat face with its windows: thermal camera, colour camera, laser
    fw = F.dir(-1, 0)
    b.add("sensor", shell("face", [(x - .285, -.185, .185, py(792.4), py(771.6)), (x - .262, -.205, .205, py(793.2), py(770.9)), (x - .14, -.215, .215, py(793.6), py(770.6))], m["ball"], .06))
    for s, yy, r, mt in ((-.072, 777.4, .088, "amber"), (.108, 776.4, .056, "lens"), (0, 787.4, .062, "lens"), (.122, 784.4, .030, "lens")):
        q = D(x - .285, py(yy), s)
        b.add("sensor", K.lathe("wr", [(r + .012, -.004), (r + .012, .010), (r + .002, .012), (r - .004, -.001)], q, fw, m["frame"], 24, caps=False), K.lathe("wl", [(r - .003, .003), (r * .5, .006), (0, .007)], q, fw, m[mt], 22, caps=False))
    for sd in (1, -1):
        b.add("sensor", K.lathe("trn", [(.075, 0), (.075, .010), (.055, .014), (0, .015)], D(x + .03, py(777), sd * .268), F.dir(0, 0, sd), m["steel_d"], 16, caps=False))
    # air data boom: up from the nose deck ahead of the windscreen on the port side, then outboard
    q = [(px(177), py(757), -.330), (px(178.5), py(748), -.352), (px(182), py(733), -.385), (px(183), py(730.4), -.42), (px(183.2), py(730), -.50), (px(183.2), py(730), -.66)]
    b.add("body", tube("adm", q, .024, m["olive"], 10, [.034, .028, .025, .025, .023, .020]), box("adf", (px(177), py(757.4), -.325), (.12, .02, .07), m["olive"], .006))
    b.add("body", K.lathe("adh", [(.018, -.03), (.032, -.02), (.032, .05), (.020, .07), (0, .075)], D(px(183.2), py(730), -.66), F.dir(0, 0, -1), m["black"], 12, caps=False))
    b.add("body", K.lathe("adp", [(0, -.20), (.008, -.19), (.012, -.06), (.022, 0), (.022, .05), (.010, .16), (0, .17)], D(px(183.2), py(730), -.715), F.dir(1, 0), m["steel_d"], 10, caps=False))
    for k in range(4):
        t = math.radians(45 + 90 * k)
        d = F.dir(0, math.sin(t), math.cos(t))
        c1 = D(px(183.2) + .10, py(730), -.715)
        b.add("body", K.foil("adv", [(c1 + d * .012, c1 + d * .012 + F.dir(.07, 0), d.cross(F.dir(1, 0)), .08), (c1 + d * .062 + F.dir(.02, 0), c1 + d * .062 + F.dir(.07, 0), d.cross(F.dir(1, 0)), .06)], m["black"], 2))


# --- mast fairing, engines ------------------------------------------------------------------------------------------------
_HOUSE = [
    (388, [(.37, 722, .02), (.355, 706, .08), (.29, 694, .10), (0, 691, 0)]),
    (410, [(.37, 722, .02), (.350, 706, .08), (.27, 695.5, .10), (0, 692.6, 0)]),
    (445, [(.355, 722, .02), (.330, 707, .08), (.25, 698.4, .09), (0, 696.2, 0)]),
    (465, [(.325, 722, .02), (.300, 708, .08), (.225, 700.6, .08), (0, 698.6, 0)]),
    (473, [(.300, 722, .02), (.275, 709.5, .07), (.200, 703.4, .06), (0, 701.6, 0)]),
    (478.5, [(.27, 722, .02), (.250, 712, .05), (.170, 708, .05), (0, 706.6, 0)]),
]
HOUSE = O.Corners(table(_HOUSE))
NAC_C = (py(739), .640)


def build_top(b):
    m = b.m
    sk = m["skin"]
    f = tower("AH1Z_Fair", [(py(721), px(323), px(414), .385), (py(717.4), px(327), px(414), .375), (py(712), px(331.5), px(413), .365), (py(704), px(338), px(412.5), .360), (py(697), px(343.6), px(412), .375), (py(691), px(348.6), px(411), .415), (py(686.6), px(352.4), px(409), .470), (py(683.4), px(355), px(406), .520), (py(681.6), px(356.4), px(403.6), .545), (py(681), px(357), px(403), .545), (py(681), px(358), px(402), .525), (py(682.6), px(358.6), px(401.4), .515)], sk, 44)
    b.add("top", f)
    hs = K.skin("AH1Z_House", F, HOUSE, [px(p) for p in (388, 410, 428, 445, 455, 465, 469, 473, 476, 478.5)], 0, sk)
    K.boolean(hs, K.lathe("c", [(.105, -.17), (.105, .3)], D(px(477), py(711.6), 0), F.dir(1, 0), m["exhaust"], 20))
    b.add("top", hs)
    # inside the collar: the swashplate deck
    b.add("top", K.lathe("dck", [(.475, 0), (.17, .006)], D(X_MAST, py(682)), F.dir(0, 1), m["black"], 32, caps=False))
    fx = lambda y: px(327 + (717.4 - y) * .90)          # noqa: E731
    # front grille, the bullet on the collar's lip, the two perforated panels at its foot
    b.add("top", o.rings("grl", [(px(345.8), py(698.4), 0, .135, .055), (px(351), py(698.4), 0, .135, .055)], m["black"], 20, e=3.6), o.rings("grr", [(px(345.2), py(698.4), 0, .150, .070), (px(350), py(698.4), 0, .150, .070)], m["olive"], 20, e=3.6))
    for i in range(7):
        b.add("top", box("grm", (px(345.6), py(698.4), -.108 + .036 * i), (.012, .10, .006), m["steel_d"]))
    b.add("top", K.lathe("blt", [(0, 0), (.026, .05), (.050, .14), (.056, .24), (.050, .32)], D(px(349), py(690), 0), F.dir(.72, .69), m["olive"], 14, caps=False))
    for sd in (1, -1):
        for j in range(3):              # the perforated panel at the fairing's foot, on its rounded front
            y = py(713.6) + .034 * j
            t = (y - py(717.4)) / (py(704) - py(717.4))
            x0, x1, hw = px(327) + (px(338) - px(327)) * t, px(414), .368
            for i in range(6 - j):
                z = .045 + .038 * i
                x = lambda q: (x0 + x1) / 2 - (x1 - x0) / 2 * (1 - (q / hw) ** 2.5) ** .4          # noqa: E731, B023
                c = D(x(z) + .001, y, sd * z)
                b.add("top", K.lathe("prf", [(0, .004), (.011, .004), (.011, -.012)], c, F.dir(-1, .45, -sd * (x(z + .01) - x(z - .01)) / .02 * -1), m["black"], 8, caps=False))
        # side vents and windows into the gearbox bay
        for p0, p1, y0, y1 in ((420, 429.5, 716, 699.5), (439, 445, 717, 710)):
            q = [(px(p0), py(y0)), (px(p1), py(y0)), (px(p1), py(y1)), (px(p0), py(y1))]
            hs = lambda x, y: HOUSE.half(x, y)          # noqa: E731
            vs = [D(x, y, sd * (hs(x, y) + .003)) for x, y in q]
            ob = S.mesh_object("win", vs, [(0, 1, 2, 3)], m["black"], False)
            if ob.data.polygons[0].normal.x * sd < 0:
                ob.data.flip_normals()
            b.add("top", ob, tube("wnf", [(x, y, sd * (hs(x, y) + .003)) for x, y in q + q[:1]], .008, m["olive"], 4))
            for i in range(1, 6):
                y = py(y0) + (py(y1) - py(y0)) * i / 6
                b.add("top", tube("wnl", [(px(p0), y, sd * (hs(px(p0), y) + .006)), (px(p1), y, sd * (hs(px(p1), y) + .006))], .005, m["steel_d"], 4))
        x, y = px(349), py(741.5)
        for dx in (-.075, .095):          # the pair of round louvred vents
            c = D(*on(x + dx, y - .02 * (dx > 0), sd, -.004))
            b.add("body", K.lathe("rv", [(.080, 0), (.080, .012), (.068, .013), (.066, .004), (0, .004)], c, F.dir(0, 0, sd), m["olive"], 20, caps=False), K.lathe("rvb", [(.066, .006), (0, .006)], c, F.dir(0, 0, sd), m["black"], 18, caps=False))
            for i in range(5):
                w = math.sqrt(max(.066 ** 2 - (-.048 + .024 * i) ** 2, 0))
                b.add("body", box("rvl", (x + dx, y - .02 * (dx > 0) - .048 + .024 * i, sd * (HULL.half(x, y) + .008)), (2 * w, .010, .010), m["olive"]))
    # bleed air outlet at the housing's back, red beacon, the black mast behind it, aerials
    c = D(px(477), py(711.6), 0)
    b.add("top", K.lathe("out", [(.115, -.16), (.115, .05), (.105, .055), (.095, .05), (.095, -.14), (0, -.14)], c, F.dir(1, 0), m["exhaust"], 20, caps=False), K.lathe("outr", [(.15, -.05), (.14, .02), (.115, .03)], c, F.dir(1, 0), m["olive"], 20, caps=False))
    b.add("top", K.lathe("bcn", [(.045, -.02), (.045, .02), (.038, .06), (.02, .075), (0, .078)], D(px(393.4), py(682), .0), F.dir(0, 1), m["red_lamp"], 14, caps=False))
    b.add("top", tube("ird", [(px(405), py(692), 0), (px(405), py(675.5), 0)], .062, m["black"], 14), K.lathe("irc", [(.062, 0), (.115, .015), (.115, .055), (.05, .07), (0, .07)], D(px(405), py(675.5), 0), F.dir(0, 1), m["black"], 16, caps=False))
    b.add("body", K.foil("ant", [(D(px(326), py(719)), D(px(333), py(717)), F.dir(0, 0, 1), .20), (D(px(322), py(712)), D(px(327), py(709.6)), F.dir(0, 0, 1), .16), (D(px(311.6), py(694.4)), D(px(314), py(693.6)), F.dir(0, 0, 1), .16)], m["olive"], 4))
    b.add("top", box("gps", (px(430), py(694.4), 0), (.20, .035, .16), m["radome"], .012))
    o.mirror_add(b, "nac", nacelle(b))
    # the plate between the engines and the boom's shaft cover
    b.add("tail", shell("AH1Z_Spine", [(px(505), -.08, .08, py(760), py(752)), (px(514), -.095, .095, py(766), py(756.4)), (px(524), -.095, .095, py(766), py(756)), (px(615), -.090, .090, py(766), py(756.8)), (px(708), -.080, .080, py(767), py(757.8)), (px(716), -.06, .06, py(767), py(759.6))], sk, .035))


def nacelle(b):
    """The starboard engine: cowling, the tall oval intake with its thick lip, the exhaust turned outboard."""
    m = b.m
    cy, cs = NAC_C
    R = lambda p, y, s, rs, ry, sk=0.0: (px(p), py(y), s, rs, ry, sk)          # noqa: E731
    out = []
    body = [R(366.6, 739, cs, .205, .425, -.10), R(368.6, 739, cs, .222, .443, -.06), R(372.5, 739, cs, .234, .456), R(384, 739, cs + .002, .240, .464), R(412, 739, cs + .004, .242, .464), R(440, 739, cs + .006, .242, .462), R(462, 739, cs + .012, .245, .455), R(476, 738.7, cs + .022, .252, .430), R(487, 738.4, cs + .040, .264, .385), R(497, 738, cs + .066, .280, .330), R(506, 737.8, cs + .094, .296, .285), R(516, 737.7, cs + .124, .308, .258, .06), R(528, 737.6, cs + .156, .316, .246, .14), R(540, 737.5, cs + .186, .320, .240, .24)]
    out.append(loop("AH1Z_Nac", body, m["skin"], 36, 2.9))
    # intake lip rolled in, dark duct, the engine's face
    out.append(loop("lip", [body[0], R(365.8, 739, cs, .188, .408, -.12), R(366.2, 739, cs, .172, .392, -.12), R(368.5, 739, cs, .162, .382, -.10)], m["olive"], 36, 2.9))
    out.append(loop("duct", [R(368.5, 739, cs, .162, .382, -.10), R(378, 739, cs - .01, .155, .36), R(392, 739, cs - .02, .15, .28), R(404, 739, cs - .02, .15, .20)], m["duct"], 36, 2.9, (False, True), inside=True))
    out.append(K.lathe("spin", [(0, 0), (.035, .02), (.060, .07), (.062, .14)], D(px(398), py(739), cs - .02), F.dir(1, 0), m["steel_d"], 14, caps=False))
    for k in range(8):
        t = 2 * math.pi * k / 8
        d = F.dir(0, math.sin(t), math.cos(t))
        c = D(px(402.5), py(739), cs - .02)
        out.append(K.foil("van", [(c + d * r + d.cross(F.dir(1, 0)) * .012, c + d * r + F.dir(.05, 0) - d.cross(F.dir(1, 0)) * .012, d.cross(F.dir(1, 0)), .10) for r in (.055, .15)], m["steel_d"], 2))
    # exhaust: hollow, a rim, turning vanes inside
    e = body[-1]
    rim = [e, (e[0] + .012, e[1], e[2] + .004, e[3] - .008, e[4] - .008, e[5]), (e[0] + .008, e[1], e[2], e[3] - .026, e[4] - .026, e[5])]
    out.append(loop("rim", rim, m["steel_d"], 36, 2.9))
    out.append(loop("exh", [rim[-1], R(530, 737.6, cs + .150, .288, .216, .14), R(516, 737.7, cs + .110, .270, .215, .05), R(503, 738, cs + .06, .23, .21)], m["exhaust"], 36, 2.9, (False, True), inside=True))
    for k in (-.155, 0, .155):
        out.append(K.foil("exv", [(D(px(523), py(737.6) - .20, cs + .135 + k), D(px(533), py(737.6) - .20, cs + .165 + k * 1.05), F.dir(0, 0, 1), .06), (D(px(523), py(737.6) + .20, cs + .135 + k), D(px(533), py(737.6) + .20, cs + .165 + k * 1.05), F.dir(0, 0, 1), .06)], m["exhaust"], 3))
    out.append(K.foil("exh2", [(D(px(524), py(737.6), cs - .15), D(px(532), py(737.6), cs - .135), F.dir(0, 1), .06), (D(px(524), py(737.6), cs + .435), D(px(532), py(737.6), cs + .462), F.dir(0, 1), .06)], m["exhaust"], 3))
    # cowl latches, a scoop, the oil cooler's slot, grab rail
    for p in (398, 424, 450):
        out.append(box("lat", (px(p), py(752), cs + .222), (.060, .030, .014), m["steel_d"], .003))
    q = K.round_poly(O.rect((px(476), px(484)), (py(741.6), py(733.6))), .03)
    out.append(shell("scp", [(px(478), cs + .235, cs + .300, py(741), py(734.6)), (px(481), cs + .235, cs + .322, py(741.6), py(734)), (px(489), cs + .235, cs + .300, py(741), py(734.8))], m["olive"], .02))
    out.append(box("scb", (px(477.9), py(737.8), cs + .272), (.006, .11, .045), m["black"], .002))
    return out


# --- wings and stores -----------------------------------------------------------------------------------------------------
TIP_S, POD_S, LAU_S = 2.24, 1.98, 1.44
POD_X, POD_Y = (4.62, 6.14), 1.095
LAU_X, LAU_Y = (4.72, 5.74), 1.345
HF_X0, HF_L = 4.28, 1.63
HF_AT = [(-.165, -.115), (.165, -.115), (-.165, -.445), (.165, -.445)]          # (s, y) off the launcher's top


def wing_sec(s):
    t = (s - .55) / (TIP_S - .55)
    return (4.70 + .12 * t, 1.565 + .055 * t), (6.22 - .05 * t, 1.595 + .045 * t), .245 - .055 * t


def under(s, x):
    """The wing's lower face at (x, s)."""
    le, te, th = wing_sec(s)
    t = min(max((x - le[0]) / (te[0] - le[0]), .02), .98)
    y = 5 * th * (0.2969 * math.sqrt(t) - 0.1260 * t - 0.3516 * t * t + 0.2843 * t ** 3 - 0.1036 * t ** 4)
    return le[1] + (te[1] - le[1]) * t - y * (te[0] - le[0])


def build_wings(b):
    m = b.m
    up = F.dir(0, 1)
    out = []
    w = K.foil("AH1Z_Wing", [(D(*wing_sec(s)[0], s), D(*wing_sec(s)[1], s), up, wing_sec(s)[2]) for s in (.40, .55, .95, 1.44, 1.98, TIP_S)], m["skin"], 12)
    K.boolean(w, b.solid, keep=True)
    w.data.set_sharp_from_angle(angle=math.radians(40))
    out.append(w)
    # the tip: a flat-sided station carrying a missile rail
    out.append(shell("AH1Z_Tip", [(px(333), 2.235, 2.325, 1.60, 1.80), (px(334.5), 2.215, 2.355, 1.535, 1.87), (px(340), 2.20, 2.375, 1.505, 1.915), (px(398), 2.20, 2.375, 1.505, 1.915), (px(410), 2.215, 2.365, 1.525, 1.845), (px(418), 2.25, 2.34, 1.56, 1.74)], m["skin"], .05))
    out.extend((box("rail", (px(362), 1.725, 2.405), (2.05, .085, .050), m["olive"], .010), box("rails", (px(362), 1.725, 2.432), (1.96, .030, .012), m["steel"], .002)))
    for p in (322, 345, 372, 400):
        out.append(box("rlb", (px(p), 1.725, 2.436), (.05, .060, .012), m["steel_d"], .003))
    out.append(shell("rln", [(px(316), 2.392, 2.418, 1.708, 1.742), (px(320), 2.380, 2.430, 1.683, 1.767)], m["olive"], .01))
    # tip lamps
    out.append(K.lathe("tl", [(.030, -.01), (.028, .02), (.014, .036), (0, .038)], D(px(352), 1.915, 2.29), F.dir(0, 1), m["lamp"], 12, caps=False))
    # flush bolts and hoist points along the underside
    for s in (.80, 1.12, 1.72):
        out.append(box("und", (5.45, under(s, 5.45) + .004, s), (.10, .020, .06), m["steel_d"], .004))
    # pylons: faired, meeting the wing's lower face
    for s, yb in ((POD_S, POD_Y + .195), (LAU_S, LAU_Y - .02)):
        r = []
        for x, k in ((4.86, .010), (4.95, .040), (5.12, .056), (5.62, .056), (5.80, .030), (5.88, .008)):
            r.append((x, s - k, s + k, yb + (.02 if k < .03 else 0), under(s, x) + .03))
        out.append(shell("pyl", r, m["olive"], .04))
        for x in (5.10, 5.60):
            out.append(box("swy", (x, yb + .012, s), (.05, .035, .20), m["steel_d"], .008))
    stores(b, out)
    o.mirror_add(b, "wing", out)
    b.add("wing", K.lathe("nr", [(.030, -.01), (.028, .02), (.014, .036), (0, .038)], D(px(334.6), 1.70, 2.285), F.dir(-1, 0, .25), m["green_lamp"], 12, caps=False), K.lathe("nr", [(.030, -.01), (.028, .02), (.014, .036), (0, .038)], D(px(334.6), 1.70, -2.285), F.dir(-1, 0, -.25), m["red_lamp"], 12, caps=False))
    b.hellfires = [(sd * (LAU_S + HF_AT[r * 2 + k][0]), LAU_Y + HF_AT[r * 2 + k][1]) for r in (0, 1) for k in (0, 1) for sd in (-1, 1)]


def stores(b, out):
    m = b.m
    fw = F.dir(1, 0)
    x0, x1 = POD_X
    L = x1 - x0
    c = D(x0, POD_Y, POD_S)
    # LAU-61: nineteen tubes in a plain drum
    out.append(K.lathe("pod", [(.194, 0), (.200, .012), (.202, .04), (.202, L * .33), (.206, L * .335), (.206, L * .355), (.202, L * .36), (.202, L * .70), (.206, L * .705), (.206, L * .725), (.202, L * .73), (.202, L - .05), (.192, L)], c, fw, m["pod"], 28, caps=False))
    out.extend((K.lathe("podf", [(0, .004), (.194, .004)], c, fw, m["pod_d"], 28, caps=False), K.lathe("podr", [(.192, L - .006), (0, L - .006)], c, fw, m["pod_d"], 24, caps=False)))
    u, r = F.dir(0, 1), F.dir(0, 0, 1)
    for n, rad in ((1, 0), (6, .078), (12, .150)):
        for k in range(n):
            a = 2 * math.pi * (k + .5) / n
            p = c + (u * math.sin(a) + r * math.cos(a)) * rad
            out.append(K.lathe("t", [(.032, .004), (.034, -.006), (.037, -.005), (.037, .012)], p, fw, m["steel_d"], 8, caps=False))
            out.append(K.lathe("th", [(0, -.030), (.012, -.018), (.021, .0), (.026, .003), (.033, .0032)], p, fw, m["black"], 8, caps=False))
            out.append(K.lathe("tr", [(.028, L - .004), (0, L - .003)], p, fw, m["black"], 6, caps=False))
    # M299: a beam, a spine and four rails with their electronics
    s, y = LAU_S, LAU_Y
    X0, X1 = LAU_X
    xm = (X0 + X1) / 2
    g = m["gunm"]
    out.append(shell("lbm", [(X0, s - .05, s + .05, y - .10, y - .02), (X0 + .06, s - .075, s + .075, y - .115, y + .005), (X1 - .10, s - .075, s + .075, y - .115, y + .005), (X1, s - .05, s + .05, y - .09, y - .02)], g, .02))
    out.append(box("lsp", (xm, y - .24, s), (.70, .36, .055), g, .012))
    out.append(box("lel", (X1 - .16, y - .22, s), (.20, .24, .11), m["steel_d"], .012))
    for ds, dy in HF_AT:
        yr = y + dy + .112
        out.append(box("lrl", (xm, yr - .010, s + ds), (1.00, .030, .055), g, .006))
        for xx in (X0 + .16, X1 - .22):
            out.append(tube("lar", [(xx, yr - .005, s + ds), (xx, y - .07 if dy > -.2 else y - .34, s + ds * .12)], .020, g, 6))
        out.append(box("lcl", (X0 + .02, yr - .022, s + ds), (.07, .045, .07), m["steel_d"], .006))


def hellfire(b, s, y):
    """AGM-114: seeker glass, banded body, four canards, four tail fins."""
    m = b.m
    c, ax = D(HF_X0, y, s), F.dir(1, 0)
    q = [K.lathe("hfn", [(0, 0), (.030, .008), (.056, .034), (.0735, .085), (.0755, .10)], c, ax, m["seeker"], 18, caps=False),
         K.lathe("hfb", [(.0765, .098), (.089, .165), (.089, HF_L - .02), (.082, HF_L)], c, ax, m["hf"], 18, caps=False), K.lathe("hfe", [(.083, HF_L - .001), (.045, HF_L - .002), (.040, HF_L - .05), (0, HF_L - .05)], c, ax, m["black"], 14, caps=False)]
    for t, mt in ((.30, "yel"), (.98, "brown")):
        q.append(K.lathe("hfr", [(.0895, t), (.0905, t + .002), (.0905, t + .032), (.0895, t + .034)], c, ax, m[mt], 18, caps=False))
    for k in range(4):
        t = math.radians(45 + 90 * k)
        d = F.dir(0, math.sin(t), math.cos(t))
        n = d.cross(ax)
        q.append(K.foil("hfc", [(c + ax * .23 + d * .085, c + ax * .34 + d * .085, n, .06), (c + ax * .29 + d * .142, c + ax * .34 + d * .142, n, .05)], m["hf"], 2))
        q.append(K.foil("hff", [(c + ax * (HF_L - .42) + d * .085, c + ax * (HF_L - .02) + d * .085, n, .022), (c + ax * (HF_L - .22) + d * .150, c + ax * (HF_L - .02) + d * .150, n, .022)], m["hf"], 2))
    return q


# --- chin turret ------------------------------------------------------------------------------------------------------------
GUN_X, GUN_Y, GUN_L = px(211), py(808.6), 1.86


def build_gun(b):
    m = b.m
    up, ax = F.dir(0, 1), F.dir(-1, 0)
    gm, st = m["gunm"], m["steel_d"]
    h = lambda p: py(p) - GUN_Y          # noqa: E731
    b.gun_yaw_at, b.gun_pivot = D(GUN_X, py(802)), D(GUN_X, GUN_Y)
    c = b.gun_pivot
    b.add("body", K.lathe("tring", [(.20, h(789)), (.330, h(790)), (.347, h(792)), (.347, h(801.7)), (.30, h(801.8))], c, up, m["drum"], 40, caps=False))
    d = K.lathe("drum", [(0, h(802)), (.340, h(802)), (.352, h(802.6)), (.355, h(804)), (.355, h(817)), (.345, h(820.6)), (.315, h(823.4)), (.270, h(824.6)), (0, h(824.8))], c, up, m["drum"], 40, caps=False)
    bm_weld(d)
    # the slot the barrels swing in, down the front and under the chin
    K.boolean(d, K.prism_side("c", F, [(GUN_X - .60, py(803.4)), (GUN_X - .60, py(830)), (GUN_X - .12, py(830)), (GUN_X - .05, py(816)), (GUN_X - .05, py(803.4))], -.115, .115, m["black"]))
    d.data.set_sharp_from_angle(angle=.6)
    b.add("gun_yaw", d)
    for sd in (1, -1):
        b.add("gun_yaw", box("sll", (GUN_X - .335, py(813), sd * .125), (.050, .36, .016), st, .004), K.lathe("trc", [(.055, 0), (.055, .010), (.035, .016), (0, .016)], D(GUN_X, GUN_Y, sd * .352), F.dir(0, 0, sd), st, 16, caps=False))
        for i in range(10):
            t = math.radians(35 + 11 * i)
            q = c + F.dir(-math.cos(t), 0, sd * math.sin(t)) * .355
            b.add("gun_yaw", S.cylinder("dsc", q + up * h(805), q + up * h(805) + F.dir(-math.cos(t), 0, sd * math.sin(t)) * .003, .006, None, 5, st))
    # M197: housing and trunnion inside the drum, a round mantlet filling the slot, recoil sleeves
    P = lambda *q: b.add("gun_pitch", *q)          # noqa: E731
    P(K.lathe("mnt", [(0, -.108), (.115, -.108), (.120, -.10), (.120, .10), (.115, .108), (0, .108)], c, F.dir(0, 0, 1), gm, 20, caps=False))
    P(K.lathe("hsg", [(.085, .05), (.085, .30), (.078, .33), (.078, .44), (.062, .46), (0, .46)], c, ax, gm, 18, caps=False))
    P(box("rcv", (GUN_X - .26, GUN_Y + .085, 0), (.26, .035, .07), st, .006))
    for sd in (1, -1):
        P(tube("rcl", [(GUN_X - .10, GUN_Y - .035, sd * .088), (GUN_X - .40, GUN_Y - .035, sd * .088)], .017, st, 9))
    # three barrels in their clamps, turning on the bore's middle line
    B = lambda *q: b.add("gun_barrels", *q)          # noqa: E731
    B(K.lathe("bhb", [(.060, .455), (.064, .47), (.064, .52), (.050, .53), (0, .53)], c, ax, gm, 15, caps=False))
    for k in range(3):
        t = 2 * math.pi * k / 3 + math.pi / 2
        r = F.dir(0, math.sin(t), math.cos(t)) * .043
        B(K.lathe("brl", [(.021, .50), (.021, .86), (.0165, .90), (.0150, GUN_L - .13), (.019, GUN_L - .12), (.019, GUN_L), (.0100, GUN_L), (.0100, GUN_L - .06), (0, GUN_L - .06)], c + r, ax, gm, 10, caps=False))
    for t0, w in ((.90, .055), (1.36, .035), (GUN_L - .10, .040)):
        B(K.lathe("clm", [(.018, t0 - w / 2), (.066, t0 - w / 2), (.069, t0 - w / 4), (.069, t0 + w / 4), (.066, t0 + w / 2), (.018, t0 + w / 2)], c, ax, st, 18, caps=False))
    mz = b.muzzle = c + ax * GUN_L
    fl = [K.lathe("fls", [(.034, 0), (.090, .09), (.065, .22), (0, .50)], mz, ax, m["flash"], 10, smooth=False, caps=False)]
    for k in range(6):
        t = 2 * math.pi * k / 6
        fl.append(K.lathe("flt", [(.030, 0), (.018, .08), (0, .18)], mz - ax * .05, F.dir(-.35, math.sin(t), math.cos(t)), m["flash"], 5, smooth=False, caps=False))
    b.add("gun_flash", *fl)


def bm_weld(ob, d=2e-4):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=d)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


# --- tail --------------------------------------------------------------------------------------------------------------------
TAIL_HUB = (px(779), py(706.6), -.60)


def build_tail(b):
    m = b.m
    sk = m["skin"]
    up = F.dir(0, 1)
    side = F.dir(0, 0, 1)
    f = K.foil("AH1Z_Fin", [(D(px(a), py(ya)), D(px(c), py(yc)), side, th) for a, ya, c, yc, th in ((700, 772, 763, 779.5, .155), (712, 758, 768.4, 771, .155), (735, 738.6, 775.6, 755, .165), (756, 721, 782.4, 740, .19), (771, 708.6, 787, 730, .20), (773.6, 706.4, 787.6, 728.6, .16))], sk, 11)
    f.data.set_sharp_from_angle(angle=math.radians(40))
    b.add("fin", f)
    # intermediate fairing where the shaft turns up, the seams' cover strip on the leading edge
    b.add("fin", shell("igb", [(px(706), -.05, .05, py(768), py(759)), (px(716), -.095, .095, py(770), py(756.6)), (px(732), -.105, .105, py(772), py(752)), (px(742), -.06, .06, py(772), py(752))], m["olive"], .05))
    # the 90 degree gearbox open at the fin's top, its shaft reaching out to port
    hx, hy, hs = TAIL_HUB
    c = D(hx, hy, 0)
    b.add("fin", K.lathe("tgb", [(.06, -.30), (.095, -.26), (.115, -.17), (.150, -.13), (.160, -.02), (.160, .08), (.135, .14), (.115, .17), (.115, .195), (0, .20)], c, F.dir(-.52, .85), m["gear"], 20, caps=False))
    b.add("fin", K.lathe("tgs", [(.135, .02), (.145, .13), (.110, .17), (.085, .24), (.085, .34), (.060, .36), (.045, .44)], c, F.dir(0, 0, -1), m["gear"], 20, caps=False))
    for k in range(8):
        t = 2 * math.pi * k / 8
        q = c + F.dir(math.cos(t), math.sin(t), 0) * .120
        b.add("fin", S.cylinder("tgb2", q + F.dir(0, 0, -.12), q + F.dir(0, 0, -.165), .012, None, 6, m["steel"]))
    b.add("fin", tube("tgl", [(hx - .10, hy - .30, -.09), (hx - .06, hy - .14, -.17), (hx + .02, hy + .02, -.18)], .010, m["steel_d"], 6), tube("tgl", [(hx - .10, hy - .30, .09), (hx - .06, hy - .12, .15), (hx + .03, hy + .10, .10)], .010, m["steel_d"], 6))
    b.add("fin", S.uv_sphere("oil", D(hx + .06, hy - .02, .15), 1.0, 12, 8, m["steel_d"], (.045, .05, .06)))
    # fixed stabiliser right through the boom
    # (its place and taper from the plan view and photos: the side view shows it too far forward)
    st = [(px(737), px(763), 1.60, .10), (px(733.6), px(765), 1.57, .13), (px(731.6), px(766), 1.48, .15), (px(716), px(767.4), 0, .150)]
    secs = [(D(a, py(775.2), -s), D(c, py(774.8), -s), up, th) for a, c, s, th in st] + [(D(a, py(775.2), s), D(c, py(774.8), s), up, th) for a, c, s, th in reversed(st[:-1])]
    w = K.foil("AH1Z_Stab", secs, sk, 10)
    w.data.set_sharp_from_angle(angle=math.radians(40))
    b.add("fin", w)
    for sd in (1, -1):
        q = [(713, .03, 776.4, 774), (719, HULL.half(px(719), py(775)) + .030, 779.6, 770.8), (757, HULL.half(px(757), py(774)) + .030, 778, 771.6), (766, .05, 776, 773.6)]
        b.add("fin", shell("stf", [(px(p), min(.02 * sd, w * sd), max(.02 * sd, w * sd), py(y0), py(y1)) for p, w, y0, y1 in q], m["olive"], .03))
        # rear-looking warning eyes at the fin's foot, tail lamps
        q = D(px(759), py(771.6), sd * .115)
        b.add("fin", K.lathe("rwr", [(.030, -.20), (.062, -.10), (.066, 0), (.060, .02), (.050, .02), (.046, .008), (0, .006)], q, F.dir(.86, 0, sd * .5), m["olive"], 16, caps=False), K.lathe("rwl", [(.047, .010), (.028, .026), (0, .032)], q, F.dir(.86, 0, sd * .5), m["lens"], 14, caps=False))
    b.add("fin", K.lathe("tll", [(.028, -.03), (.030, .015), (.018, .040), (0, .044)], D(px(776.8), py(752.6)), F.dir(1, .3), m["lamp"], 12, caps=False))
    # tail skid: a small ventral blade and the curved bumper
    b.add("fin", K.foil("vnt", [(D(px(728), py(784.6)), D(px(754), py(780.6)), side, .10), (D(px(740), py(791.6)), D(px(756), py(790)), side, .08), (D(px(750), py(796)), D(px(759), py(795.4)), side, .06)], m["olive"], 4))
    b.add("fin", tube("tsk", [(px(745), py(793), 0), (px(756), py(797.6), 0), (px(772), py(800.4), 0), (px(788), py(802.4), 0), (px(795), py(802), 0)], .030, m["olive"], 9, [.020, .030, .030, .028, .020]))


# --- skids -----------------------------------------------------------------------------------------------------------------------
SKID_S = 1.12


def strap(name, pts, x, w, t, mat, lean=0.0):
    """A flat arched spring leg: centre line (s, y) with width w along x and thickness t."""
    vs, fs = [], []
    n = len(pts)
    for i, (s, y) in enumerate(pts):
        a, c = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, n - 1)])
        d = (c - a).normalized()
        nx = Vector((-d.y, d.x))
        k = i / (n - 1)
        ww, tt = w * (1 - .12 * k), t * (1 - .25 * k)
        for u, v in ((-1, -.55), (-.8, -1), (.8, -1), (1, -.55), (1, .55), (.8, 1), (-.8, 1), (-1, .55)):
            vs.append(D(x + lean * k + u * ww / 2, y + nx.y * v * tt / 2, s + nx.x * v * tt / 2))
    for i in range(n - 1):
        for j in range(8):
            q = (j + 1) % 8
            fs.append((i * 8 + j, i * 8 + q, (i + 1) * 8 + q, (i + 1) * 8 + j))
    fs += [tuple(range(8)), tuple(range((n - 1) * 8, n * 8))[::-1]]
    ob = S.mesh_object(name, vs, fs, mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.6)
    return ob


def build_gear(b):
    m = b.m
    out = []
    r = .056
    y0 = r + .012
    out.append(tube("sk", [(px(247.5), y0 + .150, SKID_S), (px(250), y0 + .118, SKID_S), (px(256), y0 + .060, SKID_S), (px(262), y0 + .020, SKID_S), (px(269), y0, SKID_S), (px(300), y0, SKID_S), (px(340), y0, SKID_S), (px(400), y0, SKID_S), (px(436), y0, SKID_S), (px(438.6), y0, SKID_S)], r, m["olive"], 14, [.030, .048, r, r, r, r, r, r, r, .040]))
    out.append(shell("shoe", [(px(266), SKID_S - .045, SKID_S + .045, .000, .045), (px(434), SKID_S - .045, SKID_S + .045, .000, .045)], m["steel_d"], .012))
    b.leg_x = []
    for p in (303, 403.6):
        x = px(p)
        b.leg_x.append(x)
        arch = [(.36, .600), (.50, .665), (.60, .690), (.70, .685), (.80, .640), (.90, .550), (.98, .430), (1.045, .290), (1.09, .165), (1.105, .110)]
        out.append(strap("leg", arch, x, .185, .062, m["olive"], -.01))
        out.append(shell("saddle", [(x - .16, SKID_S - .062, SKID_S + .062, y0 - .010, y0 + .055), (x - .11, SKID_S - .070, SKID_S + .066, y0 - .010, y0 + .092), (x + .10, SKID_S - .070, SKID_S + .066, y0 - .010, y0 + .092), (x + .15, SKID_S - .062, SKID_S + .062, y0 - .010, y0 + .055)], m["olive"], .035))
        for dx in (-.08, .08):
            for ds in (-.064, .062):
                out.append(S.cylinder("sbl", D(x + dx, y0 + .06, SKID_S + ds), D(x + dx, y0 + .06, SKID_S + ds * 1.22), .012, None, 6, m["steel"]))
        # fairing where the spring enters the belly
        out.append(shell("lfr", [(x - .15, .44, .545, .56, .72), (x - .12, .44, .585, .53, .765), (x + .12, .44, .585, .53, .765), (x + .15, .44, .545, .56, .72)], m["olive"], .05))
    out.extend((K.lathe("twr", [(.022, -.02), (.022, .05), (.034, .055), (.034, .075), (0, .080)], D(px(290), y0 + r - .004, SKID_S), F.dir(0, 1), m["steel_d"], 10, caps=False), K.lathe("twr", [(.022, -.02), (.022, .05), (.034, .055), (.034, .075), (0, .080)], D(px(420), y0 + r - .004, SKID_S), F.dir(0, 1), m["steel_d"], 10, caps=False)))
    o.mirror_add(b, "skids", out)


# --- small parts --------------------------------------------------------------------------------------------------------------------
def build_small(b):
    m = b.m
    bel = lambda x: HULL.side(x)[0][0]          # noqa: E731
    # belly: sensor fairing, aerials, footing of the search light, wire cutter ahead of the skids
    b.add("body", shell("blf", [(px(429), -.03, .03, py(821), py(818)), (px(434), -.15, .15, py(823.6), py(817)), (px(450), -.15, .15, py(823.6), py(816)), (px(457), -.03, .03, py(819), py(815))], m["olive"], .03))
    x = px(518)
    b.add("body", tube("aft", [(x, bel(x) + .02, 0), (x, py(816.4), 0)], .055, m["steel_d"], 12), K.lathe("afd", [(.055, 0), (.11, .012), (.11, .045), (0, .047)], D(x, py(816.4)), F.dir(0, -1), m["steel_d"], 18, caps=False))
    for p in (365, 634):
        x = px(p)
        b.add("body" if p < 500 else "tail", K.foil("bla", [(D(x, bel(x) + .02), D(x + .20, bel(x + .2) + .02), F.dir(0, 0, 1), .10), (D(x + .06, bel(x) - .17), D(x + .17, bel(x) - .17), F.dir(0, 0, 1), .09)], m["olive"], 4))
    b.add("body", K.lathe("sl", [(.105, -.04), (.110, .035), (.094, .042), (.088, .020), (0, .012)], D(px(262), bel(px(262)), -.18), F.dir(-.25, -1), m["steel_d"], 18, caps=False), K.lathe("sll", [(.088, .022), (.05, .034), (0, .038)], D(px(262), bel(px(262)), -.18), F.dir(-.25, -1), m["lamp"], 16, caps=False))
    b.add("body", K.foil("wct", [(D(px(246), bel(px(246)) + .02), D(px(258), bel(px(258)) + .02), F.dir(0, 0, 1), .08), (D(px(243.6), py(834)), D(px(246), py(834.6)), F.dir(0, 0, 1), .16)], m["steel_d"], 3))
    for sd in (1, -1):
        # the tall drains and vents behind the wing: dark slots in rounded rims
        for p, y0, y1, w in ((437.4, 796, 774.4, .070), (461, 799, 778.6, .050), (469.6, 799, 778.6, .050)):
            x = px(p)
            q = K.round_poly(O.rect((x - w, x + w), (py(y0), py(y1))), w * .95, 5)
            b.add("body", o.panel_on(O.rect((x - w, x + w), (py(y0), py(y1))), sd, .002, .003, m["black"], r=w * .95, ny=4), tube("slr", [on(a, c, sd, .004) for a, c in q + q[:1]], .011, m["olive"], 6))
        # equipment bay grille on the boom, chaff and flare boxes
        q = O.rect((px(500), px(516)), (py(794), py(776)))
        b.add("body", tube("bdr", [on(a, c, sd, .001) for a, c in K.round_poly(q, .03) + [K.round_poly(q, .03)[0]]], .006, m["olive"], 5))
        for i in range(8):
            y = py(792) + (py(778) - py(792)) * i / 7
            b.add("body", tube("bdl", [on(px(502), y, sd, .001), on(px(514), y, sd, .001)], .008, m["black"], 4))
        x, y = px(598), py(782)
        h = HULL.half(x, y)
        b.add("tail", box("chf", (x, y, sd * (h + .030)), (.30, .20, .085), m["olive"], .012), box("chff", (x, y, sd * (h + .0735)), (.26, .165, .004), m["black"]))
        for k in range(6):
            for j in range(4):
                b.add("tail", box("chc", (x - .108 + k * .043, y - .060 + j * .040, sd * (h + .0755)), (.034, .031, .006), m["steel"]))
        # steps, fuel cap, static port, formation lights
        x, y = px(330), py(742.6)
        b.add("body", K.lathe("fc", [(.050, 0), (.050, .008), (.040, .010), (0, .010)], D(*on(x, y, sd, -.003)), F.dir(0, 0, sd), m["steel_d"], 14, caps=False)) if sd < 0 else None
        for p0, p1, yy, nd in ((248, 262, 771.5, "body"), (655, 673, 774, "tail")):
            q = O.rect((px(p0), px(p1)), (py(yy) - .022, py(yy) + .022))
            b.add(nd, o.panel_on(q, sd, .002, .004, m["form"], r=.01, ny=2))
        b.add("tail", tube("hnd", [on(px(686), py(768.6), sd, 0), on(px(686), py(768.6), sd, .035), on(px(694), py(768.6), sd, .035), on(px(694), py(768.6), sd, 0)], .009, m["steel_d"], 6))
        b.add("tail", K.lathe("inl", [(.026, -.02), (.026, .012), (.012, .022), (0, .023)], D(*on(px(700), py(774), sd, 0)), F.dir(0, 0, sd), m["lamp"], 10, caps=False))


# --- rotors ---------------------------------------------------------------------------------------------------------------------------
RAD, FOLD = 7.315, 1.86


def build_rotors(b):
    m = b.m
    up = Vector((0, 0, 1))
    H = HUB
    A = lambda *q: b.add("rotor", *q)       # noqa: E731
    blk, st, sd_ = m["hub"], m["steel"], m["steel_d"]
    A(K.lathe("mst", [(.085, -.43), (.085, -.19), (.13, -.18), (.13, -.10), (.10, -.09), (.10, .10), (.13, .11), (.13, .15), (.09, .17), (.09, .20), (.060, .215), (0, .22)], H, up, sd_, 20, caps=False))
    import mi35_hull
    plate = mi35_hull.box_at
    for k in range(4):
        a = math.radians(45 + 90 * k)
        z0 = .034 if k % 2 else -.034                    # two composite yokes lie crossed, one on the other
        R = lambda r, t=0.0, z=0.0, a=a: H + Vector((math.cos(a) * r - math.sin(a) * t, math.sin(a) * r + math.cos(a) * t, z))    # noqa: E731
        dr = R(1) - H
        A(K.foil("yk", [(R(r, w, z0), R(r, -w, z0), up, .055 / (2 * w)) for r, w in ((.02, .150), (.20, .165), (.36, .115), (.60, .095))], sd_, 5))
        # grip clamps: fat elastomer bearings above and below the yoke, held by four bolts
        for z, sg in ((.05, 1), (-.05, -1)):
            A(K.lathe("brg", [(.105, z), (.112, z + .02 * sg), (.112, z + .085 * sg), (.085, z + .10 * sg), (.085, z + .135 * sg), (.050, z + .15 * sg), (0, z + .15 * sg)], R(.36), up, blk, 16, caps=False))
        A(plate("clp", R(.36, 0, .085), dr, (.30, .27, .040), blk), plate("clp", R(.36, 0, -.085), dr, (.30, .27, .040), blk))
        for u in (-.115, .115):
            for v in (-.105, .105):
                A(S.cylinder("cbl", R(.36 + u, v, -.125), R(.36 + u, v, .125), .016, None, 7, st))
        # cuff: a hollow fairing out to the fold hinge
        sec = lambda r, w, h, z=0.0: [R(r, w * c, z + h * s) for c, s in ((-1, -.45), (-.72, -1), (.72, -1), (1, -.45), (1, .45), (.72, 1), (-.72, 1), (-1, .45))]          # noqa: E731
        vs = [p for q in ((.30, .110, .070), (.50, .140, .078), (.80, .135, .072), (1.40, .130, .064), (1.70, .135, .062)) for p in sec(*q)]
        n = 8
        fs = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(4) for j in range(n)] + [tuple(range(n)), tuple(range(4 * n, 5 * n))]
        cf = S.mesh_object("cuf", vs, fs, blk, True)
        S.fix_normals(cf)
        cf.data.set_sharp_from_angle(angle=.7)
        A(cf)
        # fold joint: two forks, the big hinge pin and the lock pin, the fold motor
        for z in (.066, -.066):
            A(plate("frk", R(FOLD - .02, 0, z), dr, (.40, .30, .026), sd_))
        for r_, t, rr, hh in ((FOLD - .02, .095, .046, .125), (FOLD - .02, -.095, .046, .125), (FOLD + .13, .10, .022, .100), (FOLD + .13, -.10, .022, .100), (FOLD - .16, .10, .022, .100), (FOLD - .16, -.10, .022, .100)):
            A(K.lathe("pin", [(0, -hh), (rr * .8, -hh), (rr, -hh + .012), (rr, hh - .012), (rr * .8, hh), (0, hh)], R(r_, t), up, sd_, 12, caps=False))
        A(plate("mot", R(FOLD - .02, -.165, 0), dr, (.17, .07, .11), blk))
        # pitch horn on the leading side, its link down through the collar to the swashplate
        A(S.tube("hrn", [R(.42, .10, -.02), R(.42, .20, -.035), R(.34, .275, -.045)], .032, 8, sd_, True))
        A(S.tube("plk", [R(.34, .275, -.045), R(.27, .235, -.46)], .020, 8, sd_, True))
        A(S.uv_sphere("ple", R(.34, .275, -.045), .034, 8, 6, sd_))
        # blade: root taper to a .635 m chord, washout, swept anhedral tip, resting droop
        drp = lambda r: -.0062 * max(r - 1.0, 0) ** 1.75          # noqa: E731

        def sc(r, lead, trail, th, tw):
            z, t = drp(r), math.radians(tw)
            return (R(r, lead * math.cos(t), z + lead * math.sin(t)), R(r, -trail * math.cos(t), z - trail * math.sin(t)), up, th)
        bl = [sc(1.72, .118, .118, .26, 5), sc(2.05, .122, .140, .22, 6), sc(2.45, .150, .300, .15, 7), sc(2.90, .160, .470, .12, 7)]
        for i in range(1, 9):
            r = 2.90 + (6.75 - 2.90) * i / 8
            bl.append(sc(r, .160, .475, .105, 7 - 9 * i / 8))
        bl += [sc(7.05, .06, .470, .09, -2.2), sc(RAD, -.10, .455, .055, -2.6)]
        A(K.foil("AH1Z_Blade%d" % (k + 1), bl, m["blade"], 8, .008))
        A(K.foil("ero", [sc(r, .1618, -.085, .22, 7 - 9 * (r - 2.90) / 3.85) for r in (3.2, 4.4, 5.6, 6.72)], m["ero"], 4))
        A(plate("tab", R(5.35, -.50, drp(5.35) - .004), dr, (.50, .06, .004), m["blade"]))
        A(plate("dot", R(6.2, -.12, drp(6.2) + .034), dr, (.05, .05, .003), m["ero"]))
    # rotating swashplate with its scissors
    A(K.lathe("swr", [(.11, -.50), (.27, -.505), (.31, -.49), (.31, -.46), (.27, -.445), (.11, -.44)], H, up, sd_, 26, caps=False))
    for a in (0, math.pi):
        d = Vector((math.cos(a), math.sin(a), 0))
        A(S.tube("scs", [H + d * .10 + up * -.20, H + d * .25 + up * -.31, H + d * .24 + up * -.46], .022, 7, sd_, True))
        A(plate("scb", H + d * .11 + up * -.20, d, (.10, .10, .06), sd_))
    tailrotor(b)


def tailrotor(b):
    """Two teetering pairs of blades on one shaft, crossed, their pitch links in front."""
    m = b.m
    th = D(*TAIL_HUB)
    b.tail_hub = th
    ax = Vector((-1, 0, 0))
    T = lambda *q: b.add("tailrotor", *q)        # noqa: E731
    T(K.lathe("thub", [(.045, -.17), (.070, -.16), (.070, -.09), (.050, -.08), (.050, .05), (.072, .06), (.072, .11), (.040, .12), (.040, .20), (.060, .21), (.060, .235), (.03, .25), (0, .25)], th, ax, m["steel_d"], 16, caps=False))
    fy, uz = Vector((0, 1, 0)), Vector((0, 0, 1))
    for k in range(4):
        a = math.radians(33 + 90 * k)
        c = th + ax * (.0 if k % 2 else .085)
        rd = uz * math.sin(a) + fy * math.cos(a)
        tn = uz * math.cos(a) - fy * math.sin(a)
        T(S.tube("tarm", [c + rd * .02, c + rd * .16, c + rd * .36], .036, 8, m["steel_d"], True, [.050, .042, .034]))
        T(S.cylinder("tbr", c + rd * .15 - tn * .062, c + rd * .15 + tn * .062, .024, None, 8, m["steel"]))
        T(S.tube("tph", [c + rd * .28 + tn * .09, th + ax * .218 + rd * .05 + tn * .045], .010, 5, m["steel"], True), S.tube("tphb", [c + rd * .28, c + rd * .28 + tn * .09], .016, 5, m["steel_d"], True))
        tw = math.radians(9)

        def ts(r, w, t, c=c, rd=rd, tn=tn):
            q = tn * math.cos(tw) + ax * math.sin(tw)
            return (c + rd * r + q * w * .32, c + rd * r - q * w * .68, ax * math.cos(tw) - tn * math.sin(tw), t)
        T(K.foil("tbl", [ts(.28, .09, .45), ts(.40, .16, .20), ts(.50, .290, .12), ts(1.44, .290, .095), ts(1.485, .260, .05)], m["blade_t"], 6))


def static_mast(b):
    """What stands still under the rotor: the mast's housing, lower swashplate and its three actuators."""
    m = b.m
    up = Vector((0, 0, 1))
    T = lambda *q: b.add("top", *q)         # noqa: E731
    T(K.lathe("msh", [(.150, -.60), (.140, -.56), (.105, -.54), (.105, -.44)], HUB, up, m["steel_d"], 18, caps=False))
    T(K.lathe("sws", [(.106, -.56), (.30, -.562), (.335, -.548), (.335, -.522), (.30, -.512), (.106, -.51)], HUB, up, m["steel"], 26, caps=False))
    for a in (90, 215, 325):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        T(S.tube("act", [HUB + d * .29 + up * -.54, HUB + d * .31 + up * -.66], .026, 8, m["steel"], True))

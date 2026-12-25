"""Mi-24V Hind-E (game id mi24v) as the Soviet army flew it in East Germany in 1988, our own model: the
Mi-35M's airframe (mi35*.py, which was measured off the Mi-24V sheet in the first place) with what the V has
of its own: long drooping wings with four S-8 pods and the Shturm tubes under their tips, the four-barrelled
YakB in the USPU-24 turret, the Raduga-F sight box and the guidance pod in a bulged chin, the Mi-8's rotor head
with 17.3 m blades, a three-blade tail rotor, wheels that retract, dials instead of screens."""
import math

import bpy
from mathutils import Matrix, Vector

import heli_lib as S
import mi17_hull
import mi35 as M
import mi35_hull as H
import mi35_in as I
import mi35_paint as T
import mil_lib as K
import paint as P

F, D, BODY = H.F, H.D, H.BODY
tube, box, shell = H.tube, H.box, H.shell

# --- the wings ---------------------------------------------------------------------------------------------
#        s, leading edge, trailing edge, thickness
WING = [(.70, (6.10, 1.29), (7.67, .80), .20), (.98, (6.20, 1.215), (7.50, .765), .185), (3.08, (6.47, .705), (7.24, .445), .115), (3.15, (6.52, .68), (7.20, .45), .085)]
PODS = (1.70, 2.29)                           # the four B-8V20A


def wing_y(s, x):
    """Middle of the wing's section at (s, x)."""
    for a, c in zip(WING, WING[1:]):
        if a[0] <= s <= c[0]:
            t = (s - a[0]) / (c[0] - a[0])
            le, te = [[a[k][j] + (c[k][j] - a[k][j]) * t for j in (0, 1)] for k in (1, 2)]
            return le[1] + (te[1] - le[1]) * (x - le[0]) / (te[0] - le[0])
    return WING[-1][1][1]


def wings(b):
    m, sk = b.m, b.m["skin"]
    for sd in (1, -1):
        secs = [(D(*le, sd * s), D(*te, sd * s), F.dir(.30, .95), th) for s, le, te, th in WING]
        w = K.foil("Mi35_Wing", secs, sk, 8, .012)
        K.boolean(w, b.solid, keep=True)
        w.data.set_sharp_from_angle(angle=math.radians(40))
        b.add("wing", w)
        # the lamp and the rounded tip block the launch rails' post hangs from
        b.add("wing", shell("tipb", [(6.34, sd * 3.12, sd * 3.26, .60, .70), (6.44, sd * 3.10, sd * 3.31, .52, .77), (7.02, sd * 3.10, sd * 3.31, .40, .60), (7.16, sd * 3.13, sd * 3.27, .42, .52)], m["olive"], .05))
        b.add("wing", K.lathe("wlamp", [(.045, -.02), (.042, .02), (.025, .045), (0, .05)], D(6.62, .60, sd * 3.31), (sd, 0, 0), m["red_lamp" if sd < 0 else "green_lamp"], 12, caps=False))
        # pylons: a streamlined fairing out of the leading edge, a hook beam under it
        for s in PODS:
            y0, y1 = wing_y(s, 6.30), wing_y(s, 7.20)
            b.add("wing", shell("pyl", [(6.02, sd * (s - .025), sd * (s + .025), y0 - .15, y0 - .05), (6.16, sd * (s - .06), sd * (s + .06), y0 - .22, y0 + .06), (6.40, sd * (s - .07), sd * (s + .07), y0 - .24, y0 + .05), (7.10, sd * (s - .06), sd * (s + .06), y1 - .20, y1 + .02), (7.40, sd * (s - .025), sd * (s + .025), y1 - .13, y1 - .04)], m["olive"], .04))
        # the post down to the missile beam: it stands out from the tip and leans a little aft
        b.add("wing", shell_post(sd, m["olive"]))
        b.add("wing", shell("mbeam", [(6.10, sd * 3.03, sd * 3.35, -.03, .02), (6.18, sd * 3.00, sd * 3.38, -.05, .04), (6.98, sd * 3.00, sd * 3.38, -.05, .04), (7.06, sd * 3.03, sd * 3.35, -.03, .02)], m["olive"], .02))
        for x in (6.24, 6.92):
            for s in MISS_S:
                b.add("wing", box("clamp", (x, -.07, sd * s), (.07, .07, .10), m["steel_d"], .01))


def shell_post(sd, mat):
    """A streamlined upright: rings at several heights, long in x."""
    vs, n, rows = [], 12, []
    for y, x0, x1 in ((.02, 6.30, 6.98), (.20, 6.36, 6.96), (.57, 6.42, 6.96)):
        rows.append(len(vs))
        for i in range(n):
            a = 2 * math.pi * i / n
            c = math.cos(a)
            vs.append(D((x0 + x1) / 2 + (x1 - x0) / 2 * c, y, sd * 3.20 + .045 * math.sin(a)))
    fs = [(r + i, r + (i + 1) % n, r + n + (i + 1) % n, r + n + i) for r in rows[:-1] for i in range(n)]
    fs += [tuple(range(n)), tuple(range(rows[-1], rows[-1] + n))]
    ob = S.mesh_object("post", vs, fs, mat, True)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=.7)
    return ob


# --- under the nose -----------------------------------------------------------------------------------------
CHIN = K.Loft([(.52, -.44, -.38, -.30, .28, 2.2, 2.2), (.66, -.52, -.38, -.28, .42, 2.2, 2.4), (.90, -.585, -.38, -.27, .52, 2.2, 2.5), (1.20, -.60, -.38, -.27, .575, 2.2, 2.5),
               (1.50, -.565, -.38, -.27, .59, 2.2, 2.5), (1.72, -.51, -.38, -.27, .56, 2.2, 2.4), (1.98, -.42, -.38, -.30, .40, 2.2, 2.2)])


def sensors(b):
    m = b.m
    b.add("body", K.skin("Mi35_HullChin", F, CHIN, [.52, .58, .66, .78, .90, 1.05, 1.20, 1.35, 1.50, 1.62, 1.72, 1.85, 1.98], 16, m["skin"]))
    # Raduga-F: a box with a round back; its two armoured shutters stand open beside the glass
    s0, s1 = .20, .585
    b.add("body", shell("rad", [(.86, s0, s1, -.86, -.50), (1.24, s0, s1, -.86, -.48), (1.40, s0, s1, -.86, -.46), (1.55, s0 + .02, s1 - .02, -.81, -.44), (1.66, s0 + .05, s1 - .05, -.72, -.42), (1.73, s0 + .09, s1 - .09, -.60, -.42)], m["olive"], .05))
    b.add("body", box("radf", (.858, -.68, (s0 + s1) / 2), (.012, .27, s1 - s0 - .05), m["black"], .0))
    for c, w in ((.30, .13), (.47, .16)):
        b.add("body", K.lathe("radl", [(w * .5, 0), (w * .5, .020), (w * .42, .026), (w * .40, .012), (0, .010)], D(.852, -.68, c), F.dir(-1, 0), m["lens"], 18, caps=False))
    for s, lean in ((s0 - .012, .07), (s1 + .012, -.07)):
        b.add("body", K.prism_top("shut", F, [(.86, s), (.86, s + .016), (.60, s + .016 - lean), (.60, s - lean)], -.835, -.525, m["olive"]))
        b.add("body", box("shuh", (.885, -.68, s + .008), (.05, .26, .03), m["steel_d"], .008))
    # the guidance antenna: a radome egg on a short neck to port
    c, ax = D(.49, -.745, -.39), F.dir(1, 0)
    b.add("body", K.lathe("egg", [(0, 0), (.055, .014), (.10, .050), (.130, .11), (.140, .19), (.140, .215)], c, ax, m["radome"], 22, caps=False))
    b.add("body", K.lathe("eggb", [(.120, .20), (.146, .205), (.148, .25), (.146, .32), (.135, .42), (.11, .52), (.06, .61), (0, .64)], c, ax, m["olive"], 22, caps=False))
    b.add("body", shell("eggn", [(.72, -.45, -.33, -.66, -.45), (.80, -.47, -.31, -.67, -.44), (.94, -.47, -.31, -.66, -.44), (1.02, -.44, -.34, -.62, -.46)], m["olive"], .03))
    b.sight = D(.85, -.68, .47)
    # the L-166V "Lipa" infrared jammer on the spine behind the cowling
    b.add("body", K.lathe("lipa", [(.20, -.02), (.19, .10), (.155, .20), (.150, .22), (.165, .24), (.165, .27), (.150, .285), (.150, .34), (.165, .355), (.165, .385), (.150, .40), (.150, .46), (.165, .475), (.165, .505), (.14, .54), (.08, .60), (0, .615)], D(8.66, 1.955), F.dir(0, 1), m["steel_d"], 20, caps=False))
    # armoured box and gun camera on the port nose, landing light
    for sd in (1, -1):
        b.add("body", box("nvent", (.40, -.12, sd * (BODY.half(.40, -.12) + .002)), (.12, .06, .014), m["black"], .004))
    b.add("body", K.lathe("camera", [(.045, -.10), (.045, .02), (.036, .03), (.034, .015), (0, .012)], D(1.80, -.18, -(BODY.half(1.8, -.18) + .035)), F.dir(-1, 0), m["olive"], 12, caps=False))


# --- weapons ------------------------------------------------------------------------------------------------
MISS_S = (3.05, 3.35)
MISS_X, MISS_Y = (5.72, 7.55), -.165


def weapons(b):
    m = b.m
    gx, gy = H.GUN_AT
    piv = b.gun_pivot = D(gx, gy, 0)
    up = F.dir(0, 1)
    # USPU-24: a round turret half sunk in the chin
    b.add("gun_mount", K.lathe("ring", [(.27, -.06), (.285, -.02), (.28, .02), (.25, .03)], piv, -up, m["steel_d"], 26, caps=False))
    b.add("gun_yaw", K.lathe("tur", [(.262, -.04), (.262, .05), (.245, .12), (.20, .18), (.12, .215), (0, .225)], piv, -up, m["olive"], 26, caps=False))
    for s in (1, -1):
        b.add("gun_yaw", box("cheek", (gx - .19, gy - .075, s * .105), (.24, .16, .035), m["olive"], .015))
    # YakB-12.7: housing, barrel casing, four long barrels in two clamps
    ax, gc = F.dir(-1, 0), gy - .085
    b.add("gun_pitch", box("brch", (gx - .16, gc, 0), (.30, .13, .15), m["steel_d"], .02))
    c = D(gx, gc, 0)
    b.add("gun_pitch", K.lathe("cas", [(.060, .28), (.066, .30), (.066, .42), (.058, .44), (.058, .50), (.064, .51), (.064, .54), (0, .545)], c, ax, m["gunmetal"], 18, caps=False))
    r, u = F.dir(0, 0, 1), up
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        p = c + (r * math.cos(a) + u * math.sin(a)) * .030
        b.add("gun_pitch", K.lathe("brl", [(.0165, .53), (.0165, 1.04), (.0085, 1.04), (.0075, .98)], p, ax, m["gunmetal"], 10, caps=False))
        b.add("gun_pitch", K.lathe("bore", [(.008, .985), (0, .985)], p, ax, m["black"], 8, caps=False))
    for t in (.80, 1.00):
        b.add("gun_pitch", K.lathe("clamp", [(.030, t - .014), (.051, t - .014), (.051, t + .014), (.030, t + .014)], c, ax, m["steel_d"], 16, caps=False))
    b.muzzle = D(gx - 1.04, gc, 0)
    b.add("gun_flash", S.cylinder("DoorGun_Flash_L", b.muzzle, b.muzzle + ax * .40, .08, .01, 10, m["flash"]))
    # the pods: the Mi-35M's own drum, on four pylons, the outer ones lower with the wing
    b.pods = []
    for s in PODS:
        for sd in (-1, 1):
            b.pods.append(H.rocket_pod(b, sd * s, wing_y(s, 6.7) - .56, 5.52))
            for x in (6.35, 6.90):
                y = wing_y(s, x)
                b.add("wing", box("lugb", (x, y - .24, sd * s), (.10, .12, .06), m["steel_d"], .008))
    # 9M114 Shturm: two tubes a side, upper missiles are not carried
    fw = F.dir(-1, 0)
    b.ataka = []
    L = MISS_X[1] - MISS_X[0]
    for s in MISS_S:
        for sd in (-1, 1):
            c = D(MISS_X[0], MISS_Y, sd * s)
            o = [K.lathe("tb", [(.076, .0), (.090, .006), (.090, .05), (.075, .06), (.075, .50), (.083, .51), (.083, .56), (.075, .57), (.075, 1.24), (.083, 1.25), (.083, 1.30), (.075, 1.31), (.075, L - .10), (.090, L - .09), (.090, L), (.066, L)], c, -fw, m["tube"], 16, caps=False),
                 K.lathe("tf", [(0, -.016), (.05, -.010), (.077, .004)], c, -fw, m["tcap"], 16, caps=False), K.lathe("tr", [(.067, L - .003), (0, L - .003)], c, -fw, m["black"], 12, caps=False)]
            b.ataka.append((c, o))


# --- the wheels -----------------------------------------------------------------------------------------------
NP = (2.48, -.25)                                 # the nose leg swings aft about this point
MROOT = (6.60, .10, .72)                          # the main leg about this one
MUP = (.80, .06, -.30)                            # where the wheel's middle ends up from there


def gear(b):
    m = b.m
    nx, ny, ns = H.NOSE_W
    A = lambda *o: b.add("gear_N", *o)          # noqa: E731
    b.add("body", box("nwell", (2.82, -.462, 0), (1.10, .012, .44), m["black"]))
    for sd in (1, -1):
        A(K.wheel("nw", D(nx, ny, sd * ns), .22, .14, m))
        b.add("body", box("nwd", (2.80, -.53, sd * .245), (1.06, .14, .014), m["olive"], .004))
    A(tube("nstrut", [(NP[0], NP[1], 0), (2.455, -.62, 0)], .055, m["olive"], 12), tube("npist", [(2.455, -.60, 0), (2.44, -.80, 0)], .038, m["chrome"], 12),
      tube("narm", [(2.44, -.78, 0), (2.50, -.90, 0), (nx, ny, 0)], .040, m["olive"], 10), tube("naxle", [(nx, ny, -ns), (nx, ny, ns)], .028, m["steel"], 10),
      tube("ndrag", [(2.455, -.60, 0), (2.62, -.40, .06)], .022, m["olive"], 6), box("nlamp", (2.39, -.62, 0), (.05, .09, .09), m["lamp"], .012))
    mx, my, ms = H.MAIN_W
    for sd, nm in ((1, "R"), (-1, "L")):
        A = lambda *o: b.add("gear_" + nm, *o)          # noqa: E731, B023
        A(K.wheel("mw", D(mx, my, sd * ms), .36, .24, m))
        ax = (mx, my, sd * (ms - .20))
        A(tube("axle", [ax, (mx, my, sd * ms)], .04, m["steel"], 10))
        A(tube("arm", [(6.50, -.06, sd * (BODY.half(6.50, -.06) - .06)), (6.62, -.33, sd * 1.05), ax], .065, m["olive"], 10, [.075, .065, .05]))
        A(tube("drag", [(7.05, -.10, sd * (BODY.half(7.05, -.10) - .10)), (6.67, -.41, sd * 1.15)], .04, m["olive"], 9))
        mid = (6.62, .03, sd * 1.04)
        A(tube("shock", [(6.52, .40, sd * (BODY.half(6.52, .40) - .08)), mid], .058, m["olive"], 12), tube("rod", [mid, (6.70, -.40, sd * 1.22)], .034, m["chrome"], 10))
        # the bay: a dark opening ahead of the bulged door the wheel ends up behind
        b.add("body", box("mwell", (6.62, .16, sd * (BODY.half(6.62, .16) - .002)), (.36, .62, .012), m["black"]))
        c = (7.42, .02)
        b.add("body", S.uv_sphere("mbulge", D(c[0], c[1], sd * (BODY.half(*c) - .06)), 1.0, 20, 10, m["olive"], (.12, .40, .34)))


def gear_nodes(b):
    """Pivots and the clip Gear_Up."""
    root = b.root
    nx, ny, _ = H.NOSE_W
    p = D(*NP, 0)
    fr = S.axis_empty("Mi35_GearAxis_N", p, Vector((1, 0, 0)), root, .2)
    _turning(b, "N", fr, p, D(nx, ny, 0) - p, D(3.17, -.36, 0) - p)
    for sd, nm in ((1, "R"), (-1, "L")):
        p = D(MROOT[0], MROOT[1], sd * MROOT[2])
        v0 = D(H.MAIN_W[0], H.MAIN_W[1], sd * H.MAIN_W[2]) - p
        v1 = D(MROOT[0] + MUP[0], MROOT[1] + MUP[1], sd * (MROOT[2] + MUP[2])) - p
        fr = S.axis_empty("Mi35_GearAxis_" + nm, p, v0.cross(v1), root, .2)
        _turning(b, nm, fr, p, v0, v1)


def _turning(b, nm, fr, p, v0, v1):
    pv = S.empty("Mi35_Gear_" + nm, p, fr, .2)
    pv.matrix_parent_inverse.identity()
    pv.location, pv.rotation_euler = (0, 0, 0), (0, 0, 0)
    bpy.context.view_layer.update()
    ax = fr.matrix_world.to_3x3() @ Vector((0, 0, 1))
    q0, q1 = v0 - ax * v0.dot(ax), v1 - ax * v1.dot(ax)
    a = math.atan2(ax.dot(q0.cross(q1)), q0.dot(q1))
    K.join(b, "Mi35_GearLeg_" + nm, ("gear_" + nm,), pv)
    S.clip(pv, "Gear_Up", [(1, 0.0), (61, a)], index=2, interp='BEZIER')


def rotors(b):
    mi17_hull.build_rotors(b, hub=H.HUB, R_=8.65, chord=(.15, .43), tail_at=D(16.30, 3.22, -.70), tail="tailrotor")


def panels(a):
    """The Mi-35M's panels with rows of dials where it has its screens."""
    _panels(a)
    y = 1440
    p = P.Panel(a, "pPil", .80, .37, 4, y, 760)
    a.dials["pPil"] = []
    for u, v, r, kw in ((.40, .29, .046, {"kind": "att"}), (.28, .29, .040, {"needle": 300, "arc": (-150, 150)}), (.52, .29, .040, {"needle": 20, "needles": 2}), (.40, .175, .046, {"needle": 90}), (.52, .175, .040, {"needle": 200}), (.28, .175, .040, {"needle": 40, "needles": 2}),
                        (.17, .29, .034, {"needle": 120}), (.17, .20, .034, {"needle": 70}), (.17, .11, .034, {"needle": 30}), (.63, .29, .034, {"needle": 140}), (.63, .20, .034, {"needle": 250}), (.63, .11, .034, {"needle": 210})):
        p.dial(u, v, r, **kw)
    for i in range(3):
        p.dial(.07, .29 - i * .09, .030, needle=i * 60 + 20, big=8)
        p.dial(.73, .29 - i * .09, .030, needle=i * 80 + 50, big=8)
    p.lamps(.40, .07, .26, .06, 7, 3)
    p.switches(.04, .24, .035, 7, lab=False)
    p.switches(.56, .76, .035, 7, lab=False)
    p.rim()
    p.finish()


H.wings, H.sensors, H.build_weapons, H.build_gear, H.build_rotors = wings, sensors, weapons, gear, rotors
I.SCREENS = False
_panels, T.panels = T.panels, panels
M.NUMBER = "16"
M.EXTRA.append(gear_nodes)
GREEN, SAND, BLUE = (58, 70, 46), (118, 112, 78), (112, 138, 152)
T.CAMO = (GREEN, SAND, BLUE, 27, 1.9, .5)
T.BELLY = lambda x, y: y - (.02 + .27 * (x.clip(8.0, 15.0) - 8.0))          # noqa: E731
T.STAR = (10.35, 1.52, .27)

def mats():
    m = _mats()
    m["pod"] = S.material("M35_PodGrey", (.17, .19, .17), .55, .2)
    m["pod_d"] = S.material("M35_PodFaceGrey", (.10, .11, .10), .6, .2)
    m["glass"] = S.glass_material("Mi35_Glass", (.13, .17, .17), .30)
    return m


_mats, M.mats = M.mats, mats

VIEWS = dict(M.VIEWS)
VIEWS.update({
    "chin": lambda b: ((-2.4, 7.4, .9), (0, 4.9, .75), 50, 1, ()), "chin_r": lambda b: ((2.4, 7.4, .7), (0, 4.9, .75), 50, 1, ()), "wingf": lambda b: ((-6.5, 5.0, 1.4), (-2.0, -.6, 1.2), 50, 1, ()), "wingb": lambda b: ((-6.5, -5.4, 2.4), (-2.0, -1.0, 1.2), 50, 1, ()),
    "up_f": lambda b: ((-6, 9, .4), (0, 1, 1.6), 42, 61, ()), "up_b": lambda b: ((-5, -4, .2), (0, 0, 1.1), 40, 61, ()), "up_m": lambda b: ((-5, 5, .2), (0, 0, 1.1), 35, 25, ()), "head": lambda b: ((0, 14, 1.9), (0, 0, 1.9), 60, 1, ()), "tails": lambda b: ((-7, -5, 3.6), (-.3, -9.4, 3.2), 45, 1, ()),
})
previews = M.previews
build = M.build


def export(b, path):
    """Same parts under the Mi-24V's names."""
    for coll in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for o in coll:
            o.name = o.name.replace("Mi35_Ataka", "Mi24V_Shturm").replace("Mi35", "Mi24V").replace("M35_", "M24V_").replace("mi35", "mi24v")
    K.write_dials = lambda *a, **k: None          # nobody sits in it: no live dials
    M.export(b, path)
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))      # noqa: E731
    print("PODS", [g(p) for p in b.pods], "SHTURM", [g(c) for c, _ in b.ataka], "WINGTIP", g(D(6.8, .5, 3.3)))

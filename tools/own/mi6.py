"""Mi-6A (game id mi6), the Soviet heavy lifter, our own model: mi6_hull.py outside, mi6_in.py inside, mi6_paint.py
the paint. python tools/own/build.py mi6 --export models/mi6.glb"""
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mi6_hull as H
import mi6_in as I
import mi6_paint as T
import mil_lib as K

DRAW = "/mnt/project-files/transports/ref/draw/Krilya-164.jpg"
OPEN_DEG = 98.0                               # how far the clamshells swing


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("MI6_" + n, c, r, mt, **k)
    od = (.082, .112, .052)
    m = {
        "olive": f("Olive", od, .75), "frame": f("Frame", (.050, .062, .036), .7), "edge": f("Edge", (.20, .23, .17), .7), "ramp": f("Ramp", (.22, .25, .19), .75), "lip": f("Lip", (.34, .35, .33), .45, .5), "hub": f("Hub", (.10, .105, .10), .5, .3),
        "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.010, .010, .010), .9), "duct": f("Duct", (.045, .045, .042), .7, .3), "pipe": f("Pipe", (.17, .13, .10), .5, .7),
        "steel": f("Steel", (.24, .24, .24), .4, .7), "steel_d": f("SteelDark", (.065, .067, .064), .55, .4), "chrome": f("Chrome", (.6, .6, .6), .2, .9), "exhaust": f("Exhaust", (.045, .036, .030), .75, .4),
        "tyre": f("Tyre", (.022, .022, .022), .9), "cabin": f("Cabin", (.27, .31, .23), .8), "lamp": f("Lamp", (.55, .55, .5), .15, .5), "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25),
        "blade": f("Blade", (.040, .043, .042), .65), "tip_r": f("TipRed", (.42, .035, .025), .6), "glass": S.glass_material("MI6_Glass", (.07, .09, .09), .34),
    }
    m.update({k: v for k, v in P.mats(soviet=True).items() if k not in m})
    m.update({"pdark": f("PitDark", (.014, .015, .016), .65), "hood": f("Hood", (.022, .023, .025), .9), "pgrey": f("PitGrey", (.16, .18, .16), .7), "pmetal": f("PitMetal", (.34, .35, .35), .45, .6), "pit": m["interior"],
              "red": f("SeatCanvas", (.13, .115, .070), .9), "prim": f("Primer", (.30, .34, .22), .75)})
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_wings, H.build_tanks, H.build_tail, H.build_gear, H.build_small, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "clamL", "clamR"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("MI6_Hull", "MI6_Clam")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    skin = lambda x, y, s: (x, y, s * (H.POD.half(x, y) + .006))          # noqa: E731
    for sd, nm in ((1, "R"), (-1, "L")):
        for k, ((x0, x1), (y0, y1)) in T.MARKS.items():
            b.add("body", H.o.strip(b, k + nm, skin, x0, x1, y0, y1, sd, 3, 4))
    root = b.root = S.empty("MI6", (0, 0, 0), size=1.0)
    if inside:
        H.o.lining(b, ("body", "clamL", "clamR"), H.CORE, H.BULK, H.SILL[0], 1.18)
        I.cockpit(b)
        I.cabin(b)
        I.ramp(b)
        I.crew(b, root)
    assemble(b)
    return b


def _pivot(name, at, axis, parent, size=.2):
    """An axis empty and, inside it, the empty that turns about it."""
    fr = S.axis_empty(name + "_Axis", at, axis, parent, size)
    pv = S.empty(name, at, fr, size)
    pv.matrix_parent_inverse.identity()
    pv.location, pv.rotation_euler = (0, 0, 0), (0, 0, 0)
    bpy.context.view_layer.update()
    return pv


def assemble(b):
    root, F, D = b.root, H.F, H.D
    K.join(b, "MI6_Body", ("body", "top"), root)
    K.join(b, "MI6_Glass", ("glass",), root)
    K.join(b, "MI6_Cockpit", ("pit",), root)
    K.join(b, "MI6_Cabin", ("cabin",), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    spin = _pivot("MI6_Rotor_Spin", H.HUB, H.MAST, root, .8)
    K.join(b, "MI6_Rotor_Blades", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)          # clockwise from above
    ts = _pivot("MI6_TailRotor_Spin", H.THUB, H.TAX, root, .4)
    K.join(b, "MI6_TailRotor_Blades", ("tail",), ts)
    S.clip(ts, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    # the clamshells swing out and up about their slanting edge, then the ramp tips down
    for sd, nm in ((-1, "L"), (1, "R")):
        lo, hi = (D(x, y, sd * H.POD.half(x, y)) for x, y in (H.HINGE_LO, H.HINGE_HI))
        ax = hi - lo
        inward = D(18.0, 1.2, 0) - lo
        out = ax.cross(inward)          # where a positive turn takes the door's middle
        sg = 1 if out.x * sd > 0 else -1
        cl = _pivot("MI6_Clamshell_" + nm, lo, ax, root, .3)
        K.join(b, "MI6_ClamshellDoor_" + nm, ("clam" + nm,), cl)
        S.clip(cl, "Ramp_Open", [(1, 0.0), (38, sg * math.radians(OPEN_DEG)), (61, sg * math.radians(OPEN_DEG))], index=2, interp='BEZIER')
    dn = -1 if (F.dir(1, 0).cross(F.dir(0, -1))).x < 0 else 1
    rp = _pivot("MI6_Ramp", D(*H.SILL), Vector((1, 0, 0)), root, .4)
    K.join(b, "MI6_RampDeck", ("ramp",), rp)
    S.clip(rp, "Ramp_Open", [(1, 0.0), (32, 0.0), (61, dn * math.radians(H.RAMP_DEG))], index=2, interp='BEZIER')
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "MI6_Paint")


_G = ("MI6_Glass",)
VIEWS = {
    "f34": lambda b: ((15, 19, 5), (0, -2, 2.8), 40, 1, ()), "fl": lambda b: ((-13, 18, 2.6), (0, -2, 3), 40, 1, ()), "r34": lambda b: ((-15, -30, 7), (0, -7, 3.2), 40, 1, ()), "port": lambda b: ((-40, -5, 4), (0, -5, 4), 38, 1, ()), "star": lambda b: ((40, -5, 4), (0, -5, 4), 38, 1, ()),
    "front": lambda b: ((0, 27, 3), (0, 0, 3.4), 50, 1, ()), "nose": lambda b: ((-4.4, 14.5, 2.4), (0, 9.2, 2.3), 45, 1, ()), "noser": lambda b: ((3.2, 15, 2.0), (0, 9.4, 2.3), 45, 1, ()), "roof": lambda b: ((-6.5, 11.5, 7.0), (0, 4, 4.3), 45, 1, ()),
    "int": lambda b: ((-2.6, 10.6, 5.0), (0, 7.2, 4.4), 60, 1, ()), "eng": lambda b: ((-6.5, 3.2, 5.6), (-.8, 1.6, 4.7), 50, 1, ()), "engr": lambda b: ((6.5, -3.5, 6.2), (.5, .5, 4.7), 45, 1, ()), "hub": lambda b: ((4, 5, 8.2), (0, 0, 6.6), 50, 1, ()), "top": lambda b: ((0, -5, 34), (0, -5, 3), 38, 1, ()), "belly": lambda b: ((7, 9, -5), (0, -2, 1.6), 40, 1, ()),
    "gear": lambda b: ((8, 2.5, 1.4), (2.4, -1.6, 1.8), 45, 1, ()), "gearr": lambda b: ((-7, -6.5, 1.6), (-2.2, -1.6, 1.9), 45, 1, ()), "gearf": lambda b: ((-3.4, 11.4, .9), (0, 7.9, .8), 45, 1, ()), "tail": lambda b: ((10, -27, 6.5), (0, -19.5, 5.4), 42, 1, ()), "taill": lambda b: ((-10, -26, 6.5), (0, -19.5, 5.4), 42, 1, ()),
    "rear": lambda b: ((5.5, -17, 2.4), (0, -6, 2.3), 42, 1, ()), "open": lambda b: ((6, -17.5, 3.0), (0, -5.5, 2.0), 40, 61, ()), "openl": lambda b: ((-7.5, -13, 2.4), (0, -6, 2.0), 40, 61, ()), "mid": lambda b: ((6, -17.5, 3.0), (0, -5.5, 2.0), 40, 22, ()), "openb": lambda b: ((0, -15, 2.2), (0, 0, 1.9), 28, 61, ()),
    "hold": lambda b: (H.D(14.8, 2.4, 0), H.D(4, 1.8, 0), 17, 61, ()), "holda": lambda b: (H.D(4.4, 2.4, 0), H.D(15, 1.7, 0), 17, 61, ()), "eye": lambda b: (P.eye_of(b.pans["L"]), P.eye_of(b.pans["L"]) + Vector((.1, 1, -.35)), 15, 1, ("MI6_Glass", "MI6_Pilot_L")), "crew": lambda b: (H.D(-.9, 3.1, -1.5), H.D(1.9, 2.4, 0), 40, 1, _G),
}


def previews(b, out, views):
    for v in views:
        if v in ("side", "plan"):
            box_, org = {"side": ((20, 20, 1830, 560), (66, 532)), "plan": ((20, 560, 1830, 1390), (66, 980))}[v]
            K.overlay(H.F, DRAW, os.path.join(out, "o_%s.png" % v), box_, org, 50, v)
            continue
        e, t, l, fr = VIEWS[v](b)[:4]
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


def export(b, path):
    S.export(path, b.root)
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("HUBS", g(H.HUB), g(H.THUB), "EYE", g(P.eye_of(b.pans["L"])), "FLOOR", g(D(4.0, H.FLOOR)), g(D(9.5, H.FLOOR)), g(D(15.0, H.FLOOR)), "HINGE", g(D(*H.SILL)), "RAMP END", g(D(H.SILL[0] + H.RAMP_L, 0)))
    print("WHEELS", g(D(H.NOSE_WH[0], H.GY, H.NOSE_WH[2])), g(D(H.MAIN_WH[0], H.GY, H.MAIN_WH[2])))
    K.stats(b.root)

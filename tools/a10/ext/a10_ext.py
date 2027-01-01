"""A-10A Thunderbolt II, the outside: python tools/a10/ext/build.py [--quick sheet.png view ...] [--export models/a10/a10.glb]
a10_hull.py is the airframe, a10_stores.py the weapons, a10_paint.py the paint."""
import json
import math
import os

import bpy
from mathutils import Matrix, Vector

import a10_hull as H
import a10_paint as T
import a10_stores as W
import heli_lib as S
import mil_lib as K


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("A10_" + n, c, r, mt, **k)
    m = {
        "olive": f("Olive", (.054, .066, .036), .72), "frame": f("Frame", (.035, .04, .038), .7), "rubber": f("Rubber", (.016, .016, .016), .8), "black": f("Black", (.008, .008, .008), .9),
        "duct": f("Duct", (.10, .10, .10), .6, .3), "ductw": f("DuctW", (.42, .43, .42), .5), "metal": f("Metal", (.30, .30, .30), .4, .8), "steel": f("Steel", (.26, .26, .26), .4, .7), "steel_d": f("SteelDark", (.07, .072, .07), .5, .5),
        "chrome": f("Chrome", (.6, .6, .6), .2, .9), "exhaust": f("Exhaust", (.115, .09, .07), .55, .6), "soot": f("Soot", (.018, .016, .014), .9), "tyre": f("Tyre", (.020, .020, .020), .9), "rim": f("Rim", (.62, .62, .59), .5),
        "gear": f("Gear", (.66, .66, .63), .5), "well": f("Well", (.17, .18, .16), .85), "white": f("White", (.70, .70, .67), .6), "white_g": f("LightGrey", (.36, .38, .39), .55),
        "gunblack": f("GunBlack", (.014, .014, .0155), .42, .35), "gunmetal": f("GunMetal", (.040, .041, .043), .38, .8), "blade": f("FanBlade", (.13, .135, .14), .35, .7), "spinner": f("Spinner", (.030, .030, .032), .45),
        "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25), "lamp": f("Lamp", (.62, .62, .56), .15, .4), "formation": f("Formation", (.42, .44, .30), .5),
        "lens": f("Lens", (.012, .016, .03), .12, .3), "pod_c": f("PodC", (.060, .070, .040), .6), "pod_d": f("PodD", (.050, .058, .034), .7), "radome": f("Radome", (.30, .28, .20), .6),
        "bomb": f("Bomb", (.060, .070, .036), .7), "missile": f("Missile", (.075, .080, .050), .6), "seeker": f("Seeker", (.07, .055, .03), .1, .3), "yellow": f("Yellow", (.62, .40, .03), .6), "brown_b": f("Brown", (.13, .06, .025), .6),
        "pit": f("Pit", (.075, .085, .09), .75), "pdark": f("PitDark", (.022, .026, .029), .65), "pgrey": f("PitGrey", (.13, .15, .16), .7), "coam": f("Coaming", (.013, .013, .013), .9), "dial": f("Dial", (.03, .03, .032), .3),
        "seat": f("Seat", (.05, .055, .055), .7), "webbing": f("Webbing", (.10, .11, .06), .9), "suit": f("Suit", (.075, .085, .045), .9), "vest": f("Vest", (.055, .06, .035), .9), "glove": f("Glove", (.10, .11, .07), .8),
        "helmet": f("Helmet", (.42, .43, .42), .4), "visor": f("Visor", (.012, .012, .014), .08, .3),
        "glass": S.glass_material("A10_Glass", (0.10, 0.13, 0.13), 0.22), "hudglass": S.glass_material("A10_GlassHud", (0.20, 0.35, 0.22), 0.25),
    }
    m["skin"] = S.material(K.SKIN, (.054, .066, .036), .75)
    return m


def build():
    S.reset()
    b = K.Build(mats())
    bpy.context.view_layer.update()
    H.build_wings(b)
    H.build_hull(b)
    H.build_canopy(b)
    H.build_engines(b)
    H.build_gear(b)
    H.build_small(b)
    H.build_pit(b)
    W.build(b)
    bpy.context.view_layer.update()
    # what stands ahead of the cut frame goes with the front
    for o in list(b.nodes["hull"]):
        c = sum((o.matrix_world @ v.co for v in o.data.vertices), Vector()) / len(o.data.vertices) if o.data.vertices else Vector()
        if not o.name.startswith("A10_Hull") and H.X0 - c.y < H.CUT:
            b.nodes["hull"].remove(o)
            b.nodes["front"].append(o)
    for o in b.nodes["hull"] + b.nodes["front"]:
        if o.name.startswith("A10_Hull"):
            K.loft_normals(o, H.F, H.BODY)
    a = b.atlas = K.Atlas()
    a.raise_skin()
    T.layout(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    T.decals(a, b)
    root = b.root = S.empty("A10", (0, 0, 0), size=1.0)
    assemble(b)
    return b


STATIC = ("hull", "wing", "fin", "nac", "pod_L", "pod_R", "pylons", "decal")


def assemble(b):
    """One node for everything fixed, one for each thing that moves, each on its own hinge."""
    root = b.root
    J = K.join
    J(b, "A10_Body", STATIC, root)
    J(b, "A10_Front", ("front", "frontdecal"), root)
    J(b, "A10_Windscreen", ("wind",), root)
    J(b, "A10_Glass", ("windglass",), root)
    J(b, "A10_Pit", ("pit", "seat"), root)
    J(b, "A10_Pilot", ("pilot",), root)

    def hinged(name, p, q, *keys):
        e = H.hinge_frame(name, p, q, root)
        for i, k in enumerate(keys):
            J(b, name + ("_Mesh" if i == 0 else "_Mesh%d" % i), (k,), e)
        return e
    hx = Vector((1, 0, 0))
    c = H.D(*H.HINGE, 0)
    hinged("A10_Canopy", c, c + hx, "canopy", "canopyglass")
    for k, v in b.hinges.items():
        if k.startswith("gear_"):
            n = k[-1]
            e = hinged("A10_Gear_" + n, v[0], v[1], "leg_" + n)
            w = J(b, "A10_Wheel_" + n, ("wheel_" + n,), e)
            assert w
        elif k == "noseg_door":
            hinged("A10_NoseDoor", v[0], v[1], k)
        else:
            hinged("A10_" + k.replace("ail_", "Aileron_").replace("flap", "Flap").replace("rud_", "Rudder_").replace("ele_", "Elevator_"), v[0], v[1], k)
    p = H.D(H.RCPT[0], H.BODY.sec(H.RCPT[0])[2] - .01)
    hinged("A10_ReceiverDoor", p, p + hx, "aar")
    p = H.D(3.8, 1.62, -.60)
    hinged("A10_Ladder", p, p + hx, "ladder")
    for nm in "LR":
        c, ax = b.eng_c[nm]
        e = S.axis_empty("A10_Fan_" + nm, c + ax * .58, ax, root, .3)
        J(b, "A10_FanMesh_" + nm, ("fan_" + nm,), e)
    e = S.axis_empty("A10_Gun", b.gun_c + Vector((0, -.25, 0)), H.F.dir(-1, 0), root, .3)
    J(b, "A10_GunMesh", ("gun",), e)
    for n, c in b.stores.items():
        e = S.empty("A10_Store_%d" % n, c, root, .2)
        J(b, "A10_StoreMesh_%d" % n, ("store_%d" % n,), e)
    b.mat = K.finish_paint(b.atlas, root, "A10_Paint")


SHEETS = {
    "side": ("/tmp/ref/bp/a10-3v.png", (505, 430, 1200, 650), (515, 638), 41.8, "side"),
    "front": ("/tmp/ref/bp/a10_2.png", (30, 60, 2980, 900), (1507, 872), 163.8, "front"),
}
NOPIT = ("BeautyCam",)
VIEWS = {
    "f34": lambda b: ((-10, 17, 3.6), (0, .5, 1.9), 42), "f34r": lambda b: ((10, 17, 2.2), (0, .5, 1.9), 42), "r34": lambda b: ((-12, -17, 6), (0, -1.5, 2.0), 42), "r34r": lambda b: ((13, -16, 3), (0, -1.5, 2.0), 42),
    "nose": lambda b: ((-3.8, 11.6, 2.6), (0, 6.6, 2.3), 45), "noser": lambda b: ((3.8, 11.2, 1.2), (0, 6.6, 1.9), 45), "front": lambda b: ((0, 24, 2.2), (0, 0, 2.2), 50), "tipr": lambda b: ((-12.2, -4.6, 3.1), (-7.9, -.9, 2.4), 45), "tips": lambda b: ((13.0, .6, 2.3), (8.6, -.4, 2.4), 45), "wingp": lambda b: ((9.0, 15.5, 1.7), (3.2, 0, 2.35), 32), "gunp": lambda b: ((2.05, 9.75, 1.78), (.12, 7.45, 1.93), 60), "headon": lambda b: ((-.55, 13.6, 1.75), (0, 7.8, 1.75), 85), "gun": lambda b: ((-1.4, 9.4, 1.8), (0, 7.8, 1.7), 50),
    "canopy": lambda b: ((-2.6, 7.4, 4.6), (0, 4.8, 3.2), 50), "canopy2": lambda b: ((-3.4, 4.2, 3.9), (0, 4.6, 3.1), 45), "top": lambda b: ((-6, 6, 13), (0, 0, 2), 40), "under": lambda b: ((-5, 9, .4), (0, 1, 1.9), 26), "belly": lambda b: ((3, -6, .3), (0, 1, 1.9), 24),
    "eng": lambda b: ((-4.0, 2.6, 3.6), (-1.3, -2.8, 3.0), 45), "engb": lambda b: ((-4.6, -9.5, 3.9), (-1.0, -4.0, 2.9), 50), "engf": lambda b: ((-1.45, 1.2, 3.15), (-1.45, -2, 3.08), 40), "exh": lambda b: ((-2.4, -7.6, 3.2), (-1.45, -5, 2.92), 60),
    "gear": lambda b: ((-6.2, 2.6, 1.2), (-2.6, -.4, 1.0), 45), "gearin": lambda b: ((-.6, 1.6, .9), (-2.6, -.6, 1.0), 40), "ng": lambda b: ((2.4, 7.4, 1.1), (.3, 4.8, .9), 45), "ngp": lambda b: ((-2.6, 7.0, 1.1), (.2, 4.8, .9), 45), "well": lambda b: ((-3.9, 1.6, .3), (-2.7, .4, 1.4), 35),
    "stl": lambda b: ((-9.5, 5, 1.2), (-4.2, .2, 1.5), 45), "str": lambda b: ((9.5, 5, 1.2), (4.2, .2, 1.5), 45), "sti": lambda b: ((-3.6, 5.0, .8), (-.9, .2, 1.3), 40), "tail": lambda b: ((-6.5, -11.5, 4.4), (0, -6.6, 2.8), 45), "wing": lambda b: ((-10.5, -4.5, 4.6), (-5.4, -.6, 2.2), 45), "tip": lambda b: ((-11, 3.4, 2.4), (-8.4, -.3, 2.4), 45),
    "aar": lambda b: ((0, 9.4, 3.8), (0, 7.1, 2.5), 60), "lad": lambda b: ((-4, 5.2, 1.6), (-.7, 4.3, 1.3), 50),
}


def previews(b, out, views):
    for v in views:
        if v in SHEETS:
            K.overlay(H.F, SHEETS[v][0], os.path.join(out, "o_%s.png" % v), *SHEETS[v][1:])
        else:
            K.beauty(os.path.join(out, v + ".png"), *VIEWS[v](b)[:3], samples=16)


def export(b, path):
    S.export(path, b.root)
    K.stats(b.root)

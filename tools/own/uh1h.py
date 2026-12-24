"""UH-1H Iroquois (game id uh1b), our own model: uh1h_hull.py outside, uh1h_in.py inside, uh1h_paint.py the
paint. python tools/own/build.py uh1h --export models/uh1h.glb"""
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mil_lib as K
import uh1h_hull as H
import uh1h_in as I
import uh1h_paint as T

GA = "/mnt/project-files/uh1own/ref/draw/Bell_UH-1H_Iroquois_3-view_line_drawing.png"


def mats(pre="UH1_"):
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material(pre + n, c, r, mt, **k)
    od = (.061, .061, .034)
    m = {
        "olive": f("Olive", od, .75), "frame": f("Frame", (.048, .048, .028), .7), "edge": f("Edge", (.034, .034, .022), .85), "mesh": f("Mesh", (.022, .022, .020), .85), "hub": f("Hub", (.030, .030, .028), .5, .3),
        "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.010, .010, .010), .9), "pipe": f("Pipe", (.30, .24, .18), .4, .8),
        "steel": f("Steel", (.22, .22, .21), .4, .7), "steel_d": f("SteelDark", (.052, .052, .046), .55, .4), "gunm": f("GunMetal", (.030, .031, .033), .42, .5), "chrome": f("Chrome", (.6, .6, .6), .2, .9),
        "exhaust": f("Exhaust", (.075, .060, .048), .65, .5), "radome": f("Radome", (.045, .045, .036), .6), "round": f("Round", (.20, .21, .13), .55),
        "cabin": f("Cabin", (.17, .18, .16), .8), "lens": f("Lens", (.012, .016, .03), .12, .3), "lamp": f("Lamp", (.55, .55, .5), .15, .5), "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25),
        "blade": f("Blade", (.026, .026, .024), .65), "glass": S.glass_material(pre + "Glass", (.07, .09, .08), .26), "gglass": S.glass_material(pre + "GlassGreen", (.03, .16, .07), .50),
    }
    m.update({k: v for k, v in P.mats(soviet=False).items() if k not in m})
    m.update({"pit": f("Pit", (.020, .020, .021), .7), "pdark": f("PitDark", (.014, .015, .016), .65), "hood": f("Hood", (.020, .020, .021), .9), "pgrey": f("PitGrey", (.17, .18, .175), .7), "pmetal": f("PitMetal", (.34, .35, .35), .45, .6),
              "pred": f("PitRed", (.42, .03, .02), .5), "cloth": f("Cloth", (.095, .098, .055), .92), "white": f("White", (.7, .7, .68), .7), "red": f("Red", (.40, .022, .018), .8), "pyel": f("Yellow", (.50, .34, .03), .6),
              "strap": f("Strap", (.080, .083, .050), .8), "armour": f("Armour", (.024, .025, .025), .65), "quiltc": f("QuiltEdge", (.115, .118, .105), .85), "canvas": f("Canvas", (.115, .112, .062), .95), "seatpad": f("SeatPad", (.12, .15, .085), .95), "pbrk": f("Breaker", (.16, .15, .12), .6)})
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_gear, H.build_small, H.build_pods, H.build_guns, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "door_L", "door_R", "pdoor_L", "pdoor_R"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("UH1_Hull", "UH1_Door")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("UH1H", (0, 0, 0), size=1.0)
    if inside:
        I.build(b, root)
    assemble(b)
    return b


def decals(b):
    for sd, nm in ((1, "R"), (-1, "L")):
        _, (x0, x1), (y0, y1) = T.MARKS["army"]

        def at(x, y, s):
            t = (x - x0) / (x1 - x0)
            y = T.army_y(x) + y * (1 - .12 * t)
            return x, y, s * (H.POD.half(x, y) + .004)
        b.add("body", H.o.strip(b, "army" + nm, at, x0, x1, y0, y1, sd, 6))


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
    K.join(b, "UH1H_Body", ("body", "top"), root)
    K.join(b, "UH1H_Glass", ("glass", "gglass"), root)
    K.join(b, "UH1H_Cockpit", ("pit",), root)
    K.join(b, "UH1H_PitPanel", ("panel",), root)
    K.join(b, "UH1H_Cabin", ("cabin",), root)
    K.join(b, "UH1H_Sight", ("sight",), root)
    K.join(b, "UH1H_Sight_Glass", ("sight_glass",), root)          # the game draws the reticle on it
    for nm in "RL":
        H.o.m134_nodes(b, "UH1H", nm, b.gun_axis[nm], b.gun_muzzle[nm], root, root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    spin = _pivot("UH1H_Rotor_Spin", H.HUB, H.MAST, root, .8)
    K.join(b, "UH1H_Rotor_Blades", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    tail = _pivot("UH1H_TailRotor_Spin", H.TR_HUB, Vector((-1, 0, 0)), root, .3)
    K.join(b, "UH1H_TailRotor_Blades", ("tailrotor",), tail)
    S.clip(tail, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    for sd, nm in ((-1, "L"), (1, "R")):
        # cabin door: out a hand's breadth to pass the widest part of the hull, then straight aft on its rails.
        # It stays parallel to the aircraft all the way; the hull tapers away behind it
        h = H.POD.half(2.545, 1.40)
        slide = S.empty("UH1H_DoorSlide_" + nm, D(2.545, 1.40, sd * h), root, .2)
        K.join(b, "UH1H_CabinDoor_" + nm, ("door_" + nm, "door_%s_glass" % nm), slide)
        S.clip(slide, "CabinDoor_%s_Open" % nm, [(f, tuple(D(x, y, sd * (h + e)))) for f, x, y, e in ((1, 2.545, 1.40, 0), (8, 2.545, 1.40, .075), (34, 3.55, 1.366, .070), (61, *DOOR_END, -.02))], path="location", interp='BEZIER')
        a, q = D(*H.on(.900, 1.02, sd, .006)), D(*H.on(.915, 1.32, sd, .006))
        pd = _pivot("UH1H_PilotDoorHinge_" + nm, a, (q - a).normalized(), root)
        K.join(b, "UH1H_PilotDoor_" + nm, ("pdoor_" + nm, "pdoor_%s_glass" % nm), pd)
        S.clip(pd, "PilotDoor_%s_Open" % nm, [(1, 0.0), (61, math.radians(68) * sd)], index=2, interp='BEZIER')
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "UH1H_Paint")


DOOR_END = (4.475, 1.335)


def _eye(b, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans["R"]) + Vector(off)
    return e, e + Vector(to), lens


_O = ("UH1H_Glass",)
_G = ("UH1H_Glass", "UH1H_Pilot_R")
VIEWS = {
    "f34": lambda b: ((6.5, 9, 3.4), (0, -.9, 1.7), 40, 1, ()), "r34": lambda b: ((-7, -13, 3.6), (0, -2.6, 1.8), 40, 1, ()), "port": lambda b: ((-18, -2, 2), (0, -2, 2), 45, 1, ()), "nose": lambda b: ((-2.6, 6.6, 1.9), (0, 2.6, 1.4), 45, 1, ()), "front": lambda b: ((0, 9, 1.5), (0, 2.6, 1.6), 60, 1, ()),
    "nose_r": lambda b: ((3.4, 5.6, 1.6), (.3, 2.2, 1.4), 45, 1, ()), "eng": lambda b: ((-3.2, -3.6, 3.4), (0, -1.0, 2.35), 50, 1, ()), "pipe": lambda b: ((1.0, -4.2, 2.9), (0, -2.2, 2.25), 55, 1, ()), "hub": lambda b: ((2.6, 2.0, 4.3), (0, 0, 3.5), 55, 1, ()), "hubs": lambda b: ((3.4, .3, 3.5), (0, 0, 3.4), 60, 1, ()), "hubl": lambda b: ((-1.6, 1.7, 3.0), (0, 0, 3.1), 50, 1, ()),
    "tail": lambda b: ((-3.6, -11.5, 2.9), (0, -7.6, 2.4), 50, 1, ()), "tailr": lambda b: ((3.6, -10.5, 2.9), (0, -7.6, 2.4), 50, 1, ()), "trot": lambda b: ((-1.6, -8.0, 3.7), (-.2, -8.6, 3.2), 50, 1, ()), "elev": lambda b: ((3, -8.2, 2.7), (.3, -5.7, 1.6), 50, 1, ()),
    "gear": lambda b: ((-4.2, 3.4, .8), (-.9, .6, .5), 45, 1, ()), "gun": lambda b: ((-3.6, 3.4, 1.5), (-1.7, 1.75, .85), 60, 1, ()), "gunb": lambda b: ((3.9, -.6, 1.6), (1.7, 1.6, .85), 60, 1, ()), "gunf": lambda b: ((2.6, 5.5, 1.0), (1.7, 1.6, .85), 60, 1, ()), "sight": lambda b: (H.D(1.9, 1.95, .15), H.D(1.13, 1.98, .55), 40, 1, _G), "sightf": lambda b: (H.D(.2, 1.9, .9), H.D(1.13, 1.98, .55), 60, 1, _G),
    "pod": lambda b: ((-3.2, 3.6, 1.1), (-1.4, 1.2, .7), 60, 1, ()), "podb": lambda b: ((-3.2, -.8, .9), (-1.4, 1.2, .7), 55, 1, ()), "belly": lambda b: ((-2.6, 4, -2.2), (0, .3, .6), 40, 1, ()), "roof": lambda b: ((2.2, 4.2, 4.2), (0, 1.5, 2.3), 50, 1, ()),
    "doorl": lambda b: ((-5, 1.2, 1.8), (-1, .4, 1.4), 45, 1, ()), "open_l": lambda b: ((-5, 1.4, 1.9), (-1, .2, 1.4), 38, 61, _O), "open_r": lambda b: ((5, 1.4, 1.9), (1, .2, 1.4), 38, 61, _O), "open_b": lambda b: ((3.4, -4.6, 1.9), (1, -.4, 1.4), 45, 61, ()), "mid_r": lambda b: ((5, -1.4, 2.4), (1, 0, 1.4), 38, 24, ()),
    "photo": lambda b: ((-8.0, 7.6, 1.7), (.1, -.9, 1.75), 42, 1, ()),
    "eye": lambda b: _eye(b, (0, 1, -.30)) + (1, _G), "eye_l": lambda b: _eye(b, (-.75, 1, -.38)) + (1, _G), "eye_dn": lambda b: _eye(b, (-.55, .7, -.9)) + (1, _G), "eye_up": lambda b: _eye(b, (-.55, .8, .75)) + (1, _G), "eye_side": lambda b: _eye(b, (1, .35, -.3)) + (1, _G),
    "pit_back": lambda b: (H.D(2.2, 1.95, 0), H.D(.80, 1.30, 0), 18, 1, _O), "pit_rear": lambda b: (H.D(1.0, 1.95, 0), H.D(2.4, 1.2, 0), 17, 1, _O + ("UH1H_Body",)),
    "cab_aft": lambda b: (H.D(1.9, 1.9, 0), H.D(4.0, 1.2, 0), 17, 1, _O), "cab_fwd": lambda b: (H.D(3.4, 1.95, 0), H.D(1.2, 1.3, 0), 17, 1, _O), "well": lambda b: ((-3.4, .8, 1.9), (-.7, -.2, 1.3), 40, 61, _O),
}


def overlay(out, kind):
    box_, org, k = {"side": ((400, 1040, 1720, 1480), (449, 1465), 98.7), "plan": ((400, 60, 1720, 370), (465, 212), 97.0)}[kind]
    K.overlay(H.F, GA, os.path.join(out, "o_%s.png" % kind), box_, org, k, kind)


def previews(b, out, views):
    for v in views:
        if v in ("side", "plan"):
            overlay(out, v)
            continue
        e, t, l, fr = VIEWS[v](b)[:4]
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


def export(b, path):
    S.export(path, b.root)
    K.write_dials(os.path.splitext(os.path.basename(path))[0], b, {"pMain": b.atlas.live})
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("HUB", g(H.HUB), "TAIL", g(H.TR_HUB), "EYE", g(P.eye_of(b.pans["R"])), "FLOOR", g(D(2.4, H.FL(2.4))), g(D(4.0, H.FL(4.0))))
    print("SEATS", [g(D(x, H.FL(x) + up, s)) for (x, d, up), row in zip(I.ROWS, I.ROW_S) for s in row])
    print("SKIDS", [g(D(x, 0, H.SKID_S)) for x in (1.62, *H.CROSS, 4.7)], "POD", g(b.pod_muzzle), "GUN", {k: g(v) for k, v in b.mounts.items()})
    print("BODY", {k: g(D(*v)) for k, v in dict(nose=(0, 1.15), chin=(.6, .73), belly1=(1.8, .55, .6), belly2=(4.6, .49, .6), side1=(1.4, 2.2, .8), side2=(4.4, 2.1, .8), cowl=(5.4, 2.55, .2), tail=(11.4, 1.62), skid=(12.6, 1.55), fin=(12.6, 3.3), elev=(9.5, 1.58, 1.39), door1=(2.53, .775, 1.1), door2=(4.42, .69, 1.1), rail=(3.4, 2.09, 1.1)).items()})
    K.stats(b.root)

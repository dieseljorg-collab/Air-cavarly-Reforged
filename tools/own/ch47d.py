"""CH-47D Chinook (game id ch47), our own model: ch47d_hull.py outside, ch47d_in.py inside, ch47d_paint.py
the paint. python tools/own/build.py ch47d --export models/ch47.glb"""
import math
import os

import bpy
from mathutils import Vector

import ch47d_hull as H
import ch47d_in as I
import ch47d_paint as T
import heli_lib as S
import heli_pit as P
import mil_lib as K

GA = "/mnt/project-files/ch47/ref/ch47d_ga_145x1001.png"


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("C47_" + n, c, r, mt, **k)
    od = (.061, .063, .041)
    m = {
        "olive": f("Olive", od, .78), "frame": f("Frame", (.040, .041, .029), .7), "edge": f("Edge", (.13, .14, .11), .7), "ramp": f("Ramp", (.15, .16, .15), .7), "mesh": f("Mesh", (.022, .022, .020), .85), "hub": f("Hub", (.020, .020, .020), .5),
        "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.010, .010, .010), .9), "duct": f("Duct", (.035, .035, .033), .7, .3), "pipe": f("Pipe", (.33, .30, .25), .35, .8),
        "steel": f("Steel", (.20, .20, .20), .4, .7), "steel_d": f("SteelDark", (.050, .050, .046), .55, .4), "chrome": f("Chrome", (.6, .6, .6), .2, .9),
        "exhaust": f("Exhaust", (.050, .042, .036), .7, .5), "tyre": f("Tyre", (.022, .022, .022), .9), "radome": f("Radome", (.13, .14, .10), .6),
        "cabin": f("Cabin", (.17, .18, .16), .8), "lens": f("Lens", (.012, .016, .03), .12, .3), "lamp": f("Lamp", (.55, .55, .5), .15, .5), "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25),
        "blade": f("Blade", (.022, .022, .022), .65), "glass": S.glass_material("CH47_Glass", (.07, .09, .09), .30),
    }
    m.update({k: v for k, v in P.mats(soviet=False).items() if k not in m})
    m.update({"pit": f("Pit", (.028, .029, .031), .75), "pdark": f("PitDark", (.014, .015, .016), .65), "hood": f("Hood", (.022, .023, .025), .9), "pgrey": f("PitGrey", (.14, .15, .15), .7), "pmetal": f("PitMetal", (.34, .35, .35), .45, .6),
              "pred": f("PitRed", (.42, .03, .02), .5), "fleece": f("Fleece", (.30, .25, .20), .95), "cloth": f("Cloth", (.10, .11, .075), .92), "white": f("White", (.7, .7, .68), .7), "red": f("SeatRed", (.40, .022, .018), .85), "red2": f("SeatWeb", (.46, .075, .05), .85),
              "strap": f("Strap", (.075, .085, .055), .8), "prim": f("Primer", (.20, .22, .13), .7), "hose": f("Hose", (.03, .12, .28), .6), "quiltc": f("QuiltEdge", (.115, .122, .124), .85)})
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_gear, H.build_small, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "door_L", "door_R", "ramp", "cargo"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("CH47_Hull", "CH47_Door", "CH47_Ramp", "CH47_Cargo")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("CH47", (0, 0, 0), size=1.0)
    if inside:
        H.o.lining(b, ("body", "door_L", "door_R"), H.CORE, H.BULK, I.CAB_X1, I.QUILT)
        I.cockpit(b)
        I.cabin(b)
        I.ramp(b)
        I.crew(b, root)
    mounts(b, root)
    assemble(b)
    return b


def decals(b):
    pod = H.PodSkin()
    for sd, nm in ((1, "R"), (-1, "L")):
        _, (x0, x1), (y0, y1) = T.MARKS["army"]
        b.add("body", H.o.strip(b, "army" + nm, lambda x, y, s: (x, y, s * (pod.half(x, y) + .004)), x0, x1, y0, y1, sd, 6))
        _, (x0, x1), (y0, y1) = T.MARKS["serial"]
        b.add("top", H.o.strip(b, "serial" + nm, lambda x, y, s: (x, y, s * (H.o_w(H.PLAN_A, x) + .010)), x0, x1, y0, y1, sd, 5))


def mounts(b, root):
    """Where the game stands its own miniguns and gunners: the port hatch and the starboard door."""
    b.mounts = {}
    for sd, nm in ((-1, "L"), (1, "R")):
        c = H.D(I.GUN_X, H.FLOOR, 0)
        e = S.empty("GunnerMount_" + nm, (sd * 1.22, c.y, c.z + .87), root, .2)
        e.rotation_euler = (0, 0, math.radians(-90 * sd))
        b.mounts[nm] = Vector((sd * 1.22, c.y, c.z + .87))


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
    K.join(b, "CH47_Body", ("body", "top"), root)
    K.join(b, "CH47_Glass", ("glass",), root)
    K.join(b, "CH47_Cockpit", ("pit",), root)
    K.join(b, "CH47_PitPanel", ("panel",), root)
    K.join(b, "CH47_Cabin", ("cabin",), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # front rotor anticlockwise from above, the aft one clockwise and 60 degrees out of step
    for tag, hub, up, sense in (("F", H.HUB_F, H.MAST_F, 1), ("A", H.HUB_A, H.MAST_A, -1)):
        spin = _pivot("CH47_Rotor%s_Spin" % tag, hub, up, root, .8)
        K.join(b, "CH47_Rotor%s_Blades" % tag, ("rotor" + tag,), spin)
        a0 = 0.0 if tag == "F" else math.radians(60)
        S.clip(spin, "Rotor_Spin", [(1, a0), (61, a0 + sense * 2 * math.pi)], index=2)
    # port hatch and the crew door's upper half: in off the frame, then up on their rails under the roof
    for sd, nm, yc, end in ((-1, "L", .372, (1.165, .66)), (1, "R", .480, (1.14, .60))):
        c = D(2.95, yc, sd * H.POD.half(2.95, yc))
        slide = S.empty("CH47_DoorSlide_" + nm, c, root, .2)
        p0 = slide.location.copy()
        mid, top = D(2.95, yc + .02, sd * 1.10), D(2.95, *((end[0], sd * end[1])))
        S.clip(slide, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (16, tuple(mid)), (61, tuple(top))], path="location", interp='BEZIER')
        piv = _pivot("CH47_DoorTilt_" + nm, c, F.dir(1, 0), slide)
        K.join(b, "CH47_CabinDoor_" + nm, ("door_" + nm, "door_%s_glass" % nm), piv)
        S.clip(piv, "CabinDoor_%s_Open" % nm, [(1, 0.0), (16, 0.0), (61, math.radians(70) * sd * b_sign(F))], index=2, interp='BEZIER')
    # ramp on its hinge; the cargo door slides down into it first, the flaps unfold last
    rp = _pivot("CH47_Ramp", D(*H.HINGE), Vector((1, 0, 0)), root, .4)
    K.join(b, "CH47_RampDeck", ("ramp",), rp)
    dn = -1 if (F.dir(1, 0).cross(F.dir(0, -1))).x < 0 else 1
    S.clip(rp, "Ramp_Open", [(1, 0.0), (18, 0.0), (55, dn * math.radians(H.RAMP_DEG)), (61, dn * math.radians(H.RAMP_DEG))], index=2, interp='BEZIER')
    # nested: the outer empty slides it along the belly, the inner one lays it flat, the panel shrinks a touch
    foot = D(*H.R_LOW)
    slide = S.empty("CH47_CargoSlide", foot, rp, .2)
    p0 = slide.location.copy()
    inv = (slide.parent.matrix_world @ slide.matrix_parent_inverse).inverted().to_3x3()
    go = D(CARGO_X, H.belly(CARGO_X) + .075) - foot
    S.clip(slide, "Ramp_Open", [(1, tuple(p0)), (26, tuple(p0 + inv @ go)), (61, tuple(p0 + inv @ go))], path="location", interp='BEZIER')
    tilt = _pivot("CH47_CargoTilt", foot, Vector((1, 0, 0)), slide, .2)
    S.clip(tilt, "Ramp_Open", [(1, 0.0), (20, dn * math.radians(CARGO_DEG)), (61, dn * math.radians(CARGO_DEG))], index=2, interp='BEZIER')
    size = S.empty("CH47_CargoSize", foot, tilt, .2)
    q0 = size.scale.copy()
    S.clip(size, "Ramp_Open", [(1, tuple(q0)), (22, tuple(q0 * .90)), (61, tuple(q0 * .90))], path="scale", interp='BEZIER')
    K.join(b, "CH47_CargoDoorPanel", ("cargo",), size)
    if getattr(b, "hinges", None):
        for k, h in enumerate(b.hinges):
            fl = _pivot("CH47_RampFlap_%d" % k, h, Vector((1, 0, 0)), rp, .1)
            K.join(b, "CH47_RampFlapPanel_%d" % k, ("flap%d" % k,), fl)
            S.clip(fl, "Ramp_Open", [(1, 0.0), (34, 0.0), (61, dn * math.radians(FLAP_DEG))], index=2, interp='BEZIER')
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "CH47_Paint")


FLAP_DEG = 187.6
CARGO_X, CARGO_DEG = 12.80, 19.0


def b_sign(F):
    """Sign, about the aft axis, of the turn that lays a starboard door's head inboard and its foot out."""
    out = F.dir(1, 0).cross(F.dir(0, -1))          # which way the foot goes for a positive turn
    return 1 if out.x > 0 else -1


def _eye(b, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans["R"]) + Vector(off)
    return e, e + Vector(to), lens


_O = ("CH47_Glass",)
_G = ("CH47_Glass", "CH47_Pilot_R")
VIEWS = {
    "f34": lambda b: ((9, 15, 4.5), (0, 1.2, 2.6), 38, 1, ()), "r34": lambda b: ((-9, -17, 5), (0, -2, 2.6), 38, 1, ()), "port": lambda b: ((-24, 0, 2.8), (0, 0, 2.8), 40, 1, ()), "nose": lambda b: ((-3.4, 12, 2.6), (0, 6.4, 2.2), 45, 1, ()), "nose_r": lambda b: ((4.6, 10.5, 2.4), (.4, 5.8, 2.2), 45, 1, ()),
    "rear": lambda b: ((2.5, -14.5, 2.6), (0, -6, 2.6), 40, 1, ()), "eng": lambda b: ((-5, -1.2, 4.6), (-.9, -4.6, 3.6), 45, 1, ()), "hubf": lambda b: ((3, 9, 5.6), (0, 6, 4.3), 50, 1, ()), "huba": lambda b: ((3, -3, 6.9), (0, -6, 5.6), 50, 1, ()), "gear": lambda b: ((-5, 3.5, 1.0), (-1.4, 0, 1.0), 40, 1, ()),
    "hubs": lambda b: ((4.5, 6.2, 4.6), (0, 5.8, 4.1), 55, 1, ()), "hubt": lambda b: ((1.5, 8.2, 5.8), (0, 5.8, 4.0), 50, 1, ()), "hubas": lambda b: ((4.5, -5.8, 6.2), (0, -5.9, 5.5), 55, 1, ()), "gearf": lambda b: ((-3.6, 4.2, .8), (-1.5, 1.9, .5), 50, 1, ()), "geara": lambda b: ((-3.6, -7.2, .7), (-1.5, -4.9, .6), 50, 1, ()), "noseb": lambda b: ((-2.4, 9.8, .6), (0, 6, 1.0), 40, 1, ()), "belly": lambda b: ((-4, 5, -2.5), (0, 0, 1), 35, 1, ()),
    "stbd": lambda b: ((9, 6.5, 2.6), (1, 4, 2), 45, 1, ()), "open_l": lambda b: ((-5, 6.6, 2.6), (-1, 4.4, 2.1), 42, 61, _O), "open_r": lambda b: ((5, 6.6, 2.6), (1, 4.4, 2.1), 42, 61, _O),
    "ropen": lambda b: ((3.2, -14, 2.4), (0, -5, 1.7), 40, 61, ()), "ropen2": lambda b: ((0, -11.5, 2.2), (0, 0, 1.9), 26, 61, ()), "rside": lambda b: ((-7, -8.5, 1.2), (0, -6.6, 1.2), 42, 61, ()), "rmid": lambda b: ((3.2, -14, 2.4), (0, -5, 1.7), 40, 26, ()),
    "photo": lambda b: ((13.5, 12.5, 2.2), (.4, .2, 2.75), 38, 1, ()),
    "eye": lambda b: _eye(b, (0, 1, -.30)) + (1, _G), "eye_l": lambda b: _eye(b, (-.75, 1, -.38)) + (1, _G), "eye_dn": lambda b: _eye(b, (-.55, .7, -.9)) + (1, _G), "eye_up": lambda b: _eye(b, (-.55, .8, .75)) + (1, _G), "eye_side": lambda b: _eye(b, (1, .35, -.3)) + (1, _G),
    "pit_back": lambda b: (H.D(2.1, .72, 0), H.D(.85, .08, 0), 17, 1, _O), "pit_rear": lambda b: (H.D(.95, .75, 0), H.D(2.4, 0, 0), 16, 1, _O + ("CH47_Body",)),
    "cab_aft": lambda b: (H.D(2.9, .75, 0), H.D(8, 0, 0), 17, 1, _O), "cab_fwd": lambda b: (H.D(9.0, .75, 0), H.D(2.4, 0, 0), 20, 1, _O), "comp": lambda b: (H.D(4.4, .6, 0), H.D(2.4, 0, 0), 18, 1, _O), "tailin": lambda b: (H.D(10.5, .5, 0), H.D(14, .2, 0), 18, 1, _O),
}


def overlay(out, kind):
    box_, org = {"side": ((2780, 1230, 4980, 2230), (2838, 1932.5)), "plan": ((2780, 380, 4980, 1010), (2843, 703))}[kind]
    K.overlay(H.F, GA, os.path.join(out, "o_%s.png" % kind), box_, org, 134.9, kind)


def previews(b, out, views):
    for v in views:
        if v in ("side", "plan"):
            overlay(out, v)
            continue
        e, t, l, fr = VIEWS[v](b)[:4]
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


# live dials, in the order they are drawn: port pilot's eleven or so, starboard's, then the engine block
DIALS = {"pMain": {}}
for _k, _o in (("L", 0), ("R", 9)):
    DIALS["pMain"].update({_o + i: n for i, n in enumerate(("radalt", "airspeed", "attitude", "altitude", "clock", "torque", "rpm", "vsi"))})

DIALS["pMain"].update({20: "rpm", 21: "rpm", 34: "fuel"})


def export(b, path):
    S.export(path, b.root)
    print([(i, tuple(round(x, 3) for x in d[:3])) for i, d in enumerate(b.atlas.dials["pMain"])])
    K.write_dials("ch47", b, DIALS, {"pMain": b.atlas.screens})
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("HUBS", g(H.HUB_F), g(H.HUB_A), "EYE", g(P.eye_of(b.pans["R"])), "FLOOR", g(D(3.0, H.FLOOR)), g(D(7.58, H.FLOOR)), g(D(11.7, H.FLOOR)))
    print("SEATS", [g(D(x, I.PAN_Y, I.HIP_S)) for x in I.SEATS_X])
    print("WHEELS", g(D(H.FWD[0], H.ground(H.FWD[0]), H.FWD[2])), g(D(H.AFT[0], H.ground(H.AFT[0]), H.AFT[2])), "ROPE", g(D(*H.ROPE, .5)), "HINGE", g(D(*H.HINGE)), "GUN", {k: g(v) for k, v in b.mounts.items()})
    print("BODY", {k: g(D(*v)) for k, v in dict(nose=(0, -.17), chin=(1.0, -.9), belly1=(4, -1.06), belly2=(11, -1.06), pod1=(4.8, -.6, 1.86), pod2=(12, -.6, 1.88), tail=(15.45, .88), topf=(2.2, 2.4), topa=(14.2, 3.75), rampend=H.R_END).items()})
    K.stats(b.root)

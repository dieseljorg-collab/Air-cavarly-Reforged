"""CH-53G (game id ch53), the German Army's heavy lifter, our own model: ch53g_hull.py outside, ch53g_in.py inside,
ch53g_paint.py the paint. python tools/own/build.py ch53g --export models/ch53.glb"""
import math
import os

import bpy
from mathutils import Vector

import ch53g_hull as H
import ch53g_in as I
import ch53g_paint as T
import heli_lib as S
import heli_pit as P
import mil_lib as K

DRAW = "/mnt/project-files/transports/ref/draw/ch53.gif"


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("C53_" + n, c, r, mt, **k)
    od = (.074, .092, .050)
    m = {
        "olive": f("Olive", od, .78), "frame": f("Frame", (.040, .042, .036), .7), "edge": f("Edge", (.16, .18, .14), .7), "ramp": f("Ramp", (.17, .18, .16), .7), "mesh": f("Mesh", (.022, .022, .020), .85), "hub": f("Hub", (.022, .022, .022), .5),
        "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.010, .010, .010), .9), "duct": f("Duct", (.035, .035, .033), .7, .3), "pipe": f("Pipe", (.30, .27, .23), .35, .8),
        "steel": f("Steel", (.20, .20, .20), .4, .7), "steel_d": f("SteelDark", (.050, .050, .046), .55, .4), "chrome": f("Chrome", (.6, .6, .6), .2, .9),
        "exhaust": f("Exhaust", (.050, .042, .036), .7, .5), "tyre": f("Tyre", (.022, .022, .022), .9), "radome": f("Radome", (.13, .14, .10), .6),
        "cabin": f("Cabin", (.20, .22, .17), .8), "lamp": f("Lamp", (.55, .55, .5), .15, .5), "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25),
        "blade": f("Blade", (.024, .025, .024), .65), "tip_r": f("TipRed", (.42, .035, .025), .6), "tip_w": f("TipWhite", (.62, .62, .58), .6), "glass": S.glass_material("CH53_Glass", (.07, .09, .09), .30),
    }
    m.update({k: v for k, v in P.mats(soviet=False).items() if k not in m})
    m.update({"pit": f("Pit", (.028, .029, .031), .75), "pdark": f("PitDark", (.014, .015, .016), .65), "hood": f("Hood", (.022, .023, .025), .9), "pgrey": f("PitGrey", (.14, .15, .15), .7), "pmetal": f("PitMetal", (.34, .35, .35), .45, .6),
              "pred": f("PitRed", (.42, .03, .02), .5), "mesh_c": f("SeatMesh", (.17, .17, .16), .95), "cloth": f("Cloth", (.16, .18, .13), .92), "white": f("White", (.7, .7, .68), .7), "red": f("SeatCanvas", (.105, .110, .066), .9), "red2": f("SeatWeb", (.16, .16, .10), .85),
              "strap": f("Strap", (.30, .29, .22), .8), "prim": f("Primer", (.22, .25, .15), .7), "quiltc": f("QuiltEdge", (.17, .19, .15), .85)})
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_tail, H.build_gear, H.build_small, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "door_L", "door_R", "step_R", "ramp", "rdoor"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("CH53_Hull", "CH53_Door", "CH53_Ramp", "CH53_Rear")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("CH53", (0, 0, 0), size=1.0)
    if inside:
        H.o.lining(b, ("body", "door_L", "door_R", "step_R"), H.CORE, H.BULK, I.CAB_X1, I.QUILT)
        I.cockpit(b)
        I.cabin(b)
        I.ramp(b)
        I.crew(b, root)
    b.nodes["body"] += b.nodes.pop("tail_", [])
    assemble(b)
    return b


def decals(b):
    sp = H.SponSkin()
    at = {"hull": lambda x, y, s: (x, y, s * (H.POD.half(x, y) + .004)), "spon": lambda x, y, s: (x, y, s * (sp.half(x, y) + .008))}
    for sd, nm in ((1, "R"), (-1, "L")):
        for k, (rg, (x0, x1), (y0, y1)) in T.MARKS.items():
            b.add("body", H.o.strip(b, k + nm, at[rg], x0, x1, y0, y1, sd, 4, 5 if rg == "spon" else 2))
        # flag on the pylon, the red plates by the door and the sponson
        b.add("body", H.o.strip(b, "flag", lambda x, y, s: (x, y, s * .222), 18.35, 18.77, 3.55, 3.83, sd, 1))
        b.add("body", H.o.strip(b, "warn", at["hull"], 3.68, 3.98, 1.02, 1.22, sd, 1))
    b.add("body", H.o.quad(b, "board", [H.D(-.0145, .30, -.215), H.D(-.0145, .30, .215), H.D(-.0145, .54, .215), H.D(-.0145, .54, -.215)][::1]))
    q = b.nodes["body"][-1]          # read from ahead: its left is starboard
    q.data.flip_normals() if q.data.polygons[0].normal.y < 0 else None
    r = b.atlas.regions["board"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    uv = q.data.uv_layers[0]
    for l in q.data.loops:
        x, y, s = H.F.inv(q.data.vertices[l.vertex_index].co)
        uv.data[l.index].uv = b.atlas.uv("board", w * (.5 - s / .43), h * (y - .30) / .24)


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
    K.join(b, "CH53_Body", ("body", "top"), root)
    K.join(b, "CH53_Glass", ("glass",), root)
    K.join(b, "CH53_Cockpit", ("pit",), root)
    K.join(b, "CH53_PitPanel", ("panel",), root)
    K.join(b, "CH53_Cabin", ("cabin",), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    spin = _pivot("CH53_Rotor_Spin", H.HUB, H.MAST, root, .8)
    K.join(b, "CH53_Rotor_Blades", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    ts = _pivot("CH53_TailRotor_Spin", H.THUB, H.TAX, root, .4)
    K.join(b, "CH53_TailRotor_Blades", ("tail",), ts)
    S.clip(ts, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    # port hatch and the crew door's upper half: in off the frame, then up under the roof
    for sd, nm in ((-1, "L"), (1, "R")):
        yc = 1.62
        c = D(3.06, yc, sd * H.POD.half(3.06, yc))
        slide = S.empty("CH53_DoorSlide_" + nm, c, root, .2)
        p0 = slide.location.copy()
        mid, top = D(3.06, yc + .02, sd * 1.10), D(3.06, 2.335, sd * .66)
        S.clip(slide, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (16, tuple(mid)), (61, tuple(top))], path="location", interp='BEZIER')
        piv = _pivot("CH53_DoorTilt_" + nm, c, F.dir(1, 0), slide)
        K.join(b, "CH53_CabinDoor_" + nm, ("door_" + nm, "door_%s_glass" % nm), piv)
        S.clip(piv, "CabinDoor_%s_Open" % nm, [(1, 0.0), (16, 0.0), (61, math.radians(74) * sd * b_sign(F))], index=2, interp='BEZIER')
    # the crew door's lower half swings out and down on its sill: the steps
    s0 = H.POD.half(3.06, H.DOORY[0])
    st = _pivot("CH53_DoorStep", D(3.06, H.DOORY[0], s0), F.dir(1, 0), root)
    K.join(b, "CH53_DoorStepPanel", ("step_R",), st)
    S.clip(st, "CabinDoor_R_Open", [(1, 0.0), (8, 0.0), (61, math.radians(-150) * b_sign(F))], index=2, interp='BEZIER')
    # upper door up into the tail first, then the ramp down, its flaps last
    dn = -1 if (F.dir(1, 0).cross(F.dir(0, -1))).x < 0 else 1
    ud = _pivot("CH53_RearDoor_Pivot", D(H.D_END[0] - .04, H.D_END[1] - .01), Vector((1, 0, 0)), root, .3)
    size = S.empty("CH53_RearDoor_Size", D(H.D_END[0] - .04, H.D_END[1] - .01), ud, .2)
    q0 = size.scale.copy()
    S.clip(size, "Ramp_Open", [(1, tuple(q0)), (26, tuple(q0 * UP_SIZE)), (61, tuple(q0 * UP_SIZE))], path="scale", interp='BEZIER')
    K.join(b, "CH53_RearDoorPanel", ("rdoor",), size)
    S.clip(ud, "Ramp_Open", [(1, 0.0), (30, dn * math.radians(UP_DEG)), (61, dn * math.radians(UP_DEG))], index=2, interp='BEZIER')
    rp = _pivot("CH53_Ramp", D(*H.HINGE), Vector((1, 0, 0)), root, .4)
    K.join(b, "CH53_RampDeck", ("ramp",), rp)
    S.clip(rp, "Ramp_Open", [(1, 0.0), (16, 0.0), (55, dn * math.radians(H.RAMP_DEG)), (61, dn * math.radians(H.RAMP_DEG))], index=2, interp='BEZIER')
    for k, h in enumerate(getattr(b, "hinges", None) or []):
        fl = _pivot("CH53_RampFlap_%d" % k, h, Vector((1, 0, 0)), rp, .1)
        K.join(b, "CH53_RampFlapPanel_%d" % k, ("flap%d" % k,), fl)
        S.clip(fl, "Ramp_Open", [(1, 0.0), (34, 0.0), (61, dn * math.radians(FLAP_DEG))], index=2, interp='BEZIER')
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "CH53_Paint")


FLAP_DEG = 186.0
UP_DEG, UP_SIZE = 26.0, .90


def b_sign(F):
    """Sign, about the aft axis, of the turn that lays a starboard door's head inboard and its foot out."""
    out = F.dir(1, 0).cross(F.dir(0, -1))
    return 1 if out.x > 0 else -1


def _eye(b, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans["R"]) + Vector(off)
    return e, e + Vector(to), lens


_O = ("CH53_Glass",)
_G = ("CH53_Glass", "CH53_Pilot_R")
VIEWS = {
    "f34": lambda b: ((9, 13, 4.2), (0, -1, 2.4), 38, 1, ()), "fl": lambda b: ((-8, 12, 2.0), (0, -1, 2.4), 38, 1, ()), "r34": lambda b: ((-9, -21, 5), (0, -5, 2.6), 38, 1, ()), "port": lambda b: ((-26, -3, 2.8), (0, -3, 2.8), 40, 1, ()), "nose": lambda b: ((-3.4, 11, 2.2), (0, 5.4, 1.9), 45, 1, ()),
    "front": lambda b: ((0, 17, 2.2), (0, 0, 2.3), 45, 1, ()), "low": lambda b: ((7, 9, .6), (0, -1, 1.6), 38, 1, ()), "rear": lambda b: ((3, -19, 2.4), (0, -8, 2.4), 40, 1, ()), "tail": lambda b: ((-6, -17, 4.5), (0, -12.6, 4), 45, 1, ()), "tailr": lambda b: ((6, -16, 6), (0, -12.6, 4.4), 45, 1, ()),
    "eng": lambda b: ((4.5, 5.5, 4.3), (1.2, 1.2, 3.1), 45, 1, ()), "engr": lambda b: ((5, -4, 4.6), (1.2, .2, 3.2), 45, 1, ()), "hub": lambda b: ((3, 4, 6.4), (0, 0, 4.9), 50, 1, ()), "hubs": lambda b: ((4.5, .6, 5.3), (0, 0, 4.8), 55, 1, ()), "top": lambda b: ((0, -4, 20), (0, -3, 3), 40, 1, ()),
    "gear": lambda b: ((4.6, -.2, .7), (1.8, -2.5, .5), 50, 1, ()), "gearf": lambda b: ((-2.4, 8.2, .8), (0, 5.9, .5), 50, 1, ()), "belly": lambda b: ((4, 6, -4), (0, -2, 1), 40, 1, ()),
    "open_l": lambda b: ((-5, 5.4, 2.2), (-1, 3.4, 1.9), 42, 61, _O), "open_r": lambda b: ((5, 5.4, 2.2), (1, 3.4, 1.7), 42, 61, _O),
    "ropen": lambda b: ((3.2, -14.5, 2.0), (0, -5, 1.4), 40, 61, ()), "ropen2": lambda b: ((0, -12.0, 1.9), (0, 0, 1.6), 26, 61, ()), "rside": lambda b: ((-7, -9.5, 1.2), (0, -7, 1.2), 42, 61, ()), "rmid": lambda b: ((3.2, -14, 2.4), (0, -5, 1.7), 40, 26, ()),
    "eye": lambda b: _eye(b, (0, 1, -.30)) + (1, _G), "eye_l": lambda b: _eye(b, (-.75, 1, -.38)) + (1, _G), "eye_dn": lambda b: _eye(b, (-.55, .7, -.9)) + (1, _G), "eye_up": lambda b: _eye(b, (-.55, .8, .75)) + (1, _G), "eye_side": lambda b: _eye(b, (1, .35, -.25)) + (1, _G), "eye_far": lambda b: _eye(b, (0, 1, -.12)) + (1, _G),
    "pit_back": lambda b: (H.D(1.95, 2.05, 0), H.D(.85, 1.50, 0), 17, 1, _O), "pit_rear": lambda b: (H.D(.95, 2.1, 0), H.D(2.1, 1.4, 0), 16, 1, _O),
    "cab_aft": lambda b: (H.D(2.6, 1.9, 0), H.D(8, 1.2, 0), 17, 1, _O), "cab_fwd": lambda b: (H.D(8.7, 1.9, 0), H.D(2.1, 1.2, 0), 20, 1, _O), "comp": lambda b: (H.D(4.2, 1.7, 0), H.D(2.1, 1.2, 0), 18, 1, _O), "tailin": lambda b: (H.D(9.5, 1.7, 0), H.D(14, 1.6, 0), 18, 1, _O), "tailin_o": lambda b: (H.D(9.5, 1.7, 0), H.D(14, 1.4, 0), 18, 61, _O),
}


def overlay(out, kind):
    box_, org = {"side": ((100, 70, 1100, 330), (137, 290)), "plan": ((340, 330, 1200, 760), (379, 538.5))}[kind]
    K.overlay(H.F, DRAW, os.path.join(out, "o_%s.png" % kind), box_, org, 40, kind)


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
    K.write_dials("ch53", b, {"pMain": b.atlas.live})
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("HUBS", g(H.HUB), g(H.THUB), "EYE", g(P.eye_of(b.pans["R"])), "FLOOR", g(D(3.0, H.FLOOR)), g(D(7.3, H.FLOOR)), g(D(11.2, H.FLOOR)))
    print("SEATS", [g(D(x, I.PAN_Y, I.HIP_S)) for x in I.SEATS_X])
    print("WHEELS", g(D(H.NOSE_W[0], H.GY, .245)), g(D(H.MAIN_W[0], H.GY, H.MAIN_W[2])), "ROPE", g(D(*H.ROPE, .5)), "HINGE", g(D(*H.HINGE)))
    print("BODY", {k: g(D(*v)) for k, v in dict(nose=(0, .95), chin=(.6, .1), belly1=(3, 0), belly2=(11, 0), spon1=(4.6, .7, 1.9), spon2=(10, .8, 1.8), tail=(18.8, .98), roof=(2.0, 2.7), dog=(8, 4.0), eng1=(3.3, 2.7, 1.56), eng2=(6.6, 2.8, 1.8), stab=(19.5, 5.2, 3.0), hook=(6.48, -.35)).items()})
    K.stats(b.root)

"""Mi-17 Hip-H (game id mi17), our own model: tools/mil/mi17_hull.py outside, mi17_in.py inside,
mi17_paint.py the paint."""
import json
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mil_lib as K
import mil_guns
import mi17_hull as H
import mi17_in as I
import mi17_paint as T


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("M17_" + n, c, r, mt, **k)
    m = {
        "olive": f("Olive", (.105, .115, .068), .75), "blue": f("Domes", (.105, .115, .068), .6), "frame": f("Frame", (.075, .082, .052), .7),
        "edge": f("Edge", (.20, .21, .16), .7), "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.01, .01, .01), .9),
        "duct": f("Duct", (.05, .05, .05), .6, .3), "metal": f("Metal", (.30, .30, .30), .4, .8), "steel": f("Steel", (.22, .22, .22), .4, .7),
        "steel_d": f("SteelDark", (.075, .078, .07), .5, .5), "chrome": f("Chrome", (.6, .6, .6), .2, .9), "exhaust": f("Exhaust", (.085, .065, .05), .6, .6),
        "tyre": f("Tyre", (.022, .022, .022), .9), "radome": f("Radome", (.24, .24, .20), .6), "cabin": f("Cabin", (.30, .36, .33), .8),
        "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25), "lamp": f("Lamp", (.55, .55, .5), .15, .5),
        "blade": f("Blade", (.045, .048, .045), .6), "blade_t": f("BladeT", (.06, .064, .058), .6),
        "cone": f("Cone", (.070, .087, .036), .75), "ball": f("Ball", (.36, .43, .46), .45), "ball_w": f("BallWin", (.62, .66, .68), .5), "lens": f("Lens", (.012, .016, .03), .12, .3),
        "glass": S.glass_material("Mi17_Glass", (0.10, 0.13, 0.15), 0.24),
    }
    m.update({k: v for k, v in P.mats(soviet=True).items() if k not in m})
    m.update({"pit": f("Pit", (.075, .215, .215), .75), "pdark": f("PitDark", (.022, .023, .025), .65), "pgrey": f("PitGrey", (.22, .24, .24), .7), "pmetal": f("PitMetal", (.36, .37, .37), .45, .6), "pred": f("PitRed", (.42, .03, .02), .5)})
    m["skin"] = S.material(K.SKIN, (.13, .14, .085), .75)
    m["kill"] = m["rubber"]
    return m


def build(inside=True):
    S.reset()
    guns = mil_guns.load() if inside else None
    b = H.Build(mats())
    H.build_pod(b)
    H.build_top(b)
    H.build_engines(b)
    H.build_tanks(b)
    H.build_gear(b)
    H.build_small(b)
    H.build_rotors(b)
    S.delete([b.solid])
    for n in ("body", "door_L", "door_R", "ramp", "rear_L", "rear_R"):
        if n not in b.nodes:
            continue
        for o in b.nodes[n]:
            if any(x and x.name == K.SKIN for x in o.data.materials):
                K.loft_normals(o, H.F, H.POD)
    for o in b.nodes["cowl"]:
        if o.name.startswith("Mi17_Housing"):
            K.loft_normals(o, H.F, H.HOUSING)
    a = b.atlas = K.Atlas()
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    root = b.root = S.empty("Mi17", (0, 0, 0), size=1.0)
    if inside:
        I.lining(b)
        I.cockpit(b)
        I.cabin(b)
        I.crew(b, root)
        for sd, nm in ((-1, "L"), (1, "R")):
            c = H.D(I.GUN_X, I.CAB_Y, sd * (I.WALL.half(I.GUN_X, -.25) - .02))
            mil_guns.place(guns, root, "Mi17", nm, c + Vector((0, 0, mil_guns.MOUNT[nm].z - mil_guns.FLOOR)))
    assemble(b)
    return b


def assemble(b):
    """Join the parts per moving node, hang them on their pivots, key the clips, bake the paint."""
    root = b.root
    rot = S.axis_empty("Mi17_Rotor", H.HUB, Vector((0, 0, 1)), root, 1.0)
    spin = S.empty("Mi17_Rotor_Spin", H.HUB, rot, .8)
    thub = S.axis_empty("Mi17_TailRotor_Hub", b.tail_hub, Vector((-1, 0, 0)), root, .5)
    tspin = S.empty("Mi17_TailRotor_Spin", b.tail_hub, thub, .4)
    K.join(b, "Mi17_Body", ("body", "cowl", "boom", "fin", "stab", "tank"), root)
    K.join(b, "Mi17_Glass", ("glass",), root)
    K.join(b, "Mi17_Cockpit", ("pit",), root)
    K.join(b, "Mi17_Cabin", ("cabin",), root)
    K.join(b, "Mi17_MainRotor", ("rotor",), spin)
    K.join(b, "Mi17_TailRotor", ("tail",), tspin)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # both turn clockwise: the main rotor from above, the tail rotor seen from port
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, -4 * 2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, -4 * 6 * 2 * math.pi)], index=2)
    aft = H.F.dir(1, 0, 0) * (H.DOOR_X[1] - H.DOOR_X[0] + .03)
    for sg, nm in ((-1, "L"), (1, "R")):
        d = K.join(b, "Mi17_CabinDoor_" + nm, ("door_" + nm, "doorglass_" + nm), root)
        p0 = d.location.copy()
        out = Vector((sg * .075, 0, 0))
        S.clip(d, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (12, tuple(p0 + out + aft * .04)), (61, tuple(p0 + out + aft))], path="location", interp='BEZIER')
    if H.MT:
        rear_doors(b, root)
    else:
        piv = S.empty("Mi17_RampHinge", H.D(*H.RAMP_HINGE), root, .2)
        K.join(b, "Mi17_Ramp", ("ramp",), piv)
        S.clip(piv, "Ramp_Open", [(1, 0.0), (61, math.radians(H.RAMP_OPEN))], index=0, interp="BEZIER")
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "Mi17_Paint")


def rear_doors(b, root):
    """The Mi-8's clamshells, each swinging out on its two hinges; its rocket pods."""
    for sg, nm in ((-1, "L"), (1, "R")):
        p, q = [H.D(x, y, sg * (H.POD.half(x, y) + .02)) for x, y in H.CLAM_HINGE]
        ax = H.F.dir(H.CLAM_HINGE[1][0] - H.CLAM_HINGE[0][0], H.CLAM_HINGE[1][1] - H.CLAM_HINGE[0][1])
        frame = S.axis_empty("Mi17_RearDoorFrame_" + nm, p.lerp(q, .5), ax, root, .3)
        piv = S.empty("Mi17_RearDoorHinge_" + nm, p.lerp(q, .5), frame, .2)
        piv.rotation_euler = (0, 0, 0)
        piv.location = (0, 0, 0)
        piv.matrix_parent_inverse.identity()
        bpy.context.view_layer.update()
        K.join(b, "Mi17_RearDoor_" + nm, ("rear_" + nm,), piv)
        S.clip(piv, "RearDoors_Open", [(1, 0.0), (61, sg * math.radians(H.CLAM_OPEN))], index=2, interp="BEZIER")
        for x, y in H.CLAM_HINGE:
            b.add("body_h", K.lathe("hinge", [(.022, -.07), (.03, -.06), (.03, .06), (.022, .07)], H.D(x, y, sg * (H.POD.half(x, y) + .02)), ax, b.m["steel"], 8))
        K.join(b, "Mi17_Weapons_" + nm, ("pods_" + nm,), root)
    K.join(b, "Mi17_Hinges", ("body_h",), root)


REF = "/mnt/project-files/mil/ref/mi8_hip_ch.png"


def overlay(b, out, kind):
    """The model over the sheet, lined up pixel for pixel."""
    box, org, ppm, kd = {"side": ((100, 150, 3500, 1150), (172, 734.5), 163.0, "side"), "front": ((4560, 200, 5480, 1100), (4980, 733), 162.0, "front"),
                         "belly": ((100, 3250, 3500, 4150), (117, 3692), 162.0, "belly"), "plan": ((100, 1200, 3500, 2100), (172, 1637), 163.0, "plan")}[kind]
    K.overlay(H.F, REF, os.path.join(out, "o_%s.png" % kind), box, org, ppm, kd)


def _eye(b, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans["L"]) + Vector(off)
    return e, e + Vector(to), lens


_G = ("Mi17_Glass", "BeautyCam")
_GP = _G + ("Mi17_Pilot_L",)
VIEWS = {
    "mfront": lambda b: ((-5.5, 10.5, 1.7), (0, 3.4, 1.7), 45, 1, ()), "mexh": lambda b: ((-3.4, 3.2, 3.9), (-.7, .8, 3.3), 60, 1, ()), "mexh_b": lambda b: ((-3.2, -1.2, 3.8), (-.7, .7, 3.3), 60, 1, ()), "mflare": lambda b: ((-2.6, -6.2, 1.6), (0, -8.2, 2.25), 45, 1, ()),
    "mrack": lambda b: ((-7, 4.2, 2.6), (-2.2, .4, 1.4), 45, 1, ()), "mrack_b": lambda b: ((-6.5, -4.5, 2.0), (-2.2, .2, 1.4), 45, 1, ()), "mclam": lambda b: ((-4.5, -9.0, 2.4), (0, -3.0, 1.8), 40, 61, ()), "mclam_s": lambda b: ((-4.5, -9.0, 2.0), (0, -3.0, 1.8), 40, 1, ()),
    "mclam_in": lambda b: ((.6, -8.2, 1.9), (0, -1, 1.7), 30, 61, ()), "mbelow": lambda b: ((-3.5, 8.0, .5), (0, 3.6, 1.5), 40, 1, ()),
    "ball": lambda b: ((-1.9, 7.6, 1.0), (0, 4.7, .98), 45, 1, ()), "ball_b": lambda b: ((1.6, 3.6, 1.0), (0, 4.6, .92), 60, 1, ()),
    "dop": lambda b: ((-2.4, -5.0, 1.9), (0, -6.6, 2.45), 45, 1, ()),
    "evu_l": lambda b: ((-3.6, 4.2, 4.0), (-1.0, 1.2, 3.35), 60, 61, ()), "evu_r": lambda b: ((3.6, 4.2, 4.0), (1.0, 1.2, 3.35), 60, 61, ()),
    "evu_t": lambda b: ((-1.6, 1.9, 4.15), (-1.0, 1.0, 3.35), 60, 61, ("Mi17_Rotor",)), "evu_b": lambda b: ((-3.0, -1.6, 3.7), (-1.0, .8, 3.35), 60, 61, ()),
    "eye": lambda b: _eye(b, (0, 1, -.28)) + (1, _G), "eye_r": lambda b: _eye(b, (.9, 1, -.3)) + (1, _G), "eye_up": lambda b: _eye(b, (.5, 1, .55)) + (1, _G),
    "eye_dn": lambda b: _eye(b, (0, .75, -1)) + (1, _G), "eye_l": lambda b: _eye(b, (-1, .3, -.5)) + (1, _G), "eye_c": lambda b: _eye(b, (.8, .7, -.9)) + (1, _G),
    "pit_back": lambda b: (H.D(2.1, .30, 0), H.D(.5, -.35, 0), 17, 1, _G), "pit_rear": lambda b: (H.D(.30, .15, 0), H.D(2.2, -.35, 0), 16, 1, _G),
    "cab_aft": lambda b: (H.D(2.45, .2, 0), H.D(7, -.3, 0), 18, 1, _G), "cab_fwd": lambda b: (H.D(7.2, .2, 0), H.D(2.5, -.35, 0), 18, 1, _G),
    "door": lambda b: ((-6, 5, 2.4), (-.8, 2.6, 1.8), 45, 61, _G), "door_r": lambda b: ((6, 5, 2.4), (.8, 2.6, 1.8), 45, 61, _G),
    "back": lambda b: ((-3.5, -9.5, 2.2), (0, -2.6, 1.8), 40, 61, _G), "back_in": lambda b: ((0, -7.5, 1.9), (0, -1, 1.7), 30, 61, _G),
    "shut": lambda b: ((-4.5, -8.0, 2.2), (0, -2.6, 1.8), 40, 1, _G), "gun_in": lambda b: (H.D(4.2, .3, .3), H.D(2.7, -.3, -1.0), 20, 61, _G),
    "front": lambda b: ((-3, 9.5, 1.4), (0, 4.5, 1.7), 35, 1, _G), "under": lambda b: ((-4, 6, .3), (0, 1, 1.0), 28, 1, ()),
    "hub": lambda b: ((-2.2, 2.4, 5.2), (0, 0, 4.3), 45, 1, ()), "tail": lambda b: ((-4, -10, 5.4), (-.3, -12.6, 4.6), 45, 1, ()), "pil": lambda b: ((-3.2, 5.2, 2.4), (-.5, 4, 1.8), 40, 1, _G + ("Mi17_Body",)),
}


def previews(b, out, views):
    for v in views:
        if v in ("side", "front", "belly", "plan"):
            overlay(b, out, v)
        else:
            e, t, l = {"ramp": ((-6.5, -12.5, 2.6), (0, -2.6, 1.9), 42), "front34": ((-9.5, 14, 3.6), (0, -1.6, 2.1), 42), "rear34": ((-13, -17, 6), (0, -4.5, 2.1), 42), "nose": ((-4.2, 9.5, 2.6), (0, 3.6, 1.8), 50),
                       "hub": ((-3.2, 3.4, 5.6), (0, 0, 4.3), 50), "tail": ((-5, -16, 5), (0, -12, 4), 42), "star34": ((10, 12, 3), (0, -1, 2.0), 42)}[v] if v not in VIEWS else VIEWS[v](b)[:3]
            for o in bpy.data.objects:
                if "Flash" in o.name:
                    o.hide_render = True
            K.beauty(os.path.join(out, v + ".png"), e, t, l)


DIALS = {"pX": {0: "airspeed", 1: "vsi", 2: "altitude", 3: "rpm", 4: "radalt", 6: "attitude", 7: "torque", 10: "clock", 11: "heading", 12: "fuel"},
         "pXII": {0: "vsi", 1: "altitude", 2: "airspeed", 3: "fuel", 5: "attitude", 6: "torque", 10: "heading", 11: "clock", 12: "rpm"}}


def live_dials(b):
    """data/cockpits entry: which painted dials the game draws live, and where (Godot frame)."""
    g = lambda v: [round(v.x, 4), round(v.z, 4), round(-v.y, 4)]       # noqa: E731
    out = []
    for rg, f, w, h in b.live:
        for i, kind in DIALS.get(rg, {}).items():
            u, v, r, _ = b.atlas.dials[rg][i]
            out.append({"center": g(f.p(u - w / 2, v - h / 2, .0025)), "normal": g(f.n), "up": g(f.up), "radius": round(r, 4), "kind": kind})
    return out


def export(b, path):
    S.export(path, b.root)
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "data", "cockpits", b.root.name.lower() + ".json")
    with open(here, "w") as f:
        f.write('{\n "screens": [],\n "dials": [\n  ' + ",\n  ".join(json.dumps(d) for d in live_dials(b)) + "]\n}\n")
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))      # noqa: E731
    print("HUB", g(H.HUB), "TAIL", g(b.tail_hub), "EYE", g(P.eye_of(b.pans["L"])), "FLOOR", g(H.D(I.GUN_X, I.CAB_Y, 0)), g(H.D(I.CAB_X1, I.CAB_Y, 0)))
    for x in I.BENCH:
        print("SEAT", g(H.D(x, I.BENCH_Y, I.BENCH_S)))
    K.stats(b.root)



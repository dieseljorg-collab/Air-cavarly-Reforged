"""Mi-35M Hind-E (game id mi35), our own model: tools/mil/mi35_hull.py outside, mi35_in.py inside,
mi35_paint.py the paint."""
import json
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mil_lib as K
import mi35_hull as H
import mi35_paint as T
import mi35_in as I


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("M35_" + n, c, r, mt, **k)
    m = {
        "olive": f("Olive", (.060, .062, .032), .72), "dome": f("Domes", (.050, .052, .030), .5), "frame": f("Frame", (.040, .042, .026), .7),
        "edge": f("Edge", (.045, .048, .030), .7), "rubber": f("Rubber", (.016, .016, .016), .8), "black": f("Black", (.01, .01, .01), .9),
        "duct": f("Duct", (.05, .05, .05), .6, .3), "metal": f("Metal", (.30, .30, .30), .4, .8), "steel": f("Steel", (.20, .20, .20), .4, .7),
        "steel_d": f("SteelDark", (.060, .062, .058), .5, .5), "chrome": f("Chrome", (.6, .6, .6), .2, .9), "exhaust": f("Exhaust", (.085, .065, .05), .6, .6),
        "tyre": f("Tyre", (.022, .022, .022), .9), "radome": f("Radome", (.20, .20, .16), .6), "cabin": f("Cabin", (.17, .33, .36), .8),
        "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25), "lamp": f("Lamp", (.55, .55, .5), .15, .5),
        "blade": f("Blade", (.040, .043, .036), .6), "blade_t": f("BladeT", (.050, .053, .045), .6), "tipred": f("TipRed", (.35, .03, .02), .6),
        "ball": f("Ball", (.36, .43, .46), .45), "ball_w": f("BallWin", (.62, .66, .68), .5), "lens": f("Lens", (.012, .016, .03), .12, .3), "gunmetal": f("GunMetal", (.035, .036, .038), .35, .8),
        "pod": f("Pod", (.075, .085, .045), .6), "pod_d": f("PodFace", (.045, .048, .030), .7), "tube": f("Tube", (.085, .10, .040), .6), "tcap": f("TubeCap", (.35, .33, .18), .7),
        "tan": f("Number", (.60, .42, .06), .6),
        "glass": S.glass_material("Mi35_Glass", (0.10, 0.13, 0.15), 0.24),
    }
    m.update({k: v for k, v in P.mats(soviet=True).items() if k not in m})
    m.update({"pit": f("Pit", (.095, .235, .25), .75), "pdark": f("PitDark", (.022, .023, .025), .65), "pgrey": f("PitGrey", (.22, .24, .24), .7), "pmetal": f("PitMetal", (.36, .37, .37), .45, .6), "pred": f("PitRed", (.42, .03, .02), .5)})
    m["skin"] = S.material(K.SKIN, (.06, .062, .032), .75)
    return m


def build(inside=True):
    S.reset()
    b = K.Build(mats())
    H.build_hull(b)
    H.build_top(b)
    H.build_gear(b)
    H.build_small(b)
    H.build_weapons(b)
    H.build_rotors(b)
    number(b)
    S.delete([b.solid])
    for n in [n for n in b.nodes if n in ("body", "tail") or n.startswith("door_")]:
        for o in b.nodes[n]:
            if any(x and x.name == K.SKIN for x in o.data.materials):
                K.loft_normals(o, H.F, H.BODY)
    for o in b.nodes["canopy"]:
        K.loft_normals(o, H.F, H.GUN if "Gunner" in o.name else H.PIL)
    for o in b.nodes["cowl"]:
        if o.name.startswith("Mi35_Housing"):
            K.loft_normals(o, H.F, H.HOUSING)
    a = b.atlas = K.Atlas()
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    root = b.root = S.empty("Mi35", (0, 0, 0), size=1.0)
    if inside:
        I.build(b, root)
    assemble(b)
    return b


SEG = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg"}
NUMBER = "35"
EXTRA = []                                    # more moving nodes of a variant: f(b), before the paint is baked


def number(b):
    """The side number, block digits on both engine cowlings."""
    w, h, t = .15, .25, .036
    lines = {"a": ((0, h), (w, h)), "b": ((w, h), (w, h / 2)), "c": ((w, h / 2), (w, 0)), "d": ((0, 0), (w, 0)), "e": ((0, h / 2), (0, 0)), "f": ((0, h), (0, h / 2)), "g": ((0, h / 2), (w, h / 2))}
    for sd in (-1, 1):
        for i, ch in enumerate(NUMBER):
            for k in SEG[ch]:
                (u0, v0), (u1, v1) = lines[k]
                if v0 == v1:
                    r = (u0 - t / 2, v0 - t / 2, u1 + t / 2, v0 + t / 2)
                else:
                    r = (u0 - t / 2, min(v0, v1), u0 + t / 2, max(v0, v1))
                u = [r[0] + (r[2] - r[0]) * q / 3 for q in range(4)]
                v = [r[1] + (r[3] - r[1]) * q / 3 for q in range(4)]
                pts = []
                for vv in v:
                    for uu in u:
                        o = uu + i * (w + .075)
                        x = 3.42 + o if sd < 0 else 3.80 - o          # reads left to right from outside
                        y = 1.545 + vv
                        pts.append(H.D(x, y, sd * (K.half_of(H.ENGINE, x, y) + .004)))
                q = [(j * 4 + n, j * 4 + n + 1, j * 4 + n + 5, j * 4 + n + 4) for j in range(3) for n in range(3)]
                b.add("cowl", S.mesh_object("num", pts, q, b.m["tan"], True))


def assemble(b):
    """Join the parts per moving node, hang them on their pivots, key the clips, bake the paint."""
    root = b.root
    rot = S.axis_empty("Mi35_Rotor", H.HUB, Vector((0, 0, 1)), root, 1.0)
    spin = S.empty("Mi35_Rotor_Spin", H.HUB, rot, .8)
    thub = S.axis_empty("Mi35_TailRotor_Hub", b.tail_hub, Vector((-1, 0, 0)), root, .5)
    tspin = S.empty("Mi35_TailRotor_Spin", b.tail_hub, thub, .4)
    J = K.join
    J(b, "Mi35_Body", ("body", "tail", "canopy", "cowl", "wing", "fin", "stab"), root)
    J(b, "Mi35_Glass", ("glass",), root)
    J(b, "Mi35_Pit", ("pit",), root)
    J(b, "Mi35_Sight_Glass", ("sight_glass",), root)          # the game draws the reticle on it
    J(b, "Mi35_Cabin_Interior", ("cabin",), root)
    J(b, "Mi35_MainRotor", ("rotor",), spin)
    J(b, "Mi35_TailRotor", ("tailrotor",), tspin)
    # the nose gun is the game's gun station L
    J(b, "Mi35_GunRing", ("gun_mount",), root)
    mount = S.empty("DoorGun_Mount_L", b.gun_pivot, root, .15)
    yaw = S.empty("DoorGun_Yaw_L", b.gun_pivot, mount, .12)
    pitch = S.empty("DoorGun_Pitch_L", b.gun_pivot, yaw, .10)
    for k, v in (("yaw_min_deg", -60.0), ("yaw_max_deg", 60.0), ("pitch_min_deg", -40.0), ("pitch_max_deg", 13.0)):
        yaw[k] = v
    J(b, "Mi35_Turret", ("gun_yaw",), yaw)
    J(b, "DoorGun_Gun_L", ("gun_pitch",), pitch)
    J(b, "DoorGun_Flash_L", ("gun_flash",), pitch)
    for i, (c, obs) in enumerate(b.ataka):
        o = S.join("Mi35_Ataka_%d" % (i + 1), obs)
        S.parent_keep(o, root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # clockwise seen from above, one turn a clip; the tail rotor about five
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, -5 * 2 * math.pi)], index=2)
    xm = sum(H.DOOR_X) / 2
    for sd, nm in ((-1, "L"), (1, "R")):
        for half, y, ang in (("Up", H.DOOR_Y[1], -80), ("Low", H.DOOR_Y[0], 95)):
            piv = S.empty("Mi35_CabinDoorHinge_%s_%s" % (half, nm), H.D(xm, y, sd * (H.BODY.half(xm, y) + .012)), root, .1)
            keys = ("door_%s_%s" % (half, nm),) + (("doorglass_" + nm,) if half == "Up" else ())
            J(b, "Mi35_CabinDoor_%s_%s" % (half, nm), keys, piv)
            S.clip(piv, "CabinDoor_%s_Open" % nm, [(1, 0.0), (61, math.radians(ang) * sd)], index=1, interp='BEZIER')
    for f in EXTRA:
        f(b)
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "Mi35_Paint")


REF = "/mnt/project-files/mil/ref/mi24_hind_ch1.png"
SHEETS = {"side": ((60, 60, 3220, 1120), (258, 867), 166.8, "side")}


def _eye(pan, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(pan) + Vector(off)
    return e, e + Vector(to), lens


_G = ("Mi35_Glass", "BeautyCam")
_GP, _GG = _G + ("Mi35_Pilot",), _G + ("DoorGunner_L",)
VIEWS = {
    "evu": lambda b: ((-3.6, 2.4, 4.0), (-1.1, .2, 3.0), 50, 1, ()), "evu_b": lambda b: ((-3.4, -3.4, 4.6), (-.9, -.6, 3.0), 45, 1, ()), "apu": lambda b: ((-2.6, -3.6, 3.9), (-.5, -1.9, 3.3), 50, 1, ()), "mast": lambda b: ((-2.2, 1.6, 4.4), (0, -.1, 3.55), 50, 1, ()),
    "ball": lambda b: ((2.3, 7.0, .8), (.3, 4.9, .5), 60, 1, ()), "ball_b": lambda b: ((-1.8, 6.9, .8), (0, 4.9, .55), 50, 1, ()),
    "pil": lambda b: _eye(b.pans["R"], (0, 1, -.35)) + (1, _GP), "pil_f": lambda b: _eye(b.pans["R"], (0, 1, -.05), 20) + (1, _GP), "pil_r": lambda b: _eye(b.pans["R"], (.9, .8, -.4)) + (1, _GP), "pil_l": lambda b: _eye(b.pans["R"], (-.9, .5, -.4)) + (1, _GP),
    "gun": lambda b: _eye(b.pans["F"], (0, 1, -.35)) + (1, _GG), "gun_f": lambda b: _eye(b.pans["F"], (0, 1, -.05), 20) + (1, _GG), "gun_r": lambda b: _eye(b.pans["F"], (.9, .8, -.4)) + (1, _GG), "gun_l": lambda b: _eye(b.pans["F"], (-.9, .5, -.4)) + (1, _GG),
    "crew": lambda b: ((-3.6, 4.6, 2.5), (0, 3.9, 1.9), 60, 1, _G), "crew_r": lambda b: ((2.6, 6.2, 3.0), (0, 4.0, 1.8), 50, 1, _G), "crew_cut": lambda b: ((-3.6, 4.2, 1.7), (0, 4.0, 1.6), 45, 1, _G + ("Mi35_Body",)),
    "cab_f": lambda b: (H.D(6.3, .85, .55), H.D(3.2, .2, -.1), 16, 61, _G), "cab_a": lambda b: (H.D(3.1, .85, .55), H.D(6.3, .2, -.1), 16, 61, _G),
    "front34": lambda b: ((-8, 13.5, 2.6), (0, -.6, 1.9), 42, 1, ()), "front34r": lambda b: ((8, 13.5, 2.6), (0, -.6, 1.9), 42, 1, ()), "rear34": lambda b: ((-11, -15, 5), (0, -3.5, 1.9), 42, 1, ()),
    "nose": lambda b: ((-3.6, 9.6, 2.4), (0, 4.4, 1.6), 50, 1, ()), "nose_r": lambda b: ((3.6, 9.4, 1.4), (0, 4.6, 1.3), 50, 1, ()), "canopy": lambda b: ((-3.4, 6.8, 3.2), (0, 3.8, 2.0), 50, 1, ()),
    "canopy_t": lambda b: ((-1.2, 6.8, 4.4), (0, 3.8, 1.9), 50, 1, ()), "front": lambda b: ((0, 14, 1.9), (0, 0, 1.9), 60, 1, ()),
    "evu_l": lambda b: ((-4.0, 3.8, 3.9), (-.8, .6, 2.7), 50, 1, ()), "wing": lambda b: ((-6, 3.4, 1.6), (-1.6, -.4, 1.2), 45, 1, ()), "wing_b": lambda b: ((-5, -5.4, 2.0), (-1.5, -1.0, 1.3), 45, 1, ()),
    "under": lambda b: ((-3.6, 6.4, .25), (0, 1.0, .9), 28, 1, ()), "hub": lambda b: ((-2.4, 2.6, 4.9), (0, 0, 3.95), 45, 1, ()), "tail": lambda b: ((-5, -7, 4.8), (-.3, -10.4, 3.6), 45, 1, ()),
    "doors": lambda b: ((-6, 3.6, 2.0), (-.8, 1.0, 1.6), 45, 61, ()), "door_r": lambda b: ((5, 3.6, 2.4), (.8, 1.0, 1.6), 45, 61, ()), "belly": lambda b: ((-3, -3.5, .3), (0, 1.0, .8), 28, 1, ()),
}


def previews(b, out, views):
    for v in views:
        if v in SHEETS:
            K.overlay(H.F, REF, os.path.join(out, "o_%s.png" % v), *SHEETS[v])
        else:
            for o in bpy.data.objects:
                if "Flash" in o.name:
                    o.hide_render = True
            K.beauty(os.path.join(out, v + ".png"), *VIEWS[v](b)[:3])


DIALS = {"pPil": {0: "attitude", 1: "airspeed", 2: "altitude", 3: "heading", 4: "vsi", 5: "rpm", 6: "torque", 7: "fuel", 8: "radalt", 10: "clock"},
         "pGun": {0: "airspeed", 1: "attitude", 2: "altitude", 3: "heading"}}


def export(b, path):
    S.export(path, b.root)
    K.write_dials("mi35", b, DIALS)
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))      # noqa: E731
    D = H.D
    print("HUB", g(H.HUB), "TAIL", g(b.tail_hub), "PILOT", g(P.eye_of(b.pans["R"])), "GUNNER", g(P.eye_of(b.pans["F"])))
    f = b.screen
    print("SCREEN", g(f.p(0, 0, .004)), "N", g(f.n), "UP", g(f.up))
    print("SIGHT", g(D(1.03, -.80, .375)), "FLOOR", g(D(4.5, 0, 0)), "DOOR", g(D(sum(H.DOOR_X) / 2, 0, 0)))
    for x in I.SEAT_X:
        print("SEAT", g(D(x, I.SEAT_Y, I.SEAT_S)))
    print("POD", g(D(H.POD_X[0], H.POD_Y, H.POD_S)))
    print("ATAKA", [g(D(H.ATAKA_X[0], y, s)) for s, y in H.ATAKA_AT], "MUZZLE", g(b.muzzle), "GUN", g(D(H.GUN_AT[0], H.GUN_AT[1], 0)))
    for n, p in (("nosew", (H.NOSE_W[0], H.NOSE_W[1] - .24, 0)), ("mainw", (H.MAIN_W[0], H.MAIN_W[1] - .43, H.MAIN_W[2])), ("nose", (.0, -.06, 0)), ("wing", (6.9, .8, 2.4)), ("skid", (15.24, .33, 0)), ("fin", (16.9, 3.6, 0)), ("stab", (15, 1.62, 1.6)), ("roof", (6, 2.52, 0)), ("canopy", (2.2, 1.49, 0)), ("side", (3.5, .5, .85)), ("sider", (6.5, .5, .85))):
        print(n, g(D(*p)))
    K.stats(b.root)

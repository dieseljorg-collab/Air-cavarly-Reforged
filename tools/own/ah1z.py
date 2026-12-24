"""AH-1Z Viper (game id ah1z), our own model: ah1z_hull.py outside, ah1z_in.py the two cockpits, ah1z_paint.py the
paint. python tools/own/build.py ah1z --export models/ah1z.glb"""
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mil_lib as K
import ah1z_hull as H
import ah1z_in as I
import ah1z_paint as T
import uh1h as U

REF = "/mnt/project-files/ah1zown/ref/draw/bell-ah-1z-viper.gif"


def mats():
    m = U.mats("AH1Z_")

    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("AH1Z_" + n, c, r, mt, **k)
    grey = tuple((v / 255) ** 2.2 * .8 for v in T.GREY)        # the painted skin comes out darker than plain grey
    m.update({"olive": f("Grey", grey, .7), "drum": f("Drum", tuple(v * .96 for v in grey), .65), "ball": f("Ball", tuple(v * 1.10 for v in grey), .6), "frame": f("Frame", (.025, .026, .027), .6), "gunm": f("GunMetal", (.018, .018, .019), .45, .5),
              "gear": f("Gear", (.045, .048, .050), .5, .2), "hub": f("Hub", (.017, .017, .018), .55), "amber": f("Amber", (.17, .10, .045), .12, .3), "lens": f("Lens", (.012, .016, .030), .12, .3), "form": f("Formation", (.30, .33, .24), .5), "pod": f("Pod", (.22, .235, .235), .6), "pod_d": f("PodFace", (.055, .058, .058), .7),
              "seeker": f("Seeker", (.055, .035, .030), .1, .3), "hf": f("Hellfire", (.040, .046, .028), .6), "yel": f("Band", (.45, .32, .03), .6), "brown": f("BandBrown", (.10, .045, .02), .6), "ero": f("Erosion", (.10, .10, .10), .4, .4), "blade": f("Blade", (.105, .110, .110), .6), "blade_t": f("BladeT", (.095, .100, .100), .6),
              "steel": f("Steel", (.17, .17, .17), .4, .6), "steel_d": f("SteelDark", (.050, .052, .054), .5, .4), "duct": f("Duct", (.030, .031, .031), .6), "exhaust": f("Exhaust", (.040, .036, .032), .6, .3), "radome": f("Radome", (.26, .27, .26), .6),
              "glass": S.glass_material("AH1Z_Glass", (.075, .10, .105), .22), "cabin": f("Cabin", (.030, .031, .033), .85)})
    m["skin"] = S.material(K.SKIN, grey, .7)
    return m


def build(inside=True):
    S.reset()
    b = K.Build(mats())
    for f in (H.build_hull, H.build_nose, H.build_top, H.build_wings, H.build_gun, H.build_tail, H.build_gear, H.build_small, H.build_rotors, H.static_mast):
        f(b)
    S.delete([b.solid])
    for n in ("body", "tail", "top"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("AH1Z_Hull", "AH1Z_Tail")):
                K.loft_normals(ob, H.F, H.HULL)
            elif ob.name.startswith("AH1Z_House"):
                K.loft_normals(ob, H.F, H.HOUSE)
    for ob in b.nodes["glass"]:
        K.loft_normals(ob, H.F, H.HULL, ("AH1Z_Glass",))
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    T.decals(b)
    root = b.root = S.empty("AH1Z", (0, 0, 0), size=1.0)
    if inside and not os.environ.get("NO_PIT"):
        I.build(b, root)
    assemble(b)
    return b


def assemble(b):
    root = b.root
    J = lambda n, k, p=root: K.join(b, n, k, p)          # noqa: E731
    J("AH1Z_Body", ("body", "tail", "top", "fin", "wing", "nac"))
    J("AH1Z_Sensor", ("sensor",))
    J("AH1Z_Skids", ("skids",))
    J("AH1Z_Glass", ("glass",))
    J("AH1Z_Cockpit", ("pit",))
    J("AH1Z_PitPanel", ("panel",))
    rot = S.axis_empty("AH1Z_Rotor", H.HUB, Vector((0, 0, 1)), root, 1.0)
    spin = S.empty("AH1Z_Rotor_Spin", H.HUB, rot, .8)
    J("AH1Z_MainRotor", ("rotor",), spin)
    thub = S.axis_empty("AH1Z_TailRotor_Hub", b.tail_hub, Vector((-1, 0, 0)), root, .5)
    tspin = S.empty("AH1Z_TailRotor_Spin", b.tail_hub, thub, .4)
    J("AH1Z_TailRotor", ("tailrotor",), tspin)
    mount = S.empty("DoorGun_Mount_L", b.gun_yaw_at, root, .15)
    yaw = S.empty("DoorGun_Yaw_L", b.gun_yaw_at, mount, .12)
    pitch = S.empty("DoorGun_Pitch_L", b.gun_pivot, yaw, .10)
    for k, v in (("yaw_min_deg", -110.0), ("yaw_max_deg", 110.0), ("pitch_min_deg", -50.0), ("pitch_max_deg", 18.0)):
        yaw[k] = v
    J("AH1Z_Turret", ("gun_yaw",), yaw)
    J("DoorGun_Gun_L", ("gun_pitch",), pitch)
    J("DoorGun_Flash_L", ("gun_flash",), pitch)
    # The barrels turn about the node's Blender Y, which the exporter makes the game's Z: the line they lie along.
    bpy.context.view_layer.update()
    pv = S.empty("pv", b.gun_pivot, pitch, .1)
    bpy.context.view_layer.update()
    q = J("DoorGun_Barrels_L", ("gun_barrels",), pv)
    q.data.transform(pv.matrix_world.inverted() @ q.matrix_world)
    q.matrix_world = pv.matrix_world
    S.parent_keep(q, pitch)
    bpy.data.objects.remove(pv)
    for i, (s, y) in enumerate(b.hellfires):
        ob = S.join("AH1Z_Hellfire_%d" % (i + 1), H.hellfire(b, s, y))
        if not ob.data.uv_layers.get("UVMap"):
            ob.data.uv_layers.new(name="UVMap")
        S.parent_keep(ob, root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # anticlockwise seen from above
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, 5 * 2 * math.pi)], index=2)
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "AH1Z_Paint")


def _eye(b, side, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans[side]) + Vector(off)
    return e, e + Vector(to), lens


_FL = ("DoorGun_Flash",)
_G = ("AH1Z_Glass", "AH1Z_Pilot") + _FL
_GG = ("AH1Z_Glass", "DoorGunner_L") + _FL
VIEWS = {
    "f34": lambda b: ((-7.6, 11.5, 2.6), (0, -.8, 1.9), 40, 1, _FL), "f34r": lambda b: ((7.6, 11.5, 2.6), (0, -.8, 1.9), 40, 1, _FL), "r34": lambda b: ((9, -15, 4.2), (0, -2.6, 1.9), 40, 1, _FL), "port": lambda b: ((-24, -1.6, 2.2), (0, -1.6, 2.2), 42, 1, _FL),
    "front": lambda b: ((0, 17, 2.1), (0, 0, 2.1), 70, 1, _FL), "nose": lambda b: ((-2.9, 9.2, 2.0), (0, 4.2, 1.6), 42, 1, _FL), "noser": lambda b: ((3.0, 8.8, 2.1), (0, 4.0, 1.7), 42, 1, _FL), "canopy": lambda b: ((-3.4, 5.8, 3.4), (0, 2.8, 2.1), 42, 1, _FL), "canopyt": lambda b: ((1.2, 6.6, 4.2), (0, 2.8, 2.0), 42, 1, _FL),
    "eng": lambda b: ((-4.4, 3.4, 3.3), (-.4, -.5, 2.6), 42, 1, _FL), "exh": lambda b: ((3.0, -6.4, 3.3), (0, -1.8, 2.5), 42, 1, _FL), "exhc": lambda b: ((-2.2, -6.2, 2.9), (-.4, -3.0, 2.4), 45, 1, _FL), "hub": lambda b: ((-2.6, 2.8, 5.0), (0, 0, 3.95), 42, 1, _FL), "hubl": lambda b: ((-2.4, 1.8, 3.9), (0, 0, 3.9), 45, 1, _FL),
    "wing": lambda b: ((-5.6, 3.6, 1.5), (-1.5, -.2, 1.3), 42, 1, _FL), "wingu": lambda b: ((-4.4, 3.0, .35), (-1.3, -.2, 1.3), 38, 1, _FL), "wingb": lambda b: ((-5.0, -4.6, 1.9), (-1.4, -.4, 1.3), 42, 1, _FL), "gun": lambda b: ((-1.9, 6.4, .9), (0, 4.2, .95), 45, 1, _FL), "gunu": lambda b: ((1.2, 5.6, .1), (0, 3.9, .9), 40, 1, _FL),
    "tail": lambda b: ((-4.4, -12.4, 3.4), (-.1, -8.4, 2.3), 42, 1, _FL), "tailr": lambda b: ((3.6, -12.4, 2.6), (0, -8.4, 2.3), 42, 1, _FL), "belly": lambda b: ((-2.6, 5.4, .15), (0, .8, .8), 26, 1, _FL), "leg": lambda b: ((-3.0, 3.4, .9), (-.8, 1.4, .5), 42, 1, _FL),
    "pil": lambda b: _eye(b, "R", (0, 1, -.42)) + (1, _G), "pil_f": lambda b: _eye(b, "R", (0, 1, -.05), 20) + (1, _G), "pil_l": lambda b: _eye(b, "R", (-.8, .8, -.6)) + (1, _G), "pil_r": lambda b: _eye(b, "R", (.8, .8, -.6)) + (1, _G),
    "gn": lambda b: _eye(b, "F", (0, 1, -.42)) + (1, _GG), "gn_f": lambda b: _eye(b, "F", (0, 1, -.05), 20) + (1, _GG), "gn_l": lambda b: _eye(b, "F", (-.8, .8, -.6)) + (1, _GG), "gn_r": lambda b: _eye(b, "F", (.8, .8, -.6)) + (1, _GG),
    "crew": lambda b: ((-3.0, 3.6, 2.5), (0, 2.8, 1.9), 42, 1, _FL + ("AH1Z_Glass",)), "crewt": lambda b: ((1.5, 5.4, 3.6), (0, 2.8, 1.9), 42, 1, _FL + ("AH1Z_Glass",)), "cut": lambda b: ((-3.0, 2.8, 1.9), (0, 2.8, 1.8), 40, 1, _FL + ("AH1Z_Body", "AH1Z_Glass")),
}
SHEETS = {"side": ((100, 630, 860, 860), (137.5, 845), 44.2, "side"), "plan": ((80, 250, 800, 490), (117, 370.5), 42.5, "plan")}


def previews(b, out, views):
    for v in views:
        if v in SHEETS:
            K.overlay(H.F, REF, os.path.join(out, "o_%s.png" % v), *SHEETS[v])
            continue
        e, t, l, fr, hide = VIEWS[v](b)
        for ob in bpy.data.objects:
            ob.hide_render = ob.name.startswith(tuple(hide))
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


def export(b, path):
    S.export(path, b.root)
    K.write_dials("ah1z", b, {"pMain": b.atlas.live})
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))      # noqa: E731
    D = H.D
    print("HUB", g(H.HUB), "TAIL", g(b.tail_hub), "PILOT", g(P.eye_of(b.pans["R"])), "GUNNER", g(P.eye_of(b.pans["F"])))
    f = b.screen
    print("SCREEN", g(f[0]), "N", g(f[1].n), "UP", g(f[1].up), "SIZE", f[2:])
    print("SENSOR", g(D(H.BALL[0] - .3, H.BALL[1], 0)), "GUN", g(b.gun_pivot), "MUZZLE", g(b.muzzle))
    print("POD", g(D(H.POD_X[0], H.POD_Y, H.POD_S)))
    print("HELLFIRE", [g(D(H.HF_X0, y, s)) for s, y in b.hellfires])
    print("LEGS", [g(D(x, 0, H.SKID_S)) for x in b.leg_x], "SKID", g(D(H.px(250), 0, 0)), g(D(H.px(438), 0, 0)))
    K.stats(b.root)

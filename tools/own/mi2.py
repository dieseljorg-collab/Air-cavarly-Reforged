"""Mi-2URN (game id mi2, enemy only), our own model: mi2_hull.py outside, mi2_in.py inside, mi2_paint.py the paint.
python tools/own/build.py mi2 --export models/mi2.glb"""
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mi2_hull as H
import mi2_in as I
import mi2_paint as T
import mil_lib as K
import uh1h as U

REF = "/mnt/project-files/mi2own/ref/draw/mil_mi2_3v.jpg"


def mats():
    m = U.mats("MI2_")

    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("MI2_" + n, c, r, mt, **k)
    od = tuple((v / 255) ** 2.2 for v in T.GREEN)
    m.update({"olive": f("Green", od, .75), "gear": f("Gear", (.042, .080, .104), .6), "store": f("Store", (.030, .056, .047), .6), "alu": f("Alu", (.30, .31, .30), .4, .5), "frame": f("Frame", (.030, .036, .026), .7),
              "cabin": f("Cabin", (.27, .30, .28), .85), "pgrey": f("PitGrey", (.25, .30, .29), .7), "exhaust": f("Exhaust", (.070, .056, .045), .65, .5), "glass": S.glass_material("MI2_Glass", (.09, .12, .11), .24),
              "blade": f("Blade", (.024, .026, .022), .65), "crate": f("Crate", (.075, .085, .040), .8), "tyre": f("Tyre", (.022, .022, .022), .9), "red": f("Red", (.36, .025, .02), .7)})
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_tail, H.build_gear, H.build_small, H.build_weapons, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n, nm, lo in (("body", "MI2_Hull", H.POD), ("top", "MI2_Cowl", H.COWL)):
        for ob in b.nodes[n]:
            if ob.name.startswith(nm):
                K.loft_normals(ob, H.F, lo)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    for sd, nm in ((1, "R"), (-1, "L")):
        for k, lo in (("num", H.COWL), ("ser", H.POD)):
            _, (x0, x1), (y0, y1) = T.MARKS[k]
            b.add("body", H.o.strip(b, k + nm, lambda x, y, s, lo=lo: (x, y, s * (lo.half(x, y) + (.003 if lo is H.COWL else .013))), x0, x1, y0, y1, sd, 6))
    root = b.root = S.empty("MI2", (0, 0, 0), size=1.0)
    if inside:
        I.build(b, root)
    assemble(b)
    return b


def assemble(b):
    root, F = b.root, H.F
    K.join(b, "Mi2_Body", ("body", "top", "tail", "gear", "arms"), root)
    K.join(b, "Mi2_Glass", ("glass",), root)
    K.join(b, "Mi2_Cockpit", ("pit",), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # the main rotor turns clockwise from above
    spin = U._pivot("Mi2_Rotor", H.HUB, Vector((0, 0, 1)), root, .8)
    K.join(b, "Mi2_MainRotor", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    tail = U._pivot("Mi2_TailRotor_Hub", b.tail_hub, Vector((1, 0, 0)), root, .3)
    K.join(b, "Mi2_TailRotor", ("tailrotor",), tail)
    S.clip(tail, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    mz = S.empty("Mi2_Cannon_Muzzle", b.gun_muzzle, root, .1)
    mz.rotation_euler = (math.radians(90), 0, 0)
    fl = [K.lathe("fls", [(.014, 0), (.055, -.07), (.040, -.16), (0, -.36)], b.gun_muzzle, F.dir(1, 0), b.m["flash"], 8, smooth=False, caps=False)]
    for k in range(4):
        t = math.radians(45 + 90 * k)
        u = Vector((math.cos(t), 0, math.sin(t)))
        fl.append(K.lathe("flt", [(.024, 0), (.014, .06), (0, .14)], b.gun_muzzle + Vector((0, .03, 0)), u + Vector((0, .6, 0)), b.m["flash"], 5, smooth=False, caps=False))
    b.add("flash", *fl)
    K.join(b, "Mi2_Cannon_Flash", ("flash",), root)
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "MI2_Paint")


_FL = ("Mi2_Cannon_Flash",)
_G = _FL + ("Mi2_Glass",)


def V(eye, to, lens=42, hide=_FL, fr=1):
    return lambda b: (eye, to, lens, fr, hide)


VIEWS = {
    "f34": V((-7.4, 8.6, 3.2), (0, -1.0, 1.7)), "f34r": V((7.4, 8.6, 3.2), (0, -1.0, 1.7)), "port": V((-17, -2.6, 2.0), (0, -2.6, 1.9), 36), "stbd": V((17, -2.6, 2.0), (0, -2.6, 1.9), 36), "r34": V((8, -13, 4), (0, -3, 1.7)), "front": V((0, 12, 1.8), (0, 0, 1.8), 60),
    "nose": V((-3.2, 5.6, 1.9), (0, 2.0, 1.4)), "nosef": V((1.0, 6.4, 1.9), (0, 2.2, 1.5)), "wsc": V((-1.9, 4.2, 2.1), (-.1, 2.3, 1.5)), "cowl": V((-3.0, 3.8, 3.5), (0, .7, 2.5)), "cowlf": V((0.5, 5.2, 2.9), (0, 1.2, 2.5), 50), "cowlr": V((3.4, -1.6, 3.7), (0, .6, 2.6)), "exh": V((-2.4, .9, 2.9), (-.4, .85, 2.45)),
    "pod": V((-3.2, 2.6, 1.0), (-1.0, -.1, .7)), "podr": V((-3.4, -1.8, 1.3), (-1.0, -.1, .7)), "podf": V((2.3, 2.2, .8), (1.1, .2, .75)), "gun": V((-2.8, 2.9, .75), (-.7, 1.1, .6)), "gear": V((3.6, -2.4, .9), (.8, -.6, .5)), "belly": V((-2.6, 2.6, .12), (0, .2, .6), 28), "ngear": V((-1.3, 3.2, .45), (0, 1.9, .3)),
    "hub": V((-1.7, 1.7, 4.4), (0, 0, 3.55)), "hubl": V((-1.4, 1.2, 3.4), (0, 0, 3.4), 45), "tail": V((3.6, -11.6, 3.4), (.1, -8.2, 2.2)), "tailp": V((-3.6, -11.2, 3.0), (0, -8.0, 2.1)), "boom": V((-4.6, -1.6, 3.4), (0, -4.4, 2.0)), "top": V((-.01, -3, 16), (0, -3, 0), 32),
    "in": V((-2.6, 3.8, 2.0), (-.2, 1.8, 1.3), 42, _G), "cut": V((-3.6, .4, 2.2), (0, .4, 1.2), 32, _G + ("Mi2_Body",)), "cutf": V((-1.6, 4.4, 2.4), (0, 1.8, 1.2), 36, _G + ("Mi2_Body",)), "heads": V((0, 3.4, 1.9), (0, 1.5, 1.7), 40, _G),
    "eye": lambda b: (P.eye_of(b.pans["L"]), P.eye_of(b.pans["L"]) + Vector((.12, 1, -.5)), 16, 1, _G + ("Mi2_Pilot",)), "eyef": lambda b: (P.eye_of(b.pans["L"]), P.eye_of(b.pans["L"]) + Vector((0, 1, -.12)), 16, 1, _G + ("Mi2_Pilot",)), "cab": V((.3, .9, 1.75), (0, -1.0, .9), 16, _G),
}
SHEETS = {"side": ((0, 30, 950, 290), (116.8, 273), H.PPM, "side"), "plan": ((0, 540, 950, 870), (148, 704.6), H.PPM, "plan"), "fronts": ((190, 920, 600, 1190), (393.3, 1167), H.PPM, "front")}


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
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))      # noqa: E731
    D = H.D
    print("HUB", g(H.HUB), "TAIL", g(b.tail_hub), "PILOT", g(P.eye_of(b.pans["L"])), "GUN", g(b.gun_muzzle), "POD", g(D(H.POD_X0, H.POD_Y, H.POD_S)))
    print("WHEELS", g(D(*H.WHEEL)), g(D(*H.NWHEEL)), "NOSE", g(D(0, 1.0)), "EXH", g(D(H.sx(640), H.sy(440), .75)))
    K.stats(b.root)

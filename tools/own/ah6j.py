"""AH-6J / MH-6J Little Bird (game ids ah6 and mh6: one model, a group for each fit), our own: ah6j_hull.py
outside, ah6j_in.py inside, ah6j_paint.py the paint. python tools/own/build.py ah6j --export models/littlebird.glb"""
import math
import os

import bpy
from mathutils import Vector

import ah6j_hull as H
import ah6j_in as I
import ah6j_paint as T
import heli_lib as S
import heli_pit as P
import mil_lib as K
import uh1h as U


def mats():
    m = U.mats("LB_")

    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("LB_" + n, c, r, mt, **k)
    bk = (.0245, .0250, .0260)
    m.update({"olive": f("Black", bk, .72), "gear": f("Gear", (.020, .0205, .021), .68), "frame": f("Frame", (.018, .0185, .019), .55), "edge": f("Edge", (.022, .0225, .023), .8), "hub": f("Hub", (.022, .022, .023), .45, .25), "dome": f("Dome", (.020, .020, .021), .30),
              "blade": f("Blade", (.020, .020, .020), .6), "gunm": f("GunMetal", (.028, .029, .031), .42, .5), "steel_d": f("SteelDark", (.040, .040, .040), .5, .4), "steel": f("Steel", (.20, .20, .20), .4, .7), "bench": f("Bench", (.030, .031, .032), .8), "black": f("Matt", (.010, .010, .010), .9),
              "glass": S.glass_material("LB_Glass", (.055, .070, .075), .24), "cloth": f("Cloth", (.026, .027, .028), .95), "strap": f("Strap", (.075, .077, .062), .9), "cabin": f("Cabin", (.045, .046, .047), .85), "quiltc": f("QuiltEdge", (.034, .035, .036), .85),
              "blue": f("Blue", (.03, .08, .32), .6), "green": f("Green", (.02, .22, .10), .6), "round": f("Round", (.13, .14, .08), .55), "brass": f("Brass", (.42, .29, .09), .35, .8), "can": f("AmmoCan", (.050, .055, .034), .65)})
    m["skin"] = S.material(K.SKIN, bk, .72)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    b.gun_muzzle, b.gun_axis = {}, {}
    for f in (H.build_pod, H.build_top, H.build_gear, H.build_small, H.build_weapons, H.build_benches, H.build_rotors):
        f(b)
    for ob in b.nodes["body"]:
        if ob.name.startswith("AH6J_Hull"):
            K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("LITTLEBIRD", (0, 0, 0), size=1.0)
    if inside:
        I.build(b, root)
    assemble(b)
    return b


def decals(b):
    """Markings on strips a few millimetres off the skin, so each side reads the right way round."""
    for sd, nm in ((1, "R"), (-1, "L")):
        for k, lf in (("army", H.BOOM), ("num", H.DOG)):
            _, (x0, x1), (y0, y1) = T.MARKS[k]

            def at(x, y, s, k=k, lf=lf):
                y = T.mark_y(k, x) + y
                return x, y, s * (lf.half(x, y) + (.006 if k == "army" else .003))
            b.add("top", H.o.strip(b, k + nm, at, x0, x1, y0, y1, sd, 8))
        _, (x0, x1), (y0, y1) = T.MARKS["code"]
        b.add("top", H.o.strip(b, "code" + nm, lambda x, y, s: (x, y, s * .0195), x0, x1, y0, y1, sd, 3))
    # the last three on the strip in the nose
    _, (s0, s1), (y0, y1) = T.MARKS["nose"]
    n = 5
    at = lambda i, y: (lambda s: H.D(H.o.nose_x(s, y, 1.2) - .004, y, s))(s1 + (s0 - s1) * i / n)          # noqa: E731
    r = b.atlas.regions["nose"]
    w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
    for i in range(n):          # read from ahead, starboard is on the reader's left
        for j in range(2):
            ya, yb = y0 + (y1 - y0) * j / 2, y0 + (y1 - y0) * (j + 1) / 2
            b.add("body", H.o.quad(b, "nose", [at(i, ya), at(i + 1, ya), at(i + 1, yb), at(i, yb)], w * i / n, h * j / 2, w / n, h / 2))


def assemble(b):
    root, H_ = b.root, H
    _pivot = U._pivot
    K.join(b, "LB_Body", ("body", "top", "gear"), root)
    K.join(b, "LB_Glass", ("glass",), root)
    K.join(b, "LB_Cockpit", ("pit",), root)
    K.join(b, "LB_Cabin", ("cabin",), root)
    ah = S.empty("LB_AH6", (0, 0, 0), root, .3)
    mh = S.empty("LB_MH6", (0, 0, 0), root, .3)
    K.join(b, "LB_Plank", ("plank", "flir"), ah)
    if b.nodes.get("ammo"):
        K.join(b, "LB_Ammo", ("ammo",), ah)
    K.join(b, "LB_Benches", ("bench",), mh)
    if b.nodes.get("lift"):
        K.join(b, "LB_CabinKit", ("lift",), mh)
    for nm in "RL":
        K.join(b, "LB_RocketPod_" + nm, ("pod_" + nm,), ah)
        g = K.join(b, "LB_M134_" + nm, ("m134_" + nm,), ah)
        # the barrels turn about their own Z: a node lying along the guns' line
        pv = S.empty("LB_Pivot_" + nm, b.gun_axis[nm], ah, .1)
        pv.rotation_euler = (math.radians(90), 0, 0)
        bpy.context.view_layer.update()
        q = K.join(b, "LB_M134_Barrels_" + nm, ("barrels_" + nm,), pv)
        q.data.transform(pv.matrix_world.inverted() @ q.matrix_world)
        q.matrix_world = pv.matrix_world
        S.parent_keep(q, ah)
        bpy.data.objects.remove(pv)
        mz = S.empty("LB_Gun_Muzzle_" + nm, b.gun_muzzle[nm], ah, .1)
        mz.rotation_euler = (math.radians(90), 0, 0)
        c = b.gun_muzzle[nm]
        fl = [K.lathe("fls", [(.030, 0), (.075, -.07), (.055, -.16), (0, -.36)], c, H.AFT, b.m["flash"], 8, smooth=False, caps=False)]
        for k in range(5):
            t = 2 * math.pi * k / 5
            u = Vector((math.cos(t), 0, math.sin(t)))
            fl.append(K.lathe("flt", [(.026, 0), (.016, .07), (0, .15)], c + Vector((0, .04, 0)), u + Vector((0, .7, 0)), b.m["flash"], 5, smooth=False, caps=False))
        b.add("flash_" + nm, *fl)
        K.join(b, "LB_Gun_Flash_" + nm, ("flash_" + nm,), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    spin = _pivot("LB_Rotor", H.HUB, Vector((0, 0, 1)), root, .8)
    K.join(b, "LB_MainRotor", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    tr = _pivot("LB_TailRotor_Hub", H.TROT, Vector((1, 0, 0)), root, .3)
    K.join(b, "LB_TailRotor", ("trotor",), tr)
    S.clip(tr, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "LB_Paint")


def _eye(b, to, lens=16, off=(0, 0, 0), side="R"):
    e = P.eye_of(b.pans[side]) + Vector(off)
    return e, e + Vector(to), lens


_G = ("LB_Glass",)
_FL = ("LB_Gun_Flash",)
_A = _FL + _G + ("LB_MH6", "LB_Benches", "LB_CabinKit")          # what the gunship leaves off
_M = _FL + _G + ("LB_AH6", "LB_Plank", "LB_Ammo", "LB_RocketPod", "LB_M134")          # the troop carrier
VIEWS = {
    "f34": lambda b: ((-4.6, 6.0, 2.3), (0, -.7, 1.35), 40, 1, _A), "r34": lambda b: ((5, -9, 3), (0, -1.8, 1.4), 40, 1, _A), "port": lambda b: ((-13, -1.4, 1.6), (0, -1.4, 1.45), 42, 1, _A), "nose": lambda b: ((1.7, 4.4, 1.6), (0, 1.3, 1.2), 42, 1, _A), "front": lambda b: ((0, 7, 1.3), (0, 1.3, 1.25), 60, 1, _A), "back": lambda b: ((0, -11, 1.4), (0, -1.8, 1.4), 70, 1, _M),
    "mf34": lambda b: ((-4.6, 5.0, 2.3), (0, -.3, 1.3), 42, 1, _M), "mr": lambda b: ((4.6, 1.4, 1.9), (.4, -.1, 1.2), 40, 1, _M), "hub": lambda b: ((1.5, 1.6, 3.3), (0, -.1, 2.45), 45, 1, _A), "cowl": lambda b: ((-1.6, 1.9, 2.75), (0, -.1, 2.2), 45, 1, _A), "tail": lambda b: ((-2.6, -7.4, 2.3), (0, -4.9, 1.8), 42, 1, _A), "tailr": lambda b: ((2.6, -7.2, 2.3), (0, -4.9, 1.8), 42, 1, _A),
    "gunr": lambda b: ((2.7, 2.0, 1.15), (.95, .5, .75), 45, 1, _A), "gunr2": lambda b: ((2.9, -.6, 1.5), (.8, .3, .9), 45, 1, _A), "exh": lambda b: ((-1.3, -3.8, 1.3), (0, -1.7, 1.2), 45, 1, _A), "low": lambda b: ((-2.4, 2.8, .30), (0, .5, .8), 40, 1, _A),
    "eye": lambda b: _eye(b, (0, 1, -.36)) + (1, _A + _G + ("LB_Pilot_R",)), "eye_l": lambda b: _eye(b, (-.75, 1, -.45)) + (1, _A + _G + ("LB_Pilot_R",)), "eye_dn": lambda b: _eye(b, (-.45, .7, -.9)) + (1, _A + _G + ("LB_Pilot_R",)), "eye_up": lambda b: _eye(b, (-.45, .8, .45)) + (1, _A + _G + ("LB_Pilot_R",)),
    "pit_back": lambda b: (H.D(1.60, 1.80, 0), H.D(.62, 1.10, 0), 16, 1, _A + _G), "cab": lambda b: (H.D(1.4, 1.85, 0), H.D(2.4, 1.0, 0), 15, 1, _A + _G), "door": lambda b: ((2.6, 2.4, 1.6), (.2, .7, 1.25), 45, 1, _A + _G), "cabr": lambda b: ((2.6, -.2, 1.5), (.1, .05, 1.2), 40, 1, _M), "cabl": lambda b: ((-2.6, .1, 1.5), (-.1, .05, 1.2), 40, 1, _A),
}


def previews(b, out, views):
    for v in views:
        e, t, l, fr = VIEWS[v](b)[:4]
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


def export(b, path):
    S.export(path, b.root)
    K.write_dials(os.path.splitext(os.path.basename(path))[0], b, {"pMain": b.atlas.live}, {"pMain": b.atlas.screens})
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("HUB", g(H.HUB), "TROT", g(H.TROT), "EYE", g(P.eye_of(b.pans["R"])), "ROPE", g(D(*H.ROPE)))
    print("BENCH", [g(D(x, H.BENCH_Y - .42, .98)) for x in (1.37, 1.95, 2.53)], "GUN", {k: g(v) for k, v in b.gun_muzzle.items()}, "POD", g(D(H.RP_X, H.RP_Y, H.RP_S)))
    K.stats(b.root)

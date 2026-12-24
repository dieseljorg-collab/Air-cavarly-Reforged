"""SA 342M Gazelle (game ids gazelle and gazelle_dg), our own model: sa342_hull.py outside, sa342_in.py inside,
sa342_paint.py the paint. python tools/own/build.py sa342 --export models/gazelle.glb"""
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mil_lib as K
import sa342_hull as H
import sa342_in as I
import sa342_paint as T
import uh1h as U

GA = "/mnt/project-files/gazown/ref/draw/dd_gazelle.gif"


def mats():
    m = U.mats("GZ_")

    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("GZ_" + n, c, r, mt, **k)
    od = (.048, .066, .027)
    m.update({"olive": f("Olive", od, .75), "sand": f("Brown", (.107, .069, .037), .75), "gear": f("Gear", (.030, .034, .022), .7), "rwr": f("Scope", (.020, .115, .035), .25), "gunm": f("GunMetal", (.020, .020, .021), .45, .5), "tube": f("Tube", (.055, .062, .030), .6), "blue": f("Blue", (.030, .070, .20), .6),
              "yel": f("Band", (.45, .32, .03), .6), "brown": f("BandBrown", (.10, .045, .02), .6), "fanb": f("FanBlade", (.24, .245, .25), .45, .3), "black_m": f("Plenum", (.020, .021, .020), .65), "frame": f("Frame", (.022, .023, .020), .6),
              "glass": S.glass_material("GZ_Glass", (.09, .12, .11), .22), "cloth": f("Cloth", (.060, .064, .060), .95), "strap": f("Strap", (.15, .15, .12), .9), "cabin": f("Cabin", (.13, .135, .13), .85), "quiltc": f("QuiltEdge", (.13, .135, .13), .85)})
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_gear, H.build_small, H.build_weapons, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "pdoor_L", "pdoor_R", "rdoor_L", "rdoor_R"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("SA342_Hull", "SA342_Door")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("GAZELLE", (0, 0, 0), size=1.0)
    if inside:
        I.build(b, root)
    assemble(b)
    return b


def decals(b):
    """Markings on strips a few millimetres off the skin, so each side reads the right way round."""
    for sd, nm in ((1, "R"), (-1, "L")):
        for k in ("army", "code"):
            _, (x0, x1), (y0, y1) = T.MARKS[k]

            def at(x, y, s, k=k):
                y = T.mark_y(k, x) + y
                return x, y, s * (H.POD.half(x, y) + .003)
            b.add("body", H.o.strip(b, k + nm, at, x0, x1, y0, y1, sd, 6))
        _, (x0, x1), (y0, y1) = T.MARKS["serial"]
        b.add("body", H.o.strip(b, "serial" + nm, lambda x, y, s: (x, y, s * (fin_half(x, y) + .003)), x0, x1, y0, y1, sd, 6))


def fin_half(x, y):
    """Half the fin's thickness, measured on the model."""
    fin = next(q for q in bpy.data.objects if q.name.startswith("SA342_Fin"))
    hit, p, _, _ = fin.ray_cast(H.D(x, y, 1.0), Vector((-1, 0, 0)))
    return p.x if hit else .05


def assemble(b):
    root, F, D = b.root, H.F, H.D
    _pivot = U._pivot
    K.join(b, "Gz_Body", ("body", "top", "gear"), root)
    K.join(b, "Gz_Glass", ("glass",), root)
    K.join(b, "Gz_Cockpit", ("pit",), root)
    K.join(b, "Gz_Sight", ("sight",), root)
    K.join(b, "Gz_Sight_Glass", ("sight_glass",), root)          # the game draws the reticle on it
    K.join(b, "Gz_Cabin", ("cabin",), root)
    K.join(b, "Gz_Bench", ("bench",), root)
    K.join(b, "Gz_Weapons", ("beam", "hot", "sneb", "gun"), root)
    if b.nodes.get("dgun"):
        K.join(b, "DoorGun_Seat", ("dgun",), b.gun_root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # clockwise seen from above, as the French build them
    spin = _pivot("Gz_Rotor", H.HUB, Vector((0, 0, 1)), root, .8)
    K.join(b, "Gz_MainRotor", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    fan = _pivot("Gz_Fenestron_Hub", H.FAN, Vector((1, 0, 0)), root, .3)
    K.join(b, "Gz_Fenestron", ("fan",), fan)
    S.clip(fan, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    for sd, nm in ((-1, "L"), (1, "R")):
        # front doors swing on their leading edge, rear ones on their trailing edge; each axis lies along its hinges
        for node, name, clip, lo, hi, a in (("pdoor_", "PilotDoor", "PilotDoor_%s_Open", (.848, .86), (.911, 1.17), 72), ("rdoor_", "RearDoor", "RearDoor_%s_Open", (2.392, .85), (2.392, 1.56), -78)):
            p, q = D(*H.on(*lo, sd, .010)), D(*H.on(*hi, sd, .010))
            pv = _pivot("Gz_%sHinge_%s" % (name, nm), p, (q - p).normalized(), root)
            K.join(b, "Gz_%s_%s" % (name, nm), (node + nm, node + nm + "_glass"), pv)
            S.clip(pv, clip % nm, [(1, 0.0), (61, math.radians(a) * sd)], index=2, interp='BEZIER')
    mz = S.empty("Gz_Cannon_Muzzle", b.gun_muzzle, root, .1)
    mz.rotation_euler = (math.radians(90), 0, 0)
    fl = [K.lathe("fls", [(.012, 0), (.040, -.05), (.030, -.11), (0, -.26)], b.gun_muzzle, F.dir(1, 0), b.m["flash"], 8, smooth=False, caps=False)]
    for k in range(4):
        t = math.radians(45 + 90 * k)
        u = Vector((math.cos(t), 0, math.sin(t)))
        fl.append(K.lathe("flt", [(.020, 0), (.012, .05), (0, .11)], b.gun_muzzle + Vector((0, .03, 0)), u + Vector((0, .6, 0)), b.m["flash"], 5, smooth=False, caps=False))
    b.add("flash", *fl)
    K.join(b, "Gz_Cannon_Flash", ("flash",), root)
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "Gz_Paint")


def _eye(b, to, lens=16, off=(0, 0, 0), side="R"):
    e = P.eye_of(b.pans[side]) + Vector(off)
    return e, e + Vector(to), lens


_G = ("Gz_Glass",)
_FL = ("Gz_Cannon_Flash", "DoorGun_Flash")
_DG = ("DoorGun",) + _FL          # the troop carrier
_TR = ("Gz_Bench", "Gz_RearDoor") + _FL          # the door-gun fit
VIEWS = {
    "f34": lambda b: ((-5.6, 7.6, 2.6), (0, -1.0, 1.35), 40, 1, _DG), "r34": lambda b: ((6, -11, 3), (0, -2.6, 1.3), 40, 1, _DG), "port": lambda b: ((-16, -2, 1.8), (0, -2, 1.6), 42, 1, _DG), "nose": lambda b: ((1.9, 5.2, 1.7), (0, 1.9, 1.2), 42, 1, _DG), "front": lambda b: ((0, 8, 1.4), (0, 1.9, 1.3), 60, 1, _DG),
    "open_l": lambda b: ((-4.2, 2.6, 1.9), (-.5, .9, 1.1), 38, 61, _DG), "open_r": lambda b: ((4.2, 2.6, 1.9), (.5, .9, 1.1), 38, 61, _DG), "open_b": lambda b: ((3.0, -1.2, 1.8), (.4, .7, 1.1), 40, 61, _DG), "tail": lambda b: ((-3, -9, 2.4), (0, -5.9, 1.8), 45, 1, _DG), "tailr": lambda b: ((3, -8.6, 2.4), (0, -5.9, 1.8), 45, 1, _DG), "eng": lambda b: ((-3, -3.4, 3.4), (0, -.9, 1.95), 50, 1, _DG),
    "wl": lambda b: ((-3.4, 2.6, 1.7), (-1, -.2, .9), 42, 1, _DG), "wr": lambda b: ((3.4, 2.6, 1.7), (1, -.2, .9), 42, 1, _DG), "roof": lambda b: ((-1.8, 3.2, 3.6), (0, 1, 1.8), 45, 1, _DG),
    "eye": lambda b: _eye(b, (0, 1, -.36)) + (1, _DG + _G + ("Gz_Pilot_R",)), "eye_l": lambda b: _eye(b, (-.75, 1, -.38)) + (1, _DG + _G + ("Gz_Pilot_R",)), "eye_dn": lambda b: _eye(b, (-.45, .7, -.9)) + (1, _DG + _G + ("Gz_Pilot_R",)), "eye_up": lambda b: _eye(b, (-.45, .8, .45)) + (1, _DG + _G + ("Gz_Pilot_R",)),
    "gun_eye": lambda b: _eye(b, (0, 1, -.3), side="L") + (1, _DG + _G + ("Gz_Pilot_L",)), "pit_back": lambda b: (H.D(1.75, 1.68, 0), H.D(.62, 1.10, .1), 18, 1, _DG + _G), "cab": lambda b: (H.D(1.5, 1.70, 0), H.D(2.4, 1.0, 0), 15, 1, _DG + _G), "cab_side": lambda b: ((3.2, .9, 1.7), (0, .7, 1.05), 45, 61, _DG + _G),
    "dgc": lambda b: ((3.0, .75, 1.35), (.3, .70, 1.05), 45, 1, _TR), "dgb": lambda b: ((3.0, 2.0, 1.9), (.3, .70, .8), 60, 1, _TR + ("Gz_PilotDoor",)), "dg": lambda b: ((4.2, 2.6, 1.9), (.5, .5, 1.1), 40, 1, _TR), "dg2": lambda b: ((-3.0, -.2, 2.1), (-.4, .6, 1.0), 40, 1, _TR), "dg3": lambda b: ((0, 5.5, 1.4), (0, .6, 1.1), 60, 1, _TR + ("Gz_Weapons",)),
}


def previews(b, out, views):
    for v in views:
        e, t, l, fr = VIEWS[v](b)[:4]
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


def export(b, path):
    S.export(path, b.root)
    K.write_dials(os.path.splitext(os.path.basename(path))[0], b, {"pMain": b.atlas.live, "pSub": b.atlas.live_sub})
    g = lambda v: tuple(round(x, 4) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    f, y0 = b.tv
    print("TV", g(f.p(0, y0, -.0105)), "n", g(f.n), "up", g(f.up), "GUNNER", g(P.eye_of(b.pans["L"])))
    print("HUB", g(H.HUB), "FAN", g(H.FAN), "EYE", g(P.eye_of(b.pans["R"])), "SIGHT", g(D(H.SIGHT[0] - .33, H.SIGHT[1] + .02, H.SIGHT[2] - .075)))
    print("SEATS", [g(D(I.BENCH_X, I.BENCH_Y - .42, s)) for s in I.BENCH_S], "FLOOR", H.FLOOR)
    print("HOT", [g(D(H.HOT_X[0], H.HOT_Y, s)) for s in H.HOT_S], "SNEB", g(D(*H.POD_AT)), "M621", g(b.gun_muzzle), "MAG", {k: g(v) for k, v in b.mounts.items()})
    K.stats(b.root)

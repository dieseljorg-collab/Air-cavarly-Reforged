"""Bo 105 PAH-1 (game id bo105), our own model: bo105_hull.py outside, bo105_in.py inside, bo105_paint.py the paint.
python tools/own/build.py bo105 --export models/bo105.glb"""
import math
import os

import bpy
from mathutils import Vector

import bo105_hull as H
import bo105_paint as T
import heli_lib as S
import heli_pit as P
import mil_lib as K
import uh1h as U


def mats():
    m = U.mats("BO_")

    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("BO_" + n, c, r, mt, **k)
    gr = (.052, .068, .038)
    m.update({"olive": f("Olive", gr, .75), "gear": f("Gear", (.020, .022, .020), .65), "gunm": f("GunMetal", (.020, .020, .021), .45, .5), "tube": f("Tube", (.070, .072, .036), .6), "blue": f("TubeCap", (.030, .034, .030), .6), "yel": f("Band", (.45, .32, .03), .6), "brown": f("BandBrown", (.10, .045, .02), .6),
              "frame": f("Frame", (.018, .019, .018), .6), "glass": S.glass_material("BO_Glass", (.09, .11, .11), .20), "tip": f("BladeTip", (.42, .10, .03), .6), "cloth": f("Cloth", (.050, .054, .046), .95), "strap": f("Strap", (.10, .11, .09), .9), "cabin": f("Cabin", (.115, .12, .118), .85), "quiltc": f("QuiltEdge", (.09, .094, .09), .85)})
    m["skin"] = S.material(K.SKIN, gr, .75)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_gear, H.build_small, H.build_weapons, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "pdoor_L", "pdoor_R", "sdoor_L", "sdoor_R"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("BO105_Hull", "BO105_Door")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    if inside and hasattr(T, "panels"):
        T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("BO105", (0, 0, 0), size=1.0)
    if inside:
        import bo105_in as I
        I.build(b, root)
    assemble(b)
    return b


def decals(b):
    """Markings on strips a few millimetres off the skin, so each side reads the right way round."""
    for sd, nm in ((1, "R"), (-1, "L")):
        for k in T.MARKS:
            (x0, x1), (y0, y1) = T.MARKS[k]
            b.add("body", H.o.strip(b, k + nm, lambda x, y, s, k=k: (x, T.mark_y(k, x) + y, s * (H.BOOM.half(x, T.mark_y(k, x) + y) + .003)), x0, x1, y0, y1, sd, 6))
        b.add("body", H.o.strip(b, "flag", lambda x, y, s: (x, y, s * 1.2965), 7.005, 7.215, 1.985, 2.125, sd, 1))


def assemble(b):
    root, D = b.root, H.D
    K.join(b, "Bo_Body", ("body", "top", "gear"), root)
    K.join(b, "Bo_Glass", ("glass",), root)
    K.join(b, "Bo_Cockpit", ("pit",), root)
    K.join(b, "Bo_PitPanel", ("panel",), root)          # hidden while the full cockpit shows
    K.join(b, "Bo_Cabin", ("cabin",), root)
    K.join(b, "Bo_Weapons", ("beam", "hot"), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    spin = U._pivot("Bo_Rotor", H.HUB, H.MAST, root, .8)
    K.join(b, "Bo_MainRotor", ("rotor",), spin)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    tail = U._pivot("Bo_TailRotor_Hub", H.TR_HUB, Vector((-1, 0, 0)), root, .3)
    K.join(b, "Bo_TailRotor", ("tailrotor",), tail)
    S.clip(tail, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    for sd, nm in ((-1, "L"), (1, "R")):
        p, q = D(*H.on(.915, .900, sd, .010)), D(*H.on(.938, 1.300, sd, .010))
        pv = U._pivot("Bo_PilotDoorHinge_" + nm, p, (q - p).normalized(), root)
        K.join(b, "Bo_PilotDoor_" + nm, ("pdoor_" + nm, "pdoor_%s_glass" % nm), pv)
        S.clip(pv, "PilotDoor_%s_Open" % nm, [(1, 0.0), (61, math.radians(74) * sd)], index=2, interp='BEZIER')
        # the rear door comes out a hand's breadth and runs straight aft along the flank
        x, y = 1.83, 1.30
        h = H.POD.half(x, y)
        slide = S.empty("Bo_DoorSlide_" + nm, D(x, y, sd * h), root, .2)
        K.join(b, "Bo_CabinDoor_" + nm, ("sdoor_" + nm, "sdoor_%s_glass" % nm), slide)
        S.clip(slide, "CabinDoor_%s_Open" % nm, [(f, tuple(D(x + dx, y, sd * (h + e)))) for f, dx, e in ((1, 0, 0), (9, .02, .070), (61, .655, .070))], path="location", interp='BEZIER')
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "Bo_Paint")


def _eye(b, to, lens=16, off=(0, 0, 0), side="R"):
    e = P.eye_of(b.pans[side]) + Vector(off)
    return e, e + Vector(to), lens


_G, _P = ("Bo_Glass",), ("Bo_Glass", "Bo_Pilot_R")
VIEWS = {
    "f34": lambda b: ((-5.6, 7.6, 2.4), (0, -1.0, 1.35), 38, 1, ()), "r34": lambda b: ((6, -11, 3), (0, -2.6, 1.3), 40, 1, ()), "port": lambda b: ((-16, -2, 1.8), (0, -2, 1.6), 42, 1, ()), "stbd": lambda b: ((16, -2, 1.8), (0, -2, 1.6), 42, 1, ()), "nose": lambda b: ((-2.2, 5.6, 1.7), (0, 1.7, 1.2), 42, 1, ()), "front": lambda b: ((0, 11, 1.5), (0, 1.9, 1.35), 60, 1, ()),
    "p1m": lambda b: ((-3.7, 5.4, 1.75), (-.35, .6, 1.35), 30, 1, ("Bo_Weapons",)), "mg": lambda b: ((-19, 9.0, 2.4), (0, -2, 1.6), 55, 1, ("Bo_Weapons",)),
    "open_l": lambda b: ((-4.6, 2.2, 1.9), (-.5, .9, 1.1), 36, 61, ()), "open_r": lambda b: ((4.6, 2.2, 1.9), (.5, .9, 1.1), 36, 61, ()), "mid_r": lambda b: ((4.2, .6, 1.9), (.5, .7, 1.1), 36, 12, ()), "tail": lambda b: ((-3, -9, 2.6), (0, -5.6, 2.2), 45, 1, ()), "tailr": lambda b: ((3, -8.6, 2.6), (0, -5.6, 2.2), 45, 1, ()), "eng": lambda b: ((-2.6, -3.2, 3.3), (0, -.7, 2.1), 50, 1, ()), "engr": lambda b: ((2.4, 1.8, 3.1), (0, .1, 2.2), 45, 1, ()),
    "wl": lambda b: ((-3.8, 2.6, 1.7), (-1.2, -.3, 1.0), 42, 1, ()), "wr": lambda b: ((3.8, -3.0, 1.7), (1.2, -.3, 1.0), 42, 1, ()), "roof": lambda b: ((-1.9, 3.4, 3.4), (0, .8, 2.1), 45, 1, ()), "hub": lambda b: ((1.7, 1.3, 3.5), (0, 0, 2.75), 45, 1, ()), "belly": lambda b: ((-2.6, 4, -2.2), (0, -.3, .6), 36, 1, ()), "clam": lambda b: ((-2.4, -4.6, 1.0), (0, -1.5, 1.2), 42, 1, ()),
    "eye": lambda b: _eye(b, (0, 1, -.36)) + (1, _P), "eye_l": lambda b: _eye(b, (-.75, 1, -.38)) + (1, _P), "eye_dn": lambda b: _eye(b, (-.45, .7, -.9)) + (1, _P), "eye_up": lambda b: _eye(b, (-.45, .8, .45)) + (1, _P), "gun_eye": lambda b: _eye(b, (0, 1, -.3), side="L") + (1, _G + ("Bo_Pilot_L",)),
    "lap": lambda b: ((-.05, 1.75, 1.62), (-.415, 1.36, 1.08), 26, 1, _G), "lap_r": lambda b: ((.75, 1.95, 1.50), (.415, 1.36, 1.08), 26, 1, _G), "lapf": lambda b: ((-.38, 2.15, 1.40), (-.415, 1.36, 1.10), 26, 1, _G),
    "ceil": lambda b: (H.D(1.35, 1.55, .30), H.D(1.0, 1.90, .10), 18, 1, _P), "ceil_o": lambda b: ((1.6, 3.2, 3.0), (.1, 1.5, 1.95), 45, 1, ()),
    "pit_back": lambda b: (H.D(1.95, 1.75, 0), H.D(.62, 1.10, .1), 18, 1, _G), "cab": lambda b: (H.D(1.45, 1.80, 0), H.D(2.4, 1.0, 0), 15, 1, _G), "cab_side": lambda b: ((3.2, .9, 1.7), (0, 1.0, 1.15), 45, 61, _G), "pah": lambda b: (H.D(1.05, 1.75, -.62), H.D(.55, 1.15, .15), 26, 61, _G + ("Bo_Pilot",)),
}


def previews(b, out, views):
    for v in views:
        e, t, l, fr = VIEWS[v](b)[:4]
        bpy.context.scene.frame_set(fr)
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


def export(b, path):
    S.export(path, b.root)
    K.write_dials(os.path.splitext(os.path.basename(path))[0], b, {"pMain": b.atlas.live})
    g = lambda v: tuple(round(x, 4) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("HUB", g(H.HUB), "TAIL", g(H.TR_HUB), "EYE", g(P.eye_of(b.pans["R"])), "GUNNER", g(P.eye_of(b.pans["L"])), "SIGHT", g(D(H.SIGHT[0] - .33, H.SIGHT[1] + .02, H.SIGHT[2])))
    print("HOT", [g(D(H.HOT_X[0], y, s)) for s, y in H.HOT], "FLOOR", H.FLOOR)
    K.stats(b.root)

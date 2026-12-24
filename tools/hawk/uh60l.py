"""UH-60L Black Hawk (game id uh60), our own model: uh60_hull.py outside, uh60_in.py inside,
uh60_paint.py the paint. python tools/hawk/build.py uh60l --export models/uh60.glb"""
import math
import os

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P
import mil_lib as K
import uh60_hull as H
import uh60_in as I
import uh60_paint as T

REF = "/mnt/project-files/uh60own/ref/"


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("U60_" + n, c, r, mt, **k)
    od = (.069, .069, .045)
    m = {
        "olive": f("Olive", od, .78), "frame": f("Frame", (.050, .050, .034), .7), "edge": f("Edge", (.16, .16, .12), .7),
        "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.010, .010, .010), .9), "duct": f("Duct", (.035, .035, .033), .7, .3),
        "steel": f("Steel", (.20, .20, .20), .4, .7), "steel_d": f("SteelDark", (.050, .050, .046), .55, .4), "chrome": f("Chrome", (.6, .6, .6), .2, .9),
        "exhaust": f("Exhaust", (.060, .048, .040), .7, .5), "tyre": f("Tyre", (.022, .022, .022), .9), "radome": f("Radome", (.16, .16, .12), .6),
        "cabin": f("Cabin", (.105, .115, .112), .8), "lens": f("Lens", (.012, .016, .03), .12, .3), "lens_red": f("Ircm", (.030, .031, .030), .35, .4),
        "lamp": f("Lamp", (.55, .55, .5), .15, .5), "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25),
        "blade": f("Blade", (.026, .027, .026), .65), "blade_t": f("BladeT", (.045, .047, .042), .6),
        "glass": S.glass_material("UH60_Glass", (.07, .09, .09), .30),
    }
    m.update({k: v for k, v in P.mats(soviet=False).items() if k not in m})
    m.update({"pit": f("Pit", (.045, .047, .050), .75), "pdark": f("PitDark", (.016, .017, .018), .65), "hood": f("Hood", (.020, .021, .022), .9), "pgrey": f("PitGrey", (.13, .14, .14), .7),
              "pmetal": f("PitMetal", (.30, .31, .31), .45, .6), "pred": f("PitRed", (.42, .03, .02), .5), "fleece": f("Fleece", (.33, .27, .22), .95), "cloth": f("Cloth", (.075, .083, .080), .92), "white": f("White", (.7, .7, .68), .7)})
    m["strap"] = f("Strap", (.024, .025, .026), .8)
    m["skin"] = S.material(K.SKIN, od, .75)
    return m


def build(inside=True):
    S.reset()
    guns = I.load_guns() if inside else None
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_tail, H.build_gear, H.build_small, H.build_rotors):
        f(b)
    S.delete([b.solid])
    for n in ("body", "pdoor_L", "pdoor_R", "cdoor_L", "cdoor_R"):
        for o in b.nodes[n]:
            if any(x and x.name == K.SKIN for x in o.data.materials):
                K.loft_normals(o, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("UH60", (0, 0, 0), size=1.0)
    if inside:
        I.lining(b)
        I.cockpit(b)
        I.cabin(b)
        I.crew(b, root)
        I.place_guns(b, guns, root)
    I.fries(b, root)
    assemble(b)
    return b


def fin_half(x, y):
    """Half the fin's thickness where the serial stands (sections as in H.build_tail), and 5 mm."""
    k = (y - 1.90) / .56
    le, te = 13.30 + .50 * k, 14.35 + .42 * k
    t = (x - le) / (te - le)
    return 5 * (.2969 * math.sqrt(t) - .1260 * t - .3516 * t * t + .2843 * t ** 3 - .1036 * t ** 4) * .284 + .005


def decals(b):
    """Markings lying 3 mm off the skin, readable on both sides."""
    a = b.atlas

    def strip(region, at, x0, x1, y0, y1, sd, n):
        r = a.regions[region]
        w, h = r["w"] / r["ppm"], r["h"] / r["ppm"]
        vs, fs, uv = [], [], []
        for i in range(n + 1):
            for j in range(3):
                x, y = x0 + (x1 - x0) * i / n, (y0 if j == 0 else y1 if j == 2 else (y0 + y1) / 2)
                vs.append(H.D(*at(x, y, sd)))
                uv.append(a.uv(region, w * (i / n if sd < 0 else 1 - i / n), h * j / 2))
        for i in range(n):
            for j in range(2):
                fs.append((i * 3 + j, i * 3 + j + 1, i * 3 + j + 4, i * 3 + j + 3))
        ob = S.mesh_object("decal", vs, fs, b.m["skin"], True)
        if ob.data.polygons[0].normal.x * sd < 0:
            ob.data.flip_normals()
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            uvl.data[l.index].uv = uv[l.vertex_index]
        return ob
    for sd, nm in ((1, "R"), (-1, "L")):
        _, (x0, x1), (y0, y1) = T.MARKS["army"]
        b.add("body", strip("army" + nm, lambda x, y, s: H.on(x, y, s, .003), x0, x1, y0, y1, sd, 8))
        _, (x0, x1), (y0, y1) = T.MARKS["serial"]
        b.add("fin", strip("serial" + nm, lambda x, y, s: (x, y, s * fin_half(x, y)), x0, x1, y0, y1, sd, 6))


def assemble(b):
    root = b.root
    rot = S.axis_empty("UH60_Rotor", H.HUB, H.MAST, root, 1.0)
    spin = S.empty("UH60_Rotor_Spin", H.HUB, rot, .8)
    thub = S.axis_empty("UH60_TailRotor_Hub", b.tail_hub, H.TAX, root, .5)
    tspin = S.empty("UH60_TailRotor_Spin", b.tail_hub, thub, .4)
    for e in (spin, tspin):                       # lie along the tilted axes
        e.matrix_parent_inverse.identity()
        e.location, e.rotation_euler = (0, 0, 0), (0, 0, 0)
    bpy.context.view_layer.update()
    K.join(b, "UH60_Body", ("body", "top", "fin", "stab"), root)
    K.join(b, "UH60_Glass", ("glass",), root)
    K.join(b, "UH60_Cockpit", ("pit",), root)
    K.join(b, "UH60_PitPanel", ("panel",), root)
    K.join(b, "UH60_Cabin", ("cabin",), root)
    K.join(b, "UH60_MainRotor", ("rotor",), spin)
    K.join(b, "UH60_TailRotor", ("tail",), tspin)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # the main rotor turns anticlockwise from above, 4 turns a clip; the tail rotor 4.6 times faster, its
    # lower blade going aft... top blade forward seen from starboard
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 4 * 2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, 4 * 4.6 * 2 * math.pi)], index=2)
    aft = H.F.dir(1, 0) * (H.CDOOR_X[1] - H.CDOOR_X[0] + .03)
    for sg, nm in ((-1, "L"), (1, "R")):
        d = K.join(b, "UH60_CabinDoor_" + nm, ("cdoor_" + nm, "cdoor_glass_" + nm), root)
        p0 = d.location.copy()
        out = Vector((sg * .085, 0, 0))
        S.clip(d, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (12, tuple(p0 + out + aft * .04)), (61, tuple(p0 + out + aft))], path="location", interp='BEZIER')
        hx = H.D(1.15, .75, sg * (H.POD.half(1.15, .67) + .012))
        fr = S.axis_empty("UH60_CockpitDoorFrame_" + nm, hx, H.F.dir(0, 1), root, .2)
        piv = S.empty("UH60_CockpitDoorHinge_" + nm, hx, fr, .1)
        piv.matrix_parent_inverse.identity()
        piv.location, piv.rotation_euler = (0, 0, 0), (0, 0, 0)
        bpy.context.view_layer.update()
        K.join(b, "UH60_CockpitDoor_" + nm, ("pdoor_" + nm, "pdoor_glass_" + nm), piv)
        S.clip(piv, "CockpitDoor_%s_Open" % nm, [(1, 0.0), (61, math.radians(68) * sg)], index=2, interp='BEZIER')
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "UH60_Paint")


def _eye(b, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans["R"]) + Vector(off)
    return e, e + Vector(to), lens


_G = ("UH60_Glass", "UH60_Pilot_R")
_O = ("UH60_Glass",)
VIEWS = {
    "f34": lambda b: ((-7, 10, 3.2), (0, -1.5, 2.0), 40, 1, ()), "r34": lambda b: ((9, -14, 4.5), (0, -3, 2.1), 42, 1, ()), "port": lambda b: ((-16, -2.5, 2.4), (0, -2.5, 2.2), 34, 1, ()), "stbd": lambda b: ((13, 2, 2.4), (0, -1.5, 2.0), 36, 1, ()),
    "nose": lambda b: ((-3.2, 8, 2.4), (0, 3.4, 1.7), 45, 1, ()), "nose_lo": lambda b: ((-3.5, 9, 1.2), (0, 3.4, 1.4), 45, 1, ()), "eng": lambda b: ((-4, 3.6, 3.6), (-.8, .2, 2.7), 50, 1, ()), "hirss": lambda b: ((-4.2, -5, 3.2), (-.9, -2, 2.7), 50, 1, ()),
    "hub": lambda b: ((-2.6, 2.6, 4.9), (0, 0, 3.6), 50, 1, ()), "tail": lambda b: ((4.5, -12.5, 5), (0, -10, 3.6), 45, 1, ()), "tailp": lambda b: ((-4.5, -11.5, 3), (0, -9.2, 2.5), 45, 1, ()), "gear": lambda b: ((-4, 3.8, 1.0), (-1.1, 1.4, 1), 45, 1, ()),
    "open": lambda b: ((-6, 4.5, 2.4), (-.8, 1.2, 1.5), 42, 61, _O), "open_r": lambda b: ((6, 4.5, 2.4), (.8, 1.2, 1.5), 42, 61, _O), "door": lambda b: ((-4.2, .2, 1.7), (0, 0, 1.5), 32, 61, _O),
    "eye": lambda b: _eye(b, (0, 1, -.30)) + (1, _G), "eye_l": lambda b: _eye(b, (-.75, 1, -.38)) + (1, _G), "eye_dn": lambda b: _eye(b, (-.55, .7, -.9)) + (1, _G), "eye_up": lambda b: _eye(b, (-.55, .8, .75)) + (1, _G), "eye_side": lambda b: _eye(b, (1, .35, -.3)) + (1, _G),
    "pit_back": lambda b: (H.D(2.15, 1.25, 0), H.D(1.0, .75, 0), 17, 1, _O), "pit_rear": lambda b: (H.D(.95, 1.35, 0), H.D(2.4, .7, 0), 16, 1, _O + ("UH60_Body",)),
    "cab_aft": lambda b: (H.D(2.9, 1.35, 0), H.D(6.2, .8, 0), 17, 1, _O), "cab_fwd": lambda b: (H.D(6.0, 1.35, 0), H.D(2.4, .85, 0), 17, 1, _O), "gunner": lambda b: (H.D(3.9, 1.3, .55), H.D(2.95, .8, -.8), 20, 1, _O),
    "pil": lambda b: ((3.4, 4.6, 2.2), (.55, 2.9, 1.5), 40, 1, _O + ("UH60_Body", "UH60_CockpitDoor")), "gunout": lambda b: ((-4.2, 3.6, 2.0), (-1.1, 1.5, 1.5), 50, 1, ()),
}


def overlay(out, kind):
    sheet, box_, org = {"side": ("dd_081.jpg", (280, 180, 2900, 980), (366, 790)), "plan": ("dd_081.jpg", (280, 1300, 2900, 2187), (366, 1772.5)), "front": ("dd_091.jpg", (100, 850, 900, 1560), (480, 1438))}[kind]
    K.overlay(H.F, REF + sheet, os.path.join(out, "o_%s.png" % kind), box_, org, 161.7, kind)


def previews(b, out, views):
    for v in views:
        if v in ("side", "front", "plan"):
            overlay(out, v)
            continue
        e, t, l = VIEWS[v](b)[:3]
        for o in bpy.data.objects:
            if "Flash" in o.name:
                o.hide_render = True
        K.beauty(os.path.join(out, v + ".png"), e, t, l)


DIALS = {"pMain": {0: "airspeed", 1: "attitude", 2: "radalt", 3: "heading", 4: "altitude", 5: "vsi", 6: "clock", 11: "clock", 12: "airspeed", 13: "attitude", 14: "heading", 15: "radalt", 16: "altitude", 17: "vsi"}}


def export(b, path):
    S.export(path, b.root)
    print([(i, tuple(round(x, 3) for x in d[:3])) for i, d in enumerate(b.atlas.dials["pMain"])])
    K.write_dials("uh60", b, DIALS)
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))      # noqa: E731
    print("HUB", g(H.HUB), "TAIL", g(b.tail_hub), "EYE", g(P.eye_of(b.pans["R"])), "FLOOR", g(H.D(4.6, I.CAB_Y, 0)))
    for x in (I.ROW_AFT, I.ROW_FWD):
        print("SEAT", [g(H.D(x, I.PAN_Y, s)) for s in I.ROW_S])
    print("WHEEL", g(H.D(*H.WHEEL)), g(H.D(12.32, -.212, 0)), "ROPE", {k: g(v) for k, v in b.ropes.items()}, "GUN", {k: g(v) for k, v in b.mounts.items()}, "NOSE", g(H.D(0, .53, 0)), "END", g(H.D(15.33, 3.27, 0)))
    K.stats(b.root)

"""C-130H Hercules (game id c130), the U.S. Air Force's tactical airlifter, our own model: c130h_hull.py outside,
c130h_in.py inside, c130h_paint.py the paint. python tools/own/build.py c130h --export models/c130.glb"""
import math
import os

import bpy
from mathutils import Vector

import c130h_hull as H
import c130h_in as I
import c130h_paint as T
import heli_lib as S
import heli_pit as P
import mil_lib as K

DRAW = "/mnt/project-files/transports/ref/draw/lockheed-c-130j-hercules-ii.gif"


def mats():
    def f(n, c, r=.7, mt=0.0, **k):
        return S.material("H130_" + n, c, r, mt, **k)
    od = (.066, .078, .052)
    m = {
        "olive": f("Olive", od, .78), "frame": f("Frame", (.040, .042, .036), .7), "edge": f("Edge", (.19, .22, .15), .7), "ramp": f("Ramp", (.21, .22, .21), .65), "mesh": f("Mesh", (.022, .022, .020), .85), "hub": f("Hub", (.020, .020, .021), .55),
        "rubber": f("Rubber", (.018, .018, .018), .8), "black": f("Black", (.010, .010, .010), .9), "duct": f("Duct", (.050, .050, .048), .7, .3), "pipe": f("Lip", (.42, .42, .41), .35, .7),
        "steel": f("Steel", (.20, .20, .20), .4, .7), "steel_d": f("SteelDark", (.050, .050, .046), .55, .4), "chrome": f("Chrome", (.6, .6, .6), .2, .9),
        "exhaust": f("Exhaust", (.060, .050, .042), .7, .5), "tyre": f("Tyre", (.022, .022, .022), .9),
        "cabin": f("Cabin", (.20, .22, .17), .8), "lamp": f("Lamp", (.55, .55, .5), .15, .5), "red_lamp": f("RedLamp", (.45, .02, .015), .25), "green_lamp": f("GreenLamp", (.02, .30, .06), .25),
        "blade": f("Blade", (.022, .023, .023), .6), "cuff": f("Cuff", (.013, .013, .013), .8), "tip_y": f("TipYellow", (.52, .36, .03), .6), "glass": S.glass_material("C130_Glass", (.07, .09, .09), .30),
    }
    m.update({k: v for k, v in P.mats(soviet=False).items() if k not in m})
    m.update({"pit": f("Pit", (.055, .058, .060), .75), "pdark": f("PitDark", (.014, .015, .016), .65), "hood": f("Hood", (.022, .023, .025), .9), "pgrey": f("PitGrey", (.14, .15, .15), .7), "pmetal": f("PitMetal", (.34, .35, .35), .45, .6),
              "pred": f("PitRed", (.42, .03, .02), .5), "mesh_c": f("SeatCloth", (.10, .11, .10), .95), "cloth": f("Cloth", (.16, .18, .13), .92), "white": f("White", (.62, .63, .61), .55), "red": f("SeatRed", (.36, .035, .025), .85), "red2": f("SeatWeb", (.40, .045, .03), .85),
              "strap": f("Strap", (.30, .29, .22), .8), "prim": f("Primer", (.24, .28, .17), .7), "quiltc": f("QuiltEdge", (.17, .19, .15), .85), "scope": f("Scope", (.035, .085, .040), .25), "knob_w": f("KnobWhite", (.60, .60, .56), .4)})
    m["skin"] = S.material(K.SKIN, od, .72)
    return m


def build(inside=True):
    S.reset()
    b = H.Build(mats())
    for f in (H.build_pod, H.build_top, H.build_tail, H.build_gear, H.nose_well, H.build_small, H.build_props):
        f(b)
    S.delete([b.solid])
    for n in ("body", "door_L", "door_R", "crewdoor", "ramp", "rdoor", "ndoor_L", "ndoor_R"):
        for ob in b.nodes[n]:
            if ob.name.startswith(("C130_Hull", "C130_Door", "C130_Ramp", "C130_Rear", "C130_NDoor")):
                K.loft_normals(ob, H.F, H.POD)
    a = b.atlas = K.Atlas(T.PPM)
    T.layout(a)
    T.panels(a)
    T.skin_paint(a)
    T.unwrap_all(a, b)
    decals(b)
    root = b.root = S.empty("C130", (0, 0, 0), size=1.0)
    if inside:
        I.inside(b, root)
    b.nodes["body"] += b.nodes.pop("tail_", [])
    assemble(b)
    return b


def decals(b):
    hull = lambda x, y, s: (x, y, s * (H.POD.half(x, y) + .006))          # noqa: E731

    def fin_half(x, y, s):
        lo, hi, th = 22.9 + (y - 5.3) * .52, 28.9 - (y - 5.3) * .176, .68 - (y - 5.3) * .0714
        t = min(max((x - lo) / (hi - lo), 0), 1)
        q = 5 * (.2969 * math.sqrt(t) - .1260 * t - .3516 * t * t + .2843 * t ** 3 - .1036 * t ** 4)
        return x, y, s * (q * th + .012)
    at = {"hull": hull, "fin": fin_half}
    for sd, nm in ((1, "R"), (-1, "L")):
        for k, (rg, (x0, x1), (y0, y1)) in T.MARKS.items():
            b.add("body", H.o.strip(b, k + nm, at[rg], x0, x1, y0, y1, sd, 6, 5 if rg == "hull" else 1))
        b.add("body", H.o.strip(b, "flag", fin_half, 25.95, 26.75, 8.45, 8.90, sd, 2, 1))
    # upper wing
    for rg, sd, s0, s1, x0, x1 in (("wstar", -1, 13.2, 17.2, 11.75, 13.85), ("wusaf", 1, 12.6, 17.6, 12.0, 13.4)):
        r = b.atlas.regions[rg]
        vs, fs, uv = [], [], []
        n, k = 5, 7
        for i in range(n + 1):
            for j in range(k + 1):
                s, x = s0 + (s1 - s0) * i / n, x0 + (x1 - x0) * j / k
                le, te, th, ym = H.wing_at(s)
                t = (x - le) / (te - le)
                q = 5 * (.2969 * math.sqrt(t) - .1260 * t - .3516 * t * t + .2843 * t ** 3 - .1036 * t ** 4)
                vs.append(H.D(x, ym + .05 - .10 * t + q * th + .010, sd * s))
                u = i / n if sd > 0 else 1 - i / n
                uv.append(b.atlas.uv(rg, u * r["w"] / r["ppm"], (1 - j / k) * r["h"] / r["ppm"]))
        for i in range(n):
            for j in range(k):
                q = i * (k + 1) + j
                fs.append((q, q + 1, q + k + 2, q + k + 1))
        ob = S.mesh_object("decal", vs, fs, b.m["skin"], True)
        if ob.data.polygons[0].normal.z < 0:
            ob.data.flip_normals()
        uvl = ob.data.uv_layers.new(name="UVMap")
        for l in ob.data.loops:
            uvl.data[l.index].uv = uv[l.vertex_index]
        b.add("top", ob)


def _pivot(name, at, axis, parent, size=.2):
    """An axis empty and, inside it, the empty that turns about it."""
    fr = S.axis_empty(name + "_Axis", at, axis, parent, size)
    pv = S.empty(name, at, fr, size)
    pv.matrix_parent_inverse.identity()
    pv.location, pv.rotation_euler = (0, 0, 0), (0, 0, 0)
    bpy.context.view_layer.update()
    return pv


def _swing(b, node, name, p0, p1, clip, keys, parent, moves):
    """A panel turning about the line p0-p1 (drawing frame); `moves` is a drawing-frame direction its trailing
    side goes for positive degrees, tested at a point aft of (or outboard of) the hinge."""
    a, c = H.D(*p0), H.D(*p1)
    ax = (c - a).normalized()
    probe, want = moves
    v = ax.cross(H.D(*probe) - a)
    sg = 1 if v.dot(H.F.dir(*want)) > 0 else -1
    pv = _pivot(name, a, ax, parent)
    K.join(b, name + "_Panel", node if isinstance(node, tuple) else (node,), pv)
    for cl, ks in ([(clip, keys)] if isinstance(clip, str) else clip):
        S.clip(pv, cl, [(f, math.radians(d) * sg) for f, d in ks], index=2, interp='LINEAR' if len(ks) < 3 else 'BEZIER')
    return pv


def assemble(b):
    root, F, D = b.root, H.F, H.D
    K.join(b, "C130_Body", ("body", "top"), root)
    K.join(b, "C130_Glass", ("glass",), root)
    K.join(b, "C130_Cockpit", ("pit",), root)
    K.join(b, "C130_PitPanel", ("panel",), root)
    K.join(b, "C130_Cabin", ("cabin",), root)
    K.join(b, "C130_Seats", ("seats",), root)
    K.join(b, "C130_SeatsStowed", ("stowed",), root)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # propellers: clockwise seen from behind, all four
    ax = F.dir(1, 0)
    top = ax.cross(F.dir(0, 1))
    sg = 1 if top.x * F.dir(0, 0, 1).x > 0 else -1
    for i, (s, y) in enumerate(H.PROPS):
        spin = _pivot("C130_Prop%d_Spin" % (i + 1), D(H.XP, y, s), ax, root, .8)
        K.join(b, "C130_Prop%d" % (i + 1), ("prop%d" % (i + 1),), spin)
        K.join(b, "C130_Prop%d_Blades" % (i + 1), ("blades%d" % (i + 1),), spin)          # hidden by the game when they blur
        S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, sg * 2 * math.pi)], index=2)
    # flying controls: each clip runs from one stop (1) through neutral (31) to the other (61)
    for nm, sd in (("R", 1), ("L", -1)):
        for part, deg in (("flapi", 36), ("flapo", 36)):
            p0, p1 = b.hinges["%s_%s" % (part, nm)]
            low = lambda p, k=.34: (p[0], p[1] - k, p[2])          # noqa: E731   hinged below the wing, so they slide back as they drop
            _swing(b, "%s_%s" % (part, nm), "C130_%s_%s" % (part.capitalize(), nm), low(p0), low(p1), "Flaps_Down", [(1, 0), (61, deg)], root, ((p0[0] + 1, p0[1], p0[2]), (0, -1)))
        p0, p1 = b.hinges["ail_" + nm]
        _swing(b, "ail_" + nm, "C130_Aileron_" + nm, p0, p1, "Aileron", [(1, 20 * sd), (31, 0), (61, -20 * sd)], root, ((p0[0] + 1, p0[1], p0[2]), (0, -1)))
    # Aileron 1: stick hard left (right one down), 61: hard right. Elevator 1: stick forward (down), 61: back.
    _swing(b, "elev", "C130_Elevator", (H.ELE_X + .05, 3.98, -1), (H.ELE_X + .05, 3.98, 1), "Elevator", [(1, 15), (31, 0), (61, -30)], root, ((28, 3.98, 0), (0, -1)))
    _swing(b, "rudder", "C130_Rudder", (H.RUD_X + .05, 4.2, 0), (H.RUD_X + .05, 10.9, 0), "Rudder", [(1, -30), (31, 0), (61, 30)], root, ((28.5, 5, 0), (0, 0, 1)))
    # doors
    for sd, nm in ((-1, "L"), (1, "R")):          # paratroop doors: in off the frame, then up under the roof
        c = D(17.09, 1.33, sd * H.POD.half(17.09, 1.33))
        slide = S.empty("C130_DoorSlide_" + nm, c, root, .2)
        p0 = slide.location.copy()
        S.clip(slide, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (14, tuple(D(17.09, 1.36, sd * 1.86))), (61, tuple(D(17.09, 2.72, sd * 1.10)))], path="location", interp='BEZIER')
        piv = _pivot("C130_DoorTilt_" + nm, c, F.dir(1, 0), slide)
        K.join(b, "C130_CabinDoor_" + nm, ("door_" + nm, "door_%s_glass" % nm), piv)
        S.clip(piv, "CabinDoor_%s_Open" % nm, [(1, 0.0), (14, 0.0), (61, math.radians(58) * sd * b_sign(F))], index=2, interp='BEZIER')
    y0 = H.CDOOR[0][1]
    s0 = H.POD.half(4.67, y0)
    st = _pivot("C130_CrewDoor", D(4.67, y0, -s0), F.dir(1, 0), root)
    K.join(b, "C130_CrewDoorPanel", ("crewdoor",), st)
    S.clip(st, "CrewDoor_Open", [(1, 0.0), (61, math.radians(128) * b_sign(F))], index=2, interp='BEZIER')
    # the cargo door swings up into the tail first, then the ramp comes down: level at 38, on the ground at 61
    dn = -1 if (F.dir(1, 0).cross(F.dir(0, -1))).x < 0 else 1
    ud = _pivot("C130_RearDoor_Pivot", D(H.D_END[0] - .05, H.D_END[1] - .02), Vector((1, 0, 0)), root, .3)
    size = S.empty("C130_RearDoor_Size", D(H.D_END[0] - .05, H.D_END[1] - .02), ud, .2)
    q0 = size.scale.copy()
    S.clip(size, "Ramp_Open", [(1, tuple(q0)), (24, tuple(q0 * UP_SIZE)), (61, tuple(q0 * UP_SIZE))], path="scale", interp='BEZIER')
    K.join(b, "C130_RearDoorPanel", ("rdoor",), size)
    S.clip(ud, "Ramp_Open", [(1, 0.0), (28, dn * math.radians(UP_DEG)), (61, dn * math.radians(UP_DEG))], index=2, interp='BEZIER')
    rp = _pivot("C130_Ramp", D(*H.HINGE), Vector((1, 0, 0)), root, .4)
    K.join(b, "C130_RampDeck", ("ramp",), rp)
    S.clip(rp, "Ramp_Open", [(1, 0.0), (14, 0.0), (38, dn * math.radians(H.RAMP_LEVEL)), (61, dn * math.radians(H.RAMP_DEG))], index=2, interp='LINEAR')
    # undercarriage: main wheels straight up into the pods, the nose leg forward into the chin
    mg = S.empty("C130_MainGear", D(13, 0, 0), root, .3)
    K.join(b, "C130_MainGearLegs", ("mgear",), mg)
    p0 = mg.location.copy()
    S.clip(mg, "Gear_Up", [(1, tuple(p0)), (46, tuple(p0 + Vector((0, 0, .80)))), (61, tuple(p0 + Vector((0, 0, .80))))], path="location")
    ng = _pivot("C130_NoseGear", D(3.48, .72, 0), Vector((1, 0, 0)), root, .3)
    K.join(b, "C130_NoseGearLeg", ("ngear",), ng)
    fw = 1 if Vector((1, 0, 0)).cross(F.dir(0, -1)).dot(F.dir(-1, 0)) > 0 else -1
    S.clip(ng, "Gear_Up", [(1, 0.0), (46, fw * math.radians(-NOSE_UP)), (61, fw * math.radians(-NOSE_UP))], index=2)
    for nm, sd in (("L", -1), ("R", 1)):
        x0, x1, s0, s1 = H.BAY
        _swing(b, "gdoor_" + nm, "C130_MainDoor_" + nm, (x0, .03, sd * s0), (x1, .03, sd * s0), "Gear_Up", [(1, 90), (40, 90), (61, 0)], root, ((x0, .03, sd * s1), (0, 1)))
        y = [H.belly(x, .46) for x in (2.51, 4.11)]
        _swing(b, "ndoor_" + nm, "C130_NoseDoor_" + nm, (2.51, y[0], sd * .46), (4.11, y[1], sd * .46), "Gear_Up", [(1, 92), (40, 92), (61, 0)], root, ((3.3, y[0], 0), (0, -1)))
    sc.frame_set(1)
    b.mat = K.finish_paint(b.atlas, root, "C130_Paint")


NOSE_UP = 84.0
UP_DEG, UP_SIZE = 30.0, .93


def b_sign(F):
    """Sign, about the aft axis, of the turn that lays a starboard door's head inboard and its foot out."""
    out = F.dir(1, 0).cross(F.dir(0, -1))
    return 1 if out.x > 0 else -1


def _eye(b, to, lens=16, off=(0, 0, 0)):
    e = P.eye_of(b.pans["L"]) + Vector(off)
    return e, e + Vector(to), lens


_O = ("C130_Glass",)
_G = ("C130_Glass", "C130_Pilot_L")
_ = lambda e, t, l, f=1, h=(): (lambda b: (e, t, l, f, h))          # noqa: E731
VIEWS = {
    "f34": _((19, 24, 6), (0, -1, 3), 38), "fl": _((-14, 24, 2.5), (0, 0, 3), 38), "r34": _((-18, -30, 8), (0, -5, 3.5), 38), "port": _((-46, -2, 4), (0, -2, 4.5), 40), "nose": _((-6, 19, 3), (0, 10.5, 2.8), 45), "nosef": _((1.5, 20, 3.2), (0, 11, 2.7), 50),
    "front": _((0, 42, 3), (0, 0, 4), 45), "low": _((11, 17, .8), (0, 0, 2.5), 38), "rear": _((5, -32, 3), (0, -8, 4), 40), "tail": _((-12, -27, 9), (0, -12, 6), 40), "top": _((0, -3, 60), (0, -3, 3), 50),
    "eng": _((9.6, 8.6, 3.0), (6.2, 2.6, 4.0), 45), "engr": _((9, -5, 3.0), (6, 1, 4.0), 45), "engf": _((5.8, 9.4, 3.6), (5.1, 3.6, 4.0), 50), "hump": _((-6, 9, 9), (0, 0, 4.8), 45),
    "gear": _((6.5, 3.5, .9), (2.2, -.6, .7), 45), "gearf": _((-3.4, 13.4, 1.0), (0, 9.2, .8), 50), "gup": _((6.5, 3.5, .2), (2.0, -.6, 1.2), 45, 61), "gupf": _((-3.4, 13.4, .3), (0, 9.2, 1.0), 50, 61), "belly": _((9, 12, -7), (0, 0, 2), 36, 61),
    "flap": _((-12, -14, 6.5), (-6, -2, 4), 42, 61), "tailo": _((-7, -26, 6), (0, -14, 5.5), 45, 61), "crewd": _((-8, 9.5, 1.8), (-2, 7.8, 1.2), 45, 61, _O), "para": _((-7.5, -8, 2.2), (-1.8, -4.4, 1.8), 45, 61, _O),
    "ropen": _((5, -21, 2.6), (0, -7, 2.0), 38, 61), "ropen2": _((0, -18, 2.2), (0, 0, 2.0), 28, 61), "rlvl": _((6, -18, 2.6), (0, -8, 2.4), 38, 38), "rside": _((-11, -14, 2), (0, -8, 2), 42, 61),
    "eye": lambda b: _eye(b, (0, 1, -.30)) + (1, _G), "eye_r": lambda b: _eye(b, (.75, 1, -.38)) + (1, _G), "eye_dn": lambda b: _eye(b, (.55, .7, -.9)) + (1, _G), "eye_up": lambda b: _eye(b, (.55, .8, .75)) + (1, _G), "eye_far": lambda b: _eye(b, (0, 1, -.10)) + (1, _G), "eye_side": lambda b: _eye(b, (-1, .35, -.25)) + (1, _G),
    "crew": _(H.D(4.2, 3.2, .25), H.D(2.45, 2.3, -.45), 24, 1, _O), "crew2": _(H.D(2.25, 3.05, .1), H.D(2.9, 2.3, -.5), 18, 1, _O), "under": _(H.D(8.4, 1.6, .2), H.D(4.4, 1.2, -.5), 20, 61, _O), "wheels": _((7, 1, .3), (2.1, -.5, .4), 50),
    "pit_back": _(H.D(4.6, 3.3, 0), H.D(2.0, 2.5, 0), 17, 1, _O), "pit_rear": _(H.D(2.0, 3.2, 0), H.D(4.6, 2.4, 0), 16, 1, _O),
    "cab_aft": _(H.D(5.6, 2.3, 0), H.D(14, 1.3, 0), 17, 1, _O), "cab_fwd": _(H.D(16.5, 2.3, 0), H.D(5.2, 1.3, 0), 19, 1, _O), "tailin": _(H.D(14.0, 2.0, 0), H.D(21, 2.2, 0), 18, 1, _O), "tailin_o": _(H.D(14.0, 2.0, 0), H.D(21, 1.6, 0), 18, 61, _O),
}


def overlay(out, kind):
    box_, org = {"side": ((735, 0, 1945, 480), (747, 455.5)), "plan": ((30, 0, 1220, 1620), (44, 818))}[kind]
    K.overlay(H.F, DRAW, os.path.join(out, "o_%s.png" % kind), box_, org, 39.75, kind)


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
    K.write_dials("c130", b, {"pMain": b.atlas.live})
    g = lambda v: tuple(round(x, 3) for x in (v.x, v.z, -v.y))          # noqa: E731
    D = H.D
    print("PROPS", [g(D(H.XP, y, s)) for s, y in H.PROPS], "EYE", g(P.eye_of(b.pans["L"])), "FLOOR", g(D(5.3, H.FLOOR)), g(D(17.6, H.FLOOR)), "HINGE", g(D(*H.HINGE)))
    print("SEATS", [g(D(x, I.PAN_Y, I.HIP_S)) for x in I.SEATS_X])
    print("WHEELS", g(D(H.NOSE_W[0], H.GY, .29)), [g(D(x, H.GY, s)) for x, y, s in H.MAIN_W])
    K.stats(b.root)

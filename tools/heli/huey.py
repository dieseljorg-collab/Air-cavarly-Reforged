"""UH-1D Huey (replaces the game's UH-1B model; id uh1b) from "Bell UH-1D HUEY Vietnam 1st
Cavalry" by eiji-kun (https://www.cgtrader.com/designers/eiji-kun), CGTrader royalty free.
The licence does not allow publishing the model file: the built glb is kept ENCRYPTED in the
repo (tools/licensed_models.sh, assets/licensed/huey.glb.enc), like the Mi-2.

The source is a set of OBJs (main, doors, rotors, glass, arms) in large units, nose -Y: turned
round and scaled 8.7e-5 so blade tip to tail rotor tip is the real 17.4 m. Kept and animated:
both rotors, the sliding cabin doors and the hinged cockpit doors (the import's own). The
import's arms are left off; the game's M60 door-gun stations with their gunners and the XM-3
rocket pods come from the previous UH-1B model (our own geometry), fitted to this hull.

    python -I tools/heli/build.py huey /tmp/sk/huey/obj --export models/huey.glb --preview <dir>
"""
import glob
import math
import os

import bpy
from mathutils import Matrix, Vector

import heli_lib as S
import heli_ctl as C
import heli_pit as P

ID = "huey"
K = 8.7e-5
SRC_ORIGIN = (0.0, 0.0, -21.5)
OLD_GLB = "/home/user/air-cavarly-reforged/models/uh1b.glb"   # the previous UH-1B: M60 stations, gunners, XM-3 pods


SNAP_OBJECTS = ("HUEY_main",)        # build.py fit pass: the hull mesh

def G(p):
    return Vector((-(p[0] - SRC_ORIGIN[0]) * K, -(p[1] - SRC_ORIGIN[1]) * K, (p[2] - SRC_ORIGIN[2]) * K))


def _load(path):
    M = S.fit_matrix(180.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0))
    out = {}
    for f in sorted(glob.glob(os.path.join(path, "*.obj"))):
        name = os.path.splitext(os.path.basename(f))[0]
        if name in ("fly", "viet_arms"):
            continue
        before = set(bpy.data.objects)
        bpy.ops.wm.obj_import(filepath=f)
        new = [o for o in bpy.data.objects if o not in before]
        obs = [o for o in new if o.type == 'MESH']
        ob = S.join("HUEY_" + name, obs)
        ob.data.transform(M @ ob.matrix_world)
        ob.matrix_world = Matrix.Identity(4)
        out[name] = ob
    return out


def _gauges(main, root, m, info):
    """The import's instruments are plain white squares: put a real dial (bezel + gauge face) on
    each one and paint the square black behind it."""
    import bmesh
    me = main.data
    names = [mt.name if mt else "" for mt in me.materials]
    if "white" not in names:
        return
    wi = names.index("white")
    black = S.material("HUEY_GaugeBack", (0.02, 0.02, 0.02), 0.6)
    me.materials.append(black)
    bi = len(me.materials) - 1
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    mw = main.matrix_world
    rot = mw.to_3x3()
    seen, groups = set(), []
    for f in bm.faces:
        if f.index in seen or f.material_index != wi:
            continue
        c = mw @ f.calc_center_median()
        n = (rot @ f.normal).normalized()
        if not (abs(c.x) < 0.9 and 3.2 < c.y < 4.2 and 1.3 < c.z < 2.2 and n.y < -0.3):
            continue
        grp, st = [f], [f]
        seen.add(f.index)
        while st:
            a = st.pop()
            for e in a.edges:
                for g in e.link_faces:
                    if g.index not in seen and g.material_index == wi:
                        seen.add(g.index)
                        grp.append(g)
                        st.append(g)
        groups.append(grp)
    parts, dials = [], []
    for k, grp in enumerate(groups):
        area = sum(f.calc_area() for f in grp)
        if area < 0.0008:
            continue
        c = sum((mw @ f.calc_center_median() for f in grp), Vector()) / len(grp)
        n = sum((rot @ f.normal for f in grp), Vector()).normalized()
        tilt = math.asin(max(-1.0, min(1.0, n.z)))
        fwd = Vector((-n.x, -n.y, 0.0)).normalized()
        face = P.Face(c, tilt, math.atan2(fwd.x, fwd.y))
        r = 0.46 * math.sqrt(area)
        p, d = P.gauge("HUEY_Gauge%d" % k, face, 0.0, 0.0, r, m, 0.001)
        parts += p
        dials.append(d)
        for f in grp:
            f.material_index = bi
    # the instrument cases (grey blocks round the squares) black too, like the real panel
    gi = names.index("gray") if "gray" in names else -1
    for f in bm.faces:
        if f.material_index in (wi, gi):
            c = mw @ f.calc_center_median()
            if abs(c.x) < 0.95 and 3.0 < c.y < 4.4 and 1.2 < c.z < 2.3:
                f.material_index = bi
    bm.to_mesh(me)
    bm.free()
    info["gauges"] = len(dials)
    if parts:
        S.parent_keep(S.join("HUEY_GaugeBezels", parts), root)
        S.parent_keep(S.join("HUEY_GaugeDials", dials), root)


def build(src_path, old_glb=None):
    S.reset()
    old = _load_old(old_glb or OLD_GLB)
    src = _load(src_path)
    info = {"K": K}
    root = S.empty("HUEY", (0, 0, 0), size=1.0)
    glass = src["grass"]
    glass.name = "HUEY_Glass"
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("HUEY_Glass", (0.10, 0.14, 0.13), 0.26))
    S.matte([o for o in src.values() if o is not glass])
    for o in src.values():
        S.parent_keep(o, root)
    info["objs"] = {o.name: [tuple(round(x, 2) for x in v) for v in S.bbox(o)] for o in src.values()}
    # main rotor: the head + blades
    head, blades = src["prop_main"], src["prop_ground"]
    rot = S.join("HUEY_MainRotor", [blades, head])
    vs = S.verts_world(rot)
    hb = S.bbox(S.verts_world(S.obj("HUEY_MainRotor")))
    near = [v for v in vs if math.hypot(v.x, v.y) < 0.25]
    hz = max(v.z for v in near) - 0.15
    cx = sum(v.x for v in near) / len(near)
    cy = sum(v.y for v in near) / len(near)
    info["hub"] = (round(cx, 3), round(cy, 3), round(hz, 3))
    info["main_r"] = round(max(math.hypot(v.x - cx, v.y - cy) for v in vs), 2)
    base = S.empty("HUEY_Rotor", (cx, cy, hz), root, 0.8)
    spin = S.empty("HUEY_Rotor_Spin", (cx, cy, hz), base, 0.6)
    S.parent_keep(rot, spin)
    tail = src["sub_prop"]
    tail.name = "HUEY_TailRotor"
    tv = S.verts_world(tail)
    tmn, tmx = S.bbox(tv)
    th = (tmn + tmx) * 0.5
    info["tail_hub"] = tuple(round(x, 3) for x in th)
    info["tail_r"] = round(max(math.hypot(v.y - th.y, v.z - th.z) for v in tv), 2)
    tb = S.empty("HUEY_TailRotor_Hub", th, root, 0.3)
    tspin = S.empty("HUEY_TailRotor_Spin", th, tb, 0.25)
    S.parent_keep(tail, tspin)
    # doors: cabin doors slide aft, cockpit doors hinge at their front edge
    doors = {}
    for nm, key in (("CabinDoor", "side_door_l"), ("CabinDoor", "side_door_r"), ("PilotDoor", "pilot_door"), ("PilotDoor", "co_pilot_door")):
        d = src[key]
        b = S.bbox(d)
        side = "L" if (b[0].x + b[1].x) < 0 else "R"
        d.name = "HUEY_%s_%s" % (nm, side)
        _door_paint(d, glass, src["main"])
        doors[(nm, side)] = d
        info[d.name] = [tuple(round(x, 2) for x in v) for v in b]
    info["main_bbox"] = [tuple(round(x, 2) for x in v) for v in S.bbox(src["main"])]
    _fit_old(root, old, info)
    m = P.mats(soviet=False)
    _gauges(src["main"], root, m, info)
    C.deck("HUEY", root, m, tuple(zip(("HUEY_Pilot_R", "HUEY_Pilot_L"), PILOT_SEATS)), CONTROLS)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]))
    for k in ("L", "R"):
        o = bpy.data.objects.get("DoorGun_Mount_" + k)
        if o:
            info["mount_" + k] = tuple(round(x, 3) for x in o.matrix_world.translation)
    _clips(doors, spin, tspin)
    return root, info


def _door_paint(d, glass, main):
    """The door OBJs carry their window panes as an opaque grey (mat1) and their inner skin as
    near-black (mat15). Panes get the canopy glass, the inner skin the cabin's own interior
    paint, so the doors read right from the cockpit."""
    inside = next((m for m in main.data.materials if m and m.name.split(".")[0] == "inside"), None)
    for i, m in enumerate(d.data.materials):
        if m is None:
            continue
        base = m.name.split(".")[0]
        if base == "mat1":
            d.data.materials[i] = glass.data.materials[0]
        elif base == "mat15" and inside is not None:
            d.data.materials[i] = inside


def _load_old(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    keep_names = ("DoorGun_Mount_", "DoorGunner_Rig_", "UH_XM3_")
    top = {}
    for o in new:
        if any(o.name.startswith(k) for k in keep_names) and (o.parent is None or not any(o.parent.name.startswith(k) for k in keep_names)):
            S.parent_keep(o, None)
            top[o.name] = o
    keep = set(top.values())
    for t in top.values():
        keep |= set(t.children_recursive)
    for o in new:
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    for o in keep:
        if o.animation_data:
            o.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    return top


GUN_SHIFT = Vector((0.0, -1.6, 0.12))    # M60 stations: back to the gunners' wells by the transmission
POD_SHIFT = Vector((0.0, 0.0, 0.12))
WIDEN = {"gun": 0.25, "pod": 0.15}        # the D's cabin is wider than the old B's
PILOT_SEATS = ((0.54, 2.92, 1.01), (-0.54, 2.92, 1.01))   # the import's cockpit seats: pans x 0.28..0.80, z 1.01, back at y 2.67
# the import's own pedals, and the sticks and levers it lacks (heli_ctl.deck)
CONTROLS = {
    "cyclic_at": ((0.0, 3.38, 0.62), (0.0, 3.33, 1.25)),
    "collective_at": ((-0.31, 2.80, 0.98), (-0.31, 3.12, 1.11)),
    "pedals": (((0.03, 3.54, 0.69), (0.29, 3.72, 0.945)), ((-0.26, 3.54, 0.69), (-0.005, 3.72, 0.945))),
    "foot": (0.0, 3.655, 0.905), "pedal_y": 3.57,
}


def _fit_old(root, old, info):
    for n, o in old.items():
        side = -1 if n.endswith("_L") else (1 if n.endswith("_R") else 0)
        pod = "XM3" in n
        o.location = o.location + (POD_SHIFT if pod else GUN_SHIFT) + Vector((side * WIDEN["pod" if pod else "gun"], 0, 0))
        o.name = n.replace("UH_", "HUEY_")
        S.parent_keep(o, root)


def _clips(doors, spin, tspin):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # 324 rpm counter-clockwise from above: the clip is one turn
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, 5 * 2 * math.pi)], index=0)
    for (nm, side), d in doors.items():
        sg = -1 if side == "L" else 1
        b = S.bbox(d)
        if nm == "CabinDoor":
            L = b[1].y - b[0].y
            S.clip(d, "CabinDoor_%s_Open" % side, [(1, (0, 0, 0)), (12, (sg * 0.06, -0.05, 0)), (61, (sg * 0.06, -L * 0.92, 0))],
                   path="location", interp='BEZIER')
        else:
            hx = b[1].x if sg > 0 else b[0].x
            piv = S.empty("HUEY_PilotDoorHinge_" + side, Vector((hx, b[1].y, (b[0].z + b[1].z) / 2)), S.obj("HUEY"), 0.1)
            S.parent_keep(d, piv)
            S.clip(piv, "PilotDoor_%s_Open" % side, [(1, 0.0), (61, math.radians(-80) * sg)], index=2, interp='BEZIER')
    sc.frame_set(1)


def previews(out, info):
    S.preview(out, [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
                    ("side", (-1.0, 0.0, 0.0), 40, None), ("rside", (1.0, 0.0, 0.0), 40, None)], centre=(0, -1.5, 2.0), dist=22)
    S.preview(out, [("port_close", (-1, 0, 0.05), 35, (-1.0, 0.5, 1.5)), ("stbd_close", (1, 0, 0.05), 35, (1.0, 0.5, 1.5))], dist=7)
    bpy.context.scene.frame_set(61)
    S.preview(out, [("port_open", (-1, 0.2, 0.05), 35, (-1.0, 0.5, 1.5))], dist=7)
    bpy.context.scene.frame_set(1)
    S.obj("HUEY_Pilot_R").hide_render = True
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, info["pilot_eye"]), ("eye_pilot_l", (-1, 0.5, -0.15), 14, info["pilot_eye"]),
                    ("eye_cab", (0, -1, -0.3), 14, (0, 1.6, 2.1))], dist=1)
    S.obj("HUEY_Pilot_R").hide_render = False
    S.preview(out, [("cut_top", (0, 0.001, 1), 30, (0, 0.5, 1.2))], dist=7, hide=("HUEY_main", "HUEY_MainRotor", "HUEY_Glass"))

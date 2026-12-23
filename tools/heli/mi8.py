"""Mi-8 Hip (game id mi8) from "Mi-8" by tiunov.se (sketchfab.com/tiunov.se), CC-BY-4.0.

The import is nose -Y (turned round here), 0.27 m off the centre line (moved back), and scaled
0.8965 so its blades come out at the real 10.65 m radius (which also gives the real 12.65 m from
the main to the tail rotor). It sits on its wheels a little nose-up, as the real one does.
Kept: the whole outside, the cabin shell and the import's own cockpit (a good one: green panels,
seats, sticks). Split out and animated: the five-blade main rotor, the port tail rotor, the port
sliding door (slides aft) and a gun hatch cut out of the starboard skin opposite it (hinges up).
Added: the two pilots, canvas troop benches down both cabin walls, and the game's DShK door-gun
stations with their gunners and the UB-32 / gun-pod outriggers, taken from the game's previous
Mi-8 (models/mi8_gunship.glb, our own geometry) and fitted to this hull.
"""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import heli_ctl as C
import heli_pit as P

ID = "mi8"
K = 0.8965
SRC_ORIGIN = (-0.273, 1.532, -0.035)    # main rotor axis x, y and the bottom of the wheels (import frame)
GLASS = ("Mi8_Glass",)
OLD_GLB = "/tmp/sk/old/mi8_gunship.glb"   # previous game model (git show 5bfd1e3:models/mi8_gunship.glb): door guns, gunners, weapons
OLD_MOUNT_Y = 2.74                      # its door-gun mounts (Blender frame)
OLD_MOUNT = {"L": Vector((-1.2, 2.74, 1.63)), "R": Vector((1.2, 2.74, 1.63))}
OLD_FLOOR = 0.80
REAR_CUT = -3.60                        # the clamshells' front edge

# measured on the import in the game frame
PILOT_SEATS = (Vector((-0.63, 4.20, 1.50)), Vector((0.54, 4.20, 1.50)))      # pans: commander left, co-pilot right
PIT_FLOOR = 1.12
# the import's own sticks, levers and pedal bars (heli_ctl.deck)
CONTROLS = {
    "cyclic": ((-0.12, 4.46, 1.12), (0.12, 4.72, 1.68)), "grip_down": 0.06,
    "collective": ((-0.36, 4.14, 1.30), (-0.21, 4.53, 1.53)), "grip_back": 0.10,
    "bar": ((-0.29, 5.00, 1.21), (0.29, 5.10, 1.33)), "foot": (0.18, 4.995, 1.275),
}


def _name(o):
    return o.name[4:]


def build(src_path, old_glb=None):
    S.reset()
    old = _load_old(old_glb or OLD_GLB)
    src = S.load_src(src_path, S.fit_matrix(180.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0)))
    m = P.mats(soviet=True)
    info = {"K": K}
    root = S.empty("Mi8", (0, 0, 0), size=1.0)
    by = {}
    for o in src:
        by.setdefault(_name(o).split("_")[0], []).append(o)

    S.matte([o for o in src if "#2419" not in o.name])     # the import's metal map mirrors the sky
    # glass: Material #2419 everywhere -> tinted see-through
    glass_mat = S.glass_material("Mi8_Glass", (0.10, 0.13, 0.15), 0.26)
    glass_parts = []
    for o in src:
        if "#2419" in o.name:
            o.data.materials.clear()
            o.data.materials.append(glass_mat)
            if _name(o).startswith("mi8"):
                glass_parts.append(o)
    glass = S.join("Mi8_Glass", glass_parts)
    S.parent_keep(glass, root)

    # --- rotors -----------------------------------------------------------------------------------
    rot = S.join("Mi8_MainRotor", by["lopocty"])
    # the import's mast is not at the fuselage centre and leans ~3.6 deg: spin about the axis the
    # blades were drawn round (S.rotor_axis), not a vertical line through SRC_ORIGIN, or the head
    # orbits and the disc wobbles
    hub, axis = S.rotor_axis(rot, 3.0)
    hub_vs = [v for v in S.verts_world(rot) if (v - hub).cross(axis).length < 0.4]
    hub_z = 0.5 * (min(v.z for v in hub_vs) + max(v.z for v in hub_vs))
    hub = hub + axis * ((hub_z - hub.z) / axis.z)
    S.solidify(rot, 0.02)
    base = S.axis_empty("Mi8_Rotor", hub, axis, root, 1.0)
    spin = S.empty("Mi8_Rotor_Spin", hub, base, 0.8)
    S.parent_keep(rot, spin)
    tail = S.join("Mi8_TailRotor", by["zad.vint"])
    tvs = S.verts_world(tail)
    tail_hub, tail_axis = S.rotor_axis(tail, 1.0, (1, 0, 0))
    tbase = S.axis_empty("Mi8_TailRotor_Hub", tail_hub, tail_axis, root, 0.5)
    tspin = S.empty("Mi8_TailRotor_Spin", tail_hub, tbase, 0.4)
    S.parent_keep(tail, tspin)
    info["main_axis"] = tuple(round(x, 4) for x in axis)
    info["tail_axis"] = tuple(round(x, 4) for x in tail_axis)
    info["hub_z"] = round(hub_z, 3)
    info["tail_hub"] = tuple(round(x, 3) for x in tail_hub)
    info["hub"] = tuple(round(x, 3) for x in hub)
    info["main_r"] = round(max((v - hub).cross(axis).length for v in S.verts_world(rot)), 2)
    info["tail_r"] = round(max((v - tail_hub).cross(tail_axis).length for v in tvs), 2)

    # --- port sliding door ------------------------------------------------------------------------
    door = S.join("Mi8_CabinDoor_L", [o for o in by["dver"]])
    db = S.bbox(door)
    body = S.join("Mi8_Body", [o for o in by["mi8"] if o.name in bpy.data.objects and o is not glass])
    S.parent_keep(body, root)
    S.parent_keep(door, root)
    info["door"] = (tuple(round(x, 2) for x in db[0]), tuple(round(x, 2) for x in db[1]))
    door_y = (db[0].y + db[1].y) / 2
    ins = P.Inside([body])
    floor = ins.floor(door_y, 0.0, 1.8)
    # the cabin's half width just aft of the door (at the door the port ray goes out of the hole)
    yw = db[0].y - 0.4
    hw = 0.5 * (ins.wall(yw, floor + 0.35, 1)[0] + ins.wall(yw, floor + 0.35, -1)[0])   # below the round windows
    info["door_floor"] = round(floor, 3)
    info["cabin_hw"] = round(hw, 3)

    # --- starboard gun hatch, cut from the skin opposite the door -------------------------------------
    hz0, hz1 = floor + 0.55, floor + 1.40
    hy0, hy1 = door_y - 0.40, door_y + 0.40
    hatch = S.split_faces(body, lambda c, f: c.x > hw - 0.25 and hy0 < c.y < hy1 and hz0 < c.z < hz1 and abs(f.normal.x) > 0.4, "Mi8_GunHatch_R")
    if hatch is not None:
        S.parent_keep(hatch, root)
        hb = S.bbox(hatch)
        info["hatch"] = (tuple(round(x, 2) for x in hb[0]), tuple(round(x, 2) for x in hb[1]))

    # --- pilots (the import has seats, sticks and panels) ---------------------------------------------
    C.deck("Mi8", root, m, tuple(zip(("Mi8_Pilot_L", "Mi8_Pilot_R"), PILOT_SEATS)), CONTROLS, russian=True)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]))

    # --- troop benches down both walls ------------------------------------------------------------------
    parts = []
    seats = []
    # the pod narrows aft of y -2.4 and its walls lean in: further back or out the benches' backs
    # stuck out through the skin
    y_back, y_front = -2.3, db[0].y - 0.15
    for side in (-1, 1):
        x = side * (hw - 0.36)
        fl = lambda y: ins.floor(y, 0.0, 1.8)
        zs = [fl(y) for y in (y_back, y_front)]
        z = max(zs) + 0.42
        parts += P.troop_bench("Mi8_Bench%s" % ("L" if side < 0 else "R"), x, y_back, y_front, z, m, facing=-side)
        n = 8
        for k in range(n):
            y = y_back + 0.35 + (y_front - y_back - 0.7) * k / (n - 1)
            seats.append((round(side * (hw - 0.55), 2), round(y, 2), round(fl(y), 2)))
    benches = S.join("Mi8_CabinBenches", parts)
    S.parent_keep(benches, root)
    info["seats"] = seats

    # --- rear clamshell doors, cut from the skin at the back of the pod -------------------------------
    probe = {}
    for zz in (0.6, 1.0, 1.4, 1.8, 2.2, 2.6):
        p_, _ = ins.ray((0.0, -2.0, zz), (0, -1, 0), 6.0)
        probe[zz] = round(p_.y, 2) if p_ is not None else None
    info["rear_probe"] = probe
    rear = {}
    # cut along the edges first: whole big triangles left the doors and the opening jagged
    S.bisect(body, [((0, REAR_CUT, 0), (0, 1, 0)), ((0, 0, 0.62), (0, 0, 1)), ((0, 0, 2.25), (0, 0, 1)), ((0, 0, 0), (1, 0, 0))])
    for side, nm in ((-1, "L"), (1, "R")):
        def t(c, f, side=side):
            return (-4.90 < c.y < REAR_CUT and 0.62 < c.z < 2.25 and side * c.x > 0.0 and abs(c.x) < hw + 0.10
                    and abs(f.normal.z) < 0.9)
        d_ = S.split_faces(body, t, "Mi8_RearDoor_" + nm)
        if d_ is not None:
            S.parent_keep(d_, root)
            rear[nm] = d_
            rb = S.bbox(d_)
            info["rear_" + nm] = (tuple(round(x, 2) for x in rb[0]), tuple(round(x, 2) for x in rb[1]))
    # --- door guns, gunners and weapons from the previous model -------------------------------------
    new_mount = {"L": Vector((-(hw - 0.02), door_y, floor + (OLD_MOUNT["L"].z - OLD_FLOOR))),
                 "R": Vector(((hw - 0.02), door_y, floor + (OLD_MOUNT["R"].z - OLD_FLOOR)))}
    for s in ("L", "R"):
        delta = new_mount[s] - OLD_MOUNT[s]
        for n in ("DoorGun_Mount_" + s, "DoorGunner_Rig_" + s, "Mi8_GunnerSeat_" + s):
            o = old.get(n)
            if o is None:
                continue
            o.location = o.location + delta
            S.parent_keep(o, root)
        info["mount_" + s] = tuple(round(x, 3) for x in new_mount[s])
    # outriggers: hung on the hull side a little further out than the old hull
    wdelta = Vector((0.0, 0.0, 0.0))
    for s, sign in (("L", -1), ("R", 1)):
        w = old.get("Mi8_Weapons_" + s)
        if w is not None:
            w.location = w.location + Vector((sign * wdelta.x, wdelta.y, wdelta.z))
            S.parent_keep(w, root)
    info["weapons_delta"] = tuple(wdelta)
    _outriggers(root, info)
    for o in list(old.values()):
        if o.name in bpy.data.objects and o.parent is None and o is not root:
            S.delete([o], keep_children=False)

    build_clips(door, hatch, db, rear)
    info["tris"] = sum(len(p.vertices) - 2 for o in root.children_recursive if o.type == 'MESH' for p in o.data.polygons)
    return root, info


def _outriggers(root, info):
    """The old pods came without the outrigger they hang from (it was part of the old hull), so
    they floated beside the fuel tanks. Each side gets the Mi-8's weapon outrigger: a beam from
    the hull side above the tank out over the pods, sloping down a little, a strut from the
    tank top to its middle, and a short pylon down to each pod."""
    mat = S.material("Mi8_Outrigger", (0.07, 0.08, 0.05), rough=0.8)
    y0, y1 = -0.05, 0.85                       # chord (pods run y -0.7 .. 1.52)
    z_root, z_tip, t = 1.78, 1.60, 0.09
    x_root, x_tip = 1.22, 3.36
    for sg, nm in ((-1, "L"), (1, "R")):
        def at(x):
            return z_root + (z_tip - z_root) * (x - x_root) / (x_tip - x_root)
        vs = []
        for x in (x_root, x_tip):
            z = at(x)
            for y in (y0, y1):
                for dz in (-t / 2, t / 2):
                    vs.append((sg * x, y, z + dz))
        # 0..3 root (y0 lo, y0 hi, y1 lo, y1 hi), 4..7 tip
        fs = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (1, 3, 7, 5), (0, 4, 6, 2)]
        if sg > 0:
            fs = [tuple(reversed(f)) for f in fs]
        beam = S.mesh_object("Mi8_Outrigger_" + nm, vs, fs, mat, smooth=False)
        parts = [beam]
        ym = 0.5 * (y0 + y1)
        parts.append(S.tube("Mi8_OutriggerStrut_" + nm, [(sg * 1.70, ym, 0.95), (sg * 2.55, ym, at(2.55) - t / 2)], 0.045, mat=mat))
        for x in (2.06, 2.55, 3.04):
            zt = at(x) - t / 2
            parts.append(S.box("Mi8_Pylon_%s_%d" % (nm, int(x * 100)), (sg * x, ym, 0.5 * (zt + 1.45)), (0.08, 0.5, zt - 1.45 + 0.02), mat))
        o = S.join("Mi8_Outrigger_" + nm, parts)
        S.parent_keep(o, root)


def _load_old(path):
    """The previous game glb: keep the door guns, gunners, their seats and the weapon outriggers."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    keep = ("DoorGun_Mount_", "DoorGunner_Rig_", "Mi8_GunnerSeat_", "Mi8_Weapons_")
    top = {}
    for o in new:
        if any(o.name.startswith(k) for k in keep) and (o.parent is None or not any(o.parent.name.startswith(k) for k in keep)):
            S.parent_keep(o, None)
            top[o.name] = o
    for o in new:
        if o.name in bpy.data.objects and o.name not in top and not _under(o, top):
            bpy.data.objects.remove(o, do_unlink=True)
    for o in bpy.data.objects:
        if o.animation_data:
            o.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    return top


def _under(o, top):
    p = o.parent
    while p is not None:
        if p.name in top:
            return True
        p = p.parent
    return False


def build_clips(door, hatch, db, rear):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # Soviet rotor: clockwise seen from above; the clip is four turns (as the old Mi-8's)
    S.clip(S.obj("Mi8_Rotor_Spin"), "Rotor_Spin", [(1, 0.0), (61, -4 * 2 * math.pi)], index=2)
    # tail rotor ~1120 rpm against 192: about six turns per main turn
    S.clip(S.obj("Mi8_TailRotor_Spin"), "TailRotor_Spin", [(1, 0.0), (61, 4 * 6 * 2 * math.pi)], index=2)
    # the sliding door: out 6 cm, then aft along the skin
    p0 = door.location.copy()
    S.clip(door, "CabinDoor_L_Open", [(1, tuple(p0)), (12, tuple(p0 + Vector((-0.06, -0.05, 0)))),
                                       (61, tuple(p0 + Vector((-0.06, -(db[1].y - db[0].y) - 0.05, 0))))], path="location", interp='BEZIER')
    if hatch is not None:
        hb = S.bbox(hatch)
        piv = S.empty("Mi8_GunHatchHinge_R", Vector((hb[1].x, (hb[0].y + hb[1].y) / 2, hb[1].z)), S.obj("Mi8"), 0.1)
        S.parent_keep(hatch, piv)
        S.clip(piv, "CabinDoor_R_Open", [(1, 0.0), (61, math.radians(-110))], index=1, interp='BEZIER')
    for nm, d_ in rear.items():
        rb = S.bbox(d_)
        side = -1 if nm == "L" else 1
        hx = rb[0].x if side < 0 else rb[1].x
        piv = S.empty("Mi8_RearDoorHinge_" + nm, Vector((hx, rb[1].y, (rb[0].z + rb[1].z) / 2)), S.obj("Mi8"), 0.1)
        S.parent_keep(d_, piv)
        S.clip(piv, "RearDoors_Open", [(1, 0.0), (61, math.radians(100) * side)], index=2, interp='BEZIER')
    sc.frame_set(1)


VIEWS = [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
         ("side", (-1.0, 0.0, 0.0), 40, None), ("front", (0.0, 1.0, 0.05), 40, None)]


def previews(out, info):
    S.preview(out, VIEWS, centre=(0, -2.0, 2.2), dist=26)
    S.obj("Mi8_Glass").hide_render = True
    pe = info["pilot_eye"]
    S.obj("Mi8_Pilot_L").hide_render = True
    fwd = pe
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, fwd), ("eye_pilot_r", (-0.4, 1, -0.15), 14, fwd)], dist=1.0)
    S.obj("Mi8_Pilot_L").hide_render = False
    S.preview(out, [("cut_side", (-1, 0.0, 0.0), 40, (0, 0.5, 1.8))], dist=9)
    bpy.context.scene.frame_set(61)
    S.preview(out, [("open_l", (-1, 0.3, 0.1), 30, (-1.0, 2.5, 1.6)), ("open_r", (1, 0.3, 0.1), 30, (1.0, 2.5, 1.6)),
                    ("eye_cabin", (0, -1, -0.15), 14, (0.0, 3.0, 2.0)),
                    ("rear_open", (-0.6, -1, 0.25), 40, (0.0, -4.0, 1.5)), ("rear_open2", (0, -1, -0.03), 40, (0.0, -4.0, 1.0))], dist=6)
    bpy.context.scene.frame_set(1)

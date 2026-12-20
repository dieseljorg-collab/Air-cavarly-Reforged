"""Mi-35M Hind E (game id mi24a) from "Russian Mil Mi-35M" by 42manako
(https://sketchfab.com/3d-models/russian-mil-mi-35m-cf353814ef14488599336f752b85d5d4), CC-BY-4.0.

The import is already nose +Y, Z up, near full size (scaled 0.888 so its main-to-tail-rotor
distance matches the old Mi-24A's 11.23 m). Kept from the old model: the cockpit (Mi24_Pit with
its gauges), the pilot and the gunner, the nose-gun hierarchy (DoorGun_Mount_L > Yaw > Pitch) and
every clip. Its GSh-23V turret hangs on the gun nodes, its rotors on the old rotor nodes, its own
troop cabin becomes Mi24_Cabin_Interior. The Mi-35M has fixed gear and its cabin doors are modelled
open, so the old gear and door meshes go (their clips stay and move nothing).
"""
import math

import skf_lib as S
from mathutils import Vector

K = 0.888
SRC_ORIGIN = (0.04, 0.94, -1.02)       # main hub x, y and the bottom of the wheels (import frame)
GUN_PIVOT = Vector((-0.02, 5.40, 0.72))
FRONT_SEAT_Y = 4.30                     # the old pit's gunner station is forward of this
FRONT_SHIFT = Vector((0.16, 0.0, -0.35))

KEEP = {"Mi24A", "DoorGun_Mount_L", "DoorGun_Yaw_L", "DoorGun_Pitch_L", "DoorGun_Flash_L", "DoorGun_Gun_L",
        "DoorGunner_L", "Mi24_Pilot", "Mi24_MainRotor", "Mi24_TailRotor",
        "Mi24_CabinDoor_Low_L", "Mi24_CabinDoor_Low_R", "Mi24_CabinDoor_Up_L", "Mi24_CabinDoor_Up_R",
        "Mi24_CockpitDoor_L"}
EMPTY = ("Mi24_CabinDoor_Low_L", "Mi24_CabinDoor_Low_R", "Mi24_CabinDoor_Up_L", "Mi24_CabinDoor_Up_R",
         "Mi24_CockpitDoor_L")


def _empty_mesh(node):
    node.data = S.bpy.data.meshes.new(node.name + "_none")


def build(src_path):
    M = S.fit_matrix(0.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0))
    src = S.load_src(src_path, M)
    by = {o.name[4:]: o for o in src}
    info = {}
    # rotors: main and tail are one object in the import
    rot = by.pop("Object_14")
    tail = S.mesh_from_parts(rot, lambda p: p.centre().y < -9.5, "TailRot")
    main_hub = S.hub_centre(rot, (0, 0), 0.35)
    tail_hub = S.hub_centre(tail, None)
    tail_hub = Vector((max(v.x for v in S.verts_world(tail)) - 0.05, tail_hub.y, tail_hub.z))
    # GSh-23V: barrels on the pitch node, the turret ring on the yaw node
    gunsrc = by["Object_11"]
    barrels = S.mesh_from_parts(gunsrc, lambda p: p.mx[2] < 1.0 and p.mn[1] > 5.70, "GSh23_Barrels")
    turret = S.mesh_from_parts(gunsrc, lambda p: p.mx[2] < 1.0 and p.mn[1] > 4.95, "GSh23_Turret")
    tip = max(v.co.y for v in barrels.data.vertices)
    bz = [v.co.z for v in barrels.data.vertices if v.co.y > tip - 0.08]
    muzzle = Vector((0.0, tip, 0.5 * (min(bz) + max(bz))))
    cabin = by.pop("Object_12")
    S.decimate(by["Object_3"], 0.15)          # 42k-triangle exhaust ducts
    body = S.join("Mi35_Body", list(by.values()))
    pit_cut = S.strip_inside(body, ((-0.75, 2.6, 0.9), (0.75, 6.2, 2.75)))
    # out with the old outside
    for o in list(S.bpy.data.objects):
        if o.name in KEEP or o.name.startswith("Mi24_Pit") or o.name.startswith("SRC_") or o in (body, cabin, barrels, turret, tail, rot):
            continue
        if o.parent is not None and o.parent.name.startswith("Mi24_Pit"):
            continue
        if o.name.startswith("Mi24_") or o.name.startswith("Mi24_Cabin"):
            S.delete([o])
    for n in EMPTY:
        for c in list(S.obj(n).children):
            S.delete([c], keep_children=False)
        _empty_mesh(S.obj(n))
    root = S.obj("Mi24A")
    S.parent_keep(body, root)
    cabin.name = "Mi24_Cabin_Interior"
    S.parent_keep(cabin, root)
    S.replace_mesh(S.obj("Mi24_MainRotor"), rot, pivot=(0.0, 0.0, main_hub.z))
    S.replace_mesh(S.obj("Mi24_TailRotor"), tail, pivot=tail_hub)
    # the nose gun: move the mount onto the GSh-23 turret, then swap the A-12.7 for it
    mount = S.obj("DoorGun_Mount_L")
    S.bpy.context.view_layer.update()
    old_pivot = mount.matrix_world.translation.copy()
    mount.location = mount.location + (GUN_PIVOT - old_pivot)
    S.bpy.context.view_layer.update()
    flash = S.obj("DoorGun_Flash_L")
    fb = S.bbox(flash)
    fl = Vector(((fb[0].x + fb[1].x) / 2, fb[0].y, (fb[0].z + fb[1].z) / 2))
    flash.location = flash.location + (flash.matrix_world.inverted().to_3x3() @ (muzzle - fl))
    S.replace_mesh(S.obj("DoorGun_Gun_L"), barrels)
    S.put_under(turret, S.obj("DoorGun_Yaw_L"), "GSh23_Turret")
    # the Mi-35's tandem cockpits are narrower and the front one lower than the A's greenhouse:
    # both crew on the centre line, the gunner 0.35 m lower
    S.obj("DoorGunner_L").location.z -= 0.35
    S.obj("DoorGunner_L").location.x += 0.16
    # ... and his half of the old cockpit (console, sight, the G-panel gauges) with him
    pit = S.obj("Mi24_Pit")
    S.bpy.context.view_layer.update()
    mw = pit.matrix_world
    inv = mw.inverted()
    for v in pit.data.vertices:
        w = mw @ v.co
        if w.y > FRONT_SEAT_Y:
            v.co = inv @ (w + FRONT_SHIFT)
    for c in pit.children:
        if "_GPanel_" in c.name:
            c.location = c.location + inv.to_3x3() @ FRONT_SHIFT
    S.obj("Mi24_Pilot").location.x -= 0.28
    rb = S.bbox(S.obj("Mi24_MainRotor"))
    tb = S.bbox(S.obj("Mi24_TailRotor"))
    info["main_radius"] = round(max(rb[1].x, -rb[0].x, rb[1].y, -rb[0].y), 2)
    info["tail_radius"] = round((tb[1].z - tb[0].z) / 2, 2)
    info.update({"K": K, "main_hub": tuple(round(x, 3) for x in main_hub), "tail_hub": tuple(round(x, 3) for x in tail_hub),
                 "gun_pivot": tuple(GUN_PIVOT), "muzzle_from_pivot": tuple(round(x, 3) for x in (muzzle - GUN_PIVOT)),
                 "pit_faces_cut": pit_cut})
    return info


def previews(out):
    S.preview(out, ["front34", "rear34", "side", "front"], centre=(0, -2, 2.2), dist=24)
    S.preview(out, [("eye_pilot", (0, 1, -0.2), 18, (0.28, 3.49, 2.45)),
                    ("eye_gunner", (0, 1, -0.2), 18, (-0.16, 4.76, 2.24)),
                    ("nose", (0.7, 1, 0.1), 30, (0, 5.2, 1.3))], dist=6)

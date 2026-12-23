"""The game's own DShK door guns and gunners (built for its first Mi-8, git 5bfd1e3)."""
import os
import subprocess

import bpy
from mathutils import Vector

import heli_lib as S

OLD = "/tmp/mil_old/mi8_gunship.glb"
MOUNT = {"L": Vector((-1.2, 2.74, 1.63)), "R": Vector((1.2, 2.74, 1.63))}
FLOOR = 0.80


def _under(o, top):
    p = o.parent
    while p is not None:
        if p.name in top:
            return True
        p = p.parent
    return False


def load():
    if not os.path.exists(OLD):
        os.makedirs(os.path.dirname(OLD), exist_ok=True)
        with open(OLD, "wb") as f:
            f.write(subprocess.check_output(["git", "-C", os.path.dirname(os.path.abspath(__file__)), "show", "5bfd1e3:models/mi8_gunship.glb"]))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=OLD)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    keep = ("DoorGun_Mount_", "DoorGunner_Rig_", "Mi8_GunnerSeat_")
    top = {}
    for o in new:
        if o.name.startswith(keep) and (o.parent is None or not o.parent.name.startswith(keep)):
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


def place(top, root, prefix, side, mount):
    d = Vector(mount) - MOUNT[side]
    for n in ("DoorGun_Mount_" + side, "DoorGunner_Rig_" + side, "Mi8_GunnerSeat_" + side):
        o = top[n]
        o.location = o.location + d
        S.parent_keep(o, root)
        if n.startswith("Mi8_GunnerSeat"):
            o.name = prefix + "_GunnerSeat_" + side

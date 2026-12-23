"""Mi-8MT Hip (game id mi8), our own model: the Mi-17's airframe (mi17*.py) in the round-nosed shape of
the sheet, with glass chin, plain round exhausts, clamshell doors, flare pack and rocket racks."""
import bpy

import mi17_hull as H

H.use_mt()                      # before the inside takes its walls from the hull

import mi17 as M                # noqa: E402

VIEWS, previews = M.VIEWS, M.previews


def build(inside=True):
    return M.build(inside)


def export(b, path):
    """Same parts under the Mi-8's names."""
    for coll in (bpy.data.objects, bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.armatures):
        for o in coll:
            o.name = o.name.replace("Mi17", "Mi8").replace("M17_", "M8_")
    M.export(b, path)

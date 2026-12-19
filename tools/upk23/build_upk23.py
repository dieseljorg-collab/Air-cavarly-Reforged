"""UPK-23-250 gun pod (twin-barrel GSh-23L, 250 rounds) for the Mi-8's outer pylons.

Built from primitives with cloud bpy (pip install bpy), no third-party assets:

    python -I tools/upk23/build_upk23.py models/upk23.glb

Frame as the game's aircraft (Blender: X starboard, Y forward, Z up), origin in the middle of the
pod body; Helicopter adds one per AircraftDef.attachments entry and renames UPK_Muzzle / UPK_Flash
with the entry's prefix (UPK_L_Muzzle ...). Real pod: 3.0 m long, 0.42 m across; the gun's two
barrels stick out under the nose.
"""
import math
import sys

import bpy  # noqa: I001
import bmesh
from mathutils import Vector

R = 0.21
Y0, Y1 = -1.45, 1.20          # tail cone start, nose start


def mat(name, color, rough=0.55, metal=0.2, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emission:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = 6.0
    return m


def revolve(name, profile, m, segs=20, axis_offset=(0.0, 0.0)):
    """A body of revolution about the Y axis: profile = [(y, r)] from tail to nose."""
    bm = bmesh.new()
    rings = []
    for y, r in profile:
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            ring.append(bm.verts.new((axis_offset[0] + math.cos(a) * r, y, axis_offset[1] + math.sin(a) * r)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    olive = mat("UPK_Olive", (0.20, 0.23, 0.15), 0.6, 0.1)
    steel = mat("UPK_Steel", (0.07, 0.07, 0.07), 0.4, 0.8)
    flash = mat("UPK_FlashMat", (1.0, 0.75, 0.3), 0.5, 0.0, emission=(1.0, 0.7, 0.25))
    root = bpy.data.objects.new("UPK23", None)
    bpy.context.scene.collection.objects.link(root)
    # body: blunt tail, straight tube, ogive nose with the gun port cut flat at the bottom
    prof = [(Y0 - 0.12, 0.10), (Y0, R * 0.92), (Y0 + 0.15, R)]
    prof += [(Y1, R)]
    for k in range(1, 7):
        t = k / 6.0
        prof.append((Y1 + 0.42 * t, R * math.cos(t * math.pi / 2.0) ** 0.6 + 0.02))
    body = revolve("UPK_Body", prof, olive)
    # suspension lugs on top
    lugs = []
    for y in (-0.25, 0.25):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = Vector((v.co.x * 0.08, v.co.y * 0.12, v.co.z * 0.08)) + Vector((0, y, R + 0.03))
        me = bpy.data.meshes.new("lug")
        bm.to_mesh(me)
        me.materials.append(steel)
        o = bpy.data.objects.new("UPK_Lug", me)
        bpy.context.scene.collection.objects.link(o)
        lugs.append(o)
    # twin GSh-23L barrels under the nose
    barrels = []
    for x in (-0.055, 0.055):
        barrels.append(revolve("UPK_Barrel", [(Y1 + 0.05, 0.025), (Y1 + 0.78, 0.022), (Y1 + 0.80, 0.03), (Y1 + 0.88, 0.03)],
                               steel, segs=10, axis_offset=(x, -R * 0.62)))
    parts = [body] + lugs + barrels
    with bpy.context.temp_override(active_object=body, selected_editable_objects=parts, selected_objects=parts):
        bpy.ops.object.join()
    body.name = "UPK_Pod"
    body.parent = root
    tip = Vector((0.0, Y1 + 0.88, -R * 0.62))
    mz = bpy.data.objects.new("UPK_Muzzle", None)
    bpy.context.scene.collection.objects.link(mz)
    mz.location = tip
    mz.parent = root
    fl = revolve("UPK_Flash", [(0.0, 0.12), (0.5, 0.01)], flash, segs=10)
    fl.location = tip
    fl.parent = root
    return root


def export(path):
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_yup=True,
                              export_apply=True, export_animations=False)


if __name__ == "__main__":
    build()
    export(sys.argv[-1])

"""Second half of build_m1a1.py: join the baked groups and write the two GLB files."""
import math
import os
import bpy
from mathutils import Matrix
import exterior
import panels

UV = "UVMap"


def fetch(cache, group, names):
    with bpy.data.libraries.load(os.path.join(cache, group + ".blend")) as (src, dst):
        dst.objects = [n for n in src.objects]
    out = {}
    for o in dst.objects:
        if o.name.split(".")[0] in names:
            bpy.context.scene.collection.objects.link(o)
            out[o.name.split(".")[0]] = o
        else:
            bpy.data.objects.remove(o)
    for n, o in out.items():      # another group's leftovers may have pushed the name to "Turret.001"
        o.name = n
    return out


def material(name, cache, group, lit=False):
    """Principled material on the group's textures. Inside, the baked lamp light is the picture."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    t = m.node_tree
    p = t.nodes["Principled BSDF"]

    def tex(kind, data):
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(cache, "%s_%s.jpg" % (group, kind)))
        n.image.name = "%s_%s" % (name.lower(), kind)
        if data:
            n.image.colorspace_settings.name = "Non-Color"
        return n
    c = tex("colour", False)
    if lit:
        p.inputs["Base Color"].default_value = (.03, .03, .03, 1)
        t.links.new(c.outputs[0], p.inputs["Emission Color"])
        p.inputs["Emission Strength"].default_value = 1.0
    else:
        t.links.new(c.outputs[0], p.inputs["Base Color"])
    sep = t.nodes.new("ShaderNodeSeparateColor")
    orm = tex("orm", True)
    t.links.new(orm.outputs[0], sep.inputs[0])
    t.links.new(sep.outputs[1], p.inputs["Roughness"])
    t.links.new(sep.outputs[2], p.inputs["Metallic"])
    if not lit:
        g = bpy.data.node_groups.get("glTF Material Output") or bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        if not g.interface.items_tree:
            g.interface.new_socket("Occlusion", socket_type="NodeSocketFloat")
        gn = t.nodes.new("ShaderNodeGroup")
        gn.node_tree = g
        t.links.new(sep.outputs[0], gn.inputs[0])
    nm = t.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = UV
    t.links.new(tex("normal", True).outputs[0], nm.inputs["Color"])
    t.links.new(nm.outputs[0], p.inputs["Normal"])
    return m


def glow(name, image=None, colour=(1, 1, 1), strength=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (.02, .02, .02, 1)
    p.inputs["Roughness"].default_value = .35
    p.inputs["Emission Color"].default_value = (*colour, 1)
    p.inputs["Emission Strength"].default_value = strength
    if image:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(image)
        m.node_tree.links.new(n.outputs[0], p.inputs["Emission Color"])
    return m


def swap(o, mats):
    """Collapse the painting materials to the group's one; pictures and windows keep their own."""
    me = o.data
    names = [m.name.split(".")[0] for m in me.materials]
    keys = []
    idx = []
    for p in me.polygons:
        n = names[p.material_index]
        k = "Window" if n == "Window" else "Panel" if n in ("Panel", "InLamp", "InLampBlue", "InAmber") else "main"
        if k not in keys:
            keys.append(k)
        idx.append(keys.index(k))
    me.materials.clear()
    for k in keys:
        me.materials.append(mats[k])
    me.polygons.foreach_set("material_index", idx)
    me.update()


def write(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_apply=False, export_tangents=False, export_animations=False,
                              export_image_format='AUTO', export_extras=False, export_cameras=False, export_lights=False)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == 'MESH')
    print("%s: %d triangles, %.1f MB" % (os.path.basename(path), tris, os.path.getsize(path) / 1e6))


def export(cache, out):
    from build_m1a1 import GROUPS
    # outside
    bpy.ops.wm.read_factory_settings(use_empty=True)
    hull = fetch(cache, "hull", GROUPS["hull"])
    turret = fetch(cache, "turret", GROUPS["turret"])
    mh, mt = material("M1A1_Hull", cache, "hull"), material("M1A1_Turret", cache, "turret")
    for o in hull.values():
        swap(o, dict(main=mh))
    for o in turret.values():
        swap(o, dict(main=mt))
    # every road wheel is the same wheel; the left ones are turned round to face out
    wheel, spr = hull["Wheel_R0"], hull["Wheel_R8"]
    turned = {}
    for o in (wheel, spr):
        me = o.data.copy()
        me.transform(Matrix.Rotation(math.pi, 4, 'Z'))
        me.name = o.name.replace("_R", "_L")
        turned[o] = me
    spots = [(y, exterior.WHEEL_Z) for y in exterior.WHEEL_Y] + [exterior.IDLER, exterior.SPROCKET]
    for side, s in (("R", 1), ("L", -1)):
        for k, (y, z) in enumerate(spots):
            src = spr if k == 8 else wheel
            if side == "R" and k in (0, 8):
                continue
            o = bpy.data.objects.new("Wheel_%s%d" % (side, k), src.data if s > 0 else turned[src])
            o.location = (s * exterior.TRACK_X, y, z)
            bpy.context.scene.collection.objects.link(o)
    tip = bpy.data.objects.new("Muzzle", None)
    tip.parent = turret["Gun"]
    tip.location = (0, exterior.MUZZLE_Y - exterior.TRUNNION.y, 0)
    bpy.context.scene.collection.objects.link(tip)
    write(os.path.join(out, "m1a1.glb"))
    # inside
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sheet = os.path.join(cache, "panels.png")
    panels.draw(sheet)
    pics, win = glow("M1A1_Panels", sheet, strength=.62), glow("M1A1_Window", None, (.72, .83, 1), 1.0)
    for g in ("crew", "driver"):
        m = material("M1A1_" + g.capitalize(), cache, g, True)
        for o in fetch(cache, g, GROUPS[g]).values():
            swap(o, dict(main=m, Panel=pics, Window=win))
    write(os.path.join(out, "m1a1_interior.glb"))

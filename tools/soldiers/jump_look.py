"""python jump_look.py <work dir of jump.py> <jump_gear.glb> <out.png>: the jump equipment on the man, from four sides."""
import math
import os
import sys

import bpy
from mathutils import Vector

work, glb, out = sys.argv[1:4]
here = os.path.dirname(os.path.abspath(__file__))
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def mat(c, n):
    m = bpy.data.materials.new(c)
    m.use_nodes = True
    t = m.node_tree
    b = t.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = .85
    a = t.nodes.new("ShaderNodeTexImage")
    a.image = bpy.data.images.load(os.path.abspath(c))
    t.links.new(a.outputs[0], b.inputs["Base Color"])
    a = t.nodes.new("ShaderNodeTexImage")
    a.image = bpy.data.images.load(os.path.abspath(n))
    a.image.colorspace_settings.name = "Non-Color"
    k = t.nodes.new("ShaderNodeNormalMap")
    t.links.new(a.outputs[0], k.inputs["Color"])
    t.links.new(k.outputs[0], b.inputs["Normal"])
    return m


T = os.path.join(here, "..", "..", "textures", "soldiers")
body = mat(T + "/us_colour.png", T + "/us_normal.png")
gear = mat(work + "/JUMP_colour.png", work + "/JUMP_normal.png")
with bpy.data.libraries.load(os.path.join(here, "parts", "US.blend")) as (_, t):
    t.objects = ["F_Rifleman"]
man = t.objects[0]
with bpy.data.libraries.load(work + "/JUMP.blend") as (_, t):
    t.objects = ["Jump_Full", "Jump_Open"]
full, empty = t.objects
bpy.ops.import_scene.gltf(filepath=glb)
loose = [o for o in sc.objects if o.type == "MESH"]
for o in loose:
    o.location.z += .97
for o, m in [(man, body), (full, gear), (empty, gear)] + [(o, gear) for o in loose]:
    if o.name not in sc.collection.objects and o not in loose:
        sc.collection.objects.link(o)
    o.data.materials.clear()
    o.data.materials.append(m)
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .6, .7, 1)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
sc.render.engine = "CYCLES"
sc.cycles.samples = 12
sc.cycles.use_denoising = False
sc.render.resolution_x, sc.render.resolution_y = 560, 800
cam.data.lens = 50
pics = []
for i, (a, e, which, far, z) in enumerate([(25, 8, full, 3.4, .95), (-50, 8, full, 3.4, .95), (90, 4, full, 3.4, .95), (155, 12, full, 3.4, .95), (200, 15, full, 1.9, 1.3), (160, 12, empty, 1.9, 1.3), (10, 10, full, 1.9, 1.2), (70, 5, full, 1.9, 1.2)]):
    full.hide_render, empty.hide_render = which != full, which != empty
    a = math.radians(a)
    d = Vector((math.sin(a) * math.cos(math.radians(e)), -math.cos(a) * math.cos(math.radians(e)), math.sin(math.radians(e))))
    cam.location = Vector((0, 0, z)) + d * far
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sun.rotation_euler = (d + Vector((.3, .2, .8))).to_track_quat("Z", "Y").to_euler()
    sc.render.filepath = "/tmp/para/jl%d.png" % i
    bpy.ops.render.render(write_still=True)
    pics.append(sc.render.filepath)
from PIL import Image
S = Image.new("RGB", (2240, 1600))
for i, p in enumerate(pics):
    S.paste(Image.open(p).convert("RGB"), ((i % 4) * 560, (i // 4) * 800))
S.save(out)

"""Pictures of a model file to check it by eye: python tools/para/look.py <file.blend> <out.png> <object> [shape key ...]"""
import math
import sys

import bpy
from mathutils import Vector

src, out, name = sys.argv[1:4]
keys = sys.argv[4:] or ["Basis"]
bpy.ops.wm.open_mainfile(filepath=src)
sc = bpy.context.scene
for o in list(sc.objects):
    if o.name != name:
        o.hide_render = True
base = bpy.data.objects[name]
base.hide_render = True
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.5, .6, .75, 1)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3
sun.rotation_euler = (.6, .3, .4)
sc.collection.objects.link(sun)
sc.render.engine = "CYCLES"
sc.cycles.samples = 16
sc.cycles.use_denoising = False
n = len(keys)
shots = []
for i, k in enumerate(keys):
    c = base.copy()
    c.data = base.data.copy()
    c.hide_render = False
    sc.collection.objects.link(c)
    if k != "Basis":
        c.data.shape_keys.key_blocks[k].value = 1
    c.location.x = i * 11.0
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
sc.render.resolution_x, sc.render.resolution_y = 1500, 700
mid = Vector(((n - 1) * 5.5, 0, 6))
for tag, at, to, lens in (("side", mid + Vector((0, -50, 0)), mid, 36), ("up", mid + Vector((0, -22, 36)), mid, 28), ("under", Vector((.3, -1.0, .2)), Vector((0, 0, 9)), 20)):
    cam.location = at
    cam.rotation_euler = (to - at).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    sc.render.filepath = out.replace(".png", "_%s.png" % tag)
    bpy.ops.render.render(write_still=True)

"""Quick look at a saved .blend: look.py <blend> <png> <object> [yaw deg] [distance] [height]"""
import sys

import bpy
import mathutils

blend, png, name = sys.argv[1:4]
yaw, dist, up = [float(x) for x in (sys.argv[4:] + [20, 0.7, 0.02][len(sys.argv) - 4:])]
bpy.ops.wm.open_mainfile(filepath=blend)
names = name.split(",")
for o in bpy.data.objects:
    o.hide_render = o.name not in names
m = bpy.data.objects[names[0]].data.materials[0]
m.use_nodes = True
nt = m.node_tree
b = next(x for x in nt.nodes if x.type == "BSDF_PRINCIPLED")
c = nt.nodes.new("ShaderNodeVertexColor")
c.layer_name = "Col"
g = nt.nodes.new("ShaderNodeGamma")
g.inputs[1].default_value = 2.2
nt.links.new(c.outputs[0], g.inputs[0])
nt.links.new(g.outputs[0], b.inputs["Base Color"])
b.inputs["Roughness"].default_value = 0.7
ob = bpy.data.objects[names[0]]
pts = [ob.matrix_world @ mathutils.Vector(q) for q in ob.bound_box]
mid = sum(pts, mathutils.Vector()) / 8 + mathutils.Vector((0, 0, up))
way = mathutils.Matrix.Rotation(__import__("math").radians(yaw), 3, "Z") @ mathutils.Vector((0, -1, 0.05))
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
bpy.context.collection.objects.link(cam)
cam.location = mid + way * dist
cam.rotation_euler = (mid - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 50
cam.data.clip_start = 0.01
for e, at, s in ((9, (-0.8, -1.2, 0.9), 0.3), (3, (1.2, -0.6, 0.2), 0.6)):
    l = bpy.data.lights.new("l", "AREA")
    l.energy, l.size = e, s
    lo = bpy.data.objects.new("l", l)
    bpy.context.collection.objects.link(lo)
    lo.location = mid + mathutils.Vector(at)
    lo.rotation_euler = (mid - lo.location).to_track_quat("-Z", "Y").to_euler()
sc = bpy.context.scene
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.1, 0.1, 0.1)
sc.camera = cam
sc.render.engine = "CYCLES"
sc.cycles.samples = 24
sc.render.resolution_x = sc.render.resolution_y = 640
sc.render.filepath = png
bpy.ops.render.render(write_still=True)

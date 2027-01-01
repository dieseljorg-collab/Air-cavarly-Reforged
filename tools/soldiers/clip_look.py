"""python clip_look.py <soldiers.glb> <out.png> <azimuth> <clip:frame,frame,...> ...: a strip of pictures per clip, to check the movement.
<out dir of jump.py> in JUMP_WORK shows the jump equipment in its colours."""
import math
import os
import sys

import bpy
from mathutils import Vector
from PIL import Image

glb, out, az = sys.argv[1], sys.argv[2], math.radians(float(sys.argv[3]))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
sc = bpy.context.scene
rig = next(o for o in sc.objects if o.type == "ARMATURE")
T = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "textures", "soldiers")


def mat(n, f):
    m = bpy.data.materials.new(n)
    m.use_nodes = True
    a = m.node_tree.nodes.new("ShaderNodeTexImage")
    a.image = bpy.data.images.load(os.path.abspath(f))
    m.node_tree.links.new(a.outputs[0], m.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .9
    return m


W = os.environ.get("JUMP_WORK", T)
looks = {"F_Rifleman": mat("m", T + "/us_colour.png"), "Jump": mat("j", (W if W != T else T) + ("/JUMP_colour.png" if W != T else "/jump_colour.png"))}
men = {}
for o in list(sc.objects):
    if o.type == "MESH":
        if o.name in ("F_Rifleman", "Jump_Full", "Jump_Open"):
            o.data.materials.clear()
            o.data.materials.append(looks["F_Rifleman" if o.name[0] == "F" else "Jump"])
            men[o.name] = o
        else:
            bpy.data.objects.remove(o)
for t in rig.animation_data.nla_tracks:
    t.mute = True
bpy.ops.mesh.primitive_plane_add(size=30)
g = bpy.context.object
gm = bpy.data.materials.new("g")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.35, .4, .25, 1)
g.data.materials.append(gm)
w = bpy.data.worlds.new("w")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.6, .65, .75, 1)
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 3
sun.rotation_euler = (.5, .2, az + .6)
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 50
d = Vector((math.sin(az), -math.cos(az), .18)).normalized()
cam.location = Vector((0, 0, .95)) + d * float(os.environ.get("FAR", 5.2))
cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
sc.render.engine = "CYCLES"
sc.cycles.samples = 5
sc.cycles.use_denoising = False
sc.render.use_persistent_data = True
sc.render.resolution_x = sc.render.resolution_y = 330
rows = [a.split(":") for a in sys.argv[4:]]
cols = max(len(f.split(",")) for _, f in rows)
S = Image.new("RGB", (330 * cols, 330 * len(rows)))
for j, (clip, frames) in enumerate(rows):
    act = next(a for a in bpy.data.actions if a.name == clip or a.name.startswith(clip + "_") or a.name.startswith(clip + "."))
    rig.animation_data.action = act
    if act.slots:
        rig.animation_data.action_slot = act.slots[0]
    for i, f in enumerate(frames.split(",")):
        sc.frame_set(int(f))
        empty = clip in ("JumpHang", "JumpReady", "JumpRoll", "JumpGetUp")
        men["Jump_Full"].hide_render, men["Jump_Open"].hide_render = empty, not empty
        sc.render.filepath = "/tmp/para/cl%s.png" % os.getpid()
        bpy.ops.render.render(write_still=True)
        S.paste(Image.open(sc.render.filepath).convert("RGB"), (i * 330, j * 330))
S.save(out)

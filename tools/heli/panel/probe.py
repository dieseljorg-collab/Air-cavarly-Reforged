"""probe.py <glb> <eye x y z (blender)> <yaw_deg> <pitch_deg> <fov> <out.png> [px,py ...]
Render the panel from the pilot's eye; with pixels given, ray cast each and print hit + normal."""
import sys, math, bpy
from mathutils import Vector, Euler
a = sys.argv[sys.argv.index("--") + 1:]
glb, ex, ey, ez, yaw, pitch, fov, out = a[0], *map(float, a[1:7]), a[7]
pix = a[8:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
sc = bpy.context.scene
W, H = 1280, 800
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'FLAT'
sc.display.shading.color_type = 'TEXTURE'
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.angle = math.radians(fov)
cam.data.clip_start = 0.02
for o in list(bpy.data.objects):
    if any(k in o.name for k in ("Pilot", "Crew", "Gunner", "Soldier", "Head")) and o.type == "MESH":
        o.hide_render = True
        o.hide_set(True)
eye = Vector((ex, ey, ez))
cam.location = eye
# looking along +Y (nose) turned by yaw (left +) and pitched down by pitch
d = Vector((-math.sin(math.radians(yaw)) * math.cos(math.radians(pitch)), math.cos(math.radians(yaw)) * math.cos(math.radians(pitch)), -math.sin(math.radians(pitch))))
cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
bpy.context.view_layer.update()
if not pix:
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
dg = bpy.context.evaluated_depsgraph_get()
from bpy_extras.view3d_utils import region_2d_to_vector_3d
fr = cam.data.view_frame(scene=sc)
m = cam.matrix_world
for p in pix:
    px, py = map(float, p.split(","))
    # frame corners: [0] top right, [1] bottom right, [2] bottom left, [3] top left (camera space)
    tl, tr, bl = fr[3], fr[0], fr[2]
    pt = tl + (tr - tl) * (px / W) + (bl - tl) * (py / H)
    dirw = (m.to_3x3() @ pt).normalized()
    hit, loc, nor, idx, ob, _ = sc.ray_cast(dg, eye, dirw)
    mat = ob.material_slots[ob.data.polygons[idx].material_index].material.name if hit and ob.material_slots else ""
    print("HIT", p, tuple(round(v, 4) for v in loc) if hit else None, tuple(round(v, 3) for v in nor) if hit else None, ob.name if hit else "", mat)

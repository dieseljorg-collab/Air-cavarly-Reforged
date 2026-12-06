# Export the Black Hawk from blackhawk.blend for the Godot project.
#
# In Blender: Scripting tab -> Open this file -> set PROJECT below -> Run Script.
# It writes PROJECT/models/blackhawk.glb with every NLA track (all 20 animations) as its own
# clip, booleans applied, the hidden RotorBlur disc included and the cutter objects left out.
import bpy, os

PROJECT = r"C:\Users\YOU\Documents\Air-cavarly-Reforged"   # folder that holds project.godot

out = os.path.join(PROJECT, "models", "blackhawk.glb")
os.makedirs(os.path.dirname(out), exist_ok=True)

prev_sel = [o.name for o in bpy.context.selected_objects]
prev_active = bpy.context.view_layer.objects.active
blur = bpy.data.objects.get("RotorBlur")
blur_state = (blur.hide_viewport, blur.hide_get()) if blur else None
if blur:
    blur.hide_viewport = False
    blur.hide_set(False)

for o in bpy.context.view_layer.objects:
    o.select_set(False)
for o in bpy.data.collections["BlackHawk"].objects:
    if o.visible_get():
        o.select_set(True)

try:
    bpy.ops.export_scene.gltf(
        filepath=out, export_format='GLB', use_selection=True, export_apply=True,
        export_animations=True, export_animation_mode='NLA_TRACKS',
        export_force_sampling=True, export_optimize_animation_size=False,
        export_yup=True, export_extras=True)
    print("Exported", out, os.path.getsize(out), "bytes")
finally:
    if blur:
        blur.hide_viewport = blur_state[0]
        blur.hide_set(blur_state[1])
    for o in bpy.context.view_layer.objects:
        o.select_set(o.name in prev_sel)
    bpy.context.view_layer.objects.active = prev_active

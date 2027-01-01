"""python tools/ejection/build_seats.py [--look dir] [--export models/ejection_seats.glb] [seat ...]
Builds the seats of seats.py, lays colour and contact shade into the vertices (one surface, no textures)."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bpy
import seats
from mathutils import Vector

A = sys.argv[1:]
look = A[A.index("--look") + 1] if "--look" in A else None
out = A[A.index("--export") + 1] if "--export" in A else None
only = [a for a in A if a.upper() in ("ACES2", "K36", "MK10", "H7", "GQ7", "KM1")]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
made = []
for fn in seats.ALL:
    if only and fn.__name__ not in [o.lower() for o in only]:
        continue
    q = fn()
    root = bpy.data.objects.new(q["name"], None)
    sc.collection.objects.link(root)
    obs = [p.build() for p in q["parts"]]
    for o in obs:
        o.parent = root
    e = bpy.data.objects.new(q["name"] + "_Rocket", None)
    sc.collection.objects.link(e)
    e.parent, e.location = root, q["rocket"]
    made.append((root, obs))
    for o in [o for o in sc.objects if o.type == 'MESH' and o not in obs and not o.parent]:
        bpy.data.objects.remove(o)
    print(q["name"], {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs})

# the colours, darker where things come close to each other
for m in bpy.data.materials:
    if m.name not in seats.COLOURS:
        print("no colour for", m.name)
        continue
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    N = nt.nodes.new
    col, ao, mul, em, o = N("ShaderNodeRGB"), N("ShaderNodeAmbientOcclusion"), N("ShaderNodeVectorMath"), N("ShaderNodeEmission"), N("ShaderNodeOutputMaterial")
    col.outputs[0].default_value = (*(min(.8, c * 1.7) for c in seats.COLOURS[m.name]), 1)      # the game's light eats dark colours
    ao.samples, ao.inputs["Distance"].default_value = 48, .07
    k = N("ShaderNodeMapRange")
    k.inputs["To Min"].default_value, k.inputs["To Max"].default_value = (.95 if m.name in ("Yellow", "Red", "Stripe") else .34), 1.0
    nt.links.new(ao.outputs["AO"], k.inputs["Value"])
    mul.operation = "SCALE"
    nt.links.new(col.outputs[0], mul.inputs[0])
    nt.links.new(k.outputs[0], mul.inputs["Scale"])
    nt.links.new(mul.outputs[0], em.inputs["Color"])
    nt.links.new(em.outputs[0], o.inputs["Surface"])
sc.render.engine, sc.cycles.samples, sc.cycles.device = "CYCLES", 8, "CPU"
paint = bpy.data.materials.new("EjectionSeat")
paint.use_nodes = True
v = paint.node_tree.nodes.new("ShaderNodeVertexColor")
v.layer_name = "Col"
p = paint.node_tree.nodes["Principled BSDF"]
p.inputs["Roughness"].default_value = .62
paint.node_tree.links.new(v.outputs["Color"], p.inputs["Base Color"])
paint.use_backface_culling = True
for root, obs in made:
    for r2, o2 in made:
        for o in o2:
            o.hide_render = r2 != root or o.name.endswith("Booms")
    for o in obs:
        o.hide_render = False
        a = o.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        o.data.color_attributes.active_color = a
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.bake(type='EMIT', target='VERTEX_COLORS')
for root, obs in made:
    for o in obs:
        o.data.materials.clear()
        o.data.materials.append(paint)
        for p_ in o.data.polygons:
            p_.material_index = 0
        o.hide_render = False
if out:
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', export_yup=True, export_animations=False, export_vertex_color='MATERIAL', export_extras=False)
    print(out, os.path.getsize(out))
if look:
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.65, .72, .8, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .9
    s = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN"))
    s.data.energy, s.rotation_euler = 4, (.8, .1, .5)
    sc.collection.objects.link(s)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.cycles.samples = 12
    sc.render.resolution_x, sc.render.resolution_y = 560, 760
    sc.view_settings.view_transform = "Standard"
    for root, obs in made:
        for k, (pos, to) in enumerate((((1.5, 2.3, 1.05), (0, .05, .34)), ((-1.9, -1.6, .9), (0, -.05, .34)), ((.55, 1.15, .75), (0, .1, .30)))):
            for r2, o2 in made:
                for o in o2:
                    o.hide_render = r2 != root or o.name.endswith("Booms" if k == 2 else ("Booms", "Straps"))
            cam.location = pos
            cam.rotation_euler = (Vector(to) - Vector(pos)).to_track_quat('-Z', 'Y').to_euler()
            cam.data.angle = math.radians(35)
            sc.render.filepath = os.path.join(look, "seat_%s_%d.png" % (root.name, k))
            bpy.ops.render.render(write_still=True)

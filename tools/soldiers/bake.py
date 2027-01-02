"""python bake.py <US|SU|HW|HE|AIR|AIRE> <cloth dir> <out dir> [size] [quick] [men]: makes one side's items, lays the light ones out on one sheet, bakes the fine ones
onto them (colour with contact shade, normals) and writes <out>/<side>_colour.png, _normal.png and <side>.blend with the light
variants, weighted to the soldiers' rig and standing in its rest pose. With "men" only that .blend is written (another mix of the same
items in items.py needs no new sheet: the layout comes out the same)."""
import os
import sys

import bpy                         # before bmesh
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import human
import items
import kit
import stuffs

side, cloth, out = sys.argv[1:4]
size = int(sys.argv[4]) if len(sys.argv) > 4 else 2048
samples = 4 if "quick" in sys.argv else 14
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
man, I = items.make(side, cloth)
DETAIL = {"HeadA": 1.9, "HeadB": 1.9, "HandsA": 1.15, "HandsB": 1.15, "PASGT": 1.0, "SSh68": 0.8, "SPH4": 1.25, "IHADSS": 1.0, "ZSh3": .9, "ZSh3Down": .9, "VisorDown": .6, "ShL": 1.2, "Headset": 1.0, "HairA": 1.0, "HairB": 1.0,
          "Board": 1.1, "Belts": 1.1, "GunBelt": .8}        # texels for what people look at

# what the vest or the web always hides needs no triangles
if side == "US":
    vest = kit.Skin(I["US_Vest"].high[0])
    jl = I["US_Uniform"].low[0]
    kit.drop_faces(jl, lambda c, n: 1.07 < c.z < 1.44 and abs(c.x) < 0.17 and vest.ray(c, n) is not None and (vest.ray(c, n) - c).length < 0.07)

# --- one light mesh per item, weighted -----------------------------------------------------------------------
W = man.weights()
names = sorted(W)
body = man.index["body"]
kd = KDTree(len(body))
for i, b in enumerate(body):
    kd.insert(man.v[b], i)
kd.balance()
M = np.stack([W[n][body] for n in names], 1)
M /= np.maximum(M.sum(1, keepdims=True), 1e-6)


def weigh(o):
    """(vertices x bones): rigid parts on their bone, the rest like the skin under them, softened."""
    n = len(o.data.vertices)
    if o["bone"]:
        w = np.zeros((n, len(names)))
        w[:, names.index(o["bone"])] = 1
        return w
    w = np.zeros((n, len(names)))
    for q in o.data.vertices:
        for _, i, d in kd.find_n(q.co, 24):
            w[q.index] += M[i] / (0.02 + d) ** 2
    w /= w.sum(1, keepdims=True)
    w[w < 0.04] = 0
    top = np.sort(w, 1)[:, -4][:, None]                      # no more than four bones each
    w[w < top] = 0
    return w / w.sum(1, keepdims=True)


lows = {}
for n, it in I.items():
    for o in it.low:
        o.vertex_groups.clear()
        w = weigh(o)
        if n.startswith("Head"):                             # the face does not bend
            k = np.array([np.clip((q.co.z - 1.52) / 0.03, 0, 1) for q in o.data.vertices])[:, None]
            h = np.zeros_like(w)
            h[:, names.index("head")] = 1
            w = w * (1 - k) + h * k
        if n.startswith("Hands"):
            k = np.array([np.clip((abs(q.co.x) - 0.57) / 0.03, 0, 1) for q in o.data.vertices])[:, None]
            h = np.zeros_like(w)
            h[np.arange(len(w)), [names.index("hand_L" if q.co.x > 0 else "hand_R") for q in o.data.vertices]] = 1
            w = w * (1 - k) + h * k
        for b, name in enumerate(names):
            i = np.nonzero(w[:, b])[0]
            if len(i):
                g = o.vertex_groups.new(name=name)
                for v in i:
                    g.add([int(v)], float(w[v, b]), "REPLACE")
        o.data.materials.clear()
        for p in o.data.polygons:
            p.use_smooth = True
    l = kit.join(it.low, n + "_light")
    l.data.set_sharp_from_angle(angle=1.25)
    lows[n] = l

# --- the sheet ----------------------------------------------------------------------------------------------------
L = list(lows.values())
bpy.ops.object.select_all(action="DESELECT")
for n, o in lows.items():
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    o.data.uv_layers.new(name="UV")
    kit.active(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.45 if n.startswith(("Head", "Hands")) else 1.25, island_margin=0.0, area_weight=0.6, correct_aspect=False, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
for o in L:
    o.select_set(True)
bpy.context.view_layer.objects.active = L[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.average_islands_scale()
bpy.ops.object.mode_set(mode="OBJECT")
for n, o in lows.items():
    uv = o.data.uv_layers[0].data
    for d in uv:
        d.uv = d.uv * DETAIL.get(n, 1.0)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=7.0 / 2048, shape_method="CONCAVE")
bpy.ops.object.mode_set(mode="OBJECT")
area = sum(p.area for o in L for p in o.data.polygons)
print("light triangles", {n: kit.tris(o) for n, o in lows.items()}, "surface %.2f m2" % area)

# --- baking ---------------------------------------------------------------------------------------------------------
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = samples
sc.cycles.use_denoising = False
sc.render.bake.margin = 3
sc.render.bake.margin_type = "EXTEND"
sheet = bpy.data.materials.new("Soldier" + side)
sheet.use_nodes = True
tex = sheet.node_tree.nodes.new("ShaderNodeTexImage")
sheet.node_tree.nodes.active = tex
for o in L:
    o.data.materials.append(sheet)
# what casts its contact shade on what
WITH = {"US_Uniform": ("US_Vest", "US_Web"), "US_Vest": ("US_Web", "US_Uniform"), "US_Web": ("US_Vest", "US_Uniform"), "HeadA": ("PASGT", "SSh68", "Helmet", "Mask", "HairA"), "HeadB": ("PASGT", "SSh68"),
        "SU_Uniform": ("SU_Web",), "Suit": ("Gear",), "Gear": ("Suit",), "Vest": ("Suit", "Belts"), "Armour": ("Suit", "GunBelt"), "Belts": ("Suit",), "GunBelt": ("Suit",), "Board": ("Suit",), "SPH4": ("HeadA",), "ZSh3": ("ShL",), "ZSh3Down": ("ShL",),
        "ShL": ("HeadA",), "SU_Web": ("SU_Uniform",)}
CREW = side in ("HW", "HE", "AIR", "AIRE")               # these carry how dull each thing is as well
for what, kind in (("emit", "EMIT"), ("bsdf", "NORMAL"), ("rough", "EMIT"))[:0 if "men" in sys.argv else 3 if CREW else 2]:
    stuffs.wire(what)
    px = size // 2 if what == "rough" else size
    im = bpy.data.images.new(side + what, px, px, float_buffer=kind == "NORMAL", is_data=what != "emit")
    im.generated_color = (0.5, 0.5, 1, 1) if kind == "NORMAL" else (0.2, 0.2, 0.14, 1)
    tex.image = im
    sc.cycles.samples = samples if what == "emit" else 4 if what == "bsdf" else 1
    for n, it in I.items():
        for k, other in I.items():
            for o in other.high:
                o.hide_render = not (k == n or k in WITH.get(n, ()))
            lows[k].hide_render = k != n
        kit.active(lows[n])
        for o in it.high:
            o.select_set(True)
        reach = 0.030 if n in ("US_Uniform", "SU_Uniform", "Suit", "Gear", "Vest", "Armour", "Belts") else 0.022
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=reach, max_ray_distance=reach * 2.2, margin=3, use_clear=False)
    path = "%s/%s_%s.png" % (out, side, {"emit": "colour", "bsdf": "normal", "rough": "rough"}[what])
    im.filepath_raw, im.file_format = path, "PNG"
    im.save()
    print("baked", path)

# --- back to the rest pose: the arms come down ----------------------------------------------------------------------
for o in L:
    g = {v.index: v.name for v in o.vertex_groups}
    for q in o.data.vertices:
        p = np.array(q.co)
        acc, tot = np.zeros(3), 0.0
        for e in q.groups:
            b = g[e.group]
            arm = b.startswith(("upper_arm", "forearm", "hand"))
            s = 1 if b.endswith("_L") else -1
            acc += e.weight * (human.spread(p, s, True) if arm else p)
            tot += e.weight
        q.co = Vector(acc / tot)
    if o.name.endswith("Uniform_light"):                    # lowering the arms heaps the cloth up on the shoulders: settle it
        g = o.vertex_groups.new(name="settle")
        for q in o.data.vertices:
            d = min((q.co - Vector((0.215 * s, 0.02, 1.455))).length for s in (1, -1))
            if d < 0.13:
                g.add([q.index], min(1.0, (0.13 - d) / 0.06), "REPLACE")
        kit.apply(o, "SMOOTH", iterations=5, factor=0.5, vertex_group="settle")
        o.vertex_groups.remove(o.vertex_groups["settle"])
def apart(under, over, gap, sink=True):
    """What is worn over something lies clear of it everywhere, also where both are coarse."""
    for _ in range(3):
        for moved, still, sign in ((over, under, 1), (under, over, -1))[:2 if sink else 1]:
            t = BVHTree.FromPolygons([q.co.copy() for q in still.data.vertices], [tuple(p.vertices) for p in still.data.polygons])
            for q in moved.data.vertices:
                at, n, _, d = t.find_nearest(q.co, 0.035)
                if at is None:
                    continue
                h = (q.co - at).dot(n)
                if sign * h < gap and (sign > 0 or abs(h) > 0.8 * d):      # past the other's edge nothing is in the way
                    q.co += n * (sign * gap - h)
        over.data.update()
        under.data.update()


for name, parts in items.VARIANTS[side].items():
    cs = [kit.copy(lows[p], name + "_part") for p in parts]
    by = dict(zip(parts, cs))
    for vest in ("Vest", "Armour"):
        if vest in by:
            apart(by["Suit"], by[vest], 0.011)
    for belts in ("Belts", "GunBelt"):
        if belts in by:
            apart(by["Vest" if "Vest" in by else "Armour" if "Armour" in by else "Suit"], by[belts], 0.004, False)
    o = kit.join(cs, name)
    o.data.name = name
    o.hide_render = False
    print("variant", name, kit.tris(o))
keep = {bpy.data.objects[n] for n in items.VARIANTS[side]}
for o in keep:
    o.data.materials[0].node_tree.nodes.remove(o.data.materials[0].node_tree.nodes[tex.name]) if tex.name in sheet.node_tree.nodes else None
bpy.data.libraries.write("%s/%s.blend" % (out, side), keep)
print("done")

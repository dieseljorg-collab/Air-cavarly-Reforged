"""python snow.py <repo>: the white oversuits the soldiers of both sides wear in winter. Writes textures/soldiers/us_snow.png and
su_snow.png for SoldierLook's winter shader, laid out like the colour sheets: red = how much of the white cloth covers this spot
(jacket, trousers, collar, vest and the cover on the headgear; not skin, boots, webbing, packs), green = its shade in the folds
and under the gear, baked by Cycles from the finished men in parts/. Needs bpy, numpy, scipy, pillow."""
import os
import sys

import bpy
import numpy as np
from PIL import Image
from scipy import ndimage

REPO = os.path.abspath(sys.argv[1])
SIZE = 1024


def loose(me):
    par = list(range(len(me.vertices)))

    def root(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    for e in me.edges:
        par[root(e.vertices[0])] = root(e.vertices[1])
    return [root(p.vertices[0]) for p in me.polygons]


def covered(area, lo, hi):
    """Is this loose part of a man cloth that the white suit replaces?"""
    if lo[2] > 1.58:
        return True                                  # helmet, hat, cap
    if lo[2] > 1.4 and area < 0.09 and hi[0] - lo[0] < 0.25 and area > 0.05:
        return True                                  # collar
    return area > 0.45                               # jacket, trousers, vest


for side in ("US", "SU"):
    bpy.ops.wm.open_mainfile(filepath="%s/tools/soldiers/parts/%s.blend" % (REPO, side))
    sc = bpy.context.scene
    men = [o for o in bpy.data.objects if o.type == "MESH"]
    for o in men:
        if o.name not in sc.collection.all_objects:
            sc.collection.objects.link(o)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.render.bake.margin = 6
    world = sc.world or bpy.data.worlds.new("w")
    world.light_settings.distance = 0.12     # folds and straps, not one leg shading the other
    sc.world = world
    shade = np.zeros((SIZE, SIZE))
    have = np.zeros((SIZE, SIZE), bool)
    mask = np.zeros((SIZE, SIZE))
    for o in men:
        me = o.data
        root = np.array(loose(me))
        co = np.array([v.co[:] for v in me.vertices])
        white = {}
        for r in np.unique(root):
            f = np.nonzero(root == r)[0]
            vs = np.unique([v for i in f for v in me.polygons[i].vertices])
            area = sum(me.polygons[i].area for i in f)
            white[r] = covered(area, co[vs].min(0), co[vs].max(0))
        for x in men:
            x.hide_render = x != o
        im = {}
        for what in ("AO", "EMIT"):
            i = bpy.data.images.new("b" + what, SIZE, SIZE, alpha=True, float_buffer=True, is_data=True)
            i.generated_color = (0, 0, 0, 0)
            im[what] = i
        for m, v in (("dark", 0.0), ("white", 1.0)):
            mat = bpy.data.materials.new(m)
            mat.use_nodes = True
            nt = mat.node_tree
            nt.nodes.clear()
            out = nt.nodes.new("ShaderNodeOutputMaterial")
            em = nt.nodes.new("ShaderNodeEmission")
            em.inputs[0].default_value = (v, v, v, 1)
            nt.links.new(em.outputs[0], out.inputs[0])
            nt.nodes.new("ShaderNodeTexImage").name = "to"
            if m == "dark":
                me.materials.clear()
            me.materials.append(mat)
        me.polygons.foreach_set("material_index", [int(white[r]) for r in root])
        for x in men:
            x.select_set(x == o)
        bpy.context.view_layer.objects.active = o
        for what in ("AO", "EMIT"):
            for mat in me.materials:
                n = mat.node_tree.nodes["to"]
                n.image = im[what]
                mat.node_tree.nodes.active = n
            bpy.ops.object.bake(type=what)
        ao, em = (np.array(im[w].pixels[:]).reshape(SIZE, SIZE, 4)[::-1] for w in ("AO", "EMIT"))
        new = (em[..., 3] > 0) & ~have
        shade[new] = ao[new, 0]
        mask[new] = em[new, 0]
        have |= new
        for i in im.values():
            bpy.data.images.remove(i)
    # round the islands, so that the smaller mipmaps do not take in the gaps
    near = ndimage.distance_transform_edt(~have, return_distances=False, return_indices=True)
    shade, mask = shade[tuple(near)], mask[tuple(near)]
    out = np.stack([mask, np.clip(shade, 0, 1), np.zeros_like(mask)], -1)
    Image.fromarray((out * 255).round().astype("uint8")).save("%s/textures/soldiers/%s_snow.png" % (REPO, side.lower()), optimize=True)
    print(side, "white share of the sheet %.2f" % mask[have].mean(), "shade", np.percentile(shade[have], [5, 50, 95]).round(2))

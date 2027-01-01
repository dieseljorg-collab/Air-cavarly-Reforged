"""python build.py <work dir>: puts the finished guns with their hands into models/marine_viewmodels.glb and their sheets into
textures/marine. Run after stage_guns.py (all four), stage_hands.py and stage_hold.py (all four), see README.md."""
import json
import os
import sys

import smith as S
from PIL import Image
import numpy as np
from scipy.ndimage import distance_transform_edt

bpy = S.bpy
work = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "..", "..")
S.reset()
for which in ("m16", "car15", "m249", "m21"):
    info = json.load(open("%s/%s.json" % (work, which)))
    base = info["name"]
    with bpy.data.libraries.load("%s/%s_held.blend" % (work, which)) as (src, dst):
        dst.objects = [n for n in src.objects if n.startswith(base)]
    obs = {o.name.split(".")[0]: o for o in dst.objects}
    for o in obs.values():
        bpy.context.scene.collection.objects.link(o)
    body = obs.pop(base)
    for k, v in info["marks"].items():
        e = bpy.data.objects.new("%s_%s" % (base, k), None)
        bpy.context.scene.collection.objects.link(e)
        e.location = v
        e.parent = body
    for n, o in obs.items():
        o.parent = body
        if n.endswith("_Cover"):                           # it swings about its hinge
            p = S.Vector(info["marks"]["CoverHinge"])
            o.data.transform(S.Matrix.Translation(-p))
            o.location = p
    print(base, sum(S.tris(o) for o in obs.values()) + S.tris(body), "triangles in all")
for m in bpy.data.materials:                                # the game paints them (marine_viewmodel.gd)
    m.node_tree.nodes.clear() if m.node_tree else None
for im in list(bpy.data.images):
    bpy.data.images.remove(im)
bpy.ops.export_scene.gltf(filepath=os.path.join(GAME, "models", "marine_viewmodels.glb"), export_format="GLB", export_yup=True,
                          export_apply=False, export_animations=False, export_materials="PLACEHOLDER", export_attributes=False, export_vertex_color="NONE")
out = os.path.join(GAME, "textures", "marine")
os.makedirs(out, exist_ok=True)
for sheet in ("m16", "car15", "m249", "m21", "hands_us", "hands_aircrew"):
    near = None
    for k in ("orm", "colour", "normal"):
        im = bpy.data.images.load("%s/%s_%s.png" % (work, sheet, k))
        if k != "colour":
            im.colorspace_settings.name = "Non-Color"
        n = im.size[0]
        a = np.empty(n * n * 4, np.float32)
        im.pixels.foreach_get(a)
        a = a.reshape(n, n, 4)[::-1, :, :3]
        if k == "orm":                                     # nothing baked has a shade under 0.3: the rest is the empty ground
            near = distance_transform_edt(a[..., 0] < 0.2, return_distances=False, return_indices=True)
        if k == "colour" and np.mean(a.max(2) > 0.06) < 0.35:
            raise SystemExit("%s: most of the sheet is empty, look at its layout" % sheet)
        a = a[near[0], near[1]]                            # every empty spot takes its nearest neighbour, or edges glitter in the game
        p = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
        want = {"colour": n, "normal": 1024, "orm": n // 2}[k]
        if want != n:
            p = p.resize((want, want), Image.LANCZOS)
        p.save("%s/%s_%s.png" % (out, sheet, k), optimize=True)
print("done")

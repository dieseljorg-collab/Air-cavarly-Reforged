"""python stage_guns.py <work dir> <gun> [sheet size] [samples]: models one gun, lays it out on its sheet and bakes it.
Guns: m16 car15 m249 m21"""
import json
import sys
import time

import smith as S

work, which = sys.argv[1:3]
size, samples = int((sys.argv + [2048] * 3)[3]), int((sys.argv + [0, 24])[4] if len(sys.argv) > 4 else 24)
t = time.time()
S.reset()
import m16
import m249
import m21
g = {"m16": m16.m16a2, "car15": m16.car15, "m249": m249.m249, "m21": m21.m21}[which]()
parts = g.finish()
print(which, {k: S.tris(o) for k, o in parts.items()}, "%.0f s" % (time.time() - t))
json.dump({"name": g.name, "marks": {k: list(v) for k, v in g.marks.items()}}, open("%s/%s.json" % (work, which), "w"))
eye = S.Vector((-0.05, -0.28, 0.13))
S.unwrap(list(parts.values()), lambda c: 1 / (0.30 + (c - eye).length))
print(which, "laid out %.0f s" % (time.time() - t))
alone = [k for k in parts if k in ("M203", "PeepFine", "Mag")]      # not there together with the others, or taken out
S.bake([[o for k, o in parts.items() if k not in alone]] + [[parts[k]] for k in alone], size, samples, "%s/%s" % (work, which))
m = S.sheet_material(which, "%s/%s" % (work, which))
for o in parts.values():
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.material_index = 0
S.bpy.ops.wm.save_as_mainfile(filepath="%s/%s.blend" % (work, which), compress=True)
print(which, "baked %.0f s" % (time.time() - t))

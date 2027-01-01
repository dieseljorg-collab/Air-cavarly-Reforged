"""python stage_guns.py <work dir> <gun>: models one gun and saves it, unbaked. Guns: m16 car15 m249 m21"""
import json
import sys

import smith as S

work, which = sys.argv[1:3]
S.reset()
import m16
import m249
import m21
g = {"m16": m16.m16a2, "car15": m16.car15, "m249": m249.m249, "m21": m21.m21}[which]()
parts = g.finish()
print(which, {k: S.tris(o) for k, o in parts.items()})
json.dump({k: list(v) for k, v in g.marks.items()}, open("%s/%s.json" % (work, which), "w"))
S.bpy.ops.wm.save_as_mainfile(filepath="%s/%s.blend" % (work, which), compress=True)

"""python stage_hold.py <work dir> <gun>: puts the two hands on a baked gun (after stage_guns.py and stage_hands.py)."""
import json
import sys

import smith as S
import hands as H

work, which = sys.argv[1:3]
S.bpy.ops.wm.open_mainfile(filepath="%s/%s.blend" % (work, which))
info = json.load(open("%s/%s.json" % (work, which)))
base = info["name"]
for o in [o for o in S.bpy.data.objects if "_Hand" in o.name]:
    S.bpy.data.objects.remove(o)
with S.bpy.data.libraries.load("%s/hands.blend" % work) as (src, dst):
    dst.objects = ["hand", "sleeve"]
flat, sleeve = dst.objects
for o in (flat, sleeve):
    S.bpy.context.scene.collection.objects.link(o)
hand = H.Hand()
parts = {o.name[len(base):].lstrip("_"): o for o in S.bpy.data.objects if o.name.startswith(base)}


class Packed:                                            # the same mesh with its place on the sheet
    def __call__(self, v, name="hand"):
        o = S.copy(flat)
        o.name = name
        o.data.vertices.foreach_set("co", v.ravel())
        o.data.update()
        return o


hand.mesh = Packed()
JOBS = {"m16": (("HandR", "M16", False, ("M203", "PeepFine")), ("HandL", "M16", True, ("M203", "PeepFine")), ("HandL203", "M203", True, ("Guard", "PeepFine"))),
        "car15": (("HandR", "CAR15", False, ()), ("HandL", "CAR15", True, ())),
        "m249": (("HandR", "M249", False, ()), ("HandL", "M249", True, ())),
        "m21": (("HandR", "M21", False, ()), ("HandL", "M21", True, ()))}[which]
for name, key, left, without in JOBS:
    h, s = H.hold(hand, sleeve, [o for k, o in parts.items() if k not in without], key, left, name)
    o = S.join(h, s)
    for a in [a.name for a in o.data.attributes if a.name in ("joint", "back", "red", "nail")]:
        o.data.attributes.remove(o.data.attributes[a])
    S.mod(o, "TRIANGULATE", quad_method="BEAUTY")
    o.name = "%s_%s" % (base, name)
    print(which, o.name, S.tris(o))
S.bpy.data.objects.remove(flat)
S.bpy.data.objects.remove(sleeve)
S.bpy.ops.wm.save_as_mainfile(filepath="%s/%s_held.blend" % (work, which), compress=True)

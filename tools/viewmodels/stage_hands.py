"""python stage_hands.py <work dir> [sheet size] [samples]: the hand and the sleeve once, lying relaxed, with the two looks
baked (the Marine's bare hands and BDU, the airman's gloves and flight suit); stage_hold.py then puts them on each gun."""
import sys
import time

import smith as S

work = sys.argv[1]
size, samples = int((sys.argv + [1024] * 2)[2]), int((sys.argv + [0, 0, 24])[3] if len(sys.argv) > 3 else 24)
t = time.time()
S.reset()
import hands as H
hand = H.Hand()
h = hand.mesh(hand.relaxed(), "hand")
k = S.scale_of(h)
for l in h.data.uv_layers[0].data:
    l.uv = l.uv * k * 1.45                                 # finer than the cloth
s = H.sleeve()
s.name = "sleeve"
s.data.transform(S.Matrix.Translation(S.Vector(hand.wrist)))
S.pack([h, s], 26 / 1024)                               # wide apart: what is baked round the edge of one piece must not reach the next
print("hands", S.tris(h), S.tris(s), "%.0f s" % (time.time() - t))
for look, skin, cloth in (("us", "skin", "woodland"), ("aircrew", "nomex", "flight")):
    S._made.clear()
    h.data.materials.clear()
    h.data.materials.append(S.stuff(skin))
    for i, x in enumerate((cloth, "button")):
        s.data.materials[i] = S.stuff(x)
    S.bake([[h, s]], size, samples, "%s/hands_%s" % (work, look), 6)
s.data.transform(S.Matrix.Translation(-S.Vector(hand.wrist)))
m = S.sheet_material("hands", "%s/hands_us" % work)
for o in (h, s):
    o.data.materials.clear()
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.material_index = 0
S.bpy.ops.wm.save_as_mainfile(filepath="%s/hands.blend" % work, compress=True)
print("hands baked %.0f s" % (time.time() - t))

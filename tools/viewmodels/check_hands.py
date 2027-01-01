"""python check_hands.py <work dir> [gun ...]: looks for skin and cloth inside the weapon, with the real surfaces (not the hulls
the fingers were closed on), and for cartridges standing out of the M249's box. Lists every hand with how many of its points
lie in which part and how deep; exits with 1 if anything goes deeper than a fingertip may press in (3 mm), or on a pistol
grip the palm and the roots of the fingers, which are soft and hidden there (PRESS in hands.py)."""
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import hands as H

work = sys.argv[1]
ALLOWED = 0.003
WITHOUT = {"HandL": ("M203",), "HandL203": ("Guard",), "HandR": ()}
bad = 0
hand = H.Hand()
soft = H.PRESS * (hand.w["palm"] + sum(hand.w["finger%d-1" % f] for f in (1, 3, 4, 5)))      # its points come first in the mesh


def pieces(o):
    """The closed shells an object is made of."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    left, out = set(bm.verts), []
    while left:
        todo, got = [left.pop()], []
        while todo:
            v = todo.pop()
            got.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w in left:
                    left.remove(w)
                    todo.append(w)
        s = set(got)
        at = {v: i for i, v in enumerate(got)}
        out.append(([v.co.copy() for v in got], [[at[v] for v in f.verts] for f in bm.faces if f.verts[0] in s]))
    bm.free()
    return out


def inside(tree, p):
    votes = 0
    for d in (Vector((0.13, 0.27, 0.95)), Vector((-0.91, 0.21, 0.35)), Vector((0.31, -0.93, 0.2))):
        q, n = p, 0
        for _ in range(40):
            hit = tree.ray_cast(q, d)
            if hit[0] is None:
                break
            n += 1
            q = hit[0] + d * 1e-6
        votes += n % 2
    return votes >= 2


for which in sys.argv[2:] or ("m16", "car15", "m249", "m21"):
    bpy.ops.wm.open_mainfile(filepath="%s/%s_held.blend" % (work, which))
    obs = {o.name.split("_", 2)[2] if o.name.count("_") > 1 else "body": o for o in bpy.data.objects if o.type == "MESH"}
    shells = []
    for k, o in obs.items():
        if "Hand" in k:
            continue
        for vs, fs in pieces(o):
            a = np.array(vs)
            shells.append((k, a.min(0), a.max(0), BVHTree.FromPolygons(vs, fs)))
    for k, o in obs.items():
        if "Hand" not in k:
            continue
        give = soft if k == "HandR" and which != "m21" else ()
        co = np.array([v.co for v in o.data.vertices])
        found = {}
        for v in o.data.vertices:
            for part, lo, hi, tree in shells:
                if part in WITHOUT[k] or (part == "M203" and k == "HandR"):
                    continue
                p = np.array(v.co)
                if (p > lo).all() and (p < hi).all() and inside(tree, v.co):
                    d = tree.find_nearest(v.co)[3] - (give[v.index] if v.index < len(give) else 0)
                    n, deep, at = found.get(part, (0, 0, None))
                    found[part] = (n + 1, max(d, deep), tuple(round(x, 3) for x in v.co) if d > deep else at)
        for part, (n, d, at) in found.items():
            flag = d > ALLOWED
            bad += flag
            print("%s %s in %s: %d points, %.1f mm deep at %s%s" % (which, k, part, n, d * 1000, at, "  <-- TOO DEEP" if flag else ""))
        skin = pieces(o)                                   # and the other way round: thin things standing in a finger
        for vs, fs in skin:
            a = np.array(vs)
            if len(a) < 800:
                continue
            tree, lo, hi = BVHTree.FromPolygons(vs, fs), a.min(0), a.max(0)
            for part, b in obs.items():
                if "Hand" in part or part in WITHOUT[k] or (part == "M203" and k == "HandR"):
                    continue
                worst = (0, None)
                for v in b.data.vertices:
                    p = np.array(v.co)
                    if (p > lo).all() and (p < hi).all() and inside(tree, v.co):
                        near, _, _, d = tree.find_nearest(v.co)
                        if len(give):
                            i = int(np.argmin(((co - np.array(near)) ** 2).sum(1)))
                            d -= give[i] if i < len(give) else 0
                        worst = max(worst, (d, tuple(round(x, 3) for x in v.co)))
                if worst[0] > ALLOWED:
                    bad += 1
                    print("%s %s: the %s stands %.1f mm into it at %s  <-- TOO DEEP" % (which, k, part, worst[0] * 1000, worst[1]))
        if not found:
            print(which, k, "clear")
    if "Belt" in obs:
        m = np.array([v.co for v in obs["Mag"].data.vertices])
        b = np.array([v.co for v in obs["Belt"].data.vertices])
        top = m[:, 2].max()
        low = b[b[:, 2] < top]
        out = ((low < m.min(0) - 1e-5) | (low > m.max(0) + 1e-5))[:, :2].any(1).sum()
        bad += out > 0
        print("m249 belt: %d points beside its box%s" % (out, "  <-- WRONG" if out else ""))
print("faults:", bad)
sys.exit(bad > 0)

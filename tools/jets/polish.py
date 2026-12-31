"""What makes the jets look finished, for every builder of tools/jets/: frames bent out of one smooth strip (canopy bows,
sills, posts), the screws in them, rear view mirrors, and the soft shade in corners, worked out once and kept in the
corners' colours, so that the phone pays nothing for it."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import heli_lib as S
import mil_lib as K


def smooth(pts, n):
    """n + 1 points at even steps along a curve through `pts`."""
    p = np.array([tuple(q) for q in pts], float)
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    keep = [0] + [i for i in range(1, len(arc)) if arc[i] > arc[i - 1] + 1e-7]
    p, arc = p[keep], arc[keep]
    f = [K.pchip(list(arc), list(p[:, k])) for k in range(3)]
    return [Vector([g(arc[-1] * i / n) for g in f]) for i in range(n + 1)]


def strip(name, pts, outs, w, d, mats, sink=.3, sides=14):
    """A frame member along model points `pts`: `w` across, `d` deep, its corners rounded; `outs` look away from the
    pilot. mats: outside, rubber edge, inside. `sink`: the share of the depth that lies outside the glass."""
    n, v, f, mi = len(pts), [], [], []
    prof = []
    for k in range(sides):                             # a flat bar with round edges
        a = 2 * math.pi * k / sides
        c, s = math.cos(a), math.sin(a)
        r = (abs(c) ** 4.5 + abs(s) ** 4.5) ** (-1 / 4.5)
        prof.append((w / 2 * r * c, d / 2 * r * s))
    for i, (p, o) in enumerate(zip(pts, outs)):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        o = (o - t * o.dot(t)).normalized()
        b = t.cross(o)
        for x, y in prof:
            v.append(p + b * x + o * (y - d / 2 + d * sink))
    for i in range(n - 1):
        for k in range(sides):
            j = (k + 1) % sides
            f.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
            y = (prof[k][1] + prof[j][1]) / d
            mi.append(0 if y > .16 else 1 if y > -.36 else 2)
    f += [tuple(range(sides))[::-1], tuple(range((n - 1) * sides, n * sides))]
    mi += [0, 0]
    ob = S.mesh_object(name, v, f, mats[0], True)
    for m in mats[1:]:
        ob.data.materials.append(m)
    ob.data.polygons.foreach_set("material_index", mi)
    S.fix_normals(ob)
    ob.data.set_sharp_from_angle(angle=math.radians(50))
    return ob


def arch(half, n):
    """The whole bow from its starboard half (crown to sill, model points), and which way is out at each point."""
    h = smooth(half, n)
    pts = [Vector((-p.x, p.y, p.z)) for p in reversed(h[1:])] + h
    outs = []
    for i in range(len(pts)):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        outs.append(Vector((-t.z, 0, t.x)))
    return pts, outs


def screws(name, pts, outs, step, depth, mat, r=.0042, off=0.0):
    """Flat screw heads along the inside of a strip, `depth` in from its glass line."""
    p = np.array([tuple(q) for q in pts])
    arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    v, f = [], []
    k = int(arc[-1] / step)
    for i in range(k + 1):
        a = (arc[-1] - k * step) / 2 + i * step
        j = min(int(np.searchsorted(arc, a, side="right")) - 1, len(pts) - 2)
        t = (a - arc[j]) / (arc[j + 1] - arc[j])
        c = Vector(p[j] + (p[j + 1] - p[j]) * t)
        ax = (pts[j + 1] - pts[j]).normalized()
        o = outs[j].lerp(outs[j + 1], t)
        o = (o - ax * o.dot(ax)).normalized()
        b = ax.cross(o)
        c = c - o * depth + b * off
        q = len(v)
        v += [c + (ax * math.cos(math.pi * m / 3) + b * math.sin(math.pi * m / 3)) * r for m in range(6)]
        f.append(tuple(range(q, q + 6)))
    ob = S.mesh_object(name, v, f, mat, False)
    want = -outs[len(outs) // 2]
    mid = f[len(f) // 2]
    if ob.data.polygons[len(f) // 2].normal.dot(want) < 0 and mid:
        ob.data.flip_normals()
    return ob


def mirror(at, back, up, w, h, frame, glass):
    """A small rear view mirror: a dished case and the glass in it, seen from `back`."""
    z = Vector(back).normalized()
    y = (Vector(up) - z * Vector(up).dot(z)).normalized()
    x = y.cross(z)
    at = Vector(at)
    ring = lambda sx, sy, e, n=36: [at + x * (sx / 2 * r * math.cos(a)) + y * (sy / 2 * r * math.sin(a)) + z * e        # noqa: E731
                                    for a in (2 * math.pi * k / n for k in range(n)) for r in [(abs(math.cos(a)) ** 5 + abs(math.sin(a)) ** 5) ** -.2]]
    n = 36
    v = ring(w * .7, h * .6, -.018) + ring(w, h, -.006) + ring(w, h, .004) + ring(w * .93, h * .87, .004) + ring(w * .92, h * .85, .001)
    f = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(4) for i in range(n)] + [tuple(range(n))[::-1]]
    case = S.mesh_object("mirrorcase", v, f, frame, True)
    case.data.set_sharp_from_angle(angle=math.radians(40))
    g = S.mesh_object("mirrorglass", ring(w * .92, h * .85, .001), [tuple(range(n))], glass, False)
    return [case, g]


def cosine_rays(n):
    out = []
    for i in range(n):
        r, a = math.sqrt((i + .5) / n), i * math.pi * (3 - math.sqrt(5))
        out.append((r * math.cos(a), r * math.sin(a), math.sqrt(1 - r * r)))
    return out


def right_way_out(root):
    """Turns every closed part whose faces look inward (the game shows only the far inner side of such a part)."""
    done = 0
    for me in {o.data for o in root.children_recursive if o.type == 'MESH' and o.data.polygons}:
        co = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", co); co = co.reshape(-1, 3)
        at = np.unique(np.round(co, 5), axis=0, return_inverse=True)[1].reshape(-1).tolist()      # points at one place count as one
        root_of = list(range(max(at) + 1))

        def top(i):
            while root_of[i] != i:
                root_of[i] = root_of[root_of[i]]; i = root_of[i]
            return i
        for q in me.polygons:
            a = top(at[q.vertices[0]])
            for v in q.vertices:
                root_of[top(at[v])] = a
        groups, turn = {}, []
        for q in me.polygons:
            groups.setdefault(top(at[q.vertices[0]]), []).append(q.index)
        for part in groups.values():
            edges, vol, c = {}, 0.0, co[me.polygons[part[0]].vertices[0]]
            for i in part:
                vs = list(me.polygons[i].vertices); v = co[vs] - c
                vol += sum(float(np.dot(v[0], np.cross(v[k], v[k + 1]))) for k in range(1, len(v) - 1)) if len(part) < 4000 else 0
                for j, k in zip(vs, vs[1:] + vs[:1]):
                    if at[j] != at[k]:
                        edges[(at[j], at[k])] = edges.get((at[j], at[k]), 0) + 1
            if vol < -1e-7 and all((k, j) in edges for j, k in edges):
                turn += part; done += 1
        if turn:
            bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
            bmesh.ops.reverse_faces(bm, faces=[bm.faces[i] for i in turn]); bm.to_mesh(me); bm.free()
    if done:
        print("turned the right way out:", done)


def shade_corners(root, rays=40, reach=1.6, dark=.34, skip=("Glass", "Missile", "Bomb", "Store")):
    """Colours every corner by how much of the sky its surface sees; glass and loads throw no shade of this kind."""
    bpy.context.view_layer.update()
    obs = [o for o in root.children_recursive if o.type == 'MESH' and o.data.polygons]
    vs, fs = [], []
    for o in obs:
        nm = o.name + "/" + (o.parent.name if o.parent else "")
        if any(s in nm for s in skip) or "Load" in nm:
            continue
        glass = {i for i, m in enumerate(o.data.materials) if m and "Glass" in m.name}
        q, mw = len(vs), o.matrix_world
        vs += [mw @ v.co for v in o.data.vertices]
        fs += [tuple(q + i for i in p.vertices) for p in o.data.polygons if p.material_index not in glass]
    tree = BVHTree.FromPolygons(vs, fs, all_triangles=False)
    dirs = cosine_rays(rays)
    for o in obs:
        me, mw = o.data, o.matrix_world
        rot = mw.to_3x3()
        at = me.color_attributes.get("Shade") or me.color_attributes.new("Shade", 'BYTE_COLOR', 'CORNER')
        if "Glass" in o.name:
            at.data.foreach_set("color", [1.0] * (4 * len(me.loops)))
            continue
        nrm = me.corner_normals
        seen, val, near = {}, [0.0] * len(me.loops), {}
        for li, lp in enumerate(me.loops):
            n0 = nrm[li].vector
            key = (lp.vertex_index, round(n0.x, 1), round(n0.y, 1), round(n0.z, 1))
            if key not in seen:
                n = (rot @ n0).normalized()
                p = mw @ me.vertices[lp.vertex_index].co + n * .012
                x = n.orthogonal().normalized()
                y = n.cross(x)
                shut = inside = 0.0
                for a, b, c in dirs:
                    d = x * a + y * b + n * c
                    hit, hn, _, dist = tree.ray_cast(p, d, reach)
                    if hit is not None:
                        shut += (1 - dist / reach) ** .8
                        inside += hn.dot(d) > 0
                seen[key] = None if inside > rays * .55 else 1 - shut / rays
            val[li] = seen[key]
        # a corner that lies inside something else takes the shade of its neighbours
        for p in me.polygons:
            ok = [val[i] for i in p.loop_indices if val[i] is not None]
            for i in p.loop_indices:
                if val[i] is None:
                    near.setdefault(me.loops[i].vertex_index, []).append(sum(ok) / len(ok) * .8 if ok else .5)
        col = []
        for li, lp in enumerate(me.loops):
            v = val[li]
            if v is None:
                q = near[lp.vertex_index]
                v = sum(q) / len(q)
            v = dark + (1 - dark) * min(max(v, 0), 1) ** .85
            col += [v, v, v, 1.0]
        at.data.foreach_set("color", col)              # linear, as the game multiplies it
        me.color_attributes.active_color = at
        me.color_attributes.render_color_index = me.color_attributes.find("Shade")
    print("shade", len(fs), "faces")

"""Mechanical detail for the imported helicopters (the Venom refinement applied to the imports).

The Sketchfab models are good outside but often leave out, or freeze, the moving machinery:
the hub sitting in a static mesh, pitch links ending in a hole in the deck, no swashplate.
These helpers add it in our own geometry and put each part on the right animated node:

  spin_head(...)     move the import's hub, mast and pitch links onto the rotor's spin node
  swashplate(...)    rotating ring (spins, under the pitch links) + stationary ring, three
                     servo actuators and both scissor links
  fries_bar(...)     fast-rope (FRIES) bar over a cabin door
  seat_check(...)    loose pieces that touch nothing: report (and optionally snap) them
"""
import math

import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import heli_lib as S


def mats():
    return {
        "swash": S.material("MECH_Swash", (0.30, 0.31, 0.32), 0.45, 0.7),
        "servo": S.material("MECH_Servo", (0.22, 0.23, 0.22), 0.5, 0.4),
        "chrome": S.material("MECH_Chrome", (0.78, 0.78, 0.80), 0.15, 1.0),
        "dark": S.material("MECH_Dark", (0.05, 0.05, 0.05), 0.6),
        "steel": S.material("MECH_Steel", (0.45, 0.46, 0.47), 0.35, 0.9),
        "boot": S.material("MECH_Boot", (0.06, 0.06, 0.06), 0.9),
    }


def _ring(name, c, r_out, r_in, z0, z1, mat, segs=36):
    """A flat annulus (washer) between heights z0 and z1 around centre c (x, y)."""
    verts, faces = [], []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        ca, sa = math.cos(a), math.sin(a)
        for r in (r_out, r_in):
            for z in (z0, z1):
                verts.append((c[0] + r * ca, c[1] + r * sa, z))
    for k in range(segs):
        i, j = 4 * k, 4 * ((k + 1) % segs)
        # outer wall, inner wall, top, bottom (index: 0 out-low, 1 out-high, 2 in-low, 3 in-high)
        faces += [(i, j, j + 1, i + 1), (i + 2, i + 3, j + 3, j + 2), (i + 1, j + 1, j + 3, i + 3), (i, i + 2, j + 2, j)]
    return S.mesh_object(name, verts, faces, mat, smooth=True)


def spin_head(interior, spin, hub_xy, z_min, r_max, name):
    """Parts of a static import mesh that belong to the rotor head (inside r_max of the mast,
    entirely above z_min) move onto the spin node, so the hub, links and mast turn."""
    cx, cy = hub_xy

    def test(p):
        rx = max(abs(p.mn[0] - cx), abs(p.mx[0] - cx))
        ry = max(abs(p.mn[1] - cy), abs(p.mx[1] - cy))
        return p.mn[2] > z_min and math.hypot(rx, ry) < r_max
    head = S.mesh_from_parts(interior, test, name)
    if head is not None:
        S.parent_keep(head, spin)
    return head


def swashplate(prefix, hub_xy, z_rot, r_link, spin, parent, deck_z, n_servo=3, m=None, servo_len=0.25):
    """Rotating ring centred at height z_rot under the pitch links' lower ends (radius r_link),
    stationary ring below it, n_servo actuators down to deck_z, scissors on both rings.
    Returns (rotating object, fixed object)."""
    m = m or mats()
    cx, cy = hub_xy
    c = Vector((cx, cy, 0))
    up = Vector((0, 0, 1))
    t = 0.045
    rot, fix = [], []
    # rotating ring: wide enough to take the links, with a lug under each
    rot.append(_ring(prefix + "_SwashRot", c, r_link + 0.06, r_link * 0.55, z_rot - t / 2, z_rot + t / 2, m["swash"]))
    # stationary ring and the bearing race between them
    zs = z_rot - t / 2 - 0.012
    rot.append(_ring(prefix + "_SwashRace", c, r_link * 0.80, r_link * 0.62, zs, z_rot - t / 2, m["dark"]))
    fix.append(_ring(prefix + "_SwashFix", c, r_link + 0.02, r_link * 0.55, zs - t, zs, m["swash"]))
    # mast boot below the swashplate (the uniball's rubber gaiter)
    fix.append(S.cylinder(prefix + "_SwashBoot", c + up * (zs - t), c + up * (deck_z - 0.02), r_link * 0.50, r_link * 0.62, segs=20, mat=m["boot"]))
    # main gearbox top cover closing the hole in the deck; the servos stand on it
    if servo_len >= 0.2:
        fix.append(S.cylinder(prefix + "_GearboxTop", c + up * (deck_z - 0.29), c + up * (deck_z - 0.25), r_link + 0.16, segs=28, mat=m["servo"]))
    # servos: actuator body in the deck, chrome rod up to a clevis under the stationary ring
    for k in range(n_servo):
        a = math.radians(90 + 360.0 * k / n_servo)
        d = Vector((math.cos(a), math.sin(a), 0))
        top = c + d * (r_link - 0.01) + up * (zs - t - 0.01)
        mid = c + d * (r_link + 0.02) + up * (deck_z + 0.02)
        bot = c + d * (r_link + 0.04) + up * (deck_z - servo_len)
        fix.append(S.cylinder(prefix + "_Servo%d" % k, bot, mid, 0.045, segs=14, mat=m["servo"]))
        fix.append(S.cylinder(prefix + "_ServoRod%d" % k, mid, top, 0.018, segs=10, mat=m["chrome"]))
        fix.append(S.uv_sphere(prefix + "_ServoEye%d" % k, top, 0.026, 10, 6, m["steel"]))
    # scissors: stationary pair from the deck to the fixed ring, rotating pair from the mast
    # collar (just above the ring) to the rotating ring, both on the side away from the servos
    a = math.radians(90 + 180.0 / n_servo)
    d = Vector((math.cos(a), math.sin(a), 0))
    knee = c + d * (r_link + 0.06) + up * (max(zs - t - 0.10, deck_z + 0.04))
    fix.append(S.tube(prefix + "_ScissorFix", [c + d * (r_link * 0.9) + up * (deck_z + 0.01), knee, c + d * (r_link + 0.0) + up * (zs - t / 2)], 0.016, 8, m["steel"]))
    d2 = -d
    collar = c + up * (z_rot + 0.14)
    rot.append(S.cylinder(prefix + "_ScissorCollar", collar - up * 0.025, collar + up * 0.025, r_link * 0.40, segs=18, mat=m["swash"]))
    knee2 = c + d2 * (r_link * 0.75) + up * (z_rot + 0.13)
    rot.append(S.tube(prefix + "_ScissorRot", [collar + d2 * (r_link * 0.38), knee2, c + d2 * (r_link + 0.02) + up * (z_rot + t / 2)], 0.016, 8, m["steel"]))
    r_ob = S.join(prefix + "_SwashRotating", rot)
    f_ob = S.join(prefix + "_Swashplate", fix)
    S.parent_keep(f_ob, parent)
    S.parent_keep(r_ob, spin)
    return r_ob, f_ob


def fries_bar(name, x_side, y0, y1, z, out, m=None, mount_z=None):
    """Fast-rope bar: a tube out from the cabin roof edge over the door with two stand-offs,
    the rope rings under its outboard end. x_side: skin x (signed) at the roof edge; out: how far
    it reaches outboard. Returns (object, anchor point) where the ropes hang."""
    m = m or mats()
    sg = 1 if x_side > 0 else -1
    parts = []
    tip_x = x_side + sg * out
    mz = mount_z if mount_z is not None else z
    for y in (y0, y1):
        parts.append(S.tube(name + "_Arm", [Vector((x_side - sg * 0.02, y, mz)), Vector((tip_x, y, z))], 0.025, 10, m["steel"]))
        parts.append(S.box(name + "_Foot", Vector((x_side - sg * 0.01, y, mz)), (0.03, 0.12, 0.10), m["dark"]))
    parts.append(S.tube(name + "_Bar", [Vector((tip_x, y0, z)), Vector((tip_x, y1, z))], 0.03, 12, m["steel"]))
    ym = (y0 + y1) / 2
    for dy in (-0.12, 0.12):
        r = Vector((tip_x, ym + dy, z - 0.055))
        parts.append(S.cylinder(name + "_Ring", r + Vector((0, -0.006, 0)), r + Vector((0, 0.006, 0)), 0.035, segs=14, mat=m["steel"]))
    return S.join(name, parts), Vector((tip_x, ym, z - 0.06))


def loose_pieces(root, max_verts=3000, report=40):
    """Loose pieces under root that touch nothing else (floating): [(gap, object, centre, size)]."""
    bpy.context.view_layer.update()
    obs = [o for o in root.children_recursive if o.type == 'MESH' and len(o.data.polygons)]
    verts, tris, owner, isl = [], [], [], []
    for o in obs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.transform(o.matrix_world)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.verts.ensure_lookup_table()
        seen = {}
        for v in bm.verts:
            if v.index in seen:
                continue
            k = len(isl)
            st = [v]
            seen[v.index] = k
            comp = [v.index]
            while st:
                a = st.pop()
                for e in a.link_edges:
                    b = e.other_vert(a)
                    if b.index not in seen:
                        seen[b.index] = k
                        comp.append(b.index)
                        st.append(b)
            isl.append((o.name, [bm.verts[i].co.copy() for i in comp], []))
        for f in bm.faces:
            b = len(verts)
            verts += [f.verts[0].co.copy(), f.verts[1].co.copy(), f.verts[2].co.copy()]
            tris.append((b, b + 1, b + 2))
            k = seen[f.verts[0].index]
            owner.append(k)
            isl[k][2].append(len(tris) - 1)
    world = BVHTree.FromPolygons(verts, tris)
    out = []
    for k, (name, pts, tl) in enumerate(isl):
        if len(pts) > max_verts or not tl:
            continue
        lv = [verts[i] for t in tl for i in tris[t]]
        mine = BVHTree.FromPolygons(lv, [(3 * j, 3 * j + 1, 3 * j + 2) for j in range(len(tl))])
        if any(owner[j] != k for (_, j) in mine.overlap(world)):
            continue
        best = 9.0
        for p in pts[::max(1, len(pts) // 80)]:
            for r in (0.003, 0.01, 0.03, 0.1, 0.3):
                if r >= best:
                    break
                if any(owner[h[2]] != k for h in world.find_nearest_range(p, r)):
                    best = r
                    break
        if best > 0.003:
            c = sum(pts, Vector()) / len(pts)
            mn = Vector([min(p[i] for p in pts) for i in range(3)])
            mx = Vector([max(p[i] for p in pts) for i in range(3)])
            out.append((best, name, c, (mx - mn).length))
    out.sort(key=lambda r: -r[0] * r[3])
    for r in out[:report]:
        print("LOOSE %.3f %-26s at %s size %.2f" % (r[0], r[1], tuple(round(x, 2) for x in r[2]), r[3]))
    return out


def snap_loose(objs, max_gap=0.15, max_size=1.2, sink=-0.0015, skip=(), min_gap=0.012):
    """Small loose pieces (largest extent <= max_size) in objs that float max_gap or less clear of
    everything else are moved straight onto the nearest other surface and sunk `sink` into it."""
    bpy.context.view_layer.update()
    allobs = [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.polygons) and o.name not in skip]
    moved = 0
    for ob in objs:
        others_v, others_t = [], []
        for o in allobs:
            if o is ob:
                continue
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.transform(o.matrix_world)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            b = len(others_v)
            others_v += [v.co.copy() for v in bm.verts]
            others_t += [tuple(b + v.index for v in f.verts) for f in bm.faces]
            bm.free()
        mw = ob.matrix_world
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        seen, isl = set(), []
        for v in bm.verts:
            if v.index in seen:
                continue
            comp, st = [v], [v]
            seen.add(v.index)
            while st:
                a = st.pop()
                for e in a.link_edges:
                    w = e.other_vert(a)
                    if w.index not in seen:
                        seen.add(w.index)
                        comp.append(w)
                        st.append(w)
            isl.append(comp)
        # the rest of this object counts as "other" for each island
        own = BVHTree.FromBMesh(bm)
        world = BVHTree.FromPolygons(others_v, others_t) if others_t else None
        for comp in isl:
            pts = [mw @ v.co for v in comp]
            mn = Vector([min(p[i] for p in pts) for i in range(3)])
            mx = Vector([max(p[i] for p in pts) for i in range(3)])
            if (mx - mn).length > max_size or len(comp) < 3:
                continue
            ids = {v.index for v in comp}
            best = None
            for p, v in zip(pts, comp):
                cands = []
                if world:
                    h = world.find_nearest(p, max_gap + 0.01)
                    if h[0] is not None:
                        cands.append(h)
                # same object, other islands
                for co, nrm, fi, d in own.find_nearest_range(v.co, max_gap + 0.01):
                    f = bm.faces[fi] if fi < len(bm.faces) else None
                    if f is not None and f.verts[0].index not in ids:
                        cands.append((mw @ co, nrm, fi, d))
                for h in cands:
                    if best is None or h[3] < best[0]:
                        best = (h[3], p, h[0])
            if best is None or best[0] < min_gap or best[0] > max_gap:
                continue
            d = best[2] - best[1]
            shift = d * ((d.length + sink) / d.length)
            local = mw.inverted().to_3x3() @ shift
            for v in comp:
                v.co += local
            moved += 1
        bm.to_mesh(ob.data)
        bm.free()
    print("SNAPPED %d loose pieces" % moved)
    return moved


def drop_strays(ob, min_gap=0.25, max_size=1.0, keep_as=None):
    """Delete small islands of ob lying more than min_gap from every other island of ob (pieces the
    import left hanging in the air, e.g. trim tabs of a blade that is not there)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    comp = [-1] * len(bm.verts)
    isl = []
    for v in bm.verts:
        if comp[v.index] >= 0:
            continue
        k = len(isl)
        st, c = [v], [v]
        comp[v.index] = k
        while st:
            a = st.pop()
            for e in a.link_edges:
                w = e.other_vert(a)
                if comp[w.index] < 0:
                    comp[w.index] = k
                    c.append(w)
                    st.append(w)
        isl.append(c)
    bvh = BVHTree.FromBMesh(bm)
    # keep the big islands and, transitively, every small one within min_gap of a kept one:
    # a cluster of small bits hanging together in the air goes as a whole
    big = []
    for c in isl:
        mn = Vector([min(v.co[i] for v in c) for i in range(3)])
        mx = Vector([max(v.co[i] for v in c) for i in range(3)])
        big.append((mx - mn).length > max_size)
    near = [set() for _ in isl]
    for k, c in enumerate(isl):
        if big[k]:
            continue
        for v in c[::max(1, len(c) // 40)]:
            for co, n, fi, d in bvh.find_nearest_range(v.co, min_gap):
                j = comp[bm.faces[fi].verts[0].index]
                if j != k:
                    near[k].add(j)
    kept = [b_ for b_ in big]
    changed = True
    while changed:
        changed = False
        for k in range(len(isl)):
            if not kept[k] and any(kept[j] for j in near[k]):
                kept[k] = changed = True
    kill = [v for k, c in enumerate(isl) if not kept[k] for v in c]
    gone = {v.index for v in kill}
    bm.free()
    print("STRAYS %s: %d verts" % (ob.name, len(gone)))
    if not gone:
        return None
    if keep_as:
        # hand them back as their own object (e.g. cowl handles wrongly taken for rotor parts)
        return S.split_faces(ob, lambda c, f: f.vertices[0] in gone, keep_as)
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in gone], context='VERTS')
    bm.to_mesh(me)
    bm.free()
    return None

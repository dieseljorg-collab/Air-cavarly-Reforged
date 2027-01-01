"""The uniform, cut from the man's own body with Blender's tools and then left to hang: faces copied off the body, cut with
bisect, skirt and legs extruded, offset, subdivided, and dropped with the cloth simulation over the body, so that the folds are
the folds cloth makes. Waist, cuffs, collar and boot tops are pinned as belt, buttons and boots hold them."""
import bpy                         # before bmesh
import bmesh
import numpy as np
from mathutils import Vector, noise

import human


def obj(name, verts, faces):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in verts], [], [list(map(int, f)) for f in faces])
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def active(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def apply(o, kind, **kw):
    """Adds one of Blender's modifiers and applies it."""
    m = o.modifiers.new("m", kind)
    for k, v in kw.items():
        setattr(m, k, v)
    active(o)
    bpy.ops.object.modifier_apply(modifier=m.name)
    return o


def body(h, name="Body"):
    keep = np.zeros(len(h.v), bool)
    keep[h.index["body"]] = True
    return obj(name, h.v, [f for _, f in h.faces if keep[f[0]]])


def cut(bm, at, normal, where=None):
    """Bisects and throws away what lies on the normal's side."""
    geom = [g for g in list(bm.verts) + list(bm.edges) + list(bm.faces)
            if where is None or where((g.co if isinstance(g, bmesh.types.BMVert) else sum((v.co for v in g.verts), Vector()) / len(g.verts)))]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=at, plane_no=normal, clear_outer=True, dist=1e-5)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def rim(bm, test):
    return [e for e in bm.edges if e.is_boundary and test((e.verts[0].co + e.verts[1].co) / 2)]


def extend(bm, edges, steps, move):
    """Extrudes an open edge loop, moving each new ring by move(co, k 0..1)."""
    first = {}
    for i in range(1, steps + 1):
        r = bmesh.ops.extrude_edge_only(bm, edges=edges)["geom"]
        new = [g for g in r if isinstance(g, bmesh.types.BMVert)]
        for v in new:
            at = first.get(v.index, None)
            v.co = move(v.co, i / steps)
        edges = [g for g in r if isinstance(g, bmesh.types.BMEdge)]
    return edges


def simulate(o, collider, pins, frames, slack, stiff=15.0, bend=1.0):
    """Blender's cloth over the body. pins: {vertex: weight}. slack: how much more cloth there is than room."""
    g = o.vertex_groups.new(name="pin")
    for w in {round(x, 2) for x in pins.values()}:
        g.add([i for i, x in pins.items() if round(x, 2) == w], w, "REPLACE")
    if not any(m.type == "COLLISION" for m in collider.modifiers):
        collider.modifiers.new("c", "COLLISION")
        collider.collision.thickness_outer = 0.004
        collider.collision.cloth_friction = 12
    m = o.modifiers.new("cloth", "CLOTH")
    s = m.settings
    s.quality = 6
    s.mass = 0.25
    s.tension_stiffness = s.compression_stiffness = stiff
    s.shear_stiffness = stiff * 0.6
    s.bending_stiffness = bend
    s.air_damping = 2.0
    s.vertex_group_mass = "pin"
    s.shrink_min = -slack
    m.collision_settings.distance_min = 0.004
    m.collision_settings.collision_quality = 2
    m.collision_settings.use_self_collision = False
    m.point_cache.frame_start, m.point_cache.frame_end = 1, frames
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    active(o)
    bpy.ops.object.modifier_apply(modifier="cloth")
    sc.frame_set(1)
    o.vertex_groups.clear()
    apply(o, "SUBSURF", levels=1)
    return o


def _refine(o, offset, levels):
    apply(o, "SMOOTH", iterations=10, factor=0.5)
    apply(o, "DISPLACE", strength=offset, mid_level=0.0)
    apply(o, "SMOOTH", iterations=3, factor=0.5)
    apply(o, "SUBSURF", levels=levels)
    for v in o.data.vertices:                        # cloth never starts out perfectly even
        v.co += v.normal * 0.0035 * noise.noise(v.co * 14)
    return o


def jacket(h, collider, hem=0.80, frames=40, slack=0.12, waist=0.985):
    o = body(h, "Jacket")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cut(bm, (0, 0, waist), (0, 0, -1))
    for sx in (1, -1):
        w = human.spread(np.array((0.27 * sx, 0, 0.89)), sx)
        e = human.spread(np.array((0.25 * sx, 0.05, 1.15)), sx)
        d = Vector(w - e).normalized()
        cut(bm, Vector(w) - d * 0.004, d, lambda p, sx=sx: p.x * sx > 0.30)
    cut(bm, (0, 0.02, 1.497), (0, -0.30, 1), lambda p: p.z > 1.40 and abs(p.x) < 0.15)
    low = rim(bm, lambda p: p.z < waist + 0.01)
    n = 7
    # down over the hips: wider behind than the waist is
    start = {}

    def skirt(co, k):
        t = Vector((co.x, co.y - 0.012, 0))
        grow = 1 + 0.030 * (1 - k * 0.45)
        return Vector((co.x * grow, 0.012 + (co.y - 0.012) * (grow + 0.006), co.z - (waist - hem) / n))
    extend(bm, low, n, skirt)
    bm.to_mesh(o.data)
    bm.free()
    _refine(o, 0.016, 1)
    edge = {v for e in _boundary(o) for v in e}
    pins = {}
    for v in o.data.vertices:
        p = v.co
        if abs(p.x) < 0.24 and 1.015 < p.z < 1.06:       # the belt
            pins[v.index] = 1.0
        elif p.z > 1.47 and abs(p.x) < 0.11:
            pins[v.index] = 1.0
        elif v.index in edge and abs(p.x) > 0.3:
            pins[v.index] = 1.0
        elif p.z > 1.44 and 0.05 < abs(p.x) < 0.17:      # what hangs on the shoulders
            pins[v.index] = 0.5
    return simulate(o, collider, pins, frames, slack)


def trousers(h, collider, bottom=0.245, frames=40, slack=0.10, bag=1.0, tight=0.060):
    o = body(h, "Trousers")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cut(bm, (0, 0, 1.03), (0, 0, 1))
    cut(bm, (0, 0, 1.03), (0, 0, 1))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if abs(v.co.x) > 0.24], context="VERTS")
    cut(bm, (0, 0, bottom), (0, 0, -1))
    bm.to_mesh(o.data)
    bm.free()
    _refine(o, 0.015 * bag, 1)
    pins = {}
    for v in o.data.vertices:
        p = v.co
        if p.z > 1.0:
            pins[v.index] = 1.0
        elif p.z < bottom + 0.012:
            pins[v.index] = 1.0
    # gathered into the boot tops, with cloth to spare above them
    for v in o.data.vertices:
        if v.co.z < bottom + 0.16:
            k = float(np.clip((bottom + 0.16 - v.co.z) / 0.16, 0, 1))
            c = Vector((0.11 * np.sign(v.co.x), -0.005, v.co.z))
            d = v.co - c
            wide = d.length * (1 + 0.25 * np.sin(np.pi * k))
            v.co = c + d.normalized() * (wide * (1 - k ** 6) + tight * k ** 6)
    return simulate(o, collider, pins, frames, slack)


def _boundary(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    out = [tuple(v.index for v in e.verts) for e in bm.edges if e.is_boundary]
    bm.free()
    return out


if __name__ == "__main__":                            # python garments.py <out.blend> <piece>: one simulation each, side by side
    import sys
    out, piece = sys.argv[1:3]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    man = human.Human(human.YOUNG)
    b = body(man)
    o = {"US_Jacket": lambda: jacket(man, b), "US_Trousers": lambda: trousers(man, b, 0.255),
         "AIR_Suit": lambda: __import__("airman").suit(man, b),
         "SU_Jacket": lambda: jacket(man, b, hem=0.785, slack=0.09), "SU_Trousers": lambda: trousers(man, b, 0.365, bag=1.15, tight=0.068)}[piece]()
    o.name = o.data.name = piece
    bpy.data.libraries.write(out, {o})

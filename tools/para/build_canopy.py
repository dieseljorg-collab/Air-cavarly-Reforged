"""models/parachute.glb: the U.S. Army's round canopies of 1988, T-10C and the steerable MC1-1B, on a 35 ft canopy of 30 gores.

    /tmp/bpyenv/bin/python tools/para/build_canopy.py models/parachute.glb [work folder for pictures]

The shape is not drawn: a UV sphere's upper half, cut to the T-10's 24.5 ft skirt, is filled by Blender's cloth simulation
(pressure inside, stiff radial tapes, 22 ft lines that pull the skirt in), which is what makes the gores bulge. The empty
canopy on the ground is the same cloth let fall by a second simulation. Shape keys: the basis is the full canopy, "Stream" the
cloth just out of the pack, "Squid" its top filling, "Down" on the ground.

Blender frame: Z up, the jumper looks along -Y, his left is +X; the origin lies between his shoulders, where the risers are
fastened. Metres."""
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.kdtree import KDTree

OUT = sys.argv[1]
WORK = sys.argv[2] if len(sys.argv) > 2 else ""
GORES = 30
R = 24.5 * .3048 / 2                # skirt radius as cut
HIGH = 3.55                         # m from skirt to top as cut (35 ft nominal: 89 m2 of cloth)
LINE = 22 * .3048
RISER = .76
VENT = .24
SHOULDER = Vector((.145, .0, .0))
LINK = Vector((.235, .055, RISER - .03))          # the end of each of the four risers
# the steerable canopy's openings: gores counted from straight behind him
SLOT = {3: (1, 7), 4: (1, 7), -3: (1, 7), -4: (1, 7)}
SLOT.update({k: (4, 7) for k in (-2, -1, 0, 1, 2)})
SLOT.update({5: (1, 3), -5: (1, 3)})


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def active(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def gore_of(co):
    """(gore, place in it -.5...5); gore 0 has its middle straight behind (+Y)."""
    a = math.degrees(math.atan2(co.x, co.y)) / (360 / GORES)
    g = round(a)
    return g, a - g


def dome(per, rings):
    """The cut canopy: upper half of a UV sphere, a vent at the top."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=GORES * per, ring_count=rings * 2, radius=1.0)
    o = bpy.context.object
    bpy.ops.transform.rotate(value=math.pi / GORES, orient_axis="Z")          # a tape, not a gore's middle, lies on the axis
    bpy.ops.object.transform_apply(rotation=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    top = max(bm.verts, key=lambda v: v.co.z)
    bmesh.ops.delete(bm, geom=[top], context="VERTS")
    for v in bm.verts:
        v.co = Vector((v.co.x * R, v.co.y * R, v.co.z * HIGH))
    bm.verts.ensure_lookup_table()
    up = max(v.co.z for v in bm.verts)
    for v in bm.verts:                       # the vent
        if v.co.z > up - .001:
            d = Vector((v.co.x, v.co.y, 0)).normalized()
            v.co.x, v.co.y = d.x * VENT, d.y * VENT
    for f in bm.faces:                       # the pressure pushes along the normals: outwards, every one
        f.normal_update()
        if f.normal.dot(f.calc_center_median()) < 0:
            f.normal_flip()
    bm.to_mesh(o.data)
    bm.free()
    return o


def links():
    return [Vector((sx * LINK.x, sy * LINK.y, LINK.z)) for sx in (1, -1) for sy in (1, -1)]


def link_for(co):
    """Which riser the line from this place on the skirt goes to."""
    return Vector((math.copysign(LINK.x, co.x if abs(co.x) > 1e-3 else 1), math.copysign(LINK.y, co.y if abs(co.y) > 1e-3 else 1), LINK.z))


def hang(o):
    """Lift the canopy to the length of its lines and hang them on it, as cloth edges for the simulation."""
    flare = R - Vector((LINK.x, LINK.y)).length
    lift = LINK.z + math.sqrt(LINE ** 2 - (flare * .86) ** 2)
    for v in o.data.vertices:
        v.co.z += lift
    low = min(v.co.z for v in o.data.vertices)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    skirt = [v for v in bm.verts if v.co.z < low + .01 and abs(abs(gore_of(v.co)[1]) - .5) < .02]
    assert len(skirt) == GORES, len(skirt)
    ends = {}
    for v in skirt:
        k = link_for(v.co)
        t = tuple(k)
        if t not in ends:
            ends[t] = bm.verts.new(k)
        bm.edges.new((v, ends[t]))
    bm.to_mesh(o.data)
    bm.free()


def group(o, name, weight):
    g = o.vertex_groups.new(name=name)
    for v in o.data.vertices:
        w = weight(v)
        if w > 0:
            g.add([v.index], w, "REPLACE")
    return g


def bake_out(o, frames):
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1):
        sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    return [v.co.copy() for v in o.evaluated_get(dg).data.vertices]


def inflate(o):
    """Air in it: pressure on the cloth, the lines held at the risers."""
    n = len(o.data.vertices)
    loose = {v for e in o.data.edges if e.is_loose for v in e.vertices}
    ends = {v.index for v in o.data.vertices if v.co.z < LINK.z + .01}
    group(o, "pin", lambda v: 1.0 if v.index in ends else 0.0)
    # the cloth of a gore is cut wider than the way from tape to tape: that is the bulge
    group(o, "full", lambda v: 0.0 if v.index in loose else max(0.0, 1.0 - abs(gore_of(v.co)[1]) * 2) * .999 + .001)
    m = o.modifiers.new("Cloth", "CLOTH")
    s = m.settings
    s.quality = 12
    s.mass = .05
    s.air_damping = 4.0
    s.tension_stiffness = s.compression_stiffness = 60
    s.shear_stiffness = 8
    s.bending_stiffness = .05
    s.tension_damping = s.compression_damping = s.shear_damping = 20
    s.vertex_group_mass = "pin"
    s.vertex_group_shrink = "full"
    s.shrink_min, s.shrink_max = 0.0, -.085
    s.use_pressure = True
    s.uniform_pressure_force = .9
    s.effector_weights.gravity = 0
    m.point_cache.frame_end = 120
    co = bake_out(o, 120)
    assert len(co) == n
    o.modifiers.remove(m)
    for v, c in zip(o.data.vertices, co):
        v.co = c


def fallen(o):
    """Where the same cloth ends up on the ground, blown over to his left and rear. The ground is z 0 here; the jumper's
    shoulders were a metre above it."""
    c = o.copy()
    c.data = o.data.copy()
    bpy.context.scene.collection.objects.link(c)
    c.vertex_groups.remove(c.vertex_groups["full"])          # the harness still holds the lines
    # it has already tipped over when it loses its load
    active(c)
    for v in c.data.vertices:
        p = v.co.copy()
        t = math.radians(74)
        v.co = Vector((p.x, p.y * math.cos(t) + p.z * math.sin(t), p.z * math.cos(t) - p.y * math.sin(t) + .55))
    lo = min(v.co.z for v in c.data.vertices)
    ends = c.vertex_groups["pin"].index
    for v in c.data.vertices:
        if not any(g.group == ends for g in v.groups):
            v.co.z += .25 - min(lo, 0)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    ground = bpy.context.object
    ground.modifiers.new("Collision", "COLLISION")
    ground.collision.thickness_outer = .03
    ground.collision.cloth_friction = 14
    bpy.ops.object.effector_add(type="WIND", location=(0, -4, 1.5), rotation=(-math.pi / 2, 0, 0))
    wind = bpy.context.object
    wind.field.strength = 14                 # a gust lays it over, then it dies down and the cloth sinks together
    wind.field.keyframe_insert("strength", frame=35)
    wind.field.strength = 0
    wind.field.keyframe_insert("strength", frame=60)
    wind.field.noise = 2.0
    wind.field.seed = 4
    m = c.modifiers.new("Cloth", "CLOTH")
    s = m.settings
    s.quality = 10
    s.mass = .15
    s.air_damping = .3
    s.tension_stiffness = 15
    s.compression_stiffness = 2
    s.shear_stiffness = 1
    s.bending_stiffness = .002
    s.vertex_group_mass = "pin"
    m.collision_settings.collision_quality = 4
    m.collision_settings.distance_min = .02
    m.collision_settings.use_self_collision = True
    m.collision_settings.self_distance_min = .03
    m.point_cache.frame_end = 260
    co = bake_out(c, 260)
    for x in (c, ground, wind):
        bpy.data.objects.remove(x)
    return co


def pleated(rest, per, k_open, k_low, stretch):
    """The cloth not yet filled: gathered in pleats round its axis, the tapes outside and the cloth of each gore folded in
    between. k_open: how far the top has filled; k_low: how wide the gathered cloth is."""
    top = max(v.z for v in rest)
    vent_t = 1 - math.degrees(math.atan2(VENT, HIGH)) / 90
    skirt = LINK.z + LINE * .995
    span = R * math.pi / 2 * 1.02
    out = []
    for p in rest:
        r = Vector((p.x, p.y)).length
        d = Vector((p.x, p.y, 0)).normalized() if r > 1e-5 else Vector((0, 0, 0))
        t = 1 - math.degrees(math.atan2(r, max(p.z - (top - HIGH), 0))) / 90          # 0 skirt .. 1 top
        t = min(max(t / vent_t, 0), 1)                   # 1 at the edge of the vent
        side = abs(gore_of(p)[1]) * 2                    # 1 at the tapes, 0 in the middle
        g = k_low * (.50 + .50 * side) * (1 + .25 * math.sin(t * 9.0))
        z = skirt + span * t * stretch
        if k_open:
            f = min(max((t - .38) / .62, 0), 1)
            a = f * math.pi / 2
            bulb = k_open * R * math.sin(min(a * 1.9, math.pi / 2)) * math.cos(max(a - .15, 0) / (math.pi / 2 - .15) * math.pi / 2) ** .55
            g = max(g, bulb * (.93 + .07 * (1 - side)))
        shut = min(max((t - .80) / .20, 0), 1) ** 2      # the top is pulled together by the static line's tie
        g += (.07 - g) * shut if not k_open else (min(g, VENT) - g) * shut
        out.append(Vector((d.x * g, d.y * g, z)))
    return out


def finish(name, per, rings):
    o = dome(per, rings)
    o.name = name
    cut = [v.co.copy() for v in o.data.vertices]
    hang(o)
    n_cloth = len(cut)
    inflate(o)
    if DOWN:                                 # the far one lies as the near one does
        tree = KDTree(len(CUT["T10"]))
        for i, c in enumerate(CUT["T10"]):
            tree.insert(c, i)
        tree.balance()
        down = [DOWN[tree.find(c)[1]] for c in cut] + [min(DOWN[len(CUT["T10"]):], key=lambda d, e=e: (d - e.co).length) for e in o.data.vertices[n_cloth:]]
    else:
        DOWN.extend(fallen(o))
        down = list(DOWN)
    rest = [Vector((c.x, c.y, c.z + 10)) for c in cut]
    return o, {"Stream": pleated(rest, per, 0, .30, 1.0), "Squid": pleated(rest, per, .46, .42, .93), "Down": down}, n_cloth


# --- the finished mesh: cloth with its texture, lines and risers as thin ribbons ----------------------------------------------
def ribbon(at, a, b, w, mat, faces, mats, cross=True):
    """Two crossed strips from a to b; returns nothing, adds to the lists. a, b: {key: point}."""
    for turn in ((0, 1) if cross else (0,)):
        base = len(at["Basis"])
        for k in at:
            p, q = a[k], b[k]
            d = (q - p).normalized()
            x = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized()
            s = (x if turn == 0 else d.cross(x)) * w / 2
            at[k] += [p - s, p + s, q + s, q - s]
        faces.append((base, base + 1, base + 2, base + 3))
        mats.append(mat)


def open_slot(name, face, rings):
    """Whether this piece of cloth is missing: the steerable canopy's openings."""
    c = sum((CUT[name][v] for v in face), Vector()) / len(face)
    g = gore_of(c)[0]
    ring = math.asin(min(max(c.z / HIGH, 0), 1)) / (math.pi / 2) * 12
    return g in SLOT and SLOT[g][0] <= ring < SLOT[g][1]


def assemble(name, o, keys, n_cloth, width, cross, steerable, rings):
    shapes = {"Basis": [v.co.copy() for v in o.data.vertices]}
    shapes.update(keys)
    ends = [v.index for v in o.data.vertices][n_cloth:]
    lines = [(e.vertices[0], e.vertices[1]) for e in o.data.edges if e.is_loose]
    lines = [(a, b) if b in ends else (b, a) for a, b in lines]
    at = {k: list(v[:n_cloth]) for k, v in shapes.items()}
    faces = [tuple(p.vertices) for p in o.data.polygons if not (steerable and open_slot(name, p.vertices, rings))]
    mats = [0] * len(faces)
    link = {}
    for e in ends:
        link[e] = {k: shapes["Basis"][e].copy() for k in shapes}
        link[e]["Down"] = Vector((shapes["Down"][e].x, shapes["Down"][e].y, .03))
    for a, b in lines:
        pa = {}
        for k in shapes:
            pa[k] = shapes[k][a] if k in ("Basis", "Down") else at[k][a]
        ribbon(at, pa, link[b], width, 1, faces, mats, cross)
    for e in ends:
        top = shapes["Basis"][e]
        sh = Vector((math.copysign(SHOULDER.x, top.x), 0, 0))
        low = {k: sh.copy() for k in shapes}
        d = link[e]["Down"]
        low["Down"] = Vector((d.x * .8, d.y - .72, .03))
        ribbon(at, low, link[e], .044, 2, faces, mats, False)
    me = bpy.data.meshes.new(name)
    me.from_pydata(at["Basis"], [], faces)
    for i, p in enumerate(me.polygons):
        p.material_index = mats[i]
        p.use_smooth = mats[i] == 0
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    # the texture's tile is two gores wide and one gore high
    uv = me.uv_layers.new(name="UVMap")
    col = me.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        cloth = p.material_index == 0
        g0 = gore_of(sum((CUT[name][v] for v in p.vertices), Vector()) / len(p.vertices))[0] if cloth else 0
        for li in p.loop_indices:
            vi = me.loops[li].vertex_index
            if cloth:
                c = CUT[name][vi]
                _, t = gore_of(c)
                g, t = gore_of(c)
                u = g - g0
                u = (u + GORES if u < -GORES / 2 else u - GORES if u > GORES / 2 else u) + t          # -.5 ... .5 in this face's gore
                h = math.asin(min(max(c.z / HIGH, 0), 1)) / (math.pi / 2)
                uv.data[li].uv = ((g0 % 2) * .5 + .25 + u * .5, h)
            else:
                uv.data[li].uv = (.25, .5)
            # red: which gore (for the coloured canopy of the ejection seats)
            col.data[li].color = ((g0 % GORES) / GORES if cloth else 0, 0, 0, 1)
    ob.shape_key_add(name="Basis")
    for k in keys:
        sk = ob.shape_key_add(name=k)
        sk.value = 0.0
        for i, c in enumerate(at[k]):
            sk.data[i].co = c
    return ob


CUT = {}
DOWN = []


def main():
    reset()
    mats = []
    for n, c in (("Cloth", (.30, .34, .22, 1)), ("Lines", (.34, .36, .25, 1)), ("Riser", (.07, .08, .05, 1))):
        m = bpy.data.materials.new("Para_" + n)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = c
        m.use_backface_culling = False
        mats.append(m)
    done = []
    for name, per, rings, steer, w, cross in (("T10", 4, 12, False, .011, True), ("MC1", 4, 12, True, .011, True), ("T10_Far", 2, 5, False, .03, False)):
        o = dome(per, rings)
        CUT[name] = [v.co.copy() for v in o.data.vertices]
        bpy.data.objects.remove(o)
        if name != "MC1":                    # the steerable one is the same cloth with openings: no second simulation
            src, keys, n = finish(name + "_sim", per, rings)
        ob = assemble(name, src, keys, n, w, cross, steer, rings)
        for m in mats:
            ob.data.materials.append(m)
        v = [x.co for x in ob.data.vertices][:n]
        print(name, "triangles", sum(len(p.vertices) - 2 for p in ob.data.polygons), "width %.2f height over shoulders %.2f skirt %.2f" % (max(c.x for c in v) - min(c.x for c in v), max(c.z for c in v), min(c.z for c in v)))
        for k in keys:
            d = ob.data.shape_keys.key_blocks[k].data
            print("  ", k, [tuple(round(f(p.co[i] for p in d), 2) for f in (min, max)) for i in range(3)])
        done.append(ob)
        lying = ob.copy()                    # a canopy on the ground never changes again: a plain mesh of its own
        lying.data = ob.data.copy()
        lying.name = lying.data.name = name + "_Down"
        co = [p.co.copy() for p in ob.data.shape_keys.key_blocks["Down"].data]
        lying.shape_key_clear()
        for v, c in zip(lying.data.vertices, co):
            v.co = c
        bpy.context.scene.collection.objects.link(lying)
        done.append(lying)
    for o in done:
        active(o)
        o.select_set(True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in done:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", use_selection=True, export_yup=True, export_morph=True,
                              export_morph_normal=True, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=True)
    if WORK:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.path.join(WORK, "canopy.blend")))
    print("wrote", OUT, os.path.getsize(OUT))


main()

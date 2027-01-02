"""models/drag_chute_f104.glb: the brake parachute of the F-104G, its line, and the door under the tail it comes out of.

    python3 tools/dragchute/build_chute.py models/drag_chute_f104.glb [canopy.blend]

MB-7: a ring-slot canopy, 16 ft cut flat, 20 gores. The canopy is half a UV sphere with the slots cut out of it, filled by
Blender's cloth simulation (pressure inside, tapes along the gores, the lines hold the skirt). On the ground it is the same
cloth let fall by a second simulation. Shape keys: the basis is the full canopy, "Stream" just out of the pack, "Squid" its top
filling, "Limp" on the runway with the aircraft still on the line, "Lying" let go, "Lower" added to these for a higher hook.

Built with the apex up (Z); at the end it is laid down so that it trails: its line starts at the origin and runs along the
aircraft's tail direction (Blender -Y, game +Z), the runway is DROP below the origin. Metres."""
import math
import os
import struct
import json
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = sys.argv[1]
GORES, PER = 20, 4
CUT = 4.88 / 2 * 1.07                       # m from the apex to the skirt along the cloth
R = CUT / (math.pi / 2)
BANDS = ((.10, .29, 2), (.315, .555, 3), (.585, .735, 2), (.76, .875, 2), (.90, 1.0, 2))      # cloth rings, share of CUT; rows
LINE, RISER = 4.5, 3.2
DROP = .95
LOWER = 3.0
HULL = "models/f104.glb"
BAY = (3.20, 4.00)                   # z of the compartment, game frame: right behind the keel
SIDE = (-.33, -.045)                 # x: left of the hook's shank


def active(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def gore_of(co):
    a = math.degrees(math.atan2(co.x, co.y)) / (360 / GORES)
    g = round(a)
    return g, a - g


def dome():
    """The cut canopy with its slots: in a slot only the tapes between the gores are left. Returns the object and s of each vertex."""
    rows = []
    for a, b, n in BANDS:
        rows += [a + (b - a) * k / n for k in range(n + 1)]
    bpy.ops.mesh.primitive_uv_sphere_add(segments=GORES * PER, ring_count=2 * len(rows), radius=1.0)
    o = bpy.context.object
    bpy.ops.transform.rotate(value=math.pi / GORES, orient_axis="Z")
    bpy.ops.object.transform_apply(rotation=True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[max(bm.verts, key=lambda v: v.co.z)], context="VERTS")
    lay = bm.verts.layers.float.new("s")
    for v in bm.verts:
        k = round(math.degrees(math.acos(min(v.co.z, 1))) / 90 * len(rows)) - 1           # which row from the top
        v[lay] = rows[k]
        d = Vector((v.co.x, v.co.y, 0)).normalized()
        t = rows[k] * math.pi / 2
        v.co = Vector((d.x * R * math.sin(t), d.y * R * math.sin(t), R * math.cos(t)))
    gaps = [(BANDS[i][1], BANDS[i + 1][0]) for i in range(len(BANDS) - 1)]
    gone = [f for f in bm.faces if any(min(v[lay] for v in f.verts) > a - 1e-4 and max(v[lay] for v in f.verts) < b + 1e-4 for a, b in gaps)]
    bmesh.ops.delete(bm, geom=gone, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces and abs(e.verts[0][lay] - e.verts[1][lay]) > 1e-3
                               and abs(abs(gore_of(e.verts[0].co)[1]) - .5) > .02], context="EDGES")
    for f in bm.faces:
        f.normal_update()
        if f.normal.dot(f.calc_center_median()) < 0: f.normal_flip()
    bm.verts.index_update()
    s = [v[lay] for v in bm.verts]
    bm.to_mesh(o.data)
    bm.free()
    return o, s


def hang(o):
    """The lines: cloth edges from the skirt's tapes to where they join. The apex's tapes meet over the vent."""
    lift = RISER + math.sqrt(LINE ** 2 - (R * .9) ** 2)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    lay = bm.verts.layers.float["s"]
    for v in bm.verts: v.co.z += lift
    tape = [v for v in bm.verts if abs(abs(gore_of(v.co)[1]) - .5) < .02]
    ends = []
    for at, pick in ((Vector((0, 0, RISER)), BANDS[-1][1]), (Vector((0, 0, lift + R * 1.0)), BANDS[0][0])):
        e = bm.verts.new(at)
        for v in tape:
            if abs(v[lay] - pick) < 1e-3: bm.edges.new((v, e))
        ends.append(e)
    bm.verts.index_update()
    out = [e.index for e in ends]
    bm.to_mesh(o.data)
    bm.free()
    return out


def group(o, name, weight):
    g = o.vertex_groups.new(name=name)
    for v in o.data.vertices:
        w = weight(v)
        if w > 0: g.add([v.index], w, "REPLACE")


def bake(o, frames):
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, frames
    for f in range(1, frames + 1): sc.frame_set(f)
    return [v.co.copy() for v in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices]


def inflate(o, joint, n):
    group(o, "pin", lambda v: 1.0 if v.index == joint else 0.0)
    group(o, "full", lambda v: .001 if v.index >= n else max(0.0, 1 - abs(gore_of(v.co)[1]) * 2) * .999 + .001)
    m = o.modifiers.new("Cloth", "CLOTH")
    s = m.settings
    s.quality, s.mass, s.air_damping = 12, .05, 4.0
    s.tension_stiffness = s.compression_stiffness = 70
    s.shear_stiffness, s.bending_stiffness = 8, .05
    s.tension_damping = s.compression_damping = s.shear_damping = 20
    s.vertex_group_mass, s.vertex_group_shrink = "pin", "full"
    s.shrink_min, s.shrink_max = 0.0, -.24
    s.use_pressure, s.uniform_pressure_force = True, 1.3
    s.effector_weights.gravity = 0
    m.point_cache.frame_end = 110
    co = bake(o, 110)
    o.modifiers.remove(m)
    for v, c in zip(o.data.vertices, co): v.co = c


def laid(p):
    """Apex up -> trailing behind: Z becomes -Y, Y becomes up."""
    return Vector((p.x, -p.z, p.y))


def fallen(o, joint):
    """The cloth sinks to the runway behind the aircraft."""
    c = o.copy()
    c.data = o.data.copy()
    bpy.context.scene.collection.objects.link(c)
    for v in c.data.vertices: v.co = laid(v.co) + Vector((0, 0, R + .25 - DROP if v.index != joint else 0))
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -DROP))
    ground = bpy.context.object
    ground.modifiers.new("Collision", "COLLISION")
    ground.collision.thickness_outer = .02
    ground.collision.cloth_friction = 20
    m = c.modifiers.new("Cloth", "CLOTH")
    s = m.settings
    s.quality, s.mass, s.air_damping = 10, .15, .6
    s.tension_stiffness, s.compression_stiffness, s.shear_stiffness, s.bending_stiffness = 15, 2, 1, .004
    s.vertex_group_mass = "pin"
    m.collision_settings.collision_quality = 4
    m.collision_settings.distance_min = .015
    m.collision_settings.use_self_collision = True
    m.collision_settings.self_distance_min = .02
    m.point_cache.frame_end = 150
    co = bake(c, 150)
    near = {}                                # iron out single spikes: nylon folds are round
    for p in c.data.polygons:
        for a, b in p.edge_keys: near.setdefault(a, set()).add(b); near.setdefault(b, set()).add(a)
    for _ in range(3): co = [(q + sum((co[j] for j in near[i]), Vector()) / len(near[i])) / 2 if i in near else q for i, q in enumerate(co)]
    for x in (c, ground): bpy.data.objects.remove(x)
    return co


def pleated(full, s, k_open, low, stretch, skirt):
    """Not yet filled: gathered in pleats, the tapes outside and the cloth folded in between."""
    out = []
    for i, p in enumerate(full):
        t = 1 - s[i]
        d = Vector((p.x, p.y, 0)).normalized()
        side = abs(gore_of(p)[1]) * 2
        g = low * (.45 + .55 * side) * (1 + .22 * math.sin(t * 9 + gore_of(p)[0] * 1.7))
        if k_open:
            f = min(max((t - .30) / .70, 0), 1)
            g = max(g, k_open * R * math.sin(math.pi * min(f * .62 + .0, 1)) ** .8 * (1.0 if f < .8 else (1 - (f - .8) / .2 * .55)) * (.94 + .06 * (1 - side)))
        g *= 1 - .75 * max(0, (t - .82) / .18) ** 2
        out.append(Vector((d.x * g, d.y * g, skirt + CUT * t * stretch)))
    return out


# --- the finished mesh -------------------------------------------------------------------------------------------------------
class Mesh:
    def __init__(self, keys):
        self.at = {k: [] for k in keys}
        self.faces, self.mats, self.uv, self.smooth = [], [], [], []

    def strip(self, path, w, mat, side):
        """A flat band along path: [{key: point}], `side`: {key: [direction across]}."""
        b = len(self.at["Basis"])
        for i, p in enumerate(path):
            for k in self.at:
                self.at[k] += [p[k] - side[k][i] * w / 2, p[k] + side[k][i] * w / 2]
        for i in range(len(path) - 1):
            j = b + 2 * i
            self.face((j, j + 1, j + 3, j + 2), mat)

    def rope(self, a, c, w, mat):
        """Two crossed bands from a to c."""
        for turn in (0, 1):
            side = {}
            for k in self.at:
                d = (c[k] - a[k]).normalized()
                x = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized()
                side[k] = [x if turn == 0 else d.cross(x)] * 2
            self.strip([a, c], w, mat, side)

    def face(self, f, mat, uv=None, smooth=False):
        self.faces.append(tuple(f))
        self.mats.append(mat)
        self.uv.append(uv or [(.25, .5)] * len(f))
        self.smooth.append(smooth)


def ball(m, where, r, tall, mat, seg=8, rings=4, flat=1.0):
    """A small closed bag or limp cap round {key: (centre, axis)}."""
    b = len(m.at["Basis"])
    for k in m.at:
        c, ax = where[k]
        ax = ax.normalized()
        x = ax.cross(Vector((.3, 1, .1))).normalized()
        y = ax.cross(x)
        for i in range(rings + 1):
            t = i / rings
            rr = r * math.sin(math.pi * (.08 + .84 * t)) ** .6
            for q in range(seg):
                a = q * math.tau / seg
                wob = 1 + .18 * math.sin(3 * a + 2 * t)
                m.at[k].append(c + ax * (t - .5) * tall + (x * math.cos(a) + y * math.sin(a) * flat) * rr * wob)
    for i in range(rings):
        for q in range(seg):
            p, n = b + i * seg + q, b + i * seg + (q + 1) % seg
            m.face((p, n, n + seg, p + seg), mat, smooth=True)
    m.face([b + q for q in range(seg)][::-1], mat)
    m.face([b + rings * seg + q for q in range(seg)], mat)


def canopy():
    o, s = dome()
    n = len(s)
    joint, crown = hang(o)
    edges = [tuple(e.vertices) for e in o.data.edges if e.is_loose]
    inflate(o, joint, n)
    full = [v.co.copy() for v in o.data.vertices]
    limp = fallen(o, joint)
    skirt = RISER + LINE * .99
    shapes = {"Basis": [laid(p) for p in full], "Stream": [laid(p) for p in pleated(full[:n], s, 0, .24, 1.0, skirt)],
              "Squid": [laid(p) for p in pleated(full[:n], s, .55, .34, .92, skirt)], "Limp": limp, "Lying": [p.copy() for p in limp]}
    for k in ("Stream", "Squid"):
        shapes[k] += [laid(Vector((0, 0, RISER))), laid(Vector((0, 0, max(-p.y for p in shapes[k]) + .03)))]
    shapes["Limp"][joint] = Vector((0, -RISER * .97, -DROP * .93))
    shapes["Lying"][joint] = Vector((.1, -RISER, -DROP + .02))
    m = Mesh(shapes)
    for k in shapes: m.at[k] += shapes[k][:n]
    for p in o.data.polygons:
        vs = list(p.vertices)
        g0 = gore_of(sum((full[v] for v in vs), Vector()) / len(vs))[0]
        uv = []
        for v in vs:
            g, t = gore_of(full[v])
            u = (g - g0 + GORES / 2) % GORES - GORES / 2 + t
            uv.append(((g0 % 2) * .5 + .25 + u * .5, 1 - s[v]))
        m.face(vs, 0, uv, True)
    pt = lambda i: {k: shapes[k][i] for k in shapes}                                # noqa: E731
    for a, b in edges:
        if joint in (a, b): m.rope(pt(a if b == joint else b), pt(joint), .014, 1)
        elif crown in (a, b): m.rope(pt(a), pt(b), .016, 1)
    # the tapes: one band up every gore's edge, over cloth and slots
    col = {}
    for i in range(n):
        g, t = gore_of(full[i])
        if abs(abs(t) - .5) < .02: col.setdefault(round(g + t, 1) % GORES, []).append(i)
    for ids in col.values():
        ids.sort(key=lambda i: s[i])
        side, path = {}, []
        for k in shapes:
            pts = [shapes[k][i] for i in ids]
            mid = sum(pts, Vector()) / len(pts)
            side[k] = []
            for j in range(len(pts)):
                d = (pts[min(j + 1, len(pts) - 1)] - pts[max(j - 1, 0)]).normalized()
                ax = Vector((0, -1, 0)) if k not in ("Limp", "Lying") else Vector((0, 0, 1))
                out = (pts[j] - ax * pts[j].dot(ax) - (mid * 0)) if ax.y else Vector((0, 0, 1))
                out = out.normalized() if out.length > 1e-4 else Vector((1, 0, 0))
                side[k].append(d.cross(out).normalized() if d.cross(out).length > 1e-3 else Vector((1, 0, 0)))
        lift = {k: [] for k in shapes}
        for j, i in enumerate(ids):
            p = {}
            for k in shapes:
                up = side[k][j].cross((shapes[k][ids[min(j + 1, len(ids) - 1)]] - shapes[k][ids[max(j - 1, 0)]]).normalized())
                p[k] = shapes[k][i] + up * (.006 if k not in ("Limp", "Lying") else .012)
            path.append(p)
        m.strip(path, .017, 6, side)
    # the line to the aircraft, and the swivel where the lines meet
    foot = {k: Vector((0, 0, 0)) for k in shapes}
    foot["Lying"] = Vector((-.15, -.1, -DROP + .02))
    m.rope(foot, pt(joint), .045, 2)
    ball(m, {k: (shapes[k][joint], shapes[k][joint] - foot[k]) for k in shapes}, .045, .15, 3, 8, 2)
    # the small parachute that pulled it out and the bag, on their strap from the apex: streaming behind, later limp against the cloth
    top = pt(crown)
    down = lambda a: Vector((.15, -math.sin(a) * 0, 0))                              # noqa: E731,F841
    lay = lambda a: laid(Vector((.28, -(R * 1.06) * math.sin(a), 0))) + Vector((0, shapes["Basis"][crown].y + R * (1 - math.cos(a)) * .95 - .10, 0))         # noqa: E731
    bag = {"Basis": (lay(.42), Vector((.05, .35, -1))), "Stream": (top["Stream"] + Vector((0, -.75, 0)), Vector((0, -1, 0))),
           "Squid": (top["Squid"] + Vector((0, -.6, -.1)), Vector((0, -1, -.3)))}
    cap = {"Basis": (lay(.80), Vector((.1, .8, -1))), "Stream": (top["Stream"] + Vector((0, -1.9, 0)), Vector((0, -1, 0))),
           "Squid": (top["Squid"] + Vector((0, -1.5, -.45)), Vector((0, -1, -.5)))}
    for k in ("Limp", "Lying"):
        bag[k] = (Vector((top[k].x + .3, top[k].y - .6, -DROP + .10)), Vector((.3, -1, 0)))
        cap[k] = (Vector((top[k].x + .5, top[k].y - 1.4, -DROP + .12)), Vector((-.2, -1, 0)))
    m.rope(top, {k: bag[k][0] for k in shapes}, .025, 1)
    m.rope({k: bag[k][0] for k in shapes}, {k: cap[k][0] for k in shapes}, .025, 1)
    ball(m, bag, .09, .34, 4, 10, 4, .6)
    ball(m, cap, .20, .42, 5, 14, 5, .6)
    me = bpy.data.meshes.new("Chute")
    me.from_pydata(m.at["Basis"], [], m.faces)
    uv = me.uv_layers.new(name="UVMap")
    for p, mat, u, sm in zip(me.polygons, m.mats, m.uv, m.smooth):
        p.material_index, p.use_smooth = mat, sm
        for li, q in zip(p.loop_indices, u): uv.data[li].uv = q
    ob = bpy.data.objects.new("Chute", me)
    bpy.context.scene.collection.objects.link(ob)
    for name, c in (("Cloth", (.80, .52, .03)), ("Tape", (.62, .50, .22)), ("Strap", (.10, .11, .08)), ("Swivel", (.35, .36, .38)), ("Bag", (.13, .13, .09)), ("Pilot", (.36, .33, .20)), ("Seam", (.50, .27, .01))):
        ob.data.materials.append(material("Chute_" + name, c))
    ob.shape_key_add(name="Basis")
    for k in list(shapes)[1:]:
        sk = ob.shape_key_add(name=k)
        sk.value = 0
        for i, c in enumerate(m.at[k]): sk.data[i].co = c
    # for hooks higher than the F-104's: how the cloth on the runway lies lower, a full LOWER metres at 1, the line still on the hook
    sk = ob.shape_key_add(name="Lower")
    sk.value = 0
    for i, c in enumerate(m.at["Basis"]): sk.data[i].co = c - Vector((0, 0, LOWER * min(max(-m.at["Limp"][i].y / (RISER * .97), 0), 1)))
    bpy.data.objects.remove(o)
    w = [p for p in shapes["Basis"][:n]]
    print("canopy", sum(len(p.vertices) - 2 for p in me.polygons), "triangles, %.2f m wide, skirt %.2f, apex %.2f m behind" % (max(p.x for p in w) - min(p.x for p in w), min(-p.y for p in w), max(-p.y for p in w)))
    return ob


def material(name, c):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = .85
    m.use_backface_culling = False
    return m


# --- the compartment -------------------------------------------------------------------------------------------------------
def belly():
    """The skin of the real model, to lay the door on: a function (x, z game) -> y."""
    raw = open(HULL, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    d, buf = json.loads(raw[20:20 + n]), raw[28 + n:]
    import numpy as np

    def read(i):
        a = d["accessors"][i]
        v = d["bufferViews"][a["bufferView"]]
        t, w = {5126: ("<f4", 4), 5125: ("<u4", 4), 5123: ("<u2", 2)}[a["componentType"]]
        k = 3 if a["type"] == "VEC3" else 1
        return np.frombuffer(buf, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k)
    node = next(x for x in d["nodes"] if x.get("name") == "F104_Body")
    vs, fs = [], []
    for p in d["meshes"][node["mesh"]]["primitives"]:
        f = read(p["indices"]).reshape(-1, 3) + len(vs)
        vs += [Vector(map(float, q)) for q in read(p["attributes"]["POSITION"])]
        fs += [tuple(map(int, q)) for q in f]
    tree = BVHTree.FromPolygons(vs, fs)

    def at(x, z):
        """Lowest skin that is the fuselage, not the hook under it."""
        y = .3
        hits = []
        while True:
            h = tree.ray_cast(Vector((x, y, z)), Vector((0, 1, 0)))
            if h[0] is None or h[0].y > 1.6: break
            hits.append(h[0].y)
            y = h[0].y + .002
        return hits
    return at


def compartment(at):
    nx, nz = 5, 7
    G = [[(SIDE[0] + (SIDE[1] - SIDE[0]) * i / (nx - 1), BAY[0] + (BAY[1] - BAY[0]) * j / (nz - 1)) for i in range(nx)] for j in range(nz)]
    ys = [[(at(x, z) or [None])[0] for x, z in row] for row in G]
    print("skin", [[None if y is None else round(y, 3) for y in r] for r in ys])
    b = lambda x, y, z: Vector((x, -z, y))                                            # noqa: E731
    out = []

    def obj(name, vs, fs, mats, slots, origin=Vector()):
        me = bpy.data.meshes.new(name)
        me.from_pydata([v - origin for v in vs], [], fs)
        for p, k in zip(me.polygons, slots): p.material_index = k
        for x in mats: me.materials.append(x)
        ob = bpy.data.objects.new(name, me)
        ob.location = origin
        bpy.context.scene.collection.objects.link(ob)
        out.append(ob)
        return ob
    dark, edge = material("Bay_Dark", (.015, .016, .014)), material("Bay_Edge", (.30, .32, .28))
    skin, inside = material("Door_Skin", (.40, .43, .42)), material("Door_Inside", (.40, .15, .025))
    # the opening: a dark field a hair under the skin with a rim round it
    vs = [b(G[j][i][0], ys[j][i] - .006, G[j][i][1]) for j in range(nz) for i in range(nx)]
    fs = [(j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i) for j in range(nz - 1) for i in range(nx - 1)]
    rim = [j * nx for j in range(nz)] + [(nz - 1) * nx + i for i in range(1, nx)] + [j * nx + nx - 1 for j in range(nz - 2, -1, -1)] + [i for i in range(nx - 2, 0, -1)]
    mid = sum(vs, Vector()) / len(vs)
    k0 = len(vs)
    vs += [vs[i] + (vs[i] - mid).normalized() * .016 + Vector((0, 0, -.003)) for i in rim]
    q = len(rim)
    fs += [(rim[i], rim[(i + 1) % q], k0 + (i + 1) % q, k0 + i) for i in range(q)]
    obj("Bay", vs, fs, [dark, edge], [0] * (len(fs) - q) + [1] * q)
    # the door: a plate with thickness, hinged along the hook's side; its inside is primer
    hinge = b(SIDE[1], sum(r[-1] for r in ys) / nz - .010, sum(BAY) / 2)
    lo = [b(G[j][i][0], ys[j][i] - .020, G[j][i][1]) for j in range(nz) for i in range(nx)]
    hi = [p + Vector((0, 0, .012)) for p in lo]
    n = len(lo)
    fs, sl = [], []
    for j in range(nz - 1):
        for i in range(nx - 1):
            a = (j * nx + i, j * nx + i + 1, (j + 1) * nx + i + 1, (j + 1) * nx + i)
            fs += [a, tuple(n + k for k in a[::-1])]
            sl += [0, 1]
    for i in range(q):
        a, c = rim[i], rim[(i + 1) % q]
        fs.append((a, c, n + c, n + a))
        sl.append(0)
    door = obj("Door", lo + hi, fs, [skin, inside], sl, hinge)
    bm = bmesh.new()
    bm.from_mesh(door.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(door.data)
    bm.free()
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    done = compartment(belly())
    if "--bay" not in sys.argv: done.append(canopy())
    bpy.ops.object.select_all(action="DESELECT")
    for o in done: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", use_selection=True, export_yup=True, export_morph=True, export_morph_normal=True, export_animations=False)
    if len(sys.argv) > 2 and sys.argv[2].endswith(".blend"): bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(sys.argv[2]))
    print("wrote", OUT, os.path.getsize(OUT))


main()

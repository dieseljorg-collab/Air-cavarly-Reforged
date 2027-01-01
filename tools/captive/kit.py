"""Wooden, metal and cloth things for the dugout and the camp: each piece keeps its own grain coordinates, all of one
set are joined, unwrapped into one picture and baked (colour and light, or colour and contact shade)."""
import math
import random

import bpy
import numpy as np
from mathutils import Matrix, Vector

R = random.Random(4)
ALL = []
MATS = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ALL.clear()
    MATS.clear()


def _keep(ob, mat, dens, grain=(1, 1, 1), axis=0):
    me = ob.data
    me.materials.clear()
    me.materials.append(mat)
    n = len(me.vertices)
    p = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    p = np.roll(p, -axis, 1) * np.array(grain) + np.array([R.uniform(-50, 50) for _ in range(3)])
    me.attributes.new("grain", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", p.astype(np.float32).ravel())
    me.attributes.new("tone", "FLOAT", "POINT").data.foreach_set("value", np.full(n, R.uniform(0.82, 1.12), np.float32))
    me.attributes.new("dens", "FLOAT", "POINT").data.foreach_set("value", np.full(n, dens, np.float32))
    ALL.append(ob)
    return ob


def _object(name, me, at=(0, 0, 0), rot=(0, 0, 0)):
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    ob.matrix_world = Matrix.Translation(at) @ __import__("mathutils").Euler(rot).to_matrix().to_4x4()
    return ob


def box(size, at, mat, rot=(0, 0, 0), bevel=0.004, dens=1.0, axis=None, jitter=0.0):
    """size: full lengths. The grain runs along the longest side."""
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector([v.co[i] * size[i] + R.uniform(-jitter, jitter) for i in range(3)])
    if bevel > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES")
    me = bpy.data.meshes.new("b")
    bm.to_mesh(me)
    bm.free()
    return _keep(_object("box", me, at, rot), mat, dens, axis=int(np.argmax(size)) if axis is None else axis)


def rod(a, b, r, mat, r2=None, sides=12, dens=1.0, cuts=1, rough=0.0, caps=True, smooth=True, inside=None):
    """A round bar from a to b. inside: a point of the room; what faces away from it is left out."""
    a, b = Vector(a), Vector(b)
    l = (b - a).length
    r2 = r if r2 is None else r2
    vs, fs = [], []
    wob = [(R.uniform(-rough, rough), R.uniform(-rough, rough), 1 + R.uniform(-rough, rough) * 4) for _ in range(cuts + 1)]
    for i in range(cuts + 1):
        t = i / cuts
        for k in range(sides):
            an = 2 * math.pi * k / sides
            rr = (r + (r2 - r) * t) * wob[i][2]
            vs.append((math.cos(an) * rr + wob[i][0], math.sin(an) * rr + wob[i][1], t * l))
    for i in range(cuts):
        for k in range(sides):
            q = (k + 1) % sides
            fs.append((i * sides + k, i * sides + q, (i + 1) * sides + q, (i + 1) * sides + k))
    if caps:
        fs += [tuple(reversed(range(sides))), tuple(range(cuts * sides, (cuts + 1) * sides))]
    m = Matrix.Translation(a) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
    if inside is not None:
        keep = []
        for f in fs:
            c = sum((Vector(vs[i]) for i in f), Vector()) / len(f)
            n = Vector((c.x, c.y, 0)) if len(f) == 4 else Vector((0, 0, 1 if c.z > l / 2 else -1))
            if (m.to_3x3() @ n.normalized()).dot(Vector(inside) - m @ c) > 0:
                keep.append(f)
        fs = keep
    me = bpy.data.meshes.new("r")
    me.from_pydata(vs, [], fs)
    me.validate()
    ob = _object("rod", me)
    ob.matrix_world = m
    if smooth:
        me.shade_smooth()
        for p in me.polygons:
            if len(p.vertices) > 4:
                p.use_smooth = False
    return _keep(ob, mat, dens, axis=2)


def lathe(profile, at, mat, sides=24, rot=(0, 0, 0), dens=1.0, smooth=True):
    """profile: [(radius, height)] from the bottom up."""
    vs, fs = [], []
    for r, z in profile:
        for k in range(sides):
            an = 2 * math.pi * k / sides
            vs.append((math.cos(an) * r, math.sin(an) * r, z))
    for i in range(len(profile) - 1):
        for k in range(sides):
            q = (k + 1) % sides
            fs.append((i * sides + k, i * sides + q, (i + 1) * sides + q, (i + 1) * sides + k))
    me = bpy.data.meshes.new("l")
    me.from_pydata(vs, [], fs)
    me.validate()
    if smooth:
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(40))
    return _keep(_object("lathe", me, at, rot), mat, dens, axis=2)


def tube(points, r, mat, sides=8, dens=1.0, round_it=True):
    c = bpy.data.curves.new("t", "CURVE")
    c.dimensions = "3D"
    c.bevel_depth, c.bevel_resolution = r, max(0, sides // 4 - 1)
    c.resolution_u = 6 if round_it else 1
    sp = c.splines.new("NURBS" if round_it else "POLY")
    sp.points.add(len(points) - 1)
    for q, p in zip(sp.points, points):
        q.co = (*p, 1)
    if round_it:
        sp.use_endpoint_u, sp.order_u = True, min(4, len(points))
    ob = bpy.data.objects.new("t", c)
    bpy.context.collection.objects.link(ob)
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(ob)
    me.shade_smooth()
    return _keep(_object("tube", me), mat, dens, axis=0)


def sheet(f, nu, nv, mat, dens=1.0, thick=0.0, smooth=True):
    """f(u, v) -> point, u and v from 0 to 1."""
    vs = [tuple(f(i / nu, j / nv)) for i in range(nu + 1) for j in range(nv + 1)]
    fs = [(i * (nv + 1) + j, (i + 1) * (nv + 1) + j, (i + 1) * (nv + 1) + j + 1, i * (nv + 1) + j + 1) for i in range(nu) for j in range(nv)]
    me = bpy.data.meshes.new("s")
    me.from_pydata(vs, [], fs)
    if smooth:
        me.shade_smooth()
    ob = _object("sheet", me)
    _keep(ob, mat, dens)
    if thick:
        m = ob.modifiers.new("t", "SOLIDIFY")
        m.thickness = thick
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="t")
    return ob


def label(image, w, h, at, rot, dens=2.0, grid=1, sag=None):
    """A picture on a flat piece; its own coordinates are kept in the `grain` attribute."""
    vs = [((i / grid - 0.5) * w, (j / grid - 0.5) * h, (sag(i / grid, j / grid) if sag else 0)) for i in range(grid + 1) for j in range(grid + 1)]
    fs = [(i * (grid + 1) + j, (i + 1) * (grid + 1) + j, (i + 1) * (grid + 1) + j + 1, i * (grid + 1) + j + 1) for i in range(grid) for j in range(grid)]
    me = bpy.data.meshes.new("p")
    me.from_pydata(vs, [], fs)
    me.shade_smooth()
    ob = _object("label", me, at, rot)
    _keep(ob, picture(image), dens)
    g = np.array([(i / grid, j / grid, 0) for i in range(grid + 1) for j in range(grid + 1)], np.float32)
    me.attributes["grain"].data.foreach_set("vector", g.ravel())
    return ob


# --- materials ------------------------------------------------------------------------------------------------
def _new(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    d = nt.nodes.new("ShaderNodeBsdfDiffuse")
    nt.links.new(d.outputs[0], out.inputs[0])
    a = nt.nodes.new("ShaderNodeAttribute")
    a.attribute_name = "grain"
    return m, nt, d, a


def lin(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04 else x / 12.92 for x in c)


def stuff(name, dark, light, stretch=(1, 1, 1), scale=8.0, detail=8.0, fine=0.0, lo=0.35, hi=0.65, rough=0.6, spots=None):
    """Two colours mixed by noise drawn out along the grain. fine: a second, much finer noise. spots: (colour, scale, above)."""
    if name in MATS:
        return MATS[name]
    m, nt, d, a = _new(name)
    N, L = nt.nodes.new, nt.links.new
    mp = N("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = stretch
    L(a.outputs["Vector"], mp.inputs[0])
    n = N("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value, n.inputs["Detail"].default_value, n.inputs["Roughness"].default_value = scale, detail, rough
    L(mp.outputs[0], n.inputs["Vector"])
    ramp = N("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = lo, hi
    ramp.color_ramp.elements[0].color = (*lin(dark), 1)
    ramp.color_ramp.elements[1].color = (*lin(light), 1)
    L(n.outputs[0], ramp.inputs[0])
    col = ramp.outputs[0]
    t = N("ShaderNodeAttribute")
    t.attribute_name = "tone"
    k = t.outputs["Fac"]
    if fine > 0:
        n2 = N("ShaderNodeTexNoise")
        n2.inputs["Scale"].default_value = scale * 14
        L(mp.outputs[0], n2.inputs["Vector"])
        mr = N("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = 0.3, 0.7
        mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = 1 - fine, 1 + fine
        L(n2.outputs[0], mr.inputs[0])
        mu = N("ShaderNodeMath")
        mu.operation = "MULTIPLY"
        L(k, mu.inputs[0])
        L(mr.outputs[0], mu.inputs[1])
        k = mu.outputs[0]
    sc = N("ShaderNodeVectorMath")
    sc.operation = "SCALE"
    L(col, sc.inputs[0])
    L(k, sc.inputs["Scale"])
    col = sc.outputs[0]
    if spots:
        n3 = N("ShaderNodeTexNoise")
        n3.inputs["Scale"].default_value = spots[1]
        L(a.outputs["Vector"], n3.inputs["Vector"])
        mr = N("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = spots[2], spots[2] + 0.05
        L(n3.outputs[0], mr.inputs[0])
        mx = N("ShaderNodeMix")
        mx.data_type = "RGBA"
        L(mr.outputs[0], mx.inputs[0])
        L(col, mx.inputs[6])
        mx.inputs[7].default_value = (*lin(spots[0]), 1)
        col = mx.outputs[2]
    L(col, d.inputs[0])
    MATS[name] = m
    return m


def wood(name, dark, light, scale=3.0):
    return stuff(name, dark, light, stretch=(1, 14, 14), scale=scale, detail=10, fine=0.12, rough=0.65, spots=(tuple(x * 0.55 for x in dark), 5.0, 0.70))


def paint(name, c, worn=(0.33, 0.30, 0.26), much=0.69):
    return stuff(name, [x * 0.86 for x in c], [min(1, x * 1.1) for x in c], scale=6, fine=0.03, spots=(worn, 11.0, much))


def glow(name, c, power):
    if name not in MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        out, e = nt.nodes.new("ShaderNodeOutputMaterial"), nt.nodes.new("ShaderNodeEmission")
        e.inputs[0].default_value, e.inputs[1].default_value = (*lin(c), 1), power
        nt.links.new(e.outputs[0], out.inputs[0])
        MATS[name] = m
    return MATS[name]


def picture(path):
    if path not in MATS:
        m, nt, d, a = _new(path)
        im = nt.nodes.new("ShaderNodeTexImage")
        im.image = bpy.data.images.load(path)
        im.extension = "EXTEND"
        nt.links.new(a.outputs["Vector"], im.inputs[0])
        nt.links.new(im.outputs[0], d.inputs[0])
        MATS[path] = m
    return MATS[path]


# --- one mesh, one picture ------------------------------------------------------------------------------------
def join(name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in ALL:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ALL[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    ALL.clear()
    return ob


def unwrap(ob, margin):
    me = ob.data
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    n = len(me.loops)
    vi = np.empty(n, np.int32)
    me.loops.foreach_get("vertex_index", vi)
    dens = np.empty(len(me.vertices), np.float32)
    me.attributes["dens"].data.foreach_get("value", dens)
    uv = np.empty(n * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * dens[vi][:, None]
    me.uv_layers[0].data.foreach_set("uv", uv.ravel())
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method="FRACTION", margin=margin, shape_method="AABB")
    bpy.ops.object.mode_set(mode="OBJECT")


def bake(ob, size, kind, samples, light=()):
    """kind: DIFFUSE (light: which parts) or AO. Returns float pixels, rows from the bottom."""
    img = bpy.data.images.new("bake", size, size, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    for m in ob.data.materials:
        nt = m.node_tree
        for n in nt.nodes:
            n.select = False
        t = nt.nodes.get("TARGET") or nt.nodes.new("ShaderNodeTexImage")
        t.name = "TARGET"
        t.image = img
        t.select = True
        nt.nodes.active = t
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.max_bounces = 5
    sc.render.bake.margin = 6
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    kw = {"pass_filter": set(light)} if kind in ("DIFFUSE",) else {}
    bpy.ops.object.bake(type=kind, **kw)
    px = np.empty(size * size * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(size, size, 4)[..., :3].copy()


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)


def finish(ob, png_or_jpg, pixels):
    """Puts the baked picture on it as its only material."""
    from PIL import Image
    Image.fromarray((srgb(pixels)[::-1] * 255 + 0.5).astype(np.uint8)).save(png_or_jpg, quality=93)
    me = ob.data
    me.materials.clear()
    for a in ("grain", "tone", "dens"):
        me.attributes.remove(me.attributes[a])
    m = bpy.data.materials.new(ob.name)
    m.use_nodes = True
    b = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
    im = m.node_tree.nodes.new("ShaderNodeTexImage")
    im.image = bpy.data.images.load(png_or_jpg)
    m.node_tree.links.new(im.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.9
    me.materials.append(m)
    for p in me.polygons:
        p.material_index = 0

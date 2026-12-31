"""Gulf War ground vehicles from Sketchfab models, split and slimmed for the game.

Sources and licences: models/licenses/{t72,scud}_model_license.txt.
(The game's Humvee is no longer the Sketchfab one: tools/coldwar/humvee.py. Do not write over it.)

For each vehicle this reads the unpacked Sketchfab glTF, brings it to real size in the game frame
(Blender: X right, Y forward, Z up, ground at z 0), sorts its loose pieces into the nodes
VehicleView looks for, drops what a phone never sees (tread blocks, bolts), decimates and paints it
desert sand. The Scud launcher keeps its own textures, repainted and packed into one atlas; the T-72
comes without textures and the Humvee with flat colours, so theirs is baked (crevice shading, dust):

  Body, Turret, Turret/Gun, Turret/Gun/Muzzle, Wheel_<n> (origin on the hub), Gunner
  Erector (scud only): the missile on its cradle, origin on the hinge at the back; pitch it up to
  raise the missile.

All wheels of one size on one side share one mesh, so the renderer can draw them together.

Headless:  python -I tools/vehicles/import_sketchfab.py <kind> <dir with scene.gltf> <out.glb>
(needs bpy 5.x, numpy and Pillow; then `godot --headless --path . --import`)
"""
import math
import os
import re
import sys
import tempfile

import bpy  # noqa: I001  (bpy first: it makes bmesh and mathutils importable)
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageFilter

US_SAND = (150, 129, 96)        # CARC Tan 686, darkened for the game's bright sun
IRAQ_SAND = (133, 114, 79)      # Iraqi sand-yellow

# length: real hull length (m); hull: (min, max) of the hull along its forward axis, in import
# units; fwd: forward axis in the import; mid: hull centre across; ground: z of the track/tyre
# bottom; turret, gun, muzzle: pivots in import units; tris: budget per part.
SPEC = {
    "t72": {"fwd": "x", "length": 6.86, "hull": (-1.64, 1.63), "mid": 0.0, "ground": -0.01,
            "turret": (0.0, 0.0, 0.62), "gun": None, "muzzle": None,
            "tris": {"Body": 9000, "Turret": 4200, "Gun": 500, "Wheel": 620}, "min_size": 0.1},
    "humvee": {"fwd": "-y", "length": 4.72, "hull": (-1.42, 1.53), "mid": 0.0, "ground": 0.025,
               "tris": {"Body": 8500, "Wheel": 700}, "min_size": 0.06},
    "scud": {"fwd": "-y", "length": 13.36, "hull": (-15.14, 17.0), "mid": 0.0, "ground": -4.33,
             "erector": (0.0, 14.6, 1.6),
             "tris": {"Body": 6500, "Erector": 3500, "Wheel": 560}, "min_size": 0.1},
}

# wheel hubs in import units: (along, z, radius), and how far out from the middle they start
WHEELS = {
    "t72": {"hubs": [(-0.845, 0.2, 0.182), (-0.455, 0.2, 0.182), (-0.055, 0.2, 0.182), (0.335, 0.2, 0.182),
                     (0.73, 0.2, 0.182), (1.15, 0.197, 0.182), (-1.225, 0.335, 0.14), (1.475, 0.38, 0.13)],
            "out": 0.55},
    "scud": {"hubs": [(-8.5, -2.33, 1.95), (-3.31, -2.33, 1.95), (4.79, -2.33, 1.95), (10.24, -2.33, 1.95)],
             "out": 1.5},
    "humvee": {"hubs": [(-1.015, 0.297, 0.3), (1.035, 0.297, 0.3)], "out": 0.43},
}

# only pieces with these materials can be a wheel (default: any)
WHEEL_MATS = {"scud": ("lambert1",)}

# pieces of a wheel lower than this (import units) are left out: bolts, tread strips
WHEEL_BITS = {"t72": 0.07, "humvee": 0.16}

# texture atlas: material -> (size in the atlas, how it is repainted)
#   paint: sand, keeping the panel detail; rubber: dusty tyre
ATLAS = {
    "scud": {"lambert7": ((1024, 1024), "paint"), "lambert1": ((512, 512), "rubber"),
             "lambert8": ((256, 256), "glass")},
}
PAD = 8


# --- mesh pieces ------------------------------------------------------------------------------
def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    dg = bpy.context.evaluated_depsgraph_get()
    out = {}
    # ("Icosphere" is what the importer draws the T-72's bones with, not part of the model)
    for o in [o for o in bpy.data.objects if o.type == 'MESH' and not o.name.startswith("Icosphere")]:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg)
        me.transform(o.matrix_world)
        # Sketchfab cuts big meshes in chunks (X_0, X_0.001 here), some of them through a piece
        out.setdefault((re.sub(r"\.\d+$", "", o.name), me.materials[0].name if me.materials else ""), []).append(me)
    return [(name, m, mes) for (name, m), mes in out.items()]


def islands(bm):
    """Loose pieces of a welded bmesh: lists of faces."""
    seen, out = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        seen.add(f)
        todo, piece = [f], []
        while todo:
            g = todo.pop()
            piece.append(g)
            for v in g.verts:
                for h in v.link_faces:
                    if h not in seen:
                        seen.add(h)
                        todo.append(h)
        out.append(piece)
    return out


def box(piece):
    co = np.array([v.co for f in piece for v in f.verts])
    return co.min(0), co.max(0)


def wheel_of(kind, lo, hi):
    """(hub index, side) of the wheel a piece belongs to, or None."""
    w = WHEELS.get(kind)
    if not w:
        return None
    s = SPEC[kind]
    ax = 0 if s["fwd"] == "x" else 1
    across = 1 - ax
    c = (lo[across] + hi[across]) / 2 - s["mid"]
    if kind == "t72" and hi[across] - lo[across] > 0.2:
        return None            # a track link going round the sprocket or the idler
    if min(abs(lo[across] - s["mid"]), abs(hi[across] - s["mid"])) < w["out"]:
        return None
    for i, (a, z, r) in enumerate(w["hubs"]):
        if lo[ax] >= a - r and hi[ax] <= a + r and lo[2] >= z - r and hi[2] <= z + r:
            return i, 1 if c > 0 else -1
    return None


def part_of(kind, name, mat, lo, hi, tris):
    """Which node a piece goes into, or None to leave it out."""
    if kind == "t72" and (name.startswith("Object_")):
        return "Gun"
    if kind == "scud" and mat == "lambert1" and tris < 500:
        return None            # tread blocks: 170 triangles each, a few thousand of them
    if mat in WHEEL_MATS.get(kind, (mat,)):
        w = wheel_of(kind, lo, hi)
        if w:
            return ("Wheel",) + w
    if kind == "humvee":
        return "Body"
    if kind == "t72":
        return "Turret" if name.startswith("Main") else "Body"
    if kind == "scud":
        if lo[2] > 1.5 and max(abs(lo[0]), abs(hi[0])) < 2.5 and not (hi[2] < 2.5 and hi[1] < 0.0):
            return "Erector"
        if hi[1] - lo[1] > 10 and lo[2] > 0.5 and max(abs(lo[0]), abs(hi[0])) < 2.5:
            return "Erector"       # the cradle's side beams
        if lo[1] > 14.4 and lo[2] > 0.5:
            return "Erector"
        return "Body"
    raise KeyError(kind)


def sort_pieces(kind, src, texture=None):
    """{part: bmesh} in import units, with a material index per face into `mats`."""
    parts, mats, n_isl, links = {}, [], 0, []
    for name, m, chunks in src:
        bm = bmesh.new()
        for me in chunks:
            bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4 * (SPEC[kind]["hull"][1] - SPEC[kind]["hull"][0]) / 7)
        bm.faces.ensure_lookup_table()
        uv = bm.loops.layers.uv.active
        for piece in islands(bm):
            lo, hi = box(piece)
            tris = sum(len(f.verts) - 2 for f in piece)
            if np.linalg.norm(hi - lo) * scale_of(kind) < SPEC[kind]["min_size"]:
                continue
            part = part_of(kind, name, m, lo, hi, tris)
            if part is None or (part[0] == "Wheel" and (hi - lo)[2] < WHEEL_BITS.get(kind, 0.0)):
                continue           # (or a wheel bolt, a tread strip)
            if m not in mats:
                mats.append(m)
            out = parts.setdefault(part, bmesh.new())
            tag = out.faces.layers.int.get("piece") or out.faces.layers.int.new("piece")
            isl = out.faces.layers.int.get("island") or out.faces.layers.int.new("island")
            n_isl += 1
            ouv = out.loops.layers.uv.verify()
            look = piece_kind(kind, part, m, lo, hi)
            if look == TRACK:
                if tris > 150:
                    links.append(((lo + hi) / 2, (hi[1] - lo[1]) / 2))
                continue
            vmap = {}
            for f in piece:
                vs = []
                for v in f.verts:
                    if v not in vmap:
                        vmap[v] = out.verts.new(v.co)
                    vs.append(vmap[v])
                try:
                    nf = out.faces.new(vs)
                except ValueError:
                    continue
                nf.material_index = mats.index(m)
                nf[tag] = face_kind(f, uv, texture) if texture is not None and m == "BaseColor" else look
                nf[isl] = n_isl
                if uv:
                    for a, b in zip(nf.loops, f.loops):
                        a[ouv].uv = b[uv].uv
        bm.free()
    if links:
        layers = parts["Body"].faces.layers.int
        track_ribbon(parts["Body"], links, layers["piece"], layers["island"], n_isl)
    return parts, mats


def track_ribbon(out, links, tag, isl, n):
    """The T-72's track links (180 triangles each) as plain plates, one per link, each lying along
    the line from the link before it to the link after it."""
    for side in (-1, 1):
        mids = [lk for lk in links if lk[0][1] * side > 0]
        for mid, half in mids:
            near = sorted(((np.hypot(*(o - mid)[[0, 2]]), k) for k, (o, _h) in enumerate(mids)))[1:]
            a = mids[near[0][1]][0]
            # the neighbour on the other side
            b = next((mids[k][0] for d, k in near[1:4] if np.dot((mids[k][0] - mid)[[0, 2]], (a - mid)[[0, 2]]) < 0), 2 * mid - a)
            t = np.array((b[0] - a[0], 0.0, b[2] - a[2]))
            t /= np.linalg.norm(t)
            up = np.array((-t[2], 0.0, t[0]))
            y = np.array((0.0, 1.0, 0.0))
            v = {}
            for i in (-1, 1):
                for j in (-1, 1):
                    for k in (-1, 1):
                        v[i, j, k] = out.verts.new(mid + t * i * 0.031 + y * j * half + up * k * 0.011)
            n += 1
            for q in (((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1)), ((-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)),
                      ((-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1)), ((-1, 1, -1), (1, 1, -1), (1, 1, 1), (-1, 1, 1))):
                f = out.faces.new([v[c] for c in q])
                f.normal_update()
                if f.normal.dot(f.calc_center_median() - Vector(mid)) < 0:
                    f.normal_flip()
                f[tag] = TRACK
                f[isl] = n


def scale_of(kind):
    s = SPEC[kind]
    return s["length"] / (s["hull"][1] - s["hull"][0])


# The baked ones are coloured by what each piece (or face) is.
BAKED = ("t72", "humvee")
PAINT, TRACK, RUBBER, METAL, GLASS, RED, AMBER = range(7)
COLOURS = {TRACK: (78, 68, 58), RUBBER: (50, 47, 43), METAL: (52, 51, 50), GLASS: (24, 30, 34),
           RED: (120, 28, 20), AMBER: (190, 100, 30)}


def face_kind(f, uv, texture):
    """What a face of the Humvee is, from the flat colour its texture gives it."""
    h, w = texture.shape[:2]
    c = sum((lp[uv].uv for lp in f.loops), Vector((0, 0))) / len(f.loops)
    r, g, b = (int(v) for v in texture[min(int((1 - c.y % 1) * h), h - 1), min(int(c.x % 1 * w), w - 1)])
    if r > 1.8 * g:
        return RED
    if r > 1.5 * g and r > 140:
        return AMBER
    return PAINT if r > 80 else RUBBER


def piece_kind(kind, part, mat, lo, hi):
    if mat == "Glass":
        return GLASS
    if kind != "t72":
        return PAINT
    size = hi - lo
    if part == "Body":
        # the track links: across the track's width, out by the sides, down low or on the top run
        if min(abs(lo[1]), abs(hi[1])) > 0.55 and size[0] < 0.12 and size[1] < 0.27 and hi[2] < 0.56:
            return TRACK
    if part == "Turret" and lo[2] > 1.1 and size[0] > size[1] and hi[2] < 1.3:
        return METAL           # the NSVT on the commander's cupola
    return PAINT


# --- the game frame -----------------------------------------------------------------------------
def frame(kind):
    """Import units -> metres, forward +Y, ground z 0, hull centred."""
    s = SPEC[kind]
    along = (s["hull"][0] + s["hull"][1]) / 2
    if s["fwd"] == "x":
        c, r = Vector((along, s["mid"], s["ground"])), math.pi / 2
    else:
        c, r = Vector((s["mid"], along, s["ground"])), math.pi
    return Matrix.Scale(scale_of(kind), 4) @ Matrix.Rotation(r, 4, 'Z') @ Matrix.Translation(-c)


def island_verts(me):
    ids = me.attributes["island"].data
    out = {}
    for p in me.polygons:
        out.setdefault(ids[p.index].value, set()).update(p.vertices)
    return out


def island_boxes(me):
    out = {}
    for i, vs in island_verts(me).items():
        co = np.array([me.vertices[v].co for v in vs])
        out[i] = (co.min(0), co.max(0))
    return out


def to_mesh(bm, name, m, origin, tris):
    bm.transform(m)
    bm.transform(Matrix.Translation(-origin))
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    n = len(bm.faces)
    bm.to_mesh(me)
    bm.free()
    if tris and n > tris:
        limits = island_boxes(me)
        o = bpy.data.objects.new("tmp", me)
        bpy.context.scene.collection.objects.link(o)
        d = o.modifiers.new("d", 'DECIMATE')
        d.ratio = tris / n
        d.use_collapse_triangulate = True
        dg = bpy.context.evaluated_depsgraph_get()
        slim = bpy.data.meshes.new_from_object(o.evaluated_get(dg), depsgraph=dg)
        bpy.data.objects.remove(o)
        slim.name = name
        me = slim
        # collapsing a nearly flat piece can throw a corner far out: keep each piece in its own box
        for i, vs in island_verts(me).items():
            lo, hi = limits[i]
            for v in vs:
                me.vertices[v].co = np.clip(me.vertices[v].co, lo, hi)
    print("  %-10s %6d -> %5d tris" % (name, n, len(me.polygons)))
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(38))
    return me


# --- textures -------------------------------------------------------------------------------------
def repaint(img, how, sand):
    a = np.asarray(img.convert('RGB'), dtype=np.float32)
    lum = a @ np.array([0.3, 0.59, 0.11], dtype=np.float32)
    if how == "paint":
        # the old paint's patches go (divide by the local brightness), its panel lines, scratches,
        # grilles and holes stay
        soft = np.asarray(Image.fromarray(lum.astype(np.uint8)).filter(ImageFilter.GaussianBlur(img.width / 42)), dtype=np.float32)
        level = max(float(np.median(lum[lum > 25])), 1.0)
        detail = np.clip((lum + 6) / (soft + 6), 0.35, 1.5) ** 0.85
        broad = np.clip(lum / level, 0.12, 1.0) ** 0.55
        k = detail * broad
        out = np.array(sand, dtype=np.float32) * k[..., None]
        # rust and lamps keep a little of their own colour
        out += (a - lum[..., None]) * 0.35
    elif how == "rubber":
        out = np.array([66, 60, 52], dtype=np.float32) * (np.clip(lum / 45, 0.35, 2.4) ** 0.6)[..., None]
    elif how == "glass":
        out = np.empty_like(a)
        out[:] = (22, 27, 31)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def source_images(src_dir):
    """material name -> base colour image file."""
    import json
    g = json.load(open(os.path.join(src_dir, "scene.gltf"), encoding="utf-8"))
    out = {}
    root = os.path.realpath(src_dir)
    for m in g["materials"]:
        t = m.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if t is None:
            continue
        p = os.path.realpath(os.path.join(src_dir, g["images"][g["textures"][t["index"]]["source"]]["uri"]))
        if p.startswith(root + os.sep):
            out[m["name"]] = p
    return out


def build_atlas(kind, src_dir, sand):
    """The atlas image and {material: (x, y, w, h)} in uv units (v up)."""
    files = source_images(src_dir)
    cells = sorted(ATLAS[kind].items(), key=lambda c: (-c[1][0][1], -c[1][0][0]))
    W = 2048 if sum(c[1][0][0] * c[1][0][1] for c in cells) > 1024 * 1024 * 1.05 else 1280
    x = y = row = 0
    at = {}
    for name, ((w, h), _how) in cells:
        if x + w > W:
            x, y, row = 0, y + row, 0
        at[name] = (x, y)
        x += w
        row = max(row, h)
    H = -(-(y + row) // 256) * 256
    atlas = Image.new('RGB', (W, H), sand)
    rects = {}
    for name, ((w, h), how) in cells:
        pad = PAD if w > 64 else 2
        iw, ih = w - 2 * pad, h - 2 * pad
        img = Image.open(files[name]) if name in files else Image.new('RGB', (iw, ih))
        img = repaint(img.convert('RGBA') if 'A' in img.mode else img.convert('RGB'), how, sand)
        img = img.resize((iw, ih), Image.LANCZOS)
        cx, cy = at[name]
        cell = Image.fromarray(np.pad(np.asarray(img), ((pad, pad), (pad, pad), (0, 0)), mode='edge'))
        atlas.paste(cell, (cx, cy))
        rects[name] = ((cx + pad) / W, 1 - (cy + pad + ih) / H, iw / W, ih / H)
    print("  atlas %dx%d" % (W, H))
    return atlas, rects


def to_atlas(bm, mats, rects):
    uv = bm.loops.layers.uv.active
    for f in bm.faces:
        name = mats[f.material_index]
        x, y, w, h = rects[name]
        us = [lp[uv].uv for lp in f.loops]
        du, dv = (math.floor(min(u[i] for u in us) + 1e-2) for i in (0, 1))
        for lp in f.loops:
            u, v = lp[uv].uv
            lp[uv].uv = (x + w * min(max(u - du, 0.0), 1.0), y + h * min(max(v - dv, 0.0), 1.0))
        f.material_index = 0


# --- baked paint -----------------------------------------------------------------------------------
def bake(objs, sand, size=2048):
    """Unwrap all parts into one sheet and bake colour, crevice shading, dust and wear into it."""
    colours = {**COLOURS, PAINT: sand}
    meshes = {o.data.name: o for o in objs if o.type == 'MESH'}     # one object per shared mesh
    scene = bpy.context.scene
    bpy.ops.object.select_all(action='DESELECT')
    for o in meshes.values():
        o.select_set(True)
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
        kinds = o.data.attributes["piece"]
        col = o.data.color_attributes.new("paint", 'FLOAT_COLOR', 'CORNER')
        for p in o.data.polygons:
            c = [(v / 255) ** 2.2 for v in colours[kinds.data[p.index].value]]
            for li in p.loop_indices:
                # the rubber rims of the road wheels
                if o.name.startswith("Wheel") and o.get("rubber"):
                    v = o.data.vertices[o.data.loops[li].vertex_index].co
                    rim = math.hypot(v.y, v.z) > o["rubber"]
                    col.data[li].color = [((x / 255) ** 2.2) for x in colours[RUBBER if rim else PAINT]] + [1.0]
                else:
                    col.data[li].color = c + [1.0]
    bpy.context.view_layer.objects.active = next(iter(meshes.values()))
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0008, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    img = bpy.data.images.new("bake", size, size)
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    vc = nt.nodes.new('ShaderNodeVertexColor')
    vc.layer_name = "paint"
    ao = nt.nodes.new('ShaderNodeAmbientOcclusion')
    ao.samples = 8
    ao.inputs['Distance'].default_value = 0.45
    noise = nt.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 5.0
    noise.inputs['Detail'].default_value = 8.0
    ramp = nt.nodes.new('ShaderNodeMapRange')
    ramp.inputs['From Min'].default_value, ramp.inputs['From Max'].default_value = 0.3, 0.7
    ramp.inputs['To Min'].default_value, ramp.inputs['To Max'].default_value = 0.74, 1.1
    shade = nt.nodes.new('ShaderNodeMapRange')
    shade.inputs['To Min'].default_value, shade.inputs['To Max'].default_value = 0.22, 1.0
    mul = nt.nodes.new('ShaderNodeMath')
    mul.operation = 'MULTIPLY'
    geo = nt.nodes.new('ShaderNodeNewGeometry')
    nt.links.new(geo.outputs['Position'], noise.inputs['Vector'])
    nt.links.new(noise.outputs[0], ramp.inputs['Value'])
    nt.links.new(ao.outputs['AO'], shade.inputs['Value'])
    nt.links.new(ramp.outputs[0], mul.inputs[0])
    nt.links.new(shade.outputs[0], mul.inputs[1])
    nt.links.new(vc.outputs['Color'], em.inputs['Color'])
    nt.links.new(mul.outputs[0], em.inputs['Strength'])
    nt.links.new(em.outputs[0], out.inputs[0])
    tex = nt.nodes.new('ShaderNodeTexImage')
    tex.image = img
    nt.nodes.active = tex
    for o in meshes.values():
        o.data.materials.clear()
        o.data.materials.append(mat)
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 4
    scene.render.bake.margin = 6
    bpy.ops.object.bake(type='EMIT')
    a = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(size, size, 4)[::-1, :, :3]
    a = np.where(a <= 0.0031308, a * 12.92, 1.055 * np.maximum(a, 1e-6) ** (1 / 2.4) - 0.055) \
        if img.colorspace_settings.name != 'sRGB' else a
    for o in meshes.values():
        o.data.color_attributes.remove(o.data.color_attributes["paint"])
    return Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))


# --- build --------------------------------------------------------------------------------------
def build(kind, src_dir, out):
    print(kind)
    s = SPEC[kind]
    texture = None
    if kind == "humvee":
        texture = np.asarray(Image.open(source_images(src_dir)["BaseColor"]).convert('RGB'))
    parts, mats = sort_pieces(kind, load(os.path.join(src_dir, "scene.gltf")), texture)
    m = frame(kind)
    scale = scale_of(kind)
    sand = US_SAND if kind == "humvee" else IRAQ_SAND
    atlas = None
    if kind not in BAKED:
        atlas, rects = build_atlas(kind, src_dir, sand)
        for bm in parts.values():
            to_atlas(bm, mats, rects)
    if kind == "t72":
        # trunnion and muzzle from the gun itself
        lo, hi = box(list(parts["Gun"].faces))
        yc = (lo[1] + hi[1]) / 2
        tip = [v.co for v in parts["Gun"].verts if v.co.x > hi[0] - 0.03]
        zc = (min(c.z for c in tip) + max(c.z for c in tip)) / 2
        s["gun"], s["muzzle"] = (lo[0] + 0.12, yc, zc), (hi[0], yc, zc)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    col = bpy.context.scene.collection
    zero = Vector((0, 0, 0))

    def node(name, mesh, at, parent=None):
        o = bpy.data.objects.new(name, mesh)
        col.objects.link(o)
        o.location = at - (parent["at"] if parent else zero)
        if parent:
            o.parent = parent["obj"]
        return {"obj": o, "at": at}

    node("Body", to_mesh(parts["Body"], "Body", m, zero, s["tris"].get("Body")), zero)
    if "Turret" in parts:
        at = m @ Vector(s["turret"])
        turret = node("Turret", to_mesh(parts["Turret"], "Turret", m, at, s["tris"].get("Turret")), at)
        g_at = m @ Vector(s["gun"])
        gun = node("Gun", to_mesh(parts["Gun"], "Gun", m, g_at, s["tris"].get("Gun")), g_at, turret)
        node("Muzzle", None, m @ Vector(s["muzzle"]), gun)
        node("Gunner", None, at)
    if "Erector" in parts:
        at = m @ Vector(s["erector"])
        node("Erector", to_mesh(parts["Erector"], "Erector", m, at, s["tris"].get("Erector")), at)
    # wheels: one mesh per size and side, shared by every wheel of that size on that side
    shared, n = {}, 0
    for key in sorted(k for k in parts if isinstance(k, tuple)):
        _w, hub, side = key
        bm = parts[key]
        lo, hi = box(list(bm.faces))
        a, z, r = WHEELS[kind]["hubs"][hub]
        across = (lo[1] + hi[1]) / 2 if s["fwd"] == "x" else (lo[0] + hi[0]) / 2
        at = m @ (Vector((a, across, z)) if s["fwd"] == "x" else Vector((across, a, z)))
        size = (r, side, z)
        if size not in shared:
            shared[size] = to_mesh(bm, "WheelMesh_%d" % len(shared), m, at, s["tris"].get("Wheel"))
        w = node("Wheel_%d" % n, shared[size], at)
        if kind == "t72" and hub < 6:
            w["obj"]["rubber"] = r * scale * 0.8
        n += 1
    print("  %d wheels, %d wheel meshes" % (n, len(shared)))
    bpy.context.view_layer.update()
    objs = list(bpy.data.objects)
    if kind in BAKED:
        atlas = bake(objs, sand)
    # one material for the whole vehicle
    tmp = os.path.join(tempfile.mkdtemp(), kind + ".png")
    atlas.save(tmp)
    mat = bpy.data.materials.new(kind + "_paint")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = 0.85
    bsdf.inputs['Metallic'].default_value = 0.0
    tex = mat.node_tree.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.load(tmp)
    tex.image.name = kind
    mat.node_tree.links.new(tex.outputs[0], bsdf.inputs['Base Color'])
    total = 0
    for o in objs:
        if "rubber" in o:
            del o["rubber"]
        if o.type == 'MESH':
            o.data.materials.clear()
            o.data.materials.append(mat)
            for a in ("piece", "island"):
                if a in o.data.attributes:
                    o.data.attributes.remove(o.data.attributes[a])
            total += len(o.data.polygons)
    P = [o.matrix_world @ Vector(c) for o in objs if o.type == 'MESH' for c in o.bound_box]
    print("  TOTAL %d tris, x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f" % (
        (total,) + tuple(f(p[i] for p in P) for i in range(3) for f in (min, max))))
    for name in ("Turret", "Gun", "Muzzle", "Erector"):
        o = bpy.data.objects.get(name)
        if o:
            print("  %s at %s" % (name, [round(v, 2) for v in o.matrix_world.translation]))
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='JPEG',
                              export_image_quality=90, export_animations=False, export_yup=True)
    print("  wrote %s, %d KB" % (out, os.path.getsize(out) // 1024))


if __name__ == "__main__":
    build(*sys.argv[-3:])

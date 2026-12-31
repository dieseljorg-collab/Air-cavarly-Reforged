"""Build the ZSU-23-4 for the game: models/vehicles/zsu234.glb.

    python build_zsu234.py preview <out dir>          grey renders, back faces in red
    python build_zsu234.py bake <cache dir>           unwrap and paint the textures (~2 min)
    python build_zsu234.py export <cache dir> <models/vehicles dir>

Headless Blender (pip install bpy) and Pillow. The painting comes from the M1A1's build script.
Run `godot --headless --import` afterwards. Phone budget: one material on one 2048 atlas, and both
wheels of an axle in one mesh, so the whole vehicle is a dozen draw calls.
"""
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "abrams"))
sys.path.insert(0, HERE)
import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFont
import build_m1a1 as paint
import parts as P

NAMES = ["Body", "Road", "Idler", "Sprocket", "TrackLink", "Turret", "Gun", "Radar", "Dish"]
SIZE = 2048
GREEN = (.078, .092, .044)       # Soviet protective green, as on the 1988 vehicles (tools/coldwar/)
SUNLIT = np.array([.70, .70, .68], np.float32)      # the game's sun is bright: keeps the paint from bleaching
G = "hull"                      # the M1A1 script's outdoor look
paint.GROUPS = {G: NAMES}
paint.SIZE = {G: SIZE}
paint.LOOK.update(Paint=("paint", GREEN, .72, 0), Gun=("dusty", (.030, .031, .034), .50, .5), Wood=("dusty", (.20, .125, .065), .9, 0),
                  Dish=("paint", (.095, .110, .060), .80, 0), Rubber=("dusty", (.028, .028, .027), .92, 0), Steel=("dusty", (.095, .085, .072), .6, .5),
                  Dark=("clean", (.012, .012, .012), .8, 0), Glass=("clean", (.012, .022, .030), .08, 0))
paint.EARTH.update(dust=(.105, .085, .055), edge=tuple(v * 1.7 + .02 for v in GREEN), dusty=(.10, .085, .060), heavy=.55, sign=(.70, .70, .66), soot=None)
paint.DECALS = {G: [("d_number.png", .80, 2.19, .50, .20, .85)]}


def assemble():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = {}
    for part, parent in P.all_parts():
        obs[part.name] = part.build(obs.get(parent))
    return obs


def belt(link):
    """Matrices that lay LINKS copies of the shoe along the belt, on the right-hand side."""
    pts = P.track_path()
    q = pts + pts[:1]
    run = [0.0]
    for a, b in zip(q, q[1:]):
        run.append(run[-1] + math.dist(a, b))
    step = run[-1] / P.LINKS

    def at(d):
        d %= run[-1]
        k = max(i for i in range(len(run) - 1) if run[i] <= d)
        f = (d - run[k]) / max(1e-6, run[k + 1] - run[k])
        return Vector((q[k][0] + (q[k + 1][0] - q[k][0]) * f, q[k][1] + (q[k + 1][1] - q[k][1]) * f))
    out = []
    for k in range(P.LINKS):
        a, b = at(k * step - step / 2), at(k * step + step / 2)
        c, t = (a + b) / 2, b - a
        out.append(Matrix.Translation((P.TRACK_X, c.x, c.y)) @ Matrix.Rotation(math.atan2(t.y, t.x), 4, 'X') @ Matrix.Diagonal((1, step / .1345, 1, 1)))
    print("belt %.2f m, shoe %.1f mm" % (run[-1], step * 1000))
    return out


def join(name, bits, at=(0, 0, 0)):
    """One mesh object from (mesh, matrix) bits, its origin at `at`."""
    import bmesh
    bm = bmesh.new()
    for me, mx in bits:
        n = len(bm.faces)
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        bm.faces.ensure_lookup_table()
        vs = {v for f in bm.faces[n:] for v in f.verts}
        bmesh.ops.transform(bm, matrix=mx, verts=list(vs))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    for m in bits[0][0].materials:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    ob.location = at
    bpy.context.scene.collection.objects.link(ob)
    return ob


def lay_out(obs):
    """From the single parts to the vehicle: both tracks in the body, an axle per wheel pair."""
    turn = Matrix.Rotation(math.pi, 4, 'Z')
    link = obs["TrackLink"].data
    bits = [(link, m) for m in belt(link)]
    bits += [(link, Matrix.Translation((-2 * P.TRACK_X, 0, 0)) @ m) for _, m in bits[:P.LINKS]]
    body = obs["Body"]
    mats = [m.name for m in body.data.materials]
    for m in link.materials:
        if m.name not in mats:
            body.data.materials.append(m)
            mats.append(m.name)
    if len(link.materials) and mats.index(link.materials[0].name) != 0:
        k = mats.index(link.materials[0].name)
        for f in link.polygons:
            f.material_index = k
    whole = join("Body_", [(body.data, Matrix.Identity(4))] + bits)
    names = {"Road": [(y, P.WHEEL_Z) for y in P.WHEEL_Y], "Idler": [P.IDLER[:2]], "Sprocket": [P.SPROCKET[:2]]}
    n = 0
    for src, spots in names.items():
        me = obs[src].data
        axle = join(src + "_axle", [(me, Matrix.Identity(4)), (me, turn)])
        for y, z in spots:
            o = bpy.data.objects.new("Wheel_%d" % n, axle.data)
            o.location = (0, y * P.LONG, z)
            bpy.context.scene.collection.objects.link(o)
            n += 1
        bpy.data.objects.remove(axle)
    for k in ("Body", "Road", "Idler", "Sprocket", "TrackLink"):
        bpy.data.objects.remove(obs[k])
    whole.name = "Body"
    tip = bpy.data.objects.new("Muzzle", None)
    tip.parent = obs["Gun"]
    tip.location = Matrix.Diagonal((1, P.LONG, 1)) @ (P.MUZZLE - P.TRUNNION)
    bpy.context.scene.collection.objects.link(tip)


def triangles():
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == 'MESH')


VIEWS = dict(side_r=((14, 0, 2.2), (0, 0, 1.75), 31), side_l=((-14, 0, 2.2), (0, 0, 1.75), 31), front=((0, 14, 2.4), (0, 0, 1.75), 26),
             front_r=((4.2, 6.6, 3.4), (0, .3, 1.35), 42), front_l=((-4.6, 6.2, 2.6), (0, .2, 1.35), 42), rear_l=((-4.6, -6.6, 3.6), (0, -.2, 1.4), 42),
             rear_r=((4.8, -6.0, 3.2), (0, -.2, 1.4), 42), top=((.01, -.5, 14), (0, 0, 0), 32), low=((.6, 5.4, .75), (1.1, 2.3, .8), 34), cheek=((-3.4, -3.0, 2.3), (-1.2, -1.2, 2.1), 34), wheel=((3.4, 2.6, .7), (1.3, 2.2, .55), 36), guns=((1.6, 4.3, 3.2), (0, .9, 2.1), 40), roof=((-2.6, -3.6, 4.6), (0, -.5, 2.4), 42))


def preview(out, views=None):
    assembled = assemble()
    lay_out(assembled)
    print("triangles", triangles())
    shoot(out, views, True)


def shoot(out, views=None, grey=False, size=(960, 600), samples=20):
    sc = bpy.context.scene
    os.makedirs(out, exist_ok=True)
    if grey:
        tint = dict(Paint=(.50, .39, .24), Rubber=(.03, .03, .03), Steel=(.12, .09, .07), Glass=(.03, .06, .09), Dark=(.03, .03, .03), Gun=(.03, .03, .035), Wood=(.2, .12, .06), Dish=(.4, .33, .22))
        for m in bpy.data.materials:
            m.use_nodes = True
            t = m.node_tree
            t.nodes.clear()
            geo, mix, red = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeMixShader"), t.nodes.new("ShaderNodeEmission")
            red.inputs[0].default_value = (1, 0, 0, 1)
            pr, o = t.nodes.new("ShaderNodeBsdfPrincipled"), t.nodes.new("ShaderNodeOutputMaterial")
            pr.inputs["Base Color"].default_value = (*tint.get(m.name, (.5, .5, .5)), 1)
            pr.inputs["Roughness"].default_value = .6
            for a, b in ((geo.outputs["Backfacing"], mix.inputs[0]), (pr.outputs[0], mix.inputs[1]), (red.outputs[0], mix.inputs[2]), (mix.outputs[0], o.inputs[0])):
                t.links.new(a, b)
    sc.render.engine = 'CYCLES'
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = samples, True, 3
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.view_settings.view_transform = 'Standard'
    w = sc.world = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.62, .72, .85, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .7
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy, sun.data.angle = 3.2, .02
    sun.rotation_euler = (.7, .35, .6)
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=80)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    for v in views or VIEWS:
        at, to, fov = VIEWS[v]
        cam.location = at
        cam.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
        cam.data.angle = math.radians(fov)
        sc.render.filepath = os.path.join(out, v + ".png")
        bpy.ops.render.render(write_still=True)


def bake(cache):
    os.makedirs(cache, exist_ok=True)
    im = Image.new("L", (256, 100), 0)
    ImageDraw.Draw(im).text((128, 50), "415", font=ImageFont.truetype(paint.FONT, 84), fill=255, anchor="mm")
    im.save(os.path.join(cache, "d_number.png"))
    obs = assemble()
    paint.unwrap(G, obs)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(cache, "zsu234.blend"))
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.render.bake.margin = 6
    sc.world = bpy.data.worlds.new("w")
    image = bpy.data.images.new("target", SIZE, SIZE, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    sets = {m.name: paint.shade(m, G, cache, image) for m in list(bpy.data.materials) if m.name in paint.LOOK}
    for o in obs.values():
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs["Body"]
    out = {}
    for key, samples in (("colour", 10), ("orm", 4)):
        for s in sets.values():
            s["n"].link(s[key], s["emit"].inputs[0])
            s["n"].link(s["emit"].outputs[0], s["out"].inputs[0])
        sc.cycles.samples = samples
        bpy.ops.object.bake(type='EMIT')
        out[key] = paint.pixels(image).copy()
    paint.save(paint.srgb(out["colour"] * SUNLIT), os.path.join(cache, "zsu234_colour.jpg"))
    h = SIZE // 4
    paint.save(out["orm"].reshape(h, 4, h, 4, 3).mean((1, 3)), os.path.join(cache, "zsu234_orm.jpg"), 88)


def export(cache, out, renders=None):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(cache, "zsu234.blend"))
    obs = {n: bpy.data.objects[n] for n in NAMES}
    m = bpy.data.materials.new("ZSU234")
    m.use_nodes = True
    m.use_backface_culling = True
    t = m.node_tree
    p = t.nodes["Principled BSDF"]
    for kind in ("colour", "orm"):
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(cache, "zsu234_%s.jpg" % kind))
        n.image.name = kind
        if kind == "colour":
            t.links.new(n.outputs[0], p.inputs["Base Color"])
        else:
            n.image.colorspace_settings.name = "Non-Color"
            sep = t.nodes.new("ShaderNodeSeparateColor")
            t.links.new(n.outputs[0], sep.inputs[0])
            t.links.new(sep.outputs[1], p.inputs["Roughness"])
            t.links.new(sep.outputs[2], p.inputs["Metallic"])
    for o in obs.values():
        me = o.data
        me.polygons.foreach_set("material_index", [0] * len(me.polygons))
        me.materials.clear()
        me.materials.append(m)
    lay_out(obs)
    path = os.path.join(out, "zsu234.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_tangents=False, export_animations=False, export_image_format='AUTO', export_extras=False)
    print("zsu234.glb: %d triangles, %.1f MB" % (triangles(), os.path.getsize(path) / 1e6))
    if renders:
        shoot(renders, None, False, (1280, 800), 24)


if __name__ == "__main__":
    a = sys.argv[1:]
    if a[0] == "preview":
        preview(a[1], a[2:] or None)
    elif a[0] == "bake":
        bake(a[1])
    else:
        export(*a[1:])

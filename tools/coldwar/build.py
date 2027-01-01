"""Build a Cold War vehicle for the game: models/vehicles/<kind>.glb.

    python build.py preview <kind> <out dir> [views]      plain renders, back faces in red
    python build.py bake <kind> <cache dir>               unwrap and paint the textures (~1-2 min)
    python build.py export <kind> <cache dir> <models/vehicles dir> [render dir]

<kind> is a module in this folder (t80bv, bmp2, ...). Headless Blender (pip install bpy) and Pillow;
the painting is the M1A1's (tools/abrams), in European colours. Run `godot --headless --import`
afterwards. Phone budget: one material on one atlas, both wheels of an axle in one mesh; both tracks
are the mesh "Track", whose second UV holds each corner's way to the next shoe (scripts/ai/track.gdshader).
"""
import importlib
import math
import os
import sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kit
import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFont
import build_m1a1 as paint

G = "hull"
SUNLIT = np.array([.70, .70, .68], np.float32)       # the game's sun bleaches
MUD = (.105, .085, .055)


def setup(kind):
    m = importlib.import_module(kind)
    paint.SIZE = {G: m.SIZE}
    paint.LOOK.update(Rubber=("dusty", (.028, .028, .027), .92, 0), Steel=("dusty", (.095, .085, .072), .6, .5), Wood=("dusty", (.16, .105, .055), .9, 0), Brass=("clean", (.30, .19, .07), .35, .8),
                      Dark=("clean", (.012, .012, .012), .8, 0), Glass=("clean", (.012, .022, .030), .08, 0))
    paint.LOOK.update(m.LOOK)
    paint.LOOK["Inside"] = ("inside", *m.LOOK["Paint"][1:])
    paint.DECALS = {G: m.DECALS}
    paint.EARTH.update(dust=MUD, edge=tuple(min(1, v * 1.7 + .02) for v in m.LOOK["Paint"][1]), dusty=(.10, .085, .060), heavy=.55, sign=getattr(m, "SIGN", (.70, .70, .66)), camo=getattr(m, "CAMO", ()), soot=None)
    return m


def assemble(m):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    obs = {}
    for part, parent in m.parts():
        obs[part.name] = part.build(obs.get(parent))
    return obs


def join(name, bits, at=(0, 0, 0)):
    """One mesh object from (mesh, matrix) bits, its origin at `at`."""
    bm = bmesh.new()
    for me, mx in bits:
        n = len(bm.verts)
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        bmesh.ops.transform(bm, matrix=mx, verts=bm.verts[n:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    for m in bits[0][0].materials:
        me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    ob.location = at
    bpy.context.scene.collection.objects.link(ob)
    return ob


def tracks(link, t):
    """Both tracks as one mesh. The second UV of a corner is where the same corner of the next shoe
    is, (forward, up) in metres: sliding every shoe part of that way moves the track."""
    fr = kit.Belt(t["circles"], t["half"], t.get("sag", .012)).frames(t["x"], t["links"], t["pitch"])
    print("belt: %d shoes of %.1f mm (real %.0f)" % (len(fr), 1000 * kit.Belt(t["circles"], t["half"], t.get("sag", .012)).length / len(fr), t["pitch"] * 1000))
    other = Matrix.Translation((-2 * t["x"], 0, 0))
    bits, way = [], []
    co = [v.co.copy() for v in link.vertices]
    for side in (Matrix.Identity(4), other):
        for k, f in enumerate(fr):
            bits.append((link, side @ f))
            nxt = fr[(k + 1) % len(fr)]
            way += [(nxt @ c) - (f @ c) for c in co]
    ob = join("Track", bits)
    me = ob.data
    uv = me.uv_layers.new(name="Way")
    idx = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", idx)
    w = np.array([(q.y, 1.0 - q.z) for q in way], np.float32)      # the exporter turns v into 1 - v
    uv.data.foreach_set("uv", w[idx].ravel())
    return ob


def lay_out(m, obs):
    """From the single parts to the vehicle: both tracks, an axle per wheel pair."""
    turn = Matrix.Rotation(math.pi, 4, 'Z')
    t = m.GEAR.get("track")
    if t:
        tracks(obs["TrackLink"].data, t)
        bpy.data.objects.remove(obs["TrackLink"])
    n = 0
    for src, spots in m.GEAR.get("wheels", {}).items():
        me = obs[src].data
        axle = join(src + "_axle", [(me, Matrix.Identity(4)), (me, turn)])
        for y, z in spots:
            o = bpy.data.objects.new("Wheel_%d" % n, axle.data)
            o.location = (0, y, z)
            bpy.context.scene.collection.objects.link(o)
            n += 1
        bpy.data.objects.remove(axle)
        bpy.data.objects.remove(obs[src])
    for name, at in getattr(m, "SPOTS", {"Muzzle": m.MUZZLE}).items():
        tip = bpy.data.objects.new(name, None)
        g = obs.get("Gun") or obs["Body"]
        if isinstance(at, tuple):        # on another part: (part, place)
            g, at = obs[at[0]], at[1]
        tip.parent = g
        tip.location = at - kit.V(g["at"])
        bpy.context.scene.collection.objects.link(tip)


def triangles():
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.context.scene.objects if o.type == 'MESH')


def views(m):
    k = getattr(m, "VIEW", 1.0)
    h = getattr(m, "VIEW_Z", 1.2)
    v = dict(side_r=((16, 0, 1.6), (0, .8, 1.2), 34), side_l=((-16, 0, 1.6), (0, .8, 1.2), 34), front=((0, 15, 2.0), (0, 0, 1.2), 22), rear=((0, -15, 2.4), (0, 0, 1.2), 22), front_r=((5.0, 7.6, 3.4), (0, .7, 1.1), 44),
             front_l=((-5.0, 7.6, 2.6), (0, .7, 1.1), 44), rear_l=((-5.0, -7.0, 3.8), (0, -.3, 1.1), 44), rear_r=((5.2, -7.0, 2.4), (0, -.3, 1.1), 44), top=((.01, .5, 16), (0, .5, 0), 36),
             low=((2.6, 5.6, .9), (.9, 2.0, .9), 44), near=((2.4, 4.6, 2.9), (0, 1.0, 1.5), 48))
    v = {n: (tuple(c * k for c in a), (b[0] * k, b[1] * k, b[2] * k / 1.2 * h), f) for n, (a, b, f) in v.items()}
    v.update(getattr(m, "VIEWS", {}))
    return v


TINT = dict(Rubber=(.03, .03, .03), Steel=(.12, .10, .08), Glass=(.03, .06, .09), Dark=(.01, .01, .01), Gun=(.04, .04, .045), Wood=(.2, .12, .06), Brass=(.45, .30, .10), Canvas=(.13, .13, .08), Lamp=(.3, .3, .28), Inside=(.42, .47, .30))


def shoot(m, out, names=None, grey=False, size=(880, 544), samples=10):
    sc = bpy.context.scene
    hide = "Shut" if os.environ.get("OPEN") else "Open"            # OPEN=1: with the hatches open
    if hide in bpy.data.objects:
        bpy.data.objects[hide].hide_render = True
    os.makedirs(out, exist_ok=True)
    if grey:
        for mt in bpy.data.materials:
            mt.use_nodes = True
            t = mt.node_tree
            t.nodes.clear()
            geo, mix, red = t.nodes.new("ShaderNodeNewGeometry"), t.nodes.new("ShaderNodeMixShader"), t.nodes.new("ShaderNodeEmission")
            red.inputs[0].default_value = (1, 0, 0, 1)
            pr, o = t.nodes.new("ShaderNodeBsdfPrincipled"), t.nodes.new("ShaderNodeOutputMaterial")
            pr.inputs["Base Color"].default_value = (*TINT.get(mt.name, tuple(min(1, 2.2 * v) for v in m.LOOK["Paint"][1])), 1)
            pr.inputs["Roughness"].default_value = .6
            for a, b in ((geo.outputs["Backfacing"], mix.inputs[0]), (pr.outputs[0], mix.inputs[1]), (red.outputs[0], mix.inputs[2]), (mix.outputs[0], o.inputs[0])):
                t.links.new(a, b)
    sc.render.engine = 'CYCLES'
    sc.cycles.samples, sc.cycles.use_denoising, sc.cycles.max_bounces = samples, True, 3
    sc.render.use_persistent_data = True
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.view_settings.view_transform = 'Standard'
    w = sc.world = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.62, .72, .85, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = .8
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy, sun.data.angle = 3.4, .02
    sun.rotation_euler = (.7, .35, .6)
    sc.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=80)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    vs = views(m)
    for v in names or vs:
        at, to, fov = vs[v]
        cam.location = at
        cam.rotation_euler = (Vector(to) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
        cam.data.angle = math.radians(fov)
        sc.render.filepath = os.path.join(out, "%s_%s.png" % (m.NAME, v))
        bpy.ops.render.render(write_still=True)


def grow(pic, full, steps):
    """The islands' colours spread `steps` pixels over the empty ground around them."""
    for _ in range(steps):
        total, count = np.zeros_like(pic), np.zeros(full.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            near = np.roll(full, (dy, dx), (0, 1))
            total += np.roll(pic, (dy, dx), (0, 1)) * near[..., None]
            count += near
        new = ~full & (count > 0)
        pic[new] = total[new] / count[new][:, None]
        full = full | new
    return pic


def bake(m, cache):
    os.makedirs(cache, exist_ok=True)
    for name, text in getattr(m, "TEXTS", {m.NAME + "_number.png": getattr(m, "NUMBER", "")}).items():
        im = Image.new("L", (64 * max(1, len(text)) + 20, 100), 0)
        ImageDraw.Draw(im).text((im.width / 2, 50), text, font=ImageFont.truetype(paint.FONT, 88), fill=255, anchor="mm")
        im.save(os.path.join(cache, name))
    for name, draw in getattr(m, "SIGNS", {}).items():
        im = Image.new("L", (256, 256), 0)
        draw(ImageDraw.Draw(im))
        im.save(os.path.join(cache, name))
    obs = assemble(m)
    paint.GROUPS = {G: list(obs)}
    paint.unwrap(G, obs)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(cache, m.NAME + ".blend"))
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.render.bake.margin = 6 if m.SIZE > 1024 else 4
    sc.world = bpy.data.worlds.new("w")
    image = bpy.data.images.new("target", m.SIZE, m.SIZE, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    sets = {mt.name: paint.shade(mt, G, cache, image) for mt in list(bpy.data.materials) if mt.name in paint.LOOK}
    # "Open" and "Shut" lie in the same place: each is painted without the other's shade on it
    rounds = [[n for n in obs if n != "Open"], ["Open"]] if "Open" in obs else [list(obs)]
    out = {}

    def one(k):
        for n, o in obs.items():
            o.select_set(n in rounds[k])
            o.hide_render = n == ("Shut" if k else "Open")
        bpy.context.view_layer.objects.active = obs[rounds[k][0]]
        bpy.ops.object.bake(type='EMIT', use_clear=True)
        return paint.pixels(image).copy()
    # Blender's own margin runs over the islands of the other objects next to it, so it bakes without one:
    # first where each round paints, then the pictures, their margin grown here
    wide, sc.render.bake.margin = sc.render.bake.margin, 0
    sc.cycles.samples = 1
    for s in sets.values():
        s["emit"].inputs[0].default_value = (1, 1, 1, 1)
        s["n"].link(s["emit"].outputs[0], s["out"].inputs[0])
    own = [one(k)[..., 0] > .5 for k in range(len(rounds))]
    for key, samples in (("colour", 8), ("orm", 3)):
        for s in sets.values():
            s["n"].link(s[key], s["emit"].inputs[0])
            s["n"].link(s["emit"].outputs[0], s["out"].inputs[0])
        sc.cycles.samples = samples
        pic = np.zeros((m.SIZE, m.SIZE, 3), np.float32)
        for k, mine in enumerate(own):
            pic[mine] = one(k)[mine]
        out[key] = grow(pic, np.logical_or.reduce(own), wide)
    paint.save(paint.srgb(out["colour"] * SUNLIT), os.path.join(cache, m.NAME + "_colour.jpg"), 90)
    h = m.SIZE // 4
    paint.save(out["orm"].reshape(h, 4, h, 4, 3).mean((1, 3)), os.path.join(cache, m.NAME + "_orm.jpg"), 86)


def export(m, cache, out, renders=None):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(cache, m.NAME + ".blend"))
    obs = {p.name: bpy.data.objects[p.name] for p, _ in m.parts()}
    mt = bpy.data.materials.new(m.NAME)
    mt.use_nodes = True
    mt.use_backface_culling = True
    t = mt.node_tree
    p = t.nodes["Principled BSDF"]
    for kind in ("colour", "orm"):
        n = t.nodes.new("ShaderNodeTexImage")
        n.image = bpy.data.images.load(os.path.join(cache, "%s_%s.jpg" % (m.NAME, kind)))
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
        me.materials.append(mt)
    lay_out(m, obs)
    path = os.path.join(out, m.NAME + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True, export_tangents=False, export_animations=False, export_image_format='AUTO', export_extras=False)
    print("%s: %d triangles, %.1f MB" % (path, triangles(), os.path.getsize(path) / 1e6))
    if renders:
        shoot(m, renders, ["front_r", "rear_l", "side_r"], False, (1280, 800), 20)


if __name__ == "__main__":
    a = sys.argv[1:]
    mod = setup(a[1])
    if a[0] == "preview":
        lay_out(mod, assemble(mod))
        print("triangles", triangles(), {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH'})
        shoot(mod, a[2], a[3:] or None, True)
    elif a[0] == "bake":
        bake(mod, a[2])
    else:
        export(mod, *a[2:])

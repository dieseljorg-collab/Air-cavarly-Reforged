"""Shared helpers for building the game's helicopters from imported (Sketchfab) glTF models.

The route: import the glTF, bake it into the game frame (nose +Y, Z up, +X starboard, ground z 0,
main rotor hub on the Z axis), cut out the parts that move (rotors, doors, guns ...) and hang each
under its own animated node, strip the import's crude cockpit and build our own (heli_pit.py),
then key the clips the game plays (Rotor_Spin, TailRotor_Spin, door clips, Cyclic_*, Collective,
Pedals) as NLA tracks and export the glb. Godot sees (x, z, -y).

Run with the cloud `bpy` module (`pip install bpy` in a venv):
    python -I tools/heli/build.py mi35 <scene.gltf> --export models/mi35.glb --preview /tmp/prev
"""
import math
import os

import bpy
import bmesh  # noqa: E402 (needs bpy first)
from mathutils import Matrix, Vector


# --- scene ---------------------------------------------------------------------------------------

BEVEL_SEGS = 2          # the Mil builds set 1: a plain chamfer, a third of the triangles


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)



def load_src(path, matrix):
    """Import the Sketchfab glTF and bake `matrix` (import frame -> game frame) plus the import's own
    node transforms into every mesh. Returns the mesh objects (parentless, identity transforms)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    meshes = []
    for o in new:
        if o.type == 'MESH':
            me = o.data.copy()
            m = matrix @ o.matrix_world
            me.transform(m)
            if m.determinant() < 0:      # a mirrored import: turn the faces back out
                me.flip_normals()
            n = bpy.data.objects.new("SRC_" + o.name, me)
            bpy.context.scene.collection.objects.link(n)
            meshes.append(n)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    return meshes


def fit_matrix(rot_z_deg=0.0, scale=1.0, src_point=(0, 0, 0), game_point=(0, 0, 0), extra=None):
    """Matrix that turns the import about Z, scales it and puts `src_point` (import frame) on
    `game_point` (game frame). `extra` (a Matrix) is applied first (e.g. a Y-up fix)."""
    r = Matrix.Rotation(math.radians(rot_z_deg), 4, 'Z') @ Matrix.Scale(scale, 4)
    if extra is not None:
        r = r @ extra
    p = r @ Vector(src_point)
    return Matrix.Translation(Vector(game_point) - p) @ r


# --- loose parts ---------------------------------------------------------------------------------

class Part:
    __slots__ = ("ob", "idx", "verts", "mn", "mx", "mats", "faces")

    def size(self):
        return Vector(self.mx) - Vector(self.mn)

    def centre(self):
        return (Vector(self.mn) + Vector(self.mx)) * 0.5


def parts_of(ob):
    """Loose parts (vertex islands) of a mesh object: list of Part with bbox and material names."""
    me = ob.data
    nv = len(me.vertices)
    parent = list(range(nv))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            parent[a] = b
    roots = {}
    comp = [0] * nv
    for i in range(nv):
        r = find(i)
        if r not in roots:
            roots[r] = len(roots)
        comp[i] = roots[r]
    out = []
    for k in range(len(roots)):
        p = Part()
        p.ob, p.idx, p.verts, p.mats, p.faces = ob, k, 0, set(), 0
        p.mn = [1e9] * 3
        p.mx = [-1e9] * 3
        out.append(p)
    co = [v.co for v in me.vertices]
    for i in range(nv):
        p = out[comp[i]]
        p.verts += 1
        c = co[i]
        for j in range(3):
            if c[j] < p.mn[j]:
                p.mn[j] = c[j]
            if c[j] > p.mx[j]:
                p.mx[j] = c[j]
    names = [m.name if m else "" for m in me.materials]
    for f in me.polygons:
        p = out[comp[f.vertices[0]]]
        p.faces += 1
        if f.material_index < len(names):
            p.mats.add(names[f.material_index])
    return out, comp


def split(objs, classify, names, keep_rest="body"):
    """Cut the meshes into groups. classify(part) -> group name or None (= keep_rest). Returns
    {group: joined object named names.get(group, group)}. Materials are kept."""
    pieces = {}
    for ob in objs:
        parts, comp = parts_of(ob)
        label = [classify(p) or keep_rest for p in parts]
        for g in set(label):
            me = ob.data.copy()
            bm = bmesh.new()
            bm.from_mesh(me)
            bm.verts.ensure_lookup_table()
            drop = [v for v in bm.verts if label[comp[v.index]] != g]
            bmesh.ops.delete(bm, geom=drop, context='VERTS')
            bm.to_mesh(me)
            bm.free()
            o = bpy.data.objects.new("%s_%s" % (ob.name, g), me)
            bpy.context.scene.collection.objects.link(o)
            pieces.setdefault(g, []).append(o)
    for ob in objs:
        bpy.data.objects.remove(ob, do_unlink=True)
    return {g: join(names.get(g, g), obs) for g, obs in pieces.items()}


def split_faces(ob, test, name):
    """Move the faces whose centre passes test(centre: Vector, face) out of `ob` into a new object
    `name` (same materials). Returns the new object or None."""
    me = ob.data
    sel = [f.index for f in me.polygons if test(f.center, f)]
    if not sel:
        return None
    new = ob.copy()
    new.data = me.copy()
    new.name = name
    bpy.context.scene.collection.objects.link(new)
    keep = set(sel)
    for o, inside in ((ob, False), (new, True)):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.faces.ensure_lookup_table()
        drop = [f for f in bm.faces if (f.index in keep) != inside]
        bmesh.ops.delete(bm, geom=drop, context='FACES')
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
        bm.to_mesh(o.data)
        bm.free()
    return new


def join(name, obs):
    obs = [o for o in obs if o is not None and len(o.data.vertices)]
    if not obs:
        return None
    base = obs[0]
    if len(obs) > 1:
        with bpy.context.temp_override(active_object=base, selected_editable_objects=obs, selected_objects=obs):
            bpy.ops.object.join()
    base.name = name
    base.data.name = name
    return base


def verts_world(ob):
    return [ob.matrix_world @ v.co for v in ob.data.vertices]


def bbox(ob_or_vs):
    vs = verts_world(ob_or_vs) if hasattr(ob_or_vs, "data") else ob_or_vs
    mn = Vector([min(v[i] for v in vs) for i in range(3)])
    mx = Vector([max(v[i] for v in vs) for i in range(3)])
    return mn, mx


# --- hierarchy -----------------------------------------------------------------------------------

def parent_keep(child, parent):
    """Parent without moving the child in the world."""
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_parent_inverse = Matrix.Identity(4)
    child.matrix_world = mw
    bpy.context.view_layer.update()


def put_under(ob, parent, name=None):
    """Hang a mesh (game-frame vertices, identity transform) under an animated node so it moves
    with it: the vertices are moved into the node's rest frame."""
    bpy.context.view_layer.update()
    if name:
        ob.name = name
    inv = parent.matrix_world.inverted()
    ob.data.transform(inv @ ob.matrix_world)
    ob.parent = parent
    ob.matrix_parent_inverse = Matrix.Identity(4)
    ob.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    return ob


def empty(name, loc, parent=None, size=0.3):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = size
    bpy.context.scene.collection.objects.link(e)
    if parent is not None:
        e.parent = parent
        bpy.context.view_layer.update()
        e.matrix_world = Matrix.Translation(Vector(loc))
    else:
        e.location = loc
    bpy.context.view_layer.update()
    return e


def delete(obs, keep_children=True):
    """Delete objects. With keep_children their children are reparented (world kept) to the
    deleted object's parent first."""
    for o in list(obs):
        if o is None or o.name not in bpy.data.objects:
            continue
        if keep_children:
            for c in list(o.children):
                parent_keep(c, o.parent)
        bpy.data.objects.remove(o, do_unlink=True)


def obj(name):
    return bpy.data.objects.get(name)


def solidify(ob, t):
    m = ob.modifiers.new("thick", 'SOLIDIFY')
    m.thickness = t
    m.offset = 0.0
    apply_mods(ob)


def apply_mods(ob):
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob], selected_editable_objects=[ob]):
        for m in list(ob.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)


def move_mesh_to(ob, target_matrix_world):
    """Keep the mesh where it is in the world but give the object a new transform."""
    bpy.context.view_layer.update()
    ob.data.transform(target_matrix_world.inverted() @ ob.matrix_world)
    ob.matrix_world = target_matrix_world


# --- materials / textures ------------------------------------------------------------------------

def shrink_textures(max_px=2048):
    """Halve images bigger than max_px so the APK stays small."""
    for img in bpy.data.images:
        w, h = img.size
        if max(w, h) > max_px:
            f = max_px / max(w, h)
            img.scale(int(w * f), int(h * f))
            img.pack()


def glass_alpha(mat_name, alpha=0.35):
    """Make a material see-through glass (blended)."""
    mat = bpy.data.materials.get(mat_name)
    if mat is None or not mat.use_nodes:
        return
    bsdf = next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if bsdf is None:
        return
    for l in list(bsdf.inputs["Alpha"].links):
        mat.node_tree.links.remove(l)
    bsdf.inputs["Alpha"].default_value = alpha
    for attr, val in (("surface_render_method", 'BLENDED'), ("blend_method", 'BLEND')):
        if hasattr(mat, attr):
            try:
                setattr(mat, attr, val)
            except Exception:
                pass


# --- export / previews ---------------------------------------------------------------------------

def export(path, root):
    """Export `root` and everything under it, the clips as NLA tracks (one glTF animation each)."""
    bpy.ops.object.select_all(action='DESELECT')
    keep = [root] + list(root.children_recursive)
    for o in keep:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = root
    # the jets' corners carry their shade (tools/jets/polish.py)
    more = dict(export_vertex_color='ACTIVE') if any(o.type == 'MESH' and "Shade" in o.data.color_attributes for o in keep) else {}
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_extras=True,
                              export_animations=True, export_animation_mode='NLA_TRACKS', export_apply=True,
                              export_yup=True, export_image_format='AUTO', **more)


def preview(out_dir, views, centre=(0, 0, 2), dist=24.0, res=(1100, 620), hide=()):
    """Workbench renders (textures, needs libegl1): views is a list of names from VIEWS or
    (name, direction Vector, lens, target) tuples."""
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading
    sh.light = 'STUDIO'
    sh.color_type = 'TEXTURE'
    sh.show_shadows = False
    sh.show_cavity = True
    sc.display.shading.background_type = 'WORLD'
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (0.55, 0.6, 0.66)
    sc.render.resolution_x, sc.render.resolution_y = res
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    sc.camera = cam
    hidden = []
    for n in hide:
        o = bpy.data.objects.get(n)
        if o:
            o.hide_render = True
            hidden.append(o)
    c = Vector(centre)
    for v in views:
        if isinstance(v, str):
            name, d, lens, tgt = (v,) + VIEWS[v]
        else:
            name, d, lens, tgt = v
        t = Vector(tgt) if tgt is not None else c
        d = Vector(d).normalized()
        cam.data.lens = lens
        cam.data.clip_start = 0.02
        cam.data.clip_end = 500
        if name.startswith("eye"):       # camera AT the target, looking along d
            cam.location = t
            cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        else:
            cam.location = t + d * dist * 50.0 / lens
            cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
    for o in hidden:
        o.hide_render = False


VIEWS = {
    "front34": ((0.75, 1.0, 0.35), 40, None),
    "rear34": ((-0.8, -1.0, 0.45), 40, None),
    "side": ((-1.0, 0.0, 0.0), 40, None),
    "front": ((0.0, 1.0, 0.05), 40, None),
    "top": ((0.0, 0.001, 1.0), 40, None),
    "below": ((0.3, 0.4, -1.0), 40, None),
}


# --- rotors --------------------------------------------------------------------------------------

def split_rotor(ob, hub, axis, n_blades, blade_names, hub_name, hub_r):
    """Cut a rotor mesh (game frame) into its hub (loose parts within hub_r of the axis) and one
    object per blade (the other parts, sorted into n_blades equal sectors round the axis).
    `axis` is the spin axis (Vector). Returns (hub object or None, [blade objects])."""
    axis = Vector(axis).normalized()
    hub = Vector(hub)
    ref = Vector((1, 0, 0)) if abs(axis.x) < 0.9 else Vector((0, 1, 0))
    u = (ref - axis * ref.dot(axis)).normalized()
    v = axis.cross(u)
    parts, comp = parts_of(ob)

    def polar(p):
        c = p.centre() - hub
        c = c - axis * c.dot(axis)
        return c.length, math.atan2(c.dot(v), c.dot(u))
    far = [(p.verts * polar(p)[0], polar(p)[1]) for p in parts if polar(p)[0] > hub_r]
    a0 = max(far)[1] if far else 0.0
    label = []
    for p in parts:
        r, a = polar(p)
        if r <= hub_r:
            label.append("hub")
            continue
        k = round(((a - a0) % (2 * math.pi)) / (2 * math.pi / n_blades)) % n_blades
        label.append("b%d" % k)
    out = {}
    for g in set(label):
        me = ob.data.copy()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[x for x in bm.verts if label[comp[x.index]] != g], context='VERTS')
        bm.to_mesh(me)
        bm.free()
        name = hub_name if g == "hub" else blade_names[int(g[1:])]
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        o.name = name
        out[g] = o
    bpy.data.objects.remove(ob, do_unlink=True)
    return out.get("hub"), [out["b%d" % k] for k in range(n_blades) if "b%d" % k in out]


def rotate_mesh(ob, pivot, axis, deg):
    """Turn a mesh's vertices about a world axis through pivot."""
    bpy.context.view_layer.update()
    m = (Matrix.Translation(Vector(pivot)) @ Matrix.Rotation(math.radians(deg), 4, Vector(axis))
         @ Matrix.Translation(-Vector(pivot)))
    ob.data.transform(ob.matrix_world.inverted() @ m @ ob.matrix_world)


def hub_centre(ob, near=None, r=None):
    """Bounding-box centre of the vertices (optionally only those within r of `near` in XY)."""
    vs = verts_world(ob)
    if near is not None:
        vs = [p for p in vs if math.hypot(p.x - near[0], p.y - near[1]) < r]
    mn, mx = bbox(vs)
    return (mn + mx) * 0.5


def strip_inside(ob, inside_box, dirs=((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)), eps=0.02, max_d=4.0):
    """Delete the faces of `ob` (game frame mesh, identity transform) whose centre lies in
    inside_box ((min), (max)) and that are closed in: a ray from the face in every one of `dirs`
    hits the mesh again. That takes out an import's own cockpit (panels, seats, floor) while the
    skin and glass, which see out on one side at least, stay. Returns the number of faces cut."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    tree = BVHTree.FromBMesh(bm)
    lo, hi = Vector(inside_box[0]), Vector(inside_box[1])
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        if not all(lo[i] <= c[i] <= hi[i] for i in range(3)):
            continue
        closed = True
        for d in dirs:
            d = Vector(d)
            hit = tree.ray_cast(c + d * eps, d, max_d)
            if hit[0] is None:
                closed = False
                break
        if closed:
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context='FACES')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()
    return len(drop)


def _base_image(mat):
    if mat is None or not mat.use_nodes:
        return None
    for n in mat.node_tree.nodes:
        if n.type == 'BSDF_PRINCIPLED':
            for l in n.inputs["Base Color"].links:
                if l.from_node.type == 'TEX_IMAGE':
                    return l.from_node.image
    return None


def glass_material(name="SKF_Glass", color=(0.10, 0.13, 0.15), alpha=0.28):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.08
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Alpha"].default_value = alpha
    for attr, val in (("surface_render_method", 'BLENDED'), ("blend_method", 'BLEND')):
        if hasattr(mat, attr):
            try:
                setattr(mat, attr, val)
            except Exception:
                pass
    return mat


def glass_from_dark(ob, boxes, lum_max=0.16, mat=None):
    """Windows painted into an opaque texture: the faces with their centre inside one of `boxes`
    whose texture is dark there (mean luminance at the face's UV centre below lum_max) get a
    see-through glass material, so the crew can see out. Returns the count."""
    import numpy as np
    mat = mat or glass_material()
    me = ob.data
    if mat.name not in [m.name for m in me.materials if m]:
        me.materials.append(mat)
    gi = [m.name if m else "" for m in me.materials].index(mat.name)
    uv = me.uv_layers.active
    cache = {}

    def pixels(img):
        if img.name not in cache:
            w, h = img.size
            cache[img.name] = (np.array(img.pixels[:], dtype=np.float32).reshape(h, w, img.channels), w, h)
        return cache[img.name]
    n = 0
    for f in me.polygons:
        c = f.center
        if not any(all(b[0][i] <= c[i] <= b[1][i] for i in range(3)) for b in boxes):
            continue
        if f.material_index >= len(me.materials):
            continue
        img = _base_image(me.materials[f.material_index])
        if img is None or uv is None or img.size[0] == 0:
            continue
        px, w, h = pixels(img)
        lums = []
        for li in f.loop_indices:
            u, v = uv.data[li].uv
            x = int((u % 1.0) * (w - 1))
            y = int((v % 1.0) * (h - 1))
            lums.append(float(px[y, x, :3].mean()))
        u = sum(uv.data[li].uv[0] for li in f.loop_indices) / len(f.loop_indices)
        v = sum(uv.data[li].uv[1] for li in f.loop_indices) / len(f.loop_indices)
        lums.append(float(px[int((v % 1.0) * (h - 1)), int((u % 1.0) * (w - 1)), :3].mean()))
        if max(lums) < lum_max:
            f.material_index = gi
            n += 1
    return n





def decimate(ob, ratio):
    m = ob.modifiers.new("dec", 'DECIMATE')
    m.ratio = ratio
    apply_mods(ob)


def mesh_from_parts(ob, test, name):
    """Move the loose parts of `ob` for which test(part) is true into a new object `name`."""
    parts, comp = parts_of(ob)
    take = [test(p) for p in parts]
    if not any(take):
        return None
    return split_faces(ob, lambda c, f: take[comp[f.vertices[0]]], name)


def swap_material(old_name, new_mat):
    """Use new_mat wherever the material old_name is used (e.g. an import's mirror-like glass that
    looks opaque from the cockpit in Godot)."""
    old = bpy.data.materials.get(old_name)
    if old is None:
        return 0
    n = 0
    for me in bpy.data.meshes:
        for i, m in enumerate(me.materials):
            if m == old:
                me.materials[i] = new_mat
                n += 1
    return n


def name_glass(*mat_names):
    """Rename an import's glass materials so their names say glass: the game's damage marks crack
    glass (and holes the rest) by material name (scripts/damage/damage_marks.gd)."""
    for n in mat_names:
        m = bpy.data.materials.get(n)
        if m is not None and "glass" not in m.name.lower():
            m.name = "Glass_" + n


# --- primitives (game frame) ---------------------------------------------------------------------

def mesh_object(name, verts, faces, mat=None, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat is not None:
        me.materials.append(mat)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return ob


def fix_normals(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def round_path(path, times=2):
    """A broken line with its corners cut off again and again; the ends stay."""
    for _ in range(times):
        path = [path[0]] + [tuple(a + (b - a) * t for a, b in zip(p, q)) for p, q in zip(path, path[1:]) for t in (.25, .75)] + [path[-1]]
    return path


def drape(name, f, D, path, rows, sink, mat, cols=25):
    """The top of a glare shield from the hood to the windscreen's foot: `rows` (x, y, half width) of drawing points, falling
    off to the sides with the hood's own outline `path` (u, v) in the panel's frame `f`."""
    us, hs = [p[0] for p in path], [f.p(u, v).z for u, v in path]
    top = max(hs)

    def drop(s):
        for a, b, ha, hb in zip(us, us[1:], hs, hs[1:]):
            if a <= s <= b:
                return ha + (hb - ha) * (s - a) / max(b - a, 1e-6) - top
        return hs[0] - top
    vs = [D(x, y, w * (2 * k / (cols - 1) - 1)) for x, y, w in rows for k in range(cols)]
    for v in vs:
        v.z += min(drop(v.x) - sink, 0)
    fs = [(r * cols + k, r * cols + k + 1, (r + 1) * cols + k + 1, (r + 1) * cols + k) for r in range(len(rows) - 1) for k in range(cols - 1)]
    ob = mesh_object(name, vs, fs, mat, True)
    if ob.data.polygons[len(fs) // 2].normal.z < 0:
        ob.data.flip_normals()
    return ob


def tube(name, pts, radius, segs=8, mat=None, cap=True, radii=None):
    """A round tube through model-space points."""
    pts = [Vector(p) for p in pts]
    verts, faces = [], []
    n = len(pts)
    prev_x = None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_x is None:
            up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
            xa = t.cross(up).normalized()
        else:
            xa = (prev_x - t * prev_x.dot(t)).normalized()
        ya = t.cross(xa).normalized()
        prev_x = xa
        r = radii[i] if radii else radius
        for k in range(segs):
            a = 2 * math.pi * k / segs
            verts.append(p + (xa * math.cos(a) + ya * math.sin(a)) * r)
    for i in range(n - 1):
        for k in range(segs):
            a, b = i * segs + k, i * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    if cap:
        faces.append(tuple(range(segs))[::-1])
        faces.append(tuple(range((n - 1) * segs, n * segs)))
    ob = mesh_object(name, verts, faces, mat)
    fix_normals(ob)
    return ob


def box(name, center, size, mat=None, rot=None, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if mat:
        me.materials.append(mat)
    ob.location = center
    if rot is not None:
        ob.rotation_euler = rot
    if bevel > 0:
        b = ob.modifiers.new("bev", 'BEVEL')
        b.width = bevel
        b.segments = BEVEL_SEGS
        apply_mods(ob)
    return ob


def cylinder(name, p0, p1, r0, r1=None, segs=16, mat=None, cap=True):
    return tube(name, [p0, p1], r0, segs, mat, cap, radii=[r0, r0 if r1 is None else r1])


def uv_sphere(name, center, radius, segs=16, rings=8, mat=None, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = center
    if mat:
        me.materials.append(mat)
    return ob


def prism(name, outline, p_from, p_to, mat=None):
    """Extrude a closed outline (list of model-space points on the start plane) by p_to - p_from."""
    off = Vector(p_to) - Vector(p_from)
    n = len(outline)
    verts = [Vector(p) for p in outline] + [Vector(p) + off for p in outline]
    faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    ob = mesh_object(name, verts, faces, mat, smooth=False)
    fix_normals(ob)
    return ob


def material(name, color, rough=0.6, metal=0.0, alpha=1.0, emission=None, image=None):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            mat.surface_render_method = 'BLENDED'
        except Exception:
            pass
        mat.use_backface_culling = False
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.0
    if image is not None:
        tex = nt.nodes.get("SkinImage") or nt.nodes.new("ShaderNodeTexImage")
        tex.name = "SkinImage"
        tex.image = image
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    mat.diffuse_color = (*color, alpha)
    return mat



# --- clips -------------------------------------------------------------------------------------

def clip(ob, clip, keys, path="rotation_euler", index=None, interp='LINEAR'):
    ad = ob.animation_data or ob.animation_data_create()
    act = bpy.data.actions.new("%s_%s" % (clip, ob.name))
    ad.action = act
    for f, v in keys:
        if index is None:
            setattr(ob, path, v)
            ob.keyframe_insert(path, frame=f)
        else:
            getattr(ob, path)[index] = v
            ob.keyframe_insert(path, index=index, frame=f)
    try:
        curves = act.layers[0].strips[0].channelbags[0].fcurves
    except Exception:
        curves = act.fcurves
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = interp
    tr = ad.nla_tracks.new()
    tr.name = clip
    st = tr.strips.new(clip, 1, act)
    st.name = clip
    ad.action = None
    return tr


def matte(obs, metallic=0.0, roughness=0.75, glow=True):
    """Paint, not chrome: drop the metal/rough maps of imported materials (Sketchfab exports
    often carry a metallic map that turns the hull into a sky mirror in Godot). glow=False also
    drops their emission (some imports feed the paint texture into emission, which washes the
    whole aircraft out in daylight)."""
    done = set()
    for ob in obs:
        if ob.type != 'MESH':
            continue
        for mat in ob.data.materials:
            if mat is None or mat.name in done or not mat.use_nodes:
                continue
            done.add(mat.name)
            for n in mat.node_tree.nodes:
                if n.type != 'BSDF_PRINCIPLED':
                    continue
                for key, val in (("Metallic", metallic), ("Roughness", roughness)):
                    sock = n.inputs[key]
                    for link in list(sock.links):
                        mat.node_tree.links.remove(link)
                    sock.default_value = val
                if not glow:
                    sock = n.inputs["Emission Color"]
                    for link in list(sock.links):
                        mat.node_tree.links.remove(link)
                    sock.default_value = (0.0, 0.0, 0.0, 1.0)
                    n.inputs["Emission Strength"].default_value = 0.0


def bisect(ob, planes):
    """Cut every face of `ob` (identity transform) that crosses each plane ((point), (normal)),
    so a later split_faces by face centre follows the planes cleanly instead of taking or leaving
    whole big triangles (jagged door edges)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for co, no in planes:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=Vector(co), plane_no=Vector(no))
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def rotor_axis(ob, min_span=1.0, up=(0, 0, 1)):
    """Spin axis of a rotor mesh as the model drew it: each blade (a loose part longer than
    `min_span`) gives a line along its length; the hub is the point closest to all the lines and
    the axis is the normal of the plane the blade lines lie in (pointing along `up`). The bbox
    centre of an odd-bladed rotor is not its hub, and a tilted mast is not vertical, so a spin
    about either wobbles. Returns (hub Vector, axis Vector), world frame."""
    import numpy as np
    me = ob.data
    mw = ob.matrix_world
    nv = len(me.vertices)
    par = list(range(nv))

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    for e in me.edges:
        a, b = find(e.vertices[0]), find(e.vertices[1])
        if a != b:
            par[a] = b
    groups = {}
    for i, v in enumerate(me.vertices):
        groups.setdefault(find(i), []).append(tuple(mw @ v.co))
    lines = []
    for vs in groups.values():
        a = np.array(vs)
        if len(a) < 4 or np.ptp(a, 0).max() < min_span:
            continue
        c = a.mean(0)
        d = np.linalg.svd(a - c)[2][0]
        lines.append((c, d))
    if len(lines) < 2:
        raise ValueError("rotor_axis: fewer than two blades in %s" % ob.name)
    A = np.zeros((3, 3))
    b = np.zeros(3)
    for c, d in lines:
        P = np.eye(3) - np.outer(d, d)
        A += P
        b += P @ c
    D = np.array([d for _, d in lines])
    n = np.linalg.svd(D)[2][2]
    if np.dot(n, up) < 0:
        n = -n
    # least squares is singular along the axis (the lines nearly share a plane): pin the hub to
    # the blades' mean height along the axis
    hub = np.linalg.lstsq(A + 1e-6 * np.outer(n, n), b + 1e-6 * n * np.dot(n, np.mean([c for c, _ in lines], 0)), rcond=None)[0]
    return Vector(hub), Vector(n).normalized()


def axis_empty(name, hub, axis, parent=None, size=0.5, fwd=(0, 1, 0)):
    """Empty at `hub` whose local Z is `axis` (keyed spins about index 2 then turn about it)."""
    e = empty(name, hub, parent, size)
    q = Vector(axis).to_track_quat('Z', 'Y')
    e.matrix_world = Matrix.Translation(Vector(hub)) @ q.to_matrix().to_4x4()
    bpy.context.view_layer.update()
    return e


def skin_uv_from(ob, src, probe=None):
    """Give `ob` the texture of the skin of `src` (a mesh object with UVs): every corner takes the
    UV of the closest point of `src` (barycentric in that triangle), or, with `probe`, of the
    point a ray probe(p) -> (origin, direction) hits first (so a panel can take the outside skin
    just ahead of it rather than whatever is nearest, like the inside wall). `ob` takes the
    material found most often. A built panel then carries on the model's paint (camo, panel
    lines) instead of a flat colour."""
    from mathutils.bvhtree import BVHTree
    from mathutils.geometry import barycentric_transform
    me = src.data
    me.calc_loop_triangles()
    mw = src.matrix_world
    vw = [mw @ v.co for v in me.vertices]
    tris = [t for t in me.loop_triangles]
    tree = BVHTree.FromPolygons(vw, [tuple(t.vertices) for t in tris])
    uvl = me.uv_layers.active.data
    om = ob.data
    if not om.uv_layers:
        om.uv_layers.new(name="UVMap")
    ouv = om.uv_layers.active.data
    omw = ob.matrix_world
    count = {}
    def hit(p):
        if probe is not None:
            o_, d_ = probe(p)
            loc, _n, idx, _d = tree.ray_cast(Vector(o_), Vector(d_).normalized(), 10.0)
            if idx is not None:
                return loc, idx
        loc, _n, idx, _d = tree.find_nearest(p)
        return loc, idx
    for poly in om.polygons:
        # one skin triangle per face (the one under its centre), its UVs carried linearly to all
        # the face's corners: per-corner lookups straddle the atlas seams and smear the whole
        # texture sheet across a face
        cen = omw @ poly.center
        _loc, idx = hit(cen)
        if idx is None:
            continue
        t = tris[idx]
        a, b, c = (vw[i] for i in t.vertices)
        ua, ub, uc = (Vector((uvl[l].uv.x, uvl[l].uv.y, 0.0)) for l in t.loops)
        mi = me.polygons[t.polygon_index].material_index
        for li in poly.loop_indices:
            p = omw @ om.vertices[om.loops[li].vertex_index].co
            loc, _i = hit(p)
            uv = barycentric_transform(loc if loc is not None else p, a, b, c, ua, ub, uc)
            ouv[li].uv = (uv.x, uv.y)
            count[mi] = count.get(mi, 0) + 1
    if count:
        best = max(count, key=count.get)
        om.materials.clear()
        om.materials.append(me.materials[best])

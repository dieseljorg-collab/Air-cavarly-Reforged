"""Mi-2 Hoplite from an imported Sketchfab model, armed as the Mi-2URN and prepared for the game.

Source: "Mil Mi 2 Hopelite" by helijah (https://sketchfab.com/helijah),
https://sketchfab.com/3d-models/mil-mi-2-hopelite-395cd272bd594f41bdd93f81f1aabb12, Sketchfab
Standard licence: the model may be used in the game but must not be published as a stand-alone
file, so neither the glTF nor the game's mi2.glb is kept in the repo in the clear (see
tools/mi2/README.md).

The import is already full size (fuselage 11.4 m, rotor 14.4 m, 3.74 m to the hub top) in its own
frame: x aft, y starboard, z up, hub at x -2.86. This moves it into the game frame (Blender: X
starboard, Y forward, Z up, ground z 0, hub on the Z axis), splits the main rotor (Object_12 blades
and hub, Object_13 blade stripes) and the tail rotor (Object_30) off the body, and adds what the
civil model lacks: the NR-23 23 mm cannon on the left of the cabin, the outrigger beam with two
Mars-2 (UB-16-57) rocket pods, two crew, and the Rotor_Spin / TailRotor_Spin clips.

Headless:  python -I tools/mi2/mi2_import.py <scene.gltf> --export models/mi2.glb [--preview <dir>]
"""
import math
import os
import sys

import bpy  # noqa: I001  (bpy first: it makes bmesh and mathutils importable)
import bmesh
from mathutils import Matrix, Vector

COL = "MI2"
SRC_HUB = (-2.86, 0.0)
SRC_GROUND = -1.86
SRC_TR_HUB = (5.60, 0.456, 1.01)
ROTOR_OBJECTS = ("Object_12", "Object_13")
# the two cabin seats are 17k triangles each (stitched cushions): far more than a phone needs
DECIMATE = {"Object_22": 0.12, "Object_23": 0.12}
# the Polish chequers on the cabin sides (texture pixels, x0 y0 x1 y1 from the top left): painted
# out, the enemy is no Polish unit
CHEQUERS = ((1270, 1320, 1356, 1410), (688, 1724, 773, 1812))
TAIL_OBJECTS = ("Object_30",)

FRAME = (Matrix.Translation(Vector((0.0, 0.0, -SRC_GROUND)))
         @ Matrix.Rotation(-math.pi / 2, 4, 'Z')
         @ Matrix.Translation(Vector((-SRC_HUB[0], -SRC_HUB[1], 0.0))))

# --- weapons, game frame (Blender: X starboard, Y forward, Z up) ---------------------------------
CANNON_PIVOT = Vector((-0.95, -0.30, 0.40))      # breech low on the left cabin wall, under the fuel tank
CANNON_LEN = 2.25                                  # muzzle 2.25 m ahead of the breech
POD_X = 1.62                                       # Mars-2 pods on the outrigger beam ends
POD_Y = (-1.25, 0.55)                              # tail, nose of the pod
POD_Z = 1.02
POD_R = 0.17
BEAM_Y = -0.35
PILOT_SEAT = Vector((-0.40, 2.05, 0.55))           # left seat (pilot), right seat (gunner/observer)
GUNNER_SEAT = Vector((0.40, 2.05, 0.55))


def link(ob):
    col = bpy.data.collections.get(COL)
    if col is None:
        col = bpy.data.collections.new(COL)
        bpy.context.scene.collection.children.link(col)
    for c in ob.users_collection:
        c.objects.unlink(ob)
    col.objects.link(ob)
    return ob


def empty(name, loc=(0, 0, 0), parent=None, size=0.3):
    ob = bpy.data.objects.new(name, None)
    link(ob)
    ob.empty_display_size = size
    ob.location = loc
    if parent:
        ob.parent = parent
    return ob


def parent_keep(child, parent):
    bpy.context.view_layer.update()
    mw = child.matrix_world.copy()
    child.parent = parent
    child.matrix_world = mw


def join(name, obs):
    obs = [o for o in obs if o is not None]
    if len(obs) > 1:
        with bpy.context.temp_override(active_object=obs[0], selected_editable_objects=obs,
                                       selected_objects=obs, object=obs[0]):
            bpy.ops.object.join()
    obs[0].name = name
    obs[0].data.name = name
    return obs[0]


def material(name, color, rough=0.6, metal=0.0, emission=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emission:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = 6.0
    m.diffuse_color = (*color, 1.0)
    return m


def mats():
    return {
        "gun": material("Mi2_GunMetal", (0.08, 0.085, 0.08), 0.45, 0.7),
        "pod": material("Mi2_PodGreen", (0.10, 0.12, 0.08), 0.6, 0.1),
        "beam": material("Mi2_BeamGrey", (0.30, 0.32, 0.28), 0.6, 0.2),
        "bore": material("Mi2_TubeBore", (0.01, 0.01, 0.01), 0.9, 0.0),
        "flash": material("Mi2_Flash", (1.0, 0.75, 0.3), 0.5, 0.0, emission=(1.0, 0.7, 0.25)),
        "suit": material("Mi2_FlightSuit", (0.30, 0.32, 0.22), 0.8),
        "helmet": material("Mi2_Helmet", (0.55, 0.55, 0.50), 0.5),
        "skin": material("Mi2_Skin", (0.75, 0.56, 0.45), 0.7),
    }


def cyl(name, p0, p1, r0, r1=None, segs=16, mat=None, cap=True):
    """A (tapered) cylinder from p0 to p1."""
    r1 = r0 if r1 is None else r1
    p0, p1 = Vector(p0), Vector(p1)
    axis = (p1 - p0)
    q = axis.normalized().to_track_quat('Z', 'Y')
    bm = bmesh.new()
    rings = []
    for z, r in ((0.0, r0), (axis.length, r1)):
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            ring.append(bm.verts.new(p0 + q @ Vector((math.cos(a) * r, math.sin(a) * r, z))))
        rings.append(ring)
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    link(ob)
    if mat:
        me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return ob


def box(name, center, size, mat=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    link(ob)
    if mat:
        me.materials.append(mat)
    return ob


def sphere(name, c, r, mat=None, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) + Vector(c)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    link(ob)
    if mat:
        me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return ob


def import_model(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    groups = {"body": [], "rotor": [], "tail": []}
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            continue
        me = o.data.copy()
        me.transform(o.matrix_world)
        me.transform(FRAME)
        g = "rotor" if o.name in ROTOR_OBJECTS else "tail" if o.name in TAIL_OBJECTS else "body"
        n = bpy.data.objects.new("%s_%s" % (o.name, g), me)
        link(n)
        if o.name in DECIMATE:
            d = n.modifiers.new("dec", 'DECIMATE')
            d.ratio = DECIMATE[o.name]
            dg = bpy.context.evaluated_depsgraph_get()
            nm = bpy.data.meshes.new_from_object(n.evaluated_get(dg))
            n.modifiers.clear()
            n.data = nm
        groups[g].append(n)
    for o in list(bpy.data.objects):
        if o.users_collection and o.users_collection[0].name != COL:
            bpy.data.objects.remove(o, do_unlink=True)
    names = {"body": "Mi2_Body", "rotor": "Mi2_MainRotor", "tail": "Mi2_TailRotor"}
    return {g: join(names[g], obs) for g, obs in groups.items()}


def paint_out_chequers():
    """Fill each chequer with the camouflage's dark brown (the median of a ring of pixels round it)."""
    import numpy as np
    img = next((i for i in bpy.data.images if "texture.png" in i.name and i.size[0] > 0), None)
    if img is None:
        return 0
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    n = 0
    for x0, y0, x1, y1 in CHEQUERS:
        r0, r1 = h - y1, h - y0                 # Blender rows count from the bottom
        ring = np.concatenate([px[r0 - 8:r0 - 2, x0:x1].reshape(-1, 4), px[r1 + 2:r1 + 8, x0:x1].reshape(-1, 4),
                               px[r0:r1, x0 - 8:x0 - 2].reshape(-1, 4), px[r0:r1, x1 + 2:x1 + 8].reshape(-1, 4)])
        lum = ring[:, :3].mean(axis=1)
        dark = ring[lum < np.median(lum) + 0.02]
        px[r0:r1, x0:x1] = np.median(dark, axis=0)
        n += 1
    img.pixels = px.ravel()
    img.pack()
    return n


def to_game(p):
    return FRAME @ Vector(p)


def _crew(name, seat, m):
    """A seated crewman: hips on the seat, torso up, head and helmet, legs forward to the pedals."""
    s = Vector(seat)
    parts = [
        cyl(name + "_Torso", s + Vector((0, -0.05, 0.05)), s + Vector((0, 0.02, 0.62)), 0.17, 0.15, mat=m["suit"]),
        sphere(name + "_Head", s + Vector((0, 0.05, 0.80)), 0.11, m["skin"]),
        sphere(name + "_Helmet", s + Vector((0, 0.03, 0.84)), 0.13, m["helmet"], scale=(1, 1.05, 0.9)),
    ]
    for side in (-1, 1):
        x = side * 0.10
        parts.append(cyl(name + "_Thigh%d" % side, s + Vector((x, 0.0, 0.05)), s + Vector((x, 0.42, 0.05)), 0.07, mat=m["suit"]))
        parts.append(cyl(name + "_Shin%d" % side, s + Vector((x, 0.42, 0.05)), s + Vector((x, 0.55, -0.35)), 0.06, mat=m["suit"]))
        parts.append(cyl(name + "_Arm%d" % side, s + Vector((side * 0.19, 0.0, 0.55)), s + Vector((side * 0.16, 0.32, 0.25)), 0.05, mat=m["suit"]))
    return join(name, parts)


def add_weapons(m, root):
    # NR-23: a long thin barrel with a slotted muzzle brake, a breech box and a feed chute
    p = CANNON_PIVOT
    muzzle = p + Vector((0, CANNON_LEN, 0))
    gun = [
        box("Mi2_Cannon_Breech", p + Vector((0, 0.15, 0)), (0.16, 0.75, 0.18), m["gun"]),
        cyl("Mi2_Cannon_Barrel", p + Vector((0, 0.5, 0)), muzzle - Vector((0, 0.18, 0)), 0.035, mat=m["gun"], segs=10),
        cyl("Mi2_Cannon_Brake", muzzle - Vector((0, 0.18, 0)), muzzle, 0.05, mat=m["gun"], segs=10),
        cyl("Mi2_Cannon_Mount", p + Vector((0.08, 0.0, 0)), p + Vector((0.28, 0.0, 0.05)), 0.05, mat=m["beam"], segs=8),
        box("Mi2_Cannon_Box", p + Vector((0.0, -0.35, -0.05)), (0.20, 0.35, 0.30), m["gun"]),
    ]
    g = join("Mi2_Cannon", gun)
    g.parent = root
    mz = empty("Mi2_Cannon_Muzzle", muzzle, root, size=0.1)
    fl = cyl("Mi2_Cannon_Flash", muzzle, muzzle + Vector((0, 0.5, 0)), 0.11, 0.01, segs=10, mat=m["flash"])
    fl.parent = root
    # outrigger beam across the cabin floor and the two pods hanging under its ends
    beam = [box("Mi2_Beam", (0, BEAM_Y, POD_Z + 0.30), (POD_X * 2 + 0.1, 0.14, 0.10), m["beam"])]
    for s in (-1, 1):
        x = s * POD_X
        beam.append(box("Mi2_Pylon%d" % s, (x, (POD_Y[0] + POD_Y[1]) / 2 + 0.1, POD_Z + 0.21), (0.08, 0.9, 0.12), m["beam"]))
        y0, y1 = POD_Y
        beam.append(cyl("Mi2_Pod%d" % s, (x, y0, POD_Z), (x, y1, POD_Z), POD_R, mat=m["pod"], segs=20))
        # the 16 launch tubes show at both ends (UB-16-57: 1 + 5 + 10), dark bores in the end plates
        for end, d in ((y1, 1.0), (y0, -1.0)):
            for k, (n, rr) in enumerate(((1, 0.0), (5, 0.062), (10, 0.128))):
                for j in range(n):
                    a = 2 * math.pi * j / n + (0.3 if k == 2 else 0.0)
                    c = Vector((x + math.cos(a) * rr, end, POD_Z + math.sin(a) * rr))
                    beam.append(cyl("Mi2_TubeRim", c - Vector((0, 0.01 * d, 0)), c + Vector((0, 0.015 * d, 0)), 0.027,
                                    mat=m["beam"], segs=10))
                    beam.append(cyl("Mi2_TubeBore", c, c + Vector((0, 0.017 * d, 0)), 0.021, mat=m["bore"], segs=10))
    b = join("Mi2_Pods", beam)
    b.parent = root
    return g, mz, fl


def _clip(ob, clip, keys, index):
    ad = ob.animation_data or ob.animation_data_create()
    act = bpy.data.actions.new("%s_%s" % (clip, ob.name))
    ad.action = act
    for f, v in keys:
        ob.rotation_euler[index] = v
        ob.keyframe_insert("rotation_euler", index=index, frame=f)
    try:
        curves = act.layers[0].strips[0].channelbags[0].fcurves
    except Exception:
        curves = act.fcurves
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    tr = ad.nla_tracks.new()
    tr.name = clip
    st = tr.strips.new(clip, 1, act)
    st.name = clip
    ad.action = None


def build_all(path):
    parts = import_model(path)
    paint_out_chequers()
    m = mats()
    root = empty("MI2", (0, 0, 0), size=1.0)
    parts["body"].parent = root
    rotor = parts["rotor"]
    zs = [v.co.z for v in rotor.data.vertices if math.hypot(v.co.x, v.co.y) < 0.3]
    hub_z = 0.5 * (min(zs) + max(zs))
    base = empty("Mi2_Rotor", (0, 0, hub_z), root, size=1.0)
    spin = empty("Mi2_Rotor_Spin", (0, 0, 0), base, size=0.8)
    parent_keep(rotor, spin)
    th = to_game(SRC_TR_HUB)
    tbase = empty("Mi2_TailRotor_Hub", th, root, size=0.5)
    tbase.rotation_euler = (0, math.pi / 2, 0)
    tspin = empty("Mi2_TailRotor_Spin", (0, 0, 0), tbase, size=0.4)
    parent_keep(parts["tail"], tspin)
    add_weapons(m, root)
    for name, seat in (("Mi2_Pilot", PILOT_SEAT), ("Mi2_Gunner", GUNNER_SEAT)):
        _crew(name, seat, m).parent = root
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # the import's rotor turns clockwise seen from above (Soviet practice): negative about +Z
    _clip(spin, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], 2)
    _clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, 2 * math.pi)], 2)
    sc.frame_set(1)
    bpy.context.view_layer.update()
    body = parts["body"]
    vs = [body.matrix_world @ v.co for v in body.data.vertices]
    info = {"hub_z": round(hub_z, 3), "tail_hub": tuple(round(c, 3) for c in th),
            "body_min": tuple(round(min(v[i] for v in vs), 2) for i in range(3)),
            "body_max": tuple(round(max(v[i] for v in vs), 2) for i in range(3)),
            "tris": sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == 'MESH')}
    print("MI2 import:", info)
    return info


def export_glb(path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.data.collections[COL].all_objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = bpy.data.objects["MI2"]
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(path), export_format='GLB', use_selection=True,
                              export_extras=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                              export_apply=True, export_yup=True, export_image_format='AUTO')


VIEWS = {
    "side_left": ((-40, 0.5, 1.9), (0, 0.5, 1.9), 15.0),
    "front34": ((-8.0, 10.0, 3.5), (0, 0.5, 1.5), 0),
    "rear34": ((7.0, -12.0, 4.5), (0, -2.0, 1.5), 0),
    "top": ((0, 0.0, 40), (0, 0.0, 0), 16.0),
    "front": ((0, 40, 1.8), (0, 0, 1.8), 5.0),
    "gun": ((-5.0, 4.5, 1.6), (-0.8, 0.8, 0.8), 0),
    "pod_front": ((-3.2, 3.6, 1.4), (-1.62, 0.55, 1.02), 0),
}


def preview(out, view):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cam = bpy.data.objects.new("PreviewCam", bpy.data.cameras.new("PreviewCam"))
        sc.collection.objects.link(cam)
    loc, at, ortho = VIEWS[view]
    cam.location = loc
    cam.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.type = 'ORTHO' if ortho > 0 else 'PERSP'
    if ortho > 0:
        cam.data.ortho_scale = ortho
    cam.data.clip_end = 300
    sc.camera = cam
    # Cycles on the CPU: the cloud container has no GPU for Workbench/Eevee
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 1200, 700
    if sc.world is None:
        sc.world = bpy.data.worlds.new("W")
    sc.world.color = (0.55, 0.6, 0.68)
    if not bpy.data.objects.get("PreviewSun"):
        sun = bpy.data.objects.new("PreviewSun", bpy.data.lights.new("PreviewSun", 'SUN'))
        sun.data.energy = 4.0
        sun.rotation_euler = (math.radians(50), 0, math.radians(-40))
        sc.collection.objects.link(sun)
    fl = bpy.data.objects.get("Mi2_Cannon_Flash")
    if fl:
        fl.hide_render = True
    sc.render.filepath = os.path.join(out, view + ".png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    a = sys.argv
    build_all(a[1])
    if "--export" in a:
        export_glb(a[a.index("--export") + 1])
    if "--preview" in a:
        out = a[a.index("--preview") + 1]
        os.makedirs(out, exist_ok=True)
        for v in VIEWS:
            preview(out, v)

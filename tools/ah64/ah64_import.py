"""AH-64A Apache from an imported Sketchfab model of the D, prepared for the game.

Source: "Boeing AH-64D Apache Combat Helicopter" by Muhamad Mirza Arrafi
(https://sketchfab.com/3d-models/boeing-ah-64d-apache-combat-helicopter-c3b58008c46b45048fdd7dd283a3c8c8),
CC-BY-4.0. The glTF (scene.gltf + scene.bin + textures/) is not in the repo; point AH64_IMPORT at it.

What this does: imports it, scales it to full size (the main rotor to 7.315 m radius) and moves it into
the game frame (nose +Y, starboard +X, ground z 0, main rotor hub on the Z axis), then splits the
pieces that move out of the merged meshes: the main rotor (blades + hub, not the mast), the tail rotor and the M230 under the chin. It then adds the
nodes the game reads: AH64_Rotor > AH64_Rotor_Spin, AH64_TailRotor > AH64_TailRotor_Spin, the
DoorGun_Mount_L > Yaw > Pitch hierarchy for the gun, the two crew and the spin clips.

Loaded by build_all.py (as module `I`, with ah64_lib as L and ah64_build as B for the shared
helpers): `python tools/ah64/build_all.py --import <scene.gltf> --export models/ah64.glb`.
"""
import math
import bmesh
import bpy
from mathutils import Matrix, Vector

L = ah64_lib  # noqa: F821
B = ah64_build  # noqa: F821
C = ah64_cockpit  # noqa: F821
COL = "AH64"

# measured on the import (its own frame: x forward, y port, z up, ~1/7.5 scale)
SRC_HUB = (0.268, 0.0)          # main rotor axis
SRC_GROUND = -0.342             # bottom of the tyres
SRC_ROTOR_R = 0.981             # blade tip radius
# to full size: fitted to the fuselage (TADS to tail wheel 14.5 m, wheelbase 10.4 m vs 10.59 real).
# The model's rotor then comes out 6.77 m radius, a little under the real 7.32 m; kept as modelled.
K = 6.90
SRC_TR_HUB = (-1.057, 0.100, 0.076)
SRC_GUN_PIVOT = (0.610, 0.0, -0.250)


def to_game(p):
    """Import frame -> game frame (Blender: X starboard, Y forward, Z up; metres)."""
    return Vector((-p[1] * K, (p[0] - SRC_HUB[0]) * K, (p[2] - SRC_GROUND) * K))


FRAME = (Matrix.Translation(Vector((0.0, 0.0, -SRC_GROUND * K)))
         @ Matrix.Rotation(math.pi / 2, 4, 'Z')
         @ Matrix.Scale(K, 4)
         @ Matrix.Translation(Vector((-SRC_HUB[0], -SRC_HUB[1], 0.0))))


def _is_rotor(ob_name, mn, mx):
    if not ob_name.endswith("8") or mn[2] < 0.105:
        return False
    span = max(mx[0] - mn[0], mx[1] - mn[1])
    c = ((mn[0] + mx[0]) / 2 - SRC_HUB[0], (mn[1] + mx[1]) / 2 - SRC_HUB[1])
    r = math.hypot(*c)
    return span > 0.4 or r < 0.17 or 0.85 < r < 1.0      # blades, hub, the blade tip caps


def _is_tail_rotor(ob_name, mn, mx):
    if not ob_name.endswith("8") or mn[1] < 0.075:
        return False
    hx, _, hz = SRC_TR_HUB
    far = max(math.hypot(x - hx, z - hz) for x in (mn[0], mx[0]) for z in (mn[2], mx[2]))
    return far < 0.25 and mx[0] < -0.8


def _is_gun(ob_name, mn, mx):
    return (ob_name.endswith("8") and mn[0] > 0.52 and mx[0] < 0.875 and mn[1] > -0.07 and mx[1] < 0.07
            and mn[2] > -0.32 and mx[2] < -0.19)


GROUPS = (("rotor", _is_rotor), ("tail", _is_tail_rotor), ("gun", _is_gun))

# The eight AGM-114 on the M299 launchers, in the order AircraftDef._ah64's missile_muzzles fires
# them (game frame x starboard, z up): upper pair inboard, upper outboard, lower inboard, lower outboard.
# Each becomes its own node AH64_Hellfire_<n> (n from 1) so the game can hide a missile once fired.
HELLFIRES = ((-1.51, 0.88), (1.56, 0.88), (-1.85, 0.88), (1.90, 0.88),
             (-1.54, 0.55), (1.59, 0.55), (-1.81, 0.55), (1.87, 0.55))
HELLFIRE_MATS = ("mat_4-Missile_1.jpg", "mat_3-Alpha_2.jpg")     # missile skin + seeker/fin decals


def _hellfire(mats, mn, mx):
    """'hf<n>' when a loose part is a piece of a Hellfire, else ''. Parts are told by material and
    by sitting inside the launcher box; the rails and launcher body (main body skin) stay on the wing."""
    if not any(m in HELLFIRE_MATS for m in mats):
        return ""
    a = to_game(mn)
    b = to_game(mx)
    c = [(a[i] + b[i]) / 2 for i in range(3)]
    if not (1.2 < abs(c[0]) < 2.2 and 0.3 < c[2] < 1.15 and -1.1 < c[1] < 1.1):
        return ""
    d = [math.hypot(c[0] - x, c[2] - z) for x, z in HELLFIRES]
    i = min(range(len(d)), key=lambda k: d[k])
    return "hf%d" % (i + 1) if d[i] < 0.2 else ""


def _split(ob):
    """Split one imported mesh (world coords, import frame) into {group: mesh object}."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.ensure_lookup_table()
    comp = [-1] * len(bm.verts)
    boxes = []
    for v in bm.verts:
        if comp[v.index] >= 0:
            continue
        cid = len(boxes)
        st = [v]
        comp[v.index] = cid
        mn = list(v.co)
        mx = list(v.co)
        mats = set()
        while st:
            a = st.pop()
            for f in a.link_faces:
                if f.material_index < len(ob.data.materials) and ob.data.materials[f.material_index]:
                    mats.add(ob.data.materials[f.material_index].name)
            for i in range(3):
                mn[i] = min(mn[i], a.co[i])
                mx[i] = max(mx[i], a.co[i])
            for e in a.link_edges:
                b = e.other_vert(a)
                if comp[b.index] < 0:
                    comp[b.index] = cid
                    st.append(b)
        boxes.append((mn, mx, mats))
    label = []
    for mn, mx, mats in boxes:
        g = _hellfire(mats, mn, mx) or "body"
        for name, test in GROUPS:
            if g == "body" and test(ob.name, mn, mx):
                g = name
                break
        label.append(g)
    bm.free()
    out = {}
    for g in set(label):
        me = ob.data.copy()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.verts.ensure_lookup_table()
        drop = [v for v in bm.verts if label[comp[v.index]] != g]
        bmesh.ops.delete(bm, geom=drop, context='VERTS')
        bm.to_mesh(me)
        bm.free()
        me.transform(FRAME)
        o = bpy.data.objects.new("%s_%s" % (ob.name, g), me)
        L.link(o, COL)
        out[g] = o
    return out


def take_off_radar(body, m):
    """The game's Apache is the A of the 1980s: the D's radar dome goes, and the A's little air data
    sensor takes its place on top of the fixed mast."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    seen, drop = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        st, isl = [v], []
        seen.add(v)
        while st:
            a = st.pop()
            isl.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    st.append(b)
        if min(q.co.z for q in isl) > 3.6 and all(math.hypot(q.co.x, q.co.y) < 1.1 for q in isl):
            drop += isl
    assert drop, "no radar dome found"
    bmesh.ops.delete(bm, geom=drop, context='VERTS')
    bm.to_mesh(body.data)
    top = max(v.co.z for v in bm.verts if math.hypot(v.co.x, v.co.y) < 0.12)
    bm.free()
    dark = L.material("AH64_AirData", (0.05, 0.055, 0.045), 0.6)
    return [B.cyl("AH64_AirData_Neck", (0, 0, top - 0.02), (0, 0, top + 0.10), 0.075, 0.05, segs=14, mat=dark),
            B.cyl("AH64_AirData_Head", (0, 0, top + 0.10), (0, 0, top + 0.19), 0.065, 0.055, segs=14, mat=dark),
            B.cyl("AH64_AirData_Arm", (-0.17, 0, top + 0.145), (0.17, 0, top + 0.145), 0.016, 0.016, segs=8, mat=dark),
            B.cyl("AH64_AirData_TipL", (-0.20, 0, top + 0.145), (-0.15, 0, top + 0.145), 0.028, 0.028, segs=10, mat=dark),
            B.cyl("AH64_AirData_TipR", (0.15, 0, top + 0.145), (0.20, 0, top + 0.145), 0.028, 0.028, segs=10, mat=dark)]


def import_model(path):
    L.clear(["AH64", "Object_", "Sketchfab", "DoorGun", "TailBlade", "Blade_", "Cube"])
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    bpy.context.view_layer.update()
    groups = {"body": [], "rotor": [], "tail": [], "gun": []}
    groups.update({"hf%d" % (i + 1): [] for i in range(len(HELLFIRES))})
    for o in new:
        if o.type != 'MESH':
            continue
        o.data.transform(o.matrix_world)       # bake the import's node transforms (Y-up -> Z-up)
        for g, piece in _split(o).items():
            groups.setdefault(g, [])
            groups[g].append(piece)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    # the blades are single flat sheets: give the rotors some thickness so they show from every side
    for g in ("rotor", "tail"):
        for o in groups[g]:
            sol = o.modifiers.new("thick", 'SOLIDIFY')
            sol.thickness = 0.035
            sol.offset = 0.0
            L.apply_mods(o)
    names = {"body": "AH64_Body", "rotor": "AH64_MainRotor", "tail": "AH64_TailRotor", "gun": "DoorGun_Gun_L"}
    names.update({"hf%d" % (i + 1): "AH64_Hellfire_%d" % (i + 1) for i in range(len(HELLFIRES))})
    return {g: L.join(names[g], obs) for g, obs in groups.items() if obs}


def see_through_glass():
    """The model's canopy texture is opaque (dark panes in light frames). Give it alpha from its
    brightness, so the panes become tinted see-through glass and the frames stay solid."""
    import numpy as np
    mat = bpy.data.materials.get("mat_1-Glass.jpg")
    if mat is None or not mat.use_nodes:
        return
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    tex = bsdf.inputs["Base Color"].links[0].from_node
    src = tex.image
    w, h = src.size
    px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)
    lum = px[..., :3].mean(axis=2)
    px[..., 3] = np.clip(0.30 + (lum - 0.30) / (0.42 - 0.30) * 0.70, 0.30, 1.0)
    img = bpy.data.images.new("AH64_GlassAlpha", w, h, alpha=True)
    img.pixels = px.ravel()
    img.pack()
    img.alpha_mode = 'STRAIGHT'
    tex.image = img
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    for attr, val in (("surface_render_method", 'BLENDED'), ("blend_method", 'BLEND')):
        if hasattr(mat, attr):
            try:
                setattr(mat, attr, val)
            except Exception:
                pass


def _centre(ob):
    vs = [v.co for v in ob.data.vertices]
    return Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])


def build_all(path):
    m = B.mats()
    parts = import_model(path)
    see_through_glass()
    root = L.empty("AH64", (0, 0, 0), col=COL, size=1.0)
    body = parts["body"]
    sensor = take_off_radar(body, m)
    body = L.join("AH64_Body", [body] + sensor)
    body.parent = root
    hellfires = []
    for i in range(len(HELLFIRES)):
        hf = parts.get("hf%d" % (i + 1))
        if hf is not None:
            hf.parent = root
            hellfires.append(len(hf.data.vertices))
    # main rotor: hub height from the rotor's own hub (the middle of its z range near the axis)
    rotor = parts["rotor"]
    zs = [v.co.z for v in rotor.data.vertices if math.hypot(v.co.x, v.co.y) < 0.8]
    hub_z = 0.5 * (min(zs) + max(zs))
    base = L.empty("AH64_Rotor", (0, 0, hub_z), root, col=COL, size=1.0)
    spin = L.empty("AH64_Rotor_Spin", (0, 0, 0), base, col=COL, size=0.8)
    bpy.context.view_layer.update()      # the new empties' world matrices, or parent_keep lifts the rotor twice
    L.parent_keep(rotor, spin)
    # tail rotor: turns about the lateral axis through its hub
    th = to_game(SRC_TR_HUB)
    tbase = L.empty("AH64_TailRotor_Hub", th, root, col=COL, size=0.5)
    tbase.rotation_euler = (0, math.pi / 2, 0)
    tspin = L.empty("AH64_TailRotor_Spin", (0, 0, 0), tbase, col=COL, size=0.4)
    bpy.context.view_layer.update()
    L.parent_keep(parts["tail"], tspin)
    # M230: the game's nose-gun hierarchy (as the Mi-24), barrel along +Y
    gp = to_game(SRC_GUN_PIVOT)
    mount = L.empty("DoorGun_Mount_L", gp, root, col=COL, size=0.15)
    yaw = L.empty("DoorGun_Yaw_L", (0, 0, 0), mount, col=COL, size=0.12)
    pitch = L.empty("DoorGun_Pitch_L", (0, 0, 0), yaw, col=COL, size=0.10)
    for k, v in (("yaw_min_deg", -110.0), ("yaw_max_deg", 110.0), ("pitch_min_deg", -60.0), ("pitch_max_deg", 11.0)):
        yaw[k] = v
    bpy.context.view_layer.update()
    gun = parts["gun"]
    L.parent_keep(gun, pitch)
    tip = max(v.co.y for v in gun.data.vertices)
    bz = [v.co.z for v in gun.data.vertices if v.co.y > tip - 0.1]
    muzzle = Vector((gp.x, tip, 0.5 * (min(bz) + max(bz))))       # world
    flash = B.cyl("DoorGun_Flash_L", muzzle, muzzle + Vector((0, 0.45, 0)), 0.10, 0.01, segs=10, mat=m["flash"])
    L.parent_keep(flash, pitch)
    # our own cockpits in place of the import's (ah64_cockpit.py): CPG in front (works the gun,
    # DoorGunner_L, hidden in his own view), pilot behind and higher
    for o in C.build(body, m):
        o.parent = root
    B.build_clips()
    C.crew_and_controls(root, m)
    info = {"K": K, "hub_z": hub_z, "tail_hub": tuple(th), "gun_pivot": tuple(gp), "muzzle_from_pivot": tuple(muzzle - gp),
            "body_tris": sum(len(p.vertices) - 2 for p in body.data.polygons), "hellfire_verts": hellfires}
    print("AH64 import:", info)
    return info

"""UH-1Y Venom (game id uh1y) from "USMC UH-1Y Venom" by 42manako
(https://sketchfab.com/3d-models/usmc-uh-1y-venom-6a3faf6814244239929097cbebdedfe8), CC-BY-4.0.

The import is nose +Y already; scaled 0.248 so the four-blade rotor comes out at the real
14.88 m. Origin on the rotor axis, on the ground under the skids.
"""
import math

import mathutils

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P

ID = "uh1y"
K = 0.248
SRC_ORIGIN = (0.0, 0.18, -4.135)        # rotor axis x, y and the skids' bottom (import frame)
TAIL_HUB = (-0.52, -9.60, 3.86)         # tail rotor hub, port side of the fin (game frame)
DOOR_Y = (0.12, 1.36)                   # cabin door openings (both sides; the import has no doors)
DOOR_FULL_Y = (-0.84, 1.42)             # one door over the whole opening: the door bay AND the open bay aft of its post
DOOR_Z = (0.95, 2.36)
SKIN_Y = (-2.07, -0.97)                 # the skin panel round the aft cabin window: the doors copy it
WIN_Y = (-1.95, -1.10)                  # that window (kept its size; the skin round it is stretched)
PILOT_SEATS = ((0.66, 2.75, 1.25), (-0.66, 2.75, 1.25))    # pilot in command right, copilot left
PIT_FLOOR = 0.90
MOUNT = {"L": (-1.42, 0.30, 1.62), "R": (1.42, 0.30, 1.62)}  # GAU-17 pintles at the aft door posts


def build(src_path, old_glb=None):
    S.reset()
    src = S.load_src(src_path, S.fit_matrix(0.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0)))
    info = {"K": K}
    root = S.empty("UH1Y", (0, 0, 0), size=1.0)
    names = {"Tex_0018_1_dds_0": "UH1Y_Body", "Tex_0017_3_dds_0": "UH1Y_Interior", "glass_shades_0": "UH1Y_Glass",
             "Material__3_0": "UH1Y_Markings", "Tex_0019_1_dds_0": "UH1Y_ImportGuns", "tex_0021_1_dds_0": "UH1Y_Exhaust"}
    for o in src:
        o.name = names.get(o.name[len("SRC_Venom_"):], o.name)
        S.parent_keep(o, root)
    info["objs"] = {o.name: [tuple(round(x, 2) for x in v) for v in S.bbox(o)] for o in src}
    # the import's M240s go: the game's GAU-17 gunner modules take the pintles
    S.delete([S.obj("UH1Y_ImportGuns")], keep_children=False)
    glass = S.obj("UH1Y_Glass")
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("UH1Y_Glass", (0.10, 0.13, 0.15), 0.26))
    S.matte([o for o in bpy.data.objects if o.type == 'MESH' and o is not glass])
    body = S.obj("UH1Y_Body")
    _rotors(root, body, info)
    doors = _doors(root, body, glass, info)
    m = P.mats(soviet=False)
    for nm, s_ in zip(("UH1Y_Pilot_R", "UH1Y_Pilot_L"), PILOT_SEATS):
        S.parent_keep(P.crew(nm, s_, PIT_FLOOR, m, ((0.40, 0.18, 0.0), (0.22, 0.12, -0.28))), root)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]))
    for k, v in MOUNT.items():
        e = S.empty("GunnerMount_" + k, v, root, 0.2)
        e.rotation_euler = (0, 0, math.radians(90 if k == "L" else -90))
    _pods(root, info)
    _extra_seats(root)
    _clips(doors)
    return root, info


OLD_GLB = "/tmp/sk/old/uh1y.glb"         # git show 5bfd1e3:models/uh1y.glb: our own LAU-68 pods + pylons
POD_SHIFT = 0.42                          # the old fuselage was narrower: pods out by this much


def _extra_seats(root):
    """Two more of the import's forward-facing sling seats, a row behind its own pair: eight in all."""
    import mathutils
    inter = S.obj("UH1Y_Interior")
    tmp = inter.copy()
    tmp.data = inter.data.copy()
    bpy.context.scene.collection.objects.link(tmp)
    row = S.mesh_from_parts(tmp, lambda p: p.faces == 64 and p.mn[1] > 0.10 and p.mx[1] < 0.60 and p.mn[2] > 1.15
                            and abs(p.mn[0] + p.mx[0]) < 1.4, "UH1Y_SeatsAft")
    S.delete([tmp], keep_children=False)
    row.data.transform(mathutils.Matrix.Translation((0, -0.85, 0)))
    S.parent_keep(row, root)


def _pods(root, info):
    """The import has no weapons pylons: the game's LAU-68 7-tube pods on short pylons below the
    aft door bays (our own geometry from the previous UH-1Y), with the rocket muzzles."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=OLD_GLB)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    keep = []
    for o in new:
        if any(o.name.startswith(k) for k in ("UH1Y_Pod_", "UH1Y_Pylon_")):
            S.parent_keep(o, None)
            keep.append(o)
    for o in new:
        if o not in keep and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    for o in keep:
        side = -1 if o.name.endswith("L") else 1
        if o.animation_data:
            o.animation_data_clear()
        o.location.x += side * POD_SHIFT
        o.location.z += 0.25
        o.name = o.name.replace("UH1Y_", "UH1Y_LAU68_") if "Pod" in o.name else o.name
        S.parent_keep(o, root)
    bpy.context.view_layer.update()
    info["pods"] = {o.name: [tuple(round(x, 2) for x in v) for v in S.bbox(o)] for o in keep}
    for a in list(bpy.data.actions):
        if not any(a.name.startswith(c) for c in ("Rotor_Spin", "TailRotor_Spin", "CabinDoor")):
            bpy.data.actions.remove(a)


def _rotors(root, body, info):
    import numpy as np
    th = Vector(TAIL_HUB)

    def is_tail(p):
        c = Vector([(p.mn[i] + p.mx[i]) / 2 for i in range(3)])
        return p.mx[0] < -0.30 and math.hypot(c.y - th.y, c.z - th.z) < 1.7 and p.mn[1] > -11.5
    tail = S.mesh_from_parts(body, is_tail, "UH1Y_TailRotor")
    main = S.mesh_from_parts(body, lambda p: p.mn[2] > 3.96 and p.mn[1] > -8.0, "UH1Y_MainRotor")
    vs = np.array([tuple(v) for v in S.verts_world(main)])
    r = np.hypot(vs[:, 0], vs[:, 1])
    near = vs[r < 0.4]
    hub_z = 0.5 * (near[:, 2].min() + near[:, 2].max())
    info["hub_z"] = round(float(hub_z), 3)
    info["main_r"] = round(float(r.max()), 2)
    info["main_bbox"] = [tuple(round(x, 2) for x in v) for v in S.bbox(main)]
    base = S.empty("UH1Y_Rotor", (0, 0, hub_z), root, 1.0)
    spin = S.empty("UH1Y_Rotor_Spin", (0, 0, hub_z), base, 0.8)
    S.parent_keep(main, spin)
    tv = np.array([tuple(v) for v in S.verts_world(tail)])
    d = np.linalg.norm(tv[:, 1:] - np.array([th.y, th.z]), axis=1)
    far = tv[d > d.max() * 0.6]
    _, _, vt = np.linalg.svd(far - far.mean(0))
    ax = Vector(vt[2]).normalized()
    if ax.x < 0:
        ax = -ax
    hub = Vector((float(far[:, 0].mean()), th.y, th.z))
    info["tail_hub"] = tuple(round(x, 3) for x in hub)
    info["tail_axis"] = tuple(round(x, 3) for x in ax)
    info["tail_r"] = round(float(d.max()), 2)
    info["tail_bbox"] = [tuple(round(x, 2) for x in v) for v in S.bbox(tail)]
    tbase = S.empty("UH1Y_TailRotor_Hub", hub, root, 0.5)
    tbase.rotation_euler = Vector((1, 0, 0)).rotation_difference(ax).to_euler()
    bpy.context.view_layer.update()
    tspin = S.empty("UH1Y_TailRotor_Spin", hub, None, 0.4)
    tspin.parent = tbase
    tspin.location = (0, 0, 0)
    bpy.context.view_layer.update()
    S.parent_keep(tail, tspin)


def _doors(root, body, glass, info):
    """The import has the door openings but no doors. Each door is a copy of the model's own skin
    panel (with its window) just aft of the aft door bay, stretched to cover the opening and the
    open bay aft of the door post in one piece (two panels read as two doors and left a slot),
    moved out a little. The markings are not copied (a second "09" read as a second door).
    Open, it rides aft on its rails over the skin."""
    y0, y1 = DOOR_Y
    L = y1 - y0
    z0, z1 = DOOR_Z
    s0, s1 = SKIN_Y                    # the whole one-window panel
    srcs = (body, S.obj("UH1Y_Interior"), glass)
    for ob in srcs + (S.obj("UH1Y_Markings"),):
        S.bisect(ob, [((0, s0, 0), (0, 1, 0)), ((0, s1, 0), (0, 1, 0)), ((0, WIN_Y[0], 0), (0, 1, 0)), ((0, WIN_Y[1], 0), (0, 1, 0)),
                      ((0, 0, z0), (0, 0, 1)), ((0, 0, z1), (0, 0, 1))])
    doors = {}
    for side, nm in ((-1, "L"), (1, "R")):
        parts = []
        for ob in srcs:
            tmp = ob.copy()
            tmp.data = ob.data.copy()
            bpy.context.scene.collection.objects.link(tmp)
            r = S.split_faces(tmp, lambda c, f: 1.30 < side * c.x < 1.75 and s0 < c.y < s1 and z0 < c.z < z1
                              and side * f.normal.x > 0.3, "UH1Y_DoorPart")
            S.delete([tmp], keep_children=False)
            if r is not None:
                parts.append(r)
        d = S.join("UH1Y_CabinDoor_" + nm, parts)
        f0, f1 = DOOR_FULL_Y
        # piecewise along y: the window keeps its size in the middle of the door, the plain skin
        # fore and aft of it stretches to fill the opening (one door, one window)
        w0, w1 = WIN_Y
        c = 0.5 * (f0 + f1)
        t0, t1 = c - 0.5 * (w1 - w0), c + 0.5 * (w1 - w0)

        def mapy(y):
            if y <= w0:
                return f0 + (y - s0) * (t0 - f0) / (w0 - s0)
            if y >= w1:
                return t1 + (y - w1) * (f1 - t1) / (s1 - w1)
            return t0 + (y - w0)
        for v in d.data.vertices:
            v.co.y = mapy(v.co.y)
            v.co.x += side * 0.03
        S.parent_keep(d, root)
        doors[nm] = d
        info["door_" + nm] = [tuple(round(x, 2) for x in v) for v in S.bbox(d)]
    return doors


def _clips(doors):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # ~330 rpm counter-clockwise from above: the clip is one turn (rotor_cycles_per_second)
    S.clip(S.obj("UH1Y_Rotor_Spin"), "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    S.clip(S.obj("UH1Y_TailRotor_Spin"), "TailRotor_Spin", [(1, 0.0), (61, 5 * 2 * math.pi)], index=0)
    L = DOOR_FULL_Y[1] - DOOR_FULL_Y[0]
    for nm, d in doors.items():
        sg = -1 if nm == "L" else 1
        # frame 1 = closed (slid forward over the opening), frame 61 = open (back over the skin)
        # frame 1 = closed over the opening, frame 61 = open (slid aft, out a little on its rails)
        S.clip(d, "CabinDoor_%s_Open" % nm, [(1, (0, 0, 0)), (14, (sg * 0.25, -0.06, 0)), (61, (sg * 0.25, -L - 0.02, 0))],
               path="location", interp='BEZIER')
    sc.frame_set(1)


def previews(out, info):
    bpy.context.scene.frame_set(61)
    S.preview(out, [("port_open", (-1, 0, 0.05), 35, (-1.0, 1.0, 1.6)), ("stbd_open", (1, 0, 0.05), 35, (1.0, 1.0, 1.6))], dist=7)
    bpy.context.scene.frame_set(1)
    S.preview(out, [("side", (-1.0, 0.0, 0.0), 40, None), ("rside", (1.0, 0.0, 0.0), 40, None),
                    ("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None)], centre=(0, -1.5, 2.0), dist=22)
    S.preview(out, [("port_close", (-1, 0, 0.05), 35, (-1.0, 1.0, 1.6)), ("stbd_close", (1, 0, 0.05), 35, (1.0, 1.0, 1.6))], dist=7)
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, info["pilot_eye"]), ("eye_pilot_l", (-1, 0.5, -0.15), 14, info["pilot_eye"]),
                    ("eye_cab", (0, 1, -0.2), 14, (0, -0.8, 1.9))], dist=1)
    S.preview(out, [("cut_top", (0, 0.001, 1), 35, (0, 1.0, 1.0))], dist=7, hide=("UH1Y_Body", "UH1Y_Markings"))

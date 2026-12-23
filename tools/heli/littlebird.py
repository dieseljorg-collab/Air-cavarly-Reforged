"""AH-6J / MH-6J Little Bird (game ids ah6, mh6; one glb with both fits) from "MH-6 Little Bird
[Low Poly]" by Muhamad Mirza Arrafi
(https://sketchfab.com/3d-models/mh-6-little-bird-low-poly-d7068144bfeb4d91bde5d30755657d97),
CC-BY-4.0.

The import is about 1/3.33 scale, yawed 48 deg and mirrored (its tail rotor is on the right; the
real one is on the left), all in one mesh: mirrored back, turned and scaled to the real 8.33 m
rotor, standing on the ground with its mast 0.07 m ahead of the origin. Split out and animated:
the five-blade main rotor and the tail rotor. The import's own cockpit stays (panel with two
MFDs, seats, consoles); new pilots sit in its seats. The import's weapons are cut off: the game's
AH-6 fit (two M134s on their own barrel nodes, two 7-tube pods, plank, FLIR: LB_AH6) and the MH-6
fit (outboard benches, rear doors: LB_MH6) are our own geometry from the previous Little Bird,
fitted to this hull.
"""
import math

import bpy
from mathutils import Matrix, Vector

import heli_lib as S
import heli_ctl as C
import heli_pit as P

ID = "littlebird"
K = 3.33
ORIGIN_Y = -0.49                        # game y of the import's origin
MAST_Y = 0.07                           # game y of the mast
SRC_GROUND = -0.4668                    # import z of the skid bottoms (before scaling)
ROTOR_Z = 2.32
TR_BOX = ((-0.46, -5.0, 0.8), (-0.06, -3.85, 3.08))
OLD_GLB = "/tmp/sk/old/littlebird.glb"  # git show 5bfd1e3:models/littlebird.glb: our own AH-6 / MH-6 fits
PILOT_SEATS = ((0.37, 0.72, 1.17), (-0.37, 0.72, 1.17))     # pilot right, copilot left (game frame, Blender axes)
# the import's own controls (heli_ctl.deck). It has the starboard collective outboard, on the
# pilot's right: that one moves across to his left, between the seats
CONTROLS = {
    "cyclic": ((-0.08, 0.86, 0.85), (0.08, 1.23, 1.67)),
    "collective": ((0.22, 0.66, 1.04), (0.36, 1.01, 1.42)), "collective_mirror": True, "collective_move": -0.56, "grip_back": 0.05,
    "pedals": (((-0.005, 1.46, 0.90), (0.25, 1.60, 1.17)), ((-0.26, 1.46, 0.90), (-0.01, 1.60, 1.17))),
    "foot": (0.0, 1.50, 1.125),
}


SNAP_OBJECTS = ("LB_Body", "LB_BenchDetails")   # build.py fit pass (the bench rails hung 10 cm off the skin)

def _weapon(c):
    """The import's guns, pods and their beam: outboard of the cabin, above the skids."""
    return abs(c.x) > 0.74 and 0.24 < c.z < 1.45 and -1.2 < c.y < 1.7


def build(src_path, old_glb=None):
    S.reset()
    old = _load_old(old_glb or OLD_GLB)
    M = S.fit_matrix(42.0, K, (0, 0, SRC_GROUND), (0.0, ORIGIN_Y, 0.0), extra=Matrix.Scale(-1, 4, (1, 0, 0)))
    src = S.load_src(src_path, M)
    info = {"K": K}
    root = S.empty("LITTLEBIRD", (0, 0, 0), size=1.0)
    by = {o.name[4:]: o for o in src}
    hull, glass = by["Object_2"], by["Object_3"]
    hull.name, glass.name = "LB_Body", "LB_Glass"
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("LB_Glass", (0.10, 0.13, 0.15), 0.26))
    S.matte([hull])

    def in_box(c, b):
        return all(b[0][i] <= c[i] <= b[1][i] for i in range(3))

    def centre(p):
        return Vector([(p.mn[i] + p.mx[i]) / 2 for i in range(3)])

    def size(p):
        return Vector([p.mx[i] - p.mn[i] for i in range(3)])
    tail = S.mesh_from_parts(hull, lambda p: in_box(centre(p), TR_BOX) and size(p).x < 0.25, "LB_TailRotor")

    def _rotor(p):
        c = centre(p)
        r = math.hypot(c.x, c.y - MAST_Y)
        return c.z > ROTOR_Z and r < 4.3 and (r < 0.9 or size(p).length > 1.0 or r > 3.8)
    rot = S.mesh_from_parts(hull, _rotor, "LB_MainRotor")
    S.delete([S.mesh_from_parts(hull, lambda p: _weapon(centre(p)), "ImportWeapons")], keep_children=False)
    for o in (hull, glass):
        S.parent_keep(o, root)
    vs = S.verts_world(rot)
    near = [v for v in vs if math.hypot(v.x, v.y - MAST_Y) < 0.3]
    hz = 0.5 * (min(v.z for v in near) + max(v.z for v in near))
    info["hub"] = (0.0, MAST_Y, round(hz, 3))
    info["main_r"] = round(max(math.hypot(v.x, v.y - MAST_Y) for v in vs), 2)
    base = S.empty("LB_Rotor", (0, MAST_Y, hz), root, 0.6)
    spin = S.empty("LB_Rotor_Spin", (0, MAST_Y, hz), base, 0.5)
    S.parent_keep(rot, spin)
    tmn, tmx = S.bbox(S.verts_world(tail))
    th = (tmn + tmx) * 0.5
    info["tail_hub"] = tuple(round(x, 3) for x in th)
    info["tail_r"] = round(max(math.hypot(v.y - th.y, v.z - th.z) for v in S.verts_world(tail)), 2)
    tb = S.empty("LB_TailRotor_Hub", th, root, 0.3)
    tspin = S.empty("LB_TailRotor_Spin", th, tb, 0.25)
    S.parent_keep(tail, tspin)
    # the fits from the previous Little Bird (same ground, same canopy)
    for n in ("LB_AH6", "LB_MH6"):
        S.parent_keep(old[n], root)
    # the old fit's grab bars and rail at shoulder height ran 10 cm off this import's skin, across
    # the rear doorways: drop them (the benches keep their straps and frames)
    bd = S.obj("LB_BenchDetails")
    mats = [mt.name if mt else "" for mt in bd.data.materials]
    bars = S.split_faces(bd, lambda c, f: (bd.matrix_world @ c).z > 1.4 and mats[f.material_index] == "LB_Metal", "LB_GrabBars")
    S.delete([bars])
    bn = S.obj("LB_Benches")
    mats = [mt.name if mt else "" for mt in bn.data.materials]
    S.delete([S.split_faces(bn, lambda c, f: (bn.matrix_world @ c).z > 1.2 and mats[f.material_index] == "LB_Metal", "LB_GrabRail")])
    # pilots in the import's seats
    m = P.mats(soviet=False)
    C.deck("LB", root, m, tuple(zip(("LB_Pilot_R", "LB_Pilot_L"), PILOT_SEATS)), CONTROLS)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]) - Vector((0, 0, 0.08)))
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # 492 rpm counter-clockwise from above: the clip is one turn (rotor_cycles_per_second)
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, 2 * math.pi)], index=2)
    S.clip(tspin, "TailRotor_Spin", [(1, 0.0), (61, 6 * 2 * math.pi)], index=0)
    sc.frame_set(1)
    return root, info


def _load_old(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    top = {}
    for o in new:
        if o.name in ("LB_AH6", "LB_MH6"):
            S.parent_keep(o, None)
            top[o.name] = o
    keep = set(top.values())
    for t in top.values():
        keep |= set(t.children_recursive)
    for o in new:
        if o not in keep:
            bpy.data.objects.remove(o, do_unlink=True)
    for o in keep:
        if o.animation_data:
            o.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    return top


def previews(out, info):
    S.preview(out, [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
                    ("side", (-1.0, 0.0, 0.0), 40, None), ("rside", (1.0, 0.0, 0.0), 40, None)], centre=(0, -1.0, 1.4), dist=13)
    S.obj("LB_Pilot_R").hide_render = True
    e = info["pilot_eye"]
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, e), ("eye_pilot_l", (-1, 0.5, -0.15), 14, e)], dist=1)
    S.obj("LB_Pilot_R").hide_render = False
    S.preview(out, [("pit_side", (1, 0.2, 0.1), 30, (0.3, 0.9, 1.1))], dist=4)
    S.obj("LB_AH6").hide_render = True
    for c in S.obj("LB_AH6").children_recursive:
        c.hide_render = True
    S.preview(out, [("mh6_34", (0.75, 1.0, 0.35), 40, None)], centre=(0, -1.0, 1.4), dist=13)

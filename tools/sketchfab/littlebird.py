"""AH-6J / MH-6J Little Bird (game ids ah6, mh6; one glb with both fits) from "MH-6 Little Bird
[Low Poly]" by Muhamad Mirza Arrafi
(https://sketchfab.com/3d-models/mh-6-little-bird-low-poly-d7068144bfeb4d91bde5d30755657d97),
CC-BY-4.0.

The import is about 1/3.33 scale, yawed 48 deg and mirrored (its tail rotor is on the right; the
real one, and the old model's, is on the left), all in one mesh. It is mirrored back, turned,
scaled to the real 8.33 m rotor and stood on the old model's ground with its mast 0.07 m ahead
of the old one, so its canopy sits on the old canopy. The import's own panel, seats and consoles
stay (the old panel's nodes are emptied). Kept from the old model: the pilots,
sticks, levers and pedals, the AH-6 weapons (M134s with spinning barrels, pods, plank, FLIR) and
the MH-6 benches and rear doors, and every clip. The import's own weapons are cut off; its rotors
ride on the old rotor nodes.
"""
import math

import skf_lib as S
from mathutils import Matrix, Vector

K = 3.33
ORIGIN_Y = -0.49                        # game y of the import's origin
MAST_Y = 0.07                           # game y of its mast (where the blades meet; 0.56 ahead of its origin)
SRC_GROUND = -0.4668                    # import z of the skid bottoms (before scaling)
OLD_OUTSIDE = ("LB_Body", "LB_Cowl", "LB_Details", "LB_ExtDetails", "LB_Frames", "LB_Gear", "LB_Glass",
               "LB_Mast", "LB_Tail", "LB_Cockpit")
OLD_PANEL = ("LB_CockpitDetails", "LB_DialFaces", "LB_NeedleBlade_ALT", "LB_NeedleBlade_ASI", "LB_NeedleBlade_RPM",
             "LB_NeedleBlade_TRQ", "LB_NeedleBlade_VSI")
ROTOR_Z = 2.32
TR_BOX = ((-0.46, -5.0, 0.8), (-0.06, -3.85, 3.08))


def _weapon(c):
    """The import's guns, pods and their beam: outboard of the cabin, above the skids."""
    return abs(c.x) > 0.74 and 0.24 < c.z < 1.45 and -1.2 < c.y < 1.7


def build(src_path):
    M = S.fit_matrix(42.0, K, (0, 0, SRC_GROUND), (0.0, ORIGIN_Y, 0.0), extra=Matrix.Scale(-1, 4, (1, 0, 0)))
    src = S.load_src(src_path, M)
    by = {o.name[4:]: o for o in src}
    hull, glass = by["Object_2"], by["Object_3"]
    S.swap_material("mat_1-color_0.023500-0.525500-0.227500.jpg", S.glass_material())

    def in_box(c, b):
        return all(b[0][i] <= c[i] <= b[1][i] for i in range(3))
    tail = S.mesh_from_parts(hull, lambda p: in_box(p.centre(), TR_BOX) and p.size().x < 0.25, "TailRot")
    def _rotor(p):
        c = p.centre()
        r = math.hypot(c.x, c.y - MAST_Y)
        # head, blades (long thin parts) and their tip caps; not the aerials on the cowl and tail cone
        return c.z > ROTOR_Z and r < 4.3 and (r < 0.9 or p.size().length > 1.0 or r > 3.8)
    rot = S.mesh_from_parts(hull, _rotor, "MainRot")
    S.delete([S.mesh_from_parts(hull, lambda p: _weapon(p.centre()), "ImportWeapons")])
    main_hub = S.hub_centre(rot, (0, MAST_Y), 0.3)
    main_hub.x, main_hub.y = 0.0, MAST_Y
    tmn, tmx = S.bbox(S.verts_world(tail))
    tail_hub = (tmn + tmx) * 0.5
    body = S.join("LB_Hull", [hull, glass])
    S.delete([S.obj(n) for n in OLD_OUTSIDE if S.bpy.data.objects.get(n)])
    S.parent_keep(body, S.obj("LITTLEBIRD"))
    # the import has its own panel (two MFDs), seats and consoles: the old panel parts would float
    # in front of it, so their nodes keep only empty meshes (the gauge clips still find them)
    for n in OLD_PANEL:
        S.obj(n).data = S.bpy.data.meshes.new(n + "_none")
    node = S.obj("LB_MainRotor")
    S.delete([c for c in node.children])
    S.replace_mesh(node, rot, pivot=(0.0, MAST_Y, main_hub.z))
    S.replace_mesh(S.obj("LB_TailRotor"), tail, pivot=tail_hub)
    rv = S.verts_world(S.obj("LB_MainRotor"))
    tv = S.verts_world(S.obj("LB_TailRotor"))
    return {"main_hub": tuple(round(x, 3) for x in main_hub), "tail_hub": tuple(round(x, 3) for x in tail_hub),
            "main_r": round(max(math.hypot(v.x, v.y - MAST_Y) for v in rv), 2),
            "tail_r": round(max(math.hypot(v.y - tail_hub.y, v.z - tail_hub.z) for v in tv), 2)}


def previews(out):
    S.preview(out, ["front34", "rear34", "side"], centre=(0, -1.5, 1.4), dist=13)

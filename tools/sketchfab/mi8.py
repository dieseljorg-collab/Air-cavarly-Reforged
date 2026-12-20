"""Mi-8 (game id mi8) from "Mi-8" by tiunov.se (https://sketchfab.com/3d-models/mi-8-5e5e57ef66994c6196a5f5d6b9f50403),
CC-BY-4.0.

The import has its nose at -Y. It is turned round and scaled (0.909) so its main and tail rotor hubs
sit on the old model's (main 0, 0 / tail -12.88 aft), which keeps the game's seats, door guns and
damage zones. Kept from the old model: the cockpit (panel, sticks, levers, pedals, gauges), both
pilots, the door gunners and their DShKs, the cabin benches, the stub outriggers with the UB-32s
(the game hangs the UPK-23 pods on them) and every clip. The import's sliding door rides on the old
door's node.
"""
import skf_lib as S
from mathutils import Vector

SRC_HUB = (-0.16, 1.46, -0.03)        # main hub x, y; z = bottom of the wheels
SRC_TAIL_HUB_Y = 15.63
GAME_TAIL_HUB_Y = -12.88
K = -GAME_TAIL_HUB_Y / (SRC_TAIL_HUB_Y - SRC_HUB[1])

OLD_OUTSIDE = ("Mi8_Body", "Mi8_Gear")


def build(src_path):
    M = S.fit_matrix(180.0, K, SRC_HUB, (0.0, 0.0, 0.0))
    src = S.load_src(src_path, M)
    by = {o.name[4:]: o for o in src}
    rot = S.join("MainRot", [by.pop(n) for n in list(by) if n.startswith("lopocty")])
    tail = S.join("TailRot", [by.pop(n) for n in list(by) if n.startswith("zad.vint")])
    door = S.join("Door", [by.pop(n) for n in list(by) if n.startswith("dver")])
    body = S.join("Mi8_Hull", list(by.values()))
    # the import's glass is black, metallic and clear-coated: from inside it shows as a bright
    # opaque sheet in Godot, so it becomes plain tinted glass
    S.swap_material("Material_2419", S.glass_material())
    main_hub = S.hub_centre(rot, (0, 0), 0.45)
    tvs = S.verts_world(tail)
    tmn, tmx = S.bbox(tvs)
    tail_hub = Vector((0.5 * (tmn.x + tmx.x), 0.5 * (tmn.y + tmx.y), 0.5 * (tmn.z + tmx.z)))
    pit_cut = S.strip_inside(body, ((-1.0, 3.6, 0.75), (1.0, 6.2, 2.45)))
    S.delete([S.obj(n) for n in OLD_OUTSIDE])
    root = S.obj("Mi8_Gunship")
    S.parent_keep(body, root)
    S.replace_mesh(S.obj("Mi8_MainRotor"), rot, pivot=(0.0, 0.0, main_hub.z))
    S.replace_mesh(S.obj("Mi8_TailRotor"), tail, pivot=tail_hub)
    S.replace_mesh(S.obj("Mi8_CabinDoor_L"), door)
    for n in ("Mi8_CabinDoor_R", "Mi8_RearDoor_L", "Mi8_RearDoor_R"):
        S.obj(n).data = S.bpy.data.meshes.new(n + "_none")
    rv = S.verts_world(S.obj("Mi8_MainRotor"))
    import math
    return {"K": round(K, 4), "main_hub": tuple(round(x, 3) for x in main_hub), "tail_hub": tuple(round(x, 3) for x in tail_hub),
            "main_r": round(max(math.hypot(v.x, v.y) for v in rv), 2),
            "tail_r": round(max(math.hypot(v.y - tail_hub.y, v.z - tail_hub.z) for v in tvs), 2), "pit_faces_cut": pit_cut}


def previews(out):
    S.preview(out, ["front34", "rear34", "side"], centre=(0, -3, 2.2), dist=26)

"""UH-1Y Venom (game id uh1y) from "USMC UH-1Y Venom" by 42manako
(https://sketchfab.com/3d-models/usmc-uh-1y-venom-6a3faf6814244239929097cbebdedfe8), CC-BY-4.0.

The import is nose +Y, Z up, in inches-ish units: scaled 0.232 so main-to-tail-rotor is the old
model's 8.8 m, the skids on the ground and the main hub on the Z axis. Kept from the old model: the
cockpit (UH1Y_Pit with its sticks and levers), both pilots, the gunner mounts, the rocket muzzles
and every clip. The import's cabin doors are modelled open, so the old door meshes go.
"""
import math

import skf_lib as S
from mathutils import Matrix, Vector

K = 0.232
SRC_GROUND = -4.13


def _is_main(p):
    c = p.centre()
    return p.mn[2] > 11.3 and c.y > -12.0


def _is_tail(p):
    c = p.centre()
    return p.mx[0] < -1.35 and c.y < -31.0 and p.mn[2] > 9.0


KEEP_PREFIX = ("UH1Y_Pit", "UH1Y_Pilot_", "UH1Y_Collective", "UH1Y_Cyclic", "UH1Y_Pedal", "Gunner", "Rocket",
               "UH1Y_MainRotor", "UH1Y_TailRotor", "UH1Y_CabinDoor_", "UH1Y_PilotDoor_", "UH1Y_Cabin_Interior",
               "UH1Y_Pod_", "UH1Y_Pylon_")   # the import has no weapons: the old LAU-68 pods stay


def build(src_path):
    M = S.fit_matrix(0.0, K, (0.0, 0.0, SRC_GROUND), (0.0, 0.0, 0.0))
    # split in the import frame first (the tests are in its units), then move into the game frame
    src = S.load_src(src_path, Matrix.Identity(4))
    big = next(o for o in src if "Tex_0018" in o.name)
    main = S.mesh_from_parts(big, _is_main, "MainRot")
    tail = S.mesh_from_parts(big, _is_tail, "TailRot")
    body = S.join("UH1Y_Shell", [o for o in src if o not in (main, tail)])
    for o in (main, tail, body):
        o.data.transform(M)
    hub = S.hub_centre(main, (0.0, 0.0), 0.6)
    shift = Matrix.Translation(Vector((-hub.x, -hub.y, 0.0)))
    for o in (main, tail, body):
        o.data.transform(shift)
    hub = S.hub_centre(main, (0.0, 0.0), 0.5)
    tmn, tmx = S.bbox(tail)
    tail_hub = Vector((tmx.x - 0.1, 0.5 * (tmn.y + tmx.y), 0.5 * (tmn.z + tmx.z)))
    pit_cut = S.strip_inside(body, ((-1.0, 2.2, 0.75), (1.0, 4.4, 2.4)))
    # out with the old outside
    root = S.obj("UH1Y")
    for o in list(S.bpy.data.objects):
        if o.parent == root and o.name.startswith("UH1Y_") and not o.name.startswith(KEEP_PREFIX):
            S.delete([o])
    for n in ("UH1Y_CabinDoor_L", "UH1Y_CabinDoor_R", "UH1Y_PilotDoor_L", "UH1Y_PilotDoor_R", "UH1Y_Cabin_Interior"):
        o = S.obj(n)
        for c in list(o.children):
            S.delete([c], keep_children=False)
        o.data = S.bpy.data.meshes.new(n + "_none")
    S.parent_keep(body, root)
    # rotors on the old spin nodes (the main rotor node turns the blades with it)
    for spin, new, pivot in ((S.obj("UH1Y_MainRotor"), main, Vector((0.0, 0.0, hub.z))), (S.obj("UH1Y_TailRotor"), tail, tail_hub)):
        for c in list(spin.children):
            S.delete([c], keep_children=False)
        S.bpy.context.view_layer.update()
        d = pivot - spin.matrix_world.translation
        spin.location = spin.location + d
        S.bpy.context.view_layer.update()
        S.put_under(new, spin)
    mv = S.verts_world(S.obj("MainRot"))
    tv = S.verts_world(S.obj("TailRot"))
    return {"hub": tuple(round(x, 3) for x in hub), "tail_hub": tuple(round(x, 3) for x in tail_hub),
            "main_r": round(max(math.hypot(v.x, v.y) for v in mv), 2),
            "tail_r": round(max(math.hypot(v.y - tail_hub.y, v.z - tail_hub.z) for v in tv), 2), "pit_faces_cut": pit_cut}


def previews(out):
    S.preview(out, ["front34", "rear34", "side"], centre=(0, -2, 2.0), dist=20)

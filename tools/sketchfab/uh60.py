"""UH-60 Black Hawk (game id uh60, the default aircraft) from "Sikorsky UH-60M Blackhawk" by Muhamad
Mirza Arrafi (https://sketchfab.com/3d-models/sikorsky-uh-60m-blackhawk-12b4e525676a49678ac3006b360c8750),
CC-BY-4.0.

The import is about 1/7.6 scale with its nose at -Y. It is turned round and scaled so its main and
tail rotor hubs sit 10.0 m apart like the old model's. Its fuselage rides 0.38 m higher on its
wheels than the old one, so it is lowered by that much (cabin floor, windows and doors line up with
the old cabin, crew and door guns) and its landing gear is pulled up by the same amount. Its main
blades are a little short for that fuselage, so they are stretched to the real 8.18 m. The ESSS
stub wings and tanks are left off (they sat in the door guns' line of fire).

Kept from the old model: the cockpit, cabin (floor, seats, fittings), crew, door guns and every
clip. The import's blades ride on the old blade nodes (they still pitch with the collective), its
tail rotor on the old tail rotor nodes, its cabin and cockpit doors (cut out of its skin) on the
old door nodes.
"""
import math

import skf_lib as S
from mathutils import Vector

K = 6.5 * 10.0 / 8.56
DZ = 0.38                                      # the import's fuselage sits this much higher
SRC_HUB = (0.0, -1.55 / 6.5, -2.16 / 6.5)      # import frame: hub x, y; z = wheel bottoms
OLD_OUTSIDE = ("Fuselage", "PanelLines", "Details", "Engines", "Exhausts", "Fairing_Transmission", "Gear_Main",
               "Tyres", "Glass", "Mast", "TailPylon", "Cover_Driveshaft")
EMPTY = ("Swashplate", "Swashplate_Rot", "CabinDoorHandleIn_L", "CabinDoorHandle_L", "DoorGlass_CabinDoor_L",
         "CabinDoorHandleIn_R", "CabinDoorHandle_R", "DoorGlass_CabinDoor_R", "CockpitDoorHandleIn_L",
         "CockpitDoorHandle_L", "DoorGlass_CockpitDoor_L", "CockpitDoorHandleIn_R", "CockpitDoorHandle_R",
         "DoorGlass_CockpitDoor_R")
DROP = ("Object_7", "Object_11")              # its cockpit panel and consoles
MAIN_R = 8.18
# door cut boxes (side, then |x| from, y, z ranges), game frame after lowering
CABIN_DOOR = ((0.80, 1.40), (-0.80, 1.02), (0.60, 2.08))
COCKPIT_DOOR = ((0.80, 1.40), (2.45, 3.62), (0.62, 2.05))
COCKPIT_HINGE = (1.11, 3.62, 1.10)


def _in(c, box):
    return all(box[i][0] <= c[i] <= box[i][1] for i in range(3))


def build(src_path):
    M = S.fit_matrix(180.0, K, SRC_HUB, (0.0, 0.0, -DZ))
    src = S.load_src(src_path, M)
    S.name_glass("mat_6-default-grey.jpg", "mat_7-default-grey.jpg")
    by = {o.name[4:]: o for o in src}
    S.delete([by.pop(n) for n in DROP])
    blades_src = by["Object_6"]
    # main rotor: blades (Object_6) and head (Object_2, which also holds its two pilots: they go)
    rot = S.mesh_from_parts(blades_src, lambda p: p.centre().z > 2.95 and p.centre().y > -6.0, "MainRot")
    head_src = S.mesh_from_parts(by["Object_2"], lambda p: p.centre().z > 2.5 and p.centre().xy.length < 1.3, "HeadSrc")
    S.delete([by.pop("Object_2")])
    rot = S.join("MainRot", [rot, head_src])
    tr_c = Vector((0.27 * K / 6.5, -7.01 * K / 6.5, 1.05 * K / 6.5 + 2.16 * K / 6.5 - DZ))
    tr_c.y -= 1.55 * K / 6.5
    tail = S.mesh_from_parts(blades_src, lambda p: (p.centre() - tr_c).length < 1.5, "TailRot")
    # gear up by DZ (main gear under the sponsons, tail wheel under the boom)
    hull = S.join("UH60_Hull", list(by.values()))
    gear = S.mesh_from_parts(hull, lambda p: (0.8 <= p.mn[1] and p.mx[1] <= 2.05 and p.mx[2] < 0.90 - DZ)
                             or (-7.9 <= p.mn[1] and p.mx[1] <= -6.9 and p.mx[2] < 0.98 - DZ), "Gear")
    gear.data.transform(S.Matrix.Translation((0, 0, DZ)))
    # no ESSS (wings, pylons, tanks)
    S.delete([S.mesh_from_parts(hull, lambda p: abs(p.centre().x) > 1.6 and p.centre().z > 0.9
                                and -2.5 < p.centre().y < 3.0, "ESSS")])
    hull = S.join("UH60_Hull", [hull, gear])
    # the import's own cabin and cockpit insides go; skin and glass stay
    cut = S.strip_inside(hull, ((-0.98, -1.5, 0.55), (0.98, 2.4, 2.1)))
    cut += S.strip_inside(hull, ((-1.0, 2.3, 0.55), (1.0, 4.4, 2.25)))
    doors = {}
    for side, sx in (("L", -1), ("R", 1)):
        for name, box in (("CabinDoor", CABIN_DOOR), ("CockpitDoor", COCKPIT_DOOR)):
            b = ((box[0][0], box[0][1]), box[1], box[2])
            doors[name + "_" + side] = S.split_faces(  # noqa: B023
                hull, lambda c, f, b=b, sx=sx: c.x * sx > 0 and _in((abs(c.x), c.y, c.z), b), name + side)
    # rotor head and blades
    ring = [v.z for v in S.verts_world(rot) if 1.0 < math.hypot(v.x, v.y) < 2.0]
    hub_z = sum(ring) / len(ring)          # blade roots
    head, blades = S.split_rotor(rot, (0, 0, hub_z), (0, 0, 1), 4, ["B0", "B1", "B2", "B3"], "Head", 1.2)
    stretch = None
    for b in blades:
        vs = S.verts_world(b)
        r = max(math.hypot(v.x, v.y) for v in vs)
        stretch = MAIN_R / r
        for v in b.data.vertices:
            v.co.x *= stretch
            v.co.y *= stretch
    S.delete([S.obj(n) for n in OLD_OUTSIDE])
    root = S.obj("BlackHawk_Root")
    S.parent_keep(hull, root)
    for n in EMPTY:
        S.obj(n).data = S.bpy.data.meshes.new(n + "_none")
    rotor = S.obj("Rotor")
    S.replace_mesh(rotor, head, pivot=(0.0, 0.0, hub_z))
    S.bpy.context.view_layer.update()
    old_dirs = {n: S.obj(n).matrix_world.to_3x3() @ Vector((1, 0, 0)) for n in ("Blade_1", "Blade_2", "Blade_3", "Blade_4")}
    for b in blades:
        mn, mx = S.bbox(S.verts_world(b))
        d = Vector(((mn.x + mx.x) / 2, (mn.y + mx.y) / 2, 0)).normalized()
        best = max(old_dirs, key=lambda n: old_dirs[n].dot(d))
        old_dirs.pop(best)
        S.replace_mesh(S.obj(best), b)
    blur = S.obj("RotorBlur")
    blur.location.z += hub_z - blur.matrix_world.translation.z
    # tail rotor: hub on TailRotor, blades on TailBlade_1..4 (they keep their pitch clip)
    tmn, tmx = S.bbox(S.verts_world(tail))
    tr_hub = (tmn + tmx) * 0.5
    S.bpy.context.view_layer.update()
    tnode = S.obj("TailRotor")
    axis = tnode.matrix_world.to_3x3() @ Vector((0, 1, 0))
    thead, tblades = S.split_rotor(tail, tr_hub, axis, 4, ["T0", "T1", "T2", "T3"], "THead", 0.25)
    S.replace_mesh(tnode, thead, pivot=tr_hub)
    S.bpy.context.view_layer.update()
    old_t = {}
    for n in ("TailBlade_1", "TailBlade_2", "TailBlade_3", "TailBlade_4"):
        mn, mx = S.bbox(S.verts_world(S.obj(n)))
        old_t[n] = ((mn + mx) * 0.5 - tr_hub).normalized()
    for b in tblades:
        mn, mx = S.bbox(S.verts_world(b))
        d = ((mn + mx) * 0.5 - tr_hub).normalized()
        best = max(old_t, key=lambda n: old_t[n].dot(d))
        old_t.pop(best)
        S.replace_mesh(S.obj(best), b)
    # doors
    for side, sx in (("L", -1), ("R", 1)):
        S.replace_mesh(S.obj("CabinDoor_" + side), doors["CabinDoor_" + side])
        h = COCKPIT_HINGE
        S.replace_mesh(S.obj("CockpitDoor_" + side), doors["CockpitDoor_" + side], pivot=(h[0] * sx, h[1], h[2]))
    tv = [v for n in ("TailBlade_1", "TailBlade_2", "TailBlade_3", "TailBlade_4") for v in S.verts_world(S.obj(n))]
    return {"K": round(K, 4), "hub_z": round(hub_z, 3), "blade_stretch": round(stretch, 3),
            "tail_hub": tuple(round(x, 3) for x in tr_hub),
            "tail_r": round(max((v - tr_hub).length for v in tv), 2), "inside_faces_cut": cut}


def previews(out):
    S.preview(out, ["front34", "rear34", "side"], centre=(0, -3, 2.0), dist=26)

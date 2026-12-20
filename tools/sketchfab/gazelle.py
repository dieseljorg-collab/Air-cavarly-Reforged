"""SA.342M Gazelle (game ids gazelle, gazelle_dg) from "SA.342M Gazelle" by Jeyhun1985
(https://sketchfab.com/3d-models/sa342m-gazelle-275dc9a3b55d4996a1077aa1fb747034), CC-BY-4.0.

The import has its nose at -Y and is full size. It is turned round and stood on the old model's
ground (skids at z 0, the main rotor mast on x 0, y 0). Kept from the old model: the cockpit
(panel, gauges, sticks, levers, pedals, bench), both pilots, the door-gun fit, the M621 cannon,
the SNEB pod, the HOT launcher and every clip. The import's doors ride on the old door nodes
(hinges moved to the new doors' front edges) and its rotors on the old rotor nodes.
"""
import math

import skf_lib as S
from mathutils import Vector

K = 1.0
SRC_HUB = (0.0, -0.115, -0.94)        # main hub x, y (turned frame); z = bottom of the skids
OLD_OUTSIDE = ("Gz_Body", "Gz_Canopy", "Gz_Details", "Gz_Engine", "Gz_Frames", "Gz_Skids", "Gz_Tail")
# the import's own weapons (HOT tubes, rails, outriggers) and cockpit (seats, console)
DROP = ("Object_5", "Object_7", "Object_8", "Object_15", "Object_11", "Object_18")
DOOR_SPLIT_Y = 0.76                   # pilot doors ahead, rear doors behind
PILOT_HINGE = (0.65, 1.73, 1.10)      # front edge of the pilot door at mid height (port: -x)
REAR_HINGE = (0.67, 0.86, 1.10)


def build(src_path):
    M = S.fit_matrix(180.0, K, SRC_HUB, (0.0, 0.0, 0.0))
    src = S.load_src(src_path, M)
    S.name_glass("b4870e69-7ba8-487f-8591-10d5f1019652")
    by = {o.name[4:]: o for o in src}
    S.delete([by.pop(n) for n in DROP])
    # rotors: blades (Object_2) + hub and fenestron blades (Object_16)
    tail = S.mesh_from_parts(by["Object_16"], lambda p: p.centre().y < -4.0, "TailRot")
    rot = S.join("MainRot", [by.pop("Object_2"), by.pop("Object_16")])
    main_hub = S.hub_centre(rot, (0, 0), 0.35)
    tmn, tmx = S.bbox(S.verts_world(tail))
    tail_hub = (tmn + tmx) * 0.5
    # doors: frames (Object_9) and their panes, cut out of the canopy glass (Object_14)
    panes = S.mesh_from_parts(by["Object_14"], lambda p: min(abs(p.mn[0]), abs(p.mx[0])) > 0.5
                              and p.mn[1] > 0.25 and p.mx[1] < 1.85, "Panes")
    doors = S.join("Doors", [by.pop("Object_9"), panes])
    out = {}
    for side, sx in (("L", -1), ("R", 1)):
        for kind, test in (("Pilot", lambda c: c.y > DOOR_SPLIT_Y), ("Rear", lambda c: c.y <= DOOR_SPLIT_Y)):
            out[kind + side] = S.mesh_from_parts(doors, lambda p, sx=sx, test=test: p.centre().x * sx > 0
                                                 and test(p.centre()), "Door" + kind + side)
    body = S.join("Gz_Hull", list(by.values()) + [doors])
    pit_cut = S.strip_inside(body, ((-0.62, -0.2, 0.35), (0.62, 2.6, 1.75)))
    S.delete([S.obj(n) for n in OLD_OUTSIDE])
    root = S.obj("GAZELLE")
    S.parent_keep(body, root)
    S.replace_mesh(S.obj("Gz_MainRotor"), rot, pivot=(0.0, 0.0, main_hub.z))
    S.replace_mesh(S.obj("Gz_Fenestron"), tail, pivot=tail_hub)
    for side, sx in (("L", -1), ("R", 1)):
        for kind, h in (("Pilot", PILOT_HINGE), ("Rear", REAR_HINGE)):
            node = S.obj("Gz_%sDoor_%s" % (kind, side))
            S.replace_mesh(node, out[kind + side], pivot=(h[0] * sx, h[1], h[2]))
            for c in ("Frame", "Glass"):
                ch = S.obj("Gz_%sDoor_%s_%s" % (kind, side, c))
                ch.data = S.bpy.data.meshes.new(ch.name + "_none")
    rv = S.verts_world(S.obj("Gz_MainRotor"))
    tv = S.verts_world(S.obj("Gz_Fenestron"))
    return {"main_hub": tuple(round(x, 3) for x in main_hub), "tail_hub": tuple(round(x, 3) for x in tail_hub),
            "main_r": round(max(math.hypot(v.x, v.y) for v in rv), 2),
            "tail_r": round(max(math.hypot(v.y - tail_hub.y, v.z - tail_hub.z) for v in tv), 2),
            "pit_faces_cut": pit_cut}


def previews(out):
    S.preview(out, ["front34", "rear34", "side"], centre=(0, -2, 1.4), dist=16)

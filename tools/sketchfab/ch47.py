"""CH-47D Chinook from "Boeing CH-47 Chinook Military Transport Aircraft" by Muhamad Mirza Arrafi
(https://sketchfab.com/3d-models/boeing-ch-47-chinook-military-transport-aircraft-cdac73e931f6482e86960a326fef73bf),
CC-BY-4.0.

The import has its nose at -Y, ~1/12.8 scale, the ramp lowered ~11 deg and its own cabin (troop
seats along both walls). It is turned round and scaled so its two hubs sit on the old model's
(fwd 0, 5.77 / aft 0, -6.13), which keeps the game's seats, contacts and damage zones. Kept from
the old model: the cockpit (CH47_Pit with its animated sticks and levers), both pilots, the gun
mounts, the cargo door and every clip. The ramp is cut out, turned shut and hung on CH47_Ramp.
"""
import math

import skf_lib as S
from mathutils import Vector

# measured on the import (its frame: nose -Y, Z up)
SRC_FWD_HUB = (0.5, -84.4, 0.94)       # x, y of the forward hub; z = bottom of the tyres
SRC_AFT_HUB_Y = 68.3
GAME_FWD_HUB = Vector((0.0, 5.77, 4.58))
GAME_AFT_HUB = Vector((0.0, -6.13, 5.56))
K = (GAME_FWD_HUB.y - GAME_AFT_HUB.y) / (SRC_AFT_HUB_Y - SRC_FWD_HUB[1])

# the ramp (game frame): hinge line across the cabin floor, lowered this far in the import
RAMP_HINGE = Vector((0.0, -4.58, 0.80))
RAMP_DOWN_DEG = 11.0
RAMP_SHUT_DEG = 20.5                   # the old model's shut ramp slopes up aft this much

OLD_OUTSIDE = ("CH47_AftPylon", "CH47_AftShoulder", "CH47_Cabin_Interior", "CH47_Detail",
               "CH47_Engine_L", "CH47_Engine_R", "CH47_Frame", "CH47_FwdPylon", "CH47_Gear_L",
               "CH47_Gear_R", "CH47_Hull", "CH47_Mark", "CH47_Pod_L", "CH47_Pod_R", "CH47_Tunnel",
               "CH47_Light_Beacon", "CH47_Light_Green", "CH47_Light_Red", "CH47_Light_Tail",
               "CH47_RotorA_Shaft", "CH47_RotorA_Swash", "CH47_RotorF_Shaft", "CH47_RotorF_Swash")


def _ramp_face(c, f):
    if abs(c.x) > 1.40 or c.y > RAMP_HINGE.y + 0.03 or c.y < -6.85:
        return False
    # under the line from the hinge down to the lip
    top = RAMP_HINGE.z + 0.06 - math.tan(math.radians(RAMP_DOWN_DEG)) * (RAMP_HINGE.y - c.y)
    return c.z < top


def _toe_face(c, f):
    return abs(c.x) < 0.85 and c.y < -6.70 and c.z < 0.45


def build(src_path):
    M = S.fit_matrix(180.0, K, SRC_FWD_HUB, (0.0, GAME_FWD_HUB.y, 0.0))
    src = S.load_src(src_path, M)
    S.name_glass("13___Default")
    by = {o.name: o for o in src}
    # rotors: Object_6 (blades) + Object_9 (hub) forward, Object_7 + Object_8 aft
    rot_f = S.join("RotF", [by.pop("SRC_Object_6"), by.pop("SRC_Object_9")])
    rot_a = S.join("RotA", [by.pop("SRC_Object_7"), by.pop("SRC_Object_8")])
    hub_f = S.hub_centre(rot_f, GAME_FWD_HUB, 0.6)
    hub_a = S.hub_centre(rot_a, GAME_AFT_HUB, 0.6)
    body = S.join("CH47_Body", list(by.values()))
    # the import's own cockpit goes (ours, CH47_Pit, stays): panels, seats, consoles, floor
    info_pit = S.strip_inside(body, ((-1.25, 5.25, 0.9), (1.25, 7.6, 3.4)))
    # the ramp and its toe plates
    toes = S.split_faces(body, _toe_face, "CH47_RampToes")
    ramp = S.split_faces(body, _ramp_face, "CH47_RampSkin")
    S.rotate_mesh(ramp, RAMP_HINGE, (1, 0, 0), -(RAMP_DOWN_DEG + RAMP_SHUT_DEG))
    if toes:
        S.delete([toes])            # the extensions stow on the ramp; left off
    # out with the old outside
    S.delete([S.obj(n) for n in OLD_OUTSIDE] + [o for o in S.bpy.data.objects if o.name.startswith("CH47_Glass_")
                                                  and o.parent is not None and o.parent.name == "CH47"])
    for n in ("CH47_Ramp", "CH47_CrewDoorUp", "CH47_CrewDoorLow", "CH47_GunWindow"):
        o = S.obj(n)
        for c in list(o.children):
            S.delete([c])
    # the ramp's animated node keeps its clip; its old mesh goes, ours hangs under it
    old_ramp = S.obj("CH47_Ramp")
    old_ramp.data = ramp.data
    S.bpy.context.view_layer.update()
    ramp.data.transform(old_ramp.matrix_world.inverted())
    S.delete([ramp], keep_children=False)
    root = S.obj("CH47")
    S.parent_keep(body, root)
    # rotors: blades on the old spin nodes (names kept for the rotor-strike stubs)
    info = {"pit_faces_cut": info_pit, "K": K, "hub_f": tuple(round(x, 3) for x in hub_f), "hub_a": tuple(round(x, 3) for x in hub_a)}
    for tag, rot, hub in (("F", rot_f, hub_f), ("A", rot_a, hub_a)):
        spin = S.obj("CH47_Rotor%s_Spin" % tag)
        for n in ["Blade%s_%d" % (tag, i) for i in (1, 2, 3)] + ["CH47_Rotor%s_%s" % (tag, p) for p in ("HubBits0", "HubBits1", "HubBits2", "HubCap", "HubNut")]:
            S.delete([S.obj(n)])
        base = S.obj("CH47_Rotor%s" % tag)
        S.bpy.context.view_layer.update()
        # move the rotor's base node onto the new hub (its clip only turns the spin node)
        base.location = base.location + (hub - base.matrix_world.translation)
        S.bpy.context.view_layer.update()
        hubm, blades = S.split_rotor(rot, hub, (0, 0, 1), 3, ["Blade%s_%d" % (tag, i) for i in (1, 2, 3)],
                                     "CH47_Rotor%s_Hub" % tag, 0.9)
        for b in blades:
            S.solidify(b, 0.03)
            S.put_under(b, spin)
        if hubm:
            S.put_under(hubm, spin)
    return info


def previews(out):
    S.preview(out, ["front34", "rear34", "side", "top"], centre=(0, 0, 2.6), dist=30)
    S.preview(out, [("nose", (0.6, 1, 0.25), 30, (0, 6.3, 2.2))], dist=6)
    S.preview(out, [("eye_pit", (0, 1, -0.15), 18, (0.55, 6.06, 2.67)),
                    ("eye_cabin", (0, -1, -0.12), 16, (0, 3.5, 2.0)),
                    ("ramp", (-0.7, -1, 0.2), 30, (0, -6, 1.6))], dist=9)

"""The A-10A that flies, for the player and the computer: the outside of our own A-10 (tools/a10/ext/) with landing gear
that folds by the clip Gear_Up, bombs that drop one by one, and moving flaps, ailerons, speed brakes, elevators,
rudders and canopy. What stands round the pilot is in its own pieces, because the cockpit model takes its place."""
import math

import jet_lib as L
from jet_lib import K, S, W, bpy

from mathutils import Vector

import a10_ext as E
import a10_hull as H

J = L.Jet("A10", H.F)
MOVES = ("gear_L", "gear_R", "gear_N", "noseg_door")
RACKS = {4: ((0, -.325), (-1, -.085), (1, -.085)), 8: ((0, -.325), (-1, -.085), (1, -.085)), 5: ((0, -.15),), 7: ((0, -.15),)}


def swing(b, name, key, p, q, deg, rise=0.0):
    """Turns `key` about the line p-q; `rise` lifts the hinge meanwhile, so that nothing hangs out of a shallow well."""
    fr = H.hinge_frame(name + "_Hinge", p, q, b.root)
    if rise:
        fr = J._pivot(name + "_Rise", fr.matrix_world.translation, fr)
        S.clip(fr, "Gear_Up", [(1, 0.0), (45, rise), (61, rise)], path="location", index=2, interp='LINEAR')
    pv = J._pivot(name, fr.matrix_world.translation, fr)
    K.join(b, name + "_Mesh", key, pv)
    S.clip(pv, "Gear_Up", [(1, 0.0), (45, math.radians(deg)), (61, math.radians(deg))], index=0, interp='LINEAR')


FRONT = ("front", "frontdecal", "wind", "gun", "aar")


def turn(b, name, key, p, q, clip, keys, root):
    """`key` turned by a clip about the line p-q. Degrees: + trailing edge down, right on a rudder. Returns its node."""
    fr = H.hinge_frame(name + "_Hinge", p, q, root)
    x = (q - p).normalized().x
    way = -1 if x < -.5 else 1
    pv = J._pivot(name, fr.matrix_world.translation, fr)
    for i, k in enumerate(key if isinstance(key, tuple) else (key,)):
        K.join(b, name + "_Mesh" + (str(i) if i else ""), (k,), pv)
    S.clip(pv, clip, [(f, math.radians(d * way)) for f, d in keys], index=0, interp='LINEAR')
    return pv


def surfaces(b):
    """The clips as on the C-130: Aileron, Elevator and Rudder stand in the middle at rest (1 stick left, forward, left
    pedal; 61 right, back, right). Flaps_Down, SpeedBrake and Canopy_Open go from shut to open."""
    root, h = b.root, b.hinges
    for sd, nm in ((1, "L"), (-1, "R")):
        for k in "12":
            turn(b, "A10_Flap%s_%s" % (k, nm), "flap%s_%s" % (k, nm), *h["flap%s_%s" % (k, nm)], "Flaps_Down", [(1, 0), (61, 20)], root)
        mid = turn(b, "A10_Aileron_" + nm, "ail_mid_" + nm, *h["ail_mid_" + nm], "Aileron", [(1, -20 * sd), (31, 0), (61, 20 * sd)], root)
        for half, d in (("up", -80), ("low", 80)):
            turn(b, "A10_Brake_%s_%s" % (half, nm), "ail_%s_%s" % (half, nm), *h["ail_%s_%s" % (half, nm)], "SpeedBrake", [(1, 0), (61, d)], mid)
        turn(b, "A10_Elevator_" + nm, "ele_" + nm, *h["ele_" + nm], "Elevator", [(1, 10), (31, 0), (61, -25)], root)
        turn(b, "A10_Rudder_" + nm, "rud_" + nm, *h["rud_" + nm], "Rudder", [(1, -25), (31, 0), (61, 25)], root)
    c = H.D(*H.HINGE, 0)
    turn(b, "A10_Canopy", ("canopy", "canopyglass"), c, c + Vector((1, 0, 0)), "Canopy_Open", [(1, 0), (61, 48)], root)


def assemble(b):
    root = b.root
    b.loads, n = [], 0
    for st, places in RACKS.items():
        obs = b.nodes.pop("store_%d" % st)
        k = len(obs) // len(places)
        assert k * len(places) == len(obs)
        c = b.stores[st]
        for i, (q, dy) in enumerate(places):
            n += 1
            at = c + H.F.dir(0, dy + .15, q * .235)
            key = "bomb_%d" % n
            b.nodes[key] = obs[i * k:(i + 1) * k]
            e = S.empty("A10_Bomb_%d" % n, at, root, .2)
            K.join(b, "A10_Bomb_%d_Mesh" % n, (key,), e)
            b.loads.append(("Bomb_%d" % n, at))
    # what leaves its rail: two Mavericks, two Sidewinders side by side
    for st, names, gap in ((3, ("Maverick_1",), 0), (9, ("Maverick_2",), 0), (11, ("Missile_1", "Missile_2"), .26)):
        obs = b.nodes.pop("store_%d" % st)
        k = len(obs) // len(names)
        for i, nm in enumerate(names):
            at = b.stores[st] + H.F.dir(0, -.05, (i * 2 - 1) * gap)
            b.nodes["bomb_" + nm] = obs[i * k:(i + 1) * k]
            e = S.empty("A10_" + nm, at, root, .2)
            K.join(b, "A10_%s_Mesh" % nm, ("bomb_" + nm,), e)
            b.loads.append((nm, at))
    for nm in "LRN":
        p, q = b.hinges["gear_" + nm]
        swing(b, "A10_Gear_" + nm, ("leg_" + nm, "wheel_" + nm), p, q, 97 if nm == "N" else 84, .30 if nm == "N" else 0.0)
    p, q = b.hinges["noseg_door"]
    swing(b, "A10_NoseDoor", ("noseg_door",), p, q, -80)
    for o in b.nodes.pop("ladder"):
        bpy.data.objects.remove(o)
    surfaces(b)
    apart = FRONT + ("windglass", "canopy", "canopyglass", "pit", "pilot", "seat")
    still = [k for k in b.nodes if b.nodes[k] and k not in apart and not k.startswith(("leg_", "wheel_", "bomb_", "noseg", "flap", "ail_", "ele_", "rud_"))]
    K.join(b, "A10_Body", still, root)
    K.join(b, "A10_Front", FRONT, root)
    K.join(b, "A10_Glass", ("windglass",), root)
    K.join(b, "A10_Pit", ("pit",), root)
    K.join(b, "A10_Pilot", ("pilot",), root)
    K.join(b, "A10_Seats", ("seat",), root)
    b.mat = K.finish_paint(b.atlas, root, "A10_Paint")
    L.polish.right_way_out(root)
    L.polish.shade_corners(root, skip=("Glass", "Bomb", "Maverick", "Missile"))
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, 61
    bpy.context.scene.frame_set(1)


def build():
    E.assemble = assemble
    return E.build()


SHEETS = {}
SHADE = .62
VIEWS = {k: (lambda v: lambda b: v(b)[:3])(v) for k, v in E.VIEWS.items()}
VIEWS["up"] = lambda b: ((-8, 11, .4), (0, .5, 2.0), 38, 61)
VIEWS["moved"] = lambda b: ((-10.5, -13, 5), (0, -1.5, 2.0), 42, 61)
VIEWS["moved2"] = lambda b: ((-8, 13, 5), (0, 2.5, 2.0), 42, 61)
VIEWS["upn"] = lambda b: ((-3.0, 9.0, .5), (0, 5.4, 1.6), 45, 61)


def report(b):
    g, D = L.godot, H.D
    print("LOADS", [(n, g(p)) for n, p in b.loads], "GUN", g(b.gun_c), "WHEELS", g(D(3.20, 0, .34)), g(D(8.73, 0, 2.735)), "NOSE", g(D(0, 1.7, 0)), "TIP", H.wsec(8.3), "EYE", g(D(3.62, 3.262, 0)), "ENG", g(b.eng_c["R"][0]))

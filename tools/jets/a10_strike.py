"""The A-10A as the computer flies it: the outside of our own A-10 (tools/a10/ext/) with everything that stands still in
one piece, landing gear that folds by the clip Gear_Up and bombs that drop one by one."""
import math

import jet_lib as L
from jet_lib import K, S, W, bpy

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
    for nm in "LRN":
        p, q = b.hinges["gear_" + nm]
        swing(b, "A10_Gear_" + nm, ("leg_" + nm, "wheel_" + nm), p, q, 97 if nm == "N" else 84, .30 if nm == "N" else 0.0)
    p, q = b.hinges["noseg_door"]
    swing(b, "A10_NoseDoor", ("noseg_door",), p, q, -80)
    for o in b.nodes.pop("ladder"):
        bpy.data.objects.remove(o)
    still = [k for k in b.nodes if b.nodes[k] and k not in ("windglass", "canopyglass", "pit", "pilot") and not k.startswith(("leg_", "wheel_", "bomb_", "noseg"))]
    K.join(b, "A10_Body", still, root)
    K.join(b, "A10_Glass", ("windglass", "canopyglass"), root)
    K.join(b, "A10_Pit", ("pit",), root)
    K.join(b, "A10_Pilot", ("pilot",), root)
    b.mat = K.finish_paint(b.atlas, root, "A10_Paint")
    bpy.context.scene.render.fps = 30
    bpy.context.scene.frame_start, bpy.context.scene.frame_end = 1, 61
    bpy.context.scene.frame_set(1)


def build():
    E.assemble = assemble
    return E.build()


SHEETS = {}
VIEWS = {k: (lambda v: lambda b: v(b)[:3])(v) for k, v in E.VIEWS.items()}
VIEWS["up"] = lambda b: ((-8, 11, .4), (0, .5, 2.0), 38, 61)
VIEWS["upn"] = lambda b: ((-3.0, 9.0, .5), (0, 5.4, 1.6), 45, 61)


def report(b):
    g, D = L.godot, H.D
    print("LOADS", [(n, g(p)) for n, p in b.loads], "GUN", g(b.gun_c), "WHEELS", g(D(3.20, 0, .34)), g(D(8.73, 0, 2.735)), "NOSE", g(D(0, 1.7, 0)), "TIP", H.wsec(8.3), "EYE", g(D(3.62, 3.262, 0)), "ENG", g(b.eng_c["R"][0]))

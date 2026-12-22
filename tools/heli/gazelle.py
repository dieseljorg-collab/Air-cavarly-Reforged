"""SA.342M Gazelle (game ids gazelle, gazelle_dg) from "SA.342M Gazelle" by Jeyhun1985
(https://sketchfab.com/3d-models/sa342m-gazelle-275dc9a3b55d4996a1077aa1fb747034), CC-BY-4.0.

The import is nose -Y and about full size: it is turned round and scaled 0.975, so the rotor is the
real 10.5 m, and stood on its skids with the mast over the origin. Split out and animated from
the import's own parts: the three-blade main rotor with its whole head (cuffs, pitch links,
swashplate top), the fenestron fan, and the four doors (the import's own door frames and panes),
each on a hinge along its front edge. The import's cockpit, seats and rear bench stay; new pilots
sit in its seats. Weapons: the import's left SNEB pod and both outriggers stay. The right pod
makes way for the game's GIAT M621 cannon, and the HOT tubes and the door-gun fit come from the
previous Gazelle model (our own geometry).

    python -I tools/heli/build.py gazelle /tmp/sk/gazelle/scene.gltf --export models/gazelle.glb --preview <dir>
"""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import heli_ctl as C
import heli_pit as P

ID = "gazelle"
K = 0.975
SRC_GROUND = (0.0, 0.06, -0.936)       # import point (mast line, skid bottoms) that goes to the origin
OLD_GLB = "/tmp/sk/old/gazelle.glb"    # git show 5bfd1e3:models/gazelle.glb: HOT, M621, door-gun fit
OLD_KEEP = ("Gz_Cannon_R", "Gz_Cannon_Muzzle", "Gz_Cannon_Flash", "Gz_HOT", "Gz_HOT_Muzzle_",
            "Gz_Rocket_Muzzle_L", "Gz_DoorGuns")
PILOT_SEATS = ((0.333, 1.43, 0.79), (-0.333, 1.43, 0.79))   # pilot right, gunner left: the import's two front seats
# the import's own sticks and pedals, and its one collective between the seats (heli_ctl.deck)
CONTROLS = {
    "cyclic": ((-0.12, 1.75, 0.52), (0.02, 2.02, 1.145)), "grip_down": 0.06,
    "shared": True, "collective": ((-0.07, 1.50, 0.70), (0.045, 1.66, 0.91)), "collective_pivot": (0.0, 1.53, 0.71), "grip_back": 0.055,
    "pedals": (((-0.05, 2.11, 0.49), (0.105, 2.29, 0.725)), ((-0.235, 2.11, 0.49), (-0.075, 2.29, 0.725))),
    "foot": (0.0, 2.235, 0.70), "pedal_y": 2.19,
}


def _head(p):
    """Parts of the rotor head: on the mast line above the gearbox cowl."""
    c = p.centre()
    return c.z >= 2.0 and math.hypot(c.x, c.y) < 0.55 and max(p.size().x, p.size().y) < 1.2


def _door_of(c):
    """Which door a part (centre c) belongs to, or None: the four doors fill |x| > 0.47 between
    y 0.42 and 1.97; the front doors start at y 0.78."""
    if abs(c.x) < 0.45 or not (0.4 < c.y < 2.0) or c.z < 0.55:
        return None
    return ("PilotDoor" if c.y > 0.95 else "RearDoor", "R" if c.x > 0 else "L")


def build(src_path, old_glb=None):
    S.reset()
    old = _load_old(old_glb or OLD_GLB)
    M = S.fit_matrix(180.0, K, SRC_GROUND, (0.0, 0.0, 0.0))
    src = {o.name[4:]: o for o in S.load_src(src_path, M)}
    info = {"K": K}
    root = S.empty("GAZELLE", (0, 0, 0), size=1.0)
    S.delete([src.pop("Object_17")], keep_children=False)          # frames inside the tail boom
    glass = src.pop("Object_14")
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("Gz_Glass", (0.10, 0.13, 0.15), 0.26))
    S.matte([o for o in src.values()], glow=False)

    # main rotor: the blades and every head part on the mast
    blades = src.pop("Object_2")
    hub, axis = S.rotor_axis(blades, 2.0)
    heads = [S.mesh_from_parts(src[n], _head, "Gz_Head_" + n) for n in ("Object_10", "Object_11", "Object_16", "Object_18")]
    hv = S.verts_world(heads[2])              # the hub plate and blade cuffs
    hub = Vector((0.0, 0.0, 0.5 * (min(v.z for v in hv) + max(v.z for v in hv))))
    rot = S.join("Gz_MainRotor", [blades] + [h for h in heads if h])
    info["hub"] = tuple(round(x, 3) for x in hub)
    info["axis"] = tuple(round(x, 4) for x in axis)
    info["main_r"] = round(max(math.hypot(v.x, v.y) for v in S.verts_world(rot)), 2)
    base = S.axis_empty("Gz_Rotor", hub, axis, root, 0.8)
    spin = S.empty("Gz_Rotor_Spin", hub, base, 0.6)
    spin.matrix_world = base.matrix_world.copy()
    S.parent_keep(rot, spin)

    # fenestron fan
    fan = S.mesh_from_parts(src["Object_16"], lambda p: p.centre().y < -5.0, "Gz_Fenestron")
    fv = S.verts_world(fan)
    fmn, fmx = S.bbox(fv)
    fc = (fmn + fmx) * 0.5
    info["fan"] = tuple(round(x, 3) for x in fc)
    info["fan_r"] = round(max(math.hypot(v.y - fc.y, v.z - fc.z) for v in fv), 2)
    fb = S.axis_empty("Gz_Fenestron_Hub", fc, (1, 0, 0), root, 0.3)
    fspin = S.empty("Gz_Fenestron_Spin", fc, fb, 0.25)
    fspin.matrix_world = fb.matrix_world.copy()
    S.parent_keep(fan, fspin)

    # doors: the import's frames (Object_9) and their panes (Object_14)
    doors = {}
    for key in (("PilotDoor", "L"), ("PilotDoor", "R"), ("RearDoor", "L"), ("RearDoor", "R")):
        nm = "Gz_%s_%s" % key
        fr = S.mesh_from_parts(src["Object_9"], lambda p, k=key: _door_of(p.centre()) == k, nm)
        gl = S.mesh_from_parts(glass, lambda p, k=key: _door_of(p.centre()) == k, nm + "_Glass")
        if gl:
            S.parent_keep(gl, fr)
        doors[key] = fr
        info[nm] = [tuple(round(x, 2) for x in v) for v in S.bbox(fr)]
    body = S.join("Gz_Body", [src[n] for n in ("Object_10", "Object_11", "Object_13", "Object_3", "Object_4", "Object_6", "Object_9")])
    S.parent_keep(body, root)
    glass.name = "Gz_Glass"
    S.parent_keep(glass, root)
    S.parent_keep(src["Object_18"], root)
    src["Object_18"].name = "Gz_Cockpit"
    S.parent_keep(src["Object_12"], root)
    src["Object_12"].name = "Gz_Skids"
    # weapons: outriggers stay; the left pod stays, the right pod gives way to the cannon
    outr = S.join("Gz_Outriggers", [src["Object_15"]])
    S.parent_keep(outr, root)
    rpod = [S.mesh_from_parts(src[n], lambda p: p.centre().x > 0, "RPod_" + n) for n in ("Object_5", "Object_7")]
    rpod.append(S.mesh_from_parts(outr, lambda p: p.centre().x > 1.1, "RPod_Clamps"))
    S.delete([o for o in rpod if o] + [src["Object_8"]], keep_children=False)
    pod = S.join("Gz_RocketPod_L", [src["Object_5"], src["Object_7"]])
    S.parent_keep(pod, root)
    pmn, pmx = S.bbox(pod)
    info["pod_front"] = (round((pmn.x + pmx.x) / 2, 3), round(pmx.y, 3), round((pmn.z + pmx.z) / 2, 3))
    _fit_old(root, old, info)

    m = P.mats(soviet=False)
    C.deck("Gz", root, m, tuple(zip(("Gz_Pilot_R", "Gz_Pilot_L"), PILOT_SEATS)), CONTROLS)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]))
    _clips(doors, spin, fspin, info)
    return root, info


def _load_old(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    top = {}
    for o in new:
        if any(o.name.startswith(k) for k in OLD_KEEP) and (o.parent is None or o.parent.name == "GAZELLE"):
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
    for o in keep:
        if o.name.endswith(".001"):
            o.name = o.name[:-4]
    return top


def _fit_old(root, old, info):
    pf = Vector(info["pod_front"])
    for n, o in old.items():
        if n == "Gz_Rocket_Muzzle_L":
            o.location = pf + Vector((0, 0.02, 0))
        S.parent_keep(o, root)


def _hinge(d):
    """The door's front edge as a hinge line: the most forward points low and high on the door."""
    vs = S.verts_world(d)
    zmn, zmx = min(v.z for v in vs), max(v.z for v in vs)
    lo = max((v for v in vs if v.z < zmn + 0.15 * (zmx - zmn)), key=lambda v: v.y)
    hi = max((v for v in vs if v.z > zmx - 0.15 * (zmx - zmn)), key=lambda v: v.y)
    return lo, hi


def _clips(doors, spin, fspin, info):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # 378 rpm clockwise from above (French rotor): the clip is one turn
    S.clip(spin, "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    S.clip(fspin, "TailRotor_Spin", [(1, 0.0), (61, 15 * 2 * math.pi)], index=2)
    for (nm, side), d in doors.items():
        sg = -1 if side == "L" else 1
        lo, hi = _hinge(d)
        ax = (hi - lo).normalized()
        piv = S.axis_empty("Gz_%sHinge_%s" % (nm, side), lo, ax, S.obj("GAZELLE"), 0.1)
        S.parent_keep(d, piv)
        info["hinge_" + nm + side] = [tuple(round(x, 2) for x in lo), tuple(round(x, 2) for x in hi)]
        S.clip(piv, "%s_%s_Open" % (nm, side), [(1, 0.0), (61, math.radians(85) * sg)], index=2, interp='BEZIER')
    sc.frame_set(1)


def previews(out, info):
    t = (0, 0.6, 1.2)
    S.preview(out, [("front34", (0.8, 1.0, 0.35), 40, t), ("rear34", (-0.8, -1.0, 0.45), 40, t),
                    ("side", (-1.0, 0.0, 0.0), 40, t), ("rside", (1.0, 0.0, 0.0), 40, t)], dist=13)
    S.preview(out, [("port_close", (-1, 0.3, 0.1), 35, (-0.6, 1.0, 1.1)), ("stbd_close", (1, 0.3, 0.1), 35, (0.6, 1.0, 1.1)),
                    ("head", (0.6, 0.8, 0.3), 30, (0, 0, 2.5)), ("fan", (1, 0, 0), 30, info["fan"])], dist=4.5)
    bpy.context.scene.frame_set(61)
    S.preview(out, [("port_open", (-1, 0.5, 0.2), 35, (-0.6, 1.0, 1.1)), ("stbd_open", (1, 0.5, 0.2), 35, (0.6, 1.0, 1.1))], dist=5)
    bpy.context.scene.frame_set(1)
    S.obj("Gz_Pilot_R").hide_render = True
    e = info["pilot_eye"]
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, e), ("eye_pilot_r", (1, 0.4, -0.15), 14, e),
                    ("eye_pilot_l", (-1, 0.5, -0.15), 14, e), ("eye_cab", (0, 1, -0.3), 14, (0, -0.3, 1.5))], dist=1)
    S.obj("Gz_Pilot_R").hide_render = False

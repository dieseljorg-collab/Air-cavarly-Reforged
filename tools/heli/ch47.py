"""CH-47 Chinook (game id ch47) from "Boeing CH-47 Chinook Military Transport Aircraft" by
Muhamad Mirza Arrafi (https://sketchfab.com/3d-models/boeing-ch-47-chinook-military-transport-
aircraft-cdac73e931f6482e86960a326fef73bf), CC-BY-4.0.

The import is nose -Y (turned round here); scaled 0.077 so its rotor hubs come out the real
11.9 m apart (which gives 9.2 m blades). Origin midway between the hubs, on the ground.
"""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import heli_mech as M
import heli_ctl as C
import heli_pit as P

ID = "ch47"
K = 0.077
SRC_ORIGIN = (0.5, -8.1, 0.943)
HUB_F_SRC = (0.688, -84.697)
HUB_A_SRC = (0.325, 68.481)
RAMP_HINGE = (-4.05, 0.84)              # y, z of the ramp hinge (the cabin floor's aft end)
RAMP_UP_DEG = 52.0
CREW_DOOR_Y = (4.47, 5.55)              # starboard crew door: upper half swings up, lower half down (steps)
CREW_DOOR_Z = (1.10, 2.00, 3.00)
PORT_WIN_Y = (4.50, 5.56)               # port escape window = the port gun window (hinges up)
PORT_WIN_Z = (2.04, 2.86)
PILOT_SEATS = ((0.60, 6.18, 1.58), (-0.60, 6.18, 1.58))   # pilot (right), co-pilot (left)
PIT_FLOOR = 1.22
MOUNT = {"L": (-1.22, 5.03, 2.15), "R": (1.22, 5.03, 2.15)}   # gunner modules (GunnerMount_L/R), guns pointing out


def _drop_pedal(ob):
    """The import hung its pedals level with the seat pans, half a metre off the floor: bring the
    bars down to the feet and stretch the hangers after them."""
    mw = ob.matrix_world
    inv = mw.inverted()
    for f, vs in C._islands(ob):
        z1 = max(v.z for v in vs)
        for i in {i for k in f for i in ob.data.polygons[k].vertices}:
            w = mw @ ob.data.vertices[i].co
            w.z = w.z - PEDAL_DROP if z1 < 1.75 else z1 - (z1 - w.z) * (1 + PEDAL_DROP / 0.25)
            ob.data.vertices[i].co = inv @ w
    ob.data.update()


PEDAL_DROP = 0.32
# the import's own sticks, levers and pedals (heli_ctl.deck)
CONTROLS = {
    "cyclic": ((-0.20, 6.58, 1.38), (0.10, 6.85, 1.92)),
    "cyclic_move": (0.0, -0.10, 0.0),
    "collective": ((-0.37, 6.03, 1.36), (-0.23, 6.34, 1.53)), "collective_mirror": True, "grip_back": 0.07,
    "pedals": (((0.09, 6.75, 1.67), (0.34, 6.84, 1.96)), ((-0.30, 6.75, 1.67), (-0.03, 6.84, 1.96))),
    "hung": True, "reshape": _drop_pedal, "foot": (0.0, 6.77, 1.385),
}


def G(p):
    return Vector((-(p[0] - SRC_ORIGIN[0]) * K, -(p[1] - SRC_ORIGIN[1]) * K, (p[2] - SRC_ORIGIN[2]) * K))


def build(src_path, old_glb=None):
    S.reset()
    src = S.load_src(src_path, S.fit_matrix(180.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0)))
    info = {"K": K}
    root = S.empty("CH47", (0, 0, 0), size=1.0)
    for o in src:
        o.name = "CH47_" + o.name[4:]
        S.parent_keep(o, root)
    info["objs"] = {o.name: [tuple(round(x, 2) for x in v) for v in S.bbox(o)] for o in src}
    # --- the ramp (modelled lowered): cut it from the floor and hull, hinge it ----------------
    hy, hz = RAMP_HINGE

    def ramp_test(c, f):
        return c.y < hy and abs(c.x) < 1.18 and c.z < hz + 0.12 - 0.19 * (hy - c.y)
    parts = []
    for nm in ("CH47_Object_5", "CH47_Object_3", "CH47_Object_4"):
        r = S.split_faces(S.obj(nm), ramp_test, "CH47_RampPart")
        if r is not None:
            parts.append(r)
    ramp = S.join("CH47_Ramp", parts)
    info["ramp"] = [tuple(round(x, 2) for x in v) for v in S.bbox(ramp)]
    hinge = S.empty("CH47_RampHinge", (0, hy, hz), root, 0.2)
    S.parent_keep(ramp, hinge)
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    S.clip(hinge, "Ramp_Open", [(1, math.radians(-RAMP_UP_DEG)), (61, 0.0)], index=0, interp='BEZIER')
    sc.frame_set(1)
    _rotors(root, info)
    glass = S.obj("CH47_Object_2")
    glass.name = "CH47_Glass"
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("CH47_Glass", (0.10, 0.13, 0.15), 0.26))
    S.matte([o for o in bpy.data.objects if o.type == 'MESH' and o is not glass])
    _doors(root, glass, info)
    m = P.mats(soviet=False)
    C.deck("CH47", root, m, tuple(zip(("CH47_Pilot_R", "CH47_Pilot_L"), PILOT_SEATS)), CONTROLS)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]))
    for k, v in MOUNT.items():
        e = S.empty("GunnerMount_" + k, v, root, 0.2)
        e.rotation_euler = (0, 0, math.radians(90 if k == "L" else -90))
    return root, info


def _doors(root, glass, info):
    hull = S.obj("CH47_Object_3")
    y0, y1 = CREW_DOOR_Y
    z0, zm, z1 = CREW_DOOR_Z
    wy0, wy1 = PORT_WIN_Y
    wz0, wz1 = PORT_WIN_Z
    planes = [((0, y, 0), (0, 1, 0)) for y in (y0, y1, wy0, wy1)] + [((0, 0, z), (0, 0, 1)) for z in (z0, zm, z1, wz0, wz1)]
    for ob in (hull, glass, S.obj("CH47_Object_4")):
        S.bisect(ob, planes)
    sc = bpy.context.scene
    # the upper half swings up inside under the cabin roof, the lower half folds out and down as steps
    halves = (("Up", zm, z1, z1, math.radians(95)), ("Low", z0, zm, z0, math.radians(85)))
    for nm, za, zb, hz, ang in halves:
        parts = []
        for ob in (hull, glass, S.obj("CH47_Object_4")):
            r = S.split_faces(ob, lambda c, f, za=za, zb=zb, ob=ob: c.x > 0.95 and y0 < c.y < y1 and za < c.z < zb
                               and (ob is not hull or abs(f.normal.x) > 0.35), "CH47_CrewDoor%sPart" % nm)
            if r is not None:
                parts.append(r)
        # the door's window recess walls face fore/aft, so the cut above left them standing in the
        # open doorway (the frame and rod in the right gunner's view): they go with the door
        for ob in (hull, S.obj("CH47_Object_4")):
            r = S.split_faces(ob, lambda c, f, za=za, zb=zb: c.x > 1.1 and y0 + 0.04 < c.y < y1 - 0.04 and za < c.z < zb,
                              "CH47_CrewDoor%sRecess" % nm)
            if r is not None:
                parts.append(r)
        d = S.join("CH47_CrewDoor" + nm, parts)
        info["door_" + nm] = [tuple(round(x, 2) for x in v) for v in S.bbox(d)]
        b = S.bbox(d)
        piv = S.empty("CH47_CrewDoor%sHinge" % nm, (b[0].x if ang > 0 and nm == "Up" else b[1].x, (y0 + y1) / 2, hz), root, 0.1)
        S.parent_keep(d, piv)
        if nm == "Up":
            # the upper half swings in and up about its top edge until it lies flat under the cabin
            # roof (sliding it straight up pushed it out through the roof and left its frame in the
            # right gunner's view)
            S.clip(piv, "CabinDoor_R_Open", [(1, 0.0), (61, math.radians(92))], index=1, interp='BEZIER')
        else:
            S.clip(piv, "CabinDoor_R_Open", [(1, 0.0), (61, ang)], index=1, interp='BEZIER')
    parts = []
    for ob in (hull, glass):
        r = S.split_faces(ob, lambda c, f: c.x < -0.95 and wy0 < c.y < wy1 and wz0 < c.z < wz1, "CH47_PortWinPart")
        if r is not None:
            parts.append(r)
    w = S.join("CH47_PortWindow", parts)
    b = S.bbox(w)
    info["port_win"] = [tuple(round(x, 2) for x in v) for v in b]
    piv = S.empty("CH47_PortWindowHinge", (b[0].x, (wy0 + wy1) / 2, wz1), root, 0.1)
    S.parent_keep(w, piv)
    S.clip(piv, "CabinDoor_L_Open", [(1, 0.0), (61, math.radians(100))], index=1, interp='BEZIER')
    sc.frame_set(1)


def _pylon_top(hub):
    """Height of the pylon fairing's top 0.4 m out from the mast."""
    import bmesh
    from mathutils.bvhtree import BVHTree
    b = S.obj("CH47_Object_3")
    bm = bmesh.new()
    bm.from_mesh(b.data)
    bm.transform(b.matrix_world)
    hit = BVHTree.FromBMesh(bm).ray_cast(Vector((hub.x + 0.4, hub.y, hub.z - 0.05)), Vector((0, 0, -1)))
    return hit[0].z


def _rotors(root, info):
    """Front rotor (Objects 6 + 9, lower) turns counter-clockwise seen from above, the aft one
    (7 + 8, on the pylon) clockwise. Each gets a hub empty tilted to its blade plane."""
    import numpy as np
    for tag, names, hub_src, sense in (("F", ("CH47_Object_6", "CH47_Object_9"), HUB_F_SRC, 1),
                                       ("A", ("CH47_Object_7", "CH47_Object_8"), HUB_A_SRC, -1)):
        blades = S.join("CH47_Rotor%s_Blades" % tag, [S.obj(n) for n in names])
        h = G((hub_src[0], hub_src[1], 0.0))
        vs = np.array([tuple(v) for v in S.verts_world(blades)])
        r = np.hypot(vs[:, 0] - h.x, vs[:, 1] - h.y)
        near = vs[r < 0.35]
        hz = 0.5 * (near[:, 2].min() + near[:, 2].max())
        far = vs[r > r.max() * 0.6]
        c = far.mean(0)
        _, _, vt = np.linalg.svd(far - c)
        ax = Vector(vt[2]).normalized()
        if ax.z < 0:
            ax = -ax
        hub = Vector((h.x, h.y, hz))
        # turn the blades so one points along +X: the spin empty's angle is then the blade phase,
        # and the aft rotor starts 60 deg on so the two discs mesh
        tip = far[np.argmax(np.hypot(far[:, 0] - h.x, far[:, 1] - h.y))]
        ang = math.degrees(math.atan2(tip[1] - h.y, tip[0] - h.x))
        S.rotate_mesh(blades, hub, (0, 0, 1), -ang)
        info["hub_" + tag] = tuple(round(x, 3) for x in hub)
        info["axis_" + tag] = tuple(round(x, 3) for x in ax)
        info["r_" + tag] = round(float(r.max()), 2)
        base = S.empty("CH47_Rotor" + tag, hub, root, 1.0)
        base.rotation_euler = Vector((0, 0, 1)).rotation_difference(ax).to_euler()
        bpy.context.view_layer.update()
        spin = S.empty("CH47_Rotor%s_Spin" % tag, hub, None, 0.8)
        spin.parent = base
        spin.location = (0, 0, 0)
        bpy.context.view_layer.update()
        S.parent_keep(blades, spin)
        # 225 rpm: the clip is one turn (rotor_cycles_per_second)
        a0 = 0.0 if tag == "F" else math.pi / 3
        # swashplate on top of the pylon: the import's pitch links ran straight into the fairing
        top = _pylon_top(hub)
        M.swashplate("CH47" + tag, (hub.x, hub.y), top + 0.09, 0.375, spin, base, deck_z=top, servo_len=0.06)
        S.clip(spin, "Rotor_Spin", [(1, a0), (61, a0 + sense * 2 * math.pi)], index=2)


def previews(out, info):
    sc = bpy.context.scene
    S.preview(out, [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
                    ("side", (-1.0, 0.0, 0.0), 40, None), ("rside", (1.0, 0.0, 0.0), 40, None)], centre=(0, 0, 2.5), dist=34)
    S.preview(out, [("stbd_closed", (1, 0.2, 0.05), 40, (1.0, 5.0, 2.0)), ("port_closed", (-1, 0.2, 0.05), 40, (-1.0, 5.0, 2.0))], dist=8)
    sc.frame_set(61)
    S.preview(out, [("stbd_open", (1, 0.2, 0.05), 40, (1.0, 5.0, 2.0)), ("port_open", (-1, 0.2, 0.05), 40, (-1.0, 5.0, 2.0)),
                    ("rear_open", (-0.6, -1, 0.15), 40, (0, -5, 1.5)),
                    ("stbd_open34", (1, 1, 0.2), 40, (1.0, 5.0, 2.0)), ("port_open34", (-1, 1, 0.2), 40, (-1.0, 5.0, 2.0))], dist=8)
    sc.frame_set(1)
    S.obj("CH47_Pilot_R").hide_render = True
    e = info["pilot_eye"]
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, e), ("eye_pilot_l", (-1, 0.5, -0.15), 14, e)], dist=1)
    S.obj("CH47_Pilot_R").hide_render = False
    S.preview(out, [("pit_side", (1, 0, 0), 30, (0.4, 6.2, 1.9))], dist=4, hide=("CH47_Object_3", "CH47_Glass", "CH47_RotorF_Blades"))

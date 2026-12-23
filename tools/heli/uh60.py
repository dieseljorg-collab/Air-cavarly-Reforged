"""UH-60M Black Hawk (game id uh60) from "Sikorsky UH-60M Blackhawk" by Muhamad Mirza Arrafi
(https://sketchfab.com/3d-models/sikorsky-uh-60m-blackhawk-12b4e525676a49678ac3006b360c8750),
CC-BY-4.0.

The import is nose -Y (turned round here) and tiny; scaled 7.48 so the fuselage comes out at the
real 15.3 m. Kept: the outside (with the ESSS stub wings and tanks), the cockpit and cabin.
Split out and animated: the four-blade main rotor, the canted starboard tail rotor, both cabin
doors (cut from the skin, slide aft) and both cockpit doors (cut from the skin, swing forward).
Added: the two pilots and the game's M134 door-gun stations with their gunners and seats (from
the game's previous Black Hawk, our own geometry) fitted in the gunner windows.
"""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import heli_mech as M
import heli_ctl as C
import heli_pit as P

ID = "uh60"
K = 7.48
SRC_ORIGIN = (0.0, -0.238, -0.332)      # main rotor axis x, y and the bottom of the wheels (import frame)
TAIL_SRC = (-0.045, 1.077, 0.163)       # tail rotor hub (import frame, port side there = starboard here)
# measured on the import (game frame)
OLD_GLB = "/tmp/sk/old/blackhawk.glb"   # git show 5bfd1e3:models/blackhawk.glb: M134 door guns + gunners
OLD_MOUNT = {"L": Vector((-1.30, 1.55, 1.50)), "R": Vector((1.30, 1.55, 1.50))}
OLD_FLOOR = 0.63
GUN_WIN_Y = (1.50, 1.92)
BENCH_TOP = 1.27                        # seat points 0.42 below (the Sit pose), feet on the floor
BENCH_X = 0.74                          # troop benches along the cabin walls, aft of the doors
BENCH_Y = (-2.60, -0.66)
SEAT_Y = (-2.35, -1.85, -1.35, -0.88)                # the gunner windows behind the cockpit doors
# the import's own sticks, levers and pedals (boxes from the seat's middle: heli_ctl.deck)
CONTROLS = {
    "cyclic": ((-0.09, 3.05, 0.94), (0.09, 3.27, 1.66)), "grip_down": 0.07,
    "collective": ((-0.37, 2.55, 1.15), (-0.20, 3.13, 1.56)), "grip_back": 0.19,
    "pedals": (((0.05, 3.57, 0.92), (0.33, 3.72, 1.28)), ((-0.33, 3.57, 0.92), (-0.05, 3.72, 1.28))),
    "foot": (0.0, 3.60, 1.20),
}
# the import's sculpted pilots: a point in each arm / leg and in its glove / boot
FIGURE = {}
for _n, _x, _rt, _lf in (("UH60_Pilot_R", 0.65, 0.82, 0.38), ("UH60_Pilot_L", -0.65, -0.48, -0.92)):
    FIGURE[_n] = (("ForeArmR", (_rt, 2.75, 1.70), (_x + 0.03, 3.08, 1.54), "hand", 0),
                  ("ForeArmL", (_lf, 2.65, 1.68), (_lf - 0.04, 2.89, 1.41), "hand", 1),
                  ("ShinR", (_x + 0.16, 2.95, 1.45), (_x + 0.21, 3.50, 1.20), "foot", 0),
                  ("ShinL", (_x - 0.13, 2.95, 1.45), (_x - 0.18, 3.50, 1.20), "foot", 1))
PILOT_EYE = (0.66, 2.72, 2.10)          # the pilot in command sits right; the import's figure's eyes
CABIN_DOOR_Y = (-0.62, 1.18)            # sliding cabin doors (the two big windows), slide aft
CABIN_DOOR_Z = (0.60, 2.50)
PIT_DOOR_Y = (2.42, 3.50)               # cockpit doors, hinged at the front
PIT_DOOR_Z = (0.95, 2.40)
SWASH_Z = 3.075                         # rotating ring just under the pitch links' lower ends
LINK_R = 0.45                           # pitch links' radius from the mast
FRIES_Y = 0.30                          # fast-rope bars: over the middle of the cabin doors
FRIES_Z = 2.62


def G(p):
    """Import frame -> game frame (turned 180 deg)."""
    return Vector((-(p[0] - SRC_ORIGIN[0]) * K, -(p[1] - SRC_ORIGIN[1]) * K, (p[2] - SRC_ORIGIN[2]) * K))


def build(src_path, old_glb=None):
    S.reset()
    old = _load_old(old_glb or OLD_GLB)
    src = S.load_src(src_path, S.fit_matrix(180.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0)))
    info = {"K": K}
    m = P.mats(soviet=False)
    root = S.empty("UH60", (0, 0, 0), size=1.0)
    by = {o.name[4:]: o for o in src}
    glass = S.join("UH60_Glass", [by["Object_9"], by["Object_8"]])
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("UH60_Glass", (0.10, 0.13, 0.15), 0.26))
    S.matte([o for o in bpy.data.objects if o.type == 'MESH' and o is not glass])
    body = by["Object_10"]
    body.name = "UH60_Body"
    for o in bpy.data.objects:
        if o.type == 'MESH' and o.parent is None:
            S.parent_keep(o, root)

    # --- the ESSS stub wings and tanks would sit in the door gunners' fire and the troops' way:
    # take them off (an assault fit, like the game's previous Black Hawk) --------------------------
    def is_esss(p):
        cy = (p.mn[1] + p.mx[1]) / 2
        return max(abs(p.mn[0]), abs(p.mx[0])) > 1.45 and p.mn[2] > 0.9 and -2.5 < cy < 3.0
    esss = []
    for o in [body]:
        e = S.mesh_from_parts(o, is_esss, "ESSS_" + o.name)
        if e is not None:
            esss.append(e)
    info["esss"] = [(e.name, [tuple(round(x, 2) for x in v) for v in S.bbox(e)]) for e in esss]
    S.delete(esss, keep_children=False)

    # --- rotors (Object_6 holds both) -------------------------------------------------------------
    blades = by["Object_6"]
    th = G(TAIL_SRC)
    tail = S.mesh_from_parts(blades, lambda p: (p.mn[1] + p.mx[1]) / 2 < th.y + 1.6 and p.mx[2] > 2.0, "UH60_TailRotor")
    rest = blades
    rest.name = "UH60_Parts"
    blades = S.mesh_from_parts(rest, lambda p: p.mn[2] > 3.0, "UH60_MainRotor")
    vs = S.verts_world(blades)
    hub_vs = [v for v in vs if math.hypot(v.x, v.y) < 1.5]
    hub_z = 0.5 * (min(v.z for v in hub_vs) + max(v.z for v in hub_vs))
    info["hub_z"] = round(hub_z, 3)
    info["main_r"] = round(max(math.hypot(v.x, v.y) for v in vs), 2)
    base = S.empty("UH60_Rotor", (0, 0, hub_z), root, 1.0)
    spin = S.empty("UH60_Rotor_Spin", (0, 0, hub_z), base, 0.8)
    S.parent_keep(blades, spin)
    info["tail_bbox"] = [tuple(round(x, 2) for x in v) for v in S.bbox(tail)]
    import numpy as np
    tv = np.array([tuple(v) for v in S.verts_world(tail)])
    c0 = tv.mean(0)
    d = np.linalg.norm(tv - c0, axis=1)
    far = tv[d > d.max() * 0.6]
    hub = far.mean(0)
    _, _, vt = np.linalg.svd(far - hub)
    ax = Vector(vt[2]).normalized()
    if ax.x < 0:
        ax = -ax
    th = Vector(hub)
    info["tail_hub"] = tuple(round(x, 3) for x in th)
    info["tail_axis"] = tuple(round(x, 3) for x in ax)
    info["tail_r"] = round(float(d.max()), 2)
    tbase = S.empty("UH60_TailRotor_Hub", th, root, 0.5)
    tbase.rotation_euler = Vector((1, 0, 0)).rotation_difference(ax).to_euler()
    bpy.context.view_layer.update()
    tspin = S.empty("UH60_TailRotor_Spin", th, None, 0.4)
    tspin.parent = tbase
    tspin.location = (0, 0, 0)
    bpy.context.view_layer.update()
    S.parent_keep(tail, tspin)
    info["body_bbox"] = [tuple(round(x, 2) for x in v) for v in S.bbox(body)]
    # --- the import's pilots: split so the cockpit camera can hide its own ------------------------
    o2 = S.obj("SRC_Object_2")
    o2.name = "UH60_Interior"
    stray = S.mesh_from_parts(o2, lambda p: min(abs(p.mn[0]), abs(p.mx[0])) > 1.05 and p.mn[0] * p.mx[0] > 0, "UH60_Stray")
    if stray is not None:
        stray.name = "UH60_BladeCuffs"          # blade-root parts at the hub: they turn with it
        S.parent_keep(stray, S.obj("UH60_Rotor_Spin"))
    for side, nm in ((1, "R"), (-1, "L")):
        S.mesh_from_parts(o2, lambda p, side=side: side * p.mn[0] > 0.25 and p.mn[1] > 2.40 and p.mx[1] < 3.70 and p.mn[2] > 1.05,
                          "UH60_Pilot_" + nm)
    info["pilot_eye"] = PILOT_EYE
    C.deck("UH60", root, P.mats(soviet=False), (("UH60_Pilot_R", (0.65, 2.60, 1.30)), ("UH60_Pilot_L", (-0.65, 2.60, 1.30))),
           CONTROLS, figure=C.sculpted(FIGURE))
    # --- rotor head machinery: the import's hub, mast and pitch links sat in this static mesh
    # (the hub stood still while the blades turned); move them onto the spin node, and put a
    # swashplate under the links (they ended in the open hole in the deck) ----------------------
    M.spin_head(o2, S.obj("UH60_Rotor_Spin"), (0.0, 0.0), 3.0, 0.75, "UH60_RotorHead")
    M.swashplate("UH60", (0.0, 0.0), SWASH_Z, LINK_R, S.obj("UH60_Rotor_Spin"), root, deck_z=3.0)
    # --- fast-rope (FRIES) bars over both cabin doors ------------------------------------------------
    info["rope_anchors"] = []
    for sg, nm in ((-1, "L"), (1, "R")):
        x_skin = _skin_x(body, sg, FRIES_Y, FRIES_Z)
        bar, anchor = M.fries_bar("UH60_Fries_" + nm, x_skin, FRIES_Y - 0.28, FRIES_Y + 0.28, FRIES_Z, 0.42)
        S.parent_keep(bar, root)
        info["rope_anchors"].append(tuple(round(x, 2) for x in (anchor.x, anchor.z, -anchor.y)))

    # --- doors cut out of the skin ----------------------------------------------------------------
    doors = {}
    cuts = []
    for (y0, y1), (z0, z1) in ((CABIN_DOOR_Y, CABIN_DOOR_Z), (PIT_DOOR_Y, PIT_DOOR_Z)):
        cuts += [((0, y0, 0), (0, 1, 0)), ((0, y1, 0), (0, 1, 0))]
    S.bisect(body, cuts)
    # the height cuts only within the door spans: bisect a copy of each band is overkill, so cut
    # through the whole hull (the extra edges are harmless)
    S.bisect(body, [((0, 0, z), (0, 0, 1)) for z in (CABIN_DOOR_Z[0], CABIN_DOOR_Z[1], PIT_DOOR_Z[0], PIT_DOOR_Z[1])])
    S.bisect(glass, [((0, y, 0), (0, 1, 0)) for y in (PIT_DOOR_Y[0], PIT_DOOR_Y[1], CABIN_DOOR_Y[0], CABIN_DOOR_Y[1])])
    for side, nm in ((-1, "L"), (1, "R")):
        for kind, (y0, y1), (z0, z1) in (("Cabin", CABIN_DOOR_Y, CABIN_DOOR_Z), ("Cockpit", PIT_DOOR_Y, PIT_DOOR_Z)):
            d_ = S.split_faces(body, lambda c, f, side=side, y0=y0, y1=y1, z0=z0, z1=z1:
                               side * c.x > 0.80 and y0 < c.y < y1 and z0 < c.z < z1 and abs(f.normal.x) > 0.35,
                               "UH60_%sDoor_%s" % (kind, nm))
            if d_ is not None:
                S.parent_keep(d_, root)
                doors[(kind, nm)] = d_
                info["%s_%s" % (kind, nm)] = [tuple(round(x, 2) for x in v) for v in S.bbox(d_)]
    # the windows in those doors come with them
    for (kind, nm), d_ in list(doors.items()):
        b = S.bbox(d_)
        side = -1 if nm == "L" else 1
        g = S.split_faces(glass, lambda c, f, b=b, side=side: side * c.x > 0.8 and b[0].y < c.y < b[1].y and b[0].z < c.z < b[1].z,
                          "UH60_%sDoorGlass_%s" % (kind, nm))
        if g is not None:
            # the window recesses (their walls face up/down/fore/aft, so the cut above left them on
            # the hull, yellow outline stickers and all): they go with the door too
            gb = S.bbox(g)
            e = 0.07
            rec = S.split_faces(body, lambda c, f, gb=gb, side=side: side * c.x > 0.8 and gb[0].y - e < c.y < gb[1].y + e
                                and gb[0].z - e < c.z < gb[1].z + e, "UH60_%sDoorRecess_%s" % (kind, nm))
            if rec is not None:
                S.parent_keep(rec, d_)
            S.parent_keep(g, d_)
    # --- M134 stations in the gunner windows (window glass out: they fly open) ---------------------
    S.split_faces(glass, lambda c, f: abs(c.x) > 0.85 and GUN_WIN_Y[0] - 0.05 < c.y < GUN_WIN_Y[1] + 0.05 and 1.0 < c.z < 2.4,
                  "UH60_GunWindowGlass")
    S.delete([S.obj("UH60_GunWindowGlass")], keep_children=False) if S.obj("UH60_GunWindowGlass") else None
    floor = 0.69
    gy = (GUN_WIN_Y[0] + GUN_WIN_Y[1]) / 2
    for s_ in ("L", "R"):
        sg = -1 if s_ == "L" else 1
        mount = Vector((sg * 1.32, gy, floor + (OLD_MOUNT[s_].z - OLD_FLOOR)))
        delta = mount - OLD_MOUNT[s_]
        for n in ("DoorGun_Mount_" + s_, "DoorGunner_Rig_" + s_, "DoorGun_AmmoCan_" + s_):
            o = old.get(n)
            if o is not None:
                o.location = o.location + delta
                S.parent_keep(o, root)
        info["mount_" + s_] = tuple(round(x, 3) for x in mount)
    for o in list(old.values()):
        if o.name in bpy.data.objects and o.parent is None:
            S.delete([o], keep_children=False)
    # --- troop benches along both walls aft of the doors (the import's cabin is bare) ---------------
    m = P.mats(soviet=False)
    parts = []
    for side in (-1, 1):
        parts += P.troop_bench("UH60_Bench%s" % ("L" if side < 0 else "R"), side * BENCH_X, BENCH_Y[0], BENCH_Y[1],
                               BENCH_TOP, m, facing=-side)
    S.parent_keep(S.join("UH60_CabinBenches", parts), root)
    info["seats"] = [(side * BENCH_X, y, round(BENCH_TOP - 0.42, 2)) for side in (-1, 1) for y in SEAT_Y]
    low = [v for o in root.children_recursive if o.type == 'MESH' for v in S.verts_world(o) if v.z < 0.08]
    tw = [v for v in low if v.y < -5]
    mw = [v for v in low if v.y > -5 and v.x > 0.5]
    info["tail_wheel"] = tuple(round(x, 2) for x in (sum((v for v in tw), Vector()) / max(1, len(tw))))
    info["main_wheel_R"] = tuple(round(x, 2) for x in (sum((v for v in mw), Vector()) / max(1, len(mw))))
    build_clips(doors)
    return root, info


def _skin_x(body, sg, y, z):
    """Outside of the skin at (y, z) on side sg: ray in from outboard."""
    from mathutils.bvhtree import BVHTree
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.transform(body.matrix_world)
    bvh = BVHTree.FromBMesh(bm)
    hit = bvh.ray_cast(Vector((sg * 3.0, y, z)), Vector((-sg, 0, 0)))
    return hit[0].x if hit[0] is not None else sg * 1.0


def _load_old(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    keep = ("DoorGun_Mount_", "DoorGunner_Rig_", "DoorGun_AmmoCan_")
    top = {}
    for o in new:
        if any(o.name.startswith(k) for k in keep) and (o.parent is None or not any(o.parent.name.startswith(k) for k in keep)):
            S.parent_keep(o, None)
            top[o.name] = o
    for o in new:
        if o.name in bpy.data.objects and o.name not in top and not _under(o, top):
            bpy.data.objects.remove(o, do_unlink=True)
    for o in bpy.data.objects:
        if o.animation_data:
            o.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    return top


def _under(o, top):
    p = o.parent
    while p is not None:
        if p.name in top:
            return True
        p = p.parent
    return False


def build_clips(doors):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # 258 rpm, counter-clockwise seen from above; the clip is four turns (rotor_cycles_per_second)
    S.clip(S.obj("UH60_Rotor_Spin"), "Rotor_Spin", [(1, 0.0), (61, 4 * 2 * math.pi)], index=2)
    S.clip(S.obj("UH60_TailRotor_Spin"), "TailRotor_Spin", [(1, 0.0), (61, 4 * 4.6 * 2 * math.pi)], index=0)
    for (kind, nm), d_ in doors.items():
        sg = -1 if nm == "L" else 1
        b = S.bbox(d_)
        if kind == "Cabin":
            p0 = d_.location.copy()
            L = b[1].y - b[0].y
            S.clip(d_, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (12, tuple(p0 + Vector((sg * 0.08, -0.04, 0)))),
                                                   (61, tuple(p0 + Vector((sg * 0.08, -L - 0.05, 0))))], path="location", interp='BEZIER')
        else:
            hx = b[0].x if sg < 0 else b[1].x
            piv = S.empty("UH60_CockpitDoorHinge_" + nm, Vector((hx, b[1].y, (b[0].z + b[1].z) / 2)), S.obj("UH60"), 0.1)
            S.parent_keep(d_, piv)
            S.clip(piv, "CockpitDoor_%s_Open" % nm, [(1, 0.0), (61, math.radians(-75) * sg)], index=2, interp='BEZIER')
    sc.frame_set(1)


VIEWS = [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
         ("side", (-1.0, 0.0, 0.0), 40, None), ("rside", (1.0, 0.0, 0.0), 40, None)]


def previews(out, info):
    S.preview(out, VIEWS, centre=(0, -1.0, 2.0), dist=22)
    S.obj("UH60_Glass").hide_render = True
    S.preview(out, [("cut_side", (-1, 0.0, 0.0), 40, (0, 2.0, 1.6)), ("cut_top", (0, 0, 1), 40, (0, 2.0, 1.0))],
              dist=7, hide=("UH60_Body", "UH60_MainRotor"))
    S.obj("UH60_Glass").hide_render = False
    S.preview(out, [("port_close", (-1, 0, 0), 30, (-1.0, 0.8, 1.5)), ("stbd_close", (1, 0, 0), 30, (1.0, 0.8, 1.5)),
                    ("top_close", (0, 0, 1), 20, (0, 0.5, 1.5))], dist=8, hide=("UH60_MainRotor",))
    S.obj("UH60_Glass").hide_render = True
    bpy.context.scene.frame_set(61)
    S.preview(out, [("port_open", (-1, 0.2, 0.1), 30, (-1.0, 1.0, 1.5)), ("stbd_open", (1, 0.2, 0.1), 30, (1.0, 1.0, 1.5))], dist=8)
    bpy.context.scene.frame_set(1)
    S.obj("UH60_Pilot_R").hide_render = True
    S.preview(out, [("eye_pilot", (0, 1, -0.12), 14, info["pilot_eye"]), ("eye_pilot_l", (-1, 0.6, -0.12), 14, info["pilot_eye"])], dist=1)
    S.obj("UH60_Pilot_R").hide_render = False
    S.preview(out, [("gun_l", (-1, 0.3, 0.15), 30, (-1.2, 1.7, 1.5)), ("gun_r", (1, 0.3, 0.15), 30, (1.2, 1.7, 1.5))], dist=5)
    S.preview(out, [("eye_cab", (0, -1, -0.1), 14, (0.0, 2.5, 1.9))], dist=6)

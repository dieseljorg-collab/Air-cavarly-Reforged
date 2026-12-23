"""Mi-17 Hip-H (game id mi17) from "Mil Mi-17" by 42manako
(https://sketchfab.com/3d-models/mil-mi-17-fea07f35cee64a1cab596d65c5bf76c1), CC-BY-4.0.

A new transport for the game, beside the Mi-8 gunship. The import is nose +Y, Z up, one mesh with
everything in it; scaled 0.2034 so its blades come out at the real 10.65 m radius. Kept: the
outside, the cabin with its benches, the cockpit and the weapon pylons. Split out and animated:
the five-blade main rotor and the three-blade port tail rotor. Added (the import has the holes
only): sliding doors for both side doors and the rear clamshells, all animated; the two pilots;
the game's door-gun stations with their gunners (from the game's previous Mi-8, our own geometry).
"""
import math

import bpy
import bmesh
from mathutils import Vector

import heli_lib as S
import heli_mech as M
import heli_ctl as C
import heli_pit as P

ID = "mi17"
K = 0.2034
SRC_ORIGIN = (0.4175, -4.182, -13.127)  # main rotor axis x, y and the bottom of the wheels (import frame)
TAIL_SRC = (-3.0, -66.7, 10.5)          # tail rotor hub (import frame)
OLD_GLB = "/tmp/sk/old/mi8_gunship.glb"  # git show 5bfd1e3:models/mi8_gunship.glb: door guns + gunners
OLD_MOUNT = {"L": Vector((-1.2, 2.74, 1.63)), "R": Vector((1.2, 2.74, 1.63))}
OLD_FLOOR = 0.80
# measured on the import (game frame) with down rays and wall rays
PILOT_SEATS = (Vector((-0.53, 4.05, 1.42)), Vector((0.53, 4.05, 1.42)))   # pans: commander left
PIT_FLOOR = 1.16
# the import's own sticks and pedal bars, and the collectives it lacks (heli_ctl.deck)
CONTROLS = {
    "cyclic": ((-0.09, 4.28, 1.02), (0.09, 4.499, 1.90)), "grip_down": 0.08,
    "collective_at": ((-0.285, 3.92, 1.40), (-0.285, 4.24, 1.53)),
    "bar": ((-0.24, 4.86, 1.14), (0.24, 5.00, 1.262)), "foot": (0.15, 4.885, 1.24),
}
DOOR_Y = (2.00, 3.15)                   # the side door openings (both sides on this import)
DOOR_Z = (1.07, 2.42)
REAR_Y = -2.20                          # where the pod ends (the clamshells hinge here)
REAR_D = 1.05                           # how far the clamshells bulge aft
BENCH_TOP = 1.59


def G(p):
    return Vector(((p[0] - SRC_ORIGIN[0]) * K, (p[1] - SRC_ORIGIN[1]) * K, (p[2] - SRC_ORIGIN[2]) * K))


def _split_parts(ob, test, name):
    """Move the loose parts of `ob` for which test(part) is true into a new object."""
    return S.mesh_from_parts(ob, test, name)


def build(src_path, old_glb=None):
    S.reset()
    old = _load_old(old_glb or OLD_GLB)
    src = S.load_src(src_path, S.fit_matrix(0.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0)))
    info = {"K": K}
    m = P.mats(soviet=True)
    root = S.empty("Mi17", (0, 0, 0), size=1.0)
    by = {o.name.split("_")[1] if "_" in o.name else o.name: o for o in src}
    info["src"] = sorted(by.keys())
    body = [o for o in src if "Body" in o.name][0]
    body.name = "Mi17_Body"
    S.matte([o for o in src if "Glass" not in o.name])
    glass = [o for o in src if "Glass" in o.name][0]
    glass.name = "Mi17_Glass"
    glass.data.materials.clear()
    glass.data.materials.append(S.glass_material("Mi17_Glass", (0.10, 0.13, 0.15), 0.26))
    for o in src:
        S.parent_keep(o, root)

    # --- main rotor: the parts above the cowlings that reach out past the hull, and the hub ------
    # the whole head spins: hub, blade cuffs, dampers, pitch links, mast top and swashplate (loose
    # parts above the cowling top close round the mast, or high up at the cuffs), not only the
    # blades and the hub centre; cowl handles and the fan cap further out stay on the body
    HEAD_Z = 3.86

    def is_main(p):
        cx, cy = (p.mn[0] + p.mx[0]) / 2, (p.mn[1] + p.mx[1]) / 2
        reach = max(math.hypot(p.mn[0], p.mn[1]), math.hypot(p.mx[0], p.mx[1]), math.hypot(p.mn[0], p.mx[1]), math.hypot(p.mx[0], p.mn[1]))
        return (p.mn[2] > 3.55 and 6.0 < reach < 11.0) or (p.mn[2] >= HEAD_Z and reach < 1.2 and p.verts >= 8) or (p.mn[2] >= 4.2 and reach < 3.0)
    rot = _split_parts(body, is_main, "Mi17_MainRotor")
    # small bits that touch no blade or hub part: cowl handles near the mast go back on the body,
    # the rest (tabs and weights hanging in the air out by the disc edge) are thrown away
    strays = M.drop_strays(rot, keep_as="Mi17_Strays")
    if strays is not None:
        S.split_faces(strays, lambda c, f: math.hypot(c.x, c.y) > 3.0, "Mi17_StraysFar")
        S.delete([S.obj("Mi17_StraysFar")])
        body = S.join(body.name, [body, strays])
    vs = S.verts_world(rot)
    hub, axis = S.rotor_axis(rot, 3.0)
    hub_vs = [v for v in vs if (v - hub).cross(axis).length < 0.35]
    hub_z = 0.5 * (min(v.z for v in hub_vs) + max(v.z for v in hub_vs))
    hub = hub + axis * ((hub_z - hub.z) / axis.z)
    info["hub"] = tuple(round(x, 3) for x in hub)
    info["main_axis"] = tuple(round(x, 4) for x in axis)
    info["main_r"] = round(max((v - hub).cross(axis).length for v in vs), 2)
    base = S.axis_empty("Mi17_Rotor", hub, axis, root, 1.0)
    spin = S.empty("Mi17_Rotor_Spin", hub, base, 0.8)
    S.parent_keep(rot, spin)

    # --- tail rotor: the parts round the port tail hub -------------------------------------------
    th = G(TAIL_SRC)

    def is_tail(p):
        c = Vector(((p.mn[0] + p.mx[0]) / 2, (p.mn[1] + p.mx[1]) / 2, (p.mn[2] + p.mx[2]) / 2))
        return p.mx[0] < th.x + 0.25 and (Vector((0, c.y, c.z)) - Vector((0, th.y, th.z))).length < 2.2 and c.y < th.y + 2.2
    tail = _split_parts(body, is_tail, "Mi17_TailRotor")
    tvs = S.verts_world(tail)
    th, tax = S.rotor_axis(tail, 1.0, (-1, 0, 0) if th.x < 0 else (1, 0, 0))
    info["tail_hub"] = tuple(round(x, 3) for x in th)
    info["tail_axis"] = tuple(round(x, 4) for x in tax)
    info["tail_r"] = round(max((v - th).cross(tax).length for v in tvs), 2)
    tbase = S.axis_empty("Mi17_TailRotor_Hub", th, tax, root, 0.5)
    tspin = S.empty("Mi17_TailRotor_Spin", th, tbase, 0.4)
    S.parent_keep(tail, tspin)
    info["body_bbox"] = [tuple(round(x, 2) for x in v) for v in S.bbox(body)]
    shell = [o for o in src if o.type == 'MESH' and "Glass" not in o.name and o.name in bpy.data.objects]
    ins = P.Inside(shell)
    m["skin"] = S.material("Mi17_DoorSkin", (0.24, 0.23, 0.15), rough=0.8)
    floor = ins.floor(0.0, 0.0, 1.8)
    hw = ins.wall(1.5, floor + 0.35, 1)[0]
    info["floor"] = round(floor, 3)
    info["cabin_hw"] = round(hw, 3)

    # --- pilots (the import has seats, sticks and panels) ---------------------------------------
    C.deck("Mi17", root, m, tuple(zip(("Mi17_Pilot_L", "Mi17_Pilot_R"), PILOT_SEATS)), CONTROLS, russian=True)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PILOT_SEATS[0]))

    # --- sliding doors in both side openings (the import has the holes, not the doors) -----------
    doors = {}
    for side, nm in ((-1, "L"), (1, "R")):
        verts, faces = [], []
        zs = [DOOR_Z[0] + (DOOR_Z[1] - DOOR_Z[0]) * k / 8 for k in range(9)]
        ys = [DOOR_Y[0] - 0.04, (DOOR_Y[0] + DOOR_Y[1]) / 2, DOOR_Y[1] + 0.04]
        for z in zs:
            w = max(ins.wall(DOOR_Y[0] - 0.12, z, side)[0] or hw, ins.wall(DOOR_Y[1] + 0.12, z, side)[0] or hw)
            for y in ys:
                verts.append((side * (w + 0.025), y, z))
        n = len(ys)
        for a in range(len(zs) - 1):
            for b in range(n - 1):
                q = (a * n + b, a * n + b + 1, (a + 1) * n + b + 1, (a + 1) * n + b)
                faces.append(q if side > 0 else tuple(reversed(q)))
        d_ = P.mesh("Mi17_CabinDoor_" + nm, verts, faces, m["skin"])
        S.solidify(d_, 0.03)
        S.apply_mods(d_)
        win = P.cyl("Mi17_DoorWindow_" + nm, (side * (hw + 0.06), (DOOR_Y[0] + DOOR_Y[1]) / 2, DOOR_Z[0] + 0.95),
                    (side * (hw + 0.02), (DOOR_Y[0] + DOOR_Y[1]) / 2, DOOR_Z[0] + 0.95), 0.17, mat=m["window"])
        d_ = S.join("Mi17_CabinDoor_" + nm, [d_, win])
        S.parent_keep(d_, root)
        doors[nm] = d_

    # --- rear clamshells (missing on the import: the pod is open at the back) ---------------------
    # The opening's edge is not a flat plane: the sill is at the floor (y ~ -2.1), the side edges
    # slope aft with height and the top runs under the boom (y ~ -4.9). Each rim point is found
    # where the outer skin ends along that line (a ray from behind just inside the skin), so the
    # shells close the real opening flush instead of sitting inside the pod with a hole below.
    rear = {}
    zc = 1.80
    for side, nm in ((-1, "L"), (1, "R")):
        rim = []
        for k in range(15):
            phi = math.radians(-90 + 180 * k / 14)
            dr = Vector((side * math.cos(phi), 0, math.sin(phi)))
            c_ = Vector((0.0, REAR_Y + 0.2, zc))       # just ahead of the sill, so the floor is there
            p_, _ = ins.ray(c_ + dr * 3.0, -dr, 3.0)
            q_, _ = ins.ray(c_, dr, 3.0)
            if q_ is not None and (p_ is None or (p_ - c_).length > (q_ - c_).length + 0.15):
                p_ = q_ + dr * 0.04
            if p_ is None:
                continue
            r_ = (Vector((p_.x, 0, p_.z)) - Vector((0, 0, zc))).length
            probe = Vector((0, 0, zc)) + dr * max(r_ - 0.05, 0.0)
            e_, _ = ins.ray(Vector((probe.x, -9.0, probe.z)), (0, 1, 0), 9.0 + REAR_Y + 0.3)
            ye = e_.y if e_ is not None else REAR_Y
            rim.append(Vector((p_.x, ye, p_.z)))
        zb, zt = rim[0].z, rim[-1].z
        yb, yt = rim[0].y, rim[-1].y

        def seam(z):
            u = min(max((z - zb) / max(zt - zb, 1e-3), 0.0), 1.0)
            return yb + (yt - yb) * u - 0.35 * math.sin(math.pi * u)
        verts, faces = [], []
        T = 6
        for r in rim:
            ys = seam(r.z)
            for t in range(T + 1):
                a = (t / T) * math.pi / 2
                verts.append((r.x * math.cos(a), r.y + (ys - r.y) * math.sin(a), r.z))
        for a in range(len(rim) - 1):
            for b in range(T):
                q = (a * (T + 1) + b, a * (T + 1) + b + 1, (a + 1) * (T + 1) + b + 1, (a + 1) * (T + 1) + b)
                faces.append(q if side < 0 else tuple(reversed(q)))
        d_ = P.mesh("Mi17_RearDoor_" + nm, verts, faces, m["skin"], smooth=True)

        def probe(p, side=side):
            # straight in from the side at the corner's height, a little ahead of the opening:
            # the side skin's paint carries on aft without crossing atlas seams
            z_ = min(max(p.z, zc - 0.85), zc + 0.75)
            return Vector((side * 3.0, REAR_Y + 0.5, z_)), Vector((-side, 0.0, 0.0))
        S.skin_uv_from(d_, body, probe)  # the pod's own camo carries on aft over the shells
        S.solidify(d_, -0.03)
        S.apply_mods(d_)
        S.parent_keep(d_, root)
        rear[nm] = d_
        sidek = sorted(range(len(rim)), key=lambda k: -abs(rim[k].x))[:5]     # the outer (side) edge
        d_["hinge"] = [tuple(rim[min(sidek)]), tuple(rim[max(sidek)])]
        info["rim_" + nm] = [tuple(round(x, 2) for x in rim[0]), tuple(round(x, 2) for x in rim[len(rim) // 2]), tuple(round(x, 2) for x in rim[-1])]

    # --- door guns and gunners from the game's previous Mi-8 --------------------------------------
    door_y = (DOOR_Y[0] + DOOR_Y[1]) / 2
    for s_ in ("L", "R"):
        sg = -1 if s_ == "L" else 1
        mount = Vector((sg * (hw - 0.02), door_y, floor + (OLD_MOUNT[s_].z - OLD_FLOOR)))
        delta = mount - OLD_MOUNT[s_]
        for n in ("DoorGun_Mount_" + s_, "DoorGunner_Rig_" + s_, "Mi8_GunnerSeat_" + s_):
            o = old.get(n)
            if o is not None:
                o.location = o.location + delta
                S.parent_keep(o, root)
                if n.startswith("Mi8_GunnerSeat"):
                    o.name = "Mi17_GunnerSeat_" + s_
        info["mount_" + s_] = tuple(round(x, 3) for x in mount)

    # squad seats on the import's four benches (seat top 1.59)
    seats = []
    for x in (-0.80, 0.80):
        for y in (-1.20, -0.72, -0.24, 0.22, 0.78, 1.32):
            seats.append((x, y, round(BENCH_TOP - 0.42, 2)))
    info["seats"] = seats
    build_clips(doors, rear)
    info["tris"] = sum(len(p.vertices) - 2 for o in root.children_recursive if o.type == 'MESH' for p in o.data.polygons)
    return root, info


def build_clips(doors, rear):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    S.clip(S.obj("Mi17_Rotor_Spin"), "Rotor_Spin", [(1, 0.0), (61, -4 * 2 * math.pi)], index=2)
    S.clip(S.obj("Mi17_TailRotor_Spin"), "TailRotor_Spin", [(1, 0.0), (61, 4 * 6 * 2 * math.pi)], index=2)
    L = DOOR_Y[1] - DOOR_Y[0]
    for nm, d_ in doors.items():
        sg = -1 if nm == "L" else 1
        p0 = d_.location.copy()
        S.clip(d_, "CabinDoor_%s_Open" % nm, [(1, tuple(p0)), (12, tuple(p0 + Vector((sg * 0.06, -0.05, 0)))),
                                               (61, tuple(p0 + Vector((sg * 0.06, -L - 0.05, 0))))], path="location", interp='BEZIER')
    for nm, d_ in rear.items():
        sg = -1 if nm == "L" else 1
        # hinge at the door's outer edge (it slopes aft with height, like the opening)
        hb, ht = (Vector(v) for v in d_["hinge"])
        # halfway between the sloping edge and upright: along the edge the shells swing down
        # under the belly; upright they would cut into the pod sides
        ax = ((ht - hb).normalized() + Vector((0, 0, 1))).normalized()
        piv = S.axis_empty("Mi17_RearDoorHinge_" + nm, (hb + ht) * 0.5, ax, S.obj("Mi17"), 0.1)
        S.parent_keep(d_, piv)
        # right round, back along the pod: at 100 deg their lower tips still stood in the way out
        S.clip(piv, "RearDoors_Open", [(1, 0.0), (61, math.radians(160) * sg)], index=2, interp="BEZIER")
    sc.frame_set(1)


def _load_old(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    keep = ("DoorGun_Mount_", "DoorGunner_Rig_", "Mi8_GunnerSeat_")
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


VIEWS = [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
         ("side", (-1.0, 0.0, 0.0), 40, None), ("top", (0.0, 0.0, 1.0), 40, None)]


def previews(out, info):
    S.preview(out, VIEWS, centre=(0, -2.0, 2.2), dist=26)
    S.obj("Mi17_Glass").hide_render = True
    S.preview(out, [("cut_side", (-1, 0.0, 0.0), 40, (0, 0.5, 1.8)), ("rotor_top", (0, 0, 1), 40, (0, 0, 4))],
              dist=9, hide=("Mi17_Body",))
    S.obj("Mi17_Pilot_L").hide_render = True
    pe = info["pilot_eye"]
    S.preview(out, [("eye_pilot", (0, 1, -0.15), 14, pe), ("eye_pilot_r", (-0.4, 1, -0.15), 14, pe)], dist=1.0)
    S.obj("Mi17_Pilot_L").hide_render = False
    S.preview(out, [("rear_closed", (-0.5, -1, 0.1), 40, (0.0, -3.0, 1.6))], dist=7)
    bpy.context.scene.frame_set(61)
    S.preview(out, [("rear_low", (0, -1, -0.02), 40, (0.0, -3.0, 1.2)), ("port_door", (-1, 0.2, 0.1), 40, (-1.0, 2.5, 1.8)),
                    ("stbd_door", (1, 0.2, 0.1), 40, (1.0, 2.5, 1.8)), ("eye_cab", (0, -1, -0.1), 14, (0.0, 3.0, 2.2))], dist=6)

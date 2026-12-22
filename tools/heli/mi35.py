"""Mi-35M Hind E (game id mi35) from "Russian Mil Mi-35M" by 42manako
(https://sketchfab.com/3d-models/russian-mil-mi-35m-cf353814ef14488599336f752b85d5d4), CC-BY-4.0.

The import is nose +Y, Z up; scaled 0.856 so its blades come out at the real 8.65 m radius (which
also gives the real 17.5 m fuselage). Kept: the whole outside, its cabin and its weapons. Split out
and animated: the five-blade main rotor, the port tail rotor, the GSh-23V gun on its NPPU-23 mount
(yaw + pitch nodes), the upper and lower halves of both cabin doors (the upper swings up, the
lower down into a step), the eight 9M120 Ataka tubes (one node each, hidden when fired). The
import's cockpits are a few grey boxes: stripped and rebuilt (heli_pit): the gunner in the nose
behind his sight, the pilot behind and higher with his panel of round gauges, both with armoured
seats, sticks that move (Cyclic_*, Collective) and Soviet turquoise paint.
"""
import math

import bpy
from mathutils import Vector

import heli_lib as S
import heli_pit as P

ID = "mi35"
K = 0.856
SRC_ORIGIN = (0.04, 0.94, -1.02)        # main rotor axis x, y and the bottom of the wheels (import frame)
GLASS = ("Glass", "Mi35_Glass")


def G(p):
    """Import frame -> game frame."""
    return Vector(((p[0] - SRC_ORIGIN[0]) * K, (p[1] - SRC_ORIGIN[1]) * K, (p[2] - SRC_ORIGIN[2]) * K))


# --- cockpit layout (game frame, measured on the stripped hull) ----------------------------------
PIT_BOX = ((-0.95, 2.55, 0.35), (0.95, 5.75, 3.0))
GUN_SEAT = Vector((0.0, 4.20, 1.10))      # gunner's seat pan (front cockpit)
GUN_FLOOR = 0.98
PIL_SEAT = Vector((0.0, 3.12, 1.60))      # pilot's seat pan (rear cockpit, a step higher)
PIL_FLOOR = 1.27
MID_Y = 3.92                              # the armoured wall between the cockpits
AFT_Y = 2.66                              # the pilot's back wall
FWD_Y = 5.05                              # the gunner's front wall (behind the sight's optics)


def _bbox_in(p, lo, hi):
    return all(lo[i] <= p.mn[i] and p.mx[i] <= hi[i] for i in range(3))


def build(src_path):
    S.reset()
    src = S.load_src(src_path, S.fit_matrix(0.0, K, SRC_ORIGIN, (0.0, 0.0, 0.0)))
    by = {o.name[4:]: o for o in src}
    m = P.mats(soviet=True)
    info = {"K": K}
    root = S.empty("Mi35", (0, 0, 0), size=1.0)

    # glass: the import's panes are opaque blue; ours are tinted see-through and named so they crack
    glass = S.glass_material("Mi35_Glass", (0.10, 0.13, 0.16), 0.26)
    by["Object_8"].data.materials.clear()
    by["Object_8"].data.materials.append(glass)

    # --- rotors ---------------------------------------------------------------------------------
    rot = by.pop("Object_14")
    tail = S.mesh_from_parts(rot, lambda p: p.centre().y < -8.0, "Mi35_TailRotor")
    hub_vs = [v for v in S.verts_world(rot) if math.hypot(v.x, v.y) < 0.35]
    hub_z = 0.5 * (min(v.z for v in hub_vs) + max(v.z for v in hub_vs))
    rot.name = "Mi35_MainRotor"
    S.solidify(rot, 0.02)
    tb = S.bbox(tail)
    tvs = S.verts_world(tail)
    tc = Vector((0.0, (tb[0].y + tb[1].y) / 2, (tb[0].z + tb[1].z) / 2))
    far = [v for v in tvs if (Vector((0, v.y, v.z)) - tc).length > 0.8]
    tail_hub = Vector((sum(v.x for v in far) / len(far), tc.y, tc.z))
    base = S.empty("Mi35_Rotor", (0, 0, hub_z), root, 1.0)
    spin = S.empty("Mi35_Rotor_Spin", (0, 0, hub_z), base, 0.8)
    S.parent_keep(rot, spin)
    tbase = S.empty("Mi35_TailRotor_Hub", tail_hub, root, 0.5)
    tspin = S.empty("Mi35_TailRotor_Spin", tail_hub, tbase, 0.4)
    S.parent_keep(tail, tspin)
    info["hub_z"] = round(hub_z, 3)
    info["tail_hub"] = tuple(round(x, 3) for x in tail_hub)
    rvs = S.verts_world(rot)
    info["main_r"] = round(max(math.hypot(v.x, v.y) for v in rvs), 2)
    info["tail_r"] = round(max((Vector((0, v.y, v.z)) - Vector((0, tail_hub.y, tail_hub.z))).length for v in tvs), 2)

    # --- GSh-23V on the NPPU-23 mount --------------------------------------------------------------
    gun_lo, gun_hi = G((-0.5, 6.60, -0.6)), G((0.5, 9.0, 0.0))
    gun = S.mesh_from_parts(by["Object_11"], lambda p: _bbox_in(p, gun_lo, gun_hi), "DoorGun_Gun_L")
    cheek_lo, cheek_hi = G((-0.36, 6.50, -0.42)), G((0.36, 7.01, -0.05))
    cheeks = S.mesh_from_parts(by["Object_10"], lambda p: _bbox_in(p, cheek_lo, cheek_hi) and p.verts <= 6, "Mi35_GunCheeks")
    pivot = G((0.02, 6.80, -0.28))
    mount = S.empty("DoorGun_Mount_L", pivot, root, 0.15)
    yaw = S.empty("DoorGun_Yaw_L", pivot, mount, 0.12)
    pitch = S.empty("DoorGun_Pitch_L", pivot, yaw, 0.10)
    for k, v in (("yaw_min_deg", -60.0), ("yaw_max_deg", 60.0), ("pitch_min_deg", -40.0), ("pitch_max_deg", 13.0)):
        yaw[k] = v
    S.parent_keep(gun, pitch)
    if cheeks:
        S.parent_keep(cheeks, yaw)
    gvs = S.verts_world(gun)
    tip = max(v.y for v in gvs)
    bz = [v.z for v in gvs if v.y > tip - 0.08]
    bx = [v.x for v in gvs if v.y > tip - 0.08]
    muzzle = Vector((0.5 * (min(bx) + max(bx)), tip, 0.5 * (min(bz) + max(bz))))
    flash = P.cyl("DoorGun_Flash_L", muzzle, muzzle + Vector((0, 0.45, 0)), 0.10, 0.01, segs=10, mat=m["flash"])
    S.parent_keep(flash, pitch)
    info["gun_pivot"] = tuple(round(x, 3) for x in pivot)
    info["muzzle_from_pivot"] = tuple(round(x, 3) for x in (muzzle - pivot))

    # --- Ataka tubes: one node per missile --------------------------------------------------------
    kok = by["Object_6"]
    parts, _ = S.parts_of(kok)
    tubes = sorted({(round(p.centre().x, 2), round(p.centre().z, 2)) for p in parts if p.size().y > 1.5})
    # upper pair first (inboard, then outboard), then the lower: port, starboard alternately
    zmid = 0.5 * (min(t[1] for t in tubes) + max(t[1] for t in tubes))
    upper = sorted([t for t in tubes if t[1] > zmid], key=lambda t: (abs(t[0]), t[0]))
    lower = sorted([t for t in tubes if t[1] <= zmid], key=lambda t: (abs(t[0]), t[0]))
    order = upper + lower
    muzzles = []
    for i, (tx, tz) in enumerate(order):
        ob = S.mesh_from_parts(kok, lambda p, tx=tx, tz=tz: math.hypot(p.centre().x - tx, p.centre().z - tz) < 0.12, "Mi35_Ataka_%d" % (i + 1))
        if ob is None:
            continue
        S.parent_keep(ob, root)
        b = S.bbox(ob)
        muzzles.append((round(tx, 2), round(b[1].y, 2), round(tz, 2)))
    info["ataka"] = muzzles

    # --- rocket pods (B-8V20, 20 x S-8) ---------------------------------------------------------
    pods = [p for p in S.parts_of(by["Object_13"])[0] if p.size().y > 1.2]
    info["pods"] = [(round(p.centre().x, 2), round(p.mx[1], 2), round(p.centre().z, 2)) for p in pods]

    # --- cabin doors: upper half swings up, lower half down into a step --------------------------
    doors = {}
    for sfx, side in (("L", -1), ("R", 1)):
        lo = G((0.88 if side > 0 else -1.16, 1.33, 0.33))
        hi = G((1.16 if side > 0 else -0.88, 2.99, 1.70))
        mid_z = G((0, 0, 1.035)).z
        for half, test in (("Up", lambda p: p.centre().z > mid_z), ("Low", lambda p: p.centre().z <= mid_z)):
            pieces = []
            for n in ("Object_9", "Object_12", "Object_10"):
                ob = S.mesh_from_parts(by[n], lambda p, lo=lo, hi=hi, test=test: _bbox_in(p, lo, hi) and test(p), "tmp_%s_%s%s" % (n, half, sfx))
                if ob is not None:
                    pieces.append(ob)
            d = S.join("Mi35_CabinDoor_%s_%s" % (half, sfx), pieces)
            if d is not None:
                doors[(half, sfx)] = d
    info["doors"] = {"%s_%s" % k: tuple(round(x, 2) for x in S.bbox(v)[0]) + tuple(round(x, 2) for x in S.bbox(v)[1]) for k, v in doors.items()}

    # --- the body: everything else; strip the import's cockpits ----------------------------------
    S.decimate(by["Object_3"], 0.2)          # 37k-triangle exhaust grilles
    glass_ob = by.pop("Object_8")
    glass_ob.name = "Mi35_Glass"
    body = S.join("Mi35_Body", [o for n, o in by.items() if n != "Object_12"])
    cabin = by["Object_12"]
    cabin.name = "Mi35_Cabin_Interior"
    S.parent_keep(body, root)
    S.parent_keep(cabin, root)
    S.parent_keep(glass_ob, root)
    info["pit_faces_cut"] = P.strip_unseen(body, PIT_BOX, glass=GLASS, blockers=[glass_ob])
    # the import's own bits of panel frame and stick in front of the pilot (seen through the glass,
    # so strip_unseen keeps them) cut across the new gauges: the space ahead of him is ours
    info["pit_front_cut"] = P.delete_faces_in(body, ((-0.38, PIL_SEAT.y + 0.20, PIL_SEAT.z + 0.02), (0.38, MID_Y - 0.01, PIL_SEAT.z + 0.70)))
    ins = P.Inside([body, glass_ob], glass=GLASS)
    # door openings: the skin behind the closed doors is cut so the open doors show the cabin
    for (half, sfx), d in doors.items():
        b = S.bbox(d)
        info.setdefault("door_cut", 0)
        info["door_cut"] += P.delete_faces_in(body, ((b[0].x - 0.06, b[0].y + 0.02, b[0].z + 0.02), (b[1].x + 0.06, b[1].y - 0.02, b[1].z - 0.02)),
                                              test=lambda c, f: abs(f.normal.x) > 0.6)
    pit = build_cockpits(ins, m, root, info)
    build_clips(doors)
    info["tris"] = sum(len(p.vertices) - 2 for o in root.children_recursive if o.type == 'MESH' for p in o.data.polygons)
    return root, info


def build_cockpits(ins, m, root, info):
    parts, dials = [], []
    # walls follow the hull's inside; floors, the wall between the pits and the pilot's back wall
    def hw(y, z, cap=0.75):
        w = [ins.wall(y, z, s)[0] for s in (1, -1)]
        w = [v for v in w if v is not None]
        return min(min(w) if w else cap, cap) - 0.02

    for y0, y1, fl, nm, top in ((AFT_Y, MID_Y - 0.15, PIL_FLOOR, "R", PIL_SEAT.z + 0.55), (MID_Y + 0.05, FWD_Y, GUN_FLOOR, "F", GUN_SEAT.z + 0.50)):
        ys = [y0 + (y1 - y0) * i / 8 for i in range(9)]
        verts, faces = [], []
        for i, y in enumerate(ys):
            w = hw(y, fl + 0.05)
            verts += [(-w, y, fl), (w, y, fl)]
        for i in range(len(ys) - 1):
            faces.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
        parts.append(P.mesh("Mi35_Pit_Floor" + nm, verts, faces, m["floor"]))
        # liners, floor to sill each side
        for side in (1, -1):
            parts.append(P.liner("Mi35_Pit_Liner%s%d" % (nm, side), ins, ys, side, lambda y, fl=fl: fl,
                                 lambda y, fl=fl, side=side, top=top: ins.sill(y, side, fl + 0.1, top), m["interior"], cap=0.75, smooth=True, flat_sill=True))
    for y, z0, z1, nm, mat in ((AFT_Y, PIL_FLOOR - 0.02, 2.62, "Aft", "armour"), (MID_Y, GUN_FLOOR - 0.02, PIL_FLOOR + 0.02, "Step", "interior"),
                               (FWD_Y, GUN_FLOOR - 0.02, 1.55, "Fwd", "interior")):
        pts = ins.section(y, z0, z1, 0.015, 0.03, 0.75)
        if len(pts) > 2:
            parts.append(_fan("Mi35_Pit_Wall" + nm, pts, y, m[mat]))
    # the armoured glass/steel screen between the cockpits up to the gunner's canopy roof
    pts = ins.section(MID_Y + 0.02, PIL_FLOOR, 2.05, 0.02, 0.03, 0.75)
    if len(pts) > 2:
        parts.append(_fan("Mi35_Pit_Mid", pts, MID_Y + 0.02, m["armour"]))

    # --- pilot (rear): main panel of round gauges, glareshield, ASP-17V gunsight reflector
    pf = P.Face((0.0, MID_Y - 0.05, PIL_SEAT.z + 0.43), math.radians(12))
    # Mi-35M: two MFI displays either side, the standby round instruments down the middle and a
    # row of small engine gauges under them
    parts.append(pf.box("Mi35_Panel_R", 0.0, 0.0, 0.0, (0.78, 0.36, 0.08), m["panel"], bevel=0.01))
    for k in (-1, 1):
        parts += P.mfd("Mi35_MFD_R%d" % k, pf, k * 0.235, 0.035, 0.24, 0.21, m, page=0 if k < 0 else 1)
    for j, (u, v, r) in enumerate(((0.0, 0.115, 0.034), (0.0, 0.035, 0.030), (0.0, -0.045, 0.030))):
        p, dl = P.gauge("Mi35_Panel_R_C%d" % j, pf, u, v, r, m)
        parts += p
        dials.append(dl)
    for j in range(7):
        p, dl = P.gauge("Mi35_Panel_R_E%d" % j, pf, -0.30 + j * 0.10, -0.135, 0.022, m)
        parts += p
        dials.append(dl)
    parts.append(pf.box("Mi35_Panel_R_Glare", 0.0, 0.20, 0.10, (0.80, 0.03, 0.20), m["dark"], bevel=0.008))
    parts.append(P.box("Mi35_Panel_R_Ped", (0.0, MID_Y - 0.12, (PIL_FLOOR + PIL_SEAT.z + 0.25) / 2), (0.24, 0.14, PIL_SEAT.z + 0.25 - PIL_FLOOR), m["panel"], bevel=0.01))
    # (no ASP reflector sight on the glareshield: it read as a box poking up in the pilot's view)
    parts += P.switch_row("Mi35_Panel_R_Sw", pf, -0.34, 0.34, -0.21, 9, m)
    # --- gunner (front): the KPS-53AV sight's hood in front of his face, the gun's handgrips
    gf = P.Face((0.0, FWD_Y - 0.04, GUN_SEAT.z + 0.35), math.radians(8))
    p, d = P.gauge_panel("Mi35_Panel_F", gf, 0.62, 0.22, [[1, 1, 1, 1]], m, r=0.034)
    parts += p
    dials += d
    # below his line of sight (the game's gun view looks over it)
    sight = Vector((0.0, GUN_SEAT.y + 0.55, GUN_SEAT.z + 0.42))
    parts.append(P.box("Mi35_Sight_Body", sight + Vector((0, 0.10, -0.06)), (0.20, 0.26, 0.20), m["panel"], bevel=0.02))
    # Mi-35M: the sight's TV/thermal picture on a monitor on top of it (the game shows the live
    # sight camera on its screen: AircraftDef.sight_display, centre (0, 4.755, 1.6545) here)
    mf = P.Face((0.0, 4.78, 1.64), math.radians(30))
    parts += P.mfd("Mi35_SightMFD", mf, 0.0, 0.0, 0.24, 0.20, m, page=3)
    parts.append(P.box("Mi35_SightMFD_Mount", (0.0, 4.80, 1.585), (0.12, 0.10, 0.05), m["panel"], bevel=0.01))
    parts.append(P.cyl("Mi35_Sight_Column", sight + Vector((0, 0.10, -0.18)), Vector((0, sight.y + 0.12, GUN_FLOOR)), 0.05, segs=10, mat=m["panel"]))
    for k in (1, -1):
        g0 = sight + Vector((k * 0.17, -0.02, -0.14))
        parts.append(P.cyl("Mi35_Sight_Arm%d" % k, sight + Vector((k * 0.11, 0.04, -0.12)), g0, 0.014, segs=6, mat=m["metal"]))
        parts.append(P.cyl("Mi35_Sight_Grip%d" % k, g0, g0 + Vector((k * 0.02, -0.06, -0.11)), 0.024, 0.027, segs=10, mat=m["dark"]))

    # side consoles
    for tag, s, fl, y0, y1, top in (("R", PIL_SEAT, PIL_FLOOR, AFT_Y + 0.10, MID_Y - 0.12, PIL_SEAT.z + 0.25),
                                    ("F", GUN_SEAT, GUN_FLOOR, MID_Y + 0.10, FWD_Y - 0.10, GUN_SEAT.z + 0.22)):
        for k in (1, -1):
            w = hw((y0 + y1) / 2, top - 0.05) - 0.07
            parts.append(P.box("Mi35_Pit_Con%s%d" % (tag, k), (k * w, (y0 + y1) / 2, (top + fl) / 2), (0.14, y1 - y0, top - fl), m["panel"], bevel=0.01))
            for r in range(int((y1 - y0) / 0.12)):
                for c in range(3):
                    parts.append(P.box("Mi35_Pit_Con%s%d_Sw%d%d" % (tag, k, r, c), (k * (w - 0.04 + c * 0.04), y0 + 0.07 + r * 0.12, top + 0.01), (0.022, 0.012, 0.02), m["button"]))
        parts += P.seat("Mi35_Seat_" + tag, s, fl, m)

    # flight controls in both cockpits (the gunner can fly too)
    cyc, col = [], []
    for tag, s, fl in (("R", PIL_SEAT, PIL_FLOOR), ("F", GUN_SEAT, GUN_FLOOR)):
        p, cp, lp = P.controls("Mi35_Ctl" + tag, s, fl, m, root)
        parts += p
        cyc.append(cp)
        col.append(lp)
    pilot = P.crew("Mi35_Pilot", PIL_SEAT, PIL_FLOOR, m, ((0.42, 0.20, 0.0), (0.24, 0.14, -0.30)), russian=True)
    gunner = P.crew("DoorGunner_L", GUN_SEAT, GUN_FLOOR, m, ((0.42, 0.26, 0.18), (0.42, 0.26, -0.18)), russian=True, legs=0.58)
    dials += [o for o in parts if o.name.endswith("_Screen")]     # UV'd: kept out of the box join
    parts = [o for o in parts if not o.name.endswith("_Screen")]
    pit = S.join("Mi35_Pit", parts)
    dl = S.join("Mi35_PitDials", dials)            # kept apart: joining into UV-less boxes loses the UVs
    for o in (pit, dl, pilot, gunner):
        S.parent_keep(o, root)
    info["pilot_eye"] = tuple(round(x, 3) for x in P.eye_of(PIL_SEAT))
    info["gunner_eye"] = tuple(round(x, 3) for x in P.eye_of(GUN_SEAT))
    info["sight_eye"] = tuple(round(x, 3) for x in sight + Vector((0, 0.25, 0.02)))
    build_cockpits.controls = (cyc, col)
    return pit


def _fan(name, pts, y, mat):
    """A cross-section outline [(x, z)] filled as a fan from its centre: as one n-gon the concave
    outline triangulated into spikes reaching across the cockpit."""
    cx = sum(p[0] for p in pts) / len(pts)
    cz = sum(p[1] for p in pts) / len(pts)
    verts = [(cx, y, cz)] + [(x, y, z) for x, z in pts]
    n = len(pts)
    faces = [(0, 1 + k, 1 + (k + 1) % n) for k in range(n)]
    return P.mesh(name, verts, faces, mat)


def build_clips(doors):
    sc = bpy.context.scene
    sc.render.fps = 30
    sc.frame_start, sc.frame_end = 1, 61
    # Soviet rotor: clockwise seen from above. One turn per clip.
    S.clip(S.obj("Mi35_Rotor_Spin"), "Rotor_Spin", [(1, 0.0), (61, -2 * math.pi)], index=2)
    # port tail rotor, ~1120 rpm against 240: about five turns per main turn
    S.clip(S.obj("Mi35_TailRotor_Spin"), "TailRotor_Spin", [(1, 0.0), (61, 5 * 2 * math.pi)], index=0)
    for (half, sfx), d in doors.items():
        side = 1 if sfx == "R" else -1
        b = S.bbox(d)
        # hinge on the outer top edge (upper half) or the outer bottom edge (lower half)
        hinge = Vector((b[1].x if side > 0 else b[0].x, (b[0].y + b[1].y) / 2, b[1].z if half == "Up" else b[0].z))
        piv = S.empty("Mi35_CabinDoorHinge_%s_%s" % (half, sfx), hinge, S.obj("Mi35"), 0.1)
        S.parent_keep(d, piv)
        # about +Y (right-handed): the upper half's free (bottom) edge swings out and up, the lower
        # half's free (top) edge out and down
        ang = math.radians(-80 if half == "Up" else 95) * side
        S.clip(piv, "CabinDoor_%s_Open" % sfx, [(1, 0.0), (61, ang)], index=1, interp='BEZIER')
    cyc, col = build_cockpits.controls
    P.control_clips(cyc, col)
    sc.frame_set(1)


VIEWS = [("front34", (0.75, 1.0, 0.35), 40, None), ("rear34", (-0.8, -1.0, 0.45), 40, None),
         ("side", (-1.0, 0.0, 0.0), 40, None), ("front", (0.0, 1.0, 0.05), 40, None)]


def previews(out, info):
    S.preview(out, VIEWS, centre=(0, -1.5, 2.0), dist=22)
    S.obj("Mi35_Glass").hide_render = True
    pe, ge = info["pilot_eye"], info["gunner_eye"]
    S.preview(out, [("eye_pilot", (0, 1, -0.25), 16, pe), ("eye_gunner", (0, 1, -0.3), 16, ge),
                    ("eye_pilot_r", (1, 0.6, -0.2), 16, pe), ("eye_gunner_l", (-1, 0.5, -0.3), 16, ge),
                    ("pit_side", (-1, 0.15, 0.25), 32, (0, 3.9, 1.7))], dist=8)
    bpy.context.scene.frame_set(61)
    S.preview(out, [("doors_open_r", (1, 0.5, 0.15), 26, (0.6, 1.0, 1.6)), ("doors_open_l", (-1, -0.3, 0.1), 26, (-0.6, 1.0, 1.6)),
                    ("eye_cabin", (0, -1, -0.15), 14, (0.0, 1.9, 1.9))], dist=9)
    bpy.context.scene.frame_set(1)

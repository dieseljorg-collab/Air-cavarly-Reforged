"""Small details for the Little Bird, run by build_littlebird.py (exec'd in its namespace, after
the airframe, cockpit and both fits exist and before the animations are keyed).

Exterior: access-panel seams, hinges and handles, fuel filler, static ports, pitot, antennas,
landing/search light, formation lights, cowl intake screen, oil-cooler outlet, boom stencils,
skid wear plates and ground-handling wheel mounts, rotor pitch links and blade tip caps.
Cockpit: radio stack and switch rows, annunciators, overhead breaker strip, seat belts, crew
armour plates on the seat backs, fire extinguisher, map case.
Weapons: M134 delinker and ejection chutes, pod nose fairings and HE bands, crossbeam clamps.
Benches: grab handles, seat straps, footrest grip tape.
"""

M_YELLOW = mat("LB_HEBand", (0.75, 0.55, 0.05), 0.6)
M_SWITCH = mat("LB_Switch", (0.55, 0.55, 0.55), 0.3, 0.7)
M_AMBER = mat("LB_Annunciator", (0.6, 0.35, 0.02), 0.4, emit=(0.8, 0.45, 0.05))
M_STRAP = mat("LB_Strap", (0.12, 0.13, 0.10), 0.9)
M_RUBBER = mat("LB_Rubber", (0.02, 0.02, 0.02), 0.9)
M_LENS = mat("LB_Lens", (0.85, 0.85, 0.8), 0.05, 0.2)
M_FORM = mat("LB_FormationLight", (0.25, 0.55, 0.25), 0.4, emit=(0.15, 0.6, 0.2))

def on_side(y, z, sg, out=0.0):
    """Skin point on side `sg` at (y, z), pushed `out` metres along the skin normal."""
    p = Vector((side_x(y, z, sg), y, z))
    return p + normal_at(p) * out, normal_at(p)

def skin_box(y, z, sg, size, m, out=0.0, M=None):
    """A small box sitting on the side skin, oriented to the local normal (size: along the
    normal, along Y, along Z)."""
    p, n = on_side(y, z, sg, out)
    up = Vector((0, 0, 1))
    t = n.cross(up).normalized()
    if t.length < 0.1:
        t = Vector((0, 1, 0))
    u = t.cross(n).normalized()
    R = Matrix((n, t, u)).transposed()
    V, F = box((0, 0, 0), size)
    V = [p + R @ Vector(v) + n * (size[0] * 0.5) for v in V]
    (M or ext).add(V, F, m, smooth=False)

ext = MB()

# ---- seams: belly access panels, nose avionics door, cowl and boom fairing lines ------------
for sg in (1, -1):
    # fuel filler on the right side only, oil-tank access on the left, battery door low on the nose
    if sg > 0:
        p, n = on_side(-0.95, 1.05, sg, 0.002)
        ext.add(*xform(cyl((0, 0, 0), (0, 0, 0.008), 0.045, 14), Matrix.Translation(p) @ n.to_track_quat('Z', 'Y').to_matrix().to_4x4()), M_DARK)
    pl = round_poly([(1.30, 0.62), (1.30, 0.74), (0.95, 0.70), (0.95, 0.56)], 0.03)
    strip([Vector((side_x(q.x, q.y, sg), q.x, q.y)) for q in sample_poly(pl, 0.03)], 0.010, lift=0.002, crown=0.0015, closed=True)
    # lower rear access panel (fuel cell) and the engine access door
    pl = round_poly([(-0.35, 0.55), (-0.35, 0.95), (-0.85, 0.95), (-0.85, 0.60)], 0.04)
    strip([Vector((side_x(q.x, q.y, sg), q.x, q.y)) for q in sample_poly(pl, 0.035)], 0.010, lift=0.002, crown=0.0015, closed=True)
    # rear door hinges (front edge) and handle
    for zz in (1.05, 1.80):
        yy = 0.62 - (zz - 0.78) / (2.02 - 0.78) * 0.32 - 0.03
        skin_box(yy, zz, sg, (0.018, 0.04, 0.07), M_METAL)
    skin_box(-0.20, 1.35, sg, (0.015, 0.10, 0.025), M_METAL, M=door_mb)
    # front door hinge halves left on the post (the doors are off)
    for zz in (1.10, 1.75):
        yy = door_front_y(zz) + 0.035
        skin_box(yy, zz, sg, (0.016, 0.03, 0.06), M_METAL)
    # static ports and a drain mast
    skin_box(-0.45, 1.45, sg, (0.004, 0.035, 0.035), M_LENS)
    # step plate let into the skin under each front door sill
    skin_box(1.05, 0.62, sg, (0.006, 0.16, 0.05), M_RUBBER)

# belly seams
for yy in (1.2, 0.45, -0.35, -1.10):
    pts = []
    for k in range(25):
        th = math.pi * 0.62 + (math.pi * 0.76) * k / 24
        pts.append(section(yy, th))
    strip(pts, 0.010, lift=0.002, crown=0.0015)
# cowl seams: doghouse access doors (top, both sides)
for sg in (1, -1):
    pts = [Vector((sg * 0.285, yy, 2.15)) for yy in [-0.15 - k * 0.05 for k in range(26)]]
    ext.add(*tube(pts, 0.004, 4, cap=False), M_FRAME)
# boom: rivet band lines and the drive-shaft cover seam on top
for yy in (-3.2, -3.9, -4.5):
    ring = boom_ring(yy, 32)
    ext.add(*tube([q + normal_at(q) * 0.002 for q in ring + ring[:1]], 0.003, 4, cap=False), M_FRAME)

# ---- pitot tube (on the canopy roof frame), antennas, lights --------------------------------
pz = top_z(1.55, 0.0)
ext.add(*cyl((0.0, 1.50, pz), (0.0, 1.50, pz + 0.07), 0.012, 8), M_METAL)
ext.add(*cyl((0.0, 1.50, pz + 0.065), (0.0, 1.70, pz + 0.065), 0.008, 8), M_METAL)
# UHF blade on the cowl, GPS puck, VHF whip at the boom root, ADF sense wire to the fin
ext.add(*slab([(-0.55, 0.0), (-0.80, 0.0), (-0.84, 0.16), (-0.70, 0.16)], 0.010, 'x'), M_FRAME, smooth=False)
for i in range(len(ext.v) - 8, len(ext.v)):
    ext.v[i] = (ext.v[i][0], ext.v[i][1], ext.v[i][2] + 2.355)
ext.add(*cyl((0, -1.05, 2.34), (0, -1.05, 2.36), 0.05, 14), M_DARK)
ext.add(*cyl((0.0, -2.75, 1.81), (0.0, -2.95, 2.25), 0.004, 5), M_FRAME)
ext.add(*tube([(0, -2.70, 1.82), (0, -3.6, 1.95), (0, -4.48, 1.62)], 0.002, 4, cap=False), M_FRAME)
# landing light and searchlight under the nose
for (yy, xx, r) in ((1.70, 0.20, 0.055), (1.45, -0.22, 0.065)):
    bz = bottom_z(yy, xx)
    ext.add(*cyl((xx, yy, bz + 0.01), (xx, yy, bz - 0.05), r, 14), M_DARK)
    ext.add(*cyl((xx, yy, bz - 0.049), (xx, yy, bz - 0.055), r * 0.85, 14), M_LENS)
# formation light strips (boom, both sides) and the tail position light
for sg in (1, -1):
    for yy in (-3.0, -4.1):
        # strip laid on the skin so it follows the boom's slope and taper
        V, F, n = [], [], 7
        for i in range(n):
            y = yy - 0.11 + 0.22 * i / (n - 1)
            hgt = (ZT(y) - ZB(y)) * 0.5
            dth = 0.0125 / hgt
            for th in (sg * (math.pi / 2 - dth), sg * (math.pi / 2 + dth)):
                q = section(y, th)
                V.append(q + normal_at(q) * 0.004)
                V.append(q + normal_at(q) * 0.0005)
        for i in range(n - 1):
            a, b = 4 * i, 4 * (i + 1)
            quads = [(a, b, b + 2, a + 2), (a, a + 1, b + 1, b), (a + 2, b + 2, b + 3, a + 3)]
            for f in quads:
                F.append(f if sg > 0 else tuple(reversed(f)))
        F.append((0, 2, 3, 1) if sg > 0 else (1, 3, 2, 0))
        e = 4 * (n - 1)
        F.append((e, e + 1, e + 3, e + 2) if sg > 0 else (e + 2, e + 3, e + 1, e))
        ext.add(V, F, M_FORM, smooth=False)
    skin_box(0.10, 1.95, sg, (0.006, 0.18, 0.02), M_FORM)
# engine air intake screen on the cowl front, oil-cooler outlet under the exhaust
for sg in (1, -1):
    for k in range(5):
        ext.add(*box((sg * 0.255, -0.06 - k * 0.022, 2.24), (0.07, 0.008, 0.12)), M_FRAME, smooth=False)
ext.add(*box((0, -1.62, 1.95), (0.22, 0.02, 0.09), (math.radians(-35), 0, 0)), M_DARK, smooth=False)
for k in range(4):
    ext.add(*box((0, -1.625, 1.92 + k * 0.02), (0.20, 0.006, 0.004), (math.radians(-35), 0, 0)), M_FRAME, smooth=False)
# tail-rotor guard (the J has a small tubular guard on the ventral fin)
ext.add(*tube([(0, -4.60, 1.05), (-0.10, -4.95, 0.95), (-0.12, -5.25, 1.05)], 0.008, 6), M_METAL)

# ---- rotor: pitch links, damper cans, blade tip caps (added to the rotor so they spin) -----
rot_extra = MB()
for k in range(5):
    a = 2 * math.pi * k / 5
    R = Matrix.Rotation(a, 4, 'Z')
    rot_extra.add([R @ v for v in cyl((0.24, 0.10, -0.16), (0.24, 0.10, -0.02), 0.009, 6)[0]], cyl((0, 0, 0), (1, 0, 0), 1, 6)[1], M_METAL)
    rot_extra.add([R @ v for v in cyl((0.30, -0.07, 0.0), (0.46, -0.07, 0.0), 0.018, 8)[0]], cyl((0, 0, 0), (1, 0, 0), 1, 8)[1], M_DARK)
    rot_extra.add([R @ v for v in box((4.125, -0.012, 0.0), (0.05, 0.165, 0.018))[0]], box((0, 0, 0), (1, 1, 1))[1], M_METAL, smooth=False)
o_rx = rot_extra.build("LB_RotorDetails", o_mr)
o_rx.location = (0, 0, 0)

# ---- skids: wear plates, ground-handling wheel mounts --------------------------------------
for sg in (1, -1):
    x = sg * SKID_X
    for yy in (1.4, 0.2, -0.45):
        ext.add(*box((x, yy, 0.012), (0.05, 0.30, 0.012)), M_DARK, smooth=False)
    for yy in (0.95, -0.55):
        ext.add(*box((x + sg * 0.045, yy, 0.06), (0.03, 0.08, 0.05)), M_METAL, smooth=False)

# ---- stencils: UNITED STATES ARMY on the boom, a serial on the fin ---------------------------
def text_mesh(body, size, y0, z0, sg, follow, m=M_STENCIL):
    cu = bpy.data.curves.new("txt", 'FONT')
    cu.body = body
    cu.size = size
    cu.align_x = 'CENTER'
    tmp = bpy.data.objects.new("txt", cu)
    scene.collection.objects.link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = tmp.evaluated_get(dg).to_mesh()
    V, F = [], []
    for v in me.vertices:
        # text x runs forward on the starboard side and aft on the port side, so it reads
        # left to right from outside on both; text y is up
        yy = y0 + v.co.x * sg
        zz = z0 + v.co.y
        V.append(follow(yy, zz))
    for p in me.polygons:
        F.append(tuple(p.vertices))
    tmp.evaluated_get(dg).to_mesh_clear()
    bpy.data.objects.remove(tmp)
    ext.add(V, F, m, smooth=False)

for sg in (1, -1):
    def on_boom(yy, zz, sg=sg):
        p = section(yy, sg * math.pi / 2)
        # keep the lettering parallel to the boom's centre line
        h = (ZT(yy) - ZB(yy)) * 0.5
        c = (ZT(yy) + ZB(yy)) * 0.5
        c0 = (ZT(-3.55) + ZB(-3.55)) * 0.5
        q = max(-0.95, min(0.95, (zz - c0) / h))
        th = sg * math.acos(q)
        s = section(yy, th)
        return s + normal_at(s) * 0.0025
    text_mesh("UNITED STATES ARMY", 0.05, -3.55, (ZT(-3.55) + ZB(-3.55)) * 0.5 - 0.02, sg, on_boom)
    def on_fin(yy, zz, sg=sg):
        return Vector((sg * 0.035, yy, zz))
    text_mesh("26834", 0.08, -4.95, 2.05, sg, on_fin)
o_ext = ext.build("LB_ExtDetails", ROOT)

# ---- cockpit details --------------------------------------------------------------------------
ck = MB()
# radio / avionics stack on the centre console, faces with knobs
for i, zz in enumerate((0.66, 0.73, 0.80)):
    ck.add(*box((0, 0.95 - i * 0.06, zz), (0.17, 0.02, 0.06)), M_PANEL, smooth=False)
    for xx in (-0.05, 0.0, 0.05):
        ck.add(*cyl((xx, 0.94 - i * 0.06, zz), (xx, 0.925 - i * 0.06, zz), 0.008, 6), M_SWITCH)
# switch row and annunciator strip on the panel (panel local frame)
for k in range(12):
    px = -0.36 + k * 0.065
    ck.add(*xform(box((px, -0.04, -0.13), (0.008, 0.02, 0.008)), console), M_SWITCH, smooth=False)
for k in range(6):
    px = -0.18 + k * 0.07
    ck.add(*xform(box((px, -0.035, 0.135), (0.05, 0.01, 0.02)), console), M_AMBER, smooth=False)
# overhead circuit-breaker strip on the roof between the crew
ck.add(*box((0, 0.85, top_z(0.85, 0) - 0.06), (0.16, 0.45, 0.03)), M_PANEL, smooth=False)
for k in range(8):
    for j in (-1, 1):
        ck.add(*cyl((j * 0.04, 0.66 + k * 0.05, top_z(0.85, 0) - 0.075), (j * 0.04, 0.66 + k * 0.05, top_z(0.85, 0) - 0.085), 0.006, 6), M_SWITCH)
for sg in (1, -1):
    x = sg * 0.33
    # crew armour plate on the seat back and the shoulder harness
    ck.add(*box((x, 0.515, 1.00), (0.40, 0.02, 0.55)), M_OD, smooth=False)
    for sx in (-0.08, 0.08):
        ck.add(*tube([(x + sx, 0.54, 1.26), (x + sx, 0.66, 1.29), (x + sx * 0.5, 0.82, 1.08), (x, 0.86, 0.86)], 0.004, 4, cap=False, ellipse=(5.0, 1.0)), M_STRAP)
    ck.add(*tube([(x - 0.17, 0.66, 0.72), (x, 0.86, 0.80), (x + 0.17, 0.66, 0.72)], 0.004, 4, cap=False, ellipse=(5.0, 1.0)), M_STRAP)
# fire extinguisher on the bulkhead between the seats, map case on the left seat side
ck.add(*cyl((0, 0.48, 0.70), (0, 0.48, 0.98), 0.045, 12), M_RED)
ck.add(*box((-0.62, 0.75, 0.78), (0.04, 0.25, 0.18)), M_DARK, smooth=False)
o_ck = ck.build("LB_CockpitDetails", ROOT)

# ---- weapons: delinkers, ejection chutes, pod nose fairings and HE bands, clamps --------------
wd = MB()
for sg in (1, -1):
    x = sg * GUN_X
    wd.add(*box((x, 0.36, 0.66), (0.10, 0.10, 0.09)), M_DARK, smooth=False)          # delinking feeder
    wd.add(*tube([(x, 0.40, 0.61), (x - sg * 0.02, 0.42, 0.52), (x - sg * 0.03, 0.40, 0.46)], 0.02, 6, ellipse=(1.6, 0.8)), M_DARK)
    wd.add(*cyl((x, 0.70, 0.735), (x, 0.82, 0.735), 0.02, 8), M_METAL)                # recoil adapter
    # crossbeam clamps either side of each pylon
    for xo in (sg * 0.76, sg * 0.96, sg * 1.26, sg * 1.46):
        wd.add(*cyl((xo, PLANK_Y, PLANK_Z - 0.05), (xo, PLANK_Y, PLANK_Z + 0.05), 0.058, 10), M_DARK)
    # rocket pod: HE band (yellow), nose fairing ring and the rear igniter plug
    px = sg * POD_X
    wd.add(*cyl((px, 0.30, 0.60), (px, 0.36, 0.60), 0.128, 20, cap=False), M_YELLOW)
    wd.add(*cyl((px, 0.60, 0.60), (px, 0.64, 0.60), 0.13, 20, cap=False), M_METAL)
    wd.add(*cyl((px, -0.80, 0.60), (px, -0.86, 0.60), 0.025, 8), M_DARK)
    wd.add(*box((px, -0.70, 0.60 + 0.125), (0.04, 0.10, 0.02)), M_DARK, smooth=False)
# M134 ammunition: one big can per gun in the rear cabin, a flexible feed chute over the door
# sill down to each gun's delinking feeder
M_AMMO = mat("LB_AmmoCan", (0.20, 0.23, 0.14), 0.7)
for sg in (1, -1):
    cx = sg * 0.27
    zb, zt, yc = 0.55, 1.00, -0.08          # can bottom, top, centre station (kept inside the skin)
    zc = (zb + zt) / 2
    wd.add(*box((sg * 0.26, -0.08, (FLOOR_Z + zb) / 2), (0.28, 0.34, zb - FLOOR_Z)), M_DARK, smooth=False)   # tray
    wd.add(*box((cx, yc, zc), (0.36, 0.50, zt - zb)), M_AMMO, smooth=False)
    wd.add(*box((cx, yc, zt + 0.015), (0.38, 0.52, 0.03)), M_DARK, smooth=False)              # lid
    for yy in (yc - 0.18, yc + 0.18):                                                         # lid latches
        wd.add(*box((cx + sg * 0.185, yy, zt - 0.05), (0.012, 0.06, 0.05)), M_METAL, smooth=False)
    wd.add(*tube([(cx - 0.07, yc, zt + 0.03), (cx - 0.07, yc, zt + 0.08),
                  (cx + 0.07, yc, zt + 0.08), (cx + 0.07, yc, zt + 0.03)], 0.008, 6, cap=False), M_METAL)
    for yy in (yc - 0.12, yc + 0.12):                                                         # tie-down straps
        wd.add(*box((cx, yy, zc), (0.37, 0.035, zt - zb + 0.01)), M_STRAP, smooth=False)
    # feed chute: out of the can's outboard top, over the sill, down to the feeder
    gx = sg * GUN_X
    wd.add(*tube([(cx + sg * 0.12, 0.10, zt + 0.02), (sg * 0.58, 0.22, zt - 0.02),
                  (sg * 0.76, 0.30, 0.86), (gx, 0.36, 0.74), (gx, 0.36, 0.71)],
                 0.035, 6, ellipse=(1.7, 0.6)), M_DARK)
o_wd = wd.build("LB_WeaponDetails", AH6)
o_door = door_mb.build("LB_RearDoors", MH6)
o_dg = door_glass_mb.build("LB_RearDoorGlass", MH6)
o_dg.data.polygons.foreach_set("use_smooth", [True] * len(o_dg.data.polygons))
for v in o_dg.data.vertices:
    v.co -= normal_at(Vector(v.co)) * 0.003

# ---- benches: grab handles on the fuselage, seat straps, footrest grip --------------------------
bd = MB()
for sg in (1, -1):
    for yy in (0.70, 0.12, -0.46):
        p, n = on_side(yy, 1.55, sg)
        a, b = p + n * 0.01 + Vector((0, 0.10, 0)), p + n * 0.01 - Vector((0, 0.10, 0))
        bd.add(*tube([a, a + n * 0.05, b + n * 0.05, b], 0.008, 6, cap=False), M_METAL)
        # lap strap lying across each cushion
        bd.add(*box((sg * 1.02, yy, BENCH_Z + 0.04), (0.42, 0.04, 0.006)), M_STRAP, smooth=False)
    bd.add(*tube([(sg * 1.32, 0.90, 0.385), (sg * 1.32, -0.65, 0.385)], 0.012, 6, ellipse=(2.0, 0.6)), M_RUBBER)
o_bd = bd.build("LB_BenchDetails", MH6)

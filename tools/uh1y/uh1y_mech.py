"""UH-1Y Venom v3: the dynamic system in detail. exec()'d into the uh1y_build namespace by
build_all.py after uh1y_build.py, so it can use (and replaces) that file's build_rotors.

Main rotor (Bell 4BN style, four-blade hingeless/bearingless): two composite yokes stacked at
90 deg, each carrying two opposite blades; each blade root sits in a cuff (grip) round the
yoke arm, held by two blade bolts; an elastomeric damper/shear restraint ties cuff to yoke;
pitch horns lead the blades, pitch links run down to the rotating swashplate ring. Under it the
non-rotating ring sits on three hydraulic servos coming up out of the doghouse, kept from
turning by a stationary scissors; a rotating scissors drives the upper ring from a mast collar.

Tail: driveshaft along the boom top under a cover with hanger bearings, the 42 deg
intermediate gearbox at the foot of the fin, a shaft up the fin's leading edge, and the 90 deg
tail gearbox at the top driving a four-blade rotor (two teetering pairs stacked, unevenly
spaced like the real one) on the port side, with a pitch-change crosshead and links.

Everything that turns with a rotor is parented to its empty (UH1Y_MainRotor / UH1Y_TailRotor),
so the game's spin clips move the whole head, links and rotating swashplate."""
import math
import bpy
from mathutils import Vector, Matrix

# yoke arm length, blade root radius (bolts), hub sizes (model metres)
YOKE_R = 0.78
CUFF_R0, CUFF_R1 = 0.30, 1.02
BLADE_ROOT = 1.00
SWASH_DZ = -0.42            # rotating ring height below the hub plane
HORN_R = 0.40               # pitch horn ball radius from the mast
HORN_LEAD = 0.20            # how far ahead of the blade axis the horn sits
TR_SPACING = math.radians(55)   # the two teetering pairs, stacked at 55/125 deg


def _ring(name, c, r, tube_r, mat, n=40, z=0.0, axis=None):
    """A torus-ish ring: tube round a circle of radius r about +Z (or `axis` matrix)."""
    pts = []
    for i in range(n + 1):
        a = 2 * math.pi * i / n
        p = Vector((r * math.cos(a), r * math.sin(a), z))
        if axis is not None:
            p = axis @ p
        pts.append(Vector(c) + p)
    return tube(name, pts, tube_r, 10, mat, cap=False)


def _disc(name, z0, z1, r0, r1, mat, segs=32):
    return cyl(name, Vector((0, 0, z0)), Vector((0, 0, z1)), r0, r1, segs=segs, mat=mat)


def _rotz(ob, a):
    ob.data.transform(Matrix.Rotation(a, 4, 'Z'))
    return ob


def _yoke(name, z, m):
    """One composite flexbeam yoke along X through the hub: wide at the centre (bolted between
    the hub plates), narrowing, then thickening into the cuff attachment at each end."""
    verts, faces = [], []
    prof = [(-YOKE_R, 0.075, 0.032), (-0.62, 0.060, 0.028), (-0.42, 0.075, 0.022), (-0.22, 0.12, 0.030),
            (0.0, 0.16, 0.034), (0.22, 0.12, 0.030), (0.42, 0.075, 0.022), (0.62, 0.060, 0.028), (YOKE_R, 0.075, 0.032)]
    for (x, hw, ht) in prof:
        for (yy, zz) in ((-hw, -ht), (hw, -ht), (hw, ht), (-hw, ht)):
            verts.append((x, yy, z + zz))
    n = len(prof)
    for i in range(n - 1):
        a, b = 4 * i, 4 * (i + 1)
        for j in range(4):
            k = (j + 1) % 4
            faces.append((a + j, a + k, b + k, b + j))
    faces.append((3, 2, 1, 0))
    faces.append((4 * (n - 1), 4 * (n - 1) + 1, 4 * (n - 1) + 2, 4 * (n - 1) + 3))
    ob = _mesh(name, verts, faces, m["frame"], smooth=False)
    L.fix_normals(ob)
    return ob


def _cuff(name, z, m):
    """Blade cuff (grip) round the outer yoke arm along +X: a box that flares into a clevis
    for the blade root, two blade bolts, the pitch horn on the leading edge (+Y), a damper."""
    parts = []
    # cuff body: four loft rings, oval-ish, widening outboard
    secs = [(CUFF_R0, 0.085, 0.070), (0.55, 0.095, 0.072), (0.85, 0.12, 0.068), (CUFF_R1, 0.13, 0.060)]
    verts, faces = [], []
    k = 12
    for (x, hw, hh) in secs:
        for i in range(k):
            a = 2 * math.pi * i / k
            verts.append((x, hw * math.cos(a), z + hh * math.sin(a)))
    for si in range(len(secs) - 1):
        for i in range(k):
            j = (i + 1) % k
            faces.append((si * k + i, si * k + j, (si + 1) * k + j, (si + 1) * k + i))
    faces.append(tuple(reversed(range(k))))
    faces.append(tuple(range((len(secs) - 1) * k, len(secs) * k)))
    cu = _mesh(name + "_Body", verts, faces, m["metal"])
    L.fix_normals(cu)
    parts.append(cu)
    # blade bolts (vertical) through the clevis at the outer end
    for bx in (0.90, 0.99):
        parts.append(cyl(name + "_Bolt%d" % int(bx * 100), Vector((bx, 0.0, z - 0.085)), Vector((bx, 0.0, z + 0.085)), 0.022, segs=10, mat=m["steel"]))
        parts.append(cyl(name + "_Nut%d" % int(bx * 100), Vector((bx, 0.0, z + 0.07)), Vector((bx, 0.0, z + 0.095)), 0.032, segs=6, mat=m["steel"]))
    # pitch horn: an arm from the cuff's leading edge forward, ball end at HORN_R, HORN_LEAD
    hz = z - 0.03
    parts.append(tube(name + "_Horn", [Vector((0.46, 0.06, hz)), Vector((0.44, 0.14, hz - 0.01)), Vector((HORN_R, HORN_LEAD, hz - 0.03))],
                      0.022, 8, m["steel"], radii=[0.035, 0.026, 0.02]))
    parts.append(sphere(name + "_HornBall", Vector((HORN_R, HORN_LEAD, hz - 0.04)), 0.028, 10, 6, m["steel"]))
    # elastomeric damper / shear restraint: a fat cylinder on the trailing side, yoke to cuff
    parts.append(cyl(name + "_Damper", Vector((0.34, -0.13, z)), Vector((0.70, -0.11, z)), 0.045, 0.040, segs=14, mat=m["seat"]))
    parts.append(cyl(name + "_DamperRodA", Vector((0.22, -0.10, z)), Vector((0.34, -0.13, z)), 0.016, segs=8, mat=m["steel"]))
    parts.append(cyl(name + "_DamperRodB", Vector((0.70, -0.11, z)), Vector((0.80, -0.09, z)), 0.016, segs=8, mat=m["steel"]))
    return parts


def _main_blade(name, m):
    """Composite main blade along +X from the cuff: root fitting, constant chord, swept tapered
    anhedral tip, trailing tab, erosion strip (a separate thin skin on the leading edge)."""
    r0, r1, chord = BLADE_ROOT, MAIN_R, BLADE_CHORD
    secs = []
    n = 26
    for i in range(n + 1):
        t = i / n
        r = r0 + (r1 - r0) * t
        c, sweep, drop, th = chord, 0.0, 0.0, 0.10
        if r < r0 + 0.45:                     # root: narrow thick fitting blending into the blade
            u = (r - r0) / 0.45
            c = chord * (0.42 + 0.58 * u * u * (3 - 2 * u))
            th = 0.10 + 0.20 * (1 - u)
        if r > r1 - 0.62:                     # swept, tapered tip with a little anhedral
            u = (r - (r1 - 0.62)) / 0.62
            c = chord * (1 - 0.55 * u)
            sweep = 0.30 * u * u
            drop = 0.05 * u * u
        droop = 0.16 * (r - r0) / (r1 - r0)
        le = Vector((r, c * 0.25 - sweep, -droop - drop))
        secs.append((le, Vector((0, -1, 0)), Vector((0, 0, 1)), c, th))
    bl = L.wing_mesh(name, secs, m["blade"], col=COL)
    # root fitting: a block that the cuff's bolts go through
    fit = box(name + "_Root", (r0 + 0.02, 0.0, 0.0), (0.20, 0.16, 0.09), m["steel"], bevel=0.015)
    # the tip cap in the tip colour: the outer 0.10 m of the blade as its own thin sleeve
    le, ch, up, c, th = secs[-1]
    cap = box(name + "_TipCap", (r1 - 0.05, le.y - c * 0.5, le.z), (0.10, c * 1.02, 0.03), m["blade_tip"])
    return L.join(name, [bl, fit, cap])


def build_rotors(m):
    L.clear(["UH1Y_MainRotor", "UH1Y_Mast", "UH1Y_Swash", "UH1Y_TailRotor", "Blade_", "TailBlade_", "UH1Y_Hub",
             "UH1Y_TailHub", "UH1Y_TailGearbox", "UH1Y_IntGearbox", "UH1Y_Servo", "UH1Y_RotHead", "UH1Y_TailShaft", "UH1Y_TailDrive"])
    hz = L.HUB.z
    rotor = L.empty("UH1Y_MainRotor", (0, 0, hz), col=COL, size=1.0)
    deck_z = D(L.X_MAST, 3.92).z           # doghouse top under the mast
    out = [rotor]

    # --- fixed (non-rotating) parts, model frame ---------------------------------------------------
    fixed = []
    fixed.append(cyl("UH1Y_Mast_Base", Vector((0, 0, deck_z - 0.05)), Vector((0, 0, deck_z + 0.10)), 0.24, 0.20, segs=28, mat=m["skin"]))
    fixed.append(cyl("UH1Y_Mast_Boot", Vector((0, 0, deck_z + 0.10)), Vector((0, 0, deck_z + 0.16)), 0.17, 0.12, segs=24, mat=m["seat"]))
    sz = hz + SWASH_DZ
    # stationary ring (outer), with three servo lugs and the anti-rotation arm
    fixed.append(_disc("UH1Y_Swash_Fixed", sz - 0.075, sz - 0.03, 0.27, 0.27, m["steel"]))
    fixed.append(_ring("UH1Y_Swash_FixedLip", (0, 0, 0), 0.27, 0.022, m["steel"], z=sz - 0.052))
    fixed.append(_disc("UH1Y_Swash_Gimbal", sz - 0.11, sz - 0.075, 0.15, 0.17, m["metal"]))
    for k, a in enumerate((math.radians(90), math.radians(210), math.radians(330))):
        lug = Vector((0.30 * math.cos(a), 0.30 * math.sin(a), sz - 0.06))
        base = Vector((0.34 * math.cos(a), 0.34 * math.sin(a), deck_z + 0.02))
        fixed.append(box("UH1Y_Swash_Lug%d" % k, lug, (0.08, 0.08, 0.05), m["steel"], rot=(0, 0, a)))
        # servo: cylinder body down in the doghouse, chromed rod up to the lug
        mid = lug + (base - lug) * 0.45
        fixed.append(cyl("UH1Y_Servo_Rod%d" % k, lug, mid, 0.018, segs=10, mat=m["metal"]))
        fixed.append(cyl("UH1Y_Servo_Body%d" % k, mid, base, 0.040, 0.044, segs=14, mat=m["steel"]))
        fixed.append(sphere("UH1Y_Servo_Eye%d" % k, lug, 0.026, 10, 6, m["steel"]))
    # stationary scissors: an elbowed link from the ring down to a deck bracket (aft side)
    a = math.radians(270)
    p0 = Vector((0.30 * math.cos(a), 0.30 * math.sin(a), sz - 0.06))
    p2 = Vector((0.20 * math.cos(a), 0.20 * math.sin(a) - 0.06, deck_z + 0.10))
    p1 = (p0 + p2) / 2 + Vector((0, -0.13, 0))
    fixed.append(tube("UH1Y_Swash_FixedScissors", [p0, p1, p2], 0.017, 8, m["steel"]))
    fixed.append(box("UH1Y_Swash_ScissorsBracket", p2 + Vector((0, 0, -0.03)), (0.10, 0.08, 0.06), m["steel"]))
    mast = cyl("UH1Y_Mast", Vector((0, 0, deck_z + 0.10)), Vector((0, 0, hz)), 0.085, segs=20, mat=m["metal"])
    out.append(L.join("UH1Y_Swash", fixed))
    out.append(mast)

    # --- rotating parts, hub-local frame (origin on the hub, turns with UH1Y_MainRotor) -----------------
    head = []
    # rotating swashplate ring, its four pitch-link lugs and the rotating scissors to a mast collar
    rz = SWASH_DZ
    head.append(_disc("UH1Y_RotHead_SwashRot", rz - 0.025, rz + 0.025, 0.25, 0.24, m["metal"]))
    head.append(_ring("UH1Y_RotHead_SwashRotLip", (0, 0, 0), 0.245, 0.018, m["metal"], z=rz + 0.02))
    head.append(cyl("UH1Y_RotHead_Collar", Vector((0, 0, -0.20)), Vector((0, 0, -0.14)), 0.11, segs=18, mat=m["steel"]))
    for k in (0, 1):
        ang = math.pi * k + math.radians(45)
        c, s = math.cos(ang), math.sin(ang)
        top = Vector((0.11 * c, 0.11 * s, -0.17))
        bot = Vector((0.23 * c, 0.23 * s, rz + 0.03))
        knee = (top + bot) / 2 + Vector((0.10 * c, 0.10 * s, 0.0))
        head.append(tube("UH1Y_RotHead_Scissors%d" % k, [top, knee, bot], 0.016, 8, m["steel"]))
        head.append(sphere("UH1Y_RotHead_ScissorsKnee%d" % k, knee, 0.024, 8, 6, m["steel"]))
    # hub: lower and upper plates, the two yokes between, spacers, mast nut and cap
    head.append(_disc("UH1Y_RotHead_PlateLo", -0.105, -0.075, 0.21, 0.23, m["steel"]))
    head.append(_disc("UH1Y_RotHead_PlateHi", 0.075, 0.105, 0.23, 0.21, m["steel"]))
    head.append(_disc("UH1Y_RotHead_Spacer", -0.075, 0.075, 0.16, 0.16, m["metal"]))
    for k in range(8):                      # through-bolts round the plates
        a = 2 * math.pi * (k + 0.5) / 8
        p = Vector((0.185 * math.cos(a), 0.185 * math.sin(a), 0))
        head.append(cyl("UH1Y_RotHead_HubBolt%d" % k, p + Vector((0, 0, -0.12)), p + Vector((0, 0, 0.125)), 0.016, segs=6, mat=m["metal"]))
    head.append(_disc("UH1Y_RotHead_Nut", 0.105, 0.17, 0.10, 0.09, m["steel"], segs=12))
    head.append(sphere("UH1Y_RotHead_Cap", Vector((0, 0, 0.17)), 0.10, 18, 8, m["metal"], scale=(1, 1, 0.55)))
    yz = (-0.04, 0.04)                      # yoke for blades 1/3 low, 2/4 high
    for pair in (0, 1):
        y = _yoke("UH1Y_RotHead_Yoke%d" % pair, yz[pair], m)
        _rotz(y, pair * math.pi / 2)
        head.append(y)
    for k in range(4):
        a = k * math.pi / 2
        z = yz[k % 2]
        cuff = _cuff("UH1Y_RotHead_Cuff%d" % k, z, m)
        # pitch link: horn ball down to the rotating ring (straight, turnbuckle in the middle)
        hb = Vector((HORN_R, HORN_LEAD, z - 0.07))
        lb = Vector((0.24, HORN_LEAD * 0.8, rz + 0.03))
        mid = (hb + lb) / 2
        cuff.append(cyl("UH1Y_RotHead_Link%d" % k, hb, lb, 0.014, segs=8, mat=m["steel"]))
        cuff.append(cyl("UH1Y_RotHead_LinkNut%d" % k, mid - (hb - lb).normalized() * 0.03, mid + (hb - lb).normalized() * 0.03, 0.022, segs=6, mat=m["metal"]))
        cuff.append(sphere("UH1Y_RotHead_LinkEye%d" % k, lb, 0.022, 8, 6, m["steel"]))
        cuff.append(box("UH1Y_RotHead_SwashLug%d" % k, lb + Vector((0.0, 0, -0.03)), (0.06, 0.05, 0.05), m["metal"]))
        j = L.join("UH1Y_RotHead_Arm%d" % k, cuff)
        _rotz(j, a)
        head.append(j)
        b = _main_blade("Blade_%d" % (k + 1), m)
        b.data.transform(Matrix.Translation((0, 0, z)))
        b.parent = rotor
        b.location = (0, 0, 0)
        b.rotation_euler = (0, 0, a)
    hj = L.join("UH1Y_RotHead", head)
    hj.parent = rotor
    hj.location = (0, 0, 0)
    out += build_tail_drive(m)
    return out


# --- tail drive and tail rotor ------------------------------------------------------------------------
BOOM_SHAFT = (7.35, 12.05)           # drawing x of the boom driveshaft cover
IGB = (12.22, 2.64)                  # 42 deg gearbox at the foot of the fin (drawing x, y)
TGB = None                           # set from TAIL_ROTOR


def _tail_blade(name, m):
    """Tail blade along local +Z from the hub (spins about X), chord along Y: root cuff with the
    pitch horn, constant chord, square tip."""
    secs = []
    r0, r1, c = 0.20, TAIL_ROTOR["r"], 0.23
    for i in range(9):
        r = r0 + (r1 - r0) * i / 8
        cc = c
        th = 0.11
        if r < 0.45:
            u = (r - r0) / 0.25
            cc = c * (0.55 + 0.45 * u)
            th = 0.20 - 0.09 * u
        le = Vector((0, cc * 0.3, r))
        secs.append((le, Vector((0, -1, 0)), Vector((1, 0, 0)), cc, th))
    bl = L.wing_mesh(name, secs, m["blade"], col=COL)
    tip = box(name + "_Tip", (0, 0.3 * c - c / 2, r1 - 0.04), (0.03, c * 0.98, 0.08), m["blade_tip"])
    cuff = cyl(name + "_Cuff", Vector((0, 0, 0.10)), Vector((0, 0, 0.30)), 0.045, 0.040, segs=12, mat=m["metal"])
    horn = tube(name + "_Horn", [Vector((0, 0.0, 0.22)), Vector((0, 0.10, 0.20))], 0.014, 6, m["steel"])
    return L.join(name, [bl, tip, cuff, horn])


def build_tail_drive(m):
    T = TAIL_ROTOR
    out = []
    fixed = []
    # boom top: driveshaft cover (a low rounded fairing) with hanger-bearing bulges and latches
    x0, x1 = BOOM_SHAFT
    pts, rad = [], []
    n = 16
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        yb, yc, yt, W, nt, nb = hull_loft.sec(x)
        pts.append(D(x, yt + 0.02, 0.0))
    fixed.append(tube("UH1Y_TailDrive_Cover", pts, 0.075, 14, m["skin"]))
    for i in range(1, 5):
        x = x0 + (x1 - x0) * i / 5
        yt = hull_loft.sec(x)[2]
        fixed.append(sphere("UH1Y_TailDrive_Hanger%d" % i, D(x, yt + 0.035, 0), 0.085, 14, 8, m["skin"], scale=(1.0, 1.6, 0.9)))
    # 42 deg intermediate gearbox: a casing with flanges, an inspection cap and cooling ribs
    ix, iy = IGB
    ax = L.D_dir(math.cos(math.radians(21)), math.sin(math.radians(21))).normalized()
    c = D(ix, iy, 0)
    fixed.append(cyl("UH1Y_TailDrive_IGB", c - ax * 0.17, c + ax * 0.15, 0.115, 0.10, segs=20, mat=m["metal"]))
    fixed.append(cyl("UH1Y_TailDrive_IGBFlangeA", c - ax * 0.20, c - ax * 0.16, 0.13, segs=20, mat=m["steel"]))
    fixed.append(cyl("UH1Y_TailDrive_IGBFlangeB", c + ax * 0.14, c + ax * 0.18, 0.11, segs=20, mat=m["steel"]))
    for k in range(5):                      # cooling fins round the casing
        rr = c + ax * (-0.11 + 0.055 * k)
        fixed.append(cyl("UH1Y_TailDrive_IGBRib%d" % k, rr - ax * 0.008, rr + ax * 0.008, 0.128, segs=20, mat=m["metal"]))
    fixed.append(cyl("UH1Y_TailDrive_IGBCap", c + Vector((0, 0, 0.10)), c + Vector((0, 0, 0.15)), 0.04, segs=10, mat=m["steel"]))
    # fin leading-edge shaft cover up to the 90 deg box
    tx, ty, ts = T["x"], T["y"], T["s"]
    top = D(tx - 0.14, ty - 0.10, 0.0)
    fixed.append(tube("UH1Y_TailDrive_FinCover", [c + ax * 0.15, top], 0.06, 12, m["skin"]))
    # 90 deg tail gearbox: a bulbous casing on the fin tip, output to port, oil sight glass,
    # filler cap, and the faired cowl over its top
    g = D(tx + 0.02, ty, -0.17)
    fixed.append(sphere("UH1Y_TailGearbox", g, 0.15, 20, 12, m["metal"], scale=(1.0, 1.45, 1.25)))
    fixed.append(cyl("UH1Y_TailDrive_TGBNose", g, D(tx, ty, ts + 0.20), 0.12, 0.09, segs=20, mat=m["metal"]))
    fixed.append(cyl("UH1Y_TailDrive_TGBFiller", g + L.D_dir(0, 0.18), g + L.D_dir(0, 0.25), 0.035, segs=10, mat=m["steel"]))
    fixed.append(cyl("UH1Y_TailDrive_TGBSight", g + Vector((-0.17, 0, 0.0)), g + Vector((-0.19, 0, 0.0)), 0.03, segs=12, mat=m["lens"]))
    for k in range(5):
        p = g + L.D_dir(-0.06 + 0.04 * k, -0.20)
        fixed.append(box("UH1Y_TailDrive_TGBRib%d" % k, p, (0.24, 0.012, 0.05), m["metal"], rot=(L.PITCH, 0, 0)))
    fixed.append(cyl("UH1Y_TailShaft", D(tx, ty, ts + 0.20), D(tx, ty, ts + 0.06), 0.045, segs=14, mat=m["steel"]))
    out.append(L.join("UH1Y_TailDrive", fixed))

    # tail rotor (turns about model X): hub, two teetering yokes stacked 55/125 deg apart, a
    # pitch-change crosshead outboard with a link to each blade horn
    tc = D(tx, ty, ts)
    trot = L.empty("UH1Y_TailRotor", tc, col=COL, size=0.4)
    hub = []
    xo = -1.0     # outboard = to port (-X)
    hub.append(cyl("UH1Y_TailHub_Body", Vector((0.06, 0, 0)), Vector((-0.10, 0, 0)), 0.075, segs=18, mat=m["metal"]))
    for pair, (dx, a0) in enumerate(((0.0, 0.0), (-0.09, TR_SPACING))):
        yk = box("UH1Y_TailHub_Yoke%d" % pair, (dx, 0, 0), (0.05, 0.10, 0.44), m["steel"], bevel=0.01)
        yk.data.transform(Matrix.Rotation(a0, 4, 'X'))
        hub.append(yk)
        hub.append(cyl("UH1Y_TailHub_Pin%d" % pair, Vector((dx, -0.08, 0)), Vector((dx, 0.08, 0)), 0.018, segs=8, mat=m["metal"]))
    # crosshead: a small spider out on the end of the control rod, with four links
    ch_x = -0.20
    hub.append(cyl("UH1Y_TailHub_Rod", Vector((-0.10, 0, 0)), Vector((ch_x - 0.03, 0, 0)), 0.018, segs=8, mat=m["metal"]))
    hub.append(cyl("UH1Y_TailHub_Crosshead", Vector((ch_x + 0.015, 0, 0)), Vector((ch_x - 0.015, 0, 0)), 0.05, segs=12, mat=m["steel"]))
    for k in range(4):
        pair = k % 2
        dx = 0.0 if pair == 0 else -0.09
        a = (0.0 if pair == 0 else TR_SPACING) + (math.pi if k >= 2 else 0.0)
        bl = _tail_blade("TailBlade_%d" % (k + 1), m)
        bl.parent = trot
        bl.location = (dx, 0, 0)
        bl.rotation_euler = (a, 0, 0)
        # link from the crosshead arm to the blade's horn (horn at r 0.20, 0.10 ahead)
        R = Matrix.Rotation(a, 4, 'X')
        horn = R @ Vector((dx, 0.10, 0.20))
        arm = R @ Vector((ch_x, 0.08, 0.07))
        hub.append(tube("UH1Y_TailHub_Link%d" % k, [arm, horn], 0.010, 6, m["steel"]))
    th = L.join("UH1Y_TailHub", hub)
    th.parent = trot
    th.location = (0, 0, 0)
    out.append(trot)
    return out


VIEWS.update({
    "head": ((-2.2, 2.0, 4.6), (0, 0, 3.65), -32),
    "head_side": ((-2.6, -0.6, 3.55), (0, 0, 3.6), -40),
    "tail": ((-3.4, -6.8, 3.6), (-0.4, -8.8, 2.75), -30),
    "tail_r": ((3.0, -7.2, 3.4), (0, -8.8, 2.7), -30),
})


# --- engine and transmission cowls, re-read off the three-view (v3) ------------------------------------
# Side view: the transmission fairing ("doghouse") rises in a straight slope from the cabin roof
# (x 3.37, y 2.90) to a flat top at y 3.74 (x 3.99-5.04, mast at 4.45), steps down to the aft
# engine cowl top (y 3.55, x 5.57-6.40), which rounds off into the boom by x 6.8. Front view:
# the doghouse is a narrow box 0.84 m wide; the engine inlets sit low in "ears" either side.
DOGHOUSE = [
    (3.28, 2.30, 2.60, 2.84, 0.30, 4.0, 2.0),
    (3.37, 2.30, 2.62, 2.92, 0.38, 5.0, 2.0),
    (3.60, 2.30, 2.75, 3.18, 0.42, 6.0, 2.0),
    (3.80, 2.30, 2.90, 3.45, 0.42, 6.0, 2.0),
    (3.99, 2.30, 3.05, 3.70, 0.42, 7.0, 2.0),
    (4.12, 2.30, 3.08, 3.74, 0.42, 7.0, 2.0),
    (5.04, 2.30, 3.08, 3.74, 0.42, 7.0, 2.0),
    (5.30, 2.30, 3.05, 3.64, 0.40, 6.0, 2.0),
    (5.57, 2.30, 3.00, 3.53, 0.36, 5.0, 2.0),
    (5.75, 2.30, 2.95, 3.40, 0.26, 4.0, 2.0),
]
doghouse_loft = L.Loft(DOGHOUSE)
ENGINE_DECK = [
    (3.38, 2.30, 2.70, 2.93, 0.86, 3.6, 3.0),
    (3.55, 2.30, 2.72, 2.97, 0.98, 4.2, 3.0),
    (4.40, 2.30, 2.78, 3.05, 1.00, 4.2, 3.0),
    (5.00, 2.30, 2.86, 3.36, 0.99, 4.4, 3.0),
    (5.57, 2.30, 2.90, 3.53, 0.96, 4.6, 3.0),
    (6.40, 2.29, 2.90, 3.55, 0.92, 4.6, 3.0),
    (6.62, 2.27, 2.88, 3.42, 0.82, 4.0, 2.8),
    (6.80, 2.25, 2.82, 3.14, 0.66, 3.4, 2.6),
    (7.05, 2.22, 2.74, 2.90, 0.50, 2.8, 2.4),
    (7.45, 2.22, 2.70, 2.78, 0.38, 2.4, 2.4),
]
deck_loft = L.Loft(ENGINE_DECK)
INTAKE = dict(x=3.36, y=2.72, s=0.74, r=0.13, tall=1.55)
EXHAUST = [(6.30, 3.12, 0.50), (6.70, 3.16, 0.68), (7.00, 3.22, 0.86)]


def build_deck(m):
    L.clear(["UH1Y_Doghouse", "UH1Y_Deck", "UH1Y_Intake", "UH1Y_Exhaust", "UH1Y_Cowl"])
    xs = [3.28 + i * 0.03 for i in range(83)]
    dog = L.loft_mesh("UH1Y_Doghouse", doghouse_loft, xs, 20, mat=m["skin"])
    xs = [3.38 + i * 0.03 for i in range(136)]
    deck = L.loft_mesh("UH1Y_Deck", deck_loft, xs, 22, mat=m["skin"])
    parts = [dog, deck]
    I = INTAKE
    det = []
    for side in (1, -1):
        sfx = "R" if side > 0 else "L"
        # rounded-rectangle inlet with a thick lip; the duct runs back dark into the cowl
        def oval(x, r, k=28, sq=0.35):
            pts = []
            for j in range(k):
                a = 2 * math.pi * j / k
                ca, sa = math.cos(a), math.sin(a)
                cy = math.copysign(abs(ca) ** sq, ca)      # squarish
                sy = math.copysign(abs(sa) ** sq, sa)
                pts.append(D(x, I["y"] + I["tall"] * r * cy, side * (I["s"] + r * sy)))
            return pts
        rings = [oval(I["x"] - 0.03, I["r"] + 0.06), oval(I["x"] - 0.01, I["r"] + 0.04), oval(I["x"] + 0.01, I["r"]),
                 oval(I["x"] + 0.14, I["r"] - 0.01), oval(I["x"] + 0.50, I["r"] - 0.03)]
        verts, faces = [], []
        for ring in rings:
            verts += ring
        n = 28
        for ri in range(len(rings) - 1):
            for j in range(n):
                faces.append((ri * n + j, ri * n + (j + 1) % n, (ri + 1) * n + (j + 1) % n, (ri + 1) * n + j))
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
        lip = _mesh("UH1Y_IntakeLip_" + sfx, verts, faces, m["skin"])
        lip.data.materials.append(m["dark"])
        for k, poly in enumerate(lip.data.polygons):
            if k >= 2 * n:
                poly.material_index = 1
        L.fix_normals(lip)
        # inlet screen bars across the opening
        for j in range(5):
            yy = I["y"] - I["tall"] * I["r"] * 0.8 + j * I["tall"] * I["r"] * 0.4
            det.append(tube("UH1Y_Cowl_Screen%s%d" % (sfx, j), [D(I["x"] + 0.06, yy, side * (I["s"] - I["r"] * 0.9)),
                                                               D(I["x"] + 0.06, yy, side * (I["s"] + I["r"] * 0.9))], 0.006, 4, m["steel"]))
        parts.append(L.join("UH1Y_Intake_" + sfx, [lip]))
        parts += _exhaust(side, sfx, m)
        # cowl panel seams: hinge lines along the cowl sides and latches (thin raised strips)
        for (y, x0, x1) in ((2.97, 3.45, 6.55), (3.20, 5.10, 6.50)):
            pts = []
            x = x0
            while x <= x1 + 1e-6:
                w = deck_loft.half_width(x, y)
                if w > 0.05:
                    pts.append(D(x, y, side * (w + 0.004)))
                x += 0.15
            if len(pts) > 1:
                det.append(tube("UH1Y_Cowl_Seam%s%d" % (sfx, int(y * 100)), pts, 0.008, 4, m["frame"], cap=False))
        for k, x in enumerate((3.9, 4.6, 5.3, 6.0)):
            w = deck_loft.half_width(x, 2.97)
            det.append(fbox("UH1Y_Cowl_Latch%s%d" % (sfx, k), x, 2.92, side * (w + 0.01), (0.012, 0.10, 0.04), m["steel"]))
        # top louvres over each engine (the dark rectangles on the top view)
        for j in range(6):
            x = 5.70 + j * 0.06
            det.append(fbox("UH1Y_Cowl_Louvre%s%d" % (sfx, j), x, 3.555, side * 0.50, (0.26, 0.025, 0.02), m["dark"]))
        # vertical seam where the doghouse front panel meets the cowl
        det.append(tube("UH1Y_Cowl_SeamV" + sfx, [D(4.06, 3.10, side * 0.43), D(4.06, 3.73, side * 0.43)], 0.008, 4, m["frame"], cap=False))
    # transmission oil cooler stack behind the mast, its grille, and the hand holds
    det.append(fbox("UH1Y_Cowl_Cooler", 5.37, 3.78, 0, (0.40, 0.32, 0.42), m["skin"], bevel=0.03))
    for j in range(5):
        det.append(fbox("UH1Y_Cowl_CoolerGrille%d" % j, 5.25 + j * 0.06, 4.00, 0, (0.34, 0.03, 0.02), m["dark"]))
    det.append(fbox("UH1Y_Cowl_DogFrontPanel", 3.68, 3.30, 0, (0.30, 0.03, 0.12), m["dark"], tilt=math.radians(52)))
    parts.append(L.join("UH1Y_Cowl", det))
    return parts


# --- engine exhausts in detail ------------------------------------------------------------------------

def _flip(ob):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def _exh_mats(m):
    m.setdefault("exh_outer", L.material("UH1Y_ExhOuter", (0.34, 0.27, 0.20), 0.45, 0.75))      # heat-tinted steel
    m.setdefault("exh_soot", L.material("UH1Y_ExhSoot", (0.045, 0.04, 0.035), 0.9))
    m.setdefault("exh_inner", L.material("UH1Y_ExhInner", (0.16, 0.13, 0.11), 0.5, 0.8))
    m.setdefault("exh_cone", L.material("UH1Y_ExhCone", (0.40, 0.30, 0.22), 0.4, 0.8))       # turbine tail cone, straw/bronze
    m.setdefault("exh_hot", L.material("UH1Y_ExhHot", (0.30, 0.12, 0.05), 0.5, 0.6))
    m.setdefault("soot_streak", L.material("UH1Y_SootStreak", (0.05, 0.045, 0.04), 0.95, alpha=0.55))


def _exhaust(side, sfx, m):
    """T700 exhaust: a hollow duct with wall thickness (outer shroud in heat-tinted steel, sooty
    lip, dark inner liner), the turbine's tail cone on four struts inside, two rows of cooling
    holes round the shroud, a mounting flange where it leaves the cowl."""
    _exh_mats(m)
    p = [D(x, y, side * s) for (x, y, s) in EXHAUST]
    d = (p[2] - p[1]).normalized()
    out = []
    R_OUT, R_IN = 0.215, 0.185
    out.append(tube("UH1Y_Exhaust_" + sfx, p, R_OUT, 28, m["exh_outer"], cap=False, radii=[0.20, 0.21, R_OUT]))
    inner = tube("UH1Y_ExhaustLiner_" + sfx, [p[1] - (p[1] - p[0]).normalized() * 0.05, p[2] - d * 0.005], R_IN, 28, m["exh_inner"], cap=False)
    out.append(_flip(inner))
    # rolled lip joining outer to inner, sooty
    out.append(_ring("UH1Y_ExhaustLip_" + sfx, p[2], (R_OUT + R_IN) / 2, (R_OUT - R_IN) / 2 + 0.004, m["exh_soot"], n=28,
                     axis=_axis_to(d)))
    # flange ring where the duct comes out of the cowl
    out.append(_ring("UH1Y_ExhaustFlange_" + sfx, p[1] - d * 0.08, R_OUT + 0.012, 0.014, m["steel"], n=28, axis=_axis_to(d)))
    # turbine tail cone (centrebody) and its struts; a dark back wall so you can't see through
    c0 = p[2] - d * 0.32
    out.append(cyl("UH1Y_ExhaustCone_" + sfx, c0, p[2] - d * 0.06, 0.095, 0.015, segs=20, mat=m["exh_cone"]))
    out.append(cyl("UH1Y_ExhaustBack_" + sfx, c0 - d * 0.02, c0, R_IN + 0.004, segs=28, mat=m["exh_hot"]))
    ax = _axis_to(d)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        rd = ax @ Vector((math.cos(a), math.sin(a), 0))
        q = c0 + d * 0.10
        out.append(obox("UH1Y_ExhaustStrut%s%d" % (sfx, k), q + rd * 0.13, rd, d, (0.11, 0.08, 0.012), m["exh_inner"]))
    # cooling holes: two staggered rows of 18 round holes in the shroud near the exit
    holes = Boxes()
    for row in range(2):
        for k in range(18):
            a = 2 * math.pi * (k + 0.5 * row) / 18
            rd = ax @ Vector((math.cos(a), math.sin(a), 0))
            c = p[2] - d * (0.10 + 0.07 * row) + rd * (R_OUT + 0.001)
            out.append(cyl("UH1Y_ExhaustHole%s%d%d" % (sfx, row, k), c - rd * 0.006, c + rd * 0.004, 0.017, segs=8, mat=m["exh_soot"]))
    return out


def _axis_to(d):
    """Matrix taking +Z to direction d (for rings/discs built about +Z)."""
    d = Vector(d).normalized()
    a = d.orthogonal().normalized()
    b = d.cross(a).normalized()
    return Matrix((a, b, d)).transposed()


# --- nose FLIR turret (BRITE Star DP) in detail ------------------------------------------------------

def _flir_mats(m):
    m.setdefault("flir_body", L.material("UH1Y_FlirBody", (0.55, 0.56, 0.55), 0.55, 0.15))
    m.setdefault("flir_dark", L.material("UH1Y_FlirDark", (0.10, 0.10, 0.11), 0.6))
    m.setdefault("ir_window", L.material("UH1Y_IrWindow", (0.16, 0.13, 0.07), 0.08, 0.9))       # germanium, gold-grey sheen
    m.setdefault("tv_lens", L.material("UH1Y_TvLens", (0.05, 0.08, 0.20), 0.04, 0.6))
    m.setdefault("laser_lens", L.material("UH1Y_LaserLens", (0.20, 0.05, 0.12), 0.04, 0.6))


def build_flir(m):
    """Chin turret: a mounting plate bolted under the nose, the azimuth housing, a yoke holding
    the ball by its elevation axis, and the ball's flat sensor face with a big IR window, a TV
    camera, the laser designator/rangefinder apertures and a sunshade over them."""
    _flir_mats(m)
    L.clear(["UH1Y_Flir"])
    ball_c = D(0.42, 0.50, 0.0)
    R = 0.185
    top = D(0.42, 0.86, 0.0)
    parts = []
    dn = (ball_c - top).normalized()           # down the turret axis
    fwd = -AFT_DIR()
    # mounting plate with bolts, azimuth housing with a seam ring and a cable boot
    parts.append(cyl("UH1Y_Flir_Plate", top + dn * 0.01, top - dn * 0.03, 0.20, 0.19, segs=28, mat=m["flir_body"]))
    for k in range(10):
        a = 2 * math.pi * k / 10
        b = top + Vector((0.17 * math.cos(a), 0, 0)) + fwd * (0.17 * math.sin(a))
        parts.append(cyl("UH1Y_Flir_Bolt%d" % k, b + dn * 0.012, b + dn * 0.025, 0.012, segs=6, mat=m["steel"]))
    az0 = top + dn * 0.012
    az1 = ball_c - dn * (R + 0.02)
    parts.append(cyl("UH1Y_Flir_Azimuth", az0, az1, 0.15, 0.14, segs=28, mat=m["flir_body"]))
    parts.append(_ring("UH1Y_Flir_AzSeam", (az0 + az1) / 2, 0.152, 0.006, m["flir_dark"], n=28))
    parts.append(cyl("UH1Y_Flir_Boot", az1 - AFT_DIR() * -0.0 + fwd * -0.12, az1 + fwd * -0.12 + dn * 0.06, 0.035, segs=10, mat=m["flir_dark"]))
    # yoke arms down each side of the ball to its elevation bearings
    for k in (1, -1):
        arm_top = az1 + Vector((k * 0.13, 0, 0))
        brg = ball_c + Vector((k * (R + 0.035), 0, 0))
        parts.append(obox("UH1Y_Flir_Yoke%d" % k, (arm_top + brg) / 2, fwd, (arm_top - brg).normalized(), (0.12, (arm_top - brg).length + 0.04, 0.045), m["flir_body"]))
        parts.append(cyl("UH1Y_Flir_Bearing%d" % k, ball_c + Vector((k * (R - 0.01), 0, 0)), brg + Vector((k * 0.02, 0, 0)), 0.075, segs=24, mat=m["flir_body"]))
        parts.append(cyl("UH1Y_Flir_BearingCap%d" % k, brg + Vector((k * 0.02, 0, 0)), brg + Vector((k * 0.03, 0, 0)), 0.05, segs=20, mat=m["flir_dark"]))
    # the ball with its front cut flat: the flat is the dark sensor face, flush with the ball
    FD = 0.125                                  # face plane distance from the ball centre
    ball = sphere("UH1Y_Flir_Ball", ball_c, R, 40, 20, m["flir_body"])
    _cut_flat(ball, ball_c, fwd, FD, m["flir_dark"])
    parts.append(ball)
    rf = math.sqrt(R * R - FD * FD)             # radius of the flat
    fc = ball_c + fwd * FD
    up = Vector((0, 0, 1))
    left = up.cross(fwd).normalized()
    parts.append(_ring("UH1Y_Flir_FaceRim", fc, rf - 0.004, 0.006, m["steel"], n=40, axis=_axis_to(fwd)))
    # sunshade: a curved hood over the top of the face, its back edge sunk into the ball
    hood = []
    # the visor reaches furthest forward at the top and tapers back to the rim at its ends,
    # so its tips end on the ball instead of sticking out past the face as blades
    k = 18
    a0, a1 = math.radians(22), math.radians(158)
    for j in range(k + 1):
        a = a0 + (a1 - a0) * j / k
        t = math.sin(math.pi * j / k) ** 0.6
        rd = left * math.cos(a) + up * math.sin(a)
        for (dd, rr) in ((-0.03, rf + 0.004), (0.004 + 0.05 * t, rf + 0.006 + 0.006 * t)):
            hood.append(fc + fwd * dd + rd * rr)
    hv, hf = [], []
    for q in hood:
        hv.append(q)
    for j in range(k):
        i = 2 * j
        hf.append((i, i + 1, i + 3, i + 2))
    hob = _mesh("UH1Y_Flir_Shade", hv, hf, m["flir_body"], smooth=True)
    sol = hob.modifiers.new("t", 'SOLIDIFY')
    sol.thickness = 0.008
    sol.offset = 1.0
    L.apply_mods(hob)
    parts.append(hob)
    fc = fc + fwd * 0.001
    # IR window: the big one, rounded square, gold-grey germanium in a bezel
    parts.append(obox("UH1Y_Flir_IrBezel", fc - up * 0.015 + left * 0.025 + fwd * 0.002, left, up, (0.135, 0.135, 0.006), m["steel"]))
    parts.append(obox("UH1Y_Flir_IrWindow", fc - up * 0.015 + left * 0.025 + fwd * 0.005, left, up, (0.115, 0.115, 0.004), m["ir_window"]))
    # TV camera and laser apertures, round, in a column on the other side; spotter scope
    for k, (dy, r, mat) in enumerate(((0.065, 0.032, "tv_lens"), (-0.005, 0.028, "laser_lens"), (-0.07, 0.022, "tv_lens"))):
        c = fc + up * dy * 0.85 - left * 0.082
        parts.append(_flat(cyl("UH1Y_Flir_ApRim%d" % k, c - fwd * 0.002, c + fwd * 0.008, r + 0.008, segs=20, mat=m["steel"])))
        parts.append(_flat(cyl("UH1Y_Flir_Ap%d" % k, c + fwd * 0.008, c + fwd * 0.010, r, segs=20, mat=m[mat])))
    # seams round the ball and a bolt circle on the face
    for k in range(8):
        a = 2 * math.pi * k / 8
        b = fc + up * ((rf - 0.022) * math.sin(a)) + left * ((rf - 0.022) * math.cos(a))
        parts.append(cyl("UH1Y_Flir_FaceBolt%d" % k, b - fwd * 0.004, b + fwd * 0.004, 0.006, segs=6, mat=m["steel"]))
    return [L.join("UH1Y_Flir", parts)]


def AFT_DIR():
    return L.D_dir(1, 0).normalized()


_build_weapons_v2 = build_weapons


def build_weapons(m):
    out = _build_weapons_v2(m)
    for ob in list(out):
        if ob.name.startswith("UH1Y_Flir"):
            out.remove(ob)
            bpy.data.objects.remove(ob, do_unlink=True)
    return out + build_flir(m)


VIEWS.update({
    "flir": ("D", (-0.75, 0.80, -0.75), (0.42, 0.55, 0.0), -45),
    "flir_side": ("D", (0.30, 0.62, -1.3), (0.40, 0.60, 0.0), -50),
    "flir_hi": ("D", (-0.55, 1.05, 0.55), (0.42, 0.55, 0.0), -45),
    "flir_low": ("D", (-0.45, 0.10, -0.55), (0.42, 0.60, 0.0), -45),
    "nose": ("D", (-2.4, 1.6, -2.6), (0.6, 1.0, 0.0), -30),
    "exhaust": ("D", (9.6, 4.6, 2.8), (6.6, 3.1, 0.6), -32),
    "exhaust_close": ("D", (8.2, 3.7, 1.7), (7.0, 3.22, 0.86), -45),
})


def _cut_flat(ob, c, n, d, face_mat):
    """Slice a closed mesh by the plane at c + n*d (normal n), drop what is beyond it, and
    close the cut with a flat face in face_mat."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bpy.context.view_layer.update()
    mi = ob.matrix_world.inverted()
    co = mi @ (Vector(c) + Vector(n) * d)
    n = (mi.to_3x3() @ Vector(n)).normalized()
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=n, clear_outer=True)
    cut_edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    fill = bmesh.ops.edgeloop_fill(bm, edges=cut_edges)
    ob.data.materials.append(face_mat)
    idx = len(ob.data.materials) - 1
    for f in fill["faces"]:
        f.material_index = idx
        f.smooth = False
    bm.normal_update()
    bm.to_mesh(ob.data)
    bm.free()
    L.fix_normals(ob)


def _flat(ob):
    for p in ob.data.polygons:
        p.use_smooth = False
    return ob

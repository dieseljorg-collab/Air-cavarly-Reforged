"""Builds the infantry weapon models and exports models/infantry_weapons.glb.

Runs headless, no .blend needed (pip install bpy, or blender -b -P):
    python3 tools/weapons/build_infantry_weapons.py [out.glb] [--preview DIR]

Every weapon is ONE mesh with ONE vertex-coloured material (one draw call per soldier),
built from real dimensions in metres. Convention, shared with the soldier models:
  * origin at the top of the pistol grip, where the right hand holds it
  * barrel along Blender +Y (Godot -Z, the soldier's forward), up is +Z, right is +X
  * child empties: <Name>_Muzzle, <Name>_SupportHand (left hand), <Name>_Stock (shoulder)
  * RPG7 has a separate child mesh RPG7_Round (the PG-7V) so the game can hide it after a shot

Friendly (US): M4A1 carbine, M249 SAW, M110 SASS, M3 MAAWS (Carl Gustaf).
Enemy: AKM, PKM, SVD Dragunov, RPG-7 with PG-7V.
"""

import math
import os
import sys

import bpy  # must come before bmesh when running as a pip module
import bmesh
from mathutils import Matrix, Vector


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


# --- palette (sRGB) ---
BLK = (0.075, 0.075, 0.08)       # parkerised steel / anodised aluminium
POLY = (0.11, 0.11, 0.11)        # black polymer furniture
STEEL = (0.10, 0.10, 0.115)      # blued steel (AK family)
WORN = (0.30, 0.30, 0.31)        # worn edges, bolt carriers, rails
RUBBER = (0.045, 0.045, 0.045)
FDE = (0.56, 0.47, 0.34)         # flat dark earth (M110, PMAG)
COYOTE = (0.49, 0.41, 0.29)      # pouch fabric
OD = (0.29, 0.31, 0.20)          # olive drab
WOOD_AK = (0.40, 0.17, 0.075)    # laminated birch, reddish
BAKELITE = (0.36, 0.13, 0.055)   # plum magazine / grip
WOOD = (0.50, 0.30, 0.14)        # RPG heat guards, SVD stock
BRASS = (0.74, 0.56, 0.26)
GLASS = (0.10, 0.15, 0.20)
WARHEAD = (0.33, 0.36, 0.22)     # PG-7V olive
DARK_INSIDE = (0.02, 0.02, 0.02)
GREY = (0.22, 0.23, 0.23)        # Carl Gustaf tube


class Weapon:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.markers = {}
        self.children = []   # extra Weapon parts exported as child meshes

    # -- low level --
    def _paint(self, faces, color, smooth):
        c = (srgb_to_lin(color[0]), srgb_to_lin(color[1]), srgb_to_lin(color[2]), 1.0)
        for f in faces:
            f.smooth = smooth
            for lp in f.loops:
                lp[self.col] = c

    def _bevel(self, faces, width):
        edges = {e for f in faces for e in f.edges}
        before = set(self.bm.faces)
        bmesh.ops.bevel(self.bm, geom=list(edges), offset=width, offset_type='OFFSET',
                        segments=1, profile=0.5, affect='EDGES', clamp_overlap=True)
        return [f for f in faces if f.is_valid] + [f for f in self.bm.faces if f not in before]

    # -- primitives --
    def prism(self, pts, x0, x1, color, bevel=0.0012, smooth=False):
        """A side profile [(y, z), ...] extruded across x0..x1."""
        a = [self.bm.verts.new((x0, y, z)) for y, z in pts]
        b = [self.bm.verts.new((x1, y, z)) for y, z in pts]
        faces = [self.bm.faces.new(list(reversed(a))), self.bm.faces.new(b)]
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((a[i], a[j], b[j], b[i])))
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        if bevel > 0:
            faces = self._bevel(faces, bevel)
        self._paint(faces, color, smooth)
        return faces

    def plate(self, pts, w, color, x=0.0, bevel=0.0012):
        """Profile centred on x with total width w."""
        return self.prism(pts, x - w * 0.5, x + w * 0.5, color, bevel)

    def box(self, c, s, color, bevel=0.001):
        y0, y1 = c[1] - s[1] / 2, c[1] + s[1] / 2
        z0, z1 = c[2] - s[2] / 2, c[2] + s[2] / 2
        return self.prism([(y0, z0), (y1, z0), (y1, z1), (y0, z1)], c[0] - s[0] / 2, c[0] + s[0] / 2, color, bevel)

    def cyl(self, p0, p1, r0, color, r1=None, seg=12, smooth=True, caps=(True, True), rot=0.0, sx=1.0):
        """Cylinder / cone from p0 to p1. sx squashes it across x (for oval sections)."""
        r1 = r0 if r1 is None else r1
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0).normalized()
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        u = d.cross(ref).normalized()
        v = d.cross(u).normalized()
        rings = []
        for p, r in ((p0, r0), (p1, r1)):
            ring = []
            for i in range(seg):
                a = rot + math.tau * i / seg
                off = u * math.cos(a) * r + v * math.sin(a) * r
                off.x *= sx
                ring.append(self.bm.verts.new(p + off))
            rings.append(ring)
        side = []
        for i in range(seg):
            j = (i + 1) % seg
            side.append(self.bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i])))
        capf = []
        if caps[0] and r0 > 0:
            capf.append(self.bm.faces.new(list(reversed(rings[0]))))
        if caps[1] and r1 > 0:
            capf.append(self.bm.faces.new(rings[1]))
        bmesh.ops.recalc_face_normals(self.bm, faces=side + capf)
        self._paint(side, color, smooth)
        self._paint(capf, color, False)
        return side + capf

    def disc(self, c, r, color, seg=12, axis='Y', depth=0.0005):
        """A thin disc facing along +axis (lens, bore opening)."""
        c = Vector(c)
        d = Vector((0, 1, 0)) if axis == 'Y' else (Vector((0, -1, 0)) if axis == '-Y' else Vector((1, 0, 0)))
        return self.cyl(c - d * depth, c + d * depth, r, color, seg=seg)

    def ribs(self, y0, y1, n, z, x0, x1, h, color, w=0.0035):
        """Picatinny-style cross slots: n small blocks along y."""
        for i in range(n):
            y = y0 + (y1 - y0) * (i + 0.5) / n
            self.box(((x0 + x1) / 2, y, z + h / 2), (x1 - x0, w, h), color, bevel=0)

    def marker(self, name, pos):
        self.markers[name] = Vector(pos)

    # -- shared sub-assemblies --
    def pistol_grip(self, color, w=0.028, y=0.0, angle=1.0, length=0.105):
        """AR/AK style pistol grip below the origin, raked back."""
        back = -0.038 * angle
        self.plate([(y - 0.012, 0.004), (y + 0.026, 0.004), (y + 0.022 + back * 0.6, -0.03),
                    (y + 0.012 + back, -length), (y - 0.024 + back, -length + 0.006), (y - 0.028 + back * 0.7, -0.045)],
                   w, color, bevel=0.002)

    def trigger_guard(self, y0, y1, z, color, w=0.012):
        self.plate([(y0, z), (y1, z), (y1, z - 0.006), (y0 + 0.004, z - 0.038), (y0 - 0.003, z - 0.036)], w, color, bevel=0)
        self.plate([(y0 + 0.002, z - 0.032), (y1 - 0.004, z - 0.036), (y1, z - 0.032), (y1 + 0.002, z), (y1 - 0.005, z),
                    (y1 - 0.008, z - 0.029), (y0 + 0.006, z - 0.026)], w * 0.8, color, bevel=0)
        self.plate([(y0 + 0.016, z), (y0 + 0.022, z), (y0 + 0.018, z - 0.022), (y0 + 0.012, z - 0.021)], 0.005, WORN, bevel=0)

    def build_mesh(self, coll, mat):
        me = bpy.data.meshes.new(self.name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        me.materials.append(mat)
        if me.color_attributes:
            me.color_attributes.active_color = me.color_attributes[0]
            me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(self.name, me)
        coll.objects.link(ob)
        for nm, p in self.markers.items():
            e = bpy.data.objects.new("%s_%s" % (self.name, nm), None)
            e.empty_display_type = 'ARROWS'
            e.empty_display_size = 0.03
            e.location = p
            e.parent = ob
            coll.objects.link(e)
        for ch in self.children:
            cob = ch.build_mesh(coll, mat)
            cob.parent = ob
        return ob

    def tri_count(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


# =====================================================================================
# US weapons
# =====================================================================================

def ar_lower(w, color=BLK, mag_color=FDE, mag_len=0.19, wide=0.024, curve=0.018, mag_into=None):
    """AR-15 family lower receiver, grip, trigger guard and a STANAG/PMAG magazine
    (built into `mag_into` instead when given: a separate child mesh the game can animate)."""
    # lower receiver with magwell and buffer-tube boss
    w.plate([(-0.075, 0.03), (-0.075, 0.008), (-0.035, 0.0), (0.0, 0.0), (0.0, -0.004), (0.06, -0.004), (0.064, -0.03),
             (0.112, -0.03), (0.112, 0.005), (0.102, 0.03)], wide, color, bevel=0.0015)
    w.pistol_grip(POLY)
    w.trigger_guard(0.004, 0.062, -0.004, color)
    # magazine release button and bolt catch
    w.cyl((0.013, 0.07, 0.012), (0.016, 0.07, 0.012), 0.005, WORN, seg=8)
    w.box((-0.0135, 0.048, 0.015), (0.004, 0.02, 0.008), color)
    # safety selector (left)
    w.cyl((-0.0125, -0.01, 0.017), (-0.016, -0.01, 0.017), 0.006, color, seg=8)
    # magazine: slightly curved, ribbed PMAG style
    w = mag_into or w
    top0, top1 = 0.064, 0.112
    pts_back, pts_front = [], []
    for i in range(7):
        t = i / 6
        z = -0.02 - mag_len * t
        dy = curve * t * t
        pts_back.append((top0 + dy, z))
        pts_front.append((top1 + dy + 0.004 * t, z))
    poly = pts_back + list(reversed(pts_front))
    w.plate(poly, 0.022, mag_color, bevel=0.002)
    # base plate
    yb = top0 + curve
    w.box((0, (yb + top1 + curve + 0.004) / 2, -0.02 - mag_len - 0.004), (0.025, top1 - top0 + 0.01, 0.008), mag_color)
    # grip ribs on the magazine
    for i in range(3):
        z = -0.02 - mag_len * (0.6 + i * 0.07)
        t = 0.6 + i * 0.07
        w.box((0, top0 + curve * t * t + 0.024, z), (0.0235, 0.03, 0.003), mag_color, bevel=0)


def m4a1(name="M4A1", optic="cco", m203=False, vfg=True, mag_child=False):
    """optic: "cco" (M68 Aimpoint, the AI's), "rco" (the Marines' TA31 RCO with an RMR on top).
    m203 / vfg: under-barrel launcher / vertical fore-grip. mag_child: the magazine as child "Mag"."""
    w = Weapon(name)
    bore = 0.058
    mag = Weapon(name + "_Mag") if mag_child else None
    ar_lower(w, mag_into=mag)
    if mag:
        w.children.append(mag)
    # upper receiver with forward assist and ejection port
    w.plate([(-0.082, 0.03), (0.112, 0.03), (0.112, 0.082), (-0.06, 0.082), (-0.082, 0.07)], 0.023, BLK)
    w.box((0.0, 0.015, 0.086), (0.021, 0.19, 0.008), BLK)                                # flat-top
    w.ribs(-0.06, 0.11, 13, 0.09, -0.0105, 0.0105, 0.004, BLK)                            # rail slots
    w.box((0.0125, 0.02, 0.058), (0.003, 0.05, 0.018), WORN)                              # ejection port / bolt
    w.cyl((0.012, -0.045, 0.07), (0.022, -0.035, 0.07), 0.008, BLK, seg=10)               # forward assist
    w.box((0.0, -0.085, 0.078), (0.016, 0.02, 0.008), BLK)                                # charging handle
    w.box((0.0, -0.096, 0.078), (0.04, 0.008, 0.008), BLK)                                # its T-latch
    # buffer tube and collapsible stock
    w.cyl((0, -0.075, 0.045), (0, -0.265, 0.045), 0.0145, BLK, seg=12)
    w.cyl((0, -0.08, 0.045), (0, -0.09, 0.045), 0.019, BLK, seg=12)                       # castle nut
    w.plate([(-0.19, 0.068), (-0.315, 0.074), (-0.318, -0.058), (-0.296, -0.062), (-0.23, 0.004), (-0.19, 0.012)], 0.040, POLY, bevel=0.003)
    w.plate([(-0.318, 0.076), (-0.33, 0.076), (-0.332, -0.062), (-0.318, -0.062)], 0.042, RUBBER, bevel=0.002)  # butt pad
    w.box((0, -0.24, 0.0), (0.012, 0.05, 0.012), POLY)                                    # lock lever
    # quad-rail handguard (RIS II)
    w.cyl((0, 0.112, bore - 0.003), (0, 0.29, bore - 0.003), 0.029, BLK, seg=8, rot=math.pi / 8, smooth=False)
    for ang in (0, math.pi / 2, math.pi, 3 * math.pi / 2):
        cx, cz = math.sin(ang) * 0.031, bore - 0.003 + math.cos(ang) * 0.031
        sx, sz = (0.016, 0.005) if ang in (0, math.pi) else (0.005, 0.016)
        w.box((cx, 0.2, cz), (sx, 0.17, sz), BLK, bevel=0)
    w.ribs(0.12, 0.28, 12, bore + 0.03, -0.0085, 0.0085, 0.004, BLK)
    w.cyl((0, 0.105, bore - 0.003), (0, 0.115, bore - 0.003), 0.033, BLK, seg=12)         # delta ring
    # vertical fore-grip
    if vfg:
        w.cyl((0, 0.22, bore - 0.035), (0, 0.235, bore - 0.115), 0.013, POLY, seg=10)
    if m203:
        m203_launcher(w, bore)
    # barrel, A-frame front sight, flash hider
    w.cyl((0, 0.29, bore), (0, 0.455, bore), 0.0095, BLK, seg=10)
    w.cyl((0, 0.3, bore), (0, 0.32, bore), 0.0135, BLK, seg=10)                          # gas block
    w.plate([(0.296, bore + 0.01), (0.324, bore + 0.01), (0.316, bore + 0.064), (0.31, bore + 0.074),
             (0.304, bore + 0.074), (0.298, bore + 0.064)], 0.014, BLK, bevel=0.001)
    w.plate([(0.302, bore + 0.01), (0.318, bore + 0.01), (0.318, bore - 0.02), (0.302, bore - 0.02)], 0.012, BLK)  # bayonet lug
    w.cyl((0, 0.455, bore), (0, 0.508, bore), 0.0112, BLK, seg=10)
    w.disc((0, 0.5085, bore), 0.0065, DARK_INSIDE, seg=8)
    if optic == "rco":
        rco(w)
    else:
        m68_cco(w)
    # sling and PEQ-15 laser box on the side rail
    w.box((0.04, 0.24, bore + 0.005), (0.022, 0.08, 0.036), (0.38, 0.33, 0.24))
    w.box((0.052, 0.28, bore + 0.012), (0.004, 0.004, 0.006), GLASS)
    w.marker("Muzzle", (0, 0.51, bore))
    w.marker("SupportHand", (0, 0.228, bore - 0.075))
    w.marker("Stock", (0, -0.33, 0.04))
    return w


def m68_cco(w):
    """M68 CCO (Aimpoint) red dot on a riser, rear flip-up sight."""
    w.box((0, 0.03, 0.1), (0.02, 0.045, 0.02), BLK)
    w.cyl((0, -0.01, 0.13), (0, 0.11, 0.13), 0.019, BLK, seg=14)
    w.cyl((0, 0.08, 0.13), (0, 0.11, 0.13), 0.022, BLK, seg=14)
    w.cyl((0, -0.016, 0.13), (0, -0.01, 0.13), 0.021, RUBBER, seg=14)
    w.disc((0, 0.1105, 0.13), 0.018, GLASS, seg=14)
    w.disc((0, -0.0165, 0.13), 0.017, GLASS, seg=14, axis='-Y')
    w.cyl((0.0, 0.045, 0.149), (0.0, 0.045, 0.158), 0.008, BLK, seg=8)                    # turret
    w.cyl((0.019, 0.03, 0.13), (0.026, 0.03, 0.13), 0.008, BLK, seg=8)
    w.box((0, -0.06, 0.1), (0.014, 0.014, 0.022), BLK)                                    # folded BUIS


# The Marines' ACOG: Trijicon TA31 RCO 4x32 on its flat-top mount, Trijicon RMR on top for close
# work. Axis heights above the grip (the game lines the eye up with them): RCO_AXIS, RMR_AXIS.
RCO_AXIS = 0.134
RMR_AXIS = 0.181


def rco(w):
    z = RCO_AXIS
    # mount: base on the rail, thumb nuts on the left
    w.box((0, 0.035, 0.1), (0.03, 0.06, 0.02), BLK)
    w.box((0, 0.035, 0.112), (0.024, 0.05, 0.012), BLK)
    for y in (0.015, 0.055):
        w.cyl((-0.016, y, 0.097), (-0.026, y, 0.097), 0.006, BLK, seg=8)
    # body: eyepiece, tube, the squared housing over it, objective bell
    w.cyl((0, -0.058, z), (0, -0.052, z), 0.018, RUBBER, seg=16)
    w.disc((0, -0.0585, z), 0.0145, GLASS, seg=16, axis='-Y')
    w.cyl((0, -0.052, z), (0, -0.02, z), 0.0165, BLK, seg=16, r1=0.0185)
    w.cyl((0, -0.02, z), (0, 0.07, z), 0.0185, BLK, seg=16)
    w.box((0, 0.025, z + 0.006), (0.034, 0.075, 0.03), BLK, bevel=0.004)
    w.cyl((0, 0.07, z), (0, 0.088, z), 0.0185, BLK, seg=16, r1=0.0235)
    w.cyl((0, 0.088, z), (0, 0.118, z), 0.0235, BLK, seg=16)
    w.disc((0, 0.1185, z), 0.0205, GLASS, seg=16)
    # fibre-optic light pipe along the top and the adjuster caps
    w.box((0, 0.02, z + 0.022), (0.012, 0.05, 0.004), (0.22, 0.42, 0.16))
    w.cyl((0.017, 0.045, z), (0.024, 0.045, z), 0.009, BLK, seg=10)
    # RMR on its plate on top of the housing: base, hood, glass
    zr = RMR_AXIS
    w.box((0, 0.025, z + 0.025), (0.026, 0.04, 0.006), BLK)
    w.box((0, 0.025, zr - 0.016), (0.026, 0.044, 0.01), BLK)
    for sx in (-1, 1):
        w.box((0.0115 * sx, 0.038, zr), (0.004, 0.014, 0.026), BLK, bevel=0.0008)
    w.box((0, 0.038, zr + 0.012), (0.026, 0.014, 0.004), BLK, bevel=0.0008)
    w.box((0, 0.036, zr), (0.019, 0.002, 0.02), (0.30, 0.42, 0.36), bevel=0)
    w.box((0, 0.008, zr - 0.012), (0.02, 0.012, 0.006), BLK)                              # LED housing
    # folded BUIS behind the eyepiece
    w.box((0, -0.075, 0.1), (0.014, 0.014, 0.022), BLK)


def m203_launcher(w, bore):
    """M203 40 mm launcher under the handguard: barrel, receiver, its trigger and the leaf sight."""
    z = bore - 0.062
    w.box((0, 0.17, z + 0.01), (0.046, 0.12, 0.05), (0.13, 0.13, 0.13), bevel=0.003)     # receiver
    w.cyl((0, 0.15, z), (0, 0.42, z), 0.0235, (0.16, 0.16, 0.16), seg=14)                 # barrel
    w.cyl((0, 0.40, z), (0, 0.42, z), 0.025, (0.11, 0.11, 0.11), seg=14)
    w.disc((0, 0.4205, z), 0.0205, DARK_INSIDE, seg=14)
    w.plate([(0.115, z - 0.022), (0.135, z - 0.022), (0.13, z - 0.06), (0.112, z - 0.058)], 0.012, BLK)  # trigger guard
    w.box((0, 0.125, z - 0.035), (0.005, 0.01, 0.02), WORN)                               # its trigger
    w.box((-0.03, 0.30, bore + 0.035), (0.004, 0.03, 0.035), BLK)                         # quadrant sight


def eotech(w, z_rail):
    """EOTech EXPS3 holographic sight: base, battery and buttons at the back, the hood and window.
    Window centre EOTECH_AXIS above the rail top."""
    zc = z_rail + EOTECH_AXIS
    w.box((0, 0.05, z_rail + 0.008), (0.034, 0.1, 0.016), BLK)
    w.box((0, 0.02, z_rail + 0.024), (0.03, 0.04, 0.018), BLK, bevel=0.002)
    for i, y in enumerate((0.006, 0.016, 0.026)):
        w.box((0, y, z_rail + 0.034), (0.008, 0.006, 0.003), (0.25, 0.25, 0.25), bevel=0)
    for sx in (-1, 1):
        w.box((0.0185 * sx, 0.07, zc), (0.005, 0.05, 0.036), BLK, bevel=0.001)
    w.box((0, 0.07, zc + 0.0195), (0.042, 0.05, 0.005), BLK, bevel=0.001)
    w.box((0, 0.093, zc), (0.033, 0.002, 0.032), (0.30, 0.40, 0.42), bevel=0)
    w.box((-0.026, 0.05, z_rail + 0.01), (0.008, 0.02, 0.01), BLK)                        # QD lever


EOTECH_AXIS = 0.04


def m249(name="M249", optic=""):
    w = Weapon(name)
    bore = 0.062
    # receiver: stamped box with the feed cover sloping to the rear
    w.plate([(-0.13, 0.0), (0.16, 0.0), (0.16, 0.098), (0.06, 0.112), (-0.06, 0.112), (-0.11, 0.09), (-0.13, 0.078)], 0.05, BLK, bevel=0.002)
    w.plate([(-0.06, 0.112), (0.1, 0.112), (0.11, 0.122), (-0.03, 0.124)], 0.044, BLK)    # feed cover
    w.ribs(-0.02, 0.1, 8, 0.123, -0.01, 0.01, 0.004, BLK)                                 # top rail
    w.box((0.03, 0.06, 0.05), (0.012, 0.07, 0.012), WORN)                                 # charging handle slot
    w.box((0.04, 0.03, 0.05), (0.03, 0.012, 0.016), BLK)                                  # charging handle
    w.box((-0.027, 0.11, 0.07), (0.006, 0.05, 0.03), WORN)                                # feed tray port (left)
    w.pistol_grip(POLY, w=0.03)
    w.trigger_guard(0.004, 0.07, 0.0, BLK, w=0.014)
    # fixed polymer stock, triangular, with the buffer recess
    w.plate([(-0.12, 0.096), (-0.43, 0.088), (-0.432, -0.072), (-0.392, -0.075), (-0.16, 0.002), (-0.12, 0.0)], 0.044, POLY, bevel=0.003)
    w.plate([(-0.43, 0.09), (-0.445, 0.09), (-0.447, -0.075), (-0.43, -0.077)], 0.046, RUBBER)
    w.box((0.0, -0.25, 0.035), (0.046, 0.12, 0.03), (0.07, 0.07, 0.07), bevel=0.003)      # moulded recess shading
    # lower handguard, heat shield, barrel, gas tube
    w.plate([(0.16, 0.0), (0.37, 0.008), (0.37, 0.048), (0.16, 0.06)], 0.056, POLY, bevel=0.004)
    w.plate([(0.16, bore + 0.012), (0.38, bore + 0.008), (0.38, bore + 0.022), (0.16, bore + 0.03)], 0.03, BLK)
    w.cyl((0, 0.16, bore), (0, 0.585, bore), 0.0115, BLK, seg=10)
    w.cyl((0, 0.37, 0.03), (0, 0.45, 0.03), 0.009, BLK, seg=8)                            # gas cylinder
    w.box((0, 0.44, 0.045), (0.02, 0.03, 0.04), BLK)                                      # gas block / bipod mount
    w.cyl((0, 0.585, bore), (0, 0.62, bore), 0.0125, BLK, seg=10)                         # flash hider
    w.disc((0, 0.6205, bore), 0.007, DARK_INSIDE, seg=8)
    w.plate([(0.56, bore + 0.008), (0.575, bore + 0.008), (0.572, bore + 0.05), (0.563, bore + 0.05)], 0.01, BLK, bevel=0)  # front sight
    # carrying handle on the barrel
    w.plate([(0.24, bore + 0.01), (0.25, bore + 0.01), (0.262, bore + 0.07), (0.33, bore + 0.075), (0.34, bore + 0.065),
             (0.33, bore + 0.062), (0.27, bore + 0.058), (0.262, bore + 0.01)], 0.016, BLK)
    # folded bipod
    for sx in (-1, 1):
        w.cyl((0.014 * sx, 0.44, 0.03), (0.016 * sx, 0.225, 0.012), 0.005, BLK, seg=6)
        w.box((0.016 * sx, 0.23, 0.012), (0.008, 0.02, 0.01), RUBBER)
    # 200-round soft pouch under the left side, belt of brass and black-tipped rounds
    w.box((-0.022, 0.085, -0.06), (0.07, 0.115, 0.11), COYOTE, bevel=0.008)
    w.box((-0.022, 0.085, -0.004), (0.072, 0.117, 0.006), COYOTE, bevel=0.003)
    w.box((-0.059, 0.085, -0.06), (0.004, 0.06, 0.05), (0.42, 0.35, 0.25), bevel=0.002)  # pocket flap
    for i in range(5):
        y = 0.1 + i * 0.0085
        w.cyl((-0.06, y, 0.07 - i * 0.012), (-0.03, y, 0.075 - i * 0.012), 0.0035, BRASS, seg=6)
    if optic == "eotech":
        eotech(w, 0.127)
    w.marker("Muzzle", (0, 0.62, bore))
    w.marker("SupportHand", (0, 0.27, 0.0))
    w.marker("Stock", (0, -0.445, 0.04))
    return w


def m110(name="M110", mag_child=False):
    w = Weapon(name)
    bore = 0.06
    mag = Weapon(name + "_Mag") if mag_child else None
    ar_lower(w, color=FDE, mag_color=BLK, mag_len=0.1, wide=0.027, curve=0.002, mag_into=mag)
    if mag:
        w.children.append(mag)
    # AR-10 upper
    w.plate([(-0.09, 0.032), (0.12, 0.032), (0.12, 0.088), (-0.07, 0.088), (-0.09, 0.075)], 0.026, FDE)
    w.box((0, 0.015, 0.092), (0.022, 0.21, 0.008), BLK)
    w.ribs(-0.08, 0.115, 15, 0.096, -0.011, 0.011, 0.004, BLK)
    w.box((0.014, 0.03, 0.06), (0.003, 0.055, 0.02), WORN)
    w.cyl((0.013, -0.05, 0.074), (0.024, -0.04, 0.074), 0.008, FDE, seg=10)
    w.box((0, -0.092, 0.082), (0.04, 0.01, 0.008), BLK)
    # buffer tube and adjustable precision stock with cheek riser
    w.cyl((0, -0.085, 0.048), (0, -0.25, 0.048), 0.0155, BLK, seg=12)
    w.plate([(-0.17, 0.076), (-0.36, 0.08), (-0.362, -0.075), (-0.34, -0.078), (-0.28, -0.03), (-0.2, 0.012), (-0.17, 0.014)],
            0.042, BLK, bevel=0.003)
    w.plate([(-0.18, 0.075), (-0.33, 0.08), (-0.33, 0.1), (-0.2, 0.096)], 0.036, BLK, bevel=0.004)  # cheek piece
    w.plate([(-0.36, 0.082), (-0.375, 0.082), (-0.377, -0.078), (-0.362, -0.08)], 0.044, RUBBER)
    w.cyl((0, -0.31, -0.04), (0, -0.31, -0.09), 0.01, BLK, seg=8)                           # monopod
    # free-floated URX rail handguard
    w.cyl((0, 0.12, bore - 0.002), (0, 0.42, bore - 0.002), 0.031, FDE, seg=8, rot=math.pi / 8, smooth=False)
    w.ribs(0.13, 0.41, 20, bore + 0.03, -0.0085, 0.0085, 0.004, FDE)
    for i in range(6):                                                                     # vent slots
        y = 0.16 + i * 0.042
        w.box((0.0295, y, bore - 0.002), (0.003, 0.024, 0.012), BLK, bevel=0)
        w.box((-0.0295, y, bore - 0.002), (0.003, 0.024, 0.012), BLK, bevel=0)
    # barrel and muzzle brake / suppressor mount
    w.cyl((0, 0.42, bore), (0, 0.635, bore), 0.0115, BLK, seg=10, r1=0.0105)
    w.cyl((0, 0.635, bore), (0, 0.675, bore), 0.0135, BLK, seg=10)
    w.disc((0, 0.6755, bore), 0.007, DARK_INSIDE, seg=8)
    # folded Harris bipod
    w.box((0, 0.39, bore - 0.04), (0.04, 0.03, 0.016), BLK)
    for sx in (-1, 1):
        w.cyl((0.017 * sx, 0.39, bore - 0.045), (0.02 * sx, 0.22, bore - 0.05), 0.0055, BLK, seg=6)
        w.cyl((0.02 * sx, 0.22, bore - 0.05), (0.02 * sx, 0.2, bore - 0.05), 0.007, RUBBER, seg=6)
    # Leupold Mk4 3.5-10x scope in rings
    sz = 0.14
    w.cyl((0, -0.05, sz), (0, 0.17, sz), 0.015, BLK, seg=14)
    w.cyl((0, 0.15, sz), (0, 0.19, sz), 0.015, BLK, seg=14, r1=0.026)                     # objective bell
    w.cyl((0, 0.19, sz), (0, 0.235, sz), 0.026, BLK, seg=14)
    w.disc((0, 0.2355, sz), 0.023, GLASS, seg=14)
    w.cyl((0, -0.1, sz), (0, -0.05, sz), 0.02, BLK, seg=14, r1=0.016)                      # eyepiece
    w.cyl((0, -0.115, sz), (0, -0.1, sz), 0.021, RUBBER, seg=14)
    w.disc((0, -0.1155, sz), 0.017, GLASS, seg=14, axis='-Y')
    w.cyl((0, 0.06, sz + 0.012), (0, 0.06, sz + 0.035), 0.013, BLK, seg=10)               # elevation turret
    w.cyl((0.012, 0.06, sz), (0.035, 0.06, sz), 0.013, BLK, seg=10)                       # windage turret
    for y in (-0.02, 0.1):                                                                 # rings
        w.box((0, y, sz - 0.03), (0.026, 0.02, 0.035), BLK)
        w.cyl((0, y - 0.01, sz), (0, y + 0.01, sz), 0.018, BLK, seg=12)
    w.marker("Muzzle", (0, 0.675, bore))
    w.marker("SupportHand", (0, 0.27, bore - 0.034))
    w.marker("Stock", (0, -0.375, 0.04))
    return w


def m3_maaws():
    """Carl Gustaf M3: 84 mm recoilless rifle, 1.065 m. Front grip (left hand), firing grip,
    shoulder rest, venturi at the back."""
    w = Weapon("M3_MAAWS")
    ax = 0.09                 # tube axis above the firing grip
    r = 0.052
    w.cyl((0, -0.44, ax), (0, 0.53, ax), r, GREY, seg=18)                                 # carbon-fibre tube
    w.cyl((0, 0.53, ax), (0, 0.555, ax), r + 0.006, BLK, seg=18)                           # muzzle ring
    w.disc((0, 0.5555, ax), 0.042, DARK_INSIDE, seg=16)
    for y in (-0.1, 0.17, 0.4):                                                            # clamp bands
        w.cyl((0, y - 0.012, ax), (0, y + 0.012, ax), r + 0.004, BLK, seg=18)
    # venturi: hinged steel breech flaring out to the back
    w.cyl((0, -0.44, ax), (0, -0.47, ax), r + 0.006, BLK, seg=18)
    w.cyl((0, -0.47, ax), (0, -0.51, ax), r + 0.002, BLK, seg=18, r1=0.07)
    w.disc((0, -0.5105, ax), 0.064, DARK_INSIDE, seg=16, axis='-Y')
    w.box((0.056, -0.455, ax), (0.014, 0.05, 0.03), BLK)                                  # hinge
    w.box((-0.058, -0.45, ax - 0.01), (0.016, 0.035, 0.03), BLK)                          # venturi lock
    # firing grip with trigger guard, front grip
    w.plate([(-0.02, ax - r + 0.004), (0.03, ax - r + 0.004), (0.022, 0.0), (0.012, -0.1), (-0.025, -0.096), (-0.026, 0.0)], 0.03, POLY, bevel=0.002)
    w.trigger_guard(0.022, 0.08, 0.026, BLK)
    w.plate([(0.2, ax - r + 0.004), (0.25, ax - r + 0.004), (0.248, ax - r - 0.025), (0.24, ax - r - 0.11),
             (0.205, ax - r - 0.108), (0.2, ax - r - 0.02)], 0.03, POLY, bevel=0.002)
    # shoulder rest (folds down below the tube) and the bipod/ carry handle
    w.plate([(-0.32, ax - r + 0.005), (-0.08, ax - r + 0.005), (-0.1, ax - r - 0.03), (-0.3, ax - r - 0.04)], 0.07, RUBBER, bevel=0.006)
    w.plate([(-0.03, ax + r - 0.004), (0.1, ax + r - 0.004), (0.09, ax + r + 0.04), (-0.02, ax + r + 0.04)], 0.012, BLK)
    w.box((0, 0.035, ax + r + 0.042), (0.03, 0.13, 0.01), BLK)                            # carry handle
    # sight unit on the left of the tube, with the iron sights folded alongside
    w.box((-0.065, 0.05, ax + 0.03), (0.02, 0.08, 0.035), BLK)
    w.box((-0.082, 0.05, ax + 0.042), (0.03, 0.12, 0.05), (0.13, 0.14, 0.12), bevel=0.004)
    w.disc((-0.082, 0.1105, ax + 0.045), 0.014, GLASS, seg=10)
    w.cyl((-0.082, -0.01, ax + 0.045), (-0.082, -0.04, ax + 0.045), 0.016, RUBBER, seg=10)
    w.box((-0.06, 0.45, ax + 0.045), (0.008, 0.01, 0.03), BLK)                            # front iron sight
    w.marker("Muzzle", (0, 0.556, ax))
    w.marker("Backblast", (0, -0.51, ax))
    w.marker("SupportHand", (0, 0.224, ax - r - 0.06))
    w.marker("Stock", (0, -0.2, ax - r - 0.03))
    return w


def ar_lower_1980s(w, mag_len=0.175):
    ar_lower(w, mag_color=(0.19, 0.19, 0.20), mag_len=mag_len, curve=0.020)


def m16a2():
    """M16A2, the US rifleman's weapon of the 1980s: 1.006 m, fixed stock, carrying handle, round ribbed handguard."""
    w = Weapon("M16A2")
    bore = 0.058
    ar_lower_1980s(w)
    w.plate([(-0.082, 0.03), (0.112, 0.03), (0.112, 0.082), (-0.06, 0.082), (-0.082, 0.07)], 0.023, BLK)
    w.box((0.0125, 0.02, 0.058), (0.003, 0.05, 0.018), WORN)
    w.cyl((0.012, -0.045, 0.07), (0.022, -0.035, 0.07), 0.008, BLK, seg=10)               # forward assist
    w.plate([(-0.035, 0.066), (-0.015, 0.066), (-0.02, 0.074), (-0.03, 0.074)], 0.032, BLK)    # brass deflector
    w.box((0.0, -0.092, 0.078), (0.036, 0.012, 0.008), BLK)                               # charging handle
    # carrying handle with the A2 rear sight drum
    w.plate([(-0.076, 0.08), (-0.040, 0.08), (-0.030, 0.108), (0.078, 0.108), (0.088, 0.08), (0.106, 0.08), (0.092, 0.124),
             (-0.040, 0.124), (-0.046, 0.136), (-0.072, 0.136), (-0.078, 0.110)], 0.017, BLK)
    w.cyl((-0.011, -0.058, 0.124), (0.016, -0.058, 0.124), 0.008, BLK, seg=10)
    w.cyl((0, -0.058, 0.106), (0, -0.058, 0.112), 0.012, BLK, seg=10)
    # fixed stock
    w.cyl((0, -0.078, 0.046), (0, -0.10, 0.046), 0.019, BLK, seg=12)
    w.plate([(-0.095, 0.064), (-0.335, 0.064), (-0.342, -0.066), (-0.318, -0.070), (-0.20, 0.006), (-0.095, 0.022)], 0.036, POLY, bevel=0.006)
    w.plate([(-0.335, 0.066), (-0.345, 0.066), (-0.352, -0.068), (-0.340, -0.070)], 0.038, RUBBER, bevel=0.002)
    # round handguard, tapering forward, with its ribs
    w.cyl((0, 0.112, bore), (0, 0.128, bore), 0.034, BLK, seg=14)
    w.cyl((0, 0.128, bore), (0, 0.425, bore), 0.0315, POLY, r1=0.0265, seg=14)
    for i in range(13):
        y = 0.145 + i * 0.0215
        r = 0.0325 - i * 0.00038
        w.cyl((0, y, bore), (0, y + 0.009, bore), r, POLY, seg=14, smooth=False)
    w.cyl((0, 0.425, bore), (0, 0.431, bore), 0.027, BLK, seg=14)
    # barrel, front sight tower, bayonet lug, flash hider
    w.cyl((0, 0.43, bore), (0, 0.615, bore), 0.0094, BLK, seg=10)
    w.plate([(0.446, bore - 0.012), (0.482, bore - 0.012), (0.478, bore + 0.012), (0.470, bore + 0.060), (0.460, bore + 0.060), (0.449, bore + 0.012)], 0.013, BLK)
    w.cyl((0, 0.465, bore + 0.058), (0, 0.465, bore + 0.072), 0.002, BLK, seg=6)
    w.plate([(0.470, bore - 0.008), (0.498, bore - 0.008), (0.498, bore - 0.022), (0.470, bore - 0.022)], 0.010, BLK)
    w.cyl((0, 0.615, bore), (0, 0.655, bore), 0.0112, BLK, seg=10)
    w.disc((0, 0.6555, bore), 0.0065, DARK_INSIDE, seg=8)
    # sling, slack along the left side
    pts = [(0, 0.445, bore - 0.02), (-0.018, 0.33, bore - 0.085), (-0.022, 0.14, bore - 0.125), (-0.022, -0.06, bore - 0.14), (-0.016, -0.22, bore - 0.11), (0, -0.315, bore - 0.10)]
    for a, b in zip(pts, pts[1:]):
        w.cyl(a, b, 0.012, OD, seg=4, smooth=False, sx=0.25, caps=(False, False))
    w.marker("Muzzle", (0, 0.656, bore))
    w.marker("SupportHand", (0, 0.255, bore - 0.033))
    w.marker("Stock", (0, -0.35, 0.03))
    return w


def m21():
    """M21: the Army's sniper rifle until the M24 (1988): an accurized M14 with the ART scope. 1.12 m."""
    w = Weapon("M21")
    bore = 0.062
    wood = (0.27, 0.16, 0.09)
    # stock in one piece: butt, semi pistol grip, fore-end
    w.plate([(-0.37, 0.036), (-0.13, 0.040), (-0.05, 0.022), (0.02, 0.030), (0.40, 0.046), (0.40, 0.016), (0.20, -0.002), (0.045, -0.006),
             (0.012, -0.010), (-0.006, -0.062), (-0.040, -0.070), (-0.060, -0.030), (-0.20, -0.062), (-0.368, -0.098)], 0.042, wood, bevel=0.007)
    w.plate([(-0.368, 0.038), (-0.382, 0.038), (-0.380, -0.100), (-0.366, -0.100)], 0.043, RUBBER)
    w.plate([(-0.06, 0.026), (0.155, 0.026), (0.155, 0.066), (0.02, 0.076), (-0.06, 0.056)], 0.032, BLK)           # receiver
    w.cyl((0.014, 0.07, 0.055), (0.036, 0.06, 0.052), 0.005, WORN, seg=8)                  # operating rod handle
    w.plate([(0.060, 0.0), (0.118, 0.0), (0.124, -0.115), (0.066, -0.118)], 0.026, BLK, bevel=0.002)               # 20 rounds
    w.trigger_guard(0.0, 0.055, -0.006, BLK)
    w.cyl((0, 0.15, bore + 0.008), (0, 0.40, bore + 0.004), 0.021, POLY, r1=0.018, seg=12)   # fibreglass handguard
    w.cyl((0, 0.15, bore), (0, 0.675, bore), 0.0095, BLK, seg=10)
    w.cyl((0, 0.40, bore - 0.022), (0, 0.50, bore - 0.022), 0.009, BLK, seg=8)               # gas cylinder
    w.box((0, 0.492, bore - 0.010), (0.016, 0.016, 0.036), BLK)
    w.cyl((0, 0.655, bore), (0, 0.735, bore), 0.0115, BLK, seg=10)
    w.box((0, 0.667, bore + 0.018), (0.005, 0.018, 0.026), BLK)
    w.disc((0, 0.7355, bore), 0.006, DARK_INSIDE, seg=8)
    sz = 0.122
    w.cyl((0, -0.10, sz), (0, -0.055, sz), 0.0205, BLK, r1=0.015, seg=14)
    w.cyl((0, -0.055, sz), (0, 0.15, sz), 0.0128, BLK, seg=14)
    w.cyl((0, 0.15, sz), (0, 0.185, sz), 0.0128, BLK, r1=0.0235, seg=14)
    w.cyl((0, 0.185, sz), (0, 0.235, sz), 0.0235, BLK, seg=14)
    w.disc((0, 0.2355, sz), 0.021, GLASS, seg=14)
    w.disc((0, -0.1005, sz), 0.018, GLASS, seg=14, axis='-Y')
    w.cyl((0, 0.05, sz + 0.010), (0, 0.05, sz + 0.027), 0.010, BLK, seg=10)
    w.cyl((0.010, 0.05, sz), (0.027, 0.05, sz), 0.010, BLK, seg=10)
    for y in (0.0, 0.10):
        w.box((0, y, 0.095), (0.022, 0.018, 0.045), BLK)
    w.marker("Muzzle", (0, 0.736, bore))
    w.marker("SupportHand", (0, 0.27, 0.005))
    w.marker("Stock", (0, -0.38, -0.02))
    return w


def m136_at4():
    """M136 AT4: the 84 mm launcher of every US squad from 1987. 1.02 m, fired once and thrown away."""
    w = Weapon("M136_AT4")
    ax = 0.085
    tube = (0.24, 0.26, 0.17)
    w.cyl((0, -0.44, ax), (0, 0.50, ax), 0.046, tube, seg=18)
    w.cyl((0, 0.47, ax), (0, 0.545, ax), 0.054, BLK, seg=18)                               # front shock absorber
    w.cyl((0, 0.545, ax), (0, 0.555, ax), 0.050, RUBBER, seg=18)
    w.disc((0, 0.5555, ax), 0.042, (0.45, 0.43, 0.36), seg=16)                             # its cover
    w.cyl((0, -0.38, ax), (0, -0.44, ax), 0.050, BLK, seg=18)
    w.cyl((0, -0.44, ax), (0, -0.475, ax), 0.050, BLK, r1=0.060, seg=18)                    # venturi
    w.disc((0, -0.4755, ax), 0.050, DARK_INSIDE, seg=16, axis='-Y')
    for y in (-0.20, 0.13, 0.36):
        w.cyl((0, y - 0.008, ax), (0, y + 0.008, ax), 0.0485, BLK, seg=18)
    w.cyl((0, 0.40, ax), (0, 0.425, ax), 0.0468, (0.66, 0.55, 0.16), seg=18)                # yellow band: live
    w.plate([(-0.018, ax - 0.042), (0.022, ax - 0.042), (0.014, -0.092), (-0.022, -0.088)], 0.026, POLY, bevel=0.003)
    w.plate([(-0.20, ax - 0.040), (-0.06, ax - 0.040), (-0.075, ax - 0.070), (-0.185, ax - 0.072)], 0.060, RUBBER, bevel=0.006)    # shoulder stop
    w.box((0.0, 0.0, ax + 0.052), (0.020, 0.11, 0.016), BLK)                               # firing mechanism
    w.cyl((0.008, 0.04, ax + 0.062), (0.020, 0.04, ax + 0.062), 0.007, (0.55, 0.10, 0.07), seg=8)     # red button
    w.box((-0.030, 0.30, ax + 0.052), (0.014, 0.036, 0.034), BLK)                          # sights up
    w.box((-0.030, -0.06, ax + 0.052), (0.014, 0.030, 0.034), BLK)
    pts = [(-0.02, 0.45, ax - 0.045), (-0.045, 0.22, ax - 0.115), (-0.045, -0.06, ax - 0.125), (-0.02, -0.36, ax - 0.045)]
    for a, b in zip(pts, pts[1:]):
        w.cyl(a, b, 0.016, OD, seg=4, smooth=False, sx=0.2, caps=(False, False))
    w.marker("Muzzle", (0, 0.556, ax))
    w.marker("Backblast", (0, -0.476, ax))
    w.marker("SupportHand", (0, 0.24, ax - 0.050))
    w.marker("Stock", (0, -0.16, ax - 0.07))
    return w


def ak74():
    """AK-74: the AKM's shape with the big muzzle brake, the straighter plum magazine and the grooved butt. 0.94 m."""
    w = akm("AK74", mag=dict(curve=0.040, length=0.200, depth=0.058, w_mag=0.024, color=(0.28, 0.10, 0.055)), brake=True)
    for sx in (-1, 1):
        w.plate([(-0.15, 0.022), (-0.29, 0.002), (-0.29, -0.010), (-0.15, 0.010)], 0.002, (0.10, 0.045, 0.02), x=0.0195 * sx, bevel=0)
    return w


# =====================================================================================
# Enemy weapons (Kalashnikov family, RPG-7)
# =====================================================================================

def ak_mag(w, y_top, curve=0.085, length=0.205, color=BAKELITE, depth=0.064, w_mag=0.026):
    """The banana: front and back edges are arcs."""
    back, front = [], []
    n = 9
    for i in range(n):
        t = i / (n - 1)
        z = -length * t
        dy = curve * t * t + 0.02 * t
        back.append((y_top + dy, z))
        front.append((y_top + depth + dy + 0.006 * t, z))
    w.plate(back + list(reversed(front)), w_mag, color, bevel=0.002)
    # ribs on the sides
    for i in range(2, n - 1, 2):
        t = i / (n - 1)
        z = -length * t
        dy = curve * t * t + 0.02 * t
        w.box((0, y_top + dy + depth * 0.5, z), (w_mag + 0.002, depth * 0.85, 0.004), color, bevel=0)
    w.box((0, y_top + curve + 0.02 + depth * 0.5, -length - 0.004), (w_mag + 0.003, depth + 0.01, 0.008), STEEL)
    w.box((0, y_top - 0.005, -0.01), (0.012, 0.012, 0.02), STEEL)                          # rear lug


def ak_receiver(w, length=0.25, y0=-0.08, height=0.068, width=0.03):
    y1 = y0 + length
    w.plate([(y0, 0.0), (y1, 0.0), (y1, height - 0.008), (y1 - 0.01, height), (y0 + 0.012, height), (y0, height - 0.012)],
            width, STEEL, bevel=0.0015)
    # dust cover: rounded top with ribs
    w.cyl((0, y0 + 0.004, height - 0.005), (0, y1 - 0.04, height - 0.005), width * 0.5, STEEL, seg=10, sx=1.0)
    for i in range(3):
        w.box((0, y0 + 0.03 + i * 0.012, height + 0.009), (width * 0.75, 0.004, 0.004), STEEL, bevel=0)
    # selector lever (right side, long and flat) and charging handle
    w.plate([(y0 + 0.02, 0.05), (y0 + 0.14, 0.046), (y0 + 0.14, 0.04), (y0 + 0.03, 0.038), (y0 + 0.02, 0.03)], 0.003, STEEL, x=width / 2 + 0.002, bevel=0)
    w.box((width / 2 + 0.004, y1 - 0.06, 0.05), (0.004, 0.08, 0.008), WORN, bevel=0)      # bolt carrier
    w.cyl((width / 2, y1 - 0.03, 0.05), (width / 2 + 0.028, y1 - 0.03, 0.05), 0.0055, STEEL, seg=8)
    w.box((0, y1 + 0.005, 0.03), (width * 0.85, 0.012, 0.05), STEEL)                       # front trunnion
    w.box((0, y0 - 0.006, 0.032), (width * 0.95, 0.014, 0.06), STEEL)                      # rear trunnion


def akm(name="AKM", mag=None, brake=False):
    w = Weapon(name)
    bore = 0.048
    ak_receiver(w)
    w.pistol_grip(BAKELITE, w=0.028, y=-0.005)
    w.trigger_guard(0.0, 0.075, 0.0, STEEL)
    ak_mag(w, 0.09, **(mag or {}))
    # laminated wood stock: drops down to the butt, steel butt plate
    w.plate([(-0.085, 0.064), (-0.31, 0.034), (-0.318, -0.095), (-0.29, -0.104), (-0.16, -0.042), (-0.085, 0.004)], 0.038, WOOD_AK, bevel=0.004)
    w.plate([(-0.312, 0.036), (-0.324, 0.036), (-0.332, -0.096), (-0.318, -0.106)], 0.04, STEEL)
    w.box((0.021, -0.2, 0.0), (0.003, 0.03, 0.012), STEEL, bevel=0)                         # sling loop
    # handguards: lower wood with finger swells, upper over the gas tube
    w.plate([(0.175, 0.004), (0.365, 0.016), (0.365, 0.054), (0.175, 0.058)], 0.046, WOOD_AK, bevel=0.005)
    w.cyl((0, 0.17, bore), (0, 0.53, bore), 0.0085, STEEL, seg=10)
    w.cyl((0, 0.2, bore + 0.031), (0, 0.42, bore + 0.031), 0.0095, STEEL, seg=10)          # gas tube
    w.cyl((0, 0.2, bore + 0.034), (0, 0.345, bore + 0.034), 0.016, WOOD_AK, seg=10, sx=1.05)  # upper handguard
    w.plate([(0.4, bore - 0.012), (0.44, bore - 0.012), (0.44, bore + 0.042), (0.405, bore + 0.042)], 0.024, STEEL)  # gas block
    # rear sight leaf on the trunnion
    w.plate([(0.15, 0.068), (0.205, 0.068), (0.21, 0.078), (0.15, 0.09)], 0.022, STEEL, bevel=0)
    # front sight tower and slant brake
    w.plate([(0.48, bore - 0.014), (0.52, bore - 0.014), (0.52, bore + 0.012), (0.505, bore + 0.06), (0.493, bore + 0.06)], 0.022, STEEL, bevel=0.001)
    end = 0.60 if brake else 0.565
    if brake:
        w.cyl((0, 0.525, bore), (0, 0.545, bore), 0.0125, STEEL, seg=10)
        w.cyl((0, 0.545, bore), (0, 0.553, bore), 0.0095, STEEL, seg=10)
        w.cyl((0, 0.553, bore), (0, end, bore), 0.0135, STEEL, seg=10)
        for y in (0.563, 0.583):
            w.box((0, y, bore), (0.0275, 0.009, 0.012), DARK_INSIDE, bevel=0)
    else:
        w.cyl((0, 0.53, bore), (0, 0.565, bore), 0.0115, STEEL, seg=10)
        w.box((0.006, 0.555, bore + 0.007), (0.012, 0.02, 0.006), STEEL, bevel=0)
    w.disc((0, end + 0.0005, bore), 0.006, DARK_INSIDE, seg=8)
    w.cyl((0, 0.37, bore - 0.017), (0, 0.5, bore - 0.017), 0.003, STEEL, seg=6)           # cleaning rod
    w.marker("Muzzle", (0, end, bore))
    w.marker("SupportHand", (0, 0.27, 0.01))
    w.marker("Stock", (0, -0.325, 0.0))
    return w


def pkm():
    w = Weapon("PKM")
    bore = 0.058
    w.plate([(-0.11, 0.0), (0.19, 0.0), (0.19, 0.092), (0.05, 0.1), (-0.09, 0.1), (-0.11, 0.08)], 0.046, STEEL, bevel=0.002)
    w.plate([(-0.07, 0.1), (0.15, 0.1), (0.15, 0.108), (-0.04, 0.114)], 0.042, STEEL)     # feed cover
    w.box((0.025, 0.02, 0.05), (0.004, 0.18, 0.02), WORN, bevel=0)
    w.box((0.04, 0.12, 0.045), (0.03, 0.014, 0.016), STEEL)                                # charging handle (right)
    w.pistol_grip(BAKELITE, w=0.028, y=-0.03)
    w.trigger_guard(-0.02, 0.05, 0.0, STEEL)
    # skeleton thumbhole stock: top strut, lower strut, butt
    w.plate([(-0.11, 0.09), (-0.4, 0.07), (-0.4, 0.046), (-0.12, 0.056)], 0.036, WOOD_AK, bevel=0.004)
    w.plate([(-0.05, -0.095), (-0.385, -0.08), (-0.385, -0.06), (-0.07, -0.075)], 0.03, WOOD_AK, bevel=0.004)
    w.plate([(-0.37, 0.075), (-0.405, 0.075), (-0.405, -0.09), (-0.37, -0.09)], 0.04, WOOD_AK, bevel=0.004)
    w.plate([(-0.405, 0.075), (-0.415, 0.075), (-0.415, -0.09), (-0.405, -0.09)], 0.042, STEEL)
    w.plate([(-0.11, 0.08), (-0.075, 0.08), (-0.065, -0.09), (-0.09, -0.09)], 0.026, WOOD_AK, bevel=0.003)
    # fluted barrel, carrying handle, gas tube, bipod, flash hider
    w.cyl((0, 0.19, bore), (0, 0.745, bore), 0.0125, STEEL, seg=10, r1=0.0105)
    for i in range(8):
        a = i * math.tau / 8
        w.box((math.sin(a) * 0.0125, 0.29, bore + math.cos(a) * 0.0125), (0.003, 0.18, 0.003), WORN, bevel=0)
    w.cyl((0, 0.745, bore), (0, 0.79, bore), 0.0125, STEEL, seg=8)
    for i in range(4):                                                                     # flash hider slots
        a = i * math.tau / 4 + math.pi / 4
        w.box((math.sin(a) * 0.0128, 0.77, bore + math.cos(a) * 0.0128), (0.004, 0.035, 0.004), DARK_INSIDE, bevel=0)
    w.plate([(0.22, bore + 0.01), (0.23, bore + 0.01), (0.245, bore + 0.07), (0.33, bore + 0.075), (0.335, bore + 0.067),
             (0.25, bore + 0.06)], 0.014, WOOD_AK)
    w.cyl((0, 0.19, bore - 0.03), (0, 0.5, bore - 0.03), 0.01, STEEL, seg=8)
    w.box((0, 0.515, bore - 0.015), (0.028, 0.04, 0.045), STEEL)                           # gas block + bipod
    for sx in (-1, 1):
        w.cyl((0.017 * sx, 0.51, bore - 0.035), (0.02 * sx, 0.24, bore - 0.04), 0.0055, STEEL, seg=6)
        w.box((0.02 * sx, 0.245, bore - 0.04), (0.012, 0.02, 0.008), STEEL)
    w.plate([(0.7, bore + 0.006), (0.718, bore + 0.006), (0.714, bore + 0.06), (0.704, bore + 0.06)], 0.012, STEEL, bevel=0)
    w.plate([(0.12, 0.1), (0.175, 0.1), (0.175, 0.112), (0.13, 0.12)], 0.024, STEEL, bevel=0)  # rear sight
    # 100-round box on the right, belt into the feed tray
    w.box((0.028, 0.06, -0.075), (0.075, 0.13, 0.115), OD, bevel=0.004)
    w.box((0.028, 0.06, -0.015), (0.078, 0.133, 0.008), OD, bevel=0.002)
    w.box((0.028, 0.06, -0.135), (0.072, 0.12, 0.006), OD)
    w.box((0.067, 0.06, -0.075), (0.004, 0.09, 0.07), (0.25, 0.27, 0.17), bevel=0.002)
    w.box((0.028, 0.06, 0.0), (0.02, 0.04, 0.01), STEEL)                                   # hook to the receiver
    for i in range(5):
        y = 0.075 + i * 0.012
        w.cyl((0.035, y, 0.03 - i * 0.008), (0.068, y, 0.035 - i * 0.008), 0.0042, BRASS, seg=6)
    w.marker("Muzzle", (0, 0.79, bore))
    w.marker("SupportHand", (0, 0.3, bore - 0.03))
    w.marker("Stock", (0, -0.415, 0.0))
    return w


def svd():
    w = Weapon("SVD")
    bore = 0.05
    ak_receiver(w, length=0.27, y0=-0.09, height=0.07, width=0.03)
    # thumbhole stock: the front of the hole is the grip
    w.plate([(-0.03, 0.0), (0.012, 0.0), (0.004, -0.04), (-0.008, -0.1), (-0.044, -0.098), (-0.04, -0.03), (-0.06, 0.0)], 0.03, WOOD, bevel=0.003)
    w.plate([(-0.096, 0.07), (-0.41, 0.06), (-0.41, 0.03), (-0.11, 0.035)], 0.036, WOOD, bevel=0.004)  # comb strut
    w.plate([(-0.18, 0.064), (-0.33, 0.06), (-0.33, 0.09), (-0.2, 0.088)], 0.03, WOOD, bevel=0.005)    # cheek rest
    w.plate([(-0.044, -0.09), (-0.4, -0.12), (-0.4, -0.098), (-0.05, -0.072)], 0.028, WOOD, bevel=0.004)
    w.plate([(-0.38, 0.062), (-0.415, 0.062), (-0.415, -0.122), (-0.38, -0.122)], 0.04, WOOD, bevel=0.004)
    w.plate([(-0.415, 0.062), (-0.425, 0.062), (-0.425, -0.122), (-0.415, -0.122)], 0.042, RUBBER)
    w.trigger_guard(0.01, 0.075, 0.0, STEEL)
    # 10-round box magazine
    w.plate([(0.09, 0.0), (0.16, 0.0), (0.17, -0.11), (0.105, -0.114)], 0.024, STEEL, bevel=0.002)
    # vented wooden handguard
    w.cyl((0, 0.18, bore), (0, 0.42, bore), 0.028, WOOD, seg=10, sx=0.85)
    for i in range(6):
        y = 0.2 + i * 0.036
        w.box((0.0235, y, bore + 0.006), (0.004, 0.018, 0.01), DARK_INSIDE, bevel=0)
        w.box((-0.0235, y, bore + 0.006), (0.004, 0.018, 0.01), DARK_INSIDE, bevel=0)
    w.cyl((0, 0.17, bore + 0.002), (0, 0.18, bore + 0.002), 0.031, STEEL, seg=10)
    w.cyl((0, 0.42, bore), (0, 0.43, bore), 0.03, STEEL, seg=10)
    # barrel, gas block with bayonet lug, front sight, slotted flash hider
    w.cyl((0, 0.43, bore), (0, 0.745, bore), 0.0105, STEEL, seg=10, r1=0.009)
    w.plate([(0.43, bore - 0.02), (0.47, bore - 0.02), (0.47, bore + 0.028), (0.43, bore + 0.03)], 0.026, STEEL)
    w.plate([(0.71, bore - 0.005), (0.73, bore - 0.005), (0.726, bore + 0.05), (0.714, bore + 0.05)], 0.012, STEEL, bevel=0)
    w.cyl((0, 0.745, bore), (0, 0.805, bore), 0.0125, STEEL, seg=10)
    for i in range(5):
        a = i * math.tau / 5
        w.box((math.sin(a) * 0.0128, 0.78, bore + math.cos(a) * 0.0128), (0.004, 0.04, 0.004), DARK_INSIDE, bevel=0)
    # PSO-1 scope on the left-side rail
    sx_, sz = -0.012, 0.125
    w.box((-0.024, 0.02, 0.06), (0.012, 0.13, 0.05), STEEL)                                # side rail mount
    w.box((-0.02, 0.02, 0.1), (0.018, 0.1, 0.03), STEEL)
    w.cyl((sx_, -0.07, sz), (sx_, 0.16, sz), 0.013, BLK, seg=14)
    w.cyl((sx_, 0.14, sz), (sx_, 0.22, sz), 0.018, BLK, seg=14)                            # objective + sunshade
    w.disc((sx_, 0.2205, sz), 0.016, GLASS, seg=12)
    w.cyl((sx_, -0.15, sz), (sx_, -0.07, sz), 0.017, BLK, seg=14, r1=0.014)
    w.cyl((sx_, -0.175, sz), (sx_, -0.15, sz), 0.021, RUBBER, seg=14, r1=0.018)            # eyecup
    w.cyl((sx_, 0.04, sz + 0.012), (sx_, 0.04, sz + 0.03), 0.017, BLK, seg=12)             # elevation drum
    w.cyl((sx_ + 0.012, 0.06, sz), (sx_ + 0.03, 0.06, sz), 0.015, BLK, seg=12)             # windage drum
    w.box((sx_ - 0.018, 0.02, sz + 0.005), (0.012, 0.02, 0.016), BLK)                      # battery / reticle light
    w.marker("Muzzle", (0, 0.805, bore))
    w.marker("SupportHand", (0, 0.3, bore - 0.028))
    w.marker("Stock", (0, -0.425, -0.03))
    return w


def rpg7():
    """RPG-7: 0.95 m tube (40 mm), firing grip, rear grip, wooden heat guard, flared exhaust,
    PGO-7 optic on the left. The PG-7V round is the child mesh RPG7_Round."""
    w = Weapon("RPG7")
    ax = 0.075
    r = 0.025
    w.cyl((0, -0.53, ax), (0, 0.3, ax), r, STEEL, seg=14)
    w.cyl((0, 0.27, ax), (0, 0.3, ax), r + 0.004, STEEL, seg=14)                           # muzzle ring
    w.disc((0, 0.3005, ax), r - 0.004, DARK_INSIDE, seg=12)
    # heat guards: two wooden sections with steel bands
    w.cyl((0, -0.36, ax), (0, -0.15, ax), 0.037, WOOD, seg=14)
    w.cyl((0, -0.1, ax), (0, 0.13, ax), 0.034, WOOD, seg=14)
    for y in (-0.36, -0.15, -0.1, 0.13):
        w.cyl((0, y - 0.006, ax), (0, y + 0.006, ax), 0.039, STEEL, seg=14)
    # flared exhaust cone at the back
    w.cyl((0, -0.53, ax), (0, -0.6, ax), r, STEEL, seg=14, r1=0.034)
    w.cyl((0, -0.6, ax), (0, -0.65, ax), 0.034, STEEL, seg=14, r1=0.047)
    w.disc((0, -0.6505, ax), 0.042, DARK_INSIDE, seg=14, axis='-Y')
    # firing grip with trigger guard (in front of the heat guard), rear grip
    w.plate([(-0.022, ax - 0.03), (0.032, ax - 0.03), (0.022, 0.0), (0.012, -0.1), (-0.024, -0.096), (-0.026, 0.0)], 0.03, BAKELITE, bevel=0.002)
    w.trigger_guard(0.022, 0.075, 0.03, STEEL)
    w.plate([(0.064, ax - 0.03), (0.08, ax - 0.03), (0.08, 0.02), (0.07, 0.02)], 0.014, STEEL, bevel=0)
    w.plate([(-0.085, ax - 0.034), (-0.04, ax - 0.034), (-0.048, -0.02), (-0.056, -0.075), (-0.088, -0.072), (-0.084, -0.01)], 0.028, BAKELITE, bevel=0.002)
    # iron sights (folding front, rear leaf), PGO-7 on its bracket on the left
    w.plate([(0.21, ax + r), (0.225, ax + r), (0.222, ax + r + 0.05), (0.212, ax + r + 0.05)], 0.008, STEEL, bevel=0)
    w.plate([(0.0, ax + r), (0.03, ax + r), (0.025, ax + r + 0.032), (0.005, ax + r + 0.032)], 0.012, STEEL, bevel=0)
    w.box((-0.032, 0.04, ax + 0.01), (0.012, 0.06, 0.03), STEEL)
    w.box((-0.048, 0.04, ax + 0.035), (0.03, 0.05, 0.03), BLK)
    w.cyl((-0.05, -0.04, ax + 0.045), (-0.05, 0.12, ax + 0.045), 0.016, BLK, seg=12)
    w.cyl((-0.05, 0.1, ax + 0.045), (-0.05, 0.13, ax + 0.045), 0.02, BLK, seg=12)
    w.disc((-0.05, 0.1305, ax + 0.045), 0.017, GLASS, seg=12)
    w.cyl((-0.05, -0.085, ax + 0.045), (-0.05, -0.04, ax + 0.045), 0.022, RUBBER, seg=12, r1=0.018)
    w.cyl((-0.05, 0.03, ax + 0.06), (-0.05, 0.03, ax + 0.075), 0.01, BLK, seg=10)
    w.box((0.03, -0.25, ax - 0.03), (0.004, 0.03, 0.012), STEEL, bevel=0)                 # sling swivel

    rnd = Weapon("RPG7_Round")
    # PG-7V: sustainer motor sticking out of the tube, then the 85 mm warhead and the ogive
    rnd.cyl((0, 0.3, ax), (0, 0.43, ax), 0.024, (0.15, 0.17, 0.12), seg=12)
    rnd.cyl((0, 0.43, ax), (0, 0.47, ax), 0.024, WARHEAD, seg=14, r1=0.0425)
    rnd.cyl((0, 0.47, ax), (0, 0.6, ax), 0.0425, WARHEAD, seg=16)
    rnd.cyl((0, 0.6, ax), (0, 0.72, ax), 0.0425, WARHEAD, seg=16, r1=0.014)
    rnd.cyl((0, 0.72, ax), (0, 0.765, ax), 0.014, (0.55, 0.55, 0.5), seg=10, r1=0.007)    # piezo nose fuze
    rnd.cyl((0, 0.53, ax), (0, 0.54, ax), 0.0435, (0.6, 0.48, 0.12), seg=16)               # yellow stencil band
    w.children.append(rnd)
    w.marker("Muzzle", (0, 0.3, ax))
    w.marker("Backblast", (0, -0.65, ax))
    w.marker("SupportHand", (0, -0.068, -0.03))
    w.marker("Stock", (0, -0.25, ax - 0.037))
    return w


BUILDERS = [m4a1, m249, m110, m3_maaws, akm, pkm, svd, rpg7, m16a2, m21, m136_at4, ak74]


def make_material():
    mat = bpy.data.materials.new("WeaponVC")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.55
    bsdf.inputs["Metallic"].default_value = 0.15
    return mat


def build(out_path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    coll = bpy.context.scene.collection
    mat = make_material()
    objs = []
    for fn in BUILDERS:
        w = fn()
        tris = w.tri_count() + sum(c.tri_count() for c in w.children)
        ob = w.build_mesh(coll, mat)
        objs.append(ob)
        print("%-10s %5d tris  %.3f m" % (ob.name, tris, ob.dimensions.y))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format='GLB', export_vertex_color='ACTIVE',
                              export_apply=True, export_yup=True, export_cameras=False, export_lights=False)
    print("wrote", out_path)
    return objs


# ------------------------------------------------------------------------------ previews

def _look_at(ob, target):
    d = Vector(target) - ob.location
    ob.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def render_previews(objs, out_dir):
    scn = bpy.context.scene
    scn.render.engine = 'CYCLES'
    scn.cycles.device = 'CPU'
    scn.cycles.samples = 48
    scn.cycles.use_denoising = True
    scn.render.film_transparent = False
    scn.view_settings.view_transform = 'AgX'
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.57, 0.6, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    scn.world = world
    # backdrop
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0.3, 0, -1.6))
    floor = bpy.context.active_object
    fm = bpy.data.materials.new("floor")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.32, 0.3, 0.26, 1)
    floor.data.materials.append(fm)
    floor.rotation_euler = (0, math.radians(90), 0)
    floor.location = (-0.3, 0, 0)
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(-25), math.radians(40))
    scn.collection.objects.link(sun)
    fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", 'AREA'))
    fill.data.energy = 120
    fill.data.size = 3
    fill.location = (2.5, -1, 1.5)
    _look_at(fill, (0, 0, 0))
    scn.collection.objects.link(fill)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scn.collection.objects.link(cam)
    scn.camera = cam

    # 1) line-up, right side, two columns (friendly left, enemy right)
    for i, ob in enumerate(objs):
        col, row = (0, i) if i < 4 else (1, i - 4)
        ob.location = (0, col * 1.55, -row * 0.36)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 3.0
    cam.location = (3, 0.85, -0.55)
    cam.rotation_euler = (math.radians(90), 0, math.radians(90))
    scn.render.resolution_x, scn.render.resolution_y = 1800, 960
    scn.render.filepath = os.path.join(out_dir, "weapons_lineup.png")
    bpy.ops.render.render(write_still=True)

    # 2) close three-quarter views per weapon
    cam.data.type = 'PERSP'
    cam.data.lens = 50
    scn.render.resolution_x, scn.render.resolution_y = 1400, 800
    for ob in objs:
        ob.hide_render = True
        for c in ob.children_recursive:
            c.hide_render = True
    for ob in objs:
        ob.hide_render = False
        for c in ob.children_recursive:
            c.hide_render = False
        ob.location = (0, 0, 0)
        L = ob.dimensions.y
        mid = Vector((0, 0.08, 0.02))
        cam.location = mid + Vector((L * 0.95, -L * 0.55, L * 0.38))
        _look_at(cam, mid)
        floor.location = (0, 0, -0.35)
        floor.rotation_euler = (0, 0, 0)
        scn.render.filepath = os.path.join(out_dir, "weapon_%s.png" % ob.name.lower())
        bpy.ops.render.render(write_still=True)
        ob.hide_render = True
        for c in ob.children_recursive:
            c.hide_render = True


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "..", "models", "infantry_weapons.glb")
    preview = None
    rest = []
    i = 0
    while i < len(args):
        if args[i] == "--preview":
            preview = args[i + 1]
            i += 2
        else:
            rest.append(args[i])
            i += 1
    if rest:
        out = rest[0]
    objs = build(os.path.abspath(out))
    if preview:
        render_previews(objs, os.path.abspath(preview))

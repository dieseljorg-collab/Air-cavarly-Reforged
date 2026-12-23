# Builds models/soldiers.glb: low-poly infantry for the phone game, made entirely by script.
#
#   pip install bpy==5.3.1        (or run inside Blender: blender -b -P tools/soldiers/build_soldiers.py)
#   python tools/soldiers/build_soldiers.py [out.glb]
#
# One armature (22 bones), eight skinned mesh variants that share it (one material, vertex colours,
# about 1.3-1.8k triangles each) and baked animation clips. Each body part is weighted to a single
# bone (rigid, segmented style), so there is no texture and each soldier is one draw call.
#
# Variants: F_Rifleman F_Medic F_Gunner F_Sniper (friendlies: helmet, plate carrier, OCP colours)
#           E_Turban E_Pakol E_Shemagh E_Rocket  (enemies: tunic, chest rig, local headgear)
# Clips (30 fps): Idle Aim Walk Run Crouch CrouchWalk Sit Death Wounded Carried Treat Rope
#
# Blender frame: Z up, the soldier faces -Y, his left is +X. The glTF export turns that into Godot's
# +Y up with the soldier facing +Z; soldier.gd turns the model round to face -Z.
# The "weapon" bone (child of chest) is where the gun goes: its origin is the right hand's grip,
# the barrel along -Y (Blender) at rest. The poses keep both hands on it via IK, then everything is
# baked to plain keys on the deform bones, so the glb has no constraints.
import bpy, bmesh, math, sys, os
from mathutils import Vector, Matrix, Euler, Quaternion

OUT = sys.argv[-1] if sys.argv[-1].endswith(".glb") else os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "models", "soldiers.glb")
FPS = 30

# --- scene -------------------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = FPS

# --- skeleton (rest pose: standing, arms hanging slightly out, elbows/knees slightly bent) -------
GRIP = Vector((-0.10, -0.25, 1.43))     # right-hand grip with the rifle shouldered (Aim pose)
BONES = [
    # name, head, tail, parent, deform
    ("root", (0, 0, 0), (0, 0.15, 0), None, True),
    ("hips", (0, 0, 0.97), (0, 0, 1.07), "root", True),
    ("spine", (0, 0, 1.07), (0, 0, 1.25), "hips", True),
    ("chest", (0, 0, 1.25), (0, 0, 1.46), "spine", True),
    ("neck", (0, 0, 1.46), (0, 0, 1.56), "chest", True),
    ("head", (0, 0, 1.56), (0, 0, 1.80), "neck", True),
    ("upper_arm_L", (0.20, 0.02, 1.43), (0.25, 0.05, 1.15), "chest", True),
    ("forearm_L", (0.25, 0.05, 1.15), (0.27, 0.0, 0.89), "upper_arm_L", True),
    ("hand_L", (0.27, 0.0, 0.89), (0.275, -0.01, 0.80), "forearm_L", True),
    ("upper_arm_R", (-0.20, 0.02, 1.43), (-0.25, 0.05, 1.15), "chest", True),
    ("forearm_R", (-0.25, 0.05, 1.15), (-0.27, 0.0, 0.89), "upper_arm_R", True),
    ("hand_R", (-0.27, 0.0, 0.89), (-0.275, -0.01, 0.80), "forearm_R", True),
    ("thigh_L", (0.10, 0.0, 0.95), (0.11, -0.03, 0.52), "hips", True),
    ("shin_L", (0.11, -0.03, 0.52), (0.11, 0.01, 0.10), "thigh_L", True),
    ("foot_L", (0.11, 0.01, 0.10), (0.11, -0.13, 0.03), "shin_L", True),
    ("thigh_R", (-0.10, 0.0, 0.95), (-0.11, -0.03, 0.52), "hips", True),
    ("shin_R", (-0.11, -0.03, 0.52), (-0.11, 0.01, 0.10), "thigh_R", True),
    ("foot_R", (-0.11, 0.01, 0.10), (-0.11, -0.13, 0.03), "shin_R", True),
    ("weapon", tuple(GRIP), tuple(GRIP + Vector((0, 0.12, 0))), "chest", True),
    # control bones (removed before export)
    ("ik_foot_L", (0.11, 0.01, 0.10), (0.11, -0.13, 0.03), "root", False),
    ("ik_foot_R", (-0.11, 0.01, 0.10), (-0.11, -0.13, 0.03), "root", False),
    ("grip_R", tuple(GRIP + Vector((0.0, 0.05, -0.05))), tuple(GRIP + Vector((0, 0.15, -0.05))), "weapon", False),
    ("grip_L", tuple(GRIP + Vector((0.03, -0.20, -0.06))), tuple(GRIP + Vector((0.03, -0.10, -0.06))), "weapon", False),
    ("tgt_L", (0.3, -0.3, 1.0), (0.3, -0.2, 1.0), "root", False),
    ("tgt_R", (-0.3, -0.3, 1.0), (-0.3, -0.2, 1.0), "root", False),
]

arm_data = bpy.data.armatures.new("SoldierRig")
rig = bpy.data.objects.new("SoldierRig", arm_data)
scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for name, h, t, parent, deform in BONES:
    eb = arm_data.edit_bones.new(name)
    eb.head, eb.tail = Vector(h), Vector(t)
    eb.roll = 0.0
    eb.use_deform = deform
    if parent:
        eb.parent = arm_data.edit_bones[parent]
        eb.use_connect = False
bpy.ops.object.mode_set(mode='POSE')
DEFORM = [b[0] for b in BONES if b[4]]
for pb in rig.pose.bones:
    pb.rotation_mode = 'QUATERNION'

def add_ik(bone, target):
    c = rig.pose.bones[bone].constraints.new('IK')
    c.target, c.subtarget, c.chain_count = rig, target, 2
    c.use_tail = True
    return c

IK = {
    "leg_L": add_ik("shin_L", "ik_foot_L"), "leg_R": add_ik("shin_R", "ik_foot_R"),
    "arm_L": add_ik("forearm_L", "grip_L"), "arm_R": add_ik("forearm_R", "grip_R"),
}
FOOTROT = {}
for s in "LR":
    c = rig.pose.bones["foot_" + s].constraints.new('COPY_ROTATION')
    c.target, c.subtarget = rig, "ik_foot_" + s
    FOOTROT[s] = c
bpy.ops.object.mode_set(mode='OBJECT')

# --- geometry helpers ---------------------------------------------------------------------------
class Builder:
    def __init__(self):
        self.verts, self.faces, self.cols, self.groups = [], [], [], []

    def _ring(self, c, axis, side, rx, ry, n, phase):
        axis = axis.normalized()
        v = axis.cross(side)
        if v.length < 1e-4:
            v = axis.cross(Vector((0, 1, 0)))
        v.normalize()
        u = v.cross(axis).normalized()
        out = []
        for i in range(n):
            a = phase + 2 * math.pi * i / n
            out.append(c + u * (math.cos(a) * rx) + v * (math.sin(a) * ry))
        return out

    def loft(self, rings, bone, col, n=8, cap0=True, cap1=True, side=Vector((1, 0, 0)), phase=None):
        """rings: list of (centre, rx, ry). Rings sit perpendicular to the path."""
        phase = math.pi / n if phase is None else phase
        cs = [Vector(r[0]) for r in rings]
        base = len(self.verts)
        for i, r in enumerate(rings):
            a = (cs[min(i + 1, len(cs) - 1)] - cs[max(i - 1, 0)])
            for p in self._ring(cs[i], a, side, r[1], r[2], n, phase):
                self.verts.append(p)
                self.groups.append(bone)
        for i in range(len(rings) - 1):
            for k in range(n):
                a, b = base + i * n + k, base + i * n + (k + 1) % n
                self.faces.append(((a, b, b + n, a + n), col, True))
        if cap0:
            self.faces.append((tuple(base + k for k in reversed(range(n))), col, False))
        if cap1:
            o = base + (len(rings) - 1) * n
            self.faces.append((tuple(o + k for k in range(n)), col, False))

    def vloft(self, rings, bone, col, **kw):
        """Vertical shorthand: rings of (z, rx, ry[, y, x])."""
        rr = []
        for r in rings:
            y = r[3] if len(r) > 3 else 0.0
            x = r[4] if len(r) > 4 else 0.0
            rr.append(((x, y, r[0]), r[1], r[2]))
        self.loft(rr, bone, col, side=Vector((1, 0, 0)), **kw)

    def box(self, c, size, bone, col, rot=None):
        c = Vector(c)
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        m = Euler([math.radians(a) for a in rot]).to_matrix() if rot else Matrix.Identity(3)
        base = len(self.verts)
        for dx in (-hx, hx):
            for dy in (-hy, hy):
                for dz in (-hz, hz):
                    self.verts.append(c + m @ Vector((dx, dy, dz)))
                    self.groups.append(bone)
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.faces.append((tuple(base + i for i in f), col, False))

    def build(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in self.verts], [], [f[0] for f in self.faces])
        me.update()
        attr = me.color_attributes.new("Col", 'BYTE_COLOR', 'CORNER')
        for poly, (_, col, _s) in zip(me.polygons, self.faces):
            for li in poly.loop_indices:
                attr.data[li].color = (col[0], col[1], col[2], 1.0)
        # recompute normals outward
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me)
        bm.free()
        for p, f in zip(me.polygons, self.faces):
            p.use_smooth = f[2]
        ob = bpy.data.objects.new(name, me)
        scene.collection.objects.link(ob)
        for bname in DEFORM:
            ob.vertex_groups.new(name=bname)
        for i, g in enumerate(self.groups):
            ob.vertex_groups[g].add([i], 1.0, 'REPLACE')
        ob.parent = rig
        mod = ob.modifiers.new("Armature", 'ARMATURE')
        mod.object = rig
        ob.data.materials.append(MAT)
        return ob

MAT = bpy.data.materials.new("SoldierVC")
MAT.use_nodes = True
_nt = MAT.node_tree
_vc = _nt.nodes.new("ShaderNodeVertexColor")
_vc.layer_name = "Col"
_bsdf = _nt.nodes["Principled BSDF"]
_nt.links.new(_vc.outputs["Color"], _bsdf.inputs["Base Color"])
_bsdf.inputs["Roughness"].default_value = 0.9

def srgb(r, g, b):
    # vertex colours are stored as sRGB bytes; give them as sRGB
    return (r, g, b)

SKIN_F = srgb(0.78, 0.6, 0.47)
SKIN_E = srgb(0.62, 0.45, 0.33)
DARK = srgb(0.08, 0.07, 0.06)
EYE = srgb(0.12, 0.1, 0.09)

# --- body parts -----------------------------------------------------------------------------------
def head(b, skin, beard=None, face_wrap=None):
    b.vloft([(1.545, 0.05, 0.055, 0.0), (1.59, 0.075, 0.085, -0.01), (1.65, 0.088, 0.1, -0.012),
             (1.71, 0.088, 0.1, -0.005), (1.765, 0.07, 0.085, 0.0), (1.80, 0.035, 0.045, 0.005)],
            "head", skin, n=10)
    b.box((0, -0.105, 1.655), (0.03, 0.03, 0.05), "head", skin, rot=(-12, 0, 0))     # nose
    for x in (0.035, -0.035):
        b.box((x, -0.098, 1.685), (0.03, 0.012, 0.012), "head", EYE)                  # eyes / brow shadow
    for x in (0.089, -0.089):
        b.box((x, 0.0, 1.66), (0.02, 0.04, 0.05), "head", skin)                       # ears
    if beard:
        b.vloft([(1.55, 0.06, 0.035, -0.07), (1.6, 0.08, 0.04, -0.085), (1.635, 0.082, 0.03, -0.09)],
                "head", beard, n=8)
        b.box((0, -0.1, 1.632), (0.06, 0.012, 0.012), "head", beard)                  # moustache
    if face_wrap:
        b.vloft([(1.54, 0.075, 0.08, -0.005), (1.6, 0.095, 0.105, -0.01), (1.665, 0.095, 0.108, -0.012)],
                "head", face_wrap, n=10)
        b.vloft([(1.5, 0.09, 0.085, 0.0), (1.545, 0.08, 0.08, 0.0)], "neck", face_wrap, n=8)

def neck(b, col):
    b.vloft([(1.44, 0.055, 0.055, 0.01), (1.57, 0.05, 0.05, 0.0)], "neck", col, n=8)

def torso(b, shirt, waist=None):
    b.vloft([(0.84, 0.15, 0.1, 0.01), (0.93, 0.165, 0.11, 0.01), (1.06, 0.155, 0.1, 0.0)], "hips",
            waist or shirt, n=10)
    b.vloft([(1.04, 0.15, 0.098, 0.0), (1.16, 0.148, 0.098, 0.0), (1.27, 0.16, 0.105, 0.0)], "spine",
            shirt, n=10)
    b.vloft([(1.25, 0.165, 0.108, 0.0), (1.37, 0.185, 0.118, 0.0), (1.45, 0.175, 0.11, 0.01),
             (1.49, 0.11, 0.075, 0.01)], "chest", shirt, n=10)

def arms(b, sleeve, hand, cuff=None, rolled=False):
    for s, x in (("L", 1), ("R", -1)):
        sh = Vector((0.2 * x, 0.02, 1.44))
        el = Vector((0.25 * x, 0.05, 1.15))
        wr = Vector((0.27 * x, 0.0, 0.89))
        b.loft([(sh + Vector((0, 0, 0.03)), 0.062, 0.062), (sh, 0.065, 0.065), (el, 0.052, 0.05)],
               "upper_arm_" + s, sleeve, n=8)
        fcol = sleeve
        b.loft([(el + Vector((0, 0, 0.02)), 0.05, 0.05), (wr, 0.04, 0.035)], "forearm_" + s, fcol, n=8)
        if cuff:
            b.loft([(wr + Vector((0, 0, 0.04)), 0.044, 0.04), (wr + Vector((0, 0, 0.005)), 0.044, 0.04)],
                   "forearm_" + s, cuff, n=8)
        b.loft([(wr + Vector((0, 0, 0.01)), 0.035, 0.026), (wr + Vector((0.004 * x, -0.005, -0.05)), 0.04, 0.03),
                (wr + Vector((0.006 * x, -0.01, -0.095)), 0.03, 0.022)], "hand_" + s, hand, n=6)

def legs(b, trousers, boots, baggy=1.0, knee=None):
    for s, x in (("L", 1), ("R", -1)):
        hp = Vector((0.1 * x, 0.0, 0.97))
        kn = Vector((0.11 * x, -0.03, 0.52))
        an = Vector((0.11 * x, 0.01, 0.1))
        b.loft([(hp + Vector((0, 0, 0.03)), 0.09 * baggy, 0.095 * baggy), (hp + Vector((0, 0, -0.15)), 0.085 * baggy, 0.09 * baggy),
                (kn + Vector((0, 0, 0.02)), 0.062 * baggy, 0.065 * baggy)], "thigh_" + s, trousers, n=8)
        b.loft([(kn + Vector((0, 0, 0.03)), 0.062 * baggy, 0.065 * baggy), (kn + Vector((0, 0.01, -0.2)), 0.056 * baggy, 0.06 * baggy),
                (an + Vector((0, 0, 0.05)), 0.048 * baggy, 0.05 * baggy)], "shin_" + s, trousers, n=8)
        if knee:
            b.box(kn + Vector((0, -0.06, -0.02)), (0.09, 0.04, 0.1), "shin_" + s, knee)
        # boot / sandal: ankle collar + foot block
        b.vloft([(0.16, 0.05, 0.055, 0.01, 0.11 * x), (0.06, 0.05, 0.06, 0.0, 0.11 * x)], "foot_" + s, boots, n=8)
        b.box((0.11 * x, -0.04, 0.045), (0.1, 0.25, 0.09), "foot_" + s, boots)
        b.box((0.11 * x, -0.04, 0.008), (0.105, 0.26, 0.016), "foot_" + s, DARK)

# --- friendly gear ------------------------------------------------------------------------------
OCP_SHIRT = srgb(0.62, 0.57, 0.44)
OCP_PANTS = srgb(0.55, 0.5, 0.38)
COYOTE = srgb(0.5, 0.42, 0.29)
RANGER = srgb(0.4, 0.4, 0.3)
HELMET = srgb(0.47, 0.43, 0.32)
BOOT_TAN = srgb(0.58, 0.48, 0.34)
GLOVE = srgb(0.3, 0.27, 0.22)

def helmet(b, col):
    b.vloft([(1.665, 0.112, 0.124, 0.0), (1.71, 0.116, 0.128, 0.0), (1.77, 0.106, 0.118, 0.0),
             (1.815, 0.078, 0.09, 0.0), (1.84, 0.03, 0.035, 0.0)], "head", col, n=12, cap0=False)
    b.box((0, -0.122, 1.765), (0.06, 0.03, 0.04), "head", DARK)                        # NVG mount
    for x in (0.11, -0.11):
        b.box((x, 0.0, 1.74), (0.02, 0.1, 0.02), "head", DARK)                          # rails
    b.box((0, 0.11, 1.75), (0.05, 0.02, 0.03), "head", DARK)                            # counterweight

def boonie(b, col):
    b.vloft([(1.715, 0.1, 0.112, 0.0), (1.79, 0.095, 0.108, 0.0), (1.83, 0.07, 0.08, 0.0)], "head", col, n=12,
            cap0=False)
    b.vloft([(1.715, 0.17, 0.18, 0.0), (1.705, 0.17, 0.18, 0.0)], "head", col, n=12)  # brim

def plate_carrier(b, col, pouches=3, big_pouch=False):
    b.vloft([(1.15, 0.18, 0.135, 0.0), (1.25, 0.192, 0.14, 0.0), (1.36, 0.2, 0.145, 0.0),
             (1.44, 0.17, 0.13, 0.01)], "chest", col, n=10)
    for i in range(pouches):
        x = (i - (pouches - 1) / 2) * 0.085
        b.box((x, -0.155, 1.22), (0.075, 0.05, 0.12), "chest", col)
    if big_pouch:
        b.box((-0.1, -0.17, 1.12), (0.16, 0.09, 0.12), "spine", RANGER)                 # ammo pouch
    b.box((0.13, -0.11, 1.38), (0.05, 0.04, 0.12), "chest", DARK)                       # radio
    b.box((-0.08, -0.15, 1.36), (0.06, 0.02, 0.04), "chest", srgb(0.35, 0.33, 0.28))    # flag patch area
    b.vloft([(0.98, 0.17, 0.12, 0.01), (1.04, 0.17, 0.12, 0.01)], "hips", RANGER, n=10)  # belt
    b.box((0.16, 0.0, 0.95), (0.05, 0.08, 0.12), "hips", RANGER)                         # dump pouch
    b.box((-0.16, 0.02, 0.98), (0.05, 0.07, 0.1), "hips", RANGER)

def assault_pack(b, col, cross=False):
    b.box((0, 0.2, 1.3), (0.28, 0.13, 0.34), "chest", col)
    b.box((0, 0.27, 1.25), (0.2, 0.04, 0.16), "chest", col)
    if cross:
        red = srgb(0.8, 0.08, 0.06)
        white = srgb(0.9, 0.9, 0.86)
        b.box((0, 0.271, 1.32), (0.16, 0.02, 0.16), "chest", white)
        b.box((0, 0.283, 1.32), (0.12, 0.01, 0.035), "chest", red)
        b.box((0, 0.283, 1.32), (0.035, 0.01, 0.12), "chest", red)

def friendly(name, hat="helmet", pack=True, cross=False, gunner=False):
    b = Builder()
    head(b, SKIN_F)
    neck(b, SKIN_F)
    torso(b, OCP_SHIRT)
    arms(b, OCP_SHIRT, GLOVE)
    legs(b, OCP_PANTS, BOOT_TAN, knee=COYOTE)
    if hat == "helmet":
        helmet(b, HELMET)
    else:
        boonie(b, OCP_SHIRT)
    plate_carrier(b, COYOTE if hat == "helmet" else RANGER, pouches=4 if gunner else 3, big_pouch=gunner)
    if pack:
        assault_pack(b, COYOTE, cross)
    if cross:
        white = srgb(0.92, 0.92, 0.88)
        b.loft([((0.25, 0.03, 1.33), 0.068, 0.068), ((0.255, 0.035, 1.27), 0.066, 0.066)], "upper_arm_L", white,
               n=8)
    return b.build(name)

# --- enemy gear -----------------------------------------------------------------------------------
def tunic(b, cloth, trousers):
    # perahan: long shirt to the knee, worn over baggy shalwar
    b.vloft([(0.7, 0.2, 0.15, 0.0), (0.84, 0.185, 0.13, 0.01), (0.96, 0.175, 0.12, 0.01), (1.06, 0.16, 0.105, 0.0)],
            "hips", cloth, n=10)
    for s, x in (("L", 1), ("R", -1)):
        b.loft([((0.105 * x, -0.005, 0.86), 0.105, 0.115), ((0.11 * x, -0.02, 0.6), 0.1, 0.105)], "thigh_" + s, cloth,
               n=8, cap0=False)

def turban(b, col):
    b.vloft([(1.69, 0.108, 0.12, 0.005), (1.725, 0.125, 0.135, 0.005), (1.77, 0.125, 0.135, 0.01),
             (1.81, 0.105, 0.115, 0.01), (1.835, 0.06, 0.07, 0.01)], "head", col, n=12, cap0=False)
    b.loft([((0.07, 0.12, 1.72), 0.03, 0.02), ((0.09, 0.15, 1.55), 0.03, 0.02)], "head", col, n=6)   # tail

def pakol(b, col):
    b.vloft([(1.71, 0.106, 0.118, 0.0), (1.74, 0.122, 0.132, 0.0), (1.77, 0.12, 0.13, 0.0),
             (1.795, 0.112, 0.122, 0.0)], "head", col, n=12, cap0=False)

def wrap(b, col):
    b.vloft([(1.69, 0.1, 0.115, 0.0), (1.75, 0.11, 0.122, 0.0), (1.8, 0.095, 0.105, 0.0), (1.83, 0.05, 0.06, 0.0)],
            "head", col, n=12, cap0=False)
    b.loft([((0.0, 0.09, 1.66), 0.07, 0.03), ((0.0, 0.14, 1.42), 0.11, 0.03)], "chest", col, n=6)   # hangs on back

def chest_rig(b, col):
    b.box((0, -0.14, 1.2), (0.3, 0.06, 0.15), "chest", col)
    for i in range(3):
        b.box(((i - 1) * 0.09, -0.175, 1.21), (0.075, 0.03, 0.12), "chest", col)
    for x in (0.12, -0.12):
        b.loft([((x, -0.12, 1.27), 0.02, 0.015), ((x * 0.9, -0.08, 1.46), 0.02, 0.015), ((x * 0.9, 0.08, 1.46), 0.02, 0.015),
                ((x, 0.12, 1.2), 0.02, 0.015)], "chest", col, n=4, cap0=False, cap1=False)

def waistcoat(b, col):
    b.vloft([(1.02, 0.17, 0.115, 0.0), (1.2, 0.17, 0.112, 0.0), (1.36, 0.19, 0.125, 0.0), (1.45, 0.172, 0.115, 0.01)],
            "chest", col, n=10)

def rocket_bag(b, col):
    b.box((0, 0.18, 1.26), (0.3, 0.12, 0.3), "chest", col)
    green = srgb(0.3, 0.33, 0.22)
    for x in (0.07, -0.07):
        b.loft([((x, 0.19, 1.4), 0.04, 0.04), ((x, 0.19, 1.52), 0.045, 0.045), ((x, 0.19, 1.6), 0.02, 0.02)], "chest",
               green, n=8)

def enemy(name, cloth, trousers, head_kind, head_col, gear, gear_col, skin=SKIN_E, beard=DARK, feet=None):
    b = Builder()
    head(b, skin, beard=beard if head_kind != "shemagh" else None,
         face_wrap=head_col if head_kind == "shemagh" else None)
    neck(b, skin)
    torso(b, cloth)
    arms(b, cloth, skin)
    legs(b, trousers, feet or srgb(0.22, 0.18, 0.14), baggy=1.18)
    tunic(b, cloth, trousers)
    {"turban": turban, "pakol": pakol, "shemagh": wrap}[head_kind](b, head_col)
    for g in gear:
        {"rig": chest_rig, "vest": waistcoat, "rockets": rocket_bag}[g](b, gear_col if g != "vest" else srgb(0.2, 0.2, 0.22))
    return b.build(name)

MESHES = [
    friendly("F_Rifleman"),
    friendly("F_Medic", cross=True),
    friendly("F_Gunner", pack=False, gunner=True),
    friendly("F_Sniper", hat="boonie"),
    enemy("E_Turban", srgb(0.52, 0.5, 0.45), srgb(0.5, 0.48, 0.43), "turban", srgb(0.13, 0.12, 0.12), ["rig"],
          srgb(0.36, 0.33, 0.24)),
    enemy("E_Pakol", srgb(0.45, 0.37, 0.28), srgb(0.43, 0.35, 0.27), "pakol", srgb(0.55, 0.5, 0.42), ["vest"],
          srgb(0.2, 0.2, 0.22)),
    enemy("E_Shemagh", srgb(0.38, 0.4, 0.33), srgb(0.36, 0.37, 0.32), "shemagh", srgb(0.72, 0.62, 0.55), ["rig"],
          srgb(0.3, 0.3, 0.26), feet=srgb(0.15, 0.13, 0.11)),
    enemy("E_Rocket", srgb(0.6, 0.58, 0.54), srgb(0.55, 0.53, 0.49), "turban", srgb(0.85, 0.84, 0.8), ["rockets"],
          srgb(0.33, 0.28, 0.2)),
]

# --- posing -----------------------------------------------------------------------------------------
PB = rig.pose.bones
REST = {b.name: b.matrix_local.copy() for b in arm_data.bones}

def q_world(rx=0.0, ry=0.0, rz=0.0):
    """Rotation about the character's axes, degrees: rx + bends forward (a hanging limb swings back),
    rz + turns left, ry + leans left."""
    return Euler((math.radians(rx), math.radians(ry), math.radians(rz)), 'YXZ').to_quaternion()

def rot(bone, rx=0.0, ry=0.0, rz=0.0):
    r = REST[bone].to_quaternion()
    PB[bone].rotation_quaternion = r.inverted() @ q_world(rx, ry, rz) @ r

def place(bone, pos, rx=0.0, ry=0.0, rz=0.0):
    m = q_world(rx, ry, rz).to_matrix().to_4x4() @ REST[bone].to_3x3().to_4x4()
    m.translation = Vector(pos)
    PB[bone].matrix = m
    bpy.context.view_layer.update()

def hips(dz=0.0, dy=0.0, dx=0.0, rx=0.0, ry=0.0, rz=0.0):
    PB["hips"].location = REST["hips"].to_3x3().inverted() @ Vector((dx, dy, dz))
    rot("hips", rx, ry, rz)

def foot(s, pos, pitch=0.0, yaw=0.0):
    p = Vector(pos)
    place("ik_foot_" + s, p, pitch, 0.0, yaw)

def gun(pos, rx=0.0, ry=0.0, rz=0.0):
    place("weapon", pos, rx, ry, rz)

def reset():
    for pb in PB:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.scale = (1, 1, 1)
    for k, c in IK.items():
        c.influence = 1.0
    IK["arm_L"].subtarget, IK["arm_R"].subtarget = "grip_L", "grip_R"
    for c in FOOTROT.values():
        c.influence = 1.0
    # start every pose with the knees bent forward: the IK solver works from here, and from straight
    # legs it often folded the knee backwards (seated men had their thighs hanging straight down)
    for s in "LR":
        rot("thigh_" + s, -55)
        rot("shin_" + s, 80)
    bpy.context.view_layer.update()

def legs_fk():
    IK["leg_L"].influence = IK["leg_R"].influence = 0.0
    for c in FOOTROT.values():
        c.influence = 0.0
    for s in "LR":
        rot("thigh_" + s)
        rot("shin_" + s)

def arms_fk():
    IK["arm_L"].influence = IK["arm_R"].influence = 0.0

def hands_to(l, r):
    IK["arm_L"].subtarget, IK["arm_R"].subtarget = "tgt_L", "tgt_R"
    place("tgt_L", l)
    place("tgt_R", r)

def smooth(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)

TAU = 2 * math.pi
ANK_L, ANK_R = Vector((0.11, 0.01, 0.10)), Vector((-0.11, 0.01, 0.10))

# Gun spots in the chest's frame are hard to think in, so the poses give them in the rig's frame
# after the torso is posed: these helpers turn a chest-relative offset into rig space.
def chest_point(off):
    return PB["chest"].matrix @ (REST["chest"].inverted() @ Vector(off))

def gun_shouldered(dz=0.0):
    p = chest_point(GRIP + Vector((0, 0, dz)))
    cm = PB["chest"].matrix.to_euler('ZXY')
    gun(p, math.degrees(cm.x) * 0.3, 0, math.degrees(cm.z) * 0.0)

def gun_low_ready(dz=0.0, swing=0.0):
    p = chest_point(GRIP + Vector((0.06, 0.04, -0.17 + dz)))
    gun(p, 28.0 + swing, 0, 18.0)

def gun_port(phase=0.0):
    p = chest_point(GRIP + Vector((0.08, 0.12, -0.12)))
    gun(p, -40.0 + 4 * math.sin(phase), 8, 55.0)

def gun_on_back():
    p = chest_point(Vector((0.05, 0.2, 1.3)))
    gun(p, -60, 0, 0)

def gun_on_ground(at):
    gun(at, 0, 90, 70)

def walk_legs(ph, stride, lift, dz=0.0, base_l=ANK_L, base_r=ANK_R):
    for s, base, off in (("L", base_l, 0.0), ("R", base_r, math.pi)):
        a = ph + off
        y = -math.cos(a) * stride * 0.5             # forward is -Y
        up = max(0.0, math.sin(a)) * lift
        pitch = -math.sin(a) * 12.0
        foot(s, base + Vector((0, y, up)), pitch)

def run_legs(t):
    """A real running stride: the foot strikes under the body, drives off the toe, then folds up
    behind and comes through with the knee high."""
    for s, base, off in (("L", ANK_L, 0.0), ("R", ANK_R, 0.5)):
        u = (t + off) % 1.0
        if u < 0.36:
            k = u / 0.36
            y, z, pitch = mix(-0.34, 0.54, k), 0.10 * smooth((k - 0.6) / 0.4), -42 * smooth((k - 0.45) / 0.55)
        else:
            k = (u - 0.36) / 0.64
            y = mix(0.54, -0.34, smooth(k)) - 0.14 * math.sin(math.pi * smooth(k)) * smooth(k)
            z = keys(k, (0, 0.10), (0.30, 0.46), (0.62, 0.30), (0.85, 0.12), (1, 0.0))
            pitch = keys(k, (0, -42), (0.30, -78), (0.62, -20), (0.85, 12), (1, 0))
        foot(s, base + Vector((0, y, z)), pitch)

# Each clip: (frames, loop, function(t in 0..1)) — the function sets the whole pose for that moment.
def c_idle(t):
    ph = t * TAU
    hips(dz=-0.02 + 0.004 * math.sin(ph), rz=-6)
    rot("spine", 2 + math.sin(ph), 0, 3)
    rot("chest", 1 + 1.2 * math.sin(ph), 0, 2)
    rot("head", -3, 0, 2 + 3 * math.sin(ph * 0.5 + 1))
    bpy.context.view_layer.update()
    foot("L", ANK_L + Vector((0.03, -0.1, 0)), 0, 8)
    foot("R", ANK_R + Vector((-0.03, 0.08, 0)), 0, -12)
    gun_low_ready(0.005 * math.sin(ph))

def c_aim(t):
    ph = t * TAU
    hips(dz=-0.04, dy=0.0, rz=-14)
    rot("spine", 6, 0, 4)
    rot("chest", 4 + 0.6 * math.sin(ph), 0, -2)
    rot("neck", 8, 0, 6)
    rot("head", 8, -6, 6)
    bpy.context.view_layer.update()
    foot("L", ANK_L + Vector((0.04, -0.16, 0)), 0, 10)
    foot("R", ANK_R + Vector((-0.04, 0.14, 0)), 0, -30)
    p = chest_point(GRIP + Vector((0.0, 0.0, 0.003 * math.sin(ph))))
    gun(p, -2, 0, 14 + 0.4 * math.sin(ph))

def c_walk(t):
    ph = t * TAU
    hips(dz=-0.03 + 0.02 * math.cos(2 * ph), rz=4 * math.sin(ph), ry=2 * math.sin(ph))
    rot("spine", 4, 0, -3 * math.sin(ph))
    rot("chest", 2, 0, -2 * math.sin(ph))
    rot("head", -2, 0, 0)
    bpy.context.view_layer.update()
    walk_legs(ph, 0.8, 0.12)
    gun_low_ready(0.01 * math.cos(2 * ph))

def c_run(t):
    ph = t * TAU
    hips(dz=-0.07 - 0.035 * math.cos(2 * ph - 1.1), dy=0.0, rx=10, rz=7 * math.cos(ph - 0.5))
    rot("spine", 8, 0, -4 * math.sin(ph))
    rot("chest", 4, 0, -4 * math.sin(ph))
    rot("head", -10, 0, 0)
    bpy.context.view_layer.update()
    run_legs(t)
    gun_port(ph * 2)

def c_crouch(t):
    ph = t * TAU
    hips(dz=-0.42, dy=0.05, rz=-18)
    rot("spine", 14, 0, 4)
    rot("chest", 6 + 0.6 * math.sin(ph), 0, 0)
    rot("neck", 8, 0, 6)
    rot("head", 4, -6, 6)
    bpy.context.view_layer.update()
    foot("L", Vector((0.12, -0.32, 0.10)), 0, 12)                           # left foot planted ahead
    foot("R", Vector((-0.13, 0.42, 0.09)), -60, -20)                        # right knee down, on its toes
    p = chest_point(GRIP)
    gun(p, -4, 0, 18)

def c_crouch_walk(t):
    ph = t * TAU
    hips(dz=-0.28 + 0.015 * math.cos(2 * ph), dy=0.04, rx=12, rz=4 * math.sin(ph))
    rot("spine", 14, 0, 0)
    rot("chest", 4, 0, 0)
    rot("neck", 4)
    rot("head", -8)
    bpy.context.view_layer.update()
    walk_legs(ph, 0.55, 0.12, base_l=ANK_L + Vector((0.04, 0, 0)), base_r=ANK_R + Vector((-0.04, 0, 0)))
    gun(chest_point(GRIP + Vector((0, 0, -0.03))), 6, 0, 8)

def mix(a, b, k):
    return a + (b - a) * k

def keys(t, *kf):
    """Smooth keyframed number: (time, value) pairs."""
    for (t0, a), (t1, b) in zip(kf, kf[1:]):
        if t <= t1:
            return mix(a, b, smooth((t - t0) / max(t1 - t0, 1e-6)))
    return kf[-1][1]

SIT_L, SIT_R = Vector((0.16, -0.29, 0.10)), Vector((-0.16, -0.25, 0.10))   # boots drawn in under the knees: cabins are narrow
SIT_GUN = Vector((-0.02, -0.34, 0.84))                      # pistol grip with the muzzle down between the boots

def c_sit(t):
    """Riding: back against the seat, rifle muzzle down between the knees, swaying with the
    aircraft and glancing towards the door."""
    ph = t * TAU
    sway = math.sin(ph)
    hips(dz=-0.47, dy=0.08, ry=1.2 * sway)
    rot("spine", 1 + 0.8 * math.sin(2 * ph), 2.0 * sway, 0)
    rot("chest", 5 + 0.8 * math.sin(2 * ph + 0.6), 1.5 * math.sin(ph + 0.4), 2 * sway)
    look = keys(t, (0, 4), (0.18, 4), (0.27, 34), (0.45, 32), (0.55, -8), (0.75, -14), (0.88, 4), (1, 4))
    rot("neck", 4, 0, look * 0.35)
    rot("head", keys(t, (0, 10), (0.25, 0), (0.5, 2), (0.6, 12), (1, 10)), -2 * sway, look * 0.65)
    bpy.context.view_layer.update()
    foot("L", SIT_L, 0, 8)
    foot("R", SIT_R, 0, -8)
    gun(SIT_GUN + Vector((0.012 * sway, 0, 0.004 * math.sin(2 * ph))), 86, 0, 0)

def c_sit_lean(t):
    """The other way to ride: bent forward, forearms on the thighs, rifle across the lap."""
    ph = t * TAU
    sway = math.sin(ph)
    hips(dz=-0.47, dy=0.05, ry=1.0 * sway)
    rot("spine", 18 + 1.0 * math.sin(2 * ph), 2.0 * sway, 0)
    rot("chest", 12 + 0.8 * math.sin(2 * ph + 0.6), 1.2 * sway, -3)
    look = keys(t, (0, -6), (0.3, -6), (0.42, -34), (0.62, -30), (0.72, 10), (0.9, 8), (1, -6))
    rot("neck", -6, 0, look * 0.35)
    rot("head", keys(t, (0, -2), (0.3, 4), (0.42, -14), (0.62, -14), (0.75, -4), (1, -2)), 0, look * 0.65)
    bpy.context.view_layer.update()
    foot("L", SIT_L + Vector((0.03, 0.05, 0)), 0, 14)
    foot("R", SIT_R + Vector((-0.03, -0.05, 0)), 0, -10)
    gun(Vector((-0.14, -0.34, 0.70 + 0.004 * math.sin(2 * ph))), 6, 0, 68)

def sit_to_stand(k):
    """k 1 seated, 0 stooped under the cabin roof with the boots still where they were."""
    lean = math.sin(math.pi * min(1.0, k * 1.05)) * 26
    hips(dz=mix(-0.24, -0.47, k ** 0.8), dy=mix(-0.24, 0.08, k), rx=mix(12, 0, k) + lean * 0.45)
    rot("spine", mix(14, 1, k) + lean * 0.35, 0, 0)
    rot("chest", mix(4, 5, k), 0, 0)
    rot("neck", mix(2, 4, k))
    rot("head", mix(-12, 10, k) - lean * 0.5)
    bpy.context.view_layer.update()
    foot("L", SIT_L.lerp(Vector((0.14, -0.40, 0.10)), 1 - k), 0, 8)
    foot("R", SIT_R.lerp(Vector((-0.14, -0.12, 0.10)), 1 - k) + Vector((0, 0, 0.10 * math.sin(math.pi * k))), 0, -8)
    ready = chest_point(GRIP + Vector((0.06, 0.04, -0.17)))
    gun(ready.lerp(SIT_GUN, k), mix(34, 86, k), 0, mix(14, 0, k))

def c_stand_up(t):
    sit_to_stand(1 - smooth(t))

def c_sit_down(t):
    sit_to_stand(smooth(t))

def c_jump_out(t):
    """Off the sill: a push from the back leg, tucked in the air, legs reaching for the ground."""
    hips(dz=keys(t, (0, -0.26), (0.22, -0.02), (0.6, -0.04), (1, -0.08)), dy=keys(t, (0, -0.05), (0.3, 0.0), (1, 0.06)),
         rx=keys(t, (0, 22), (0.3, 6), (0.65, 2), (1, 10)), rz=keys(t, (0, 0), (0.4, -8), (1, 0)))
    rot("spine", keys(t, (0, 16), (0.3, 4), (0.7, 10), (1, 16)))
    rot("chest", keys(t, (0, 6), (0.3, 0), (1, 6)))
    rot("head", keys(t, (0, -12), (0.4, 8), (1, 12)))
    bpy.context.view_layer.update()
    lift = keys(t, (0, 0.0), (0.45, 0.20), (0.8, 0.10), (1, 0.0))
    foot("L", Vector((0.12, keys(t, (0, -0.26), (0.4, -0.40), (1, -0.20)), 0.10 + lift * 1.3)), keys(t, (0, 0), (0.4, 8), (1, -8)))
    foot("R", Vector((-0.12, keys(t, (0, 0.12), (0.3, 0.34), (0.75, 0.02), (1, 0.04)), 0.10 + lift)), keys(t, (0, -14), (0.3, -44), (0.75, -12), (1, -8)))
    p = chest_point(GRIP + Vector((0.07, 0.09, -0.12)))
    gun(p, keys(t, (0, 10), (0.4, -34), (1, -22)), 6, 48)

def c_land(t):
    """Both boots down, knees taking it, then driving off the back foot into the run."""
    dip = keys(t, (0, -0.08), (0.36, -0.40), (0.62, -0.30), (1, -0.10))
    hips(dz=dip, dy=keys(t, (0, 0.06), (0.36, 0.08), (1, -0.10)), rx=keys(t, (0, 10), (0.36, 26), (1, 14)))
    rot("spine", keys(t, (0, 14), (0.36, 24), (1, 10)))
    rot("chest", 6)
    rot("neck", keys(t, (0, 0), (0.36, -8), (1, 0)))
    rot("head", keys(t, (0, 12), (0.36, -14), (1, -10)))
    bpy.context.view_layer.update()
    foot("L", Vector((0.13, keys(t, (0, -0.20), (0.55, -0.20), (1, -0.50)), 0.10 + keys(t, (0, 0), (0.55, 0), (0.8, 0.16), (1, 0.05)))), keys(t, (0, -8), (0.2, 0), (0.6, 0), (1, 10)), 6)
    foot("R", Vector((-0.13, keys(t, (0, 0.04), (0.6, 0.06), (1, 0.12)), keys(t, (0, 0.10), (0.5, 0.10), (1, 0.15)))), keys(t, (0, -8), (0.2, 0), (0.5, 0), (1, -38)), -8)
    gun(chest_point(GRIP + Vector((0.07, 0.08, -0.13))), keys(t, (0, -22), (0.4, 4), (1, -34)), 6, 48)

def c_jump_in(t):
    """Up into the cabin on the run: left hand to the door frame, one knee driven up onto the floor,
    the other leg following, ending in a stoop inside. The root travels from the ground to the sill."""
    hips(dz=keys(t, (0, -0.20), (0.25, 0.0), (0.7, -0.24), (1, -0.32)), dy=keys(t, (0, -0.05), (0.5, 0.02), (1, 0.0)),
         rx=keys(t, (0, 22), (0.3, 8), (0.75, 24), (1, 18)), rz=keys(t, (0, 0), (0.35, 10), (1, 0)))
    rot("spine", keys(t, (0, 12), (0.3, 4), (0.75, 20), (1, 16)))
    rot("chest", 5)
    rot("head", keys(t, (0, -14), (0.7, -20), (1, -12)))
    bpy.context.view_layer.update()
    foot("R", Vector((-0.12, keys(t, (0, 0.10), (0.35, -0.42), (0.7, -0.26), (1, -0.22)), 0.10 + keys(t, (0, 0.05), (0.35, 0.36), (0.7, 0.02), (1, 0.0)))),
         keys(t, (0, -20), (0.35, 6), (0.7, 0), (1, 0)))
    foot("L", Vector((0.12, keys(t, (0, -0.10), (0.35, 0.34), (0.75, 0.30), (1, 0.12)), 0.10 + keys(t, (0, 0.0), (0.4, 0.02), (0.7, 0.16), (1, 0.0)))),
         keys(t, (0, 0), (0.35, -42), (0.7, -36), (1, -6)))
    gun(chest_point(GRIP + Vector((0.02, 0.10, -0.20))), keys(t, (0, 10), (1, 40)), 0, 24)
    # the left hand goes from the handguard to the frame and back
    reach = keys(t, (0, 0), (0.22, 1), (0.68, 1), (1, 0))
    if reach > 0.02:
        IK["arm_L"].subtarget = "tgt_L"
        hold = PB["grip_L"].matrix.translation.copy() if "grip_L" in PB else chest_point(Vector((0.1, -0.4, 1.2)))
        frame = Vector((0.40, keys(t, (0, -0.42), (0.7, -0.10), (1, -0.05)), 1.42))
        place("tgt_L", hold.lerp(frame, reach))

def lying(t, wobble=0.0):
    hips(dz=-0.82, dy=0.55, rx=-88)
    rot("spine", -2, 0, 0)
    rot("chest", -2, 0, 0)
    rot("head", 10 + wobble * 4, 0, 30 + wobble * 6)

def c_death(t):
    s = smooth(t / 0.75)
    k = smooth(min(1.0, t / 0.45))
    # knees buckle first, then he goes over backwards
    hips(dz=-0.82 * s - 0.08 * k * (1 - s), dy=0.55 * s, rx=-88 * s, rz=10 * s)
    rot("spine", 10 * k * (1 - s) - 2 * s, 0, 0)
    rot("chest", -6 * s, 0, 0)
    rot("head", 20 * k * (1 - s) + 10 * s, 0, 30 * s)
    legs_fk()
    rot("thigh_L", -25 * k * (1 - s) - 15 * s, 0, 8 * s)
    rot("shin_L", 40 * k * (1 - s) + 20 * s)
    rot("thigh_R", -10 * k * (1 - s) + 2 * s, 0, -6 * s)
    rot("shin_R", 20 * k * (1 - s) + 5 * s)
    arms_fk()
    rot("upper_arm_L", -30 * k * (1 - s) + 10 * s, 50 * s, 0)
    rot("forearm_L", -20 * (1 - s) - 30 * s)
    rot("upper_arm_R", -20 * k * (1 - s) + 10 * s, -70 * s, 0)
    rot("forearm_R", -30 * (1 - s) - 10 * s)
    bpy.context.view_layer.update()
    held = chest_point(GRIP + Vector((0.06, 0.04, -0.17)))
    ground = Vector((-0.5, -0.25, 0.04))
    if t < 0.3:
        gun(held, 28, 0, 18)
    else:
        u = smooth((t - 0.3) / 0.45)
        gun(held.lerp(ground, u), 28 * (1 - u), 90 * u, 18 + 52 * u)

def c_wounded(t):
    ph = t * TAU
    w = math.sin(ph)
    lying(t, w)
    legs_fk()
    rot("thigh_L", -45 + 6 * w, 0, 6)
    rot("shin_L", 75 - 8 * w)
    rot("thigh_R", 2, 0, -8)
    rot("shin_R", 5)
    arms_fk()
    # one hand pressed on the wound, the other reaching about
    rot("upper_arm_L", -40, 20, -10)
    rot("forearm_L", -90)
    rot("upper_arm_R", -20 + 10 * w, -50, 0)
    rot("forearm_R", -30 - 10 * w)
    bpy.context.view_layer.update()
    gun_on_ground(Vector((-0.55, 0.2, 0.04)))

def c_carried(t):
    ph = t * TAU
    # draped over a shoulder: belly at the hips' spot, head and arms hanging down one side,
    # legs down the other. soldier.gd puts the hips on the carrier's shoulder.
    hips(rx=90 + 2 * math.sin(ph))
    rot("spine", 35, 0, 0)
    rot("chest", 30, 0, 0)
    rot("neck", 10)
    rot("head", 20)
    legs_fk()
    rot("thigh_L", -95, 0, 0)
    rot("shin_L", 25)
    rot("thigh_R", -85, 0, 0)
    rot("shin_R", 30)
    arms_fk()
    rot("upper_arm_L", -150 + 6 * math.sin(ph), 0, 0)
    rot("upper_arm_R", -145 + 6 * math.sin(ph + 1), 0, 0)
    rot("forearm_L", -10)
    rot("forearm_R", -10)
    bpy.context.view_layer.update()
    gun_on_back()

def c_treat(t):
    ph = t * TAU
    hips(dz=-0.45, dy=0.08, rx=10)
    rot("spine", 25, 0, 0)
    rot("chest", 12, 0, 0)
    rot("head", 20)
    bpy.context.view_layer.update()
    foot("L", Vector((0.15, -0.25, 0.10)), 0, 0)
    foot("R", Vector((-0.12, 0.42, 0.09)), -60, 0)
    hands_to(Vector((0.08 + 0.03 * math.sin(ph * 2), -0.6, 0.32 + 0.04 * math.sin(ph * 2))),
             Vector((-0.1, -0.58 + 0.03 * math.sin(ph * 2 + 1), 0.3 + 0.05 * math.cos(ph * 2))))
    gun_on_back()

ROPE_Y = -0.20                                      # the rope hangs this far in front of him (soldier.gd puts it there)

def c_rope(t):
    """Fast-roping: gloves stacked on the rope at face height, elbows in, the rope squeezed between
    the boots, looking down past the shoulder for the ground."""
    ph = t * TAU
    w = math.sin(ph)
    hips(dz=-0.04 + 0.012 * math.sin(2 * ph), dy=0.10, rx=-6 + 1.5 * w, rz=3 * w)
    rot("spine", 8, 0, 3 * w)
    rot("chest", 8, 0, 2)
    rot("neck", 14, 0, 10)
    rot("head", 20 + 3 * w, 0, 18)
    bpy.context.view_layer.update()
    foot("L", Vector((0.045, ROPE_Y - 0.02, 0.30 + 0.012 * w)), 26, 16)
    foot("R", Vector((-0.050, ROPE_Y + 0.05, 0.23 + 0.012 * w)), 18, -20)
    hands_to(Vector((0.025, ROPE_Y + 0.02, 1.64 + 0.02 * w)), Vector((-0.025, ROPE_Y + 0.02, 1.44 - 0.02 * w)))
    gun_on_back()

def c_rope_grab(t):
    """From a stoop on the sill: both hands out to the rope, then swinging onto it."""
    k = smooth(t)
    a = keys(t, (0, 0), (0.45, 1), (1, 1))
    hips(dz=mix(-0.26, -0.04, k), dy=mix(-0.04, 0.10, k), rx=mix(18, -6, k))
    rot("spine", mix(14, 8, k))
    rot("chest", mix(4, 8, k), 0, 2 * k)
    rot("neck", mix(0, 14, k), 0, 10 * k)
    rot("head", mix(-14, 20, k), 0, 18 * k)
    bpy.context.view_layer.update()
    up = 0.16 * math.sin(math.pi * t)
    foot("L", Vector((0.12, -0.22, 0.10)).lerp(Vector((0.045, ROPE_Y - 0.02, 0.30)), k) + Vector((0, 0, up)), 26 * k, 16 * k)
    foot("R", Vector((-0.12, 0.12, 0.10)).lerp(Vector((-0.050, ROPE_Y + 0.05, 0.23)), k) + Vector((0, 0, up * 0.5)), mix(-20, 18, k), -20 * k)
    lo_l, lo_r = Vector((0.16, -0.34, 1.05)), Vector((-0.16, -0.34, 1.0))
    hands_to(lo_l.lerp(Vector((0.025, ROPE_Y + 0.02 - 0.18 * (1 - k), 1.64)), a), lo_r.lerp(Vector((-0.025, ROPE_Y + 0.02 - 0.18 * (1 - k), 1.44)), a))
    gun_on_back()

CLIPS = [
    ("Idle", 60, True, c_idle), ("Aim", 40, True, c_aim), ("Walk", 30, True, c_walk), ("Run", 20, True, c_run),
    ("Crouch", 40, True, c_crouch), ("CrouchWalk", 30, True, c_crouch_walk), ("Sit", 210, True, c_sit),
    ("Death", 30, False, c_death), ("Wounded", 60, True, c_wounded), ("Carried", 40, True, c_carried),
    ("Treat", 40, True, c_treat), ("Rope", 30, True, c_rope),
    ("SitLean", 240, True, c_sit_lean), ("StandUp", 16, False, c_stand_up), ("SitDown", 17, False, c_sit_down),
    ("JumpOut", 16, False, c_jump_out), ("Land", 11, False, c_land), ("JumpIn", 14, False, c_jump_in),
    ("RopeGrab", 14, False, c_rope_grab),
]

# record the constrained pose of every deform bone, frame by frame
recorded = {}
for name, frames, loop, fn in CLIPS:
    rows = []
    for f in range(frames + 1):
        reset()
        fn(f / frames if loop else min(1.0, f / (frames - 1)))
        bpy.context.view_layer.update()
        rows.append({b: PB[b].matrix.copy() for b in DEFORM})
    recorded[name] = rows

# --- bake to plain keys on the deform bones, drop the controls -------------------------------------
for pb in PB:
    for c in list(pb.constraints):
        pb.constraints.remove(c)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for name, *_ in [b for b in BONES if not b[4]]:
    arm_data.edit_bones.remove(arm_data.edit_bones[name])
bpy.ops.object.mode_set(mode='OBJECT')
PB = rig.pose.bones
for pb in PB:
    pb.rotation_mode = 'QUATERNION'

parent_of = {b[0]: b[3] for b in BONES}
rig.animation_data_create()
for name, frames, loop, fn in CLIPS:
    act = bpy.data.actions.new(name)
    rig.animation_data.action = act
    prevq = {}
    for f, row in enumerate(recorded[name]):
        for b in DEFORM:
            P = row[b]
            par = parent_of[b]
            if par:
                rel = REST[par].inverted() @ REST[b]
                basis = rel.inverted() @ row[par].inverted() @ P
            else:
                basis = REST[b].inverted() @ P
            loc, q, sc = basis.decompose()
            if b in prevq and prevq[b].dot(q) < 0:
                q = -q
            prevq[b] = q
            pb = PB[b]
            pb.location, pb.rotation_quaternion, pb.scale = loc, q, (1, 1, 1)
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    rig.animation_data.action = None
    tr = rig.animation_data.nla_tracks.new()
    tr.name = name
    tr.strips.new(name, 0, act)
    tr.mute = False

for pb in PB:
    pb.location, pb.rotation_quaternion, pb.scale = (0, 0, 0), (1, 0, 0, 0), (1, 1, 1)

tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in MESHES}
print("triangles:", tris)

for o in bpy.context.view_layer.objects:
    o.select_set(True)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=os.path.abspath(OUT), export_format='GLB', use_selection=False, export_apply=False,
    export_animations=True, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
    export_optimize_animation_size=False, export_def_bones=True, export_vertex_color='ACTIVE',
    export_yup=True, export_skins=True, export_morph=False, export_extras=False)
print("wrote", os.path.abspath(OUT), os.path.getsize(OUT), "bytes")

# Optional: also keep a .blend for looking at / steering the models (SOLDIERS_BLEND=path.blend).
if os.environ.get("SOLDIERS_BLEND"):
    # line the eight variants up side by side, each on its own copy of the rig, playing Idle
    for i, ob in enumerate(MESHES):
        r = rig if i == 0 else rig.copy()
        if i:
            r.data = rig.data
            scene.collection.objects.link(r)
            r.animation_data_create()
            for t in rig.animation_data.nla_tracks:
                nt = r.animation_data.nla_tracks.new()
                nt.name = t.name
                nt.strips.new(t.name, 0, t.strips[0].action)
                nt.mute = t.name != "Idle"
            ob.parent = r
            ob.modifiers["Armature"].object = r
        else:
            for t in rig.animation_data.nla_tracks:
                t.mute = t.name != "Idle"
        r.name = "Rig_" + ob.name
        r.location.x = (i - 3.5) * 1.0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.environ["SOLDIERS_BLEND"]))
    print("saved", os.environ["SOLDIERS_BLEND"])

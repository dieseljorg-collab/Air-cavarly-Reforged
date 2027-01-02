# Builds models/soldiers.glb: low-poly infantry for the phone game, made entirely by script.
#
#   pip install bpy==5.3.1        (or run inside Blender: blender -b -P tools/soldiers/build_soldiers.py)
#   python tools/soldiers/build_soldiers.py [out.glb]
#   SOLDIERS_AIR=1 python tools/soldiers/build_soldiers.py models/airman.glb     (the jets' crew, tools/ejection/clips.py)
#   SOLDIERS_CREW=1 python tools/soldiers/build_soldiers.py models/aircrew.glb   (helicopter crews: no clips, scripts/crew/crew_man.gd poses them)
#
# One armature (19 bones) and eleven skinned men that share it, plus baked animation clips. The men themselves are
# made in human.py (the body), garments.py (cloth simulation), kit.py (helmets, webbing, packs) and baked by bake.py;
# see README.md. Their textures are textures/soldiers/*.png.
#
# Variants: F_Rifleman F_Rifleman2 F_Medic F_Gunner F_Sniper (US Army, Germany 1988)
#           E_Rifleman E_Rifleman2 E_Medic E_Gunner E_Sniper E_Rocket (Soviet motor rifles)
# Clips (30 fps): Idle Aim Walk Run Crouch CrouchWalk Sit Death Wounded Carried Treat Rope, and the paratroopers' Jump...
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
# How the closed hands hold the gun, in its own frame: the way from wrist to knuckles, and the way the palm looks. The
# wrists' places follow from it: the middle of the fist lies HAND_A along and HAND_P palmwards of the wrist.
HAND_A, HAND_P = 0.088, 0.034
HOLD = {"R": (Vector((0.22, -0.88, -0.42)).normalized(), Vector((1, 0.20, 0.1))),       # round the pistol grip
        "L": (Vector((-0.62, -0.55, 0.45)).normalized(), Vector((-0.45, 0.0, 1.0)))}    # the handguard from below
HOLD = {s: (a, (p - a * p.dot(a)).normalized()) for s, (a, p) in HOLD.items()}
FIST = {"R": Vector((0.0, 0.018, -0.048)), "L": Vector((0.0, -0.265, 0.032))}
WRIST_R = FIST["R"] - HOLD["R"][0] * HAND_A - HOLD["R"][1] * HAND_P
WRIST_L = FIST["L"] - HOLD["L"][0] * HAND_A - HOLD["L"][1] * HAND_P
# the hands in the rest pose: wrist to knuckles, palm
HAND_REST = {"L": (Vector((0.055, -0.110, -0.992)), Vector((-0.998, -0.012, -0.054))), "R": (Vector((-0.055, -0.110, -0.992)), Vector((0.998, -0.012, -0.054)))}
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
    ("grip_R", tuple(GRIP + Vector(WRIST_R)), tuple(GRIP + Vector(WRIST_R) + Vector((0, 0.1, 0))), "weapon", False),
    ("grip_L", tuple(GRIP + Vector(WRIST_L)), tuple(GRIP + Vector(WRIST_L) + Vector((0, 0.1, 0))), "weapon", False),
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

# --- the men (made and baked by bake.py, lying in tools/soldiers/parts) ------------------------------------------------
PARTS = os.environ.get("SOLDIERS_PARTS", os.path.join(os.path.dirname(os.path.abspath(__file__)), "parts"))
MESHES = []
SIDES = (("US", ("F_Rifleman", "F_Rifleman2", "F_Medic", "F_Gunner", "F_Sniper")),
         ("SU", ("E_Rifleman", "E_Rifleman2", "E_Medic", "E_Gunner", "E_Sniper", "E_Rocket")),
         ("JUMP", ("Jump_Full", "Jump_Open")))         # a paratrooper's harness and packs, worn over his uniform
AIR = bool(os.environ.get("SOLDIERS_AIR"))             # the jets' airman instead: models/airman.glb
CREW = bool(os.environ.get("SOLDIERS_CREW"))           # the helicopters' crews: models/aircrew.glb
if AIR:
    SIDES = (("AIR", ("Airman", "AirVisor")), ("AIRE", ("AirmanEast",)), ("HW", ("W_Foot",)), ("HE", ("E_Foot",)))      # the last two: helicopter crews out of their aircraft
if CREW:
    SIDES = (("HW", ("W_Pilot", "W_Copilot", "W_Gunner", "W_Apache", "W_Transport", "W_Transport2")),
             ("HE", ("E_Pilot", "E_Copilot", "E_Gunner", "E_Transport", "E_Transport2")))
for side, looks in SIDES:
    with bpy.data.libraries.load(os.path.join(PARTS, side + ".blend")) as (_, to):
        to.objects = list(looks)
    for ob in to.objects:
        scene.collection.objects.link(ob)
        ob.hide_render = False
        ob.parent = rig
        ob.modifiers.new("Armature", 'ARMATURE').object = rig
        for m in ob.data.materials:                    # the game lays its own material over them (SoldierLook)
            m.node_tree.nodes.clear()
        MESHES.append(ob)
# for far away: a fifth of the triangles, on the same sheet (Godot's own light versions stop at half, at the seams)
for ob in [m for m in MESHES if not m.name.startswith("Jump") and m.name != "AirVisor"]:
    far = ob.copy()
    far.data = ob.data.copy()
    far.name = far.data.name = ob.name + "_Far"
    scene.collection.objects.link(far)
    far.modifiers.remove(far.modifiers["Armature"])
    bpy.ops.object.select_all(action='DESELECT')
    far.select_set(True)
    bpy.context.view_layer.objects.active = far
    weld = far.modifiers.new("weld", 'WELD')
    weld.merge_threshold = 0.0005
    bpy.ops.object.modifier_apply(modifier="weld")
    light = far.modifiers.new("light", 'DECIMATE')
    light.ratio = (1500 if CREW else 1100) / sum(len(p.vertices) - 2 for p in far.data.polygons)
    bpy.ops.object.modifier_apply(modifier="light")
    far.data.validate()
    far.modifiers.new("Armature", 'ARMATURE').object = rig
    MESHES.append(far)
# what a man sees of himself: his arms and legs (a pilot), his forearms and hands (a door gunner)
OWN = {"_Limbs": ("upper_arm", "forearm", "hand", "thigh", "shin", "foot"), "_Hands": ("forearm", "hand")}
for ob in [m for m in MESHES if CREW and not m.name.endswith("_Far")]:
    for tail, bones in OWN.items():
        if (tail == "_Hands") != ob.name.endswith("_Gunner"):
            continue
        own = ob.copy()
        own.data = ob.data.copy()
        own.name = own.data.name = ob.name + tail
        scene.collection.objects.link(own)
        names = {g.index: g.name for g in own.vertex_groups}
        bm = bmesh.new()
        bm.from_mesh(own.data)
        lay = bm.verts.layers.deform.active
        out = [v for v in bm.verts if not v[lay] or not names[max(v[lay].items(), key=lambda kv: kv[1])[0]].startswith(bones)]
        bmesh.ops.delete(bm, geom=out, context='VERTS')
        bm.to_mesh(own.data)
        bm.free()
        MESHES.append(own)
bpy.context.view_layer.objects.active = rig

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
    GRASP.clear()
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

def _frame(along, palm):
    a = along.normalized()
    p = (palm - a * palm.dot(a)).normalized()
    return Matrix((a, p, a.cross(p))).transposed()

HAND_TURN = {k: _frame(*HOLD[k]) @ _frame(*HAND_REST[k]).transposed() for k in "LR"}
# round an upright rope: knuckles forward, palms to each other
HAND_ROPE = {k: _frame(Vector((0.25 * x, -1, 0.15)), Vector((-x, 0, 0))) @ _frame(*HAND_REST[k]).transposed() for k, x in (("L", 1), ("R", -1))}
ROPE_HANDS = {"Rope", "RopeGrab"}

GRASP = {}                          # a clip's own hands: {"L": (wrist to knuckles, palm)} in the rig's frame

def grasp(k, along, palm):
    GRASP[k] = _frame(Vector(along), Vector(palm)) @ _frame(*HAND_REST[k]).transposed()

def close_hands(clip, row):
    """Turns the hands to hold what they are at: the gun, or the rope."""
    for k in "LR":
        on_gun = IK["arm_" + k].influence > 0.5 and IK["arm_" + k].subtarget == "grip_" + k
        if on_gun:
            turn = row["weapon"].to_3x3() @ REST["weapon"].to_3x3().inverted() @ HAND_TURN[k]
        elif k in GRASP:
            turn = GRASP[k]
        elif clip in ROPE_HANDS and IK["arm_" + k].influence > 0.5:
            turn = HAND_ROPE[k]
        else:
            continue
        b = "hand_" + k
        at = row["forearm_" + k] @ (REST["forearm_" + k].inverted() @ REST[b].translation)
        row[b] = Matrix.Translation(at) @ (turn @ REST[b].to_3x3()).to_4x4()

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
SIT_GUN = Vector((-0.02, -0.31, 0.90))                      # pistol grip with the muzzle down between the boots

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
    hands_to(Vector((0.012, ROPE_Y + 0.085, 1.64 + 0.02 * w)), Vector((-0.012, ROPE_Y + 0.085, 1.44 - 0.02 * w)))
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

# --- paratroopers ------------------------------------------------------------------------------------------------
# The reserve lies on his belly (jump.py), the main pack on his back, so he sits well forward and his hands rest on the
# ends of the reserve whenever nothing else is asked of them.

def spine_point(off):
    return PB["spine"].matrix @ (REST["spine"].inverted() @ Vector(off))

def chest_way(v):
    return (PB["chest"].matrix.to_3x3() @ REST["chest"].to_3x3().inverted()) @ Vector(v)

RES_L, RES_R = Vector((0.245, -0.135, 1.165)), Vector((-0.245, -0.135, 1.165))          # wrists, hands on the ends of the reserve

def on_reserve(k):
    x = 1 if k == "L" else -1
    grasp(k, chest_way((-0.22 * x, -0.93, -0.18)), chest_way((-x, 0.12, 0.1)))
    return spine_point(RES_L if x > 0 else RES_R)

LINE_HAND = Vector((-0.345, -0.15, 1.56))                          # right wrist, holding the static line up at his shoulder

def on_line(k=1.0):
    """The right hand between the reserve and the static line."""
    a = spine_point(RES_R)
    b = chest_point(LINE_HAND)
    grasp("R", chest_way((0.22, -0.93, -0.18)).lerp(chest_way((0.15, -0.90, 0.45)), k), chest_way((1, 0.12, 0.1)).lerp(chest_way((1, 0.1, 0)), k))
    return a.lerp(b, k) + Vector((-0.06, -0.10, 0)) * math.sin(math.pi * k)

def riser(k, pull=0.0):
    """A hand on the risers over his shoulder; pull: how far he pulls them down."""
    x = 1 if k == "L" else -1
    grasp(k, chest_way((-0.10 * x, -0.45, 0.85)), chest_way((-x, -0.25, 0)))
    return chest_point(Vector((0.235 * x, -0.045 - 0.05 * pull, 1.80 - 0.20 * pull)))

J_SIT_L, J_SIT_R = Vector((0.17, -0.50, 0.10)), Vector((-0.17, -0.47, 0.10))

def c_jump_sit(t):
    """Riding with the parachute on: perched on the front of the seat, hands on the reserve."""
    ph = t * TAU
    sway = math.sin(ph)
    hips(dz=-0.47, dy=-0.14, ry=1.0 * sway, rx=-3)
    rot("spine", 3 + 0.8 * math.sin(2 * ph), 1.5 * sway, 0)
    rot("chest", 5 + 0.8 * math.sin(2 * ph + 0.6), 1.2 * math.sin(ph + 0.4), 1.5 * sway)
    look = keys(t, (0, -5), (0.15, -5), (0.25, -38), (0.42, -35), (0.52, 6), (0.72, 20), (0.86, -5), (1, -5))
    rot("neck", 6, 0, look * 0.35)
    rot("head", keys(t, (0, 14), (0.25, 2), (0.45, 4), (0.6, 16), (1, 14)), -2 * sway, look * 0.65)
    bpy.context.view_layer.update()
    foot("L", J_SIT_L, 0, 8)
    foot("R", J_SIT_R, 0, -8)
    hands_to(on_reserve("L"), on_reserve("R"))
    gun_on_back()

def jump_stand(ph, sway, hand=1.0):
    hips(dz=-0.045 + 0.006 * math.sin(2 * ph), dy=0.0, rx=5, ry=1.2 * sway, rz=0)
    rot("spine", 5, 1.0 * sway, 0)
    rot("chest", 3 + 0.8 * math.sin(ph), 0, 0)
    rot("neck", 4)
    rot("head", 2, 0, 0)
    bpy.context.view_layer.update()

def c_jump_stand(t):
    """Hooked up and waiting: right hand on the static line, left on the reserve, feet apart against the aircraft's rolling."""
    ph = t * TAU
    sway = math.sin(ph)
    jump_stand(ph, sway)
    look = keys(t, (0, 0), (0.3, 0), (0.42, -22), (0.62, -20), (0.75, 0), (1, 0))
    rot("neck", 4, 0, look * 0.4)
    rot("head", 2, 0, look * 0.6)
    bpy.context.view_layer.update()
    foot("L", ANK_L + Vector((0.05, -0.12, 0)), 0, 8)
    foot("R", ANK_R + Vector((-0.05, 0.10, 0)), 0, -10)
    hands_to(on_reserve("L"), on_line())
    gun_on_back()

def c_jump_up(t):
    """Up from the seat, weight of the packs and all, and the hand to the static line."""
    k = smooth(t / 0.72)
    lean = math.sin(math.pi * min(1.0, k))
    hips(dz=mix(-0.47, -0.045, k ** 1.15), dy=mix(-0.14, -0.28, smooth(k * 2)) if k < 0.5 else mix(-0.28, -0.20, smooth(k * 2 - 1)), rx=mix(-3, 5, k) + 20 * lean)
    rot("spine", mix(3, 5, k) + 14 * lean)
    rot("chest", mix(5, 3, k))
    rot("neck", mix(6, 4, k))
    rot("head", mix(14, 2, k) - 16 * lean)
    bpy.context.view_layer.update()
    step = smooth((t - 0.55) / 0.35)
    foot("L", J_SIT_L.lerp(ANK_L + Vector((0.05, -0.32, 0)), step) + Vector((0, 0, 0.05 * math.sin(math.pi * step))), 0, 8)
    foot("R", J_SIT_R.lerp(ANK_R + Vector((-0.05, -0.10, 0)), smooth((t - 0.35) / 0.35)) + Vector((0, 0, 0.05 * math.sin(math.pi * smooth((t - 0.35) / 0.35)))), 0, -9)
    hands_to(on_reserve("L"), on_line(smooth((t - 0.5) / 0.45)))
    gun_on_back()

def c_jump_shuffle(t):
    """To the door: short steps, never crossing the feet, one hand on the line."""
    ph = t * TAU
    sway = math.sin(ph)
    jump_stand(ph, sway)
    hips(dz=-0.06 + 0.012 * math.cos(2 * ph), dy=0.0, rx=8, ry=2.0 * sway, rz=3 * sway)
    bpy.context.view_layer.update()
    walk_legs(ph, 0.46, 0.07, base_l=ANK_L + Vector((0.04, -0.03, 0)), base_r=ANK_R + Vector((-0.04, -0.03, 0)))
    hands_to(on_reserve("L"), on_line())
    gun_on_back()

def c_jump_door(t):
    """Stand in the door: one boot on the sill, knees bent, palms on the skin of the aircraft either side."""
    ph = t * TAU
    w = math.sin(ph)
    hips(dz=-0.15 + 0.006 * w, dy=0.03, rx=14)
    rot("spine", 10 + 0.8 * w)
    rot("chest", 2)
    rot("neck", -6)
    rot("head", -14)
    bpy.context.view_layer.update()
    foot("L", ANK_L + Vector((0.02, -0.24, 0)), 0, 3)
    foot("R", ANK_R + Vector((-0.03, 0.20, 0.02)), -14, -6)
    for k, x in (("L", 1), ("R", -1)):
        grasp(k, (0.25 * x, -0.25, 0.93), (0.1 * x, -0.95, -0.25))
    hands_to(Vector((0.42, -0.26, 1.18)), Vector((-0.42, -0.26, 1.18)))
    gun_on_back()

def tight(w=0.0):
    """Chin on the chest, feet and knees together, hands on the reserve, bent a little at the waist."""
    hips(dz=0.0, rx=-4)
    rot("spine", 14 + w)
    rot("chest", 10)
    rot("neck", 16)
    rot("head", 20)
    legs_fk()
    for s, x in (("L", 1), ("R", -1)):
        rot("thigh_" + s, -24 + 2 * w, 0, 0)
        PB["thigh_" + s].rotation_quaternion = PB["thigh_" + s].rotation_quaternion @ Quaternion((1, 0, 0, 0))
        rot("shin_" + s, 9 - w)
        rot("foot_" + s, 20)
    bpy.context.view_layer.update()
    hands_to(on_reserve("L"), on_reserve("R"))
    gun_on_back()

def c_jump_fall(t):
    tight(1.5 * math.sin(t * TAU))

def c_jump_exit(t):
    """Up six inches and out thirty-six: a drive off the sill, the knees come together, the hands go to the reserve."""
    k = smooth(t / 0.75)
    drive = keys(t, (0, 0), (0.28, 1), (0.6, 0.3), (1, 0))
    hips(dz=mix(-0.13, 0.0, k) + 0.05 * drive, dy=0.0, rx=mix(12, -4, k))
    rot("spine", mix(8, 14, k))
    rot("chest", mix(3, 10, k))
    rot("neck", mix(0, 16, k))
    rot("head", mix(-4, 20, k))
    legs_fk()
    rot("thigh_L", mix(keys(t, (0, -30), (0.25, -62), (1, -24)), -24, k))
    rot("shin_L", keys(t, (0, 34), (0.25, 58), (0.75, 12), (1, 9)))
    rot("thigh_R", keys(t, (0, -6), (0.25, 24), (0.8, -20), (1, -24)))
    rot("shin_R", keys(t, (0, 30), (0.25, 10), (0.5, 34), (1, 9)))
    for s in "LR":
        rot("foot_" + s, 20 * k)
    bpy.context.view_layer.update()
    hands_to(on_reserve("L"), on_line(1 - smooth(t / 0.45)))
    gun_on_back()

def hang_legs(thigh, shin, toe, swing=0.0, apart=0.0):
    legs_fk()
    for s, x in (("L", 1), ("R", -1)):
        rot("thigh_" + s, thigh + swing * x, apart * x, 0)
        rot("shin_" + s, shin)
        rot("foot_" + s, toe)

def c_jump_hang(t):
    """Under the canopy: seated back a little in the harness, hands on the risers, looking about."""
    ph = t * TAU
    w = math.sin(ph)
    hips(rx=-6 + 1.0 * w, rz=1.5 * w)
    rot("spine", 4)
    rot("chest", 2)
    look = keys(t, (0, 0), (0.15, 0), (0.28, 30), (0.45, 26), (0.58, -18), (0.78, -26), (0.9, 0), (1, 0))
    rot("neck", 10, 0, look * 0.35)
    rot("head", keys(t, (0, 16), (0.28, 8), (0.45, 12), (0.6, 22), (1, 16)), 0, look * 0.65)
    hang_legs(-20, 24, 26, 2.5 * w, -3)
    bpy.context.view_layer.update()
    hands_to(riser("L", 0.1 + 0.08 * w), riser("R", 0.1 - 0.08 * w))
    gun_on_back()

def ready(w=0.0):
    hips(rx=2)
    rot("spine", 8)
    rot("chest", 6)
    rot("neck", 10)
    rot("head", 10)
    hang_legs(-22, 30, 20, 0, 4)
    bpy.context.view_layer.update()
    hands_to(riser("L", 0.75 + w), riser("R", 0.75 + w))
    gun_on_back()

def c_jump_ready(t):
    """Prepare to land: feet and knees together, knees a little bent, chin in, pulling down on the risers, eyes ahead."""
    ready(0.04 * math.sin(t * TAU))

def body(pos, roll, tilt, pitch=0.0):
    """Hips at pos; roll turns him round his own long axis (+ to his left) before he is tilted over sideways (- to his right)."""
    q = Euler((0, math.radians(tilt), 0)).to_quaternion() @ Euler((0, 0, math.radians(roll))).to_quaternion() @ Euler((math.radians(pitch), 0, 0)).to_quaternion()
    m = (q.to_matrix() @ REST["hips"].to_3x3()).to_4x4()
    m.translation = Vector(pos)
    PB["hips"].matrix = m
    bpy.context.view_layer.update()

def c_jump_roll(t):
    """The parachute landing fall: balls of the feet, calf, thigh, buttock, the side of the back, then the legs go over."""
    roll = keys(t, (0, 0), (0.16, 18), (0.40, 22), (0.68, 95), (1, 178))
    tilt = keys(t, (0, 0), (0.12, -8), (0.40, -84), (1, -88))
    pitch = keys(t, (0, 2), (0.2, 14), (0.45, 6), (1, 4))
    body((0, 0, 0.9), roll, tilt, pitch)
    curl = keys(t, (0, 0), (0.2, 0.5), (0.5, 1), (0.75, 1), (1, 0.6))
    rot("spine", 8 + 14 * curl)
    rot("chest", 6 + 12 * curl)
    rot("neck", 10 + 12 * curl)
    rot("head", 10 + 14 * curl)
    th = keys(t, (0, -22), (0.14, -62), (0.40, -52), (0.68, -100), (0.9, -62), (1, -50))
    sh = keys(t, (0, 30), (0.14, 84), (0.40, 72), (0.68, 50), (0.9, 62), (1, 72))
    hang_legs(th, sh, keys(t, (0, 20), (0.1, -18), (0.4, 15), (1, 20)), 0, 3)
    bpy.context.view_layer.update()
    # first his feet stay where they hit, then his side does
    ank = (PB["foot_L"].matrix.translation + PB["foot_R"].matrix.translation) / 2
    hip = PB["hips"].matrix.translation.copy()
    stand = Vector((0, 0.01, keys(t, (0, 0.14), (0.1, 0.10), (1, 0.10)))) - ank + hip
    down = Vector((-0.44, keys(t, (0, 0.05), (0.40, 0.05), (1, 0.62)), keys(t, (0, 0.2), (0.40, 0.20), (0.68, 0.27), (1, 0.19))))
    k = smooth((t - 0.22) / 0.18)
    body(stand.lerp(down, k), roll, tilt, pitch)
    hands_to(riser("L", keys(t, (0, 0.75), (0.4, 1.3), (1, 1.5))), riser("R", keys(t, (0, 0.75), (0.4, 1.3), (1, 1.5))))
    gun_on_back()

def c_jump_get_up(t):
    """From his left side to one knee, the releases at the chest, out of the harness. In the frame of a man who has turned
    about: soldier.gd turns him by half a circle when this begins."""
    up = smooth(t / 0.34)
    body(Vector((0.44, -0.62, 0.19)).lerp(Vector((0.0, 0.05, 0.55)), up), -2 * (1 - up) - 10 * up, 88 * (1 - up) ** 1.3, mix(4, 2, up))
    work = keys(t, (0, 0), (0.36, 0), (0.48, 1), (0.86, 1), (1, 0))
    busy = math.sin(t * 46) * work
    rot("spine", mix(16, 14, up) + 4 * work)
    rot("chest", mix(13, 6, up) + 4 * work)
    rot("neck", mix(17, 8, up))
    rot("head", mix(18, 0, up) + 22 * work)
    bpy.context.view_layer.update()
    la, lb = Vector((0.40 - 0.72, -0.98, 0.13)), Vector((0.12, -0.32, 0.10))
    ra, rb = Vector((0.40 - 0.72, -0.94, 0.27)), Vector((-0.13, 0.42, 0.09))
    place("ik_foot_L", la.lerp(lb, smooth(t / 0.30)) + Vector((0, 0, 0.05 * math.sin(math.pi * up))), 20 * (1 - up), 88 * (1 - up), 12 * up)
    place("ik_foot_R", ra.lerp(rb, up) + Vector((0, 0, 0.04 * math.sin(math.pi * up))), mix(20, -60, up), 88 * (1 - up), -20 * up)
    push = math.sin(math.pi * min(1, t / 0.34))
    for k, x in (("L", 1), ("R", -1)):
        grasp(k, chest_way((-0.75 * x, -0.45, 0.25)), chest_way((-0.2 * x, 1, 0)))
    rel_l = chest_point(Vector((0.20, -0.24 - 0.012 * busy, 1.36 + 0.02 * busy)))
    rel_r = chest_point(Vector((-0.20, -0.24 + 0.012 * busy, 1.36 - 0.02 * busy)))
    lie_l, lie_r = riser("L", 1.5), riser("R", 1.5)
    if work > 0.5:
        for k, x in (("L", 1), ("R", -1)):
            grasp(k, chest_way((-0.75 * x, -0.45, 0.25)), chest_way((-0.2 * x, 1, 0)))
    a = smooth((t - 0.10) / 0.3)
    l, r_ = lie_l.lerp(rel_l, a), lie_r.lerp(rel_r, a)
    l.z = max(l.z, 0.10)
    hands_to(l + Vector((0.10, -0.10, 0)) * push * 0.6, r_)
    gun_on_back()

CLIPS = [
    ("Idle", 60, True, c_idle), ("Aim", 40, True, c_aim), ("Walk", 30, True, c_walk), ("Run", 20, True, c_run),
    ("Crouch", 40, True, c_crouch), ("CrouchWalk", 30, True, c_crouch_walk), ("Sit", 210, True, c_sit),
    ("Death", 30, False, c_death), ("Wounded", 60, True, c_wounded), ("Carried", 40, True, c_carried),
    ("Treat", 40, True, c_treat), ("Rope", 30, True, c_rope),
    ("SitLean", 240, True, c_sit_lean), ("StandUp", 16, False, c_stand_up), ("SitDown", 17, False, c_sit_down),
    ("JumpOut", 16, False, c_jump_out), ("Land", 11, False, c_land), ("JumpIn", 14, False, c_jump_in),
    ("RopeGrab", 14, False, c_rope_grab),
    ("JumpSit", 210, True, c_jump_sit), ("JumpUp", 42, False, c_jump_up), ("JumpStand", 90, True, c_jump_stand), ("JumpShuffle", 24, True, c_jump_shuffle),
    ("JumpDoor", 40, True, c_jump_door), ("JumpExit", 16, False, c_jump_exit), ("JumpFall", 30, True, c_jump_fall), ("JumpHang", 180, True, c_jump_hang),
    ("JumpReady", 40, True, c_jump_ready), ("JumpRoll", 38, False, c_jump_roll), ("JumpGetUp", 84, False, c_jump_get_up),
]

if AIR:                                                 # his own clips come on top
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ejection", "clips.py")).read(), "clips.py", "exec"))
if CREW:
    CLIPS = []

# record the constrained pose of every deform bone, frame by frame
recorded = {}
for name, frames, loop, fn in CLIPS:
    rows = []
    for f in range(frames + 1):
        reset()
        fn(f / frames if loop else min(1.0, f / (frames - 1)))
        bpy.context.view_layer.update()
        rows.append({b: PB[b].matrix.copy() for b in DEFORM})
        close_hands(name, rows[-1])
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
    export_animations=not CREW, export_animation_mode='NLA_TRACKS', export_force_sampling=True,
    export_optimize_animation_size=False, export_def_bones=True, export_vertex_color='NONE', export_materials='PLACEHOLDER',
    export_yup=True, export_skins=True, export_morph=False, export_extras=False)
print("wrote", os.path.abspath(OUT), os.path.getsize(OUT), "bytes")

# Optional: also keep a .blend for looking at / steering the models (SOLDIERS_BLEND=path.blend).
if os.environ.get("SOLDIERS_BLEND"):
    # line the variants up side by side, each on its own copy of the rig, playing Idle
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
        r.location.x = (i - 5) * 1.0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(os.environ["SOLDIERS_BLEND"]))
    print("saved", os.environ["SOLDIERS_BLEND"])

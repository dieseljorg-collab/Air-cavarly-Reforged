"""Moving flight controls and the crew's limbs on them, for every helicopter.

The imported cockpits have cyclics, collectives and pedals modelled into one big static mesh.
`take` cuts the loose pieces inside a box out of the scene into their own object with its origin
at the pivot; `build_cyclic` / `build_collective` / `build_pedals` make the ones an import lacks.
A `Rig` then keys them (clips Cyclic_Pitch, Cyclic_Roll, Collective, Pedals: the game's
HeliAnimator channels) and gives each aviator arms and legs in two pieces (upper + fore, thigh +
shin with boot) that are solved onto the grip or pedal at each end of every clip, so the hands and
feet stay on the controls as they move.

Only needs bpy: also loaded by tools/ah64 and tools/uh1y (`load()` in their scripts).
Blender axes: +X starboard, +Y nose, +Z up. Clips run frames 1..61; the cyclic and pedals are
centred at frame 31, the collective is fully down at frame 1.
"""
import math
import bpy
from mathutils import Euler, Matrix, Vector

STICK = 0.15            # cyclic travel each way, rad
LEVER = 0.28            # collective travel up from fully down, rad
PEDAL = 0.16            # one pedal's swing each way, rad (about 4 cm at the pad)
BAR = 0.13              # a pedal bar's swing about its centre, rad
GONE = ("_Thigh", "_Shin", "_Boot", "_Arm", "_Fore", "_Hand")     # crew parts the Rig makes itself


# --- small mesh helpers (kept here so every build can load this file on its own) --------------------
def _link(name, verts, faces, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    if mat:
        me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def limb(name, stations, mat, segs=10):
    """A tapered tube through [(point, radius)] with rounded ends."""
    pts = [Vector(p) for p, _ in stations]
    rad = [r for _, r in stations]
    d0, d1 = (pts[1] - pts[0]).normalized(), (pts[-1] - pts[-2]).normalized()
    round_end = ((0.97, 0.25), (0.77, 0.64), (0.42, 0.91))
    pts = [pts[0] - d0 * rad[0] * o for o, _ in round_end] + pts + [pts[-1] + d1 * rad[-1] * o for o, _ in reversed(round_end)]
    rad = [rad[0] * k for _, k in round_end] + rad + [rad[-1] * k for _, k in reversed(round_end)]
    verts, faces = [], []
    ref = Vector((1, 0, 0)) if abs(d0.x) < 0.8 else Vector((0, 0, 1))
    for i, p in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = (b - a).normalized()
        u = (ref - d * ref.dot(d)).normalized()
        w = d.cross(u)
        for k in range(segs):
            t = 2 * math.pi * k / segs
            verts.append(p + (u * math.cos(t) + w * math.sin(t)) * rad[i])
    for i in range(len(pts) - 1):
        for k in range(segs):
            q = (k + 1) % segs
            faces.append((i * segs + k, i * segs + q, (i + 1) * segs + q, (i + 1) * segs + k))
    faces.append(tuple(reversed(range(segs))))
    faces.append(tuple(range((len(pts) - 1) * segs, len(pts) * segs)))
    return _link(name, verts, faces, mat)


def block(name, c, size, axes, mat):
    """A box centred at c, its half sides along the three axes."""
    x, y, z = [Vector(a).normalized() * s * 0.5 for a, s in zip(axes, size)]
    c = Vector(c)
    v = [c + x * i + y * j + z * k for i in (-1, 1) for j in (-1, 1) for k in (-1, 1)]
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return _link(name, v, f, mat, smooth=False)


def join(name, obs):
    obs = [o for o in obs if o is not None]
    if len(obs) > 1:
        bpy.ops.object.select_all(action='DESELECT')
        for o in obs:
            o.hide_set(False)
            o.select_set(True)
        bpy.context.view_layer.objects.active = obs[0]
        bpy.ops.object.join()
    obs[0].name = obs[0].data.name = name
    return obs[0]


def _verts(ob):
    return [ob.matrix_world @ v.co for v in ob.data.vertices]


def bounds(vs):
    return (Vector([min(v[k] for v in vs) for k in range(3)]), Vector([max(v[k] for v in vs) for k in range(3)]))


def settle(ob, pivot, parent):
    """Origin at the pivot with no turn of its own, hung on parent: ready to key."""
    bpy.context.view_layer.update()
    to = Matrix.Translation(Vector(pivot))
    ob.data.transform(to.inverted() @ ob.matrix_world)
    ob.data.update()
    ob.parent = parent
    ob.matrix_parent_inverse = Matrix.Identity(4)
    base = parent.matrix_world if parent else Matrix.Identity(4)
    ob.matrix_basis = base.inverted() @ to
    ob.rotation_mode = 'XYZ'
    bpy.context.view_layer.update()
    return ob


# --- cutting the import's own controls out ------------------------------------------------------------
def pieces(lo, hi):
    """What `take` would see in a box (for finding a new model's controls)."""
    for ob in [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.polygons)]:
        for f, vs in _islands(ob):
            a, b = bounds(vs)
            if all(b[k] > lo[k] and a[k] < hi[k] for k in range(3)):
                print("PIECE", ob.name, len(f), tuple(round(v, 3) for v in a), tuple(round(v, 3) for v in b))


def take(name, lo, hi, meshes=None, skip=("Pilot", "Gunner", "Crew", "Glass")):
    """Every loose piece lying wholly inside the box lo..hi, from all meshes, as one new object
    (None when there is nothing there)."""
    out = []
    lo, hi = Vector(lo), Vector(hi)
    bpy.context.view_layer.update()
    for ob in [o for o in bpy.data.objects if o.type == 'MESH' and len(o.data.polygons)]:
        if (meshes and ob.name not in meshes) or any(k in ob.name for k in skip):
            continue
        vs = _verts(ob)
        inside = [all(lo[k] <= v[k] <= hi[k] for k in range(3)) for v in vs]
        if not any(inside):
            continue
        par = list(range(len(vs)))

        def find(i):
            while par[i] != i:
                par[i] = par[par[i]]
                i = par[i]
            return i
        at = {}
        for i, v in enumerate(vs):
            k = (round(v.x, 4), round(v.y, 4), round(v.z, 4))
            if k in at:
                par[find(i)] = find(at[k])
            else:
                at[k] = i
        for p in ob.data.polygons:
            r = find(p.vertices[0])
            for v in p.vertices[1:]:
                par[find(v)] = r
        bad = {find(i) for i in range(len(vs)) if not inside[i]}
        pick = [p.index for p in ob.data.polygons if find(p.vertices[0]) not in bad]
        if not pick:
            continue
        new = _separate(ob, set(pick))
        if new is not None:
            out.append(new)
    if not out:
        print("CTL NOTHING in the box for", name, tuple(lo), tuple(hi))
        pieces(lo, hi)
        return None
    print("CTL", name, "from", [(o.name, len(o.data.polygons)) for o in out])
    for o in out:
        w = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = w
    return join(name, out)


def _separate(ob, faces):
    ob.hide_set(False)
    if len(faces) == len(ob.data.polygons):
        return ob
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_mode(type='FACE')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    for p in ob.data.polygons:
        p.select = p.index in faces
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.separate(type='SELECTED')
    bpy.ops.object.mode_set(mode='OBJECT')
    new = [o for o in bpy.context.selected_objects if o != ob]
    return new[0] if new else None


# --- building the ones that are missing -----------------------------------------------------------------
def build_cyclic(name, base, grip, dark, metal, red=None):
    """Floor boot, a bent tube and a leaning pistol grip with its hat switches and trigger. `grip`
    is where the hand closes. The boot plate is part of the stick."""
    base, grip = Vector(base), Vector(grip)
    low = grip - Vector((0, 0.015, 0.06))
    mid = base.lerp(low, 0.55) + Vector((0, 0.05, 0))
    up = Vector((0, 0.16, 1)).normalized()
    fwd = Vector((0, 1, -0.16)).normalized()
    side = Vector((1, 0, 0))
    parts = [
        limb(name + "_Boot", [(base, 0.06), (base + Vector((0, 0.01, 0.05)), 0.042), (base + Vector((0, 0.016, 0.09)), 0.024)], dark),
        limb(name + "_Tube", [(base, 0.014), (base.lerp(mid, 0.6), 0.014), (mid, 0.014), (low.lerp(mid, 0.3), 0.014), (low, 0.014)], metal, 8),
        limb(name + "_Grip", [(low, 0.019), (grip - up * 0.01, 0.022), (grip + up * 0.05, 0.021), (grip + up * 0.085, 0.029)], dark),
        block(name + "_Head", grip + up * 0.088, (0.062, 0.045, 0.034), (side, fwd, up), dark),
        block(name + "_Trigger", grip + up * 0.035 + fwd * 0.026, (0.012, 0.016, 0.034), (side, fwd, up), metal),
        limb(name + "_Hat", [(grip + up * 0.10, 0.008), (grip + up * 0.118 - fwd * 0.004, 0.010)], metal, 8),
        block(name + "_Release", grip + up * 0.098 + side * 0.022 - fwd * 0.016, (0.012, 0.012, 0.012), (side, fwd, up), red or metal),
    ]
    return join(name, parts), base


def build_collective(name, pivot, grip, dark, metal, red=None):
    """Lever from its pivot, twist grip under the hand, switch box at the end."""
    pivot, grip = Vector(pivot), Vector(grip)
    d = (grip - pivot).normalized()
    side = Vector((1, 0, 0))
    up = side.cross(d).normalized()
    tip = grip + d * 0.09
    parts = [
        limb(name + "_Lever", [(pivot, 0.017), (pivot.lerp(grip, 0.5), 0.017), (grip - d * 0.06, 0.017)], metal, 8),
        limb(name + "_Twist", [(grip - d * 0.065, 0.024), (grip, 0.026), (grip + d * 0.06, 0.024)], dark),
        block(name + "_Box", tip + d * 0.02, (0.075, 0.075, 0.055), (side, d, up), dark),
        limb(name + "_Sw0", [(tip + up * 0.026 + d * 0.03 - side * 0.018, 0.005), (tip + up * 0.048 + d * 0.03 - side * 0.018, 0.006)], metal, 6),
        limb(name + "_Sw1", [(tip + up * 0.026 + d * 0.03 + side * 0.004, 0.005), (tip + up * 0.048 + d * 0.03 + side * 0.004, 0.006)], metal, 6),
        block(name + "_Guard", tip + up * 0.033 + side * 0.024 + d * 0.02, (0.016, 0.034, 0.014), (side, d, up), red or metal),
        limb(name + "_Hub", [(pivot - side * 0.035, 0.028), (pivot + side * 0.035, 0.028)], metal),
    ]
    return join(name, parts), pivot


def build_pedal(name, foot, dark, metal, drop=0.16):
    """One pedal: a tube arm from its floor hinge to a ribbed pad under the ball of the foot."""
    foot = Vector(foot)
    hinge = foot + Vector((0, 0.05, -drop))
    back = Vector((0, -0.80, 0.60)).normalized()       # the pad faces up and aft at the sole
    side = Vector((1, 0, 0))
    up = back.cross(side).normalized()
    if up.z < 0:
        up = -up
    c = foot - back * 0.012
    parts = [limb(name + "_Arm", [(hinge, 0.013), (c - back * 0.016, 0.013)], metal, 8),
             block(name + "_Pad", c, (0.095, 0.15, 0.018), (side, up, back), dark)]
    for k in (-1, 0, 1):
        parts.append(block(name + "_Rib%d" % (k + 1), c + up * 0.045 * k + back * 0.011, (0.085, 0.010, 0.006), (side, up, back), metal))
    parts.append(limb(name + "_Hinge", [(hinge - side * 0.04, 0.018), (hinge + side * 0.04, 0.018)], metal, 8))
    return join(name, parts), hinge


# --- the rig ----------------------------------------------------------------------------------------------
class Rig:
    """Collects one cockpit's controls, then keys them and the crew."""

    def __init__(self, prefix, root):
        self.prefix, self.root = prefix, root
        self.moves = {}                 # object -> {clip: (index, value at frame 1, value at frame 61)}

    def cyclic(self, ob, pivot):
        settle(ob, pivot, self.root)
        self.moves[ob] = {"Cyclic_Pitch": (0, -STICK, STICK), "Cyclic_Roll": (1, -STICK, STICK)}
        return ob

    def collective(self, ob, pivot, travel=LEVER):
        settle(ob, pivot, self.root)
        self.moves[ob] = {"Collective": (0, 0.0, travel)}
        return ob

    def pedal(self, ob, pivot, side, hung=False, travel=PEDAL):
        """side +1 right, -1 left; hung: the pivot is above the pad."""
        settle(ob, pivot, self.root)
        a = -side * travel * (-1 if hung else 1)
        self.moves[ob] = {"Pedals": (0, -a, a)}
        return ob

    def pedal_bar(self, ob, pivot):
        """Both pads on a bar that turns about its middle (the Mils)."""
        settle(ob, pivot, self.root)
        self.moves[ob] = {"Pedals": (2, -BAR, BAR)}
        return ob

    def adopt(self, ob, moves):
        """A control that already has its clips."""
        self.moves[ob] = moves
        return ob

    def key(self):
        for ob, mv in self.moves.items():
            have = {t.name for t in ob.animation_data.nla_tracks} if ob.animation_data else set()
            for clip, (idx, a, b) in mv.items():
                if clip not in have:
                    centred = clip != "Collective"
                    rot = [[0.0, 0.0, 0.0] for _ in range(3)]
                    for r, v in zip(rot, (a, 0.0 if centred else (a + b) / 2, b)):
                        r[idx] = v
                    _clip(ob, clip, list(zip((1, 31, 61), rot)))

    def moved(self, ob, clip, f, p):
        """Where world point p on control ob goes at clip fraction f (0, 0.5, 1)."""
        mv = self.moves.get(ob, {}).get(clip) if ob else None
        if mv is None:
            return Vector(p)
        idx, a, b = mv
        e = [0.0, 0.0, 0.0]
        e[idx] = a + (b - a) * f
        w = ob.matrix_world
        rest = w.inverted() @ Vector(p)
        return w.translation + w.to_3x3() @ (Euler(e, 'XYZ').to_matrix() @ rest)

    def crew(self, body, pan, hands, feet, suit, glove, boot, shoulder=(-0.05, 0.54, 0.21), hip=(0.02, 0.10, 0.10)):
        """Arms and legs for the aviator `body` (a mesh without limbs) sitting at pan. hands / feet:
        ((control or None, world point), ...), right one first. For the feet the point is where the
        ball of the foot presses."""
        pan = Vector(pan)
        for k, (ob, p) in zip((1, -1), hands):
            sh = pan + Vector((k * shoulder[2], shoulder[0], shoulder[1]))
            self._limb(body, "%s_Arm%s" % (body.name, "RL"[k < 0]), sh, ob, Vector(p), 0.29, 0.27,
                       Vector((k * 0.45, -0.35, -1.0)), (0.058, 0.046, 0.034), suit, glove=glove)
        for k, (ob, p) in zip((1, -1), feet):
            hp = pan + Vector((k * hip[2], hip[0], hip[1]))
            self._limb(body, "%s_Leg%s" % (body.name, "RL"[k < 0]), hp, ob, Vector(p), 0.44, 0.44,
                       Vector((k * 0.10, 0.25, 1.0)), (0.085, 0.066, 0.045), suit, boot=boot)

    def _limb(self, body, name, a, ob, tip, l1, l2, pole, radii, suit, glove=None, boot=None):
        # the joint that is solved for: the wrist just behind the grip, or the ankle above the heel
        if boot:
            d = tip - a
            toe = Vector((0, 0.80, 0.60)) if ob else Vector((0, 1, 0))
            ball = tip - Vector((0, 0.030, 0)) if ob else tip + Vector((0, 0, 0.032))
            heel = ball - toe * 0.17
            end = heel + Vector((0, 0.0, 0.075)) + (Vector((0, -0.02, 0)) if ob else Vector())
        else:
            d = (tip - a).normalized()
            end = tip - d * 0.055 + Vector((0, 0, 0.012))
        far = max((self.moved(ob, c, f, end) - a).length for c in ("Cyclic_Pitch", "Cyclic_Roll", "Collective", "Pedals") for f in (0.0, 1.0))
        k = max(1.0, far * 1.015 / (l1 + l2))
        if k > 1.10:
            print("CTL WARNING", name, "has to stretch x%.2f to reach" % k)
        l1, l2 = l1 * k, l2 * k
        mid = _joint(a, end, l1, l2, pole)
        up = limb(name + "_Up", [(a, radii[0]), (a.lerp(mid, 0.5), (radii[0] + radii[1]) * 0.52), (mid, radii[1])], suit)
        lo = [limb(name + "_Lo", [(mid, radii[1]), (mid.lerp(end, 0.35), radii[1] * 0.98), (end.lerp(mid, 0.05 if boot else 0.27), radii[2])], suit)]
        if boot:
            lo.append(limb(name + "_Shaft", [(mid.lerp(end, 0.62), radii[2] * 1.22), (end, radii[2] * 1.12), (heel + Vector((0, 0, 0.03)), 0.042)], boot))
            lo.append(limb(name + "_Boot", [(heel + Vector((0, 0, 0.005)), 0.036), (heel.lerp(ball, 0.5) + Vector((0, 0, 0.012)), 0.043), (ball, 0.042), (ball + toe * 0.07, 0.030)], boot))
        else:
            # a gloved fist round the grip: the back of the hand, four fingers curled across in
            # front and the thumb over the top
            f = (tip - end).normalized()
            s = Vector((1, 0, 0))
            hi = s.cross(f).normalized()
            inner = 1 if name.endswith("ArmL") else -1        # the side his fingers curl round to
            lo.append(_shell_along(name + "_Palm", [(end - f * 0.050, 0.037, 0.036), (end - f * 0.030, 0.034, 0.031), (end - f * 0.005, 0.031, 0.025), (end + f * 0.030, 0.040, 0.024),
                                                    (tip - f * 0.004, 0.043, 0.025), (tip + f * 0.012, 0.038, 0.021)], hi, s, glove))
            for j in range(4):
                q = tip + hi * (0.030 - 0.020 * j)
                lo.append(limb(name + "_F%d" % j, [(q - s * inner * 0.022 + f * 0.008, 0.0105), (q - s * inner * 0.010 + f * 0.034, 0.0105),
                                                   (q + s * inner * 0.020 + f * 0.030, 0.0095)], glove, 6))
            lo.append(limb(name + "_Thumb", [(end + f * 0.018 + hi * 0.026 + s * inner * 0.014, 0.012), (tip + hi * 0.038 + s * inner * 0.022, 0.011),
                                             (tip + hi * 0.040 + s * inner * 0.010 + f * 0.024, 0.0095)], glove, 6))
        lower = join(name + "_Lo", lo)
        # on the root, not on the body: the pilot's own camera hides his body and head, and leaves
        # him his arms and legs to look down at
        settle(up, a, self.root)
        settle(lower, mid, up)
        # bake: at each end of every clip the limb is solved again onto the moved control
        clips = [c for c in ("Cyclic_Pitch", "Cyclic_Roll", "Collective", "Pedals") if c in self.moves.get(ob, {})]
        u0, v0 = (mid - a), (end - mid)
        for clip in clips:
            ku, kl = [], []
            for frame, fr in ((1, 0.0), (31, 0.5), (61, 1.0)):
                e2 = self.moved(ob, clip, fr, end)
                m2 = _joint(a, e2, l1, l2, pole)
                q1 = u0.rotation_difference(m2 - a)
                q2 = q1.inverted() @ v0.rotation_difference(e2 - m2)
                ku.append((frame, tuple(q1.to_euler('XYZ'))))
                kl.append((frame, tuple(q2.to_euler('XYZ'))))
            _clip(up, clip, ku)
            _clip(lower, clip, kl)


def _joint(a, b, l1, l2, pole):
    """The elbow or knee of a two-bone limb from a to b, bent towards pole."""
    d = b - a
    n = min(d.length, (l1 + l2) * 0.9995)
    d = d.normalized()
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    h = math.sqrt(max(l1 * l1 - x * x, 0.0))
    side = (pole - d * pole.dot(d)).normalized()
    return a + d * x + side * h


def _clip(ob, clip, keys):
    ob.rotation_mode = 'XYZ'
    ad = ob.animation_data or ob.animation_data_create()
    act = bpy.data.actions.new("%s_%s" % (clip, ob.name))
    ad.action = act
    for f, v in keys:
        ob.rotation_euler = v
        ob.keyframe_insert("rotation_euler", frame=f)
    try:
        curves = act.layers[0].strips[0].channelbags[0].fcurves
    except Exception:
        curves = act.fcurves
    for fc in curves:
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    tr = ad.nla_tracks.new()
    tr.name = clip
    st = tr.strips.new(clip, 1, act)
    st.name = clip
    ad.action = None
    ob.rotation_euler = (0, 0, 0)


# --- finding the grips on the import's controls --------------------------------------------------------
def low_end(ob, h=0.03):
    """The middle of the lowest part of a control: a stick's or a floor pedal's hinge."""
    vs = _verts(ob)
    z = min(v.z for v in vs)
    lo, hi = bounds([v for v in vs if v.z < z + h])
    return (lo + hi) / 2


def aft_end(ob, h=0.03):
    vs = _verts(ob)
    y = min(v.y for v in vs)
    lo, hi = bounds([v for v in vs if v.y < y + h])
    return (lo + hi) / 2


def stick_grip(ob, down=0.09):
    """Where the hand closes on a cyclic: a little under its top."""
    vs = _verts(ob)
    z = max(v.z for v in vs) - down
    near = [v for v in vs if abs(v.z - z) < 0.045] or vs
    lo, hi = bounds(near)
    return Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, z))


def lever_grip(ob, back=0.13):
    """Where the hand closes on a collective: behind its switch box."""
    vs = _verts(ob)
    y = max(v.y for v in vs) - back
    near = [v for v in vs if abs(v.y - y) < 0.05] or vs
    lo, hi = bounds(near)
    return Vector(((lo.x + hi.x) / 2, y, (lo.z + hi.z) / 2))


def body_only(parts):
    """Drop the old one-piece arms and legs from a crew builder's part list."""
    keep = []
    for o in parts:
        if any(k in o.name for k in GONE):
            bpy.data.objects.remove(o, do_unlink=True)
        else:
            keep.append(o)
    return keep


# --- the aviator's body -----------------------------------------------------------------------------------
def _shell(name, rings, mat, segs=16, power=2.6):
    """Rounded body sections stacked up: [(centre, half width, half depth)]."""
    verts, faces = [], []
    for c, w, d in rings:
        for k in range(segs):
            t = 2 * math.pi * k / segs
            ct, st = math.cos(t), math.sin(t)
            verts.append(Vector(c) + Vector((w * math.copysign(abs(ct) ** (2 / power), ct), d * math.copysign(abs(st) ** (2 / power), st), 0)))
    for i in range(len(rings) - 1):
        for k in range(segs):
            q = (k + 1) % segs
            faces.append((i * segs + k, i * segs + q, (i + 1) * segs + q, (i + 1) * segs + k))
    faces.append(tuple(reversed(range(segs))))
    faces.append(tuple(range((len(rings) - 1) * segs, len(rings) * segs)))
    return _link(name, verts, faces, mat)


def _shell_along(name, rings, a, b, mat, segs=10):
    """A flattened tube: [(centre, half size along a, half size along b)] with closed ends."""
    verts, faces = [], []
    for c, ra, rb in rings:
        for k in range(segs):
            t = 2 * math.pi * k / segs
            verts.append(Vector(c) + a * (ra * math.cos(t)) + b * (rb * math.sin(t)))
    for i in range(len(rings) - 1):
        for k in range(segs):
            q = (k + 1) % segs
            faces.append((i * segs + k, i * segs + q, (i + 1) * segs + q, (i + 1) * segs + k))
    faces.append(tuple(reversed(range(segs))))
    faces.append(tuple(range((len(rings) - 1) * segs, len(rings) * segs)))
    ob = _link(name, verts, faces, mat)
    ob.data.validate()
    return ob


def aviator(name, pan, suit, vest, skin, helmet, dark):
    """Torso, survival vest, head and helmet of a seated aviator facing the nose (parts; no limbs)."""
    pan = Vector(pan)

    def Q(fwd, up, lat=0.0):
        return pan + Vector((lat, fwd, up))
    parts = [
        _shell(name + "_Torso", [(Q(0.01, -0.005), 0.13, 0.10), (Q(0.01, 0.03), 0.175, 0.135), (Q(-0.005, 0.12), 0.170, 0.125),
                                 (Q(-0.02, 0.22), 0.155, 0.110), (Q(-0.035, 0.38), 0.180, 0.122), (Q(-0.05, 0.50), 0.195, 0.112),
                                 (Q(-0.055, 0.56), 0.170, 0.088), (Q(-0.055, 0.60), 0.085, 0.065)], suit),
        _shell(name + "_Vest", [(Q(-0.02, 0.20), 0.160, 0.118), (Q(-0.022, 0.22), 0.170, 0.132), (Q(-0.03, 0.38), 0.192, 0.143),
                                (Q(-0.042, 0.50), 0.182, 0.132), (Q(-0.05, 0.545), 0.150, 0.110)], vest),
        _shell(name + "_Belt", [(Q(-0.003, 0.115), 0.176, 0.132), (Q(-0.008, 0.155), 0.168, 0.126)], dark),
        limb(name + "_Neck", [(Q(-0.055, 0.58), 0.056), (Q(-0.035, 0.70), 0.052)], skin),
        limb(name + "_Collar", [(Q(-0.055, 0.585), 0.072), (Q(-0.052, 0.612), 0.066)], suit),
    ]
    for k in (1, -1):
        parts.append(limb(name + "_Shoulder%d" % k, [(Q(-0.052, 0.545, k * 0.13), 0.062), (Q(-0.05, 0.54, k * 0.21), 0.058)], suit))
        parts.append(block(name + "_Pouch%d" % k, Q(0.112, 0.31, k * 0.085), (0.085, 0.045, 0.11), ((1, 0, 0), (0, 1, 0), (0, 0, 1)), vest))
        parts.append(limb(name + "_Strap%d" % k, [(Q(0.092, 0.42, k * 0.075), 0.014), (Q(0.070, 0.52, k * 0.085), 0.014), (Q(-0.045, 0.606, k * 0.095), 0.014)], dark, 6))
    head = Q(-0.025, 0.79)
    parts.append(_ball(name + "_Head", head + Vector((0, 0.012, -0.012)), (0.078, 0.098, 0.115), skin))
    parts.append(_ball(name + "_Nose", head + Vector((0, 0.108, -0.022)), (0.013, 0.018, 0.022), skin, 8, 6))
    parts.append(_ball(name + "_Helmet", head + Vector((0, -0.018, 0.035)), (0.122, 0.138, 0.122), helmet, 18, 12, cut=-0.35))
    parts.append(_ball(name + "_Visor", head + Vector((0, 0.004, 0.030)), (0.112, 0.133, 0.075), dark, 16, 8, front=0.45))
    for k in (1, -1):
        parts.append(limb(name + "_Ear%d" % k, [(head + Vector((k * 0.085, -0.008, -0.01)), 0.050), (head + Vector((k * 0.112, -0.008, -0.01)), 0.042)], helmet))
    parts.append(limb(name + "_Boom", [(head + Vector((-0.108, 0.02, -0.04)), 0.006), (head + Vector((-0.075, 0.10, -0.075)), 0.006), (head + Vector((-0.02, 0.122, -0.078)), 0.010)], dark, 6))
    return parts


def _ball(name, c, r, mat, segs=14, rings=10, cut=None, front=None):
    """An ellipsoid; cut leaves off what is below that height (-1..1), front keeps only the part
    facing forward of it."""
    verts, faces = [], []
    for i in range(rings + 1):
        a = math.pi * i / rings
        for k in range(segs):
            t = 2 * math.pi * k / segs
            v = Vector((math.sin(a) * math.cos(t), math.sin(a) * math.sin(t), math.cos(a)))
            if cut is not None and v.z < cut:
                v = Vector((v.x, v.y, cut)) if a < math.pi - 0.01 else Vector((0, 0, cut))
            verts.append(Vector(c) + Vector((v.x * r[0], v.y * r[1], v.z * r[2])))
    for i in range(rings):
        for k in range(segs):
            q = (k + 1) % segs
            f = (i * segs + k, (i + 1) * segs + k, (i + 1) * segs + q, i * segs + q)
            if front is None or sum((verts[j].y - c[1]) / r[1] for j in f) / 4 > front:
                faces.append(f)
    ob = _link(name, verts, faces, mat)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


# --- a whole import cockpit ---------------------------------------------------------------------------------
def deck(prefix, root, m, crew, spec, russian=False, figure=None):
    """Controls and crew for a two-seat side-by-side cockpit.

    crew: ((name, pan), (name, pan)); spec boxes are ((dx0, y0, z0), (dx1, y1, z1)) with dx from the
    seat's middle, + to starboard, mirrored for the port seat unless noted:
      cyclic: box, or None to build one at cyclic_at (base, grip)
      collective: box, not mirrored (the lever is on every pilot's left), collective_move = how far
        to shift the starboard one across; None builds one at collective_at (pivot, grip);
        shared=True: one lever between the seats, given in model x
      pedals: (right box, left box) with hung, or bar: box, or None to build them at pedals_at
    figure: rigs the import's own sculpted crew instead (see `sculpted`)."""
    rig = Rig(prefix, root)
    suit, helmet = (m["flight_suit_ru"], m["helmet_ru"]) if russian else (m["flight_suit"], m["helmet"])
    centre = None
    if spec.get("shared"):
        lo, hi = spec["collective"]
        ob = take(prefix + "_Collective_C", lo, hi)
        centre = rig.collective(ob, spec.get("collective_pivot") or aft_end(ob))
    todo = []
    for name, pan in crew:
        pan = Vector(pan)
        side = 1 if pan.x > 0 else -1
        tag = "R" if side > 0 else "L"

        def box(b, mirror=True, dx=0.0):
            (x0, y0, z0), (x1, y1, z1) = b
            if mirror and side < 0:
                x0, x1 = -x1, -x0
            return (pan.x + x0 + dx, y0, z0), (pan.x + x1 + dx, y1, z1)

        def at(p):
            return Vector((pan.x + p[0], p[1], p[2]))
        # cyclic
        if spec.get("cyclic"):
            cyc = take(prefix + "_Cyclic_" + tag, *box(spec["cyclic"]))
            if spec.get("cyclic_move"):
                cyc.data.transform(Matrix.Translation(cyc.matrix_world.to_3x3().inverted() @ Vector(spec["cyclic_move"])))
            piv = low_end(cyc)
        else:
            cyc, piv = build_cyclic(prefix + "_Cyclic_" + tag, at(spec["cyclic_at"][0]), at(spec["cyclic_at"][1]), m["dark"], m["metal"], m.get("red"))
        grip = at(spec["cyclic_at"][1]) if not spec.get("cyclic") else stick_grip(cyc, spec.get("grip_down", 0.09))
        rig.cyclic(cyc, piv)
        # collective
        if centre:
            col, hold = centre, lever_grip(centre, spec.get("grip_back", 0.13))
        elif spec.get("collective"):
            move = spec.get("collective_move", 0.0) if side > 0 else 0.0
            col = take(prefix + "_Collective_" + tag, *box(spec["collective"], mirror=spec.get("collective_mirror", False)))
            if move:
                col.data.transform(Matrix.Translation(col.matrix_world.to_3x3().inverted() @ Vector((move, 0, 0))))
            hold = lever_grip(col, spec.get("grip_back", 0.13))
            p = spec.get("collective_pivot")
            rig.collective(col, Vector((aft_end(col).x, p[0], p[1])) if p else aft_end(col))
        else:
            a, b = (at(q) for q in spec["collective_at"])
            col, piv = build_collective(prefix + "_Collective_" + tag, a, b, m["dark"], m["metal"], m.get("red"))
            hold = b
            rig.collective(col, piv)
        # pedals
        feet = []
        if spec.get("bar"):
            bar = take(prefix + "_Pedals_" + tag, *box(spec["bar"]))
            lo, hi = bounds(_verts(bar))
            rig.pedal_bar(bar, (lo + hi) / 2)
            for k in (1, -1):
                feet.append((bar, at((k * spec["foot"][0], spec["foot"][1], spec["foot"][2]))))
        else:
            for k in (1, -1):
                nm = "%s_Pedal_%s%s" % (prefix, tag, "R" if k > 0 else "L")
                if spec.get("pedals"):
                    b = spec["pedals"][0 if (k > 0) == (side > 0) else 1]
                    ped = take(nm, *box(b))
                    if spec.get("reshape"):
                        spec["reshape"](ped)
                    lo, hi = bounds(_verts(ped))
                    hung = spec.get("hung", False)
                    piv = Vector(((lo.x + hi.x) / 2, spec.get("pedal_y", (lo.y + hi.y) / 2), hi.z if hung else lo.z))
                    f = spec["foot"]
                    feet.append((ped, Vector((spec.get("foot_x", lambda l, h, k: (l + h) / 2)(lo.x, hi.x, k), f[1], f[2]))))
                    rig.pedal(ped, piv, k, hung)
                else:
                    # pedals_in: set that much nearer the middle of the aircraft than the seat (round noses)
                    f = at((k * spec["pedals_at"][0] - side * spec.get("pedals_in", 0.0), spec["pedals_at"][1], spec["pedals_at"][2]))
                    ped, piv = build_pedal(nm, f, m["dark"], m["metal"], spec.get("pedal_drop", 0.16))
                    feet.append((ped, f))
                    rig.pedal(ped, piv, k)
        todo.append((name, pan, ((cyc, grip), (col, hold)), feet))
    rig.key()
    for name, pan, hands, feet in todo:
        # a lever between the seats: the port man takes it in his right hand, the stick in his left
        if hands[1][1].x > pan.x:
            hands = (hands[1], hands[0])
        print("CTL CREW", name, [(o.name, tuple(round(x, 3) for x in p)) for o, p in list(hands) + feet])
        if figure:
            figure(rig, name, hands, feet)
            continue
        body = join(name, aviator(name, pan, suit, m["canvas"], m["skin_face"], helmet, m["dark"]))
        settle(body, pan, root)
        rig.crew(body, pan, hands, feet, suit, m["dark"], m["dark"])
    return rig


def cockpit(prefix, root, m, stations, russian=False, body=None):
    """Built controls for cockpits made in code. stations: dicts with name, pan, floor and
    optionally tag, hands (fixed world points for a gunner on his sight grips), lever (offset of
    the collective to port), feet (how far ahead the pedals are), side_stick (root and grip of a
    cyclic on the side console, offsets from the pan)."""
    rig = Rig(prefix, root)
    suit, helmet = (m["flight_suit_ru"], m["helmet_ru"]) if russian else (m["flight_suit"], m["helmet"])
    todo = []
    for st in stations:
        x, y, z = st["pan"]
        fl, tag, lev, far = st["floor"], st["tag"], st.get("lever", 0.30), st.get("feet", 0.70)
        grip = Vector((x, y + 0.40, z + 0.23))
        foot = Vector((x, y + 0.38, fl + 0.01))
        if st.get("side_stick"):
            foot, grip = (Vector(st["pan"]) + Vector(v) for v in st["side_stick"])
        cyc, piv = build_cyclic("%s_Cyclic_%s" % (prefix, tag), foot, grip, m["dark"], m["metal"], m.get("red"))
        rig.cyclic(cyc, piv)
        hold = Vector((x - lev, y + 0.20, z + 0.11))
        col, piv = build_collective("%s_Collective_%s" % (prefix, tag), (x - lev, y - 0.12, z + 0.02), hold, m["dark"], m["metal"], m.get("red"))
        rig.collective(col, piv)
        feet = []
        for k in (1, -1):
            f = Vector((x + k * 0.13, y + far, fl + 0.18))
            ped, piv = build_pedal("%s_Pedal_%s%s" % (prefix, tag, "R" if k > 0 else "L"), f, m["dark"], m["metal"])
            rig.pedal(ped, piv, k)
            feet.append((ped, f))
        hands = tuple((None, Vector(p)) for p in st["hands"]) if st.get("hands") else ((cyc, grip), (col, hold))
        todo.append((st["name"], Vector(st["pan"]), hands, feet))
    rig.key()
    out = []
    for name, pan, hands, feet in todo:
        parts = aviator(name, pan, suit, m["canvas"], m["skin_face"], helmet, m["dark"])
        if body:
            parts += body(name, pan)
        ob = settle(join(name, parts), pan, root)
        rig.crew(ob, pan, hands, feet, suit, m["dark"], m["dark"])
        out.append(ob)
    return rig, out


def gather(coll):
    """Move everything made here into the build's own collection (for the exporters that take one)."""
    for ob in list(bpy.context.scene.collection.objects):
        bpy.context.scene.collection.objects.unlink(ob)
        if ob.name not in coll.objects:
            coll.objects.link(ob)


def _islands(ob):
    """[(face indices, world verts)] of a mesh's loose pieces."""
    vs = _verts(ob)
    par = list(range(len(vs)))

    def find(i):
        while par[i] != i:
            par[i] = par[par[i]]
            i = par[i]
        return i
    at = {}
    for i, v in enumerate(vs):
        k = (round(v.x, 4), round(v.y, 4), round(v.z, 4))
        if k in at:
            par[find(i)] = find(at[k])
        else:
            at[k] = i
    for p in ob.data.polygons:
        for v in p.vertices[1:]:
            par[find(v)] = find(p.vertices[0])
    faces, verts = {}, {}
    for p in ob.data.polygons:
        faces.setdefault(find(p.vertices[0]), set()).add(p.index)
    for i, v in enumerate(vs):
        verts.setdefault(find(i), []).append(v)
    return [(f, verts[k]) for k, f in faces.items()]


def _mean(vs):
    return sum(vs, Vector()) / len(vs)


def sculpted(limbs):
    """For a crew modelled in one piece whose arms, hands, legs and boots are loose pieces. limbs
    {name: ((tag, a point in the arm or leg piece, one in the hand or boot, 'hand'|'foot', index), ...)}:
    each is cut across its elbow or knee, and the lower part turns about the joint so the hand or
    foot follows its control."""
    def run(rig, name, hands, feet):
        body = bpy.data.objects[name]
        for tag, near_limb, near_end, kind, i in limbs[name]:
            ob, p = (hands if kind == "hand" else feet)[i]
            isl = _islands(body)

            def closest(q):
                return min(isl, key=lambda fv: (_mean(fv[1]) - Vector(q)).length)
            (lf, lv), (ef, ev) = closest(near_limb), closest(near_end)
            end = _mean(ev)
            far = sorted(lv, key=lambda v: -(v - end).length)
            a = _mean(far[:max(6, len(far) // 12)])
            b = _mean(sorted(lv, key=lambda v: (v - end).length)[:max(6, len(lv) // 12)])
            line = (b - a).normalized()
            off = [((v - a) - line * (v - a).dot(line)).length for v in lv]
            top = max(off)
            joint = _mean([v for v, o in zip(lv, off) if o > top * 0.80])
            n = ((b - joint).normalized() - (a - joint).normalized()).normalized()
            mw = body.matrix_world
            pick = ef | {f for f in lf if ((mw @ body.data.polygons[f].center) - joint).dot(n) > 0}
            print("CTL FIGURE", name, tag, "joint", tuple(round(x, 3) for x in joint), "faces", len(pick))
            part = _separate(body, pick)
            part.name = "%s_%s" % (name, tag)
            # the rest of the arm or leg goes on its own too: it bends at the shoulder or hip, and
            # stays when the pilot's camera hides his body
            left = min(_islands(body), key=lambda fv: (_mean(fv[1]) - (a + joint) / 2).length)
            upper = _separate(body, left[0])
            upper.name = "%s_%sUpper" % (name, tag)
            for o in (part, upper):
                w = o.matrix_world.copy()
                o.parent = None
                o.matrix_world = w
            settle(upper, a, rig.root)
            settle(part, joint, upper)
            u0, v0 = joint - a, p - joint
            pole = joint - (a + p) / 2
            for clip in rig.moves.get(ob, {}):
                ku, kl = [], []
                for frame, fr in ((1, 0.0), (31, 0.5), (61, 1.0)):
                    q = rig.moved(ob, clip, fr, p)
                    m2 = _joint(a, q, u0.length, v0.length, pole)
                    q1 = u0.rotation_difference(m2 - a)
                    q2 = q1.inverted() @ v0.rotation_difference(q - m2)
                    ku.append((frame, tuple(q1.to_euler('XYZ'))))
                    kl.append((frame, tuple(q2.to_euler('XYZ'))))
                _clip(upper, clip, ku)
                _clip(part, clip, kl)
    return run

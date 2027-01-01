"""The Marine's own hands on each gun: the MakeHuman hand (CC0, through tools/soldiers/human.py) bent finger by finger until it
touches the weapon, and a sleeve whose folds come out of Blender's cloth simulation.

Everything is done as a right hand; a left hand is the same one on the mirrored gun, mirrored back, so that both share
their place on the texture sheet."""
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from scipy.spatial import ConvexHull

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "soldiers"))
import human
from human import about, rot_between
from smith import lin, link, mod, active

V = lambda *a: np.array(a, float)
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)


class Man(human.Human):
    def _curl(self, k):
        pass

    def _conform(self):
        pass


class Hand:
    """His right hand in its own axes: x to the index finger's side, y along the fingers, z out of the palm; the middle
    finger's knuckle in the middle."""

    def __init__(self):
        h = Man(human.YOUNG)
        J = lambda f, j: h.joint("r-finger-%d-%d" % (f, j))
        wrist = h.joint("r-hand")
        a = unit(J(3, 1) - wrist)
        i = J(2, 1) - J(5, 1)
        i = unit(i - a * (i @ a))
        n = np.cross(i, a)
        self.to = np.stack([i, a, n])                     # world -> hand
        o = J(3, 1)
        pos = (h.v - o) @ self.to.T
        body = np.zeros(len(h.v), bool)
        body[h.index["body"]] = True
        faces, fuv = [], []
        for (_, f), t in zip(h.faces, h.fuv):
            if body[f[0]] and h.v[f].mean(0)[0] * h.joint("r-hand")[0] > 0:
                c = pos[f].mean(0)
                if c[1] > ((wrist - o) @ self.to.T)[1] - 0.030 and np.linalg.norm(c) < 0.25:
                    faces.append(f)
                    fuv.append(t)
        used = np.unique(np.concatenate(faces))
        back = {int(k): j for j, k in enumerate(used)}
        self.v = pos[used]
        self.faces = [[back[k] for k in f] for f in faces]
        self.wrist = (wrist - o) @ self.to.T
        self.joints = {f: [(J(f, j) - o) @ self.to.T for j in range(1, 5)] for f in range(1, 6)}
        n_ = len(used)
        W = {}
        for b, r in h.mh.items():
            if not b.endswith(".R"):
                continue
            k = "arm" if b.startswith(("lowerarm", "upperarm")) else b[:-2] if b.startswith("finger") else "palm"
            w = W.setdefault(k, np.zeros(len(h.v)))
            np.add.at(w, r[:, 0].astype(int), r[:, 1])
        self.w = {k: w[used] for k, w in W.items()}
        tot = sum(self.w.values())
        self.w = {k: w / np.maximum(tot, 1e-6) for k, w in self.w.items()}
        # fingernails by MakeHuman's own mask
        im = bpy.data.images.load(human.DATA + "/textures/mpfb_fingernails.jpg")
        px = np.array(im.pixels[:], np.float32).reshape(im.size[1], im.size[0], 4)[..., 0]
        uv = np.zeros((len(h.v), 2))
        for f, t in zip(faces, fuv):
            uv[f] = h.uv[t]
        q = np.clip((uv[used] * im.size[0]).astype(int), 0, im.size[0] - 1)
        self.nail = px[q[:, 1], q[:, 0]]
        self.uv = [h.uv[t] for t in fuv]
        self._marks()
        # the thumb bends about its own axis
        t = self.joints[1]
        self.thumb_axis = unit(np.cross(t[2] - t[1], unit(V(-1, 0.2, 1.2))))

    def _marks(self):
        """For the skin's look: distance from the nearest joint along the finger, back or palm side, where it is redder."""
        v = self.v
        me = self.mesh(v, "tmp")
        nz = np.empty(len(v) * 3)
        me.data.vertices.foreach_get("normal", nz)
        nz = nz.reshape(-1, 3)
        mesh = me.data
        bpy.data.objects.remove(me)
        bpy.data.meshes.remove(mesh)
        self.joint, self.back, self.red = np.full(len(v), 0.05), np.zeros(len(v)), np.zeros(len(v))
        out = np.tile(V(0, 0, -1), (len(v), 1))            # which way the back of the hand is, here
        for f in range(1, 6):
            w = sum(self.w["finger%d-%d" % (f, k)] for k in range(1, 4))
            on = np.nonzero(w > 0.35)[0]
            j = self.joints[f]
            ax = unit(j[3] - j[1])
            for k in (1, 2) if f == 1 else (0, 1, 2):
                d = (v[on] - j[k]) @ ax
                near = np.abs(d) < np.abs(self.joint[on])
                self.joint[on[near]] = d[near]
                self.red[on] = np.maximum(self.red[on], np.exp(-(d / 0.009) ** 2))
            tip = (v[on] - j[3]) @ ax
            self.red[on] = np.maximum(self.red[on], np.clip((tip + 0.012) / 0.012, 0, 1) * 0.9)
            if f == 1:
                side = unit(np.cross(ax, V(0, 0, 1)))
                t = V(1, 0, -0.55)
                out[on] = unit(t - ax * (t @ ax))
        self.back = np.clip(0.5 + 0.5 * (nz * out).sum(1), 0, 1)

    # --- posing -------------------------------------------------------------------------------------------------
    def chain(self, f, bend, spread=0.0):
        """Rotations (m, t) of a finger's three bones for its three bends (degrees); the thumb's are directions."""
        j = self.joints[f]
        out, m, t = [], np.eye(3), np.zeros(3)
        for k in range(3):
            if f == 1:
                cur = m @ unit(j[k + 1] - j[k])
                r = rot_between(cur, unit(bend[k]))
            else:
                axis = m @ V(1, 0, 0)
                r = about(axis, bend[k])
                if k == 0 and spread:
                    r = about(V(0, 0, 1), spread) @ r
            p = m @ j[k] + t
            m = r @ m
            t = p - m @ j[k]
            out.append((m.copy(), t.copy()))
        return out

    def skin(self, chains, arm):
        v = np.zeros_like(self.v)
        for k, w in self.w.items():
            if k.startswith("finger"):
                m, t = chains[int(k[6])][int(k[8]) - 1]
                p = self.v @ m.T + t
            elif k == "arm":
                p = (self.v - self.wrist) @ arm.T + self.wrist
            else:
                p = self.v
            v += w[:, None] * p
        return v

    def grip(self, gun, at, along, palm, arm, thumb, fixed=None, spread=None, free=(0.012, 0.010), turn=14, tries=200, pull=None):
        """Lays the palm on the gun and closes the fingers round it. gun: solids(); at: the middle knuckle; along, palm:
        directions of hand and palm; arm: from the wrist to the elbow; thumb: three directions; fixed: {finger: bends}.
        The place is then shifted by up to `free` (along the hand, across it) and `turn` degrees to where most of the
        skin touches. pull: where the pad of the index finger rests on the trigger."""
        fixed, spread = fixed or {}, spread or {}
        rng = np.random.default_rng(3)
        pads = {}
        for k, w in self.w.items():
            idx = np.nonzero(w > (0.55 if k != "palm" else 0.85))[0]
            z = self.v[idx, 2]
            if k.startswith("finger1"):
                i = idx
            else:
                i = idx[z > np.quantile(z, 0.50 if k != "palm" else 0.62)]
            pads[k] = rng.permutation(i)[:16 if k != "palm" else 60]

        def gaps(p):
            return np.minimum.reduce([(p @ h[:, :3].T + h[:, 3]).max(1) for h in gun] + [np.full(len(p), 0.02)])

        def cost(g, press=0.0015):
            return np.mean(np.maximum(g, 0)) + 14 * np.mean(np.maximum(-g - press, 0)) + 3.0 * max(-g.min() - press * 1.6, 0)

        def frame(a, n):
            a = unit(a)
            n = unit(np.asarray(n, float) - a * (np.asarray(n, float) @ a))
            return np.stack([np.cross(a, n), a, n])        # hand -> gun (rows are the hand's axes)
        R0, at0 = frame(along, palm), np.asarray(at, float)

        def close(R, at, steps):
            total, bends = 0.0, {}
            for f in (3, 4, 5, 2):
                grid = [fixed[f]] if f in fixed else [(x, y, y * z) for x in np.arange(0, 91, steps) for y in np.arange(8, 110, steps) for z in (0.45, 0.75)]
                best = None
                for b in grid:
                    c = self.chain(f, b, spread.get(f, 0))
                    p = np.concatenate([self.v[pads["finger%d-%d" % (f, k + 1)]] @ c[k][0].T + c[k][1] for k in range(3)])
                    e = cost(gaps(p @ R + at)) + 0.000015 * abs(b[0] - b[1] * 0.6)
                    near = {4: 3, 5: 4, 2: 3}.get(f)
                    if near and (f != 2 or pull is None):   # fingers side by side bend alike
                        e += 0.00014 * sum(max(abs(b[k] - bends[near][k]) - 10, 0) for k in range(3))
                    if f == 2 and pull is not None:
                        g = gaps(p @ R + at)
                        e = 1.5 * np.linalg.norm(p[32:].mean(0) @ R + at - pull) + 14 * np.mean(np.maximum(-g - 0.001, 0)) + 1.5 * max(-g.min() - 0.002, 0)
                    if best is None or e < best[0]:
                        best = (e, b)
                bends[f] = best[1]
                total += best[0] * (0 if f in fixed else 1)
            return total, bends

        def seat(R, at):
            p = self.v[pads["palm"]] @ R
            lo = -0.05
            for s in np.arange(-0.05, 0.04, 0.002):
                g = gaps(p + at + R[2] * s)
                if g.min() < -0.0025:
                    break
                lo = s
            at = at + R[2] * lo
            return at, np.mean(np.maximum(gaps(p + at), 0))
        best = None
        for t in range(tries):
            d = rng.uniform(-1, 1, 5) if t else np.zeros(5)
            R = R0 @ (about(R0[2], d[0] * turn) @ about(R0[1], d[1] * turn * 1.6) @ about(R0[0], d[2] * turn)).T
            p, e1 = seat(R, at0 + R0[1] * d[3] * free[0] + R0[0] * d[4] * free[1])
            e2, _ = close(R, p, 18)
            e = e1 * 2.0 + e2 + 0.0010 * float(d @ d)
            if best is None or e < best[0]:
                best = (e, R, p)
        _, R, at = best
        _, bends = close(R, at, 7)
        # the thumb: about the given directions, where it lies on best
        want = [R @ unit(d) for d in thumb]
        tb = None
        for t in range(260):
            d = rng.normal(0, 0.30, (3, 3)) * np.array([[0.6], [1.0], [1.0]]) if t else np.zeros((3, 3))
            dirs = [unit(w + x) for w, x in zip(want, d)]
            if dirs[0] @ dirs[1] < 0.55 or dirs[1] @ dirs[2] < 0.5:
                continue
            c = self.chain(1, dirs)
            p = np.concatenate([self.v[pads["finger1-%d" % (k + 1)]] @ c[k][0].T + c[k][1] for k in range(1, 3)])
            g = gaps(p @ R + at)
            e = np.mean(np.sort(np.maximum(g, 0))[:len(g) // 2]) + 30 * np.mean(np.maximum(-g - 0.001, 0)) + 0.004 * float((d * d).sum())
            if tb is None or e < tb[0]:
                tb = (e, dirs)
        chains = {f: self.chain(f, bends[f], spread.get(f, 0)) for f in bends}
        chains[1] = self.chain(1, tb[1])
        cur, goal = V(0, -1, 0), R @ unit(arm)              # the wrist's own bend
        v = self.skin(chains, rot_between(cur, goal)) @ R + at
        g = gaps(v)
        print("   knuckle at", np.round(at, 3), "deepest %.4f" % -g.min(), "score %.4f" % best[0], {f: [int(x) for x in b] for f, b in bends.items()})
        return v, self.wrist @ R + at, unit(arm), R

    def mesh(self, v, name="hand"):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in v], [], self.faces)
        for p in me.polygons:
            p.use_smooth = True
        if hasattr(self, "uv"):
            me.uv_layers.new(name="UV").data.foreach_set("uv", np.concatenate(self.uv).ravel())
        for k in ("joint", "back", "red", "nail"):
            if hasattr(self, k) and isinstance(getattr(self, k), np.ndarray):
                me.attributes.new(k, "FLOAT", "POINT").data.foreach_set("value", getattr(self, k))
        return link(me, name)

    def relaxed(self):
        c = {f: self.chain(f, (10, 14, 8), {2: -3, 5: 5}.get(f, 0)) for f in range(2, 6)}
        j = self.joints[1]
        c[1] = self.chain(1, [unit(j[k + 1] - j[k]) for k in range(3)])
        return self.skin(c, np.eye(3))


def sleeve(length=0.44, r0=0.036, r1=0.064, seg=26, rows=44):
    """A rolled-down sleeve along -y from the wrist (0, 0, 0): a tube too long for its arm, left to crumple in the cloth
    simulation between cuff and elbow, then the cuff with its tab."""
    vs, fs = [], []
    for k in range(rows):
        t = k / (rows - 1)
        y = -0.030 - t * (length - 0.030) * 1.22
        r = r0 + (r1 - r0) * t ** 0.45
        for i in range(seg):
            a = math.tau * (i + 0.5 * (k % 2) * 0) / seg
            bump = 1 + 0.02 * math.sin(a * 3 + k * 0.9) + 0.015 * math.sin(a * 2 - k * 0.5)
            vs.append((r * bump * math.cos(a) * 1.04, y, r * bump * math.sin(a) * 0.98))
    for k in range(rows - 1):
        for i in range(seg):
            j = (i + 1) % seg
            fs.append((k * seg + i, k * seg + j, (k + 1) * seg + j, (k + 1) * seg + i))
    me = bpy.data.meshes.new("sleeve")
    me.from_pydata(vs, [], fs)
    o = link(me, "sleeve")
    g = o.vertex_groups.new(name="pin")
    g.add(list(range(seg * 2)) + list(range(seg * (rows - 1), seg * rows)), 1.0, "REPLACE")
    o.shape_key_add(name="Basis")
    push = o.shape_key_add(name="push")                    # its ends are pushed together, and it has to fold
    for i, v in enumerate(push.data):
        v.co.y = -0.030 + (v.co.y + 0.030) / 1.22
    push.value = 0.0
    push.keyframe_insert("value", frame=1)
    push.value = 1.0
    push.keyframe_insert("value", frame=34)
    # the arm inside
    arm = bpy.data.meshes.new("arm")
    av, af = [], []
    for k in range(12):
        t = k / 11
        for i in range(16):
            a = math.tau * i / 16
            r = 0.0325 + 0.020 * t
            av.append((r * math.cos(a), -0.01 - t * length * 1.3, r * math.sin(a)))
    for k in range(11):
        for i in range(16):
            j = (i + 1) % 16
            af.append((k * 16 + i, (k + 1) * 16 + i, (k + 1) * 16 + j, k * 16 + j))
    arm.from_pydata(av, [], af)
    ao = link(arm, "arm")
    ao.modifiers.new("c", "COLLISION")
    ao.collision.thickness_outer = 0.003
    m = o.modifiers.new("cloth", "CLOTH")
    s = m.settings
    s.quality = 8
    s.mass = 0.25
    s.tension_stiffness = s.compression_stiffness = 25
    s.shear_stiffness = 8
    s.bending_stiffness = 1.5
    s.effector_weights.gravity = 0.25
    s.use_pressure, s.uniform_pressure_force = True, 0.35  # air in it, or it clings to the arm
    s.vertex_group_mass = "pin"
    s.shrink_min = s.shrink_max = -0.03
    m.collision_settings.use_self_collision = True
    m.collision_settings.self_distance_min = 0.003
    m.collision_settings.distance_min = 0.003
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = 1, 46
    m.point_cache.frame_start, m.point_cache.frame_end = 1, 46
    for f in range(1, 47):
        sc.frame_set(f)
        bpy.context.view_layer.update()
    active(o)
    shape = o.evaluated_get(bpy.context.evaluated_depsgraph_get())
    done = bpy.data.meshes.new_from_object(shape)
    o.modifiers.clear()
    o.shape_key_clear()
    o.data = done
    bpy.data.objects.remove(ao)
    o.vertex_groups.clear()
    mod(o, "SMOOTH", factor=0.4, iterations=2)
    me = o.data                                            # laid out flat, cut open underneath
    me.uv_layers.new(name="UV") if not me.uv_layers else None
    me.uv_layers[0].name = "UV"
    for p in me.polygons:
        for l in p.loop_indices:
            vi = me.loops[l].vertex_index
            k, i = divmod(vi, seg)
            if i < (p.index % seg):
                i += seg
            me.uv_layers[0].data[l].uv = (i / seg * 0.30, k / rows * length)
    # the cuff: a doubled band, its tab and button
    from smith import lathe, box, rod, join, bevel
    c = lathe([(-0.004, r0 - 0.005), (-0.006, r0 - 0.0005), (-0.008, r0 + 0.0008), (-0.038, r0 + 0.0022), (-0.041, r0 + 0.0010), (-0.041, r0 - 0.003)], (0, 0, 0), (0, 1, 0), seg, ring=True)
    tab = box((0, -0.023, r0 * 0.98 + 0.0030), (0.046, 0.024, 0.0030), 0.0009)
    for v in tab.data.vertices:                            # bent round the wrist
        x = v.co.x
        v.co.z -= (r0 - math.sqrt(max(r0 * r0 - x * x, 0))) * 0.98
    btn = lathe([(0, 0.0052), (0.0016, 0.0052), (0.0022, 0.0044)], (0.014, -0.023, r0 * 0.98 + 0.0018), (0.36, 0, 1), 12)
    from smith import unfold
    cuff = join(c, tab)
    for p in cuff.data.polygons:
        p.use_smooth = True
    unfold(cuff)
    unfold(btn)
    for x, what in ((o, "sleeve"), (cuff, "sleeve"), (btn, "button")):
        x.data.materials.clear()
        x.data.materials.append(bpy.data.materials.get(what) or bpy.data.materials.new(what))
    o = join(o, cuff, btn)
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(60))
    return o


def set_sleeve(master, wrist, arm, up, name):
    """A copy of the sleeve on this wrist, pointing down this arm."""
    from smith import copy
    o = copy(master)
    o.name = name
    y = -Vector(arm).normalized()
    z = Vector(up)
    z = (z - y * z.dot(y)).normalized()
    x = y.cross(z)
    o.data.transform(Matrix((x, y, z)).transposed().to_4x4())
    o.data.transform(Matrix.Translation(Vector(wrist)))
    return o


def solids(obs, boxes, mirrored=False):
    """What the hand can touch: for each box (x0, x1, y0, y1, z0, z1) the hull of the part of the gun inside it, so that
    ribs, slots and inner walls cannot confuse which side is out. As its planes: normal and offset."""
    whole = bmesh.new()
    for o in obs:
        whole.from_mesh(o.data)
    out = []
    for box in boxes:
        bm = whole.copy()
        for axis in range(3):
            for side in range(2):
                no = Vector([0, 0, 0])
                no[axis] = 1 if side else -1
                co = Vector([0, 0, 0])
                co[axis] = box[axis * 2 + side]
                bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, clear_outer=True)
        if mirrored:
            for v in bm.verts:
                v.co.x = -v.co.x
        out.append(ConvexHull(np.array([v.co for v in bm.verts])).equations)
        bm.free()
    whole.free()
    return out


def flip(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for v in bm.verts:
        v.co.x = -v.co.x
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    return o


# Where each hand holds each gun (the left ones on the mirrored gun): the middle knuckle, the way of the hand, the palm, the
# arm, the thumb's three directions; fingers with set bends.
GRIPS = {
    "M16": {"solid": ((-0.03, 0.03, -0.10, 0.030, -0.13, -0.008), (-0.03, 0.03, -0.10, 0.10, -0.006, 0.06)), "at": (0.032, -0.012, -0.046), "along": (0.16, 0.90, -0.40), "palm": (-1, 0.15, 0.0), "arm": (0.34, -0.80, -0.50),
            "thumb": ((-0.75, 0.45, 0.35), (-0.50, 0.85, -0.05), (-0.20, 0.95, -0.25)), "pull": (0.000, 0.050, -0.022), "spread": {2: -6}},
    "M249": {"solid": ((-0.03, 0.03, -0.10, 0.030, -0.13, -0.008), (-0.03, 0.03, -0.10, 0.10, -0.006, 0.06)), "at": (0.034, -0.004, -0.046), "along": (0.16, 0.90, -0.40), "palm": (-1, 0.15, 0.0), "arm": (0.34, -0.80, -0.50),
             "thumb": ((-0.75, 0.45, 0.35), (-0.50, 0.85, -0.05), (-0.20, 0.95, -0.25)), "pull": (0.000, 0.056, -0.027), "spread": {2: -6}},
    "M21": {"solid": ((-0.03, 0.03, -0.09, 0.02, -0.10, 0.045),), "at": (0.036, 0.000, -0.026), "along": (0.14, 0.86, -0.50), "palm": (-1, 0.1, 0.05), "arm": (0.34, -0.82, -0.46),
            "thumb": ((-0.72, 0.40, 0.58), (-0.90, 0.42, -0.10), (-0.60, 0.50, -0.60)), "pull": (0.000, 0.057, -0.027), "spread": {2: -4}},
}
HOLDS = {
    "M16": {"solid": ((-0.05, 0.05, 0.22, 0.42, -0.02, 0.1),), "at": (-0.014, 0.315, -0.02), "along": (-0.72, 0.66, 0.16), "palm": (0.12, 0, 1), "arm": (0.50, -0.66, -0.56),
            "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
    "M203": {"solid": ((-0.05, 0.05, 0.26, 0.45, -0.06, 0.1),), "at": (-0.014, 0.315, -0.07), "along": (-0.72, 0.66, 0.16), "palm": (0.12, 0, 1), "arm": (0.50, -0.66, -0.56),
             "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
    "CAR15": {"solid": ((-0.05, 0.05, 0.19, 0.33, -0.02, 0.1),), "at": (-0.014, 0.255, -0.02), "along": (-0.72, 0.66, 0.16), "palm": (0.12, 0, 1), "arm": (0.50, -0.66, -0.56),
              "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
    "M249": {"solid": ((-0.05, 0.05, 0.2, 0.36, -0.05, 0.1),), "at": (-0.014, 0.275, -0.04), "along": (-0.72, 0.66, 0.16), "palm": (0.12, 0, 1), "arm": (0.50, -0.66, -0.56),
             "thumb": ((0.45, 0.60, 0.66), (0.0, 0.70, 0.72), (-0.05, 0.62, 0.78))},
    "M21": {"solid": ((-0.05, 0.05, 0.2, 0.42, -0.05, 0.1),), "at": (-0.014, 0.300, -0.03), "along": (-0.72, 0.66, 0.16), "palm": (0.12, 0, 1), "arm": (0.50, -0.66, -0.56),
            "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
}


def hold(hand, master, gun_obs, key, left, name):
    """The posed hand with its sleeve, one object."""
    spec = dict((HOLDS if left else GRIPS)[key])
    v, wrist, arm, R = hand.grip(solids(gun_obs, spec.pop('solid'), left), **spec)
    h = hand.mesh(v, name)
    s = set_sleeve(master, wrist, arm, (0.3, 0, 1), name + "_sleeve")
    return (flip(h), flip(s)) if left else (h, s)

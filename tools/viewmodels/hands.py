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
from mathutils.bvhtree import BVHTree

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
                if c[1] > ((wrist - o) @ self.to.T)[1] - 0.045 and np.linalg.norm(c) < 0.25:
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
        # the thumb bends about its own axis
        t = self.joints[1]
        self.thumb_axis = unit(np.cross(t[2] - t[1], unit(V(-1, 0.2, 1.2))))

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

    def grip(self, gun, at, along, palm, arm, thumb, fixed=None, limits=(88, 104, 62), press=0.0012, seat=True, spread=None, start=(8, 12, 6)):
        """Lays the palm on the gun and closes the fingers round it. gun: solids(); at: the middle knuckle; along, palm:
        directions of hand and palm; arm: from the wrist to the elbow; thumb: three directions; fixed: {finger: bends}."""
        a = unit(along)
        n = unit(np.asarray(palm, float) - a * (np.asarray(palm, float) @ a))
        R = np.stack([np.cross(a, n), a, n])               # hand -> gun (rows are the hand's axes)
        at = np.asarray(at, float)
        fixed, spread = fixed or {}, spread or {}
        # the forearm's own bend
        cur, want = V(0, -1, 0), R @ unit(arm)
        ra = rot_between(cur, want)
        thumb = [R @ unit(d) for d in thumb]
        place = lambda p: p @ R + at

        def deep(p):
            """How far the deepest of these points is inside the gun (negative: how near)."""
            worst = -1.0
            for q in place(p):
                for solid in gun:
                    c, nn, _, d = solid.find_nearest(Vector(q), 0.03)
                    if c is not None:
                        worst = max(worst, d if (Vector(q) - c).dot(nn) < 0 else -d)
            return worst
        flat = {f: self.chain(f, (0, 0, 0)) for f in range(2, 6)}
        flat[1] = self.chain(1, thumb)
        palm_i = np.nonzero((self.w["palm"] > 0.8) & (self.v[:, 2] > 0.0))[0]
        if seat:                                            # press the palm on, from a hand's breadth away
            base = at.copy()
            lo = None
            for s in np.arange(-0.045, 0.030, 0.0015):
                at = base + n * s
                if deep(self.v[palm_i]) > press:
                    break
            at = base + n * (s - 0.0015)
        bends = {}
        for f in range(2, 6):
            if f in fixed:
                bends[f] = list(fixed[f])
                continue
            b = list(start)
            for k in range(3):
                idx = np.nonzero(self.w["finger%d-%d" % (f, k + 1)] > 0.55)[0]
                later = np.nonzero(sum(self.w["finger%d-%d" % (f, j)] for j in range(k + 1, 4)) > 0.55)[0]
                while b[k] < limits[k]:
                    b[k] += 3
                    c = self.chain(f, b, spread.get(f, 0))
                    m, t = c[k]
                    if deep(self.v[idx] @ m.T + t) > press:
                        b[k] -= 3
                        break
                    if k < 2:                               # a tip that already touches stops the knuckle, too
                        pts = []
                        for j in range(k + 1, 3):
                            ii = np.nonzero(self.w["finger%d-%d" % (f, j + 1)] > 0.55)[0]
                            pts.append(self.v[ii] @ c[j][0].T + c[j][1])
                        if deep(np.concatenate(pts)) > 0.006:
                            b[k] -= 3
                            break
            bends[f] = b
        chains = {f: self.chain(f, bends[f], spread.get(f, 0)) for f in bends}
        chains[1] = flat[1]
        v = place(self.skin(chains, ra))
        print("   knuckle at", np.round(at, 3), {f: [int(x) for x in b] for f, b in bends.items()})
        return v, place(self.wrist), unit(arm), R

    def mesh(self, v, name="hand"):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in v], [], self.faces)
        for p in me.polygons:
            p.use_smooth = True
        return link(me, name)

    def relaxed(self):
        c = {f: self.chain(f, (10, 14, 8), {2: -3, 5: 5}.get(f, 0)) for f in range(2, 6)}
        j = self.joints[1]
        c[1] = self.chain(1, [unit(j[k + 1] - j[k]) for k in range(3)])
        return self.skin(c, np.eye(3))


def sleeve(length=0.44, r0=0.036, r1=0.062, seg=26, rows=44):
    """A rolled-down sleeve along -y from the wrist (0, 0, 0): a tube too long for its arm, left to crumple in the cloth
    simulation between cuff and elbow, then the cuff with its tab."""
    vs, fs = [], []
    for k in range(rows):
        t = k / (rows - 1)
        y = -0.030 - t * (length - 0.030)
        r = r0 + (r1 - r0) * t ** 0.8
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
    # the arm inside
    arm = bpy.data.meshes.new("arm")
    av, af = [], []
    for k in range(12):
        t = k / 11
        for i in range(16):
            a = math.tau * i / 16
            r = 0.0325 + 0.020 * t
            av.append((r * math.cos(a), -0.01 - t * length, r * math.sin(a)))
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
    s.vertex_group_mass = "pin"
    s.shrink_min = s.shrink_max = -0.115                  # the cloth is this much too large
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
    bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.data.objects.remove(ao)
    o.vertex_groups.clear()
    mod(o, "SMOOTH", factor=0.4, iterations=2)
    # the cuff: a doubled band, its tab and button
    from smith import lathe, box, rod, join, bevel
    c = lathe([(-0.004, r0 - 0.005), (-0.006, r0 - 0.0005), (-0.008, r0 + 0.0008), (-0.038, r0 + 0.0022), (-0.041, r0 + 0.0010), (-0.041, r0 - 0.003)], (0, 0, 0), (0, 1, 0), seg, ring=True)
    tab = box((0, -0.023, r0 * 0.98 + 0.0030), (0.046, 0.024, 0.0030), 0.0009)
    for v in tab.data.vertices:                            # bent round the wrist
        x = v.co.x
        v.co.z -= (r0 - math.sqrt(max(r0 * r0 - x * x, 0))) * 0.98
    btn = lathe([(0, 0.0052), (0.0016, 0.0052), (0.0022, 0.0044)], (0.014, -0.023, r0 * 0.98 + 0.0018), (0.36, 0, 1), 12)
    o = join(o, c, tab, btn)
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
    ribs, slots and inner walls cannot confuse which side is out."""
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
        h = bmesh.ops.convex_hull(bm, input=bm.verts[:], use_existing_faces=False)
        keep = {g for g in h["geom"] if isinstance(g, bmesh.types.BMFace)}
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context="FACES")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces)
        out.append(BVHTree.FromBMesh(bm))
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
TRIGGER = {2: (14, 46, 26)}
GRIPS = {
    "M16": {"solid": ((-0.03, 0.03, -0.10, 0.030, -0.13, -0.008), (-0.03, 0.03, -0.10, 0.10, -0.006, 0.06)), "at": (0.034, 0.000, -0.040), "along": (0.16, 0.90, -0.40), "palm": (-1, 0.15, 0.0), "arm": (0.34, -0.80, -0.50),
            "thumb": ((-0.75, 0.45, 0.35), (-0.50, 0.85, -0.05), (-0.20, 0.95, -0.25)), "fixed": {2: (16, 38, 22)}, "spread": {2: -10}},
    "M249": {"solid": ((-0.03, 0.03, -0.10, 0.030, -0.13, -0.008), (-0.03, 0.03, -0.10, 0.10, -0.006, 0.06)), "at": (0.036, 0.012, -0.040), "along": (0.16, 0.90, -0.40), "palm": (-1, 0.15, 0.0), "arm": (0.34, -0.80, -0.50),
             "thumb": ((-0.75, 0.45, 0.35), (-0.50, 0.85, -0.05), (-0.20, 0.95, -0.25)), "fixed": {2: (16, 38, 22)}, "spread": {2: -8}},
    "M21": {"solid": ((-0.03, 0.03, -0.09, 0.02, -0.10, 0.045),), "at": (0.036, 0.010, -0.022), "along": (0.14, 0.86, -0.50), "palm": (-1, 0.1, 0.05), "arm": (0.34, -0.82, -0.46),
            "thumb": ((-0.72, 0.40, 0.58), (-0.90, 0.42, -0.10), (-0.60, 0.50, -0.60)), "fixed": {2: (22, 42, 24)}, "spread": {2: -8}},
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

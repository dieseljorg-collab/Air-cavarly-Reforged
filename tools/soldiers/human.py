"""The man under the uniform: the MakeHuman base mesh (CC0), shaped by its own targets and posed on the soldiers' rig.

ANNY_DATA points at .../anny/data/mpfb2, which comes with `pip download --no-deps anny` (unzip the wheel); the
MakeHuman data in it is CC0 (LICENSE.md there). Blender's axes, metres: he looks along -y, his left is +x."""
import gzip
import json
import os

import numpy as np

DATA = os.environ.get("ANNY_DATA", "/tmp/mh/x/anny/data/mpfb2")
SPREAD = 38.0            # degrees the arms are held further out than in the rig's rest pose while the clothes are made

# the rig's joints (tools/soldiers/build_soldiers.py BONES), left side
J = {"shoulder": (0.20, 0.02, 1.43), "elbow": (0.25, 0.05, 1.15), "wrist": (0.27, 0.0, 0.89), "knuckle": (0.275, -0.01, 0.80),
     "hip": (0.10, 0.0, 0.95), "knee": (0.11, -0.03, 0.52), "ankle": (0.11, 0.01, 0.10), "ball": (0.11, -0.13, 0.03)}
J = {k: np.array(v, float) for k, v in J.items()}


def bone_of(name):
    """MakeHuman bone -> bone of the soldiers' rig."""
    side = "_L" if name.endswith(".L") else "_R" if name.endswith(".R") else ""
    b = name[:-2] if side else name
    if b.startswith(("finger", "metacarpal", "wrist")):
        return "hand" + side
    if b.startswith("lowerarm"):
        return "forearm" + side
    if b.startswith("upperarm"):
        return "upper_arm" + side
    if b.startswith("upperleg"):
        return "thigh" + side
    if b.startswith("lowerleg"):
        return "shin" + side
    if b.startswith(("foot", "toe")):
        return "foot" + side
    if b.startswith(("clavicle", "shoulder", "breast", "spine01", "spine02")):
        return "chest"
    if b in ("spine03", "spine04"):
        return "spine"
    if b in ("root", "spine05", "pelvis"):
        return "hips"
    if b.startswith("neck"):
        return "neck"
    return "head"


def rot_between(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def about(axis, deg):
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    a = np.radians(deg)
    k = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k


def spread(p, side=1, back=False):
    """Turns a point of the arm between the rig's rest pose and the spread pose."""
    s = J["shoulder"] * (side, 1, 1)
    return (p - s) @ about((0, 1, 0), (SPREAD if back else -SPREAD) * side).T + s


class Human:
    def __init__(self, targets, curl=1.0):
        """targets: {file under targets/ without .target.gz: weight}"""
        v, faces, uv, fuv, group = [], [], [], [], ""
        for line in open(DATA + "/3dobjs/base.obj"):
            t = line.split()
            if not t:
                continue
            if t[0] == "v":
                v.append([float(x) for x in t[1:4]])
            elif t[0] == "vt":
                uv.append([float(x) for x in t[1:3]])
            elif t[0] == "g":
                group = t[1]
            elif t[0] == "f":
                c = [q.split("/") for q in t[1:]]
                faces.append((group, [int(q[0]) - 1 for q in c]))
                fuv.append([int(q[1]) - 1 for q in c])
        v = np.array(v)
        for name, w in targets.items():
            for line in gzip.open("%s/targets/%s.target.gz" % (DATA, name), "rt"):
                t = line.split()
                if len(t) == 4 and not line.startswith("#"):
                    v[int(t[0])] += w * np.array([float(x) for x in t[1:]])
        v = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1) * 0.1
        self.uv, self.faces, self.fuv = np.array(uv), faces, fuv
        groups = json.load(open(DATA + "/mesh_metadata/basemesh_vertex_groups.json"))
        self.index = {k: np.concatenate([np.arange(a, b + 1) for a, b in r]) for k, r in groups.items()}
        body = self.index["body"]
        v[:, 2] -= v[body, 2].min()
        v *= 1.785 / v[body, 2].max()
        self.v = v
        self.joint = lambda n: self.v[self.index["joint-" + n]].mean(0)
        w = json.load(open(DATA + "/rigs/standard/weights.default.json"))["weights"]
        self.mh = {b: np.array(r) for b, r in w.items() if len(r)}
        self._curl(curl)
        self._conform()

    def _blend(self, moves):
        """Linear blend skinning: moves {MakeHuman bone: function of points}."""
        out, tot = np.zeros_like(self.v), np.zeros(len(self.v))
        for b, r in self.mh.items():
            i, w = r[:, 0].astype(int), r[:, 1]
            f = moves(b)
            out[i] += w[:, None] * (f(self.v[i]) if f else self.v[i])
            tot[i] += w
        ok = tot > 1e-4
        self.v = np.where(ok[:, None], out / np.maximum(tot, 1e-4)[:, None], self.v)

    def _curl(self, k):
        """Closes the fingers round a grip."""
        for s, sx in (("l", 1), ("r", -1)):
            S = s.upper()
            for f in range(1, 6):
                chain = [self.joint("%s-finger-%d-%d" % (s, f, j)) for j in range(1, 5)]
                palm = self.joint(s + "-finger-5-1") - self.joint(s + "-finger-2-1")
                along = self.joint(s + "-finger-3-1") - self.joint(s + "-hand")
                axis = palm / np.linalg.norm(palm)
                down = np.cross(along, axis)                 # out of the palm or the back of the hand
                inward = self.joint(s + "-finger-1-3") - self.joint(s + "-finger-2-1")
                sign = 1 if np.cross(axis, along) @ inward > 0 else -1
                bend = (48, 62, 38)
                if f == 2:
                    bend = (40, 50, 30)
                if f == 1:                                   # the thumb lies over them
                    bend = (14, 26, 30)
                    axis = about(along, 60 * sign * sx) @ axis
                m, t = np.eye(3), np.zeros(3)
                acts = {}
                for j in range(3):
                    r = about(axis, bend[j] * sign * k)
                    p = m @ chain[j] + t
                    m = about(axis, 0) @ r @ m
                    t = p - m @ chain[j]
                    acts["finger%d-%d.%s" % (f, j + 1, S)] = (m.copy(), t.copy())
                self._blend(lambda b: (lambda p, a=acts[b]: p @ a[0].T + a[1]) if b in acts else None)

    def _conform(self):
        """Moves his joints onto the rig's, arms held out by SPREAD."""
        hip = (self.joint("l-upper-leg") + self.joint("r-upper-leg")) / 2
        neck = self.joint("neck")
        seg = {}
        for s, sx in (("l", 1), ("r", -1)):
            m = np.array((sx, 1, 1))
            to = {k: q * m for k, q in J.items()}
            arm = [spread(to[k], sx) for k in ("shoulder", "elbow", "wrist", "knuckle")]
            fr = [self.joint(s + "-" + n) for n in ("shoulder", "elbow", "hand", "finger-3-1")]
            leg = [to[k] for k in ("hip", "knee", "ankle", "ball")]
            fl = [self.joint(s + "-" + n) for n in ("upper-leg", "knee", "ankle", "foot-1")]
            S = "_" + s.upper()
            for n, a, b, c, d in (("upper_arm", fr[0], fr[1], arm[0], arm[1]), ("forearm", fr[1], fr[2], arm[1], arm[2]),
                                  ("hand", fr[2], fr[3], arm[2], arm[3]), ("thigh", fl[0], fl[1], leg[0], leg[1]),
                                  ("shin", fl[1], fl[2], leg[1], leg[2])):
                seg[n + S] = self._segment(a, b, c, d, n == "hand")
            foot = np.array(leg[2]) - fl[2]
            seg["foot" + S] = lambda p, o=fl[2], n=leg[2]: (p - o) @ about((0, 0, 1), -6 * np.sign(n[0])).T * (1, 1, n[2] / o[2]) + n
        # trunk: hips to neck stretched to the rig's heights, the shoulders' width with it
        z0, z1 = hip[2], neck[2]
        ys = self.joint("l-shoulder")[1]
        wide = J["shoulder"][0] / self.joint("l-shoulder")[0]

        def trunk(p):
            q = p.copy()
            k = np.clip((p[:, 2] - z0) / (z1 - z0), 0, None)
            q[:, 2] = J["hip"][2] + k * (1.475 - J["hip"][2])
            up = np.clip(k * 1.3 - 0.3, 0, 1)
            q[:, 0] *= 1 + (wide - 1) * up
            q[:, 1] += -hip[1] * (1 - up) + (0.02 - ys) * up
            return q
        top = trunk(neck[None])[0] - neck + (0, 0, 0.035)        # the rig's neck is longer than his
        for b in ("hips", "spine", "chest"):
            seg[b] = trunk
        seg["neck"] = seg["head"] = lambda p: p + top + (0, 0.0, 0.0)
        self._blend(lambda b: seg[bone_of(b)])
        # what has no weights of its own (eyes) sits in the head
        for k in ("helper-l-eye", "helper-r-eye"):
            i = self.index[k]
            if np.abs(self.v[i] - 0).max() and not any(np.isin(i, r[:, 0]).any() for r in self.mh.values()):
                self.v[i] += top

    @staticmethod
    def _segment(a, b, c, d, rigid):
        r = rot_between(b - a, d - c)
        k = 1.0 if rigid else np.linalg.norm(d - c) / np.linalg.norm(b - a)
        u = (d - c) / np.linalg.norm(d - c)

        def f(p):
            q = (p - a) @ r.T
            return c + q + np.outer(q @ u, u) * (k - 1)
        return f

    def weights(self):
        """{rig bone: (indices, weights)} over all vertices, summed."""
        out = {}
        for b, r in self.mh.items():
            w = out.setdefault(bone_of(b), np.zeros(len(self.v)))
            np.add.at(w, r[:, 0].astype(int), r[:, 1])
        return out


YOUNG = {"macrodetails/caucasian-male-young": 1.0, "macrodetails/universal-male-young-averagemuscle-averageweight": 1.0}

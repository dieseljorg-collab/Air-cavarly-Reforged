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


# a fit soldier, not MakeHuman's average young man
SOLDIER = {"macrodetails/caucasian-male-young": 1.0, "macrodetails/universal-male-young-maxmuscle-averageweight": 1.0}
STOCKY = np.array((1.06, 0.95, 1.14))                      # broader and thicker than his, and a little shorter


PRESS = 0.008                                              # how far a palm gives way, in metres


class Man(human.Human):
    def _curl(self, k):
        pass

    def _conform(self):
        pass


class Hand:
    """His right hand in its own axes: x to the index finger's side, y along the fingers, z out of the palm; the middle
    finger's knuckle in the middle."""

    def __init__(self):
        h = Man(SOLDIER)
        J = lambda f, j: h.joint("r-finger-%d-%d" % (f, j))
        wrist = h.joint("r-hand")
        a = unit(J(3, 1) - wrist)
        i = J(2, 1) - J(5, 1)
        i = unit(i - a * (i @ a))
        n = np.cross(i, a)
        self.to = np.stack([i, a, n])                     # world -> hand
        o = J(3, 1)
        pos = (h.v - o) @ self.to.T * STOCKY
        body = np.zeros(len(h.v), bool)
        body[h.index["body"]] = True
        faces, fuv = [], []
        for (_, f), t in zip(h.faces, h.fuv):
            if body[f[0]] and h.v[f].mean(0)[0] * h.joint("r-hand")[0] > 0:
                c = pos[f].mean(0)
                if c[1] > ((wrist - o) @ self.to.T * STOCKY)[1] - 0.030 and np.linalg.norm(c) < 0.25:
                    faces.append(f)
                    fuv.append(t)
        used = np.unique(np.concatenate(faces))
        back = {int(k): j for j, k in enumerate(used)}
        self.v = pos[used]
        self.faces = [[back[k] for k in f] for f in faces]
        self.wrist = (wrist - o) @ self.to.T * STOCKY
        self.joints = {f: [(J(f, j) - o) @ self.to.T * STOCKY for j in range(1, 5)] for f in range(1, 6)}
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

    def grip(self, gun, at, along, palm, arm, thumb, pull=None, trigger=None, thumb_at=None, wrap=None, elbow=None, touch=None, ease=1.0, seed=1, rounds=260):
        """Closes the hand round the gun: everything at once (where the palm lies, how each finger and the thumb bend) is
        varied until skin and weapon touch and nothing goes in. gun: solids(); at: the middle knuckle to begin with; along,
        palm: directions of hand and palm; arm: from the wrist to the elbow; thumb: three directions; pull: where the pad of
        the index finger rests on the trigger; trigger: its blade, top and bottom, which must not stand in the finger; thumb_at: where about the thumb's tip should come to lie;
        wrap: where on the other side of a pistol grip the pads of the three lower fingers come to lie;
        elbow, touch: the last corrections by hand, another way for the arm and a few degrees more or less for a finger's bends; ease: how freely the place may move from where it began."""
        rng = np.random.default_rng(seed)
        z = self.v[:, 2]
        pads = {}
        for k, w in self.w.items():
            i = np.nonzero(w > (0.55 if k != "palm" else 0.85))[0]
            if k != "arm":
                face = self.back[i]
                i = i[face < np.quantile(face, 0.40)] if k != "palm" else i[z[i] > np.quantile(z[i], 0.62)]
                pads[k] = rng.permutation(i)[:14 if k != "palm" else 50]
        a, d = np.meshgrid(np.linspace(0, math.tau, 12, endpoint=False), np.linspace(0.01, 0.34, 9))      # about where the sleeve will be
        rad = 0.046 + 0.030 * np.clip(d / 0.34, 0, 1) ** 0.45
        cuff = np.stack([rad * np.cos(a), -d, rad * np.sin(a)], -1).reshape(-1, 3)

        def some(n):
            """n of the hand's points for what must not go in, then the pads for what has to touch."""
            nonlocal V0, W, where
            skin = np.concatenate([rng.permutation(np.arange(len(self.v)))[:n]] + list(pads.values()))
            where, j = {}, len(skin) - sum(map(len, pads.values()))
            for k, i in pads.items():
                where[k] = np.arange(j, j + len(i))
                j += len(i)
            V0, W = self.v[skin], {k: w[skin][:, None] for k, w in self.w.items()}
        V0 = W = where = None
        some(500)

        def flesh():
            """How deep a point may be pressed in: a palm gives way on a grip, and nobody sees it there."""
            if wrap is None:
                return 0.0012
            return 0.0012 + PRESS * (W["palm"] + sum(W["finger%d-1" % f] for f in (1, 3, 4, 5)))[:, 0] + 0.001 * sum(W["finger%d-2" % f] for f in (3, 4, 5))[:, 0]
        soft = flesh()

        def gaps(p):
            return np.minimum.reduce([(p @ h[:, :3].T + h[:, 3]).max(1) for h in gun])

        def frame(a, n):
            a = unit(a)
            n = unit(np.asarray(n, float) - a * (np.asarray(n, float) @ a))
            return np.stack([np.cross(a, n), a, n])        # hand -> gun (rows are the hand's axes)
        R0, at0 = frame(along, palm), np.asarray(at, float)
        rest = [unit(self.joints[1][k + 1] - self.joints[1][k]) for k in range(3)]
        want = [R0 @ unit(d) for d in thumb]
        want[0] = unit(want[0] + rest[0])                  # the ball of the thumb moves least

        close = {2: -8, 3: -5, 4: -13, 5: -21} if wrap is not None else dict.fromkeys((2, 3, 4, 5), 0)      # a fist draws the splayed fingers together

        def pose(x):
            turn = about(V(0, 0, 1), x[3] * 14) @ about(V(0, 1, 0), x[4] * 14) @ about(V(1, 0, 0), x[5] * 14)
            R = turn.T @ R0
            at = at0 + x[:3] * 0.010
            bends, spread = {}, {}
            for n, f in enumerate((2, 3, 4, 5)):
                q = x[6 + n * 4:10 + n * 4]
                one, two = 42 + 22 * q[0], (52 if wrap is None else 76) + 24 * q[1]
                if pull is None:                           # a forearm lies deeper in the hand than a grip
                    one, two = 36 + 20 * q[0], 26 + 22 * q[1]
                if f == 2 and pull is not None:
                    one, two = 14 + 16 * q[0], 30 + 18 * q[1]
                bends[f] = (one, two, two * np.clip(0.55 + 0.15 * q[2], 0.2, 0.9))
                spread[f] = 4 * q[3] + close[f]
            d = x[22:31].reshape(3, 3) * V(0.16, 0.22, 0.24)[:, None]
            dirs = [unit(w + e) for w, e in zip(want, d)]
            return R, at, bends, spread, dirs

        def chains(bends, spread, dirs):
            c = {f: self.chain(f, bends[f], spread[f]) for f in bends}
            c[1] = self.chain(1, dirs)
            return c

        firm = 2.5

        def cost(x, say=False):
            R, at, bends, spread, dirs = pose(x)
            c = chains(bends, spread, dirs)
            p = np.zeros_like(V0)
            bow = rot_between(V(0, -1, 0), R @ unit(arm))
            for k, w in W.items():
                if k == "arm":
                    p += w * ((V0 - self.wrist) @ bow.T + self.wrist)
                elif k.startswith("finger"):
                    m, t = c[int(k[6])][int(k[8]) - 1]
                    p += w * (V0 @ m.T + t)
                else:
                    p += w * V0
            g = gaps(p @ R + at)
            deep = np.maximum(-g - soft, 0)
            cloth = np.maximum(-gaps((cuff @ bow.T + self.wrist) @ R + at), 0)
            e = {"in": 80 * deep.mean() + firm * deep.max() + 40 * cloth.mean()}
            far = lambda k: np.mean(np.sort(np.clip(g[where[k]], 0, 0.06))[:len(where[k]) * 2 // 3])
            e["palm"] = 1.0 * far("palm")
            e["lie"] = sum(w * far("finger%d-%d" % (f, k)) for f in (3, 4, 5) + ((2,) if pull is None else ()) for k, w in ((1, 0.4), (2, 1.1), (3, 1.7)))
            e["thumb"] = 0.5 * far("finger1-2") + 1.0 * far("finger1-3")
            if pull is not None:
                e["pull"] = 3.0 * max(np.linalg.norm((p[where["finger2-3"]] @ R + at).mean(0) - pull) - (0.004 if wrap is not None else 0), 0)
            if wrap is not None:
                e["wrap"] = sum(w * max(np.linalg.norm((p[where["finger%d-3" % f]] @ R + at).mean(0) - q) - 0.008, 0) for f, w, q in zip((3, 4, 5), (0.9, 0.9, 0.5), np.array(wrap)))
            if trigger is not None:
                blade = (np.linspace(trigger[0], trigger[1], 7) - at) @ R.T
                j, near = self.joints[2], 0.0
                for k in range(3):
                    m, t = c[2][k]
                    a, b = m @ j[k] + t, m @ j[k + 1] + t
                    u = np.clip((blade - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
                    near = max(near, (0.0122 - np.linalg.norm(blade - a - u[:, None] * (b - a), axis=1)).max())
                e["trigger"] = 6.0 * near
            if thumb_at is not None:
                e["thumb_at"] = 0.8 * max(np.linalg.norm((p[where["finger1-3"]] @ R + at).mean(0) - thumb_at) - 0.012, 0)
            lim = 0.0
            for f, (a, b, d) in bends.items():
                lim += max(-8 - a, 0) + max(a - 88, 0) + max(4 - b, 0) + max(b - 108, 0) + max(abs(spread[f] - close[f]) - 9, 0)
            for f in (4, 5):                               # neighbours bend alike
                lim += sum(0.25 * max(abs(bends[f][k] - bends[f - 1][k]) - 14, 0) for k in range(2))
            if pull is None:
                lim += sum(0.5 * max(abs(bends[2][k] - bends[3][k]) - 8, 0) for k in range(2))
            lim += 30 * max(0.82 - dirs[0] @ rest[0], 0) + 30 * max(0.62 - dirs[1] @ dirs[0], 0) + 30 * max(0.55 - dirs[2] @ dirs[1], 0)
            back = R @ unit(arm)
            lim += 60 * max(0.80 + back[1], 0)             # the wrist's own bend
            e["limits"] = 0.0016 * lim
            # the fingers beside one another, not in one another
            mid = {}
            for f in range(1, 6):
                j = self.joints[f]
                q = [c[f][k][0] @ j[k] + c[f][k][1] for k in range(3)] + [c[f][2][0] @ j[3] + c[f][2][1]]
                mid[f] = np.array([q[1], (q[1] + q[2]) / 2, q[2], (q[2] + q[3]) / 2, q[3]])
            clash = 0.0
            for f, h in ((2, 3), (3, 4), (4, 5), (1, 2), (1, 3)):
                d = np.linalg.norm(mid[f][:, None] - mid[h][None], axis=2).min()
                clash += max((0.0165 if h < 5 else 0.0150) - d, 0)
            e["clash"] = 2.5 * clash + (0.06 if wrap is None else 0.3) * sum(np.maximum(np.linalg.norm(mid[f][1:4] - mid[f + 1][1:4], axis=1) - (0.0205 if wrap is None else 0.0190), 0).mean() for f in ((3, 4) if pull is not None else (2, 3, 4)))
            e["ease"] = 0.00035 / ease * float(x[:6] @ x[:6]) + 0.00006 * float(x[6:] @ x[6:]) + (0.0015 * float(x[3:6] @ x[3:6]) if wrap is not None else 0)
            return e if say else sum(e.values())
        # evolution with a learned covariance (CMA-ES), a few times over, the best of them
        n, best = 31, None
        for start in range(5):
            if start == 4:                                 # the best one once more with every point of the skin, and stricter
                some(len(self.v))
                soft = flesh()
                firm, best = 14.0, (1e9, best[1])
            lam, mu = 24, 12
            w = np.log(mu + 0.5) - np.log(np.arange(1, mu + 1))
            w /= w.sum()
            me = 1 / (w ** 2).sum()
            cs, ds = (me + 2) / (n + me + 5), 1 + (me + 2) / (n + me + 5)
            cc, c1 = (4 + me / n) / (n + 4 + 2 * me / n), 2 / ((n + 1.3) ** 2 + me)
            cm = min(1 - c1, 2 * (me - 2 + 1 / me) / ((n + 2) ** 2 + me))
            chi = math.sqrt(n) * (1 - 1 / (4 * n) + 1 / (21 * n * n))
            m, s, C, ps, pc = rng.normal(0, 0.25, n) * (start > 0) if start < 4 else best[1], 0.5 if start < 4 else 0.12, np.eye(n), np.zeros(n), np.zeros(n)
            for it in range(rounds):
                if it % 4 == 0:
                    D, B = np.linalg.eigh((C + C.T) / 2)
                    D = np.sqrt(np.maximum(D, 1e-12))
                y = (rng.normal(size=(lam, n)) * D) @ B.T
                xs = m + s * y
                f = np.array([cost(x) for x in xs])
                o = np.argsort(f)[:mu]
                if best is None or f[o[0]] < best[0]:
                    best = (f[o[0]], xs[o[0]])
                yw = w @ y[o]
                m = m + s * yw
                ps = (1 - cs) * ps + math.sqrt(cs * (2 - cs) * me) * (B @ ((B.T @ yw) / D))
                hs = np.linalg.norm(ps) < (1.4 + 2 / (n + 1)) * chi * math.sqrt(1 - (1 - cs) ** (2 * (it + 1)))
                pc = (1 - cc) * pc + hs * math.sqrt(cc * (2 - cc) * me) * yw
                C = (1 - c1 - cm) * C + c1 * np.outer(pc, pc) + cm * (y[o].T * w) @ y[o]
                s *= math.exp(cs / ds * (np.linalg.norm(ps) / chi - 1))
        x = best[1]
        R, at, bends, spread, dirs = pose(x)
        arm = elbow or arm
        for f, more in (touch or {}).items():
            bends[f] = tuple(a + b for a, b in zip(bends[f], more))
        v = self.skin(chains(bends, spread, dirs), rot_between(V(0, -1, 0), R @ unit(arm))) @ R + at      # with the wrist's own bend
        g = gaps(v)
        pressed = PRESS * (self.w["palm"] + sum(self.w["finger%d-1" % f] for f in (1, 3, 4, 5))) if wrap is not None else 0
        i = int(np.argmin(g + pressed))
        print("   deepest: %.1f mm at" % (-1000 * g[i]), np.round(v[i], 3), max(self.w, key=lambda k: self.w[k][i]))
        print("   knuckle at", np.round(at, 3), "score %.4f" % best[0], {k: round(float(q), 4) for k, q in cost(x, True).items()}, {f: [int(q) for q in b] for f, b in bends.items()})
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


def sleeve(length=0.44, r0=0.041, r1=0.078, seg=26, rows=44):
    """A rolled-down sleeve along -y from the wrist (0, 0, 0): a tube too long for its arm, left to crumple in the cloth
    simulation between cuff and elbow, then the cuff with its tab."""
    vs, fs = [], []
    for k in range(rows):
        t = k / (rows - 1)
        y = -0.030 - t * (length - 0.030) * 1.13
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
    g.add(list(range(seg * 3)) + list(range(seg * (rows - 1), seg * rows)), 1.0, "REPLACE")
    o.shape_key_add(name="Basis")
    push = o.shape_key_add(name="push")                    # its ends are pushed together, and it has to fold
    for i, v in enumerate(push.data):
        v.co.y = -0.030 + (v.co.y + 0.030) / 1.13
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
            r = 0.0370 + 0.030 * (1 - math.exp(-5.0 * t))   # a strong forearm swells soon after the wrist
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
    "M16": {"solid": ((-0.005, 0.005, 0.036, 0.047, -0.029, -0.010), (-0.03, 0.03, -0.10, 0.030, -0.034, -0.008), (-0.03, 0.03, -0.10, 0.030, -0.043, -0.034), (-0.03, 0.03, -0.10, 0.030, -0.052, -0.043), (-0.03, 0.03, -0.10, 0.030, -0.066, -0.052), (-0.03, 0.03, -0.10, 0.030, -0.13, -0.066), (-0.03, 0.03, -0.035, 0.10, -0.006, 0.012), (-0.03, 0.03, 0.022, 0.09, -0.05, -0.030), (-0.03, 0.03, -0.085, -0.04, -0.03, 0.03), (-0.03, 0.03, -0.16, -0.08, -0.06, 0.03)),
            "at": (0.038, 0.008, -0.056), "wrap": ((-0.018, -0.008, -0.052), (-0.018, -0.016, -0.070), (-0.018, -0.027, -0.088)), "ease": 1.0, "along": (0.36, 0.82, -0.44), "palm": (-0.9, 0.42, 0.0), "arm": (0.20, -0.84, -0.50),
            "thumb": ((-0.75, 0.45, 0.35), (-0.50, 0.85, -0.05), (-0.20, 0.95, -0.25)), "pull": (0.000, 0.046, -0.021), "trigger": ((0, 0.043, -0.010), (0, 0.044, -0.029)), "thumb_at": (-0.024, 0.010, -0.030)},
    "M249": {"solid": ((-0.005, 0.005, 0.036, 0.053, -0.034, -0.006), (-0.03, 0.03, -0.10, 0.030, -0.13, -0.008), (-0.03, 0.03, -0.035, 0.10, -0.006, 0.06), (-0.03, 0.03, 0.022, 0.09, -0.05, -0.036), (-0.03, 0.03, -0.16, -0.04, -0.06, 0.08)),
             "at": (0.041, 0.022, -0.056), "wrap": ((-0.020, 0.004, -0.056), (-0.020, -0.003, -0.074), (-0.020, -0.010, -0.092)), "ease": 0.2, "along": (0.36, 0.82, -0.44), "palm": (-0.9, 0.42, 0.0), "arm": (0.20, -0.84, -0.50),
             "thumb": ((-0.75, 0.45, 0.35), (-0.50, 0.85, -0.05), (-0.20, 0.95, -0.25)), "pull": (0.000, 0.0518, -0.024), "trigger": ((0, 0.046, -0.008), (0, 0.051, -0.033)), "thumb_at": (-0.025, 0.016, -0.030)},
    "M21": {"solid": ((-0.005, 0.005, 0.036, 0.054, -0.036, -0.012), (-0.04, 0.04, -0.20, -0.10, -0.12, 0.045), (-0.04, 0.04, -0.10, -0.066, -0.12, 0.045), (-0.04, 0.04, -0.066, -0.045, -0.12, 0.045), (-0.04, 0.04, -0.045, -0.025, -0.12, 0.030), (-0.04, 0.04, -0.025, -0.005, -0.12, 0.045),
                      (-0.04, 0.04, -0.005, 0.015, -0.12, 0.045), (-0.04, 0.04, 0.015, 0.12, -0.011, 0.045), (-0.04, 0.04, 0.012, 0.075, -0.06, -0.037), (-0.021, 0.021, -0.023, 0.05, 0.035, 0.067)),
            "at": (0.036, -0.012, -0.020), "along": (0.26, 0.80, -0.54), "palm": (-0.95, 0.28, -0.05), "arm": (0.28, -0.84, -0.46), "ease": 1.5,
            "thumb": ((-0.60, 0.40, 0.65), (-0.90, 0.40, 0.10), (-0.60, 0.60, -0.50)), "pull": (0.000, 0.049, -0.027), "trigger": ((0, 0.043, -0.012), (0, 0.052, -0.037)), "thumb_at": (-0.026, -0.024, 0.004)},
}
GRIPS["CAR15"] = dict(GRIPS["M16"])                       # the older grip, without the ridge between the fingers
GRIPS["M16"].update(at=(0.040, 0.009, -0.051), seed=5, elbow=(0.24, -0.77, -0.60), touch={3: (-2, -3, 0)}, hang=(0.003, 0, -0.004))
HOLDS = {
    "M16": {"solid": ((-0.05, 0.05, 0.22, 0.42, -0.02, 0.1),), "at": (-0.031, 0.315, -0.032), "along": (-0.90, 0.42, 0.10), "palm": (0.10, 0, 1), "arm": (0.50, -0.66, -0.56),
            "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
    "M203": {"solid": ((-0.05, 0.05, 0.26, 0.45, -0.06, 0.1),), "at": (-0.031, 0.315, -0.080), "along": (-0.90, 0.42, 0.10), "palm": (0.10, 0, 1), "arm": (0.50, -0.66, -0.56),
             "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
    "CAR15": {"solid": ((-0.05, 0.05, 0.10, 0.19, 0.0, 0.1), (-0.05, 0.05, 0.19, 0.33, -0.02, 0.1), (-0.05, 0.05, 0.325, 0.36, -0.06, 0.1)), "at": (-0.031, 0.252, -0.030), "along": (-0.90, 0.42, 0.10), "palm": (0.10, 0, 1), "arm": (0.50, -0.66, -0.56),
              "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
    "M249": {"solid": ((-0.05, 0.05, 0.2, 0.36, -0.05, 0.1), (-0.06, 0.06, 0.08, 0.205, -0.13, 0.0)), "at": (-0.031, 0.290, -0.055), "along": (-0.90, 0.42, 0.10), "palm": (0.10, 0, 1), "arm": (0.50, -0.66, -0.56),
             "thumb": ((0.45, 0.60, 0.66), (0.0, 0.70, 0.72), (-0.05, 0.62, 0.78))},
    "M21": {"solid": ((-0.05, 0.05, 0.2, 0.42, -0.05, 0.1),), "at": (-0.031, 0.300, -0.040), "along": (-0.90, 0.42, 0.10), "palm": (0.10, 0, 1), "arm": (0.50, -0.66, -0.56),
            "thumb": ((0.45, 0.62, 0.64), (-0.10, 0.72, 0.70), (-0.34, 0.66, 0.66))},
}


def hold(hand, master, gun_obs, key, left, name):
    """The posed hand with its sleeve, one object."""
    spec = dict((HOLDS if left else GRIPS)[key])
    hang = V(*spec.pop("hang", (0, 0, 0)))                 # a loose cuff hangs a little lower than the wrist
    v, wrist, arm, R = hand.grip(solids(gun_obs, spec.pop('solid'), left), **spec)
    h = hand.mesh(v, name)
    s = set_sleeve(master, wrist + hang, arm, (0.3, 0, 1), name + "_sleeve")
    return (flip(h), flip(s)) if left else (h, s)

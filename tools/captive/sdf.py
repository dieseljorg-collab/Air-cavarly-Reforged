"""Soft shapes for people: primitives joined smoothly, each with a colour, turned into a mesh with colours and
contact shade per vertex. Blender's axes, metres: x to his left, -y the way he looks, z up."""
import numpy as np
from skimage.measure import marching_cubes


def _v(a):
    return np.asarray(a, np.float32)


def noise(p, seed=0):
    """Smooth noise, -1..1, about one bump a unit."""
    r = np.random.default_rng(seed)
    out = np.zeros(p.shape[:-1], np.float32)
    for _ in range(7):
        d = r.normal(size=3)
        d /= np.linalg.norm(d)
        out += np.sin(p @ _v(d * r.uniform(3.5, 7.5)) + r.uniform(0, 6.28))
    return out / 4.0


class Shape:
    """What is added first is the base; k: how softly the next part melts into what is there."""

    def __init__(self):
        self.parts = []
        self.warp = None                 # (p) -> metres added to the distance

    def _add(self, f, lo, hi, colour, k, cut=False, paint=False):
        self.parts.append((f, _v(lo), _v(hi), _v(colour) if colour is not None else None, k, cut, paint))
        return self

    def ball(self, c, r, colour, k=0.01, rot=None, **kw):
        c, r = _v(c), _v(np.broadcast_to(r, 3))
        m = _v(rot if rot is not None else np.eye(3))

        def f(p):
            q = (p - c) @ m
            a = np.linalg.norm(q / r, axis=-1)
            b = np.linalg.norm(q / (r * r), axis=-1)
            return a * (a - 1.0) / np.maximum(b, 1e-6)
        e = float(r.max())
        return self._add(f, c - e, c + e, colour, k, **kw)

    def rod(self, a, b, ra, rb, colour, k=0.01, **kw):
        a, b = _v(a), _v(b)

        def f(p):
            ab = b - a
            t = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
            return np.linalg.norm(p - a - t[..., None] * ab, axis=-1) - (ra + (rb - ra) * t)
        e = max(ra, rb)
        return self._add(f, np.minimum(a, b) - e, np.maximum(a, b) + e, colour, k, **kw)

    def box(self, c, h, r, colour, k=0.004, rot=None, **kw):
        c, h = _v(c), _v(h)
        m = _v(rot if rot is not None else np.eye(3))

        def f(p):
            q = np.abs((p - c) @ m) - (h - r)
            return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
        e = float(np.linalg.norm(h))
        return self._add(f, c - e, c + e, colour, k, **kw)

    def func(self, f, lo, hi, colour, k=0.004, **kw):
        return self._add(f, lo, hi, colour, k, **kw)

    def eval(self, p, colours=False):
        d = np.full(p.shape[:-1], 9.0, np.float32)
        col = np.zeros(p.shape, np.float32) if colours else None
        near = np.full(p.shape[:-1], 9.0, np.float32)
        for f, lo, hi, colour, k, cut, paint in self.parts:
            e = f(p).astype(np.float32)
            if paint:                    # only a colour on what is there
                if colours:
                    col[e < 0] = colour
                continue
            if cut:
                h = np.clip(0.5 - 0.5 * (d + e) / max(k, 1e-5), 0, 1)
                if colours and colour is not None:
                    col[(-e > d - 0.0006)] = colour
                d = d * (1 - h) - e * h + k * h * (1 - h)
                continue
            if colours:
                on = e < near
                col[on] = colour
            near = np.minimum(near, e)
            h = np.clip(0.5 + 0.5 * (d - e) / max(k, 1e-5), 0, 1)
            d = d * (1 - h) + e * h - k * h * (1 - h)
        if self.warp:
            d = d + self.warp(p)
        return (d, col) if colours else d

    def mesh(self, step):
        """(vertices, triangles, colours 0..1 with the contact shade in them)."""
        solid = [q for q in self.parts if not q[5] and not q[6]]
        lo = np.min([q[1] for q in solid], 0) - 4 * step
        hi = np.max([q[2] for q in solid], 0) + 4 * step
        ax = [np.arange(lo[i], hi[i] + step, step, np.float32) for i in range(3)]
        vol = np.empty([len(a) for a in ax], np.float32)
        yy, zz = np.meshgrid(ax[1], ax[2], indexing="ij")
        for i in range(0, len(ax[0]), 16):
            xs = ax[0][i:i + 16]
            g = np.empty((len(xs),) + yy.shape + (3,), np.float32)
            g[..., 0], g[..., 1], g[..., 2] = xs[:, None, None], yy, zz
            vol[i:i + 16] = self.eval(g)
        v, t, _, _ = marching_cubes(vol, 0.0, spacing=(step,) * 3)
        v = (v + lo).astype(np.float32)
        return v, t.copy()

    def colours(self, v):
        d, c = self.eval(v, True)
        e = 0.002
        n = np.stack([self.eval(v + _v(o) * e) - self.eval(v - _v(o) * e) for o in np.eye(3)], -1)
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        shade = np.ones(len(v), np.float32)
        for reach, much in ((0.008, 0.35), (0.025, 0.35), (0.07, 0.3)):
            shade *= 1 - much * (1 - np.clip(self.eval(v + n * reach) / reach, 0, 1))
        return c, shade

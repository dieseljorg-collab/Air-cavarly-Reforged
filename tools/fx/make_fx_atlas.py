#!/usr/bin/env python3
"""Draws textures/fx/fx_atlas.png: the sixteen pictures all smoke, fire, flash and dust in the game is made of
(scripts/fx/fx.gd names them). Own work, no photos.

Smoke and dirt are little clouds built in three dimensions (balls upon balls, roughened with noise) with the sunlight
worked out through them: R = lit from the right, G = lit from above, B = lit from the left, A = how thick. The
shader mixes the three by where the sun is. Flames, flashes and sparks hold their heat in RGB.

  python3 tools/fx/make_fx_atlas.py            (needs numpy and pillow, about a minute)
"""
import os
import sys
import numpy as np
from PIL import Image

N = 256                       # a cell
GRID = 4
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "textures", "fx", "fx_atlas.png")
rng = np.random.default_rng(1988)


def noise(shape, power, lo=2.0, wrap_only=None):
    """Smooth random field with a power-law spectrum, about -1..1, seamless at the edges."""
    f = np.fft.rfftn(rng.standard_normal(shape))
    k = np.zeros(f.shape)
    for ax, n in enumerate(shape):
        q = np.fft.rfftfreq(n) * n if ax == len(shape) - 1 else np.fft.fftfreq(n) * n
        sh = [1] * len(shape)
        sh[ax] = len(q)
        k = k + (q * (max(shape) / n)).reshape(sh) ** 2
    k = np.sqrt(k)
    amp = np.where(k < lo, 0.0, np.maximum(k, 1e-6) ** (-power))
    g = np.fft.irfftn(f * amp, s=shape, axes=range(len(shape)))
    return g / (g.std() * 2.2)


def axes(m, d):
    x = (np.arange(m) + 0.5) / m * 2 - 1
    z = (np.arange(d) + 0.5) / d * 2 - 1
    return x, z


def balls(m, d, count, spread, size, shells=2, squash=(1, 1, 1)):
    """Distance-like field of a heap of balls with smaller balls on them (cauliflower). > 0 inside."""
    x, z = axes(m, d)
    field = np.full((m, m, d), -1.0, np.float32)
    todo = []
    for _ in range(count):
        v = rng.standard_normal(3)
        v = v / np.linalg.norm(v) * rng.random() ** 0.5 * spread * np.array(squash)
        todo.append((v, size * rng.uniform(0.7, 1.15), 0))
    i = 0
    while i < len(todo):
        c, r, lvl = todo[i]
        i += 1
        if lvl < shells:
            for _ in range(11):
                v = rng.standard_normal(3)
                v /= np.linalg.norm(v)
                todo.append((c + v * r * 0.86, r * rng.uniform(0.28, 0.5), lvl + 1))
        lo = lambda a, p: np.searchsorted(a, p - r - 0.16)
        hi = lambda a, p: np.searchsorted(a, p + r + 0.16)
        sx, sy, sz = slice(lo(x, c[0]), hi(x, c[0])), slice(lo(x, c[1]), hi(x, c[1])), slice(lo(z, c[2]), hi(z, c[2]))
        X, Y, Z = np.meshgrid(x[sx] - c[0], x[sy] - c[1], z[sz] - c[2], indexing="ij")
        if X.size == 0:
            continue
        s = r - np.sqrt(X * X + Y * Y + Z * Z)
        field[sx, sy, sz] = np.maximum(field[sx, sy, sz], s)
    return field


def light(rho, k, sh):
    """Cloud density (x, y up, z towards us) -> RGBA picture with row 0 at the top."""
    m, _, d = rho.shape
    step = 2.0 / m
    stepz = 2.0 / d
    def through(axis, rev, st):
        r = np.flip(rho, axis) if rev else rho
        c = np.cumsum(r, axis) * st
        return np.flip(c, axis) if rev else c
    T_eye = np.exp(-k * through(2, True, stepz))
    w = T_eye * (1 - np.exp(-k * rho * stepz))
    alpha = w.sum(2)
    front = through(2, True, stepz)
    chan = []
    for ax, rev in ((0, True), (1, True), (0, False)):     # from the right, from above, from the left
        od = through(ax, rev, step) * 0.75 + front * 0.25
        lit = 0.62 * np.exp(-sh * od) + 0.38 * np.exp(-sh * 0.22 * od)
        chan.append((w * lit).sum(2) / np.maximum(alpha, 1e-4))
    im = np.stack(chan + [alpha], -1)
    return np.transpose(im, (1, 0, 2))[::-1]


def edge(im, r0=0.86, r1=0.985):
    """Nothing may touch the rim of its cell."""
    n = im.shape[0]
    y, x = np.mgrid[0:n, 0:n]
    r = np.hypot((x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1)
    t = np.clip((r - r0) / (r1 - r0), 0, 1)
    im[..., 3] *= 1 - t * t * (3 - 2 * t)
    return im


def fill(im):
    """Colour where there is no smoke: the neighbours', so nothing dark bleeds in."""
    a = im[..., 3:4]
    c = im[..., :3] * a
    f = np.fft.fftfreq(im.shape[0])
    g = np.exp(-((f[:, None] ** 2 + f[None, :] ** 2) * (2 * np.pi * 6) ** 2) / 2)[..., None]
    bl = lambda q: np.real(np.fft.ifft2(np.fft.fft2(q, axes=(0, 1)) * g, axes=(0, 1)))
    b = bl(c) / np.maximum(bl(a), 2e-3)
    t = np.clip(a * 12, 0, 1)
    im[..., :3] = np.clip(im[..., :3] * t + b * (1 - t), 0, 1)
    return im


def norm(im, lo=0.05, hi=1.0):
    """The brightest lit spots white, the deepest shade at `lo`."""
    a = im[..., 3] > 0.25
    v = im[..., :3][a]
    p, q = np.percentile(v, 2), np.percentile(v, 99.5)
    im[..., :3] = np.clip((im[..., :3] - p) / (q - p), 0, 1.0) * (hi - lo) + lo
    return im


def puff(count, spread, size, rough, soft, k, sh, squash=(1, 1, 1), holes=0.0):
    d = 128
    f = balls(N, d, count, spread, size, 2, squash)
    f = f + rough * noise((N, N, d), 1.75, 3.0)
    rho = np.clip(f / soft, 0, 1)
    if holes > 0:
        rho = rho * np.clip(0.6 + holes * noise((N, N, d), 2.2, 2.0), 0, 1)
    return fill(edge(norm(light(rho, k, sh), 0.16)))


def wisp(lo, thr):
    """Torn, thin smoke."""
    d = 128
    x, z = axes(N, d)
    X, Y, Z = np.meshgrid(x, x, z, indexing="ij")
    r = np.sqrt(X ** 2 + Y ** 2 + (Z * 1.3) ** 2)
    n = noise((N, N, d), 1.9, lo)
    rho = np.clip(n * 0.9 + thr - r * 1.15, 0, 1)
    return fill(edge(norm(light(rho, 5.0, 2.2), 0.35)))


def trail():
    """A length of smoke trail, seamless from left to right, soft at the top and bottom."""
    d = 128
    x, z = axes(N, d)
    X, Y, Z = np.meshgrid(x, x, z, indexing="ij")
    n = noise((N, N, d), 1.75, 2.0)
    wob = noise((N,), 2.0, 1.0) * 0.07
    r = np.sqrt((Y - wob[:, None, None]) ** 2 + (Z * 0.95) ** 2)
    rho = np.clip((0.60 - r + 0.24 * n) / 0.3, 0, 1)
    im = light(rho, 7.0, 3.0)
    # light along the trail: none of the left-right shading may show at the joints
    side = im[..., [0, 2]].mean(-1)
    im[..., 0] = im[..., 2] = side
    im = norm(im, 0.3)
    y = np.abs((np.arange(N) + 0.5) / N * 2 - 1)
    im[..., 3] *= (1 - np.clip((y - 0.84) / 0.14, 0, 1))[:, None]
    return im


def fountain():
    """Earth thrown up: clods and streaks fanning out from the bottom middle."""
    d = 96
    x, z = axes(N, d)
    X, Y, Z = np.meshgrid(x, x, z, indexing="ij")
    f = np.full((N, N, d), -1.0, np.float32)
    for _ in range(64):
        a = rng.normal(0, 0.36)
        b = rng.normal(0, 0.3)
        v = np.array([np.sin(a), np.cos(a) * np.cos(b), np.sin(b) * 0.6])
        L = rng.uniform(0.7, 1.72) * np.exp(-1.1 * a * a)
        p = X * v[0] + (Y + 0.95) * v[1] + Z * v[2]
        q = np.sqrt(np.maximum((X ** 2 + (Y + 0.95) ** 2 + Z ** 2) - p * p, 0))
        t = np.clip(p / L, 0, 1)
        rad = 0.018 + 0.075 * t ** 0.8 * (1 - t) ** 0.35 * rng.uniform(0.6, 1.4)
        f = np.maximum(f, np.where((p > 0) & (p < L), rad - q, -1))
    f += 0.05 * noise((N, N, d), 1.4, 5.0)
    base = 0.34 - np.sqrt((X * 0.85) ** 2 + ((Y + 0.86) * 1.1) ** 2 + Z ** 2) + 0.1 * noise((N, N, d), 1.7, 3.0)
    rho = np.clip(np.maximum(f, base) / 0.035, 0, 1)
    im = norm(light(rho, 9.0, 3.0), 0.2)
    clod = np.zeros((N, N))
    yy, xx = np.mgrid[0:N, 0:N]
    for _ in range(150):                                    # loose clods
        a = rng.normal(0, 0.42)
        L = rng.uniform(0.6, 1.85) * np.exp(-0.8 * a * a)
        cx, cy = (np.sin(a) * L + 1) / 2 * N, (1 - (np.cos(a) * L - 0.95 + 1) / 2) * N
        clod = np.maximum(clod, np.clip(rng.uniform(0.8, 3.0) - np.hypot(xx - cx, yy - cy), 0, 1))
    im = fill(im)
    im[..., :3] = im[..., :3] * (1 - clod[..., None]) + 0.45 * clod[..., None]
    im[..., 3] = np.maximum(im[..., 3], clod)
    y, x = np.mgrid[0:N, 0:N] / (N - 1) * 2 - 1
    e = np.maximum(np.abs(x), np.abs(y))
    im[..., 3] *= 1 - np.clip((e - 0.9) / 0.08, 0, 1)
    return im


def grid():
    y, x = np.mgrid[0:N, 0:N]
    return (x + 0.5) / N * 2 - 1, 1 - (y + 0.5) / N * 2


def hot(h, a=None):
    h = np.clip(h, 0, 1)
    return np.stack([h, h, h, np.clip(h if a is None else a, 0, 1)], -1)


def warp2(h, n1, n2):
    """Pull a picture about by two noise fields (pixels)."""
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    sx, sy = np.clip(xx + n1, 0, N - 1.001), np.clip(yy + n2, 0, N - 1.001)
    i, j = sx.astype(int), sy.astype(int)
    u, v = sx - i, sy - j
    return (h[j, i] * (1 - u) + h[j, i + 1] * u) * (1 - v) + (h[j + 1, i] * (1 - u) + h[j + 1, i + 1] * u) * v


def flame(seedlick):
    """Tongues of fire rising from the bottom."""
    x, y = grid()
    h = np.zeros((N, N))
    for _ in range(seedlick):
        cx = rng.normal(0, 0.24)
        top = rng.uniform(0.1, 0.85) - abs(cx) * 0.7
        w = rng.uniform(0.13, 0.26)
        t = np.clip((y + 0.9) / (top + 0.9), 0, 1)
        sway = 0.10 * np.sin(y * rng.uniform(3, 6) + rng.uniform(0, 6)) * t
        r = np.abs(x - cx - sway) / np.maximum(w * np.sqrt(np.clip(t * 5, 0, 1)) * (1 - t) ** 0.7, 1e-3)
        h = np.maximum(h, np.exp(-r * r * 1.6) * (1 - 0.65 * t) * (y > -0.95))
    h = warp2(h, 13 * noise((N, N), 2.6, 2.0), 13 * noise((N, N), 2.6, 2.0))
    h *= np.clip(0.9 + 0.4 * noise((N, N), 2.3, 3.0), 0, 1.2)
    h *= np.clip((y + 0.97) * 6, 0, 1) * np.clip((0.96 - np.maximum(np.abs(x), np.abs(y))) * 10, 0, 1)
    return hot(h)


def star():
    """A muzzle flash from ahead or behind."""
    x, y = grid()
    r, a = np.hypot(x, y), np.arctan2(y, x)
    h = np.exp(-(r / 0.2) ** 2) * 1.2
    for _ in range(9):
        w = rng.uniform(0.07, 0.2)
        L = rng.uniform(0.35, 0.92)
        c = rng.uniform(-np.pi, np.pi)
        da = np.angle(np.exp(1j * (a - c)))
        h = np.maximum(h, np.exp(-(da / w) ** 2) * np.clip(1 - r / L, 0, 1) ** 0.8)
    h = warp2(h, 5 * noise((N, N), 2.4, 3.0), 5 * noise((N, N), 2.4, 3.0))
    return hot(h * np.clip((0.97 - r) * 12, 0, 1))


def jet():
    """A muzzle flash from the side: out of the left edge to the right, with a bulge."""
    x, y = grid()
    t = np.clip((x + 0.95) / 1.85, 0, 1)
    w = 0.10 + 0.42 * np.sin(np.pi * t ** 0.62) ** 1.3 * (1 - t) ** 0.25
    h = np.exp(-(y / np.maximum(w, 1e-3)) ** 2 * 2.3) * (1 - t) ** 0.55
    for s in (-1, 1):
        for c, L in ((0.55, 0.5), (0.95, 0.35)):
            u = (x + 0.88) * np.cos(c) + s * y * np.sin(c)
            v = -(x + 0.88) * np.sin(c) + s * y * np.cos(c)
            h = np.maximum(h, 0.75 * np.exp(-(v / 0.06) ** 2) * np.clip(1 - u / L, 0, 1) * (u > 0))
    h = warp2(h, 12 * noise((N, N), 2.3, 3.0), 12 * noise((N, N), 2.3, 3.0))
    h *= np.clip(0.9 + 0.35 * noise((N, N), 2.0, 4.0), 0, 1.2)
    return hot(h * np.clip((x + 0.98) * 30, 0, 1) * np.clip((0.96 - np.maximum(np.abs(x), np.abs(y))) * 12, 0, 1))


def glow():
    """A burning light: white heart, wide halo, faint rays."""
    x, y = grid()
    r, a = np.hypot(x, y), np.arctan2(y, x)
    h = np.exp(-(r / 0.10) ** 2) + 0.42 * np.exp(-r / 0.13) + 0.10 * np.exp(-r / 0.3)
    rays = np.zeros_like(r)
    for _ in range(14):
        c, w = rng.uniform(-np.pi, np.pi), rng.uniform(0.015, 0.05)
        da = np.angle(np.exp(1j * (a - c)))
        rays += np.exp(-(da / w) ** 2) * np.exp(-r / rng.uniform(0.12, 0.28)) * 0.35
    return hot((h + rays) * np.clip((0.98 - r) / 0.5, 0, 1))


def sparks():
    """Bits of burning metal flying off a hit."""
    x, y = grid()
    h = np.exp(-(np.hypot(x, y) / 0.07) ** 2)
    for _ in range(46):
        c = rng.uniform(-np.pi, np.pi)
        r0, L = rng.uniform(0.05, 0.6), rng.uniform(0.08, 0.34)
        u = x * np.cos(c) + y * np.sin(c)
        v = -x * np.sin(c) + y * np.cos(c)
        t = (u - r0) / L
        h = np.maximum(h, np.exp(-(v / 0.011) ** 2) * np.clip(t, 0, 1) ** 0.5 * (t < 1) * rng.uniform(0.5, 1))
    return hot(h * np.clip((0.97 - np.hypot(x, y)) * 10, 0, 1))


def chaff():
    """Foil strips: three sets (R, G, B) that the shader lets glint in turn."""
    im = np.zeros((N, N, 4))
    yy, xx = np.mgrid[0:N, 0:N]
    for ch in range(3):
        for _ in range(85):
            r = abs(rng.normal(0, 0.4))
            a = rng.uniform(0, 2 * np.pi)
            if r > 0.9:
                continue
            cx, cy = (r * np.cos(a) + 1) / 2 * N, (r * np.sin(a) + 1) / 2 * N
            c = rng.uniform(0, np.pi)
            u = (xx - cx) * np.cos(c) + (yy - cy) * np.sin(c)
            v = -(xx - cx) * np.sin(c) + (yy - cy) * np.cos(c)
            s = np.clip(rng.uniform(1.5, 4.0) - np.abs(u) + 0.5, 0, 1) * np.clip(1.5 - np.abs(v), 0, 1)
            im[..., ch] = np.maximum(im[..., ch], s * rng.uniform(0.55, 1))
    im[..., 3] = im[..., :3].max(-1)
    return im


def ring():
    """Dust racing out along the ground, from above."""
    x, y = grid()
    r, a = np.hypot(x, y), np.arctan2(y, x)
    n = noise((N, N), 1.6, 4.0)
    rr = r + 0.06 * n
    h = np.exp(-((rr - 0.72) / 0.13) ** 2) * np.clip(0.75 + 0.5 * noise((N, N), 1.5, 5.0), 0, 1)
    h = np.maximum(h, 0.35 * np.clip(1 - rr / 0.72, 0, 1) ** 0.5)
    lum = np.clip(0.72 + 0.25 * n, 0.3, 1)
    return np.stack([lum, lum, lum, h * np.clip((0.97 - r) * 10, 0, 1)], -1)


CELLS = [
    lambda: puff(9, 0.47, 0.42, 0.035, 0.10, 11.0, 5.0),
    lambda: puff(13, 0.54, 0.36, 0.045, 0.11, 10.0, 5.0),
    lambda: puff(8, 0.44, 0.45, 0.05, 0.14, 8.0, 4.0),
    lambda: puff(16, 0.58, 0.32, 0.06, 0.13, 8.0, 4.0, (1.1, 0.8, 1)),
    lambda: wisp(1.5, 0.75),
    lambda: wisp(2.0, 0.66),
    trail,
    fountain,
    lambda: flame(9),
    lambda: flame(6),
    star,
    jet,
    glow,
    sparks,
    chaff,
    ring,
]


def main():
    only = [int(a) for a in sys.argv[1:]]
    sheet = np.zeros((N * GRID, N * GRID, 4))
    if only and os.path.exists(OUT):
        sheet = np.asarray(Image.open(OUT).convert("RGBA")).astype(float) / 255
    global rng
    for i, make in enumerate(CELLS):
        if only and i not in only:
            continue
        rng = np.random.default_rng(1988 + i * 7)
        im = make()
        r, c = divmod(i, GRID)
        sheet[r * N:(r + 1) * N, c * N:(c + 1) * N] = np.clip(im, 0, 1)
        print("cell", i, "covers %.0f %%" % (im[..., 3].mean() * 100), flush=True)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    Image.fromarray((sheet * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT, optimize=True)
    # one thin puff lit from above, grey, for the dust that Godot's own particles draw (rotor wash, tank tracks)
    c = sheet[N:2 * N, :N].copy()
    c[..., :3] = (0.5 * c[..., 1] + 0.25 * (c[..., 0] + c[..., 2]))[..., None] * 0.55 + 0.45
    im = Image.fromarray((c * 255 + 0.5).astype(np.uint8), "RGBA").resize((N // 2, N // 2), Image.LANCZOS)
    im.save(os.path.join(os.path.dirname(OUT), "puff.png"), optimize=True)


if __name__ == "__main__":
    main()

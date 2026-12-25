"""Draws the battle damage textures used by scripts/damage/damage_marks.gd.

  python3 tools/damage/make_marks.py            (needs numpy, scipy, pillow)

textures/damage/skin_color.png   rgb: bare metal, soot, the dark hole; a: how much of the paint it hides
textures/damage/skin_shape.png   rg: normal; b: bare metal; a: how much of the mark there is at all
textures/damage/glass.png        rgb: the crack's shade, a: how much it hides

textures/damage/patch_color.png, patch_shape.png   the same for the field repairs: riveted plates, tape, primer

The skin sheet is 4 x 4 cells, the glass and patch sheets 2 x 2 (see CELLS in damage_marks.gd).
"""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "textures", "damage")
N = 256
SS = 2
M = N * SS
yy, xx = np.mgrid[0:M, 0:M]
X = (xx + 0.5) / M * 2 - 1
Y = 1 - (yy + 0.5) / M * 2
R = np.hypot(X, Y)
A = np.arctan2(Y, X)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, cells, n=M):
    g = rng.random((cells + 3, cells + 3))
    z = zoom(g, n / cells, order=3)[:n, :n]
    return (z - z.min()) / (z.max() - z.min())


def fbm(rng, cells):
    return (noise(rng, cells) + 0.5 * noise(rng, cells * 2) + 0.25 * noise(rng, cells * 4)) / 1.75


def ring_noise(rng, k, amount):
    """A wobble round the circle: k random values, smoothly joined."""
    v = rng.random(k)
    t = (A + np.pi) / (2 * np.pi) * k
    i = np.floor(t).astype(int) % k
    f = t - np.floor(t)
    f = f * f * (3 - 2 * f)
    return 1 + amount * ((v[i] * (1 - f) + v[(i + 1) % k] * f) * 2 - 1)


def down(a):
    return a.reshape(N, SS, N, SS, *a.shape[2:]).mean(axis=(1, 3))


def cell(height, col, hide, metal, cover, bump=1.0):
    gy, gx = np.gradient(height * bump * M / 2)
    nx, ny = -gx, gy
    l = np.sqrt(nx * nx + ny * ny + 1)
    shape = np.dstack([nx / l * 0.5 + 0.5, ny / l * 0.5 + 0.5, metal, cover])
    return down(np.dstack([col, np.clip(hide, 0, 1)])), down(np.clip(shape, 0, 1))


def paint(layers):
    """layers: [(rgb, mask)], the last on top. Returns colour, how much paint is hidden."""
    col = np.zeros((M, M, 3))
    hide = np.zeros((M, M))
    for rgb, m in layers:
        m = np.clip(m, 0, 1)
        out = m + hide * (1 - m)
        k = np.where(out > 1e-4, m / np.maximum(out, 1e-4), 0)[..., None]
        col = col * (1 - k) + np.asarray(rgb) * k
        hide = out
    # carry the colour outwards so that the edge doesn't blend to black
    w = hide + 1e-5
    blur = np.dstack([gaussian_filter(col[..., i] * w, 6) / gaussian_filter(w, 6) for i in range(3)])
    k = np.clip(hide * 4, 0, 1)[..., None]
    return col * k + blur * (1 - k), hide


def hole(seed, r0, dent, splits=0, out=False, soot=0.25, chip=0.9, squash=1.0):
    """A round through sheet metal. r0: the hole's radius, dent: how far the skin is bent (both of
    the half width), splits: cracks torn out from the edge, out: it came through from behind."""
    rng = np.random.default_rng(seed)
    r = np.hypot(X * squash, Y)
    edge = r0 * ring_noise(rng, 13, 0.16) * ring_noise(rng, 5, 0.1)
    # petals: the edge split and folded over between the splits
    for k in range(splits):
        a = 2 * np.pi * (k + rng.uniform(-0.25, 0.25)) / splits
        d = np.abs(np.angle(np.exp(1j * (A - a))))
        ln = r0 * rng.uniform(1.6, 2.7)
        edge = np.maximum(edge, ln * np.clip(1 - d / rng.uniform(0.16, 0.3), 0, 1) ** 1.4)
    inside = smooth(1.0, 0.86, r / edge)
    sign = 1 if out else -1
    # the skin bends towards where the round went; the lip stands up a little
    h = sign * 0.16 * dent * np.exp(-(r / (dent * 0.55)) ** 2)
    lip = np.exp(-((r - edge * 1.18) / (r0 * 0.3)) ** 2)
    h = h + (0.035 if out else 0.018) * lip * (1 + 0.5 * (noise(rng, 24) - 0.5))
    h += 0.006 * (fbm(rng, 10) - 0.5) * np.exp(-(r / dent) ** 2)
    # paint flaked off round it, in scales
    flake = edge * 1.25 + r0 * chip * ring_noise(rng, 17, 0.55) * ring_noise(rng, 7, 0.35)
    bare = smooth(1.0, 0.93, r / flake)
    primer = smooth(1.0, 0.95, r / (flake * 1.0 + r0 * 0.22 * ring_noise(rng, 23, 0.8)))
    h -= 0.004 * primer
    streak = 0.78 + 0.3 * noise(rng, 40)[:, :1].repeat(M, 1) * 0.6 + 0.12 * fbm(rng, 20)
    metal_col = np.dstack([0.62 * streak, 0.63 * streak, 0.62 * streak])
    halo = soot * np.exp(-(r / (r0 * 3.6)) ** 2) * (0.55 + 0.7 * fbm(rng, 7))
    burnt = np.exp(-((r - edge) / (r0 * 0.28)) ** 2) * 0.75
    col, hide = paint([((0.05, 0.045, 0.04), halo), ((0.44, 0.45, 0.33), primer * 0.9), (metal_col, bare),
                       ((0.12, 0.1, 0.09), burnt), ((0.012, 0.012, 0.012), inside)])
    cover = smooth(1.0, 0.72, np.maximum(r / max(dent, r0 * 3.8), R / 0.97))
    cover = np.maximum(cover, inside)
    h = h * (1 - inside)
    return cell(h, col, hide, bare * (1 - inside) * 0.9, cover)


def graze(seed):
    """A round that skipped off along +X: a gouge, deepest near the end, scratched to bare metal."""
    rng = np.random.default_rng(seed)
    u = (X + 0.82) / 1.6
    body = np.clip(u, 0, 1)
    w = 0.03 + 0.17 * np.sin(np.pi * np.clip(body ** 0.75, 0, 1)) * (0.85 + 0.3 * noise(rng, 14))
    if seed % 2 == 0:
        w = w * (0.5 + 0.35 * (np.sin(X * 11) > 0) + 0.3 * noise(rng, 6))        # it skipped along
    mid = 0.03 * np.sin(X * 3 + seed)
    d = np.abs(Y - mid) / w
    on = smooth(1.0, 0.8, d) * (u > 0) * (u < 1)
    on = gaussian_filter(on.astype(float), 1.2)
    streak = noise(rng, 90)[:, :1].repeat(M, 1)
    ragged = smooth(1.0, 0.85, d / (1.25 + 0.7 * fbm(rng, 16))) * smooth(-0.03, 0.05, u) * smooth(1.05, 0.95, u)
    h = -0.05 * np.exp(-(d * 0.8) ** 2) * smooth(0, 0.6, u) * smooth(1.08, 0.9, u) + 0.008 * streak * on
    h += 0.03 * np.exp(-((X - 0.78) / 0.05) ** 2 - (Y / 0.12) ** 2)
    slit = smooth(0.4, 0.2, d) * smooth(0.55, 0.68, u + 0.1 * noise(rng, 20)) * smooth(0.97, 0.9, u)
    g = 0.52 + 0.3 * streak
    col, hide = paint([((0.05, 0.045, 0.04), 0.3 * np.exp(-(Y / 0.25) ** 2) * smooth(0, .7, u) * smooth(1.2, .9, u)),
                       ((0.44, 0.45, 0.33), ragged * 0.9), (np.dstack([g, g, g * 0.99]), on), ((0.015,) * 3, slit)])
    cover = smooth(1, 0.8, np.maximum(np.abs(X), np.abs(Y) * 1.6))
    return cell(h, col, hide, on * (1 - slit) * 0.9, cover)


def blast(seed):
    """A shaped charge or a shell that burst on the skin: a big torn hole, folded metal, soot, spatter."""
    rng = np.random.default_rng(seed)
    r0 = 0.2
    edge = r0 * ring_noise(rng, 11, 0.4) * ring_noise(rng, 23, 0.16)
    for k in range(6):
        a = 2 * np.pi * (k + rng.uniform(-0.3, 0.3)) / 6
        d = np.abs(np.angle(np.exp(1j * (A - a))))
        edge = np.maximum(edge, r0 * rng.uniform(1.5, 2.3) * np.clip(1 - d / rng.uniform(0.12, 0.24), 0, 1) ** 1.2)
    inside = smooth(1.0, 0.92, R / edge)
    # the skin is stove in, with buckles running out between the frames
    buck = np.cos(A * 7 + 2.5 * noise(rng, 4)) * np.exp(-((R - 0.5) / 0.22) ** 2)
    h = -0.13 * np.exp(-(R / 0.45) ** 2) + 0.022 * buck + 0.016 * (fbm(rng, 9) - 0.5) * smooth(0.95, 0.4, R)
    h += 0.045 * np.exp(-((R - edge * 1.15) / 0.05) ** 2) * (0.4 + noise(rng, 18))
    flake = edge * 1.2 + 0.09 * ring_noise(rng, 29, 0.8)
    bare = smooth(1.0, 0.9, R / flake) * (0.45 + 0.55 * noise(rng, 30))
    rays = ring_noise(rng, 31, 0.22) * ring_noise(rng, 9, 0.25)
    soot = np.clip(1.25 * np.exp(-(R / (0.42 * rays)) ** 2), 0, 0.93) * (0.75 + 0.35 * fbm(rng, 10))
    spat = (noise(rng, 70) > 0.86) * smooth(0.85, 0.35, R) * 0.85
    g = 0.42 + 0.25 * fbm(rng, 24)
    col, hide = paint([((0.035, 0.032, 0.03), soot), ((0.42, 0.41, 0.4), spat * 0.7), (np.dstack([g, g * 0.97, g * 0.93]), bare),
                       ((0.09, 0.06, 0.05), np.exp(-((R - edge) / 0.035) ** 2) * 0.8), ((0.008,) * 3, inside)])
    cover = np.maximum(smooth(0.98, 0.7, R), inside)
    return cell(h * (1 - inside), col, hide, bare * 0.7 * (1 - inside), cover)


def soot():
    rng = np.random.default_rng(3)
    v = fbm(rng, 6)
    a = smooth(1.0, 0.15, R * (0.8 + 0.5 * v)) * (0.6 + 0.4 * fbm(rng, 14)) * 0.95
    blister = fbm(rng, 26)
    col, hide = paint([((0.03, 0.029, 0.028), a), ((0.3, 0.29, 0.27), a * smooth(0.7, 0.8, blister) * 0.5)])
    return cell(0.012 * blister * a, col, hide, a * 0, smooth(1.0, 0.8, R))


def scrape():
    """Skin dragged along the ground: buckled, with long scratches down to the metal along X."""
    rng = np.random.default_rng(21)
    lines = zoom(rng.random((150, 7)), (M / 150, M / 7), order=1)
    fine = zoom(rng.random((M // 2, 5)), (2, M / 5), order=1)[:M, :M]
    patch = smooth(1.0, 0.45, R * (0.75 + 0.5 * fbm(rng, 6)))
    s = smooth(0.62, 0.78, lines) * patch
    f = smooth(0.72, 0.86, fine) * patch
    wave = np.sin(X * 9 + 3 * noise(rng, 3)) * 0.5 + fbm(rng, 5)
    h = 0.03 * wave * patch - 0.006 * s
    g = 0.5 + 0.25 * fine
    col, hide = paint([((0.2, 0.15, 0.1), patch * 0.45 * fbm(rng, 9)), ((0.42, 0.43, 0.33), f * 0.8), (np.dstack([g, g, g]), s)])
    return cell(h, col, hide, s * 0.8, smooth(1.0, 0.6, R))


def rivets(h, col_layers, points, r=0.035):
    """Domed heads at `points`, each with a dark ring of dirt round it."""
    dirt = np.zeros((M, M))
    for px, py in points:
        d = np.hypot(X - px, Y - py)
        h = h + 0.022 * np.clip(1 - (d / r) ** 2, 0, 1) ** 0.5
        dirt = np.maximum(dirt, np.exp(-((d - r * 1.25) / (r * 0.4)) ** 2))
    col_layers.append(((0.05, 0.045, 0.04), dirt * 0.55))
    return h


def plate(seed, round_=False):
    """A doubler riveted over a hole, in primer or a coat of paint that doesn't quite match."""
    rng = np.random.default_rng(seed)
    half = 0.8
    if round_:
        d = R / half
    else:
        k = 0.16                                       # rounded corners
        qx, qy = np.abs(X) - (half - k), np.abs(Y) - (half - k)
        d = (np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) + half - k) / half
    on = smooth(1.0, 0.975, d)
    h = 0.028 * on + 0.004 * (fbm(rng, 5) - 0.5) * on
    inner = half - 0.13
    if round_:
        pts = [(inner * np.cos(a), inner * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 13)[:-1]]
    else:
        t = np.linspace(-inner, inner, 6)
        pts = [(a, s * inner) for a in t for s in (-1, 1)] + [(s * inner, a) for a in t[1:-1] for s in (-1, 1)]
    streak = fbm(rng, 9)
    if round_:
        g = 0.52 + 0.2 * streak + 0.08 * noise(rng, 60)[:, :1].repeat(M, 1)
        face, much, shine = np.dstack([g, g * 1.01, g]), 0.92, 0.75        # bare metal, brushed
    else:
        face, much, shine = np.dstack([0.27 + 0.08 * streak, 0.29 + 0.08 * streak, 0.18 + 0.05 * streak]), 0.75, 0.0
    chips = smooth(0.72, 0.8, noise(rng, 34)) * smooth(0.8, 0.98, d) * on
    layers = [((0.05, 0.045, 0.04), 0.45 * smooth(1.17, 1.0, d) * (0.6 + 0.5 * fbm(rng, 8))),
              (face, on * much), ((0.6, 0.6, 0.58), chips)]
    h = rivets(h, layers, pts)
    col, hide = paint(layers)
    return cell(h, col, hide, on * shine + chips * 0.7, smooth(1.2, 1.02, d))


def tape(seed):
    """Two strips of metal tape crossed over the hole, creased, the edges lifting."""
    rng = np.random.default_rng(seed)
    h = np.zeros((M, M))
    on = np.zeros((M, M))
    crease = np.zeros((M, M))
    for a, ln in ((0.12, 0.88), (0.12 + np.pi / 2 - 0.2, 0.8)):
        u = X * np.cos(a) + Y * np.sin(a)
        v = -X * np.sin(a) + Y * np.cos(a)
        end = ln + 0.035 * (noise(rng, 40) - 0.5)
        strip = smooth(1.0, 0.97, np.maximum(np.abs(u) / end, np.abs(v) / 0.33))
        h = h * (1 - strip) + (h + 0.016) * strip
        crease = crease * (1 - strip) + strip * smooth(0.6, 0.95, 1 - np.abs(noise(rng, 7) - 0.5) * 6)
        on = np.maximum(on, strip)
    h -= 0.008 * crease
    h -= 0.03 * np.exp(-(R / 0.13) ** 2)                # pressed into the hole
    g = 0.55 + 0.14 * fbm(rng, 12) - 0.14 * crease
    col, hide = paint([((0.05, 0.045, 0.04), 0.35 * smooth(0.3, 1, gaussian_filter(on, 9))), (np.dstack([g, g, g * 1.02]), on * 0.95)])
    return cell(h, col, hide, on * 0.8, smooth(0.02, 0.3, gaussian_filter(on, 7)))


def primer(seed):
    """A scratch filed down and dabbed with zinc chromate."""
    rng = np.random.default_rng(seed)
    d = np.hypot(X, Y * 1.9) * (0.8 + 0.4 * fbm(rng, 6))
    on = smooth(0.8, 0.7, d + 0.06 * noise(rng, 50))
    v = 0.9 + 0.2 * noise(rng, 45)[:, :1].repeat(M, 1)
    col, hide = paint([(np.dstack([0.33 * v, 0.35 * v, 0.19 * v]), on * 0.9)])
    return cell(0.004 * on + 0.003 * noise(rng, 60) * on, col, hide, on * 0, smooth(1.0, 0.85, d))


# --- glass --------------------------------------------------------------------------------------
G = 512
GS = G * 2


class Pane:
    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.a = np.zeros((GS, GS), np.float32)        # how much is hidden
        self.v = np.full((GS, GS), 0.9, np.float32)    # how pale

    def line(self, p, q, w, alpha, shade=0.95):
        """A tapered line; p, q in -1..1, w: width in px at each end."""
        p = (np.asarray(p) + 1) / 2 * GS
        q = (np.asarray(q) + 1) / 2 * GS
        lo = np.floor(np.minimum(p, q) - 6).astype(int).clip(0, GS - 1)
        hi = np.ceil(np.maximum(p, q) + 6).astype(int).clip(1, GS)
        if (hi <= lo).any():
            return
        y, x = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]]
        d = q - p
        L = max(float(d @ d), 1e-6)
        t = np.clip(((x - p[0]) * d[0] + (y - p[1]) * d[1]) / L, 0, 1)
        dist = np.hypot(x - p[0] - t * d[0], y - p[1] - t * d[1])
        wd = w[0] + (w[1] - w[0]) * t
        al = np.clip(wd / 2 + 0.7 - dist, 0, 1) * (alpha[0] + (alpha[1] - alpha[0]) * t)
        s = (slice(lo[1], hi[1]), slice(lo[0], hi[0]))
        self.v[s] = np.where(al > self.a[s], shade, self.v[s])
        self.a[s] = np.maximum(self.a[s], al)

    def crack(self, a0, length, w, alpha, start=0.03, wander=0.12, fork=0.25, depth=0):
        """A crack running out from the middle, wandering and forking; returns its points."""
        rng = self.rng
        p = np.array([np.cos(a0), np.sin(a0)]) * start
        pts = [p]
        n = max(int(length / 0.055), 3)
        a = a0
        for i in range(n):
            a += rng.normal(0, wander)
            a += (a0 - a) * 0.25
            q = p + np.array([np.cos(a), np.sin(a)]) * length / n * rng.uniform(0.7, 1.3)
            f0, f1 = i / n, (i + 1) / n
            self.line(p, q, (w * (1 - f0 * 0.75), w * (1 - f1 * 0.75)), (alpha * (1 - 0.75 * f0), alpha * (1 - 0.75 * f1)),
                      rng.uniform(0.82, 1.0))
            p = q
            pts.append(p)
            if depth < 2 and rng.random() < fork * (0.4 + f0):
                self._branch(p, a + rng.choice([-1, 1]) * rng.uniform(0.35, 0.8), length * (1 - f1) * 0.6, w * 0.6, alpha * 0.6 * (1 - 0.5 * f0))
        return pts

    def _branch(self, p, a, length, w, alpha):
        n = max(int(length / 0.05), 2)
        for i in range(n):
            a += self.rng.normal(0, 0.15)
            q = p + np.array([np.cos(a), np.sin(a)]) * length / n
            self.line(p, q, (w * (1 - i / n), w * (1 - (i + 1) / n)), (alpha * (1 - i / n), alpha * (1 - (i + 1) / n)))
            p = q

    def rings(self, spokes, radii, alpha):
        """Short cracks from spoke to spoke, bowed inwards: the web."""
        def at(pts, r):
            for u, v in zip(pts, pts[1:]):
                ru, rv = np.hypot(*u), np.hypot(*v)
                if ru <= r <= rv:
                    return u + (v - u) * (r - ru) / max(rv - ru, 1e-5)
            return None
        k = len(spokes)
        for r in radii:
            for i in range(k):
                if self.rng.random() < 0.12 + r * 0.75:
                    continue
                p = at(spokes[i], r * self.rng.uniform(0.92, 1.08))
                q = at(spokes[(i + 1) % k], r * self.rng.uniform(0.92, 1.08))
                if p is None or q is None:
                    continue
                m = (p + q) / 2 * self.rng.uniform(0.93, 0.99)
                al = alpha * (1 - r * 0.75) * self.rng.uniform(0.6, 1.0)
                self.line(p, m, (2.2, 1.8), (al, al))
                self.line(m, q, (1.8, 2.2), (al, al))
                # the odd facet catches the light
                if self.rng.random() < 0.3 * (1 - r):
                    self.facet(p, m, q, 0.16 * self.rng.random())

    def facet(self, p, m, q, alpha):
        c = (p + q) / 2 * 0.6
        for t in np.linspace(0, 1, 14):
            u = p + (q - p) * t
            self.line(u, c + (u - c) * 0.35, (5, 5), (alpha, 0), 1.0)

    def middle(self, r0, frost, dark=0.92):
        y, x = np.mgrid[0:GS, 0:GS]
        px = (x + 0.5) / GS * 2 - 1
        py = (y + 0.5) / GS * 2 - 1
        r = np.hypot(px, py)
        a = np.arctan2(py, px)
        rng = self.rng
        k = 19
        v = rng.random(k)
        t = (a + np.pi) / (2 * np.pi) * k
        i = np.floor(t).astype(int) % k
        f = t - np.floor(t)
        wob = 0.75 + 0.5 * (v[i] * (1 - f) + v[(i + 1) % k] * f)
        grain = zoom(rng.random((GS // 6 + 1, GS // 6 + 1)), 6, order=1)[:GS, :GS]
        fr = np.clip(1 - (r - r0) / (frost * wob), 0, 1) ** 1.5 * (0.6 + 0.4 * grain) * 0.95
        self.v = np.where(fr > self.a, 0.72 + 0.28 * grain, self.v)
        self.a = np.maximum(self.a, fr)
        hole = np.clip((r0 * wob - r) / 0.006, 0, 1)
        self.v = self.v * (1 - hole) + 0.03 * hole
        self.a = np.maximum(self.a * (1 - hole), hole * dark)

    def done(self):
        y, x = np.mgrid[0:GS, 0:GS]
        r = np.hypot((x + 0.5) / GS * 2 - 1, (y + 0.5) / GS * 2 - 1)
        self.a *= np.clip((1.0 - r) / 0.06, 0, 1)
        a = np.dstack([self.v * 0.97, self.v, self.v, self.a])
        return a.reshape(G, 2, G, 2, 4).mean(axis=(1, 3))


def laminated(seed, spokes=22):
    """Glass with a plastic layer in it: a small hole in a frosted patch, a dense web that holds."""
    p = Pane(seed)
    rng = p.rng
    pts = [p.crack(2 * np.pi * (i + rng.uniform(-0.3, 0.3)) / spokes, rng.choice([0.42, 0.62, 0.92], p=[0.45, 0.35, 0.2]) * rng.uniform(0.85, 1.1),
                   3.4, 0.9, wander=0.09) for i in range(spokes)]
    p.rings(pts, [0.09, 0.13, 0.18, 0.24, 0.31, 0.4, 0.52], 0.85)
    p.middle(0.022, 0.085)
    return p.done()


def acrylic(seed):
    """Plexiglass: a clean round hole, chips broken off round it and a few long cracks."""
    p = Pane(seed)
    rng = p.rng
    k = 5
    for i in range(k):
        p.crack(2 * np.pi * (i + rng.uniform(-0.35, 0.35)) / k, rng.uniform(0.45, 0.97), 3.6, 0.92, start=0.035, wander=0.07, fork=0.1)
    for i in range(11):
        p.crack(rng.uniform(0, 2 * np.pi), rng.uniform(0.06, 0.16), 2.4, 0.7, start=0.035, fork=0)
    # conchoidal chips: bright half moons
    for i in range(5):
        a = rng.uniform(0, 2 * np.pi)
        r = rng.uniform(0.05, 0.085)
        w = rng.uniform(0.3, 0.6)
        q = [np.array([np.cos(a + w * s), np.sin(a + w * s)]) * r * (1 + 0.35 * np.cos(s * 1.5)) for s in np.linspace(-1, 1, 9)]
        for u, v in zip(q, q[1:]):
            p.line(u, v, (3, 3), (0.75, 0.75), 1.0)
    p.middle(0.036, 0.03, 0.8)
    return p.done()


def crazed(seed):
    """Hit again and again: the whole pane gone milky with cracks."""
    p = Pane(seed)
    rng = p.rng
    pts = [p.crack(2 * np.pi * (i + rng.uniform(-0.3, 0.3)) / 30, rng.uniform(0.7, 1.0), 3.6, 0.95, wander=0.12, fork=0.4) for i in range(30)]
    p.rings(pts, [0.1, 0.14, 0.19, 0.25, 0.31, 0.38, 0.46, 0.55, 0.65, 0.76, 0.88], 1.0)
    for i in range(110):
        c = rng.uniform(-0.8, 0.8, 2)
        a = rng.uniform(0, 2 * np.pi)
        q = c + np.array([np.cos(a), np.sin(a)]) * rng.uniform(0.04, 0.13)
        p.line(c, q, (2, 1.4), (0.6, 0.4))
    y, x = np.mgrid[0:GS, 0:GS]
    r = np.hypot((x + 0.5) / GS * 2 - 1, (y + 0.5) / GS * 2 - 1)
    milk = 0.3 * np.clip(1 - r / 0.75, 0, 1) * (0.5 + 0.8 * zoom(rng.random((20, 20)), GS / 20, order=1)[:GS, :GS])
    p.a = np.maximum(p.a, milk)
    p.middle(0.055, 0.12)
    return p.done()


def save(name, cells, k):
    rows = [np.concatenate(cells[i * k:(i + 1) * k], axis=1) for i in range(k)]
    a = np.concatenate(rows, axis=0)
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    skin = [hole(1, 0.13, 0.9), hole(2, 0.12, 0.85, 3), hole(3, 0.14, 0.95), hole(4, 0.125, 0.9, 4, chip=1.4),
            hole(5, 0.15, 0.95, 5, chip=1.1, soot=0.35), hole(6, 0.16, 0.95, 6, chip=0.8, soot=0.35),
            hole(7, 0.2, 0.98, 7, chip=0.8, soot=0.6), hole(8, 0.21, 0.98, 6, chip=1.0, soot=0.6, squash=0.8),
            graze(1), graze(2),
            hole(9, 0.15, 0.8, 5, out=True, soot=0.1, chip=1.2), hole(10, 0.2, 0.9, 7, out=True, soot=0.15, chip=1.0),
            blast(11), blast(12), soot(), scrape()]
    save("skin_color.png", [c[0] for c in skin], 4)
    save("skin_shape.png", [c[1] for c in skin], 4)
    save("glass.png", [laminated(1), laminated(2, 17), acrylic(3), crazed(4)], 2)
    patch = [plate(31), plate(32, True), tape(33), primer(34)]
    save("patch_color.png", [c[0] for c in patch], 2)
    save("patch_shape.png", [c[1] for c in patch], 2)

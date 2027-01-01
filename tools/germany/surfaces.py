"""Makes the two small repeating pictures that give the ground and the roads their close-up detail
(all generated, no outside sources). Run: python3 tools/germany/surfaces.py, then import in Godot.

textures/germany/surface.png   R asphalt stones, G cracks, B gravel, A soft patches
textures/germany/turf.png      R grass blades, G bare soil and clods, B stubble and straw, A soft patches
R, G (turf), B: middle grey 0.5 leaves the colour alone, so far away (small mip levels) they fade out by themselves.
"""
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

N = 512
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../textures/germany/")
rng = np.random.default_rng(1988)


def soft(sigma, seed_scale=1.0):
    a = ndi.gaussian_filter(rng.standard_normal((N, N)), sigma, mode="wrap")
    return (a - a.mean()) / a.std() * seed_scale


def centred(a, spread):
    """Mean 0.5, standard deviation `spread`."""
    a = (a - a.mean()) / a.std() * spread + 0.5
    for _ in range(4):
        a = np.clip(a, 0, 1)
        a += 0.5 - a.mean()
    return np.clip(a, 0, 1)


def cells(count):
    """Repeating Worley pattern: distance to the nearest and second nearest point, and which is nearest."""
    p = rng.random((count, 2)) * N
    off = np.array([(i, j) for i in (-N, 0, N) for j in (-N, 0, N)])
    q = (p[None] + off[:, None]).reshape(-1, 2)
    from scipy.spatial import cKDTree
    yy, xx = np.mgrid[0:N, 0:N]
    d, i = cKDTree(q).query(np.c_[xx.ravel(), yy.ravel()], k=2, workers=-1)
    return d[:, 0].reshape(N, N), d[:, 1].reshape(N, N), (i[:, 0] % count).reshape(N, N)


def stones(count, relief):
    """Rounded stones, lit from one side, dark gaps between."""
    a, b, i = cells(count)
    tone = rng.random(count)[i]
    dome = np.clip((b - a) / (N / np.sqrt(count)) * 1.8, 0, 1) ** 0.5
    light = np.roll(dome, 1, 0) - np.roll(dome, -1, 0) + np.roll(dome, 1, 1) - np.roll(dome, -1, 1)
    return dome * 0.9 + tone * 0.55 - light * relief


def strokes(count, length, width, lean):
    """Blades: short strokes, each lighter to its tip, drawn over each other round the picture's edges."""
    im = Image.new("F", (N, N), 0.25)
    d = ImageDraw.Draw(im)
    for k in range(count):
        x, y = rng.random(2) * N
        a = rng.random() * 2 * np.pi
        r = length * rng.uniform(0.5, 1.3)
        bend = rng.uniform(-lean, lean)
        tone = 0.25 + 0.75 * k / count * rng.uniform(0.5, 1.25)       # later ones lie on top, in the light
        pts = [(x, y)]
        for s in range(3):
            a += bend
            pts.append((pts[-1][0] + np.cos(a) * r / 3, pts[-1][1] + np.sin(a) * r / 3))
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                q = [(px + ox, py + oy) for px, py in pts]
                if max(v[0] for v in q) < 0 or min(v[0] for v in q) > N or max(v[1] for v in q) < 0 or min(v[1] for v in q) > N:
                    continue
                for s in range(3):
                    d.line([q[s], q[s + 1]], fill=float(tone * (0.7 + 0.2 * s)), width=width if s < 2 else max(1, width - 1))
    return np.asarray(im)


def save(name, *ch):
    a = (np.stack(ch, -1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(a, "RGBA").save(ROOT + name, optimize=True)
    print(name, [round(float(c.mean()), 3) for c in ch], os.path.getsize(ROOT + name) // 1024, "kB")


patches = centred(soft(40) + 0.6 * soft(16) + 0.3 * soft(6), 0.18)
asphalt = centred(stones(9000, 0.5) + 0.25 * soft(0.7) + 0.12 * soft(5), 0.15)
warp = np.stack([soft(9, 7.0), soft(9, 7.0)])
a, b, _ = cells(22)
yy, xx = np.mgrid[0:N, 0:N]
edge = ndi.map_coordinates(b - a, [yy + warp[0], xx + warp[1]], order=1, mode="grid-wrap")
a, b, _ = cells(150)
fine = ndi.map_coordinates(b - a, [yy + warp[1] * 0.4, xx + warp[0] * 0.4], order=1, mode="grid-wrap")
cracks = np.clip(1.6 - edge, 0, 1) * (soft(12) > -0.3) + 0.6 * np.clip(1.3 - fine, 0, 1) * (soft(18) > 0.7)
cracks = ndi.gaussian_filter(np.clip(cracks, 0, 1), 0.5, mode="wrap")
gravel = centred(stones(2600, 0.7) + 0.5 * stones(9000, 0.4) + 0.15 * soft(12), 0.19)
save("surface.png", asphalt, np.clip(cracks, 0, 1), gravel, patches)

turf = centred(ndi.gaussian_filter(strokes(9000, 26, 2, 0.25), 0.45, mode="wrap") + 0.05 * soft(10) + 0.04 * soft(30), 0.17)
soil = centred(stones(700, 0.9) + 0.6 * stones(3500, 0.7) + 0.5 * soft(5), 0.18)
straw = centred(strokes(2600, 40, 2, 0.05) + 0.35 * soil, 0.17)
save("turf.png", turf, soil, straw, centred(soft(36) + 0.7 * soft(13) + 0.4 * soft(5), 0.18))

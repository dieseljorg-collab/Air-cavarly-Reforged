"""Draws the bare winter crown of a broadleaf tree (beech or oak) with snow on its branches, for Vegetation's
crossed cards. Generated, no outside sources. Run: python3 tools/germany/bare_tree.py, then import in Godot.

textures/germany/bare_tree.png   colour + alpha; the whole tree, its foot at the bottom middle
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

N = 256
S = 6
W = N * S
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../textures/germany/bare_tree.png")
random.seed(7)
im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
segs = []


def inside(x, y):
    """A tall round crown."""
    u, v = (x / W - 0.5) / 0.47, (y / W - 0.43) / 0.42
    a = math.atan2(v, u)
    return math.hypot(u, v) < 0.90 + 0.06 * math.sin(a * 5 + 1) + 0.05 * math.sin(a * 11) + random.uniform(-0.12, 0.04)


def branch(x, y, ang, width, length, depth):
    steps = max(3, int(length / (W * 0.018)))
    for i in range(steps):
        ang += random.gauss(0, 0.10) + (-math.pi / 2 - ang) * (0.03 if depth else 0.0)
        nx, ny = x + math.cos(ang) * length / steps, y + math.sin(ang) * length / steps
        if depth and not inside(nx, ny):
            return
        w = width * (1 - 0.55 * i / steps)
        segs.append((depth, x, y, nx, ny, w))
        x, y = nx, ny
        if depth < 4 and i > 0 and random.random() < (0.62 if depth < 2 else 0.42):
            side = random.choice((-1, 1))
            branch(x, y, ang + side * random.uniform(0.45, 1.0), w * random.uniform(0.5, 0.72),
                   length * random.uniform(0.5, 0.75) * (1 - 0.35 * i / steps), depth + 1)
    if depth < 4:
        for side in (-1, 1):
            branch(x, y, ang + side * random.uniform(0.2, 0.5), width * 0.42, length * 0.6, depth + 1)


branch(W * 0.5, W, -math.pi / 2, W * 0.030, W * 0.30, 0)
trunk = [q for q in segs if q[0] == 0]
for a in (-2.5, -2.1, -1.75, -1.35, -1.0, -0.6):
    foot = trunk[int(len(trunk) * random.uniform(0.72, 0.95))]
    branch(foot[3], foot[4], a, W * 0.017, W * 0.34, 1)
for depth, x, y, nx, ny, w in sorted(segs, key=lambda s: -s[0]):
    w = max(w, W * 0.0042)
    k = (random.uniform(0.85, 1.15) if depth > 1 else 1.0) * (1.0 + 0.10 * depth)
    col = tuple(int(c * k) for c in (74, 64, 56)) + (255,)
    d.line((x, y, nx, ny), fill=col, width=int(w))
    if abs(nx - x) > abs(ny - y) * 0.45 and w > W * 0.004:      # snow lies on what is not too steep
        h = max(w * 0.45, W * 0.0024)
        d.line((x, y - w * 0.45, nx, ny - w * 0.45), fill=(222, 228, 238, 255), width=int(h + 0.5))
a = np.asarray(im).astype(float)
al = a[..., 3:] / 255
pm = np.dstack([a[..., :3] * al, al]).reshape(N, S, N, S, 4).mean((1, 3))
rgb = pm[..., :3] / np.maximum(pm[..., 3:], 1e-6)
far = ndi.distance_transform_edt(pm[..., 3] < 0.05, return_distances=False, return_indices=True)
rgb = rgb[far[0], far[1]]                            # the see-through part takes the nearest twig's colour
Image.fromarray(np.dstack([rgb, np.clip(pm[..., 3] * 1.25, 0, 1) * 255]).clip(0, 255).astype("uint8")).save(OUT)
print(len(segs), "pieces, covered", (pm[..., 3] > 0.35).mean())

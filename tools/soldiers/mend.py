"""python mend.py <dir> <US|SU>: where a baking ray slipped past everything or hit the back of something (the normal points into
the cloth), the pixel takes its nearest good neighbour's colour."""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, distance_transform_edt

d, side = sys.argv[1:3]
n = np.array(Image.open("%s/%s_normal.png" % (d, side)).convert("RGB"))
c = np.array(Image.open("%s/%s_colour.png" % (d, side)).convert("RGB"))
bad = binary_dilation(n[..., 2] < 150, iterations=1)
ground = np.abs(c.astype(int) - c[0, 0]).max(-1) < 3
_, i = distance_transform_edt(bad | ground, return_indices=True)
c[bad] = c[i[0], i[1]][bad]
n[bad] = (128, 128, 255)
Image.fromarray(c).save("%s/%s_colour.png" % (d, side), optimize=True)
Image.fromarray(n).save("%s/%s_normal.png" % (d, side), optimize=True)
if os.path.exists("%s/%s_rough.png" % (d, side)):                     # the crews: colour with the dullness in its alpha, normals at half size
    r = np.array(Image.open("%s/%s_rough.png" % (d, side)).convert("L").resize(c.shape[1::-1], Image.BILINEAR))
    r[bad] = r[i[0], i[1]][bad]
    r = np.where(binary_dilation(n[..., 2] < 205, iterations=2), np.maximum(r, 175), r).astype(np.uint8)      # no glints along creases and rims
    hi = c.astype(np.float32).max(-1, keepdims=True)                  # white things stay below the point where the game's sun burns them out
    c = (c * np.where(hi > 175, (175 + (hi - 175) * .3) / np.maximum(hi, 1), 1)).round().astype(np.uint8)
    Image.fromarray(np.dstack([c, r])).save("%s/%s_sheet.png" % (d, side), optimize=True)
    v = np.array(Image.fromarray(n).resize((c.shape[1] // 2, c.shape[0] // 2), Image.BOX)).astype(np.float32) / 127.5 - 1
    v[v[..., 2] < .62, :2] *= .45                                       # a rim no wider than a texel must not catch the sun
    v /= np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-6)
    Image.fromarray((v * 127.5 + 127.5).round().clip(0, 255).astype(np.uint8)).save("%s/%s_normal_half.png" % (d, side), optimize=True)
print(side, "mended", bad.mean())

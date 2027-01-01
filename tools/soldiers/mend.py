"""python mend.py <dir> <US|SU>: where a baking ray slipped past everything or hit the back of something (the normal points into
the cloth), the pixel takes its nearest good neighbour's colour."""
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
print(side, "mended", bad.mean())

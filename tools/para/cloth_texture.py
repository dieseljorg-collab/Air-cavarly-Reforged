"""textures/para/cloth.png: the canopy's nylon, one tile two gores wide and one gore high (skirt at the bottom).

    /tmp/bpyenv/bin/python tools/para/cloth_texture.py textures/para/cloth.png

Red: how light the cloth is. Green: how much sun comes through it (tapes and seams are double and stay dark against the sky).
Gores are sewn together along radial tapes; each gore is five pieces of cloth cut on the bias, which shows as slanting seams
that meet in a V at the tapes."""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

N = 1024
rng = np.random.default_rng(7)
y, x = np.mgrid[0:N, 0:N] / N
v = 1 - y                                     # 0 skirt, 1 vent
gore = np.floor(x * 2)
u = np.abs((x * 2) % 1 - .5) * 2             # 0 in the middle of a gore, 1 at its tapes
light = np.full((N, N), .86)
through = np.full((N, N), .80)


def line(d, half, soft):
    return np.clip((half + soft - np.abs(d)) / soft, 0, 1)


def noise(s):
    n = gaussian_filter(rng.normal(size=(N, N)), s, mode="wrap")
    return n / n.std()


light += .018 * noise(40) + .012 * noise(6)
through += .03 * noise(50)
# pieces of slightly different cloth
side = ((x * 2) % 1)
slant = v + .11 * (side - .5) * np.where(gore % 2 == 0, 1, -1)
piece = np.floor(slant * 5)
shade = rng.normal(size=(2, 8))
light += .016 * shade[gore.astype(int) % 2, np.clip(piece, 0, 7).astype(int)]
through += .03 * shade[1 - gore.astype(int) % 2, np.clip(piece, 0, 7).astype(int)]
# the weave's ripstop threads
rip = np.maximum(line((x * 64) % 1 - .5, .03, .05), line((y * 64) % 1 - .5, .03, .05))
light -= .025 * rip
through -= .05 * rip
# slanting seams
d = (slant * 5 + .5) % 1 - .5
seam = line(d, .014, .012)
light -= .10 * seam
through -= .38 * seam
light += .05 * line(d - .035, .008, .01)
# radial tapes with two rows of stitches
tape = line(1 - u, .030, .012)
light = light * (1 - tape) + .74 * tape
through -= .48 * tape
stitch = line(np.abs(1 - u) - .018, .003, .004) * ((y * 180) % 1 > .35)
light -= .14 * stitch
# hem at the skirt, band at the vent
for edge, w in ((v, .016), (1 - v, .03)):
    e = line(edge, w, .004)
    light = light * (1 - e) + .72 * e
    through = through * (1 - e) + .25 * e
# gathers at the tapes
light -= .05 * np.clip(u - .7, 0, 1) * np.abs(np.sin(y * 210 + 2 * noise(30)))
# a little dirt at the skirt
light -= .05 * np.clip(1 - v / .25, 0, 1) * (.6 + .4 * noise(25)).clip(0, 1.5)
img = np.stack([light, through, np.zeros_like(light)], -1).clip(0, 1)
Image.fromarray((img * 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(sys.argv[1], optimize=True)

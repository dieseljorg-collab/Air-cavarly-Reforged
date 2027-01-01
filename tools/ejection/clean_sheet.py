"""python tools/ejection/clean_sheet.py colour in.png out.png | normal in.png out.png
colour: keeps white things below the point where the game's sun burns them out.
normal: where the bake ran off an edge the normals lie flat or look backwards, which shows as black stitches: turns those
back to straight up, and nothing leans more than 45 degrees."""
import sys
import numpy as np
from PIL import Image

kind, src, dst = sys.argv[1:4]
if kind == "colour":
    a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32)
    hi = a.max(-1, keepdims=True)
    a *= np.where(hi > 170, (170 + (hi - 170) * .25) / np.maximum(hi, 1), 1)
else:
    import bpy
    i = bpy.data.images.load(src)                       # 16 bit, which Pillow would cut up wrongly
    i.colorspace_settings.name = "Non-Color"
    p = np.empty(len(i.pixels), np.float32)
    i.pixels.foreach_get(p)
    n = p.reshape(i.size[1], i.size[0], 4)[::-1, :, :3] * 2 - 1
    n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
    xy, z = n[..., :2].copy(), n[..., 2]
    ln = np.linalg.norm(xy, axis=-1)
    keep = np.clip((z - .25) / .35, 0, 1)               # 0 for those that lie flat or look back
    xy *= (np.minimum(ln, .70) / np.maximum(ln, 1e-6) * keep)[..., None]
    a = np.dstack([xy, np.sqrt(np.maximum(0, 1 - (xy ** 2).sum(-1)))]) * 127.5 + 127.5
Image.fromarray(a.round().clip(0, 255).astype(np.uint8)).save(dst)

"""Cut the reference crops out of the person's UH-1Y three-view.
    python tools/uh1y/make_refs.py <bell-uh-1y.jpg> <out dir>
The crop boxes are the ones uh1y_build.py places as reference images."""
import sys
from PIL import Image
SIDE_CROP = (0, 0, 1900, 700)
TOP_CROP = (0, 700, 1900, 1275)
FRONT_CROP = (1940, 160, 2340, 690)
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
for name, box in (("ref_side", SIDE_CROP), ("ref_top", TOP_CROP), ("ref_front", FRONT_CROP)):
    im.crop(box).save("%s/%s.png" % (out, name))

"""Cut the reference crops out of the person's AH-64 three-view.
    python tools/ah64/make_refs.py <ah64d_threeview.png> <out dir>
The crop boxes are the ones ah64_build.py places as reference images."""
import sys
from PIL import Image
SIDE_CROP = (0, 520, 1200, 912)
TOP_CROP = (40, 40, 1200, 400)
FRONT_CROP = (700, 250, 1110, 640)
src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGB")
for name, box in (("ref_side", SIDE_CROP), ("ref_top", TOP_CROP), ("ref_front", FRONT_CROP)):
    im.crop(box).save("%s/%s.png" % (out, name))

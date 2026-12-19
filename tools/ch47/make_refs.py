"""Cut the reference crops out of the person's CH-47 sheets.
    python tools/ch47/make_refs.py <ch47d_ga_145x1001.png> <ch47d_ga_front.png> <out dir>
The crop boxes are the ones ch47_build.py places as reference images."""
import sys
from PIL import Image
SIDE_CROP = (2700, 1150, 5000, 2250)
TOP_CROP = (2700, 420, 5000, 990)
ga, front, out = sys.argv[1], sys.argv[2], sys.argv[3]
im = Image.open(ga).convert("RGB")
for name, box in (("ref_side", SIDE_CROP), ("ref_top", TOP_CROP)):
    im.crop(box).save("%s/%s.png" % (out, name))
Image.open(front).convert("RGB").save("%s/ref_front.png" % out)

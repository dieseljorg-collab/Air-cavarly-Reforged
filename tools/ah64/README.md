# AH-64A Apache build scripts

Built from code with Blender's Python API, like the CH-47 (tools/ch47) and the UH-1Y (tools/uh1y).

- Reference: the person's AH-64D Longbow three-view (`ah64d_threeview.png`, 1200 x 912, the same
  drawing as R. Lubnin's 1:72 sheet). `make_refs.py` cuts the side/top/front crops.
- Scale 72.9 px/m: the main-to-tail wheelbase is 772 px = 10.59 m; the span and the 1:72 sheet's
  scale bar agree within 1 %. The side view stands level on the ground (row 889).
- Drawing frame: x aft from the TADS nose (px 63), y up from the ground, s to starboard (metres).
  The top view is drawn ~4 % short, so it only gives widths.
- Built as the A model: no mast-mounted radar, the short forward avionics bays (the drawing's long
  EFAB sponson extension is a D feature).

Run headless:

    AH64_REF_DIR=<dir with ref_side/top/front.png> python tools/ah64/build_all.py --preview <out> front34 draw_side
    python tools/ah64/build_all.py --export models/ah64.glb

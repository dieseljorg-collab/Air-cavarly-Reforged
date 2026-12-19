# CH-47D Chinook build scripts

Cloud `bpy` (or the desktop Blender through the MCP bridge) builds the whole model from code:

    CH47_REF_DIR=<dir with ref_side/top/front.png> python tools/ch47/build_all.py --export models/ch47.glb
    python tools/ch47/build_all.py --preview <out dir> front34 rear34 cabin_in draw_side draw_top draw_front

`draw_*` renders line up pixel for pixel with the reference crops (make them with
`make_refs.py`), for overlay checks against the blueprint.

Reference: Boeing general arrangement 145X1001 (YCH-47D / CH-47D) — side, top and front views in
inches — plus a 1:96 three-view with cross-sections A-A, B-B, V-V for the section shapes.
Calibration and frames are in the header of `ch47_lib.py`.

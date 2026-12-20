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

## Cockpits (ah64_cockpit.py)

The imported model's cockpits were a few grey boxes, so `ah64_import.build_all` keeps only its hull
and glass and calls `ah64_cockpit.build`: it strips every body face inside the cockpits that no ray
can reach from outside (keeping the low side walls that show through the half-clear glass edges),
measures the hull's inside with rays from the centre line, and builds both stations from code:
liner, floors, bulkheads, blast shield, inner canopy frames, armoured seats, the pilot's panel (two
MPDs, up-front display, standby gauges, glareshield), the CPG's panel (two MPDs either side of the
TADS sight hood with its handgrips), side consoles, power levers, cyclics, collectives, pedals and
both crew (IHADSS monocles). The MPD screens use a generated 4-page texture atlas (AH64_MFD) and
stay a separate object (AH64_PitScreens) so they keep their UVs.

Screenshots in the game: `xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3
--path . --resolution 1600x720 --script res://tools/ah64_screenshots.gd` (writes /tmp/shots/ah64_*.png).

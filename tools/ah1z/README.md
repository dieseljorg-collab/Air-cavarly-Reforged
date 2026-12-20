# AH-1Z Viper model (tools/ah1z/)

`ah1z_build.py` builds the whole aircraft from scratch in headless Blender (the `bpy` pip
package works; no desktop Blender needed) and exports `models/ah1z.glb`:

    python -I tools/ah1z/ah1z_build.py --export models/ah1z.glb [--preview <dir> [view ...]]

It prints the positions the game preset uses (hub, tail rotor, eyes, gun pivot, pods, Hellfires)
in the Godot model frame. Previews render with Cycles on the CPU (views: side_left, front34,
rear34, top, front, nose, cockpit, pit_side).

Reference: the drawingdatabase.com AH-1Z three-view (bell-ah-1z-viper.gif, 1448 x 1086; project
files ah1z/ref/ah1z_threeview.png). Side view 44.2 px/m, nose px 137.5, ground row 845, fuselage
drawn level; top view 42.5 px/m, nose px 117, centre row 370.5. Drawing frame: x aft from the nose
tip, y up from the ground, s starboard. Model: X = s, Y = 5.45 - x (forward), Z = y.

The mesh helpers (Loft, tube, wing_mesh, materials) are shared with the UH-1Y (tools/uh1y/uh1y_lib.py).
In-game screenshots: `tools/ah1z_screenshots.gd`. Test: `tests/ah1z_test.gd`.

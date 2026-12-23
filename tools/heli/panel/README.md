Measuring painted instrument panels for live overlays (data/cockpits/<model>.json, CockpitPages):

1. Render the panel from a seat: `/tmp/bpyenv/bin/python -I probe.py -- models/<id>.glb <eye x y z (Blender)> <yaw> <pitch> <fov> out.png`
2. Note pixel corners of each painted display (tl, tr, bl, br) and each gauge's centre and a rim point in a spec JSON (see spec_*.json; the eye arguments used are in the table below).
3. `python3 pick.py models/<id>.glb <same eye/yaw/pitch/fov> spec.json > data/cockpits/<model>.json` ray casts the pixels and writes the model-frame placements (Godot frame).

| spec | eye (Blender x y z), yaw, pitch, fov |
|---|---|
| uh60 | 0.0 2.30 2.10, 0, 22, 80 |
| ch47 | 0.0 6.0 2.42, 0, 22, 80 |
| gz (gazelle) | 0.10 0.95 1.55, 0, 16, 36 |
| lb (littlebird) | 0.0 0.70 1.89, 0, 25, 80 |

The Mi-8, Mi-17V-5 and Mi-35M are built with their dials (tools/mil): their JSON is written by the export.

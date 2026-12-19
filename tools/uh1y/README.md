# UH-1Y Venom build scripts

Built from code with Blender's Python API, like the Mi-24 (tools/mi24) and Little Bird.

- `uh1y_lib.py`: drawing frame -> model frame (`D(x, y, s)`), lofts, primitives, booleans.
- `uh1y_build.py`: the build steps (hull, deck, tail, glazing and doors, skids, rotors, ...),
  previews and blueprint overlays (`drawing_view`).
- `build_all.py`: loads both. Headless:

      python -m venv /tmp/bpyenv && /tmp/bpyenv/bin/pip install bpy==5.3.1 pillow
      UH1Y_SCRIPTS=tools/uh1y UH1Y_REF_DIR=<crops> /tmp/bpyenv/bin/python tools/uh1y/build_all.py \
          --preview <out> side_left front34 draw_side draw_top [--blend out.blend] [--export models/uh1y.glb]

  In Blender: `exec(open(r"<dir>/build_all.py").read()); B.build_all()`.
- `make_refs.py`: cuts the side/top/front crops out of the reference three-view.

Reference: the person's UH-1Y three-view (side, top, front with dimensions), 88.7 px/m. Drawing
frame: x aft from the nose tip (px 379.5), y up from sheet row 650, s starboard. The sheet draws the
fuselage level and the ground sloping 4.15 deg: on its skids the Venom sits that much nose-up.

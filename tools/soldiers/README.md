# The soldiers (1988 US Army and Soviet Army)

`models/soldiers.glb`: eleven men on one rig (19 bones, 30 clips), each one skinned mesh of 5,100 to 6,500 triangles with a light version (`_Far`, 1,100) from 30 m on, and one
texture sheet per side in `textures/soldiers/` (colour 2048, normals; material in `scripts/ai/soldier_look.gd`). Which role gets
which man: `FRIENDLY_LOOKS` / `ENEMY_LOOKS` in `scripts/ai/soldier.gd`; which gun: `scripts/ai/weapon_models.gd`.

The body is the MakeHuman base mesh (CC0). The clothes are cut off the body with Blender's own tools and draped by its cloth
simulation, the equipment comes from its modifiers (bevel, solidify, shrinkwrap, subdivision, remesh, decimate), and Cycles bakes
the fine version's colour, contact shade and normals onto the light one.

## Rebuilding

Needs Blender as a Python module (`pip install bpy pillow scipy numpy`) and the MakeHuman data: `pip download anny==0.6.2 --no-deps`,
unzip the wheel, and set `ANNY_DATA` to its `anny/data/mpfb2` folder.

If only poses, clips or the rig change, step 4 is enough: it reads the finished men from `tools/soldiers/parts/`.

1. Cloth, half a minute each: `python garments.py work/US_Jacket.blend US_Jacket`, the same for `US_Trousers`, `SU_Jacket`, `SU_Trousers`.
2. Bake: `python bake.py US work out 2048`, `python bake.py SU work out 2048` (1024 quick: one minute, for a look).
3. `python mend.py out US`, `python mend.py out SU` repairs pixels whose ray missed. Copy `out/US_colour.png` to
   `textures/soldiers/us_colour.png` and so on (the normals at 1024: the phone uses no more), and `out/US.blend`, `out/SU.blend` to `tools/soldiers/parts/`.
   The parachute harness, packs, rucksack and weapons case: `python jump.py out models/jump_gear.glb` (then `JUMP.blend` to `parts/`, the
   textures to `textures/soldiers/jump_*.png`).
4. `python build_soldiers.py models/soldiers.glb`, then `godot --headless --import`.
5. Look: `tools/soldier_screenshots.gd` (`-- lineup heads hold clips`, `-- close <clip> ...`, `-- field` in the game's own light).
6. Winter: `python tools/soldiers/snow.py .` (half a minute) makes `textures/soldiers/us_snow.png` and `su_snow.png`, which say where the white
   oversuit goes (`scripts/ai/winter_paint.gd`). Look: `SNOW=1` before the command in `tools/soldier_screenshots.gd` and
   `tools/vehicles/polish_shots.gd`, and `tools/winter_camo_shot.gd` on the map.

What belongs to whom is in `items.py` (`VARIANTS`), the equipment in `kit.py`, colours and camouflage in `stuffs.py`. The game's sun
bleaches: `SUNLIT` in `stuffs.py` darkens the colours for it.

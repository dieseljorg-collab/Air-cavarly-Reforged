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

## The aircrews

Jets: `models/airman.glb` (sides `AIR`, once with `AIR_TONE=west` and once `raf`, and `AIRE`, the Soviet one with the ZSh-5 and KM-34 mask; gear in
`airman.py` and `aircrew.py`), all clips, and the helicopter crews on foot (`W_Foot`, `E_Foot`). Helicopters and transports:
`models/aircrew.glb` (sides `HW`, `HE`; gear in `aircrew.py`), no clips: `scripts/crew/crew_man.gd` seats each man over the
aircraft model's own simple figure and poses him after it, so a new helicopter only needs the usual `<X>_Pilot` parts.

1. Cloth: `python garments.py work/AIR_Suit.blend AIR_Suit`.
2. `python bake.py HW work out 2048`, `HE` the same, `AIR` and `AIRE` at 1024; then `python mend.py out HW` and so on. `mend.py` writes
   `<side>_sheet.png` (colour, and how dull each thing is in the alpha channel: visors shine, cloth does not) for `textures/soldiers/crew_west_colour.png`, `crew_east`,
   `air_west`, `air_raf`, `air_east`, and `<side>_normal_half.png` for the crews' normals (the jets' keep `<side>_normal.png`). The `.blend` files go to `parts/`.
   Another mix of the same gear (`VARIANTS`) needs no bake: add `men` at the end of the `bake.py` line, half a minute.
3. `SOLDIERS_CREW=1 python build_soldiers.py models/aircrew.glb`, `SOLDIERS_AIR=1 python build_soldiers.py models/airman.glb`, then import.
4. Look: `tools/crew_shots.gd -- <folder> <aircraft ...> [wounded] [dead] [alone] [eyes]`, jets with `tools/ejection/look.gd`.

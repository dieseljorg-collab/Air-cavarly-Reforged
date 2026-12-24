# The 1988 vehicles

Own models for the Germany map, each a module here with its parts, sizes and markings:
`t80bv`, `bmp2`, `bm21`, `d30`, `ural`, `uralfuel`. `kit.py` has what they share (tracks, wheels, lamps ...).

    pip install bpy pillow numpy
    python build.py preview t80bv /tmp/out front_r rear_l     # plain shapes, inside-out faces in red
    python build.py bake t80bv /tmp/bake                      # textures, 1-3 minutes
    python build.py export t80bv /tmp/bake ../../models/vehicles
    godot --headless --path ../.. --import

A new model's two pictures need `compress/mode=2` and `mipmaps/generate=true` in their `.import` files,
then a second import. Sizes come from the drawings and tables of the US Army's Worldwide Equipment Guide
(2001, public release) and photographs on Wikimedia Commons, which were only looked at.

In the game: figures in `scripts/ai/vehicle_brain.gd` (KINDS), artillery and missiles in
`scripts/ai/ground_fire.gd`, running tracks in `scripts/ai/track.gdshader`, the show at the airfield in
`scripts/ai/vehicle_drill.gd`. Pictures: `coldwar_screenshots.gd`. Tests: `tests/coldwar_vehicles_test.gd`,
`tests/vehicle_drill_test.gd`.

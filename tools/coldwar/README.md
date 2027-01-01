# The 1988 vehicles

Own models for the Germany map, each a module here with its parts, sizes and markings:
Soviet `t80bv`, `bmp2`, `btr70`, `brdm2`, `zu23`, `bm21`, `d30`, `ural`, `uralfuel`, `sa8`, `t64b`, `bmp1`, `akatsiya` (2S3 howitzer), `t62`; NATO `m2` (Bradley), `m113`, `humvee`, `m35`, `m49` (fuel truck),
`m102`, `m109`, `m198`, `m167` (towed Vulcan), `tow`, `stores` (ammunition pallet), `bladder` (500 gallon fuel drum),
German `leo2` (Leopard 2), `leo1` (Leopard 1A2), `marder`, `gepard`.
`kit.py` has what they share (tracks, wheels, lamps ...), `us.py` what NATO's share (camouflage, .50, radios ...), `de.py` what the
German ones share (crosses, plates, smoke dischargers, rails ...). The newest eight (from the Leopard 2 on) are shaped with `craft.py`: Blender's own
tools and modifiers (extrude, knife, bevel, boolean, mirror, solidify, cloth folds ...) instead of calculated points.
`mg.py` has every machine gun (NSVT, DShKM, M2HB, MG3, PKT, KPVT, M240), `cast.py` the cast turrets (T-64B, T-80BV, T-62, Leopard 1): a cage after photographs,
rounded with Subdivision, fittings seated on it by ray. Such a turret is widest at its FOOT on the deck; compare its outline with photographs
before a bake. Welded cones (BMP-1, BPU-1) are straight and need a hard edge at the roof.

    pip install bpy pillow numpy
    python build.py preview t80bv /tmp/out front_r rear_l     # plain shapes, inside-out faces in red
    python build.py bake t80bv /tmp/bake                      # textures, 1-3 minutes
    python build.py export t80bv /tmp/bake ../../models/vehicles
    godot --headless --path ../.. --import

What only the player sees from his seat is the mesh "Open" (the driver's hatch and place, a truck's cab and
canvas from inside, the T-80's periscopes); "Shut" is what it stands in for (closed lid, dark windows, rear
flap). `VehicleView.open_up` swaps them, `RideSpots` has the eyes. `OPEN=1` before `preview` shows "Open".
`tools/vehicles/polish_shots.gd` takes close pictures of any vehicle in the game's light, from the seats too.

A new model's two pictures need `compress/mode=2` and `mipmaps/generate=true` in their `.import` files,
then a second import. The Leopard 2, Marder, Gepard, SA-8, M109, 2S3, T-64B and BMP-1 (the BMP-2's hull with its own turret) are built from their published main sizes and general
knowledge, without a drawing. Sizes come from the drawings and tables of the US Army's Worldwide Equipment Guide
(2001, public release) and photographs on Wikimedia Commons, which were only looked at. The M102, M198,
M167 and TOW have no drawing behind them: the Army's published sizes, the rest from general knowledge.

The Gepard and the SA-8 have two radars: the search antenna keeps turning (`VehicleView.TWO_RADARS`).

A rail or strip thinner than about 2 cm gets a dotted shadow in the game: make it thicker.

In the game: figures in `scripts/ai/vehicle_brain.gd` (KINDS), artillery and missiles in
`scripts/ai/ground_fire.gd`, running tracks in `scripts/ai/track.gdshader`, the show at the airfield in
`scripts/ai/vehicle_drill.gd`. `MotorPool.post` puts a crewed vehicle or gun on a position, `Battlefield.post_stinger`
a Stinger team; `AirDefense.for_side` lets them fire at aircraft. Pictures: `coldwar_screenshots.gd`. Tests: `tests/coldwar_vehicles_test.gd`,
`tests/vehicle_drill_test.gd`, `tests/sa8_test.gd`.

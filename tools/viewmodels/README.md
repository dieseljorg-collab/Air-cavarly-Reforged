# The Marine's weapons in first person

`models/marine_viewmodels.glb` and `textures/marine`: M16A2 (with the M203 as parts that can be shown), CAR-15 (GAU-5/A, for the
bailed-out pilot), M249 as in the 1980s, M21 with the ART II scope, each with the hands and sleeves that hold it.
Shapes come from measured photos (scales at the top of each file) and are made with Blender's own modifiers and operators
(bevel, boolean, subdivision, cloth) through `smith.py`.

Needs `pip install bpy==5.3.1 pillow scipy`, and for the hands the MakeHuman data (CC0) from the PyPI wheel `anny` 0.6.2:
`export ANNY_DATA=<unpacked>/anny/data/mpfb2`.

    python stage_hands.py WORK                     # hand and sleeve, bare and gloved: about 1 minute
    python stage_guns.py WORK m16                  # also car15, m249, m21: model, layout, bake, about 4 minutes each
    python stage_hold.py WORK m16                  # closes the hands round the gun (GRIPS and HOLDS in hands.py)
    python check_hands.py WORK                     # skin, sleeves and weapon inside one another, belt outside its box: must say "faults: 0"
    python build.py WORK                           # the glb and the pictures for the game

The hands are closed by a search over everything at once (palm, finger bends, thumb; `Hand.grip`) until skin and weapon touch and
nothing goes in; on a pistol grip the soft palm may press in (`PRESS`) and `wrap` says where the fingertips come to lie. `elbow`,
`touch` and `hang` are the last corrections by hand. After a change look at close-ups from both sides: fingertips, trigger, thumb,
belt, cuffs. If a hand or a magazine moves, see `TO_MAG` in `scripts/marine/marine_viewmodel.gd` (the reload).

Try shapes with a small bake first: `stage_guns.py WORK m16 256 2`.

Names: `VM_<gun>` with children `VM_<gun>_<Part>` (Bolt, Charge, Mag, Cover, Belt, PeepWide, PeepFine, Guard, M203, HandR, HandL,
HandL203) and empties (Muzzle, Ejection, SightWide, SightFine, SightScope). Origin: top of the pistol grip, barrel -Z in the game.
Hands share one layout, so a new look (another sleeve, gloves) is only a new pair of stuffs in `stage_hands.py`.
Materials are made in `scripts/marine/marine_viewmodel.gd`. Pictures: `tools/marine_weapon_shots.gd -- <class>`.

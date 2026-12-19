# Mi-2 Hoplite (enemy gunship)

Imported from "Mil Mi 2 Hopelite" by helijah (Sketchfab Standard licence, see
models/licenses/mi2_model_license.txt). The licence lets the game use it but not publish it as a
file, so **neither the glTF nor models/mi2.glb is committed in the clear**: the repo keeps
`assets/licensed/mi2.glb.enc`, and GitHub Actions decrypts it before building the APK.

Rebuild (cloud bpy, no Blender needed; `pip install bpy` in a venv, ~20 s):

    python -I tools/mi2/mi2_import.py <scene.gltf> --export models/mi2.glb [--preview <dir>]
    tools/licensed_models.sh encrypt <debug.keystore>     # then commit assets/licensed/mi2.glb.enc

Get a plain models/mi2.glb to run the game or tests locally:

    tools/licensed_models.sh decrypt <debug.keystore>

The source glTF is in the project's shared files (mi2/import/). The script splits the rotors, paints
out the Polish chequers, decimates the two 17k-triangle seats, and adds the NR-23 cannon
(Mi2_Cannon_Muzzle / Mi2_Cannon_Flash), the beam with two Mars-2 pods, two crew (Mi2_Pilot,
Mi2_Gunner) and the Rotor_Spin / TailRotor_Spin clips.

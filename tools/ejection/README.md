# Ejection seats and the jets' crews

`models/ejection_seats.glb`: ACES II (F-16C, F-15C, A-10A), K-36DM (MiG-29, Su-24M, Su-17M4R), Mk 10A (Tornado), Mk H7 (RF-4C), GQ-7A (F-104G), KM-1M (MiG-21, MiG-23).
`models/airman.glb`: one airman for all nations (colours: `TONES` in `scripts/people/airman.gd`).

In the game: `CrewSeats` puts seats and men into the player's jet, `Ejection` runs the ejection, `EvadeDirector` takes over on the ground.

## Another jet

One line at the end of its function in `scripts/aircraft/aircraft_def.gd`, after `cockpit_eye` and `cockpit_hide`:
`_ejects("K36", "east", ["Canopy_Node"])`, then `ejection["handles"]` with the places of the firing handles in its full cockpit.
Give the model's simple pilot and seats nodes `<Jet>_Pilot` and `<Jet>_Seats`: they make way for these. Tests: `tests/ejection_test.gd -- <jet>`,
`tests/hud_switches_test.gd -- <jet>` (a finger finds the handle).

## Rebuilding

- Seats: `python tools/ejection/build_seats.py --export models/ejection_seats.glb` (`--look <folder>` for pictures).
- Clips or poses: `SOLDIERS_AIR=1 python tools/soldiers/build_soldiers.py models/airman.glb` (`clips.py`; the man himself: `tools/soldiers/airman.py`).
  A baked sheet goes through `clean_sheet.py`.
- Sounds: `python tools/ejection/sounds.py`.
- Then `godot --headless --import`, and look: `look.gd` (close up in the jets), `film.gd` (the ejection in the game, moment by moment).

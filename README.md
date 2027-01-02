# Aerial Assault

(Formerly Air Cavalry Reforged: the repository and the Android package id
`com.dieseljorg.aircavalryreforged` keep the old name, so new builds install over old ones.)

A mobile (Android) helicopter game, built in Godot 4.5. The first aircraft is a flyable Black Hawk,
modelled in Blender, with on-screen touch controls that drive every animation in the model.

## Getting the model in

`models/blackhawk.glb` is exported from `blackhawk.blend`. After changing the model in Blender, export it again:

1. Open `blackhawk.blend` in Blender, go to the **Scripting** tab and open `tools/export_blackhawk.py`.
2. Set `PROJECT` at the top to this folder, then press **Run Script**.
3. It writes `models/blackhawk.glb` with all 20 animations. Commit that file.

If the file is missing, the game flies a box placeholder so you can still try the controls.

## Controls

| Control | What it does |
| --- | --- |
| Collective slider (far left) | Collective, the "throttle": drag up to climb, it stays where you leave it |
| Pedal bar (bottom left) | Pedals (yaw), springs back to centre |
| Tilt the phone | Cyclic: tip the top away to pitch down and fly forward, tilt right to roll right. The square box bottom right shows the tilt. |
| Cyclic stick | Only appears (bottom right) when TILT is off or the phone has no motion sensor |
| CAMERA (top right) | Cycle chase, cockpit and flyby views. At a door gun it takes you back to the pilot. |
| GUNNER (top right) | Cycle pilot, left door gun, right door gun. At a gun you see through the gunner's eyes; there is no crosshair. The aircraft holds a level hover and its heading while you shoot. |
| SIGHT (top right, Gazelle) | Look through the gunner's roof camera: a steady, zoomable view (ZOOM 1x / 3x / 8x) with a crosshair and a laser dot where it points, the range to it, and a box when it is on a vehicle (the view then follows that vehicle). FIRE launches a missile that flies to the laser dot and follows it if you move the crosshair. An AI pilot flies meanwhile: it stops, holds a hover at least 50 ft up, turns the nose to where you look and backs off to about 600 m from a vehicle you aim at. SIGHT again or CAMERA goes back to the pilot. |
| AIM stick (at a gun) | Round stick bottom right: turns the gun. Swiping on the screen aims too. |
| MENU (top right) | Open or close the helicopter functions panel on the right: |
| &nbsp;&nbsp;ENGINE | Start or stop the engines. The rotors spool up over about 9 s; you can't lift off before. |
| &nbsp;&nbsp;LIGHTS | Nav lights and the flashing anti-collision light |
| &nbsp;&nbsp;COCKPIT L / R, CABIN L / R | Open or close each door |
| &nbsp;&nbsp;ALL DOORS | Open all, or close all if they're all open |
| &nbsp;&nbsp;DROP TROOPS / FAST ROPE / PICK UP | Landed with fit troops aboard: opens the cabin doors and the squad gets out. In a steady 2-25 m hover it reads FAST ROPE and they slide down two ropes. Otherwise it reads PICK UP: land anywhere within 400 m of the squad, during or after the fight, and everyone still standing runs back and boards, carrying the wounded; with more wounded than hands, they go back for the rest. |
| &nbsp;&nbsp;GUNNERS FREE / HOLD | The AI crew on the door guns you are not on (U on a keyboard). Weapons free (the default): they pick out enemies in their arc, the ones shooting at you first, and fire bursts. They miss far more than you do, but rounds cracking past and kicking up dirt pin the enemy, who then shoots back much less. They hold fire near your own troops, never shoot a man who gave up, keep hosing a spot a few seconds after the enemy ducks behind a wall, and leave the last 10 % of each belt for you. The ammo list shows AI on a gun they are manning. HOLD: they leave the guns alone. |
| Radar scope (top left) | Aircraft with a radar warning receiver: your nose is up, each radar stands where it is ("23" = a Shilka). Green searches, amber in a diamond follows you, flashing red has its guns laid; each has its own tone. |
| FLARE | Two flares against a heat seeking missile. They only help in the last 600 m, and hardly at all if you fly straight on: turn as hard as you can while they burn (AGILE turns harder) and throw two or three pairs. Even then some missiles get through. Aircraft with a missile warner throw them by themselves (MENU > SENSORS > FLARES: AUTO), but the turning is up to you. |
| CHAFF, JAM | Beside FLARE while a radar is about. CHAFF often breaks a radar's track. JAM (Apache) makes locks slow and short beyond 600 m, for 25 s before it has to cool; MENU > SENSORS > JAMMER: AUTO starts it by itself. |
| &nbsp;&nbsp;RADAR PRACTICE | Germany map: three Shilkas round the airfield track and lock on to you but fire blanks. Again to end it. |
| &nbsp;&nbsp;AUTO HOVER | Hover hold, like the UH-60M's flight control computer: holds the height above the ground, the spot and the heading. Engage it below about 15 kt and 490 ft; it stops any drift and comes back to where it would have stopped. Moving the cyclic, the pedals or the collective hands control back (the collective lever moves by itself while it flies, as in the real one). Switching to a door gun in a slow hover turns it on for you. |
| &nbsp;&nbsp;ASSIST | On: the stick sets an attitude and letting go levels the aircraft. Off: real rate control. |
| &nbsp;&nbsp;TILT | Tilt steering on or off. Turning it on takes how you hold the phone right then as centre, so tap it twice to re-centre. |
| &nbsp;&nbsp;TILT SETUP | Sensitivity (how far you tilt for full stick), dead zone, invert pitch or roll, gyro steering, vibration, and CENTRE NOW. Saved on the phone. |
| &nbsp;&nbsp;RESET | Back on the pad, engines off |
| Hover box (low down) | Below 50 ft, and while AUTO HOVER is on, a box beside the aircraft shows the drift over the ground (the dot: green when steady, red past 2 m/s), a radar altitude tape to 50 ft and the vertical speed. |
| Drag on empty screen | Look around (at a door gun: aim the gun) |
| FIRE (at a gun) | Hold to fire. The barrels spin up for about 0.35 s first; 3000 rounds per gun, refilled by RESET. |

On a computer: W/S collective, A/D pedals, arrow keys cyclic, E engine, 1-4 doors, 5 all doors,
L lights, H auto hover, T assist, G tilt, C camera, M menu, R reset, Q gun station, F (hold) fire, mouse drag aims, B drop, K gunner sight (F fire, Z zoom).

## Flight physics

On top of lift, drag, ground effect and translational lift, the flight model has:

- **Thrust lag:** the rotor takes about a quarter second to follow the collective.
- **Torque:** more collective than the hover setting swings the nose left, and less swings it right. Hold it with the pedals. ASSIST's heading hold catches it while you're slow with the pedals centred.
- **Vortex ring state:** sinking faster than about 800 ft/min with under about 15 kt of airspeed and power on, the rotor loses up to a third of its lift and shakes. The HUD warns you. Lower the collective and fly forward out of it.
- **Flapback:** the nose wants to rise with speed. ASSIST trims most of it out.
- **Inertia:** pitch, roll and yaw rates build up at a limited rate instead of snapping to the stick.
- **Wind and gusts:** a steady breeze plus gusts that grow with height (`wind` and `turbulence` in `flight_model.gd`).
- **Winter:** the weathers WINTER, SNOWFALL and BLIZZARD (main menu, WEATHER) put the Germany map under snow: ground, roofs, packed side roads, ploughed main roads and runways, frozen lakes, bare trees. Landing on it blows up powder snow. `scripts/weather/winter.gd` says what draws it. Soldiers of both sides wear white oversuits and their vehicles are whitewashed (`scripts/ai/winter_paint.gd`).
- **Gyroscope:** tilt steering blends the gyro with the gravity sensor, so the stick follows the phone without the gravity sensor's lag (TILT SETUP > GYRO STEERING to turn it off).
- **Vibration:** the phone buzzes on touchdown (harder for a firm landing), shudders in vortex ring, buzzes with the door gun and when rounds hit the aircraft.
- **Crashes:** from the first touch until it sits still on its wheels, contact points all over the airframe push against the ground, so a tilted, fast or hard arrival bounces, tips, slides and rolls. Over 3.5 m/s down is a HARD LANDING; over 7 m/s the gear collapses (CRASH LANDING, it may still fly: OK restarts, KEEP FLYING carries on); over 11 m/s on the gear, or 9 m/s on the bare airframe, it's wrecked. Blade tips touching the ground or a hillside is a MAIN ROTOR STRIKE (the blades break, the rotor stops, the aircraft is wrecked); the tail rotor touching is a TAIL ROTOR STRIKE (the nose swings with the torque). Nothing resets by itself: the wreck keeps moving until it stops, and OK, RESTART starts again.
- **Slopes:** on the ground the aircraft sits on the terrain's slope. Too steep with the rotor slowed, and it rolls over.

## The 20 animations and what drives them

| Animation | Driven by |
| --- | --- |
| Collective | Left stick (lever, blade pitch, swashplate height) |
| Cyclic_Pitch, Cyclic_Roll | Phone tilt (both sticks and the swashplate tilt) |
| Pedals | Left stick sideways (pedals and tail blade pitch) |
| Rotor_Spin, TailRotor_Spin | Rotor RPM from the ENGINE button; the RotorBlur disc fades in near full speed |
| Stabilator_Pitch | Airspeed: 40 deg down in the hover, streamlined at cruise |
| CockpitDoor_L/R_Open, CabinDoor_L/R_Open | Door buttons |
| Gauge_Airspeed, Gauge_Altimeter, Gauge_AttitudePitch, Gauge_AttitudeRoll, Gauge_Heading, Gauge_RadarAlt, Gauge_VerticalSpeed, Gauge_Stabilator | Live flight data, pilot and copilot panels |
| Gauge_Clock | The phone's clock |

If tilting pitches or rolls the wrong way on your phone, flip `tilt_pitch_sign` or `tilt_roll_sign` in
`scripts/touch_controls.gd`.

If a lever, needle or ball turns the wrong way, flip its sign on the BlackHawk node
(`cyclic_roll_sign`, `pedal_sign`, `attitude_pitch_sign`, `attitude_roll_sign` in `scripts/helicopter.gd`).

## Code layout

- `scripts/flight_model.gd`: the flight physics, plain math with no scene nodes, so it ports to Unity as-is.
- `scripts/heli_animator.gd`: samples every clip in the model and combines them (several can move one part).
- `scripts/helicopter.gd`: maps controls and flight state onto the animations, lights and rotor blur.
- `scripts/touch_controls.gd`: multi-touch sticks, buttons and HUD, all drawn in code.
- `scripts/heli_camera.gd`, `scripts/world.gd`: cameras and the test range.
- `scripts/gunners/door_gunner.gd`: one door-gun station as a module (see below): aims and fires the M134, spins the barrels, flickers the muzzle flash, keeps the gunner's hands on the grips (two-bone IK) and turns his chest and head with the gun.
- `scripts/door_guns.gd`: the stations on one helicopter: which one you're on, the trigger and the first-person view.
- `scripts/bullets.gd`: the rounds in flight, with gravity drop and air drag, tracers every fifth round and dust where they land.
- `scripts/auto_hover.gd`: AUTO HOVER, engine-free like the flight model.
- `scripts/haptics.gd`: phone vibration.
- `scripts/gun_controls.gd`: the FIRE button, the ammo count and the GUNNER station cycle.
- `scripts/aircraft/gunner_sight.gd`, `scripts/gunners/sight_controls.gd`: the gunner sight camera (any aircraft with `sight_eye` set and missiles fitted), its crosshair, FIRE and ZOOM.

## Door gunner module

Each door gunner (the M134 on its mount plus the seated gunner) is a self-contained scene:
`scenes/gunners/door_gunner_left.tscn` and `door_gunner_right.tscn`, with `DoorGunner` on the root
and its origin at the gun mount. To give another helicopter door gunners, add a Node3D called
`GunnerMount_L` / `GunnerMount_R` to its model where the gun pivot goes; `DoorGuns.new(model)`
puts the modules there. On the Black Hawk they replace the gun and gunner in the glb, at the glb's
own `DoorGun_Mount_L` / `_R`. Aim limits (`yaw_limits_deg`, `pitch_limits_deg`) are on the module.

The scenes are built from `models/blackhawk.glb`. After re-exporting the gunners from Blender, rebuild them:

```
godot --headless --path . --script res://tools/build_gunner_modules.gd
```

At a gun you look through the gunner's eyes: his body moves to render layer 20, which the camera
leaves out, and a copy of just his forearms and hands is drawn instead, so you can't end up inside
his head or chest. The eye turns and tilts with the gun as if he leans over it, so the gun's body
never swings into the view. `tools/gunner_screenshots.gd` takes the view at the corners of the aim range.

## Performance on phones

SETTINGS > GRAPHICS picks LOW, MEDIUM (the default) or HIGH (`scripts/graphics_quality.gd`), and
FPS ON puts a frames-per-second counter at the top of the game screen.

| | LOW | MEDIUM | HIGH |
| --- | --- | --- | --- |
| Sun shadows | off | one cascade to 140 m, only from parts 1.5 m and up | two cascades to 220 m, every part |
| MSAA | off | off | 2x |
| 3D resolution | 70 % | 85 % | 100 % |
| Trees, bushes, small aircraft parts drawn to | 60 % | 85 % | 100 % |
| Frame cap | 30 fps | 60 fps | 60 fps |

What else keeps a big battle cheap, on every setting:

- **Aircraft distance detail** (`AircraftLod`): each aircraft model is 45-100 meshes and up to 250
  draw calls. Parts stop being drawn past a distance that grows with their size (25 cm parts at
  60 m, 1.5 m parts at 380 m, 3.5 m parts at 1.1 km), so wingmen and enemy Mi-8s far off cost
  little.
- **Animation**: `HeliAnimator.apply()` only re-poses parts whose channel moved; AI aircraft skip
  their instruments unless the camera is within 40 m; a door gunner's body (arm IK) is only posed
  within 150 m of the camera; soldiers past their draw range (650 m) are only moved four times a
  second; enemy Mi-8s parked far out of sight are neither simulated nor animated.
- **Battle bookkeeping**: the flag check counts the enemies at every position in one pass.

Measured in the cloud on the free-flight battle south of Haimbach (Black Hawk hovering, 2 wingmen,
3 enemy Mi-8s, 49 soldiers): draw calls 1,346 before, 1,140 on HIGH, 702 on MEDIUM, 581 on LOW;
main-thread CPU per 60 Hz frame about 25 % lower. The biggest single cost left is the player's
own aircraft close up (about 240 draw calls for the Black Hawk): joining its non-moving parts
per material in Blender would cut that most.

Tools: `tools/perf_probe.gd` (CPU per frame, draw calls, what each system costs),
`tools/profile_server.gd` (the GDScript profiler without the editor: per-function times) and
`tools/graphics_screenshots.gd` (the same views at each level). Run them as their headers say;
the probe needs `--fixed-fps 60` for honest CPU numbers headless.

## Building for Android

1. In Godot: **Editor > Manage Export Templates > Download**, then set the Android SDK path and a
   debug keystore under **Editor Settings > Export > Android**.
2. **Project > Export > Android > Export Project** writes `build/AerialAssault.apk`.
   Or connect the phone with USB debugging on and press the Android button at the top right to run it.

## Tests

The aircraft menu's pictures (`assets/ui/aircraft/`) are made from the game's models. After adding or
changing an aircraft run `tools/aircraft_pictures.gd -- <id>` (the command is at its top);
`tests/sides_test.gd` says when one is missing.

```
godot --headless --path . --script res://tests/flight_test.gd
godot --headless --path . --script res://tests/anim_test.gd [-- res://models/blackhawk.glb]
godot --headless --path . --script res://tests/gun_test.gd
godot --headless --path . --script res://tests/crew_gunners_test.gd
godot --headless --path . --script res://tests/damage_test.gd
godot --headless --path . --script res://tests/damage_visuals_test.gd
godot --headless --path . --script res://tests/ballistics_test.gd
godot --headless --path . --script res://tests/terrain_test.gd
godot --headless --path . --script res://tests/hover_test.gd
godot --headless --path . --script res://tests/aids_test.gd
godot --headless --path . --script res://tests/crash_test.gd
godot --headless --path . --script res://tests/obstacle_crash_test.gd
godot --headless --path . --script res://tests/crash_squad_test.gd
godot --headless --path . --script res://tests/audio_test.gd
godot --headless --path . --script res://tests/squad_test.gd
godot --headless --path . --script res://tests/pickup_test.gd
godot --headless --path . --script res://tests/fastrope_test.gd
godot --headless --path . --script res://tests/vehicle_test.gd
godot --headless --path . --script res://tests/mission_test.gd
godot --headless --path . --script res://tests/menu_test.gd
godot --headless --path . --script res://tests/net_proto_test.gd
godot --headless --path . --script res://tests/replay_test.gd
godot --headless --path . --script res://tests/fuel_test.gd
godot --headless --path . --script res://tests/night_test.gd
godot --headless --path . --script res://tests/heli_hunters_test.gd
tools/coop_test.sh        # two games (host + client) over the network on this machine
```

## Dusk and night

MAIN MENU > TIME picks DAY, DUSK, NIGHT or RANDOM for free flight, missions and the campaign
(co-op flies in the host's; the night raid Owl Moon is always at night). At dusk and night the
helicopter MENU gains NVG (green image intensifier with grain; friendly IR strobes show only
through it), LANDING LT (a spotlight under the nose) and ILLUM FLARE (four parachute flares a
sortie, reloaded at the FOB). The enemy sees an unlit aircraft at under half the daytime range;
nav lights, the landing light or a flare overhead give it away. Code: scripts/night/
(TimeOfDay is engine-free; NightWorld draws it).

## Fuel

Every aircraft carries its real fuel load (`fuel_kg` in data/damage/*.json) and burns its real
cruise rate (`fuel_burn_kg_s`) scaled by the power pulled: a quarter at flight idle, 1.6x with the
lever full up, nothing from a dead engine. Real tanks last two hours, so by default (SETTINGS >
FUEL USE: GAME) the engines drink 6x faster: about 23 min for the Black Hawk, 26 for the Mi-8,
21 for the Huey, 22 for the Hind, 18 for the Gazelle and 11 for the Little Bird at cruise.
REALISTIC uses the real rate; OFF never runs dry (leaks still drain the tanks).

- The gauge under the damage diagram shows what is left, how long it lasts at the burn of the
  moment, a yellow tick at BINGO (fuel to fly home to the FOB with a reserve, worked out from
  where you are) and a red one at FUEL LOW (10 %). Both come up on the caution panel with a
  radio call.
- Dry tanks: both engines flame out, the auto hover lets go; lower the collective and autorotate.
- Burnt fuel comes off the weight. MENU > FUEL LOAD (100 / 75 / 50 %) tells the FOB crew how
  full to fill the tanks (or drain them): lighter lifts more, flies less far.

Code: scripts/fuel_plan.gd (engine-free maths), HeliDamageModel (tanks, burn, warnings),
FobService (bingo, refuel), DamageHud (gauge).

## Replay

The game keeps the last minute of your flight. MENU > REPLAY (also on the crash message, the
pause menu and the mission debrief) plays it back from outside: drag the time bar, BACK 10 S,
PAUSE, slow motion (1/2, 1/4) and six cameras (AUTO cuts between chase, flyby, orbit and tower;
or pick CHASE, ORBIT, FLYBY, TOWER, COCKPIT). Drag the picture to look around. Solo, the game
waits while you watch; in co-op it goes on, so REPLAY is only offered on the ground or after a
crash. Only your aircraft is recorded (with its guns, rockets, hits, smoke and fire); soldiers and
vehicles show where they are now. Code: scripts/replay/.

## Co-op

MAIN MENU > CO-OP: one phone hosts, up to three more join on the same Wi-Fi or phone hotspot
(the host's game shows up by itself, or type the address the host's lobby shows). Everyone picks
a helicopter in the lobby; the host taps START and all of them load the map, each on their own
pad at the FOB. Someone joining a game already in flight goes straight in.

- Host-authoritative: the host's game runs the soldiers, vehicles and enemy fire, and sends a
  battle snapshot 10 times a second plus the shots, tracers, blasts and radio calls in between.
  The other games run a mirror `Battlefield` (`mirror = true`) that only draws and plays them.
- Each game flies its own helicopter (no lag on the controls) and sends its state 20 times a
  second; the others draw it as a remote `Helicopter`, played back 0.12 s in the past through
  `SnapshotBuffer` (smooth through jitter and lost packets), with the player's name over it.
- Door-gun rounds and rockets are fired for real on the shooter's screen and sent on; the
  host's copies do the damage. Enemies shoot at whichever aircraft is nearest; the host traces
  rounds at another player's aircraft and sends them to that player's own damage model.
- In co-op the pause menu does not pause (the others keep flying): RESUME or LEAVE GAME. The
  host leaving ends the game for everyone. Co-op uses the free-flight map with its enemies; only the host has
  a squad for now.
- Code: `scripts/net/` (`net_session.gd` is the "Net" autoload and the only file that knows the
  transport, ENet on UDP port 24680, LAN discovery on 24681; `net_proto.gd` packs the messages;
  `snapshot_buffer.gd` interpolates; `coop_world.gd` wires it into the game), menu in
  `scripts/menu/coop_menu.gd`. Protocol and buffer are engine-free for a later move to Unity.
- Internet play needs a relay or matchmaking service in front of `net_session.gd` (phones on
  mobile data cannot accept incoming connections); port-forwarding the host's port works today.

## Title screen and main menu

The game opens on `scenes/title.tscn`: the logo over the Black Hawk hovering beside a village at
dusk (`scripts/menu/title_backdrop.gd`), then TAP TO START for the main menu
(`scripts/menu/title_screen.gd`): MISSIONS (the mission list, which now has a BACK button),
FREE FLIGHT, TILT SETUP (the same panel as in flight), SETTINGS (master, engine & rotor,
guns & battle and radio volumes, vibration) and CREDITS. Volumes are saved in
`user://settings.cfg` (`scripts/menu/game_settings.gd`). Android's back button steps back one
screen, pauses the game in flight, and closes the app from the title screen.

The logo, app icon and boot splash are original artwork drawn as SVG in `tools/logo/`; re-render
them into `assets/ui/` with `node tools/logo/render.js` (needs Playwright's Chromium). Fonts:
Saira Condensed (UI, `assets/fonts/`) and Russo One (logo only), both SIL Open Font Licence.
Screenshots: `tools/title_screenshots.gd`.

## Smoke, fire and flashes

Every puff, flame, spark and trail of the game is drawn in one draw call by `scripts/fx/fx.gd` (a ring of pictures the
shader moves and lights). Call `Fx.burst`, `Fx.hit_ground`, `Fx.gun_smoke`...; put an `FxSource` where something keeps
burning and an `FxTrail` behind anything that flies. The pictures come from `tools/fx/make_fx_atlas.py`.
Test: `tests/fx_test.gd`. Screenshots: `tools/fx_screenshots.gd`.

## Practice enemies in free flight

FREE FLIGHT: ENEMIES on the main menu, or MENU > GAME > PRACTICE ENEMIES in flight (on foot and in a vehicle: RADIO), is a
list of what to practise against: fighters, attack helicopters, bombers, armour, a truck convoy, air defence, infantry and a
VEHICLE BATTLE, in which the player gets a tank of his own. Any of them together, few or many, shooting back or not. New ones
come some seconds after they are beaten, until END. Code: `scripts/practice/`. The list is plain data in
`practice_defs.gd`: a new aircraft or vehicle joins by adding its id to the `kinds` of a set. `practice_director.gd` sends
them, `tools/practice/find_places.gd` finds the fields, `tests/practice_test.gd` tests every set,
`tools/practice_screenshots.gd` takes pictures.

## Paratroopers

`scripts/para/`: `ParaJump` is one man's jump (seat, hook up, door, static line, canopy, landing roll, out of the harness),
`ParaDrop` runs a stick out of a C-130's side doors, `ParaPlayer` is the player's own jump. Three ways to use them:

- Fly the C-130: REQUEST TROOPS at the base, then the DROP button: HOOK UP, GREEN LIGHT, RED LIGHT. 500 ft or more, 150 kt or less.
- CREW > CALL C-130 brings 16 of them to the drop zone, in DEFENSE the map orders 12 for a position.
- Jump yourself: CREW > PLAY AS PARATROOPER, or MARINE with INSERT: PARACHUTE. Tilt or hold LEFT / RIGHT to steer.

Test: `tests/para_drop_test.gd -- drop|limits|call|player|marine`. Pictures: `tools/para_drop_shots.gd`, `tools/para_player_shots.gd`.

## The map

Fulda and its surroundings in 1988, at real scale (`scripts/world/germany_layout.gd`, data in `data/germany/`, made by
`tools/germany/`): towns and villages, woods, rivers, the Autobahn, airfields and the inner German border, with the
forward base (FOB) at the origin. It is the only map.

- `MapLayout.fighting` says whether the enemy of the open game is there. The campaign, MARINE mode and co-op always have
  him, missions, training and DEFENSE bring their own, and free flight follows the switch ENEMIES ROUND THE MAP
  in FREE FLIGHT: ENEMIES on the main menu, on by default (`MapLayout.choose()`, `GameSettings.enemies()`).
- `scripts/world/germany_battle.gd`: the villages and hill outposts that Soviet troops hold round the FOB, the landing
  zones short of them, their heliport, the training ground and the places crews come down.
  `tools/germany/battle_places.gd` checks that these are open, level ground.
- Every house blocks sight and fire for the infantry and stops door-gun rounds; the enemy's own huts, bunkers and
  sandbags can be knocked down (`scripts/world/settlements.gd`, `destructibles.gd`).
- `scripts/world/terrain.gd`: the height grid with lookup, normals and line of sight over hills. Plain data: the flight
  model, the AI (`CombatMath.ground`), bullets and camera all ask it. `map_streamer.gd` loads ground, woods and towns
  round the aircraft.
- Trucks and armour follow the real roads where that is quicker (`scripts/ai/road_router.gd`).
- Tests: `tests/germany_map_test.gd`, `tests/terrain_test.gd`. `tools/screenshots.gd`: set spots with draw-call counts.

### Reconnaissance and night raids (Germany, 1988)

Four missions on the Germany map (`scripts/missions/germany_missions.gd`), each from a small forward base close to
the border.

- **Eyes on the Border, Tank Hunt**: Soviet units stand in fields behind the border, somewhere else every time. Find
  them with the gunner's SIGHT, hold the crosshair on a vehicle until it is identified and press ARTY: six real
  howitzers 7 to 12 km away fire at the laser dot, or one laser-guided round at a time against armour, which needs
  the laser on the vehicle until it hits. High up you are noticed from 3 km, in the treetops from under 1 km; once
  seen, the enemy drives off. `recon_director.gd`, `recon_watch.gd`, `fire_support.gd`.
- **Scud Hunters, Stolen Maps**: put a special forces team down in the dark, stay out of earshot while it does its job
  and pick it up at another landing zone before dawn (the sky really pales). Come too near and the alarm goes.
  `raid_director.gd`, `NightWorld.set_dawn`.
- An aircraft that can't do the job (no sight, no seats) is replaced by the Bo 105 or the Black Hawk; the menu says so.
- Tests: `tests/recon_test.gd`, `tests/raid_test.gd`. Pictures: `tools/recon_screenshots.gd`, `tools/raid_screenshots.gd`.

## Infantry (the squad in the cabin)

Eight soldiers ride in the cabin. Land, press DROP, and they get out of both doors, regroup beside the
aircraft and move on the nearest enemy position (six defenders behind sandbags, huts and
crates). The HUD top left shows how many are aboard, on the ground and down, what they are doing, and
how far the enemy is.

**Fast rope.** No need to land in a hot LZ: hold a steady hover 2-25 m up (drifting under 4 m/s) and press
FAST ROPE (the same button). The doors open, two ropes drop and the squad slides down both sides, one at
a time per rope, about 12 s for all eight from 14 m. Hold the hover until the HUD shows nobody left aboard:
if you drift, climb or descend out of the window, the ones still in the cabin sit back down (the ones on a
rope finish their slide). Press it again in a good hover to send the rest.

**Vehicles.** Two gun trucks wait at the FOB. When the squad is on the ground with nothing to do and the
nearest enemy position is more than 300 m away (and less than 2.5 km), the squad walks to any truck within
250 m, mounts up (a driver, a gunner on the roof gun, passengers) and drives to a point about 220 m short
of it. They get out when they arrive or as soon as they make contact; the gunners stay on the guns and give
covering fire, and the trucks wait there for the next move. So: drop the squad at the FOB, and they drive
themselves to the nearest village. Enemy villages have a technical (a pickup with a machine gun in the bed) crewed by two
of the garrison. When the squad attacks another enemy position within 1.3 km, it drives over as a
reaction force. The truck gunners reach out about 280 m; a technical's gun only about 150 m, a little
further than a machine gunner on foot, so it can't pick the squad off from beyond their sight. Vehicles take hits from the door guns and rifles (the trucks are armoured, the technicals
are not) and from RPG blasts; a destroyed one becomes a wreck that blocks sight, and the people inside may
be killed or wounded.

- `scripts/ai/vehicle_brain.gd`: one vehicle (driving, seats, damage), plain logic with no scene nodes.
- `scripts/ai/motor_pool.gd`: who gets in, where the trucks drive, the reaction force, hits and wrecks.
- `scripts/ai/vehicle_view.gd`: the blocky placeholder models.

**Pickup.** Land anywhere within 400 m of the squad, during or after the fight, and press PICK UP (the same
button). Everyone still standing stops fighting and runs to the nearest cabin door. Half of the hits that
would kill a soldier leave them wounded instead (red marker, lying down, about 3 minutes to live); at a
pickup each wounded soldier gets the nearest buddy, who carries them over the shoulder. If you lift off
before they are in, the ones left behind go back to fighting. Wounded soldiers stay in the cabin at the
next drop; land on the pad to have them treated, and they can fight again.

- `scripts/ai/soldier_brain.gd`: one soldier's decisions, plain logic with no scene nodes (ports to Unity).
  States: riding, dismount, regroup, advance, take cover, engage, board (and carry), guard (enemies), wounded, dead.
  They duck behind cover and stand up to fire bursts, reload, get suppressed by rounds landing close,
  share enemy positions with their team and bound forward from cover to cover.
- `scripts/ai/combat_math.gd`: line of sight, cover spots and hit chance, plain math on boxes.
- `scripts/ai/sight.gd`: what a man can see. Nobody is told where his enemy is. How far he can be made out follows from his colours against the
  ground, trees or sky behind him (so camouflage counts), standing or crouched, still or moving, light and weather, woods and smoke in between,
  and the flash of his shots; then it takes a moment to notice him, longer far off and behind the back. Somebody heard shooting but not seen is only
  known roughly. `scripts/ai/air_watch.gd`: the same for men and gunners looking for aircraft. Radar and hearing are senses of their own.
- `scripts/ai/battlefield.gd`: spawns both sides and the cover, runs the DROP button, orders, gunfire and tracers.
- `scripts/ai/soldier.gd`: the blocky placeholder figure that draws a brain (each role carries its own kit).

**Soldier types** (`SoldierBrain.ROLES`, same for both sides):

| Role | What it does |
| --- | --- |
| Rifleman | Short bursts, as before. |
| Machine gunner | 100-round belt, long bursts, less accurate, keeps heads down hard; slow to reload and to move. |
| RPG gunner | One rocket at a time, long reload; the blast hurts and pins everyone near the impact, behind cover or not. Enemy RPGs also fire at the helicopter: slow rockets, hard to lead, but they hurt. |
| Sniper | Spots and hits out to 220 m, slow single shots. Enemy snipers fire careful single shots at the aircraft. |
| Medic | Runs to a wounded buddy within 70 m and patches them up in about 7 s: back on their feet with half their health. |

The squad has two machine gunners, an RPG gunner, a marksman, a medic and three riflemen. In open
ground with no cover in reach they now rush forward in bounds instead of lying still.
- `tests/terrain_test.gd`: the map (flat pads, river, roads, hills blocking sight, roofs), a drop at LZ FALCON and a fight through Haimbach on uneven ground, and the medic.
- `tests/squad_test.gd`: headless drop, firefight and pick-up. `tests/pickup_test.gd`: pickup away from the pad with wounded. `tests/fastrope_test.gd`: rope drop from a hover. `tests/vehicle_test.gd`: mount up, drive, dismount, reaction force, vehicle damage.

Balance knobs: `ENEMY_COUNT`, `ENEMY_ROLES`, `SQUAD_ROLES` and `enemy_position` in battlefield.gd, `SITES` in germany_battle.gd, `ROLES` in soldier_brain.gd, `hit_chance` in combat_math.gd, and
`skill` in soldier_brain.gd.

## Damage: where you get hit matters

The enemy riflemen shoot at the helicopter: when it is in the air within about 380 m, or sitting on the
ground within 110 m, and they can see it (a rifleman fighting the squad close by keeps at that instead).
They aim ahead of a moving aircraft but usually not far enough, so flying fast and low is safer than hovering.

Every round is traced through the aircraft's **hit zones**, and what it hits decides what happens:

| Zone | Effect |
| --- | --- |
| Fuselage, tail fin | Thin skin: minor, most of the round carries on to whatever is behind it. Only shot to pieces does it matter. |
| Pilot, copilot | Wounded: the controls shake and respond less. Killed: the other pilot takes over after 2.5 s (controls frozen meanwhile). Both killed: the stick slumps and it crashes. |
| No 1, No 2 engine | Each gives half the power; critical gives less; out gives none. Can catch fire and burn out. One engine out: the rotor droops if you pull more than about hover collective, so land with forward speed. |
| Main transmission | Below 60 % it leaks oil: about 30 s of flight before it seizes and the rotor stops. Land before the timer runs out. |
| Main rotor (blades fill ~9 % of the disc), rotor head | Less lift and the airframe shakes; destroyed means no lift. |
| Tail rotor, tail boom | Less pedal authority. Gone (or the boom's drive shaft cut): the main rotor torque spins the nose right. Keep speed up, the fin holds it straight, or chop the power and autorotate. |
| Fuel cells | Hits may leak (self-sealing, so often not); empty tanks stop the engines. |
| Cabin | A round through the cabin may hit one of the troops riding in it. |

With the power gone the rotor now **autorotates**: lower the collective, let it sink with some forward speed
to keep the rotor turning, and flare and raise the lever just before the ground.

The HUD shows a caution panel at the top (amber caution, flashing red warning), a top-down damage diagram
on the left coloured green, yellow, orange, red by zone, the fuel state and who is flying, and the screen edge
flashes red on each hit. Critical and burning zones trail smoke. RESET repairs and refuels.

- `data/damage/blackhawk.json`: the hit zones: boxes and discs in the model's frame, hit points, armour,
  how much of a round passes through, and each system's numbers. **Another helicopter gets damage by writing
  its own file** and pointing `damage_definition` on its Helicopter at it.
- `scripts/damage/heli_damage_model.gd`: traces rounds through the zones and turns damage into effects on the
  flight model, warnings and events. Plain logic with no scene nodes (ports to Unity with the JSON as is).
- `scripts/flight_model.gd`: has damage hooks (`power_available`, `rotor_thrust_scale`, `yaw_authority`,
  `tail_rotor_lost`, `control_authority`, `control_noise`, `rotor_brake`) and engine-out rotor RPM.
- `scripts/ai/enemy_anti_air.gd`: who shoots at the aircraft, when, and with what aim (plain logic).
  `scripts/ai/air_defense.gd` puts those rounds into the scene.
- `scripts/damage/damage_hud.gd`, `scripts/damage/damage_fx.gd`: the caution panel and diagram, the smoke and sparks.

### Snipers and RPG teams: keep moving

Every enemy position also has a **sniper** and an **RPG team** (gunner + loader) whose job is to bring
helicopters down. They are not its defenders (taking the flag doesn't need them dead); when the position
falls they slip out to the high ground 300-450 m away and keep watching the sky.

- The sniper sits at the edge of a village or on a ridge 120-380 m
  from an outpost, and stays there. He aims at **the pilot's seat**, from up to ~800 m, with an SVD.
- The RPG team waits at the village edge or on a ridge. When a helicopter hovers or lands within 900 m they
  **run to get 150-230 m from it** and fire. With the loader alive the next rocket comes about 40 % sooner.
- Every aircraft "settles" while it flies slower than 12 m/s (full after 10 s; drains twice as fast at speed).
  The hunters' aim tightens with it: hovering, about 3 in 4 sniper rounds pass within 1 m of the pilot;
  moving, fewer than 1 in 10. Fast aircraft also leave the RPG teams behind.
- The crew call it out with a bearing and range: `SNIPER E, 320 m - keep moving!`, `RPG launch ...`,
  `RPG team moving on us from ...` (at most once per 45 s each).
- `scripts/ai/heli_hunters.gd` (plain logic: settle, RPG team hunting, ridge finder), spawned by
  `Battlefield._spawn_heli_hunters` (a site may set `"hunters": {"snipers": n, "rpg_teams": n}`), fired through
  `EnemyAntiAir` (`hunter_sniper` / `hunter_rpg` in ROLE_FIRE). `Battlefield.hunters_default = false` turns them
  off for tests. Screenshots: `tools/hunter_screenshots.gd`.

## Sound

`scripts/audio/game_audio.gd` (GameAudio) plays everything: rotor slap pitched to rotor RPM and
heavier with collective and speed, turbine start and whine following engine spool and power,
wind from inside the cabin, the door guns' spin-up, 3000 rpm fire and wind-down, small arms
(rifle, MG, sniper), RPG launches and explosions with the speed-of-sound delay over distance,
rounds hitting the airframe, caution chimes and a warning tone for new red warnings, and radio
calls from the squad and crew. It only listens to signals and state, so gameplay code never
calls it. Buses: Aircraft, Weapons, Battle (compressed), Radio.

All sounds are made by `tools/audio/make_sounds.py` and are CC0; see `audio/LICENSE.md`.

class_name TrainingDefs
extends RefCounted
## TRAINING: short lessons, flown like missions (MissionLogic runs them, MissionDirector sets them
## up), with an instructor's tip under each step. Daylight, clear weather, no enemies anywhere,
## no enemy helicopters. Each lesson starts on the pad with the engine off.
##
## Extra keys on a lesson (see MissionDefs for the rest):
##   training: true (also hides it from the mission list)
##   weather: a WeatherDef preset id the lesson is always flown in
##   range: {at: Vector2, targets: int} - TrainingRange target boards for the gunnery lesson
##
## Every objective here can carry `tip`: one or two short sentences the objective panel shows
## under the step while it is the active one.
##
## Training objective types (MissionLogic), besides insert/pickup/extract/rtb:
##   engine   engine on and the rotor up to speed
##   climb    radar altitude at least `alt` metres
##   hover    `min`..`max` m above the ground, ground speed under `speed` m/s, within `radius` of
##            `at` (when given), for `hold` seconds in a row
##   turn     `degrees` of heading change in total while hovering (`max` m, `speed` m/s)
##   speed    ground speed at least `kt` knots for `hold` seconds
##   fly_to   within `radius` of `at`
##   land     landed within `radius` of `at`, sinking no faster than `sink` m/s at touchdown
##   range    `count` of the range's targets knocked down

## The gunnery range: on the flat, tree-free field in front of the free-flight objective,
## 1.1 km north of the pad.
static func range_center() -> Vector2:
	return MapLayout.approach_field()


static func all() -> Array:
	var pad: Vector2 = MapLayout.FOB
	var viper := GermanyBattle.lz("LZ VIPER")
	var falcon: Vector2 = GermanyBattle.TRAINING_ZONES[1]["center"]
	var engine := {"type": "engine", "text": "Start the engine",
		"tip": "MENU > FLIGHT > ENGINE. Wait until the rotor is at 100 % before you pull up the collective. In the cockpit view: LOOK > START-UP > ALL."}
	return [
		{
			"id": "train_hover", "name": "Lesson 1: Hover", "kind": "Training",
			"training": true, "weather": "clear", "time": "day",
			"briefing": "The hover is the base of everything a helicopter pilot does. Start the engine, lift off gently and hold a steady hover a few metres over the pad. Then turn on the spot with the pedals and put her down softly. Tilt the phone a little at a time: small moves, then wait for the aircraft to answer. AUTO HOVER is off-limits in this lesson.",
			"squad": 0, "default_enemies": false, "zones": GermanyBattle.TRAINING_ZONES, "par_time": 300.0,
			"objectives": [
				engine,
				{"type": "climb", "text": "Lift off to 3 m", "alt": 3.0,
					"tip": "Slide the collective (far left) up slowly until the wheels leave the ground. Keep the phone level."},
				{"type": "hover", "text": "Hold a hover over the pad for 10 s", "at": pad, "radius": 30.0,
					"min": 2.0, "max": 10.0, "speed": 2.0, "hold": 10.0,
					"tip": "Watch the hover box: the dot shows your drift. Tilt the phone toward the centre in small moves and let it settle."},
				{"type": "turn", "text": "Turn 180\u00b0 on the spot", "degrees": 180.0, "max": 12.0, "speed": 3.0,
					"tip": "Slide the pedal bar (bottom left) a little to one side. Gentle pedal, steady height."},
				{"type": "land", "text": "Land softly on the pad", "at": pad, "radius": MissionDefs.PAD_RADIUS, "sink": 2.0,
					"tip": "Lower the collective a little until you sink slowly. Under 2 m/s (400 ft/min) on the tape at touchdown."},
			],
		},
		{
			"id": "train_takeoff", "name": "Lesson 2: Takeoff and circuit", "kind": "Training",
			"training": true, "weather": "clear", "time": "day",
			"briefing": "Take off, climb out, pick up speed and fly a circuit round two waypoints west of the base, then come back and land on the pad. Tip the phone forward to put the nose down and fly; the further you tip, the faster you go. Bank by tilting left and right, and use a little pedal in the turns.",
			"squad": 0, "default_enemies": false, "zones": GermanyBattle.TRAINING_ZONES, "par_time": 360.0,
			"objectives": [
				engine,
				{"type": "climb", "text": "Climb to 50 m", "alt": 50.0,
					"tip": "Lift to a hover first, then a little more collective. Nose slightly down to climb away."},
				{"type": "speed", "text": "Fly at 60 knots for 5 s", "kt": 60.0, "hold": 5.0,
					"tip": "Tip the phone forward. Add some collective as you speed up so you don't sink."},
				{"type": "fly_to", "text": "Fly to waypoint ALPHA", "at": Vector2(-700, -500), "radius": 120.0,
					"tip": "Follow the yellow beacon. Bank gently by tilting the phone, and add a touch of pedal."},
				{"type": "fly_to", "text": "Fly to waypoint BRAVO", "at": Vector2(-700, 450), "radius": 120.0,
					"tip": "Keep your height: when you bank, the nose likes to drop."},
				{"type": "land", "text": "Come back and land on the pad", "at": pad, "radius": MissionDefs.PAD_RADIUS, "sink": 2.5,
					"tip": "Slow down early: tip the phone back to flare, lower the collective, and arrive in a hover over the pad."},
			],
		},
		{
			"id": "train_landing", "name": "Lesson 3: Landing zones", "kind": "Training",
			"training": true, "weather": "clear", "time": "day",
			"briefing": "Most landings out there are in a field, not on a pad. Fly to LZ VIPER, 1 km north, and land inside it, slowly and gently. Then return and land on the pad. A good approach is a long, steady glide: lose height and speed together, and come to a hover before you touch down.",
			"squad": 0, "default_enemies": false, "zones": GermanyBattle.TRAINING_ZONES, "par_time": 360.0,
			"objectives": [
				engine,
				{"type": "fly_to", "text": "Fly toward LZ VIPER", "at": viper, "radius": 300.0,
					"tip": "Climb to about 40 m and head for the beacon."},
				{"type": "land", "text": "Land at LZ VIPER", "at": viper, "radius": 40.0, "sink": 2.0,
					"tip": "Slow down early. The hover box appears under 50 ft: zero the drift, then sink gently."},
				{"type": "land", "text": "Return and land on the pad", "at": pad, "radius": MissionDefs.PAD_RADIUS, "sink": 2.0,
					"tip": "Same again: steady approach, hover, then down."},
				{"type": "land", "text": "Bonus: touch down under 1 m/s on the pad", "at": pad, "radius": MissionDefs.PAD_RADIUS, "sink": 1.0, "optional": true},
			],
		},
		{
			"id": "train_drop", "name": "Lesson 4: Troop drop-off", "kind": "Training",
			"training": true, "weather": "clear", "time": "day",
			"briefing": "Four soldiers are aboard. Fly them to LZ FALCON, land, and drop them off with MENU > CREW > DROP TROOPS. Then pick them up again (land next to them and press PICK UP) and bring everyone back to the pad. Keep the aircraft still on the ground while they get in and out.",
			"squad": 4, "default_enemies": false, "zones": GermanyBattle.TRAINING_ZONES, "par_time": 480.0,
			"objectives": [
				engine,
				{"type": "land", "text": "Land at LZ FALCON", "at": falcon, "radius": 60.0, "sink": 2.5,
					"tip": "LZ FALCON is 1 km east. Approach into the wind if you can."},
				{"type": "insert", "text": "Drop the squad off", "at": falcon, "radius": 90.0, "count": 4,
					"tip": "MENU > CREW > DROP TROOPS. Stay on the ground until all four are out."},
				{"type": "pickup", "text": "Pick the squad up again", "group": "squad", "at": falcon,
					"tip": "Stay landed (or land close to them) and press PICK UP in the CREW tab."},
				{"type": "extract", "text": "Bring them back to the pad", "at": pad,
					"tip": "Land on the pad with all four aboard."},
			],
		},
		{
			"id": "train_gunnery", "name": "Lesson 5: Gunnery", "kind": "Training",
			"training": true, "weather": "clear", "time": "day",
			"briefing": "Eight target boards stand on the range 1.1 km north of the pad. Fly there, hold a hover or fly slow circles beside them, and knock six down from the door guns (GUNNER, top right). At a door gun the aircraft holds a hover by itself. If your helicopter has rockets or a gun of its own, they count too. Then land back on the pad.",
			"squad": 0, "default_enemies": false, "zones": GermanyBattle.TRAINING_ZONES, "par_time": 480.0,
			"range": {"at": range_center(), "targets": 8},
			"objectives": [
				engine,
				{"type": "fly_to", "text": "Fly to the range", "at": range_center(), "radius": 350.0,
					"tip": "Head north for the beacon. Stop 150-250 m to one side of the boards, side on."},
				{"type": "range", "text": "Knock down 6 targets", "count": 6, "at": range_center(),
					"tip": "Tap GUNNER to take a door gun. Aim with the AIM stick, short bursts. Watch the tracers and walk them onto the board."},
				{"type": "range", "text": "Bonus: knock down all 8", "count": 8, "at": range_center(), "optional": true},
				{"type": "rtb", "text": "Return to the pad", "at": pad},
			],
		},
	]

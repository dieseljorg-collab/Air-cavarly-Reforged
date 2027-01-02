class_name AircraftDef
extends RefCounted
## Everything that makes one flyable helicopter different from another: its model, how it
## flies, where its crew, troops and guns sit, its sounds and its weapons.
##
## Helicopter, Battlefield, HeliCamera and GameAudio read the current aircraft's numbers from
## here instead of assuming the Black Hawk. All positions are in the model's frame as Godot
## imports the glb: -Z is the nose, +Y up, +X right, the origin on the ground under the mast.
##
## Add an aircraft: export its glb with NLA clips named like the Black Hawk set (Rotor_Spin,
## TailRotor_Spin, Collective, Cyclic_Pitch/Roll, Pedals, CabinDoor_L/R_Open, Gauge_*), add a
## damage file under data/damage/, and a preset below.

const DEFAULT := "uh60"
## In the order the menu cycles through them.
const ORDER := ["uh60", "uh1b", "uh1y", "ch47", "ch53", "c130", "a10", "f16", "f15", "f104", "tornado", "rf4", "ah64", "ah1z", "bo105", "mi8", "mi17", "gazelle", "gazelle_dg", "mi35", "mig29", "mig23", "mig21", "su24", "su17", "ah6", "mh6"]

var id := DEFAULT
var display_name := "UH-60 BLACK HAWK"
var model_path := "res://models/blackhawk.glb"
var damage_path := "res://data/damage/blackhawk.json"

# --- rotor animation ---------------------------------------------------------------------------
## Rotor_Spin clip cycles per second at 100 % rotor RPM (real rpm / 60 / turns in the clip).
var rotor_cycles_per_second := 1.075
## Nodes scaled down to stubs when a rotor strikes the ground: main rotor first, then tail.
var main_blades: Array[String] = ["Blade_1", "Blade_2", "Blade_3", "Blade_4"]
var tail_blades: Array[String] = ["TailBlade_1", "TailBlade_2", "TailBlade_3", "TailBlade_4"]

# --- doors: menu button -> door clip (0 shut, 1 open) -----------------------------------------
var doors := {
	"door_cockpit_l": "CockpitDoor_L_Open",
	"door_cockpit_r": "CockpitDoor_R_Open",
	"door_cabin_l": "CabinDoor_L_Open",
	"door_cabin_r": "CabinDoor_R_Open",
}
## The two cabin (troop) door clips, left then right: the squad gets in and out through these.
var cabin_doors: Array[String] = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
## The clips the squad waits for to get in and out, when not the two cabin doors (the Chinook's
## ramp). Empty: cabin_doors.
var troop_doors: Array[String] = []
## Paratroopers jump out of its side doors (ParaDrop).
var para_doors := false
## Door clips that start open when the aircraft spawns (a Huey flies with its cabin doors back).
var doors_open_at_start: Array[String] = []
## A door gun can only shoot while the cabin door on its side is open this far.
var gun_needs_door := false
## Rescue hoist: the clip that swings its arm out, the clip that pays the cable out (0 = reeled
## in, 1 = hoist_length out), the node at the cable's top (rays to the ground start there).
## Empty hoist_deploy: no hoist, the HOIST menu item hides.
var hoist_deploy := ""
var hoist_lower := ""
var hoist_node := ""
var hoist_length := 30.0
var hoist_rest := 0.22

# --- aeroplanes ---------------------------------------------------------------------------------------
## Flies on wings (PlaneFlightModel): it needs a runway, has flaps, and cannot hover.
var plane := false
## The clip that raises the landing gear, and how far (0..1) the ramp opens in the air: level, for drops.
var gear_clip := "Gear_Retract"
var ramp_level := 1.0
## The propellers' blades (nodes), which give way to a blurred disc of this radius at speed.
var prop_blades: Array[String] = []
var prop_radius := 2.0
## What the door buttons are called when not after a helicopter's doors.
var door_labels := {}

# --- cargo hook ----------------------------------------------------------------------------------
## Where a sling load hangs (model frame) and the most it may weigh, kg; 0 = no hook. The Huey's limit is
## the DCS cargo script's, the others the real hooks' (8,000 and 26,000 lb).
var hook := Vector3.ZERO
var hook_limit := 0.0

# --- flight model --------------------------------------------------------------------------------
var flight := {
	# UH-60: the agile one. Fast (cruise ~150 kt), lots of power, a stiff articulated rotor
	# with plenty of control power, so it banks hard and answers the stick quickly.
	# UH-60A: two T700-GE-700, 2,828 shp gearbox; drag area 35.1 sq ft
	"rotor": {"blades": 4, "chord": 0.527, "tip_speed": 221.0, "lock": 8.0, "hub": 0.35, "flat_plate": 3.26, "engine_kw": 2326.0, "gearbox_kw": 2109.0},
	"mass": 7500.0, "max_thrust_ratio": 2.0, "spool_up_time": 9.0, "spool_down_time": 16.0,
	"pitch_rate": 1.05, "roll_rate": 1.75, "yaw_rate": 1.2, "response": 3.4,
	"rotor_diameter": 16.4, "thrust_lag": 0.22, "torque_kick": 0.6, "rotor_clockwise": false,
	"inertia": Vector3(52000.0, 50000.0, 8600.0),
	"top_speed_kt": 150.0, "max_assist_pitch": 25.0, "max_assist_bank": 45.0, "agile_pitch": 35.0, "agile_bank": 60.0,
	"max_ang_accel": Vector3(2.4, 1.8, 4.0), "flapback": 0.008, "gust_response": 1.0,
	"main_rotor_center": Vector3(0.0, 3.45, 0.0), "main_rotor_radius": 8.18,
	"tail_rotor_center": Vector3(0.4, 3.5, 10.0), "tail_rotor_radius": 1.68,
	"gear_count": 3,
	"contacts": [
		[Vector3(-1.3, 0.0, -1.25), "gear"], [Vector3(1.3, 0.0, -1.25), "gear"], [Vector3(0.0, 0.0, 7.6), "gear"],
		[Vector3(0.0, 0.6, -4.5), "fuselage"],
		[Vector3(-1.15, 0.5, -3.2), "fuselage"], [Vector3(1.15, 0.5, -3.2), "fuselage"],
		[Vector3(-1.15, 0.5, 2.8), "fuselage"], [Vector3(1.15, 0.5, 2.8), "fuselage"],
		[Vector3(-1.15, 2.2, -2.6), "fuselage"], [Vector3(1.15, 2.2, -2.6), "fuselage"],
		[Vector3(-1.0, 2.5, 1.8), "fuselage"], [Vector3(1.0, 2.5, 1.8), "fuselage"],
		[Vector3(0.0, 3.7, 0.0), "fuselage"],
		[Vector3(0.0, 1.2, 9.6), "tail"], [Vector3(0.07, 4.0, 9.4), "tail"],
		[Vector3(-2.2, 1.3, 9.0), "tail"], [Vector3(2.2, 1.3, 9.0), "tail"],
	],
}

# --- people ----------------------------------------------------------------------------------
var cockpit_eye := Vector3(0.53, 1.82, -2.70)
## Chase camera: distance behind, height above, and the point it looks at (above the origin).
var chase_distance := 18.0
var chase_height := 5.0
var chase_focus := 2.2
## Hidden while you look out of the cockpit (the pilot whose head the camera sits in).
var cockpit_hide: Array[String] = []
## The full cockpit the player gets (data/cockpits/full/<name>.json, see FullPit), "" = none, and the
## model's plain instrument panels it takes the place of while you look out of the cockpit.
var full_pit := ""
## Without a full cockpit: how wide the pilot looks (degrees), and the glass GlassHud draws the head-up display on.
var cockpit_fov := HeliCamera.COCKPIT_FOV
var hud_glass := ""
## How far down he looks at first, radians.
var cockpit_look := -0.10
var full_pit_hides: Array[String] = []
## A jet with real ejection seats (CrewSeats, Ejection), {} = none; set it with _ejects().
##   seat    EjectionSeat's kind: "ACES2", "H7", "MK10", "K36", "GQ7", "KM1"
##   tone    the crew's clothes: "west", "raf", "east" (Airman)
##   tilt    how far the seat leans back, degrees
##   others  where the other crewmen sit, from the pilot's place
##   canopy  the model's glass that flies off first
##   handles where the firing handles are in the full cockpit (the A-10's are controls of its own)
##   plain   the model's simple figures and seats, which these take the place of
var ejection := {}
## Where enemies aim (middle of the cabin).
var aim_point := Vector3(0, 1.4, 0)
## Cabin floor height, the 8 troop seats, the middle of the cabin doors along Z, and where
## fast ropes hang from (left, right).
var cabin_floor := 0.63
var seats: Array[Vector3] = [
	Vector3(-0.5, 0.63, -1.1), Vector3(0.5, 0.63, -1.1),
	Vector3(-0.5, 0.63, -0.35), Vector3(0.5, 0.63, -0.35),
	Vector3(-0.5, 0.63, 0.4), Vector3(0.5, 0.63, 0.4),
	Vector3(-0.5, 0.63, 1.1), Vector3(0.5, 0.63, 1.1),
]
## Optional yaw of each seat (radians about +Y; 0 = facing the nose). Empty: everyone faces
## out of the nearer door.
var seat_yaws: Array[float] = []
var low_roof := false           # room to walk to the door, but only bent double
var low_cabin := false          # no room to stand up inside (or outside benches): straight off the seat and out
var door_z := 0.0
var door_half := 0.5          # troops step out within this distance of door_z
var cabin_half_width := 0.85  # the door sill, from the centreline
var rope_anchors: Array[Vector3] = [Vector3(-1.45, 1.95, 0.0), Vector3(1.45, 1.95, 0.0)]
## Rear-loading aircraft (Chinook): the ramp's hinge on the cabin floor and where its lip rests
## on the ground, on the centreline. ZERO: troops use the side doors.
var ramp_hinge := Vector3.ZERO
var ramp_exit := Vector3.ZERO
## No ramp at the back, only a sill (the Hips' rear clamshells: a gun fills each side door): the
## troops jump off it at ramp_hinge, down to ramp_exit (x = how far to his own side he goes).
var rear_jump := false
## The aisle to that sill, front to back: points on the cabin floor, x = as above.
var aisle: Array[Vector3] = []
## Model nodes hidden in the game (the AI squad rides in the seats instead of these statues).
var hide_nodes: Array[String] = []
var reflex_sight := ""          # the pilot's gunsight glass; ReflexSight draws the reticle on it
var reticle := "xm60"           # its pattern: xm60, pkv, asp17 or sfom
var helmet_sight := ""          # the pilots' helmets show where the rockets will land: ihadss or topowl. No
                                # sight of either kind = the pilot aims by eye
## Full-scale value of each gauge clip (the clip's frame 61). VSI, pitch and roll are centred
## clips: the value is +-this at the ends.
## Retractable landing gear (the Mi-24): GEAR in the menu, clip Gear_Retract (0 down, 1 up).
var retractable_gear := false
var gauges := {"airspeed_kt": 200.0, "altimeter_ft": 10000.0, "vsi_fpm": 4000.0, "pitch_deg": 30.0, "roll_deg": 60.0}

# --- weapons ---------------------------------------------------------------------------------
## Door guns: "m134" uses the ready-made minigun modules; anything else keeps the glb's own
## gun and gunner (DoorGun_* / DoorGunner_Rig_*) and these numbers.
var door_gun := "m134"
var gun := {}      # fire_rate, rounds, muzzle (Vector3 in the gun's pitch frame), spread, spin_up,
                   # round (Ballistics.ROUNDS id), velocity (m/s)
## Rocket pods: muzzles in the model frame, rockets per pod, salvo size.
var rocket_muzzles: Array[Vector3] = []
var rockets_per_pod := 0
var rocket_kind := ""
## A gun fixed to the airframe, fired by the pilot (FixedGun): fire_rate, rounds, round,
## velocity, spread, muzzle (model frame), muzzle_node / flash_node (model nodes),
## depression_deg (harmonised that far below the nose). Empty = none.
var fixed_gun := {}
## Guided missile tubes (HeliMissiles), model frame, fired in this order. Empty = none.
var missile_muzzles: Array[Vector3] = []
var missile_kind := ""
## Model nodes of the missiles on the rails, one per missile_muzzles entry (same order). A missile's
## node is hidden when it is fired and shown again on rearm. Empty: the model shows no missiles.
var missile_nodes: Array[String] = []
## Homing missiles against aircraft, fired by the computer's fighters (FighterJet) in this order: [kind in
## Manpads.TYPES, model node].
var air_missiles: Array = []
## Pictures its reconnaissance cameras hold (JetWeapons "camera"); 0 = it has none.
var cameras := 0
## Extra parts hung on the model when it loads: {"scene": glb path, "name": prefix, "pos": Vector3
## (model frame)}. Nodes named UPK_* in the part are renamed <prefix>_* (UPK_Muzzle -> UPK_L_Muzzle).
var attachments: Array = []
## Geometry cut out of model meshes when it loads, to make room for an attachment: node name ->
## {"min_abs_x": m}: triangles whose middle lies further than that from the centreline go.
var mesh_trim := {}
## The gunner's sight camera (SIGHT button), model frame; Vector3.INF = none.
var sight_eye := Vector3.INF
## The gun station the sight lays and fires (GUN button in the sight), "" = none.
var sight_gun := ""
## The gunner's cockpit display that shows the sight camera (SightDisplay), model frame:
## {"center", "normal" (out of the screen), "up", "size" (Vector2, metres), "eye" (the gunner's
## eye in his seat)}. Empty = no display: the sight fills the whole screen.
var sight_display := {}
## The gunner's screen shows radar targets (the Apache's fire control radar).
var sight_radar := false
## The sight's fields of view (degrees, widest first) and their names; empty = 1x / 3x / 8x.
var sight_fovs: Array = []
var sight_fov_names: Array = []

# --- engine fire protection --------------------------------------------------------------------
## Fire bottles, one name per shot, used in order. The UH-60 has two (MAIN and RESERVE), either
## one discharged into whichever engine's fire handle is pulled. Empty = fire warning lights only
## (the UH-1B has no fixed engine extinguisher: the crew shut the engine down and autorotate).
## Bombs under the wings (AirBombs): their nodes in the model, in the order they are dropped, and what they are.
var bomb_nodes: Array[String] = []
## The pylon each of them hangs on, in the same order.
var bomb_stations: Array[int] = []
var bomb_kind := ""
## Brake parachute (DragChute), {} = none. model, at: its hook, kt: the most it may be opened at, tears_kt: where it rips
## off, cds: drag coefficient times cloth area, m2, size: of the canopy against the F-104's 4.88 m, dye, twin: two of them,
## own_door: the model brings the door (the other jets have _ChuteDoor nodes).
var drag_chute := {}
var fire_bottles: Array[String] = ["MAIN", "RESERVE"]
## Mi-8: the first shot discharges by itself when a fire is detected (AUTO), the second is manual.
var fire_auto_first := false
## Chance one shot puts the fire out.
var fire_bottle_success := 0.8

# --- missile defence ---------------------------------------------------------------------------
## Flares carried (thrown two at a time), whether a missile warner calls launches and lets AUTO
## throw flares, and how hot it looks to a homing missile (1 = a plain turbine exhaust; exhaust
## suppressors make it less). Game values per aircraft id: [flares, warner, heat].
const COUNTERMEASURES := {
	"uh60": [30, true, 0.7], "uh1b": [0, false, 1.0], "uh1y": [60, true, 0.8], "ch47": [60, true, 1.2], "ch53": [0, false, 1.2], "c130": [0, false, 1.4],
	"ah64": [60, true, 0.6], "ah1z": [60, true, 0.75], "mi8": [64, false, 1.0], "mi17": [64, false, 1.0],
	"bo105": [0, false, 0.9], "gazelle": [0, false, 0.9], "gazelle_dg": [0, false, 0.9], "mi35": [64, false, 0.9], "mi24a": [64, false, 0.9],
	"ah6": [30, true, 0.8], "mh6": [30, true, 0.8], "mi2": [0, false, 1.0], "mi6": [0, false, 1.4],
	"mi24v": [64, true, 0.9], "su25": [64, true, 1.1],
	"ah1f": [30, true, 0.8], "f16": [60, true, 1.2], "a10": [120, true, 0.8],
	"f15": [64, true, 1.3], "tornado": [28, true, 1.1], "rf4": [30, true, 1.3], "mig29": [60, true, 1.3], "su24": [48, true, 1.4], "su17": [32, true, 1.3],
	"f104": [0, false, 1.3], "mig21": [0, false, 1.1], "mig23": [0, false, 1.3],
}
var flares := 30
var missile_warner := true
var ir_signature := 0.7

# --- sound -----------------------------------------------------------------------------------
var sounds := {
	"rotor": "rotor_loop", "turbine": "turbine_loop", "start": "turbine_start",
	"gun_loop": "minigun_loop", "gun_spinup": "minigun_spinup", "gun_spindown": "minigun_spindown",
	"rocket": [], "door_open": "", "door_close": "",
}
var blade_hz_in_loop := 16.0     # blade passages per second in the rotor loop at pitch 1
var blade_hz_real := 17.2        # at 100 % rotor RPM
var turbine_pitch_idle := 0.55   # turbine loop pitch at zero RPM, rising to 1.0 at 100 %
var rotor_sound_at := Vector3(0, 3.4, 0)
var engine_sound_at := Vector3(0, 2.3, 0.9)


## The way down the aisle from a seat at `z` to the rear sill, on `side` (-1 left, 1 right), in
## the aircraft's frame (rear_jump aircraft).
func way_aft(z: float, side: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var pts := aisle + ([ramp_hinge] as Array[Vector3])
	for i in pts.size():
		var p := pts[i]
		if p.z <= z:
			continue
		if out.is_empty() and i > 0:
			var q := pts[i - 1]
			out.append(q.lerp(p, clampf((z - q.z) / (p.z - q.z), 0.0, 1.0)))     # off the seat into the aisle
		out.append(p)
	if out.is_empty():
		out.append(ramp_hinge)
	for i in out.size():
		out[i].x *= side
	return out


static func by_id(aircraft_id: String) -> AircraftDef:
	var d := AircraftDef.new()
	match aircraft_id:
		"uh60":
			d._uh60()
		"uh1b":
			d._uh1b()
		"uh1y":
			d._uh1y()
		"ch47":
			d._ch47()
		"ch53":
			d._ch53()
		"c130":
			d._c130()
		"ah64":
			d._ah64()
		"ah1z":
			d._ah1z()
		"bo105":
			d._bo105()
		"mi8":
			d._mi8()
		"mi17":
			d._mi17()
		"gazelle":
			d._gazelle()
		"gazelle_dg":
			d._gazelle()
			d._gazelle_door_guns()
		"mi35", "mi24a":      # mi24a: saves from before the Mi-35M replaced the Mi-24A
			d._mi35()
		"ah6":
			d._little_bird()
		"mh6":
			d._little_bird()
			d._mh6()
		"mi2":
			d._mi2()
		"mi6":
			d._mi6()
		"mi24v":
			d._mi24v()
		"su25":
			d._su25()
		"ah1f":
			d._ah1f()
		"f16":
			d._f16()
		"a10":
			d._a10()
		"f15":
			d._f15()
		"tornado":
			d._tornado()
		"rf4":
			d._rf4()
		"mig29":
			d._mig29()
		"su24":
			d._su24()
		"su17":
			d._su17()
		"f104":
			d._f104()
		"mig21":
			d._mig21()
		"mig23":
			d._mig23()
	var cm: Array = COUNTERMEASURES.get(aircraft_id, [0, false, 1.0])
	d.flares = cm[0]
	d.missile_warner = cm[1]
	d.ir_signature = cm[2]
	return d


static func display_name_of(aircraft_id: String) -> String:
	return by_id(aircraft_id).display_name


## What it is for, from what it carries: troops, rockets or both.
func role_text() -> String:
	var arms := PackedStringArray()
	if not rocket_muzzles.is_empty():
		arms.append("rockets")
	if not missile_muzzles.is_empty():
		arms.append("missiles")
	if not fixed_gun.is_empty():
		arms.append("fixed guns")
	var troops := not seats.is_empty()
	if troops and not arms.is_empty():
		return "ASSAULT TRANSPORT: %d troops, %s" % [seats.size(), ", ".join(arms)]
	if not bomb_nodes.is_empty():
		return "ATTACK AEROPLANE: %d bombs, %s. Needs a runway" % [bomb_nodes.size(), ", ".join(arms)]
	if cameras > 0:
		return "PHOTO JET: cameras for finding the enemy%s. Needs a runway" % (", %d missiles and guns" % air_missiles.size() if not air_missiles.is_empty() else "")
	if not air_missiles.is_empty():
		return "FIGHTER: %d missiles against aircraft, gun. Needs a runway" % air_missiles.size()
	if not arms.is_empty():
		return "ATTACK: " + ", ".join(arms)
	if plane:
		return "TRANSPORT AEROPLANE: %d troops, cargo ramp. Needs a runway" % seats.size()
	if troops:
		return "TROOP TRANSPORT: %d troops" % seats.size()
	return "SCOUT"


## What it is, for sorting the aircraft menu: "attack" or "transport" (helicopters) or "plane".
func kind() -> String:
	if plane:
		return "plane"
	return "attack" if seats.is_empty() or not missile_muzzles.is_empty() else "transport"


## What people call the calibres and the things it carries. The Tornado's Mauser is 27 mm; it fires the 25 mm
## round of Ballistics, the nearest there is.
const CALIBRES := {"762x51": "7.62 mm", "127x108": "12.7 mm", "20x102": "20 mm", "23x115": "23 mm", "25x137": "27 mm", "30x113": "30 mm", "30x165": "30 mm", "30x173": "30 mm"}
const STORES := {"ffar": "70 mm", "hydra70": "70 mm", "s5": "57 mm", "s8": "80 mm", "sneb68": "68 mm",
	"mk82": "Mk 82", "gp1000": "1,000 lb", "fab250": "FAB-250", "fab500": "FAB-500",
	"hot": "HOT", "tow": "TOW", "hellfire": "Hellfire", "ataka": "Ataka", "shturm": "Shturm", "agm65": "Maverick", "kh29": "Kh-29T",
	"aim9": "AIM-9 Sidewinder", "aim7": "AIM-7 Sparrow", "r60": "R-60", "r27": "R-27", "r23": "R-23"}


## Everything it can shoot, drop or photograph with, one entry each.
func arms() -> PackedStringArray:
	var out := PackedStringArray()
	if door_gun != "none":
		if gunner_seats() == 1:
			out.append("%s turret gun" % CALIBRES.get(gun.get("round", ""), "").strip_edges())
		else:
			out.append("2 door miniguns" if door_gun == "m134" else "2 x %s door guns" % CALIBRES.get(gun.get("round", ""), ""))
	if not fixed_gun.is_empty():
		out.append("%s %s" % [CALIBRES.get(fixed_gun["round"], ""), "miniguns" if fixed_gun["round"] == "762x51" else "cannon"])
	if not rocket_muzzles.is_empty():
		out.append("%d x %s rockets" % [rockets_per_pod * rocket_muzzles.size(), STORES.get(rocket_kind, "")])
	if not missile_muzzles.is_empty():
		out.append("%d x %s missiles" % [missile_muzzles.size(), STORES.get(missile_kind, missile_kind.to_upper())])
	var air := {}
	for m: Array in air_missiles:
		air[m[0]] = int(air.get(m[0], 0)) + 1
	for k: String in air:
		out.append("%d x %s" % [air[k], STORES.get(k, k.to_upper())])
	if not bomb_nodes.is_empty():
		out.append("%d x %s bombs" % [bomb_nodes.size(), STORES.get(bomb_kind, "")])
	if cameras > 0:
		out.append("cameras, %d pictures" % cameras)
	return out


## Seats for other players in co-op: one per door gun; one man for a gunship's nose gun and sight,
## or for a sight alone. 0 where the pilot fires everything himself.
func gunner_seats() -> int:
	if door_gun == "none":
		return 1 if sight_eye != Vector3.INF and not missile_muzzles.is_empty() else 0
	var named: Dictionary = gun.get("labels", {})
	return 1 if named.has("L") and not named.has("R") else 2


## The glb is in the project (the Black Hawk always is).
func available() -> bool:
	return ResourceLoader.exists(model_path)


## UH-1H Iroquois, our own model (tools/own/uh1h.py); its id stays uh1b for the saves.
func _uh1b() -> void:
	id = "uh1b"
	display_name = "UH-1H HUEY"
	fire_bottles = []       # FIRE warning light only; a hand extinguisher in the cabin is no use in flight
	model_path = "res://models/uh1b.glb"
	hook = Vector3(0, 0.31, -0.04)
	hook_limit = 1800.0
	damage_path = "res://data/damage/uh1b.json"
	rotor_cycles_per_second = 324.0 / 60.0          # clip = 1 turn; 324 rpm
	main_blades = ["UH1H_Rotor_Blades"]
	tail_blades = ["UH1H_TailRotor_Blades"]
	doors = {
		"door_cockpit_l": "PilotDoor_L_Open",
		"door_cockpit_r": "PilotDoor_R_Open",
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
	}
	doors_open_at_start = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	gun_needs_door = true
	flight = flight.duplicate(true)
	flight.merge({
		# UH-1H with guns and rockets ("Bushranger" fit): light but underpowered (one T53), so it is
		# the slowest (~110 kt) and sits high on the collective. The two-blade teetering rotor
		# has little control power: soft, floaty answers to the stick, a lot of nose-up flapback
		# at speed, and its low weight gets bounced about by gusts.
		# two 21 in blades on a seesaw, T53 with 1,100 shp through the gearbox
		"rotor": {"blades": 2, "chord": 0.533, "tip_speed": 249.0, "lock": 6.5, "hub": 0.0, "flat_plate": 2.3, "engine_kw": 1044.0, "gearbox_kw": 820.0},
		"mass": 4100.0, "max_thrust_ratio": 1.68, "spool_up_time": 11.0, "spool_down_time": 14.0,
		"pitch_rate": 0.9, "roll_rate": 1.3, "yaw_rate": 1.15, "response": 2.7,
		"rotor_diameter": 14.71, "thrust_lag": 0.32, "torque_kick": 0.85,
		"inertia": Vector3(20000.0, 19000.0, 3300.0),
		"top_speed_kt": 114.0, "max_assist_pitch": 20.0, "max_assist_bank": 35.0, "agile_pitch": 30.0, "agile_bank": 55.0,
		"max_ang_accel": Vector3(1.7, 2.3, 2.6), "flapback": 0.014, "gust_response": 1.35,
		"main_rotor_center": Vector3(0.0, 3.715, -0.06), "main_rotor_radius": 7.355,
		"tail_rotor_center": Vector3(-0.4, 3.215, 8.625), "tail_rotor_radius": 1.295,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.25, 0.0, -2.0), "gear"], [Vector3(1.25, 0.0, -2.0), "gear"],
			[Vector3(-1.25, 0.0, 1.0), "gear"], [Vector3(1.25, 0.0, 1.0), "gear"],
			[Vector3(0.0, 1.15, -3.66), "fuselage"], [Vector3(0.0, 0.73, -3.06), "fuselage"],
			[Vector3(-0.6, 0.55, -1.86), "fuselage"], [Vector3(0.6, 0.55, -1.86), "fuselage"],
			[Vector3(-0.6, 0.49, 0.94), "fuselage"], [Vector3(0.6, 0.49, 0.94), "fuselage"],
			[Vector3(-0.8, 2.2, -2.26), "fuselage"], [Vector3(0.8, 2.2, -2.26), "fuselage"],
			[Vector3(-0.8, 2.1, 0.74), "fuselage"], [Vector3(0.8, 2.1, 0.74), "fuselage"],
			[Vector3(0.0, 2.55, 1.74), "fuselage"], [Vector3(0.0, 3.85, -0.06), "fuselage"],
			[Vector3(0.0, 1.55, 8.94), "tail"], [Vector3(0.0, 3.3, 8.94), "tail"],
			[Vector3(-1.39, 1.58, 5.84), "tail"], [Vector3(1.39, 1.58, 5.84), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.55, 1.95, -2.20)
	chase_distance = 15.0
	chase_height = 4.5
	chase_focus = 1.9
	cockpit_hide = ["UH1H_Pilot_R"]
	full_pit = "uh1b"
	full_pit_hides = ["UH1H_PitPanel", "UH1H_Collective_R"]
	aim_point = Vector3(0, 1.4, -0.9)
	cabin_floor = 0.75
	# three on the bench against the transmission, clear of both doors, and three on single seats
	# facing it with their backs to the pilots; the door gunners have the wells aft of them.
	# Seat point = pan - 0.42 (the Sit pose).
	seats = []
	seat_yaws = []
	for row in [[0.772, -0.46, 0.0, 0.56], [0.794, -1.36, PI, 0.485]]:      # height, z, yaw, spacing
		for k: float in [-1.0, 1.0, 0.0]:
			seats.append(Vector3(k * row[3], row[0], row[1]))
			seat_yaws.append(row[2])
	low_roof = true
	door_z = -0.52                 # aft of the fixed post, ahead of the gunner's knees
	door_half = 0.35
	cabin_half_width = 1.10
	rope_anchors = [Vector3(-1.38, 2.10, -0.6), Vector3(1.38, 2.10, -0.6)]
	gauges = {"airspeed_kt": 150.0, "altimeter_ft": 1000.0, "vsi_fpm": 2000.0, "pitch_deg": 30.0, "roll_deg": 30.0}
	door_gun = "m60"
	gun = {"fire_rate": 9.2, "rounds": 1500, "muzzle": Vector3(0.0, 0.035, -0.71), "spread": 0.003, "spin_up": 0.0,
		"round": "762x51", "velocity": 853.0,
		# door shut: the gun is swung aft against the wall, muzzle down
		"stow": {"in": 0.05, "aft": true, "pitch_deg": -62.0}}
	# the M21 system of the gunship Hueys (DCS UH-1H manual, chapter 8.3): an M134 outboard of each
	# rocket pod, fired straight ahead by the pilot through the XM60 sight; 2400 rpm each
	fixed_gun = {"fire_rate": 80.0, "rounds": 6400, "round": "762x51", "velocity": 853.0, "spread": 0.004,
		"muzzle": Vector3(2.085, 0.865, -2.43),
		"muzzle_nodes": ["UH1H_Gun_Muzzle_R", "UH1H_Gun_Muzzle_L"], "flash_nodes": ["UH1H_Gun_Flash_R", "UH1H_Gun_Flash_L"],
		"spin_nodes": ["UH1H_M134_Barrels_R", "UH1H_M134_Barrels_L"], "spin_up": 0.35, "tracer_every": 5,
		"depression_deg": 1.0}
	reflex_sight = "UH1H_Sight_Glass"
	rocket_muzzles = [Vector3(-1.66, 0.56, -2.46), Vector3(1.66, 0.56, -2.46)]
	rockets_per_pod = 19            # an M200 on each side
	rocket_kind = "ffar"
	sounds = {
		"rotor": "uh1b_rotor_loop", "turbine": "uh1b_turbine_loop", "start": "uh1b_startup",
		"gun_loop": "m60_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"cannon_loop": "minigun_loop",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "uh1b_door_open", "door_close": "uh1b_door_close",
	}
	blade_hz_in_loop = 11.0
	blade_hz_real = 10.8
	turbine_pitch_idle = 0.45
	rotor_sound_at = Vector3(0, 3.7, 0)
	engine_sound_at = Vector3(0, 2.3, 1.6)


## UH-1Y Venom (USMC): the modern Huey. Two T700s, a four-blade hingeless composite rotor,
## glass cockpit, GAU-17/A miniguns in the doors, a 7-tube rocket pod on each side, 8 troops.
## Model: tools/uh1y (built from the person's three-view), positions measured off it.
func _uh1y() -> void:
	id = "uh1y"
	display_name = "UH-1Y VENOM"
	fire_bottles = ["MAIN", "RESERVE"]
	model_path = "res://models/uh1y.glb"
	damage_path = "res://data/damage/uh1y.json"
	rotor_cycles_per_second = 330.0 / 60.0          # clip = 1 turn; ~330 rpm
	main_blades = ["UH1Y_MainRotor"]
	tail_blades = ["UH1Y_TailRotor"]
	doors = {
		"door_cockpit_l": "PilotDoor_L_Open",
		"door_cockpit_r": "PilotDoor_R_Open",
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
	}
	doors_open_at_start = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	gun_needs_door = true
	flight = flight.duplicate(true)
	flight.merge({
		# UH-1Y: lighter than a Black Hawk with the same engines, so plenty of power (hot-day
		# margins were the point of the upgrade). The stiff four-blade hingeless rotor answers the
		# stick quickly and crisply, much more than the old two-blade Hueys; cruise ~150 kt.
		# two T700-GE-401C on a 2,625 shp gearbox
		"rotor": {"blades": 4, "chord": 0.635, "tip_speed": 221.0, "lock": 7.0, "hub": 0.6, "flat_plate": 2.6, "engine_kw": 2700.0, "gearbox_kw": 1957.0},
		"mass": 6800.0, "max_thrust_ratio": 1.85, "spool_up_time": 9.0, "spool_down_time": 15.0,
		"pitch_rate": 1.05, "roll_rate": 1.8, "yaw_rate": 1.25, "response": 3.4,
		"rotor_diameter": 14.88, "thrust_lag": 0.2, "torque_kick": 0.6,
		"inertia": Vector3(40000.0, 38000.0, 7000.0),
		"top_speed_kt": 158.0, "max_assist_pitch": 25.0, "max_assist_bank": 45.0, "agile_pitch": 35.0, "agile_bank": 60.0,
		"max_ang_accel": Vector3(2.5, 1.9, 4.2), "flapback": 0.007, "gust_response": 1.05,
		"main_rotor_center": Vector3(0.0, 3.97, 0.0), "main_rotor_radius": 7.44,
		"tail_rotor_center": Vector3(-0.58, 2.98, 8.8), "tail_rotor_radius": 1.485,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.29, 0.0, -2.69), "gear"], [Vector3(1.29, 0.0, -2.69), "gear"],
			[Vector3(-1.29, 0.0, 1.02), "gear"], [Vector3(1.29, 0.0, 1.02), "gear"],
			[Vector3(0.0, 1.1, -4.6), "fuselage"],
			[Vector3(-1.1, 0.55, -3.4), "fuselage"], [Vector3(1.1, 0.55, -3.4), "fuselage"],
			[Vector3(-1.1, 0.45, 0.4), "fuselage"], [Vector3(1.1, 0.45, 0.4), "fuselage"],
			[Vector3(-1.1, 2.2, -2.8), "fuselage"], [Vector3(1.1, 2.2, -2.8), "fuselage"],
			[Vector3(-0.9, 2.4, 0.8), "fuselage"], [Vector3(0.9, 2.4, 0.8), "fuselage"],
			[Vector3(0.0, 3.6, 0.0), "fuselage"],
			[Vector3(0.0, 1.0, 9.14), "tail"], [Vector3(0.0, 3.17, 8.92), "tail"],
			[Vector3(-1.52, 1.49, 7.93), "tail"], [Vector3(1.52, 1.49, 7.93), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.50, 1.96, -2.70)
	helmet_sight = "topowl"
	chase_distance = 17.0
	chase_height = 5.0
	chase_focus = 2.1
	cockpit_hide = ["UH1Y_Pilot_R"]
	full_pit = "uh1y"
	full_pit_hides = ["UH1Y_PitPanel", "UH1Y_Collective_R"]
	aim_point = Vector3(0, 1.4, -1.2)
	cabin_floor = 0.70
	# sling seats round the transmission well: two face forward on its front, three down
	# each side face out of the doors
	seats = [
		Vector3(-0.24, 0.72, -0.64), Vector3(0.24, 0.72, -0.64),
		Vector3(-0.67, 0.68, -0.19), Vector3(-0.67, 0.66, 0.19), Vector3(-0.67, 0.63, 0.56),
		Vector3(0.67, 0.68, -0.19), Vector3(0.67, 0.66, 0.19), Vector3(0.67, 0.63, 0.56),
	]
	seat_yaws = [0.0, 0.0, PI * 0.5, PI * 0.5, PI * 0.5, -PI * 0.5, -PI * 0.5, -PI * 0.5]
	door_z = -0.33
	door_half = 0.8
	cabin_half_width = 1.10
	# fast ropes clip to the floor bars on the door sills
	rope_anchors = [Vector3(-1.04, 0.79, -0.86), Vector3(1.04, 0.79, -0.86)]
	# rescue hoist at the top front corner of the left doorway
	hoist_deploy = "Hoist_Deploy"
	hoist_lower = "Hoist_Lower"
	hoist_node = "UH1Y_HoistCable"
	hide_nodes = []
	gauges = {"airspeed_kt": 200.0, "altimeter_ft": 10000.0, "vsi_fpm": 4000.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	door_gun = "m134"          # GAU-17/A on the crew's pintle mounts (GunnerMount_L/R)
	rocket_muzzles = [Vector3(-1.56, 0.63, 0.21), Vector3(1.56, 0.63, 0.21)]
	rockets_per_pod = 7
	rocket_kind = "hydra70"
	sounds = {
		"rotor": "uh1y_rotor_loop", "turbine": "turbine_loop", "start": "turbine_start",
		"gun_loop": "minigun_loop", "gun_spinup": "minigun_spinup", "gun_spindown": "minigun_spindown",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "bh_door_open", "door_close": "bh_door_close",
	}
	blade_hz_in_loop = 22.0
	blade_hz_real = 22.0
	turbine_pitch_idle = 0.55
	rotor_sound_at = Vector3(0, 3.9, 0)
	engine_sound_at = Vector3(0, 2.7, 1.3)


func _ch47() -> void:
	id = "ch47"
	display_name = "CH-47D CHINOOK"
	fire_bottles = ["MAIN", "RESERVE"]
	model_path = "res://models/ch47.glb"
	hook = Vector3(0, 0.19, 0.32)
	hook_limit = 11800.0
	full_pit = "ch47"
	full_pit_hides = ["CH47_PitPanel", "CH47_Collective_R"]
	damage_path = "res://data/damage/ch47.json"
	rotor_cycles_per_second = 225.0 / 60.0          # clip = 1 turn of both rotors; 225 rpm
	main_blades = ["CH47_RotorF_Blades", "CH47_RotorA_Blades"]
	tail_blades = []
	doors = {
		"door_cabin_l": "CabinDoor_L_Open",     # port gun / escape window
		"door_cabin_r": "CabinDoor_R_Open",     # starboard crew door (upper half up, lower half steps)
		"door_rear": "Ramp_Open",               # loading ramp and the cargo door above it
	}
	cabin_doors = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	troop_doors = ["Ramp_Open"]
	doors_open_at_start = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	gun_needs_door = true
	flight = flight.duplicate(true)
	flight.merge({
		# CH-47D: a heavy lifter with lots of power (two T55s), tandem rotors so no torque to
		# kick the nose round; long and heavy in pitch, slow to roll. Cruise ~130 kt, Vne ~170.
		# two T55-L-712, 7,500 shp together
		"rotor": {"blades": 3, "chord": 0.813, "tip_speed": 215.0, "lock": 8.5, "hub": 0.35, "flat_plate": 4.65, "engine_kw": 5593.0, "gearbox_kw": 5593.0},
		"mass": 15000.0, "max_thrust_ratio": 1.7, "spool_up_time": 15.0, "spool_down_time": 22.0,
		"pitch_rate": 0.7, "roll_rate": 1.2, "yaw_rate": 0.8, "response": 2.4,
		"rotor_diameter": 18.29, "thrust_lag": 0.35, "torque_kick": 0.0,
		"inertia": Vector3(170000.0, 180000.0, 30000.0),
		"top_speed_kt": 165.0, "max_assist_pitch": 20.0, "max_assist_bank": 30.0, "agile_pitch": 25.0, "agile_bank": 45.0,
		"max_ang_accel": Vector3(1.1, 0.9, 1.7), "flapback": 0.008, "gust_response": 0.6,
		# forward and aft rotor hubs (60 ft discs); no tail rotor
		"main_rotor_center": Vector3(0.0, 4.485, -5.79), "main_rotor_radius": 9.15,
		"main_rotor_center_2": Vector3(0.0, 5.53, 6.11), "tandem": true,
		"tail_rotor_center": Vector3(0.0, 5.53, 6.11), "tail_rotor_radius": 0.0,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.60, 0.0, -1.93), "gear"], [Vector3(1.60, 0.0, -1.93), "gear"],
			[Vector3(-1.735, 0.0, 4.89), "gear"], [Vector3(1.735, 0.0, 4.89), "gear"],
			[Vector3(0.0, 1.80, -7.53), "fuselage"], [Vector3(0.0, 1.04, -6.55), "fuselage"],
			[Vector3(0.0, 0.78, -3.56), "fuselage"], [Vector3(0.0, 0.56, 3.44), "fuselage"],
			[Vector3(-1.88, 1.0, 4.2), "fuselage"], [Vector3(1.88, 1.0, 4.2), "fuselage"],
			[Vector3(-1.86, 1.22, -2.75), "fuselage"], [Vector3(1.86, 1.22, -2.75), "fuselage"],
			[Vector3(-1.15, 1.9, -6.1), "fuselage"], [Vector3(1.15, 1.9, -6.1), "fuselage"],
			[Vector3(0.0, 3.25, -6.2), "fuselage"], [Vector3(0.0, 3.27, 0.5), "fuselage"],
			[Vector3(0.0, 4.30, -5.25), "fuselage"], [Vector3(0.0, 5.26, 6.79), "fuselage"],
			[Vector3(-1.65, 3.24, 4.6), "fuselage"], [Vector3(1.65, 3.24, 4.6), "fuselage"],
			[Vector3(0.0, 2.35, 7.95), "tail"], [Vector3(-1.2, 2.1, 7.0), "tail"], [Vector3(1.2, 2.1, 7.0), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.55, 2.552, -6.10)
	chase_distance = 30.0
	chase_height = 8.0
	chase_focus = 3.0
	cockpit_hide = ["CH47_Pilot_R"]
	aim_point = Vector3(0, 2.0, -1.0)
	cabin_floor = 0.98
	# the squad sits on the model's own troop seats along both walls (the bench top falls 0.0323 a
	# metre going aft with the floor), 14 a side, facing in; out over the ramp. The first 8 are the
	# aft ones nearest the ramp, the rest fill forward. The squad starts with 8: more come from the
	# FOB (MENU > REQUEST TROOPS). Seat point = bench top - 0.42 (the Sit pose).
	seats = []
	seat_yaws = []
	for i in 14:
		var z := 3.241 - 0.5197 * i
		var y := 1.294 + 0.0323 * (3.241 - z) - 0.42
		for side: float in [-1.0, 1.0]:
			seats.append(Vector3(side * 0.82, y, z))
			seat_yaws.append(PI * 0.5 * side)       # facing in, as on the UH-60
	door_z = 2.0
	door_half = 2.5
	cabin_half_width = 1.10
	ramp_hinge = Vector3(0.0, 0.84, 4.2)
	ramp_exit = Vector3(0.0, 0.04, 7.75)
	rope_anchors = [Vector3(-0.5, 2.27, 7.835), Vector3(0.5, 2.27, 7.835)]       # rings under the tail, clear of the ramp
	hide_nodes = []
	gauges = {"airspeed_kt": 200.0, "altimeter_ft": 10000.0, "vsi_fpm": 4000.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	door_gun = "m134"          # miniguns at the crew door and the port window (GunnerMount_L/R)
	rocket_muzzles = []
	rockets_per_pod = 0
	sounds = {
		"rotor": "ch47_rotor_loop", "turbine": "turbine_loop", "start": "turbine_start",
		"gun_loop": "minigun_loop", "gun_spinup": "minigun_spinup", "gun_spindown": "minigun_spindown",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "bh_door_open", "door_close": "bh_door_close",
	}
	# two three-blade rotors at 225 rpm: 2 x 11.25 blade passes a second
	blade_hz_in_loop = 22.5
	blade_hz_real = 22.5
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 4.8, 0)
	engine_sound_at = Vector3(0, 3.25, 4.6)


## CH-53G, the West German Army's heavy lifter since 1972, our own model (tools/own/ch53g*.py). Unarmed, as the
## Heeresflieger flew it in 1988: no door guns, no flares. 28 men on the wall seats, vehicles over the ramp,
## 16,000 lb on the hook.
func _ch53() -> void:
	id = "ch53"
	display_name = "CH-53G"
	fire_bottles = ["MAIN", "RESERVE"]
	model_path = "res://models/ch53.glb"
	hook = Vector3(0, 0.14, 0.05)
	hook_limit = 7300.0
	full_pit = "ch53"
	full_pit_hides = ["CH53_PitPanel", "CH53_Collective_R"]
	damage_path = "res://data/damage/ch53.json"
	rotor_cycles_per_second = 185.0 / 60.0          # clip = 1 turn; 185 rpm
	main_blades = ["CH53_Rotor_Blades"]
	tail_blades = ["CH53_TailRotor_Blades"]
	doors = {
		"door_cabin_l": "CabinDoor_L_Open",     # port hatch
		"door_cabin_r": "CabinDoor_R_Open",     # crew door (upper half up, lower half steps)
		"door_rear": "Ramp_Open",               # upper door up into the tail, then the ramp
	}
	cabin_doors = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	troop_doors = ["Ramp_Open"]
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# CH-53G: two T64-GE-7 of 3,925 shp, a 22 m six-blade rotor. Fast for its size (cruise 150 kt; a CH-53
		# has been looped), but there is a lot of it to turn.
		"rotor": {"blades": 6, "chord": 0.66, "tip_speed": 213.0, "lock": 9.0, "hub": 0.35, "flat_plate": 4.5, "engine_kw": 5854.0, "gearbox_kw": 5637.0},
		"mass": 13000.0, "max_thrust_ratio": 1.78, "spool_up_time": 14.0, "spool_down_time": 22.0,
		"pitch_rate": 0.75, "roll_rate": 1.25, "yaw_rate": 0.85, "response": 2.4,
		"rotor_diameter": 22.02, "thrust_lag": 0.32, "torque_kick": 0.5,
		"inertia": Vector3(190000.0, 180000.0, 36000.0),
		"top_speed_kt": 165.0, "max_assist_pitch": 20.0, "max_assist_bank": 32.0, "agile_pitch": 28.0, "agile_bank": 50.0,
		"max_ang_accel": Vector3(1.2, 1.0, 1.9), "flapback": 0.008, "gust_response": 0.6,
		"main_rotor_center": Vector3(0.0, 4.975, 0.0), "main_rotor_radius": 11.01,
		"tail_rotor_center": Vector3(-0.8, 5.225, 13.445), "tail_rotor_radius": 2.44,
		"gear_count": 4,
		"contacts": [
			[Vector3(-0.245, 0.0, -5.885), "gear"], [Vector3(0.245, 0.0, -5.885), "gear"],
			[Vector3(-1.985, 0.0, 2.445), "gear"], [Vector3(1.985, 0.0, 2.445), "gear"],
			[Vector3(0.0, 1.48, -6.43), "fuselage"], [Vector3(0.0, 0.62, -5.9), "fuselage"],
			[Vector3(0.0, 0.52, -3.4), "fuselage"], [Vector3(0.0, 0.52, 4.6), "fuselage"],
			[Vector3(-1.15, 1.9, -5.6), "fuselage"], [Vector3(1.15, 1.9, -5.6), "fuselage"],
			[Vector3(-2.3, 1.2, -1.2), "fuselage"], [Vector3(2.3, 1.2, -1.2), "fuselage"],
			[Vector3(-2.2, 1.1, 2.6), "fuselage"], [Vector3(2.2, 1.1, 2.6), "fuselage"],
			[Vector3(0.0, 3.22, -4.4), "fuselage"], [Vector3(0.0, 4.52, 1.6), "fuselage"],
			[Vector3(-1.6, 3.2, -3.2), "fuselage"], [Vector3(1.6, 3.2, -3.2), "fuselage"],
			[Vector3(0.0, 1.50, 12.35), "tail"], [Vector3(0.0, 5.55, 13.0), "tail"], [Vector3(3.0, 5.75, 13.1), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.56, 2.525, -5.05)
	chase_distance = 32.0
	chase_height = 8.0
	chase_focus = 3.0
	cockpit_hide = ["CH53_Pilot_R"]
	aim_point = Vector3(0, 2.0, 0.0)
	cabin_floor = 0.885
	# 14 a side on the wall benches, facing in, filled from the ramp forward; out over the ramp
	seats = []
	seat_yaws = []
	for i in 14:
		for side: float in [-1.0, 1.0]:
			seats.append(Vector3(side * 0.79, 0.89, 4.15 - 0.52 * i))
			seat_yaws.append(PI * 0.5 * side)
	door_z = 1.0
	door_half = 2.5
	cabin_half_width = 1.10
	ramp_hinge = Vector3(0.0, 0.86, 4.79)
	ramp_exit = Vector3(0.0, 0.04, 8.1)
	rope_anchors = [Vector3(-0.5, 2.42, 8.4), Vector3(0.5, 2.42, 8.4)]       # under the open upper door, clear of the ramp's flaps
	hide_nodes = []
	door_gun = "none"
	gun = {}
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "turbine_loop", "start": "turbine_start",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"rocket": [], "door_open": "bh_door_open", "door_close": "bh_door_close",
	}
	# six blades at 185 rpm = 18.5 blade passes a second (the Mi-8 loop is 15 Hz at pitch 1)
	blade_hz_in_loop = 15.0
	blade_hz_real = 18.5
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 4.8, 0)
	engine_sound_at = Vector3(0, 3.3, -1.0)


## UH-60L, our own model (tools/hawk): the class defaults above are the UH-60's handling; this puts
## its crew, troops, rotors and wheels where the model has them.
func _uh60() -> void:
	model_path = "res://models/uh60.glb"
	hook = Vector3(0, 0.41, 0.42)
	hook_limit = 3600.0
	damage_path = "res://data/damage/uh60.json"
	main_blades = ["UH60_MainRotor"]
	tail_blades = ["UH60_TailRotor"]
	flight = flight.duplicate(true)
	flight["main_rotor_center"] = Vector3(0.0, 3.55, 0.0)
	flight["main_rotor_radius"] = 8.18
	flight["tail_rotor_center"] = Vector3(0.415, 3.692, 9.973)
	flight["tail_rotor_radius"] = 1.68
	flight["contacts"] = [
		[Vector3(-1.34, 0.0, -1.14), "gear"], [Vector3(1.34, 0.0, -1.14), "gear"], [Vector3(0.0, 0.0, 7.72), "gear"],
		[Vector3(0.0, 0.65, -4.4), "fuselage"],
		[Vector3(-1.1, 0.6, -3.0), "fuselage"], [Vector3(1.1, 0.6, -3.0), "fuselage"],
		[Vector3(-1.1, 0.55, 1.8), "fuselage"], [Vector3(1.1, 0.55, 1.8), "fuselage"],
		[Vector3(-1.1, 2.2, -2.6), "fuselage"], [Vector3(1.1, 2.2, -2.6), "fuselage"],
		[Vector3(-1.1, 2.9, 1.8), "fuselage"], [Vector3(1.1, 2.9, 1.8), "fuselage"],
		[Vector3(0.0, 3.8, 0.0), "fuselage"],
		[Vector3(0.0, 0.95, 8.6), "tail"], [Vector3(0.1, 5.2, 9.97), "tail"],
		[Vector3(-2.15, 1.6, 9.4), "tail"], [Vector3(2.15, 1.6, 9.4), "tail"],
	]
	cockpit_eye = Vector3(0.58, 1.86, -2.89)
	cockpit_hide = ["UH60_Pilot_R"]
	full_pit = "uh60"
	full_pit_hides = ["UH60_PitPanel"]
	cabin_floor = 0.745
	# two rows of four facing each other across the doors
	seats = []
	seat_yaws = []
	for row in [[0.734, 1.03, 0.0], [0.751, -0.49, PI]]:      # seat point (pan - 0.42), z, yaw
		for x in [-0.84, 0.84, -0.28, 0.28]:
			seats.append(Vector3(x, row[0], row[1]))
			seat_yaws.append(row[2])
	door_z = 0.0
	door_half = 0.6
	cabin_half_width = 1.12
	rope_anchors = [Vector3(-1.65, 2.22, 0.03), Vector3(1.65, 2.22, 0.03)]  # under the FRIES bars


func _mi8() -> void:
	id = "mi8"
	display_name = "MI-8 HIP"
	# two discharges ("1st" automatic on the fire signal, "2nd" by the crew), shared by both
	# engine bays and the main gearbox compartment
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	fire_auto_first = true
	model_path = "res://models/mi8.glb"
	damage_path = "res://data/damage/mi8.json"
	rotor_cycles_per_second = 192.0 / 60.0 / 4.0       # clip = 4 turns
	main_blades = ["Mi8_MainRotor"]
	tail_blades = ["Mi8_TailRotor"]
	doors = {
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
		"door_rear": "RearDoors_Open",
	}
	doors_open_at_start = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	gun_needs_door = true
	flight = flight.duplicate(true)
	flight.merge({
		# Mi-8: big and heavy. Fast in a straight line (~135 kt) but slow to start a turn and
		# slow to stop one: low rates, a lazy response, a big rotor that takes its time to change
		# thrust. Gusts hardly move it.
		# five 52 cm blades, two TV3-117MT of 1,900 hp
		"rotor": {"blades": 5, "chord": 0.52, "tip_speed": 214.0, "lock": 8.0, "hub": 0.3, "flat_plate": 4.2, "engine_kw": 2795.0, "gearbox_kw": 2795.0},
		"mass": 11100.0, "max_thrust_ratio": 1.75, "spool_up_time": 14.0, "spool_down_time": 22.0,
		"pitch_rate": 0.65, "roll_rate": 0.95, "yaw_rate": 0.75, "response": 2.1,
		"rotor_diameter": 21.3, "thrust_lag": 0.45, "torque_kick": 0.5, "rotor_clockwise": true,
		"inertia": Vector3(100000.0, 95000.0, 16000.0),
		"top_speed_kt": 140.0, "max_assist_pitch": 20.0, "max_assist_bank": 32.0, "agile_pitch": 25.0, "agile_bank": 45.0,
		"max_ang_accel": Vector3(1.2, 0.9, 1.8), "flapback": 0.009, "gust_response": 0.65,
		"main_rotor_center": Vector3(0.0, 4.435, 0.0), "main_rotor_radius": 10.6,
		"tail_rotor_center": Vector3(-0.70, 3.52, 12.717), "tail_rotor_radius": 1.94,
		"gear_count": 3,
		"contacts": [],     # filled in by _hip_contacts()
	}, true)
	flight["contacts"] = _hip_contacts()
	cockpit_eye = Vector3(-0.56, 2.28, -4.19)
	full_pit = "mi8"
	full_pit_hides = ["Mi8_PitPanel", "Mi8_Collective_L"]
	reflex_sight = "Mi8_Sight_Glass"
	reticle = "pkv"
	chase_distance = 22.0
	chase_height = 6.5
	chase_focus = 2.8
	cockpit_hide = ["Mi8_Pilot_L"]
	aim_point = Vector3(0, 1.7, -0.5)
	cabin_floor = 1.0
	# twelve troops on the folding seats along the walls (tools/mil), facing in
	seats = []
	seat_yaws = []
	for k in 6:
		for side: float in [-1.0, 1.0]:
			seats.append(Vector3(side * 0.78, 0.929 - 0.045 * k, -1.724 + 0.578 * k))
			seat_yaws.append(side * PI * 0.5)
	door_z = -2.984
	door_half = 0.42
	cabin_half_width = 1.20
	# a DShK and its gunner fill both side doors: the squad uses the clamshells at the back
	troop_doors = ["RearDoors_Open"]
	rear_jump = true
	aisle = [Vector3(0.25, 1.0, -2.98), Vector3(0.25, 0.65, 1.4)]
	ramp_hinge = Vector3(0.2, 0.64, 1.85)        # the sill between the clamshells
	ramp_exit = Vector3(0.6, 0.0, 3.1)
	rope_anchors = [Vector3(-0.45, 2.2, 2.5), Vector3(0.45, 2.2, 2.5)]
	hide_nodes = []
	# ANIMATIONS_MI8.md: 400 km/h, 3000 m, +-30 m/s, +-30 deg pitch, +-60 deg roll
	gauges = {"airspeed_kt": 216.0, "altimeter_ft": 9843.0, "vsi_fpm": 5906.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	door_gun = "dshk"
	gun = {"fire_rate": 10.0, "rounds": 750, "muzzle": Vector3(0.0, 0.03, -1.21), "spread": 0.004, "spin_up": 0.0,
		"round": "127x108", "velocity": 840.0,
		# door shut: the mount is drawn in from the sill and the barrel laid down along the wall
		"stow": {"in": 0.30, "aft": true, "pitch_deg": -38.0}}
	rocket_muzzles = [Vector3(-2.5, 0.95, -1.72), Vector3(2.5, 0.95, -1.72)]
	rockets_per_pod = 64            # two UB-32 a side on the inner pylons
	rocket_kind = "s5"
	# UPK-23-250 gun pods (twin-barrel GSh-23L, 250 rounds each) on the outer pylons; fired by the pilot with the nose like the Gazelle's cannon, the two pods in turn.
	# Rounds per second are a quarter of the real 3400 rpm per gun: enough tracer for the eye,
	# without a thousand bullets in the air on a phone.
	attachments = [
		{"scene": "res://models/upk23.glb", "name": "UPK_L", "pos": Vector3(-3.39, 1.14, -0.54)},
		{"scene": "res://models/upk23.glb", "name": "UPK_R", "pos": Vector3(3.39, 1.14, -0.54)},
	]
	fixed_gun = {"fire_rate": 40.0, "rounds": 500, "round": "23x115", "velocity": 715.0, "spread": 0.005,
		"muzzle": Vector3(-3.39, 1.01, -2.62), "muzzle_nodes": ["UPK_L_Muzzle", "UPK_R_Muzzle"],
		"flash_nodes": ["UPK_L_Flash", "UPK_R_Flash"], "depression_deg": 1.0, "tracer_every": 4}
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "mi8_turbine_loop", "start": "mi8_turbine_start",
		"gun_loop": "dshk_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"cannon_loop": "m621_burst_loop",
		"rocket": ["s5_rocket_0", "s5_rocket_1"], "door_open": "mi8_door_open", "door_close": "mi8_door_close",
	}
	blade_hz_in_loop = 15.0
	blade_hz_real = 16.0
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 4.4, 0)
	engine_sound_at = Vector3(0, 3.2, -1.9)


func _mi17() -> void:
	id = "mi17"
	display_name = "MI-17V-5 HIP"
	# two discharges ("1st" automatic on the fire signal, "2nd" by the crew), shared by both
	# engine bays and the main gearbox compartment
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	fire_auto_first = true
	model_path = "res://models/mi17.glb"
	damage_path = "res://data/damage/mi17.json"
	rotor_cycles_per_second = 192.0 / 60.0 / 4.0       # clip = 4 turns
	main_blades = ["Mi17_MainRotor"]
	tail_blades = ["Mi17_TailRotor"]
	doors = {
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
		"door_rear": "Ramp_Open",
	}
	doors_open_at_start = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	gun_needs_door = true
	flight = flight.duplicate(true)
	flight.merge({
		# Mi-17: the Mi-8 airframe with TV3-117 engines: the same big, lazy Hip with more power in hand.
		# Mi-8: big and heavy. Fast in a straight line (~135 kt) but slow to start a turn and
		# slow to stop one: low rates, a lazy response, a big rotor that takes its time to change
		# thrust. Gusts hardly move it.
		# two VK-2500
		"rotor": {"blades": 5, "chord": 0.52, "tip_speed": 214.0, "lock": 8.0, "hub": 0.3, "flat_plate": 4.2, "engine_kw": 2942.0, "gearbox_kw": 2942.0},
		"mass": 11500.0, "max_thrust_ratio": 1.85, "spool_up_time": 14.0, "spool_down_time": 22.0,
		"pitch_rate": 0.65, "roll_rate": 0.95, "yaw_rate": 0.75, "response": 2.1,
		"rotor_diameter": 21.3, "thrust_lag": 0.45, "torque_kick": 0.5, "rotor_clockwise": true,
		"inertia": Vector3(100000.0, 95000.0, 16000.0),
		"top_speed_kt": 140.0, "max_assist_pitch": 20.0, "max_assist_bank": 32.0, "agile_pitch": 25.0, "agile_bank": 45.0,
		"max_ang_accel": Vector3(1.2, 0.9, 1.8), "flapback": 0.009, "gust_response": 0.65,
		"main_rotor_center": Vector3(0.0, 4.435, 0.0), "main_rotor_radius": 10.65,
		"tail_rotor_center": Vector3(-0.70, 3.52, 12.717), "tail_rotor_radius": 1.95,
		"gear_count": 3,
		"contacts": [],     # filled in by _hip_contacts()
	}, true)
	flight["contacts"] = _hip_contacts()
	cockpit_eye = Vector3(-0.56, 2.28, -4.19)
	chase_distance = 22.0
	chase_height = 6.5
	chase_focus = 2.8
	cockpit_hide = ["Mi17_Pilot_L"]
	aim_point = Vector3(0, 1.7, -0.5)
	cabin_floor = 1.0
	# twelve troops on the folding seats along the walls (tools/mil), facing in
	seats = []
	seat_yaws = []
	for k in 6:
		for side: float in [-1.0, 1.0]:
			seats.append(Vector3(side * 0.78, 0.929 - 0.045 * k, -1.724 + 0.578 * k))
			seat_yaws.append(side * PI * 0.5)
	door_z = -2.984
	door_half = 0.5
	cabin_half_width = 1.20
	# a DShK and its gunner fill both side doors: the squad walks down the ramp at the back
	troop_doors = ["Ramp_Open"]
	rear_jump = true
	aisle = [Vector3(0.25, 1.0, -2.98), Vector3(0.25, 0.63, 1.9)]
	ramp_hinge = Vector3(0.3, 0.18, 4.6)         # the lip of the lowered ramp: they walk off it
	ramp_exit = Vector3(0.45, 0.0, 5.3)
	rope_anchors = [Vector3(-0.42, 2.0, 4.95), Vector3(0.42, 2.0, 4.95)]
	hide_nodes = []
	# ANIMATIONS_MI8.md: 400 km/h, 3000 m, +-30 m/s, +-30 deg pitch, +-60 deg roll
	gauges = {"airspeed_kt": 216.0, "altimeter_ft": 9843.0, "vsi_fpm": 5906.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	door_gun = "dshk"
	gun = {"fire_rate": 10.0, "rounds": 750, "muzzle": Vector3(0.0, 0.03, -1.21), "spread": 0.004, "spin_up": 0.0,
		"round": "127x108", "velocity": 840.0,
		# door shut: the mount is drawn in from the sill and the barrel laid down along the wall
		"stow": {"in": 0.30, "aft": true, "pitch_deg": -38.0}}
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "mi8_turbine_loop", "start": "mi8_turbine_start",
		"gun_loop": "dshk_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"cannon_loop": "m621_burst_loop",
		"rocket": ["s5_rocket_0", "s5_rocket_1"], "door_open": "mi8_door_open", "door_close": "mi8_door_close",
	}
	blade_hz_in_loop = 15.0
	blade_hz_real = 16.0
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 4.4, 0)
	engine_sound_at = Vector3(0, 3.2, -1.9)


## Both Hips are one airframe (tools/mil/mi17_hull.py).
func _hip_contacts() -> Array:
	return [
		[Vector3(0.0, 0.0, -3.35), "gear"], [Vector3(-2.25, 0.0, 0.89), "gear"], [Vector3(2.25, 0.0, 0.89), "gear"],
		[Vector3(0.0, 1.1, -5.6), "fuselage"],
		[Vector3(-1.2, 1.0, -3.1), "fuselage"], [Vector3(1.2, 1.0, -3.1), "fuselage"],
		[Vector3(-1.2, 0.75, 1.7), "fuselage"], [Vector3(1.2, 0.75, 1.7), "fuselage"],
		[Vector3(-1.2, 2.8, -3.0), "fuselage"], [Vector3(1.2, 2.8, -3.0), "fuselage"],
		[Vector3(-0.8, 3.8, 1.5), "fuselage"], [Vector3(0.8, 3.8, 1.5), "fuselage"],
		[Vector3(0.0, 4.9, 0.0), "fuselage"],
		[Vector3(0.0, 0.93, 10.61), "tail"], [Vector3(0.0, 4.3, 12.8), "tail"],
		[Vector3(-1.8, 2.22, 9.93), "tail"], [Vector3(1.8, 2.22, 9.93), "tail"],
	]


func _gazelle() -> void:
	id = "gazelle"
	display_name = "SA.342M GAZELLE"
	fire_bottles = ["BOTTLE"]          # one engine-bay extinguisher
	model_path = "res://models/gazelle.glb"
	damage_path = "res://data/damage/gazelle.json"
	rotor_cycles_per_second = 378.0 / 60.0         # clip = 1 turn; 378 rpm
	main_blades = ["Gz_MainRotor"]
	tail_blades = ["Gz_Fenestron"]
	doors = {
		"door_cockpit_l": "PilotDoor_L_Open",
		"door_cockpit_r": "PilotDoor_R_Open",
		"door_cabin_l": "RearDoor_L_Open",
		"door_cabin_r": "RearDoor_R_Open",
	}
	cabin_doors = ["RearDoor_L_Open", "RearDoor_R_Open"]
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# Gazelle: the light, nimble scout. ~1.9 t, one Astazou, a stiff hingeless 3-blade rotor:
		# quick to roll and pitch, little inertia, crisp yaw from the fenestron (no tail rotor torque
		# kick), fast for its size (~140 kt) but easily pushed about by gusts.
		# Astazou XIVM
		"rotor": {"blades": 3, "chord": 0.30, "tip_speed": 208.0, "lock": 6.0, "hub": 0.65, "flat_plate": 0.95, "engine_kw": 640.0, "gearbox_kw": 500.0},
		"mass": 1900.0, "max_thrust_ratio": 1.75, "spool_up_time": 7.0, "spool_down_time": 10.0,
		"pitch_rate": 1.25, "roll_rate": 2.1, "yaw_rate": 1.6, "response": 3.9,
		"rotor_diameter": 10.5, "thrust_lag": 0.18, "torque_kick": 0.45, "rotor_clockwise": true,
		"inertia": Vector3(6500.0, 6200.0, 1400.0),
		"top_speed_kt": 140.0, "max_assist_pitch": 25.0, "max_assist_bank": 50.0, "agile_pitch": 40.0, "agile_bank": 70.0,
		"max_ang_accel": Vector3(2.8, 2.2, 4.4), "flapback": 0.007, "gust_response": 1.6,
		"main_rotor_center": Vector3(0.0, 2.79, 0.0), "main_rotor_radius": 5.25,
		"tail_rotor_center": Vector3(0.0, 1.725, 5.815), "tail_rotor_radius": 0.355,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.0, 0.0, -1.55), "gear"], [Vector3(1.0, 0.0, -1.55), "gear"],
			[Vector3(-1.0, 0.0, 0.78), "gear"], [Vector3(1.0, 0.0, 0.78), "gear"],
			[Vector3(0.0, 0.95, -2.80), "fuselage"], [Vector3(0.0, 0.54, -2.30), "fuselage"],
			[Vector3(-0.72, 0.95, -1.5), "fuselage"], [Vector3(0.72, 0.95, -1.5), "fuselage"],
			[Vector3(-0.55, 0.46, -0.9), "fuselage"], [Vector3(0.55, 0.46, -0.9), "fuselage"],
			[Vector3(-0.45, 0.50, 0.5), "fuselage"], [Vector3(0.45, 0.50, 0.5), "fuselage"],
			[Vector3(-0.45, 1.75, -1.4), "fuselage"], [Vector3(0.45, 1.75, -1.4), "fuselage"],
			[Vector3(-1.29, 1.17, 0.3), "fuselage"], [Vector3(1.29, 1.17, 0.3), "fuselage"],
			[Vector3(-0.3, 2.15, 0.9), "fuselage"], [Vector3(0.3, 2.15, 0.9), "fuselage"],
			[Vector3(0.0, 2.92, 0.0), "fuselage"],
			[Vector3(0.0, 0.98, 5.85), "tail"], [Vector3(0.0, 3.2, 6.2), "tail"],
			[Vector3(-0.93, 1.06, 4.8), "tail"], [Vector3(0.93, 1.06, 4.8), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.36, 1.60, -1.56)
	reflex_sight = "Gz_Sight_Glass"
	reticle = "sfom"
	chase_distance = 12.0
	chase_height = 3.8
	chase_focus = 1.6
	cockpit_hide = ["Gz_Pilot_R"]
	aim_point = Vector3(0, 1.15, -0.8)
	cabin_floor = 0.585
	# 3 seats on the rear bench (a 5-seater: 2 crew + 3)
	seats = [Vector3(-0.365, 0.52, -0.595), Vector3(0.0, 0.52, -0.595), Vector3(0.365, 0.52, -0.595)]
	low_cabin = true
	low_roof = true             # and the bench is low: they sit with their knees up
	seat_yaws = [0.0, 0.0, 0.0]
	door_z = -0.64
	door_half = 0.26
	cabin_half_width = 0.72
	rope_anchors = [Vector3(-0.9, 1.75, -0.64), Vector3(0.9, 1.75, -0.64)]
	hide_nodes = ["Gz_Cannon_Flash"]
	gauges = {"airspeed_kt": 200.0, "altimeter_ft": 1000.0, "vsi_fpm": 2000.0, "pitch_deg": 30.0, "roll_deg": 30.0}
	door_gun = "none"
	gun = {}
	# GIAT M621 20 mm under the right outrigger, fixed forward: the pilot aims with the nose.
	# 20x102 HEI, ~750 rds/min, 240 rounds; harmonised a little below the nose so the rounds
	# meet the sight in a shallow dive.
	fixed_gun = {"fire_rate": 12.5, "rounds": 240, "round": "20x102", "velocity": 1005.0, "spread": 0.0035,
		"muzzle": Vector3(1.105, 0.85, -0.35), "muzzle_node": "Gz_Cannon_Muzzle", "flash_node": "Gz_Cannon_Flash",
		"depression_deg": 1.0}
	# 68 mm SNEB, 12 in the pod under the left outrigger (flies like the FFAR)
	rocket_muzzles = [Vector3(-1.105, 0.80, -0.32)]
	rockets_per_pod = 12
	rocket_kind = "sneb68"
	# HOT: 4 wire-guided anti-tank missiles, outer tubes first
	missile_muzzles = [Vector3(-1.215, 1.175, -0.355), Vector3(1.215, 1.175, -0.355), Vector3(-1.0, 1.175, -0.355), Vector3(1.0, 1.175, -0.355)]
	missile_kind = "hot"
	# the camera box on the roof and the gunner's television beside the panel, as in the DCS SA 342M
	sight_eye = Vector3(-0.275, 2.26, -1.61)
	sight_display = {"center": Vector3(-0.2835, 1.4508, -2.0777), "normal": Vector3(0.0, 0.1045, 0.9945),
		"up": Vector3(0.0, 0.9945, -0.1045), "size": Vector2(0.188, 0.148), "eye": Vector3(-0.36, 1.60, -1.56), "sensor": "VIVIANE",
		"monochrome": true}
	sounds = {
		"rotor": "gazelle_rotor_loop", "turbine": "gazelle_turbine_loop", "start": "gazelle_startup",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"cannon_loop": "m621_burst_loop", "missile": "hot_launch",
		"rocket": ["sneb_rocket_0", "sneb_rocket_1"], "door_open": "gazelle_door_open", "door_close": "gazelle_door_close",
	}
	blade_hz_in_loop = 19.0
	blade_hz_real = 18.9         # 3 blades x 378 rpm
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 2.8, 0)
	engine_sound_at = Vector3(0, 1.9, 1.3)
	# the door-gunner fit (gunners, seat, guns) is in the glb; the troop carrier hides it
	hide_nodes.append("Gz_DoorGuns")


## Bo 105 PAH-1, the West German Army's tank hunter of 1980-2006, our own model (tools/own/bo105*.py). Pilot
## to starboard, the gunner to port behind the roof sight; six HOT on the outriggers and no gun. The cabin
## behind the seats is full of missile electronics, so it carries no troops.
func _bo105() -> void:
	id = "bo105"
	display_name = "BO 105 PAH-1"
	fire_bottles = []          # fire lamps and fuel shut-off levers, no engine extinguisher
	model_path = "res://models/bo105.glb"
	damage_path = "res://data/damage/bo105.json"
	rotor_cycles_per_second = 424.0 / 60.0         # clip = 1 turn; 424 rpm
	main_blades = ["Bo_MainRotor"]
	tail_blades = ["Bo_TailRotor"]
	doors = {
		"door_cockpit_l": "PilotDoor_L_Open",
		"door_cockpit_r": "PilotDoor_R_Open",
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
	}
	cabin_doors = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# Bo 105 PAH-1: 2.4 t with six HOT, two Allison 250-C20B. The hingeless titanium rotor head makes it
		# answer the stick at once (it loops and rolls), but the missiles' drag holds it to ~125 kt.
		# two Allison 250-C20B
		"rotor": {"blades": 4, "chord": 0.27, "tip_speed": 218.0, "lock": 5.5, "hub": 0.75, "flat_plate": 1.45, "engine_kw": 626.0, "gearbox_kw": 590.0},
		"mass": 2380.0, "max_thrust_ratio": 1.72, "spool_up_time": 7.0, "spool_down_time": 10.0,
		"pitch_rate": 1.35, "roll_rate": 2.2, "yaw_rate": 1.5, "response": 4.4,
		"rotor_diameter": 9.84, "thrust_lag": 0.16, "torque_kick": 0.6,
		"inertia": Vector3(7600.0, 7200.0, 1700.0),
		"top_speed_kt": 125.0, "max_assist_pitch": 25.0, "max_assist_bank": 50.0, "agile_pitch": 45.0, "agile_bank": 75.0,
		"max_ang_accel": Vector3(3.2, 2.2, 4.8), "flapback": 0.007, "gust_response": 1.4,
		"main_rotor_center": Vector3(0.0, 2.82, 0.0), "main_rotor_radius": 4.92,
		"tail_rotor_center": Vector3(-0.3175, 3.01, 5.99), "tail_rotor_radius": 0.95,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.25, 0.0, -1.46), "gear"], [Vector3(1.25, 0.0, -1.46), "gear"],
			[Vector3(-1.25, 0.0, 0.62), "gear"], [Vector3(1.25, 0.0, 0.62), "gear"],
			[Vector3(0.0, 1.10, -2.35), "fuselage"], [Vector3(0.0, 0.58, -1.75), "fuselage"],
			[Vector3(-0.72, 1.05, -1.5), "fuselage"], [Vector3(0.72, 1.05, -1.5), "fuselage"],
			[Vector3(-0.60, 0.56, -0.8), "fuselage"], [Vector3(0.60, 0.56, -0.8), "fuselage"],
			[Vector3(-0.55, 0.60, 0.8), "fuselage"], [Vector3(0.55, 0.60, 0.8), "fuselage"],
			[Vector3(-0.50, 1.88, -1.2), "fuselage"], [Vector3(0.50, 1.88, -1.2), "fuselage"],
			[Vector3(-1.62, 0.85, 0.2), "fuselage"], [Vector3(1.62, 0.85, 0.2), "fuselage"],
			[Vector3(-0.35, 2.38, 0.5), "fuselage"], [Vector3(0.35, 2.38, 0.5), "fuselage"],
			[Vector3(0.0, 2.95, 0.0), "fuselage"],
			[Vector3(0.0, 1.76, 4.8), "tail"], [Vector3(0.0, 2.98, 6.0), "tail"],
			[Vector3(-1.28, 1.56, 4.62), "tail"], [Vector3(1.28, 1.56, 4.62), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.415, 1.735, -1.21)
	chase_distance = 12.0
	chase_height = 3.8
	chase_focus = 1.7
	cockpit_hide = ["Bo_Pilot_R"]
	full_pit = "bo105"
	full_pit_hides = ["Bo_PitPanel", "Bo_Collective_R"]
	aim_point = Vector3(0, 1.25, -0.8)
	cabin_floor = 0.66
	seats = []                  # the missile racks fill the cabin
	door_z = -0.67
	door_half = 0.26
	cabin_half_width = 0.75
	rope_anchors = [Vector3(-0.95, 1.8, -0.67), Vector3(0.95, 1.8, -0.67)]
	hide_nodes = []
	gauges = {"airspeed_kt": 140.0, "altimeter_ft": 1000.0, "vsi_fpm": 3000.0, "pitch_deg": 30.0, "roll_deg": 30.0}
	door_gun = "none"
	gun = {}
	# six HOT, fired from the outer tubes inward, left and right in turn
	missile_muzzles = [Vector3(-1.59, 0.93, -0.35), Vector3(1.59, 0.93, -0.35), Vector3(-1.44, 1.115, -0.35),
		Vector3(1.44, 1.115, -0.35), Vector3(-1.29, 1.30, -0.35), Vector3(1.29, 1.30, -0.35)]
	missile_kind = "hot"
	# the APX M397 on the roof: a glass sight with 3x and 10x, no television
	sight_eye = Vector3(-0.355, 2.285, -1.24)
	sounds = {
		"rotor": "uh1y_rotor_loop", "turbine": "littlebird_turbine_loop", "start": "littlebird_startup",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"missile": "hot_launch",
		"rocket": [], "door_open": "gazelle_door_open", "door_close": "gazelle_door_close",
	}
	# four blades at 424 rpm = 28.3 blade passes a second (the UH-1Y loop is 22 Hz at pitch 1)
	blade_hz_in_loop = 22.0
	blade_hz_real = 28.3
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 2.8, 0)
	engine_sound_at = Vector3(0, 2.1, 0.5)


## The Gazelle's other fit: door gunners on the rear bench instead of troops. The rear doors are
## off (no door buttons for them), the bench makes way for a seat back to back, and nobody rides.
func _gazelle_door_guns() -> void:
	id = "gazelle_dg"
	display_name = "SA.342M GAZELLE DOOR GUNS"
	# the rear doors come off for the door-gun fit (the open doors stood in the gunners' view)
	hide_nodes = ["Gz_Cannon_Flash", "DoorGun_Flash_L", "DoorGun_Flash_R", "Gz_RearDoorHinge_L", "Gz_RearDoorHinge_R", "Gz_Bench"]
	seats = []
	doors.erase("door_cabin_l")
	doors.erase("door_cabin_r")
	doors_open_at_start = ["RearDoor_L_Open", "RearDoor_R_Open"]
	gun_needs_door = false
	# FN MAG / AA-52 class 7.62x51 general-purpose MG on a pintle
	door_gun = "mag"
	# the guns swing 25 deg forward (the open door) to 20 deg aft (the HOT tubes)
	gun = {"fire_rate": 11.0, "rounds": 1000, "muzzle": Vector3(0.0, 0.035, -0.71), "spread": 0.003, "spin_up": 0.0,
		"round": "762x51", "velocity": 840.0,
		"yaw_limits": {"R": Vector2(-20.0, 25.0), "L": Vector2(-25.0, 20.0)}, "pitch_limits": Vector2(-45.0, 15.0)}
	sounds["gun_loop"] = "m60_burst_loop"


## AH-64A Apache (a D without its radar, see tools/ah64/ah64_import.py; model by Muhamad Mirza Arrafi,
## CC-BY-4.0). Tandem crew: the pilot flies from the back seat, the CPG in front works the M230
## chin gun (gun station L) and the Hellfires through the TADS sight; M261 pods outboard.
func _c130() -> void:
	id = "c130"
	display_name = "C-130H HERCULES"
	plane = true
	fire_bottles = ["MAIN", "RESERVE"]
	model_path = "res://models/c130.glb"
	damage_path = "res://data/damage/c130.json"
	rotor_cycles_per_second = 1020.0 / 60.0         # clip = 1 turn; the propellers turn at 1,020 rpm
	main_blades = []
	tail_blades = []
	doors = {
		"door_cockpit_l": "CrewDoor_Open",
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
		"door_rear": "Ramp_Open",
	}
	door_labels = {"door_cockpit_l": "CREW DOOR", "door_cabin_l": "PARA DOOR L", "door_cabin_r": "PARA DOOR R", "door_rear": "CARGO RAMP"}
	cabin_doors = ["CabinDoor_L_Open", "CabinDoor_R_Open"]
	troop_doors = ["Ramp_Open"]
	para_doors = true
	doors_open_at_start = []
	gun_needs_door = false
	retractable_gear = true
	gear_clip = "Gear_Up"
	prop_blades = ["C130_Prop1_Blades", "C130_Prop2_Blades", "C130_Prop3_Blades", "C130_Prop4_Blades"]
	prop_radius = 2.057
	ramp_level = 37.0 / 60.0
	flight = {
		# C-130H: four Allison T56-A-15 of 4,508 shp. 46 t is part-full tanks (8.8 t) and an empty hold; the
		# most it may weigh is 70 t (79 t in war). Its wing, speeds and power are PlaneFlightModel's defaults.
		"mass": 46000.0, "spool_up_time": 14.0, "spool_down_time": 26.0,
		"pitch_rate": 0.35, "roll_rate": 0.62, "yaw_rate": 0.4, "response": 3.0,
		"inertia": Vector3(1.6e6, 2.6e6, 1.35e6),
		"top_speed_kt": 320.0, "max_assist_pitch": 12.0, "max_assist_bank": 35.0, "agile_pitch": 20.0, "agile_bank": 55.0,
		"max_ang_accel": Vector3(0.9, 0.6, 1.5), "gust_response": 0.8,
		"main_rotor_center": Vector3.ZERO, "main_rotor_radius": 0.0, "tail_rotor_center": Vector3.ZERO, "tail_rotor_radius": 0.0,
		"belly_drop": 0.68, "gear_count": 3,
		"contacts": [
			[Vector3(0.0, 0.0, -9.18), "gear"], [Vector3(-2.24, 0.0, 0.4), "gear"], [Vector3(2.24, 0.0, 0.4), "gear"],
			[Vector3(0.0, 1.35, -12.4), "fuselage"], [Vector3(0.0, 0.72, -7.0), "fuselage"], [Vector3(0.0, 0.70, 0.0), "fuselage"],
			[Vector3(-1.9, 0.85, 3.6), "fuselage"], [Vector3(1.9, 0.85, 3.6), "fuselage"],
			[Vector3(-2.1, 3.0, -8.0), "fuselage"], [Vector3(2.1, 3.0, -8.0), "fuselage"], [Vector3(0.0, 5.0, 0.0), "fuselage"],
			[Vector3(-10.27, 2.35, -3.7), "fuselage"], [Vector3(-5.1, 2.15, -3.7), "fuselage"],
			[Vector3(5.1, 2.15, -3.7), "fuselage"], [Vector3(10.27, 2.35, -3.7), "fuselage"],
			[Vector3(-20.1, 5.3, 0.3), "fuselage"], [Vector3(20.1, 5.3, 0.3), "fuselage"],
			[Vector3(0.0, 2.4, 8.3), "tail"], [Vector3(0.0, 4.2, 16.0), "tail"], [Vector3(0.0, 11.9, 15.5), "tail"],
			[Vector3(-7.9, 4.5, 14.2), "tail"], [Vector3(7.9, 4.5, 14.2), "tail"],
		],
	}
	full_pit = "c130"
	full_pit_hides = ["C130_PitPanel"]
	cockpit_eye = Vector3(-0.62, 3.63, -9.77)
	chase_distance = 46.0
	chase_height = 11.0
	chase_focus = 4.5
	cockpit_hide = ["C130_Pilot_L"]
	aim_point = Vector3(0, 3.0, 0.0)
	cabin_floor = 1.06
	# 20 a side on the web seats along the walls, facing in, filled from the ramp forward
	seats = []
	seat_yaws = []
	for i in 20:
		for side: float in [-1.0, 1.0]:
			seats.append(Vector3(side * 1.36, 1.49, 3.34 - 0.52 * i))
			seat_yaws.append(PI * 0.5 * side)
	door_z = 4.5
	door_half = 0.5
	cabin_half_width = 1.95
	ramp_hinge = Vector3(0.0, 1.05, 5.05)
	ramp_exit = Vector3(0.0, 0.04, 8.7)
	rope_anchors = [Vector3(-0.5, 3.2, 8.4), Vector3(0.5, 3.2, 8.4)]
	hide_nodes = ["C130_SeatsStowed"]
	door_gun = "none"
	gun = {}
	sounds = {
		"rotor": "c130_prop_loop", "turbine": "turbine_loop", "start": "turbine_start",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"rocket": [], "door_open": "bh_door_open", "door_close": "bh_door_close",
	}
	blade_hz_in_loop = 68.0          # 4 blades x 1,020 rpm
	blade_hz_real = 68.0
	turbine_pitch_idle = 0.6
	rotor_sound_at = Vector3(0, 4.2, -3.6)
	engine_sound_at = Vector3(0, 4.2, -1.5)


func _ah64() -> void:
	id = "ah64"
	display_name = "AH-64A APACHE"
	fire_bottles = ["PRI", "RES"]
	model_path = "res://models/ah64.glb"
	damage_path = "res://data/damage/ah64.json"
	rotor_cycles_per_second = 289.0 / 60.0         # clip = 1 turn; 289 rpm
	main_blades = ["AH64_MainRotor"]
	tail_blades = ["AH64_TailRotor"]
	doors = {}
	cabin_doors = []
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# AH-64A: ~8 t combat weight, two T700-701s, a stiff four-blade 14.6 m rotor. Powerful and
		# agile for its size, quick in roll, cruises ~145 kt, ~160 kt flat out with stores.
		# two T700-GE-701, 2,828 shp gearbox
		"rotor": {"blades": 4, "chord": 0.533, "tip_speed": 221.0, "lock": 8.0, "hub": 0.4, "flat_plate": 3.3, "engine_kw": 2530.0, "gearbox_kw": 2109.0},
		"mass": 8000.0, "max_thrust_ratio": 1.7, "spool_up_time": 10.0, "spool_down_time": 16.0,
		"pitch_rate": 1.05, "roll_rate": 1.7, "yaw_rate": 1.2, "response": 3.2,
		"rotor_diameter": 14.63, "thrust_lag": 0.22, "torque_kick": 0.6,
		"inertia": Vector3(52000.0, 48000.0, 9000.0),
		"top_speed_kt": 160.0, "max_assist_pitch": 25.0, "max_assist_bank": 50.0, "agile_pitch": 40.0, "agile_bank": 70.0,
		"max_ang_accel": Vector3(2.4, 1.8, 4.0), "flapback": 0.007, "gust_response": 0.95,
		"main_rotor_center": Vector3(0.0, 3.39, 0.0), "main_rotor_radius": 6.77,
		"tail_rotor_center": Vector3(-0.69, 2.88, 9.14), "tail_rotor_radius": 1.40,
		"gear_count": 3,
		"contacts": [
			[Vector3(-0.91, 0.0, -0.63), "gear"], [Vector3(0.91, 0.0, -0.63), "gear"], [Vector3(0.0, 0.0, 9.86), "gear"],
			[Vector3(0.0, 1.35, -4.85), "fuselage"], [Vector3(0.0, 0.75, -3.6), "fuselage"],
			[Vector3(-0.85, 0.75, -2.4), "fuselage"], [Vector3(0.85, 0.75, -2.4), "fuselage"],
			[Vector3(-0.85, 0.8, 0.6), "fuselage"], [Vector3(0.85, 0.8, 0.6), "fuselage"],
			[Vector3(0.0, 2.6, -2.6), "fuselage"], [Vector3(0.0, 2.9, -0.8), "fuselage"],
			[Vector3(-1.3, 2.3, 0.5), "fuselage"], [Vector3(1.3, 2.3, 0.5), "fuselage"],
			[Vector3(-2.95, 1.2, -0.2), "fuselage"], [Vector3(2.95, 1.2, -0.2), "fuselage"],
			[Vector3(0.0, 3.85, 0.0), "fuselage"],
			[Vector3(0.0, 1.3, 7.8), "tail"], [Vector3(0.0, 3.8, 9.4), "tail"],
			[Vector3(-2.0, 0.85, 9.3), "tail"], [Vector3(2.0, 0.85, 9.3), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.0, 2.47, -1.08)
	helmet_sight = "ihadss"
	# the CPG's TADS: the view from the turret on the nose
	sight_eye = Vector3(0.0, 1.38, -4.95)
	sight_gun = "L"
	# the TEDAC: the CPG's sight display under its hood (tools/ah64/ah64_cockpit.py)
	sight_display = {"center": Vector3(0.0, 1.812, -2.877), "normal": Vector3(0.0, 0.242, 0.970),
		"up": Vector3(0.0, 0.970, -0.242), "size": Vector2(0.20, 0.17), "eye": Vector3(0.0, 2.24, -2.42), "sensor": "TADS"}
	# TADS FLIR: Wide, Medium, Narrow, Zoom
	sight_fovs = [50.0, 10.1, 3.1, 1.6]
	sight_fov_names = ["W", "M", "N", "Z"]
	chase_distance = 18.0
	chase_height = 5.5
	chase_focus = 2.2
	cockpit_hide = ["AH64_Pilot"]
	full_pit = "ah64"
	full_pit_hides = ["AH64_PitPanel", "AH64_PitScreensR", "AH64_Collective_R"]
	aim_point = Vector3(0, 1.6, -1.5)
	cabin_floor = 1.0
	seats = []                  # the gunship carries no troops
	door_z = 0.0
	door_half = 0.4
	cabin_half_width = 0.6
	rope_anchors = [Vector3(-1.2, 1.2, 0.0), Vector3(1.2, 1.2, 0.0)]
	hide_nodes = []
	gauges = {"airspeed_kt": 200.0, "altimeter_ft": 10000.0, "vsi_fpm": 4000.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	# M230 30 mm chain gun under the chin, slaved to the CPG: 625 rpm, 1200 rounds
	door_gun = "m230"
	gun = {"fire_rate": 10.4, "rounds": 1200, "muzzle": Vector3(0.0, -0.11, -1.73), "spread": 0.004, "spin_up": 0.0,
		"round": "30x113", "velocity": 805.0, "eye": Vector3(0.0, 2.24, -2.42),
		"yaw_limits": {"L": Vector2(-110.0, 110.0)}, "pitch_limits": Vector2(-60.0, 11.0),
		"labels": {"L": "GUN"}}
	# two M261 pods of 19 Hydra 70 outboard
	rocket_muzzles = [Vector3(-2.66, 0.99, -0.73), Vector3(2.71, 0.99, -0.73)]
	rockets_per_pod = 19
	rocket_kind = "hydra70"
	# eight AGM-114 on the inboard M299 launchers, upper pair first
	missile_muzzles = [Vector3(-1.51, 0.88, -0.97), Vector3(1.56, 0.88, -0.97), Vector3(-1.85, 0.88, -0.97), Vector3(1.90, 0.88, -0.97),
		Vector3(-1.54, 0.55, -0.97), Vector3(1.59, 0.55, -0.97), Vector3(-1.81, 0.55, -0.97), Vector3(1.87, 0.55, -0.97)]
	missile_kind = "hellfire"
	missile_nodes = []
	for i in missile_muzzles.size():
		missile_nodes.append("AH64_Hellfire_%d" % (i + 1))
	sounds = {
		"rotor": "uh1y_rotor_loop", "turbine": "turbine_loop", "start": "turbine_start",
		"gun_loop": "m621_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"missile": "hellfire_launch",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "", "door_close": "",
	}
	# four blades at 289 rpm = 19.3 blade passes a second (the UH-1Y loop is 22 Hz at pitch 1)
	blade_hz_in_loop = 22.0
	blade_hz_real = 19.3
	turbine_pitch_idle = 0.55
	rotor_sound_at = Vector3(0, 3.4, 0)
	engine_sound_at = Vector3(0, 2.3, 0.5)


## AH-1Z Viper: the Marines' Cobra, the UH-1Y's sister with the same engines, rotor and tail, a
## narrow tandem fuselage (gunner in front, pilot behind and higher), the M197 20 mm three-barrel
## gun under the chin slaved to the gunner's TSS sight on the nose, stub wings with two LAU-61
## pods (19 Hydra 70) outboard and two M299 launchers (8 Hellfires) inboard. Model: tools/own/ah1z*.py
## (from the drawingdatabase.com three-view and photos). It sits level on its skids.
func _ah1z() -> void:
	id = "ah1z"
	display_name = "AH-1Z VIPER"
	fire_bottles = ["MAIN", "RESERVE"]
	model_path = "res://models/ah1z.glb"
	damage_path = "res://data/damage/ah1z.json"
	rotor_cycles_per_second = 330.0 / 60.0          # clip = 1 turn; ~330 rpm (the UH-1Y's rotor)
	main_blades = ["AH1Z_MainRotor"]
	tail_blades = ["AH1Z_TailRotor"]
	doors = {}
	cabin_doors = []
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# AH-1Z: ~7.5 t combat weight on the UH-1Y's two T700-401Cs and stiff four-blade rotor. A
		# slim, quick gunship: crisp in roll, cruises ~150 kt, ~170 kt flat out with stores.
		# as the UH-1Y
		"rotor": {"blades": 4, "chord": 0.635, "tip_speed": 221.0, "lock": 7.0, "hub": 0.6, "flat_plate": 2.3, "engine_kw": 2700.0, "gearbox_kw": 1957.0},
		"mass": 7500.0, "max_thrust_ratio": 1.7, "spool_up_time": 9.0, "spool_down_time": 15.0,
		"pitch_rate": 1.1, "roll_rate": 1.9, "yaw_rate": 1.3, "response": 3.4,
		"rotor_diameter": 14.63, "thrust_lag": 0.2, "torque_kick": 0.6,
		"inertia": Vector3(42000.0, 40000.0, 6500.0),
		"top_speed_kt": 170.0, "max_assist_pitch": 25.0, "max_assist_bank": 50.0, "agile_pitch": 40.0, "agile_bank": 70.0,
		"max_ang_accel": Vector3(2.6, 1.9, 4.4), "flapback": 0.007, "gust_response": 1.0,
		"main_rotor_center": Vector3(0.0, 4.13, 0.0), "main_rotor_radius": 7.32,
		"tail_rotor_center": Vector3(-0.6, 3.13, 9.05), "tail_rotor_radius": 1.48,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.12, 0.0, -2.6), "gear"], [Vector3(1.12, 0.0, -2.6), "gear"],
			[Vector3(-1.12, 0.0, 1.2), "gear"], [Vector3(1.12, 0.0, 1.2), "gear"],
			[Vector3(0.0, 1.1, -5.35), "fuselage"], [Vector3(0.0, 0.46, -3.8), "fuselage"],
			[Vector3(-0.5, 0.5, -2.8), "fuselage"], [Vector3(0.5, 0.5, -2.8), "fuselage"],
			[Vector3(-0.45, 0.58, 1.2), "fuselage"], [Vector3(0.45, 0.58, 1.2), "fuselage"],
			[Vector3(0.0, 2.83, -2.4), "fuselage"], [Vector3(0.0, 3.7, 0.3), "fuselage"],
			[Vector3(-1.1, 2.4, 3.5), "fuselage"], [Vector3(1.1, 2.4, 3.5), "fuselage"],
			[Vector3(-2.38, 1.7, 0.0), "fuselage"], [Vector3(2.38, 1.7, 0.0), "fuselage"],
			[Vector3(-1.98, 0.9, 0.0), "fuselage"], [Vector3(1.98, 0.9, 0.0), "fuselage"],
			[Vector3(0.0, 4.4, 0.0), "fuselage"],
			[Vector3(0.0, 0.95, 9.3), "tail"], [Vector3(0.0, 3.3, 9.05), "tail"],
			[Vector3(-1.6, 1.58, 8.4), "tail"], [Vector3(1.6, 1.58, 8.4), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.0, 2.50, -2.284)
	helmet_sight = "topowl"
	# the gunner's TSS: the view from the sensor ball on the nose
	sight_eye = Vector3(0.0, 1.43, -5.62)
	sight_gun = "L"
	# the gunner's left display (tools/own/ah1z_in.py)
	sight_display = {"center": Vector3(-0.134, 1.8673, -4.0905), "normal": Vector3(0, 0.1736, 0.9848),
		"up": Vector3(0, 0.9848, -0.1736), "size": Vector2(0.206, 0.152), "eye": Vector3(0.0, 2.30, -3.484), "sensor": "TSS"}
	chase_distance = 18.0
	chase_height = 5.5
	chase_focus = 2.2
	cockpit_hide = ["AH1Z_Pilot"]
	aim_point = Vector3(0, 1.6, -1.5)
	cabin_floor = 1.0
	seats = []                  # the gunship carries no troops
	door_z = 0.0
	door_half = 0.4
	cabin_half_width = 0.5
	rope_anchors = [Vector3(-1.0, 1.2, -1.0), Vector3(1.0, 1.2, -1.0)]
	hide_nodes = []
	gauges = {"airspeed_kt": 200.0, "altimeter_ft": 10000.0, "vsi_fpm": 4000.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	# M197 20 mm three-barrel gun in the chin turret, slaved to the gunner: 750 rpm, 750 rounds
	door_gun = "m197"
	gun = {"fire_rate": 12.5, "rounds": 750, "muzzle": Vector3(0.0, 0.0, -1.86), "spread": 0.004, "spin_up": 0.3,
		"round": "20x102", "velocity": 1030.0, "eye": Vector3(0.0, 2.30, -3.484),
		"yaw_limits": {"L": Vector2(-110.0, 110.0)}, "pitch_limits": Vector2(-50.0, 18.0),
		"labels": {"L": "GUN"}}
	# two LAU-61 pods of 19 Hydra 70 on the outboard pylons
	rocket_muzzles = [Vector3(-1.98, 1.095, -0.85), Vector3(1.98, 1.095, -0.85)]
	rockets_per_pod = 19
	rocket_kind = "hydra70"
	# eight AGM-114 on the inboard M299 launchers, upper pair first, inboard rail first
	missile_muzzles = [Vector3(-1.275, 1.23, -1.184), Vector3(1.275, 1.23, -1.184), Vector3(-1.605, 1.23, -1.184), Vector3(1.605, 1.23, -1.184),
		Vector3(-1.275, 0.9, -1.184), Vector3(1.275, 0.9, -1.184), Vector3(-1.605, 0.9, -1.184), Vector3(1.605, 0.9, -1.184)]
	missile_kind = "hellfire"
	missile_nodes = []
	for i in missile_muzzles.size():
		missile_nodes.append("AH1Z_Hellfire_%d" % (i + 1))
	sounds = {
		"rotor": "uh1y_rotor_loop", "turbine": "turbine_loop", "start": "turbine_start",
		"gun_loop": "m621_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"missile": "hellfire_launch",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "", "door_close": "",
	}
	blade_hz_in_loop = 22.0
	blade_hz_real = 22.0
	turbine_pitch_idle = 0.55
	rotor_sound_at = Vector3(0, 4.1, 0)
	engine_sound_at = Vector3(0, 2.5, 1.4)


## Mi-35M Hind-E: the export Mi-24VM. Gunner in the nose laying the GSh-23V in its NPPU-23 chin
## mount from his sight, pilot behind and higher, eight troops in the cabin behind them, fixed gear,
## two B-8V20 rocket pods and eight 9M120 Ataka in tubes on the stub wings. Model: tools/mil/mi35.py
func _mi35() -> void:
	id = "mi35"
	display_name = "MI-35M HIND"
	# two engine bays and the gearbox share two bottles, the first fired automatically (as the Mi-8)
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	fire_auto_first = true
	model_path = "res://models/mi35.glb"
	damage_path = "res://data/damage/mi35.json"
	rotor_cycles_per_second = 240.0 / 60.0         # clip = 1 turn; 240 rpm
	main_blades = ["Mi35_MainRotor"]
	tail_blades = ["Mi35_TailRotor"]
	# the cabin doors open in two halves: the upper swings up, the lower down into a step
	doors = {
		"door_cabin_l": "CabinDoor_L_Open",
		"door_cabin_r": "CabinDoor_R_Open",
	}
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# Mi-35M: a heavy, fast "flying tank" (~11.5 t, 2 x VK-2500, 17.3 m five-blade rotor). Quick
		# in a straight line (~165 kt) with the stub wings unloading the rotor at speed, but heavy in
		# roll and slow to stop; the tail rotor is short of authority.
		# five 58 cm blades; the stub wings carry a fifth and more of it at speed
		"rotor": {"blades": 5, "chord": 0.58, "tip_speed": 217.0, "lock": 8.0, "hub": 0.35, "flat_plate": 3.4, "engine_kw": 3319.0, "gearbox_kw": 3319.0, "wing": 0.22},
		"mass": 11000.0, "max_thrust_ratio": 1.7, "spool_up_time": 13.0, "spool_down_time": 20.0,
		"pitch_rate": 0.8, "roll_rate": 1.15, "yaw_rate": 0.75, "response": 2.3,
		"rotor_diameter": 17.3, "thrust_lag": 0.35, "torque_kick": 0.6, "rotor_clockwise": true,
		"inertia": Vector3(92000.0, 87000.0, 14500.0),
		"top_speed_kt": 165.0, "max_assist_pitch": 22.0, "max_assist_bank": 40.0, "agile_pitch": 35.0, "agile_bank": 60.0,
		"max_ang_accel": Vector3(1.6, 1.0, 2.2), "flapback": 0.007, "gust_response": 0.7,
		"main_rotor_center": Vector3(0.0, 4.045, 0.0), "main_rotor_radius": 8.65,
		"tail_rotor_center": Vector3(-0.62, 3.324, 10.626), "tail_rotor_radius": 1.95,
		"gear_count": 3,
		"contacts": [
			[Vector3(0.0, 0.0, -3.57), "gear"], [Vector3(-1.47, -0.04, 0.75), "gear"], [Vector3(1.47, -0.04, 0.75), "gear"],
			[Vector3(0.0, 1.31, -5.88), "fuselage"], [Vector3(0.0, 0.6, -4.9), "fuselage"],
			[Vector3(-0.65, 1.3, -4.3), "fuselage"], [Vector3(0.65, 1.3, -4.3), "fuselage"],
			[Vector3(-0.85, 0.95, 0.5), "fuselage"], [Vector3(0.85, 0.95, 0.5), "fuselage"],
			[Vector3(-0.75, 2.4, -1.4), "fuselage"], [Vector3(0.75, 2.4, -1.4), "fuselage"],
			[Vector3(0.0, 2.69, -3.57), "fuselage"], [Vector3(0.0, 3.42, 0.3), "fuselage"],
			[Vector3(0.0, 4.35, 0.0), "fuselage"],
			[Vector3(-2.4, 1.3, 1.07), "fuselage"], [Vector3(2.4, 1.3, 1.07), "fuselage"],
			[Vector3(0.0, 0.52, 9.35), "tail"], [Vector3(0.0, 4.0, 11.25), "tail"],
			[Vector3(-1.6, 1.83, 9.21), "tail"], [Vector3(1.6, 1.83, 9.21), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.0, 2.422, -3.547)
	reflex_sight = "Mi35_Sight_Glass"
	reticle = "asp17"
	# the Raduga-Sh guidance sight: the ball under the nose, starboard side
	sight_eye = Vector3(0.375, 0.49, -5.16)
	# the Mi-35M gunner's sight monitor on top of his sight column (tools/mil/mi35.py)
	sight_display = {"center": Vector3(0.0, 1.7511, -5.0841), "normal": Vector3(0.0, 0.375, 0.927),
		"up": Vector3(0.0, 0.927, -0.375), "size": Vector2(0.19, 0.17), "eye": Vector3(0.0, 1.996, -4.783), "sensor": "OPS-24"}
	# the sight also lays the nose gun on the target point (GUN button in the sight)
	sight_gun = "L"
	chase_distance = 21.0
	chase_height = 6.0
	chase_focus = 2.6
	cockpit_hide = ["Mi35_Pilot"]
	retractable_gear = false
	aim_point = Vector3(0, 1.8, -1.0)
	cabin_floor = 1.02
	# eight troops back to back on the bench down the middle, facing out of the doors
	seats = []
	for k in 4:
		seats.append(Vector3(-0.26, 1.04 - 0.045 * k, -2.236 + 0.578 * k))
		seats.append(Vector3(0.26, 1.04 - 0.045 * k, -2.236 + 0.578 * k))
	door_z = -1.372
	door_half = 0.4
	cabin_half_width = 0.88
	rope_anchors = [Vector3(-1.0, 2.35, -1.37), Vector3(1.0, 2.35, -1.37)]
	hide_nodes = []
	gauges = {"airspeed_kt": 200.0, "altimeter_ft": 10000.0, "vsi_fpm": 4000.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	# GSh-23V (23x115, twin barrels, ~3400 rpm) in the NPPU-23 chin mount, laid by the gunner from
	# the front seat: the game's gun station "L" (labelled NOSE), the view from his eyes
	door_gun = "gsh23"
	gun = {"fire_rate": 50.0, "rounds": 470, "muzzle": Vector3(0.0, 0.037, -1.452), "spread": 0.004, "spin_up": 0.0,
		"round": "23x115", "velocity": 715.0, "eye": Vector3(0.0, 1.996, -4.783),
		"yaw_limits": {"L": Vector2(-60.0, 60.0)}, "pitch_limits": Vector2(-40.0, 13.0),
		"labels": {"L": "NOSE"}}
	# two B-8V20 pods (20 x 80 mm S-8) on the inner pylons
	rocket_muzzles = [Vector3(-1.72, 1.33, -0.43), Vector3(1.72, 1.33, -0.43)]
	rockets_per_pod = 20
	rocket_kind = "s8"
	# eight 9M120 Ataka in their tubes on the outer pylons, upper row first; each tube is its own
	# model node, hidden once fired
	missile_muzzles = [Vector3(-2.1, 1.413, 0.047), Vector3(2.1, 1.413, 0.047), Vector3(-2.3, 1.413, 0.047), Vector3(2.3, 1.413, 0.047),
		Vector3(-2.1, 1.204, 0.031), Vector3(2.1, 1.204, 0.031), Vector3(-2.3, 1.204, 0.031), Vector3(2.3, 1.204, 0.031)]
	missile_kind = "ataka"
	missile_nodes = []
	for i in missile_muzzles.size():
		missile_nodes.append("Mi35_Ataka_%d" % (i + 1))
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "mi8_turbine_loop", "start": "mi8_turbine_start",
		"gun_loop": "m621_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"missile": "hot_launch",
		"rocket": ["s5_rocket_0", "s5_rocket_1"], "door_open": "mi8_door_open", "door_close": "mi8_door_close",
	}
	# five blades at 240 rpm = 20 blade passes a second (the Mi-8 loop is 15 Hz at pitch 1)
	blade_hz_in_loop = 15.0
	blade_hz_real = 20.0
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 3.94, 0)
	engine_sound_at = Vector3(0, 3.3, -0.6)


## AH-6J Little Bird (MD 500/530 family): the gunship fit. Two M134 miniguns fixed forward and
## two seven-tube 2.75 in rocket pods on the crossbeam; the pilot aims both with the nose.
## Model: our own, tools/own/ah6j.py (one glb with both fits, LB_AH6 / LB_MH6).
func _little_bird() -> void:
	id = "ah6"
	display_name = "AH-6J LITTLE BIRD"
	fire_bottles = []          # no fixed engine extinguisher: FIRE light, shut down, autorotate
	model_path = "res://models/littlebird.glb"
	damage_path = "res://data/damage/littlebird.json"
	rotor_cycles_per_second = 492.0 / 60.0         # clip = 1 turn; 492 rpm
	main_blades = ["LB_MainRotor"]
	tail_blades = ["LB_TailRotor"]
	# all four doors are off, as the 160th flies them: no door buttons
	doors = {}
	cabin_doors = []
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# Little Bird: the lightest and most agile of the lot. ~1.4 t, one Allison 250, a small
		# stiff five-blade rotor: very quick in pitch and roll, almost no inertia, a snappy tail
		# rotor. Fast for its size (~135 kt loaded) and easily pushed about by gusts.
		# Allison 250-C30, held to 425 shp by the gearbox
		"rotor": {"blades": 5, "chord": 0.171, "tip_speed": 208.0, "lock": 7.0, "hub": 0.45, "flat_plate": 0.75, "engine_kw": 485.0, "gearbox_kw": 317.0},
		"mass": 1400.0, "max_thrust_ratio": 1.72, "spool_up_time": 6.5, "spool_down_time": 9.0,
		"pitch_rate": 1.4, "roll_rate": 2.4, "yaw_rate": 1.8, "response": 4.3,
		"rotor_diameter": 8.33, "thrust_lag": 0.15, "torque_kick": 0.7,
		"inertia": Vector3(4200.0, 4000.0, 900.0),
		"top_speed_kt": 132.0, "max_assist_pitch": 24.0, "max_assist_bank": 55.0, "agile_pitch": 45.0, "agile_bank": 75.0,
		"max_ang_accel": Vector3(3.2, 2.6, 5.0), "flapback": 0.006, "gust_response": 1.7,
		"main_rotor_center": Vector3(0.0, 2.55, 0.0), "main_rotor_radius": 4.165,
		"tail_rotor_center": Vector3(-0.275, 1.555, 5.045), "tail_rotor_radius": 0.73,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.0, 0.0, -1.60), "gear"], [Vector3(1.0, 0.0, -1.60), "gear"],
			[Vector3(-1.0, 0.0, 0.70), "gear"], [Vector3(1.0, 0.0, 0.70), "gear"],
			[Vector3(0.0, 1.25, -2.07), "fuselage"],
			[Vector3(-0.60, 0.65, -1.2), "fuselage"], [Vector3(0.60, 0.65, -1.2), "fuselage"],
			[Vector3(-0.55, 0.60, 0.6), "fuselage"], [Vector3(0.55, 0.60, 0.6), "fuselage"],
			[Vector3(-0.62, 1.8, -0.8), "fuselage"], [Vector3(0.62, 1.8, -0.8), "fuselage"],
			[Vector3(-0.25, 2.3, 0.9), "fuselage"], [Vector3(0.25, 2.3, 0.9), "fuselage"],
			[Vector3(0.0, 2.55, 0.0), "fuselage"],
			[Vector3(0.0, 0.78, 5.05), "tail"], [Vector3(0.0, 2.6, 5.35), "tail"],
			[Vector3(-0.82, 2.56, 5.35), "tail"], [Vector3(0.82, 2.56, 5.35), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.33, 1.76, -0.90)
	chase_distance = 11.0
	chase_height = 3.5
	chase_focus = 1.4
	cockpit_hide = ["LB_Pilot_R"]
	aim_point = Vector3(0, 1.2, -0.3)
	cabin_floor = 0.745
	seats = []                  # the gunship carries no troops
	door_z = 0.0
	door_half = 0.4
	cabin_half_width = 0.7
	rope_anchors = [Vector3(-1.2, 0.8, 0.0), Vector3(1.2, 0.8, 0.0)]
	hide_nodes = ["LB_MH6", "LB_Gun_Flash_R", "LB_Gun_Flash_L"]
	gauges = {"airspeed_kt": 150.0, "altimeter_ft": 1000.0, "vsi_fpm": 2000.0, "pitch_deg": 30.0, "roll_deg": 30.0}
	door_gun = "none"
	gun = {}
	# two M134s, fired together by the pilot (alternating rounds), 2000 rpm each, 1500 rounds
	# each; harmonised a little below the nose
	fixed_gun = {"fire_rate": 66.0, "rounds": 3000, "round": "762x51", "velocity": 853.0, "spread": 0.004,
		"muzzle": Vector3(0.87, 0.655, -1.32),
		"muzzle_nodes": ["LB_Gun_Muzzle_R", "LB_Gun_Muzzle_L"], "flash_nodes": ["LB_Gun_Flash_R", "LB_Gun_Flash_L"],
		"spin_nodes": ["LB_M134_Barrels_R", "LB_M134_Barrels_L"], "spin_up": 0.35, "tracer_every": 5,
		"depression_deg": 1.0}
	# two 7-tube pods of 2.75 in Hydra 70
	rocket_muzzles = [Vector3(-1.33, 0.59, -0.74), Vector3(1.33, 0.59, -0.74)]
	rockets_per_pod = 7
	rocket_kind = "hydra70"
	sounds = {
		"rotor": "littlebird_rotor_loop", "turbine": "littlebird_turbine_loop", "start": "littlebird_startup",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"cannon_loop": "minigun_loop",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "", "door_close": "",
	}
	blade_hz_in_loop = 41.0
	blade_hz_real = 41.0         # 5 blades x 492 rpm
	turbine_pitch_idle = 0.45
	rotor_sound_at = Vector3(0, 2.55, 0)
	engine_sound_at = Vector3(0, 1.3, 1.3)


## MH-6J: the troop fit. Outboard benches, three operators a side, no weapons; they sit facing
## out with their feet on the footrests and step straight off (or fast-rope from the benches).
func _mh6() -> void:
	id = "mh6"
	display_name = "MH-6J LITTLE BIRD"
	hide_nodes = ["LB_AH6", "LB_Gun_Flash_R", "LB_Gun_Flash_L"]
	fixed_gun = {}
	rocket_muzzles = []
	rockets_per_pod = 0
	rocket_kind = ""
	# lighter without the guns and pods
	flight["top_speed_kt"] = 138.0
	sounds["cannon_loop"] = ""
	# soldier origin = where his feet would be: the bench top is 0.38 above it, so the hips rest on it and not in it
	cabin_floor = 0.38
	seats = [
		Vector3(-0.98, 0.42, -0.70), Vector3(0.98, 0.42, -0.70),
		Vector3(-0.98, 0.42, -0.12), Vector3(0.98, 0.42, -0.12),
		Vector3(-0.98, 0.42, 0.46), Vector3(0.98, 0.42, 0.46),
	]
	low_cabin = true
	door_z = -0.12
	door_half = 0.85
	cabin_half_width = 1.02
	rope_anchors = [Vector3(-1.22, 1.92, -0.22), Vector3(1.22, 1.92, -0.22)]          # the bars over the rear doors


## Mi-6A, the Soviet army's heavy lifter: an AI aircraft only (not in ORDER). Five blades of 35 m, two
## D-25V of 5,500 shp, wings that carry a fifth of it in the cruise, 12 t in a hold as big as a C-130's.
## Our own model (tools/own/mi6*.py), measured from the three-view drawing; the export prints these positions.
func _mi6() -> void:
	id = "mi6"
	display_name = "MI-6 HOOK"
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	fire_auto_first = true
	model_path = "res://models/mi6.glb"
	damage_path = "res://data/damage/mi6.json"
	rotor_cycles_per_second = 120.0 / 60.0          # clip = 1 turn; 120 rpm
	main_blades = ["MI6_Rotor_Blades"]
	tail_blades = ["MI6_TailRotor_Blades"]
	doors = {"door_rear": "Ramp_Open"}              # the clamshells swing wide, then the ramp comes down
	cabin_doors = []
	troop_doors = ["Ramp_Open"]
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# 27 t empty, 40 t normal take-off, 300 km/h at the most. Everything about it is slow.
		# two D-25V of 5,500 hp; the wings carry a quarter of it at speed
		"rotor": {"blades": 5, "chord": 1.0, "tip_speed": 220.0, "lock": 7.5, "hub": 0.3, "flat_plate": 12.0, "engine_kw": 8090.0, "gearbox_kw": 8090.0, "wing": 0.25},
		"mass": 38000.0, "max_thrust_ratio": 1.25, "spool_up_time": 25.0, "spool_down_time": 35.0,
		"pitch_rate": 0.4, "roll_rate": 0.6, "yaw_rate": 0.5, "response": 1.4,
		"rotor_diameter": 35.0, "thrust_lag": 0.5, "torque_kick": 0.4, "rotor_clockwise": true,
		"inertia": Vector3(1300000.0, 1250000.0, 230000.0),
		"top_speed_kt": 162.0, "max_assist_pitch": 14.0, "max_assist_bank": 22.0, "agile_pitch": 18.0, "agile_bank": 30.0,
		"max_ang_accel": Vector3(0.6, 0.5, 0.9), "flapback": 0.008, "gust_response": 0.35,
		"main_rotor_center": Vector3(0.0, 6.8, 0.0), "main_rotor_radius": 17.5,
		"tail_rotor_center": Vector3(1.27, 6.98, 20.91), "tail_rotor_radius": 3.15,
		"gear_count": 4,
		"contacts": [
			[Vector3(-0.3, 0.0, -7.87), "gear"], [Vector3(0.3, 0.0, -7.87), "gear"],
			[Vector3(-3.7, 0.0, 2.07), "gear"], [Vector3(3.7, 0.0, 2.07), "gear"],
			[Vector3(0.0, 1.6, -10.6), "fuselage"], [Vector3(0.0, 0.85, -6.0), "fuselage"], [Vector3(0.0, 0.85, 3.5), "fuselage"],
			[Vector3(-1.5, 2.2, -5.0), "fuselage"], [Vector3(1.5, 2.2, -5.0), "fuselage"],
			[Vector3(-1.5, 2.2, 3.0), "fuselage"], [Vector3(1.5, 2.2, 3.0), "fuselage"],
			[Vector3(0.0, 5.4, -4.0), "fuselage"], [Vector3(0.0, 5.6, 1.0), "fuselage"],
			[Vector3(0.0, 2.6, 13.0), "tail"], [Vector3(0.0, 7.6, 20.9), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(-0.5, 2.93, -8.71)
	chase_distance = 46.0
	chase_height = 11.0
	chase_focus = 4.0
	cockpit_hide = ["MI6_Pilot_L"]
	aim_point = Vector3(0, 2.6, 0.0)
	cabin_floor = 1.18
	seats = []                       # it brings cargo, not troops
	door_z = 1.0
	door_half = 3.0
	cabin_half_width = 1.32
	ramp_hinge = Vector3(0.0, 1.145, 4.65)
	ramp_exit = Vector3(0.0, 0.04, 8.4)
	hide_nodes = []
	door_gun = "none"
	gun = {}
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "turbine_loop", "start": "mi8_turbine_start",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"rocket": [], "door_open": "", "door_close": "",
	}
	blade_hz_in_loop = 15.0          # the Mi-8 loop, pitched down for 5 blades x 120 rpm
	blade_hz_real = 10.0
	turbine_pitch_idle = 0.45
	rotor_sound_at = Vector3(0, 6.6, 0)
	engine_sound_at = Vector3(0, 4.7, -5.0)


## Mi-2URN Hoplite: an ENEMY aircraft only (not in ORDER, so not in the player's picker). A small
## twin-turbine utility helicopter armed as a light gunship: the NR-23 23 mm cannon fixed on the
## left of the cabin, fired by the pilot with the nose, and two Mars-2 (UB-16-57) pods of 16 S-5
## rockets on the outriggers. Numbers from the published Mi-2 data (rotor 14.5 m, 3 blades at
## 246 rpm, 2 x GTD-350 of 400 shp, about 3.4 t loaded, 210 km/h). Model: res://models/mi2.glb, our
## own, built by tools/own/mi2.py from the three-view drawing and photos; its export prints the
## positions used here.
func _mi2() -> void:
	id = "mi2"
	display_name = "MI-2 HOPLITE"
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	fire_auto_first = true
	model_path = "res://models/mi2.glb"
	damage_path = "res://data/damage/mi2.json"
	rotor_cycles_per_second = 246.0 / 60.0          # clip = 1 turn; 246 rpm
	main_blades = ["Mi2_MainRotor"]
	tail_blades = ["Mi2_TailRotor"]
	doors = {}
	cabin_doors = []
	doors_open_at_start = []
	gun_needs_door = false
	flight = flight.duplicate(true)
	flight.merge({
		# Mi-2: light but short of power (two 400 shp turbines for 3.4 t), a big slow rotor for its
		# size: gentle rates, slower than the Western scouts (~110 kt), easily pushed by gusts.
		# two GTD-350 of 400 hp
		"rotor": {"blades": 3, "chord": 0.4, "tip_speed": 187.0, "lock": 7.0, "hub": 0.35, "flat_plate": 1.9, "engine_kw": 588.0, "gearbox_kw": 588.0},
		"mass": 3400.0, "max_thrust_ratio": 1.5, "spool_up_time": 10.0, "spool_down_time": 14.0,
		"pitch_rate": 0.9, "roll_rate": 1.4, "yaw_rate": 1.1, "response": 3.0,
		"rotor_diameter": 14.5, "thrust_lag": 0.3, "torque_kick": 0.5, "rotor_clockwise": true,
		"inertia": Vector3(15000.0, 14000.0, 3200.0),
		"top_speed_kt": 113.0, "max_assist_pitch": 22.0, "max_assist_bank": 40.0, "agile_pitch": 30.0, "agile_bank": 55.0,
		"max_ang_accel": Vector3(2.0, 1.6, 3.2), "flapback": 0.008, "gust_response": 1.3,
		"main_rotor_center": Vector3(0.0, 3.665, 0.0), "main_rotor_radius": 7.25,
		"tail_rotor_center": Vector3(0.44, 3.027, 8.89), "tail_rotor_radius": 1.345,
		"gear_count": 4,
		"contacts": [
			# twin nose wheels, mains on the outriggers
			[Vector3(-0.11, 0.0, -1.96), "gear"], [Vector3(0.11, 0.0, -1.96), "gear"],
			[Vector3(-1.5, 0.0, 0.67), "gear"], [Vector3(1.5, 0.0, 0.67), "gear"],
			[Vector3(0.0, 1.0, -3.0), "fuselage"],
			[Vector3(-0.75, 0.45, -1.5), "fuselage"], [Vector3(0.75, 0.45, -1.5), "fuselage"],
			[Vector3(-0.75, 0.45, 1.0), "fuselage"], [Vector3(0.75, 0.45, 1.0), "fuselage"],
			[Vector3(-0.7, 1.9, -1.6), "fuselage"], [Vector3(0.7, 1.9, -1.6), "fuselage"],
			[Vector3(-0.6, 2.4, 0.3), "fuselage"], [Vector3(0.6, 2.4, 0.3), "fuselage"],
			[Vector3(0.0, 3.7, 0.0), "fuselage"],
			[Vector3(0.0, 0.96, 6.97), "tail"], [Vector3(0.0, 3.1, 8.85), "tail"],
			[Vector3(0.0, 1.6, 4.5), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(-0.34, 1.66, -1.705)
	chase_distance = 15.0
	chase_height = 4.5
	chase_focus = 1.8
	cockpit_hide = ["Mi2_Pilot"]        # its arms and legs hang on the same node
	aim_point = Vector3(0, 1.3, -0.3)
	cabin_floor = 0.7
	seats = []                       # the gunship carries no troops
	hide_nodes = []
	gauges = {"airspeed_kt": 160.0, "altimeter_ft": 9843.0, "vsi_fpm": 5906.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	door_gun = "none"
	gun = {}
	# NR-23 on the left of the cabin floor: ~850 rds/min, 100 rounds, harmonised a little low
	fixed_gun = {"fire_rate": 14.0, "rounds": 100, "round": "23x115", "velocity": 690.0, "spread": 0.004,
		"muzzle": Vector3(-0.80, 0.43, -1.985), "muzzle_node": "Mi2_Cannon_Muzzle", "flash_node": "Mi2_Cannon_Flash",
		"depression_deg": 1.5}
	# two Mars-2 pods of 16 S-5 on the outriggers
	rocket_muzzles = [Vector3(-1.165, 0.69, -0.645), Vector3(1.165, 0.69, -0.645)]
	rockets_per_pod = 16
	rocket_kind = "s5"
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "gazelle_turbine_loop", "start": "mi8_turbine_start",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"cannon_loop": "m621_burst_loop",
		"rocket": ["s5_rocket_0", "s5_rocket_1"], "door_open": "", "door_close": "",
	}
	blade_hz_in_loop = 15.0          # the Mi-8 loop, pitched for 3 blades x 246 rpm
	blade_hz_real = 12.3
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 3.66, 0)
	engine_sound_at = Vector3(0, 2.5, -0.85)


## Mi-24V Hind-E, the Soviet Army's attack helicopter in East Germany: flown by the enemy's crews only (not
## in ORDER). The Mi-35M's airframe with the older rotors and stabiliser, wheels that fold away, the four-barrel
## YakB 12.7 mm gun in the nose, four B-8 rocket pods and four 9M114 Shturm. Model: tools/mil/mi24v.py
func _mi24v() -> void:
	_mi35()
	id = "mi24v"
	display_name = "MI-24V HIND"
	model_path = "res://models/mi24v.glb"
	damage_path = "res://data/damage/mi24v.json"
	main_blades = ["Mi24V_MainRotor"]
	tail_blades = ["Mi24V_TailRotor"]
	retractable_gear = true
	gear_clip = "Gear_Up"
	flight["tail_rotor_center"] = Vector3(-0.7, 3.324, 10.626)
	flight["top_speed_kt"] = 172.0
	reflex_sight = ""
	sight_eye = Vector3.INF
	sight_display = {}
	sight_gun = ""
	cockpit_hide = ["Mi24V_Pilot"]
	door_gun = "yakb"
	gun = {"fire_rate": 70.0, "rounds": 1470, "muzzle": Vector3(0.0, -0.005, -1.044), "spread": 0.0045, "spin_up": 0.0,
		"round": "127x108", "eye": Vector3(0.0, 1.996, -4.783),
		"yaw_limits": {"L": Vector2(-60.0, 60.0)}, "pitch_limits": Vector2(-60.0, 20.0), "labels": {"L": "NOSE"}}
	rocket_muzzles = [Vector3(-1.7, 1.283, -1.2), Vector3(1.7, 1.283, -1.2), Vector3(-2.29, 1.167, -1.2), Vector3(2.29, 1.167, -1.2)]
	missile_muzzles = [Vector3(-3.35, 0.764, -1.1), Vector3(3.35, 0.764, -1.1), Vector3(-3.05, 0.764, -1.1), Vector3(3.05, 0.764, -1.1)]
	missile_kind = "shturm"
	missile_nodes = ["Mi24V_Shturm_3", "Mi24V_Shturm_4", "Mi24V_Shturm_1", "Mi24V_Shturm_2"]


## Su-25 Frogfoot, the Soviet ground attack jet: flown by the enemy's pilots only (not in ORDER). GSh-30-2 in
## the nose, two B-8M1 pods with 20 rockets each, six 250 kg bombs. Model: tools/jets/su25.py
func _su25() -> void:
	_strike_jet("su25", "SU-25 FROGFOOT")
	flight = {
		# 9.3 t empty, 15.5 t with bombs, rockets and most of its fuel; two R-95 turbojets of 40 kN
		"mass": 15500.0, "spool_up_time": 9.0, "spool_down_time": 25.0,
		"pitch_rate": 0.45, "roll_rate": 1.5, "yaw_rate": 0.5, "response": 5.0,
		"inertia": Vector3(95000.0, 130000.0, 42000.0),
		"top_speed_kt": 500.0, "max_assist_pitch": 30.0, "max_assist_bank": 62.0, "agile_pitch": 40.0, "agile_bank": 72.0,
		"max_ang_accel": Vector3(2.5, 1.2, 5.0), "gust_response": 0.5,
		"main_rotor_center": Vector3.ZERO, "main_rotor_radius": 0.0, "tail_rotor_center": Vector3.ZERO, "tail_rotor_radius": 0.0,
		"belly_drop": 0.6, "gear_count": 3,
		"contacts": [
			[Vector3(0.04, 0.0, -3.18), "gear"], [Vector3(-1.5, 0.0, 0.47), "gear"], [Vector3(1.5, 0.0, 0.47), "gear"],
			[Vector3(0.0, 1.65, -7.6), "fuselage"], [Vector3(0.0, 1.04, -5.4), "fuselage"], [Vector3(-0.92, 0.85, 1.4), "fuselage"], [Vector3(0.92, 0.85, 1.4), "fuselage"],
			[Vector3(0.0, 2.84, -4.2), "fuselage"], [Vector3(0.0, 2.6, 1.5), "fuselage"],
			[Vector3(-3.9, 1.1, 0.0), "fuselage"], [Vector3(3.9, 1.1, 0.0), "fuselage"], [Vector3(-7.15, 1.83, 0.9), "fuselage"], [Vector3(7.15, 1.83, 0.9), "fuselage"],
			[Vector3(0.0, 1.9, 6.6), "tail"], [Vector3(0.0, 5.05, 5.1), "tail"], [Vector3(-2.4, 2.5, 5.4), "tail"], [Vector3(2.4, 2.5, 5.4), "tail"],
		],
		"plane": {
			"wing_area": 33.7, "span": 14.36, "lift_slope": 4.4, "cl0": 0.12, "cl_max": 1.5, "flap_cl0": 0.45, "flap_cl_max": 0.6,
			"cd0": 0.034, "gear_cd": 0.02, "flap_cd": 0.05, "oswald": 0.75,
			# a jet pushes as hard at speed as it does standing still
			"static_thrust": 80400.0, "power_w": 1.0e8, "reverse_thrust": 0.0,
			"wheelbase": 3.65, "main_z": 0.47, "wing_y": 1.98, "tail_strike": deg_to_rad(12.0),
			"climb_angle": 35.0, "agile_climb_angle": 50.0, "pull_g": 2.8, "flap_limits_kt": [270.0, 200.0],
		},
	}
	cockpit_eye = Vector3(0.0, 2.57, -4.18)
	cockpit_hide = ["Su25_Pilot"]
	aim_point = Vector3(0, 1.75, 0.0)
	# GSh-30-2: twin barrels, 250 shells, 3,000 a minute at the most
	fixed_gun = {"fire_rate": 45.0, "rounds": 250, "round": "30x165", "velocity": 870.0, "spread": 0.0035, "muzzle": Vector3(-0.275, 1.21, -7.24)}
	rocket_muzzles = [Vector3(-3.9, 1.36, -1.4), Vector3(3.9, 1.36, -1.4)]
	rockets_per_pod = 20
	rocket_kind = "s8"
	bomb_nodes = ["Su25_Bomb_5", "Su25_Bomb_6", "Su25_Bomb_3", "Su25_Bomb_4", "Su25_Bomb_1", "Su25_Bomb_2"]
	bomb_kind = "fab250"
	rotor_sound_at = Vector3(0, 1.4, 3.7)
	engine_sound_at = Vector3(0, 1.4, 3.7)


## What the ground attack jets have in common: nothing of a helicopter, one man, seen from outside.
func _strike_jet(aircraft: String, title: String) -> void:
	id = aircraft
	display_name = title
	plane = true
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	model_path = "res://models/%s.glb" % aircraft
	damage_path = "res://data/damage/%s.json" % aircraft
	main_blades = []
	tail_blades = []
	doors = {}
	cabin_doors = []
	doors_open_at_start = []
	gun_needs_door = false
	retractable_gear = true
	gear_clip = "Gear_Up"
	chase_distance = 24.0
	chase_height = 5.5
	chase_focus = 2.2
	seats = []
	hide_nodes = []
	door_gun = "none"
	gun = {}
	sounds = {
		"rotor": "a10_air", "turbine": "a10_engine_loop", "start": "turbine_start",
		"gun_loop": "", "gun_spinup": "", "gun_spindown": "",
		"rocket": ["s5_rocket_0", "s5_rocket_1"], "door_open": "", "door_close": "",
	}
	blade_hz_in_loop = 1.0
	blade_hz_real = 1.0
	turbine_pitch_idle = 0.6


## Real ejection seats and men for the player's jet. Call it once cockpit_eye and cockpit_hide are set.
func _ejects(seat: String, tone: String, canopy: Array, tilt := 13.0, others: Array = []) -> void:
	var stem := cockpit_hide[0].trim_suffix("_Pilot")
	ejection = {"seat": seat, "tone": tone, "tilt": tilt, "others": others, "canopy": canopy, "plain": [stem + "_Pilot", stem + "_Seats"]}
	# the seat's origin from the pilot's eye, and how he sits: the F-16's lies back, its stick is on the right console
	ejection["seat_at"] = Vector3(0.0, -0.76, 0.05) if tilt < 20.0 else Vector3(0.0, -0.76, -0.03)
	ejection["sits"] = "Seat" if tilt < 20.0 else "Seat_Side"
	cockpit_hide.append("CrewSeats")


## F-16C Fighting Falcon, NATO's fighter-bomber, for the player and the computer. M61 Vulcan with 511
## rounds in the port shoulder, six Mk 82, four Sidewinders, jamming pod. Model: tools/jets/f16.py
func _f16() -> void:
	_strike_jet("f16", "F-16C FALCON")
	fire_bottles = []
	flight = {
		# 8.6 t empty, with bombs and the fuel for a short runway; one F110 of 129 kN with the afterburner
		"mass": 12500.0, "spool_up_time": 5.0, "spool_down_time": 20.0,
		"pitch_rate": 0.6, "roll_rate": 3.35, "yaw_rate": 0.5, "response": 6.0,
		"inertia": Vector3(76000.0, 86000.0, 15000.0),
		"top_speed_kt": 720.0, "max_assist_pitch": 30.0, "max_assist_bank": 68.0, "agile_pitch": 45.0, "agile_bank": 75.0,
		"max_ang_accel": Vector3(3.0, 1.2, 7.0), "gust_response": 0.4,
		"main_rotor_center": Vector3.ZERO, "main_rotor_radius": 0.0, "tail_rotor_center": Vector3.ZERO, "tail_rotor_radius": 0.0,
		"belly_drop": 0.6, "gear_count": 3,
		"contacts": [
			[Vector3(0.0, 0.0, -3.14), "gear"], [Vector3(-1.18, 0.0, 0.9), "gear"], [Vector3(1.18, 0.0, 0.9), "gear"],
			[Vector3(0.0, 1.62, -7.9), "fuselage"], [Vector3(0.0, 0.99, 0.0), "fuselage"], [Vector3(0.0, 3.1, -3.6), "fuselage"],
			[Vector3(-1.8, 1.0, 0.6), "fuselage"], [Vector3(1.8, 1.0, 0.6), "fuselage"], [Vector3(-3.02, 1.0, 1.02), "fuselage"], [Vector3(3.02, 1.0, 1.02), "fuselage"],
			[Vector3(-4.75, 1.9, 1.3), "fuselage"], [Vector3(4.75, 1.9, 1.3), "fuselage"],
			[Vector3(0.0, 1.35, 6.2), "tail"], [Vector3(0.0, 5.15, 6.2), "tail"], [Vector3(-2.6, 1.7, 6.0), "tail"], [Vector3(2.6, 1.7, 6.0), "tail"],
		],
		"plane": {
			"wing_area": 27.9, "span": 9.45, "lift_slope": 4.0, "cl0": 0.08, "cl_max": 1.75, "flap_cl0": 0.45, "flap_cl_max": 0.55,
			# clean 0.018, the bombs and their racks the rest
			"cd0": 0.03, "store_cd": 0.012, "gear_cd": 0.02, "flap_cd": 0.05, "oswald": 0.8, "wave_at": 0.90, "wave_cd": 0.037, "control_speed": 150.0,
			"jet": true, "lever_lag": 1.4, "static_thrust": 129000.0, "mil_thrust": 76300.0, "reverse_thrust": 0.0, "air_brake_cd": 0.18, "air_brake_dump": 0.7, "wheel_brakes": 0.56,
			"wheelbase": 4.04, "main_z": 0.9, "wing_y": 1.9, "tail_strike": deg_to_rad(14.0),
			"climb_angle": 32.0, "agile_climb_angle": 50.0, "pull_g": 4.0, "push_g": 3.0, "max_g": 7.5, "max_g_clean": 9.0, "roll_gain": 2.2, "climb_gain": 1.6, "flap_limits_kt": [300.0, 230.0], "flap_seconds": 4.0,
			# nine g at M 0.69 held at 10 t, clean, as in DCS (20 deg/s); the computer keeps it short of the stall
			"lift_at": [[0.2, 1.5], [0.5, 1.3], [0.6, 1.2], [0.8, 1.05], [0.95, 0.95], [1.2, 0.75]], "induced": 0.113, "loose_from": 0.72, "limiter": true,
			"glide_kt": 200.0, "engine_out_kt": 160.0, "gear_kt": 250.0,
		},
	}
	cockpit_eye = Vector3(0.0, 2.76, -4.3)
	cockpit_hide = ["F16_Pilot"]
	_ejects("ACES2", "west", ["F16_Canopy_Hinge"], 30.0)
	ejection["handles"] = [Vector3(0.0, 2.09, -4.555)]
	cockpit_fov = 56.0
	cockpit_look = -0.14
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "f16"
	full_pit_hides = ["F16_Pit"]
	hud_glass = "F16_HudGlass"
	aim_point = Vector3(0, 1.8, 0.0)
	fixed_gun = {"fire_rate": 100.0, "rounds": 511, "round": "20x102", "velocity": 1030.0, "spread": 0.003, "muzzle": Vector3(-0.775, 2.045, -3.6)}
	rocket_muzzles = []
	bomb_nodes = ["F16_Bomb_1", "F16_Bomb_4", "F16_Bomb_2", "F16_Bomb_5", "F16_Bomb_3", "F16_Bomb_6"]
	bomb_kind = "mk82"
	air_missiles = [["aim9", "F16_Missile_1"], ["aim9", "F16_Missile_2"], ["aim9", "F16_Missile_3"], ["aim9", "F16_Missile_4"]]
	rotor_sound_at = Vector3(0, 1.9, 5.5)
	engine_sound_at = Vector3(0, 1.9, 5.5)


## A-10A Thunderbolt II, for the player and the computer. GAU-8/A with 1,174 shells and eight Mk 82, two Mavericks
## and two Sidewinders. Model: tools/jets/a10_strike.py, cockpit: tools/a10/ and scripts/jet/.
func _a10() -> void:
	_strike_jet("a10", "A-10 WARTHOG")
	model_path = "res://models/a10_strike.glb"
	flight = {
		# 11.3 t empty, 3.8 t of weapons, the fuel for a short runway; two TF34 turbofans of 40 kN
		"mass": 16500.0, "spool_up_time": 9.0, "spool_down_time": 25.0,
		"pitch_rate": 0.5, "roll_rate": 1.6, "yaw_rate": 0.5, "response": 5.0,
		"inertia": Vector3(130000.0, 230000.0, 105000.0),
		"top_speed_kt": 390.0, "max_assist_pitch": 30.0, "max_assist_bank": 62.0, "agile_pitch": 40.0, "agile_bank": 72.0,
		"max_ang_accel": Vector3(2.5, 1.2, 5.0), "gust_response": 0.5,
		"main_rotor_center": Vector3.ZERO, "main_rotor_radius": 0.0, "tail_rotor_center": Vector3.ZERO, "tail_rotor_radius": 0.0,
		"belly_drop": 0.5, "gear_count": 3,
		"contacts": [
			[Vector3(0.34, 0.0, -4.8), "gear"], [Vector3(-2.735, 0.0, 0.73), "gear"], [Vector3(2.735, 0.0, 0.73), "gear"],
			[Vector3(0.0, 1.7, -8.0), "fuselage"], [Vector3(0.0, 1.2, -4.0), "fuselage"], [Vector3(-2.735, 1.0, 0.9), "fuselage"], [Vector3(2.735, 1.0, 0.9), "fuselage"],
			[Vector3(0.0, 3.6, -3.8), "fuselage"], [Vector3(-1.66, 0.9, 0.0), "fuselage"], [Vector3(1.66, 0.9, 0.0), "fuselage"],
			[Vector3(-1.45, 3.6, 3.0), "fuselage"], [Vector3(1.45, 3.6, 3.0), "fuselage"], [Vector3(-8.7, 2.3, 0.9), "fuselage"], [Vector3(8.7, 2.3, 0.9), "fuselage"],
			[Vector3(0.0, 1.9, 7.9), "tail"], [Vector3(-2.75, 4.4, 7.2), "tail"], [Vector3(2.75, 4.4, 7.2), "tail"],
		],
		"plane": {
			"wing_area": 47.0, "span": 17.5, "lift_slope": 4.9, "cl0": 0.22, "cl_max": 1.8, "flap_cl0": 0.85, "flap_cl_max": 0.5,
			"cd0": 0.04, "store_cd": 0.008, "gear_cd": 0.015, "flap_cd": 0.05, "oswald": 0.85, "wave_at": 0.62, "wave_cd": 0.09, "control_speed": 110.0,
			"jet": true, "lever_lag": 1.1, "static_thrust": 80600.0, "reverse_thrust": 0.0, "air_brake_cd": 0.14, "air_brake_dump": 0.6, "wheel_brakes": 0.52,
			"wheelbase": 5.53, "main_z": 0.73, "wing_y": 1.95, "tail_strike": deg_to_rad(12.0),
			"climb_angle": 30.0, "agile_climb_angle": 45.0, "pull_g": 3.0, "push_g": 2.0, "max_g": 5.5, "max_g_clean": 7.3, "roll_gain": 2.2, "climb_gain": 1.2, "flap_limits_kt": [230.0, 185.0], "flap_seconds": 5.0,
			"glide_kt": 150.0, "engine_out_kt": 140.0, "gear_kt": 190.0,
		},
	}
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	fire_bottles = ["LEFT", "RIGHT"]
	full_pit = "a10"
	full_pit_hides = ["A10_Front", "A10_Glass", "A10_Canopy_Hinge", "A10_Pit", "A10_Gear_N_Hinge", "A10_NoseDoor_Hinge"]
	cockpit_eye = Vector3(0.0, 3.3, -4.605)
	cockpit_hide = ["A10_Pilot"]
	_ejects("ACES2", "west", ["A10_Canopy_Hinge"])
	aim_point = Vector3(0, 2.0, 0.0)
	fixed_gun = {"fire_rate": 65.0, "rounds": 1174, "round": "30x173", "velocity": 1010.0, "spread": 0.0025, "muzzle": Vector3(-0.05, 1.735, -8.2)}
	rocket_muzzles = []
	bomb_nodes = ["A10_Bomb_1", "A10_Bomb_4", "A10_Bomb_7", "A10_Bomb_8", "A10_Bomb_2", "A10_Bomb_6", "A10_Bomb_3", "A10_Bomb_5"]
	bomb_stations = [4, 8, 5, 7, 4, 8, 4, 8]
	bomb_kind = "mk82"
	missile_kind = "agm65"
	missile_nodes = ["A10_Maverick_1", "A10_Maverick_2"]
	missile_muzzles = [Vector3(-3.63, 1.235, -0.14), Vector3(3.63, 1.235, -0.14)]
	air_missiles = [["aim9", "A10_Missile_1"], ["aim9", "A10_Missile_2"]]
	sounds["cannon_loop"] = "a10_gun_loop"
	rotor_sound_at = Vector3(0, 3.0, 4.6)
	engine_sound_at = Vector3(0, 3.0, 4.6)


## The flight numbers of a fast jet with its wheels under it, from the sizes of its model: nose, canopy, wing tip, tail,
## fin top, tailplane tip (right-hand side, model frame), belly height, nose and main wheel (x, z), and what differs.
func _fast_jet(at: Dictionary, own: Dictionary, wing: Dictionary) -> void:
	var tip: Vector3 = at["tip"]
	var stab: Vector3 = at["stab"]
	var nose: Vector3 = at["nose"]
	var main: Vector2 = at["main"]
	var hang: Vector3 = at["low"]           # the lowest thing under the wing
	var mirror := Vector3(-1, 1, 1)
	flight = {
		"spool_up_time": 5.0, "spool_down_time": 20.0,
		"pitch_rate": 0.6, "roll_rate": 2.0, "yaw_rate": 0.5, "response": 6.0,
		"max_assist_pitch": 30.0, "max_assist_bank": 68.0, "agile_pitch": 45.0, "agile_bank": 75.0,
		"max_ang_accel": Vector3(3.0, 1.2, 6.0), "gust_response": 0.4,
		"main_rotor_center": Vector3.ZERO, "main_rotor_radius": 0.0, "tail_rotor_center": Vector3.ZERO, "tail_rotor_radius": 0.0,
		"belly_drop": 0.6, "gear_count": 3,
		"contacts": [
			[Vector3(0.0, 0.0, at["nose_wheel"]), "gear"], [Vector3(-main.x, 0.0, main.y), "gear"], [Vector3(main.x, 0.0, main.y), "gear"],
			[nose, "fuselage"], [Vector3(0.0, at["belly"], 0.0), "fuselage"], [Vector3(0.0, at["belly"], nose.z * 0.5), "fuselage"], [at["canopy"], "fuselage"],
			[hang * mirror, "fuselage"], [hang, "fuselage"], [tip * mirror, "fuselage"], [tip, "fuselage"],
			[at["tail"], "tail"], [at["fin"], "tail"], [stab * mirror, "tail"], [stab, "tail"],
		],
		"plane": {
			"lift_slope": 4.0, "cl0": 0.08, "cl_max": 1.7, "flap_cl0": 0.45, "flap_cl_max": 0.55,
			"cd0": 0.028, "gear_cd": 0.02, "flap_cd": 0.05, "oswald": 0.75, "wave_at": 0.88, "wave_cd": 0.03, "control_speed": 150.0,
			"jet": true, "lever_lag": 1.4, "reverse_thrust": 0.0, "air_brake_cd": 0.12, "air_brake_dump": 0.7, "wheel_brakes": 0.55,
			"wheelbase": main.y - float(at["nose_wheel"]), "main_z": main.y, "wing_y": tip.y, "tail_strike": deg_to_rad(12.0),
			"climb_angle": 32.0, "agile_climb_angle": 50.0, "pull_g": 4.0, "push_g": 3.0, "max_g": 7.0, "roll_gain": 2.0, "climb_gain": 1.6, "flap_limits_kt": [300.0, 230.0], "flap_seconds": 4.0,
			"glide_kt": 210.0, "engine_out_kt": 180.0, "gear_kt": 250.0,
		},
	}
	flight.merge(own, true)
	(flight["plane"] as Dictionary).merge(wing, true)
	aim_point = Vector3(0, (float(at["belly"]) + nose.y) * 0.5 + 0.3, 0.0)
	engine_sound_at = at["engine"]
	rotor_sound_at = engine_sound_at
	# the plain cockpit of tools/jets/office.py
	cockpit_fov = 56.0
	cockpit_look = -0.14


## F-15C Eagle of the 36th Tactical Fighter Wing at Bitburg: NATO's fighter, for the player and the computer like the
## other five below. Four Sparrows on the body, four Sidewinders under the wings, M61 with 940 rounds in the right
## wing root. Model: tools/jets/f15.py
func _f15() -> void:
	_strike_jet("f15", "F-15C EAGLE")
	# 12.8 t empty, two F100 of 106 kN with the afterburners
	_fast_jet({"nose": Vector3(0, 1.95, -11.2), "belly": 1.25, "canopy": Vector3(0, 3.8, -5.6), "tip": Vector3(6.5, 2.37, 3.2), "tail": Vector3(0, 2.25, 8.2),
		"fin": Vector3(1.65, 5.77, 6.3), "stab": Vector3(4.2, 2.25, 8.0), "low": Vector3(2.9, 1.9, 0.5), "nose_wheel": -5.45, "main": Vector2(1.38, 0.05), "engine": Vector3(0, 2.28, 6.0)},
		{"mass": 19500.0, "inertia": Vector3(220000.0, 260000.0, 38000.0), "top_speed_kt": 800.0, "roll_rate": 2.8},
		{"wing_area": 56.5, "span": 13.05, "static_thrust": 211000.0, "mil_thrust": 130000.0, "cd0": 0.0235, "store_cd": 0.004, "oswald": 0.7, "max_g": 9.0,
			# the charts of the DCS F-15C's manual: 5.4 g held at M 0.5, 8.5 at 0.7 (16.8 t, clean, sea level)
			"lift_slope": 3.7, "lift_at": [[0.2, 1.5], [0.4, 1.3], [0.55, 1.1], [0.7, 1.0], [0.9, 0.85], [1.2, 0.62]], "induced": 0.15, "loose_from": 0.6, "wave_cd": 0.02,
			"g_at": [[0.78, 10.8], [0.93, 9.0], [1.2, 10.8]], "g_mass": 16960.0})
	cockpit_eye = Vector3(0, 3.45, -6.08)
	cockpit_hide = ["F15_Pilot"]
	_ejects("ACES2", "west", ["F15_Canopy_Hinge"])
	ejection["handles"] = [Vector3(-0.205, 2.81, -6.335), Vector3(0.205, 2.81, -6.335)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "f15"
	full_pit_hides = ["F15_Pit"]
	hud_glass = "F15_HudGlass"
	fixed_gun = {"fire_rate": 100.0, "rounds": 940, "round": "20x102", "velocity": 1030.0, "spread": 0.003, "muzzle": Vector3(1.74, 2.69, -3.4)}
	air_missiles = []
	for k in [1, 2, 3, 4]:
		air_missiles.append(["aim7", "F15_Missile_%d" % k])
	for k in [5, 6, 7, 8]:
		air_missiles.append(["aim9", "F15_Missile_%d" % k])


## MiG-29 (9-12) of the 16th Air Army in East Germany: the Soviet fighter. Two R-27R, four R-60M, GSh-301 with 150
## shells in the left wing root. Model: tools/jets/mig29.py
func _mig29() -> void:
	_strike_jet("mig29", "MIG-29 FULCRUM")
	# 10.9 t empty, two RD-33 of 81 kN
	_fast_jet({"nose": Vector3(0, 1.7, -9.2), "belly": 1.05, "canopy": Vector3(0, 3.3, -4.3), "tip": Vector3(5.86, 1.79, 3.1), "tail": Vector3(0, 2.0, 6.8),
		"fin": Vector3(2.07, 4.65, 4.9), "stab": Vector3(3.8, 1.8, 6.3), "low": Vector3(2.55, 1.35, 0.8), "nose_wheel": -3.25, "main": Vector2(1.55, 0.45), "engine": Vector3(0, 1.6, 4.8)},
		{"mass": 14800.0, "inertia": Vector3(130000.0, 150000.0, 25000.0), "top_speed_kt": 790.0, "roll_rate": 2.2},
		{"wing_area": 38.0, "span": 11.36, "static_thrust": 162800.0, "mil_thrust": 98800.0, "cd0": 0.025, "store_cd": 0.004, "oswald": 0.74, "max_g": 9.0,
			# 6.4 g held at 700 km/h, 20 deg/s at 800 (13 t); nine g at M 0.55 with 26 degrees of angle of attack; seven past M 0.85
			"lift_slope": 3.6, "lift_at": [[0.2, 1.6], [0.5, 1.5], [0.6, 1.38], [0.8, 1.05], [0.95, 0.9], [1.2, 0.7]], "induced": 0.125, "loose_from": 0.75,
			"g_at": [[0.85, 9.0], [0.93, 7.0]], "g_mass": 15000.0})
	cockpit_eye = Vector3(0, 3.02, -4.58)
	cockpit_hide = ["MiG29_Pilot"]
	_ejects("K36", "east", ["MiG29_Canopy_Hinge"])
	ejection["handles"] = [Vector3(0.0, 2.35, -4.85)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "mig29"
	full_pit_hides = ["MiG29_Pit"]
	hud_glass = "MiG29_HudGlass"
	fixed_gun = {"fire_rate": 25.0, "rounds": 150, "round": "30x165", "velocity": 860.0, "spread": 0.003, "muzzle": Vector3(-0.72, 2.0, -5.75)}
	air_missiles = []
	for k in [1, 2]:
		air_missiles.append(["r27", "MiG29_Missile_%d" % k])
	for k in [3, 4, 5, 6]:
		air_missiles.append(["r60", "MiG29_Missile_%d" % k])
	# 17 m2 out of the cone between the engines, not above 320 km/h
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(0, 1.88, 5.67), "kt": 173.0, "tears_kt": 205.0, "cds": 9.5, "size": 0.95, "dye": Color(0.52, 0.51, 0.48)}


## Tornado GR.1 of the RAF in Germany, in under the radar with four 1,000 lb bombs and two Sidewinders
## on the inner sides of the wing pylons; one of its two 27 mm Mausers
## fires (the 25 mm round is the nearest there is). Model: tools/jets/tornado.py
func _tornado() -> void:
	_strike_jet("tornado", "TORNADO GR.1")
	# 13.9 t empty, two RB199 of 71 kN with thrust reversers, flaps over the whole wing
	_fast_jet({"nose": Vector3(0, 1.98, -9.15), "belly": 0.95, "canopy": Vector3(0, 3.55, -4.2), "tip": Vector3(6.23, 2.44, 2.4), "tail": Vector3(0, 2.28, 7.3),
		"fin": Vector3(0, 6.01, 6.4), "stab": Vector3(3.4, 2.2, 6.6), "low": Vector3(2.6, 1.2, 0.8), "nose_wheel": -5.3, "main": Vector2(1.5, 0.35), "engine": Vector3(0, 2.2, 5.0)},
		{"mass": 21000.0, "inertia": Vector3(170000.0, 200000.0, 40000.0), "top_speed_kt": 780.0, "roll_rate": 1.8},
		{"wing_area": 34.0, "span": 12.5, "static_thrust": 142000.0, "mil_thrust": 81000.0, "store_cd": 0.008, "swept_span": 8.6, "swept_wave_at": 0.96, "wave_at": 0.80, "max_g": 6.0, "max_g_clean": 7.5, "flap_cl_max": 1.0, "flap_cl0": 0.7, "reverse_thrust": 30000.0,
			"lift_at": [[0.2, 1.4], [0.6, 1.15], [0.8, 0.95], [1.0, 0.75]], "induced": 0.085, "induced_swept": 0.2, "loose_from": 0.6})
	cockpit_eye = Vector3(0, 3.18, -4.95)
	cockpit_hide = ["Tornado_Pilot"]
	_ejects("MK10", "raf", ["Tornado_Canopy_Hinge"], 13.0, [Vector3(0.0, 0.02, 1.27)])
	ejection["handles"] = [Vector3(0.0, 2.48, -5.215)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "tornado"
	full_pit_hides = ["Tornado_Pit"]
	hud_glass = "Tornado_HudGlass"
	fixed_gun = {"fire_rate": 28.0, "rounds": 180, "round": "25x137", "velocity": 1025.0, "spread": 0.003, "muzzle": Vector3(0.33, 1.38, -7.15)}
	bomb_nodes = ["Tornado_Bomb_1", "Tornado_Bomb_2", "Tornado_Bomb_3", "Tornado_Bomb_4"]
	bomb_kind = "gp1000"
	air_missiles = [["aim9", "Tornado_Missile_5"], ["aim9", "Tornado_Missile_6"]]


## Su-24M Fencer of the 24th Air Army: the Soviet bomber for the big bombs: four FAB-500, two
## television guided Kh-29T and two R-60M to defend itself. GSh-6-23 under the belly.
## Model: tools/jets/su24.py
func _su24() -> void:
	_strike_jet("su24", "SU-24M FENCER")
	# 22.3 t empty, two AL-21F of 110 kN
	_fast_jet({"nose": Vector3(0, 2.3, -12.65), "belly": 1.2, "canopy": Vector3(0, 3.95, -7.2), "tip": Vector3(7.87, 2.76, 5.4), "tail": Vector3(0, 2.6, 10.9),
		"fin": Vector3(0, 6.72, 10.3), "stab": Vector3(4.2, 2.4, 9.8), "low": Vector3(2.32, 1.85, 0.2), "nose_wheel": -8.15, "main": Vector2(1.75, 1.0), "engine": Vector3(0, 2.5, 9.0)},
		{"mass": 34000.0, "inertia": Vector3(420000.0, 470000.0, 75000.0), "top_speed_kt": 750.0, "roll_rate": 1.5, "max_assist_bank": 64.0},
		{"wing_area": 55.0, "span": 15.75, "static_thrust": 220000.0, "mil_thrust": 153000.0, "store_cd": 0.009, "swept_span": 10.4, "swept_wave_at": 0.96, "wave_at": 0.80, "pull_g": 3.0, "max_g": 5.5, "max_g_clean": 6.5, "flap_cl_max": 0.75, "flap_cl0": 0.6,
			"lift_at": [[0.2, 1.35], [0.6, 1.05], [0.8, 0.9], [1.0, 0.7]], "induced": 0.085, "induced_swept": 0.2, "loose_from": 0.5})
	cockpit_eye = Vector3(-0.36, 3.42, -7.58)
	cockpit_hide = ["Su24_Pilot"]
	_ejects("K36", "east", ["Su24_CanopyL_Hinge", "Su24_CanopyR_Hinge"], 13.0, [Vector3(0.72, 0.0, 0.0)])
	ejection["handles"] = [Vector3(-0.36, 2.75, -7.85)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "su24"
	full_pit_hides = ["Su24_Pit"]
	hud_glass = "Su24_HudGlass"
	fixed_gun = {"fire_rate": 90.0, "rounds": 500, "round": "23x115", "velocity": 715.0, "spread": 0.004, "muzzle": Vector3(0.46, 1.5, -4.05)}
	bomb_nodes = ["Su24_Bomb_1", "Su24_Bomb_2", "Su24_Bomb_3", "Su24_Bomb_4"]
	bomb_kind = "fab500"
	missile_kind = "kh29"
	missile_nodes = ["Su24_Missile_5", "Su24_Missile_6"]
	missile_muzzles = [Vector3(2.32, 1.995, 0.05), Vector3(-2.32, 1.995, 0.05)]
	air_missiles = [["r60", "Su24_Missile_7"], ["r60", "Su24_Missile_8"]]
	# two of 25 m2 side by side out of the drum at the foot of the fin, not above 320 km/h
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(0, 3.23, 9.42), "kt": 173.0, "tears_kt": 205.0, "cds": 28.0, "size": 1.16, "dye": Color(0.50, 0.48, 0.43), "twin": true}


## RF-4C Phantom of the 26th Tactical Reconnaissance Wing at Zweibruecken: cameras instead of weapons, and no head-up
## display.
## Model: tools/jets/rf4.py
func _rf4() -> void:
	_strike_jet("rf4", "RF-4C PHANTOM")
	# 13.3 t empty, two J79 of 76 kN
	_fast_jet({"nose": Vector3(0, 1.72, -10.25), "belly": 0.95, "canopy": Vector3(0, 3.35, -5.0), "tip": Vector3(5.88, 1.8, 3.7), "tail": Vector3(0, 2.02, 8.1),
		"fin": Vector3(0, 4.83, 7.2), "stab": Vector3(2.6, 1.6, 7.2), "low": Vector3(3.3, 0.9, 1.0), "nose_wheel": -6.05, "main": Vector2(2.68, 0.95), "engine": Vector3(0, 1.69, 4.5)},
		{"mass": 20500.0, "inertia": Vector3(200000.0, 225000.0, 38000.0), "top_speed_kt": 780.0},
		{"wing_area": 49.2, "span": 11.7, "static_thrust": 151000.0, "mil_thrust": 97000.0, "cd0": 0.024, "oswald": 0.62, "cl_max": 1.35, "flap_cl_max": 0.9, "flap_cl0": 0.6, "max_g": 7.3,
			# F-4E at 19.4 t: 4.2 g held at M 0.5, 7 at 0.77; the hard wing of the RF-4C gives up sooner
			"lift_slope": 3.3, "lift_at": [[0.2, 1.2], [0.5, 1.02], [0.65, 0.9], [0.8, 0.8], [0.95, 0.68], [1.2, 0.55]], "induced": 0.125, "loose_from": 0.72,
			"g_at": [[0.7, 7.5], [1.05, 5.8]], "g_mass": 19400.0})
	cockpit_eye = Vector3(0, 3.08, -5.55)
	cockpit_hide = ["RF4_Pilot"]
	_ejects("H7", "west", ["RF4_Canopy_Hinge", "RF4_Canopy2_Hinge"], 13.0, [Vector3(0.0, 0.09, 1.43)])
	ejection["handles"] = [Vector3(0.0, 2.4, -5.79)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "rf4"
	full_pit_hides = ["RF4_Pit"]
	hud_glass = ""
	cameras = 60
	# 16 ft ring-slot canopy out of the tail cone, not above 200 knots
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(0, 2.67, 7.9), "kt": 200.0, "tears_kt": 230.0, "cds": 10.5, "size": 1.00, "dye": Color(0.76, 0.56, 0.02)}


## Su-17M4R Fitter with the KKR-1 camera pod under the belly, two R-60s and two 30 mm guns in the wing roots with 160
## shells. The computer's (ReconJet) only takes pictures. Model: tools/jets/su17.py
func _su17() -> void:
	_strike_jet("su17", "SU-17M4R FITTER")
	# 10.8 t empty, one AL-21F of 110 kN
	_fast_jet({"nose": Vector3(0, 2.18, -8.43), "belly": 0.75, "canopy": Vector3(0, 3.4, -4.8), "tip": Vector3(6.16, 1.68, 3.9), "tail": Vector3(0, 2.48, 8.4),
		"fin": Vector3(0, 4.98, 7.6), "stab": Vector3(2.4, 1.9, 7.2), "low": Vector3(1.45, 1.2, -0.7), "nose_wheel": -4.75, "main": Vector2(1.95, 0.6), "engine": Vector3(0, 1.92, 6.8)},
		{"mass": 15200.0, "inertia": Vector3(115000.0, 125000.0, 22000.0), "top_speed_kt": 760.0},
		{"wing_area": 38.5, "span": 12.3, "static_thrust": 110000.0, "mil_thrust": 76500.0, "swept_span": 10.0, "swept_wave_at": 0.96, "wave_at": 0.82, "cl_max": 1.45, "flap_cl_max": 0.8, "flap_cl0": 0.55, "max_g": 7.0,
			"lift_at": [[0.2, 1.3], [0.6, 1.05], [0.8, 0.88], [1.0, 0.7]], "induced": 0.1, "induced_swept": 0.2, "loose_from": 0.5})
	cockpit_eye = Vector3(0, 3.1, -5.18)
	cockpit_hide = ["Su17_Pilot"]
	_ejects("K36", "east", ["Su17_Canopy_Hinge"])
	ejection["handles"] = [Vector3(0.0, 2.43, -5.45)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "su17"
	full_pit_hides = ["Su17_Pit"]
	hud_glass = "Su17_HudGlass"
	cameras = 60
	fixed_gun = {"fire_rate": 30.0, "rounds": 160, "round": "30x165", "velocity": 780.0, "spread": 0.004, "muzzle": Vector3(1.02, 1.76, -3.8)}
	air_missiles = [["r60", "Su17_Missile_1"], ["r60", "Su17_Missile_2"]]
	# PTK-12545-70: 21 m2 out of the cone at the foot of the fin, not above 320 km/h
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(0, 2.64, 7.47), "kt": 173.0, "tears_kt": 205.0, "cds": 11.8, "size": 1.06, "dye": Color(0.52, 0.51, 0.48)}


## F-104G Starfighter of the Luftwaffe's fighter-bomber wings in the late 1970s: full tip tanks, two 1,000 lb bombs, two
## Sidewinders under the belly, M61 with 725 rounds in the left side. Small wings: fast, and it wants a long runway.
## No flares and no warning receiver in this one. Model: tools/jets/f104.py
func _f104() -> void:
	_strike_jet("f104", "F-104G STARFIGHTER")
	# 6.4 t empty, one J79 of 70 kN with the afterburner; air blown over the flaps
	_fast_jet({"nose": Vector3(0, 1.5, -9.3), "belly": 0.62, "canopy": Vector3(0, 2.49, -5.5), "tip": Vector3(3.56, 1.1, 1.0), "tail": Vector3(0, 1.75, 7.0),
		"fin": Vector3(0, 4.06, 5.9), "stab": Vector3(1.81, 3.8, 6.6), "low": Vector3(1.95, 0.6, 1.1), "nose_wheel": -3.87, "main": Vector2(1.38, 0.75), "engine": Vector3(0, 1.78, 5.5)},
		{"mass": 10600.0, "inertia": Vector3(78000.0, 82000.0, 9000.0), "top_speed_kt": 790.0, "roll_rate": 2.2},
		{"wing_area": 18.2, "span": 6.68, "static_thrust": 70300.0, "mil_thrust": 44500.0, "cd0": 0.03, "store_cd": 0.008, "oswald": 0.8, "wave_at": 0.92, "cl_max": 1.5, "flap_cl_max": 0.9, "flap_cl0": 0.6, "max_g": 5.5,
			# 5 g held at M 0.6, 15 deg/s at the most, at 420 kt (8.6 t)
			"lift_at": [[0.2, 1.1], [0.5, 0.98], [0.65, 0.95], [0.8, 0.82], [1.0, 0.65], [1.3, 0.5]], "induced": 0.155, "loose_from": 0.7, "max_g_clean": 7.33, "g_at": [[0.9, 7.33], [1.1, 6.5]], "g_mass": 9500.0})
	cockpit_eye = Vector3(0, 2.265, -5.5)
	cockpit_hide = ["F104_Pilot"]
	_ejects("GQ7", "west", ["F104_Canopy_Hinge"])
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "f104"
	full_pit_hides = ["F104_Pit"]
	ejection["handles"] = [Vector3(0.0, 1.69, -5.81)]      # the striped loop between the knees
	hud_glass = "F104_HudGlass"
	fixed_gun = {"fire_rate": 100.0, "rounds": 725, "round": "20x102", "velocity": 1030.0, "spread": 0.003, "muzzle": Vector3(-0.46, 1.23, -6.3)}
	bomb_nodes = ["F104_Bomb_1", "F104_Bomb_2"]
	# MB-7: 16 ft ring-slot canopy, out of the door behind the keel; not above 205 knots
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(-0.13, 0.95, 3.97), "kt": 205.0, "tears_kt": 235.0, "cds": 10.5, "dye": Color(0.76, 0.56, 0.02), "own_door": true}
	bomb_stations = [5, 2]                 # as the armament panel in the cockpit counts them, from the left wing tip
	bomb_kind = "gp1000"
	air_missiles = [["aim9", "F104_Missile_3"], ["aim9", "F104_Missile_4"]]


## MiG-21SM of the Soviet and East German fighter regiments in the late 1970s: two FAB-500, two R-60, GSh-23L with 200
## shells under the belly. Small and light. Model: tools/jets/mig21.py
func _mig21() -> void:
	_strike_jet("mig21", "MIG-21SM FISHBED")
	# 5.9 t empty, one R-13-300 of 64 kN with the afterburner
	_fast_jet({"nose": Vector3(0, 1.55, -7.3), "belly": 0.4, "canopy": Vector3(0, 2.7, -3.1), "tip": Vector3(3.57, 1.51, 2.6), "tail": Vector3(0, 1.65, 5.8),
		"fin": Vector3(0, 4.06, 6.3), "stab": Vector3(1.8, 1.74, 6.6), "low": Vector3(2.0, 0.8, 0.8), "nose_wheel": -3.97, "main": Vector2(1.40, 0.72), "engine": Vector3(0, 1.65, 4.8)},
		{"mass": 9300.0, "inertia": Vector3(52000.0, 56000.0, 6500.0), "top_speed_kt": 700.0, "roll_rate": 2.3},
		{"wing_area": 23.0, "span": 7.15, "static_thrust": 63700.0, "mil_thrust": 40300.0, "cd0": 0.027, "store_cd": 0.008, "oswald": 0.8, "wave_at": 0.92, "cl_max": 1.5, "flap_cl_max": 0.7, "flap_cl0": 0.5, "max_g": 6.0,
			# the bis holds 6.6 g at M 0.8 and 1,000 m (7.5 t); 8.5 g at the most, 7 past M 0.8
			"lift_slope": 3.0, "lift_at": [[0.2, 1.25], [0.5, 1.08], [0.65, 0.98], [0.8, 0.86], [0.95, 0.75], [1.2, 0.6]], "induced": 0.18, "loose_from": 0.55, "max_g_clean": 8.5, "g_at": [[0.8, 8.5], [0.88, 7.0]], "g_mass": 8000.0})
	cockpit_eye = Vector3(0, 2.47, -3.1)
	cockpit_hide = ["MiG21_Pilot"]
	_ejects("KM1", "east", ["MiG21_Canopy_Hinge"])
	ejection["seat_at"] -= Vector3(0, 0.02, 0)      # the canopy is low: room over his helmet
	ejection["handles"] = [Vector3(0.0, 1.79, -3.37)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "mig21"
	full_pit_hides = ["MiG21_Pit"]
	hud_glass = "MiG21_HudGlass"
	fixed_gun = {"fire_rate": 56.0, "rounds": 200, "round": "23x115", "velocity": 715.0, "spread": 0.004, "muzzle": Vector3(0.0, 0.99, -1.1)}
	bomb_nodes = ["MiG21_Bomb_1", "MiG21_Bomb_2"]
	bomb_kind = "fab500"
	bomb_stations = [1, 2]
	air_missiles = [["r60", "MiG21_Missile_3"], ["r60", "MiG21_Missile_4"]]
	# 16 m2 out of the tube at the foot of the fin, not above 320 km/h
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(0, 2.24, 5.42), "kt": 173.0, "tears_kt": 205.0, "cds": 9.0, "size": 0.93, "dye": Color(0.50, 0.48, 0.43)}


## MiG-23M of the 16th Air Army in the late 1970s, the Soviet fighter before the MiG-29: two radar-guided R-23R, two
## R-60, GSh-23L with 200 shells. Its wings swing back with speed. Model: tools/jets/mig23.py
func _mig23() -> void:
	_strike_jet("mig23", "MIG-23M FLOGGER")
	# 10.5 t empty, one R-29 of 123 kN with the afterburner
	_fast_jet({"nose": Vector3(0, 1.78, -8.7), "belly": 0.74, "canopy": Vector3(0, 2.88, -4.5), "tip": Vector3(6.9, 2.13, 1.9), "tail": Vector3(0, 2.1, 7.0),
		"fin": Vector3(0, 5.06, 6.5), "stab": Vector3(2.74, 2.49, 7.2), "low": Vector3(1.49, 1.6, -0.5), "nose_wheel": -4.78, "main": Vector2(1.42, 1.0), "engine": Vector3(0, 2.18, 6.0)},
		{"mass": 15400.0, "inertia": Vector3(118000.0, 128000.0, 20000.0), "top_speed_kt": 730.0, "roll_rate": 2.0},
		{"wing_area": 36.0, "span": 13.97, "static_thrust": 122500.0, "mil_thrust": 81400.0, "cd0": 0.027, "store_cd": 0.005, "swept_span": 7.78, "swept_wave_at": 0.98, "wave_at": 0.82, "cl_max": 1.5, "flap_cl_max": 0.8, "flap_cl0": 0.55, "max_g": 7.5,
			# 13.4 deg/s held at 1,000 m with the wings half back
			"lift_at": [[0.2, 1.35], [0.6, 1.1], [0.8, 0.95], [1.0, 0.72]], "induced": 0.08, "induced_swept": 0.13, "loose_from": 0.4, "g_at": [[0.85, 8.0], [0.95, 7.0]], "g_mass": 15000.0})
	cockpit_eye = Vector3(0, 2.665, -4.48)
	cockpit_hide = ["MiG23_Pilot"]
	_ejects("KM1", "east", ["MiG23_Canopy_Hinge"])
	ejection["seat_at"] -= Vector3(0, 0.05, 0)      # the canopy is low: room over his helmet
	ejection["handles"] = [Vector3(0.0, 1.985, -4.75)]
	doors = {"door_cockpit_l": "Canopy_Open"}
	door_labels = {"door_cockpit_l": "CANOPY"}
	full_pit = "mig23"
	full_pit_hides = ["MiG23_Pit"]
	hud_glass = "MiG23_HudGlass"
	fixed_gun = {"fire_rate": 56.0, "rounds": 200, "round": "23x115", "velocity": 715.0, "spread": 0.004, "muzzle": Vector3(0.0, 1.315, -3.45)}
	air_missiles = [["r23", "MiG23_Missile_1"], ["r23", "MiG23_Missile_2"], ["r60", "MiG23_Missile_3"], ["r60", "MiG23_Missile_4"]]
	# 21 m2 out of the bullet at the foot of the fin, not above 320 km/h
	drag_chute = {"model": "res://models/drag_chute_f104.glb", "at": Vector3(0, 3.15, 7.02), "kt": 173.0, "tears_kt": 205.0, "cds": 11.8, "size": 1.06, "dye": Color(0.50, 0.48, 0.43)}


## AH-1F Cobra, the US Army's attack helicopter of 1988: flown by the computer only (not in ORDER). M197 under the
## chin, eight TOW, two pods of 19 Hydra 70. One engine, two blades. Model: tools/jets/ah1f.py
func _ah1f() -> void:
	_ah1z()
	id = "ah1f"
	display_name = "AH-1F COBRA"
	fire_bottles = []
	model_path = "res://models/ah1f.glb"
	damage_path = "res://data/damage/ah1f.json"
	rotor_cycles_per_second = 324.0 / 60.0
	main_blades = ["AH1F_MainRotor"]
	tail_blades = ["AH1F_TailRotor"]
	flight.merge({
		# 4.5 t with eight TOW; one T53-L-703 of 1,800 hp
		# two broad blades on a seesaw, 1,290 shp gearbox
		"rotor": {"blades": 2, "chord": 0.76, "tip_speed": 227.0, "lock": 6.0, "hub": 0.0, "flat_plate": 1.7, "engine_kw": 1342.0, "gearbox_kw": 962.0},
		"mass": 4500.0, "max_thrust_ratio": 1.5, "pitch_rate": 1.0, "roll_rate": 1.5, "yaw_rate": 1.1, "response": 2.8,
		"rotor_diameter": 13.41, "thrust_lag": 0.26, "inertia": Vector3(19000.0, 18000.0, 3600.0),
		"top_speed_kt": 135.0, "max_ang_accel": Vector3(2.4, 1.8, 3.8), "flapback": 0.009,
		"main_rotor_center": Vector3(0.0, 3.74, 0.0), "main_rotor_radius": 6.705,
		"tail_rotor_center": Vector3(0.42, 2.8, 8.01), "tail_rotor_radius": 1.295,
		"contacts": [
			[Vector3(-1.03, 0.0, -2.1), "gear"], [Vector3(1.03, 0.0, -2.1), "gear"], [Vector3(-1.03, 0.0, 0.82), "gear"], [Vector3(1.03, 0.0, 0.82), "gear"],
			[Vector3(0.0, 1.31, -4.28), "fuselage"], [Vector3(0.0, 0.33, -3.1), "fuselage"], [Vector3(0.0, 0.33, -1.9), "fuselage"], [Vector3(0.0, 0.45, 1.2), "fuselage"],
			[Vector3(0.0, 2.44, -1.6), "fuselage"], [Vector3(0.0, 2.95, 0.3), "fuselage"], [Vector3(0.0, 2.45, 3.1), "fuselage"],
			[Vector3(-1.7, 0.82, 0.0), "fuselage"], [Vector3(1.7, 0.82, 0.0), "fuselage"], [Vector3(0.0, 3.95, 0.0), "fuselage"],
			[Vector3(0.0, 1.07, 7.9), "tail"], [Vector3(0.0, 3.16, 8.6), "tail"], [Vector3(-1.02, 1.2, 5.1), "tail"], [Vector3(1.02, 1.2, 5.1), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.0, 2.135, -1.62)
	helmet_sight = ""
	sight_eye = Vector3.INF
	sight_display = {}
	sight_gun = ""
	cockpit_hide = ["AH1F_Pilot"]
	aim_point = Vector3(0, 1.5, -0.8)
	gun = {"fire_rate": 11.0, "rounds": 750, "muzzle": Vector3(0.0, 0.0, -1.45), "spread": 0.0045, "spin_up": 0.3,
		"round": "20x102", "velocity": 1030.0, "eye": Vector3(0.0, 1.905, -2.64),
		"yaw_limits": {"L": Vector2(-110.0, 110.0)}, "pitch_limits": Vector2(-50.0, 20.5), "labels": {"L": "GUN"}}
	rocket_muzzles = [Vector3(-1.015, 0.885, -0.75), Vector3(1.015, 0.885, -0.75)]
	missile_muzzles = []
	for y: float in [1.145, 0.905]:
		for x: float in [1.673, 1.417]:
			missile_muzzles.append(Vector3(-x, y, -0.9))
			missile_muzzles.append(Vector3(x, y, -0.9))
	missile_kind = "tow"
	missile_nodes = []
	# two broad blades: the thump of the Huey
	sounds.merge({"rotor": "uh1b_rotor_loop", "turbine": "uh1b_turbine_loop", "start": "uh1b_startup"}, true)
	blade_hz_in_loop = 11.0
	blade_hz_real = 10.8
	turbine_pitch_idle = 0.45
	rotor_sound_at = Vector3(0, 3.7, 0)
	engine_sound_at = Vector3(0, 2.0, 2.0)

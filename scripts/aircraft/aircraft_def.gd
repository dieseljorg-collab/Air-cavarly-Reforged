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
const ORDER := ["uh60", "uh1b", "mi8"]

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
## Door clips that start open when the aircraft spawns (a Huey flies with its cabin doors back).
var doors_open_at_start: Array[String] = []
## A door gun can only shoot while the cabin door on its side is open this far.
var gun_needs_door := false

# --- flight model --------------------------------------------------------------------------------
var flight := {
	"mass": 7500.0, "max_thrust_ratio": 2.0, "spool_up_time": 9.0, "spool_down_time": 16.0,
	"pitch_rate": 1.0, "roll_rate": 1.6, "yaw_rate": 1.1, "response": 3.0,
	"rotor_diameter": 16.4, "thrust_lag": 0.25, "torque_kick": 0.6,
	"inertia": Vector3(52000.0, 50000.0, 8600.0),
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
var door_z := 0.0
var door_half := 0.5          # troops step out within this distance of door_z
var cabin_half_width := 0.85  # the door sill, from the centreline
var rope_anchors: Array[Vector3] = [Vector3(-1.45, 1.95, 0.0), Vector3(1.45, 1.95, 0.0)]
## Model nodes hidden in the game (the AI squad rides in the seats instead of these statues).
var hide_nodes: Array[String] = []
## Full-scale value of each gauge clip (the clip's frame 61). VSI, pitch and roll are centred
## clips: the value is +-this at the ends.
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

# --- engine fire protection --------------------------------------------------------------------
## Fire bottles, one name per shot, used in order. The UH-60 has two (MAIN and RESERVE), either
## one discharged into whichever engine's fire handle is pulled. Empty = fire warning lights only
## (the UH-1B has no fixed engine extinguisher: the crew shut the engine down and autorotate).
var fire_bottles: Array[String] = ["MAIN", "RESERVE"]
## Mi-8: the first shot discharges by itself when a fire is detected (AUTO), the second is manual.
var fire_auto_first := false
## Chance one shot puts the fire out.
var fire_bottle_success := 0.8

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


static func by_id(aircraft_id: String) -> AircraftDef:
	var d := AircraftDef.new()
	match aircraft_id:
		"uh1b":
			d._uh1b()
		"mi8":
			d._mi8()
	return d


static func display_name_of(aircraft_id: String) -> String:
	return by_id(aircraft_id).display_name


## The glb is in the project (the Black Hawk always is).
func available() -> bool:
	return ResourceLoader.exists(model_path)


func _uh1b() -> void:
	id = "uh1b"
	display_name = "UH-1B HUEY"
	fire_bottles = []       # FIRE warning light only; a hand extinguisher in the cabin is no use in flight
	model_path = "res://models/uh1b.glb"
	damage_path = "res://data/damage/uh1b.json"
	rotor_cycles_per_second = 324.0 / 60.0          # clip = 1 turn; 324 rpm
	main_blades = ["UH_MainRotor"]
	tail_blades = ["UH_TailRotor"]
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
		"mass": 3850.0, "max_thrust_ratio": 1.85, "spool_up_time": 11.0, "spool_down_time": 14.0,
		"pitch_rate": 0.95, "roll_rate": 1.35, "yaw_rate": 1.0, "response": 2.6,
		"rotor_diameter": 13.4, "thrust_lag": 0.3, "torque_kick": 0.7,
		"inertia": Vector3(20000.0, 19000.0, 3300.0),
		"main_rotor_center": Vector3(0.0, 3.72, 0.0), "main_rotor_radius": 6.7,
		"tail_rotor_center": Vector3(-0.4, 3.32, 7.93), "tail_rotor_radius": 1.3,
		"gear_count": 4,
		"contacts": [
			[Vector3(-1.25, 0.0, -2.0), "gear"], [Vector3(1.25, 0.0, -2.0), "gear"],
			[Vector3(-1.25, 0.0, 0.8), "gear"], [Vector3(1.25, 0.0, 0.8), "gear"],
			[Vector3(0.0, 0.9, -3.48), "fuselage"],
			[Vector3(-1.1, 0.5, -2.6), "fuselage"], [Vector3(1.1, 0.5, -2.6), "fuselage"],
			[Vector3(-1.1, 0.5, 0.4), "fuselage"], [Vector3(1.1, 0.5, 0.4), "fuselage"],
			[Vector3(-1.1, 2.2, -2.0), "fuselage"], [Vector3(1.1, 2.2, -2.0), "fuselage"],
			[Vector3(-0.5, 2.5, 1.5), "fuselage"], [Vector3(0.5, 2.5, 1.5), "fuselage"],
			[Vector3(0.0, 3.85, 0.0), "fuselage"],
			[Vector3(0.0, 1.55, 8.2), "tail"], [Vector3(0.0, 3.2, 8.0), "tail"],
			[Vector3(-1.32, 1.32, 5.0), "tail"], [Vector3(1.32, 1.32, 5.0), "tail"],
		],
	}, true)
	cockpit_eye = Vector3(0.52, 1.84, -2.05)
	chase_distance = 15.0
	chase_height = 4.5
	chase_focus = 1.9
	cockpit_hide = ["UH_Pilot_R"]
	aim_point = Vector3(0, 1.4, -0.9)
	cabin_floor = 0.75
	seats = [
		Vector3(-0.4, 0.75, -1.3), Vector3(0.4, 0.75, -1.3),
		Vector3(-0.4, 0.75, -0.8), Vector3(0.4, 0.75, -0.8),
		Vector3(-0.6, 0.75, -0.25), Vector3(-0.2, 0.75, -0.25),
		Vector3(0.2, 0.75, -0.25), Vector3(0.6, 0.75, -0.25),
	]
	door_z = -0.9
	door_half = 0.45
	cabin_half_width = 1.05
	rope_anchors = [Vector3(-1.35, 2.05, -0.9), Vector3(1.35, 2.05, -0.9)]
	hide_nodes = ["Mi8_Troop_L1", "Mi8_Troop_L2", "Mi8_Troop_R1", "Mi8_Troop_R2"]
	gauges = {"airspeed_kt": 150.0, "altimeter_ft": 1000.0, "vsi_fpm": 2000.0, "pitch_deg": 30.0, "roll_deg": 30.0}
	door_gun = "m60"
	gun = {"fire_rate": 9.2, "rounds": 1500, "muzzle": Vector3(0.0, 0.035, -0.71), "spread": 0.003, "spin_up": 0.0,
		"round": "762x51", "velocity": 853.0}
	rocket_muzzles = [Vector3(-1.47, 1.06, -0.82), Vector3(1.47, 1.06, -0.82)]
	rockets_per_pod = 24
	rocket_kind = "ffar"
	sounds = {
		"rotor": "uh1b_rotor_loop", "turbine": "uh1b_turbine_loop", "start": "uh1b_startup",
		"gun_loop": "m60_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"rocket": ["ffar_rocket_0", "ffar_rocket_1"], "door_open": "uh1b_door_open", "door_close": "uh1b_door_close",
	}
	blade_hz_in_loop = 11.0
	blade_hz_real = 10.8
	turbine_pitch_idle = 0.45
	rotor_sound_at = Vector3(0, 3.7, 0)
	engine_sound_at = Vector3(0, 2.3, 1.6)


func _mi8() -> void:
	id = "mi8"
	display_name = "MI-8 HIP"
	# two discharges ("1st" automatic on the fire signal, "2nd" by the crew), shared by both
	# engine bays and the main gearbox compartment
	fire_bottles = ["1ST SHOT", "2ND SHOT"]
	fire_auto_first = true
	model_path = "res://models/mi8_gunship.glb"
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
		"mass": 11100.0, "max_thrust_ratio": 1.75, "spool_up_time": 14.0, "spool_down_time": 22.0,
		"pitch_rate": 0.7, "roll_rate": 1.0, "yaw_rate": 0.8, "response": 2.2,
		"rotor_diameter": 21.3, "thrust_lag": 0.4, "torque_kick": 0.5,
		"inertia": Vector3(100000.0, 95000.0, 16000.0),
		"main_rotor_center": Vector3(0.0, 4.52, 0.0), "main_rotor_radius": 10.65,
		"tail_rotor_center": Vector3(-0.45, 4.59, 12.88), "tail_rotor_radius": 1.95,
		"gear_count": 3,
		"contacts": [],     # filled in by _mi8_contacts()
	}, true)
	flight["contacts"] = _mi8_contacts()
	cockpit_eye = Vector3(0.45, 1.9, -4.05)
	chase_distance = 22.0
	chase_height = 6.5
	chase_focus = 2.8
	cockpit_hide = ["Mi8_Pilot_R"]
	aim_point = Vector3(0, 1.7, -0.5)
	cabin_floor = 0.8
	seats = [
		Vector3(-0.85, 0.8, -1.95), Vector3(0.85, 0.8, -1.95),
		Vector3(-0.85, 0.8, -1.15), Vector3(0.85, 0.8, -1.15),
		Vector3(-0.85, 0.8, -0.35), Vector3(0.85, 0.8, -0.35),
		Vector3(-0.85, 0.8, 0.45), Vector3(0.85, 0.8, 0.45),
	]
	door_z = -2.74
	door_half = 0.35
	cabin_half_width = 1.15
	rope_anchors = [Vector3(-1.5, 2.3, -2.74), Vector3(1.5, 2.3, -2.74)]
	hide_nodes = []
	for s in ["L", "R"]:
		for i in range(1, 7):
			hide_nodes.append("Mi8_Troop_%s%d" % [s, i])
	# ANIMATIONS_MI8.md: 400 km/h, 3000 m, +-30 m/s, +-30 deg pitch, +-60 deg roll
	gauges = {"airspeed_kt": 216.0, "altimeter_ft": 9843.0, "vsi_fpm": 5906.0, "pitch_deg": 30.0, "roll_deg": 60.0}
	door_gun = "dshk"
	gun = {"fire_rate": 10.0, "rounds": 750, "muzzle": Vector3(0.0, 0.03, -1.21), "spread": 0.004, "spin_up": 0.0,
		"round": "127x108", "velocity": 840.0}
	rocket_muzzles = [Vector3(-2.55, 1.22, -1.52), Vector3(2.55, 1.22, -1.52)]
	rockets_per_pod = 96
	rocket_kind = "s5"
	sounds = {
		"rotor": "mi8_rotor_loop", "turbine": "mi8_turbine_loop", "start": "mi8_turbine_start",
		"gun_loop": "dshk_burst_loop", "gun_spinup": "", "gun_spindown": "",
		"rocket": ["s5_rocket_0", "s5_rocket_1"], "door_open": "mi8_door_open", "door_close": "mi8_door_close",
	}
	blade_hz_in_loop = 15.0
	blade_hz_real = 16.0
	turbine_pitch_idle = 0.5
	rotor_sound_at = Vector3(0, 4.5, 0)
	engine_sound_at = Vector3(0, 3.2, -1.9)


func _mi8_contacts() -> Array:
	return [
		[Vector3(0.0, 0.0, -3.06), "gear"], [Vector3(-2.2, 0.0, 1.29), "gear"], [Vector3(2.2, 0.0, 1.29), "gear"],
		[Vector3(0.0, 1.1, -5.4), "fuselage"],
		[Vector3(-1.2, 0.65, -3.2), "fuselage"], [Vector3(1.2, 0.65, -3.2), "fuselage"],
		[Vector3(-1.2, 0.65, 2.0), "fuselage"], [Vector3(1.2, 0.65, 2.0), "fuselage"],
		[Vector3(-1.2, 2.6, -3.0), "fuselage"], [Vector3(1.2, 2.6, -3.0), "fuselage"],
		[Vector3(-0.8, 3.5, 1.5), "fuselage"], [Vector3(0.8, 3.5, 1.5), "fuselage"],
		[Vector3(0.0, 4.6, 0.0), "fuselage"],
		[Vector3(0.0, 1.8, 11.1), "tail"], [Vector3(0.0, 4.75, 13.2), "tail"],
		[Vector3(-1.6, 2.95, 10.45), "tail"], [Vector3(1.6, 2.95, 10.45), "tail"],
	]

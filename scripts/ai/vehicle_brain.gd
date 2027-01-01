class_name VehicleBrain
extends RefCounted
## One ground vehicle: friendly M1151 Humvees and an M-ATV, enemy pickup technicals, BRDM-2 scout
## cars and BTR-70 personnel carriers; for the 1991 desert, unarmed Humvees, T-72M1 tanks, ZSU-23-4
## Shilkas and Scud launchers; for Germany in 1988, T-80BV, BMP-2, BM-21 Grad, D-30 and Ural trucks
## (figures from the US Army's Worldwide Equipment Guide), and the US Army's M2, M113, M35, M49, M102,
## M198, M167 and TOW. Plain data and logic, no scene nodes, so it ports to Unity as
## a plain C# class. The MotorPool decides who gets in and where it drives; a VehicleView draws it.
##
## Seats: DRIVER, GUNNER (standing in the hatch or the bed on the mounted gun, or inside the
## turret of the BRDM / BTR), then passengers. The gunner is a normal SoldierBrain in state
## IN_VEHICLE: it picks targets and fires through the battlefield like any soldier. An exposed
## gunner can be shot; a gunner inside a turret ("enclosed") can't, the rounds hit the armour.
## A vehicle without a gun (`armed` false) has no gunner: that seat is one more passenger's.
##
## Armour (take_round): each face has a steel thickness in mm (RHA equivalent). A round that
## still has more penetration (Ballistics.pen_at, falls with range) than the plate's line-of-sight
## thickness goes through and does full damage, scaled up with calibre; one that doesn't only
## chips paint, tyres and glass. So rifles and 7.62 door guns bounce off a BTR, a .50 goes
## through a Humvee's doors, and anything goes through a pickup.

const DRIVER := 0
const GUNNER := 1

const KINDS := {
	# name: on the HUD. seats: driver, gunner, passengers. health: hit points.
	# armour: mm of steel per face; blast: fraction of blast damage that gets through.
	# length/width/height: hit box (m). gun_height: gunner's feet (open) or seat (enclosed) above
	# the ground; gun_z: how far behind the middle the gun ring is (negative = ahead).
	# gun_round: the mounted gun's cartridge; gun_view: how far the gunner spots targets;
	# gun_falloff: hit chance drop-off with range. aa_fire: EnemyAntiAir.ROLE_FIRE entry.
	# stays: true for one that guards its own position and never joins a quick reaction force.
	# armed: false for a vehicle without a gun (its seat 1 is one more passenger).
	# cannon: a tank gun that fires single shells: rest (s) between them, blast radius (m) and
	# damage of the burst among infantry. splinter_proof: small cannon shells (20-30 mm HE) bursting
	# on it do nothing; the round itself still has to get through the plate.
	# era: mm of steel its reactive armour bricks are worth, front and sides, against shaped charges.
	# section: men riding in the back who get out at the fight. gun_x: how far beside the gun its
	# gunner sits (an open gun, he goes round with it). missile: anti-tank missiles and artillery:
	# indirect fire, see GroundFire. sky: on NATO's side it also fires at aircraft.
	# sam: its launcher fires missiles at aircraft (AirDefense): kind (Manpads.TYPES), how many, s to load again. burns: what its load does when it goes up, [radius, damage].
	# A buttoned-up BRDM / BTR crew sees the ground only through periscopes (short gun_view),
	# but the KPVT reaches far once they have a target, and they see a helicopter fine.
	# M1151 HMMWV: 4.93 x 2.31 x 1.99 m, armour kit stops 7.62 mm ball, .50 goes through.
	"gun_truck": {"name": "HUMVEE", "seats": 5, "health": 400.0, "blast": 0.6,
		"armour": {"front": 9.0, "side": 9.0, "rear": 7.0, "top": 5.0},
		"max_speed": 15.0, "accel": 3.0, "length": 4.93, "width": 2.31, "height": 1.99,
		"gun_height": 1.3, "gun_z": 0.25, "enclosed": false, "gun_round": "127x99",
		"gun_view": 280.0, "gun_falloff": 420.0, "aa_fire": "dshk"},
	# Oshkosh M-ATV: MRAP V-hull, 6.05 x 2.49 x 2.59 m; shrugs off rifles and most 12.7 mm.
	"matv": {"name": "M-ATV", "seats": 5, "health": 700.0, "blast": 0.35,
		"armour": {"front": 20.0, "side": 17.0, "rear": 14.0, "top": 8.0},
		"max_speed": 14.0, "accel": 2.5, "length": 6.05, "width": 2.49, "height": 2.59,
		"gun_height": 1.9, "gun_z": 0.3, "enclosed": false, "gun_round": "127x99",
		"gun_view": 300.0, "gun_falloff": 440.0, "aa_fire": "dshk"},
	# a Hilux with a DShK in the bed: sheet steel, 4.69 x 1.69 x 1.65 m
	"technical": {"name": "TECHNICAL", "seats": 4, "health": 160.0, "blast": 1.0,
		"armour": {"front": 1.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 17.0, "accel": 3.5, "length": 4.69, "width": 1.69, "height": 1.65,
		# an old gun on a bouncing pickup bed: shorter reach and wilder than the trucks' turrets
		"gun_height": 0.76, "gun_z": 1.42, "enclosed": false, "gun_round": "127x108",
		"gun_view": 150.0, "gun_falloff": 200.0, "aa_fire": "dshk"},
	# BRDM-2: nose 14 mm (sloped), sides / top 7 mm, turret 10 / 7 mm. 5.75 x 2.37 x 2.31 m
	"brdm2": {"name": "BRDM-2", "seats": 4, "health": 450.0, "blast": 0.5,
		"armour": {"front": 12.0, "side": 7.0, "rear": 7.0, "top": 7.0},
		"max_speed": 16.0, "accel": 3.0, "length": 5.75, "width": 2.37, "height": 2.31,
		"gun_height": 0.75, "gun_z": 0.15, "enclosed": true, "gun_round": "145x114",
		"gun_view": 200.0, "gun_falloff": 550.0, "aa_fire": "kpvt"},
	# BTR-70: front 9 mm, sides / top 7 mm, 3 crew + 7 troops, 7.535 x 2.80 x 2.32 m
	"btr70": {"name": "BTR-70", "seats": 10, "health": 650.0, "blast": 0.45,
		"armour": {"front": 10.0, "side": 7.0, "rear": 7.0, "top": 7.0},
		"max_speed": 14.0, "accel": 2.2, "length": 7.535, "width": 2.8, "height": 2.32,
		"gun_height": 0.75, "gun_z": -0.95, "enclosed": true, "gun_round": "145x114",
		"gun_view": 200.0, "gun_falloff": 550.0, "aa_fire": "kpvt",
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg"]},
	# M1A1 Abrams: 7.92 x 3.66 x 2.44 m (hull and turret roof), 57 t. The player's tank (TankBrain).
	# Turret front ~600 mm against long rods, flank and rear only stop autocannon fire.
	"m1a1": {"name": "M1A1 ABRAMS", "seats": 4, "health": 1800.0, "blast": 0.06,
		"armour": {"front": 600.0, "side": 60.0, "rear": 35.0, "top": 30.0},
		"max_speed": 18.5, "accel": 2.6, "length": 7.92, "width": 3.66, "height": 2.44,
		"gun_height": 1.2, "gun_z": -0.2, "enclosed": true, "gun_round": "762x51",
		"gun_view": 0.0, "gun_falloff": 800.0, "aa_fire": "dshk", "splinter_proof": true},
	# ZU-23-2 twin 23 mm anti-aircraft gun dug in on its firing base (wheels off the ground): no
	# armour at all, the gunner sits out in the open. 4.57 x 1.83 m, barrels 1.22 m up at rest.
	# Seat 0 is the loader (the "driver" seat), seat 1 the gunner. It never moves.
	"zu23": {"name": "ZU-23-2", "seats": 2, "health": 220.0, "blast": 1.0,
		"armour": {"front": 1.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 0.0, "accel": 0.0, "length": 4.57, "width": 1.83, "height": 1.3,
		"gun_height": 0.62, "gun_z": 0.35, "enclosed": false, "gun_round": "23x152",
		"gun_view": 350.0, "gun_falloff": 650.0, "aa_fire": "zu23", "static": true},
	# ZSU-23-4 "Shilka": four 23 mm barrels and a radar on a light tracked hull, 6.26 x 3.13 x 2.58 m
	# (3.8 m with the dish up). Thin steel, 9 mm on the turret and up to 15 mm in front: rifles and
	# 7.62 door guns bounce off, a .50 goes through. Guards its position and never drives off.
	"zsu234": {"name": "SHILKA", "seats": 4, "health": 480.0, "blast": 0.5,
		"armour": {"front": 12.0, "side": 9.0, "rear": 8.0, "top": 8.0},
		"max_speed": 12.0, "accel": 2.2, "length": 6.26, "width": 3.13, "height": 2.58,
		"gun_height": 0.9, "gun_z": -0.14, "enclosed": true, "gun_round": "23x152",
		"gun_view": 200.0, "gun_falloff": 650.0, "aa_fire": "shilka", "stays": true},
	# M998-type Humvee of 1991, hard-top troop carrier without a gun: thin aluminium and steel
	# doors, stops nothing much. 4.72 x 2.16 (2.88 over the mirrors) x 1.86 m
	"humvee": {"name": "HUMVEE", "seats": 4, "health": 260.0, "blast": 0.9,
		"armour": {"front": 3.0, "side": 2.5, "rear": 2.0, "top": 2.0},
		"max_speed": 17.0, "accel": 3.2, "length": 4.72, "width": 2.16, "height": 1.86,
		"gun_height": 0.6, "gun_z": 0.3, "enclosed": true, "armed": false, "gun_round": "127x99",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk"},
	# T-72M1: 125 mm 2A46, crew of 3. Turret front ~400 mm against shot, glacis much the same;
	# hull sides 80 mm, rear 40 mm, roof and engine deck ~30 mm. Hull 6.86 (9.53 with the gun) x 3.59 x 2.19 m.
	# The commander's NSVT 12.7 mm is what it has against aircraft.
	"t72": {"name": "T-72", "seats": 3, "health": 1600.0, "blast": 0.1,
		"armour": {"front": 400.0, "side": 80.0, "rear": 40.0, "top": 30.0},
		"max_speed": 11.0, "accel": 1.6, "length": 6.86, "width": 3.59, "height": 2.19,
		"gun_height": 0.4, "gun_z": -0.1, "enclosed": true, "gun_round": "125mm",
		"gun_view": 450.0, "gun_falloff": 900.0, "aa_fire": "dshk", "splinter_proof": true,
		"cannon": {"rest": Vector2(7.0, 9.0), "blast": 6.0, "damage": 140.0}},
	# 9P117 Scud launcher (MAZ-543 8x8) with its missile: no gun, no armour, a crew of 4 in the
	# cabs. 13.36 x 3.02 x 3.33 m
	"scud": {"name": "SCUD LAUNCHER", "seats": 4, "health": 380.0, "blast": 1.0,
		"armour": {"front": 3.0, "side": 2.0, "rear": 2.0, "top": 2.0},
		"max_speed": 12.0, "accel": 1.2, "length": 13.36, "width": 3.02, "height": 3.33,
		"gun_height": 1.2, "gun_z": -4.5, "enclosed": true, "armed": false, "gun_round": "127x108",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk"},
	# T-80BV: the Soviet Guards armies' tank in Germany. Gas turbine (70 km/h on a road), 125 mm
	# 2A46, turret front ~500 mm against shot, Kontakt-1 bricks against shaped charges. The NSVT
	# 12.7 mm on the cupola is what it has against aircraft. Hull 6.98 (9.65 with the gun) x 3.58 x 2.20 m.
	"t80bv": {"name": "T-80BV", "seats": 3, "health": 1700.0, "blast": 0.08,
		"armour": {"front": 500.0, "side": 80.0, "rear": 45.0, "top": 30.0}, "era": 350.0,
		"max_speed": 14.0, "accel": 2.4, "length": 6.98, "width": 3.58, "height": 2.2,
		"gun_height": 0.4, "gun_z": 0.1, "enclosed": true, "gun_round": "125mm",
		"gun_view": 500.0, "gun_falloff": 1000.0, "aa_fire": "dshk", "splinter_proof": true,
		"cannon": {"rest": Vector2(7.0, 9.0), "blast": 6.0, "damage": 140.0}},
	# BMP-2: 30 mm 2A42 that reaches 74 degrees up (it was meant for helicopters too), a 9P135M
	# launcher with four Konkurs missiles, seven riflemen in the back. The front stops 23 mm, the
	# sides 7.62. 6.73 x 3.15 x 2.45 m.
	"bmp2": {"name": "BMP-2", "seats": 10, "health": 700.0, "blast": 0.4,
		"armour": {"front": 30.0, "side": 17.0, "rear": 16.0, "top": 7.0},
		"max_speed": 13.0, "accel": 2.4, "length": 6.73, "width": 3.15, "height": 2.06,
		"gun_height": 0.75, "gun_z": -0.1, "enclosed": true, "gun_round": "30x165",
		"gun_view": 350.0, "gun_falloff": 700.0, "aa_fire": "2a42",
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper", "rifleman"],
		"missile": {"count": 4, "reach": Vector2(150.0, 4000.0), "speed": 206.0, "rest": Vector2(15.0, 22.0)}},
	# BM-21 Grad: forty 122 mm rockets in twenty seconds, 20 km, then ten minutes to load again
	# (shortened here). 7.35 x 2.40 x 3.09 m, a crew of three in the cab.
	"bm21": {"name": "BM-21 GRAD", "seats": 3, "health": 320.0, "blast": 1.0,
		"armour": {"front": 2.0, "side": 1.5, "rear": 1.5, "top": 1.5},
		"max_speed": 14.0, "accel": 1.8, "length": 7.35, "width": 2.4, "height": 2.68,
		"gun_height": 0.9, "gun_z": -1.0, "enclosed": true, "armed": false, "gun_round": "127x108",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk", "stays": true, "burns": [13.0, 260.0],
		"artillery": {"rounds": 40, "gap": 0.5, "rest": 240.0, "reach": Vector2(1500.0, 20000.0), "speeds": [240.0, 330.0, 445.0],
			"spread": 0.009, "blast": 8.0, "damage": 160.0, "rocket": true}},
	# D-30 122 mm howitzer on its three trails: turns all the way round, 15.3 km, 6-8 rounds a
	# minute, and fires straight at what comes close. The crew works in the open.
	"d30": {"name": "D-30 HOWITZER", "seats": 2, "health": 260.0, "blast": 0.9,
		"armour": {"front": 4.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 0.0, "accel": 0.0, "length": 5.4, "width": 2.2, "height": 1.6,
		"gun_height": 0.0, "gun_z": 0.55, "gun_x": -0.75, "enclosed": false, "gun_round": "122mm",
		"gun_view": 400.0, "gun_falloff": 600.0, "aa_fire": "", "static": true, "stays": true,
		"cannon": {"rest": Vector2(8.0, 11.0), "blast": 9.0, "damage": 190.0},
		"artillery": {"rounds": 6, "gap": 8.0, "rest": 45.0, "reach": Vector2(500.0, 15300.0), "speeds": [120.0, 190.0, 280.0, 390.0],
			"spread": 0.005, "blast": 9.0, "damage": 190.0}},
	# Ural-375D 4.5 t truck with a rifle section under the canvas. 7.35 x 2.67 x 2.93 m
	"ural": {"name": "URAL TRUCK", "seats": 8, "health": 260.0, "blast": 1.0,
		"armour": {"front": 2.0, "side": 1.5, "rear": 1.5, "top": 1.0},
		"max_speed": 15.0, "accel": 2.0, "length": 7.35, "width": 2.6, "height": 2.7,
		"gun_height": 0.9, "gun_z": 1.5, "enclosed": true, "armed": false, "gun_round": "127x108",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk",
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "medic"]},
	# the same truck with a 5000 litre fuel tank
	"uralfuel": {"name": "FUEL TRUCK", "seats": 2, "health": 220.0, "blast": 1.0,
		"armour": {"front": 2.0, "side": 1.5, "rear": 1.5, "top": 1.5},
		"max_speed": 14.0, "accel": 1.8, "length": 7.4, "width": 2.6, "height": 2.75,
		"gun_height": 0.9, "gun_z": 1.5, "enclosed": true, "armed": false, "gun_round": "127x108",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk", "stays": true, "burns": [15.0, 320.0]},
	# M2 Bradley, 1988: 25 mm M242 that lifts 60 degrees, two TOW 2 ready in the launcher and five more
	# inside, a section in the back. Its spaced armour stops 14.5 mm all round. 6.45 x 3.20 x 2.97 m.
	"m2": {"name": "M2 BRADLEY", "seats": 9, "health": 750.0, "blast": 0.35,
		"armour": {"front": 50.0, "side": 40.0, "rear": 25.0, "top": 14.0},
		"max_speed": 14.0, "accel": 2.5, "length": 6.45, "width": 3.2, "height": 2.65,
		"gun_height": 0.85, "gun_z": 0.7, "enclosed": true, "gun_round": "25x137",
		"gun_view": 450.0, "gun_falloff": 800.0, "aa_fire": "m242", "sky": true,
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "medic", "rifleman"],
		"missile": {"round": "tow2", "count": 7, "reach": Vector2(65.0, 3750.0), "speed": 190.0, "rest": Vector2(13.0, 20.0)}},
	# M113A2: aluminium hull that stops 7.62 and splinters, an open .50 on the commander's cupola,
	# eleven men behind the ramp. 4.86 x 2.69 x 2.52 m with the gun.
	"m113": {"name": "M113", "seats": 10, "health": 520.0, "blast": 0.5,
		"armour": {"front": 15.0, "side": 13.0, "rear": 12.0, "top": 10.0},
		"max_speed": 13.5, "accel": 2.3, "length": 4.86, "width": 2.69, "height": 1.95,
		"gun_height": 0.98, "gun_z": 0.05, "enclosed": false, "gun_round": "127x99",
		"gun_view": 300.0, "gun_falloff": 440.0, "aa_fire": "m2hb", "sky": true,
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper", "medic", "rifleman"]},
	# M35A2 2 1/2-ton truck with a rifle section under the canvas. 7.0 x 2.44 x 2.77 m
	"m35": {"name": "M35 TRUCK", "seats": 8, "health": 260.0, "blast": 1.0,
		"armour": {"front": 2.0, "side": 1.5, "rear": 1.5, "top": 1.0},
		"max_speed": 15.0, "accel": 2.0, "length": 7.3, "width": 2.45, "height": 2.7,
		"gun_height": 0.9, "gun_z": 1.5, "enclosed": true, "armed": false, "gun_round": "127x99",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk",
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "medic"]},
	# M49A2C: the same truck with a 4500 litre fuel tank
	"m49": {"name": "FUEL TRUCK", "seats": 2, "health": 220.0, "blast": 1.0,
		"armour": {"front": 2.0, "side": 1.5, "rear": 1.5, "top": 1.5},
		"max_speed": 14.0, "accel": 1.8, "length": 7.3, "width": 2.45, "height": 2.5,
		"gun_height": 0.9, "gun_z": 1.5, "enclosed": true, "armed": false, "gun_round": "127x99",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "dshk", "stays": true, "burns": [15.0, 300.0]},
	# M102 105 mm light howitzer: 1.5 t, so a Huey or Black Hawk lifts it. Turns all the way round on
	# its platform, 11.5 km, ten rounds a minute at first. pivot: how far ahead of the middle it turns.
	"m102": {"name": "M102 HOWITZER", "seats": 2, "health": 220.0, "blast": 0.95,
		"armour": {"front": 1.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 0.0, "accel": 0.0, "length": 5.2, "width": 2.0, "height": 1.45,
		"gun_height": 0.0, "gun_z": 1.55, "gun_x": -0.82, "pivot": 0.46, "enclosed": false, "gun_round": "105mm",
		"gun_view": 400.0, "gun_falloff": 600.0, "aa_fire": "", "static": true, "stays": true,
		"cannon": {"rest": Vector2(6.0, 9.0), "blast": 7.5, "damage": 150.0},
		"artillery": {"rounds": 6, "gap": 6.0, "rest": 40.0, "reach": Vector2(500.0, 11500.0), "speeds": [110.0, 170.0, 250.0, 345.0],
			"spread": 0.005, "blast": 7.5, "damage": 150.0}},
	# M198 155 mm howitzer: 7.2 t (a Chinook or CH-53 load), 18 km, four rounds a minute. The gun only
	# turns 22 degrees each way on its split trails (traverse); further round the crew swings it.
	"m198": {"name": "M198 HOWITZER", "seats": 2, "health": 300.0, "blast": 0.9,
		"armour": {"front": 2.0, "side": 2.0, "rear": 2.0, "top": 2.0},
		"max_speed": 0.0, "accel": 0.0, "length": 9.0, "width": 2.8, "height": 1.9,
		"gun_height": 0.0, "gun_z": 1.8, "gun_x": -0.42, "pivot": 0.3, "traverse": 0.39, "enclosed": false, "armed": false, "gun_round": "155mm",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "", "static": true, "stays": true,
		"artillery": {"rounds": 4, "gap": 14.0, "rest": 50.0, "reach": Vector2(1500.0, 18000.0), "speeds": [170.0, 250.0, 340.0, 430.0],
			"spread": 0.004, "blast": 12.0, "damage": 260.0}},
	# M167 towed Vulcan: six 20 mm barrels, 3000 rounds a minute, a ranging radar that works out the
	# lead, but the gunner has to find the aircraft by eye. Good to about 1200 m.
	"m167": {"name": "M167 VULCAN", "seats": 2, "health": 230.0, "blast": 1.0,
		"armour": {"front": 1.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 0.0, "accel": 0.0, "length": 3.6, "width": 2.0, "height": 1.75,
		"gun_height": 0.55, "gun_z": 0.42, "sits": true, "enclosed": false, "gun_round": "20x102",
		"gun_view": 350.0, "gun_falloff": 600.0, "aa_fire": "vulcan", "sky": true, "static": true},
	# TOW 2 on its tripod with a crew of two: 3750 m, a missile a minute and a half (shortened here).
	# It has no gun to fall back on (missile_only).
	"tow": {"name": "TOW LAUNCHER", "seats": 2, "health": 90.0, "blast": 1.0,
		"armour": {"front": 0.5, "side": 0.5, "rear": 0.5, "top": 0.5},
		"max_speed": 0.0, "accel": 0.0, "length": 2.2, "width": 1.6, "height": 1.2,
		"gun_height": 0.0, "gun_z": 0.72, "gun_x": -0.34, "enclosed": false, "gun_round": "762x51",
		"gun_view": 1800.0, "gun_falloff": 1500.0, "aa_fire": "", "static": true, "missile_only": true,
		"missile": {"round": "tow2", "count": 6, "reach": Vector2(65.0, 3750.0), "speed": 190.0, "rest": Vector2(14.0, 20.0)}},
	# Leopard 2A4 of the Bundeswehr, 1988: 120 mm smoothbore, thick turret front, quick for its weight.
	# Hull 7.72 (9.67 with the gun) x 3.70 x 2.48 m, a crew of four.
	"leo2": {"name": "LEOPARD 2", "seats": 4, "health": 1800.0, "blast": 0.07,
		"armour": {"front": 560.0, "side": 65.0, "rear": 40.0, "top": 30.0},
		"max_speed": 15.0, "accel": 2.6, "length": 7.72, "width": 3.7, "height": 2.48,
		"gun_height": 0.55, "gun_z": 0.1, "enclosed": true, "gun_round": "120mm",
		"gun_view": 550.0, "gun_falloff": 1100.0, "aa_fire": "mg3", "splinter_proof": true,
		"cannon": {"rest": Vector2(6.5, 8.5), "blast": 5.5, "damage": 135.0}},
	# Marder 1A3: 20 mm gun in a small turret that looks well up, a Milan launcher beside it, a section
	# behind the ramp. Its extra plates stop 30 mm in front. 6.88 x 3.38 x 3.0 m.
	"marder": {"name": "MARDER", "seats": 9, "health": 800.0, "blast": 0.33,
		"armour": {"front": 60.0, "side": 30.0, "rear": 22.0, "top": 12.0},
		"max_speed": 14.0, "accel": 2.3, "length": 6.88, "width": 3.38, "height": 2.55,
		"gun_height": 0.95, "gun_z": 0.0, "enclosed": true, "gun_round": "20x139",
		"gun_view": 420.0, "gun_falloff": 750.0, "aa_fire": "rh202", "sky": true,
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "medic", "rifleman"],
		"missile": {"count": 5, "reach": Vector2(150.0, 2000.0), "speed": 190.0, "rest": Vector2(14.0, 21.0)}},
	# Gepard: two 35 mm guns beside a turret with a search radar behind and a tracking radar in front, on
	# the Leopard 1's hull. NATO's answer to the Shilka. 6.85 (7.68 with the guns) x 3.27 x 3.0 m.
	"gepard": {"name": "GEPARD", "seats": 3, "health": 650.0, "blast": 0.4,
		"armour": {"front": 60.0, "side": 30.0, "rear": 20.0, "top": 12.0},
		"max_speed": 14.0, "accel": 2.2, "length": 6.85, "width": 3.27, "height": 2.9,
		"gun_height": 1.1, "gun_z": 0.1, "enclosed": true, "gun_round": "35x228",
		"gun_view": 220.0, "gun_falloff": 750.0, "aa_fire": "gepard", "sky": true, "stays": true},
	# SA-8 (9K33 Osa): six missiles in boxes, search and tracking radar on one turret, on a swimming
	# six-wheeled lorry of thin steel. No gun at all. 9.14 x 2.78 x 4.2 m.
	"sa8": {"name": "SA-8", "seats": 4, "health": 380.0, "blast": 0.8,
		"armour": {"front": 5.0, "side": 4.0, "rear": 4.0, "top": 4.0},
		"max_speed": 14.0, "accel": 2.0, "length": 9.14, "width": 2.78, "height": 2.9,
		"gun_height": 1.5, "gun_z": 0.7, "enclosed": true, "gun_round": "127x108", "missile_only": true,
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "osa", "stays": true, "burns": [9.0, 200.0],
		"sam": {"kind": "osa", "count": 6, "reload": 60.0}},
	# T-64B, the tank of most Soviet regiments in Germany in 1988: the T-80's gun in a smaller hull, here
	# without bricks on it, so a rocket in its side goes through. Hull 6.54 (9.23 with the gun) x 3.42 x 2.17 m.
	"t64b": {"name": "T-64B", "seats": 3, "health": 1500.0, "blast": 0.1,
		"armour": {"front": 460.0, "side": 75.0, "rear": 40.0, "top": 28.0},
		"max_speed": 12.5, "accel": 2.0, "length": 6.54, "width": 3.42, "height": 2.17,
		"gun_height": 0.4, "gun_z": 0.0, "enclosed": true, "gun_round": "125mm",
		"gun_view": 480.0, "gun_falloff": 950.0, "aa_fire": "dshk", "splinter_proof": true,
		"cannon": {"rest": Vector2(7.5, 9.5), "blast": 6.0, "damage": 140.0}},
	# Leopard 1A2 of the Bundeswehr, 1979: 105 mm L7, thin armour, trusts its speed (65 km/h).
	# Hull 7.09 (9.54 with the gun) x 3.37 x 2.61 m, a crew of four.
	"leo1": {"name": "LEOPARD 1", "seats": 4, "health": 1150.0, "blast": 0.13,
		"armour": {"front": 140.0, "side": 38.0, "rear": 25.0, "top": 20.0},
		"max_speed": 14.5, "accel": 2.5, "length": 7.09, "width": 3.37, "height": 2.4,
		"gun_height": 0.5, "gun_z": 0.1, "enclosed": true, "gun_round": "105x617",
		"gun_view": 520.0, "gun_falloff": 1000.0, "aa_fire": "mg3", "splinter_proof": true,
		"cannon": {"rest": Vector2(6.0, 8.0), "blast": 5.0, "damage": 120.0}},
	# T-62 obr. 1972: the first tank with a smoothbore, 115 mm, a round cast turret and the loader's DShKM.
	# Older and slower (50 km/h) than the T-64. Hull 6.63 (9.34 with the gun) x 3.30 x 2.40 m.
	"t62": {"name": "T-62", "seats": 4, "health": 1250.0, "blast": 0.13,
		"armour": {"front": 230.0, "side": 78.0, "rear": 42.0, "top": 25.0},
		"max_speed": 12.0, "accel": 1.7, "length": 6.63, "width": 3.3, "height": 2.25,
		"gun_height": 0.4, "gun_z": 0.0, "enclosed": true, "gun_round": "115mm",
		"gun_view": 450.0, "gun_falloff": 900.0, "aa_fire": "dshk", "splinter_proof": true,
		"cannon": {"rest": Vector2(8.5, 11.0), "blast": 5.5, "damage": 128.0}},
	# BMP-1P: the BMP-2's hull under a small one-man turret with a short 73 mm gun that is no use against
	# aircraft (only the machine gun beside it), a Fagot launcher on the roof. 6.74 x 3.15 x 1.92 m.
	"bmp1": {"name": "BMP-1", "seats": 10, "health": 650.0, "blast": 0.45,
		"armour": {"front": 28.0, "side": 16.0, "rear": 16.0, "top": 7.0},
		"max_speed": 13.0, "accel": 2.3, "length": 6.73, "width": 3.15, "height": 2.04,
		"gun_height": 0.7, "gun_z": -0.1, "enclosed": true, "gun_round": "73mm",
		"gun_view": 320.0, "gun_falloff": 550.0, "aa_fire": "pkt",
		"cannon": {"rest": Vector2(7.5, 10.0), "blast": 4.0, "damage": 95.0},
		"section": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper", "rifleman"],
		"missile": {"count": 4, "reach": Vector2(100.0, 2000.0), "speed": 186.0, "rest": Vector2(16.0, 23.0)}},
	# M109A2: the M198's shell from a turret on tracks, behind aluminium that stops splinters and rifle
	# fire. It drives to its place, turns all the way round and can fire straight. 6.2 (9.1 with the gun) x 3.15 x 2.9 m.
	"m109": {"name": "M109 HOWITZER", "seats": 6, "health": 560.0, "blast": 0.6,
		"armour": {"front": 20.0, "side": 15.0, "rear": 15.0, "top": 12.0},
		"max_speed": 12.0, "accel": 1.8, "length": 6.2, "width": 3.15, "height": 2.9,
		"gun_height": 0.5, "gun_z": 0.6, "enclosed": true, "gun_round": "155mm",
		"gun_view": 350.0, "gun_falloff": 600.0, "aa_fire": "m2hb", "stays": true,
		"cannon": {"rest": Vector2(12.0, 16.0), "blast": 12.0, "damage": 240.0},
		"artillery": {"rounds": 4, "gap": 12.0, "rest": 45.0, "reach": Vector2(800.0, 18000.0), "speeds": [140.0, 220.0, 320.0, 430.0],
			"spread": 0.004, "blast": 12.0, "damage": 260.0}},
	# 2S3 Akatsiya: 152 mm, the Soviet answer to the M109, behind every division's tanks. 6.97 (8.4) x 3.25 x 3.05 m.
	"akatsiya": {"name": "2S3 HOWITZER", "seats": 4, "health": 560.0, "blast": 0.7,
		"armour": {"front": 30.0, "side": 15.0, "rear": 15.0, "top": 12.0},
		"max_speed": 12.0, "accel": 1.8, "length": 6.97, "width": 3.25, "height": 2.8,
		"gun_height": 0.5, "gun_z": 1.1, "enclosed": true, "gun_round": "152mm",
		"gun_view": 350.0, "gun_falloff": 600.0, "aa_fire": "pkt", "stays": true,
		"cannon": {"rest": Vector2(13.0, 17.0), "blast": 11.0, "damage": 230.0},
		"artillery": {"rounds": 4, "gap": 14.0, "rest": 55.0, "reach": Vector2(800.0, 17000.0), "speeds": [140.0, 220.0, 320.0, 425.0],
			"spread": 0.005, "blast": 11.0, "damage": 240.0}},
	# Stores for a helicopter to bring: a ton of ammunition on a pallet, a 500 gallon fuel drum
	"stores": {"name": "AMMUNITION", "seats": 1, "health": 90.0, "blast": 1.0,
		"armour": {"front": 1.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 0.0, "accel": 0.0, "length": 1.25, "width": 1.1, "height": 0.9,
		"gun_height": 0.0, "gun_z": 0.0, "enclosed": true, "armed": false, "gun_round": "762x51",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "", "static": true, "stays": true, "burns": [9.0, 220.0]},
	"bladder": {"name": "FUEL DRUM", "seats": 1, "health": 60.0, "blast": 1.0,
		"armour": {"front": 1.0, "side": 1.0, "rear": 1.0, "top": 1.0},
		"max_speed": 0.0, "accel": 0.0, "length": 1.4, "width": 1.6, "height": 1.3,
		"gun_height": 0.0, "gun_z": 0.0, "enclosed": true, "armed": false, "gun_round": "762x51",
		"gun_view": 0.0, "gun_falloff": 1.0, "aa_fire": "", "static": true, "stays": true, "burns": [11.0, 240.0]},
}
## Rounds that don't get through still do this fraction (tyres, glass, optics, spall).
const GLANCE := 0.03
const TURN_RADIUS := 7.0         # metres at low speed
const STOP_DISTANCE := 3.0
const ROUTE_REACH := 7.0         # a route point this close counts as passed

var id := 0
var team := SoldierBrain.FRIENDLY
var kind := "gun_truck"
var pos := Vector3.ZERO
var heading := 0.0               # yaw in radians, 0 looks down -Z
var speed := 0.0                 # m/s, forward positive
var health := 400.0
var destroyed := false
var seats: Array = []            # SoldierBrain or null per seat
var home := Vector3.ZERO
var home_heading := 0.0
var speed_cap := INF             # set by whoever leads a convoy, to keep this one behind
var last_hit_face := ""          # the face the last round struck (take_round)
var last_hit_through := false    # whether it got through
var last_blast_at := Vector3.INF # where the last explosion went off (MotorPool.blast)
var drill := false               # it drives without its crew being soldiers of the battle (VehicleDrill)
var lay := Vector2.INF           # where GroundFire points the gun: yaw (world), elevation (rad)
var last_shot := -INF            # Time.get_ticks_msec() of its last round from a big gun (the view)
var posted := false             # put on a position with its own crew (MotorPool.post)
var dug_in := false              # a gun in its pit (Defense mode): bursts beside it do less
var marching := false            # a column on a road moves it (SovietColumn): it does not drive itself
var slung := false               # hanging under a helicopter, or being hooked up (SlingOps moves it)
var player := false              # the player is in it: the squad leaves it alone (TankBrain, VehicleRide)
## The player rides in it (VehicleRide): `by_hand` he drives it himself with `hand` (steer right, throttle; -1..1).
var by_hand := false
var hand := Vector2.ZERO
var held_up := ""                # why it won't go on: "water", "slope" or ""
var close_by: Array[AABB] = []   # houses and tree trunks round it, which the battle's own obstacles don't have
var lay_rate := 0.0              # rad/s its turret follows `lay` at (0: as fast as GroundFire's crews lay a gun)
## Men sitting on the outside: seat -> [where he sits, in the vehicle's frame, the way he faces (yaw)].
var perch := {}
var stance := Basis.IDENTITY     # how it lies on the slope, as last drawn (VehicleView)

var _goal := Vector3.ZERO
var _has_goal := false
var _route: Array[Vector3] = []  # points still to drive through before _goal (RoadRouter)
var _waypoint := Vector3.ZERO
var _has_waypoint := false
var _replan := 0.0
var _stuck_time := 0.0
var _stuck_dist := INF
var _still_from := Vector3.ZERO
var _still_time := 0.0
var _reverse := 0.0


func _init(p_id: int, p_team: int, p_kind: String, at: Vector3, p_heading: float) -> void:
	id = p_id
	team = p_team
	kind = p_kind
	pos = at
	home = at
	heading = p_heading
	home_heading = p_heading
	health = float(stat("health"))
	seats.resize(int(stat("seats")))


func stat(key: String) -> Variant:
	return KINDS[kind][key]


func forward() -> Vector3:
	return Vector3(-sin(heading), 0, -cos(heading))


func right() -> Vector3:
	return Vector3(cos(heading), 0, -sin(heading))


func occupant(seat: int) -> SoldierBrain:
	return seats[seat]


func occupants() -> Array:
	return seats.filter(func(s): return s != null)


func driver() -> SoldierBrain:
	return seats[DRIVER]


## The man on the gun (null in a vehicle without one).
func gunner() -> SoldierBrain:
	return seats[GUNNER] if armed() else null


func armed() -> bool:
	return bool(KINDS[kind].get("armed", true))


## The tank gun's figures (see KINDS), or {} for a machine gun or none.
func cannon() -> Dictionary:
	return KINDS[kind].get("cannon", {})


func free_seats() -> int:
	return seats.count(null)


## Where a soldier stands to get into `seat`: beside the doors, or at the back for the gunner.
func door_point(seat: int) -> Vector3:
	var half_w := float(stat("width")) * 0.5 + 0.8
	var p: Vector3
	match seat:
		DRIVER:
			p = pos + right() * half_w + forward() * 0.4
		GUNNER:
			p = pos - forward() * (float(stat("length")) * 0.5 + 0.8)
		_ when KINDS[kind].has("section") and kind != "btr70":       # out of the back doors, or over the tailboard
			p = pos - forward() * (float(stat("length")) * 0.5 + 0.8 + 0.7 * floorf((seat - 1) * 0.5)) + right() * (0.6 if seat % 2 == 0 else -0.6)
		_:
			var side := -1.0 if seat % 2 == 0 else 1.0
			p = pos + right() * side * half_w - forward() * 0.6
	return p


## Where the occupant of `seat` is: the gunner up on the gun, the others inside.
func seat_point(seat: int) -> Vector3:
	if perch.has(seat):
		return pos + stance * (perch[seat][0] as Vector3)
	if KINDS[kind].has("gun_x"):       # beside an open gun, going round with it: the layer at the sight, the loader behind
		var yaw := lay.x if lay != Vector2.INF else (gunner().facing if gunner() else heading)
		var at := Vector3(float(stat("gun_x")), float(stat("gun_height")), float(stat("gun_z")))
		return pos + forward() * float(KINDS[kind].get("pivot", 0.0)) + Basis(Vector3.UP, yaw) * (at if seat == GUNNER else Vector3(-at.x * 1.2, at.y, at.z + 1.5))
	if seat == GUNNER:
		return pos + Vector3(0, float(stat("gun_height")), 0) - forward() * float(stat("gun_z"))
	return pos + Vector3(0, 0.6, 0)


func drive_to(p: Vector3) -> void:
	_route.clear()
	_goal = p
	_has_goal = true
	_replan = 0.0
	_stuck_time = 0.0
	_stuck_dist = INF
	_still_time = 0.0
	_still_from = pos


## Drive through `points` in order (gates, road bends) and stop at the last one.
func drive_route(points: Array) -> void:
	if points.is_empty():
		return
	drive_to(points[points.size() - 1])
	for k in points.size() - 1:
		_route.append(points[k])


func stop() -> void:
	_has_goal = false
	_route.clear()


func arrived() -> bool:
	return not _has_goal and absf(speed) < 0.5


func can_drive() -> bool:
	if drill:
		return not destroyed and not is_static()
	return not destroyed and not is_static() and driver() != null and driver().state == SoldierBrain.State.IN_VEHICLE


## A gun emplacement (ZU-23-2) that never moves.
func is_static() -> bool:
	return bool(KINDS[kind].get("static", false))


## Its gun is laid by radar (ZSU-23-4): EnemyAntiAir's "radar" rules, and a dish to turn.
func has_radar() -> bool:
	return bool(EnemyAntiAir.ROLE_FIRE.get(String(stat("aa_fire")), {}).get("radar", false))


## What a warning receiver shows for its radar.
func radar_tag() -> String:
	return String(EnemyAntiAir.ROLE_FIRE.get(String(stat("aa_fire")), {}).get("tag", "23"))


## The gunner sits inside a turret (BRDM-2, BTR-70) rather than standing in a hatch.
func enclosed() -> bool:
	return bool(stat("enclosed"))


func display_name() -> String:
	return String(stat("name"))


## Which face a round travelling along `dir` (world) strikes, and how squarely: [face, cos].
## The face is the one that shows the most area to the round (top, front, side or rear).
func strike_face(dir: Vector3) -> Array:
	var d := (Basis(Vector3.UP, heading).inverse() * dir).normalized()
	var L := float(stat("length"))
	var W := float(stat("width"))
	var H := float(stat("height"))
	var top := maxf(-d.y, 0.0) * L * W
	var side := absf(d.x) * L * H
	var end := absf(d.z) * W * H
	if top >= side and top >= end:
		return ["top", maxf(-d.y, 0.0)]
	if side >= end:
		return ["side", absf(d.x)]
	# travelling toward +z (the back) means it came in through the front
	return ["front" if d.z > 0.0 else "rear", absf(d.z)]


## A bullet of `round_id` arriving at `speed` m/s along `dir`; `amount` is its damage to an
## unarmoured target. Goes through the plate if it has the penetration for its line-of-sight
## thickness. Returns true if this hit destroyed the vehicle.
func take_round(round_id: String, speed: float, dir: Vector3, amount: float) -> bool:
	if destroyed:
		return false
	var fc := strike_face(dir)
	var plate := float((stat("armour") as Dictionary)[fc[0]]) / maxf(float(fc[1]), 0.3)
	var t := Ballistics.terminal(round_id)
	if t["kind"] == "heat" and (fc[0] == "front" or fc[0] == "side"):
		plate += float(KINDS[kind].get("era", 0.0))       # the bricks blow the jet apart
	var pen := Ballistics.pen_at(round_id, speed)
	last_hit_face = fc[0]
	last_hit_through = pen >= plate
	if last_hit_through:
		# heavier bullets wreck more inside: 12.7 mm ~2x, 14.5 mm ~2.6x a 7.62 mm round
		amount *= pow(float(t["cal"]) / 7.62, 1.5)
	else:
		amount *= GLANCE
	return _lose(amount)


## Blasts, and bullets of unknown kind (only an unarmoured vehicle takes those in full). Returns true if this hit
## destroyed the vehicle. `direct`: a rocket or grenade that burst on the vehicle itself.
func take_damage(amount: float, is_blast: bool, direct := false) -> bool:
	if destroyed:
		return false
	if is_blast and not direct:
		amount *= float(stat("blast"))
	elif not is_blast:
		amount *= GLANCE if float((stat("armour") as Dictionary)["side"]) > 2.0 else 1.0
	return _lose(amount)


func _lose(amount: float) -> bool:
	health -= amount
	if health <= 0.0:
		health = 0.0
		destroyed = true
		speed = 0.0
		_has_goal = false
		return true
	return false


## Standing still with nowhere to go (a step would change nothing).
func parked() -> bool:
	return speed == 0.0 and not _has_goal and not (by_hand and hand != Vector2.ZERO)


## Drive one step. `obstacles` are boxes to steer round; `ground` gives the height at x, z.
func update(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	if not close_by.is_empty():
		obstacles = obstacles.duplicate()
		obstacles.append_array(close_by)
	if by_hand and not destroyed:
		_drive_by_hand(dt, obstacles, ground)
		return
	if destroyed or not can_drive():
		speed = move_toward(speed, 0.0, 8.0 * dt)
		_move(dt, obstacles, ground)
		return
	var want_speed := 0.0
	var steer := 0.0
	if _has_goal:
		# the next route point, passed once close, or once beside it and heading on past it
		while not _route.is_empty():
			var next: Vector3 = _goal if _route.size() == 1 else _route[1]
			var d0 := _flat_dist(_route[0])
			var past := Vector2(pos.x - _route[0].x, pos.z - _route[0].z).dot(Vector2(next.x - _route[0].x, next.z - _route[0].z)) > 0.0
			if d0 < ROUTE_REACH or (d0 < 20.0 and past):
				_route.pop_front()
				_has_waypoint = false
				_replan = 0.0
				_stuck_dist = INF
			else:
				break
		var target := _goal if _route.is_empty() else _route[0]
		var to := Vector3(target.x - pos.x, 0, target.z - pos.z)
		var dist := to.length()
		if _route.is_empty() and dist < STOP_DISTANCE:
			_has_goal = false
		else:
			_replan -= dt
			if _replan <= 0.0:
				_replan = 0.6
				_plan_detour(obstacles, target)
			var aim := _waypoint if _has_waypoint else target
			var ta := Vector3(aim.x - pos.x, 0, aim.z - pos.z)
			if _has_waypoint and ta.length() < 3.0:
				_has_waypoint = false
				_replan = 0.0
			var want_heading := atan2(-ta.x, -ta.z)
			steer = clampf(wrapf(want_heading - heading, -PI, PI), -1.0, 1.0)
			# slow for sharp turns, for the bend at the next route point and for the stop
			want_speed = float(stat("max_speed")) * (1.0 - 0.7 * absf(steer))
			if _route.is_empty():
				want_speed = minf(want_speed, sqrt(2.0 * 2.5 * maxf(dist - STOP_DISTANCE * 0.5, 0.0)) + 1.0)
			else:
				var after: Vector3 = _goal if _route.size() == 1 else _route[1]
				var leg_in := Vector2(target.x - pos.x, target.z - pos.z).normalized()
				var leg_out := Vector2(after.x - target.x, after.z - target.z).normalized()
				var bend := absf(leg_in.angle_to(leg_out))
				var corner := lerpf(float(stat("max_speed")), 4.0, clampf(bend / (PI * 0.5), 0.0, 1.0))
				want_speed = minf(want_speed, sqrt(2.0 * 2.5 * maxf(dist - ROUTE_REACH, 0.0)) + corner)
			# stuck against something: back up for a moment. Stuck is not moving for 3 s, or
			# moving without getting closer for 12 s; a U-turn is neither.
			_stuck_time += dt
			_still_time += dt
			if dist < _stuck_dist - 1.0:
				_stuck_dist = dist
				_stuck_time = 0.0
			if _flat_dist(_still_from) > 2.0:
				_still_from = pos
				_still_time = 0.0
			if _stuck_time > 12.0 or _still_time > 3.0:
				_reverse = 1.5
				_stuck_time = 0.0
				_still_time = 0.0
				_stuck_dist = INF
	want_speed = minf(want_speed, speed_cap)
	if _reverse > 0.0:
		_reverse -= dt
		want_speed = -3.0
		steer = -steer
	speed = move_toward(speed, want_speed, float(stat("accel")) * 2.0 * dt if absf(want_speed) < absf(speed) else float(stat("accel")) * dt)
	var turn_rate := absf(speed) / TURN_RADIUS
	heading = wrapf(heading + steer * turn_rate * dt * signf(speed if speed != 0.0 else 1.0), -PI, PI)
	_move(dt, obstacles, ground)


const TRACKED := ["m2", "m113", "bmp2", "t80bv", "t72", "zsu234", "m1a1"]
const REVERSE := 4.5                 # m/s backwards
const PIVOT := 0.9                   # rad/s: tracks turn it on the spot
const SWING_FAST := 0.42             # rad/s flat out
const GRIP := 3.5                    # m/s^2 sideways that wheels hold in a bend
const STEEPEST := 0.65               # climbs no steeper than this (33 degrees)
const WADE := 1.0                    # m of water it still goes through

## The player's hands on the wheel: throttle and steering from `hand`.
func _drive_by_hand(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	var steer := clampf(hand.x, -1.0, 1.0)
	var push := clampf(hand.y, -1.0, 1.0)
	var top := float(stat("max_speed"))
	var f := forward()
	var way := signf(push if push != 0.0 else speed)
	var reach := float(stat("length")) * 0.5
	var here := float(ground.call(pos.x, pos.z))
	var ahead := pos + f * way * (reach + 0.8)
	var rise := (float(ground.call(ahead.x, ahead.z)) - here) / (reach + 0.8)
	var want := push * (top if push > 0.0 else REVERSE)
	want *= clampf(1.0 - maxf(rise, 0.0) * 1.5, 0.2, 1.0)         # it labours uphill
	var accel := float(stat("accel"))
	if absf(push) < 0.05:
		accel *= 1.2                                              # rolls out against the engine
	elif signf(want) != signf(speed) or absf(want) < absf(speed):
		accel *= 2.6                                              # brakes
	speed = move_toward(speed, want, accel * dt)
	held_up = ""
	if push != 0.0 and way != 0.0:
		var h := here + rise * (reach + 0.8)
		if h < Terrain.WATER_LEVEL - WADE and h < here:
			held_up = "water"
		elif rise > STEEPEST:
			held_up = "slope"
		if held_up != "":
			speed = 0.0
	if kind in TRACKED:
		var k := clampf(absf(speed) / top, 0.0, 1.0)
		heading -= steer * lerpf(PIVOT, SWING_FAST, sqrt(k)) * (-1.0 if speed < -0.5 else 1.0) * dt
	else:
		heading -= steer * speed / maxf(TURN_RADIUS, speed * speed / GRIP) * dt
	heading = wrapf(heading, -PI, PI)
	# it meets walls, houses and trees as two circles, front and back
	var r := float(stat("width")) * 0.5 + 0.1
	var p := pos + forward() * speed * dt
	var shove := Vector3.ZERO
	for end: float in [1.0, -1.0]:
		var c := p + forward() * (reach - r) * end
		var out := CombatMath.push_out(c, obstacles, r)
		shove += Vector3(out.x - c.x, 0.0, out.z - c.z)
	if shove.length() > 0.01:
		speed *= 0.5
	pos = p + shove
	pos.y = ground.call(pos.x, pos.z)


func _move(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	var p := pos + forward() * speed * dt
	var pushed := CombatMath.push_out(p, obstacles, float(stat("width")) * 0.5 + 0.3)
	if pushed.distance_to(p) > 0.01:
		speed *= 0.5                    # scraped along something
	pos = pushed
	pos.y = ground.call(pos.x, pos.z)


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - pos.x, p.z - pos.z).length()


func _plan_detour(obstacles: Array[AABB], target: Vector3) -> void:
	_has_waypoint = false
	var a := Vector3(pos.x, pos.y + 0.8, pos.z)
	var b := Vector3(target.x, target.y + 0.8, target.z)
	var pad := float(stat("width")) * 0.5 + 0.6
	var blocking: AABB
	var found := false
	var best_t := INF
	for box in obstacles:
		var g := box.grow(pad)
		if g.has_point(b):
			continue
		if CombatMath.segment_hits_box(a, b, g):
			var t := a.distance_to(g.get_center())
			if t < best_t:
				best_t = t
				blocking = g
				found = true
	if not found:
		return
	var best := INF
	var c := blocking.get_center()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner := Vector3(c.x + sx * (blocking.size.x * 0.5 + 2.0), pos.y, c.z + sz * (blocking.size.z * 0.5 + 2.0))
			if Vector2(corner.x - pos.x, corner.z - pos.z).length() < 2.5:
				continue
			var cost := pos.distance_to(corner) + corner.distance_to(target)
			if cost < best:
				best = cost
				_waypoint = corner
				_has_waypoint = true

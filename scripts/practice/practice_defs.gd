class_name PracticeDefs
extends RefCounted
## What the player can practise against in free flight (PracticeDirector), as plain data that ports to Unity. A new
## aircraft or vehicle joins by adding it to the "kinds" of a set; a new line in SETS is a new card on the panel.

## Three sizes: how many of each set come.
const SIZES := ["FEW", "SOME", "MANY"]

## id, the card's name and its line, how it works, its mark on the screen and with what:
##   hunters   - aircraft that come for you once you are in the air (or for the vehicle you are in)
##   bombers   - jets that bomb the range south-west of the base: [kind, how many by size, m further out]
##   ground    - vehicles and men in a field somewhere round the base. kinds: taken in this order, as many as `number`
##               says; men: soldiers' roles the same way; manpads: teams. far: out of reach of the base.
##   convoy    - vehicles driving down one of the roads
##   duel      - you get a vehicle of your own (RIDES) and they attack across the fields
const SETS := [
	{"id": "fighters", "name": "FIGHTERS", "text": "MiG-29s hunt you", "how": "hunters",
		"kinds": ["mig29"], "number": [1, 2, 4], "out": 9000.0},
	{"id": "gunships", "name": "ATTACK HELICOPTERS", "text": "Mi-24s hunt you, in the air or in a vehicle", "how": "hunters",
		"kinds": ["mi24v"], "number": [1, 2, 3], "out": 3200.0},
	{"id": "bombers", "name": "BOMBERS", "text": "Jets bomb the range by the base: stop them", "how": "bombers",
		"kinds": [["su25", [1, 2, 3], 0.0], ["su24", [0, 1, 2], 2500.0]], "out": 10000.0},
	{"id": "armour", "name": "TANKS AND ARMOUR", "text": "In the fields, with machine guns on the roof", "how": "ground", "mark": "ARMOUR",
		"kinds": ["t80bv", "bmp2", "t64b", "btr70", "bmp1", "t62", "t80bv", "brdm2"], "number": [2, 4, 7]},
	{"id": "convoy", "name": "TRUCK CONVOY", "text": "Moving targets on a road", "how": "convoy", "mark": "CONVOY",
		"kinds": ["btr70", "ural", "uralfuel", "ural", "bm21", "ural", "brdm2"], "number": [3, 5, 7]},
	{"id": "flak", "name": "AIR DEFENCE", "text": "Shilka, SA-8, ZU-23 and missile teams", "how": "ground", "mark": "AIR DEFENCE", "far": true,
		"kinds": ["zsu234", "zu23", "sa8", "zu23", "zsu234", "zu23"], "number": [2, 3, 6], "manpads": [0, 1, 2]},
	{"id": "infantry", "name": "INFANTRY", "text": "Riflemen, machine guns, RPGs", "how": "ground", "mark": "INFANTRY",
		"men": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper", "rifleman", "machine_gunner", "rifleman", "rpg", "rifleman",
			"rifleman", "rifleman", "machine_gunner", "rpg", "rifleman"], "number": [6, 10, 16]},
	{"id": "duel", "name": "VEHICLE BATTLE", "text": "You get a tank, they attack", "how": "duel", "mark": "ENEMY",
		"kinds": ["bmp1", "t64b", "bmp2", "btr70", "t62", "t80bv", "bmp2"], "number": [2, 4, 6]},
]

## The vehicles of his own he can have in the VEHICLE BATTLE.
const RIDES := ["leo2", "leo1", "m2", "marder", "gepard", "t80bv", "t64b", "t62", "bmp2"]

## Level open fields round the base, found by tools/practice/find_places.gd: none within 1100 m of a position the Soviets
## hold. FAR ones are so far out that what stands there does not reach the base.
const NEAR := [Vector2(-256, 2971), Vector2(990, -2291), Vector2(-2197, 340), Vector2(-2176, 2905), Vector2(-1595, -3598),
	Vector2(1305, 2862), Vector2(1906, 1249), Vector2(1789, -3121)]
const FAR := [Vector2(3666, 4074), Vector2(-5144, -1816), Vector2(3384, 5175), Vector2(-3801, -3232), Vector2(6261, 305), Vector2(4474, 3071)]
## [where you stand, where they come from]: open ground and clear sight between the two.
const DUELS := [[Vector2(1620, 2343), Vector2(1620, 1493)], [Vector2(-224, -3138), Vector2(-1074, -3138)],
	[Vector2(-1059, 3015), Vector2(-209, 3015)]]
const APART := 900.0                 # m between the places of two sets
## What the bombers go for: the hulks on the range (VehicleDrill.HULKS).
const RANGE := Vector2(-804, 591)
## Where a convoy drives: [road (DefensePlan), m before its end it starts and stops].
const ROADS := [["north", 4700.0, 250.0], ["south", 4500.0, 250.0]]


static func find(id: String) -> Dictionary:
	for s: Dictionary in SETS:
		if s["id"] == id:
			return s
	return {}


## Only the ids there are, each once, in the order of the cards.
static func known(ids: Array) -> Array:
	return SETS.map(func(s: Dictionary) -> String: return s["id"]).filter(func(id: String) -> bool: return id in ids)


static func number(s: Dictionary, size: int) -> int:
	return int(s["number"][size])


## The first `n` of its kinds.
static func kinds(s: Dictionary, size: int) -> Array:
	return (s.get("kinds", []) as Array).slice(0, number(s, size))


## "FIGHTERS, INFANTRY" for the main menu.
static func names(ids: Array) -> String:
	return ", ".join(known(ids).map(func(id: String) -> String: return find(id)["name"]))

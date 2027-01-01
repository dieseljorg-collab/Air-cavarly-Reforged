class_name GermanyBattle
extends RefCounted
## Who holds what when there is fighting round Sickels Army Airfield (the campaign, MARINE, co-op, and free
## flight with ENEMIES on): the Soviet Army has taken the villages and hills round Fulda. Real villages; where their
## flags and landing zones are was looked for on the map's own ground by tools/germany/battle_places.gd. World x/z like the
## rest of the map (MapLayout hands these tables on).

## The firing position the squad is dropped against (Battlefield.enemy_position): a field north of the base.
const OBJECTIVE := Vector2(-478, -1222)

## kind: "village" (fighters among the houses) or "outpost" (on a hilltop). Roles: see SoldierBrain.ROLES.
## "zu23" / "manpads": air defence, "armour": vehicles with their own crews (MotorPool). "label": "left" keeps its name clear of its neighbour on the campaign map.
const SITES := [
	{"name": "Haimbach", "center": Vector2(-1187, -731), "kind": "village", "technical": false,
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper"]},
	{"name": "Maberzell", "center": Vector2(-630, -2101), "kind": "village", "technical": false, "armour": "btr70",
		"roles": ["rifleman", "rifleman", "machine_gunner", "rpg", "rifleman", "sniper"]},
	{"name": "Hill 300", "center": Vector2(-71, 1740), "kind": "outpost", "armour": "brdm2",
		"roles": ["machine_gunner", "rpg", "sniper", "rifleman"]},
	{"name": "Niederrode", "center": Vector2(-1627, 1386), "kind": "village", "technical": false,
		"roles": ["rifleman", "rifleman", "rpg", "machine_gunner"]},
	# further out: their fighters only turn up once an aircraft comes near (Battlefield.SITE_WAKE)
	{"name": "Bimbach", "center": Vector2(-5130, -3675), "kind": "village", "technical": false, "armour": "bmp2",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper", "rifleman", "rpg", "machine_gunner"], "zu23": 2, "manpads": 2},
	{"name": "Pilgerzell", "center": Vector2(6346, 2312), "kind": "village", "technical": false, "armour": "btr70",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman"], "zu23": 1, "manpads": 1},
	{"name": "Oberrode", "center": Vector2(-3969, 297), "kind": "village", "technical": false,
		"roles": ["rifleman", "rifleman", "machine_gunner", "rpg"], "manpads": 1},
	{"name": "Bronnzell", "center": Vector2(2671, 2774), "kind": "village", "technical": false, "label": "left", "armour": "brdm2",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper"], "zu23": 1, "manpads": 1},
	{"name": "Edelzell", "center": Vector2(4369, 1558), "kind": "village", "technical": false,
		"roles": ["rifleman", "rifleman", "rpg"]},
	{"name": "Gläserzell", "center": Vector2(402, -4714), "kind": "village", "technical": false,
		"roles": ["rifleman", "rpg", "rifleman"], "manpads": 1},
	{"name": "Lehnerz", "center": Vector2(4096, -3634), "kind": "village", "technical": false, "armour": "brdm2",
		"roles": ["rifleman", "machine_gunner", "rpg", "rifleman"], "zu23": 1},
	{"name": "Kerzell", "center": Vector2(1983, 6236), "kind": "village", "technical": false,
		"roles": ["rifleman", "rifleman", "machine_gunner", "sniper"], "manpads": 1},
	{"name": "Hill 337", "center": Vector2(3516, 2218), "kind": "outpost",
		"roles": ["machine_gunner", "rpg", "sniper"], "manpads": 1},
	{"name": "Hill 355", "center": Vector2(6803, -762), "kind": "outpost",
		"roles": ["machine_gunner", "rifleman", "rpg", "rifleman"], "zu23": 1, "manpads": 1},
]

## Where the Soviets keep helicopters: a field by the town with Mi-8s parked on it (EnemyAirWing). `site` is the
## Battlefield site of the town (taking it grounds them for good), `pads` the parking spots (x, z) and `heading`
## which way they face (degrees, 0 = north).
const CAPITALS := [
	{"name": "Bimbach", "title": "Soviet forward air base", "site": "Bimbach", "center": Vector2(-5130, -3675),
		"heliport": Vector2(-5057, -4065), "pads": [Vector2(-5087, -4065), Vector2(-5027, -4065)], "heading": 90.0,
		"lift_pad": Vector2(-5057, -4105), "gunship_pad": Vector2(-5017, -4105)},
	{"name": "Pilgerzell", "title": "Soviet helicopter field", "site": "Pilgerzell", "center": Vector2(6346, 2312),
		"heliport": Vector2(6947, 2150), "pads": [Vector2(6947, 2150)], "heading": 270.0,
		"lift_pad": Vector2(6917, 2125), "gunship_pad": Vector2(6977, 2175)},
]

## Level fields a few hundred metres short of the villages, besides the map's own landing zones.
const LANDING_ZONES := [
	{"name": "LZ FALCON", "center": Vector2(-924, -558)},
	{"name": "LZ HAWK", "center": Vector2(-539, -1784)},
	{"name": "LZ EAGLE", "center": Vector2(-1340, 1238)},
	{"name": "LZ VIPER", "center": Vector2(-175, -1018)},
	{"name": "LZ COBRA", "center": Vector2(-4972, -3326)},
	{"name": "LZ KITE", "center": Vector2(6041, 2384)},
	{"name": "LZ CONDOR", "center": Vector2(-3633, 248)},
	{"name": "LZ HERON", "center": Vector2(2405, 2539)},
	{"name": "LZ OWL", "center": Vector2(4283, 1254)},
	{"name": "LZ LARK", "center": Vector2(121, -4845)},
	{"name": "LZ CROW", "center": Vector2(3813, -3497)},
	{"name": "LZ SWIFT", "center": Vector2(1959, 5832)},
]
## Our vehicles at the airfield: [kind, place, yaw (optional)].
const FRIENDLY_VEHICLES := [["humvee", Vector3(30, 0, 14)], ["humvee", Vector3(30, 0, 24)], ["humvee", Vector3(30, 0, 34)]]

## TRAINING: two landing zones near the pad (the range is on the field before OBJECTIVE, see MapLayout.approach_field).
const TRAINING_ZONES := [
	{"name": "LZ VIPER", "center": Vector2(-175, -1018)},
	{"name": "LZ FALCON", "center": Vector2(1040, 213)},
]
## Houses this close to a village's flag block sight and the way for the infantry.
const HOUSES := 150.0


static func lz(name: String) -> Vector2:
	for z in LANDING_ZONES:
		if z["name"] == name:
			return z["center"]
	push_error("no landing zone " + name)
	return Vector2.ZERO


## The houses the fighting goes on among, as boxes for the infantry (the aircraft have theirs from GermanyTowns).
static func houses(t: Terrain) -> Array[AABB]:
	var out: Array[AABB] = []
	for s in SITES:
		if s["kind"] == "village":
			out.append_array(GermanyTowns.boxes(t, s["center"], HOUSES))
	out.append_array(GermanyTowns.boxes(t, OBJECTIVE, HOUSES))
	return out

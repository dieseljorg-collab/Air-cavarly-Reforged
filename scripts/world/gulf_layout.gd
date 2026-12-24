class_name GulfLayout
extends RefCounted
## The Gulf War map: Kuwait in February 1991, squeezed into 12 x 12 km. The real places keep
## their compass bearings from one another, not their distances: Al Jahra at the head of Kuwait
## Bay, the Mutla Ridge and Highway 80 to Safwan north of it, Kuwait City on the bay's south
## shore, the burning Burgan oil field and Al Ahmadi below it, Al Wafra's farms in the south, Ali
## Al Salem air base in the north-west, the Wadi al-Batin in the far west, and the Iraqi
## defence line (sand berm, ditch and triangular forts) across the south.
##
## Same tables as MapLayout (which explains the keys); MapLayout.use("gulf") puts them in use.
## Extra keys: a village's "style" ("city", "town", "farm") and an outpost's "look" ("fort",
## "airfield", "oil", "battery", "ridge") say what GulfScenery builds there.

const OBJECTIVE := Vector2(60, -1130)

const VILLAGES := [
	{"name": "Sulaibiya", "center": Vector2(1180, -380), "radius": 90.0, "compounds": 9, "style": "farm"},
	{"name": "Kabd", "center": Vector2(-820, 980), "radius": 70.0, "compounds": 6, "style": "farm"},
	{"name": "Al Jahra", "center": Vector2(2250, -2050), "radius": 190.0, "compounds": 28, "style": "town"},
	{"name": "Kuwait City", "center": Vector2(4350, -100), "radius": 330.0, "compounds": 58, "style": "city"},
	{"name": "Al Ahmadi", "center": Vector2(4350, 2700), "radius": 130.0, "compounds": 14, "style": "town"},
	{"name": "Al Wafra", "center": Vector2(1500, 4350), "radius": 90.0, "compounds": 8, "style": "farm"},
	{"name": "Safwan", "center": Vector2(-200, -5050), "radius": 90.0, "compounds": 9, "style": "town"},
	{"name": "Al Abraq", "center": Vector2(-3300, -500), "radius": 65.0, "compounds": 5, "style": "farm"},
]

const SITES := [
	{"name": "Sulaibiya", "center": Vector2(1180, -380), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper"]},
	{"name": "Kabd", "center": Vector2(-820, 980), "kind": "village",
		"roles": ["rifleman", "rifleman", "rpg", "machine_gunner"], "armour": "brdm2"},
	{"name": "Battery 23", "center": Vector2(-650, -1400), "kind": "outpost", "look": "battery",
		"roles": ["machine_gunner", "rpg", "rifleman", "rifleman", "sniper"], "armour": "btr70"},
	{"name": "Al Jahra", "center": Vector2(2250, -2050), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper", "machine_gunner"],
		"armour": ["t72", "btr70", "zsu234"], "manpads": 1},
	{"name": "Mutla Ridge", "center": Vector2(1330, -3420), "kind": "outpost", "look": "ridge",
		"roles": ["machine_gunner", "rpg", "sniper", "rifleman", "machine_gunner"], "armour": "brdm2", "zu23": 1, "manpads": 1},
	{"name": "Kuwait City", "center": Vector2(4350, -100), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper", "rifleman", "rpg", "machine_gunner"],
		"armour": ["t72", "btr70", "zsu234"], "zu23": 1, "manpads": 2},
	{"name": "Burgan", "center": Vector2(2550, 2350), "kind": "outpost", "look": "oil",
		"roles": ["rifleman", "machine_gunner", "rpg", "rifleman"], "armour": "brdm2", "manpads": 1},
	{"name": "Al Ahmadi", "center": Vector2(4350, 2700), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper"], "zu23": 1},
	{"name": "Al Wafra", "center": Vector2(1500, 4350), "kind": "village",
		"roles": ["rifleman", "rifleman", "machine_gunner", "rpg"], "manpads": 1},
	{"name": "Ali Al Salem", "center": Vector2(-2300, -2350), "kind": "outpost", "look": "airfield",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "machine_gunner"], "armour": ["btr70", "zsu234"], "zu23": 1, "manpads": 1},
	{"name": "Safwan", "center": Vector2(-200, -5050), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rpg", "rifleman"], "armour": ["t72", "t72"], "zu23": 1},
	{"name": "Al Abraq", "center": Vector2(-3300, -500), "kind": "village",
		"roles": ["rifleman", "rifleman", "machine_gunner", "sniper"], "armour": "scud"},
	{"name": "Fort 7", "center": Vector2(-3900, 2050), "kind": "outpost", "look": "fort",
		"roles": ["machine_gunner", "rifleman", "rpg", "rifleman"], "armour": ["t72", "btr70"], "manpads": 1},
	{"name": "Fort 12", "center": Vector2(-1500, 3450), "kind": "outpost", "look": "fort",
		"roles": ["machine_gunner", "rpg", "sniper", "rifleman"], "armour": "brdm2", "zu23": 1},
	{"name": "Fort 19", "center": Vector2(3300, 4600), "kind": "outpost", "look": "fort",
		"roles": ["machine_gunner", "rifleman", "rpg"], "manpads": 1, "armour": "t72"},
]

## What stands on the FOB's vehicle park: the M-ATV of the valley came twenty years later.
const FRIENDLY_VEHICLES := [["gun_truck", Vector3(30, 0, 14)], ["humvee", Vector3(30, 0, 24)], ["gun_truck", Vector3(30, 0, 34)]]

const CAPITALS := [
	{"name": "Kuwait City", "title": "occupied capital", "site": "Kuwait City", "center": Vector2(4350, -100),
		"heliport": Vector2(4060, 520), "pads": [Vector2(4030, 520), Vector2(4090, 520)], "heading": 180.0,
		"lift_pad": Vector2(4060, 560), "gunship_pad": Vector2(4060, 480)},
	{"name": "Ali Al Salem", "title": "air base", "site": "Ali Al Salem", "center": Vector2(-2300, -2350),
		"heliport": Vector2(-2060, -2240), "pads": [Vector2(-2060, -2240)], "heading": 135.0,
		"lift_pad": Vector2(-2095, -2260), "gunship_pad": Vector2(-2025, -2215)},
]

const LANDING_ZONES := [
	{"name": "LZ TIGER", "center": Vector2(860, -330)},
	{"name": "LZ BRONCO", "center": Vector2(-1090, 900)},
	{"name": "LZ JACKAL", "center": Vector2(-560, -1060)},
	{"name": "LZ COBALT", "center": Vector2(90, -880)},
	{"name": "LZ PEARL", "center": Vector2(1930, -1760)},
	{"name": "LZ MUSTANG", "center": Vector2(1050, -3080)},
	{"name": "LZ DHOW", "center": Vector2(3800, 80)},
	{"name": "LZ DERRICK", "center": Vector2(2250, 2080)},
	{"name": "LZ PIPELINE", "center": Vector2(3980, 2530)},
	{"name": "LZ PALM", "center": Vector2(1250, 4020)},
	{"name": "LZ RUNWAY", "center": Vector2(-1960, -1960)},
	{"name": "LZ BORDER", "center": Vector2(-60, -4700)},
	{"name": "LZ ORYX", "center": Vector2(-2980, -420)},
	{"name": "LZ SABRE", "center": Vector2(-3580, 1880)},
	{"name": "LZ DUNE", "center": Vector2(-1350, 3130)},
	{"name": "LZ ANVIL", "center": Vector2(3080, 4300)},
]

## Gravel tracks leave the base; the rest are asphalt highways (PAVED). Highway 80 is ROADS[3].
const ROADS := [
	[Vector2(42, 12), Vector2(90, 8), Vector2(130, 5), Vector2(260, -40), Vector2(480, -150), Vector2(720, -240),
		Vector2(950, -290), Vector2(1180, -380)],
	[Vector2(0, 150), Vector2(-120, 280), Vector2(-330, 430), Vector2(-520, 600), Vector2(-650, 780), Vector2(-820, 980)],
	[Vector2(-130, 0), Vector2(-260, -160), Vector2(-400, -480), Vector2(-470, -820), Vector2(-560, -1150),
		Vector2(-650, -1400)],
	# Highway 80: Kuwait City, Al Jahra, over the Mutla Ridge to Safwan and on to Basra
	[Vector2(4350, -100), Vector2(3700, -220), Vector2(2950, -480), Vector2(2450, -1200), Vector2(2250, -2050),
		Vector2(1950, -2650), Vector2(1560, -3150), Vector2(1180, -3650), Vector2(600, -4300), Vector2(-200, -5050),
		Vector2(-700, -5500), Vector2(-1200, -6100)],
	# the farm road from Sulaibiya to the highway
	[Vector2(1180, -380), Vector2(1700, -420), Vector2(2300, -380), Vector2(2950, -480)],
	# the Salmi road: Al Jahra west past the air base and Al Abraq into the desert
	[Vector2(2250, -2050), Vector2(1400, -2150), Vector2(400, -2300), Vector2(-600, -2150), Vector2(-1500, -1900),
		Vector2(-2300, -1500), Vector2(-3000, -900), Vector2(-3300, -500), Vector2(-3900, 0), Vector2(-4900, 500),
		Vector2(-6100, 900)],
	# the coast road: Kuwait City, Al Ahmadi, south over the border
	[Vector2(4350, -100), Vector2(4250, 900), Vector2(4300, 1800), Vector2(4350, 2700), Vector2(4300, 3600),
		Vector2(4150, 4700), Vector2(4000, 6100)],
	# through the oil field: Al Ahmadi, Burgan, Al Wafra
	[Vector2(4350, 2700), Vector2(3700, 2450), Vector2(3100, 2280), Vector2(2550, 2350), Vector2(2150, 2800),
		Vector2(1800, 3500), Vector2(1500, 4350), Vector2(1350, 5200), Vector2(1300, 6100)],
	# from Kabd west to the forts
	[Vector2(-820, 980), Vector2(-1500, 1350), Vector2(-2400, 1600), Vector2(-3200, 1800), Vector2(-3900, 2050)],
	[Vector2(-820, 980), Vector2(-1000, 1700), Vector2(-1250, 2600), Vector2(-1500, 3450)],
	# a spur up to the police post on the ridge, and one to the air base's gate
	[Vector2(1560, -3150), Vector2(1450, -3300), Vector2(1330, -3420)],
	[Vector2(-1500, -1900), Vector2(-1850, -2150), Vector2(-2300, -2350)],
	[Vector2(-3300, -500), Vector2(-3500, 500), Vector2(-3750, 1300), Vector2(-3900, 2050)],
	[Vector2(4150, 4700), Vector2(3750, 4700), Vector2(3300, 4600)],
]
const PAVED := [3, 5, 6, 7]

## The air base: runway ends and its parallel taxiway (metres north of it).
const RUNWAY := [Vector2(-3150, -2620), Vector2(-1750, -2620)]
const RUNWAY_WIDTH := 45.0

## The Iraqi defence line, west to east.
const BERM_LINE := [Vector2(-6140, 2700), Vector2(-4900, 2750), Vector2(-3900, 2900), Vector2(-2800, 3500),
	Vector2(-1500, 4200), Vector2(0, 4800), Vector2(1500, 5250), Vector2(3300, 5350), Vector2(4700, 5300)]
const FORT_SIZE := 125.0          # metres from a fort's middle to its corners

## Burning wellheads of the Burgan field, and the ones that only leak (oil lakes round them).
const WELLS := [
	Vector2(2050, 1500), Vector2(2480, 1620), Vector2(2950, 1500), Vector2(3300, 1820), Vector2(1700, 1900),
	Vector2(2900, 1960), Vector2(3420, 2650), Vector2(1880, 2480), Vector2(2850, 2700), Vector2(3180, 3080),
	Vector2(2420, 3080), Vector2(1980, 3300), Vector2(2780, 3420), Vector2(3480, 3350),
]
## Pools of spilled crude: centre, radius.
const OIL_LAKES := [
	[Vector2(2240, 1760), 70.0], [Vector2(3110, 2560), 95.0], [Vector2(2620, 2960), 60.0], [Vector2(3000, 3240), 80.0],
	[Vector2(1760, 2180), 55.0], [Vector2(2700, 1700), 45.0],
]


## Oil pumps, clear of the fires and lakes; and the export tanks west of Al Ahmadi.
const PUMP_JACKS := [
	Vector2(2310, 2290), Vector2(2420, 2230), Vector2(2690, 2180), Vector2(2760, 2440), Vector2(2450, 2640),
	Vector2(2150, 2330), Vector2(3120, 2180), Vector2(2560, 2700), Vector2(1950, 2830), Vector2(3700, 2580),
]
const TANK_FARM := Vector2(4060, 2860)


# --- the shape of the land (Terrain._desert) -------------------------------------------------
## Metres out to sea (positive) or inland (negative) of the shore, roughly: Kuwait Bay opens
## east from its head near Al Jahra, and the Gulf lies along the east.
static func sea(x: float, z: float) -> float:
	var bay := -1e9
	if x > 1800.0:
		var along := x - 2750.0
		var half := 1150.0 * sqrt(clampf(along / 2600.0, 0.0, 1.6))
		var mid := -1950.0 + 0.25 * along
		bay = minf(half - absf(z - mid), along) + 45.0 * sin(x / 310.0 + z / 270.0)
	var gulf := x - (5250.0 + 170.0 * sin(z / 900.0) + 60.0 * sin(z / 260.0 + 1.0))
	return maxf(bay, gulf)


## The foot of the Mutla Ridge's southern face: z for a given x.
static func ridge_z(x: float) -> float:
	return -3150.0 + 0.05 * (x - 1500.0) + 70.0 * sin(x / 480.0) + 35.0 * sin(x / 170.0)


## 0..1: how high the ridge stands along its length (low in the west, gone in the far west).
static func ridge_at(x: float) -> float:
	return smoothstep(-2600.0, 300.0, x) * (0.88 + 0.12 * sin(x / 390.0))


static func wadi_x(z: float) -> float:
	return -4900.0 + 0.1 * z + 190.0 * sin(z / 850.0) + 70.0 * sin(z / 310.0)


## 0..1: how much this is dune country.
static func dunes_at(x: float, z: float) -> float:
	return smoothstep(2500.0, 3500.0, z) * (1.0 - smoothstep(-900.0, 300.0, x))


## Is `p` within `r` metres of a burning well?
static func near_fire(p: Vector2, r := 140.0) -> bool:
	for w: Vector2 in WELLS:
		if w.distance_to(p) < r:
			return true
	return false


## Level ground besides the towns and landing zones: the airfield, the oil lakes and wellheads.
static func flat_zones() -> Array:
	var out := []
	var a: Vector2 = RUNWAY[0]
	var b: Vector2 = RUNWAY[1]
	for k in 8:
		out.append({"center": a.lerp(b, k / 7.0) + Vector2(0, 110), "inner": 300.0, "outer": 460.0, "height": 16.0})
	for l in OIL_LAKES:
		out.append({"center": l[0], "inner": float(l[1]) + 12.0, "outer": float(l[1]) + 60.0})
	for p: Vector2 in PUMP_JACKS:
		out.append({"center": p, "inner": 9.0, "outer": 40.0})
	out.append({"center": TANK_FARM, "inner": 100.0, "outer": 180.0})
	return out


## The corners of a triangular fort, one pointing south at the enemy.
static func fort_corners(c: Vector2) -> Array:
	var out := []
	for k in 3:
		out.append(c + Vector2.from_angle(PI * 0.5 + TAU * k / 3.0) * FORT_SIZE)
	return out


## Sand banks and ditches: the berm with the anti-tank ditch south of it, and the forts' walls.
static func berms() -> Array:
	var line := MapLayout.smooth_path(BERM_LINE, 60.0)
	var ditch := PackedVector2Array()
	for p in line:
		ditch.append(p + Vector2(-8, 42))
	var out := [{"points": line, "height": 5.5, "width": 19.0}, {"points": ditch, "height": -3.5, "width": 16.0}]
	for s in SITES:
		if s.get("look", "") != "fort":
			continue
		var c := fort_corners(s["center"])
		out.append({"points": PackedVector2Array([c[0], c[1], c[2], c[0]]), "height": 4.5, "width": 18.0})
	return out

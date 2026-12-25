class_name MapLayout
extends RefCounted
## Where everything on the map is: the base, villages, enemy positions, landing zones and the
## roads between them. Plain data (world x/z, -Z is north), so the same layout can drive a
## Unity scene later.
##
## There are three maps (MAPS), picked with use(): the province below, the Gulf War desert
## (GulfLayout) and the Fulda Gap (GermanyLayout, real scale, no enemies yet). The base (FOB, its wall and gates) is the same on both; everything else is read
## through the static variables OBJECTIVE, VILLAGES, SITES, ..., which hold the map in use.
##
## Zarghun Province is a made-up mountain province 12 x 12 km: the FOB sits in the middle of a farmed river basin (the old 6 km map, unchanged); round it mountain
## ranges with valleys that the roads follow out to the towns and outposts beyond, and high
## mountains along the edge of the map.

## The maps to choose from, in menu order. `enemy`: what the radio and the news call them.
const MAPS := ["zarghun", "gulf", "germany"]
const DEFAULT := "zarghun"
const INFO := {
	"zarghun": {"name": "MOUNTAINS", "title": "Zarghun Province", "land": "Zarghun", "enemy": "insurgents", "hills": "the hills"},
	"gulf": {"name": "GULF WAR", "title": "Kuwait 1991", "land": "Kuwait", "enemy": "Iraqi troops", "hills": "the desert"},
	"germany": {"name": "COLD WAR", "title": "Fulda Gap 1988", "land": "West Germany", "enemy": "Soviet troops", "hills": "the East"},
}

## The map in use (a MAPS id). Set with use(), never directly.
static var current := DEFAULT
## Co-op: the host's map for this game ("" = the player's own setting).
static var forced_id := ""
## The layout in use; plain data like the ZARGHUN_ tables, which say what the keys mean.
static var OBJECTIVE: Vector2 = ZARGHUN_OBJECTIVE
static var VILLAGES: Array = ZARGHUN_VILLAGES
static var SITES: Array = ZARGHUN_SITES
static var CAPITALS: Array = ZARGHUN_CAPITALS
static var LANDING_ZONES: Array = ZARGHUN_LANDING_ZONES
static var ROADS: Array = ZARGHUN_ROADS

## The forward operating base around the helipad at the origin (the aid station).
const FOB := Vector2(0, 0)
## No enemy is placed or spawned closer to the FOB than this (metres), so taking off from the
## base is safe; the enemy's rifles reach about 450 m.
const SAFE_RADIUS := 1000.0
## The HESCO perimeter of the base (x, z) and its gates: where on the wall, how wide, and which
## way is out. Vehicles leave and enter only through these (RoadRouter).
const FOB_WALL := Rect2(-130, -45, 260, 195)
const FOB_GATES := [
	{"name": "north", "at": Vector2(0, -45), "width": 64.0, "out": Vector2(0, -1)},
	{"name": "south", "at": Vector2(0, 150), "width": 14.0, "out": Vector2(0, 1)},
	{"name": "east", "at": Vector2(130, 5), "width": 16.0, "out": Vector2(1, 0)},
	{"name": "west", "at": Vector2(-130, 0), "width": 16.0, "out": Vector2(-1, 0)},
]

## The firing position the squad is dropped against in free flight (Battlefield.enemy_position),
## north of the base beyond the safe radius, with LZ VIPER and an open field south of it.
const ZARGHUN_OBJECTIVE := Vector2(60, -1130)

## Villages: name, centre, radius of the built-up area, number of walled compounds.
const ZARGHUN_VILLAGES := [
	{"name": "Qalat", "center": Vector2(1150, -420), "radius": 75.0, "compounds": 7},
	{"name": "Darra", "center": Vector2(-750, 950), "radius": 65.0, "compounds": 5},
	{"name": "Kotal", "center": Vector2(-400, -1300), "radius": 85.0, "compounds": 8},
	# beyond the basin
	{"name": "Nawabad", "center": Vector2(3500, -3300), "radius": 115.0, "compounds": 12},
	{"name": "Sarband", "center": Vector2(4300, 150), "radius": 70.0, "compounds": 6},
	{"name": "Chinar", "center": Vector2(2600, 3000), "radius": 75.0, "compounds": 7},
	{"name": "Tangi", "center": Vector2(-200, 3900), "radius": 60.0, "compounds": 5},
	{"name": "Mirzakhel", "center": Vector2(-3600, 2400), "radius": 80.0, "compounds": 7},
	{"name": "Shahkot", "center": Vector2(-4300, -900), "radius": 70.0, "compounds": 6},
	{"name": "Dasht", "center": Vector2(900, -4300), "radius": 65.0, "compounds": 5},
	{"name": "Sangar", "center": Vector2(-3300, -3900), "radius": 70.0, "compounds": 6},
]

## Enemy positions in the world besides the default objective. kind: "village" (fighters among
## the compounds) or "outpost" (a sandbagged hilltop). Roles: see SoldierBrain.ROLES.
const ZARGHUN_SITES := [
	{"name": "Qalat", "center": Vector2(1150, -420), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper"]},
	{"name": "Kotal", "center": Vector2(-400, -1300), "kind": "village",
		"roles": ["rifleman", "rifleman", "machine_gunner", "rpg", "rifleman", "sniper"]},
	{"name": "Hill 412", "center": Vector2(1300, -1250), "kind": "outpost",
		"roles": ["machine_gunner", "rpg", "sniper", "rifleman"]},
	{"name": "Darra", "center": Vector2(-750, 950), "kind": "village",
		"roles": ["rifleman", "rifleman", "rpg", "machine_gunner"]},
	# beyond the basin: their fighters only turn up once an aircraft comes near (Battlefield)
	{"name": "Nawabad", "center": Vector2(3500, -3300), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper", "rifleman", "rpg", "machine_gunner"], "zu23": 2, "manpads": 2},
	{"name": "Sarband", "center": Vector2(4300, 150), "kind": "village",
		"roles": ["rifleman", "rifleman", "machine_gunner", "rpg"], "manpads": 1},
	{"name": "Chinar", "center": Vector2(2600, 3000), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "sniper"], "zu23": 1, "manpads": 1},
	{"name": "Tangi", "center": Vector2(-200, 3900), "kind": "village",
		"roles": ["rifleman", "rifleman", "rpg"]},
	{"name": "Mirzakhel", "center": Vector2(-3600, 2400), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman"], "zu23": 1, "manpads": 1},
	{"name": "Shahkot", "center": Vector2(-4300, -900), "kind": "village",
		"roles": ["rifleman", "rifleman", "machine_gunner", "sniper"], "manpads": 1},
	{"name": "Dasht", "center": Vector2(900, -4300), "kind": "village",
		"roles": ["rifleman", "rpg", "rifleman"], "manpads": 1},
	{"name": "Sangar", "center": Vector2(-3300, -3900), "kind": "village",
		"roles": ["rifleman", "machine_gunner", "rpg", "rifleman"], "zu23": 1},
	{"name": "Hill 1730", "center": Vector2(5000, -1700), "kind": "outpost",
		"roles": ["machine_gunner", "rpg", "sniper"], "zu23": 1, "manpads": 1},
	{"name": "Kandow Pass", "center": Vector2(-1700, -3400), "kind": "outpost",
		"roles": ["machine_gunner", "rifleman", "rpg", "rifleman"], "zu23": 1, "manpads": 1},
	{"name": "Tor Ghar", "center": Vector2(-5000, -250), "kind": "outpost",
		"roles": ["machine_gunner", "sniper", "rifleman"], "manpads": 1},
]

## The enemy's capitals: the big towns they govern from. Only these keep helicopters: each has a
## heliport just outside the town with Mi-8s parked on it (EnemyAirWing). `site` is the Battlefield
## site of the town (taking the town grounds them for good), `pads` the parking spots (x, z) and
## `heading` which way they face (degrees, 0 = north).
const ZARGHUN_CAPITALS := [
	{"name": "Nawabad", "title": "provincial capital", "site": "Nawabad", "center": Vector2(3500, -3300),
		"heliport": Vector2(3500, -3520), "pads": [Vector2(3470, -3520), Vector2(3530, -3520)], "heading": 0.0,
		"lift_pad": Vector2(3500, -3560), "gunship_pad": Vector2(3500, -3480)},
	{"name": "Mirzakhel", "title": "district capital", "site": "Mirzakhel", "center": Vector2(-3600, 2400),
		"heliport": Vector2(-3460, 2540), "pads": [Vector2(-3460, 2540)], "heading": 135.0,
		"lift_pad": Vector2(-3490, 2515), "gunship_pad": Vector2(-3430, 2580)},
]

## Cleared landing zones, a few hundred metres short of each enemy position.
const ZARGHUN_LANDING_ZONES := [
	{"name": "LZ FALCON", "center": Vector2(880, -360)},
	{"name": "LZ HAWK", "center": Vector2(-430, -1040)},
	{"name": "LZ RAVEN", "center": Vector2(1120, -1000)},
	{"name": "LZ EAGLE", "center": Vector2(-1000, 980)},
	{"name": "LZ VIPER", "center": Vector2(90, -880)},
	{"name": "LZ COBRA", "center": Vector2(3170, -3020)},
	{"name": "LZ CONDOR", "center": Vector2(3950, 320)},
	{"name": "LZ HERON", "center": Vector2(2280, 2760)},
	{"name": "LZ OWL", "center": Vector2(-330, 3560)},
	{"name": "LZ KITE", "center": Vector2(-3250, 2200)},
	{"name": "LZ SWIFT", "center": Vector2(-3960, -1020)},
	{"name": "LZ LARK", "center": Vector2(760, -3960)},
	{"name": "LZ CROW", "center": Vector2(-2960, -3720)},
	{"name": "LZ ROOK", "center": Vector2(4680, -1420)},
]

## Dirt roads, as control points (smoothed when built). The first starts at the truck park in the
## base and leaves by the east gate for Qalat.
const ZARGHUN_ROADS := [
	[Vector2(42, 12), Vector2(90, 8), Vector2(130, 5), Vector2(260, -40), Vector2(480, -160), Vector2(700, -300), Vector2(930, -380),
		Vector2(1150, -420), Vector2(1200, -650), Vector2(1170, -900), Vector2(1250, -1150), Vector2(1300, -1250)],
	[Vector2(0, 150), Vector2(-120, 280), Vector2(-330, 420), Vector2(-500, 560), Vector2(-560, 700),
		Vector2(-650, 840), Vector2(-750, 950)],
	[Vector2(-130, 0), Vector2(-260, -160), Vector2(-330, -480), Vector2(-300, -820), Vector2(-380, -1100),
		Vector2(-400, -1300)],
	[Vector2(1150, -420), Vector2(1450, -300), Vector2(1800, -120), Vector2(2200, 50), Vector2(2800, 120),
		Vector2(3500, 200), Vector2(4300, 150), Vector2(5000, 320), Vector2(6100, 420)],
	[Vector2(-750, 950), Vector2(-1200, 1100), Vector2(-1800, 1150), Vector2(-2300, 1300), Vector2(-2900, 1800),
		Vector2(-3600, 2400), Vector2(-4400, 2900), Vector2(-5200, 3200), Vector2(-6100, 3350)],
	# north-east up the valley from Hill 412 to Nawabad, then south to Sarband
	[Vector2(1300, -1250), Vector2(1550, -1800), Vector2(2150, -2450), Vector2(2850, -2950), Vector2(3500, -3300),
		Vector2(3950, -2500), Vector2(4250, -1400), Vector2(4400, -500), Vector2(4300, 150)],
	# north from Kotal to Dasht and on over the edge of the map
	[Vector2(-400, -1300), Vector2(-250, -2000), Vector2(250, -2900), Vector2(750, -3700), Vector2(900, -4300),
		Vector2(1450, -5000), Vector2(1900, -6100)],
	# north-west from Kotal over Kandow Pass to Sangar
	[Vector2(-400, -1300), Vector2(-1000, -1900), Vector2(-1500, -2700), Vector2(-1700, -3400), Vector2(-2400, -3800),
		Vector2(-3300, -3900), Vector2(-4300, -4500), Vector2(-5300, -5300)],
	# west from the base road to Shahkot, then south over the river to Mirzakhel
	[Vector2(-260, -160), Vector2(-900, -420), Vector2(-1800, -650), Vector2(-2800, -800), Vector2(-3600, -900),
		Vector2(-4300, -900), Vector2(-4650, 0), Vector2(-4500, 1000), Vector2(-4100, 1800), Vector2(-3600, 2400)],
	# south from Darra to Tangi, then east to Chinar and north over the river to Sarband
	[Vector2(-750, 950), Vector2(-650, 1700), Vector2(-450, 2600), Vector2(-250, 3300), Vector2(-200, 3900),
		Vector2(600, 3800), Vector2(1600, 3350), Vector2(2600, 3000), Vector2(3300, 2200), Vector2(3800, 1300),
		Vector2(4100, 700), Vector2(4300, 150)],
]


## Switch every table above to map `id`.
static func use(id: String) -> void:
	current = id if INFO.has(id) else DEFAULT
	Terrain.WATER_LEVEL = Terrain.RIVER_LEVEL
	if current == "germany":
		GermanyLayout.load_places()
		Terrain.WATER_LEVEL = Terrain.NO_WATER
		OBJECTIVE = GermanyLayout.OBJECTIVE
		VILLAGES = GermanyLayout.villages
		SITES = []
		CAPITALS = []
		LANDING_ZONES = GermanyLayout.landing_zones
		ROADS = GermanyLayout.roads
		return
	var gulf := current == "gulf"
	OBJECTIVE = GulfLayout.OBJECTIVE if gulf else ZARGHUN_OBJECTIVE
	VILLAGES = GulfLayout.VILLAGES if gulf else ZARGHUN_VILLAGES
	SITES = GulfLayout.SITES if gulf else ZARGHUN_SITES
	CAPITALS = GulfLayout.CAPITALS if gulf else ZARGHUN_CAPITALS
	LANDING_ZONES = GulfLayout.LANDING_ZONES if gulf else ZARGHUN_LANDING_ZONES
	ROADS = GulfLayout.ROADS if gulf else ZARGHUN_ROADS


## The map the next game is played on: co-op's forced one, else the mission's own, else the
## player's MAP setting (DEFENSE has only the one).
static func choose() -> String:
	var s := NetSession.session()
	if s != null and s.active and forced_id != "":
		return forced_id
	if MissionDirector.active():
		return str(MissionDefs.find(MissionDirector.selected).get("map", DEFAULT))
	if DefenseDirector.on:
		return "germany"
	return GameSettings.map()


static func next(id: String) -> String:
	return MAPS[(MAPS.find(id) + 1) % MAPS.size()]


static func desert() -> bool:
	return current == "gulf"


static func germany() -> bool:
	return current == "germany"


## Nobody to fight here yet: the Germany map is for flying round until its armies are built.
static func peaceful() -> bool:
	return germany()


static func has_runway(map: String) -> bool:
	return map == "germany"


## Where an aeroplane starts its take-off: [position, heading in degrees], or [] on a map without a runway.
static func runway_start() -> Array:
	return GermanyLayout.runway_start() if germany() else []


static func title() -> String:
	return INFO[current]["title"]


static func enemy() -> String:
	return INFO[current]["enemy"]


## Feed the terrain everything that shapes it.
static func apply(t: Terrain) -> void:
	t.zones.clear()
	t.germany = null
	if germany():
		var data := GermanyData.new()
		data.open()
		t.germany = data
		t.size = data.size
		t.roads.clear()
		t.valley_lines = []
		t.berms.clear()
		t.desert = false
		t.has_river = false
		# the ground is level in the data already; this keeps the grass off the airfield's concrete
		t.zones.append({"center": FOB, "inner": 160.0, "outer": 170.0, "height": 0.0})
		return
	t.zones.append({"center": FOB, "inner": 120.0, "outer": 240.0, "height": 0.0})
	t.zones.append({"center": approach_field(), "inner": 90.0, "outer": 170.0})   # before the objective: it wins
	t.zones.append({"center": OBJECTIVE, "inner": 45.0, "outer": 120.0})
	for v in VILLAGES:
		t.zones.append({"center": v["center"], "inner": float(v["radius"]) + 25.0, "outer": float(v["radius"]) + 110.0})
	for s in SITES:
		if s["kind"] == "outpost":
			t.zones.append({"center": s["center"], "inner": 35.0, "outer": 95.0})
	for lz in LANDING_ZONES:
		t.zones.append({"center": lz["center"], "inner": 28.0, "outer": 70.0})
	for c in CAPITALS:
		t.zones.append({"center": c["heliport"], "inner": 55.0, "outer": 120.0})
	t.roads.clear()
	for r in ROADS:
		t.roads.append(smooth_path(r, 8.0))
	t.valley_lines = t.roads.duplicate()
	t.desert = desert()
	t.has_river = not t.desert
	t.berms.clear()
	if t.desert:
		t.valley_lines = []
		t.zones.append_array(GulfLayout.flat_zones())
		t.berms = GulfLayout.berms()


## Catmull-Rom through the control points, one point every `step` metres.
static func smooth_path(ctrl: Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := ctrl.size()
	for i in m - 1:
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, m - 1)]
		var segs := maxi(1, int(p1.distance_to(p2) / step))
		for k in segs:
			var t := float(k) / segs
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	out.append(ctrl[m - 1])
	return out


## The open ground the squad crosses from LZ VIPER to the objective.
static func approach_field() -> Vector2:
	return OBJECTIVE + (FOB - OBJECTIVE).normalized() * 130.0


## Places to keep trees off: the base, villages, positions, LZs and the field the squad crosses
## from the pad to the default objective.
static func clearings() -> Array:
	if germany():
		return LANDING_ZONES.map(func(lz: Dictionary) -> Dictionary: return {"center": lz["center"], "radius": 40.0})
	var out := [
		{"center": FOB, "radius": 170.0},
		{"center": OBJECTIVE, "radius": 70.0},
		{"center": approach_field(), "radius": 110.0},
	]
	for v in VILLAGES:
		out.append({"center": v["center"], "radius": float(v["radius"]) + 25.0})
	for s in SITES:
		out.append({"center": s["center"], "radius": 45.0})
	for lz in LANDING_ZONES:
		out.append({"center": lz["center"], "radius": 40.0})
	for c in CAPITALS:
		out.append({"center": c["heliport"], "radius": 75.0})
	if desert():
		for z in GulfLayout.flat_zones():
			out.append({"center": z["center"], "radius": float(z["inner"])})
	return out

class_name MapLayout
extends RefCounted
## Where everything on the map is: the base, villages, enemy positions, landing zones and the
## roads between them. Plain data (world x/z, -Z is north), so the same layout can drive a
## Unity scene later.
##
## The one map is the Fulda Gap in 1988 at real scale (GermanyLayout: the land and its places). With
## fighting on it (use(true)) the Soviets hold the villages round the base (GermanyBattle); without, nobody
## does, and DEFENSE and the missions bring their own enemies.

## Names the saves that belong to the map (campaign, the player's habits).
const ID := "germany"
const TITLE := "Fulda Gap 1988"
## What the radio and the news call the enemy.
const ENEMY := "Soviet troops"

## Do the Soviets hold the villages round the base in this game? Set with use(), never directly.
static var fighting := true
static var OBJECTIVE: Vector2 = GermanyBattle.OBJECTIVE
static var VILLAGES: Array = []
static var SITES: Array = []
static var CAPITALS: Array = []
static var LANDING_ZONES: Array = []
static var ROADS: Array = []

## The base round the helipad at the origin (the aid station): Sickels Army Airfield.
const FOB := Vector2(0, 0)
## No enemy is placed or spawned closer to the FOB than this (metres), so taking off from the
## base is safe; the enemy's rifles reach about 450 m.
const SAFE_RADIUS := 1000.0
## The ground of the helicopter base (x, z), and the ways vehicles leave and enter it (RoadRouter): where on
## the edge, how wide, and which way is out.
const FOB_WALL := Rect2(-130, -45, 260, 195)
const FOB_GATES := [
	{"name": "north", "at": Vector2(0, -45), "width": 64.0, "out": Vector2(0, -1)},
	{"name": "south", "at": Vector2(0, 150), "width": 14.0, "out": Vector2(0, 1)},
	{"name": "east", "at": Vector2(130, 5), "width": 16.0, "out": Vector2(1, 0)},
	{"name": "west", "at": Vector2(-130, 0), "width": 16.0, "out": Vector2(-1, 0)},
]


static func _static_init() -> void:
	use(true)


## Fill the tables above for a game with or without fighting round the base.
static func use(p_fighting: bool) -> void:
	fighting = p_fighting
	GermanyLayout.load_places()
	VILLAGES = GermanyLayout.villages
	ROADS = GermanyLayout.roads
	SITES = GermanyBattle.SITES if fighting else []
	CAPITALS = GermanyBattle.CAPITALS if fighting else []
	LANDING_ZONES = (GermanyBattle.LANDING_ZONES if fighting else []) + GermanyLayout.landing_zones


## Is there fighting round the base in the next game? Always in co-op, the campaign and MARINE; in free flight if the
## player's ENEMIES setting says so. Missions, TRAINING and DEFENSE have their own enemies, or none.
static func choose() -> bool:
	var s := NetSession.session()
	if s != null and s.active and s.in_game:
		return true
	if MissionDirector.active() or DefenseDirector.on:
		return false
	return CampaignDirector.on or MarineDirector.on or GameSettings.enemies()


## Nobody holds the villages round the base.
static func peaceful() -> bool:
	return not fighting


## Where an aeroplane starts its take-off: [position, heading in degrees].
static func runway_start() -> Array:
	return GermanyLayout.runway_start()


## Give the terrain its land.
static func apply(t: Terrain) -> void:
	var data := GermanyData.new()
	data.open()
	t.germany = data
	t.size = data.size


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


## The open ground the squad crosses on its way to the objective (and the TRAINING gunnery range).
static func approach_field() -> Vector2:
	return OBJECTIVE + (FOB - OBJECTIVE).normalized() * 130.0


## Places to keep trees off: landing zones, and with fighting the positions, the heliports and the field before the objective.
static func clearings() -> Array:
	var out := LANDING_ZONES.map(func(z: Dictionary) -> Dictionary: return {"center": z["center"], "radius": 40.0})
	if MissionDirector.training() or fighting:
		out.append({"center": approach_field(), "radius": 110.0})
	if fighting:
		out.append({"center": OBJECTIVE, "radius": 50.0})
		for s in SITES:
			out.append({"center": s["center"], "radius": 20.0 if s["kind"] == "village" else 45.0})
		for c in CAPITALS:
			out.append({"center": c["heliport"], "radius": 75.0})
	return out

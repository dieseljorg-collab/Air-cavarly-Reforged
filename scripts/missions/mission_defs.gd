class_name MissionDefs
extends RefCounted
## The missions, as plain data: what is on the map, who rides in the cabin, and the objectives in
## order. MissionLogic runs them; MissionDirector sets the world up from them. Places are world
## x/z (-Z is north), taken from MapLayout, so the same table can drive a Unity port.
##
## Mission keys:
##   id, name, kind (shown in the menu), briefing (text), squad (troops aboard at the start),
##   default_enemies (man the firing position 1.1 km north of the base), sites (names of the
##   MapLayout.SITES that have fighters; all of them if missing), friendly_groups (teams on the
##   ground waiting for pickup, see Battlefield.friendly_groups), par_time (seconds, for the
##   time bonus), objectives, time (optional TimeOfDay id the mission is always flown at, e.g.
##   "night"; otherwise the player's TIME setting).
##
## Objective types (all take `text`; `at` is a Vector2 and `radius` metres around it):
##   insert    `count` fit squad members on the ground within `radius` of `at`
##   clear     no enemy left fighting at site `site`
##   evac      `count` wounded of group `group` treated at the aid station (land on the pad)
##   resupply  landed within `radius` of `at` with the cabin doors open for `hold` seconds
##   extract   every living member of the squad aboard, landed on the pad
##   rtb       landed on the pad
##   pickup    every living member of group `group` aboard
##   rescue    ... and landed on the pad with them
## Key `csar`: {at, callsign, crew, wounded, hunters, from, bleed}: a downed helicopter and its crew
## (group "Crew") with insurgents hunting them (CsarSite).
## An objective with `optional: true` doesn't hold the mission up and can't fail it; it only
## counts in the debrief.

const PAD_RADIUS := 25.0
## Where REAPER 1-4 went down (mission Downed Bird).
const CSAR_CRASH := Vector2(650, -1650)


static func lz(name: String) -> Vector2:
	for z in MapLayout.LANDING_ZONES:
		if z["name"] == name:
			return z["center"]
	push_error("no landing zone " + name)
	return Vector2.ZERO


static func site(name: String) -> Vector2:
	for s in MapLayout.SITES:
		if s["name"] == name:
			return s["center"]
	push_error("no site " + name)
	return Vector2.ZERO


static func all() -> Array:
	return [
		{
			"id": "first_light", "name": "Operation First Light", "kind": "Air assault",
			"briefing": "Insurgents have taken over Qalat, 1.2 km east of the base. Fly the squad to LZ FALCON, west of the village, and put them down: land or fast-rope. Support them from the door guns while they clear the compounds, then bring everyone home.",
			"squad": 8, "default_enemies": false, "par_time": 600.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ FALCON", "at": lz("LZ FALCON"), "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear Qalat", "site": "Qalat", "at": site("Qalat")},
				{"type": "extract", "text": "Pick up the squad and return to base", "at": MapLayout.FOB},
			],
		},
		{
			"id": "dustoff", "name": "Dustoff", "kind": "Casualty evacuation",
			"briefing": "A patrol from 2nd Platoon was hit in an ambush below Kotal and is holding at LZ HAWK with three wounded. They won't last long. Fly up the valley, land at the LZ, press PICK UP, and get the wounded to the aid station on the pad. Kotal's fighters are a few hundred metres north of the LZ: expect fire on the way in.",
			"squad": 0, "default_enemies": false, "par_time": 300.0,
			"friendly_groups": [
				{"name": "Patrol", "center": lz("LZ HAWK") + Vector2(25, 10), "roles": ["rifleman", "machine_gunner", "rifleman", "medic", "rifleman", "rifleman"], "wounded": 3, "bleed": 420.0},
			],
			"objectives": [
				{"type": "evac", "text": "Bring the wounded to the aid station", "group": "Patrol", "count": 2, "at": lz("LZ HAWK")},
				{"type": "evac", "text": "Bonus: save all three", "group": "Patrol", "count": 3, "at": MapLayout.FOB, "optional": true},
			],
		},
		{
			"id": "beans_bullets", "name": "Beans and Bullets", "kind": "Resupply",
			"briefing": "Observation post RAVEN watches Hill 412 and is down to its last belts of ammunition. Land at the OP, open the cabin doors and hold while the crew throws the crates out, then fly back to base. The hilltop outpost is about 300 m north-east of the OP and has an RPG team: keep low and come in from the south.",
			"squad": 0, "default_enemies": false, "par_time": 360.0,
			"friendly_groups": [
				{"name": "OP Raven", "center": lz("LZ RAVEN") + Vector2(-30, 15), "roles": ["machine_gunner", "rifleman", "sniper", "rifleman"], "wounded": 0},
			],
			"objectives": [
				{"type": "resupply", "text": "Land at OP RAVEN and unload the supplies", "at": lz("LZ RAVEN"), "radius": 60.0, "hold": 20.0},
				{"type": "rtb", "text": "Return to base", "at": MapLayout.FOB},
			],
		},
		{
			"id": "hammer", "name": "Hammer and Anvil", "kind": "Village clearance",
			"briefing": "Darra, 1.2 km south-west of the base, is the last village the insurgents hold. Insert the squad at LZ EAGLE, west of the village, and cover them with the door guns while they clear it. Wounded soldiers can be picked up and flown to the pad at any time; the medic can patch some of them up in the field.",
			"squad": 8, "default_enemies": false, "par_time": 720.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ EAGLE", "at": lz("LZ EAGLE"), "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear Darra", "site": "Darra", "at": site("Darra")},
				{"type": "extract", "text": "Bring the squad home", "at": MapLayout.FOB},
			],
		},
		{
			"id": "long_reach", "name": "Long Reach", "kind": "Deep air assault",
			"briefing": "Nawabad, the biggest town in the province, lies in a mountain valley almost 5 km north-east of the base. Follow the valley road past Hill 412, put the squad down at LZ COBRA south-west of the town and cover them while they clear it. Watch your fuel on the way home: it is a long flight.",
			"squad": 8, "default_enemies": false, "sites": ["Nawabad"], "par_time": 1100.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ COBRA", "at": lz("LZ COBRA"), "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear Nawabad", "site": "Nawabad", "at": site("Nawabad")},
				{"type": "extract", "text": "Bring the squad home", "at": MapLayout.FOB},
			],
		},
		{
			"id": "owl_moon", "name": "Owl Moon", "kind": "Night raid", "time": "night",
			"briefing": "Intelligence says the bomb maker behind the ambushes on the valley road sleeps in Tangi, 3.9 km south of the base. We go in at night. Fly with the goggles on (MENU > NVG) and your lights off: the insurgents can't see an unlit helicopter far in the dark, but a landing light or nav lights give you away. Put the squad down at LZ OWL, north of the village, cover them while they clear it, and bring them home. Fire an illumination flare over the village if the gunners need to see.",
			"squad": 8, "default_enemies": false, "sites": ["Tangi"], "par_time": 900.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ OWL", "at": lz("LZ OWL"), "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear Tangi", "site": "Tangi", "at": site("Tangi")},
				{"type": "extract", "text": "Bring the squad home", "at": MapLayout.FOB},
			],
		},
		{
			"id": "downed_bird", "name": "Downed Bird", "kind": "Combat search and rescue",
			"briefing": "REAPER 1-4, a Black Hawk on a supply run, went down in the open valley between Kotal and Hill 412. Its crew of four survived the crash, two of them hurt, and are holding by the wreck. Insurgents saw it come down and are on their way. Find the crash site (the crew will pop violet smoke when they see you), land close, press PICK UP, and fly them to the aid station on the pad. Hill 412 overlooks the valley: expect fire.",
			"squad": 0, "default_enemies": false, "sites": ["Hill 412"], "par_time": 420.0,
			"csar": {"at": CSAR_CRASH, "callsign": "REAPER 1-4", "crew": 4, "wounded": 2, "hunters": 7, "from": 850.0, "bleed": 420.0},
			"friendly_groups": [],
			"objectives": [
				{"type": "pickup", "text": "Pick up the crew of REAPER 1-4", "group": "Crew", "at": CSAR_CRASH},
				{"type": "rescue", "text": "Fly the crew to the aid station", "group": "Crew", "at": MapLayout.FOB},
			],
		},
	]


static func find(id: String) -> Dictionary:
	for m in all():
		if m["id"] == id:
			return m
	return {}

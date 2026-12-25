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
##   "night"; otherwise the player's TIME setting), map (MapLayout.MAPS id; "zarghun" if missing).
##
## Objective types (all take `text`; `at` is a Vector2 and `radius` metres around it):
##   insert    `count` fit squad members on the ground within `radius` of `at`
##   clear     no enemy left fighting at site `site`
##   evac      `count` wounded of group `group` treated at the aid station (land on the pad)
##   resupply  landed within `radius` of `at` with the cabin doors open for `hold` seconds
##   extract   every living member of the squad aboard, landed on the pad
##   rtb       landed on the pad (or at the mission's `home`)
##   pickup    every living member of group `group` aboard
##   rescue    ... and landed on the pad with them
## Key `csar`: {at, callsign, crew, wounded, hunters, from, bleed}: a downed helicopter and its crew
## (group "Crew") with insurgents hunting them (CsarSite).
## Key `medevac`: [{kind ("patrol"/"convoy"), at, group, callsign, unit, wounded, urgent, hunters,
## from, hot}]: units that radio a 9-line for their wounded (MedevacSite); `evac` objectives on the
## group count the ones delivered to the aid station. Kind "hot" is troops in contact; `hot` is its
## HotLz settings {roles, range, sniper, rpg_team, bearing, seed}.
## The Germany map's missions, with more keys and objective types, are in GermanyMissions.
## An objective with `optional: true` doesn't hold the mission up and can't fail it; it only
## counts in the debrief.

const PAD_RADIUS := 25.0
## Where REAPER 1-4 went down (mission Downed Bird).
const CSAR_CRASH := Vector2(650, -1650)
## Mission Golden Hour: the convoy hit on the Shahkot road, the patrol in contact west of Kotal.
const MEDEVAC_CONVOY := Vector2(-1800, -650)
const MEDEVAC_PATROL := Vector2(-1250, -1500)
## Mission Burning Sky (Gulf War): where the Black Hawk came down among the burning wells.
const BURGAN_CRASH := Vector2(2130, 2200)
## Mission Danger Close: SABRE 1-5 pinned down in the open east of the base.
const HOT_LZ := Vector2(1280, 515)


static func lz(name: String) -> Vector2:
	for z in MapLayout.ZARGHUN_LANDING_ZONES + GulfLayout.LANDING_ZONES:
		if z["name"] == name:
			return z["center"]
	push_error("no landing zone " + name)
	return Vector2.ZERO


static func site(name: String) -> Vector2:
	for s in MapLayout.ZARGHUN_SITES + GulfLayout.SITES:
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
		{
			"id": "golden_hour", "name": "Golden Hour", "kind": "Medevac",
			"briefing": "Two calls at once. A supply convoy hit a roadside bomb on the Shahkot road, 1.9 km west of the base: three hurt, two of them urgent. Up north, patrol GATOR 1-6 was ambushed west of Kotal and is still in contact with two wounded. Every casualty has a clock (on the HUD); the crew chief slows it down once they are aboard. Land by the green smoke, their buddies carry the wounded to you, then fly them to the aid station on the pad. You choose the order.",
			"squad": 0, "default_enemies": false, "sites": ["Kotal"], "par_time": 600.0,
			"medevac": [
				{"kind": "convoy", "at": MEDEVAC_CONVOY, "group": "Convoy", "callsign": "IRONHORSE 3-1", "unit": 4, "wounded": 3, "urgent": 2, "hunters": 0},
				{"kind": "patrol", "at": MEDEVAC_PATROL, "group": "Patrol", "callsign": "GATOR 1-6", "unit": 6, "wounded": 2, "urgent": 1, "hunters": 5, "from": 550.0},
			],
			"friendly_groups": [],
			"objectives": [
				{"type": "evac", "text": "Fly the convoy's wounded to the aid station", "group": "Convoy", "count": 2, "at": MEDEVAC_CONVOY},
				{"type": "evac", "text": "Fly GATOR 1-6's wounded to the aid station", "group": "Patrol", "count": 2, "at": MEDEVAC_PATROL},
				{"type": "evac", "text": "Bonus: save all three from the convoy", "group": "Convoy", "count": 3, "at": MapLayout.FOB, "optional": true},
			],
		},
		{
			"id": "danger_close", "name": "Danger Close", "kind": "Medevac",
			"briefing": "Hot LZ. Patrol SABRE 1-5 is pinned down in the open 1.4 km east of the base with three wounded, two of them urgent. The enemy line is dug in about 250 m north-east of them, a sniper has the LZ from the high ground and an RPG team is out there waiting for a helicopter to sit down. Shoot the enemy line up first or come in fast from the south-west. Your door gunners will keep their heads down while the wounded are loaded, but every second on the ground counts: the enemy push in, more come up, and the sniper and the RPG team zero in on you.",
			"squad": 0, "default_enemies": false, "sites": [], "par_time": 420.0,
			"medevac": [
				{"kind": "hot", "at": HOT_LZ, "group": "Sabre", "callsign": "SABRE 1-5", "unit": 6, "wounded": 3, "urgent": 2,
					"hot": {"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "machine_gunner"], "range": 250.0,
						"bearing": deg_to_rad(50.0), "sniper": true, "rpg_team": true, "seed": 515}},
			],
			"friendly_groups": [],
			"objectives": [
				{"type": "evac", "text": "Fly SABRE 1-5's wounded to the aid station", "group": "Sabre", "count": 2, "at": HOT_LZ},
				{"type": "evac", "text": "Bonus: save all three", "group": "Sabre", "count": 3, "at": MapLayout.FOB, "optional": true},
			],
		},
		{
			"id": "desert_sabre", "name": "Desert Sabre", "kind": "Gulf War: air assault", "map": "gulf",
			"briefing": "Kuwait, February 1991. The ground war has begun. An Iraqi battery, Battery 23, is dug in 1.5 km north-west of the base and shelling the breach. Fly the squad to LZ JACKAL, short of the gun pits, and put them down. Cover them while they take the guns. There is a BTR on the position and nowhere to hide on the gravel plain: stay low and keep moving.",
			"squad": 8, "default_enemies": false, "sites": ["Battery 23"], "par_time": 660.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ JACKAL", "at": lz("LZ JACKAL"), "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear Battery 23", "site": "Battery 23", "at": site("Battery 23")},
				{"type": "extract", "text": "Pick up the squad and return to base", "at": MapLayout.FOB},
			],
		},
		{
			"id": "highway_80", "name": "Highway 80", "kind": "Gulf War: deep air assault", "map": "gulf",
			"briefing": "The Iraqi army is pulling out of Kuwait City up Highway 80, and the police post on the Mutla Ridge commands the only way over. Follow the highway past Al Jahra to the wrecked convoy at the foot of the ridge, put the squad down at LZ MUSTANG and cover them while they climb to the post and take it. The post has a ZU-23 and a missile team: keep the ridge between you and them for as long as you can, and have flares ready.",
			"squad": 8, "default_enemies": false, "sites": ["Mutla Ridge"], "par_time": 1000.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ MUSTANG", "at": lz("LZ MUSTANG"), "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear the Mutla Ridge", "site": "Mutla Ridge", "at": site("Mutla Ridge")},
				{"type": "extract", "text": "Bring the squad home", "at": MapLayout.FOB},
			],
		},
		{
			"id": "burning_sky", "name": "Burning Sky", "kind": "Gulf War: combat search and rescue", "map": "gulf",
			"briefing": "The Iraqis have set the Burgan oil field on fire. REAPER 2-2 lost an engine in the smoke and is down among the burning wells, 3 km south-east of the base. The crew of four are alive, two of them hurt, and troops from the gathering centre are walking towards them. Use the smoke columns to find the field, stay out of the flames, look for violet smoke, land close and press PICK UP. Then fly them to the aid station on the pad.",
			"squad": 0, "default_enemies": false, "sites": ["Burgan"], "par_time": 540.0,
			"csar": {"at": BURGAN_CRASH, "callsign": "REAPER 2-2", "crew": 4, "wounded": 2, "hunters": 7, "from": 700.0, "bleed": 540.0},
			"friendly_groups": [],
			"objectives": [
				{"type": "pickup", "text": "Pick up the crew of REAPER 2-2", "group": "Crew", "at": BURGAN_CRASH},
				{"type": "rescue", "text": "Fly the crew to the aid station", "group": "Crew", "at": MapLayout.FOB},
			],
		},
	] + GermanyMissions.all()


## Missions and TRAINING lessons (TrainingDefs) alike.
static func find(id: String) -> Dictionary:
	for m in all() + TrainingDefs.all():
		if m["id"] == id:
			return m
	return {}

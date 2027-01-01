extends RefCounted
## Missions for the tests: each has the parts of a mission that none of the game's own (GermanyMissions) uses now,
## so what MissionLogic and MissionDirector can do stays checked. add() makes MissionDefs find them.

const CRASH := Vector2(1959, 5832)
const CONVOY := Vector2(-1340, 1238)
const PATROL := Vector2(2405, 2539)
const HOT := Vector2(1040, 213)


static func add() -> void:
	var hawk := GermanyBattle.lz("LZ HAWK")
	var falcon := GermanyBattle.lz("LZ FALCON")
	MissionDefs.extra = [
		{
			"id": "t_assault", "name": "Assault", "kind": "Test", "briefing": "", "squad": 8, "default_enemies": false, "par_time": 600.0,
			"objectives": [
				{"type": "insert", "text": "Insert the squad at LZ FALCON", "at": falcon, "radius": 90.0, "count": 6},
				{"type": "clear", "text": "Clear Haimbach", "site": "Haimbach", "at": GermanyBattle.SITES[0]["center"]},
				{"type": "extract", "text": "Pick up the squad and return to base", "at": MapLayout.FOB},
			],
		},
		{
			"id": "t_evac", "name": "Evacuation", "kind": "Test", "briefing": "", "squad": 0, "default_enemies": false, "par_time": 300.0,
			"friendly_groups": [
				{"name": "Patrol", "center": hawk + Vector2(25, 10), "roles": ["rifleman", "machine_gunner", "rifleman", "medic", "rifleman", "rifleman"], "wounded": 3, "bleed": 420.0},
			],
			"objectives": [
				{"type": "evac", "text": "Bring the wounded to the aid station", "group": "Patrol", "count": 2, "at": hawk},
				{"type": "evac", "text": "Bonus: save all three", "group": "Patrol", "count": 3, "at": MapLayout.FOB, "optional": true},
			],
		},
		{
			"id": "t_supply", "name": "Supply", "kind": "Test", "briefing": "", "squad": 0, "default_enemies": false, "par_time": 360.0,
			"objectives": [
				{"type": "resupply", "text": "Land and unload the supplies", "at": hawk, "radius": 60.0, "hold": 20.0},
				{"type": "rtb", "text": "Return to base", "at": MapLayout.FOB},
			],
		},
		{
			"id": "t_night", "name": "Night", "kind": "Test", "time": "night", "briefing": "", "squad": 8, "default_enemies": false, "par_time": 900.0,
			"objectives": [{"type": "rtb", "text": "Return to base", "at": MapLayout.FOB}],
		},
		{
			"id": "t_crash", "name": "Crash", "kind": "Test", "briefing": "", "squad": 0, "default_enemies": false, "par_time": 420.0,
			"csar": {"at": CRASH, "callsign": "REAPER 1-4", "crew": 4, "wounded": 2, "hunters": 7, "from": 850.0, "bleed": 420.0},
			"objectives": [
				{"type": "pickup", "text": "Pick up the crew of REAPER 1-4", "group": "Crew", "at": CRASH},
				{"type": "rescue", "text": "Fly the crew to the aid station", "group": "Crew", "at": MapLayout.FOB},
			],
		},
		{
			"id": "t_medevac", "name": "Medevac", "kind": "Test", "briefing": "", "squad": 0, "default_enemies": false, "par_time": 600.0,
			"medevac": [
				{"kind": "convoy", "at": CONVOY, "group": "Convoy", "callsign": "IRONHORSE 3-1", "unit": 4, "wounded": 3, "urgent": 2, "hunters": 0},
				{"kind": "patrol", "at": PATROL, "group": "Patrol", "callsign": "GATOR 1-6", "unit": 6, "wounded": 2, "urgent": 1, "hunters": 5, "from": 550.0},
			],
			"objectives": [
				{"type": "evac", "text": "Fly the convoy's wounded to the aid station", "group": "Convoy", "count": 2, "at": CONVOY},
				{"type": "evac", "text": "Fly GATOR 1-6's wounded to the aid station", "group": "Patrol", "count": 2, "at": PATROL},
				{"type": "evac", "text": "Bonus: save all three from the convoy", "group": "Convoy", "count": 3, "at": MapLayout.FOB, "optional": true},
			],
		},
		{
			"id": "t_hot", "name": "Hot landing zone", "kind": "Test", "briefing": "", "squad": 0, "default_enemies": false, "par_time": 420.0,
			"medevac": [
				{"kind": "hot", "at": HOT, "group": "Sabre", "callsign": "SABRE 1-5", "unit": 6, "wounded": 3, "urgent": 2,
					"hot": {"roles": ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "machine_gunner"], "range": 250.0,
						"bearing": deg_to_rad(50.0), "sniper": true, "rpg_team": true, "seed": 515}},
			],
			"objectives": [
				{"type": "evac", "text": "Fly SABRE 1-5's wounded to the aid station", "group": "Sabre", "count": 2, "at": HOT},
				{"type": "evac", "text": "Bonus: save all three", "group": "Sabre", "count": 3, "at": MapLayout.FOB, "optional": true},
			],
		},
	]

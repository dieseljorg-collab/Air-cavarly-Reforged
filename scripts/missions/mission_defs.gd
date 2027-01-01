class_name MissionDefs
extends RefCounted
## The missions, as plain data: what is on the map, who rides in the cabin, and the objectives in
## order. MissionLogic runs them; MissionDirector sets the world up from them. Places are world
## x/z (-Z is north), taken from MapLayout, so the same table can drive a Unity port.
##
## Mission keys:
##   id, name, kind (shown in the menu), briefing (text), squad (troops aboard at the start),
##   default_enemies (man the firing position 1.3 km north of the base), friendly_groups (teams on the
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
##   rtb       landed on the pad (or at the mission's `home`)
##   pickup    every living member of group `group` aboard
##   rescue    ... and landed on the pad with them
## Key `csar`: {at, callsign, crew, wounded, hunters, from, bleed}: a downed helicopter and its crew
## (group "Crew") with enemies hunting them (CsarSite).
## Key `medevac`: [{kind ("patrol"/"convoy"), at, group, callsign, unit, wounded, urgent, hunters,
## from, hot}]: units that radio a 9-line for their wounded (MedevacSite); `evac` objectives on the
## group count the ones delivered to the aid station. Kind "hot" is troops in contact; `hot` is its
## HotLz settings {roles, range, sniper, rpg_team, bearing, seed}.
## The missions themselves, with more keys and objective types, are in GermanyMissions.
## An objective with `optional: true` doesn't hold the mission up and can't fail it; it only
## counts in the debrief.

const PAD_RADIUS := 25.0


## Missions that are not in the game: what the tests fly (tests/sample_missions.gd).
static var extra: Array = []


static func all() -> Array:
	return GermanyMissions.all()


## Missions and TRAINING lessons (TrainingDefs) alike.
static func find(id: String) -> Dictionary:
	for m in all() + TrainingDefs.all() + extra:
		if m["id"] == id:
			return m
	return {}

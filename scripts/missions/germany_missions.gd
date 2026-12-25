class_name GermanyMissions
extends RefCounted
## The missions on the 1988 Germany map, as plain data like the rest of MissionDefs: reconnaissance
## (find Soviet units with the gunner's sight and call the artillery on them, ReconDirector) and night raids
## (special forces behind the border, RaidDirector).
##
## Mission keys on top of those in MissionDefs:
##   home      where the aircraft starts and comes back to (x/z); a small forward base is put there
##   aircraft  what the mission needs: "sight" (a gunner's sight) or "lift" (seats for the team). The player's
##             own pick is flown if it fits, else `stand_in`
##   zones     landing zones the map gets for this mission, [{name, center}]
##   recon     {area, radius, groups (ReconDirector.GROUPS ids), battery (x/z), he, guided}: `he` fire missions and
##             `guided` laser-guided rounds the battery has ready
##   raid      {target (RaidDirector.TARGETS id), at, pickup (x/z), dawn (s after the start)}
## Objective types on top of MissionLogic's older ones:
##   spot      `count` groups identified with the sight
##   strike    `count` groups destroyed
##   unseen    (optional) the enemy never saw the aircraft before the last group was hit
##   sabotage  the team has done its job at the target
##   exfil     every living member of the team aboard before dawn
##   unheard   (optional) no alarm before the job was done

## West of the border at Rasdorf, and at Tann further south.
const RASDORF := Vector2(17658, -19435)
const TANN := Vector2(26319, -10628)
## Landing zones of the raids, each out of sight of its target.
const OWL := Vector2(27294, -21981)
const FOX := Vector2(27722, -22525)
const BADGER := Vector2(28904, -17553)
const LYNX := Vector2(30219, -17195)


static func all() -> Array:
	return [
		{
			"id": "eyes_border", "name": "Eyes on the Border", "kind": "Germany 1988: reconnaissance", "map": "germany",
			"briefing": "Soviet artillery is getting ready across the border east of Geisa. Our microphones know roughly where, not exactly. Sneak in below the hilltops, look with the gunner's SIGHT from a ridge 1.5 to 3 km away and hold the crosshair on a vehicle until it is identified. Then press ARTY and keep the sight on the target while our 155 mm guns fire. Stay low: Shilkas guard them, and if they see you they move.",
			"squad": 0, "default_enemies": false, "par_time": 900.0, "home": RASDORF, "aircraft": "sight", "stand_in": "bo105",
			"recon": {"area": Vector2(23400, -21500), "radius": 1900.0, "groups": ["grad", "guns", "depot"], "guards": 2,
				"battery": Vector2(16600, -18200), "he": 6, "guided": 3},
			"objectives": [
				{"type": "spot", "text": "Find the Soviet batteries", "count": 3},
				{"type": "strike", "text": "Destroy them with artillery", "count": 3},
				{"type": "unseen", "text": "Bonus: stay unseen", "optional": true},
				{"type": "rtb", "text": "Fly home to Rasdorf", "at": RASDORF},
			],
		},
		{
			"id": "tank_hunt", "name": "Tank Hunt", "kind": "Germany 1988: reconnaissance", "map": "germany",
			"briefing": "A Soviet tank regiment is hiding in the hills around Kranlucken, 8 km north of Tann. Find its command post and two of its platoons. Ordinary shells only scratch a tank, so the guns have laser-guided Copperhead rounds: put the crosshair on a tank, press ARTY and hold the laser on it until the round hits, about half a minute. Stay behind the ridges between shots.",
			"squad": 0, "default_enemies": false, "par_time": 1080.0, "home": TANN, "aircraft": "sight", "stand_in": "bo105",
			"recon": {"area": Vector2(25500, -19400), "radius": 1800.0, "groups": ["hq", "tanks", "bmps"], "guards": 2,
				"battery": Vector2(22600, -8200), "he": 3, "guided": 12},
			"objectives": [
				{"type": "spot", "text": "Find the regiment's units", "count": 3},
				{"type": "strike", "text": "Destroy them", "count": 3},
				{"type": "unseen", "text": "Bonus: stay unseen", "optional": true},
				{"type": "rtb", "text": "Fly home to Tann", "at": TANN},
			],
		},
		{
			"id": "scud_hunters", "name": "Scud Hunters", "kind": "Germany 1988: night raid", "map": "germany", "time": "night",
			"briefing": "Two Scud launchers stand in a field near Otzbach, 7 km behind the border. Fly a special forces team there in the dark with your night vision goggles, below the hilltops and without lights, and put it down at LZ OWL. It walks the last 750 m, sets charges and goes on to LZ FOX. Stay out of earshot, then land there and press PICK UP. Everybody has to be aboard before dawn.",
			"squad": 8, "default_enemies": false, "par_time": 960.0, "home": RASDORF, "aircraft": "lift", "stand_in": "uh60",
			"zones": [{"name": "LZ OWL", "center": OWL}, {"name": "LZ FOX", "center": FOX}],
			"raid": {"target": "scud", "at": Vector2(28022, -21810), "pickup": FOX, "dawn": 1320.0},
			"objectives": [
				{"type": "insert", "text": "Put the team down at LZ OWL", "at": OWL, "radius": 110.0, "count": 6},
				{"type": "sabotage", "text": "The team blows up the launchers"},
				{"type": "exfil", "text": "Pick the team up at LZ FOX", "at": FOX},
				{"type": "extract", "text": "Fly the team home to Rasdorf", "at": RASDORF},
				{"type": "unheard", "text": "Bonus: no alarm before that", "optional": true},
			],
		},
		{
			"id": "stolen_maps", "name": "Stolen Maps", "kind": "Germany 1988: night raid", "map": "germany", "time": "night",
			"briefing": "A Soviet division runs its attack from a hilltop north-east of Tann, 330 m up. A special forces team is to photograph the maps in the command post and get out again. Take it to LZ BADGER at the foot of the hill in the dark and without lights. It climbs up, does its work and comes down the other side to LZ LYNX. They will be after it, so be there in time. It must be over before dawn.",
			"squad": 8, "default_enemies": false, "par_time": 900.0, "home": TANN, "aircraft": "lift", "stand_in": "uh60",
			"zones": [{"name": "LZ BADGER", "center": BADGER}, {"name": "LZ LYNX", "center": LYNX}],
			"raid": {"target": "hq", "at": Vector2(29418, -17169), "pickup": LYNX, "dawn": 1260.0},
			"objectives": [
				{"type": "insert", "text": "Put the team down at LZ BADGER", "at": BADGER, "radius": 110.0, "count": 6},
				{"type": "sabotage", "text": "The team photographs the maps"},
				{"type": "exfil", "text": "Pick the team up at LZ LYNX", "at": LYNX},
				{"type": "extract", "text": "Fly the team home to Tann", "at": TANN},
				{"type": "unheard", "text": "Bonus: no alarm before that", "optional": true},
			],
		},
	]

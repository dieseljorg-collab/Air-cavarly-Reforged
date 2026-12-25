class_name MissionLogic
extends RefCounted
## Runs one mission from MissionDefs: works through its objectives in order, decides success or
## failure, and keeps the numbers for the debrief. Plain logic, no nodes, so it ports to Unity
## as a plain class. Everything it knows about the game comes through `world`, which must provide:
##   heli_position() -> Vector3, heli_landed() -> bool, heli_lost() -> bool, doors_open() -> bool,
##   fit_near(group, at: Vector2, radius) -> int   (fit members on the ground there)
##   group_status(group) -> {fit, wounded, dead, aboard, on_ground}   (on_ground: living, incl. wounded)
##   enemies_left(site) -> int, flag_progress(site) -> float (0..1, 1 = the coalition flag is up),
##   enemies_killed() -> int, treated(group) -> int,
##   aircraft_damage() -> float (0 = untouched, 1 = destroyed)
## The training objectives (TrainingDefs) also ask, only while one of them is active:
##   heli_engine_ready() -> bool, heli_agl() -> float (m above the ground),
##   heli_velocity() -> Vector3 (m/s, world), heli_heading() -> float (degrees, 0 = north),
##   auto_hover_on() -> bool, range_down() -> int (gunnery targets knocked down)
## The reconnaissance objectives (GermanyMissions): recon_found() -> int, recon_destroyed() -> int,
##   recon_seen() -> bool, recon_next() -> Vector2 (where to fly next, INF = nowhere)
## The raids: raid_go() (the team is down), raid_progress() -> float (0..1), raid_note() -> String,
##   raid_alarm() -> bool, raid_daylight() -> bool

enum Result { RUNNING, SUCCESS, FAILED }
const STATE_NAMES := ["pending", "active", "done", "failed"]
enum ObjState { PENDING, ACTIVE, DONE, FAILED }

var def: Dictionary
var objectives: Array = []       # copies of the definitions plus {state, progress, note}
var current := 0                 # index of the first required objective not done yet
var result := Result.RUNNING
var fail_reason := ""
var time := 0.0
var _events: Array[String] = []  # radio messages for the HUD
## Training: the fastest sink in the last few metres before the wheels touched (m/s), and
## whether the aircraft was off the ground (a landing needs a lift-off first).
var touchdown_sink := 0.0
var _was_airborne := false
var _sink_low := 0.0
var _last_heading := INF


func _init(mission: Dictionary) -> void:
	def = mission
	for o in mission["objectives"]:
		var c: Dictionary = o.duplicate(true)
		c["state"] = ObjState.PENDING
		c["progress"] = 0.0      # 0..1, for the HUD
		c["held"] = 0.0
		c["note"] = ""
		objectives.append(c)
	_activate_next()


func update(dt: float, world) -> void:
	if result != Result.RUNNING:
		return
	time += dt
	if world.heli_lost():
		_fail("The aircraft was lost.")
		return
	if def.has("raid") and world.raid_daylight() and objectives.any(func(x: Dictionary) -> bool: return x["type"] == "exfil" and x["state"] != ObjState.DONE):
		_fail("Daylight caught the team behind the border.")
		return
	if def.get("training", false):
		_track_touchdown(world)
	for o in objectives:
		if o["state"] == ObjState.ACTIVE or (o.get("optional", false) and o["state"] == ObjState.PENDING):
			_check(o, dt, world)
	while current < objectives.size() and (objectives[current]["state"] == ObjState.DONE or objectives[current].get("optional", false)):
		current += 1
		_activate_next()
	if result == Result.RUNNING and _required_done():
		result = Result.SUCCESS
		# optional objectives still open are missed
		for o in objectives:
			if o["state"] != ObjState.DONE:
				o["state"] = ObjState.FAILED
		_events.append("MISSION COMPLETE")


func _required_done() -> bool:
	for o in objectives:
		if not o.get("optional", false) and o["state"] != ObjState.DONE:
			return false
	return true


func _activate_next() -> void:
	while current < objectives.size():
		var o: Dictionary = objectives[current]
		if o.get("optional", false):
			current += 1
			continue
		if o["state"] == ObjState.PENDING:
			o["state"] = ObjState.ACTIVE
			_events.append("NEW OBJECTIVE: " + String(o["text"]).to_upper())
		return


func _check(o: Dictionary, dt: float, world) -> void:
	var optional: bool = o.get("optional", false)
	var done := false
	var lost := ""
	match o["type"]:
		"insert":
			var n: int = world.fit_near("squad", o["at"], o["radius"])
			var need: int = o["count"]
			var st: Dictionary = world.group_status("squad")
			need = mini(need, int(st["fit"]))
			o["progress"] = clampf(float(n) / maxf(1.0, float(o["count"])), 0.0, 1.0)
			o["note"] = "%d / %d on the ground" % [n, need]
			done = need > 0 and n >= need
			if int(st["fit"]) == 0:
				lost = "The squad was wiped out before reaching the LZ."
		"clear":
			var left: int = world.enemies_left(o["site"])
			if not o.has("_start"):
				o["_start"] = maxi(left, 1)
			# taken only once a soldier has run the coalition flag up in the middle
			var flag: float = world.flag_progress(o["site"])
			if left > 0:
				o["note"] = "%d enemies left" % left
			else:
				o["note"] = "clear: get the squad to the flagpole (%d%%)" % int(flag * 100.0) if flag < 1.0 else "flag raised"
			o["progress"] = 0.8 * (1.0 - clampf(float(left) / float(o["_start"]), 0.0, 1.0)) + 0.2 * flag
			done = left == 0 and flag >= 1.0
		"evac":
			var t: int = world.treated(o["group"])
			var st2: Dictionary = world.group_status(o["group"])
			var need2: int = o["count"]
			o["progress"] = clampf(float(t) / float(need2), 0.0, 1.0)
			o["note"] = "%d / %d treated, %d still wounded" % [t, need2, st2["wounded"]]
			done = t >= need2
			if t + int(st2["wounded"]) < need2:
				lost = "Too many of the wounded died before reaching the aid station."
		"resupply":
			var p: Vector3 = world.heli_position()
			var at: Vector2 = o["at"]
			var near := Vector2(p.x, p.z).distance_to(at) <= float(o["radius"])
			if near and world.heli_landed() and world.doors_open():
				o["held"] = float(o["held"]) + dt
				o["note"] = "unloading %d%%" % int(100.0 * o["held"] / float(o["hold"]))
			elif near and world.heli_landed():
				o["note"] = "open the cabin doors to unload"
			else:
				o["note"] = "%d%% unloaded" % int(100.0 * o["held"] / float(o["hold"])) if o["held"] > 0.0 else ""
			o["progress"] = clampf(float(o["held"]) / float(o["hold"]), 0.0, 1.0)
			done = o["held"] >= float(o["hold"])
		"extract":
			var st3: Dictionary = world.group_status("squad")
			var on_pad := _on_pad(world)
			o["note"] = "%d aboard, %d still on the ground" % [st3["aboard"], st3["on_ground"]]
			done = on_pad and int(st3["on_ground"]) == 0 and int(st3["aboard"]) > 0
			if int(st3["aboard"]) + int(st3["on_ground"]) == 0:
				lost = "Nobody from the squad made it."
		"pickup":
			# a group on the ground (a downed crew) all aboard
			var st4: Dictionary = world.group_status(o["group"])
			o["note"] = "%d aboard, %d to pick up" % [st4["aboard"], st4["on_ground"]]
			var tot := int(st4["aboard"]) + int(st4["on_ground"])
			o["progress"] = float(st4["aboard"]) / maxf(1.0, float(tot))
			done = int(st4["on_ground"]) == 0 and int(st4["aboard"]) > 0
			if tot == 0:
				lost = "Nobody from the crew made it."
		"rescue":
			# ... and flown to the pad
			var st5: Dictionary = world.group_status(o["group"])
			o["note"] = "land on the pad"
			done = _on_pad(world) and int(st5["aboard"]) > 0 and int(st5["on_ground"]) == 0
			if int(st5["aboard"]) + int(st5["on_ground"]) == 0 and not o.has("_home"):
				lost = "Nobody from the crew made it."
		"rtb":
			done = _on_pad(world)
			o["note"] = "land on the pad"
		"spot", "strike":
			var n2: int = world.recon_found() if o["type"] == "spot" else world.recon_destroyed()
			o["progress"] = clampf(float(n2) / float(o["count"]), 0.0, 1.0)
			o["note"] = "%d / %d %s" % [n2, int(o["count"]), "found" if o["type"] == "spot" else "destroyed"]
			var to: Vector2 = world.recon_next()
			if to != Vector2.INF:
				o["at"] = to
			done = n2 >= int(o["count"])
		"unseen":
			# decided once the last unit is hit: on the way home it no longer matters
			if objectives.all(func(x: Dictionary) -> bool: return x["type"] != "strike" or x["state"] == ObjState.DONE):
				done = true
			elif world.recon_seen():
				lost = "seen"
		"sabotage":
			world.raid_go()
			var st6: Dictionary = world.group_status("squad")
			o["progress"] = world.raid_progress()
			o["note"] = world.raid_note()
			done = float(o["progress"]) >= 1.0
			if int(st6["aboard"]) + int(st6["on_ground"]) == 0:
				lost = "The team was wiped out."
		"exfil":
			var st7: Dictionary = world.group_status("squad")
			o["note"] = "%d aboard, %d to pick up" % [st7["aboard"], st7["on_ground"]]
			var all_of := int(st7["aboard"]) + int(st7["on_ground"])
			o["progress"] = float(st7["aboard"]) / maxf(1.0, float(all_of))
			done = int(st7["on_ground"]) == 0 and all_of > 0
			if all_of == 0:
				lost = "The team was wiped out."
		"unheard":
			if objectives.all(func(x: Dictionary) -> bool: return x["type"] != "sabotage" or x["state"] == ObjState.DONE):
				done = true
			elif world.raid_alarm():
				lost = "heard"
		"engine":
			done = world.heli_engine_ready()
			o["note"] = "" if done else "rotor coming up to speed..."
		"climb":
			var agl: float = world.heli_agl()
			o["progress"] = clampf(agl / float(o["alt"]), 0.0, 1.0)
			o["note"] = "%d m" % int(agl)
			done = agl >= float(o["alt"]) and not world.heli_landed()
		"hover":
			var why := _hover_fault(o, world)
			if why == "":
				o["held"] = float(o["held"]) + dt
				o["note"] = "steady... %d / %d s" % [int(o["held"]), int(o["hold"])]
			else:
				o["held"] = maxf(0.0, float(o["held"]) - dt * 2.0)
				o["note"] = why
			o["progress"] = clampf(float(o["held"]) / float(o["hold"]), 0.0, 1.0)
			done = o["held"] >= float(o["hold"])
		"turn":
			var hd: float = world.heli_heading()
			var ok := _hover_fault({"min": 1.0, "max": o.get("max", 12.0), "speed": o.get("speed", 3.0)}, world)
			if ok == "" and _last_heading != INF:
				o["held"] = float(o["held"]) + absf(wrapf(hd - _last_heading, -180.0, 180.0))
			_last_heading = hd
			o["note"] = ok if ok != "" else "%d / %d\u00b0" % [int(o["held"]), int(o["degrees"])]
			o["progress"] = clampf(float(o["held"]) / float(o["degrees"]), 0.0, 1.0)
			done = o["held"] >= float(o["degrees"])
		"speed":
			var v: Vector3 = world.heli_velocity()
			var kt := Vector2(v.x, v.z).length() * 1.943844
			if kt >= float(o["kt"]) and not world.heli_landed():
				o["held"] = float(o["held"]) + dt
			else:
				o["held"] = 0.0
			o["note"] = "%d kt" % int(kt)
			o["progress"] = clampf(maxf(kt / float(o["kt"]) * 0.5, float(o["held"]) / float(o["hold"])), 0.0, 1.0)
			done = o["held"] >= float(o["hold"])
		"fly_to":
			var p2: Vector3 = world.heli_position()
			done = Vector2(p2.x, p2.z).distance_to(o["at"]) <= float(o["radius"])
		"land":
			var p3: Vector3 = world.heli_position()
			var inside := Vector2(p3.x, p3.z).distance_to(o["at"]) <= float(o["radius"])
			if world.heli_landed() and not o.get("_seen_air", false):
				o["note"] = "lift off first" if not inside else "lift off, then land again"
			elif world.heli_landed() and inside:
				if touchdown_sink <= float(o["sink"]):
					done = true
				elif not o.get("optional", false):
					o["note"] = "hard landing (%.1f m/s): lift off and try again" % touchdown_sink
				o["_seen_air"] = false
			elif world.heli_landed():
				o["note"] = "outside the landing zone: lift off and try again"
				o["_seen_air"] = false
			else:
				o["_seen_air"] = true
				o["note"] = "sinking %.1f m/s" % maxf(0.0, -world.heli_velocity().y) if world.heli_agl() < 15.0 else ""
		"range":
			var down: int = world.range_down()
			o["progress"] = clampf(float(down) / float(o["count"]), 0.0, 1.0)
			o["note"] = "%d / %d down" % [down, int(o["count"])]
			done = down >= int(o["count"])
	if done:
		o["state"] = ObjState.DONE
		o["progress"] = 1.0
		o["done_at"] = time
		_events.append(("BONUS DONE: " if optional else "OBJECTIVE COMPLETE: ") + String(o["text"]).to_upper())
	elif lost != "":
		o["state"] = ObjState.FAILED
		if not optional:
			_fail(lost)


## Why the aircraft isn't in a good hover for `o` right now ("" = it is).
func _hover_fault(o: Dictionary, world) -> String:
	if world.auto_hover_on():
		return "turn AUTO HOVER off: fly it yourself"
	if world.heli_landed():
		return "lift off"
	var agl: float = world.heli_agl()
	var v: Vector3 = world.heli_velocity()
	if agl < float(o.get("min", 1.0)):
		return "a little higher"
	if agl > float(o.get("max", 10.0)):
		return "too high: come down to %d m" % int(o.get("max", 10.0))
	if Vector2(v.x, v.z).length() > float(o.get("speed", 2.0)):
		return "drifting: tilt against it, gently"
	if o.has("at") and o.has("radius"):
		var p: Vector3 = world.heli_position()
		if Vector2(p.x, p.z).distance_to(o["at"]) > float(o["radius"]):
			return "move back over the pad"
	return ""


## How hard the last touchdown was: the fastest sink while within 3 m of the ground (reset each
## time the aircraft climbs away).
func _track_touchdown(world) -> void:
	var landed: bool = world.heli_landed()
	var agl: float = world.heli_agl()
	if landed:
		if _was_airborne:
			touchdown_sink = _sink_low
		_was_airborne = false
		return
	if agl > 3.0:
		_sink_low = 0.0
	elif agl > 0.05 or not _was_airborne:
		_sink_low = maxf(_sink_low, -world.heli_velocity().y)
	_was_airborne = _was_airborne or agl > 0.3


func _on_pad(world) -> bool:
	var p: Vector3 = world.heli_position()
	return world.heli_landed() and Vector2(p.x, p.z).distance_to(def.get("home", MapLayout.FOB)) <= MissionDefs.PAD_RADIUS


func _fail(reason: String) -> void:
	result = Result.FAILED
	fail_reason = reason
	for o in objectives:
		if o["state"] != ObjState.DONE:
			o["state"] = ObjState.FAILED
	_events.append("MISSION FAILED")


## End it now (the pilot gave up).
func abort() -> void:
	if result == Result.RUNNING:
		_fail("Mission aborted.")


## The objective the pilot should be flying to, or {} when there is none.
func active() -> Dictionary:
	if current < objectives.size():
		return objectives[current]
	return {}


func pop_events() -> Array[String]:
	var e := _events
	_events = []
	return e


## The numbers for the debrief: score, a 1-3 star rating and the lines to show.
func debrief(world) -> Dictionary:
	var sq: Dictionary = world.group_status("squad")
	var kia := int(sq["dead"])
	var wia := int(sq["wounded"])
	for g in def.get("friendly_groups", []) + def.get("medevac", []):
		var st: Dictionary = world.group_status(g.get("name", g.get("group", "")))
		kia += int(st["dead"])
	var killed: int = world.enemies_killed()
	var dmg: float = world.aircraft_damage()
	var done := 0
	var bonus := 0
	for o in objectives:
		if o["state"] == ObjState.DONE:
			if o.get("optional", false):
				bonus += 1
			else:
				done += 1
	var score := done * 1000 + bonus * 500 + killed * 25 - kia * 200 - wia * 50 - int(dmg * 400.0)
	var par: float = def.get("par_time", 600.0)
	if result == Result.SUCCESS:
		score += int(maxf(0.0, par - time) * 2.0)
	score = maxi(score, 0)
	var stars := 0
	if result == Result.SUCCESS:
		stars = 1
		if kia == 0 and dmg < 0.5:
			stars = 2
		if kia == 0 and wia == 0 and time <= par and dmg < 0.25:
			stars = 3
	return {
		"result": result, "reason": fail_reason, "time": time, "score": score, "stars": stars,
		"friendly_kia": kia, "squad_wia": wia, "enemies_killed": killed, "damage": dmg,
		"objectives": objectives,
	}

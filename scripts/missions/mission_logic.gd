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
	if done:
		o["state"] = ObjState.DONE
		o["progress"] = 1.0
		o["done_at"] = time
		_events.append(("BONUS DONE: " if optional else "OBJECTIVE COMPLETE: ") + String(o["text"]).to_upper())
	elif lost != "":
		o["state"] = ObjState.FAILED
		if not optional:
			_fail(lost)


func _on_pad(world) -> bool:
	var p: Vector3 = world.heli_position()
	return world.heli_landed() and Vector2(p.x, p.z).distance_to(MapLayout.FOB) <= MissionDefs.PAD_RADIUS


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

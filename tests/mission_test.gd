extends SceneTree
## Headless check of the missions: godot --headless --path . --script res://tests/mission_test.gd
## The missions are tests/sample_missions.gd. First MissionLogic alone against a fake world, then two missions in the real battlefield:
## picking up a patrol's wounded at LZ HAWK for the aid station, and the insert of an air assault.

const DT := 1.0 / 60.0

var fails := 0


class FakeWorld:
	var pos := Vector3.ZERO
	var landed := false
	var lost := false
	var doors := false
	var squad := {"fit": 8, "wounded": 0, "dead": 0, "aboard": 8, "on_ground": 0}
	var near := 0
	var left := 5
	var flag := 0.0
	func heli_position() -> Vector3: return pos
	func heli_landed() -> bool: return landed
	func heli_lost() -> bool: return lost
	func doors_open() -> bool: return doors
	func fit_near(_g: String, _at: Vector2, _r: float) -> int: return near
	func group_status(_g: String) -> Dictionary: return squad
	func enemies_left(_s: String) -> int: return left
	func flag_progress(_s: String) -> float: return flag
	func enemies_killed() -> int: return 5 - left
	func treated(_g: String) -> int: return 0
	func aircraft_damage() -> float: return 0.1


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	preload("res://tests/sample_missions.gd").add()
	await process_frame
	_logic_tests()
	await _evacuation()
	await _insert()
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _logic_tests() -> void:
	# An air assault against the fake world
	var w := FakeWorld.new()
	var m := MissionLogic.new(MissionDefs.find("t_assault"))
	m.update(DT, w)
	_check("first objective active", m.active()["type"] == "insert")
	w.near = 7
	w.squad = {"fit": 8, "wounded": 0, "dead": 0, "aboard": 1, "on_ground": 7}
	m.update(DT, w)
	_check("insert done, clear active", m.active()["type"] == "clear")
	w.left = 0
	m.update(DT, w)
	_check("no defenders left but no flag yet: still clearing", m.active()["type"] == "clear")
	w.flag = 1.0
	m.update(DT, w)
	_check("flag raised: clear done, extract active", m.active()["type"] == "extract")
	w.landed = true
	w.pos = Vector3(640, 0, -300)
	w.squad = {"fit": 7, "wounded": 1, "dead": 0, "aboard": 8, "on_ground": 0}
	m.update(DT, w)
	_check("not on the pad yet: still running", m.result == MissionLogic.Result.RUNNING)
	w.pos = Vector3(3, 0, 2)
	m.update(DT, w)
	_check("extract on the pad: success", m.result == MissionLogic.Result.SUCCESS)
	var d := m.debrief(w)
	_check("debrief: 2 stars with a wounded soldier (got %d), score %d" % [d["stars"], d["score"]], d["stars"] == 2 and d["score"] > 3000)

	# losing the aircraft fails it
	var w2 := FakeWorld.new()
	var m2 := MissionLogic.new(MissionDefs.find("t_assault"))
	w2.lost = true
	m2.update(DT, w2)
	_check("aircraft lost: failed", m2.result == MissionLogic.Result.FAILED and m2.fail_reason != "")

	# resupply needs the doors open, landed, for the full hold
	var w3 := FakeWorld.new()
	var m3 := MissionLogic.new(MissionDefs.find("t_supply"))
	var lz: Vector2 = GermanyBattle.lz("LZ HAWK")
	w3.pos = Vector3(lz.x + 10, 0, lz.y)
	w3.landed = true
	for i in int(25.0 / DT):
		m3.update(DT, w3)
	_check("doors shut: nothing unloaded", m3.active()["type"] == "resupply" and m3.active()["held"] == 0.0)
	w3.doors = true
	for i in int(21.0 / DT):
		m3.update(DT, w3)
	_check("unloaded after 20 s with the doors open", m3.active()["type"] == "rtb")


## An evacuation in the real battlefield (flat ground, no terrain).
func _evacuation() -> void:
	MissionDirector.selected = "t_evac"
	var parts := await _world()
	var heli: Helicopter = parts[0]
	var battle: Battlefield = parts[1]
	var dir: MissionDirector = parts[2]
	var patrol: Array = battle.soldiers.filter(func(s): return battle.group_of.get(s.id, "") == "Patrol")
	_check("nobody in the cabin at the start", battle.aboard() == 0)
	_check("patrol of 6 on the ground, 3 wounded", patrol.size() == 6 and patrol.filter(func(s): return s.state == SoldierBrain.State.WOUNDED).size() == 3)
	_check("wounded bleed for 7 minutes", is_equal_approx(patrol[0].bleed, 420.0))
	var start: Vector3 = patrol[1].pos
	_run(heli, battle, dir, 20.0)
	_check("the patrol holds its position (moved %.1f m)" % patrol[1].pos.distance_to(start), patrol[1].pos.distance_to(start) < 3.0)

	var lz: Vector2 = GermanyBattle.lz("LZ HAWK")
	heli.fm.reset(Vector3(lz.x, 0, lz.y))
	_run(heli, battle, dir, 0.5)
	battle.request_drop()
	_run(heli, battle, dir, 60.0)
	_check("all 6 aboard (aboard %d)" % battle.aboard(), battle.aboard() == 6)
	_check("nobody holds a post once aboard", patrol.all(func(s): return not s.holds_post))
	var seats := {}
	for s in patrol:
		seats[battle._seat_of.get(s.id, -1)] = true
	_check("each has a seat of their own", seats.size() == 6 and not seats.has(-1))
	_check("mission still running", dir.logic.result == MissionLogic.Result.RUNNING)

	heli.fm.reset(Vector3.ZERO)
	_run(heli, battle, dir, 1.0)
	_check("3 wounded treated at the pad (%d)" % dir.treated("Patrol"), dir.treated("Patrol") == 3)
	_check("mission complete", dir.logic.result == MissionLogic.Result.SUCCESS)
	_check("bonus objective done too", dir.logic.objectives[1]["state"] == MissionLogic.ObjState.DONE)
	var d := dir.logic.debrief(dir)
	print("      debrief: ", d["score"], " points, ", d["stars"], " stars, ", MenuCanvas.clock(d["time"]))
	_check("no friendly killed", d["friendly_kia"] == 0)
	parts[3].queue_free()
	await process_frame


func _insert() -> void:
	MissionDirector.selected = "t_assault"
	var parts := await _world()
	var heli: Helicopter = parts[0]
	var battle: Battlefield = parts[1]
	var dir: MissionDirector = parts[2]
	_check("8 aboard", battle.aboard() == 8)
	_check("no defenders at the training position", battle._enemies_left(0) == 0)
	var lz: Vector2 = GermanyBattle.lz("LZ FALCON")
	heli.fm.reset(Vector3(lz.x, 0, lz.y))
	_run(heli, battle, dir, 0.5)
	battle.request_drop()
	_run(heli, battle, dir, 10.0)
	_check("insert done, now: %s" % dir.logic.active().get("text", "?"), dir.logic.active().get("type", "") == "clear")
	parts[3].queue_free()
	await process_frame
	MissionDirector.selected = ""


func _world() -> Array:
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.sites = MapLayout.SITES.duplicate(true)
	MissionDirector.configure_battle(battle)
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	var layer := CanvasLayer.new()
	world.add_child(layer)
	var dir := MissionDirector.new()
	world.add_child(dir)
	dir.setup(heli, battle, null, layer)
	for n in [heli, battle, dir]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame
	return [heli, battle, dir, world]


func _run(heli: Helicopter, battle: Battlefield, dir: MissionDirector, seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		dir._physics_process(DT)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1

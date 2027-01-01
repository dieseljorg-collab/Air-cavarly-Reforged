extends SceneTree
## CSAR: godot --headless --path . --script res://tests/csar_test.gd
## 1. Random spots for a crash are open ground 1.6-3.5 km out, clear of enemy positions.
## 2. Free flight: a crash puts a wreck, a crew of 4 (some wounded) and insurgent hunters on the
##    map with a MAYDAY; the crew pop violet smoke when the aircraft comes near; PICK UP next to
##    them brings them all aboard ("CREW ABOARD"); landing on the pad completes the rescue and
##    the next event is scheduled.
## 3. Left alone, the hunters reach the crash site.
## 4. Mission Downed Bird: pickup and rescue objectives in MissionLogic.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var csar: CsarDirector


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		csar._physics_process(DT)
		if csar.site:
			csar.site._physics_process(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _main() -> void:
	preload("res://tests/sample_missions.gd").add()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	csar = world.get_node("CSAR")
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), csar, world.get_node("RadioCalls")]:
		n.set_process(false)
		n.set_physics_process(false)
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))

	# 1. spots
	var ok := true
	for i in 25:
		var p := csar.pick_spot()
		var d := p.distance_to(MapLayout.FOB)
		var near := INF
		for s in MapLayout.SITES:
			near = minf(near, (s["center"] as Vector2).distance_to(p))
		if d < CsarDirector.RANGE.x - 1.0 or d > CsarDirector.RANGE.y + 1.0 or near < CsarDirector.CLEAR_OF_SITES:
			ok = false
			print("  bad spot ", p, " d ", d, " near ", near)
	_check("25 random crash spots are 1.6-3.5 km out and clear of enemy positions", ok)
	_check("the first crash is scheduled in %d s" % int(csar.next_t), csar.next_t >= CsarDirector.FIRST.x and csar.next_t <= CsarDirector.FIRST.y)

	# 2. a crash in free flight
	var at := Vector2(1700, 1200)
	var site := csar.start_event(at)
	var mayday := ""
	for s in said:
		if s.contains("MAYDAY"):
			mayday = s
	print("  " + mayday)
	_check("MAYDAY on the radio with where and how many", mayday.contains("CREW DOWN") and mayday.contains("KM"))
	var hurt := 0
	for s in site.crew:
		if s.wounded:
			hurt += 1
	_check("crew of %d by the wreck, %d wounded" % [site.crew.size(), hurt], site.crew.size() == 4 and hurt >= 1)
	_check("insurgents hunting them (%d, nearest %d m)" % [site.hunters.size(), int(_nearest_hunter(site))],
		site.hunters.size() >= 4 and _nearest_hunter(site) > 400.0)
	_check("the wreck is there", site.get_node_or_null("Wreck") != null)
	_check("the HUD shows the crash site", site.hud_marks().size() == 1)

	# fly in: smoke
	said.clear()
	heli.fm.reset(site.at + Vector3(0, 60, 600))
	heli.fm.on_ground = false
	heli.global_position = heli.fm.pos
	csar.site._physics_process(DT)
	var violet := false
	for s in said:
		violet = violet or s.contains("WE SEE YOU")
	var smokes := 0
	for n in csar.get_children():
		if n is SmokeMarker:
			smokes += 1
	_check("the crew pop violet smoke when the aircraft comes near", violet and smokes >= 1)

	# land next to them, PICK UP
	said.clear()
	var land := site.at + Vector3(30, 0, 25)
	land.y = battle.ground_y(land)
	heli.fm.reset(land)
	_run(0.5)
	var t := _run(120.0, func() -> bool:
		for s in site.crew:
			if not s.is_dead() and s.state != SoldierBrain.State.RIDING:
				return false
		return true)
	var aboard := 0
	for s in site.crew:
		if s.state == SoldierBrain.State.RIDING:
			aboard += 1
	_check("landed close, the crew run over and board with the squad still aboard: %.0f s (%d)" % [t, aboard], aboard >= 3 and battle.fit_aboard() >= 8)
	var ab := false
	for s in said:
		ab = ab or s.contains("CREW ABOARD")
	_check("CREW ABOARD on the radio", ab)
	_check("the HUD mark goes once they are aboard", site.hud_marks().is_empty())
	# home
	said.clear()
	heli.fm.reset(Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y))
	_run(1.0)
	_check("landing on the pad completes the rescue (%d home)" % site.rescued, site.done and site.rescued == aboard)
	var home := false
	for s in said:
		home = home or s.contains("RESCUED")
	_check("RESCUED on the radio", home)
	var off := true
	for s in site.crew:
		off = off and s.state != SoldierBrain.State.RIDING
	_check("the crew are out of the cabin", off and battle.aboard() == 8)
	_check("the next crash is scheduled (%d s)" % int(csar.next_t), csar.next_t >= CsarDirector.NEXT.x)

	# 3. left alone, the hunters get there, or close enough that the crew have to fight them off (the crew
	# win that in about one case of three; what must not happen is hunters stuck on the way)
	var site2 := csar.start_event(Vector2(-1500, 2200))
	heli.fm.reset(Vector3.ZERO)
	var closest := [INF]
	var t2 := _run(400.0, func() -> bool:
		for h in site2.hunters:
			if not h.is_dead():
				closest[0] = minf(closest[0], Vector2(h.pos.x - site2.at.x, h.pos.z - site2.at.z).length())
		return closest[0] < 60.0)
	var held := site2.hunters.all(func(h: SoldierBrain) -> bool: return h.is_dead())
	_check("left alone, the hunters reach the crash site, or die in the crew's fire near it (%.0f s, %.0f m, crew held: %s)" % [t2, closest[0], held],
		closest[0] < 60.0 or (held and closest[0] < 180.0))
	world.queue_free()
	await process_frame

	# 4. the mission's objectives
	var m := MissionDefs.find("t_crash")
	_check("a mission can have a csar block: it exists with a csar block", not m.is_empty() and m.has("csar"))
	var logic := MissionLogic.new(m)
	var fw := FakeWorld.new()
	logic.update(DT, fw)
	_check("first objective: pick up the crew", logic.active()["type"] == "pickup")
	fw.st = {"fit": 2, "wounded": 2, "dead": 0, "aboard": 4, "on_ground": 0}
	logic.update(DT, fw)
	_check("all aboard: next, fly them to the aid station", logic.active()["type"] == "rescue")
	fw.landed = true
	fw.pos = Vector3.ZERO
	logic.update(DT, fw)
	_check("landed on the pad: mission complete", logic.result == MissionLogic.Result.SUCCESS)
	var l2 := MissionLogic.new(m)
	fw.st = {"fit": 0, "wounded": 0, "dead": 4, "aboard": 0, "on_ground": 0}
	l2.update(DT, fw)
	_check("crew all dead: mission failed", l2.result == MissionLogic.Result.FAILED)

	# 5. the mission in the real world sets the crash up
	MissionDirector.selected = "t_crash"
	var w2: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w2)
	await process_frame
	var cs: CsarSite = w2.get_node_or_null("Mission/CSAR")
	_check("the mission puts REAPER 1-4 down with its crew", cs != null and cs.crew.size() == 4 and cs.callsign == "REAPER 1-4")
	_check("no random crashes in a mission", w2.get_node_or_null("CSAR") == null)
	w2.queue_free()
	MissionDirector.selected = ""
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _nearest_hunter(site: CsarSite) -> float:
	var best := INF
	for e in site.hunters:
		if e.fighting():
			best = minf(best, Vector2(e.pos.x - site.at.x, e.pos.z - site.at.z).length())
	return best


class FakeWorld:
	var pos := Vector3(500, 0, -1500)
	var landed := false
	var st := {"fit": 2, "wounded": 2, "dead": 0, "aboard": 0, "on_ground": 4}
	func heli_position() -> Vector3: return pos
	func heli_landed() -> bool: return landed
	func heli_lost() -> bool: return false
	func doors_open() -> bool: return false
	func fit_near(_g: String, _at: Vector2, _r: float) -> int: return 0
	func group_status(_g: String) -> Dictionary: return st
	func enemies_left(_s: String) -> int: return 0
	func flag_progress(_s: String) -> float: return 1.0
	func enemies_killed() -> int: return 0
	func treated(_g: String) -> int: return 0
	func aircraft_damage() -> float: return 0.0

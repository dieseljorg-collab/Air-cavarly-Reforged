extends SceneTree
## The reconnaissance missions on the Germany map: godot --headless --path . --script res://tests/recon_test.gd
## 1. ReconWatch and the choice of aircraft, as plain logic.
## 2. Each mission: it starts at its forward base, the units stand in open fields behind the border, the sight
##    identifies them, artillery and guided rounds destroy them, being seen makes them move, flying home ends it.
## `-- eyes_border`, `-- tank_hunt` or `-- seen` runs one part only.
## `-- stats` prints how many fire missions each kind of unit takes instead.

const SPEED := 10.0

var fails := 0
var w: Node3D
var heli: Helicopter
var director: MissionDirector
var recon: ReconDirector
var fire: FireSupport


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _main() -> void:
	Engine.physics_ticks_per_second = 300
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = SPEED
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	CampaignDirector.on = false
	MarineDirector.on = false
	DefenseDirector.on = false
	if "stats" in OS.get_cmdline_user_args():
		await _stats()
		quit()
		return
	var args := OS.get_cmdline_user_args()
	_logic()
	for id: String in ["eyes_border", "tank_hunt"]:
		if args.is_empty() or id in args:
			await _mission(id)
	if args.is_empty() or "seen" in args:
		await _seen()
	MissionDirector.selected = ""
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _logic() -> void:
	_check("low is hidden, high is not", ReconWatch.range_at(8.0, 0.0) < 1000.0 and ReconWatch.range_at(120.0, 40.0) > 2800.0)
	var rw := ReconWatch.new()
	var t := 0.0
	while not rw.step(0.25, 1500.0, 2000.0) and t < 60.0:
		t += 0.25
	_check("being seen takes some seconds", t > 2.0 and t < 7.0, "%.1f s" % t)
	rw = ReconWatch.new()
	rw.step(1.0, 1500.0, 2000.0)
	for i in 60:
		rw.step(0.25, INF, 2000.0)
	_check("a glimpse is forgotten", rw.level == 0.0 and not rw.seen)
	var m := MissionDefs.find("eyes_border")
	for p: Array in [["uh60", "bo105"], ["ah64", "ah64"], ["gazelle", "bo105"], ["a10", "bo105"], ["bo105", "bo105"]]:
		_check("%s flies the mission as %s" % p, MissionDirector.aircraft_for(m, p[0]) == p[1])


func _load(id: String) -> void:
	if w:
		w.queue_free()
		await process_frame
	paused = false
	MissionDirector.selected = id
	GameSettings.aircraft_id = "uh60"
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	var b := root.get_node_or_null("Battery")
	if b:
		b.set_process(false)
	Engine.physics_ticks_per_second = 300
	Engine.time_scale = SPEED
	await process_frame
	await process_frame
	heli = w.get_node("BlackHawk")
	director = w.get_node("Mission")
	recon = director.recon
	fire = recon.fire
	w.get_node("AirDefense").set_physics_process(false)      # the test is not about their guns


func _until(done: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0 and not paused:
		if done.call():
			return true
		await physics_frame
		left -= root.get_physics_process_delta_time()
	return done.call()


## Hang in the air `far` m from `at`, from where there is a clear view of it, `up` m over the ground.
func _hover(at: Vector3, far: float, up: float) -> bool:
	var ground: Terrain = CombatMath.ground
	for k in 48:
		var d := Vector2.from_angle(PI + k * TAU / 48.0) * far
		var p := Vector3(at.x + d.x, 0, at.z + d.y)
		p.y = ground.height(p.x, p.z) + up
		if _clear(ground, at + Vector3(0, 1.0, 0), p):
			_put(p, at)
			return true
	return false


## Terrain.clear_line looks every 35 m on a line this long: a low crest between two looks hid the vehicles.
func _clear(ground: Terrain, a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b) / 5.0)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		if p.y < ground.height(p.x, p.z) + 0.3:
			return false
	return true


func _put(p: Vector3, look: Vector3) -> void:
	var d := look - p
	heli.fm.reset(p, rad_to_deg(atan2(d.x, -d.z)))
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.global_position = p
	director.controls.collective = 0.5
	heli.fm.collective = 0.5
	heli.hover.engage_for_sight(heli.fm)


func _target(id: String) -> Dictionary:
	for g: Dictionary in recon.groups:
		if g["id"] == id:
			return g
	return {}


## Look at the vehicles of `g`, one after the other, until it is identified.
func _find(g: Dictionary) -> bool:
	if not _hover(g["center"], 1700.0, 60.0):
		return false
	# put into the air from cold: the cockpit's engines take a step to follow, and that lets go of the hover
	for i in 3:
		await physics_frame
	if not heli.hover.engaged:
		heli.hover.engage_for_sight(heli.fm)
	await process_frame
	heli.set_sight(true)
	heli.sight.zoom = 2
	for v: VehicleBrain in ReconDirector._living(g):
		heli.sight.look_at_point(v.pos + Vector3(0, 1.0, 0))
		if await _until(func() -> bool: return g["found"], 8.0):
			break
	_check("the AI pilot holds the hover", heli.hover.engaged)
	return g["found"]


## Shell `g` until it is out of the war; how many calls it took.
func _shell(g: Dictionary, most := 12) -> int:
	var n := 0
	for try in 40:
		recon._move_in = -1.0        # (they would drive off: another part of the test)
		if g["dead"] or n >= most:
			break
		var alive := ReconDirector._living(g)
		if alive.is_empty():
			break
		var v: VehicleBrain = alive[0]
		_hover(v.pos, 1700.0, 60.0)
		heli.sight.look_at_point(v.pos + Vector3(0, 1.0, 0))
		await process_frame
		await process_frame
		if fire.guided_left + fire.he_left < 2:
			fire.guided_left = 6
			fire.he_left = 6
		var why := fire.call_fire()
		if why != "":
			print("     ", why)
			await _until(func() -> bool: return false, 2.0)
			continue
		n += 1
		await _until(func() -> bool: return g["dead"] or (fire.rounds.is_empty() and fire._aim == Vector3.INF), 80.0)
	return n


func _mission(id: String) -> void:
	print("-- ", id)
	var t0 := Time.get_ticks_msec()
	await _load(id)
	print("loaded in %d ms" % (Time.get_ticks_msec() - t0))
	var m := director.mission
	var home: Vector2 = m["home"]
	_check("starts at the forward base in the right aircraft", Vector2(heli.global_position.x, heli.global_position.z).distance_to(home) < 5.0
		and heli.def.id == "bo105" and heli.fm.on_ground, "%s %s" % [heli.def.id, heli.global_position])
	_check("on the ground, not in it", absf(heli.global_position.y - w.ground_height(heli.global_position)) < 1.0)
	var targets := recon._targets()
	_check("every unit is there", targets.size() == 3 and recon.groups.size() == 5, str(recon.groups.map(func(g: Dictionary) -> String: return g["id"])))
	for g: Dictionary in recon.groups:
		var c := Vector2(g["center"].x, g["center"].z)
		_check("%s stands in the East, in the open" % g["name"], GermanyLayout.east_of_border(c) > 250.0 and FieldFinder.open(CombatMath.ground, c, 20.0),
			"%d m past the border, marked %d m off" % [GermanyLayout.east_of_border(c), g["center"].distance_to(g["mark"])])
	_check("the guns reach all of it", targets.all(func(g: Dictionary) -> bool: return GroundFire.in_reach(fire.guns[0], g["center"])),
		"%d m" % fire.guns[0].pos.distance_to(targets[0]["center"]))
	await _until(func() -> bool: return false, 3.0)
	_check("nobody sees it on the ground at home", not recon.seen() and recon.watch.level == 0.0)
	_check("the objective points at a unit", director.logic.active().has("at"))
	for g: Dictionary in targets:
		recon.watch.level = 0.0
		var ok := await _find(g)
		_check("the sight finds %s" % g["name"], ok, "%s range %d" % [recon.hint, heli.sight.range_m])
		if not ok:
			continue
		var n := await _shell(g)
		_check("the artillery destroys it", g["dead"], "%d calls, %d of %d vehicles left, hits %s" % [n, ReconDirector._living(g).size(), g["vehicles"].size(), fire.fired])
	await _until(func() -> bool: return false, 1.0)
	_check("both main objectives done", director.logic.objectives[0]["state"] == MissionLogic.ObjState.DONE and director.logic.objectives[1]["state"] == MissionLogic.ObjState.DONE)
	heli.set_sight(false)
	heli.hover.disengage()
	heli.fm.reset(heli.spawn, 0.0)
	await _until(func() -> bool: return director.logic.result != MissionLogic.Result.RUNNING, 5.0)
	_check("landing at home ends it", director.logic.result == MissionLogic.Result.SUCCESS, director.logic.fail_reason)


## Too high and too near: they notice it and drive off.
func _seen() -> void:
	await _load("eyes_border")
	var g := _target("grad")
	await _find(g)
	_hover(g["center"], 900.0, 100.0)
	await _until(func() -> bool: return recon.seen(), 15.0)
	_check("high and near, they see it", recon.seen())
	var before: Vector3 = g["center"]
	await _until(func() -> bool: return g["moved"], 70.0)
	_check("the bonus is gone and they drive off", g["moved"] and not g["found"] and director.logic.objectives[2]["state"] == MissionLogic.ObjState.FAILED)
	var parked := func() -> bool: return ReconDirector._living(g).all(func(v: VehicleBrain) -> bool: return v.parked())
	await _until(func() -> bool: return false, 5.0)
	await _until(parked, 200.0)
	_check("they stop in another field", parked.call())
	_check("away from the first one", g["center"].distance_to(before) > 200.0, "%d m" % g["center"].distance_to(before))


func _stats() -> void:
	for round in 3:
		for id: String in ["eyes_border", "tank_hunt"]:
			await _load(id)
			for g: Dictionary in recon._targets():
				g["found"] = true
				_hover(g["center"], 1700.0, 60.0)
				await process_frame
				heli.set_sight(true)
				var n := await _shell(g)
				print("%s: %d calls, dead %s, %d left, %s" % [g["name"], n, g["dead"], ReconDirector._living(g).size(), fire.fired])

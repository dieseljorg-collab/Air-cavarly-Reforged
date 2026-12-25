extends SceneTree
## The night raids on the Germany map: godot --headless --path . --script res://tests/raid_test.gd
## Each raid: it starts at its forward base in the dark, the team gets out, walks to the target and does its job,
## walks to the other landing zone, is picked up and flown home. Then an aircraft that comes too near, and dawn.
## `-- scud_hunters`, `-- stolen_maps` or `-- noise` runs one part only.

const SPEED := 10.0

var fails := 0
var w: Node3D
var heli: Helicopter
var battle: Battlefield
var director: MissionDirector
var raid: RaidDirector


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _main() -> void:
	Engine.max_physics_steps_per_frame = 64
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	CampaignDirector.on = false
	MarineDirector.on = false
	DefenseDirector.on = false
	var args := OS.get_cmdline_user_args()
	for id: String in ["scud_hunters", "stolen_maps"]:
		if args.is_empty() or id in args:
			await _mission(id)
	if args.is_empty() or "noise" in args:
		await _noise()
	MissionDirector.selected = ""
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _load(id: String) -> void:
	if w:
		w.queue_free()
		await process_frame
	paused = false
	MissionDirector.selected = id
	GameSettings.aircraft_id = "ah64"             # has no seats: the mission takes its Black Hawk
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
	battle = w.get_node("Battlefield")
	director = w.get_node("Mission")
	raid = director.raid


func _until(done: Callable, seconds: float) -> bool:
	var left := seconds
	while left > 0.0 and not paused:
		if done.call():
			return true
		await physics_frame
		left -= root.get_physics_process_delta_time()
	return done.call()


func _land(at: Vector2) -> void:
	var p := Vector3(at.x, 0, at.y)
	p.y = w.ground_height(p)
	heli.fm.reset(p, 0.0)
	heli.global_position = p


func _done(i: int) -> bool:
	return director.logic.objectives[i]["state"] == MissionLogic.ObjState.DONE


func _status() -> String:
	var g := raid.guards.filter(func(s: SoldierBrain) -> bool: return s.alive()).size()
	return "%s at %d s, alarm %s, %d guards left" % [director.group_status("squad"), int(director.logic.time), raid.alarm, g]


func _mission(id: String) -> void:
	print("-- ", id)
	await _load(id)
	var m := director.mission
	_check("starts in the dark at the forward base in a Black Hawk", heli.def.id == "uh60" and NightWorld.current.is_dark()
		and Vector2(heli.global_position.x, heli.global_position.z).distance_to(m["home"]) < 5.0)
	_check("goggles on, lights off", NightWorld.current.nvg_on and not heli.lights_on)
	_check("the team is aboard", battle.aboard() == 8, str(battle.aboard()))
	var ground: Terrain = CombatMath.ground
	for o: Dictionary in m["objectives"]:
		if o["type"] in ["insert", "exfil"]:
			var at: Vector2 = o["at"]
			_check("%s: open ground in the East, out of sight" % o["text"], FieldFinder.open(ground, at, 30.0) and GermanyLayout.east_of_border(at) > 500.0
				and not ground.clear_line(raid.target + Vector3(0, 2.5, 0), Vector3(at.x, ground.height(at.x, at.y) + 10.0, at.y)),
				"%d m from the target" % Vector2(raid.target.x, raid.target.z).distance_to(at))
	_check("the map has the landing zones", m["zones"].all(func(z: Dictionary) -> bool: return z in MapLayout.LANDING_ZONES))
	await _until(func() -> bool: return false, 2.0)
	_land(m["zones"][0]["center"])
	await _until(func() -> bool: return heli.is_landed(), 5.0)
	battle.request_drop()
	await _until(func() -> bool: return _done(0), 40.0)
	_check("the team is down", _done(0), _status())
	await _until(func() -> bool: return battle.aboard() == 0, 20.0)
	_land(m["home"])                       # out of the way
	await _until(func() -> bool: return _done(1), 500.0)
	_check("the team does its job", _done(1), _status())
	if raid._kind["charges"]:
		await _until(func() -> bool: return raid.vehicles[0].destroyed and raid.vehicles[1].destroyed, 90.0)
		_check("the launchers blow up", raid.vehicles[0].destroyed and raid.vehicles[1].destroyed)
	var out: Vector2 = m["zones"][1]["center"]
	var near := func() -> bool:
		var lead := battle.leader_of(battle.local_squad())
		return lead != null and Vector2(lead.pos.x, lead.pos.z).distance_to(out) < 40.0
	await _until(near, 420.0)
	_check("it walks to the other landing zone", near.call(), _status())
	await _until(func() -> bool: return false, 15.0)
	_land(out)
	await _until(func() -> bool: return heli.is_landed(), 5.0)
	for k in 6:
		if not _done(2):
			battle.request_drop()
			await _until(func() -> bool: return _done(2), 20.0)
	_check("everybody gets aboard", _done(2), _status())
	_land(m["home"])
	await _until(func() -> bool: return director.logic.result != MissionLogic.Result.RUNNING, 8.0)
	_check("home again: mission complete", director.logic.result == MissionLogic.Result.SUCCESS, director.logic.fail_reason)
	_check("in time", raid.seconds_left() > 120.0, "%d s before dawn" % raid.seconds_left())


func _noise() -> void:
	print("-- noise")
	await _load("scud_hunters")
	w.get_node("AirDefense").set_physics_process(false)
	var night := NightWorld.current
	var p := raid.target + Vector3(350, 70, 0)
	heli.fm.reset(p, 0.0)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.global_position = p
	director.controls.collective = 0.5
	heli.fm.collective = 0.5
	heli.hover.engage_for_sight(heli.fm)
	var men := raid.guards.size()
	await _until(func() -> bool: return raid.alarm, 15.0)
	_check("an aircraft over the target raises the alarm", raid.alarm)
	_check("the bonus is lost", director.logic.objectives[4]["state"] == MissionLogic.ObjState.FAILED or not await _until(func() -> bool: return false, 0.5))
	await _until(func() -> bool: return raid.guards.size() > men, 40.0)
	_check("more of them come", raid.guards.size() > men)
	_land(director.mission["zones"][0]["center"])
	await _until(func() -> bool: return heli.is_landed(), 5.0)
	battle.request_drop()
	await _until(func() -> bool: return _done(0), 40.0)
	var dark: float = night.env.ambient_light_energy
	raid.time = raid.dawn * 0.9
	await _until(func() -> bool: return false, 1.0)
	_check("the sky pales before dawn", night.env.ambient_light_energy > dark and night.t["enemy_range"] > 0.6)
	raid.time = raid.dawn - 1.0
	await _until(func() -> bool: return director.logic.result != MissionLogic.Result.RUNNING, 5.0)
	_check("daylight ends it", director.logic.result == MissionLogic.Result.FAILED, director.logic.fail_reason)

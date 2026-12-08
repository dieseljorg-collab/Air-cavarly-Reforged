extends SceneTree
## The replay: godot --headless --path . --script res://tests/replay_test.gd
## 1. FlightRecorder: keeps the last minute, interpolates between samples, cuts at a teleport
##    instead of sliding across the map, drops events older than the recording.
## 2. In the real scene: fly a little, press REPLAY in the side menu. The game pauses, the HUD
##    and the real aircraft hide, a stand-in plays the recording back (and follows it), every
##    camera works, seeking and slow motion work, and EXIT puts everything back as it was.
## 3. REPLAY on the crash message, the pause menu and the debrief.


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += _recorder()
	fails += await _scene()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1


func _st(p: Vector3, v: Vector3, rpm := 1.0) -> Dictionary:
	return {"pos": p, "vel": v, "rot": Quaternion(Vector3.UP, p.x * 0.01), "rpm": rpm, "flags": 1, "doors": 4}


# --- 1 -------------------------------------------------------------------------------------------
func _recorder() -> int:
	var fails := 0
	var r := FlightRecorder.new()
	var dt := 1.0 / FlightRecorder.RATE
	# 100 s flying east at 10 m/s
	for i in int(100.0 * FlightRecorder.RATE):
		var tt := i * dt
		r.record(tt, _st(Vector3(tt * 10.0, 50.0, 0.0), Vector3(10.0, 0.0, 0.0)))
		if i % 300 == 0:
			r.add_event(tt, "hit", Vector3.ONE)
	fails += _check("keeps one minute (%d samples, %.1f s)" % [r.size(), r.duration()],
		r.size() == r.capacity and absf(r.duration() - 60.0) < 0.1)
	fails += _check("the oldest is from 40 s (%.2f)" % r.start_time(), absf(r.start_time() - 40.0) < 0.1)
	var s := r.sample(70.0 + dt * 0.5)
	var want := (70.0 + dt * 0.5) * 10.0
	fails += _check("halfway between two samples: x %.3f (want %.3f)" % [(s["pos"] as Vector3).x, want],
		absf((s["pos"] as Vector3).x - want) < 0.01)
	fails += _check("flags and doors come back", s["flags"] == 1 and s["doors"] == 4)
	fails += _check("events older than the recording are dropped (%d left)" % r.events.size(),
		r.events.size() == 6 and float(r.events[0][0]) >= 40.0)
	fails += _check("events_between finds the ones in range", r.events_between(49.0, 61.0).size() == 2)
	# a restart: back to the pad at once
	var t0 := r.end_time()
	r.record(t0 + dt, _st(Vector3(0, 0, 0), Vector3.ZERO))
	r.record(t0 + dt * 2.0, _st(Vector3(0, 0.1, 0), Vector3.ZERO))
	var mid := r.sample(t0 + dt * 0.5)
	fails += _check("no sliding across the map at a restart (x %.1f)" % (mid["pos"] as Vector3).x,
		(mid["pos"] as Vector3).x > 900.0)
	fails += _check("the restart shows as a cut (%d)" % r.cut_times().size(), r.cut_times().size() == 1)
	r.cut()
	r.record(t0 + dt * 3.0, _st(Vector3(0, 0.2, 0), Vector3.ZERO))
	fails += _check("an explicit cut too (%d)" % r.cut_times().size(), r.cut_times().size() == 2)
	return fails


# --- 2 and 3 -------------------------------------------------------------------------------------
func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _scene() -> int:
	var fails := 0
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _frames(3)
	var heli: Helicopter = world.get_node("BlackHawk")
	var tc: TouchControls = world.find_children("*", "TouchControls", true, false)[0]
	var replay: ReplayDirector = world.get_node("Replay")
	var game_cam := root.get_viewport().get_camera_3d()
	world.get_node("AirDefense").set_physics_process(false)
	fails += _check("nothing to replay at the very start", replay.why_not() != "")

	# take off and climb away for a few seconds
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	tc.collective = 0.85
	await _physics(240)
	tc.collective = 0.62
	await _physics(120)
	var rec := replay.recorder
	fails += _check("recorded %.1f s (%d samples) of flight, now at %.1f m" % [rec.duration(), rec.size(), heli.fm.pos.y],
		rec.duration() > 4.0 and heli.fm.pos.y > 3.0)
	fails += _check("REPLAY is in the side menu", tc.MENU_ITEMS.any(func(it): return it[0] == "replay"))

	tc.menu_open = true
	tc.action.emit("replay")
	await _frames(2)
	fails += _check("REPLAY starts it and closes the menu", replay.playing and not tc.menu_open)
	fails += _check("the game is paused", paused)
	fails += _check("the HUD and the real aircraft are hidden", not tc.get_parent().visible and not heli.visible)
	var ghost := replay.ghost
	fails += _check("a stand-in aircraft plays it back", ghost != null and ghost.is_inside_tree() and ghost.remote)
	fails += _check("the replay camera is the one drawing", root.get_viewport().get_camera_3d() == replay.camera)
	fails += _check("the replay screen is up", replay.screen != null and replay.screen.is_inside_tree())
	replay.seek(rec.end_time() - 2.0)
	var t_start := replay.t
	var p_start := ghost.global_position
	await _frames(30)
	fails += _check("time moves on while paused for the game (%.2f -> %.2f)" % [t_start, replay.t], replay.t > t_start)
	var want: Vector3 = rec.sample(replay.t)["pos"]
	fails += _check("the stand-in is where the recording says (%.2f m off)" % ghost.global_position.distance_to(want),
		ghost.global_position.distance_to(want) < 0.05)
	fails += _check("and it moved (%.2f m)" % ghost.global_position.distance_to(p_start), ghost.global_position.distance_to(p_start) > 0.01)
	fails += _check("the real aircraft did not move while we watched", heli.fm.pos.distance_to(heli.global_position) < 0.01)

	# every camera gives a sane picture
	for i in ReplayDirector.CAM_NAMES.size():
		await _frames(3)
		var cp := replay.camera.global_position
		var ok := cp.is_finite() and cp.distance_to(ghost.global_position) < 800.0
		if replay.cam_mode != ReplayDirector.Cam.COCKPIT:
			ok = ok and cp.y >= heli.fm.ground_height.call(cp) + 0.5
		fails += _check("camera %s at %s" % [replay.camera_name(), str(cp.snapped(Vector3.ONE * 0.1))], ok)
		replay.cycle_camera()

	# seek to the start, slow motion, pause, back 10 s, the end
	replay.seek(rec.start_time())
	fails += _check("seek to the start", ghost.global_position.distance_to(rec.state(0)["pos"]) < 0.05)
	replay.cycle_speed()
	fails += _check("slow motion 1/2 (time scale %.2f)" % Engine.time_scale, is_equal_approx(Engine.time_scale, 0.5))
	replay.toggle_pause()
	var tp := replay.t
	await _frames(10)
	fails += _check("PAUSE holds the picture", replay.t == tp and Engine.time_scale == 0.0)
	replay.toggle_pause()
	replay.seek(rec.end_time())
	await _frames(2)
	fails += _check("at the end it stops on the last frame", replay.at_end and Engine.time_scale == 0.0)
	replay.toggle_pause()
	fails += _check("PLAY AGAIN goes back %d s" % int(ReplayDirector.LEAD_IN), not replay.at_end and replay.t < rec.end_time())

	replay.stop()
	await _frames(2)
	fails += _check("EXIT: the game runs again", not paused and Engine.time_scale == 1.0)
	fails += _check("EXIT: HUD, aircraft and game camera back", tc.get_parent().visible and heli.visible
		and root.get_viewport().get_camera_3d() == game_cam)
	fails += _check("EXIT: the stand-in is gone", not is_instance_valid(ghost) or ghost.is_queued_for_deletion())

	# 3. the crash message offers REPLAY, and it comes back afterwards
	heli._show_crash("CRASHED", "test", false)
	var ids := tc._buttons().map(func(b): return b[0])
	fails += _check("crash message: OK and REPLAY (%s)" % str(ids), ids.has("crash_ok") and ids.has("crash_replay"))
	heli._show_crash("CRASH LANDING", "test", true)
	ids = tc._buttons().map(func(b): return b[0])
	fails += _check("crash landing: OK, KEEP FLYING and REPLAY", ids.has("crash_continue") and ids.has("crash_replay"))
	var rects := tc._buttons().filter(func(b): return (b[0] as String).begins_with("crash_")).map(func(b): return b[2])
	fails += _check("the three fit in the message", rects.all(func(r): return tc.crash_rect().encloses(r)))
	tc.action.emit("crash_replay")
	await _frames(2)
	fails += _check("REPLAY from the crash message", replay.playing)
	replay.stop()
	await _frames(2)
	fails += _check("and the crash message is still there afterwards", not tc.crash_dialog.is_empty() and not paused)
	tc.crash_dialog = {}

	# pause menu
	var md: MissionDirector = world.get_node("Mission")
	md._open_pause()
	await _frames(2)
	var pm: PauseMenu = world.find_children("*", "PauseMenu", true, false)[0]
	await _frames(1)
	fails += _check("the pause menu has REPLAY", pm.buttons.any(func(b): return b[0] == "replay"))
	pm._on_pressed("replay")
	await _frames(2)
	fails += _check("REPLAY from the pause menu", replay.playing)
	replay.stop()
	await _frames(2)
	fails += _check("back to the pause menu, still paused", paused and is_instance_valid(pm) and pm.is_inside_tree())
	pm._on_pressed("resume")
	await _frames(2)

	# debrief
	var db := DebriefScreen.new()
	db.mission = {"name": "Test"}
	db.data = {"result": 0, "reason": "", "stars": 1, "objectives": [], "time": 10.0, "friendly_kia": 0,
		"squad_wia": 0, "enemies_killed": 0, "damage": 0.0, "score": 0}
	db.can_replay = true
	tc.get_parent().add_child(db)
	await _frames(2)
	fails += _check("the debrief has REPLAY", db.buttons.any(func(b): return b[0] == "replay"))
	db.queue_free()
	world.queue_free()
	await _frames(2)
	return fails

extends SceneTree
## The replay in the real scene: fly off the pad, dive into the ground, then the crash message
## with REPLAY and the replay from several cameras. Writes /tmp/shots/replay_*.png.
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/replay_screenshots.gd
var world: Node3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _physics(n: int) -> void:
	for i in n:
		await physics_frame


func _shot(name: String) -> void:
	for i in 4:
		await process_frame
	var p := "/tmp/shots/replay_%s.png" % name
	root.get_viewport().get_texture().get_image().save_png(p)
	print("saved ", p)


func _main() -> void:
	Engine.max_physics_steps_per_frame = 60     # software rendering is slow: keep the flight going
	await _physics(5)
	var heli: Helicopter = world.get_node("BlackHawk")
	var tc: TouchControls = world.find_children("*", "TouchControls", true, false)[0]
	var replay: ReplayDirector = world.get_node("Replay")
	world.get_node("AirDefense").set_physics_process(false)
	tc.set_tilt(false)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	tc.collective = 0.8
	await _physics(150)
	tc.cyclic = Vector2(0, 0.55)            # nose down, pick up speed
	tc.collective = 0.66
	await _physics(420)
	tc.cyclic = Vector2(0.35, 0.2)
	await _physics(180)
	tc.cyclic = Vector2(0, 0.9)             # dive
	tc.collective = 0.1
	for i in 900:
		await physics_frame
		if heli.fm.crashed:
			break
	await _physics(200)                     # the wreck slides on
	print("crashed: %s (%s) at %s" % [heli.fm.crashed, heli.fm.crash_reason, str(heli.fm.pos)])
	await _shot("crash_message")

	tc.action.emit("crash_replay")
	await process_frame
	var crash_t := replay.recorder.end_time()
	for e in replay.recorder.events:
		if e[1] == "crash":
			crash_t = e[0]
	replay.cam_mode = ReplayDirector.Cam.CHASE
	replay.seek(crash_t - 12.0)
	await _physics(20)
	await _shot("chase")
	replay.cam_mode = ReplayDirector.Cam.ORBIT
	replay.seek(crash_t - 9.0)
	await _physics(20)
	await _shot("orbit")
	replay.cam_mode = ReplayDirector.Cam.FLYBY
	replay.seek(crash_t - 4.0)
	await _physics(30)
	await _shot("flyby")
	replay.cam_mode = ReplayDirector.Cam.TOWER
	replay.seek(crash_t - 1.5)
	replay.cycle_speed()
	replay.cycle_speed()                    # 1/4
	await _physics(30)
	await _shot("tower_slowmo")
	replay.cam_mode = ReplayDirector.Cam.COCKPIT
	replay.seek(crash_t - 6.0)
	await _physics(10)
	await _shot("cockpit")
	replay.stop()
	await _physics(5)
	await _shot("after_exit")
	quit(0)

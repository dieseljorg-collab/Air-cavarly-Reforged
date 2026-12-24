extends SceneTree
## Flying simulated at 30 Hz but drawn at 60 (FramePace level 1): the aircraft and the view move
## every frame, evenly, and the simulation never sees the drawn position.
## Run:  godot --headless --fixed-fps 60 --path . --script res://tests/glide_test.gd

var _ok := true


func _check(what: String, good: bool) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	_ok = _ok and good


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.file = "user://glide_test.cfg"
	GameSettings.battery_id = "off"
	GraphicsQuality.current = "medium"
	FramePace.hold = true
	FramePace.level = 1
	_run.call_deferred()


func _run() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 10:
		await process_frame
	GraphicsQuality.current = "medium"
	FramePace.level = 1
	var h: Helicopter = world.get_node("BlackHawk")
	h.fm.reset(Vector3(1500, 300, 600), 0.0)
	h.fm.on_ground = false
	h.fm.engine_on = true
	h.fm.rpm = 1.0
	h.fm.collective = 0.5
	h.fm.vel = -h.fm.basis.z * 50.0
	for i in 30:
		await process_frame
	_check("30 simulation steps, 60 frames", Engine.physics_ticks_per_second == 30 and Engine.max_fps == 60)
	var cam := root.get_camera_3d()
	_check("looking at a helicopter", cam is HeliCamera)
	var steps := [0]
	var clean := [true]
	var on_step := func() -> void:
		steps[0] += 1
		clean[0] = clean[0] and h.global_position.distance_to(h.fm.pos) < 0.001
	physics_frame.connect(on_step)
	var last := h.global_position
	var low := INF
	var high := 0.0
	var gap := 0.0
	for i in 60:
		await process_frame
		await create_timer(0.0).timeout       # after everything of this frame
		var p := h.global_position
		var d := p.distance_to(last) / maxf(h.fm.vel.length() * world.get_process_delta_time(), 0.001)
		last = p
		if i > 0:
			low = minf(low, d)
			high = maxf(high, d)
		gap = maxf(gap, p.distance_to(h.fm.pos))
	physics_frame.disconnect(on_step)
	print("frame steps %.2f to %.2f of what the time passed asks for, %d simulation steps, at most %.2f m ahead" % [low, high, steps[0], gap])
	_check("moves about evenly every frame", low > 0.7 and high < 1.3)
	_check("a step starts from the simulated position", clean[0] and steps[0] > 20)
	world.queue_free()
	await process_frame
	print("ALL PASSED" if _ok else "FAILED")
	quit(0 if _ok else 1)

extends SceneTree
## Flies the camera and aircraft straight across the map at 80 m/s and prints what a frame costs while
## the land streams in (CPU only), and whether the ground kept up.
## godot --headless --fixed-fps 60 --path . --script res://tools/fly_probe.gd -- [enemies | empty] [frames]
func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	OS.low_processor_usage_mode_sleep_usec = 0
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = args.size() > 0 and args[0] == "enemies"
	var frames := int(args[1]) if args.size() > 1 else 1500
	FramePace.hold = true
	FramePace.level = 0
	change_scene_to_file("res://scenes/main.tscn")
	for i in 60: await process_frame
	var world := current_scene
	var heli: Helicopter = world.get_node("BlackHawk")
	heli.set_physics_process(false)
	var at := Vector3(0, 0, 0)
	var dir := Vector3(0.12, 0, -1).normalized()
	var ms := PackedFloat32Array()
	var late := 0
	for i in frames:
		at += dir * 80.0 / 60.0
		at.y = lerpf(at.y, world.terrain.height(at.x, at.z) + 60.0, 0.03)
		heli.global_position = at
		var t := Time.get_ticks_usec()
		await process_frame
		ms.append((Time.get_ticks_usec() - t) / 1000.0)
		var ahead := at + dir * 400.0
		var sec: Vector2i = world.terrain.section_of(ahead.x, ahead.z)
		var have: Dictionary = world.get_node("Terrain").meshes
		if not have.has(Vector3i(sec.x, sec.y, 0)) and not have.has(Vector3i(sec.x, sec.y, 1)):
			late += 1
		if OS.get_environment("REAL") != "":
			OS.delay_usec(maxi(0, 16600 - int(ms[-1] * 1000.0)))        # give the worker its real time
	var sum := 0.0
	for m in ms: sum += m
	var worst := ms.duplicate()
	worst.sort()
	print("%s: mean %.2f ms, 95%% %.2f, 99%% %.2f, worst %.1f; land 400 m ahead missing in %d of %d frames; ended at %s" % ["enemies" if GameSettings.with_enemies else "empty", sum / ms.size(),
		worst[int(ms.size() * 0.95)], worst[int(ms.size() * 0.99)], worst[-1], late, ms.size(), at])
	quit()

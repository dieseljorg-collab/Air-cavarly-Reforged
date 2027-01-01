extends SceneTree
## Pictures of an AI Hercules in the game (writes /tmp/shots/airlift_*.jpg), the game running by itself:
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/airlift_screenshots.gd -- [strip|drop]
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _snap(id: String, from: Vector3, to: Vector3, fov := 55.0) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.fov = fov
	world.settle_map(from)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/airlift_%s.jpg" % id, 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	for c in world.get_children():
		if c is HeliCamera:
			cam = c
	cam.set_process(false)
	var air: Airlift = world.get_node("Airlift")
	var want := OS.get_cmdline_user_args()
	var strip := want.is_empty() or "strip" in want
	air.set_physics_process(false)
	var zone: Dictionary = MapLayout.LANDING_ZONES.filter(func(z: Dictionary) -> bool: return z["name"] == ("AUTOBAHN STRIP" if strip else "HUNFELD"))[0]
	var f := air.send(1 if strip else 0, zone)
	f.ops.set_physics_process(false)
	var until := func(done: Callable) -> void:
		for i in 20000:
			air.step(1.0 / 30.0)
			f.heli._animate(1.0 / 30.0)
			f.ops._physics_process(1.0 / 30.0)
			if done.call():
				break
		f.ops._process(0.0)
	var p := func(v: Vector3) -> Vector3: return f.heli.global_transform * v
	if strip:
		await until.call(func() -> bool: return f.state == "final" and f.to.distance_to(f.heli.global_position) < 420.0)
		await _snap("approach", p.call(Vector3(-32, 9, 48)), p.call(Vector3(0, -4, -60)), 65.0)
		await until.call(func() -> bool: return f.ops.out.size() >= 3)
		await _snap("roll", p.call(Vector3(-13, 5, 42)), p.call(Vector3(0, 2, 6)), 55.0)
	else:
		await until.call(func() -> bool: return f.ops.out.size() == 6 and f.ops.out[0]["load"].fill > 0.9)
		await _snap("drop", p.call(Vector3(-70, -60, 150)), p.call(Vector3(0, -25, 120)), 70.0)
	quit()

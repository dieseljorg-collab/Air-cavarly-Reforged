extends SceneTree
## Screenshots of the Mi-6 and its flight to Geisa (writes /tmp/shots/mi6_*.jpg):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/soviet_lift_screenshots.gd -- [manifest number]
const DT := 1.0 / 30.0
var world: Node3D
var cam: Camera3D
var lift: SovietLift
var hud: CanvasLayer


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = "uh60"
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _snap(id: String, from: Vector3, to: Vector3, fov := 50.0) -> void:
	var x := lift.craft.global_transform
	cam.near = 0.05
	cam.fov = fov
	cam.global_position = x * from
	cam.look_at(x * to, Vector3.UP)
	cam.current = true
	hud.visible = false
	await _save(id)


func _save(id: String) -> void:
	world.settle_map(root.get_camera_3d().global_position)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/mi6_%s.jpg" % id, 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


func _until(what: Callable) -> void:
	for i in 30000:
		if what.call():
			return
		lift.step(DT)
		lift.craft._process(DT)
	print("never came")


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	lift = world.get_node("SovietLift")
	for c in world.get_children():
		if c is CanvasLayer and hud == null:
			hud = c
	var args := OS.get_cmdline_user_args()
	lift.set_physics_process(false)
	lift._started = true
	lift._first_line()
	lift.send(int(args[0]) if args.size() > 0 else 0)
	cam = Camera3D.new()
	cam.far = 9000.0
	world.add_child(cam)
	_until(func() -> bool: return lift.state == "land" and lift.pilot.pos.distance_to(lift.place) < 420.0)
	await _snap("arrive", Vector3(-30, 1, -34), Vector3(0, 4, 2))
	_until(func() -> bool: return lift.state == "open")
	await _snap("side", Vector3(-30, 3, -4), Vector3(0, 4, 4))
	await _snap("nose", Vector3(7, 3.0, -21), Vector3(0, 3.4, -6))
	await _snap("engines", Vector3(-5.5, 6.2, -13), Vector3(0, 4.6, -4.5), 40)
	await _snap("gear", Vector3(-9, 1.6, -3), Vector3(-1.5, 1.9, 1.5), 45)
	await _snap("cockpit", Vector3(-3.6, 3.6, -11.8), Vector3(0, 2.9, -8.6), 42)
	_until(func() -> bool: return lift.state == "open" and lift.craft.ramp_open() > 0.45)
	await _snap("doors", Vector3(9, 2.6, 17), Vector3(0, 2, 4))
	_until(func() -> bool: return lift.state == "out")
	await _snap("hold", Vector3(0.4, 2.3, 13), Vector3(0, 1.7, 0), 45)
	_until(func() -> bool: return lift.hold[-1].z > 5.2)
	await _snap("edge", Vector3(5.5, 2.2, 10), Vector3(0, 1.2, 6), 45)
	_until(func() -> bool: return lift.state == "creep")
	await _snap("ground", Vector3(6.5, 2.2, 15), Vector3(0, 1.2, 9), 45)
	_until(func() -> bool: return lift.state == "close")
	await _snap("line", Vector3(17, 7, 30), Vector3(0, 1.5, 8))
	hud.visible = true
	for c in world.get_children():
		if c is HeliCamera:
			c.current = true
	lift.heli.fm.on_ground = true
	lift.watch()
	lift._yaw = 0.7
	for i in 120:
		lift._look(0.1)
	await _save("watch")
	lift.stop_watching()
	_until(func() -> bool: return lift.state == "home" and lift.pilot.agl(lift.heli.fm.ground_height) > 14.0)
	await _snap("leave", Vector3(26, -3, 34), Vector3(0, 3, 4))
	quit()

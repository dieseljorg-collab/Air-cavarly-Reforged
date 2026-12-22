extends SceneTree
## The pilot's cockpit view through the game's own camera, with the live MFD pages and gauge
## needles (CockpitPages): writes /tmp/shots/<id>_pit.png, and <id>_pit_close.png zoomed on the
## panel. Engines running so the instruments read something.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/cockpit_shots.gd -- ah64
var world: Node3D
var id := "ah64"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		id = args[0]
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = id
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/%s_%s.png" % [id, name])
	print("saved ", name)


func _main() -> void:
	for i in 5:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	world.settle_map(heli.model.global_transform.origin)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.collective = 0.3
	var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
	cam.mode = HeliCamera.Mode.COCKPIT
	cam._pitch = -0.30
	for i in 30:
		await process_frame
	await _save("pit")
	cam.fov = 40.0
	cam._pitch = -0.45
	for i in 5:
		await process_frame
	cam.set_process(false)
	cam.fov = 38.0
	cam.rotate_object_local(Vector3.RIGHT, -0.12)
	await _save("pit_close")
	# the whole panel from between the seats
	var xf := heli.model.global_transform
	var eye := heli.def.cockpit_eye
	cam.global_position = xf * Vector3(0.0, eye.y, eye.z + 0.15)
	cam.look_at(xf * Vector3(0.0, eye.y - 0.45, eye.z - 1.0), xf.basis.y)
	cam.fov = 62.0
	await _save("pit_panel")
	quit()

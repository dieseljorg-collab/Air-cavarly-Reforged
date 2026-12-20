extends SceneTree
## Screenshots of the AH-64 Apache in the game (writes /tmp/shots/ah64_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/ah64_screenshots.gd
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "ah64"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/ah64_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	for i in 5:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	print("flying ", heli.def.id)
	cam = Camera3D.new()
	cam.fov = 50.0
	root.add_child(cam)
	var xf := heli.model.global_transform
	world.settle_map(xf.origin)
	for view in [["front34", Vector3(-7.5, 3.0, -9.0), Vector3(0, 1.8, -1.5)],
			["side", Vector3(-16.0, 2.2, 1.0), Vector3(0, 2.0, 1.5)],
			["rear34", Vector3(9.0, 4.5, 14.0), Vector3(0, 2.0, 2.0)],
			["nose", Vector3(-2.6, 1.6, -8.4), Vector3(0, 1.4, -4.6)]]:
		cam.global_position = xf * (view[1] as Vector3)
		cam.look_at(xf * (view[2] as Vector3), Vector3.UP)
		cam.current = true
		await _save(view[0])
	# from the pilot's seat (his own body hidden, as the game's cockpit camera does)
	for n in heli.def.cockpit_hide:
		var b := heli.model.find_child(n, true, false) as Node3D
		if b:
			b.visible = false
	cam.global_position = xf * heli.def.cockpit_eye
	cam.look_at(xf * (heli.def.cockpit_eye + Vector3(0, -0.6, -4.0)), Vector3.UP)
	cam.fov = 75.0
	await _save("cockpit")
	# the CPG's seat (the gunner's eye, his own body hidden as in the gunner view)
	for n in heli.def.cockpit_hide:
		var b := heli.model.find_child(n, true, false) as Node3D
		if b:
			b.visible = true
	var cpg := heli.model.find_child("DoorGunner_L", true, false) as Node3D
	if cpg:
		cpg.visible = false
	var eye: Vector3 = heli.def.gun["eye"]
	cam.global_position = xf * eye
	cam.look_at(xf * (eye + Vector3(0, -0.9, -4.0)), Vector3.UP)
	await _save("cpg")
	# looking back over the CPG at the pilot, and down into both cockpits from outside
	if cpg:
		cpg.visible = true
	cam.global_position = xf * Vector3(0.0, 2.35, -3.05)
	cam.look_at(xf * Vector3(0.0, 2.2, -1.0), Vector3.UP)
	await _save("look_back")
	cam.fov = 50.0
	cam.global_position = xf * Vector3(-2.6, 3.6, -3.4)
	cam.look_at(xf * Vector3(0.0, 1.9, -1.7), Vector3.UP)
	await _save("pit_outside")
	quit()

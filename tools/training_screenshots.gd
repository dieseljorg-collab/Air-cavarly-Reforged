extends SceneTree
## Screenshots of TRAINING and the tilt setup panel (writes /tmp/shots/training_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/training_screenshots.gd

func _save(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/training_%s.png" % name)
	print("saved ", name)


func _initialize() -> void:
	_main.call_deferred()


func _hover_at(world: Node3D, heli: Helicopter, x: float, z: float, agl: float, heading := 0.0) -> void:
	heli.fm.reset(Vector3(x, world.ground_height(Vector3(x, 0, z)) + agl, z), heading)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.hover.engage(heli.fm)
	heli.hover.target_height = agl


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	MissionMenu.training = true
	var menu: MissionMenu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	menu._pick = 0
	await _save("menu")
	menu._pick = 4
	await _save("menu_gunnery")
	menu.queue_free()

	# lesson 1, in a hover over the pad: the panel shows the step and the instructor's tip
	MissionDirector.selected = "train_hover"
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _save("unused", 5)
	var dir: MissionDirector = world.get_node("Mission")
	var heli: Helicopter = world.get_node("BlackHawk")
	_hover_at(world, heli, 0, 0, 5.0)
	for i in 60 * 3:
		await physics_frame
	heli.hover.disengage()        # the lesson doesn't count AUTO HOVER
	heli.controls.collective = heli.fm.collective
	for i in 60 * 3:
		await physics_frame
	print("step: ", dir.logic.active().get("text", ""), " / ", dir.logic.active().get("note", ""))
	await _save("hover_lesson", 10)
	# the tilt setup panel with the new rows
	heli.controls.open_calibration(true)
	await _save("tilt_setup", 10)
	heli.controls.open_calibration(false)
	world.queue_free()
	await _save("unused", 3)

	# lesson 5 on the range, three boards already down
	MissionDirector.selected = "train_gunnery"
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _save("unused", 5)
	dir = world.get_node("Mission")
	heli = world.get_node("BlackHawk")
	var rg := dir.range_targets
	var c := TrainingDefs.range_center()
	world.settle_map(Vector3(c.x, 0, c.y))
	for i in 3:
		rg._drop(i)
	_hover_at(world, heli, c.x, c.y + 110.0, 18.0)
	for i in 60 * 4:
		await physics_frame
	print("step: ", dir.logic.active().get("text", ""), " / ", dir.logic.active().get("note", ""))
	await _save("gunnery", 10)
	quit()

extends SceneTree
## Screenshot of a CSAR event (writes /tmp/shots/csar_*.png): the wreck with its crew and
## violet smoke, seen from the rescue aircraft coming in, with the DOWNED CREW mark.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/csar_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/csar_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var csar: CsarDirector = world.get_node("CSAR")
	world.get_node("AirDefense").set_physics_process(false)
	var site := csar.start_event(Vector2(1700, 1200))
	for e in site.hunters:
		e.pos = Vector3(5000, 0, 5000)      # keep them out of the picture
	var at := site.at + Vector3(-25, 35, 120)
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.set_physics_process(false)
	heli.global_position = at
	heli.rotation = Vector3(0, deg_to_rad(-12), 0)
	world.settle_map(at)
	site._physics_process(0.1)       # in sight: violet smoke
	for i in 30:
		await process_frame
	await _shot("crash_site", 150)
	quit()

extends SceneTree
## Screenshots of medevac calls (writes /tmp/shots/medevac_*.png): a convoy hit by an IED with
## green smoke and the MEDEVAC mark seen from the aircraft coming in; landed by them with the
## wounded being carried over; and the mission briefing.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/medevac_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/medevac_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var med: MedevacDirector = world.get_node("Medevac")
	world.get_node("AirDefense").set_physics_process(false)
	var site := med.start_event("convoy", Vector2(-1800, -650))
	var at := site.at + Vector3(-30, 40, 140)
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.set_physics_process(false)
	heli.global_position = at
	heli.rotation = Vector3(0, deg_to_rad(-10), 0)
	world.settle_map(at)
	site.step(0.1)       # in sight: green smoke
	for i in 30:
		await process_frame
	await _shot("convoy_inbound", 150)
	world.settle_map(site.at)
	# landed beside them: the buddies carry the wounded over
	var land := site.at + Vector3(35, 0, 30)
	land.y = battle.ground_y(land)
	heli.fm.reset(land)
	heli.global_position = land
	heli.set_physics_process(true)
	for i in 900:
		await physics_frame
		var carrying := false
		for e in site.escorts:
			carrying = carrying or (e.carrying != null and e.carrying.carried_by == e)
		if carrying:
			break
	var cam := Camera3D.new()
	world.add_child(cam)
	var look := (site.at + land) * 0.5
	var cp := look + Vector3(30, 0, 45)
	cp.y = battle.ground_y(cp) + 14.0
	cam.global_position = cp
	cam.look_at(look + Vector3(0, 1, 0))
	cam.current = true
	await _shot("loading", 20)
	quit()

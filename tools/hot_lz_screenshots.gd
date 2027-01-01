extends SceneTree
## Screenshots of a hot LZ dust-off (writes /tmp/shots/hot_lz_*.png), the test mission "Hot LZ":
## coming in with the HOT LZ and ENEMY marks and the radio call; sitting on the LZ with the door
## gunners hosing the enemy line while the wounded are carried over.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/hot_lz_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/hot_lz_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	load("res://tests/sample_missions.gd").add()
	MissionDirector.selected = "t_hot"
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var md: MissionDirector = world.get_node("Mission")
	var site: MedevacSite = md.medevac_sites[0]
	var hot := site.hot
	world.get_node("AirDefense").set_physics_process(false)
	# 1. inbound from the south-west, the enemy line ahead beyond the smoke
	var at := site.at - hot.sector * 700.0 + Vector3(0, 70, 0)
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.set_physics_process(false)
	heli.global_position = at
	var to := site.at - at
	heli.rotation = Vector3(0, atan2(-to.x, -to.z), 0)
	world.settle_map(at)
	site.step(0.1)
	for i in 30:
		await process_frame
	await _shot("inbound", 150)
	# 2. on the LZ, the gunners suppressing
	world.get_node("AirDefense").set_physics_process(true)
	var land := site.at - hot.sector * 25.0 + hot.sector.cross(Vector3.UP) * 20.0
	land.y = battle.ground_y(land)
	world.settle_map(land)
	heli.fm.reset(land)
	heli.global_position = land
	heli.rotation = Vector3(0, atan2(hot.sector.z, -hot.sector.x), 0)   # side door to the enemy
	heli.set_physics_process(true)
	for i in 600:
		await physics_frame
		var carrying := false
		for e in site.escorts:
			carrying = carrying or (e.carrying != null and e.carrying.carried_by == e)
		if carrying and i > 240:
			break
	var cam := Camera3D.new()
	world.add_child(cam)
	var look := land + hot.sector * 60.0
	var cp := land - hot.sector * 28.0 + hot.sector.cross(Vector3.UP) * 18.0
	cp.y = battle.ground_y(cp) + 7.0
	cam.global_position = cp
	cam.look_at(look + Vector3(0, 2, 0))
	cam.current = true
	await _shot("on_the_lz", 20)
	quit()

extends SceneTree
## The Marine's weapons in first person: per class at the hip, through each sight, mid-reload,
## at a run and firing. Writes /tmp/shots/mw_<class>_<what>.png.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/marine_weapon_shots.gd -- [classes...]
var world: Node3D
var md: MarineDirector


func _initialize() -> void:
	GameSettings.ensure_loaded()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = true
	MarineDirector.class_id = "rifleman"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(name: String) -> void:
	await _wait(3)
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/mw_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	await _wait(10)
	md = world.get_node("Marine")
	for n in ["AirDefense", "RadioCalls", "EnemyAir"]:
		var nd := world.get_node_or_null(n)
		if nd:
			nd.process_mode = Node.PROCESS_MODE_DISABLED
	md.set_physics_process(false)
	md.heli.set_physics_process(false)
	var m := md.marine
	# out on the ground beside the pad, looking out over the valley
	var at := md.heli.global_position + Vector3(14, 0, -10)
	m.state = SoldierBrain.State.GUARD
	m.pos = Vector3(at.x, md.battle.ground_y(at), at.z)
	md.battle._seat_of.erase(m.id)
	md.cam.leave_aircraft()
	md.cam.yaw = 2.4
	md.cam.pitch = -0.04
	world.settle_map(m.pos)
	await _wait(30)
	var classes := OS.get_cmdline_user_args()
	if classes.is_empty():
		classes = ["rifleman", "grenadier", "autorifleman", "marksman", "aircrew"]
	for cid: String in classes:
		m.set_class(cid)
		m.aiming = false
		md.cam.vm.sight_index = 0
		await _wait(20)
		await _shot(cid + "_hip")
		for i in md.cam.vm.sights().size():
			md.cam.vm.sight_index = i
			m.aiming = true
			await _wait(40)
			await _shot("%s_ads_%s" % [cid, md.cam.vm.sight()])
		m.aiming = false
		md.cam.vm.sight_index = 0
		await _wait(25)
		m.mag = 3
		m.reload()
		var total := float(m.stat("reload"))
		for p in [0.2, 0.34, 0.56, 0.7]:
			while m.reload_progress() >= 0.0 and m.reload_progress() < p:
				m.update(1.0 / 60.0, md.battle)
				await process_frame
			await _shot("%s_reload_%d" % [cid, int(p * 100)])
		m._reload = 0.0
		await _wait(20)
		md.ui._running = true
		md.ui._stick = Vector2(0, 1)
		for i in 40:
			m.update(1.0 / 60.0, md.battle)
			await process_frame
		await _shot(cid + "_run")
		md.ui._running = false
		md.ui._stick = Vector2.ZERO
		m.update(1.0 / 60.0, md.battle)
		await _wait(25)
		m.shots += 1
		await process_frame
		await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/mw_%s_fire.png" % cid)
		await _wait(20)
	MarineDirector.on = false
	quit()

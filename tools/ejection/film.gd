extends SceneTree
## Pictures of an ejection in the game itself, one for each time given (seconds after the handle is pulled).
##   xvfb-run -a godot --path . --resolution 1280x720 --fixed-fps 60 -s tools/ejection/film.gd -- <folder> <jet> <air|parked|low> <s,s,...> [yaw=.. pitch=.. dist=..] [hud]
## The picture is the game's own, unless yaw, pitch (degrees) or dist (m) put the camera elsewhere round him.

func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var own := {}
	for s in a.slice(4):
		if s.contains("="):
			own[s.get_slice("=", 0)] = float(s.get_slice("=", 1))
	RenderingServer.render_loop_enabled = false       # only the pictures are drawn; needs --fixed-fps
	MissionDirector.selected = ""
	CampaignDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var seats: Ejection = world.get_node("Ejection")
	(world.get_node("FobService") as FobService).swap_to.call(a[1])
	for i in 20:
		await process_frame
	if a[2] != "parked":
		var at := heli.fm.pos + Vector3(-700, 0, 300)
		at.y = float(heli.fm.ground_height.call(at)) + (260.0 if a[2] == "air" else 60.0)
		heli.fm.reset(at, 40.0)
		heli.fm.on_ground = false
		heli.fm.engine_on = true
		heli.fm.rpm = 1.0
		heli.fm.pos = at
		heli.fm.vel = -heli.fm.basis.z * 150.0
		heli.gear_target = 1.0
		heli.fm.gear_up = true
		heli.anim.set_value(heli.def.gear_clip, 1.0)
		heli.controls.collective = 0.8
		for i in 6:
			await physics_frame
	seats.start()
	var want := Array(a[3].split_floats(","))
	var k := 0
	var evade: EvadeDirector = world.get_node("Evade")
	var t := 0.0
	while k < want.size():
		await process_frame
		t += 1.0 / 60.0
		if t < want[k]:
			if t > want[k] - 0.07: RenderingServer.render_loop_enabled = true
			continue
		if not own.is_empty() and seats.cam:
			seats.set_process(false)
			seats._yaw = deg_to_rad(own.get("yaw", 37.0))
			seats._pitch = deg_to_rad(own.get("pitch", -6.0))
			seats._film(0.0)
			var focus := seats.cam.global_position - seats.cam.global_basis.z * seats._dist
			seats.cam.global_position = focus + seats.cam.global_basis.z * float(own.get("dist", seats._dist))
			RenderingServer.render_loop_enabled = true
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("%s/%s_%02d.jpg" % [a[0], a[1], k], 0.92)
		seats.set_process(true)
		k += 1
		RenderingServer.render_loop_enabled = false
		print("shot %d at %.2f %s" % [k, t, seats.men[0].stage if not seats.men.is_empty() else "-"])
	quit()

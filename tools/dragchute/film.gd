extends SceneTree
## The drag chute in the game: a rollout on the runway, seen from outside. Then it is let go.
##   xvfb-run -a godot --fixed-fps 60 --path . --resolution 1280x720 -s res://tools/dragchute/film.gd -- <folder> [aircraft] [night]


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	GameSettings.ensure_loaded()
	FramePace.hold = true
	FramePace.level = 0
	GameSettings.aircraft_id = a[1] if a.size() > 1 else "f104"
	GameSettings.with_enemies = false
	GameSettings.time_id = "night" if "night" in a else "day"
	change_scene_to_file("res://scenes/main.tscn")
	for i in 20: await process_frame
	var world := current_scene
	var h: Helicopter = world.get_children().filter(func(n: Node) -> bool: return n is Helicopter)[0]
	var w := h.wings()
	var cam := Camera3D.new()
	cam.far = 9000.0
	world.add_child(cam)
	RenderingServer.render_loop_enabled = false      # needs --fixed-fps: only the frames before a picture are drawn
	w.engine_on = true
	w.rpm = 1.0
	w.collective = 0.0
	w.vel = -w.basis.z * 75.0
	h.controls.action.emit("drag_chute")
	var t := 0.0
	var marks := [[0.35, Vector3(-9, 2.2, 14), "a_door"], [0.72, Vector3(-9, 2.2, 15), "b_line"], [1.05, Vector3(-9, 2.2, 16), "c_squid"], [1.9, Vector3(-10.5, 3.0, 17), "d_full"], [3.0, Vector3(3, 2.6, 21), "e_rear"], [3.6, Vector3(-3.5, 0.7, 7.5), "f_bay"], [5.0, Vector3(14, 6, -14), "g_front"]]
	var n := 0
	while n < marks.size():
		await process_frame
		t += 1.0 / 60.0
		if t >= marks[n][0]:
			await _shot(cam, h, marks[n][1], Vector3(0, 1.7, 6.0 if marks[n][2] != "f_bay" else 4.2), "%s/%s.png" % [a[0], marks[n][2]])
			t += 2.0 / 60.0
			n += 1
	for k in 900:
		await process_frame
		if w.vel.length() < 3.0: break
	for k in 90: await process_frame
	await _shot(cam, h, Vector3(-9, 3.0, 17), Vector3(0, 1.0, 7.0), a[0] + "/h_limp.png")
	h.controls.action.emit("drag_chute")
	w.vel = -w.basis.z * 6.0
	for k in 20: await process_frame
	await _shot(cam, h, Vector3(-9, 3.0, 17), Vector3(0, 1.0, 7.0), a[0] + "/i_gone.png")
	w.collective = 0.3
	for k in 160: await process_frame
	await _shot(cam, h, Vector3(-7, 3.0, 24), Vector3(0, 1.0, 10.0), a[0] + "/j_lying.png")
	print("drag_chute ", h.drag_chute.state, " at ", h.global_position, " wrote all")
	quit()


func _shot(cam: Camera3D, h: Helicopter, from: Vector3, to: Vector3, path: String) -> void:
	RenderingServer.render_loop_enabled = true
	for k in 2:
		cam.fov = 36.0
		cam.look_at_from_position(h.global_transform * from, h.global_transform * to)
		cam.make_current()
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false

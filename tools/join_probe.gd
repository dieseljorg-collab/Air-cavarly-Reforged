extends SceneTree
## Draw calls of the player's aircraft with and without AircraftJoin, and a picture of each to
## compare (needs the renderer):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . \
##       --resolution 1280x720 --script res://tools/join_probe.gd -- uh1y [cockpit] [out=/tmp/join]

var out := "/tmp/join"
var ids: Array = []
var cockpit := false


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	FramePace.hold = true
	FramePace.level = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("shadow="):
			AircraftJoin.SHADOW_DETAIL = float(a.substr(7))
		elif a == "cockpit":
			cockpit = true
		else:
			ids.append(a)
	DirAccess.make_dir_recursive_absolute(out)
	AircraftJoin.enabled = false
	GameSettings.aircraft_id = ids[0]
	var w: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w)
	for i in 10:
		await process_frame
	var h: Helicopter = w.get_node("BlackHawk")
	var layers: Array = w.find_children("*", "CanvasLayer", true, false)
	for l: CanvasLayer in layers:
		l.visible = false
	for id: String in ids:
		if h.def.id != id:
			h.change_aircraft(AircraftDef.by_id(id))
		var cam: HeliCamera = w.get_viewport().get_camera_3d()
		cam.apply_aircraft()
		if cockpit:
			cam.mode = HeliCamera.Mode.COCKPIT
		AircraftJoin.enabled = false
		for i in 6:
			await process_frame
		var a := await _shot(w, h, "%s/%s_before.png" % [out, id])
		var j := AircraftJoin.of(h.model)
		AircraftJoin.enabled = true
		var t0 := Time.get_ticks_msec()
		var worst := 0
		var n := 0
		while not j.joined() and n < 600:
			var t := Time.get_ticks_usec()
			j._process(0.1)
			worst = maxi(worst, Time.get_ticks_usec() - t)
			OS.delay_msec(2)
			n += 1
		var ms := Time.get_ticks_msec() - t0
		var b := await _shot(w, h, "%s/%s_after.png" % [out, id])
		for i in 90:
			await process_frame
		print("%-10s aircraft draws %d -> %d, triangles %d -> %d, joined %s in %d ms (longest step %d us), still joined %s, learnt %s" % [
			id, a.x, b.x, a.y, b.y, j._joined.size(), ms, worst, j.joined(), AircraftJoin._learned.get(j.key, {}).keys()])
	quit()


func _shot(w: Node3D, h: Helicopter, path: String) -> Vector2i:
	for i in 3:
		await process_frame
	var with := _count()
	await RenderingServer.frame_post_draw
	w.get_viewport().get_texture().get_image().save_png(path)
	h.visible = false
	for i in 3:
		await process_frame
	var without := _count()
	h.visible = true
	await process_frame
	return with - without


func _count() -> Vector2i:
	return Vector2i(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))

extends SceneTree
## What a full cockpit costs: draw calls, triangles and script time per frame in the pilot's view,
## with the plain panel and with the full one.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/pit_probe.gd -- uh60

func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.ensure_loaded()
	FramePace.hold = true
	FramePace.level = 0
	GameSettings.aircraft_id = args[0] if args.size() > 0 else "uh60"
	change_scene_to_file("res://scenes/main.tscn")
	for i in 6: await process_frame
	var full: FullPit = current_scene.get_node("FullPit")
	full.controls.action.emit("engine")
	full.cam.cycle_view()
	for i in 200:
		await process_frame
		if full.shown: break
	for i in 60: await process_frame
	await _count("full panel", full)
	full.set_process(false)
	full._show(false)
	for i in 10: await process_frame
	await _count("plain panel", full)
	full.set_process(true)
	for i in 5: await process_frame
	# script time, worst case: every physics step and frame of the shown cockpit
	var n := 600
	var a := Time.get_ticks_usec()
	for k in n: full._physics_process(1.0 / 60.0)
	var b := Time.get_ticks_usec()
	for k in n: full._process(1.0 / 60.0)
	var c := Time.get_ticks_usec()
	print("systems %.3f ms per 60 Hz step, pictures %.3f ms per frame (this machine)" % [(b - a) / 1000.0 / n, (c - b) / 1000.0 / n])
	quit()


func _count(what: String, _full: FullPit) -> void:
	var d := 0
	var p := 0
	var o := 0
	for i in 20:
		await process_frame
		d += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		p += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		o += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	print("%s: %d draw calls, %d triangles, %d objects, video memory %d MB" % [what, d / 20, p / 20, o / 20, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)])

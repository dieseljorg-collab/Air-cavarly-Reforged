extends SceneTree
## The full cockpit in the real game: world, helicopter, screen buttons. Starts the engines by the
## checklist or by the MENU and writes /tmp/shots/pit_<name>.png.
## xvfb-run -a -s "-screen 0 1680x720x24" godot --rendering-driver opengl3 --path . --resolution 1680x720 --script res://tools/full_pit_shots.gd -- uh60 [menu] [germany]

func _initialize() -> void:
	_go.call_deferred()


func _shot(n: String) -> void:
	for i in 3: await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/pit_%s.png" % n)
	print("shot ", n)


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	GameSettings.ensure_loaded()
	FramePace.hold = true                 # the full resolution, however slow this machine is
	FramePace.level = 0
	GameSettings.aircraft_id = args[0] if args.size() > 0 else "uh60"
	if "germany" in args: GameSettings.map_id = "germany"      # not saved
	change_scene_to_file("res://scenes/main.tscn")
	for i in 6: await process_frame
	var world := current_scene
	var full: FullPit = world.get_node("FullPit")
	full.cam.cycle_view()
	full.controls.tilt_available = true
	for i in 40:
		await process_frame
		if full.shown: break
	print("shown ", full.shown, " id ", full.id)
	await _shot("cold")
	for v: String in PitTouch.VIEWS[full.id]:
		full.touch._press_button("see_" + v)
		for i in 60: await process_frame
		await _shot(v.to_lower())
	if "menu" in args:
		full.controls.action.emit("engine")
	else:
		full.touch._press_button("show")
	for i in 60: await process_frame
	await _shot("show")
	if not full.heli.fm.engine_on: full.controls.action.emit("engine")
	for i in 240: await process_frame
	full.touch.card = false
	for v: String in PitTouch.VIEWS[full.id]:
		full.touch._press_button("see_" + v)
		for i in 60: await process_frame
		await _shot("run_" + v.to_lower())
	quit()

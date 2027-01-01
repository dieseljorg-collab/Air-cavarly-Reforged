extends SceneTree
## The full cockpit in the real game: world, helicopter, screen buttons. Starts the engines by the
## checklist or by the MENU and writes /tmp/shots/pit_<name>.png.
## xvfb-run -a -s "-screen 0 1680x720x24" godot --rendering-driver opengl3 --path . --resolution 1680x720 --script res://tools/full_pit_shots.gd -- uh60 [menu] [germany] [night] [fly] [run] [quick] [see=FRONT,PANEL]
## night: in the dark. fly (jets): in the air, low over the country. run: skips the pictures with the engines off.
## quick: draws only what it saves; needs --fixed-fps 60 in front of --script.

var quick := Array(OS.get_cmdline_user_args()).has("quick")
var sight: PackedStringArray


func _initialize() -> void:
	_go.call_deferred()


func _views(id: String) -> Array:
	return Array(sight) if not sight.is_empty() else PitTouch.VIEWS[id].keys()


func _shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4: await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/pit_%s.png" % n)
	print("shot ", n)
	# waiting is not drawn; only right while --fixed-fps 60 gives every frame its 1/60 s
	RenderingServer.render_loop_enabled = not quick


func _go() -> void:
	var args := OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	GameSettings.ensure_loaded()
	FramePace.hold = true                 # the full resolution, however slow this machine is
	FramePace.level = 0
	GameSettings.aircraft_id = args[0] if args.size() > 0 else "uh60"
	if "germany" in args: GameSettings.with_enemies = false      # not saved
	GameSettings.time_id = "night" if "night" in args else "day"
	for a: String in args:
		if a.begins_with("see="): sight = a.trim_prefix("see=").split(",")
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
	if not "run" in args:
		await _shot("cold")
		for v: String in _views(full.id):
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
	if "fly" in args:
		var fm := full.heli.fm
		var to: Vector2 = MapLayout.VILLAGES[0]["center"]
		var from := to + Vector2(0, 5200)
		fm.call("start_flying", Vector3(from.x, float(fm.ground_height.call(Vector3(from.x, 0, from.y))) + 420.0, from.y), 0.0, 190.0)
		full.controls.action.emit("gear")
		world.settle_map(fm.pos)
		for i in 200: await process_frame
	for a: String in args:                # put=rad_mode:GM sets one switch first
		if a.begins_with("put="): full.sys.put(a.trim_prefix("put=").get_slice(":", 0), a.get_slice(":", 1))
	for v: String in _views(full.id):
		full.touch._press_button("see_" + v)
		for i in 60: await process_frame
		await _shot("run_" + v.to_lower())
	quit()

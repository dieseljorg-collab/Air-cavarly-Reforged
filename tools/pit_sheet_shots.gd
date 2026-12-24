extends SceneTree
## The display sheet of a full cockpit, page after page. args: id, key,key;key,key...
func _initialize() -> void: _go.call_deferred()
func _go() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = args[0]
	change_scene_to_file("res://scenes/main.tscn")
	for i in 6: await process_frame
	var full: FullPit = current_scene.get_node("FullPit")
	full.cam.cycle_view()
	for i in 60:
		await process_frame
		if full.shown: break
	full.controls.action.emit("engine")
	while not full.sys.displays(): await process_frame
	for i in 240: await process_frame
	var n := 0
	for set: String in args[1].split(";"):
		for k in set.split(",", false): full.sys.press(k)
		for i in 45: await process_frame
		full.screens.sheet.get_viewport().get_texture().get_image().save_png("/tmp/shots/sheet_%s_%d.png" % [args[0], n])
		n += 1
	print("done"); quit()

extends SceneTree
## The same two views at each SETTINGS > GRAPHICS level, with the FPS counter on
## (writes /tmp/shots/graphics_<view>_<level>.png and prints the draw calls):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 \
##     --script res://tools/graphics_screenshots.gd -- medium
## GL on a software rasteriser: the FPS shown means nothing, the picture and draw calls do.
var world: Node3D
var level := "medium"


func _initialize() -> void:
	OS.low_processor_usage_mode_sleep_usec = 0
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		level = args[0]
	GameSettings.ensure_loaded()
	GameSettings.graphics_id = level
	GameSettings.show_fps = true
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _shot(cam: Camera3D, pos: Vector3, look: Vector3, name: String) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	world.settle_map(pos)
	for i in 40:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/graphics_%s_%s.png" % [name, level])
	print("%s %s: %d draw calls" % [name, level, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	var cam: Camera3D
	for c in world.get_children():
		if c is Camera3D:
			cam = c
			c.set_process(false)
			c.set_physics_process(false)
	var t: Terrain = world.terrain
	await _shot(cam, Vector3(-9, 5, 16), Vector3(0, 2, -2), "pad")
	await _shot(cam, Vector3(-1040, t.height(-1040, -560) + 60, -560), Vector3(-1187, 0, -731), "village")
	quit()

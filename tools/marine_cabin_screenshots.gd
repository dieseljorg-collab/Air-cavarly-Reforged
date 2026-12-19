extends SceneTree
## The Marine's first-person view from the cabin door of each transport, looking out, forward,
## aft and down, on the pad with the squad aboard. Writes /tmp/shots/cabin_<id>_<look>.png.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/marine_cabin_screenshots.gd -- [ids]
func _initialize() -> void:
	GameSettings.ensure_loaded()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _main() -> void:
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty():
		ids = MarineDirector.TRANSPORTS.duplicate()
	for id: String in ids:
		MarineDirector.on = true
		MarineDirector.class_id = "rifleman"
		MarineDirector.transport_id = id
		var world: Node3D = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		await _wait(10)
		var md: MarineDirector = world.get_node("Marine")
		for n in ["AirDefense", "RadioCalls"]:
			var nd := world.get_node_or_null(n)
			if nd:
				nd.process_mode = Node.PROCESS_MODE_DISABLED
		world.settle_map(md.heli.global_position)
		for i in 120:
			await physics_frame
		var out := -PI * 0.5 * md.door_side
		var looks := {"out": [0.0, -0.1], "fwd": [0.9, -0.1], "aft": [-0.9, -0.1], "down": [0.0, -0.9], "in_limit": [1.75, 0.0]}
		for look: String in looks:
			md.cam.rel_yaw = out + float(looks[look][0]) * -md.door_side
			md.cam.rel_pitch = looks[look][1]
			await _wait(6)
			root.get_viewport().get_texture().get_image().save_png("/tmp/shots/cabin_%s_%s.png" % [id, look])
			print("saved cabin_%s_%s" % [id, look])
		world.queue_free()
		await _wait(5)
	MarineDirector.on = false
	quit()

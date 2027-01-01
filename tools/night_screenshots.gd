extends SceneTree
## Dusk and night in the real scene: the base from a hover with and without the goggles, the
## landing light, an illumination flare over Haimbach, door-gun tracers. Writes
## /tmp/shots/night_<time>_<view>.png.
## Run (OpenGL, the Vulkan driver deadlocks on lavapipe), phone aspect 20:9:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/night_screenshots.gd -- night
var world: Node3D
var time := "night"
var heli: Helicopter
var hover_at := Vector3.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		time = args[0]
	GameSettings.ensure_loaded()
	GameSettings.weather_id = args[1] if args.size() > 1 else "clear"
	GameSettings.time_id = time
	GameSettings.wingmen = 0
	MissionDirector.selected = ""
	CampaignDirector.on = false
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame
		if heli and hover_at != Vector3.ZERO:
			_hold()


func _hold() -> void:
	var fm := heli.fm
	fm.engine_on = true
	fm.rpm = 1.0
	fm.collective = 0.55
	fm.pos = hover_at
	fm.vel = Vector3.ZERO
	fm.on_ground = false
	heli.global_position = hover_at


func _shot(name: String) -> void:
	await _wait(3)
	var path := "/tmp/shots/night_%s_%s.png" % [time, name]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved %s: %d draw calls" % [path,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _main() -> void:
	await _wait(5)
	heli = world.get_node("BlackHawk")
	var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
	var n: NightWorld = world.night
	print("time ", n.t["name"])
	# over the base, looking at it from the chase view
	hover_at = Vector3(0, 25, 90)
	heli.fm.reset(hover_at, 0.0)
	world.settle_map(hover_at)
	await _wait(120)
	await _shot("base_chase")
	n.set_nvg(true)
	await _wait(40)
	await _shot("base_chase_nvg")
	n.set_nvg(false)
	# the landing light at 8 m over the dirt outside the wire
	var f := MapLayout.approach_field()
	var gh: float = world.ground_height(Vector3(f.x, 0, f.y))
	hover_at = Vector3(f.x, gh + 10.0, f.y)
	heli.fm.reset(hover_at, 0.0)
	n._on_action("landing_light")
	await _wait(80)
	await _shot("landing_light")
	cam.cycle_view()                  # cockpit
	await _wait(20)
	await _shot("landing_light_cockpit")
	cam.cycle_view()
	cam.cycle_view()
	n._on_action("landing_light")
	# Haimbach from 150 m with a flare over it, then the goggles
	var q := MapLayout.SITES[0]["center"] as Vector2
	hover_at = Vector3(q.x - 420.0, 110.0, q.y)
	heli.fm.reset(hover_at, 90.0)     # facing east, at the village
	world.settle_map(hover_at)
	await _wait(90)
	print("window lamps: ", n.get_node_or_null("WindowLamps").multimesh.instance_count if n.get_node_or_null("WindowLamps") else 0)
	var eye := Camera3D.new()
	world.add_child(eye)
	eye.far = 6000.0
	eye.global_position = Vector3(q.x - 260.0, 90.0, q.y + 60.0)
	eye.look_at(Vector3(q.x, 0.0, q.y), Vector3.UP)
	eye.make_current()
	var lamps: MultiMeshInstance3D = n.get_node_or_null("WindowLamps")
	if lamps:
		var near := 0
		for i in lamps.multimesh.instance_count:
			var p := lamps.multimesh.get_instance_transform(i).origin
			if Vector2(p.x, p.z).distance_to(q) < 150.0:
				near += 1
				if near < 4:
					print("lamp ", p, " ground ", world.terrain.height(p.x, p.z), " on screen ", eye.unproject_position(p), " visible ", lamps.is_visible_in_tree(), " aabb ", lamps.get_aabb())
		print("lamps near Haimbach: ", near)
	await _shot("haimbach_dark")
	n._launch_flare(Vector3(q.x - 120.0, 200.0, q.y), Vector3.ZERO)
	n.flares[0]["age"] = 5.0
	await _wait(30)
	var fl: OmniLight3D = n.flares[0]["light"]
	print("flare at ", fl.global_position, " energy ", fl.light_energy, " visible ", fl.is_visible_in_tree(), " range ", fl.omni_range)
	await _shot("haimbach_flare")
	n.set_nvg(true)
	await _wait(10)
	await _shot("haimbach_flare_nvg")
	# tracers: a burst from the left door into the field
	for f2 in n.flares:
		f2["age"] = TimeOfDay.FLARE_BURN + 1.0
	await _wait(5)
	n.set_nvg(false)
	var bullets: Bullets = world.get_node("Bullets")
	var from := hover_at + Vector3(0, -1, 0)
	for i in 40:
		var dir := (Vector3(q.x, 0, q.y) - from).normalized()
		dir = (dir + Vector3(randf_range(-0.02, 0.02), randf_range(-0.02, 0.02), randf_range(-0.02, 0.02))).normalized()
		bullets.fire(from, dir, Vector3.ZERO, i % 3 == 0)
		await process_frame
	await _shot("tracers")
	eye.queue_free()
	quit()

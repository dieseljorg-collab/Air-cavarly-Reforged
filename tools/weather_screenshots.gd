extends SceneTree
## The weather in the real scene: for one preset, a low hover over dirt (brownout) from the
## chase and cockpit views, and the valley from height. Writes /tmp/shots/weather_<preset>_<view>.png.
## Run (OpenGL, the Vulkan driver deadlocks on lavapipe), phone aspect 20:9:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/weather_screenshots.gd -- dust
var world: Node3D
var preset := "dust"
var heli: Helicopter
var hover_at := Vector3.ZERO


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		preset = args[0]
	GameSettings.ensure_loaded()
	GameSettings.weather_id = preset
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame
		if heli and hover_at != Vector3.ZERO:
			_hold()


## Hold the aircraft in a hover at `hover_at` with the rotor turning and hover power on.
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
	var path := "/tmp/shots/weather_%s_%s.png" % [preset, name]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved %s: %d draw calls, brownout %.2f, whiteout %.2f" % [path,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		world.weather.brownout, world.weather.whiteout])


func _main() -> void:
	await _wait(5)
	heli = world.find_children("*", "Helicopter", true, false)[0]
	var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
	var w: Weather = world.weather
	print("weather ", w.w["name"], " wind ", WeatherDef.report(w.wind))
	# a dirt field outside the wire, 4 m up
	var f := MapLayout.approach_field()
	var gh: float = world.ground_height(Vector3(f.x, 0, f.y))
	hover_at = Vector3(f.x, gh + 4.0, f.y)
	heli.fm.reset(hover_at, 0.0)
	await _wait(240)
	await _shot("brownout_chase")
	cam.cycle_view()                  # cockpit
	await _wait(20)
	await _shot("brownout_cockpit")
	cam.cycle_view()
	cam.cycle_view()                  # back to chase
	# the dust cloud from outside, 70 m off
	cam.set_process(false)
	cam.global_position = hover_at + Vector3(40, 8, 30)
	cam.look_at(hover_at, Vector3.UP)
	await _wait(30)
	var rd: GPUParticles3D = world.weather._rotor_dust
	print("rotor dust at ", rd.global_position, " emitting ", rd.emitting, " ratio ", rd.amount_ratio, " hover ", hover_at, " visible ", rd.is_visible_in_tree())
	await _shot("brownout_outside")
	cam.set_process(true)
	# up and away: the valley from height, looking north up it
	hover_at = Vector3(0, 120, 300)
	heli.fm.reset(hover_at, 0.0)
	await _wait(200)
	cam.set_process(false)
	cam.global_position = Vector3(40, 140, 420)
	cam.look_at(Vector3(0, 60, -900), Vector3.UP)
	await _shot("valley")
	if float(w.w["cloud_base"]) > 0.0:
		var base := float(w.w["cloud_base"])
		cam.global_position = Vector3(300, base + float(w.w["cloud_depth"]) + 90.0, 600)
		cam.look_at(Vector3(0, base, -800), Vector3.UP)
		await _shot("above_deck")
		cam.global_position = Vector3(200, base - 50.0, 400)
		cam.look_at(Vector3(0, base + 20.0, -600), Vector3.UP)
		await _shot("under_deck")
		cam.set_process(true)
		hover_at = Vector3(0, base + float(w.w["cloud_depth"]) * 0.5, 300)
		# find a thick patch to sit in
		for i in 60:
			var p := Vector3(-1500 + i * 50.0, hover_at.y, 300)
			if w.cloud_density(p.x, p.z) > 0.8:
				hover_at = p
				break
		heli.fm.reset(hover_at, 0.0)
		await _wait(120)
		await _shot("in_cloud")
	quit()

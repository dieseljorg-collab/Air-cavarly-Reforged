extends SceneTree
## Pictures of the reconnaissance missions: xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3
## --path . --resolution 1600x720 --script res://tools/recon_screenshots.gd -- <folder> [menu|home|sight|guided ...]

var out := "/tmp/recon"
var want: Array = []
var w: Node3D
var heli: Helicopter
var director: MissionDirector


func _initialize() -> void:
	_main.call_deferred()


func _wants(what: String) -> bool:
	return want.is_empty() or what in want


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
		want = Array(args).slice(1)
	DirAccess.make_dir_recursive_absolute(out)
	Engine.max_physics_steps_per_frame = 30
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	if _wants("menu"):
		MissionDirector.selected = "eyes_border"
		var t := (load("res://scenes/menu.tscn") as PackedScene).instantiate()
		root.add_child(t)
		for i in 30:
			await process_frame
		await _shot("menu")
		t.queue_free()
		await process_frame
	if _wants("home") or _wants("sight"):
		await _start("eyes_border")
		if _wants("home"):
			await _run(1.0)
			await _shot("home")
		if _wants("sight"):
			var g: Dictionary = director.recon._targets()[0]
			await _look_at(g, 1500.0, 34.0, 2)
			await _run(1.2)
			await _shot("identifying")
			await _run(3.0)
			director.recon.fire.call_fire()
			await _run(1.0)
			await _shot("called")
			var bursts := [0]
			(w.get_node("Battlefield") as Battlefield).blast.connect(func(_at: Vector3) -> void: bursts[0] += 1)
			while bursts[0] < 6:
				await process_frame
			await _run(0.15)
			await _shot("falling")
			await _run(12.0)
			await _shot("after")
	if _wants("guided"):
		await _start("tank_hunt")
		var g: Dictionary = director.recon._targets()[1]
		await _look_at(g, 1500.0, 34.0, 2)
		await _run(4.0)
		director.recon.fire.call_fire()
		await _run(5.0)
		await _shot("guided")
		while not director.recon.fire.rounds.is_empty():
			await process_frame
		await _run(0.25)
		await _shot("guided_hit")
	quit()


func _start(id: String) -> void:
	if w:
		w.queue_free()
		await process_frame
	MissionDirector.selected = id
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	for i in 6:
		await process_frame
	heli = w.get_node("BlackHawk")
	director = w.get_node("Mission")
	w.get_node("AirDefense").set_physics_process(false)      # nobody shoots at the photographer


func _look_at(g: Dictionary, far: float, up: float, zoom: int) -> void:
	var at: Vector3 = g["center"]
	var ground: Terrain = CombatMath.ground
	for k in 48:
		var d := Vector2.from_angle(PI + k * TAU / 48.0) * far
		var p := Vector3(at.x + d.x, 0, at.z + d.y)
		p.y = ground.height(p.x, p.z) + up
		if not ground.clear_line(at + Vector3(0, 1, 0), p):
			continue
		var to := at - p
		heli.fm.reset(p, rad_to_deg(atan2(to.x, -to.z)))
		heli.fm.on_ground = false
		heli.fm.engine_on = true
		heli.fm.rpm = 1.0
		heli.global_position = p
		director.controls.collective = 0.5
		heli.fm.collective = 0.5
		break
	w.settle_map(heli.global_position)
	heli.set_sight(true)
	heli.sight.zoom = zoom
	for v: VehicleBrain in ReconDirector._living(g):
		heli.sight.look_at_point(v.pos + Vector3(0, 1.2, 0))
		await _run(0.1)
		if heli.sight.on_vehicle:
			break


func _run(seconds: float) -> void:
	var t := director.logic.time
	while director.logic.time - t < seconds:
		await process_frame


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, id])
	print("saved ", id)

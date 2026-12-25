extends SceneTree
## Pictures of the night raids: xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path .
## --resolution 1600x720 --script res://tools/raid_screenshots.gd -- <folder> [home|flight|team|blast|dawn ...]

var out := "/tmp/raid"
var want: Array = []
var w: Node3D
var heli: Helicopter
var battle: Battlefield
var director: MissionDirector
var raid: RaidDirector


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
	MissionDirector.selected = "scud_hunters"
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	for i in 6:
		await process_frame
	heli = w.get_node("BlackHawk")
	battle = w.get_node("Battlefield")
	director = w.get_node("Mission")
	raid = director.raid
	if _wants("home"):
		await _run(1.0)
		await _shot("home")
	if _wants("flight"):
		_fly(Vector3(26300, 0, -21700), 90.0, 28.0)
		await _run(0.6)
		await _shot("flight")
	if _wants("dawn"):
		_fly(Vector3(26300, 0, -21700), 90.0, 40.0)
		for k: float in [0.4, 1.0]:
			NightWorld.current.set_nvg(k < 0.9)
			NightWorld.current.set_dawn(k)
			await _run(0.3)
			await _shot("dawn_%d" % int(k * 10))
		NightWorld.current.set_dawn(0.0)
	if _wants("team") or _wants("blast"):
		var at := Vector2(GermanyMissions.OWL)
		var p := Vector3(at.x, 0, at.y)
		p.y = w.ground_height(p)
		heli.fm.reset(p, 60.0)
		heli.global_position = p
		w.settle_map(p)
		NightWorld.current.set_nvg(true)
		director.controls.collective = 0.0
		heli.fm.collective = 0.0
		await _run(1.5)
		battle.request_drop()
		await _run(9.0)
		await _shot("team")
	if _wants("blast"):
		var cam := Camera3D.new()
		cam.far = 9000.0
		w.add_child(cam)
		cam.global_position = raid.target + Vector3(-60, 16, 55)
		cam.look_at(raid.target + Vector3(0, 3, 0))
		cam.current = true
		w.settle_map(raid.target)
		await _run(0.5)
		await _shot("scuds")
		raid._blow_up()
		await _run(0.85)
		NightWorld.current.set_nvg(false)
		await _shot("blast")
	quit()


func _fly(p: Vector3, heading: float, up: float) -> void:
	p.y = w.ground_height(p) + up
	heli.fm.reset(p, heading)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.global_position = p
	director.controls.collective = 0.55
	heli.fm.collective = 0.55
	heli.fm.vel = Vector3(sin(deg_to_rad(heading)), 0, -cos(deg_to_rad(heading))) * 25.0
	w.settle_map(p)


func _run(seconds: float) -> void:
	var t := director.logic.time
	while director.logic.time - t < seconds:
		await process_frame


func _shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, id])
	print("saved ", id)

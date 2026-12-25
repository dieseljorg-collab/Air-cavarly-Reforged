extends SceneTree
## An aircraft that kept its damage: holes, the same skin patched, and the question before a flight.
## Writes /tmp/shots/airframe_<what>.png: holes, patched, close, panel, title, shop.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/airframe_screenshots.gd -- uh60 [menus]
var id := "uh60"
var cam: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		id = args[0]
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	if args.has("menus"):
		_menus.call_deferred()
	else:
		_skin.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _save(what: String) -> void:
	await _frames(4)
	root.get_texture().get_image().save_png("/tmp/shots/airframe_%s_%s.png" % [id, what])


func _shot(what: String, from: Vector3, at: Vector3, fov := 45.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at)
	await _save(what)


func _skin() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 60, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.62, 0.7, 0.78)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.8, 0.85, 0.9)
	we.environment.ambient_light_energy = 0.7
	world.add_child(we)
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	world.add_child(h)
	h.set_physics_process(false)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.global_position = Vector3(9, 3, -4)
	cam.current = true
	await _frames(10)
	h.damage.keep_wear = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for i in 34:
		var to := Vector3(0, rng.randf_range(0.8, 2.9), rng.randf_range(-4.0, 6.0))
		var from := to + Vector3(60, rng.randf_range(-12, 12), rng.randf_range(-25, 25))
		var rid: String = ["762x39", "762x39", "762x39", "127x108"][i % 4]
		h.take_round(h.global_transform * from, (to - from).normalized(), 20.0, INF, rid, 700.0)
	var from := Vector3(60, 0, 0)
	h.fx.hit(Vector3(1.2, 1.6, 3.0), Vector3(-1, 0, 0), 85.0, true)
	await _frames(40)
	await _shot("holes", Vector3(9, 3, -2), Vector3(0, 1.7, 1))
	await _shot("holes_close", Vector3(4.6, 2.4, 2.4), Vector3(1.0, 1.7, 2.4), 40)
	h.damage.reset()
	await _frames(90)
	print("patches %d of %d marks" % [h.fx.marks.count("patch"), h.fx.marks.count()])
	await _shot("patched", Vector3(9, 3, -2), Vector3(0, 1.7, 1))
	await _shot("close", Vector3(4.6, 2.4, 2.4), Vector3(1.0, 1.7, 2.4), 40)
	quit()


func _menus() -> void:
	GameSettings.aircraft_id = id
	var l := AirframeLog.new()
	AirframeLog.use(l)
	var f := l.frame(id)
	f.wear = {"engine_1": 0.27, "main_rotor": 0.12, "tail_rotor": 0.18, "hyd_1": 0.2, "fuselage": 0.09, "fuel": 0.05}
	for i in 14:
		f.patches.append(["x", "plate", [0, 0, 0], [0, 1, 0], [1, 0, 0], 0.1])
	f.hits = 31
	f.flights = 3
	l.frame("uh1b").patches = f.patches.slice(0, 3)
	l.hangar.park("ch47", 143.0)
	TitleScreen.start_at_menu = true
	change_scene_to_file(TitleScreen.SCENE)
	await _frames(30)
	await _save("title")
	var t: TitleScreen = root.find_children("*", "TitleScreen", true, false)[0]
	t._pick_aircraft()
	await _frames(5)
	await _save("picker")
	t.picker.visible = false
	t.screen = "main"
	t._on_pressed("free")
	await _frames(5)
	await _save("panel")
	var p: AirframePanel = t.find_children("*", "AirframePanel", true, false)[0] if not t.find_children("*", "AirframePanel", true, false).is_empty() else null
	if p == null:
		for c in t.get_children():
			if c is AirframePanel:
				p = c
	p._on_pressed("repair")
	await _frames(5)
	await _save("shop")
	quit()

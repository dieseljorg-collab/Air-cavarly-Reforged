extends SceneTree
## Screenshots of the air strikes on the Germany map (writes /tmp/shots/strike_*.jpg; `-- nato` for NATO's):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/air_strike_screenshots.gd
var world: Node3D
var cam: Camera3D
var strike: AirStrike
var battle: Battlefield
var hud: CanvasLayer


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.map_id = "germany"      # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _run(on: bool) -> void:
	for n: Node in [strike, battle]:
		n.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_DISABLED
	RenderingServer.render_loop_enabled = not on


func _until(what: Callable) -> bool:
	_run(true)
	for i in 60000:
		await physics_frame
		if what.call():
			_run(false)
			return true
	print("never came")
	_run(false)
	return false


var _hold := Callable()                # keeps the camera beside what it looks at


func _snap(id: String, h: Helicopter, from: Vector3, to: Vector3, fov := 50.0) -> void:
	cam.fov = fov
	_hold = func() -> void:
		var x := Transform3D(Basis(Vector3.UP, atan2(h.fm.basis.z.x, h.fm.basis.z.z)), h.global_position)
		cam.global_position = x * from
		cam.global_position.y = maxf(cam.global_position.y, float(strike.ground_height.call(cam.global_position)) + 1.5)
		cam.look_at(x * to, Vector3.UP)
	_hold.call()
	cam.current = true
	hud.visible = false
	await _save(id)
	_hold = Callable()


func _save(id: String) -> void:
	world.settle_map(root.get_camera_3d().global_position)
	# a few frames in slow motion: smoke and flames only come while the game goes on
	Engine.time_scale = 0.15
	_run(true)
	RenderingServer.render_loop_enabled = true
	for i in 8:
		await process_frame
		if _hold.is_valid():
			_hold.call()
	_run(false)
	RenderingServer.render_loop_enabled = true
	if _hold.is_valid():
		_hold.call()
	await process_frame
	await process_frame
	Engine.time_scale = 4.0
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/strike_%s.jpg" % id, 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	var nato := "nato" in OS.get_cmdline_user_args()
	strike = world.get_node("NatoStrike" if nato else "AirStrike")
	battle = world.get_node("Battlefield")
	for c in world.get_children():
		if c is CanvasLayer and hud == null:
			hud = c
	root.get_node("Battery").set_process(false)
	Engine.max_fps = 0
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 120
	Engine.max_physics_steps_per_frame = 4
	paused = true
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.near = 0.1
	world.add_child(cam)
	if nato:
		await _nato()
		quit()
		return
	strike.practice()
	await _until(func() -> bool: return strike.crews.size() > 0 and strike.crews[0]._t > 14.0)
	var hind: Helicopter = strike.crews[0].heli
	await _snap("hinds", hind, Vector3(-15, 3, -17), Vector3(4, 1.5, 6), 55)
	await _until(func() -> bool: return hind.missiles.in_flight() > 0 and strike.crews[0]._t > 1.0)
	await _snap("missile", hind, Vector3(-9, 4, 16), Vector3(3, 0, -30), 55)
	await _until(func() -> bool: return hind.rockets.left < 74)
	await _snap("rockets", hind, Vector3(-11, 3, 9), Vector3(1, 0, -14), 55)
	await _until(func() -> bool: return strike.jets.size() > 1)
	var j := strike.jets[0]
	await _until(func() -> bool: return j.heli.fm.pos.distance_to(strike.focus) < 6500.0)
	await _snap("jet", j.heli, Vector3(-14, 3.5, -13), Vector3(1, 1.4, 1), 48)
	await _snap("jet_top", j.heli, Vector3(-9, 10, 14), Vector3(0, 1.4, -2), 55)
	await _until(func() -> bool: return j.bombs.left <= 2)
	await _snap("bombs", j.heli, Vector3(-17, -3, 3), Vector3(0, -1, 0), 55)
	var hits: Array[Vector3] = []
	j.bombs.exploded.connect(func(p: Vector3) -> void: hits.append(p))
	await _until(func() -> bool: return hits.size() >= 6)
	var at := hits[4]
	cam.global_position = at - strike.heading * 60.0 + Vector3(0, 0, 105)
	cam.global_position.y = float(strike.ground_height.call(cam.global_position)) + 14.0
	cam.look_at(at + Vector3(0, 12, 0), Vector3.UP)
	cam.fov = 60.0
	await _save("blast")
	await _until(func() -> bool: return j.weapon == "rockets" and j.heli.rockets.left < 30)
	await _snap("jet_rockets", j.heli, Vector3(-10, 5, 16), Vector3(1, -2, -20), 55)
	hud.visible = true
	for c in world.get_children():
		if c is HeliCamera:
			c.current = true
	strike.watch()
	strike._shown = j.heli
	for i in 60:
		strike._look(0.1)
	await _save("watch")
	quit()


## Each kind sent on its own: from ahead, from above and behind, and with its weapon at work.
func _nato() -> void:
	strike.launch("ah1f", 2, 4300.0)
	await _until(func() -> bool: return strike.crews.size() > 0 and strike.crews[0]._t > 12.0)
	var h: Helicopter = strike.crews[0].heli
	await _snap("ah1f", h, Vector3(-9, 2.5, -11), Vector3(1, 1.2, 1), 50)
	await _snap("ah1f_back", h, Vector3(8, 4, 13), Vector3(0, 1.2, 0), 50)
	await _until(func() -> bool: return h.missiles.in_flight() > 0)
	await _snap("ah1f_tow", h, Vector3(-7, 3.5, 12), Vector3(2, 0, -20), 55)
	for kind: String in ["a10", "f16"]:
		strike.launch(kind, 2, 7000.0)
		await _until(func() -> bool: return strike.jets.any(func(x: AttackJet) -> bool: return x.heli.def.id == kind and x._t > 6.0))
		var j: AttackJet = strike.jets.filter(func(x: AttackJet) -> bool: return x.heli.def.id == kind)[0]
		await _snap(kind, j.heli, Vector3(-13, 3.5, -14), Vector3(1, 1.6, 1), 50)
		await _snap(kind + "_top", j.heli, Vector3(-9, 10, 14), Vector3(0, 1.4, -2), 55)
		if kind == "a10":
			await _until(func() -> bool: return j.heli.cannon.firing)
			await _snap("a10_gun", j.heli, Vector3(-9, 3.5, -16), Vector3(0, 1.4, -6), 50)
		else:
			await _until(func() -> bool: return j.bombs.left <= 2)
			await _snap("f16_bombs", j.heli, Vector3(-14, -3, 3), Vector3(0, -1, 0), 55)

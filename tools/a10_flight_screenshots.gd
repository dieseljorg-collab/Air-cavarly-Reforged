extends SceneTree
## Pictures of the player's A-10, or of the jet whose id is given, on the Germany map (writes /tmp/shots/<id>_*.jpg):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/a10_flight_screenshots.gd -- [f16|f15|mig29|...] [shot names]
var world: Node3D
var cam: HeliCamera
var heli: Helicopter
var hud: CanvasLayer
var only: PackedStringArray
var craft := "a10"


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	only = OS.get_cmdline_user_args()
	for a: String in only.duplicate():
		if a in AircraftDef.ORDER:
			craft = a
			only.remove_at(only.find(a))
	GameSettings.aircraft_id = craft
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(id: String) -> void:
	if not only.is_empty() and id not in only:
		return
	world.settle_map(heli.global_position)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/%s_%s.jpg" % [craft, id], 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


## The game's own view, with its buttons; the aircraft stands still in the air.
func _player(id: String, mode: int, look := Vector2.ZERO, fov := 85.0) -> void:
	if not only.is_empty() and id not in only:
		return
	cam.mode = mode as HeliCamera.Mode
	if mode == HeliCamera.Mode.COCKPIT: cam.look_to(deg_to_rad(look.x), deg_to_rad(look.y), fov)
	for i in 50:
		cam._process(0.1)
		world.get_node("FullPit")._physics_process(0.05)
		if i % 4 == 0: await process_frame
	await _save(id)


func _outside(id: String, from: Vector3, to: Vector3, fov := 50.0) -> void:
	if not only.is_empty() and id not in only:
		return
	var x := heli.global_transform
	cam.mode = HeliCamera.Mode.CHASE
	for i in 3: await process_frame
	cam.set_process(false)
	cam.fov = fov
	cam.global_position = x * from
	cam.look_at(x * to, Vector3.UP)
	hud.visible = false
	await _save(id)
	hud.visible = true
	cam.set_process(true)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	heli = world.get_node("BlackHawk")
	for c in world.get_children():
		if c is HeliCamera: cam = c
		if c is CanvasLayer and hud == null: hud = c
	heli.set_physics_process(false)
	var fm := heli.wings()
	print(heli.def.display_name, " at ", fm.pos, " heading ", int(fm.heading_deg()))
	await _player("start", HeliCamera.Mode.CHASE)
	await _outside("ramp", Vector3(-13, 3, -13), Vector3(0, 2, 0))
	await _player("cold", HeliCamera.Mode.COCKPIT, Vector2(0, -25))
	fm.engine_on = true
	fm.rpm = 1.0
	for a: String in heli._door_target: heli._door_target[a] = 0.0
	for i in 200: heli._animate(0.05)
	await _player("panel", HeliCamera.Mode.COCKPIT, Vector2(0, -35), 58.0)
	await _player("runway", HeliCamera.Mode.COCKPIT, Vector2(0, -7), 78.0)
	await _player("left", HeliCamera.Mode.COCKPIT, Vector2(48, -50), 62.0)
	# in the air, wheels up, diving at the ground
	fm.start_flying(fm.pos + Vector3(900, 500, 200), 40.0, 140.0)
	heli.gear_target = 1.0
	fm.collective = 0.7
	heli.controls.collective = 0.7
	fm.cyclic = Vector2(0, 0.35)
	for i in 200:
		fm.step(1.0 / 60.0)
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._animate(0.05)
	await _player("dive", HeliCamera.Mode.COCKPIT, Vector2(0, -7), 78.0)
	await _player("glass", HeliCamera.Mode.COCKPIT, Vector2(0, -4), 32.0)
	if craft != "a10":                 # as it is played: the pilot's own view, in a turn
		fm.basis = fm.basis * Basis(Vector3.BACK, deg_to_rad(-14.0))
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		await _player("turn", HeliCamera.Mode.COCKPIT, Vector2(0, -8), 56.0)
	if "lock" in only or only.is_empty():       # a missile's seeker on an enemy jet in front of it
		var strike: AirStrike = world.get_node("AirStrike")
		var east := craft in ["mig29", "su24", "su17", "mig21", "mig23"]
		strike.launch("f15" if east else "su25", 1, 2000.0)
		for i in 10: await physics_frame
		var foe: Helicopter = strike.live()[-1]
		strike.set_physics_process(false)
		foe.set_physics_process(false)
		foe.fm.pos = fm.pos + fm.basis * Vector3(18, 5, -850)
		foe.global_transform = Transform3D(fm.basis, foe.fm.pos)
		heli.weapons.pick("r60" if craft == "mig29" else "aim9")
		for i in 30: heli.weapons.step(0.1)
		heli._update_hud()
		await _player("lock", HeliCamera.Mode.COCKPIT, Vector2(0, -8), 56.0)
		foe.visible = false
	if "roll" in only or only.is_empty():
		var held := fm.basis
		fm.basis = Basis(Vector3.UP, deg_to_rad(-40.0)) * Basis(Vector3.BACK, deg_to_rad(-140.0))
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._update_hud()
		await _player("roll", HeliCamera.Mode.CHASE)
		await _player("rollpit", HeliCamera.Mode.COCKPIT, Vector2(0, -8), 56.0)
		fm.basis = held
		heli.global_transform = Transform3D(fm.basis, fm.pos)
	await _player("chase", HeliCamera.Mode.CHASE)
	if "moves" in only or only.is_empty():      # flaps and speed brakes out, stick back and to the right
		for k: Array in [["Flaps_Down", 1.0], ["SpeedBrake", 1.0], ["Aileron", 1.0], ["Elevator", 1.0], ["Rudder", 1.0], ["Wing_Sweep", 0.0]]: heli.anim.set_value(k[0], k[1])
		heli.anim.apply()
		await _outside("moves", Vector3(-9, 5, 17), Vector3(0, 1.8, 1.5))
	await _outside("rails", Vector3(-7.5, 1.2, -6.5), Vector3(-3.5, 1.6, 0.5), 45.0)
	await _outside("side", Vector3(-16, 4, -14), Vector3(0, 2, 1))
	quit()

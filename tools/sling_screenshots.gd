extends SceneTree
## Sling loads in the game (writes /tmp/shots/sl_*.jpg):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/sling_screenshots.gd -- [aircraft:load ...]

const DT := 1.0 / 60.0
var world: Node3D
var heli: Helicopter
var ops: SlingOps
var cam: HeliCamera


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # not saved
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	ops = world.get_node("SlingOps")
	for c in world.get_children():
		if c is HeliCamera:
			cam = c
	heli.controls.tilt_enabled = false
	for v in ops.pool.vehicles:
		(ops.pool.views[v.id] as VehicleView).sync(0.0)
	var jobs := OS.get_cmdline_user_args()
	if jobs.is_empty():
		jobs = ["uh1b:m102", "uh60:humvee", "ch47:m198", "uh60:m167", "uh1b:stores", "uh1b:bladder"]
	for j in jobs:
		await _job(j.get_slice(":", 0), j.get_slice(":", 1))
	quit()


func _job(id: String, kind: String) -> void:
	# always a fresh one from the hangar: that one's engines are running
	(world.get_node("FobService") as FobService).swap_to.call(id)
	ops._pick(null, false)
	for i in 12:
		ops.pick_next()
		if ops.picked and ops.picked.kind == kind:
			break
	var v := ops.picked
	var fm := heli.fm
	fm.reset(v.pos + Vector3(9, 14, 4), 300.0)
	fm.on_ground = false
	fm.engine_on = true
	fm.rpm = 1.0
	fm._thrust_frac = 0.55
	heli.controls.collective = 0.55
	var name := "%s_%s" % [id, kind]
	_steps(1.0)
	var g := v.pos
	var spec: Dictionary = SlingGear.LOADS[kind]
	var size := (spec["half"] as Vector2).y
	for n in ops.get_children():
		if n is SmokeMarker:
			n.process_mode = Node.PROCESS_MODE_ALWAYS
	await create_timer(4.0).timeout
	await _shot(name + "_rigged", g + Vector3(size * 1.0 + 2.2, 2.2, size * 1.0 + 1.6), g + Vector3(0, 0.8, 0))
	heli.controls.action.emit("hover")
	var t := 0.0
	while ops._hook_t < 1.5 and t < 25.0:
		_steps(DT)
		t += DT
	await _shot(name + "_hooking", g + Vector3(9, 3.0, 9), g + Vector3(0, 3.0, 0))
	await _game(name + "_game_hooking")
	while ops._hook_t > 0.0 and t < 30.0:
		_steps(DT)
		t += DT
	_steps(0.5)
	await _shot(name + "_slack", g + Vector3(7, 2.5, 7), g + Vector3(0, 2.6, 0))
	_steps(12.0)
	if not ops.hanging():
		print("NOT HANGING ", name, " t=", t, " ", fm.pos - g, " ", heli.controls.message, " ", ops.picked, " ", ops._hook_t)
		return
	var p := ops.load.pos
	await _shot(name + "_hangs", p + Vector3(8.5 + size, 1.5, 8.5 + size), p + Vector3(0, 2.8, 0))
	await _shot(name + "_legs", p + Vector3(size + 1.8, 2.6, size * 0.6 + 1.6), p + Vector3(0, 0.8, 0))
	await _shot(name + "_legs2", p + Vector3(-size - 1.8, 1.0, -size * 0.6 - 1.6), p + Vector3(0, 0.6, 0))
	await _shot(name + "_hook", ops.load.hook_at + Vector3(1.6, -0.9, 1.6), ops.load.hook_at + Vector3(0, -0.3, 0))
	await _game(name + "_game")


func _steps(seconds: float) -> void:
	for i in maxi(int(seconds / DT), 1):
		heli._physics_process(DT)
		ops._physics_process(DT)
	heli._animate(DT)
	ops._process(DT)


## From the side: hidden display.
func _shot(name: String, from: Vector3, to: Vector3) -> void:
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = false
	cam.set_process(false)
	from.y = maxf(from.y, CombatMath.ground_y(from.x, from.z) + 0.5)
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.fov = 45.0
	cam.near = 0.1
	await _save(name)


## As the player sees it.
func _game(name: String) -> void:
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = true
	heli._update_hud()
	cam.fov = 60.0
	for i in 60:
		cam._process(DT * 3.0)
	heli.controls._process(0.1)
	heli.controls.queue_redraw()
	await _save(name)


func _save(name: String) -> void:
	world.settle_map(cam.global_position)
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/sl_%s.jpg" % name, 0.9)

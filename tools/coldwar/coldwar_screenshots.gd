extends SceneTree
## The 1988 vehicles in the game (writes /tmp/shots/cw_*.jpg): the line at Sickels and the drill.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/coldwar/coldwar_screenshots.gd -- [view names]

var world: Node3D
var cam: Camera3D
var battle: Battlefield
var drill: VehicleDrill
var only := OS.get_cmdline_user_args()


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
	for c in world.get_children():
		if c is Camera3D:
			cam = c
			c.set_process(false)
			c.set_physics_process(false)
		if c is CanvasLayer:
			c.visible = false
	battle = world.get_node("Battlefield")
	drill = world.get_node("VehicleDrill")
	for n: Node in [drill, battle, battle.motor_pool, battle.motor_pool.ground_fire]:
		n.set_process(false)
		n.set_physics_process(false)
	world.settle_map(Vector3(100, 5, 20))
	var x := 112.0
	await _shot("line", Vector3(x - 24, 5, -26), Vector3(x, 1, 6))
	await _shot("line_top", Vector3(x - 30, 22, 60), Vector3(x + 2, 0, 12))
	await _shot("nato_line", Vector3(-164, 5, -28), Vector3(-140, 1, 4))
	await _shot("nato_top", Vector3(-172, 20, 66), Vector3(-182, 0, 0))
	await _shot("stinger", Vector3(-201.5, 1.9, -33.5), Vector3(-206, 1.1, -30))
	await _shot("stores", Vector3(-161, 2.4, -23.5), Vector3(-154, 0.6, -29))
	for l: Array in VehicleDrill.LINE:
		await _shot(l[0], Vector3(l[1].x - 7.5, 2.4, l[1].y + 5.5), Vector3(l[1].x, 1.2, l[1].y))
	# the guns with their crews, and the M113's gunner in his cupola
	var row := {}
	for kind: String in ["m102", "m198", "m167", "tow", "m113"]:
		if only.is_empty() or "crew_" + kind in only:
			row[kind] = battle.motor_pool.post(kind, Vector3(-60.0 + row.size() * 14.0, 0, -5), PI)
	for on: bool in [true, false]:            # let the crews take their places
		for n: Node in [battle, battle.motor_pool]:
			n.set_process(on)
			n.set_physics_process(on)
		for i in 25 if on and not row.is_empty() else 0:
			await process_frame
	for kind: String in row:
		var at: Vector3 = row[kind].pos
		await _shot("crew_" + kind, at + Vector3(3.4, 2.1, -1.6), at + Vector3(0, 1.0, 0))
	drill.start()
	await _run(17.0)
	var p: Vector3 = drill.line["t80bv"].pos
	await _shot("drive", p + drill.line["t80bv"].forward() * 11.0 + Vector3(3, 2.5, 5), p + Vector3(0, 1, 0))
	await _run(6.0)
	await _shot("m198_fires", Vector3(-197, 3.2, 44), Vector3(-206, 2, 34))
	await _shot("m102_fires", Vector3(-198, 2.6, 20), Vector3(-204, 1.4, 12))
	await _shot("grad", Vector3(132, 3, 26), Vector3(152, 5, 40))
	await _shot("grad_far", Vector3(190, 9, 10), Vector3(140, 22, 90))
	await _run(12.0)
	await _shot("impact", Vector3(-420, 25, 3060), Vector3(VehicleDrill.IMPACT.x, 0, VehicleDrill.IMPACT.y))
	while not drill.line["t80bv"].arrived():
		await _run(0.2)
	await _run(6.25)
	p = drill.line["t80bv"].pos
	await _shot("tank_fires", p + Vector3(6, 3.2, 9), p + Vector3(-3, 1.4, 1))
	for i in 60:
		if battle.motor_pool.ground_fire._flying.any(func(f: Dictionary) -> bool: return f.has("prey")):
			break
		await _run(0.2)
	await _run(0.5)
	p = drill.line["bmp2"].pos
	await _shot("missile", p + Vector3(6, 4, -5), p + Vector3(-12, 1.0, 9))
	await _run(12.0)
	var h := drill.hulks[0].pos
	await _shot("hulks", h + Vector3(14, 6, -14), h + Vector3(12, 0, 16))
	quit()


func _run(seconds: float) -> void:
	for i in int(seconds * 30.0):
		drill._physics_process(1.0 / 30.0)
		battle.motor_pool.update(1.0 / 30.0)
		battle._update_in_flight(1.0 / 30.0)
		battle._update_blasts(1.0 / 30.0)
		battle._update_tracers(1.0 / 30.0)
		battle.motor_pool.ground_fire._process(1.0 / 30.0)
		for v in battle.motor_pool.vehicles:
			battle.motor_pool.views[v.id].sync(1.0 / 30.0)
	await process_frame


func _shot(id: String, from: Vector3, to: Vector3) -> void:
	if not only.is_empty() and id not in only:
		return
	from.y += CombatMath.ground_y(from.x, from.z)
	cam.global_position = from
	cam.fov = 60
	cam.look_at(to, Vector3.UP)
	if from.length() > 400.0:
		world.settle_map(from)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/cw_%s.jpg" % id, 0.9)
	print("%s: %d draws, %d k triangles" % [id, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000])

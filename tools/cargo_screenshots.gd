extends SceneTree
## Pictures of the C-130's cargo in the game (writes /tmp/shots/cargo_*.jpg):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/cargo_screenshots.gd -- [shot names]
const DT := 1.0 / 60.0
var world: Node3D
var cam: Camera3D
var heli: Helicopter
var ops: CargoOps
var hud: CanvasLayer
var fm: PlaneFlightModel
var only: PackedStringArray


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = "c130"
	only = OS.get_cmdline_user_args()
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wanted(names: Array) -> bool:
	return only.is_empty() or names.any(func(n: String) -> bool: return n in only)


func _steps(seconds: float, kt := 0.0, high := 0.0) -> void:
	for i in int(seconds / DT):
		if kt > 0.0:
			fm.collective = clampf(fm.collective + (kt - fm.airspeed_kt()) * 0.002, 0.1, 1.0)
			if high > 0.0:
				var over: float = fm.pos.y - world.ground_height(fm.pos) - high
				fm.cyclic.y = clampf(over * 0.12 + fm.vel.y * 0.08, -1.0, 1.0)
		fm.step(DT)
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._animate(DT)
		ops._physics_process(DT)


## From and to in the aircraft's frame, or in the world with `at`.
func _snap(id: String, from: Vector3, to: Vector3, fov := 50.0, at := Transform3D.IDENTITY) -> void:
	if not _wanted([id]):
		return
	var x := heli.global_transform if at == Transform3D.IDENTITY else at
	cam.set_process(false)
	cam.near = 0.05
	cam.fov = fov
	cam.global_position = x * from
	cam.look_at(x * to, Vector3.UP)
	hud.visible = false
	await _save(id)


func _save(id: String) -> void:
	world.settle_map(cam.global_position)
	ops._process(0.0)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/cargo_%s.jpg" % id, 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


func _player(id: String, mode: int) -> void:
	if not _wanted([id]):
		return
	hud.visible = true
	cam.set_process(true)
	(cam as HeliCamera).mode = mode as HeliCamera.Mode
	for i in 40:
		heli._process(0.03)
		cam._process(0.1)
	await _save(id)


func _fly(over: Vector2, high: float, kt: float, hdg: float) -> void:
	var p := Vector3(over.x, 0, over.y)
	world.settle_map(p)
	p.y = world.ground_height(p) + high
	fm.start_flying(p, hdg, kt / HeliFlightModel.KT)
	fm.flap = 0.5
	fm.flap_target = 0.5
	fm.collective = 0.35
	heli.gear_target = 0.0 if high < 10.0 else 1.0
	heli.anim.set_value("Gear_Up", heli.gear_target)
	heli.anim.set_value("Ramp_Open", heli.def.ramp_level)
	heli.set_ramp(true)


func _where_out(k := 0) -> Transform3D:
	var l: CargoLoad = ops.out[k]["load"]
	return Transform3D(Basis(Vector3.UP, l.yaw), l.pos)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	heli = world.get_node("BlackHawk")
	ops = world.get_node("CargoOps")
	fm = heli.wings()
	for c in world.get_children():
		if c is HeliCamera:
			cam = c
		if c is CanvasLayer and hud == null:
			hud = c
	for n: Node in [heli, ops, world.get_node("SlingOps")]:
		n.set_physics_process(false)
	for s in ops.battle.soldiers:
		if s.state == SoldierBrain.State.RIDING:
			s.state = SoldierBrain.State.GUARD
	if _wanted(["hold", "tail", "humvees", "gun"]):
		heli.set_ramp(true)
		_steps(8.0)
		ops.load_now(0)
		_steps(0.1)
		await _snap("hold", Vector3(0.3, 2.7, 8.6), Vector3(0, 1.6, -5), 65.0)
		ops.load_now(3)
		_steps(0.1)
		await _snap("humvees", Vector3(-5, 2.6, 14), Vector3(0, 1.8, 3), 50.0)
		ops.load_now(6)
		_steps(0.1)
		await _snap("gun", Vector3(3.5, 2.4, 13), Vector3(0, 1.7, 3), 50.0)
	if _wanted(["stick", "stick_chase", "canopy", "canopy_near", "down"]):
		ops.load_now(0)
		_fly(Vector2(-3000, 2500), 230.0, 130.0, 90.0)
		ops.zone = {"name": "Hunfeld", "center": Vector2(-1900, 2500)}
		_steps(1.0, 130.0)
		await _player("stick_chase", HeliCamera.Mode.CHASE)
		ops.press()
		_steps(8.5, 130.0)
		await _snap("stick", Vector3(-45, 12, 55), Vector3(0, -8, 75), 65.0)
		_steps(5.0, 130.0)
		await _snap("canopy", Vector3(-22, 3, 24), Vector3(0, 7, 0), 60.0, _where_out(3))
		await _snap("canopy_near", Vector3(-4, 1.5, 5), Vector3(0, 1.2, 0), 55.0, _where_out(3))
		_steps(22.0, 130.0)
		await _snap("down", Vector3(-9, 5, 14), Vector3(0, 0.5, 0), 60.0, _where_out(2))
	if _wanted(["vehicle"]):
		heli._reset()
		ops.load_now(3)
		_fly(Vector2(-3000, 2500), 250.0, 130.0, 90.0)
		ops.press()
		_steps(2.6, 130.0)
		await _snap("vehicle", Vector3(-20, 3, 22), Vector3(0, 1, 18), 60.0)
		_steps(8.0, 130.0)
		await _snap("vehicle_down", Vector3(-20, -2, 26), Vector3(0, 8, 0), 65.0, _where_out(0))
	if _wanted(["lapes", "lapes_slide"]):
		heli._reset()
		ops.load_now(4)
		var a: Vector2 = GermanyLayout.strip["a"]
		var b: Vector2 = GermanyLayout.strip["b"]
		_fly(a + (b - a).normalized() * 60.0, 3.0, 125.0, CargoOps._bearing(b - a))
		_steps(0.1, 125.0, 3.0)
		ops.press()
		_steps(3.6, 125.0, 3.0)
		await _snap("lapes", Vector3(-22, 4, 34), Vector3(0, 1.5, 22), 65.0)
		_steps(3.0, 125.0, 3.0)
		await _player("lapes_chase", HeliCamera.Mode.CHASE)
	if _wanted(["rolling"]):
		heli._reset()
		fm.engine_on = true
		fm.rpm = 1.0
		ops.load_now(5)
		heli.set_ramp(true)
		fm.collective = 0.4
		_steps(11.0)
		ops.press()
		_steps(5.0)
		await _snap("rolling", Vector3(-9, 4, 30), Vector3(0, 1.5, 9), 55.0)
	quit()

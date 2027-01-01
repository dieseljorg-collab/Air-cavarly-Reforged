extends SceneTree
## Pictures of the paratroopers on the Germany map (writes /tmp/shots/pd_*.jpg):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/para_drop_shots.gd -- [shot names]
const DT := 1.0 / 30.0
var world: Node3D
var cam: Camera3D
var heli: Helicopter
var para: ParaDrop
var battle: Battlefield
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


func _steps(seconds: float, until := Callable(), dt := DT) -> void:
	for i in int(seconds / dt):
		if until.is_valid() and until.call():
			return
		fm.cyclic = Vector2(clampf(fm.bank_deg() * -0.03, -0.3, 0.3), clampf(fm.vel.y * 0.05, -0.4, 0.4))
		fm.collective = clampf(fm.collective + (130.0 - fm.airspeed_kt()) * 0.002, 0.1, 1.0)
		fm.step(dt)
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._animate(dt)
		heli.load_line = ""
		para.step(dt)
		battle._physics_process(dt)
		para._process(dt)
		battle._process(dt)
		for c in world.get_children():
			if c is Parachute:
				c._process(dt)


func _snap(id: String, from: Vector3, to: Vector3, fov := 50.0) -> void:
	if not only.is_empty() and id not in only:
		return
	cam.set_process(false)
	cam.near = 0.05
	cam.fov = fov
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	hud.visible = false
	# one more round with the camera here: what is far off is not drawn
	_steps(0.15)
	battle._process(0.0)
	await _save(id)


func _in(id: String, from: Vector3, to: Vector3, fov := 60.0) -> void:
	var x := heli.global_transform
	cam.global_position = x * from
	_steps(0.1)
	x = heli.global_transform
	if not only.is_empty() and id not in only:
		return
	cam.set_process(false)
	cam.near = 0.05
	cam.fov = fov
	cam.global_position = x * from
	cam.look_at(x * to, Vector3.UP)
	hud.visible = false
	battle._process(0.0)
	para._process(0.0)
	await _save(id)


func _save(id: String) -> void:
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/pd_%s.jpg" % id, 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	battle = heli.get_parent().find_children("*", "Battlefield", false, false)[0]
	para = world.get_node("ParaDrop")
	hud = world.find_children("*", "CanvasLayer", false, false)[0]
	cam = root.get_viewport().get_camera_3d()
	fm = heli.wings()
	battle.request_troops(8)
	for s in battle.soldiers:
		if s.state == SoldierBrain.State.BOARD:
			s.set_riding()
			battle._take_seat(s)
	battle.local_squad().boarding = false
	heli.set_ramp(false)
	heli.anim.set_value("Ramp_Open", 0.0)
	var z: Dictionary = MapLayout.LANDING_ZONES[0]
	var p := Vector3(z["center"].x - 1500.0, 0, z["center"].y)
	world.settle_map(p)
	p.y = world.ground_height(p) + 260.0
	fm.start_flying(p, 90.0, 130.0 / HeliFlightModel.KT)
	fm.flap = 0.5
	fm.flap_target = 0.5
	fm.collective = 0.4
	heli.gear_target = 1.0
	heli.anim.set_value("Gear_Up", 1.0)
	_steps(1.0)
	await _in("sit", Vector3(0, 2.5, -3.2), Vector3(0.5, 1.9, 2.5), 70.0)
	await _in("sit_near", Vector3(-0.5, 2.2, 1.6), Vector3(1.36, 1.7, 2.9), 62.0)
	para.press()
	_steps(1.0)
	await _in("up", Vector3(0, 2.5, -3.2), Vector3(0.5, 1.9, 2.5), 70.0)
	_steps(12.0, func() -> bool: return para.phase == "ready")
	await _in("hooked", Vector3(0.0, 2.75, -2.4), Vector3(0.0, 2.1, 3.0), 75.0)
	await _in("door_in", Vector3(0.0, 2.3, 5.6), Vector3(1.5, 2.0, 3.6), 75.0)
	await _in("door_out", Vector3(6.5, 2.8, 8.0), Vector3(1.9, 2.2, 4.4), 40.0)
	para.press()
	_steps(1.0)
	await _in("exit", Vector3(8.0, 2.4, 1.0), Vector3(2.4, 1.9, 5.6), 50.0)
	_steps(1.3)
	await _in("stream", Vector3(16.0, 7.0, 32.0), Vector3(1.0, 0.0, 8.0), 50.0)
	_steps(1.6)
	await _in("stick", Vector3(50.0, 25.0, -45.0), Vector3(0.0, -18.0, 75.0), 50.0)
	_steps(12.0, func() -> bool: return para.men.is_empty())
	var j := para.out[3]
	_steps(5.0)
	await _hang("hang", j, Vector3(3.0, 0.6, -4.5), 55.0, Vector3(0, -0.5, 0))
	await _hang("canopy", j, Vector3(14.0, -5.0, -14.0), 55.0, Vector3(0, 3.0, 0))
	# the landing of whoever comes down farthest from any tree
	var index: ObstacleIndex = world.obstacle_index
	var fewest := INF
	for o in para.out:
		var at: Vector3 = o.fall.pos + Vector3(fm.wind.x, 0, fm.wind.z) * ((o.fall.pos.y - world.ground_height(o.fall.pos)) / o.fall.sink)
		var n := 0.0
		for e: Array in index.near(at, 40.0):
			n += 1.0
		if n < fewest and o.stage == ParaJump.AIR:
			fewest = n
			j = o
	_steps(60.0, func() -> bool: return j.ready())
	await _hang("ready", j, Vector3(7.0, 0.0, -7.0), 60.0, Vector3(0, 0.5, 0))
	_steps(10.0, func() -> bool: return j.stage == ParaJump.ROLL)
	world.settle_map(j.touch)
	var b := Basis(Vector3.UP, j.fall.heading)
	var shot := 0
	for k: float in [0.05, 0.3, 0.3, 0.35, 0.6, 0.9, 1.1]:
		_steps(k)
		shot += 1
		await _snap("land%d" % shot, j.touch + b * Vector3(3.5, 1.7, -4.6), j.touch + Vector3(0, 0.5, 0), 50.0)
	_steps(30.0, func() -> bool: return para.out.is_empty())
	await _snap("down", j.touch + Vector3(-16, 9, 16), j.touch, 60.0)
	_steps(2.0)
	quit()


func _hang(id: String, j: ParaJump, off: Vector3, fov: float, look: Vector3) -> void:
	var b := Basis(Vector3.UP, j.fall.heading)
	cam.global_position = j.fall.pos + b * off
	_steps(0.3)
	b = Basis(Vector3.UP, j.fall.heading)
	if not only.is_empty() and id not in only:
		return
	cam.set_process(false)
	cam.near = 0.05
	cam.fov = fov
	cam.global_position = j.fall.pos + b * off
	cam.look_at(j.fall.pos + look, Vector3.UP)
	hud.visible = false
	battle._process(0.0)
	para._process(0.0)
	await _save(id)

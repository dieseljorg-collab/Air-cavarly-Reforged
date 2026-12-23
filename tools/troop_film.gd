extends SceneTree
## The squad getting out, getting in and fast-roping, stepped by hand in an empty field so every
## frame is where it should be: /tmp/shots/film_<id>_<what>_<n>.png.
## xvfb-run -a -s "-screen 0 800x500x24" godot --rendering-driver opengl3 --path . --resolution 800x500 --script res://tools/troop_film.gd -- uh60 [sit out in rope]
const DT := 1.0 / 60.0
const HOVER := Vector3(60, 9, -40)
var heli: Helicopter
var battle: Battlefield
var cam: Camera3D
var id := "uh60"


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	if not args.is_empty():
		id = args.pop_front()
	var what: Array = args if not args.is_empty() else ["sit", "out", "in", "rope"]
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = id
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.72, 0.82)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.58, 0.62)
	world.add_child(env)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	g.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.42, 0.30)
	g.material_override = m
	world.add_child(g)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	var seats := AircraftDef.by_id(id).seats.size()
	battle.squad_size = clampi(seats, 1, 8)
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.current = true
	_main.call_deferred(what)


func _main(what: Array) -> void:
	await process_frame
	# only _run steps them (being ready switches processing back on)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	var d := heli.def
	var hw := d.cabin_half_width
	var back := d.ramp_exit != Vector3.ZERO
	heli.set_cabin_doors(true)
	_run(3.0, false)
	var x := heli.global_transform
	if "sit" in what:
		cam.fov = 70.0
		_look(x * Vector3(hw + 1.6, d.cabin_floor + 1.1, d.door_z - 0.3), x * Vector3(0, d.cabin_floor + 0.6, d.door_z + 0.3))
		await _save("sit_0")
		_run(2.2, false)
		await _save("sit_1")
	cam.fov = 60.0
	var from := x * (Vector3(3.0, 2.0, d.ramp_exit.z + 6.0) if back else Vector3(hw + 5.2, 1.7, d.door_z - 3.4))
	var at := x * (Vector3(0, 0.8, d.ramp_exit.z) if back else Vector3(hw + 0.9, 0.9, d.door_z))
	if "out" in what:
		battle.request_drop()
		_look(from, at)
		for i in 18 if d.rear_jump else 12:      # a long way aft from the front seats
			_run(0.5 if i == 0 else 0.3 if d.rear_jump else 0.15, false)
			await _save("out_%02d" % i)
	_run(9.0, false)
	if "in" in what:
		battle.request_drop()
		_look(from, at)
		var n := 0
		for i in 300:
			_run(0.1, false)
			var near := false
			for s in battle.soldiers:
				var node: Soldier = battle.nodes[s.id]
				near = near or node._climb >= 0.0 or (s.state == SoldierBrain.State.BOARD and s.pos.distance_to(battle.door_point(s)) < 1.5)
			if near and n < 14:
				await _save("in_%02d" % n)
				n += 1
	if "rope" in what:
		_run(12.0, false)
		heli.fm.reset(HOVER)
		heli.fm.on_ground = false
		heli.fm.vel = Vector3.ZERO
		_run(0.1, true)
		battle.request_drop()
		_run(6.0 if d.rear_jump else 1.8, true)     # a long walk aft first
		cam.fov = 60.0
		var man: SoldierBrain
		for i in 22:
			_run(0.12, true)
			for m in battle.soldiers:
				if man == null and m.fast_rope and m.exit_frame.affine_inverse().basis.x.dot(m.pos - heli.global_position) > 0.0:
					man = m
			if man == null:
				continue
			var c := man.pos + Vector3(0, 1.0, 0)
			_look(c + Vector3(2.9, 0.7, -2.4), c)
			await _save("rope_%02d" % i)
	quit()


func _look(from: Vector3, at: Vector3) -> void:
	cam.look_at_from_position(from, at)


func _run(seconds: float, hold: bool) -> void:
	var pin := HOVER
	for i in maxi(1, int(seconds / DT)):
		if hold:
			heli.fm.pos = pin
			heli.fm.vel = Vector3.ZERO
			heli.fm.on_ground = false
			heli.fm.basis = Basis.IDENTITY
			heli.fm.ang_vel = Vector3.ZERO
		heli._physics_process(DT)
		if hold:
			heli.fm.pos = pin
			heli.fm.vel = Vector3.ZERO
			heli.fm.on_ground = false
			heli.fm.basis = Basis.IDENTITY
			heli.fm.ang_vel = Vector3.ZERO
			heli.global_position = pin
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)


func _save(name: String) -> void:
	for i in 2:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/film_%s_%s.png" % [id, name])

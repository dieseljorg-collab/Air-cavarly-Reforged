extends SceneTree
## The special effects in the real world, one after the other: writes /tmp/shots/fx_<what>_<n>.png.
## Arguments after -- : which ones (none = all), time=day|dusk|night, out=<prefix>
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --resolution 1280x576 --fixed-fps 30 --script res://tools/fx_screenshots.gd -- flares blast
## (Mobile renderer without a graphics card: VK_ICD_FILENAMES=<lavapipe's json>; else --rendering-driver opengl3)

const DT := 1.0 / 30.0
const ALL := ["flares", "chaff", "blast", "small", "bomb", "rockets", "missile", "fire", "marker", "minigun", "cannon", "wreck"]
## A field well away from the base.
const FIELD := Vector2(560.0, -330.0)

var world: Node3D
var heli: Helicopter
var battle: Battlefield
var air: AirDefense
var cam: Camera3D
var out := "fx"
var fly := Vector3.ZERO                # m/s the aircraft is carried along at


func _initialize() -> void:
	var want: Array = []
	GameSettings.ensure_loaded()
	GameSettings.graphics_id = "high"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("time="):
			GameSettings.time_id = a.substr(5)
		elif a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("aircraft="):
			GameSettings.aircraft_id = a.substr(9)
		else:
			want.append(a)
	FramePace.hold = true
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred(want if not want.is_empty() else ALL)


func _shot(name: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [out, name])
	print("saved ", name)


## `s` seconds go by.
func _run(s: float) -> void:
	for i in roundi(s / DT):
		if fly != Vector3.ZERO:
			heli.fm.pos += fly * DT
			heli.fm.vel = fly
			heli.global_position = heli.fm.pos
		await process_frame


func _look(from: Vector3, to: Vector3, fov := 50.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(to)
	cam.make_current()


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, CombatMath.ground_y(x, z), z)


func _place(at: Vector3, vel: Vector3) -> void:
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.global_transform = Transform3D(Basis.looking_at(vel.normalized()), at)
	heli.fm.basis = heli.global_basis
	heli.fm.vel = vel
	fly = vel


func _main(want: Array) -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	air = world.get_node("AirDefense")
	for n: Node in [heli, world.get_node("RadioCalls"), world.get_node("FobService")]:
		n.set_physics_process(false)
	for c in world.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for l in world.find_children("*", "Label3D", true, false):
		(l as Node3D).visible = false
	cam = Camera3D.new()
	cam.far = 9000.0
	world.add_child(cam)
	var g := _ground(FIELD.x, FIELD.y)
	world.settle_map(g)
	for w: String in want:
		fly = Vector3.ZERO
		_place(g + Vector3(0, 400, 0), Vector3(0, 0, -1))
		fly = Vector3.ZERO
		await call("_do_" + w, g)
	quit()


func _do_flares(g: Vector3) -> void:
	_place(g + Vector3(0, 90, 80), Vector3(0, 0, -45))
	heli.flares.capacity = 60
	heli.flares.left = 60
	_look(heli.global_position + Vector3(16, 5, 26), heli.global_position)
	for k in 4:
		heli.flares.fire()
		for i in 15:
			await _run(DT)
			cam.global_position += fly * DT
		if k == 1:
			await _shot("flares_1")
	await _shot("flares_2")
	_look(cam.global_position + Vector3(70, 10, 30), heli.global_position + Vector3(0, -12, 45))
	await _run(0.5)
	await _shot("flares_3")


func _do_chaff(g: Vector3) -> void:
	_place(g + Vector3(0, 90, 80), Vector3(0, 0, -45))
	_look(heli.global_position + Vector3(22, 6, 22), heli.global_position)
	heli.flares.chaff_puff()
	await _run(0.35)
	await _shot("chaff_1")
	await _run(0.7)
	await _shot("chaff_2")


func _do_blast(g: Vector3) -> void:
	_look(g + Vector3(18, 5, 24), g + Vector3(0, 5, 0))
	await _run(0.3)
	battle._spawn_blast(g)
	await _run(0.1)
	await _shot("blast_1")
	await _run(0.35)
	await _shot("blast_2")
	await _run(1.2)
	await _shot("blast_3")
	await _run(2.0)


func _do_small(g: Vector3) -> void:
	_look(g + Vector3(7, 3, 9), g + Vector3(0, 1, 0))
	for k in 6:
		battle.small_blast(_ground(g.x + k * 2.5 - 6.0, g.z), 2.0, 1.0, g)
		await _run(0.1)
	await _shot("small_1")


func _do_bomb(g: Vector3) -> void:
	_look(g + Vector3(-70, 15, 90), g + Vector3(0, 18, 0))
	AirStrike.show_bomb(battle, g)
	await _run(0.3)
	await _shot("bomb_1")
	await _run(1.2)
	await _shot("bomb_2")
	await _run(4.0)
	await _shot("bomb_3")


func _do_rockets(g: Vector3) -> void:
	_place(g + Vector3(0, 40, 60), Vector3(0, 0, -30))
	if not heli.rockets.has_rockets():
		print("no rockets on ", heli.def.id)
		return
	_look(heli.global_position + Vector3(14, 3, 14), heli.global_position + Vector3(0, 0, -25), 60.0)
	for k in 3:
		heli.rockets.fire_pair()
		await _run(0.3)
		if k == 0:
			await _shot("rockets_1")
	await _shot("rockets_2")
	await _run(1.0)
	await _shot("rockets_3")


func _do_missile(g: Vector3) -> void:
	_place(g + Vector3(300, 260, -700), Vector3(0, 0, -45))
	_look(g + Vector3(-30, 25, 60), g + Vector3(80, 100, -250), 65.0)
	air.missiles.launch(g + Vector3(0, 2, 0), Vector3(90, 130, -250), "strela", heli)
	await _run(0.4)
	await _shot("missile_1")
	await _run(0.9)
	await _shot("missile_2")
	await _run(1.5)
	await _shot("missile_3")


func _do_fire(g: Vector3) -> void:
	_place(g + Vector3(0, 60, 120), Vector3(0, 0, -35))
	heli.set_physics_process(false)
	var z := heli.damage.zone("engine_1")
	z.hp = z.max_hp * 0.1
	z.on_fire = true
	await _run(2.0)
	_look(heli.global_position + Vector3(20, 5, 20), heli.global_position + Vector3(0, 0, 8))
	await _shot("fire_1")
	_look(heli.global_position + Vector3(70, 25, 90), heli.global_position + Vector3(0, 0, 30))
	await _shot("fire_2")
	fly = Vector3.ZERO
	heli.fm.vel = Vector3.ZERO
	await _run(3.0)
	_look(heli.global_position + Vector3(18, 4, 18), heli.global_position + Vector3(0, 2, 0))
	await _shot("fire_3")
	z.hp = z.max_hp
	z.on_fire = false


func _do_marker(g: Vector3) -> void:
	var s := SmokeMarker.pop(world, g, SmokeMarker.VIOLET, 20.0)
	var s2 := SmokeMarker.pop(world, _ground(g.x - 30, g.z), SmokeMarker.GREEN, 20.0)
	_look(g + Vector3(20, 9, 45), g + Vector3(-10, 8, 0))
	await _run(6.0)
	await _shot("marker_1")
	s.queue_free()
	s2.queue_free()


func _do_minigun(g: Vector3) -> void:
	_place(g + Vector3(0, 25, 0), Vector3(0, 0, -20))
	fly = Vector3.ZERO
	heli.fm.vel = Vector3.ZERO
	for d in heli.find_children("*", "DoorGunner", true, false):
		var gun := d as DoorGunner
		gun.stowed = false
		for i in 60:
			gun.pitch = -0.35
			gun.update(DT, true, Vector3.ZERO, heli.guns.bullets)
			await process_frame
			if i == 45:
				var m := gun.muzzle_point()
				_look(m + Vector3(signf(m.x - g.x) * 3.0, 0.8, 4.0), m + Vector3(0, -0.2, 0))
		_look(gun.muzzle_point() + Vector3(signf(gun.muzzle_point().x - g.x) * 2.2, 0.4, 1.6), gun.muzzle_point())
		gun.update(DT, true, Vector3.ZERO, heli.guns.bullets)
		var lit := func() -> void: gun.flash.visible = true          # the trigger nobody holds puts it out again
		RenderingServer.frame_pre_draw.connect(lit)
		await process_frame
		await _shot("minigun_1")
		RenderingServer.frame_pre_draw.disconnect(lit)
		var hit := _ground(m_x(gun), g.z)
		_look(hit + Vector3(5, 3, 18), hit)
		for i in 20:
			gun.update(DT, true, Vector3.ZERO, heli.guns.bullets)
			await process_frame
		await _shot("minigun_2")
		break


func m_x(gun: DoorGunner) -> float:
	var m := gun.muzzle_point()
	var d := m - heli.global_position
	return heli.global_position.x + signf(d.x) * 68.0


func _tank(kind: String, at: Vector3) -> VehicleBrain:
	var v: VehicleBrain = battle.motor_pool.post(kind, at, 0.6)
	await _run(0.2)
	return v


func _do_cannon(g: Vector3) -> void:
	var v: VehicleBrain = await _tank("leo2", g)
	var prey: VehicleBrain = await _tank("t80bv", _ground(g.x - 200, g.z - 260))
	_look(v.pos + v.forward() * 9.0 + v.right() * 11.0 + Vector3(0, 3, 0), v.pos + v.forward() * 5.0 + Vector3(0, 1.5, 0), 60.0)
	battle.motor_pool.ground_fire.fire_cannon(v, prey)
	await _run(0.07)
	await _shot("cannon_1")
	await _run(0.5)
	await _shot("cannon_2")


func _do_wreck(g: Vector3) -> void:
	var v: VehicleBrain = await _tank("t80bv", g)
	_look(v.pos + Vector3(20, 6, 26), v.pos + Vector3(0, 4, 0))
	battle.motor_pool._hurt(v, 99999.0, true)
	await _run(0.2)
	await _shot("wreck_1")
	await _run(1.0)
	await _shot("wreck_2")
	await _run(5.0)
	_look(v.pos + Vector3(30, 9, 46), v.pos + Vector3(0, 10, 0))
	await _shot("wreck_3")

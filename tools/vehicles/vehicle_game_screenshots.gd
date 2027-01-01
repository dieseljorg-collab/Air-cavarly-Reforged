extends SceneTree
## In-game screenshots of the ground vehicles (writes /tmp/shots/game_*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/vehicles/vehicle_game_screenshots.gd
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/game_%s.png" % name)
	print("saved ", name, "  draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	var battle: Battlefield = world.get_node("Battlefield")
	var mp := battle.motor_pool
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = false
		if c is Camera3D:
			cam = c
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.fov = 50
	# crew the convoy so the gunners stand in the turrets
	var friends := battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY and s.alive())
	for v: VehicleBrain in mp._friendly_trucks():
		for seat in 2:
			var s: SoldierBrain = friends.pop_back()
			s.vehicle = v
			s.vehicle_seat = seat
			v.seats[seat] = s
			s.enter_vehicle()
			s.facing = v.heading + 0.4
	for i in 30:
		await process_frame
	var park: Vector3 = mp._friendly_trucks()[1].pos
	_look(park + Vector3(-16, 6, -14), park + Vector3(0, 1, 0))
	await _save("truck_park")
	# enemy armour and technicals where they wait
	for v: VehicleBrain in mp.vehicles:
		if v.team == SoldierBrain.ENEMY and v.kind != "technical":
			var f := v.forward()
			_look(v.pos + f * 11.0 + v.right() * 7.0 + Vector3(0, 4, 0), v.pos + Vector3(0, 1.2, 0))
			await _save("enemy_" + v.kind)
	var tech: VehicleBrain = mp.vehicles.filter(func(v): return v.kind == "technical")[0]
	_look(tech.pos + tech.forward() * 8.0 + tech.right() * -6.0 + Vector3(0, 3.5, 0), tech.pos + Vector3(0, 1, 0))
	await _save("enemy_technical")
	# the convoy rolling out to Haimbach
	mp._convoy_site = battle._site_names.find("Haimbach")
	mp._depart()
	var t0 := Time.get_ticks_msec()
	while mp._friendly_trucks()[0].pos.x < 330.0 and Time.get_ticks_msec() - t0 < 180000:
		await physics_frame
	var p: Vector3 = mp._friendly_trucks()[1].pos
	_look(p + Vector3(-30, 12, 26), p + Vector3(12, 0, -8))
	await _save("convoy_road")
	# a wrecked BTR
	for v: VehicleBrain in mp.vehicles:
		if v.kind == "btr70":
			mp.blast(v.pos, 5.0, 130.0)
			mp.blast(v.pos, 5.0, 130.0)
			for i in 10:
				await process_frame
			_look(v.pos + v.forward() * 10.0 + v.right() * -8.0 + Vector3(0, 5, 0), v.pos + Vector3(0, 1, 0))
			await _save("btr_wreck")
	quit()

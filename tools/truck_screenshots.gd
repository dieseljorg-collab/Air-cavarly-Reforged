extends SceneTree
## Screenshots of the gun trucks leaving the FOB by the west gate on the road to Haimbach
## (writes /tmp/shots/*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/truck_screenshots.gd
var world: Node3D


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
	print("saved ", name)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	var battle: Battlefield = world.get_node("Battlefield")
	var mp := battle.motor_pool
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = false
	var cam: Camera3D = null
	for c in world.get_children():
		if c is Camera3D:
			cam = c
	cam.set_process(false)
	cam.set_physics_process(false)
	# the truck park and the new road to the west gate
	cam.global_position = Vector3(10, 45, 70)
	cam.look_at(Vector3(95, 0, 5), Vector3.UP)
	for i in 20:
		await process_frame
	await _save("truck_park_road")
	# crew the trucks and send them to Haimbach
	var friends := battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY and s.alive())
	for v: VehicleBrain in mp._friendly_trucks():
		for seat in 2:
			var s: SoldierBrain = friends.pop_back()
			s.vehicle = v
			s.vehicle_seat = seat
			v.seats[seat] = s
			s.enter_vehicle()
	mp._convoy_site = battle._site_names.find("Haimbach")
	mp._depart()
	var t0 := Time.get_ticks_msec()
	while mp._friendly_trucks()[1].pos.x < 128.0 and Time.get_ticks_msec() - t0 < 120000:
		await physics_frame
	cam.global_position = Vector3(105, 22, 40)
	cam.look_at(mp._friendly_trucks()[1].pos + Vector3(10, 0, -5), Vector3.UP)
	for i in 4:
		await process_frame
	await _save("trucks_east_gate")
	while mp._friendly_trucks()[0].pos.x < 420.0 and Time.get_ticks_msec() - t0 < 180000:
		await physics_frame
	var p: Vector3 = mp._friendly_trucks()[1].pos
	cam.global_position = p + Vector3(-45, 25, 30)
	cam.look_at(p + Vector3(15, 0, -10), Vector3.UP)
	for i in 4:
		await process_frame
	await _save("trucks_on_village_road")
	quit()

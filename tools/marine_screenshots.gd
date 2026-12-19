extends SceneTree
## MARINE mode in the real scene: in the door at the base, the ride out from behind, on the
## ground after the insertion with the radio open, aiming down the sights, and the door gun.
## Writes /tmp/shots/marine_<what>.png.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/marine_screenshots.gd
var world: Node3D
var md: MarineDirector


func _initialize() -> void:
	GameSettings.ensure_loaded()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = true
	MarineDirector.class_id = "rifleman"
	MarineDirector.insert_mode = "land"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _phys(seconds: float, until: Callable = Callable()) -> void:
	for i in int(seconds * 60.0):
		await physics_frame
		if md.marine.health < 60.0 and md.marine.alive():
			md.marine.health = 100.0
		if until.is_valid() and until.call():
			return


func _shot(name: String) -> void:
	await _wait(4)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/marine_%s.png" % name)
	print("saved /tmp/shots/marine_%s.png" % name)


func _main() -> void:
	await _wait(10)
	md = world.get_node("Marine")
	for n in ["AirDefense", "RadioCalls"]:
		var nd := world.get_node_or_null(n)
		if nd:
			nd.process_mode = Node.PROCESS_MODE_DISABLED
	world.settle_map(md.heli.global_position)
	await _phys(3.0)
	md.cam.rel_yaw = -PI * 0.5 + 0.5
	await _shot("1_door_at_base")
	await _phys(30.0, func() -> bool: return md.state == "inbound" and md.heli.fm.radar_alt_ft() > 120.0)
	await _phys(6.0)
	md.cam.toggle_view()
	world.settle_map(md.heli.global_position)
	await _wait(20)
	await _shot("2_ride_out_chase")
	md.cam.toggle_view()
	await _phys(200.0, func() -> bool: return md.state in ["unload", "overwatch"] and md.marine.on_ground())
	world.settle_map(md.marine.pos)
	await _phys(4.0)
	md.cam.yaw = md.cam.yaw + PI * 0.7
	md.cam.pitch = -0.05
	await _wait(20)
	await _shot("3_on_the_ground")
	md.ui.radio_open = true
	await _wait(6)
	await _shot("4_radio")
	md.ui.radio_open = false
	md.marine.aiming = true
	await _phys(1.0)
	await _shot("5_aiming")
	md.marine.aiming = false
	md.cam.pitch = -0.35
	await _wait(4)
	md.radio("mark")
	await _phys(3.0)
	md.cam.pitch = -0.05
	await _shot("6_marked")
	# back aboard and up on the door gun
	md.request_pickup()
	await _phys(150.0, func() -> bool: return md.state == "pickup_wait")
	var door := md.heli.global_transform * Vector3(md.door_side * (md.heli.def.cabin_half_width + 1.2), 0, md.heli.def.door_z)
	md.marine.pos = Vector3(door.x, md.battle.ground_y(door), door.z)
	await _phys(2.0)
	md.set_stay_aboard(true)
	await _phys(90.0, func() -> bool: return md.state == "overwatch" and md.heli.fm.radar_alt_ft() > 150.0)
	await _phys(6.0)
	world.settle_map(md.heli.global_position)
	md.cam.rel_pitch = -0.35
	await _wait(20)
	await _shot("7_in_the_door_overwatch")
	md.take_gun()
	await _phys(2.0)
	await _shot("8_door_gun")
	MarineDirector.on = false
	quit()

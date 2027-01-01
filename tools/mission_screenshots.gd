extends SceneTree
## Screenshots of the mission screens (writes /tmp/shots/mission_*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/mission_screenshots.gd

func _save(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
	print("saved ", name)


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var menu: MissionMenu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	menu._pick = 1
	await _save("mission_menu")
	menu.queue_free()

	load("res://tests/sample_missions.gd").add()
	MissionDirector.selected = "t_evac"
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await _save("unused", 5)
	var dir: MissionDirector = world.get_node("Mission")
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	# airborne on the way to the LZ, so the beacon shows up ahead
	var t: Terrain = world.terrain
	heli.fm.reset(Vector3(-200, t.height(-200, -500) + 60.0, -500))
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	await _save("mission_hud", 40)
	# land at the LZ, pick them up, back to the pad
	var lz: Vector2 = GermanyBattle.lz("LZ HAWK")
	heli.fm.reset(Vector3(lz.x, world.ground_height(Vector3(lz.x, 0, lz.y)), lz.y))
	for i in 10:
		await physics_frame
	battle.request_drop()
	for i in 60 * 40:
		await physics_frame
		if battle.aboard() == 6:
			break
	print("aboard ", battle.aboard())
	heli.fm.reset(Vector3.ZERO)
	for i in 60 * 5:
		await physics_frame
	await _save("mission_debrief", 10)
	quit()

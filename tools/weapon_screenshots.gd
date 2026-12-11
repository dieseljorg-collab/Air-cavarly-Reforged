extends SceneTree
## Screenshots of the soldiers with their weapons, both sides, every role (writes /tmp/shots/*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/weapon_screenshots.gd
var world: Node3D


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
	print("saved ", name)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = false
	var cam: Camera3D = null
	for c in world.get_children():
		if c is Camera3D:
			cam = c
	cam.set_process(false)
	cam.set_physics_process(false)
	var base := Vector3(0, 0, 30)
	var soldiers: Array[Soldier] = []
	var roles := ["rifleman", "machine_gunner", "sniper", "rpg", "medic"]
	for team in [SoldierBrain.FRIENDLY, SoldierBrain.ENEMY]:
		for i in roles.size():
			var b := SoldierBrain.new(900 + team * 10 + i, team, base + Vector3(-5.0 + i * 2.2, 0, team * 3.5))
			b.set_role(roles[i])
			b.facing = PI * 0.5            # face -X, show the right side to a camera on +Z
			b.state = SoldierBrain.State.GUARD
			var s := Soldier.new(b)
			world.add_child(s)
			soldiers.append(s)
	for k in 3:
		for s in soldiers:
			s.sync(0.016, Transform3D.IDENTITY, false)
		await process_frame
	cam.fov = 40
	cam.global_position = base + Vector3(-0.6, 1.6, 9.5)
	cam.look_at(base + Vector3(-0.6, 1.0, 1.7), Vector3.UP)
	await _save("weapons_soldiers_lineup")
	# close-ups: US rifleman + MG, enemy RPG + PKM
	cam.fov = 35
	cam.global_position = base + Vector3(-3.6, 1.6, 2.6)
	cam.look_at(base + Vector3(-3.9, 1.25, 0), Vector3.UP)
	await _save("weapons_us_closeup")
	cam.global_position = base + Vector3(-1.4, 1.7, 7.0)
	cam.look_at(base + Vector3(-2.2, 1.25, 3.5), Vector3.UP)
	await _save("weapons_enemy_closeup")
	# from behind and above, like from a hovering helicopter at 25 m
	cam.fov = 55
	cam.global_position = base + Vector3(14, 25, 14)
	cam.look_at(base + Vector3(-0.6, 0, 1.7), Vector3.UP)
	await _save("weapons_from_heli")
	quit()

extends SceneTree
## Screenshots of the FOB turnaround and of the moved enemy positions (writes /tmp/shots/*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/fob_screenshots.gd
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
	for i in 5:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	# shot up, three of the squad lost, guns empty
	for z in heli.damage.zones:
		if z.system != "crew":
			z.hp = z.max_hp * 0.3
	heli.damage.fuel = heli.damage.fuel_capacity * 0.2
	for g: DoorGunner in heli.guns.guns.values():
		g.ammo = 0
	var killed := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and killed < 3:
			s.state = SoldierBrain.State.DEAD
			killed += 1
	# wait until the crew is at work and the replacements are on their way
	var t0 := Time.get_ticks_msec()
	while battle.status_extra == "" and Time.get_ticks_msec() - t0 < 60000:
		await physics_frame
	for i in 60:
		await physics_frame
	await _save("fob_service_hud")
	var t: Terrain = world.terrain
	var cam: Camera3D = null
	for c in world.get_children():
		if c is Camera3D:
			cam = c
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.global_position = Vector3(-25, 14, 45)
	cam.look_at(Vector3(0, 1, 15), Vector3.UP)
	for i in 20:
		await process_frame
	await _save("fob_replacements")
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = false
	var o := MapLayout.OBJECTIVE
	cam.global_position = Vector3(o.x - 40, t.height(o.x, o.y + 320) + 60, o.y + 320)
	cam.look_at(Vector3(o.x, t.height(o.x, o.y), o.y), Vector3.UP)
	for i in 20:
		await process_frame
	await _save("objective_north")
	cam.global_position = Vector3(0, 450, 900)
	cam.look_at(Vector3(0, 0, -700), Vector3.UP)
	for i in 20:
		await process_frame
	await _save("safe_zone_overview")
	quit()

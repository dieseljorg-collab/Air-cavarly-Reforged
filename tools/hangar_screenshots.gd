extends SceneTree
## Screenshots of SWAP AIRCRAFT at the base and of a captured position (writes /tmp/shots/*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/hangar_screenshots.gd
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


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _main() -> void:
	await _wait(5)
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var fob: FobService = world.get_node("FobService")
	var controls: TouchControls = heli.controls
	for i in 150:
		await physics_frame
	controls.menu_open = true
	await _wait(10)
	await _save("hangar_menu_button")
	controls.menu_open = false
	# a fuel cell shot through on the last sortie
	heli.damage.damage_zone(heli.damage.zone("fuel"), 99999.0)
	fob.open_hangar()
	await _wait(10)
	await _save("hangar_panel")
	var why := fob.swap("mi8")
	fob.close_hangar()
	print("swap: '", why, "' now ", heli.def.id)
	for i in 600:
		await physics_frame
	await _save("hangar_now_mi8")
	fob.open_hangar()
	await _wait(10)
	await _save("hangar_panel_repair")
	fob.close_hangar()

	# the objective: defenders down, one of the squad at the pole, the flag going up
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and battle._site_of.get(s.id, -1) == 0:
			s.state = SoldierBrain.State.DEAD
			s.health = 0.0
	var fp := battle.flag_position(0)
	var n := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.alive() and n < 3:
			s.state = SoldierBrain.State.GUARD
			s.holds_post = true
			s.pos = fp + Vector3(1.5 + n * 1.2, 0, 1.0 + n * 0.8)
			s.pos.y = battle.ground_y(s.pos)
			s.guard_post = s.pos
			s.guard_facing = 0.0
			n += 1
	var cam: Camera3D = null
	for c in world.get_children():
		if c is Camera3D:
			cam = c
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.global_position = fp + Vector3(-9, 5, 12)
	cam.look_at(fp + Vector3(0, 3.2, 0), Vector3.UP)
	world.settle_map(fp)
	for i in 300:
		await physics_frame
	await _save("flag_raising")
	for i in 400:
		await physics_frame
	print("captured: ", battle.site_taken(0))
	await _save("flag_captured")
	quit()

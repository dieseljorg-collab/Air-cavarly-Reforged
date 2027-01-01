extends SceneTree
## Screenshots of the C-130H in the game (writes /tmp/shots/c130_*.jpg):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/c130_screenshots.gd -- [shot names]
var world: Node3D
var cam: Camera3D
var heli: Helicopter
var hud: CanvasLayer
var only: PackedStringArray


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = "c130"
	only = OS.get_cmdline_user_args()
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _snap(id: String, from: Vector3, to: Vector3, fov := 50.0) -> void:
	if not only.is_empty() and id not in only:
		return
	var x := heli.global_transform
	if cam.is_processing():
		cam.set_process(false)
	cam.near = 0.05
	cam.fov = fov
	cam.global_position = x * from
	cam.look_at(x * to, Vector3.UP)
	hud.visible = false
	await _save(id)


func _save(id: String) -> void:
	world.settle_map(heli.global_position)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/c130_%s.jpg" % id, 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


## The game's own view, with its buttons.
func _player(id: String, mode: int) -> void:
	if not only.is_empty() and id not in only:
		return
	hud.visible = true
	cam.set_process(true)
	(cam as HeliCamera).mode = mode as HeliCamera.Mode
	for i in 40:
		heli._process(0.03)
		cam._process(0.1)
	await _save(id)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	heli = world.get_node("BlackHawk")
	for c in world.get_children():
		if c is HeliCamera:
			cam = c
		if c is CanvasLayer and hud == null:
			hud = c
	heli.set_physics_process(false)
	var fm := heli.wings()
	print(heli.def.display_name, " at ", fm.pos, " heading ", int(fm.heading_deg()))
	await _snap("ramp", Vector3(-24, 5, -22), Vector3(0, 4, 0))
	await _player("start", HeliCamera.Mode.CHASE)
	await _player("cockpit", HeliCamera.Mode.COCKPIT)
	# the ramp and the doors open
	for a in ["Ramp_Open", "CabinDoor_L_Open", "CrewDoor_Open"]:
		heli._door_target[a] = 1.0
	for i in 200:
		heli._animate(0.05)
	await _snap("rear", Vector3(9, 3.0, 20), Vector3(0, 2.5, 4))
	await _snap("hold", Vector3(0.2, 2.6, 7.5), Vector3(0, 2.0, -6), 70.0)
	await _snap("door", Vector3(0.6, 2.6, 0.5), Vector3(-1.9, 2.0, 4.6), 70.0)
	await _snap("wheels", Vector3(-8, 1.2, 5), Vector3(-1.8, 1.0, 0.4), 40.0)
	for a in ["Ramp_Open", "CabinDoor_L_Open", "CrewDoor_Open"]:
		heli._door_target[a] = 0.0
	# in the air, wheels up
	var at := fm.pos + Vector3(900, 160, 200)
	fm.start_flying(at, 85.0, 110.0)
	heli.gear_target = 1.0
	for i in 240:
		fm.step(1.0 / 60.0)
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._animate(0.05)
	fm.cyclic.x = 0.6
	for i in 90:
		fm.step(1.0 / 60.0)
		heli._animate(0.05)
	heli.global_transform = Transform3D(fm.basis, fm.pos)
	await _snap("fly", Vector3(-26, 9, -26), Vector3(0, 4, 1))
	await _snap("fly_low", Vector3(17, -5, -24), Vector3(0, 4, 1))
	await _player("chase", HeliCamera.Mode.CHASE)
	await _player("cockpit_air", HeliCamera.Mode.COCKPIT)
	# on the approach: everything down
	fm.cyclic.x = 0.0
	fm.flap_target = 1.0
	fm.vel = fm.vel.normalized() * 62.0
	heli.gear_target = 0.0
	for i in 300:
		fm.step(1.0 / 60.0)
		heli._animate(0.05)
	heli.global_transform = Transform3D(fm.basis, fm.pos)
	await _snap("approach", Vector3(-22, 3, -24), Vector3(0, 3.5, 1))
	quit()

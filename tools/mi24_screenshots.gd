extends SceneTree
## Mi-24A details through the game: the pilot's instruments (cockpit camera), the ATGM sight with
## a Falanga in flight, the gear coming up in a hover, and the troop cabin. Writes
## /tmp/shots/mi24_<name>.png. Run (OpenGL):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/mi24_screenshots.gd
var world: Node3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "mi24a"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String, frames := 6) -> void:
	for i in frames:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/mi24_%s.png" % name)
	print("saved /tmp/shots/mi24_%s.png" % name)


func _main() -> void:
	for i in 10:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
	heli.fm.engine_on = true
	for i in 90:
		await process_frame
	# pilot's panel: cockpit camera, looking down at the instruments
	cam.cycle_view()
	await _save("cockpit", 20)
	cam.cycle_view(); cam.cycle_view()
	# ATGM sight: fire a Falanga and look through the sight while it flies
	heli.missiles.fire()
	await _save("atgm_sight", 25)
	# gear up in a hover, from the side
	heli.fm.reset(heli.fm.pos + Vector3(0, 25, 0))
	heli.fm.on_ground = false
	heli.gear_target = 1.0
	cam.set_process(false)
	cam.fov = 50.0
	for i in 420:
		heli.fm.vel = Vector3.ZERO
		heli.fm.pos.y = heli.spawn.y + 25.0
		var x := heli.global_transform
		cam.global_position = x * Vector3(-12, 1.5, -3)
		cam.look_at(x * Vector3(0, 1.4, -1.0))
		await process_frame
	await _save("gear_up", 2)
	# the troop cabin, from the back looking forward
	cam.fov = 80.0
	for i in 6:
		heli.fm.vel = Vector3.ZERO
		heli.fm.pos.y = heli.spawn.y + 25.0
		var xf := heli.global_transform
		cam.global_position = xf * Vector3(0.0, 2.05, 1.45)
		cam.look_at(xf * Vector3(0.0, 1.6, -2.4))
		await process_frame
	print("cabin camera at ", heli.global_transform.affine_inverse() * cam.global_position)
	await _save("cabin", 1)
	# the troops from outside, beside the left cabin door: nothing may poke through the skin
	cam.fov = 55.0
	for i in 6:
		heli.fm.vel = Vector3.ZERO
		heli.fm.pos.y = heli.spawn.y + 25.0
		var xf := heli.global_transform
		cam.global_position = xf * Vector3(-4.5, 2.2, -0.9)
		cam.look_at(xf * Vector3(0.0, 1.6, -0.9))
		await process_frame
	await _save("cabin_outside", 1)
	quit()

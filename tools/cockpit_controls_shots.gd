extends SceneTree
## The flight controls and the crew's hands and feet on them, in the game: for each aircraft
## /tmp/shots/ctl_<id>_<pose>_<view>.png, poses centred / worked (stick forward and right, collective
## up, right pedal), views eye (the pilot looking down) and crew (from between the seats, him shown).
## xvfb-run -a -s "-screen 0 960x540x24" godot --rendering-driver opengl3 --path . --resolution 960x540 --script res://tools/cockpit_controls_shots.gd -- ah64 [...]
const POSES := {"centred": [0.5, 0.5, 0.35, 0.5], "worked": [0.0, 1.0, 1.0, 1.0]}
var world: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	GameSettings.ensure_loaded()
	_main.call_deferred()


func _main() -> void:
	for id in OS.get_cmdline_user_args():
		GameSettings.aircraft_id = id
		world = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		for i in 4:
			await process_frame
		var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
		world.settle_map(heli.model.global_transform.origin)
		for i in 3:
			await process_frame
		var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
		cam.mode = HeliCamera.Mode.COCKPIT
		for i in 3:
			await process_frame
		cam.set_process(false)
		heli.set_process(false)
		for c in world.find_children("*", "CanvasLayer", true, false):
			(c as CanvasLayer).visible = false
		var xf := heli.model.global_transform
		var eye := heli.def.cockpit_eye
		for pose in POSES:
			var v: Array = POSES[pose]
			heli.anim.set_value("Cyclic_Pitch", v[0])
			heli.anim.set_value("Cyclic_Roll", v[1])
			heli.anim.set_value("Collective", v[2])
			heli.anim.set_value("Pedals", v[3])
			heli.anim.apply()
			cam.global_position = xf * eye
			cam.look_at(xf * (eye + Vector3(0, -0.85, -0.75)), xf.basis.y)
			cam.fov = 75.0
			await _save("%s_%s_eye" % [id, pose])
			for n in heli.def.cockpit_hide:
				(heli.model.find_child(n, true, false) as Node3D).visible = true
			var s := signf(eye.x) if absf(eye.x) > 0.1 else 1.0
			cam.global_position = xf * (eye + Vector3(-s * 0.42, 0.0, -0.62))
			cam.look_at(xf * (eye + Vector3(0, -0.52, -0.10)), xf.basis.y)
			cam.fov = 85.0
			await _save("%s_%s_crew" % [id, pose])
			for n in heli.def.cockpit_hide:
				(heli.model.find_child(n, true, false) as Node3D).visible = false
		world.queue_free()
		await process_frame
	quit()


func _save(name: String) -> void:
	for i in 2:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/ctl_%s.png" % name)

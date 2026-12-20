extends SceneTree
## Any aircraft in the game (the helicopters rebuilt from imported models, tools/heli/): writes
## /tmp/shots/<id>_*.png and a sheet /tmp/shots/<id>_sheet.png: outside views, the pilot's seat
## looking ahead, left and right, every gun station from the game's own gunner eye (the view the
## player gets), the cabin with the squad aboard and the doors / ramp open.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/heli_screenshots.gd -- ch47
var world: Node3D
var cam: Camera3D
var id := "ch47"
var shots: Array[Image] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		id = args[0]
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = id
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/%s_%s.png" % [id, name])
	var small := img.duplicate() as Image
	small.resize(640, 360)
	shots.append(small)
	print("saved ", name)


func _look(xf: Transform3D, from: Vector3, at: Vector3, fov := 50.0) -> void:
	cam.global_position = xf * from
	cam.look_at(xf * at, Vector3.UP)
	cam.fov = fov
	cam.current = true


func _main() -> void:
	for i in 5:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	print("flying ", heli.def.id, " placeholder ", heli.model.has_meta("placeholder"))
	cam = Camera3D.new()
	root.add_child(cam)
	# the game's camera shows the pilot again every frame while it chases
	for c in world.find_children("*", "HeliCamera", true, false):
		c.set_process(false)
	var xf := heli.model.global_transform
	world.settle_map(xf.origin)
	var d := heli.def
	var size := maxf(d.chase_distance * 0.75, 10.0)
	_look(xf, Vector3(-0.55, 0.22, -0.8) * size, Vector3(0, 1.8, -1.0))
	await _save("front34")
	_look(xf, Vector3(-1.0, 0.1, 0.05) * size * 1.1, Vector3(0, 1.8, 0.5))
	await _save("side")
	_look(xf, Vector3(0.6, 0.3, 0.9) * size, Vector3(0, 1.8, 1.0))
	await _save("rear34")
	# the pilot's seat, his own body hidden as the cockpit camera does
	for n in d.cockpit_hide:
		var b := heli.model.find_child(n, true, false) as Node3D
		if b:
			b.visible = false
	_look(xf, d.cockpit_eye, d.cockpit_eye + Vector3(0, -0.7, -4.0), 75.0)
	await _save("cockpit")
	_look(xf, d.cockpit_eye, d.cockpit_eye + Vector3(-4.0, -0.9, -2.0), 75.0)
	await _save("cockpit_left")
	_look(xf, d.cockpit_eye, d.cockpit_eye + Vector3(4.0, -0.9, -2.0), 75.0)
	await _save("cockpit_right")
	for n in d.cockpit_hide:
		var b := heli.model.find_child(n, true, false) as Node3D
		if b:
			b.visible = true
	# doors open (all of them), the squad in its seats
	for a in d.doors.values():
		heli._door_target[a] = 1.0
	for i in 200:
		await process_frame
	if heli.guns and heli.guns.available():
		for st in heli.guns.guns.keys():
			heli.guns.set_station(st)
			for i in 10:
				await process_frame
			var e := heli.guns.eye_transform()
			print("gunner eye ", st, " ", heli.global_transform.affine_inverse() * e.origin, " look ", heli.global_transform.basis.inverse() * -e.basis.z)
			cam.global_transform = e
			cam.fov = 70.0
			await _save("gunner_" + String(st).to_lower())
		heli.guns.set_station("")
	if heli.sight:
		heli.sight.enter()
		for i in 10:
			await process_frame
		cam.global_transform = heli.sight.eye_transform()
		cam.fov = 40.0
		await _save("sight")
		heli.sight.leave()
	if not d.seats.is_empty():
		var z0 := 1e9
		var z1 := -1e9
		for st in d.seats:
			z0 = minf(z0, st.z)
			z1 = maxf(z1, st.z)
		_look(xf, Vector3(0, d.cabin_floor + 0.95, z1 + 0.25), Vector3(0, d.cabin_floor + 0.45, z0 - 1.5), 80.0)
		await _save("cabin")
		_look(xf, Vector3(-4.5, 1.8, d.door_z + 1.0), Vector3(0, 1.2, d.door_z), 55.0)
		await _save("door_l")
	_look(xf, Vector3(0.9, 0.35, 0.75) * size * 0.8, Vector3(0, 1.4, 2.0))
	await _save("rear_open")
	# contact sheet
	var w := 640
	var h := 360
	var cols := 3
	var rows := int(ceil(shots.size() / float(cols)))
	var sheet := Image.create(w * cols, h * rows, false, Image.FORMAT_RGBA8)
	for i in shots.size():
		var s := shots[i]
		s.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(s, Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png("/tmp/shots/%s_sheet.png" % id)
	print("sheet saved")
	quit()

extends SceneTree
## Pictures of the A-10 from outside, as the game draws it: xvfb-run godot --path . -s tools/a10_outside_shots.gd -- view ...
## A view is a name below or name=round,up,away,aim x,y,z[,gear]. A10_LIVE=1 starts everything; A10_SET=id=setting,...; A10_NIGHT=1.

const VIEWS := {"all": [35, 12, 21, 0, -0.2, 4.6], "nose": [48, 8, 7, 0, 0.1, -0.2], "gear": [60, -3, 5, -2.6, -1.3, 5.6], "load": [28, 2, 8, -3.6, -0.8, 5.0],
	"engine": [32, 10, 6.5, -1.4, 0.8, 8.2], "tail": [140, 12, 11, 0, 0.6, 11.5]}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.size = Vector2i(1600, 900)
	await process_frame
	var sc := A10Scene.new()
	root.add_child(sc)
	await process_frame
	sc.set_process(false)
	sc.touch.visible = OS.get_environment("A10_TOUCH") != ""
	if OS.get_environment("A10_LIVE") != "":
		sc.s.warm_start()
		for k in 60 * 60: sc.s.step(1.0 / 60.0)
	for kv in OS.get_environment("A10_SET").split(",", false):
		if "=" in kv: sc.s.sw[kv.get_slice("=", 0)] = kv.get_slice("=", 1).to_float()
		else: sc.s.press(kv)
	for k in 60 * 12: sc.s.step(1.0 / 60.0)
	if OS.get_environment("A10_NIGHT") != "": sc.ramp.set_night(true)
	if OS.get_environment("A10_SEAT") != "":
		for v: Array in [["back_l", 128, 2], ["back_r", -128, 2], ["side_l", 92, -10], ["side_r", -92, -10]]:
			sc.look = Vector2(v[1], v[2])
			for k in 30: sc._process(0.05)
			await _save("seat_" + v[0])
		quit()
		return
	sc.go_outside(true)
	for w in OS.get_cmdline_user_args():
		var v: Array = VIEWS[w] if VIEWS.has(w) else Array(w.get_slice("=", 1).split_floats(","))
		if v.size() > 6: sc.outside.gear = v[6]
		sc.orbit = Vector3(v[0], v[1], v[2])
		sc.aim = Vector3(v[3], v[4], v[5])
		for k in 40: sc._process(0.05)
		await _save("out_" + w.get_slice("=", 0))
	quit()


func _save(nm: String) -> void:
	for k in 3: await process_frame
	root.get_texture().get_image().save_png("/tmp/shots/%s.png" % nm)

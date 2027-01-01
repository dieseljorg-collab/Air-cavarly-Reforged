extends SceneTree
## How steady the cockpit is on the screen far from the middle of the world, where positions get
## coarse (32-bit floats): moves the aircraft smoothly and compares the panel from frame to frame.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/jitter_probe.gd
func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false
	FramePace.hold = true
	FramePace.level = 0
	change_scene_to_file("res://scenes/main.tscn")
	for i in 6: await process_frame
	var world := current_scene
	var full: FullPit = world.get_node("FullPit")
	var heli: Helicopter = world.get_node("BlackHawk")
	full.cam.cycle_view()
	for i in 40: await process_frame
	heli.set_physics_process(false)
	heli.set_process(false)
	for at: Vector3 in [Vector3(300, 300, -300), Vector3(22000, 300, -19000)]:
		world.settle_map(at)
		var last: Image = null
		var sum := 0.0
		var worst := 0.0
		for k in 14:
			heli.global_position = at + Vector3(0.0137, 0.0041, -0.0093) * k
			heli.global_rotation = Vector3(0.03, 0.7 + k * 0.0001, 0.01)
			await process_frame
			await process_frame
			var im := root.get_viewport().get_texture().get_image()
			im = im.get_region(Rect2i(500, 470, 600, 200))       # the panel, not the view outside
			im.convert(Image.FORMAT_L8)
			if last and k > 3:
				var a := im.get_data()
				var b := last.get_data()
				var d := 0
				for i in a.size():
					d += absi(a[i] - b[i])
				sum += float(d) / a.size()
				worst = maxf(worst, float(d) / a.size())
			last = im
			if k > 7: root.get_viewport().get_texture().get_image().save_png("/tmp/shots/jit_%d_%d.png" % [int(at.x), k])
		print("jitter at %s: mean change %.3f, worst %.3f (of 255)" % [at, sum / 10.0, worst])
	quit()

extends SceneTree
## Door gunner screenshots (writes /tmp/shots/gunner_view_<side>.png and gunner_outside.png):
##   gunner_view_*: a 3x3 grid through the gunner's eyes, columns yaw -45 / 0 / +45,
##                  rows pitch -45 / 0 / +15 (the corners of the aim range).
##   gunner_outside: both gunners from outside the window at three aim angles.
## The Vulkan (Mobile) renderer can deadlock on lavapipe in the cloud; OpenGL works:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/gunner_screenshots.gd
var world: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _grab(w: int, h: int, crop := Rect2i()) -> Image:
	for i in 3:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	if crop.size != Vector2i.ZERO:
		img = img.get_region(crop)
	img.resize(w, h)
	return img


func _sheet(imgs: Array, cols: int, path: String) -> void:
	var w: int = imgs[0].get_width()
	var h: int = imgs[0].get_height()
	var sheet := Image.create(w * cols, h * ceili(imgs.size() / float(cols)), false, imgs[0].get_format())
	for i in imgs.size():
		sheet.blit_rect(imgs[i], Rect2i(0, 0, w, h), Vector2i((i % cols) * w, (i / cols) * h))
	sheet.save_png(path)
	print("saved ", path)


func _main() -> void:
	for i in 6:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	for side in heli.guns.guns:
		heli.guns.set_station(side)
		var g: DoorGunner = heli.guns.current()
		var imgs := []
		for p in [-45, 0, 15]:
			for y in [-45, 0, 45]:
				g.yaw = deg_to_rad(y)
				g.pitch = deg_to_rad(p)
				imgs.append(await _grab(533, 240))
		_sheet(imgs, 3, "/tmp/shots/gunner_view_%s.png" % side)
	heli.guns.set_station("")
	var cam: Camera3D = world.find_children("*", "HeliCamera", true, false)[0]
	cam.set_process(false)
	cam.fov = 60.0
	var outside := []
	for side in heli.guns.guns:
		var g: DoorGunner = heli.guns.guns[side]
		for a in [[0, 0], [40, -35], [-40, 12]]:
			g.yaw = deg_to_rad(a[0])
			g.pitch = deg_to_rad(a[1])
			var piv := g.pitch_node.global_position
			var out := piv - heli.global_position
			out.y = 0.0
			out = out.normalized()
			cam.global_position = piv + out * 1.5 + Vector3(0, 0.3, 0)
			cam.look_at(piv + Vector3(0, -0.1, 0) - out * 0.4, Vector3.UP)
			outside.append(await _grab(533, 240, Rect2i(400, 0, 1067, 480)))
	_sheet(outside, 3, "/tmp/shots/gunner_outside.png")
	quit()

extends SceneTree
## Each helicopter in the game, parked and hovering, from outside and the cockpit.
## Writes /tmp/shots/aircraft_<id>.png. Run (OpenGL, the Vulkan driver deadlocks on lavapipe):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/aircraft_screenshots.gd -- uh1b
var world: Node3D
var id := "uh1b"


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


func _grab() -> Image:
	for i in 4:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.resize(640, 360)
	return img


func _main() -> void:
	for i in 10:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	print("flying ", heli.def.id, " model ", heli.def.model_path, " placeholder ", heli.model.has_meta("placeholder"))
	print("clips: ", ", ".join(PackedStringArray(heli.anim.names())))
	print("guns: ", heli.guns.guns.keys(), " rockets: ", heli.rockets.left)
	var cam: Camera3D = world.find_children("*", "HeliCamera", true, false)[0]
	cam.set_process(false)
	cam.fov = 55.0
	var imgs := []
	var x := heli.global_transform
	for v in [[Vector3(-9, 3.5, -11), Vector3(0, 1.5, 0)], [Vector3(12, 5, 6), Vector3(0, 1.5, 0)]]:
		cam.global_position = x * v[0]
		cam.look_at(x * v[1])
		imgs.append(await _grab())
	# engine on, hover a little
	heli.fm.engine_on = true
	for i in 400:
		await physics_frame
	cam.global_position = x * Vector3(-10, 4, -6)
	cam.look_at(x * Vector3(0, 2, 0))
	imgs.append(await _grab())
	cam.global_position = heli.global_transform * heli.def.cockpit_eye
	cam.global_basis = heli.global_basis
	cam.fov = 75.0
	imgs.append(await _grab())
	var w: int = imgs[0].get_width()
	var h: int = imgs[0].get_height()
	var sheet := Image.create(w * 2, h * 2, false, imgs[0].get_format())
	for i in imgs.size():
		sheet.blit_rect(imgs[i], Rect2i(0, 0, w, h), Vector2i((i % 2) * w, (i / 2) * h))
	sheet.save_png("/tmp/shots/aircraft_%s.png" % id)
	print("saved /tmp/shots/aircraft_%s.png rpm %.2f" % [id, heli.fm.rpm])
	quit()

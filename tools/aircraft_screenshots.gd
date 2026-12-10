extends SceneTree
## Each helicopter in the game through the game's own cameras: chase, cockpit, left door gunner,
## and the left door shut (gun stowed) from outside. Writes /tmp/shots/aircraft_<id>.png.
## Run (OpenGL, the Vulkan driver deadlocks on lavapipe):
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


func _grab(frames := 4) -> Image:
	for i in frames:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.resize(640, 360)
	return img


func _main() -> void:
	for i in 10:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	print("flying ", heli.def.id, " placeholder ", heli.model.has_meta("placeholder"))
	var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
	heli.fm.engine_on = true
	var imgs := []
	imgs.append(await _grab(90))                       # chase
	cam.cycle_view()                                   # cockpit
	imgs.append(await _grab(10))
	cam.cycle_view(); cam.cycle_view()                 # back to chase
	if heli.guns.available():
		heli.guns.set_station("L")
		imgs.append(await _grab(10))                   # left gunner
		heli.guns.set_station("")
		# shut the left cabin door: the gun swings in
		heli._door_target[heli.def.cabin_doors[0]] = 0.0
		for i in 150:
			await process_frame
	else:
		# pilot's weapons: cannon burst, a HOT in flight, gunsight on the HUD
		heli.cannon.bullets = world.find_children("*", "Bullets", true, false)[0]
		for i in 40:
			heli.controls.weapon_trigger["cannon"] = true
			await process_frame
		if heli.missiles.has_missiles():
			heli.missiles.fire()
		imgs.append(await _grab(20))
		heli.controls.weapon_trigger["cannon"] = false
	cam.set_process(false)
	cam.fov = 50.0
	var x := heli.global_transform
	cam.global_position = x * Vector3(-9, 2.5, -2)
	cam.look_at(x * Vector3(0, 1.4, -0.5))
	imgs.append(await _grab())
	var w: int = imgs[0].get_width()
	var h: int = imgs[0].get_height()
	var sheet := Image.create(w * 2, h * 2, false, imgs[0].get_format())
	for i in imgs.size():
		sheet.blit_rect(imgs[i], Rect2i(0, 0, w, h), Vector2i((i % 2) * w, (i / 2) * h))
	sheet.save_png("/tmp/shots/aircraft_%s.png" % id)
	print("saved /tmp/shots/aircraft_%s.png" % id)
	quit()

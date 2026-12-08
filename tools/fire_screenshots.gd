extends SceneTree
## Engine fire in the real scene: MENU flashing, the menu open with FIRE EXT, the bottle fired,
## and the caution panel. Writes /tmp/shots/fire_<aircraft>_<what>.png at the window size.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/fire_screenshots.gd -- uh60
var world: Node3D
var id := "uh60"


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


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(name: String) -> void:
	await _wait(2)
	var p := "/tmp/shots/fire_%s_%s.png" % [id, name]
	root.get_viewport().get_texture().get_image().save_png(p)
	print("saved ", p)


func _main() -> void:
	await _wait(10)
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var tc: TouchControls = world.find_children("*", "TouchControls", true, false)[0]
	world.get_node("FobService").set_physics_process(false)    # the ground crew would put it out
	tc.set_tilt(true)
	tc.tilt_available = true
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	await _wait(30)
	var z := heli.damage.zone("engine_1")
	z.hp = z.max_hp * 0.4
	z.on_fire = true
	heli.damage._event(z.name + " FIRE", 2, "fire", z)
	await _wait(12)
	await _shot("warning")
	if heli.def.fire_bottles.is_empty():
		tc.menu_open = true
		await _wait(10)
		await _shot("menu")
	elif heli.def.fire_auto_first:
		await _wait(60)
		tc.menu_open = true
		await _wait(10)
		await _shot("after_auto")
	else:
		tc.menu_open = true
		await _wait(10)
		await _shot("menu")
		heli.damage.bottle_success = 1.0
		tc.action.emit("fire_ext")
		await _wait(20)
		await _shot("fired")
	quit()

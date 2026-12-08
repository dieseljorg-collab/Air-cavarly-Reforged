extends SceneTree
## The round ROCKETS fire button in the real scene, driven with simulated touches. Checks that a
## tap fires one pair, holding ripples more, it hides at a door gun and with the menu open, and
## aircraft without pods get no button. Writes /tmp/shots/rockets_<what>.png at the window size.
## Run (OpenGL, the Vulkan driver deadlocks on lavapipe), phone aspect 20:9:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/rocket_button_screenshots.gd -- uh1b
var world: Node3D
var id := "uh1b"
var fails := 0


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
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/rockets_%s_%s.png" % [id, name])
	print("saved /tmp/shots/rockets_%s_%s.png" % [id, name])


func _touch(index: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = p
	e.pressed = down
	Input.parse_input_event(e)


func _check(what: String, ok: bool) -> void:
	print("%s: %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


func _main() -> void:
	await _wait(10)
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var tc: TouchControls = world.find_children("*", "TouchControls", true, false)[0]
	var has_pods := not heli.def.rocket_muzzles.is_empty()
	print("flying ", heli.def.id, ", pods ", heli.def.rocket_muzzles.size())
	heli.fm.engine_on = true
	tc.set_tilt(true)
	tc.tilt_available = true          # as on a phone: the square tilt indicator, no stick
	await _wait(60)
	_check("no ROCKETS button in the top row", tc._buttons().all(func(b: Array) -> bool: return b[0] != "rockets"))
	_check("round button shown only with pods", tc.rocket_button_shown() == has_pods)
	if not has_pods:
		await _shot("none")
		_finish()
		return
	var c := tc.rocket_center()
	_check("button clear of the tilt indicator", c.distance_to(tc._right_center()) > tc.rocket_radius() + tc._stick_radius() * 0.7)
	_check("button clear of the pedals", c.x - tc.rocket_radius() > tc._pedal_center().x + tc._pedal_half())
	await _shot("idle")
	var full := heli.rockets.left
	# a tap: one pair
	_touch(0, c, true)
	await _wait(2)
	_touch(0, c, false)
	await _wait(30)
	_check("tap fires one pair (%d -> %d)" % [full, heli.rockets.left], heli.rockets.left == full - heli.def.rocket_muzzles.size())
	# hold: ripple
	var before := heli.rockets.left
	_touch(1, c, true)
	await _wait(40)
	await _shot("firing")
	await _wait(20)
	_touch(1, c, false)
	_check("holding ripples pairs (%d -> %d)" % [before, heli.rockets.left], before - heli.rockets.left >= 3 * heli.def.rocket_muzzles.size())
	var after := heli.rockets.left
	await _wait(30)
	_check("letting go stops firing", heli.rockets.left == after)
	# tilt off: the cyclic stick comes back, the button must not sit on it
	tc.set_tilt(false)
	tc.tilt_available = false
	await _shot("cyclic_stick")
	tc.set_tilt(true)
	tc.tilt_available = true
	# at a door gun and with the menu open the button is gone
	if heli.guns and heli.guns.available():
		heli.guns.set_station("L")
		await _wait(5)
		_check("hidden at a door gun", not tc.rocket_button_shown())
		await _shot("gunner")
		heli.guns.set_station("")
		await _wait(5)
	tc.menu_open = true
	await _wait(2)
	_check("hidden with the menu open", not tc.rocket_button_shown())
	tc.menu_open = false
	_finish()


func _finish() -> void:
	print("rocket button: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)

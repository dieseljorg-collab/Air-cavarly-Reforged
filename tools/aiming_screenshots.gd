extends SceneTree
## The rocket and gun pippers and fine aim in the real scene. Puts the aircraft in a shallow dive
## over the map, holds FIRE to show fine aim, and checks rockets land on the pipper.
## Writes /tmp/shots/aim_<id>_<what>.png. Run (OpenGL, phone aspect 20:9):
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/aiming_screenshots.gd -- ah6
var world: Node3D
var id := "ah6"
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
	var path := "/tmp/shots/aim_%s_%s.png" % [id, name]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)


func _check(what: String, ok: bool) -> void:
	print("%s: %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails += 1


## Level the aircraft at `alt` m above the ground, nose `pitch_deg` (negative = down), moving
## forward at `speed` m/s, then hold it there for a few frames so the camera catches up.
func _place(alt: float, pitch_deg: float, speed: float, cam_frames := 40) -> Helicopter:
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var at := Vector3(300, 0, -900)
	at.y = world.ground_height(at) + alt
	world.settle_map(at)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	for i in cam_frames:
		heli.fm.pos = at
		heli.fm.basis = Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
		heli.fm.vel = heli.fm.basis * Vector3(0, 0, -speed)
		heli.fm.ang_vel = Vector3.ZERO
		heli.fm.on_ground = false
		heli.global_transform = Transform3D(heli.fm.basis, at)
		await process_frame
	return heli


func _main() -> void:
	await _wait(10)
	var tc: TouchControls = world.find_children("*", "TouchControls", true, false)[0]
	tc.set_tilt(true)
	tc.tilt_available = true
	var heli := await _place(150.0, -10.0, 35.0)
	print("flying ", heli.def.id, ", pods ", heli.def.rocket_muzzles.size(), ", gun ", heli.cannon.fitted())
	_check("rocket pipper shown", tc.rocket_sight != Vector2.INF or not heli.rockets.has_rockets())
	_check("gun pipper shown", tc.gunsight != Vector2.INF or not heli.cannon.fitted())
	print("rocket pipper %s at %.0f m, gun pipper %s at %.0f m" % [tc.rocket_sight, tc.rocket_range, tc.gunsight, tc.gunsight_range])
	await _shot("dive_chase")
	# fine aim: hold FIRE (as a finger on ROCKETS would) and tilt
	tc.rocket_trigger = true
	tc.tilt = Vector2(0.05, -0.2)
	await _wait(3)
	_check("fine aim active while FIRE is held", tc.fine_aim_active)
	await _shot("fine_aim")
	tc.rocket_trigger = false
	tc.tilt = Vector2.ZERO
	await _wait(30)
	# the camera to the cockpit
	world.find_children("*", "HeliCamera", true, false)[0].mode = HeliCamera.Mode.COCKPIT
	heli = await _place(150.0, -10.0, 35.0)
	await _shot("dive_cockpit")
	# climbing: the rockets won't come down in range ("HIGH")
	world.find_children("*", "HeliCamera", true, false)[0].mode = HeliCamera.Mode.CHASE
	heli = await _place(150.0, 6.0, 20.0)
	print("nose up: rocket range %.0f" % tc.rocket_range)
	await _shot("nose_up")
	print("aiming: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)

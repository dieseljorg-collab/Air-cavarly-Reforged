extends SceneTree
## The pilot's gunsight and fine aim in the real scene. Puts the aircraft in a shallow dive over the
## map: no marks on the screen from outside, in the cockpit the reticle in the sight's glass (or the
## helmet display's cursor, or nothing on aircraft aimed by eye). Holds FIRE to show fine aim.
## Writes /tmp/shots/aim_<id>_<what>.png. Run (OpenGL, phone aspect 20:9):
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/aiming_screenshots.gd -- ah6
var _eye: Camera3D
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
	_check("no rocket mark from outside", tc.helmet_mark == Vector2.INF and not heli.reflex.seen)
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
	_check("the reticle is in the sight's glass, %.0f mils off the nose" % heli.reflex.knob, heli.reflex.seen == heli.reflex.fitted())
	if heli.reflex.fitted():
		# the steepest the pilot can lay it: a target close under the nose
		var kept: float = heli.reflex.knob
		for i in 200:
			heli.reflex.update(_eye_camera(heli), heli.def.cockpit_eye + Vector3(0, -40, -60), 0.1)
		print("     knob laid %.0f, lowest %.0f" % [kept, heli.reflex.knob])
		_check("the whole circle lies on the glass at the lowest setting", heli.reflex.inside() == 1.0)
		heli.reflex.knob = kept
		_check("the whole circle lies on the glass", heli.reflex.inside() == 1.0)
	_check("the helmet cursor shows where there is a helmet sight", (tc.helmet_mark != Vector2.INF) == (heli.def.helmet_sight != ""))
	print("aiming: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


## A camera at the pilot's eye, looking ahead.
func _eye_camera(heli: Helicopter) -> Camera3D:
	if _eye == null:
		_eye = Camera3D.new()
		root.add_child(_eye)
	_eye.global_transform = heli.model.global_transform * Transform3D(Basis.IDENTITY, heli.def.cockpit_eye)
	return _eye

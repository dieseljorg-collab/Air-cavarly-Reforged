extends SceneTree
## The AH-1Z Viper in the game, close up and with its parts moving (writes /tmp/shots/ah1z_*.png):
## xvfb-run -a -s "-screen 0 1600x900x24" godot --rendering-driver opengl3 --path . --resolution 1600x900 --script res://tools/ah1z_screenshots.gd [-- out|move|pit]
const OUT := [["front34", Vector3(-7.5, 3.0, -9.0), Vector3(0, 1.8, -1.5), 50.0],
	["side", Vector3(-16.0, 2.2, 1.0), Vector3(0, 2.0, 1.5), 50.0],
	["rear34", Vector3(9.0, 4.5, 14.0), Vector3(0, 2.0, 2.0), 50.0],
	["nose", Vector3(-2.6, 1.6, -8.4), Vector3(0, 1.4, -4.6), 50.0],
	["cheek", Vector3(-2.6, 1.3, -5.6), Vector3(-0.4, 1.2, -3.4), 50.0],
	["wing", Vector3(-4.6, 1.9, -3.2), Vector3(-1.4, 1.3, -0.2), 50.0],
	["wing_rear", Vector3(-4.4, 1.6, 3.2), Vector3(-1.4, 1.4, 0.2), 50.0],
	["exhaust", Vector3(-3.0, 3.2, 6.0), Vector3(-0.4, 2.5, 2.6), 50.0],
	["mast", Vector3(-3.2, 5.0, -2.8), Vector3(0, 3.7, 0.2), 50.0],
	["foot", Vector3(-1.9, 4.2, -3.2), Vector3(0, 3.3, -0.6), 40.0],
	["gearbox", Vector3(1.6, 3.9, 10.4), Vector3(0, 3.0, 9.0), 45.0],
	["tail", Vector3(-4.0, 3.4, 11.6), Vector3(0, 2.4, 8.6), 50.0],
	["belly", Vector3(-3.4, 0.35, -3.0), Vector3(0, 0.7, -0.4), 60.0]]
var world: Node3D
var cam: Camera3D
var heli: Helicopter


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "ah1z"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _shot(name: String, at: Vector3, to: Vector3, fov: float) -> void:
	var xf := heli.model.global_transform
	cam.global_position = xf * at
	cam.look_at(xf * to, xf.basis.y)
	cam.fov = fov
	cam.current = true
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/ah1z_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	var want := OS.get_cmdline_user_args()
	for i in 5:
		await process_frame
	heli = world.find_children("*", "Helicopter", true, false)[0]
	for c in world.find_children("*", "HeliCamera", true, false):
		c.set_process(false)
	cam = Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)
	world.settle_map(heli.model.global_position)
	for i in 10:
		await process_frame
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	if want.is_empty() or want.has("out"):
		for v in OUT:
			await _shot(v[0], v[1], v[2], v[3])
	heli.set_process(false)
	if want.is_empty() or want.has("move"):
		await _moving()
	if want.is_empty() or want.has("pit"):
		await _cockpits()
	quit()


## Rotors, turret and barrels a step at a time.
func _moving() -> void:
	var g: DoorGunner = heli.guns.guns["L"]
	for i in 3:
		heli.anim.set_value("Rotor_Spin", 0.05 + 0.06 * i)
		heli.anim.set_value("TailRotor_Spin", 0.05 + 0.06 * i)
		heli.anim.apply()
		heli.guns.set_station("L")
		g.aim(Vector2.ZERO)
		g.yaw = deg_to_rad([0.0, 60.0, -100.0][i])
		g.pitch = deg_to_rad([0.0, -30.0, 10.0][i])
		g.update(0.0, false, Vector3.ZERO, null)
		g.barrels.rotate_object_local(Vector3.FORWARD, 0.35)
		await _shot("turret%d" % i, Vector3(-2.2, 0.9, -6.2), Vector3(0, 0.8, -4.0), 50.0)
		await _shot("hub%d" % i, Vector3(-1.8, 4.9, -1.8), Vector3(0, 4.0, 0), 60.0)
		await _shot("tailhub%d" % i, Vector3(-3.4, 3.6, 7.6), Vector3(-0.3, 3.0, 9.0), 50.0)
	heli.guns.set_station("")


## Each seat's own eyes with the controls centred and worked, and its occupant from the side.
func _cockpits() -> void:
	var seats := {"pilot": [heli.def.cockpit_eye, "AH1Z_Pilot"], "gunner": [heli.def.gun["eye"], "DoorGunner_L"]}
	for pose in {"mid": [0.5, 0.5, 0.35, 0.5], "worked": [0.0, 1.0, 1.0, 1.0]}:
		var v: Array = [0.5, 0.5, 0.35, 0.5] if pose == "mid" else [0.0, 1.0, 1.0, 1.0]
		heli.anim.set_value("Cyclic_Pitch", v[0])
		heli.anim.set_value("Cyclic_Roll", v[1])
		heli.anim.set_value("Collective", v[2])
		heli.anim.set_value("Pedals", v[3])
		heli.anim.apply()
		for who in seats:
			var eye: Vector3 = seats[who][0]
			var body := heli.model.find_child(seats[who][1], true, false) as Node3D
			body.visible = false
			await _shot("%s_%s_fwd" % [who, pose], eye, eye + Vector3(0, -0.45, -1.0), 80.0)
			await _shot("%s_%s_down" % [who, pose], eye, eye + Vector3(0, -1.0, -0.6), 80.0)
			body.visible = true
			await _shot("%s_%s_body" % [who, pose], eye + Vector3(-0.3, 0.12, -0.62), eye + Vector3(0.05, -0.5, 0.0), 85.0)

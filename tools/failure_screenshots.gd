extends SceneTree
## System failures in the real scene: engine-out autorotation (glide, flare), hydraulics boost
## off, jammed tail rotor pedals, tail gearbox oil. Writes /tmp/shots/failure_<aircraft>_<what>.png.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1600x720 --script res://tools/failure_screenshots.gd -- uh60
var world: Node3D
var id := "uh60"
var heli: Helicopter
var tc: TouchControls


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
	var p := "/tmp/shots/failure_%s_%s.png" % [id, name]
	root.get_viewport().get_texture().get_image().save_png(p)
	print("saved ", p)


## Fresh aircraft in cruise, `h` metres up, 65 kt.
func _airborne(h: float) -> void:
	heli._reset()
	var p := heli.fm.pos + Vector3(0, 0, -600)
	heli.fm.reset(Vector3(p.x, float(heli.fm.ground_height.call(p)) + h, p.z))
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.vel = -heli.fm.basis.z * 33.0
	tc.collective = 0.5
	heli.fm.collective = 0.5
	heli.fm._thrust_frac = 0.5
	await _wait(20)


func _main() -> void:
	await _wait(10)
	heli = world.find_children("*", "Helicopter", true, false)[0]
	tc = world.find_children("*", "TouchControls", true, false)[0]
	world.get_node("FobService").set_physics_process(false)
	tc.set_tilt(true)
	tc.tilt_available = true
	# both engines shot out in cruise
	await _airborne(300.0)
	for e in ["engine_1", "engine_2"]:
		var z := heli.damage.zone(e)
		if z:
			heli.damage.damage_zone(z, 9999.0)
	await _wait(25)
	await _shot("engine_out")
	tc.collective = 0.0
	await _wait(90)
	await _shot("autorotation_glide")
	# near the ground: flare
	var p := heli.fm.pos
	heli.fm.pos.y = float(heli.fm.ground_height.call(p)) + 18.0
	await _wait(6)
	await _shot("autorotation_flare")
	# hydraulics shot out
	await _airborne(120.0)
	for z: HeliDamageModel.Zone in heli.damage.zones:
		if z.system == "hydraulics":
			heli.damage.damage_zone(z, 9999.0)
	await _wait(20)
	await _shot("boost_off")
	# tail rotor control jammed
	await _airborne(120.0)
	var tr := heli.damage.zone("tail_rotor")
	tr.params["jam_chance"] = 1.0
	heli.damage.damage_zone(tr, 1.0)
	await _wait(25)
	await _shot("pedals_jammed")
	# tail gearbox losing oil
	await _airborne(120.0)
	tr.params["jam_chance"] = 0.0
	heli.damage.damage_zone(tr, tr.max_hp * 0.6)
	await _wait(25)
	await _shot("tail_gearbox")
	quit()

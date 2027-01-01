extends SceneTree
## Screenshots of the radar warning and the radar practice on the Germany map (writes /tmp/shots/radar_<aircraft>_*.png):
## xvfb-run -a -s "-screen 0 1680x720x24" godot --rendering-driver opengl3 --path . --resolution 1680x720 --script res://tools/radar_screenshots.gd -- ah64 [places]

const DT := 1.0 / 30.0

var world: Node3D
var heli: Helicopter
var practice: RadarPractice
var id := "uh60"


func _initialize() -> void:
	_main.call_deferred()


func _shot(n: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/radar_%s_%s.png" % [id, n])
	print("saved ", n)


## `seconds` of the practice with the aircraft held `off` from the first Shilka.
func _hold(off: Vector3, up: float, seconds: float) -> void:
	var at := practice.radars[0].pos + off
	at.y = CombatMath.ground_y(at.x, at.z) + up
	for i in int(seconds / DT):
		heli.fm.pos = at
		heli.fm.vel = Vector3.ZERO
		heli.fm.on_ground = false
		heli.fm.basis = Basis(Vector3.UP, 0.6)
		heli.global_transform = Transform3D(heli.fm.basis, at)
		practice._physics_process(DT)
		heli._radar_watch(DT)
	world.settle_map(at)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: id = args[0]
	GameSettings.ensure_loaded()
	FramePace.hold = true
	FramePace.level = 0
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = id
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for i in 5: await process_frame
	heli = world.get_node("BlackHawk")
	practice = world.get_node("RadarPractice")
	var c := heli.controls
	c.tilt_available = true
	c.action.emit("engine")
	heli.fm.rpm = 1.0
	for i in 40: await process_frame
	practice.start()
	for n: Node in [practice, heli, world.get_node("Battlefield")]:
		n.set_physics_process(false)
	_hold(Vector3(-900, 0, 300), 130.0, 1.6)
	await _shot("track", 12)
	_hold(Vector3(-900, 0, 300), 130.0, 6.0)
	await _shot("lock")
	c.menu_open = true
	c.menu_tab = "crew"
	await _shot("menu_crew")
	c.menu_tab = "sensors"
	await _shot("menu_sensors")
	c.menu_open = false
	var full: FullPit = world.get_node("FullPit")
	full.cam.cycle_view()
	for i in 60:
		_hold(Vector3(-900, 0, 300), 130.0, 0.1)
		await process_frame
	await _shot("cockpit")
	if "places" in args:
		c.visible = false
		var cam := Camera3D.new()
		cam.far = 6000.0
		world.add_child(cam)
		for k in practice.radars.size():
			var v := practice.radars[k]
			world.settle_map(v.pos)
			cam.global_position = v.pos + Vector3(11, 6, 11)
			cam.look_at(v.pos + Vector3(0, 1.2, 0))
			cam.current = true
			var near: Array = world.obstacle_index.near.call(v.pos, 12.0)
			print("place ", k, " obstacles within 12 m: ", near.size(), "  ground ", CombatMath.ground_y(v.pos.x, v.pos.z), " spread ", absf(CombatMath.ground_y(v.pos.x + 3, v.pos.z) - CombatMath.ground_y(v.pos.x - 3, v.pos.z)))
			await _shot("place_%d" % k, 10)
	quit()
